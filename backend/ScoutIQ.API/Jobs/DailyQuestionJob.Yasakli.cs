using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using ScoutIQ.API.Models;
using ScoutIQ.API.Oyunlar;
using static Supabase.Postgrest.Constants;

namespace ScoutIQ.API.Jobs
{
    // Yasaklı içerik (058_yasakli_icerik.sql, Oyunlar/YasakliIcerik.cs). Bir kez okunur ve bütün okumalarda kullanılır.
    // Okunamazsa hata fırlatılır: oyunlar yasaklı içerik süzülmeden üretilmez. Üretim çalışması bunu en başta çağırır
    // (UretimCalismasi); komut satırı komutları ilk okumada kendiliğinden okur.
    public partial class DailyQuestionJob
    {
        private YasakliIcerik? _yasakli;

        public async Task<YasakliIcerik> YasakliIcerigiOku()
        {
            if (_yasakli != null) return _yasakli;

            List<string> idler;
            List<string> ulkeler;
            try
            {
                var cevap = await _supabaseClient.Rpc("yasakli_oyuncu_idleri", null);
                idler = KimlikleriCoz(cevap.Content);
                ulkeler = (await _supabaseClient.From<YasakliUlke>().Select("ulke").Get()).Models.Select(u => u.Ulke).ToList();
            }
            catch (Exception ex)
            {
                throw new InvalidOperationException(
                    $"Yasaklı içerik okunamadı (058_yasakli_icerik.sql çalıştırıldı mı?): {ex.Message}", ex);
            }

            // Kaynaklı Top 10 listelerinde cevabı eşleşmemiş satırlar isimle karşılaştırılır
            var isimler = new List<string>();
            if (idler.Count > 0)
            {
                try
                {
                    isimler = (await _supabaseClient.From<Oyuncu>().Select("id, isim")
                            .Filter("id", Operator.In, idler.Cast<object>().ToList()).Get()).Models
                        .Select(o => o.Isim).ToList();
                }
                catch (Exception ex)
                {
                    throw new InvalidOperationException($"Yasaklı oyuncuların isimleri okunamadı: {ex.Message}", ex);
                }
            }

            _yasakli = new YasakliIcerik(idler, ulkeler, isimler);
            Console.WriteLine($"Yasaklı içerik: {idler.Count} oyuncu, {ulkeler.Count} ülke ({string.Join(", ", ulkeler)}).");
            return _yasakli;
        }

        private Task<YasakliIcerik> Yasakli() => YasakliIcerigiOku();

        // yasakli_oyuncu_idleri() (setof uuid) cevabı: ["uuid", ...] ya da [{"yasakli_oyuncu_idleri": "uuid"}, ...]
        public static List<string> KimlikleriCoz(string? json)
        {
            if (json == null) throw new InvalidOperationException("yasakli_oyuncu_idleri boş cevap döndü.");
            using var belge = JsonDocument.Parse(json);
            if (belge.RootElement.ValueKind != JsonValueKind.Array)
                throw new InvalidOperationException($"yasakli_oyuncu_idleri dizi döndürmedi: {json}");
            var idler = new List<string>();
            foreach (var e in belge.RootElement.EnumerateArray())
            {
                var deger = e.ValueKind == JsonValueKind.Object ? e.EnumerateObject().First().Value : e;
                idler.Add(deger.GetString() ?? throw new InvalidOperationException($"yasakli_oyuncu_idleri: geçersiz satır {e}"));
            }
            return idler;
        }
    }
}
