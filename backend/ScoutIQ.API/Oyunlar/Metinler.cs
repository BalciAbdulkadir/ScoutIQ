using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;

namespace ScoutIQ.API.Oyunlar
{
    // Uygulamanın kendi dilinde yazdığı metin: cümle değil, dil dosyasındaki anahtar ve değerleri (İngilizce dil desteği).
    // Anahtarlar ve metinleri mobile/lib/dil/tr.dart ve en.dart'tadır; metni mobile/lib/dil/sunucu_metni.dart kurar.
    // Biçimler (jsonb):
    //   {"anahtar": "top10.title.club_record_signings", "degerler": {"club": ...}}  anahtar, değerleri yine bu biçimlerde
    //   {"anahtar": "club.141", "isim": "Galatasaray"}  uygulamada anahtar yoksa isim yazılır (kulüp adları çevrilmez)
    //   {"tarih": "2016-05-27"} gün, {"tarih": "2026-12"} ay (uygulama seçili dilde yazar)
    //   {"aralik": [a, b]}       iki değerin arası ("a – b")
    //   düz metin ya da sayı     olduğu gibi ("2018/19"); sayı seçili dilin ayraçlarıyla yazılır (77.4 -> "77,4")
    // Yıl, sezon ve forma numarası düz metin verilir: sayı verilirse binlik ayracı girer.
    public sealed class Metin : Dictionary<string, object?>
    {
    }

    // Bir metnin iki hâli. Geçiş dönemi: Türkçesi eski uygulama sürümleri için yazılır, yeni sürüm Anahtarli'yı okur.
    // En düşük sürüm yükseltilince Türkçe alanlar kaldırılacak.
    public sealed record Yazi(string Turkce, object Anahtarli)
    {
        // İki dilde aynı yazılan parça ("2000/01–2025/26")
        public static implicit operator Yazi(string duz) => new(duz, duz);
    }

    public static class Metinler
    {
        public const string Ayrac = " · ";

        public static Metin Anahtar(string anahtar, params (string Ad, object Deger)[] degerler)
        {
            var metin = new Metin { ["anahtar"] = anahtar };
            if (degerler.Length > 0) metin["degerler"] = degerler.ToDictionary(d => d.Ad, d => (object?)d.Deger);
            return metin;
        }

        public static Yazi Yaz(string turkce, string anahtar, params (string Ad, object Deger)[] degerler) =>
            new(turkce, Anahtar(anahtar, degerler));

        // " · " ile birleşen parçalar (alt başlık, satır ipucu)
        public static string Turkce(IEnumerable<Yazi> parcalar) => string.Join(Ayrac, parcalar.Select(p => p.Turkce));
        public static List<object> Anahtarli(IEnumerable<Yazi> parcalar) => parcalar.Select(p => p.Anahtarli).ToList();

        // ---------------- Veri adları ----------------

        // Kulüp: adı çevrilmez; Türkçeleştirilmiş iki ad (27 Bayern Münih, 244 Marsilya) uygulamanın dil dosyasındadır
        public static Metin Kulup(string tmId, string isim) => new() { ["anahtar"] = $"club.{tmId}", ["isim"] = isim };

        public static Metin Lig(string kod) => Anahtar($"league.{kod.ToLowerInvariant()}");

        public static Metin Kupa(string kod, string isim) =>
            new() { ["anahtar"] = $"cup.{kod.ToLowerInvariant()}", ["isim"] = isim };

        // Ülke, Transfermarkt'taki İngilizce adıyla (milli takım ya da uyruk). Kodu bilinmeyen ülkede isim yazılır.
        public static Metin Ulke(string tmAdi)
        {
            var kod = Logolar.UlkeAnahtari(tmAdi);
            return kod == null ? new Metin { ["isim"] = tmAdi } : Anahtar($"country.{kod}");
        }

        // "Brezilyalı" / "Brazilian"
        public static Metin Uyruklu(string tmAdi) =>
            Anahtar($"nationality.{Logolar.UlkeAnahtari(tmAdi) ?? throw new ArgumentException($"Ülke kodu yok: {tmAdi}")}");

        // basari_kategorileri anahtarı -> dil anahtarı; bilinmeyen başarıda (tabloya eklenmiş yeni satır) isim yazılır
        private static readonly IReadOnlyDictionary<string, string> Basarilar = new Dictionary<string, string>
        {
            ["sampiyonlar_ligi"] = "champions_league", ["avrupa_ligi"] = "europa_league", ["dunya_kupasi"] = "world_cup",
            ["avrupa_sampiyonasi"] = "european_championship", ["copa_america"] = "copa_america", ["ballon_dor"] = "ballon_dor",
            ["super_lig_sampiyonu"] = "super_lig", ["premier_lig_sampiyonu"] = "premier_league", ["la_liga_sampiyonu"] = "la_liga",
            ["serie_a_sampiyonu"] = "serie_a", ["bundesliga_sampiyonu"] = "bundesliga", ["ligue_1_sampiyonu"] = "ligue_1",
        };

        public static Metin Basari(string anahtar, string isim) =>
            Basarilar.TryGetValue(anahtar, out var a) ? Anahtar($"achievement.{a}") : new Metin { ["isim"] = isim };

        // ulke_kitalari.kita (Türkçe, veritabanındaki anahtar) -> dil anahtarı
        private static readonly IReadOnlyDictionary<string, string> Kitalar = new Dictionary<string, string>
        {
            ["Afrika"] = "africa", ["Güney Amerika"] = "south_america", ["Kuzey ve Orta Amerika"] = "north_central_america",
            ["Asya ve Okyanusya"] = "asia_oceania",
        };

        public static Metin Kita(string kita) =>
            Kitalar.TryGetValue(kita, out var k) ? Anahtar($"continent.{k}") : new Metin { ["isim"] = kita };

        // ---------------- Biçimler ----------------

        public static Metin Gun(DateTime tarih) => new() { ["tarih"] = tarih.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture) };
        public static Metin Ay(DateTime tarih) => new() { ["tarih"] = tarih.ToString("yyyy-MM", CultureInfo.InvariantCulture) };
        public static Metin Aralik(object bas, object bit) => new() { ["aralik"] = new List<object> { bas, bit } };

        public static Yazi Gol(int n) => Yaz($"{n} gol", "top10.value.goals", ("count", n));
        public static Yazi Asist(int n) => Yaz($"{n} asist", "top10.value.assists", ("count", n));
        public static Yazi Mac(int n) => Yaz($"{n} maç", "top10.value.appearances", ("count", n));

        // Ödül puanı, kesirli olabilir; binlik ayracı yazılmaz ("1055 puan")
        public static Yazi Puan(string puan) => Yaz($"{puan} puan", "top10.value.points", ("points", puan));

        public static Yazi Yuzde(decimal yuzde) =>
            Yaz($"%{yuzde.ToString("0.##", Tr)}", "format.percent", ("value", Sayi(yuzde, 2)));

        // 222000000 -> "222 M€" / "€222M"; 7500000 -> "7,5 M€" / "€7.5M"
        public static Yazi Milyon(long euro)
        {
            var milyon = euro / 1_000_000m;
            return Yaz(Top10SoruSecici.Milyon(euro), "format.million_euro", ("amount", Sayi(milyon, milyon >= 1 ? 1 : 2)));
        }

        private static readonly CultureInfo Tr = CultureInfo.GetCultureInfo("tr-TR");

        // Tam sayı tam sayı olarak yazılır (jsonb'de 222 ile 222.0 farklı görünmesin)
        private static object Sayi(decimal sayi, int basamak)
        {
            var yuvarlak = Math.Round(sayi, basamak, MidpointRounding.AwayFromZero);
            return yuvarlak == Math.Truncate(yuvarlak) ? (long)yuvarlak : (double)yuvarlak;
        }

        // ---------------- Karşılaştırma ----------------

        // Bankadaki metinlerin özeti: anahtar ya da değer değiştiyse satır yeniden yazılır. jsonb alanların sırasını
        // değiştirdiği için alanlar adına göre sıralanır; veritabanından okunan değerler JsonElement olarak gelir.
        public static string Ozet(params object?[] metinler)
        {
            var sb = new StringBuilder();
            foreach (var m in metinler)
            {
                Yazdir(JsonSerializer.SerializeToElement(m), sb);
                sb.Append('\n');
            }
            return Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(sb.ToString())))[..32].ToLowerInvariant();
        }

        private static void Yazdir(JsonElement e, StringBuilder sb)
        {
            switch (e.ValueKind)
            {
                case JsonValueKind.Object:
                    sb.Append('{');
                    foreach (var alan in e.EnumerateObject().OrderBy(a => a.Name, StringComparer.Ordinal))
                    {
                        sb.Append(alan.Name).Append(':');
                        Yazdir(alan.Value, sb);
                        sb.Append(',');
                    }
                    sb.Append('}');
                    break;
                case JsonValueKind.Array:
                    sb.Append('[');
                    foreach (var oge in e.EnumerateArray())
                    {
                        Yazdir(oge, sb);
                        sb.Append(',');
                    }
                    sb.Append(']');
                    break;
                case JsonValueKind.Number:
                    sb.Append(e.GetDecimal().ToString("0.####", CultureInfo.InvariantCulture));
                    break;
                case JsonValueKind.String:
                    sb.Append('"').Append(e.GetString()).Append('"');
                    break;
                default:
                    sb.Append(e.ValueKind);
                    break;
            }
        }
    }

    // Top 10 alt başlıklarının sabit cümleleri ve dil anahtarları. Cümleler şablonların kendi sınıflarındadır; yeni bir
    // sabit cümle buraya da eklenir (listede olmayan cümle üretimi durdurur, testler yakalar).
    public static class Top10Notlari
    {
        private static readonly IReadOnlyDictionary<string, string> Anahtarlar = new Dictionary<string, string>
        {
            [Top10Banka.EskiTarihliUstte] = "tie_older_transfer",
            [Top10Banka.AzMactaUstte] = "tie_fewer_games_scored",
            [Top10Banka.AzMacaCikanUstte] = "tie_fewer_appearances",
            [Top10Banka.CokDakikaUstte] = "tie_more_minutes",
            [Top10Banka.GencUstte] = "tie_younger",
            [Top10SezonMetinleri.SezondaEsitlik] = "season_tie_fewer_games",
            [Top10SezonMetinleri.SadeceLig] = "league_only",
            [Top10SezonMetinleri.ButunKulvarlar] = "all_competitions",
            [Top10SezonMetinleri.GrupVeSonrasi] = "group_stage_onwards",
            [Top10KaynakMetinleri.ElemeHaric] = "no_qualifiers",
            [Top10KaynakMetinleri.ButunResmiMaclar] = "all_official_matches",
            [Top10KaynakMetinleri.SadeceSuperLig] = "super_lig_only",
            [Top10KaynakMetinleri.GeciciHocaHaric] = "no_caretakers",
            [Top10KaynakMetinleri.HocaDonemleri] = "manager_spells",
            [Top10FormaMetinleri.DonemAltBasligi] = "player_spells",
            [Top10FormaMetinleri.SezonKadrolari] = "season_squads",
            [Top10FormaMetinleri.DunyaKupasiVeEuro] = "squads_wc_euro",
            [Top10FormaMetinleri.DunyaKupasiVeCopa] = "squads_wc_copa",
            [HocaDonemiUretici.AltBaslikOnEki] = "paid_transfers_in",
            [DegerUretici.PiyasaDegeri] = "market_value",
            [Top10SezonMetinleri.IkinciLigNotu["TR2"]] = "second_division_tr2",
            [Top10SezonMetinleri.IkinciLigNotu["GB2"]] = "second_division_gb2",
            [Top10SezonMetinleri.IkinciLigNotu["ES2"]] = "second_division_es2",
            [Top10SezonMetinleri.IkinciLigNotu["IT2"]] = "second_division_it2",
            [Top10SezonMetinleri.IkinciLigNotu["L2"]] = "second_division_l2",
            [Top10SezonMetinleri.IkinciLigNotu["FR2"]] = "second_division_fr2",
        };

        public static Yazi Not(string cumle) => new(cumle, Metinler.Anahtar($"top10.note.{Anahtarlar[cumle]}"));

        // Alt başlık: sabit cümleler ve iki dilde aynı yazılan parçalar ("2000/01–2025/26")
        public static IReadOnlyList<Yazi> Alt(params string[] parcalar) =>
            parcalar.Select(p => Anahtarlar.ContainsKey(p) ? Not(p) : Duz(p)).ToList();

        private static Yazi Duz(string parca) => char.IsDigit(parca[0]) ? parca
            : throw new ArgumentException($"Dil anahtarı olmayan Top 10 alt başlığı: {parca}");
    }
}
