using ScoutIQ.API.Models;
using ScoutIQ.API.Oyunlar;
using static ScoutIQ.API.Oyunlar.Top10SoruSecici;

namespace ScoutIQ.API.Tests;

public class Top10SoruSeciciTests
{
    private static readonly DateTime Bugun = new(2026, 11, 15);

    // Testler için küçük bir futbol dünyası: kulüpler, oyuncular, transferler ve Ballon d'Or sıralamaları
    private sealed class TestVerisi
    {
        public List<Kulup> Kulupler { get; } = new();
        public List<Transfer> Transferler { get; } = new();
        public Dictionary<string, OyuncuBilgisi> Oyuncular { get; } = new();
        public Dictionary<string, Kademe> Kademeler { get; } = new();
        public List<BallonDorSatiri> BallonDor { get; } = new();
        public Dictionary<string, int> BilinirlikSirasi { get; } = new();
        public List<Gecmis> Gecmis { get; } = new();
        private int _oyuncuNo;

        public Kulup Kulup(string tmId, string lig = "XX", string? kademe = KulupKademeleri.Buyuk)
        {
            var kulup = new Kulup { Id = $"kulup-{tmId}", TransfermarktId = tmId, Isim = tmId, Lig = lig, Kademe = kademe };
            Kulupler.Add(kulup);
            return kulup;
        }

        // sira: bilinirlik sırası; verilmezse oyuncu numarası. Havuz dışı oyuncunun (kademe null) sırası yoktur.
        public string Oyuncu(Kademe? kademe = Kademe.Unlu, string uyruk = "Spain", int? sira = null)
        {
            var id = $"oyuncu-{++_oyuncuNo:000}";
            Oyuncular[id] = new OyuncuBilgisi($"Oyuncu {_oyuncuNo}", uyruk);
            if (kademe != null)
            {
                Kademeler[id] = kademe.Value;
                BilinirlikSirasi[id] = sira ?? _oyuncuNo;
            }
            return id;
        }

        public void Transfer(string oyuncu, Kulup? eski, Kulup? yeni, long bedel, int yil = 2020, string? sezon = null) =>
            Transferler.Add(new Transfer(oyuncu, eski?.TransfermarktId, yeni?.TransfermarktId, new DateTime(yil, 7, 1),
                sezon ?? $"{yil % 100:00}/{(yil + 1) % 100:00}", bedel));

        public Veri Veri() => new(Kulupler, Transferler, Oyuncular, BallonDor, BilinirlikSirasi);

        public SecimSonucu Sec(int tohum = 1, DateTime? bugun = null) =>
            new Top10SoruSecici(new Random(tohum)).Sec(bugun ?? Bugun, Veri(), Kademeler, Gecmis);
    }

    // Galatasaray'a (141) 12 oyuncu farklı bedellerle transfer olmuş; başka hiçbir şablon kurulamaz (kulüp 6 ligin dışında)
    private static (TestVerisi Veri, Kulup Gs, List<string> Oyuncular) TekKulup()
    {
        var v = new TestVerisi();
        var gs = v.Kulup("141");
        var disari = v.Kulup("999", lig: "XX", kademe: null);
        var oyuncular = new List<string>();
        for (int i = 0; i < 12; i++)
        {
            var o = v.Oyuncu(uyruk: $"Ulke{i}");
            oyuncular.Add(o);
            v.Transfer(o, disari, gs, (12 - i) * 1_000_000L, yil: 2010 + i, sezon: $"x{i}");
        }
        return (v, gs, oyuncular);
    }

    [Fact]
    public void Sec_KulubunEnPahaliTransferleri_SiraliVeDegerli()
    {
        var (v, _, oyuncular) = TekKulup();

        var soru = v.Sec().Soru;

        Assert.NotNull(soru);
        Assert.Equal("T1", soru!.Sablon);
        Assert.Equal("Galatasaray'ın en pahalı 10 transferi", soru.Baslik);
        Assert.Equal(Enumerable.Range(1, 10), soru.Satirlar.Select(s => s.Sira));
        Assert.Equal(oyuncular.Take(10), soru.Satirlar.Select(s => s.OyuncuId));
        Assert.Equal("12 M€", soru.Satirlar[0].Deger);
        Assert.Contains("2000'den bugüne", soru.AltBaslik);
    }

    [Fact]
    public void Sec_OyuncuBirdenFazlaKayitlaGecerse_EnYuksekKaydiSayilir()
    {
        var (v, gs, oyuncular) = TekKulup();
        var disari = v.Kulupler[1];
        // 12. oyuncu kulübe ikinci kez daha yüksek bedelle gelir: listede bir kez, en yüksek bedelle
        v.Transfer(oyuncular[11], disari, gs, 50_000_000L, yil: 2024, sezon: "y");

        var soru = v.Sec().Soru!;

        Assert.Equal(oyuncular[11], soru.Satirlar[0].OyuncuId);
        Assert.Equal(10, soru.Satirlar.Select(s => s.OyuncuId).Distinct().Count());
    }

    [Fact]
    public void Sec_OnuncuVeOnBirinciEsitse_SoruUretilmez()
    {
        var (v, gs, oyuncular) = TekKulup();
        var disari = v.Kulupler[1];
        // 11. oyuncunun bedeli 10. ile aynı olsun
        v.Transferler.RemoveAll(t => t.OyuncuId == oyuncular[10]);
        v.Transfer(oyuncular[10], disari, gs, 3_000_000L, yil: 2030, sezon: "z");

        Assert.Null(v.Sec().Soru);
    }

    [Fact]
    public void Sec_IlkOndaEsitlikte_EskiTarihliTransferUstte()
    {
        var (v, gs, oyuncular) = TekKulup();
        var disari = v.Kulupler[1];
        // 1. ve 2. oyuncu aynı bedelle: daha eski tarihli üstte
        v.Transferler.RemoveAll(t => t.OyuncuId == oyuncular[0] || t.OyuncuId == oyuncular[1]);
        v.Transfer(oyuncular[0], disari, gs, 20_000_000L, yil: 2022, sezon: "a");
        v.Transfer(oyuncular[1], disari, gs, 20_000_000L, yil: 2015, sezon: "b");

        var soru = v.Sec().Soru!;

        Assert.Equal(oyuncular[1], soru.Satirlar[0].OyuncuId);
        Assert.Equal(oyuncular[0], soru.Satirlar[1].OyuncuId);
    }

    [Fact]
    public void Sec_DokuzOyuncuVarsa_SoruUretilmez()
    {
        var (v, _, oyuncular) = TekKulup();
        v.Transferler.RemoveAll(t => t.OyuncuId == oyuncular[10] || t.OyuncuId == oyuncular[11] || t.OyuncuId == oyuncular[9]);

        Assert.Null(v.Sec().Soru);
    }

    [Fact]
    public void Sec_BaslangicYilindanOnceki_VeBedelsizTransferlerSayilmaz()
    {
        var (v, gs, oyuncular) = TekKulup();
        var disari = v.Kulupler[1];
        // 1999'daki rekor transfer ve bedelsiz transfer listeye girmez
        var eski = v.Oyuncu();
        v.Transfer(eski, disari, gs, 999_000_000L, yil: 1999, sezon: "c");
        var bedelsiz = v.Oyuncu();
        v.Transfer(bedelsiz, disari, gs, 0, yil: 2021, sezon: "d");

        var soru = v.Sec().Soru!;

        Assert.DoesNotContain(soru.Satirlar, s => s.OyuncuId == eski || s.OyuncuId == bedelsiz);
    }

    [Fact]
    public void Sec_KulupSablonlari_SadeceBuyukKulupte()
    {
        // 141 büyük kulüp listesinde; 449 (Trabzonspor) baş altı; listede olmayan ya da kademesiz kulüp kullanılmaz
        foreach (var (tmId, kademe, beklenen) in new[]
                 {
                     ("141", KulupKademeleri.Buyuk, true), ("449", KulupKademeleri.BasAlti, false),
                     ("449", KulupKademeleri.Buyuk, false), ("141", "diger", false), ("141", (string?)null, false),
                 })
        {
            var v = new TestVerisi();
            var kulup = v.Kulup(tmId, kademe: kademe);
            var disari = v.Kulup("999", lig: "XX", kademe: null);
            for (int i = 0; i < 11; i++) v.Transfer(v.Oyuncu(uyruk: $"U{i}"), disari, kulup, (11 - i) * 1_000_000L, yil: 2010 + i, sezon: $"s{i}");
            for (int i = 0; i < 11; i++) v.Transfer(v.Oyuncu(uyruk: $"V{i}"), kulup, disari, (11 - i) * 1_000_000L, yil: 2010 + i, sezon: $"s{i}");

            var soru = v.Sec().Soru;
            Assert.Equal(beklenen, soru != null);
            if (soru != null) Assert.Contains(soru.Sablon, new[] { "T1", "T2" });
        }
    }

    [Fact]
    public void Sec_AyniSablonVeDegisken_YuzSeksenGunIcindeTekrarEtmez()
    {
        var (v, gs, _) = TekKulup();

        // 179 gün önce sorulmuş: asıl kuralla soru yok, ancak 90 güne esnetilince (adım 1) sorulur
        v.Gecmis.Add(new Gecmis("T1", gs.TransfermarktId, TransferEkseni, Bugun.AddDays(-(TekrarGunu - 1))));
        Assert.Equal(1, v.Sec().EsnetmeAdimi);

        // 89 gün önce sorulmuş: esnetilse de sorulmaz
        v.Gecmis.Clear();
        v.Gecmis.Add(new Gecmis("T1", gs.TransfermarktId, TransferEkseni, Bugun.AddDays(-(EsnekTekrarGunu - 1))));
        Assert.Null(v.Sec().Soru);

        // Tam 180 gün önce: tekrar sorulabilir, esnetme gerekmez
        v.Gecmis.Clear();
        v.Gecmis.Add(new Gecmis("T1", gs.TransfermarktId, TransferEkseni, Bugun.AddDays(-TekrarGunu)));
        var sonuc = v.Sec();
        Assert.NotNull(sonuc.Soru);
        Assert.Equal(0, sonuc.EsnetmeAdimi);
    }

    // Kulüp transferi (T1) ve Ballon d'Or (B1) şablonları ikisi de kurulabilir
    private static TestVerisi IkiSablon()
    {
        var (v, _, oyuncular) = TekKulup();
        for (int i = 0; i < 12; i++)
            v.BallonDor.Add(new BallonDorSatiri(2015, i + 1, oyuncular[i], 100 - i, null));
        return v;
    }

    [Fact]
    public void Sec_DunkuSablonBugunSecilmez()
    {
        var v = IkiSablon();
        v.Gecmis.Add(new Gecmis("T1", "999", TransferEkseni, Bugun.AddDays(-1)));

        for (int tohum = 0; tohum < 20; tohum++)
            Assert.Equal("B1", v.Sec(tohum).Soru!.Sablon);

        v.Gecmis.Clear();
        v.Gecmis.Add(new Gecmis("B1", "1999", BallonDorEkseni, Bugun.AddDays(-1)));
        for (int tohum = 0; tohum < 20; tohum++)
            Assert.Equal("T1", v.Sec(tohum).Soru!.Sablon);
    }

    [Fact]
    public void Sec_YuzSeksenGunTekrari_HedefTariheGoreSayilir()
    {
        // Program bugün çalışır, soruyu yarın için üretir. Soru bugünden TekrarGunu - 1 gün önce sorulmuş:
        // bugüne göre tekrar (esnetme gerekir), yarına göre tam TekrarGunu gün geçmiş.
        var hedef = Bugun.AddDays(1);
        var (v, gs, _) = TekKulup();
        v.Gecmis.Add(new Gecmis("T1", gs.TransfermarktId, TransferEkseni, hedef.AddDays(-TekrarGunu)));

        Assert.Equal(1, v.Sec(bugun: Bugun).EsnetmeAdimi);
        Assert.Equal(0, v.Sec(bugun: hedef).EsnetmeAdimi);
    }

    [Fact]
    public void Sec_OncekiGun_HedefTarihtenBirOncekiGun_YaniBugun()
    {
        // Yarının sorusu üretilirken bugünün sorusu zaten var: "dünkü şablon" bugünün şablonudur
        var hedef = Bugun.AddDays(1);
        var v = IkiSablon();
        v.Gecmis.Add(new Gecmis("B1", "1999", BallonDorEkseni, Bugun.AddDays(-1)));
        v.Gecmis.Add(new Gecmis("T1", "999", TransferEkseni, Bugun));

        for (int tohum = 0; tohum < 20; tohum++)
            Assert.Equal("B1", v.Sec(tohum, bugun: hedef).Soru!.Sablon);
    }

    [Fact]
    public void Sec_TekGecerliSablonDunkuyse_YineDeSecilirVeUyariYazilir()
    {
        var (v, _, _) = TekKulup();
        v.Gecmis.Add(new Gecmis("T1", "999", TransferEkseni, Bugun.AddDays(-1)));

        var sonuc = v.Sec();

        Assert.Equal("T1", sonuc.Soru!.Sablon);
        Assert.Equal(0, sonuc.EsnetmeAdimi);
        Assert.Contains(sonuc.Uyarilar, u => u.Contains("süzgeç"));
    }

    [Fact]
    public void Sec_BallonDor_IlkOnVePuan()
    {
        var v = new TestVerisi();
        var oyuncular = Enumerable.Range(0, 12).Select(_ => v.Oyuncu()).ToList();
        for (int i = 0; i < 12; i++)
            v.BallonDor.Add(new BallonDorSatiri(2023, i + 1, oyuncular[i], 500 - i * 10, null));

        var soru = v.Sec().Soru!;

        Assert.Equal("B1", soru.Sablon);
        Assert.Equal("2023 Ballon d'Or sıralamasında ilk 10", soru.Baslik);
        Assert.Equal(oyuncular.Take(10), soru.Satirlar.Select(s => s.OyuncuId));
        Assert.Equal("500 puan", soru.Satirlar[0].Deger);
    }

    [Fact]
    public void Sec_BallonDor_IlkOndakiOyuncuVeritabanindaYoksa_YaDaOnuncuSiraEsitse_SoruUretilmez()
    {
        var v = new TestVerisi();
        var oyuncular = Enumerable.Range(0, 12).Select(_ => v.Oyuncu()).ToList();
        for (int i = 0; i < 12; i++)
            v.BallonDor.Add(new BallonDorSatiri(2023, i + 1, i == 4 ? null : oyuncular[i], 500 - i * 10, null));
        Assert.Null(v.Sec().Soru);

        v.BallonDor.Clear();
        // 10. ve 11. aynı sırada (eşit puan)
        for (int i = 0; i < 12; i++)
            v.BallonDor.Add(new BallonDorSatiri(2023, Math.Min(i + 1, 10), oyuncular[i], 500 - Math.Min(i, 9) * 10, null));
        Assert.Null(v.Sec().Soru);
    }

    [Fact]
    public void Sec_LiginEnPahaliTransferleri_LigdekiKuluplerdenKurulur()
    {
        var v = new TestVerisi();
        // Süper Lig'de 3 kulüp (biri kademesiz: lig sorusunda kulüp kademesine bakılmaz), dışarıdan 12 transfer
        var ligKulupleri = new[] { v.Kulup("141", "TR1"), v.Kulup("36", "TR1"), v.Kulup("7777", "TR1", kademe: null) };
        var disari = v.Kulup("999", kademe: null);
        var oyuncular = new List<string>();
        for (int i = 0; i < 12; i++)
        {
            var o = v.Oyuncu(uyruk: $"U{i}");
            oyuncular.Add(o);
            v.Transfer(o, disari, ligKulupleri[i % 3], (12 - i) * 1_000_000L, yil: 2010 + i, sezon: $"s{i}");
        }
        // Kulüp sorularını engelle: sadece lig sorusu kalsın
        v.Gecmis.Add(new Gecmis("T1", "141", TransferEkseni, Bugun.AddDays(-1)));
        v.Gecmis.Add(new Gecmis("T1", "36", TransferEkseni, Bugun.AddDays(-1)));

        var soru = v.Sec().Soru!;

        Assert.Equal("T3", soru.Sablon);
        Assert.Equal("Süper Lig'in en pahalı 10 transferi", soru.Baslik);
        Assert.Equal(oyuncular.Take(10), soru.Satirlar.Select(s => s.OyuncuId));
    }

    // İlk 10: verilen kademe ve sıralarla Galatasaray'a gelen 10 oyuncu (11. ve 12. oyuncu ünlü, listeye girmez)
    private static (TestVerisi Veri, List<string> Oyuncular) KademeliListe(params (Kademe? Kademe, int? Sira)[] ilk10)
    {
        var v = new TestVerisi();
        var gs = v.Kulup("141");
        var disari = v.Kulup("999", lig: "XX", kademe: null);
        var oyuncular = ilk10.Select((k, i) => v.Oyuncu(k.Kademe, $"U{i}", k.Sira)).ToList();
        oyuncular.Add(v.Oyuncu(uyruk: "U10"));
        oyuncular.Add(v.Oyuncu(uyruk: "U11"));
        for (int i = 0; i < oyuncular.Count; i++)
            v.Transfer(oyuncular[i], disari, gs, (12 - i) * 1_000_000L, yil: 2010 + i, sezon: $"x{i}");
        return (v, oyuncular);
    }

    private static (Kademe?, int?)[] Liste(int unlu, params (Kademe?, int?)[] kalanlar) =>
        Enumerable.Repeat<(Kademe?, int?)>((Kademe.Unlu, null), unlu).Concat(kalanlar).ToArray();

    [Fact]
    public void Sec_BesUnluBesBilinen_AsilKuraldaReddedilir_AltiUnluDortBilinenKabul()
    {
        // 5 ünlü + 5 bilinen (#100): asıl kural 6 ünlü ister; sadece eski kuralla (adım 2) sorulur
        var (v5, _) = KademeliListe(Liste(5, Enumerable.Repeat<(Kademe?, int?)>((Kademe.Bilinen, 100), 5).ToArray()));
        Assert.Equal(2, v5.Sec().EsnetmeAdimi);

        // 6 ünlü + 4 bilinen (#2000): asıl kurala uyar
        var (v6, _) = KademeliListe(Liste(6, Enumerable.Repeat<(Kademe?, int?)>((Kademe.Bilinen, MaxBilinenSirasi), 4).ToArray()));
        var sonuc = v6.Sec();
        Assert.NotNull(sonuc.Soru);
        Assert.Equal(0, sonuc.EsnetmeAdimi);
    }

    [Fact]
    public void Sec_EnFazlaBirBilinmeyenOyuncu()
    {
        // Bir bilinmeyen (diğer, havuz dışı ya da #2001 bilinen) kabul edilir
        foreach (var bilinmeyen in new (Kademe?, int?)[] { (Kademe.Diger, 3000), (null, null), (Kademe.Bilinen, MaxBilinenSirasi + 1) })
        {
            var (v, _) = KademeliListe(Liste(9, bilinmeyen));
            Assert.Equal(0, v.Sec().EsnetmeAdimi);
        }

        // İki bilinmeyen: sadece eski kuralla (adım 2) sorulur
        var (vIki, _) = KademeliListe(Liste(8, (Kademe.Diger, 3000), (Kademe.Bilinen, MaxBilinenSirasi + 1)));
        Assert.Equal(2, vIki.Sec().EsnetmeAdimi);
        var (vIkiDisi, _) = KademeliListe(Liste(8, (null, null), (Kademe.Diger, 4000)));
        Assert.Equal(2, vIkiDisi.Sec().EsnetmeAdimi);
    }

    [Fact]
    public void Sec_HicbirListeYeniKuralaUymuyorsa_EskiKuralla_EsnetmeUyarilariyla()
    {
        // 6 ünlü + 4 diğer: sadece eski kurala uyar
        var (v, _) = KademeliListe(Liste(6, Enumerable.Repeat<(Kademe?, int?)>((Kademe.Diger, 5000), 4).ToArray()));

        var sonuc = v.Sec();

        Assert.NotNull(sonuc.Soru);
        Assert.Equal(2, sonuc.EsnetmeAdimi);
        Assert.Equal(2, sonuc.Uyarilar.Count(u => u.Contains("esnetildi")));

        // 5 ünlü + 5 diğer: eski kurala da uymaz, soru yok
        var (v5, _) = KademeliListe(Liste(5, Enumerable.Repeat<(Kademe?, int?)>((Kademe.Diger, 5000), 5).ToArray()));
        Assert.Null(v5.Sec().Soru);
    }

    [Fact]
    public void Sec_EsiklerDegistirilebilir()
    {
        // 6 ünlü + 4 bilinen #1000: 7 ünlü / ilk 1200 eşiğiyle asıl kurala uymaz
        var (v, _) = KademeliListe(Liste(6, Enumerable.Repeat<(Kademe?, int?)>((Kademe.Bilinen, 1000), 4).ToArray()));
        var sonuc = new Top10SoruSecici(new Random(1), new Esikler(7, 1200, 0)).Sec(Bugun, v.Veri(), v.Kademeler, v.Gecmis);
        Assert.Equal(2, sonuc.EsnetmeAdimi);
        Assert.Equal(0, v.Sec().EsnetmeAdimi);
    }

    [Fact]
    public void Sec_KolaylikSkoru_IlkOnunSiraOrtalamasi()
    {
        var (v, _) = KademeliListe(Liste(7, (Kademe.Bilinen, 1000), (Kademe.Bilinen, 1000), (Kademe.Bilinen, 1000)));
        // Ünlüler oyuncu numarasıyla sıralı (1..7)
        Assert.Equal((1 + 2 + 3 + 4 + 5 + 6 + 7 + 3000) / 10.0, v.Sec().Soru!.Skor);
    }

    [Fact]
    public void Sec_AyniSablondaKolayVeZorAday_HerTohumdaKolaySecilir()
    {
        var v = new TestVerisi();
        var kolay = v.Kulup("141");
        var zor = v.Kulup("36");
        var disari = v.Kulup("999", lig: "XX", kademe: null);
        for (int i = 0; i < 12; i++)
        {
            v.Transfer(v.Oyuncu(uyruk: $"A{i}", sira: 1 + i), disari, kolay, (12 - i) * 1_000_000L, yil: 2010 + i, sezon: $"a{i}");
            v.Transfer(v.Oyuncu(uyruk: $"B{i}", sira: 400 + i), disari, zor, (12 - i) * 1_000_000L, yil: 2010 + i, sezon: $"b{i}");
        }

        for (int tohum = 0; tohum < 50; tohum++)
            Assert.Equal("141", v.Sec(tohum).Soru!.Anahtar);
    }

    [Fact]
    public void Sec_AyniKulupYediGunIcindeTekrarGelmez()
    {
        // Real Madrid'in satışı (T2) ve 2015 Ballon d'Or'u (B1) kurulabilir
        var v = new TestVerisi();
        var real = v.Kulup("418");
        var disari = v.Kulup("999", lig: "XX", kademe: null);
        var oyuncular = new List<string>();
        for (int i = 0; i < 12; i++)
        {
            var o = v.Oyuncu(uyruk: $"U{i}");
            oyuncular.Add(o);
            v.Transfer(o, real, disari, (12 - i) * 1_000_000L, yil: 2010 + i, sezon: $"x{i}");
            v.BallonDor.Add(new BallonDorSatiri(2015, i + 1, o, 100 - i, null));
        }

        // Real Madrid'in transferi 6 gün önce sorulmuş (7 gün içinde): satışı gelmez
        v.Gecmis.Add(new Gecmis("T1", "418", TransferEkseni, Bugun.AddDays(-(SonKonuGunu - 1))));
        for (int tohum = 0; tohum < 50; tohum++)
            Assert.Equal("B1", v.Sec(tohum).Soru!.Sablon);

        // 7 gün önce (sorulduğu gün 1. gün sayılırsa bugün 8. gün): satışı gelebilir
        v.Gecmis.Clear();
        v.Gecmis.Add(new Gecmis("T1", "418", TransferEkseni, Bugun.AddDays(-SonKonuGunu)));
        Assert.Contains(Enumerable.Range(0, 50), tohum => v.Sec(tohum).Soru!.Sablon == "T2");
    }

    [Fact]
    public void Sec_T4_SadeceListedekiUlkelerde()
    {
        foreach (var (ulke, beklenen) in new[] { ("Brazil", true), ("Ghana", false) })
        {
            // Oyuncular kademesiz kulüplere gider: sadece T4 kurulabilir
            var v = new TestVerisi();
            var a = v.Kulup("998", lig: "XX", kademe: null);
            var b = v.Kulup("999", lig: "XX", kademe: null);
            for (int i = 0; i < 12; i++) v.Transfer(v.Oyuncu(uyruk: ulke), a, b, (12 - i) * 1_000_000L, yil: 2010 + i, sezon: $"x{i}");

            var soru = v.Sec().Soru;
            Assert.Equal(beklenen, soru != null);
            if (soru != null) Assert.Equal(("T4", ulke), (soru.Sablon, soru.Anahtar));
        }
        Assert.All(T4Ulkeleri, u => Assert.True(UlkeSifatlari.ContainsKey(u), u));
    }

    // Bütün şablonların kurulabildiği veri: 12 Brezilyalı oyuncu 2020/21'de Fenerbahçe'den Galatasaray'a gelir
    // (T1 141, T2 36, T3 TR1, T4 Brazil, T5 20/21) ve 2015 Ballon d'Or sıralamasında ilk 12'dedir (B1)
    private static TestVerisi ButunSablonlar()
    {
        var v = new TestVerisi();
        var gs = v.Kulup("141", "TR1");
        var fb = v.Kulup("36", "TR1");
        for (int i = 0; i < 12; i++)
        {
            var o = v.Oyuncu(uyruk: "Brazil");
            v.Transfer(o, fb, gs, (12 - i) * 1_000_000L, yil: 2020, sezon: "20/21");
            v.BallonDor.Add(new BallonDorSatiri(2015, i + 1, o, 100 - i, null));
        }
        return v;
    }

    [Fact]
    public void Sec_SablonAgirlikli_KulubunTransferiEnSik()
    {
        var v = ButunSablonlar();
        var sayilar = Enumerable.Range(0, 2000).Select(t => v.Sec(t).Soru!.Sablon)
            .GroupBy(s => s).ToDictionary(g => g.Key, g => g.Count());

        Assert.Equal(new[] { "B1", "T1", "T2", "T3", "T4", "T5" }, sayilar.Keys.OrderBy(k => k));
        // T1 30, T4 10: kabaca 3'e 1
        double oran = (double)sayilar["T1"] / sayilar["T4"];
        Assert.InRange(oran, 2.2, 4.2);
        Assert.True(sayilar["T1"] > sayilar["B1"] && sayilar["B1"] > sayilar["T2"]);
    }

    [Fact]
    public void Sec_EskiT6VeT7Uretilmez_AyniTohumlaAyniSoru()
    {
        var v = ButunSablonlar();
        for (int tohum = 0; tohum < 200; tohum++)
        {
            var soru = v.Sec(tohum).Soru!;
            Assert.DoesNotContain(soru.Sablon, new[] { "T6", "T7" });
            Assert.Equal((soru.Sablon, soru.Anahtar), (v.Sec(tohum).Soru!.Sablon, v.Sec(tohum).Soru!.Anahtar));
        }
    }

    [Fact]
    public void Sec_GecerliSayilari_SablonBasina()
    {
        var sonuc = ButunSablonlar().Sec();

        Assert.All(SablonAgirliklari, s => Assert.Equal(1, sonuc.GecerliSayilari[s.Sablon]));
    }

    [Fact]
    public void DegerIpucu_TransferSablonlarindaVar_BallonDordaYok()
    {
        Assert.All(SablonAgirliklari, s => Assert.True(DegerIpucu.ContainsKey(s.Sablon), $"DegerIpucu'nda yok: {s.Sablon}"));
        Assert.All(new[] { "T1", "T2", "T3", "T4", "T5" }, s => Assert.True(DegerIpucuVar(s)));
        Assert.False(DegerIpucuVar("B1"));
        Assert.False(DegerIpucuVar("T7"));
    }

    [Fact]
    public void Konu_KulupLigUlke()
    {
        Assert.Equal("kulup:418", Konu("T1", "418"));
        Assert.Equal("kulup:418", Konu("T2", "418"));
        Assert.Equal("lig:GB1", Konu("T3", "GB1"));
        Assert.Equal("ulke:Brazil", Konu("T4", "Brazil"));
        Assert.Null(Konu("T5", "20/21"));
        Assert.Null(Konu("B1", "2015"));
        Assert.Null(Konu("T6", "141-36"));
        Assert.Null(Konu("T7", "hepsi"));
    }

    [Fact]
    public void Sec_HicSoruYoksa_NullVeUyari()
    {
        var sonuc = new TestVerisi().Sec();

        Assert.Null(sonuc.Soru);
        Assert.NotEmpty(sonuc.Uyarilar);
    }

    [Theory]
    [InlineData("18/19", 2018, "2018/19")]
    [InlineData("99/00", 1999, "1999/00")]
    [InlineData("00/01", 2000, "2000/01")]
    public void Sezon_YilVeAd(string sezon, int yil, string ad)
    {
        Assert.Equal(yil, SezonYili(sezon));
        Assert.Equal(ad, SezonAdi(sezon));
    }

    [Theory]
    [InlineData(222_000_000L, "222 M€")]
    [InlineData(7_500_000L, "7,5 M€")]
    [InlineData(850_000L, "0,85 M€")]
    public void Milyon_Bicim(long euro, string metin) => Assert.Equal(metin, Milyon(euro));

    [Fact]
    public void KulupIyelik_KesisiminBuyukVeBasAltiKulupleriniKapsar()
    {
        Assert.All(KesisimSoruSecici.Kulupler.Keys.Where(id => id is not "1050" and not "681"),
            id => Assert.True(KulupIyelik.ContainsKey(id), $"İyelik hali eksik: {KesisimSoruSecici.Kulupler[id]}"));
    }
}
