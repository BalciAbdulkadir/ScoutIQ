using ScoutIQ.API.Models;
using ScoutIQ.API.Oyunlar;
using static ScoutIQ.API.Oyunlar.Top10Banka;

namespace ScoutIQ.API.Tests;

// Yasaklı içerik (058_yasakli_icerik.sql, CLAUDE.md madde 7, 5 Aralık 2026 kararı). Her "çıkmaz" testinin yanında,
// süzgeç olmadan aynı verinin gerçekten çıktığını gösteren bir kontrol vardır: test boşuna geçmesin.
public class YasakliIcerikTests
{
    private const string Yasakli = "yasakli-1";
    private static readonly YasakliIcerik Icerik = new(new[] { Yasakli }, new[] { "Israel" }, new[] { "Hakan Şükür" });

    // ---------------- YasakliIcerik ----------------

    [Theory]
    [InlineData("Israel", true)]
    [InlineData("israel", true)]
    [InlineData("Israel U21", true)]
    [InlineData("Türkiye", false)]
    [InlineData("", false)]
    [InlineData(null, false)]
    public void UlkeYasakli_IsimYasakliUlkeyleBaslarsa(string? ulke, bool beklenen) => Assert.Equal(beklenen, Icerik.UlkeYasakli(ulke));

    [Fact]
    public void Suz_OyuncuyaAitButunTablolardaYasakliSatirlariAtar_UyruguBakmaz()
    {
        Assert.Equal(new[] { "a" }, Icerik.Suz(new[] { new Oyuncu { Id = Yasakli }, new Oyuncu { Id = "a" } }).Select(o => o.Id));
        // İsrail uyruklu oyuncu süzülmez: yasakli_ulkeler sadece başlıkları etkiler
        Assert.Single(Icerik.Suz(new[] { new Oyuncu { Id = "israilli", Uyruk = "Israel" } }));
        Assert.Single(Icerik.Suz(new[] { new KariyerGecmisi { OyuncuId = Yasakli }, new KariyerGecmisi { OyuncuId = "a" } }));
        Assert.Single(Icerik.Suz(new[] { new MilliTakimKariyeri { OyuncuId = Yasakli }, new MilliTakimKariyeri { OyuncuId = "a" } }));
        Assert.Single(Icerik.Suz(new[] { new TransferKaydi { OyuncuId = Yasakli }, new TransferKaydi { OyuncuId = "a" } }));
        Assert.Single(Icerik.Suz(new[] { new BallonDorSiralamasi { OyuncuId = Yasakli }, new BallonDorSiralamasi { OyuncuId = null } }));
        Assert.Single(Icerik.Suz(new[] { new SezonIstatistigi { OyuncuId = Yasakli }, new SezonIstatistigi { OyuncuId = "a" } }));
        Assert.Single(Icerik.Suz(new[] { new OyuncuBasarisi { OyuncuId = Yasakli }, new OyuncuBasarisi { OyuncuId = "a" } }));
        Assert.Single(Icerik.Suz(new[] { new OyuncuGuncelDeger { Id = Yasakli }, new OyuncuGuncelDeger { Id = "a" } }));
        // Oyuncuya ait olmayan satırlara dokunulmaz
        Assert.Single(Icerik.Suz(new[] { new Kulup { Id = Yasakli } }));
        Assert.Equal(new HashSet<string> { "a" }, Icerik.Suz(new[] { Yasakli, "a" }));
    }

    [Theory]
    [InlineData("Hakan Şükür", true)]
    [InlineData("Hakan Sukur", true)]
    [InlineData("HAKAN ŞÜKÜR", true)]
    [InlineData("Hakan Çalhanoğlu", false)]
    [InlineData(null, false)]
    public void IsimYasakli_SadelestirilmisIsimle(string? isim, bool beklenen) => Assert.Equal(beklenen, Icerik.IsimYasakli(isim));

    [Fact]
    public void KonuYasakli_MilliTakimKonusuYasakliUlkeyse()
    {
        Assert.True(Icerik.KonuYasakli("T4", "Israel"));
        Assert.True(Icerik.KonuYasakli("K5", "Israel"));
        Assert.True(Icerik.KonuYasakli("S9", "GB1|Israel"));
        Assert.False(Icerik.KonuYasakli("T4", "Spain"));
        Assert.False(Icerik.KonuYasakli("T1", "141"));
    }

    // ---------------- Kesişim ----------------

    // 12 büyük kulüp; her çiftin bir ünlü ortak oyuncusu var. Galatasaray x Fenerbahçe çiftinin tek ortak oyuncusu yasaklı.
    private static (List<Kulup> Kulupler, List<KariyerGecmisi> Kariyer, Dictionary<string, Kademe> Kademeler) KesisimVerisi()
    {
        var kulupler = new[] { "141", "36", "114", "281", "985", "31", "11", "631", "418", "131", "506", "27" }
            .Select(tm => new Kulup { Id = $"kulup-{tm}", TransfermarktId = tm, Isim = tm, Lig = "XX", Kademe = KulupKademeleri.Buyuk })
            .ToList();
        var kariyer = new List<KariyerGecmisi>();
        var kademeler = new Dictionary<string, Kademe>();
        for (int i = 0; i < kulupler.Count; i++)
        {
            for (int j = i + 1; j < kulupler.Count; j++)
            {
                var id = i == 0 && j == 1 ? Yasakli : $"o-{i}-{j}";
                kariyer.Add(new KariyerGecmisi { OyuncuId = id, KulupId = kulupler[i].Id, MacSayisi = 50 });
                kariyer.Add(new KariyerGecmisi { OyuncuId = id, KulupId = kulupler[j].Id, MacSayisi = 50 });
                kademeler[id] = Kademe.Unlu;
            }
        }
        return (kulupler, kariyer, kademeler);
    }

    private static bool GsFb(KesisimSoruSecici.KesisimSorusu s) =>
        new[] { s.KulupA.TransfermarktId, s.KulupB.TransfermarktId }.OrderBy(x => x).SequenceEqual(new[] { "141", "36" });

    [Fact]
    public void Kesisim_TekCevabiYasakliOlanCift_Kurulmaz()
    {
        var (kulupler, kariyer, kademeler) = KesisimVerisi();
        // Gece işi gibi: kariyer ve kademeler yasaklı oyuncudan süzülür (HepsiniOku)
        var suzulmusKariyer = Icerik.Suz(kariyer);
        var suzulmusKademeler = kademeler.Where(k => !Icerik.OyuncuYasakli(k.Key)).ToDictionary(k => k.Key, k => k.Value);

        bool suzgecsizCikti = false;
        for (int tohum = 0; tohum < 60; tohum++)
        {
            foreach (var zorluk in Enum.GetValues<Zorluk>())
            {
                var sorular = new KesisimSoruSecici(new Random(tohum)).Sec(zorluk, kulupler, suzulmusKariyer, suzulmusKademeler).Sorular;
                Assert.NotNull(sorular);
                Assert.DoesNotContain(sorular!, GsFb);
            }
            suzgecsizCikti |= new KesisimSoruSecici(new Random(tohum)).Sec(Zorluk.Kolay, kulupler, kariyer, kademeler).Sorular!.Any(GsFb);
        }
        Assert.True(suzgecsizCikti, "Kontrol: süzgeç olmadan Galatasaray x Fenerbahçe hiç çıkmadı, test bir şey göstermiyor");
    }

    [Fact]
    public void KolayKesisim_YasakliOyuncuHedefOlmaz()
    {
        var (kulupler, kariyer, kademeler) = KesisimVerisi();
        // Yasaklı oyuncu en çok büyük kulüpte oynayan, açık ara en uygun hedef olsun
        foreach (var k in kulupler.Skip(2))
            kariyer.Add(new KariyerGecmisi { OyuncuId = Yasakli, KulupId = k.Id, MacSayisi = 100 });
        var suzulmusKariyer = Icerik.Suz(kariyer);
        var suzulmusKademeler = kademeler.Where(k => !Icerik.OyuncuYasakli(k.Key)).ToDictionary(k => k.Key, k => k.Value);
        var tarih = new DateTime(2026, 12, 10);
        var gecmis = new List<KolayKesisimSecici.Gecmis>();

        bool suzgecsizHedef = false;
        for (int tohum = 0; tohum < 100; tohum++)
        {
            var sonuc = new KolayKesisimSecici(new Random(tohum)).Sec(tarih, kulupler, suzulmusKariyer, suzulmusKademeler, gecmis);
            Assert.NotNull(sonuc.Sorular);
            Assert.DoesNotContain(sonuc.Sorular!, s => s.HedefOyuncuId == Yasakli);
            suzgecsizHedef |= new KolayKesisimSecici(new Random(tohum)).Sec(tarih, kulupler, kariyer, kademeler, gecmis)
                .Sorular?.Any(s => s.HedefOyuncuId == Yasakli) == true;
        }
        Assert.True(suzgecsizHedef, "Kontrol: süzgeç olmadan yasaklı oyuncu hiç hedef olmadı");
    }

    // ---------------- Bonservis ----------------

    [Fact]
    public void Bonservis_YasakliOyuncuSoruOlmaz()
    {
        // Gece işi gibi: pahalı oyuncular (oyuncular tablosu) okunurken yasaklı oyuncu süzülür
        var oyuncular = Enumerable.Range(0, 14)
            .Select(i => new Oyuncu { Id = i == 6 ? Yasakli : $"o{i}", Isim = $"O{i}", ToplamBonservis = (10 + i * 2) * 1_000_000L })
            .ToList();
        List<BonservisSoruSecici.Aday> Adaylar(IEnumerable<Oyuncu> liste) =>
            liste.Select(o => new BonservisSoruSecici.Aday(o.Id, o.Isim, o.ToplamBonservis, Kademe.Unlu)).ToList();

        bool suzgecsizCikti = false;
        for (int tohum = 0; tohum < 40; tohum++)
        {
            var sorular = new BonservisSoruSecici(new Random(tohum)).Sec(Zorluk.Kolay, Adaylar(Icerik.Suz(oyuncular)));
            Assert.NotNull(sorular);
            Assert.DoesNotContain(sorular!, s => s.Sol.Id == Yasakli || s.Sag.Id == Yasakli);
            suzgecsizCikti |= new BonservisSoruSecici(new Random(tohum)).Sec(Zorluk.Kolay, Adaylar(oyuncular))!
                .Any(s => s.Sol.Id == Yasakli || s.Sag.Id == Yasakli);
        }
        Assert.True(suzgecsizCikti, "Kontrol: süzgeç olmadan yasaklı oyuncu hiç soru olmadı");
    }

    // ---------------- Top 10: ortak kontrol (banka doldurma) ----------------

    private static (Dictionary<string, Kademe> Kademeler, Dictionary<string, int> Siralar) Dunya(IEnumerable<string> idler)
    {
        var liste = idler.ToList();
        return (liste.ToDictionary(id => id, _ => Kademe.Unlu), liste.Select((id, i) => (id, i + 1)).ToDictionary(x => x.id, x => x.Item2));
    }

    private static ListeAdayi OnUnlu(string sablon = "T1", string anahtar = "141", string? yasakliYerine = null, string yasakliIsim = "X")
    {
        var kayitlar = Enumerable.Range(0, 11).Select(i => new Kayit($"o{i}", $"Oyuncu {i}", "Spain", 100 - i, i, $"{100 - i} M€")).ToList();
        if (yasakliYerine != null) kayitlar[3] = new Kayit(yasakliYerine, yasakliIsim, "Türkiye", 97, 3, "97 M€");
        return new ListeAdayi(sablon, anahtar, "Başlık", null, kayitlar);
    }

    [Fact]
    public void Top10Kontrol_SatirlarindanBiriYasakliOyuncuysa_RedVeYasakliIcerik()
    {
        var (kademeler, siralar) = Dunya(Enumerable.Range(0, 11).Select(i => $"o{i}").Append(Yasakli));

        // Kontrol: yasak yokken 10 ünlülü liste kendiliğinden onaylı
        Assert.Equal(Onayli, Kontrol(OnUnlu(yasakliYerine: Yasakli), kademeler, siralar).Durum);

        var liste = Kontrol(OnUnlu(yasakliYerine: Yasakli), kademeler, siralar, Icerik);
        Assert.Equal(Red, liste.Durum);
        Assert.Equal(YasakliIcerik.Neden, liste.DurumNedeni);
        // İlk 10'un dışında kalan (11.) yasaklı oyuncu listeyi reddetmez
        Assert.Equal(Onayli, Kontrol(OnUnlu(), kademeler, siralar, Icerik).Durum);
    }

    [Fact]
    public void Top10Kontrol_KonusuYasakliUlkeOlanListe_Red()
    {
        var (kademeler, siralar) = Dunya(Enumerable.Range(0, 11).Select(i => $"o{i}"));

        var liste = Kontrol(OnUnlu("T4", "Israel"), kademeler, siralar, Icerik);

        Assert.Equal(Red, liste.Durum);
        Assert.Equal(YasakliIcerik.Neden, liste.DurumNedeni);
        Assert.Equal(Onayli, Kontrol(OnUnlu("T4", "Spain"), kademeler, siralar, Icerik).Durum);
    }

    [Fact]
    public void Top10Kontrol_CevabiEslesmemisKaynakSatiriYasakliOyuncuIsmindeyse_YasakliIcerikNedeniyleRed()
    {
        var (kademeler, siralar) = Dunya(Enumerable.Range(0, 11).Select(i => $"o{i}"));
        // Kaynaklı liste: satırın cevap_id'si boş, kaynaktaki isim aksansız yazılmış
        var aday = OnUnlu("K4", "141");
        aday.Kayitlar[3] = new Kayit(null, "Hakan Sukur", "Türkiye", 97, 3, "97 gol");

        // Kontrol: yasak yokken aynı liste "cevabı eşleşmeyen satır" diye reddedilir, neden farklı
        Assert.StartsWith("cevabı eşleşmeyen satır", Kontrol(aday, kademeler, siralar).DurumNedeni);

        var liste = Kontrol(aday, kademeler, siralar, Icerik);
        Assert.Equal(Red, liste.Durum);
        Assert.Equal(YasakliIcerik.Neden, liste.DurumNedeni);
    }

    // ---------------- Top 10: bankaya yazım (elle onay ezilmez) ----------------

    private static readonly DateTime Simdi = new(2026, 12, 5, 15, 0, 0, DateTimeKind.Utc);

    private static List<Satir> Satirlar(string? yasakliId = null) =>
        Enumerable.Range(1, 10).Select(i => new Satir(i, i == 4 && yasakliId != null ? yasakliId : $"o{i}", $"Oyuncu {i}", "Spain", "1 M€", null)).ToList();

    private static Top10BankaKaydi ElleOnayli(string anahtar, List<Satir> satirlar, DateTime? yayin = null) => new()
    {
        Id = $"id-{anahtar}", Sablon = "T1", Anahtar = anahtar, Eksen = EksenTransfer, CevapTipi = CevapOyuncu, Baslik = "B",
        AltBaslik = "alt", Satirlar = satirlar, IcerikOzeti = IcerikOzeti(satirlar), Durum = Onayli, DurumNedeni = "elle onay",
        ElleKarar = true, SonYayinTarihi = yayin,
    };

    private static Liste YeniListe(string anahtar, List<Satir> satirlar, string durum = Onayli, string? neden = null) =>
        new("T1", anahtar, EksenTransfer, Sirala, CevapOyuncu, "B", "alt", satirlar, IcerikOzeti(satirlar), 10, 5, durum, neden,
            KaynakVeri, null, null);

    private static List<Top10BankaKaydi> Yaz(IEnumerable<Liste> yeniler, List<Top10BankaKaydi> mevcut, YasakliIcerik? yasakli,
        Dictionary<(string, string), DateTime>? yayinlar = null)
    {
        yayinlar ??= new();
        var kararlar = Birlestir(yeniler, mevcut.Select(m => new Mevcut(m.Id, m.Sablon, m.Anahtar, m.IcerikOzeti, m.Baslik,
            m.AltBaslik, m.SonYayinTarihi, SiraOzeti(m.Satirlar))), Simdi.Date, yayinlar);
        return Top10BankaYazim.Yazilacaklar(kararlar, mevcut, yayinlar, Simdi, () => "yeni", yasakli).Yazilacak;
    }

    [Fact]
    public void Top10Yazim_ElleOnayliListeYasakliSatirliysa_RedOlur_ElleOnayEzmez()
    {
        var satirlar = Satirlar(Yasakli);
        // İçerik değişmedi (Degismedi): yeni kontrol red dese de satıra dokunulmazdı
        Assert.Empty(Yaz(new[] { YeniListe("141", satirlar, Red, YasakliIcerik.Neden) }, new() { ElleOnayli("141", satirlar) }, null));

        var mevcut = new List<Top10BankaKaydi> { ElleOnayli("141", satirlar) };
        var k = Yaz(new[] { YeniListe("141", satirlar, Red, YasakliIcerik.Neden) }, mevcut, Icerik).Single();

        Assert.Equal(Red, k.Durum);
        Assert.Equal(YasakliIcerik.Neden, k.DurumNedeni);
    }

    [Fact]
    public void Top10Yazim_DegeriDegisenElleOnayliYasakliListe_RedOlur()
    {
        var eski = Satirlar(Yasakli);
        var yeni = eski.Select(s => s with { Deger = "2 M€" }).ToList();
        var k = Yaz(new[] { YeniListe("141", yeni, Red, YasakliIcerik.Neden) }, new() { ElleOnayli("141", eski) }, Icerik).Single();

        Assert.Equal(Red, k.Durum);
        Assert.Equal(YasakliIcerik.Neden, k.DurumNedeni);
    }

    [Fact]
    public void Top10Yazim_UreticisiOlmayanVeYakindaYayinlananListe_DeRedOlur()
    {
        var elle = ElleOnayli("elle", Satirlar(Yasakli));
        var korunan = ElleOnayli("korunan", Satirlar(Yasakli), yayin: Simdi.Date.AddDays(-30));
        var temiz = ElleOnayli("temiz", Satirlar());

        var yazilan = Yaz(new[] { YeniListe("korunan", Satirlar()) }, new() { elle, korunan, temiz }, Icerik);

        Assert.Equal(new[] { "id-elle", "id-korunan" }, yazilan.Select(y => y.Id).OrderBy(x => x));
        Assert.All(yazilan, y => Assert.Equal(YasakliIcerik.Neden, y.DurumNedeni));
        Assert.Equal(Onayli, temiz.Durum);
    }

    // ---------------- Top 10: gece seçimi ----------------

    private static Top10BankaSecici.Aday BankaAdayi(string anahtar, bool yasakli) =>
        new($"T1-{anahtar}", "T1", anahtar, EksenTransfer, Sirala, CevapOyuncu, Onayli, 100, null, null, yasakli);

    [Fact]
    public void Top10Secim_OnayliAmaYasakliSatirliListe_Secilmez()
    {
        var hedef = new DateTime(2026, 12, 7);
        var gecmis = Array.Empty<Top10SoruSecici.Gecmis>();

        // Kontrol: yasaklı değilken tek onaylı liste seçilir
        Assert.NotNull(new Top10BankaSecici(new Random(1)).Sec(hedef, new[] { BankaAdayi("141", false) }, gecmis).Secilen);

        Assert.Null(new Top10BankaSecici(new Random(1)).Sec(hedef, new[] { BankaAdayi("141", true) }, gecmis).Secilen);
        for (int tohum = 0; tohum < 20; tohum++)
            Assert.Equal("T1-36", new Top10BankaSecici(new Random(tohum))
                .Sec(hedef, new[] { BankaAdayi("141", true), BankaAdayi("36", false) }, gecmis).Secilen!.Id);
        Assert.Equal(1, new Top10BankaSecici().SecilebilirSayisi(hedef, new[] { BankaAdayi("141", true), BankaAdayi("36", false) }, gecmis));
    }

    [Fact]
    public void Top10Secim_YasakliBankaSatiriniHerGeceKendisiHesaplar()
    {
        // Banka yeniden doldurulmasa da yeni yasaklanan oyuncunun satırı listeyi seçilmez yapar
        Assert.True(Icerik.ListeYasakli("T1", "141", CevapOyuncu, Satirlar(Yasakli)));
        Assert.False(Icerik.ListeYasakli("T1", "141", CevapOyuncu, Satirlar()));
        // Hoca ve kulüp cevaplı listelerde kimlikler oyuncu değildir
        Assert.False(Icerik.ListeYasakli("K7", "141", CevapHoca, Satirlar(Yasakli)));
    }

    // ---------------- Top 10: canlı hesap (bankada soru yoksa) ----------------

    [Fact]
    public void Top10CanliHesap_YasakliSatirliListeUretilmez_SonrakiAdayaGecilir()
    {
        var gs = new Kulup { Id = "kulup-141", TransfermarktId = "141", Isim = "141", Lig = "XX", Kademe = KulupKademeleri.Buyuk };
        var fb = new Kulup { Id = "kulup-36", TransfermarktId = "36", Isim = "36", Lig = "XX", Kademe = KulupKademeleri.Buyuk };
        var disari = new Kulup { Id = "kulup-999", TransfermarktId = "999", Isim = "999", Lig = "XX" };
        var oyuncular = new Dictionary<string, Top10SoruSecici.OyuncuBilgisi>();
        var transferler = new List<Top10SoruSecici.Transfer>();
        var kademeler = new Dictionary<string, Kademe>();
        var siralar = new Dictionary<string, int>();
        void Ekle(string id, Kulup kulup, int i)
        {
            oyuncular[id] = new(id, $"Ulke{i}");
            kademeler[id] = Kademe.Unlu;
            siralar[id] = siralar.Count + 1;
            transferler.Add(new(id, disari.TransfermarktId, kulup.TransfermarktId, new DateTime(2010 + i, 7, 1), $"x{i}", (12 - i) * 1_000_000L));
        }
        // Galatasaray'ın listesinin 3. sırası yasaklı oyuncu; Fenerbahçe'ninki temiz
        for (int i = 0; i < 12; i++) Ekle(i == 2 ? Yasakli : $"gs{i}", gs, i);
        for (int i = 0; i < 12; i++) Ekle($"fb{i}", fb, i);
        var veri = new Top10SoruSecici.Veri(new List<Kulup> { gs, fb, disari }, transferler, oyuncular,
            new List<Top10SoruSecici.BallonDorSatiri>(), siralar);
        var hedef = new DateTime(2026, 12, 7);

        bool suzgecsizGs = false;
        for (int tohum = 0; tohum < 20; tohum++)
        {
            var soru = new Top10SoruSecici(new Random(tohum), yasakli: Icerik)
                .Sec(hedef, veri, kademeler, new List<Top10SoruSecici.Gecmis>()).Soru;
            Assert.NotNull(soru);
            Assert.Equal("36", soru!.Anahtar);
            Assert.DoesNotContain(soru.Satirlar, s => s.OyuncuId == Yasakli);
            suzgecsizGs |= new Top10SoruSecici(new Random(tohum)).Sec(hedef, veri, kademeler, new List<Top10SoruSecici.Gecmis>())
                .Soru!.Anahtar == "141";
        }
        Assert.True(suzgecsizGs, "Kontrol: süzgeç olmadan Galatasaray listesi hiç seçilmedi");
    }
}
