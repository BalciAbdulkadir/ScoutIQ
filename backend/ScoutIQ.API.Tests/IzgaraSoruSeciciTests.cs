using ScoutIQ.API.Models;
using ScoutIQ.API.Oyunlar;
using static ScoutIQ.API.Oyunlar.IzgaraSoruSecici;

namespace ScoutIQ.API.Tests;

public class IzgaraSoruSeciciTests
{
    // Testler için küçük bir futbol dünyası: kulüpler, milli takımlar, hepsinde oynamış oyuncular ve kademeleri
    private sealed class TestVerisi
    {
        public List<Kulup> Kulupler { get; } = new();
        public List<KariyerGecmisi> Kariyer { get; } = new();
        public List<MilliTakimKariyeri> MilliKariyer { get; } = new();
        public Dictionary<string, Kademe> Kademeler { get; } = new();
        private int _oyuncuNo;

        public Kulup Kulup(string transfermarktId, string isim, string? kademe = KulupKademeleri.Buyuk)
        {
            var kulup = new Kulup { Id = $"kulup-{transfermarktId}", TransfermarktId = transfermarktId, Isim = isim, Lig = "XX", Kademe = kademe };
            Kulupler.Add(kulup);
            return kulup;
        }

        // Kulüpte ve (varsa) ikinci kulüpte ya da milli takımda oynamış "adet" kadar yeni oyuncu ekler.
        // kademe null: soru havuzunda değil. macSayisi eşiğin (KariyerGecmisi.MinSoruMaci) altındaysa oyuncu
        // kulüpte çok az oynamıştır: cevap olarak sayılır ama hücrenin kademesine girmez.
        public void OyuncuEkle(Kulup kulup, int adet, Kademe? kademe, Kulup? ikinciKulup = null, string? milliTmId = null,
            string milliIsim = "", int macSayisi = 50)
        {
            for (int i = 0; i < adet; i++)
            {
                var oyuncuId = $"oyuncu-{++_oyuncuNo}";
                Kariyer.Add(new KariyerGecmisi { OyuncuId = oyuncuId, KulupId = kulup.Id, MacSayisi = macSayisi });
                if (ikinciKulup != null) Kariyer.Add(new KariyerGecmisi { OyuncuId = oyuncuId, KulupId = ikinciKulup.Id, MacSayisi = macSayisi });
                if (milliTmId != null) MilliKariyer.Add(new MilliTakimKariyeri { OyuncuId = oyuncuId, MilliTakimTmId = milliTmId, MilliTakimIsim = milliIsim });
                if (kademe != null) Kademeler[oyuncuId] = kademe.Value;
            }
        }

        // Kulüp ve milli takım dışındaki başlıklar (lig, kıta, başarı, transfer)
        public List<EkBaslik> Ek { get; } = new();

        public HashSet<string> Oyunculari(Baslik baslik, bool sadeceOynayan = false) => baslik.Tip switch
        {
            BaslikTipi.Kulup => Kariyer.Where(k => k.KulupId == baslik.KulupId && (!sadeceOynayan || k.SoruyaUygun)).Select(k => k.OyuncuId).ToHashSet(),
            BaslikTipi.Milli => MilliKariyer.Where(m => m.MilliTakimTmId == baslik.TmId).Select(m => m.OyuncuId).ToHashSet(),
            _ => Ek.Single(e => e.Baslik.Tip == baslik.Tip && e.Baslik.TmId == baslik.TmId) is var e && sadeceOynayan ? e.Oynayanlar : e.Oyuncular
        };

        public Izgara? Sec(int tohum, Zorluk zorluk) =>
            new IzgaraSoruSecici(new Random(tohum)).Sec(zorluk, Kulupler, Kariyer, MilliKariyer, Kademeler);

        public Izgara? SecEkli(int tohum, Zorluk zorluk) =>
            new IzgaraSoruSecici(new Random(tohum)).Sec(zorluk, Kulupler, Kariyer, MilliKariyer, Kademeler, ekBasliklar: Ek);

        public (Izgara? Izgara, int Esnetme) Sec(int tohum, Zorluk zorluk, DateTime hedefTarih, IEnumerable<Gecmis> gecmis)
        {
            var secici = new IzgaraSoruSecici(new Random(tohum));
            var izgara = secici.Sec(zorluk, Kulupler, Kariyer, MilliKariyer, Kademeler, hedefTarih, gecmis);
            return (izgara, secici.EsnetmeAdimi);
        }

        // Hücrenin beklenen kademesi: kademe hesabına giren (kulüpte yeterince oynamış) cevapların sayısından
        public Kademe HucreKademesi(Baslik a, Baslik b)
        {
            var ortak = Oyunculari(a, true).Intersect(Oyunculari(b, true)).Where(Kademeler.ContainsKey).Select(o => Kademeler[o]).ToList();
            return IzgaraSoruSecici.HucreKademesi(ortak.Count(k => k == Kademe.Unlu), ortak.Count(k => k == Kademe.Bilinen));
        }
    }

    private static Gecmis GecmisTahta(DateTime tarih, Izgara izgara) =>
        new(tarih, izgara.Satirlar.Select(Anahtar).ToList(), izgara.Sutunlar.Select(Anahtar).ToList());

    private static HashSet<(string, string)> Hucreler(Gecmis g) =>
        (from a in g.Satirlar from b in g.Sutunlar select string.CompareOrdinal(a, b) < 0 ? (a, b) : (b, a)).ToHashSet();

    private static HashSet<(string, string)> Hucreler(Izgara i) => Hucreler(GecmisTahta(default, i));

    private const string Fransa = "3377", Ispanya = "3375", Turkiye = "3381", Sirbistan = "3438", Gana = "3441";

    // Hücrenin kademesi çiftten çifte değişir: ünlü ağırlıklı, arada bilinen ve diğer
    private static Kademe CiftKademesi(int a, int b) => ((a * 31 + b * 17) % 10) switch
    {
        < 6 => Kademe.Unlu,
        < 8 => Kademe.Bilinen,
        _ => Kademe.Diger
    };

    private const string Napoli = "6195", Marsilya = "244", Villarreal = "1050";

    // Listedeki 12 kulüp (10 büyük, 2 baş altı) birbirine ve 4 milli takıma 3'er ortak oyuncuyla bağlı. Tuzaklar da var.
    private static TestVerisi ZenginVeri()
    {
        var v = new TestVerisi();
        var kulupler = new[]
        {
            v.Kulup("141", "Galatasaray"), v.Kulup("36", "Fenerbahce"), v.Kulup("281", "Manchester City"),
            v.Kulup("418", "Real Madrid"), v.Kulup("131", "FC Barcelona"), v.Kulup("506", "Juventus FC"),
            v.Kulup("5", "AC Milan"), v.Kulup("27", "FC Bayern Munich"), v.Kulup("31", "Liverpool FC"), v.Kulup("11", "Arsenal FC"),
            v.Kulup(Napoli, "SSC Napoli", KulupKademeleri.BasAlti), v.Kulup(Marsilya, "Olympique Marseille", KulupKademeleri.BasAlti),
        };

        void UcOyuncu(Kulup kulup, Kademe kademe, Kulup? ikinci = null, string? milli = null, string milliIsim = "")
        {
            // Hücreyi o kademeye taşıyan KademeEsigi oyuncu (ünlü hücrenin 1 tanesi bilinen değil ünlü kalır, bilinen
            // hücrenin 1 tanesi ünlüdür: kademe sayıyla belirlenir), artı bir daha az bilinen ve bir havuz dışı oyuncu
            v.OyuncuEkle(kulup, KademeEsigi - 1, kademe, ikinci, milli, milliIsim);
            v.OyuncuEkle(kulup, 1, kademe == Kademe.Bilinen ? Kademe.Unlu : kademe, ikinci, milli, milliIsim);
            v.OyuncuEkle(kulup, 1, Kademe.Diger, ikinci, milli, milliIsim);
            v.OyuncuEkle(kulup, 1, null, ikinci, milli, milliIsim);
        }

        for (int i = 0; i < kulupler.Length; i++)
        {
            for (int j = i + 1; j < kulupler.Length; j++)
            {
                UcOyuncu(kulupler[i], CiftKademesi(i, j), kulupler[j]);
                // Tuzak: kulüpte çok az oynamış ünlü oyuncu hücrenin kademesini yükseltmemeli (cevap olarak yine sayılır)
                if ((i + j) % 3 == 0) v.OyuncuEkle(kulupler[i], 1, Kademe.Unlu, kulupler[j], macSayisi: (i + j) % 2 == 0 ? 0 : KariyerGecmisi.MinSoruMaci - 1);
            }
        }

        var milliler = new[] { (Fransa, "France"), (Ispanya, "Spain"), (Turkiye, "Turkiye"), (Sirbistan, "Serbia") };
        for (int i = 0; i < kulupler.Length; i++)
        {
            for (int m = 0; m < milliler.Length; m++)
                UcOyuncu(kulupler[i], CiftKademesi(i, 20 + m), milli: milliler[m].Item1, milliIsim: milliler[m].Item2);
            // Tuzak: Gana her kulüpte tek oyuncuyla temsil ediliyor, hiçbir hücre yeterli cevap bulamaz
            v.OyuncuEkle(kulupler[i], 1, Kademe.Unlu, milliTmId: Gana, milliIsim: "Ghana");
        }

        // Tuzak: listede olmayan kulüp, herkesle çok ortak ünlü oyuncusu olsa da başlık olmamalı
        var parma = v.Kulup("130", "Parma Calcio 1913");
        foreach (var kulup in kulupler)
            v.OyuncuEkle(parma, 10, Kademe.Unlu, kulup);

        // Tuzak: listede olan ama kademesi 'diger' olan kulüp de hiçbir modda başlık olmamalı
        var villarreal = v.Kulup(Villarreal, "Villarreal CF", "diger");
        foreach (var kulup in kulupler)
            v.OyuncuEkle(villarreal, 10, Kademe.Unlu, kulup);

        return v;
    }

    public static IEnumerable<object[]> TohumVeZorluklar() =>
        from tohum in Enumerable.Range(0, 40)
        from zorluk in Enum.GetValues<Zorluk>()
        select new object[] { tohum, zorluk };

    [Theory]
    [MemberData(nameof(TohumVeZorluklar))]
    public void Sec_HerTohumda_TumKurallaraUyar(int tohum, Zorluk zorluk)
    {
        var veri = ZenginVeri();

        var izgara = veri.Sec(tohum, zorluk);

        Assert.NotNull(izgara);
        Assert.Equal(Boyut, izgara!.Satirlar.Count);
        Assert.Equal(Boyut, izgara.Sutunlar.Count);

        var basliklar = izgara.Satirlar.Concat(izgara.Sutunlar).ToList();
        Assert.Equal(basliklar.Count, basliklar.Select(b => b.TmId).Distinct().Count());
        Assert.All(basliklar.Where(b => b.Tip == BaslikTipi.Kulup), b => Assert.True(Kulupler.ContainsKey(b.TmId), $"Listede olmayan kulüp: {b.Isim}"));

        // Kulüp kademeleri: 'diger' kulüp hiç çıkmaz, baş altı kulüp kolay tahtada çıkmaz
        Assert.DoesNotContain(basliklar, b => b.TmId == Villarreal);
        if (zorluk == Zorluk.Kolay)
            Assert.DoesNotContain(basliklar, b => b.TmId is Napoli or Marsilya);

        // Hücre cevap sayıları ve kademeleri doğru, cevaplar yeterli
        for (int s = 0; s < Boyut; s++)
        {
            for (int t = 0; t < Boyut; t++)
            {
                var (satir, sutun) = (izgara.Satirlar[s], izgara.Sutunlar[t]);
                var gercek = veri.Oyunculari(satir).Intersect(veri.Oyunculari(sutun)).Count();
                Assert.Equal(gercek, izgara.CevapSayilari[s * Boyut + t]);
                Assert.True(gercek >= MinCevap, $"{satir.Isim} x {sutun.Isim}: {gercek} cevap");

                Assert.Equal(veri.HucreKademesi(satir, sutun), izgara.HucreKademeleri[s * Boyut + t]);
            }
        }

        // Hücre kademeleri moda tam uyar
        var dagilim = ZorlukDagilimi.Dagit(zorluk, Boyut * Boyut);
        foreach (var kademe in Enum.GetValues<Kademe>())
            Assert.Equal(dagilim.GetValueOrDefault(kademe), izgara.HucreKademeleri.Count(k => k == kademe));

        var milliler = basliklar.Where(b => b.Tip == BaslikTipi.Milli).ToList();
        switch (zorluk)
        {
            case Zorluk.Kolay:
                Assert.Empty(milliler);
                break;
            case Zorluk.Orta:
                Assert.InRange(milliler.Count, 1, MaxMilliTakim);
                Assert.All(milliler, m => Assert.True(OrtaMilliTakimlar.ContainsKey(m.TmId)));
                break;
            case Zorluk.Zor:
                Assert.InRange(milliler.Count, 1, MaxMilliTakim);
                Assert.All(milliler, m => Assert.False(OrtaMilliTakimlar.ContainsKey(m.TmId)));
                break;
        }

        // Milli takımlar aynı eksende: milli takım x milli takım hücresi yok
        bool satirdaMilli = izgara.Satirlar.Any(b => b.Tip == BaslikTipi.Milli);
        bool sutundaMilli = izgara.Sutunlar.Any(b => b.Tip == BaslikTipi.Milli);
        Assert.False(satirdaMilli && sutundaMilli);
    }

    [Fact]
    public void Sec_OrtaSeviyede_MilliTakimTurkceIsimleGosterilir_ZordaTransfermarktIsmiyle()
    {
        var veri = ZenginVeri();

        var orta = veri.Sec(3, Zorluk.Orta)!;
        var zor = veri.Sec(3, Zorluk.Zor)!;

        Assert.All(orta.Satirlar.Concat(orta.Sutunlar).Where(b => b.Tip == BaslikTipi.Milli),
            m => Assert.Contains(m.Isim, new[] { "Fransa", "İspanya" }));
        Assert.All(zor.Satirlar.Concat(zor.Sutunlar).Where(b => b.Tip == BaslikTipi.Milli),
            m => Assert.Contains(m.Isim, new[] { "Turkiye", "Serbia" }));
    }

    [Fact]
    public void Sec_AyniTohumla_AyniTahtayiSecer()
    {
        var veri = ZenginVeri();

        var ilk = veri.Sec(42, Zorluk.Orta)!;
        var ikinci = veri.Sec(42, Zorluk.Orta)!;

        Assert.Equal(ilk.Satirlar, ikinci.Satirlar);
        Assert.Equal(ilk.Sutunlar, ikinci.Sutunlar);
    }

    [Fact]
    public void Sec_FarkliTohumlarla_FarkliTahtalarSecer()
    {
        var veri = ZenginVeri();

        var tahtalar = Enumerable.Range(0, 20)
            .Select(t => veri.Sec(t, Zorluk.Kolay)!)
            .Select(i => string.Join("|", i.Satirlar.Concat(i.Sutunlar).Select(b => b.TmId)))
            .ToHashSet();

        Assert.True(tahtalar.Count > 1, "Her gün aynı tahta seçiliyor");
    }

    [Fact]
    public void Sec_BasAltiKulupler_OrtaVeZorTahtadaCikar()
    {
        var veri = ZenginVeri();

        foreach (var zorluk in new[] { Zorluk.Orta, Zorluk.Zor })
        {
            var basAltiGorulen = Enumerable.Range(0, 40)
                .Select(t => veri.Sec(t, zorluk)!)
                .Any(i => i.Satirlar.Concat(i.Sutunlar).Any(b => b.TmId is Napoli or Marsilya));
            Assert.True(basAltiGorulen, $"{zorluk} tahtada baş altı kulüp hiç çıkmadı");
        }
    }

    [Fact]
    public void Sec_KademesiOlmayanKulup_BaslikOlmaz()
    {
        var v = new TestVerisi();
        // Kulüpler listede ama kademeleri boş (024 çalıştırılmamış gibi): tahta kurulamaz
        var kulupler = new[]
        {
            v.Kulup("141", "Galatasaray", null), v.Kulup("36", "Fenerbahce", null), v.Kulup("281", "Manchester City", null),
            v.Kulup("418", "Real Madrid", null), v.Kulup("131", "FC Barcelona", null), v.Kulup("506", "Juventus FC", null),
        };
        for (int i = 0; i < kulupler.Length; i++)
            for (int j = i + 1; j < kulupler.Length; j++)
                v.OyuncuEkle(kulupler[i], MinCevap, Kademe.Unlu, kulupler[j]);

        Assert.Null(v.Sec(1, Zorluk.Kolay));
    }

    [Fact]
    public void Sec_YeterliOrtakOyuncuYoksa_NullDoner()
    {
        var v = new TestVerisi();
        var kulupler = new[]
        {
            v.Kulup("141", "Galatasaray"), v.Kulup("36", "Fenerbahce"), v.Kulup("281", "Manchester City"),
            v.Kulup("418", "Real Madrid"), v.Kulup("131", "FC Barcelona"), v.Kulup("506", "Juventus FC"),
        };
        // Her çiftin sadece 2 ortak oyuncusu var, hiçbir hücre en az 3 cevaba ulaşamaz
        for (int i = 0; i < kulupler.Length; i++)
            for (int j = i + 1; j < kulupler.Length; j++)
                v.OyuncuEkle(kulupler[i], MinCevap - 1, Kademe.Unlu, kulupler[j]);

        Assert.Null(v.Sec(1, Zorluk.Kolay));
    }

    [Fact]
    public void Sec_KademeDagilimiTutmazsa_NullDoner()
    {
        var v = new TestVerisi();
        var kulupler = new[]
        {
            v.Kulup("141", "Galatasaray"), v.Kulup("36", "Fenerbahce"), v.Kulup("281", "Manchester City"),
            v.Kulup("418", "Real Madrid"), v.Kulup("131", "FC Barcelona"), v.Kulup("506", "Juventus FC"),
        };
        // Bütün hücreler bilinen: kolay tahta (9 ünlü hücre) kurulamaz
        for (int i = 0; i < kulupler.Length; i++)
            for (int j = i + 1; j < kulupler.Length; j++)
                v.OyuncuEkle(kulupler[i], MinCevap, Kademe.Bilinen, kulupler[j]);

        Assert.Null(v.Sec(1, Zorluk.Kolay));
    }

    [Fact]
    public void Sec_UygunMilliTakimYoksa_OrtaIcinNullDoner()
    {
        var veri = ZenginVeri();
        // Sadece zor seviyenin milli takımları kalsın
        veri.MilliKariyer.RemoveAll(m => OrtaMilliTakimlar.ContainsKey(m.MilliTakimTmId));

        Assert.Null(veri.Sec(1, Zorluk.Orta));
    }

    [Theory]
    [InlineData(3, 0, Kademe.Unlu)]
    [InlineData(5, 2, Kademe.Unlu)]
    [InlineData(2, 1, Kademe.Bilinen)]
    [InlineData(1, 2, Kademe.Bilinen)]
    [InlineData(0, 3, Kademe.Bilinen)]
    [InlineData(1, 0, Kademe.Diger)]
    [InlineData(1, 1, Kademe.Diger)]
    [InlineData(0, 0, Kademe.Diger)]
    public void HucreKademesi_CevapSayisinaGore(int unlu, int bilinen, Kademe beklenen)
    {
        Assert.Equal(beklenen, IzgaraSoruSecici.HucreKademesi(unlu, bilinen));
    }

    [Fact]
    public void Sec_TekUnlusuOlanHucre_UnluSayilmaz()
    {
        var v = new TestVerisi();
        var kulupler = new[]
        {
            v.Kulup("141", "Galatasaray"), v.Kulup("36", "Fenerbahce"), v.Kulup("281", "Manchester City"),
            v.Kulup("418", "Real Madrid"), v.Kulup("131", "FC Barcelona"), v.Kulup("506", "Juventus FC"),
        };
        // Her hücrenin 1 ünlü ve 4 diğer cevabı var: eski kurala göre ünlü hücre, yenisine göre diğer
        for (int i = 0; i < kulupler.Length; i++)
        {
            for (int j = i + 1; j < kulupler.Length; j++)
            {
                v.OyuncuEkle(kulupler[i], 1, Kademe.Unlu, kulupler[j]);
                v.OyuncuEkle(kulupler[i], 4, Kademe.Diger, kulupler[j]);
            }
        }

        Assert.Null(v.Sec(1, Zorluk.Kolay));

        // Ünlü sayısı eşiğe çıkınca kolay tahta kurulur
        for (int i = 0; i < kulupler.Length; i++)
            for (int j = i + 1; j < kulupler.Length; j++)
                v.OyuncuEkle(kulupler[i], KademeEsigi - 1, Kademe.Unlu, kulupler[j]);

        var izgara = v.Sec(1, Zorluk.Kolay);
        Assert.NotNull(izgara);
        Assert.All(izgara!.HucreKademeleri, k => Assert.Equal(Kademe.Unlu, k));
        Assert.All(izgara.UnluCevapSayilari, u => Assert.Equal(KademeEsigi, u));
    }

    [Fact]
    public void Sec_KulupteAzOynamisUnluler_HucreyiUnluYapmaz()
    {
        var v = new TestVerisi();
        var kulupler = new[]
        {
            v.Kulup("141", "Galatasaray"), v.Kulup("36", "Fenerbahce"), v.Kulup("281", "Manchester City"),
            v.Kulup("418", "Real Madrid"), v.Kulup("131", "FC Barcelona"), v.Kulup("506", "Juventus FC"),
        };
        // 1 ünlü yeterince oynamış, 5 ünlü kulüpte az oynamış: cevap olarak sayılırlar, kademe hesabına girmezler
        for (int i = 0; i < kulupler.Length; i++)
        {
            for (int j = i + 1; j < kulupler.Length; j++)
            {
                v.OyuncuEkle(kulupler[i], 1, Kademe.Unlu, kulupler[j]);
                v.OyuncuEkle(kulupler[i], 5, Kademe.Unlu, kulupler[j], macSayisi: KariyerGecmisi.MinSoruMaci - 1);
            }
        }

        Assert.Null(v.Sec(1, Zorluk.Kolay));
    }

    private static readonly DateTime Hedef = new(2026, 12, 10);

    // ZenginVeri'de bütün hücreleri ünlü olan kolay tahta az: tekrar kuralı kolayda hemen esnerdi.
    // Kolay için 10 büyük kulübün her çifti ünlü hücre olan veri kullanılır.
    private static TestVerisi TekrarVerisi(Zorluk zorluk)
    {
        if (zorluk != Zorluk.Kolay) return ZenginVeri();

        var v = new TestVerisi();
        var kulupler = new[] { "141", "36", "281", "418", "131", "506", "5", "27", "31", "11" }
            .Select(id => v.Kulup(id, $"Kulup {id}")).ToArray();
        for (int i = 0; i < kulupler.Length; i++)
            for (int j = i + 1; j < kulupler.Length; j++)
                v.OyuncuEkle(kulupler[i], KademeEsigi, Kademe.Unlu, kulupler[j]);
        return v;
    }

    public static IEnumerable<object[]> Zorluklar() => Enum.GetValues<Zorluk>().Select(z => new object[] { z });

    [Theory]
    [MemberData(nameof(Zorluklar))]
    public void Sec_TekrarKurali_SonOnDortGunduHucreTekrarGelmez(Zorluk zorluk)
    {
        var veri = TekrarVerisi(zorluk);
        // 13 gün önceki ve 3 gün önceki tahtalar
        var gecmis = new[] { GecmisTahta(Hedef.AddDays(-13), veri.Sec(100, zorluk)!), GecmisTahta(Hedef.AddDays(-3), veri.Sec(101, zorluk)!) };
        var yasak = gecmis.SelectMany(Hucreler).ToHashSet();

        // Küçük test verisinde nadiren kural tutmayabilir (o zaman esner); tuttuğu her tahtada yasak hücre yoktur
        int kuralla = 0;
        for (int tohum = 0; tohum < 20; tohum++)
        {
            var (izgara, esnetme) = veri.Sec(tohum, zorluk, Hedef, gecmis);
            Assert.NotNull(izgara);
            if (esnetme != 0) continue;
            kuralla++;
            Assert.Empty(Hucreler(izgara!).Intersect(yasak));
        }
        Assert.True(kuralla >= 10, $"20 tohumdan sadece {kuralla} tanesinde kural tuttu");
    }

    [Theory]
    [MemberData(nameof(Zorluklar))]
    public void Sec_TekrarKurali_DunkuTahtaylaEnFazlaIkiOrtakBaslik(Zorluk zorluk)
    {
        var veri = TekrarVerisi(zorluk);
        var dun = GecmisTahta(Hedef.AddDays(-1), veri.Sec(200, zorluk)!);
        var dunkuBasliklar = dun.Satirlar.Concat(dun.Sutunlar).ToHashSet();

        for (int tohum = 0; tohum < 20; tohum++)
        {
            var (izgara, esnetme) = veri.Sec(tohum, zorluk, Hedef, new[] { dun });
            Assert.NotNull(izgara);
            Assert.Equal(0, esnetme);
            Assert.True(izgara!.Satirlar.Concat(izgara.Sutunlar).Select(Anahtar).Count(dunkuBasliklar.Contains) <= MaxDunkuOrtakBaslik);
        }
    }

    [Fact]
    public void Sec_TekrarKurali_OnDortGundenEskiTahtaKisitlamaz_GelecekTarihliDe()
    {
        var veri = ZenginVeri();
        var izgara = veri.Sec(7, Zorluk.Kolay)!;

        // Aynı tohumla geçmişsiz seçilen tahta, 14 gün önce ya da hedef günde/sonrasında sorulmuş olsa da aynen çıkar
        foreach (var tarih in new[] { Hedef.AddDays(-HucreTekrarGunu), Hedef, Hedef.AddDays(1) })
        {
            var (tekrar, esnetme) = veri.Sec(7, Zorluk.Kolay, Hedef, new[] { GecmisTahta(tarih, izgara) });
            Assert.Equal(0, esnetme);
            Assert.Equal(Hucreler(izgara), Hucreler(tekrar!));
        }
    }

    // Altı kulüp, her çift ünlü hücre: kolay tahta kurulur ama her tahta altı kulübü de kullanır
    private static (TestVerisi Veri, Gecmis Tumu) AltiKulupVerisi()
    {
        var v = new TestVerisi();
        var kulupler = new[]
        {
            v.Kulup("141", "Galatasaray"), v.Kulup("36", "Fenerbahce"), v.Kulup("281", "Manchester City"),
            v.Kulup("418", "Real Madrid"), v.Kulup("131", "FC Barcelona"), v.Kulup("506", "Juventus FC"),
        };
        for (int i = 0; i < kulupler.Length; i++)
            for (int j = i + 1; j < kulupler.Length; j++)
                v.OyuncuEkle(kulupler[i], KademeEsigi, Kademe.Unlu, kulupler[j]);

        // Bütün kulüpler hem satırda hem sütunda: 15 çiftin hepsi geçmiş hücre olur
        var anahtarlar = kulupler.Select(k => Anahtar("kulup", k.TransfermarktId)).ToList();
        return (v, new Gecmis(default, anahtarlar, anahtarlar));
    }

    [Theory]
    [InlineData(-10, 1)] // 10 gün önce: 14 günlük kural tutmaz, 7 güne inince kurulur
    [InlineData(-3, 2)]  // 3 gün önce: 7 günde de tutmaz, hücre kuralı kalkar
    [InlineData(-14, 0)] // 14 gün önce: kural kısıtlamaz
    public void Sec_TekrarKurali_SirayalaEsnetilir_TahtasizGunOlmaz(int gunFarki, int beklenenEsnetme)
    {
        var (veri, tumu) = AltiKulupVerisi();
        var gecmis = new[] { tumu with { Tarih = Hedef.AddDays(gunFarki) } };

        var (izgara, esnetme) = veri.Sec(1, Zorluk.Kolay, Hedef, gecmis);

        Assert.NotNull(izgara);
        Assert.Equal(beklenenEsnetme, esnetme);
    }

    [Fact]
    public void Sec_TekrarKurali_DunkuTahtaDaTutmazsa_KuralTamamenKalkar()
    {
        // Dünkü tahta altı kulübün hepsini kullandı (hücreleri değil, başlıkları): her tahta 6 ortak başlık taşır
        var (veri, tumu) = AltiKulupVerisi();
        var dun = new Gecmis(Hedef.AddDays(-1), tumu.Satirlar.Take(3).ToList(), tumu.Satirlar.Skip(3).ToList());

        var (izgara, esnetme) = veri.Sec(1, Zorluk.Kolay, Hedef, new[] { dun });

        Assert.NotNull(izgara);
        Assert.Equal(3, esnetme);
    }

    [Fact]
    public void Sec_TekrarKurali_HucreKuraliKalkincaDunkuTahtaKuraliKalir()
    {
        // 10 kulübün 45 çiftinin hepsi 3 gün önce sorulmuş: hücre kuralı 14 ve 7 günde tutmaz
        var veri = TekrarVerisi(Zorluk.Kolay);
        var anahtarlar = veri.Kulupler.Select(k => Anahtar("kulup", k.TransfermarktId)).ToList();
        var ucGunOnce = new Gecmis(Hedef.AddDays(-3), anahtarlar, anahtarlar);
        var dun = new Gecmis(Hedef.AddDays(-1), anahtarlar.Take(3).ToList(), anahtarlar.Skip(3).Take(3).ToList());
        var dunkuBasliklar = dun.Satirlar.Concat(dun.Sutunlar).ToHashSet();

        for (int tohum = 0; tohum < 20; tohum++)
        {
            var (izgara, esnetme) = veri.Sec(tohum, Zorluk.Kolay, Hedef, new[] { ucGunOnce, dun });
            Assert.NotNull(izgara);
            Assert.Equal(2, esnetme);
            Assert.True(izgara!.Satirlar.Concat(izgara.Sutunlar).Select(Anahtar).Count(dunkuBasliklar.Contains) <= MaxDunkuOrtakBaslik);
        }
    }

    [Fact]
    public void SoruVerisi_GecmisOlarakGeriOkunur()
    {
        var veri = ZenginVeri();
        var izgara = veri.Sec(5, Zorluk.Orta)!;

        // Postgrest soru_verisi'ni System.Text.Json ile çözer
        var json = System.Text.Json.JsonSerializer.Serialize(SoruVerisi(izgara));
        var kayit = System.Text.Json.JsonSerializer.Deserialize<IzgaraTahtaKaydi>(json)!;
        var gecmis = GecmisCoz(Hedef, kayit);

        Assert.Equal(izgara.Satirlar.Select(Anahtar), gecmis.Satirlar);
        Assert.Equal(izgara.Sutunlar.Select(Anahtar), gecmis.Sutunlar);
        Assert.Contains(gecmis.Satirlar.Concat(gecmis.Sutunlar), a => a.StartsWith("milli:"));
    }

    // ---------------- Yeni başlık türleri (Izgara-2) ----------------

    private const string Galatasaray = "141", ManchesterCity = "281";

    // ZenginVeri + lig, kıta, başarı ve transfer başlıkları. Tuzaklar: Manchester City'nin ligi Premier Lig (kulüp x kendi ligi
    // yasak) ve Afrika başlığı Galatasaray'ın bütün oyuncularını kapsıyor (kapsayan çift yasak).
    private static TestVerisi EkliVeri()
    {
        var v = ZenginVeri();
        var ingilizler = new[] { ManchesterCity, "31", "11" };
        foreach (var k in v.Kulupler.Where(k => ingilizler.Contains(k.TransfermarktId))) k.Lig = "GB1";

        HashSet<string> KulupOyunculari(IEnumerable<string> tmIdler, bool oynayan) => v.Kariyer
            .Where(k => v.Kulupler.Any(c => c.Id == k.KulupId && tmIdler.Contains(c.TransfermarktId)) && (!oynayan || k.SoruyaUygun))
            .Select(k => k.OyuncuId).ToHashSet();

        var butun = v.Kariyer.Select(k => k.OyuncuId).Distinct().OrderBy(o => int.Parse(o.Split('-')[1])).ToList();
        HashSet<string> Her(int n) => butun.Where((_, i) => i % n == 0).ToHashSet();

        v.Ek.Add(new(new Baslik(BaslikTipi.Lig, null, "GB1", "Premier Lig"), KulupOyunculari(ingilizler, false), KulupOyunculari(ingilizler, true)));
        var afrika = KulupOyunculari(new[] { Galatasaray }, false);
        v.Ek.Add(new(new Baslik(BaslikTipi.Kita, null, "Afrika", "Afrika"), afrika, afrika));
        v.Ek.Add(new(new Baslik(BaslikTipi.Basari, null, "sampiyonlar_ligi", "Şampiyonlar Ligi"), Her(2), Her(2)));
        v.Ek.Add(new(new Baslik(BaslikTipi.Basari, null, "dunya_kupasi", "Dünya Kupası"), Her(3), Her(3)));
        v.Ek.Add(new(new Baslik(BaslikTipi.Transfer, null, TransferAnahtari, TransferIsmi), Her(4), Her(4)));
        return v;
    }

    private static bool YeniTip(Baslik b) => b.Tip is not (BaslikTipi.Kulup or BaslikTipi.Milli);

    [Theory]
    [MemberData(nameof(TohumVeZorluklar))]
    public void Sec_YeniBasliklarla_TumKurallaraUyar(int tohum, Zorluk zorluk)
    {
        var veri = EkliVeri();

        var izgara = veri.SecEkli(tohum, zorluk);

        Assert.NotNull(izgara);
        var basliklar = izgara!.Satirlar.Concat(izgara.Sutunlar).ToList();
        var kulupDisi = basliklar.Where(b => b.Tip != BaslikTipi.Kulup).ToList();

        if (zorluk == Zorluk.Kolay)
        {
            Assert.Empty(kulupDisi);
            return;
        }

        // En fazla 2 kulüp dışı başlık, hepsi aynı eksende; milli takım dışındaki türlerden en fazla 1'er tane
        Assert.InRange(kulupDisi.Count, 1, MaxKulupDisiBaslik);
        Assert.False(izgara.Satirlar.Any(b => b.Tip != BaslikTipi.Kulup) && izgara.Sutunlar.Any(b => b.Tip != BaslikTipi.Kulup));
        Assert.All(kulupDisi.Where(YeniTip).GroupBy(b => b.Tip), g => Assert.Single(g));

        for (int s = 0; s < Boyut; s++)
        {
            for (int t = 0; t < Boyut; t++)
            {
                var (satir, sutun) = (izgara.Satirlar[s], izgara.Sutunlar[t]);
                var gercek = veri.Oyunculari(satir).Intersect(veri.Oyunculari(sutun)).Count();
                Assert.Equal(gercek, izgara.CevapSayilari[s * Boyut + t]);
                Assert.True(gercek >= MinCevap);
                Assert.Equal(veri.HucreKademesi(satir, sutun), izgara.HucreKademeleri[s * Boyut + t]);

                // Yasak çiftler: kulüp x kendi ligi ve kapsayan çift
                if (!YeniTip(satir) && !YeniTip(sutun)) continue;
                var kulup = satir.Tip == BaslikTipi.Kulup ? satir : sutun;
                var diger = satir.Tip == BaslikTipi.Kulup ? sutun : satir;
                Assert.False(diger.Tip == BaslikTipi.Lig && kulup.Lig == diger.TmId, $"{kulup.Isim} x kendi ligi");
                var (a, b) = (veri.Oyunculari(satir, true), veri.Oyunculari(sutun, true));
                Assert.True(2 * a.Intersect(b).Count() <= Math.Min(a.Count, b.Count), $"{satir.Isim} x {sutun.Isim} kapsayan çift");
            }
        }

        var dagilim = ZorlukDagilimi.Dagit(zorluk, Boyut * Boyut);
        foreach (var kademe in Enum.GetValues<Kademe>())
            Assert.Equal(dagilim.GetValueOrDefault(kademe), izgara.HucreKademeleri.Count(k => k == kademe));
    }

    [Fact]
    public void Sec_YeniBasliklar_OrtaVeZordaCikar_TuzakCiftlerHicCikmaz()
    {
        var veri = EkliVeri();
        var turler = new HashSet<BaslikTipi>();

        foreach (var zorluk in new[] { Zorluk.Orta, Zorluk.Zor })
        {
            var tahtalar = Enumerable.Range(0, 60).Select(t => veri.SecEkli(t, zorluk)!).ToList();
            turler.UnionWith(tahtalar.SelectMany(i => i.Satirlar.Concat(i.Sutunlar)).Select(b => b.Tip));

            foreach (var i in tahtalar)
            {
                var hucreler = Hucreler(i);
                Assert.DoesNotContain(hucreler, h => h.Item1 == "kulup:" + ManchesterCity && h.Item2 == "lig:GB1" || h.Item2 == "kulup:" + ManchesterCity && h.Item1 == "lig:GB1");
                Assert.DoesNotContain(hucreler, h => h.Item1 == "kita:Afrika" || h.Item2 == "kita:Afrika"
                    ? h.Item1 == "kulup:" + Galatasaray || h.Item2 == "kulup:" + Galatasaray : false);
            }
        }

        // Test verisinde Zor'da lig hücreleri hep ünlü çıkar (dağılıma zor uyar); türler iki modun toplamında aranır
        foreach (var tip in new[] { BaslikTipi.Milli, BaslikTipi.Lig, BaslikTipi.Kita, BaslikTipi.Basari, BaslikTipi.Transfer })
            Assert.Contains(tip, turler);
    }

    [Fact]
    public void Sec_EkBaslikVerilmezse_SadeceKulupVeMilliTakim()
    {
        // Ayar kapalıyken gece işi ek başlık vermez
        var veri = EkliVeri();
        foreach (var zorluk in Enum.GetValues<Zorluk>())
            for (int tohum = 0; tohum < 20; tohum++)
                Assert.All(veri.Sec(tohum, zorluk)!.Satirlar.Concat(veri.Sec(tohum, zorluk)!.Sutunlar),
                    b => Assert.True(b.Tip is BaslikTipi.Kulup or BaslikTipi.Milli));
    }

    [Theory]
    [InlineData(null, false)]
    [InlineData("", false)]
    [InlineData("false", false)]
    [InlineData("0", false)]
    [InlineData("true", true)]
    [InlineData("True", true)]
    [InlineData(" 1 ", true)]
    public void YeniBasliklarAcik_VarsayilanKapali(string? ayar, bool beklenen)
    {
        Assert.Equal(beklenen, YeniBasliklarAcik(ayar));
    }

    private static List<EkBaslik> EkKur(Dictionary<string, (HashSet<string>, HashSet<string>)>? ligler = null) =>
        EkBasliklariKur(
            ligler ?? new() { ["GB1"] = (new() { "a", "b" }, new() { "a" }), ["XX9"] = (new() { "c" }, new()) },
            new Dictionary<string, string> { ["a"] = "Senegal", ["b"] = "France", ["c"] = "Brazil" },
            new Dictionary<string, string> { ["Senegal"] = "Afrika", ["France"] = "Avrupa", ["Brazil"] = "Güney Amerika" },
            new Dictionary<string, (string, HashSet<string>)>
            {
                ["sampiyonlar_ligi"] = ("Şampiyonlar Ligi", new() { "a" }),
                ["premier_lig_sampiyonu"] = ("Premier Lig şampiyonu", new() { "b" }),
            },
            new HashSet<string> { "b" });

    [Fact]
    public void EkBasliklariKur_TurleriVeKurallari()
    {
        var ek = EkKur();
        var anahtarlar = ek.Select(e => Anahtar(e.Baslik)).ToList();

        // Bilinen 6 lig dışındaki lig, Avrupa, lig şampiyonlukları ve boş kıtalar çıkmaz
        Assert.Equal(new[] { "lig:GB1", "kita:Afrika", "kita:Güney Amerika", "basari:sampiyonlar_ligi", "transfer:" + TransferAnahtari }, anahtarlar);

        var lig = ek.Single(e => e.Baslik.Tip == BaslikTipi.Lig);
        Assert.Equal("Premier Lig", lig.Baslik.Isim);
        Assert.NotNull(lig.Baslik.LogoUrl);
        Assert.Equal(new HashSet<string> { "a" }, lig.Oynayanlar);
        Assert.NotNull(ek.Single(e => e.Baslik.Tip == BaslikTipi.Basari).Baslik.LogoUrl);
        Assert.All(ek.Where(e => e.Baslik.Tip is BaslikTipi.Kita or BaslikTipi.Transfer), e => Assert.Null(e.Baslik.LogoUrl));
        Assert.Equal(new HashSet<string> { "a" }, ek.Single(e => e.Baslik.TmId == "Afrika").Oyuncular);
    }

    [Fact]
    public void EkBasliklariKur_SezonTablosuBoskenLigBasligiYok()
    {
        var ek = EkKur(new());
        Assert.DoesNotContain(ek, e => e.Baslik.Tip == BaslikTipi.Lig);
        Assert.Contains(ek, e => e.Baslik.Tip == BaslikTipi.Kita);
    }

    [Fact]
    public void SoruVerisi_TipVeAciklamaTasir()
    {
        var veri = EkliVeri();
        var izgara = Enumerable.Range(0, 60).Select(t => veri.SecEkli(t, Zorluk.Orta)!)
            .First(i => i.Satirlar.Concat(i.Sutunlar).Any(YeniTip));

        var json = System.Text.Json.JsonSerializer.Serialize(SoruVerisi(izgara));
        using var belge = System.Text.Json.JsonDocument.Parse(json);
        var basliklar = belge.RootElement.GetProperty("satirlar").EnumerateArray().Concat(belge.RootElement.GetProperty("sutunlar").EnumerateArray()).ToList();

        Assert.All(basliklar, b => Assert.False(string.IsNullOrEmpty(b.GetProperty("aciklama").GetString())));
        var yeni = basliklar.First(b => b.GetProperty("tip").GetString() is "lig" or "kita" or "basari" or "transfer");
        Assert.Equal(JsonValueKind(yeni.GetProperty("id")), System.Text.Json.JsonValueKind.Null);

        // Tekrar kuralı yeni türleri de anahtarıyla tanır
        var kayit = System.Text.Json.JsonSerializer.Deserialize<IzgaraTahtaKaydi>(json)!;
        Assert.Equal(izgara.Satirlar.Concat(izgara.Sutunlar).Select(Anahtar),
            GecmisCoz(Hedef, kayit).Satirlar.Concat(GecmisCoz(Hedef, kayit).Sutunlar));
    }

    private static System.Text.Json.JsonValueKind JsonValueKind(System.Text.Json.JsonElement e) => e.ValueKind;

    // ---------------- Yasaklı içerik (058) ----------------

    private const string Israil = "3554";

    [Fact]
    public void Sec_ZordaYasakliUlkeninMilliTakimi_BaslikOlmaz_OyunculariCevapKalir()
    {
        var veri = ZenginVeri();
        // İsrail (zor seviyenin milli takımlarından) her listedeki kulüpte 4 ünlü oyuncuyla temsil ediliyor
        foreach (var kulup in veri.Kulupler.Where(k => k.TransfermarktId is not ("130" or Villarreal)).ToList())
            veri.OyuncuEkle(kulup, 4, Kademe.Unlu, milliTmId: Israil, milliIsim: "Israel");
        var yasakli = new YasakliIcerik(Array.Empty<string>(), new[] { "Israel" });

        bool suzgecsizCikti = false;
        for (int tohum = 0; tohum < 40; tohum++)
        {
            var izgara = new IzgaraSoruSecici(new Random(tohum), yasakli).Sec(Zorluk.Zor, veri.Kulupler, veri.Kariyer, veri.MilliKariyer, veri.Kademeler);
            Assert.NotNull(izgara);
            Assert.DoesNotContain(izgara!.Satirlar.Concat(izgara.Sutunlar), b => b.TmId == Israil);
            suzgecsizCikti |= veri.Sec(tohum, Zorluk.Zor)!.Satirlar.Concat(veri.Sec(tohum, Zorluk.Zor)!.Sutunlar).Any(b => b.TmId == Israil);
        }
        Assert.True(suzgecsizCikti, "Kontrol: süzgeç olmadan İsrail başlığı hiç çıkmadı, test bir şey göstermiyor");

        // İsrail uyruklu oyuncular kulüp hücrelerinin cevabı olmaya devam eder (oyuncular süzülmez)
        var israilliler = veri.MilliKariyer.Where(m => m.MilliTakimTmId == Israil).Select(m => m.OyuncuId).ToHashSet();
        Assert.Equal(veri.Kariyer.Count, yasakli.Suz(veri.Kariyer).Count);
        Assert.NotEmpty(israilliler);
    }

    [Fact]
    public void Sec_HucreninCevaplariYasakliOyuncularsa_HucreKurulmaz()
    {
        var v = new TestVerisi();
        var kulupler = new[]
        {
            v.Kulup("141", "Galatasaray"), v.Kulup("36", "Fenerbahce"), v.Kulup("281", "Manchester City"),
            v.Kulup("418", "Real Madrid"), v.Kulup("131", "FC Barcelona"), v.Kulup("506", "Juventus FC"),
        };
        for (int i = 0; i < kulupler.Length; i++)
            for (int j = i + 1; j < kulupler.Length; j++)
                v.OyuncuEkle(kulupler[i], MinCevap, Kademe.Unlu, kulupler[j]);
        // Galatasaray x Fenerbahçe hücresinin bütün cevapları yasaklı
        var gs = v.Oyunculari(new Baslik(BaslikTipi.Kulup, kulupler[0].Id, "141", "Galatasaray"));
        var fb = v.Oyunculari(new Baslik(BaslikTipi.Kulup, kulupler[1].Id, "36", "Fenerbahce"));
        var yasakli = new YasakliIcerik(gs.Intersect(fb), Array.Empty<string>());
        // Gece işi gibi: kariyer ve kademeler süzülür
        var kariyer = yasakli.Suz(v.Kariyer);
        var kademeler = v.Kademeler.Where(k => !yasakli.OyuncuYasakli(k.Key)).ToDictionary(k => k.Key, k => k.Value);

        static bool KarsiEksende(Izgara i) =>
            (i.Satirlar.Any(b => b.TmId == "141") && i.Sutunlar.Any(b => b.TmId == "36")) ||
            (i.Satirlar.Any(b => b.TmId == "36") && i.Sutunlar.Any(b => b.TmId == "141"));

        bool suzgecsizCikti = false;
        for (int tohum = 0; tohum < 40; tohum++)
        {
            var izgara = new IzgaraSoruSecici(new Random(tohum), yasakli).Sec(Zorluk.Kolay, v.Kulupler, kariyer, v.MilliKariyer, kademeler);
            Assert.NotNull(izgara);
            Assert.False(KarsiEksende(izgara!), $"Tohum {tohum}: cevapları yasaklı hücre kuruldu");
            suzgecsizCikti |= KarsiEksende(v.Sec(tohum, Zorluk.Kolay)!);
        }
        Assert.True(suzgecsizCikti, "Kontrol: süzgeç olmadan Galatasaray x Fenerbahçe hücresi hiç kurulmadı");
    }
}
