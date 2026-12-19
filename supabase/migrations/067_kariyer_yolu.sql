-- 067: FL Kariyer (Mod 6) oyun fonksiyonları
-- Supabase SQL Editor'da tek seferde çalıştırılır. Hata olursa hiçbir değişiklik uygulanmaz.
-- 066_kariyer_yollari.sql'den sonra çalıştırılır. Tekrar çalıştırılabilir: kısıtlar "drop ... if exists" ile yeniden
-- kurulur, tablolar "if not exists", fonksiyonlar "create or replace".
--
-- SIRA: Eski uygulamayı bozmaz. Yeni oyun tipleri ve yeni fonksiyonlar eklenir; değişen fonksiyonların imzası, izinleri
-- ve eski oyunlar için dönüş alanları aynıdır (oyun_ac'a sadece yeni bir 'ipucu' alanı eklenir, eski uygulama bilmediği
-- alanı okumaz). Zorunlu güncelleme ve en_dusuk_surum_kodu değişikliği gerekmez.
--   1. Adım 1 bitmiş olmalı: 066 çalıştı, data_miner/kariyer_yollari.py yolları yazdı, rapor onaylandı.
--   2. PR main'e birleşir → bu dosya çalıştırılır.
--   3. Backend imajı yeniden derlenip yüklenir (backend/CLOUD_RUN.md 9. adım).
--   4. Cloud Run işinde KariyerYoluAcik = true. Ertesi gün gunluk_oyunlar'da kariyer_kolay / orta / zor satırlarına bakılır.
--   Uygulama (Adım 3) yayında değilken üretilen Kariyer oyunları zararsızdır: eski uygulama bu tipi göstermez.
--
-- Kural (CLAUDE.md madde 7, Mod 6 – Kariyer): 5 soru, her soru bir futbolcunun kulüp yolu. Tek tahmin hakkı; yanlışta
-- ya da "Bilmiyorum"da (p_oyuncu_id null) sıradaki soru gelir. Tahminden önce 2 ipucu sırayla açılabilir
-- (1: bayrak + doğum yılı, 2: baş harfler). Skor doğru × 2. Aynı yolu olan oyuncu da doğrudur (kabul_edilen, üretimde
-- sabitlenir). Cevap, Kesişim'deki gibi isimle karşılaştırılır: öneri listesi (oyuncu_ara) aynı isimli oyuncuları tek
-- satırda topladığı için tahmin edilen ismin kabul edilenlerden birinin ismi olması yeterlidir.
--
-- Yeni:
--   kariyer_yolu_cevaplari : soru başına asıl cevap, kabul edilen oyuncular ve ipuçları (uyruk, bayrak, doğum yılı, baş
--                            harfler). Backend üretirken yazar. Uygulamaya kapalı (RLS açık, politika yok, yetki yok).
--   kariyer_ipuclari       : kullanıcının açık sorusunda açtığı ipucu sayısı (1–2). Oyundan çıkıp dönünce ipuçları
--                            yerinde kalır. Uygulamaya kapalı; sadece kariyer_ipucu yazar. Hesap silinince
--                            hesabimi_sil (033, kullanici_id kolonlu bütün tabloları kendisi bulur) ve auth.users cascade
--                            ile silinir.
--   kariyer_ipucu(oyun_id, soru_index) -> { seviye, uyruk, bayrak_url, dogum_yili, bas_harfler, sure_doldu }
--   kariyer_cevap(oyun_id, soru_index, oyuncu_id | null)
--                            -> { dogru, dogru_isim, dogru_foto, skor, bitti, sure_doldu, siradaki_soru }
--   Yardımcılar (uygulamaya kapalı): kariyer_ipucu_verisi, kariyer_yol_metni, kariyer_oyuncu_yolu.
--
-- Değişen (en son tanımları aynen kopyalandı, değişen yerler "-- 067" ile işaretli):
--   gunluk_oyunlar_oyun_tipi_check, kullanici_oyun_gecmisi_oyun_tipi_check (029): kariyer_kolay / orta / zor.
--   oyun_ac (045)            : tip listesi; açık oyunda cevaplanmış sorular + sıradaki soru (Kesişim gibi); 'ipucu'.
--   puan_hesapla (043)       : kariyer dalı. Doğru başına ipucusuz 20, 1 ipucuyla 14, 2 ipucuyla 8. Kusursuz 5/5'tir
--                              (ipucu olsa da); hız bonusu sadece ipucusuz 5/5'te.
--   bitmis_oyun_sorulari (042): Kariyer'de her soruya cevap eklenir (isim, foto, aynı yolu olan en fazla 3 isim).
--                              Diğer oyunların dönüşü değişmez.
--   liderlik_tablosu (041)   : p_oyun 'kariyer'.
--   istatistiklerim (064)    : zorluk dağılımına 'kariyer'.
--   cevap_bildir, cevap_bildirimi_on_kontrol, cevap_bildirimleri_raporu (056): "Hatalı yol bildir". Yer soru index'i
--                              (0–4); oyuncu_id "bu yol şu oyuncunun da" önerisi (isteğe bağlı); serbest_metin kısa
--                              açıklama (Kariyer'de oyuncu seçilse de saklanır). İkisinden biri dolu olmalı.
-- Değişmeyen (kontrol edildi): gunluk_kiyas (065; Kariyer'in süresi sure_saniye'de, "else g.sure_saniye is not null"
--   dalı doğru sayar), seri fonksiyonları (061/064; split_part ile 'kariyer' ayrı seri), oyun_gunde_bir (019),
--   hesabimi_sil (033), puan_yaz (045).
--
-- Puan ve tetikleyici: puan_yaz BEFORE UPDATE tetikleyicisidir ve puan_hesapla'ya ilerleme verilmez; Kariyer dalı
-- ilerleme'yi tablodan okur. Bu yüzden kariyer_cevap önce skor ve ilerleme'yi yazar (durum 'basladi' kalır), son
-- soruda ayrı bir update ile durumu 'tamamlandi' yapar: tetikleyici son cevabı da görür. Süre dolunca durumu kapatan
-- yerler (acik_kaydi_al, oyun_ac) sadece durumu değiştirir, ilerleme zaten yazılmıştır.
--
-- Kontrol (çalıştırdıktan sonra):
--   select has_table_privilege('authenticated', 'public.kariyer_yolu_cevaplari', 'select');            -> false
--   select has_table_privilege('authenticated', 'public.kariyer_ipuclari', 'select');                  -> false
--   select has_function_privilege('authenticated', 'public.kariyer_ipucu(uuid, integer)', 'execute');   -> true
--   select has_function_privilege('authenticated', 'public.kariyer_cevap(uuid, integer, uuid)', 'execute'); -> true
--   select has_function_privilege('authenticated', 'public.kariyer_ipucu_verisi(uuid, integer, integer)', 'execute'); -> false
--   select pg_get_constraintdef(oid) from pg_constraint where conname = 'gunluk_oyunlar_oyun_tipi_check'; -> kariyer_*
-- Senaryo testi: supabase/testler/067_kariyer_yolu_test.sql (sonunda rollback eder; ipucu, cevap, puan, süre, bitiş,
--   bildirim, yetkiler ve bugünün oyununda oyun_ac).
-- Elle deneme (uygulamadan, gerçek kullanıcıyla; dokümanın 5.10'u):
--   oyun_ac('kariyer_kolay', 40) -> sadece ilk soru, isim / uyruk / doğum yılı yok, ipucu null
--   kariyer_ipucu iki kez -> seviye 2; üçüncü çağrı seviye 2'de kalır
--   kariyer_cevap yanlış index -> hint soru_sira
--   süre dolunca cevap reddedilir (sure_doldu), puan yazılır
--   gunluk_kiyas: süreli bitmiş Kariyer'de sebep null ya da az_kisi, süresizde suresiz
--   istatistiklerim(): kariyer satırı ve zorluk dağılımı; liderlik_tablosu('gun', 'kariyer') hata vermez
-- Puan örnekleri (doküman 5.7): Zor 60 sn, 4 doğru (2 ipucusuz, 1 tek ipucu, 1 iki ipucu) -> taban 62, puan 155.
--   Kolay 90 sn, ipucusuz 5/5 -> taban 100, hız bonusu 100 × 0.2 × kalan/90. Kolay 90 sn, ipuçlu 5/5 -> hız bonusu 0.

begin;

-- 1) Oyun tipleri (son liste 029'da)
alter table public.gunluk_oyunlar drop constraint if exists gunluk_oyunlar_oyun_tipi_check;
alter table public.gunluk_oyunlar add constraint gunluk_oyunlar_oyun_tipi_check
    check (oyun_tipi in ('kesisim', 'bonservis',
                         'kesisim_kolay', 'kesisim_orta', 'kesisim_zor',
                         'bonservis_kolay', 'bonservis_orta', 'bonservis_zor',
                         'izgara_kolay', 'izgara_orta', 'izgara_zor',
                         'bingo', 'bingo_kolay', 'bingo_orta', 'bingo_zor',
                         'top10',
                         'kariyer_kolay', 'kariyer_orta', 'kariyer_zor'));  -- 067

alter table public.kullanici_oyun_gecmisi drop constraint if exists kullanici_oyun_gecmisi_oyun_tipi_check;
alter table public.kullanici_oyun_gecmisi add constraint kullanici_oyun_gecmisi_oyun_tipi_check
    check (oyun_tipi in ('kesisim', 'bonservis',
                         'kesisim_kolay', 'kesisim_orta', 'kesisim_zor',
                         'bonservis_kolay', 'bonservis_orta', 'bonservis_zor',
                         'izgara_kolay', 'izgara_orta', 'izgara_zor',
                         'bingo', 'bingo_kolay', 'bingo_orta', 'bingo_zor',
                         'top10',
                         'kariyer_kolay', 'kariyer_orta', 'kariyer_zor'));  -- 067

-- 2) Tablolar
create table if not exists public.kariyer_yolu_cevaplari (
    oyun_id uuid not null references public.gunluk_oyunlar (id) on delete cascade,
    soru_index smallint not null check (soru_index >= 0),       -- 0'dan
    oyuncu_id uuid not null references public.oyuncular (id),  -- asıl cevap (bitişte bu gösterilir)
    kabul_edilen uuid[] not null,                               -- aynı imzalı oyuncular (asıl cevap dahil), yasaklılar hariç
    uyruk text,                                                 -- 1. ipucu
    bayrak_url text,                                            -- 1. ipucu: uyruğun bayrağı (backend Logolar.Bayrak)
    dogum_yili smallint,                                        -- 1. ipucu, bilinmiyorsa null
    bas_harfler text,                                           -- 2. ipucu, ör. "Á. M."
    primary key (oyun_id, soru_index),
    check (oyuncu_id = any (kabul_edilen))
);

create index if not exists kariyer_yolu_cevaplari_oyuncu_idx on public.kariyer_yolu_cevaplari (oyuncu_id);

alter table public.kariyer_yolu_cevaplari enable row level security;
revoke all on public.kariyer_yolu_cevaplari from anon, authenticated;

create table if not exists public.kariyer_ipuclari (
    kullanici_id uuid not null references auth.users (id) on delete cascade,
    oyun_id uuid not null references public.gunluk_oyunlar (id) on delete cascade,
    soru_index smallint not null,
    seviye smallint not null check (seviye between 1 and 2),
    primary key (kullanici_id, oyun_id, soru_index)
);

alter table public.kariyer_ipuclari enable row level security;
revoke all on public.kariyer_ipuclari from anon, authenticated;

-- 3) Yardımcılar (uygulamaya kapalı)

-- Bir sorunun verilen seviyeye kadar açılmış ipuçları; seviye 0 ya da null ise null
create or replace function public.kariyer_ipucu_verisi(p_oyun_id uuid, p_soru_index integer, p_seviye integer)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
    select case when coalesce(p_seviye, 0) < 1 then null else jsonb_build_object(
        'seviye', least(p_seviye, 2),
        'uyruk', c.uyruk,
        'bayrak_url', c.bayrak_url,
        'dogum_yili', c.dogum_yili,
        'bas_harfler', case when p_seviye >= 2 then c.bas_harfler end) end
    from public.kariyer_yolu_cevaplari c
    where c.oyun_id = p_oyun_id and c.soru_index = p_soru_index;
$$;

revoke execute on function public.kariyer_ipucu_verisi(uuid, integer, integer) from public, anon, authenticated;

-- Soru verisindeki duraklar okunur biçimde: "Real Madrid 2010–2014 · Juventus (K) 2020–2022 · Como 2025 –"
create or replace function public.kariyer_yol_metni(p_duraklar jsonb)
returns text
language sql
immutable
set search_path = ''
as $$
    select string_agg(
        (d ->> 'isim') || case when (d ->> 'kiralik')::boolean then ' (K)' else '' end || ' '
        || coalesce(d ->> 'baslangic', '?')
        || case when d ->> 'bitis' is null then ' –' else '–' || (d ->> 'bitis') end,
        ' · ' order by i)
    from jsonb_array_elements(coalesce(p_duraklar, '[]'::jsonb)) with ordinality as t (d, i);
$$;

revoke execute on function public.kariyer_yol_metni(jsonb) from public, anon, authenticated;

-- Oyuncunun bugünkü yolu (066, kariyer_yollari) okunur biçimde; yolu yoksa null
create or replace function public.kariyer_oyuncu_yolu(p_oyuncu_id uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
    select public.kariyer_yol_metni(jsonb_agg(jsonb_build_object(
               'isim', k.isim, 'kiralik', y.kiralik, 'baslangic', y.baslangic_yili, 'bitis', y.bitis_yili)
               order by y.sira))
    from public.kariyer_yollari y
    join public.kariyer_kulupleri k on k.tm_id = y.kulup_tm_id
    where y.oyuncu_id = p_oyuncu_id
    having count(*) > 0;
$$;

revoke execute on function public.kariyer_oyuncu_yolu(uuid) from public, anon, authenticated;

-- 4) oyun_ac (045): Kariyer eklendi
create or replace function public.oyun_ac(p_oyun_tipi text, p_sure integer default null, p_cansiz boolean default false)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_kullanici uuid := (select auth.uid());
    v_bugun date := public.bugunun_tarihi();
    v_oyun text := split_part(p_oyun_tipi, '_', 1);
    v_oyun_id uuid;
    v_soru jsonb;
    v_kayit record;
    v_durum text;
    v_yeni boolean := false;
    v_sure integer;
    v_baslangic timestamptz;
    v_kalan integer;
    v_sure_doldu boolean := false;
    v_soru_sayisi integer;
    v_siradaki smallint;
    v_gorulen smallint[];
    v_ipucu jsonb;  -- 067
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    if p_oyun_tipi is null or p_oyun_tipi not in ('kesisim_kolay', 'kesisim_orta', 'kesisim_zor',
                                                  'bonservis_kolay', 'bonservis_orta', 'bonservis_zor',
                                                  'izgara_kolay', 'izgara_orta', 'izgara_zor',
                                                  'bingo', 'top10',
                                                  'kariyer_kolay', 'kariyer_orta', 'kariyer_zor') then  -- 067
        raise exception 'Geçersiz oyun';
    end if;

    -- Süre seçenekleri: 40, 60, 90 sn (043). 30 sn sadece eski sürüm uygulamalar için kabul edilir. Bingo'da 30 ve 40 sn
    -- yoktur, Top 10 süresizdir. Kariyer'in süreleri Kesişim'le aynıdır (067).
    if p_sure is not null and (v_oyun = 'top10' or p_sure not in (30, 40, 60, 90)
                               or (v_oyun = 'bingo' and p_sure in (30, 40))) then
        raise exception 'Geçersiz süre';
    end if;

    -- Cansız oyun sadece Top 10'da vardır (045)
    if coalesce(p_cansiz, false) and v_oyun <> 'top10' then
        raise exception 'Geçersiz mod';
    end if;

    select g.id, g.soru_verisi into v_oyun_id, v_soru
    from public.gunluk_oyunlar g
    where g.oyun_tipi = p_oyun_tipi and g.tarih = v_bugun;
    if v_oyun_id is null then
        return jsonb_build_object('durum', 'yok', 'tarih', v_bugun);
    end if;

    -- Kayıt yoksa açılır, süreli oyunda saat aynı anda başlar. Top 10'da can seçimi (cansiz) aynı anda yazılır, sonradan
    -- değişmez; kayıt varsa p_cansiz yok sayılır. Aynı anda gelen iki istekten biri açar, diğeri o kaydı
    -- okur. Izgara'nın süresi ayrı tablodadır (013).
    if not exists (
        select 1 from public.kullanici_oyun_gecmisi
        where kullanici_id = v_kullanici and oyun_tipi = p_oyun_tipi and tarih = v_bugun
    ) then
        insert into public.kullanici_oyun_gecmisi (kullanici_id, oyun_id, oyun_tipi, tarih, skor, durum, sure_saniye, sure_baslangic,
                                                  cansiz)
        values (v_kullanici, v_oyun_id, p_oyun_tipi, v_bugun, 0, 'basladi',
                case when v_oyun <> 'izgara' then p_sure end,
                case when v_oyun <> 'izgara' and p_sure is not null then now() end,
                coalesce(p_cansiz, false))
        on conflict (kullanici_id, oyun_tipi, tarih) do nothing;
        v_yeni := found;

        if v_yeni and v_oyun = 'izgara' and p_sure is not null then
            insert into public.izgara_sureleri (kullanici_id, oyun_id, sure_saniye)
            values (v_kullanici, v_oyun_id, p_sure)
            on conflict (kullanici_id, oyun_id) do nothing;
        end if;
    end if;

    select g.skor, g.durum, g.ilerleme, g.sure_saniye, g.sure_baslangic, g.cansiz into v_kayit
    from public.kullanici_oyun_gecmisi g
    where g.kullanici_id = v_kullanici and g.oyun_tipi = p_oyun_tipi and g.tarih = v_bugun
    for update;
    v_durum := v_kayit.durum;

    if v_oyun = 'izgara' then
        select s.sure_saniye, s.baslangic into v_sure, v_baslangic
        from public.izgara_sureleri s
        where s.kullanici_id = v_kullanici and s.oyun_id = v_oyun_id;
    else
        v_sure := v_kayit.sure_saniye;
        v_baslangic := v_kayit.sure_baslangic;
    end if;
    if v_sure is not null then
        v_kalan := greatest(0, ceil(extract(epoch from (v_baslangic + make_interval(secs => v_sure) - now())))::integer);
    end if;

    -- Oyun kapalıyken süre dolmuş: kayıt o anki skorla kapatılır (skoru hamle fonksiyonları yazar, değişmez)
    if v_durum = 'basladi' and v_kalan = 0 then
        update public.kullanici_oyun_gecmisi
        set durum = 'tamamlandi'
        where kullanici_id = v_kullanici and oyun_tipi = p_oyun_tipi and tarih = v_bugun and durum = 'basladi';
        v_durum := 'tamamlandi';
        v_sure_doldu := true;
    end if;

    if v_oyun in ('kesisim', 'bonservis', 'kariyer') then  -- 067
        v_soru_sayisi := jsonb_array_length(v_soru);
    end if;

    -- Açık oyunda henüz sırası gelmemiş soru ve oyuncu gönderilmez
    if v_durum = 'basladi' then
        if v_oyun in ('kesisim', 'bonservis', 'kariyer') then  -- 067
            -- Cevaplanmış sorular + sıradaki soru. Eski Bonservis sorularındaki sağdaki oyuncunun bedeli çıkarılır.
            select coalesce(jsonb_agg(t.e - 'oyuncu_b_bonservis' order by t.i), '[]'::jsonb) into v_soru
            from jsonb_array_elements(v_soru) with ordinality as t(e, i)
            where t.i <= jsonb_array_length(v_kayit.ilerleme) + 1;
        elsif v_oyun = 'bingo' then
            v_siradaki := public.bingo_siradaki(v_oyun_id, v_kullanici);
            select coalesce(array_agg(h.oyuncu), '{}') into v_gorulen
            from public.bingo_hamleleri h
            where h.kullanici_id = v_kullanici and h.oyun_id = v_oyun_id;

            v_soru := jsonb_set(v_soru, '{oyuncular}', (
                select coalesce(jsonb_agg(case when t.i = v_siradaki or t.i::smallint = any(v_gorulen) then t.e
                                               else 'null'::jsonb end order by t.i), '[]'::jsonb)
                from jsonb_array_elements(v_soru -> 'oyuncular') with ordinality as t(e, i)));
        end if;

        -- 067: Kariyer'de sıradaki soru için açılmış ipuçları (oyundan çıkıp dönünce yerinde kalsın)
        if v_oyun = 'kariyer' then
            select public.kariyer_ipucu_verisi(v_oyun_id, i.soru_index, i.seviye) into v_ipucu
            from public.kariyer_ipuclari i
            where i.kullanici_id = v_kullanici and i.oyun_id = v_oyun_id
              and i.soru_index = jsonb_array_length(v_kayit.ilerleme);
        end if;
    end if;

    return jsonb_build_object(
        'durum', v_durum,
        'yeni', v_yeni,
        'oyun_id', v_oyun_id,
        'tarih', v_bugun,
        'skor', v_kayit.skor,
        'ilerleme', v_kayit.ilerleme,
        'sure', v_sure,
        'kalan', v_kalan,
        'sure_doldu', v_sure_doldu,
        'soru_sayisi', v_soru_sayisi,
        'siradaki', v_siradaki,
        'soru_verisi', v_soru,
        'cansiz', v_kayit.cansiz,
        'ipucu', v_ipucu);  -- 067
end;
$$;

revoke execute on function public.oyun_ac(text, integer, boolean) from public, anon;
grant execute on function public.oyun_ac(text, integer, boolean) to authenticated;

-- 5) İpucu: sıradaki sorunun ipucu seviyesini bir artırır (en fazla 2). Süreden düşmez.
--    Dönüş: { seviye, uyruk, bayrak_url, dogum_yili, bas_harfler (seviye 2'de), sure_doldu }
create or replace function public.kariyer_ipucu(p_oyun_id uuid, p_soru_index integer)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_kullanici uuid := (select auth.uid());
    v_soru_sayisi integer;
    v_kayit jsonb;
    v_seviye smallint;
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    select jsonb_array_length(soru_verisi) into v_soru_sayisi
    from public.gunluk_oyunlar
    where id = p_oyun_id and oyun_tipi like 'kariyer\_%' and tarih <= public.bugunun_tarihi();
    if v_soru_sayisi is null then
        raise exception 'Oyun bulunamadı';
    end if;

    v_kayit := public.acik_kaydi_al(v_kullanici, p_oyun_id);
    if v_kayit is null then
        raise exception 'Oyun açık değil';
    end if;

    if (v_kayit ->> 'sure_doldu')::boolean then
        return jsonb_build_object('seviye', null, 'uyruk', null, 'bayrak_url', null, 'dogum_yili', null,
                                  'bas_harfler', null, 'sure_doldu', true);
    end if;

    -- Sadece sıradaki sorunun ipucu açılır
    if p_soru_index is null or p_soru_index <> jsonb_array_length(v_kayit -> 'ilerleme') or p_soru_index >= v_soru_sayisi then
        raise exception 'Sıra hatalı' using hint = 'soru_sira';
    end if;

    insert into public.kariyer_ipuclari (kullanici_id, oyun_id, soru_index, seviye)
    values (v_kullanici, p_oyun_id, p_soru_index, 1)
    on conflict (kullanici_id, oyun_id, soru_index)
        do update set seviye = least(public.kariyer_ipuclari.seviye + 1, 2)
    returning seviye into v_seviye;

    return coalesce(public.kariyer_ipucu_verisi(p_oyun_id, p_soru_index, v_seviye), '{}'::jsonb)
        || jsonb_build_object('sure_doldu', false);
end;
$$;

revoke execute on function public.kariyer_ipucu(uuid, integer) from public, anon;
grant execute on function public.kariyer_ipucu(uuid, integer) to authenticated;

-- 6) Cevap. p_oyuncu_id null ise "Bilmiyorum" (yanlış). Kontroller kesisim_cevap (058) ile aynı.
--    Dönüş: { dogru, dogru_isim, dogru_foto, skor, bitti, sure_doldu, siradaki_soru }
--    ilerleme'ye eklenen: { dogru, cevap (tahmin edilen isim ya da null), ipucu (0–2), dogru_isim, dogru_foto }
create or replace function public.kariyer_cevap(p_oyun_id uuid, p_soru_index integer, p_oyuncu_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    c_puan constant integer := 2;
    v_kullanici uuid := (select auth.uid());
    v_sorular jsonb;
    v_soru_sayisi integer;
    v_isim text;
    v_kayit jsonb;
    v_ilerleme jsonb;
    v_skor integer;
    v_dogru boolean;
    v_bitti boolean;
    v_asil uuid;
    v_kabul uuid[];
    v_dogru_isim text;
    v_dogru_foto text;
    v_seviye integer;
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    select soru_verisi, jsonb_array_length(soru_verisi) into v_sorular, v_soru_sayisi
    from public.gunluk_oyunlar
    where id = p_oyun_id and oyun_tipi like 'kariyer\_%' and tarih <= public.bugunun_tarihi();
    if v_soru_sayisi is null then
        raise exception 'Oyun bulunamadı';
    end if;

    if p_oyuncu_id is not null then
        select isim into v_isim from public.oyuncular where id = p_oyuncu_id;
        if v_isim is null then
            raise exception 'Oyuncu bulunamadı';
        end if;
    end if;

    v_kayit := public.acik_kaydi_al(v_kullanici, p_oyun_id);
    if v_kayit is null then
        raise exception 'Oyun açık değil';
    end if;
    v_skor := (v_kayit ->> 'skor')::integer;
    v_ilerleme := v_kayit -> 'ilerleme';

    if (v_kayit ->> 'sure_doldu')::boolean then
        return jsonb_build_object('dogru', false, 'dogru_isim', null, 'dogru_foto', null, 'skor', v_skor, 'bitti', true,
                                  'sure_doldu', true, 'siradaki_soru', null);
    end if;

    if p_soru_index is null or p_soru_index <> jsonb_array_length(v_ilerleme) or p_soru_index >= v_soru_sayisi then
        raise exception 'Sıra hatalı' using hint = 'soru_sira';
    end if;

    select c.oyuncu_id, c.kabul_edilen into v_asil, v_kabul
    from public.kariyer_yolu_cevaplari c
    where c.oyun_id = p_oyun_id and c.soru_index = p_soru_index;
    if v_asil is null then
        raise exception 'Sorunun cevabı yok';
    end if;
    select isim, foto_url into v_dogru_isim, v_dogru_foto from public.oyuncular where id = v_asil;

    -- Doğru: tahmin edilen isim, kabul edilenlerden yasaklı olmayan birinin ismi. Yasaklı oyuncu tahmini doğru sayılmaz.
    v_dogru := v_isim is not null
        and not exists (select 1 from public.yasakli_oyuncular y where y.oyuncu_id = p_oyuncu_id)
        and exists (
            select 1
            from unnest(v_kabul) as k (id)
            join public.oyuncular o on o.id = k.id
            where o.isim = v_isim
              and not exists (select 1 from public.yasakli_oyuncular y where y.oyuncu_id = o.id));

    select i.seviye into v_seviye
    from public.kariyer_ipuclari i
    where i.kullanici_id = v_kullanici and i.oyun_id = p_oyun_id and i.soru_index = p_soru_index;

    v_skor := v_skor + case when v_dogru then c_puan else 0 end;
    v_ilerleme := v_ilerleme || jsonb_build_array(jsonb_build_object(
        'dogru', v_dogru, 'cevap', v_isim, 'ipucu', coalesce(v_seviye, 0),
        'dogru_isim', v_dogru_isim, 'dogru_foto', v_dogru_foto));
    v_bitti := jsonb_array_length(v_ilerleme) >= v_soru_sayisi;

    -- Önce cevap yazılır, sonra (son soruda) durum kapanır: puan_yaz (BEFORE UPDATE) son cevabı da görsün
    update public.kullanici_oyun_gecmisi
    set skor = v_skor,
        ilerleme = v_ilerleme
    where kullanici_id = v_kullanici and oyun_id = p_oyun_id and durum = 'basladi';

    if v_bitti then
        update public.kullanici_oyun_gecmisi
        set durum = 'tamamlandi'
        where kullanici_id = v_kullanici and oyun_id = p_oyun_id and durum = 'basladi';
    end if;

    return jsonb_build_object('dogru', v_dogru, 'dogru_isim', v_dogru_isim, 'dogru_foto', v_dogru_foto, 'skor', v_skor,
                              'bitti', v_bitti, 'sure_doldu', false,
                              'siradaki_soru', case when v_bitti then null else v_sorular -> (p_soru_index + 1) end);
end;
$$;

revoke execute on function public.kariyer_cevap(uuid, integer, uuid) from public, anon;
grant execute on function public.kariyer_cevap(uuid, integer, uuid) to authenticated;

-- 7) puan_hesapla (043): Kariyer dalı
create or replace function public.puan_hesapla(
    p_oyun_tipi text,
    p_kullanici uuid,
    p_oyun_id uuid,
    p_skor integer,
    p_sure_saniye integer,
    p_sure_baslangic timestamptz,
    p_bitis timestamptz)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
    c_can constant integer := 3;
    v_oyun text := split_part(p_oyun_tipi, '_', 1);
    v_zorluk text := split_part(p_oyun_tipi, '_', 2);
    v_skor integer := greatest(coalesce(p_skor, 0), 0);
    v_taban integer;
    v_kusursuz boolean;
    v_hiz_hakki boolean;  -- 067: hız bonusu (Kariyer'de sadece ipucusuz kusursuz bitişte)
    v_kalan_can integer;
    v_zorluk_c numeric;
    v_sure_c numeric;
    v_kalan numeric;
    v_ana integer;
    v_hiz integer := 0;
begin
    -- Top 10 dışındaki oyunlar sadece süreliyse puanlanır
    if v_oyun <> 'top10' and p_sure_saniye is null then
        return jsonb_build_object('puan', null, 'sebep', 'suresiz');
    end if;

    case v_oyun
        when 'kesisim' then
            v_taban := least(v_skor / 2, 5) * 20;
            v_kusursuz := v_skor >= 10;
        when 'bonservis' then
            v_taban := least(v_skor / 2, 5) * 12;
            v_kusursuz := v_skor >= 10;
        when 'izgara' then
            v_kusursuz := v_skor >= 9;
            v_taban := least(v_skor, 9) * 10 + case when v_kusursuz then 10 else 0 end;
        when 'bingo' then
            v_kusursuz := v_skor >= 12;
            v_taban := least(v_skor, 12) * 8 + case when v_kusursuz then 4 else 0 end;
        when 'top10' then
            v_kusursuz := v_skor >= 10;
            select greatest(c_can - count(*), 0)::integer into v_kalan_can
            from public.top10_tahminleri t
            where t.kullanici_id = p_kullanici and t.oyun_id = p_oyun_id and t.sira is null;
            v_taban := least(v_skor, 10) * 10 + case when v_kusursuz then coalesce(v_kalan_can, 0) * 10 else 0 end;
        when 'kariyer' then
            -- 067: doğru başına ipucusuz 20, 1 ipucuyla 14, 2 ipucuyla 8. ilerleme tablodan okunur (kariyer_cevap son
            -- cevabı durumu kapatmadan önce yazar).
            v_kusursuz := v_skor >= 10;
            select coalesce(sum(case when (e ->> 'dogru')::boolean
                                     then case coalesce((e ->> 'ipucu')::integer, 0) when 0 then 20 when 1 then 14 else 8 end
                                     else 0 end), 0)::integer,
                   count(*) filter (where (e ->> 'dogru')::boolean) >= 5
                       and count(*) filter (where coalesce((e ->> 'ipucu')::integer, 0) > 0) = 0
            into v_taban, v_hiz_hakki
            from public.kullanici_oyun_gecmisi g
            cross join lateral jsonb_array_elements(coalesce(g.ilerleme, '[]'::jsonb)) as t (e)
            where g.kullanici_id = p_kullanici and g.oyun_id = p_oyun_id;
        else
            return jsonb_build_object('puan', null, 'sebep', 'bilinmeyen_oyun');
    end case;

    v_hiz_hakki := coalesce(v_hiz_hakki, v_kusursuz);  -- 067: diğer oyunlarda kusursuz bitiş

    v_zorluk_c := case
        when v_oyun in ('bingo', 'top10') then 1.5
        when v_zorluk = 'kolay' then 1.0
        when v_zorluk = 'orta' then 1.5
        when v_zorluk = 'zor' then 2.0
        else 1.0                                       -- eski, zorluksuz kesisim/bonservis kayıtları
    end;

    v_sure_c := case p_sure_saniye when 30 then 1.5 when 40 then 1.5 when 60 then 1.25 else 1.0 end;  -- 30: eski kayıtlar

    v_ana := round(v_taban * v_zorluk_c * v_sure_c)::integer;

    if p_sure_saniye is not null and p_sure_baslangic is not null and p_bitis is not null then
        v_kalan := least(p_sure_saniye,
                         greatest(0, p_sure_saniye - extract(epoch from (p_bitis - p_sure_baslangic))));
        -- Hız bonusu sadece kusursuz bitişte (Kariyer'de ipucusuz, 067)
        if v_hiz_hakki then
            v_hiz := round(v_ana * 0.2 * v_kalan / p_sure_saniye)::integer;
        end if;
    end if;

    return jsonb_build_object(
        'puan', v_ana + v_hiz,
        'taban', v_taban,
        'kusursuz', v_kusursuz,
        'zorluk_carpani', v_zorluk_c,
        'sure_carpani', v_sure_c,
        'sure', p_sure_saniye,
        'kalan_saniye', floor(v_kalan),
        'hiz_bonusu', v_hiz,
        'kalan_can', v_kalan_can);
end;
$$;

revoke execute on function public.puan_hesapla(text, uuid, uuid, integer, integer, timestamptz, timestamptz)
    from public, anon, authenticated;

-- 8) bitmis_oyun_sorulari (042): Kariyer'de her soruya cevap eklenir. Diğer oyunların dönüşü aynıdır.
--    Kariyer sorusu: { duraklar, cevap: { isim, foto_url, ayni_yol: [en fazla 3 isim] } }
create or replace function public.bitmis_oyun_sorulari(p_oyun_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
    v_kullanici uuid := (select auth.uid());
    v_soru jsonb;
    v_oyun_tipi text;  -- 067
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    select g.soru_verisi, g.oyun_tipi into v_soru, v_oyun_tipi
    from public.gunluk_oyunlar g
    join public.kullanici_oyun_gecmisi k
      on k.oyun_id = g.id and k.kullanici_id = v_kullanici and k.durum = 'tamamlandi'
    where g.id = p_oyun_id and g.tarih <= public.bugunun_tarihi()
    limit 1;

    -- 067: Kariyer'de cevaplar (oyun bitmiştir)
    if v_soru is not null and v_oyun_tipi like 'kariyer\_%' then
        select coalesce(jsonb_agg(t.e || jsonb_build_object('cevap', (
                   select jsonb_build_object(
                       'isim', o.isim,
                       'foto_url', o.foto_url,
                       'ayni_yol', coalesce((
                           select jsonb_agg(x.isim order by x.isim)
                           from (
                               select distinct d.isim::text as isim
                               from unnest(c.kabul_edilen) as k (id)
                               join public.oyuncular d on d.id = k.id
                               where k.id <> c.oyuncu_id and d.isim <> o.isim
                                 and not exists (select 1 from public.yasakli_oyuncular y where y.oyuncu_id = d.id)
                               order by d.isim::text
                               limit 3
                           ) x), '[]'::jsonb))
                   from public.kariyer_yolu_cevaplari c
                   join public.oyuncular o on o.id = c.oyuncu_id
                   where c.oyun_id = p_oyun_id and c.soru_index = (t.i - 1)))
               order by t.i), '[]'::jsonb)
        into v_soru
        from jsonb_array_elements(v_soru) with ordinality as t (e, i);
    end if;

    return v_soru;
end;
$$;

revoke execute on function public.bitmis_oyun_sorulari(uuid) from public, anon;
grant execute on function public.bitmis_oyun_sorulari(uuid) to authenticated;

-- 9) liderlik_tablosu (041): 'kariyer'
create or replace function public.liderlik_tablosu(p_donem text, p_oyun text default null, p_adet integer default 50)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
    v_kullanici uuid := (select auth.uid());
    v_bugun date := public.bugunun_tarihi();
    v_bas date;
    v_adet integer := least(greatest(coalesce(p_adet, 50), 1), 100);
    v_sonuc jsonb;
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    v_bas := case p_donem
        when 'gun' then v_bugun
        when 'hafta' then date_trunc('week', v_bugun)::date
        when 'tum' then date '2000-01-01'
    end;
    if v_bas is null then
        raise exception 'Geçersiz dönem';
    end if;
    if p_oyun is not null and p_oyun not in ('kesisim', 'bonservis', 'izgara', 'bingo', 'top10', 'kariyer') then  -- 067
        raise exception 'Geçersiz oyun';
    end if;

    with toplam as (
        select g.kullanici_id,
               sum(g.puan)::integer as puan,
               count(*)::integer as oyun,
               max(g.bitis_zamani) as son
        from public.kullanici_oyun_gecmisi g
        where g.puan is not null
          and g.tarih between v_bas and v_bugun
          and (p_oyun is null or split_part(g.oyun_tipi, '_', 1) = p_oyun)
        group by g.kullanici_id
    ),
    sirali as (
        select t.kullanici_id, t.puan, t.oyun,
               coalesce(p.takma_ad, public.varsayilan_ad(t.kullanici_id)) as ad,
               p.takma_ad is null as varsayilan,
               rank() over (order by t.puan desc)::integer as sira,
               row_number() over (order by t.puan desc, t.son asc) as n
        from toplam t
        left join public.profiller p on p.kullanici_id = t.kullanici_id
        where not coalesce(p.gizli, false)
    )
    select jsonb_build_object(
        'liste', coalesce((
            select jsonb_agg(jsonb_build_object('sira', s.sira, 'ad', s.ad, 'puan', s.puan, 'oyun', s.oyun,
                                                'ben', s.kullanici_id = v_kullanici,
                                                'kullanici_id', s.kullanici_id, 'varsayilan', s.varsayilan)
                             order by s.n)
            from sirali s where s.n <= v_adet), '[]'::jsonb),
        'ben', (
            select jsonb_build_object('sira', s.sira, 'ad', s.ad, 'puan', s.puan, 'oyun', s.oyun)
            from sirali s where s.kullanici_id = v_kullanici),
        'katilimci', (select count(*) from sirali))
    into v_sonuc;

    return v_sonuc;
end;
$$;

revoke execute on function public.liderlik_tablosu(text, text, integer) from public, anon;
grant execute on function public.liderlik_tablosu(text, text, integer) to authenticated;

-- 10) istatistiklerim (064): zorluk dağılımına 'kariyer'
create or replace function public.istatistiklerim()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
    with bugun as (
        select public.bugunun_tarihi() as gun
    ),
    kayitlar as (
        select split_part(g.oyun_tipi, '_', 1) as oyun,
               split_part(g.oyun_tipi, '_', 2) as zorluk,
               g.tarih,
               coalesce(g.skor, 0) as skor,
               coalesce(g.puan, 0) as puan
        from public.kullanici_oyun_gecmisi g, bugun b
        where g.kullanici_id = (select auth.uid())
          and g.durum = 'tamamlandi'
          and g.tarih <= b.gun
    ),
    oyunlar as (
        select k.oyun,
               count(distinct k.tarih)::integer as gun,
               round(avg(k.skor)::numeric, 1) as ortalama,
               max(k.skor) as en_iyi,
               sum(k.puan)::bigint as puan,
               array_agg(distinct k.tarih) as gunler
        from kayitlar k
        group by k.oyun
    ),
    dagilimlar as (
        select d.oyun, jsonb_agg(jsonb_build_object('skor', d.skor, 'sayi', d.sayi) order by d.skor) as dagilim
        from (select k.oyun, k.skor, count(*)::integer as sayi from kayitlar k group by k.oyun, k.skor) d
        group by d.oyun
    ),
    zorluklar as (
        select z.oyun, jsonb_object_agg(z.zorluk, z.sayi) as zorluk
        from (
            select k.oyun, k.zorluk, count(*)::integer as sayi
            from kayitlar k
            where k.oyun in ('kesisim', 'bonservis', 'izgara', 'kariyer') and k.zorluk in ('kolay', 'orta', 'zor')  -- 067
            group by k.oyun, k.zorluk
        ) z
        group by z.oyun
    ),
    satirlar as (
        select o.oyun,
               jsonb_build_object(
                   'gun', o.gun,
                   'ortalama', o.ortalama,
                   'en_iyi', o.en_iyi,
                   'puan', o.puan,
                   'seri', s.seri -> 'seri',
                   'en_uzun', s.seri -> 'en_uzun',
                   'koruma_hazir', s.seri -> 'koruma_hazir',
                   'son_koruma', s.seri -> 'son_koruma',
                   'dagilim', coalesce(d.dagilim, '[]'::jsonb)
               ) || case when z.zorluk is null then '{}'::jsonb else jsonb_build_object('zorluk', z.zorluk) end as veri
        from oyunlar o
        cross join bugun b
        cross join lateral (select public.seri_hesapla(o.gunler, b.gun) as seri) s
        left join dagilimlar d on d.oyun = o.oyun
        left join zorluklar z on z.oyun = o.oyun
    )
    select jsonb_build_object(
        'genel', (
            select jsonb_build_object('oyun', count(*), 'puan', coalesce(sum(k.puan), 0), 'ilk_gun', min(k.tarih))
            from kayitlar k
        ),
        'oyunlar', coalesce((select jsonb_object_agg(r.oyun, r.veri) from satirlar r), '{}'::jsonb)
    );
$$;

revoke execute on function public.istatistiklerim() from public, anon;
grant execute on function public.istatistiklerim() to authenticated;

-- 11) Hatalı yol bildirimi: cevap_bildir (056)
create or replace function public.cevap_bildir(
    p_oyun_id uuid,
    p_yer integer default null,
    p_oyuncu_id uuid default null,
    p_serbest_metin text default null,
    p_not text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    c_gunluk_sinir constant integer := 10;
    v_kullanici uuid := (select auth.uid());
    v_oyun_tipi text;
    v_soru jsonb;
    v_kutu_sayisi integer;
    v_metin text := nullif(btrim(p_serbest_metin), '');
    v_not text := nullif(btrim(p_not), '');
    v_bugun integer;
    v_kariyer boolean;  -- 067
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    select g.oyun_tipi, g.soru_verisi into v_oyun_tipi, v_soru
    from public.gunluk_oyunlar g
    where g.id = p_oyun_id;
    if v_oyun_tipi is null or not (v_oyun_tipi like 'izgara\_%' or v_oyun_tipi like 'bingo%' or v_oyun_tipi = 'top10'
                                   or v_oyun_tipi like 'kariyer\_%') then  -- 067
        raise exception 'Oyun bulunamadı' using hint = 'bildirim_oyun_yok';
    end if;
    v_kariyer := v_oyun_tipi like 'kariyer\_%';

    -- Bitmemiş oyunda bildirim alınmaz: bildirim cevap denemesine dönüşmesin
    if not exists (
        select 1 from public.kullanici_oyun_gecmisi k
        where k.kullanici_id = v_kullanici and k.oyun_id = p_oyun_id and k.durum = 'tamamlandi'
    ) then
        raise exception 'Bildirim sadece bitmiş oyunda yapılabilir' using hint = 'bildirim_oyun_bitmedi';
    end if;

    -- Yer: Izgara'da hücre, Bingo'da kartın kutusu, Kariyer'de soru (0–4), Top 10'da boş (bütün liste)
    if v_oyun_tipi = 'top10' then
        if p_yer is not null then
            raise exception 'Top 10''da yer seçilmez' using hint = 'bildirim_yer_gecersiz';
        end if;
    else
        v_kutu_sayisi := case
            when v_oyun_tipi like 'izgara\_%' then 9
            when v_kariyer and jsonb_typeof(v_soru) = 'array' then jsonb_array_length(v_soru)  -- 067
            when jsonb_typeof(v_soru -> 'hucreler') = 'array' then jsonb_array_length(v_soru -> 'hucreler')
            else 0
        end;
        if p_yer is null or p_yer < 0 or p_yer >= v_kutu_sayisi then
            raise exception 'Geçersiz yer' using hint = 'bildirim_yer_gecersiz';
        end if;
    end if;

    if p_oyuncu_id is null and v_metin is null then
        raise exception 'Oyuncu seçilmedi' using hint = 'bildirim_bos';
    end if;
    if char_length(v_metin) > 60 or char_length(v_not) > 200 then
        raise exception 'Metin çok uzun' using hint = 'bildirim_uzun';
    end if;
    if p_oyuncu_id is not null and not exists (select 1 from public.oyuncular o where o.id = p_oyuncu_id) then
        raise exception 'Oyuncu bulunamadı' using hint = 'bildirim_oyuncu_yok';
    end if;

    -- Aynı kullanıcının bildirimleri sırayla işlenir: aynı anda gelen iki bildirim sınırı aşamaz
    perform pg_advisory_xact_lock(hashtextextended('cevap_bildir:' || v_kullanici::text, 0));

    -- Aynı bildirim: sessizce alındı (sınıra sayılmaz)
    if exists (
        select 1 from public.cevap_bildirimleri b
        where b.kullanici_id = v_kullanici
          and b.oyun_id = p_oyun_id
          and b.yer is not distinct from p_yer::smallint
          and coalesce(b.oyuncu_id::text, 'metin:' || public.isim_sadelestir(b.serbest_metin))
              = coalesce(p_oyuncu_id::text, 'metin:' || public.isim_sadelestir(v_metin))
    ) then
        return jsonb_build_object('alindi', true);
    end if;

    -- Günlük sınır (Türkiye saatiyle bugün)
    select count(*) into v_bugun
    from public.cevap_bildirimleri b
    where b.kullanici_id = v_kullanici
      and b.olusturma_zamani >= (public.bugunun_tarihi()::timestamp at time zone 'Europe/Istanbul');
    if v_bugun >= c_gunluk_sinir then
        raise exception 'Bugün en fazla % bildirim yapılabilir', c_gunluk_sinir using hint = 'bildirim_siniri';
    end if;

    -- Kariyer'de serbest_metin kısa açıklamadır, oyuncu seçilse de saklanır (067)
    insert into public.cevap_bildirimleri (kullanici_id, oyun_id, oyun_tipi, yer, oyuncu_id, serbest_metin, kullanici_notu)
    values (v_kullanici, p_oyun_id, v_oyun_tipi, p_yer, p_oyuncu_id,
            case when p_oyuncu_id is null or v_kariyer then v_metin end, v_not)
    on conflict do nothing;

    return jsonb_build_object('alindi', true);
end;
$$;

revoke execute on function public.cevap_bildir(uuid, integer, uuid, text, text) from public, anon;
grant execute on function public.cevap_bildir(uuid, integer, uuid, text, text) to authenticated;

-- 12) Ön kontrol (056): Kariyer dalı en başta
create or replace function public.cevap_bildirimi_on_kontrol(p_id uuid)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
    v_b public.cevap_bildirimleri;
    v_soru jsonb;
    v_benzer text;
    v_metin_notu text;
    v_kulupler text;
    v_milli text;
    v_kariyer text;
    v_satir jsonb;
    v_sutun jsonb;
    v_satir_uyar boolean;
    v_sutun_uyar boolean;
    v_sira integer;
    v_hucreler smallint[];
    v_uyan_kutular text;
    v_sablon text;
    v_anahtar text;
    v_kaynak text;
    v_kaynak_url text;
    v_liste_sira text;
    v_cevap record;          -- 067
    v_kabul_isimler text;    -- 067
    v_asil_imza text;        -- 067
    v_oneri_imza text;       -- 067
    v_oneri_yolu text;       -- 067
begin
    select * into v_b from public.cevap_bildirimleri b where b.id = p_id;
    if not found then
        return null;
    end if;
    select g.soru_verisi into v_soru from public.gunluk_oyunlar g where g.id = v_b.oyun_id;

    -- 067: Kariyer (hatalı yol): sorunun yolu ve cevabı, önerilen oyuncunun bugünkü yolu ve imzası
    if v_b.oyun_tipi like 'kariyer\_%' then
        select c.oyuncu_id, c.kabul_edilen, o.isim::text as isim into v_cevap
        from public.kariyer_yolu_cevaplari c
        join public.oyuncular o on o.id = c.oyuncu_id
        where c.oyun_id = v_b.oyun_id and c.soru_index = v_b.yer;

        select string_agg(o.isim::text, ', ' order by o.isim) into v_kabul_isimler
        from unnest(v_cevap.kabul_edilen) as k (id)
        join public.oyuncular o on o.id = k.id
        where k.id <> v_cevap.oyuncu_id;

        select z.imza into v_asil_imza from public.kariyer_yolu_ozet z where z.oyuncu_id = v_cevap.oyuncu_id;

        if v_b.oyuncu_id is not null then
            select z.imza into v_oneri_imza from public.kariyer_yolu_ozet z where z.oyuncu_id = v_b.oyuncu_id;
            v_oneri_yolu := public.kariyer_oyuncu_yolu(v_b.oyuncu_id);
        end if;

        return concat_ws(' ',
            'Soru yolu: ' || coalesce(public.kariyer_yol_metni(v_soru -> v_b.yer::integer -> 'duraklar'), '?') || '.',
            'Cevap: ' || coalesce(v_cevap.isim, '?')
                || coalesce(' (aynı yol: ' || v_kabul_isimler || ')', '') || '.',
            'Cevabın bugünkü yolu: ' || coalesce(public.kariyer_oyuncu_yolu(v_cevap.oyuncu_id), 'yok') || '.',
            case when v_b.oyuncu_id is null then null
                 else 'Önerilen oyuncunun yolu: ' || coalesce(v_oneri_yolu, 'yok') || '. '
                      || case when v_oneri_imza is null then 'İmzası yok.'
                              when v_oneri_imza = v_asil_imza then 'İmzası cevabınkiyle aynı.'
                              else 'İmzası cevabınkinden farklı.' end end,
            case when v_b.serbest_metin is null then null else 'Açıklama: "' || v_b.serbest_metin || '".' end);
    end if;

    -- Aramadan seçilmeyen isim: bizde aynı (sadeleştirilmiş) isimde oyuncu var mı
    if v_b.oyuncu_id is null then
        select string_agg(x.isim, ', ' order by x.isim) into v_benzer
        from (
            select o.isim::text as isim
            from public.oyuncular o
            where o.isim_sade = public.isim_sadelestir(v_b.serbest_metin)
            order by o.isim
            limit 3
        ) x;
        v_metin_notu := 'Aramadan seçilmedi (yazılan isim). '
            || case when v_benzer is null then 'Bizde bu isimde oyuncu yok.' else 'Aynı isimli kayıt var: ' || v_benzer || '.' end;
    end if;

    -- Top 10: listenin şablonu ve kaynağı; oyuncu listede mi
    if v_b.oyun_tipi = 'top10' then
        select t.sablon, t.anahtar, bk.kaynak, bk.kaynak_url
        into v_sablon, v_anahtar, v_kaynak, v_kaynak_url
        from public.top10_sorulari t
        left join public.top10_bankasi bk on bk.id = t.banka_id
        where t.oyun_id = v_b.oyun_id;

        if v_b.oyuncu_id is not null then
            select string_agg(c.sira::text, ', ' order by c.sira) into v_liste_sira
            from public.top10_cevaplari c
            join public.oyuncular o on o.id = v_b.oyuncu_id
            where c.oyun_id = v_b.oyun_id and c.oyuncu_isim = o.isim;
        end if;

        return concat_ws(' ',
            v_metin_notu,
            'Şablon: ' || coalesce(v_sablon || ' (' || v_anahtar || ')', 'bilinmiyor') || '.',
            'Kaynak: ' || coalesce(v_kaynak_url, v_kaynak, 'veri') || '.',
            case when v_b.oyuncu_id is null then null
                 when v_liste_sira is null then 'Oyuncu listede yok.'
                 else 'Oyuncu listede (sıra ' || v_liste_sira || ').' end);
    end if;

    if v_b.oyuncu_id is null then
        return v_metin_notu;
    end if;

    -- Oyuncunun bizdeki kulüpleri (ilk geldiği yıla göre) ve milli takımı
    select string_agg(x.isim, ', ' order by x.ilk nulls last, x.isim) into v_kulupler
    from (
        select k.isim::text as isim, min(kg.baslangic_yili) as ilk
        from public.kariyer_gecmisi kg
        join public.kulupler k on k.id = kg.kulup_id
        where kg.oyuncu_id = v_b.oyuncu_id
        group by k.isim
    ) x;
    select string_agg(m.milli_takim_isim || ' (' || m.mac_sayisi || ' maç)', ', ' order by m.mac_sayisi desc)
    into v_milli
    from public.milli_takim_kariyeri m
    where m.oyuncu_id = v_b.oyuncu_id;
    v_kariyer := 'Bizdeki kulüpleri: ' || coalesce(v_kulupler, 'yok') || '. Milli takım: ' || coalesce(v_milli, 'yok') || '.';

    -- Izgara: satır ve sütun başlığına uyuyor mu
    if v_b.oyun_tipi like 'izgara\_%' then
        v_satir := v_soru -> 'satirlar' -> (v_b.yer / 3)::integer;
        v_sutun := v_soru -> 'sutunlar' -> (v_b.yer % 3)::integer;
        v_satir_uyar := exists (select 1 from public.izgara_baslik_oyunculari(v_satir) x(id) where x.id = v_b.oyuncu_id);
        v_sutun_uyar := exists (select 1 from public.izgara_baslik_oyunculari(v_sutun) x(id) where x.id = v_b.oyuncu_id);
        if v_satir_uyar and v_sutun_uyar then
            return 'İki başlığa da uyuyor: veri tamam görünüyor (kutu başka oyuncuyla dolmuş ya da oyuncu başka kutuya '
                || 'yerleşmiş olabilir).';
        end if;
        return format('Satır (%s): %s. Sütun (%s): %s. ',
                      v_satir ->> 'isim', case when v_satir_uyar then 'uyuyor' else 'UYMUYOR' end,
                      v_sutun ->> 'isim', case when v_sutun_uyar then 'uyuyor' else 'UYMUYOR' end)
            || v_kariyer;
    end if;

    -- Bingo: oyuncu destede mi, o kutuyla eşleşmesi var mı
    select e.sira::integer into v_sira
    from jsonb_array_elements(v_soru -> 'oyuncular') with ordinality as e (oyuncu, sira)
    where e.oyuncu ->> 'id' = v_b.oyuncu_id::text
    limit 1;
    if v_sira is null then
        return 'Oyuncu bu kartın destesinde değil. ' || v_kariyer;
    end if;

    select be.hucreler into v_hucreler
    from public.bingo_eslesmeleri be
    where be.oyun_id = v_b.oyun_id and be.sira = v_sira;
    if v_b.yer = any (v_hucreler) then
        return 'Eşleşme var: oyuncu bu kutuya uyuyor (kutu başka oyuncuyla dolmuş olabilir).';
    end if;

    select string_agg(coalesce(v_soru -> 'hucreler' -> h.kutu::integer ->> 'isim', h.kutu::text), ', ' order by h.kutu)
    into v_uyan_kutular
    from unnest(v_hucreler) as h (kutu);
    return format('Bu kutuyla eşleşmesi yok (destede %s. oyuncu; uyduğu kutular: %s). ', v_sira, coalesce(v_uyan_kutular, 'yok'))
        || v_kariyer;
end;
$$;

revoke execute on function public.cevap_bildirimi_on_kontrol(uuid) from public, anon, authenticated;
grant execute on function public.cevap_bildirimi_on_kontrol(uuid) to service_role;

-- 13) Rapor (056): Kariyer'de yer adı sorunun yolu
create or replace function public.cevap_bildirimleri_raporu()
returns table (
    id uuid,
    olusturma_zamani timestamptz,
    oyun_id uuid,
    oyun_tipi text,
    tarih date,
    yer integer,
    yer_adi text,
    oyuncu_id uuid,
    oyuncu_isim text,
    serbest_metin text,
    kullanici_notu text,
    cevap_anahtari text,
    bildiren_sayisi integer,
    on_kontrol text)
language sql
stable
security definer
set search_path = ''
as $$
    with yeni as (
        select b.*,
               coalesce(b.oyuncu_id::text, 'metin:' || public.isim_sadelestir(b.serbest_metin)) as anahtar
        from public.cevap_bildirimleri b
        where b.durum = 'yeni'
    )
    select y.id,
           y.olusturma_zamani,
           y.oyun_id,
           y.oyun_tipi,
           g.tarih,
           y.yer::integer,
           case
               when y.yer is null then null
               when y.oyun_tipi like 'kariyer\_%' then  -- 067: sorunun yolu
                   coalesce(public.kariyer_yol_metni(g.soru_verisi -> y.yer::integer -> 'duraklar'), '?')
               when y.oyun_tipi like 'izgara\_%' then
                   coalesce(g.soru_verisi -> 'satirlar' -> (y.yer / 3)::integer ->> 'isim', '?') || ' × '
                   || coalesce(g.soru_verisi -> 'sutunlar' -> (y.yer % 3)::integer ->> 'isim', '?')
               else coalesce(g.soru_verisi -> 'hucreler' -> y.yer::integer ->> 'isim', '?')
           end,
           y.oyuncu_id,
           o.isim::text,
           y.serbest_metin,
           y.kullanici_notu,
           y.anahtar,
           (count(*) over (partition by y.oyun_id, y.yer, y.anahtar))::integer,
           public.cevap_bildirimi_on_kontrol(y.id)
    from yeni y
    join public.gunluk_oyunlar g on g.id = y.oyun_id
    left join public.oyuncular o on o.id = y.oyuncu_id
    order by y.olusturma_zamani, y.id;
$$;

revoke execute on function public.cevap_bildirimleri_raporu() from public, anon, authenticated;
grant execute on function public.cevap_bildirimleri_raporu() to service_role;

commit;

-- PostgREST yeni fonksiyonları hemen görsün
notify pgrst, 'reload schema';
