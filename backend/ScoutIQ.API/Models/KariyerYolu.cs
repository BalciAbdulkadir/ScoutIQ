using System;
using ScoutIQ.API.Oyunlar;
using Supabase.Postgrest.Attributes;
using Supabase.Postgrest.Models;

namespace ScoutIQ.API.Models
{
    // FL Kariyer (Mod 6) tabloları. 066_kariyer_yollari.sql (veri, data_miner/kariyer_yollari.py yazar) ve
    // 067_kariyer_yolu.sql (cevaplar). Hepsi uygulamaya kapalıdır; gece işi secret anahtarla okur ve yazar.

    // Oyuncunun yol özeti: imza (kulüp tm_id'lerinin sırası) ve soru olabilir mi. Yasaklı oyuncuların satırları
    // HepsiniOku'da atılır (IOyuncuKaydi): aday ve kabul edilen olmazlar.
    [Table("kariyer_yolu_ozet")]
    public class KariyerYoluOzet : BaseModel, IOyuncuKaydi
    {
        string? IOyuncuKaydi.OyuncuKimligi => OyuncuId;

        [PrimaryKey("oyuncu_id", false)]
        public string OyuncuId { get; set; } = string.Empty;

        // '418>506>418>631'; durağı olmayan oyuncuda null
        [Column("imza")]
        public string? Imza { get; set; }

        [Column("uygun")]
        public bool Uygun { get; set; }
    }

    // Yolun bir durağı, eskiden yeniye (sira 1'den)
    [Table("kariyer_yollari")]
    public class KariyerYolDuragi : BaseModel
    {
        [Column("oyuncu_id")]
        public string OyuncuId { get; set; } = string.Empty;

        [Column("sira")]
        public int Sira { get; set; }

        // A takımın Transfermarkt id'si (kariyer_kulupleri.tm_id)
        [Column("kulup_tm_id")]
        public int KulupTmId { get; set; }

        [Column("baslangic_yili")]
        public int? BaslangicYili { get; set; }

        // Süren durakta null
        [Column("bitis_yili")]
        public int? BitisYili { get; set; }

        [Column("kiralik")]
        public bool Kiralik { get; set; }
    }

    [Table("kariyer_kulupleri")]
    public class KariyerKulubu : BaseModel
    {
        [PrimaryKey("tm_id", false)]
        public int TmId { get; set; }

        [Column("isim")]
        public string Isim { get; set; } = string.Empty;

        // Yoksa null (uygulama tebeşir arma çizer)
        [Column("logo_url")]
        public string? LogoUrl { get; set; }
    }

    // Soru oyuncusunun ipuçları için okunan kolonlar (oyuncular)
    [Table("oyuncular")]
    public class KariyerOyuncusu : BaseModel
    {
        [PrimaryKey("id", false)]
        public string Id { get; set; } = string.Empty;

        [Column("isim")]
        public string Isim { get; set; } = string.Empty;

        // Transfermarkt'taki İngilizce ülke adı (Logolar.Bayrak bunu bayrağa çevirir)
        [Column("uyruk")]
        public string? Uyruk { get; set; }

        [Column("dogum_tarihi")]
        public DateTime? DogumTarihi { get; set; }
    }

    // Kariyer sorusunun cevabı ve ipuçları (067). Soru verisinde yoktur: cevap kariyer_cevap'ta, ipuçları kariyer_ipucu'nda
    // sunucuda okunur. kabul_edilen üretimde sabitlenir: oyuncu sonra transfer olursa eski soru bozulmaz.
    [Table("kariyer_yolu_cevaplari")]
    public class KariyerYoluCevabi : BaseModel
    {
        [Column("oyun_id")]
        public string OyunId { get; set; } = string.Empty;

        // Sorunun oyundaki sırası, 0'dan başlar (soru verisindeki index)
        [Column("soru_index")]
        public int SoruIndex { get; set; }

        // Asıl cevap (bitişte bu gösterilir)
        [Column("oyuncu_id")]
        public string OyuncuId { get; set; } = string.Empty;

        // Aynı imzalı bütün oyuncular (asıl cevap dahil), yasaklılar hariç
        [Column("kabul_edilen")]
        public string[] KabulEdilen { get; set; } = Array.Empty<string>();

        [Column("uyruk")]
        public string? Uyruk { get; set; }

        [Column("bayrak_url")]
        public string? BayrakUrl { get; set; }

        [Column("dogum_yili")]
        public short? DogumYili { get; set; }

        [Column("bas_harfler")]
        public string? BasHarfler { get; set; }
    }
}
