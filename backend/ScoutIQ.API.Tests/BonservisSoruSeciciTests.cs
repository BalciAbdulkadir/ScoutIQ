using ScoutIQ.API.Oyunlar;
using static ScoutIQ.API.Oyunlar.BonservisSoruSecici;

namespace ScoutIQ.API.Tests;

public class BonservisSoruSeciciTests
{
    private const long M = 1_000_000;

    private static Aday Oyuncu(int no, long milyon, Kademe kademe = Kademe.Unlu) =>
        new($"oyuncu-{no}", $"Oyuncu {no}", milyon * M, kademe);

    // 6 ile 200 milyon arasında, kurallara uyan pek çok ikili kurulabilen bir havuz. Hepsi ünlü.
    private static List<Aday> GenisHavuz()
    {
        var havuz = new List<Aday>();
        for (int i = 0; i < 120; i++)
        {
            havuz.Add(Oyuncu(i, 6 + i * 3 / 2));
        }
        return havuz;
    }

    // Aynı havuz, kademeler sırayla ünlü, bilinen, diğer
    private static List<Aday> KarisikHavuz() =>
        Enumerable.Range(0, 120).Select(i => Oyuncu(i, 6 + i * 3 / 2, (Kademe)(i % 3))).ToList();

    // Uygulamaya giden soru verisi tahmin edilen bedeli ele vermez: sadece soldaki oyuncunun bedeli vardır
    [Fact]
    public void Soru_verisinde_sagdaki_oyuncunun_bedeli_yok()
    {
        var sorular = new BonservisSoruSecici(new Random(7)).Sec(Zorluk.Kolay, GenisHavuz())!;

        var json = System.Text.Json.JsonSerializer.Serialize(SoruVerisi(sorular));
        using var belge = System.Text.Json.JsonDocument.Parse(json);

        Assert.Equal(sorular.Count, belge.RootElement.GetArrayLength());
        foreach (var (soru, i) in belge.RootElement.EnumerateArray().Select((s, i) => (s, i)))
        {
            Assert.False(soru.TryGetProperty("oyuncu_b_bonservis", out _));
            Assert.Equal(sorular[i].Sol.ToplamBonservis, soru.GetProperty("oyuncu_a_bonservis").GetInt64());
            Assert.Equal(sorular[i].Sag.Id, soru.GetProperty("oyuncu_b_id").GetString());
            Assert.DoesNotContain(sorular[i].Sag.ToplamBonservis.ToString(), soru.GetRawText());
        }
    }

    // Sağdaki oyuncuların bedelleri ayrı tabloya soru sırasıyla gider
    [Fact]
    public void Cevaplar_sagdaki_oyuncularin_bedelleri_soru_sirasiyla()
    {
        var sorular = new BonservisSoruSecici(new Random(7)).Sec(Zorluk.Kolay, GenisHavuz())!;

        var cevaplar = Cevaplar(sorular);

        Assert.Equal(Enumerable.Range(0, sorular.Count), cevaplar.Select(c => c.SoruIndex));
        Assert.Equal(sorular.Select(s => s.Sag.ToplamBonservis), cevaplar.Select(c => c.RakipBonservis));
    }

    public static IEnumerable<object[]> TohumVeZorluklar() =>
        from tohum in new[] { 1, 2, 3, 42, 2026 }
        from zorluk in Enum.GetValues<Zorluk>()
        select new object[] { tohum, zorluk };

    [Theory]
    [MemberData(nameof(TohumVeZorluklar))]
    public void Oyuncularin_kademeleri_modun_dagilimina_uyar(int tohum, Zorluk zorluk)
    {
        var sorular = new BonservisSoruSecici(new Random(tohum)).Sec(zorluk, KarisikHavuz());

        Assert.NotNull(sorular);
        var oyuncular = sorular!.SelectMany(s => new[] { s.Sol, s.Sag }).ToList();
        Assert.Equal(SoruSayisi * 2, oyuncular.Select(o => o.Id).Distinct().Count());

        var dagilim = ZorlukDagilimi.Dagit(zorluk, SoruSayisi * 2);
        foreach (var kademe in Enum.GetValues<Kademe>())
            Assert.Equal(dagilim.GetValueOrDefault(kademe), oyuncular.Count(o => o.Kademe == kademe));

        Assert.All(sorular, s => Assert.InRange(Math.Abs(s.Sol.ToplamBonservis - s.Sag.ToplamBonservis), MinFark, MaxFark));
    }

    [Fact]
    public void Ortada_yeterli_bilinen_oyuncu_yoksa_null_doner()
    {
        // 4 bilinen oyuncu var, orta mod 5 bilinen ister
        var havuz = GenisHavuz();
        havuz.AddRange(Enumerable.Range(200, 4).Select(i => Oyuncu(i, 50 + i % 10, Kademe.Bilinen)));

        Assert.Null(new BonservisSoruSecici(new Random(1)).Sec(Zorluk.Orta, havuz));
    }

    [Theory]
    [InlineData(1)]
    [InlineData(2)]
    [InlineData(3)]
    [InlineData(42)]
    [InlineData(2026)]
    public void Bes_soru_ve_on_farkli_oyuncu_secer(int tohum)
    {
        var sorular = new BonservisSoruSecici(new Random(tohum)).Sec(Zorluk.Kolay,GenisHavuz());

        Assert.NotNull(sorular);
        Assert.Equal(SoruSayisi, sorular!.Count);

        var oyuncular = sorular.SelectMany(s => new[] { s.Sol.Id, s.Sag.Id }).Distinct().Count();
        Assert.Equal(SoruSayisi * 2, oyuncular);
    }

    [Theory]
    [InlineData(1)]
    [InlineData(7)]
    [InlineData(99)]
    public void Her_soruda_fark_en_az_1_en_fazla_30_milyon(int tohum)
    {
        var sorular = new BonservisSoruSecici(new Random(tohum)).Sec(Zorluk.Kolay,GenisHavuz())!;

        foreach (var s in sorular)
        {
            long fark = Math.Abs(s.Sol.ToplamBonservis - s.Sag.ToplamBonservis);
            Assert.InRange(fark, MinFark, MaxFark);
        }
    }

    [Fact]
    public void Dogru_cevap_bazen_solda_bazen_sagda_olur()
    {
        var taraflar = Enumerable.Range(0, 20)
            .SelectMany(tohum => new BonservisSoruSecici(new Random(tohum)).Sec(Zorluk.Kolay,GenisHavuz())!)
            .Select(s => s.Dogru == s.Sol)
            .ToList();

        Assert.Contains(true, taraflar);
        Assert.Contains(false, taraflar);
    }

    [Fact]
    public void Dogru_cevap_toplam_bonservisi_fazla_olandir()
    {
        var pahali = Oyuncu(1, 50);
        var ucuz = Oyuncu(2, 40);

        Assert.Equal(pahali, new BonservisSorusu(pahali, ucuz).Dogru);
        Assert.Equal(pahali, new BonservisSorusu(ucuz, pahali).Dogru);
    }

    [Fact]
    public void Bes_milyon_ve_alti_oyuncular_soruda_cikmaz()
    {
        var havuz = GenisHavuz();
        havuz.Add(new Aday("ucuz-1", "Ucuz 1", 5 * M, Kademe.Unlu));
        havuz.Add(new Aday("ucuz-2", "Ucuz 2", 3 * M, Kademe.Unlu));
        havuz.Add(new Aday("ucuz-3", "Ucuz 3", 0, Kademe.Unlu));

        for (int tohum = 0; tohum < 20; tohum++)
        {
            var sorular = new BonservisSoruSecici(new Random(tohum)).Sec(Zorluk.Kolay,havuz)!;
            Assert.All(sorular, s =>
            {
                Assert.True(s.Sol.ToplamBonservis > MinToplamBonservis);
                Assert.True(s.Sag.ToplamBonservis > MinToplamBonservis);
            });
        }
    }

    [Fact]
    public void Esit_toplamli_oyuncular_eslesmez()
    {
        Assert.False(Eslesebilir(Oyuncu(1, 40), Oyuncu(2, 40)));
        Assert.True(Eslesebilir(Oyuncu(1, 40), Oyuncu(2, 41)));
    }

    // Ekranda ikisi de "45 M€" görünen bedeller eşleşmez; 1 milyon sınırı dahildir
    [Fact]
    public void Bir_milyondan_az_farkli_oyuncular_eslesmez()
    {
        Assert.False(Eslesebilir(new Aday("a", "A", 45 * M, Kademe.Unlu), new Aday("b", "B", 45 * M + 30_000, Kademe.Unlu)));
        Assert.False(Eslesebilir(new Aday("a", "A", 45 * M, Kademe.Unlu), new Aday("b", "B", 46 * M - 1, Kademe.Unlu)));
        Assert.True(Eslesebilir(new Aday("a", "A", 45 * M, Kademe.Unlu), new Aday("b", "B", 46 * M, Kademe.Unlu)));
    }

    [Fact]
    public void Otuz_milyon_sinir_dahildir_fazlasi_eslesmez()
    {
        Assert.True(Eslesebilir(Oyuncu(1, 10), Oyuncu(2, 40)));
        Assert.False(Eslesebilir(new Aday("a", "A", 10 * M, Kademe.Unlu), new Aday("b", "B", 40 * M + 1, Kademe.Unlu)));
    }

    [Fact]
    public void Ayni_oyuncu_havuzda_iki_kez_olsa_da_bir_kez_kullanilir()
    {
        var havuz = GenisHavuz();
        havuz.AddRange(GenisHavuz());

        var sorular = new BonservisSoruSecici(new Random(3)).Sec(Zorluk.Kolay,havuz)!;

        var oyuncular = sorular.SelectMany(s => new[] { s.Sol.Id, s.Sag.Id }).Distinct().Count();
        Assert.Equal(SoruSayisi * 2, oyuncular);
    }

    [Fact]
    public void Ayni_tohumla_ayni_sorular_cikar()
    {
        var a = new BonservisSoruSecici(new Random(77)).Sec(Zorluk.Kolay,GenisHavuz())!;
        var b = new BonservisSoruSecici(new Random(77)).Sec(Zorluk.Kolay,GenisHavuz())!;

        Assert.Equal(a, b);
    }

    [Fact]
    public void Esi_olmayan_oyuncuyu_atlayip_diger_ikilileri_kurar()
    {
        // 300 milyonluk oyuncunun 30 milyon aralığında eşi yok, soruda çıkmamalı.
        // Geri kalanlar 10'ar milyon arayla dizili, 5 ikili onlardan kurulur.
        var havuz = new List<Aday> { Oyuncu(0, 300) };
        for (int i = 1; i <= 10; i++)
        {
            havuz.Add(Oyuncu(i, 10 * i));
        }

        for (int tohum = 0; tohum < 20; tohum++)
        {
            var sorular = new BonservisSoruSecici(new Random(tohum)).Sec(Zorluk.Kolay,havuz);
            Assert.NotNull(sorular);
            Assert.DoesNotContain(sorular!, s => s.Sol.Id == "oyuncu-0" || s.Sag.Id == "oyuncu-0");
        }
    }

    [Fact]
    public void Kurallara_uyan_bes_ikili_yoksa_null_doner()
    {
        // Oyuncular arasında hep 40 milyon fark var: hiçbir ikili eşleşemez
        var havuz = Enumerable.Range(1, 20).Select(i => Oyuncu(i, 40 * i)).ToList();

        Assert.Null(new BonservisSoruSecici(new Random(1)).Sec(Zorluk.Kolay,havuz));
    }

    [Fact]
    public void On_oyuncudan_az_havuzda_null_doner()
    {
        var havuz = Enumerable.Range(1, 9).Select(i => Oyuncu(i, 10 + i)).ToList();

        Assert.Null(new BonservisSoruSecici(new Random(1)).Sec(Zorluk.Kolay,havuz));
    }

    [Fact]
    public void Bos_havuzda_null_doner()
    {
        Assert.Null(new BonservisSoruSecici(new Random(1)).Sec(Zorluk.Kolay,new List<Aday>()));
    }

    [Fact]
    public void Kulup_listesinde_29_kulup_var()
    {
        Assert.Equal(29, Kulupler.Count);
    }
}
