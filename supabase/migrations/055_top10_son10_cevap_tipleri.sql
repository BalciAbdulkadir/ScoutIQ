-- 055: Top 10'da son 10 listeleri, teknik direktör ve kulüp cevapları (Top 10 soru havuzu, Adım 6)
-- Supabase SQL Editor'da tek seferde çalıştırılır. Hata olursa hiçbir değişiklik uygulanmaz.
-- 054_izgara_yeni_basliklar.sql'den sonra çalıştırılmalıdır. Tekrar çalıştırılamaz: ikinci çalıştırma yedek tablo zaten
-- olduğu için ilk satırlarda durur ve hiçbir şeyi değiştirmez.
--
-- SIRA: Eski uygulamayı bozmaz; yeni türler backend ayarıyla açılır.
--   PR main'e birleşir → bu dosya oyun oynanmayan bir saatte (03.00–06.00) çalıştırılır → backend imajı yeniden
--   yüklenir (Top10YeniTurlerAcik kapalı kalır) → yeni uygulama sürümü yayına çıkar → en_dusuk_surum_kodu ayrı bir SQL
--   dosyasıyla yeni sürüme çekilir → ancak ondan sonra Cloud Run'da Top10__YeniTurlerAcik=true yapılır.
--   Eski sürüm son 10 / hoca / kulüp listesini oynayamaz: ayar açılmadan önce bütün kullanıcılar yeni sürümde olmalı.
--
-- Kurallar (katalog 01_soru_havuzu.md §2, CLAUDE.md Mod 5):
--   - Liste türü sıralama (sirala) ya da son 10 (son10, kronolojik) olabilir. Cevap oyuncu, teknik direktör ya da kulüp
--     olabilir. Son 10'da aynı cevap birden fazla satırdaysa (Lewandowski üç sezon) tek doğru tahmin hepsini doldurur.
--   - Skor dolan satır sayısıdır; 10 satır dolunca oyun biter. Puan formülü değişmez ("bulunan" = dolan satır).
--   - Can ve cansız kuralları aynen sürer: listede olmayan cevap 1 can götürür, aynı cevap ikinci kez can götürmez.
--   - Oyuncuda eşleşme isimle (030: aynı isimli oyuncular tek cevaptır), hocada ve kulüpte kimlikle.
--
-- Değişenler:
--   top10_cevaplari     : cevap_tipi (varsayılan oyuncu), teknik_direktor_id, kulup_id, satir_ipucu. oyuncu_id boş
--                         bırakılabilir; cevap_tipi'ne uyan tek kimlik dolu olmalı. Uygulamaya kapalı kalır (029).
--   top10_tahminleri    : tahmin başına tek kayıt. cevap_tipi, teknik_direktor_id, kulup_id eklendi, oyuncu_id boş
--                         bırakılabilir. Aynı cevap bir oyunda iki kez yazılamaz (oyuncuda isimle, hocada ve kulüpte
--                         kimlikle; kısmi tekil indeksler).
--                         oyuncu_isim : adı değişmedi (eski sürüm bu adla okur); bütün tiplerde cevabın görünen ismi.
--                         sira        : adı değişmedi (eski sürüm bu adla okur). ANLAMI: tahminin doldurduğu ilk
--                                       (en küçük) sıra, null ise yanlış tahmin. Sıralama listelerinde tek doldurulan
--                                       sıradır, yani eskisiyle aynı. puan_hesapla (043) kalan canı "sira is null"
--                                       satırlarından saydığı için değişmeden doğru çalışır.
--                         Okuma izni: eski kolonlar (kendi satırları, 029 politikası) eskisi gibi; yeni üç kolon
--                         uygulamaya açık değildir (madde 16), uygulama okumaz.
--   top10_tahmin_siralari (yeni): bir tahminin doldurduğu her satır bir kayıt. (kullanici_id, oyun_id, sira) tekil:
--                         bir satır bir oyunda bir kez dolar. Doldurulan satırların ASIL KAYNAĞI budur; skor buradan
--                         sayılır. (tahmin_id, kullanici_id, oyun_id) top10_tahminleri'ne bağlıdır: sıranın kullanıcısı
--                         ve oyunu tahminle aynı olmak zorunda. Uygulamaya kapalı (RLS açık, politika yok); uygulama
--                         bulunan satırları top10_cevaplar'ın bulundu alanından alır.
--   top10_tahminleri_yedek_055 (yeni): taşımadan önceki tablonun tam kopyası. RLS açık, politika yok. Dosyanın
--                         sonundaki silme satırı, her şey doğrulandıktan sonra elle çalıştırılır.
--   teknik_direktorler, kulupler: isim_sade ve isim_kelimeler (hesaplanmış) + trigram indeksi, arama için (048'deki
--                         gibi). Yeni kolonlar kimseye açık değildir; sadece arama fonksiyonları okur.
--   top10_tahmin_cevap  (yeni): tahmin. Kilit, süre, cansız ve can mantığı 045'teki top10_tahmin gövdesinden.
--   top10_tahmin        : eski uygulama için kalır, içi top10_tahmin_cevap(.., 'oyuncu', ..)'ya yönlenir, eski dönüş
--                         biçimini korur ('sira' = doldurulan ilk sıra).
--   top10_pes_et        : skor top10_tahmin_siralari'ndan sayılır (037'deki gövde).
--   top10_cevaplar      : bulunan satırlar top10_tahmin_siralari'ndan; hoca ve kulüp cevapları da döner. Dönüşe
--                         cevap_tipi, ipucu, bulundu eklendi (eski alanlar aynı adla kalır; foto_url hocada fotoğraf,
--                         kulüpte logo). Dönüş tipi değiştiği için silinip yeniden kurulur.
--   teknik_direktor_ara, kulup_ara (yeni): öneri listesi, oyuncu_ara (048) ile aynı yol. Parametre adı oyuncu_ara'daki
--                         gibi p_arama (uygulama üç aramayı aynı biçimde çağırır).
-- Değişmeyenler: oyun_ac (045) ve bitmis_oyun_sorulari (042) soru verisini olduğu gibi döndürür; liste_turu, cevap_tipi
--   ve satır ipucu soru verisine backend'den gelir. puan_hesapla (043), puan_yaz (045), seri ve liderlik
--   top10_tahminleri'ni ya hiç okumaz ya da sadece "sira is null" sayar. hesabimi_sil (033) kullanici_id kolonu olan
--   bütün tabloları kendisi bulur: top10_tahmin_siralari ve yedek tablo da silinir.
--
-- Taşıma: mevcut her satır yeni yapıda bir tahmin olarak kalır (cevap_tipi oyuncu); sırası dolu her satır için
--   top10_tahmin_siralari'na bir kayıt girer. Önce yeni tekil kısıtları bozacak tekrar var mı bakılır, varsa iş durur.
--   Sonra aynı işlemin içinde doğrulanır; tek bir uyuşmazlıkta her şey geri alınır:
--     - taşınan sıra sayısı = eski tabloda sırası dolu satır sayısı, tahmin sayısı = eski satır sayısı;
--     - her Top 10 kaydında yeni yapıdan sayılan skor = kullanici_oyun_gecmisi.skor;
--     - her oyunda yanlış tahmin sayısı (can buna bağlı) eskisiyle aynı;
--     - her tahminde sira = doldurduğu en küçük sıra (null ise hiç sırası yok).
--
-- Kontrol (çalıştırdıktan sonra):
--   select (select count(*) from public.top10_tahminleri_yedek_055 where sira is not null)
--        = (select count(*) from public.top10_tahmin_siralari);                                       -> true
--   select count(*) from public.top10_tahminleri where cevap_tipi <> 'oyuncu';                        -> 0
--   select pg_get_function_result('public.top10_cevaplar(uuid)'::regprocedure);
--     -> TABLE(sira integer, oyuncu_isim text, foto_url text, deger text, cevap_tipi text, ipucu text, bulundu boolean)
--   select has_function_privilege('anon', 'public.top10_tahmin_cevap(uuid, text, uuid)', 'execute');   -> false
--   select has_table_privilege('authenticated', 'public.top10_tahmin_siralari', 'select');           -> false
--   select * from public.teknik_direktor_ara('emre');  -> Emre Belözoğlu hoca kaydıyla (teknik_direktorler.id)
--   select * from public.kulup_ara('fener');           -> Fenerbahçe, logosuyla
-- Senaryo testleri (Lewandowski 3 satır, tekrar, can, 10 satır, cansız, eski top10_tahmin, hesap silme):
--   supabase/testler/055_top10_cevap_tipleri_test.sql. Kendi işleminde çalışır ve sonunda her şeyi geri alır.

begin;

-- 0) Taşıma sürerken tahmin gelmesin: aynı anda gelen tahmin bu işlem bitene kadar bekler
lock table public.top10_tahminleri in exclusive mode;

-- 1) Yedek: değişiklikten önceki tablonun tam kopyası. Uygulamaya kapalı (RLS açık, politika yok).
create table public.top10_tahminleri_yedek_055 as
select * from public.top10_tahminleri;

alter table public.top10_tahminleri_yedek_055 enable row level security;
revoke all on public.top10_tahminleri_yedek_055 from public, anon, authenticated;

-- 2) Ön kontrol: yeni tekil kısıtları bozacak tekrar var mı (eski kısıtlar bunları zaten engelliyordu, yine de bakılır)
do $$
declare
    v_ornek text;
begin
    select string_agg(format('oyun %s, kullanıcı %s, sıra %s (%s satır)', x.oyun_id, x.kullanici_id, x.sira, x.adet), '; ')
    into v_ornek
    from (
        select t.oyun_id, t.kullanici_id, t.sira, count(*) as adet
        from public.top10_tahminleri t
        where t.sira is not null
        group by t.oyun_id, t.kullanici_id, t.sira
        having count(*) > 1
        order by t.oyun_id, t.kullanici_id, t.sira
        limit 5
    ) x;
    if v_ornek is not null then
        raise exception '055 durdu: aynı sıra bir oyunda birden çok tahminde: %', v_ornek;
    end if;

    select string_agg(format('oyun %s, kullanıcı %s, %s (%s satır)', x.oyun_id, x.kullanici_id, x.oyuncu_isim, x.adet), '; ')
    into v_ornek
    from (
        select t.oyun_id, t.kullanici_id, t.oyuncu_isim, count(*) as adet
        from public.top10_tahminleri t
        group by t.oyun_id, t.kullanici_id, t.oyuncu_isim
        having count(*) > 1
        order by t.oyun_id, t.kullanici_id, t.oyuncu_isim
        limit 5
    ) x;
    if v_ornek is not null then
        raise exception '055 durdu: aynı oyuncu bir oyunda birden çok tahminde: %', v_ornek;
    end if;

    if exists (select 1 from public.top10_tahminleri where oyuncu_id is null) then
        raise exception '055 durdu: oyuncu_id boş tahmin var';
    end if;
end;
$$;

-- 3) Günün cevap listesi: cevap tipi ve satır ipucu
alter table public.top10_cevaplari
    add column cevap_tipi text not null default 'oyuncu',
    add column teknik_direktor_id uuid references public.teknik_direktorler (id) on delete cascade,
    add column kulup_id uuid references public.kulupler (id) on delete cascade,
    add column satir_ipucu text,                          -- Son 10'da sezon ya da yıl aralığı: "2024/25 · 31 gol"
    alter column oyuncu_id drop not null;

alter table public.top10_cevaplari
    add constraint top10_cevaplari_cevap_kimligi check (
        (cevap_tipi = 'oyuncu' and oyuncu_id is not null and teknik_direktor_id is null and kulup_id is null)
        or (cevap_tipi = 'teknik_direktor' and teknik_direktor_id is not null and oyuncu_id is null and kulup_id is null)
        or (cevap_tipi = 'kulup' and kulup_id is not null and oyuncu_id is null and teknik_direktor_id is null));

-- 4) Tahminler: tahmin başına tek kayıt, cevap tipiyle
alter table public.top10_tahminleri
    add column cevap_tipi text not null default 'oyuncu',
    add column teknik_direktor_id uuid references public.teknik_direktorler (id) on delete cascade,
    add column kulup_id uuid references public.kulupler (id) on delete cascade,
    alter column oyuncu_id drop not null;

alter table public.top10_tahminleri
    add constraint top10_tahminleri_cevap_kimligi check (
        (cevap_tipi = 'oyuncu' and oyuncu_id is not null and teknik_direktor_id is null and kulup_id is null)
        or (cevap_tipi = 'teknik_direktor' and teknik_direktor_id is not null and oyuncu_id is null and kulup_id is null)
        or (cevap_tipi = 'kulup' and kulup_id is not null and oyuncu_id is null and teknik_direktor_id is null));

comment on column public.top10_tahminleri.sira is
    'Tahminin doldurduğu ilk (en küçük) sıra; null ise yanlış tahmin. Doldurulan bütün sıralar top10_tahmin_siralari''nda (055).';
comment on column public.top10_tahminleri.oyuncu_isim is
    'Cevabın görünen ismi (oyuncu, teknik direktör ya da kulüp). Ad eski uygulama için değişmedi (055).';

-- Eski "aynı isim bir kez" kısıtı (029) yerine cevap tipine göre kısmi tekil indeksler. Kısıtın adı veritabanından
-- bulunur (029 adsız yazmıştı).
do $$
declare
    v_ad text;
begin
    select c.conname into v_ad
    from pg_constraint c
    where c.conrelid = 'public.top10_tahminleri'::regclass
      and c.contype = 'u'
      and (select array_agg(a.attname::text) from pg_attribute a
           where a.attrelid = c.conrelid and a.attnum = any (c.conkey))
          @> array['kullanici_id', 'oyun_id', 'oyuncu_isim']
      and cardinality(c.conkey) = 3;
    if v_ad is null then
        raise exception '055 durdu: top10_tahminleri''nde (kullanici_id, oyun_id, oyuncu_isim) tekil kısıtı bulunamadı';
    end if;
    execute format('alter table public.top10_tahminleri drop constraint %I', v_ad);
end;
$$;

create unique index top10_tahminleri_oyuncu_tekil
    on public.top10_tahminleri (kullanici_id, oyun_id, oyuncu_isim) where cevap_tipi = 'oyuncu';
create unique index top10_tahminleri_hoca_tekil
    on public.top10_tahminleri (kullanici_id, oyun_id, teknik_direktor_id) where cevap_tipi = 'teknik_direktor';
create unique index top10_tahminleri_kulup_tekil
    on public.top10_tahminleri (kullanici_id, oyun_id, kulup_id) where cevap_tipi = 'kulup';

-- unique (kullanici_id, oyun_id, sira) (029) kalır: ilk sıra iki tahminde olamaz.
-- Sıralar tablosunun bileşik yabancı anahtarı için:
alter table public.top10_tahminleri
    add constraint top10_tahminleri_kimlik_kullanici_oyun unique (id, kullanici_id, oyun_id);

-- Okuma izni: eski kolonlar eskisi gibi (eski sürüm oyuncu_isim ve sira'yı okur, kullanici_id / oyun_id ile süzer,
-- olusturma_zamani ile sıralar). Yeni kolonlar (cevap_tipi, teknik_direktor_id, kulup_id) açık değildir.
-- Satır izni değişmez: kullanıcı sadece kendi tahminlerini görür (029 politikası).
revoke select on public.top10_tahminleri from anon, authenticated;
grant select (id, kullanici_id, oyun_id, oyuncu_id, oyuncu_isim, sira, olusturma_zamani)
    on public.top10_tahminleri to authenticated;

-- 5) Doldurulan sıralar. Uygulamaya kapalı: bulunan satırlar top10_cevaplar'ın bulundu alanıyla gelir.
create table public.top10_tahmin_siralari (
    kullanici_id uuid not null,
    oyun_id uuid not null references public.gunluk_oyunlar (id) on delete cascade,
    sira smallint not null check (sira between 1 and 10),
    tahmin_id uuid not null,
    primary key (kullanici_id, oyun_id, sira),
    foreign key (tahmin_id, kullanici_id, oyun_id)
        references public.top10_tahminleri (id, kullanici_id, oyun_id) on delete cascade
);

create index top10_tahmin_siralari_tahmin_idx on public.top10_tahmin_siralari (tahmin_id);

alter table public.top10_tahmin_siralari enable row level security;
revoke all on public.top10_tahmin_siralari from public, anon, authenticated;

-- 6) Taşıma: sırası dolu her eski tahmin için bir sıra kaydı
insert into public.top10_tahmin_siralari (kullanici_id, oyun_id, sira, tahmin_id)
select t.kullanici_id, t.oyun_id, t.sira, t.id
from public.top10_tahminleri t
where t.sira is not null;

-- 7) Doğrulama: tek bir uyuşmazlıkta her şey geri alınır
do $$
declare
    v_eski integer;
    v_yeni integer;
    v_adet integer;
    v_ornek text;
begin
    -- Taşınan sıra sayısı
    select count(*) into v_eski from public.top10_tahminleri_yedek_055 where sira is not null;
    select count(*) into v_yeni from public.top10_tahmin_siralari;
    if v_eski <> v_yeni then
        raise exception '055 geri alındı: eski tabloda sırası dolu % satır var, % sıra taşındı', v_eski, v_yeni;
    end if;

    -- Tahmin sayısı
    select count(*) into v_eski from public.top10_tahminleri_yedek_055;
    select count(*) into v_yeni from public.top10_tahminleri;
    if v_eski <> v_yeni then
        raise exception '055 geri alındı: eski tabloda % tahmin var, yeni tabloda %', v_eski, v_yeni;
    end if;

    -- Skor: her Top 10 kaydında yeni yapıdan sayılan skor = kayıtlı skor
    with fark as (
        select g.oyun_id, g.kullanici_id, g.skor,
               (select count(*) from public.top10_tahmin_siralari s
                where s.kullanici_id = g.kullanici_id and s.oyun_id = g.oyun_id)::integer as hesap
        from public.kullanici_oyun_gecmisi g
        where g.oyun_tipi = 'top10'
    ), uymayan as (
        select * from fark where skor is distinct from hesap
    )
    select (select count(*) from uymayan),
           (select string_agg(format('oyun %s (kullanıcı %s): kayıtlı %s, hesaplanan %s', u.oyun_id, u.kullanici_id, u.skor, u.hesap), '; ')
            from (select * from uymayan order by oyun_id, kullanici_id limit 5) u)
    into v_adet, v_ornek;
    if v_adet > 0 then
        raise exception '055 geri alındı: % oyunda skor tutmuyor. İlk 5: %', v_adet, v_ornek;
    end if;

    -- Yanlış tahmin sayısı (can buna bağlı): eski "sira is null" = yeni "hiç sırası olmayan tahmin"
    with eski as (
        select y.oyun_id, y.kullanici_id, count(*) filter (where y.sira is null)::integer as yanlis
        from public.top10_tahminleri_yedek_055 y
        group by y.oyun_id, y.kullanici_id
    ), yeni as (
        select t.oyun_id, t.kullanici_id,
               count(*) filter (where not exists (
                   select 1 from public.top10_tahmin_siralari s where s.tahmin_id = t.id))::integer as yanlis
        from public.top10_tahminleri t
        group by t.oyun_id, t.kullanici_id
    ), uymayan as (
        select coalesce(e.oyun_id, n.oyun_id) as oyun_id, coalesce(e.kullanici_id, n.kullanici_id) as kullanici_id,
               e.yanlis as eski_yanlis, n.yanlis as yeni_yanlis
        from eski e
        full join yeni n on n.oyun_id = e.oyun_id and n.kullanici_id = e.kullanici_id
        where e.yanlis is distinct from n.yanlis
    )
    select (select count(*) from uymayan),
           (select string_agg(format('oyun %s (kullanıcı %s): eski %s, yeni %s', u.oyun_id, u.kullanici_id, u.eski_yanlis, u.yeni_yanlis), '; ')
            from (select * from uymayan order by oyun_id, kullanici_id limit 5) u)
    into v_adet, v_ornek;
    if v_adet > 0 then
        raise exception '055 geri alındı: % oyunda yanlış tahmin sayısı tutmuyor. İlk 5: %', v_adet, v_ornek;
    end if;

    -- sira = tahminin doldurduğu en küçük sıra (null ise sırası yok)
    with uymayan as (
        select t.oyun_id, t.kullanici_id, t.sira,
               (select min(s.sira) from public.top10_tahmin_siralari s where s.tahmin_id = t.id) as ilk
        from public.top10_tahminleri t
    )
    select (select count(*) from uymayan where sira is distinct from ilk),
           (select string_agg(format('oyun %s (kullanıcı %s): sira %s, ilk sıra %s', u.oyun_id, u.kullanici_id, u.sira, u.ilk), '; ')
            from (select * from uymayan where sira is distinct from ilk order by oyun_id, kullanici_id limit 5) u)
    into v_adet, v_ornek;
    if v_adet > 0 then
        raise exception '055 geri alındı: % tahminde ilk sıra tutmuyor. İlk 5: %', v_adet, v_ornek;
    end if;
end;
$$;

-- 8) Arama için sadeleştirilmiş isim (048'deki oyuncular kolonlarıyla aynı)
alter table public.teknik_direktorler
    add column if not exists isim_sade text generated always as (public.isim_sadelestir(isim)) stored;
alter table public.teknik_direktorler
    add column if not exists isim_kelimeler text generated always as (public.isim_kelimeleri(isim)) stored;
alter table public.kulupler
    add column if not exists isim_sade text generated always as (public.isim_sadelestir(isim)) stored;
alter table public.kulupler
    add column if not exists isim_kelimeler text generated always as (public.isim_kelimeleri(isim)) stored;

-- Yeni kolonlar kimseye açık değildir (teknik_direktorler zaten kapalı, 026; kulupler'de sadece id, isim, logo_url, 040)
revoke select (isim_sade, isim_kelimeler) on public.teknik_direktorler from public, anon, authenticated;
revoke select (isim_sade, isim_kelimeler) on public.kulupler from public, anon, authenticated;

create index if not exists teknik_direktorler_isim_sade_trgm_idx
    on public.teknik_direktorler using gin (isim_sade extensions.gin_trgm_ops);
create index if not exists kulupler_isim_sade_trgm_idx
    on public.kulupler using gin (isim_sade extensions.gin_trgm_ops);

-- 9) Tahmin: listeden seçilen cevabın tipi ve kimliği. Cevap listedeyse henüz dolmamış bütün satırlarını doldurur.
--    Dönüş: { dogru, siralar: [sıra], satirlar: [{sira, deger}], tekrar, isim, gorsel, skor, kalan_can, bitti }
--    gorsel: oyuncu ve hocada fotoğraf, kulüpte logo (doğru tahminde listedeki cevabınki, 030). Cansız oyunda kalan_can null.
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

revoke execute on function public.top10_tahmin_cevap(uuid, text, uuid) from public, anon;
grant execute on function public.top10_tahmin_cevap(uuid, text, uuid) to authenticated;

-- 10) Eski uygulamanın tahmini: oyuncu cevabı olarak yeni fonksiyona gider, eski dönüş biçimiyle döner.
--     Dönüş: { dogru, sira, deger, tekrar, oyuncu_isim, foto_url, skor, kalan_can, bitti } (045 ile aynı);
--     sira = doldurulan ilk sıra. Sıralama + oyuncu listelerinde eskisiyle aynı sonuç.
create or replace function public.top10_tahmin(p_oyun_id uuid, p_oyuncu_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v jsonb := public.top10_tahmin_cevap(p_oyun_id, 'oyuncu', p_oyuncu_id);
begin
    return jsonb_build_object(
        'dogru', v -> 'dogru',
        'sira', v -> 'siralar' -> 0,
        'deger', v -> 'satirlar' -> 0 -> 'deger',
        'tekrar', v -> 'tekrar',
        'oyuncu_isim', v -> 'isim',
        'foto_url', v -> 'gorsel',
        'skor', v -> 'skor',
        'kalan_can', v -> 'kalan_can',
        'bitti', v -> 'bitti');
end;
$$;

revoke execute on function public.top10_tahmin(uuid, uuid) from public, anon;
grant execute on function public.top10_tahmin(uuid, uuid) to authenticated;

-- 11) Pes etme: oyun o anki skorla (dolan satır sayısı) biter. 037'deki gövde, skor sıralar tablosundan.
create or replace function public.top10_pes_et(p_oyun_id uuid)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_kullanici uuid := (select auth.uid());
    v_skor integer;
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    -- Gelecek tarihli oyun 00.00'dan önce oynanamaz (037)
    if not exists (
        select 1 from public.gunluk_oyunlar
        where id = p_oyun_id and tarih <= public.bugunun_tarihi()
    ) then
        raise exception 'Oyun bulunamadı';
    end if;

    select count(*) into v_skor
    from public.top10_tahmin_siralari
    where kullanici_id = v_kullanici and oyun_id = p_oyun_id;

    update public.kullanici_oyun_gecmisi
    set skor = v_skor, durum = 'tamamlandi'
    where kullanici_id = v_kullanici
      and oyun_id = p_oyun_id
      and oyun_tipi = 'top10'
      and durum = 'basladi';

    return v_skor;
end;
$$;

revoke execute on function public.top10_pes_et(uuid) from public, anon;
grant execute on function public.top10_pes_et(uuid) to authenticated;

-- 12) Bulunan satırlar her zaman; bütün liste sadece oyun bittikten sonra döner (037'deki kural).
--     bulundu: satırı kullanıcı doldurdu. Eski alanlar aynı adla kalır (eski sürüm sira, oyuncu_isim, foto_url, deger okur).
drop function if exists public.top10_cevaplar(uuid);

create function public.top10_cevaplar(p_oyun_id uuid)
returns table (sira integer, oyuncu_isim text, foto_url text, deger text, cevap_tipi text, ipucu text, bulundu boolean)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
    v_kullanici uuid := (select auth.uid());
    v_bitti boolean;
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    -- Gelecek tarihli oyunun cevabı dönmez (037)
    if not exists (
        select 1 from public.gunluk_oyunlar g
        where g.id = p_oyun_id and g.tarih <= public.bugunun_tarihi()
    ) then
        return;
    end if;

    select exists (
        select 1 from public.kullanici_oyun_gecmisi g
        where g.kullanici_id = v_kullanici and g.oyun_id = p_oyun_id and g.durum = 'tamamlandi'
    ) into v_bitti;

    return query
    select c.sira::integer,
           c.oyuncu_isim::text,
           coalesce(o.foto_url, h.foto_url, k.logo_url)::text,
           c.deger,
           c.cevap_tipi,
           c.satir_ipucu,
           s.sira is not null
    from public.top10_cevaplari c
    left join public.oyuncular o on o.id = c.oyuncu_id
    left join public.teknik_direktorler h on h.id = c.teknik_direktor_id
    left join public.kulupler k on k.id = c.kulup_id
    left join public.top10_tahmin_siralari s
           on s.kullanici_id = v_kullanici and s.oyun_id = p_oyun_id and s.sira = c.sira
    where c.oyun_id = p_oyun_id
      and (v_bitti or s.sira is not null)
    order by c.sira;
end;
$$;

revoke execute on function public.top10_cevaplar(uuid) from public, anon;
grant execute on function public.top10_cevaplar(uuid) to authenticated;

-- 13) Öneri listeleri: en az 2 harf, en fazla 8 sonuç. Bütün hocalar / kulüpler arasında arar, cevabı ele vermez.
--     Sıra: isimdeki bir kelime yazılanla başlıyor mu, sonra hocada bilinirlik sırası (026), kulüpte kademe (024).
create or replace function public.teknik_direktor_ara(p_arama text)
returns table (id uuid, isim text, ulke text, foto_url text)
language sql
stable
security definer
set search_path = ''
as $$
    with arama as (
        select public.isim_sadelestir(p_arama) as metin,
               ltrim(public.isim_kelimeleri(p_arama)) as kelimeler
    )
    select h.id, h.isim::text, h.ulke::text, h.foto_url::text
    from public.teknik_direktorler h, arama a
    where length(a.metin) >= 2
      and h.isim_sade like '%' || a.metin || '%'
    order by
        h.isim_kelimeler like '% ' || a.kelimeler || '%' desc,
        h.sira nulls last,
        h.isim,
        h.id
    limit 8;
$$;

revoke execute on function public.teknik_direktor_ara(text) from public, anon;
grant execute on function public.teknik_direktor_ara(text) to authenticated;

create or replace function public.kulup_ara(p_arama text)
returns table (id uuid, isim text, logo_url text)
language sql
stable
security definer
set search_path = ''
as $$
    with arama as (
        select public.isim_sadelestir(p_arama) as metin,
               ltrim(public.isim_kelimeleri(p_arama)) as kelimeler
    )
    select k.id, k.isim::text, k.logo_url::text
    from public.kulupler k, arama a
    where length(a.metin) >= 2
      and k.isim_sade like '%' || a.metin || '%'
    order by
        k.isim_kelimeler like '% ' || a.kelimeler || '%' desc,
        case k.kademe when 'buyuk' then 0 when 'bas_alti' then 1 when 'diger' then 2 else 3 end,
        k.isim,
        k.id
    limit 8;
$$;

revoke execute on function public.kulup_ara(text) from public, anon;
grant execute on function public.kulup_ara(text) to authenticated;

commit;

-- PostgREST yeni fonksiyonları ve top10_cevaplar'ın yeni dönüşünü hemen görsün
notify pgrst, 'reload schema';

-- Yedek tablo: her şey doğrulandıktan sonra (yeni sürüm birkaç gün sorunsuz oynandıktan sonra) ELLE çalıştırılır.
-- drop table public.top10_tahminleri_yedek_055;
