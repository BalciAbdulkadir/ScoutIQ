using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Threading.Tasks;
using ScoutIQ.API.Models;
using ScoutIQ.API.Oyunlar;
using static Supabase.Postgrest.Constants;

namespace ScoutIQ.API.Jobs
{
    // FL Kariyer (Mod 6): üç mod (kariyer_kolay, kariyer_orta, kariyer_zor), her biri 5 soru. Sadece KariyerYoluAcik
    // açıkken üretilir (UretimCalismasi). Yollar 066'nın tablolarından okunur (data_miner/kariyer_yollari.py yazar);
    // cevaplar ve ipuçları 067'nin kariyer_yolu_cevaplari tablosuna yazılır, soru verisinde sadece duraklar vardır.
    // Modlar sırayla üretilir: önceki modda seçilenler ve hedef günün var olan Kariyer cevapları sonraki modda çıkmaz.
    public partial class DailyQuestionJob
    {
        public static readonly IReadOnlyList<string> KariyerOyunTipleri =
            Enum.GetValues<Zorluk>().Select(z => ZorlukDagilimi.OyunTipi(KariyerYoluSoruSecici.Oyun, z)).ToList();

        // Seçilen oyuncunun yolu ya da bilgisi okunamazsa o oyuncu dışarıda bırakılıp yeniden seçilir (en fazla bu kadar)
        private const int KariyerSecimDenemesi = 5;

        private record KariyerVerisi(
            List<KariyerYoluSoruSecici.Aday> Adaylar,
            Dictionary<string, IReadOnlyList<string>> ImzaGruplari,
            Dictionary<string, DateTime> SonKullanim,
            HashSet<string> HedefGunuKullanilanlar);

        // Kurulmuş bir soru: seçim, duraklar ve ipuçları
        private record KariyerSorusu(KariyerYoluSoruSecici.Soru Secim, IReadOnlyList<KariyerYoluSoruSecici.Durak> Duraklar,
            KariyerOyuncusu Oyuncu);

        private async Task UretKariyerOyunlari(DateTime tarih)
        {
            var eksikler = await EksikModlar(KariyerYoluSoruSecici.Oyun, tarih);
            if (eksikler.Count == 0) return;

            var veri = await KariyerVerisiniOku(tarih);
            KariyerHavuzunuYaz(veri);
            var haric = new HashSet<string>(veri.HedefGunuKullanilanlar);

            foreach (var zorluk in eksikler)
            {
                var sorular = await KariyerSorulariniKur(zorluk, veri, haric);
                if (sorular == null) continue;

                var oyun = await OyunEkle(KariyerYoluSoruSecici.Oyun, zorluk, tarih,
                    KariyerYoluSoruSecici.SoruVerisi(sorular.Select(s => s.Duraklar)));
                if (oyun == null) continue;

                // Cevaplar yazılamazsa oyun cevapsız kalır: silinir, bir sonraki çalıştırmada yeniden üretilir
                try
                {
                    await _supabaseClient.From<KariyerYoluCevabi>().Insert(KariyerCevaplari(oyun.Id, sorular));
                }
                catch
                {
                    await _supabaseClient.From<GunlukOyun>().Where(g => g.Id == oyun.Id).Delete();
                    throw;
                }

                foreach (var s in sorular) haric.UnionWith(s.Secim.KabulEdilen);
                KariyerSorulariniYaz(sorular);
            }
        }

        private static List<KariyerYoluCevabi> KariyerCevaplari(string oyunId, List<KariyerSorusu> sorular) =>
            sorular.Select((s, i) => new KariyerYoluCevabi
            {
                OyunId = oyunId,
                SoruIndex = i,
                OyuncuId = s.Secim.OyuncuId,
                KabulEdilen = s.Secim.KabulEdilen.ToArray(),
                Uyruk = s.Oyuncu.Uyruk,
                BayrakUrl = string.IsNullOrWhiteSpace(s.Oyuncu.Uyruk) ? null : Logolar.Bayrak(s.Oyuncu.Uyruk),
                DogumYili = KariyerYoluSoruSecici.DogumYili(s.Oyuncu.DogumTarihi),
                BasHarfler = KariyerYoluSoruSecici.BasHarfler(s.Oyuncu.Isim),
            }).ToList();

        // Seçer, seçilenlerin yolunu ve bilgisini okur. Yolu boş ya da bilgisi okunamayan oyuncu dışarıda bırakılıp yeniden
        // seçilir. 5 soru kurulamazsa null.
        private async Task<List<KariyerSorusu>?> KariyerSorulariniKur(Zorluk zorluk, KariyerVerisi veri, HashSet<string> haric)
        {
            var bozuk = new HashSet<string>();
            for (int deneme = 0; deneme < KariyerSecimDenemesi; deneme++)
            {
                var adaylar = veri.Adaylar.Where(a => !bozuk.Contains(a.OyuncuId)).ToList();
                var sonuc = new KariyerYoluSoruSecici().Sec(zorluk, adaylar, veri.ImzaGruplari, veri.SonKullanim, haric, await Yasakli());
                foreach (var uyari in sonuc.Uyarilar) Console.WriteLine($"Uyarı: {uyari}");
                if (sonuc.Sorular == null) return null;

                var idler = sonuc.Sorular.Select(s => s.OyuncuId).ToList();
                var yollar = await KariyerYollariniOku(idler);
                var oyuncular = (await _supabaseClient.From<KariyerOyuncusu>().Select("id, isim, uyruk, dogum_tarihi")
                        .Filter("id", Operator.In, idler.Cast<object>().ToList()).Get()).Models
                    .ToDictionary(o => o.Id);

                var kurulan = new List<KariyerSorusu>();
                foreach (var s in sonuc.Sorular)
                {
                    if (yollar.TryGetValue(s.OyuncuId, out var duraklar) && duraklar.Count > 0 && oyuncular.TryGetValue(s.OyuncuId, out var o))
                        kurulan.Add(new KariyerSorusu(s, duraklar, o));
                    else
                        bozuk.Add(s.OyuncuId);
                }
                if (kurulan.Count == sonuc.Sorular.Count) return kurulan;
                Console.WriteLine($"Uyarı: Kariyer ({zorluk}): {bozuk.Count} oyuncunun yolu ya da bilgisi okunamadı, yeniden seçiliyor.");
            }
            Console.WriteLine($"Uyarı: Kariyer ({zorluk}): {KariyerSecimDenemesi} denemede 5 soru kurulamadı.");
            return null;
        }

        // Oyuncuların yolları, eskiden yeniye; durak kulübü kulupler'de varsa (A takım) kulup_id doldurulur
        private async Task<Dictionary<string, IReadOnlyList<KariyerYoluSoruSecici.Durak>>> KariyerYollariniOku(List<string> oyuncuIdleri)
        {
            var duraklar = (await _supabaseClient.From<KariyerYolDuragi>()
                    .Select("oyuncu_id, sira, kulup_tm_id, baslangic_yili, bitis_yili, kiralik")
                    .Filter("oyuncu_id", Operator.In, oyuncuIdleri.Cast<object>().ToList()).Get()).Models;
            if (duraklar.Count == 0) return new();

            var tmIdleri = duraklar.Select(d => d.KulupTmId).Distinct().Cast<object>().ToList();
            var kulupler = (await _supabaseClient.From<KariyerKulubu>().Select("tm_id, isim, logo_url")
                    .Filter("tm_id", Operator.In, tmIdleri).Get()).Models
                .ToDictionary(k => k.TmId);
            var kulupIdleri = (await KulupleriOku())
                .GroupBy(k => k.TransfermarktId)
                .ToDictionary(g => g.Key, g => g.First().Id);

            var sonuc = new Dictionary<string, IReadOnlyList<KariyerYoluSoruSecici.Durak>>();
            foreach (var g in duraklar.GroupBy(d => d.OyuncuId))
            {
                List<KariyerYoluSoruSecici.Durak>? yol = new();
                foreach (var d in g.OrderBy(d => d.Sira))
                {
                    // Kulübü bulunamayan durak (066'daki yabancı anahtar bunu engeller) yolu bozar: oyuncu soru olmaz
                    if (!kulupler.TryGetValue(d.KulupTmId, out var k)) { yol = null; break; }
                    yol.Add(new KariyerYoluSoruSecici.Durak(
                        kulupIdleri.GetValueOrDefault(d.KulupTmId.ToString(CultureInfo.InvariantCulture)),
                        d.KulupTmId, k.Isim, k.LogoUrl, d.BaslangicYili, d.BitisYili, d.Kiralik));
                }
                if (yol != null) sonuc[g.Key] = yol;
            }
            return sonuc;
        }

        // Adaylar (uygun, Kariyer bandı olan, yasaklı değil), imza grupları ve Kariyer geçmişi
        private async Task<KariyerVerisi> KariyerVerisiniOku(DateTime tarih)
        {
            // Yasaklı oyuncuların satırları burada atılır: aday ve kabul edilen olmazlar
            var ozetler = await HepsiniOku<KariyerYoluOzet>("oyuncu_id, imza, uygun", o => o.OyuncuId, anahtarKolon: "oyuncu_id");
            var imzali = ozetler.Where(o => !string.IsNullOrEmpty(o.Imza)).ToList();

            // Genel kademe değil, Kariyer'e özel bilinirlik bandı kullanılır (KariyerKademesi)
            var siralar = await BilinirlikSiralariniOku();
            var overridelar = (await HepsiniOku<Oyuncu>("id, kademe_override", o => o.Id,
                    s => s.Filter("kademe_override", Operator.In, new List<object> { "unlu", "bilinen", "diger", "cevap" })))
                .ToDictionary(o => o.Id, o => o.KademeOverride);

            var adaylar = new List<KariyerYoluSoruSecici.Aday>();
            foreach (var o in imzali.Where(o => o.Uygun))
            {
                int? sira = siralar.TryGetValue(o.OyuncuId, out var n) ? n : null;
                var kademe = KariyerYoluSoruSecici.KariyerKademesi(sira, overridelar.GetValueOrDefault(o.OyuncuId));
                if (kademe != null) adaylar.Add(new KariyerYoluSoruSecici.Aday(o.OyuncuId, kademe.Value, o.Imza!));
            }

            // Kabul edilenler banda bakmaz: aynı yolu olan herkes doğru cevaptır
            var gruplar = imzali.GroupBy(o => o.Imza!, StringComparer.Ordinal)
                .ToDictionary(g => g.Key, g => (IReadOnlyList<string>)g.Select(o => o.OyuncuId).ToList(), StringComparer.Ordinal);

            var gecmis = await KariyerGecmisiniOku();
            var sonKullanim = KariyerYoluSoruSecici.SonKullanimlar(gecmis.Select(g => (g.Tarih, (IEnumerable<string>)g.KabulEdilen)));
            var hedefGunu = gecmis.Where(g => g.Tarih.Date == tarih.Date).SelectMany(g => g.KabulEdilen).ToHashSet();

            return new KariyerVerisi(adaylar, gruplar, sonKullanim, hedefGunu);
        }

        // Kariyer'de sorulmuş bütün sorular: hedef tarih ve kabul edilen oyuncular. 067 çalıştırılmadıysa hata fırlatır.
        private async Task<List<(DateTime Tarih, string[] KabulEdilen)>> KariyerGecmisiniOku()
        {
            var tipler = KariyerOyunTipleri.Cast<object>().ToList();
            var oyunlar = (await HepsiniOku<GunlukOyun>("id, oyun_tipi, tarih", g => g.Id,
                    s => s.Filter("oyun_tipi", Operator.In, tipler)))
                .ToDictionary(g => g.Id, g => g.Tarih.Date);
            if (oyunlar.Count == 0) return new();

            var cevaplar = await _okuyucu.Oku<KariyerYoluCevabi>("oyun_id, soru_index, oyuncu_id, kabul_edilen", new[]
            {
                new SayfaliOkuyucu.Kolon<KariyerYoluCevabi>("oyun_id", c => c.OyunId),
                new SayfaliOkuyucu.Kolon<KariyerYoluCevabi>("soru_index", c => c.SoruIndex.ToString(CultureInfo.InvariantCulture)),
            });
            return cevaplar
                .Where(c => oyunlar.ContainsKey(c.OyunId))
                .Select(c => (oyunlar[c.OyunId], c.KabulEdilen.Length > 0 ? c.KabulEdilen : new[] { c.OyuncuId }))
                .ToList();
        }

        // 20.00 çalışması: her Kariyer bandında uygun ve Kariyer'de hiç sorulmamış oyuncu sayısı
        public async Task<IReadOnlyDictionary<Kademe, int>> KariyerKullanilmamisAdaySayilari(DateTime hedefTarih)
        {
            await Yasakli();
            var veri = await KariyerVerisiniOku(hedefTarih);
            return KariyerYoluSoruSecici.KullanilmamisSayilari(veri.Adaylar, veri.SonKullanim, await Yasakli());
        }

        // Veritabanına yazmadan hedef gün için üç modu sırayla seçip ekrana basar:
        // dotnet run -- --kariyer-onizleme [--tarih yyyy-MM-dd]
        public async Task KariyerOnizleme(DateTime tarih)
        {
            KariyerVerisi veri;
            try
            {
                veri = await KariyerVerisiniOku(tarih);
            }
            catch (Exception ex)
            {
                Console.WriteLine($"HATA: Kariyer verisi okunamadı (066 ve 067 çalıştırıldı mı, kariyer_yollari.py yazdı mı?): {ex.Message}");
                return;
            }
            KariyerHavuzunuYaz(veri);

            var haric = new HashSet<string>(veri.HedefGunuKullanilanlar);
            foreach (var zorluk in Enum.GetValues<Zorluk>())
            {
                Console.WriteLine($"\nKariyer ({zorluk}) önizleme, {tarih:yyyy-MM-dd} (veritabanına yazılmadı):");
                var sorular = await KariyerSorulariniKur(zorluk, veri, haric);
                if (sorular == null)
                {
                    Console.WriteLine("   5 soru kurulamadı.");
                    continue;
                }
                foreach (var s in sorular) haric.UnionWith(s.Secim.KabulEdilen);
                KariyerSorulariniYaz(sorular);
            }
        }

        private static void KariyerHavuzunuYaz(KariyerVerisi veri)
        {
            var sayilar = KariyerYoluSoruSecici.KullanilmamisSayilari(veri.Adaylar, veri.SonKullanim);
            var toplam = veri.Adaylar.GroupBy(a => a.Kademe).ToDictionary(g => g.Key, g => g.Count());
            Console.WriteLine("Kariyer havuzu (uygun / hiç sorulmamış): " + string.Join(", ", Enum.GetValues<Kademe>()
                .Select(k => $"{ZorlukDagilimi.Metin(k)} ({KariyerYoluSoruSecici.BantAraligi(k)}) {toplam.GetValueOrDefault(k)} / {sayilar[k]}")) +
                $"; hedef günde zaten kullanılan {veri.HedefGunuKullanilanlar.Count} oyuncu.");
        }

        private static void KariyerSorulariniYaz(List<KariyerSorusu> sorular)
        {
            for (int i = 0; i < sorular.Count; i++)
            {
                var s = sorular[i];
                var yol = string.Join(" > ", s.Duraklar.Select(d =>
                    $"{d.Isim}{(d.Kiralik ? " (K)" : "")} {d.Baslangic?.ToString(CultureInfo.InvariantCulture) ?? "?"}–{d.Bitis?.ToString(CultureInfo.InvariantCulture) ?? ""}"));
                var digerleri = s.Secim.KabulEdilen.Count > 1 ? $", aynı yolu olan {s.Secim.KabulEdilen.Count - 1} oyuncu daha" : "";
                Console.WriteLine($"   {i + 1}. {s.Oyuncu.Isim} ({ZorlukDagilimi.Metin(s.Secim.Kademe)}, " +
                                  $"{KariyerYoluSoruSecici.BasHarfler(s.Oyuncu.Isim)}{digerleri}): {yol}");
            }
        }
    }
}
