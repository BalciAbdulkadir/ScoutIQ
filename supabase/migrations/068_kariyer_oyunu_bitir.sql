-- 068: oyunu_bitir FL Kariyer kayıtlarını da kapatır
-- Supabase SQL Editor'da tek seferde çalıştırılır. Hata olursa hiçbir değişiklik uygulanmaz. Tekrar çalıştırılabilir.
--
-- SIRA: Eski uygulamayı bozmaz (imza, izinler ve dönüş aynı; sadece Kariyer oyun tipleri eklenir).
--   067'den sonra, Kariyer'li uygulama sürümü (Adım 3) Play'e çıkmadan önce çalıştırılır.
--
-- Neden: Süre dolunca uygulama oyunu oyunu_bitir ile kapatır (Kesişim ve Bonservis gibi Kariyer de). 034'teki tanım
-- sadece kesisim% ve bonservis% kayıtlarını kapatıyordu; Kariyer kaydı 'basladi' kalınca bitiş ekranında puan ve kıyas
-- gelmiyordu (kayıt bir sonraki cevap / oyun_ac çağrısında acik_kaydi_al ile kapanırdı). Gövde 034 ile aynı, sadece
-- oyun tipi koşuluna kariyer\_% eklendi.
--
-- Kontrol:
--   select pg_get_functiondef('public.oyunu_bitir(uuid)'::regprocedure) like '%kariyer%';   -> true

begin;

-- Oyunu o anki skorla bitirir (Kesişim, Bonservis ve Kariyer; süre dolunca uygulama çağırır). Skor ve ilerleme değişmez.
-- Kayıt zaten kapalıysa bir şey yapmaz. Dönüş: kayıttaki skor (kayıt yoksa null).
create or replace function public.oyunu_bitir(p_oyun_id uuid)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_kullanici uuid := (select auth.uid());
    v_skor integer;
begin
    if v_kullanici is null then
        raise exception 'Giriş yapılmamış';
    end if;

    update public.kullanici_oyun_gecmisi
    set durum = 'tamamlandi'
    where kullanici_id = v_kullanici
      and oyun_id = p_oyun_id
      and durum = 'basladi'
      and (oyun_tipi like 'kesisim%' or oyun_tipi like 'bonservis%' or oyun_tipi like 'kariyer\_%');

    select skor into v_skor
    from public.kullanici_oyun_gecmisi
    where kullanici_id = v_kullanici and oyun_id = p_oyun_id;
    return v_skor;
end;
$$;

revoke execute on function public.oyunu_bitir(uuid) from public, anon;
grant execute on function public.oyunu_bitir(uuid) to authenticated;

notify pgrst, 'reload schema';

commit;
