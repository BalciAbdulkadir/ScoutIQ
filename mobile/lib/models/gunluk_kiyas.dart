import 'puan.dart' show binlik;

// Kıyas neden yok (065). Eski sunucu sebep göndermez: null.
enum KiyasSebebi {
  azKisi, // Diğer puanlı bitiren 10 kişiden az
  suresiz, // Kullanıcının oyunu süresiz: puansız oyun kıyaslanmaz
  cansiz; // Cansız Top 10: puansız oyun kıyaslanmaz

  static KiyasSebebi? oku(Object? deger) => switch (deger) {
        'az_kisi' => azKisi,
        'suresiz' => suresiz,
        'cansiz' => cansiz,
        _ => null,
      };
}

// Bitiş ekranındaki "başkalarına göre sonuç" (063, 065): kullanıcının skoru, aynı günlük oyunu puanlı (süreli; Top 10'da
// canlı) bitiren diğer oyuncularla kıyaslanır. Diğer bitiren 10 kişiden azsa ya da kullanıcının oyunu puansızsa
// (yeterli = false) sayılar gelmez. Paylaşıma eklenmez.
class GunlukKiyas {
  final int diger; // Diğer puanlı bitirenler (gizliler ve kullanıcı hariç)
  final bool yeterli;
  final KiyasSebebi? sebep; // yeterli değilse neden
  final int? sendenDusuk;
  final int? esit;
  final int? skor; // Kullanıcının sunucudaki skoru (Kesişim ve Bonservis'te her doğru 2)
  final Map<int, int> dagilim; // Skor -> kişi sayısı, kullanıcı dahil; yeterli değilse boş

  const GunlukKiyas({
    required this.diger,
    required this.yeterli,
    this.sebep,
    this.sendenDusuk,
    this.esit,
    this.skor,
    this.dagilim = const {},
  });

  factory GunlukKiyas.fromJson(Map<String, dynamic> json) {
    final yeterli = json['yeterli'] == true;
    return GunlukKiyas(
      diger: (json['diger'] as num?)?.toInt() ?? 0,
      yeterli: yeterli,
      sebep: KiyasSebebi.oku(json['sebep']),
      sendenDusuk: (json['senden_dusuk'] as num?)?.toInt(),
      esit: (json['esit'] as num?)?.toInt(),
      skor: (json['skor'] as num?)?.toInt(),
      dagilim: {
        if (yeterli)
          for (final d in (json['dagilim'] as List<dynamic>? ?? const []).whereType<Map<String, dynamic>>())
            if ((d['skor'], d['sayi']) case (final num skor, final num sayi)) skor.toInt(): sayi.toInt(),
      },
    );
  }

  // Kullanıcının geçtiği oyuncuların yüzdesi, aşağı yuvarlanır
  int? get yuzde {
    final dusuk = sendenDusuk;
    if (!yeterli || dusuk == null || diger <= 0) return null;
    return dusuk * 100 ~/ diger;
  }
}

// Kıyas cümlesi: vurgu kısmı (yüzde) ayrı yazılır ki kalın ve renkli gösterilsin
typedef KiyasCumlesi = ({String once, String? vurgu, String sonra, bool soluk});

// Kusursuz bitişte (oyunun en yüksek skoru) kıyas cümlesinin yerine yazılır. Kolay günde herkes kusursuz bitirince
// "%15'inden iyisin" demesin diye hiçbir sayı ve istatistik içermez; 10 kişi sınırına ve süreye bağlı değildir.
const kusursuzCumleleri = {
  'kesisim': 'Beş kesişimin beşini de buldun. Kusursuz!',
  'bonservis': 'Bütün bonservisleri doğru bildin. Kusursuz!',
  'izgara': 'Dokuz kutunun dokuzu da dolu. Kusursuz bir tahta!',
  'bingo': 'Kartta boş kutu kalmadı. Tam bingo!',
  'top10': 'Listenin onunu da buldun. Kusursuz!',
  'kariyer': 'Beş kariyerin beşini de bildin. Kusursuz!',
};

KiyasCumlesi kiyasCumlesi(GunlukKiyas k) {
  final puansiz = switch (k.sebep) {
    KiyasSebebi.suresiz => 'Kıyas sadece süreli oyunlarda yapılır.',
    KiyasSebebi.cansiz => 'Kıyas sadece canlı oyunlarda yapılır.',
    KiyasSebebi.azKisi || null => null,
  };
  if (puansiz != null) return (once: puansiz, vurgu: null, sonra: '', soluk: true);

  final yuzde = k.yuzde;
  if (yuzde == null) {
    return (once: 'Kıyas için biraz daha oyuncu bekleniyor.', vurgu: null, sonra: '', soluk: true);
  }
  if (k.sendenDusuk == k.diger) {
    return (once: 'Bugün herkesten iyisin! 🏆', vurgu: null, sonra: '', soluk: false);
  }
  if (yuzde == 0) {
    return (once: 'Bugün zor geçti. Yarın yeni tahta var.', vurgu: null, sonra: '', soluk: false);
  }
  return (
    once: 'Bugün bitiren ${binlik(k.diger)} kişinin ',
    vurgu: '%$yuzde',
    sonra: "'${yuzdeAyrilmaEki(yuzde)} iyisin.",
    soluk: false,
  );
}

// "%72'sinden", "%40'ından", "%100'ünden": yüzdenin okunuşunun son kelimesine göre iyelik + ayrılma eki
String yuzdeAyrilmaEki(int yuzde) {
  if (yuzde == 0) return 'ından'; // sıfır
  if (yuzde % 100 == 0) return 'ünden'; // yüz
  const birler = ['', 'inden', 'sinden', 'ünden', 'ünden', 'inden', 'sından', 'sinden', 'inden', 'undan'];
  const onlar = ['', 'undan', 'sinden', 'undan', 'ından', 'sinden', 'ından', 'inden', 'inden', 'ından'];
  final birlik = yuzde % 10;
  return birlik != 0 ? birler[birlik] : onlar[(yuzde ~/ 10) % 10];
}
