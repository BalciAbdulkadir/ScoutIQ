import 'package:flutter/material.dart';
import '../theme/renkler.dart';
import '../widgets/tebesir.dart';

enum OyunDurumu { aktif, hazirlaniyor, yakinda }

class OyunModu {
  final String? tip; // Supabase'deki oyun_tipi değeri. Veritabanında henüz karşılığı olmayan modlar için null.
  final String baslik;
  final String aciklama;
  final IconData ikon;
  final TebesirCizimi? cizim; // Ana menüdeki tebeşir çizimi; boşsa ikon kullanılır
  final Color renk;
  final OyunDurumu durum;
  final int? maksimumSkor;
  // Doluysa mod birden fazla ayrı günlük oyundan oluşur: kolay, orta ve zor (ör. kesisim_kolay, kesisim_orta, kesisim_zor)
  final List<String>? altTipler;
  // Zorluk seçim sayfasında her zorluğun altında yazan açıklama, altTipler ile aynı sırada
  final List<String>? zorlukAciklamalari;
  // Oyun başlarken seçilebilen süreler
  final List<OyunSuresi> sureSecenekleri;
  // Oyuna ilk dokunuşta gösterilen kurallar
  final OyunOnizlemesi? onizleme;

  const OyunModu({
    this.tip,
    required this.baslik,
    required this.aciklama,
    required this.ikon,
    this.cizim,
    required this.renk,
    required this.durum,
    this.maksimumSkor,
    this.altTipler,
    this.zorlukAciklamalari,
    this.sureSecenekleri = OyunSuresi.values,
    this.onizleme,
  });

  // Bu modun veritabanındaki günlük oyun tipleri
  List<String> get oyunTipleri => altTipler ?? [?tip];

  // Zorluk seçilerek oynanan mod. Bu modlarda günde yalnızca bir zorluk oynanır.
  bool get zorluklu => altTipler != null;
}

// Oyun başlamadan gösterilen önizleme: oyunun ne olduğu, kuralları ve puanlaması
class OyunOnizlemesi {
  final String ozet;
  final List<String> kurallar;
  final String puanlama;

  const OyunOnizlemesi({required this.ozet, required this.kurallar, required this.puanlama});
}

// Zorluklu oyunlarda altTipler sırasıyla zorlukların adı
const zorlukAdlari = ['Kolay', 'Orta', 'Zor'];

// Kesişim, Bonservis ve Kariyer'de zorluk, soruların oyuncu kademesinden gelir (backend: Oyunlar/Zorluk.cs)
const _oyuncuZorluklari = [
  'Sadece ünlü oyuncular',
  'Yarısı ünlü, yarısı bilinen oyuncular',
  'Ünlü, bilinen ve az bilinen oyuncular',
];

// Oyun başlarken seçilen süre. Oyunların çoğunda dört seçenek de vardır; Bingo'da 40 saniye yoktur, Top 10 süresizdir.
// 30 saniye 23 Kasım 2026'da 40 saniye oldu (043_sure_40_bingo_ceza.sql).
enum OyunSuresi {
  suresiz(null, 'Süresiz'),
  saniye40(40, '40 sn'),
  saniye60(60, '60 sn'),
  saniye90(90, '90 sn');

  final int? saniye; // null: süre sınırı yok
  final String ad;

  const OyunSuresi(this.saniye, this.ad);
}

// Hub'da gösterilen modlar: FL Kesişim, FL Bonservis, FL Izgara, FL Bingo, FL Top 10 ve FL Kariyer.
const List<OyunModu> oyunModlari = [
  OyunModu(
    tip: 'kesisim',
    baslik: 'FL Kesişim',
    aciklama: 'İki kulübün ortak oyuncusunu bul.',
    ikon: Icons.join_inner,
    cizim: TebesirCizimi.kesisim,
    renk: Renkler.kesisim,
    durum: OyunDurumu.aktif,
    maksimumSkor: 10,
    altTipler: ['kesisim_kolay', 'kesisim_orta', 'kesisim_zor'],
    zorlukAciklamalari: _oyuncuZorluklari,
    onizleme: OyunOnizlemesi(
      ozet: 'Ekranda iki kulüp var. Kariyerinde bu iki kulübün ikisinde de forma giymiş bir oyuncu bul.',
      kurallar: [
        '5 soru var. Her soruda oyuncunun adını yaz ve listeden seç.',
        'Birden fazla doğru cevap olabilir, herhangi biri kabul edilir.',
        'Her soruda tek hakkın var. Doğru da bilsen yanlış da, sıradaki soruya geçilir.',
        'Zorluk, sorulardaki oyuncuların ne kadar tanındığına göre değişir.',
      ],
      puanlama: 'Her doğru 20 puan. Zor mod ve kısa süre puanı artırır, hızlı bitirene bonus var. Süresiz oynarsan puan yok.',
    ),
  ),
  OyunModu(
    tip: 'bonservis',
    baslik: 'FL Bonservis',
    aciklama: 'Toplam bonservis daha mı az, daha mı fazla?',
    ikon: Icons.euro,
    cizim: TebesirCizimi.bonservis,
    renk: Renkler.bonservis,
    durum: OyunDurumu.aktif,
    maksimumSkor: 10, // 5 soru, her doğru 2 (skor; liderlik puanı değil)
    altTipler: ['bonservis_kolay', 'bonservis_orta', 'bonservis_zor'],
    zorlukAciklamalari: _oyuncuZorluklari,
    onizleme: OyunOnizlemesi(
      ozet: 'İki oyuncunun kariyerleri boyunca hakkında ödenen toplam bonservisi karşılaştır.',
      kurallar: [
        'Üstteki oyuncunun toplam bonservisi açıkça yazar.',
        'Alttaki oyuncunun toplamı ondan daha fazla mı, daha az mı? Tahminini yap.',
        '5 soru var. Yanlış tahminde oyun bitmez, sıradaki soruya geçilir.',
        'Zorluk, sorulardaki oyuncuların ne kadar tanındığına göre değişir.',
      ],
      puanlama: 'Her doğru 12 puan. Zor mod ve kısa süre puanı artırır, hızlı bitirene bonus var. Süresiz oynarsan puan yok.',
    ),
  ),
  OyunModu(
    tip: 'izgara',
    baslik: 'FL Izgara',
    aciklama: 'Satır ve sütundaki takımlara uyan oyuncuları bul.',
    ikon: Icons.grid_view_rounded,
    cizim: TebesirCizimi.izgara,
    renk: Renkler.izgara,
    durum: OyunDurumu.aktif,
    maksimumSkor: 9,
    // Her zorluk ayrı bir tahta; kullanıcı günde bunlardan yalnızca birini seçip oynar
    altTipler: ['izgara_kolay', 'izgara_orta', 'izgara_zor'],
    // Zorluk açıklamaları IzgaraZorlugu'nda
    onizleme: OyunOnizlemesi(
      ozet: '3x3 tahtada her kutu bir satır ve bir sütun başlığının kesiştiği yerdir. '
          'Kutuya, iki başlığa da uyan bir oyuncu gerekir.',
      kurallar: [
        'Oyuncunun adını yaz ve listeden seç. Tek kutuya uyan oyuncu oraya kendisi yerleşir; birden fazla kutuya uyuyorsa '
            'uyduğu kutular sarı yanar, koymak istediğine dokunursun.',
        'Başlıklar çoğunlukla kulüptür. Orta ve Zor tahtada milli takım, lig, kıta, başarı ya da 80 M€ üstü transfer '
            'başlıkları da gelir; başlığın altındaki küçük yazı ne sorulduğunu söyler.',
        'Örnek: "Şampiyonlar Ligi" başlığı o kupayı kazanmış oyuncular demek. "Afrika" başlığı Afrika ülkelerinden oyuncular demek.',
        'Tahmin hakkın sınırsız. Aynı oyuncuyu iki kez kullanamazsın.',
        'Süreli oyunda her yanlış tahmin süreden 2 saniye düşer.',
        'Oyun dokuz kutu dolunca, pes edince ya da süre bitince sona erer.',
      ],
      puanlama: 'Her dolu kutu 10 puan, tahta dolarsa +10. Zor mod ve kısa süre puanı artırır. Süresiz oynarsan puan yok.',
    ),
  ),
  OyunModu(
    tip: 'bingo',
    baslik: 'FL Bingo',
    aciklama: 'Gelen oyuncuyu uyduğu kutuya koy, kartı doldur.',
    ikon: Icons.apps_rounded,
    cizim: TebesirCizimi.bingo,
    renk: Renkler.bingo,
    durum: OyunDurumu.aktif,
    maksimumSkor: 12,
    // Zorluk modu yoktur: 12 kutulu tek kart, destede ünlü ve bilinen oyuncular. Kart her zaman doldurulabilir.
    sureSecenekleri: [OyunSuresi.suresiz, OyunSuresi.saniye60, OyunSuresi.saniye90],
    onizleme: OyunOnizlemesi(
      ozet: '12 kutulu bir kart var: kulüpler, milli takımlar, ligler ve başarılar. '
          'Desteden oyuncular sırayla gelir, her birini uyduğu kutuya koy.',
      kurallar: [
        'Gelen oyuncuyu kariyerine uyan kutuya dokunarak yerleştir. Uyan kutu yoksa pas geç.',
        'Kutunun altındaki küçük yazı ne sorulduğunu söyler. Örnek: "Afrika" kutusu: Afrika ülkelerinden bir oyuncu. '
            '"80 M€+" kutusu: en az 80 milyon euroya transfer olmuş bir oyuncu.',
        'Yanlış kutuya dokunursan oyuncu gitmez, başka kutu deneyebilirsin. Süreli oyunda her yanlış kutu 2 saniye götürür.',
        'Pas sınırsız. Pas geçtiğin oyuncu, boş kutulardan birine uyduğu sürece sırası gelince tekrar gelir; kutuya '
            'yerleşen oyuncu bir daha gelmez.',
        'Arada hiçbir kutuya uymayan birkaç oyuncu da gelir, onları pas geç. Kart her zaman tamamen doldurulabilir.',
        'Zorluk modu yok, herkes aynı kartı oynar. Oyun kart dolunca, pes edince ya da süre bitince sona erer.',
      ],
      puanlama: 'Her dolu kutu 8 puan, kart dolarsa +4. Kısa süre puanı artırır. Süresiz oynarsan puan yok.',
    ),
  ),
  OyunModu(
    tip: 'top10',
    baslik: 'FL Top 10',
    aciklama: 'Listedeki 10 oyuncuyu bul.',
    ikon: Icons.format_list_numbered_rounded,
    cizim: TebesirCizimi.top10,
    renk: Renkler.top10,
    durum: OyunDurumu.aktif,
    maksimumSkor: 10,
    // Zorluk modu ve süre yoktur: günde tek liste. Kurallardan sonra 3 canla ya da cansız oynama seçilir (045).
    sureSecenekleri: [OyunSuresi.suresiz],
    onizleme: OyunOnizlemesi(
      ozet: 'Ekranda bir liste başlığı var, ör. "Galatasaray\'ın en pahalı 10 transferi". Listedeki 10 oyuncuyu bul.',
      kurallar: [
        'Oyuncunun adını yaz ve listeden seç. Sırayı bilmen gerekmez, bulduğun oyuncu kendi sırasına yerleşir.',
        'Her satırda oyuncunun uyruğu, bedel ya da maç sayısı gibi sorularda değeri de ipucu olarak görünür.',
        'Bazı listeler kronolojiktir (en yeniden eskiye), ör. "Bayern\'in son 10 sezonda en golcüleri". Satırda sezon ya da '
            'yıl aralığı görünür. Aynı kişi birden fazla satırdaysa tek tahmin hepsini doldurur: Lewandowski üç sezon '
            'listedeyse üç satır birden dolar.',
        'Bazı listelerde cevap teknik direktör ya da kulüptür, ör. "Fenerbahçe\'nin son 10 teknik direktörü"; arama '
            'kutusu ona göre değişir.',
        '3 canın var. Listede olmayan cevap bir can götürür; daha önce denediğin cevap sayılmaz, can da götürmez.',
        'Sadece eğlenmek istersen cansız oyna: istediğin kadar tahmin edersin ama puan almazsın.',
        'Zorluk modu ve süre yok, herkes aynı listeyi oynar. Oyun 10 satır dolunca, canların bitince ya da pes edince sona erer.',
      ],
      puanlama: 'Her dolan satır 10 puan. Hepsini bulursan kalan her can +10 puan. Cansız oynarsan puan yok.',
    ),
  ),
  OyunModu(
    tip: 'kariyer',
    baslik: 'FL Kariyer',
    aciklama: 'Kulüplerinden futbolcuyu bul.',
    ikon: Icons.route_rounded,
    cizim: TebesirCizimi.kariyer,
    renk: Renkler.kariyer,
    durum: OyunDurumu.aktif,
    maksimumSkor: 10, // 5 soru, her doğru 2 (skor; liderlik puanı değil)
    altTipler: ['kariyer_kolay', 'kariyer_orta', 'kariyer_zor'],
    zorlukAciklamalari: _oyuncuZorluklari,
    onizleme: OyunOnizlemesi(
      ozet: 'Ekranda bir futbolcunun kulüp kariyeri var, eskiden yeniye. Bu yolu izleyen futbolcuyu bul.',
      kurallar: [
        '5 soru var. Her soruda futbolcunun adını yaz ve listeden seç.',
        'Her durakta kulübün yanında yıllar yazar. "K" işareti kiralık demek; altyapı ve B takımları yolda görünmez.',
        'Her soruda tek hakkın var. Bilmiyorsan "Bilmiyorum" de; doğru da bilsen yanlış da, cevap görünür ve sıradaki '
            'soruya geçilir.',
        'Takılırsan tahminden önce iki ipucu açabilirsin: önce uyruğun bayrağı ve doğum yılı, sonra ismin baş harfleri.',
        'Aynı yolu izleyen başka bir futbolcu da doğru sayılır.',
        'Zorluk, sorulardaki futbolcuların ne kadar tanındığına göre değişir.',
      ],
      puanlama: 'Her doğru 20 puan; bir ipucuyla 14, iki ipucuyla 8. Zor mod ve kısa süre puanı artırır, ipucusuz '
          'hepsini bilene hız bonusu var. Süresiz oynarsan puan yok.',
    ),
  ),
];
