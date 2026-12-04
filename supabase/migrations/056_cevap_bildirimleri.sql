-- 056: Eksik oyuncu / hatalı liste bildirimi (Izgara, Bingo, Top 10)
-- Supabase SQL Editor'da tek seferde çalıştırılır. Hata olursa hiçbir değişiklik uygulanmaz.
-- 055_top10_son10_cevap_tipleri.sql'den sonra çalıştırılmalıdır. Tekrar çalıştırılamaz (tablo zaten var diye durur).
--
-- SIRA: Eski uygulamayı bozmaz. Bildirim düğmesi sadece yeni sürümde var; dosya PR main'e birleşince çalıştırılır,
--   ayar gerekmez.
--
-- Kurallar (CLAUDE.md F bölümü, 2 Aralık 2026 kararı):
--   - Izgara, Bingo ve Top 10'un bitiş ekranından eksik oyuncu ya da hatalı liste bildirilir. Sadece kullanıcının
--     BİTMİŞ oyununda: açık oyunda bildirim cevap denemesine dönüşmesin.
--   - Kullanıcı başına günde (Türkiye saatiyle) en fazla 10 bildirim.
--   - Aynı kullanıcı + oyun + yer + oyuncu ikinci kez yazılmaz, sessizce "alındı" döner (günlük sınıra da sayılmaz).
--   - Bildirimler haftalık raporla incelenir (backend --bildirim-raporu / --bildirim-karar). Kabul edilenler numaralı
--     bir SQL dosyasıyla düzeltilir; geçmiş skorlar değişmez.
--
-- Yeni:
--   cevap_bildirimleri : bildirimler. Uygulamaya tamamen kapalı (RLS açık, politika yok, yetki yok): kullanıcı tabloya
--                        doğrudan yazamaz ve okuyamaz (madde 16). Satırları sadece cevap_bildir ekler; backend secret
--                        anahtarla okur ve karar yazar.
--                        yer : Izgara'da hücre (0-8), Bingo'da kutu (12 kutulu kartta 0-11, eski 16 kutulu kartta 0-15),
--                              Top 10'da boş (bütün liste).
--                        oyuncu_id (aramadan seçildiyse) ya da serbest_metin (bulunamadıysa yazılan isim, en fazla 60
--                        karakter); en az biri dolu. kullanici_notu isteğe bağlı, en fazla 200 karakter. Talimattaki
--                        "not" adı SQL'de ayrılmış kelime olduğu için kolon kullanici_notu, parametre p_not oldu.
--                        durum: yeni / kabul / red; karar_notu ve karar_zamani backend yazar.
--   cevap_bildir(p_oyun_id, p_yer, p_oyuncu_id, p_serbest_metin, p_not) -> { alindi: true }
--                        security definer, sadece authenticated. Hata ipuçları (uygulama mesajı bunlara göre seçer):
--                        bildirim_oyun_yok, bildirim_oyun_bitmedi, bildirim_yer_gecersiz, bildirim_bos,
--                        bildirim_uzun, bildirim_oyuncu_yok, bildirim_siniri.
--   cevap_bildirimi_on_kontrol(id) ve cevap_bildirimleri_raporu(): backend'in --bildirim-raporu komutu için, sadece
--                        service_role (secret anahtar). Ön kontrol:
--                          Izgara : oyuncu satır ve sütun başlığına uyuyor mu (izgara_baslik_oyunculari, 054); uymuyorsa
--                                   bizdeki kulüpleri ve milli takımı.
--                          Bingo  : oyuncunun o kutuyla eşleşmesi var mı (bingo_eslesmeleri); yoksa bizdeki kulüpleri.
--                          Top 10 : listenin şablonu ve kaynağı (top10_sorulari, top10_bankasi), oyuncu listede mi.
--                          Serbest metinde: bizde aynı isimli (sadeleştirilmiş) oyuncu var mı.
--
-- Hesap silme: hesabimi_sil (033) kullanici_id kolonu olan bütün public tabloları kendisi bulup temizler; tablolar
--   elle sayılmaz. cevap_bildirimleri'nde kullanici_id olduğu için bildirimler de silinir, fonksiyonun gövdesini
--   değiştirmek gerekmez (033 değişmez, yeniden yazılmadı). Ayrıca kolon auth.users'a "on delete cascade" bağlıdır.
--
-- Kontrol (çalıştırdıktan sonra):
--   select has_table_privilege('authenticated', 'public.cevap_bildirimleri', 'select');                       -> false
--   select has_table_privilege('authenticated', 'public.cevap_bildirimleri', 'insert');                       -> false
--   select relrowsecurity from pg_class where oid = 'public.cevap_bildirimleri'::regclass;                    -> true
--   select has_function_privilege('authenticated', 'public.cevap_bildir(uuid, integer, uuid, text, text)', 'execute');  -> true
--   select has_function_privilege('anon', 'public.cevap_bildir(uuid, integer, uuid, text, text)', 'execute');           -> false
--   select has_function_privilege('authenticated', 'public.cevap_bildirimleri_raporu()', 'execute');           -> false
--   select has_function_privilege('service_role', 'public.cevap_bildirimleri_raporu()', 'execute');            -> true
--   select count(*) from information_schema.columns
--   where table_schema = 'public' and table_name = 'cevap_bildirimleri' and column_name = 'kullanici_id';    -> 1 (hesap silme)
-- Senaryo testleri (bitmemiş oyun, yer, tekrar, günlük sınır, ön kontrol, hesap silme):
--   supabase/testler/056_cevap_bildirimleri_test.sql. Kendi işleminde çalışır ve sonunda her şeyi geri alır.

begin;

-- 1) Bildirimler
create table public.cevap_bildirimleri (
    id uuid primary key default gen_random_uuid(),
    kullanici_id uuid not null references auth.users (id) on delete cascade,
    oyun_id uuid not null references public.gunluk_oyunlar (id) on delete cascade,
    oyun_tipi text not null,
    yer smallint check (yer between 0 and 15),
    oyuncu_id uuid references public.oyuncular (id) on delete set null,
    serbest_metin text check (char_length(serbest_metin) between 1 and 60),
    kullanici_notu text check (char_length(kullanici_notu) between 1 and 200),
    olusturma_zamani timestamptz not null default now(),
    durum text not null default 'yeni' check (durum in ('yeni', 'kabul', 'red')),
    karar_notu text,
    karar_zamani timestamptz,
    constraint cevap_bildirimleri_oyuncu_ya_da_metin check (oyuncu_id is not null or serbest_metin is not null)
);

-- Aynı kullanıcı + oyun + yer + oyuncu bir kez (oyuncu aramadan seçilmediyse sadeleştirilmiş yazılan isim)
create unique index cevap_bildirimleri_tekil on public.cevap_bildirimleri (
    kullanici_id, oyun_id, coalesce(yer, -1),
    coalesce(oyuncu_id::text, 'metin:' || public.isim_sadelestir(serbest_metin)));

-- Günlük sınır sayımı ve rapor için
create index cevap_bildirimleri_kullanici_zaman_idx on public.cevap_bildirimleri (kullanici_id, olusturma_zamani);
create index cevap_bildirimleri_yeni_idx on public.cevap_bildirimleri (oyun_id, yer) where durum = 'yeni';

-- Uygulamaya kapalı: politika yok, yetki yok. Backend secret anahtarla (service_role) okur ve karar yazar.
alter table public.cevap_bildirimleri enable row level security;
revoke all on public.cevap_bildirimleri from public, anon, authenticated;

-- 2) Bildirim: sadece bitmiş oyunda, günde en fazla 10, aynı bildirim bir kez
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
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    select g.oyun_tipi, g.soru_verisi into v_oyun_tipi, v_soru
    from public.gunluk_oyunlar g
    where g.id = p_oyun_id;
    if v_oyun_tipi is null or not (v_oyun_tipi like 'izgara\_%' or v_oyun_tipi like 'bingo%' or v_oyun_tipi = 'top10') then
        raise exception 'Oyun bulunamadı' using hint = 'bildirim_oyun_yok';
    end if;

    -- Bitmemiş oyunda bildirim alınmaz: bildirim cevap denemesine dönüşmesin
    if not exists (
        select 1 from public.kullanici_oyun_gecmisi k
        where k.kullanici_id = v_kullanici and k.oyun_id = p_oyun_id and k.durum = 'tamamlandi'
    ) then
        raise exception 'Bildirim sadece bitmiş oyunda yapılabilir' using hint = 'bildirim_oyun_bitmedi';
    end if;

    -- Yer: Izgara'da hücre, Bingo'da kartın kutusu, Top 10'da boş (bütün liste)
    if v_oyun_tipi = 'top10' then
        if p_yer is not null then
            raise exception 'Top 10''da yer seçilmez' using hint = 'bildirim_yer_gecersiz';
        end if;
    else
        v_kutu_sayisi := case
            when v_oyun_tipi like 'izgara\_%' then 9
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

    insert into public.cevap_bildirimleri (kullanici_id, oyun_id, oyun_tipi, yer, oyuncu_id, serbest_metin, kullanici_notu)
    values (v_kullanici, p_oyun_id, v_oyun_tipi, p_yer, p_oyuncu_id, case when p_oyuncu_id is null then v_metin end, v_not)
    on conflict do nothing;

    return jsonb_build_object('alindi', true);
end;
$$;

revoke execute on function public.cevap_bildir(uuid, integer, uuid, text, text) from public, anon;
grant execute on function public.cevap_bildir(uuid, integer, uuid, text, text) to authenticated;

-- 3) Bir bildirimin otomatik ön kontrolü (rapor için, uygulamaya kapalı)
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
begin
    select * into v_b from public.cevap_bildirimleri b where b.id = p_id;
    if not found then
        return null;
    end if;
    select g.soru_verisi into v_soru from public.gunluk_oyunlar g where g.id = v_b.oyun_id;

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

-- 4) Rapor: durumu yeni olan bildirimler, yerin adı, aynı (oyun, yer, oyuncu) için kaç kişinin bildirdiği ve ön kontrol.
--    cevap_anahtari: oyuncu kimliği ya da 'metin:' + sadeleştirilmiş yazılan isim (tekil indeksteki gibi).
--    Sıralama ve gruplama backend'dedir (--bildirim-raporu), (oyun_id, yer, cevap_anahtari) ile.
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
