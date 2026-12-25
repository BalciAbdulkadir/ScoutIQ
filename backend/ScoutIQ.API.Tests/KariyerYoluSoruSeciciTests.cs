using System.Text.Json;
using ScoutIQ.API.Oyunlar;
using static ScoutIQ.API.Oyunlar.KariyerYoluSoruSecici;

namespace ScoutIQ.API.Tests;

public class KariyerYoluSoruSeciciTests
{
    private static readonly DateTime Hedef = new(2026, 12, 21);
    private static readonly IReadOnlySet<string> Bos = new HashSet<string>();

    // Her kademede "adet" oyuncu, her birinin kendine özgü imzası
    private sealed class Havuz
    {
        public List<Aday> Adaylar { get; } = new();
        public Dictionary<string, IReadOnlyList<string>> Gruplar { get; } = new();

        public Havuz(int unlu = 10, int bilinen = 10, int diger = 10)
        {
            Ekle(Kademe.Unlu, unlu);
            Ekle(Kademe.Bilinen, bilinen);
            Ekle(Kademe.Diger, diger);
        }

        public void Ekle(Kademe kademe, int adet)
        {
            for (int i = 0; i < adet; i++) Oyuncu($"{ZorlukDagilimi.Metin(kademe)}-{i}", kademe, $"imza-{ZorlukDagilimi.Metin(kademe)}-{i}");
        }

        // Uygun aday; aynı imza verilirse aynı yolu olan oyuncu olur
        public void Oyuncu(string id, Kademe kademe, string imza, bool aday = true)
        {
            if (aday) Adaylar.Add(new Aday(id, kademe, imza));
            var grup = Gruplar.TryGetValue(imza, out var g) ? g.ToList() : new List<string>();
            grup.Add(id);
            Gruplar[imza] = grup;
        }
    }

    private static Sonuc Sec(Zorluk zorluk, Havuz h, Dictionary<string, DateTime>? son = null, IReadOnlySet<string>? haric = null,
        YasakliIcerik? yasakli = null, int tohum = 1) =>
        new KariyerYoluSoruSecici(new Random(tohum)).Sec(zorluk, h.Adaylar, h.Gruplar, son ?? new(), haric ?? Bos, yasakli);

    [Theory]
    [InlineData(1, null, Kademe.Unlu)]
    [InlineData(500, null, Kademe.Unlu)]
    [InlineData(501, null, Kademe.Bilinen)]
    [InlineData(1000, null, Kademe.Bilinen)]
    [InlineData(1001, null, Kademe.Diger)]
    [InlineData(1500, null, Kademe.Diger)]
    [InlineData(1501, null, null)]
    [InlineData(null, null, null)]
    [InlineData(3000, "unlu", Kademe.Unlu)]
    [InlineData(10, "diger", Kademe.Diger)]
    [InlineData(10, "cevap", null)]
    [InlineData(null, "bilinen", Kademe.Bilinen)]
    public void KariyerKademesi_BantVeOverride(int? sira, string? kademeOverride, Kademe? beklenen) =>
        Assert.Equal(beklenen, KariyerKademesi(sira, kademeOverride));

    [Theory]
    [InlineData(Zorluk.Kolay, 5, 0, 0)]
    [InlineData(Zorluk.Orta, 3, 2, 0)]
    [InlineData(Zorluk.Zor, 2, 2, 1)]
    public void Dagilim_VeKademeSirasi(Zorluk zorluk, int unlu, int bilinen, int diger)
    {
        for (int tohum = 0; tohum < 20; tohum++)
        {
            var sorular = Sec(zorluk, new Havuz(), tohum: tohum).Sorular!;
            Assert.Equal(5, sorular.Count);
            Assert.Equal(unlu, sorular.Count(s => s.Kademe == Kademe.Unlu));
            Assert.Equal(bilinen, sorular.Count(s => s.Kademe == Kademe.Bilinen));
            Assert.Equal(diger, sorular.Count(s => s.Kademe == Kademe.Diger));
            // Ünlü önce, sonra bilinen, sonra diğer
            Assert.Equal(sorular.Select(s => s.Kademe).OrderBy(k => k), sorular.Select(s => s.Kademe));
        }
    }

    [Fact]
    public void AyniGun_UcModdaOrtakOyuncuYok()
    {
        var havuz = new Havuz(unlu: 12, bilinen: 6, diger: 3);
        var haric = new HashSet<string>();
        var hepsi = new List<string>();
        foreach (var zorluk in Enum.GetValues<Zorluk>())
        {
            var sorular = Sec(zorluk, havuz, haric: haric).Sorular!;
            Assert.DoesNotContain(sorular, s => haric.Contains(s.OyuncuId));
            foreach (var s in sorular) haric.UnionWith(s.KabulEdilen);
            hepsi.AddRange(sorular.Select(s => s.OyuncuId));
        }
        Assert.Equal(15, hepsi.Distinct().Count());
    }

    [Fact]
    public void AksamCalismasi_HedefGununVarOlanOyunculariDisarida()
    {
        // Kolay zaten üretilmiş: ilk 5 ünlü o günün oyunlarında
        var havuz = new Havuz(unlu: 8, bilinen: 4);
        var var_olan = Enumerable.Range(0, 5).Select(i => $"unlu-{i}").ToHashSet();

        var sorular = Sec(Zorluk.Orta, havuz, haric: var_olan).Sorular!;

        Assert.DoesNotContain(sorular, s => var_olan.Contains(s.OyuncuId));
    }

    [Fact]
    public void Tekrar_KullanilmamisVarken_KullanilmisSecilmez()
    {
        var havuz = new Havuz(unlu: 10);
        var son = Enumerable.Range(0, 5).ToDictionary(i => $"unlu-{i}", i => Hedef.AddDays(-100 + i));

        for (int tohum = 0; tohum < 20; tohum++)
        {
            var sorular = Sec(Zorluk.Kolay, havuz, son, tohum: tohum).Sorular!;
            Assert.All(sorular, s => Assert.False(son.ContainsKey(s.OyuncuId)));
        }
    }

    [Fact]
    public void Tekrar_HepsiKullanilmissa_EnEskiKullanilanlarSecilir()
    {
        var havuz = new Havuz(unlu: 8);
        // unlu-0 en eski (300 gün önce), unlu-7 en yeni
        var son = Enumerable.Range(0, 8).ToDictionary(i => $"unlu-{i}", i => Hedef.AddDays(-300 + i * 10));

        var sorular = Sec(Zorluk.Kolay, havuz, son).Sorular!;

        Assert.Equal(Enumerable.Range(0, 5).Select(i => $"unlu-{i}").OrderBy(x => x), sorular.Select(s => s.OyuncuId).OrderBy(x => x));
    }

    [Fact]
    public void SonKullanimlar_KabulEdilenlerinEnSonTarihi()
    {
        var son = SonKullanimlar(new (DateTime, IEnumerable<string>)[]
        {
            (Hedef.AddDays(-30), new[] { "a", "b" }),
            (Hedef.AddDays(-10), new[] { "a" }),
        });
        Assert.Equal(Hedef.AddDays(-10), son["a"]);
        Assert.Equal(Hedef.AddDays(-30), son["b"]);
    }

    [Fact]
    public void Yasakli_AdayOlmaz_KabulEdilenegirmez()
    {
        var havuz = new Havuz(unlu: 5);
        // yasakli-1 unlu-0 ile aynı yolda; yasakli-2 ayrı bir uygun aday
        havuz.Oyuncu("yasakli-1", Kademe.Unlu, "imza-unlu-0");
        havuz.Oyuncu("yasakli-2", Kademe.Unlu, "imza-yasakli");
        var yasakli = new YasakliIcerik(new[] { "yasakli-1", "yasakli-2" }, Array.Empty<string>());

        for (int tohum = 0; tohum < 20; tohum++)
        {
            var sorular = Sec(Zorluk.Kolay, havuz, yasakli: yasakli, tohum: tohum).Sorular!;
            Assert.DoesNotContain(sorular, s => s.OyuncuId.StartsWith("yasakli", StringComparison.Ordinal));
            Assert.All(sorular, s => Assert.DoesNotContain(s.KabulEdilen, id => id.StartsWith("yasakli", StringComparison.Ordinal)));
        }
    }

    [Fact]
    public void AyniImza_IkisiDeKabulEdilen_AyniOyundaIkiSoruOlmaz()
    {
        // ikiz-a ve ikiz-b aynı yolda; ikiz-c aynı yolda ama aday değil (kademe dışı): yine kabul edilir
        var havuz = new Havuz(unlu: 0);
        havuz.Oyuncu("ikiz-a", Kademe.Unlu, "imza-ikiz");
        havuz.Oyuncu("ikiz-b", Kademe.Unlu, "imza-ikiz");
        havuz.Oyuncu("ikiz-c", Kademe.Unlu, "imza-ikiz", aday: false);
        havuz.Ekle(Kademe.Unlu, 4);

        for (int tohum = 0; tohum < 30; tohum++)
        {
            var sorular = Sec(Zorluk.Kolay, havuz, tohum: tohum).Sorular!;
            Assert.Equal(5, sorular.Count);
            Assert.Single(sorular, s => s.Imza == "imza-ikiz");
            var ikiz = sorular.Single(s => s.Imza == "imza-ikiz");
            Assert.Equal(ikiz.OyuncuId, ikiz.KabulEdilen[0]);
            Assert.Equal(new[] { "ikiz-a", "ikiz-b", "ikiz-c" }, ikiz.KabulEdilen.OrderBy(x => x));
        }
    }

    [Fact]
    public void AdayYetmezse_KolayKademeyeKayar_Uyarir()
    {
        // Zor: 1 diğer gerekir, diğer yok -> bilinenden alınır
        var sonuc = Sec(Zorluk.Zor, new Havuz(unlu: 5, bilinen: 5, diger: 0));

        Assert.Equal(5, sonuc.Sorular!.Count);
        Assert.Equal(2, sonuc.Sorular.Count(s => s.Kademe == Kademe.Unlu));
        Assert.Equal(3, sonuc.Sorular.Count(s => s.Kademe == Kademe.Bilinen));
        Assert.Contains(sonuc.Uyarilar, u => u.Contains("diger", StringComparison.Ordinal));
    }

    [Fact]
    public void AyniGunKurali_SonCareOlarakKalkar_UnluDeYetmezseNull()
    {
        var havuz = new Havuz(unlu: 5, bilinen: 0, diger: 0);
        var haric = new HashSet<string> { "unlu-0" };

        var esnek = Sec(Zorluk.Kolay, havuz, haric: haric);
        Assert.Equal(5, esnek.Sorular!.Count);
        Assert.Contains(esnek.Uyarilar, u => u.Contains("aynı gün", StringComparison.Ordinal));

        Assert.Null(Sec(Zorluk.Kolay, new Havuz(unlu: 4, bilinen: 0, diger: 0)).Sorular);
    }

    [Fact]
    public void KullanilmamisSayilari_KademeBasina()
    {
        var havuz = new Havuz(unlu: 3, bilinen: 2, diger: 1);
        var son = new Dictionary<string, DateTime> { ["unlu-0"] = Hedef, ["diger-0"] = Hedef };

        var sayilar = KullanilmamisSayilari(havuz.Adaylar, son);

        Assert.Equal(2, sayilar[Kademe.Unlu]);
        Assert.Equal(2, sayilar[Kademe.Bilinen]);
        Assert.Equal(0, sayilar[Kademe.Diger]);
    }

    [Fact]
    public void SoruVerisi_SadeceDuraklar_OyuncuBilgisiYok()
    {
        var yol = new List<Durak>
        {
            new("kulup-418", 418, "Real Madrid", "https://logo/418.png", 2010, 2014, false),
            new(null, 1047, "Como", null, 2025, null, true),
        };

        var json = JsonSerializer.Serialize(SoruVerisi(new[] { yol }));
        using var belge = JsonDocument.Parse(json);
        var soru = belge.RootElement[0];

        Assert.Equal(new[] { "duraklar" }, soru.EnumerateObject().Select(p => p.Name));
        var durak = soru.GetProperty("duraklar")[0];
        Assert.Equal(new[] { "kulup_id", "kulup_tm_id", "isim", "logo_url", "baslangic", "bitis", "kiralik" },
            durak.EnumerateObject().Select(p => p.Name));
        Assert.Equal(418, durak.GetProperty("kulup_tm_id").GetInt32());
        Assert.Equal(JsonValueKind.Null, soru.GetProperty("duraklar")[1].GetProperty("bitis").ValueKind);
        Assert.True(soru.GetProperty("duraklar")[1].GetProperty("kiralik").GetBoolean());
        foreach (var yasak in new[] { "oyuncu_id", "oyuncu", "uyruk", "dogum", "mac" })
            Assert.DoesNotContain(yasak, json, StringComparison.Ordinal);
    }

    [Theory]
    [InlineData("Álvaro Morata", "Á. M.")]
    [InlineData("Neymar", "N.")]
    [InlineData("Vinícius Júnior", "V. J.")]
    [InlineData("İlkay Gündoğan", "İ. G.")]
    [InlineData("Virgil van Dijk", "V. v. D.")]
    [InlineData("Pierre-Emerick Aubameyang", "P. A.")]
    [InlineData("  Arda   Güler ", "A. G.")]
    [InlineData("ılgaz Ünal", "ı. Ü.")]
    public void BasHarfler_HarfCevirmesiYok(string isim, string beklenen) => Assert.Equal(beklenen, BasHarfler(isim));

    [Fact]
    public void BasHarfler_AyrikAksanTekHarf_BosIsimNull()
    {
        Assert.Equal("Á. M.", BasHarfler("A\u0301lvaro Morata"));
        Assert.Null(BasHarfler(" "));
        Assert.Null(BasHarfler(null));
    }

    [Theory]
    [InlineData("true", true)]
    [InlineData("1", true)]
    [InlineData("false", false)]
    [InlineData(null, false)]
    public void Acik_Ayar(string? ayar, bool acik) => Assert.Equal(acik, Acik(ayar));
}
