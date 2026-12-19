# data_miner

Transfermarkt API (Docker, `localhost:8000`) ve Wikipedia'dan veri çekip Supabase'e yazan scriptler. Hepsi bu klasörden,
`.venv` açıkken çalıştırılır; `.env`'de `SUPABASE_URL` ve `SUPABASE_KEY` olmalıdır. Yarıda kesilen (Ctrl+C) çekimler aynı
komutla kaldığı yerden devam eder.

## Sezon istatistikleri ve güncel değerler (Top 10, Adım 2)

Önce `supabase/migrations/049_sezon_istatistikleri.sql` çalıştırılmış olmalıdır. İlk kurulumda sırayla:

1. `python sezon_istatistikleri.py`: bütün oyuncuların sezon × kulüp × turnuva maç, gol, asist, dakika satırları.
   Uzun sürer (3–6 saat), gece boyu çalışabilir. Sadece script'in başındaki `BEYAZ_LISTE`'deki turnuvalar yazılır
   (6 lig, Avrupa ve dünya kupaları, 6 ülkenin kupaları); atlananların sayısı `sezon_atlanan_turnuvalar.log`'a yazılır.
   Veritabanı 450 MB'ı geçerse kendisi durur (`--boyut-siniri`).
2. `python guncel_degerler.py`: değeri 5 M€ ve üstü ya da ünlü oyuncuların güncel kulübü ve piyasa değeri (~30 dk).
3. `python sezon_kontrol.py`: kontrol raporu, `sezon_kontrol.txt`'ye de yazılır (repoya girmez).

## Wikipedia kaynaklı listeler (Top 10, Adım 4)

Önce `supabase/migrations/050_kaynakli_listeler.sql` çalıştırılmış olmalıdır. Sırayla:

1. `python kaynakli_listeler.py`: K1–K10, B2, B3 listelerini İngilizce Wikipedia'dan çekip `top10_kaynak_listeleri`'ne
   yazar (~15 dk). Listede olup bizde olmayan oyuncu, hoca ve kulüpler Transfermarkt'tan eklenir. Rapor
   `kaynakli_rapor.txt`'ye de yazılır (repoya girmez). `--dene` veritabanına hiçbir şey yazmadan sadece raporlar.
   K11 (Süper Lig tarihinde kulübün en çok gol atan 10 oyuncusu: Beşiktaş, Trabzonspor) Wikipedia'dan değil
   `oyuncu_sezon_istatistikleri`'nden hesaplanır (son biten sezon dahil); Transfermarkt'ta eksik sezonu olan oyuncunun
   değeri `kaynakli_sayfalar.json`'daki `duzeltmeler`'den gelir.
2. Yeni oyuncu eklendiyse: `python wikipedia.py`, `python milli_takimlar.py`, `python kademeler.py`.

Hatalı bir liste için önce `kaynakli_sayfalar.json`'da o listenin `sayfa`, `bolum` ya da `tablo` ayarı düzeltilip sadece o
aile tekrar çekilir: `python kaynakli_listeler.py --kod K4`. Sayfada uygun tablo hiç yoksa liste Adım 1'deki elle CSV ile
(`--top10-elle`, kaynak adresiyle) girilir.

## Forma numaraları (Top 10, Adım 7b)

Önce `supabase/migrations/057_forma_numaralari.sql` çalıştırılmış ve Transfermarkt API açık olmalıdır.

1. `python forma_numaralari.py`: 19 kulübün 2000/01'den son biten sezona Transfermarkt kadrolarındaki forma numaraları
   (~494 istek) ve 12 milli takımın Dünya Kupası, EURO ve Copa América kadrolarındaki 7 ve 10 numaralar (Wikipedia).
   `oyuncu_forma_numaralari`'na yazar. Rapor `forma_rapor.txt`'ye de yazılır (repoya girmez). `--dene` veritabanına
   yazmaz; `--kulup` / `--milli` sadece birini çeker; `--hepsi` çekilmiş kulüp-sezonları da yeniden çeker.
2. Yeni oyuncu eklendiyse: `python wikipedia.py`, `python milli_takimlar.py`, `python kademeler.py`.
3. Backend'de `dotnet run -- --top10-forma-kontrol`: Galatasaray ve Real Madrid F1, Brezilya F3 listeleri.

Kadrosu alınamayan kulüp-sezon raporda `!!` ile yazılır; tekrar çalıştırınca sadece eksikler çekilir. Gece işi kadrosu
olmayan kulüp-sezonu "veri eksik" sayar ve o kulübün listesini reddeder.

## Kariyeri sezon istatistiklerinden tamamlama

`kariyer_gecmisi` sezon kadrolarından (`main.py`) dolar. Devre arasında ayrılan oyuncu kadroda görünmez (ör. Álvaro
Morata, Milan 2024/25); Kesişim, Izgara ve Bingo'nun kulüp kontrolü sadece `kariyer_gecmisi`'ne baktığı için doğru cevap
yanlış sayılır. `kariyer_istatistikten_tamamla.py`, `oyuncu_sezon_istatistikleri`'nde maçı olup `kariyer_gecmisi`'nde
satırı olmayan oyuncu-kulüp çiftlerini bulur. Sadece 2000 ile bugünkü yıl arasındaki sezonlar ve `kulupler`'de olan
kulüpler sayılır (yeni kulüp eklenmez); yasaklı ülkelerin (İsrail) kulüpleri atlanır. Var olan satırlara dokunmaz,
tekrar çalıştırmak güvenlidir. Sırayla:

1. `python kariyer_istatistikten_tamamla.py`: sadece rapor. Eksik çiftler ("isim | kulüp | ilk–son sezon | maç")
   ekrana ve `kariyer_tamamla_rapor.txt`'ye (repoya girmez) yazılır; liste gözle kontrol edilir.
2. `python kariyer_istatistikten_tamamla.py --yaz`: eksik çiftleri `kariyer_sezon_ekle` ile yazar.
3. `python kademeler.py`: yeni satırların `mac_sayisi` burada dolar (kademe ve 20 maç sınırı onu kullanır).

Geçmiş skorlar değişmez. `sezon_istatistikleri.py --guncelle` ya da `toplu_cekim.py`'den sonra tekrar çalıştırılabilir.

## Düzenli bakım

| Ne zaman | Komut | Neden |
|---|---|---|
| Her ayın 1'i, kendiliğinden | `guncel_degerler.py` (Cloud Run işi `scoutiq-guncel-degerler`, kurulum: `CLOUD_RUN.md`) | Top 10 bankası "şu an en değerli" listelerini sadece `profil_cekim_tarihi` son 35 gün içindeyse üretir. Elle çalıştırmak gerekmez; en son çekim 35 günden eskiyse backend'in 20.00 çalışması uyarı e-postası gönderir. Yerelde elle de çalıştırılabilir: `python guncel_degerler.py`. |
| Her yaz, Haziran sonu | `python sezon_istatistikleri.py --guncelle` | Biten sezonun son hâli: son iki sezonda satırı olan oyuncular yeniden çekilir. |
| Ayda bir | `python kaynakli_listeler.py --kod K7,K8` | Hoca değişince son 10 hoca listeleri değişir. K7 ayrıca hoca dönemlerini (`HOCA_DONEMLERI`, H1) yeniler: biten dönem H1'e girer. |
| Her yaz, sezon bitince | `python forma_numaralari.py --kulup` | Biten sezonun kadro numaraları; çekilmezse F1/F2 listeleri "veri eksik" diye reddedilir. |
| Her büyük turnuvadan sonra | `python forma_numaralari.py --milli` | Yeni turnuva `TURNUVALAR`'a eklenir, sonra çekilir. |
| Her yaz, finallerden sonra | `python kaynakli_listeler.py` | Biten sezonun gol krallıkları, kupa finalleri ve Kopa/Yashin listeleri. |
| Yeni oyuncu eklenince | `python toplu_cekim.py` | Sezon istatistikleri dahil bütün adımlar yeni oyuncular için çalışır. |

## Kariyer yolları (FL Kariyer, Adım 1)

Önce `supabase/migrations/066_kariyer_yollari.sql` çalıştırılmış olmalıdır. `--kulupler` için Transfermarkt API açık
olmalıdır. Yol `transferler` tablosundan kurulur (`kariyer_gecmisi`'nden değil: orada küçük kulüpler, sıra, kiralık ve
aynı kulübe dönüş yok). Kurallar betiğin başındaki açıklamadadır. Sırayla:

1. `python kariyer_yollari.py --kulupler`: transferlerde geçen kulüpleri `kariyer_kulupleri`'ne yazar (sahte kulüpler,
   altyapı / B takımı → ana takım), soru adaylarının kulüplerinin logo ve ülkesini çözer. Uzun sürer, kaldığı yerden
   devam eder. Eşlenemeyen ekli kulüpler `kariyer_ana_takim_aday.csv`'ye yazılır.
2. `python kariyer_yollari.py --dene`: yolları hesaplar, yazmaz. `kariyer_rapor.txt`, `kariyer_tutarsiz.csv`,
   `kariyer_yollar.csv` (hiçbiri repoya girmez). Rapordaki en sık 30 kulüp (sahte kulüp kontrolü) ve 20 örnek ünlü yol
   gözle kontrol edilir. Uygun ünlü 250'nin altındaysa raporun başında uyarı vardır (celal'a sorulur).
3. Gerekirse `kariyer_kulup_duzeltme.csv`'ye düzeltme yazılır (`tm_id, ana_tm_id, sahte, isim, ulke`; boş `ana_tm_id`
   A takım, boş `sahte` hayır, boş `isim` otomatik ad, boş `ulke` değiştirme demektir) ve 1. adım tekrar çalıştırılır.
   Bu satırlar `kaynak = 'elle'` olur, betik isim, ana takım ve sahte alanlarına bir daha dokunmaz.
4. `python kariyer_yollari.py`: yolları ve özetleri yazar (`kariyer_yollari`, `kariyer_yolu_ozet`).

Tek oyuncu: `python kariyer_yollari.py --oyuncu 128223` (Morata) yolu adım adım yazdırır, yazmaz. Transfer
dönemlerinden sonra (2 Şubat, 2 Eylül civarı) `transferler.py`'den sonra 1, 2 ve 4. adımlar tekrar çalıştırılır;
geçmiş oyunlar etkilenmez.
