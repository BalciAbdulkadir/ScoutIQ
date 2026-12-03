using System;
using System.Collections.Generic;
using System.Text.Json.Serialization;
using Supabase.Postgrest.Attributes;
using Supabase.Postgrest.Models;

namespace ScoutIQ.API.Models
{
    // gunluk_oyunlar'daki geçmiş bir Izgara tahtası, sadece tekrar kuralı için okunur (IzgaraSoruSecici.Gecmis).
    // soru_verisi'nden yalnızca başlıkların tipi ve Transfermarkt ID'si gerekir.
    [Table("gunluk_oyunlar")]
    public class IzgaraOyunKaydi : BaseModel
    {
        [PrimaryKey("id", false)]
        public string Id { get; set; } = string.Empty;

        [Column("oyun_tipi")]
        public string OyunTipi { get; set; } = string.Empty;

        [Column("tarih")]
        public DateTime Tarih { get; set; }

        [Column("soru_verisi")]
        public IzgaraTahtaKaydi? SoruVerisi { get; set; }
    }

    public class IzgaraTahtaKaydi
    {
        [JsonPropertyName("satirlar")]
        public List<IzgaraBaslikKaydi> Satirlar { get; set; } = new();

        [JsonPropertyName("sutunlar")]
        public List<IzgaraBaslikKaydi> Sutunlar { get; set; } = new();
    }

    public class IzgaraBaslikKaydi
    {
        [JsonPropertyName("tip")]
        public string Tip { get; set; } = string.Empty;

        [JsonPropertyName("tm_id")]
        public string TmId { get; set; } = string.Empty;
    }
}
