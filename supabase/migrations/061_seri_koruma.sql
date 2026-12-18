-- 061: Seri koruma (haftada bir kaçırılan gün seriyi bozmaz)
-- Supabase SQL Editor'da tek seferde çalıştırılır. Hata olursa hiçbir değişiklik uygulanmaz.
-- 060_izgara_yanlis_ceza.sql'den sonra çalıştırılmalıdır (bağımsızdır, ama zincirde 060'tan sonra gelir).
-- Tekrar çalıştırılabilir ("create or replace").
-- Eski uygulama sürümünü bozmaz:
--   - seri_oyunlar() ve seri_getir() aynı imza ve aynı dönüş biçimiyle kalır ({ "izgara": 3, ... } ve integer);
--     sadece sayma kuralı değişti. Eski sürüm de korunan seriyi görür, kalkan simgesini görmez.
--   - seri_ayrintilari() yeni; eski sürüm çağırmaz.
--
-- Ürün sahibinin 18 Aralık 2026 kararı (CLAUDE.md madde 15):
--   - Her oyunun serisi ayrı sayılır. Oynanmamış tek bir gün seriyi bozmaz, eğer o günden önceki ve sonraki 6 gün içinde
--     başka bir korunan gün yoksa (her 7 günlük dilimde en fazla 1 korunan gün, "haftada bir koruma").
--   - Korunan gün seriye eklenmez (Pzt, Sal oynadı, Çar kaçırdı, Per oynadı -> seri 3). Art arda 2 gün kaçırmak seriyi
--     her zaman bozar. Koruma kendiliğinden kullanılır.
--   - Bugün oynanmadıysa seri dünden geriye sayılır; bugün koruma harcamaz.
--   - Aynı kural genel seriye (seri_getir, akşam hatırlatması) de uygulanır.
--   - Sadece durum = 'tamamlandi' kayıtlar sayılır (cansız Top 10 da, 045'teki gibi). Oyun adı split_part(oyun_tipi, '_', 1).
--
-- Fonksiyonlar:
--   seri_hesapla(gunler, bugun) : yeni iç fonksiyon, uygulamaya kapalı (sadece aşağıdaki fonksiyonların içinden).
--                                 { "seri", "koruma_hazir", "son_koruma", "en_uzun" }
--   seri_oyunlar()              : 039_puan_her_dogruya.sql'deki son hâli bu kuralla yeniden yazıldı, dönüş biçimi aynı.
--   seri_getir()                : 035_seri.sql'deki son hâli bu kuralla yeniden yazıldı, dönüş yine integer.
--   seri_ayrintilari()          : yeni; oyun başına seri_hesapla sonucu. authenticated'a açık.
--
-- Kontrol (çalıştırdıktan sonra). 2026-12-14 Pazartesi:
--   select public.seri_hesapla(array['2026-12-14','2026-12-15','2026-12-17']::date[], '2026-12-17');
--     -> "seri": 3, "son_koruma": "2026-12-16" (Pzt, Sal, Per; Çar korundu)
--   select public.seri_hesapla(array['2026-12-14','2026-12-17']::date[], '2026-12-17');
--     -> "seri": 1, "son_koruma": null (Sal ve Çar art arda kaçtı)
--   select public.seri_hesapla(array['2026-12-14','2026-12-15','2026-12-17','2026-12-19']::date[], '2026-12-19');
--     -> "seri": 2, "son_koruma": "2026-12-18" (Cmt +1, Cum korunur, Per +1, Çar'ın Cum'la arası 2 gün: durur)
--   select public.seri_hesapla(array['2026-12-14','2026-12-15']::date[], '2026-12-17');
--     -> "seri": 2, "son_koruma": "2026-12-16", "koruma_hazir": false (bugün henüz oynanmadı, dün korundu)
--   select has_function_privilege('authenticated', 'public.seri_hesapla(date[], date)', 'execute');  -> false
--   select has_function_privilege('anon', 'public.seri_ayrintilari()', 'execute');                   -> false
--   select has_function_privilege('authenticated', 'public.seri_ayrintilari()', 'execute');          -> true

begin;

-- 1) Oynanan günlerden seri. Geriye doğru: başlangıç bugün oynandıysa bugün, değilse dün. Her gün için: oynandıysa seri +1;
--    oynanmadıysa, bir önceki takvim günü oynandıysa ve son korunan günle arasında en az 7 gün varsa bu gün korunur
--    (seri artmaz); değilse durur. en_uzun bütün geçmiş için aynı kuralla ileriye doğru hesaplanır.
create or replace function public.seri_hesapla(p_gunler date[], p_bugun date)
returns jsonb
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare
    v_gunler date[] := coalesce(p_gunler, '{}');
    v_gun date;
    v_seri integer := 0;
    v_son_koruma date;
    v_ilk date;
    v_simdiki integer := 0;
    v_en_uzun integer := 0;
    v_ileri_koruma date;
begin
    v_gun := case when p_bugun = any(v_gunler) then p_bugun else p_bugun - 1 end;
    loop
        if v_gun = any(v_gunler) then
            v_seri := v_seri + 1;
        elsif (v_gun - 1) = any(v_gunler) and (v_son_koruma is null or v_son_koruma - v_gun >= 7) then
            v_son_koruma := v_gun;
        else
            exit;
        end if;
        v_gun := v_gun - 1;
    end loop;

    -- En uzun seri: ilk oynanan günden bugüne ileriye doğru. Kaçırılan gün, önceki ve sonraki gün oynandıysa ve son korunan
    -- günden en az 7 gün sonraysa korunur. Seri bozulunca koruma sayacı da sıfırlanır.
    select min(g) into v_ilk from unnest(v_gunler) as g where g <= p_bugun;
    if v_ilk is not null then
        v_gun := v_ilk;
        while v_gun <= p_bugun loop
            if v_gun = any(v_gunler) then
                v_simdiki := v_simdiki + 1;
                v_en_uzun := greatest(v_en_uzun, v_simdiki);
            elsif (v_gun - 1) = any(v_gunler) and (v_gun + 1) = any(v_gunler)
                  and (v_ileri_koruma is null or v_gun - v_ileri_koruma >= 7) then
                v_ileri_koruma := v_gun;
            else
                v_simdiki := 0;
                v_ileri_koruma := null;
            end if;
            v_gun := v_gun + 1;
        end loop;
    end if;

    return jsonb_build_object(
        'seri', v_seri,
        -- Kullanıcı bugünü kaçırırsa bugün korunabilir mi
        'koruma_hazir', v_son_koruma is null or p_bugun - v_son_koruma >= 7,
        'son_koruma', v_son_koruma,
        'en_uzun', greatest(v_en_uzun, v_seri));
end;
$$;

-- İç fonksiyon: uygulamaya kapalı (Supabase yeni fonksiyonları authenticated'a da verdiği için üçünden de alınır)
revoke execute on function public.seri_hesapla(date[], date) from public, anon, authenticated;

-- 2) Oyun başına seri. Dönüş biçimi 039'daki gibi: { "izgara": 3, ... }, serisi 0 olan oyun yazılmaz.
create or replace function public.seri_oyunlar()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
    with bugun as (
        select public.bugunun_tarihi() as gun
    ),
    oyunlar as (
        select split_part(g.oyun_tipi, '_', 1) as oyun, array_agg(distinct g.tarih) as gunler
        from public.kullanici_oyun_gecmisi g, bugun b
        where g.kullanici_id = (select auth.uid())
          and g.durum = 'tamamlandi'
          and g.tarih <= b.gun
        group by 1
    ),
    seriler as (
        select o.oyun, (public.seri_hesapla(o.gunler, b.gun) ->> 'seri')::integer as seri
        from oyunlar o, bugun b
    )
    select coalesce(jsonb_object_agg(oyun, seri) filter (where seri > 0), '{}'::jsonb) from seriler;
$$;

revoke execute on function public.seri_oyunlar() from public, anon;
grant execute on function public.seri_oyunlar() to authenticated;

-- 3) Genel seri: art arda en az bir oyun bitirilen gün sayısı (035), aynı koruma kuralıyla. Giriş yapılmamışsa 0.
create or replace function public.seri_getir()
returns integer
language sql
stable
security definer
set search_path = ''
as $$
    select coalesce((public.seri_hesapla(array_agg(distinct g.tarih), public.bugunun_tarihi()) ->> 'seri')::integer, 0)
    from public.kullanici_oyun_gecmisi g
    where g.kullanici_id = (select auth.uid())
      and g.durum = 'tamamlandi'
      and g.tarih <= public.bugunun_tarihi();
$$;

revoke execute on function public.seri_getir() from public, anon;
grant execute on function public.seri_getir() to authenticated;

-- 4) Oyun başına seri ayrıntıları: { "izgara": { "seri": 3, "koruma_hazir": true, "son_koruma": "2026-12-16",
--    "en_uzun": 11 }, ... }. Hiç bitirilmemiş oyun yazılmaz (serisi 0 olan bitirilmiş oyun yazılır: en_uzun için).
create or replace function public.seri_ayrintilari()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
    with bugun as (
        select public.bugunun_tarihi() as gun
    ),
    oyunlar as (
        select split_part(g.oyun_tipi, '_', 1) as oyun, array_agg(distinct g.tarih) as gunler
        from public.kullanici_oyun_gecmisi g, bugun b
        where g.kullanici_id = (select auth.uid())
          and g.durum = 'tamamlandi'
          and g.tarih <= b.gun
        group by 1
    )
    select coalesce(jsonb_object_agg(o.oyun, public.seri_hesapla(o.gunler, b.gun)), '{}'::jsonb)
    from oyunlar o, bugun b;
$$;

revoke execute on function public.seri_ayrintilari() from public, anon;
grant execute on function public.seri_ayrintilari() to authenticated;

commit;
