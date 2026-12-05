using System;
using System.Collections.Generic;
using System.Linq;

namespace ScoutIQ.API.Oyunlar
{
    // Satırı bir oyuncuya ait olan veri (oyuncular, kariyer, milli takım kariyeri, transfer, Ballon d'Or, sezon
    // istatistiği, başarı, güncel değer). Yasaklı oyuncunun satırları YasakliIcerik.Suz ile atılır.
    public interface IOyuncuKaydi
    {
        string? OyuncuKimligi { get; }
    }

    // Yasaklı içerik (058_yasakli_icerik.sql, CLAUDE.md madde 7, 5 Aralık 2026 kararı):
    //   - OyuncuIdleri: yasakli_oyuncular. Bu oyuncular hiçbir oyunda başlık, cevap, satır, deste ya da öneri olmaz.
    //     Kesişim, Izgara, Bingo ve Bonservis'te gece işi veriyi okurken bu oyuncuların satırlarını atar (Suz): seçiciler
    //     onları hiç görmez. Top 10'da veri süzülmez (liste tahrif edilmesin): böyle bir satırı olan liste bütünüyle
    //     reddedilir (ListeYasakli).
    //   - Ulkeler: yasakli_ulkeler (Transfermarkt İngilizcesi, "Israel"). Sadece başlıkları etkiler: bu ülkenin milli
    //     takımı başlık, kategori ya da Top 10 konusu olmaz. O ülkenin uyruğundaki oyuncular normal cevaptır.
    // Gece işi bunu çalışmanın başında bir kez okur; okunamazsa iş hata verir (filtresiz üretim yapılmaz).
    public class YasakliIcerik
    {
        // top10_bankasi.durum_nedeni
        public const string Neden = "yasakli_icerik";

        public HashSet<string> OyuncuIdleri { get; }
        public HashSet<string> Ulkeler { get; }

        // Yasaklı oyuncuların sadeleştirilmiş isimleri (Top10Csv.IsimSadelestir): kaynaklı listelerde cevabı
        // eşleşmemiş satırlar isimle karşılaştırılır.
        public HashSet<string> SadeIsimler { get; }

        public YasakliIcerik(IEnumerable<string> oyuncuIdleri, IEnumerable<string> ulkeler, IEnumerable<string>? oyuncuIsimleri = null)
        {
            OyuncuIdleri = oyuncuIdleri.ToHashSet(StringComparer.OrdinalIgnoreCase);
            Ulkeler = ulkeler.Where(u => !string.IsNullOrWhiteSpace(u)).Select(u => u.Trim()).ToHashSet(StringComparer.OrdinalIgnoreCase);
            SadeIsimler = (oyuncuIsimleri ?? Enumerable.Empty<string>()).Select(Top10Csv.IsimSadelestir)
                .Where(s => s.Length > 0).ToHashSet();
        }

        // Hiçbir şeyin yasaklı olmadığı içerik (testler)
        public static YasakliIcerik Bos { get; } = new(Array.Empty<string>(), Array.Empty<string>());

        public bool OyuncuYasakli(string? oyuncuId) => oyuncuId != null && OyuncuIdleri.Contains(oyuncuId);

        public bool IsimYasakli(string? isim)
        {
            var sade = Top10Csv.IsimSadelestir(isim);
            return sade.Length > 0 && SadeIsimler.Contains(sade);
        }

        // İsim yasaklı bir ülkeyle başlıyorsa (ör. "Israel", "Israel U21") true
        public bool UlkeYasakli(string? ulkeIsmi) =>
            !string.IsNullOrWhiteSpace(ulkeIsmi) &&
            Ulkeler.Any(u => ulkeIsmi.Trim().StartsWith(u, StringComparison.OrdinalIgnoreCase));

        // Yasaklı oyuncuların satırlarını atar. IOyuncuKaydi olmayan satırlara dokunmaz.
        public List<T> Suz<T>(IEnumerable<T> kayitlar) =>
            kayitlar.Where(k => k is not IOyuncuKaydi o || !OyuncuYasakli(o.OyuncuKimligi)).ToList();

        // Oyuncu kimliği kümesinden yasaklıları atar
        public HashSet<string> Suz(IEnumerable<string> oyuncuIdleri) => oyuncuIdleri.Where(id => !OyuncuYasakli(id)).ToHashSet();

        // ---------------- Top 10 ----------------

        // Konusu (Top10SoruSecici.Konular) yasaklı ülke olan liste: ör. T4 "En pahalı 10 İsrailli oyuncu"
        public bool KonuYasakli(string sablon, string anahtar) =>
            Top10SoruSecici.Konular(sablon, anahtar).Any(k => k.StartsWith("ulke:", StringComparison.Ordinal) && UlkeYasakli(k[5..]));

        // Oyuncu cevaplı listede satır yasaklı oyuncu mu: cevabı eşleşmişse kimlikle, eşleşmemişse (kaynaklı listelerde
        // cevap_id boş) sadeleştirilmiş isimle
        public bool SatirYasakli(string cevapTipi, string? cevapId, string? isim) =>
            cevapTipi == Top10Banka.CevapOyuncu && (cevapId != null ? OyuncuYasakli(cevapId) : IsimYasakli(isim));

        public bool ListeYasakli(string sablon, string anahtar, string cevapTipi, IEnumerable<Top10Banka.Satir> satirlar) =>
            KonuYasakli(sablon, anahtar) || satirlar.Any(s => SatirYasakli(cevapTipi, s.CevapId, s.Isim));
    }
}
