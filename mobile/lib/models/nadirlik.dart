import '../dil/dil.dart';

// Oyun bitince gösterilen nadirlik (Izgara) ve kutu oranları (Bingo), 062. Sayılar aynı günlük oyunu bitiren ve
// liderlikte gizli olmayan oyunculardan sunucuda hesaplanır; bitiren 10 kişiden azsa (yeterli = false) yüzdeler gelmez.
// Izgara'da bir kutuyu dolduran 5 kişiden azsa o kutunun yüzdesi de gelmez (065). Puanı etkilemez.

// Kutudaki yüzde: 0 sunucuda "%1'in altı" demektir
String yuzdeYazisi(int yuzde) => yuzde < 1 ? ceviri('format.percent_under_one') : yuzdeMetni(yuzde);

// Izgara'da en az bu yüzdeyle yazılan oyuncu nadir sayılır: hapı vurgu renginde
const nadirEsigi = 10;

String get nadirlikEsikMetni => ceviri('rarity.needs_players');
String get azDolduranMetni => ceviri('rarity.few_filled');

class NadirlikOyuncusu {
  final String isim;
  final String? fotoUrl;
  final int? yuzde; // Oyun ya da kutu yeterli değilse null

  const NadirlikOyuncusu({required this.isim, this.fotoUrl, this.yuzde});

  static NadirlikOyuncusu? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final isim = json['oyuncu_isim'];
    if (isim is! String) return null;
    return NadirlikOyuncusu(
      isim: isim,
      fotoUrl: json['foto_url'] as String?,
      yuzde: (json['yuzde'] as num?)?.toInt(),
    );
  }
}

class NadirlikHucresi {
  final int hucre;
  final int dolduran; // Bu kutuyu dolduran bitmiş oyun sayısı
  // Kutuyu en az 5 kişi doldurdu mu (065). Yüzdenin boş gelmesinden çıkarılmaz, sunucu söyler; eski sunucu göndermez.
  final bool yeterli;
  final NadirlikOyuncusu? benim; // Kullanıcının bu kutuya koyduğu oyuncu; boş kutuda null
  final List<NadirlikOyuncusu> enCok; // En çok yazılan en fazla 3 oyuncu (yeterli değilse boş)

  const NadirlikHucresi({
    required this.hucre,
    required this.dolduran,
    this.yeterli = true,
    this.benim,
    this.enCok = const [],
  });
}

class IzgaraNadirlik {
  final int bitiren;
  final bool yeterli;
  final int? nadirlik; // 9 kutunun yüzdeleri toplamı (payda en az 5, 065), boş kutu 100; düşük iyidir
  final Map<int, NadirlikHucresi> hucreler;

  const IzgaraNadirlik({required this.bitiren, required this.yeterli, this.nadirlik, this.hucreler = const {}});

  // Dolu kutunun yüzdesi (oyun ya da kutu yeterli değilse, kutu boşsa null)
  int? yuzde(int hucre) {
    final kutu = hucreler[hucre];
    return yeterli && kutu != null && kutu.yeterli ? kutu.benim?.yuzde : null;
  }

  factory IzgaraNadirlik.fromJson(Map<String, dynamic> json) {
    final yeterli = json['yeterli'] == true;
    return IzgaraNadirlik(
      bitiren: (json['bitiren'] as num?)?.toInt() ?? 0,
      yeterli: yeterli,
      nadirlik: yeterli ? (json['nadirlik'] as num?)?.toInt() : null,
      hucreler: {
        for (final h in (json['hucreler'] as List<dynamic>? ?? const []).whereType<Map<String, dynamic>>())
          if (h['hucre'] is num)
            (h['hucre'] as num).toInt(): NadirlikHucresi(
              hucre: (h['hucre'] as num).toInt(),
              dolduran: (h['dolduran'] as num?)?.toInt() ?? 0,
              yeterli: h['yeterli'] != false,
              benim: NadirlikOyuncusu.fromJson(h['benim']),
              enCok: [
                for (final o in (h['en_cok'] as List<dynamic>? ?? const [])) ?NadirlikOyuncusu.fromJson(o),
              ],
            ),
      },
    );
  }
}

class BingoKutuOranlari {
  final int bitiren;
  final bool yeterli;
  final Map<int, int> kutular; // Kutu -> yüzde; yeterli değilse boş

  const BingoKutuOranlari({required this.bitiren, required this.yeterli, this.kutular = const {}});

  factory BingoKutuOranlari.fromJson(Map<String, dynamic> json) {
    final yeterli = json['yeterli'] == true;
    return BingoKutuOranlari(
      bitiren: (json['bitiren'] as num?)?.toInt() ?? 0,
      yeterli: yeterli,
      kutular: {
        if (yeterli)
          for (final k in (json['kutular'] as List<dynamic>? ?? const []).whereType<Map<String, dynamic>>())
            if ((k['hucre'], k['yuzde']) case (final num hucre, final num yuzde)) hucre.toInt(): yuzde.toInt(),
      },
    );
  }
}
