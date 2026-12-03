using System.Text.Json;
using ScoutIQ.API.Oyunlar;
using static ScoutIQ.API.Oyunlar.Top10Banka;

namespace ScoutIQ.API.Tests;

public class Top10BankaTests
{
    private static readonly DateTime Bugun = new(2026, 12, 3);

    // Kademeleri ve bilinirlik sıraları verilen oyuncularla liste kurar
    private sealed class Dunya
    {
        public Dictionary<string, Kademe> Kademeler { get; } = new();
        public Dictionary<string, int> Siralar { get; } = new();
        private int _no;

        public string Oyuncu(Kademe? kademe = Kademe.Unlu, int? sira = null)
        {
            var id = $"o{++_no:000}";
            if (kademe != null)
            {
                Kademeler[id] = kademe.Value;
                Siralar[id] = sira ?? _no;
            }
            return id;
        }

        // Oyuncular verilen sırayla, değerler azalan (100, 99, ...)
        public ListeAdayi Liste(IEnumerable<string> idler, string sablon = "T1", string anahtar = "141", string? alt = "alt") =>
            new(sablon, anahtar, "Başlık", alt, idler.Select((id, i) =>
                new Kayit(id, $"İsim {id}", "Spain", 100 - i, i, $"{100 - i} M€")).ToList());

        public Liste Kontrol(ListeAdayi aday) => Top10Banka.Kontrol(aday, Kademeler, Siralar);

        // n ünlü + (10 - n) ilk 2000'deki bilinen
        public List<string> Karisik(int unlu, int bilinen = -1)
        {
            if (bilinen < 0) bilinen = 10 - unlu;
            return Enumerable.Range(0, unlu).Select(_ => Oyuncu())
                .Concat(Enumerable.Range(0, bilinen).Select(_ => Oyuncu(Kademe.Bilinen, 500))).ToList();
        }
    }

    // ---------------- Tanınırlık ----------------

    [Theory]
    [InlineData(10, Onayli)]
    [InlineData(8, Onayli)]
    [InlineData(7, Aday)]
    [InlineData(6, Aday)]
    [InlineData(5, Red)]
    public void Kontrol_UnluSayisinaGoreDurum(int unlu, string durum)
    {
        var d = new Dunya();
        var liste = d.Kontrol(d.Liste(d.Karisik(unlu)));

        Assert.Equal(durum, liste.Durum);
        Assert.Equal(unlu, liste.UnluSayisi);
        Assert.Equal(10, liste.Satirlar.Count);
    }

    [Fact]
    public void Kontrol_AltiUnluIkiBilinmeyen_Red()
    {
        var d = new Dunya();
        var idler = d.Karisik(6, 2).Concat(new[] { d.Oyuncu(Kademe.Diger), d.Oyuncu(null) }).ToList();

        var liste = d.Kontrol(d.Liste(idler));

        Assert.Equal(Red, liste.Durum);
        Assert.Contains("bilinmeyen", liste.DurumNedeni);
    }

    [Fact]
    public void Kontrol_AltiUnluVeSirasi2100OlanBilinen_TekBilinmeyenSayilir_IkincisiRed()
    {
        // Sırası 2100 olan bilinen "bilinmeyen" sayılır; kural en fazla 1 bilinmeyene izin verir (3 Aralık 2026 kararı)
        var d = new Dunya();
        var tek = d.Karisik(6, 3).Append(d.Oyuncu(Kademe.Bilinen, 2100)).ToList();
        Assert.Equal(Aday, d.Kontrol(d.Liste(tek)).Durum);

        var iki = d.Karisik(6, 2).Append(d.Oyuncu(Kademe.Bilinen, 2100)).Append(d.Oyuncu(Kademe.Diger)).ToList();
        Assert.Equal(Red, d.Kontrol(d.Liste(iki)).Durum);
    }

    [Theory]
    [InlineData(1201, false)]
    [InlineData(2000, false)]
    [InlineData(2001, true)]
    public void Kontrol_BilinenSirasi_IlkIkiBinSiniri(int sira, bool bilinmeyen)
    {
        // Altı ünlü + üç bilinen + bir diğer: diğer zaten tek bilinmeyen hakkını kullanır. Bilinen ilk 2000 dışındaysa red.
        var d = new Dunya();
        var idler = d.Karisik(6, 2).Append(d.Oyuncu(Kademe.Bilinen, sira)).Append(d.Oyuncu(Kademe.Diger)).ToList();

        Assert.Equal(bilinmeyen ? Red : Aday, d.Kontrol(d.Liste(idler)).Durum);
    }

    [Fact]
    public void Kontrol_IlkBinSartiKapaliSablon_KademesizOyuncuReddettirmez_HepAday()
    {
        // K4: 5 ünlü yeter, kademesiz (wd:) ve 'cevap' kademeli oyuncular sorun değil, hep aday
        var d = new Dunya();
        var idler = d.Karisik(10, 0).Take(5).Concat(Enumerable.Range(0, 5).Select(_ => d.Oyuncu(null))).ToList();
        idler[9] = "wd:Q123";

        var k4 = d.Kontrol(d.Liste(idler, sablon: "K4"));
        Assert.Equal(Aday, k4.Durum);
        Assert.Equal(5, k4.UnluSayisi);

        // Aynı liste T1'de reddedilir
        Assert.Equal(Red, d.Kontrol(d.Liste(idler)).Durum);

        // K4'te on ünlü bile olsa onay elle verilir
        Assert.Equal(Aday, d.Kontrol(d.Liste(d.Karisik(10), sablon: "K4")).Durum);
    }

    [Fact]
    public void Kontrol_DokuzSatir_Red()
    {
        var d = new Dunya();
        var liste = d.Kontrol(d.Liste(d.Karisik(9, 0)));

        Assert.Equal(Red, liste.Durum);
        Assert.Contains("9 satır", liste.DurumNedeni);
    }

    [Fact]
    public void Kontrol_RedNedeniVerilmisListe_Red()
    {
        var d = new Dunya();
        var aday = d.Liste(d.Karisik(10)) with { RedNedeni = "ilk 10'da veritabanında olmayan 1 oyuncu" };

        Assert.Equal(Red, d.Kontrol(aday).Durum);
    }

    [Fact]
    public void Kontrol_KolaylikBilinirlikSirasiOrtalamasi_SirasizBesBin()
    {
        var d = new Dunya();
        var idler = Enumerable.Range(0, 9).Select(_ => d.Oyuncu(Kademe.Unlu, 100)).Append(d.Oyuncu(null)).ToList();

        Assert.Equal((9 * 100 + 5000) / 10.0, d.Kontrol(d.Liste(idler)).Kolaylik);
    }

    // ---------------- Eşitlik ----------------

    private static ListeAdayi OnBirinciEsit(Dunya d, double? onuncuIkincil, double? onBirinciIkincil, string sablon = "T1")
    {
        var idler = d.Karisik(11, 0);
        var kayitlar = idler.Select((id, i) => new Kayit(id, id, "Spain", 100 - i, i, "x")).ToList();
        kayitlar[9] = kayitlar[9] with { Deger = 50, Ikincil = onuncuIkincil };
        kayitlar[10] = kayitlar[10] with { Deger = 50, Ikincil = onBirinciIkincil };
        return new ListeAdayi(sablon, "a", "Başlık", "2000'den bugüne", kayitlar);
    }

    [Fact]
    public void Kontrol_OnuncuVeOnBirinciEsit_IkincilOlcutleCozulur_AltBasligaYazilir()
    {
        var d = new Dunya();
        var liste = d.Kontrol(OnBirinciEsit(d, onuncuIkincil: 1, onBirinciIkincil: 2));

        Assert.Equal(Onayli, liste.Durum);
        Assert.Equal("2000'den bugüne · Eşitlikte eski tarihli transfer üstte", liste.AltBaslik);
    }

    [Fact]
    public void Kontrol_IkincilOlcutSiraDegistirir_EskiTarihliOnuncu()
    {
        // Değerler eşit, 11. sıradaki kaydın tarihi daha eski: o 10. olur
        var d = new Dunya();
        var aday = OnBirinciEsit(d, onuncuIkincil: 5, onBirinciIkincil: 3);

        var liste = d.Kontrol(aday);

        Assert.Equal(Onayli, liste.Durum);
        Assert.Equal(aday.Kayitlar[10].CevapId, liste.Satirlar[9].CevapId);
    }

    [Fact]
    public void Kontrol_IkincilOlcutDeEsit_Red()
    {
        var d = new Dunya();
        var liste = d.Kontrol(OnBirinciEsit(d, 4, 4));

        Assert.Equal(Red, liste.Durum);
        Assert.Equal("10. ile 11. eşit", liste.DurumNedeni);
    }

    [Fact]
    public void Kontrol_IkincilOlcutuOlmayanSablondaEsitlik_Red()
    {
        // Ballon d'Or'da paylaşılan sıra
        var d = new Dunya();
        Assert.Equal(Red, d.Kontrol(OnBirinciEsit(d, null, null, sablon: "B1")).Durum);
    }

    [Fact]
    public void Kontrol_IlkOnIcindekiEsitlikSorunDegil_AltBaslikDegismez()
    {
        var d = new Dunya();
        var idler = d.Karisik(11, 0);
        var kayitlar = idler.Select((id, i) => new Kayit(id, id, "Spain", i < 3 ? 100 : 100 - i, i, "x")).ToList();

        var liste = d.Kontrol(new ListeAdayi("T1", "a", "B", "alt", kayitlar));

        Assert.Equal(Onayli, liste.Durum);
        Assert.Equal("alt", liste.AltBaslik);
    }

    // ---------------- Son 10 ----------------

    private static ListeAdayi Son10Listesi(Dunya d, int farkli, string cevapTipi = CevapOyuncu)
    {
        var idler = Enumerable.Range(0, farkli).Select(_ => d.Oyuncu()).ToList();
        var kayitlar = Enumerable.Range(0, 10).Select(i => new Kayit(idler[i % farkli], "x", null, 10 - i, null, null, $"{2024 - i}")).ToList();
        return new ListeAdayi(ElleSablon, "s", "Son 10", null, kayitlar, ListeTuru: Son10, CevapTipi: cevapTipi);
    }

    [Fact]
    public void Kontrol_Son10_BesFarkliOyuncu_Red_AltiAday()
    {
        var d = new Dunya();
        Assert.Equal(Red, d.Kontrol(Son10Listesi(d, 5)).Durum);
        Assert.Equal(Aday, d.Kontrol(Son10Listesi(d, 6)).Durum);
    }

    [Fact]
    public void Kontrol_Son10_KulupCevapliBesFarkli_Aday()
    {
        var d = new Dunya();
        Assert.Equal(Aday, d.Kontrol(Son10Listesi(d, 5, CevapKulup)).Durum);
        Assert.Equal(Red, d.Kontrol(Son10Listesi(d, 4, CevapKulup)).Durum);
    }

    // ---------------- İçerik özeti ----------------

    [Fact]
    public void IcerikOzeti_BaslikVeIsimGirmez_DegerGirer()
    {
        var a = new List<Satir> { new(1, "o1", "Messi", "Argentina", "100 M€", null) };
        var isimDegisti = new List<Satir> { new(1, "o1", "Lionel Messi", "Argentina", "100 M€", null) };
        var degerDegisti = new List<Satir> { new(1, "o1", "Messi", "Argentina", "101 M€", null) };

        Assert.Equal(IcerikOzeti(a), IcerikOzeti(isimDegisti));
        Assert.NotEqual(IcerikOzeti(a), IcerikOzeti(degerDegisti));
    }

    // ---------------- Birleştirme (--top10-banka-doldur) ----------------

    private static Liste YeniListe(string anahtar, string ozet = "ozet", string baslik = "B", string? alt = "alt") =>
        new("T1", anahtar, EksenTransfer, Sirala, CevapOyuncu, baslik, alt, new List<Satir>(), ozet, 8, 10, Onayli, null,
            KaynakVeri, null, null);

    private static Mevcut MevcutSatir(string anahtar, string ozet = "ozet", DateTime? yayin = null, string baslik = "B", string? alt = "alt") =>
        new($"id-{anahtar}", "T1", anahtar, ozet, baslik, alt, yayin);

    [Fact]
    public void Birlestir_YeniEklenir_AyniDokunulmaz_BaslikDegisirseSadeceBaslik()
    {
        var kararlar = Birlestir(
            new[] { YeniListe("yeni"), YeniListe("ayni"), YeniListe("baslik", alt: "Aralık 2026 itibarıyla") },
            new[] { MevcutSatir("ayni"), MevcutSatir("baslik", alt: "Kasım 2026 itibarıyla") },
            Bugun).ToDictionary(k => k.Liste.Anahtar, k => k.Islem);

        Assert.Equal(Islem.Ekle, kararlar["yeni"]);
        Assert.Equal(Islem.Degismedi, kararlar["ayni"]);
        Assert.Equal(Islem.BaslikGuncelle, kararlar["baslik"]);
    }

    [Fact]
    public void Birlestir_IcerikDegisti_Guncelle_YayinlanmissaKorunur()
    {
        var kararlar = Birlestir(
            new[] { YeniListe("a", "yeni"), YeniListe("b", "yeni"), YeniListe("c", "yeni") },
            new[]
            {
                MevcutSatir("a", "eski"),
                MevcutSatir("b", "eski", yayin: Bugun.AddDays(-(TekrarGunu - 1))),
                MevcutSatir("c", "eski", yayin: Bugun.AddDays(-TekrarGunu)),
            },
            Bugun).ToDictionary(k => k.Liste.Anahtar, k => k.Islem);

        Assert.Equal(Islem.Guncelle, kararlar["a"]);
        Assert.Equal(Islem.Korunan, kararlar["b"]);
        Assert.Equal(Islem.Guncelle, kararlar["c"]);
    }

    [Fact]
    public void Birlestir_GecmistekiYayin_TopOnSorularindan_Sayilir()
    {
        var yayinlar = new Dictionary<(string, string), DateTime> { [("T1", "a")] = Bugun.AddDays(-10) };

        var karar = Birlestir(new[] { YeniListe("a", "yeni") }, new[] { MevcutSatir("a", "eski") }, Bugun, yayinlar).Single();

        Assert.Equal(Islem.Korunan, karar.Islem);
    }

    // ---------------- Satırların JSON'u (satirlar jsonb) ----------------

    [Fact]
    public void Satir_JsonAlanAdlari_VeGeriOkuma()
    {
        var satir = new Satir(1, "o1", "Messi", "Argentina", "100 M€", null);

        var json = JsonSerializer.Serialize(new List<Satir> { satir });
        Assert.Contains("\"cevap_id\":\"o1\"", json);
        Assert.Contains("\"satir_ipucu\":null", json);

        var geri = JsonSerializer.Deserialize<List<Satir>>("[{\"sira\":1,\"cevap_id\":\"o1\",\"isim\":\"Messi\",\"uyruk\":\"Argentina\",\"deger\":\"100 M€\",\"satir_ipucu\":null}]");
        Assert.Equal(satir, geri!.Single());
    }

    [Fact]
    public void Sablonlar_HepsininAyariVar_KonulariDogru()
    {
        foreach (var u in Top10Ureticiler.Hepsi) Assert.True(Sablonlar.ContainsKey(u.Sablon), u.Sablon);
        Assert.False(Sablonlar.ContainsKey("T6"));
        Assert.False(Sablonlar.ContainsKey("T7"));
        Assert.False(Ayar("B1").DegerGorunur);
        Assert.True(Ayar("T8").DegerGorunur);
        Assert.Equal("lig:TR1", Top10SoruSecici.Konu("T8", "TR1"));
        Assert.Equal(EksenOdul, Eksen("ballon_dor"));
        Assert.Equal(EksenTransfer, Eksen("transfer"));
    }
}

public class Top10BankaKaydiSerilestirmeTests
{
    // Supabase istemcisinin kendi ayarlarıyla: kolon adları ve satirlar jsonb'si (sira, cevap_id …) doğru yazılıp okunur
    [Fact]
    public void BankaKaydi_SupabaseAyarlariyla_YazilipOkunur()
    {
        var ayarlar = Supabase.Postgrest.Client.SerializerSettings();
        var kayit = new ScoutIQ.API.Models.Top10BankaKaydi
        {
            Id = "7b0c6c39-6a0e-4a43-9a43-1b2f1b8d1a11",
            Sablon = "T1",
            Anahtar = "141",
            Eksen = EksenTransfer,
            Baslik = "Galatasaray'ın en pahalı 10 transferi",
            Satirlar = new List<Satir> { new(1, "o1", "Osimhen", "Nigeria", "75 M€", null) },
            IcerikOzeti = "ozet",
            Kolaylik = 812.5,
            Durum = Onayli,
            SonYayinTarihi = new DateTime(2026, 12, 4),
        };

        var json = JsonSerializer.Serialize(kayit, ayarlar);

        Assert.Contains("\"satirlar\":[{\"sira\":1,\"cevap_id\":\"o1\",\"isim\":\"Osimhen\"", json);
        Assert.Contains("\"son_yayin_tarihi\":\"2026-12-04", json);
        Assert.Contains("\"elle_karar\":false", json);

        var geri = JsonSerializer.Deserialize<ScoutIQ.API.Models.Top10BankaKaydi>(json, ayarlar)!;
        Assert.Equal(kayit.Satirlar, geri.Satirlar);
        Assert.Equal(kayit.SonYayinTarihi, geri.SonYayinTarihi);
        Assert.Equal(812.5, geri.Kolaylik);
    }
}

public class Top10BankaYazimTests
{
    private static readonly DateTime Simdi = new(2026, 12, 3, 15, 0, 0, DateTimeKind.Utc);
    private static readonly DateTime Bugun = Simdi.Date;

    private static Liste YeniListe(string anahtar, string ozet, string durum = Aday, string? alt = "alt") =>
        new("T1", anahtar, EksenTransfer, Sirala, CevapOyuncu, "Başlık", alt,
            new List<Satir> { new(1, "o1", "X", "Spain", "1 M€", null) }, ozet, 7, 300, durum, "7 ünlü", KaynakVeri, null, null);

    private static ScoutIQ.API.Models.Top10BankaKaydi Bankada(string anahtar, string ozet, DateTime? yayin = null) => new()
    {
        Id = $"id-{anahtar}", Sablon = "T1", Anahtar = anahtar, Eksen = EksenTransfer, Baslik = "Başlık", AltBaslik = "alt",
        IcerikOzeti = ozet, Durum = Onayli, DurumNedeni = "elle onay", ElleKarar = true, SonYayinTarihi = yayin,
    };

    private static (List<ScoutIQ.API.Models.Top10BankaKaydi> Yazilacak, int Isaretlenen) Calistir(
        IEnumerable<Liste> yeniler, List<ScoutIQ.API.Models.Top10BankaKaydi> mevcut, Dictionary<(string, string), DateTime>? yayinlar = null)
    {
        yayinlar ??= new Dictionary<(string, string), DateTime>();
        var kararlar = Birlestir(yeniler, mevcut.Select(m => new Mevcut(m.Id, m.Sablon, m.Anahtar, m.IcerikOzeti, m.Baslik, m.AltBaslik, m.SonYayinTarihi)),
            Bugun, yayinlar);
        int no = 0;
        return Top10BankaYazim.Yazilacaklar(kararlar, mevcut, yayinlar, Simdi, () => $"yeni-{++no}");
    }

    [Fact]
    public void IcerikDegisince_ElleKararSilinir_DurumYenidenHesaplanir()
    {
        var (yazilacak, _) = Calistir(new[] { YeniListe("141", "yeni", durum: Aday) }, new() { Bankada("141", "eski") });

        var k = yazilacak.Single();
        Assert.Equal("id-141", k.Id);
        Assert.False(k.ElleKarar);
        Assert.Equal(Aday, k.Durum);
        Assert.Equal("7 ünlü", k.DurumNedeni);
        Assert.Equal("yeni", k.IcerikOzeti);
        Assert.Equal(Simdi, k.UretimTarihi);
    }

    [Fact]
    public void SadeceBaslikDegisince_ElleKararVeDurumKorunur()
    {
        var (yazilacak, _) = Calistir(new[] { YeniListe("141", "ayni", alt: "Aralık 2026 itibarıyla") }, new() { Bankada("141", "ayni") });

        var k = yazilacak.Single();
        Assert.True(k.ElleKarar);
        Assert.Equal(Onayli, k.Durum);
        Assert.Equal("Aralık 2026 itibarıyla", k.AltBaslik);
    }

    [Fact]
    public void IcerikAyniysa_Yazilmaz_GecmistekiYayinVarsaSadeceTarihIsaretlenir()
    {
        var mevcut = new List<ScoutIQ.API.Models.Top10BankaKaydi> { Bankada("141", "ayni"), Bankada("36", "ayni"), Bankada("ELLE", "x") };
        mevcut[2].Sablon = ElleSablon;
        var yayinlar = new Dictionary<(string, string), DateTime>
        {
            [("T1", "36")] = Bugun.AddDays(-20),
            [(ElleSablon, "ELLE")] = Bugun.AddDays(-5),
        };

        var (yazilacak, isaretlenen) = Calistir(new[] { YeniListe("141", "ayni"), YeniListe("36", "ayni") }, mevcut, yayinlar);

        Assert.Equal(2, isaretlenen);
        Assert.Equal(new[] { "id-36", "id-ELLE" }, yazilacak.Select(y => y.Id).OrderBy(x => x));
        Assert.All(yazilacak, y => Assert.True(y.ElleKarar));
        Assert.Equal(Bugun.AddDays(-20), yazilacak.Single(y => y.Id == "id-36").SonYayinTarihi);
    }

    [Fact]
    public void YeniListe_YeniKimlikle_GecmisYayinIsaretli()
    {
        var yayinlar = new Dictionary<(string, string), DateTime> { [("T1", "141")] = Bugun.AddDays(-3) };

        var (yazilacak, _) = Calistir(new[] { YeniListe("141", "x") }, new(), yayinlar);

        var k = yazilacak.Single();
        Assert.Equal("yeni-1", k.Id);
        Assert.False(k.ElleKarar);
        Assert.Equal(Bugun.AddDays(-3), k.SonYayinTarihi);
    }

    [Fact]
    public void YayinlanmisListeKorunur_IcerikDegisseDeYazilmaz()
    {
        var (yazilacak, _) = Calistir(new[] { YeniListe("141", "yeni") }, new() { Bankada("141", "eski", yayin: Bugun.AddDays(-30)) });

        Assert.Empty(yazilacak);
    }
}
