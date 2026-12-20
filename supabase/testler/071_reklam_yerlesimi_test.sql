-- 071 senaryo testleri: reklam ayarları, ödül kayıtlarının silinmesi, hesap silinince bildirimlerin anonimleşmesi.
-- 071_reklam_yerlesimi.sql'den SONRA çalıştırılır. Kendi işleminde çalışır, sonunda ROLLBACK eder: iz bırakmaz.
-- Bir kontrol tutmazsa "071 TEST: ..." hatasıyla durur; hepsi geçerse "071 TEST: hepsi geçti" bildirimi görünür.
--
-- Test verisi gerçek verinin dışında kalır: kimlikler 07100000-... ile başlar, oyunlar 1990 tarihlidir.

begin;

create function pg_temp.esit(p_gercek anyelement, p_beklenen anyelement, p_mesaj text)
returns void language plpgsql as $$
begin
    if p_gercek is distinct from p_beklenen then
        raise exception '071 TEST: % (beklenen %, gelen %)', p_mesaj, p_beklenen, p_gercek;
    end if;
end;
$$;

create function pg_temp.kullanici(p_id uuid)
returns void language sql as $$
    select set_config('request.jwt.claim.sub', p_id::text, true);
$$;

-- d: adı bildirilen; a, b, c: bildirenler
insert into auth.users (id, email)
select ('07100000-0000-0000-0000-0000000000' || k)::uuid, 'test071' || k || '@ornek.invalid'
from unnest(array['a1', 'b1', 'c1', 'd1']) k;

insert into public.gunluk_oyunlar (id, oyun_tipi, tarih, soru_verisi)
select ('07100000-0000-0000-0004-00000000000' || i)::uuid, 'top10', '1990-05-01'::date + i, '{"baslik":"Test071"}'
from generate_series(1, 3) i;

-- Takma ad bildirebilmek için 3 farklı gün bitmiş oyun
insert into public.kullanici_oyun_gecmisi (kullanici_id, oyun_id, oyun_tipi, tarih, skor, durum)
select u.id, o.id, 'top10', o.tarih, 1, 'tamamlandi'
from auth.users u cross join public.gunluk_oyunlar o
where u.id::text like '07100000-%' and o.id::text like '07100000-%';

insert into public.profiller (kullanici_id, takma_ad, takma_ad_degisim)
values ('07100000-0000-0000-0000-0000000000d1', 'Test071Ad', now() - interval '1 day');

do $$
declare
    a constant uuid := '07100000-0000-0000-0000-0000000000a1';
    b constant uuid := '07100000-0000-0000-0000-0000000000b1';
    c constant uuid := '07100000-0000-0000-0000-0000000000c1';
    d constant uuid := '07100000-0000-0000-0000-0000000000d1';
    oyun constant uuid := '07100000-0000-0000-0004-000000000001';
    v_ayar record;
    v_kayit record;
begin
    -- 1) Ayarlar: uygulama okur, yazamaz; varsayılanlar
    perform pg_temp.esit(has_column_privilege('authenticated', 'public.reklam_ayarlari', 'gecis_araligi', 'select'), true, 'yeni ayar okunur');
    perform pg_temp.esit(has_column_privilege('authenticated', 'public.reklam_ayarlari', 'kisisel_acik', 'update'), false, 'yeni ayar yazılamaz');
    delete from public.reklam_ayarlari;
    insert into public.reklam_ayarlari (id) values (1);
    select * into v_ayar from public.reklam_ayarlari where id = 1;
    perform pg_temp.esit(array[v_ayar.ana_acik, v_ayar.gecis_acik, v_ayar.odullu_acik, v_ayar.kisisel_acik],
                         array[false, true, true, false], 'anahtarların başlangıcı');
    perform pg_temp.esit(array[v_ayar.gecis_araligi, v_ayar.gecis_gunluk_sinir, v_ayar.gecis_muafiyet_gun]::integer[],
                         array[2, 3, 3], 'sıklık ayarlarının başlangıcı');
    perform pg_temp.esit(public.odullu_reklam_acik(), false, 'ana anahtar kapalıyken ödüllü reklam kapalı');

    -- 2) Ödül kayıtları: 30 günden eskisi silinir, yenisi kalır; uygulama çağıramaz
    perform pg_temp.esit(has_function_privilege('authenticated', 'public.odul_kayitlarini_sil()', 'execute'), false, 'silme uygulamaya kapalı');
    insert into public.odul_teklifleri (kullanici_id, tur, durum, bitis, islem_no, olusturma_zamani) values
        (a, 'seri_koruma', 'kullanildi', now(), 'test071-eski', now() - interval '31 days'),
        (a, 'seri_koruma', 'kullanildi', now(), 'test071-yeni', now() - interval '29 days');
    insert into public.seri_koruma_yenilemeleri (kullanici_id, tarih) values (a, '1990-05-01');
    perform public.odul_kayitlarini_sil();
    perform pg_temp.esit((select string_agg(islem_no, ',') from public.odul_teklifleri where kullanici_id = a),
                         'test071-yeni', '30 günden eski kayıt silinir');
    perform pg_temp.esit((select count(*)::integer from public.seri_koruma_yenilemeleri where kullanici_id = a), 1,
                         'seri koruma hakkı silinmez');

    -- 3) Hesap silinince bildirimler kalır, kime ait olduğu silinir
    perform pg_temp.kullanici(a);
    perform public.cevap_bildir(oyun, null, null, 'Eksik Oyuncu', 'notum');
    perform public.takma_ad_bildir(d);
    perform public.takma_ad_bildir(d);
    perform pg_temp.esit((select count(*)::integer from public.takma_ad_bildirimleri where bildirilen_id = d), 1,
                         'aynı kişi aynı adı bir kez bildirir');
    perform public.hesabimi_sil();
    perform pg_temp.esit(exists (select 1 from auth.users where id = a), false, 'hesap silindi');
    perform pg_temp.esit((select count(*)::integer from public.kullanici_oyun_gecmisi where kullanici_id = a), 0, 'oyunlar silindi');
    perform pg_temp.esit((select count(*)::integer from public.odul_teklifleri where kullanici_id = a), 0, 'ödül kayıtları silindi');
    select * into v_kayit from public.cevap_bildirimleri where oyun_id = oyun;
    perform pg_temp.esit(v_kayit.serbest_metin, 'Eksik Oyuncu', 'bildirimin içeriği kalır');
    perform pg_temp.esit(v_kayit.kullanici_id, null::uuid, 'bildirim kullanıcıdan koptu');
    perform pg_temp.esit((select count(*)::integer from public.takma_ad_bildirimleri
                          where bildirilen_id = d and kullanici_id is null), 1, 'takma ad bildirimi kullanıcıdan koptu');

    -- Aynı içerikli iki sahipsiz bildirim birbirini engellemez
    perform pg_temp.kullanici(b);
    perform public.cevap_bildir(oyun, null, null, 'Eksik Oyuncu', null);
    perform public.takma_ad_bildir(d);
    -- Hesap Supabase panelinden silinirse de (hesabimi_sil çalışmadan) bildirimler kopar
    delete from auth.users where id = b;
    perform pg_temp.esit((select count(*)::integer from public.cevap_bildirimleri
                          where oyun_id = oyun and kullanici_id is null), 2, 'iki sahipsiz bildirim');

    -- 4) Bildireni silinmiş bildirimler sayılmaya devam eder: üçüncü kişi adı sıfırlar
    perform pg_temp.esit((select takma_ad from public.profiller where kullanici_id = d), 'Test071Ad', 'iki bildirimde ad durur');
    perform pg_temp.kullanici(c);
    perform public.takma_ad_bildir(d);
    perform pg_temp.esit((select takma_ad from public.profiller where kullanici_id = d), null::text, 'üçüncü bildirimde ad sıfırlanır');

    -- 5) Adı bildirilen hesabını silerse hakkındaki bildirimler silinir
    perform pg_temp.kullanici(d);
    perform public.hesabimi_sil();
    perform pg_temp.esit((select count(*)::integer from public.takma_ad_bildirimleri where bildirilen_id = d), 0,
                         'hakkındaki bildirimler silinir');

    raise notice '071 TEST: hepsi geçti';
end;
$$;

rollback;
