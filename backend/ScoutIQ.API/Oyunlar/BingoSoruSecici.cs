using System;
using System.Collections.Generic;
using System.Linq;

namespace ScoutIQ.API.Oyunlar
{
    // Günün Bingo kartını ve oyuncu destesini seçer. Bingo'nun zorluk modu yoktur, günde tek kart vardır.
    // Veritabanına dokunmaz: kategorileri (her biri kendisine uyan oyuncularla) ve oyuncu kademelerini parametre olarak alır,
    // böylece kurallar gerçek veri olmadan test edilebilir.
    //
    // Kart 4 satır, 3 sütundur (12 kutu): 4 kulüp, 3 milli takım, 2 lig ve 3 başarı kategorisi. Deste 32 oyuncudur;
    // oyuncular sırayla gelir, kullanıcı her oyuncuyu uyduğu kutuya koyar ya da pas geçer. Pas sınırsızdır: pas geçilen
    // oyuncu destenin sonuna gider ve sırası gelince tekrar gelir.
    // Kulüp kategorileri büyük kulüplerdir; kartta en fazla MaxBasAltiKulup baş altı kulüp olur.
    // Deste ünlü ağırlıklıdır: her kutuya ayrı bir ünlü oyuncu (12; kart böylece her zaman doldurulabilir),
    // en az bir kutuya uyan EkUyanSayisi oyuncu (kutulara dengeli dağıtılır: en az oyuncusu olan kutuya önce) ve hiçbir
    // kutuya uymayan UymayanSayisi oyuncu. Ek oyuncuların çoğu
    // ünlüdür (EkUyanUnluSayisi, UymayanUnluSayisi); kalanı bilinen kademesinin üst sıralarındandır (EkOyuncuSiraSiniri).
    // Kulüp kategorisinde oyuncu, kulüpte en az KariyerGecmisi.MinSoruMaci maça çıkmışsa desteye girer.
    // Lig kategorisi (2 Aralık 2026 kararı) sezon istatistiklerinden kurulur: oyuncu o ligde en az 1 lig maçı yaptıysa kutuya
    // uyar, en az MinLigMaci lig maçı yaptıysa desteye girer (kulübün bugünkü ligine bakılmaz; LigAdaylari).
    // Hepsi karıştırılır.
    // Kapsama kuralı (2 Aralık 2026 kararı): birbirini kapsayan iki kategori aynı karta konmaz (Kapsayan): kulüp ve kulübün
    // ligi, lig şampiyonluğu ve o lig, lig şampiyonluğu ve o ligin kulübü; ayrıca deste havuzundaki (ünlü + üst sıralardaki
    // bilinen) kesişimi küçük kategorinin havuzunun yarısından fazlası olan her çift.
    // Oyun kuralları (sıra, yanlış kutu, pas, süre) sunucuda: 020_bingo.sql, 021_bingo_tek_mod.sql, 023_bingo_sinirsiz_pas.sql.
    public class BingoSoruSecici
    {
        public const string OyunTipi = "bingo";
        public const int SatirSayisi = 4;
        public const int SutunSayisi = 3;
        public const int HucreSayisi = SatirSayisi * SutunSayisi;
        public const int EkUyanSayisi = 16;
        public const int UymayanSayisi = 4; // Destenin sekizde biri: kutuya uymayan oyuncu az gelir
        public const int DesteBoyutu = HucreSayisi + EkUyanSayisi + UymayanSayisi;

        // Ek oyuncuların ünlü olanları; kalanı bilinen kademesinin üst sıralarındandır. Destede toplam 26 ünlü, 6 bilinen olur.
        // Yeterli ünlü (ya da bilinen) yoksa eksik diğerinden tamamlanır.
        public const int EkUyanUnluSayisi = 11;
        public const int UymayanUnluSayisi = 3;
        public const int MinUnluSayisi = HucreSayisi + EkUyanUnluSayisi + UymayanUnluSayisi;

        // Desteye girebilen bilinen oyuncular: bilinirlik sırasında ilk bu kadar oyuncunun içinde olanlar (ilk 500 ünlüdür)
        public const int EkOyuncuSiraSiniri = 800;

        // Karttaki 4 kulübün en fazla bu kadarı baş altı kulüptür, kalanı büyük kulüptür
        public const int MaxBasAltiKulup = 1;

        public enum KategoriTipi { Kulup, Milli, Lig, Basari }

        // Karttaki kategori sayıları, toplamı HucreSayisi
        public static readonly IReadOnlyDictionary<KategoriTipi, int> KartDagilimi = new Dictionary<KategoriTipi, int>
        {
            [KategoriTipi.Kulup] = 4,
            [KategoriTipi.Milli] = 3,
            [KategoriTipi.Lig] = 2,
            [KategoriTipi.Basari] = 3,
        };

        // Lig kategorileri: Transfermarkt lig kodu -> ekranda görünen isim
        public static readonly IReadOnlyDictionary<string, string> Ligler = new Dictionary<string, string>
        {
            ["TR1"] = "Süper Lig", ["GB1"] = "Premier Lig", ["ES1"] = "La Liga",
            ["IT1"] = "Serie A", ["L1"] = "Bundesliga", ["FR1"] = "Ligue 1",
        };

        // Lig kategorisinde oyuncu, o ligde toplam en az bu kadar lig maçı yaptıysa desteye girer (Izgara'nın lig başlığıyla aynı)
        public const int MinLigMaci = IzgaraSoruSecici.MinLigMaci;

        // Başarı kategorileri basari_kategorileri tablosundadır (054_izgara_yeni_basliklar.sql), gece işi oradan okur.
        // Lig şampiyonluğu başarıları: basari_kategorileri anahtarı -> lig kodu (kapsama kuralı)
        public static readonly IReadOnlyDictionary<string, string> LigSampiyonluklari = new Dictionary<string, string>
        {
            ["super_lig_sampiyonu"] = "TR1", ["premier_lig_sampiyonu"] = "GB1", ["la_liga_sampiyonu"] = "ES1",
            ["serie_a_sampiyonu"] = "IT1", ["bundesliga_sampiyonu"] = "L1", ["ligue_1_sampiyonu"] = "FR1",
        };

        // Anahtar: kulüp ve milli takımda Transfermarkt ID'si, ligde lig kodu, başarıda basari_kategorileri'ndeki anahtar.
        // KulupId sadece kulüpte doludur. LogoUrl: kulüp logosu, bayrak, lig ya da kupa logosu (Logolar); uygulamaya taşınır.
        // BasAlti: baş altı kulüp (kartta sayısı sınırlıdır); diğer kategorilerde false.
        // Lig: sadece kulüpte, kulübün ligi (KulupLigleri); kapsama kuralında kullanılır, uygulamaya taşınmaz.
        public record Kategori(KategoriTipi Tip, string Anahtar, string Isim, string? KulupId = null, string? LogoUrl = null,
            bool BasAlti = false, string? Lig = null);

        // Kategorinin bağlı olduğu lig: ligde kendisi, kulüpte kulübün ligi, lig şampiyonluğunda o lig; diğerlerinde null
        public static string? KategoriLigi(Kategori k) => k.Tip switch
        {
            KategoriTipi.Lig => k.Anahtar,
            KategoriTipi.Kulup => k.Lig,
            KategoriTipi.Basari => LigSampiyonluklari.GetValueOrDefault(k.Anahtar),
            _ => null
        };

        // Oyuncular: kategoriye uyan bütün oyuncular (cevap olarak kabul edilenler).
        // Oynayanlar: kartı kurarken kullanılanlar; kulüp ve ligde sadece kulüpte yeterince maça çıkmış oyuncular.
        public record Aday(Kategori Kategori, HashSet<string> Oyuncular, HashSet<string> Oynayanlar);

        // Deste: oyuncu ID'leri, geliş sırasıyla. Eslesmeler[i]: destedeki i. oyuncunun uyduğu kutular (0-11).
        public record BingoKarti(List<Kategori> Hucreler, List<string> Deste, List<int[]> Eslesmeler);

        // Arama deneme üst sınırı: veri yetersizse aramayı sonsuza kadar sürdürmesin
        private const int MaxDeneme = 500;

        private readonly Random _random;

        public BingoSoruSecici(Random? random = null)
        {
            _random = random ?? new Random();
        }

        // Kurallara uyan bir kart ya da bulunamazsa null.
        // ekBilinenler: desteye ek oyuncu olarak girebilen bilinen oyuncular (bilinirlik sırası EkOyuncuSiraSiniri içinde olanlar).
        public BingoKarti? Sec(IEnumerable<Aday> adayListesi, IReadOnlyDictionary<string, Kademe> kademeler,
            IReadOnlySet<string> ekBilinenler)
        {
            bool Unlu(string o) => kademeler.TryGetValue(o, out var k) && k == Kademe.Unlu;
            bool EkBilinen(string o) => ekBilinenler.Contains(o) && kademeler.TryGetValue(o, out var k) && k == Kademe.Bilinen;

            // Sıralı tutulur ki aynı tohumla (seed) aynı kart çıksın. Ünlü oyuncusu olmayan kategori kullanılamaz.
            var adaylar = adayListesi
                .Where(a => a.Oynayanlar.Any(Unlu))
                .OrderBy(a => a.Kategori.Tip).ThenBy(a => a.Kategori.Anahtar, StringComparer.Ordinal)
                .ToList();
            var tipler = KartDagilimi.ToDictionary(k => k.Key, k => adaylar.Where(a => a.Kategori.Tip == k.Key).ToList());
            if (KartDagilimi.Any(k => tipler[k.Key].Count < k.Value)) return null;
            if (tipler[KategoriTipi.Kulup].Count(a => !a.Kategori.BasAlti) < KartDagilimi[KategoriTipi.Kulup] - MaxBasAltiKulup) return null;

            // Her kategorinin desteye girebilen oyuncuları, sıralı
            List<string> Sirali(IEnumerable<string> oyuncular) => oyuncular.OrderBy(o => o, StringComparer.Ordinal).ToList();
            var unluler = adaylar.ToDictionary(a => a, a => Sirali(a.Oynayanlar.Where(Unlu)));
            var bilinenler = adaylar.ToDictionary(a => a, a => Sirali(a.Oynayanlar.Where(EkBilinen)));

            // Kutuya uymayan oyuncu adayları: bir kategoride yer alan, desteye girebilen bütün oyuncular
            var havuzUnlu = Sirali(unluler.Values.SelectMany(o => o).Distinct());
            var havuzBilinen = Sirali(bilinenler.Values.SelectMany(o => o).Distinct());

            // Kapsayan çiftler bir kez hesaplanır: aynı karta konmazlar
            var desteHavuzu = adaylar.ToDictionary(a => a, a => unluler[a].Concat(bilinenler[a]).ToHashSet());
            var kapsayanlar = new HashSet<(Aday, Aday)>();
            for (int i = 0; i < adaylar.Count; i++)
                for (int j = i + 1; j < adaylar.Count; j++)
                    if (Kapsayan(adaylar[i].Kategori, adaylar[j].Kategori, desteHavuzu[adaylar[i]], desteHavuzu[adaylar[j]]))
                    {
                        kapsayanlar.Add((adaylar[i], adaylar[j]));
                        kapsayanlar.Add((adaylar[j], adaylar[i]));
                    }

            for (int deneme = 0; deneme < MaxDeneme; deneme++)
            {
                var kart = Dene(tipler, unluler, bilinenler, havuzUnlu, havuzBilinen, kapsayanlar);
                if (kart != null) return kart;
            }
            return null;
        }

        // Birbirini kapsayan iki kategori: farklı tipte olup aynı lige bağlı olanlar (kulüp ve ligi, lig şampiyonluğu ve
        // o lig, lig şampiyonluğu ve o ligin kulübü; iki kulüp aynı ligde olabilir) ya da deste havuzlarının kesişimi küçük
        // havuzun yarısından fazlası olanlar.
        public static bool Kapsayan(Kategori x, Kategori y, IReadOnlySet<string> xHavuzu, IReadOnlySet<string> yHavuzu)
        {
            if (x.Tip != y.Tip)
            {
                var lig = KategoriLigi(x);
                if (lig != null && lig == KategoriLigi(y)) return true;
            }
            var (kucuk, buyuk) = xHavuzu.Count <= yHavuzu.Count ? (xHavuzu, yHavuzu) : (yHavuzu, xHavuzu);
            return kucuk.Count > 0 && 2 * kucuk.Count(buyuk.Contains) > kucuk.Count;
        }

        // Deste havuzundaki kesişimin küçük havuza oranı (önizleme için)
        public static double KesisimOrani(IReadOnlySet<string> xHavuzu, IReadOnlySet<string> yHavuzu)
        {
            var (kucuk, buyuk) = xHavuzu.Count <= yHavuzu.Count ? (xHavuzu, yHavuzu) : (yHavuzu, xHavuzu);
            return kucuk.Count == 0 ? 0 : (double)kucuk.Count(buyuk.Contains) / kucuk.Count;
        }

        // Kategorinin deste havuzu: desteye girebilen oyuncular (yeterince maça çıkmış ünlüler ve üst sıralardaki bilinenler)
        public static HashSet<string> DesteHavuzu(Aday aday, IReadOnlyDictionary<string, Kademe> kademeler, IReadOnlySet<string> ekBilinenler) =>
            aday.Oynayanlar.Where(o => kademeler.TryGetValue(o, out var k)
                                       && (k == Kademe.Unlu || (k == Kademe.Bilinen && ekBilinenler.Contains(o)))).ToHashSet();

        // Lig kategorileri, gece işinin sezon istatistiklerinden okuduğu veriden (izgara_lig_oyunculari, 054):
        // lig kodu -> (o ligde en az 1 lig maçı olanlar, en az MinLigMaci lig maçı olanlar). Maçlar turnuvaya göre sayıldığı
        // için oyuncu, kulübü o sırada o ligdeyse sayılır; küme düşmüş kulüpte ikinci ligde oynanan maç üst lige sayılmaz.
        public static List<Aday> LigAdaylari(
            IReadOnlyDictionary<string, (HashSet<string> Oyuncular, HashSet<string> Oynayanlar)> ligOyunculari,
            Func<string, string?>? logo = null)
        {
            var sonuc = new List<Aday>();
            foreach (var (kod, isim) in Ligler)
            {
                if (ligOyunculari.TryGetValue(kod, out var lig) && lig.Oyuncular.Count > 0)
                    sonuc.Add(new(new Kategori(KategoriTipi.Lig, kod, isim, LogoUrl: logo?.Invoke(kod)), lig.Oyuncular, lig.Oynayanlar));
            }
            return sonuc;
        }

        // Kulübün ligi: kulübün sezon tablosunda en çok sezon geçirdiği lig (sadece Ligler'dekiler). Eşitlikte kulübün bugünkü
        // ligi, o da eşitlerden biri değilse kod sırasıyla ilki. Sezon satırı olmayan kulüpte bugünkü ligi.
        //   satirlar: (kulüp Transfermarkt ID'si, sezon, turnuva kimliği); bugunkuLigler: kulüp Transfermarkt ID'si -> kulupler.lig
        public static Dictionary<string, string?> KulupLigleri(IEnumerable<(string KulupTmId, int Sezon, string TurnuvaId)> satirlar,
            IReadOnlyDictionary<string, string?> bugunkuLigler)
        {
            var sezonlar = satirlar.Where(s => Ligler.ContainsKey(s.TurnuvaId))
                .GroupBy(s => s.KulupTmId)
                .ToDictionary(g => g.Key, g => g.GroupBy(s => s.TurnuvaId).ToDictionary(l => l.Key, l => l.Select(s => s.Sezon).Distinct().Count()));

            var sonuc = new Dictionary<string, string?>();
            foreach (var (kulup, bugunku) in bugunkuLigler)
            {
                if (!sezonlar.TryGetValue(kulup, out var ligler) || ligler.Count == 0)
                {
                    sonuc[kulup] = bugunku;
                    continue;
                }
                int enCok = ligler.Values.Max();
                var esitler = ligler.Where(l => l.Value == enCok).Select(l => l.Key).OrderBy(l => l, StringComparer.Ordinal).ToList();
                sonuc[kulup] = bugunku != null && esitler.Contains(bugunku) ? bugunku : esitler[0];
            }
            return sonuc;
        }

        // Kartta deste havuzu kesişimi en yüksek çift ve oranı (önizleme için)
        public static (double Oran, Kategori? A, Kategori? B) EnYuksekKesisim(BingoKarti kart, IEnumerable<Aday> adaylar,
            IReadOnlyDictionary<string, Kademe> kademeler, IReadOnlySet<string> ekBilinenler)
        {
            var havuzlar = adaylar.GroupBy(a => a.Kategori).ToDictionary(g => g.Key, g => DesteHavuzu(g.First(), kademeler, ekBilinenler));
            (double, Kategori?, Kategori?) enYuksek = (0, null, null);
            for (int i = 0; i < kart.Hucreler.Count; i++)
                for (int j = i + 1; j < kart.Hucreler.Count; j++)
                {
                    double oran = KesisimOrani(havuzlar[kart.Hucreler[i]], havuzlar[kart.Hucreler[j]]);
                    if (oran > enYuksek.Item1) enYuksek = (oran, kart.Hucreler[i], kart.Hucreler[j]);
                }
            return enYuksek;
        }

        private BingoKarti? Dene(
            Dictionary<KategoriTipi, List<Aday>> tipler,
            Dictionary<Aday, List<string>> unluler,
            Dictionary<Aday, List<string>> bilinenler,
            List<string> havuzUnlu,
            List<string> havuzBilinen,
            HashSet<(Aday, Aday)> kapsayanlar)
        {
            var hucreler = KutulariSec(tipler, kapsayanlar);
            if (hucreler == null) return null;
            Karistir(hucreler);

            var kullanilan = new HashSet<string>();
            var deste = new List<string>();

            // Adaylardan "adet" oyuncu ekler; yetmezse eksik kalan sayıyı döndürür
            int Ekle(List<string> oyuncuAdaylari, int adet)
            {
                for (; adet > 0; adet--)
                {
                    var oyuncu = RastgeleOyuncu(oyuncuAdaylari, kullanilan);
                    if (oyuncu == null) break;
                    kullanilan.Add(oyuncu);
                    deste.Add(oyuncu);
                }
                return adet;
            }

            // Önce ünlülerden istenen kadar, kalanı bilinenlerden alınır; biri yetmezse eksik diğerinden tamamlanır
            bool EkOyuncular(List<string> unluAdaylari, List<string> bilinenAdaylari, int adet, int unluAdedi)
            {
                int eksik = Ekle(unluAdaylari, unluAdedi);
                eksik = Ekle(bilinenAdaylari, adet - unluAdedi + eksik);
                return Ekle(unluAdaylari, eksik) == 0;
            }

            // Her kutuya, kutuya uyan ayrı bir ünlü oyuncu: kart böylece her zaman doldurulabilir
            foreach (var hucre in hucreler)
            {
                if (Ekle(unluler[hucre], 1) != 0) return null;
            }

            // Ek oyuncular en az bir kutuya uyar ve kutulara dengeli dağıtılır: kalabalık kategoriler (Premier Lig,
            // Şampiyonlar Ligi gibi) ek oyuncuların çoğunu almasın, o kutular erken dolunca oyuncular boşa düşmesin.
            // Kapsama: destede kutuya uyan (kabul edilen cevaplara göre) oyuncu sayısı.
            var kapsama = hucreler.Select(h => deste.Count(h.Oyuncular.Contains)).ToArray();

            // Her adımda, havuzunda kullanılmamış oyuncu kalan kutulardan kapsaması en az olanlardan rastgele biri seçilir,
            // ona uyan rastgele bir oyuncu eklenir. Yetmezse eksik kalan sayıyı döndürür.
            int DengeliEkle(Dictionary<Aday, List<string>> oyuncular, int adet)
            {
                for (; adet > 0; adet--)
                {
                    var uygun = Enumerable.Range(0, HucreSayisi)
                        .Where(h => oyuncular[hucreler[h]].Any(o => !kullanilan.Contains(o)))
                        .ToList();
                    if (uygun.Count == 0) break;
                    int enAz = uygun.Min(h => kapsama[h]);
                    var enAzlar = uygun.Where(h => kapsama[h] == enAz).ToList();
                    var hucre = enAzlar[_random.Next(enAzlar.Count)];
                    var oyuncu = RastgeleOyuncu(oyuncular[hucreler[hucre]], kullanilan)!;
                    kullanilan.Add(oyuncu);
                    deste.Add(oyuncu);
                    for (int h = 0; h < HucreSayisi; h++)
                    {
                        if (hucreler[h].Oyuncular.Contains(oyuncu)) kapsama[h]++;
                    }
                }
                return adet;
            }

            // Önce ünlüler, kalanı bilinenler; biri yetmezse eksik diğerinden tamamlanır (EkOyuncular gibi)
            int eksikUyan = DengeliEkle(unluler, EkUyanUnluSayisi);
            eksikUyan = DengeliEkle(bilinenler, EkUyanSayisi - EkUyanUnluSayisi + eksikUyan);
            if (DengeliEkle(unluler, eksikUyan) != 0) return null;

            // Hiçbir kutuya uymayan oyuncular: kabul edilen cevaplara (Oyuncular) bakılır, yeterince maça çıkmamış olsa da uyan sayılır
            bool Uymaz(string o) => !hucreler.Any(h => h.Oyuncular.Contains(o));
            if (!EkOyuncular(havuzUnlu.Where(Uymaz).ToList(), havuzBilinen.Where(Uymaz).ToList(), UymayanSayisi, UymayanUnluSayisi))
                return null;

            Karistir(deste);
            var eslesmeler = deste
                .Select(o => Enumerable.Range(0, HucreSayisi).Where(h => hucreler[h].Oyuncular.Contains(o)).ToArray())
                .ToList();

            return new BingoKarti(hucreler.Select(h => h.Kategori).ToList(), deste, eslesmeler);
        }

        private string? RastgeleOyuncu(List<string> adaylar, HashSet<string> kullanilan)
        {
            var bos = adaylar.Where(o => !kullanilan.Contains(o)).ToList();
            return bos.Count == 0 ? null : bos[_random.Next(bos.Count)];
        }

        // Kartın kategorileri: KartDagilimi kadar her tipten, kulüplerin en fazla MaxBasAltiKulup tanesi baş altı, kapsayan
        // çift yok. Kutular karışık sırayla doldurulur ki hep aynı tip (ör. kulüpler) önce seçilip diğerlerini daraltmasın.
        // Kapsayan çift yüzünden bir kutu doldurulamazsa null (yeni deneme).
        private List<Aday>? KutulariSec(Dictionary<KategoriTipi, List<Aday>> tipler, HashSet<(Aday, Aday)> kapsayanlar)
        {
            int basAltiSayisi = tipler[KategoriTipi.Kulup].Count(k => k.Kategori.BasAlti);
            int basAltiAdedi = _random.Next(Math.Min(MaxBasAltiKulup, basAltiSayisi) + 1);

            // Kutu istekleri: tip ve (kulüpte) baş altı olup olmadığı
            var istekler = new List<(KategoriTipi Tip, bool BasAlti)>();
            foreach (var (tip, adet) in KartDagilimi)
                for (int i = 0; i < adet; i++)
                    istekler.Add((tip, tip == KategoriTipi.Kulup && i < basAltiAdedi));
            Karistir(istekler);

            var secilen = new List<Aday>();
            foreach (var (tip, basAlti) in istekler)
            {
                var uygun = tipler[tip]
                    .Where(a => a.Kategori.BasAlti == basAlti && !secilen.Contains(a)
                                && secilen.All(s => !kapsayanlar.Contains((a, s))))
                    .ToList();
                if (uygun.Count == 0) return null;
                secilen.Add(uygun[_random.Next(uygun.Count)]);
            }
            return secilen;
        }

        private void Karistir<T>(List<T> liste)
        {
            for (int i = liste.Count - 1; i > 0; i--)
            {
                int j = _random.Next(i + 1);
                (liste[i], liste[j]) = (liste[j], liste[i]);
            }
        }
    }
}
