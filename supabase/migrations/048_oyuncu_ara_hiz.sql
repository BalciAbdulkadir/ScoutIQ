-- 048: Oyuncu arama hızlandırma (öneri listesi geç geliyordu)
-- Supabase SQL Editor'da tek seferde çalıştırılır. Hata olursa hiçbir değişiklik uygulanmaz.
-- 047_bingo_olu_oyuncu_gelmez.sql'den sonra çalıştırılmalıdır. Tekrar çalıştırılabilir.
-- Eski uygulama sürümünü bozmaz: oyuncu_ara'nın adı, parametresi ve dönüşü değişmedi.
--
-- Sorun (test geri bildirimi): isim yazarken öneri listesi geç geliyordu. oyuncu_ara (030) her aramada bütün
-- oyuncular tablosunu tarıyor, her satırda isim_sadelestir'i (unaccent + regexp) baştan çalıştırıyordu; eşleşen her
-- isim için sıralamada bir kez daha unaccent çalışıyordu. Index kullanılamıyordu.
--
-- Düzeltme:
--   oyuncular.isim_sade       : isim_sadelestir(isim), tabloda saklanır (generated). İsim değişince kendiliğinden güncellenir.
--   oyuncular.isim_kelimeler  : isim_kelimeleri(isim), sıralamadaki "kelime yazılanla başlıyor mu" kontrolü için.
--   oyuncular_isim_sade_trgm_idx : isim_sade üzerinde trigram index; 3 ve daha uzun aramalarda tablo taranmaz.
--   oyuncu_ara : 030'daki sorgu, hesaplanmış kolonlarla. Arama, sıralama ve öneri sayısı değişmedi.
--                040'taki security definer korunur (create or replace bunu sıfırlar, burada tekrar yazılır).
-- İki yeni kolon uygulamaya açık değildir (madde 16): sadece oyuncu_ara (security definer) okur.
-- data_miner'ın insert/upsert'leri bu kolonları göndermez; değerleri veritabanı hesaplar.
--
-- Kontrol (çalıştırdıktan sonra):
--   select count(*) from public.oyuncular where isim_sade is distinct from public.isim_sadelestir(isim);   -> 0
--   select indexname from pg_indexes where indexname = 'oyuncular_isim_sade_trgm_idx';                    -> 1 satır
--   select prosecdef from pg_proc where proname = 'oyuncu_ara';                                           -> true
--   explain analyze select * from public.oyuncu_ara('messi');   -> öncekinden belirgin kısa sürmeli

begin;

create extension if not exists pg_trgm with schema extensions;

-- 1) Sıralamada kullanılan kelimeli hâl: "N'Golo Kanté" -> " n golo kante" (başta boşluk: ilk kelime de '% ' ile eşleşir)
create or replace function public.isim_kelimeleri(p_isim text)
returns text
language sql
immutable
set search_path = ''
as $$
    select ' ' || trim(regexp_replace(
        lower(extensions.unaccent('extensions.unaccent'::regdictionary, coalesce(p_isim, ''))),
        '[^a-z0-9]+', ' ', 'g'));
$$;

revoke execute on function public.isim_kelimeleri(text) from public, anon, authenticated;

-- 2) Hesaplanmış kolonlar (tablo bir kez yeniden yazılır)
alter table public.oyuncular
    add column if not exists isim_sade text generated always as (public.isim_sadelestir(isim)) stored;
alter table public.oyuncular
    add column if not exists isim_kelimeler text generated always as (public.isim_kelimeleri(isim)) stored;

-- Yeni kolonlar kimseye açık değildir
revoke select (isim_sade, isim_kelimeler) on public.oyuncular from public, anon, authenticated;

create index if not exists oyuncular_isim_sade_trgm_idx
    on public.oyuncular using gin (isim_sade extensions.gin_trgm_ops);

-- 3) Öneri listesi: 030 ile aynı sonuç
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

revoke execute on function public.oyuncu_ara(text) from public, anon;
grant execute on function public.oyuncu_ara(text) to authenticated;

commit;
