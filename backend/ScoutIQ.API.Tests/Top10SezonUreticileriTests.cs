using ScoutIQ.API.Models;
using ScoutIQ.API.Oyunlar;
using static ScoutIQ.API.Oyunlar.Top10Banka;

namespace ScoutIQ.API.Tests;

// Top 10 sezon (S1-S9) ve piyasa değeri (P1-P4) şablonları (Adım 3)
public class Top10SezonUreticileriTests
{
    // 3 Aralık 2026: son biten sezon 2025/26
    private static readonly DateTime Bugun = new(2026, 12, 3);

    private sealed class Veri
    {
        public List<Kulup> Kulupler { get; } = new();
        public Dictionary<string, Top10SoruSecici.OyuncuBilgisi> Oyuncular { get; } = new();
        public List<Top10SoruSecici.SezonSatiri> Sezonlar { get; } = new();
        public List<Top10SoruSecici.GuncelDeger> Degerler { get; } = new();
        public Dictionary<string, Kademe> Kademeler { get; } = new();
        public Dictionary<string, int> Siralar { get; } = new();
        private int _no;

        // Varsayılan: ünlü oyuncu
        public string Oyuncu(string uyruk = "Spain", Kademe kademe = Kademe.Unlu)
        {
            var id = $"o{++_no:000}";
            Oyuncular[id] = new Top10SoruSecici.OyuncuBilgisi($"Oyuncu {_no}", uyruk);
            Kademeler[id] = kademe;
            Siralar[id] = _no;
            return id;
        }

        public void Satir(string oyuncu, int sezon, string kulup, string turnuva, int mac = 30, int gol = 0, int asist = 0,
            int dakika = 2000) =>
            Sezonlar.Add(new Top10SoruSecici.SezonSatiri(oyuncu, sezon, kulup, turnuva, mac, gol, asist, dakika));

        // Kulübün 2000-2025 her sezonunda bir lig satırı (verilen sezonlar hariç): kulüp-sezon verisi eksik sayılmasın
        public void TamKapsam(string kulup, string lig, params int[] haric)
        {
            var dolgu = Oyuncu();
            for (int s = 2000; s <= 2025; s++)
                if (!haric.Contains(s)) Satir(dolgu, s, kulup, lig, mac: 1, dakika: 1);
        }

        // Değerleri azalan n oyuncu (gol: 30, 29, ...; maçlar eşit değil)
        public List<string> Golculer(int n, int sezon, string kulup, string turnuva, string uyruk = "Spain")
        {
            var idler = new List<string>();
            for (int i = 0; i < n; i++)
            {
                var o = Oyuncu(uyruk);
                Satir(o, sezon, kulup, turnuva, mac: 20 + i, gol: 30 - i, asist: 30 - i, dakika: 3000 - i);
                idler.Add(o);
            }
            return idler;
        }

        public void Deger(string oyuncu, string? kulup, long deger, int kacGunOnce = 1, DateTime? dogum = null) =>
            Degerler.Add(new Top10SoruSecici.GuncelDeger(oyuncu, kulup, deger, Bugun.AddDays(-kacGunOnce).AddHours(10), dogum));

        public Top10SoruSecici.Veri Hepsi() => new(Kulupler, new(), Oyuncular, new(), Siralar, Sezonlar, Degerler);

        public List<ListeAdayi> Uret(string sablon, DateTime? bugun = null) =>
            Top10Ureticiler.Hepsi.Single(u => u.Sablon == sablon).Uret(Hepsi(), bugun ?? Bugun).ToList();

        public ListeAdayi Tek(string sablon, string anahtar, DateTime? bugun = null) =>
            Uret(sablon, bugun).Single(l => l.Anahtar == anahtar);

        public Liste Kontrol(ListeAdayi aday) => Top10Banka.Kontrol(aday, Kademeler, Siralar);
    }

    // ---------------- Katalog ve sabitler ----------------

    [Fact]
    public void Turnuvalar_37Kimlik_ElemeKulvarDegil()
    {
        Assert.Equal(37, Turnuvalar.Hepsi.Count);
        Assert.All(new[] { "CLQ", "ELQ", "ECLQ" }, t => Assert.False(Turnuvalar.Kulvar(t)));
        Assert.True(Turnuvalar.Kulvar("CL"));
        Assert.True(Turnuvalar.Kulvar("IT2"));
        Assert.False(Turnuvalar.Kulvar("XYZ"));
        Assert.True(Turnuvalar.Lig("GB2"));
        Assert.False(Turnuvalar.Lig("FAC"));
    }

    [Fact]
    public void Sablonlar_SEkseniSezon_PEkseniDeger_S4Son10()
    {
        foreach (var s in new[] { "S1", "S2", "S3", "S4", "S5", "S6", "S7", "S8", "S9" })
        {
            Assert.Equal(EksenSezon, Ayar(s).Eksen);
            Assert.True(Ayar(s).DegerGorunur);
        }
        foreach (var p in new[] { "P1", "P2", "P3", "P4" })
        {
            Assert.Equal(EksenDeger, Ayar(p).Eksen);
            Assert.Equal(GencUstte, Ayar(p).IkincilOlcut);
        }
        Assert.Equal(Son10, Ayar("S4").ListeTuru);
        Assert.All(Top10Ureticiler.Kulupler, k => Assert.DoesNotContain("'", Top10SezonMetinleri.KulupAdi(k)));
        Assert.Equal("Bayern Münih", Top10SezonMetinleri.KulupAdi("27"));
    }

    [Fact]
    public void Konular_SVeP_KulupLigUlke()
    {
        Assert.Equal(new[] { "kulup:141" }, Top10SoruSecici.Konular("S3", "141|2005"));
        Assert.Equal(new[] { "kulup:141" }, Top10SoruSecici.Konular("S5", "141"));
        Assert.Equal(new[] { "lig:GB1" }, Top10SoruSecici.Konular("S1", "GB1|2005"));
        Assert.Equal(new[] { "lig:GB1" }, Top10SoruSecici.Konular("S8", "GB1|2020"));
        Assert.Equal(new[] { "lig:GB1", "ulke:Brazil" }, Top10SoruSecici.Konular("S9", "GB1|Brazil"));
        Assert.Equal(new[] { "ulke:Brazil" }, Top10SoruSecici.Konular("P4", "Brazil"));
        Assert.Equal(new[] { "lig:ES1" }, Top10SoruSecici.Konular("P2", "ES1"));
        Assert.Empty(Top10SoruSecici.Konular("P1", DegerUretici.P1Anahtari));
    }

    [Fact]
    public void BankaSecici_S9KonusuUlkeyiDeKapatir()
    {
        var banka = new[]
        {
            new Top10BankaSecici.Aday("p4", "P4", "Brazil", EksenDeger, Sirala, CevapOyuncu, Onayli, 100, null, null),
            new Top10BankaSecici.Aday("t5", "T5", "18/19", EksenTransfer, Sirala, CevapOyuncu, Onayli, 100, null, null),
        };
        var gecmis = new[] { new Top10SoruSecici.Gecmis("S9", "GB1|Brazil", EksenSezon, Bugun.AddDays(-3)) };

        for (int tohum = 0; tohum < 20; tohum++)
            Assert.Equal("t5", new Top10BankaSecici(new Random(tohum)).Sec(Bugun, banka, gecmis).Secilen!.Id);
    }

    // ---------------- Sezon sınırı, süren sezon ----------------

    [Fact]
    public void S1_SezonSiniri_1Temmuzda_YarimSezonSorulmaz()
    {
        var v = new Veri();
        v.Golculer(10, 2025, "985", "GB1");

        Assert.DoesNotContain(v.Uret("S1", new DateTime(2026, 6, 30)), l => l.Anahtar == "GB1|2025");
        Assert.Contains(v.Uret("S1", new DateTime(2026, 7, 1)), l => l.Anahtar == "GB1|2025");
    }

    [Fact]
    public void SurenSezon_S1eDeS5eDeGirmez()
    {
        var v = new Veri();
        v.TamKapsam("985", "GB1");
        var o = v.Oyuncu();
        v.Satir(o, 2025, "985", "GB1", gol: 10);
        v.Satir(o, 2026, "985", "GB1", gol: 7);

        Assert.DoesNotContain(v.Uret("S1"), l => l.Anahtar == "GB1|2026");
        Assert.Equal("10 gol", v.Tek("S5", "985").Kayitlar.Single(k => k.CevapId == o).DegerMetni);
    }

    // ---------------- Lig şablonları ----------------

    [Fact]
    public void S1_AyniLigdeKulupDegistiren_GolleriToplanir()
    {
        var v = new Veri();
        var a = v.Oyuncu();
        var b = v.Oyuncu();
        v.Satir(a, 2010, "985", "GB1", mac: 15, gol: 10);
        v.Satir(a, 2010, "281", "GB1", mac: 15, gol: 8);
        v.Satir(b, 2010, "31", "GB1", gol: 15);

        var liste = v.Tek("S1", "GB1|2010");

        Assert.Equal("2010/11 Premier Lig gol krallığı: ilk 10", liste.Baslik);
        var ilk = liste.Kayitlar.OrderByDescending(k => k.Deger).First();
        Assert.Equal(a, ilk.CevapId);
        Assert.Equal("18 gol", ilk.DegerMetni);
        Assert.Equal(30, ilk.Ikincil);
    }

    [Fact]
    public void S1_IkinciLigVeKupaGolleri_LigSablonunaGirmez()
    {
        var v = new Veri();
        var o = v.Oyuncu();
        v.Satir(o, 2010, "281", "GB1", gol: 5);
        v.Satir(o, 2010, "281", "GB2", gol: 30);
        v.Satir(o, 2010, "281", "FAC", gol: 4);

        Assert.Equal(5, v.Tek("S1", "GB1|2010").Kayitlar.Single().Deger);
        Assert.DoesNotContain(v.Uret("S1"), l => l.Anahtar.StartsWith("GB2"));
    }

    [Fact]
    public void S1_OnIleOnBirEsit_IkincilOlcutleCozulur_AltBaslikTekrarlanmaz()
    {
        var v = new Veri();
        var ilk10 = v.Golculer(10, 2010, "985", "GB1");       // 10.: 21 gol, 29 maç
        var on1 = v.Oyuncu();
        v.Satir(on1, 2010, "31", "GB1", mac: 33, gol: 21);    // aynı gol, daha çok maç

        var liste = v.Kontrol(v.Tek("S1", "GB1|2010"));

        Assert.Equal(Onayli, liste.Durum);
        Assert.Equal(ilk10, liste.Satirlar.Select(s => s.CevapId));
        Assert.Equal($"Sadece lig maçları · {AzMactaUstte}", liste.AltBaslik);
    }

    [Fact]
    public void S1_OnIleOnBirGolVeMactaEsit_Red()
    {
        var v = new Veri();
        v.Golculer(10, 2010, "985", "GB1");                    // 10.: 21 gol, 29 maç
        var on1 = v.Oyuncu();
        v.Satir(on1, 2010, "31", "GB1", mac: 29, gol: 21);

        var liste = v.Kontrol(v.Tek("S1", "GB1|2010"));

        Assert.Equal(Red, liste.Durum);
        Assert.Equal("10. ile 11. eşit", liste.DurumNedeni);
    }

    [Fact]
    public void S2_LigeGoreBaslar_PremierLig2005Yok2006Var()
    {
        var v = new Veri();
        v.Golculer(10, 2005, "985", "GB1");
        v.Golculer(10, 2006, "985", "GB1");
        v.Golculer(10, 2000, "506", "IT1");

        var anahtarlar = v.Uret("S2").Select(l => l.Anahtar).ToList();

        Assert.DoesNotContain("GB1|2005", anahtarlar);
        Assert.Contains("GB1|2006", anahtarlar);
        Assert.Contains("IT1|2000", anahtarlar);
        Assert.Equal("2006/07 Premier Lig'in en çok asist yapan 10 oyuncusu", v.Tek("S2", "GB1|2006").Baslik);
        Assert.Equal("30 asist", v.Tek("S2", "GB1|2006").Kayitlar.First().DegerMetni);
    }

    [Fact]
    public void S8_Donemler_SonDonemSonBitenSezona()
    {
        var v = new Veri();
        var o = v.Oyuncu();
        v.Satir(o, 2009, "985", "GB1", gol: 10);
        v.Satir(o, 2010, "985", "GB1", gol: 20);
        v.Satir(o, 2025, "985", "GB1", gol: 5);

        var gb = v.Uret("S8").Where(l => l.Anahtar.StartsWith("GB1|")).ToList();

        Assert.Equal(new[] { "GB1|2000", "GB1|2010", "GB1|2020" }, gb.Select(l => l.Anahtar));
        Assert.Equal("2000–2010 Premier Lig'in en golcü 10 oyuncusu", gb[0].Baslik);
        Assert.Equal("2020–2026 Premier Lig'in en golcü 10 oyuncusu", gb[2].Baslik);
        Assert.Equal(new double[] { 10, 20, 5 }, gb.Select(l => l.Kayitlar.Single().Deger));
    }

    [Fact]
    public void S9_LiginKendiUlkesiYok_11denAzOyunculuUyrukUretilmez()
    {
        var v = new Veri();
        for (int i = 0; i < 11; i++) v.Satir(v.Oyuncu("Brazil"), 2010, "985", "GB1", mac: 30 + i);
        for (int i = 0; i < 10; i++) v.Satir(v.Oyuncu("France"), 2010, "985", "GB1");
        for (int i = 0; i < 11; i++) v.Satir(v.Oyuncu("England"), 2010, "985", "GB1");

        var gb = v.Uret("S9").Where(l => l.Anahtar.StartsWith("GB1|")).ToList();

        Assert.Equal(new[] { "GB1|Brazil" }, gb.Select(l => l.Anahtar));
        Assert.Equal("Premier Lig'de en çok maça çıkan 10 Brezilyalı oyuncu", gb[0].Baslik);
        Assert.Equal("40 maç", gb[0].Kayitlar.OrderByDescending(k => k.Deger).First().DegerMetni);
    }

    // ---------------- Kulüp şablonları ----------------

    [Fact]
    public void S3_ElemeTuruSayilmaz_KupaVeAvrupaSayilir()
    {
        var v = new Veri();
        var o = v.Oyuncu();
        v.Satir(o, 2010, "985", "GB1", mac: 10);
        v.Satir(o, 2010, "985", "CLQ", mac: 4);
        v.Satir(o, 2010, "985", "CL", mac: 6);
        v.Satir(o, 2010, "985", "FAC", mac: 2);

        var liste = v.Tek("S3", "985|2010");

        Assert.Equal("Manchester United 2010/11: en çok maça çıkan 10 oyuncu", liste.Baslik);
        Assert.Equal("18 maç", liste.Kayitlar.Single().DegerMetni);
        Assert.Equal($"Lig, kupa ve Avrupa maçları · {CokDakikaUstte}", liste.AltBaslik);
    }

    [Fact]
    public void S3_LigSatiriOlmayanSezonUretilmez_IkinciLigdeAltBaslikNotu()
    {
        var v = new Veri();
        var o = v.Oyuncu();
        v.Satir(o, 2001, "281", "FAC", mac: 3);   // Man City 2001/02: lig satırı yok
        v.Satir(o, 2002, "281", "GB1", mac: 30);
        v.Satir(o, 2006, "506", "IT2", mac: 38);  // Juventus 2006/07, Serie B
        v.Satir(o, 2006, "506", "CIT", mac: 2);

        var anahtarlar = v.Uret("S3").Select(l => l.Anahtar).ToList();

        Assert.DoesNotContain("281|2001", anahtarlar);
        Assert.Contains("281|2002", anahtarlar);
        var juve = v.Tek("S3", "506|2006");
        Assert.Equal("40 maç", juve.Kayitlar.Single().DegerMetni);
        Assert.Contains("Kulüp o sezon Serie B'deydi", juve.AltBaslik);
        Assert.DoesNotContain("Serie B", v.Tek("S3", "281|2002").AltBaslik);
    }

    [Fact]
    public void S5_EksikSezonluKulup_AdayGirer_NedendeEksikSezonlar()
    {
        var v = new Veri();
        v.TamKapsam("6195", "IT1", 2004, 2005);
        v.Golculer(10, 2010, "6195", "IT1");

        var aday = v.Tek("S5", "6195");
        var liste = v.Kontrol(aday);

        Assert.Equal("2000'den beri Napoli formasıyla en çok gol atan 10 oyuncu", aday.Baslik);
        Assert.Equal(Top10Banka.Aday, liste.Durum);
        Assert.Contains("2004/05", liste.DurumNedeni);
        Assert.Contains("2005/06", liste.DurumNedeni);
        Assert.Equal(10, liste.UnluSayisi);
    }

    [Fact]
    public void S5S6_TamKapsamliKulup_Onayli()
    {
        var v = new Veri();
        v.TamKapsam("506", "IT1");
        v.Golculer(10, 2010, "506", "IT1");

        Assert.Equal(Onayli, v.Kontrol(v.Tek("S5", "506")).Durum);
        Assert.Null(v.Tek("S6", "506").AdayNedeni);
    }

    [Fact]
    public void S7_SadeceSampiyonlarLigi_ElemeHaric()
    {
        var v = new Veri();
        v.TamKapsam("27", "L1");
        var o = v.Oyuncu();
        v.Satir(o, 2012, "27", "CL", gol: 8);
        v.Satir(o, 2012, "27", "CLQ", gol: 3);
        v.Satir(o, 2012, "27", "L1", gol: 20);
        v.Satir(o, 2008, "27", "UEFA", gol: 5);

        var liste = v.Tek("S7", "27");

        Assert.Equal("2000'den beri Bayern Münih'in Şampiyonlar Ligi'nde en golcü 10 oyuncusu", liste.Baslik);
        Assert.Equal("8 gol", liste.Kayitlar.Single().DegerMetni);
    }

    // S4: son 10 sezonun (2016/17-2025/26) kralları verilen sırayla (en yeni sezon başta)
    private static Veri Son10Kralleri(params string[] krallar)
    {
        var v = new Veri();
        v.TamKapsam("27", "L1");
        var oyuncular = new Dictionary<string, string>();
        for (int i = 0; i < 10; i++)
        {
            var kral = krallar[i];
            if (!oyuncular.TryGetValue(kral, out var id)) oyuncular[kral] = id = v.Oyuncu();
            v.Satir(id, 2025 - i, "27", "L1", mac: 30, gol: 20 + i);
            v.Satir(id, 2025 - i, "27", "CLQ", mac: 2, gol: 40);  // eleme sayılmaz
        }
        return v;
    }

    [Fact]
    public void S4_AyniOyuncuUcSezonKral_5FarkliOyuncu_Red()
    {
        var v = Son10Kralleri("A", "A", "A", "B", "B", "B", "C", "C", "D", "E");

        var liste = v.Kontrol(v.Tek("S4", "27"));

        Assert.Equal(Red, liste.Durum);
        Assert.Equal("5 farklı cevap (en az 6)", liste.DurumNedeni);
    }

    [Fact]
    public void S4_6FarkliOyuncu_Gecer_SatirlarEnYeniSezondanGeriye()
    {
        var v = Son10Kralleri("A", "A", "A", "B", "B", "C", "C", "D", "E", "F");

        var aday = v.Tek("S4", "27");
        var liste = v.Kontrol(aday);

        Assert.Equal(Top10Banka.Aday, liste.Durum);
        Assert.Equal(Son10, liste.ListeTuru);
        Assert.Equal("Bayern Münih'in son 10 sezonda sezonluk en golcüleri", liste.Baslik);
        Assert.Equal("2025/26 · 20 gol", liste.Satirlar[0].SatirIpucu);
        Assert.Equal("2016/17 · 29 gol", liste.Satirlar[9].SatirIpucu);
        Assert.Equal("20 gol", liste.Satirlar[0].Deger);
        Assert.Equal(liste.Satirlar[0].CevapId, liste.Satirlar[2].CevapId);
    }

    [Fact]
    public void S4_SezondaGolVeMacEsit_Red_DahaAzMacliKralOlur()
    {
        var v = Son10Kralleri("A", "B", "C", "D", "E", "F", "G", "H", "I", "J");
        var x = v.Oyuncu();
        v.Satir(x, 2025, "27", "DFB", mac: 30, gol: 20);  // A ile aynı gol ve maç

        Assert.Equal("2025/26 sezonunda gol ve maç eşit", v.Tek("S4", "27").RedNedeni);

        var w = Son10Kralleri("A", "B", "C", "D", "E", "F", "G", "H", "I", "J");
        var y = w.Oyuncu();
        w.Satir(y, 2025, "27", "DFB", mac: 25, gol: 20);  // aynı gol, daha az maç: kral o
        var aday = w.Tek("S4", "27");
        Assert.Null(aday.RedNedeni);
        Assert.Equal(y, aday.Kayitlar.Single(k => k.Deger == 2025).CevapId);
    }

    [Fact]
    public void S4_SonOnSezondaVeriEksik_Red()
    {
        var v = new Veri();
        v.TamKapsam("6195", "IT1", 2020);
        for (int s = 2016; s <= 2025; s++)
            if (s != 2020) v.Satir(v.Oyuncu(), s, "6195", "IT1", gol: 10);
        v.Satir(v.Oyuncu(), 2020, "6195", "CIT", gol: 3);  // sadece kupa: lig satırı yok

        Assert.Equal("veri eksik sezonlar: 2020/21", v.Tek("S4", "6195").RedNedeni);
        Assert.Equal(Red, v.Kontrol(v.Tek("S4", "6195")).Durum);
    }

    // ---------------- P: şu an ----------------

    [Fact]
    public void P_35GunuGecenProfilVeEmekliGirmez()
    {
        var v = new Veri();
        var taze = v.Oyuncu();
        var sinirda = v.Oyuncu();
        var eski = v.Oyuncu();
        var emekli = v.Oyuncu();
        v.Deger(taze, "418", 50_000_000, kacGunOnce: 1);
        v.Deger(sinirda, "418", 40_000_000, kacGunOnce: 35);
        v.Deger(eski, "418", 90_000_000, kacGunOnce: 36);
        v.Deger(emekli, null, 80_000_000);

        var p1 = v.Tek("P1", DegerUretici.P1Anahtari);

        Assert.Equal(new[] { taze, sinirda }, p1.Kayitlar.Select(k => k.CevapId));
        Assert.Equal(Bugun.AddDays(30), p1.GecerlilikBitis);
        Assert.Equal("Şu an dünyanın en değerli 10 oyuncusu", p1.Baslik);
        Assert.Equal($"Transfermarkt piyasa değeri · Aralık 2026 · {GencUstte}", p1.AltBaslik);
        Assert.Equal("50 M€", p1.Kayitlar[0].DegerMetni);
    }

    [Fact]
    public void P1_EsitDegerde_GencUstte()
    {
        var v = new Veri();
        var haaland = v.Oyuncu("Norway");
        var yamal = v.Oyuncu("Spain");
        v.Deger(haaland, "281", 220_000_000, dogum: new DateTime(2000, 7, 21));
        v.Deger(yamal, "131", 220_000_000, dogum: new DateTime(2007, 7, 13));
        for (int i = 0; i < 9; i++) v.Deger(v.Oyuncu(), "418", 100_000_000 - i * 1_000_000);

        var liste = v.Kontrol(v.Tek("P1", DegerUretici.P1Anahtari));

        Assert.Equal(yamal, liste.Satirlar[0].CevapId);
        Assert.Equal(haaland, liste.Satirlar[1].CevapId);
        Assert.Equal("220 M€", liste.Satirlar[0].Deger);
    }

    [Fact]
    public void P1_OnIleOnBirDegerVeDogumdaEsit_Red()
    {
        var v = new Veri();
        for (int i = 0; i < 9; i++) v.Deger(v.Oyuncu(), "418", 100_000_000 - i * 1_000_000);
        var dogum = new DateTime(2001, 1, 1);
        v.Deger(v.Oyuncu(), "418", 50_000_000, dogum: dogum);
        v.Deger(v.Oyuncu(), "418", 50_000_000, dogum: dogum);

        Assert.Equal(Red, v.Kontrol(v.Tek("P1", DegerUretici.P1Anahtari)).Durum);
    }

    [Fact]
    public void P2P3P4_LigKulupUlke()
    {
        var v = new Veri();
        v.Kulupler.Add(new Kulup { Id = "k418", TransfermarktId = "418", Isim = "Real Madrid", Lig = "ES1" });
        v.Kulupler.Add(new Kulup { Id = "k141", TransfermarktId = "141", Isim = "Galatasaray", Lig = "TR1" });
        var a = v.Oyuncu("Brazil");
        var b = v.Oyuncu("Türkiye");
        v.Deger(a, "418", 100_000_000);
        v.Deger(b, "141", 30_000_000);

        Assert.Equal(new[] { a }, v.Tek("P2", "ES1").Kayitlar.Select(k => k.CevapId));
        Assert.Equal("La Liga'nın şu an en değerli 10 oyuncusu", v.Tek("P2", "ES1").Baslik);
        Assert.Equal(new[] { b }, v.Tek("P3", "141").Kayitlar.Select(k => k.CevapId));
        Assert.Equal("Galatasaray kadrosunun şu an en değerli 10 oyuncusu", v.Tek("P3", "141").Baslik);
        Assert.Equal(new[] { a }, v.Tek("P4", "Brazil").Kayitlar.Select(k => k.CevapId));
        Assert.Equal("Şu an en değerli 10 Brezilyalı oyuncu", v.Tek("P4", "Brazil").Baslik);
        Assert.Equal(29, v.Uret("P3").Count);
    }

    [Fact]
    public void VeriYoksa_SVePUretmez()
    {
        var veri = new Top10SoruSecici.Veri(new(), new(), new Dictionary<string, Top10SoruSecici.OyuncuBilgisi>(), new(),
            new Dictionary<string, int>());
        foreach (var u in Top10Ureticiler.Hepsi.Where(u => u.Sablon[0] is 'S' or 'P'))
            Assert.Empty(u.Uret(veri, Bugun));
    }

    [Theory]
    [InlineData(2027, 1, 1, true)]
    [InlineData(2027, 1, 31, true)]
    [InlineData(2027, 2, 1, false)]
    [InlineData(2026, 6, 30, false)]
    [InlineData(2026, 7, 1, true)]
    [InlineData(2026, 9, 1, true)]
    [InlineData(2026, 9, 2, false)]
    public void TransferDonemi_OcakVeTemmuzEylul(int yil, int ay, int gun, bool donem) =>
        Assert.Equal(donem, Top10BankaSecici.TransferDonemi(new DateTime(yil, ay, gun)));

    [Fact]
    public void BankaSecici_OcaktaP3VeP2Secilmez_P1Secilir()
    {
        Top10BankaSecici.Aday A(string sablon, string anahtar) =>
            new($"{sablon}-{anahtar}", sablon, anahtar, EksenDeger, Sirala, CevapOyuncu, Onayli, 100, null, null);
        var ocak = new DateTime(2027, 1, 14);
        var secici = new Top10BankaSecici(new Random(1));
        var gecmis = Array.Empty<Top10SoruSecici.Gecmis>();

        Assert.Null(secici.Sec(ocak, new[] { A("P3", "141"), A("P2", "TR1") }, gecmis).Secilen);
        Assert.Equal(0, secici.SecilebilirSayisi(ocak, new[] { A("P3", "141") }, gecmis));
        Assert.Equal("P1", secici.Sec(ocak, new[] { A("P3", "141"), A("P1", "dunya") }, gecmis).Secilen!.Sablon);
        Assert.Equal("P3", secici.Sec(Bugun, new[] { A("P3", "141") }, gecmis).Secilen!.Sablon);
    }

    // ---------------- Banka yazımı: geçerlilik sonu ----------------

    [Fact]
    public void Doldurma_IcerikAyniPListesi_GecerlilikSonuYenilenir()
    {
        var simdi = new DateTime(2026, 12, 3, 15, 0, 0, DateTimeKind.Utc);
        var yeni = new Liste("P1", "dunya", EksenDeger, Sirala, CevapOyuncu, "Başlık", "alt",
            new List<Satir> { new(1, "o1", "X", "Spain", "1 M€", null) }, "ozet", 10, 100, Onayli, null, KaynakVeri, null,
            Bugun.AddDays(30));
        var mevcut = new Top10BankaKaydi
        {
            Id = "id-p1", Sablon = "P1", Anahtar = "dunya", Eksen = EksenDeger, Baslik = "Başlık", AltBaslik = "alt",
            IcerikOzeti = "ozet", Durum = Onayli, GecerlilikBitis = Bugun.AddDays(-2),
        };
        var kararlar = Birlestir(new[] { yeni },
            new[] { new Mevcut(mevcut.Id, mevcut.Sablon, mevcut.Anahtar, mevcut.IcerikOzeti, mevcut.Baslik, mevcut.AltBaslik, null) },
            Bugun);

        Assert.Equal(Islem.Degismedi, kararlar.Single().Islem);
        var (yazilacak, _) = Top10BankaYazim.Yazilacaklar(kararlar, new[] { mevcut }, new Dictionary<(string, string), DateTime>(),
            simdi, () => "yeni");
        Assert.Equal(Bugun.AddDays(30), yazilacak.Single().GecerlilikBitis);
        Assert.Equal(Onayli, yazilacak.Single().Durum);

        // Geçerlilik sonu aynıysa dokunulmaz
        var (ikinci, _) = Top10BankaYazim.Yazilacaklar(kararlar, new[] { mevcut }, new Dictionary<(string, string), DateTime>(),
            simdi, () => "yeni");
        Assert.Empty(ikinci);
    }

    // ---------------- Banka yazımı: sadece değerler değişince elle onay kalır ----------------

    private static List<Satir> Satirlar(string[] idler, int deger) =>
        idler.Select((id, i) => new Satir(i + 1, id, $"İsim {id}", "Spain", $"{deger - i} M€", null)).ToList();

    private static Liste PListesi(List<Satir> satirlar, string durum = Onayli) =>
        new("P3", "141", EksenDeger, Sirala, CevapOyuncu, "Başlık", "alt", satirlar, IcerikOzeti(satirlar), 7, 100, durum,
            durum == Red ? "10. ile 11. eşit" : "7 ünlü (kendiliğinden onay için 8)", KaynakVeri, null, Bugun.AddDays(30));

    private static (Islem Islem, Top10BankaKaydi? Yazilan) Doldur(List<Satir> eski, Liste yeni, bool elleKarar = true,
        bool siraOzetiVar = true)
    {
        var simdi = new DateTime(2026, 12, 3, 15, 0, 0, DateTimeKind.Utc);
        var m = new Top10BankaKaydi
        {
            Id = "id-p3", Sablon = "P3", Anahtar = "141", Eksen = EksenDeger, Baslik = "Başlık", AltBaslik = "alt",
            Satirlar = eski, IcerikOzeti = IcerikOzeti(eski), Durum = Onayli, DurumNedeni = "elle onay", ElleKarar = elleKarar,
            GecerlilikBitis = Bugun.AddDays(-2),
        };
        var kararlar = Birlestir(new[] { yeni }, new[] { new Mevcut(m.Id, m.Sablon, m.Anahtar, m.IcerikOzeti, m.Baslik, m.AltBaslik,
            null, siraOzetiVar ? SiraOzeti(m.Satirlar) : null) }, Bugun);
        var (yazilacak, _) = Top10BankaYazim.Yazilacaklar(kararlar, new[] { m }, new Dictionary<(string, string), DateTime>(),
            simdi, () => "yeni");
        return (kararlar.Single().Islem, yazilacak.SingleOrDefault());
    }

    private static readonly string[] On = Enumerable.Range(1, 10).Select(i => $"o{i:000}").ToArray();

    [Fact]
    public void Doldurma_SadeceDegerlerDegisti_ElleOnayKalir_YeniDegerlerYazilir()
    {
        var (islem, k) = Doldur(Satirlar(On, 100), PListesi(Satirlar(On, 90), durum: Top10Banka.Aday));

        Assert.Equal(Islem.DegerGuncelle, islem);
        Assert.Equal(Onayli, k!.Durum);
        Assert.True(k.ElleKarar);
        Assert.Equal("elle onay", k.DurumNedeni);
        Assert.Equal("90 M€", k.Satirlar[0].Deger);
        Assert.Equal(IcerikOzeti(Satirlar(On, 90)), k.IcerikOzeti);
        Assert.Equal(Bugun.AddDays(30), k.GecerlilikBitis);
    }

    [Fact]
    public void Doldurma_SadeceDegerlerDegisti_ElleKararYoksa_DurumYenidenHesaplanir()
    {
        var (_, k) = Doldur(Satirlar(On, 100), PListesi(Satirlar(On, 90), durum: Top10Banka.Aday), elleKarar: false);

        Assert.Equal(Top10Banka.Aday, k!.Durum);
        Assert.False(k.ElleKarar);
    }

    [Fact]
    public void Doldurma_SiraDegisti_ElleOnaySilinir()
    {
        var yeniSira = On.Reverse().ToArray();
        var (islem, k) = Doldur(Satirlar(On, 100), PListesi(Satirlar(yeniSira, 100), durum: Top10Banka.Aday));

        Assert.Equal(Islem.Guncelle, islem);
        Assert.False(k!.ElleKarar);
        Assert.Equal(Top10Banka.Aday, k.Durum);
    }

    [Fact]
    public void Doldurma_OyuncuDegisti_ElleOnaySilinir()
    {
        var yeni = On.Take(9).Append("o999").ToArray();
        Assert.Equal(Islem.Guncelle, Doldur(Satirlar(On, 100), PListesi(Satirlar(yeni, 100))).Islem);
    }

    [Fact]
    public void Doldurma_DegerDegistiAmaYeniHaliRed_ElleOnaySilinir()
    {
        var (islem, k) = Doldur(Satirlar(On, 100), PListesi(Satirlar(On, 90), durum: Red));

        Assert.Equal(Islem.Guncelle, islem);
        Assert.Equal(Red, k!.Durum);
        Assert.False(k.ElleKarar);
    }

    [Fact]
    public void Doldurma_SiraOzetiVerilmezse_Guncelle()
    {
        Assert.Equal(Islem.Guncelle, Doldur(Satirlar(On, 100), PListesi(Satirlar(On, 90)), siraOzetiVar: false).Islem);
    }
}
