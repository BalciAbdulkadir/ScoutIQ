using ScoutIQ.API.Models;
using ScoutIQ.API.Oyunlar;
using static ScoutIQ.API.Oyunlar.Top10Banka;

namespace ScoutIQ.API.Tests;

// Top 10 forma numarası şablonları F1-F4 (Adım 7b)
public class Top10FormaUreticileriTests
{
    // 3 Aralık 2026: son biten sezon 2025/26
    private static readonly DateTime Bugun = new(2026, 12, 3);
    private const string Gs = "141";

    private sealed class Veri
    {
        public Dictionary<string, Top10SoruSecici.OyuncuBilgisi> Oyuncular { get; } = new();
        public List<Top10SoruSecici.SezonSatiri> Sezonlar { get; } = new();
        public List<Top10SoruSecici.FormaSatiri> Formalar { get; } = new();
        public Dictionary<string, Kademe> Kademeler { get; } = new();
        public Dictionary<string, int> Siralar { get; } = new();
        public bool SezonlarOkundu { get; set; } = true;
        private int _no;

        // Varsayılan: ünlü oyuncu
        public string Oyuncu(Kademe kademe = Kademe.Unlu, string uyruk = "Türkiye")
        {
            var id = $"o{++_no:000}";
            Oyuncular[id] = new Top10SoruSecici.OyuncuBilgisi($"Oyuncu {_no}", uyruk);
            Kademeler[id] = kademe;
            Siralar[id] = _no;
            return id;
        }

        public void Forma(string? oyuncu, int sezon, int numara = 10, string kulup = Gs, string? isim = null) =>
            Formalar.Add(new Top10SoruSecici.FormaSatiri(oyuncu, isim ?? oyuncu ?? "?", sezon, kulup, null, null, numara));

        public void Milli(string? oyuncu, int yil, int numara = 10, string takim = "Brazil", string turnuva = "DK", string? isim = null) =>
            Formalar.Add(new Top10SoruSecici.FormaSatiri(oyuncu, isim ?? oyuncu ?? "?", yil, null, takim, turnuva, numara));

        // Kulübün 2000-2025 her sezonunda kadrosu çekilmiş olsun (verilen sezonlar hariç): 99 numaralı dolgu oyuncusu
        public void Kadro(string kulup = Gs, params int[] haric)
        {
            var dolgu = Oyuncu();
            for (int s = 2000; s <= 2025; s++)
                if (!haric.Contains(s)) Forma(dolgu, s, 99, kulup);
        }

        public void Mac(string oyuncu, int sezon, int mac, string kulup = Gs, string turnuva = "TR1") =>
            Sezonlar.Add(new Top10SoruSecici.SezonSatiri(oyuncu, sezon, kulup, turnuva, mac, 0, 0, mac * 80));

        // 10 farklı oyuncu, 2016-2025 her sezon bir tanesi 10 numara
        public List<string> OnSezonOnOyuncu(int numara = 10, Kademe kademe = Kademe.Unlu)
        {
            var idler = new List<string>();
            for (int s = 2016; s <= 2025; s++)
            {
                var o = Oyuncu(kademe);
                Forma(o, s, numara);
                idler.Add(o);
            }
            return idler;
        }

        public Top10SoruSecici.Veri Hepsi() => new(new List<Kulup>(), new(), Oyuncular, new(), Siralar,
            SezonlarOkundu ? Sezonlar : null, FormaNumaralari: Formalar);

        public List<ListeAdayi> Uret(string sablon) =>
            Top10Ureticiler.Hepsi.Single(u => u.Sablon == sablon).Uret(Hepsi(), Bugun).ToList();

        public ListeAdayi Tek(string sablon, string anahtar) => Uret(sablon).Single(l => l.Anahtar == anahtar);

        public Liste Kontrol(ListeAdayi aday) => Top10Banka.Kontrol(aday, Kademeler, Siralar);
    }

    // ---------------- Katalog ve ayarlar ----------------

    [Fact]
    public void Sablonlar_KaynakEkseni_Son10_TaninirlikAcik_S4Degismedi()
    {
        foreach (var f in new[] { "F1", "F2", "F3", "F4" })
        {
            var a = Ayar(f);
            Assert.Equal(EksenKaynak, a.Eksen);
            Assert.Equal(Son10, a.ListeTuru);
            Assert.Equal(CevapOyuncu, a.CevapTipi);
            Assert.True(a.Son10Taninirlik);
            Assert.False(a.HepAday);
            Assert.False(a.DegerGorunur);
            Assert.Equal(6, a.MinUnlu);
        }
        Assert.False(Ayar("S4").Son10Taninirlik);
        Assert.Equal(10, Top10FormaMetinleri.Numara["F1"]);
        Assert.Equal(7, Top10FormaMetinleri.Numara["F2"]);
        Assert.Equal(10, Top10FormaMetinleri.Numara["F3"]);
        Assert.Equal(7, Top10FormaMetinleri.Numara["F4"]);
    }

    [Fact]
    public void Katalog_19Kulup_12MilliTakim_YildizlilarYok()
    {
        Assert.Equal(19, Top10FormaMetinleri.KulupBulunma.Count);
        Assert.All(Top10FormaMetinleri.KulupBulunma.Keys, k => Assert.Contains(k, Top10Ureticiler.Kulupler));
        foreach (var yildizli in new[] { "405", "762", "368", "1049", "6195", "398", "15", "162", "1041", "449" })
            Assert.DoesNotContain(yildizli, Top10FormaMetinleri.KulupBulunma.Keys);

        Assert.Equal(12, Top10FormaMetinleri.MilliTakimlar.Count);
        Assert.All(Top10FormaMetinleri.MilliTakimlar, u => Assert.Contains(u, Top10Ureticiler.Ulkeler));
        Assert.All(Top10FormaMetinleri.MilliTakimlar, u => Assert.True(Top10FormaMetinleri.UlkeAdi.ContainsKey(u), u));
        foreach (var yildizli in new[] { "Colombia", "Uruguay", "Morocco" })
            Assert.DoesNotContain(yildizli, Top10FormaMetinleri.MilliTakimlar);
    }

    [Fact]
    public void Konular_F1F2Kulup_F3F4Ulke()
    {
        Assert.Equal(new[] { "kulup:141" }, Top10SoruSecici.Konular("F1", "141"));
        Assert.Equal(new[] { "kulup:418" }, Top10SoruSecici.Konular("F2", "418"));
        Assert.Equal(new[] { "ulke:Brazil" }, Top10SoruSecici.Konular("F3", "Brazil"));
        Assert.Equal(new[] { "ulke:Türkiye" }, Top10SoruSecici.Konular("F4", "Türkiye"));
    }

    // ---------------- F1 / F2: dönemler ----------------

    [Fact]
    public void F1_OnDonem_KronolojikEnYeniUstte_Onayli()
    {
        var v = new Veri();
        v.Kadro();
        var idler = v.OnSezonOnOyuncu();

        var aday = v.Tek("F1", Gs);
        Assert.Equal("Galatasaray'da 10 numarayı giyen son 10 oyuncu", aday.Baslik);
        Assert.Contains("2016/17–2025/26", aday.AltBaslik);
        Assert.Contains(Top10FormaMetinleri.DonemAltBasligi, aday.AltBaslik);
        Assert.Null(aday.RedNedeni);
        Assert.Null(aday.AdayNedeni);

        var liste = v.Kontrol(aday);
        Assert.Equal(Onayli, liste.Durum);
        Assert.Equal(Son10, liste.ListeTuru);
        Assert.Equal(EksenKaynak, liste.Eksen);
        Assert.Equal(Enumerable.Range(0, 10).Select(i => idler[9 - i]), liste.Satirlar.Select(s => s.CevapId));
        Assert.Equal("2025–2026", liste.Satirlar[0].SatirIpucu);
        Assert.Equal("2016–2017", liste.Satirlar[9].SatirIpucu);
        Assert.All(liste.Satirlar, s => Assert.Null(s.Deger));
    }

    [Fact]
    public void F1_NumaraBosSezon_Atlanir_DonemBolunmez()
    {
        var v = new Veri();
        v.Kadro();
        var b = v.Oyuncu();
        v.Forma(b, 2010);
        v.Forma(b, 2011);
        v.Forma(b, 2013);  // 2012/13'te kadro çekilmiş ama 10 numara boş
        for (int s = 2014; s <= 2022; s++) v.Forma(v.Oyuncu(), s);

        var liste = v.Kontrol(v.Tek("F1", Gs));
        Assert.Single(liste.Satirlar, s => s.CevapId == b);
        Assert.Equal("2010–2014", liste.Satirlar.Single(s => s.CevapId == b).SatirIpucu);
        Assert.Equal(10, liste.Satirlar.Count);
    }

    [Fact]
    public void F1_AyniOyuncuIkiAyriDonem_IkiSatir()
    {
        var v = new Veri();
        v.Kadro();
        var a = v.Oyuncu();
        v.Forma(a, 2014);
        v.Forma(a, 2015);
        v.Forma(v.Oyuncu(), 2016);
        v.Forma(a, 2017);
        v.Forma(a, 2018);
        for (int s = 2019; s <= 2025; s++) v.Forma(v.Oyuncu(), s);

        var liste = v.Kontrol(v.Tek("F1", Gs));
        var satirlar = liste.Satirlar.Where(s => s.CevapId == a).ToList();
        Assert.Equal(2, satirlar.Count);
        Assert.Equal(new[] { "2017–2019", "2014–2016" }, satirlar.Select(s => s.SatirIpucu));
        Assert.Equal(Onayli, liste.Durum);  // 9 farklı oyuncu, 10 ünlü satır
    }

    [Fact]
    public void F1_SezonOrtasiIkiGiyen_OncekiSahipUzar_YeniGelenUstte()
    {
        var v = new Veri();
        v.Kadro();
        var a = v.Oyuncu();
        var b = v.Oyuncu();
        v.Forma(a, 2017);
        v.Forma(a, 2018);
        v.Forma(b, 2018);  // sezon ortasında B aldı
        v.Forma(b, 2019);
        for (int s = 2020; s <= 2025; s++) v.Forma(v.Oyuncu(), s);
        for (int s = 2015; s <= 2016; s++) v.Forma(v.Oyuncu(), s);

        var liste = v.Kontrol(v.Tek("F1", Gs));
        var ia = liste.Satirlar.FindIndex(s => s.CevapId == a);
        var ib = liste.Satirlar.FindIndex(s => s.CevapId == b);
        Assert.True(ib < ia);
        Assert.Equal("2017–2019", liste.Satirlar[ia].SatirIpucu);
        Assert.Equal("2018–2020", liste.Satirlar[ib].SatirIpucu);
        Assert.Single(liste.Satirlar, s => s.CevapId == a);
    }

    [Fact]
    public void F2_YediNumara()
    {
        var v = new Veri();
        v.Kadro();
        var yediler = v.OnSezonOnOyuncu(numara: 7);
        v.OnSezonOnOyuncu(numara: 10);

        var aday = v.Tek("F2", Gs);
        Assert.Equal("Galatasaray'da 7 numarayı giyen son 10 oyuncu", aday.Baslik);
        Assert.Equal(yediler.OrderBy(x => x), v.Kontrol(aday).Satirlar.Select(s => s.CevapId!).OrderBy(x => x));
    }

    [Fact]
    public void F1_BaslikBulunmaHali()
    {
        var v = new Veri();
        foreach (var kulup in new[] { "418", "27", "506", "631" })
        {
            v.Kadro(kulup);
            for (int s = 2016; s <= 2025; s++) v.Forma(v.Oyuncu(), s, 10, kulup);
        }
        var basliklar = v.Uret("F1").ToDictionary(l => l.Anahtar, l => l.Baslik);
        Assert.Equal("Real Madrid'de 10 numarayı giyen son 10 oyuncu", basliklar["418"]);
        Assert.Equal("Bayern Münih'te 10 numarayı giyen son 10 oyuncu", basliklar["27"]);
        Assert.Equal("Juventus'ta 10 numarayı giyen son 10 oyuncu", basliklar["506"]);
        Assert.Equal("Chelsea'de 10 numarayı giyen son 10 oyuncu", basliklar["631"]);
        Assert.DoesNotContain(Gs, basliklar.Keys);  // verisi olmayan kulüp üretilmez
    }

    // ---------------- F1 / F2: eksik veri, şüpheli, kontroller ----------------

    [Fact]
    public void F1_KadrosuCekilmemisSezon_ListeninSezonlarindaysa_Red()
    {
        var v = new Veri();
        v.Kadro(Gs, 2018);  // 2018/19 kadrosu çekilmemiş
        v.OnSezonOnOyuncu();
        v.Formalar.RemoveAll(f => f.Sezon == 2018);

        var aday = v.Tek("F1", Gs);
        Assert.Equal("forma verisi eksik sezonlar: 2018/19", aday.RedNedeni);
        Assert.Equal(Red, v.Kontrol(aday).Durum);
    }

    [Fact]
    public void F1_KadrosuCekilmemisSezon_ListeninDisindaysa_Sorun()
    {
        var v = new Veri();
        v.Kadro(Gs, 2005);
        v.OnSezonOnOyuncu();

        Assert.Null(v.Tek("F1", Gs).RedNedeni);
    }

    [Fact]
    public void F1_Supheli_5MacliNumarasizOyuncu_AdayKalir()
    {
        var v = new Veri();
        v.Kadro();
        v.OnSezonOnOyuncu();
        var kacak = v.Oyuncu();
        v.Mac(kacak, 2020, 4);
        v.Mac(kacak, 2020, 2, turnuva: "CL");   // toplam 6 maç
        var az = v.Oyuncu();
        v.Mac(az, 2021, 4);                     // 4 maç: sayılmaz
        var eleme = v.Oyuncu();
        v.Mac(eleme, 2022, 5, turnuva: "CLQ");  // eleme turu sayılmaz
        var eski = v.Oyuncu();
        v.Mac(eski, 2010, 30);                  // listenin sezonları dışında

        var aday = v.Tek("F1", Gs);
        Assert.Equal($"sezon ortası numara eksik olabilir: {v.Oyuncular[kacak].Isim}, 2020/21", aday.AdayNedeni);

        var liste = v.Kontrol(aday);
        Assert.Equal(Aday, liste.Durum);
        Assert.Equal($"sezon ortası numara eksik olabilir: {v.Oyuncular[kacak].Isim}, 2020/21", liste.DurumNedeni);
    }

    // 2016-2018 A, 2019 boş, 2020-2021 A, 2022 B, 2023-2025 C; 2006-2015 birer oyuncu (10 dönem dolsun)
    private static (Veri V, string A) SahipliKulup()
    {
        var v = new Veri();
        v.Kadro();
        for (int s = 2006; s <= 2015; s++) v.Forma(v.Oyuncu(), s);
        var a = v.Oyuncu();
        foreach (var s in new[] { 2016, 2017, 2018, 2020, 2021 }) v.Forma(a, s);
        v.Forma(v.Oyuncu(), 2022);
        var c = v.Oyuncu();
        foreach (var s in new[] { 2023, 2024, 2025 }) v.Forma(c, s);
        return (v, a);
    }

    [Fact]
    public void F1_Supheli_NumaraAyniOyuncudayken_SezonOrtasiAyrilanSayilmaz()
    {
        var (v, _) = SahipliKulup();
        // 2017 (A'da), 2021 (2019 boşluğundan sonra yine A) ve 2024 (C'de): el değişmedi
        foreach (var s in new[] { 2017, 2021, 2024 }) v.Mac(v.Oyuncu(), s, 15);

        Assert.Null(v.Tek("F1", Gs).AdayNedeni);
    }

    [Fact]
    public void F1_Supheli_BosVeElDegistirenSezonlarSayilir()
    {
        foreach (var s in new[] { 2019, 2022, 2023 })  // 2019 boş, 2022 A -> B, 2023 B -> C
        {
            var (v, _) = SahipliKulup();
            var kacak = v.Oyuncu();
            v.Mac(kacak, s, 8);
            Assert.Equal($"sezon ortası numara eksik olabilir: {v.Oyuncular[kacak].Isim}, {Top10SezonMetinleri.Sezon(s)}",
                v.Tek("F1", Gs).AdayNedeni);
        }
    }

    [Fact]
    public void F1_Supheli_IkiGiyenliSezonElDegistirmistir()
    {
        var (v, a) = SahipliKulup();
        v.Forma(v.Oyuncu(), 2017);  // 2017'de A'nın yanında ikinci bir 10 numara
        var kacak = v.Oyuncu();
        v.Mac(kacak, 2017, 9);

        Assert.Contains("2017/18", v.Tek("F1", Gs).AdayNedeni);
    }

    [Fact]
    public void F1_NumaraliOyuncu_SupheliSayilmaz()
    {
        var v = new Veri();
        v.Kadro();
        var idler = v.OnSezonOnOyuncu();
        v.Mac(idler[0], 2016, 30);
        var yedek = v.Oyuncu();
        v.Forma(yedek, 2019, 25);
        v.Mac(yedek, 2019, 12);

        Assert.Null(v.Tek("F1", Gs).AdayNedeni);
    }

    [Fact]
    public void F1_CokSupheli_IlkBesiYazilir()
    {
        var v = new Veri();
        v.Kadro();
        v.OnSezonOnOyuncu();
        for (int i = 0; i < 7; i++) v.Mac(v.Oyuncu(), 2024, 10 + i);

        Assert.EndsWith("(+2 daha)", v.Tek("F1", Gs).AdayNedeni);
    }

    [Fact]
    public void F1_SezonIstatistigiYoksa_Uretilmez()
    {
        var v = new Veri { SezonlarOkundu = false };
        v.Kadro();
        v.OnSezonOnOyuncu();

        Assert.Empty(v.Uret("F1"));
        Assert.Empty(v.Uret("F2"));
    }

    [Fact]
    public void F_FormaVerisiYoksa_Uretilmez()
    {
        var v = new Veri();
        var veri = v.Hepsi() with { FormaNumaralari = null };
        foreach (var f in new[] { "F1", "F2", "F3", "F4" })
            Assert.Empty(Top10Ureticiler.Hepsi.Single(u => u.Sablon == f).Uret(veri, Bugun));
    }

    [Fact]
    public void F1_OnDonemdenAz_Red()
    {
        var v = new Veri();
        v.Kadro();
        for (int s = 2017; s <= 2025; s++) v.Forma(v.Oyuncu(), s);

        var liste = v.Kontrol(v.Tek("F1", Gs));
        Assert.Equal(Red, liste.Durum);
        Assert.Equal("9 satır (10 gerekir)", liste.DurumNedeni);
    }

    [Fact]
    public void F1_AltiFarkliOyuncudanAz_Red()
    {
        var v = new Veri();
        v.Kadro();
        var bes = Enumerable.Range(0, 5).Select(_ => v.Oyuncu()).ToList();
        for (int s = 2016; s <= 2025; s++) v.Forma(bes[(s - 2016) % 5], s);

        var liste = v.Kontrol(v.Tek("F1", Gs));
        Assert.Equal(Red, liste.Durum);
        Assert.Equal("5 farklı cevap (en az 6)", liste.DurumNedeni);
    }

    [Fact]
    public void F1_Taninirlik_StandartKural()
    {
        // 5 ünlü: red
        var v = new Veri();
        v.Kadro();
        for (int s = 2016; s <= 2025; s++) v.Forma(v.Oyuncu(s % 2 == 0 ? Kademe.Unlu : Kademe.Diger), s);
        var red = v.Kontrol(v.Tek("F1", Gs));
        Assert.Equal(Red, red.Durum);
        Assert.Equal("5 ünlü (en az 6)", red.DurumNedeni);

        // 7 ünlü + 3 ilk 2000'deki bilinen: aday
        var w = new Veri();
        w.Kadro();
        for (int s = 2016; s <= 2025; s++) w.Forma(w.Oyuncu(s < 2023 ? Kademe.Unlu : Kademe.Bilinen), s);
        var aday = w.Kontrol(w.Tek("F1", Gs));
        Assert.Equal(Aday, aday.Durum);
        Assert.Equal("7 ünlü (kendiliğinden onay için 8)", aday.DurumNedeni);
        Assert.Equal(7, aday.UnluSayisi);
    }

    [Fact]
    public void S4_Son10_TaninirlikUygulanmaz_HepAday()
    {
        var v = new Veri();
        var kayitlar = Enumerable.Range(0, 10)
            .Select(i => new Kayit(v.Oyuncu(Kademe.Diger), $"x{i}", null, 2025 - i, null, "5 gol", $"{2025 - i}"))
            .ToList();
        var liste = v.Kontrol(new ListeAdayi("S4", Gs, "başlık", null, kayitlar));
        Assert.Equal(Aday, liste.Durum);
        Assert.Equal("son 10 listesi elle onaylanır", liste.DurumNedeni);
    }

    [Fact]
    public void F1_EslesmeyenGiyen_Red()
    {
        var v = new Veri();
        v.Kadro();
        for (int s = 2016; s <= 2025; s++)
        {
            if (s == 2020) v.Forma(null, s, isim: "Bilinmeyen Oyuncu");
            else v.Forma(v.Oyuncu(), s);
        }

        var liste = v.Kontrol(v.Tek("F1", Gs));
        Assert.Equal(Red, liste.Durum);
        Assert.Equal("cevabı eşleşmeyen satır: Bilinmeyen Oyuncu", liste.DurumNedeni);
    }

    [Fact]
    public void F1_SurenSezonSayilmaz()
    {
        var v = new Veri();
        v.Kadro();
        v.OnSezonOnOyuncu();
        var yeni = v.Oyuncu();
        v.Forma(yeni, 2026);  // 2026/27 sürüyor

        Assert.DoesNotContain(v.Tek("F1", Gs).Kayitlar, k => k.CevapId == yeni);
    }

    // ---------------- F3 / F4: milli takımlar ----------------

    [Fact]
    public void F3_SonOnFarkliOyuncu_EnSonTurnuvayaGore_IpucuYilAraligi()
    {
        var v = new Veri();
        var messi = v.Oyuncu(uyruk: "Brazil");
        foreach (var y in new[] { 2010, 2014, 2018, 2022 }) v.Milli(messi, y);
        v.Milli(messi, 2021, turnuva: "COPA");
        // 10 eski oyuncu, her biri bir turnuva
        var eskiler = new List<string>();
        int[] yillar = { 2001, 2002, 2004, 2006, 2007, 2011, 2015, 2016, 2019, 2024 };
        foreach (var y in yillar)
        {
            var o = v.Oyuncu(uyruk: "Brazil");
            v.Milli(o, y, turnuva: y % 4 == 2 ? "DK" : "COPA");
            eskiler.Add(o);
        }

        var aday = v.Tek("F3", "Brazil");
        Assert.Equal("Brezilya Milli Takımı'nda 10 numarayı giyen son 10 farklı oyuncu", aday.Baslik);
        Assert.StartsWith("Dünya Kupası ve Copa América kadroları", aday.AltBaslik);
        Assert.Equal(KaynakWikipedia, aday.Kaynak);

        var liste = v.Kontrol(aday);
        Assert.Equal(10, liste.Satirlar.Select(s => s.CevapId).Distinct().Count());
        Assert.Equal(new[] { eskiler[9], messi }, liste.Satirlar.Take(2).Select(s => s.CevapId));
        Assert.Equal("2024", liste.Satirlar[0].SatirIpucu);
        Assert.Equal("2010–2022", liste.Satirlar[1].SatirIpucu);
        Assert.DoesNotContain(liste.Satirlar, s => s.CevapId == eskiler[0]);  // 2001: 11. oyuncu
        Assert.Contains("2002–2024", aday.AltBaslik);
    }

    [Fact]
    public void F3_OnFarkliOyuncuYoksa_ListeUretilmez()
    {
        var v = new Veri();
        var biri = v.Oyuncu();
        for (int y = 2002; y <= 2022; y += 4) v.Milli(biri, y, takim: "Türkiye");
        for (int i = 0; i < 8; i++) v.Milli(v.Oyuncu(), 2004 + i, takim: "Türkiye", turnuva: "EURO");

        Assert.DoesNotContain(v.Uret("F3"), l => l.Anahtar == "Türkiye");
    }

    [Fact]
    public void F4_YediNumara_AvrupaAltBasligi_KulupSatirlariKarismaz()
    {
        var v = new Veri();
        var yediler = new List<string>();
        for (int i = 0; i < 10; i++)
        {
            var o = v.Oyuncu(uyruk: "Portugal");
            v.Milli(o, 2004 + 2 * i, numara: 7, takim: "Portugal", turnuva: i % 2 == 0 ? "EURO" : "DK");
            yediler.Add(o);
        }
        v.Milli(v.Oyuncu(), 2024, numara: 10, takim: "Portugal", turnuva: "EURO");
        v.Kadro();
        v.Forma(v.Oyuncu(), 2025, 7);

        var aday = v.Tek("F4", "Portugal");
        Assert.Equal("Portekiz Milli Takımı'nda 7 numarayı giyen son 10 farklı oyuncu", aday.Baslik);
        Assert.StartsWith("Dünya Kupası ve EURO kadroları", aday.AltBaslik);
        Assert.Equal(yediler.OrderBy(x => x), v.Kontrol(aday).Satirlar.Select(s => s.CevapId!).OrderBy(x => x));
        Assert.DoesNotContain(v.Uret("F3"), l => l.Anahtar == "Portugal");
    }

    [Fact]
    public void F3_EslesmeyenOyuncu_Red()
    {
        var v = new Veri();
        for (int i = 0; i < 9; i++) v.Milli(v.Oyuncu(), 2002 + 2 * i, takim: "France");
        v.Milli(null, 2022, takim: "France", isim: "Kayıp Oyuncu");

        var liste = v.Kontrol(v.Tek("F3", "France"));
        Assert.Equal(Red, liste.Durum);
        Assert.Equal("cevabı eşleşmeyen satır: Kayıp Oyuncu", liste.DurumNedeni);
    }

    [Fact]
    public void BankaSecici_FListeleri_YeniTurlerKapaliykenSecilmez()
    {
        var banka = new[]
        {
            new Top10BankaSecici.Aday("f1", "F1", Gs, EksenKaynak, Son10, CevapOyuncu, Onayli, 100, null, null),
        };
        Assert.Null(new Top10BankaSecici(new Random(1)).Sec(Bugun, banka, Array.Empty<Top10SoruSecici.Gecmis>()).Secilen);
        Assert.Equal("f1", new Top10BankaSecici(new Random(1), yeniTurlerAcik: true)
            .Sec(Bugun, banka, Array.Empty<Top10SoruSecici.Gecmis>()).Secilen!.Id);
    }
}
