import 'kariyer.dart';

// Bitiş ekranındaki paylaşım kartının verisi (widgets/paylasim_karti.dart çizer).
// Kart cevap ele vermez: bu modelde oyuncu, kulüp, başlık, soru ya da bedel tutulacak alan yoktur. Sadece kutuların
// durumu, skor, puan, seri, oyun, zorluk, süre, tarih ve Izgara'da nadirlik skoru (sadece sayı, 062).

// ipuclu: sadece Kariyer'de, ipucuyla bilinen soru (sarı çizilir; skora dolu gibi sayılır)
enum KutuDurumu { dolu, ipuclu, yanlis, bos }

class PaylasimKartiVerisi {
  final String oyun; // kesisim, bonservis, izgara, bingo, top10, kariyer
  final String? zorluk; // kolay, orta, zor; zorluksuz oyunda (Bingo, Top 10) null
  final int? sure; // Saniye; süresiz oyunda null
  final bool cansiz; // Top 10 cansız (puansız) oynandı
  final DateTime tarih; // Oyun günü (Türkiye saatiyle)
  final List<KutuDurumu> kutular; // Satır satır (0 sol üst)
  final int satir;
  final int sutun;
  final int? kalanCan; // Sadece canlı Top 10
  final int? toplamCan;
  final int? puan; // Puansız bitişte ya da okunamadıysa null
  final int? seri; // Okunamadıysa null
  final int? nadirlik; // Sadece Izgara; okunamadıysa ya da bitiren azsa null (satır yer kaplamaz)

  const PaylasimKartiVerisi({
    required this.oyun,
    this.zorluk,
    this.sure,
    this.cansiz = false,
    required this.tarih,
    required this.kutular,
    required this.satir,
    required this.sutun,
    this.kalanCan,
    this.toplamCan,
    this.puan,
    this.seri,
    this.nadirlik,
  });

  int get skor => kutular.where((k) => k == KutuDurumu.dolu || k == KutuDurumu.ipuclu).length;
  int get payda => kutular.length;

  // Kartta büyük harfle yazılan ad (Türkçe İ ile)
  String get oyunAdi => switch (oyun) {
    'kesisim' => 'FL KESİŞİM',
    'bonservis' => 'FL BONSERVİS',
    'izgara' => 'FL IZGARA',
    'bingo' => 'FL BİNGO',
    'top10' => 'FL TOP 10',
    'kariyer' => 'FL KARİYER',
    _ => 'FL ${oyun.toUpperCase()}',
  };

  // Tarihin yanındaki ikinci kısım: "16 Aralık 2026 · Günün tahtası"
  String get gununOyunu => switch (oyun) {
    'izgara' => 'Günün tahtası',
    'bingo' => 'Günün kartı',
    'top10' => 'Günün listesi',
    _ => 'Günün soruları',
  };

  // Hikayedeki çağrı cümlesi
  String get cagri => switch (oyun) {
    'izgara' || 'bingo' => 'Sen kaç kutu doldurursun?',
    'top10' => 'Sen kaçını bulursun?',
    _ => 'Sen kaçını bilirsin?',
  };

  bool get puanVar => puan != null && puan! > 0;
  bool get seriVar => seri != null && seri! > 0;
  bool get kalpVar => !cansiz && kalanCan != null && toplamCan != null && toplamCan! > 0;
}

// Kesişim ve Bonservis: doğru dolu, yanlış yanlış, cevaplanmadan biten (süre doldu) boş
List<KutuDurumu> _soruKutulari(List<bool> sonuclar, int soruSayisi) => [
  for (var i = 0; i < soruSayisi; i++)
    i < sonuclar.length ? (sonuclar[i] ? KutuDurumu.dolu : KutuDurumu.yanlis) : KutuDurumu.bos,
];

PaylasimKartiVerisi kesisimKarti({
  required List<bool> sonuclar,
  int soruSayisi = 5,
  String? zorluk,
  int? sure,
  required DateTime tarih,
  int? seri,
  int? puan,
}) => PaylasimKartiVerisi(
  oyun: 'kesisim',
  zorluk: zorluk,
  sure: _sure(sure),
  tarih: tarih,
  kutular: _soruKutulari(sonuclar, soruSayisi),
  satir: 1,
  sutun: soruSayisi,
  seri: seri,
  puan: puan,
);

PaylasimKartiVerisi bonservisKarti({
  required List<bool> sonuclar,
  int soruSayisi = 5,
  String? zorluk,
  int? sure,
  required DateTime tarih,
  int? seri,
  int? puan,
}) => PaylasimKartiVerisi(
  oyun: 'bonservis',
  zorluk: zorluk,
  sure: _sure(sure),
  tarih: tarih,
  kutular: _soruKutulari(sonuclar, soruSayisi),
  satir: 1,
  sutun: soruSayisi,
  seri: seri,
  puan: puan,
);

// Kariyer: 1 satır × 5 kutu. İpucusuz doğru dolu, ipuçlu doğru ipuclu (sarı), yanlış yanlış, cevaplanmadan biten boş.
PaylasimKartiVerisi kariyerKarti({
  required List<KariyerNoktasi> sonuclar,
  int soruSayisi = 5,
  String? zorluk,
  int? sure,
  required DateTime tarih,
  int? seri,
  int? puan,
}) => PaylasimKartiVerisi(
  oyun: 'kariyer',
  zorluk: zorluk,
  sure: _sure(sure),
  tarih: tarih,
  kutular: [
    for (var i = 0; i < soruSayisi; i++)
      i < sonuclar.length
          ? switch (sonuclar[i]) {
              KariyerNoktasi.dogru => KutuDurumu.dolu,
              KariyerNoktasi.ipuclu => KutuDurumu.ipuclu,
              KariyerNoktasi.yanlis => KutuDurumu.yanlis,
            }
          : KutuDurumu.bos,
  ],
  satir: 1,
  sutun: soruSayisi,
  seri: seri,
  puan: puan,
);

// Izgara: 3x3, hücre sırası satır satır (0 sol üst, 8 sağ alt)
PaylasimKartiVerisi izgaraKarti({
  required Set<int> doluHucreler,
  String? zorluk,
  int? sure,
  required DateTime tarih,
  int? seri,
  int? puan,
  int? nadirlik,
}) => PaylasimKartiVerisi(
  oyun: 'izgara',
  zorluk: zorluk,
  sure: _sure(sure),
  tarih: tarih,
  kutular: [for (var h = 0; h < 9; h++) doluHucreler.contains(h) ? KutuDurumu.dolu : KutuDurumu.bos],
  satir: 3,
  sutun: 3,
  seri: seri,
  puan: puan,
  nadirlik: nadirlik,
);

// Bingo: 4 satır 3 sütunluk kart, zorluk modu yok
PaylasimKartiVerisi bingoKarti({
  required Set<int> doluKutular,
  int kutuSayisi = 12,
  int sutun = 3,
  int? sure,
  required DateTime tarih,
  int? seri,
  int? puan,
}) => PaylasimKartiVerisi(
  oyun: 'bingo',
  sure: _sure(sure),
  tarih: tarih,
  kutular: [for (var k = 0; k < kutuSayisi; k++) doluKutular.contains(k) ? KutuDurumu.dolu : KutuDurumu.bos],
  satir: (kutuSayisi / sutun).ceil(),
  sutun: sutun,
  seri: seri,
  puan: puan,
);

// Top 10: sıralar 1'den 10'a, beşerli iki satır. Cansız oyunda kalp yok.
PaylasimKartiVerisi top10Karti({
  required Set<int> bulunanSiralar,
  required int kalanCan,
  int toplamCan = 3,
  bool cansiz = false,
  required DateTime tarih,
  int? seri,
  int? puan,
}) => PaylasimKartiVerisi(
  oyun: 'top10',
  cansiz: cansiz,
  tarih: tarih,
  kutular: [for (var s = 1; s <= 10; s++) bulunanSiralar.contains(s) ? KutuDurumu.dolu : KutuDurumu.bos],
  satir: 2,
  sutun: 5,
  kalanCan: cansiz ? null : kalanCan.clamp(0, toplamCan),
  toplamCan: cansiz ? null : toplamCan,
  seri: seri,
  puan: puan,
);

int? _sure(int? sure) => sure != null && sure > 0 ? sure : null;
