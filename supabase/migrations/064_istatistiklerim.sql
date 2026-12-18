-- 064: Profilim → İstatistiklerim
-- Supabase SQL Editor'da tek seferde çalıştırılır. Hata olursa hiçbir değişiklik uygulanmaz.
-- 063_gunluk_kiyas.sql'den sonra çalıştırılmalıdır. 061_seri_koruma.sql'deki seri_hesapla'yı kullanır: 061 çalışmadan
-- bu dosya çalışmaz.
-- Tekrar çalıştırılabilir ("create or replace").
-- Eski uygulama sürümünü bozmaz: fonksiyon yeni, eski sürüm çağırmaz. Hiçbir tablo, kolon ya da eski fonksiyon değişmez.
-- Hiçbir tablo uygulamaya açılmaz (madde 16): sadece kullanıcının kendi kayıtları, sayı olarak döner.
--
-- Ürün sahibinin 18 Aralık 2026 kararı (CLAUDE.md madde 22a):
--   - Sadece kullanıcının kendi verisi, sadece durum = 'tamamlandi' kayıtlar (cansız Top 10 da). Gelecek tarihli kayıt
--     sayılmaz (tarih <= bugün, Türkiye saatiyle).
--   - Oyun adı split_part(oyun_tipi, '_', 1); zorluklar birleşik sayılır (seri_ayrintilari ile aynı).
--   - Oyun başına: oynanan gün, ortalama skor (1 ondalık), en iyi skor, toplam puan (puansız oyun 0), şu anki ve en uzun
--     seri (061'deki koruma kuralıyla, seri_hesapla), skor dağılımı, zorluklu oyunlarda zorluk dağılımı.
--     Skor kullanici_oyun_gecmisi.skor'dur (Kesişim ve Bonservis'te her doğru 2).
--   - Genel: toplam bitirilen oyun, toplam puan, ilk oyun tarihi.
--   - Hiç oynanmamış oyun dönüşte yer almaz.
--
-- Fonksiyon (yeni, authenticated'a açık, anon kapalı):
--   istatistiklerim() : { "genel": { "oyun": 214, "puan": 18420, "ilk_gun": "2026-11-20" },
--                         "oyunlar": { "izgara": { "gun": 31, "ortalama": 6.4, "en_iyi": 9, "puan": 4210,
--                                                  "seri": 3, "en_uzun": 11, "koruma_hazir": true, "son_koruma": null,
--                                                  "dagilim": [ { "skor": 9, "sayi": 4 }, ... ],
--                                                  "zorluk": { "kolay": 10, "orta": 15, "zor": 6 } }, ... } }
--     "zorluk" sadece Kesişim, Bonservis ve Izgara'da vardır; hiç oynanmamış zorluk yazılmaz (uygulama 0 sayar).
--     Hiç oyun yoksa: { "genel": { "oyun": 0, "puan": 0, "ilk_gun": null }, "oyunlar": {} }.
--
-- Kontrol (çalıştırdıktan sonra):
--   select has_function_privilege('anon', 'public.istatistiklerim()', 'execute');          -> false
--   select has_function_privilege('authenticated', 'public.istatistiklerim()', 'execute'); -> true
--   Uygulamada Profilim → İstatistiklerim: "oyunlar" altındaki her oyunun "seri" ve "en_uzun" alanı
--   rpc('seri_ayrintilari') dönüşündeki aynı oyunla aynı olmalı.

begin;

create or replace function public.istatistiklerim()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
    with bugun as (
        select public.bugunun_tarihi() as gun
    ),
    kayitlar as (
        select split_part(g.oyun_tipi, '_', 1) as oyun,
               split_part(g.oyun_tipi, '_', 2) as zorluk,
               g.tarih,
               coalesce(g.skor, 0) as skor,
               coalesce(g.puan, 0) as puan
        from public.kullanici_oyun_gecmisi g, bugun b
        where g.kullanici_id = (select auth.uid())
          and g.durum = 'tamamlandi'
          and g.tarih <= b.gun
    ),
    oyunlar as (
        select k.oyun,
               count(distinct k.tarih)::integer as gun,
               round(avg(k.skor)::numeric, 1) as ortalama,
               max(k.skor) as en_iyi,
               sum(k.puan)::bigint as puan,
               array_agg(distinct k.tarih) as gunler
        from kayitlar k
        group by k.oyun
    ),
    dagilimlar as (
        select d.oyun, jsonb_agg(jsonb_build_object('skor', d.skor, 'sayi', d.sayi) order by d.skor) as dagilim
        from (select k.oyun, k.skor, count(*)::integer as sayi from kayitlar k group by k.oyun, k.skor) d
        group by d.oyun
    ),
    zorluklar as (
        select z.oyun, jsonb_object_agg(z.zorluk, z.sayi) as zorluk
        from (
            select k.oyun, k.zorluk, count(*)::integer as sayi
            from kayitlar k
            where k.oyun in ('kesisim', 'bonservis', 'izgara') and k.zorluk in ('kolay', 'orta', 'zor')
            group by k.oyun, k.zorluk
        ) z
        group by z.oyun
    ),
    satirlar as (
        select o.oyun,
               jsonb_build_object(
                   'gun', o.gun,
                   'ortalama', o.ortalama,
                   'en_iyi', o.en_iyi,
                   'puan', o.puan,
                   'seri', s.seri -> 'seri',
                   'en_uzun', s.seri -> 'en_uzun',
                   'koruma_hazir', s.seri -> 'koruma_hazir',
                   'son_koruma', s.seri -> 'son_koruma',
                   'dagilim', coalesce(d.dagilim, '[]'::jsonb)
               ) || case when z.zorluk is null then '{}'::jsonb else jsonb_build_object('zorluk', z.zorluk) end as veri
        from oyunlar o
        cross join bugun b
        cross join lateral (select public.seri_hesapla(o.gunler, b.gun) as seri) s
        left join dagilimlar d on d.oyun = o.oyun
        left join zorluklar z on z.oyun = o.oyun
    )
    select jsonb_build_object(
        'genel', (
            select jsonb_build_object('oyun', count(*), 'puan', coalesce(sum(k.puan), 0), 'ilk_gun', min(k.tarih))
            from kayitlar k
        ),
        'oyunlar', coalesce((select jsonb_object_agg(r.oyun, r.veri) from satirlar r), '{}'::jsonb)
    );
$$;

revoke execute on function public.istatistiklerim() from public, anon;
grant execute on function public.istatistiklerim() to authenticated;

commit;
