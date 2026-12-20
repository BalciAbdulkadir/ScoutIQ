using System;
using Supabase.Postgrest.Attributes;
using Supabase.Postgrest.Models;

namespace ScoutIQ.API.Models
{
    // Eksik oyuncu / hatalı liste bildirimi (056_cevap_bildirimleri.sql). Uygulamaya kapalıdır: satırları cevap_bildir
    // ekler, backend sadece --bildirim-karar ile durum, karar notu ve karar zamanını yazar. Bütün kolonlar burada olduğu
    // için kaydın tamamı geri yazılabilir (Upsert diğer kolonları değiştirmez).
    [Table("cevap_bildirimleri")]
    public class CevapBildirimi : BaseModel
    {
        [PrimaryKey("id", true)]
        public string Id { get; set; } = string.Empty;

        // Bildiren hesabını sildiyse boştur (071)
        [Column("kullanici_id")]
        public string? KullaniciId { get; set; }

        [Column("oyun_id")]
        public string OyunId { get; set; } = string.Empty;

        [Column("oyun_tipi")]
        public string OyunTipi { get; set; } = string.Empty;

        [Column("yer")]
        public int? Yer { get; set; }

        [Column("oyuncu_id")]
        public string? OyuncuId { get; set; }

        [Column("serbest_metin")]
        public string? SerbestMetin { get; set; }

        [Column("kullanici_notu")]
        public string? KullaniciNotu { get; set; }

        [Column("olusturma_zamani")]
        public DateTime OlusturmaZamani { get; set; }

        // yeni / kabul / red
        [Column("durum")]
        public string Durum { get; set; } = "yeni";

        [Column("karar_notu")]
        public string? KararNotu { get; set; }

        [Column("karar_zamani")]
        public DateTime? KararZamani { get; set; }
    }
}
