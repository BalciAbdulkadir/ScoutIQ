using System;
using System.Collections.Generic;
using System.Linq;
using ScoutIQ.API.Models;

namespace ScoutIQ.API.Oyunlar
{
    // 3x3 Izgara oyununun tahtasını seçer. Veritabanına dokunmaz: kulüpleri, kariyerleri ve oyuncu kademelerini
    // parametre olarak alır, böylece kurallar gerçek veri olmadan test edilebilir.
    //
    // 3 satır ve 3 sütun başlığı vardır; her hücrenin cevabı, satırdaki ve sütundaki başlığın ikisinde de oynamış bir oyuncudur.
    // Kolay: sadece büyük kulüpler. Orta: büyük ve baş altı kulüpler + çok bilinen milli takımlardan 1-2 tanesi.
    // Zor: büyük ve baş altı kulüpler + diğer milli takımlardan 1-2 tanesi. Kulübün kademesi veritabanından gelir (KulupKademeleri).
    // Hücrenin kademesi cevap sayısına göredir (2 Aralık 2026 kararı): en az KademeEsigi ünlü cevabı olan hücre ünlü,
    // en az KademeEsigi ünlü ya da bilinen cevabı olan hücre bilinen, diğerleri diğer hücredir. Kulüplerde sadece o
    // kulüpte en az KariyerGecmisi.MinSoruMaci maça çıkmış oyuncular sayılır. 9 hücrenin kademeleri modun dağılımına
    // tam uyar (ZorlukDagilimi): kolay 9 ünlü, orta 5 ünlü + 4 bilinen, zor 4 ünlü + 3 bilinen + 2 diğer hücre.
    // Tekrar kuralı (aynı modda, gün sayımı hedef tarihe göre): aynı hücre (iki başlığın sırasız çifti) HucreTekrarGunu
    // gün içinde tekrar gelmez, dünkü tahtayla en fazla MaxDunkuOrtakBaslik ortak başlık olur. Kurulamazsa önce
    // gün sayısı EsnekHucreTekrarGunu'ne iner, sonra hücre kuralı kalkar (dünkü tahta kuralı kalır, 3 Aralık 2026 kararı),
    // o da tutmazsa dünkü tahta kuralı da kalkar: tahtasız gün olmaz.
    // Milli takımlar hep aynı eksende olur: "Fransa x İspanya" gibi neredeyse çözümsüz hücre oluşmaz.
    // Yeni başlık türleri (2 Aralık 2026 kararı, IzgaraYeniBasliklarAcik ile açılır): Orta ve Zor'da milli takımın yanında
    // lig, kıta (Avrupa hariç), başarı ve 80 M€ üstü transfer de kulüp dışı başlık olabilir. Bir tahtada en fazla
    // MaxKulupDisiBaslik kulüp dışı başlık olur, hepsi aynı eksende durur; milli takım dışındaki türlerden en fazla 1'er tane.
    // Kapsayan çiftler (kulüp x kulübün ligi; kesişimi küçük başlığın sayılan oyuncularının yarısından fazlası olan çift)
    // aynı tahtaya konmaz. Kolay değişmez: sadece büyük kulüpler.
    // Oyun kuralları (oyuncu tekrarı yok, hücreye yerleştirme, süre) sunucuda, 011_izgara.sql ve 013_izgara_sure.sql'de.
    public class IzgaraSoruSecici
    {
        public const int Boyut = 3;

        // Her hücrede en az bu kadar doğru cevap olur
        public const int MinCevap = 3;

        // Hücrenin ünlü ya da bilinen sayılması için o kademeden (bilinende ünlü + bilinen) en az bu kadar cevap gerekir
        public const int KademeEsigi = 3;

        // Tekrar kuralı: aynı hücre bu kadar gün tekrar gelmez; kurulamazsa önce EsnekHucreTekrarGunu'ne iner
        public const int HucreTekrarGunu = 14;
        public const int EsnekHucreTekrarGunu = 7;

        // Dünkü tahtayla (aynı mod) en fazla bu kadar ortak başlık
        public const int MaxDunkuOrtakBaslik = 2;

        public const int MaxMilliTakim = 2;

        // Bir tahtada en fazla bu kadar kulüp dışı başlık (milli takım, lig, kıta, başarı, transfer)
        public const int MaxKulupDisiBaslik = 2;

        // Lig başlığında oyuncu, o ligde en az bu kadar lig maçı yaptıysa hücre kademesine girer
        public const int MinLigMaci = KariyerGecmisi.MinSoruMaci;

        // Izgara'da çıkan başarılar (basari_kategorileri anahtarları). Lig şampiyonlukları çıkmaz: kulüple neredeyse aynı küme.
        public static readonly IReadOnlyList<string> Basarilar = new[]
        {
            "sampiyonlar_ligi", "avrupa_ligi", "dunya_kupasi", "avrupa_sampiyonasi", "copa_america", "ballon_dor"
        };

        // Izgara'da çıkan kıtalar (ulke_kitalari.kita). Avrupa çıkmaz: oyuncuların çoğu Avrupalı, başlık bir şey sormaz.
        public static readonly IReadOnlyList<string> Kitalar = new[]
        {
            "Afrika", "Güney Amerika", "Kuzey ve Orta Amerika", "Asya ve Okyanusya"
        };

        // 80 M€ üstü transfer başlığı (054_izgara_yeni_basliklar.sql'deki eşikle aynı)
        public const string TransferAnahtari = "transfer_80m";
        public const long TransferEsigi = 80_000_000;
        public const string TransferIsmi = "80 M€ üstü transfer";

        // Yeni başlık türleri açık mı (Cloud Run ortam değişkeni IzgaraYeniBasliklarAcik, varsayılan kapalı)
        public static bool YeniBasliklarAcik(string? ayar) =>
            ayar != null && (ayar.Trim().Equals("true", StringComparison.OrdinalIgnoreCase) || ayar.Trim() == "1");

        // Başlık olabilecek kulüplerin ekranda görünen isimleri: Kesişim'in kulüpleri. Transfermarkt ID'si ile eşleştirilir.
        // Bir kulübün hangi modda başlık olabileceğini kademesi belirler (KulupKademeleri.IzgaradaCikar).
        public static readonly IReadOnlyDictionary<string, string> Kulupler = KesisimSoruSecici.Kulupler;

        // Orta seviyenin milli takımları. Zor seviye bunların dışındaki milli takımları kullanır.
        // Transfermarkt'taki milli takım ID'si -> ekranda görünen isim
        public static readonly IReadOnlyDictionary<string, string> OrtaMilliTakimlar = new Dictionary<string, string>
        {
            ["3375"] = "İspanya", ["3437"] = "Arjantin", ["3377"] = "Fransa", ["3299"] = "İngiltere",
            ["3439"] = "Brezilya", ["3575"] = "Fas", ["3300"] = "Portekiz", ["3382"] = "Belçika",
            ["3379"] = "Hollanda", ["6303"] = "Meksika", ["3816"] = "Kolombiya", ["3262"] = "Almanya",
            ["3556"] = "Hırvatistan", ["3384"] = "İsviçre", ["3376"] = "İtalya", ["3505"] = "ABD",
            ["3435"] = "Japonya", ["3499"] = "Senegal", ["3440"] = "Norveç", ["3449"] = "Uruguay",
        };

        public enum BaslikTipi { Kulup, Milli, Lig, Kita, Basari, Transfer }

        // KulupId: kulübün veritabanı ID'si (kulüp dışında null). TmId: kulüp ve milli takımda Transfermarkt ID'si, ligde
        // turnuva kimliği (GB1), kıtada kıta adı, başarıda basari_kategorileri anahtarı, transferde TransferAnahtari.
        // LogoUrl sadece uygulamaya taşınır. Lig: kulübün ligi (kulüp x kendi ligi çifti yasak).
        // Ulke: milli takımın Transfermarkt'taki İngilizce adı (dil anahtarı buradan bulunur).
        public record Baslik(BaslikTipi Tip, string? KulupId, string TmId, string Isim, string? LogoUrl = null, string? Lig = null,
            string? Ulke = null);

        // Kulüp ve milli takım dışındaki başlıklar, gece işinin okuduğu veriden kurulur (EkBasliklariKur).
        // Oyuncular: cevap olarak kabul edilenler; Oynayanlar: hücre kademesine girenler.
        public record EkBaslik(Baslik Baslik, HashSet<string> Oyuncular, HashSet<string> Oynayanlar);

        // Başlığın altında uygulamada görünen küçük açıklama
        public static string Aciklama(BaslikTipi tip) => tip switch
        {
            BaslikTipi.Kulup => "kulübünde oynadı",
            BaslikTipi.Milli => "milli takımında oynadı",
            BaslikTipi.Lig => "liginde oynadı",
            BaslikTipi.Kita => "uyruklu",
            BaslikTipi.Basari => "kazandı",
            _ => "bedelle transfer oldu"
        };

        // Başlığın adının dil anahtarlı hâli (Metinler). Altındaki küçük açıklamayı uygulama türünden (tip) yazar.
        public static Metin IsimMetni(Baslik b) => b.Tip switch
        {
            BaslikTipi.Kulup => Metinler.Kulup(b.TmId, b.Isim),
            BaslikTipi.Milli => Metinler.Ulke(b.Ulke ?? b.Isim),
            BaslikTipi.Lig => Metinler.Lig(b.TmId),
            BaslikTipi.Kita => Metinler.Kita(b.TmId),
            BaslikTipi.Basari => Metinler.Basari(b.TmId, b.Isim),
            _ => Metinler.Anahtar("category.transfer_over_80m")
        };

        // CevapSayilari, HucreKademeleri ve UnluCevapSayilari satır satır: hücre = satır * 3 + sütun.
        // UnluCevapSayilari sadece önizleme içindir (kademe hesabına giren ünlü cevaplar), tahtaya yazılmaz.
        public record Izgara(List<Baslik> Satirlar, List<Baslik> Sutunlar, int[] CevapSayilari, Kademe[] HucreKademeleri,
            int[] UnluCevapSayilari);

        // Aynı modun geçmiş bir tahtası: başlıkların anahtarları (Anahtar)
        public record Gecmis(DateTime Tarih, IReadOnlyList<string> Satirlar, IReadOnlyList<string> Sutunlar);

        // Tahtadaki başlığın tekrar kuralında kullanılan anahtarı: "kulup:141", "milli:3377"
        public static string Anahtar(Baslik baslik) => Anahtar(TipMetni(baslik.Tip), baslik.TmId);
        public static string Anahtar(string tip, string tmId) => $"{tip}:{tmId}";

        // soru_verisi'ndeki tip metni
        public static string TipMetni(BaslikTipi tip) => tip switch
        {
            BaslikTipi.Kulup => "kulup",
            BaslikTipi.Milli => "milli",
            BaslikTipi.Lig => "lig",
            BaslikTipi.Kita => "kita",
            BaslikTipi.Basari => "basari",
            _ => "transfer"
        };

        // Gece işinin okuduğu veriden kulüp dışı yeni başlıklar. Veri boşsa o tür hiç çıkmaz (ör. sezon tablosu boşken lig).
        //   ligler   : lig kodu -> (en az 1 lig maçı olanlar, en az MinLigMaci lig maçı olanlar)
        //   uyruklar : oyuncu -> uyruk; kitalar: uyruk -> kıta
        //   basarilar: anahtar -> (isim, kazananlar); sadece Basarilar listesindekiler kullanılır
        //   transferler: TransferEsigi'nden pahalı transferi olan oyuncular
        public static List<EkBaslik> EkBasliklariKur(
            IReadOnlyDictionary<string, (HashSet<string> Oyuncular, HashSet<string> Oynayanlar)> ligler,
            IReadOnlyDictionary<string, string> uyruklar, IReadOnlyDictionary<string, string> kitalar,
            IReadOnlyDictionary<string, (string Isim, HashSet<string> Oyuncular)> basarilar, HashSet<string> transferler)
        {
            var sonuc = new List<EkBaslik>();
            foreach (var (kod, isim) in BingoSoruSecici.Ligler)
            {
                if (ligler.TryGetValue(kod, out var lig) && lig.Oyuncular.Count > 0)
                    sonuc.Add(new(new Baslik(BaslikTipi.Lig, null, kod, isim, Logolar.Lig(kod)), lig.Oyuncular, lig.Oynayanlar));
            }

            foreach (var kita in Kitalar)
            {
                var oyuncular = uyruklar.Where(u => kitalar.TryGetValue(u.Value, out var k) && k == kita).Select(u => u.Key).ToHashSet();
                if (oyuncular.Count > 0) sonuc.Add(new(new Baslik(BaslikTipi.Kita, null, kita, kita), oyuncular, oyuncular));
            }

            foreach (var anahtar in Basarilar)
            {
                if (basarilar.TryGetValue(anahtar, out var b) && b.Oyuncular.Count > 0)
                    sonuc.Add(new(new Baslik(BaslikTipi.Basari, null, anahtar, b.Isim, Logolar.Basari(anahtar)), b.Oyuncular, b.Oyuncular));
            }

            if (transferler.Count > 0)
                sonuc.Add(new(new Baslik(BaslikTipi.Transfer, null, TransferAnahtari, TransferIsmi), transferler, transferler));

            return sonuc;
        }

        // Hücrenin kademesi, kademe hesabına giren cevaplarının sayısından
        public static Kademe HucreKademesi(int unluSayisi, int bilinenSayisi) =>
            unluSayisi >= KademeEsigi ? Kademe.Unlu
            : unluSayisi + bilinenSayisi >= KademeEsigi ? Kademe.Bilinen
            : Kademe.Diger;

        // Son Sec çağrısında tekrar kuralının ne kadar esnetildiği: 0 esnetilmedi, 1 gün sayısı EsnekHucreTekrarGunu'ne indi,
        // 2 hücre kuralı kalktı (dünkü tahta kuralı duruyor), 3 iki kural da kalktı. Geçmiş verilmediyse 0.
        public int EsnetmeAdimi { get; private set; }

        // Arama deneme üst sınırı: veri yetersizse aramayı sonsuza kadar sürdürmesin.
        // Gerçek veride zor tahtaların yaklaşık binde 3'ü dağılıma tam uyuyor; bu sınırla neredeyse her gün tahta bulunur.
        private const int MaxDeneme = 20000;

        // Başlık: cevap olarak kabul edilen bütün oyuncular ve kademe hesabına giren oyuncular (kulüpte yeterince maça çıkmış olanlar)
        private record Aday(Baslik Baslik, HashSet<string> Oyuncular, HashSet<string> Oynayanlar);

        private readonly Random _random;

        // Yasaklı ülkelerin milli takımı başlık olmaz (058). Yasaklı oyuncular gece işinde veriden zaten atılmıştır.
        private readonly YasakliIcerik _yasakli;

        // İki başlığın ortak oyuncu sayısı, kademesi ve kapsayan çift olup olmadığı; aramada tekrar tekrar sorulduğu için bir kez hesaplanır
        private readonly Dictionary<(int, int), (int Sayi, Kademe Kademe, int UnluSayisi, bool Kapsayan)> _hucreler = new();
        private List<Aday> _adaylar = new();
        private IReadOnlyDictionary<string, Kademe> _kademeler = new Dictionary<string, Kademe>();

        // Tekrar kuralının o anki aşaması: kullanılamayacak hücreler (aday indisleri, küçük önce) ve dünkü başlıklar
        private HashSet<(int, int)> _yasakHucreler = new();
        private HashSet<int> _dunkuBasliklar = new();

        public IzgaraSoruSecici(Random? random = null, YasakliIcerik? yasakli = null)
        {
            _random = random ?? new Random();
            _yasakli = yasakli ?? YasakliIcerik.Bos;
        }

        // Kurallara uyan bir tahta ya da bulunamazsa null.
        // hedefTarih: tahtanın yayınlanacağı gün; gecmis: aynı modun önceki tahtaları (tekrar kuralı). İkisi de yoksa kural yok.
        public Izgara? Sec(Zorluk zorluk, IEnumerable<Kulup> kulupler, IEnumerable<KariyerGecmisi> kariyer,
            IEnumerable<MilliTakimKariyeri> milliKariyer, IReadOnlyDictionary<string, Kademe> kademeler,
            DateTime? hedefTarih = null, IEnumerable<Gecmis>? gecmis = null, IEnumerable<EkBaslik>? ekBasliklar = null)
        {
            var kayitlar = kariyer.ToList();
            var kulupOyunculari = kayitlar.GroupBy(k => k.KulupId).ToDictionary(g => g.Key, g => g.Select(k => k.OyuncuId).ToHashSet());
            var kulupOynayanlari = kayitlar.Where(k => k.SoruyaUygun).GroupBy(k => k.KulupId)
                .ToDictionary(g => g.Key, g => g.Select(k => k.OyuncuId).ToHashSet());

            // Sıralı tutulur ki aynı tohumla (seed) aynı tahta çıksın
            var kulupAdaylari = kulupler
                .Where(k => Kulupler.ContainsKey(k.TransfermarktId) && kulupOyunculari.ContainsKey(k.Id))
                .Where(k => KulupKademeleri.IzgaradaCikar(k.Kademe, zorluk))
                .OrderBy(k => k.TransfermarktId, StringComparer.Ordinal)
                .Select(k => new Aday(
                    new Baslik(BaslikTipi.Kulup, k.Id, k.TransfermarktId, Kulupler[k.TransfermarktId], k.LogoUrl, k.Lig),
                    kulupOyunculari[k.Id],
                    kulupOynayanlari.GetValueOrDefault(k.Id, new HashSet<string>())))
                .ToList();

            // Milli takım kariyerinde sadece maça çıkılan takımlar vardır
            var milliAdaylari = zorluk == Zorluk.Kolay
                ? new List<Aday>()
                : milliKariyer
                    .GroupBy(m => m.MilliTakimTmId)
                    .Where(g => (zorluk == Zorluk.Orta) == OrtaMilliTakimlar.ContainsKey(g.Key))
                    .Where(g => !_yasakli.UlkeYasakli(g.First().MilliTakimIsim))
                    .OrderBy(g => g.Key, StringComparer.Ordinal)
                    .Select(g =>
                    {
                        var oyuncular = g.Select(m => m.OyuncuId).ToHashSet();
                        var isim = OrtaMilliTakimlar.TryGetValue(g.Key, out var turkce) ? turkce : g.First().MilliTakimIsim;
                        var bayrak = Logolar.Bayrak(g.First().MilliTakimIsim);
                        return new Aday(new Baslik(BaslikTipi.Milli, null, g.Key, isim, bayrak, Ulke: g.First().MilliTakimIsim), oyuncular, oyuncular);
                    })
                    .ToList();

            // Yeni başlık türleri sadece orta ve zorda; tür ve kimliğe göre sıralı (aynı tohumla aynı tahta)
            var ekAdaylari = zorluk == Zorluk.Kolay || ekBasliklar == null
                ? new List<Aday>()
                : ekBasliklar
                    .Where(e => e.Baslik.Tip is not (BaslikTipi.Kulup or BaslikTipi.Milli))
                    .OrderBy(e => e.Baslik.Tip).ThenBy(e => e.Baslik.TmId, StringComparer.Ordinal)
                    .Select(e => new Aday(e.Baslik, e.Oyuncular, e.Oynayanlar))
                    .ToList();

            _adaylar = kulupAdaylari.Concat(milliAdaylari).Concat(ekAdaylari).ToList();
            _kademeler = kademeler;
            _hucreler.Clear();

            var kulupIndisleri = Enumerable.Range(0, kulupAdaylari.Count).ToList();
            var kulupDisiIndisler = Enumerable.Range(kulupAdaylari.Count, milliAdaylari.Count + ekAdaylari.Count).ToList();
            var hedef = ZorlukDagilimi.Dagit(zorluk, Boyut * Boyut);
            // Bütün hücreler ünlü olacaksa (kolay) sütun adayları baştan süzülür: rastgele arama boşa dönmesin
            bool sadeceUnlu = hedef.Where(h => h.Value > 0).All(h => h.Key == Kademe.Unlu);

            var gecmisListe = hedefTarih == null ? new List<Gecmis>() : (gecmis ?? Enumerable.Empty<Gecmis>()).ToList();
            // Aşamalar (hücre tekrar günü, dünkü tahta kuralı): tam kural, gün sayısı inmiş, hücre kuralı yok, kural yok.
            // Geçmiş yoksa sadece son aşama.
            var asamalar = gecmisListe.Count == 0
                ? new[] { (0, false) }
                : new[] { (HucreTekrarGunu, true), (EsnekHucreTekrarGunu, true), (0, true), (0, false) };

            for (int a = 0; a < asamalar.Length; a++)
            {
                TekrarKurallariniKur(asamalar[a].Item1, asamalar[a].Item2, hedefTarih ?? default, gecmisListe);
                for (int deneme = 0; deneme < MaxDeneme; deneme++)
                {
                    // Kolayda kulüp dışı başlık yok; orta ve zorda 1 ya da 2
                    int kulupDisiSayisi = zorluk == Zorluk.Kolay ? 0 : _random.Next(1, MaxKulupDisiBaslik + 1);
                    var izgara = Dene(kulupIndisleri, kulupDisiIndisler, kulupDisiSayisi, hedef, sadeceUnlu);
                    if (izgara != null)
                    {
                        EsnetmeAdimi = gecmisListe.Count == 0 ? 0 : a;
                        return izgara;
                    }
                }
            }

            return null;
        }

        // Son hucreGunu günün tahtalarındaki hücreler yasak (0: hücre kuralı yok); dunku ise dünkü tahtanın başlıkları sayılır.
        private void TekrarKurallariniKur(int hucreGunu, bool dunku, DateTime hedefTarih, List<Gecmis> gecmis)
        {
            _yasakHucreler = new HashSet<(int, int)>();
            _dunkuBasliklar = new HashSet<int>();
            if (hucreGunu == 0 && !dunku) return;

            var indisler = new Dictionary<string, int>();
            for (int i = 0; i < _adaylar.Count; i++)
                indisler[Anahtar(_adaylar[i].Baslik)] = i;

            foreach (var g in gecmis)
            {
                int fark = (hedefTarih.Date - g.Tarih.Date).Days;
                if (fark < 1) continue;

                if (fark < hucreGunu)
                {
                    foreach (var s in g.Satirlar)
                    {
                        foreach (var t in g.Sutunlar)
                        {
                            if (indisler.TryGetValue(s, out var x) && indisler.TryGetValue(t, out var y))
                                _yasakHucreler.Add(x < y ? (x, y) : (y, x));
                        }
                    }
                }

                if (dunku && fark == 1)
                {
                    foreach (var b in g.Satirlar.Concat(g.Sutunlar))
                        if (indisler.TryGetValue(b, out var i)) _dunkuBasliklar.Add(i);
                }
            }
        }

        private bool Yasak(int a, int b) => _yasakHucreler.Contains(a < b ? (a, b) : (b, a));

        // Rastgele 3 kulüp satıra konur; sütunlar, üç satırla da yeterli ortak oyuncusu olan başlıklardan seçilir.
        // Kulüp dışı başlıklar sütunlara konur, sonra eksenler rastgele yer değiştirir. Hücre kademeleri hedefe uymazsa null.
        private Izgara? Dene(List<int> kulupler, List<int> kulupDisi, int kulupDisiSayisi, Dictionary<Kademe, int> hedef, bool sadeceUnlu)
        {
            if (kulupler.Count < 2 * Boyut - kulupDisiSayisi || kulupDisi.Count < kulupDisiSayisi) return null;

            var satirlar = RastgeleSec(kulupler, Boyut);
            if (satirlar.Count(_dunkuBasliklar.Contains) > MaxDunkuOrtakBaslik) return null;

            bool Uygun(int aday) => satirlar.All(s =>
            {
                var hucre = Hucre(s, aday);
                return hucre.Sayi >= MinCevap && (!sadeceUnlu || hucre.Kademe == Kademe.Unlu) && !hucre.Kapsayan && !Yasak(s, aday);
            });

            var kulupAdaylar = kulupler.Where(k => !satirlar.Contains(k)).Where(Uygun).ToList();
            if (kulupAdaylar.Count < Boyut - kulupDisiSayisi) return null;
            var kulupDisiSecilen = KulupDisiSec(kulupDisi.Where(Uygun).ToList(), kulupDisiSayisi);
            if (kulupDisiSecilen == null) return null;

            var sutunlar = RastgeleSec(kulupAdaylar, Boyut - kulupDisiSayisi).Concat(kulupDisiSecilen).ToList();
            if (satirlar.Concat(sutunlar).Count(_dunkuBasliklar.Contains) > MaxDunkuOrtakBaslik) return null;

            var kademeSayilari = new Dictionary<Kademe, int>();
            foreach (var s in satirlar)
            {
                foreach (var t in sutunlar)
                {
                    var kademe = Hucre(s, t).Kademe;
                    kademeSayilari[kademe] = kademeSayilari.GetValueOrDefault(kademe) + 1;
                }
            }
            if (!hedef.Where(h => h.Value > 0).OrderBy(h => h.Key).SequenceEqual(kademeSayilari.OrderBy(k => k.Key))) return null;

            Karistir(sutunlar);
            if (_random.Next(2) == 0)
            {
                (satirlar, sutunlar) = (sutunlar, satirlar);
            }

            var cevapSayilari = new int[Boyut * Boyut];
            var hucreKademeleri = new Kademe[Boyut * Boyut];
            var unluSayilari = new int[Boyut * Boyut];
            for (int s = 0; s < Boyut; s++)
            {
                for (int t = 0; t < Boyut; t++)
                {
                    var hucre = Hucre(satirlar[s], sutunlar[t]);
                    cevapSayilari[s * Boyut + t] = hucre.Sayi;
                    hucreKademeleri[s * Boyut + t] = hucre.Kademe;
                    unluSayilari[s * Boyut + t] = hucre.UnluSayisi;
                }
            }

            return new Izgara(
                satirlar.Select(i => _adaylar[i].Baslik).ToList(),
                sutunlar.Select(i => _adaylar[i].Baslik).ToList(),
                cevapSayilari,
                hucreKademeleri,
                unluSayilari);
        }

        // Kulüp dışı başlıklar: her seferinde önce tür rastgele seçilir (kotası dolmamış türlerden), sonra o türden bir başlık.
        // Böylece sayıca çok olan milli takımlar yeni türleri ezmez. Milli takım en fazla MaxMilliTakim, diğer türler 1'er.
        private List<int>? KulupDisiSec(List<int> adaylar, int adet)
        {
            var secilen = new List<int>();
            for (int i = 0; i < adet; i++)
            {
                var turler = adaylar
                    .Where(a => !secilen.Contains(a))
                    .GroupBy(a => _adaylar[a].Baslik.Tip)
                    .Where(g => secilen.Count(x => _adaylar[x].Baslik.Tip == g.Key) < (g.Key == BaslikTipi.Milli ? MaxMilliTakim : 1))
                    .OrderBy(g => g.Key)
                    .ToList();
                if (turler.Count == 0) return null;

                var tur = turler[_random.Next(turler.Count)].ToList();
                secilen.Add(tur[_random.Next(tur.Count)]);
            }
            return secilen;
        }

        private (int Sayi, Kademe Kademe, int UnluSayisi, bool Kapsayan) Hucre(int a, int b)
        {
            var anahtar = a < b ? (a, b) : (b, a);
            if (_hucreler.TryGetValue(anahtar, out var hucre)) return hucre;

            var (x, y) = (_adaylar[a], _adaylar[b]);
            var (kucuk, buyuk) = x.Oyuncular.Count <= y.Oyuncular.Count ? (x.Oyuncular, y.Oyuncular) : (y.Oyuncular, x.Oyuncular);
            int sayi = kucuk.Count(buyuk.Contains);

            int unlu = 0, bilinen = 0;
            foreach (var id in x.Oynayanlar.Where(y.Oynayanlar.Contains))
            {
                if (!_kademeler.TryGetValue(id, out var k)) continue;
                if (k == Kademe.Unlu) unlu++;
                else if (k == Kademe.Bilinen) bilinen++;
            }

            return _hucreler[anahtar] = (sayi, HucreKademesi(unlu, bilinen), unlu, Kapsayan(x, y));
        }

        private static bool YeniTip(BaslikTipi tip) => tip is not (BaslikTipi.Kulup or BaslikTipi.Milli);

        // Cevap kümesi neredeyse aynı olan çift aynı tahtaya konmaz (sadece yeni başlık türlerinde; kulüp ve milli takım
        // çiftleri bugünkü gibi): kulüp x kulübün ligi, ya da kesişimi küçük başlığın sayılan oyuncularının yarısından fazlası.
        private static bool Kapsayan(Aday x, Aday y)
        {
            if (!YeniTip(x.Baslik.Tip) && !YeniTip(y.Baslik.Tip)) return false;
            if (KulupVeLigi(x.Baslik, y.Baslik) || KulupVeLigi(y.Baslik, x.Baslik)) return true;

            var (kucuk, buyuk) = x.Oynayanlar.Count <= y.Oynayanlar.Count ? (x.Oynayanlar, y.Oynayanlar) : (y.Oynayanlar, x.Oynayanlar);
            if (kucuk.Count == 0) return false;
            return 2 * kucuk.Count(buyuk.Contains) > kucuk.Count;
        }

        private static bool KulupVeLigi(Baslik kulup, Baslik lig) =>
            kulup.Tip == BaslikTipi.Kulup && lig.Tip == BaslikTipi.Lig && kulup.Lig == lig.TmId;

        // Uygulama başlıkları gösterir; cevap sayıları sunucuda, oyuncu birden fazla boş hücreye uyuyorsa
        // hangisine yerleşeceğini seçmek için kullanılır. Cevapların kendisi tahtada yoktur.
        public static object SoruVerisi(Izgara izgara)
        {
            object Baslik(Baslik b) => new
            {
                tip = TipMetni(b.Tip),
                id = b.KulupId,
                tm_id = b.TmId,
                // isim ve aciklama eski sürümler için Türkçedir; yeni sürüm isim_metni'ni ve tip'i okur
                isim = b.Isim,
                isim_metni = IsimMetni(b),
                logo = b.LogoUrl,
                aciklama = Aciklama(b.Tip)
            };

            return new
            {
                satirlar = izgara.Satirlar.Select(Baslik).ToList(),
                sutunlar = izgara.Sutunlar.Select(Baslik).ToList(),
                cevap_sayilari = izgara.CevapSayilari,
                hucre_kademeleri = izgara.HucreKademeleri.Select(ZorlukDagilimi.Metin).ToList()
            };
        }

        // gunluk_oyunlar'dan okunan geçmiş tahta
        public static Gecmis GecmisCoz(DateTime tarih, IzgaraTahtaKaydi tahta) => new(
            tarih,
            tahta.Satirlar.Select(b => Anahtar(b.Tip, b.TmId)).ToList(),
            tahta.Sutunlar.Select(b => Anahtar(b.Tip, b.TmId)).ToList());

        private List<T> RastgeleSec<T>(List<T> liste, int adet)
        {
            var kopya = liste.ToList();
            Karistir(kopya);
            return kopya.Take(adet).ToList();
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
