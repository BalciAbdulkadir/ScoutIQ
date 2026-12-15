-- 059: En düşük uygulama sürümü 9 (Play In-App Updates kontrolü olan ilk sürüm)
-- SIRA: 1) Bu sürüm Play'de %100 yayında ve mağazada görünüyor. 2) Sonra bu dosya çalıştırılır.
--       Önce çalıştırılırsa eski sürümü açan oyuncu "Güncelle"ye basar ama Play'de güncelleme bulamaz, kilitli kalır.
--       PR birleşince değil, bu sürüm Play'de yayına çıkınca çalıştırılır.
-- Neden: 9'dan eski sürümlerde Play kontrolü yok, o oyuncular sadece sunucudaki sınırı görür (041_yayin_oncesi.sql).
--        Sınır bir kez 9'a çekilir; sonraki sürümlerde Play kontrolü eski sürümleri kendiliğinden güncellemeye yollar.
--        Sürüm kodu 9 değilse (pubspec.yaml'da version: 1.0.0+N) bu dosyadaki 9'lar o sayı yapılır.
-- Kontrol: select en_dusuk_surum_kodu from public.uygulama_surumu where id = 1;  -> 9
begin;
update public.uygulama_surumu set en_dusuk_surum_kodu = 9 where id = 1;
commit;
