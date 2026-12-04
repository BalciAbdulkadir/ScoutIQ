using ScoutIQ.API.Models;
using ScoutIQ.API.Oyunlar;
using static ScoutIQ.API.Oyunlar.Top10Banka;

namespace ScoutIQ.API.Tests;

// Top 10 hoca döneminin transferleri (H1; Adım 7c)
public class Top10HocaUreticileriTests
{
    private static readonly DateTime Bugun = new(2026, 12, 5);
    private static readonly DateTime Cekim = new(2026, 12, 5, 9, 0, 0, DateTimeKind.Utc);
    private const string Url = "https://en.wikipedia.org/wiki/List_of_Manchester_United_F.C._managers";
    private const string ManU = "985";
    private const string Hoca = "h-mourinho";
    private static readonly DateTime Bas = new(2016, 5, 27);
    private static readonly DateTime Bit = new(2018, 12, 18);

    private sealed class Veri
    {
        public List<Top10SoruSecici.Transfer> Transferler { get; } = new();
        public Dictionary<string, Top10SoruSecici.OyuncuBilgisi> Oyuncular { get; } = new();
        public List<Top10SoruSecici.KaynakSatiri> Donemler { get; } = new();
        public Dictionary<string, string> Hocalar { get; } = new() { [Hoca] = "José Mourinho" };
        public Dictionary<string, Kademe> Kademeler { get; } = new();
        public Dictionary<string, int> Siralar { get; } = new();
        public string Kulup { get; set; } = ManU;
        public string Durum { get; set; } = "tamam";
        private int _no;

        public string Oyuncu(Kademe kademe = Kademe.Unlu)
        {
            var id = $"o{++_no:000}";
            Oyuncular[id] = new Top10SoruSecici.OyuncuBilgisi($"Oyuncu {_no}", "Portugal");
            Kademeler[id] = kademe;
            Siralar[id] = _no;
            return id;
        }

        // Kulübe gelen transfer; bedel M€
        public string Gelen(DateTime? tarih, long milyon, string? yeni = ManU, string? eski = "999", string? oyuncu = null)
        {
            var id = oyuncu ?? Oyuncu();
            Transferler.Add(new Top10SoruSecici.Transfer(id, eski, yeni, tarih, "16/17", milyon * 1_000_000));
            return id;
        }

        // Dönemin ortasında 10 farklı bedelli transfer (100, 99, ... M€)
        public List<string> OnTransfer(DateTime? gun = null) =>
            Enumerable.Range(0, 10).Select(i => Gelen((gun ?? new DateTime(2017, 7, 10)).AddDays(i), 100 - i)).ToList();

        public void Donem(string? hoca, DateTime? bas, DateTime? bit, string isim = "José Mourinho") =>
            Donemler.Add(new Top10SoruSecici.KaynakSatiri(Donemler.Count + 1, hoca, isim, null, null,
                $"{bas?.Year}–{bit?.Year}", bas, bit));

        public Top10SoruSecici.Veri Hepsi() =>
            new(new List<Kulup>(), Transferler, Oyuncular, new(), Siralar, null, null,
                new List<Top10SoruSecici.KaynakListesi>
                {
                    new(HocaDonemiUretici.Kod, Kulup, "Manchester United", Url, Cekim, Durum, Donemler),
                }, Hocalar);

        public List<ListeAdayi> Uret() =>
            Top10Ureticiler.Hepsi.Single(u => u.Sablon == "H1").Uret(Hepsi(), Bugun).ToList();

        public Liste TekListe() => Top10Banka.Kontrol(Uret().Single(), Kademeler, Siralar);
    }

    // ---------------- Ayar ----------------

    [Fact]
    public void Ayar_TransferEkseni_StandartKural_KonusuKulup()
    {
        var a = Ayar("H1");
        Assert.Equal(EksenTransfer, a.Eksen);
        Assert.Equal(Sirala, a.ListeTuru);
        Assert.Equal(CevapOyuncu, a.CevapTipi);
        Assert.Equal(6, a.MinUnlu);
        Assert.True(a.IlkBinSarti);
        Assert.False(a.HepAday);
        Assert.True(a.DegerGorunur);
        Assert.Equal("Eşitlikte eski tarihli transfer üstte", a.IkincilOlcut);
        Assert.Single(Top10Ureticiler.Hepsi, u => u.Sablon == "H1");
        Assert.Equal(new[] { "kulup:985" }, Top10SoruSecici.Konular("H1", "985|h-mourinho|2016"));
    }

    [Fact]
    public void Tarih_SadeceTamIsoTarih()
    {
        Assert.Equal(new DateTime(2016, 5, 31), HocaDonemiUretici.Tarih("2016-05-31"));
        Assert.Null(HocaDonemiUretici.Tarih(null));
        Assert.Null(HocaDonemiUretici.Tarih("2016"));
        Assert.Null(HocaDonemiUretici.Tarih("2016-05"));
    }

    // ---------------- Liste ----------------

    [Fact]
    public void Liste_BaslikYillar_AltBaslikTarihler_Anahtar_Onayli()
    {
        var v = new Veri();
        var idler = v.OnTransfer();
        v.Donem(Hoca, Bas, Bit);

        var aday = v.Uret().Single();
        Assert.Equal("985|h-mourinho|2016", aday.Anahtar);
        Assert.Equal("José Mourinho döneminde Manchester United'ın en pahalı 10 transferi (2016–2018)", aday.Baslik);
        Assert.Equal("Kulübe gelen bedelli transferler · 27 Mayıs 2016 – 18 Aralık 2018", aday.AltBaslik);
        Assert.Equal(KaynakWikipedia, aday.Kaynak);
        Assert.Equal(Url, aday.KaynakUrl);

        var liste = v.TekListe();
        Assert.Equal(Onayli, liste.Durum);
        Assert.Equal(idler, liste.Satirlar.Select(s => s.CevapId));
        Assert.Equal("100 M€", liste.Satirlar[0].Deger);
    }

    [Fact]
    public void DonemSiniri_BaslangicVeBitisGunuDahil_OncesiVeSonrasiSayilmaz()
    {
        var v = new Veri();
        v.OnTransfer();  // 100 … 91 M€, dönemin ortasında
        var baslangicGunu = v.Gelen(Bas, 300);
        var bitisGunu = v.Gelen(Bit, 250);
        var oncekiGun = v.Gelen(Bas.AddDays(-1), 400);
        var sonrakiGun = v.Gelen(Bit.AddDays(1), 350);
        v.Donem(Hoca, Bas, Bit);

        var idler = v.TekListe().Satirlar.Select(s => s.CevapId).ToList();
        Assert.Equal(baslangicGunu, idler[0]);
        Assert.Equal(bitisGunu, idler[1]);
        Assert.DoesNotContain(oncekiGun, idler);
        Assert.DoesNotContain(sonrakiGun, idler);
    }

    [Fact]
    public void SezonOrtasiGelenHoca_OncekiYazDonemiSayilmaz()
    {
        var v = new Veri();
        var bas = new DateTime(2016, 10, 15);
        var yazTransferi = v.Gelen(new DateTime(2016, 8, 9), 105);  // hoca gelmeden önceki yaz
        var idler = v.OnTransfer(new DateTime(2017, 1, 10));
        v.Donem(Hoca, bas, Bit);

        var liste = v.TekListe();
        Assert.DoesNotContain(yazTransferi, liste.Satirlar.Select(s => s.CevapId));
        Assert.Equal(idler, liste.Satirlar.Select(s => s.CevapId));
    }

    [Fact]
    public void SadeceKulubeGelenBedelliTarihliTransferler()
    {
        var v = new Veri();
        v.OnTransfer();
        var gun = new DateTime(2017, 1, 20);
        var bedelsiz = v.Gelen(gun, 0);
        var tarihsiz = v.Gelen(null, 500);
        var baskaKulube = v.Gelen(gun, 500, yeni: "281");
        var satis = v.Gelen(gun, 500, yeni: "281", eski: ManU);
        v.Donem(Hoca, Bas, Bit);

        var idler = v.TekListe().Satirlar.Select(s => s.CevapId).ToList();
        Assert.DoesNotContain(bedelsiz, idler);
        Assert.DoesNotContain(tarihsiz, idler);
        Assert.DoesNotContain(baskaKulube, idler);
        Assert.DoesNotContain(satis, idler);
    }

    [Fact]
    public void OyuncuBirKez_EnYuksekBedeliyle()
    {
        var v = new Veri();
        var idler = v.OnTransfer();
        v.Gelen(new DateTime(2018, 1, 5), 50, oyuncu: idler[0]);  // aynı oyuncu dönemde ikinci kez, daha ucuz
        v.Donem(Hoca, Bas, Bit);

        var liste = v.TekListe();
        Assert.Equal(10, liste.Satirlar.Select(s => s.CevapId).Distinct().Count());
        Assert.Equal("100 M€", liste.Satirlar[0].Deger);
    }

    [Fact]
    public void OndanAzBedelliTransfer_Red()
    {
        var v = new Veri();
        for (int i = 0; i < 9; i++) v.Gelen(new DateTime(2017, 7, 1).AddDays(i), 50 - i);
        v.Donem(Hoca, Bas, Bit);

        var liste = v.TekListe();
        Assert.Equal(Red, liste.Durum);
        Assert.Equal("9 satır (10 gerekir)", liste.DurumNedeni);
    }

    [Fact]
    public void Esitlik_EskiTarihliUstte_AltBaslikaYazilir()
    {
        var v = new Veri();
        for (int i = 0; i < 9; i++) v.Gelen(new DateTime(2017, 7, 1).AddDays(i), 100 - i);
        var eski = v.Gelen(new DateTime(2016, 8, 1), 30);
        var yeni = v.Gelen(new DateTime(2018, 1, 1), 30);
        v.Donem(Hoca, Bas, Bit);

        var liste = v.TekListe();
        Assert.Equal(eski, liste.Satirlar[9].CevapId);
        Assert.DoesNotContain(yeni, liste.Satirlar.Select(s => s.CevapId));
        Assert.EndsWith("Eşitlikte eski tarihli transfer üstte", liste.AltBaslik);
    }

    [Fact]
    public void AyniYilBitenDonem_BaslikTekYil()
    {
        var v = new Veri();
        v.OnTransfer(new DateTime(2023, 7, 1));
        v.Donem(Hoca, new DateTime(2023, 6, 15), new DateTime(2023, 11, 14));

        Assert.EndsWith("en pahalı 10 transferi (2023)", v.Uret().Single().Baslik);
    }

    // ---------------- Üretilmeyen dönemler ----------------

    [Fact]
    public void SurenDonem_TarihiKesinOlmayan_2000Oncesi_HocasiEslesmeyen_Uretilmez()
    {
        var v = new Veri();
        v.OnTransfer();
        v.Donem(Hoca, new DateTime(2024, 11, 11), null);                     // sürüyor
        v.Donem(Hoca, null, Bit);                                            // başlangıç sadece yıl/ay
        v.Donem(Hoca, new DateTime(1986, 11, 6), new DateTime(2013, 5, 19)); // 2000'den önce başladı
        v.Donem(null, Bas, Bit);                                             // hoca eşleşmedi

        Assert.Empty(v.Uret());
    }

    [Fact]
    public void BilinmeyenKulup_HataliKayit_Uretilmez()
    {
        var v = new Veri { Kulup = "12345" };
        v.OnTransfer();
        v.Donem(Hoca, Bas, Bit);
        Assert.Empty(v.Uret());

        var h = new Veri { Durum = "hatali" };
        h.OnTransfer();
        h.Donem(Hoca, Bas, Bit);
        Assert.Empty(h.Uret());
    }

    [Fact]
    public void HocaIsmiVeritabanindaYoksa_KaynakIsmi()
    {
        var v = new Veri();
        v.Hocalar.Clear();
        v.OnTransfer();
        v.Donem(Hoca, Bas, Bit, isim: "Jose Mourinho");
        Assert.StartsWith("Jose Mourinho döneminde", v.Uret().Single().Baslik);
    }

    [Fact]
    public void KaynakListesiYoksa_Uretilmez()
    {
        var veri = new Top10SoruSecici.Veri(new List<Kulup>(), new(), new Dictionary<string, Top10SoruSecici.OyuncuBilgisi>(),
            new(), new Dictionary<string, int>());
        Assert.Empty(Top10Ureticiler.Hepsi.Single(u => u.Sablon == "H1").Uret(veri, Bugun));
    }
}

// Gece işinin okuduğu yol: top10_kaynak_listeleri satırı Supabase istemcisinin (System.Text.Json) ayarlarıyla açılır
public class Top10HocaDonemiJsonTests
{
    [Fact]
    public void KaynakSatiri_TarihAlanlariOkunur()
    {
        const string json = """
            [{"id":"x","kod":"HOCA_DONEMLERI","anahtar":"985","baslik_degiskeni":"Manchester United",
              "kaynak_url":"u","cekim_tarihi":"2026-12-05T09:00:00+00:00","durum":"tamam",
              "satirlar":[{"sira":1,"cevap_tipi":"teknik_direktor","cevap_id":"h1","kaynak_isim":"José Mourinho",
                           "deger":null,"ipucu":"2016–2018","bas_tarih":"2016-05-27","bit_tarih":"2018-12-18"},
                          {"sira":2,"cevap_tipi":"teknik_direktor","cevap_id":"h2","kaynak_isim":"Ruben Amorim",
                           "deger":null,"ipucu":"2024–","bas_tarih":"2024-11-11","bit_tarih":null}]}]
            """;
        var kayit = System.Text.Json.JsonSerializer.Deserialize<List<Top10KaynakListesiKaydi>>(json,
            Supabase.Postgrest.Client.SerializerSettings())!.Single();

        Assert.Equal("h1", kayit.Satirlar[0].CevapId);
        Assert.Equal("José Mourinho", kayit.Satirlar[0].KaynakIsim);
        Assert.Equal(new DateTime(2016, 5, 27), HocaDonemiUretici.Tarih(kayit.Satirlar[0].BasTarih));
        Assert.Equal(new DateTime(2018, 12, 18), HocaDonemiUretici.Tarih(kayit.Satirlar[0].BitTarih));
        Assert.Null(HocaDonemiUretici.Tarih(kayit.Satirlar[1].BitTarih));
    }
}
