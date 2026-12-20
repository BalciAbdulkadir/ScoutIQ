-- 067 senaryo testleri: FL Kariyer (Mod 6) oyun fonksiyonları.
-- 067_kariyer_yolu.sql'den SONRA çalıştırılır. Kendi işleminde çalışır, sonunda ROLLBACK eder:
-- veritabanında hiçbir iz bırakmaz. Supabase SQL Editor'da tek seferde çalıştırılabilir. Bir kontrol tutmazsa
-- "067 TEST: ..." hatasıyla durur; hepsi geçerse son satırda "067 TEST: hepsi geçti" bildirimi görünür.
--
-- Test verisi gerçek verinin dışında kalır: kimlikler 06700000-... ile başlar, oyunlar 1990 tarihlidir. oyun_ac
-- testi bugünün kariyer_kolay oyununu ister: bugün için gerçek bir kariyer_kolay oyunu varsa o bölüm atlanır (bildirim).
-- Kullanıcı auth.uid() için request.jwt.claim.sub ayarıyla değiştirilir. İşlem içinde now() sabittir: süreli oyunda
-- geçen süre 0 sayılır (hız bonusu tam).

begin;

create function pg_temp.esit(p_gercek anyelement, p_beklenen anyelement, p_mesaj text)
returns void language plpgsql as $$
begin
    if p_gercek is distinct from p_beklenen then
        raise exception '067 TEST: % (beklenen %, gelen %)', p_mesaj, p_beklenen, p_gercek;
    end if;
end;
$$;

create function pg_temp.kullanici(p_id uuid)
returns void language sql as $$
    select set_config('request.jwt.claim.sub', p_id::text, true);
$$;

-- Fonksiyonu çağırır; hata olursa ipucunu (hint, yoksa mesajı) döndürür, olmazsa 'tamam'
create function pg_temp.cevap_hata(p_oyun uuid, p_index integer, p_oyuncu uuid)
returns text language plpgsql as $$
declare
    v_ipucu text;
begin
    perform public.kariyer_cevap(p_oyun, p_index, p_oyuncu);
    return 'tamam';
exception when others then
    get stacked diagnostics v_ipucu = pg_exception_hint;
    return coalesce(nullif(v_ipucu, ''), sqlerrm);
end;
$$;

create function pg_temp.ipucu_hata(p_oyun uuid, p_index integer)
returns text language plpgsql as $$
declare
    v_ipucu text;
begin
    perform public.kariyer_ipucu(p_oyun, p_index);
    return 'tamam';
exception when others then
    get stacked diagnostics v_ipucu = pg_exception_hint;
    return coalesce(nullif(v_ipucu, ''), sqlerrm);
end;
$$;

create function pg_temp.bildir(p_oyun uuid, p_yer integer, p_oyuncu uuid, p_metin text)
returns text language plpgsql as $$
declare
    v_ipucu text;
begin
    perform public.cevap_bildir(p_oyun, p_yer, p_oyuncu, p_metin, null);
    return 'tamam';
exception when others then
    get stacked diagnostics v_ipucu = pg_exception_hint;
    return coalesce(nullif(v_ipucu, ''), sqlerrm);
end;
$$;

-- 5 soruluk soru verisi: her soru iki duraklı bir yol
create function pg_temp.sorular()
returns jsonb language sql as $$
    select jsonb_agg(jsonb_build_object('duraklar', jsonb_build_array(
        jsonb_build_object('kulup_id', null, 'kulup_tm_id', 900000 + i, 'isim', 'Kulup' || i || ' Test067', 'logo_url', null,
                           'baslangic', 2001, 'bitis', 2004, 'kiralik', false),
        jsonb_build_object('kulup_id', null, 'kulup_tm_id', 900100 + i, 'isim', 'Diger' || i || ' Test067', 'logo_url', null,
                           'baslangic', 2004, 'bitis', null, 'kiralik', true))) order by i)
    from generate_series(0, 4) as s(i);
$$;

-- ---------------- Test verisi ----------------
insert into auth.users (id, email) values
    ('06700000-0000-0000-0000-0000000000a1', 'test067a@ornek.invalid'),
    ('06700000-0000-0000-0000-0000000000b1', 'test067b@ornek.invalid'),
    ('06700000-0000-0000-0000-0000000000c1', 'test067c@ornek.invalid'),
    ('06700000-0000-0000-0000-0000000000d1', 'test067d@ornek.invalid'),
    ('06700000-0000-0000-0000-0000000000e1', 'test067e@ornek.invalid');

-- cevap: asıl cevap. ikiz: aynı yol. adas: ikiz'le aynı isimde, kabul edilenlerde değil (isimle karşılaştırma: doğru).
-- yanlis: başka oyuncu. yasakli: kabul edilenlerde ama yasaklı.
insert into public.oyuncular (id, isim, uyruk, foto_url, dogum_tarihi, transfermarkt_id) values
    ('06700000-0000-0000-0001-000000000001', 'Cevap Test067', 'Spain', 'https://foto/cevap.png', '1992-07-10', 'test067-o1'),
    ('06700000-0000-0000-0001-000000000002', 'Ikiz Test067', 'Spain', null, null, 'test067-o2'),
    ('06700000-0000-0000-0001-000000000003', 'Ikiz Test067', 'Brazil', null, null, 'test067-o3'),
    ('06700000-0000-0000-0001-000000000004', 'Yanlis Test067', 'Turkey', null, null, 'test067-o4'),
    ('06700000-0000-0000-0001-000000000005', 'Yasakli Test067', 'Turkey', null, null, 'test067-o5');

insert into public.yasakli_oyuncular (oyuncu_id, sebep) values ('06700000-0000-0000-0001-000000000005', 'test067');

insert into public.gunluk_oyunlar (id, oyun_tipi, tarih, soru_verisi) values
    ('06700000-0000-0000-0004-000000000001', 'kariyer_zor', '1990-02-01', pg_temp.sorular()),
    ('06700000-0000-0000-0004-000000000002', 'kariyer_kolay', '1990-02-02', pg_temp.sorular()),
    ('06700000-0000-0000-0004-000000000003', 'kariyer_orta', '1990-02-03', pg_temp.sorular());

-- Her oyunda: soru 0'ın kabul edilenleri cevap + ikiz + yasaklı, soru 2'ninki cevap + yasaklı, diğerleri sadece cevap
insert into public.kariyer_yolu_cevaplari (oyun_id, soru_index, oyuncu_id, kabul_edilen, uyruk, bayrak_url, dogum_yili, bas_harfler)
select g.id, i, '06700000-0000-0000-0001-000000000001',
       case i when 0 then array['06700000-0000-0000-0001-000000000001', '06700000-0000-0000-0001-000000000002',
                                '06700000-0000-0000-0001-000000000005']::uuid[]
              when 2 then array['06700000-0000-0000-0001-000000000001', '06700000-0000-0000-0001-000000000005']::uuid[]
              else array['06700000-0000-0000-0001-000000000001']::uuid[] end,
       'Spain', 'https://flagcdn.com/w160/es.png', 1992, 'C. T.'
from public.gunluk_oyunlar g, generate_series(0, 4) i
where g.id::text like '06700000-0000-0000-0004-%';

-- A: Zor 60 sn. B ve C: Kolay 90 sn. D: Orta 40 sn, süresi çoktan dolmuş.
insert into public.kullanici_oyun_gecmisi (kullanici_id, oyun_id, oyun_tipi, tarih, skor, durum, sure_saniye, sure_baslangic) values
    ('06700000-0000-0000-0000-0000000000a1', '06700000-0000-0000-0004-000000000001', 'kariyer_zor', '1990-02-01', 0, 'basladi', 60, now()),
    ('06700000-0000-0000-0000-0000000000b1', '06700000-0000-0000-0004-000000000002', 'kariyer_kolay', '1990-02-02', 0, 'basladi', 90, now()),
    ('06700000-0000-0000-0000-0000000000c1', '06700000-0000-0000-0004-000000000002', 'kariyer_kolay', '1990-02-02', 0, 'basladi', 90, now()),
    ('06700000-0000-0000-0000-0000000000d1', '06700000-0000-0000-0004-000000000003', 'kariyer_orta', '1990-02-03', 0, 'basladi', 40,
     now() - interval '60 seconds');

-- ---------------- Testler ----------------
do $$
#variable_conflict use_column
declare
    a constant uuid := '06700000-0000-0000-0000-0000000000a1';
    b constant uuid := '06700000-0000-0000-0000-0000000000b1';
    c constant uuid := '06700000-0000-0000-0000-0000000000c1';
    d constant uuid := '06700000-0000-0000-0000-0000000000d1';
    e constant uuid := '06700000-0000-0000-0000-0000000000e1';
    zor constant uuid := '06700000-0000-0000-0004-000000000001';
    kolay constant uuid := '06700000-0000-0000-0004-000000000002';
    orta constant uuid := '06700000-0000-0000-0004-000000000003';
    cevap constant uuid := '06700000-0000-0000-0001-000000000001';
    ikiz constant uuid := '06700000-0000-0000-0001-000000000002';
    adas constant uuid := '06700000-0000-0000-0001-000000000003';
    yanlis constant uuid := '06700000-0000-0000-0001-000000000004';
    yasakli constant uuid := '06700000-0000-0000-0001-000000000005';
    v jsonb;
    v_kayit record;
    v_bugun_id uuid;
    v_bildirim uuid;
    v_metin text;
    i integer;
begin
    -- 1) Yetkiler: tablolar ve yardımcılar uygulamaya kapalı, oyun fonksiyonları açık
    perform pg_temp.esit(has_table_privilege('authenticated', 'public.kariyer_yolu_cevaplari', 'select'), false, 'cevaplar kapalı');
    perform pg_temp.esit(has_table_privilege('authenticated', 'public.kariyer_ipuclari', 'select'), false, 'ipuçları kapalı');
    perform pg_temp.esit(has_table_privilege('authenticated', 'public.kariyer_yollari', 'select'), false, 'yollar kapalı');
    perform pg_temp.esit(has_table_privilege('authenticated', 'public.kariyer_yolu_ozet', 'select'), false, 'özet kapalı');
    perform pg_temp.esit(has_table_privilege('authenticated', 'public.kariyer_kulupleri', 'select'), false, 'kulüpler kapalı');
    perform pg_temp.esit(has_function_privilege('authenticated', 'public.kariyer_ipucu_verisi(uuid, integer, integer)', 'execute'),
                         false, 'ipucu verisi kapalı');
    perform pg_temp.esit(has_function_privilege('authenticated', 'public.kariyer_ipucu(uuid, integer)', 'execute'), true, 'ipucu açık');
    perform pg_temp.esit(has_function_privilege('authenticated', 'public.kariyer_cevap(uuid, integer, uuid)', 'execute'), true, 'cevap açık');
    perform pg_temp.esit(has_function_privilege('anon', 'public.kariyer_cevap(uuid, integer, uuid)', 'execute'), false, 'anon kapalı');

    -- 2) Sıra: sıradaki soru dışında ipucu ve cevap yok
    perform pg_temp.kullanici(a);
    perform pg_temp.esit(pg_temp.ipucu_hata(zor, 1), 'soru_sira', 'sıradaki olmayan soruya ipucu');
    perform pg_temp.esit(pg_temp.cevap_hata(zor, 1, cevap), 'soru_sira', 'sıradaki olmayan soruya cevap');

    -- 3) İpucu: 1. seviye bayrak + doğum yılı, 2. seviye baş harfler, en fazla 2
    v := public.kariyer_ipucu(zor, 0);
    perform pg_temp.esit((v ->> 'seviye')::integer, 1, 'ilk ipucu seviye 1');
    perform pg_temp.esit(v ->> 'bayrak_url', 'https://flagcdn.com/w160/es.png', 'ilk ipucu bayrak');
    perform pg_temp.esit((v ->> 'dogum_yili')::integer, 1992, 'ilk ipucu doğum yılı');
    perform pg_temp.esit(v ->> 'bas_harfler', null, 'ilk ipucunda baş harf yok');
    v := public.kariyer_ipucu(zor, 0);
    perform pg_temp.esit((v ->> 'seviye')::integer, 2, 'ikinci ipucu seviye 2');
    perform pg_temp.esit(v ->> 'bas_harfler', 'C. T.', 'ikinci ipucu baş harfler');
    v := public.kariyer_ipucu(zor, 0);
    perform pg_temp.esit((v ->> 'seviye')::integer, 2, 'üçüncü çağrı seviye 2''de kalır');

    -- 4) Cevap: kabul edilenlerden birinin ismi doğrudur (aynı isimli başka oyuncu da); asıl cevap gösterilir
    v := public.kariyer_cevap(zor, 0, adas);
    perform pg_temp.esit((v ->> 'dogru')::boolean, true, 'aynı yolun ismi doğru');
    perform pg_temp.esit(v ->> 'dogru_isim', 'Cevap Test067', 'asıl cevabın ismi');
    perform pg_temp.esit(v ->> 'dogru_foto', 'https://foto/cevap.png', 'asıl cevabın fotoğrafı');
    perform pg_temp.esit((v ->> 'skor')::integer, 2, 'doğru 2 puan');
    perform pg_temp.esit(v -> 'siradaki_soru', pg_temp.sorular() -> 1, 'sıradaki soru gelir');
    perform pg_temp.esit(pg_temp.cevap_hata(zor, 0, cevap), 'soru_sira', 'cevaplanmış soruya tekrar cevap');

    v := public.kariyer_cevap(zor, 1, yanlis);
    perform pg_temp.esit((v ->> 'dogru')::boolean, false, 'yanlış oyuncu');
    v := public.kariyer_cevap(zor, 2, yasakli);
    perform pg_temp.esit((v ->> 'dogru')::boolean, false, 'yasaklı oyuncu doğru sayılmaz');

    perform public.kariyer_ipucu(zor, 3);
    v := public.kariyer_cevap(zor, 3, cevap);
    perform pg_temp.esit((v ->> 'dogru')::boolean, true, 'tek ipuçlu doğru');

    -- 5) Bilmiyorum (null) son soruda: oyun biter, puan yazılır
    v := public.kariyer_cevap(zor, 4, null);
    perform pg_temp.esit((v ->> 'dogru')::boolean, false, 'Bilmiyorum yanlıştır');
    perform pg_temp.esit((v ->> 'bitti')::boolean, true, '5. soruda biter');
    perform pg_temp.esit(v -> 'siradaki_soru', 'null'::jsonb, 'bitince sıradaki soru yok');

    select g.skor, g.durum, g.puan, g.puan_detay, g.ilerleme into v_kayit
    from public.kullanici_oyun_gecmisi g where g.kullanici_id = a and g.oyun_id = zor;
    perform pg_temp.esit(v_kayit.skor, 4, 'skor doğru × 2');
    perform pg_temp.esit(v_kayit.durum, 'tamamlandi', 'kayıt kapandı');
    perform pg_temp.esit((v_kayit.ilerleme -> 0 ->> 'ipucu')::integer, 2, 'ilerlemede ipucu seviyesi');
    perform pg_temp.esit(v_kayit.ilerleme -> 4 ->> 'cevap', null, 'Bilmiyorum cevabı boş');
    -- taban 8 (2 ipucu) + 14 (1 ipucu) = 22; × zor 2 × 60 sn 1.25 = 55; kusursuz değil, hız bonusu yok
    perform pg_temp.esit((v_kayit.puan_detay ->> 'taban')::integer, 22, 'ipucuna göre taban');
    perform pg_temp.esit(v_kayit.puan, 55, 'Zor 60 sn puanı');
    perform pg_temp.esit(pg_temp.cevap_hata(zor, 4, cevap), 'Oyun açık değil', 'bitmiş oyuna cevap');

    -- 6) Bitmiş oyun: her soruya cevap; aynı yol listesinde yasaklı ve asıl cevap yok
    v := public.bitmis_oyun_sorulari(zor);
    perform pg_temp.esit(jsonb_array_length(v), 5, 'bütün sorular');
    perform pg_temp.esit(v -> 0 -> 'cevap' ->> 'isim', 'Cevap Test067', 'bitişte cevap');
    perform pg_temp.esit(v -> 0 -> 'cevap' -> 'ayni_yol', '["Ikiz Test067"]'::jsonb, 'aynı yolu olanlar');
    perform pg_temp.esit(v -> 2 -> 'cevap' -> 'ayni_yol', '[]'::jsonb, 'yasaklı aynı yolda gösterilmez');
    perform pg_temp.esit(v -> 1 -> 'duraklar', pg_temp.sorular() -> 1 -> 'duraklar', 'duraklar aynen');
    perform pg_temp.kullanici(b);
    perform pg_temp.esit(public.bitmis_oyun_sorulari(zor), null, 'oynamayan göremez');

    -- 7) Kusursuz ipucusuz 5/5: taban 100, hız bonusu tam (geçen süre 0) -> 120
    for i in 0..4 loop
        perform public.kariyer_cevap(kolay, i, cevap);
    end loop;
    select g.skor, g.puan, g.puan_detay into v_kayit from public.kullanici_oyun_gecmisi g where g.kullanici_id = b and g.oyun_id = kolay;
    perform pg_temp.esit(v_kayit.skor, 10, 'kusursuz skor');
    perform pg_temp.esit((v_kayit.puan_detay ->> 'kusursuz')::boolean, true, 'kusursuz');
    perform pg_temp.esit((v_kayit.puan_detay ->> 'hiz_bonusu')::integer, 20, 'ipucusuz 5/5 hız bonusu');
    perform pg_temp.esit(v_kayit.puan, 120, 'Kolay 90 sn kusursuz puan');

    -- 8) İpuçlu 5/5: kusursuz sayılır ama hız bonusu yok -> 4 × 20 + 14 = 94
    perform pg_temp.kullanici(c);
    for i in 0..4 loop
        if i = 2 then
            perform public.kariyer_ipucu(kolay, i);
        end if;
        perform public.kariyer_cevap(kolay, i, cevap);
    end loop;
    select g.puan, g.puan_detay into v_kayit from public.kullanici_oyun_gecmisi g where g.kullanici_id = c and g.oyun_id = kolay;
    perform pg_temp.esit((v_kayit.puan_detay ->> 'kusursuz')::boolean, true, 'ipuçlu 5/5 kusursuz');
    perform pg_temp.esit((v_kayit.puan_detay ->> 'hiz_bonusu')::integer, 0, 'ipuçlu 5/5 hız bonusu yok');
    perform pg_temp.esit(v_kayit.puan, 94, 'ipuçlu 5/5 puan');

    -- 9) Süresi dolmuş oyun: cevap ve ipucu reddedilir, kayıt o anki skorla kapanır
    perform pg_temp.kullanici(d);
    v := public.kariyer_cevap(orta, 0, cevap);
    perform pg_temp.esit((v ->> 'sure_doldu')::boolean, true, 'süre dolunca cevap reddedilir');
    perform pg_temp.esit((v ->> 'skor')::integer, 0, 'süre dolunca skor değişmez');
    select g.durum, g.puan into v_kayit from public.kullanici_oyun_gecmisi g where g.kullanici_id = d and g.oyun_id = orta;
    perform pg_temp.esit(v_kayit.durum, 'tamamlandi', 'süre dolunca kayıt kapanır');
    perform pg_temp.esit(v_kayit.puan, 0, 'süre dolunca puan yazılır');

    -- 10) Hatalı yol bildirimi: yer soru index'i, açıklama oyuncuyla birlikte saklanır
    perform pg_temp.kullanici(a);
    perform pg_temp.esit(pg_temp.bildir(zor, 5, ikiz, null), 'bildirim_yer_gecersiz', '5 soruda 5. index yok');
    perform pg_temp.esit(pg_temp.bildir(zor, null, ikiz, null), 'bildirim_yer_gecersiz', 'Kariyer''de yer zorunlu');
    perform pg_temp.esit(pg_temp.bildir(zor, 0, null, null), 'bildirim_bos', 'boş bildirim');
    perform pg_temp.esit(pg_temp.bildir(zor, 0, ikiz, 'Kiralık eksik'), 'tamam', 'oyunculu ve açıklamalı bildirim');
    select b2.id, b2.serbest_metin into v_bildirim, v_metin from public.cevap_bildirimleri b2
    where b2.kullanici_id = a and b2.oyun_id = zor;
    perform pg_temp.esit(v_metin, 'Kiralık eksik', 'açıklama saklandı');
    perform pg_temp.esit(public.cevap_bildirimi_on_kontrol(v_bildirim) like 'Soru yolu: Kulup0 Test067 2001–2004 · Diger0 Test067 (K) 2004 –%',
                         true, 'ön kontrolde sorunun yolu');
    perform pg_temp.esit((select r.yer_adi from public.cevap_bildirimleri_raporu() r where r.id = v_bildirim),
                         'Kulup0 Test067 2001–2004 · Diger0 Test067 (K) 2004 –', 'raporda yer adı yol');

    -- 11) Liderlik ve istatistik
    perform public.liderlik_tablosu('tum', 'kariyer');
    perform pg_temp.kullanici(b);
    v := public.istatistiklerim();
    perform pg_temp.esit((v -> 'oyunlar' -> 'kariyer' -> 'zorluk' ->> 'kolay')::integer, 1, 'istatistikte Kariyer zorluğu');

    -- 12) oyun_ac (bugünün oyunu): sadece ilk soru, isim / uyruk yok; ipucu oyundan çıkıp dönünce yerinde
    if exists (select 1 from public.gunluk_oyunlar g where g.oyun_tipi = 'kariyer_kolay' and g.tarih = public.bugunun_tarihi()) then
        raise notice '067 TEST: bugün için gerçek kariyer_kolay oyunu var, oyun_ac testi atlandı.';
    else
        insert into public.gunluk_oyunlar (id, oyun_tipi, tarih, soru_verisi)
        values ('06700000-0000-0000-0004-000000000009', 'kariyer_kolay', public.bugunun_tarihi(), pg_temp.sorular())
        returning id into v_bugun_id;
        insert into public.kariyer_yolu_cevaplari (oyun_id, soru_index, oyuncu_id, kabul_edilen, uyruk, bayrak_url, dogum_yili, bas_harfler)
        select v_bugun_id, s.i, cevap, array[cevap], 'Spain', 'https://flagcdn.com/w160/es.png', 1992, 'C. T.' from generate_series(0, 4) as s(i);

        perform pg_temp.kullanici(e);
        v := public.oyun_ac('kariyer_kolay', 40);
        perform pg_temp.esit(v ->> 'durum', 'basladi', 'oyun açıldı');
        perform pg_temp.esit((v ->> 'soru_sayisi')::integer, 5, 'soru sayısı');
        perform pg_temp.esit(jsonb_array_length(v -> 'soru_verisi'), 1, 'sadece ilk soru');
        perform pg_temp.esit(v -> 'ipucu', 'null'::jsonb, 'ipucu açılmadı');
        perform pg_temp.esit(v::text like '%Cevap Test067%' or v::text like '%Spain%' or v::text like '%1992%', false,
                             'cevap ve ipuçları açık oyunda gelmez');

        perform public.kariyer_ipucu(v_bugun_id, 0);
        v := public.oyun_ac('kariyer_kolay', 40);
        perform pg_temp.esit((v -> 'ipucu' ->> 'seviye')::integer, 1, 'dönünce ipucu yerinde');
        perform pg_temp.esit((v ->> 'sure')::integer, 40, 'süre değişmez');

        perform public.kariyer_cevap(v_bugun_id, 0, cevap);
        v := public.oyun_ac('kariyer_kolay');
        perform pg_temp.esit(jsonb_array_length(v -> 'soru_verisi'), 2, 'cevaplanan + sıradaki soru');
        perform pg_temp.esit(v -> 'ipucu', 'null'::jsonb, 'yeni soruda ipucu yok');
        perform pg_temp.esit(public.bitmis_oyun_sorulari(v_bugun_id), null, 'açık oyunda bütün sorular gelmez');
    end if;

    raise notice '067 TEST: hepsi geçti';
end;
$$;

rollback;
