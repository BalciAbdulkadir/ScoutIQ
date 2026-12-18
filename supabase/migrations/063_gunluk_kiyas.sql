-- 063: Başkalarına göre sonuç (bitiş ekranında günlük kıyas)
-- Supabase SQL Editor'da tek seferde çalıştırılır. Hata olursa hiçbir değişiklik uygulanmaz.
-- 062_nadirlik.sql'den sonra çalıştırılmalıdır (062'deki dizini kullanır; 062 çalışmadıysa dizin burada da açılır).
-- Tekrar çalıştırılabilir ("if not exists", "create or replace").
-- Eski uygulama sürümünü bozmaz: fonksiyon yeni, eski sürüm çağırmaz. Hiçbir tablo, kolon ya da eski fonksiyon değişmez.
-- Hiçbir tablo uygulamaya açılmaz (madde 16): başka kullanıcıların verisi sadece sayı olarak döner, kullanıcı kimliği ya
-- da takma ad dönmez.
--
-- Ürün sahibinin 18 Aralık 2026 kararı (CLAUDE.md madde 15):
--   - Bütün oyunlarda, sadece oyun bittikten sonra: çağıranın bu oyun için kaydı 'tamamlandi' değilse hata.
--   - Kıyas skor üzerinden yapılır (puan değil): aynı oyun_id'yi (aynı gün, aynı oyun, aynı zorluk) bitiren diğer
--     oyuncularla. Süre ayrımı yapılmaz.
--   - Top 10'da canlı ve cansız oynayanlar ayrı kıyaslanır (kullanici_oyun_gecmisi.cansiz, 045).
--   - Gizli kullanıcılar (profiller.gizli) sayılmaz. Çağıran "diğer" sayısına girmez.
--   - Diğer bitiren 10 kişiden azsa yeterli = false: senden_dusuk, esit ve dagilim null döner.
--
-- Fonksiyon (yeni, authenticated'a açık, anon kapalı):
--   gunluk_kiyas(p_oyun_id) : { "diger": 1239, "yeterli": true, "senden_dusuk": 892, "esit": 120, "skor": 7,
--                               "dagilim": [ { "skor": 0, "sayi": 12 }, ... ] }
--     skor    : çağıranın skoru (kullanici_oyun_gecmisi.skor; Kesişim ve Bonservis'te her doğru 2).
--     dagilim : çağıran da içindedir (gizli olsa bile), sadece en az 1 kişinin aldığı skorlar, skora göre sıralı.
--
-- Kontrol (çalıştırdıktan sonra):
--   select has_function_privilege('anon', 'public.gunluk_kiyas(uuid)', 'execute');          -> false
--   select has_function_privilege('authenticated', 'public.gunluk_kiyas(uuid)', 'execute'); -> true
--   Uygulamada bitmemiş bir oyunun oyun_id'siyle çağrı: rpc('gunluk_kiyas', { p_oyun_id }) -> hata "Oyun bitmedi"
--   (hint: kiyas_bitmedi).
--   Bugünkü bir oyunu bitiren gizli olmayan oyuncu sayısı ("diger" bunun bir eksiği olmalı; Top 10'da modu ayrı sayın):
--     select count(*) from public.kullanici_oyun_gecmisi g left join public.profiller p on p.kullanici_id = g.kullanici_id
--     where g.oyun_id = '<oyun_id>' and g.durum = 'tamamlandi' and not coalesce(p.gizli, false);

begin;

create index if not exists kullanici_oyun_gecmisi_oyun_durum_idx
    on public.kullanici_oyun_gecmisi (oyun_id, durum);

create or replace function public.gunluk_kiyas(p_oyun_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
    v_kullanici uuid := auth.uid();
    v_skor integer;
    v_cansiz boolean;
    v_diger integer;
    v_dusuk integer;
    v_esit integer;
    v_dagilim jsonb;
    v_yeterli boolean;
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    select coalesce(g.skor, 0), coalesce(g.cansiz, false) into v_skor, v_cansiz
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
          and coalesce(g.cansiz, false) = v_cansiz
          and not coalesce(p.gizli, false)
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

    v_yeterli := v_diger >= 10;

    return jsonb_build_object(
        'diger', v_diger,
        'yeterli', v_yeterli,
        'senden_dusuk', case when v_yeterli then v_dusuk end,
        'esit', case when v_yeterli then v_esit end,
        'skor', v_skor,
        'dagilim', case when v_yeterli then v_dagilim end
    );
end;
$$;

revoke execute on function public.gunluk_kiyas(uuid) from public, anon;
grant execute on function public.gunluk_kiyas(uuid) to authenticated;

commit;
