using System.Collections.Generic;
using Supabase.Postgrest.Attributes;
using Supabase.Postgrest.Models;

namespace ScoutIQ.API.Models
{
    // Bingo ve Izgara'nın başarı kategorileri (054_izgara_yeni_basliklar.sql). Tek kaynak budur.
    // Uygulamaya kapalıdır, sadece gece işi okur.
    [Table("basari_kategorileri")]
    public class BasariKategorisi : BaseModel
    {
        [PrimaryKey("anahtar", true)]
        public string Anahtar { get; set; } = string.Empty;

        [Column("isim")]
        public string Isim { get; set; } = string.Empty;

        // oyuncu_basarilari.baslik değerleri ("UEFA Champions League winner" ...)
        [Column("tm_basliklari")]
        public List<string> TmBasliklari { get; set; } = new();

        [Column("sira")]
        public int Sira { get; set; }
    }

    // oyuncular.uyruk -> kıta (054). Uygulamaya kapalıdır, sadece gece işi ve Izgara'nın cevap kontrolü okur.
    [Table("ulke_kitalari")]
    public class UlkeKitasi : BaseModel
    {
        [PrimaryKey("ulke", true)]
        public string Ulke { get; set; } = string.Empty;

        [Column("kita")]
        public string Kita { get; set; } = string.Empty;
    }
}
