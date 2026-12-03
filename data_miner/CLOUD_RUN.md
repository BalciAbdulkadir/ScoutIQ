# Aylık güncel değer işinin Google Cloud Run'da kurulumu

Top 10'un "şu an" listeleri (P1–P4) sadece profili son 35 günde çekilmiş oyunculardan kurulur. Bu yüzden
`guncel_degerler.py` **her ayın 1'inde** kendiliğinden çalışır (3 Aralık 2026 kararı):

- **Cloud Scheduler** her ayın 1'inde 06.00'da (Türkiye saati) `scoutiq-guncel-degerler` işini başlatır.
- İş, Transfermarkt API'yi kendi içinde açar, değeri 5 M€ ve üstü ya da ünlü oyuncuların güncel kulübünü ve piyasa
  değerini çeker (~3–4 bin oyuncu, 30–60 dk), kapanır.
- **Uyarı e-postası iki yoldan gelir:**
  1. İş başarısız biterse: API açılmazsa ya da oyuncuların %10'undan fazlası çekilemezse (`HATA_SINIRI`).
  2. En son çekim 35 günden eskiyse: backend'in her akşamki 20.00 çalışması başarısız biter, log'da
     "Güncel piyasa değerleri ... 35 günden eski" yazar. İş hiç çalışmasa bile bu uyarı gelir.

Bu rehber `backend/CLOUD_RUN.md`'deki kurulumun (1–5. adımlar: faturalandırma, API'ler, bölge, `supabase-secret-key`,
`scoutiq` deposu) yapılmış olduğunu varsayar. Aynı `PROJE_ID` ve `BOLGE` kullanılır. Gizli bilgi bu dosyaya ve repoya
yazılmaz.

---

## İmajda ne var

| Parça | Kaynak |
|---|---|
| Transfermarkt API | `felipeall/transfermarkt-api`, repodaki `transfermarkt-api` alt modülüyle aynı commit (`93908b1`). API değişirse `Dockerfile`'daki `TM_API_COMMIT` güncellenir. |
| `main.py`, `guncel_degerler.py` | Bu klasör |
| `aylik_guncel_degerler.py` | Giriş noktası: API'yi açar, hazır olmasını bekler, `guncel_degerler.py`'yi çalıştırır, onun çıkış koduyla biter |

`.env` imaja girmez. Anahtar çalışırken Secret Manager'dan gelir.

## 1. Servis hesabı

1. **IAM & Admin → Service Accounts → Create**. Ad: `scoutiq-guncel-degerler`. Projeye rol **verilmez**.
2. Secret Manager → `supabase-secret-key` → **Permissions → Grant access**: `scoutiq-guncel-degerler` hesabına
   **Secret Manager Secret Accessor**.
3. İş oluşturulduktan sonra (3. adım), işin **Permissions** sekmesinden bu hesaba **Cloud Run Invoker** verilir.

## 2. İlk imaj

Repo kökünden; Docker ve `gcloud` kurulu, `gcloud auth login` ve `gcloud auth configure-docker BOLGE-docker.pkg.dev`
yapılmış olmalıdır:

```sh
docker build -t BOLGE-docker.pkg.dev/PROJE_ID/scoutiq/guncel-degerler:latest data_miner
docker push BOLGE-docker.pkg.dev/PROJE_ID/scoutiq/guncel-degerler:latest
```

Apple Silicon (ARM) bir Mac'te derlenirse `docker build`'e `--platform linux/amd64` eklenir.

## 3. İş

**Cloud Run → Jobs → Create job**:

| Ayar | Değer | Neden |
|---|---|---|
| Container image | `BOLGE-docker.pkg.dev/PROJE_ID/scoutiq/guncel-degerler:latest` | |
| Job name | `scoutiq-guncel-degerler` | |
| Region | `BOLGE` | |
| Number of tasks | 1 | |
| Memory | 1 GiB | API ve script birlikte çalışır |
| CPU | 1 | |
| Task timeout | 2 saat | Normal çalışma 30–60 dk |
| Max retries per task | 1 | Yeniden denemede son 7 günde çekilmiş oyuncular atlanır, kalanlar çekilir |
| Service account | `scoutiq-guncel-degerler` | |
| Variables & Secrets → Environment variable | `SUPABASE_URL` = Supabase proje adresi (`backend/ScoutIQ.API/appsettings.json`'daki `Supabase:Url`) | |
| Variables & Secrets → Secret exposed as environment variable | Ad: `SUPABASE_KEY`, secret: `supabase-secret-key`, sürüm: `latest` | `main.py` anahtarı bu değişkenden okur |

Komut ve argüman boş bırakılır.

## 4. İlk deneme (önemli)

Zamanlamayı kurmadan önce iş bir kez elle çalıştırılır:

```sh
gcloud run jobs execute scoutiq-guncel-degerler --region BOLGE --wait
```

Log'da `>> [i/N] Oyuncu: Kulüp, X M€` satırları akmalı ve sonda "İşlem hatasız tamamlandı" yazmalıdır.
**Transfermarkt, bulut sunucularının IP adreslerinden gelen istekleri engelleyebilir.** Log'da çoğu oyuncu için
"profil alınamadı" görünürse iş Google Cloud'da çalışamıyor demektir; bu durumda zamanlama kurulmaz ve celal'a
haber verilir (çekim yerelde elle sürer, 20.00 uyarısı 35 günü geçince yine gelir).

## 5. Zamanlama: her ayın 1'i

Cloud Run → Jobs → `scoutiq-guncel-degerler` → **Triggers → Add scheduler trigger**:

| Ad | Sıklık (cron) | Saat dilimi | Servis hesabı |
|---|---|---|---|
| `scoutiq-guncel-degerler-aylik` | `0 6 1 * *` | Europe/Istanbul (GMT+3) | `scoutiq-guncel-degerler` |

Saat 06.00: üretim işinin 18.00 ve 20.00 çalışmalarıyla çakışmaz. Her faturalandırma hesabına ayda 3 tetikleyici
ücretsizdir; üretim işinin iki tetikleyicisiyle birlikte bu üçüncüsüdür.

## 6. Başarısız çalışma uyarısı

`backend/CLOUD_RUN.md` 8. adımdaki uyarı politikası (`ScoutIQ üretim işi başarısız`) açılır ve filtresi iki işi de
kapsayacak şekilde değiştirilir:

- Filtre: `job_name` = `scoutiq-uretim` **ya da** `scoutiq-guncel-degerler` (konsolda "is one of"), `result = failed`

Ayrı bir politika da kurulabilir; koşul ve e-posta kanalı aynıdır.

## 7. Güncelleme

`data_miner`'da `main.py`, `guncel_degerler.py`, `aylik_guncel_degerler.py` ya da `Dockerfile` değişirse, değişiklik
`main`'e birleştikten sonra 2. adımdaki iki komut tekrar çalıştırılır ve:

```sh
gcloud run jobs update scoutiq-guncel-degerler --image BOLGE-docker.pkg.dev/PROJE_ID/scoutiq/guncel-degerler:latest --region BOLGE
```
