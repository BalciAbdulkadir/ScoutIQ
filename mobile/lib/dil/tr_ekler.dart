// Türkçe başlıklardaki özel adların ekleri: "Galatasaray'ın en pahalı 10 transferi", "Premier Lig'de en çok maça çıkan".
// Ek adın okunuşuna göre gelir; yazılışı okunuşundan farklı adlar _okunuslar'dadır. Bütün kulüp, lig ve kupaların ekleri
// test/sunucu_metni_test.dart'ta sunucunun Türkçe başlıklarıyla karşılaştırılır.

const _okunuslar = {
  'Manchester United': 'yunaytıd',
  'Arsenal': 'arsenel',
  'Chelsea': 'çelsi',
  'PSG': 'pesege',
  'Newcastle': 'nivkasıl',
  'West Ham': 'vestem',
  'Lille': 'lil',
  'Ligue 1': 'ligbir',
  'FA Cup': 'kap',
  'Coupe de France': 'frans',
};

const _unluler = 'aeıioöuü';
const _kucukler = {'I': 'ı', 'İ': 'i', 'é': 'e', 'è': 'e', 'á': 'a', 'ã': 'a', 'í': 'i', 'ó': 'o', 'ú': 'u', 'â': 'a', 'ø': 'ö'};

enum TrEk {
  iyelik, // Galatasaray'ın
  bulunma, // Galatasaray'da
  ayrilma, // Galatasaray'dan
}

// "Galatasaray" + iyelik -> "Galatasaray'ın"
String trEkli(String ad, TrEk ek) {
  var okunus = _okunuslar[ad] ?? ad.split('').map((h) => _kucukler[h] ?? h.toLowerCase()).join();
  // Ünsüzden sonraki sondaki y "i" okunur (Manchester City); ünlüden sonraki y ünsüzdür (Galatasaray)
  if (okunus.length > 1 && okunus.endsWith('y') && !_unluler.contains(okunus[okunus.length - 2])) {
    okunus = '${okunus.substring(0, okunus.length - 1)}i';
  }
  final sonUnlu = okunus.split('').lastWhere(_unluler.contains, orElse: () => 'e');
  final unluBiter = _unluler.contains(okunus[okunus.length - 1]);
  if (ek == TrEk.iyelik) {
    final unlu = switch (sonUnlu) { 'a' || 'ı' => 'ı', 'e' || 'i' => 'i', 'o' || 'u' => 'u', _ => 'ü' };
    return "$ad'${unluBiter ? 'n' : ''}${unlu}n";
  }
  final d = 'fstkçşhp'.contains(okunus[okunus.length - 1]) ? 't' : 'd';
  final unlu = 'aıou'.contains(sonUnlu) ? 'a' : 'e';
  return "$ad'$d$unlu${ek == TrEk.ayrilma ? 'n' : ''}";
}
