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
    //   - BaslikGuncelle: sadece başlık ve alt başlık değişir; durum ve elle karar korunur.
    //   - Degismedi ve BaslikGuncelle'de geçerlilik sonu (P şablonlarında üretimden 30 gün) değiştiyse yenisi yazılır:
    //     içeriği aynı kalan "şu an" listesi süresi dolup bankadan düşmesin.
    //   - Degismedi / Korunan ve üreticisi olmayan satırlar (elle listeler): sadece geçmişte (top10_sorulari) daha yeni
    //     bir yayın varsa son_yayin_tarihi işaretlenir.
    public static class Top10BankaYazim
    {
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
            IReadOnlyDictionary<(string, string), DateTime> yayinlar, DateTime uretim, Func<string> yeniId)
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
            return (yazilacak, isaretlenen);
        }
    }
}
