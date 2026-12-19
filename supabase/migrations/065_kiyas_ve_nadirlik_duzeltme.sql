-- 065: Günlük kıyas sadece puanlı oyunlarda, Izgara nadirliğinde kutu başına 5 kişi sınırı
-- Supabase SQL Editor'da tek seferde çalıştırılır. Hata olursa hiçbir değişiklik uygulanmaz.
-- 062_nadirlik.sql ve 063_gunluk_kiyas.sql'den sonra çalıştırılmalıdır (zincirde 064_istatistiklerim.sql'den sonra gelir).
-- Tekrar çalıştırılabilir ("create or replace").
-- Eski uygulama sürümünü bozmaz (yayın sırası gerekmez, en düşük sürüm değişmez):
--   - İki fonksiyonun adı, parametresi, izinleri ve eski dönüş alanları aynı; sadece yeni alanlar eklendi.
--   - Eski sürüm boş gelen kutu yüzdesinde hap göstermez, "en çok yazılanlar" yerine "Bu kutuyu bugün henüz kimse
--     doldurmadı." yazar; süresiz oyunda "Kıyas için biraz daha oyuncu bekleniyor." yazar. Çökmez (uygulama testiyle
--     denendi).
--
-- Ürün sahibinin 19 Aralık 2026 kararı (CLAUDE.md madde 7 Mod 3 ve madde 15):
--   1) Kıyas sadece puanlı oyunlar arasında yapılır.
--      Neden: süresiz oynayan cevabı araştırabiliyor; aynı havuzda süreli oyuncuyu haksız yere kötü gösteriyordu.
--      - Kesişim, Bonservis, Bingo: kullanici_oyun_gecmisi.sure_saniye dolu. Süreler kendi aralarında ayrılmaz.
--      - Izgara: süre kullanici_oyun_gecmisi'nde DEĞİL, izgara_sureleri'ndedir (013). sure_saniye'ye bakılırsa bütün
--        Izgara oyunları süresiz sayılır ve kıyas hiç görünmez.
--      - Top 10: süresi yoktur, puanlı modu canlı oyundur (cansiz = false, 045).
--      - "diger" sayısı, 10 kişi sınırı ve dağılım sadece puanlı oyunlardan. Çağıranın oyunu puanlı değilse kıyas yok.
--   2) Izgara'da kutuyu dolduran 5 kişiden azsa o kutunun yüzdesi ve "en çok yazılanlar"ı dönmez.
--      Neden: 10 kişi sınırı oyunu bitirenleri sayar, yüzdenin paydası ise kutuyu dolduranlardır. 2 kişinin aynı
--      oyuncuyla doldurduğu zor kutu "%100, en çok yazılan" görünüyordu.
--      Nadirlik toplamında payda en az 5 sayılır: aynı oyuncuyu yazanlar / max(dolduran, 5) × 100. Boş kutu yine 100,
--      aralık yine 0–900. 5 ve üstünde sonuç 062 ile aynıdır.
--   Kusursuz bitiş cümlesi uygulamadadır, sunucuda karşılığı yoktur.
--
-- Fonksiyonlar (gövdeler 063 ve 062'deki son hâlleri):
--   gunluk_kiyas(p_oyun_id)    : yeni alan "sebep": null (kıyas var) | 'suresiz' | 'cansiz' (çağıranın oyunu puanlı değil)
--                                | 'az_kisi' (diğer puanlı bitiren 10 kişiden az). sebep doluysa yeterli = false;
--                                senden_dusuk, esit ve dagilim null. "diger" her zaman puanlı bitirenlerin sayısıdır.
--   izgara_nadirlik(p_oyun_id) : her kutuya yeni alan "yeterli": kutuyu dolduran (gizli olmayanlar ve çağıran) en az 5 mi.
--                                false ise benim.yuzde null, en_cok boş. En üstteki "yeterli" (bitiren en az 10) aynıdır.
--
-- Kontrol (çalıştırdıktan sonra):
--   select has_function_privilege('anon', 'public.gunluk_kiyas(uuid)', 'execute');             -> false
--   select has_function_privilege('anon', 'public.izgara_nadirlik(uuid)', 'execute');          -> false
--   select has_function_privilege('authenticated', 'public.gunluk_kiyas(uuid)', 'execute');    -> true
--   select has_function_privilege('authenticated', 'public.izgara_nadirlik(uuid)', 'execute'); -> true
--   Bugünkü süreli Izgara bitirenler ("diger", çağıran süreliyse ve gizli değilse bunun bir eksiği olmalı):
--     select count(*) from public.kullanici_oyun_gecmisi g
--     join public.izgara_sureleri s on s.kullanici_id = g.kullanici_id and s.oyun_id = g.oyun_id
--     left join public.profiller p on p.kullanici_id = g.kullanici_id
--     where g.oyun_id = '<oyun_id>' and g.durum = 'tamamlandi' and not coalesce(p.gizli, false);

begin;

-- 1) Günlük kıyas: sadece puanlı oyunlar
create or replace function public.gunluk_kiyas(p_oyun_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
    v_kullanici uuid := auth.uid();
    v_oyun text;
    v_skor integer;
    v_puanli boolean;
    v_diger integer;
    v_dusuk integer;
    v_esit integer;
    v_dagilim jsonb;
    v_sebep text;
    v_yeterli boolean;
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    -- Çağıranın oyunu puanlı mı (aşağıdaki digerleri ile aynı şart)
    select split_part(g.oyun_tipi, '_', 1), coalesce(g.skor, 0),
           case split_part(g.oyun_tipi, '_', 1)
               when 'top10' then not coalesce(g.cansiz, false)
               when 'izgara' then exists (select 1 from public.izgara_sureleri s
                                          where s.kullanici_id = g.kullanici_id and s.oyun_id = g.oyun_id)
               else g.sure_saniye is not null
           end
    into v_oyun, v_skor, v_puanli
    from public.kullanici_oyun_gecmisi g
    where g.kullanici_id = v_kullanici and g.oyun_id = p_oyun_id and g.durum = 'tamamlandi';
    if not found then
        raise exception 'Oyun bitmedi' using hint = 'kiyas_bitmedi';
    end if;

    with digerleri as (
        select coalesce(g.skor, 0) as skor
        from public.kullanici_oyun_gecmisi g
        left join public.profiller p on p.kullanici_id = g.kullanici_id
        where g.oyun_id = p_oyun_id and g.durum = 'tamamlandi'
          and g.kullanici_id <> v_kullanici
          and not coalesce(p.gizli, false)
          -- Sadece puanlı oyunlar: Izgara'nın süresi ayrı tablodadır (013)
          and case v_oyun
                  when 'top10' then not coalesce(g.cansiz, false)
                  when 'izgara' then exists (select 1 from public.izgara_sureleri s
                                             where s.kullanici_id = g.kullanici_id and s.oyun_id = g.oyun_id)
                  else g.sure_saniye is not null
              end
    ),
    sayilar as (
        select count(*)::integer as diger,
               (count(*) filter (where d.skor < v_skor))::integer as dusuk,
               (count(*) filter (where d.skor = v_skor))::integer as esit
        from digerleri d
    ),
    dagilim as (
        select x.skor, count(*)::integer as sayi
        from (select d.skor from digerleri d union all select v_skor) x
        group by x.skor
    )
    select s.diger, s.dusuk, s.esit,
           (select jsonb_agg(jsonb_build_object('skor', g.skor, 'sayi', g.sayi) order by g.skor) from dagilim g)
    into v_diger, v_dusuk, v_esit, v_dagilim
    from sayilar s;

    v_sebep := case
        when not v_puanli then case when v_oyun = 'top10' then 'cansiz' else 'suresiz' end
        when v_diger < 10 then 'az_kisi'
    end;
    v_yeterli := v_sebep is null;

    return jsonb_build_object(
        'diger', v_diger,
        'yeterli', v_yeterli,
        'sebep', v_sebep,
        'senden_dusuk', case when v_yeterli then v_dusuk end,
        'esit', case when v_yeterli then v_esit end,
        'skor', v_skor,
        'dagilim', case when v_yeterli then v_dagilim end
    );
end;
$$;

revoke execute on function public.gunluk_kiyas(uuid) from public, anon;
grant execute on function public.gunluk_kiyas(uuid) to authenticated;

-- 2) Izgara nadirliği: kutu başına 5 kişi sınırı
create or replace function public.izgara_nadirlik(p_oyun_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
    c_kutu_siniri constant integer := 5;   -- Kutuyu dolduran bundan azsa yüzde dönmez; nadirlikte paydanın en küçüğü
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
               coalesce(d.sayi, 0) >= c_kutu_siniri as kutu_yeterli,
               b.oyuncu_id as benim_oyuncu,
               -- Az doldurulan kutuda payda 5: 1/1 %100 değil %20 sayılır. 5 ve üstünde kutunun gerçek yüzdesi.
               case when b.oyuncu_id is not null
                    then 100.0 * os.sayi / greatest(d.sayi, c_kutu_siniri) end as benim_oran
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
                'yeterli', k.kutu_yeterli,
                'benim', case when k.benim_oyuncu is null then null else jsonb_build_object(
                    'oyuncu_isim', (select o.isim from public.oyuncular o where o.id = k.benim_oyuncu),
                    'yuzde', case when v_yeterli and k.kutu_yeterli then
                        case when k.benim_oran < 1 then 0 else round(k.benim_oran)::integer end end
                ) end,
                'en_cok', case when not v_yeterli or not k.kutu_yeterli then '[]'::jsonb else coalesce((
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

commit;
