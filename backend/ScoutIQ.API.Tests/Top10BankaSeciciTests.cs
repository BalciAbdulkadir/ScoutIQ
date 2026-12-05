using ScoutIQ.API.Models;
using ScoutIQ.API.Oyunlar;
using static ScoutIQ.API.Oyunlar.Top10Banka;
using static ScoutIQ.API.Oyunlar.Top10BankaSecici;

namespace ScoutIQ.API.Tests;

public class Top10BankaSeciciTests
{
    // 3 Aralık 2026 Perşembe (hafta içi), 5 Aralık 2026 Cumartesi
    private static readonly DateTime HaftaIci = new(2026, 12, 3);
    private static readonly DateTime Cumartesi = new(2026, 12, 5);

    private static Aday Liste(string sablon, string anahtar, string? eksen = null, string durum = Onayli, double? kolaylik = 100,
        DateTime? sonYayin = null, DateTime? bitis = null, string listeTuru = Sirala, string cevapTipi = CevapOyuncu) =>
        new($"{sablon}-{anahtar}", sablon, anahtar, eksen ?? (Sablonlar.TryGetValue(sablon, out var a) ? a.Eksen : EksenKaynak),
            listeTuru, cevapTipi, durum, kolaylik, sonYayin, bitis);

    private static Top10SoruSecici.Gecmis Gecmis(string sablon, string anahtar, string eksen, DateTime tarih) => new(sablon, anahtar, eksen, tarih);

    private static Sonuc Sec(IEnumerable<Aday> banka, IEnumerable<Top10SoruSecici.Gecmis>? gecmis = null, DateTime? hedef = null,
        int tohum = 1, bool yeniTurler = false) =>
        new Top10BankaSecici(new Random(tohum), yeniTurler).Sec(hedef ?? HaftaIci, banka, gecmis ?? Array.Empty<Top10SoruSecici.Gecmis>());

    [Fact]
    public void Sec_SadeceOnayli_SuresiGecmemis()
    {
        var banka = new[]
        {
            Liste("T1", "141", durum: Top10Banka.Aday), Liste("T1", "36", durum: Red),
            Liste("T3", "GB1", bitis: HaftaIci.AddDays(-1)), Liste("T5", "18/19"),
        };

        for (int tohum = 0; tohum < 20; tohum++)
            Assert.Equal("T5-18/19", Sec(banka, tohum: tohum).Secilen!.Id);
    }

    [Fact]
    public void Sec_DunkuEksenVeDunkuSablonGelmez()
    {
        var banka = new[] { Liste("T1", "141"), Liste("T3", "GB1"), Liste("B1", "2005") };
        var gecmis = new[] { Gecmis("T1", "36", EksenTransfer, HaftaIci.AddDays(-1)) };

        for (int tohum = 0; tohum < 20; tohum++)
            Assert.Equal("B1", Sec(banka, gecmis, tohum: tohum).Secilen!.Sablon);
    }

    [Fact]
    public void Sec_EskiBallonDorEkseni_OdulSayilir()
    {
        var banka = new[] { Liste("B1", "2005"), Liste("T3", "GB1") };
        var gecmis = new[] { Gecmis("B1", "2006", "ballon_dor", HaftaIci.AddDays(-1)) };

        for (int tohum = 0; tohum < 20; tohum++)
            Assert.Equal("T3", Sec(banka, gecmis, tohum: tohum).Secilen!.Sablon);
    }

    [Fact]
    public void Sec_DunkuEksendenBaskaListeYoksa_EksenKuraliUygulanmaz()
    {
        var banka = new[] { Liste("T3", "GB1") };
        var gecmis = new[] { Gecmis("T1", "36", EksenTransfer, HaftaIci.AddDays(-1)) };

        var sonuc = Sec(banka, gecmis);

        Assert.Equal("T3", sonuc.Secilen!.Sablon);
        Assert.Equal(0, sonuc.EsnetmeAdimi);
        Assert.Contains(sonuc.Uyarilar, u => u.Contains("eksen kuralı"));
    }

    [Fact]
    public void Sec_365GunKurali_BankadakiVeGecmistekiYayin()
    {
        var banka = new[]
        {
            Liste("T1", "141", sonYayin: HaftaIci.AddDays(-364)),  // bankada işaretli
            Liste("T1", "36"),                                     // geçmişte yayınlandı (top10_sorulari)
            Liste("T1", "114", sonYayin: HaftaIci.AddDays(-365)),  // 365 gün geçti
        };
        var gecmis = new[]
        {
            Gecmis("T1", "36", EksenTransfer, HaftaIci.AddDays(-300)),
            Gecmis("B1", "2001", EksenOdul, HaftaIci.AddDays(-1)),
        };

        for (int tohum = 0; tohum < 20; tohum++)
        {
            var sonuc = Sec(banka, gecmis, tohum: tohum);
            Assert.Equal("T1-114", sonuc.Secilen!.Id);
            Assert.Equal(0, sonuc.EsnetmeAdimi);
        }
    }

    [Fact]
    public void Sec_AyniKonuYediGunIcindeGelmez()
    {
        // Galatasaray (141) 6 gün önce T2'de soruldu: T1 141 gelmez, 7 gün önce sorulan Fenerbahçe (36) gelebilir
        var banka = new[] { Liste("T1", "141"), Liste("T1", "36") };
        var gecmis = new[]
        {
            Gecmis("T2", "141", EksenTransfer, HaftaIci.AddDays(-6)),
            Gecmis("T2", "36", EksenTransfer, HaftaIci.AddDays(-7)),
            Gecmis("B1", "2001", EksenOdul, HaftaIci.AddDays(-1)),
        };

        for (int tohum = 0; tohum < 20; tohum++)
            Assert.Equal("T1-36", Sec(banka, gecmis, tohum: tohum).Secilen!.Id);
    }

    [Fact]
    public void Sec_EsnetmeSirasi_365_180_90_Konu_DunkuSablon()
    {
        var gecmis = new List<Top10SoruSecici.Gecmis> { Gecmis("T1", "36", EksenTransfer, HaftaIci.AddDays(-1)) };

        // 200 gün önce yayınlanmış: 180 güne inince gelir
        Assert.Equal(1, Sec(new[] { Liste("T3", "GB1", sonYayin: HaftaIci.AddDays(-200)) }, gecmis).EsnetmeAdimi);
        // 100 gün önce: 90 güne inince
        Assert.Equal(2, Sec(new[] { Liste("T3", "GB1", sonYayin: HaftaIci.AddDays(-100)) }, gecmis).EsnetmeAdimi);
        // Konusu (Fenerbahçe) dün soruldu: konu kuralı kalkınca; dünkü şablon kuralı hâlâ sürdüğü için T2
        Assert.Equal(3, Sec(new[] { Liste("T2", "36") }, gecmis).EsnetmeAdimi);
        // Dünkü şablon (T1): son adımda
        var son = Sec(new[] { Liste("T1", "141") }, gecmis);
        Assert.Equal(4, son.EsnetmeAdimi);
        Assert.Equal("T1-141", son.Secilen!.Id);
        // Dün yayınlanan liste hiçbir adımda tekrar gelmez
        Assert.Null(Sec(new[] { Liste("T1", "36") }, gecmis).Secilen);
        Assert.Contains(son.Uyarilar, u => u.Contains("esnetildi"));
        // 30 gün önce yayınlanmış: hiçbir adımda gelmez, gece işi canlı hesaba düşer
        var yok = Sec(new[] { Liste("T3", "GB1", sonYayin: HaftaIci.AddDays(-30)) }, gecmis);
        Assert.Null(yok.Secilen);
    }

    [Fact]
    public void Sec_YeniTurlerKapaliyken_Son10VeHocaSecilmez()
    {
        var banka = new[]
        {
            Liste("K7", "141", listeTuru: Son10, cevapTipi: CevapHoca),
            Liste("K9", "TR", listeTuru: Son10, cevapTipi: CevapKulup),
            Liste("S4", "141", eksen: EksenSezon, listeTuru: Son10),
        };

        Assert.Null(Sec(banka).Secilen);
        Assert.NotNull(Sec(banka, yeniTurler: true).Secilen);
    }

    [Fact]
    public void Sec_HaftaIci_KolayYari_HaftaSonu_Hepsi()
    {
        var banka = Enumerable.Range(1, 6).Select(i => Liste("T5", $"0{i}/0{i + 1}", kolaylik: i * 100)).ToList();

        var haftaIci = Enumerable.Range(0, 200).Select(t => Sec(banka, tohum: t).Secilen!.Kolaylik).ToHashSet();
        var haftaSonu = Enumerable.Range(0, 200).Select(t => Sec(banka, hedef: Cumartesi, tohum: t).Secilen!.Kolaylik).ToHashSet();

        Assert.Equal(new HashSet<double?> { 100, 200, 300 }, haftaIci);
        Assert.Equal(6, haftaSonu.Count);
    }

    [Fact]
    public void Sec_EksenAgirlikli_TransferOdulden_Sik()
    {
        var banka = new[] { Liste("T1", "141"), Liste("B1", "2005") };

        var sayilar = Enumerable.Range(0, 2000).Select(t => Sec(banka, tohum: t).Secilen!.Eksen)
            .GroupBy(e => e).ToDictionary(g => g.Key, g => g.Count());

        // transfer 25, odul 15: yaklaşık 1250 / 750
        Assert.InRange(sayilar[EksenTransfer], 1100, 1400);
        Assert.InRange(sayilar[EksenOdul], 600, 900);
    }

    [Fact]
    public void Sec_EksenIcindeSablonlarEsitAgirlikli()
    {
        // T1'in 10 listesi, T3'ün 1 listesi: şablonlar eşit seçilir
        var banka = Enumerable.Range(0, 10).Select(i => Liste("T1", $"k{i}")).Append(Liste("T3", "GB1")).ToList();

        var t3 = Enumerable.Range(0, 1000).Count(t => Sec(banka, tohum: t).Secilen!.Sablon == "T3");

        Assert.InRange(t3, 400, 600);
    }

    [Fact]
    public void SecilebilirSayisi_Onayli_YayinlanmamisVeTuruAcik()
    {
        var banka = new[]
        {
            Liste("T1", "141"), Liste("T1", "36", durum: Top10Banka.Aday), Liste("T1", "114", sonYayin: HaftaIci.AddDays(-10)),
            Liste("T3", "GB1", bitis: HaftaIci.AddDays(-1)), Liste("K7", "141", listeTuru: Son10, cevapTipi: CevapHoca),
            Liste("T5", "18/19"),
        };
        var gecmis = new[] { Gecmis("T5", "18/19", EksenTransfer, HaftaIci.AddDays(-20)) };

        Assert.Equal(1, new Top10BankaSecici().SecilebilirSayisi(HaftaIci, banka, gecmis));
    }

    [Fact]
    public void HaftaSonu_CumartesiPazar()
    {
        Assert.False(HaftaSonu(HaftaIci));
        Assert.True(HaftaSonu(Cumartesi));
        Assert.True(HaftaSonu(Cumartesi.AddDays(1)));
        Assert.False(HaftaSonu(Cumartesi.AddDays(2)));
    }
}

public class Top10UreticilerTests
{
    private static readonly DateTime Bugun = new(2026, 12, 3);

    private sealed class Veri
    {
        public List<Kulup> Kulupler { get; } = new();
        public List<Top10SoruSecici.Transfer> Transferler { get; } = new();
        public Dictionary<string, Top10SoruSecici.OyuncuBilgisi> Oyuncular { get; } = new();
        public List<Top10SoruSecici.BallonDorSatiri> BallonDor { get; } = new();
        private int _no;

        public void Kulup(string tmId, string? lig) => Kulupler.Add(new Kulup { Id = $"k{tmId}", TransfermarktId = tmId, Isim = tmId, Lig = lig });

        public string Oyuncu(string uyruk = "Spain")
        {
            var id = $"o{++_no:000}";
            Oyuncular[id] = new Top10SoruSecici.OyuncuBilgisi($"Oyuncu {_no}", uyruk);
            return id;
        }

        public void Transfer(string oyuncu, string? eski, string? yeni, long bedel, int yil = 2020, string? sezon = null) =>
            Transferler.Add(new Top10SoruSecici.Transfer(oyuncu, eski, yeni, new DateTime(yil, 8, 1),
                sezon ?? $"{yil % 100:00}/{(yil + 1) % 100:00}", bedel));

        public Top10SoruSecici.Veri Hepsi() => new(Kulupler, Transferler, Oyuncular, BallonDor, new Dictionary<string, int>());

        public List<ListeAdayi> Uret(string sablon) =>
            Top10Ureticiler.Hepsi.Single(u => u.Sablon == sablon).Uret(Hepsi(), Bugun).ToList();
    }

    [Fact]
    public void Katalog_29Kulup15Ulke_HepsininBaslikMetniVar()
    {
        Assert.Equal(29, Top10Ureticiler.Kulupler.Distinct().Count());
        Assert.Equal(15, Top10Ureticiler.Ulkeler.Distinct().Count());
        Assert.All(Top10Ureticiler.Kulupler, k => Assert.True(Top10SoruSecici.KulupIyelik.ContainsKey(k), k));
        Assert.All(Top10Ureticiler.Ulkeler, u => Assert.True(Top10SoruSecici.UlkeSifatlari.ContainsKey(u), u));
        Assert.Contains("Morocco", Top10Ureticiler.Ulkeler);
        Assert.Contains("Colombia", Top10Ureticiler.Ulkeler);
        Assert.Equal(new[] { "T1", "T2", "T3", "T4", "T5", "T8", "B1", "S1", "S2", "S3", "S4", "S5", "S6", "S7", "S8", "S9", "P1", "P2", "P3", "P4",
                "K1", "K2", "K3", "K4", "K5", "K6", "K7", "K8", "K9", "K10", "K11", "B2", "B3", "F1", "F2", "F3", "F4", "H1" },
            Top10Ureticiler.Hepsi.Select(u => u.Sablon));
    }

    [Fact]
    public void T1_HerKulupIcinListe_BedelliVe2000Sonrasi_OyuncuBirKezEnYuksekBedelle()
    {
        var v = new Veri();
        var o1 = v.Oyuncu();
        var o2 = v.Oyuncu();
        var o3 = v.Oyuncu();
        v.Transfer(o1, "999", "141", 10_000_000);
        v.Transfer(o1, "998", "141", 30_000_000, yil: 2022);
        v.Transfer(o2, "999", "141", 50_000_000, yil: 1999);  // 2000 öncesi
        v.Transfer(o3, "999", "141", 0);                       // bedelsiz

        var listeler = v.Uret("T1");
        var gs = listeler.Single(l => l.Anahtar == "141");

        Assert.Equal(29, listeler.Count);
        Assert.Equal("Galatasaray'ın en pahalı 10 transferi", gs.Baslik);
        Assert.StartsWith("2000'den bugüne · Aralık 2026", gs.AltBaslik);
        Assert.Equal("30 M€", gs.Kayitlar.Single().DegerMetni);
    }

    [Fact]
    public void T8_LigdenAyrilan_AliciLigDisinda()
    {
        var v = new Veri();
        v.Kulup("141", "TR1");
        v.Kulup("36", "TR1");
        v.Kulup("418", "ES1");
        var disari = v.Oyuncu();
        var ligIci = v.Oyuncu();
        var gelen = v.Oyuncu();
        v.Transfer(disari, "141", "418", 20_000_000);
        v.Transfer(ligIci, "141", "36", 30_000_000);
        v.Transfer(gelen, "418", "141", 40_000_000);

        var tr = v.Uret("T8").Single(l => l.Anahtar == "TR1");

        Assert.Equal("Süper Lig'den ayrılan en pahalı 10 oyuncu", tr.Baslik);
        Assert.Equal(new[] { disari }, tr.Kayitlar.Select(k => k.CevapId));
        Assert.Equal(6, v.Uret("T8").Count);
    }

    [Fact]
    public void T5_SadeceBitenSezonlar_2000den()
    {
        var v = new Veri();
        foreach (var (yil, sezon) in new[] { (1999, "99/00"), (2000, "00/01"), (2025, "25/26"), (2026, "26/27") })
            v.Transfer(v.Oyuncu(), "1", "2", 1_000_000, yil, sezon);

        Assert.Equal(new[] { "00/01", "25/26" }, v.Uret("T5").Select(l => l.Anahtar));
        Assert.Equal(2025, Top10Ureticiler.SonBitenSezonYili(Bugun));
        Assert.Equal(2024, Top10Ureticiler.SonBitenSezonYili(new DateTime(2026, 6, 30)));
        Assert.Equal(2025, Top10Ureticiler.SonBitenSezonYili(new DateTime(2026, 7, 1)));
    }

    [Fact]
    public void B1_2000den_VeritabanindaOlmayanOyuncuRedNedeni_DegerMetni()
    {
        var v = new Veri();
        var oyuncular = Enumerable.Range(0, 10).Select(_ => v.Oyuncu()).ToList();
        for (int i = 0; i < 10; i++)
        {
            v.BallonDor.Add(new Top10SoruSecici.BallonDorSatiri(1999, i + 1, oyuncular[i], 100 - i, null));
            v.BallonDor.Add(new Top10SoruSecici.BallonDorSatiri(2005, i + 1, oyuncular[i], 100 - i, null));
            v.BallonDor.Add(new Top10SoruSecici.BallonDorSatiri(2006, i + 1, i == 3 ? null : oyuncular[i], 100 - i, null));
        }

        var listeler = v.Uret("B1");

        Assert.Equal(new[] { "2005", "2006" }, listeler.Select(l => l.Anahtar));
        Assert.Null(listeler[0].RedNedeni);
        Assert.Equal("100 puan", listeler[0].Kayitlar.First().DegerMetni);
        Assert.NotNull(listeler[1].RedNedeni);
    }
}
