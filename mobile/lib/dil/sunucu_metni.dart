import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'dil.dart';
import 'tr_ekler.dart';

// Sunucu cümle değil anahtar ve değer gönderir ("baslik_metni", "isim_metni" ...); cümleyi uygulama seçili dilde kurar.
// Biçimler (backend Metinler.cs):
//   {"anahtar": "top10.title.club_record_signings", "degerler": {"club": ...}}  değerler yine bu biçimlerde
//   {"anahtar": "club.141", "isim": "Galatasaray"}  dil dosyasında anahtar yoksa isim yazılır
//   {"isim": "..."}                                 sadece isim
//   {"tarih": "2016-05-27"} gün, {"tarih": "2026-12"} ay
//   {"aralik": [a, b]}                              "a – b"
//   düz metin ya da sayı; liste " · " ile birleşir (alt başlık, satır ipucu)

// Anahtarlı metin; yoksa (eski kayıt) ya da bu sürüm tanımıyorsa sunucunun Türkçe cümlesi (yedek)
String? sunucuMetni(Object? metin, String? yedek) => _yaz(metin) ?? yedek;

String? _yaz(Object? metin) => switch (metin) {
      final String m => m,
      final num sayi => _sayi(sayi),
      final List<dynamic> parcalar => _birlestir(parcalar, ' · '),
      {'aralik': final List<dynamic> uclar} => _birlestir(uclar, ' – '),
      {'tarih': final String tarih} => _tarih(tarih),
      {'anahtar': final String anahtar} => _anahtar(anahtar, metin['degerler']) ?? metin['isim'] as String?,
      {'isim': final String isim} => isim,
      _ => null,
    };

String? _birlestir(List<dynamic> parcalar, String ayrac) {
  final yazilan = parcalar.map(_yaz).toList();
  return yazilan.isEmpty || yazilan.contains(null) ? null : yazilan.join(ayrac);
}

// 222 -> "222", 7.5 -> "7,5"
String _sayi(num sayi) {
  if (sayi == sayi.roundToDouble()) return binlik(sayi.round());
  final basamak = sayi.toStringAsFixed(2).endsWith('0') ? 1 : 2;
  return ondalik(sayi, basamak);
}

String? _tarih(String tarih) {
  final ay = tarih.length == 7;
  final gun = DateTime.tryParse(ay ? '$tarih-01' : tarih);
  if (gun == null) return null;
  if (!ay) return tarihBicimle(gun, 'format.date_full');
  initializeDateFormatting();
  return DateFormat.yMMMM(seciliDil).format(gun);
}

// Ekli değerler yalnız Türkçe metinlerde vardır: {club_gen} -> "Galatasaray'ın"
const _ekler = {'_gen': TrEk.iyelik, '_loc': TrEk.bulunma, '_abl': TrEk.ayrilma};

String? _anahtar(String anahtar, Object? degerler) {
  if (!ceviriVar(anahtar)) return null;
  final verilen = degerler is Map<String, dynamic> ? degerler : const <String, dynamic>{};
  final yazilan = <String, Object>{};
  for (final ad in ceviriDegiskenleri(anahtar)) {
    final ek = ad.length > 4 ? _ekler[ad.substring(ad.length - 4)] : null;
    final deger = verilen[ek == null ? ad : ad.substring(0, ad.length - 4)];
    // Çoğul seçimi sayıyla yapılır ("1 goal" / "2 goals"); diğer değerler yazılmış hâliyle verilir
    final Object? yazi = deger is int && ek == null ? deger : _yaz(deger);
    if (yazi == null) return null; // Bu sürümün bilmediği bir değer: cümle eksik kalmasın
    yazilan[ad] = ek == null ? yazi : trEkli(yazi as String, ek);
  }
  return ceviri(anahtar, yazilan);
}
