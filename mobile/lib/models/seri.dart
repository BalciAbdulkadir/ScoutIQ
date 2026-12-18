// Bir oyunun seri ayrıntıları (061 seri_ayrintilari): şu anki seri, seri koruma durumu ve en uzun seri.
// Seri koruma: oynanmamış tek gün, 7 günlük dilimde başka korunan gün yoksa seriyi bozmaz (CLAUDE.md madde 15).
class SeriAyrintisi {
  final int seri;
  final bool korumaHazir; // Bugün kaçırılırsa bugün korunabilir
  final DateTime? sonKoruma; // Şu anki seride en son korunan gün
  final int enUzun;

  const SeriAyrintisi({required this.seri, required this.korumaHazir, this.sonKoruma, required this.enUzun});

  factory SeriAyrintisi.fromJson(Map<String, dynamic> json) => SeriAyrintisi(
        seri: (json['seri'] as num?)?.toInt() ?? 0,
        korumaHazir: json['koruma_hazir'] == true,
        sonKoruma: json['son_koruma'] == null ? null : DateTime.tryParse(json['son_koruma'] as String),
        enUzun: (json['en_uzun'] as num?)?.toInt() ?? 0,
      );

  // Koruma kaç gün sonra hazır olur (bugün yyyy-MM-dd'ye göre); hazırsa 0
  int korumayaKalanGun(DateTime bugun) {
    if (korumaHazir || sonKoruma == null) return 0;
    final gun = DateTime.utc(bugun.year, bugun.month, bugun.day);
    final son = DateTime.utc(sonKoruma!.year, sonKoruma!.month, sonKoruma!.day);
    return (7 - gun.difference(son).inDays).clamp(0, 7);
  }

  // Dün oynanmadı ama koruma seriyi kurtardı
  bool dunKorundu(DateTime bugun) {
    if (sonKoruma == null) return false;
    final dun = DateTime.utc(bugun.year, bugun.month, bugun.day).subtract(const Duration(days: 1));
    return DateTime.utc(sonKoruma!.year, sonKoruma!.month, sonKoruma!.day) == dun;
  }
}

// seri_ayrintilari dönüşü: oyun (kesisim, bonservis, izgara, bingo, top10) -> ayrıntı. Okunamayan oyun atlanır.
Map<String, SeriAyrintisi> seriAyrintilariniOku(Object? json) {
  if (json is! Map) return const {};
  final sonuc = <String, SeriAyrintisi>{};
  for (final MapEntry(:key, :value) in json.entries) {
    if (key is String && value is Map<String, dynamic>) sonuc[key] = SeriAyrintisi.fromJson(value);
  }
  return sonuc;
}
