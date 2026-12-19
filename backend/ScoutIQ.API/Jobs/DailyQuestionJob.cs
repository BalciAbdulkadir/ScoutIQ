using System;
using System.Collections.Generic;
using System.Threading.Tasks;
using Supabase;
using ScoutIQ.API.Models;
using ScoutIQ.API.Oyunlar;
using System.Linq;
using static Supabase.Postgrest.Constants;
using Supabase.Postgrest.Interfaces;
using Supabase.Postgrest.Models;

namespace ScoutIQ.API.Jobs
{
    // Hedef günün oyunlarını üretir: her oyunun üç modu (kolay, orta, zor) ayrı günlük oyundur (kesisim_kolay,
    // bonservis_orta, izgara_zor, kariyer_kolay ...), Bingo ve Top 10 tek moddur. Kariyer sadece KariyerYoluAcik
    // açıkken üretilir. Kullanıcı her oyunda günde bunlardan yalnızca birini oynar (019_zorluk_modlari.sql). Hedef tarih normalde yarındır (UretimCalismasi): oyunlar akşamdan üretilir,
    // kullanıcıya Türkiye saatiyle 00.00'da açılır (gunluk_oyunlar okuma politikası, 002).
    // Tekrar ve sıra kuralları (Kesişim çift tekrarı, Top 10 tekrarı ve eksen sırası) hedef tarihe göre sayılır,
    // programın çalıştığı güne göre değil.
    public partial class DailyQuestionJob : IOyunUretici
    {
        private const int SayfaBoyutu = 1000; // Supabase tek istekte en fazla 1000 satır döndürür

        private readonly Client _supabaseClient;
        private readonly SayfaliOkuyucu _okuyucu;

        // Top 10: hoca / kulüp cevaplı ve son 10 türündeki listeler seçilebilir mi (appsettings Top10:YeniTurlerAcik,
        // varsayılan kapalı; Adım 6'da açılır)
        private readonly bool _top10YeniTurlerAcik;

        // FL Kariyer (Mod 6) üretilir mi (KariyerYoluAcik, varsayılan kapalı; 067 çalıştırıldıktan sonra açılır)
        private readonly bool _kariyerYoluAcik;

        public DailyQuestionJob(Client supabaseClient, bool top10YeniTurlerAcik = false, bool kariyerYoluAcik = false)
        {
            _supabaseClient = supabaseClient;
            _okuyucu = new SayfaliOkuyucu(supabaseClient);
            _top10YeniTurlerAcik = top10YeniTurlerAcik;
            _kariyerYoluAcik = kariyerYoluAcik;
        }

        public async Task Uret(DateTime tarih)
        {
            Console.WriteLine($"{tarih:yyyy-MM-dd} için Hub oyunları hazırlanıyor...");

            // Okunamazsa hata fırlatır: hiçbir oyun yasaklı içerik süzülmeden üretilmez
            await Yasakli();

            Dictionary<string, Kademe> kademeler;
            try
            {
                kademeler = await KademeleriOku();
            }
            catch (Exception ex)
            {
                Console.WriteLine($"Oyuncu kademeleri okunamadı, oyun üretilmedi: {ex.Message}");
                return;
            }

            // Oyunlar ayrı ayrı denenir: birinde hata olursa diğeri yine üretilir. Eksik kalan oyun, çalışmanın sonundaki
            // kontrolde yakalanır ve program başarısız biter (UretimCalismasi).
            try
            {
                await UretKesisimOyunlari(tarih, kademeler);
            }
            catch (Exception ex)
            {
                Console.WriteLine($"Kesişim: hata oluştu: {ex.Message}");
            }

            try
            {
                await UretBonservisOyunlari(tarih, kademeler);
            }
            catch (Exception ex)
            {
                Console.WriteLine($"Bonservis: hata oluştu: {ex.Message}");
            }

            try
            {
                await UretIzgaraOyunlari(tarih, kademeler);
            }
            catch (Exception ex)
            {
                Console.WriteLine($"Izgara: hata oluştu: {ex.Message}");
            }

            try
            {
                await UretBingoOyunlari(tarih, kademeler);
            }
            catch (Exception ex)
            {
                Console.WriteLine($"Bingo: hata oluştu: {ex.Message}");
            }

            try
            {
                await UretTop10Oyunu(tarih, kademeler);
            }
            catch (Exception ex)
            {
                Console.WriteLine($"Top 10: hata oluştu: {ex.Message}");
            }

            if (_kariyerYoluAcik)
            {
                try
                {
                    await UretKariyerOyunlari(tarih, kademeler);
                }
                catch (Exception ex)
                {
                    Console.WriteLine($"Kariyer: hata oluştu: {ex.Message}");
                }
            }
            else
            {
                Console.WriteLine("Kariyer: kapalı (KariyerYoluAcik), üretilmedi.");
            }
        }

        public async Task<HashSet<string>> MevcutOyunTipleri(DateTime tarih)
        {
            var oyunlar = (await _supabaseClient.From<GunlukOyun>()
                .Select("id, oyun_tipi")
                .Filter("tarih", Operator.Equals, tarih.ToString("yyyy-MM-dd"))
                .Get()).Models;
            return oyunlar.Select(o => o.OyunTipi).ToHashSet();
        }

        // ---------------- Top 10 ----------------

        // Top 10'un zorluk modu yoktur: günde tek soru (oyun_tipi 'top10'). Cevap listesi soru verisine yazılmaz,
        // uygulamaya kapalı top10_cevaplari tablosunda tutulur (029_top10.sql).
        public const string Top10OyunTipi = "top10";

        // Canlı hesap: bankada seçilebilir liste yoksa son çare (Top10SoruSecici, A bloğundaki kurallar)
        private async Task UretTop10Canli(DateTime tarih, Dictionary<string, Kademe> kademeler)
        {
            var veri = await Top10VerisiniOku();
            var soru = await Top10SorusunuSec(tarih, veri, kademeler);
            if (soru == null)
            {
                // Kurallara uyan soru yoksa boş ya da kurala uymayan soru yayınlanmaz
                Console.WriteLine($"HATA: Top 10 için kurallara uyan soru kurulamadı, {tarih:yyyy-MM-dd} için Top 10 yayınlanmadı.");
                return;
            }

            var oyun = await OyunuYaz(Top10OyunTipi, tarih, Top10SoruVerisi(soru, veri));
            if (oyun == null) return;

            // Cevaplar yazılamazsa oyun cevapsız kalır: silinir, bir sonraki çalıştırmada yeniden üretilir
            try
            {
                await _supabaseClient.From<Top10Cevabi>().Insert(soru.Satirlar.Select(s => new Top10Cevabi
                {
                    OyunId = oyun.Id,
                    Sira = s.Sira,
                    OyuncuId = s.OyuncuId,
                    OyuncuIsim = veri.Oyuncular[s.OyuncuId].Isim,
                    Deger = s.Deger,
                    DegerMetni = s.DegerAnahtarli
                }).ToList());
                await _supabaseClient.From<Top10SorusuKaydi>().Insert(new Top10SorusuKaydi
                {
                    OyunId = oyun.Id,
                    Tarih = tarih,
                    Sablon = soru.Sablon,
                    Anahtar = soru.Anahtar,
                    Eksen = soru.Eksen
                });
            }
            catch
            {
                await _supabaseClient.From<GunlukOyun>().Where(g => g.Id == oyun.Id).Delete();
                throw;
            }

            Top10Yaz(soru, veri, kademeler);
        }

        private async Task<Top10SoruSecici.Soru?> Top10SorusunuSec(DateTime tarih, Top10SoruSecici.Veri veri, Dictionary<string, Kademe> kademeler)
        {
            // Tekrar ve çeşitlilik kuralları için son TekrarGunu günün soruları
            var gecmis = await Top10GecmisiniOku(tarih.AddDays(-Top10SoruSecici.TekrarGunu));

            var sonuc = new Top10SoruSecici(yasakli: await Yasakli()).Sec(tarih, veri, kademeler, gecmis);
            Console.WriteLine($"Top 10: {veri.Transferler.Count} bedelli transfer, {veri.BallonDor.Count} Ballon d'Or satırı, " +
                              $"son {Top10SoruSecici.TekrarGunu} günde {gecmis.Count} soru; {sonuc.DenenenSayisi} aday denendi" +
                              (sonuc.Soru == null ? "." : $", kolaylık skoru {sonuc.Soru.Skor:0}" +
                                  (sonuc.EsnetmeAdimi > 0 ? $", esnetme adımı {sonuc.EsnetmeAdimi}." : ".")));
            foreach (var uyari in sonuc.Uyarilar)
            {
                Console.WriteLine($"Uyarı: {uyari}");
            }
            return sonuc.Soru;
        }

        // Verilen günden itibaren sorulmuş Top 10 soruları
        private async Task<List<Top10SoruSecici.Gecmis>> Top10GecmisiniOku(DateTime baslangic)
        {
            try
            {
                return (await HepsiniOku<Top10SorusuKaydi>("oyun_id, tarih, sablon, anahtar, eksen", g => g.OyunId,
                        s => s.Filter("tarih", Operator.GreaterThanOrEqual, baslangic.ToString("yyyy-MM-dd")), anahtarKolon: "oyun_id"))
                    .Select(g => new Top10SoruSecici.Gecmis(g.Sablon, g.Anahtar, g.Eksen, g.Tarih.Date))
                    .ToList();
            }
            catch (Exception ex)
            {
                // Tablo yoksa (029 çalıştırılmamışsa) önizleme yine çalışır; oyun üretimi cevapları yazarken durur
                Console.WriteLine($"Uyarı: Önceki Top 10 soruları okunamadı (029_top10.sql çalıştırıldı mı?): {ex.Message}");
                return new List<Top10SoruSecici.Gecmis>();
            }
        }

        private async Task<Top10SoruSecici.Veri> Top10VerisiniOku()
        {
            var kulupler = await KulupleriOku();

            // Kiralık ve bedelsiz transferler sayılmaz: sadece bedelli transferler okunur
            // Top 10'un verisi yasaklı oyuncudan süzülmez: yasaklı satırı olan liste reddedilir (YasakliIcerik)
            var transferler = (await HepsiniOku<TransferKaydi>("id, oyuncu_id, eski_kulup_tm_id, yeni_kulup_tm_id, tarih, sezon, tip, bedel",
                    t => t.Id, s => s.Filter("tip", Operator.Equals, "transfer").Filter("bedel", Operator.GreaterThan, "0"), yasakliyiAt: false))
                .Select(t => new Top10SoruSecici.Transfer(t.OyuncuId, t.EskiKulupTmId, t.YeniKulupTmId, t.Tarih, t.Sezon, t.Bedel ?? 0))
                .ToList();

            var oyuncular = (await HepsiniOku<Oyuncu>("id, isim, uyruk", o => o.Id, yasakliyiAt: false))
                .ToDictionary(o => o.Id, o => new Top10SoruSecici.OyuncuBilgisi(o.Isim, o.Uyruk));

            // Ballon d'Or yoksa (028 çalıştırılmamışsa) o şablon atlanır, diğerleri üretilir
            var ballonDor = new List<Top10SoruSecici.BallonDorSatiri>();
            try
            {
                ballonDor = (await HepsiniOku<BallonDorSiralamasi>("id, yil, sira, oyuncu_id, puan, yuzde", b => b.Id.ToString(), yasakliyiAt: false))
                    .Select(b => new Top10SoruSecici.BallonDorSatiri(b.Yil, b.Sira, b.OyuncuId, b.Puan, b.Yuzde))
                    .ToList();
            }
            catch (Exception ex)
            {
                Console.WriteLine($"Uyarı: Ballon d'Or sıralamaları okunamadı (028_ballon_dor.sql çalıştırıldı mı?): {ex.Message}");
            }

            return new Top10SoruSecici.Veri(kulupler, transferler, oyuncular, ballonDor, await BilinirlikSiralariniOku());
        }

        // Uygulama başlığı ve her satırın bayrağını gösterir; değeri sayı olan şablonlarda satırın değeri de ipucudur
        // (Top10SoruSecici.DegerIpucu). Oyuncu id'si ve ismi soru verisine yazılmaz.
        private static object Top10SoruVerisi(Top10SoruSecici.Soru soru, Top10SoruSecici.Veri veri)
        {
            bool degerIpucu = Top10SoruSecici.DegerIpucuVar(soru.Sablon);
            return new
            {
                sablon = soru.Sablon,
                baslik = soru.Baslik,
                alt_baslik = soru.AltBaslik,
                // Dil anahtarları (Metinler): yeni sürüm bunları okur, Türkçe alanlar eski sürümler içindir
                baslik_metni = soru.BaslikAnahtarli,
                alt_baslik_metni = soru.AltBaslikAnahtarli,
                // Canlı hesap sadece oyuncu cevaplı sıralama listesi üretir (055: uygulama alanı okur)
                liste_turu = Top10Banka.Sirala,
                cevap_tipi = Top10Banka.CevapOyuncu,
                satirlar = soru.Satirlar.Select(s =>
                {
                    var ulke = veri.Oyuncular[s.OyuncuId].Uyruk;
                    var satir = new Dictionary<string, object?>
                    {
                        ["sira"] = s.Sira,
                        ["ulke"] = ulke,
                        ["bayrak"] = ulke == null ? null : Logolar.Bayrak(ulke),
                    };
                    if (degerIpucu) satir["deger"] = s.Deger;
                    if (degerIpucu) satir["deger_metni"] = s.DegerAnahtarli;
                    return satir;
                }).ToList()
            };
        }

        // "   3. Osimhen (Nigeria, ünlü #42) - 75 M€"
        private static void Top10Yaz(Top10SoruSecici.Soru soru, Top10SoruSecici.Veri veri, Dictionary<string, Kademe> kademeler)
        {
            Console.WriteLine($"   [{soru.Sablon}] {soru.Baslik}" + (soru.AltBaslik == null ? "" : $" ({soru.AltBaslik})") +
                              $" · kolaylık skoru {soru.Skor:0}");
            foreach (var s in soru.Satirlar)
            {
                var oyuncu = veri.Oyuncular[s.OyuncuId];
                var kademe = kademeler.TryGetValue(s.OyuncuId, out var k) ? ZorlukDagilimi.Metin(k) : "havuz dışı";
                var sira = veri.BilinirlikSirasi.TryGetValue(s.OyuncuId, out var n) ? $" #{n}" : "";
                Console.WriteLine($"   {s.Sira,2}. {oyuncu.Isim} ({oyuncu.Uyruk}, {kademe}{sira}) - {s.Deger}");
            }
        }

        // Soru havuzundaki oyuncuların (bilinirlik skoru olanlar) bilinirlik sırası: oyuncu id -> sıra (1 en bilinen).
        // Eşit skorda id sırası (ordinal) kullanılır.
        private async Task<Dictionary<string, int>> BilinirlikSiralariniOku()
        {
            var skorlar = await HepsiniOku<Oyuncu>("id, bilinirlik", o => o.Id,
                s => s.Filter("bilinirlik", Operator.GreaterThanOrEqual, "0")); // skoru olanlar: soru havuzu
            return skorlar
                .OrderByDescending(o => o.Bilinirlik).ThenBy(o => o.Id, StringComparer.Ordinal)
                .Select((o, i) => (o.Id, Sira: i + 1))
                .ToDictionary(x => x.Id, x => x.Sira);
        }

        // ---------------- Bingo ----------------

        // Bingo'nun zorluk modu yoktur: günde tek kart (oyun_tipi 'bingo')
        private async Task UretBingoOyunlari(DateTime tarih, Dictionary<string, Kademe> kademeler)
        {
            if (await OyunVarMi(BingoSoruSecici.OyunTipi, tarih))
            {
                Console.WriteLine($"bingo: {tarih:yyyy-MM-dd} için oyun zaten var, atlanıyor.");
                return;
            }

            var (adaylar, yeniKategoriler) = await BingoAdaylari();
            var kart = new BingoSoruSecici(yeniKategoriler: yeniKategoriler).Sec(adaylar, kademeler, await BingoEkBilinenleri(kademeler));
            if (kart == null)
            {
                Console.WriteLine("Uyarı: Bingo için kurallara uyan kart kurulamadı.");
                return;
            }

            var oyun = await OyunuYaz(BingoSoruSecici.OyunTipi, tarih, await BingoSoruVerisi(kart));
            if (oyun == null) return;

            // Eşleşmeler yazılamazsa oyun cevapsız kalır: silinir, bir sonraki çalıştırmada yeniden üretilir
            try
            {
                await _supabaseClient.From<BingoEslesmesi>().Insert(kart.Eslesmeler
                    .Select((h, i) => new BingoEslesmesi { OyunId = oyun.Id, Sira = i + 1, Hucreler = h })
                    .ToList());
            }
            catch
            {
                await _supabaseClient.From<GunlukOyun>().Where(g => g.Id == oyun.Id).Delete();
                throw;
            }

            BingoKartiniYaz(kart, kademeler);
        }

        public const int BingoOnizlemeDenemesi = 30;

        // Veritabanına yazmadan BingoOnizlemeDenemesi kart dener; kaç tanesinin kurulamadığını, kartlardaki en yüksek
        // deste havuzu kesişim oranını ve ilk kartı yazar:
        // dotnet run -- --bingo-onizleme
        public async Task BingoOnizleme()
        {
            var kademeler = await KademeleriOku();
            var (adaylar, yeniKategoriler) = await BingoAdaylari();
            var ekBilinenler = await BingoEkBilinenleri(kademeler);
            Console.WriteLine($"\nBingo önizleme (veritabanına yazılmadı), {BingoOnizlemeDenemesi} deneme:");

            var kartlar = new List<BingoSoruSecici.BingoKarti>();
            for (int i = 0; i < BingoOnizlemeDenemesi; i++)
            {
                var kart = new BingoSoruSecici(yeniKategoriler: yeniKategoriler).Sec(adaylar, kademeler, ekBilinenler);
                if (kart != null) kartlar.Add(kart);
            }
            Console.WriteLine($"   {BingoOnizlemeDenemesi} denemede {BingoOnizlemeDenemesi - kartlar.Count} kart kurulamadı.");
            if (kartlar.Count == 0) return;

            var kesisimler = kartlar.Select(k => BingoSoruSecici.EnYuksekKesisim(k, adaylar, kademeler, ekBilinenler)).ToList();
            var enYuksek = kesisimler.MaxBy(k => k.Oran);
            Console.WriteLine($"   Kartlardaki en yüksek kesişim oranı: %{enYuksek.Oran * 100:0} ({enYuksek.A?.Isim} x {enYuksek.B?.Isim}); " +
                              $"kart başına en yüksek oranların ortalaması %{kesisimler.Average(k => k.Oran) * 100:0}.");
            var cikanlar = kartlar.SelectMany(k => k.Hucreler).GroupBy(h => h.Tip).OrderBy(g => g.Key)
                .Select(g => $"{g.Key}: {g.Select(h => h.Anahtar).Distinct().Count()} farklı");
            Console.WriteLine($"   Kartlarda çıkan kategoriler: {string.Join(", ", cikanlar)}.");
            if (yeniKategoriler)
                Console.WriteLine($"   Kıta kutusu olan kart: {kartlar.Count(k => k.Hucreler.Any(h => h.Tip == BingoSoruSecici.KategoriTipi.Kita))}, " +
                                  $"80 M€+ kutusu olan kart: {kartlar.Count(k => k.Hucreler.Any(h => h.Tip == BingoSoruSecici.KategoriTipi.Transfer))} " +
                                  $"({kartlar.Count} kartta).");
            BingoKartiniYaz(kartlar[0], kademeler);
        }

        // Desteye ek oyuncu olarak girebilen bilinen oyuncular: bilinirlik sırasında ilk EkOyuncuSiraSiniri oyuncunun
        // içinde olup kademesi bilinen olanlar. Kademesi elle değiştirilmiş oyuncular da sırasına göre değerlendirilir.
        private async Task<HashSet<string>> BingoEkBilinenleri(Dictionary<string, Kademe> kademeler)
        {
            var ekBilinenler = (await BilinirlikSiralariniOku())
                .Where(o => o.Value <= BingoSoruSecici.EkOyuncuSiraSiniri)
                .Where(o => kademeler.TryGetValue(o.Key, out var k) && k == Kademe.Bilinen)
                .Select(o => o.Key)
                .ToHashSet();
            Console.WriteLine($"Bingo ek oyuncuları: ünlüler ve ilk {BingoSoruSecici.EkOyuncuSiraSiniri} sıradaki {ekBilinenler.Count} bilinen oyuncu.");
            return ekBilinenler;
        }

        // Bütün kategoriler, kendilerine uyan oyuncularla. Kulüpte oyuncu, kulüpte yeterince maça çıkmışsa kartı kurarken
        // kullanılır (KariyerGecmisi.SoruyaUygun); ligde o ligde en az BingoSoruSecici.MinLigMaci lig maçı yapmışsa
        // (sezon istatistikleri). Cevap olarak bütün kayıtlar kabul edilir.
        // BingoYeniKategorilerAcik açıksa kıta ve 80 M€+ transfer kategorileri de eklenir (Bingo-2); verisi okunamazsa
        // uyarı yazılır ve kart bugünkü dağılımla kurulur. Dönen bayrak: yeni kategoriler kullanılacak mı.
        private async Task<(List<BingoSoruSecici.Aday> Adaylar, bool YeniKategoriler)> BingoAdaylari()
        {
            var kulupler = await KulupleriOku();
            var bingoKulupleri = kulupler.Where(k => KesisimSoruSecici.Kulupler.ContainsKey(k.TransfermarktId)
                                                     && KulupKademeleri.BingodaCikar(k.Kademe)).ToList();
            var kariyer = await KulupKariyerleri(bingoKulupleri.Select(k => k.Id).ToHashSet());
            var milliKariyer = await TumMilliTakimKariyeri();
            var kulupLigleri = await BingoKulupLigleriniOku(bingoKulupleri);

            var adaylar = new List<BingoSoruSecici.Aday>();
            var kulupKayitlari = kariyer.GroupBy(k => k.KulupId).ToDictionary(g => g.Key, g => g.ToList());

            // Büyük ve baş altı kulüpler; kartta baş altı kulüp sayısı sınırlıdır (BingoSoruSecici.MaxBasAltiKulup)
            foreach (var kulup in bingoKulupleri.Where(k => kulupKayitlari.ContainsKey(k.Id)))
            {
                var kayitlar = kulupKayitlari[kulup.Id];
                adaylar.Add(new(new(BingoSoruSecici.KategoriTipi.Kulup, kulup.TransfermarktId,
                        KesisimSoruSecici.Kulupler[kulup.TransfermarktId], kulup.Id, kulup.LogoUrl,
                        BasAlti: kulup.Kademe == KulupKademeleri.BasAlti, Lig: kulupLigleri.GetValueOrDefault(kulup.TransfermarktId)),
                    kayitlar.Select(k => k.OyuncuId).ToHashSet(), kayitlar.Where(k => k.SoruyaUygun).Select(k => k.OyuncuId).ToHashSet()));
            }

            // Lig: sezon istatistiklerinden (kulübün bugünkü ligine bakılmaz). Okunamazsa ya da tablo boşsa kart kurulmaz;
            // eksik oyun çalışmanın sonundaki kontrolde yakalanır (UretimCalismasi).
            adaylar.AddRange(BingoSoruSecici.LigAdaylari(await LigOyunculariniOku(BingoSoruSecici.MinLigMaci), Logolar.Lig));

            // Kıta ve transfer verisi (Bingo-2): ayar kapalıysa ya da okunamazsa null
            KitaVeTransferVerisi? yeniVeri = null;
            if (!BingoSoruSecici.YeniKategorilerAcik(Environment.GetEnvironmentVariable("BingoYeniKategorilerAcik")))
                Console.WriteLine("Bingo: yeni kategoriler kapalı (BingoYeniKategorilerAcik), kıta ve 80 M€+ transfer kutusu yok.");
            else
            {
                try
                {
                    yeniVeri = await KitaVeTransferVerisiniOku();
                }
                catch (Exception ex)
                {
                    Console.WriteLine($"Uyarı: Bingo'nun kıta ve transfer verisi okunamadı (054_izgara_yeni_basliklar.sql çalıştırıldı mı?), " +
                                      $"kart bugünkü dağılımla kurulacak: {ex.Message}");
                }
            }

            var kitasizUlkeler = new List<string>();
            var yasakli = await Yasakli();
            foreach (var g in milliKariyer.GroupBy(m => m.MilliTakimTmId).Where(g => IzgaraSoruSecici.OrtaMilliTakimlar.ContainsKey(g.Key)))
            {
                var oyuncular = g.Select(m => m.OyuncuId).ToHashSet();
                var ulke = g.First().MilliTakimIsim;
                // Yasaklı ülkenin milli takımı kutu olmaz (058); o ülkenin oyuncuları başka kutulara uymaya devam eder
                if (yasakli.UlkeYasakli(ulke)) continue;
                // Ülkenin kıtası: milli takım ile kendi kıtası aynı karta konmaz (kapsama kuralı)
                string? kita = null;
                if (yeniVeri != null && !yeniVeri.Kitalar.TryGetValue(ulke, out kita)) kitasizUlkeler.Add(ulke);
                adaylar.Add(new(new(BingoSoruSecici.KategoriTipi.Milli, g.Key, IzgaraSoruSecici.OrtaMilliTakimlar[g.Key],
                    LogoUrl: Logolar.Bayrak(ulke), Kita: kita, Ulke: ulke), oyuncular, oyuncular));
            }
            if (kitasizUlkeler.Count > 0)
                Console.WriteLine($"Uyarı: ulke_kitalari'nda olmayan milli takımlar (kıta kapsama kuralı bunlara uygulanmaz): " +
                                  string.Join(", ", kitasizUlkeler));

            foreach (var b in await BasariKategorileriniOku())
            {
                adaylar.Add(new(new(BingoSoruSecici.KategoriTipi.Basari, b.Anahtar, b.Isim, LogoUrl: Logolar.Basari(b.Anahtar)), b.Oyuncular, b.Oyuncular));
            }

            if (yeniVeri != null)
                adaylar.AddRange(BingoSoruSecici.YeniKategoriAdaylari(yeniVeri.Uyruklar, yeniVeri.Kitalar, yeniVeri.Transferler));

            Console.WriteLine($"Bingo kategorileri: {adaylar.GroupBy(a => a.Kategori.Tip).Select(g => $"{g.Count()} {g.Key}").Aggregate((a, b) => $"{a}, {b}")}.");
            return (adaylar, yeniVeri != null);
        }

        // Kıta ve transfer başlıklarının verisi (Izgara ve Bingo ortak, 054):
        //   Uyruklar: oyuncu -> uyruk; Kitalar: uyruk -> kıta (ulke_kitalari); Transferler: bedeli en az 80 M€ transferi olanlar
        private record KitaVeTransferVerisi(Dictionary<string, string> Uyruklar, Dictionary<string, string> Kitalar, HashSet<string> Transferler);

        private async Task<KitaVeTransferVerisi> KitaVeTransferVerisiniOku()
        {
            var uyruklar = (await HepsiniOku<Oyuncu>("id, uyruk", o => o.Id))
                .Where(o => !string.IsNullOrEmpty(o.Uyruk)).ToDictionary(o => o.Id, o => o.Uyruk!);
            var kitalar = (await _supabaseClient.From<UlkeKitasi>().Select("ulke, kita").Get()).Models
                .ToDictionary(k => k.Ulke, k => k.Kita);
            var transferler = (await HepsiniOku<TransferKaydi>("id, oyuncu_id, bedel", t => t.Id,
                    s => s.Filter("bedel", Operator.GreaterThanOrEqual, IzgaraSoruSecici.TransferEsigi.ToString())))
                .Select(t => t.OyuncuId).ToHashSet();
            return new KitaVeTransferVerisi(uyruklar, kitalar, transferler);
        }

        // Liglerin oyuncuları, sezon istatistiklerinden (izgara_lig_oyunculari, 054; Izgara ve Bingo ortak):
        // lig kodu -> (o ligde en az 1 lig maçı olanlar, en az minMac lig maçı olanlar). Tablo boşsa satır gelmez.
        private async Task<Dictionary<string, (HashSet<string> Oyuncular, HashSet<string> Oynayanlar)>> LigOyunculariniOku(int minMac)
        {
            var ligler = new Dictionary<string, (HashSet<string>, HashSet<string>)>();
            var cevap = await _supabaseClient.Rpc("izgara_lig_oyunculari", new Dictionary<string, object>
            {
                ["p_ligler"] = BingoSoruSecici.Ligler.Keys.ToArray(),
                ["p_min_mac"] = minMac
            });
            using var json = System.Text.Json.JsonDocument.Parse(cevap.Content ?? "[]");
            var yasakli = await Yasakli();
            HashSet<string> Idler(System.Text.Json.JsonElement e) => e.ValueKind == System.Text.Json.JsonValueKind.Array
                ? yasakli.Suz(e.EnumerateArray().Select(x => x.GetString()!))
                : new HashSet<string>();
            foreach (var satir in json.RootElement.EnumerateArray())
                ligler[satir.GetProperty("turnuva_id").GetString()!] = (Idler(satir.GetProperty("oyuncular")), Idler(satir.GetProperty("oynayanlar")));
            return ligler;
        }

        // Bingo kulüplerinin ligi (kapsama kuralı): kulübün sezon tablosunda en çok sezon geçirdiği lig
        // (BingoSoruSecici.KulupLigleri). Sadece bu kulüplerin üst lig satırları okunur (SayfaliOkuyucu). Okunamazsa ya da
        // okunan satır sayısı tutmazsa hata verilir: Bingo o çalışmada üretilmez, eksik oyun kontrolü yakalar (UretimCalismasi).
        private async Task<Dictionary<string, string?>> BingoKulupLigleriniOku(List<Kulup> bingoKulupleri)
        {
            var bugunku = bingoKulupleri.GroupBy(k => k.TransfermarktId).ToDictionary(g => g.Key, g => g.First().Lig);
            var kulupIdleri = bugunku.Keys.Cast<object>().ToList();
            var ligler = BingoSoruSecici.Ligler.Keys.Cast<object>().ToList();
            var satirlar = (await _okuyucu.Oku("oyuncu_id, sezon, kulup_tm_id, turnuva_id", SezonAnahtari,
                    s => s.Filter("kulup_tm_id", Operator.In, kulupIdleri).Filter("turnuva_id", Operator.In, ligler)))
                .Select(r => (r.KulupTmId.ToString(System.Globalization.CultureInfo.InvariantCulture), r.Sezon, r.TurnuvaId))
                .ToList();

            var sonuc = BingoSoruSecici.KulupLigleri(satirlar, bugunku);
            var farkli = sonuc.Where(k => k.Value != bugunku[k.Key]).Select(k => $"{KesisimSoruSecici.Kulupler[k.Key]} ({bugunku[k.Key]} -> {k.Value})").ToList();
            Console.WriteLine($"Bingo: {bugunku.Count} kulübün ligi {satirlar.Count} sezon satırından bulundu" +
                              (farkli.Count == 0 ? "." : $"; bugünkü liginden farklı olanlar: {string.Join(", ", farkli)}."));
            return sonuc;
        }

        private record BasariVerisi(string Anahtar, string Isim, HashSet<string> Oyuncular);

        private static readonly SayfaliOkuyucu.Kolon<OyuncuBasarisi>[] BasariAnahtari =
        {
            new("oyuncu_id", b => b.OyuncuId), new("baslik", b => b.Baslik), new("kulup_tm_id", b => b.KulupTmId),
        };

        // Başarı kategorileri (basari_kategorileri, Bingo ve Izgara'nın tek kaynağı) ve kazananları, tablodaki sırayla
        private async Task<List<BasariVerisi>> BasariKategorileriniOku()
        {
            var kategoriler = (await _supabaseClient.From<BasariKategorisi>().Select("anahtar, isim, tm_basliklari, sira").Get()).Models
                .OrderBy(k => k.Sira).ToList();

            var sonuc = new List<BasariVerisi>();
            foreach (var kategori in kategoriler)
            {
                // oyuncu_basarilari'nın birincil anahtarı (oyuncu_id, baslik, kulup_tm_id), 015
                var basliklar = kategori.TmBasliklari.Cast<object>().ToList();
                var oyuncular = (await Yasakli()).Suz(await _okuyucu.Oku("oyuncu_id, baslik, kulup_tm_id", BasariAnahtari,
                        s => s.Filter("baslik", Operator.In, basliklar)))
                    .Select(s => s.OyuncuId).ToHashSet();
                sonuc.Add(new BasariVerisi(kategori.Anahtar, kategori.Isim, oyuncular));
            }
            return sonuc;
        }

        // Uygulama kutuları ve desteyi gösterir. Hangi oyuncunun hangi kutuya uyduğu soru verisinde yoktur.
        private async Task<object> BingoSoruVerisi(BingoSoruSecici.BingoKarti kart)
        {
            var idler = kart.Deste.Cast<object>().ToList();
            var oyuncular = (await _supabaseClient.From<Oyuncu>()
                    .Select("id, isim, foto_url")
                    .Filter("id", Operator.In, idler)
                    .Get()).Models
                .ToDictionary(o => o.Id);

            return new
            {
                hucreler = kart.Hucreler.Select(BingoSoruSecici.HucreVerisi).ToList(),
                oyuncular = kart.Deste.Select(id => new
                {
                    id,
                    isim = oyuncular[id].Isim,
                    foto = oyuncular[id].FotoUrl
                }).ToList()
            };
        }

        private static void BingoKartiniYaz(BingoSoruSecici.BingoKarti kart, Dictionary<string, Kademe> kademeler)
        {
            for (int s = 0; s < BingoSoruSecici.SatirSayisi; s++)
            {
                var satir = Enumerable.Range(0, BingoSoruSecici.SutunSayisi).Select(t => $"{kart.Hucreler[s * BingoSoruSecici.SutunSayisi + t].Isim,-24}");
                Console.WriteLine($"   {string.Join("", satir)}");
            }
            var sayilar = kart.Deste.GroupBy(o => kademeler[o]).OrderBy(g => g.Key).Select(g => $"{g.Count()} {ZorlukDagilimi.Metin(g.Key)}");
            Console.WriteLine($"   Deste: {string.Join(", ", sayilar)}; oyuncu başına uyduğu kutu: {string.Join(" ", kart.Eslesmeler.Select(e => e.Length))}");
        }

        // Soru havuzundaki oyuncuların kademeleri: oyuncu id -> kademe. Elle düzeltme (kademe_override) doluysa o geçerlidir.
        // Elle düzeltmeler havuz dışındaki oyuncuları da havuza alabildiği için bütün oyuncular okunur.
        private async Task<Dictionary<string, Kademe>> KademeleriOku()
        {
            var kademeler = new Dictionary<string, Kademe>();
            foreach (var o in await HepsiniOku<Oyuncu>("id, kademe, kademe_override", o => o.Id))
            {
                var kademe = ZorlukDagilimi.Coz(o.Kademe, o.KademeOverride);
                if (kademe != null) kademeler[o.Id] = kademe.Value;
            }

            var sayilar = kademeler.Values.GroupBy(k => k).ToDictionary(g => g.Key, g => g.Count());
            Console.WriteLine($"Kademeler: {sayilar.GetValueOrDefault(Kademe.Unlu)} ünlü, {sayilar.GetValueOrDefault(Kademe.Bilinen)} bilinen, " +
                              $"{sayilar.GetValueOrDefault(Kademe.Diger)} diğer oyuncu.");
            if (kademeler.Count == 0)
            {
                throw new InvalidOperationException("Hiçbir oyuncunun kademesi yok (data_miner/kademeler.py çalıştırılmamış).");
            }
            return kademeler;
        }

        // ---------------- Izgara ----------------

        private async Task UretIzgaraOyunlari(DateTime tarih, Dictionary<string, Kademe> kademeler)
        {
            var eksikler = await EksikModlar("izgara", tarih);
            if (eksikler.Count == 0) return;

            var veri = await IzgaraVerisiniOku();
            var ekBasliklar = await IzgaraEkBasliklariniOku();
            var gecmis = await IzgaraGecmisiniOku(tarih);
            foreach (var zorluk in eksikler)
            {
                var secici = new IzgaraSoruSecici(yasakli: await Yasakli());
                var izgara = secici.Sec(zorluk, veri.Kulupler, veri.Kariyer, veri.MilliKariyer, kademeler,
                    tarih, gecmis.GetValueOrDefault(zorluk, new List<IzgaraSoruSecici.Gecmis>()), ekBasliklar);
                if (izgara == null)
                {
                    Console.WriteLine($"Uyarı: Izgara ({zorluk}) için kurallara uyan tahta kurulamadı.");
                    continue;
                }
                IzgaraEsnetmesiniYaz(zorluk, secici.EsnetmeAdimi);

                if (await OyunEkle("izgara", zorluk, tarih, IzgaraSoruSecici.SoruVerisi(izgara)) != null)
                    IzgarayiYaz(izgara);
            }
        }

        // IzgaraYeniBasliklarAcik açıksa lig, kıta, başarı ve transfer başlıkları (054). Kapalıysa ya da veri okunamazsa boş:
        // tahta sadece kulüp ve milli takım başlıklarıyla kurulur.
        private async Task<List<IzgaraSoruSecici.EkBaslik>> IzgaraEkBasliklariniOku()
        {
            if (!IzgaraSoruSecici.YeniBasliklarAcik(Environment.GetEnvironmentVariable("IzgaraYeniBasliklarAcik")))
            {
                Console.WriteLine("Izgara: yeni başlık türleri kapalı (IzgaraYeniBasliklarAcik), sadece kulüp ve milli takım.");
                return new List<IzgaraSoruSecici.EkBaslik>();
            }

            try
            {
                // Lig: sezon istatistiklerinden. Tablo boşsa satır gelmez, lig başlığı çıkmaz.
                var ligler = await LigOyunculariniOku(IzgaraSoruSecici.MinLigMaci);

                var kitaVeTransfer = await KitaVeTransferVerisiniOku();
                var basarilar = (await BasariKategorileriniOku()).ToDictionary(b => b.Anahtar, b => (b.Isim, b.Oyuncular));

                var ek = IzgaraSoruSecici.EkBasliklariKur(ligler, kitaVeTransfer.Uyruklar, kitaVeTransfer.Kitalar, basarilar,
                    kitaVeTransfer.Transferler);
                Console.WriteLine($"Izgara: yeni başlık türleri açık, {ek.Count} başlık: " +
                                  string.Join(", ", ek.GroupBy(e => e.Baslik.Tip).Select(g => $"{g.Count()} {g.Key}")) + ".");
                return ek;
            }
            catch (Exception ex)
            {
                Console.WriteLine($"Uyarı: Izgara'nın yeni başlıkları okunamadı (054_izgara_yeni_basliklar.sql çalıştırıldı mı?), " +
                                  $"sadece kulüp ve milli takım kullanılacak: {ex.Message}");
                return new List<IzgaraSoruSecici.EkBaslik>();
            }
        }

        private static void IzgaraEsnetmesiniYaz(Zorluk zorluk, int esnetmeAdimi)
        {
            if (esnetmeAdimi == 1)
                Console.WriteLine($"Uyarı: Izgara ({zorluk}): {IzgaraSoruSecici.HucreTekrarGunu} günlük hücre tekrarı kuralı " +
                                  $"{IzgaraSoruSecici.EsnekHucreTekrarGunu} güne indirildi.");
            else if (esnetmeAdimi == 2)
                Console.WriteLine($"Uyarı: Izgara ({zorluk}): hücre tekrarı kuralı bugün için kaldırıldı (dünkü tahta kuralı uygulandı).");
            else if (esnetmeAdimi == 3)
                Console.WriteLine($"Uyarı: Izgara ({zorluk}): tekrar kuralı bugün için tamamen kaldırıldı.");
        }

        // Aynı modun son HucreTekrarGunu günlük tahtaları (hedef tarih hariç), moda göre. Okunamazsa kural uygulanmaz.
        private async Task<Dictionary<Zorluk, List<IzgaraSoruSecici.Gecmis>>> IzgaraGecmisiniOku(DateTime tarih)
        {
            var sonuc = new Dictionary<Zorluk, List<IzgaraSoruSecici.Gecmis>>();
            try
            {
                var tipler = Enum.GetValues<Zorluk>().ToDictionary(z => ZorlukDagilimi.OyunTipi("izgara", z));
                var baslangic = tarih.AddDays(-IzgaraSoruSecici.HucreTekrarGunu).ToString("yyyy-MM-dd");
                var bitis = tarih.ToString("yyyy-MM-dd");
                var kayitlar = await HepsiniOku<IzgaraOyunKaydi>("id, oyun_tipi, tarih, soru_verisi", g => g.Id,
                    s => s.Filter("oyun_tipi", Operator.In, tipler.Keys.Cast<object>().ToList())
                          .Filter("tarih", Operator.GreaterThanOrEqual, baslangic)
                          .Filter("tarih", Operator.LessThan, bitis));

                foreach (var k in kayitlar)
                {
                    if (k.SoruVerisi == null || !tipler.TryGetValue(k.OyunTipi, out var zorluk)) continue;
                    if (!sonuc.TryGetValue(zorluk, out var liste)) sonuc[zorluk] = liste = new();
                    liste.Add(IzgaraSoruSecici.GecmisCoz(k.Tarih, k.SoruVerisi));
                }
                Console.WriteLine($"Izgara: son {IzgaraSoruSecici.HucreTekrarGunu} günde {kayitlar.Count} tahta okundu (tekrar kuralı).");
            }
            catch (Exception ex)
            {
                Console.WriteLine($"Uyarı: geçmiş Izgara tahtaları okunamadı, tekrar kuralı uygulanmayacak: {ex.Message}");
            }
            return sonuc;
        }

        public const int IzgaraOnizlemeDenemesi = 30;

        // Veritabanına yazmadan her moddan IzgaraOnizlemeDenemesi tahta dener (geçmişsiz, sadece eşiğin etkisi görünsün),
        // kaç denemede kurulamadığını ve hücre başına ünlü cevap sayılarının dağılımını yazar. Sonra yarından başlayan aynı
        // sayıda ardışık günü tekrar kuralıyla dener (veritabanındaki gerçek geçmiş + önceki simüle günler), kaç günde
        // kuralın esnetildiğini yazar.
        // dotnet run -- --izgara-onizleme
        public async Task IzgaraOnizleme()
        {
            var kademeler = await KademeleriOku();
            var veri = await IzgaraVerisiniOku(ayrintili: true);
            // Gerçek geçmiş: üretimdeki okuma yolu da denenmiş olur. Ardışık günler yarından başlar.
            var ilkGun = DateTime.Today.AddDays(1);
            var gercekGecmis = await IzgaraGecmisiniOku(ilkGun);
            var ekBasliklar = await IzgaraEkBasliklariniOku();
            foreach (var zorluk in Enum.GetValues<Zorluk>())
            {
                Console.WriteLine($"\nIzgara ({zorluk}) önizleme (veritabanına yazılmadı):");
                var okunan = gercekGecmis.GetValueOrDefault(zorluk, new List<IzgaraSoruSecici.Gecmis>());
                var enYeni = okunan.OrderBy(g => g.Tarih).LastOrDefault();
                Console.WriteLine($"   Veritabanından {okunan.Count} geçmiş tahta okundu" + (enYeni == null ? "." :
                    $", en yenisi {enYeni.Tarih:yyyy-MM-dd}: {string.Join(" ", enYeni.Satirlar)} x {string.Join(" ", enYeni.Sutunlar)}"));
                var tahtalar = new List<IzgaraSoruSecici.Izgara>();
                int kurulamayan = 0;
                for (int i = 0; i < IzgaraOnizlemeDenemesi; i++)
                {
                    var izgara = new IzgaraSoruSecici(yasakli: await Yasakli()).Sec(zorluk, veri.Kulupler, veri.Kariyer,
                        veri.MilliKariyer, kademeler, ekBasliklar: ekBasliklar);
                    if (izgara == null) kurulamayan++;
                    else tahtalar.Add(izgara);
                }
                Console.WriteLine($"   {IzgaraOnizlemeDenemesi} denemede {kurulamayan} kurulamadı.");
                if (tahtalar.Count > 0)
                {
                    var turler = tahtalar.SelectMany(t => t.Satirlar.Concat(t.Sutunlar)).GroupBy(b => b.Tip).OrderBy(g => g.Key);
                    Console.WriteLine($"   Başlık türleri: {string.Join(", ", turler.Select(g => $"{g.Key} {g.Count()}"))}");
                    IzgarayiYaz(tahtalar[0]);
                    foreach (var kademe in Enum.GetValues<Kademe>())
                    {
                        var unlu = tahtalar.SelectMany(t => t.UnluCevapSayilari.Where((_, i) => t.HucreKademeleri[i] == kademe)).ToList();
                        if (unlu.Count == 0) continue;
                        var dagilim = unlu.GroupBy(u => Math.Min(u, 10)).OrderBy(g => g.Key)
                            .Select(g => $"{(g.Key == 10 ? "10+" : g.Key.ToString())}: {g.Count()}");
                        Console.WriteLine($"   {ZorlukDagilimi.Metin(kademe)} hücrelerde ünlü cevap sayısı -> hücre sayısı: {string.Join(", ", dagilim)}");
                    }
                }

                // Tekrar kuralıyla ardışık günler
                var gecmis = okunan.ToList();
                var esnetmeler = new int[4];
                int gunlukKurulamayan = 0;
                var gun = ilkGun;
                for (int i = 0; i < IzgaraOnizlemeDenemesi; i++, gun = gun.AddDays(1))
                {
                    var secici = new IzgaraSoruSecici(yasakli: await Yasakli());
                    var izgara = secici.Sec(zorluk, veri.Kulupler, veri.Kariyer, veri.MilliKariyer, kademeler, gun, gecmis, ekBasliklar);
                    if (izgara == null) { gunlukKurulamayan++; continue; }
                    esnetmeler[secici.EsnetmeAdimi]++;
                    gecmis.Add(new IzgaraSoruSecici.Gecmis(gun, izgara.Satirlar.Select(IzgaraSoruSecici.Anahtar).ToList(),
                        izgara.Sutunlar.Select(IzgaraSoruSecici.Anahtar).ToList()));
                }
                Console.WriteLine($"   Tekrar kuralıyla {IzgaraOnizlemeDenemesi} ardışık gün: {esnetmeler[0]} kuralla, " +
                                  $"{esnetmeler[1]} {IzgaraSoruSecici.EsnekHucreTekrarGunu} güne inerek, {esnetmeler[2]} hücre kuralı kalkarak, " +
                                  $"{esnetmeler[3]} kural tamamen kalkarak kuruldu, " +
                                  $"{gunlukKurulamayan} kurulamadı.");
            }
        }

        private record IzgaraVerisi(List<Kulup> Kulupler, List<KariyerGecmisi> Kariyer, List<MilliTakimKariyeri> MilliKariyer);

        private async Task<IzgaraVerisi> IzgaraVerisiniOku(bool ayrintili = false)
        {
            var kulupler = await KulupleriOku();
            KulupListesiniKontrolEt(IzgaraSoruSecici.Kulupler, "Izgara", kulupler, ayrintili);

            var kulupIdleri = KesisimSoruSecici.ListedekiKulupIdleri(IzgaraSoruSecici.Kulupler, kulupler);
            var kariyer = await KulupKariyerleri(kulupIdleri);
            var milliKariyer = await TumMilliTakimKariyeri();

            Console.WriteLine($"Izgara verisi: {kulupIdleri.Count} kulüpte {kariyer.Count} kariyer kaydı, {milliKariyer.Count} milli takım kaydı.");
            return new IzgaraVerisi(kulupler, kariyer, milliKariyer);
        }

        private static void IzgarayiYaz(IzgaraSoruSecici.Izgara izgara)
        {
            Console.WriteLine($"   {"",-22}" + string.Join("", izgara.Sutunlar.Select(s => $"{s.Isim,-26}")));
            for (int s = 0; s < IzgaraSoruSecici.Boyut; s++)
            {
                var hucreler = Enumerable.Range(0, IzgaraSoruSecici.Boyut).Select(t =>
                {
                    int i = s * IzgaraSoruSecici.Boyut + t;
                    return $"{$"{izgara.CevapSayilari[i]} cevap, {ZorlukDagilimi.Metin(izgara.HucreKademeleri[i])}",-26}";
                });
                Console.WriteLine($"   {izgara.Satirlar[s].Isim,-22}" + string.Join("", hucreler));
            }
        }

        // ---------------- Kesişim ----------------

        private async Task UretKesisimOyunlari(DateTime tarih, Dictionary<string, Kademe> kademeler)
        {
            var eksikler = await EksikModlar("kesisim", tarih);
            if (eksikler.Count == 0) return;

            var veri = await KesisimVerisiniOku();
            foreach (var zorluk in eksikler)
            {
                // Kolay mod oyuncudan başlanarak kurulur (KolayKesisimSecici). Kurulamazsa eski mantığa düşülür:
                // soru üretilmeyen gün olmasın.
                if (zorluk == Zorluk.Kolay && await UretKolayKesisim(tarih, veri, kademeler)) continue;

                var sorular = KesisimSorulariniSec(zorluk, veri, kademeler);
                if (sorular == null) continue;

                if (await OyunEkle("kesisim", zorluk, tarih,
                        sorular.Select(s => KesisimSoruVerisi(s.KulupA, s.KulupB)).ToList()) != null)
                    KesisimSorulariniYaz(sorular);
            }
        }

        // Uygulamaya giden soru verisi. Sorunun kademesi (cevabın ünlü, bilinen ya da diğer olduğu) yazılmaz:
        // küçük bir ipucudur ve uygulama kullanmaz. Eski oyunların soru verisinde 'kademe' ve 'zorluk' durur.
        private static object KesisimSoruVerisi(Kulup kulupA, Kulup kulupB) => new
        {
            kulup_a = kulupA.Isim,
            kulup_b = kulupB.Isim,
            kulup_a_id = kulupA.Id,
            kulup_b_id = kulupB.Id,
            kulup_a_logo = kulupA.LogoUrl,
            kulup_b_logo = kulupB.LogoUrl
        };

        // Kolay Kesişim'i hedef oyunculardan kurup ekler. Oyun eklendiyse (ya da bu arada başka bir çalışma eklediyse)
        // true; geçmiş okunamadıysa ya da 5 soru kurulamadıysa false döner.
        private async Task<bool> UretKolayKesisim(DateTime tarih, KesisimVerisi veri, Dictionary<string, Kademe> kademeler)
        {
            var sorular = await KolayKesisimSorulariniSec(tarih, veri, kademeler);
            if (sorular == null) return false;

            // Hedef oyuncu cevabı ele verir: soru verisine yazılmaz, uygulamaya kapalı kesisim_hedefleri tablosunda tutulur
            var oyun = await OyunEkle("kesisim", Zorluk.Kolay, tarih,
                sorular.Select(s => KesisimSoruVerisi(s.KulupA, s.KulupB)).ToList());
            if (oyun == null) return true;

            // Hedefler yazılamazsa tekrar kuralları bu oyunu göremez: oyun silinir, bir sonraki çalıştırmada yeniden üretilir
            try
            {
                await _supabaseClient.From<KesisimHedefi>().Insert(sorular.Select((s, i) =>
                {
                    var (a, b) = KolayKesisimSecici.Cift(s.KulupA.Id, s.KulupB.Id);
                    return new KesisimHedefi { OyunId = oyun.Id, Sira = i + 1, Tarih = tarih, OyuncuId = s.HedefOyuncuId, KulupAId = a, KulupBId = b };
                }).ToList());
            }
            catch
            {
                await _supabaseClient.From<GunlukOyun>().Where(g => g.Id == oyun.Id).Delete();
                throw;
            }

            await KolayKesisimSorulariniYaz(sorular);
            return true;
        }

        private async Task<List<KolayKesisimSecici.Soru>?> KolayKesisimSorulariniSec(
            DateTime tarih, KesisimVerisi veri, Dictionary<string, Kademe> kademeler)
        {
            List<KolayKesisimSecici.Gecmis> gecmis;
            try
            {
                gecmis = (await HepsiniOku<KesisimHedefi>("id, oyuncu_id, kulup_a_id, kulup_b_id, tarih", h => h.Id.ToString()))
                    .Select(h => new KolayKesisimSecici.Gecmis(h.OyuncuId, h.KulupAId, h.KulupBId, h.Tarih.Date))
                    .ToList();
            }
            catch (Exception ex)
            {
                Console.WriteLine($"Uyarı: Kesişim hedefleri okunamadı (027_kesisim_hedefleri.sql çalıştırıldı mı?), kolay mod eski mantıkla kurulacak: {ex.Message}");
                return null;
            }

            var sonuc = new KolayKesisimSecici().Sec(tarih, veri.Kulupler, veri.Kariyer, kademeler, gecmis);
            Console.WriteLine($"Kesişim (Kolay): {sonuc.HedefSayisi} hedef oyuncu ({sonuc.KullanilmamisHedefSayisi} kullanılmamış), {sonuc.CiftSayisi} büyük kulüp çifti.");
            foreach (var uyari in sonuc.Uyarilar)
            {
                Console.WriteLine($"Uyarı: {uyari}");
            }
            return sonuc.Sorular;
        }

        private async Task KolayKesisimSorulariniYaz(List<KolayKesisimSecici.Soru> sorular)
        {
            var idler = sorular.Select(s => s.HedefOyuncuId).Cast<object>().ToList();
            var isimler = (await _supabaseClient.From<Oyuncu>().Select("id, isim").Filter("id", Operator.In, idler).Get()).Models
                .ToDictionary(o => o.Id, o => o.Isim);
            for (int i = 0; i < sorular.Count; i++)
            {
                var s = sorular[i];
                Console.WriteLine($"   {i + 1}. {s.KulupA.Isim} x {s.KulupB.Isim} ({s.OrtakOyuncuSayisi} ortak oyuncu, hedef: {isimler.GetValueOrDefault(s.HedefOyuncuId, "?")})");
            }
        }

        // Veritabanına yazmadan hedef gün için her moddan bir soru seti seçip ekrana basar:
        // dotnet run -- --kesisim-onizleme [--tarih yyyy-MM-dd]
        public async Task KesisimOnizleme(DateTime tarih)
        {
            var kademeler = await KademeleriOku();
            var veri = await KesisimVerisiniOku(ayrintili: true);
            foreach (var zorluk in Enum.GetValues<Zorluk>())
            {
                Console.WriteLine($"\nKesişim ({zorluk}) önizleme, {tarih:yyyy-MM-dd} (veritabanına yazılmadı):");
                if (zorluk == Zorluk.Kolay)
                {
                    var kolay = await KolayKesisimSorulariniSec(tarih, veri, kademeler);
                    if (kolay != null)
                    {
                        await KolayKesisimSorulariniYaz(kolay);
                        continue;
                    }
                }
                var sorular = KesisimSorulariniSec(zorluk, veri, kademeler);
                if (sorular != null) KesisimSorulariniYaz(sorular);
            }
        }

        private record KesisimVerisi(List<Kulup> Kulupler, List<KariyerGecmisi> Kariyer);

        private async Task<KesisimVerisi> KesisimVerisiniOku(bool ayrintili = false)
        {
            var kulupler = await KulupleriOku();
            KulupListesiniKontrolEt(KesisimSoruSecici.BuyukKulupler, "büyük", kulupler, ayrintili);
            KulupListesiniKontrolEt(KesisimSoruSecici.BasAltiKulupler, "baş altı", kulupler, ayrintili);

            var kariyer = await KulupKariyerleri(KesisimSoruSecici.ListedekiKulupIdleri(KesisimSoruSecici.Kulupler, kulupler));
            return new KesisimVerisi(kulupler, kariyer);
        }

        private static List<KesisimSoruSecici.KesisimSorusu>? KesisimSorulariniSec(
            Zorluk zorluk, KesisimVerisi veri, Dictionary<string, Kademe> kademeler)
        {
            var sonuc = new KesisimSoruSecici().Sec(zorluk, veri.Kulupler, veri.Kariyer, kademeler);

            var havuz = sonuc.HavuzBoyutlari;
            Console.WriteLine($"Kesişim ({zorluk}) havuzları: {havuz[Kademe.Unlu]} ünlü, {havuz[Kademe.Bilinen]} bilinen, {havuz[Kademe.Diger]} diğer çift.");
            foreach (var uyari in sonuc.Uyarilar)
            {
                Console.WriteLine($"Uyarı: {uyari}");
            }

            return sonuc.Sorular;
        }

        private static void KesisimSorulariniYaz(List<KesisimSoruSecici.KesisimSorusu> sorular)
        {
            for (int i = 0; i < sorular.Count; i++)
            {
                var s = sorular[i];
                Console.WriteLine($"   {i + 1}. [{ZorlukDagilimi.Metin(s.Kademe)}] {s.KulupA.Isim} x {s.KulupB.Isim} ({s.OrtakOyuncuSayisi} ortak oyuncu)");
            }
        }

        // ---------------- Bonservis ----------------

        private async Task UretBonservisOyunlari(DateTime tarih, Dictionary<string, Kademe> kademeler)
        {
            var eksikler = await EksikModlar("bonservis", tarih);
            if (eksikler.Count == 0) return;

            var adaylar = await BonservisAdaylari(kademeler);
            if (adaylar == null) return;

            foreach (var zorluk in eksikler)
            {
                var sorular = new BonservisSoruSecici().Sec(zorluk, adaylar);
                if (sorular == null)
                {
                    Console.WriteLine($"Uyarı: Bonservis ({zorluk}) için kurallara uyan 5 soruluk set kurulamadı.");
                    continue;
                }

                var oyun = await OyunEkle("bonservis", zorluk, tarih, BonservisSoruSecici.SoruVerisi(sorular));
                if (oyun == null) continue;

                // Cevaplar yazılamazsa oyun cevapsız kalır: silinir, bir sonraki çalıştırmada yeniden üretilir
                try
                {
                    await _supabaseClient.From<BonservisCevabi>().Insert(BonservisSoruSecici.Cevaplar(sorular)
                        .Select(c => new BonservisCevabi { OyunId = oyun.Id, SoruIndex = c.SoruIndex, RakipBonservis = c.RakipBonservis })
                        .ToList());
                }
                catch
                {
                    await _supabaseClient.From<GunlukOyun>().Where(g => g.Id == oyun.Id).Delete();
                    throw;
                }
                BonservisSorulariniYaz(sorular);
            }
        }

        // Veritabanına yazmadan her moddan bir Bonservis soru seti seçip ekrana basar:
        // dotnet run -- --bonservis-onizleme
        public async Task BonservisOnizleme()
        {
            var kademeler = await KademeleriOku();
            var adaylar = await BonservisAdaylari(kademeler, ayrintili: true);
            if (adaylar == null) return;

            foreach (var zorluk in Enum.GetValues<Zorluk>())
            {
                Console.WriteLine($"\nBonservis ({zorluk}) önizleme (veritabanına yazılmadı):");
                var sorular = new BonservisSoruSecici().Sec(zorluk, adaylar);
                if (sorular == null)
                    Console.WriteLine("   Kurallara uyan 5 soruluk set kurulamadı.");
                else
                    BonservisSorulariniYaz(sorular);
            }
        }

        private static void BonservisSorulariniYaz(List<BonservisSoruSecici.BonservisSorusu> sorular)
        {
            string Oyuncu(BonservisSoruSecici.Aday a) => $"{a.Isim} ({Milyon(a.ToplamBonservis)}, {ZorlukDagilimi.Metin(a.Kademe)})";

            for (int i = 0; i < sorular.Count; i++)
            {
                var s = sorular[i];
                Console.WriteLine($"   {i + 1}. {Oyuncu(s.Sol)} x {Oyuncu(s.Sag)} -> doğru: {s.Dogru.Isim}");
            }
        }

        private static string Milyon(long euro) => $"{euro / 1_000_000.0:0.#} M€";

        // Listedeki kulüplerde güncel sezonda oynayan, toplam bonservisi yeterli ve soru havuzunda olan oyuncular
        private async Task<List<BonservisSoruSecici.Aday>?> BonservisAdaylari(Dictionary<string, Kademe> kademeler, bool ayrintili = false)
        {
            var kulupler = await KulupleriOku();
            KulupListesiniKontrolEt(BonservisSoruSecici.Kulupler, "Bonservis", kulupler, ayrintili);

            var kulupIdleri = KesisimSoruSecici.ListedekiKulupIdleri(BonservisSoruSecici.Kulupler, kulupler);
            var kariyer = await KulupKariyerleri(kulupIdleri);
            if (kariyer.Count == 0)
            {
                Console.WriteLine("Uyarı: Bonservis kulüpleri için kariyer verisi yok.");
                return null;
            }

            // Güncel sezon: bu kulüpler için veritabanındaki en son sezon
            int guncelSezon = kariyer.Max(k => k.BitisYili ?? 0);
            var guncelOyuncular = kariyer.Where(k => k.BitisYili == guncelSezon).Select(k => k.OyuncuId).ToHashSet();

            var adaylar = (await PahaliOyuncular())
                .Where(o => guncelOyuncular.Contains(o.Id) && kademeler.ContainsKey(o.Id))
                .Select(o => new BonservisSoruSecici.Aday(o.Id, o.Isim, o.ToplamBonservis, kademeler[o.Id], o.FotoUrl))
                .ToList();

            var sayilar = adaylar.GroupBy(a => a.Kademe).ToDictionary(g => g.Key, g => g.Count());
            Console.WriteLine($"Bonservis havuzu: {guncelSezon}/{guncelSezon + 1} sezonunda {guncelOyuncular.Count} oyuncu; toplam bonservisi " +
                              $"{Milyon(BonservisSoruSecici.MinToplamBonservis)} üstünde olan {sayilar.GetValueOrDefault(Kademe.Unlu)} ünlü, " +
                              $"{sayilar.GetValueOrDefault(Kademe.Bilinen)} bilinen, {sayilar.GetValueOrDefault(Kademe.Diger)} diğer oyuncu.");
            return adaylar;
        }

        // ---------------- Ortak ----------------

        // Hedef gün için henüz üretilmemiş modlar
        private async Task<List<Zorluk>> EksikModlar(string oyun, DateTime tarih)
        {
            var eksikler = new List<Zorluk>();
            foreach (var zorluk in Enum.GetValues<Zorluk>())
            {
                if (await OyunVarMi(ZorlukDagilimi.OyunTipi(oyun, zorluk), tarih))
                    Console.WriteLine($"{oyun} ({zorluk}): {tarih:yyyy-MM-dd} için oyun zaten var, atlanıyor.");
                else
                    eksikler.Add(zorluk);
            }
            return eksikler;
        }

        private Task<GunlukOyun?> OyunEkle(string oyun, Zorluk zorluk, DateTime tarih, object soruVerisi) =>
            OyunuYaz(ZorlukDagilimi.OyunTipi(oyun, zorluk), tarih, soruVerisi);

        // Oyunu gunluk_oyunlar'a yazar. Aynı oyunu bu arada başka bir çalışma yazdıysa (Scheduler'ın yeniden denemesi,
        // elle çalıştırma) tekillik kısıtına takılır: oyun zaten var demektir, hata sayılmaz ve null döner.
        // Böyle bir durumda cevap tabloları da o çalışmanın işidir, bu çalışma onlara dokunmaz.
        private async Task<GunlukOyun?> OyunuYaz(string oyunTipi, DateTime tarih, object soruVerisi)
        {
            try
            {
                var eklenen = (await _supabaseClient.From<GunlukOyun>().Insert(new GunlukOyun
                {
                    OyunTipi = oyunTipi,
                    Tarih = tarih,
                    SoruVerisi = soruVerisi
                })).Models.First();
                Console.WriteLine($"Başarılı: {oyunTipi} için {tarih:yyyy-MM-dd} tarihli oyun eklendi.");
                return eklenen;
            }
            catch (Exception ex) when (UretimCalismasi.TekillikIhlali(ex))
            {
                Console.WriteLine($"{oyunTipi}: {tarih:yyyy-MM-dd} için oyunu bu arada başka bir çalışma eklemiş, atlanıyor.");
                return null;
            }
        }

        private async Task<bool> OyunVarMi(string oyunTipi, DateTime tarih)
        {
            var response = await _supabaseClient.From<GunlukOyun>()
                .Select("id")
                .Filter("oyun_tipi", Operator.Equals, oyunTipi)
                .Filter("tarih", Operator.Equals, tarih.ToString("yyyy-MM-dd"))
                .Get();

            return response.Models.Count > 0;
        }

        private async Task<List<Kulup>> KulupleriOku() =>
            (await _supabaseClient.From<Kulup>().Select("id, isim, lig, transfermarkt_id, logo_url, kademe").Get()).Models;

        // Birincil anahtarı tek kolon olan tablonun filtreye uyan bütün satırlarını okur (SayfaliOkuyucu: anahtar sırasıyla,
        // son okunan anahtardan devam ederek; sonunda count ile karşılaştırır, tutmazsa hata). Atlamalı (offset) sayfalama
        // kullanılmaz: PostgREST son sayfada toplam satır sayısını tahminle hesaplayıp gerçekte var olan satırları
        // "yok" sayabiliyor (PGRST103), bu yüzden son sayfadaki kayıtlar kayboluyordu.
        // anahtarKolon: birincil anahtarı id olmayan tablolarda (top10_sorulari) birincil anahtar kolonu; idSec bu kolonu döndürür.
        // Birincil anahtarı çok kolonlu tablolar (oyuncu_sezon_istatistikleri, oyuncu_basarilari) _okuyucu ile doğrudan okunur.
        // Yasaklı oyuncuların satırları burada atılır (YasakliIcerik.Suz, sadece IOyuncuKaydi olan tablolarda): Kesişim,
        // Izgara, Bingo ve Bonservis yasaklı oyuncuyu hiç görmez. Top 10'un verisi yasakliyiAt: false ile okunur: liste
        // süzülerek tahrif edilmez, yasaklı satırı olan liste bütünüyle reddedilir (Top10Banka.Kontrol).
        private async Task<List<T>> HepsiniOku<T>(string kolonlar, Func<T, string> idSec,
            Func<IPostgrestTable<T>, IPostgrestTable<T>>? filtre = null, string anahtarKolon = "id", bool yasakliyiAt = true)
            where T : BaseModel, new()
        {
            var satirlar = await _okuyucu.Oku(kolonlar, new[] { new SayfaliOkuyucu.Kolon<T>(anahtarKolon, idSec) }, filtre);
            return yasakliyiAt ? (await Yasakli()).Suz(satirlar) : satirlar;
        }

        // oyuncu_sezon_istatistikleri'nin birincil anahtarı (049); okunan kolonlar bunları içermelidir
        private static readonly SayfaliOkuyucu.Kolon<SezonIstatistigi>[] SezonAnahtari =
        {
            new("oyuncu_id", r => r.OyuncuId),
            new("sezon", r => r.Sezon.ToString(System.Globalization.CultureInfo.InvariantCulture)),
            new("kulup_tm_id", r => r.KulupTmId.ToString(System.Globalization.CultureInfo.InvariantCulture)),
            new("turnuva_id", r => r.TurnuvaId),
        };

        private Task<List<MilliTakimKariyeri>> TumMilliTakimKariyeri() =>
            HepsiniOku<MilliTakimKariyeri>("id, oyuncu_id, milli_takim_tm_id, milli_takim_isim", m => m.Id);

        // Verilen kulüplerin kariyer kayıtları (oyuncu, kulüp, son sezon, maç sayısı)
        private Task<List<KariyerGecmisi>> KulupKariyerleri(HashSet<string> kulupIdleri)
        {
            var idler = kulupIdleri.Cast<object>().ToList();
            return HepsiniOku<KariyerGecmisi>("id, oyuncu_id, kulup_id, bitis_yili, mac_sayisi", k => k.Id,
                s => s.Filter("kulup_id", Operator.In, idler));
        }

        // Toplam bonservisi alt sınırın üzerindeki tüm oyuncular
        private Task<List<Oyuncu>> PahaliOyuncular() =>
            HepsiniOku<Oyuncu>("id, isim, toplam_bonservis, foto_url", o => o.Id,
                s => s.Filter("toplam_bonservis", Operator.GreaterThan, BonservisSoruSecici.MinToplamBonservis.ToString()));

        // Listedeki kulüplerin veritabanında olup olmadığını kontrol eder; ayrıntılı modda eşleşmeleri listeler
        private static void KulupListesiniKontrolEt(IReadOnlyDictionary<string, string> liste, string listeAdi, List<Kulup> kulupler, bool ayrintili)
        {
            var bulunanlar = kulupler.Where(k => liste.ContainsKey(k.TransfermarktId)).ToList();

            var bulunamayanlar = liste.Keys.Except(bulunanlar.Select(k => k.TransfermarktId)).Select(id => liste[id]).ToList();
            if (bulunamayanlar.Count > 0)
            {
                Console.WriteLine($"Uyarı: Veritabanında bulunamayan {listeAdi} kulüpler: {string.Join(", ", bulunamayanlar)}");
            }

            if (ayrintili)
            {
                // Listedeki ID'lerin doğru kulübe denk geldiğini gözle kontrol etmek için
                Console.WriteLine($"{char.ToUpper(listeAdi[0])}{listeAdi[1..]} kulüpler (Transfermarkt ID -> veritabanındaki isim):");
                foreach (var kulup in bulunanlar.OrderBy(k => k.Lig).ThenBy(k => k.Isim))
                {
                    Console.WriteLine($"   {kulup.TransfermarktId,-6} {liste[kulup.TransfermarktId],-20} -> {kulup.Isim} ({kulup.Lig})");
                }
            }
        }
    }
}
