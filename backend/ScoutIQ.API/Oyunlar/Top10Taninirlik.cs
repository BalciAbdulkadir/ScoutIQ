using System.Collections.Generic;
using System.Linq;

namespace ScoutIQ.API.Oyunlar
{
    // Top 10 listelerinin tanınırlık kontrolü (CLAUDE.md Mod 5, 3 Aralık 2026 kararı). Hem gece işinin canlı hesabı
    // (Top10SoruSecici) hem soru bankası (Top10Banka) aynı kontrolü kullanır.
    //   - İlk 10'un en az MinUnlu'su ünlü olmalı.
    //   - IlkBinSarti açıksa: ünlü olmayanlar bilinirlik sırasında ilk MaxBilinenSira'daki bilinen oyuncular olmalı; bunun
    //     dışında (diğer kademe, havuz dışı, sırası uzak bilinen) en fazla MaxBilinmeyen oyuncu olabilir.
    //   - IlkBinSarti kapalıysa (K4-K6, K11) sadece ünlü sayısına bakılır: kademesiz (wd:) ve 'cevap' kademeli oyuncular
    //     listeyi reddettirmez.
    public static class Top10Taninirlik
    {
        public record Ayar(int MinUnlu, bool IlkBinSarti = true,
            int MaxBilinenSira = Top10SoruSecici.MaxBilinenSirasi, int MaxBilinmeyen = Top10SoruSecici.MaxBilinmeyenSayisi);

        // Neden: geçmediyse okunur red nedeni, geçtiyse null
        public record Sonuc(bool Gecti, int UnluSayisi, int BilinmeyenSayisi, string? Neden);

        public static Sonuc Kontrol(IEnumerable<string?> oyuncuIdleri, IReadOnlyDictionary<string, Kademe> kademeler,
            IReadOnlyDictionary<string, int> bilinirlikSirasi, Ayar ayar)
        {
            var idler = oyuncuIdleri.ToList();
            Kademe? KademeOf(string? id) => id != null && kademeler.TryGetValue(id, out var k) ? k : null;
            int? SiraOf(string? id) => id != null && bilinirlikSirasi.TryGetValue(id, out var s) ? s : null;

            int unlu = idler.Count(id => KademeOf(id) == Kademe.Unlu);
            int bilinmeyen = idler.Count(id => KademeOf(id) != Kademe.Unlu &&
                !(KademeOf(id) == Kademe.Bilinen && SiraOf(id) is int sira && sira <= ayar.MaxBilinenSira));

            if (unlu < ayar.MinUnlu)
                return new Sonuc(false, unlu, bilinmeyen, $"{unlu} ünlü (en az {ayar.MinUnlu})");
            if (ayar.IlkBinSarti && bilinmeyen > ayar.MaxBilinmeyen)
                return new Sonuc(false, unlu, bilinmeyen,
                    $"{bilinmeyen} bilinmeyen (ilk {ayar.MaxBilinenSira} dışı; en fazla {ayar.MaxBilinmeyen})");
            return new Sonuc(true, unlu, bilinmeyen, null);
        }

        // Kolaylık: oyuncuların bilinirlik sırası ortalaması (sırası olmayan SirasizOyuncuSirasi sayılır), küçük = kolay
        public static double Kolaylik(IEnumerable<string?> oyuncuIdleri, IReadOnlyDictionary<string, int> bilinirlikSirasi) =>
            oyuncuIdleri.Select(id => (double)(id != null && bilinirlikSirasi.TryGetValue(id, out var s)
                ? s : Top10SoruSecici.SirasizOyuncuSirasi)).DefaultIfEmpty(Top10SoruSecici.SirasizOyuncuSirasi).Average();
    }
}
