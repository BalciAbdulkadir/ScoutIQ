# Backend'in Google Cloud Run'da kurulumu

Backend, her gün yarının bütün oyunlarını üreten bir **Cloud Run Job**'dır. Sürekli açık bir sunucu yoktur:

- **Cloud Scheduler** işi her gün iki kez başlatır (Türkiye saatiyle):
  - **18.00:** yarının oyunları üretilir.
  - **20.00:** eksik kalan varsa tamamlanır, hepsi varsa bir şey yapılmaz.
- İş çalışır, kapanır.
- Oyunlar kullanıcıya 00.00'da açılır.
- 20.00 çalışmasının sonunda yarının bir oyunu hâlâ eksikse iş **başarısız** biter ve uyarı e-postası gelir. Gece yarısına kadar düzeltmek için en az 4 saat kalır.

Bu rehberdeki adımlar Google Cloud konsolundan elle yapılır. Gizli bilgi (anahtar, şifre) bu dosyaya ve repoya yazılmaz.

**Proje:** Google girişinin ve Firebase'in bulunduğu proje kullanılır (proje numarası `127593072442`). Yeni proje açılmaz.

Aşağıda şu yer tutucular geçer:

| Yer tutucu | Ne yazılır |
|---|---|
| `PROJE_ID` | Projenin kimliği (numara değil, konsolun üst çubuğunda yazan ad, ör. `footylore-xxxx`) |
| `BOLGE` | 3. adımda seçilen bölge (ör. `europe-west3`) |

---

## Program nasıl çalışır

| Komut | Ne yapar |
|---|---|
| (parametresiz) | Türkiye saatine göre yarının eksik oyunlarını üretir |
| `--tarih 2026-11-21` | Verilen günün eksik oyunlarını üretir (acil durum) |
| `--kesisim-onizleme`, `--bonservis-onizleme`, `--izgara-onizleme`, `--bingo-onizleme`, `--top10-onizleme`, `--kariyer-onizleme` | Seçimi ekrana basar, veritabanına **yazmaz** |
| `--top10-sezon-kontrol 2012` | Sezon verisini gece işinin okuyucusuyla okur, o sezonun S1 gol krallığı ilk 12'lerini basar (`data_miner/sezon_kontrol.txt` ile karşılaştırmak için), **yazmaz** |
| `--top10-forma-kontrol` | Forma listelerinden Galatasaray ve Real Madrid F1 ile Brezilya F3'ü üretip kontrol eder, durumu ve satırları basar (Wikipedia/Transfermarkt'la karşılaştırmak için), **yazmaz** |
| `--top10-takvim 30` | Önümüzdeki 30 günün Top 10 sorularını bankadan seçip ekrana basar, veritabanına **yazmaz** |
| `--top10-banka-doldur` | Top 10 soru bankasını doldurur (aşağıda "Top 10 soru bankası") |
| `--top10-banka-rapor` | Banka raporu + `top10_adaylar.csv` (yerelde çalıştırılır) |
| `--top10-onay top10_adaylar.csv` | CSV'deki `onay` / `red` kararlarını bankaya yazar (yerelde) |
| `--top10-elle listeler.csv` | Elle listeleri bankaya aday olarak ekler (yerelde) |
| `--bildirim-raporu` | Eksik oyuncu bildirimleri raporu + `bildirimler.csv` (yerelde, aşağıda "Eksik oyuncu bildirimleri") |
| `--bildirim-karar bildirimler.csv` | CSV'deki `kabul` / `red` kararlarını ve notları yazar (yerelde) |

**Çıkış kodu:**
- Hedef günün 11 oyununun hepsi veritabanındaysa `0`: Kesişim, Bonservis ve Izgara'nın kolay/orta/zor modları, Bingo ve Top 10. `KariyerYoluAcik` açıkken 14 oyun: Kariyer'in üç modu da beklenir (aşağıda "FL Kariyer").
- Biri bile eksikse `1`. Cloud Run bunu başarısız çalışma sayar.
- 20.00 çalışmasında (Türkiye saatiyle 19.00'dan sonra başlayan parametresiz çalışma) oyunların hepsi yazıldıktan sonra Top 10 bankasında seçilebilir onaylı liste **14'ün altındaysa** da `1`. Oyunlar yazılmış olduğu için oyuncular etkilenmez, sadece uyarı e-postası gelir. Log'da: "Top 10 bankasında X onaylı liste kaldı; `--top10-banka-rapor` çalıştır".
- 20.00 çalışmasında güncel piyasa değerlerinin en son çekimi (`oyuncular.profil_cekim_tarihi`) **35 günden eskiyse** de `1`. Oyunlar yine yazılır; Top 10'un "şu an" listeleri üretilemez. Log'da: "Güncel piyasa değerleri ... 35 günden eski". Aylık `scoutiq-guncel-degerler` işine bakılır (`data_miner/CLOUD_RUN.md`).
- 20.00 çalışmasında, `KariyerYoluAcik` açıkken, Kariyer'de bir kademede (ünlü, bilinen, diğer) uygun ve hiç sorulmamış oyuncu **20'nin altındaysa** da `1`. Oyunlar yine yazılır; bilgi amaçlıdır, tekrarlar sıklaşacak demektir. Log'da: "Kariyer'de hiç sorulmamış uygun oyuncu 20'nin altına indi".
- 18.00 çalışması (19.00'dan önce başlayan parametresiz çalışma) üretimden önce Top 10 bankasının en son doldurulmasına bakar; 30 günden eskiyse bankayı yeniden doldurur. Doldurma hata verirse üretim eski bankayla sürer.
- `--tarih` ile elle çalıştırmada ikisi de yapılmaz.

**Ayarlar:**
- `Supabase:Url` → `appsettings.json`'da.
- `Supabase:Key` → Supabase **secret** anahtarı. Hiçbir dosyada tutulmaz:
  - Cloud Run'da `Supabase__Key` ortam değişkeniyle Secret Manager'dan gelir.
  - Yerelde user-secrets'tadır: `dotnet user-secrets set "Supabase:Key" "..."`.

Aynı oyunu iki çalışma aynı anda üretmeye kalkarsa, ikincisi veritabanının (oyun_tipi, tarih) tekilliğine takılır. Program bunu "oyun zaten var" sayar, hata saymaz.

---

## 1. Faturalandırma ve bütçe uyarısı

**Neden:** Cloud Run ve Scheduler faturalandırma hesabı olmadan çalışmaz. Bu iş ücretsiz katmanda kalır, ama beklenmedik bir fatura erken fark edilmelidir.

1. **Billing** → projeye bir faturalandırma hesabı bağlanır (kredi kartı).
2. Hemen ardından **Billing → Budgets & alerts → Create budget**:
   - Kapsam: bu proje
   - Tutar: aylık 5 USD
   - Eşikler: %50, %90, %100
   - Bildirim: `nqxcraft@gmail.com` (faturalandırma yöneticisi değilse, 8. adımdaki e-posta kanalı bütçeye de bağlanır)

## 2. API'ler

**Neden:** Kullanılacak servisler projede varsayılan olarak kapalıdır.

**APIs & Services → Enable APIs** ile şunlar açılır:
- Cloud Run Admin API
- Cloud Scheduler API
- Artifact Registry API
- Secret Manager API

## 3. Bölge

**Neden:** İş bütün oyuncu verisini Supabase'den okur. Supabase'e yakın bölge hem hızlıdır hem de bölgeler arası trafik ücreti çıkarmaz.

Supabase'in bölgesine **Supabase → Project Settings → General**'dan bakılır. En yakın Google bölgesi seçilir:

| Supabase | Google Cloud |
|---|---|
| eu-central-1 (Frankfurt) | europe-west3 |
| eu-west-1 (İrlanda) | europe-west1 (Belçika) |
| eu-west-2 (Londra) | europe-west2 |
| eu-west-3 (Paris) | europe-west9 |
| eu-north-1 (Stockholm) | europe-north1 (Finlandiya) |

Artifact Registry, Cloud Run ve Scheduler'ın hepsi **aynı bölgede** kurulur.

## 4. Secret Manager: Supabase secret anahtarı

**Neden:** Anahtar imaja, `appsettings.json`'a ya da repoya girmez. Sadece işin servis hesabı okuyabilir.

1. **Security → Secret Manager → Create secret**:
   - Ad: `supabase-secret-key`
   - Değer: Supabase → Project Settings → API Keys → **secret** anahtar (publishable anahtar değil)
   - Replication: otomatik ya da sadece seçilen bölge
2. Anahtar değişirse yeni bir sürüm (version) eklenir. İş `latest` sürümü okur.

## 5. Artifact Registry: imaj deposu

**Neden:** Cloud Run, çalıştıracağı container imajını buradan çeker.

**Artifact Registry → Create repository**:
- Ad: `scoutiq`
- Biçim: Docker
- Bölge: `BOLGE`

## 6. Servis hesabı ve Cloud Run Job

**Neden:**
- İş, kendine ait ve sadece gerektiği kadar yetkisi olan bir hesapla çalışır.
- Varsayılan hesabın projede düzenleyici yetkisi vardır, kullanılmaz.

### 6.1 Servis hesabı

1. **IAM & Admin → Service Accounts → Create**. Ad: `scoutiq-uretim`. Projeye rol **verilmez**.
2. Secret Manager → `supabase-secret-key` → **Permissions → Grant access**: `scoutiq-uretim` hesabına **Secret Manager Secret Accessor**.
3. İş oluşturulduktan sonra (6.3), işin **Permissions** sekmesinden `scoutiq-uretim` hesabına **Cloud Run Invoker** verilir. Scheduler işi bu hesapla başlatır (7. adım).

Bu hesap sadece iki şeyi yapabilir: gizli anahtarı okumak ve bu işi çalıştırmak.

### 6.2 İlk imaj

İmaj ilk aşamada elle derlenip yüklenir (9. adım). İşi oluşturmadan önce bir kez yapılır.

### 6.3 İş

**Cloud Run → Jobs → Create job**:

| Ayar | Değer | Neden |
|---|---|---|
| Container image | `BOLGE-docker.pkg.dev/PROJE_ID/scoutiq/uretim:latest` | |
| Job name | `scoutiq-uretim` | |
| Region | `BOLGE` | |
| Number of tasks | 1 | Üretim tek parça çalışır |
| Memory | 2 GiB | İş bütün oyuncu verisini belleğe okur. Önizlemede ölçülüp 1 GiB'e indirilebilir. |
| CPU | 1 | |
| Task timeout | 30 dakika | Normal çalışma birkaç dakika sürer |
| Max retries per task | 1 | Geçici bir bağlantı hatası bir kez daha denenir |
| Service account | `scoutiq-uretim` | |
| Variables & Secrets → Secret exposed as environment variable | Ad: `Supabase__Key`, secret: `supabase-secret-key`, sürüm: `latest` | Program anahtarı bu ortam değişkeninden okur (iki alt çizgi `Supabase:Key` demektir) |

Komut ve argüman boş bırakılır. İmaj parametresiz çalışır, yani yarını üretir.

## 7. Cloud Scheduler: 18.00 ve 20.00

**Neden:** İşi her gün başlatır. Her faturalandırma hesabına ayda 3 tetikleyici ücretsizdir; bu ikisi ücretsiz katmanda kalır.

Kolay yol: Cloud Run → Jobs → `scoutiq-uretim` → **Triggers → Add scheduler trigger**. İki tetikleyici kurulur:

| Ad | Sıklık (cron) | Saat dilimi |
|---|---|---|
| `scoutiq-uretim-18` | `0 18 * * *` | Europe/Istanbul (GMT+3) |
| `scoutiq-uretim-20` | `0 20 * * *` | Europe/Istanbul (GMT+3) |

İkisinde de servis hesabı `scoutiq-uretim` seçilir.

Cloud Scheduler sayfasından elle kurulursa:
- Hedef: HTTP, `POST`
- URL: `https://run.googleapis.com/v2/projects/PROJE_ID/locations/BOLGE/jobs/scoutiq-uretim:run`
- Auth header: OAuth token, servis hesabı `scoutiq-uretim`, kapsam `https://www.googleapis.com/auth/cloud-platform`

## 8. Başarısız çalışma uyarısı

**Neden:** İş başarısız olursa ya da yarının bir oyunu eksik kalırsa (program 1 koduyla biter), gece yarısından önce haber gelir.

1. **Monitoring → Alerting → Edit notification channels → Email → Add new**: `nqxcraft@gmail.com`.
2. **Monitoring → Alerting → Create policy**:
   - Metrik: **Cloud Run Job → Job → Completed Execution Count** (`run.googleapis.com/job/completed_execution_count`)
   - Filtre: `job_name = scoutiq-uretim`, `result = failed`
   - Dönüştürme: rolling window 5 dakika, sum
   - Koşul: değer 0'ın üzerinde
   - Bildirim kanalı: 1. adımdaki e-posta
   - Ad: `ScoutIQ üretim işi başarısız`

## 9. Dağıtım (imajı derleyip yüklemek)

İlk aşamada elle yapılır. Komutlar repo kökünden çalıştırılır; Docker ve `gcloud` kurulu, `gcloud auth login` yapılmış olmalıdır.

```sh
# Bir kez: Docker'ın Artifact Registry'ye yükleyebilmesi için
gcloud auth configure-docker BOLGE-docker.pkg.dev

# Her güncellemede
docker build -t BOLGE-docker.pkg.dev/PROJE_ID/scoutiq/uretim:latest backend
docker push BOLGE-docker.pkg.dev/PROJE_ID/scoutiq/uretim:latest
gcloud run jobs update scoutiq-uretim --image BOLGE-docker.pkg.dev/PROJE_ID/scoutiq/uretim:latest --region BOLGE
```

- Backend'de değişiklik `main`'e birleştikten sonra imaj yeniden yüklenir. Yüklenmezse iş eski kodla çalışmaya devam eder.
- Apple Silicon (ARM) bir Mac'te derlenirse `docker build`'e `--platform linux/amd64` eklenir.
- GitHub Actions ile otomatik dağıtım istenirse ayrıca karar verilir.

---

## Top 10 soru bankası

Top 10 soruları önceden üretilip `top10_bankasi` tablosunda tutulur (`supabase/migrations/053_top10_bankasi.sql`). Gece işi sadece onaylı listelerden seçer. 8 ve üstü ünlü olan listeler kendiliğinden onaylanır, 6–7 ünlü olanları celal elle onaylar.

**Hangi komut nerede çalışır:**
- `--top10-banka-doldur` sadece veritabanına yazar: Cloud Run'da ya da yerelde çalışabilir.
- `--top10-banka-rapor` dosya yazar, `--top10-onay` ve `--top10-elle` dosya okur. Cloud Run'daki dosyalar iş bitince silindiği için bu üçü **yerelde** çalıştırılır (`backend/ScoutIQ.API` klasöründe, `Supabase:Key` user-secrets'ta olmalı):

```sh
cd backend/ScoutIQ.API
dotnet run -- --top10-banka-rapor                  # top10_adaylar.csv bu klasöre yazılır
dotnet run -- --top10-onay top10_adaylar.csv
dotnet run -- --top10-elle listeler.csv
```

### İlk doldurma (bir kez)

Sıra önemlidir. Yeni backend `top10_sorulari.banka_id`'ye yazdığı için 053 çalıştırılmadan imaj yüklenirse Top 10 üretilemez.

1. PR `main`'e birleşir.
2. `053_top10_bankasi.sql` Supabase SQL Editor'da çalıştırılır.
3. İmaj yeniden yüklenir (9. adım).
4. Banka bir kez doldurulur. Cloud Run'da:
   ```sh
   gcloud run jobs execute scoutiq-uretim --region BOLGE --args=--top10-banka-doldur --wait
   ```
   Ya da yerelde: `dotnet run -- --top10-banka-doldur`. Geçmişte yayınlanmış Top 10'lar bankada işaretlenir, 365 gün tekrar etmez.
5. Yerelde `dotnet run -- --top10-banka-rapor`. Terminal çıktısı ve `top10_adaylar.csv` celal'a verilir.

Doldurma unutulursa ilk 18.00 çalışması bankayı kendisi doldurur (hiç doldurma kaydı yoksa).

### Uyarı gelince ("Top 10 bankasında X onaylı liste kaldı")

1. Yerelde `dotnet run -- --top10-banka-rapor`.
2. `top10_adaylar.csv` Excel'de açılır. Beğenilen listenin `karar` sütununa `onay`, beğenilmeyene `red` yazılır, dosya kaydedilir (CSV olarak). Hepsine bakmak gerekmez.
3. `dotnet run -- --top10-onay top10_adaylar.csv`. Kaç listenin değiştiği yazılır.
4. Rapor tekrar çalıştırılıp "Seçilebilir onaylı liste" sayısına bakılır. 60'ı geçince iki ay yeter.

Bankada seçilebilir liste hiç kalmazsa oyun yine üretilir: gece işi eski canlı hesaba düşer ve log'a "bankada soru yoktu" yazar.

### Forma numarası listeleri (F1–F4, `057_forma_numaralari.sql`)

1. PR `main`'e birleşir, `057_forma_numaralari.sql` çalıştırılır.
2. Yerelde Transfermarkt API (Docker) açıkken `data_miner` klasöründe `python forma_numaralari.py` (kulüp kadroları ~494 istek, sonra Wikipedia turnuva kadroları). Rapor `forma_rapor.txt`'ye de yazılır. Yeni oyuncu eklendiyse `python wikipedia.py`, `python milli_takimlar.py`, `python kademeler.py`.
3. İmaj yeniden yüklenir (9. adım), yerelde `dotnet run -- --top10-forma-kontrol` çıktısı Wikipedia ve Transfermarkt'la karşılaştırılır.
4. `--top10-banka-doldur`. F listeleri son 10 türünde olduğu için `Top10__YeniTurlerAcik` açılana kadar seçilmez (aşağıda).

F1/F2'de listenin sezonlarında kadrosu çekilmemiş kulüp-sezon varsa liste reddedilir ("forma verisi eksik sezonlar"). Her yaz sezon bitince `python forma_numaralari.py --kulup` yeni sezonu çeker; çekilmezse 1 Temmuz'dan sonraki doldurmada F1/F2 listeleri reddedilir.

### Hoca dönemi listeleri (H1)

H1 ("{Hoca} döneminde {Kulüp}'ün en pahalı 10 transferi") SQL istemez. Dönemler `python kaynakli_listeler.py --kod K7` çalışınca `top10_kaynak_listeleri`'ne `HOCA_DONEMLERI` koduyla (kulüp başına bir satır) yazılır; raporun "3b" bölümünde kulüp başına H1'e uygun dönem sayısı görünür. Sonra imaj yeniden yüklenir (9. adım) ve `--top10-banka-doldur`. H1 sıralama listesidir, oyuncu cevaplıdır: `Top10__YeniTurlerAcik` beklemez, onaylı listeleri hemen seçilebilir.

Sadece başlangıcı ve bitişi sayfada gün-ay-yıl yazan, bitmiş, 2000'den sonra başlamış dönemlerden liste üretilir. Sayfası sadece yıl ya da ay yazan kulüpler (ör. Tottenham, Juventus, Milan, Inter, Roma, Lazio, Monaco, Beşiktaş, Leverkusen, Aston Villa, Barcelona, PSG, Galatasaray) H1'e girmez.

### Yenileme

18.00 çalışması bankayı 30 günde bir kendisi yeniler (yeni transferler, ileride "şu an" listeleri). İçeriği değişmeyen listeye ve elle verilen karara dokunulmaz. İçeriği değişen ve son 365 günde yayınlanmamış listenin elle kararı silinir, durumu yeniden hesaplanır. Son 365 günde yayınlanmış listeye dokunulmaz.

### Son 10, hoca ve kulüp listeleri (`Top10__YeniTurlerAcik`)

Son 10 türündeki listeler (S4, K7–K10, F1–F4) ile hoca ve kulüp cevaplı listeler (K7–K10) bankaya girer ama ayar açılana kadar gece işi onları seçmez. Ayar Cloud Run ortam değişkeninden okunur, varsayılanı kapalıdır.

Eski uygulama sürümü bu listeleri oynayamaz. Bu yüzden sıra önemlidir:

1. `055_top10_son10_cevap_tipleri.sql` çalıştırılır (oyun oynanmayan bir saatte, 03.00–06.00) ve imaj yeniden yüklenir (9. adım). Yeni imaj `top10_cevaplari`'nın 055'te eklenen kolonlarına yazdığı için 055'ten önce yüklenmez.
2. Yeni uygulama sürümü Play'de yayına çıkar.
3. `uygulama_surumu.en_dusuk_surum_kodu` ayrı bir SQL dosyasıyla yeni sürüm koduna çekilir.
4. Ancak ondan sonra ayar açılır: Cloud Run → Jobs → `scoutiq-uretim` → **Edit** → Variables & Secrets → **Add variable**: ad `Top10__YeniTurlerAcik`, değer `true` (iki alt çizgi `Top10:YeniTurlerAcik` demektir). Ertesi günün sorusundan itibaren bu listeler de seçilebilir.

Geri almak için değişken `false` yapılır ya da silinir.

### FL Kariyer (`KariyerYoluAcik`)

FL Kariyer'in (Mod 6) üç modu (`kariyer_kolay`, `kariyer_orta`, `kariyer_zor`) sadece `KariyerYoluAcik` ortam değişkeni `true` iken üretilir ve beklenir; varsayılanı kapalıdır. Sıra: `066_kariyer_yollari.sql` ve `data_miner/kariyer_yollari.py` (yollar yazılmış, rapor onaylanmış) → `067_kariyer_yolu.sql` → imaj yeniden yüklenir (9. adım) → Cloud Run → Jobs → `scoutiq-uretim` → **Edit** → Variables & Secrets → **Add variable**: ad `KariyerYoluAcik`, değer `true`. Ertesi gün `gunluk_oyunlar`'da üç `kariyer_*` satırına bakılır. Önce yerelde `dotnet run -- --kariyer-onizleme` ile seçim ve yollar gözle kontrol edilebilir (yazmaz). Uygulama sürümü yayında değilken üretilen oyunlar zararsızdır. Geri almak için değişken `false` yapılır ya da silinir.

---

## Eksik oyuncu bildirimleri

Kullanıcılar Izgara, Bingo ve Top 10'un bitiş ekranından "doğru bildim, kabul etmedi" ya da "listede hata var", Kariyer'in bitiş ekranından "hatalı yol" bildirimi yapar (`056_cevap_bildirimleri.sql`, günde en fazla 10). Haftada bir **yerelde** (`backend/ScoutIQ.API` klasöründe):

```bash
dotnet run -- --bildirim-raporu                    # bildirimler.csv bu klasöre yazılır (başka dosya: --cikti yol.csv)
dotnet run -- --bildirim-karar bildirimler.csv     # karar ve not sütunlarını yazar
```

- Rapor durumu `yeni` olan bildirimleri (oyun, yer, oyuncu) gruplarına ayırır; çok bildirilen üstte. Her grubun ön kontrolü sunucuda hesaplanır: Izgara'da oyuncu iki başlığa da uyuyor mu (uymuyorsa bizdeki kulüpleri ve milli takımı), Bingo'da o kutuyla eşleşmesi var mı, Top 10'da listenin şablonu ve kaynağı, Kariyer'de sorunun yolu, cevabın bugünkü yolu, aynı yolu olanlar ve önerilen oyuncunun yolu ve imzası. Kariyer'de kabul edilen yol hataları `data_miner/kariyer_kulup_duzeltme.csv` ya da veri düzeltmesiyle çözülür.
- `bildirimler.csv`'de `karar` sütununa `kabul` ya da `red`, istenirse `not` sütununa karar notu yazılır. Boş karar atlanır.
- Kabul edilen veri eksikleri ayda bir "veri düzeltmeleri" SQL dosyasında toplanır (CLAUDE.md G bölümü); eksik kaynağın Transfermarkt mı yoksa bizim çekim mi olduğu dosyanın yorumuna yazılır. Geçmiş oyunların skoru değişmez.

---

## Geçiş planı

1. **Kurulum:** Branch birleşir, imaj yüklenir, iş kurulur (1–6. adımlar). Scheduler tetikleyicileri henüz **kurulmaz**.
2. **Önizleme:** İş bir önizleme bayrağıyla elle çalıştırılır. Veritabanına yazmaz.
   - Cloud Run → Jobs → `scoutiq-uretim` → **Execute with overrides** → Arguments: `--top10-onizleme`
   - Logda şunlar görülmelidir: "Türkiye'de bugün … hedef tarih …" satırında doğru günler (saat dilimi), oyuncu sayıları (bağlantı ve anahtar) ve bir Top 10 sorusu.
   - Bellek: Cloud Run → Jobs → Executions → Metrics'ten bakılır, gerekirse 6.3'teki ayar düşürülür.
3. **İlk gerçek çalışma:** İş parametresiz, elle bir kez çalıştırılır (**Execute**). Sonra iki şey kontrol edilir:
   - Supabase'de yarının 11 oyunu oluşmuştur: `select oyun_tipi from gunluk_oyunlar where tarih = (now() at time zone 'Europe/Istanbul')::date + 1;`
   - Uygulamada hâlâ bugünün oyunları görünür.
4. **Eski makine:** Scheduler tetikleyicileri kurulur (7. adım). Aynı gün `192.168.1.107`'deki eski backend **kapatılır**.
   - Eski backend gece yarısı çalışsa bile oyunlar zaten var olduğu için bir şey üretmez.
   - Yine de iki üreticinin aynı anda açık kalması istenmez.
5. **Kontrol:** İlk üç gün her akşam 20.00'den sonra **Logging → Logs Explorer**'da iki çalışmanın sonucuna bakılır.
   - Filtre: `resource.type="cloud_run_job" resource.labels.job_name="scoutiq-uretim"`
   - Son satır "Tamam: … 11 oyunun hepsi veritabanında" olmalıdır.
6. **Uyarı testi:** Bir kez bilerek başarısız bir çalışma yapılır ve uyarı e-postasının geldiği görülür.
   - **Execute with overrides** → Environment variables: `Supabase__Key` = `yanlis`. Bu çalışma yarının oyunlarını kontrol edemez ve 1 koduyla biter.
   - Override sadece o çalışma içindir, kalıcı ayar değişmez.

## Acil durum

20.00 çalışmasından sonra yarının bir oyunu hâlâ eksikse uyarı e-postası gelmiştir.

1. Logs Explorer'dan hata okunur. "HATA: … için N oyun eksik: …" satırı hangi oyunların eksik olduğunu söyler.
2. Sorun düzeltilir ve iş elle tekrar çalıştırılır (**Execute**).
   - Gece yarısı geçtiyse bugünün tarihi parametreyle verilir: **Execute with overrides** → Arguments: `--tarih 2026-11-21`.
