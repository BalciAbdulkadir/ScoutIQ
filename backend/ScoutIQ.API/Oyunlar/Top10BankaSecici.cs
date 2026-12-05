using System;
using System.Collections.Generic;
using System.Linq;
using static ScoutIQ.API.Oyunlar.Top10Banka;

namespace ScoutIQ.API.Oyunlar
{
    // Gece işinin Top 10 sorusunu bankadan seçmesi (Adım 1). Veritabanına dokunmaz.
    //
    // Seçilebilir liste:
    //   - durum onayli, gecerlilik_bitis geçmemiş;
    //   - son TekrarGunu (365) günde yayınlanmamış (bankadaki son_yayin_tarihi ya da top10_sorulari'ndaki geçmiş);
    //   - dünkü şablondan değil; konusu (kulüp, lig, ülke) son SonKonuGunu (7) günde gelmemiş;
    //   - dünkü eksenden değil (başka eksende seçilebilir liste yoksa bu kural uygulanmaz);
    //   - hoca / kulüp cevaplı ya da son10 türündeki listeler YeniTurlerAcik açılana kadar seçilmez;
    //   - hedef tarih transfer dönemindeyse (1-31 Ocak, 1 Temmuz-1 Eylül) P2 ve P3 seçilmez;
    //   - yasaklı içerikli liste (Aday.Yasakli: satırlarından biri yasaklı oyuncu ya da konusu yasaklı ülke) onaylı olsa
    //     bile seçilmez. Gece işi bunu her gece bankanın satırlarından hesaplar: yasakli_oyuncular'a eklenen isim banka
    //     yeniden doldurulmasa da bir sonraki gece etkili olur (058).
    // Seçim: önce eksen (EksenAgirliklari; seçilebilir listesi olmayan eksenin ağırlığı 0), sonra o eksende şablon (eşit
    // ağırlık), sonra liste: hafta içi (hedef tarih Pazartesi-Cuma) şablonun kolaylığı küçük olan yarısından, hafta sonu
    // bütün listelerden rastgele.
    // Esnetme (soru üretilmeyen gün olmaz): tekrar 365 → 180 → 90 gün, sonra konu kuralı kalkar, sonra dünkü şablon
    // kuralı kalkar. Yine yoksa null döner: gece işi canlı hesaba (Top10SoruSecici) düşer.
    // Bütün günler hedef tarihe (sorunun yayınlanacağı güne) göre sayılır.
    public class Top10BankaSecici
    {
        public const int SonKonuGunu = Top10SoruSecici.SonKonuGunu;

        // Katalog §5. Sıra sabittir: aynı tohumla aynı eksen seçilir.
        public static readonly IReadOnlyList<(string Eksen, int Agirlik)> EksenAgirliklari = new[]
        {
            (EksenSezon, 30), (EksenTransfer, 25), (EksenKaynak, 20), (EksenOdul, 15), (EksenDeger, 10),
        };

        // Bankadaki bir satırın seçimde gereken alanları
        public record Aday(string Id, string Sablon, string Anahtar, string Eksen, string ListeTuru, string CevapTipi,
            string Durum, double? Kolaylik, DateTime? SonYayin, DateTime? GecerlilikBitis, bool Yasakli = false);

        public record Adim(int TekrarGunu, bool KonuKurali, bool DunkuSablonKurali, string Aciklama);

        public static readonly IReadOnlyList<Adim> Adimlar = new[]
        {
            new Adim(TekrarGunu, true, true, "asıl kurallar"),
            new Adim(180, true, true, "tekrar süresi 180 gün"),
            new Adim(90, true, true, "tekrar süresi 90 gün"),
            new Adim(90, false, true, "konu kuralı kalktı"),
            new Adim(90, false, false, "dünkü şablon kuralı kalktı"),
        };

        // EsnetmeAdimi: Adimlar'daki sıra (0 esnetilmedi)
        public record Sonuc(Aday? Secilen, int EsnetmeAdimi, List<string> Uyarilar);

        private readonly Random _random;
        private readonly bool _yeniTurlerAcik;

        public Top10BankaSecici(Random? random = null, bool yeniTurlerAcik = false)
        {
            _random = random ?? new Random();
            _yeniTurlerAcik = yeniTurlerAcik;
        }

        public static bool HaftaSonu(DateTime tarih) => tarih.DayOfWeek is DayOfWeek.Saturday or DayOfWeek.Sunday;

        // Bankadaki ve geçmişteki en son yayın günü
        private static DateTime? SonYayin(Aday a, IReadOnlyDictionary<(string, string), DateTime> gecmisYayin) =>
            EnGec(a.SonYayin, gecmisYayin.TryGetValue((a.Sablon, a.Anahtar), out var g) ? g : null);

        private static bool YakindaYayinlandi(DateTime? yayin, DateTime hedef, int gun) =>
            yayin != null && (hedef - yayin.Value.Date).TotalDays < gun;

        // Transfer dönemi (1-31 Ocak, 1 Temmuz-1 Eylül, uçlar dahil): kadrolar değiştiği için kadroya bağlı "şu an"
        // listeleri (P2 lig, P3 kulüp) seçilmez.
        public static readonly IReadOnlySet<string> TransferDonemindeSecilmeyen = new HashSet<string> { "P2", "P3" };

        public static bool TransferDonemi(DateTime tarih) =>
            tarih.Month == 1 || tarih.Month == 7 || tarih.Month == 8 || (tarih.Month == 9 && tarih.Day == 1);

        // Onaylı, süresi geçmemiş ve türü açık listeler (tekrar ve çeşitlilik kurallarından önce)
        private IEnumerable<Aday> Temel(IEnumerable<Aday> banka, DateTime hedef) => banka.Where(a =>
            a.Durum == Onayli && !a.Yasakli &&
            (a.GecerlilikBitis == null || a.GecerlilikBitis.Value.Date >= hedef) &&
            (_yeniTurlerAcik || (a.CevapTipi == CevapOyuncu && a.ListeTuru == Sirala)) &&
            !(TransferDonemindeSecilmeyen.Contains(a.Sablon) && TransferDonemi(hedef)));

        private static Dictionary<(string, string), DateTime> GecmisYayinlari(IEnumerable<Top10SoruSecici.Gecmis> gecmis) =>
            gecmis.GroupBy(g => (g.Sablon, g.Anahtar)).ToDictionary(g => g.Key, g => g.Max(x => x.Tarih.Date));

        // Seçilebilir onaylı liste sayısı: onaylı, süresi geçmemiş, türü açık ve son TekrarGunu günde yayınlanmamış.
        // 20.00 çalışmasının uyarısı ve banka raporu bunu kullanır.
        public int SecilebilirSayisi(DateTime hedefTarih, IEnumerable<Aday> banka, IEnumerable<Top10SoruSecici.Gecmis> gecmis)
        {
            var hedef = hedefTarih.Date;
            var yayinlar = GecmisYayinlari(gecmis);
            return Temel(banka, hedef).Count(a => !YakindaYayinlandi(SonYayin(a, yayinlar), hedef, TekrarGunu));
        }

        public Sonuc Sec(DateTime hedefTarih, IEnumerable<Aday> banka, IEnumerable<Top10SoruSecici.Gecmis> gecmisListesi)
        {
            var hedef = hedefTarih.Date;
            var gecmis = gecmisListesi.Where(g => g.Tarih.Date < hedef).ToList();
            var yayinlar = GecmisYayinlari(gecmisListesi);
            var dunku = gecmis.OrderByDescending(g => g.Tarih).FirstOrDefault();
            var dunkuEksen = dunku == null ? null : Eksen(dunku.Eksen);
            var sonKonular = gecmis.Where(g => (hedef - g.Tarih.Date).TotalDays < SonKonuGunu)
                .SelectMany(g => Top10SoruSecici.Konular(g.Sablon, g.Anahtar)).ToHashSet();

            var temel = Temel(banka, hedef).ToList();
            var uyarilar = new List<string>();
            for (int i = 0; i < Adimlar.Count; i++)
            {
                var adim = Adimlar[i];
                var uygun = temel.Where(a =>
                    !YakindaYayinlandi(SonYayin(a, yayinlar), hedef, adim.TekrarGunu) &&
                    !(adim.KonuKurali && Top10SoruSecici.Konular(a.Sablon, a.Anahtar).Any(sonKonular.Contains)) &&
                    !(adim.DunkuSablonKurali && dunku != null && a.Sablon == dunku.Sablon)).ToList();
                if (uygun.Count == 0) continue;
                if (i > 0)
                    uyarilar.Add($"Top 10 bankası: asıl kurallarla seçilebilir liste yoktu, esnetildi (adım {i}: {adim.Aciklama}).");

                var baskaEksen = uygun.Where(a => Eksen(a.Eksen) != dunkuEksen).ToList();
                if (baskaEksen.Count > 0)
                    uygun = baskaEksen;
                else if (dunkuEksen != null)
                    uyarilar.Add($"Top 10 bankası: dünkü eksen ({dunkuEksen}) dışında seçilebilir liste yok, eksen kuralı uygulanmadı.");

                return new Sonuc(ListeSec(uygun, hedef), i, uyarilar);
            }

            uyarilar.Add($"Top 10 bankasında seçilebilir onaylı liste yok ({temel.Count} onaylı liste, hepsi esnetilmiş kurallara da takıldı).");
            return new Sonuc(null, Adimlar.Count - 1, uyarilar);
        }

        // Eksen (ağırlıklı) → şablon (eşit) → liste (hafta içi kolay yarı, hafta sonu hepsi)
        private Aday ListeSec(List<Aday> uygun, DateTime hedef)
        {
            var eksenler = EksenAgirliklari.Where(e => e.Agirlik > 0 && uygun.Any(a => Eksen(a.Eksen) == e.Eksen)).ToList();
            string eksen;
            if (eksenler.Count == 0)
            {
                // Ağırlık listesinde olmayan eksen: hepsi eşit
                var bilinmeyen = uygun.Select(a => Eksen(a.Eksen)).Distinct().OrderBy(e => e, StringComparer.Ordinal).ToList();
                eksen = bilinmeyen[_random.Next(bilinmeyen.Count)];
            }
            else
            {
                int zar = _random.Next(eksenler.Sum(e => e.Agirlik));
                eksen = eksenler[^1].Eksen;
                foreach (var e in eksenler)
                {
                    if (zar < e.Agirlik) { eksen = e.Eksen; break; }
                    zar -= e.Agirlik;
                }
            }

            var sablonlar = uygun.Where(a => Eksen(a.Eksen) == eksen).Select(a => a.Sablon).Distinct()
                .OrderBy(s => s, StringComparer.Ordinal).ToList();
            var sablon = sablonlar[_random.Next(sablonlar.Count)];

            var listeler = uygun.Where(a => a.Sablon == sablon)
                .OrderBy(a => a.Kolaylik ?? double.MaxValue).ThenBy(a => a.Anahtar, StringComparer.Ordinal).ToList();
            int havuz = HaftaSonu(hedef) ? listeler.Count : Math.Max(1, (listeler.Count + 1) / 2);
            return listeler[_random.Next(havuz)];
        }
    }
}
