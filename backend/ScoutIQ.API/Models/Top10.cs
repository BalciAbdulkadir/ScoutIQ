using System;
using System.Collections.Generic;
using System.Text.Json.Serialization;
using ScoutIQ.API.Oyunlar;
using Supabase.Postgrest.Attributes;
using Supabase.Postgrest.Models;

namespace ScoutIQ.API.Models
{
    // Oyuncunun bir transferi (004_transferler.sql). Top 10'un transfer soruları için sadece bedelli transferler okunur.
    [Table("transferler")]
    public class TransferKaydi : BaseModel, IOyuncuKaydi
    {
        string? IOyuncuKaydi.OyuncuKimligi => OyuncuId;

        [PrimaryKey("id", false)]
        public string Id { get; set; } = string.Empty;

        [Column("oyuncu_id")]
        public string OyuncuId { get; set; } = string.Empty;

        [Column("eski_kulup_tm_id")]
        public string? EskiKulupTmId { get; set; }

        [Column("yeni_kulup_tm_id")]
        public string? YeniKulupTmId { get; set; }

        [Column("tarih")]
        public DateTime? Tarih { get; set; }

        // Transfermarkt biçiminde, ör. '18/19'
        [Column("sezon")]
        public string? Sezon { get; set; }

        // transfer, loan, freeTransfer, endOfLoan ...
        [Column("tip")]
        public string Tip { get; set; } = string.Empty;

        // Euro; null: bedel yok ya da bilinmiyor
        [Column("bedel")]
        public long? Bedel { get; set; }
    }

    // Bir yılın Ballon d'Or sıralamasındaki bir aday (028_ballon_dor.sql)
    [Table("ballon_dor_siralamalari")]
    public class BallonDorSiralamasi : BaseModel, IOyuncuKaydi
    {
        string? IOyuncuKaydi.OyuncuKimligi => OyuncuId;

        [PrimaryKey("id", false)]
        public long Id { get; set; }

        [Column("yil")]
        public int Yil { get; set; }

        [Column("sira")]
        public int Sira { get; set; }

        // Veritabanında olmayan oyuncuda null
        [Column("oyuncu_id")]
        public string? OyuncuId { get; set; }

        [Column("puan")]
        public decimal? Puan { get; set; }

        // Sadece 2010-2015 (FIFA Ballon d'Or): oy yüzdesi
        [Column("yuzde")]
        public decimal? Yuzde { get; set; }
    }

    // Top 10'un bir günkü sorusunun şablonu ve değişkeni (029_top10.sql). Uygulamaya kapalıdır.
    [Table("top10_sorulari")]
    public class Top10SorusuKaydi : BaseModel
    {
        [PrimaryKey("oyun_id", true)]
        public string OyunId { get; set; } = string.Empty;

        [Column("tarih")]
        public DateTime Tarih { get; set; }

        [Column("sablon")]
        public string Sablon { get; set; } = string.Empty;

        [Column("anahtar")]
        public string Anahtar { get; set; } = string.Empty;

        [Column("eksen")]
        public string Eksen { get; set; } = string.Empty;

        // Soru bankadan seçildiyse bankadaki satır (053_top10_bankasi.sql); canlı hesapta null
        [Column("banka_id")]
        public string? BankaId { get; set; }
    }

    // Top 10'un bir günkü cevap listesindeki bir satır (029_top10.sql, 055). Uygulamaya kapalıdır.
    // Cevabın kimliği cevap tipine göre tek kolonda durur: oyuncu_id, teknik_direktor_id ya da kulup_id (055 kısıtı).
    [Table("top10_cevaplari")]
    public class Top10Cevabi : BaseModel
    {
        [Column("oyun_id")]
        public string OyunId { get; set; } = string.Empty;

        [Column("sira")]
        public int Sira { get; set; }

        // oyuncu, teknik_direktor ya da kulup (Top10Banka.CevapOyuncu / CevapHoca / CevapKulup)
        [Column("cevap_tipi")]
        public string CevapTipi { get; set; } = Top10Banka.CevapOyuncu;

        [Column("oyuncu_id")]
        public string? OyuncuId { get; set; }

        [Column("teknik_direktor_id")]
        public string? TeknikDirektorId { get; set; }

        [Column("kulup_id")]
        public string? KulupId { get; set; }

        // Cevabın görünen ismi (oyuncu, hoca ya da kulüp); kolon adı 029'dan kaldı
        [Column("oyuncu_isim")]
        public string OyuncuIsim { get; set; } = string.Empty;

        // Hoca ve kulüp listelerinde boş
        [Column("deger")]
        public string Deger { get; set; } = string.Empty;

        // Değerin dil anahtarlı hâli (069, Metinler); Türkçesi eski sürümler için Deger'de
        [Column("deger_metni")]
        public object? DegerMetni { get; set; }

        // Son 10'da satırın sezonu ya da yıl aralığı: "2024/25 · 31 gol", "2021–2024"
        [Column("satir_ipucu")]
        public string? SatirIpucu { get; set; }
    }

    // Top 10 soru bankasının bir listesi (053_top10_bankasi.sql). Uygulamaya kapalıdır.
    [Table("top10_bankasi")]
    public class Top10BankaKaydi : BaseModel
    {
        [PrimaryKey("id", true)]
        public string Id { get; set; } = string.Empty;

        [Column("sablon")]
        public string Sablon { get; set; } = string.Empty;

        [Column("anahtar")]
        public string Anahtar { get; set; } = string.Empty;

        [Column("eksen")]
        public string Eksen { get; set; } = string.Empty;

        [Column("liste_turu")]
        public string ListeTuru { get; set; } = Top10Banka.Sirala;

        [Column("cevap_tipi")]
        public string CevapTipi { get; set; } = Top10Banka.CevapOyuncu;

        [Column("baslik")]
        public string Baslik { get; set; } = string.Empty;

        [Column("alt_baslik")]
        public string? AltBaslik { get; set; }

        // Başlık ve alt başlığın dil anahtarlı hâli (069, Metinler). 069'den önce yazılmış ve o günden beri
        // yenilenmemiş satırda null.
        [Column("baslik_metni")]
        public object? BaslikMetni { get; set; }

        [Column("alt_baslik_metni")]
        public object? AltBaslikMetni { get; set; }

        [Column("satirlar")]
        public List<Top10Banka.Satir> Satirlar { get; set; } = new();

        [Column("icerik_ozeti")]
        public string IcerikOzeti { get; set; } = string.Empty;

        [Column("unlu_sayisi")]
        public int? UnluSayisi { get; set; }

        [Column("kolaylik")]
        public double? Kolaylik { get; set; }

        [Column("durum")]
        public string Durum { get; set; } = Top10Banka.Aday;

        [Column("durum_nedeni")]
        public string? DurumNedeni { get; set; }

        [Column("elle_karar")]
        public bool ElleKarar { get; set; }

        [Column("kaynak")]
        public string Kaynak { get; set; } = Top10Banka.KaynakVeri;

        [Column("kaynak_url")]
        public string? KaynakUrl { get; set; }

        [Column("uretim_tarihi")]
        public DateTime UretimTarihi { get; set; }

        [Column("gecerlilik_bitis")]
        public DateTime? GecerlilikBitis { get; set; }

        [Column("son_yayin_tarihi")]
        public DateTime? SonYayinTarihi { get; set; }
    }

    // Top 10 bankasının bir doldurması (053_top10_bankasi.sql). 18.00 çalışması en son doldurmanın tarihine bakar.
    [Table("top10_banka_doldurmalari")]
    public class Top10BankaDoldurma : BaseModel
    {
        [PrimaryKey("id", false)]
        public long Id { get; set; }

        [Column("zaman")]
        public DateTime Zaman { get; set; }

        [Column("eklenen")]
        public int Eklenen { get; set; }

        [Column("guncellenen")]
        public int Guncellenen { get; set; }

        [Column("baslik_guncellenen")]
        public int BaslikGuncellenen { get; set; }

        [Column("degismeyen")]
        public int Degismeyen { get; set; }

        [Column("korunan")]
        public int Korunan { get; set; }
    }
    // Oyuncunun bir sezonda bir kulüpte bir turnuvadaki istatistiği (049_sezon_istatistikleri.sql). Uygulamaya kapalıdır.
    // Sadece okunur (Top 10 bankasının sezon şablonları). Birincil anahtar oyuncu × sezon × kulüp × turnuva.
    [Table("oyuncu_sezon_istatistikleri")]
    public class SezonIstatistigi : BaseModel, IOyuncuKaydi
    {
        string? IOyuncuKaydi.OyuncuKimligi => OyuncuId;

        [PrimaryKey("oyuncu_id", false)]
        public string OyuncuId { get; set; } = string.Empty;

        // Sezonun başladığı yıl: 2025 = 2025/26
        [Column("sezon")]
        public int Sezon { get; set; }

        // Transfermarkt kulüp kimliği; kulübe kulupler.transfermarkt_id ile bağlanır
        [Column("kulup_tm_id")]
        public int KulupTmId { get; set; }

        [Column("turnuva_id")]
        public string TurnuvaId { get; set; } = string.Empty;

        [Column("mac")]
        public int Mac { get; set; }

        [Column("gol")]
        public int Gol { get; set; }

        [Column("asist")]
        public int Asist { get; set; }

        [Column("dakika")]
        public int Dakika { get; set; }
    }

    // Wikipedia kaynaklı bir Top 10 listesi (050_kaynakli_listeler.sql, Adım 4). Uygulamaya kapalıdır; gece işi sadece
    // okur (bankayı doldururken, Adım 5).
    [Table("top10_kaynak_listeleri")]
    public class Top10KaynakListesiKaydi : BaseModel
    {
        [PrimaryKey("id", false)]
        public string Id { get; set; } = string.Empty;

        // K1 … K11, B2, B3
        [Column("kod")]
        public string Kod { get; set; } = string.Empty;

        [Column("anahtar")]
        public string Anahtar { get; set; } = string.Empty;

        [Column("baslik_degiskeni")]
        public string BaslikDegiskeni { get; set; } = string.Empty;

        [Column("kaynak_url")]
        public string KaynakUrl { get; set; } = string.Empty;

        [Column("cekim_tarihi")]
        public DateTime CekimTarihi { get; set; }

        [Column("satirlar")]
        public List<Top10KaynakSatiri> Satirlar { get; set; } = new();

        // tamam ya da hatali
        [Column("durum")]
        public string Durum { get; set; } = string.Empty;
    }

    // top10_kaynak_listeleri.satirlar jsonb'sinin bir elemanı (kaynakli_listeler.py kayda_yaz)
    public class Top10KaynakSatiri
    {
        [JsonPropertyName("sira")]
        public int Sira { get; set; }

        [JsonPropertyName("cevap_tipi")]
        public string? CevapTipi { get; set; }

        [JsonPropertyName("cevap_id")]
        public string? CevapId { get; set; }

        [JsonPropertyName("kaynak_isim")]
        public string KaynakIsim { get; set; } = string.Empty;

        // Gol, maç ya da ödül puanı; hoca ve kulüp listelerinde null
        [JsonPropertyName("deger")]
        public double? Deger { get; set; }

        // K4 ve K11: oyuncunun maç sayısı (eşitlikte az maç üstte)
        [JsonPropertyName("mac")]
        public int? Mac { get; set; }

        // K7-K10: "2021–2024", "2024/25 · finalist"
        [JsonPropertyName("ipucu")]
        public string? Ipucu { get; set; }

        // HOCA_DONEMLERI (H1): dönemin kesin başlangıç ve bitiş tarihi ("2016-05-27"); sayfada gün-ay-yıl yoksa ya da
        // dönem sürüyorsa null
        [JsonPropertyName("bas_tarih")]
        public string? BasTarih { get; set; }

        [JsonPropertyName("bit_tarih")]
        public string? BitTarih { get; set; }
    }

    // Teknik direktörün ismi (026, 050). Sadece okunur: kaynaklı hoca listelerinin satır isimleri.
    [Table("teknik_direktorler")]
    public class TeknikDirektorIsmi : BaseModel
    {
        [PrimaryKey("id", false)]
        public string Id { get; set; } = string.Empty;

        [Column("isim")]
        public string Isim { get; set; } = string.Empty;
    }

    // Oyuncunun bir sezonda (kulüp) ya da bir turnuvada (milli takım) giydiği forma numarası (057). Sadece okunur:
    // Top 10'un F1-F4 listeleri. data_miner/forma_numaralari.py yazar.
    [Table("oyuncu_forma_numaralari")]
    public class OyuncuFormaNumarasi : BaseModel
    {
        [PrimaryKey("id", false)]
        public string Id { get; set; } = string.Empty;

        // Veritabanında bulunamayan oyuncuda boş
        [Column("oyuncu_id")]
        public string? OyuncuId { get; set; }

        [Column("kaynak_isim")]
        public string KaynakIsim { get; set; } = string.Empty;

        // Kulüpte sezonun başladığı yıl, milli takımda turnuvanın adındaki yıl
        [Column("sezon")]
        public int Sezon { get; set; }

        [Column("kulup_tm_id")]
        public int? KulupTmId { get; set; }

        // Uyruk ("Brazil")
        [Column("milli_takim")]
        public string? MilliTakim { get; set; }

        // DK, EURO, COPA
        [Column("turnuva")]
        public string? Turnuva { get; set; }

        [Column("numara")]
        public int Numara { get; set; }
    }

    // Oyuncunun güncel kulübü, güncel piyasa değeri ve doğum tarihi (015, 032, 049). Top 10'un "şu an" listeleri için
    // sadece okunur; Oyuncu modelinden ayrı tutulur ki bir Oyuncu yazımı bu kolonları boşaltmasın.
    [Table("oyuncular")]
    public class OyuncuGuncelDeger : BaseModel, IOyuncuKaydi
    {
        string? IOyuncuKaydi.OyuncuKimligi => Id;

        [PrimaryKey("id", false)]
        public string Id { get; set; } = string.Empty;

        // Emekli ve kulüpsüz oyuncuda boş
        [Column("guncel_kulup_tm_id")]
        public int? GuncelKulupTmId { get; set; }

        // Euro
        [Column("guncel_piyasa_degeri")]
        public long? GuncelPiyasaDegeri { get; set; }

        [Column("profil_cekim_tarihi")]
        public DateTime? ProfilCekimTarihi { get; set; }

        [Column("dogum_tarihi")]
        public DateTime? DogumTarihi { get; set; }
    }
}
