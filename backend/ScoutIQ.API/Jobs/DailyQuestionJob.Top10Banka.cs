using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using ScoutIQ.API.Models;
using ScoutIQ.API.Oyunlar;
using static Supabase.Postgrest.Constants;

namespace ScoutIQ.API.Jobs
{
    // Top 10 soru bankası (Adım 1, 053_top10_bankasi.sql): doldurma, rapor, elle onay, elle liste ve gece işinin
    // bankadan seçmesi. Kurallar Oyunlar/Top10Banka.cs, Top10BankaSecici.cs, Top10Ureticiler.cs ve Top10Csv.cs'de.
    public partial class DailyQuestionJob
    {
        // 20.00 çalışması seçilebilir onaylı liste bu sayının altındaysa başarısız biter (uyarı e-postası)
        public const int Top10BankaUyariSiniri = 14;

        // 18.00 çalışması en son doldurma bu kadar günden eskiyse bankayı yeniden doldurur
        public const int Top10BankaYenilemeGunu = 30;

        private const int YazmaParcasi = 200;

        private const string BankaKolonlari = "id, sablon, anahtar, eksen, liste_turu, cevap_tipi, baslik, alt_baslik, baslik_metni, alt_baslik_metni, satirlar, " +
            "icerik_ozeti, unlu_sayisi, kolaylik, durum, durum_nedeni, elle_karar, kaynak, kaynak_url, uretim_tarihi, " +
            "gecerlilik_bitis, son_yayin_tarihi";

        // ---------------- Gece işi ----------------

        // Hedef günün Top 10 sorusu bankadan seçilir. Bankada seçilebilir liste yoksa (ya da banka okunamazsa) canlı
        // hesaba düşülür ve log'a "bankada soru yoktu" yazılır.
        private async Task UretTop10Oyunu(DateTime tarih, Dictionary<string, Kademe> kademeler)
        {
            if (await OyunVarMi(Top10OyunTipi, tarih))
            {
                Console.WriteLine($"top10: {tarih:yyyy-MM-dd} için oyun zaten var, atlanıyor.");
                return;
            }

            var secilen = await Top10BankadanSec(tarih);
            if (secilen != null)
            {
                await Top10BankadanYaz(tarih, secilen);
                return;
            }

            Console.WriteLine($"Top 10: bankada soru yoktu, {tarih:yyyy-MM-dd} için canlı hesap kullanılıyor.");
            await UretTop10Canli(tarih, kademeler);
        }

        // Bankadan seçilen liste; banka okunamazsa ya da seçilebilir liste yoksa null
        private async Task<Top10BankaKaydi?> Top10BankadanSec(DateTime tarih)
        {
            List<Top10BankaKaydi> banka;
            try
            {
                banka = await Top10BankasiniOku();
            }
            catch (Exception ex)
            {
                Console.WriteLine($"Uyarı: Top 10 bankası okunamadı (053_top10_bankasi.sql çalıştırıldı mı?): {ex.Message}");
                return null;
            }

            var gecmis = await Top10GecmisiniOku(tarih.AddDays(-Top10Banka.TekrarGunu));
            var yasakli = await Yasakli();
            var sonuc = new Top10BankaSecici(yeniTurlerAcik: _top10YeniTurlerAcik).Sec(tarih, banka.Select(b => BankaAdayi(b, yasakli)), gecmis);
            foreach (var uyari in sonuc.Uyarilar) Console.WriteLine($"Uyarı: {uyari}");
            int yasakliOnayli = banka.Count(b => b.Durum == Top10Banka.Onayli && BankaAdayi(b, yasakli).Yasakli);
            if (yasakliOnayli > 0)
                Console.WriteLine($"Uyarı: Top 10 bankasında yasaklı içerikli {yasakliOnayli} onaylı liste seçilmedi; --top10-banka-doldur çalıştır.");
            if (sonuc.Secilen == null) return null;

            var kayit = banka.First(b => b.Id == sonuc.Secilen.Id);
            Console.WriteLine($"Top 10: bankadan seçildi ({banka.Count} liste, {banka.Count(b => b.Durum == Top10Banka.Onayli)} onaylı" +
                              (sonuc.EsnetmeAdimi > 0 ? $", esnetme adımı {sonuc.EsnetmeAdimi}" : "") + ").");
            return kayit;
        }

        // gunluk_oyunlar, top10_cevaplari ve top10_sorulari'na canlı hesapla aynı biçimde yazar; uygulama farkı görmez.
        // Bankadaki son_yayin_tarihi hedef tarihle işaretlenir.
        private async Task Top10BankadanYaz(DateTime tarih, Top10BankaKaydi kayit)
        {
            var oyun = await OyunuYaz(Top10OyunTipi, tarih, Top10BankaYazim.SoruVerisi(kayit));
            if (oyun == null) return;

            // Cevaplar yazılamazsa oyun cevapsız kalır: silinir, bir sonraki çalıştırmada yeniden üretilir
            try
            {
                // Hoca ve kulüp cevaplı listelerde kimlik kendi kolonuna, son 10'da satır ipucuyla (055)
                await _supabaseClient.From<Top10Cevabi>().Insert(Top10BankaYazim.Cevaplar(oyun.Id, kayit));
                await _supabaseClient.From<Top10SorusuKaydi>().Insert(new Top10SorusuKaydi
                {
                    OyunId = oyun.Id,
                    Tarih = tarih,
                    Sablon = kayit.Sablon,
                    Anahtar = kayit.Anahtar,
                    Eksen = kayit.Eksen,
                    BankaId = kayit.Id
                });
            }
            catch
            {
                await _supabaseClient.From<GunlukOyun>().Where(g => g.Id == oyun.Id).Delete();
                throw;
            }

            // Tekrar kuralı top10_sorulari'ndan da okunduğu için bu yazılamazsa soru yine tekrar etmez
            try
            {
                kayit.SonYayinTarihi = Top10Banka.EnGec(kayit.SonYayinTarihi, tarih.Date);
                await _supabaseClient.From<Top10BankaKaydi>().Update(kayit);
            }
            catch (Exception ex)
            {
                Console.WriteLine($"Uyarı: Top 10 bankasında son yayın tarihi yazılamadı: {ex.Message}");
            }

            Top10BankaYaz(kayit);
        }

        private static void Top10BankaYaz(Top10BankaKaydi k)
        {
            Console.WriteLine($"   [{k.Sablon} {k.Anahtar}] {k.Baslik}" + (k.AltBaslik == null ? "" : $" ({k.AltBaslik})") +
                              $" · {k.Durum}, {k.UnluSayisi} ünlü, kolaylık {k.Kolaylik:0}");
            foreach (var s in k.Satirlar.OrderBy(s => s.Sira))
                Console.WriteLine($"   {s.Sira,2}. {s.Isim} ({s.Uyruk})" + (s.Deger == null ? "" : $" - {s.Deger}"));
        }

        // dotnet run -- --top10-onizleme [--tarih yyyy-MM-dd]: gece işinin seçimini yazmadan gösterir
        public async Task Top10Onizleme(DateTime tarih)
        {
            Console.WriteLine($"\nTop 10 önizleme, {tarih:yyyy-MM-dd} (veritabanına yazılmadı):");
            var secilen = await Top10BankadanSec(tarih);
            if (secilen != null)
            {
                Top10BankaYaz(secilen);
                return;
            }

            Console.WriteLine("Bankada soru yoktu, gece işi canlı hesaba düşer:");
            var kademeler = await KademeleriOku();
            var veri = await Top10VerisiniOku();
            var soru = await Top10SorusunuSec(tarih, veri, kademeler);
            if (soru != null) Top10Yaz(soru, veri, kademeler);
        }

        // dotnet run -- --top10-takvim [N] [--tarih yyyy-MM-dd]: bankadan seçerek N günlük sanal takvim yazar, veritabanına
        // hiçbir şey yazmaz. Her günün seçimi bellekteki geçmişe eklenir. Veritabanında zaten sorusu olan gün seçilmez.
        public async Task Top10Takvim(DateTime baslangic, int gunSayisi)
        {
            var banka = await Top10BankasiniOku();
            var gecmis = await Top10GecmisiniOku(baslangic.AddDays(-Top10Banka.TekrarGunu));
            var gercekGunler = gecmis.Where(g => g.Tarih.Date >= baslangic.Date).GroupBy(g => g.Tarih.Date)
                .ToDictionary(g => g.Key, g => g.First());
            var bellek = gecmis.Where(g => g.Tarih.Date < baslangic.Date).ToList();
            var yasakli = await Yasakli();
            var adaylar = banka.Select(b => BankaAdayi(b, yasakli)).ToList();
            var kayitlar = banka.ToDictionary(b => b.Id);
            var secici = new Top10BankaSecici(yeniTurlerAcik: _top10YeniTurlerAcik);
            Console.WriteLine($"\nTop 10 takvimi: {baslangic:yyyy-MM-dd} başlangıçlı {gunSayisi} gün, bankadan (veritabanına yazılmadı). " +
                              $"Bankada {banka.Count} liste, {banka.Count(b => b.Durum == Top10Banka.Onayli)} onaylı; " +
                              $"seçilebilir {secici.SecilebilirSayisi(baslangic, adaylar, bellek)}.");

            var secilenler = new List<(DateTime Tarih, Top10BankaKaydi Kayit, int Esnetme)>();
            int bos = 0;
            for (int i = 0; i < gunSayisi; i++)
            {
                var tarih = baslangic.Date.AddDays(i);
                if (gercekGunler.TryGetValue(tarih, out var gercek))
                {
                    Console.WriteLine($"\n{tarih:yyyy-MM-dd} {tarih:ddd}: veritabanında sorusu var ({gercek.Sablon} {gercek.Anahtar}), seçilmedi.");
                    bellek.Add(gercek);
                    continue;
                }

                var sonuc = secici.Sec(tarih, adaylar, bellek);
                if (sonuc.Secilen == null)
                {
                    bos++;
                    Console.WriteLine($"\n{tarih:yyyy-MM-dd}: BANKADA SORU YOK, gece işi canlı hesaba düşer.");
                    continue;
                }

                var kayit = kayitlar[sonuc.Secilen.Id];
                Console.WriteLine($"\n{tarih:yyyy-MM-dd} {tarih:ddd}" + (sonuc.EsnetmeAdimi > 0 ? $" (esnetme adımı {sonuc.EsnetmeAdimi})" : "") + ":");
                foreach (var uyari in sonuc.Uyarilar) Console.WriteLine($"   Uyarı: {uyari}");
                Top10BankaYaz(kayit);
                secilenler.Add((tarih, kayit, sonuc.EsnetmeAdimi));
                bellek.Add(new Top10SoruSecici.Gecmis(kayit.Sablon, kayit.Anahtar, kayit.Eksen, tarih));
            }

            Console.WriteLine("\n========== Özet ==========");
            Console.WriteLine($"Seçilen gün: {secilenler.Count}, bankada soru olmayan gün: {bos}, esnetme gereken gün: {secilenler.Count(s => s.Esnetme > 0)}.");
            if (secilenler.Count > 0)
            {
                Console.WriteLine("Eksen dağılımı: " + string.Join(", ", secilenler.GroupBy(s => Top10Banka.Eksen(s.Kayit.Eksen))
                    .OrderByDescending(g => g.Count()).Select(g => $"{g.Key} {g.Count()}")));
                Console.WriteLine("Şablon dağılımı: " + string.Join(", ", secilenler.GroupBy(s => s.Kayit.Sablon)
                    .OrderByDescending(g => g.Count()).Select(g => $"{g.Key} {g.Count()}")));
            }
        }

        // ---------------- 18.00 / 20.00 çalışması (UretimCalismasi) ----------------

        // 20.00 çalışmasının uyarısı için: hedef günden sonraki gün seçilebilir onaylı liste sayısı
        public async Task<int> SecilebilirTop10Sayisi(DateTime hedefTarih)
        {
            var sonraki = hedefTarih.Date.AddDays(1);
            var banka = await Top10BankasiniOku();
            var gecmis = await Top10GecmisiniOku(sonraki.AddDays(-Top10Banka.TekrarGunu));
            var yasakli = await Yasakli();
            return new Top10BankaSecici(yeniTurlerAcik: _top10YeniTurlerAcik).SecilebilirSayisi(sonraki, banka.Select(b => BankaAdayi(b, yasakli)), gecmis);
        }

        // 20.00 çalışmasında: guncel_degerler.py'nin en son çektiği profilin zamanı (hiç yoksa null)
        public async Task<DateTime?> SonProfilCekimi()
        {
            var son = (await _supabaseClient.From<OyuncuGuncelDeger>().Select("id, profil_cekim_tarihi")
                .Filter("profil_cekim_tarihi", Operator.GreaterThan, "2000-01-01")
                .Order("profil_cekim_tarihi", Ordering.Descending).Limit(1).Get()).Models.FirstOrDefault();
            return son?.ProfilCekimTarihi;
        }

        // 18.00 çalışmasında: en son doldurma Top10BankaYenilemeGunu günden eskiyse (ya da hiç yoksa) banka doldurulur
        public async Task Top10BankasiniTazeleGerekirse(DateTime utcSimdi)
        {
            var son = (await _supabaseClient.From<Top10BankaDoldurma>().Select("id, zaman")
                .Order("zaman", Ordering.Descending).Limit(1).Get()).Models.FirstOrDefault();
            if (son != null && (utcSimdi - son.Zaman.ToUniversalTime()).TotalDays < Top10BankaYenilemeGunu)
            {
                Console.WriteLine($"Top 10 bankası {son.Zaman:yyyy-MM-dd} tarihinde doldurulmuş, yenileme gerekmiyor.");
                return;
            }

            Console.WriteLine(son == null
                ? "Top 10 bankası hiç doldurulmamış, dolduruluyor."
                : $"Top 10 bankası en son {son.Zaman:yyyy-MM-dd} tarihinde doldurulmuş ({Top10BankaYenilemeGunu} günden eski), yenileniyor.");
            await Top10BankaDoldur();
        }

        // ---------------- --top10-banka-doldur ----------------

        // Bütün üreticileri çalıştırıp bankaya yazar (Top10Banka.Birlestir):
        //   - Bankada olmayan liste eklenir; içerik özeti aynıysa dokunulmaz (sadece başlık değiştiyse başlık yazılır).
        //   - Oyuncular ya da sıraları değiştiyse ve son 365 günde yayınlanmadıysa yeni içerik yazılır, durum yeniden
        //     hesaplanır, elle karar silinir. Sadece değerler değiştiyse yeni içerik yazılır, elle karar korunur.
        //   - Son 365 günde yayınlanmış satıra dokunulmaz.
        //   - Reddedilen listeler de red ve nedeniyle yazılır.
        //   - Geçmiş Top 10'lar (top10_sorulari) aynı şablon ve anahtarla bankada varsa son_yayin_tarihi işaretlenir.
        //   - Yasaklı içerikli listeler (058) red / yasakli_icerik yazılır; elle onay bunu ezmez (Top10BankaYazim).
        public async Task Top10BankaDoldur()
        {
            var simdi = DateTime.UtcNow;
            var bugun = UretimCalismasi.TurkiyeBugun(simdi);
            var yasakli = await Yasakli();
            var kademeler = await KademeleriOku();
            var veri = await Top10VerisiniOku();
            // Sezon ve piyasa değeri şablonlarının verisi sadece doldururken okunur (gece işinin canlı hesabı kullanmaz)
            veri = veri with
            {
                Sezonlar = await SezonIstatistikleriniOku(Top10Ureticiler.SonBitenSezonYili(bugun), veri.Oyuncular),
                GuncelDegerler = await GuncelDegerleriOku(bugun),
                KaynakListeleri = await KaynakListeleriniOku(),
                Hocalar = await HocaIsimleriniOku(),
                FormaNumaralari = await FormaNumaralariniOku(),
            };
            var listeler = Top10Ureticiler.HepsiniUret(veri, bugun)
                .Select(a => Top10Banka.Kontrol(a, kademeler, veri.BilinirlikSirasi, yasakli)).ToList();

            var mevcut = await Top10BankasiniOku();
            var yayinlar = (await Top10GecmisiniOku(new DateTime(2000, 1, 1)))
                .GroupBy(g => (g.Sablon, g.Anahtar)).ToDictionary(g => g.Key, g => g.Max(x => x.Tarih.Date));
            var kararlar = Top10Banka.Birlestir(listeler, mevcut.Select(m =>
                new Top10Banka.Mevcut(m.Id, m.Sablon, m.Anahtar, m.IcerikOzeti, m.Baslik, m.AltBaslik, m.SonYayinTarihi,
                    Top10Banka.SiraOzeti(m.Satirlar), Top10Banka.MetinOzeti(m.BaslikMetni, m.AltBaslikMetni, m.Satirlar))), bugun, yayinlar);

            var (yazilacak, yayinIsaretlenen) = Top10BankaYazim.Yazilacaklar(kararlar, mevcut, yayinlar, simdi,
                () => Guid.NewGuid().ToString(), yasakli);

            for (int i = 0; i < yazilacak.Count; i += YazmaParcasi)
                await _supabaseClient.From<Top10BankaKaydi>().Upsert(yazilacak.Skip(i).Take(YazmaParcasi).ToList());

            int Say(Top10Banka.Islem islem) => kararlar.Count(k => k.Islem == islem);
            await _supabaseClient.From<Top10BankaDoldurma>().Insert(new Top10BankaDoldurma
            {
                Zaman = simdi,
                Eklenen = Say(Top10Banka.Islem.Ekle),
                // Sadece değeri değişenler de güncellenen sayılır (tabloda ayrı kolon yok)
                Guncellenen = Say(Top10Banka.Islem.Guncelle) + Say(Top10Banka.Islem.DegerGuncelle),
                BaslikGuncellenen = Say(Top10Banka.Islem.BaslikGuncelle),
                Degismeyen = Say(Top10Banka.Islem.Degismedi),
                Korunan = Say(Top10Banka.Islem.Korunan),
            });

            Console.WriteLine($"\nTop 10 bankası dolduruldu ({bugun:yyyy-MM-dd}): {listeler.Count} liste üretildi. " +
                              $"Eklenen {Say(Top10Banka.Islem.Ekle)}, oyuncuları ya da sırası değişen {Say(Top10Banka.Islem.Guncelle)}, " +
                              $"sadece değerleri değişen (elle karar korundu) {Say(Top10Banka.Islem.DegerGuncelle)}, " +
                              $"sadece başlığı değişen {Say(Top10Banka.Islem.BaslikGuncelle)}, değişmeyen {Say(Top10Banka.Islem.Degismedi)}, " +
                              $"son {Top10Banka.TekrarGunu} günde yayınlandığı için korunan {Say(Top10Banka.Islem.Korunan)}; " +
                              $"geçmişten yayın tarihi işaretlenen {yayinIsaretlenen}.");
            Console.WriteLine("Yeni üretilen listeler (şablon: onaylı / aday / red): " + string.Join(", ", listeler.GroupBy(l => l.Sablon)
                .Select(g => $"{g.Key} {g.Count(l => l.Durum == Top10Banka.Onayli)}/{g.Count(l => l.Durum == Top10Banka.Aday)}/{g.Count(l => l.Durum == Top10Banka.Red)}")));
            var yazilanlar = yazilacak.Select(y => y.Id).ToHashSet();
            int yasakliSayisi = yazilacak.Concat(mevcut.Where(m => !yazilanlar.Contains(m.Id)))
                .Count(b => b.DurumNedeni == YasakliIcerik.Neden);
            Console.WriteLine($"Yasaklı içerik nedeniyle reddedilen liste (bankada): {yasakliSayisi}.");
            Console.WriteLine("Ayrıntı ve aday CSV'si için: --top10-banka-rapor");
        }

        // ---------------- --top10-banka-rapor ----------------

        // Terminale şablon başına onaylı / aday / red sayıları, en sık red nedenleri ve seçilebilir onaylı liste sayısı;
        // dosyaya elle karar bekleyen adaylar (CSV, ';' ayraçlı, UTF-8 BOM'lu).
        public async Task Top10BankaRapor(DateTime hedefTarih, string csvYolu)
        {
            var banka = await Top10BankasiniOku();
            var gecmis = await Top10GecmisiniOku(hedefTarih.AddDays(-Top10Banka.TekrarGunu));
            var yasakli = await Yasakli();
            var secilebilir = new Top10BankaSecici(yeniTurlerAcik: _top10YeniTurlerAcik)
                .SecilebilirSayisi(hedefTarih, banka.Select(b => BankaAdayi(b, yasakli)), gecmis);

            Console.WriteLine($"\nTop 10 bankası raporu ({banka.Count} liste):");
            Console.WriteLine($"   {"Şablon",-7}{"onaylı",8}{"aday",8}{"red",8}{"elle",8}");
            foreach (var g in banka.GroupBy(b => b.Sablon).OrderBy(g => g.Key, StringComparer.Ordinal))
                Console.WriteLine($"   {g.Key,-7}{g.Count(b => b.Durum == Top10Banka.Onayli),8}{g.Count(b => b.Durum == Top10Banka.Aday),8}" +
                                  $"{g.Count(b => b.Durum == Top10Banka.Red),8}{g.Count(b => b.ElleKarar),8}");
            Console.WriteLine($"   {"Toplam",-7}{banka.Count(b => b.Durum == Top10Banka.Onayli),8}{banka.Count(b => b.Durum == Top10Banka.Aday),8}" +
                              $"{banka.Count(b => b.Durum == Top10Banka.Red),8}{banka.Count(b => b.ElleKarar),8}");

            // Yasaklı içerik ayrı sayılır (058); 058'in işaretlediği satırlar elle karar sayılır, aşağıdaki sayıma girmez
            int yasakliRed = banka.Count(b => b.Durum == Top10Banka.Red && b.DurumNedeni == YasakliIcerik.Neden);
            int yasakliIsaretsiz = banka.Count(b => b.DurumNedeni != YasakliIcerik.Neden && BankaAdayi(b, yasakli).Yasakli);
            Console.WriteLine($"Yasaklı içerik nedeniyle reddedilen: {yasakliRed}" + (yasakliIsaretsiz == 0 ? "." :
                $"; yasaklı satırlı ama henüz işaretlenmemiş {yasakliIsaretsiz} liste (seçilmez; --top10-banka-doldur işaretler)."));

            var redNedenleri = banka.Where(b => b.Durum == Top10Banka.Red && !b.ElleKarar && b.DurumNedeni != YasakliIcerik.Neden)
                .GroupBy(b => Regex.Replace(b.DurumNedeni ?? "(nedensiz)", @"^\d+", "N"))
                .OrderByDescending(g => g.Count()).Take(8).ToList();
            if (redNedenleri.Count > 0)
            {
                Console.WriteLine("En sık red nedenleri:");
                foreach (var g in redNedenleri) Console.WriteLine($"   {g.Count(),4} × {g.Key}");
            }

            Console.WriteLine($"Seçilebilir onaylı liste ({hedefTarih:yyyy-MM-dd} için, son {Top10Banka.TekrarGunu} günde yayınlanmamış): " +
                              $"{secilebilir}. Bu kurallarla tekrarsız yaklaşık {secilebilir} gün yeter" +
                              (secilebilir < Top10BankaUyariSiniri ? $" (UYARI: {Top10BankaUyariSiniri}'ün altında)." : "."));

            // Yasaklı içerikli liste onaylanamaz: CSV'ye yazılmaz
            var adaylar = banka.Where(b => b.Durum == Top10Banka.Aday && !b.ElleKarar && !BankaAdayi(b, yasakli).Yasakli)
                .OrderBy(b => b.Sablon, StringComparer.Ordinal).ThenBy(b => b.Kolaylik ?? double.MaxValue).ToList();
            var csv = Top10Csv.RaporYaz(adaylar.Select(b =>
                new Top10Csv.RaporSatiri(b.Id, b.Sablon, b.Baslik, b.AltBaslik, b.Satirlar.OrderBy(s => s.Sira).ToList(), b.UnluSayisi, b.Kolaylik)));
            File.WriteAllText(csvYolu, csv, Top10Csv.BomluUtf8);
            Console.WriteLine($"Elle karar bekleyen {adaylar.Count} aday yazıldı: {Path.GetFullPath(csvYolu)}");
            Console.WriteLine("'karar' sütununa onay ya da red yazıp kaydet, sonra: --top10-onay <dosya>");
        }

        // ---------------- --top10-onay ----------------

        // Raporun CSV'sindeki kararları uygular: onay -> onayli, red -> red; elle_karar işaretlenir. Boş karar atlanır.
        public async Task<bool> Top10Onay(string dosya)
        {
            var (kararlar, hatalar) = Top10Csv.OnayOku(File.ReadAllText(dosya));
            foreach (var h in hatalar) Console.WriteLine($"HATA: {h}");

            var banka = (await Top10BankasiniOku()).ToDictionary(b => b.Id);
            var yasakli = await Yasakli();
            var degisen = new List<Top10BankaKaydi>();
            foreach (var (id, durum) in kararlar)
            {
                if (!banka.TryGetValue(id, out var kayit))
                {
                    Console.WriteLine($"Uyarı: {id} bankada yok, atlandı.");
                    continue;
                }
                // Elle onay yasaklı içeriği ezmez (058)
                if (durum == Top10Banka.Onayli && BankaAdayi(kayit, yasakli).Yasakli)
                {
                    Console.WriteLine($"Uyarı: '{kayit.Baslik}' yasaklı içerikli, onaylanamaz; atlandı.");
                    continue;
                }
                if (kayit.Durum == durum && kayit.ElleKarar) continue;
                kayit.Durum = durum;
                kayit.ElleKarar = true;
                kayit.DurumNedeni = durum == Top10Banka.Onayli ? "elle onay" : "elle red";
                degisen.Add(kayit);
            }

            for (int i = 0; i < degisen.Count; i += YazmaParcasi)
                await _supabaseClient.From<Top10BankaKaydi>().Upsert(degisen.Skip(i).Take(YazmaParcasi).ToList());

            Console.WriteLine($"Top 10 onay: dosyada {kararlar.Count} karar, değişen {degisen.Count} " +
                              $"({degisen.Count(d => d.Durum == Top10Banka.Onayli)} onay, {degisen.Count(d => d.Durum == Top10Banka.Red)} red).");
            return hatalar.Count == 0;
        }

        // ---------------- --top10-elle ----------------

        // Elle listeleri (katalog §6) bankaya ekler. Tek satır bile eşleşmezse liste eklenmez. Elle listeler aday girer.
        // Aynı başlıklı liste bankada varsa ve son 365 günde yayınlanmadıysa üzerine yazılır.
        public async Task<bool> Top10Elle(string dosya)
        {
            // Oyuncular süzülmez: yasaklı oyuncu eşleşir, liste Kontrol'de yasaklı içerik nedeniyle reddedilir
            var oyuncular = (await HepsiniOku<Oyuncu>("id, isim, uyruk, transfermarkt_id", o => o.Id, yasakliyiAt: false))
                .Select(o => new Top10Csv.ElleOyuncu(o.Id, o.Isim, o.Uyruk, o.TransfermarktId)).ToList();
            var sonuclar = Top10Csv.ElleOku(File.ReadAllText(dosya), oyuncular);
            var yasakli = await Yasakli();
            var kademeler = await KademeleriOku();
            var siralar = await BilinirlikSiralariniOku();
            var banka = (await Top10BankasiniOku()).ToDictionary(b => (b.Sablon, b.Anahtar));
            var simdi = DateTime.UtcNow;
            var bugun = UretimCalismasi.TurkiyeBugun(simdi);

            int eklenen = 0;
            bool hepsiTamam = true;
            foreach (var s in sonuclar)
            {
                if (s.Liste == null)
                {
                    hepsiTamam = false;
                    Console.WriteLine($"EKLENMEDİ: '{s.Baslik}'");
                    foreach (var h in s.Hatalar) Console.WriteLine($"   {h}");
                    continue;
                }

                var liste = Top10Banka.Kontrol(s.Liste, kademeler, siralar, yasakli);
                banka.TryGetValue((liste.Sablon, liste.Anahtar), out var onceki);
                if (onceki?.SonYayinTarihi is DateTime yayin && (bugun - yayin.Date).TotalDays < Top10Banka.TekrarGunu)
                {
                    hepsiTamam = false;
                    Console.WriteLine($"EKLENMEDİ: '{s.Baslik}' {yayin:yyyy-MM-dd} tarihinde yayınlandı, {Top10Banka.TekrarGunu} gün değiştirilemez.");
                    continue;
                }

                await _supabaseClient.From<Top10BankaKaydi>().Upsert(Top10BankaYazim.Kayit(liste, onceki?.Id ?? Guid.NewGuid().ToString(), simdi, onceki?.SonYayinTarihi));
                eklenen++;
                Console.WriteLine($"Eklendi: '{liste.Baslik}' ({liste.Durum}, {liste.UnluSayisi} ünlü)" + (onceki != null ? ", eski içeriğin üzerine yazıldı." : "."));
            }

            Console.WriteLine($"Top 10 elle: {sonuclar.Count} liste, eklenen {eklenen}.");
            return hepsiTamam;
        }

        // ---------------- S ve P şablonlarının verisi (Adım 3) ----------------

        private const string SezonKolonlari = "oyuncu_id, sezon, kulup_tm_id, turnuva_id, mac, gol, asist, dakika";

        // oyuncu_sezon_istatistikleri (049), 2000/01'den son biten sezona. Birincil anahtarı dört kolonlu olduğu için
        // SayfaliOkuyucu ile birincil anahtar sırasıyla, son okunan anahtardan devam ederek okunur; okunan satır sayısı
        // aynı filtreyle yapılan count'la karşılaştırılır. Tutmazsa ya da okunamazsa null döner: S şablonları bu doldurmada
        // liste üretmez, bankadaki S listelerine dokunulmaz. Eleme turları okunduktan sonra atlanır.
        private async Task<List<Top10SoruSecici.SezonSatiri>?> SezonIstatistikleriniOku(int sonSezon,
            IReadOnlyDictionary<string, Top10SoruSecici.OyuncuBilgisi> oyuncular)
        {
            try
            {
                var okunan = await _okuyucu.Oku(SezonKolonlari, SezonAnahtari, s => s
                    .Filter("sezon", Operator.GreaterThanOrEqual, Top10Ureticiler.BaslangicYili.ToString(System.Globalization.CultureInfo.InvariantCulture))
                    .Filter("sezon", Operator.LessThanOrEqual, sonSezon.ToString(System.Globalization.CultureInfo.InvariantCulture)));

                // Aynı oyuncu kimliği yüz binlerce satırda tekrar etmesin: oyuncular sözlüğündeki örnek kullanılır
                var kimlikler = oyuncular.Keys.ToDictionary(k => k);
                var tumu = new List<Top10SoruSecici.SezonSatiri>();
                var bilinmeyenTurnuvalar = new HashSet<string>();
                foreach (var r in okunan)
                {
                    if (!Turnuvalar.Hepsi.Contains(r.TurnuvaId)) bilinmeyenTurnuvalar.Add(r.TurnuvaId);
                    if (Turnuvalar.Eleme.Contains(r.TurnuvaId) || !kimlikler.TryGetValue(r.OyuncuId, out var id)) continue;
                    tumu.Add(new Top10SoruSecici.SezonSatiri(id, r.Sezon,
                        r.KulupTmId.ToString(System.Globalization.CultureInfo.InvariantCulture), r.TurnuvaId,
                        r.Mac, r.Gol, r.Asist, r.Dakika));
                }

                if (bilinmeyenTurnuvalar.Count > 0)
                    Console.WriteLine("Uyarı: Turnuvalar listesinde olmayan turnuva kimlikleri sayılmadı: " +
                                      string.Join(", ", bilinmeyenTurnuvalar.OrderBy(t => t, StringComparer.Ordinal)));
                Console.WriteLine($"Top 10: {tumu.Count} sezon istatistiği satırı okundu ({Top10Ureticiler.BaslangicYili}-{sonSezon}).");
                return tumu;
            }
            catch (Exception ex)
            {
                Console.WriteLine($"Uyarı: Sezon istatistikleri okunamadı, S şablonları bu doldurmada üretilmedi " +
                                  $"(049_sezon_istatistikleri.sql çalıştırıldı mı?): {ex.Message}");
                return null;
            }
        }

        // ---------------- --top10-sezon-kontrol ----------------

        // Sezon verisinin okunmasını kontrol eder, veritabanına yazmaz: sezon istatistiklerini gece işinin okuyucusuyla
        // (SezonIstatistikleriniOku) okur, S1 üreticisini çalıştırır ve verilen sezonda altı ligin gol krallığı ilk 12'sini
        // yazar. data_miner/sezon_kontrol.py raporunun 2. bölümüyle aynı biçimdedir (sıra: gol, az maç, isim).
        // dotnet run -- --top10-sezon-kontrol 2012
        public async Task Top10SezonKontrol(int sezon)
        {
            var bugun = UretimCalismasi.TurkiyeBugun(DateTime.UtcNow);
            var oyuncular = (await HepsiniOku<Oyuncu>("id, isim, uyruk", o => o.Id, yasakliyiAt: false))
                .ToDictionary(o => o.Id, o => new Top10SoruSecici.OyuncuBilgisi(o.Isim, o.Uyruk));
            var sezonlar = await SezonIstatistikleriniOku(Top10Ureticiler.SonBitenSezonYili(bugun), oyuncular);
            if (sezonlar == null) return;

            var veri = new Top10SoruSecici.Veri(new List<Kulup>(), new List<Top10SoruSecici.Transfer>(), oyuncular,
                new List<Top10SoruSecici.BallonDorSatiri>(), new Dictionary<string, int>(), sezonlar);
            var listeler = new SezonUretici("S1").Uret(veri, bugun)
                .Where(l => l.Anahtar.EndsWith($"|{sezon}", StringComparison.Ordinal)).ToList();
            if (listeler.Count == 0) Console.WriteLine($"{Top10SezonMetinleri.Sezon(sezon)} için S1 listesi üretilmedi.");
            foreach (var liste in listeler)
            {
                Console.WriteLine($"\n[S1 {liste.Anahtar}] {liste.Baslik}");
                var ilk12 = liste.Kayitlar.OrderByDescending(k => k.Deger).ThenBy(k => k.Ikincil ?? double.MaxValue)
                    .ThenBy(k => k.Isim, StringComparer.Ordinal).Take(12);
                int sira = 0;
                foreach (var k in ilk12)
                    Console.WriteLine($"  {++sira,2}. {k.Isim}: {k.DegerMetni}, {k.Ikincil} maç");
            }
        }

        // Profili son DegerUretici.TazelikGunu günde çekilmiş oyuncuların güncel kulübü, piyasa değeri ve doğum tarihi.
        // Okunamazsa null: P şablonları bu doldurmada liste üretmez.
        private async Task<List<Top10SoruSecici.GuncelDeger>?> GuncelDegerleriOku(DateTime bugun)
        {
            try
            {
                var sinir = bugun.Date.AddDays(-DegerUretici.TazelikGunu - 1).ToString("yyyy-MM-dd");
                var degerler = (await HepsiniOku<OyuncuGuncelDeger>("id, guncel_kulup_tm_id, guncel_piyasa_degeri, profil_cekim_tarihi, dogum_tarihi",
                        o => o.Id, s => s.Filter("profil_cekim_tarihi", Operator.GreaterThanOrEqual, sinir), yasakliyiAt: false))
                    .Select(o => new Top10SoruSecici.GuncelDeger(o.Id,
                        o.GuncelKulupTmId?.ToString(System.Globalization.CultureInfo.InvariantCulture),
                        o.GuncelPiyasaDegeri, o.ProfilCekimTarihi, o.DogumTarihi))
                    .ToList();
                Console.WriteLine($"Top 10: profili {DegerUretici.TazelikGunu} günde çekilmiş {degerler.Count} oyuncunun güncel değeri okundu.");
                return degerler;
            }
            catch (Exception ex)
            {
                Console.WriteLine($"Uyarı: Güncel piyasa değerleri okunamadı, P şablonları bu doldurmada üretilmedi: {ex.Message}");
                return null;
            }
        }

        // ---------------- Kaynaklı listelerin verisi (Adım 5) ----------------

        // top10_kaynak_listeleri'nin durumu tamam olan listeleri (050). Okunamazsa null: K, B2 ve B3 şablonları bu
        // doldurmada liste üretmez, bankadaki listelerine dokunulmaz.
        private async Task<List<Top10SoruSecici.KaynakListesi>?> KaynakListeleriniOku()
        {
            try
            {
                var listeler = (await HepsiniOku<Top10KaynakListesiKaydi>(
                        "id, kod, anahtar, baslik_degiskeni, kaynak_url, cekim_tarihi, satirlar, durum", k => k.Id,
                        s => s.Filter("durum", Operator.Equals, KaynakUretici.Tamam)))
                    .Select(k => new Top10SoruSecici.KaynakListesi(k.Kod, k.Anahtar, k.BaslikDegiskeni, k.KaynakUrl,
                        k.CekimTarihi, k.Durum, k.Satirlar.Select(s =>
                            new Top10SoruSecici.KaynakSatiri(s.Sira, s.CevapId, s.KaynakIsim, s.Deger, s.Mac, s.Ipucu,
                                HocaDonemiUretici.Tarih(s.BasTarih), HocaDonemiUretici.Tarih(s.BitTarih))).ToList()))
                    .ToList();
                Console.WriteLine($"Top 10: {listeler.Count} kaynaklı liste okundu (durumu tamam olanlar).");
                return listeler;
            }
            catch (Exception ex)
            {
                Console.WriteLine($"Uyarı: Kaynaklı listeler okunamadı, K, B2 ve B3 şablonları bu doldurmada üretilmedi " +
                                  $"(050_kaynakli_listeler.sql çalıştırıldı mı?): {ex.Message}");
                return null;
            }
        }

        // teknik_direktorler: id -> isim. Okunamazsa null: hoca listelerinde isim kaynaktaki haliyle yazılır.
        private async Task<IReadOnlyDictionary<string, string>?> HocaIsimleriniOku()
        {
            try
            {
                return (await HepsiniOku<TeknikDirektorIsmi>("id, isim", h => h.Id)).ToDictionary(h => h.Id, h => h.Isim);
            }
            catch (Exception ex)
            {
                Console.WriteLine($"Uyarı: Teknik direktör isimleri okunamadı, hoca listelerinde kaynaktaki isim yazıldı: {ex.Message}");
                return null;
            }
        }

        // ---------------- Forma numaraları (Adım 7b) ----------------

        // oyuncu_forma_numaralari (057). Okunamazsa null: F şablonları bu doldurmada liste üretmez, bankadaki F listelerine
        // dokunulmaz.
        private async Task<List<Top10SoruSecici.FormaSatiri>?> FormaNumaralariniOku()
        {
            try
            {
                var satirlar = (await HepsiniOku<OyuncuFormaNumarasi>(
                        "id, oyuncu_id, kaynak_isim, sezon, kulup_tm_id, milli_takim, turnuva, numara", f => f.Id))
                    .Select(f => new Top10SoruSecici.FormaSatiri(f.OyuncuId, f.KaynakIsim, f.Sezon,
                        f.KulupTmId?.ToString(System.Globalization.CultureInfo.InvariantCulture), f.MilliTakim, f.Turnuva, f.Numara))
                    .ToList();
                Console.WriteLine($"Top 10: {satirlar.Count} forma numarası satırı okundu " +
                                  $"({satirlar.Count(f => f.KulupTmId != null)} kulüp, {satirlar.Count(f => f.MilliTakim != null)} milli takım).");
                return satirlar;
            }
            catch (Exception ex)
            {
                Console.WriteLine($"Uyarı: Forma numaraları okunamadı, F şablonları bu doldurmada üretilmedi " +
                                  $"(057_forma_numaralari.sql çalıştırıldı mı?): {ex.Message}");
                return null;
            }
        }

        // ---------------- --top10-forma-kontrol ----------------

        // Forma listelerini bankaya yazmadan kontrol eder: verilen şablonun (varsayılan F1) Galatasaray, Real Madrid ve
        // F3'ün Brezilya listesini üretip ortak kontrolden geçirir ve terminale yazar (durum, neden, satırlar, ipuçları).
        // Wikipedia ve Transfermarkt'la elle karşılaştırmak içindir. F1 kulüp listesi olduğu için Brezilya F3'ten gelir.
        // dotnet run -- --top10-forma-kontrol
        public async Task Top10FormaKontrol()
        {
            var bugun = UretimCalismasi.TurkiyeBugun(DateTime.UtcNow);
            var kademeler = await KademeleriOku();
            var siralar = await BilinirlikSiralariniOku();
            var oyuncular = (await HepsiniOku<Oyuncu>("id, isim, uyruk", o => o.Id))
                .ToDictionary(o => o.Id, o => new Top10SoruSecici.OyuncuBilgisi(o.Isim, o.Uyruk));
            var formalar = await FormaNumaralariniOku();
            if (formalar == null) return;
            var veri = new Top10SoruSecici.Veri(new List<Kulup>(), new List<Top10SoruSecici.Transfer>(), oyuncular,
                new List<Top10SoruSecici.BallonDorSatiri>(), siralar,
                await SezonIstatistikleriniOku(Top10Ureticiler.SonBitenSezonYili(bugun), oyuncular),
                FormaNumaralari: formalar);

            foreach (var (sablon, anahtar) in new[] { ("F1", "141"), ("F1", "418"), ("F3", "Brazil") })
            {
                var aday = new FormaUretici(sablon).Uret(veri, bugun).FirstOrDefault(l => l.Anahtar == anahtar);
                if (aday == null)
                {
                    Console.WriteLine($"\n[{sablon} {anahtar}] liste üretilmedi (veri yok ya da 10 farklı oyuncu çıkmadı).");
                    continue;
                }
                var liste = Top10Banka.Kontrol(aday, kademeler, siralar);
                Console.WriteLine($"\n[{sablon} {anahtar}] {liste.Baslik}" + (liste.AltBaslik == null ? "" : $" ({liste.AltBaslik})"));
                Console.WriteLine($"   Durum: {liste.Durum}, {liste.UnluSayisi} ünlü" + (liste.DurumNedeni == null ? "" : $" · {liste.DurumNedeni}"));
                foreach (var s in liste.Satirlar)
                {
                    var kademe = s.CevapId != null && kademeler.TryGetValue(s.CevapId, out var k) ? k.ToString() : "-";
                    Console.WriteLine($"   {s.Sira,2}. {s.Isim} ({s.Uyruk}) · {s.SatirIpucu} · {kademe}" +
                                      (s.CevapId == null ? "  <- eşleşmedi" : ""));
                }
            }
        }

        // ---------------- Ortak ----------------

        private Task<List<Top10BankaKaydi>> Top10BankasiniOku() => HepsiniOku<Top10BankaKaydi>(BankaKolonlari, b => b.Id);

        // Yasakli: satırlarından biri yasaklı oyuncu ya da konusu yasaklı ülke; her okumada bankanın satırlarından
        // hesaplanır (banka yeniden doldurulmasa da yeni yasak bir sonraki gece etkilidir)
        private static Top10BankaSecici.Aday BankaAdayi(Top10BankaKaydi b, YasakliIcerik yasakli) => new(b.Id, b.Sablon, b.Anahtar, b.Eksen,
            b.ListeTuru, b.CevapTipi, b.Durum, b.Kolaylik, b.SonYayinTarihi, b.GecerlilikBitis,
            yasakli.ListeYasakli(b.Sablon, b.Anahtar, b.CevapTipi, b.Satirlar));
    }
}
