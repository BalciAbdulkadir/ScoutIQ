using System;
using System.Collections.Generic;
using ScoutIQ.API.Oyunlar;
using Supabase.Postgrest.Attributes;
using Supabase.Postgrest.Models;

namespace ScoutIQ.API.Models
{
    // Oyuncunun bir transferi (004_transferler.sql). Top 10'un transfer soruları için sadece bedelli transferler okunur.
    [Table("transferler")]
    public class TransferKaydi : BaseModel
    {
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
    public class BallonDorSiralamasi : BaseModel
    {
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

    // Top 10'un bir günkü cevap listesindeki bir satır (029_top10.sql). Uygulamaya kapalıdır.
    [Table("top10_cevaplari")]
    public class Top10Cevabi : BaseModel
    {
        [Column("oyun_id")]
        public string OyunId { get; set; } = string.Empty;

        [Column("sira")]
        public int Sira { get; set; }

        [Column("oyuncu_id")]
        public string OyuncuId { get; set; } = string.Empty;

        [Column("oyuncu_isim")]
        public string OyuncuIsim { get; set; } = string.Empty;

        [Column("deger")]
        public string Deger { get; set; } = string.Empty;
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
    public class SezonIstatistigi : BaseModel
    {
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

    // Oyuncunun güncel kulübü, güncel piyasa değeri ve doğum tarihi (015, 032, 049). Top 10'un "şu an" listeleri için
    // sadece okunur; Oyuncu modelinden ayrı tutulur ki bir Oyuncu yazımı bu kolonları boşaltmasın.
    [Table("oyuncular")]
    public class OyuncuGuncelDeger : BaseModel
    {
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
