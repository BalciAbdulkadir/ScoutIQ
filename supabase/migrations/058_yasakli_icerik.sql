-- 058: yasaklı içerik (İsrail ve yasaklı oyuncular)
-- Supabase SQL Editor'da tek seferde çalıştırılır. Hata olursa hiçbir değişiklik uygulanmaz.
-- 056_cevap_bildirimleri.sql'den sonra çalıştırılmalıdır (057 forma_numaralari branch'inde ayrıldı; ikisi birbirinden
-- bağımsızdır, hangisi önce birleşirse o önce çalışır). Tekrar çalıştırılabilir: tablolar "if not exists", ilk satırlar
-- "on conflict do nothing", fonksiyonlar "create or replace".
--
-- SIRA: Eski uygulamayı bozmaz (fonksiyon imzaları, dönüş tipleri ve izinleri aynı).
--   PR main'e birleşir → bu dosya çalıştırılır → backend imajı yeniden yüklenir (gece işi yasaklı listeyi okuyamazsa
--   hata verir, bu yüzden backend bu dosyadan SONRA yüklenir) → bir kez "dotnet run -- --top10-banka-doldur"
--   (bankadaki yasaklı satırlı listeler red / yasakli_icerik olur; bu dosya da mevcut bankayı aşağıda işaretler).
--
-- Kural (CLAUDE.md madde 7, 5 Aralık 2026 kararı):
--   - İsrail milli takımı, kulüpleri ve ligi hiçbir oyunda başlık, kategori ya da soru olmaz. İsrail uyruklu oyuncular
--     normal cevap olarak kalır: yasakli_ulkeler sadece başlıkları etkiler, oyuncuları etkilemez.
--   - yasakli_oyuncular'daki oyuncular hiçbir oyunda başlık, cevap, satır, deste ya da öneri olarak çıkmaz. Top 10'da
--     böyle bir satır içeren liste bütünüyle reddedilir.
--   - Geçmiş oyunlar ve skorlar değişmez.
--
-- YENİ YASAKLI OYUNCU EKLEMEK (numaralı bir SQL dosyasıyla, madde 23):
--   insert into public.yasakli_oyuncular (oyuncu_id, sebep) values ('<uuid>', '<sebep>');
--   Bir sonraki gece işinden itibaren etkilidir: oyuncu Kesişim, Izgara, Bingo ve Bonservis verisinden düşer, Top 10'da
--   satırlarından biri o olan liste (onaylı olsa bile) seçilmez. Bankanın red olarak işaretlenmesi için bir kez
--   --top10-banka-doldur çalıştırılır. Uygulamadaki öneri listesi ve cevap kontrolü hemen etkilenir.
--
-- Yeni:
--   yasakli_oyuncular : yasaklı oyuncular. RLS açık, politika yok: uygulama okuyamaz (sıfır satır görür), backend secret
--                       anahtarla okur. Tablo yetkisi kaldırılmadı: güvenliği RLS sağlar; get_ortak_oyuncular (000,
--                       security invoker) uygulamadan çağrılırsa izin hatası yerine boş görsün.
--   yasakli_ulkeler   : başlık olamayan ülkeler (milli takım, kulüp, lig), oyuncular.uyruk ve
--                       milli_takim_kariyeri.milli_takim_isim ile aynı yazımda (Transfermarkt İngilizcesi). RLS açık,
--                       politika yok. Oyuncuları etkilemez.
--   yasakli_oyuncu_mu(oyuncu_id) -> boolean ve yasakli_oyuncu_idleri() -> setof uuid: sadece service_role (backend).
--                       Uygulamanın fonksiyonları bunları çağırmaz, tabloyu doğrudan okur (security definer).
--
-- Değişen fonksiyonlar (en son tanımları aynen kopyalandı, sadece yasaklı oyuncu elendi; "-- 058" ile işaretli):
--   oyuncu_ara (048), kesisim_cevap_kontrol (019), kesisim_cevap (040), get_ortak_oyuncular (000),
--   kesisim_ornek_cevaplar (037), izgara_baslik_oyunculari (054), izgara_lig_oyunculari (054), izgara_tahmin (046),
--   izgara_ornek_cevaplar (037), bingo_ornek_cevaplar (037), top10_tahmin_cevap (055).
--   izgara_baslik_oyunculari ve izgara_lig_oyunculari security invoker'dır ama uygulamaya kapalıdır (054): sadece
--   security definer fonksiyonlardan ve backend'den (service_role) çağrılır, bu yüzden yasaklı tabloyu görürler.
--   Yasaklı oyuncu tahmin edilirse "listede / hücrede / çiftte yok" gibi davranılır, ayrı hata mesajı yoktur.
--
-- Top 10 bankası: durumu red olmayan ve satırlarından birinin cevabı yasaklı oyuncu olan ya da konusu yasaklı ülke olan
--   (anahtarın '|' ile ayrılan bir parçası yasaklı ülke, ya da başlıkta İsrail geçen) listeler red / yasakli_icerik olur,
--   elle_karar işaretlenir.
--
-- Kontrol (çalıştırdıktan sonra):
--   select o.isim, o.transfermarkt_id from public.yasakli_oyuncular y join public.oyuncular o on o.id = y.oyuncu_id;
--                                                     -> Hakan Şükür, Arif Erdem + veride bulunan 5 ek isim (en fazla 7)
--   select ulke from public.yasakli_ulkeler;                                                               -> Israel
--   select relrowsecurity from pg_class where relname in ('yasakli_oyuncular', 'yasakli_ulkeler');        -> true, true
--   select count(*) from pg_policies where tablename in ('yasakli_oyuncular', 'yasakli_ulkeler');          -> 0
--   select has_function_privilege('authenticated', 'public.yasakli_oyuncu_idleri()', 'execute');          -> false
--   select has_function_privilege('service_role', 'public.yasakli_oyuncu_idleri()', 'execute');           -> true
--   select has_function_privilege('authenticated', 'public.kesisim_cevap_kontrol(uuid, integer, uuid)', 'execute');  -> false (036)
--   select has_function_privilege('authenticated', 'public.izgara_tahmin(uuid, uuid, integer, boolean)', 'execute'); -> true
--   select count(*) from public.oyuncu_ara('hakan sukur') where isim ilike 'Hakan Şükür';                  -> 0
--   select count(*) from public.top10_bankasi where durum_nedeni = 'yasakli_icerik';

begin;

-- 1) Yasaklı oyuncular
create table if not exists public.yasakli_oyuncular (
    oyuncu_id uuid primary key references public.oyuncular (id) on delete cascade,
    sebep text,
    eklenme timestamptz not null default now()
);

alter table public.yasakli_oyuncular enable row level security;

-- İlk yasaklı oyuncular (celal SQL ile doğruladı, 5 Aralık 2026):
--   0b74a521-1b50-4f84-8aab-dad400b2c391 : Hakan Şükür (Transfermarkt 3363)
--   657a9b35-0a6d-44a1-985b-c5f384d8720b : Arif Erdem (Transfermarkt 3377)
insert into public.yasakli_oyuncular (oyuncu_id, sebep) values
    ('0b74a521-1b50-4f84-8aab-dad400b2c391', 'celal kararı 5 Aralık 2026'),
    ('657a9b35-0a6d-44a1-985b-c5f384d8720b', 'celal kararı 5 Aralık 2026')
on conflict do nothing;

-- Ek yasaklı oyuncular (celal kararı 5 Aralık 2026). Kimlikleri repoda olmadığı için isimle (isim_sadelestir, 003)
-- bulunur: aynı isimde birden fazla oyuncu varsa dosya hata verip hiçbir şey uygulanmaz (yerine kimlik yazılmalı);
-- hiç yoksa uyarı (notice) verilir, oyuncu veride olmadığı için oyunlarda da çıkamaz.
do $$
declare
    v_isim text;
    v_sayi integer;
begin
    foreach v_isim in array array['Zafer Biryol', 'İsmail Demiriz', 'Bekir İrtegün', 'Uğur Boral', 'Ömer Çatkıç'] loop
        select count(*) into v_sayi from public.oyuncular o where o.isim_sade = public.isim_sadelestir(v_isim);
        if v_sayi > 1 then
            raise exception '058: "%" isminde % oyuncu var, yasakli_oyuncular''a kimlikle eklenmeli', v_isim, v_sayi;
        elsif v_sayi = 0 then
            raise notice '058: "%" oyuncular tablosunda yok, eklenmedi', v_isim;
        else
            insert into public.yasakli_oyuncular (oyuncu_id, sebep)
            select o.id, 'celal kararı 5 Aralık 2026'
            from public.oyuncular o
            where o.isim_sade = public.isim_sadelestir(v_isim)
            on conflict do nothing;
        end if;
    end loop;
end;
$$;

-- 2) Yasaklı ülkeler: sadece başlıklar (milli takım, kulüp, lig); oyuncuları etkilemez
create table if not exists public.yasakli_ulkeler (
    ulke text primary key
);

alter table public.yasakli_ulkeler enable row level security;

insert into public.yasakli_ulkeler (ulke) values ('Israel')
on conflict do nothing;

-- 3) Backend'in okuması için (sadece service_role). Uyruğa bakılmaz: İsrail uyruklu oyuncular serbesttir.
create or replace function public.yasakli_oyuncu_mu(p_oyuncu_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
    select exists (select 1 from public.yasakli_oyuncular y where y.oyuncu_id = p_oyuncu_id);
$$;

revoke execute on function public.yasakli_oyuncu_mu(uuid) from public, anon, authenticated;
grant execute on function public.yasakli_oyuncu_mu(uuid) to service_role;

-- Gece işi bütün yasaklı oyuncuları tek seferde okur
create or replace function public.yasakli_oyuncu_idleri()
returns setof uuid
language sql
stable
security definer
set search_path = ''
as $$
    select y.oyuncu_id from public.yasakli_oyuncular y order by y.oyuncu_id;
$$;

revoke execute on function public.yasakli_oyuncu_idleri() from public, anon, authenticated;
grant execute on function public.yasakli_oyuncu_idleri() to service_role;

-- 4) Uygulamanın ve backend'in fonksiyonları. İzin satırı yazılmadı: create or replace mevcut izinleri korur.

-- oyuncu_ara (048): yasaklı oyuncu öneri listesinde hiç çıkmaz. Aynı isimli yasaklı olmayan oyuncu çıkmaya devam eder
-- (süzme gruplamadan önce yapılır).
create or replace function public.oyuncu_ara(p_arama text)
returns table (id uuid, isim text, foto_url text)
language sql
stable
security definer
set search_path = ''
as $$
    with arama as (
        select public.isim_sadelestir(p_arama) as metin,
               -- Kelimeleri korunmuş hali: "Arda Gü" -> "arda gu"
               ltrim(public.isim_kelimeleri(p_arama)) as kelimeler
    )
    select (array_agg(o.id order by
                case coalesce(o.kademe_override, o.kademe)
                    when 'unlu' then 0 when 'bilinen' then 1 when 'diger' then 2 else 3 end,
                o.bilinirlik desc nulls last,
                o.foto_url is null,
                o.id))[1] as id,
           o.isim::text,
           (array_agg(o.foto_url order by
                case coalesce(o.kademe_override, o.kademe)
                    when 'unlu' then 0 when 'bilinen' then 1 when 'diger' then 2 else 3 end,
                o.bilinirlik desc nulls last,
                o.foto_url is null,
                o.id))[1] as foto_url
    from public.oyuncular o, arama a
    where length(a.metin) >= 2
      and o.isim_sade like '%' || a.metin || '%'
      and not exists (select 1 from public.yasakli_oyuncular y where y.oyuncu_id = o.id)  -- 058
    group by o.isim, o.isim_kelimeler, a.kelimeler
    order by
        -- İsimdeki bir kelime yazılanla başlıyor mu (kelimeler sadece harf, rakam ve boşluk: like için güvenli)
        o.isim_kelimeler like '% ' || a.kelimeler || '%' desc,
        min(case coalesce(o.kademe_override, o.kademe)
                when 'unlu' then 0
                when 'bilinen' then 1
                when 'diger' then 2
                else 3
            end),
        max(o.bilinirlik) desc nulls last,
        o.isim
    limit 8;
$$;

-- kesisim_cevap_kontrol (019): yasaklı oyuncu doğru sayılmaz, aynı isimli yasaklı kayıt da cevap olmaz. İzinler
-- değişmez (036'da authenticated'dan kaldırıldı; create or replace mevcut izinleri korur, grant yazılmadı).
create or replace function public.kesisim_cevap_kontrol(p_oyun_id uuid, p_soru_index integer, p_oyuncu_id uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
    v_soru jsonb;
    v_isim text;
begin
    if (select auth.uid()) is null then
        raise exception 'Giriş yapılmamış';
    end if;

    select isim into v_isim from public.oyuncular where id = p_oyuncu_id;
    if v_isim is null then
        return false;
    end if;

    -- Yasaklı oyuncu (058): çiftte yokmuş gibi yanlış
    if exists (select 1 from public.yasakli_oyuncular y where y.oyuncu_id = p_oyuncu_id) then
        return false;
    end if;

    select soru_verisi -> p_soru_index into v_soru
    from public.gunluk_oyunlar
    where id = p_oyun_id
      and oyun_tipi like 'kesisim%'
      and tarih <= public.bugunun_tarihi();

    if v_soru is null then
        return false;
    end if;

    return exists (
        select 1
        from public.kariyer_gecmisi ka
        join public.kariyer_gecmisi kb on kb.oyuncu_id = ka.oyuncu_id
        join public.oyuncular o on o.id = ka.oyuncu_id
        where ka.kulup_id = (v_soru ->> 'kulup_a_id')::uuid
          and kb.kulup_id = (v_soru ->> 'kulup_b_id')::uuid
          and o.isim = v_isim
          and not exists (select 1 from public.yasakli_oyuncular y where y.oyuncu_id = o.id)
    );
end;
$$;

-- kesisim_cevap (040): kontrol kesisim_cevap_kontrol'de; yasaklı oyuncu burada da ayrıca yanlış sayılır.
create or replace function public.kesisim_cevap(p_oyun_id uuid, p_soru_index integer, p_oyuncu_id uuid)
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
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    select soru_verisi, jsonb_array_length(soru_verisi) into v_sorular, v_soru_sayisi
    from public.gunluk_oyunlar
    where id = p_oyun_id and oyun_tipi like 'kesisim%' and tarih <= public.bugunun_tarihi();
    if v_soru_sayisi is null then
        raise exception 'Oyun bulunamadı';
    end if;

    select isim into v_isim from public.oyuncular where id = p_oyuncu_id;
    if v_isim is null then
        raise exception 'Oyuncu bulunamadı';
    end if;

    v_kayit := public.acik_kaydi_al(v_kullanici, p_oyun_id);
    if v_kayit is null then
        raise exception 'Oyun açık değil';
    end if;
    v_skor := (v_kayit ->> 'skor')::integer;
    v_ilerleme := v_kayit -> 'ilerleme';

    if (v_kayit ->> 'sure_doldu')::boolean then
        return jsonb_build_object('dogru', false, 'skor', v_skor, 'bitti', true, 'sure_doldu', true, 'siradaki_soru', null);
    end if;

    if p_soru_index <> jsonb_array_length(v_ilerleme) or p_soru_index >= v_soru_sayisi then
        raise exception 'Sıra hatalı' using hint = 'soru_sira';
    end if;

    v_dogru := public.kesisim_cevap_kontrol(p_oyun_id, p_soru_index, p_oyuncu_id)
               and not exists (select 1 from public.yasakli_oyuncular y where y.oyuncu_id = p_oyuncu_id);  -- 058
    v_skor := v_skor + case when v_dogru then c_puan else 0 end;
    v_ilerleme := v_ilerleme || jsonb_build_array(jsonb_build_object('dogru', v_dogru, 'cevap', v_isim));
    v_bitti := jsonb_array_length(v_ilerleme) >= v_soru_sayisi;

    update public.kullanici_oyun_gecmisi
    set skor = v_skor,
        ilerleme = v_ilerleme,
        durum = case when v_bitti then 'tamamlandi' else durum end
    where kullanici_id = v_kullanici and oyun_id = p_oyun_id and durum = 'basladi';

    return jsonb_build_object('dogru', v_dogru, 'skor', v_skor, 'bitti', v_bitti, 'sure_doldu', false,
                              'siradaki_soru', case when v_bitti then null else v_sorular -> (p_soru_index + 1) end);
end;
$$;

-- get_ortak_oyuncular (000): yasaklı oyuncu dönmez. (Uygulamada zaten boş döner: kariyer_gecmisi kapalı, 040.)
create or replace function public.get_ortak_oyuncular(kulup_a_id uuid, kulup_b_id uuid)
 returns table(oyuncu_id uuid, oyuncu_isim character varying, uyruk character varying)
 language plpgsql
as $function$
BEGIN
    RETURN QUERY
    SELECT DISTINCT o.id, o.isim, o.uyruk
    FROM oyuncular o
    INNER JOIN kariyer_gecmisi kg1 ON o.id = kg1.oyuncu_id
    INNER JOIN kariyer_gecmisi kg2 ON o.id = kg2.oyuncu_id
    WHERE kg1.kulup_id = kulup_a_id
      AND kg2.kulup_id = kulup_b_id
      AND NOT EXISTS (SELECT 1 FROM public.yasakli_oyuncular y WHERE y.oyuncu_id = o.id);  -- 058
END;
$function$;

-- kesisim_ornek_cevaplar (037): örnek cevap yasaklı oyuncu olmaz.
create or replace function public.kesisim_ornek_cevaplar(p_oyun_id uuid)
returns table (soru_index integer, oyuncu_isim text)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
    if (select auth.uid()) is null then
        raise exception 'Giriş yapılmamış';
    end if;

    if not exists (
        select 1
        from public.kullanici_oyun_gecmisi g
        where g.kullanici_id = (select auth.uid())
          and g.oyun_id = p_oyun_id
          and g.durum = 'tamamlandi'
    ) then
        return;
    end if;

    return query
    select (s.idx - 1)::integer,
           (
               select o.isim::text
               from public.kariyer_gecmisi ka
               join public.kariyer_gecmisi kb on kb.oyuncu_id = ka.oyuncu_id
               join public.oyuncular o on o.id = ka.oyuncu_id
               where ka.kulup_id = (s.soru ->> 'kulup_a_id')::uuid
                 and kb.kulup_id = (s.soru ->> 'kulup_b_id')::uuid
                 and not exists (select 1 from public.yasakli_oyuncular y where y.oyuncu_id = o.id)  -- 058
               order by o.bilinirlik desc nulls last, o.toplam_bonservis desc, o.isim
               limit 1
           )
    from public.gunluk_oyunlar go,
         jsonb_array_elements(go.soru_verisi) with ordinality as s(soru, idx)
    where go.id = p_oyun_id
      and go.oyun_tipi like 'kesisim%'
      and go.tarih <= public.bugunun_tarihi(); -- gelecek tarihli oyunun cevabı dönmez (037)
end;
$$;

-- izgara_baslik_oyunculari (054): başlığın oyuncularından yasaklılar çıkar. izgara_tahmin, izgara_ornek_cevaplar ve
-- cevap_bildirimi_on_kontrol (056) bunu kullanır. İzin değişmez (054: sadece sahibi).
create or replace function public.izgara_baslik_oyunculari(p_baslik jsonb)
returns setof uuid
language sql
stable
set search_path = ''
as $$
    select x.oyuncu_id
    from (
    select k.oyuncu_id
    from public.kariyer_gecmisi k
    where p_baslik ->> 'tip' = 'kulup'
      and k.kulup_id = (p_baslik ->> 'id')::uuid
    union
    select m.oyuncu_id
    from public.milli_takim_kariyeri m
    where p_baslik ->> 'tip' = 'milli'
      and m.milli_takim_tm_id = p_baslik ->> 'tm_id'
    union
    select s.oyuncu_id
    from public.oyuncu_sezon_istatistikleri s
    where p_baslik ->> 'tip' = 'lig'
      and s.turnuva_id = p_baslik ->> 'tm_id'
      and s.mac >= 1
    union
    select o.id
    from public.oyuncular o
    join public.ulke_kitalari u on u.ulke = o.uyruk
    where p_baslik ->> 'tip' = 'kita'
      and u.kita = p_baslik ->> 'tm_id'
    union
    select b.oyuncu_id
    from public.basari_kategorileri bk
    join public.oyuncu_basarilari b on b.baslik = any (bk.tm_basliklari)
    where p_baslik ->> 'tip' = 'basari'
      and bk.anahtar = p_baslik ->> 'tm_id'
    union
    select t.oyuncu_id
    from public.transferler t
    where p_baslik ->> 'tip' = 'transfer'
      and p_baslik ->> 'tm_id' = 'transfer_80m'
      and t.bedel >= 80000000
    ) x(oyuncu_id)
    where not exists (select 1 from public.yasakli_oyuncular y where y.oyuncu_id = x.oyuncu_id);  -- 058
$$;

-- izgara_lig_oyunculari (054): backend'in lig başlıkları için; yasaklı oyuncu sayılmaz. İzin değişmez (service_role).
create or replace function public.izgara_lig_oyunculari(p_ligler text[], p_min_mac integer)
returns table (turnuva_id text, oyuncular uuid[], oynayanlar uuid[])
language sql
stable
set search_path = ''
as $$
    with toplam as (
        select s.turnuva_id, s.oyuncu_id, sum(s.mac) as mac
        from public.oyuncu_sezon_istatistikleri s
        where s.turnuva_id = any (p_ligler)
          and not exists (select 1 from public.yasakli_oyuncular y where y.oyuncu_id = s.oyuncu_id)  -- 058
        group by s.turnuva_id, s.oyuncu_id
    )
    select t.turnuva_id,
           array_agg(t.oyuncu_id) filter (where t.mac >= 1),
           coalesce(array_agg(t.oyuncu_id) filter (where t.mac >= p_min_mac), '{}')
    from toplam t
    group by t.turnuva_id;
$$;

-- izgara_tahmin (046): yasaklı oyuncu hiçbir hücreye uymaz, yanlış tahmin sayılır (ayrı mesaj yok). İmza, varsayılan
-- değerler ve izinler aynı (create or replace izinleri korur).
create or replace function public.izgara_tahmin(
    p_oyun_id uuid,
    p_oyuncu_id uuid,
    p_hucre integer default null,
    p_kutu_sor boolean default false)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_kullanici uuid := (select auth.uid());
    v_isim text;
    v_foto text;
    v_tahta jsonb;
    v_tahmin_sayisi integer;
    v_hucre integer;
    v_hucreler integer[];
    v_skor integer;
    v_bitti boolean;
    v_bitis timestamptz;
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    select isim, foto_url into v_isim, v_foto from public.oyuncular where id = p_oyuncu_id;
    if v_isim is null then
        raise exception 'Oyuncu bulunamadı';
    end if;

    select soru_verisi into v_tahta
    from public.gunluk_oyunlar
    where id = p_oyun_id
      and oyun_tipi like 'izgara\_%'
      and tarih <= public.bugunun_tarihi();
    if v_tahta is null then
        raise exception 'Oyun bulunamadı';
    end if;

    -- Kayıt kilitlenir: aynı anda gelen iki tahmin sırayla işlenir
    perform 1
    from public.kullanici_oyun_gecmisi
    where kullanici_id = v_kullanici
      and oyun_id = p_oyun_id
      and durum = 'basladi'
    for update;
    if not found then
        raise exception 'Oyun açık değil';
    end if;

    select count(*), count(hucre) into v_tahmin_sayisi, v_skor
    from public.izgara_tahminleri
    where kullanici_id = v_kullanici and oyun_id = p_oyun_id;

    -- Süre dolduysa (3 saniye toleransla) tahmin kabul edilmez, oyun o anki skorla biter
    select s.baslangic + make_interval(secs => s.sure_saniye + 3) into v_bitis
    from public.izgara_sureleri s
    where s.kullanici_id = v_kullanici and s.oyun_id = p_oyun_id;

    if v_bitis is not null and now() > v_bitis then
        update public.kullanici_oyun_gecmisi
        set skor = v_skor, durum = 'tamamlandi'
        where kullanici_id = v_kullanici
          and oyun_id = p_oyun_id
          and durum = 'basladi';

        return jsonb_build_object(
            'dogru', false, 'secim', false, 'hucre', null, 'tekrar', false, 'oyuncu_isim', v_isim, 'foto_url', v_foto,
            'skor', v_skor, 'bitti', true, 'sure_doldu', true);
    end if;

    -- Aynı oyuncu ikinci kez yazılırsa tahmin sayılmaz
    if exists (
        select 1 from public.izgara_tahminleri
        where kullanici_id = v_kullanici and oyun_id = p_oyun_id and oyuncu_isim = v_isim
    ) then
        return jsonb_build_object(
            'dogru', false, 'secim', false, 'hucre', null, 'tekrar', true, 'oyuncu_isim', v_isim, 'foto_url', v_foto,
            'skor', v_skor, 'bitti', false, 'sure_doldu', false);
    end if;

    -- Oyuncunun uyduğu boş hücrelerin hepsi, en az cevabı olandan başlayarak
    select coalesce(array_agg(h order by (v_tahta -> 'cevap_sayilari' ->> h)::integer, h), '{}')
    into v_hucreler
    from generate_series(0, 8) as h
    where not exists (
              select 1 from public.izgara_tahminleri t
              where t.kullanici_id = v_kullanici and t.oyun_id = p_oyun_id and t.hucre = h
          )
      and not exists (select 1 from public.yasakli_oyuncular y where y.oyuncu_id = p_oyuncu_id)  -- 058
      and exists (
              select 1
              from public.izgara_baslik_oyunculari(v_tahta -> 'satirlar' -> (h / 3)) s(oyuncu_id)
              join public.izgara_baslik_oyunculari(v_tahta -> 'sutunlar' -> (h % 3)) u(oyuncu_id) using (oyuncu_id)
              join public.oyuncular o on o.id = s.oyuncu_id
              where o.isim = v_isim
                and not exists (select 1 from public.yasakli_oyuncular y where y.oyuncu_id = o.id)
          );

    if p_hucre is not null then
        -- Kullanıcının seçtiği kutu: oyuncunun uyduğu boş kutulardan biri olmalı
        if not (p_hucre = any(v_hucreler)) then
            raise exception 'Kutu uygun değil' using hint = 'izgara_kutu';
        end if;
        v_hucre := p_hucre;
    elsif p_kutu_sor and cardinality(v_hucreler) > 1 then
        -- Birden fazla boş kutuya uyuyor: kayıt yapılmaz, tahmin sayılmaz, kullanıcı kutuyu seçer
        return jsonb_build_object(
            'dogru', false, 'secim', true, 'hucreler', to_jsonb(v_hucreler), 'hucre', null, 'tekrar', false,
            'oyuncu_isim', v_isim, 'foto_url', v_foto, 'skor', v_skor, 'bitti', false, 'sure_doldu', false);
    else
        -- Eski davranış (eski uygulama sürümü ve tek kutuya uyan oyuncu): en az cevabı olan kutu, yoksa yanlış
        v_hucre := v_hucreler[1];
    end if;

    insert into public.izgara_tahminleri (kullanici_id, oyun_id, sira, oyuncu_id, oyuncu_isim, hucre)
    values (v_kullanici, p_oyun_id, v_tahmin_sayisi + 1, p_oyuncu_id, v_isim, v_hucre);

    v_skor := v_skor + (v_hucre is not null)::integer;
    v_bitti := v_skor = 9;

    update public.kullanici_oyun_gecmisi
    set skor = v_skor,
        durum = case when v_bitti then 'tamamlandi' else durum end
    where kullanici_id = v_kullanici
      and oyun_id = p_oyun_id
      and durum = 'basladi';

    return jsonb_build_object(
        'dogru', v_hucre is not null, 'secim', false, 'hucre', v_hucre, 'tekrar', false, 'oyuncu_isim', v_isim, 'foto_url', v_foto,
        'skor', v_skor, 'bitti', v_bitti, 'sure_doldu', false);
end;
$$;

-- izgara_ornek_cevaplar (037): örnek cevap yasaklı oyuncu olmaz.
create or replace function public.izgara_ornek_cevaplar(p_oyun_id uuid)
returns table (hucre integer, oyuncu_isim text, foto_url text)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
    v_tahta jsonb;
begin
    if (select auth.uid()) is null then
        raise exception 'Giriş yapılmamış';
    end if;

    if not exists (
        select 1
        from public.kullanici_oyun_gecmisi g
        where g.kullanici_id = (select auth.uid())
          and g.oyun_id = p_oyun_id
          and g.durum = 'tamamlandi'
    ) then
        return;
    end if;

    -- Gelecek tarihli oyunun tahtası okunmaz, cevap dönmez (037)
    select soru_verisi into v_tahta
    from public.gunluk_oyunlar
    where id = p_oyun_id and oyun_tipi like 'izgara\_%' and tarih <= public.bugunun_tarihi();

    return query
    select h, ornek.isim, ornek.foto_url
    from generate_series(0, 8) as h
    left join lateral (
        select o.isim::text as isim, o.foto_url::text as foto_url
        from public.izgara_baslik_oyunculari(v_tahta -> 'satirlar' -> (h / 3)) s(oyuncu_id)
        join public.izgara_baslik_oyunculari(v_tahta -> 'sutunlar' -> (h % 3)) u(oyuncu_id) using (oyuncu_id)
        join public.oyuncular o on o.id = s.oyuncu_id
        where not exists (select 1 from public.yasakli_oyuncular y where y.oyuncu_id = o.id)  -- 058
        order by o.toplam_bonservis desc, o.isim
        limit 1
    ) ornek on true
    where v_tahta is not null;
end;
$$;

-- bingo_ornek_cevaplar (037): örnek cevap yasaklı oyuncu olmaz (eski kartların destesinde olabilir).
create or replace function public.bingo_ornek_cevaplar(p_oyun_id uuid)
returns table (hucre integer, oyuncu_isim text, foto_url text)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
    v_kullanici uuid := (select auth.uid());
    v_kutu integer;
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    if not exists (
        select 1 from public.kullanici_oyun_gecmisi g
        where g.kullanici_id = v_kullanici and g.oyun_id = p_oyun_id and g.durum = 'tamamlandi'
    ) then
        return;
    end if;

    -- Gelecek tarihli oyunun cevabı dönmez (037)
    if not exists (
        select 1 from public.gunluk_oyunlar
        where id = p_oyun_id and tarih <= public.bugunun_tarihi()
    ) then
        return;
    end if;

    select jsonb_array_length(soru_verisi -> 'hucreler') into v_kutu from public.gunluk_oyunlar where id = p_oyun_id;

    return query
    select h::integer,
           (go.soru_verisi -> 'oyuncular' -> (e.sira - 1) ->> 'isim'),
           (go.soru_verisi -> 'oyuncular' -> (e.sira - 1) ->> 'foto')
    from generate_series(0, coalesce(v_kutu, 0) - 1) as h
    join public.gunluk_oyunlar go on go.id = p_oyun_id
    cross join lateral (
        select be.sira
        from public.bingo_eslesmeleri be
        where be.oyun_id = p_oyun_id and h::smallint = any(be.hucreler)
          and not exists (  -- 058
              select 1 from public.yasakli_oyuncular y
              where y.oyuncu_id::text = go.soru_verisi -> 'oyuncular' -> (be.sira - 1) ->> 'id')
        order by be.sira
        limit 1
    ) e
    where not exists (
        select 1 from public.bingo_hamleleri bh
        where bh.kullanici_id = v_kullanici and bh.oyun_id = p_oyun_id and bh.hucre = h and bh.dogru
    );
end;
$$;

-- top10_tahmin_cevap (055): liste soru üretilirken sabitlenir, asıl koruma backend'dedir. Burada yasaklı oyuncu
-- tahmini doğru sayılmaz: listede yokmuş gibi yanlış tahmin (canlı oyunda can götürür), ayrı mesaj yok.
create or replace function public.top10_tahmin_cevap(p_oyun_id uuid, p_cevap_tipi text, p_cevap_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    c_can constant integer := 3;
    v_kullanici uuid := (select auth.uid());
    v_liste_tipi text;
    v_isim text;
    v_gorsel text;
    v_cevap_gorsel text;
    v_siralar smallint[];
    v_satirlar jsonb;
    v_tahmin_id uuid;
    v_skor integer;
    v_yanlis integer;
    v_bitti boolean;
    v_cansiz boolean;
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    if p_cevap_tipi is null or p_cevap_tipi not in ('oyuncu', 'teknik_direktor', 'kulup') then
        raise exception 'Geçersiz cevap tipi';
    end if;

    if p_cevap_tipi = 'oyuncu' then
        select o.isim, o.foto_url into v_isim, v_gorsel from public.oyuncular o where o.id = p_cevap_id;
        if v_isim is null then
            raise exception 'Oyuncu bulunamadı';
        end if;
    elsif p_cevap_tipi = 'teknik_direktor' then
        select h.isim, h.foto_url into v_isim, v_gorsel from public.teknik_direktorler h where h.id = p_cevap_id;
        if v_isim is null then
            raise exception 'Teknik direktör bulunamadı';
        end if;
    else
        select k.isim, k.logo_url into v_isim, v_gorsel from public.kulupler k where k.id = p_cevap_id;
        if v_isim is null then
            raise exception 'Kulüp bulunamadı';
        end if;
    end if;

    if not exists (
        select 1 from public.gunluk_oyunlar
        where id = p_oyun_id and oyun_tipi = 'top10' and tarih <= public.bugunun_tarihi()
    ) then
        raise exception 'Oyun bulunamadı';
    end if;

    -- Listenin cevap tipine uymayan tahmin (ör. hoca listesine oyuncu) tahmin sayılmaz, can götürmez
    select c.cevap_tipi into v_liste_tipi from public.top10_cevaplari c where c.oyun_id = p_oyun_id limit 1;
    if v_liste_tipi is not null and v_liste_tipi <> p_cevap_tipi then
        raise exception 'Geçersiz cevap tipi';
    end if;

    -- Kayıt kilitlenir: aynı anda gelen iki tahmin sırayla işlenir
    select cansiz into v_cansiz
    from public.kullanici_oyun_gecmisi
    where kullanici_id = v_kullanici
      and oyun_id = p_oyun_id
      and durum = 'basladi'
    for update;
    if not found then
        raise exception 'Oyun açık değil';
    end if;

    select count(*) into v_skor
    from public.top10_tahmin_siralari
    where kullanici_id = v_kullanici and oyun_id = p_oyun_id;

    select count(*) filter (where sira is null) into v_yanlis
    from public.top10_tahminleri
    where kullanici_id = v_kullanici and oyun_id = p_oyun_id;

    -- Canı bitmiş oyun (031'den önce 3'ten fazla yanlış yapılmış olabilir): tahmin alınmaz, oyun biter
    if not v_cansiz and v_yanlis >= c_can then
        update public.kullanici_oyun_gecmisi
        set skor = v_skor, durum = 'tamamlandi'
        where kullanici_id = v_kullanici and oyun_id = p_oyun_id and durum = 'basladi';

        return jsonb_build_object(
            'dogru', false, 'siralar', '[]'::jsonb, 'satirlar', '[]'::jsonb, 'tekrar', false, 'isim', v_isim,
            'gorsel', v_gorsel, 'skor', v_skor, 'kalan_can', 0, 'bitti', true);
    end if;

    -- Daha önce doğru bilinmiş ya da yanlış denenmiş cevap: tahmin sayılmaz, can gitmez
    if exists (
        select 1 from public.top10_tahminleri t
        where t.kullanici_id = v_kullanici
          and t.oyun_id = p_oyun_id
          and t.cevap_tipi = p_cevap_tipi
          and case p_cevap_tipi
                  when 'oyuncu' then t.oyuncu_isim = v_isim
                  when 'teknik_direktor' then t.teknik_direktor_id = p_cevap_id
                  else t.kulup_id = p_cevap_id
              end
    ) then
        return jsonb_build_object(
            'dogru', false, 'siralar', '[]'::jsonb, 'satirlar', '[]'::jsonb, 'tekrar', true, 'isim', v_isim,
            'gorsel', v_gorsel, 'skor', v_skor,
            'kalan_can', case when v_cansiz then null else c_can - v_yanlis end, 'bitti', false);
    end if;

    -- Listede bu cevabın henüz dolmamış bütün satırları. Oyuncuda isimle (030), hocada ve kulüpte kimlikle.
    select coalesce(array_agg(c.sira order by c.sira), '{}'),
           coalesce(jsonb_agg(jsonb_build_object('sira', c.sira, 'deger', nullif(c.deger, '')) order by c.sira), '[]'::jsonb),
           (array_agg(coalesce(o.foto_url, h.foto_url, k.logo_url) order by c.sira))[1]
    into v_siralar, v_satirlar, v_cevap_gorsel
    from public.top10_cevaplari c
    left join public.oyuncular o on o.id = c.oyuncu_id
    left join public.teknik_direktorler h on h.id = c.teknik_direktor_id
    left join public.kulupler k on k.id = c.kulup_id
    where c.oyun_id = p_oyun_id
      and c.cevap_tipi = p_cevap_tipi
      and case p_cevap_tipi
              when 'oyuncu' then o.isim = v_isim
              when 'teknik_direktor' then c.teknik_direktor_id = p_cevap_id
              else c.kulup_id = p_cevap_id
          end
      and not (p_cevap_tipi = 'oyuncu' and exists (  -- 058
          select 1 from public.yasakli_oyuncular y where y.oyuncu_id in (p_cevap_id, c.oyuncu_id)))
      and not exists (
          select 1 from public.top10_tahmin_siralari s
          where s.kullanici_id = v_kullanici and s.oyun_id = p_oyun_id and s.sira = c.sira
      );

    -- Tahmin kaydı; sira = doldurulan ilk sıra (yanlışta null)
    insert into public.top10_tahminleri (kullanici_id, oyun_id, cevap_tipi, oyuncu_id, teknik_direktor_id, kulup_id,
                                         oyuncu_isim, sira)
    values (v_kullanici, p_oyun_id, p_cevap_tipi,
            case when p_cevap_tipi = 'oyuncu' then p_cevap_id end,
            case when p_cevap_tipi = 'teknik_direktor' then p_cevap_id end,
            case when p_cevap_tipi = 'kulup' then p_cevap_id end,
            v_isim, v_siralar[1])
    returning id into v_tahmin_id;

    insert into public.top10_tahmin_siralari (kullanici_id, oyun_id, sira, tahmin_id)
    select v_kullanici, p_oyun_id, s, v_tahmin_id
    from unnest(v_siralar) as s;

    if cardinality(v_siralar) > 0 then
        v_skor := v_skor + cardinality(v_siralar);
    else
        v_yanlis := v_yanlis + 1;
    end if;
    v_bitti := v_skor >= 10 or (not v_cansiz and v_yanlis >= c_can);

    update public.kullanici_oyun_gecmisi
    set skor = v_skor,
        durum = case when v_bitti then 'tamamlandi' else durum end
    where kullanici_id = v_kullanici
      and oyun_id = p_oyun_id
      and durum = 'basladi';

    return jsonb_build_object(
        'dogru', cardinality(v_siralar) > 0,
        'siralar', to_jsonb(v_siralar),
        'satirlar', v_satirlar,
        'tekrar', false,
        'isim', v_isim,
        'gorsel', case when cardinality(v_siralar) > 0 then coalesce(v_cevap_gorsel, v_gorsel) else v_gorsel end,
        'skor', v_skor,
        'kalan_can', case when v_cansiz then null else greatest(c_can - v_yanlis, 0) end,
        'bitti', v_bitti);
end;
$$;

-- 5) Mevcut Top 10 bankası: yasaklı oyuncu satırı olan ya da konusu yasaklı ülke olan listeler reddedilir. Elle onay da
-- ezilir (elle_karar işaretlenir ki backend'in onay CSV'sine aday olarak dönmesin). Geçmiş oyunlar değişmez.
update public.top10_bankasi b
set durum = 'red',
    durum_nedeni = 'yasakli_icerik',
    elle_karar = true
where b.durum <> 'red'
  and (
      (b.cevap_tipi = 'oyuncu' and exists (
          select 1
          from jsonb_array_elements(b.satirlar) s
          join public.yasakli_oyuncular y on y.oyuncu_id::text = s ->> 'cevap_id'))
      or exists (
          select 1
          from unnest(string_to_array(b.anahtar, '|')) p(parca)
          join public.yasakli_ulkeler u on u.ulke = p.parca)
      or b.baslik ilike '%İsrail%'
  );

commit;
