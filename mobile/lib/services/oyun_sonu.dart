import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/hub_provider.dart';
import '../providers/reklam_provider.dart';
import 'hatirlatma.dart';
import 'puanlama.dart';

// Bir oyun oynanırken bitince yapılanlar (oyunların provider'ları çağırır; bitmiş oyunu açmak sayılmaz):
// - Bugünün akşam hatırlatması silinir: bugün bir oyun bitti
// (Bildirim izni burada istenmez: ilk oyun bittikten sonra ana menüde uygulamanın kendi sayfasıyla sorulur,
//  widgets/bildirim_izni_sayfasi.dart)
// - Ana Sayfa'ya dönüşteki geçiş reklamı hazırlanır (providers/reklam_provider.dart)
// - 3 farklı gün oyun bitirildikten sonra iyi sonuçlu bir oyunda bir kez "uygulamayı puanla" sorulur
class OyunSonu {
  final Hatirlatma _hatirlatma;
  final PuanlamaIstegi _puanlama;
  final String Function() _bugun;
  final GecisYoneticisi? _gecis;

  OyunSonu(this._hatirlatma, this._puanlama, {String Function()? bugun, this._gecis})
      : _bugun = bugun ?? bugununTarihi;

  Future<void> oyunBitti({required String gunlukOyunTipi, required int skor}) async {
    // Beklenmez; hata olursa dönüşte reklam çıkmaz
    _gecis?.oyunBitti(gunlukOyunTipi).ignore();
    try {
      await _hatirlatma.bugunuIptalEt();
    } catch (_) {
      // Hatırlatma oyunu asla bozmasın
    }
    try {
      await _puanlama.oyunBitti(gunlukOyunTipi: gunlukOyunTipi, skor: skor, bugun: _bugun());
    } catch (_) {}
  }
}

final oyunSonuProvider =
    Provider<OyunSonu>((ref) => OyunSonu(ref.watch(hatirlatmaProvider), ref.watch(puanlamaProvider),
        gecis: ref.watch(gecisYoneticisiProvider)));
