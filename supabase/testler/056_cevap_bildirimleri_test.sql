-- 056 senaryo testleri: eksik oyuncu / hatalı liste bildirimi.
-- 056_cevap_bildirimleri.sql'den SONRA çalıştırılır. Kendi işleminde çalışır, sonunda ROLLBACK eder:
-- veritabanında hiçbir iz bırakmaz. Supabase SQL Editor'da tek seferde çalıştırılabilir. Bir kontrol tutmazsa
-- "056 TEST: ..." hatasıyla durur; hepsi geçerse son satırda "056 TEST: hepsi geçti" bildirimi görünür.
--
-- Test verisi gerçek verinin dışında kalır: kimlikler 05600000-... ile başlar, oyunlar 1990 tarihlidir.
-- Kullanıcı auth.uid() için request.jwt.claim.sub ayarıyla değiştirilir.

begin;

create function pg_temp.esit(p_gercek anyelement, p_beklenen anyelement, p_mesaj text)
returns void language plpgsql as $$
begin
    if p_gercek is distinct from p_beklenen then
        raise exception '056 TEST: % (beklenen %, gelen %)', p_mesaj, p_beklenen, p_gercek;
    end if;
end;
$$;

create function pg_temp.kullanici(p_id uuid)
returns void language sql as $$
    select set_config('request.jwt.claim.sub', p_id::text, true);
$$;

-- cevap_bildir'i çağırır; hata olursa ipucunu (hint) döndürür, olmazsa 'tamam'
create function pg_temp.bildir(p_oyun uuid, p_yer integer, p_oyuncu uuid, p_metin text, p_not text default null)
returns text language plpgsql as $$
declare
    v_ipucu text;
begin
    perform public.cevap_bildir(p_oyun, p_yer, p_oyuncu, p_metin, p_not);
    return 'tamam';
exception when others then
    get stacked diagnostics v_ipucu = pg_exception_hint;
    return coalesce(nullif(v_ipucu, ''), sqlerrm);
end;
$$;

-- ---------------- Test verisi ----------------
insert into auth.users (id, email) values
    ('05600000-0000-0000-0000-0000000000a1', 'test056a@ornek.invalid'),
    ('05600000-0000-0000-0000-0000000000b1', 'test056b@ornek.invalid');

insert into public.kulupler (id, isim, logo_url, transfermarkt_id) values
    ('05600000-0000-0000-0003-000000000001', 'Kulup1 Test056', null, 'test056-k1'),
    ('05600000-0000-0000-0003-000000000002', 'Kulup2 Test056', null, 'test056-k2');

insert into public.oyuncular (id, isim, uyruk, transfermarkt_id) values
    ('05600000-0000-0000-0001-000000000001', 'Ikisinde Test056', 'Turkey', 'test056-o1'),
    ('05600000-0000-0000-0001-000000000002', 'Birinde Test056', 'Turkey', 'test056-o2'),
    ('05600000-0000-0000-0001-000000000003', 'Destede Test056', 'Turkey', 'test056-o3');

-- Ikisinde: iki kulüpte; Birinde: sadece Kulup1
insert into public.kariyer_gecmisi (oyuncu_id, kulup_id, baslangic_yili) values
    ('05600000-0000-0000-0001-000000000001', '05600000-0000-0000-0003-000000000001', 2010),
    ('05600000-0000-0000-0001-000000000001', '05600000-0000-0000-0003-000000000002', 2014),
    ('05600000-0000-0000-0001-000000000002', '05600000-0000-0000-0003-000000000001', 2012);

-- Izgara: 0. satır Kulup1, 0. sütun Kulup2 (hücre 0). Bingo: 12 kutu, deste 2 oyuncu. Top 10: tek satırlı liste.
insert into public.gunluk_oyunlar (id, oyun_tipi, tarih, soru_verisi) values
    ('05600000-0000-0000-0004-000000000001', 'izgara_kolay', '1990-01-01', jsonb_build_object(
        'satirlar', jsonb_build_array(
            jsonb_build_object('tip', 'kulup', 'id', '05600000-0000-0000-0003-000000000001', 'isim', 'Kulup1 Test056'),
            jsonb_build_object('tip', 'kulup', 'id', '05600000-0000-0000-0003-000000000001', 'isim', 'Kulup1 Test056'),
            jsonb_build_object('tip', 'kulup', 'id', '05600000-0000-0000-0003-000000000001', 'isim', 'Kulup1 Test056')),
        'sutunlar', jsonb_build_array(
            jsonb_build_object('tip', 'kulup', 'id', '05600000-0000-0000-0003-000000000002', 'isim', 'Kulup2 Test056'),
            jsonb_build_object('tip', 'kulup', 'id', '05600000-0000-0000-0003-000000000002', 'isim', 'Kulup2 Test056'),
            jsonb_build_object('tip', 'kulup', 'id', '05600000-0000-0000-0003-000000000002', 'isim', 'Kulup2 Test056')))),
    ('05600000-0000-0000-0004-000000000002', 'bingo', '1990-01-02', jsonb_build_object(
        'hucreler', (select jsonb_agg(jsonb_build_object('tip', 'basari', 'isim', 'Kutu' || i) order by i) from generate_series(0, 11) i),
        'oyuncular', jsonb_build_array(
            jsonb_build_object('id', '05600000-0000-0000-0001-000000000003', 'isim', 'Destede Test056'),
            jsonb_build_object('id', '05600000-0000-0000-0001-000000000002', 'isim', 'Birinde Test056')))),
    ('05600000-0000-0000-0004-000000000003', 'top10', '1990-01-03', '{"baslik": "test056"}');

-- Destede: kutu 3 ve 5'e uyar
insert into public.bingo_eslesmeleri (oyun_id, sira, hucreler) values
    ('05600000-0000-0000-0004-000000000002', 1, '{3,5}'),
    ('05600000-0000-0000-0004-000000000002', 2, '{0}');

insert into public.top10_cevaplari (oyun_id, sira, oyuncu_id, oyuncu_isim, deger) values
    ('05600000-0000-0000-0004-000000000003', 1, '05600000-0000-0000-0001-000000000001', 'Ikisinde Test056', '10 M€');

-- A'nın üç oyunu açık; B'nin hiç kaydı yok
insert into public.kullanici_oyun_gecmisi (kullanici_id, oyun_id, oyun_tipi, tarih, skor, durum)
select '05600000-0000-0000-0000-0000000000a1', g.id, g.oyun_tipi, g.tarih, 0, 'basladi'
from public.gunluk_oyunlar g
where g.id::text like '05600000-0000-0000-0004-%';

-- ---------------- Testler ----------------
do $$
declare
    a constant uuid := '05600000-0000-0000-0000-0000000000a1';
    b constant uuid := '05600000-0000-0000-0000-0000000000b1';
    izgara constant uuid := '05600000-0000-0000-0004-000000000001';
    bingo constant uuid := '05600000-0000-0000-0004-000000000002';
    top10 constant uuid := '05600000-0000-0000-0004-000000000003';
    ikisinde constant uuid := '05600000-0000-0000-0001-000000000001';
    birinde constant uuid := '05600000-0000-0000-0001-000000000002';
    destede constant uuid := '05600000-0000-0000-0001-000000000003';
    v_sayi integer;
    v_metin text;
    v_rapor record;
begin
    -- 1) Bitmemiş oyunda bildirim alınmaz
    perform pg_temp.kullanici(a);
    perform pg_temp.esit(pg_temp.bildir(izgara, 0, ikisinde, null), 'bildirim_oyun_bitmedi', 'açık oyunda bildirim alınmaz');
    perform pg_temp.kullanici(b);
    perform pg_temp.esit(pg_temp.bildir(izgara, 0, ikisinde, null), 'bildirim_oyun_bitmedi', 'kaydı olmayan bildiremez');

    update public.kullanici_oyun_gecmisi set durum = 'tamamlandi' where kullanici_id = a;
    perform pg_temp.kullanici(a);

    -- 2) Yer oyun tipine uygun olmalı
    perform pg_temp.esit(pg_temp.bildir(izgara, null, ikisinde, null), 'bildirim_yer_gecersiz', 'Izgara''da yer zorunlu');
    perform pg_temp.esit(pg_temp.bildir(izgara, 9, ikisinde, null), 'bildirim_yer_gecersiz', 'Izgara''da 9. hücre yok');
    perform pg_temp.esit(pg_temp.bildir(bingo, 12, destede, null), 'bildirim_yer_gecersiz', '12 kutulu kartta 12. kutu yok');
    perform pg_temp.esit(pg_temp.bildir(top10, 1, ikisinde, null), 'bildirim_yer_gecersiz', 'Top 10''da yer seçilmez');

    -- 3) Oyuncu ya da metin; uzunluk sınırları
    perform pg_temp.esit(pg_temp.bildir(izgara, 0, null, '   '), 'bildirim_bos', 'boş bildirim alınmaz');
    perform pg_temp.esit(pg_temp.bildir(izgara, 0, null, repeat('x', 61)), 'bildirim_uzun', 'isim en fazla 60 karakter');
    perform pg_temp.esit(pg_temp.bildir(izgara, 0, null, 'Biri', repeat('x', 201)), 'bildirim_uzun', 'not en fazla 200 karakter');
    perform pg_temp.esit(pg_temp.bildir(izgara, 0, gen_random_uuid(), null), 'bildirim_oyuncu_yok', 'olmayan oyuncu');

    -- 4) Bildirim ve tekrarı
    perform pg_temp.esit(pg_temp.bildir(izgara, 0, birinde, null, ' Kulup2''de oynadı '), 'tamam', 'Izgara bildirimi');
    perform pg_temp.esit(pg_temp.bildir(izgara, 0, birinde, null), 'tamam', 'aynı bildirim sessizce alındı');
    perform pg_temp.esit(pg_temp.bildir(izgara, 0, null, 'Yazılan İsim'), 'tamam', 'serbest metin bildirimi');
    perform pg_temp.esit(pg_temp.bildir(izgara, 0, null, 'yazilan isim'), 'tamam', 'aynı isim farklı yazımla tekrar');
    select count(*) into v_sayi from public.cevap_bildirimleri where kullanici_id = a;
    perform pg_temp.esit(v_sayi, 2, 'tekrarlar yazılmaz');
    select kullanici_notu into v_metin from public.cevap_bildirimleri where kullanici_id = a and oyuncu_id = birinde;
    perform pg_temp.esit(v_metin, 'Kulup2''de oynadı', 'not kırpılarak yazılır');

    perform pg_temp.esit(pg_temp.bildir(izgara, 0, ikisinde, null), 'tamam', 'iki başlığa uyan oyuncu');
    perform pg_temp.esit(pg_temp.bildir(bingo, 3, destede, null), 'tamam', 'Bingo, eşleşen kutu');
    perform pg_temp.esit(pg_temp.bildir(bingo, 0, destede, null), 'tamam', 'Bingo, eşleşmeyen kutu');
    perform pg_temp.esit(pg_temp.bildir(bingo, 4, ikisinde, null), 'tamam', 'Bingo, destede olmayan oyuncu');
    perform pg_temp.esit(pg_temp.bildir(top10, null, ikisinde, null), 'tamam', 'Top 10, listedeki oyuncu');

    -- 5) Ön kontrol ve rapor
    select * into v_rapor from public.cevap_bildirimleri_raporu() r where r.oyuncu_id = birinde and r.oyun_id = izgara;
    perform pg_temp.esit(v_rapor.yer_adi, 'Kulup1 Test056 × Kulup2 Test056', 'Izgara yer adı');
    perform pg_temp.esit(v_rapor.on_kontrol like 'Satır (Kulup1 Test056): uyuyor. Sütun (Kulup2 Test056): UYMUYOR.%', true,
                         'Izgara ön kontrolü uymayan başlığı yazar: ' || v_rapor.on_kontrol);
    perform pg_temp.esit(v_rapor.on_kontrol like '%Bizdeki kulüpleri: Kulup1 Test056.%', true, 'kulüpleri yazar');

    select on_kontrol into v_metin from public.cevap_bildirimleri_raporu() r where r.oyuncu_id = ikisinde and r.oyun_id = izgara;
    perform pg_temp.esit(v_metin like 'İki başlığa da uyuyor%', true, 'iki başlığa uyan: ' || v_metin);

    select on_kontrol into v_metin from public.cevap_bildirimleri_raporu() r where r.oyun_id = bingo and r.yer = 3;
    perform pg_temp.esit(v_metin like 'Eşleşme var%', true, 'Bingo eşleşme var: ' || v_metin);
    select on_kontrol into v_metin from public.cevap_bildirimleri_raporu() r where r.oyun_id = bingo and r.yer = 0;
    perform pg_temp.esit(v_metin like 'Bu kutuyla eşleşmesi yok (destede 1. oyuncu; uyduğu kutular: Kutu3, Kutu5)%', true,
                         'Bingo eşleşme yok: ' || v_metin);
    select on_kontrol into v_metin from public.cevap_bildirimleri_raporu() r where r.oyun_id = bingo and r.yer = 4;
    perform pg_temp.esit(v_metin like 'Oyuncu bu kartın destesinde değil.%', true, 'Bingo destede değil: ' || v_metin);

    select on_kontrol into v_metin from public.cevap_bildirimleri_raporu() r where r.oyun_id = top10;
    perform pg_temp.esit(v_metin like '%Oyuncu listede (sıra 1).%', true, 'Top 10 ön kontrolü: ' || v_metin);

    select on_kontrol into v_metin from public.cevap_bildirimleri_raporu() r where r.serbest_metin is not null;
    perform pg_temp.esit(v_metin like 'Aramadan seçilmedi%Bizde bu isimde oyuncu yok.%', true, 'serbest metin: ' || v_metin);

    -- 6) Günlük sınır: A'nın 7 bildirimi var, 3 daha alınır, 11. reddedilir
    for i in 1..3 loop
        perform pg_temp.esit(pg_temp.bildir(izgara, i, null, 'Sinir ' || i), 'tamam', 'sınır içinde ' || i);
    end loop;
    perform pg_temp.esit(pg_temp.bildir(izgara, 5, null, 'Sinir 4'), 'bildirim_siniri', 'günde en fazla 10');
    perform pg_temp.esit(pg_temp.bildir(izgara, 0, birinde, null), 'tamam', 'sınırda da tekrar sessizce alındı');
    -- Dünkü bildirimler bugünün sınırına sayılmaz
    update public.cevap_bildirimleri set olusturma_zamani = now() - interval '2 days' where kullanici_id = a;
    perform pg_temp.esit(pg_temp.bildir(izgara, 5, null, 'Sinir 4'), 'tamam', 'ertesi gün yeniden bildirilebilir');

    -- 7) Uygulama tabloyu doğrudan okuyamaz ve yazamaz
    perform pg_temp.esit(has_table_privilege('authenticated', 'public.cevap_bildirimleri', 'select'), false, 'okuma kapalı');
    perform pg_temp.esit(has_table_privilege('authenticated', 'public.cevap_bildirimleri', 'insert'), false, 'yazma kapalı');
    perform pg_temp.esit(has_function_privilege('authenticated', 'public.cevap_bildirimleri_raporu()', 'execute'), false,
                         'rapor uygulamaya kapalı');

    -- 8) Hesap silme: kullanıcıya bağlı bildirim kalmaz (071'den beri satır silinmez, kullanici_id'si boşalır)
    perform public.hesabimi_sil();
    select count(*) into v_sayi from public.cevap_bildirimleri where kullanici_id = a;
    perform pg_temp.esit(v_sayi, 0, 'hesap silinince kullanıcıya bağlı bildirim kalmaz');

    raise notice '056 TEST: hepsi geçti';
end;
$$;

rollback;
