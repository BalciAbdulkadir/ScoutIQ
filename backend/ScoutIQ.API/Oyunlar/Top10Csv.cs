using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;
using static ScoutIQ.API.Oyunlar.Top10Banka;

namespace ScoutIQ.API.Oyunlar
{
    // Top 10 bankasının CSV dosyaları: --top10-banka-rapor'un top10_adaylar.csv'si, --top10-onay ve --top10-elle.
    // Ayraç ';', UTF-8 BOM'lu (Excel'de Türkçe karakterler bozulmasın). Okurken başlık satırında ';' yoksa ',' denenir
    // (Excel'in İngilizce ayarı).
    public static class Top10Csv
    {
        public const char Ayrac = ';';

        public static readonly UTF8Encoding BomluUtf8 = new(encoderShouldEmitUTF8Identifier: true);

        // ---------------- Genel CSV ----------------

        public static string Alan(string? deger)
        {
            deger ??= "";
            return deger.IndexOfAny(new[] { Ayrac, '"', '\n', '\r' }) >= 0 ? $"\"{deger.Replace("\"", "\"\"")}\"" : deger;
        }

        public static string Satir(IEnumerable<string?> alanlar) => string.Join(Ayrac, alanlar.Select(Alan));

        // Tırnaklı alanlar (içinde ayraç, tırnak ya da satır sonu olabilir) desteklenir. Boş satırlar atlanır.
        public static List<List<string>> Oku(string metin)
        {
            if (metin.Length > 0 && metin[0] == '﻿') metin = metin[1..];
            int ilkSatirSonu = metin.IndexOf('\n');
            var ilkSatir = ilkSatirSonu < 0 ? metin : metin[..ilkSatirSonu];
            char ayrac = ilkSatir.Contains(Ayrac) ? Ayrac : ',';

            var satirlar = new List<List<string>>();
            var satir = new List<string>();
            var alan = new StringBuilder();
            bool tirnakta = false;
            for (int i = 0; i < metin.Length; i++)
            {
                char c = metin[i];
                if (tirnakta)
                {
                    if (c == '"' && i + 1 < metin.Length && metin[i + 1] == '"') { alan.Append('"'); i++; }
                    else if (c == '"') tirnakta = false;
                    else alan.Append(c);
                }
                else if (c == '"') tirnakta = true;
                else if (c == ayrac) { satir.Add(alan.ToString()); alan.Clear(); }
                else if (c == '\r') { }
                else if (c == '\n')
                {
                    satir.Add(alan.ToString()); alan.Clear();
                    if (satir.Any(a => a.Length > 0)) satirlar.Add(satir);
                    satir = new List<string>();
                }
                else alan.Append(c);
            }
            satir.Add(alan.ToString());
            if (satir.Any(a => a.Length > 0)) satirlar.Add(satir);
            return satirlar;
        }

        // Başlık satırına göre sözlüklere çevirir (sütun adları küçük harfe)
        public static List<Dictionary<string, string>> Kayitlar(string metin)
        {
            var satirlar = Oku(metin);
            if (satirlar.Count == 0) return new List<Dictionary<string, string>>();
            var basliklar = satirlar[0].Select(b => b.Trim().ToLowerInvariant()).ToList();
            return satirlar.Skip(1).Select(s => basliklar
                    .Select((b, i) => (b, Deger: i < s.Count ? s[i].Trim() : ""))
                    .GroupBy(x => x.b).ToDictionary(g => g.Key, g => g.First().Deger))
                .ToList();
        }

        // ---------------- Rapor ve onay ----------------

        public static readonly string[] RaporBasliklari =
            { "kimlik", "sablon", "baslik", "alt_baslik", "satirlar", "unlu_sayisi", "kolaylik", "karar" };

        public record RaporSatiri(string Kimlik, string Sablon, string Baslik, string? AltBaslik, List<Satir> Satirlar,
            int? UnluSayisi, double? Kolaylik);

        // 10 satır tek hücrede, alt alta: "1. Isim (değer)"
        public static string RaporYaz(IEnumerable<RaporSatiri> satirlar)
        {
            var sb = new StringBuilder();
            sb.Append(Satir(RaporBasliklari)).Append("\r\n");
            foreach (var r in satirlar)
            {
                var liste = string.Join("\n", r.Satirlar.Select(s =>
                    $"{s.Sira}. {s.Isim}" + (string.IsNullOrEmpty(s.Deger) ? "" : $" ({s.Deger})")));
                sb.Append(Satir(new[]
                {
                    r.Kimlik, r.Sablon, r.Baslik, r.AltBaslik, liste, r.UnluSayisi?.ToString(CultureInfo.InvariantCulture),
                    r.Kolaylik?.ToString("0", CultureInfo.InvariantCulture), ""
                })).Append("\r\n");
            }
            return sb.ToString();
        }

        // karar sütunu 'onay' ya da 'red' olan satırlar (büyük/küçük harf ve baştaki/sondaki boşluk önemsiz).
        // Boş karar atlanır; tanınmayan karar hatalara yazılır.
        public static (Dictionary<string, string> Kararlar, List<string> Hatalar) OnayOku(string metin)
        {
            var kararlar = new Dictionary<string, string>();
            var hatalar = new List<string>();
            var kayitlar = Kayitlar(metin);
            if (kayitlar.Count > 0 && (!kayitlar[0].ContainsKey("kimlik") || !kayitlar[0].ContainsKey("karar")))
            {
                hatalar.Add("Dosyada 'kimlik' ve 'karar' sütunları yok (--top10-banka-rapor'un CSV'si mi?).");
                return (kararlar, hatalar);
            }
            for (int i = 0; i < kayitlar.Count; i++)
            {
                var k = kayitlar[i];
                var karar = k["karar"].ToLowerInvariant();
                if (karar.Length == 0) continue;
                var durum = karar switch { "onay" => Onayli, "red" => Red, _ => null };
                if (durum == null) { hatalar.Add($"{i + 2}. satır: karar '{k["karar"]}' tanınmadı (onay ya da red)."); continue; }
                if (!Guid.TryParse(k["kimlik"], out _)) { hatalar.Add($"{i + 2}. satır: kimlik '{k["kimlik"]}' geçersiz."); continue; }
                kararlar[k["kimlik"]] = durum;
            }
            return (kararlar, hatalar);
        }

        // ---------------- Elle listeler (--top10-elle, katalog §6) ----------------

        public static readonly string[] ElleBasliklari =
            { "baslik", "alt_baslik", "liste_turu", "cevap_tipi", "sira", "cevap", "transfermarkt_id", "deger", "satir_ipucu", "kaynak_url" };

        public record ElleOyuncu(string Id, string Isim, string? Uyruk, string? TransfermarktId);

        // Liste: eşleşmeler tamamsa bankaya yazılacak aday, değilse null. Hatalar: listenin tutmayan satırları.
        public record ElleSonuc(string Baslik, ListeAdayi? Liste, List<string> Hatalar);

        // 048'deki isim_sadelestir ile aynı mantık: aksanlar atılır, küçük harf, harf ve rakam dışı her şey silinir.
        // "N'Golo Kanté" -> "ngolokante", "Hakan Çalhanoğlu" -> "hakancalhanoglu"
        public static string IsimSadelestir(string? isim)
        {
            if (string.IsNullOrEmpty(isim)) return "";
            var sb = new StringBuilder();
            foreach (var c in isim.Normalize(NormalizationForm.FormD))
            {
                if (CharUnicodeInfo.GetUnicodeCategory(c) == UnicodeCategory.NonSpacingMark) continue;
                var kucuk = c switch
                {
                    'ı' or 'I' or 'İ' => "i", 'ø' or 'Ø' => "o", 'ß' => "ss", 'đ' or 'Đ' => "d", 'ł' or 'Ł' => "l",
                    'æ' or 'Æ' => "ae", 'œ' or 'Œ' => "oe", 'þ' or 'Þ' => "th",
                    _ => char.ToLowerInvariant(c).ToString(),
                };
                foreach (var h in kucuk)
                    if (h is >= 'a' and <= 'z' or >= '0' and <= '9') sb.Append(h);
            }
            return sb.ToString();
        }

        // CSV'deki listeleri (aynı başlıklı satırlar bir liste) oyuncularla eşleştirir. Cevap önce transfermarkt_id ile,
        // yoksa sadeleştirilmiş isimle eşleşir; aynı isimde birden fazla oyuncu varsa ve TM kimliği yoksa satır hatalıdır.
        // Tek satır bile tutmazsa liste eklenmez. Şimdilik sadece oyuncu cevaplı listeler (hoca ve kulüp Adım 6'da).
        public static List<ElleSonuc> ElleOku(string metin, IEnumerable<ElleOyuncu> oyuncular)
        {
            var tumu = oyuncular.ToList();
            var tmIle = tumu.Where(o => !string.IsNullOrEmpty(o.TransfermarktId))
                .GroupBy(o => o.TransfermarktId!).ToDictionary(g => g.Key, g => g.First());
            var isimle = tumu.GroupBy(o => IsimSadelestir(o.Isim)).ToDictionary(g => g.Key, g => g.ToList());

            var sonuclar = new List<ElleSonuc>();
            var kayitlar = Kayitlar(metin);
            if (kayitlar.Count > 0)
            {
                var eksik = ElleBasliklari.Where(b => !kayitlar[0].ContainsKey(b)).ToList();
                if (eksik.Count > 0)
                    return new List<ElleSonuc> { new("(dosya)", null, new List<string> { $"Eksik sütunlar: {string.Join(", ", eksik)}" }) };
            }

            // Sıra korunarak başlığa göre gruplanır; satır numarası (başlık satırı 1) hata mesajları için
            var gruplar = kayitlar.Select((k, i) => (Kayit: k, No: i + 2))
                .GroupBy(x => x.Kayit["baslik"]).ToList();
            foreach (var grup in gruplar)
            {
                var hatalar = new List<string>();
                var ilk = grup.First().Kayit;
                var baslik = grup.Key;
                if (baslik.Length == 0) hatalar.Add($"{grup.First().No}. satır: başlık boş.");
                var listeTuru = ilk["liste_turu"].Length == 0 ? Sirala : ilk["liste_turu"].ToLowerInvariant();
                var cevapTipi = ilk["cevap_tipi"].Length == 0 ? CevapOyuncu : ilk["cevap_tipi"].ToLowerInvariant();
                if (listeTuru is not (Sirala or Son10)) hatalar.Add($"liste_turu '{listeTuru}' tanınmadı (sirala ya da son10).");
                if (cevapTipi != CevapOyuncu) hatalar.Add($"cevap_tipi '{cevapTipi}': şimdilik sadece oyuncu cevaplı listeler eklenebilir (hoca ve kulüp Adım 6'da).");

                var kayitListesi = new List<Kayit>();
                var siralar = new HashSet<int>();
                foreach (var (k, no) in grup)
                {
                    if (!int.TryParse(k["sira"], out var sira) || sira < 1 || sira > ListeBoyu)
                    {
                        hatalar.Add($"{no}. satır: sıra '{k["sira"]}' 1-{ListeBoyu} arasında değil.");
                        continue;
                    }
                    if (!siralar.Add(sira) && listeTuru == Sirala) hatalar.Add($"{no}. satır: {sira}. sıra iki kez var.");

                    ElleOyuncu? oyuncu = null;
                    var tm = k["transfermarkt_id"];
                    if (tm.Length > 0)
                    {
                        if (!tmIle.TryGetValue(tm, out oyuncu))
                            hatalar.Add($"{no}. satır: '{k["cevap"]}' transfermarkt_id {tm} ile bulunamadı.");
                    }
                    else if (!isimle.TryGetValue(IsimSadelestir(k["cevap"]), out var adaylar) || adaylar.Count == 0)
                        hatalar.Add($"{no}. satır: '{k["cevap"]}' isimle bulunamadı (transfermarkt_id ver).");
                    else if (adaylar.Count > 1)
                        hatalar.Add($"{no}. satır: '{k["cevap"]}' isminde {adaylar.Count} oyuncu var, transfermarkt_id ver.");
                    else
                        oyuncu = adaylar[0];

                    if (oyuncu != null)
                        kayitListesi.Add(new Kayit(oyuncu.Id, oyuncu.Isim, oyuncu.Uyruk, ListeBoyu + 1 - sira, null,
                            k["deger"].Length == 0 ? null : k["deger"], k["satir_ipucu"].Length == 0 ? null : k["satir_ipucu"]));
                }
                if (grup.Count() != ListeBoyu) hatalar.Add($"{grup.Count()} satır var, {ListeBoyu} gerekir.");

                if (hatalar.Count > 0)
                {
                    sonuclar.Add(new ElleSonuc(baslik, null, hatalar));
                    continue;
                }
                var altBaslik = ilk["alt_baslik"].Length == 0 ? null : ilk["alt_baslik"];
                var url = grup.Select(x => x.Kayit["kaynak_url"]).FirstOrDefault(u => u.Length > 0);
                sonuclar.Add(new ElleSonuc(baslik, new ListeAdayi(ElleSablon, IsimSadelestir(baslik), baslik, altBaslik,
                    kayitListesi, KaynakElle, url, ListeTuru: listeTuru, CevapTipi: cevapTipi), hatalar));
            }
            return sonuclar;
        }
    }
}
