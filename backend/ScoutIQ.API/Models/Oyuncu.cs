using ScoutIQ.API.Oyunlar;
using Supabase.Postgrest.Attributes;
using Supabase.Postgrest.Models;

namespace ScoutIQ.API.Models
{
    [Table("oyuncular")]
    public class Oyuncu : BaseModel, IOyuncuKaydi
    {
        string? IOyuncuKaydi.OyuncuKimligi => Id;

        [PrimaryKey("id", false)]
        public string Id { get; set; } = string.Empty;

        [Column("isim")]
        public string Isim { get; set; } = string.Empty;

        [Column("toplam_bonservis")]
        public long ToplamBonservis { get; set; }

        // Transfermarkt'taki fotoğrafın adresi, fotoğrafı olmayan oyuncularda null
        [Column("foto_url")]
        public string? FotoUrl { get; set; }

        // Soru havuzundaki kademe: unlu, bilinen, diger, cevap ya da null (data_miner/kademeler.py)
        [Column("kademe")]
        public string? Kademe { get; set; }

        // Elle düzeltme: doluysa kademe yerine bu geçerlidir
        [Column("kademe_override")]
        public string? KademeOverride { get; set; }

        // 0-1 arası bilinirlik skoru, sadece soru havuzundaki oyuncularda doludur (data_miner/kademeler.py)
        [Column("bilinirlik")]
        public float? Bilinirlik { get; set; }

        // Transfermarkt'taki İngilizce ülke adı (ör. "Spain"); çifte uyrukta birincil uyruk
        [Column("uyruk")]
        public string? Uyruk { get; set; }

        // Transfermarkt kimliği; 'wd:' ile başlıyorsa oyuncu Transfermarkt'ta yoktur (kimliksiz_oyuncu_ekle.py)
        [Column("transfermarkt_id")]
        public string? TransfermarktId { get; set; }
    }
}
