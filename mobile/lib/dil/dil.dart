import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:intl/message_format.dart';
import 'en.dart';
import 'tr.dart';

// Uygulamada kullanıcıya görünen bütün metinler dil dosyalarındadır (tr.dart, en.dart); kodda elle yazılmış metin olmaz.
// Metin biçimi ICU'dur: {ad} yerine değer, {count, plural, one{...} other{...}} tekil / çoğul için.
// Tam sayılar seçili dilin binlik ayracıyla yazılır ("1.240"). Süslü parantezden hemen önceki kesme işareti iki kez
// yazılır (''{name}''), yoksa parantez düz metin sayılır. Bu kuralları test/dil_test.dart kontrol eder.

const _diller = {'tr': trMetinleri, 'en': enMetinleri};

var _seciliDil = 'tr';

// Seçili dil: 'tr' ya da 'en'
String get seciliDil => _seciliDil;

set seciliDil(String dil) {
  assert(_diller.containsKey(dil), 'Bilinmeyen dil: $dil');
  _seciliDil = dil;
}

final _bicimler = <(String, String), MessageFormat>{};

// Anahtarın seçili dildeki metni: ceviri('common.cancel'), ceviri('game.correct_count', {'count': 3})
String ceviri(String anahtar, [Map<String, Object> degerler = const {}]) {
  final dil = seciliDil;
  // İngilizcesi henüz yazılmamış anahtar Türkçe görünür (dil_test eksik İngilizceyi hata sayar)
  final metin = _diller[dil]?[anahtar] ?? trMetinleri[anahtar];
  assert(metin != null, 'Dil dosyasında olmayan anahtar: $anahtar');
  if (metin == null) return anahtar;
  if (!metin.contains('{')) return metin;
  return _bicimler.putIfAbsent((dil, anahtar), () => MessageFormat(metin, locale: dil)).format(degerler);
}

// Sunucudan gelen anahtar bu sürümün dil dosyasında var mı
bool ceviriVar(String anahtar) => _diller[seciliDil]!.containsKey(anahtar);

// Metindeki değişkenler: {name}, {count, plural, ...}. Çoğul seçeneğinin metni (other{puan}) değişken değildir.
Set<String> ceviriDegiskenleri(String anahtar) => {
      for (final m in RegExp(r'(?<!\w)\{(\w+)(?=[,}])').allMatches(_diller[seciliDil]![anahtar]!)) m.group(1)!,
    };

// Oyunun görünen adı (kesisim -> "FL Kesişim"). Tanınmayan oyun tipi olduğu gibi yazılır.
String oyunAdiMetni(String oyun) => switch (oyun) {
      'kesisim' => ceviri('game.crossover'),
      'bonservis' => ceviri('game.transfer_fee'),
      'izgara' => ceviri('game.grid'),
      'bingo' => ceviri('game.bingo'),
      'top10' => ceviri('game.top10'),
      'kariyer' => ceviri('game.career'),
      _ => 'FL $oyun',
    };

// Zorluk kodunun görünen adı (kolay -> "Kolay")
String zorlukMetni(String zorluk) => switch (zorluk) {
      'kolay' => ceviri('difficulty.easy'),
      'orta' => ceviri('difficulty.medium'),
      'zor' => ceviri('difficulty.hard'),
      _ => zorluk,
    };

// 1240 -> "1.240"
String binlik(int sayi) => NumberFormat.decimalPattern(seciliDil).format(sayi);

// 77.4 -> "77,4"
String ondalik(num sayi, int basamak) => NumberFormat.decimalPatternDigits(locale: seciliDil, decimalDigits: basamak)
    .format(num.parse(sayi.toStringAsFixed(basamak)));

// 72 -> "%72"
String yuzdeMetni(int yuzde) => ceviri('format.percent', {'value': yuzde});

// Tarihin dizilişi dil dosyasındadır (format.date_*), ay ve gün adları intl paketinden gelir
String tarihBicimle(DateTime tarih, String bicimAnahtari) {
  initializeDateFormatting(); // Ay ve gün adlarını ilk çağrıda hemen yükler, sonrakiler bir şey yapmaz
  return DateFormat(ceviri(bicimAnahtari), seciliDil).format(tarih);
}
