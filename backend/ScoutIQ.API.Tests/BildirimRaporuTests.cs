using ScoutIQ.API.Oyunlar;
using static ScoutIQ.API.Oyunlar.BildirimRaporu;

namespace ScoutIQ.API.Tests;

public class BildirimRaporuTests
{
    private static Bildirim B(string id, string oyunId, string oyunTipi, int? yer, string anahtar, string? isim = null,
        string? metin = null, string? not = null, string tarih = "2026-12-03", int dakika = 0, string? yerAdi = null) =>
        new(id, new DateTime(2026, 12, 4, 10, dakika, 0, DateTimeKind.Utc), oyunId, oyunTipi, DateTime.Parse(tarih), yer,
            yerAdi, isim == null ? null : anahtar, isim, metin, not, anahtar, $"kontrol {id}");

    [Fact]
    public void JsonOku_SunucununSatirlariniOkur()
    {
        const string json = """
            [{"id":"11111111-1111-1111-1111-111111111111","olusturma_zamani":"2026-12-04T10:15:30.123456+00:00",
              "oyun_id":"g1","oyun_tipi":"izgara_kolay","tarih":"2026-12-03","yer":4,"yer_adi":"Galatasaray × Fenerbahçe",
              "oyuncu_id":null,"oyuncu_isim":null,"serbest_metin":"Hakan Ünsal","kullanici_notu":null,
              "cevap_anahtari":"metin:hakanunsal","bildiren_sayisi":1,"on_kontrol":"Aramadan seçilmedi"}]
            """;

        var b = JsonOku(json).Single();

        Assert.Equal("izgara_kolay", b.OyunTipi);
        Assert.Equal(new DateTime(2026, 12, 3), b.Tarih.Date);
        Assert.Equal(4, b.Yer);
        Assert.Equal("Hakan Ünsal", b.SerbestMetin);
        Assert.Equal("\"Hakan Ünsal\" (yazılan)", CevapAdi(b));
        Assert.Empty(JsonOku(null));
        Assert.Empty(JsonOku("[]"));
    }

    [Fact]
    public void Grupla_AyniOyunYerOyuncuTekGrup_CokBildirilenUstte()
    {
        var bildirimler = new[]
        {
            B("1", "g1", "izgara_kolay", 0, "o-arda", isim: "Arda Güler", dakika: 1),
            B("2", "g2", "bingo", 3, "o-icardi", isim: "Mauro Icardi", dakika: 2),
            B("3", "g2", "bingo", 3, "o-icardi", isim: "Mauro Icardi", dakika: 3),
            B("4", "g2", "bingo", 3, "o-icardi", isim: "Mauro Icardi", dakika: 0),
            B("5", "g1", "izgara_kolay", 1, "o-arda", isim: "Arda Güler", dakika: 4), // başka hücre: ayrı grup
        };

        var gruplar = Grupla(bildirimler);

        Assert.Equal(3, gruplar.Count);
        Assert.Equal(3, gruplar[0].Sayi);
        Assert.Equal("Mauro Icardi", gruplar[0].Cevap);
        Assert.Equal(new[] { "4", "2", "3" }, gruplar[0].Bildirimler.Select(b => b.Id)); // eskiden yeniye
        Assert.Equal(new int?[] { 0, 1 }, gruplar.Skip(1).Select(g => g.Yer));
    }

    [Fact]
    public void Grupla_EsitSayidaYeniOyunUstte()
    {
        var gruplar = Grupla(new[]
        {
            B("1", "eski", "top10", null, "o-1", isim: "Eski", tarih: "2026-11-30"),
            B("2", "yeni", "top10", null, "o-1", isim: "Yeni", tarih: "2026-12-03"),
        });

        Assert.Equal(new[] { "yeni", "eski" }, gruplar.Select(g => g.OyunId));
    }

    [Theory]
    [InlineData("izgara_kolay", "Izgara Kolay")]
    [InlineData("izgara_zor", "Izgara Zor")]
    [InlineData("bingo", "Bingo")]
    [InlineData("top10", "Top 10")]
    [InlineData("kariyer_orta", "Kariyer Orta")]
    public void OyunAdi_EkrandakiAd(string tip, string ad) => Assert.Equal(ad, OyunAdi(tip));

    [Fact]
    public void YerMetni_OyunaGore()
    {
        Assert.Equal("hücre 4 (A × B)", YerMetni("izgara_orta", 4, "A × B"));
        Assert.Equal("kutu 11 (Dünya Kupası)", YerMetni("bingo", 11, "Dünya Kupası"));
        Assert.Equal("bütün liste", YerMetni("top10", null, null));
        // Kariyer'de yer soru index'idir (0'dan), ekranda 1'den
        Assert.Equal("soru 3 (Ajax 2001–2004 · Juventus 2004–2006)", YerMetni("kariyer_zor", 2, "Ajax 2001–2004 · Juventus 2004–2006"));
    }

    [Fact]
    public void CevapAdi_Kariyer_OneriVeAciklama()
    {
        Assert.Equal("Zlatan Ibrahimović (aynı yol önerisi)",
            CevapAdi(B("1", "g", "kariyer_kolay", 0, "o-1", isim: "Zlatan Ibrahimović", metin: "Inter eksik")));
        Assert.Equal("\"Inter eksik\" (açıklama)", CevapAdi(B("2", "g", "kariyer_kolay", 0, "metin:intereksik", metin: "Inter eksik")));
    }

    [Fact]
    public void EkranSatirlari_SayiOnKontrolVeNotlar()
    {
        var gruplar = Grupla(new[]
        {
            B("1", "g1", "izgara_kolay", 0, "o-arda", isim: "Arda Güler", not: "Real'de oynadı", yerAdi: "A × B"),
            B("2", "g1", "izgara_kolay", 0, "o-arda", isim: "Arda Güler", dakika: 5),
        });

        var satirlar = EkranSatirlari(gruplar);

        Assert.Equal("[2 kişi] Izgara Kolay 2026-12-03 · hücre 0 (A × B) · Arda Güler", satirlar[0]);
        Assert.Equal("      Ön kontrol: kontrol 1", satirlar[1]);
        Assert.Equal("      Not: Real'de oynadı", satirlar[2]);
        Assert.Equal(3, satirlar.Count);
    }

    [Fact]
    public void CsvYaz_BildirimBasinaSatir_KararVeNotBos_BomluOkunur()
    {
        var gruplar = Grupla(new[]
        {
            B("11111111-1111-1111-1111-111111111111", "g1", "bingo", 2, "o-1", isim: "Oyuncu; Noktalı", not: "kutu \"yanlış\""),
        });

        var csv = CsvYaz(gruplar);
        var kayitlar = Top10Csv.Kayitlar(csv);

        Assert.StartsWith("kimlik;ozet;on_kontrol;karar;not\r\n", csv);
        var k = Assert.Single(kayitlar);
        Assert.Equal("11111111-1111-1111-1111-111111111111", k["kimlik"]);
        Assert.Equal("Bingo 2026-12-03 · kutu 2 · Oyuncu; Noktalı · 1 kişi · not: kutu \"yanlış\"", k["ozet"]);
        Assert.Equal("kontrol 11111111-1111-1111-1111-111111111111", k["on_kontrol"]);
        Assert.Equal("", k["karar"]);
        Assert.Equal("", k["not"]);
    }

    [Fact]
    public void KararOku_KabulRedNot_BosAtlanir_HatalarYazilir()
    {
        const string csv = "﻿kimlik;ozet;on_kontrol;karar;not\r\n" +
                           "11111111-1111-1111-1111-111111111111;a;b; KABUL ;kariyer kaydı eksik\r\n" +
                           "22222222-2222-2222-2222-222222222222;a;b;red;\r\n" +
                           "33333333-3333-3333-3333-333333333333;a;b;;\r\n" +
                           "44444444-4444-4444-4444-444444444444;a;b;belki;\r\n" +
                           "yanlis-kimlik;a;b;kabul;\r\n";

        var (kararlar, hatalar) = KararOku(csv);

        Assert.Equal(2, kararlar.Count);
        Assert.Equal(new Karar("11111111-1111-1111-1111-111111111111", Kabul, "kariyer kaydı eksik"), kararlar[0]);
        Assert.Equal(new Karar("22222222-2222-2222-2222-222222222222", Red, null), kararlar[1]);
        Assert.Equal(2, hatalar.Count);
        Assert.Contains("5. satır", hatalar[0]);
        Assert.Contains("6. satır", hatalar[1]);
    }

    [Fact]
    public void KararOku_YanlisDosya_Hata()
    {
        var (kararlar, hatalar) = KararOku("kimlik;sablon;onay\r\nx;y;z\r\n");

        Assert.Empty(kararlar);
        Assert.Single(hatalar);
    }

    [Fact]
    public void KararOku_RaporunCsvsiGeriOkunur()
    {
        var csv = CsvYaz(Grupla(new[] { B("11111111-1111-1111-1111-111111111111", "g1", "top10", null, "o-1", isim: "X") }));
        // Kullanıcı Excel'de karar yazmış gibi
        csv = csv.Replace(";;\r\n", ";red;liste doğru\r\n");

        var (kararlar, hatalar) = KararOku(csv);

        Assert.Empty(hatalar);
        Assert.Equal(new Karar("11111111-1111-1111-1111-111111111111", Red, "liste doğru"), Assert.Single(kararlar));
    }
}
