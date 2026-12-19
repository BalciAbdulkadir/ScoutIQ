using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using static ScoutIQ.API.Oyunlar.Top10Banka;

namespace ScoutIQ.API.Oyunlar
{
    // oyuncu_sezon_istatistikleri'ndeki turnuva kimlikleri (049, Adım 2). Tabloda sadece bunlar var; 3 Aralık 2026'da
    // turnuvalar tablosuyla karşılaştırıldı (37 kimlik). Bütün S şablonları turnuvayı buradan okur.
    public static class Turnuvalar
    {
        // Üst ligler; lig şablonlarında (S1, S2, S8, S9) sadece bunlar sayılır
        public static readonly IReadOnlyList<string> UstLigler = new[] { "TR1", "GB1", "ES1", "IT1", "L1", "FR1" };

        // İkinci lig -> aynı ülkenin üst ligi. Kulüp şablonlarında (S3-S7) sayılır, lig şablonlarında sayılmaz.
        public static readonly IReadOnlyDictionary<string, string> IkinciLigler = new Dictionary<string, string>
        {
            ["TR2"] = "TR1", ["GB2"] = "GB1", ["ES2"] = "ES1", ["IT2"] = "IT1", ["L2"] = "L1", ["FR2"] = "FR1",
        };

        // Avrupa ve dünya. CL: Şampiyonlar Ligi grup ve sonrası; UEFA: UEFA Kupası (2009'a kadar).
        public static readonly IReadOnlySet<string> Avrupa = new HashSet<string>
        {
            "CL", "CLQ", "EL", "ELQ", "ECLQ", "UEFA", "UCOL", "USC", "UI", "KLUB", "FIC1",
        };

        public static readonly IReadOnlySet<string> Kupalar = new HashSet<string>
        {
            "TRP", "TRS", "FAC", "CGB", "GBCS", "CDR", "SUC", "CIT", "SCI", "DFB", "DFL", "FRC", "FRL", "FRCH",
        };

        // Eleme turları hiçbir şablonda sayılmaz
        public static readonly IReadOnlySet<string> Eleme = new HashSet<string> { "CLQ", "ELQ", "ECLQ" };

        public const string SampiyonlarLigi = "CL";

        public static readonly IReadOnlySet<string> Hepsi =
            UstLigler.Concat(IkinciLigler.Keys).Concat(Avrupa).Concat(Kupalar).ToHashSet();

        public static bool Lig(string turnuva) => UstLigler.Contains(turnuva) || IkinciLigler.ContainsKey(turnuva);

        // "Bütün kulvarlar": lig (ikinci lig dahil), kupa ve Avrupa; eleme turları ve bilinmeyen kimlikler hariç
        public static bool Kulvar(string turnuva) => Hepsi.Contains(turnuva) && !Eleme.Contains(turnuva);
    }

    // S ve P şablonlarının ortak metinleri ve sabitleri
    public static class Top10SezonMetinleri
    {
        public static readonly IReadOnlyDictionary<string, string> LigAdi = new Dictionary<string, string>
        {
            ["TR1"] = "Süper Lig", ["GB1"] = "Premier Lig", ["ES1"] = "La Liga",
            ["IT1"] = "Serie A", ["L1"] = "Bundesliga", ["FR1"] = "Ligue 1",
        };

        // S9 başlığı: "Premier Lig'de en çok maça çıkan 10 Brezilyalı oyuncu"
        public static readonly IReadOnlyDictionary<string, string> LigBulunma = new Dictionary<string, string>
        {
            ["TR1"] = "Süper Lig'de", ["GB1"] = "Premier Lig'de", ["ES1"] = "La Liga'da",
            ["IT1"] = "Serie A'da", ["L1"] = "Bundesliga'da", ["FR1"] = "Ligue 1'de",
        };

        // S9'da ligin kendi ülkesi sorulmaz (Top10Ureticiler.Ulkeler'deki adlarla)
        public static readonly IReadOnlyDictionary<string, string> LigUlkesi = new Dictionary<string, string>
        {
            ["TR1"] = "Türkiye", ["GB1"] = "England", ["ES1"] = "Spain", ["IT1"] = "Italy", ["L1"] = "Germany", ["FR1"] = "France",
        };

        // S3 alt başlığı: kulüp o sezon ikinci ligdeyse
        public static readonly IReadOnlyDictionary<string, string> IkinciLigNotu = new Dictionary<string, string>
        {
            ["TR2"] = "Kulüp o sezon 1. Lig'deydi", ["GB2"] = "Kulüp o sezon Championship'teydi",
            ["ES2"] = "Kulüp o sezon LaLiga2'deydi", ["IT2"] = "Kulüp o sezon Serie B'deydi",
            ["L2"] = "Kulüp o sezon 2. Bundesliga'daydı", ["FR2"] = "Kulüp o sezon Ligue 2'deydi",
        };

        // S2 (asist) bu sezondan önce üretilmez: daha önceki yıllarda asist verisi eksik (Adım 2 kontrolü, Balcı)
        public static readonly IReadOnlyDictionary<string, int> AsistBaslangici = new Dictionary<string, int>
        {
            ["TR1"] = 2000, ["IT1"] = 2000, ["L1"] = 2000, ["GB1"] = 2006, ["ES1"] = 2007, ["FR1"] = 2005,
        };

        // S8 dönemleri (sezonun başladığı yıllar, ikisi de dahil). Sonuncusu son biten sezona kadar sürer.
        public static readonly IReadOnlyList<(int Ilk, int? Son)> Donemler = new (int, int?)[] { (2000, 2009), (2010, 2019), (2020, null) };

        public const string SadeceLig = "Sadece lig maçları";
        public const string ButunKulvarlar = "Lig, kupa ve Avrupa maçları";
        public const string GrupVeSonrasi = "Grup ve sonrası, eleme turları hariç";
        public const string SezondaEsitlik = "Sezonda eşitlikte daha az maçta atan yazılır";

        // 2005 -> "2005/06"
        public static string Sezon(int yil) => $"{yil}/{(yil + 1) % 100:00}";

        // Kulübün yalın adı: KulupIyelik'teki "Galatasaray'ın" -> "Galatasaray"
        public static string KulupAdi(string tmId)
        {
            var iyelik = Top10SoruSecici.KulupIyelik[tmId];
            int kesme = iyelik.LastIndexOf('\'');
            return kesme > 0 ? iyelik[..kesme] : iyelik;
        }

        // Kulübün adı, uygulamanın dil dosyası için
        public static Metin Kulup(string tmId) => Metinler.Kulup(tmId, KulupAdi(tmId));

        public static string Ay(DateTime tarih) => tarih.ToString("MMMM yyyy", CultureInfo.GetCultureInfo("tr-TR"));
    }

    // Sezon ekseni (Adım 3): oyuncu_sezon_istatistikleri'nden S1-S9. Katalog 01_soru_havuzu.md S tablosu.
    //   S1 lig × sezon gol krallığı, S2 lig × sezon asist (AsistBaslangici'ndan), S3 kulüp × sezon en çok maç (bütün
    //   kulvarlar), S4 kulübün son 10 sezonunun golcüleri (son 10 türü), S5 / S6 2000'den beri kulüpte gol / maç, S7
    //   2000'den beri kulübün Şampiyonlar Ligi golcüleri, S8 lig × dönem golcüleri, S9 lig × uyruk en çok maç.
    // Ortak kurallar:
    //   - Sezonlar 2000/01'den son biten sezona (Top10Ureticiler.SonBitenSezonYili); süren sezonun satırları sayılmaz.
    //   - Eleme turları (CLQ, ELQ, ECLQ) hiçbir şablonda sayılmaz.
    //   - Lig şablonlarında sadece o üst ligin kimliği sayılır; sezon içinde aynı ligde kulüp değiştirenin sayıları
    //     toplanır. Kulüp şablonlarında sadece o kulüp sayılır, ikinci lig, kupa ve Avrupa maçları da sayılır (S7 hariç).
    //   - Bir kulüp-sezonda hiç lig satırı yoksa (üst ya da ikinci lig) o kulüp-sezonun verisi eksik sayılır: S3 o
    //     kulüp-sezonu üretmez, S4 listesi reddedilir, S5-S7 listeleri kendiliğinden onaylanmaz (aday, eksik sezonlar
    //     durum_nedeni'nde).
    //   - İkincil ölçüt: gol ve asistte daha az maç, maçta daha çok dakika (Kayit.Ikincil küçük olan üstte).
    public class SezonUretici : ITop10Uretici
    {
        public string Sablon { get; }

        public SezonUretici(string sablon) => Sablon = sablon;

        // S9: o ligde o uyruktan bu kadar oyuncu yoksa liste üretilmez
        public const int S9EnAzOyuncu = 11;

        private record Toplam(string OyuncuId, int Mac, int Gol, int Asist, int Dakika);

        public IEnumerable<ListeAdayi> Uret(Top10SoruSecici.Veri veri, DateTime bugun)
        {
            if (veri.Sezonlar == null) yield break;

            int son = Top10Ureticiler.SonBitenSezonYili(bugun);
            int ilk = Top10Ureticiler.BaslangicYili;
            var satirlar = veri.Sezonlar
                .Where(r => r.Sezon >= ilk && r.Sezon <= son && Turnuvalar.Kulvar(r.TurnuvaId) && veri.Oyuncular.ContainsKey(r.OyuncuId))
                .ToList();

            Kayit Yap(Toplam t, double deger, double? ikincil, Yazi metin)
            {
                var o = veri.Oyuncular[t.OyuncuId];
                return Kayit.Yaz(t.OyuncuId, o.Isim, o.Uyruk, deger, ikincil, metin);
            }
            List<Kayit> Goller(IEnumerable<Top10SoruSecici.SezonSatiri> r) =>
                Topla(r).Where(t => t.Gol > 0).Select(t => Yap(t, t.Gol, t.Mac, Metinler.Gol(t.Gol))).ToList();
            List<Kayit> Asistler(IEnumerable<Top10SoruSecici.SezonSatiri> r) =>
                Topla(r).Where(t => t.Asist > 0).Select(t => Yap(t, t.Asist, t.Mac, Metinler.Asist(t.Asist))).ToList();
            List<Kayit> Maclar(IEnumerable<Top10SoruSecici.SezonSatiri> r) =>
                Topla(r).Where(t => t.Mac > 0).Select(t => Yap(t, t.Mac, -t.Dakika, Metinler.Mac(t.Mac))).ToList();

            // Lig şablonları: (üst lig, sezon) -> satırlar
            var ligSezon = satirlar.Where(r => Turnuvalar.UstLigler.Contains(r.TurnuvaId)).ToLookup(r => (r.TurnuvaId, r.Sezon));
            // Kulüp şablonları: (kulüp, sezon) -> satırlar; lig satırı olan kulüp-sezonlar
            var kulupSezon = satirlar.ToLookup(r => (r.KulupTmId, r.Sezon));
            var kulupte = satirlar.ToLookup(r => r.KulupTmId);
            var ligliKulupSezon = satirlar.Where(r => Turnuvalar.Lig(r.TurnuvaId)).Select(r => (r.KulupTmId, r.Sezon)).ToHashSet();
            List<int> EksikSezonlar(string kulup, int bas, int bit) =>
                Enumerable.Range(bas, bit - bas + 1).Where(s => !ligliKulupSezon.Contains((kulup, s))).ToList();
            string EksikMetni(List<int> eksik) => "veri eksik sezonlar: " + string.Join(", ", eksik.Select(Top10SezonMetinleri.Sezon));

            switch (Sablon)
            {
                case "S1":
                case "S2":
                    foreach (var lig in Turnuvalar.UstLigler)
                    {
                        int bas = Sablon == "S1" ? ilk : Math.Max(ilk, Top10SezonMetinleri.AsistBaslangici[lig]);
                        for (int s = bas; s <= son; s++)
                        {
                            var r = ligSezon[(lig, s)];
                            if (!r.Any()) continue;
                            var sezon = Top10SezonMetinleri.Sezon(s);
                            yield return Sablon == "S1"
                                ? ListeAdayi.Yaz(Sablon, $"{lig}|{s}", Metinler.Yaz($"{sezon} {Top10SezonMetinleri.LigAdi[lig]} gol krallığı: ilk 10",
                                        "top10.title.league_top_scorers", ("season", sezon), ("league", Metinler.Lig(lig))),
                                    Top10Notlari.Alt(Top10SezonMetinleri.SadeceLig, AzMactaUstte), Goller(r))
                                : ListeAdayi.Yaz(Sablon, $"{lig}|{s}", Metinler.Yaz($"{sezon} {Top10SoruSecici.LigIyelik[lig]} en çok asist yapan 10 oyuncusu",
                                        "top10.title.league_top_assists", ("season", sezon), ("league", Metinler.Lig(lig))),
                                    Top10Notlari.Alt(Top10SezonMetinleri.SadeceLig, AzMactaUstte), Asistler(r));
                        }
                    }
                    break;

                case "S3":
                    foreach (var kulup in Top10Ureticiler.Kulupler)
                    {
                        for (int s = ilk; s <= son; s++)
                        {
                            if (!ligliKulupSezon.Contains((kulup, s))) continue;  // veri eksik
                            var r = kulupSezon[(kulup, s)].ToList();
                            var alt = new List<string> { Top10SezonMetinleri.ButunKulvarlar };
                            if (IkinciLigde(r) is string ikinci) alt.Add(Top10SezonMetinleri.IkinciLigNotu[ikinci]);
                            alt.Add(CokDakikaUstte);
                            yield return ListeAdayi.Yaz(Sablon, $"{kulup}|{s}",
                                Metinler.Yaz($"{Top10SezonMetinleri.KulupAdi(kulup)} {Top10SezonMetinleri.Sezon(s)}: en çok maça çıkan 10 oyuncu",
                                    "top10.title.club_season_appearances", ("club", Top10SezonMetinleri.Kulup(kulup)),
                                    ("season", Top10SezonMetinleri.Sezon(s))),
                                Top10Notlari.Alt(alt.ToArray()), Maclar(r));
                        }
                    }
                    break;

                case "S4":
                    foreach (var kulup in Top10Ureticiler.Kulupler)
                        yield return Son10Golculer(kulup, son, kulupSezon, ligliKulupSezon, veri);
                    break;

                case "S5":
                case "S6":
                case "S7":
                    foreach (var kulup in Top10Ureticiler.Kulupler)
                    {
                        var eksik = EksikSezonlar(kulup, ilk, son);
                        var r = kulupte[kulup];
                        var donem = $"{Top10SezonMetinleri.Sezon(ilk)}–{Top10SezonMetinleri.Sezon(son)}";
                        var adayNedeni = eksik.Count > 0 ? EksikMetni(eksik) : null;
                        yield return Sablon switch
                        {
                            "S5" => ListeAdayi.Yaz(Sablon, kulup,
                                Metinler.Yaz($"2000'den beri {Top10SezonMetinleri.KulupAdi(kulup)} formasıyla en çok gol atan 10 oyuncu",
                                    "top10.title.club_scorers_since_2000", ("club", Top10SezonMetinleri.Kulup(kulup))),
                                Top10Notlari.Alt(Top10SezonMetinleri.ButunKulvarlar, donem, AzMactaUstte), Goller(r), adayNedeni: adayNedeni),
                            "S6" => ListeAdayi.Yaz(Sablon, kulup,
                                Metinler.Yaz($"2000'den beri {Top10SezonMetinleri.KulupAdi(kulup)} formasıyla en çok maça çıkan 10 oyuncu",
                                    "top10.title.club_appearances_since_2000", ("club", Top10SezonMetinleri.Kulup(kulup))),
                                Top10Notlari.Alt(Top10SezonMetinleri.ButunKulvarlar, donem, CokDakikaUstte), Maclar(r), adayNedeni: adayNedeni),
                            _ => ListeAdayi.Yaz(Sablon, kulup,
                                Metinler.Yaz($"2000'den beri {Top10SoruSecici.KulupIyelik[kulup]} Şampiyonlar Ligi'nde en golcü 10 oyuncusu",
                                    "top10.title.club_ucl_scorers_since_2000", ("club", Top10SezonMetinleri.Kulup(kulup))),
                                Top10Notlari.Alt(Top10SezonMetinleri.GrupVeSonrasi, donem, AzMactaUstte),
                                Goller(r.Where(x => x.TurnuvaId == Turnuvalar.SampiyonlarLigi)), adayNedeni: adayNedeni),
                        };
                    }
                    break;

                case "S8":
                    foreach (var lig in Turnuvalar.UstLigler)
                    {
                        foreach (var (bas, donemSonu) in Top10SezonMetinleri.Donemler)
                        {
                            int bit = donemSonu ?? son;
                            if (bit > son || bas > bit) continue;  // dönem henüz bitmedi
                            var r = Enumerable.Range(bas, bit - bas + 1).SelectMany(s => ligSezon[(lig, s)]);
                            yield return ListeAdayi.Yaz(Sablon, $"{lig}|{bas}",
                                Metinler.Yaz($"{bas}–{bit + 1} {Top10SoruSecici.LigIyelik[lig]} en golcü 10 oyuncusu",
                                    "top10.title.league_period_scorers", ("years", $"{bas}–{bit + 1}"), ("league", Metinler.Lig(lig))),
                                Top10Notlari.Alt(Top10SezonMetinleri.SadeceLig, $"{Top10SezonMetinleri.Sezon(bas)}–{Top10SezonMetinleri.Sezon(bit)}", AzMactaUstte),
                                Goller(r));
                        }
                    }
                    break;

                case "S9":
                    foreach (var lig in Turnuvalar.UstLigler)
                    {
                        var ligde = satirlar.Where(x => x.TurnuvaId == lig).ToList();
                        foreach (var ulke in Top10Ureticiler.Ulkeler.Where(u => u != Top10SezonMetinleri.LigUlkesi[lig]))
                        {
                            var kayitlar = Maclar(ligde.Where(x => veri.Oyuncular[x.OyuncuId].Uyruk == ulke));
                            if (kayitlar.Count < S9EnAzOyuncu) continue;
                            yield return ListeAdayi.Yaz(Sablon, $"{lig}|{ulke}",
                                Metinler.Yaz($"{Top10SezonMetinleri.LigBulunma[lig]} en çok maça çıkan 10 {Top10SoruSecici.UlkeSifatlari[ulke]} oyuncu",
                                    "top10.title.league_appearances_by_nationality", ("league", Metinler.Lig(lig)), ("nationality", Metinler.Uyruklu(ulke))),
                                Top10Notlari.Alt(Top10SezonMetinleri.SadeceLig, $"{Top10SezonMetinleri.Sezon(ilk)}–{Top10SezonMetinleri.Sezon(son)}", CokDakikaUstte),
                                kayitlar);
                        }
                    }
                    break;

                default:
                    throw new InvalidOperationException($"Sezon üreticisi bu şablonu bilmiyor: {Sablon}");
            }
        }

        private static IEnumerable<Toplam> Topla(IEnumerable<Top10SoruSecici.SezonSatiri> satirlar) =>
            satirlar.GroupBy(r => r.OyuncuId).Select(g =>
                new Toplam(g.Key, g.Sum(r => r.Mac), g.Sum(r => r.Gol), g.Sum(r => r.Asist), g.Sum(r => r.Dakika)));

        // Kulüp o sezon ikinci ligdeyse o ligin kimliği (lig satırlarının çoğu ikinci ligde), değilse null
        private static string? IkinciLigde(List<Top10SoruSecici.SezonSatiri> kulupSezon)
        {
            int ust = kulupSezon.Count(r => Turnuvalar.UstLigler.Contains(r.TurnuvaId));
            var ikinci = kulupSezon.Where(r => Turnuvalar.IkinciLigler.ContainsKey(r.TurnuvaId))
                .GroupBy(r => r.TurnuvaId).OrderByDescending(g => g.Count()).FirstOrDefault();
            return ikinci != null && ikinci.Count() > ust ? ikinci.Key : null;
        }

        // S4: kulübün son 10 biten sezonunun her birinde bütün kulvarlarda en çok gol atan oyuncu. Satırlar en yeni
        // sezondan geriye (Kayit.Deger = sezon yılı). Sezonda eşitlikte daha az maç; o da eşitse liste red. Son 10 sezondan
        // birinde veri eksikse liste red. En az 6 farklı oyuncu şartı Top10Banka.Kontrol'dadır.
        private ListeAdayi Son10Golculer(string kulup, int son,
            ILookup<(string, int), Top10SoruSecici.SezonSatiri> kulupSezon, HashSet<(string, int)> ligliKulupSezon,
            Top10SoruSecici.Veri veri)
        {
            var kayitlar = new List<Kayit>();
            var eksik = new List<int>();
            string? red = null;
            int ilk = son - ListeBoyu + 1;
            for (int s = son; s >= ilk; s--)
            {
                if (!ligliKulupSezon.Contains((kulup, s)))
                {
                    eksik.Add(s);
                    continue;
                }
                var sirali = Topla(kulupSezon[(kulup, s)]).OrderByDescending(t => t.Gol).ThenBy(t => t.Mac).ToList();
                var kral = sirali.FirstOrDefault();
                if (kral == null || kral.Gol == 0)
                {
                    red ??= $"{Top10SezonMetinleri.Sezon(s)} sezonunda gol yok";
                    continue;
                }
                if (sirali.Count > 1 && sirali[1].Gol == kral.Gol && sirali[1].Mac == kral.Mac)
                    red ??= $"{Top10SezonMetinleri.Sezon(s)} sezonunda gol ve maç eşit";
                var o = veri.Oyuncular[kral.OyuncuId];
                kayitlar.Add(Kayit.Yaz(kral.OyuncuId, o.Isim, o.Uyruk, s, null, Metinler.Gol(kral.Gol),
                    new Yazi[] { Top10SezonMetinleri.Sezon(s), Metinler.Gol(kral.Gol) }));
            }
            if (eksik.Count > 0)
                red = "veri eksik sezonlar: " + string.Join(", ", eksik.OrderBy(s => s).Select(Top10SezonMetinleri.Sezon));

            return ListeAdayi.Yaz(Sablon, kulup,
                Metinler.Yaz($"{Top10SoruSecici.KulupIyelik[kulup]} son 10 sezonda sezonluk en golcüleri",
                    "top10.title.club_top_scorer_by_season", ("club", Top10SezonMetinleri.Kulup(kulup))),
                Top10Notlari.Alt(Top10SezonMetinleri.ButunKulvarlar, $"{Top10SezonMetinleri.Sezon(ilk)}–{Top10SezonMetinleri.Sezon(son)}",
                    Top10SezonMetinleri.SezondaEsitlik), kayitlar, redNedeni: red);
        }
    }

    // Piyasa değeri ekseni (Adım 3): "şu an" listeleri. P1 dünyanın en değerli 10 oyuncusu, P2 ligin (kulübün ligi
    // kulupler.lig'den), P3 kulüp kadrosunun, P4 [ülke]li en değerli 10 oyuncu.
    //   - Sadece profili son TazelikGunu günde çekilmiş, kulübü olan (emekli ve kulüpsüz değil) oyuncular.
    //   - Eşitlikte genç olan üstte (dogum_tarihi); o da eşitse 10/11 sınırında liste red (Top10Banka.Kontrol).
    //   - Bankada üretimden GecerlilikGunu gün geçerli. Transfer döneminde P2 ve P3 seçilmez (Top10BankaSecici).
    public class DegerUretici : ITop10Uretici
    {
        public const int TazelikGunu = 35;
        public const int GecerlilikGunu = 30;
        public const string P1Anahtari = "dunya";
        public const string PiyasaDegeri = "Transfermarkt piyasa değeri";

        private static readonly DateTime GunSifiri = new(1900, 1, 1);

        public string Sablon { get; }

        public DegerUretici(string sablon) => Sablon = sablon;

        public IEnumerable<ListeAdayi> Uret(Top10SoruSecici.Veri veri, DateTime bugun)
        {
            if (veri.GuncelDegerler == null) yield break;

            var gecerli = veri.GuncelDegerler.Where(g =>
                    g.KulupTmId != null && g.Deger is > 0 && veri.Oyuncular.ContainsKey(g.OyuncuId) &&
                    g.ProfilCekimTarihi is DateTime cekim && (bugun.Date - cekim.Date).TotalDays <= TazelikGunu)
                .ToList();
            var alt = new[]
            {
                Top10Notlari.Not(PiyasaDegeri), new Yazi(Top10SezonMetinleri.Ay(bugun), Metinler.Ay(bugun)), Top10Notlari.Not(GencUstte),
            };
            var bitis = bugun.Date.AddDays(GecerlilikGunu);

            ListeAdayi Liste(string anahtar, Yazi baslik, IEnumerable<Top10SoruSecici.GuncelDeger> secilen) =>
                ListeAdayi.Yaz(Sablon, anahtar, baslik, alt, secilen.Select(g =>
                {
                    var o = veri.Oyuncular[g.OyuncuId];
                    // Genç olan üstte: doğum günü büyük olanın ikincil değeri küçük
                    double? ikincil = g.DogumTarihi is DateTime d ? -(d.Date - GunSifiri).TotalDays : null;
                    return Kayit.Yaz(g.OyuncuId, o.Isim, o.Uyruk, g.Deger!.Value, ikincil, Metinler.Milyon(g.Deger.Value));
                }).ToList(), gecerlilikBitis: bitis);

            switch (Sablon)
            {
                case "P1":
                    yield return Liste(P1Anahtari, Metinler.Yaz("Şu an dünyanın en değerli 10 oyuncusu", "top10.title.world_most_valuable"), gecerli);
                    break;

                case "P2":
                    var kulupLigi = veri.Kulupler.Where(k => k.Lig != null).GroupBy(k => k.TransfermarktId)
                        .ToDictionary(g => g.Key, g => g.First().Lig!);
                    foreach (var (lig, iyelik) in Top10SoruSecici.LigIyelik)
                        yield return Liste(lig, Metinler.Yaz($"{iyelik} şu an en değerli 10 oyuncusu",
                                "top10.title.league_most_valuable", ("league", Metinler.Lig(lig))),
                            gecerli.Where(g => kulupLigi.TryGetValue(g.KulupTmId!, out var l) && l == lig));
                    break;

                case "P3":
                    foreach (var kulup in Top10Ureticiler.Kulupler)
                        yield return Liste(kulup, Metinler.Yaz($"{Top10SezonMetinleri.KulupAdi(kulup)} kadrosunun şu an en değerli 10 oyuncusu",
                                "top10.title.club_most_valuable", ("club", Top10SezonMetinleri.Kulup(kulup))),
                            gecerli.Where(g => g.KulupTmId == kulup));
                    break;

                case "P4":
                    foreach (var ulke in Top10Ureticiler.Ulkeler)
                        yield return Liste(ulke, Metinler.Yaz($"Şu an en değerli 10 {Top10SoruSecici.UlkeSifatlari[ulke]} oyuncu",
                                "top10.title.nationality_most_valuable", ("nationality", Metinler.Uyruklu(ulke))),
                            gecerli.Where(g => veri.Oyuncular[g.OyuncuId].Uyruk == ulke));
                    break;

                default:
                    throw new InvalidOperationException($"Piyasa değeri üreticisi bu şablonu bilmiyor: {Sablon}");
            }
        }
    }
}
