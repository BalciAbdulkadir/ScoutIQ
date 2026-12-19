using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using static ScoutIQ.API.Oyunlar.Top10Banka;

namespace ScoutIQ.API.Oyunlar
{
    // Top 10 soru bankasının üreticileri. Her şablon bir üreticidir: verilen verinin bütün değişkenleri için aday
    // listeleri döndürür, kontrol Top10Banka.Kontrol'dadır. Şablon eklemek için yeni bir ITop10Uretici yazılıp
    // Top10Ureticiler.Hepsi'ne eklenir (ayarı Top10Banka.Sablonlar'da).
    // Bankaya girenler (katalog 01_soru_havuzu.md): T1-T5, T8 ve B1 (Adım 1); S1-S9 ve P1-P4 (Adım 3,
    // Top10SezonUreticileri.cs); K1-K11, B2 ve B3 (Adım 5, Top10KaynakUreticileri.cs); F1-F4 (Adım 7b,
    // Top10FormaUreticileri.cs); H1 (Adım 7c, Top10HocaUreticileri.cs). Eski T6 (iki kulüp arası) ve T7 (en çok kulüp değiştiren) kaldırıldı; kodları geçmişte
    // kullanıldığı için yeni şablona verilmez.
    public interface ITop10Uretici
    {
        string Sablon { get; }

        // bugun: doldurma günü (son biten sezon ve alt başlıktaki ay buna göre)
        IEnumerable<ListeAdayi> Uret(Top10SoruSecici.Veri veri, DateTime bugun);
    }

    public static class Top10Ureticiler
    {
        public const int BaslangicYili = Top10SoruSecici.BaslangicYili;

        // Katalog §1: 29 kulüp (24 çekirdek + 5 ek), Transfermarkt ID. Başlıktaki iyelik Top10SoruSecici.KulupIyelik'te.
        public static readonly IReadOnlyList<string> Kulupler = new[]
        {
            "985", "281", "31", "11", "631", "148", "405", "762",   // Premier Lig
            "418", "131", "13", "368", "1049",                       // La Liga
            "506", "5", "46", "12", "6195", "398",                   // Serie A
            "27", "16", "15",                                        // Bundesliga
            "583", "162", "1041",                                    // Ligue 1
            "141", "36", "114", "449",                               // Süper Lig
        };

        // Katalog §1: 15 milli takım (uyruk, Transfermarkt'taki İngilizce ad). Sıfat Top10SoruSecici.UlkeSifatlari'nda.
        public static readonly IReadOnlyList<string> Ulkeler = new[]
        {
            "Türkiye", "Brazil", "Argentina", "France", "England", "Spain", "Germany", "Italy", "Portugal", "Netherlands",
            "Belgium", "Croatia", "Colombia", "Uruguay", "Morocco",
        };

        // T8 başlığındaki ayrılma hali ("Süper Lig'den ayrılan …")
        public static readonly IReadOnlyDictionary<string, string> LigAyrilma = new Dictionary<string, string>
        {
            ["TR1"] = "Süper Lig'den", ["GB1"] = "Premier Lig'den", ["ES1"] = "La Liga'dan",
            ["IT1"] = "Serie A'dan", ["L1"] = "Bundesliga'dan", ["FR1"] = "Ligue 1'den",
        };

        public static IReadOnlyList<ITop10Uretici> Hepsi { get; } = new ITop10Uretici[]
        {
            new TransferUretici("T1"), new TransferUretici("T2"), new TransferUretici("T3"), new TransferUretici("T4"),
            new TransferUretici("T5"), new TransferUretici("T8"), new BallonDorUretici(),
            new SezonUretici("S1"), new SezonUretici("S2"), new SezonUretici("S3"), new SezonUretici("S4"),
            new SezonUretici("S5"), new SezonUretici("S6"), new SezonUretici("S7"), new SezonUretici("S8"),
            new SezonUretici("S9"),
            new DegerUretici("P1"), new DegerUretici("P2"), new DegerUretici("P3"), new DegerUretici("P4"),
            new KaynakUretici("K1"), new KaynakUretici("K2"), new KaynakUretici("K3"), new KaynakUretici("K4"),
            new KaynakUretici("K5"), new KaynakUretici("K6"), new KaynakUretici("K7"), new KaynakUretici("K8"),
            new KaynakUretici("K9"), new KaynakUretici("K10"), new KaynakUretici("K11"),
            new KaynakUretici("B2"), new KaynakUretici("B3"),
            new FormaUretici("F1"), new FormaUretici("F2"), new FormaUretici("F3"), new FormaUretici("F4"),
            new HocaDonemiUretici(),
        };

        // Son biten sezonun başlangıç yılı: sezon 1 Temmuz'da değişir. 3 Aralık 2026 -> 2025 (2025/26).
        public static int SonBitenSezonYili(DateTime bugun) => bugun.Month >= 7 ? bugun.Year - 1 : bugun.Year - 2;

        // Bütün üreticilerin listeleri
        public static IEnumerable<ListeAdayi> HepsiniUret(Top10SoruSecici.Veri veri, DateTime bugun) =>
            Hepsi.SelectMany(u => u.Uret(veri, bugun));

        // "2000'den bugüne · Aralık 2026 itibarıyla" (Top10SoruSecici'nin canlı hesabı da kullanır)
        internal static IReadOnlyList<Yazi> Donem(DateTime bugun) => new[]
        {
            Metinler.Yaz($"{BaslangicYili}'den bugüne", "top10.note.since_until", ("year", $"{BaslangicYili}")),
            Metinler.Yaz($"{Top10SezonMetinleri.Ay(bugun)} itibarıyla", "top10.note.as_of", ("month", Metinler.Ay(bugun))),
        };
    }

    // T1-T5 ve B1 başlıkları: hem bu üreticiler hem canlı hesap (Top10SoruSecici) kullanır
    public static class Top10TransferBasliklari
    {
        public static Yazi KulupTransferleri(string tmId, string ad, string iyelik) =>
            Metinler.Yaz($"{iyelik} en pahalı 10 transferi", "top10.title.club_record_signings", ("club", Metinler.Kulup(tmId, ad)));

        public static Yazi KulupSatislari(string tmId, string ad, string iyelik) =>
            Metinler.Yaz($"{iyelik} en pahalı 10 satışı", "top10.title.club_record_sales", ("club", Metinler.Kulup(tmId, ad)));

        public static Yazi LigTransferleri(string lig) => Metinler.Yaz($"{Top10SoruSecici.LigIyelik[lig]} en pahalı 10 transferi",
            "top10.title.league_record_signings", ("league", Metinler.Lig(lig)));

        public static Yazi UlkeTransferleri(string ulke) => Metinler.Yaz($"En pahalı 10 {Top10SoruSecici.UlkeSifatlari[ulke]} oyuncu",
            "top10.title.most_expensive_by_nationality", ("nationality", Metinler.Uyruklu(ulke)));

        public static IReadOnlyList<Yazi> UlkeNotu(IReadOnlyList<Yazi> donem) =>
            donem.Prepend(Metinler.Yaz("Oyuncunun en yüksek bonservisi", "top10.note.highest_fee")).ToList();

        // sezon: Transfermarkt biçiminde ("18/19")
        public static Yazi SezonTransferleri(string sezon) => Metinler.Yaz($"{Top10SoruSecici.SezonAdi(sezon)} sezonunun en pahalı 10 transferi",
            "top10.title.season_record_signings", ("season", Top10SoruSecici.SezonAdi(sezon)));

        // fifa: 2010-2015, oy yüzdesiyle sıralanan FIFA Ballon d'Or
        public static Yazi BallonDor(int yil, bool fifa) => Metinler.Yaz($"{yil} {(fifa ? "FIFA Ballon d'Or" : "Ballon d'Or")} sıralamasında ilk 10",
            "top10.title.award_ranking", ("year", $"{yil}"), ("award", Metinler.Anahtar(fifa ? "award.fifa_ballon_dor" : "award.ballon_dor")));

        public static IReadOnlyList<Yazi> BallonDorNotu(bool fifa) => new[]
        {
            fifa ? Metinler.Yaz("Oy yüzdesine göre", "top10.note.by_vote_share") : Metinler.Yaz("Aldığı puana göre", "top10.note.by_points"),
        };

        // Puan, yoksa oy yüzdesi, o da yoksa sıra ("3.")
        public static Yazi BallonDorDegeri(Top10SoruSecici.BallonDorSatiri s) =>
            s.Puan != null ? Metinler.Puan(s.Puan.Value.ToString("0.##", CultureInfo.InvariantCulture))
            : s.Yuzde != null ? Metinler.Yuzde(s.Yuzde.Value)
            : $"{s.Sira}.";
    }

    // Transfer ekseni: T1 kulübün en pahalı 10 transferi, T2 kulübün en pahalı 10 satışı, T3 ligin en pahalı 10
    // transferi, T4 en pahalı 10 [ülke]li oyuncu, T5 sezonun en pahalı 10 transferi, T8 ligden ayrılan en pahalı 10 oyuncu.
    // Sadece bedelli transferler, BaslangicYili'ndan sonrası. Oyuncu listede bir kez, en yüksek bedeliyle (eşit bedelde
    // eski tarihli kaydı). Eşitlikte eski tarihli üstte.
    public class TransferUretici : ITop10Uretici
    {
        public string Sablon { get; }

        public TransferUretici(string sablon) => Sablon = sablon;

        public IEnumerable<ListeAdayi> Uret(Top10SoruSecici.Veri veri, DateTime bugun)
        {
            var transferler = veri.Transferler
                .Where(t => t.Bedel > 0 && t.Tarih.HasValue && t.Tarih.Value.Year >= Top10Ureticiler.BaslangicYili &&
                            veri.Oyuncular.ContainsKey(t.OyuncuId))
                .ToList();
            var donem = Top10Ureticiler.Donem(bugun);
            HashSet<string> LigKulupleri(string lig) =>
                veri.Kulupler.Where(k => k.Lig == lig).Select(k => k.TransfermarktId).ToHashSet();
            ListeAdayi Liste(string anahtar, Yazi baslik, IReadOnlyList<Yazi>? alt, IEnumerable<Top10SoruSecici.Transfer> secilen) =>
                ListeAdayi.Yaz(Sablon, anahtar, baslik, alt, Kayitlar(secilen, veri));

            switch (Sablon)
            {
                case "T1":
                case "T2":
                    foreach (var kulup in Top10Ureticiler.Kulupler)
                    {
                        var (iyelik, ad) = (Top10SoruSecici.KulupIyelik[kulup], Top10SezonMetinleri.KulupAdi(kulup));
                        yield return Sablon == "T1"
                            ? Liste(kulup, Top10TransferBasliklari.KulupTransferleri(kulup, ad, iyelik), donem, transferler.Where(t => t.YeniKulupTmId == kulup))
                            : Liste(kulup, Top10TransferBasliklari.KulupSatislari(kulup, ad, iyelik), donem, transferler.Where(t => t.EskiKulupTmId == kulup));
                    }
                    break;

                case "T3":
                    foreach (var lig in Top10SoruSecici.LigIyelik.Keys)
                    {
                        var ligde = LigKulupleri(lig);
                        yield return Liste(lig, Top10TransferBasliklari.LigTransferleri(lig), donem,
                            transferler.Where(t => t.YeniKulupTmId != null && ligde.Contains(t.YeniKulupTmId)));
                    }
                    break;

                case "T4":
                    foreach (var ulke in Top10Ureticiler.Ulkeler)
                    {
                        yield return Liste(ulke, Top10TransferBasliklari.UlkeTransferleri(ulke), Top10TransferBasliklari.UlkeNotu(donem),
                            transferler.Where(t => veri.Oyuncular[t.OyuncuId].Uyruk == ulke));
                    }
                    break;

                case "T5":
                    // Sadece biten sezonlar: yarım kalan sezon sorulmaz
                    int son = Top10Ureticiler.SonBitenSezonYili(bugun);
                    foreach (var sezon in transferler.Select(t => t.Sezon)
                                 .Where(s => Top10SoruSecici.SezonYili(s) is int y && y >= Top10Ureticiler.BaslangicYili && y <= son)
                                 .Distinct().OrderBy(s => s, StringComparer.Ordinal))
                    {
                        yield return Liste(sezon!, Top10TransferBasliklari.SezonTransferleri(sezon!), null,
                            transferler.Where(t => t.Sezon == sezon));
                    }
                    break;

                case "T8":
                    // Satıcı kulüp ligde, alıcı kulüp lig dışında
                    foreach (var (lig, ayrilma) in Top10Ureticiler.LigAyrilma)
                    {
                        var ligde = LigKulupleri(lig);
                        yield return Liste(lig, Metinler.Yaz($"{ayrilma} ayrılan en pahalı 10 oyuncu",
                                "top10.title.league_record_departures", ("league", Metinler.Lig(lig))), donem,
                            transferler.Where(t => t.EskiKulupTmId != null && ligde.Contains(t.EskiKulupTmId) &&
                                                   t.YeniKulupTmId != null && !ligde.Contains(t.YeniKulupTmId)));
                    }
                    break;

                default:
                    throw new InvalidOperationException($"Transfer üreticisi bu şablonu bilmiyor: {Sablon}");
            }
        }

        // H1 de kullanır (Top10HocaUreticileri)
        internal static List<Kayit> Kayitlar(IEnumerable<Top10SoruSecici.Transfer> transferler, Top10SoruSecici.Veri veri) =>
            transferler
                .GroupBy(t => t.OyuncuId)
                .Select(g => g.OrderByDescending(t => t.Bedel).ThenBy(t => t.Tarih).First())
                .Select(t =>
                {
                    var o = veri.Oyuncular[t.OyuncuId];
                    return Kayit.Yaz(t.OyuncuId, o.Isim, o.Uyruk, t.Bedel, (t.Tarih ?? DateTime.MaxValue).Ticks,
                        Metinler.Milyon(t.Bedel));
                })
                .ToList();
    }

    // Ödül ekseni: B1 bir yılın Ballon d'Or sıralamasında ilk 10 (2000'den son törene). Değer uygulamada görünmez.
    // İlk 10'daki bir oyuncu veritabanında yoksa liste reddedilir. 10. ve 11. aynı sıradaysa (paylaşılan sıra) ikincil
    // ölçüt yoktur, liste reddedilir.
    public class BallonDorUretici : ITop10Uretici
    {
        public string Sablon => "B1";

        public IEnumerable<ListeAdayi> Uret(Top10SoruSecici.Veri veri, DateTime bugun)
        {
            foreach (var yil in veri.BallonDor.Select(b => b.Yil).Where(y => y >= Top10Ureticiler.BaslangicYili).Distinct().OrderBy(y => y))
            {
                var satirlar = veri.BallonDor.Where(b => b.Yil == yil).ToList();
                bool fifa = satirlar.All(s => s.Puan == null && s.Yuzde != null);
                var eksik = satirlar.Where(s => s.Sira <= Top10Banka.ListeBoyu && (s.OyuncuId == null || !veri.Oyuncular.ContainsKey(s.OyuncuId))).ToList();

                var kayitlar = satirlar
                    .Where(s => s.OyuncuId != null && veri.Oyuncular.ContainsKey(s.OyuncuId))
                    .GroupBy(s => s.OyuncuId!)
                    .Select(g => g.OrderBy(s => s.Sira).First())
                    .Select(s =>
                    {
                        var o = veri.Oyuncular[s.OyuncuId!];
                        return Kayit.Yaz(s.OyuncuId, o.Isim, o.Uyruk, -s.Sira, null, Top10TransferBasliklari.BallonDorDegeri(s));
                    })
                    .ToList();

                yield return ListeAdayi.Yaz(Sablon, yil.ToString(CultureInfo.InvariantCulture),
                    Top10TransferBasliklari.BallonDor(yil, fifa), Top10TransferBasliklari.BallonDorNotu(fifa), kayitlar,
                    redNedeni: eksik.Count > 0 ? $"ilk 10'da veritabanında olmayan {eksik.Count} oyuncu" : null);
            }
        }
    }
}
