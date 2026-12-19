using Microsoft.Extensions.Configuration;
using ScoutIQ.API.Jobs;
using ScoutIQ.API.Oyunlar;
using Supabase;

// ScoutIQ soru üretim işi. Bir kez çalışır, hedef günün eksik oyunlarını üretir ve kapanır; web sunucusu ya da
// zamanlayıcı yoktur. Google Cloud Run Jobs'ta çalışır, Cloud Scheduler her gün Türkiye saatiyle 18.00 ve 20.00'de
// başlatır (backend/CLOUD_RUN.md).
//
//   dotnet run                                  Türkiye saatine göre yarının eksik oyunlarını üretir
//   dotnet run -- --tarih 2026-11-21            Verilen günün eksik oyunlarını üretir (acil durum: bugünün eksiğini
//                                               tamamlamak ya da belirli bir günü üretmek için)
//   dotnet run -- --kesisim-onizleme            Her moddan bir soru seti seçip ekrana basar, veritabanına yazmaz
//   dotnet run -- --bonservis-onizleme          Her moddan bir Bonservis soru seti seçip ekrana basar, veritabanına yazmaz
//   dotnet run -- --izgara-onizleme             Her moddan bir Izgara tahtası seçip ekrana basar, veritabanına yazmaz
//   dotnet run -- --bingo-onizleme              30 Bingo kartı dener, kurulamayanları ve en yüksek kesişimi yazar, veritabanına yazmaz
//   dotnet run -- --kariyer-onizleme            Kariyer'in üç modunu sırayla seçip yolları ekrana basar, veritabanına yazmaz
//   dotnet run -- --top10-onizleme              Top 10 sorusunu bankadan seçip ekrana basar, veritabanına yazmaz
//   dotnet run -- --top10-takvim 30             Önümüzdeki 30 günün Top 10 sorularını bankadan seçip ekrana basar,
//                                               veritabanına yazmaz (varsayılan 30 gün)
//   dotnet run -- --top10-sezon-kontrol 2012    Sezon verisini gece işinin okuyucusuyla okuyup o sezonun S1 gol krallığı
//                                               ilk 12'lerini yazar, veritabanına yazmaz (varsayılan 2012/13)
//   dotnet run -- --top10-forma-kontrol         Forma listelerinden Galatasaray ve Real Madrid F1 ile Brezilya F3'ü kontrol
//                                               edip satırlarıyla yazar, veritabanına yazmaz (057, forma_numaralari.py)
// Kesişim, Kariyer ve Top 10 önizlemeleri (takvim dahil) de hedef tarihe göre seçer (varsayılan yarın, --tarih ile başka bir gün).
//
// Top 10 soru bankası (053_top10_bankasi.sql, backend/CLOUD_RUN.md "Top 10 soru bankası"):
//   dotnet run -- --top10-banka-doldur          Bütün üreticileri çalıştırıp bankaya yazar
//   dotnet run -- --top10-banka-rapor           Şablon başına onaylı / aday / red sayıları, red nedenleri, seçilebilir
//                                               liste sayısı; elle karar bekleyenleri top10_adaylar.csv'ye yazar
//                                               (başka dosya için --cikti yol.csv)
//   dotnet run -- --top10-onay top10_adaylar.csv  CSV'deki karar sütununu (onay / red) bankaya uygular
//   dotnet run -- --top10-elle listeler.csv     Elle listeleri bankaya aday olarak ekler (biçim: 01_soru_havuzu.md §6)
//
// Eksik oyuncu / hatalı liste bildirimleri (056_cevap_bildirimleri.sql, haftada bir):
//   dotnet run -- --bildirim-raporu             Yeni bildirimleri oyun ve yere göre gruplar, ön kontrolüyle yazar, çok
//                                               bildirilen üstte; bildirimler.csv'ye yazar (başka dosya için --cikti yol.csv)
//   dotnet run -- --bildirim-karar bildirimler.csv  CSV'deki karar (kabul / red) ve not sütunlarını yazar
//
// Çıkış kodu: hedef günün beklenen bütün oyunları veritabanındaysa 0, biri bile eksikse 1. 20.00 çalışmasında Top 10
// bankasında seçilebilir onaylı liste 14'ün altındaysa da 1 (UretimCalismasi). Banka komutlarında hata varsa 1.
//
// FL Kariyer (Mod 6) KariyerYoluAcik ayarı (ortam değişkeni ya da appsettings; "true" ya da "1") açıkken üretilir ve
// beklenir; varsayılan kapalı. 067_kariyer_yolu.sql çalıştırılmadan açılmaz (backend/CLOUD_RUN.md "FL Kariyer").
//
// Ayarlar: Supabase:Url appsettings.json'dadır. Supabase:Key (secret anahtar) hiçbir dosyada tutulmaz:
// Cloud Run'da Secret Manager'dan Supabase__Key ortam değişkeni olarak verilir, yerelde user-secrets'tadır
// (dotnet user-secrets set "Supabase:Key" "...").

var ayarlar = new ConfigurationBuilder()
    .SetBasePath(AppContext.BaseDirectory)
    .AddJsonFile("appsettings.json", optional: true)
    .AddUserSecrets<Program>(optional: true)
    .AddEnvironmentVariables()
    .Build();

var supabaseUrl = ayarlar["Supabase:Url"];
var supabaseKey = ayarlar["Supabase:Key"];
if (string.IsNullOrWhiteSpace(supabaseUrl) || string.IsNullOrWhiteSpace(supabaseKey))
{
    Console.WriteLine("HATA: Supabase:Url ya da Supabase:Key ayarı yok (Cloud Run'da Supabase__Key ortam değişkeni, yerelde user-secrets).");
    return UretimCalismasi.BasarisizCikis;
}

// Top 10'da hoca / kulüp cevaplı ve son 10 türündeki listeler (Adım 6'da açılır)
var top10YeniTurlerAcik = bool.TryParse(ayarlar["Top10:YeniTurlerAcik"], out var acik) && acik;
// FL Kariyer (Mod 6): 067'den sonra açılır
var kariyerYoluAcik = KariyerYoluSoruSecici.Acik(ayarlar["KariyerYoluAcik"]);
var uretici = new DailyQuestionJob(new Client(supabaseUrl, supabaseKey, new SupabaseOptions { AutoConnectRealtime = false }),
    top10YeniTurlerAcik, kariyerYoluAcik);

var onizlemeler = new Dictionary<string, Func<DateTime, Task>>
{
    ["--kesisim-onizleme"] = uretici.KesisimOnizleme,
    ["--bonservis-onizleme"] = _ => uretici.BonservisOnizleme(),
    ["--izgara-onizleme"] = _ => uretici.IzgaraOnizleme(),
    ["--bingo-onizleme"] = _ => uretici.BingoOnizleme(),
    ["--kariyer-onizleme"] = uretici.KariyerOnizleme,
    ["--top10-onizleme"] = uretici.Top10Onizleme,
    ["--top10-takvim"] = hedef => uretici.Top10Takvim(hedef, SayiParametresi("--top10-takvim") ?? 30),
    ["--top10-sezon-kontrol"] = _ => uretici.Top10SezonKontrol(SayiParametresi("--top10-sezon-kontrol") ?? 2012),
    ["--top10-forma-kontrol"] = _ => uretici.Top10FormaKontrol(),
};

// Top 10 bankası ve bildirim komutları: veritabanına yazar (raporlar sadece dosyaya). Başarılıysa true.
var bankaKomutlari = new Dictionary<string, Func<DateTime, Task<bool>>>
{
    ["--top10-banka-doldur"] = async _ => { await uretici.Top10BankaDoldur(); return true; },
    ["--top10-banka-rapor"] = async hedef => { await uretici.Top10BankaRapor(hedef, MetinParametresi("--cikti") ?? "top10_adaylar.csv"); return true; },
    ["--top10-onay"] = _ => DosyaliKomut("--top10-onay", uretici.Top10Onay),
    ["--top10-elle"] = _ => DosyaliKomut("--top10-elle", uretici.Top10Elle),
    ["--bildirim-raporu"] = async _ => { await uretici.BildirimRaporu(MetinParametresi("--cikti") ?? "bildirimler.csv"); return true; },
    ["--bildirim-karar"] = _ => DosyaliKomut("--bildirim-karar", uretici.BildirimKarar),
};

// Parametreden sonra gelen metin ("--cikti rapor.csv"); yoksa null
string? MetinParametresi(string ad)
{
    int i = Array.IndexOf(args, ad);
    return i >= 0 && i + 1 < args.Length && !args[i + 1].StartsWith("--", StringComparison.Ordinal) ? args[i + 1] : null;
}

async Task<bool> DosyaliKomut(string ad, Func<string, Task<bool>> komut)
{
    var dosya = MetinParametresi(ad);
    if (dosya == null || !File.Exists(dosya))
    {
        Console.WriteLine($"HATA: {ad} için CSV dosyası yok ya da bulunamadı (örnek: {ad} dosya.csv).");
        return false;
    }
    return await komut(dosya);
}

// Parametreden sonra gelen sayı ("--top10-takvim 30"); yoksa null
int? SayiParametresi(string ad)
{
    int i = Array.IndexOf(args, ad);
    return i >= 0 && i + 1 < args.Length && int.TryParse(args[i + 1], out var sayi) ? sayi : null;
}

var bankaKomutu = bankaKomutlari.Keys.FirstOrDefault(args.Contains);
if (bankaKomutu != null)
{
    var hedef = UretimCalismasi.HedefTarih(args, DateTime.UtcNow);
    Console.WriteLine($"[{DateTime.UtcNow:yyyy-MM-dd HH:mm:ss} UTC] {bankaKomutu}, hedef tarih {hedef:yyyy-MM-dd}.");
    try
    {
        return await bankaKomutlari[bankaKomutu](hedef) ? UretimCalismasi.BasariliCikis : UretimCalismasi.BasarisizCikis;
    }
    catch (Exception ex)
    {
        Console.WriteLine($"HATA: {bankaKomutu}: {ex.Message}");
        return UretimCalismasi.BasarisizCikis;
    }
}

var onizleme = onizlemeler.Keys.FirstOrDefault(args.Contains);
if (onizleme != null)
{
    var utcSimdi = DateTime.UtcNow;
    var hedef = UretimCalismasi.HedefTarih(args, utcSimdi);
    Console.WriteLine($"[{utcSimdi:yyyy-MM-dd HH:mm:ss} UTC] Önizleme. Türkiye'de bugün {UretimCalismasi.TurkiyeBugun(utcSimdi):yyyy-MM-dd}, " +
                      $"hedef tarih {hedef:yyyy-MM-dd}.");
    await onizlemeler[onizleme](hedef);
    return UretimCalismasi.BasariliCikis;
}

return await UretimCalismasi.Calistir(args, DateTime.UtcNow, uretici, kariyerYoluAcik);
