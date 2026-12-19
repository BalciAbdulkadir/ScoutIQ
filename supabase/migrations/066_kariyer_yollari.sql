-- 066: Kariyer yolu verisi (kariyer_kulupleri, kariyer_yollari, kariyer_yolu_ozet)
-- Supabase SQL Editor'da tek seferde çalıştırılır. Hata olursa hiçbir değişiklik uygulanmaz.
-- 065_kiyas_ve_nadirlik_duzeltme.sql'den sonra çalıştırılır. Tekrar çalıştırılabilir: tablolar ve indeksler
-- "if not exists", fonksiyon "create or replace".
--
-- FL Kariyer (Mod 6), Adım 1: veri. Oyun fonksiyonları ve oyun tipleri 067'dedir (Adım 2).
--
-- SIRA: Eski uygulamayı bozmaz (sadece yeni tablolar ve backend'in kullandığı yeni bir fonksiyon). Zorunlu güncelleme
-- ve en_dusuk_surum_kodu değişikliği gerekmez.
--   PR main'e birleşir → bu dosya çalıştırılır → data_miner'da sırayla:
--     python kariyer_yollari.py --kulupler   (kulüp tablosu; Transfermarkt API açık olmalı, uzun sürer)
--     python kariyer_yollari.py --dene       (sadece rapor: kariyer_rapor.txt ve CSV'ler; veritabanına yazmaz)
--     rapor ve CSV'ler kontrol edilir, gerekirse kariyer_kulup_duzeltme.csv düzeltilip --kulupler tekrar çalıştırılır
--     python kariyer_yollari.py              (yolları yazar)
--
-- Yeni (hepsi uygulamaya kapalı: RLS açık, politika yok, anon ve authenticated'dan bütün izinler alınır; sadece backend
-- secret anahtarla ve security definer fonksiyonlar okur. Uygulama bunları okumaz, grant yazılmadı):
--   kariyer_kulupleri  : transferlerde geçen her Transfermarkt kulübü. Altyapı / B / II / U takımları ana_tm_id ile A
--                        takıma bağlanır; "Without Club", "Retired" gibi kulüp olmayan kayıtlar sahte = true.
--                        kaynak = 'elle' satırlarının isim, ana_tm_id ve sahte alanlarına betik dokunmaz
--                        (data_miner/kariyer_kulup_duzeltme.csv).
--   kariyer_yollari    : soru kademesindeki (unlu, bilinen, diger) oyuncuların gösterilecek yolu, durak durak.
--   kariyer_yolu_ozet  : oyuncu başına tek satır: imza (A takım tm_id'lerinin sırası, '>' ile), uygunluk ve nedeni.
--                        İmza bütün kademelerin oyuncuları için yazılır (aynı yolu olan oyuncu da doğru cevaptır).
--                        Transferi olmayan ya da hiç durağı görünmeyen oyuncunun imzası boştur.
--   kariyer_yolu_yaz(...) : betiğin bir grup oyuncunun yolunu ve özetini tek işlemde silip yeniden yazması için
--                        (yol kısalınca eski sira satırları kalmasın). Sadece service_role.
--
-- Kontrol (çalıştırdıktan sonra):
--   select relname, relrowsecurity from pg_class
--   where relname in ('kariyer_kulupleri', 'kariyer_yollari', 'kariyer_yolu_ozet');                    -> 3 x true
--   select count(*) from pg_policies
--   where tablename in ('kariyer_kulupleri', 'kariyer_yollari', 'kariyer_yolu_ozet');                   -> 0
--   select has_table_privilege('authenticated', 'public.kariyer_yollari', 'select');                   -> false
--   select has_table_privilege('authenticated', 'public.kariyer_yolu_ozet', 'select');                 -> false
--   select has_table_privilege('authenticated', 'public.kariyer_kulupleri', 'select');                 -> false
--   select has_function_privilege('authenticated', 'public.kariyer_yolu_yaz(uuid[], jsonb, jsonb)', 'execute'); -> false
--   select has_function_privilege('service_role', 'public.kariyer_yolu_yaz(uuid[], jsonb, jsonb)', 'execute');  -> true
-- Betik yazdıktan sonra:
--   select uygun, sebep, count(*) from public.kariyer_yolu_ozet group by 1, 2 order by 1, 2;
--   select k.isim, y.baslangic_yili, y.bitis_yili, y.kiralik
--   from public.kariyer_yollari y
--   join public.oyuncular o on o.id = y.oyuncu_id
--   join public.kariyer_kulupleri k on k.tm_id = y.kulup_tm_id
--   where o.transfermarkt_id = '128223' order by y.sira;                                               -> Morata'nın yolu

begin;

-- 1) Kulüpler
create table if not exists public.kariyer_kulupleri (
    tm_id integer primary key,                          -- Transfermarkt kulüp id'si
    isim text not null,                                 -- gösterilecek ad: kulupler.isim, yoksa Transfermarkt kısa adı
    logo_url text,                                      -- yoksa null (uygulama tebeşir arma çizer)
    ulke text,                                          -- kulübün ülkesi, oyuncular.uyruk ile aynı yazımda (yasaklı ülke kontrolü)
    ana_tm_id integer,                                  -- altyapı / B / II / U takımıysa ana takımın tm_id'si; A takımıysa null
    sahte boolean not null default false,               -- Without Club, Retired, Career break, Unknown ...
    kaynak text not null default 'otomatik' check (kaynak in ('otomatik', 'elle')),
    guncelleme timestamptz,                             -- logo ve ülkenin çözüldüğü an; null ise henüz çözülmedi
    check (ana_tm_id is null or ana_tm_id <> tm_id)
);

alter table public.kariyer_kulupleri enable row level security;
revoke all on public.kariyer_kulupleri from anon, authenticated;

-- 2) Yollar: soru kademesindeki oyuncuların gösterilecek durakları, eskiden yeniye
create table if not exists public.kariyer_yollari (
    oyuncu_id uuid not null references public.oyuncular (id) on delete cascade,
    sira smallint not null check (sira >= 1),           -- 1'den başlar, eskiden yeniye
    kulup_tm_id integer not null references public.kariyer_kulupleri (tm_id),  -- A takımın tm_id'si
    baslangic_yili smallint,                            -- A takımda ilk maçın sezonu; bilinmiyorsa durağa giriş yılı
    bitis_yili smallint,                                -- süren durakta null
    kiralik boolean not null,
    mac smallint,                                       -- bu durakta A takımdaki resmi maç (biliniyorsa; rapor için)
    primary key (oyuncu_id, sira),
    check (bitis_yili is null or baslangic_yili is null or bitis_yili >= baslangic_yili)
);

alter table public.kariyer_yollari enable row level security;
revoke all on public.kariyer_yollari from anon, authenticated;

-- 3) Özet: oyuncu başına tek satır
create table if not exists public.kariyer_yolu_ozet (
    oyuncu_id uuid primary key references public.oyuncular (id) on delete cascade,
    imza text,                                          -- '418>506>418>631>13>...'; durağı olmayan oyuncuda null
    durak_sayisi smallint not null default 0,
    farkli_kulup smallint not null default 0,
    uygun boolean not null,                             -- soru olabilir mi
    -- uygun değilse neden: kademe_disi, yasakli, transfer_yok, tutarsiz, ulke_yok, yasakli_ulke, kisa_yol, uzun_yol,
    -- uyruk_yok (data_miner/kariyer_yollari.py başındaki açıklama)
    sebep text,
    hesap_tarihi timestamptz not null default now(),
    check (uygun = (sebep is null)),
    check (not uygun or imza is not null)
);

create index if not exists kariyer_yolu_ozet_imza_idx on public.kariyer_yolu_ozet (imza);

alter table public.kariyer_yolu_ozet enable row level security;
revoke all on public.kariyer_yolu_ozet from anon, authenticated;

-- 4) Betiğin yazma fonksiyonu: verilen oyuncuların eski satırları silinir, yenileri eklenir (tek işlem).
--    p_ozetler: [{oyuncu_id, imza, durak_sayisi, farkli_kulup, uygun, sebep}]
--    p_yollar : [{oyuncu_id, sira, kulup_tm_id, baslangic_yili, bitis_yili, kiralik, mac}]
create or replace function public.kariyer_yolu_yaz(p_oyuncu_idleri uuid[], p_ozetler jsonb, p_yollar jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
    delete from public.kariyer_yollari where oyuncu_id = any(p_oyuncu_idleri);
    delete from public.kariyer_yolu_ozet where oyuncu_id = any(p_oyuncu_idleri);

    insert into public.kariyer_yolu_ozet (oyuncu_id, imza, durak_sayisi, farkli_kulup, uygun, sebep, hesap_tarihi)
    select r.oyuncu_id, r.imza, r.durak_sayisi, r.farkli_kulup, r.uygun, r.sebep, now()
    from jsonb_to_recordset(coalesce(p_ozetler, '[]'::jsonb)) as r (
        oyuncu_id uuid, imza text, durak_sayisi smallint, farkli_kulup smallint, uygun boolean, sebep text);

    insert into public.kariyer_yollari (oyuncu_id, sira, kulup_tm_id, baslangic_yili, bitis_yili, kiralik, mac)
    select r.oyuncu_id, r.sira, r.kulup_tm_id, r.baslangic_yili, r.bitis_yili, r.kiralik, r.mac
    from jsonb_to_recordset(coalesce(p_yollar, '[]'::jsonb)) as r (
        oyuncu_id uuid, sira smallint, kulup_tm_id integer, baslangic_yili smallint, bitis_yili smallint,
        kiralik boolean, mac smallint);
end;
$$;

revoke execute on function public.kariyer_yolu_yaz(uuid[], jsonb, jsonb) from public, anon, authenticated;
grant execute on function public.kariyer_yolu_yaz(uuid[], jsonb, jsonb) to service_role;

commit;
