-- 071: Reklam yerleşimi ayarları, ödül kayıtlarının 30 günde silinmesi, hesap silinince bildirimlerin anonimleşmesi
-- Supabase SQL Editor'da tek seferde çalıştırılır. Hata olursa hiçbir değişiklik uygulanmaz.
-- 070_odullu_reklam.sql'den sonra çalıştırılır. Tekrar çalıştırılabilir (değiştirilmiş ayarları geri almaz).
--
-- SIRA: Eski uygulamayı bozmaz, en_dusuk_surum_kodu değişmez. Ana reklam anahtarı kapalı kalır.
--
-- Ürün sahibinin 20 Aralık 2026 kararları:
--   1. reklam_ayarlari: geçiş reklamı (tam ekran) ve ödüllü reklam anahtarları AÇIK gelir, ana anahtar KAPALI kalır.
--      Ana anahtar kapalıyken ikisi de etkisizdir; reklamlar tek hamleyle açılır:
--        update public.reklam_ayarlari set ana_acik = true where id = 1;
--      Yeni ayarlar: gecis_araligi (2 oyunda bir), gecis_gunluk_sinir (günde 3), gecis_muafiyet_gun (ilk 3 gün yok),
--      kisisel_acik (kişiselleştirilmiş reklam; şimdilik KAPALI: bütün ülkelerde kişiselleştirilmemiş istenir).
--      kisisel_acik bütün ülkeleri birden açar, gizlilik metni ise Türkiye'de kişiselleştirilmemiş reklam sözü verir:
--      Türkiye'yi ayıran uygulama sürümü çıkmadan AÇILMAZ.
--      Yeni kolonlar uygulamaya okunur: uygulama reklam sıklığını telefonda bu değerlerle hesaplar.
--   2. Ödül teklifleri (AdMob doğrulama kaydı) 30 gün sonra silinir. Her gece çalışan iş siler. Kullanılmış ödülün
--      puana etkisi kullanici_oyun_gecmisi.puan_detay'da, seri koruma hakkı seri_koruma_yenilemeleri'nde durur.
--   3. Hesap silinince kullanıcının gönderdiği eksik oyuncu / hatalı liste bildirimleri ve takma ad bildirimleri
--      silinmez, kullanıcıdan koparılır (kullanici_id boş olur). Bunu yabancı anahtar yapar (on delete set null):
--      hesap Supabase panelinden silinse de çalışır. Kullanıcının adı hakkındaki bildirimler eskisi gibi silinir.
--
-- Değişen fonksiyon: hesabimi_sil (033). Bildirim tablolarını atlar.
--
-- Kontrol (çalıştırdıktan sonra): supabase/testler/071_reklam_yerlesimi_test.sql (rollback eder, iz bırakmaz). Ayrıca:
--   select * from public.reklam_ayarlari;  -> ana_acik false, gecis_acik ve odullu_acik true, 2, 3, 3, kisisel_acik false
--   select jobname, schedule from cron.job where jobname = 'odul-kayitlarini-sil';  -> bir satır

begin;

-- 1) Ayarlar. Anahtarlar sadece ilk çalıştırmada açılır: sonradan kapatılmış anahtar geri açılmasın.
do $$
begin
    if not exists (
        select 1 from information_schema.columns
        where table_schema = 'public' and table_name = 'reklam_ayarlari' and column_name = 'gecis_araligi'
    ) then
        alter table public.reklam_ayarlari
            alter column gecis_acik set default true,
            alter column odullu_acik set default true,
            add column gecis_araligi smallint not null default 2 check (gecis_araligi >= 1),
            add column gecis_gunluk_sinir smallint not null default 3 check (gecis_gunluk_sinir >= 0),
            add column gecis_muafiyet_gun smallint not null default 3 check (gecis_muafiyet_gun >= 0),
            add column kisisel_acik boolean not null default false;
        update public.reklam_ayarlari set gecis_acik = true, odullu_acik = true where id = 1;
    end if;
end;
$$;

-- 2) 30 günden eski ödül teklifleri her gece silinir
create or replace function public.odul_kayitlarini_sil()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_sayi integer;
begin
    delete from public.odul_teklifleri where olusturma_zamani < now() - interval '30 days';
    get diagnostics v_sayi = row_count;
    return v_sayi;
end;
$$;

revoke execute on function public.odul_kayitlarini_sil() from public, anon, authenticated;

-- 01.30 UTC = 04.30 Türkiye
select cron.schedule('odul-kayitlarini-sil', '30 1 * * *', 'select public.odul_kayitlarini_sil()');

-- 3) Bildirimler: hesap silinince satır kalır, kullanici_id boşalır
alter table public.cevap_bildirimleri alter column kullanici_id drop not null;
alter table public.cevap_bildirimleri drop constraint if exists cevap_bildirimleri_kullanici_id_fkey;
alter table public.cevap_bildirimleri
    add constraint cevap_bildirimleri_kullanici_id_fkey
    foreign key (kullanici_id) references auth.users (id) on delete set null;

-- takma_ad_bildirimleri'nde bildiren birincil anahtarın parçasıydı, boş olamazdı. Aynı kişinin aynı adı bir kez
-- bildirmesi artık tekil indeksle korunur (takma_ad_bildir'in "on conflict"i bu indeksi kullanır). Bildireni silinmiş
-- satır sayılmaya devam eder.
do $$
begin
    if not exists (
        select 1 from information_schema.columns
        where table_schema = 'public' and table_name = 'takma_ad_bildirimleri' and column_name = 'id'
    ) then
        alter table public.takma_ad_bildirimleri drop constraint takma_ad_bildirimleri_pkey;
        alter table public.takma_ad_bildirimleri alter column kullanici_id drop not null;
        alter table public.takma_ad_bildirimleri add column id bigint generated always as identity primary key;
    end if;
end;
$$;

create unique index if not exists takma_ad_bildirimleri_tekil
    on public.takma_ad_bildirimleri (kullanici_id, bildirilen_id, takma_ad);

-- Panelden silinmiş hesaplardan kalan kimlikler (bu kolonda yabancı anahtar yoktu)
update public.takma_ad_bildirimleri b set kullanici_id = null
where b.kullanici_id is not null and not exists (select 1 from auth.users u where u.id = b.kullanici_id);

alter table public.takma_ad_bildirimleri drop constraint if exists takma_ad_bildirimleri_kullanici_id_fkey;
alter table public.takma_ad_bildirimleri
    add constraint takma_ad_bildirimleri_kullanici_id_fkey
    foreign key (kullanici_id) references auth.users (id) on delete set null;

-- Kullanıcının kendi hesabını siler. 033'teki gövde; değişen satır "071".
create or replace function public.hesabimi_sil()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_kullanici uuid := (select auth.uid());
    v_tablo record;
    v_sayi integer;
    v_toplam integer := 0;
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    for v_tablo in
        select c.table_name
        from information_schema.columns c
        join information_schema.tables t
          on t.table_schema = c.table_schema and t.table_name = c.table_name and t.table_type = 'BASE TABLE'
        where c.table_schema = 'public' and c.column_name = 'kullanici_id'
          -- 071: bildirimler kalır; auth.users satırı silinince kullanici_id'leri boşalır
          and c.table_name not in ('cevap_bildirimleri', 'takma_ad_bildirimleri')
        order by c.table_name
    loop
        execute format('delete from public.%I where kullanici_id = $1', v_tablo.table_name) using v_kullanici;
        get diagnostics v_sayi = row_count;
        v_toplam := v_toplam + v_sayi;
    end loop;

    delete from auth.users where id = v_kullanici;

    return v_toplam;
end;
$$;

revoke execute on function public.hesabimi_sil() from public, anon;
grant execute on function public.hesabimi_sil() to authenticated;

commit;
