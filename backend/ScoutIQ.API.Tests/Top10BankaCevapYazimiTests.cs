using ScoutIQ.API.Models;
using ScoutIQ.API.Oyunlar;
using static ScoutIQ.API.Oyunlar.Top10Banka;

namespace ScoutIQ.API.Tests;

// Gece işinin bankadan seçtiği listeyi top10_cevaplari'na ve soru verisine çevirmesi (055, Adım 6)
public class Top10BankaCevapYazimiTests
{
    private static Top10BankaKaydi Kayit(string sablon, string listeTuru, string cevapTipi, params Satir[] satirlar) => new()
    {
        Id = "b1",
        Sablon = sablon,
        Anahtar = "27",
        Eksen = EksenSezon,
        ListeTuru = listeTuru,
        CevapTipi = cevapTipi,
        Baslik = "Başlık",
        AltBaslik = "Alt başlık",
        Satirlar = satirlar.ToList(),
    };

    // Bayern'in son 10 sezonda en golcüleri gibi: Lewandowski 1 ve 3. satırda
    private static Top10BankaKaydi S4() => Kayit("S4", Son10, CevapOyuncu,
        new Satir(1, "lewy", "Robert Lewandowski", "Poland", "41 gol", "2020/21 · 41 gol"),
        new Satir(2, "muller", "Thomas Müller", "Germany", "20 gol", "2019/20 · 20 gol"),
        new Satir(3, "lewy", "Robert Lewandowski", "Poland", "34 gol", "2018/19 · 34 gol"));

    [Fact]
    public void Cevaplar_Son10Oyuncu_KimlikOyuncuKolonunda_IpucuYazilir()
    {
        var cevaplar = Top10BankaYazim.Cevaplar("oyun", S4());

        Assert.Equal(new[] { 1, 2, 3 }, cevaplar.Select(c => c.Sira));
        Assert.All(cevaplar, c => Assert.Equal(CevapOyuncu, c.CevapTipi));
        Assert.Equal(new[] { "lewy", "muller", "lewy" }, cevaplar.Select(c => c.OyuncuId));
        Assert.All(cevaplar, c => Assert.Null(c.TeknikDirektorId));
        Assert.All(cevaplar, c => Assert.Null(c.KulupId));
        Assert.Equal("2018/19 · 34 gol", cevaplar[2].SatirIpucu);
        Assert.Equal("34 gol", cevaplar[2].Deger);
        Assert.All(cevaplar, c => Assert.Equal("oyun", c.OyunId));
    }

    [Fact]
    public void Cevaplar_HocaListesi_KimlikHocaKolonunda_DegerBos()
    {
        var kayit = Kayit("K7", Son10, CevapHoca,
            new Satir(1, "h1", "José Mourinho", null, null, "2021–2024"),
            new Satir(2, "h2", "İsmail Kartal", null, null, "2022–2023"));

        var cevaplar = Top10BankaYazim.Cevaplar("oyun", kayit);

        Assert.Equal(new[] { "h1", "h2" }, cevaplar.Select(c => c.TeknikDirektorId));
        Assert.All(cevaplar, c => Assert.Null(c.OyuncuId));
        Assert.All(cevaplar, c => Assert.Null(c.KulupId));
        Assert.All(cevaplar, c => Assert.Equal(CevapHoca, c.CevapTipi));
        Assert.All(cevaplar, c => Assert.Equal("", c.Deger));
        Assert.Equal("José Mourinho", cevaplar[0].OyuncuIsim);
    }

    [Fact]
    public void Cevaplar_KulupListesi_KimlikKulupKolonunda()
    {
        var kayit = Kayit("K9", Son10, CevapKulup, new Satir(1, "k1", "Galatasaray", null, null, "2024/25"));

        var cevap = Assert.Single(Top10BankaYazim.Cevaplar("oyun", kayit));

        Assert.Equal("k1", cevap.KulupId);
        Assert.Null(cevap.OyuncuId);
        Assert.Null(cevap.TeknikDirektorId);
        Assert.Equal(CevapKulup, cevap.CevapTipi);
    }

    [Fact]
    public void Cevaplar_KimliksizSatir_Yazilmaz()
    {
        var kayit = Kayit("K9", Son10, CevapKulup, new Satir(1, null, "Bilinmeyen", null, null, "2024/25"));

        Assert.Throws<InvalidOperationException>(() => Top10BankaYazim.Cevaplar("oyun", kayit));
    }

    [Fact]
    public void SoruVerisi_Son10_ListeTuruCevapTipiVeIpucuYazilir_CevapYazilmaz()
    {
        var veri = Top10BankaYazim.SoruVerisi(S4());

        Assert.Equal(Son10, veri["liste_turu"]);
        Assert.Equal(CevapOyuncu, veri["cevap_tipi"]);
        Assert.Equal("Başlık", veri["baslik"]);
        var satirlar = Assert.IsType<List<Dictionary<string, object?>>>(veri["satirlar"]);
        Assert.Equal(3, satirlar.Count);
        Assert.Equal("2020/21 · 41 gol", satirlar[0]["ipucu"]);
        Assert.Equal("41 gol", satirlar[0]["deger"]);  // S4'te değer görünür
        Assert.Equal(Logolar.Bayrak("Poland"), satirlar[0]["bayrak"]);
        // Cevabın kimliği ve ismi telefona gitmez
        Assert.All(satirlar, s => Assert.DoesNotContain("cevap_id", s.Keys));
        Assert.All(satirlar, s => Assert.DoesNotContain("isim", s.Keys));
        Assert.DoesNotContain(satirlar.SelectMany(s => s.Values), v => v is string m && m.Contains("Lewandowski"));
    }

    [Fact]
    public void SoruVerisi_HocaListesi_BayrakVeDegerYok_IpucuVar()
    {
        var kayit = Kayit("K7", Son10, CevapHoca, new Satir(1, "h1", "José Mourinho", null, null, "2021–2024"));

        var satir = Assert.Single(Assert.IsType<List<Dictionary<string, object?>>>(Top10BankaYazim.SoruVerisi(kayit)["satirlar"]));

        Assert.Null(satir["bayrak"]);
        Assert.False(satir.ContainsKey("deger"));
        Assert.Equal("2021–2024", satir["ipucu"]);
        Assert.Equal(CevapHoca, Top10BankaYazim.SoruVerisi(kayit)["cevap_tipi"]);
    }

    [Fact]
    public void SoruVerisi_SiralamaListesi_IpucuAlaniYok()
    {
        var kayit = Kayit("T1", Sirala, CevapOyuncu, new Satir(1, "o1", "Oyuncu", "Spain", "100 M€", null));

        var veri = Top10BankaYazim.SoruVerisi(kayit);
        var satir = Assert.Single(Assert.IsType<List<Dictionary<string, object?>>>(veri["satirlar"]));

        Assert.Equal(Sirala, veri["liste_turu"]);
        Assert.False(satir.ContainsKey("ipucu"));
        Assert.Equal("100 M€", satir["deger"]);
    }
}
