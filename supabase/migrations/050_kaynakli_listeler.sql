-- 050: Wikipedia kaynaklı Top 10 listeleri (Top 10 soru havuzu, Adım 4)
-- Supabase SQL Editor'da tek seferde çalıştırılır. Hata olursa hiçbir değişiklik uygulanmaz.
-- 049_sezon_istatistikleri.sql'den sonra çalıştırılmalıdır. Tekrar çalıştırılabilir.
-- Uygulamayı ve gece işini değiştirmez: sadece data_miner'ın (kaynakli_listeler.py) yazacağı tabloyu açar.
--
-- Neden: Top 10'un bazı listelerinde (Şampiyonlar Ligi gol krallığı, kulüp tarihinin golcüleri, teknik direktörler,
-- kupa şampiyonları) veritabanımızda olmayan oyuncu, hoca ve kulüpler var. Bu listeler İngilizce Wikipedia'dan bir kez
-- çekilip saklanır; gece işi Adım 5'te bunları soru bankasına alır. Eşleştirme isimle değil, Wikipedia bağlantısı →
-- Wikidata → Transfermarkt kimliğiyle yapılır.
--
-- Eklenenler:
--   top10_kaynak_listeleri       : her liste bir satır. kod: K1 … K10, B2, B3 (01_soru_havuzu.md K ve B tabloları).
--                                  anahtar: listenin değişkeni (sezon başlangıç yılı, kulüp TM kimliği, ülke, kupa…).
--                                  baslik_degiskeni: başlığa girecek metin ("2023/24", "Galatasaray"…).
--                                  satirlar: [{sira, cevap_tipi, cevap_id, kaynak_isim, deger, ipucu}]. cevap_id bizim
--                                  tablodaki kimliktir (oyuncular / teknik_direktorler / kulupler.id). Sıralama listelerinde
--                                  11. satır da varsa saklanır (10. ile 11. eşitliği için).
--                                  durum: tamam ya da hatali (hata metninde neden ve kaynaktaki isim yazar).
--   teknik_direktorler.sira      : boş bırakılabilir. Bu kolon 115 kişilik eski listenin sırasıdır; Wikipedia'dan
--                                  eklenen hocalarda boş kalır (unique kısıtı durur, boşlar birbirini engellemez).
--   teknik_direktorler.kaynak    : elle_115 (026'daki liste) ya da wikipedia.
--
-- Erişim (CLAUDE.md madde 16): top10_kaynak_listeleri uygulamaya kapalı (RLS açık, politika yok, anon ve
-- authenticated'ın izni yok). Sadece data_miner ve gece işi (secret anahtar, service_role) okur ve yazar.
-- teknik_direktorler'in okuma izni değişmez: 026'dan beri RLS açık ve politikası yok, yeni kaynak kolonu da bu yüzden
-- uygulamaya kapalıdır.
--
-- Kontrol (çalıştırdıktan sonra):
--   select count(*) from public.top10_kaynak_listeleri;                                       -> 0 (çekimden önce)
--   select kaynak, count(*) from public.teknik_direktorler group by kaynak;                   -> elle_115 | 115
--   select is_nullable from information_schema.columns
--   where table_name = 'teknik_direktorler' and column_name = 'sira';                         -> YES

begin;

-- 1) Kaynaklı listeler
create table if not exists public.top10_kaynak_listeleri (
    id uuid primary key default gen_random_uuid(),
    kod text not null,
    anahtar text not null,
    baslik_degiskeni text not null,
    kaynak_url text not null,
    cekim_tarihi timestamptz not null default now(),
    satirlar jsonb not null default '[]',
    durum text not null,
    hata text,
    unique (kod, anahtar),
    constraint top10_kaynak_listeleri_durum_kontrol check (durum in ('tamam', 'hatali'))
);

alter table public.top10_kaynak_listeleri enable row level security;
revoke all on public.top10_kaynak_listeleri from anon, authenticated;

-- 2) Teknik direktörler: Wikipedia'dan yeni hoca eklenebilsin
alter table public.teknik_direktorler alter column sira drop not null;

alter table public.teknik_direktorler add column if not exists kaynak text not null default 'elle_115';

do $$
begin
    if not exists (select 1 from pg_constraint where conname = 'teknik_direktorler_kaynak_kontrol') then
        alter table public.teknik_direktorler
            add constraint teknik_direktorler_kaynak_kontrol check (kaynak in ('elle_115', 'wikipedia'));
    end if;
end $$;

commit;
