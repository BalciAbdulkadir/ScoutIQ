-- 055 senaryo testleri: son 10 listeleri, teknik direktör ve kulüp cevapları, eski top10_tahmin, hesap silme.
-- 055_top10_son10_cevap_tipleri.sql'den SONRA çalıştırılır. Kendi işleminde çalışır, sonunda ROLLBACK eder:
-- veritabanında hiçbir iz bırakmaz (test kullanıcıları, oyunlar, hocalar ve kulüpler geri alınır).
-- Supabase SQL Editor'da tek seferde çalıştırılabilir. Bir kontrol tutmazsa "055 TEST: ..." hatasıyla durur;
-- hepsi geçerse son satırda "055 TEST: hepsi geçti" bildirimi görünür.
--
-- Test verisi gerçek verinin dışında kalır: kimlikler 05500000-... ile başlar, oyunlar 1990 tarihlidir.
-- Kullanıcı auth.uid() için request.jwt.claim.sub ayarıyla değiştirilir.

begin;

-- Yardımcı: iki değer eşit değilse test durur
create function pg_temp.esit(p_gercek anyelement, p_beklenen anyelement, p_mesaj text)
returns void language plpgsql as $$
begin
    if p_gercek is distinct from p_beklenen then
        raise exception '055 TEST: % (beklenen %, gelen %)', p_mesaj, p_beklenen, p_gercek;
    end if;
end;
$$;

create function pg_temp.kullanici(p_id uuid)
returns void language sql as $$
    select set_config('request.jwt.claim.sub', p_id::text, true);
$$;

-- ---------------- Test verisi ----------------
-- Kullanıcılar: A (canlı), B (canlı), C (cansız)
insert into auth.users (id, email) values
    ('05500000-0000-0000-0000-0000000000a1', 'test055a@ornek.invalid'),
    ('05500000-0000-0000-0000-0000000000b1', 'test055b@ornek.invalid'),
    ('05500000-0000-0000-0000-0000000000c1', 'test055c@ornek.invalid');

-- Oyuncular. "Emre Belözoğlu Test" hem oyuncu hem hoca olarak var (farklı kimliklerle).
insert into public.oyuncular (id, isim, uyruk, foto_url, transfermarkt_id) values
    ('05500000-0000-0000-0001-000000000001', 'Lewandowski Test055', 'Poland', 'https://ornek.invalid/lewy.jpg', 'test055-o01'),
    ('05500000-0000-0000-0001-000000000002', 'Müller Test055', 'Germany', null, 'test055-o02'),
    ('05500000-0000-0000-0001-000000000003', 'Oyuncu3 Test055', 'Germany', null, 'test055-o03'),
    ('05500000-0000-0000-0001-000000000004', 'Oyuncu4 Test055', 'Germany', null, 'test055-o04'),
    ('05500000-0000-0000-0001-000000000005', 'Oyuncu5 Test055', 'Germany', null, 'test055-o05'),
    ('05500000-0000-0000-0001-000000000006', 'Oyuncu6 Test055', 'Germany', null, 'test055-o06'),
    ('05500000-0000-0000-0001-000000000007', 'Oyuncu7 Test055', 'Germany', null, 'test055-o07'),
    ('05500000-0000-0000-0001-000000000099', 'Listede Yok Test055', 'Spain', null, 'test055-o99'),
    ('05500000-0000-0000-0001-0000000000e0', 'Emre Belözoğlu Test055', 'Turkey', 'https://ornek.invalid/emre_oyuncu.jpg', 'test055-oe0');

-- Hocalar: Emre (fotoğraflı), fotoğrafsız bir hoca, 8 hoca daha, listede olmayan bir hoca
insert into public.teknik_direktorler (id, isim, ulke, transfermarkt_id, foto_url, kaynak) values
    ('05500000-0000-0000-0002-0000000000e0', 'Emre Belözoğlu Test055', 'Türkiye', 'test055-e', 'https://ornek.invalid/emre_hoca.jpg', 'wikipedia'),
    ('05500000-0000-0000-0002-0000000000f0', 'Fotografsiz Hoca Test055', 'Türkiye', 'test055-f', null, 'wikipedia'),
    ('05500000-0000-0000-0002-000000000003', 'Hoca3 Test055', 'Italya', 'test055-3', null, 'wikipedia'),
    ('05500000-0000-0000-0002-000000000004', 'Hoca4 Test055', 'Italya', 'test055-4', null, 'wikipedia'),
    ('05500000-0000-0000-0002-000000000005', 'Hoca5 Test055', 'Italya', 'test055-5', null, 'wikipedia'),
    ('05500000-0000-0000-0002-000000000006', 'Hoca6 Test055', 'Italya', 'test055-6', null, 'wikipedia'),
    ('05500000-0000-0000-0002-000000000007', 'Hoca7 Test055', 'Italya', 'test055-7', null, 'wikipedia'),
    ('05500000-0000-0000-0002-000000000008', 'Hoca8 Test055', 'Italya', 'test055-8', null, 'wikipedia'),
    ('05500000-0000-0000-0002-000000000009', 'Hoca9 Test055', 'Italya', 'test055-9', null, 'wikipedia'),
    ('05500000-0000-0000-0002-000000000099', 'Listede Olmayan Hoca Test055', 'Italya', 'test055-99', null, 'wikipedia');

-- Kulüpler: 10'u listede, biri değil
insert into public.kulupler (id, isim, lig, logo_url, transfermarkt_id)
select ('05500000-0000-0000-0003-0000000000' || lpad(i::text, 2, '0'))::uuid, 'Kulup' || i || ' Test055', null,
       'https://ornek.invalid/logo' || i || '.png', 'test055-k' || i
from generate_series(1, 11) as i;

-- Oyunlar (1990 tarihli, gerçek oyunlarla çakışmaz)
insert into public.gunluk_oyunlar (id, oyun_tipi, tarih, soru_verisi) values
    ('05500000-0000-0000-0004-000000000001', 'top10', '1990-01-01', '{"baslik": "son10 oyuncu"}'),
    ('05500000-0000-0000-0004-000000000002', 'top10', '1990-01-02', '{"baslik": "son10 hoca"}'),
    ('05500000-0000-0000-0004-000000000003', 'top10', '1990-01-03', '{"baslik": "son10 kulup"}'),
    ('05500000-0000-0000-0004-000000000004', 'top10', '1990-01-04', '{"baslik": "sirala oyuncu"}');

-- G1: Bayern'in son 10 sezonda en golcüleri gibi. Lewandowski 1, 4, 7; Müller 2, 5.
insert into public.top10_cevaplari (oyun_id, sira, cevap_tipi, oyuncu_id, oyuncu_isim, deger, satir_ipucu)
select '05500000-0000-0000-0004-000000000001', x.sira, 'oyuncu', x.oyuncu::uuid, o.isim, x.sira || '0 gol', '20' || x.sira || ' · gol'
from (values (1, '05500000-0000-0000-0001-000000000001'), (2, '05500000-0000-0000-0001-000000000002'),
             (3, '05500000-0000-0000-0001-000000000003'), (4, '05500000-0000-0000-0001-000000000001'),
             (5, '05500000-0000-0000-0001-000000000002'), (6, '05500000-0000-0000-0001-000000000004'),
             (7, '05500000-0000-0000-0001-000000000001'), (8, '05500000-0000-0000-0001-000000000005'),
             (9, '05500000-0000-0000-0001-000000000006'), (10, '05500000-0000-0000-0001-000000000007')) as x (sira, oyuncu)
join public.oyuncular o on o.id = x.oyuncu::uuid;

-- G2: kulübün son 10 teknik direktörü gibi. Emre 1 ve 6 (iki dönem), fotoğrafsız hoca 2.
insert into public.top10_cevaplari (oyun_id, sira, cevap_tipi, teknik_direktor_id, oyuncu_isim, deger, satir_ipucu)
select '05500000-0000-0000-0004-000000000002', x.sira, 'teknik_direktor', x.hoca::uuid, h.isim, '', '20' || x.sira || '–20' || (x.sira + 1)
from (values (1, '05500000-0000-0000-0002-0000000000e0'), (2, '05500000-0000-0000-0002-0000000000f0'),
             (3, '05500000-0000-0000-0002-000000000003'), (4, '05500000-0000-0000-0002-000000000004'),
             (5, '05500000-0000-0000-0002-000000000005'), (6, '05500000-0000-0000-0002-0000000000e0'),
             (7, '05500000-0000-0000-0002-000000000006'), (8, '05500000-0000-0000-0002-000000000007'),
             (9, '05500000-0000-0000-0002-000000000008'), (10, '05500000-0000-0000-0002-000000000009')) as x (sira, hoca)
join public.teknik_direktorler h on h.id = x.hoca::uuid;

-- G3: kupanın son 10 şampiyonu gibi
insert into public.top10_cevaplari (oyun_id, sira, cevap_tipi, kulup_id, oyuncu_isim, deger, satir_ipucu)
select '05500000-0000-0000-0004-000000000003', i, 'kulup',
       ('05500000-0000-0000-0003-0000000000' || lpad(i::text, 2, '0'))::uuid, 'Kulup' || i || ' Test055', '', (2026 - i)::text
from generate_series(1, 10) as i;

-- G4: eski tip sıralama listesi (cevap_tipi varsayılanı oyuncu, eski backend gibi yazılır)
insert into public.top10_cevaplari (oyun_id, sira, oyuncu_id, oyuncu_isim, deger)
select '05500000-0000-0000-0004-000000000004', x.sira, x.oyuncu::uuid, o.isim, (60 - x.sira) || ' M€'
from (values (1, '05500000-0000-0000-0001-000000000001'), (2, '05500000-0000-0000-0001-000000000003'),
             (3, '05500000-0000-0000-0001-000000000002'), (4, '05500000-0000-0000-0001-000000000004'),
             (5, '05500000-0000-0000-0001-000000000005'), (6, '05500000-0000-0000-0001-000000000006'),
             (7, '05500000-0000-0000-0001-000000000007'), (8, '05500000-0000-0000-0001-0000000000e0'),
             (9, '05500000-0000-0000-0001-000000000099'), (10, '05500000-0000-0000-0001-000000000003')) as x (sira, oyuncu)
join public.oyuncular o on o.id = x.oyuncu::uuid
where x.sira <> 10;
insert into public.top10_cevaplari (oyun_id, sira, oyuncu_id, oyuncu_isim, deger)
values ('05500000-0000-0000-0004-000000000004', 10, '05500000-0000-0000-0001-000000000099', 'Listede Yok Test055', '50 M€');

-- Açık kayıtlar (oyun_ac yerine doğrudan; oyun_ac sadece bugünün oyununu açar)
insert into public.kullanici_oyun_gecmisi (kullanici_id, oyun_id, oyun_tipi, tarih, skor, durum, cansiz)
select k.kullanici::uuid, g.id, 'top10', g.tarih, 0, 'basladi', k.cansiz
from public.gunluk_oyunlar g
cross join (values ('05500000-0000-0000-0000-0000000000a1', false), ('05500000-0000-0000-0000-0000000000b1', false),
                   ('05500000-0000-0000-0000-0000000000c1', true)) as k (kullanici, cansiz)
where g.id::text like '05500000-0000-0000-0004-%';

-- ---------------- Testler ----------------
do $$
declare
    a constant uuid := '05500000-0000-0000-0000-0000000000a1';
    b constant uuid := '05500000-0000-0000-0000-0000000000b1';
    c constant uuid := '05500000-0000-0000-0000-0000000000c1';
    g1 constant uuid := '05500000-0000-0000-0004-000000000001';
    g2 constant uuid := '05500000-0000-0000-0004-000000000002';
    g3 constant uuid := '05500000-0000-0000-0004-000000000003';
    g4 constant uuid := '05500000-0000-0000-0004-000000000004';
    lewy constant uuid := '05500000-0000-0000-0001-000000000001';
    muller constant uuid := '05500000-0000-0000-0001-000000000002';
    yok constant uuid := '05500000-0000-0000-0001-000000000099';
    emre_oyuncu constant uuid := '05500000-0000-0000-0001-0000000000e0';
    emre_hoca constant uuid := '05500000-0000-0000-0002-0000000000e0';
    fotosuz_hoca constant uuid := '05500000-0000-0000-0002-0000000000f0';
    yok_hoca constant uuid := '05500000-0000-0000-0002-000000000099';
    kulup1 constant uuid := '05500000-0000-0000-0003-000000000001';
    yok_kulup constant uuid := '05500000-0000-0000-0003-000000000011';
    v jsonb;
    v_sayi integer;
    v_metin text;
    v_sayi2 integer;
    v_kayit record;
    v_hata text;
begin
    -- 1) Son 10, oyuncu: Lewandowski 3 satırdaysa tek tahmin 3 satırı doldurur, skor 3 artar
    perform pg_temp.kullanici(a);
    v := public.top10_tahmin_cevap(g1, 'oyuncu', lewy);
    perform pg_temp.esit(v ->> 'dogru', 'true', 'Lewandowski doğru');
    perform pg_temp.esit(v -> 'siralar', '[1, 4, 7]'::jsonb, 'Lewandowski 1, 4, 7. satırlar');
    perform pg_temp.esit((v ->> 'skor')::int, 3, 'Lewandowski sonrası skor');
    perform pg_temp.esit(jsonb_array_length(v -> 'satirlar'), 3, 'satır başına değer');
    perform pg_temp.esit(v -> 'satirlar' -> 1 ->> 'deger', '40 gol', '4. satırın değeri');
    perform pg_temp.esit(v ->> 'gorsel', 'https://ornek.invalid/lewy.jpg', 'Lewandowski fotoğrafı');
    perform pg_temp.esit((v ->> 'kalan_can')::int, 3, 'doğru tahmin can götürmez');
    select count(*) into v_sayi from public.top10_tahminleri where kullanici_id = a and oyun_id = g1;
    perform pg_temp.esit(v_sayi, 1, 'tahmin başına tek kayıt');
    select sira into v_sayi from public.top10_tahminleri where kullanici_id = a and oyun_id = g1;
    perform pg_temp.esit(v_sayi, 1, 'tahminin sira kolonu = ilk sıra');
    select skor into v_sayi from public.kullanici_oyun_gecmisi where kullanici_id = a and oyun_id = g1;
    perform pg_temp.esit(v_sayi, 3, 'kayıtlı skor');

    -- Aynı oyuncu ikinci kez: tekrar, can gitmez, skor değişmez
    v := public.top10_tahmin_cevap(g1, 'oyuncu', lewy);
    perform pg_temp.esit(v ->> 'tekrar', 'true', 'Lewandowski ikinci kez tekrar');
    perform pg_temp.esit((v ->> 'kalan_can')::int, 3, 'tekrar can götürmez');
    perform pg_temp.esit((v ->> 'skor')::int, 3, 'tekrar skoru değiştirmez');

    -- Bitmemiş oyunda top10_cevaplar sadece bulunan satırları döndürür
    select count(*) into v_sayi
    from public.top10_cevaplar(g1) as t (sira, oyuncu_isim, foto_url, deger, cevap_tipi, ipucu, bulundu);
    perform pg_temp.esit(v_sayi, 3, 'bitmemiş oyunda sadece bulunan 3 satır döner');

    -- Listede olmayan oyuncu: can gider
    v := public.top10_tahmin_cevap(g1, 'oyuncu', yok);
    perform pg_temp.esit(v ->> 'dogru', 'false', 'listede olmayan oyuncu yanlış');
    perform pg_temp.esit(v -> 'siralar', '[]'::jsonb, 'yanlışta sıra yok');
    perform pg_temp.esit((v ->> 'kalan_can')::int, 2, 'yanlış bir can götürür');

    -- Müller iki satır, sonra kalan beş oyuncu: 10 satır dolunca biter
    v := public.top10_tahmin_cevap(g1, 'oyuncu', muller);
    perform pg_temp.esit(v -> 'siralar', '[2, 5]'::jsonb, 'Müller 2, 5. satırlar');
    perform pg_temp.esit((v ->> 'skor')::int, 5, 'Müller sonrası skor');
    for i in 3..7 loop
        v := public.top10_tahmin_cevap(g1, 'oyuncu', ('05500000-0000-0000-0001-00000000000' || i)::uuid);
    end loop;
    perform pg_temp.esit((v ->> 'skor')::int, 10, '10 satır doldu');
    perform pg_temp.esit(v ->> 'bitti', 'true', '10 satır dolunca bitti');
    select * into v_kayit from public.kullanici_oyun_gecmisi where kullanici_id = a and oyun_id = g1;
    perform pg_temp.esit(v_kayit.durum::text, 'tamamlandi', 'kayıt kapandı');
    perform pg_temp.esit(v_kayit.skor, 10, 'kayıtlı skor 10');
    -- Puan formülü değişmez: (10 satır × 10 + kalan 2 can × 10) × 1.5 = 180
    perform pg_temp.esit(v_kayit.puan, 180, 'puan (dolan satır, kalan can)');
    select count(*) into v_sayi
    from public.top10_cevaplar(g1) as t (sira, oyuncu_isim, foto_url, deger, cevap_tipi, ipucu, bulundu)
    where t.bulundu;
    perform pg_temp.esit(v_sayi, 10, 'bitmiş oyunda 10 satır bulundu');

    -- 2) Son 10, teknik direktör. Hem oyuncu hem hoca olan Emre: arama hoca kaydını getirir.
    select count(*) filter (where t.id = emre_hoca), count(*) filter (where t.id = emre_oyuncu)
    into v_sayi, v_sayi2
    from public.teknik_direktor_ara('emre belozoglu test') t;
    perform pg_temp.esit(v_sayi, 1, 'teknik_direktor_ara Emre''yi hoca kaydıyla getirir');
    perform pg_temp.esit(v_sayi2, 0, 'teknik_direktor_ara oyuncu kaydını getirmez');
    select t.foto_url into v_metin from public.teknik_direktor_ara('fotografsiz hoca') t where t.id = fotosuz_hoca;
    perform pg_temp.esit(v_metin, null::text, 'fotoğrafsız hoca aramada foto_url boş (uygulama baş harf gösterir)');
    select count(*) into v_sayi from public.teknik_direktor_ara('e') t;
    perform pg_temp.esit(v_sayi, 0, 'tek harfle arama yapılmaz');

    -- Hoca listesine oyuncu kimliği: tahmin sayılmaz, can götürmez
    begin
        perform public.top10_tahmin_cevap(g2, 'oyuncu', emre_oyuncu);
        v_hata := null;
    exception when others then
        v_hata := sqlerrm;
    end;
    perform pg_temp.esit(v_hata, 'Geçersiz cevap tipi', 'hoca listesine oyuncu tahmini reddedilir');
    select count(*) into v_sayi from public.top10_tahminleri where kullanici_id = a and oyun_id = g2;
    perform pg_temp.esit(v_sayi, 0, 'reddedilen tahmin yazılmaz');

    v := public.top10_tahmin_cevap(g2, 'teknik_direktor', emre_hoca);
    perform pg_temp.esit(v -> 'siralar', '[1, 6]'::jsonb, 'Emre hoca kimliğiyle 1 ve 6. satırlar');
    perform pg_temp.esit(v ->> 'gorsel', 'https://ornek.invalid/emre_hoca.jpg', 'hoca fotoğrafı (oyuncunun değil)');
    perform pg_temp.esit(v -> 'satirlar' -> 0 -> 'deger', 'null'::jsonb, 'hoca listesinde değer yok');

    -- Aynı hoca ikinci kez: tekrar, can gitmez
    v := public.top10_tahmin_cevap(g2, 'teknik_direktor', emre_hoca);
    perform pg_temp.esit(v ->> 'tekrar', 'true', 'aynı hoca ikinci kez tekrar');
    perform pg_temp.esit((v ->> 'kalan_can')::int, 3, 'tekrar hoca can götürmez');

    v := public.top10_tahmin_cevap(g2, 'teknik_direktor', yok_hoca);
    perform pg_temp.esit((v ->> 'kalan_can')::int, 2, 'listede olmayan hoca can götürür');

    -- Pes: skor dolan satır sayısı
    perform pg_temp.esit(public.top10_pes_et(g2), 2, 'pes edince skor 2 satır');
    select count(*), count(*) filter (where t.bulundu) into v_sayi, v_sayi2
    from public.top10_cevaplar(g2) as t (sira, oyuncu_isim, foto_url, deger, cevap_tipi, ipucu, bulundu);
    perform pg_temp.esit(v_sayi, 10, 'bitmiş hoca oyununda 10 satır açılır');
    perform pg_temp.esit(v_sayi2, 2, 'bitmiş hoca oyununda 2 satır bulundu');
end;
$$;

-- Bitiş ekranının fotoğrafsız hoca satırı
do $$
declare
    g2 constant uuid := '05500000-0000-0000-0004-000000000002';
    v_foto text;
    v_tip text;
    v_ipucu text;
    v_isim text;
begin
    perform pg_temp.kullanici('05500000-0000-0000-0000-0000000000a1');
    select c.foto_url, c.cevap_tipi, c.ipucu, c.oyuncu_isim into v_foto, v_tip, v_ipucu, v_isim
    from public.top10_cevaplar(g2) as c (sira, oyuncu_isim, foto_url, deger, cevap_tipi, ipucu, bulundu)
    where c.sira = 2;
    perform pg_temp.esit(v_foto, null::text, 'bitişte fotoğrafsız hocanın görseli boş (uygulama baş harf yuvarlağı gösterir)');
    perform pg_temp.esit(v_tip, 'teknik_direktor', 'bitişte cevap tipi');
    perform pg_temp.esit(v_ipucu, '202–203', 'bitişte satır ipucu');
    perform pg_temp.esit(v_isim, 'Fotografsiz Hoca Test055', 'bitişte hoca ismi');
end;
$$;

do $$
declare
    a constant uuid := '05500000-0000-0000-0000-0000000000a1';
    b constant uuid := '05500000-0000-0000-0000-0000000000b1';
    c constant uuid := '05500000-0000-0000-0000-0000000000c1';
    g1 constant uuid := '05500000-0000-0000-0004-000000000001';
    g3 constant uuid := '05500000-0000-0000-0004-000000000003';
    g4 constant uuid := '05500000-0000-0000-0004-000000000004';
    kulup1 constant uuid := '05500000-0000-0000-0003-000000000001';
    yok_kulup constant uuid := '05500000-0000-0000-0003-000000000011';
    v jsonb;
    v_sayi integer;
    v_metin text;
begin
    -- 3) Son 10, kulüp. Arama logo döndürür.
    select k.logo_url into v_metin from public.kulup_ara('kulup1 test055') k where k.id = kulup1;
    perform pg_temp.esit(v_metin, 'https://ornek.invalid/logo1.png', 'kulup_ara logo döndürür');

    -- B canlı: listede olmayan kulüp can götürür, ikinci kez tekrar
    perform pg_temp.kullanici(b);
    v := public.top10_tahmin_cevap(g3, 'kulup', yok_kulup);
    perform pg_temp.esit((v ->> 'kalan_can')::int, 2, 'listede olmayan kulüp can götürür');
    v := public.top10_tahmin_cevap(g3, 'kulup', yok_kulup);
    perform pg_temp.esit(v ->> 'tekrar', 'true', 'aynı kulüp ikinci kez tekrar');
    perform pg_temp.esit((v ->> 'kalan_can')::int, 2, 'tekrar kulüp can götürmez');
    v := public.top10_tahmin_cevap(g3, 'kulup', kulup1);
    perform pg_temp.esit(v -> 'siralar', '[1]'::jsonb, 'kulüp 1. satırda');
    perform pg_temp.esit(v ->> 'gorsel', 'https://ornek.invalid/logo1.png', 'kulüpte görsel logo');
end;
$$;

do $$
declare
    c constant uuid := '05500000-0000-0000-0000-0000000000c1';
    a constant uuid := '05500000-0000-0000-0000-0000000000a1';
    g3 constant uuid := '05500000-0000-0000-0004-000000000003';
    g4 constant uuid := '05500000-0000-0000-0004-000000000004';
    v jsonb;
    v_kayit record;
begin
    -- C cansız: listede olmayan kulüp can götürmez, oyun canla bitmez
    perform pg_temp.kullanici(c);
    v := public.top10_tahmin_cevap(g3, 'kulup', '05500000-0000-0000-0003-000000000011');
    perform pg_temp.esit(v -> 'kalan_can', 'null'::jsonb, 'cansız oyunda kalan can null');
    perform pg_temp.esit(v ->> 'bitti', 'false', 'cansız oyunda yanlış oyunu bitirmez');
    -- Cansız oyunda 3'ten fazla yanlış (listede olmayan test kulübü bir tane; diğer üç yanlış kayıt doğrudan eklenir)
    insert into public.top10_tahminleri (kullanici_id, oyun_id, cevap_tipi, kulup_id, oyuncu_isim, sira)
    select c, g3, 'kulup', k.id, k.isim, null
    from public.kulupler k
    where k.id in ('05500000-0000-0000-0003-000000000002', '05500000-0000-0000-0003-000000000003',
                   '05500000-0000-0000-0003-000000000004');
    v := public.top10_tahmin_cevap(g3, 'kulup', '05500000-0000-0000-0003-000000000001');
    perform pg_temp.esit(v -> 'siralar', '[1]'::jsonb, 'cansız oyunda 4 yanlıştan sonra da tahmin alınır');
    perform pg_temp.esit(v ->> 'bitti', 'false', 'cansız oyun canla bitmez');
    perform pg_temp.esit(v -> 'kalan_can', 'null'::jsonb, 'cansız oyunda can yok');

    -- 4) Eski top10_tahmin (eski uygulama), sıralama listesinde eskisi gibi
    perform pg_temp.kullanici(a);
    v := public.top10_tahmin(g4, '05500000-0000-0000-0001-000000000002');
    perform pg_temp.esit((select array_agg(k order by k) from jsonb_object_keys(v) k),
                         array['bitti', 'deger', 'dogru', 'foto_url', 'kalan_can', 'oyuncu_isim', 'sira', 'skor', 'tekrar'],
                         'eski dönüşün alanları aynı');
    perform pg_temp.esit(v ->> 'dogru', 'true', 'eski tahmin doğru');
    perform pg_temp.esit((v ->> 'sira')::int, 3, 'eski tahmin 3. sıra');
    perform pg_temp.esit(v ->> 'deger', '57 M€', 'eski tahmin değeri');
    perform pg_temp.esit(v ->> 'oyuncu_isim', 'Müller Test055', 'eski tahmin oyuncu ismi');
    perform pg_temp.esit((v ->> 'skor')::int, 1, 'eski tahmin skor');
    v := public.top10_tahmin(g4, '05500000-0000-0000-0001-000000000002');
    perform pg_temp.esit(v ->> 'tekrar', 'true', 'eski tahmin tekrar');
    perform pg_temp.esit(v -> 'sira', 'null'::jsonb, 'eski tahmin tekrarda sıra null');
    v := public.top10_tahmin(g4, '05500000-0000-0000-0001-0000000000e0');
    perform pg_temp.esit((v ->> 'sira')::int, 8, 'eski tahmin 8. sıra');
    -- Eski uygulamanın okuduğu kolonlar: oyuncu_isim ve sira
    select count(*) filter (where sira is not null) as dolu, count(*) as hepsi into v_kayit
    from public.top10_tahminleri where kullanici_id = a and oyun_id = g4;
    perform pg_temp.esit(v_kayit.dolu, 2::bigint, 'eski uygulamanın saydığı bulunan');
    perform pg_temp.esit(public.top10_pes_et(g4), 2, 'eski listede pes skoru');
end;
$$;

-- 5) Hesap silme: hesabimi_sil kullanici_id kolonu olan tabloları kendisi bulur; sıralar ve yedek tablo da temizlenir
do $$
declare
    b constant uuid := '05500000-0000-0000-0000-0000000000b1';
    v_tablolar text[];
    v_sayi integer;
    v_yedek boolean := to_regclass('public.top10_tahminleri_yedek_055') is not null;
begin
    -- hesabimi_sil'in (033) tablo listesiyle aynı sorgu
    select array_agg(c.table_name::text order by c.table_name) into v_tablolar
    from information_schema.columns c
    join information_schema.tables t
      on t.table_schema = c.table_schema and t.table_name = c.table_name and t.table_type = 'BASE TABLE'
    where c.table_schema = 'public' and c.column_name = 'kullanici_id';
    perform pg_temp.esit('top10_tahmin_siralari' = any (v_tablolar), true, 'hesabimi_sil top10_tahmin_siralari''nı bulur');
    perform pg_temp.esit('top10_tahminleri' = any (v_tablolar), true, 'hesabimi_sil top10_tahminleri''ni bulur');
    if v_yedek then
        perform pg_temp.esit('top10_tahminleri_yedek_055' = any (v_tablolar), true, 'hesabimi_sil yedek tabloyu bulur');
        -- Yedekte B'nin satırı varmış gibi
        insert into public.top10_tahminleri_yedek_055 (id, kullanici_id, oyun_id, oyuncu_id, oyuncu_isim, sira, olusturma_zamani)
        values (gen_random_uuid(), b, '05500000-0000-0000-0004-000000000004', '05500000-0000-0000-0001-000000000001',
                'Lewandowski Test055', 1, now());
    else
        raise notice '055 TEST: yedek tablo silinmiş, yedek kontrolü atlandı';
    end if;

    select count(*) into v_sayi from public.top10_tahmin_siralari where kullanici_id = b;
    perform pg_temp.esit(v_sayi > 0, true, 'silmeden önce B''nin sırası var');

    perform pg_temp.kullanici(b);
    perform public.hesabimi_sil();

    select count(*) into v_sayi from public.top10_tahmin_siralari where kullanici_id = b;
    perform pg_temp.esit(v_sayi, 0, 'hesap silinince sıralar silinir');
    select count(*) into v_sayi from public.top10_tahminleri where kullanici_id = b;
    perform pg_temp.esit(v_sayi, 0, 'hesap silinince tahminler silinir');
    if v_yedek then
        execute 'select count(*) from public.top10_tahminleri_yedek_055 where kullanici_id = $1' into v_sayi using b;
        perform pg_temp.esit(v_sayi, 0, 'hesap silinince yedek tablodaki satırlar da silinir');
    end if;
    select count(*) into v_sayi from auth.users where id = b;
    perform pg_temp.esit(v_sayi, 0, 'auth.users kaydı silinir');

    raise notice '055 TEST: hepsi geçti';
end;
$$;

rollback;
