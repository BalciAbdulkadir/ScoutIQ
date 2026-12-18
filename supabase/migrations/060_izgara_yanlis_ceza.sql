-- 060: Izgara'da süreli oyunda her yanlış tahmin süreden 2 saniye düşer
-- Supabase SQL Editor'da tek seferde çalıştırılır. Hata olursa hiçbir değişiklik uygulanmaz.
-- 059_en_dusuk_surum_9.sql'den sonra çalıştırılmalıdır. Tekrar çalıştırılabilir ("create or replace").
-- Eski uygulama sürümünü bozmaz:
--   - Fonksiyonun imzası, izinleri ve eski dönüş alanları aynı; dönüşe sadece 'kalan' eklendi.
--   - Eski sürüm yanlış tahminde sayacından 2 saniye düşmez; süreyi sunucu tuttuğu için süre dolunca tahmin yine kabul
--     edilmez ve oyun sunucunun saatiyle biter. Ekrandaki sayaç sadece birkaç saniye geç kalır.
--
-- Ürün sahibinin 18 Aralık 2026 kararı (CLAUDE.md madde 7, Mod 3):
--   Süreli Izgara'da her yanlış tahmin süreden 2 saniye düşer (Bingo'daki gibi, 043). Süresiz Izgara'da ceza yoktur.
--   Ceza sayılmaz: aynı oyuncuyu tekrar yazmak ('tekrar'), kutu seçimi beklenirken ('secim'), "Kutu uygun değil" hatası,
--   süre dolduktan sonra gelen tahmin. Ceza süreyi bitirirse oyun o anki skorla biter. Tahmin sınırı yine yoktur.
--   Uygulama: izgara_sureleri.baslangic 2 saniye geri alınır. sure_saniye (ve süre çarpanı) değişmez; sürenin dolduğu an,
--   kalan süre (oyun_ac), suresi_dolan_oyunlari_kapat ve hız bonusu (puan_hesapla) bu kolondan okuduğu için cezayı
--   kendiliğinden içerir; o fonksiyonlar değişmedi.
--   Dönüşlerin hepsine 'kalan' eklendi: süreli tahtada kalan tam saniye (en az 0), süresiz tahtada null (043'teki gibi).
--
-- Değişen fonksiyon (son hâli):
--   izgara_tahmin : 058_yasakli_icerik.sql'deki gövde; sadece 'kalan' hesabı, yanlış tahmin dalındaki ceza ve
--                   dönüşlerdeki 'kalan' / 'sure_doldu' eklendi.
--
-- Kontrol (çalıştırdıktan sonra):
--   select prosrc like '%2 seconds%' from pg_proc where proname = 'izgara_tahmin';   -> true
--   select has_function_privilege('anon', 'public.izgara_tahmin(uuid, uuid, integer, boolean)', 'execute');  -> false
--   select has_function_privilege('authenticated', 'public.izgara_tahmin(uuid, uuid, integer, boolean)', 'execute');  -> true

begin;

create or replace function public.izgara_tahmin(
    p_oyun_id uuid,
    p_oyuncu_id uuid,
    p_hucre integer default null,
    p_kutu_sor boolean default false)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_kullanici uuid := (select auth.uid());
    v_isim text;
    v_foto text;
    v_tahta jsonb;
    v_tahmin_sayisi integer;
    v_hucre integer;
    v_hucreler integer[];
    v_skor integer;
    v_bitti boolean;
    v_bitis timestamptz;
    v_son timestamptz;   -- 060: sürenin dolduğu an (toleranssız); süresiz tahtada null
    v_kalan integer;     -- 060: dönüşteki kalan saniye; süresiz tahtada null
    v_ceza_bitirdi boolean := false;
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    select isim, foto_url into v_isim, v_foto from public.oyuncular where id = p_oyuncu_id;
    if v_isim is null then
        raise exception 'Oyuncu bulunamadı';
    end if;

    select soru_verisi into v_tahta
    from public.gunluk_oyunlar
    where id = p_oyun_id
      and oyun_tipi like 'izgara\_%'
      and tarih <= public.bugunun_tarihi();
    if v_tahta is null then
        raise exception 'Oyun bulunamadı';
    end if;

    -- Kayıt kilitlenir: aynı anda gelen iki tahmin sırayla işlenir
    perform 1
    from public.kullanici_oyun_gecmisi
    where kullanici_id = v_kullanici
      and oyun_id = p_oyun_id
      and durum = 'basladi'
    for update;
    if not found then
        raise exception 'Oyun açık değil';
    end if;

    select count(*), count(hucre) into v_tahmin_sayisi, v_skor
    from public.izgara_tahminleri
    where kullanici_id = v_kullanici and oyun_id = p_oyun_id;

    -- Süre dolduysa (3 saniye toleransla) tahmin kabul edilmez, oyun o anki skorla biter
    select s.baslangic + make_interval(secs => s.sure_saniye + 3), s.baslangic + make_interval(secs => s.sure_saniye)
    into v_bitis, v_son
    from public.izgara_sureleri s
    where s.kullanici_id = v_kullanici and s.oyun_id = p_oyun_id;
    if v_son is not null then
        v_kalan := greatest(0, ceil(extract(epoch from (v_son - now())))::integer);
    end if;

    if v_bitis is not null and now() > v_bitis then
        update public.kullanici_oyun_gecmisi
        set skor = v_skor, durum = 'tamamlandi'
        where kullanici_id = v_kullanici
          and oyun_id = p_oyun_id
          and durum = 'basladi';

        return jsonb_build_object(
            'dogru', false, 'secim', false, 'hucre', null, 'tekrar', false, 'oyuncu_isim', v_isim, 'foto_url', v_foto,
            'skor', v_skor, 'bitti', true, 'sure_doldu', true, 'kalan', 0);
    end if;

    -- Aynı oyuncu ikinci kez yazılırsa tahmin sayılmaz
    if exists (
        select 1 from public.izgara_tahminleri
        where kullanici_id = v_kullanici and oyun_id = p_oyun_id and oyuncu_isim = v_isim
    ) then
        return jsonb_build_object(
            'dogru', false, 'secim', false, 'hucre', null, 'tekrar', true, 'oyuncu_isim', v_isim, 'foto_url', v_foto,
            'skor', v_skor, 'bitti', false, 'sure_doldu', false, 'kalan', v_kalan);
    end if;

    -- Oyuncunun uyduğu boş hücrelerin hepsi, en az cevabı olandan başlayarak
    select coalesce(array_agg(h order by (v_tahta -> 'cevap_sayilari' ->> h)::integer, h), '{}')
    into v_hucreler
    from generate_series(0, 8) as h
    where not exists (
              select 1 from public.izgara_tahminleri t
              where t.kullanici_id = v_kullanici and t.oyun_id = p_oyun_id and t.hucre = h
          )
      and not exists (select 1 from public.yasakli_oyuncular y where y.oyuncu_id = p_oyuncu_id)  -- 058
      and exists (
              select 1
              from public.izgara_baslik_oyunculari(v_tahta -> 'satirlar' -> (h / 3)) s(oyuncu_id)
              join public.izgara_baslik_oyunculari(v_tahta -> 'sutunlar' -> (h % 3)) u(oyuncu_id) using (oyuncu_id)
              join public.oyuncular o on o.id = s.oyuncu_id
              where o.isim = v_isim
                and not exists (select 1 from public.yasakli_oyuncular y where y.oyuncu_id = o.id)
          );

    if p_hucre is not null then
        -- Kullanıcının seçtiği kutu: oyuncunun uyduğu boş kutulardan biri olmalı
        if not (p_hucre = any(v_hucreler)) then
            raise exception 'Kutu uygun değil' using hint = 'izgara_kutu';
        end if;
        v_hucre := p_hucre;
    elsif p_kutu_sor and cardinality(v_hucreler) > 1 then
        -- Birden fazla boş kutuya uyuyor: kayıt yapılmaz, tahmin sayılmaz, kullanıcı kutuyu seçer
        return jsonb_build_object(
            'dogru', false, 'secim', true, 'hucreler', to_jsonb(v_hucreler), 'hucre', null, 'tekrar', false,
            'oyuncu_isim', v_isim, 'foto_url', v_foto, 'skor', v_skor, 'bitti', false, 'sure_doldu', false, 'kalan', v_kalan);
    else
        -- Eski davranış (eski uygulama sürümü ve tek kutuya uyan oyuncu): en az cevabı olan kutu, yoksa yanlış
        v_hucre := v_hucreler[1];
    end if;

    insert into public.izgara_tahminleri (kullanici_id, oyun_id, sira, oyuncu_id, oyuncu_isim, hucre)
    values (v_kullanici, p_oyun_id, v_tahmin_sayisi + 1, p_oyuncu_id, v_isim, v_hucre);

    v_skor := v_skor + (v_hucre is not null)::integer;
    v_bitti := v_skor = 9;

    -- 060: süreli tahtada yanlış tahmin süreden 2 saniye düşer. Başlangıç geri alınır; sürenin dolduğu an, oyun_ac'taki
    -- kalan süre, suresi_dolan_oyunlari_kapat ve puan_hesapla'daki hız bonusu bu kolondan okur, ceza hepsine yansır.
    -- Önce süre güncellenir, sonra kayıt: kayıt tamamlandi olunca puan tetikleyicisi (038) yeni başlangıcı okur.
    if v_hucre is null and v_son is not null then
        update public.izgara_sureleri
        set baslangic = baslangic - interval '2 seconds'
        where kullanici_id = v_kullanici and oyun_id = p_oyun_id
        returning baslangic + make_interval(secs => sure_saniye) into v_son;
        v_kalan := greatest(0, ceil(extract(epoch from (v_son - now())))::integer);
        -- Ceza süreyi bitirdiyse (toleranssız) oyun o anki skorla biter
        if now() >= v_son then
            v_ceza_bitirdi := true;
            v_bitti := true;
            v_kalan := 0;
        end if;
    end if;

    update public.kullanici_oyun_gecmisi
    set skor = v_skor,
        durum = case when v_bitti then 'tamamlandi' else durum end
    where kullanici_id = v_kullanici
      and oyun_id = p_oyun_id
      and durum = 'basladi';

    return jsonb_build_object(
        'dogru', v_hucre is not null, 'secim', false, 'hucre', v_hucre, 'tekrar', false, 'oyuncu_isim', v_isim, 'foto_url', v_foto,
        'skor', v_skor, 'bitti', v_bitti, 'sure_doldu', v_ceza_bitirdi, 'kalan', v_kalan);
end;
$$;

revoke execute on function public.izgara_tahmin(uuid, uuid, integer, boolean) from public, anon;
grant execute on function public.izgara_tahmin(uuid, uuid, integer, boolean) to authenticated;

commit;
