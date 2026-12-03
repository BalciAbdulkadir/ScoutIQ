using ScoutIQ.API.Oyunlar;
using static ScoutIQ.API.Oyunlar.Top10Banka;
using static ScoutIQ.API.Oyunlar.Top10Csv;

namespace ScoutIQ.API.Tests;

public class Top10CsvTests
{
    private const string ElleBaslik = "baslik;alt_baslik;liste_turu;cevap_tipi;sira;cevap;transfermarkt_id;deger;satir_ipucu;kaynak_url";

    private static readonly List<ElleOyuncu> Oyuncular = Enumerable.Range(1, 10)
        .Select(i => new ElleOyuncu($"o{i}", $"Oyuncu {i}", "Brazil", $"{1000 + i}"))
        .Append(new ElleOyuncu("taffarel", "Cláudio Taffarel", "Brazil", "500"))
        .Append(new ElleOyuncu("ronaldo1", "Ronaldo", "Brazil", "3140"))
        .Append(new ElleOyuncu("ronaldo2", "Ronaldo", "Portugal", "9999"))
        .ToList();

    private static string ElleListe(string baslik, IEnumerable<(string Cevap, string Tm)> satirlar) =>
        string.Join("\n", satirlar.Select((s, i) => $"{baslik};Final kadrosu;sirala;oyuncu;{i + 1};{s.Cevap};{s.Tm};;;https://ornek"));

    private static IEnumerable<(string, string)> Dokuz() => Enumerable.Range(1, 9).Select(i => ($"Oyuncu {i}", ""));

    [Fact]
    public void ElleOku_IsimleVeTmIleEslesir_Aday()
    {
        var csv = ElleBaslik + "\n" + ElleListe("Galatasaray'ın UEFA Kupası kahramanları (2000)",
            Dokuz().Append(("Claudio Taffarel", "")));

        var sonuc = ElleOku(csv, Oyuncular).Single();

        Assert.Empty(sonuc.Hatalar);
        Assert.NotNull(sonuc.Liste);
        Assert.Equal(ElleSablon, sonuc.Liste!.Sablon);
        Assert.Equal(KaynakElle, sonuc.Liste.Kaynak);
        Assert.Equal("https://ornek", sonuc.Liste.KaynakUrl);
        Assert.Equal("taffarel", sonuc.Liste.Kayitlar.Last().CevapId);

        var kontrol = Kontrol(sonuc.Liste, new Dictionary<string, Kademe>(), new Dictionary<string, int>());
        Assert.Equal(Aday, kontrol.Durum);
        Assert.Equal(Enumerable.Range(1, 10), kontrol.Satirlar.Select(s => s.Sira));
        Assert.Equal("taffarel", kontrol.Satirlar[9].CevapId);
    }

    [Fact]
    public void ElleOku_EslesmeyenSatir_ListeEklenmez_SatirYazilir()
    {
        var csv = ElleBaslik + "\n" + ElleListe("Liste", Dokuz().Append(("Hiç Yok", "")));

        var sonuc = ElleOku(csv, Oyuncular).Single();

        Assert.Null(sonuc.Liste);
        Assert.Contains(sonuc.Hatalar, h => h.StartsWith("11. satır") && h.Contains("Hiç Yok"));
    }

    [Fact]
    public void ElleOku_AyniIsimdeIkiOyuncu_TmYoksaHata_TmVarsaEslesir()
    {
        var hatali = ElleOku(ElleBaslik + "\n" + ElleListe("A", Dokuz().Append(("Ronaldo", ""))), Oyuncular).Single();
        Assert.Null(hatali.Liste);
        Assert.Contains(hatali.Hatalar, h => h.Contains("2 oyuncu"));

        var dogru = ElleOku(ElleBaslik + "\n" + ElleListe("A", Dokuz().Append(("Ronaldo", "9999"))), Oyuncular).Single();
        Assert.Equal("ronaldo2", dogru.Liste!.Kayitlar.Last().CevapId);
    }

    [Fact]
    public void ElleOku_DokuzSatir_VeHocaCevabi_Hata()
    {
        Assert.Null(ElleOku(ElleBaslik + "\n" + ElleListe("A", Dokuz()), Oyuncular).Single().Liste);

        var hoca = (ElleBaslik + "\n" + ElleListe("A", Dokuz().Append(("Oyuncu 10", "")))).Replace(";oyuncu;", ";teknik_direktor;");
        Assert.Contains(ElleOku(hoca, Oyuncular).Single().Hatalar, h => h.Contains("Adım 6"));
    }

    [Fact]
    public void ElleOku_IkiListe_AyriAyri()
    {
        var csv = ElleBaslik + "\n" + ElleListe("A", Dokuz().Append(("Oyuncu 10", ""))) + "\n" + ElleListe("B", Dokuz().Append(("Yok", "")));

        var sonuclar = ElleOku(csv, Oyuncular);

        Assert.Equal(2, sonuclar.Count);
        Assert.NotNull(sonuclar[0].Liste);
        Assert.Null(sonuclar[1].Liste);
    }

    [Theory]
    [InlineData("N'Golo Kanté", "ngolokante")]
    [InlineData("Hakan Çalhanoğlu", "hakancalhanoglu")]
    [InlineData("İlkay Gündoğan", "ilkaygundogan")]
    [InlineData("Martin Ødegaard", "martinodegaard")]
    [InlineData("Robert Lewandowski", "robertlewandowski")]
    public void IsimSadelestir_048IleAyni(string isim, string sade) => Assert.Equal(sade, IsimSadelestir(isim));

    [Fact]
    public void Rapor_YazilipOkununca_KararlarAlinir()
    {
        var id1 = Guid.NewGuid().ToString();
        var id2 = Guid.NewGuid().ToString();
        var id3 = Guid.NewGuid().ToString();
        var satirlar = new List<Satir> { new(1, "o1", "Messi; \"Leo\"", "Argentina", "100 M€", null), new(2, "o2", "Xavi", "Spain", null, null) };
        var csv = RaporYaz(new[]
        {
            new RaporSatiri(id1, "T1", "Galatasaray'ın en pahalı 10 transferi", "alt", satirlar, 7, 812.4),
            new RaporSatiri(id2, "T2", "B", null, satirlar, 6, null),
            new RaporSatiri(id3, "T3", "C", null, satirlar, 6, null),
        });

        var okunan = Oku(csv);
        Assert.Equal(RaporBasliklari, okunan[0]);
        Assert.Equal("1. Messi; \"Leo\" (100 M€)\n2. Xavi", okunan[1][4]);
        Assert.Equal("812", okunan[1][6]);

        // Excel'de karar yazılmış gibi: ilk satıra " Onay ", ikinci ve üçüncüye "red"
        var kararli = csv.Replace(";812;\r\n", ";812; Onay \r\n").Replace(";6;;\r\n", ";6;;red\r\n");
        var sonuc = OnayOku(kararli);

        Assert.Empty(sonuc.Hatalar);
        Assert.Equal(3, sonuc.Kararlar.Count);
        Assert.Equal(Onayli, sonuc.Kararlar[id1]);
        Assert.Equal(Red, sonuc.Kararlar[id2]);
        Assert.Equal(Red, sonuc.Kararlar[id3]);

        // Karar boşsa dokunulmaz
        Assert.Empty(OnayOku(csv).Kararlar);
    }

    [Fact]
    public void OnayOku_TaninmayanKarar_VeVirgulAyrac()
    {
        var id = Guid.NewGuid().ToString();
        var sonuc = OnayOku($"﻿kimlik,sablon,karar\r\n{id},T1,belki\r\n{Guid.NewGuid()},T1,\r\n");

        Assert.Empty(sonuc.Kararlar);
        Assert.Single(sonuc.Hatalar);
        Assert.Contains("belki", sonuc.Hatalar[0]);
    }

    [Fact]
    public void OnayOku_KimlikVeKararSutunuYoksa_Hata()
    {
        Assert.NotEmpty(OnayOku("a;b\r\n1;2\r\n").Hatalar);
    }
}
