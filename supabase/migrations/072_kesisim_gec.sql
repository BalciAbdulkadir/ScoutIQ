-- 072: Kesişim'de "Bilmiyorum" (soruyu boş geçme)
-- Supabase SQL Editor'da tek seferde çalıştırılır. Hata olursa hiçbir değişiklik uygulanmaz.
-- 071_reklam_yerlesimi.sql'den sonra çalıştırılır. Tekrar çalıştırılabilir.
--
-- SIRA: Eski uygulamayı bozmaz (eski sürüm p_oyuncu_id'yi hep dolu gönderir, ilerlemedeki boş cevabı "—" gösterir);
-- en_dusuk_surum_kodu değişmez. Uygulamanın yeni sürümü bu dosyadan ÖNCE yayına çıkmaz: dosya çalışmadan "Bilmiyorum"
-- "Oyuncu bulunamadı" hatası verir.
--
-- Ürün sahibinin 25 Aralık 2026 kararı: Kesişim'in her sorusu boş geçilebilir, sınır yoktur. Geçilen soru yanlış
-- sayılır, skor getirmez, süreden düşmez; son soruda oyun biter.
--
-- Değişen fonksiyon: kesisim_cevap (058). İmza ve izinler aynı. p_oyuncu_id null ise ilerlemeye
-- {"dogru": false, "cevap": null, "gecildi": true} eklenir. Süre, sıra ve devam bekleme (070, acik_kaydi_al)
-- kontrolleri geçişte de çalışır.

begin;

create or replace function public.kesisim_cevap(p_oyun_id uuid, p_soru_index integer, p_oyuncu_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    c_puan constant integer := 2;
    v_kullanici uuid := (select auth.uid());
    v_sorular jsonb;
    v_soru_sayisi integer;
    v_isim text;
    v_kayit jsonb;
    v_ilerleme jsonb;
    v_skor integer;
    v_dogru boolean;
    v_bitti boolean;
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    select soru_verisi, jsonb_array_length(soru_verisi) into v_sorular, v_soru_sayisi
    from public.gunluk_oyunlar
    where id = p_oyun_id and oyun_tipi like 'kesisim%' and tarih <= public.bugunun_tarihi();
    if v_soru_sayisi is null then
        raise exception 'Oyun bulunamadı';
    end if;

    -- 072: p_oyuncu_id null ise "Bilmiyorum"; oyuncu aranmaz
    if p_oyuncu_id is not null then
        select isim into v_isim from public.oyuncular where id = p_oyuncu_id;
        if v_isim is null then
            raise exception 'Oyuncu bulunamadı';
        end if;
    end if;

    v_kayit := public.acik_kaydi_al(v_kullanici, p_oyun_id);
    if v_kayit is null then
        raise exception 'Oyun açık değil';
    end if;
    v_skor := (v_kayit ->> 'skor')::integer;
    v_ilerleme := v_kayit -> 'ilerleme';

    if (v_kayit ->> 'sure_doldu')::boolean then
        return jsonb_build_object('dogru', false, 'skor', v_skor, 'bitti', true, 'sure_doldu', true, 'siradaki_soru', null);
    end if;

    if p_soru_index <> jsonb_array_length(v_ilerleme) or p_soru_index >= v_soru_sayisi then
        raise exception 'Sıra hatalı' using hint = 'soru_sira';
    end if;

    if p_oyuncu_id is null then
        -- 072: soru boş geçildi, yanlış sayılır
        v_dogru := false;
        v_ilerleme := v_ilerleme
            || jsonb_build_array(jsonb_build_object('dogru', false, 'cevap', null, 'gecildi', true));
    else
        v_dogru := public.kesisim_cevap_kontrol(p_oyun_id, p_soru_index, p_oyuncu_id)
                   and not exists (select 1 from public.yasakli_oyuncular y where y.oyuncu_id = p_oyuncu_id);  -- 058
        v_ilerleme := v_ilerleme || jsonb_build_array(jsonb_build_object('dogru', v_dogru, 'cevap', v_isim));
    end if;
    v_skor := v_skor + case when v_dogru then c_puan else 0 end;
    v_bitti := jsonb_array_length(v_ilerleme) >= v_soru_sayisi;

    update public.kullanici_oyun_gecmisi
    set skor = v_skor,
        ilerleme = v_ilerleme,
        durum = case when v_bitti then 'tamamlandi' else durum end
    where kullanici_id = v_kullanici and oyun_id = p_oyun_id and durum = 'basladi';

    return jsonb_build_object('dogru', v_dogru, 'skor', v_skor, 'bitti', v_bitti, 'sure_doldu', false,
                              'siradaki_soru', case when v_bitti then null else v_sorular -> (p_soru_index + 1) end);
end;
$$;

commit;

-- Kontrol (çalıştırdıktan sonra):
--   select has_function_privilege('authenticated', 'public.kesisim_cevap(uuid, integer, uuid)', 'execute');  -> true
--   select has_function_privilege('anon', 'public.kesisim_cevap(uuid, integer, uuid)', 'execute');  -> false
