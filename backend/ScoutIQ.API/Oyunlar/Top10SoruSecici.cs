using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using ScoutIQ.API.Models;

namespace ScoutIQ.API.Oyunlar
{
    // Top 10 oyununun (Mod 5) günlük sorusunu seçer. Veritabanına dokunmaz: transferleri, oyuncuları, Ballon d'Or
    // sıralamalarını, bilinirlik sıralarını ve önceki günlerin sorularını parametre olarak alır, böylece kurallar gerçek
    // veri olmadan test edilebilir. Kurallar: CLAUDE.md Mod 5 (1 Aralık 2026 kararı: Top 10'u kolaylaştırma).
    //
    // Soru = şablon + değişken. Şablonlar:
    //   Transfer ekseni: T1 büyük kulübün en pahalı 10 transferi, T2 büyük kulübün en pahalı 10 satışı, T3 ligin en pahalı
    //   10 transferi, T4 en pahalı 10 [ülke]li oyuncu (T4Ulkeleri, 13 büyük futbol ülkesi), T5 sezonun en pahalı 10 transferi.
    //   Ballon d'Or ekseni: B1 bir yılın Ballon d'Or sıralamasında ilk 10.
    //   (Eski T6 iki kulüp arası ve T7 en çok kulüp değiştiren şablonları 1 Aralık 2026'da kaldırıldı.)
    // Üretim kuralları:
    //   - En az 10 farklı oyuncu olmalı; bir oyuncu listede bir kez yer alır (en yüksek kaydıyla).
    //   - 10. ve 11. oyuncunun değeri eşitse soru üretilmez. İlk 10'daki eşitlikte transferlerde eski tarihli üstte.
    //   - İlk 10'un en az MinUnluSayisi'i ünlü olmalı; kalanlar bilinirlik sırasında ilk MaxBilinenSirasi'ndaki bilinen
    //     oyuncular olmalı. Bunun dışında (diğer kademe, havuz dışı ya da sırası uzak bilinen) en fazla
    //     MaxBilinmeyenSayisi oyuncu olabilir (3 Aralık 2026 kararı: 6 ünlü, ilk 2000, en fazla 1 bilinmeyen).
    //   - Transferlerde sadece bonservisli (bedelli) transferler sayılır, kiralık ve bedelsiz sayılmaz.
    //     Veri BaslangicYili'ndan itibaren güvenilir olduğu için bu tarihten önceki transferler sayılmaz ve başlıkta yazar.
    //   - Aynı şablon + değişken TekrarGunu gün içinde tekrar sorulmaz.
    //   - Çeşitlilik: dünkü şablon bugün sorulmaz; aynı kulüp / lig / ülke SonKonuGunu gün içinde tekrar sorulmaz. Bu süzgeç
    //     bütün geçerli soruları elerse uygulanmaz.
    // Seçim: geçerli sorusu olan şablonlardan biri SablonAgirliklari'na göre ağırlıklı rastgele seçilir; şablonun geçerli
    // soruları kolaylık skoruna göre sıralanır (ilk 10'un bilinirlik sıralarının ortalaması, küçük = kolay) ve kolay
    // yarısından biri rastgele seçilir.
    // Esnetme: geçerli soru yoksa kurallar sırayla esnetilir (önce tekrar süresi 90 gün, sonra eski "6 ünlü ya da bilinen"
    // kuralı). Yine de yoksa null döner, boş ya da kurala uymayan soru üretilmez.
    // Bütün günler hedef tarihe (sorunun yayınlanacağı güne) göre sayılır.
    public class Top10SoruSecici
    {
        public const int ListeBoyu = 10;
        public const int MinUnluSayisi = 6;
        public const int MaxBilinenSirasi = 2000;
        public const int MaxBilinmeyenSayisi = 1;
        public const int TekrarGunu = 180;
        public const int SonKonuGunu = 7;
        public const int BaslangicYili = 2000;

        // Esnetme adımlarının eşikleri
        public const int EsnekTekrarGunu = 90;
        public const int EskiMinTaninanSayisi = 6;

        // Kolaylık skorunda bilinirlik sırası olmayan oyuncunun sayıldığı sıra
        public const int SirasizOyuncuSirasi = 5000;

        public const string TransferEkseni = "transfer";
        // Ödül ekseni (Ballon d'Or). 2 Aralık 2026'ya kadar 'ballon_dor' diye yazıldı; okunurken 'odul' sayılır (Top10Banka.Eksen).
        public const string BallonDorEkseni = "odul";
        public const string EskiBallonDorEkseni = "ballon_dor";

        // Şablonların seçilme ağırlıkları. Sıra sabittir: aynı tohumla aynı şablon seçilir.
        public static readonly IReadOnlyList<(string Sablon, int Agirlik)> SablonAgirliklari = new[]
        {
            ("T1", 30), ("B1", 20), ("T3", 15), ("T5", 15), ("T4", 10), ("T2", 10),
        };

        // Değer ipucu: değeri sayı olan şablonlarda (transfer bedeli) her satırın değeri baştan uygulamada görünür.
        // Ballon d'Or'da gösterilmez: puan sıralamayı ele verir, ipucu olmaz (1 Aralık 2026 kararı).
        // Yeni şablon eklenince buraya da yazılır; listede olmayan şablonda değer gösterilmez.
        public static readonly IReadOnlyDictionary<string, bool> DegerIpucu = new Dictionary<string, bool>
        {
            ["T1"] = true, ["T2"] = true, ["T3"] = true, ["T4"] = true, ["T5"] = true, ["B1"] = false,
        };

        public static bool DegerIpucuVar(string sablon) => DegerIpucu.TryGetValue(sablon, out var var) && var;

        // T4'te kullanılan ülkeler (UlkeSifatlari'ndaki adlarla)
        public static readonly IReadOnlyList<string> T4Ulkeleri = new[]
        {
            "Türkiye", "Brazil", "Argentina", "France", "Spain", "England", "Germany", "Portugal", "Italy", "Netherlands",
            "Belgium", "Croatia", "Uruguay",
        };

        // Bedelli bir transfer. Kulüpler Transfermarkt ID'siyle.
        public record Transfer(string OyuncuId, string? EskiKulupTmId, string? YeniKulupTmId, DateTime? Tarih, string? Sezon, long Bedel);

        public record OyuncuBilgisi(string Isim, string? Uyruk);

        // OyuncuId: oyuncular tablosundaki karşılığı; veritabanında olmayan oyuncuda null
        public record BallonDorSatiri(int Yil, int Sira, string? OyuncuId, decimal? Puan, decimal? Yuzde);

        public record Gecmis(string Sablon, string Anahtar, string Eksen, DateTime Tarih);

        // Sezon istatistiğinin bir satırı (049): oyuncu × sezon × kulüp × turnuva. Sezon: başladığı yıl (2025 = 2025/26).
        // KulupTmId: Transfermarkt kulüp kimliği (Kulup.TransfermarktId ile aynı biçimde).
        public record SezonSatiri(string OyuncuId, int Sezon, string KulupTmId, string TurnuvaId, int Mac, int Gol, int Asist, int Dakika);

        // Oyuncunun güncel kulübü ve piyasa değeri (Top 10'un P şablonları). KulupTmId emekli ve kulüpsüz oyuncuda boş.
        public record GuncelDeger(string OyuncuId, string? KulupTmId, long? Deger, DateTime? ProfilCekimTarihi, DateTime? DogumTarihi);

        // Kaynaklı listenin bir satırı (050, top10_kaynak_listeleri.satirlar). CevapId: oyuncular / teknik_direktorler /
        // kulupler.id; eşleşmemişse null. Deger: gol, maç ya da ödül puanı; Mac: K4 ve K11'de oyuncunun maç sayısı.
        // BasTarih, BitTarih: HOCA_DONEMLERI'nde dönemin kesin tarihleri (H1); bilinmiyorsa ya da dönem sürüyorsa null.
        public record KaynakSatiri(int Sira, string? CevapId, string KaynakIsim, double? Deger, int? Mac, string? Ipucu,
            DateTime? BasTarih = null, DateTime? BitTarih = null);

        // top10_kaynak_listeleri'nin bir satırı (Adım 4). Kod: K1-K11, B2, B3; HOCA_DONEMLERI (K7 sayfalarının bütün
        // kalıcı hoca dönemleri, anahtar kulübün TM kimliği, H1). Durum: tamam ya da hatali.
        public record KaynakListesi(string Kod, string Anahtar, string BaslikDegiskeni, string KaynakUrl, DateTime CekimTarihi,
            string Durum, List<KaynakSatiri> Satirlar);

        // Forma numarasının bir satırı (057, oyuncu_forma_numaralari). OyuncuId: oyuncular.id; veritabanında bulunamayan
        // oyuncuda null (Isim kaynaktaki isimdir). Kulüp satırında KulupTmId ve Sezon (başladığı yıl); milli takım satırında
        // MilliTakim (uyruk, "Brazil"), Turnuva (DK, EURO, COPA) ve Sezon (turnuvanın adındaki yıl).
        public record FormaSatiri(string? OyuncuId, string Isim, int Sezon, string? KulupTmId, string? MilliTakim,
            string? Turnuva, int Numara);

        // BilinirlikSirasi: oyuncu id -> bilinirlik sırası (1 en bilinen). Soru havuzu dışındaki oyuncular yoktur.
        // Sezonlar, GuncelDegerler, KaynakListeleri, Hocalar ve FormaNumaralari sadece bankayı doldururken okunur (gece
        // işinin canlı hesabı kullanmaz); null ise S, P, K / B2 / B3 ve F şablonları liste üretmez (Hocalar null ise hoca
        // ismi kaynaktan yazılır; F1 / F2 Sezonlar da null ise üretilmez).
        public record Veri(
            List<Kulup> Kulupler,
            List<Transfer> Transferler,
            IReadOnlyDictionary<string, OyuncuBilgisi> Oyuncular,
            List<BallonDorSatiri> BallonDor,
            IReadOnlyDictionary<string, int> BilinirlikSirasi,
            List<SezonSatiri>? Sezonlar = null,
            List<GuncelDeger>? GuncelDegerler = null,
            List<KaynakListesi>? KaynakListeleri = null,
            IReadOnlyDictionary<string, string>? Hocalar = null,
            List<FormaSatiri>? FormaNumaralari = null);

        // Deger: ekranda gösterilen değer ("222 M€", "1055 puan")
        public record Satir(int Sira, string OyuncuId, string Deger, object? DegerAnahtarli = null);

        // Skor: kolaylık skoru, ilk 10'un bilinirlik sıralarının ortalaması (küçük = kolay)
        public record Soru(string Sablon, string Anahtar, string Eksen, string Baslik, string? AltBaslik, List<Satir> Satirlar, double Skor,
            object? BaslikAnahtarli = null, List<object>? AltBaslikAnahtarli = null);

        // EsnetmeAdimi: 0 kurallar esnetilmedi, 1-2 hangi esnetme adımında soru bulundu.
        // GecerliSayilari: esnetilmemiş kurallarla şablon başına geçerli soru sayısı (süzgeçten önce).
        public record SecimSonucu(Soru? Soru, int DenenenSayisi, List<string> Uyarilar, int EsnetmeAdimi,
            IReadOnlyDictionary<string, int> GecerliSayilari);

        // Tanınırlık eşikleri. Testlerde ve takvim önizlemesinde değiştirilebilir; esnetme adımları bunlardan bağımsızdır.
        public record Esikler(int MinUnlu = MinUnluSayisi, int MaxBilinenSira = MaxBilinenSirasi, int MaxBilinmeyen = MaxBilinmeyenSayisi);

        // Bir esnetme adımının kuralları. EskiKural: en az EskiMinTaninanSayisi ünlü ya da bilinen (diğer de girebilir).
        public record Kural(Esikler Esikler, int TekrarGunu, bool EskiKural, string Aciklama);

        // Listedeki bir aday: sıralama değeri, eşitlikte ikincil ölçüt (transferde tarih) ve ekranda yazan değer
        private record Kayit(string OyuncuId, double Deger, DateTime IkincilOlcut, Yazi DegerMetni);

        private record Liste(Yazi Baslik, IReadOnlyList<Yazi>? AltBaslik, List<Kayit> Kayitlar);

        private record Aday(string Sablon, string Anahtar, string Eksen, Func<Liste?> Hesapla);

        private record Gecerli(Aday Aday, Liste Liste, List<Satir> Satirlar, double Skor);

        // Kulübün başlıklardaki iyelik hali (Transfermarkt ID -> "Galatasaray'ın"). Listede olmayan kulüp: "X kulübünün".
        public static readonly IReadOnlyDictionary<string, string> KulupIyelik = new Dictionary<string, string>
        {
            ["141"] = "Galatasaray'ın", ["36"] = "Fenerbahçe'nin", ["114"] = "Beşiktaş'ın",
            ["281"] = "Manchester City'nin", ["985"] = "Manchester United'ın", ["31"] = "Liverpool'un",
            ["11"] = "Arsenal'in", ["631"] = "Chelsea'nin", ["148"] = "Tottenham'ın",
            ["418"] = "Real Madrid'in", ["131"] = "Barcelona'nın", ["13"] = "Atlético Madrid'in",
            ["506"] = "Juventus'un", ["46"] = "Inter'in", ["5"] = "Milan'ın",
            ["27"] = "Bayern Münih'in", ["16"] = "Borussia Dortmund'un", ["583"] = "PSG'nin",
            ["449"] = "Trabzonspor'un", ["6890"] = "Başakşehir'in",
            ["762"] = "Newcastle'ın", ["405"] = "Aston Villa'nın", ["379"] = "West Ham'in",
            ["368"] = "Sevilla'nın", ["621"] = "Athletic Bilbao'nun", ["150"] = "Real Betis'in", ["1049"] = "Valencia'nın",
            ["6195"] = "Napoli'nin", ["12"] = "Roma'nın", ["398"] = "Lazio'nun", ["800"] = "Atalanta'nın", ["430"] = "Fiorentina'nın",
            ["15"] = "Leverkusen'in", ["23826"] = "RB Leipzig'in", ["24"] = "Eintracht Frankfurt'un", ["79"] = "Stuttgart'ın",
            ["244"] = "Marsilya'nın", ["162"] = "Monaco'nun", ["1041"] = "Lyon'un", ["1082"] = "Lille'in",
        };

        // Ligin başlıklardaki iyelik hali (BingoSoruSecici.Ligler ile aynı ligler)
        public static readonly IReadOnlyDictionary<string, string> LigIyelik = new Dictionary<string, string>
        {
            ["TR1"] = "Süper Lig'in", ["GB1"] = "Premier Lig'in", ["ES1"] = "La Liga'nın",
            ["IT1"] = "Serie A'nın", ["L1"] = "Bundesliga'nın", ["FR1"] = "Ligue 1'in",
        };

        // Uyruk (Transfermarkt'taki İngilizce ülke adı) -> başlıktaki sıfat ("En pahalı 10 Brezilyalı oyuncu")
        public static readonly IReadOnlyDictionary<string, string> UlkeSifatlari = new Dictionary<string, string>
        {
            ["Türkiye"] = "Türk", ["Spain"] = "İspanyol", ["England"] = "İngiliz", ["France"] = "Fransız",
            ["Brazil"] = "Brezilyalı", ["Italy"] = "İtalyan", ["Germany"] = "Alman", ["Argentina"] = "Arjantinli",
            ["Portugal"] = "Portekizli", ["Netherlands"] = "Hollandalı", ["Belgium"] = "Belçikalı", ["Croatia"] = "Hırvat",
            ["Switzerland"] = "İsviçreli", ["Uruguay"] = "Uruguaylı", ["Colombia"] = "Kolombiyalı", ["Senegal"] = "Senegalli",
            ["Morocco"] = "Faslı", ["Serbia"] = "Sırp", ["Denmark"] = "Danimarkalı", ["Norway"] = "Norveçli",
            ["Nigeria"] = "Nijeryalı", ["Cote d'Ivoire"] = "Fildişili", ["Japan"] = "Japon", ["Poland"] = "Polonyalı",
            ["Ghana"] = "Ganalı", ["Mexico"] = "Meksikalı", ["United States"] = "Amerikalı", ["Sweden"] = "İsveçli",
            ["Austria"] = "Avusturyalı", ["Scotland"] = "İskoç", ["Wales"] = "Galli", ["Ukraine"] = "Ukraynalı",
            ["Russia"] = "Rus", ["Czech Republic"] = "Çek", ["Algeria"] = "Cezayirli", ["Cameroon"] = "Kamerunlu",
            ["Egypt"] = "Mısırlı", ["Chile"] = "Şilili", ["Greece"] = "Yunan", ["Korea, South"] = "Güney Koreli",
        };

        private readonly Random _random;
        private readonly Esikler _esikler;

        // Yasaklı içerik (058): ilk 10'unda yasaklı oyuncu olan ya da konusu yasaklı ülke olan liste geçerli sayılmaz,
        // bir sonraki adaya geçilir. Veri süzülmez (liste tahrif edilmesin).
        private readonly YasakliIcerik _yasakli;

        public Top10SoruSecici(Random? random = null, Esikler? esikler = null, YasakliIcerik? yasakli = null)
        {
            _random = random ?? new Random();
            _esikler = esikler ?? new Esikler();
            _yasakli = yasakli ?? YasakliIcerik.Bos;
        }

        // Sırayla denenen kurallar: önce asıl kurallar, sonra esnetme adımları
        public IReadOnlyList<Kural> Kurallar => new[]
        {
            new Kural(_esikler, TekrarGunu, false,
                $"en az {_esikler.MinUnlu} ünlü, kalanlar ilk {_esikler.MaxBilinenSira}'deki bilinenler, en fazla {_esikler.MaxBilinmeyen} bilinmeyen"),
            new Kural(_esikler, EsnekTekrarGunu, false,
                $"tekrar süresi {TekrarGunu} yerine {EsnekTekrarGunu} gün"),
            new Kural(_esikler, EsnekTekrarGunu, true,
                $"ek olarak eski kural: en az {EskiMinTaninanSayisi} ünlü ya da bilinen"),
        };

        // Şablon + değişkenin konuları (kulüp, lig, ülke): aynı konu SonKonuGunu gün içinde tekrar sorulmaz. Anahtar '|' ile
        // bölünür: ilk parça kulüp / lig / ülke ("141|2005" -> kulup:141). S9'un iki konusu vardır ("GB1|Brazil" -> lig:GB1,
        // ulke:Brazil). Kaynaklı listelerde K4, K7, K11 kulüp; K5, K6, K8 milli takım (anahtar İngilizce uyruk adıyla).
        // T5, B1-B3, P1, K1-K3, K9, K10 ve eski T6/T7'nin konusu yoktur.
        public static IReadOnlyList<string> Konular(string sablon, string anahtar)
        {
            var parca = anahtar.Split('|');
            return sablon switch
            {
                "T1" or "T2" or "S3" or "S4" or "S5" or "S6" or "S7" or "P3" or "K4" or "K7" or "K11" or "F1" or "F2" or "H1" => new[] { $"kulup:{parca[0]}" },
                "T3" or "T8" or "S1" or "S2" or "S8" or "P2" => new[] { $"lig:{parca[0]}" },
                "T4" or "P4" or "K5" or "K6" or "K8" or "F3" or "F4" => new[] { $"ulke:{parca[0]}" },
                "S9" when parca.Length == 2 => new[] { $"lig:{parca[0]}", $"ulke:{parca[1]}" },
                _ => Array.Empty<string>(),
            };
        }

        // İlk konu; konusu olmayan şablonda null
        public static string? Konu(string sablon, string anahtar) => Konular(sablon, anahtar).FirstOrDefault();

        // hedefTarih: sorunun yayınlanacağı gün (normalde yarın). Tekrar ve çeşitlilik kuralları bu güne göre sayılır:
        // "dünkü şablon", hedef tarihten önceki en son sorunun şablonudur, yani programın çalıştığı günün sorusu.
        public SecimSonucu Sec(DateTime hedefTarih, Veri veri, IReadOnlyDictionary<string, Kademe> kademeler, IEnumerable<Gecmis> gecmisListesi)
        {
            var hedef = hedefTarih.Date;
            var gecmis = gecmisListesi.Where(g => g.Tarih.Date < hedef).ToList();
            double GunFarki(Gecmis g) => (hedef - g.Tarih.Date).TotalDays;

            var dunku = gecmis.OrderByDescending(g => g.Tarih).FirstOrDefault();
            var sonKonular = gecmis.Where(g => GunFarki(g) < SonKonuGunu)
                .SelectMany(g => Konular(g.Sablon, g.Anahtar)).ToHashSet();

            var adaylar = Adaylar(hedefTarih, veri);
            // Listeler bir kez hesaplanır; esnetme adımları sadece yeniden doğrular
            var listeler = new Dictionary<Aday, Liste?>();
            Liste? ListeyiAl(Aday aday)
            {
                if (!listeler.TryGetValue(aday, out var liste))
                    listeler[aday] = liste = aday.Hesapla();
                return liste;
            }

            var kurallar = Kurallar;
            var uyarilar = new List<string>();
            IReadOnlyDictionary<string, int> gecerliSayilari = new Dictionary<string, int>();
            for (int adim = 0; adim < kurallar.Count; adim++)
            {
                var kural = kurallar[adim];
                if (adim > 0)
                    uyarilar.Add($"Geçerli soru kurulamadı, kurallar esnetildi (adım {adim}): {kural.Aciklama}.");

                var yakinda = gecmis.Where(g => GunFarki(g) < kural.TekrarGunu).Select(g => (g.Sablon, g.Anahtar)).ToHashSet();
                var gecerliler = new List<Gecerli>();
                foreach (var aday in adaylar)
                {
                    if (yakinda.Contains((aday.Sablon, aday.Anahtar))) continue;
                    if (_yasakli.KonuYasakli(aday.Sablon, aday.Anahtar)) continue;
                    var liste = ListeyiAl(aday);
                    if (liste == null) continue;
                    var dogrulama = Dogrula(liste.Kayitlar, kademeler, veri.BilinirlikSirasi, kural);
                    if (dogrulama != null && dogrulama.Value.Satirlar.Any(s => _yasakli.OyuncuYasakli(s.OyuncuId))) continue;
                    if (dogrulama == null) continue;
                    gecerliler.Add(new Gecerli(aday, liste, dogrulama.Value.Satirlar, dogrulama.Value.Skor));
                }
                if (adim == 0)
                    gecerliSayilari = gecerliler.GroupBy(g => g.Aday.Sablon).ToDictionary(g => g.Key, g => g.Count());
                if (gecerliler.Count == 0) continue;

                var suzulmus = gecerliler.Where(g =>
                    (dunku == null || g.Aday.Sablon != dunku.Sablon) &&
                    !Konular(g.Aday.Sablon, g.Aday.Anahtar).Any(sonKonular.Contains)).ToList();
                if (suzulmus.Count == 0)
                {
                    uyarilar.Add($"Çeşitlilik süzgeci bütün geçerli soruları eledi (dünkü şablon {dunku?.Sablon}, son {SonKonuGunu} " +
                                 "günün kulüp / lig / ülkeleri); süzgeç uygulanmadı.");
                    suzulmus = gecerliler;
                }

                var secilen = SablonIcindenSec(suzulmus);
                var a = secilen.Aday;
                return new SecimSonucu(
                    new Soru(a.Sablon, a.Anahtar, a.Eksen, secilen.Liste.Baslik.Turkce,
                        secilen.Liste.AltBaslik == null ? null : Metinler.Turkce(secilen.Liste.AltBaslik), secilen.Satirlar, secilen.Skor,
                        secilen.Liste.Baslik.Anahtarli, secilen.Liste.AltBaslik == null ? null : Metinler.Anahtarli(secilen.Liste.AltBaslik)),
                    listeler.Count, uyarilar, adim, gecerliSayilari);
            }

            uyarilar.Add($"Top 10 için geçerli soru kurulamadı ({listeler.Count} şablon ve değişken denendi).");
            return new SecimSonucu(null, listeler.Count, uyarilar, kurallar.Count - 1, gecerliSayilari);
        }

        // Şablonu ağırlıklı rastgele seçer, şablonun geçerli sorularından kolay yarısından birini rastgele seçer
        private Gecerli SablonIcindenSec(List<Gecerli> gecerliler)
        {
            var sablonlar = SablonAgirliklari.Where(s => gecerliler.Any(g => g.Aday.Sablon == s.Sablon)).ToList();
            int toplam = sablonlar.Sum(s => s.Agirlik);
            int zar = _random.Next(toplam);
            var sablon = sablonlar[^1].Sablon;
            foreach (var s in sablonlar)
            {
                if (zar < s.Agirlik) { sablon = s.Sablon; break; }
                zar -= s.Agirlik;
            }

            var sirali = gecerliler.Where(g => g.Aday.Sablon == sablon)
                .OrderBy(g => g.Skor).ThenBy(g => g.Aday.Anahtar, StringComparer.Ordinal)
                .ToList();
            int kolayYari = Math.Max(1, (sirali.Count + 1) / 2);
            return sirali[_random.Next(kolayYari)];
        }

        // Listeyi kurala göre kontrol eder: en az 10 oyuncu, 10. ile 11. eşit değil, tanınırlık kuralı.
        // Geçerliyse ilk 10'un satırlarını ve kolaylık skorunu döndürür.
        private static (List<Satir> Satirlar, double Skor)? Dogrula(List<Kayit> kayitlar, IReadOnlyDictionary<string, Kademe> kademeler,
            IReadOnlyDictionary<string, int> bilinirlikSirasi, Kural kural)
        {
            var sirali = kayitlar
                .OrderByDescending(k => k.Deger)
                .ThenBy(k => k.IkincilOlcut)
                .ThenBy(k => k.OyuncuId, StringComparer.Ordinal)
                .ToList();
            if (sirali.Count < ListeBoyu) return null;
            if (sirali.Count > ListeBoyu && sirali[ListeBoyu].Deger == sirali[ListeBoyu - 1].Deger) return null;

            var ilk10 = sirali.Take(ListeBoyu).ToList();
            Kademe? KademeOf(Kayit k) => kademeler.TryGetValue(k.OyuncuId, out var kademe) ? kademe : null;

            if (kural.EskiKural)
            {
                if (ilk10.Count(k => KademeOf(k) is Kademe.Unlu or Kademe.Bilinen) < EskiMinTaninanSayisi) return null;
            }
            else
            {
                // Ortak kontrol (soru bankasıyla aynı): bilinmeyen = ünlü ya da ilk MaxBilinenSira'daki bilinen olmayan oyuncu
                var e = kural.Esikler;
                var ayar = new Top10Taninirlik.Ayar(e.MinUnlu, true, e.MaxBilinenSira, e.MaxBilinmeyen);
                if (!Top10Taninirlik.Kontrol(ilk10.Select(k => (string?)k.OyuncuId), kademeler, bilinirlikSirasi, ayar).Gecti)
                    return null;
            }

            double skor = Top10Taninirlik.Kolaylik(ilk10.Select(k => (string?)k.OyuncuId), bilinirlikSirasi);
            return (ilk10.Select((k, i) => new Satir(i + 1, k.OyuncuId, k.DegerMetni.Turkce, k.DegerMetni.Anahtarli)).ToList(), skor);
        }

        // Bütün şablon + değişken adayları. Listeler sadece denenince hesaplanır.
        private static List<Aday> Adaylar(DateTime hedefTarih, Veri veri)
        {
            var adaylar = new List<Aday>();
            var transferler = veri.Transferler
                .Where(t => t.Bedel > 0 && t.Tarih.HasValue && t.Tarih.Value.Year >= BaslangicYili && veri.Oyuncular.ContainsKey(t.OyuncuId))
                .ToList();
            var donem = Top10Ureticiler.Donem(hedefTarih);

            // T1 ve T2 sadece büyük kulüplerle kurulur
            var kulupler = veri.Kulupler
                .Where(k => k.Kademe == KulupKademeleri.Buyuk && KesisimSoruSecici.BuyukKulupler.ContainsKey(k.TransfermarktId))
                .OrderBy(k => k.TransfermarktId, StringComparer.Ordinal)
                .ToList();
            string Ad(Kulup k) => KesisimSoruSecici.BuyukKulupler[k.TransfermarktId];
            string Iyelik(Kulup k) => KulupIyelik.TryGetValue(k.TransfermarktId, out var i) ? i : $"{Ad(k)} kulübünün";

            foreach (var k in kulupler)
            {
                adaylar.Add(new Aday("T1", k.TransfermarktId, TransferEkseni,
                    () => new Liste(Top10TransferBasliklari.KulupTransferleri(k.TransfermarktId, Ad(k), Iyelik(k)), donem, TransferListesi(transferler.Where(t => t.YeniKulupTmId == k.TransfermarktId)))));
                adaylar.Add(new Aday("T2", k.TransfermarktId, TransferEkseni,
                    () => new Liste(Top10TransferBasliklari.KulupSatislari(k.TransfermarktId, Ad(k), Iyelik(k)), donem, TransferListesi(transferler.Where(t => t.EskiKulupTmId == k.TransfermarktId)))));
            }

            foreach (var kod in LigIyelik.Keys)
            {
                var ligKulupleri = veri.Kulupler.Where(k => k.Lig == kod).Select(k => k.TransfermarktId).ToHashSet();
                adaylar.Add(new Aday("T3", kod, TransferEkseni,
                    () => new Liste(Top10TransferBasliklari.LigTransferleri(kod), donem,
                        TransferListesi(transferler.Where(t => t.YeniKulupTmId != null && ligKulupleri.Contains(t.YeniKulupTmId))))));
            }

            foreach (var ulke in T4Ulkeleri)
            {
                adaylar.Add(new Aday("T4", ulke, TransferEkseni,
                    () => new Liste(Top10TransferBasliklari.UlkeTransferleri(ulke), Top10TransferBasliklari.UlkeNotu(donem),
                        TransferListesi(transferler.Where(t => veri.Oyuncular[t.OyuncuId].Uyruk == ulke)))));
            }

            foreach (var sezon in transferler.Select(t => t.Sezon).Where(s => SezonYili(s) is >= BaslangicYili).Distinct().OrderBy(s => s, StringComparer.Ordinal))
            {
                adaylar.Add(new Aday("T5", sezon!, TransferEkseni,
                    () => new Liste(Top10TransferBasliklari.SezonTransferleri(sezon!), null, TransferListesi(transferler.Where(t => t.Sezon == sezon)))));
            }

            foreach (var yil in veri.BallonDor.Select(b => b.Yil).Distinct().OrderBy(y => y))
            {
                adaylar.Add(new Aday("B1", yil.ToString(CultureInfo.InvariantCulture), BallonDorEkseni,
                    () => BallonDorListesi(yil, veri.BallonDor.Where(b => b.Yil == yil).ToList())));
            }

            return adaylar;
        }

        // Transferlerden oyuncu başına en yüksek bedelli kayıt; eşit bedelde eski tarihli kayıt
        private static List<Kayit> TransferListesi(IEnumerable<Transfer> transferler) => transferler
            .GroupBy(t => t.OyuncuId)
            .Select(g => g.OrderByDescending(t => t.Bedel).ThenBy(t => t.Tarih).First())
            .Select(t => new Kayit(t.OyuncuId, t.Bedel, t.Tarih ?? DateTime.MaxValue, Metinler.Milyon(t.Bedel)))
            .ToList();

        // Bir yılın Ballon d'Or sıralamasında ilk 10. Sıra eşitliği (10. ve 11. aynı sırada) Dogrula'da yakalanır.
        // İlk 10'daki bir oyuncu veritabanında yoksa (bulunamaz) soru üretilmez.
        private static Liste? BallonDorListesi(int yil, List<BallonDorSatiri> satirlar)
        {
            var ilkler = satirlar.Where(s => s.Sira <= ListeBoyu).ToList();
            if (ilkler.Any(s => s.OyuncuId == null)) return null;
            bool fifa = satirlar.All(s => s.Puan == null && s.Yuzde != null);
            var kayitlar = satirlar
                .Where(s => s.OyuncuId != null)
                .GroupBy(s => s.OyuncuId!)
                .Select(g => g.OrderBy(s => s.Sira).First())
                .Select(s => new Kayit(s.OyuncuId!, -s.Sira, DateTime.MinValue, Top10TransferBasliklari.BallonDorDegeri(s)))
                .ToList();
            return new Liste(Top10TransferBasliklari.BallonDor(yil, fifa), Top10TransferBasliklari.BallonDorNotu(fifa), kayitlar);
        }

        // "18/19" -> 2018; çözülemezse null
        public static int? SezonYili(string? sezon)
        {
            if (sezon == null || sezon.Length < 2 || !int.TryParse(sezon[..2], out var iki)) return null;
            return iki >= 50 ? 1900 + iki : 2000 + iki;
        }

        // "18/19" -> "2018/19"
        public static string SezonAdi(string sezon) =>
            SezonYili(sezon) is int yil && sezon.Contains('/') ? $"{yil}/{sezon[(sezon.IndexOf('/') + 1)..]}" : sezon;

        // 222000000 -> "222 M€", 7500000 -> "7,5 M€", 850000 -> "0,85 M€"
        public static string Milyon(long euro)
        {
            var milyon = euro / 1_000_000m;
            var bicim = milyon >= 1 ? "0.#" : "0.##";
            return $"{milyon.ToString(bicim, CultureInfo.GetCultureInfo("tr-TR"))} M€";
        }
    }
}
