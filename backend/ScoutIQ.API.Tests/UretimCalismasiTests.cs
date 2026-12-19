using ScoutIQ.API.Jobs;
using ScoutIQ.API.Oyunlar;
using Supabase.Postgrest.Exceptions;
using static ScoutIQ.API.Jobs.UretimCalismasi;

namespace ScoutIQ.API.Tests;

public class UretimCalismasiTests
{
    private static DateTime Utc(int yil, int ay, int gun, int saat, int dakika = 0) =>
        new(yil, ay, gun, saat, dakika, 0, DateTimeKind.Utc);

    // Veritabanının yerine geçer: Uret çağrılarını kaydeder, "veritabanındaki" oyun tiplerini döndürür
    private sealed class SahteUretici : IOyunUretici
    {
        public HashSet<string> Mevcut { get; set; } = new(BeklenenOyunTipleri);
        public List<DateTime> UretilenTarihler { get; } = new();
        public List<DateTime> KontrolEdilenTarihler { get; } = new();
        public Exception? UretHatasi { get; set; }
        public Exception? KontrolHatasi { get; set; }
        public Exception? YasakliHatasi { get; set; }

        public int YasakliOkuma { get; private set; }
        public bool UretimdenOnceYasakliOkundu { get; private set; }

        public Task<YasakliIcerik> YasakliIcerigiOku()
        {
            YasakliOkuma++;
            return YasakliHatasi == null ? Task.FromResult(YasakliIcerik.Bos) : Task.FromException<YasakliIcerik>(YasakliHatasi);
        }

        public Task Uret(DateTime hedefTarih)
        {
            UretilenTarihler.Add(hedefTarih);
            UretimdenOnceYasakliOkundu = YasakliOkuma > 0;
            return UretHatasi == null ? Task.CompletedTask : Task.FromException(UretHatasi);
        }

        public Task<HashSet<string>> MevcutOyunTipleri(DateTime hedefTarih)
        {
            KontrolEdilenTarihler.Add(hedefTarih);
            return KontrolHatasi == null ? Task.FromResult(Mevcut) : Task.FromException<HashSet<string>>(KontrolHatasi);
        }
        // Top 10 bankası
        public int Secilebilir { get; set; } = 100;
        public Exception? BankaHatasi { get; set; }
        public List<string> Sira { get; } = new();

        public Task Top10BankasiniTazeleGerekirse(DateTime utcSimdi)
        {
            Sira.Add("tazele");
            return BankaHatasi == null ? Task.CompletedTask : Task.FromException(BankaHatasi);
        }

        public Task<int> SecilebilirTop10Sayisi(DateTime hedefTarih)
        {
            Sira.Add("say");
            return BankaHatasi == null ? Task.FromResult(Secilebilir) : Task.FromException<int>(BankaHatasi);
        }

        // Güncel piyasa değerleri: varsayılan taze (testlerin tarihinden sonra)
        public DateTime? SonCekim { get; set; } = new DateTime(2099, 1, 1, 0, 0, 0, DateTimeKind.Utc);

        public Task<DateTime?> SonProfilCekimi()
        {
            Sira.Add("cekim");
            return Task.FromResult(SonCekim);
        }

        // Kariyer havuzu: varsayılan her kademede 100 hiç sorulmamış oyuncu
        public Dictionary<Kademe, int> KariyerSayilari { get; set; } = new()
        {
            [Kademe.Unlu] = 100, [Kademe.Bilinen] = 100, [Kademe.Diger] = 100,
        };
        public Exception? KariyerHatasi { get; set; }

        public Task<IReadOnlyDictionary<Kademe, int>> KariyerKullanilmamisAdaySayilari(DateTime hedefTarih)
        {
            Sira.Add("kariyer");
            return KariyerHatasi == null
                ? Task.FromResult<IReadOnlyDictionary<Kademe, int>>(KariyerSayilari)
                : Task.FromException<IReadOnlyDictionary<Kademe, int>>(KariyerHatasi);
        }
    }

    // Kariyer açıkken veritabanında bütün oyunlar (Kariyer'in üç modu dahil) var
    private static SahteUretici KariyerliUretici() =>
        new() { Mevcut = new HashSet<string>(Beklenenler(kariyerYoluAcik: true)) };

    // ---------------- Hedef tarih ----------------

    [Fact]
    public void VarsayilanHedefTarih_TurkiyeSaatiyle18deCalisinca_Yarin()
    {
        // 15.00 UTC = 18.00 Türkiye
        Assert.Equal(new DateTime(2026, 11, 21), VarsayilanHedefTarih(Utc(2026, 11, 20, 15)));
        // 17.00 UTC = 20.00 Türkiye
        Assert.Equal(new DateTime(2026, 11, 21), VarsayilanHedefTarih(Utc(2026, 11, 20, 17)));
    }

    [Fact]
    public void VarsayilanHedefTarih_GeceYarisindanHemenOnce_Yarin()
    {
        // 20.59 UTC = 23.59 Türkiye: Türkiye'de hâlâ 20 Kasım
        Assert.Equal(new DateTime(2026, 11, 21), VarsayilanHedefTarih(Utc(2026, 11, 20, 20, 59)));
    }

    [Fact]
    public void VarsayilanHedefTarih_UtcIleTurkiyeTarihiFarkliyken_TurkiyeyeGoreYarin()
    {
        // 21.30 UTC = 00.30 Türkiye: UTC'de hâlâ 20 Kasım, Türkiye'de 21 Kasım. Yarın 22 Kasım'dır.
        Assert.Equal(new DateTime(2026, 11, 21), TurkiyeBugun(Utc(2026, 11, 20, 21, 30)));
        Assert.Equal(new DateTime(2026, 11, 22), VarsayilanHedefTarih(Utc(2026, 11, 20, 21, 30)));
    }

    [Fact]
    public void VarsayilanHedefTarih_YilSonu_YeniYilaGecer()
    {
        // 31 Aralık 18.00 Türkiye -> 1 Ocak; 31 Aralık 21.00 UTC = 1 Ocak 00.00 Türkiye -> 2 Ocak
        Assert.Equal(new DateTime(2027, 1, 1), VarsayilanHedefTarih(Utc(2026, 12, 31, 15)));
        Assert.Equal(new DateTime(2027, 1, 2), VarsayilanHedefTarih(Utc(2026, 12, 31, 21)));
    }

    [Fact]
    public void VarsayilanHedefTarih_MakineninSaatDiliminiKullanmaz()
    {
        // Kind belirtilmemiş bir zaman da UTC sayılır (Cloud Run makineleri UTC'dedir, yerel makine olmayabilir)
        var belirsiz = new DateTime(2026, 11, 20, 21, 30, 0, DateTimeKind.Unspecified);
        Assert.Equal(new DateTime(2026, 11, 22), VarsayilanHedefTarih(belirsiz));
    }

    [Fact]
    public void TurkiyeSaatDilimi_Cozulebilir()
    {
        // Container'da saat dilimi verisi yoksa bu satır hata verir (Dockerfile'da tzdata kurulur)
        Assert.Equal(TimeSpan.FromHours(3), TurkiyeSaatDilimi.GetUtcOffset(Utc(2026, 11, 20, 12)));
    }

    // ---------------- Elle verilen tarih ----------------

    [Theory]
    [InlineData("--tarih 2026-11-20")]
    [InlineData("--tarih=2026-11-20")]
    [InlineData("--kesisim-onizleme --tarih 2026-11-20")]
    public void ElleVerilenTarih_Okunur(string satir)
    {
        Assert.Equal(new DateTime(2026, 11, 20), ElleVerilenTarih(satir.Split(' ')));
    }

    [Fact]
    public void ElleVerilenTarih_YoksaNull_HedefYarin()
    {
        Assert.Null(ElleVerilenTarih(Array.Empty<string>()));
        Assert.Null(ElleVerilenTarih(new[] { "--top10-onizleme" }));
        Assert.Equal(new DateTime(2026, 11, 21), HedefTarih(Array.Empty<string>(), Utc(2026, 11, 20, 15)));
    }

    [Fact]
    public void ElleVerilenTarih_VarsayilaninYerineGecer()
    {
        // 18.00'de çalışsa bile elle verilen gün (ör. bugünün eksiğini tamamlamak için bugün) kullanılır
        Assert.Equal(new DateTime(2026, 11, 20), HedefTarih(new[] { "--tarih", "2026-11-20" }, Utc(2026, 11, 20, 15)));
    }

    [Theory]
    [InlineData("--tarih")]
    [InlineData("--tarih 20.11.2026")]
    [InlineData("--tarih 2026-13-01")]
    [InlineData("--tarih=")]
    public void ElleVerilenTarih_Gecersizse_Hata(string satir)
    {
        Assert.Throws<ArgumentException>(() => ElleVerilenTarih(satir.Split(' ')));
    }

    // ---------------- Çıkış kodu ----------------

    [Fact]
    public void BeklenenOyunTipleri_OnBirOyun()
    {
        Assert.Equal(
            new[]
            {
                "kesisim_kolay", "kesisim_orta", "kesisim_zor",
                "bonservis_kolay", "bonservis_orta", "bonservis_zor",
                "izgara_kolay", "izgara_orta", "izgara_zor",
                "bingo", "top10"
            },
            BeklenenOyunTipleri);
    }

    [Fact]
    public async Task Calistir_HepsiVarsa_Basarili()
    {
        var uretici = new SahteUretici();

        var kod = await Calistir(Array.Empty<string>(), Utc(2026, 11, 20, 15), uretici);

        Assert.Equal(BasariliCikis, kod);
        Assert.Equal(new[] { new DateTime(2026, 11, 21) }, uretici.UretilenTarihler);
        Assert.Equal(new[] { new DateTime(2026, 11, 21) }, uretici.KontrolEdilenTarihler);
    }

    [Fact]
    public async Task Calistir_EksikOyunVarsa_Basarisiz()
    {
        var uretici = new SahteUretici();
        uretici.Mevcut.Remove("izgara_zor");
        uretici.Mevcut.Remove("top10");

        var kod = await Calistir(Array.Empty<string>(), Utc(2026, 11, 20, 17), uretici);

        Assert.Equal(BasarisizCikis, kod);
        Assert.Equal(new[] { "izgara_zor", "top10" }, EksikOyunlar(uretici.Mevcut));
    }

    [Theory]
    [InlineData(15)] // 18.00 çalışması
    [InlineData(17)] // 20.00 çalışması: oyunlar zaten tam olsa da
    public async Task Calistir_YasakliIcerikOkunamazsa_HicbirSeyYapmadanBasarisiz(int utcSaat)
    {
        var uretici = new SahteUretici { YasakliHatasi = new InvalidOperationException("058 çalıştırılmamış") };

        Assert.Equal(BasarisizCikis, await Calistir(Array.Empty<string>(), Utc(2026, 11, 20, utcSaat), uretici));
        Assert.Empty(uretici.UretilenTarihler);
        Assert.Empty(uretici.Sira); // banka tazeleme ve 20.00 kontrolleri de yapılmaz
        Assert.Empty(uretici.KontrolEdilenTarihler);
    }

    [Fact]
    public async Task Calistir_YasakliIcerikHerSeydenOnceOkunur()
    {
        var uretici = new SahteUretici();

        Assert.Equal(BasariliCikis, await Calistir(Array.Empty<string>(), Utc(2026, 11, 20, 15), uretici));
        Assert.True(uretici.UretimdenOnceYasakliOkundu);
        Assert.Equal(1, uretici.YasakliOkuma);
    }

    [Fact]
    public void KimlikleriCoz_SetofUuidCevabi()
    {
        Assert.Equal(new[] { "a", "b" }, DailyQuestionJob.KimlikleriCoz("[\"a\",\"b\"]"));
        Assert.Equal(new[] { "a" }, DailyQuestionJob.KimlikleriCoz("[{\"yasakli_oyuncu_idleri\":\"a\"}]"));
        Assert.Empty(DailyQuestionJob.KimlikleriCoz("[]"));
        Assert.Throws<InvalidOperationException>(() => DailyQuestionJob.KimlikleriCoz(null));
    }

    [Fact]
    public async Task Calistir_HicOyunYoksa_Basarisiz()
    {
        var uretici = new SahteUretici { Mevcut = new() };

        Assert.Equal(BasarisizCikis, await Calistir(Array.Empty<string>(), Utc(2026, 11, 20, 15), uretici));
    }

    [Fact]
    public async Task Calistir_UretimHataVerseDeOyunlarTamsa_Basarili()
    {
        // Ör. 20.00 çalışması: oyunların hepsi 18.00'de üretilmiş, bu çalışmada bir şey ters gitse de gün tamamdır
        var uretici = new SahteUretici { UretHatasi = new InvalidOperationException("bağlantı koptu") };

        Assert.Equal(BasariliCikis, await Calistir(Array.Empty<string>(), Utc(2026, 11, 20, 17), uretici));
    }

    [Fact]
    public async Task Calistir_UretimHataVerirVeOyunEksikse_Basarisiz()
    {
        var uretici = new SahteUretici { UretHatasi = new InvalidOperationException("bağlantı koptu") };
        uretici.Mevcut.Remove("bingo");

        Assert.Equal(BasarisizCikis, await Calistir(Array.Empty<string>(), Utc(2026, 11, 20, 15), uretici));
    }

    [Fact]
    public async Task Calistir_KontrolYapilamazsa_Basarisiz()
    {
        var uretici = new SahteUretici { KontrolHatasi = new InvalidOperationException("anahtar yanlış") };

        Assert.Equal(BasarisizCikis, await Calistir(Array.Empty<string>(), Utc(2026, 11, 20, 15), uretici));
    }

    [Fact]
    public async Task Calistir_ElleVerilenTarihIcinUretirVeKontrolEder()
    {
        var uretici = new SahteUretici();

        var kod = await Calistir(new[] { "--tarih", "2026-11-20" }, Utc(2026, 11, 20, 21, 30), uretici);

        Assert.Equal(BasariliCikis, kod);
        Assert.Equal(new[] { new DateTime(2026, 11, 20) }, uretici.UretilenTarihler);
        Assert.Equal(new[] { new DateTime(2026, 11, 20) }, uretici.KontrolEdilenTarihler);
    }

    [Fact]
    public async Task Calistir_TarihGecersizse_UretmedenBasarisiz()
    {
        var uretici = new SahteUretici();

        var kod = await Calistir(new[] { "--tarih", "yarin" }, Utc(2026, 11, 20, 15), uretici);

        Assert.Equal(BasarisizCikis, kod);
        Assert.Empty(uretici.UretilenTarihler);
    }

    // ---------------- Tekillik ----------------

    [Fact]
    public void TekillikIhlali_23505ZatenVarSayilir()
    {
        var ex = new PostgrestException(
            "{\"code\":\"23505\",\"details\":\"Key (oyun_tipi, tarih)=(top10, 2026-11-21) already exists.\"," +
            "\"hint\":null,\"message\":\"duplicate key value violates unique constraint \\\"gunluk_oyunlar_oyun_tipi_tarih_key\\\"\"}");

        Assert.True(TekillikIhlali(ex));
    }

    [Fact]
    public void TekillikIhlali_BaskaHatalarSayilmaz()
    {
        // 23503: yabancı anahtar hatası; 23514: kısıt (check) hatası
        Assert.False(TekillikIhlali(new PostgrestException("{\"code\":\"23503\",\"message\":\"violates foreign key constraint\"}")));
        Assert.False(TekillikIhlali(new PostgrestException("{\"code\":\"23514\",\"message\":\"violates check constraint\"}")));
        Assert.False(TekillikIhlali(new InvalidOperationException("23505")));
    }

    // ---------------- Top 10 bankası: 18.00 yenileme, 20.00 uyarı ----------------

    [Fact]
    public void SonCalisma_TurkiyeSaatine_Gore()
    {
        Assert.False(SonCalisma(Utc(2026, 12, 3, 15)));   // 18.00
        Assert.True(SonCalisma(Utc(2026, 12, 3, 17)));    // 20.00
        Assert.True(SonCalisma(Utc(2026, 12, 3, 16)));    // 19.00
        Assert.False(SonCalisma(Utc(2026, 12, 3, 15, 59))); // 18.59
    }

    [Fact]
    public async Task Calistir_18de_BankaUretimdenOnceYenilenir_UyariYapilmaz()
    {
        var uretici = new SahteUretici { Secilebilir = 0 };

        var kod = await Calistir(Array.Empty<string>(), Utc(2026, 12, 3, 15), uretici);

        Assert.Equal(BasariliCikis, kod);
        Assert.Equal(new[] { "tazele" }, uretici.Sira);
        Assert.Single(uretici.UretilenTarihler);
    }

    [Fact]
    public async Task Calistir_18deYenilemeHataVerirse_UretimSurer()
    {
        var uretici = new SahteUretici { BankaHatasi = new InvalidOperationException("banka yok") };

        var kod = await Calistir(Array.Empty<string>(), Utc(2026, 12, 3, 15), uretici);

        Assert.Equal(BasariliCikis, kod);
        Assert.Single(uretici.UretilenTarihler);
    }

    [Fact]
    public async Task Calistir_20de_BankaAzsa_OyunlarTamOlsaDaBasarisiz()
    {
        var az = new SahteUretici { Secilebilir = 13 };
        Assert.Equal(BasarisizCikis, await Calistir(Array.Empty<string>(), Utc(2026, 12, 3, 17), az));
        Assert.Equal(new[] { "say", "cekim" }, az.Sira);
        Assert.Single(az.UretilenTarihler);

        var yeter = new SahteUretici { Secilebilir = 14 };
        Assert.Equal(BasariliCikis, await Calistir(Array.Empty<string>(), Utc(2026, 12, 3, 17), yeter));
    }

    [Fact]
    public async Task Calistir_20de_BankaOkunamazsa_Basarisiz()
    {
        var uretici = new SahteUretici { BankaHatasi = new InvalidOperationException("banka yok") };

        Assert.Equal(BasarisizCikis, await Calistir(Array.Empty<string>(), Utc(2026, 12, 3, 17), uretici));
    }

    [Fact]
    public async Task Calistir_ElleTarihle_BankaneYenilenirNeKontrolEdilir()
    {
        var aksam = new SahteUretici { Secilebilir = 0 };
        Assert.Equal(BasariliCikis, await Calistir(new[] { "--tarih", "2026-12-04" }, Utc(2026, 12, 3, 17), aksam));
        var ogle = new SahteUretici { Secilebilir = 0 };
        Assert.Equal(BasariliCikis, await Calistir(new[] { "--tarih", "2026-12-04" }, Utc(2026, 12, 3, 9), ogle));

        Assert.Empty(aksam.Sira);
        Assert.Empty(ogle.Sira);
    }

    [Fact]
    public async Task Calistir_20de_OyunEksikse_BankaKontrolunden_OnceBasarisiz()
    {
        var uretici = new SahteUretici { Mevcut = new HashSet<string>() };

        Assert.Equal(BasarisizCikis, await Calistir(Array.Empty<string>(), Utc(2026, 12, 3, 17), uretici));
        Assert.Empty(uretici.Sira);
    }

    // ---------------- Güncel piyasa değerleri (35 gün) ----------------

    [Theory]
    [InlineData(35, false)]
    [InlineData(36, true)]
    public void GuncelDegerlerEski_35GunuGecince(int gun, bool eski) =>
        Assert.Equal(eski, GuncelDegerlerEski(Utc(2026, 12, 3, 17).AddDays(-gun), Utc(2026, 12, 3, 17)));

    [Fact]
    public async Task SonCalisma_GuncelDegerler35GundenEski_Basarisiz_OyunlarYineYazilir()
    {
        var uretici = new SahteUretici { SonCekim = Utc(2026, 10, 1, 3) };

        int kod = await Calistir(Array.Empty<string>(), Utc(2026, 11, 20, 17), uretici);

        Assert.Equal(BasarisizCikis, kod);
        Assert.Single(uretici.UretilenTarihler);
        Assert.Contains("cekim", uretici.Sira);
    }

    [Fact]
    public async Task SonCalisma_HicCekilmemis_Basarisiz_IlkCalismaBakmaz()
    {
        var uretici = new SahteUretici { SonCekim = null };

        Assert.Equal(BasarisizCikis, await Calistir(Array.Empty<string>(), Utc(2026, 11, 20, 17), uretici));

        var ilk = new SahteUretici { SonCekim = null };
        Assert.Equal(BasariliCikis, await Calistir(Array.Empty<string>(), Utc(2026, 11, 20, 15), ilk));
        Assert.DoesNotContain("cekim", ilk.Sira);
    }

    [Fact]
    public async Task SonCalisma_BankaAzVeDegerlerEski_IkisiDeBakilir()
    {
        var uretici = new SahteUretici { Secilebilir = 3, SonCekim = Utc(2026, 9, 1, 0) };

        Assert.Equal(BasarisizCikis, await Calistir(Array.Empty<string>(), Utc(2026, 11, 20, 17), uretici));
        Assert.Contains("say", uretici.Sira);
        Assert.Contains("cekim", uretici.Sira);
    }

    // ---------------- FL Kariyer (KariyerYoluAcik) ----------------

    [Fact]
    public void Beklenenler_KariyerKapaliyken_KariyerYok()
    {
        Assert.Equal(BeklenenOyunTipleri, Beklenenler(kariyerYoluAcik: false));
        Assert.DoesNotContain(Beklenenler(false), t => t.StartsWith("kariyer", StringComparison.Ordinal));
        Assert.Empty(EksikOyunlar(BeklenenOyunTipleri));
    }

    [Fact]
    public void Beklenenler_KariyerAcikken_UcModEklenir()
    {
        Assert.Equal(BeklenenOyunTipleri.Concat(new[] { "kariyer_kolay", "kariyer_orta", "kariyer_zor" }), Beklenenler(true));
        Assert.Equal(new[] { "kariyer_kolay", "kariyer_orta", "kariyer_zor" }, EksikOyunlar(BeklenenOyunTipleri, kariyerYoluAcik: true));
    }

    [Fact]
    public async Task Calistir_KariyerAcikVeEksikse_Basarisiz_KapaliysaBasarili()
    {
        var acik = new SahteUretici();
        Assert.Equal(BasarisizCikis, await Calistir(Array.Empty<string>(), Utc(2026, 12, 20, 15), acik, kariyerYoluAcik: true));

        var kapali = new SahteUretici();
        Assert.Equal(BasariliCikis, await Calistir(Array.Empty<string>(), Utc(2026, 12, 20, 15), kapali, kariyerYoluAcik: false));
    }

    [Fact]
    public async Task Calistir_20de_KariyerHavuzu20ninAltindaysa_Basarisiz_OyunlarYineYazilir()
    {
        var az = KariyerliUretici();
        az.KariyerSayilari[Kademe.Diger] = 19;
        Assert.Equal(BasarisizCikis, await Calistir(Array.Empty<string>(), Utc(2026, 12, 20, 17), az, kariyerYoluAcik: true));
        Assert.Single(az.UretilenTarihler);
        Assert.Contains("kariyer", az.Sira);

        var yeter = KariyerliUretici();
        yeter.KariyerSayilari[Kademe.Diger] = 20;
        Assert.Equal(BasariliCikis, await Calistir(Array.Empty<string>(), Utc(2026, 12, 20, 17), yeter, kariyerYoluAcik: true));
    }

    [Fact]
    public async Task Calistir_KariyerKontrolu_Sadece20deVeAcikken()
    {
        var ogle = KariyerliUretici();
        ogle.KariyerSayilari[Kademe.Unlu] = 0;
        Assert.Equal(BasariliCikis, await Calistir(Array.Empty<string>(), Utc(2026, 12, 20, 15), ogle, kariyerYoluAcik: true));
        Assert.DoesNotContain("kariyer", ogle.Sira);

        var kapali = new SahteUretici();
        kapali.KariyerSayilari[Kademe.Unlu] = 0;
        Assert.Equal(BasariliCikis, await Calistir(Array.Empty<string>(), Utc(2026, 12, 20, 17), kapali, kariyerYoluAcik: false));
        Assert.DoesNotContain("kariyer", kapali.Sira);
    }

    [Fact]
    public async Task Calistir_20de_KariyerHavuzuOkunamazsa_Basarisiz()
    {
        var uretici = KariyerliUretici();
        uretici.KariyerHatasi = new InvalidOperationException("067 yok");
        Assert.Equal(BasarisizCikis, await Calistir(Array.Empty<string>(), Utc(2026, 12, 20, 17), uretici, kariyerYoluAcik: true));
    }
}
