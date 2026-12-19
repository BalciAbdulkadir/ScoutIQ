using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using static ScoutIQ.API.Oyunlar.Top10Banka;

namespace ScoutIQ.API.Oyunlar
{
    // Kaynaklı listelerin metinleri ve sözlükleri (Adım 5)
    public static class Top10KaynakMetinleri
    {
        // K5, K6, K8: kaynak tablosundaki anahtar (Türkçe milli takım adı) -> uyruk (Transfermarkt'taki İngilizce ad,
        // Top10Ureticiler.Ulkeler ile aynı). Bankaya bu anahtarla yazılır ki konu kuralı T4 ve P4 ile aynı ülkeyi tanısın.
        public static readonly IReadOnlyDictionary<string, string> MilliTakimUyrugu = new Dictionary<string, string>
        {
            ["Türkiye"] = "Türkiye", ["Brezilya"] = "Brazil", ["Arjantin"] = "Argentina", ["Fransa"] = "France",
            ["İngiltere"] = "England", ["İspanya"] = "Spain", ["Almanya"] = "Germany", ["İtalya"] = "Italy",
            ["Portekiz"] = "Portugal", ["Hollanda"] = "Netherlands", ["Belçika"] = "Belgium", ["Hırvatistan"] = "Croatia",
            ["Kolombiya"] = "Colombia", ["Uruguay"] = "Uruguay", ["Fas"] = "Morocco",
        };

        // K9 başlığı: "Türkiye Kupası'nın son 10 şampiyonu"
        public static readonly IReadOnlyDictionary<string, string> KupaIyelik = new Dictionary<string, string>
        {
            ["TRP"] = "Türkiye Kupası'nın", ["FAC"] = "FA Cup'ın", ["CDR"] = "Copa del Rey'in",
            ["CIT"] = "Coppa Italia'nın", ["DFB"] = "DFB-Pokal'ın", ["FRC"] = "Coupe de France'ın",
        };

        public const string ElemeHaric = "Eleme turları hariç";
        public const string ButunResmiMaclar = "Bütün resmi maçlar";
        public const string SadeceSuperLig = "Sadece Süper Lig maçları";
        public const string GeciciHocaHaric = "Geçici hocalar hariç";
        public const string HocaDonemleri = "Aynı hocanın iki dönemi ayrı satırdır";
        public const string HocaAltBasligi = GeciciHocaHaric + Metinler.Ayrac + HocaDonemleri;

        // K2: 2008/09'a kadar UEFA Kupası, sonra Avrupa Ligi
        public const int SonUefaKupasi = 2008;

        public static string MilliTakim(string ad) => $"{ad} Milli Takımı";

        // K3'ün turnuvası: "DK2022" -> 2022 Dünya Kupası, "EURO2024" -> EURO 2024; tanınmayan anahtarda kaynaktaki ad
        public static Metin Turnuva(string anahtar, string ad) =>
            anahtar.StartsWith("DK", StringComparison.Ordinal) ? Metinler.Anahtar("tournament.world_cup", ("year", anahtar[2..]))
            : anahtar.StartsWith("EURO", StringComparison.Ordinal) ? Metinler.Anahtar("tournament.euro", ("year", anahtar[4..]))
            : new Metin { ["isim"] = ad };

        // Kaynaktaki satır ipucu: "2021–2024", "2024/25" ya da kupa finalinde "2023/24 · şampiyon"
        public static IReadOnlyList<Yazi>? Ipucu(string? ipucu) => ipucu?.Split(Metinler.Ayrac).Select(p => p switch
        {
            "şampiyon" => Metinler.Yaz(p, "top10.value.winner"),
            "finalist" => Metinler.Yaz(p, "top10.value.runner_up"),
            _ => (Yazi)p,
        }).ToList();
    }

    // Kaynaklı listeler (Adım 5): top10_kaynak_listeleri'ndeki (Adım 4, Wikipedia; K11 kendi verimizden) durumu tamam olan
    // her liste bankaya bir liste olarak girer. Katalog 01_soru_havuzu.md K ve B tabloları.
    //   K1 Şampiyonlar Ligi, K2 UEFA Kupası / Avrupa Ligi, K3 Dünya Kupası / EURO gol krallığı; K4 kulüp tarihinin
    //   golcüleri; K5 / K6 milli takım tarihinin golcüleri / en çok maça çıkanları; K7 / K8 kulübün / milli takımın son 10
    //   teknik direktörü; K9 kupanın son 10 şampiyonu; K10 son 5 kupa finali; K11 Beşiktaş ve Trabzonspor'un Süper Lig
    //   golcüleri; B2 / B3 Kopa / Yashin Trofesi sıralaması.
    // Eşitlik (10. ile 11.):
    //   - K1, K2: o turnuva-sezondaki maç sayısı (oyuncu_sezon_istatistikleri, CL / UEFA / EL), az maç üstte.
    //   - K3: Dünya Kupası ve EURO maçları tabloda yok, eşitlikte liste red.
    //   - K4, K11: satırdaki maç sayısı, az maç üstte.
    //   - K5, K6, B2, B3: ölçüt yok, red.
    //   Maç bilinmiyorsa ya da o da eşitse red (Top10Banka.Kontrol).
    //   K1 ve K2'de 10. ile 11. eşitse liste kendiliğinden onaylanmaz, aday kalır: kaynakta sadece 11 satır saklandığı
    //   için aynı gollü, daha az maçlı bir 12. oyuncu görünmez (3 Aralık 2026 kararı).
    // Satır sırası kaynaktaki sıradır: son 10 listelerinde ve ödül sıralamalarında Kayit.Deger = -sira.
    // Cevabı veritabanında olmayan satır eşleşmemiş sayılır (CevapId boş); ilk 10'a girerse liste red.
    public class KaynakUretici : ITop10Uretici
    {
        public const string Tamam = "tamam";
        public const string EsitlikAdayNedeni = "10. ile 11. eşitliği maçla çözüldü, kaynakta 12. satır yok";

        public string Sablon { get; }

        public KaynakUretici(string sablon) => Sablon = sablon;

        public IEnumerable<ListeAdayi> Uret(Top10SoruSecici.Veri veri, DateTime bugun)
        {
            if (veri.KaynakListeleri == null) yield break;
            // K1, K2: eşitlik maç sayısıyla çözülür; sezon verisi okunamadıysa bu doldurmada üretilmez (yanlış red
            // bankada kalmasın)
            bool macGerekir = MacGerekir(Sablon);
            if (macGerekir && veri.Sezonlar == null) yield break;

            Dictionary<(string, int, string), int>? maclar = macGerekir
                ? veri.Sezonlar!.GroupBy(r => (r.OyuncuId, r.Sezon, r.TurnuvaId)).ToDictionary(g => g.Key, g => g.Sum(r => r.Mac))
                : null;
            var kulupIsimleri = veri.Kulupler.GroupBy(k => k.Id).ToDictionary(g => g.Key, g => g.First().Isim);

            foreach (var liste in veri.KaynakListeleri
                         .Where(l => l.Kod == Sablon && l.Durum == Tamam)
                         .OrderBy(l => l.Anahtar, StringComparer.Ordinal))
            {
                var aday = Liste(liste, veri, maclar, kulupIsimleri);
                if (aday != null) yield return aday;
            }
        }

        private ListeAdayi? Liste(Top10SoruSecici.KaynakListesi l, Top10SoruSecici.Veri veri,
            Dictionary<(string, int, string), int>? maclar, Dictionary<string, string> kulupIsimleri)
        {
            var ad = l.BaslikDegiskeni;
            var anahtar = l.Anahtar;
            int? sezon = int.TryParse(l.Anahtar, NumberStyles.None, CultureInfo.InvariantCulture, out var y) ? y : null;
            Yazi baslik;
            IReadOnlyList<Yazi>? alt = null;
            string? turnuva = null;  // K1, K2: maç sayısının turnuvası

            switch (Sablon)
            {
                case "K1":
                    if (sezon == null) return null;
                    turnuva = Turnuvalar.SampiyonlarLigi;
                    baslik = Metinler.Yaz($"{Top10SezonMetinleri.Sezon(sezon.Value)} Şampiyonlar Ligi gol krallığı: ilk 10",
                        "top10.title.tournament_season_scorers", ("season", Top10SezonMetinleri.Sezon(sezon.Value)),
                        ("tournament", Metinler.Anahtar("tournament.champions_league")));
                    alt = Top10Notlari.Alt(Top10KaynakMetinleri.ElemeHaric, AzMactaUstte);
                    break;
                case "K2":
                    if (sezon == null) return null;
                    bool uefa = sezon <= Top10KaynakMetinleri.SonUefaKupasi;
                    turnuva = uefa ? "UEFA" : "EL";
                    baslik = Metinler.Yaz($"{Top10SezonMetinleri.Sezon(sezon.Value)} {(uefa ? "UEFA Kupası" : "Avrupa Ligi")} gol krallığı: ilk 10",
                        "top10.title.tournament_season_scorers", ("season", Top10SezonMetinleri.Sezon(sezon.Value)),
                        ("tournament", Metinler.Anahtar(uefa ? "tournament.uefa_cup" : "tournament.europa_league")));
                    alt = Top10Notlari.Alt(Top10KaynakMetinleri.ElemeHaric, AzMactaUstte);
                    break;
                case "K3":
                    baslik = Metinler.Yaz($"{ad} gol krallığı: ilk 10", "top10.title.tournament_scorers",
                        ("tournament", Top10KaynakMetinleri.Turnuva(l.Anahtar, ad)));
                    break;
                case "K4":
                    baslik = Metinler.Yaz($"{KulupAdi(l.Anahtar, ad)} tarihinin en golcü 10 oyuncusu", "top10.title.club_all_time_scorers",
                        ("club", Kulup(l.Anahtar, ad)));
                    alt = Top10Notlari.Alt(Top10KaynakMetinleri.ButunResmiMaclar, AzMacaCikanUstte);
                    break;
                case "K11":
                    int son = Top10Ureticiler.SonBitenSezonYili(l.CekimTarihi);
                    baslik = Metinler.Yaz($"Süper Lig tarihinde {KulupAdi(l.Anahtar, ad)} formasıyla en çok gol atan 10 oyuncu",
                        "top10.title.league_all_time_scorers_for_club", ("club", Kulup(l.Anahtar, ad)), ("league", Metinler.Lig("TR1")));
                    alt = new[]
                    {
                        Top10Notlari.Not(Top10KaynakMetinleri.SadeceSuperLig),
                        Metinler.Yaz($"{Top10SezonMetinleri.Sezon(son)} sonuna kadar", "top10.note.until_season_end",
                            ("season", Top10SezonMetinleri.Sezon(son))),
                        Top10Notlari.Not(AzMacaCikanUstte),
                    };
                    break;
                case "K5":
                case "K6":
                    if (!Top10KaynakMetinleri.MilliTakimUyrugu.TryGetValue(l.Anahtar, out var uyruk5)) return null;
                    anahtar = uyruk5;
                    baslik = Sablon == "K5"
                        ? Metinler.Yaz($"{Top10KaynakMetinleri.MilliTakim(ad)} tarihinin en golcü 10 oyuncusu",
                            "top10.title.national_team_all_time_scorers", ("country", Metinler.Ulke(uyruk5)))
                        : Metinler.Yaz($"{Top10KaynakMetinleri.MilliTakim(ad)} tarihinin en çok maça çıkan 10 oyuncusu",
                            "top10.title.national_team_all_time_appearances", ("country", Metinler.Ulke(uyruk5)));
                    break;
                case "K7":
                    baslik = Metinler.Yaz($"{(Top10SoruSecici.KulupIyelik.TryGetValue(l.Anahtar, out var iy) ? iy : $"{ad} kulübünün")} son 10 teknik direktörü",
                        "top10.title.club_last_managers", ("club", Kulup(l.Anahtar, ad)));
                    alt = Top10Notlari.Alt(Top10KaynakMetinleri.GeciciHocaHaric, Top10KaynakMetinleri.HocaDonemleri);
                    break;
                case "K8":
                    if (!Top10KaynakMetinleri.MilliTakimUyrugu.TryGetValue(l.Anahtar, out var uyruk8)) return null;
                    anahtar = uyruk8;
                    baslik = Metinler.Yaz($"{Top10KaynakMetinleri.MilliTakim(ad)}'nın son 10 teknik direktörü",
                        "top10.title.national_team_last_managers", ("country", Metinler.Ulke(uyruk8)));
                    alt = Top10Notlari.Alt(Top10KaynakMetinleri.GeciciHocaHaric, Top10KaynakMetinleri.HocaDonemleri);
                    break;
                case "K9":
                    baslik = Metinler.Yaz($"{(Top10KaynakMetinleri.KupaIyelik.TryGetValue(l.Anahtar, out var ki) ? ki : $"{ad} kupasının")} son 10 şampiyonu",
                        "top10.title.cup_last_winners", ("cup", Metinler.Kupa(l.Anahtar, ad)));
                    break;
                case "K10":
                    baslik = Metinler.Yaz($"Son 5 {ad} finali: şampiyonlar ve finalistler", "top10.title.cup_last_finals",
                        ("cup", Metinler.Kupa(l.Anahtar, ad)));
                    break;
                case "B2":
                case "B3":
                    baslik = Metinler.Yaz($"{ad} {(Sablon == "B2" ? "Kopa" : "Yashin")} Trofesi sıralamasında ilk 10", "top10.title.award_ranking",
                        ("year", ad), ("award", Metinler.Anahtar(Sablon == "B2" ? "award.kopa" : "award.yashin")));
                    break;
                default:
                    throw new InvalidOperationException($"Kaynak üreticisi bu şablonu bilmiyor: {Sablon}");
            }

            var ayar = Ayar(Sablon);
            var kayitlar = new List<Kayit>();
            string? red = null;
            foreach (var s in l.Satirlar.OrderBy(s => s.Sira))
            {
                if (ayar.CevapTipi == CevapOyuncu)
                {
                    // Veritabanında olmayan oyuncu cevap olamaz: eşleşmemiş sayılır
                    Top10SoruSecici.OyuncuBilgisi? o = null;
                    var id = s.CevapId != null && veri.Oyuncular.TryGetValue(s.CevapId, out o) ? s.CevapId : null;
                    var isim = o?.Isim ?? s.KaynakIsim;
                    if (Sablon is "B2" or "B3")
                    {
                        kayitlar.Add(Kayit.Yaz(id, isim, o?.Uyruk, -s.Sira, null,
                            s.Deger is double puan ? Metinler.Puan(puan.ToString("0.##", CultureInfo.InvariantCulture)) : $"{s.Sira}."));
                        continue;
                    }
                    if (s.Deger is not double deger)
                    {
                        red ??= $"değeri olmayan satır: {s.KaynakIsim}";
                        continue;
                    }
                    double? ikincil = Sablon switch
                    {
                        "K1" or "K2" => id != null && maclar!.TryGetValue((id, sezon!.Value, turnuva!), out var m) ? m : null,
                        "K4" or "K11" => s.Mac,
                        _ => null,
                    };
                    var sayi = (int)Math.Round(deger, MidpointRounding.AwayFromZero);
                    var metin = Sablon == "K6" ? Metinler.Mac(sayi) : Metinler.Gol(sayi);
                    kayitlar.Add(Kayit.Yaz(id, isim, o?.Uyruk, deger, ikincil, metin));
                }
                else
                {
                    // Hoca ve kulüp cevaplı son 10 listeleri: kaynaktaki sıra, ipucu satırda. Hocanın uyruğu Türkçe
                    // tutulduğu (teknik_direktorler.ulke) ve bayrak İngilizce ad beklediği için yazılmaz (Adım 6).
                    string? isim = s.CevapId == null ? null
                        : ayar.CevapTipi == CevapHoca ? (veri.Hocalar != null && veri.Hocalar.TryGetValue(s.CevapId, out var h) ? h : null)
                        : (kulupIsimleri.TryGetValue(s.CevapId, out var k) ? k : null);
                    kayitlar.Add(Kayit.Yaz(s.CevapId, isim ?? s.KaynakIsim, null, -s.Sira, null, null, Top10KaynakMetinleri.Ipucu(s.Ipucu)));
                }
            }

            // K1, K2: 10. ile 11. eşitse (maçla çözülse bile) elle onay
            string? adayNedeni = null;
            if (MacGerekir(Sablon))
            {
                var degerler = kayitlar.Select(k => k.Deger).OrderByDescending(d => d).ToList();
                if (degerler.Count > ListeBoyu && degerler[ListeBoyu - 1] == degerler[ListeBoyu]) adayNedeni = EsitlikAdayNedeni;
            }

            return ListeAdayi.Yaz(Sablon, anahtar, baslik, alt, kayitlar, KaynakWikipedia, l.KaynakUrl, redNedeni: red,
                adayNedeni: adayNedeni);
        }

        private static bool MacGerekir(string sablon) => sablon is "K1" or "K2";

        private static string KulupAdi(string tmId, string yedek) =>
            Top10SoruSecici.KulupIyelik.ContainsKey(tmId) ? Top10SezonMetinleri.KulupAdi(tmId) : yedek;

        private static Metin Kulup(string tmId, string yedek) => Metinler.Kulup(tmId, KulupAdi(tmId, yedek));
    }
}
