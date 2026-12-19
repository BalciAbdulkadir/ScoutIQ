import '../dil/dil.dart';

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
Map<String, String> get kusursuzCumleleri => {
      'kesisim': ceviri('perfect.crossover'),
      'bonservis': ceviri('perfect.transfer_fee'),
      'izgara': ceviri('perfect.grid'),
      'bingo': ceviri('perfect.bingo'),
      'top10': ceviri('perfect.top10'),
      'kariyer': ceviri('perfect.career'),
    };

KiyasCumlesi kiyasCumlesi(GunlukKiyas k) {
  final puansiz = switch (k.sebep) {
    KiyasSebebi.suresiz => ceviri('comparison.timed_only'),
    KiyasSebebi.cansiz => ceviri('comparison.lives_only'),
    KiyasSebebi.azKisi || null => null,
  };
  if (puansiz != null) return (once: puansiz, vurgu: null, sonra: '', soluk: true);

  final yuzde = k.yuzde;
  if (yuzde == null) {
    return (once: ceviri('comparison.waiting'), vurgu: null, sonra: '', soluk: true);
  }
  if (k.sendenDusuk == k.diger) {
    return (once: ceviri('comparison.best_today'), vurgu: null, sonra: '', soluk: false);
  }
  if (yuzde == 0) {
    return (once: ceviri('comparison.tough_day'), vurgu: null, sonra: '', soluk: false);
  }
  // Yüzdenin cümledeki yeri dile göre değişir: yerine işaret konup cümle oradan ikiye bölünür
  const isaret = '\uE000';
  final parcalar = ceviri('comparison.better_than', {
    'count': k.diger,
    'percent': isaret,
    'suffix': "'${yuzdeAyrilmaEki(yuzde)}",
  }).split(isaret);
  return (once: parcalar.first, vurgu: yuzdeMetni(yuzde), sonra: parcalar.last, soluk: false);
}

// Sadece Türkçe cümlede kullanılan ek: "%72'sinden", "%40'ından", "%100'ünden". Yüzdenin okunuşunun son kelimesine
// göre iyelik + ayrılma eki
String yuzdeAyrilmaEki(int yuzde) {
  if (yuzde == 0) return 'ından'; // sıfır
  if (yuzde % 100 == 0) return 'ünden'; // yüz
  const birler = ['', 'inden', 'sinden', 'ünden', 'ünden', 'inden', 'sından', 'sinden', 'inden', 'undan'];
  const onlar = ['', 'undan', 'sinden', 'undan', 'ından', 'sinden', 'ından', 'inden', 'inden', 'ından'];
  final birlik = yuzde % 10;
  return birlik != 0 ? birler[birlik] : onlar[(yuzde ~/ 10) % 10];
}
