using ScoutIQ.API.Models;
using ScoutIQ.API.Oyunlar;
using static ScoutIQ.API.Oyunlar.Top10Banka;

namespace ScoutIQ.API.Tests;

// Top 10 kaynaklı listeler (K1-K11, B2, B3; Adım 5)
public class Top10KaynakUreticileriTests
{
    private static readonly DateTime Bugun = new(2026, 12, 3);
    private static readonly DateTime Cekim = new(2026, 12, 3, 9, 0, 0, DateTimeKind.Utc);
    private const string Url = "https://en.wikipedia.org/wiki/Ornek";

    private sealed class Veri
    {
        public List<Kulup> Kulupler { get; } = new();
        public Dictionary<string, Top10SoruSecici.OyuncuBilgisi> Oyuncular { get; } = new();
        public List<Top10SoruSecici.SezonSatiri>? Sezonlar { get; set; } = new();
        public List<Top10SoruSecici.KaynakListesi> Listeler { get; } = new();
        public Dictionary<string, string> Hocalar { get; } = new();
        public Dictionary<string, Kademe> Kademeler { get; } = new();
        public Dictionary<string, int> Siralar { get; } = new();
        private int _no;

        // sira: bilinirlik sırası (null: sırasız); kademe null: kademesiz (wd: kimlikli oyuncu gibi)
        public string Oyuncu(Kademe? kademe = Kademe.Unlu, int? sira = null, string uyruk = "Türkiye")
        {
            var id = $"o{++_no:000}";
            Oyuncular[id] = new Top10SoruSecici.OyuncuBilgisi($"Oyuncu {_no}", uyruk);
            if (kademe != null) Kademeler[id] = kademe.Value;
            if (sira != null) Siralar[id] = sira.Value;
            else if (kademe != null) Siralar[id] = _no;
            return id;
        }

        public List<string> Oyuncular_(int n, Kademe? kademe = Kademe.Unlu) =>
            Enumerable.Range(0, n).Select(_ => Oyuncu(kademe)).ToList();

        // Değerleri azalan sıralama listesi: 30, 29, ... (maç: 100 + i)
        public void Siralama(string kod, string anahtar, string baslik, IList<string?> idler,
            Func<int, double>? deger = null, Func<int, int?>? mac = null, string durum = "tamam")
        {
            var satirlar = idler.Select((id, i) => new Top10SoruSecici.KaynakSatiri(i + 1, id, $"Kaynak {i + 1}",
                (deger ?? (j => 30 - j))(i), (mac ?? (j => 100 + j))(i), null)).ToList();
            Listeler.Add(new Top10SoruSecici.KaynakListesi(kod, anahtar, baslik, Url, Cekim, durum, satirlar));
        }

        public void Son10(string kod, string anahtar, string baslik, IList<string> idler)
        {
            var satirlar = idler.Select((id, i) => new Top10SoruSecici.KaynakSatiri(i + 1, id, $"Kaynak {i + 1}", null, null,
                $"{2024 - i}–{2025 - i}")).ToList();
            Listeler.Add(new Top10SoruSecici.KaynakListesi(kod, anahtar, baslik, Url, Cekim, "tamam", satirlar));
        }

        public void Sezon(string oyuncu, int sezon, string turnuva, int mac) =>
            Sezonlar!.Add(new Top10SoruSecici.SezonSatiri(oyuncu, sezon, "418", turnuva, mac, 1, 0, 90 * mac));

        public Top10SoruSecici.Veri Hepsi() =>
            new(Kulupler, new(), Oyuncular, new(), Siralar, Sezonlar, null, Listeler, Hocalar);

        public List<ListeAdayi> Uret(string sablon) =>
            Top10Ureticiler.Hepsi.Single(u => u.Sablon == sablon).Uret(Hepsi(), Bugun).ToList();

        public Liste Kontrol(ListeAdayi aday) => Top10Banka.Kontrol(aday, Kademeler, Siralar);

        public Liste TekListe(string sablon) => Kontrol(Uret(sablon).Single());
    }

    // ---------------- Ayarlar ----------------

    [Fact]
    public void Ayarlar_KodlarinHepsiVar_UreticileriKayitli()
    {
        var kodlar = new[] { "K1", "K2", "K3", "K4", "K5", "K6", "K7", "K8", "K9", "K10", "K11", "B2", "B3" };
        Assert.All(kodlar, k => Assert.Equal(k is "B2" or "B3" ? EksenOdul : EksenKaynak, Ayar(k).Eksen));
        Assert.All(kodlar, k => Assert.Single(Top10Ureticiler.Hepsi, u => u.Sablon == k));
        Assert.All(new[] { "K4", "K5", "K6", "K11" }, k =>
        {
            var a = Ayar(k);
            Assert.Equal(5, a.MinUnlu);
            Assert.False(a.IlkBinSarti);
            Assert.True(a.HepAday);
        });
        Assert.Null(Ayar("K5").IkincilOlcut);
        Assert.Null(Ayar("K6").IkincilOlcut);
        Assert.Equal(AzMacaCikanUstte, Ayar("K4").IkincilOlcut);
        Assert.Equal(AzMacaCikanUstte, Ayar("K11").IkincilOlcut);
        Assert.Equal(CevapHoca, Ayar("K7").CevapTipi);
        Assert.Equal(CevapKulup, Ayar("K10").CevapTipi);
        Assert.Equal(Son10, Ayar("K9").ListeTuru);
    }

    [Fact]
    public void MilliTakimlar_KatalogUlkeleriyleAyni_KupalarinIyeligiVar()
    {
        Assert.Equal(Top10Ureticiler.Ulkeler.OrderBy(u => u), Top10KaynakMetinleri.MilliTakimUyrugu.Values.OrderBy(u => u));
        Assert.Equal(new[] { "CDR", "CIT", "DFB", "FAC", "FRC", "TRP" },
            Top10KaynakMetinleri.KupaIyelik.Keys.OrderBy(k => k, StringComparer.Ordinal));
    }

    // kaynakli_listeler.py'nin yazdığı jsonb satırı (fazla alan: kaynak_notu; mac olmayabilir)
    [Fact]
    public void KaynakSatiri_JsonOkunur()
    {
        var json = """
            [{"sira": 10, "cevap_tipi": "oyuncu", "cevap_id": "abc", "kaynak_isim": "Reha Eken", "deger": 68, "ipucu": null,
              "mac": 131, "kaynak_notu": "not"},
             {"sira": 1, "cevap_tipi": "teknik_direktor", "cevap_id": null, "kaynak_isim": "X", "deger": null, "ipucu": "2021–2024"}]
            """;
        var satirlar = System.Text.Json.JsonSerializer.Deserialize<List<Top10KaynakSatiri>>(json)!;
        Assert.Equal(10, satirlar[0].Sira);
        Assert.Equal("abc", satirlar[0].CevapId);
        Assert.Equal(68, satirlar[0].Deger);
        Assert.Equal(131, satirlar[0].Mac);
        Assert.Null(satirlar[1].Mac);
        Assert.Null(satirlar[1].Deger);
        Assert.Equal("2021–2024", satirlar[1].Ipucu);
    }

    [Fact]
    public void Konular_KulupVeMilliTakim()
    {
        Assert.Equal(new[] { "kulup:141" }, Top10SoruSecici.Konular("K4", "141"));
        Assert.Equal(new[] { "kulup:114" }, Top10SoruSecici.Konular("K11", "114"));
        Assert.Equal(new[] { "kulup:36" }, Top10SoruSecici.Konular("K7", "36"));
        Assert.Equal(new[] { "ulke:Brazil" }, Top10SoruSecici.Konular("K5", "Brazil"));
        Assert.Equal(new[] { "ulke:Türkiye" }, Top10SoruSecici.Konular("K8", "Türkiye"));
        Assert.Empty(Top10SoruSecici.Konular("K1", "2023"));
        Assert.Empty(Top10SoruSecici.Konular("K9", "TRP"));
    }

    // ---------------- Üretim ----------------

    [Fact]
    public void Hatali_Liste_Uretilmez()
    {
        var v = new Veri();
        v.Siralama("K4", "141", "Galatasaray", v.Oyuncular_(10));
        v.Siralama("K4", "985", "Manchester United", v.Oyuncular_(10), durum: "hatali");
        var aday = Assert.Single(v.Uret("K4"));
        Assert.Equal("141", aday.Anahtar);
    }

    [Fact]
    public void KaynakListesiYoksa_Uretilmez()
    {
        var v = new Veri();
        v.Siralama("K4", "141", "Galatasaray", v.Oyuncular_(10));
        var veri = v.Hepsi() with { KaynakListeleri = null };
        Assert.Empty(new KaynakUretici("K4").Uret(veri, Bugun));
    }

    [Fact]
    public void Basliklar()
    {
        var v = new Veri();
        var o = v.Oyuncular_(10);
        v.Siralama("K1", "2023", "2023/24", o);
        v.Siralama("K2", "2008", "2008/09", o);
        v.Siralama("K2", "2009", "2009/10", o);
        v.Siralama("K3", "DK2022", "2022 Dünya Kupası", o);
        v.Siralama("K4", "141", "Galatasaray", o);
        v.Siralama("K11", "114", "Beşiktaş", o);
        v.Siralama("K5", "Türkiye", "Türkiye", o);
        v.Siralama("K6", "Brezilya", "Brezilya", o);
        v.Siralama("B2", "2023", "2023", o);
        v.Siralama("B3", "2023", "2023", o);
        v.Son10("K7", "36", "Fenerbahçe", o);
        v.Son10("K8", "Türkiye", "Türkiye", o);
        v.Son10("K9", "TRP", "Türkiye Kupası", o);
        v.Son10("K10", "TRP", "Türkiye Kupası", o);

        ListeAdayi Tek(string s, string a) => v.Uret(s).Single(l => l.Anahtar == a);

        Assert.Equal("2023/24 Şampiyonlar Ligi gol krallığı: ilk 10", Tek("K1", "2023").Baslik);
        Assert.Equal("Eleme turları hariç · Eşitlikte daha az maçta atan üstte", Tek("K1", "2023").AltBaslik);
        Assert.Equal("2008/09 UEFA Kupası gol krallığı: ilk 10", Tek("K2", "2008").Baslik);
        Assert.Equal("2009/10 Avrupa Ligi gol krallığı: ilk 10", Tek("K2", "2009").Baslik);
        Assert.Equal("2022 Dünya Kupası gol krallığı: ilk 10", Tek("K3", "DK2022").Baslik);
        Assert.Equal("Galatasaray tarihinin en golcü 10 oyuncusu", Tek("K4", "141").Baslik);
        Assert.Equal("Bütün resmi maçlar · Eşitlikte daha az maça çıkan üstte", Tek("K4", "141").AltBaslik);
        Assert.Equal("Süper Lig tarihinde Beşiktaş formasıyla en çok gol atan 10 oyuncu", Tek("K11", "114").Baslik);
        Assert.Equal("Sadece Süper Lig maçları · 2025/26 sonuna kadar · Eşitlikte daha az maça çıkan üstte",
            Tek("K11", "114").AltBaslik);
        Assert.Equal("Türkiye Milli Takımı tarihinin en golcü 10 oyuncusu", Tek("K5", "Türkiye").Baslik);
        Assert.Equal("Brezilya Milli Takımı tarihinin en çok maça çıkan 10 oyuncusu", Tek("K6", "Brazil").Baslik);
        Assert.Equal("2023 Kopa Trofesi sıralamasında ilk 10", Tek("B2", "2023").Baslik);
        Assert.Equal("2023 Yashin Trofesi sıralamasında ilk 10", Tek("B3", "2023").Baslik);
        Assert.Equal("Fenerbahçe'nin son 10 teknik direktörü", Tek("K7", "36").Baslik);
        Assert.Equal("Geçici hocalar hariç · Aynı hocanın iki dönemi ayrı satırdır", Tek("K7", "36").AltBaslik);
        Assert.Equal("Türkiye Milli Takımı'nın son 10 teknik direktörü", Tek("K8", "Türkiye").Baslik);
        Assert.Equal("Türkiye Kupası'nın son 10 şampiyonu", Tek("K9", "TRP").Baslik);
        Assert.Equal("Son 5 Türkiye Kupası finali: şampiyonlar ve finalistler", Tek("K10", "TRP").Baslik);
        Assert.All(v.Uret("K4"), l => Assert.Equal(KaynakWikipedia, l.Kaynak));
        Assert.All(v.Uret("K4"), l => Assert.Equal(Url, l.KaynakUrl));
    }

    [Fact]
    public void K11_SonBitenSezon_CekimTarihindenSayilir()
    {
        var v = new Veri();
        var o = v.Oyuncular_(10);
        var satirlar = o.Select((id, i) => new Top10SoruSecici.KaynakSatiri(i + 1, id, "x", 30 - i, 100, null)).ToList();
        v.Listeler.Add(new Top10SoruSecici.KaynakListesi("K11", "449", "Trabzonspor", Url, new DateTime(2026, 6, 20), "tamam", satirlar));
        var aday = Assert.Single(v.Uret("K11"));
        Assert.StartsWith("Sadece Süper Lig maçları · 2024/25 sonuna kadar", aday.AltBaslik);
        Assert.Equal("Süper Lig tarihinde Trabzonspor formasıyla en çok gol atan 10 oyuncu", aday.Baslik);
    }

    [Fact]
    public void DegerMetinleri()
    {
        var v = new Veri();
        var o = v.Oyuncular_(10);
        v.Siralama("K4", "141", "Galatasaray", o, deger: i => 15 - i);
        v.Siralama("K6", "Türkiye", "Türkiye", o, deger: i => 196 - i);
        v.Siralama("B2", "2023", "2023", o, deger: i => 300 - i * 10);
        Assert.Equal("15 gol", v.TekListe("K4").Satirlar[0].Deger);
        Assert.Equal("196 maç", v.TekListe("K6").Satirlar[0].Deger);
        Assert.Equal("300 puan", v.TekListe("B2").Satirlar[0].Deger);
        Assert.True(Ayar("K4").DegerGorunur);
        Assert.False(Ayar("B2").DegerGorunur);
        Assert.False(Ayar("K7").DegerGorunur);
    }

    // ---------------- Eşitlik ----------------

    // K1: 10. ve 11. aynı gol; maç sayısı CL satırlarından (bütün kulüpler toplanır)
    [Fact]
    public void K1_Esitlik_MaclaCozulur()
    {
        var v = new Veri();
        var o = v.Oyuncular_(11);
        v.Siralama("K1", "2023", "2023/24", o, deger: i => i >= 9 ? 5 : 15 - i);
        v.Sezon(o[9], 2023, "CL", 8);
        v.Sezon(o[10], 2023, "CL", 4);
        v.Sezon(o[10], 2023, "CL", 2);  // ikinci kulüp: 6 maç
        v.Sezon(o[10], 2023, "EL", 1);  // başka turnuva sayılmaz
        var liste = v.TekListe("K1");
        // 11 ünlü (8+), ama eşitlik maçla çözüldüğü için elle onay
        Assert.Equal(Aday, liste.Durum);
        Assert.Contains(KaynakUretici.EsitlikAdayNedeni, liste.DurumNedeni);
        Assert.Equal(o[10], liste.Satirlar[9].CevapId);
        Assert.DoesNotContain(liste.Satirlar, s => s.CevapId == o[9]);
    }

    [Fact]
    public void K1_10ve11FarkliGol_KendiligindenOnayli()
    {
        var v = new Veri();
        v.Siralama("K1", "2023", "2023/24", v.Oyuncular_(11));
        var liste = v.TekListe("K1");
        Assert.Equal(Onayli, liste.Durum);
        Assert.Null(liste.DurumNedeni);
    }

    [Fact]
    public void K2_EsitlikMaclaCozulduyse_Aday()
    {
        var v = new Veri();
        var o = v.Oyuncular_(11);
        v.Siralama("K2", "2015", "2015/16", o, deger: i => i >= 9 ? 5 : 15 - i);
        v.Sezon(o[9], 2015, "EL", 8);
        v.Sezon(o[10], 2015, "EL", 6);
        var liste = v.TekListe("K2");
        Assert.Equal(Aday, liste.Durum);
        Assert.Contains(KaynakUretici.EsitlikAdayNedeni, liste.DurumNedeni);
    }

    [Fact]
    public void K1_Esitlik_MacEsitse_Red()
    {
        var v = new Veri();
        var o = v.Oyuncular_(11);
        v.Siralama("K1", "2023", "2023/24", o, deger: i => i >= 9 ? 5 : 15 - i);
        v.Sezon(o[9], 2023, "CL", 6);
        v.Sezon(o[10], 2023, "CL", 6);
        var liste = v.TekListe("K1");
        Assert.Equal(Red, liste.Durum);
        Assert.Equal("10. ile 11. eşit", liste.DurumNedeni);
    }

    [Fact]
    public void K1_Esitlik_MacBilinmiyorsa_Red()
    {
        var v = new Veri();
        var o = v.Oyuncular_(11);
        v.Siralama("K1", "2023", "2023/24", o, deger: i => i >= 9 ? 5 : 15 - i);
        v.Sezon(o[9], 2023, "CL", 6);
        Assert.Equal(Red, v.TekListe("K1").Durum);
    }

    [Fact]
    public void K1K2_SezonVerisiYoksa_Uretilmez()
    {
        var v = new Veri { Sezonlar = null };
        v.Siralama("K1", "2023", "2023/24", v.Oyuncular_(10));
        v.Siralama("K4", "141", "Galatasaray", v.Oyuncular_(10));
        Assert.Empty(v.Uret("K1"));
        Assert.Single(v.Uret("K4"));
    }

    [Fact]
    public void K2_2008UefaKupasi_2009AvrupaLigi_MacTurnuvasi()
    {
        var v = new Veri();
        var o = v.Oyuncular_(11);
        v.Siralama("K2", "2008", "2008/09", o, deger: i => i >= 9 ? 5 : 15 - i);
        v.Siralama("K2", "2009", "2009/10", o, deger: i => i >= 9 ? 5 : 15 - i);
        v.Sezon(o[9], 2008, "UEFA", 8);
        v.Sezon(o[10], 2008, "UEFA", 4);
        v.Sezon(o[9], 2009, "EL", 3);
        v.Sezon(o[10], 2009, "EL", 9);
        v.Sezon(o[10], 2009, "UEFA", 1);  // yanlış turnuva sayılmaz
        var listeler = v.Uret("K2").ToDictionary(l => l.Anahtar, v.Kontrol);
        Assert.Equal(o[10], listeler["2008"].Satirlar[9].CevapId);
        Assert.Equal(o[9], listeler["2009"].Satirlar[9].CevapId);
    }

    [Fact]
    public void K3_Esitlik_Red()
    {
        var v = new Veri();
        var o = v.Oyuncular_(11);
        v.Siralama("K3", "DK2022", "2022 Dünya Kupası", o, deger: i => i >= 9 ? 3 : 8 - i * 0.5);
        Assert.Equal(Red, v.TekListe("K3").Durum);
    }

    // Galatasaray K4 örneği: Reha Eken ile Burak Yılmaz eşit gol, Reha 131 maç, Burak 141 maç
    [Fact]
    public void K4_Esitlik_AzMacaCikanUstte()
    {
        var v = new Veri();
        var o = v.Oyuncular_(11);
        var burak = o[9];
        var reha = o[10];
        v.Siralama("K4", "141", "Galatasaray", o, deger: i => i >= 9 ? 68 : 200 - i * 10, mac: i => i == 9 ? 141 : i == 10 ? 131 : 300);
        var liste = v.TekListe("K4");
        Assert.Equal(Aday, liste.Durum);
        Assert.Equal(reha, liste.Satirlar[9].CevapId);
        Assert.Equal(10, liste.Satirlar[9].Sira);
        Assert.DoesNotContain(liste.Satirlar, s => s.CevapId == burak);
        Assert.Equal("Bütün resmi maçlar · Eşitlikte daha az maça çıkan üstte", liste.AltBaslik);
    }

    [Fact]
    public void K4K11_Esitlik_MacYoksa_Red()
    {
        var v = new Veri();
        var o = v.Oyuncular_(11);
        v.Siralama("K4", "141", "Galatasaray", o, deger: i => i >= 9 ? 68 : 200 - i * 10, mac: i => i == 10 ? null : 100);
        v.Siralama("K11", "114", "Beşiktaş", o, deger: i => i >= 9 ? 68 : 200 - i * 10, mac: _ => null);
        Assert.Equal(Red, v.TekListe("K4").Durum);
        Assert.Equal(Red, v.TekListe("K11").Durum);
    }

    [Fact]
    public void K11_Esitlik_MaclaCozulur()
    {
        var v = new Veri();
        var o = v.Oyuncular_(11);
        v.Siralama("K11", "114", "Beşiktaş", o, deger: i => i >= 9 ? 40 : 100 - i, mac: i => i == 10 ? 90 : 120);
        var liste = v.TekListe("K11");
        Assert.Equal(Aday, liste.Durum);
        Assert.Equal(o[10], liste.Satirlar[9].CevapId);
    }

    [Fact]
    public void K5_Esitlik_Red()
    {
        var v = new Veri();
        var o = v.Oyuncular_(11);
        v.Siralama("K5", "Türkiye", "Türkiye", o, deger: i => i >= 9 ? 20 : 50 - i, mac: i => i == 10 ? 10 : 90);
        Assert.Equal(Red, v.TekListe("K5").Durum);
    }

    [Fact]
    public void B2_PaylasilanSira_Red()
    {
        var v = new Veri();
        var o = v.Oyuncular_(11);
        var satirlar = o.Select((id, i) => new Top10SoruSecici.KaynakSatiri(i >= 9 ? 10 : i + 1, id, "x", null, null, null)).ToList();
        v.Listeler.Add(new Top10SoruSecici.KaynakListesi("B2", "2023", "2023", Url, Cekim, "tamam", satirlar));
        Assert.Equal(Red, v.TekListe("B2").Durum);
    }

    // ---------------- Tanınırlık ----------------

    [Fact]
    public void K4_5Unlu_Aday_4Unlu_Red()
    {
        var v = new Veri();
        v.Siralama("K4", "141", "Galatasaray", v.Oyuncular_(5).Concat(v.Oyuncular_(5, Kademe.Diger)).ToList());
        v.Siralama("K4", "36", "Fenerbahçe", v.Oyuncular_(4).Concat(v.Oyuncular_(6, Kademe.Diger)).ToList());
        var listeler = v.Uret("K4").ToDictionary(l => l.Anahtar, v.Kontrol);
        Assert.Equal(Aday, listeler["141"].Durum);
        Assert.Equal(5, listeler["141"].UnluSayisi);
        Assert.Equal(Red, listeler["36"].Durum);
        Assert.Equal("4 ünlü (en az 5)", listeler["36"].DurumNedeni);
    }

    // 5 ünlü + 3 wd: kimlikli (kademesiz) + 2 bilinirlik sırası 2000'den kötü bilinen oyuncu: aday
    [Fact]
    public void K4_KademesizVeUzakBilinenler_RedDegil()
    {
        var v = new Veri();
        var idler = v.Oyuncular_(5)
            .Concat(v.Oyuncular_(3, kademe: null))
            .Concat(new[] { v.Oyuncu(Kademe.Bilinen, sira: 2500), v.Oyuncu(Kademe.Bilinen, sira: 4000) })
            .ToList();
        v.Siralama("K4", "141", "Galatasaray", idler);
        var liste = v.TekListe("K4");
        Assert.Equal(Aday, liste.Durum);
        Assert.Equal("şablon elle onaylanır", liste.DurumNedeni);
    }

    [Fact]
    public void K1_StandartKural_8Unlu_Onayli_7Unlu_Aday_5Unlu_Red()
    {
        var v = new Veri();
        v.Siralama("K1", "2021", "2021/22", v.Oyuncular_(8).Concat(v.Oyuncular_(2, Kademe.Bilinen)).ToList());
        v.Siralama("K1", "2022", "2022/23", v.Oyuncular_(7).Concat(v.Oyuncular_(3, Kademe.Bilinen)).ToList());
        v.Siralama("K1", "2023", "2023/24", v.Oyuncular_(5).Concat(v.Oyuncular_(5, Kademe.Bilinen)).ToList());
        var listeler = v.Uret("K1").ToDictionary(l => l.Anahtar, v.Kontrol);
        Assert.Equal(Onayli, listeler["2021"].Durum);
        Assert.Equal(Aday, listeler["2022"].Durum);
        Assert.Equal(Red, listeler["2023"].Durum);
    }

    [Fact]
    public void B2_5Unlu_HepAday()
    {
        var v = new Veri();
        v.Siralama("B2", "2023", "2023", v.Oyuncular_(9).Concat(v.Oyuncular_(1, Kademe.Bilinen)).ToList());
        Assert.Equal(Aday, v.TekListe("B2").Durum);
    }

    [Fact]
    public void VeritabanindaOlmayanCevap_IlkOndaysa_Red_OnBirdeyse_Gecer()
    {
        var v = new Veri();
        var o = v.Oyuncular_(10);
        v.Siralama("K4", "141", "Galatasaray", o.Take(9).Append("yok").Append(o[9]).ToList<string?>());
        v.Siralama("K4", "36", "Fenerbahçe", o.Append(null).ToList<string?>());
        var listeler = v.Uret("K4").ToDictionary(l => l.Anahtar, v.Kontrol);
        Assert.Equal(Red, listeler["141"].Durum);
        Assert.StartsWith("cevabı eşleşmeyen satır", listeler["141"].DurumNedeni);
        Assert.Equal(Aday, listeler["36"].Durum);
    }

    // ---------------- Hoca ve kulüp cevaplı listeler ----------------

    [Fact]
    public void K7_SiraVeIpucuKorunur_IsimVeritabanindan()
    {
        var v = new Veri();
        var hocalar = Enumerable.Range(1, 10).Select(i => $"h{i:00}").ToList();
        hocalar[5] = hocalar[1];  // aynı hocanın iki dönemi
        foreach (var h in hocalar.Distinct()) v.Hocalar[h] = $"Hoca {h}";
        v.Son10("K7", "36", "Fenerbahçe", hocalar);
        var liste = v.TekListe("K7");
        Assert.Equal(Aday, liste.Durum);
        Assert.Equal(CevapHoca, liste.CevapTipi);
        Assert.Equal(Son10, liste.ListeTuru);
        Assert.Equal(hocalar, liste.Satirlar.Select(s => s.CevapId));
        Assert.Equal("2024–2025", liste.Satirlar[0].SatirIpucu);
        Assert.Equal("Hoca h01", liste.Satirlar[0].Isim);
        Assert.Null(liste.Satirlar[0].Deger);
    }

    [Fact]
    public void K7_5FarkliHoca_Red()
    {
        var v = new Veri();
        var hocalar = Enumerable.Range(0, 10).Select(i => $"h{i % 5}").ToList();
        v.Son10("K7", "36", "Fenerbahçe", hocalar);
        var liste = v.TekListe("K7");
        Assert.Equal(Red, liste.Durum);
        Assert.Equal("5 farklı cevap (en az 6)", liste.DurumNedeni);
    }

    [Fact]
    public void K10_5FarkliKulup_Aday_SiraKorunur()
    {
        var v = new Veri();
        var kulupler = Enumerable.Range(0, 10).Select(i => $"k{i % 5}").ToList();
        v.Kulupler.Add(new Kulup { Id = "k0", Isim = "Galatasaray" });
        v.Son10("K10", "TRP", "Türkiye Kupası", kulupler);
        var liste = v.TekListe("K10");
        Assert.Equal(Aday, liste.Durum);
        Assert.Equal(kulupler, liste.Satirlar.Select(s => s.CevapId));
        Assert.Equal("Galatasaray", liste.Satirlar[0].Isim);
        Assert.Equal("Kaynak 2", liste.Satirlar[1].Isim);  // tabloda olmayan kulüp: kaynaktaki isim
    }

    // Yeni türler kapalıyken onaylı K7 seçilmez, açıkken seçilir
    [Fact]
    public void K7_YeniTurlerKapaliyken_Secilmez()
    {
        var banka = new[]
        {
            new Top10BankaSecici.Aday("1", "K7", "36", EksenKaynak, Son10, CevapHoca, Onayli, null, null, null),
        };
        var hedef = new DateTime(2026, 12, 10);
        Assert.Null(new Top10BankaSecici(new Random(1)).Sec(hedef, banka, Array.Empty<Top10SoruSecici.Gecmis>()).Secilen);
        Assert.NotNull(new Top10BankaSecici(new Random(1), yeniTurlerAcik: true).Sec(hedef, banka, Array.Empty<Top10SoruSecici.Gecmis>()).Secilen);
    }

    // Galatasaray K4 dün yayınlandıysa Galatasaray T1 bugün seçilmez (konu kuralı)
    [Fact]
    public void K4_KonuKurali_AyniKulupYediGunGelmez()
    {
        var banka = new[]
        {
            new Top10BankaSecici.Aday("1", "T1", "141", EksenTransfer, Sirala, CevapOyuncu, Onayli, 10, null, null),
            new Top10BankaSecici.Aday("2", "T1", "36", EksenTransfer, Sirala, CevapOyuncu, Onayli, 10, null, null),
        };
        var hedef = new DateTime(2026, 12, 10);
        var gecmis = new[] { new Top10SoruSecici.Gecmis("K4", "141", EksenKaynak, hedef.AddDays(-2)) };
        for (int t = 0; t < 20; t++)
            Assert.Equal("2", new Top10BankaSecici(new Random(t)).Sec(hedef, banka, gecmis).Secilen!.Id);
    }
}
