using System;
using System.Collections.Generic;
using System.Linq;

namespace ScoutIQ.API.Oyunlar
{
    // Günün Bingo kartını ve oyuncu destesini seçer. Bingo'nun zorluk modu yoktur, günde tek kart vardır.
    // Veritabanına dokunmaz: kategorileri (her biri kendisine uyan oyuncularla) ve oyuncu kademelerini parametre olarak alır,
    // böylece kurallar gerçek veri olmadan test edilebilir.
    //
    // Kart 4 satır, 3 sütundur (12 kutu): 4 kulüp, 3 ülke kutusu, 2 lig ve 3 başarı kutusu. Ülke kutuları milli takımdır;
    // yeni kategoriler açıkken (BingoYeniKategorilerAcik, 2 Aralık 2026 kararı) biri kıtadır ("Afrika"; Avrupa yok, uygun
    // kıta yoksa milli takım) ve başarı kutularının biri "80 M€+ transfer" olabilir. Deste 32 oyuncudur;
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

        // Kita ve Transfer 2 Aralık 2026 kararıyla geldi (Bingo-2); BingoYeniKategorilerAcik açıkken kullanılır.
        public enum KategoriTipi { Kulup, Milli, Lig, Basari, Kita, Transfer }

        // Karttaki kutu grupları ve sayıları, toplamı HucreSayisi. Milli grubu ülke kutularıdır (milli takım ya da kıta),
        // Basari grubu başarı kutularıdır (başarı ya da 80 M€+ transfer); Grup'a bakınız. Yeni kategoriler kapalıyken
        // gruplar sadece kendi tiplerinden oluşur: 4 kulüp, 3 milli takım, 2 lig, 3 başarı.
        public static readonly IReadOnlyDictionary<KategoriTipi, int> KartDagilimi = new Dictionary<KategoriTipi, int>
        {
            [KategoriTipi.Kulup] = 4,
            [KategoriTipi.Milli] = 3,
            [KategoriTipi.Lig] = 2,
            [KategoriTipi.Basari] = 3,
        };

        // Kategorinin kart grubu: kıta ülke kutusudur (Milli), transfer başarı kutusudur (Basari)
        public static KategoriTipi Grup(KategoriTipi tip) => tip switch
        {
            KategoriTipi.Kita => KategoriTipi.Milli,
            KategoriTipi.Transfer => KategoriTipi.Basari,
            _ => tip
        };

        // Yeni kategoriler açıkken ülke kutularının biri kıtadır (uygun kıta yoksa milli takım), başarı kutularının en
        // fazla biri transferdir
        public const int MaxKita = 1;
        public const int MaxTransfer = 1;

        // Kıta kategorileri (ulke_kitalari.kita, 054). Avrupa kullanılmaz: oyuncuların çoğu Avrupalı, kutu bir şey sormaz.
        public static readonly IReadOnlyList<string> Kitalar = IzgaraSoruSecici.Kitalar;

        // 80 M€+ transfer kategorisi: bedeli en az TransferEsigi olan transferi olan oyuncular (Izgara'nın eşiğiyle aynı)
        public const string TransferAnahtari = IzgaraSoruSecici.TransferAnahtari;
        public const long TransferEsigi = IzgaraSoruSecici.TransferEsigi;
        public const string TransferIsmi = "80 M€+";

        // Kutuda ismin altında yazan açıklama; soru verisine yazılır, uygulama yeni bir türü güncelleme istemeden gösterir
        public static string Aciklama(KategoriTipi tip) => tip switch
        {
            KategoriTipi.Kulup => "kulübünde oynadı",
            KategoriTipi.Milli => "milli takımında oynadı",
            KategoriTipi.Lig => "liginde oynadı",
            KategoriTipi.Basari => "kazandı",
            KategoriTipi.Kita => "uyruklu",
            _ => "bedelle transfer oldu"
        };

        // soru_verisi'ndeki tip metni
        public static string TipMetni(KategoriTipi tip) => tip switch
        {
            KategoriTipi.Kulup => "kulup",
            KategoriTipi.Milli => "milli",
            KategoriTipi.Lig => "lig",
            KategoriTipi.Basari => "basari",
            KategoriTipi.Kita => "kita",
            _ => "transfer"
        };

        // Soru verisindeki bir kutu (020_bingo.sql biçimi). aciklama 2 Aralık 2026'da eklendi: eski uygulama bilmediği alanı
        // yok sayar, yenisi kutunun altına yazar. Kapsama kuralının alanları (Lig, Kita) yazılmaz.
        public static object HucreVerisi(Kategori h) => new
        {
            tip = TipMetni(h.Tip),
            anahtar = h.Anahtar,
            // isim ve aciklama eski sürümler için Türkçedir; yeni sürüm isim_metni'ni ve tip'i okur
            isim = h.Isim,
            isim_metni = IsimMetni(h),
            id = h.KulupId,
            logo = h.LogoUrl,
            aciklama = Aciklama(h.Tip)
        };

        // Kutunun adının dil anahtarlı hâli (Metinler). Altındaki küçük açıklamayı uygulama türünden (tip) yazar.
        public static Metin IsimMetni(Kategori k) => k.Tip switch
        {
            KategoriTipi.Kulup => Metinler.Kulup(k.Anahtar, k.Isim),
            KategoriTipi.Milli => Metinler.Ulke(k.Ulke ?? k.Isim),
            KategoriTipi.Lig => Metinler.Lig(k.Anahtar),
            KategoriTipi.Kita => Metinler.Kita(k.Anahtar),
            KategoriTipi.Basari => Metinler.Basari(k.Anahtar, k.Isim),
            _ => Metinler.Anahtar("category.transfer_over_80m_short")
        };

        // Yeni kategoriler (kıta, transfer) açık mı (Cloud Run ortam değişkeni BingoYeniKategorilerAcik, varsayılan kapalı).
        // Eski uygulama tanımadığı türü başarı sayıp "kazandı" yazar: yeni sürüm yayınlanıp en düşük sürüm yükseltilince açılır.
        public static bool YeniKategorilerAcik(string? ayar) => IzgaraSoruSecici.YeniBasliklarAcik(ayar);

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
        // Kita: sadece milli takımda, ülkenin kıtası (ulke_kitalari); kapsama kuralında kullanılır, uygulamaya taşınmaz.
        // Ulke: sadece milli takımda, Transfermarkt'taki İngilizce ad (dil anahtarı buradan bulunur).
        // Kıtada Anahtar ve Isim kıta adıdır ("Afrika"), transferde TransferAnahtari ve TransferIsmi.
        public record Kategori(KategoriTipi Tip, string Anahtar, string Isim, string? KulupId = null, string? LogoUrl = null,
            bool BasAlti = false, string? Lig = null, string? Kita = null, string? Ulke = null);

        // Kategorinin bağlı olduğu kıta: kıtada kendisi, milli takımda ülkenin kıtası; diğerlerinde null
        public static string? KategoriKitasi(Kategori k) => k.Tip switch
        {
            KategoriTipi.Kita => k.Anahtar,
            KategoriTipi.Milli => k.Kita,
            _ => null
        };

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

        // Kıta ve transfer kategorileri kullanılır mı (BingoYeniKategorilerAcik). Kapalıyken bu tipteki adaylar yok sayılır,
        // kart bugünkü dağılımla kurulur.
        private readonly bool _yeniKategoriler;

        public BingoSoruSecici(Random? random = null, bool yeniKategoriler = false)
        {
            _random = random ?? new Random();
            _yeniKategoriler = yeniKategoriler;
        }

        private static bool YeniTip(KategoriTipi tip) => tip is KategoriTipi.Kita or KategoriTipi.Transfer;

        // Kurallara uyan bir kart ya da bulunamazsa null.
        // ekBilinenler: desteye ek oyuncu olarak girebilen bilinen oyuncular (bilinirlik sırası EkOyuncuSiraSiniri içinde olanlar).
        public BingoKarti? Sec(IEnumerable<Aday> adayListesi, IReadOnlyDictionary<string, Kademe> kademeler,
            IReadOnlySet<string> ekBilinenler)
        {
            bool Unlu(string o) => kademeler.TryGetValue(o, out var k) && k == Kademe.Unlu;
            bool EkBilinen(string o) => ekBilinenler.Contains(o) && kademeler.TryGetValue(o, out var k) && k == Kademe.Bilinen;

            // Sıralı tutulur ki aynı tohumla (seed) aynı kart çıksın. Ünlü oyuncusu olmayan kategori kullanılamaz.
            var adaylar = adayListesi
                .Where(a => a.Oynayanlar.Any(Unlu) && (_yeniKategoriler || !YeniTip(a.Kategori.Tip)))
                .OrderBy(a => a.Kategori.Tip).ThenBy(a => a.Kategori.Anahtar, StringComparer.Ordinal)
                .ToList();
            var tipler = Enum.GetValues<KategoriTipi>().ToDictionary(t => t, t => adaylar.Where(a => a.Kategori.Tip == t).ToList());
            // Grubun dolabileceği kutu sayısı: kıta ve transferden en fazla MaxKita / MaxTransfer sayılır
            int Kapasite(KategoriTipi grup) => grup switch
            {
                KategoriTipi.Milli => tipler[KategoriTipi.Milli].Count + Math.Min(MaxKita, tipler[KategoriTipi.Kita].Count),
                KategoriTipi.Basari => tipler[KategoriTipi.Basari].Count + Math.Min(MaxTransfer, tipler[KategoriTipi.Transfer].Count),
                _ => tipler[grup].Count
            };
            if (KartDagilimi.Any(k => Kapasite(k.Key) < k.Value)) return null;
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
        // Bingo-2: milli takım ve kendi kıtası da birbirini kapsar.
        public static bool Kapsayan(Kategori x, Kategori y, IReadOnlySet<string> xHavuzu, IReadOnlySet<string> yHavuzu)
        {
            if (x.Tip != y.Tip)
            {
                var lig = KategoriLigi(x);
                if (lig != null && lig == KategoriLigi(y)) return true;
                var kita = KategoriKitasi(x);
                if (kita != null && kita == KategoriKitasi(y)) return true;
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

        // Kartın kategorileri: KartDagilimi kadar her gruptan, kulüplerin en fazla MaxBasAltiKulup tanesi baş altı, kapsayan
        // çift yok. Kutular karışık sırayla doldurulur ki hep aynı tip (ör. kulüpler) önce seçilip diğerlerini daraltmasın.
        // Yeni kategoriler açıkken ülke kutularının biri kıta kutusudur: uygun kıta yoksa (hiç yoksa ya da hepsi seçilenlerle
        // çakışıyorsa) milli takımla doldurulur. Başarı kutuları başarı ya da transferden seçilir, en fazla MaxTransfer transfer.
        // Kapsayan çift yüzünden bir kutu doldurulamazsa null (yeni deneme).
        private List<Aday>? KutulariSec(Dictionary<KategoriTipi, List<Aday>> tipler, HashSet<(Aday, Aday)> kapsayanlar)
        {
            int basAltiSayisi = tipler[KategoriTipi.Kulup].Count(k => k.Kategori.BasAlti);
            int basAltiAdedi = _random.Next(Math.Min(MaxBasAltiKulup, basAltiSayisi) + 1);
            bool kitaVar = tipler[KategoriTipi.Kita].Count > 0;

            // Kutu istekleri: istenen tip ve (kulüpte) baş altı olup olmadığı
            var istekler = new List<(KategoriTipi Tip, bool BasAlti)>();
            foreach (var (grup, adet) in KartDagilimi)
                for (int i = 0; i < adet; i++)
                {
                    var tip = grup == KategoriTipi.Milli && kitaVar && i < MaxKita ? KategoriTipi.Kita : grup;
                    istekler.Add((tip, grup == KategoriTipi.Kulup && i < basAltiAdedi));
                }
            Karistir(istekler);

            var secilen = new List<Aday>();
            bool Uygun(Aday a, bool basAlti) => a.Kategori.BasAlti == basAlti && !secilen.Contains(a)
                                                && secilen.All(s => !kapsayanlar.Contains((a, s)));
            foreach (var (tip, basAlti) in istekler)
            {
                IEnumerable<Aday> adaylar = tipler[tip];
                // Başarı kutusu: transfer de olabilir (en fazla MaxTransfer)
                if (tip == KategoriTipi.Basari && secilen.Count(s => s.Kategori.Tip == KategoriTipi.Transfer) < MaxTransfer)
                    adaylar = adaylar.Concat(tipler[KategoriTipi.Transfer]);
                var uygun = adaylar.Where(a => Uygun(a, basAlti)).ToList();
                // Kıta kutusu: uygun kıta yoksa milli takım
                if (uygun.Count == 0 && tip == KategoriTipi.Kita)
                    uygun = tipler[KategoriTipi.Milli].Where(a => Uygun(a, basAlti)).ToList();
                if (uygun.Count == 0) return null;
                secilen.Add(uygun[_random.Next(uygun.Count)]);
            }
            return secilen;
        }

        // Kıta ve transfer kategorileri, gece işinin okuduğu veriden. Kıtada oyuncunun uyruğu o kıtadaysa uyar; transferde
        // bedeli en az TransferEsigi olan transferi varsa. İkisinde de uyan her oyuncu desteye girebilir. Oyuncusu
        // olmayan kategori çıkmaz.
        //   uyruklar: oyuncu -> uyruk; kitalar: uyruk -> kıta (ulke_kitalari); transferler: eşikten pahalı transferi olanlar
        public static List<Aday> YeniKategoriAdaylari(IReadOnlyDictionary<string, string> uyruklar,
            IReadOnlyDictionary<string, string> kitalar, IReadOnlySet<string> transferler)
        {
            var sonuc = new List<Aday>();
            foreach (var kita in Kitalar)
            {
                var oyuncular = uyruklar.Where(u => kitalar.TryGetValue(u.Value, out var k) && k == kita).Select(u => u.Key).ToHashSet();
                if (oyuncular.Count > 0) sonuc.Add(new(new Kategori(KategoriTipi.Kita, kita, kita), oyuncular, oyuncular));
            }
            if (transferler.Count > 0)
            {
                var oyuncular = transferler.ToHashSet();
                sonuc.Add(new(new Kategori(KategoriTipi.Transfer, TransferAnahtari, TransferIsmi), oyuncular, oyuncular));
            }
            return sonuc;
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
