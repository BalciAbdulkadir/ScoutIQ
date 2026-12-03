-- 053: Top 10 soru bankası (Top 10 soru havuzu, Adım 1)
-- Supabase SQL Editor'da tek seferde çalıştırılır. Hata olursa hiçbir değişiklik uygulanmaz. Tekrar çalıştırılabilir.
-- 052_k11_unlu_override.sql'den sonra çalıştırılmalıdır. Uygulamayı değiştirmez, eski uygulama sürümünü bozmaz.
--
-- Sıra (önemli): PR main'e birleşir → bu dosya çalıştırılır → backend imajı yeniden yüklenir (CLOUD_RUN.md 9. adım)
-- → iş bir kez --top10-banka-doldur ile çalıştırılır. Yeni backend top10_sorulari.banka_id'ye yazdığı için imaj bu
-- dosyadan önce yüklenirse Top 10 üretilemez.
--
-- Neden: Top 10 sorusu gece işinde sıfırdan hesaplanıyordu; kimse soruyu yayından önce görmüyordu. Listeler artık
-- önceden üretilip bu bankada tutulur (backend --top10-banka-doldur). Kurallardan geçen güçlü listeler kendiliğinden
-- onaylanır (8+ ünlü), sınırdakiler (6-7 ünlü) elle onaylanır (--top10-banka-rapor CSV'si + --top10-onay). Gece işi
-- sadece onaylı listelerden seçer.
--
-- Eklenenler:
--   top10_bankasi               : her liste bir satır, (sablon, anahtar) tekil. sablon: T1 … T8, B1 (ileride S, K, P …);
--                                 anahtar: şablonun değişkeni (kulüp TM kimliği, lig kodu, ülke, sezon, yıl; elle
--                                 listelerde sadeleştirilmiş başlık). eksen: transfer, odul, sezon, kaynak, deger.
--                                 satirlar: [{sira, cevap_id, isim, uyruk, deger, satir_ipucu}] (ilk 10).
--                                 icerik_ozeti: satırların özeti (sira, cevap_id, deger, satir_ipucu); değişmediyse
--                                 doldurma satıra dokunmaz, elle karar korunur.
--                                 kolaylik: 10 satırın bilinirlik sırası ortalaması (sırası olmayan 5000), küçük = kolay.
--                                 durum: aday, onayli, red. elle_karar: durum elle verildi (içerik değişince silinir).
--                                 gecerlilik_bitis: sadece "şu an" listelerinde dolu. son_yayin_tarihi: en son yayın günü.
--   top10_banka_doldurmalari    : her doldurmanın kaydı. 18.00 çalışması en son doldurma 30 günden eskiyse bankayı
--                                 yeniden doldurur; satırlara dokunulmadığı için tarih bu tablodan okunur.
--   top10_sorulari.banka_id     : soru bankadan seçildiyse bankadaki satır; canlı hesaba düşüldüyse boş.
--
-- Erişim (CLAUDE.md madde 16: cevaplar oyun bitmeden telefona inmez): iki tablo da uygulamaya kapalı (RLS açık,
-- politika yok, anon ve authenticated'ın izni yok). Sadece gece işi (secret anahtar, service_role) okur ve yazar.
-- top10_sorulari zaten kapalı (029), yeni banka_id kolonu da kapalıdır.
--
-- Kontrol (çalıştırdıktan sonra):
--   select count(*) from public.top10_bankasi;                                                -> 0 (doldurmadan önce)
--   select relrowsecurity from pg_class where relname in ('top10_bankasi', 'top10_banka_doldurmalari');  -> true, true
--   select count(*) from pg_policies where tablename in ('top10_bankasi', 'top10_banka_doldurmalari');   -> 0
--   select column_name from information_schema.columns
--   where table_name = 'top10_sorulari' and column_name = 'banka_id';                         -> banka_id
-- Doldurmadan sonra:
--   select sablon, durum, count(*) from public.top10_bankasi group by 1, 2 order by 1, 2;
--   select zaman, eklenen, guncellenen from public.top10_banka_doldurmalari order by zaman desc limit 1;

begin;

-- 1) Soru bankası
create table if not exists public.top10_bankasi (
    id uuid primary key default gen_random_uuid(),
    sablon text not null,
    anahtar text not null,
    eksen text not null,
    liste_turu text not null default 'sirala',
    cevap_tipi text not null default 'oyuncu',
    baslik text not null,
    alt_baslik text,
    satirlar jsonb not null default '[]',
    icerik_ozeti text not null,
    unlu_sayisi smallint,
    kolaylik real,
    durum text not null,
    durum_nedeni text,
    elle_karar boolean not null default false,
    kaynak text not null default 'veri',
    kaynak_url text,
    uretim_tarihi timestamptz not null default now(),
    gecerlilik_bitis date,
    son_yayin_tarihi date,
    unique (sablon, anahtar),
    constraint top10_bankasi_eksen_kontrol check (eksen in ('transfer', 'odul', 'sezon', 'kaynak', 'deger')),
    constraint top10_bankasi_liste_turu_kontrol check (liste_turu in ('sirala', 'son10')),
    constraint top10_bankasi_cevap_tipi_kontrol check (cevap_tipi in ('oyuncu', 'teknik_direktor', 'kulup')),
    constraint top10_bankasi_durum_kontrol check (durum in ('aday', 'onayli', 'red')),
    constraint top10_bankasi_kaynak_kontrol check (kaynak in ('veri', 'wikipedia', 'elle'))
);

create index if not exists top10_bankasi_durum_idx on public.top10_bankasi (durum);

alter table public.top10_bankasi enable row level security;
revoke all on public.top10_bankasi from anon, authenticated;

-- 2) Doldurma kayıtları
create table if not exists public.top10_banka_doldurmalari (
    id bigint generated always as identity primary key,
    zaman timestamptz not null default now(),
    eklenen integer not null default 0,
    guncellenen integer not null default 0,
    baslik_guncellenen integer not null default 0,
    degismeyen integer not null default 0,
    korunan integer not null default 0
);

alter table public.top10_banka_doldurmalari enable row level security;
revoke all on public.top10_banka_doldurmalari from anon, authenticated;

-- 3) Günün sorusu hangi banka satırından seçildi
alter table public.top10_sorulari
    add column if not exists banka_id uuid references public.top10_bankasi (id) on delete set null;

commit;
