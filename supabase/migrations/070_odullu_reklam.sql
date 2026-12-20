-- 070: Ödüllü reklam (ek süre, ek can, seri koruma) ve reklam anahtarları
-- Supabase SQL Editor'da tek seferde çalıştırılır. Hata olursa hiçbir değişiklik uygulanmaz.
-- 069_ingilizce_dil_destegi.sql'den sonra çalıştırılır. Tekrar çalıştırılabilir.
--
-- Ürün sahibinin 20 Aralık 2026 kararları:
--   - Reklamlar sunucudaki anahtarlarla açılıp kapanır (reklam_ayarlari). Hepsi KAPALI gelir. Uygulama sadece okur.
--   - Ek süre: süreli oyunda süre bitince teklif. 40 sn → +10, 60 sn → +15, 90 sn → +20. Oyun başına bir kez.
--   - Ek can: canlı Top 10'da son can gidince teklif, +1 can. Oyun başına bir kez.
--   - Teklif 30 saniye durur ("devam bekliyor"): süre işlemez, sunucu hamle kabul etmez. Cevap gelmezse oyun biter.
--   - Ödülü telefon veremez: sadece AdMob'un sunucu doğrulaması (SSV, supabase/functions/odul-dogrula) yazar.
--   - Puan: süre çarpanı toplam süreye göre (50 sn 1.375, 75 sn 1.125, 110 sn 1), ek süreli oyunda hız bonusu yok.
--     Reklamla gelen can, kalan can bonusuna girmez.
--   - Seri koruma: reklam, kullanıcının bütün oyunlarının korumasını hemen doldurur; kullanıcı başına 7 günde bir.
--
-- SIRA: Eski uygulamayı bozmaz, en_dusuk_surum_kodu değişmez. Fonksiyonlarda sadece varsayılan değeri olan yeni
-- parametre (p_reklam_hazir) ve yeni dönüş alanları (teklif, odul) vardır; eski sürüm ikisini de kullanmaz.
--   1. PR main'e birleşir → bu dosya çalıştırılır.
--   2. Edge Function yüklenir (supabase/functions/README.md).
--   3. Reklamlı uygulama sürümü yayınlanır, gerçek ödüllü reklamla denenir.
--   4. Anahtarlar açılır: update public.reklam_ayarlari set ana_acik = true, odullu_acik = true where id = 1;
--      (Ayar değiştirmek şema değişikliği değildir; Table Editor'dan da yapılabilir.)
--
-- Bekleme nasıl çalışır: teklif açılınca sürenin başlangıcı, süre teklifin bitişinde dolacak şekilde kaydırılır (043 ve
-- 060'taki 2 saniyelik ceza ile aynı yöntem). Böylece her dakika çalışan kapatma işi, oyun_ac ve tetikleyiciler
-- beklemeyi kendiliğinden bilir. Ödül alınınca başlangıç, kalan süre ek süre kadar olacak şekilde yazılır.
--
-- Yeni tablolar (uygulamaya kapalı, reklam_ayarlari hariç):
--   reklam_ayarlari          : tek satır. ana_acik, gecis_acik, odullu_acik. Uygulama sadece okur.
--   odul_teklifleri          : her ödül teklifi. durum: acik → izleniyor → dogrulandi → kullanildi. Oyun başına bir satır.
--   seri_koruma_yenilemeleri : korumanın reklamla doldurulduğu günler.
-- Yeni fonksiyonlar:
--   devam_teklifi_ac(oyun_id)      : süre bitti, reklam hazır → teklif ya da null
--   odul_izleme_baslat(teklif_id)  : kullanıcı "Reklam izle"ye bastı. Bekleme 120 saniyeye uzar.
--   odul_al(teklif_id)             : { durum: bekliyor | verildi | bitti, kalan }. Doğrulanmış ödülü oyuna yazar.
--   seri_koruma_odulu()            : { kullanilabilir, sonraki }; ödüllü reklam kapalıysa null
--   seri_koruma_teklifi_ac()       : teklif id'si; hak yoksa ya da koruma beklemiyorsa null
--   odul_dogrula(...)              : sadece service_role (Edge Function)
-- Değişen fonksiyonlar (gövdeler son hâllerinden, değişen satırlarda "070"):
--   acik_kaydi_al (034), bingo_hamle (043), izgara_tahmin (060), top10_tahmin_cevap (069), puan_hesapla (067),
--   puan_yaz (045), suresi_dolan_oyunlari_kapat (038), oyun_ac (067), seri_hesapla / seri_oyunlar / seri_getir /
--   seri_ayrintilari (061), istatistiklerim (067)
--
-- Kontrol (çalıştırdıktan sonra): supabase/testler/070_odullu_reklam_test.sql (rollback eder, iz bırakmaz). Ayrıca:
--   select * from public.reklam_ayarlari;                                                              -> hepsi false
--   select has_function_privilege('authenticated', 'public.odul_dogrula(uuid, uuid, text)', 'execute'); -> false
--   select has_table_privilege('authenticated', 'public.reklam_ayarlari', 'update');                   -> false

begin;

-- 1) Anahtarlar. Satır varsa dokunulmaz: tekrar çalıştırma açılmış anahtarı kapatmaz.
create table if not exists public.reklam_ayarlari (
    id smallint primary key default 1 check (id = 1),
    ana_acik boolean not null default false,     -- kapalıysa hiçbir reklam isteği ve teklif yok
    gecis_acik boolean not null default false,   -- bitiş ekranından dönüşteki tam ekran reklam
    odullu_acik boolean not null default false   -- ek süre, ek can ve seri koruma teklifleri
);

alter table public.reklam_ayarlari enable row level security;
revoke all on public.reklam_ayarlari from public, anon, authenticated;
grant select on public.reklam_ayarlari to authenticated;  -- uygulama anahtarları okur, yazamaz

drop policy if exists "reklam_ayarlari_okuma" on public.reklam_ayarlari;
create policy "reklam_ayarlari_okuma" on public.reklam_ayarlari
    for select to authenticated
    using (true);

insert into public.reklam_ayarlari (id) values (1) on conflict (id) do nothing;

-- 2) Teklifler ve seri koruma yenilemeleri. kullanici_id kolonu sayesinde hesap silinince satırlar da silinir (033).
create table if not exists public.odul_teklifleri (
    id uuid primary key default gen_random_uuid(),  -- AdMob'a custom_data olarak gider
    kullanici_id uuid not null references auth.users (id) on delete cascade,
    tur text not null check (tur in ('ek_sure', 'ek_can', 'seri_koruma')),
    oyun_id uuid references public.gunluk_oyunlar (id) on delete cascade,
    ek_saniye smallint,
    durum text not null default 'acik' check (durum in ('acik', 'izleniyor', 'dogrulandi', 'kullanildi')),
    bitis timestamptz not null,                     -- bu andan sonra teklif geçersizdir, oyun biter
    islem_no text,                                  -- AdMob transaction_id
    olusturma_zamani timestamptz not null default now(),
    check ((tur = 'seri_koruma') = (oyun_id is null)),
    check ((tur = 'ek_sure') = (ek_saniye is not null))
);

-- Oyun başına tek teklif; aynı AdMob işlemi tek ödül
create unique index if not exists odul_teklifleri_oyun_idx
    on public.odul_teklifleri (kullanici_id, oyun_id) where oyun_id is not null;
create unique index if not exists odul_teklifleri_islem_idx
    on public.odul_teklifleri (islem_no) where islem_no is not null;

create table if not exists public.seri_koruma_yenilemeleri (
    kullanici_id uuid not null references auth.users (id) on delete cascade,
    tarih date not null,
    primary key (kullanici_id, tarih)
);

alter table public.odul_teklifleri enable row level security;
alter table public.seri_koruma_yenilemeleri enable row level security;
revoke all on public.odul_teklifleri from public, anon, authenticated;
revoke all on public.seri_koruma_yenilemeleri from public, anon, authenticated;

-- 3) İç yardımcılar (uygulamaya kapalı)
create or replace function public.odullu_reklam_acik()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
    select coalesce((select a.ana_acik and a.odullu_acik from public.reklam_ayarlari a where a.id = 1), false);
$$;

-- Oyunun henüz alınmamış bir teklifi varsa hamleyi reddeder. Teklifin süresine bakılmaz: süreli oyunun 3 saniyelik
-- toleransında, dolmuş bir teklifin arkasından hamle gelmesin.
create or replace function public.devam_beklemiyor_olmali(p_kullanici uuid, p_oyun_id uuid)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
    if exists (
        select 1 from public.odul_teklifleri t
        where t.kullanici_id = p_kullanici and t.oyun_id = p_oyun_id and t.durum <> 'kullanildi'
    ) then
        raise exception 'Oyun devam bekliyor' using hint = 'devam_bekliyor';
    end if;
end;
$$;

-- Süreli oyunda sürenin dolacağı anı yazar (başlangıcı kaydırır). Izgara'nın süresi ayrı tablodadır (013).
create or replace function public.sure_bitisini_yaz(p_kullanici uuid, p_oyun_id uuid, p_bitis timestamptz)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
    update public.izgara_sureleri
    set baslangic = p_bitis - make_interval(secs => sure_saniye)
    where kullanici_id = p_kullanici and oyun_id = p_oyun_id;

    update public.kullanici_oyun_gecmisi
    set sure_baslangic = p_bitis - make_interval(secs => sure_saniye)
    where kullanici_id = p_kullanici and oyun_id = p_oyun_id and durum = 'basladi' and sure_saniye is not null;
end;
$$;

-- Açık oyuna teklif açar: { id, tur, durum, ek_saniye, kalan }. Açılamıyorsa null: anahtar kapalı, oyun açık değil, bu
-- oyunda teklif daha önce çıktı, oyun süresiz ya da cansız. Sürenin / canın bittiğini çağıran kontrol eder.
create or replace function public.devam_teklifi_olustur(p_kullanici uuid, p_oyun_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    c_teklif_saniye constant integer := 30;
    v_kayit record;
    v_sure integer;
    v_tur text;
    v_ek smallint;
    v_id uuid;
begin
    if not public.odullu_reklam_acik() then
        return null;
    end if;

    select g.oyun_tipi, g.sure_saniye, g.cansiz into v_kayit
    from public.kullanici_oyun_gecmisi g
    where g.kullanici_id = p_kullanici and g.oyun_id = p_oyun_id and g.durum = 'basladi'
    for update;
    if not found then
        return null;
    end if;

    if v_kayit.oyun_tipi = 'top10' then
        if v_kayit.cansiz then
            return null;
        end if;
        v_tur := 'ek_can';
    else
        v_sure := v_kayit.sure_saniye;
        if v_kayit.oyun_tipi like 'izgara\_%' then
            select s.sure_saniye into v_sure
            from public.izgara_sureleri s
            where s.kullanici_id = p_kullanici and s.oyun_id = p_oyun_id;
        end if;
        v_tur := 'ek_sure';
        v_ek := case v_sure when 40 then 10 when 60 then 15 when 90 then 20 end;
        if v_ek is null then
            return null;
        end if;
    end if;

    insert into public.odul_teklifleri (kullanici_id, tur, oyun_id, ek_saniye, bitis)
    values (p_kullanici, v_tur, p_oyun_id, v_ek, now() + make_interval(secs => c_teklif_saniye))
    on conflict (kullanici_id, oyun_id) where oyun_id is not null do nothing
    returning id into v_id;
    if v_id is null then
        return null;
    end if;

    if v_tur = 'ek_sure' then
        perform public.sure_bitisini_yaz(p_kullanici, p_oyun_id, now() + make_interval(secs => c_teklif_saniye));
    end if;

    return jsonb_build_object('id', v_id, 'tur', v_tur, 'durum', 'acik', 'ek_saniye', v_ek, 'kalan', c_teklif_saniye);
end;
$$;

-- Kullanıcının seri korumasını reklamla doldurduğu günler
create or replace function public.seri_yenilemelerim()
returns date[]
language sql
stable
security definer
set search_path = ''
as $$
    select coalesce(array_agg(y.tarih), '{}')
    from public.seri_koruma_yenilemeleri y
    where y.kullanici_id = (select auth.uid());
$$;

revoke execute on function public.odullu_reklam_acik() from public, anon, authenticated;
revoke execute on function public.devam_beklemiyor_olmali(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.sure_bitisini_yaz(uuid, uuid, timestamptz) from public, anon, authenticated;
revoke execute on function public.devam_teklifi_olustur(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.seri_yenilemelerim() from public, anon, authenticated;

-- 4) Süre bitti: uygulama, reklam hazırsa oyunu bitirmeden önce bunu çağırır. null: oyun her zamanki gibi biter.
--    Sürenin gerçekten bittiği sunucuda kontrol edilir (telefon saati için 1 saniye pay), yoksa teklif süreyi
--    durdurmak için kullanılabilirdi. Süre biteli 3 saniyeden fazla olduysa oyun zaten bitmiş sayılır.
create or replace function public.devam_teklifi_ac(p_oyun_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_kullanici uuid := (select auth.uid());
    v_bitis timestamptz;
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    perform 1 from public.kullanici_oyun_gecmisi g
    where g.kullanici_id = v_kullanici and g.oyun_id = p_oyun_id and g.durum = 'basladi'
    for update;
    if not found then
        return null;
    end if;

    select coalesce(s.baslangic + make_interval(secs => s.sure_saniye),
                    g.sure_baslangic + make_interval(secs => g.sure_saniye)) into v_bitis
    from public.kullanici_oyun_gecmisi g
    left join public.izgara_sureleri s on s.kullanici_id = g.kullanici_id and s.oyun_id = g.oyun_id
    where g.kullanici_id = v_kullanici and g.oyun_id = p_oyun_id;

    if v_bitis is null or now() < v_bitis - interval '1 second' or now() > v_bitis + interval '3 seconds' then
        return null;
    end if;
    return public.devam_teklifi_olustur(v_kullanici, p_oyun_id);
end;
$$;

revoke execute on function public.devam_teklifi_ac(uuid) from public, anon;
grant execute on function public.devam_teklifi_ac(uuid) to authenticated;

-- 5) Kullanıcı "Reklam izle"ye bastı: bekleme, reklam ve doğrulama için uzar. false: teklifin süresi geçmiş.
create or replace function public.odul_izleme_baslat(p_teklif_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
    c_izleme_saniye constant integer := 120;
    v_kullanici uuid := (select auth.uid());
    v_teklif record;
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    update public.odul_teklifleri t
    set durum = 'izleniyor', bitis = now() + make_interval(secs => c_izleme_saniye)
    where t.id = p_teklif_id
      and t.kullanici_id = v_kullanici
      and t.durum = 'acik'
      and now() <= t.bitis
      and exists (select 1 from public.kullanici_oyun_gecmisi g
                  where g.kullanici_id = v_kullanici and g.oyun_id = t.oyun_id and g.durum = 'basladi')
    returning t.tur, t.oyun_id, t.bitis into v_teklif;
    if not found then
        return false;
    end if;

    if v_teklif.tur = 'ek_sure' then
        perform public.sure_bitisini_yaz(v_kullanici, v_teklif.oyun_id, v_teklif.bitis);
    end if;
    return true;
end;
$$;

revoke execute on function public.odul_izleme_baslat(uuid) from public, anon;
grant execute on function public.odul_izleme_baslat(uuid) to authenticated;

-- 6) AdMob doğrulaması (SSV). Sadece Edge Function çağırır; Google'ın imzası ve reklam birimi orada kontrol edilir.
--    Dönüş: 'yazildi' | 'zaten' (aynı bildirim tekrar geldi) | 'gecersiz' (teklif yok, süresi geçmiş ya da oyun bitmiş)
create or replace function public.odul_dogrula(p_teklif_id uuid, p_kullanici uuid, p_islem_no text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_teklif public.odul_teklifleri;
    v_bugun date := public.bugunun_tarihi();
begin
    if p_islem_no is null or p_islem_no = '' then
        return 'gecersiz';
    end if;

    select * into v_teklif
    from public.odul_teklifleri t
    where t.id = p_teklif_id and t.kullanici_id = p_kullanici
    for update;
    if not found then
        return 'gecersiz';
    end if;
    if v_teklif.durum in ('dogrulandi', 'kullanildi') then
        return 'zaten';
    end if;
    if v_teklif.durum <> 'izleniyor' or now() > v_teklif.bitis
       or exists (select 1 from public.odul_teklifleri t where t.islem_no = p_islem_no) then
        return 'gecersiz';
    end if;

    if v_teklif.tur = 'seri_koruma' then
        -- 7 günde bir; aynı anda gelen iki bildirim sırayla işlenir
        perform pg_advisory_xact_lock(hashtextextended('seri_koruma:' || p_kullanici::text, 0));
        if exists (select 1 from public.seri_koruma_yenilemeleri y
                   where y.kullanici_id = p_kullanici and v_bugun - y.tarih < 7) then
            return 'gecersiz';
        end if;
        insert into public.seri_koruma_yenilemeleri (kullanici_id, tarih) values (p_kullanici, v_bugun);
        update public.odul_teklifleri set durum = 'kullanildi', islem_no = p_islem_no where id = p_teklif_id;
        return 'yazildi';
    end if;

    if not exists (select 1 from public.kullanici_oyun_gecmisi g
                   where g.kullanici_id = p_kullanici and g.oyun_id = v_teklif.oyun_id and g.durum = 'basladi') then
        return 'gecersiz';
    end if;
    update public.odul_teklifleri set durum = 'dogrulandi', islem_no = p_islem_no where id = p_teklif_id;
    return 'yazildi';
end;
$$;

revoke execute on function public.odul_dogrula(uuid, uuid, text) from public, anon, authenticated;
grant execute on function public.odul_dogrula(uuid, uuid, text) to service_role;

-- 7) Uygulama reklam kapandıktan sonra en fazla 10 saniye bunu sorar.
--    { "durum": "bekliyor" } doğrulama gelmedi | { "durum": "verildi", "kalan": 15 } ödül oyuna yazıldı, süre şimdi
--    işlemeye başladı (kalan sadece ek sürede) | { "durum": "bitti" } teklif ya da oyun kapanmış
create or replace function public.odul_al(p_teklif_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_kullanici uuid := (select auth.uid());
    v_teklif public.odul_teklifleri;
    v_acik boolean;
    v_kalan integer;
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    select * into v_teklif
    from public.odul_teklifleri t
    where t.id = p_teklif_id and t.kullanici_id = v_kullanici
    for update;
    if not found then
        return jsonb_build_object('durum', 'bitti');
    end if;

    if v_teklif.tur = 'seri_koruma' then
        return jsonb_build_object('durum', case when v_teklif.durum = 'kullanildi' then 'verildi'
                                                when now() > v_teklif.bitis then 'bitti'
                                                else 'bekliyor' end);
    end if;

    select exists (select 1 from public.kullanici_oyun_gecmisi g
                   where g.kullanici_id = v_kullanici and g.oyun_id = v_teklif.oyun_id and g.durum = 'basladi')
    into v_acik;
    if not v_acik then
        return jsonb_build_object('durum', 'bitti');
    end if;

    if v_teklif.durum = 'dogrulandi' and now() <= v_teklif.bitis then
        update public.odul_teklifleri set durum = 'kullanildi' where id = p_teklif_id;
        if v_teklif.tur = 'ek_sure' then
            perform public.sure_bitisini_yaz(v_kullanici, v_teklif.oyun_id,
                                             now() + make_interval(secs => v_teklif.ek_saniye));
        end if;
        return jsonb_build_object('durum', 'verildi', 'kalan', v_teklif.ek_saniye);
    end if;

    -- Cevabı telefona ulaşmamış çağrının tekrarı: süre yeniden başlamaz, kalan süre döner
    if v_teklif.durum = 'kullanildi' then
        select greatest(0, ceil(extract(epoch from (
                   coalesce(s.baslangic + make_interval(secs => s.sure_saniye),
                            g.sure_baslangic + make_interval(secs => g.sure_saniye)) - now())))::integer)
        into v_kalan
        from public.kullanici_oyun_gecmisi g
        left join public.izgara_sureleri s on s.kullanici_id = g.kullanici_id and s.oyun_id = g.oyun_id
        where g.kullanici_id = v_kullanici and g.oyun_id = v_teklif.oyun_id and v_teklif.tur = 'ek_sure';
        return jsonb_build_object('durum', 'verildi', 'kalan', v_kalan);
    end if;

    return jsonb_build_object('durum', case when now() > v_teklif.bitis then 'bitti' else 'bekliyor' end);
end;
$$;

revoke execute on function public.odul_al(uuid) from public, anon;
grant execute on function public.odul_al(uuid) to authenticated;

-- 8) Hamle fonksiyonları: devam beklerken hamle kabul edilmez. Süreyi ya da canı bitiren hamlede, telefonda reklam
--    hazırsa (p_reklam_hazir) oyun kapanmaz, dönüşte teklif gelir. Parametre eklendiği için eski imzalar kaldırılır;
--    varsayılan değer sayesinde eski uygulamanın çağrıları aynen çalışır.
create or replace function public.acik_kaydi_al(p_kullanici uuid, p_oyun_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_kayit record;
begin
    select g.skor, g.ilerleme, g.sure_saniye, g.sure_baslangic into v_kayit
    from public.kullanici_oyun_gecmisi g
    where g.kullanici_id = p_kullanici
      and g.oyun_id = p_oyun_id
      and g.durum = 'basladi'
    for update;
    if not found then
        return null;
    end if;

    if v_kayit.sure_saniye is not null
       and now() > v_kayit.sure_baslangic + make_interval(secs => v_kayit.sure_saniye + 3) then
        update public.kullanici_oyun_gecmisi
        set durum = 'tamamlandi'
        where kullanici_id = p_kullanici and oyun_id = p_oyun_id and durum = 'basladi';
        return jsonb_build_object('skor', v_kayit.skor, 'ilerleme', v_kayit.ilerleme, 'sure_doldu', true);
    end if;

    perform public.devam_beklemiyor_olmali(p_kullanici, p_oyun_id);  -- 070

    return jsonb_build_object('skor', v_kayit.skor, 'ilerleme', v_kayit.ilerleme, 'sure_doldu', false);
end;
$$;

drop function if exists public.bingo_hamle(uuid, integer, integer);
drop function if exists public.bingo_hamle(uuid, integer, integer, boolean);
create function public.bingo_hamle(
    p_oyun_id uuid,
    p_sira integer,
    p_hucre integer default null,
    p_reklam_hazir boolean default false)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_kullanici uuid := (select auth.uid());
    v_kutu integer;
    v_deste jsonb;
    v_bitis timestamptz;
    v_hamle_sayisi integer;
    v_skor integer;
    v_oyuncu smallint;
    v_eslesme smallint[];
    v_dogru boolean;
    v_bitti boolean;
    v_kalan integer;
    v_siradaki smallint;
    v_teklif jsonb;  -- 070
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    select jsonb_array_length(soru_verisi -> 'hucreler'), soru_verisi -> 'oyuncular' into v_kutu, v_deste
    from public.gunluk_oyunlar
    where id = p_oyun_id
      and (oyun_tipi = 'bingo' or oyun_tipi like 'bingo\_%')
      and tarih <= public.bugunun_tarihi();
    if v_kutu is null then
        raise exception 'Oyun bulunamadı';
    end if;

    -- Kayıt kilitlenir: aynı anda gelen iki hamle sırayla işlenir
    select g.sure_baslangic + make_interval(secs => g.sure_saniye + 3) into v_bitis
    from public.kullanici_oyun_gecmisi g
    where g.kullanici_id = v_kullanici
      and g.oyun_id = p_oyun_id
      and g.durum = 'basladi'
    for update;
    if not found then
        raise exception 'Oyun açık değil';
    end if;

    select count(*), count(*) filter (where dogru) into v_hamle_sayisi, v_skor
    from public.bingo_hamleleri
    where kullanici_id = v_kullanici and oyun_id = p_oyun_id;

    -- Süre dolduysa (3 saniye toleransla) hamle kabul edilmez, oyun o anki skorla biter
    if v_bitis is not null and now() > v_bitis then
        update public.kullanici_oyun_gecmisi
        set skor = v_skor, durum = 'tamamlandi'
        where kullanici_id = v_kullanici and oyun_id = p_oyun_id and durum = 'basladi';

        return jsonb_build_object('dogru', false, 'hucre', null, 'skor', v_skor, 'bitti', true, 'sure_doldu', true,
                                  'siradaki', null, 'siradaki_oyuncu', null);
    end if;

    perform public.devam_beklemiyor_olmali(v_kullanici, p_oyun_id);  -- 070

    if p_sira <> v_hamle_sayisi + 1 then
        raise exception 'Sıra hatalı' using hint = 'bingo_sira';
    end if;

    v_oyuncu := public.bingo_siradaki(p_oyun_id, v_kullanici);
    select hucreler into v_eslesme from public.bingo_eslesmeleri where oyun_id = p_oyun_id and sira = v_oyuncu;
    if v_eslesme is null then
        raise exception 'Oyuncu bulunamadı';
    end if;

    if p_hucre is not null then
        if p_hucre < 0 or p_hucre >= v_kutu then
            raise exception 'Geçersiz kutu';
        end if;
        if exists (
            select 1 from public.bingo_hamleleri
            where kullanici_id = v_kullanici and oyun_id = p_oyun_id and hucre = p_hucre and dogru
        ) then
            raise exception 'Kutu dolu' using hint = 'bingo_kutu_dolu';
        end if;

        v_dogru := p_hucre::smallint = any(v_eslesme);
        if not v_dogru then
            -- Yanlış kutu: hamle sayılmaz, oyuncu sırada kalır. Süreli oyunda süreden 2 saniye düşer (043): başlangıç
            -- 2 saniye geri alınır, böylece sürenin dolduğu an, kalan süre ve hız bonusu hep birlikte kısalır.
            if v_bitis is not null then
                update public.kullanici_oyun_gecmisi
                set sure_baslangic = sure_baslangic - interval '2 seconds'
                where kullanici_id = v_kullanici and oyun_id = p_oyun_id and durum = 'basladi'
                returning greatest(0, ceil(extract(epoch from (sure_baslangic + make_interval(secs => sure_saniye) - now())))::integer)
                into v_kalan;

                -- Ceza süreyi bitirdiyse oyun o anki skorla biter
                if v_kalan = 0 then
                    -- 070: telefonda ödüllü reklam hazırsa oyun bitmez, ek süre teklifi açılır
                    if p_reklam_hazir then
                        v_teklif := public.devam_teklifi_olustur(v_kullanici, p_oyun_id);
                        if v_teklif is not null then
                            return jsonb_build_object('dogru', false, 'hucre', p_hucre, 'skor', v_skor, 'bitti', false,
                                                      'sure_doldu', false, 'kalan', 0, 'siradaki', v_oyuncu,
                                                      'siradaki_oyuncu', v_deste -> (v_oyuncu - 1), 'teklif', v_teklif);
                        end if;
                    end if;

                    update public.kullanici_oyun_gecmisi
                    set skor = v_skor, durum = 'tamamlandi'
                    where kullanici_id = v_kullanici and oyun_id = p_oyun_id and durum = 'basladi';

                    return jsonb_build_object('dogru', false, 'hucre', p_hucre, 'skor', v_skor, 'bitti', true,
                                              'sure_doldu', true, 'kalan', 0, 'siradaki', null, 'siradaki_oyuncu', null);
                end if;
            end if;
            return jsonb_build_object('dogru', false, 'hucre', p_hucre, 'skor', v_skor, 'bitti', false, 'sure_doldu', false,
                                      'kalan', v_kalan, 'siradaki', v_oyuncu, 'siradaki_oyuncu', v_deste -> (v_oyuncu - 1));
        end if;
    else
        v_dogru := false;
    end if;

    insert into public.bingo_hamleleri (kullanici_id, oyun_id, sira, oyuncu, hucre, dogru)
    values (v_kullanici, p_oyun_id, p_sira, v_oyuncu, p_hucre, v_dogru);

    v_skor := v_skor + v_dogru::integer;

    -- Kart doldu ya da kalan oyuncuların hiçbiri boş kutulara uymuyor
    v_bitti := v_skor = v_kutu or not exists (
        select 1
        from public.bingo_eslesmeleri be
        cross join lateral unnest(be.hucreler) as u(hucre)
        where be.oyun_id = p_oyun_id
          and not exists (
              select 1 from public.bingo_hamleleri bh
              where bh.kullanici_id = v_kullanici and bh.oyun_id = p_oyun_id and bh.dogru and bh.oyuncu = be.sira
          )
          and not exists (
              select 1 from public.bingo_hamleleri bh
              where bh.kullanici_id = v_kullanici and bh.oyun_id = p_oyun_id and bh.dogru and bh.hucre = u.hucre
          )
    );

    update public.kullanici_oyun_gecmisi
    set skor = v_skor,
        durum = case when v_bitti then 'tamamlandi' else durum end
    where kullanici_id = v_kullanici and oyun_id = p_oyun_id and durum = 'basladi';

    if not v_bitti then
        v_siradaki := public.bingo_siradaki(p_oyun_id, v_kullanici);
    end if;

    return jsonb_build_object('dogru', v_dogru, 'hucre', p_hucre, 'skor', v_skor, 'bitti', v_bitti, 'sure_doldu', false,
                              'siradaki', v_siradaki,
                              'siradaki_oyuncu', case when v_siradaki is null then null else v_deste -> (v_siradaki - 1) end);
end;
$$;
revoke execute on function public.bingo_hamle(uuid, integer, integer, boolean) from public, anon;
grant execute on function public.bingo_hamle(uuid, integer, integer, boolean) to authenticated;

drop function if exists public.izgara_tahmin(uuid, uuid, integer, boolean);
drop function if exists public.izgara_tahmin(uuid, uuid, integer, boolean, boolean);
create function public.izgara_tahmin(
    p_oyun_id uuid,
    p_oyuncu_id uuid,
    p_hucre integer default null,
    p_kutu_sor boolean default false,
    p_reklam_hazir boolean default false)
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
    v_teklif jsonb;      -- 070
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

    perform public.devam_beklemiyor_olmali(v_kullanici, p_oyun_id);  -- 070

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
            v_kalan := 0;
            -- 070: telefonda ödüllü reklam hazırsa oyun bitmez, ek süre teklifi açılır
            if p_reklam_hazir then
                v_teklif := public.devam_teklifi_olustur(v_kullanici, p_oyun_id);
            end if;
            if v_teklif is null then
                v_ceza_bitirdi := true;
                v_bitti := true;
            end if;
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
        'skor', v_skor, 'bitti', v_bitti, 'sure_doldu', v_ceza_bitirdi, 'kalan', v_kalan,
        'teklif', v_teklif);  -- 070
end;
$$;
revoke execute on function public.izgara_tahmin(uuid, uuid, integer, boolean, boolean) from public, anon;
grant execute on function public.izgara_tahmin(uuid, uuid, integer, boolean, boolean) to authenticated;

drop function if exists public.top10_tahmin_cevap(uuid, text, uuid);
drop function if exists public.top10_tahmin_cevap(uuid, text, uuid, boolean);
create function public.top10_tahmin_cevap(
    p_oyun_id uuid,
    p_cevap_tipi text,
    p_cevap_id uuid,
    p_reklam_hazir boolean default false)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_can integer := 3;  -- 070: reklamla gelen can varsa 4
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
    v_teklif jsonb;  -- 070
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

    -- 070: reklamla gelen can
    if exists (
        select 1 from public.odul_teklifleri t
        where t.kullanici_id = v_kullanici and t.oyun_id = p_oyun_id and t.tur = 'ek_can' and t.durum = 'kullanildi'
    ) then
        v_can := v_can + 1;
    end if;

    -- Canı bitmiş oyun (031'den önce 3'ten fazla yanlış yapılmış olabilir): tahmin alınmaz, oyun biter
    if not v_cansiz and v_yanlis >= v_can then
        -- 070: ek can teklifi sürüyorsa oyun açık kalır, tahmin reddedilir. Süresi geçtiyse aşağıda biter.
        if exists (
            select 1 from public.odul_teklifleri t
            where t.kullanici_id = v_kullanici and t.oyun_id = p_oyun_id and t.durum <> 'kullanildi' and now() <= t.bitis
        ) then
            raise exception 'Oyun devam bekliyor' using hint = 'devam_bekliyor';
        end if;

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
            'kalan_can', case when v_cansiz then null else v_can - v_yanlis end, 'bitti', false);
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
    v_bitti := v_skor >= 10 or (not v_cansiz and v_yanlis >= v_can);

    -- 070: son can gitti ve telefonda ödüllü reklam hazır: oyun bitmez, ek can teklifi açılır
    if v_bitti and v_skor < 10 and p_reklam_hazir then
        v_teklif := public.devam_teklifi_olustur(v_kullanici, p_oyun_id);
        v_bitti := v_teklif is null;
    end if;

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
        'kalan_can', case when v_cansiz then null else greatest(v_can - v_yanlis, 0) end,
        'bitti', v_bitti,
        'teklif', v_teklif);  -- 070
end;
$$;
revoke execute on function public.top10_tahmin_cevap(uuid, text, uuid, boolean) from public, anon;
grant execute on function public.top10_tahmin_cevap(uuid, text, uuid, boolean) to authenticated;

-- 9) Puan: ek süre toplam süreye eklenir. Top 10'da kalan can 3 candan sayılır, reklamla gelen can hiç girmez.
drop function if exists public.puan_hesapla(text, uuid, uuid, integer, integer, timestamptz, timestamptz);
drop function if exists public.puan_hesapla(text, uuid, uuid, integer, integer, timestamptz, timestamptz, integer);
create function public.puan_hesapla(
    p_oyun_tipi text,
    p_kullanici uuid,
    p_oyun_id uuid,
    p_skor integer,
    p_sure_saniye integer,
    p_sure_baslangic timestamptz,
    p_bitis timestamptz,
    p_ek_saniye integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
    c_can constant integer := 3;
    v_oyun text := split_part(p_oyun_tipi, '_', 1);
    v_zorluk text := split_part(p_oyun_tipi, '_', 2);
    v_skor integer := greatest(coalesce(p_skor, 0), 0);
    v_taban integer;
    v_kusursuz boolean;
    v_hiz_hakki boolean;  -- 067: hız bonusu (Kariyer'de sadece ipucusuz kusursuz bitişte)
    v_kalan_can integer;
    v_zorluk_c numeric;
    v_sure_c numeric;
    v_kalan numeric;
    v_ana integer;
    v_hiz integer := 0;
    v_ek integer := coalesce(p_ek_saniye, 0);  -- 070: reklamla alınan ek süre
    v_toplam integer := p_sure_saniye + coalesce(p_ek_saniye, 0);
begin
    -- Top 10 dışındaki oyunlar sadece süreliyse puanlanır
    if v_oyun <> 'top10' and p_sure_saniye is null then
        return jsonb_build_object('puan', null, 'sebep', 'suresiz');
    end if;

    case v_oyun
        when 'kesisim' then
            v_taban := least(v_skor / 2, 5) * 20;
            v_kusursuz := v_skor >= 10;
        when 'bonservis' then
            v_taban := least(v_skor / 2, 5) * 12;
            v_kusursuz := v_skor >= 10;
        when 'izgara' then
            v_kusursuz := v_skor >= 9;
            v_taban := least(v_skor, 9) * 10 + case when v_kusursuz then 10 else 0 end;
        when 'bingo' then
            v_kusursuz := v_skor >= 12;
            v_taban := least(v_skor, 12) * 8 + case when v_kusursuz then 4 else 0 end;
        when 'top10' then
            v_kusursuz := v_skor >= 10;
            select greatest(c_can - count(*), 0)::integer into v_kalan_can
            from public.top10_tahminleri t
            where t.kullanici_id = p_kullanici and t.oyun_id = p_oyun_id and t.sira is null;
            v_taban := least(v_skor, 10) * 10 + case when v_kusursuz then coalesce(v_kalan_can, 0) * 10 else 0 end;
        when 'kariyer' then
            -- 067: doğru başına ipucusuz 20, 1 ipucuyla 14, 2 ipucuyla 8. ilerleme tablodan okunur (kariyer_cevap son
            -- cevabı durumu kapatmadan önce yazar).
            v_kusursuz := v_skor >= 10;
            select coalesce(sum(case when (e ->> 'dogru')::boolean
                                     then case coalesce((e ->> 'ipucu')::integer, 0) when 0 then 20 when 1 then 14 else 8 end
                                     else 0 end), 0)::integer,
                   count(*) filter (where (e ->> 'dogru')::boolean) >= 5
                       and count(*) filter (where coalesce((e ->> 'ipucu')::integer, 0) > 0) = 0
            into v_taban, v_hiz_hakki
            from public.kullanici_oyun_gecmisi g
            cross join lateral jsonb_array_elements(coalesce(g.ilerleme, '[]'::jsonb)) as t (e)
            where g.kullanici_id = p_kullanici and g.oyun_id = p_oyun_id;
        else
            return jsonb_build_object('puan', null, 'sebep', 'bilinmeyen_oyun');
    end case;

    v_hiz_hakki := coalesce(v_hiz_hakki, v_kusursuz);  -- 067: diğer oyunlarda kusursuz bitiş

    v_zorluk_c := case
        when v_oyun in ('bingo', 'top10') then 1.5
        when v_zorluk = 'kolay' then 1.0
        when v_zorluk = 'orta' then 1.5
        when v_zorluk = 'zor' then 2.0
        else 1.0                                       -- eski, zorluksuz kesisim/bonservis kayıtları
    end;

    -- 070: çarpan toplam süreye göre (seçilen + ek). 40, 60 ve 90 sn'de 067'deki değerler; aradaki süreler doğrusal
    -- (50 sn 1.375, 75 sn 1.125), 90 sn'nin üstü 1 (110 sn de 1). 30 sn: eski kayıtlar.
    v_sure_c := case
        when v_toplam is null or v_toplam >= 90 then 1.0
        when v_toplam >= 60 then 1.25 - (v_toplam - 60) * 0.25 / 30
        when v_toplam > 40 then 1.5 - (v_toplam - 40) * 0.25 / 20
        else 1.5
    end;

    v_ana := round(v_taban * v_zorluk_c * v_sure_c)::integer;

    if p_sure_saniye is not null and p_sure_baslangic is not null and p_bitis is not null then
        v_kalan := least(p_sure_saniye,
                         greatest(0, p_sure_saniye - extract(epoch from (p_bitis - p_sure_baslangic))));
        -- Hız bonusu sadece kusursuz bitişte (Kariyer'de ipucusuz, 067). Ek süreli oyunda yoktur (070).
        if v_hiz_hakki and v_ek = 0 then
            v_hiz := round(v_ana * 0.2 * v_kalan / p_sure_saniye)::integer;
        end if;
    end if;

    return jsonb_build_object(
        'puan', v_ana + v_hiz,
        'taban', v_taban,
        'kusursuz', v_kusursuz,
        'zorluk_carpani', v_zorluk_c,
        'sure_carpani', v_sure_c,
        'sure', p_sure_saniye,
        'ek_saniye', nullif(v_ek, 0),  -- 070
        'kalan_saniye', floor(v_kalan),
        'hiz_bonusu', v_hiz,
        'kalan_can', v_kalan_can);
end;
$$;
revoke execute on function public.puan_hesapla(text, uuid, uuid, integer, integer, timestamptz, timestamptz, integer)
    from public, anon, authenticated;

create or replace function public.puan_yaz()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_sure integer := new.sure_saniye;
    v_baslangic timestamptz := new.sure_baslangic;
    v_odul text;     -- 070: bu oyunda alınan ödül (ek_sure, ek_can)
    v_ek smallint;
begin
    if old.durum = 'basladi' and new.durum = 'tamamlandi' then
        new.bitis_zamani := now();

        -- Cansız Top 10 (045): puan yazılmaz, liderlik tablosuna girmez
        if new.cansiz then
            new.puan_detay := jsonb_build_object('puan', null, 'sebep', 'cansiz');
            new.puan := null;
            return new;
        end if;

        -- Izgara'nın süresi ayrı tablodadır (013)
        if new.oyun_tipi like 'izgara\_%' then
            select s.sure_saniye, s.baslangic into v_sure, v_baslangic
            from public.izgara_sureleri s
            where s.kullanici_id = new.kullanici_id and s.oyun_id = new.oyun_id;
        end if;

        select t.tur, t.ek_saniye into v_odul, v_ek
        from public.odul_teklifleri t
        where t.kullanici_id = new.kullanici_id and t.oyun_id = new.oyun_id and t.durum = 'kullanildi';

        new.puan_detay := public.puan_hesapla(new.oyun_tipi, new.kullanici_id, new.oyun_id, new.skor,
                                              v_sure, v_baslangic, new.bitis_zamani, coalesce(v_ek, 0));
        if v_odul = 'ek_can' then
            new.puan_detay := new.puan_detay || jsonb_build_object('ek_can', true);
        end if;
        new.puan := (new.puan_detay ->> 'puan')::integer;
    else
        new.puan := old.puan;
        new.puan_detay := old.puan_detay;
        new.bitis_zamani := old.bitis_zamani;
    end if;
    return new;
end;
$$;

-- 10) Her dakika çalışan kapatma işi ve oyunun açılışı
create or replace function public.suresi_dolan_oyunlari_kapat()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_sayi integer;
    v_toplam integer := 0;
begin
    update public.kullanici_oyun_gecmisi g
    set durum = 'tamamlandi'
    where g.durum = 'basladi'
      and g.sure_saniye is not null
      and now() > g.sure_baslangic + make_interval(secs => g.sure_saniye + 3);
    get diagnostics v_sayi = row_count;
    v_toplam := v_toplam + v_sayi;

    update public.kullanici_oyun_gecmisi g
    set durum = 'tamamlandi'
    from public.izgara_sureleri s
    where s.kullanici_id = g.kullanici_id
      and s.oyun_id = g.oyun_id
      and g.durum = 'basladi'
      and now() > s.baslangic + make_interval(secs => s.sure_saniye + 3);
    get diagnostics v_sayi = row_count;
    v_toplam := v_toplam + v_sayi;

    -- 070: Top 10'un süresi yoktur; cevaplanmayan ek can teklifi oyunu kapatır
    update public.kullanici_oyun_gecmisi g
    set durum = 'tamamlandi'
    from public.odul_teklifleri t
    where t.kullanici_id = g.kullanici_id
      and t.oyun_id = g.oyun_id
      and t.tur = 'ek_can'
      and t.durum <> 'kullanildi'
      and g.durum = 'basladi'
      and now() > t.bitis + interval '3 seconds';
    get diagnostics v_sayi = row_count;
    return v_toplam + v_sayi;
end;
$$;

create or replace function public.oyun_ac(p_oyun_tipi text, p_sure integer default null, p_cansiz boolean default false)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_kullanici uuid := (select auth.uid());
    v_bugun date := public.bugunun_tarihi();
    v_oyun text := split_part(p_oyun_tipi, '_', 1);
    v_oyun_id uuid;
    v_soru jsonb;
    v_kayit record;
    v_durum text;
    v_yeni boolean := false;
    v_sure integer;
    v_baslangic timestamptz;
    v_kalan integer;
    v_sure_doldu boolean := false;
    v_soru_sayisi integer;
    v_siradaki smallint;
    v_gorulen smallint[];
    v_ipucu jsonb;  -- 067
    v_teklif record;  -- 070
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    if p_oyun_tipi is null or p_oyun_tipi not in ('kesisim_kolay', 'kesisim_orta', 'kesisim_zor',
                                                  'bonservis_kolay', 'bonservis_orta', 'bonservis_zor',
                                                  'izgara_kolay', 'izgara_orta', 'izgara_zor',
                                                  'bingo', 'top10',
                                                  'kariyer_kolay', 'kariyer_orta', 'kariyer_zor') then  -- 067
        raise exception 'Geçersiz oyun';
    end if;

    -- Süre seçenekleri: 40, 60, 90 sn (043). 30 sn sadece eski sürüm uygulamalar için kabul edilir. Bingo'da 30 ve 40 sn
    -- yoktur, Top 10 süresizdir. Kariyer'in süreleri Kesişim'le aynıdır (067).
    if p_sure is not null and (v_oyun = 'top10' or p_sure not in (30, 40, 60, 90)
                               or (v_oyun = 'bingo' and p_sure in (30, 40))) then
        raise exception 'Geçersiz süre';
    end if;

    -- Cansız oyun sadece Top 10'da vardır (045)
    if coalesce(p_cansiz, false) and v_oyun <> 'top10' then
        raise exception 'Geçersiz mod';
    end if;

    select g.id, g.soru_verisi into v_oyun_id, v_soru
    from public.gunluk_oyunlar g
    where g.oyun_tipi = p_oyun_tipi and g.tarih = v_bugun;
    if v_oyun_id is null then
        return jsonb_build_object('durum', 'yok', 'tarih', v_bugun);
    end if;

    -- Kayıt yoksa açılır, süreli oyunda saat aynı anda başlar. Top 10'da can seçimi (cansiz) aynı anda yazılır, sonradan
    -- değişmez; kayıt varsa p_cansiz yok sayılır. Aynı anda gelen iki istekten biri açar, diğeri o kaydı
    -- okur. Izgara'nın süresi ayrı tablodadır (013).
    if not exists (
        select 1 from public.kullanici_oyun_gecmisi
        where kullanici_id = v_kullanici and oyun_tipi = p_oyun_tipi and tarih = v_bugun
    ) then
        insert into public.kullanici_oyun_gecmisi (kullanici_id, oyun_id, oyun_tipi, tarih, skor, durum, sure_saniye, sure_baslangic,
                                                  cansiz)
        values (v_kullanici, v_oyun_id, p_oyun_tipi, v_bugun, 0, 'basladi',
                case when v_oyun <> 'izgara' then p_sure end,
                case when v_oyun <> 'izgara' and p_sure is not null then now() end,
                coalesce(p_cansiz, false))
        on conflict (kullanici_id, oyun_tipi, tarih) do nothing;
        v_yeni := found;

        if v_yeni and v_oyun = 'izgara' and p_sure is not null then
            insert into public.izgara_sureleri (kullanici_id, oyun_id, sure_saniye)
            values (v_kullanici, v_oyun_id, p_sure)
            on conflict (kullanici_id, oyun_id) do nothing;
        end if;
    end if;

    select g.skor, g.durum, g.ilerleme, g.sure_saniye, g.sure_baslangic, g.cansiz into v_kayit
    from public.kullanici_oyun_gecmisi g
    where g.kullanici_id = v_kullanici and g.oyun_tipi = p_oyun_tipi and g.tarih = v_bugun
    for update;
    v_durum := v_kayit.durum;

    if v_oyun = 'izgara' then
        select s.sure_saniye, s.baslangic into v_sure, v_baslangic
        from public.izgara_sureleri s
        where s.kullanici_id = v_kullanici and s.oyun_id = v_oyun_id;
    else
        v_sure := v_kayit.sure_saniye;
        v_baslangic := v_kayit.sure_baslangic;
    end if;
    if v_sure is not null then
        v_kalan := greatest(0, ceil(extract(epoch from (v_baslangic + make_interval(secs => v_sure) - now())))::integer);
    end if;

    -- Oyun kapalıyken süre dolmuş: kayıt o anki skorla kapatılır (skoru hamle fonksiyonları yazar, değişmez)
    if v_durum = 'basladi' and v_kalan = 0 then
        update public.kullanici_oyun_gecmisi
        set durum = 'tamamlandi'
        where kullanici_id = v_kullanici and oyun_tipi = p_oyun_tipi and tarih = v_bugun and durum = 'basladi';
        v_durum := 'tamamlandi';
        v_sure_doldu := true;
    end if;

    -- 070: bu oyunun ödül teklifi. Süreli oyunda bekleme süresi dolunca kalan süre de 0'dır ve yukarıda kapanır;
    -- Top 10'un süresi olmadığı için burada kapatılır.
    select t.id, t.tur, t.durum, t.ek_saniye, t.bitis into v_teklif
    from public.odul_teklifleri t
    where t.kullanici_id = v_kullanici and t.oyun_id = v_oyun_id;
    if v_durum = 'basladi' and v_teklif.tur = 'ek_can' and v_teklif.durum <> 'kullanildi' and now() > v_teklif.bitis then
        update public.kullanici_oyun_gecmisi
        set durum = 'tamamlandi'
        where kullanici_id = v_kullanici and oyun_tipi = p_oyun_tipi and tarih = v_bugun and durum = 'basladi';
        v_durum := 'tamamlandi';
    end if;

    if v_oyun in ('kesisim', 'bonservis', 'kariyer') then  -- 067
        v_soru_sayisi := jsonb_array_length(v_soru);
    end if;

    -- Açık oyunda henüz sırası gelmemiş soru ve oyuncu gönderilmez
    if v_durum = 'basladi' then
        if v_oyun in ('kesisim', 'bonservis', 'kariyer') then  -- 067
            -- Cevaplanmış sorular + sıradaki soru. Eski Bonservis sorularındaki sağdaki oyuncunun bedeli çıkarılır.
            select coalesce(jsonb_agg(t.e - 'oyuncu_b_bonservis' order by t.i), '[]'::jsonb) into v_soru
            from jsonb_array_elements(v_soru) with ordinality as t(e, i)
            where t.i <= jsonb_array_length(v_kayit.ilerleme) + 1;
        elsif v_oyun = 'bingo' then
            v_siradaki := public.bingo_siradaki(v_oyun_id, v_kullanici);
            select coalesce(array_agg(h.oyuncu), '{}') into v_gorulen
            from public.bingo_hamleleri h
            where h.kullanici_id = v_kullanici and h.oyun_id = v_oyun_id;

            v_soru := jsonb_set(v_soru, '{oyuncular}', (
                select coalesce(jsonb_agg(case when t.i = v_siradaki or t.i::smallint = any(v_gorulen) then t.e
                                               else 'null'::jsonb end order by t.i), '[]'::jsonb)
                from jsonb_array_elements(v_soru -> 'oyuncular') with ordinality as t(e, i)));
        end if;

        -- 067: Kariyer'de sıradaki soru için açılmış ipuçları (oyundan çıkıp dönünce yerinde kalsın)
        if v_oyun = 'kariyer' then
            select public.kariyer_ipucu_verisi(v_oyun_id, i.soru_index, i.seviye) into v_ipucu
            from public.kariyer_ipuclari i
            where i.kullanici_id = v_kullanici and i.oyun_id = v_oyun_id
              and i.soru_index = jsonb_array_length(v_kayit.ilerleme);
        end if;
    end if;

    return jsonb_build_object(
        'durum', v_durum,
        'yeni', v_yeni,
        'oyun_id', v_oyun_id,
        'tarih', v_bugun,
        'skor', v_kayit.skor,
        'ilerleme', v_kayit.ilerleme,
        'sure', v_sure,
        'kalan', v_kalan,
        'sure_doldu', v_sure_doldu,
        'soru_sayisi', v_soru_sayisi,
        'siradaki', v_siradaki,
        'soru_verisi', v_soru,
        'cansiz', v_kayit.cansiz,
        'ipucu', v_ipucu,  -- 067
        -- 070: oyun devam bekliyorsa açık teklif; alınmış ödül (ek_sure, ek_can)
        'teklif', case when v_durum = 'basladi' and v_teklif.durum <> 'kullanildi' then jsonb_build_object(
            'id', v_teklif.id, 'tur', v_teklif.tur, 'durum', v_teklif.durum, 'ek_saniye', v_teklif.ek_saniye,
            'kalan', greatest(0, ceil(extract(epoch from (v_teklif.bitis - now())))::integer)) end,
        'odul', case when v_teklif.durum = 'kullanildi' then v_teklif.tur end);
end;
$$;

-- 11) Seri koruma: doldurulduğu günden sonra yeniden kullanılabilir. Dönüş biçimleri aynıdır.
--     Düzeltme: 061, seride birden fazla korunan gün varsa son_koruma olarak en eskisini döndürüyordu; koruma dün
--     kullanılmış olsa bile hazır görünüyordu. Artık en yenisi döner.
drop function if exists public.seri_hesapla(date[], date);
drop function if exists public.seri_hesapla(date[], date, date[]);
create function public.seri_hesapla(p_gunler date[], p_bugun date, p_yenilemeler date[])
returns jsonb
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare
    v_gunler date[] := coalesce(p_gunler, '{}');
    v_gun date;
    v_seri integer := 0;
    v_son_koruma date;   -- geriye giderken en son bulunan (en eski) korunan gün
    v_en_son date;       -- 070: serideki en yeni korunan gün
    v_ilk date;
    v_simdiki integer := 0;
    v_en_uzun integer := 0;
    v_ileri_koruma date;
begin
    v_gun := case when p_bugun = any(v_gunler) then p_bugun else p_bugun - 1 end;
    loop
        if v_gun = any(v_gunler) then
            v_seri := v_seri + 1;
        elsif (v_gun - 1) = any(v_gunler) and (v_son_koruma is null or v_son_koruma - v_gun >= 7
                                                 -- 070: iki korunan günün arasında koruma reklamla doldurulmuş
                                                 or exists (select 1 from unnest(p_yenilemeler) as r
                                                            where r > v_gun and r <= v_son_koruma)) then
            v_son_koruma := v_gun;
            v_en_son := coalesce(v_en_son, v_gun);
        else
            exit;
        end if;
        v_gun := v_gun - 1;
    end loop;

    -- En uzun seri: ilk oynanan günden bugüne ileriye doğru. Kaçırılan gün, önceki ve sonraki gün oynandıysa ve son korunan
    -- günden en az 7 gün sonraysa korunur. Seri bozulunca koruma sayacı da sıfırlanır.
    select min(g) into v_ilk from unnest(v_gunler) as g where g <= p_bugun;
    if v_ilk is not null then
        v_gun := v_ilk;
        while v_gun <= p_bugun loop
            if v_gun = any(v_gunler) then
                v_simdiki := v_simdiki + 1;
                v_en_uzun := greatest(v_en_uzun, v_simdiki);
            elsif (v_gun - 1) = any(v_gunler) and (v_gun + 1) = any(v_gunler)
                  and (v_ileri_koruma is null or v_gun - v_ileri_koruma >= 7
                       or exists (select 1 from unnest(p_yenilemeler) as r  -- 070
                                  where r > v_ileri_koruma and r <= v_gun)) then
                v_ileri_koruma := v_gun;
            else
                v_simdiki := 0;
                v_ileri_koruma := null;
            end if;
            v_gun := v_gun + 1;
        end loop;
    end if;

    return jsonb_build_object(
        'seri', v_seri,
        -- Kullanıcı bugünü kaçırırsa bugün korunabilir mi
        'koruma_hazir', v_en_son is null or p_bugun - v_en_son >= 7
                        or exists (select 1 from unnest(p_yenilemeler) as r  -- 070
                                   where r > v_en_son and r <= p_bugun),
        'son_koruma', v_en_son,
        'en_uzun', greatest(v_en_uzun, v_seri));
end;
$$;
revoke execute on function public.seri_hesapla(date[], date, date[]) from public, anon, authenticated;

create or replace function public.seri_oyunlar()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
    with bugun as (
        select public.bugunun_tarihi() as gun
    ),
    oyunlar as (
        select split_part(g.oyun_tipi, '_', 1) as oyun, array_agg(distinct g.tarih) as gunler
        from public.kullanici_oyun_gecmisi g, bugun b
        where g.kullanici_id = (select auth.uid())
          and g.durum = 'tamamlandi'
          and g.tarih <= b.gun
        group by 1
    ),
    seriler as (
        select o.oyun, (public.seri_hesapla(o.gunler, b.gun, public.seri_yenilemelerim()) ->> 'seri')::integer as seri
        from oyunlar o, bugun b
    )
    select coalesce(jsonb_object_agg(oyun, seri) filter (where seri > 0), '{}'::jsonb) from seriler;
$$;

create or replace function public.seri_getir()
returns integer
language sql
stable
security definer
set search_path = ''
as $$
    select coalesce((public.seri_hesapla(array_agg(distinct g.tarih), public.bugunun_tarihi(),
                                         public.seri_yenilemelerim()) ->> 'seri')::integer, 0)
    from public.kullanici_oyun_gecmisi g
    where g.kullanici_id = (select auth.uid())
      and g.durum = 'tamamlandi'
      and g.tarih <= public.bugunun_tarihi();
$$;

create or replace function public.seri_ayrintilari()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
    with bugun as (
        select public.bugunun_tarihi() as gun
    ),
    oyunlar as (
        select split_part(g.oyun_tipi, '_', 1) as oyun, array_agg(distinct g.tarih) as gunler
        from public.kullanici_oyun_gecmisi g, bugun b
        where g.kullanici_id = (select auth.uid())
          and g.durum = 'tamamlandi'
          and g.tarih <= b.gun
        group by 1
    )
    select coalesce(jsonb_object_agg(o.oyun, public.seri_hesapla(o.gunler, b.gun, public.seri_yenilemelerim())), '{}'::jsonb)
    from oyunlar o, bugun b;
$$;

create or replace function public.istatistiklerim()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
    with bugun as (
        select public.bugunun_tarihi() as gun
    ),
    kayitlar as (
        select split_part(g.oyun_tipi, '_', 1) as oyun,
               split_part(g.oyun_tipi, '_', 2) as zorluk,
               g.tarih,
               coalesce(g.skor, 0) as skor,
               coalesce(g.puan, 0) as puan
        from public.kullanici_oyun_gecmisi g, bugun b
        where g.kullanici_id = (select auth.uid())
          and g.durum = 'tamamlandi'
          and g.tarih <= b.gun
    ),
    oyunlar as (
        select k.oyun,
               count(distinct k.tarih)::integer as gun,
               round(avg(k.skor)::numeric, 1) as ortalama,
               max(k.skor) as en_iyi,
               sum(k.puan)::bigint as puan,
               array_agg(distinct k.tarih) as gunler
        from kayitlar k
        group by k.oyun
    ),
    dagilimlar as (
        select d.oyun, jsonb_agg(jsonb_build_object('skor', d.skor, 'sayi', d.sayi) order by d.skor) as dagilim
        from (select k.oyun, k.skor, count(*)::integer as sayi from kayitlar k group by k.oyun, k.skor) d
        group by d.oyun
    ),
    zorluklar as (
        select z.oyun, jsonb_object_agg(z.zorluk, z.sayi) as zorluk
        from (
            select k.oyun, k.zorluk, count(*)::integer as sayi
            from kayitlar k
            where k.oyun in ('kesisim', 'bonservis', 'izgara', 'kariyer') and k.zorluk in ('kolay', 'orta', 'zor')  -- 067
            group by k.oyun, k.zorluk
        ) z
        group by z.oyun
    ),
    satirlar as (
        select o.oyun,
               jsonb_build_object(
                   'gun', o.gun,
                   'ortalama', o.ortalama,
                   'en_iyi', o.en_iyi,
                   'puan', o.puan,
                   'seri', s.seri -> 'seri',
                   'en_uzun', s.seri -> 'en_uzun',
                   'koruma_hazir', s.seri -> 'koruma_hazir',
                   'son_koruma', s.seri -> 'son_koruma',
                   'dagilim', coalesce(d.dagilim, '[]'::jsonb)
               ) || case when z.zorluk is null then '{}'::jsonb else jsonb_build_object('zorluk', z.zorluk) end as veri
        from oyunlar o
        cross join bugun b
        cross join lateral (select public.seri_hesapla(o.gunler, b.gun, public.seri_yenilemelerim()) as seri) s
        left join dagilimlar d on d.oyun = o.oyun
        left join zorluklar z on z.oyun = o.oyun
    )
    select jsonb_build_object(
        'genel', (
            select jsonb_build_object('oyun', count(*), 'puan', coalesce(sum(k.puan), 0), 'ilk_gun', min(k.tarih))
            from kayitlar k
        ),
        'oyunlar', coalesce((select jsonb_object_agg(r.oyun, r.veri) from satirlar r), '{}'::jsonb)
    );
$$;

-- Ödülün durumu: { kullanilabilir, sonraki }. sonraki: hak kullanıldıysa yeniden açılacağı gün. Kapalıysa null.
create or replace function public.seri_koruma_odulu()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
    v_kullanici uuid := (select auth.uid());
    v_son date;
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;
    if not public.odullu_reklam_acik() then
        return null;
    end if;
    select max(y.tarih) into v_son from public.seri_koruma_yenilemeleri y where y.kullanici_id = v_kullanici;
    if v_son is null or public.bugunun_tarihi() - v_son >= 7 then
        return jsonb_build_object('kullanilabilir', true, 'sonraki', null);
    end if;
    return jsonb_build_object('kullanilabilir', false, 'sonraki', v_son + 7);
end;
$$;

revoke execute on function public.seri_koruma_odulu() from public, anon;
grant execute on function public.seri_koruma_odulu() to authenticated;

-- Kullanıcı "Reklam izle"ye bastı: teklif açar. Doğrulama gelince koruma hemen dolar (odul_dogrula).
create or replace function public.seri_koruma_teklifi_ac()
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_kullanici uuid := (select auth.uid());
    v_id uuid;
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;
    -- Aynı anda gelen iki istek sırayla işlenir: tek açık teklif olur
    perform pg_advisory_xact_lock(hashtextextended('seri_koruma:' || v_kullanici::text, 0));

    if not coalesce((public.seri_koruma_odulu() ->> 'kullanilabilir')::boolean, false) then
        return null;
    end if;
    -- En az bir oyunun koruması dolmayı bekliyor olmalı
    if not exists (select 1 from jsonb_each(public.seri_ayrintilari()) as o
                   where not (o.value ->> 'koruma_hazir')::boolean) then
        return null;
    end if;

    -- Yarım kalmış teklif varsa o kullanılır
    update public.odul_teklifleri t
    set bitis = now() + interval '10 minutes'
    where t.kullanici_id = v_kullanici and t.tur = 'seri_koruma' and t.durum = 'izleniyor' and now() <= t.bitis
    returning t.id into v_id;
    if v_id is null then
        insert into public.odul_teklifleri (kullanici_id, tur, durum, bitis)
        values (v_kullanici, 'seri_koruma', 'izleniyor', now() + interval '10 minutes')
        returning id into v_id;
    end if;
    return v_id;
end;
$$;

revoke execute on function public.seri_koruma_teklifi_ac() from public, anon;
grant execute on function public.seri_koruma_teklifi_ac() to authenticated;

commit;

-- PostgREST yeni imzaları hemen görsün
notify pgrst, 'reload schema';
