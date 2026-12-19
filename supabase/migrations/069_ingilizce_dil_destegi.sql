-- 069: İngilizce dil desteği (dil anahtarlı metinler, profilde dil, takma ad filtresine İngilizce kelimeler)
-- Supabase SQL Editor'da tek seferde çalıştırılır. Hata olursa hiçbir değişiklik uygulanmaz.
-- 068_kariyer_oyunu_bitir.sql'den sonra çalıştırılır. Tekrar çalıştırılabilir.
--
-- Uygulama artık iki dillidir. Sunucu cümle yerine dil anahtarı ve değerlerini yazar, cümleyi uygulama kurar (biçim:
-- backend/ScoutIQ.API/Oyunlar/Metinler.cs, mobile/lib/dil/sunucu_metni.dart). Geçiş döneminde ikisi birden yazılır:
-- Türkçe cümle eski uygulama sürümleri için, *_metni alanları yeni sürüm için. Kolon başına dil (baslik_en ...) yoktur.
--
-- SIRA: Eski uygulamayı bozmaz (yeni kolonlar, fonksiyonlarda sadece ek alanlar). en_dusuk_surum_kodu değişmez.
--   1. PR main'e birleşir → bu dosya çalıştırılır. Backend'den ÖNCE: yeni backend bu kolonlara yazar, kolon yoksa gece işi
--      hata verir.
--   2. backend imajı yeniden yüklenir (backend/CLOUD_RUN.md).
--   3. Banka doldurulur (dotnet run -- --top10-banka-doldur): bütün satırlara dil anahtarları yazılır. Durumlar ve elle
--      kararlar değişmez (içerik özeti aynı kalır).
--   4. Uygulamanın yeni sürümü yayınlanır. Anahtarı olmayan eski günlerin soruları Türkçe cümleyle görünür.
--   5. Yeni sürüm yaygınlaşınca en düşük sürüm yükseltilir (zorunlu güncelleme, ayrı SQL dosyası). Ancak ondan sonra
--      backend Türkçe cümle alanlarını yazmayı bırakır.
--
-- Değişenler:
--   top10_bankasi.baslik_metni, alt_baslik_metni : başlıkların dil anahtarlı hâli (satırlarınki satirlar içinde)
--   top10_cevaplari.deger_metni                  : satır değerinin dil anahtarlı hâli. Tablolar uygulamaya kapalıdır, izin
--                                                  verilmedi; değer aşağıdaki iki fonksiyonla gelir.
--   top10_cevaplar(uuid)                         : sonuna deger_metni eklendi
--   top10_tahmin_cevap(uuid, text, uuid)         : satirlar'a deger_metni eklendi (gövde 058'dekiyle aynı)
--   profiller.dil, dil_kaydet(text), dil_getir() : kullanıcının Profilim'de seçtiği dil ('tr' / 'en'; null: seçmedi).
--                                                  Takma adı olmayan kullanıcıda takma adsız satır açılır (041'den beri olur).
--   yasakli_kelimeler                            : İngilizce küfür ve hakaretler. Türkçe liste aynen kalır; takma_ad_kaydet
--                                                  iki listeyi birlikte uygular.
--   takma_ad_kaydet(text)                        : kelime aranırken 5 rakamı da s sayılır (gövde 041'dekiyle aynı)
--
-- Kontrol (çalıştırdıktan sonra):
--   select pg_get_function_result('public.top10_cevaplar(uuid)'::regprocedure);
--     -> TABLE(sira integer, ..., bulundu boolean, deger_metni jsonb)
--   select has_function_privilege('anon', 'public.dil_kaydet(text)', 'execute');                     -> false
--   select has_function_privilege('anon', 'public.top10_cevaplar(uuid)', 'execute');                 -> false
--   select has_table_privilege('authenticated', 'public.top10_cevaplari', 'select');                 -> false
--   select count(*) from public.yasakli_kelimeler;                                                   -> öncekinden fazla
--   Bankayı doldurduktan sonra: select count(*) from public.top10_bankasi where baslik_metni is null;
--     -> sadece üreticisi olmayan (ELLE) ve son 365 günde yayınlanmış (Korunan) satırlar

begin;

-- 1) Dil anahtarlı metinler
alter table public.top10_bankasi add column if not exists baslik_metni jsonb;
alter table public.top10_bankasi add column if not exists alt_baslik_metni jsonb;
alter table public.top10_cevaplari add column if not exists deger_metni jsonb;

-- 2) Açılan cevaplar: dönen kolonlar değiştiği için fonksiyon yeniden kurulur
drop function if exists public.top10_cevaplar(uuid);

create function public.top10_cevaplar(p_oyun_id uuid)
returns table (sira integer, oyuncu_isim text, foto_url text, deger text, cevap_tipi text, ipucu text, bulundu boolean,
               deger_metni jsonb)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
    v_kullanici uuid := (select auth.uid());
    v_bitti boolean;
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    -- Gelecek tarihli oyunun cevabı dönmez (037)
    if not exists (
        select 1 from public.gunluk_oyunlar g
        where g.id = p_oyun_id and g.tarih <= public.bugunun_tarihi()
    ) then
        return;
    end if;

    select exists (
        select 1 from public.kullanici_oyun_gecmisi g
        where g.kullanici_id = v_kullanici and g.oyun_id = p_oyun_id and g.durum = 'tamamlandi'
    ) into v_bitti;

    return query
    select c.sira::integer,
           c.oyuncu_isim::text,
           coalesce(o.foto_url, h.foto_url, k.logo_url)::text,
           c.deger,
           c.cevap_tipi,
           c.satir_ipucu,
           s.sira is not null,
           c.deger_metni
    from public.top10_cevaplari c
    left join public.oyuncular o on o.id = c.oyuncu_id
    left join public.teknik_direktorler h on h.id = c.teknik_direktor_id
    left join public.kulupler k on k.id = c.kulup_id
    left join public.top10_tahmin_siralari s
           on s.kullanici_id = v_kullanici and s.oyun_id = p_oyun_id and s.sira = c.sira
    where c.oyun_id = p_oyun_id
      and (v_bitti or s.sira is not null)
    order by c.sira;
end;
$$;

revoke execute on function public.top10_cevaplar(uuid) from public, anon;
grant execute on function public.top10_cevaplar(uuid) to authenticated;

-- 3) Tahmin: doldurulan satırların değeri dil anahtarıyla da gelir
create or replace function public.top10_tahmin_cevap(p_oyun_id uuid, p_cevap_tipi text, p_cevap_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    c_can constant integer := 3;
    v_kullanici uuid := (select auth.uid());
    v_liste_tipi text;
    v_isim text;
    v_gorsel text;
    v_cevap_gorsel text;
    v_siralar smallint[];
    v_satirlar jsonb;
    v_tahmin_id uuid;
    v_skor integer;
    v_yanlis integer;
    v_bitti boolean;
    v_cansiz boolean;
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    if p_cevap_tipi is null or p_cevap_tipi not in ('oyuncu', 'teknik_direktor', 'kulup') then
        raise exception 'Geçersiz cevap tipi';
    end if;

    if p_cevap_tipi = 'oyuncu' then
        select o.isim, o.foto_url into v_isim, v_gorsel from public.oyuncular o where o.id = p_cevap_id;
        if v_isim is null then
            raise exception 'Oyuncu bulunamadı';
        end if;
    elsif p_cevap_tipi = 'teknik_direktor' then
        select h.isim, h.foto_url into v_isim, v_gorsel from public.teknik_direktorler h where h.id = p_cevap_id;
        if v_isim is null then
            raise exception 'Teknik direktör bulunamadı';
        end if;
    else
        select k.isim, k.logo_url into v_isim, v_gorsel from public.kulupler k where k.id = p_cevap_id;
        if v_isim is null then
            raise exception 'Kulüp bulunamadı';
        end if;
    end if;

    if not exists (
        select 1 from public.gunluk_oyunlar
        where id = p_oyun_id and oyun_tipi = 'top10' and tarih <= public.bugunun_tarihi()
    ) then
        raise exception 'Oyun bulunamadı';
    end if;

    -- Listenin cevap tipine uymayan tahmin (ör. hoca listesine oyuncu) tahmin sayılmaz, can götürmez
    select c.cevap_tipi into v_liste_tipi from public.top10_cevaplari c where c.oyun_id = p_oyun_id limit 1;
    if v_liste_tipi is not null and v_liste_tipi <> p_cevap_tipi then
        raise exception 'Geçersiz cevap tipi';
    end if;

    -- Kayıt kilitlenir: aynı anda gelen iki tahmin sırayla işlenir
    select cansiz into v_cansiz
    from public.kullanici_oyun_gecmisi
    where kullanici_id = v_kullanici
      and oyun_id = p_oyun_id
      and durum = 'basladi'
    for update;
    if not found then
        raise exception 'Oyun açık değil';
    end if;

    select count(*) into v_skor
    from public.top10_tahmin_siralari
    where kullanici_id = v_kullanici and oyun_id = p_oyun_id;

    select count(*) filter (where sira is null) into v_yanlis
    from public.top10_tahminleri
    where kullanici_id = v_kullanici and oyun_id = p_oyun_id;

    -- Canı bitmiş oyun (031'den önce 3'ten fazla yanlış yapılmış olabilir): tahmin alınmaz, oyun biter
    if not v_cansiz and v_yanlis >= c_can then
        update public.kullanici_oyun_gecmisi
        set skor = v_skor, durum = 'tamamlandi'
        where kullanici_id = v_kullanici and oyun_id = p_oyun_id and durum = 'basladi';

        return jsonb_build_object(
            'dogru', false, 'siralar', '[]'::jsonb, 'satirlar', '[]'::jsonb, 'tekrar', false, 'isim', v_isim,
            'gorsel', v_gorsel, 'skor', v_skor, 'kalan_can', 0, 'bitti', true);
    end if;

    -- Daha önce doğru bilinmiş ya da yanlış denenmiş cevap: tahmin sayılmaz, can gitmez
    if exists (
        select 1 from public.top10_tahminleri t
        where t.kullanici_id = v_kullanici
          and t.oyun_id = p_oyun_id
          and t.cevap_tipi = p_cevap_tipi
          and case p_cevap_tipi
                  when 'oyuncu' then t.oyuncu_isim = v_isim
                  when 'teknik_direktor' then t.teknik_direktor_id = p_cevap_id
                  else t.kulup_id = p_cevap_id
              end
    ) then
        return jsonb_build_object(
            'dogru', false, 'siralar', '[]'::jsonb, 'satirlar', '[]'::jsonb, 'tekrar', true, 'isim', v_isim,
            'gorsel', v_gorsel, 'skor', v_skor,
            'kalan_can', case when v_cansiz then null else c_can - v_yanlis end, 'bitti', false);
    end if;

    -- Listede bu cevabın henüz dolmamış bütün satırları. Oyuncuda isimle (030), hocada ve kulüpte kimlikle.
    select coalesce(array_agg(c.sira order by c.sira), '{}'),
           coalesce(jsonb_agg(jsonb_build_object('sira', c.sira, 'deger', nullif(c.deger, ''),
                                                      'deger_metni', c.deger_metni) order by c.sira), '[]'::jsonb),
           (array_agg(coalesce(o.foto_url, h.foto_url, k.logo_url) order by c.sira))[1]
    into v_siralar, v_satirlar, v_cevap_gorsel
    from public.top10_cevaplari c
    left join public.oyuncular o on o.id = c.oyuncu_id
    left join public.teknik_direktorler h on h.id = c.teknik_direktor_id
    left join public.kulupler k on k.id = c.kulup_id
    where c.oyun_id = p_oyun_id
      and c.cevap_tipi = p_cevap_tipi
      and case p_cevap_tipi
              when 'oyuncu' then o.isim = v_isim
              when 'teknik_direktor' then c.teknik_direktor_id = p_cevap_id
              else c.kulup_id = p_cevap_id
          end
      and not (p_cevap_tipi = 'oyuncu' and exists (  -- 058
          select 1 from public.yasakli_oyuncular y where y.oyuncu_id in (p_cevap_id, c.oyuncu_id)))
      and not exists (
          select 1 from public.top10_tahmin_siralari s
          where s.kullanici_id = v_kullanici and s.oyun_id = p_oyun_id and s.sira = c.sira
      );

    -- Tahmin kaydı; sira = doldurulan ilk sıra (yanlışta null)
    insert into public.top10_tahminleri (kullanici_id, oyun_id, cevap_tipi, oyuncu_id, teknik_direktor_id, kulup_id,
                                         oyuncu_isim, sira)
    values (v_kullanici, p_oyun_id, p_cevap_tipi,
            case when p_cevap_tipi = 'oyuncu' then p_cevap_id end,
            case when p_cevap_tipi = 'teknik_direktor' then p_cevap_id end,
            case when p_cevap_tipi = 'kulup' then p_cevap_id end,
            v_isim, v_siralar[1])
    returning id into v_tahmin_id;

    insert into public.top10_tahmin_siralari (kullanici_id, oyun_id, sira, tahmin_id)
    select v_kullanici, p_oyun_id, s, v_tahmin_id
    from unnest(v_siralar) as s;

    if cardinality(v_siralar) > 0 then
        v_skor := v_skor + cardinality(v_siralar);
    else
        v_yanlis := v_yanlis + 1;
    end if;
    v_bitti := v_skor >= 10 or (not v_cansiz and v_yanlis >= c_can);

    update public.kullanici_oyun_gecmisi
    set skor = v_skor,
        durum = case when v_bitti then 'tamamlandi' else durum end
    where kullanici_id = v_kullanici
      and oyun_id = p_oyun_id
      and durum = 'basladi';

    return jsonb_build_object(
        'dogru', cardinality(v_siralar) > 0,
        'siralar', to_jsonb(v_siralar),
        'satirlar', v_satirlar,
        'tekrar', false,
        'isim', v_isim,
        'gorsel', case when cardinality(v_siralar) > 0 then coalesce(v_cevap_gorsel, v_gorsel) else v_gorsel end,
        'skor', v_skor,
        'kalan_can', case when v_cansiz then null else greatest(c_can - v_yanlis, 0) end,
        'bitti', v_bitti);
end;
$$;

-- 4) Kullanıcının seçtiği dil
alter table public.profiller add column if not exists dil text check (dil in ('tr', 'en'));

create or replace function public.dil_kaydet(p_dil text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_kullanici uuid := (select auth.uid());
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;
    if p_dil is null or p_dil not in ('tr', 'en') then
        raise exception 'Geçersiz dil';
    end if;

    insert into public.profiller (kullanici_id, dil)
    values (v_kullanici, p_dil)
    on conflict (kullanici_id) do update set dil = excluded.dil;
end;
$$;

revoke execute on function public.dil_kaydet(text) from public, anon;
grant execute on function public.dil_kaydet(text) to authenticated;

-- Girişten sonra okunur: kullanıcı yeni telefonda da seçtiği dille karşılaşır. null: hiç seçmedi (telefonun dili kullanılır)
create or replace function public.dil_getir()
returns text
language sql
stable
security definer
set search_path = ''
as $$
    select p.dil from public.profiller p where p.kullanici_id = (select auth.uid());
$$;

revoke execute on function public.dil_getir() from public, anon;
grant execute on function public.dil_getir() to authenticated;

-- 5) Takma ad filtresi: İngilizce kelimeler (fuck, shit, bitch 038'de var).
--    5 harf ve üstü kelime adın içinde her yerde aranır, kısa kelime sadece _ ya da . ile ayrılmış parça olarak. Gerçek
--    adlarda geçenler bilerek yok: dick (Advocaat), kike (García), dyke, hooker, rapist (therapist), shite (Yoshiteru).
insert into public.yasakli_kelimeler (kelime) values
    ('fucker'), ('fucking'), ('fuckin'), ('fucked'), ('fuckoff'), ('fuckyou'), ('motherfuck'), ('shitty'), ('bullshit'), ('shithead'),
    ('cunt'), ('cunts'), ('twat'), ('cock'), ('cocks'), ('cocksuck'), ('dickhead'), ('prick'), ('asshole'), ('arsehole'), ('arse'),
    ('bastard'), ('wank'), ('wanker'), ('wanking'), ('tosser'), ('bellend'), ('bollocks'), ('knobhead'), ('whore'), ('slut'), ('sluts'),
    ('pussy'), ('penis'), ('vagina'), ('jizz'), ('cum'), ('tits'), ('porn'), ('porno'), ('rape'), ('paedo'), ('pedophile'), ('paedophile'),
    ('nigger'), ('nigga'), ('faggot'), ('fag'), ('tranny'), ('retard'), ('spastic'), ('paki'), ('chink'), ('gook'), ('spic'), ('wetback'),
    ('nazi'), ('hitler'), ('kkk'),
    ('fuk'), ('phuck'), ('nonce'), ('dildo'), ('coon')
on conflict do nothing;

-- Takma adı kaydeder. Gövde 041'dekiyle aynı; tek fark: 5 rakamı da s sayılır ("a55hole").
create or replace function public.takma_ad_kaydet(p_ad text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_kullanici uuid := (select auth.uid());
    v_ad text := btrim(coalesce(p_ad, ''));
    v_sade text;
    v_profil record;
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    if v_ad !~ '^[A-Za-z0-9_.ÇĞİÖŞÜçğıöşü]{3,16}$' then
        raise exception 'Takma ad 3-16 karakter olmalı; harf, rakam, _ ve . kullanılabilir'
            using hint = 'takma_ad_gecersiz';
    end if;

    -- Yasaklı kelime kontrolü: küçük harf, Türkçe harfler sadeleştirilmiş, rakamlar harfe çevrilmiş (0->o, 1->i,
    -- 3->e, 4->a, 5->s). 5 harf ve üstü kelimeler adın içinde aranır; kısa kelimeler (amk, sik, got ...) sadece _ ya da .
    -- ile ayrılmış parça olarak aranır, yoksa "Besiktas", "Gotze" gibi adlar takılırdı.
    v_sade := translate(lower(v_ad), 'çğıöşü01345' || chr(775), 'cgiosuoieas');
    if exists (
        select 1 from public.yasakli_kelimeler y
        cross join lateral (select translate(lower(y.kelime), 'çğıöşü', 'cgiosu') as k) x
        where (char_length(x.k) >= 5 and position(x.k in translate(v_sade, '_.', '')) > 0)
           or (char_length(x.k) < 5 and x.k = any (regexp_split_to_array(v_sade, '[_.]')))
    ) then
        raise exception 'Bu takma ad kullanılamaz' using hint = 'takma_ad_yasakli';
    end if;

    select p.takma_ad, p.takma_ad_degisim, p.takma_ad_kilitli into v_profil
    from public.profiller p where p.kullanici_id = v_kullanici
    for update;

    if found and v_profil.takma_ad_kilitli then
        raise exception 'Takma adını değiştiremezsin' using hint = 'takma_ad_kilitli';
    end if;

    -- Ad bildirimle sıfırlandıysa (boş) beklemeden yeni ad seçilir
    if found and v_profil.takma_ad is not null and now() < v_profil.takma_ad_degisim + interval '7 days' then
        raise exception 'Takma ad 7 günde bir değiştirilebilir' using hint = 'takma_ad_erken';
    end if;

    if exists (
        select 1 from public.takma_ad_sifirlamalari s
        where s.kullanici_id = v_kullanici
          and translate(lower(s.eski_ad), U&'\0131\0307', 'i') = translate(lower(v_ad), U&'\0131\0307', 'i')
    ) then
        raise exception 'Bu ad bildirildiği için kullanılamaz' using hint = 'takma_ad_sifirlanmis';
    end if;

    begin
        insert into public.profiller (kullanici_id, takma_ad)
        values (v_kullanici, v_ad)
        on conflict (kullanici_id) do update
            set takma_ad = excluded.takma_ad, takma_ad_degisim = now(), takma_ad_sifirlandi = null;
    exception when unique_violation then
        raise exception 'Bu takma ad alınmış' using hint = 'takma_ad_alinmis';
    end;

    return v_ad;
end;
$$;

revoke execute on function public.takma_ad_kaydet(text) from public, anon;
grant execute on function public.takma_ad_kaydet(text) to authenticated;

commit;
