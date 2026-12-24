using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;

namespace ScoutIQ.API.Oyunlar
{
    // FL Kariyer (Mod 6) bir modunun 5 sorusunu seçer. Her soru bir futbolcunun kulüp yoludur (066_kariyer_yollari.sql,
    // data_miner/kariyer_yollari.py). Veritabanına dokunmaz: adayları, imza gruplarını ve kullanım geçmişini parametre
    // olarak alır, kurallar gerçek veri olmadan test edilir (CLAUDE.md madde 7, Mod 6).
    //   - Aday: kariyer_yolu_ozet.uygun, imzası dolu, Kariyer bandı var (KariyerKademesi), yasaklı değil. Çağıran taraf
    //     yasaklıları zaten atar (HepsiniOku); seçici yasaklıyı yine de aday ve kabul edilen saymaz.
    //   - Dağılım ZorlukDagilimi'nden: kolay 5 ünlü, orta 3 ünlü + 2 bilinen, zor 2 ünlü + 2 bilinen + 1 diğer.
    //     Kademeler genel kademe değil, Kariyer'e özel bilinirlik bantlarıdır (24 Aralık 2026 kararı): ünlü sıra 1–500,
    //     bilinen 501–1000, diğer 1001–1500; sonrası soru olmaz. kademe_override doluysa bandı o belirler.
    //   - Tekrar (hedef tarihe göre): önce Kariyer'de hiç sorulmamış oyuncular, rastgele; kalmayınca en uzun süredir
    //     sorulmamış olandan başlanır. Bir soruda kabul edilen (aynı yolu olan) bütün oyuncular o gün sorulmuş sayılır:
    //     aynı yol başka bir isimle hemen tekrar gelmesin.
    //   - Aynı hedef tarihte üç modda aynı oyuncu çıkmaz (haric: o günün var olan Kariyer cevapları ve bu çalışmada önceki
    //     modlarda seçilenlerin kabul edilenleri). Aynı oyunda aynı imzalı iki soru olmaz.
    //   - Bir kademede aday yetmezse eksik pay bir kolay kademeye kayar (diğer -> bilinen -> ünlü), uyarı yazılır. Ünlü de
    //     yetmezse aynı gün kuralı o mod için kalkar (uyarıyla); o da yetmezse null.
    //   - Sıra: ünlü sorular önce, sonra bilinen, sonra diğer; kademe içinde rastgele.
    public class KariyerYoluSoruSecici
    {
        public const string Oyun = "kariyer";
        public const int SoruSayisi = 5;

        // 20.00 çalışmasında bir kademede uygun ve hiç sorulmamış oyuncu bu sayının altındaysa uyarı e-postası
        public const int UyariSiniri = 20;

        // Kariyer'e özel bilinirlik bantları (24 Aralık 2026 kararı): Kariyer'de cevap tek kişidir, Kesişim kademeleri çok zor
        // kalıyordu. Bant sınırları bilinirlik sırasıdır (1 en bilinen). Sınırın dışındaki oyuncu Kariyer'de soru olmaz.
        public const int BantASonu = 500;   // Unlu
        public const int BantBSonu = 1000;  // Bilinen
        public const int BantCSonu = 1500;  // Diger

        // sira: bilinirlik sırası (yoksa null). kademeOverride: oyuncular.kademe_override (doluysa sıraya bakılmaz).
        // Dönen kademe seçicide kullanılır; null: Kariyer'de soru olmaz.
        public static Kademe? KariyerKademesi(int? sira, string? kademeOverride)
        {
            if (kademeOverride != null) return ZorlukDagilimi.Coz(null, kademeOverride);
            return sira switch
            {
                null => null,
                <= BantASonu => Kademe.Unlu,
                <= BantBSonu => Kademe.Bilinen,
                <= BantCSonu => Kademe.Diger,
                _ => null
            };
        }

        // Bandın sıra aralığı, önizleme ve log için: "1–500"
        public static string BantAraligi(Kademe kademe) => kademe switch
        {
            Kademe.Unlu => $"1–{BantASonu}",
            Kademe.Bilinen => $"{BantASonu + 1}–{BantBSonu}",
            _ => $"{BantBSonu + 1}–{BantCSonu}"
        };

        // Cloud Run ortam değişkeni / appsettings KariyerYoluAcik ("true" ya da "1"); varsayılan kapalı. Açılınca gece işi
        // Kariyer'in üç modunu üretir ve eksik sayar. 067 çalıştırılmadan açılmaz.
        public static bool Acik(string? ayar) => IzgaraSoruSecici.YeniBasliklarAcik(ayar);

        public record Aday(string OyuncuId, Kademe Kademe, string Imza);

        // KabulEdilen: aynı imzalı bütün oyuncular (asıl cevap dahil, yasaklılar hariç). Kademe: asıl cevabın Kariyer bandı.
        public record Soru(string OyuncuId, Kademe Kademe, string Imza, IReadOnlyList<string> KabulEdilen);

        public record Sonuc(List<Soru>? Sorular, List<string> Uyarilar);

        private readonly Random _rastgele;

        public KariyerYoluSoruSecici(Random? rastgele = null)
        {
            _rastgele = rastgele ?? Random.Shared;
        }

        // adaylar: uygun oyuncular. imzaGruplari: imza -> o imzalı bütün oyuncular (uygun olsun olmasın; kabul edilen için).
        // sonKullanim: oyuncu -> Kariyer'de kabul edilen olduğu en son hedef tarih. haric: bu hedef tarihte zaten kullanılanlar.
        public Sonuc Sec(Zorluk zorluk, IReadOnlyCollection<Aday> adaylar, IReadOnlyDictionary<string, IReadOnlyList<string>> imzaGruplari,
            IReadOnlyDictionary<string, DateTime> sonKullanim, IReadOnlySet<string> haric, YasakliIcerik? yasakli = null)
        {
            yasakli ??= YasakliIcerik.Bos;
            var uyarilar = new List<string>();

            var sorular = Kur(zorluk, adaylar, imzaGruplari, sonKullanim, haric, yasakli, uyarilar);
            if (sorular == null && haric.Count > 0)
            {
                uyarilar.Add($"Kariyer ({zorluk}): aynı gün kuralıyla 5 soru kurulamadı, kural bu mod için kalktı.");
                sorular = Kur(zorluk, adaylar, imzaGruplari, sonKullanim, new HashSet<string>(), yasakli, uyarilar);
            }
            if (sorular == null)
                uyarilar.Add($"Kariyer ({zorluk}): yeterli uygun oyuncu yok, 5 soru kurulamadı.");
            return new Sonuc(sorular, uyarilar);
        }

        private List<Soru>? Kur(Zorluk zorluk, IReadOnlyCollection<Aday> adaylar, IReadOnlyDictionary<string, IReadOnlyList<string>> imzaGruplari,
            IReadOnlyDictionary<string, DateTime> sonKullanim, IReadOnlySet<string> haric, YasakliIcerik yasakli, List<string> uyarilar)
        {
            var dagilim = ZorlukDagilimi.Dagit(zorluk, SoruSayisi);
            var secilenler = new List<Aday>();
            var kullanilanImzalar = new HashSet<string>(StringComparer.Ordinal);

            // En zor kademeden başlanır: eksik kalan pay bir kolay kademeye eklenir
            int devreden = 0;
            foreach (var kademe in new[] { Kademe.Diger, Kademe.Bilinen, Kademe.Unlu })
            {
                int gereken = dagilim.GetValueOrDefault(kademe) + devreden;
                devreden = 0;
                if (gereken == 0) continue;

                var sira = Sirala(adaylar.Where(a => a.Kademe == kademe && !string.IsNullOrEmpty(a.Imza)
                                                      && !haric.Contains(a.OyuncuId) && !yasakli.OyuncuYasakli(a.OyuncuId)),
                                  sonKullanim);
                int alinan = 0;
                foreach (var aday in sira)
                {
                    if (alinan == gereken) break;
                    if (!kullanilanImzalar.Add(aday.Imza)) continue;
                    secilenler.Add(aday);
                    alinan++;
                }

                if (alinan < gereken)
                {
                    if (kademe == Kademe.Unlu) return null;
                    devreden = gereken - alinan;
                    var kolay = kademe == Kademe.Diger ? Kademe.Bilinen : Kademe.Unlu;
                    uyarilar.Add($"Kariyer ({zorluk}): {ZorlukDagilimi.Metin(kademe)} kademesinde {devreden} soru eksik, " +
                                 $"{ZorlukDagilimi.Metin(kolay)} kademesinden alınıyor.");
                }
            }

            // Ünlü önce, sonra bilinen, sonra diğer; kademe içinde rastgele
            return secilenler
                .GroupBy(a => a.Kademe)
                .OrderBy(g => g.Key)
                .SelectMany(g => g.OrderBy(_ => _rastgele.Next()))
                .Select(a => new Soru(a.OyuncuId, a.Kademe, a.Imza, KabulEdilen(a, imzaGruplari, yasakli)))
                .ToList();
        }

        // Hiç sorulmamışlar önce (rastgele), sonra en uzun süredir sorulmamış olandan (eşitlikte rastgele)
        private List<Aday> Sirala(IEnumerable<Aday> adaylar, IReadOnlyDictionary<string, DateTime> sonKullanim) =>
            adaylar
                .Select(a => (Aday: a, Son: sonKullanim.TryGetValue(a.OyuncuId, out var t) ? t : (DateTime?)null, Sans: _rastgele.Next()))
                .OrderBy(x => x.Son.HasValue)
                .ThenBy(x => x.Son ?? DateTime.MinValue)
                .ThenBy(x => x.Sans)
                .Select(x => x.Aday)
                .ToList();

        public static IReadOnlyList<string> KabulEdilen(Aday aday, IReadOnlyDictionary<string, IReadOnlyList<string>> imzaGruplari, YasakliIcerik yasakli)
        {
            var liste = imzaGruplari.TryGetValue(aday.Imza, out var grup) ? grup.ToList() : new List<string>();
            if (!liste.Contains(aday.OyuncuId)) liste.Add(aday.OyuncuId);
            return liste.Where(id => !yasakli.OyuncuYasakli(id)).Distinct().OrderBy(id => id == aday.OyuncuId ? 0 : 1).ThenBy(id => id, StringComparer.Ordinal).ToList();
        }

        // Bir kademede uygun ve Kariyer'de hiç kabul edilen olmamış oyuncu sayısı (20.00 uyarısı)
        public static Dictionary<Kademe, int> KullanilmamisSayilari(IEnumerable<Aday> adaylar, IReadOnlyDictionary<string, DateTime> sonKullanim,
            YasakliIcerik? yasakli = null)
        {
            yasakli ??= YasakliIcerik.Bos;
            var sonuc = Enum.GetValues<Kademe>().ToDictionary(k => k, _ => 0);
            foreach (var a in adaylar)
            {
                if (!yasakli.OyuncuYasakli(a.OyuncuId) && !sonKullanim.ContainsKey(a.OyuncuId)) sonuc[a.Kademe]++;
            }
            return sonuc;
        }

        // Kabul edilenlerden her oyuncunun en son kullanıldığı hedef tarih
        public static Dictionary<string, DateTime> SonKullanimlar(IEnumerable<(DateTime Tarih, IEnumerable<string> KabulEdilen)> gecmis)
        {
            var sonuc = new Dictionary<string, DateTime>();
            foreach (var (tarih, kabul) in gecmis)
            {
                foreach (var id in kabul)
                {
                    if (!sonuc.TryGetValue(id, out var t) || tarih.Date > t) sonuc[id] = tarih.Date;
                }
            }
            return sonuc;
        }

        // ---------------- Soru verisi ----------------

        // Yoldaki bir durak (kariyer_yollari + kariyer_kulupleri). KulupId: A takım kulupler'de varsa onun id'si.
        public record Durak(string? KulupId, int KulupTmId, string Isim, string? LogoUrl, int? Baslangic, int? Bitis, bool Kiralik);

        // Uygulamaya giden soru verisi: her soru sadece duraklardır. Oyuncunun id'si, ismi, uyruğu, doğum yılı ve maç sayısı
        // yazılmaz (cevap ve ipuçları uygulamaya kapalı kariyer_yolu_cevaplari'ndadır, 067).
        public static List<object> SoruVerisi(IEnumerable<IReadOnlyList<Durak>> yollar) => yollar.Select(y => (object)new
        {
            duraklar = y.Select(d => new
            {
                kulup_id = d.KulupId,
                kulup_tm_id = d.KulupTmId,
                isim = d.Isim,
                logo_url = d.LogoUrl,
                baslangic = d.Baslangic,
                bitis = d.Bitis,
                kiralik = d.Kiralik
            }).ToList()
        }).ToList();

        // 2. ipucu: her kelimenin ilk harfi, ismin içinde yazıldığı gibi (büyük/küçük harf çevrilmez; Türkçe İ/ı bozulmasın)
        // ve noktayla. Tire ile yazılmış ad tek kelimedir. "Álvaro Morata" -> "Á. M.", "Virgil van Dijk" -> "V. v. D.".
        // İlk harf bir metin öğesidir (birleşik aksanlı harfler tek harf sayılır). Boş isimde null.
        public static string? BasHarfler(string? isim)
        {
            if (string.IsNullOrWhiteSpace(isim)) return null;
            var harfler = isim.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries)
                .Select(k => StringInfo.GetNextTextElementLength(k) is var n && n > 0 ? k[..n] : k)
                .Select(h => h + ".");
            var sonuc = string.Join(" ", harfler);
            return sonuc.Normalize(NormalizationForm.FormC);
        }

        // 1. ipucu: doğum yılı (bilinmiyorsa null)
        public static short? DogumYili(DateTime? dogumTarihi) => dogumTarihi.HasValue ? (short)dogumTarihi.Value.Year : null;
    }
}
