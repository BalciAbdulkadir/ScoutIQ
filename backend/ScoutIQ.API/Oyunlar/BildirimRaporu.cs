using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace ScoutIQ.API.Oyunlar
{
    // Eksik oyuncu / hatalı liste / hatalı yol (Kariyer, 067) bildirimlerinin raporu ve kararları (056_cevap_bildirimleri.sql):
    //   --bildirim-raporu : durumu yeni olan bildirimleri oyun ve yere göre gruplar, terminale yazar ve bildirimler.csv
    //                       çıkarır. Aynı (oyun, yer, oyuncu) için kaç kişinin bildirdiği yazılır, çok bildirilen üstte.
    //   --bildirim-karar  : CSV'deki karar sütununu (kabul / red) ve not sütununu (karar notu) okur.
    // Ön kontrol metni sunucuda hesaplanır (cevap_bildirimi_on_kontrol); burada sadece sıralanır ve yazılır.
    // CSV biçimi Top 10 bankasınınkiyle aynıdır: ';' ayraçlı, UTF-8 BOM'lu (Top10Csv).
    public static class BildirimRaporu
    {
        public const string Kabul = "kabul";
        public const string Red = "red";

        // cevap_bildirimleri_raporu() fonksiyonunun bir satırı
        public record Bildirim(
            [property: JsonPropertyName("id")] string Id,
            [property: JsonPropertyName("olusturma_zamani")] DateTime OlusturmaZamani,
            [property: JsonPropertyName("oyun_id")] string OyunId,
            [property: JsonPropertyName("oyun_tipi")] string OyunTipi,
            [property: JsonPropertyName("tarih")] DateTime Tarih,
            [property: JsonPropertyName("yer")] int? Yer,
            [property: JsonPropertyName("yer_adi")] string? YerAdi,
            [property: JsonPropertyName("oyuncu_id")] string? OyuncuId,
            [property: JsonPropertyName("oyuncu_isim")] string? OyuncuIsim,
            [property: JsonPropertyName("serbest_metin")] string? SerbestMetin,
            [property: JsonPropertyName("kullanici_notu")] string? KullaniciNotu,
            [property: JsonPropertyName("cevap_anahtari")] string CevapAnahtari,
            [property: JsonPropertyName("on_kontrol")] string? OnKontrol);

        // Aynı oyun, yer ve oyuncu için gelen bildirimler
        public record Grup(string OyunId, string OyunTipi, DateTime Tarih, int? Yer, string? YerAdi, string Cevap,
            List<Bildirim> Bildirimler)
        {
            public int Sayi => Bildirimler.Count;
            public string? OnKontrol => Bildirimler[0].OnKontrol;
        }

        public record Karar(string Id, string Durum, string? Not);

        public static List<Bildirim> JsonOku(string? json) =>
            string.IsNullOrWhiteSpace(json)
                ? new List<Bildirim>()
                : JsonSerializer.Deserialize<List<Bildirim>>(json) ?? new List<Bildirim>();

        // Oyun tipinin ekrandaki adı: izgara_kolay -> "Izgara Kolay", bingo -> "Bingo", top10 -> "Top 10",
        // kariyer_zor -> "Kariyer Zor"
        public static string OyunAdi(string oyunTipi)
        {
            var parcalar = oyunTipi.Split('_');
            string Ad(string p) => p switch
            {
                "izgara" => "Izgara",
                "bingo" => "Bingo",
                "top10" => "Top 10",
                "kariyer" => "Kariyer",
                "kolay" => "Kolay",
                "orta" => "Orta",
                "zor" => "Zor",
                _ => p,
            };
            return string.Join(" ", parcalar.Select(Ad));
        }

        // Bildirilen cevap: aramadan seçilen oyuncunun ismi ya da yazılan isim. Kariyer'de (hatalı yol, 067) oyuncu
        // "bu yol şu oyuncunun da" önerisidir, yazılan metin kısa açıklamadır (ön kontrolde de yazar).
        public static string CevapAdi(Bildirim b)
        {
            bool kariyer = Kariyer(b.OyunTipi);
            if (b.OyuncuIsim != null) return kariyer ? $"{b.OyuncuIsim} (aynı yol önerisi)" : b.OyuncuIsim;
            if (b.SerbestMetin == null) return "(oyuncu silinmiş)";
            return $"\"{b.SerbestMetin}\"" + (kariyer ? " (açıklama)" : " (yazılan)");
        }

        // Izgara'da hücre, Bingo'da kutu (0'dan), Kariyer'de soru (1'den, yer adı sorunun yolu), Top 10'da bütün liste
        public static string YerMetni(string oyunTipi, int? yer, string? yerAdi)
        {
            if (yer == null) return "bütün liste";
            var (tur, no) = Kariyer(oyunTipi) ? ("soru", yer.Value + 1)
                : oyunTipi.StartsWith("izgara", StringComparison.Ordinal) ? ("hücre", yer.Value) : ("kutu", yer.Value);
            return $"{tur} {no}" + (string.IsNullOrEmpty(yerAdi) ? "" : $" ({yerAdi})");
        }

        private static bool Kariyer(string oyunTipi) => oyunTipi.StartsWith("kariyer", StringComparison.Ordinal);

        // Gruplar: aynı (oyun, yer, oyuncu) bir grup. Çok bildirilen üstte; eşitlikte yeni oyun, oyun tipi, yer, cevap.
        // Grubun içinde bildirimler eskiden yeniye.
        public static List<Grup> Grupla(IEnumerable<Bildirim> bildirimler) =>
            bildirimler
                .GroupBy(b => (b.OyunId, b.Yer, b.CevapAnahtari))
                .Select(g =>
                {
                    var liste = g.OrderBy(b => b.OlusturmaZamani).ThenBy(b => b.Id, StringComparer.Ordinal).ToList();
                    var ilk = liste[0];
                    return new Grup(ilk.OyunId, ilk.OyunTipi, ilk.Tarih, ilk.Yer, ilk.YerAdi, CevapAdi(ilk), liste);
                })
                .OrderByDescending(g => g.Sayi)
                .ThenByDescending(g => g.Tarih)
                .ThenBy(g => g.OyunTipi, StringComparer.Ordinal)
                .ThenBy(g => g.Yer ?? -1)
                .ThenBy(g => g.Cevap, StringComparer.Ordinal)
                .ToList();

        // Terminal çıktısı: grup başına bir başlık satırı, ön kontrol ve kullanıcı notları
        public static List<string> EkranSatirlari(List<Grup> gruplar)
        {
            var satirlar = new List<string>();
            foreach (var g in gruplar)
            {
                satirlar.Add($"[{g.Sayi} kişi] {OyunAdi(g.OyunTipi)} {g.Tarih:yyyy-MM-dd} · {YerMetni(g.OyunTipi, g.Yer, g.YerAdi)} · {g.Cevap}");
                if (!string.IsNullOrEmpty(g.OnKontrol)) satirlar.Add($"      Ön kontrol: {g.OnKontrol}");
                foreach (var not in g.Bildirimler.Select(b => b.KullaniciNotu).Where(n => !string.IsNullOrWhiteSpace(n)))
                    satirlar.Add($"      Not: {not}");
            }
            return satirlar;
        }

        public static readonly string[] CsvBasliklari = { "kimlik", "ozet", "on_kontrol", "karar", "not" };

        // Bildirim başına bir satır, grupların sırasıyla. karar ve not boş: kabul / red ve karar notu elle yazılır.
        public static string CsvYaz(List<Grup> gruplar)
        {
            var sb = new StringBuilder();
            sb.Append(Top10Csv.Satir(CsvBasliklari)).Append("\r\n");
            foreach (var g in gruplar)
            foreach (var b in g.Bildirimler)
            {
                var ozet = $"{OyunAdi(g.OyunTipi)} {g.Tarih:yyyy-MM-dd} · {YerMetni(g.OyunTipi, g.Yer, g.YerAdi)} · {g.Cevap} · " +
                           $"{g.Sayi} kişi" + (string.IsNullOrWhiteSpace(b.KullaniciNotu) ? "" : $" · not: {b.KullaniciNotu}");
                sb.Append(Top10Csv.Satir(new[] { b.Id, ozet, b.OnKontrol, "", "" })).Append("\r\n");
            }
            return sb.ToString();
        }

        // karar sütunu 'kabul' ya da 'red' olan satırlar (büyük/küçük harf ve baştaki/sondaki boşluk önemsiz); not sütunu
        // karar notu olur. Boş karar atlanır; tanınmayan karar ve geçersiz kimlik hatalara yazılır.
        public static (List<Karar> Kararlar, List<string> Hatalar) KararOku(string metin)
        {
            var kararlar = new List<Karar>();
            var hatalar = new List<string>();
            var kayitlar = Top10Csv.Kayitlar(metin);
            if (kayitlar.Count > 0 && (!kayitlar[0].ContainsKey("kimlik") || !kayitlar[0].ContainsKey("karar")))
            {
                hatalar.Add("Dosyada 'kimlik' ve 'karar' sütunları yok (--bildirim-raporu'nun CSV'si mi?).");
                return (kararlar, hatalar);
            }
            for (int i = 0; i < kayitlar.Count; i++)
            {
                var k = kayitlar[i];
                var karar = k["karar"].ToLower(CultureInfo.GetCultureInfo("tr-TR"));
                if (karar.Length == 0) continue;
                var durum = karar switch { Kabul => Kabul, Red => Red, _ => null };
                if (durum == null) { hatalar.Add($"{i + 2}. satır: karar '{k["karar"]}' tanınmadı (kabul ya da red)."); continue; }
                if (!Guid.TryParse(k["kimlik"], out _)) { hatalar.Add($"{i + 2}. satır: kimlik '{k["kimlik"]}' geçersiz."); continue; }
                var not = k.TryGetValue("not", out var n) && n.Length > 0 ? n : null;
                kararlar.RemoveAll(x => x.Id == k["kimlik"]);
                kararlar.Add(new Karar(k["kimlik"], durum, not));
            }
            return (kararlar, hatalar);
        }
    }
}
