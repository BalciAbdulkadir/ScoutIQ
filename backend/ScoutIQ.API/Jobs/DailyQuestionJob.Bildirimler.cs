using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using ScoutIQ.API.Models;
using ScoutIQ.API.Oyunlar;
using static Supabase.Postgrest.Constants;

namespace ScoutIQ.API.Jobs
{
    // Eksik oyuncu / hatalı liste bildirimleri (056_cevap_bildirimleri.sql): haftalık rapor ve kararlar.
    // Rapor ve CSV kuralları Oyunlar/BildirimRaporu.cs'de.
    public partial class DailyQuestionJob
    {
        // dotnet run -- --bildirim-raporu [--cikti bildirimler.csv]: durumu yeni olan bildirimler, ön kontrolüyle
        public async Task BildirimRaporu(string csvYolu)
        {
            var cevap = await _supabaseClient.Rpc("cevap_bildirimleri_raporu", null);
            var bildirimler = Oyunlar.BildirimRaporu.JsonOku(cevap.Content);
            var gruplar = Oyunlar.BildirimRaporu.Grupla(bildirimler);

            Console.WriteLine($"\nBildirim raporu: {bildirimler.Count} yeni bildirim, {gruplar.Count} farklı (oyun, yer, oyuncu).");
            foreach (var satir in Oyunlar.BildirimRaporu.EkranSatirlari(gruplar)) Console.WriteLine(satir);

            // Yasaklı içerik (058) ayrı sayılır: yasaklı oyuncu için gelen bildirim kabul edilmez; Top 10 bankasında yasaklı
            // içerik nedeniyle reddedilmiş listeler de ayrı yazılır
            var yasakli = await Yasakli();
            int yasakliBildirim = bildirimler.Count(b => yasakli.OyuncuYasakli(b.OyuncuId) || yasakli.IsimYasakli(b.SerbestMetin));
            int yasakliListe = (await Top10BankasiniOku()).Count(b => b.DurumNedeni == YasakliIcerik.Neden);
            Console.WriteLine($"Yasaklı içerik: yasaklı oyuncu için {yasakliBildirim} bildirim (kabul edilmez); Top 10 bankasında " +
                              $"yasaklı içerik nedeniyle reddedilen {yasakliListe} liste.");

            File.WriteAllText(csvYolu, Oyunlar.BildirimRaporu.CsvYaz(gruplar), Top10Csv.BomluUtf8);
            Console.WriteLine($"\nCSV yazıldı: {Path.GetFullPath(csvYolu)}");
            Console.WriteLine("'karar' sütununa kabul ya da red, istersen 'not' sütununa karar notu yazıp kaydet, sonra: --bildirim-karar <dosya>");
            Console.WriteLine("Kabul edilen veri eksikleri ayın 'veri düzeltmeleri' SQL dosyasında toplanır; geçmiş skorlar değişmez.");
        }

        // dotnet run -- --bildirim-karar bildirimler.csv: CSV'deki kabul / red kararlarını ve karar notlarını yazar.
        // Boş karar atlanır. Daha önce karar verilmiş bildirimin kararı değiştirilebilir (değişen yazılır).
        public async Task<bool> BildirimKarar(string dosya)
        {
            var (kararlar, hatalar) = Oyunlar.BildirimRaporu.KararOku(File.ReadAllText(dosya));
            foreach (var h in hatalar) Console.WriteLine($"HATA: {h}");
            if (kararlar.Count == 0)
            {
                Console.WriteLine("Bildirim kararı: dosyada uygulanacak karar yok.");
                return hatalar.Count == 0;
            }

            var mevcut = new Dictionary<string, CevapBildirimi>();
            foreach (var parca in kararlar.Select(k => (object)k.Id).Chunk(YazmaParcasi))
            foreach (var b in (await _supabaseClient.From<CevapBildirimi>().Filter("id", Operator.In, parca.ToList()).Get()).Models)
                mevcut[b.Id] = b;

            var simdi = DateTime.UtcNow;
            var degisen = new List<CevapBildirimi>();
            foreach (var k in kararlar)
            {
                if (!mevcut.TryGetValue(k.Id, out var kayit))
                {
                    Console.WriteLine($"Uyarı: {k.Id} bildirimlerde yok, atlandı.");
                    continue;
                }
                if (kayit.Durum == k.Durum && kayit.KararNotu == k.Not) continue;
                kayit.Durum = k.Durum;
                kayit.KararNotu = k.Not;
                kayit.KararZamani = simdi;
                degisen.Add(kayit);
            }

            for (int i = 0; i < degisen.Count; i += YazmaParcasi)
                await _supabaseClient.From<CevapBildirimi>().Upsert(degisen.Skip(i).Take(YazmaParcasi).ToList());

            Console.WriteLine($"Bildirim kararı: dosyada {kararlar.Count} karar, değişen {degisen.Count} " +
                              $"({degisen.Count(d => d.Durum == Oyunlar.BildirimRaporu.Kabul)} kabul, " +
                              $"{degisen.Count(d => d.Durum == Oyunlar.BildirimRaporu.Red)} red).");
            return hatalar.Count == 0;
        }
    }
}
