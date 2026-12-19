import 'seri.dart';

// Profilim → İstatistiklerim (064): sadece kullanıcının kendi bitmiş oyunları. Skor sunucudaki skordur (Kesişim ve
// Bonservis'te her doğru 2).
class OyunIstatistigi {
  final int gun; // Oynanan gün sayısı
  final double ortalama; // Ortalama skor (1 ondalık)
  final int enIyi;
  final int puan; // Toplam puan (puansız oyunlar 0)
  final SeriAyrintisi seri; // Şu anki seri, en uzun seri ve seri koruma (061)
  final Map<int, int> dagilim; // Skor -> kaç kez
  final Map<String, int>? zorluk; // kolay / orta / zor -> kaç kez; zorluksuz oyunda (Bingo, Top 10) null

  const OyunIstatistigi({
    required this.gun,
    required this.ortalama,
    required this.enIyi,
    required this.puan,
    required this.seri,
    this.dagilim = const {},
    this.zorluk,
  });

  factory OyunIstatistigi.fromJson(Map<String, dynamic> json) {
    final zorluk = json['zorluk'];
    return OyunIstatistigi(
      gun: (json['gun'] as num?)?.toInt() ?? 0,
      ortalama: (json['ortalama'] as num?)?.toDouble() ?? 0,
      enIyi: (json['en_iyi'] as num?)?.toInt() ?? 0,
      puan: (json['puan'] as num?)?.toInt() ?? 0,
      seri: SeriAyrintisi.fromJson(json),
      dagilim: {
        for (final d in (json['dagilim'] as List<dynamic>? ?? const []).whereType<Map<String, dynamic>>())
          if ((d['skor'], d['sayi']) case (final num skor, final num sayi)) skor.toInt(): sayi.toInt(),
      },
      zorluk: zorluk is Map
          ? {for (final z in const ['kolay', 'orta', 'zor']) z: (zorluk[z] as num?)?.toInt() ?? 0}
          : null,
    );
  }

  // En sık alınan skor (eşitlikte yüksek olan): çubuklarda vurgulanır
  int? get enSikSkor {
    int? skor;
    var sayi = 0;
    for (final MapEntry(:key, :value) in dagilim.entries) {
      if (value > sayi || (value == sayi && skor != null && key > skor)) {
        skor = key;
        sayi = value;
      }
    }
    return skor;
  }
}

class Istatistikler {
  final int oyun; // Toplam bitirilen oyun
  final int puan;
  final DateTime? ilkGun;
  final Map<String, OyunIstatistigi> oyunlar; // kesisim, bonservis, izgara, bingo, top10, kariyer; hiç oynanmamış oyun yok

  const Istatistikler({required this.oyun, required this.puan, this.ilkGun, this.oyunlar = const {}});

  bool get bos => oyun == 0 || oyunlar.isEmpty;

  factory Istatistikler.fromJson(Map<String, dynamic> json) {
    final genel = json['genel'] as Map<String, dynamic>? ?? const {};
    final oyunlar = json['oyunlar'];
    return Istatistikler(
      oyun: (genel['oyun'] as num?)?.toInt() ?? 0,
      puan: (genel['puan'] as num?)?.toInt() ?? 0,
      ilkGun: genel['ilk_gun'] is String ? DateTime.tryParse(genel['ilk_gun'] as String) : null,
      oyunlar: {
        if (oyunlar is Map)
          for (final MapEntry(:key, :value) in oyunlar.entries)
            if (key is String && value is Map<String, dynamic>) key: OyunIstatistigi.fromJson(value),
      },
    );
  }
}
