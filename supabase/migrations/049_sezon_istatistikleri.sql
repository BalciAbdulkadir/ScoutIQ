-- 049: Sezon istatistikleri ve güncel piyasa değeri verisi (Top 10 soru havuzu, Adım 2)
-- Supabase SQL Editor'da tek seferde çalıştırılır. Hata olursa hiçbir değişiklik uygulanmaz.
-- 048_oyuncu_ara_hiz.sql'den sonra çalıştırılmalıdır. Tekrar çalıştırılabilir.
-- Uygulamayı ve gece işini değiştirmez: sadece data_miner'ın yazacağı tablo ve kolonları açar.
--
-- Neden: Top 10'un sezon şablonları (gol krallığı, asist, kulübün sezonda en çok maça çıkanları, kulübün Şampiyonlar
-- Ligi golcüleri) Transfermarkt'ın /players/{id}/stats cevabındaki sezon × kulüp × turnuva satırlarından kurulacak.
-- onem_verileri.py bu satırları kulüp başına toplayıp atıyordu; artık ham hâli saklanır. "Şu an en değerli" listeleri
-- için güncel kulüp ve güncel piyasa değeri de /players/{id}/profile'dan ayda bir tazelenir.
--
-- Eklenenler:
--   turnuvalar                   : Transfermarkt turnuva kimliği ve adı (TR1 Süper Lig, CL UEFA Champions League...).
--                                  Ad her satırda tekrar etmesin diye ayrı tablodadır (ücretsiz planın 500 MB sınırı).
--   oyuncu_sezon_istatistikleri  : oyuncu × sezon × kulüp × turnuva: maç, gol, asist, dakika. 0 maçlı satır yazılmaz.
--                                  sezon = sezonun başladığı yıl (2025 = 2025/26). kulup_tm_id Transfermarkt kulüp
--                                  kimliğidir; bizim kulübe kulupler.transfermarkt_id = kulup_tm_id::text ile bağlanır
--                                  (kulup_id kolonu yer kaplamasın diye tutulmaz). Altyapı takımları ayrı kulüp kimliğiyle gelir.
--   oyuncular.sezon_cekim_tarihi : sezon_istatistikleri.py'nin oyuncuyu çektiği an (boşsa henüz çekilmedi).
--   oyuncular.guncel_kulup_tm_id : profildeki güncel kulüp; emekli (123) ve kulüpsüz (515) oyuncuda boş.
--   oyuncular.profil_cekim_tarihi: guncel_degerler.py'nin oyuncuyu çektiği an. "Şu an" listeleri bu tarih son 35 gün
--                                  içindeyse üretilecek (Adım 3).
--   veritabani_boyutu()          : pg_database_size. sezon_istatistikleri.py her 500 oyuncuda bakar, sınırı geçince durur.
--   sezon_kontrol_raporu(...)    : sezon_kontrol.py'nin raporları (veritabanına yazmaz).
--
-- Erişim (CLAUDE.md madde 16): hepsi uygulamaya kapalı. Tablolarda RLS açık, politika yok; anon ve authenticated'ın
-- hiçbir izni yok. Yeni oyuncular kolonları kimseye açılmaz. Veriyi sadece data_miner ve gece işi (secret anahtar,
-- service_role) okur ve yazar. Fonksiyonları sadece service_role çalıştırabilir.
--
-- Kontrol (çalıştırdıktan sonra):
--   select count(*) from public.oyuncu_sezon_istatistikleri;                               -> 0 (çekimden önce)
--   select column_name from information_schema.columns
--   where table_name = 'oyuncular' and column_name in ('sezon_cekim_tarihi', 'guncel_kulup_tm_id', 'profil_cekim_tarihi');
--                                                                                          -> 3 satır
--   select pg_size_pretty(public.veritabani_boyutu());                                     -> şu anki boyut

begin;

-- 1) Turnuvalar
create table if not exists public.turnuvalar (
    turnuva_id text primary key,
    turnuva_adi text not null
);

alter table public.turnuvalar enable row level security;
revoke all on public.turnuvalar from anon, authenticated;

-- 2) Sezon istatistikleri. Tipler küçük tutulur: tablo bir milyon satırı bulabilir.
create table if not exists public.oyuncu_sezon_istatistikleri (
    oyuncu_id uuid not null references public.oyuncular (id) on delete cascade,
    sezon smallint not null,
    kulup_tm_id integer not null,
    turnuva_id text not null references public.turnuvalar (turnuva_id),
    mac smallint not null,
    gol smallint not null,
    asist smallint not null,
    dakika integer not null,
    primary key (oyuncu_id, sezon, kulup_tm_id, turnuva_id)
);

create index if not exists oyuncu_sezon_istatistikleri_turnuva_idx
    on public.oyuncu_sezon_istatistikleri (turnuva_id, sezon);
create index if not exists oyuncu_sezon_istatistikleri_kulup_idx
    on public.oyuncu_sezon_istatistikleri (kulup_tm_id, sezon);

alter table public.oyuncu_sezon_istatistikleri enable row level security;
revoke all on public.oyuncu_sezon_istatistikleri from anon, authenticated;

-- 3) Oyuncu kolonları
alter table public.oyuncular
    add column if not exists sezon_cekim_tarihi timestamptz,
    add column if not exists guncel_kulup_tm_id integer,
    add column if not exists profil_cekim_tarihi timestamptz;

revoke select (sezon_cekim_tarihi, guncel_kulup_tm_id, profil_cekim_tarihi) on public.oyuncular
    from public, anon, authenticated;

-- 4) Veritabanı boyutu (bayt). Ücretsiz planda 500 MB aşılırsa proje salt okunur olur ve uygulama bozulur.
create or replace function public.veritabani_boyutu()
returns bigint
language sql
stable
security definer
set search_path = ''
as $$
    select pg_database_size(current_database());
$$;

revoke execute on function public.veritabani_boyutu() from public, anon, authenticated;
grant execute on function public.veritabani_boyutu() to service_role;

-- 5) Kontrol raporu. Her bölüm ayrı çağrılır (tek çağrı uzun sürüp zaman aşımına düşmesin).
--    p_kulupler: Transfermarkt kulüp kimlikleri (bölüm 3). p_sezonlar: bölüm 2'de gol krallığı sezonları,
--    bölüm 3'te kapsam sezonları. p_ligler: lig turnuva kimlikleri (bölüm 2 ve 4).
create or replace function public.sezon_kontrol_raporu(
    p_bolum integer,
    p_kulupler integer[] default null,
    p_sezonlar integer[] default null,
    p_ligler text[] default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
    v_sonuc jsonb;
begin
    if p_bolum = 1 then
        -- En çok satırı olan 40 turnuva
        select coalesce(jsonb_agg(t order by t.satir desc), '[]') into v_sonuc
        from (
            select s.turnuva_id, tu.turnuva_adi, count(*) as satir
            from public.oyuncu_sezon_istatistikleri s
            join public.turnuvalar tu on tu.turnuva_id = s.turnuva_id
            group by s.turnuva_id, tu.turnuva_adi
            order by count(*) desc
            limit 40
        ) t;

    elsif p_bolum = 2 then
        -- Lig gol krallıkları: ilk 12. Aynı sezonda ligde iki kulüpte oynayanın golleri toplanır.
        select coalesce(jsonb_agg(t order by t.turnuva_id, t.sezon, t.sira), '[]') into v_sonuc
        from (
            select x.*, row_number() over (partition by x.turnuva_id, x.sezon order by x.gol desc, x.mac, x.isim) as sira
            from (
                select s.turnuva_id, s.sezon, o.isim, sum(s.gol) as gol, sum(s.mac) as mac,
                       string_agg(distinct coalesce(k.isim, s.kulup_tm_id::text), ', ') as kulup
                from public.oyuncu_sezon_istatistikleri s
                join public.oyuncular o on o.id = s.oyuncu_id
                left join public.kulupler k on k.transfermarkt_id = s.kulup_tm_id::text
                where s.turnuva_id = any(p_ligler) and s.sezon = any(p_sezonlar)
                group by s.turnuva_id, s.sezon, s.oyuncu_id, o.isim
            ) x
        ) t
        where t.sira <= 12;

    elsif p_bolum = 3 then
        -- Kapsam: kulüp × sezon başına o kulüpte o sezon en az 1 maçı olan oyuncu sayısı (bütün turnuvalar)
        select coalesce(jsonb_agg(t order by t.kulup_tm_id, t.sezon), '[]') into v_sonuc
        from (
            select k.kulup_tm_id, se.sezon,
                   (select count(distinct s.oyuncu_id)
                    from public.oyuncu_sezon_istatistikleri s
                    where s.kulup_tm_id = k.kulup_tm_id and s.sezon = se.sezon) as oyuncu
            from unnest(p_kulupler) as k(kulup_tm_id)
            cross join unnest(p_sezonlar) as se(sezon)
        ) t;

    elsif p_bolum = 4 then
        -- Asist doluluğu: lig × sezon
        select coalesce(jsonb_agg(t order by t.turnuva_id, t.sezon), '[]') into v_sonuc
        from (
            select s.turnuva_id, s.sezon, count(*) as satir,
                   count(*) filter (where s.asist > 0) as asistli_satir,
                   sum(s.gol) as gol, sum(s.asist) as asist
            from public.oyuncu_sezon_istatistikleri s
            where s.turnuva_id = any(p_ligler)
            group by s.turnuva_id, s.sezon
        ) t;

    elsif p_bolum = 5 then
        -- Çekilmiş ama hiç satırı gelmemiş oyuncular
        select jsonb_build_object(
            'sayi', (select count(*)
                     from public.oyuncular o
                     where o.sezon_cekim_tarihi is not null
                       and not exists (select 1 from public.oyuncu_sezon_istatistikleri s where s.oyuncu_id = o.id)),
            'cekilmemis', (select count(*) from public.oyuncular o where o.sezon_cekim_tarihi is null),
            'ornekler', (select coalesce(jsonb_agg(t), '[]')
                         from (
                             select o.isim, coalesce(o.kademe_override, o.kademe) as kademe, o.transfermarkt_id
                             from public.oyuncular o
                             where o.sezon_cekim_tarihi is not null
                               and coalesce(o.kademe_override, o.kademe) in ('unlu', 'bilinen')
                               and not exists (select 1 from public.oyuncu_sezon_istatistikleri s where s.oyuncu_id = o.id)
                             order by o.bilinirlik desc nulls last
                             limit 30
                         ) t)) into v_sonuc;

    elsif p_bolum = 6 then
        -- Şu an en değerli 15 oyuncu (profili çekilmiş olanlar)
        select coalesce(jsonb_agg(t order by t.deger desc), '[]') into v_sonuc
        from (
            select o.isim, coalesce(k.isim, o.guncel_kulup_tm_id::text) as kulup, o.guncel_piyasa_degeri as deger,
                   o.profil_cekim_tarihi
            from public.oyuncular o
            left join public.kulupler k on k.transfermarkt_id = o.guncel_kulup_tm_id::text
            where o.profil_cekim_tarihi is not null and o.guncel_piyasa_degeri is not null
            order by o.guncel_piyasa_degeri desc
            limit 15
        ) t;

    elsif p_bolum = 7 then
        -- Boyutlar (bayt)
        select jsonb_build_object(
            'satir', (select count(*) from public.oyuncu_sezon_istatistikleri),
            'tablo', pg_total_relation_size('public.oyuncu_sezon_istatistikleri'),
            'turnuvalar', pg_total_relation_size('public.turnuvalar'),
            'veritabani', pg_database_size(current_database())) into v_sonuc;

    else
        raise exception 'Geçersiz bölüm: %', p_bolum;
    end if;

    return v_sonuc;
end;
$$;

revoke execute on function public.sezon_kontrol_raporu(integer, integer[], integer[], text[]) from public, anon, authenticated;
grant execute on function public.sezon_kontrol_raporu(integer, integer[], integer[], text[]) to service_role;

commit;
