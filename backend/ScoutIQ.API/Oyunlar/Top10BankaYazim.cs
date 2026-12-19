using System;
using System.Collections.Generic;
using System.Linq;
using ScoutIQ.API.Models;

namespace ScoutIQ.API.Oyunlar
{
    // Top 10 bankası doldurmasında Top10Banka.Birlestir kararlarını yazılacak satırlara çevirir (veritabanına dokunmaz):
    //   - Ekle: yeni satır, elle karar yok.
    //   - Guncelle: yeni içerik ve yeniden hesaplanan durum; elle karar silinir (içerik değiştiği için).
    //   - DegerGuncelle: oyuncular ve sıraları aynı, değerler değişti: satırlar, başlık, ünlü sayısı ve geçerlilik sonu
    //     yazılır; elle karar varsa durum ve elle karar korunur, yoksa durum yeniden hesaplanır.
    //   - BaslikGuncelle: sadece başlık, alt başlık ve satırların dil anahtarları değişir; durum ve elle karar korunur.
    //   - Degismedi ve BaslikGuncelle'de geçerlilik sonu (P şablonlarında üretimden 30 gün) değiştiyse yenisi yazılır:
    //     içeriği aynı kalan "şu an" listesi süresi dolup bankadan düşmesin.
    //   - Degismedi / Korunan ve üreticisi olmayan satırlar (elle listeler): sadece geçmişte (top10_sorulari) daha yeni
    //     bir yayın varsa son_yayin_tarihi işaretlenir.
    //   - Yasaklı içerik (058): son hâliyle yasaklı oyuncu satırı olan ya da konusu yasaklı ülke olan her satır (elle
    //     onaylı, korunan ya da üreticisi olmayan da) red / YasakliIcerik.Neden yazılır; elle onay bunu ezmez.
    //     Yasak kalkınca (ör. oyuncu yasakli_oyuncular'dan çıkarıldı) üreticisi olan satırın durumu yeniden hesaplanır.
    public static class Top10BankaYazim
    {
        // Gece işinin bankadan seçtiği listenin top10_cevaplari satırları (055). Cevabın kimliği cevap tipine göre kendi
        // kolonuna yazılır. Kimliği boş satır bankada onaylanamaz (Top10Banka.Kontrol reddeder); yine de gelirse yazılmaz.
        public static List<Top10Cevabi> Cevaplar(string oyunId, Top10BankaKaydi kayit) => kayit.Satirlar
            .OrderBy(s => s.Sira)
            .Select(s =>
            {
                var id = s.CevapId ?? throw new InvalidOperationException(
                    $"Top 10 bankasındaki '{kayit.Baslik}' listesinin {s.Sira}. satırının cevap kimliği yok");
                return new Top10Cevabi
                {
                    OyunId = oyunId,
                    Sira = s.Sira,
                    CevapTipi = kayit.CevapTipi,
                    OyuncuId = kayit.CevapTipi == Top10Banka.CevapOyuncu ? id : null,
                    TeknikDirektorId = kayit.CevapTipi == Top10Banka.CevapHoca ? id : null,
                    KulupId = kayit.CevapTipi == Top10Banka.CevapKulup ? id : null,
                    OyuncuIsim = s.Isim,
                    Deger = s.Deger ?? "",
                    DegerMetni = s.DegerAnahtarli,
                    SatirIpucu = s.SatirIpucu,
                };
            })
            .ToList();

        // Uygulamaya giden soru verisi (oyun_ac): başlık, liste türü, cevap tipi ve her satırın ipuçları. Satırda bayrak
        // (uyruk varsa), şablonun değeri görünürse değer, son 10'da sezon ya da yıl aralığı (ipucu). Cevabın kimliği ve
        // ismi yazılmaz (CLAUDE.md madde 16). *_metni alanları dil anahtarlarıdır (Metinler), yeni sürüm bunları okur;
        // Türkçe alanlar eski sürümler içindir. 069'den önce üretilmiş banka satırında anahtar yoktur, alan yazılmaz.
        public static Dictionary<string, object?> SoruVerisi(Top10BankaKaydi kayit)
        {
            bool degerIpucu = Top10Banka.Sablonlar.TryGetValue(kayit.Sablon, out var ayar) && ayar.DegerGorunur;
            var veri = new Dictionary<string, object?>
            {
                ["sablon"] = kayit.Sablon,
                ["baslik"] = kayit.Baslik,
                ["alt_baslik"] = kayit.AltBaslik,
                ["liste_turu"] = kayit.ListeTuru,
                ["cevap_tipi"] = kayit.CevapTipi,
                ["satirlar"] = kayit.Satirlar.OrderBy(s => s.Sira).Select(s =>
                {
                    var satir = new Dictionary<string, object?>
                    {
                        ["sira"] = s.Sira,
                        ["ulke"] = s.Uyruk,
                        ["bayrak"] = s.Uyruk == null ? null : Logolar.Bayrak(s.Uyruk),
                    };
                    if (degerIpucu && s.Deger != null) satir["deger"] = s.Deger;
                    if (degerIpucu && s.DegerAnahtarli != null) satir["deger_metni"] = s.DegerAnahtarli;
                    if (s.SatirIpucu != null) satir["ipucu"] = s.SatirIpucu;
                    if (s.IpucuAnahtarli != null) satir["ipucu_metni"] = s.IpucuAnahtarli;
                    return satir;
                }).ToList(),
            };
            if (kayit.BaslikMetni != null) veri["baslik_metni"] = kayit.BaslikMetni;
            if (kayit.AltBaslikMetni != null) veri["alt_baslik_metni"] = kayit.AltBaslikMetni;
            return veri;
        }

        public static Top10BankaKaydi Kayit(Top10Banka.Liste l, string id, DateTime uretim, DateTime? sonYayin) => new()
        {
            Id = id,
            Sablon = l.Sablon,
            Anahtar = l.Anahtar,
            Eksen = l.Eksen,
            ListeTuru = l.ListeTuru,
            CevapTipi = l.CevapTipi,
            Baslik = l.Baslik,
            AltBaslik = l.AltBaslik,
            BaslikMetni = l.BaslikAnahtarli,
            AltBaslikMetni = l.AltBaslikAnahtarli,
            Satirlar = l.Satirlar,
            IcerikOzeti = l.IcerikOzeti,
            UnluSayisi = l.UnluSayisi,
            Kolaylik = l.Kolaylik == null ? null : Math.Round(l.Kolaylik.Value, 1),
            Durum = l.Durum,
            DurumNedeni = l.DurumNedeni,
            ElleKarar = false,
            Kaynak = l.Kaynak,
            KaynakUrl = l.KaynakUrl,
            UretimTarihi = uretim,
            GecerlilikBitis = l.GecerlilikBitis,
            SonYayinTarihi = sonYayin,
        };

        // mevcut: bankadaki satırlar (değiştirilebilir; dönen listede aynı nesneler olabilir). yeniId: yeni satırın kimliği.
        // YayinIsaretlenen: sadece yayın tarihi işaretlenen satır sayısı.
        public static (List<Top10BankaKaydi> Yazilacak, int YayinIsaretlenen) Yazilacaklar(
            IEnumerable<Top10Banka.Karar> kararlar, IEnumerable<Top10BankaKaydi> mevcut,
            IReadOnlyDictionary<(string, string), DateTime> yayinlar, DateTime uretim, Func<string> yeniId,
            YasakliIcerik? yasakli = null)
        {
            var mevcutListe = mevcut.ToList();
            var mevcutSozluk = mevcutListe.ToDictionary(m => m.Id);
            DateTime? Yayin(string sablon, string anahtar, DateTime? kayitli) =>
                Top10Banka.EnGec(kayitli, yayinlar.TryGetValue((sablon, anahtar), out var g) ? g : null);

            var yazilacak = new List<Top10BankaKaydi>();
            foreach (var k in kararlar)
            {
                var m = k.Mevcut == null ? null : mevcutSozluk[k.Mevcut.Id];
                switch (k.Islem)
                {
                    case Top10Banka.Islem.Ekle:
                        yazilacak.Add(Kayit(k.Liste, yeniId(), uretim, Yayin(k.Liste.Sablon, k.Liste.Anahtar, null)));
                        break;
                    case Top10Banka.Islem.Guncelle:
                        yazilacak.Add(Kayit(k.Liste, m!.Id, uretim, Yayin(m.Sablon, m.Anahtar, m.SonYayinTarihi)));
                        break;
                    case Top10Banka.Islem.DegerGuncelle:
                        m!.Satirlar = k.Liste.Satirlar;
                        m.IcerikOzeti = k.Liste.IcerikOzeti;
                        m.Baslik = k.Liste.Baslik;
                        m.AltBaslik = k.Liste.AltBaslik;
                        m.BaslikMetni = k.Liste.BaslikAnahtarli;
                        m.AltBaslikMetni = k.Liste.AltBaslikAnahtarli;
                        m.UnluSayisi = k.Liste.UnluSayisi;
                        m.Kolaylik = k.Liste.Kolaylik == null ? null : Math.Round(k.Liste.Kolaylik.Value, 1);
                        m.GecerlilikBitis = k.Liste.GecerlilikBitis;
                        m.UretimTarihi = uretim;
                        if (!m.ElleKarar)
                        {
                            m.Durum = k.Liste.Durum;
                            m.DurumNedeni = k.Liste.DurumNedeni;
                        }
                        m.SonYayinTarihi = Yayin(m.Sablon, m.Anahtar, m.SonYayinTarihi);
                        yazilacak.Add(m);
                        break;
                    case Top10Banka.Islem.BaslikGuncelle:
                        m!.Baslik = k.Liste.Baslik;
                        m.AltBaslik = k.Liste.AltBaslik;
                        m.BaslikMetni = k.Liste.BaslikAnahtarli;
                        m.AltBaslikMetni = k.Liste.AltBaslikAnahtarli;
                        m.Satirlar = k.Liste.Satirlar;  // içerik özeti aynı: dil anahtarları (ve varsa isim düzeltmesi) değişir
                        m.GecerlilikBitis = k.Liste.GecerlilikBitis;
                        m.SonYayinTarihi = Yayin(m.Sablon, m.Anahtar, m.SonYayinTarihi);
                        yazilacak.Add(m);
                        break;
                    case Top10Banka.Islem.Degismedi when m!.GecerlilikBitis?.Date != k.Liste.GecerlilikBitis?.Date:
                        m.GecerlilikBitis = k.Liste.GecerlilikBitis;
                        m.SonYayinTarihi = Yayin(m.Sablon, m.Anahtar, m.SonYayinTarihi);
                        yazilacak.Add(m);
                        break;
                }
            }

            var yazilanIdler = yazilacak.Select(y => y.Id).ToHashSet();
            int isaretlenen = 0;
            foreach (var m in mevcutListe.Where(m => !yazilanIdler.Contains(m.Id)))
            {
                var yayin = Yayin(m.Sablon, m.Anahtar, m.SonYayinTarihi);
                if (yayin == m.SonYayinTarihi) continue;
                m.SonYayinTarihi = yayin;
                yazilacak.Add(m);
                isaretlenen++;
            }

            if (yasakli != null) YasakliIsaretle(yazilacak, mevcutListe, kararlar, yasakli);
            return (yazilacak, isaretlenen);
        }

        // Yazılacak satırların ve bankadaki öteki satırların son hâline yasaklı içerik kuralını uygular (yukarıdaki not)
        private static void YasakliIsaretle(List<Top10BankaKaydi> yazilacak, List<Top10BankaKaydi> mevcut,
            IEnumerable<Top10Banka.Karar> kararlar, YasakliIcerik yasakli)
        {
            var yazilanlar = yazilacak.ToDictionary(y => y.Id);
            var yeniListeler = kararlar.Where(k => k.Mevcut != null).ToDictionary(k => k.Mevcut!.Id, k => k.Liste);
            foreach (var kayit in yazilacak.Concat(mevcut.Where(m => !yazilanlar.ContainsKey(m.Id))).ToList())
            {
                bool yasak = yasakli.ListeYasakli(kayit.Sablon, kayit.Anahtar, kayit.CevapTipi, kayit.Satirlar);
                if (yasak && (kayit.Durum != Top10Banka.Red || kayit.DurumNedeni != YasakliIcerik.Neden))
                {
                    kayit.Durum = Top10Banka.Red;
                    kayit.DurumNedeni = YasakliIcerik.Neden;
                }
                else if (!yasak && kayit.DurumNedeni == YasakliIcerik.Neden && yeniListeler.TryGetValue(kayit.Id, out var liste)
                         && liste.IcerikOzeti == kayit.IcerikOzeti)
                {
                    // Yasak kalktı: durum üreticinin kontrolünden, elle karar silinir (058 elle_karar işaretlemişti)
                    kayit.Durum = liste.Durum;
                    kayit.DurumNedeni = liste.DurumNedeni;
                    kayit.ElleKarar = false;
                }
                else continue;
                if (!yazilanlar.ContainsKey(kayit.Id))
                {
                    yazilanlar[kayit.Id] = kayit;
                    yazilacak.Add(kayit);
                }
            }
        }
    }
}
