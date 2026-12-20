-- 070 senaryo testleri: ödüllü reklam (ek süre, ek can, seri koruma).
-- 070_odullu_reklam.sql'den SONRA çalıştırılır. Kendi işleminde çalışır, sonunda ROLLBACK eder:
-- veritabanında hiçbir iz bırakmaz (anahtarlar da eski hâline döner). Supabase SQL Editor'da tek seferde
-- çalıştırılabilir. Bir kontrol tutmazsa "070 TEST: ..." hatasıyla durur; hepsi geçerse "070 TEST: hepsi geçti"
-- bildirimi görünür.
--
-- Test verisi gerçek verinin dışında kalır: kimlikler 07000000-... ile başlar, oyunlar 1990 tarihlidir. İşlem içinde
-- now() sabittir: zamanın geçmesi, başlangıç ve bitiş anları geriye alınarak taklit edilir.

begin;

create function pg_temp.esit(p_gercek anyelement, p_beklenen anyelement, p_mesaj text)
returns void language plpgsql as $$
begin
    if p_gercek is distinct from p_beklenen then
        raise exception '070 TEST: % (beklenen %, gelen %)', p_mesaj, p_beklenen, p_gercek;
    end if;
end;
$$;

create function pg_temp.kullanici(p_id uuid)
returns void language sql as $$
    select set_config('request.jwt.claim.sub', p_id::text, true);
$$;

-- Sorguyu çalıştırır; hata olursa ipucunu (hint, yoksa mesajı) döndürür, olmazsa 'tamam'
create function pg_temp.dene(p_sql text)
returns text language plpgsql as $$
declare
    v_ipucu text;
begin
    execute p_sql;
    return 'tamam';
exception when others then
    get stacked diagnostics v_ipucu = pg_exception_hint;
    return coalesce(nullif(v_ipucu, ''), sqlerrm);
end;
$$;

-- Zaman geçmiş gibi: oyunun süresi ve teklifi p_saniye geriye alınır
create function pg_temp.gecir(p_kullanici uuid, p_oyun uuid, p_saniye integer)
returns void language plpgsql as $$
begin
    update public.kullanici_oyun_gecmisi set sure_baslangic = sure_baslangic - make_interval(secs => p_saniye)
    where kullanici_id = p_kullanici and oyun_id = p_oyun and durum = 'basladi';
    update public.izgara_sureleri set baslangic = baslangic - make_interval(secs => p_saniye)
    where kullanici_id = p_kullanici and oyun_id = p_oyun;
    update public.odul_teklifleri set bitis = bitis - make_interval(secs => p_saniye)
    where kullanici_id = p_kullanici and oyun_id = p_oyun;
end;
$$;

create function pg_temp.durum(p_kullanici uuid, p_oyun uuid)
returns text language sql as $$
    select durum from public.kullanici_oyun_gecmisi where kullanici_id = p_kullanici and oyun_id = p_oyun;
$$;

create function pg_temp.carpan(p_sure integer, p_ek integer)
returns numeric language sql as $$
    select round((public.puan_hesapla('kesisim_kolay', null, null, 10, p_sure, null, null, p_ek) ->> 'sure_carpani')::numeric, 4);
$$;

-- ---------------- Test verisi ----------------
insert into auth.users (id, email) values
    ('07000000-0000-0000-0000-0000000000a1', 'test070a@ornek.invalid'),
    ('07000000-0000-0000-0000-0000000000b1', 'test070b@ornek.invalid'),
    ('07000000-0000-0000-0000-0000000000c1', 'test070c@ornek.invalid');

insert into public.oyuncular (id, isim, uyruk, transfermarkt_id)
select ('07000000-0000-0000-0001-00000000000' || i)::uuid, 'Oyuncu' || i || ' Test070', 'Spain', 'test070-o' || i
from generate_series(1, 7) i;

insert into public.gunluk_oyunlar (id, oyun_tipi, tarih, soru_verisi) values
    ('07000000-0000-0000-0004-000000000001', 'kesisim_kolay', '1990-03-01',
     '[{"kulup_a":"A"},{"kulup_a":"B"},{"kulup_a":"C"},{"kulup_a":"D"},{"kulup_a":"E"}]'),
    ('07000000-0000-0000-0004-000000000002', 'bingo', '1990-03-01',
     '{"hucreler":[{},{}],"oyuncular":[{"isim":"x"},{"isim":"y"}]}'),
    ('07000000-0000-0000-0004-000000000003', 'izgara_kolay', '1990-03-01',
     '{"satirlar":[{},{},{}],"sutunlar":[{},{},{}],"cevap_sayilari":[1,1,1,1,1,1,1,1,1]}'),
    ('07000000-0000-0000-0004-000000000004', 'top10', '1990-03-01', '{"baslik":"Test070"}');

insert into public.bingo_eslesmeleri (oyun_id, sira, hucreler) values
    ('07000000-0000-0000-0004-000000000002', 1, '{0}'), ('07000000-0000-0000-0004-000000000002', 2, '{1}');

insert into public.top10_cevaplari (oyun_id, sira, oyuncu_id, oyuncu_isim, deger, cevap_tipi)
select '07000000-0000-0000-0004-000000000004', i, ('07000000-0000-0000-0001-00000000000' || i)::uuid,
       'Oyuncu' || i || ' Test070', '1', 'oyuncu'
from generate_series(1, 2) i;

-- ---------------- Testler ----------------
do $$
declare
    a constant uuid := '07000000-0000-0000-0000-0000000000a1';
    b constant uuid := '07000000-0000-0000-0000-0000000000b1';
    c constant uuid := '07000000-0000-0000-0000-0000000000c1';
    kesisim constant uuid := '07000000-0000-0000-0004-000000000001';
    bingo constant uuid := '07000000-0000-0000-0004-000000000002';
    izgara constant uuid := '07000000-0000-0000-0004-000000000003';
    top10 constant uuid := '07000000-0000-0000-0004-000000000004';
    v_bugun date := public.bugunun_tarihi();
    v jsonb;
    v_id uuid;
    v_kayit record;
    k uuid;
begin
    -- 1) Yetkiler ve başlangıç anahtarları
    perform pg_temp.esit(has_table_privilege('authenticated', 'public.reklam_ayarlari', 'select'), true, 'ayarlar okunur');
    perform pg_temp.esit(has_table_privilege('authenticated', 'public.reklam_ayarlari', 'update'), false, 'ayarlar yazılamaz');
    perform pg_temp.esit(has_table_privilege('authenticated', 'public.odul_teklifleri', 'select'), false, 'teklifler kapalı');
    perform pg_temp.esit(has_table_privilege('authenticated', 'public.odul_teklifleri', 'insert'), false, 'teklif yazılamaz');
    perform pg_temp.esit(has_table_privilege('authenticated', 'public.seri_koruma_yenilemeleri', 'insert'), false, 'yenileme yazılamaz');
    perform pg_temp.esit(has_function_privilege('authenticated', 'public.odul_dogrula(uuid, uuid, text)', 'execute'), false, 'doğrulama uygulamaya kapalı');
    perform pg_temp.esit(has_function_privilege('anon', 'public.odul_dogrula(uuid, uuid, text)', 'execute'), false, 'doğrulama anon''a kapalı');
    perform pg_temp.esit(has_function_privilege('service_role', 'public.odul_dogrula(uuid, uuid, text)', 'execute'), true, 'doğrulama Edge Function''a açık');
    perform pg_temp.esit(has_function_privilege('authenticated', 'public.devam_teklifi_olustur(uuid, uuid)', 'execute'), false, 'teklif yardımcısı kapalı');
    perform pg_temp.esit(has_function_privilege('authenticated', 'public.sure_bitisini_yaz(uuid, uuid, timestamptz)', 'execute'), false, 'süre yardımcısı kapalı');
    perform pg_temp.esit(has_function_privilege('authenticated', 'public.puan_hesapla(text, uuid, uuid, integer, integer, timestamptz, timestamptz, integer)', 'execute'), false, 'puan hesabı kapalı');
    perform pg_temp.esit(has_function_privilege('authenticated', 'public.top10_tahmin_cevap(uuid, text, uuid, boolean)', 'execute'), true, 'Top 10 tahmini açık');
    perform pg_temp.esit(has_function_privilege('anon', 'public.bingo_hamle(uuid, integer, integer, boolean)', 'execute'), false, 'Bingo anon''a kapalı');

    -- 2) Çarpanlar: bugünkü değerler değişmez, ek sürede toplam süreye göre, 90 sn üstü 1
    perform pg_temp.esit(array[pg_temp.carpan(30, 0), pg_temp.carpan(40, 0), pg_temp.carpan(60, 0), pg_temp.carpan(90, 0)],
                         array[1.5, 1.5, 1.25, 1]::numeric[], 'ek süresiz çarpanlar');
    perform pg_temp.esit(array[pg_temp.carpan(40, 10), pg_temp.carpan(60, 15), pg_temp.carpan(90, 20)],
                         array[1.375, 1.125, 1]::numeric[], 'ek süreli çarpanlar');
    v := public.puan_hesapla('kesisim_kolay', null, null, 10, 60, now() - interval '30 seconds', now(), 0);
    perform pg_temp.esit((v ->> 'puan')::integer, 138, 'ek süresiz: 125 + hız bonusu 13');
    v := public.puan_hesapla('kesisim_kolay', null, null, 10, 60, now() - interval '50 seconds', now(), 15);
    perform pg_temp.esit((v ->> 'puan')::integer, 113, 'ek süreli: 100 × 1.125, hız bonusu yok');
    perform pg_temp.esit((v ->> 'hiz_bonusu')::integer, 0, 'ek süreli: hız bonusu 0');

    -- A: Kesişim 60 sn. B: Kesişim 40 sn. C: Kesişim süresiz.
    insert into public.kullanici_oyun_gecmisi (kullanici_id, oyun_id, oyun_tipi, tarih, skor, durum, sure_saniye, sure_baslangic, ilerleme) values
        (a, kesisim, 'kesisim_kolay', '1990-03-01', 4, 'basladi', 60, now() - interval '60 seconds', '[{"dogru":true},{"dogru":true}]'),
        (b, kesisim, 'kesisim_kolay', '1990-03-01', 0, 'basladi', 40, now() - interval '40 seconds', '[]'),
        (c, kesisim, 'kesisim_kolay', '1990-03-01', 0, 'basladi', null, null, '[]');

    -- 3) Anahtarlar kapalıyken teklif yok (ana ya da ödüllü)
    update public.reklam_ayarlari set ana_acik = false, odullu_acik = true where id = 1;
    perform pg_temp.kullanici(a);
    perform pg_temp.esit(public.devam_teklifi_ac(kesisim), null::jsonb, 'ana anahtar kapalı');
    perform pg_temp.esit(public.seri_koruma_odulu(), null::jsonb, 'ana anahtar kapalı: seri ödülü yok');
    update public.reklam_ayarlari set ana_acik = true, odullu_acik = false where id = 1;
    perform pg_temp.esit(public.devam_teklifi_ac(kesisim), null::jsonb, 'ödüllü anahtar kapalı');
    update public.reklam_ayarlari set odullu_acik = true where id = 1;

    -- 4) Süre bitmeden ya da biteli 3 sn geçmişken teklif yok; süresiz oyunda yok
    perform pg_temp.gecir(a, kesisim, -20);
    perform pg_temp.esit(public.devam_teklifi_ac(kesisim), null::jsonb, 'süre bitmeden teklif yok');
    perform pg_temp.gecir(a, kesisim, 20);
    perform pg_temp.kullanici(c);
    perform pg_temp.esit(public.devam_teklifi_ac(kesisim), null::jsonb, 'süresiz oyunda teklif yok');

    -- 5) Teklif: 30 saniye bekleme, hamle kabul edilmez, kapatma işi oyunu kapatmaz
    perform pg_temp.kullanici(a);
    v := public.devam_teklifi_ac(kesisim);
    perform pg_temp.esit(v ->> 'tur', 'ek_sure', 'teklif türü');
    perform pg_temp.esit((v ->> 'ek_saniye')::integer, 15, '60 sn oyunda +15');
    perform pg_temp.esit((v ->> 'kalan')::integer, 30, 'teklif 30 sn');
    v_id := (v ->> 'id')::uuid;
    perform pg_temp.esit(pg_temp.dene(format('select public.kesisim_cevap(%L, 2, %L)', kesisim, '07000000-0000-0000-0001-000000000001')),
                         'devam_bekliyor', 'beklerken cevap yok');
    perform pg_temp.gecir(a, kesisim, 25);
    perform public.suresi_dolan_oyunlari_kapat();
    perform pg_temp.esit(pg_temp.durum(a, kesisim), 'basladi', '25. saniyede oyun açık');

    -- 6) Doğrulama izlemeden önce geçersiz; başkasının kimliğiyle geçersiz; doğrulanmadan ödül yok
    perform pg_temp.esit(public.odul_dogrula(v_id, a, 'islem-1'), 'gecersiz', 'izleme başlamadan doğrulama');
    perform pg_temp.esit(public.odul_izleme_baslat(v_id), true, 'izleme başlar');
    perform pg_temp.esit(public.odul_izleme_baslat(v_id), false, 'izleme ikinci kez başlamaz');
    perform pg_temp.gecir(a, kesisim, 60);
    perform public.suresi_dolan_oyunlari_kapat();
    perform pg_temp.esit(pg_temp.durum(a, kesisim), 'basladi', 'reklam sürerken oyun açık');
    perform pg_temp.esit(public.odul_al(v_id) ->> 'durum', 'bekliyor', 'doğrulanmadan ödül yok');
    perform pg_temp.esit(public.odul_dogrula(v_id, b, 'islem-1'), 'gecersiz', 'başka kullanıcının teklifi');
    perform pg_temp.esit(public.odul_dogrula(v_id, a, 'islem-1'), 'yazildi', 'doğrulama yazılır');
    perform pg_temp.esit(public.odul_dogrula(v_id, a, 'islem-1'), 'zaten', 'aynı doğrulama ikinci kez');
    perform pg_temp.esit(pg_temp.dene(format('select public.kesisim_cevap(%L, 2, %L)', kesisim, '07000000-0000-0000-0001-000000000001')),
                         'devam_bekliyor', 'ödül alınmadan cevap yok');

    -- 7) Ödül: süre şimdi başlar, tekrar sorulunca yeniden başlamaz, oyun sürer
    v := public.odul_al(v_id);
    perform pg_temp.esit(v ->> 'durum', 'verildi', 'ödül verildi');
    perform pg_temp.esit((v ->> 'kalan')::integer, 15, 'kalan 15 sn');
    perform pg_temp.gecir(a, kesisim, 5);
    perform pg_temp.esit((public.odul_al(v_id) ->> 'kalan')::integer, 10, 'ikinci çağrı süreyi yenilemez');
    perform pg_temp.esit(pg_temp.dene(format('select public.kesisim_cevap(%L, 2, %L)', kesisim, '07000000-0000-0000-0001-000000000001')),
                         'tamam', 'oyun kaldığı yerden sürer');

    -- 8) İkinci kez süre bitince teklif yok; puan toplam süreyle, hız bonusu yok
    perform pg_temp.gecir(a, kesisim, 10);
    perform pg_temp.esit(public.devam_teklifi_ac(kesisim), null::jsonb, 'aynı oyunda ikinci teklif yok');
    perform public.oyunu_bitir(kesisim);
    select g.durum, g.skor, g.puan, g.puan_detay into v_kayit
    from public.kullanici_oyun_gecmisi g where g.kullanici_id = a and g.oyun_id = kesisim;
    perform pg_temp.esit(v_kayit.durum, 'tamamlandi', 'oyun bitti');
    perform pg_temp.esit(v_kayit.puan, round(v_kayit.skor / 2 * 20 * 1.125)::integer, 'puan 75 saniyelik oyun gibi');
    perform pg_temp.esit((v_kayit.puan_detay ->> 'ek_saniye')::integer, 15, 'detayda ek süre');

    -- 9) Cevap verilmeyen teklif: süresi dolunca hamle yine yok, oyun biter; geç doğrulama ödül vermez
    perform pg_temp.kullanici(b);
    v := public.devam_teklifi_ac(kesisim);
    perform pg_temp.esit((v ->> 'ek_saniye')::integer, 10, '40 sn oyunda +10');
    v_id := (v ->> 'id')::uuid;
    perform pg_temp.gecir(b, kesisim, 32);
    perform pg_temp.esit(pg_temp.dene(format('select public.kesisim_cevap(%L, 0, %L)', kesisim, '07000000-0000-0000-0001-000000000001')),
                         'devam_bekliyor', 'tolerans içinde de hamle yok');
    perform pg_temp.esit(public.odul_izleme_baslat(v_id), false, 'süresi geçmiş teklifte izleme yok');
    perform pg_temp.gecir(b, kesisim, 2);
    perform public.suresi_dolan_oyunlari_kapat();
    perform pg_temp.esit(pg_temp.durum(b, kesisim), 'tamamlandi', '30 saniye dolunca oyun biter');
    perform pg_temp.esit(public.odul_dogrula(v_id, b, 'islem-2'), 'gecersiz', 'biten oyuna ödül yok');
    perform pg_temp.esit(public.odul_al(v_id) ->> 'durum', 'bitti', 'biten oyunda teklif kapalı');

    -- 10) Bingo: cezayla biten süre. Reklam hazırsa teklif, değilse oyun biter
    insert into public.kullanici_oyun_gecmisi (kullanici_id, oyun_id, oyun_tipi, tarih, skor, durum, sure_saniye, sure_baslangic)
    select u, bingo, 'bingo', '1990-03-01', 0, 'basladi', 90, now() - interval '89 seconds' from unnest(array[a, b]) u;
    perform pg_temp.kullanici(a);
    v := public.bingo_hamle(bingo, 1, 1, true);
    perform pg_temp.esit((v ->> 'bitti')::boolean, false, 'Bingo: teklif varken bitmez');
    perform pg_temp.esit((v -> 'teklif' ->> 'ek_saniye')::integer, 20, '90 sn oyunda +20');
    perform pg_temp.esit(pg_temp.dene(format('select public.bingo_hamle(%L, 1, 0, true)', bingo)), 'devam_bekliyor', 'Bingo: beklerken hamle yok');
    perform pg_temp.kullanici(b);
    v := public.bingo_hamle(bingo, 1, 1);
    perform pg_temp.esit((v ->> 'sure_doldu')::boolean, true, 'Bingo: reklam yoksa biter');
    perform pg_temp.esit(pg_temp.durum(b, bingo), 'tamamlandi', 'Bingo: kayıt kapandı');

    -- 11) Izgara: süre ayrı tabloda. Cezayla biten süre, ödül ve puan
    foreach k in array array[a, b] loop
        insert into public.kullanici_oyun_gecmisi (kullanici_id, oyun_id, oyun_tipi, tarih, skor, durum)
        values (k, izgara, 'izgara_kolay', '1990-03-01', 0, 'basladi');
        insert into public.izgara_sureleri (kullanici_id, oyun_id, sure_saniye, baslangic)
        values (k, izgara, 60, now() - interval '59 seconds');
    end loop;
    perform pg_temp.kullanici(a);
    v := public.izgara_tahmin(izgara, '07000000-0000-0000-0001-000000000001', null, true, true);
    perform pg_temp.esit((v ->> 'bitti')::boolean, false, 'Izgara: teklif varken bitmez');
    v_id := (v -> 'teklif' ->> 'id')::uuid;
    perform pg_temp.esit(pg_temp.dene(format('select public.izgara_tahmin(%L, %L, null, true, true)', izgara, '07000000-0000-0000-0001-000000000002')),
                         'devam_bekliyor', 'Izgara: beklerken tahmin yok');
    perform public.odul_izleme_baslat(v_id);
    perform pg_temp.esit(public.odul_dogrula(v_id, a, 'islem-1'), 'gecersiz', 'kullanılmış işlem numarası');
    perform pg_temp.esit(public.odul_dogrula(v_id, a, 'islem-3'), 'yazildi', 'Izgara: doğrulama');
    perform pg_temp.esit((public.odul_al(v_id) ->> 'kalan')::integer, 15, 'Izgara: +15');
    v := public.izgara_tahmin(izgara, '07000000-0000-0000-0001-000000000002', null, true, true);
    perform pg_temp.esit((v ->> 'kalan')::integer, 13, 'Izgara: ek sürede de ceza 2 sn');
    perform public.izgara_pes_et(izgara);
    perform pg_temp.esit((select (puan_detay ->> 'ek_saniye')::integer from public.kullanici_oyun_gecmisi
                          where kullanici_id = a and oyun_id = izgara), 15, 'Izgara: detayda ek süre');
    perform pg_temp.kullanici(b);
    v := public.izgara_tahmin(izgara, '07000000-0000-0000-0001-000000000001', null, true);
    perform pg_temp.esit((v ->> 'sure_doldu')::boolean, true, 'Izgara: reklam yoksa biter');

    -- 12) Top 10: ek can. A canlı (reklam hazır), B canlı (reklam yok), C cansız
    insert into public.kullanici_oyun_gecmisi (kullanici_id, oyun_id, oyun_tipi, tarih, skor, durum, cansiz) values
        (a, top10, 'top10', '1990-03-01', 0, 'basladi', false),
        (b, top10, 'top10', '1990-03-01', 0, 'basladi', false),
        (c, top10, 'top10', '1990-03-01', 0, 'basladi', true);
    foreach k in array array[a, b, c] loop
        perform pg_temp.kullanici(k);
        perform public.top10_tahmin_cevap(top10, 'oyuncu', '07000000-0000-0000-0001-000000000003', k <> b);
        perform public.top10_tahmin_cevap(top10, 'oyuncu', '07000000-0000-0000-0001-000000000004', k <> b);
        v := public.top10_tahmin_cevap(top10, 'oyuncu', '07000000-0000-0000-0001-000000000005', k <> b);
        if k = a then
            perform pg_temp.esit(v -> 'teklif' ->> 'tur', 'ek_can', 'Top 10: ek can teklifi');
            perform pg_temp.esit((v ->> 'bitti')::boolean, false, 'Top 10: teklif varken bitmez');
            v_id := (v -> 'teklif' ->> 'id')::uuid;
        elsif k = b then
            perform pg_temp.esit((v ->> 'bitti')::boolean, true, 'Top 10: reklam yoksa biter');
        else
            perform pg_temp.esit(v -> 'teklif', 'null'::jsonb, 'Top 10: cansızda teklif yok');
        end if;
    end loop;
    perform pg_temp.kullanici(a);
    perform pg_temp.esit(pg_temp.dene(format('select public.top10_tahmin_cevap(%L, %L, %L, true)', top10, 'oyuncu', '07000000-0000-0000-0001-000000000001')),
                         'devam_bekliyor', 'Top 10: beklerken tahmin yok');
    perform public.odul_izleme_baslat(v_id);
    perform public.odul_dogrula(v_id, a, 'islem-4');
    perform pg_temp.esit(public.odul_al(v_id) ->> 'durum', 'verildi', 'Top 10: can verildi');
    v := public.top10_tahmin_cevap(top10, 'oyuncu', '07000000-0000-0000-0001-000000000001', true);
    perform pg_temp.esit((v ->> 'kalan_can')::integer, 1, 'Top 10: 1 can kaldı');
    perform pg_temp.esit((v ->> 'skor')::integer, 1, 'Top 10: doğru tahmin sayılır');
    -- Kusursuz bitişte ödül canı dursa bile bonus yok
    perform pg_temp.esit((public.puan_hesapla('top10', a, top10, 10, null, null, null) ->> 'taban')::integer, 100,
                         'Top 10: ödül canı bonusa girmez');
    v := public.top10_tahmin_cevap(top10, 'oyuncu', '07000000-0000-0000-0001-000000000006', true);
    perform pg_temp.esit((v ->> 'bitti')::boolean, true, 'Top 10: ikinci teklif yok, oyun biter');
    select g.puan, g.puan_detay into v_kayit from public.kullanici_oyun_gecmisi g where g.kullanici_id = a and g.oyun_id = top10;
    perform pg_temp.esit(v_kayit.puan, 15, 'Top 10: satır puanı normal (10 × 1.5)');
    perform pg_temp.esit((v_kayit.puan_detay ->> 'ek_can')::boolean, true, 'Top 10: detayda ek can');

    -- Cevaplanmayan ek can teklifi
    delete from public.odul_teklifleri where kullanici_id = a and oyun_id = top10;
    delete from public.top10_tahminleri where kullanici_id = a and oyun_id = top10 and oyuncu_isim = 'Oyuncu6 Test070';
    delete from public.kullanici_oyun_gecmisi where kullanici_id = a and oyun_id = top10;
    insert into public.kullanici_oyun_gecmisi (kullanici_id, oyun_id, oyun_tipi, tarih, skor, durum)
    values (a, top10, 'top10', '1990-03-01', 1, 'basladi');
    perform public.devam_teklifi_olustur(a, top10);
    perform pg_temp.gecir(a, top10, 20);
    perform public.suresi_dolan_oyunlari_kapat();
    perform pg_temp.esit(pg_temp.durum(a, top10), 'basladi', 'Top 10: 20. saniyede açık');
    perform pg_temp.gecir(a, top10, 14);
    perform public.suresi_dolan_oyunlari_kapat();
    perform pg_temp.esit(pg_temp.durum(a, top10), 'tamamlandi', 'Top 10: 30 saniye dolunca biter');

    -- 13) Seri hesabı. 2026-12-14 Pazartesi; yenileme yokken 061'deki sonuçlar aynı
    v := public.seri_hesapla(array['2026-12-14','2026-12-15','2026-12-17','2026-12-19']::date[], '2026-12-19', '{}');
    perform pg_temp.esit((v ->> 'seri')::integer, 2, 'seri: yenilemesiz 061 sonucu');
    perform pg_temp.esit((v ->> 'koruma_hazir')::boolean, false, 'seri: koruma bekliyor');
    v := public.seri_hesapla(array['2026-12-14','2026-12-15','2026-12-17']::date[], '2026-12-17', '{2026-12-17}');
    perform pg_temp.esit((v ->> 'koruma_hazir')::boolean, true, 'seri: reklamla hemen hazır');
    v := public.seri_hesapla(array['2026-12-14','2026-12-15','2026-12-17','2026-12-19']::date[], '2026-12-19', '{2026-12-17}');
    perform pg_temp.esit((v ->> 'seri')::integer, 4, 'seri: ikinci kaçırılan gün de korundu');
    perform pg_temp.esit((v ->> 'en_uzun')::integer, 4, 'seri: en uzun da aynı');
    perform pg_temp.esit((v ->> 'koruma_hazir')::boolean, false, 'seri: yenileme kullanıldı');

    -- 1–18 Aralık; 9'u ve 17'si korundu. 061 son_koruma olarak 9'unu döndürüyor, korumayı hazır sayıyordu
    v := public.seri_hesapla(array(select '2026-12-01'::date + i from generate_series(0, 17) i where i not in (8, 16)),
                             '2026-12-18', '{}');
    perform pg_temp.esit((v ->> 'seri')::integer, 16, 'seri: 8 gün arayla iki koruma');
    perform pg_temp.esit(v ->> 'son_koruma', '2026-12-17', 'seri: son koruma en yeni gündür');
    perform pg_temp.esit((v ->> 'koruma_hazir')::boolean, false, 'seri: dün kullanılan koruma hazır değil');

    -- 14) Seri koruma ödülü: sadece beklerken, bütün oyunlar birden, 7 günde bir
    insert into public.gunluk_oyunlar (id, oyun_tipi, tarih, soru_verisi)
    select ('07000000-0000-0000-0005-0000000000' || i || t.n)::uuid, t.tip, '1990-04-01'::date + i, '[]'
    from generate_series(1, 2) i, (values (1, 'kesisim_kolay'), (2, 'bonservis_kolay')) t (n, tip);
    perform pg_temp.kullanici(c);
    perform pg_temp.esit(public.seri_koruma_teklifi_ac(), null::uuid, 'seri: koruma beklemiyorken teklif yok');
    insert into public.kullanici_oyun_gecmisi (kullanici_id, oyun_id, oyun_tipi, tarih, skor, durum)
    select c, ('07000000-0000-0000-0005-0000000000' || i || t.n)::uuid, t.tip, v_bugun - (i - 1) * 2 - 1, 2, 'tamamlandi'
    from generate_series(1, 2) i, (values (1, 'kesisim_kolay'), (2, 'bonservis_kolay')) t (n, tip);
    perform pg_temp.esit((public.seri_ayrintilari() -> 'bonservis' ->> 'koruma_hazir')::boolean, false, 'seri: koruma kullanılmış');
    perform pg_temp.esit((public.seri_koruma_odulu() ->> 'kullanilabilir')::boolean, true, 'seri: hak var');
    v_id := public.seri_koruma_teklifi_ac();
    perform pg_temp.esit(public.seri_koruma_teklifi_ac(), v_id, 'seri: yarım kalan teklif yeniden kullanılır');
    perform pg_temp.esit(public.odul_al(v_id) ->> 'durum', 'bekliyor', 'seri: doğrulanmadan ödül yok');
    perform pg_temp.esit(public.odul_dogrula(v_id, c, 'islem-5'), 'yazildi', 'seri: doğrulama');
    perform pg_temp.esit(public.odul_dogrula(v_id, c, 'islem-5'), 'zaten', 'seri: aynı doğrulama');
    perform pg_temp.esit(public.odul_al(v_id) ->> 'durum', 'verildi', 'seri: ödül verildi');
    perform pg_temp.esit((public.seri_ayrintilari() -> 'kesisim' ->> 'koruma_hazir')::boolean, true, 'seri: Kesişim hazır');
    perform pg_temp.esit((public.istatistiklerim() -> 'oyunlar' -> 'bonservis' ->> 'koruma_hazir')::boolean, true, 'seri: Bonservis hazır');
    perform pg_temp.esit((public.seri_koruma_odulu() ->> 'sonraki')::date, v_bugun + 7, 'seri: sonraki hak 7 gün sonra');
    perform pg_temp.esit(public.seri_koruma_teklifi_ac(), null::uuid, 'seri: aynı hafta ikinci teklif yok');
    update public.seri_koruma_yenilemeleri set tarih = v_bugun - 6 where kullanici_id = c;
    perform pg_temp.esit((public.seri_koruma_odulu() ->> 'kullanilabilir')::boolean, false, 'seri: 6. günde hak yok');
    update public.seri_koruma_yenilemeleri set tarih = v_bugun - 7 where kullanici_id = c;
    perform pg_temp.esit((public.seri_koruma_odulu() ->> 'kullanilabilir')::boolean, true, 'seri: 7. günde hak var');

    raise notice '070 TEST: hepsi geçti';
end;
$$;

rollback;
