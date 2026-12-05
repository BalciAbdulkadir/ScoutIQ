-- 057: Oyuncu forma numaraları (Top 10 soru havuzu, Adım 7b: F1-F4)
-- Supabase SQL Editor'da tek seferde çalıştırılır. Hata olursa hiçbir değişiklik uygulanmaz. Tekrar çalıştırılabilir.
-- 056_cevap_bildirimleri.sql'den sonra çalıştırılmalıdır. Uygulamayı değiştirmez, eski uygulama sürümünü bozmaz.
--
-- Sıra: PR main'e birleşir → bu dosya çalıştırılır → data_miner/forma_numaralari.py (önce kulüpler, sonra --milli)
-- → backend imajı yeniden yüklenir (CLOUD_RUN.md 9. adım) → --top10-banka-doldur. İmaj bu dosyadan önce yüklenirse
-- sorun olmaz: tablo okunamazsa F şablonları o doldurmada liste üretmez.
--
-- Neden: Top 10'a forma numarası listeleri geliyor. F1 / F2: "{Kulüp}'te 10 / 7 numarayı giyen son 10 oyuncu" (19 kulüp,
-- Transfermarkt sezon kadroları, 2000/01'den son biten sezona). F3 / F4: "{Milli takım}'da 10 / 7 numarayı giyen son 10
-- farklı oyuncu" (12 milli takım, Wikipedia turnuva kadroları: Dünya Kupası, EURO, Copa América). Listeler gece işinin
-- soru bankasında (053) üretilir; bu tablo sadece ham veriyi tutar.
--
-- Eklenen:
--   oyuncu_forma_numaralari : her satır bir oyuncunun bir sezonda (kulüp) ya da bir turnuvada (milli takım) giydiği numara.
--     oyuncu_id    : oyuncular.id. Veritabanında bulunamayan oyuncuda boş; o zaman oyuncu_tm_id ve kaynak_isim doludur.
--                    Satır yine saklanır: numarayı giyen biri listeden sessizce düşmesin, liste "cevabı eşleşmeyen satır"
--                    nedeniyle reddedilsin.
--     oyuncu_tm_id : Transfermarkt oyuncu kimliği (biliniyorsa).
--     kaynak_isim  : kaynaktaki isim (rapor ve eşleşmeyen satır için).
--     sezon        : kulüpte sezonun başladığı yıl (2025 = 2025/26); milli takımda turnuvanın adındaki yıl (EURO 2020 = 2020).
--     kulup_tm_id  : kulübün Transfermarkt kimliği (milli takım satırında boş).
--     milli_takim  : milli takımın uyruk adı, oyuncular.uyruk ile aynı biçimde ("Brazil", "Türkiye"); kulüp satırında boş.
--     turnuva      : milli takım satırında DK (Dünya Kupası), EURO ya da COPA (Copa América); kulüp satırında boş.
--     numara       : forma numarası. Numarası boş görünen oyuncu yazılmaz (kulüpte numarası boş = satırı yok).
--     kaynak       : transfermarkt (kulüp) ya da wikipedia (milli takım).
--   Kulüp satırlarında kadrodaki bütün numaralar tutulur (F1/F2'nin "sezon ortası numara eksik olabilir" kontrolü,
--   numarası olmayan oyuncuyu bulmak için kadronun tamamına bakar). Milli takımda sadece 7 ve 10 numaralar tutulur.
--   Yeniden çekimde forma_numaralari.py bir kulüp-sezonun ya da bir milli takım-turnuvanın satırlarını silip yeniden yazar.
--
-- Erişim (CLAUDE.md madde 16): tablo uygulamaya kapalı (RLS açık, politika yok, anon ve authenticated'ın izni yok).
-- Sadece data_miner ve gece işi (secret anahtar, service_role) okur ve yazar. Cevapları ele verdiği için açılmaz.
--
-- Kontrol (çalıştırdıktan sonra):
--   select count(*) from public.oyuncu_forma_numaralari;                                       -> 0 (çekimden önce)
--   select relrowsecurity from pg_class where relname = 'oyuncu_forma_numaralari';             -> true
--   select count(*) from pg_policies where tablename = 'oyuncu_forma_numaralari';               -> 0
-- Çekimden sonra:
--   select kaynak, count(*), count(oyuncu_id) from public.oyuncu_forma_numaralari group by 1;
--   select sezon, kaynak_isim from public.oyuncu_forma_numaralari
--   where kulup_tm_id = 141 and numara = 10 order by sezon desc;                                 -> Galatasaray'ın 10 numaraları

begin;

create table if not exists public.oyuncu_forma_numaralari (
    id uuid primary key default gen_random_uuid(),
    oyuncu_id uuid references public.oyuncular (id) on delete cascade,
    oyuncu_tm_id text,
    kaynak_isim text not null,
    sezon smallint not null,
    kulup_tm_id integer,
    milli_takim text,
    turnuva text,
    numara smallint not null,
    kaynak text not null,
    cekim_tarihi timestamptz not null default now(),
    constraint oyuncu_forma_numaralari_takim_kontrol check (
        (kulup_tm_id is not null and milli_takim is null and turnuva is null)
        or (kulup_tm_id is null and milli_takim is not null and turnuva is not null)
    ),
    constraint oyuncu_forma_numaralari_turnuva_kontrol check (turnuva is null or turnuva in ('DK', 'EURO', 'COPA')),
    constraint oyuncu_forma_numaralari_kaynak_kontrol check (kaynak in ('transfermarkt', 'wikipedia')),
    constraint oyuncu_forma_numaralari_numara_kontrol check (numara between 1 and 99)
);

create index if not exists oyuncu_forma_numaralari_kulup_idx
    on public.oyuncu_forma_numaralari (kulup_tm_id, sezon);
create index if not exists oyuncu_forma_numaralari_milli_idx
    on public.oyuncu_forma_numaralari (milli_takim, turnuva, sezon);
create index if not exists oyuncu_forma_numaralari_oyuncu_idx
    on public.oyuncu_forma_numaralari (oyuncu_id);

alter table public.oyuncu_forma_numaralari enable row level security;
revoke all on public.oyuncu_forma_numaralari from anon, authenticated;

commit;
