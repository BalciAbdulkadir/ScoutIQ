using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Threading.Tasks;
using ScoutIQ.API.Oyunlar;
using Supabase.Postgrest.Exceptions;

namespace ScoutIQ.API.Jobs
{
    // Hedef günün oyunlarını üreten ve veritabanında hangilerinin bulunduğunu söyleyen taraf (DailyQuestionJob).
    // Testlerde sahtesi verilir.
    public interface IOyunUretici
    {
        // Yasaklı içerik (058): yasaklı oyuncular ve ülkeler. Okunamazsa hata fırlatır.
        Task<YasakliIcerik> YasakliIcerigiOku();

        // Hedef günün eksik oyunlarını üretir. Bir oyunun hatası diğerlerini durdurmaz.
        Task Uret(DateTime hedefTarih);

        // Hedef gün için veritabanında bulunan oyun tipleri
        Task<HashSet<string>> MevcutOyunTipleri(DateTime hedefTarih);

        // 18.00 çalışmasında: Top 10 bankasının en son doldurması 30 günden eskiyse banka doldurulur
        Task Top10BankasiniTazeleGerekirse(DateTime utcSimdi);

        // 20.00 çalışmasında: Top 10 bankasında seçilebilir onaylı liste sayısı
        Task<int> SecilebilirTop10Sayisi(DateTime hedefTarih);

        // 20.00 çalışmasında: guncel_degerler.py'nin en son çektiği profilin zamanı (hiç çekilmediyse null)
        Task<DateTime?> SonProfilCekimi();

        // 20.00 çalışmasında, KariyerYoluAcik açıkken: her kademede uygun ve Kariyer'de hiç sorulmamış oyuncu sayısı
        Task<IReadOnlyDictionary<Kademe, int>> KariyerKullanilmamisAdaySayilari(DateTime hedefTarih);
    }

    // Programın bir kez çalışıp kapanan üretim akışı. Google Cloud Run Jobs'ta çalışır, Cloud Scheduler her gün
    // Türkiye saatiyle 18.00 ve 20.00'de başlatır (backend/CLOUD_RUN.md):
    //   1) Hedef tarih belirlenir: --tarih verildiyse o gün, verilmediyse Türkiye saatine göre yarın.
    //   2) Hedef günün eksik oyunları üretilir; hepsi zaten varsa hiçbir şey yapılmaz.
    //   3) Hedef gün için beklenen bütün oyunlar kontrol edilir. Biri bile eksikse program başarısız çıkış koduyla
    //      biter (Cloud Run bunu başarısız çalışma sayar ve uyarı e-postası gider), hepsi varsa başarılı biter.
    // Top 10 soru bankası (Adım 1): çalışma Türkiye saatiyle SonCalismaSaati'nden önce başladıysa 18.00 çalışmasıdır ve
    // üretimden önce banka gerekirse yenilenir (hata verirse üretim eski bankayla sürer). Sonra başladıysa 20.00
    // çalışmasıdır: oyunların hepsi yazıldıktan sonra seçilebilir onaylı liste DailyQuestionJob.Top10BankaUyariSiniri'nın
    // altındaysa program başarısız biter (oyunlar yazılmış olduğu için oyuncular etkilenmez, sadece e-posta gelir).
    // --tarih ile elle çalıştırmada ikisi de yapılmaz.
    // Her şeyden önce yasaklı içerik okunur (058); okunamazsa hiçbir şey yapılmadan program başarısız biter: oyunlar
    // yasaklı içerik süzülmeden üretilmez, 20.00 çalışması da uyarı e-postası verir.
    // FL Kariyer (Mod 6) sadece KariyerYoluAcik açıkken beklenir; kapalıyken üretilmez ve eksik sayılmaz. Açıkken 20.00
    // çalışmasında bir kademede uygun ve hiç sorulmamış oyuncu KariyerYoluSoruSecici.UyariSiniri'nın altındaysa da
    // program başarısız biter (bilgi amaçlı e-posta; oyunlar yazılmıştır).
    public static class UretimCalismasi
    {
        public const int BasariliCikis = 0;
        public const int BasarisizCikis = 1;

        // Elle hedef tarih vermek için: --tarih 2026-11-21 ya da --tarih=2026-11-21
        public const string TarihParametresi = "--tarih";

        // Oyun günleri Türkiye saatine göre başlar ve biter. Cloud Run makineleri UTC'de çalışır: "bugün" ve "yarın"
        // her zaman bu dilime göre hesaplanır, makinenin saat dilimine göre değil.
        public static readonly TimeZoneInfo TurkiyeSaatDilimi = TimeZoneInfo.FindSystemTimeZoneById("Europe/Istanbul");

        // Hedef gün için üretilmesi gereken bütün oyunlar: Kesişim, Bonservis ve Izgara'nın üç modu, Bingo ve Top 10
        // (KariyerYoluAcik kapalıyken)
        public static IReadOnlyList<string> BeklenenOyunTipleri { get; } =
            new[] { "kesisim", "bonservis", "izgara" }
                .SelectMany(oyun => Enum.GetValues<Zorluk>().Select(zorluk => ZorlukDagilimi.OyunTipi(oyun, zorluk)))
                .Append(BingoSoruSecici.OyunTipi)
                .Append(DailyQuestionJob.Top10OyunTipi)
                .ToList();

        // KariyerYoluAcik açıkken Kariyer'in üç modu da beklenir
        public static IReadOnlyList<string> Beklenenler(bool kariyerYoluAcik) =>
            kariyerYoluAcik ? BeklenenOyunTipleri.Concat(DailyQuestionJob.KariyerOyunTipleri).ToList() : BeklenenOyunTipleri;

        public static DateTime TurkiyeBugun(DateTime utcSimdi) =>
            TimeZoneInfo.ConvertTimeFromUtc(DateTime.SpecifyKind(utcSimdi, DateTimeKind.Utc), TurkiyeSaatDilimi).Date;

        public static DateTime VarsayilanHedefTarih(DateTime utcSimdi) => TurkiyeBugun(utcSimdi).AddDays(1);

        // Türkiye saatiyle bu saatten sonra başlayan çalışma 20.00 çalışması sayılır
        public const int SonCalismaSaati = 19;

        public static bool SonCalisma(DateTime utcSimdi) =>
            TimeZoneInfo.ConvertTimeFromUtc(DateTime.SpecifyKind(utcSimdi, DateTimeKind.Utc), TurkiyeSaatDilimi).Hour >= SonCalismaSaati;

        // --tarih parametresinin değeri; parametre yoksa null. Değer yoksa ya da yyyy-MM-dd biçiminde değilse
        // ArgumentException fırlatır.
        public static DateTime? ElleVerilenTarih(string[] args)
        {
            for (int i = 0; i < args.Length; i++)
            {
                string? deger = null;
                if (args[i] == TarihParametresi)
                {
                    if (i + 1 >= args.Length)
                        throw new ArgumentException($"{TarihParametresi} parametresinin değeri yok (örnek: {TarihParametresi} 2026-11-21).");
                    deger = args[i + 1];
                }
                else if (args[i].StartsWith(TarihParametresi + "=", StringComparison.Ordinal))
                {
                    deger = args[i][(TarihParametresi.Length + 1)..];
                }
                else
                {
                    continue;
                }

                if (!DateTime.TryParseExact(deger, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var tarih))
                    throw new ArgumentException($"{TarihParametresi} değeri yyyy-MM-dd biçiminde olmalı: '{deger}'.");
                return tarih.Date;
            }
            return null;
        }

        public static DateTime HedefTarih(string[] args, DateTime utcSimdi) => ElleVerilenTarih(args) ?? VarsayilanHedefTarih(utcSimdi);

        // En son profil çekimi DegerUretici.TazelikGunu günden eskiyse (ya da hiç yoksa) "şu an" listeleri üretilemez
        public static bool GuncelDegerlerEski(DateTime? sonCekim, DateTime utcSimdi) =>
            sonCekim == null || (utcSimdi - sonCekim.Value.ToUniversalTime()).TotalDays > DegerUretici.TazelikGunu;

        // Beklenen oyunlardan veritabanında olmayanlar, beklenen sırayla
        public static List<string> EksikOyunlar(IEnumerable<string> mevcutOyunTipleri, bool kariyerYoluAcik = false)
        {
            var mevcut = mevcutOyunTipleri.ToHashSet();
            return Beklenenler(kariyerYoluAcik).Where(t => !mevcut.Contains(t)).ToList();
        }

        // Uyarı sınırının altında kalan kademeler (KariyerYoluSoruSecici.UyariSiniri), kolaydan zora
        public static List<Kademe> AzKalanKariyerKademeleri(IReadOnlyDictionary<Kademe, int> sayilar) =>
            Enum.GetValues<Kademe>().Where(k => sayilar.GetValueOrDefault(k) < KariyerYoluSoruSecici.UyariSiniri).ToList();

        // Aynı oyunu aynı anda iki çalışma üretirse ikinci kayıt gunluk_oyunlar'daki (oyun_tipi, tarih) tekilliğine
        // takılır (Postgres hata kodu 23505). Bu hata "oyun zaten var" demektir, hata sayılmaz.
        public static bool TekillikIhlali(Exception ex) =>
            ex is PostgrestException p && (p.Content ?? p.Message).Contains("23505", StringComparison.Ordinal);

        public static async Task<int> Calistir(string[] args, DateTime utcSimdi, IOyunUretici uretici, bool kariyerYoluAcik = false)
        {
            DateTime hedef;
            try
            {
                hedef = HedefTarih(args, utcSimdi);
            }
            catch (ArgumentException ex)
            {
                Console.WriteLine($"HATA: {ex.Message}");
                return BasarisizCikis;
            }

            bool elle = ElleVerilenTarih(args) != null;
            bool son = SonCalisma(utcSimdi);
            Console.WriteLine($"[{utcSimdi:yyyy-MM-dd HH:mm:ss} UTC] Üretim başladı. Türkiye'de bugün {TurkiyeBugun(utcSimdi):yyyy-MM-dd}, " +
                              $"hedef tarih {hedef:yyyy-MM-dd}" + (elle ? " (elle verildi)." : son ? " (yarın, 20.00 çalışması)." : " (yarın, 18.00 çalışması)."));

            try
            {
                await uretici.YasakliIcerigiOku();
            }
            catch (Exception ex)
            {
                Console.WriteLine($"HATA: Yasaklı içerik okunamadı, oyun üretilmedi: {ex.Message}");
                return BasarisizCikis;
            }

            if (!elle && !son)
            {
                try
                {
                    await uretici.Top10BankasiniTazeleGerekirse(utcSimdi);
                }
                catch (Exception ex)
                {
                    Console.WriteLine($"Uyarı: Top 10 bankası yenilenemedi, üretim eski bankayla sürüyor: {ex.Message}");
                }
            }

            try
            {
                await uretici.Uret(hedef);
            }
            catch (Exception ex)
            {
                // Sonuç aşağıdaki kontrole göre belirlenir: oyunların hepsi varsa çalışma yine başarılıdır
                Console.WriteLine($"HATA: Üretim yarıda kaldı: {ex.Message}");
            }

            HashSet<string> mevcut;
            try
            {
                mevcut = await uretici.MevcutOyunTipleri(hedef);
            }
            catch (Exception ex)
            {
                Console.WriteLine($"HATA: {hedef:yyyy-MM-dd} günün oyunları kontrol edilemedi: {ex.Message}");
                return BasarisizCikis;
            }

            var eksikler = EksikOyunlar(mevcut, kariyerYoluAcik);
            if (eksikler.Count > 0)
            {
                Console.WriteLine($"HATA: {hedef:yyyy-MM-dd} için {eksikler.Count} oyun eksik: {string.Join(", ", eksikler)}");
                return BasarisizCikis;
            }

            Console.WriteLine($"Tamam: {hedef:yyyy-MM-dd} için beklenen {Beklenenler(kariyerYoluAcik).Count} oyunun hepsi veritabanında.");

            if (!elle && son)
            {
                // Uyarıların hepsine bakılır; biri bile varsa çalışma başarısız biter (uyarı e-postası). Oyunlar yazılmıştır.
                bool uyari = false;
                try
                {
                    int secilebilir = await uretici.SecilebilirTop10Sayisi(hedef);
                    if (secilebilir < DailyQuestionJob.Top10BankaUyariSiniri)
                    {
                        Console.WriteLine($"HATA: Top 10 bankasında {secilebilir} onaylı liste kaldı; --top10-banka-rapor çalıştır.");
                        uyari = true;
                    }
                    else
                        Console.WriteLine($"Top 10 bankasında {secilebilir} seçilebilir onaylı liste var.");
                }
                catch (Exception ex)
                {
                    Console.WriteLine($"HATA: Top 10 bankası kontrol edilemedi (053_top10_bankasi.sql çalıştırıldı mı?): {ex.Message}");
                    uyari = true;
                }

                try
                {
                    var sonCekim = await uretici.SonProfilCekimi();
                    if (GuncelDegerlerEski(sonCekim, utcSimdi))
                    {
                        Console.WriteLine("HATA: Güncel piyasa değerleri " + (sonCekim == null ? "hiç çekilmemiş" :
                                          $"en son {sonCekim:yyyy-MM-dd} tarihinde çekilmiş ({DegerUretici.TazelikGunu} günden eski)") +
                                          "; Top 10'un \"şu an\" listeleri üretilmez. Aylık guncel-degerler işine bak (data_miner/CLOUD_RUN.md).");
                        uyari = true;
                    }
                }
                catch (Exception ex)
                {
                    Console.WriteLine($"HATA: Güncel piyasa değerlerinin tarihi okunamadı: {ex.Message}");
                    uyari = true;
                }

                if (kariyerYoluAcik)
                {
                    try
                    {
                        var sayilar = await uretici.KariyerKullanilmamisAdaySayilari(hedef);
                        var azlar = AzKalanKariyerKademeleri(sayilar);
                        var metin = string.Join(", ", Enum.GetValues<Kademe>().Select(k => $"{ZorlukDagilimi.Metin(k)} {sayilar.GetValueOrDefault(k)}"));
                        if (azlar.Count > 0)
                        {
                            Console.WriteLine($"HATA: Kariyer'de hiç sorulmamış uygun oyuncu {KariyerYoluSoruSecici.UyariSiniri}'nin altına indi ({metin}). " +
                                              "Oyunlar üretildi; tekrarlar sıklaşacak (data_miner/kariyer_yollari.py, kademeler).");
                            uyari = true;
                        }
                        else
                            Console.WriteLine($"Kariyer'de hiç sorulmamış uygun oyuncu: {metin}.");
                    }
                    catch (Exception ex)
                    {
                        Console.WriteLine($"HATA: Kariyer havuzu kontrol edilemedi (067_kariyer_yolu.sql çalıştırıldı mı?): {ex.Message}");
                        uyari = true;
                    }
                }

                if (uyari) return BasarisizCikis;
            }
            return BasariliCikis;
        }
    }
}
