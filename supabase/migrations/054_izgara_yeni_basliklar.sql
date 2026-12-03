-- 054: Izgara'da yeni başlık türleri: lig, kıta, başarı ve 80 M€ üstü transfer (Izgara-2)
-- Supabase SQL Editor'da tek seferde çalıştırılır. Hata olursa hiçbir değişiklik uygulanmaz. Tekrar çalıştırılabilir.
-- 053_top10_bankasi.sql'e bağlı değildir, ondan önce de çalıştırılabilir (049'daki oyuncu_sezon_istatistikleri gerekir).
-- Gece işinin bu dosyayla gelen sürümü basari_kategorileri'ni okur (Bingo da): backend imajı bu dosya çalıştırılmadan yüklenmez.
-- Eski uygulamayı bozmaz: gece işi IzgaraYeniBasliklarAcik açılana kadar yeni başlık üretmez, bugünkü kulüp ve milli
-- başlıklar aynen çalışır.
--
-- Neden: tahtalar hep "kulüp x kulüp" ya da "kulüp x ülke". Orta ve Zor'a lig, kıta, başarı (Şampiyonlar Ligi, Dünya
-- Kupası, Ballon d'Or ...) ve "80 M€ üstü transfer" başlıkları gelecek (CLAUDE.md madde 7, Mod 3).
--
-- Eklenenler:
--   ulke_kitalari          : oyuncular.uyruk -> kıta (Avrupa, Afrika, Güney Amerika, Kuzey ve Orta Amerika, Asya ve
--                            Okyanusya). Kıta futbol federasyonuna göredir: Türkiye, İsrail, Kazakistan, Kafkasya ülkeleri
--                            Avrupa; Avustralya Asya ve Okyanusya; Guyana, Surinam, Fransız Guyanası Kuzey ve Orta Amerika.
--   basari_kategorileri    : Bingo ve Izgara'nın başarı kategorileri ve oyuncu_basarilari'ndaki başlıkları. Gece işi
--                            sözlük yerine bu tabloyu okur, tek kaynak burasıdır.
--   izgara_baslik_oyunculari: 011'deki fonksiyon genişler (011 değişmez). Yeni tipler:
--                              lig      : oyuncu_sezon_istatistikleri'nde o ligde (tm_id = turnuva kimliği) en az 1 maç
--                              kita     : uyruğu o kıtada (tm_id = kıta adı)
--                              basari   : oyuncu_basarilari'nda o kategorinin başlıklarından biri (tm_id = anahtar)
--                              transfer : transferler'de bedeli en az 80.000.000 € olan bir transfer (tm_id = 'transfer_80m')
--                            Cevap olarak bütün oyuncular kabul edilir (bugünkü kural).
--   izgara_lig_oyunculari  : gece işi için, liglerin oyuncuları ve kademe hesabına girenler (en az p_min_mac lig maçı).
--   Dizinler               : cevap kontrolü hücre başına çalıştığı için transfer, başarı ve uyruk aramaları dizinli.
--
-- Erişim (CLAUDE.md madde 16): yeni tablolar uygulamaya kapalı. RLS açık, politika yok, anon ve authenticated'ın izni
-- yok. Uygulama bu tabloları okumaz: başlığın adı ve açıklaması tahtanın soru verisinde gelir. Fonksiyonlar sadece
-- service_role (gece işi) ve diğer security definer fonksiyonların içinden çağrılır.
--
-- Kontrol (çalıştırdıktan sonra):
--   Eşlemesiz uyruk (beklenen 0):
--     select count(distinct o.uyruk) from public.oyuncular o
--     left join public.ulke_kitalari u on u.ulke = o.uyruk where o.uyruk is not null and u.ulke is null;
--   select count(*) from public.basari_kategorileri;                                             -> 12
--   Drogba Afrika ve Şampiyonlar Ligi başlıklarına uyar (iki satır da true):
--     select exists (select 1 from public.izgara_baslik_oyunculari('{"tip":"kita","tm_id":"Afrika"}') x(id)
--                    join public.oyuncular o on o.id = x.id where o.isim = 'Didier Drogba');
--     select exists (select 1 from public.izgara_baslik_oyunculari('{"tip":"basari","tm_id":"sampiyonlar_ligi"}') x(id)
--                    join public.oyuncular o on o.id = x.id where o.isim = 'Didier Drogba');
--   Premier Lig'de oynamış, 80 M€ üstü transferi olan oyuncu (Lukaku true, Drogba false):
--     select o.isim, exists (select 1 from public.izgara_baslik_oyunculari('{"tip":"lig","tm_id":"GB1"}') x(id) where x.id = o.id)
--                and exists (select 1 from public.izgara_baslik_oyunculari('{"tip":"transfer","tm_id":"transfer_80m"}') y(id) where y.id = o.id)
--     from public.oyuncular o where o.isim in ('Romelu Lukaku', 'Didier Drogba');
--   Kulüp ve milli başlıklar eskisi gibi (sayı 0'dan büyük):
--     select count(*) from public.izgara_baslik_oyunculari('{"tip":"milli","tm_id":"3377"}');
--   select turnuva_id, cardinality(oyuncular), cardinality(oynayanlar)
--     from public.izgara_lig_oyunculari(array['TR1','GB1','ES1','IT1','L1','FR1'], 20);           -> 6 satır

begin;

-- 1) Ülke -> kıta
create table if not exists public.ulke_kitalari (
    ulke text primary key,
    kita text not null check (kita in ('Avrupa', 'Afrika', 'Güney Amerika', 'Kuzey ve Orta Amerika', 'Asya ve Okyanusya'))
);

alter table public.ulke_kitalari enable row level security;
revoke all on public.ulke_kitalari from anon, authenticated;

-- 3 Aralık 2026'da oyuncular'daki 181 uyruk yazımının hepsi
insert into public.ulke_kitalari (ulke, kita) values
    -- Avrupa (57)
    ('Albania', 'Avrupa'),
    ('Andorra', 'Avrupa'),
    ('Armenia', 'Avrupa'),
    ('Austria', 'Avrupa'),
    ('Azerbaijan', 'Avrupa'),
    ('Belarus', 'Avrupa'),
    ('Belgium', 'Avrupa'),
    ('Bosnia-Herzegovina', 'Avrupa'),
    ('Bulgaria', 'Avrupa'),
    ('Croatia', 'Avrupa'),
    ('Cyprus', 'Avrupa'),
    ('Czech Republic', 'Avrupa'),
    ('Denmark', 'Avrupa'),
    ('England', 'Avrupa'),
    ('Estonia', 'Avrupa'),
    ('Faroe Islands', 'Avrupa'),
    ('Finland', 'Avrupa'),
    ('France', 'Avrupa'),
    ('Georgia', 'Avrupa'),
    ('Germany', 'Avrupa'),
    ('Gibraltar', 'Avrupa'),
    ('Greece', 'Avrupa'),
    ('Guernsey', 'Avrupa'),
    ('Hungary', 'Avrupa'),
    ('Iceland', 'Avrupa'),
    ('Ireland', 'Avrupa'),
    ('Israel', 'Avrupa'),
    ('Italy', 'Avrupa'),
    ('Kazakhstan', 'Avrupa'),
    ('Kosovo', 'Avrupa'),
    ('Latvia', 'Avrupa'),
    ('Liechtenstein', 'Avrupa'),
    ('Lithuania', 'Avrupa'),
    ('Luxembourg', 'Avrupa'),
    ('Malta', 'Avrupa'),
    ('Moldova', 'Avrupa'),
    ('Monaco', 'Avrupa'),
    ('Montenegro', 'Avrupa'),
    ('Netherlands', 'Avrupa'),
    ('North Macedonia', 'Avrupa'),
    ('Northern Ireland', 'Avrupa'),
    ('Norway', 'Avrupa'),
    ('Poland', 'Avrupa'),
    ('Portugal', 'Avrupa'),
    ('Romania', 'Avrupa'),
    ('Russia', 'Avrupa'),
    ('San Marino', 'Avrupa'),
    ('Scotland', 'Avrupa'),
    ('Serbia', 'Avrupa'),
    ('Slovakia', 'Avrupa'),
    ('Slovenia', 'Avrupa'),
    ('Spain', 'Avrupa'),
    ('Sweden', 'Avrupa'),
    ('Switzerland', 'Avrupa'),
    ('Türkiye', 'Avrupa'),
    ('Ukraine', 'Avrupa'),
    ('Wales', 'Avrupa'),
    -- Afrika (49)
    ('Algeria', 'Afrika'),
    ('Angola', 'Afrika'),
    ('Benin', 'Afrika'),
    ('Burkina Faso', 'Afrika'),
    ('Burundi', 'Afrika'),
    ('Cameroon', 'Afrika'),
    ('Cape Verde', 'Afrika'),
    ('Central African Republic', 'Afrika'),
    ('Chad', 'Afrika'),
    ('Comoros', 'Afrika'),
    ('Congo', 'Afrika'),
    ('Cote d''Ivoire', 'Afrika'),
    ('DR Congo', 'Afrika'),
    ('Egypt', 'Afrika'),
    ('Equatorial Guinea', 'Afrika'),
    ('Eritrea', 'Afrika'),
    ('Ethiopia', 'Afrika'),
    ('Gabon', 'Afrika'),
    ('Ghana', 'Afrika'),
    ('Guinea', 'Afrika'),
    ('Guinea-Bissau', 'Afrika'),
    ('Kenya', 'Afrika'),
    ('Liberia', 'Afrika'),
    ('Libya', 'Afrika'),
    ('Madagascar', 'Afrika'),
    ('Malawi', 'Afrika'),
    ('Mali', 'Afrika'),
    ('Mauritania', 'Afrika'),
    ('Mauritius', 'Afrika'),
    ('Morocco', 'Afrika'),
    ('Mozambique', 'Afrika'),
    ('Namibia', 'Afrika'),
    ('Niger', 'Afrika'),
    ('Nigeria', 'Afrika'),
    ('Rwanda', 'Afrika'),
    ('Réunion', 'Afrika'),
    ('Sao Tome and Principe', 'Afrika'),
    ('Senegal', 'Afrika'),
    ('Seychelles', 'Afrika'),
    ('Sierra Leone', 'Afrika'),
    ('Somalia', 'Afrika'),
    ('South Africa', 'Afrika'),
    ('Tanzania', 'Afrika'),
    ('The Gambia', 'Afrika'),
    ('Togo', 'Afrika'),
    ('Tunisia', 'Afrika'),
    ('Uganda', 'Afrika'),
    ('Zambia', 'Afrika'),
    ('Zimbabwe', 'Afrika'),
    -- Güney Amerika (10)
    ('Argentina', 'Güney Amerika'),
    ('Bolivia', 'Güney Amerika'),
    ('Brazil', 'Güney Amerika'),
    ('Chile', 'Güney Amerika'),
    ('Colombia', 'Güney Amerika'),
    ('Ecuador', 'Güney Amerika'),
    ('Paraguay', 'Güney Amerika'),
    ('Peru', 'Güney Amerika'),
    ('Uruguay', 'Güney Amerika'),
    ('Venezuela', 'Güney Amerika'),
    -- Kuzey ve Orta Amerika (29)
    ('Antigua and Barbuda', 'Kuzey ve Orta Amerika'),
    ('Aruba', 'Kuzey ve Orta Amerika'),
    ('Barbados', 'Kuzey ve Orta Amerika'),
    ('Bermuda', 'Kuzey ve Orta Amerika'),
    ('Canada', 'Kuzey ve Orta Amerika'),
    ('Costa Rica', 'Kuzey ve Orta Amerika'),
    ('Cuba', 'Kuzey ve Orta Amerika'),
    ('Curacao', 'Kuzey ve Orta Amerika'),
    ('Dominican Republic', 'Kuzey ve Orta Amerika'),
    ('El Salvador', 'Kuzey ve Orta Amerika'),
    ('French Guiana', 'Kuzey ve Orta Amerika'),
    ('Grenada', 'Kuzey ve Orta Amerika'),
    ('Guadeloupe', 'Kuzey ve Orta Amerika'),
    ('Guatemala', 'Kuzey ve Orta Amerika'),
    ('Guyana', 'Kuzey ve Orta Amerika'),
    ('Haiti', 'Kuzey ve Orta Amerika'),
    ('Honduras', 'Kuzey ve Orta Amerika'),
    ('Jamaica', 'Kuzey ve Orta Amerika'),
    ('Martinique', 'Kuzey ve Orta Amerika'),
    ('Mexico', 'Kuzey ve Orta Amerika'),
    ('Montserrat', 'Kuzey ve Orta Amerika'),
    ('Panama', 'Kuzey ve Orta Amerika'),
    ('Saint-Martin', 'Kuzey ve Orta Amerika'),
    ('St. Kitts & Nevis', 'Kuzey ve Orta Amerika'),
    ('St. Lucia', 'Kuzey ve Orta Amerika'),
    ('Suriname', 'Kuzey ve Orta Amerika'),
    ('Trinidad and Tobago', 'Kuzey ve Orta Amerika'),
    ('Turks- and Caicosinseln', 'Kuzey ve Orta Amerika'),
    ('United States', 'Kuzey ve Orta Amerika'),
    -- Asya ve Okyanusya (36)
    ('Afghanistan', 'Asya ve Okyanusya'),
    ('Australia', 'Asya ve Okyanusya'),
    ('Bahrain', 'Asya ve Okyanusya'),
    ('Bangladesh', 'Asya ve Okyanusya'),
    ('Cambodia', 'Asya ve Okyanusya'),
    ('China', 'Asya ve Okyanusya'),
    ('Guam', 'Asya ve Okyanusya'),
    ('Hongkong', 'Asya ve Okyanusya'),
    ('India', 'Asya ve Okyanusya'),
    ('Indonesia', 'Asya ve Okyanusya'),
    ('Iran', 'Asya ve Okyanusya'),
    ('Iraq', 'Asya ve Okyanusya'),
    ('Japan', 'Asya ve Okyanusya'),
    ('Jordan', 'Asya ve Okyanusya'),
    ('Korea, North', 'Asya ve Okyanusya'),
    ('Korea, South', 'Asya ve Okyanusya'),
    ('Kyrgyzstan', 'Asya ve Okyanusya'),
    ('Laos', 'Asya ve Okyanusya'),
    ('Lebanon', 'Asya ve Okyanusya'),
    ('Macao', 'Asya ve Okyanusya'),
    ('Malaysia', 'Asya ve Okyanusya'),
    ('New Caledonia', 'Asya ve Okyanusya'),
    ('New Zealand', 'Asya ve Okyanusya'),
    ('Oman', 'Asya ve Okyanusya'),
    ('Pakistan', 'Asya ve Okyanusya'),
    ('Palestine', 'Asya ve Okyanusya'),
    ('Philippines', 'Asya ve Okyanusya'),
    ('Qatar', 'Asya ve Okyanusya'),
    ('Saudi Arabia', 'Asya ve Okyanusya'),
    ('Syria', 'Asya ve Okyanusya'),
    ('Tahiti', 'Asya ve Okyanusya'),
    ('Tajikistan', 'Asya ve Okyanusya'),
    ('Thailand', 'Asya ve Okyanusya'),
    ('United Arab Emirates', 'Asya ve Okyanusya'),
    ('Uzbekistan', 'Asya ve Okyanusya'),
    ('Yemen', 'Asya ve Okyanusya')
on conflict (ulke) do update set kita = excluded.kita;

do $$
declare
    v_eksik integer;
begin
    select count(distinct o.uyruk) into v_eksik
    from public.oyuncular o
    left join public.ulke_kitalari u on u.ulke = o.uyruk
    where o.uyruk is not null and u.ulke is null;
    if v_eksik > 0 then
        raise warning '054: % uyruk yazımının kıtası yok, bu oyuncular kıta başlığına uymaz. Yeni dosyayla eklenmeli.', v_eksik;
    end if;
end $$;

-- 2) Başarı kategorileri (BingoSoruSecici'deki sözlüğün aynısı; artık tek kaynak)
create table if not exists public.basari_kategorileri (
    anahtar text primary key,
    isim text not null,
    tm_basliklari text[] not null,
    sira smallint not null
);

alter table public.basari_kategorileri enable row level security;
revoke all on public.basari_kategorileri from anon, authenticated;

insert into public.basari_kategorileri (anahtar, isim, tm_basliklari, sira) values
    ('sampiyonlar_ligi', 'Şampiyonlar Ligi', array['UEFA Champions League winner', 'European Champion Clubs'' Cup winner'], 1),
    ('avrupa_ligi', 'UEFA Avrupa Ligi', array['Europa League winner', 'Uefa Cup winner'], 2),
    ('dunya_kupasi', 'Dünya Kupası', array['World Cup winner'], 3),
    ('avrupa_sampiyonasi', 'Avrupa Şampiyonası', array['European champion'], 4),
    ('copa_america', 'Copa América', array['Copa América winner'], 5),
    ('ballon_dor', 'Ballon d''Or', array['Winner Ballon d''Or'], 6),
    ('super_lig_sampiyonu', 'Süper Lig şampiyonu', array['Turkish champion'], 7),
    ('premier_lig_sampiyonu', 'Premier Lig şampiyonu', array['English Champion'], 8),
    ('la_liga_sampiyonu', 'La Liga şampiyonu', array['Spanish champion'], 9),
    ('serie_a_sampiyonu', 'Serie A şampiyonu', array['Italian champion'], 10),
    ('bundesliga_sampiyonu', 'Bundesliga şampiyonu', array['German Champion'], 11),
    ('ligue_1_sampiyonu', 'Ligue 1 şampiyonu', array['French champion'], 12)
on conflict (anahtar) do update set isim = excluded.isim, tm_basliklari = excluded.tm_basliklari, sira = excluded.sira;

-- 3) Dizinler
create index if not exists transferler_bedel_80m_idx on public.transferler (oyuncu_id) where bedel >= 80000000;
create index if not exists oyuncu_basarilari_baslik_idx on public.oyuncu_basarilari (baslik);
create index if not exists oyuncular_uyruk_idx on public.oyuncular (uyruk);

-- 4) Bir başlığa uyan oyuncular (011'deki fonksiyonun genişlemiş hâli). Sadece Izgara fonksiyonlarının içinden çağrılır.
--    Başlığın tipine uymayan kollar sabit koşulla elenir, sorgulanmaz.
create or replace function public.izgara_baslik_oyunculari(p_baslik jsonb)
returns setof uuid
language sql
stable
set search_path = ''
as $$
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
      and t.bedel >= 80000000;
$$;

revoke execute on function public.izgara_baslik_oyunculari(jsonb) from public, anon, authenticated;

-- 5) Gece işi için liglerin oyuncuları: oyuncular en az 1 lig maçı yapanlar (cevap), oynayanlar o ligde toplam en az
--    p_min_mac maça çıkanlar (hücre kademesi). Lig başına tek satır: tablo büyük, satır satır okumak yavaş olurdu.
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
        group by s.turnuva_id, s.oyuncu_id
    )
    select t.turnuva_id,
           array_agg(t.oyuncu_id) filter (where t.mac >= 1),
           coalesce(array_agg(t.oyuncu_id) filter (where t.mac >= p_min_mac), '{}')
    from toplam t
    group by t.turnuva_id;
$$;

revoke execute on function public.izgara_lig_oyunculari(text[], integer) from public, anon, authenticated;
grant execute on function public.izgara_lig_oyunculari(text[], integer) to service_role;

commit;
