using ScoutIQ.API.Jobs;
using ScoutIQ.API.Models;

namespace ScoutIQ.API.Tests;

public class SayfaliOkuyucuTests
{
    // Sezon tablosu gibi dört kolonlu anahtarlı satırlar
    private record Satir(string Oyuncu, int Sezon, int Kulup, string Turnuva)
    {
        public IReadOnlyList<string> Anahtar => new[] { Oyuncu, Sezon.ToString(), Kulup.ToString(), Turnuva };
    }

    private static int Karsilastir(Satir x, IReadOnlyList<string> son)
    {
        int c = string.CompareOrdinal(x.Oyuncu, son[0]);
        if (c != 0) return c;
        c = x.Sezon.CompareTo(int.Parse(son[1]));
        if (c != 0) return c;
        c = x.Kulup.CompareTo(int.Parse(son[2]));
        return c != 0 ? c : string.CompareOrdinal(x.Turnuva, son[3]);
    }

    private static List<Satir> Veri(int adet)
    {
        // Aynı oyuncunun birden çok sezonu, kulübü ve turnuvası: anahtarın her kolonu sıralamada iş görür
        var rnd = new Random(7);
        var satirlar = new HashSet<Satir>();
        while (satirlar.Count < adet)
            satirlar.Add(new Satir($"o{rnd.Next(300):000}", 2000 + rnd.Next(5), rnd.Next(4), new[] { "CL", "ES1", "TR1" }[rnd.Next(3)]));
        return satirlar.OrderBy(_ => rnd.Next()).ToList(); // tablo sırasız
    }

    // Veritabanı gibi davranan sayfa: anahtar sırasıyla, son okunan anahtardan büyük ilk SayfaBoyutu satır
    private static Func<IReadOnlyList<string>?, Task<List<Satir>>> Keyset(List<Satir> tablo) => son =>
        Task.FromResult(tablo.Where(s => son == null || Karsilastir(s, son) > 0)
            .OrderBy(s => s.Oyuncu, StringComparer.Ordinal).ThenBy(s => s.Sezon).ThenBy(s => s.Kulup)
            .ThenBy(s => s.Turnuva, StringComparer.Ordinal)
            .Take(SayfaliOkuyucu.SayfaBoyutu).ToList());

    [Theory]
    [InlineData(0)]
    [InlineData(1)]
    [InlineData(999)]
    [InlineData(1000)]   // tam sayfa: son istek boş döner
    [InlineData(2000)]
    [InlineData(2537)]
    public async Task Oku_HerSatiriBirKezOkur(int adet)
    {
        var tablo = Veri(adet);
        int istek = 0;
        var sayfa = Keyset(tablo);

        var okunan = await SayfaliOkuyucu.Oku(son => { istek++; return sayfa(son); },
            () => Task.FromResult(tablo.Count), s => s.Anahtar, "test");

        Assert.Equal(adet, okunan.Count);
        Assert.Equal(tablo.ToHashSet(), okunan.ToHashSet());
        Assert.Equal(adet / SayfaliOkuyucu.SayfaBoyutu + 1, istek);
    }

    [Fact]
    public async Task Oku_CountTutmazsa_HataVerir()
    {
        var tablo = Veri(2500);

        var hata = await Assert.ThrowsAsync<InvalidOperationException>(() =>
            SayfaliOkuyucu.Oku(Keyset(tablo), () => Task.FromResult(2501), s => s.Anahtar, "oyuncu_sezon_istatistikleri"));

        Assert.Contains("oyuncu_sezon_istatistikleri", hata.Message);
        Assert.Contains("2500", hata.Message);
        Assert.Contains("2501", hata.Message);
    }

    [Fact]
    public async Task Oku_SayfaSatirKaybederse_CountYakalar()
    {
        // Bingo-1'de görülen durum: sunucu bir sayfada eksik satır döndürür, döngü erken biter
        var tablo = Veri(2500);
        var sayfa = Keyset(tablo);

        await Assert.ThrowsAsync<InvalidOperationException>(() => SayfaliOkuyucu.Oku(
            async son => { var s = await sayfa(son); return son == null ? s : s.Take(s.Count - 102).ToList(); },
            () => Task.FromResult(tablo.Count), s => s.Anahtar, "test"));
    }

    [Fact]
    public async Task Oku_DevamKosuluUygulanmazsa_SonsuzaKadarOkumaz()
    {
        // Sunucu son anahtarı yok sayıp hep ilk sayfayı döndürür
        var tablo = Veri(2500);
        var sayfa = Keyset(tablo);

        var hata = await Assert.ThrowsAsync<InvalidOperationException>(() =>
            SayfaliOkuyucu.Oku(_ => sayfa(null), () => Task.FromResult(tablo.Count), s => s.Anahtar, "test"));

        Assert.Contains("iki kez", hata.Message);
    }

    [Fact]
    public void DevamKosulu_CokKolonluAnahtar_BirincilAnahtarSirasiyla()
    {
        var istemci = new Supabase.Postgrest.Client("http://x/rest/v1");
        var sorgu = SayfaliOkuyucu.DevamKosulu(istemci.Table<SezonIstatistigi>(),
            new[] { "oyuncu_id", "sezon", "kulup_tm_id", "turnuva_id" }, new[] { "u1", "2012", "131", "ES1" });

        var url = Uri.UnescapeDataString(((dynamic)sorgu).GenerateUrl());

        Assert.Contains("oyuncu_id=gte.u1", url);
        Assert.Contains("or=(oyuncu_id.gt.u1,and(oyuncu_id.eq.u1,sezon.gt.2012),and(oyuncu_id.eq.u1,sezon.eq.2012,kulup_tm_id.gt.131)," +
                        "and(oyuncu_id.eq.u1,sezon.eq.2012,kulup_tm_id.eq.131,turnuva_id.gt.ES1))", url);
    }

    [Fact]
    public void DevamKosulu_TekKolonluAnahtar_SadeceBuyuktur()
    {
        var istemci = new Supabase.Postgrest.Client("http://x/rest/v1");
        var sorgu = SayfaliOkuyucu.DevamKosulu(istemci.Table<KariyerGecmisi>(), new[] { "id" }, new[] { "abc" });

        var url = Uri.UnescapeDataString(((dynamic)sorgu).GenerateUrl());

        Assert.Contains("id=gt.abc", url);
        Assert.DoesNotContain("or=", url);
    }

    [Theory]
    [InlineData("ES1", "ES1")]
    [InlineData("2012", "2012")]
    [InlineData("0b7c6d2e-1f3a-4c5b-9d8e-7f6a5b4c3d2e", "0b7c6d2e-1f3a-4c5b-9d8e-7f6a5b4c3d2e")]
    [InlineData("", "\"\"")]                                                     // oyuncu_basarilari.kulup_tm_id kulüpsüzde boş
    [InlineData("UEFA Champions League winner", "\"UEFA Champions League winner\"")]
    [InlineData("Winner Ballon d'Or", "\"Winner Ballon d'Or\"")]
    [InlineData("a,b(c)", "\"a,b(c)\"")]
    [InlineData("a\"b\\c", "\"a\\\"b\\\\c\"")]
    public void OrDegeri_AyiriciKarakterliDegerTirnaklanir(string deger, string beklenen) =>
        Assert.Equal(beklenen, SayfaliOkuyucu.OrDegeri(deger));
}
