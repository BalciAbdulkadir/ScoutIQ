using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Supabase.Postgrest;
using Supabase.Postgrest.Interfaces;
using Supabase.Postgrest.Models;
using static Supabase.Postgrest.Constants;

namespace ScoutIQ.API.Jobs
{
    // Büyük tabloları (oyuncu_sezon_istatistikleri, kariyer_gecmisi, transferler, oyuncular ...) sayfa sayfa okuyan ortak okuyucu.
    //   - Sıralama tekil ve sabittir: birincil anahtarın bütün kolonları, verilen sırayla, artan.
    //   - Sayfa numarasıyla (offset) değil, son okunan anahtardan devam edilir (keyset). Offset'li okuma büyük sezon
    //     sorgularında satır kaçırıyordu (Bingo-1 önizlemesi, 4 Aralık 2026).
    //   - Okuma bitince aynı filtreyle count sorgusu yapılır; okunan satır sayısı tutmazsa hata verilir, sessizce devam edilmez.
    // Çok kolonlu anahtarda devam koşulu (a, b, c) > (x, y, z) PostgREST'te or ile yazılır:
    //   a >= x ve (a > x veya (a = x ve b > y) veya (a = x ve b = y ve c > z))
    // İlk kolondaki ">=" koşulu sonucu değiştirmez, veritabanının birincil anahtar dizinini kullanabilmesi içindir.
    public class SayfaliOkuyucu
    {
        public const int SayfaBoyutu = 1000; // Supabase tek istekte en fazla 1000 satır döndürür

        // Birincil anahtarın bir kolonu ve satırdaki değeri (metin olarak; sayılar InvariantCulture ile)
        public record Kolon<T>(string Ad, Func<T, string> Deger);

        private readonly Supabase.Client _client;

        public SayfaliOkuyucu(Supabase.Client client)
        {
            _client = client;
        }

        // kolonlar: okunacak kolonlar, anahtar kolonlarını içermelidir. anahtar: birincil anahtarın bütün kolonları.
        // filtre: okumayı daraltan koşullar (or kullanmamalı: devam koşulu or ile yazılır).
        public Task<List<T>> Oku<T>(string kolonlar, IReadOnlyList<Kolon<T>> anahtar,
            Func<IPostgrestTable<T>, IPostgrestTable<T>>? filtre = null) where T : BaseModel, new()
        {
            if (anahtar.Count == 0) throw new ArgumentException("Anahtar kolonu verilmedi.", nameof(anahtar));

            IPostgrestTable<T> Tablo() => filtre == null ? _client.From<T>() : filtre(_client.From<T>());

            return Oku(
                async son =>
                {
                    var sorgu = Tablo().Select(kolonlar);
                    if (son != null) sorgu = DevamKosulu(sorgu, anahtar.Select(k => k.Ad).ToList(), son);
                    foreach (var k in anahtar) sorgu = sorgu.Order(k.Ad, Ordering.Ascending);
                    return (await sorgu.Limit(SayfaBoyutu).Get()).Models;
                },
                () => Tablo().Count(CountType.Exact),
                satir => anahtar.Select(k => k.Deger(satir)).ToList(),
                TabloAdi<T>());
        }

        // Okuma döngüsü (veritabanından bağımsız, test edilir): son anahtardan sonraki sayfa istenir, sayfa dolu değilse
        // biter; sonra count ile karşılaştırılır. Bir sayfa önceki sayfayla aynı anahtarı taşıyorsa (devam koşulu
        // uygulanmadıysa) hata verilir: döngü aynı sayfayı sonsuza kadar okumaz.
        public static async Task<List<T>> Oku<T>(Func<IReadOnlyList<string>?, Task<List<T>>> sayfaGetir, Func<Task<int>> say,
            Func<T, IReadOnlyList<string>> anahtar, string ad)
        {
            static string Metin(IReadOnlyList<string> a) => string.Join("\u001f", a);

            var tumu = new List<T>();
            IReadOnlyList<string>? son = null;
            var oncekiSayfa = new HashSet<string>();
            while (true)
            {
                var sayfa = await sayfaGetir(son);
                var buSayfa = new HashSet<string>();
                foreach (var satir in sayfa)
                {
                    var a = Metin(anahtar(satir));
                    if (oncekiSayfa.Contains(a) || !buSayfa.Add(a))
                        throw new InvalidOperationException($"{ad}: aynı anahtar iki kez okundu ({a.Replace('\u001f', ',')}), " +
                                                            "sayfa son okunan anahtardan devam etmedi.");
                }
                tumu.AddRange(sayfa);
                if (sayfa.Count < SayfaBoyutu) break;
                son = anahtar(sayfa[^1]);
                oncekiSayfa = buSayfa;
            }

            int beklenen = await say();
            if (beklenen != tumu.Count)
                throw new InvalidOperationException(
                    $"{ad}: {tumu.Count} satır okundu ama aynı filtreyle {beklenen} satır var (veri okunurken değişmiş ya da okuma eksik).");
            return tumu;
        }

        // (k1, ..., kn) > (v1, ..., vn) koşulu
        public static IPostgrestTable<T> DevamKosulu<T>(IPostgrestTable<T> sorgu, IReadOnlyList<string> kolonlar,
            IReadOnlyList<string> son) where T : BaseModel, new()
        {
            if (kolonlar.Count == 1) return sorgu.Filter(kolonlar[0], Operator.GreaterThan, son[0]);

            var secenekler = new List<IPostgrestQueryFilter>();
            for (int i = 0; i < kolonlar.Count; i++)
            {
                var esitler = Enumerable.Range(0, i)
                    .Select(j => (IPostgrestQueryFilter)new QueryFilter(kolonlar[j], Operator.Equals, OrDegeri(son[j])))
                    .Append(new QueryFilter(kolonlar[i], Operator.GreaterThan, OrDegeri(son[i])))
                    .ToList();
                secenekler.Add(esitler.Count == 1 ? esitler[0] : new QueryFilter(Operator.And, esitler));
            }
            return sorgu.Filter(kolonlar[0], Operator.GreaterThanOrEqual, son[0]).Or(secenekler);
        }

        // or içindeki değer: PostgREST'in ayırıcı karakterlerini (virgül, nokta, parantez, iki nokta, tırnak, boşluk) ya da
        // boş metni içeren değer çift tırnağa alınır; tırnak ve ters bölü kaçırılır. İstemci or değerlerini kendisi tırnaklamıyor.
        public static string OrDegeri(string deger)
        {
            bool tirnak = deger.Length == 0 || deger.Any(c => c is ',' or '.' or ':' or '(' or ')' or '"' or '\\' || char.IsWhiteSpace(c));
            return tirnak ? $"\"{deger.Replace("\\", "\\\\").Replace("\"", "\\\"")}\"" : deger;
        }

        private static string TabloAdi<T>() =>
            (Attribute.GetCustomAttribute(typeof(T), typeof(Supabase.Postgrest.Attributes.TableAttribute))
                as Supabase.Postgrest.Attributes.TableAttribute)?.Name ?? typeof(T).Name;
    }
}
