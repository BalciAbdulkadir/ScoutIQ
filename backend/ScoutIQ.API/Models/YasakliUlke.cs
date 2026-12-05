using Supabase.Postgrest.Attributes;
using Supabase.Postgrest.Models;

namespace ScoutIQ.API.Models
{
    // Başlık olamayan ülke (058_yasakli_icerik.sql): milli takımı, kulüpleri ve ligi hiçbir oyunda başlık, kategori ya da
    // soru olmaz. Oyuncuları etkilemez. Uygulamaya kapalıdır (RLS, politika yok), gece işi secret anahtarla okur.
    [Table("yasakli_ulkeler")]
    public class YasakliUlke : BaseModel
    {
        [PrimaryKey("ulke", true)]
        public string Ulke { get; set; } = string.Empty;
    }
}
