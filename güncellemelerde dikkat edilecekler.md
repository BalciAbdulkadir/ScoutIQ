# Güncellemelerde Dikkat Edilecekler

Bu liste, şimdiye kadar yaşanan sorunlardan ve verilen kararlardan çıkarıldı. Kuralların kendisi `CLAUDE.md`'de. Burada güncelleme yaparken kolayca atlanabilecek noktalar var.

---

## 1. `oyuncular` ya da `kulupler` tablosuna yeni kolon eklerken

040'tan beri bu iki tabloda uygulama sadece gereken kolonları okuyabilir: `oyuncular`'da `id`, `isim`, `uyruk`, `foto_url`; `kulupler`'de `id`, `isim`, `logo_url`. Piyasa değeri, bilinirlik, kademe gibi soru üretimine ait kolonlar kapalı.

- Yeni eklenen kolon **kimseye açık değildir.** Uygulama okumayacaksa hiçbir şey yazılmaz.
- Uygulama yeni kolonu okuyacaksa (doğrudan ya da kullanıcının yetkisiyle çalışan bir fonksiyon içinden), kolonu ekleyen SQL dosyasına izin satırı yazılır ve nedeni dosyanın yorumuna eklenir:
  ```sql
  grant select (yeni_kolon) on public.oyuncular to authenticated;
  ```
- Kolon cevabı ele veriyorsa (bedel, kademe, kulüp sayısı gibi) bu izin **verilmez.** Kolonu sadece sunucu fonksiyonları okur.
- `oyuncu_ara` 040'tan beri `security definer`'dır, kolon izinlerinden etkilenmez.
- Kontrol:
  ```sql
  select has_column_privilege('authenticated', 'public.oyuncular', 'yeni_kolon', 'select');
  ```

## 2. SQL dosyaları

Kurallar `CLAUDE.md` madde 23–28'de. Kısaca:

- Yeni dosyanın numarası, `main`'deki son numaranın bir fazlasıdır. Numara mesajla sorulmaz. İki kişi aynı anda SQL yazıyorsa numaraların çakışmadığına PR'da bakılır.
- Dosyanın ilk satırındaki numara dosya adıyla aynıdır (`037_...sql` → `-- 037: ...`). Başka bir dosyaya atıf yapılıyorsa dosya adı tam yazılır ve gerçekten var olduğuna bakılır.
- Supabase'de çalıştırılmış dosya değiştirilmez. Düzeltme yeni bir dosyayla yapılır.
- SQL dosyası PR'ın içindedir. PR açıklamasında hangi dosyaların hangi sırayla çalıştırılacağı yazılır.
- SQL, PR `main`'e birleştikten **sonra** çalıştırılır.
- Dosya `begin; ... commit;` arasında yazılır. Hata olursa hiçbir değişiklik uygulanmaz.
- Mümkünse dosya tekrar çalıştırılabilir yazılır (`create or replace`, `if not exists`, `drop ... if exists`).
- Supabase ile repo arasında fark olup olmadığı `kurallar/supabase_repo_karsilastirma.sql` ile görülebilir. Sorgu sadece okur. Yeni bir dosya eklenince sorguya o dosyanın satırı da eklenir.

## 3. Eski uygulama sürümünü bozan SQL

Bazı SQL dosyaları, telefonlardaki eski sürümün yaptığı bir şeyi yasaklar. Örnek: 034'ten sonra eski sürüm skoru yazamaz.

- Böyle bir dosyada sıra dosyanın başına yazılır: önce yeni uygulama sürümü Play'de yayınlanır, sonra SQL çalıştırılır.
- Sıra (041'den beri, zorunlu güncelleme):
  1. Yeni sürüm Play'de yayınlanır.
  2. `public.uygulama_surumu.en_dusuk_surum_kodu` yeni sürümün sürüm koduna (`pubspec.yaml`'da `+`'dan sonraki sayı) çekilir. Bu da yeni bir SQL dosyasıyla yapılır, SQL Editor'dan elle değiştirilmez:
     ```sql
     update public.uygulama_surumu set en_dusuk_surum_kodu = 2 where id = 1;
     ```
     Eski sürümü açan kullanıcı kapatılamayan "Güncelleme gerekli" sayfasını görür. İnterneti olmayan telefon engellenmez.
  3. Eski sürümü bozan SQL çalıştırılır.
  Sınırı yükselten dosya ile bozan dosya aynı dosya olabilir; o zaman sınırı yükselten satır dosyanın başındadır.
- Fonksiyonun adı, parametreleri ya da dönüş alanları değişirse eski sürüm hata alır. Mümkünse yeni bir fonksiyon eklenir, eski fonksiyon bir süre yerinde bırakılır.

## 4. Yeni oyun ya da yeni oyun fonksiyonu yazarken

**Cevap telefona gitmez:**
- `gunluk_oyunlar.soru_verisi` oyunu açan kullanıcıya `oyun_ac`'tan gelir. Cevap ya da cevabı ele veren bilgi (sağdaki oyuncunun bedeli, Kesişim'in hedef oyuncusu, sorunun kademesi) soru verisine yazılmaz.
- Böyle bilgiler RLS'i açık ama politikası olmayan ayrı bir tabloda tutulur (`bonservis_cevaplari`, `kesisim_hedefleri`, `top10_cevaplari` gibi).
- Soru verisinde bir **id** varsa, o id ile okunabilen tablolarda cevabı ele veren bir kolon olup olmadığına bakılır. Bonservis'te açık buradan doğdu: oyuncunun id'si soruda vardı, `oyuncular.toplam_bonservis` de herkese açıktı.

**Cevap ve skor sunucuda kontrol edilir:**
- Cevap ve skor `security definer` fonksiyonlarla yazılır. İstemci `kullanici_oyun_gecmisi`'ne yazamaz, kayıt da açamaz (`CLAUDE.md` madde 16).
- Oyun sadece `oyun_ac` ile açılır (040): soru, kayıt ve süre aynı anda oluşur. `oyun_ac` oyunu id'siyle değil "bugünün oyunu" diye bulur ve kayıt yoksa açar. Bu yüzden oyun açılmışken (bitiş özeti, bitmiş oyunun soruları, örnek cevaplar) `oyun_ac` tekrar çağrılmaz; veri oyun id'siyle, hiçbir şey açmayan bir fonksiyondan okunur (`bitmis_oyun_sorulari`, 042). Yoksa 00.00'dan önce başlayıp sonra biten oyunda yeni günün oyunu açılır. `gunluk_oyunlar.soru_verisi`'ni uygulama doğrudan okuyamaz. Yeni oyun tipi `oyun_ac`'taki tip ve süre listelerine eklenir.
- Açık oyunda henüz sırası gelmemiş soru gönderilmez. Kesişim ve Bonservis'te sıradaki soru cevap fonksiyonunun dönüşündedir, Bingo'da sıradaki oyuncu `bingo_hamle`'nin dönüşündedir. Sorular tek tek gelen yeni bir oyun yazılırsa aynı düzen kullanılır.
- Cevabı kontrol eden ya da cevap döndüren her fonksiyon:
  - `auth.uid()` boşsa hata verir.
  - Kullanıcının o oyun için açık (`basladi`) kaydı yoksa cevap vermez.
  - Süreli oyunda süre dolduysa (3 saniye toleransla) cevabı kabul etmez, oyunu o anki skorla bitirir.
  - Soru sırasını kontrol eder: aynı soru iki kez cevaplanamaz, soru atlanamaz.
- Örnek ya da bütün cevapları döndüren fonksiyonlar (`..._ornek_cevaplar`, `top10_cevaplar`) sadece oyun `tamamlandi` olduktan sonra cevap verir.
- Sadece başka fonksiyonların içinden çağrılan yardımcı fonksiyonların izni herkesten alınır:
  ```sql
  revoke execute on function public.yardimci(...) from public, anon, authenticated;
  ```
  `kesisim_cevap_kontrol` bunu unuttuğumuz için açık kaldı (036'da kapatıldı).
- Uygulamanın çağırdığı fonksiyonlar:
  ```sql
  revoke execute on function public.fonksiyon(...) from public, anon;
  grant execute on function public.fonksiyon(...) to authenticated;
  ```
- Her fonksiyonda `set search_path = ''` bulunur. Tablolar `public.` önekiyle yazılır.
- `oyun_id` alan her fonksiyon oyunun tarihinin bugünden sonra olmadığını kontrol eder (`tarih <= public.bugunun_tarihi()`). Yarının oyunları akşamdan veritabanında durur (bkz. 6. bölüm), 00.00'dan önce hiçbir fonksiyondan oynanamamalı ve cevabı dönmemeli (037).

**Fonksiyon değiştirirken:**
- `create or replace function` var olan izinleri korur.
- Fonksiyon silinip yeniden oluşturulursa (dönüş tipi değişince bu zorunludur, 012'deki gibi) izinler sıfırlanır. `revoke` ve `grant` satırları tekrar yazılır.
- Fonksiyonun eski hâli başka bir dosyadan kopyalanıyorsa en son dosyadaki hâli alınır. Örnek: `oyuncu_ara`'nın son hâli 048'de, `top10_tahmin`'in son hâli 055'te (045'teki tahmin gövdesi 055'te `top10_tahmin_cevap`'a taşındı; `top10_tahmin` artık eski uygulama için ona yönlenir).

**Yeni oyun tipi eklerken:**
- `gunluk_oyunlar_oyun_tipi_check` ve `kullanici_oyun_gecmisi_oyun_tipi_check` kısıtlarının ikisi de güncellenir. Listeye eski tiplerin hepsi tekrar yazılır (son liste 029'da).
- Günde tek mod kuralı (`oyun_gunde_bir`), tipin alt çizgiden önceki kısmına bakar (`kesisim_kolay` → `kesisim`). Yeni tipin adı bu düzene uygun seçilir.
- Tarihler Türkiye saatiyledir: `public.bugunun_tarihi()` ya da `(now() at time zone 'Europe/Istanbul')::date`.

**Süre seçeneği değişirken (044):**
- Şu dört yer **birlikte** değişir:
  1. `oyun_ac`'taki süre kontrolü (son hâli 070'te)
  2. `puan_hesapla`'daki süre çarpanı (son hâli 070'te; reklamla uzayan süreler doğrusal ara değerdir)
     - Ek süre tablosu `devam_teklifi_olustur`'dadır (070). Yeni sürenin ek süresi yazılmazsa o sürede reklam teklifi çıkmaz.
  3. `kullanici_oyun_gecmisi_sure_saniye_check` kısıtı (son hâli 044'te)
  4. `izgara_sureleri_sure_saniye_check` kısıtı (son hâli 044'te)
- Eski seçenek listeden çıkarılmaz: eski kayıtlar ve eski uygulama sürümü onu kullanır (30 saniye bu yüzden duruyor).
- 043 sadece `oyun_ac`'ı değiştirdi, kısıtlar 40'ı reddetti ve 40 saniyelik oyunlar açılmadı. Uygulamanın testleri bunu yakalamaz, çünkü sahte depo veritabanı kısıtlarını bilmez. SQL'i çalıştırdıktan sonra yeni süreyle bir oyun gerçekten açılarak denenir.
- Kontrol:
  ```sql
  select conname, pg_get_constraintdef(oid)
  from pg_constraint
  where conname in ('kullanici_oyun_gecmisi_sure_saniye_check', 'izgara_sureleri_sure_saniye_check');
  ```

**Kıyas ve nadirlik (065):**
- `gunluk_kiyas` ve `izgara_nadirlik`'in son hâli 065'tedir (062 ve 063'teki değil).
- **Izgara'nın süresi `kullanici_oyun_gecmisi.sure_saniye`'de değil, `izgara_sureleri` tablosundadır.** "Süreli mi" diye bakan her sorguda Izgara ayrıca ele alınır. Unutulursa bütün Izgara oyunları süresiz sayılır; hata çıkmaz, kıyas sadece hiç görünmez.
- **Ödüllü reklam (070):** `acik_kaydi_al`, `bingo_hamle`, `izgara_tahmin`, `top10_tahmin_cevap`, `puan_hesapla`, `puan_yaz`, `suresi_dolan_oyunlari_kapat`, `oyun_ac`, `seri_hesapla`, `seri_oyunlar`, `seri_getir`, `seri_ayrintilari` ve `istatistiklerim`'in son hâli 070'tedir.
  - Oyun "devam bekliyor"ken sürenin başlangıcı, süre teklifin bitişinde dolacak şekilde kaydırılır. Süreye bakan yeni kod ayrıca bir şey bilmek zorunda değildir.
  - Yeni bir hamle fonksiyonu `acik_kaydi_al` kullanmıyorsa `devam_beklemiyor_olmali`'yı kendisi çağırır. Çağırmazsa beklerken hamle yapılabilir.
  - Yeni süreli oyunun ekranı `DevamKapisi` ile sarılır, provider'ı süre dolunca oyunu kapatmadan önce `devamTeklifiProvider`'a sorar.
- Kıyas sadece puanlı oyunları sayar: süreli oyunlar ve canlı Top 10. Yeni oyun tipi ya da puanlı / puansız ayrımı eklenirse (ör. Top 10'a süre) `gunluk_kiyas`'taki iki koşul (çağıran ve diğerleri) birlikte değişir.
- Kıyas yoksa nedeni `sebep` alanındadır (`suresiz`, `cansiz`, `az_kisi`). Izgara'da kutunun az doldurulduğu kutudaki `yeterli` alanındadır. Uygulama boş gelen sayıdan neden çıkarmaz.
- Yeni oyun eklenirse uygulamada kusursuz bitiş cümlesi de yazılır (`mobile/lib/models/gunluk_kiyas.dart`, `kusursuzCumleleri`; cümlede sayı olmaz).

## 5. Soru verisinin biçimi değişirken

- Eski günlerin oyunları veritabanında eski biçimle durur. Örnekler:
  - Eski Bonservis sorularında sağdaki oyuncunun bedeli soru verisinde var.
  - Eski Kesişim sorularında `kademe` ve `zorluk` alanları var.
- Uygulama ve SQL fonksiyonları her iki biçimi de okuyabilmelidir. Bir alan kaldırılınca uygulamanın o alana bağlı olmadığı kontrol edilir.

## 6. Backend (Cloud Run işi)

Kurulum ve dağıtım: `backend/CLOUD_RUN.md`.

- Backend yarının oyunlarını bugün üretir (18.00, eksikler 20.00). Üretimle ilgili tarih hesaplarında "bugün" (`DateTime.Now`, `DateTime.UtcNow`) değil, işe verilen **hedef tarih** kullanılır. Tekrar kuralları (Kesişim'in 21 günü, Top 10'un 180 günü ve eksen sırası) hedef tarihe göre sayılır.
- "Bugün" ve "yarın" her zaman `Europe/Istanbul`'a göre hesaplanır, makinenin saatine göre değil. Cloud Run makineleri UTC'dedir.
- Yeni bir oyun tipi eklenirse `UretimCalismasi.BeklenenOyunTipleri`'ne de eklenir. Eklenmezse eksik kalması fark edilmez.
- Backend değişikliği `main`'e birleşince imaj yeniden derlenip yüklenir (`CLOUD_RUN.md` 9. adım). Yüklenmezse iş eski kodla çalışmaya devam eder.
- Supabase secret anahtarı sadece Secret Manager'da (Cloud Run) ve user-secrets'ta (yerel) durur. `appsettings.json`'a yazılmaz.

## 7. Android ve Google Play

- **Paket adı:** `com.footylore.app`. İlk yüklemeden sonra değiştirilemez.
- **İmza dosyaları:** `mobile/android/key.properties` ve `.jks` repoya girmez. Kaybedilirlerse uygulama güncellenemez, yedekleri güvenli bir yerde tutulur.
  - `key.properties` yoksa (ya da içindeki `storeFile` bulunamazsa) release paketi (`bundleRelease`, `assembleRelease`) derlenmez: derleme hangi dosyanın eksik olduğunu ve nereye konacağını yazıp durur. Debug derleme ve testler dosyasız çalışır.
  - `storeFile` yolu tırnaksız ve `/` ile yazılır (`storeFile=D:/keystore/footylore-release.jks`). Java'nın dosya okuması Türkçe karakterleri bozduğu için `.jks` Türkçe karakterli bir klasörde durmaz.
- **Firebase:** `mobile/android/app/google-services.json` repoda yok. Dosya yoksa debug derleme sadece uyarı verir ve uygulama Firebase'siz çalışır: Crashlytics ve Analytics veri toplamaz. Release paketi dosya yoksa derlenmez.
- **Sürüm numarası:** Her Play yüklemesinde `mobile/pubspec.yaml`'daki sürümün `+` işaretinden sonraki sayısı (`1.0.0+1` → `1.0.0+2`) bir artırılır. Aynı sayıyla ikinci yükleme kabul edilmez.
- **Analitik:** Kişisel veri ve oyuncu ismi gönderilmez. Yeni olay eklemeden önce `CLAUDE.md` madde 18'e bakılır.
- **Sunucu hataları (044):** Oyun açılırken, hamlede ya da pes ederken gelen beklenmeyen hata kullanıcıya "Bağlantı sorunu" olarak görünür ve Crashlytics'e ölümcül olmayan hata olarak gider (`mobile/lib/services/hata_kaydi.dart`): sunucunun hata kodu ve mesajı, işlem, oyun tipi ve süre. `PostgrestException`'ın `details` alanı gönderilmez, çünkü kısıt hatalarında satırın tamamını (kullanıcı id'si dahil) taşır. İnternet bağlantısı hataları gönderilmez. Debug derlemede hiçbir şey gönderilmez. Yeni bir oyun ya da hamle fonksiyonu eklenirse `catch` bloğunda `_hataKaydet` çağrılır.
- **Gizlilik politikası ve hesap silme sayfası:** Repo kökündeki `web_sitesi/` klasöründedir (`https://footylore.web.app`, Firebase Hosting, `footylore` sitesi). Uygulama yeni bir veri toplamaya başlarsa (yeni tablo, yeni analitik olayı, yeni hizmet sağlayıcı) ya da hesap silme adımları değişirse `web_sitesi/gizlilik.html` ve `web_sitesi/hesap-silme.html` aynı PR'da güncellenir, sayfalardaki "Son güncelleme" tarihi değişir. Sitede JavaScript, çerez ve dış kaynak olmaz (`mobile/test/web_sitesi_test.dart`).
- **Reklam (AdMob):** Gerçek kimlikler `mobile/lib/services/reklam_kimlikleri.dart`'ta (uygulama kimliği, geçiş ve ödüllü birim) ve `AndroidManifest.xml`'deki `APPLICATION_ID`'dedir; uygulama kimliği ikisinde farklıysa test kırılır. Birimler sadece release derlemede kullanılır. Ana anahtar, `odul-dogrula` fonksiyonu yayına alınmadan (`supabase/functions/README.md`) ve bu kimlikleri taşıyan sürüm telefonda denenmeden açılmaz.
- **Reklamlı ilk sürüm Play'e yüklenmeden önce:** Play Console'da reklam beyanı ("uygulamam reklam içeriyor"), reklam kimliği beyanı ("kullanılıyor") ve Veri güvenliği formu güncellenir; `/gizlilik`, `/privacy` ve `app-ads.txt` yayında olur. `app-ads.txt`'nin satırı AdMob'dan alınır, dosya `web_sitesi/` klasörüne konur.
- **Reklam kimliği:** `AD_ID` ve `ACCESS_ADSERVICES_*` izinleri açıktır, AdMob kullanır. Analytics reklam kimliği toplamaz (`google_analytics_adid_collection_enabled = false`). Reklam SDK'sı açılışta kendiliğinden ölçüm başlatmaz (`DELAY_APP_MEASUREMENT_INIT`).

## 8. Git

- Her özellik ayrı bir branch'te yapılır, `main`'e doğrudan push yapılmaz.
- `kurallar/` klasörü repoya girmez (`.git/info/exclude`).
- `mobile/linux/flutter/generated_plugins.cmake` ve `mobile/windows/flutter/generated_plugins.cmake` dosyalarındaki değişiklikler Flutter'ın kendi ürettiği değişikliklerdir, commit'e katılmaz.
- Anahtar, şifre, `.env` gibi gizli bilgiler repoya girmez.
