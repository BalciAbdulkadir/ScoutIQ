using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using static ScoutIQ.API.Oyunlar.Top10Banka;

namespace ScoutIQ.API.Oyunlar
{
    // Hoca döneminin transferleri (Adım 7c): H1 "{Hoca} döneminde {Kulüp}'ün en pahalı 10 transferi (2016–2018)".
    // Dönemler top10_kaynak_listeleri'ndeki HOCA_DONEMLERI listelerinden gelir (kaynakli_listeler.py, K7 sayfalarındaki
    // bütün kalıcı dönemler; anahtar kulübün TM kimliği). Liste sadece şu dönemlerden üretilir (5 Aralık 2026 kararları):
    //   - başlangıcı ve bitişi kesin tarihli (sayfada gün-ay-yıl yazar); sadece ay ya da yıl yazan dönem atlanır,
    //   - bitmiş (süren dönemin listesi her transferde değişirdi),
    //   - BaslangicYili'ndan (2000) sonra başlamış (transfer verisi 2000'den başlar, eksik liste çıkmasın),
    //   - hocası veritabanıyla eşleşmiş (anahtar hoca kimliğini taşır).
    // Transferler: kulübe gelen, bedelli, tarihi dönemin başlangıcı ile bitişi arasında (iki gün de dahil). Dönem
    // başlamadan önceki yaz dönemi böylece sayılmaz. Oyuncu bir kez, en yüksek bedeliyle; eşitlikte eski tarihli üstte
    // (TransferUretici ile aynı). En az 10 bedelli transfer yoksa liste reddedilir (Top10Banka.Kontrol).
    // Anahtar: "{kulüp TM kimliği}|{hoca kimliği}|{başlangıç yılı}"; konu kuralında kulüp sayılır.
    public class HocaDonemiUretici : ITop10Uretici
    {
        public const string Kod = "HOCA_DONEMLERI";
        public const string AltBaslikOnEki = "Kulübe gelen bedelli transferler";

        public string Sablon => "H1";

        private static readonly CultureInfo Tr = CultureInfo.GetCultureInfo("tr-TR");

        // "2016-05-27" -> tarih; boş ya da okunamazsa null
        public static DateTime? Tarih(string? metin) =>
            DateTime.TryParseExact(metin, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var t) ? t : null;

        public static string Yillar(DateTime bas, DateTime bit) =>
            bas.Year == bit.Year ? $"{bas.Year}" : $"{bas.Year}–{bit.Year}";

        public IEnumerable<ListeAdayi> Uret(Top10SoruSecici.Veri veri, DateTime bugun)
        {
            if (veri.KaynakListeleri == null) yield break;

            var gelenler = veri.Transferler
                .Where(t => t.Bedel > 0 && t.Tarih.HasValue && t.YeniKulupTmId != null && veri.Oyuncular.ContainsKey(t.OyuncuId))
                .GroupBy(t => t.YeniKulupTmId!)
                .ToDictionary(g => g.Key, g => g.ToList());
            var uretilen = new HashSet<string>();

            foreach (var liste in veri.KaynakListeleri
                         .Where(l => l.Kod == Kod && l.Durum == KaynakUretici.Tamam)
                         .OrderBy(l => l.Anahtar, StringComparer.Ordinal))
            {
                var kulup = liste.Anahtar;
                if (!Top10SoruSecici.KulupIyelik.TryGetValue(kulup, out var iyelik)) continue;
                var kulubunTransferleri = gelenler.TryGetValue(kulup, out var tl) ? tl : new List<Top10SoruSecici.Transfer>();

                foreach (var d in liste.Satirlar.OrderBy(s => s.Sira))
                {
                    if (d.CevapId == null || d.BasTarih is not DateTime bas || d.BitTarih is not DateTime bit) continue;
                    if (bas.Year < Top10Ureticiler.BaslangicYili || bit < bas) continue;

                    var anahtar = $"{kulup}|{d.CevapId}|{bas.Year}";
                    if (!uretilen.Add(anahtar)) continue;

                    var hoca = veri.Hocalar != null && veri.Hocalar.TryGetValue(d.CevapId, out var h) ? h : d.KaynakIsim;
                    var donemde = kulubunTransferleri.Where(t => t.Tarih!.Value.Date >= bas.Date && t.Tarih.Value.Date <= bit.Date);

                    yield return ListeAdayi.Yaz(Sablon, anahtar,
                        Metinler.Yaz($"{hoca} döneminde {iyelik} en pahalı 10 transferi ({Yillar(bas, bit)})",
                            "top10.title.manager_record_signings", ("manager", hoca), ("club", Top10SezonMetinleri.Kulup(kulup)),
                            ("years", Yillar(bas, bit))),
                        new[]
                        {
                            Top10Notlari.Not(AltBaslikOnEki),
                            new Yazi($"{bas.ToString("d MMMM yyyy", Tr)} – {bit.ToString("d MMMM yyyy", Tr)}",
                                Metinler.Aralik(Metinler.Gun(bas), Metinler.Gun(bit))),
                        },
                        TransferUretici.Kayitlar(donemde, veri), KaynakWikipedia, liste.KaynakUrl);
                }
            }
        }
    }
}
