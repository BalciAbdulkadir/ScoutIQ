using System.Reflection;
using System.Runtime.CompilerServices;
using System.Text.Encodings.Web;
using System.Text.Json;
using System.Text.RegularExpressions;
using ScoutIQ.API.Models;
using ScoutIQ.API.Oyunlar;
using static ScoutIQ.API.Oyunlar.Top10Banka;

namespace ScoutIQ.API.Tests;

// Sunucunun yazdığı dil anahtarları uygulamanın dil dosyasıyla uyuşuyor mu (Metinler). Bütün üreticilerin başlıkları,
// alt başlıkları, değerleri ve ipuçları mobile/test/veri/sunucu_metinleri.json'a yazılır: her metnin Türkçe cümlesi ve
// anahtarlı hâli. Uygulamanın testi (sunucu_metni_test.dart) anahtarlı hâlden aynı Türkçe cümlenin kurulduğunu kontrol eder.
//
// Bir başlık ya da not değişince dosya yenilenir: SUNUCU_METINLERI_YAZ=1 dotnet test --filter SunucuMetinleri
public class SunucuMetinleriTests
{
    private static readonly DateTime Bugun = new(2026, 12, 3);
    private static readonly string[] LigKodlari = { "TR1", "GB1", "ES1", "IT1", "L1", "FR1" };
    private static readonly string[] IkinciLigKodlari = { "TR2", "GB2", "ES2", "IT2", "L2", "FR2" };

    private static string Mobil(string yol, [CallerFilePath] string bu = "") =>
        Path.GetFullPath(Path.Combine(Path.GetDirectoryName(bu)!, "..", "..", "mobile", yol));

    private static readonly JsonSerializerOptions Duz = new() { Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping };

    // ---------------- Bütün şablonların listesini üreten veri ----------------

    private static Top10SoruSecici.Veri Veri()
    {
        var uyruklar = Top10Ureticiler.Ulkeler.ToList();
        var oyuncular = new Dictionary<string, Top10SoruSecici.OyuncuBilgisi>();
        // Her ülkeden 12 oyuncu; ilk 12'si (o000-o011) bütün listelerde kullanılır
        for (int i = 0; i < 12 * uyruklar.Count; i++) oyuncular[$"o{i:000}"] = new($"Oyuncu {i}", uyruklar[i % uyruklar.Count]);
        var idler = oyuncular.Keys.OrderBy(k => k, StringComparer.Ordinal).ToList();

        var kulupler = Top10SoruSecici.KulupIyelik.Keys
            .Select((tm, i) => new Kulup { Id = $"k{tm}", TransfermarktId = tm, Isim = tm, Lig = LigKodlari[i % LigKodlari.Length] }).ToList();

        var transferler = new List<Top10SoruSecici.Transfer>();
        for (int y = 2000; y <= 2025; y++)
            for (int i = 0; i < 3; i++)
                transferler.Add(new(idler[i], "999", "141", new DateTime(y, 8, 1), $"{y % 100:00}/{(y + 1) % 100:00}",
                    i switch { 0 => 222_000_000, 1 => 7_500_000, _ => 80_000_000 } + y * 100_000L));
        transferler.Add(new(idler[3], "999", "141", new DateTime(2016, 8, 1), "16/17", 250_000));

        var ballonDor = new List<Top10SoruSecici.BallonDorSatiri>();
        for (int i = 0; i < 11; i++)
        {
            ballonDor.Add(new(2009, i + 1, idler[i], 1055 - i, null));
            ballonDor.Add(new(2012, i + 1, idler[i], null, 41.6m - i));
            ballonDor.Add(new(2025, i + 1, idler[i], null, null));
        }

        // Her kulübün her sezonunda 12 oyuncu kendi liginde, Şampiyonlar Ligi'nde ve (2010'da) ikinci ligde
        var sezonlar = new List<Top10SoruSecici.SezonSatiri>();
        for (int k = 0; k < kulupler.Count; k++)
            for (int s = 2000; s <= 2025; s++)
                for (int i = 0; i < 12; i++)
                {
                    var lig = s == 2010 ? IkinciLigKodlari[k % 6] : LigKodlari[k % 6];
                    var tm = kulupler[k].TransfermarktId;
                    sezonlar.Add(new(idler[i], s, tm, lig, 10 + i, 14 - i, 13 - i, 3000 - i));
                    sezonlar.Add(new(idler[i], s, tm, "CL", 6, 12 - i, 1, 900));
                }
        // S9: her ligde her ülkeden 10 oyuncu
        foreach (var lig in LigKodlari)
            for (int i = 0; i < 12 * uyruklar.Count; i++) sezonlar.Add(new(idler[i], 2020, "diger", lig, 30 + i, 1, 1, 900));

        var degerler = idler.Select((id, i) => new Top10SoruSecici.GuncelDeger(id, "141", 200_000_000 - i * 500_000L, Bugun.AddDays(-1),
            new DateTime(2000, 1, 1).AddDays(i))).ToList();

        var hocalar = Enumerable.Range(0, 12).ToDictionary(i => $"h{i}", i => $"Hoca {i}");
        var kaynaklar = new List<Top10SoruSecici.KaynakListesi>();
        void Kaynak(string kod, string anahtar, string ad, List<Top10SoruSecici.KaynakSatiri> satirlar) =>
            kaynaklar.Add(new(kod, anahtar, ad, "https://ornek", Bugun, "tamam", satirlar));
        List<Top10SoruSecici.KaynakSatiri> Golcu() =>
            Enumerable.Range(0, 11).Select(i => new Top10SoruSecici.KaynakSatiri(i + 1, idler[i], "", 700 - i, 100 + i, null)).ToList();
        List<Top10SoruSecici.KaynakSatiri> Son(Func<int, string> kimlik, Func<int, string> ipucu) =>
            Enumerable.Range(0, 10).Select(i => new Top10SoruSecici.KaynakSatiri(i + 1, kimlik(i), "Kaynak", null, null, ipucu(i))).ToList();

        Kaynak("K1", "2020", "2020/21", Golcu());
        Kaynak("K2", "2008", "2008/09", Golcu());
        Kaynak("K2", "2009", "2009/10", Golcu());
        foreach (var y in new[] { 2002, 2022 }) Kaynak("K3", $"DK{y}", $"{y} Dünya Kupası", Golcu());
        foreach (var y in new[] { 2004, 2024 }) Kaynak("K3", $"EURO{y}", $"EURO {y}", Golcu());
        foreach (var tm in Top10SoruSecici.KulupIyelik.Keys)
        {
            Kaynak("K4", tm, "Kaynaktaki ad", Golcu());
            Kaynak("K7", tm, "Kaynaktaki ad", Son(i => $"h{i}", i => i == 0 ? "2022–" : $"{2012 + i}–{2013 + i}"));
            Kaynak(HocaDonemiUretici.Kod, tm, "Kaynaktaki ad", new()
            {
                new(1, "h0", "Hoca", null, null, "2016–2018", new DateTime(2016, 5, 27), new DateTime(2018, 12, 18)),
            });
        }
        foreach (var tm in new[] { "114", "449" }) Kaynak("K11", tm, "Kaynaktaki ad", Golcu());
        foreach (var ad in Top10KaynakMetinleri.MilliTakimUyrugu.Keys)
        {
            Kaynak("K5", ad, ad, Golcu());
            Kaynak("K6", ad, ad, Golcu());
            Kaynak("K8", ad, ad, Son(i => $"h{i}", i => $"{2012 + i}"));
        }
        var kupalar = new Dictionary<string, string>
        {
            ["TRP"] = "Türkiye Kupası", ["FAC"] = "FA Cup", ["CDR"] = "Copa del Rey", ["CIT"] = "Coppa Italia", ["DFB"] = "DFB-Pokal",
            ["FRC"] = "Coupe de France",
        };
        foreach (var (kod, ad) in kupalar)
        {
            Kaynak("K9", kod, ad, Son(i => $"k{kulupler[i].TransfermarktId}", i => $"{2025 - i}/{(26 - i):00}"));
            Kaynak("K10", kod, ad, Son(i => $"k{kulupler[i].TransfermarktId}",
                i => $"{2025 - i / 2}/{26 - i / 2:00} · {(i % 2 == 0 ? "şampiyon" : "finalist")}"));
        }
        Kaynak("B2", "2024", "2024", Golcu());
        Kaynak("B3", "2024", "2024", Golcu());

        var formalar = new List<Top10SoruSecici.FormaSatiri>();
        foreach (var numara in new[] { 10, 7 })
        {
            foreach (var tm in Top10FormaMetinleri.KulupBulunma.Keys)
                for (int s = 2000; s <= 2025; s++) formalar.Add(new(idler[s % 12], "", s, tm, null, null, numara));
            foreach (var takim in Top10FormaMetinleri.MilliTakimlar)
                for (int i = 0; i < 11; i++) formalar.Add(new(idler[i], "", 2002 + 2 * i, null, takim, i % 2 == 0 ? "DK" : "EURO", numara));
        }

        var siralar = idler.Select((id, i) => (id, i)).ToDictionary(x => x.id, x => x.i + 1);
        return new(kulupler, transferler, oyuncular, ballonDor, siralar, sezonlar, degerler, kaynaklar, hocalar, formalar);
    }

    private static readonly Lazy<List<ListeAdayi>> Listeler = new(() => Top10Ureticiler.HepsiniUret(Veri(), Bugun).ToList());

    // Türkçe cümle -> anahtarlı hâl. Aynı cümle iki farklı anahtarla yazılmaz.
    private sealed class Sozluk
    {
        public SortedDictionary<string, string> Girdiler { get; } = new(StringComparer.Ordinal);

        public void Ekle(string? turkce, object? metin)
        {
            Assert.Equal(turkce == null, metin == null);
            if (turkce == null) return;
            var json = JsonSerializer.Serialize(metin, Duz);
            if (Girdiler.TryGetValue(turkce, out var onceki)) Assert.Equal(onceki, json);
            Girdiler[turkce] = json;
        }

        public string Json() => "{\n" + string.Join(",\n", Girdiler.Select(g => $"    {JsonSerializer.Serialize(g.Key, Duz)}: {g.Value}")) + "\n  }";
    }

    private static Dictionary<string, Sozluk> Topla()
    {
        var (basliklar, notlar, degerler, kutular) = (new Sozluk(), new Sozluk(), new Sozluk(), new Sozluk());
        var kademeler = Veri().Oyuncular.Keys.ToDictionary(k => k, _ => Kademe.Unlu);
        // Sezonlu başlıklarda birkaç sezon yeter (dosya büyümesin)
        bool Az(ListeAdayi l) => l.Sablon is not ("S1" or "S2" or "S3" or "T5") || l.Anahtar.EndsWith("2010") || l.Anahtar.EndsWith("2025")
            || l.Anahtar is "16/17" or "25/26";
        foreach (var l in Listeler.Value.Where(Az))
        {
            basliklar.Ekle(l.Baslik, l.BaslikAnahtarli);
            notlar.Ekle(l.AltBaslik, l.AltBaslikAnahtarli);
            foreach (var k in l.Kayitlar.Take(4))
            {
                // Sahte veride kulüplerin toplamı 1000'i geçer; gerçekte geçmez (uygulama binlik ayracı yazar)
                if (Regex.IsMatch(k.DegerMetni ?? "", @"^\d{4,} (gol|maç|asist)$")) continue;
                degerler.Ekle(k.DegerMetni, k.DegerAnahtarli);
                notlar.Ekle(k.SatirIpucu, k.IpucuAnahtarli);
            }
        }

        var ulkeAdi = new Dictionary<string, string> { ["ABD"] = "United States", ["Meksika"] = "Mexico", ["İsviçre"] = "Switzerland",
            ["Japonya"] = "Japan", ["Senegal"] = "Senegal", ["Norveç"] = "Norway" };
        foreach (var (ad, tm) in Top10KaynakMetinleri.MilliTakimUyrugu) ulkeAdi[ad] = tm;
        foreach (var isim in IzgaraSoruSecici.OrtaMilliTakimlar.Values)
            kutular.Ekle(isim, IzgaraSoruSecici.IsimMetni(new(IzgaraSoruSecici.BaslikTipi.Milli, null, "1", isim, Ulke: ulkeAdi[isim])));
        foreach (var (kod, isim) in BingoSoruSecici.Ligler)
        {
            kutular.Ekle(isim, IzgaraSoruSecici.IsimMetni(new(IzgaraSoruSecici.BaslikTipi.Lig, null, kod, isim)));
            kutular.Ekle(isim, BingoSoruSecici.IsimMetni(new(BingoSoruSecici.KategoriTipi.Lig, kod, isim)));
        }
        foreach (var kita in new[] { "Afrika", "Güney Amerika", "Kuzey ve Orta Amerika", "Asya ve Okyanusya" })
        {
            kutular.Ekle(kita, IzgaraSoruSecici.IsimMetni(new(IzgaraSoruSecici.BaslikTipi.Kita, null, kita, kita)));
            kutular.Ekle(kita, BingoSoruSecici.IsimMetni(new(BingoSoruSecici.KategoriTipi.Kita, kita, kita)));
        }
        // basari_kategorileri (020)
        foreach (var (anahtar, isim) in new[]
                 {
                     ("sampiyonlar_ligi", "Şampiyonlar Ligi"), ("avrupa_ligi", "UEFA Avrupa Ligi"), ("dunya_kupasi", "Dünya Kupası"),
                     ("avrupa_sampiyonasi", "Avrupa Şampiyonası"), ("copa_america", "Copa América"), ("ballon_dor", "Ballon d'Or"),
                     ("super_lig_sampiyonu", "Süper Lig şampiyonu"), ("premier_lig_sampiyonu", "Premier Lig şampiyonu"),
                     ("la_liga_sampiyonu", "La Liga şampiyonu"), ("serie_a_sampiyonu", "Serie A şampiyonu"),
                     ("bundesliga_sampiyonu", "Bundesliga şampiyonu"), ("ligue_1_sampiyonu", "Ligue 1 şampiyonu"),
                 })
        {
            kutular.Ekle(isim, IzgaraSoruSecici.IsimMetni(new(IzgaraSoruSecici.BaslikTipi.Basari, null, anahtar, isim)));
            kutular.Ekle(isim, BingoSoruSecici.IsimMetni(new(BingoSoruSecici.KategoriTipi.Basari, anahtar, isim)));
        }
        kutular.Ekle("Galatasaray", IzgaraSoruSecici.IsimMetni(new(IzgaraSoruSecici.BaslikTipi.Kulup, "k", "141", "Galatasaray")));
        kutular.Ekle(IzgaraSoruSecici.TransferIsmi, IzgaraSoruSecici.IsimMetni(
            new(IzgaraSoruSecici.BaslikTipi.Transfer, null, IzgaraSoruSecici.TransferAnahtari, IzgaraSoruSecici.TransferIsmi)));
        kutular.Ekle(BingoSoruSecici.TransferIsmi, BingoSoruSecici.IsimMetni(
            new(BingoSoruSecici.KategoriTipi.Transfer, BingoSoruSecici.TransferAnahtari, BingoSoruSecici.TransferIsmi)));

        return new() { ["basliklar"] = basliklar, ["notlar"] = notlar, ["degerler"] = degerler, ["kutular"] = kutular };
    }

    [Fact]
    public void ButunSablonlar_AnahtarliMetinYazar()
    {
        // Elle eklenen listelerin (ELLE) üreticisi ve anahtarı yoktur: uygulama Türkçe başlığı gösterir
        Assert.Equal(Sablonlar.Keys.Where(k => k != "ELLE").OrderBy(k => k), Listeler.Value.Select(l => l.Sablon).Distinct().OrderBy(k => k));
        foreach (var l in Listeler.Value)
        {
            Assert.NotNull(l.BaslikAnahtarli);
            Assert.Equal(l.AltBaslik == null, l.AltBaslikAnahtarli == null);
            Assert.All(l.Kayitlar, k => Assert.Equal(k.DegerMetni == null, k.DegerAnahtarli == null));
            Assert.All(l.Kayitlar, k => Assert.Equal(k.SatirIpucu == null, k.IpucuAnahtarli == null));
        }
    }

    [Fact]
    public void MetinlerDosyasi_Guncel()
    {
        var json = "{\n" + string.Join(",\n", Topla().Select(b => $"  \"{b.Key}\": {b.Value.Json()}")) + "\n}\n";
        var yol = Mobil("test/veri/sunucu_metinleri.json");
        if (Environment.GetEnvironmentVariable("SUNUCU_METINLERI_YAZ") == "1")
        {
            Directory.CreateDirectory(Path.GetDirectoryName(yol)!);
            File.WriteAllText(yol, json);
        }
        Assert.True(File.Exists(yol) && File.ReadAllText(yol).Replace("\r\n", "\n") == json,
            "mobile/test/veri/sunucu_metinleri.json eski: SUNUCU_METINLERI_YAZ=1 dotnet test --filter SunucuMetinleri");
    }

    [Fact]
    public void BilinenHerUlkeninAdi_DilDosyasinda()
    {
        var dil = File.ReadAllText(Mobil("lib/dil/tr.dart"));
        var kodlar = (IReadOnlyDictionary<string, string>)typeof(Logolar)
            .GetField("UlkeKodlari", BindingFlags.NonPublic | BindingFlags.Static)!.GetValue(null)!;
        // İsrail hiçbir oyunda başlık ya da kategori olmaz (CLAUDE.md madde 7)
        Assert.All(kodlar.Keys.Where(u => u != "Israel"), u => Assert.Contains($"'country.{Logolar.UlkeAnahtari(u)}'", dil));
        Assert.All(Top10SoruSecici.UlkeSifatlari.Keys.Where(Top10Ureticiler.Ulkeler.Contains),
            u => Assert.Contains($"'nationality.{Logolar.UlkeAnahtari(u)}'", dil));
    }

    [Fact]
    public void SunucununYazdigiHerAnahtar_DilDosyasinda()
    {
        var dil = Regex.Matches(File.ReadAllText(Mobil("lib/dil/tr.dart")), @"^  '([a-z0-9_.]+)':", RegexOptions.Multiline)
            .Select(m => m.Groups[1].Value).ToHashSet();
        var yazilan = Topla().Values.SelectMany(s => s.Girdiler.Values)
            .SelectMany(j => Regex.Matches(j, "\"anahtar\":\"([^\"]+)\"(,\"isim\")?"))
            .Where(m => !m.Groups[2].Success)  // isimli anahtar (kulüp, kupa) dil dosyasında olmayabilir: isim yazılır
            .Select(m => m.Groups[1].Value).Distinct().ToList();
        Assert.True(yazilan.Count > 100);
        Assert.Empty(yazilan.Except(dil));
    }

    // ---------------- Banka ----------------

    [Fact]
    public void MetinOzeti_JsonbAlanSirasiVeSayiBicimiOnemsiz()
    {
        var metin = Metinler.Milyon(77_400_000).Anahtarli;
        var okunan = JsonSerializer.Deserialize<object>("""{"degerler": {"amount": 77.40}, "anahtar": "format.million_euro"}""");
        Assert.Equal(Metinler.Ozet(metin), Metinler.Ozet(okunan));
        Assert.NotEqual(Metinler.Ozet(metin), Metinler.Ozet(Metinler.Milyon(77_500_000).Anahtarli));
        Assert.NotEqual(Metinler.Ozet(metin), Metinler.Ozet((object?)null));
    }

    // Veritabanından okunan banka satırı: metinler JsonElement olur, özet aynı kalır
    [Fact]
    public void MetinOzeti_BankadanOkunanSatirlaAyni_DegismediKalir()
    {
        var kademeler = Listeler.Value.SelectMany(l => l.Kayitlar).Where(k => k.CevapId != null).Select(k => k.CevapId!).Distinct()
            .ToDictionary(k => k, _ => Kademe.Unlu);
        foreach (var sablon in new[] { "T1", "S4", "K10", "H1", "B1" })
        {
            var liste = Kontrol(Listeler.Value.First(l => l.Sablon == sablon), kademeler, new Dictionary<string, int>());
            T Oku<T>(T x) => JsonSerializer.Deserialize<T>(JsonSerializer.Serialize(x))!;
            var okunan = MetinOzeti(Oku(liste.BaslikAnahtarli), Oku<object?>(liste.AltBaslikAnahtarli), Oku(liste.Satirlar));
            Assert.Equal(MetinOzeti(liste.BaslikAnahtarli, liste.AltBaslikAnahtarli, liste.Satirlar), okunan);

            Mevcut M(string ozet) => new("b1", liste.Sablon, liste.Anahtar, liste.IcerikOzeti, liste.Baslik, liste.AltBaslik, null,
                SiraOzeti(liste.Satirlar), ozet);
            Assert.Equal(Islem.Degismedi, Birlestir(new[] { liste }, new[] { M(okunan) }, Bugun).Single().Islem);
            // 069'den önce yazılmış satır (anahtarsız): metinler yazılır, durum ve elle karar korunur
            var eski = MetinOzeti(null, null, liste.Satirlar.Select(s => s with { DegerAnahtarli = null, IpucuAnahtarli = null }));
            Assert.Equal(Islem.BaslikGuncelle, Birlestir(new[] { liste }, new[] { M(eski) }, Bugun).Single().Islem);
        }
    }

    [Fact]
    public void SoruVerisi_AnahtarliMetinleriTasir_GizliDegeriTasimaz()
    {
        Top10BankaKaydi Kayit(string sablon)
        {
            var liste = Top10Banka.Kontrol(Listeler.Value.First(l => l.Sablon == sablon), new Dictionary<string, Kademe>(), new Dictionary<string, int>());
            return Top10BankaYazim.Kayit(liste, "b1", Bugun, null);
        }
        JsonElement Json(object veri) => JsonSerializer.SerializeToElement(veri);

        var s4 = Json(Top10BankaYazim.SoruVerisi(Kayit("S4")));
        Assert.Equal("top10.title.club_top_scorer_by_season", s4.GetProperty("baslik_metni").GetProperty("anahtar").GetString());
        Assert.Equal(JsonValueKind.Array, s4.GetProperty("alt_baslik_metni").ValueKind);
        var satir = s4.GetProperty("satirlar")[0];
        Assert.Equal("top10.value.goals", satir.GetProperty("deger_metni").GetProperty("anahtar").GetString());
        Assert.Equal("2025/26", satir.GetProperty("ipucu_metni")[0].GetString());

        // Ballon d'Or'da değer gizlidir: soru verisinde yok, cevap tablosunda var
        var b1 = Kayit("B1");
        var satirB1 = Json(Top10BankaYazim.SoruVerisi(b1)).GetProperty("satirlar")[0];
        Assert.False(satirB1.TryGetProperty("deger", out _));
        Assert.False(satirB1.TryGetProperty("deger_metni", out _));
        Assert.NotNull(Top10BankaYazim.Cevaplar("oyun", b1)[0].DegerMetni);

        // 069'den önce üretilmiş banka satırı: anahtar alanı yazılmaz, uygulama Türkçe cümleyi gösterir
        b1.BaslikMetni = b1.AltBaslikMetni = null;
        Assert.False(Json(Top10BankaYazim.SoruVerisi(b1)).TryGetProperty("baslik_metni", out _));
    }
}
