using ScoutIQ.API.Oyunlar;
using static ScoutIQ.API.Oyunlar.BingoSoruSecici;

namespace ScoutIQ.API.Tests;

public class BingoSoruSeciciTests
{
    // Testler için küçük bir futbol dünyası: kategoriler ve onlara uyan oyuncular
    private sealed class TestVerisi
    {
        public Dictionary<Kategori, (HashSet<string> Oyuncular, HashSet<string> Oynayanlar)> Kategoriler { get; } = new();
        public Dictionary<string, Kademe> Kademeler { get; } = new();
        // Desteye ek oyuncu olarak girebilen (üst sıralardaki) bilinen oyuncular
        public HashSet<string> EkBilinenler { get; } = new();
        private int _oyuncuNo;

        public Kategori Kategori(KategoriTipi tip, string anahtar, bool basAlti = false, string? lig = null, string? kita = null)
        {
            var k = new Kategori(tip, anahtar, $"{tip} {anahtar}", BasAlti: basAlti, Lig: lig, Kita: kita);
            Kategoriler[k] = (new HashSet<string>(), new HashSet<string>());
            return k;
        }

        // Verilen kategorilerin hepsine uyan "adet" kadar yeni oyuncu ekler. kademe null: havuz dışı.
        // oynadi false: kategoride kaydı var ama yeterince maça çıkmamış (sadece cevap olarak kabul edilir).
        // Bilinen oyuncular üst sıralardadır (ek oyuncu olabilir); altSira true ise değildir.
        public void OyuncuEkle(int adet, Kademe? kademe, bool oynadi, params Kategori[] kategoriler) =>
            OyuncuEkle(adet, kademe, oynadi, false, kategoriler);

        public void OyuncuEkle(int adet, Kademe? kademe, bool oynadi, bool altSira, params Kategori[] kategoriler)
        {
            for (int i = 0; i < adet; i++)
            {
                var id = $"oyuncu-{++_oyuncuNo}";
                foreach (var k in kategoriler)
                {
                    Kategoriler[k].Oyuncular.Add(id);
                    if (oynadi) Kategoriler[k].Oynayanlar.Add(id);
                }
                if (kademe != null) Kademeler[id] = kademe.Value;
                if (kademe == Kademe.Bilinen && !altSira) EkBilinenler.Add(id);
            }
        }

        public List<Aday> Adaylar() => Kategoriler.Select(k => new Aday(k.Key, k.Value.Oyuncular, k.Value.Oynayanlar)).ToList();

        public BingoKarti? Sec(int tohum, bool yeniKategoriler = false) =>
            new BingoSoruSecici(new Random(tohum), yeniKategoriler).Sec(Adaylar(), Kademeler, EkBilinenler);
    }

    // Her tipten fazlasıyla kategori (9 büyük, 4 baş altı kulüp); her kategoride her kademeden oyuncu,
    // bazıları iki kategoriye birden uyar
    private static TestVerisi ZenginVeri()
    {
        var v = new TestVerisi();
        var kategoriler = new List<Kategori>();
        for (int i = 0; i < 9; i++) kategoriler.Add(v.Kategori(KategoriTipi.Kulup, $"k{i}"));
        for (int i = 0; i < 4; i++) kategoriler.Add(v.Kategori(KategoriTipi.Kulup, $"basalti{i}", basAlti: true));
        for (int i = 0; i < 6; i++) kategoriler.Add(v.Kategori(KategoriTipi.Milli, $"m{i}"));
        for (int i = 0; i < 3; i++) kategoriler.Add(v.Kategori(KategoriTipi.Lig, $"l{i}"));
        for (int i = 0; i < 6; i++) kategoriler.Add(v.Kategori(KategoriTipi.Basari, $"b{i}"));

        for (int i = 0; i < kategoriler.Count; i++)
        {
            foreach (var kademe in Enum.GetValues<Kademe>())
            {
                v.OyuncuEkle(3, kademe, true, kategoriler[i]);
                v.OyuncuEkle(1, kademe, true, kategoriler[i], kategoriler[(i + 5) % kategoriler.Count]);
            }
            // Tuzaklar: havuz dışı oyuncu, yeterince maça çıkmamış ünlü oyuncu ve alt sıralardaki bilinen oyuncu desteye girmemeli
            v.OyuncuEkle(2, null, true, kategoriler[i]);
            v.OyuncuEkle(1, Kademe.Unlu, false, kategoriler[i]);
            v.OyuncuEkle(3, Kademe.Bilinen, true, true, kategoriler[i]);
        }
        return v;
    }

    public static IEnumerable<object[]> Tohumlar() => Enumerable.Range(0, 60).Select(t => new object[] { t });

    [Theory]
    [MemberData(nameof(Tohumlar))]
    public void Sec_HerTohumda_TumKurallaraUyar(int tohum)
    {
        var veri = ZenginVeri();

        var kart = veri.Sec(tohum);

        Assert.NotNull(kart);
        Assert.Equal(HucreSayisi, kart!.Hucreler.Count);
        Assert.Equal(HucreSayisi, kart.Hucreler.Distinct().Count());
        foreach (var (tip, adet) in KartDagilimi)
            Assert.Equal(adet, kart.Hucreler.Count(h => h.Tip == tip));

        // Kulüpler: en fazla MaxBasAltiKulup baş altı kulüp, kalanı büyük kulüp
        Assert.True(kart.Hucreler.Count(h => h.BasAlti) <= MaxBasAltiKulup, "Kartta fazla baş altı kulüp var");

        // Deste: 32 farklı havuz oyuncusu, sadece ünlü ve üst sıralardaki bilinen; az bilinen (diğer) oyuncu yok
        Assert.Equal(DesteBoyutu, kart.Deste.Count);
        Assert.Equal(DesteBoyutu, kart.Deste.Distinct().Count());
        Assert.All(kart.Deste, o => Assert.True(veri.Kademeler.ContainsKey(o), $"Havuz dışı oyuncu destede: {o}"));
        Assert.All(kart.Deste, o => Assert.NotEqual(Kademe.Diger, veri.Kademeler[o]));
        Assert.All(kart.Deste.Where(o => veri.Kademeler[o] == Kademe.Bilinen),
            o => Assert.True(veri.EkBilinenler.Contains(o), $"Alt sıralardaki bilinen oyuncu destede: {o}"));

        // Deste ünlü ağırlıklı: en az MinUnluSayisi (26) ünlü
        Assert.True(kart.Deste.Count(o => veri.Kademeler[o] == Kademe.Unlu) >= MinUnluSayisi, "Destede yeterli ünlü yok");

        // Eşleşmeler doğru: oyuncunun uyduğu bütün kutular, sadece onlar
        for (int i = 0; i < DesteBoyutu; i++)
        {
            var beklenen = Enumerable.Range(0, HucreSayisi).Where(h => veri.Kategoriler[kart.Hucreler[h]].Oyuncular.Contains(kart.Deste[i]));
            Assert.Equal(beklenen, kart.Eslesmeler[i]);
        }

        // Kutuya uymayan oyuncu az: tam UymayanSayisi kadar
        Assert.Equal(UymayanSayisi, kart.Eslesmeler.Count(e => e.Length == 0));

        // Ek oyuncular kutulara dengeli dağılır: her kutuya destede en az 2 oyuncu uyar
        for (int h = 0; h < HucreSayisi; h++)
            Assert.True(kart.Eslesmeler.Count(e => e.Contains(h)) >= 2, $"{h}. kutuya destede 2'den az oyuncu uyuyor");

        // Kart doldurulabilir: her kutuya desteden ayrı bir oyuncu atanabilir, sadece ünlü oyuncularla bile
        Assert.True(TamEslesmeVar(kart), "Kart desteden doldurulamıyor");
        Assert.True(TamEslesmeVar(kart, o => veri.Kademeler[kart.Deste[o]] == Kademe.Unlu), "Kart ünlü oyuncularla doldurulamıyor");
    }

    // Kutular ile oyuncular arasında herkese ayrı oyuncu düşen bir eşleşme var mı (artırımlı yol)
    private static bool TamEslesmeVar(BingoKarti kart, Func<int, bool>? oyuncuFiltresi = null)
    {
        var kutununOyuncusu = new int?[HucreSayisi];
        bool Yerlestir(int oyuncu, HashSet<int> gezilen)
        {
            foreach (var h in kart.Eslesmeler[oyuncu])
            {
                if (!gezilen.Add(h)) continue;
                if (kutununOyuncusu[h] == null || Yerlestir(kutununOyuncusu[h]!.Value, gezilen))
                {
                    kutununOyuncusu[h] = oyuncu;
                    return true;
                }
            }
            return false;
        }
        for (int o = 0; o < kart.Deste.Count; o++)
            if (oyuncuFiltresi == null || oyuncuFiltresi(o)) Yerlestir(o, new HashSet<int>());
        return kutununOyuncusu.All(o => o != null);
    }

    [Fact]
    public void Sec_AyniTohumla_AyniKartiSecer()
    {
        var veri = ZenginVeri();

        var ilk = veri.Sec(42)!;
        var ikinci = veri.Sec(42)!;

        Assert.Equal(ilk.Hucreler, ikinci.Hucreler);
        Assert.Equal(ilk.Deste, ikinci.Deste);
    }

    [Fact]
    public void Sec_FarkliTohumlarla_FarkliKartlarSecer()
    {
        var veri = ZenginVeri();

        var kartlar = Enumerable.Range(0, 20)
            .Select(t => string.Join("|", veri.Sec(t)!.Hucreler.Select(h => h.Anahtar)))
            .ToHashSet();

        Assert.True(kartlar.Count > 1, "Her gün aynı kart seçiliyor");
    }

    [Fact]
    public void Sec_MacaCikmayanOyuncu_DesteyeGirmez_AmaEslesmedeSayilir()
    {
        var veri = ZenginVeri();
        var oynamayanlar = veri.Kategoriler.Values.SelectMany(k => k.Oyuncular.Except(k.Oynayanlar)).ToHashSet();

        for (int tohum = 0; tohum < 20; tohum++)
            Assert.DoesNotContain(veri.Sec(tohum)!.Deste, oynamayanlar.Contains);
    }

    [Fact]
    public void Sec_YeterliKategoriYoksa_NullDoner()
    {
        var veri = ZenginVeri();
        // Lig kategorilerinden biri kalsın: kart 2 lig ister
        foreach (var k in veri.Kategoriler.Keys.Where(k => k.Tip == KategoriTipi.Lig).Skip(1).ToList())
            veri.Kategoriler.Remove(k);

        Assert.Null(veri.Sec(1));
    }

    [Fact]
    public void Sec_BilinenOyuncuYoksa_DesteUnlulerdenKurulur()
    {
        var veri = ZenginVeri();
        // Üst sıralarda bilinen oyuncu kalmasın: ek oyuncuların eksiği ünlülerden tamamlanır
        veri.EkBilinenler.Clear();

        var kart = veri.Sec(1);

        Assert.NotNull(kart);
        Assert.All(kart!.Deste, o => Assert.Equal(Kademe.Unlu, veri.Kademeler[o]));
    }

    [Fact]
    public void Sec_UnluOyuncuYoksa_NullDoner()
    {
        var veri = ZenginVeri();
        // Ünlü oyuncu kalmasın: kartı dolduran 12 oyuncunun hepsi ünlü olmalı
        foreach (var id in veri.Kademeler.Where(k => k.Value == Kademe.Unlu).Select(k => k.Key).ToList())
            veri.Kademeler.Remove(id);

        Assert.Null(veri.Sec(1));
    }

    [Fact]
    public void Sec_UnluOyuncusuOlmayanKategori_KartaGirmez()
    {
        var veri = ZenginVeri();
        // Sadece bilinen ve az bilinen oyuncuların oynadığı bir kulüp: hiçbir tohumda karta girmemeli
        var gizli = veri.Kategori(KategoriTipi.Kulup, "unlusuz");
        veri.OyuncuEkle(20, Kademe.Bilinen, true, gizli);
        veri.OyuncuEkle(20, Kademe.Diger, true, gizli);

        for (int tohum = 0; tohum < 40; tohum++)
            Assert.DoesNotContain(gizli, veri.Sec(tohum)!.Hucreler);
    }

    [Fact]
    public void Sec_BasAltiKulup_BazenCikar_AmaEnFazlaBirTane()
    {
        var veri = ZenginVeri();

        var sayilar = Enumerable.Range(0, 40).Select(t => veri.Sec(t)!.Hucreler.Count(h => h.BasAlti)).ToList();

        Assert.Contains(sayilar, s => s == 0);
        Assert.Contains(sayilar, s => s == MaxBasAltiKulup);
        Assert.All(sayilar, s => Assert.True(s <= MaxBasAltiKulup));
    }

    [Fact]
    public void Sec_BuyukKulupYetmezse_NullDoner()
    {
        var veri = ZenginVeri();
        // 2 büyük kulüp kalsın: kart en az 3 büyük kulüp ister (4 kulübün en fazla 1'i baş altı)
        foreach (var k in veri.Kategoriler.Keys.Where(k => k.Tip == KategoriTipi.Kulup && !k.BasAlti).Skip(2).ToList())
            veri.Kategoriler.Remove(k);

        Assert.Null(veri.Sec(1));
    }

    [Fact]
    public void KartDagilimi_OnIkiKutu()
    {
        Assert.Equal(12, HucreSayisi);
        Assert.Equal(HucreSayisi, KartDagilimi.Values.Sum());
        Assert.Equal(32, DesteBoyutu);
        Assert.Equal(26, MinUnluSayisi);
    }

    [Fact]
    public void Sec_KutuyaUymayanOyuncuYoksa_NullDoner()
    {
        // Her oyuncu her kategoriye uyar: kutuya uymayan oyuncu bulunamaz
        var v = new TestVerisi();
        var kategoriler = new List<Kategori>();
        foreach (var (tip, adet) in KartDagilimi)
            for (int i = 0; i < adet; i++) kategoriler.Add(v.Kategori(tip, $"{tip}{i}"));
        v.OyuncuEkle(20, Kademe.Unlu, true, kategoriler.ToArray());
        v.OyuncuEkle(20, Kademe.Bilinen, true, kategoriler.ToArray());

        Assert.Null(v.Sec(1));
    }

    // ---------------- Lig kutusu ve kapsama kuralı (2 Aralık 2026 kararı) ----------------

    [Fact]
    public void LigAdaylari_KumeDusmusKulupteOynayan_LigKutusunaUymaz()
    {
        // izgara_lig_oyunculari maçları turnuvaya göre sayar: bugün Premier Lig'de olan ama oyuncu oradayken ikinci ligde
        // olan kulüpte oynanan maçlar GB2'dedir, GB1'in oyuncuları arasında yoktur. Kulübün bugünkü ligine bakılmaz.
        var ligOyunculari = new Dictionary<string, (HashSet<string> Oyuncular, HashSet<string> Oynayanlar)>
        {
            ["GB1"] = (new() { "pl-25-mac", "pl-1-mac" }, new() { "pl-25-mac" }),
            ["GB2"] = (new() { "dusen-kulupte" }, new() { "dusen-kulupte" }),
        };

        var adaylar = LigAdaylari(ligOyunculari);

        // Sadece Bingo'nun ligleri kategori olur, verisi olmayan lig çıkmaz
        var gb1 = Assert.Single(adaylar);
        Assert.Equal(KategoriTipi.Lig, gb1.Kategori.Tip);
        Assert.Equal("GB1", gb1.Kategori.Anahtar);
        Assert.DoesNotContain("dusen-kulupte", gb1.Oyuncular);
        // 1 lig maçı cevap olarak yeter ama desteye girmez; MinLigMaci ve üstü desteye girer
        Assert.Contains("pl-1-mac", gb1.Oyuncular);
        Assert.DoesNotContain("pl-1-mac", gb1.Oynayanlar);
        Assert.Contains("pl-25-mac", gb1.Oynayanlar);
        Assert.Equal(20, MinLigMaci);
    }

    // 6 lig; her ligde 2 büyük kulüp, 2 ligde birer baş altı kulüp; 6 milli takım; 6 lig şampiyonluğu ve 3 başka başarı.
    // Kategorilerin oyuncuları ortak değil: genel kesişim kuralı hiç devreye girmez, sadece lig kuralı denenir.
    private static TestVerisi LigliVeri()
    {
        var v = new TestVerisi();
        var kategoriler = new List<Kategori>();
        string[] ligler = { "TR1", "GB1", "ES1", "IT1", "L1", "FR1" };
        foreach (var lig in ligler)
        {
            kategoriler.Add(v.Kategori(KategoriTipi.Lig, lig));
            for (int i = 0; i < 2; i++) kategoriler.Add(v.Kategori(KategoriTipi.Kulup, $"{lig}-k{i}", lig: lig));
        }
        kategoriler.Add(v.Kategori(KategoriTipi.Kulup, "GB1-basalti", basAlti: true, lig: "GB1"));
        kategoriler.Add(v.Kategori(KategoriTipi.Kulup, "ES1-basalti", basAlti: true, lig: "ES1"));
        for (int i = 0; i < 6; i++) kategoriler.Add(v.Kategori(KategoriTipi.Milli, $"m{i}"));
        foreach (var anahtar in LigSampiyonluklari.Keys.Concat(new[] { "sampiyonlar_ligi", "dunya_kupasi", "ballon_dor" }))
            kategoriler.Add(v.Kategori(KategoriTipi.Basari, anahtar));

        foreach (var k in kategoriler)
        {
            v.OyuncuEkle(4, Kademe.Unlu, true, k);
            v.OyuncuEkle(2, Kademe.Bilinen, true, k);
        }
        return v;
    }

    private static bool LigKurali(Kategori a, Kategori b) =>
        a.Tip != b.Tip && KategoriLigi(a) != null && KategoriLigi(a) == KategoriLigi(b);

    [Fact]
    public void KategoriLigi_KulupLigVeLigSampiyonlugu()
    {
        Assert.Equal("GB1", KategoriLigi(new Kategori(KategoriTipi.Lig, "GB1", "Premier Lig")));
        Assert.Equal("GB1", KategoriLigi(new Kategori(KategoriTipi.Kulup, "631", "Chelsea", Lig: "GB1")));
        Assert.Equal("GB1", KategoriLigi(new Kategori(KategoriTipi.Basari, "premier_lig_sampiyonu", "Premier Lig şampiyonu")));
        Assert.Null(KategoriLigi(new Kategori(KategoriTipi.Basari, "sampiyonlar_ligi", "Şampiyonlar Ligi")));
        Assert.Null(KategoriLigi(new Kategori(KategoriTipi.Milli, "3299", "İngiltere")));
    }

    [Fact]
    public void Kapsayan_LigKurali()
    {
        var bos = new HashSet<string>();
        var chelsea = new Kategori(KategoriTipi.Kulup, "631", "Chelsea", Lig: "GB1");
        var arsenal = new Kategori(KategoriTipi.Kulup, "11", "Arsenal", Lig: "GB1");
        var real = new Kategori(KategoriTipi.Kulup, "418", "Real Madrid", Lig: "ES1");
        var premierLig = new Kategori(KategoriTipi.Lig, "GB1", "Premier Lig");
        var laLiga = new Kategori(KategoriTipi.Lig, "ES1", "La Liga");
        var plSampiyonu = new Kategori(KategoriTipi.Basari, "premier_lig_sampiyonu", "Premier Lig şampiyonu");
        var cl = new Kategori(KategoriTipi.Basari, "sampiyonlar_ligi", "Şampiyonlar Ligi");

        Assert.True(Kapsayan(chelsea, premierLig, bos, bos));     // kulüp x kulübün ligi
        Assert.True(Kapsayan(plSampiyonu, premierLig, bos, bos)); // lig şampiyonluğu x o lig
        Assert.True(Kapsayan(plSampiyonu, chelsea, bos, bos));    // lig şampiyonluğu x o ligin kulübü
        Assert.False(Kapsayan(chelsea, arsenal, bos, bos));       // aynı ligden iki kulüp olabilir
        Assert.False(Kapsayan(real, premierLig, bos, bos));
        Assert.False(Kapsayan(plSampiyonu, laLiga, bos, bos));
        Assert.False(Kapsayan(cl, real, bos, bos));
        Assert.False(Kapsayan(premierLig, laLiga, bos, bos));
    }

    [Fact]
    public void Kapsayan_KesisimKucukHavuzunYarisindanFazlaysa()
    {
        var a = new Kategori(KategoriTipi.Basari, "ballon_dor", "Ballon d'Or");
        var b = new Kategori(KategoriTipi.Kulup, "418", "Real Madrid");
        var kucuk = new HashSet<string> { "1", "2", "3", "4" };

        // 4 kişilik havuzun 3'ü ortak: kapsar; 2'si ortak (tam yarısı): kapsamaz
        Assert.True(Kapsayan(a, b, kucuk, new HashSet<string> { "1", "2", "3", "9", "10", "11" }));
        Assert.False(Kapsayan(a, b, kucuk, new HashSet<string> { "1", "2", "9", "10", "11" }));
        Assert.Equal(0.75, KesisimOrani(kucuk, new HashSet<string> { "1", "2", "3", "9" }));
        Assert.False(Kapsayan(a, b, new HashSet<string>(), kucuk));
    }

    public static IEnumerable<object[]> LigTohumlari() => Enumerable.Range(0, 40).Select(t => new object[] { t });

    [Theory]
    [MemberData(nameof(LigTohumlari))]
    public void Sec_KapsayanCift_AyniKartaKonmaz_KartYineDoldurulur(int tohum)
    {
        var v = LigliVeri();

        var kart = v.Sec(tohum);

        Assert.NotNull(kart);
        var h = kart!.Hucreler;
        for (int i = 0; i < h.Count; i++)
            for (int j = i + 1; j < h.Count; j++)
                Assert.False(LigKurali(h[i], h[j]), $"Kapsayan çift aynı kartta: {h[i].Isim} x {h[j].Isim}");

        // Bugünkü kurallar korunur: dağılım, baş altı sınırı, kart desteden doldurulabilir
        foreach (var (tip, adet) in KartDagilimi)
            Assert.Equal(adet, h.Count(x => x.Tip == tip));
        Assert.True(h.Count(x => x.BasAlti) <= MaxBasAltiKulup);
        Assert.Equal(DesteBoyutu, kart.Deste.Count);
        Assert.True(TamEslesmeVar(kart), "Kart desteden doldurulamıyor");
        Assert.True(TamEslesmeVar(kart, o => v.Kademeler[kart.Deste[o]] == Kademe.Unlu), "Kart ünlü oyuncularla doldurulamıyor");
    }

    [Fact]
    public void Sec_AyniLigdenIkiKulup_AyniKartaGirebilir()
    {
        var v = LigliVeri();

        bool goruldu = Enumerable.Range(0, 60).Any(t => v.Sec(t)!.Hucreler
            .Where(x => x.Tip == KategoriTipi.Kulup).GroupBy(x => x.Lig).Any(g => g.Count() > 1));

        Assert.True(goruldu, "Aynı ligden iki kulüp hiç aynı karta girmedi: lig kuralı kulüp çiftlerini de engelliyor olabilir");
    }

    [Fact]
    public void Sec_DesteHavuzuCokOrtakCift_AyniKartaKonmaz_HavuzDisiOrtaklikEngellemez()
    {
        var v = ZenginVeri();
        // Ballon d'Or kazananlarının çoğu bu kulüpte oynamış: deste havuzunda 11 kişinin 10'u ortak
        var ballon = v.Kategori(KategoriTipi.Basari, "ballon");
        var dev = v.Kategori(KategoriTipi.Kulup, "dev");
        v.OyuncuEkle(10, Kademe.Unlu, true, ballon, dev);
        v.OyuncuEkle(1, Kademe.Unlu, true, ballon);
        v.OyuncuEkle(10, Kademe.Unlu, true, dev);
        // Bu çiftin ortak oyuncuları desteye giremeyen oyuncular (diğer kademe, alt sıradaki bilinen, maçı az ünlü)
        var milli = v.Kategori(KategoriTipi.Milli, "mx");
        var kulup = v.Kategori(KategoriTipi.Kulup, "kx");
        v.OyuncuEkle(10, Kademe.Diger, true, milli, kulup);
        v.OyuncuEkle(5, Kademe.Bilinen, true, true, milli, kulup);
        v.OyuncuEkle(5, Kademe.Unlu, false, milli, kulup);
        v.OyuncuEkle(4, Kademe.Unlu, true, milli);
        v.OyuncuEkle(4, Kademe.Unlu, true, kulup);

        var kartlar = Enumerable.Range(0, 150).Select(t => v.Sec(t)!).ToList();

        Assert.DoesNotContain(kartlar, k => k.Hucreler.Contains(ballon) && k.Hucreler.Contains(dev));
        Assert.Contains(kartlar, k => k.Hucreler.Contains(ballon));
        Assert.Contains(kartlar, k => k.Hucreler.Contains(dev));
        Assert.Contains(kartlar, k => k.Hucreler.Contains(milli) && k.Hucreler.Contains(kulup));
    }

    [Fact]
    public void KulupLigleri_EnCokSezonGecirdigiLig()
    {
        var satirlar = new List<(string, int, string)>();
        void Sezonlar(string kulup, string lig, int ilk, int son, int oyuncu = 3)
        {
            for (int s = ilk; s <= son; s++)
                for (int o = 0; o < oyuncu; o++) satirlar.Add((kulup, s, lig));
        }
        // Kulüp 1: 15 sezon Premier Lig, 3 sezon ikinci lig (sayılmaz), bugün kayıtta yanlışlıkla ikinci ligde
        Sezonlar("1", "GB1", 2000, 2014);
        Sezonlar("1", "GB2", 2015, 2017, oyuncu: 30);
        // Kulüp 2: bugün Süper Lig'de ama sezonlarının çoğu La Liga'da (satır sayısı değil sezon sayısı önemli)
        Sezonlar("2", "ES1", 2000, 2009, oyuncu: 1);
        Sezonlar("2", "TR1", 2010, 2014, oyuncu: 30);
        // Kulüp 3: eşit sezon: bugünkü ligi seçilir
        Sezonlar("3", "IT1", 2000, 2004);
        Sezonlar("3", "FR1", 2005, 2009);
        // Kulüp 4: eşit sezon, bugünkü ligi eşitlerden biri değil: kod sırasıyla ilki
        Sezonlar("4", "IT1", 2000, 2004);
        Sezonlar("4", "FR1", 2005, 2009);

        var bugunku = new Dictionary<string, string?> { ["1"] = "GB2", ["2"] = "TR1", ["3"] = "FR1", ["4"] = null, ["5"] = "L1" };

        var ligler = KulupLigleri(satirlar, bugunku);

        Assert.Equal("GB1", ligler["1"]);
        Assert.Equal("ES1", ligler["2"]);
        Assert.Equal("FR1", ligler["3"]);
        Assert.Equal("FR1", ligler["4"]);
        Assert.Equal("L1", ligler["5"]); // sezon satırı yok: bugünkü ligi
    }

    // ---------------- Kıta ve 80 M€+ transfer kutuları (Bingo-2, 2 Aralık 2026 kararı) ----------------

    [Fact]
    public void YeniKategoriAdaylari_KitaUyrugaTransferBedeleGore()
    {
        var uyruklar = new Dictionary<string, string>
        {
            ["osimhen"] = "Nigeria", ["salah"] = "Egypt", ["messi"] = "Argentina", ["pulisic"] = "United States",
            ["son"] = "Korea, South", ["modric"] = "Croatia", ["bilinmeyen"] = "Atlantis",
        };
        var kitalar = new Dictionary<string, string>
        {
            ["Nigeria"] = "Afrika", ["Egypt"] = "Afrika", ["Argentina"] = "Güney Amerika",
            ["United States"] = "Kuzey ve Orta Amerika", ["Korea, South"] = "Asya ve Okyanusya", ["Croatia"] = "Avrupa",
        };
        var transferler = new HashSet<string> { "messi", "modric" };

        var adaylar = YeniKategoriAdaylari(uyruklar, kitalar, transferler).ToDictionary(a => a.Kategori.Anahtar);

        // Avrupa kıtası kategori olmaz; uyruğu eşlenmeyen oyuncu hiçbir kıtaya uymaz
        Assert.Equal(new[] { "Afrika", "Güney Amerika", "Kuzey ve Orta Amerika", "Asya ve Okyanusya", TransferAnahtari },
            adaylar.Keys);
        Assert.Equal(new HashSet<string> { "osimhen", "salah" }, adaylar["Afrika"].Oyuncular);
        Assert.Equal(adaylar["Afrika"].Oyuncular, adaylar["Afrika"].Oynayanlar);
        Assert.Equal(new HashSet<string> { "messi" }, adaylar["Güney Amerika"].Oyuncular);
        Assert.DoesNotContain(adaylar.Values, a => a.Oyuncular.Contains("bilinmeyen"));
        Assert.Equal(KategoriTipi.Kita, adaylar["Afrika"].Kategori.Tip);
        Assert.Equal("Afrika", adaylar["Afrika"].Kategori.Isim);

        var transfer = adaylar[TransferAnahtari];
        Assert.Equal(KategoriTipi.Transfer, transfer.Kategori.Tip);
        Assert.Equal("80 M€+", transfer.Kategori.Isim);
        Assert.Equal(transferler, transfer.Oyuncular);
        Assert.Equal(80_000_000, TransferEsigi);
    }

    [Fact]
    public void YeniKategoriAdaylari_OyuncusuOlmayanKategoriCikmaz()
    {
        var adaylar = YeniKategoriAdaylari(new Dictionary<string, string> { ["a"] = "Nigeria" },
            new Dictionary<string, string> { ["Nigeria"] = "Afrika" }, new HashSet<string>());

        Assert.Equal("Afrika", Assert.Single(adaylar).Kategori.Anahtar);
    }

    // Her gruptan fazlasıyla kategori: 6 milli takım (ikisi Afrika, ikisi Güney Amerika), 4 kıta, transfer kutuları.
    // Kategorilerin oyuncuları ortak değil: genel kesişim kuralı devreye girmez, sadece kıta kuralı denenir.
    private static TestVerisi YeniKategoriliVeri(int transferSayisi = 1)
    {
        var v = new TestVerisi();
        var kategoriler = new List<Kategori>();
        for (int i = 0; i < 9; i++) kategoriler.Add(v.Kategori(KategoriTipi.Kulup, $"k{i}"));
        for (int i = 0; i < 2; i++) kategoriler.Add(v.Kategori(KategoriTipi.Kulup, $"basalti{i}", basAlti: true));
        string?[] milliKitalari = { "Afrika", "Afrika", "Güney Amerika", "Güney Amerika", "Avrupa", null };
        for (int i = 0; i < milliKitalari.Length; i++) kategoriler.Add(v.Kategori(KategoriTipi.Milli, $"m{i}", kita: milliKitalari[i]));
        for (int i = 0; i < 3; i++) kategoriler.Add(v.Kategori(KategoriTipi.Lig, $"l{i}"));
        for (int i = 0; i < 6; i++) kategoriler.Add(v.Kategori(KategoriTipi.Basari, $"b{i}"));
        foreach (var kita in Kitalar) kategoriler.Add(v.Kategori(KategoriTipi.Kita, kita));
        for (int i = 0; i < transferSayisi; i++) kategoriler.Add(v.Kategori(KategoriTipi.Transfer, $"transfer{i}"));

        foreach (var k in kategoriler)
        {
            v.OyuncuEkle(4, Kademe.Unlu, true, k);
            v.OyuncuEkle(2, Kademe.Bilinen, true, k);
        }
        return v;
    }

    public static IEnumerable<object[]> YeniTohumlar() => Enumerable.Range(0, 40).Select(t => new object[] { t });

    [Theory]
    [MemberData(nameof(YeniTohumlar))]
    public void Sec_YeniKategorilerAcik_IkiMilliBirKita_BasarilardanEnFazlaBiriTransfer(int tohum)
    {
        var v = YeniKategoriliVeri(transferSayisi: 2);

        var kart = v.Sec(tohum, yeniKategoriler: true);

        Assert.NotNull(kart);
        var h = kart!.Hucreler;
        Assert.Equal(HucreSayisi, h.Count);
        Assert.Equal(4, h.Count(x => x.Tip == KategoriTipi.Kulup));
        Assert.Equal(2, h.Count(x => x.Tip == KategoriTipi.Milli));
        Assert.Equal(1, h.Count(x => x.Tip == KategoriTipi.Kita));
        Assert.Equal(2, h.Count(x => x.Tip == KategoriTipi.Lig));
        Assert.Equal(3, h.Count(x => x.Tip is KategoriTipi.Basari or KategoriTipi.Transfer));
        Assert.True(h.Count(x => x.Tip == KategoriTipi.Transfer) <= MaxTransfer, "Kartta birden fazla transfer kutusu var");
        Assert.True(h.Count(x => x.BasAlti) <= MaxBasAltiKulup);

        // Milli takım ve kendi kıtası aynı kartta olmaz
        var kita = h.Single(x => x.Tip == KategoriTipi.Kita).Anahtar;
        Assert.DoesNotContain(h, x => x.Tip == KategoriTipi.Milli && x.Kita == kita);

        // Kart desteden doldurulabilir
        Assert.Equal(DesteBoyutu, kart.Deste.Count);
        Assert.True(TamEslesmeVar(kart), "Kart desteden doldurulamıyor");
        Assert.True(TamEslesmeVar(kart, o => v.Kademeler[kart.Deste[o]] == Kademe.Unlu), "Kart ünlü oyuncularla doldurulamıyor");
    }

    [Fact]
    public void Sec_YeniKategorilerAcik_TransferBazenCikar_KitalarDegisir()
    {
        var v = YeniKategoriliVeri();

        var kartlar = Enumerable.Range(0, 60).Select(t => v.Sec(t, yeniKategoriler: true)!).ToList();

        Assert.Contains(kartlar, k => k.Hucreler.Any(x => x.Tip == KategoriTipi.Transfer));
        Assert.Contains(kartlar, k => k.Hucreler.All(x => x.Tip != KategoriTipi.Transfer));
        Assert.True(kartlar.Select(k => k.Hucreler.Single(x => x.Tip == KategoriTipi.Kita).Anahtar).Distinct().Count() > 1,
            "Hep aynı kıta seçiliyor");
        // Başka kıtanın milli takımı kıtayla aynı kartta olabilir (kural sadece kendi kıtası için)
        Assert.Contains(kartlar, k => k.Hucreler.Any(x => x.Tip == KategoriTipi.Milli && x.Kita != null
            && x.Kita != k.Hucreler.Single(y => y.Tip == KategoriTipi.Kita).Anahtar));
    }

    [Fact]
    public void Sec_YeniKategorilerKapali_BugunkuDagilim_UcMilli()
    {
        // Aynı adaylar (kıta ve transfer dahil) verilse de ayar kapalıyken kart bugünkü dağılımla kurulur
        var v = YeniKategoriliVeri();

        for (int tohum = 0; tohum < 30; tohum++)
        {
            var kart = v.Sec(tohum)!;
            foreach (var (tip, adet) in KartDagilimi)
                Assert.Equal(adet, kart.Hucreler.Count(h => h.Tip == tip));
            Assert.DoesNotContain(kart.Hucreler, h => h.Tip is KategoriTipi.Kita or KategoriTipi.Transfer);
            // Kıta ve transfer kutusu olmadığı için eşleşmelerde de yoklar
            Assert.All(kart.Eslesmeler.SelectMany(e => e), i => Assert.InRange(i, 0, HucreSayisi - 1));
        }
    }

    [Fact]
    public void Sec_UnluOyuncusuOlanKitaYoksa_UcMilli()
    {
        var v = YeniKategoriliVeri();
        // Kıtaların oyuncuları desteye giremez (hepsi diğer kademe): kıta kutusu kurulamaz, yerine milli takım gelir
        foreach (var k in v.Kategoriler.Keys.Where(k => k.Tip == KategoriTipi.Kita).ToList())
            v.Kategoriler[k] = (new HashSet<string>(), new HashSet<string>());
        foreach (var k in v.Kategoriler.Keys.Where(k => k.Tip == KategoriTipi.Kita).ToList())
            v.OyuncuEkle(10, Kademe.Diger, true, k);

        for (int tohum = 0; tohum < 20; tohum++)
        {
            var kart = v.Sec(tohum, yeniKategoriler: true)!;
            Assert.Equal(3, kart.Hucreler.Count(h => h.Tip == KategoriTipi.Milli));
            Assert.DoesNotContain(kart.Hucreler, h => h.Tip == KategoriTipi.Kita);
        }
    }

    [Fact]
    public void Sec_KitaHerMilliTakimlaCakisiyorsa_UcMilli()
    {
        // Tek kıta var ve bütün milli takımlar o kıtadan: kıta seçilirse milli takım kalmaz, kart üç milliyle kurulur
        var v = new TestVerisi();
        var kategoriler = new List<Kategori>();
        for (int i = 0; i < 6; i++) kategoriler.Add(v.Kategori(KategoriTipi.Kulup, $"k{i}"));
        for (int i = 0; i < 4; i++) kategoriler.Add(v.Kategori(KategoriTipi.Milli, $"m{i}", kita: "Afrika"));
        kategoriler.Add(v.Kategori(KategoriTipi.Kita, "Afrika"));
        for (int i = 0; i < 3; i++) kategoriler.Add(v.Kategori(KategoriTipi.Lig, $"l{i}"));
        for (int i = 0; i < 4; i++) kategoriler.Add(v.Kategori(KategoriTipi.Basari, $"b{i}"));
        foreach (var k in kategoriler) v.OyuncuEkle(5, Kademe.Unlu, true, k);

        for (int tohum = 0; tohum < 20; tohum++)
        {
            var kart = v.Sec(tohum, yeniKategoriler: true);
            Assert.NotNull(kart);
            Assert.Equal(3, kart!.Hucreler.Count(h => h.Tip == KategoriTipi.Milli));
            Assert.DoesNotContain(kart.Hucreler, h => h.Tip == KategoriTipi.Kita);
        }
    }

    [Fact]
    public void Kapsayan_MilliTakimVeKendiKitasi()
    {
        var bos = new HashSet<string>();
        var nijerya = new Kategori(KategoriTipi.Milli, "3444", "Nijerya", Kita: "Afrika");
        var arjantin = new Kategori(KategoriTipi.Milli, "3437", "Arjantin", Kita: "Güney Amerika");
        var afrika = new Kategori(KategoriTipi.Kita, "Afrika", "Afrika");
        var kitasiz = new Kategori(KategoriTipi.Milli, "1", "Bilinmeyen");

        Assert.True(Kapsayan(nijerya, afrika, bos, bos));
        Assert.True(Kapsayan(afrika, nijerya, bos, bos));
        Assert.False(Kapsayan(arjantin, afrika, bos, bos));
        Assert.False(Kapsayan(kitasiz, afrika, bos, bos));
        Assert.False(Kapsayan(nijerya, new Kategori(KategoriTipi.Milli, "3", "Gana", Kita: "Afrika"), bos, bos)); // iki milli takım
        Assert.Equal(KategoriTipi.Milli, Grup(KategoriTipi.Kita));
        Assert.Equal(KategoriTipi.Basari, Grup(KategoriTipi.Transfer));
    }

    [Fact]
    public void HucreVerisi_TipIsimVeAciklama()
    {
        string Json(Kategori k) => System.Text.Json.JsonSerializer.Serialize(HucreVerisi(k));

        var kita = Json(new Kategori(KategoriTipi.Kita, "Afrika", "Afrika"));
        Assert.Contains("\"tip\":\"kita\"", kita);
        Assert.Contains("\"isim\":\"Afrika\"", kita);
        Assert.Contains("\"aciklama\":\"uyruklu\"", kita);
        Assert.Contains("\"logo\":null", kita);

        var transfer = Json(new Kategori(KategoriTipi.Transfer, TransferAnahtari, TransferIsmi));
        Assert.Contains("\"tip\":\"transfer\"", transfer);
        Assert.Contains("\"aciklama\":\"bedelle transfer oldu\"", transfer);

        Assert.Equal("kulübünde oynadı", Aciklama(KategoriTipi.Kulup));
        Assert.Equal("milli takımında oynadı", Aciklama(KategoriTipi.Milli));
        Assert.Equal("liginde oynadı", Aciklama(KategoriTipi.Lig));
        Assert.Equal("kazandı", Aciklama(KategoriTipi.Basari));
        // Kapsama kuralının alanları uygulamaya gitmez
        var milli = Json(new Kategori(KategoriTipi.Milli, "3444", "Nijerya", Kita: "Afrika"));
        Assert.DoesNotContain("Afrika", milli);
        Assert.Contains("\"tip\":\"milli\"", milli);
    }

    [Theory]
    [InlineData(null, false)]
    [InlineData("", false)]
    [InlineData("false", false)]
    [InlineData("true", true)]
    [InlineData(" TRUE ", true)]
    [InlineData("1", true)]
    public void YeniKategorilerAcik_Ayar(string? ayar, bool beklenen) => Assert.Equal(beklenen, YeniKategorilerAcik(ayar));

    [Fact]
    public void Sec_KalabalikKategori_EkOyunculariToplamaz()
    {
        // Lig kategorilerinden biri 200 ünlüyle çok kalabalık; diğer kategorilerde 4 ünlü + 2 bilinen.
        // Ek oyuncular rastgele seçilseydi çoğu o lige düşerdi; dengeli dağıtımda o kutuya en fazla 4 oyuncu uyar.
        var v = new TestVerisi();
        var kalabalik = v.Kategori(KategoriTipi.Lig, "kalabalik");
        var digerleri = new List<Kategori> { v.Kategori(KategoriTipi.Lig, "lig") };
        // Kartın istediğinden birer fazla kategori: karta girmeyenlerin oyuncuları kutuya uymayan oyuncu olur
        foreach (var (tip, adet) in KartDagilimi.Where(k => k.Key != KategoriTipi.Lig))
            for (int i = 0; i <= adet; i++) digerleri.Add(v.Kategori(tip, $"{tip}{i}"));
        v.OyuncuEkle(200, Kademe.Unlu, true, kalabalik);
        foreach (var k in digerleri)
        {
            v.OyuncuEkle(4, Kademe.Unlu, true, k);
            v.OyuncuEkle(2, Kademe.Bilinen, true, k);
        }

        for (int tohum = 0; tohum < 30; tohum++)
        {
            var kart = v.Sec(tohum);
            Assert.NotNull(kart);
            int h = kart!.Hucreler.IndexOf(kalabalik);
            Assert.True(h >= 0, "Kalabalık lig kartta yok");
            int uyan = kart.Eslesmeler.Count(e => e.Contains(h));
            Assert.True(uyan <= 4, $"Tohum {tohum}: kalabalık lig kutusuna destede {uyan} oyuncu uyuyor");
        }
    }

    // ---------------- Yasaklı içerik (058) ----------------

    [Fact]
    public void Sec_DestedeYasakliOyuncuYok_IsrailUyrukluOyuncuOlabilir()
    {
        var veri = ZenginVeri();
        // İkisi de bütün kategorilere uyan ünlü: destenin en kolay adayları. "israilli" İsrail uyruklu (yasakli_ulkeler
        // oyuncuları etkilemez), "yasakli" yasakli_oyuncular'da.
        foreach (var (k, (oyuncular, oynayanlar)) in veri.Kategoriler)
        {
            oyuncular.UnionWith(new[] { "yasakli", "israilli" });
            oynayanlar.UnionWith(new[] { "yasakli", "israilli" });
        }
        veri.Kademeler["yasakli"] = Kademe.Unlu;
        veri.Kademeler["israilli"] = Kademe.Unlu;
        var yasakli = new YasakliIcerik(new[] { "yasakli" }, new[] { "Israel" });

        // Gece işi gibi: kategorilerin oyuncuları ve kademeler yasaklı oyuncudan süzülür
        var adaylar = veri.Adaylar().Select(a => new Aday(a.Kategori, yasakli.Suz(a.Oyuncular), yasakli.Suz(a.Oynayanlar))).ToList();
        var kademeler = veri.Kademeler.Where(k => !yasakli.OyuncuYasakli(k.Key)).ToDictionary(k => k.Key, k => k.Value);

        bool suzgecsizYasakli = false, israilliGeldi = false;
        for (int tohum = 0; tohum < 60; tohum++)
        {
            var kart = new BingoSoruSecici(new Random(tohum)).Sec(adaylar, kademeler, veri.EkBilinenler);
            Assert.NotNull(kart);
            Assert.DoesNotContain("yasakli", kart!.Deste);
            israilliGeldi |= kart.Deste.Contains("israilli");
            suzgecsizYasakli |= veri.Sec(tohum)!.Deste.Contains("yasakli");
        }
        Assert.True(suzgecsizYasakli, "Kontrol: süzgeç olmadan yasaklı oyuncu destede hiç çıkmadı");
        Assert.True(israilliGeldi, "İsrail uyruklu oyuncu desteden çıkarılmamalı");
    }

    [Theory]
    [InlineData("sampiyonlar_ligi")]
    [InlineData("avrupa_ligi")]
    [InlineData("dunya_kupasi")]
    [InlineData("avrupa_sampiyonasi")]
    [InlineData("copa_america")]
    [InlineData("ballon_dor")]
    [InlineData("super_lig_sampiyonu")]
    [InlineData("premier_lig_sampiyonu")]
    [InlineData("la_liga_sampiyonu")]
    [InlineData("serie_a_sampiyonu")]
    [InlineData("bundesliga_sampiyonu")]
    [InlineData("ligue_1_sampiyonu")]
    public void Logolar_HerBasarininLogosuVar(string anahtar)
    {
        Assert.NotNull(Logolar.Basari(anahtar));
    }

    [Fact]
    public void Logolar_BallonDorUygulamadakiDosya()
    {
        // Transfermarkt'ta Ballon d'Or logosu yok: resim uygulamanın içinde durur
        Assert.StartsWith("asset:assets/oduller/", Logolar.Basari("ballon_dor"));
    }
}
