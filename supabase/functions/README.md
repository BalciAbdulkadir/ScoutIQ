# Edge Function: odul-dogrula

AdMob ödüllü reklamının sunucu doğrulaması (SSV). Google, reklam bitince bu adresi imzalı bir istekle çağırır; fonksiyon
imzayı ve reklam birimini kontrol edip `odul_dogrula` SQL fonksiyonunu (070) çalıştırır. Ödül yazmanın başka yolu yoktur.

## Kurulum (bir kez)

Sıra: önce `070_odullu_reklam.sql` çalıştırılmış olmalı.

1. AdMob'da ödüllü reklam birimi açılır. Birim kimliği `ca-app-pub-XXXX/YYYY` biçimindedir.
2. Bilgisayarda, repo kökünde (`PROJE_REF`: Supabase → Project Settings → General → Project ID):

   ```
   npx supabase login
   npx supabase secrets set ADMOB_ODULLU_BIRIM=ca-app-pub-XXXX/YYYY --project-ref PROJE_REF
   npx supabase functions deploy odul-dogrula --no-verify-jwt --project-ref PROJE_REF
   ```

   `--no-verify-jwt` gereklidir: Google isteği Supabase anahtarı taşımaz, güvenlik Google imzasındadır. Supabase'in
   secret anahtarı elle girilmez, fonksiyona kendiliğinden gelir.
3. AdMob → ödüllü birim → "Sunucu tarafı doğrulama" alanına şu adres yazılır:

   ```
   https://PROJE_REF.supabase.co/functions/v1/odul-dogrula
   ```

   "Adresi doğrula" 200 dönmelidir. Bu deneme ödül yazmaz.

Birden fazla birim kullanılırsa `ADMOB_ODULLU_BIRIM` virgülle ayrılır. Google'ın herkese açık test birimleri buraya
yazılmaz: herkes o birimle imzalı bildirim ürettirebilir. Deneme, kendi birimimizde telefon AdMob'a test cihazı olarak
eklenerek yapılır.

## Kontrol

- Fonksiyon günlüğü: Supabase → Edge Functions → odul-dogrula → Logs.
- İmza testleri: `node --test supabase/functions/odul-dogrula/imza_test.ts` (Node 23 ve üstü)
- Son ödüller: `select tur, durum, islem_no, bitis from public.odul_teklifleri order by bitis desc limit 20;`
