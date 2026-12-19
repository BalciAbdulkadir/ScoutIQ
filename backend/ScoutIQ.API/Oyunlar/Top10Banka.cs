using System;
using System.Collections.Generic;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json.Serialization;

namespace ScoutIQ.API.Oyunlar
{
    // Top 10 soru bankası (Top 10 soru havuzu, Adım 1; 053_top10_bankasi.sql). Listeler önceden üretilir
    // (Top10Ureticiler), bu sınıftaki ortak kontrolden geçer ve bankaya yazılır. Güçlü listeler kendiliğinden onaylanır,
    // sınırdakiler elle onaylanır; gece işi sadece onaylı listelerden seçer (Top10BankaSecici).
    // Veritabanına dokunmaz: kurallar gerçek veri olmadan test edilir.
    //
    // Ortak kontrol (katalog §3):
    //   1. Tam 10 satır.
    //   2. Eşitlik: 10. ile 11. eşitse şablonun ikincil ölçütüne bakılır (transferde eski tarihli üstte); kullanılan ölçüt
    //      alt başlığa yazılır. O da eşitse liste reddedilir. İlk 10 içindeki eşitlik sorun değildir.
    //   3. Tanınırlık (oyuncu cevaplı sıralama listeleri): Top10Taninirlik ile aynı kontrol. Geçmeyen liste red;
    //      OnayliUnlu (8) ve üstü ünlü onayli, altı aday. Şablon ayarı sınırı değiştirebilir (K4-K6, K11, B2, B3: 5 ünlü,
    //      hep aday). İlk 10'da cevabı veritabanıyla eşleşmemiş (CevapId boş) satır varsa liste red.
    //   4. Son 10 türü: en az 6 farklı cevap (kulüp cevabında 5).
    //   Yasaklı içerik (058, YasakliIcerik) her şeyden önce bakılır: ilk 10'da yasaklı oyuncu (cevabı eşleşmemiş satırda
    //   isimle) ya da konusu yasaklı ülke olan liste red, nedeni YasakliIcerik.Neden. Elle onay bunu ezmez
    //   (Top10BankaYazim.Yazilacaklar, DailyQuestionJob.Top10Onay).
    //   4. Son 10 türü: en az 6 farklı cevap (kulüp cevabında 5). Şablon ayarında Son10Taninirlik açıksa (F1-F4) ayrıca
    //      tanınırlık standart kural (10 satır üzerinden sayılır): geçmeyen liste red, OnayliUnlu ve üstü ünlü onayli,
    //      altı aday. Açık değilse son 10 listesi hep aday.
    public static class Top10Banka
    {
        public const int ListeBoyu = Top10SoruSecici.ListeBoyu;
        public const int OnayliUnlu = 8;
        public const int Son10EnAzFarkliCevap = 6;
        public const int Son10EnAzFarkliKulup = 5;

        // Aynı liste bu kadar gün yayınlanmaz; yayınlanmış listenin içeriği de bu süre boyunca değiştirilmez
        public const int TekrarGunu = 365;

        public const string Aday = "aday";
        public const string Onayli = "onayli";
        public const string Red = "red";

        public const string Sirala = "sirala";
        public const string Son10 = "son10";

        public const string CevapOyuncu = "oyuncu";
        public const string CevapHoca = "teknik_direktor";
        public const string CevapKulup = "kulup";

        public const string KaynakVeri = "veri";
        public const string KaynakWikipedia = "wikipedia";
        public const string KaynakElle = "elle";

        public const string ElleSablon = "ELLE";

        // Eksenler (katalog §5)
        public const string EksenTransfer = "transfer";
        public const string EksenOdul = "odul";
        public const string EksenSezon = "sezon";
        public const string EksenKaynak = "kaynak";
        public const string EksenDeger = "deger";

        // Geçmiş kayıtlardaki eski eksen adları
        public static string Eksen(string eksen) => eksen == Top10SoruSecici.EskiBallonDorEkseni ? EksenOdul : eksen;

        // Şablonun ayarı. MinUnlu, IlkBinSarti: Top10Taninirlik.Ayar. HepAday: kontrolden geçse de onayı elle verilir.
        // DegerGorunur: satırın değeri uygulamada ipucu olarak görünür. IkincilOlcut: 10. ile 11. eşitse alt başlığa
        // yazılan kural; null ise ikincil ölçüt yoktur, eşitlikte liste reddedilir. Son10Taninirlik: son 10 listesine de
        // tanınırlık kontrolü uygulanır ve güçlü liste kendiliğinden onaylanabilir (F1-F4); kapalıysa son 10 hep aday.
        public record SablonAyari(string Kod, string Eksen, string ListeTuru, string CevapTipi, int MinUnlu,
            bool IlkBinSarti, bool HepAday, bool DegerGorunur, string? IkincilOlcut, bool Son10Taninirlik = false);

        public const string EskiTarihliUstte = "Eşitlikte eski tarihli transfer üstte";
        public const string AzMactaUstte = "Eşitlikte daha az maçta atan üstte";
        public const string CokDakikaUstte = "Eşitlikte daha çok dakika oynayan üstte";
        public const string GencUstte = "Eşitlikte genç olan üstte";
        public const string AzMacaCikanUstte = "Eşitlikte daha az maça çıkan üstte";

        // Bütün şablonların ayarları. Üreticisi henüz olmayan şablonların ayarı da burada durur (Adım 4-5).
        public static readonly IReadOnlyDictionary<string, SablonAyari> Sablonlar = new[]
        {
            new SablonAyari("T1", EksenTransfer, Sirala, CevapOyuncu, 6, true, false, true, EskiTarihliUstte),
            new SablonAyari("T2", EksenTransfer, Sirala, CevapOyuncu, 6, true, false, true, EskiTarihliUstte),
            new SablonAyari("T3", EksenTransfer, Sirala, CevapOyuncu, 6, true, false, true, EskiTarihliUstte),
            new SablonAyari("T4", EksenTransfer, Sirala, CevapOyuncu, 6, true, false, true, EskiTarihliUstte),
            new SablonAyari("T5", EksenTransfer, Sirala, CevapOyuncu, 6, true, false, true, EskiTarihliUstte),
            new SablonAyari("T8", EksenTransfer, Sirala, CevapOyuncu, 6, true, false, true, EskiTarihliUstte),
            new SablonAyari("B1", EksenOdul, Sirala, CevapOyuncu, 6, true, false, false, null),
            new SablonAyari("B2", EksenOdul, Sirala, CevapOyuncu, 5, true, true, false, null),
            new SablonAyari("B3", EksenOdul, Sirala, CevapOyuncu, 5, true, true, false, null),
            // Sezon ekseni (Adım 3, Top10SezonUreticileri). S4 son 10 türüdür, Adım 6'ya kadar yayınlanmaz.
            new SablonAyari("S1", EksenSezon, Sirala, CevapOyuncu, 6, true, false, true, AzMactaUstte),
            new SablonAyari("S2", EksenSezon, Sirala, CevapOyuncu, 6, true, false, true, AzMactaUstte),
            new SablonAyari("S3", EksenSezon, Sirala, CevapOyuncu, 6, true, false, true, CokDakikaUstte),
            new SablonAyari("S4", EksenSezon, Son10, CevapOyuncu, 6, true, false, true, null),
            new SablonAyari("S5", EksenSezon, Sirala, CevapOyuncu, 6, true, false, true, AzMactaUstte),
            new SablonAyari("S6", EksenSezon, Sirala, CevapOyuncu, 6, true, false, true, CokDakikaUstte),
            new SablonAyari("S7", EksenSezon, Sirala, CevapOyuncu, 6, true, false, true, AzMactaUstte),
            new SablonAyari("S8", EksenSezon, Sirala, CevapOyuncu, 6, true, false, true, AzMactaUstte),
            new SablonAyari("S9", EksenSezon, Sirala, CevapOyuncu, 6, true, false, true, CokDakikaUstte),
            // Piyasa değeri ekseni (Adım 3): "şu an" listeleri, üretimden 30 gün geçerli
            new SablonAyari("P1", EksenDeger, Sirala, CevapOyuncu, 6, true, false, true, GencUstte),
            new SablonAyari("P2", EksenDeger, Sirala, CevapOyuncu, 6, true, false, true, GencUstte),
            new SablonAyari("P3", EksenDeger, Sirala, CevapOyuncu, 6, true, false, true, GencUstte),
            new SablonAyari("P4", EksenDeger, Sirala, CevapOyuncu, 6, true, false, true, GencUstte),
            // Kaynaklı listeler (Adım 5, Top10KaynakUreticileri): top10_kaynak_listeleri'nden. K1-K3 standart kural;
            // kulüp ve milli takım tarihi listeleri (K4-K6, K11) en az 5 ünlü, bilinen sınırı yok, hep aday (3 Aralık 2026
            // kararı). K5 ve K6'da eşitlik ölçütü yok. K7-K10 hoca ve kulüp cevaplı son 10 listeleri, YeniTurlerAcik'a kadar
            // seçilmez.
            new SablonAyari("K1", EksenKaynak, Sirala, CevapOyuncu, 6, true, false, true, AzMactaUstte),
            new SablonAyari("K2", EksenKaynak, Sirala, CevapOyuncu, 6, true, false, true, AzMactaUstte),
            new SablonAyari("K3", EksenKaynak, Sirala, CevapOyuncu, 6, true, false, true, AzMactaUstte),
            new SablonAyari("K4", EksenKaynak, Sirala, CevapOyuncu, 5, false, true, true, AzMacaCikanUstte),
            new SablonAyari("K5", EksenKaynak, Sirala, CevapOyuncu, 5, false, true, true, null),
            new SablonAyari("K6", EksenKaynak, Sirala, CevapOyuncu, 5, false, true, true, null),
            new SablonAyari("K11", EksenKaynak, Sirala, CevapOyuncu, 5, false, true, true, AzMacaCikanUstte),
            new SablonAyari("K7", EksenKaynak, Son10, CevapHoca, 0, false, true, false, null),
            new SablonAyari("K8", EksenKaynak, Son10, CevapHoca, 0, false, true, false, null),
            new SablonAyari("K9", EksenKaynak, Son10, CevapKulup, 0, false, true, false, null),
            new SablonAyari("K10", EksenKaynak, Son10, CevapKulup, 0, false, true, false, null),
            // Forma numaraları (Adım 7b, Top10FormaUreticileri): F1 / F2 kulüpte 10 / 7 numarayı giyen son 10 oyuncu
            // (satır bir dönem), F3 / F4 milli takımda 10 / 7 numarayı giyen son 10 farklı oyuncu. Son 10 türü, tanınırlık
            // standart kural; satırda değer yok, ipucu yıl aralığı. Son 10 türü olduğu için YeniTurlerAcik'a kadar seçilmez.
            new SablonAyari("F1", EksenKaynak, Son10, CevapOyuncu, 6, true, false, false, null, Son10Taninirlik: true),
            new SablonAyari("F2", EksenKaynak, Son10, CevapOyuncu, 6, true, false, false, null, Son10Taninirlik: true),
            new SablonAyari("F3", EksenKaynak, Son10, CevapOyuncu, 6, true, false, false, null, Son10Taninirlik: true),
            new SablonAyari("F4", EksenKaynak, Son10, CevapOyuncu, 6, true, false, false, null, Son10Taninirlik: true),
            // Hoca döneminin transferleri (Adım 7c, Top10HocaUreticileri): H1 "{Hoca} döneminde {Kulüp}'ün en pahalı 10
            // transferi". Transfer ekseni, tanınırlık standart kural, eşitlikte eski tarihli üstte.
            new SablonAyari("H1", EksenTransfer, Sirala, CevapOyuncu, 6, true, false, true, EskiTarihliUstte),
            // Elle eklenen listeler: sırayı ve değeri celal verir, tanınırlık şartı yok, hep aday
            new SablonAyari(ElleSablon, EksenKaynak, Sirala, CevapOyuncu, 0, false, true, true, null),
        }.ToDictionary(a => a.Kod);

        // Bankada bir satır (satirlar jsonb'si). CevapId: oyuncular / teknik_direktorler / kulupler.id
        public record Satir(
            [property: JsonPropertyName("sira")] int Sira,
            [property: JsonPropertyName("cevap_id")] string? CevapId,
            [property: JsonPropertyName("isim")] string Isim,
            [property: JsonPropertyName("uyruk")] string? Uyruk,
            [property: JsonPropertyName("deger")] string? Deger,
            [property: JsonPropertyName("satir_ipucu")] string? SatirIpucu,
            // Değer ve ipucunun dil anahtarlı hâli (Metinler); 069'den önce üretilmiş satırda yoktur
            [property: JsonPropertyName("deger_metni"), JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)] object? DegerAnahtarli = null,
            [property: JsonPropertyName("ipucu_metni"), JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)] object? IpucuAnahtarli = null);

        // Üreticinin bir aday kaydı. Deger: sıralama değeri (büyük üstte). Ikincil: eşitlikte küçük olan üstte
        // (transferde tarih); null ise ikincil ölçüt yok. DegerAnahtarli, IpucuAnahtarli: metinlerin dil anahtarlı hâli.
        public record Kayit(string? CevapId, string Isim, string? Uyruk, double Deger, double? Ikincil, string? DegerMetni,
            string? SatirIpucu = null, object? DegerAnahtarli = null, object? IpucuAnahtarli = null)
        {
            // Üreticiler bununla kurar: metnin iki hâli birlikte yazılır
            public static Kayit Yaz(string? cevapId, string isim, string? uyruk, double deger, double? ikincil, Yazi? degerMetni,
                IReadOnlyList<Yazi>? ipucu = null) =>
                new(cevapId, isim, uyruk, deger, ikincil, degerMetni?.Turkce, ipucu == null ? null : Metinler.Turkce(ipucu),
                    degerMetni?.Anahtarli, ipucu == null ? null : Metinler.Anahtarli(ipucu));
        }

        // Üreticinin bir listesi (henüz kontrol edilmemiş). RedNedeni doluysa liste kontrol edilmeden reddedilir
        // (ör. Ballon d'Or ilk 10'unda veritabanında olmayan oyuncu). ListeTuru / CevapTipi null ise şablonun ayarı.
        // AdayNedeni doluysa kontrolden geçen liste kendiliğinden onaylanmaz, aday kalır ve neden durum_nedeni'ne yazılır
        // (ör. S5'te kulübün eksik sezonları); reddedilen liste yine reddedilir.
        public record ListeAdayi(string Sablon, string Anahtar, string Baslik, string? AltBaslik, List<Kayit> Kayitlar,
            string Kaynak = KaynakVeri, string? KaynakUrl = null, DateTime? GecerlilikBitis = null,
            string? ListeTuru = null, string? CevapTipi = null, string? RedNedeni = null, string? AdayNedeni = null,
            object? BaslikAnahtarli = null, List<object>? AltBaslikAnahtarli = null)
        {
            // Üreticiler bununla kurar: başlığın ve alt başlığın iki hâli birlikte yazılır
            public static ListeAdayi Yaz(string sablon, string anahtar, Yazi baslik, IReadOnlyList<Yazi>? altBaslik, List<Kayit> kayitlar,
                string kaynak = KaynakVeri, string? kaynakUrl = null, DateTime? gecerlilikBitis = null,
                string? redNedeni = null, string? adayNedeni = null) =>
                new(sablon, anahtar, baslik.Turkce, altBaslik == null ? null : Metinler.Turkce(altBaslik), kayitlar, kaynak, kaynakUrl,
                    gecerlilikBitis, RedNedeni: redNedeni, AdayNedeni: adayNedeni, BaslikAnahtarli: baslik.Anahtarli,
                    AltBaslikAnahtarli: altBaslik == null ? null : Metinler.Anahtarli(altBaslik));
        }

        // Kontrol edilmiş, bankaya yazılacak liste
        public record Liste(string Sablon, string Anahtar, string Eksen, string ListeTuru, string CevapTipi,
            string Baslik, string? AltBaslik, List<Satir> Satirlar, string IcerikOzeti, int? UnluSayisi, double? Kolaylik,
            string Durum, string? DurumNedeni, string Kaynak, string? KaynakUrl, DateTime? GecerlilikBitis,
            object? BaslikAnahtarli = null, List<object>? AltBaslikAnahtarli = null);

        public static SablonAyari Ayar(string sablon) =>
            Sablonlar.TryGetValue(sablon, out var a) ? a : throw new ArgumentException($"Top 10 şablonunun ayarı yok: {sablon}");

        // Listeyi ortak kontrolden geçirir
        public static Liste Kontrol(ListeAdayi aday, IReadOnlyDictionary<string, Kademe> kademeler,
            IReadOnlyDictionary<string, int> bilinirlikSirasi, YasakliIcerik? yasakli = null)
        {
            var ayar = Ayar(aday.Sablon);
            var listeTuru = aday.ListeTuru ?? ayar.ListeTuru;
            var cevapTipi = aday.CevapTipi ?? ayar.CevapTipi;
            var altBaslik = aday.AltBaslik;
            var altAnahtarli = aday.AltBaslikAnahtarli;

            // Sıralama: değere göre büyükten küçüğe, eşitlikte ikincil ölçüt (yoksa en sona), sonra kimlik
            var sirali = aday.Kayitlar
                .OrderByDescending(k => k.Deger)
                .ThenBy(k => k.Ikincil ?? double.MaxValue)
                .ThenBy(k => k.CevapId ?? k.Isim, StringComparer.Ordinal)
                .ToList();
            var ilk10 = sirali.Take(ListeBoyu).ToList();
            var satirlar = ilk10.Select((k, i) => new Satir(i + 1, k.CevapId, k.Isim, k.Uyruk, k.DegerMetni, k.SatirIpucu,
                k.DegerAnahtarli, k.IpucuAnahtarli)).ToList();

            bool oyuncu = cevapTipi == CevapOyuncu;
            int? unlu = null;
            double? kolaylik = oyuncu ? Top10Taninirlik.Kolaylik(ilk10.Select(k => k.CevapId), bilinirlikSirasi) : null;

            Liste Sonuc(string durum, string? neden) => new(aday.Sablon, aday.Anahtar, ayar.Eksen, listeTuru, cevapTipi,
                aday.Baslik, altBaslik, satirlar, IcerikOzeti(satirlar), unlu, kolaylik, durum, neden, aday.Kaynak,
                aday.KaynakUrl, aday.GecerlilikBitis, aday.BaslikAnahtarli, altAnahtarli);

            if (oyuncu)
                unlu = ilk10.Count(k => k.CevapId != null && kademeler.TryGetValue(k.CevapId, out var kd) && kd == Kademe.Unlu);

            // Yasaklı içerik: diğer red nedenlerinden önce (nedeni ayrı sayılır)
            if (yasakli != null && yasakli.ListeYasakli(aday.Sablon, aday.Anahtar, cevapTipi, satirlar))
                return Sonuc(Red, YasakliIcerik.Neden);

            if (aday.RedNedeni != null) return Sonuc(Red, aday.RedNedeni);

            // 1. Tam 10 satır
            if (ilk10.Count < ListeBoyu) return Sonuc(Red, $"{ilk10.Count} satır (10 gerekir)");

            // Cevabı eşleşmemiş satır oynanamaz (kaynaklı listelerde 11. satır eşleşmemiş olabilir; eşitlikte öne geçerse)
            var eslesmeyen = ilk10.Where(k => k.CevapId == null).Select(k => k.Isim).ToList();
            if (eslesmeyen.Count > 0) return Sonuc(Red, "cevabı eşleşmeyen satır: " + string.Join(", ", eslesmeyen));

            if (listeTuru == Sirala)
            {
                // 2. Eşitlik: 10. ile 11.
                if (sirali.Count > ListeBoyu && sirali[ListeBoyu].Deger == sirali[ListeBoyu - 1].Deger)
                {
                    var onuncu = sirali[ListeBoyu - 1].Ikincil;
                    var onBirinci = sirali[ListeBoyu].Ikincil;
                    if (ayar.IkincilOlcut == null || onuncu == null || onBirinci == null || onuncu >= onBirinci)
                        return Sonuc(Red, "10. ile 11. eşit");
                    // Üretici eşitlik ölçütünü alt başlığa zaten yazdıysa tekrar eklenmez
                    if (string.IsNullOrEmpty(altBaslik))
                    {
                        altBaslik = ayar.IkincilOlcut;
                        altAnahtarli = new List<object> { Top10Notlari.Not(ayar.IkincilOlcut).Anahtarli };
                    }
                    else if (!altBaslik.Contains(ayar.IkincilOlcut))
                    {
                        altBaslik = $"{altBaslik} · {ayar.IkincilOlcut}";
                        altAnahtarli = altAnahtarli?.Append(Top10Notlari.Not(ayar.IkincilOlcut).Anahtarli).ToList();
                    }
                }

                // 3. Tanınırlık
                if (oyuncu)
                {
                    var t = Top10Taninirlik.Kontrol(ilk10.Select(k => k.CevapId), kademeler, bilinirlikSirasi,
                        new Top10Taninirlik.Ayar(ayar.MinUnlu, ayar.IlkBinSarti));
                    if (!t.Gecti) return Sonuc(Red, t.Neden);
                    if (ayar.HepAday) return Sonuc(Aday, "şablon elle onaylanır");
                    if (t.UnluSayisi >= OnayliUnlu)
                        return aday.AdayNedeni == null ? Sonuc(Onayli, null) : Sonuc(Aday, aday.AdayNedeni);
                    var unluNedeni = $"{t.UnluSayisi} ünlü (kendiliğinden onay için {OnayliUnlu})";
                    return Sonuc(Aday, aday.AdayNedeni == null ? unluNedeni : $"{unluNedeni}; {aday.AdayNedeni}");
                }
                return Sonuc(Aday, "oyuncu cevaplı değil, elle onaylanır");
            }

            // 4. Son 10: en az 6 farklı cevap (kulüp cevabında 5)
            int farkli = ilk10.Select(k => k.CevapId ?? k.Isim).Distinct().Count();
            int enAz = cevapTipi == CevapKulup ? Son10EnAzFarkliKulup : Son10EnAzFarkliCevap;
            if (farkli < enAz) return Sonuc(Red, $"{farkli} farklı cevap (en az {enAz})");
            if (oyuncu && ayar.Son10Taninirlik)
            {
                // Sıralama listeleriyle aynı kontrol; aynı oyuncunun iki satırı iki kez sayılır (ekranda 10 satır var)
                var t = Top10Taninirlik.Kontrol(ilk10.Select(k => k.CevapId), kademeler, bilinirlikSirasi,
                    new Top10Taninirlik.Ayar(ayar.MinUnlu, ayar.IlkBinSarti));
                if (!t.Gecti) return Sonuc(Red, t.Neden);
                if (ayar.HepAday) return Sonuc(Aday, "şablon elle onaylanır");
                if (t.UnluSayisi >= OnayliUnlu)
                    return aday.AdayNedeni == null ? Sonuc(Onayli, null) : Sonuc(Aday, aday.AdayNedeni);
                var unluNedeni = $"{t.UnluSayisi} ünlü (kendiliğinden onay için {OnayliUnlu})";
                return Sonuc(Aday, aday.AdayNedeni == null ? unluNedeni : $"{unluNedeni}; {aday.AdayNedeni}");
            }
            return Sonuc(Aday, aday.AdayNedeni == null ? "son 10 listesi elle onaylanır" : $"son 10 listesi elle onaylanır; {aday.AdayNedeni}");
        }

        // Satırların özeti: sıra, cevap kimliği, değer ve ipucu. Başlık ve isim girmez: alt başlıktaki ay ya da
        // veritabanındaki isim düzeltmesi listeyi "değişti" saydırıp elle kararı silmesin.
        public static string IcerikOzeti(IEnumerable<Satir> satirlar)
        {
            var metin = string.Join("\n", satirlar.Select(s => $"{s.Sira}|{s.CevapId ?? s.Isim}|{s.Deger}|{s.SatirIpucu}"));
            return Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(metin)))[..32].ToLowerInvariant();
        }

        // Satırların sıra özeti: sadece sıra ve cevap kimliği. Değerler değişip oyuncular ve sıraları aynı kalırsa
        // aynıdır (elle onay korunur, 3 Aralık 2026 kararı).
        public static string SiraOzeti(IEnumerable<Satir> satirlar)
        {
            var metin = string.Join("\n", satirlar.OrderBy(s => s.Sira).Select(s => $"{s.Sira}|{s.CevapId ?? s.Isim}"));
            return Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(metin)))[..32].ToLowerInvariant();
        }

        // Dil anahtarlı metinlerin özeti. İçerik özetine girmez: metin anahtarının değişmesi elle kararı silmez, sadece
        // satırın metinleri yeniden yazılır (BaslikGuncelle).
        public static string MetinOzeti(object? baslik, object? altBaslik, IEnumerable<Satir> satirlar) =>
            Metinler.Ozet(baslik, altBaslik, satirlar.OrderBy(s => s.Sira).Select(s => new[] { s.DegerAnahtarli, s.IpucuAnahtarli }).ToList());

        // ---------------- Doldurma: yeni listelerle bankadaki satırları birleştirme ----------------

        // Bankada var olan satırın birleştirmede gereken alanları. SiraOzeti: bankadaki satırların SiraOzeti'si (null ise
        // değer güncellemesi ayırt edilmez, içerik değişince Guncelle sayılır). MetinOzeti: bankadaki dil anahtarlı
        // metinlerin özeti (null ise karşılaştırılmaz).
        public record Mevcut(string Id, string Sablon, string Anahtar, string IcerikOzeti, string Baslik, string? AltBaslik,
            DateTime? SonYayin, string? SiraOzeti = null, string? MetinOzeti = null);

        public enum Islem
        {
            Ekle,            // bankada yok
            Guncelle,        // oyuncular ya da sıraları değişti: yeni içerik yazılır, durum yeniden hesaplanır, elle karar silinir
            DegerGuncelle,   // oyuncular ve sıraları aynı, sadece değerler değişti: yeni içerik yazılır, elle karar korunur
            BaslikGuncelle,  // içerik aynı, sadece başlık / alt başlık ya da dil anahtarları değişti: durum ve elle karar korunur
            Degismedi,       // dokunulmaz
            Korunan,         // son TekrarGunu günde yayınlandı: dokunulmaz
        }

        public record Karar(Islem Islem, Liste Liste, Mevcut? Mevcut);

        // sonYayinlar: (sablon, anahtar) -> geçmişteki en son yayın günü (top10_sorulari); bankadaki son_yayin_tarihi ile
        // birlikte değerlendirilir.
        public static List<Karar> Birlestir(IEnumerable<Liste> yeniler, IEnumerable<Mevcut> mevcutlar, DateTime bugun,
            IReadOnlyDictionary<(string, string), DateTime>? sonYayinlar = null)
        {
            var mevcutSozluk = mevcutlar.ToDictionary(m => (m.Sablon, m.Anahtar));
            var kararlar = new List<Karar>();
            foreach (var liste in yeniler)
            {
                if (!mevcutSozluk.TryGetValue((liste.Sablon, liste.Anahtar), out var m))
                {
                    kararlar.Add(new Karar(Islem.Ekle, liste, null));
                    continue;
                }

                var yayin = EnGec(m.SonYayin, sonYayinlar != null && sonYayinlar.TryGetValue((m.Sablon, m.Anahtar), out var g) ? g : null);
                if (yayin != null && (bugun.Date - yayin.Value.Date).TotalDays < TekrarGunu)
                    kararlar.Add(new Karar(Islem.Korunan, liste, m));
                else if (m.IcerikOzeti != liste.IcerikOzeti)
                    // Yeni hâli reddedilen liste (ör. 10. ile 11. eşitlendi) her zaman Guncelle: elle onay kalmaz
                    kararlar.Add(new Karar(m.SiraOzeti != null && m.SiraOzeti == SiraOzeti(liste.Satirlar) && liste.Durum != Red
                        ? Islem.DegerGuncelle : Islem.Guncelle, liste, m));
                else if (m.Baslik != liste.Baslik || m.AltBaslik != liste.AltBaslik ||
                         m.MetinOzeti != null && m.MetinOzeti != MetinOzeti(liste.BaslikAnahtarli, liste.AltBaslikAnahtarli, liste.Satirlar))
                    kararlar.Add(new Karar(Islem.BaslikGuncelle, liste, m));
                else
                    kararlar.Add(new Karar(Islem.Degismedi, liste, m));
            }
            return kararlar;
        }

        public static DateTime? EnGec(DateTime? a, DateTime? b) => a == null ? b : b == null ? a : (a > b ? a : b);
    }
}
