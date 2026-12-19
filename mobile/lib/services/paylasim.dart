import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import '../dil/dil.dart';
import '../models/kariyer.dart';

// Bitiş ekranındaki "Sonucu paylaş" düğmesinin metni. Cevapları ele vermez: sadece hangi soruların/kutuların
// bilindiği renkli karelerle gösterilir, oyuncu isimleri yazmaz. Bu dosyadaki metin fonksiyonları saftır (yan etkisiz).

const playStoreLinki = 'https://play.google.com/store/apps/details?id=com.footylore.app';

const _dogru = '🟩';
const _yanlis = '🟥';
const _bos = '⬛';

// "FootyLore · FL Izgara · Zor · 60 sn". Zorluksuz oyunda zorluk, süresiz oyunda süre yazmaz.
String paylasimBasligi({required String oyunAdi, String? zorluk, int? sure}) => [
      'FootyLore',
      oyunAdi,
      if (zorluk != null) zorlukMetni(zorluk),
      if (sure != null && sure > 0) ceviri('timer.seconds_short', {'seconds': sure}),
    ].join(' · ');

// Ortak son satırlar: liderlik puanı (puanlı bitişte), seri (varsa) ve çağrı cümlesiyle uygulamanın Play linki
String _metin(String baslik, List<String> govde, int? seri, [int? puan]) => [
      baslik,
      ...govde,
      if (puan != null && puan > 0) '⭐ ${ceviri('share.points', {'count': puan})}',
      if (seri != null && seri > 0) '🔥 ${ceviri('share.streak', {'count': seri})}',
      ceviri('share.call_to_action', {'link': playStoreLinki}),
    ].join('\n');

// Kesişim ve Bonservis: her soru için doğru 🟩, yanlış 🟥, cevaplanmadan biten (süre doldu) ⬛
String _soruSirasi(List<bool> sonuclar, int soruSayisi) => [
      for (var i = 0; i < soruSayisi; i++) i < sonuclar.length ? (sonuclar[i] ? _dogru : _yanlis) : _bos,
    ].join();

String kesisimPaylasimi({required List<bool> sonuclar, int soruSayisi = 5, String? zorluk, int? sure, int? seri, int? puan}) {
  final dogru = sonuclar.where((d) => d).length;
  return _metin(
    paylasimBasligi(oyunAdi: oyunAdiMetni('kesisim'), zorluk: zorluk, sure: sure),
    ['${_soruSirasi(sonuclar, soruSayisi)}   $dogru/$soruSayisi'],
    seri,
    puan,
  );
}

String bonservisPaylasimi({required List<bool> sonuclar, int soruSayisi = 5, String? zorluk, int? sure, int? seri, int? puan}) {
  final dogru = sonuclar.where((d) => d).length;
  return _metin(
    paylasimBasligi(oyunAdi: oyunAdiMetni('bonservis'), zorluk: zorluk, sure: sure),
    ['${_soruSirasi(sonuclar, soruSayisi)}   $dogru/$soruSayisi'],
    seri,
    puan,
  );
}

// Kariyer: 🟩 ipucusuz doğru, 🟨 ipuçlu doğru, 🟥 yanlış, ⬛ cevaplanmadan biten. İsim ve kulüp yazmaz.
const _ipuclu = '🟨';

String kariyerPaylasimi({
  required List<KariyerNoktasi> sonuclar,
  int soruSayisi = 5,
  String? zorluk,
  int? sure,
  int? seri,
  int? puan,
}) {
  final dogru = sonuclar.where((n) => n != KariyerNoktasi.yanlis).length;
  final kareler = [
    for (var i = 0; i < soruSayisi; i++)
      i < sonuclar.length
          ? switch (sonuclar[i]) {
              KariyerNoktasi.dogru => _dogru,
              KariyerNoktasi.ipuclu => _ipuclu,
              KariyerNoktasi.yanlis => _yanlis,
            }
          : _bos,
  ].join();
  return _metin(
    paylasimBasligi(oyunAdi: oyunAdiMetni('kariyer'), zorluk: zorluk, sure: sure),
    ['$kareler   $dogru/$soruSayisi'],
    seri,
    puan,
  );
}

// Kutulu oyunlar: satır satır dolu 🟩, boş ⬛; skor son satırın sonunda
List<String> _kutular({required Set<int> dolu, required int satir, required int sutun}) {
  final satirlar = [
    for (var s = 0; s < satir; s++) [for (var k = 0; k < sutun; k++) dolu.contains(s * sutun + k) ? _dogru : _bos].join(),
  ];
  satirlar[satirlar.length - 1] = '${satirlar.last}   ${dolu.length}/${satir * sutun}';
  return satirlar;
}

// Izgara: 3x3, hücre sırası satır satır (0 sol üst, 8 sağ alt). Nadirlik (062) geldiyse sadece sayısı yazar.
String izgaraPaylasimi({
  required Set<int> doluHucreler,
  String? zorluk,
  int? sure,
  int? seri,
  int? puan,
  int? nadirlik,
}) =>
    _metin(
      paylasimBasligi(oyunAdi: oyunAdiMetni('izgara'), zorluk: zorluk, sure: sure),
      [..._kutular(dolu: doluHucreler, satir: 3, sutun: 3), if (nadirlik != null) '💎 ${ceviri('share.rarity', {'score': nadirlik})}'],
      seri,
      puan,
    );

// Bingo: 4 satır 3 sütunluk kart, zorluk modu yok
String bingoPaylasimi({required Set<int> doluKutular, int? sure, int? seri, int? puan}) => _metin(
      paylasimBasligi(oyunAdi: oyunAdiMetni('bingo'), sure: sure),
      _kutular(dolu: doluKutular, satir: 4, sutun: 3),
      seri,
      puan,
    );

// Top 10: 1'den 10'a satırlar bulundu 🟩 / bulunamadı ⬛ (beşerli iki satır), skor ve kalan canlar ❤️ (giden 🤍)
// Cansız oyunda (045) kalp satırı yazılmaz
String top10Paylasimi({
  required Set<int> bulunanSiralar,
  required int kalanCan,
  int toplamCan = 3,
  bool cansiz = false,
  int? seri,
  int? puan,
}) {
  String satir(int bas) => [for (var s = bas; s < bas + 5; s++) bulunanSiralar.contains(s) ? _dogru : _bos].join();
  final canlar = '${'❤️' * kalanCan}${'🤍' * (toplamCan - kalanCan).clamp(0, toplamCan)}';
  return _metin(
    paylasimBasligi(oyunAdi: oyunAdiMetni('top10')),
    [satir(1), '${satir(6)}   ${bulunanSiralar.length}/10', if (!cansiz) canlar],
    seri,
    puan,
  );
}

// Telefonun paylaşım penceresi. Testlerde sahtesi verilir.
abstract class Paylasici {
  Future<void> paylas(String metin);
}

class SistemPaylasici implements Paylasici {
  const SistemPaylasici();

  @override
  Future<void> paylas(String metin) async {
    await SharePlus.instance.share(ShareParams(text: metin));
  }
}

final paylasiciProvider = Provider<Paylasici>((ref) => const SistemPaylasici());
