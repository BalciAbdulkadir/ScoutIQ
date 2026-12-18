-- 062: Nadirlik (Izgara) ve kutu oranları (Bingo)
-- Supabase SQL Editor'da tek seferde çalıştırılır. Hata olursa hiçbir değişiklik uygulanmaz.
-- 061_seri_koruma.sql'den sonra çalıştırılmalıdır (bağımsızdır, ama zincirde 061'den sonra gelir).
-- Tekrar çalıştırılabilir ("if not exists", "create or replace").
-- Eski uygulama sürümünü bozmaz: iki fonksiyon da yeni, eski sürüm çağırmaz. Hiçbir tablo, kolon ya da eski fonksiyon
-- değişmez. Hiçbir tablo uygulamaya açılmaz (madde 16): başka kullanıcıların verisi sadece sayı ve yüzde olarak döner,
-- kullanıcı kimliği ya da takma ad dönmez.
--
-- Ürün sahibinin 18 Aralık 2026 kararı (CLAUDE.md madde 7 Mod 3 ve Mod 4, madde 19):
--   - Sadece oyun bittikten sonra gösterilir: çağıranın bu oyun için kaydı 'tamamlandi' değilse hata.
--   - Sayılar aynı günlük oyunu (aynı oyun_id: aynı gün, aynı zorluk) bitirmiş oyunculardan hesaplanır, canlıdır.
--     Liderlikte gizlenen kullanıcılar (profiller.gizli) sayılmaz; çağıran her zaman sayılır.
--   - Bitiren 10 kişiden azsa yeterli = false: yüzdeler, nadirlik ve en çok yazılanlar dönmez (küçük grupta kimin ne
--     yazdığı belli olmasın). Puanı etkilemez.
--   - Izgara kutu yüzdesi = o kutuya bu oyuncuyu koyan / o kutuyu dolduran × 100. Yuvarlanır; %1'in altı 0 döner
--     (uygulama "<%1" yazar). Oyuncu oyuncu_id ile sayılır.
--   - Nadirlik = 9 kutunun (yuvarlanmamış) yüzdelerinin toplamı, boş kutu 100; yuvarlanır. 0–900, düşük iyidir.
--   - Yasaklı oyuncular (058) "en çok yazılanlar"a girmez.
--   - Bingo kutu oranı = o kutuyu dolduran bitmiş oyun / bitmiş oyun × 100. Bingo'da nadirlik yok.
--
-- Fonksiyonlar (ikisi de yeni, authenticated'a açık, anon kapalı):
--   izgara_nadirlik(p_oyun_id)     : { "bitiren", "yeterli", "nadirlik",
--                                      "hucreler": [ { "hucre", "dolduran", "benim": { "oyuncu_isim", "yuzde" } | null,
--                                                      "en_cok": [ { "oyuncu_isim", "foto_url", "yuzde" } ] (en fazla 3) } ] }
--                                      9 kutu her zaman döner. yeterli = false iken nadirlik ve yüzdeler null, en_cok boş.
--   bingo_kutu_oranlari(p_oyun_id) : { "bitiren", "yeterli", "kutular": [ { "hucre", "yuzde" } ] }
--                                      Kartın bütün kutuları döner (hucre bingo_hamleleri.hucre ile aynı).
--                                      yeterli = false iken yüzdeler null.
--
-- Dizinler: izgara_tahminleri (oyun_id, hucre), bingo_hamleleri (oyun_id, hucre), kullanici_oyun_gecmisi (oyun_id, durum).
--
-- Kontrol (çalıştırdıktan sonra):
--   select has_function_privilege('anon', 'public.izgara_nadirlik(uuid)', 'execute');              -> false
--   select has_function_privilege('anon', 'public.bingo_kutu_oranlari(uuid)', 'execute');          -> false
--   select has_function_privilege('authenticated', 'public.izgara_nadirlik(uuid)', 'execute');     -> true
--   select has_function_privilege('authenticated', 'public.bingo_kutu_oranlari(uuid)', 'execute'); -> true
--   Uygulamada bitmemiş (ya da hiç açılmamış) bir Izgara'nın oyun_id'siyle çağrı:
--     rpc('izgara_nadirlik', { p_oyun_id }) -> hata "Oyun bitmedi" (hint: nadirlik_bitmedi). Bingo'da da aynı hata.
--   Bugünkü bir Izgara'yı bitiren sayısı (fonksiyonun "bitiren" alanıyla aynı olmalı):
--     select count(*) from public.kullanici_oyun_gecmisi g left join public.profiller p on p.kullanici_id = g.kullanici_id
--     where g.oyun_id = '<oyun_id>' and g.durum = 'tamamlandi' and not coalesce(p.gizli, false);

begin;

create index if not exists izgara_tahminleri_oyun_hucre_idx
    on public.izgara_tahminleri (oyun_id, hucre) where hucre is not null;
create index if not exists bingo_hamleleri_oyun_hucre_idx
    on public.bingo_hamleleri (oyun_id, hucre) where dogru;
create index if not exists kullanici_oyun_gecmisi_oyun_durum_idx
    on public.kullanici_oyun_gecmisi (oyun_id, durum);

-- 1) Izgara nadirliği
create or replace function public.izgara_nadirlik(p_oyun_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
    v_kullanici uuid := auth.uid();
    v_bitiren integer;
    v_yeterli boolean;
    v_nadirlik numeric;
    v_hucreler jsonb;
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    if not exists (
        select 1 from public.kullanici_oyun_gecmisi g
        where g.kullanici_id = v_kullanici and g.oyun_id = p_oyun_id and g.durum = 'tamamlandi'
          and g.oyun_tipi like 'izgara\_%'
    ) then
        raise exception 'Oyun bitmedi' using hint = 'nadirlik_bitmedi';
    end if;

    -- Bitirenler: gizli olmayanlar ve çağıran (aşağıdaki sorgudaki bitirenler ile aynı şart)
    select count(*) into v_bitiren
    from public.kullanici_oyun_gecmisi g
    left join public.profiller p on p.kullanici_id = g.kullanici_id
    where g.oyun_id = p_oyun_id and g.durum = 'tamamlandi'
      and (not coalesce(p.gizli, false) or g.kullanici_id = v_kullanici);
    v_yeterli := v_bitiren >= 10;

    with bitirenler as (
        select g.kullanici_id
        from public.kullanici_oyun_gecmisi g
        left join public.profiller p on p.kullanici_id = g.kullanici_id
        where g.oyun_id = p_oyun_id and g.durum = 'tamamlandi'
          and (not coalesce(p.gizli, false) or g.kullanici_id = v_kullanici)
    ),
    secimler as (
        select t.hucre, t.oyuncu_id, t.kullanici_id
        from public.izgara_tahminleri t
        join bitirenler b on b.kullanici_id = t.kullanici_id
        where t.oyun_id = p_oyun_id and t.hucre is not null
    ),
    dolduran as (
        select s.hucre, count(*) as sayi from secimler s group by s.hucre
    ),
    oyuncu_sayilari as (
        select s.hucre, s.oyuncu_id, count(*) as sayi from secimler s group by s.hucre, s.oyuncu_id
    ),
    benim as (
        select s.hucre, s.oyuncu_id from secimler s where s.kullanici_id = v_kullanici
    ),
    kutular as (
        select h.hucre,
               coalesce(d.sayi, 0) as dolduran,
               b.oyuncu_id as benim_oyuncu,
               case when b.oyuncu_id is not null then 100.0 * os.sayi / d.sayi end as benim_oran
        from generate_series(0, 8) as h(hucre)
        left join dolduran d on d.hucre = h.hucre
        left join benim b on b.hucre = h.hucre
        left join oyuncu_sayilari os on os.hucre = h.hucre and os.oyuncu_id = b.oyuncu_id
    )
    select
        sum(coalesce(k.benim_oran, 100)),
        jsonb_agg(
            jsonb_build_object(
                'hucre', k.hucre,
                'dolduran', k.dolduran,
                'benim', case when k.benim_oyuncu is null then null else jsonb_build_object(
                    'oyuncu_isim', (select o.isim from public.oyuncular o where o.id = k.benim_oyuncu),
                    'yuzde', case when v_yeterli then
                        case when k.benim_oran < 1 then 0 else round(k.benim_oran)::integer end end
                ) end,
                'en_cok', case when not v_yeterli then '[]'::jsonb else coalesce((
                    select jsonb_agg(jsonb_build_object(
                               'oyuncu_isim', e.isim,
                               'foto_url', e.foto_url,
                               'yuzde', case when e.oran < 1 then 0 else round(e.oran)::integer end
                           ) order by e.sayi desc, e.isim)
                    from (
                        select o.isim, o.foto_url, os.sayi, 100.0 * os.sayi / k.dolduran as oran
                        from oyuncu_sayilari os
                        join public.oyuncular o on o.id = os.oyuncu_id
                        where os.hucre = k.hucre
                          and not exists (select 1 from public.yasakli_oyuncular y where y.oyuncu_id = os.oyuncu_id)
                        order by os.sayi desc, o.isim
                        limit 3
                    ) e
                ), '[]'::jsonb) end
            )
            order by k.hucre
        )
    into v_nadirlik, v_hucreler
    from kutular k;

    return jsonb_build_object(
        'bitiren', v_bitiren,
        'yeterli', v_yeterli,
        'nadirlik', case when v_yeterli then round(v_nadirlik)::integer end,
        'hucreler', v_hucreler
    );
end;
$$;

revoke execute on function public.izgara_nadirlik(uuid) from public, anon;
grant execute on function public.izgara_nadirlik(uuid) to authenticated;

-- 2) Bingo kutu oranları
create or replace function public.bingo_kutu_oranlari(p_oyun_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
    v_kullanici uuid := auth.uid();
    v_kutu integer;
    v_bitiren integer;
    v_yeterli boolean;
    v_kutular jsonb;
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    if not exists (
        select 1 from public.kullanici_oyun_gecmisi g
        where g.kullanici_id = v_kullanici and g.oyun_id = p_oyun_id and g.durum = 'tamamlandi'
          and (g.oyun_tipi = 'bingo' or g.oyun_tipi like 'bingo\_%')
    ) then
        raise exception 'Oyun bitmedi' using hint = 'nadirlik_bitmedi';
    end if;

    select coalesce(jsonb_array_length(o.soru_verisi -> 'hucreler'), 0) into v_kutu
    from public.gunluk_oyunlar o where o.id = p_oyun_id;

    with bitirenler as (
        select g.kullanici_id
        from public.kullanici_oyun_gecmisi g
        left join public.profiller p on p.kullanici_id = g.kullanici_id
        where g.oyun_id = p_oyun_id and g.durum = 'tamamlandi'
          and (not coalesce(p.gizli, false) or g.kullanici_id = v_kullanici)
    ),
    dolduran as (
        select h.hucre, count(distinct h.kullanici_id) as sayi
        from public.bingo_hamleleri h
        join bitirenler b on b.kullanici_id = h.kullanici_id
        where h.oyun_id = p_oyun_id and h.dogru and h.hucre is not null
        group by h.hucre
    ),
    toplam as (
        select count(*)::integer as sayi from bitirenler
    )
    select t.sayi,
           coalesce((
               select jsonb_agg(jsonb_build_object(
                          'hucre', k.hucre,
                          'yuzde', case when t.sayi >= 10 then round(100.0 * coalesce(d.sayi, 0) / t.sayi)::integer end
                      ) order by k.hucre)
               from generate_series(0, v_kutu - 1) as k(hucre)
               left join dolduran d on d.hucre = k.hucre
           ), '[]'::jsonb)
    into v_bitiren, v_kutular
    from toplam t;

    v_yeterli := v_bitiren >= 10;

    return jsonb_build_object('bitiren', v_bitiren, 'yeterli', v_yeterli, 'kutular', v_kutular);
end;
$$;

revoke execute on function public.bingo_kutu_oranlari(uuid) from public, anon;
grant execute on function public.bingo_kutu_oranlari(uuid) to authenticated;

commit;
