using System;
using System.Collections.Generic;
using System.Linq;
using static ScoutIQ.API.Oyunlar.Top10Banka;

namespace ScoutIQ.API.Oyunlar
{
    // Forma numarası listelerinin sabitleri ve metinleri (Adım 7b)
    public static class Top10FormaMetinleri
    {
        // Katalog §1: 29 kulüpten forma sorularında kullanılmayan (*) 10'u çıkınca kalan 19 kulüp. Başlıktaki bulunma hali
        // ("Galatasaray'da 10 numarayı giyen …"). data_miner/forma_numaralari.py KULUPLER ile aynı kulüpler.
        public static readonly IReadOnlyDictionary<string, string> KulupBulunma = new Dictionary<string, string>
        {
            ["985"] = "Manchester United'da", ["281"] = "Manchester City'de", ["31"] = "Liverpool'da",
            ["11"] = "Arsenal'de", ["631"] = "Chelsea'de", ["148"] = "Tottenham'da",
            ["418"] = "Real Madrid'de", ["131"] = "Barcelona'da", ["13"] = "Atlético Madrid'de",
            ["506"] = "Juventus'ta", ["5"] = "Milan'da", ["46"] = "Inter'de", ["12"] = "Roma'da",
            ["27"] = "Bayern Münih'te", ["16"] = "Borussia Dortmund'da", ["583"] = "PSG'de",
            ["141"] = "Galatasaray'da", ["36"] = "Fenerbahçe'de", ["114"] = "Beşiktaş'ta",
        };

        // Katalog §1: 15 milli takımdan yıldızlılar (Kolombiya, Uruguay, Fas) çıkınca kalan 12 (uyruk, Top10Ureticiler.Ulkeler
        // ile aynı adlar). forma_numaralari.py MILLI_TAKIMLAR ile aynı takımlar.
        public static readonly IReadOnlyList<string> MilliTakimlar = new[]
        {
            "Türkiye", "Brazil", "Argentina", "France", "England", "Spain", "Germany", "Italy", "Portugal", "Netherlands",
            "Belgium", "Croatia",
        };

        // Copa América'ya katılan takımlarımız (alt başlıkta EURO yerine Copa América yazar)
        public static readonly IReadOnlySet<string> GuneyAmerika = new HashSet<string> { "Brazil", "Argentina" };

        // Şablon -> numara
        public static readonly IReadOnlyDictionary<string, int> Numara = new Dictionary<string, int>
        {
            ["F1"] = 10, ["F2"] = 7, ["F3"] = 10, ["F4"] = 7,
        };

        // Uyruk -> Türkçe ad (Top10KaynakMetinleri.MilliTakimUyrugu'nun tersi)
        public static readonly IReadOnlyDictionary<string, string> UlkeAdi =
            Top10KaynakMetinleri.MilliTakimUyrugu.ToDictionary(k => k.Value, k => k.Key);

        // Şüpheli işareti: o sezon kulüpte bu kadar ve daha çok maçı olup numarası boş görünen oyuncu
        public const int SupheliMac = 5;

        // durum_nedeni'nde en fazla bu kadar şüpheli yazılır, kalanı "+N daha"
        public const int SupheliYazilan = 5;

        public const string DonemAltBasligi = "Aynı oyuncunun ayrı dönemleri ayrı satırdır";
        public const string SezonKadrolari = "Sezon kadrolarına göre";
        public const string DunyaKupasiVeEuro = "Dünya Kupası ve EURO kadroları";
        public const string DunyaKupasiVeCopa = "Dünya Kupası ve Copa América kadroları";
        public const string SupheliNedeni = "sezon ortası numara eksik olabilir";

        // Dönem ipucu: 2019/20-2022/23 -> "2019–2023"
        public static string Donem(int ilkSezon, int sonSezon) => $"{ilkSezon}–{sonSezon + 1}";

        // Turnuva yılları ipucu: tek turnuva "2014", birden fazla "2014–2022"
        public static string TurnuvaYillari(int ilk, int son) => ilk == son ? $"{ilk}" : $"{ilk}–{son}";
    }

    // Forma numaraları (Adım 7b): oyuncu_forma_numaralari'ndan (057) F1-F4. Katalog 01_soru_havuzu.md F tablosu.
    //   F1 / F2: "{Kulüp}'te 10 / 7 numarayı giyen son 10 oyuncu" (19 kulüp, Transfermarkt sezon kadroları).
    //     - Son 10 türü, kronolojik (en yeni üstte). Satır bir dönemdir: aynı oyuncunun art arda sezonları tek satır,
    //       ipucu "2019–2023". Oyuncu numarayı iki ayrı dönem giydiyse iki satır olur (tek tahmin ikisini doldurur).
    //     - Kadrosu çekilmiş bir sezonda numara boşsa o sezon atlanır, dönem bölünmez. Kadrosu hiç çekilmemiş sezon (o
    //       kulüp-sezonda tabloda hiç satır yok) numaranın boş kaldığı sezon sayılmaz: listenin sezonlarındaysa liste red.
    //     - Bir sezonda numarayı iki oyuncu giydiyse (sezon ortası değişim) önceki sezonun sahibi önce sayılır.
    //     - Şüpheli işareti (5 Aralık 2026 kararı): listenin sezonlarından (en eski satırın ilk sezonundan son biten sezona)
    //       numaranın boş kaldığı ya da el değiştirdiği sezonlarda kulüpte 5+ maçı olup (oyuncu_sezon_istatistikleri, eleme
    //       turları hariç bütün kulvarlar) kadroda numarası görünmeyen oyuncu varsa liste kendiliğinden onaylanmaz, aday
    //       kalır; durum_nedeni "sezon ortası numara eksik olabilir: {oyuncu}, {sezon}". El değiştirdiği sezon: numarayı
    //       giyenler, numaranın giyildiği bir önceki sezondakilerden farklı (ya da önceki yok). Numara aynı oyuncudayken
    //       sezon ortası ayrılan oyuncular listeyi aday bırakmaz.
    //       Sezon istatistikleri okunamadıysa F1 / F2 bu doldurmada üretilmez (yanlış onay bankada kalmasın).
    //   F3 / F4: "{Milli takım}'nda 10 / 7 numarayı giyen son 10 farklı oyuncu" (12 milli takım; Dünya Kupası, EURO ve
    //     Copa América kadroları, Wikipedia). Satır bir oyuncu, en son giydiği turnuvaya göre en yeni üstte; ipucu numarayı
    //     giydiği turnuvaların yılları ("2010–2022"). 10 farklı oyuncu çıkmayan milli takım için liste üretilmez.
    // Ortak: en az 6 farklı oyuncu ve tanınırlık standart kural (Top10Banka.Kontrol, Son10Taninirlik). Veritabanında
    // bulunamayan oyuncu satırı eşleşmemiş sayılır (CevapId boş); ilk 10'a girerse liste red.
    public class FormaUretici : ITop10Uretici
    {
        public string Sablon { get; }

        public FormaUretici(string sablon) => Sablon = sablon;

        private record Donem(string Anahtar, string? OyuncuId, string Isim, int Ilk, int Son);

        public IEnumerable<ListeAdayi> Uret(Top10SoruSecici.Veri veri, DateTime bugun)
        {
            if (veri.FormaNumaralari == null) return Enumerable.Empty<ListeAdayi>();
            int numara = Top10FormaMetinleri.Numara[Sablon];
            return Sablon is "F1" or "F2" ? Kulupler(veri, bugun, numara) : MilliTakimlar(veri, numara);
        }

        // Satırın oyuncusu: veritabanındaki kimlik, yoksa kaynaktaki isim (eşleşmeyen iki oyuncu karışmasın)
        private static string OyuncuAnahtari(Top10SoruSecici.FormaSatiri f) => f.OyuncuId ?? "?" + f.Isim;

        private Kayit Yap(Top10SoruSecici.Veri veri, Donem d, string ipucu)
        {
            Top10SoruSecici.OyuncuBilgisi? o = null;
            var id = d.OyuncuId != null && veri.Oyuncular.TryGetValue(d.OyuncuId, out o) ? d.OyuncuId : null;
            // Kronolojik: son sezonu yeni olan üstte, eşitse sonra başlayan üstte
            return Kayit.Yaz(id, o?.Isim ?? d.Isim, o?.Uyruk, d.Son, -d.Ilk, null, new Yazi[] { ipucu });
        }

        private IEnumerable<ListeAdayi> Kulupler(Top10SoruSecici.Veri veri, DateTime bugun, int numara)
        {
            // Şüpheli kontrolü sezon istatistiği ister
            if (veri.Sezonlar == null) yield break;

            int son = Top10Ureticiler.SonBitenSezonYili(bugun);
            int ilk = Top10Ureticiler.BaslangicYili;
            var kulupSatirlari = veri.FormaNumaralari!
                .Where(f => f.KulupTmId != null && f.Sezon >= ilk && f.Sezon <= son)
                .ToLookup(f => f.KulupTmId!);
            var maclar = veri.Sezonlar
                .Where(r => r.Sezon >= ilk && r.Sezon <= son && Turnuvalar.Kulvar(r.TurnuvaId))
                .GroupBy(r => (r.KulupTmId, r.Sezon, r.OyuncuId))
                .Select(g => (g.Key.KulupTmId, g.Key.Sezon, g.Key.OyuncuId, Mac: g.Sum(r => r.Mac)))
                .Where(x => x.Mac >= Top10FormaMetinleri.SupheliMac)
                .ToLookup(x => (x.KulupTmId, x.Sezon));

            foreach (var (kulup, bulunma) in Top10FormaMetinleri.KulupBulunma)
            {
                var satirlar = kulupSatirlari[kulup].ToList();
                if (satirlar.Count == 0) continue;  // kulüp hiç çekilmemiş
                var sezonlar = satirlar.ToLookup(f => f.Sezon);
                var donemler = Donemler(Enumerable.Range(ilk, son - ilk + 1)
                    .Where(s => sezonlar[s].Any())
                    .Select(s => (s, sezonlar[s].Where(f => f.Numara == numara).ToList())));

                // Listenin sezonları: ilk 10 dönemin en eskisinin başından son biten sezona
                var ilk10 = donemler.OrderByDescending(d => d.Son).ThenByDescending(d => d.Ilk).Take(ListeBoyu).ToList();
                int pencere = ilk10.Count > 0 ? ilk10.Min(d => d.Ilk) : ilk;
                var pencereSezonlari = Enumerable.Range(pencere, son - pencere + 1).ToList();

                string? red = null;
                var eksik = pencereSezonlari.Where(s => !sezonlar[s].Any()).ToList();
                if (eksik.Count > 0)
                    red = "forma verisi eksik sezonlar: " + string.Join(", ", eksik.Select(Top10SezonMetinleri.Sezon));

                // Şüpheli: numaranın boş kaldığı ya da el değiştirdiği sezonlarda 5+ maçı olup kadroda numarası görünmeyenler
                var supheli = new List<string>();
                foreach (var s in pencereSezonlari.Where(s => sezonlar[s].Any() && BosYaDaElDegisti(sezonlar, s, numara, ilk)))
                {
                    var numarali = sezonlar[s].Where(f => f.OyuncuId != null).Select(f => f.OyuncuId!).ToHashSet();
                    foreach (var m in maclar[(kulup, s)].Where(m => !numarali.Contains(m.OyuncuId))
                                 .OrderByDescending(m => m.Mac).ThenBy(m => m.OyuncuId, StringComparer.Ordinal))
                    {
                        var isim = veri.Oyuncular.TryGetValue(m.OyuncuId, out var o) ? o.Isim : m.OyuncuId;
                        supheli.Add($"{isim}, {Top10SezonMetinleri.Sezon(s)}");
                    }
                }
                string? adayNedeni = null;
                if (supheli.Count > 0)
                {
                    adayNedeni = $"{Top10FormaMetinleri.SupheliNedeni}: " +
                                 string.Join("; ", supheli.Take(Top10FormaMetinleri.SupheliYazilan)) +
                                 (supheli.Count > Top10FormaMetinleri.SupheliYazilan
                                     ? $" (+{supheli.Count - Top10FormaMetinleri.SupheliYazilan} daha)" : "");
                }

                var kayitlar = donemler.Select(d => Yap(veri, d, Top10FormaMetinleri.Donem(d.Ilk, d.Son))).ToList();
                yield return ListeAdayi.Yaz(Sablon, kulup, Metinler.Yaz($"{bulunma} {numara} numarayı giyen son 10 oyuncu",
                        "top10.title.club_shirt_number", ("club", Top10SezonMetinleri.Kulup(kulup)), ("number", $"{numara}")),
                    Top10Notlari.Alt(Top10FormaMetinleri.SezonKadrolari, $"{Top10SezonMetinleri.Sezon(pencere)}–{Top10SezonMetinleri.Sezon(son)}",
                        Top10FormaMetinleri.DonemAltBasligi),
                    kayitlar, KaynakVeri, redNedeni: red, adayNedeni: adayNedeni);
            }
        }

        // Kadrosu çekilmiş s sezonunda numara boş mu, ya da giyenler numaranın giyildiği bir önceki sezondakilerden farklı mı
        private static bool BosYaDaElDegisti(ILookup<int, Top10SoruSecici.FormaSatiri> sezonlar, int s, int numara, int ilk)
        {
            HashSet<string> Giyenler(int sezon) =>
                sezonlar[sezon].Where(f => f.Numara == numara).Select(OyuncuAnahtari).ToHashSet();
            var bu = Giyenler(s);
            if (bu.Count == 0) return true;
            for (int o = s - 1; o >= ilk; o--)
            {
                var onceki = Giyenler(o);
                if (onceki.Count > 0) return !onceki.SetEquals(bu);
            }
            return true;
        }

        // Sezonlar eskiden yeniye, her sezonun numarayı giyenleriyle (kadrosu çekilmiş sezonlar; boşsa atlanır). Art arda
        // sezonlarda aynı oyuncu tek dönemdir; araya başka oyuncu girerse yeni dönem başlar.
        private static List<Donem> Donemler(IEnumerable<(int Sezon, List<Top10SoruSecici.FormaSatiri> Giyenler)> sezonlar)
        {
            var donemler = new List<Donem>();
            foreach (var (sezon, giyenler) in sezonlar)
            {
                if (giyenler.Count == 0) continue;  // numara boş: sezon atlanır, dönem bölünmez
                var onceki = donemler.Count > 0 ? donemler[^1].Anahtar : null;
                // Sezon ortası değişimde önceki sezonun sahibi önce (dönemi uzar), sonra diğerleri
                var sirali = giyenler.GroupBy(OyuncuAnahtari).Select(g => g.First())
                    .OrderBy(f => OyuncuAnahtari(f) == onceki ? 0 : 1)
                    .ThenBy(f => OyuncuAnahtari(f), StringComparer.Ordinal);
                foreach (var f in sirali)
                {
                    var anahtar = OyuncuAnahtari(f);
                    if (donemler.Count > 0 && donemler[^1].Anahtar == anahtar)
                        donemler[^1] = donemler[^1] with { Son = sezon };
                    else
                        donemler.Add(new Donem(anahtar, f.OyuncuId, f.Isim, sezon, sezon));
                }
            }
            return donemler;
        }

        private IEnumerable<ListeAdayi> MilliTakimlar(Top10SoruSecici.Veri veri, int numara)
        {
            var takimSatirlari = veri.FormaNumaralari!
                .Where(f => f.MilliTakim != null && f.Numara == numara)
                .ToLookup(f => f.MilliTakim!);

            foreach (var uyruk in Top10FormaMetinleri.MilliTakimlar)
            {
                var satirlar = takimSatirlari[uyruk].ToList();
                // Satır bir oyuncu: numarayı giydiği ilk ve son turnuva yılı
                var oyuncular = satirlar.GroupBy(OyuncuAnahtari)
                    .Select(g => new Donem(g.Key, g.First().OyuncuId, g.First().Isim, g.Min(f => f.Sezon), g.Max(f => f.Sezon)))
                    .ToList();
                if (oyuncular.Count < ListeBoyu) continue;  // 10 farklı oyuncu yok: liste üretilmez

                var ilk10 = oyuncular.OrderByDescending(d => d.Son).ThenByDescending(d => d.Ilk).Take(ListeBoyu).ToList();
                int pencere = ilk10.Min(d => d.Ilk);
                int son = ilk10.Max(d => d.Son);
                var ad = Top10FormaMetinleri.UlkeAdi[uyruk];
                var turnuvalar = Top10FormaMetinleri.GuneyAmerika.Contains(uyruk) ? Top10FormaMetinleri.DunyaKupasiVeCopa : Top10FormaMetinleri.DunyaKupasiVeEuro;
                var kayitlar = oyuncular.Select(d => Yap(veri, d, Top10FormaMetinleri.TurnuvaYillari(d.Ilk, d.Son))).ToList();
                yield return ListeAdayi.Yaz(Sablon, uyruk,
                    Metinler.Yaz($"{Top10KaynakMetinleri.MilliTakim(ad)}'nda {numara} numarayı giyen son 10 farklı oyuncu",
                        "top10.title.national_team_shirt_number", ("country", Metinler.Ulke(uyruk)), ("number", $"{numara}")),
                    Top10Notlari.Alt(turnuvalar, $"{pencere}–{son}"), kayitlar, KaynakWikipedia);
            }
        }
    }
}
