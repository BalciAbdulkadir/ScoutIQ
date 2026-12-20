import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/odullu_reklam.dart';
import '../services/reklam_deposu.dart';
import '../services/reklam_kaynagi.dart';
import 'ana_sekme_provider.dart';
import 'devam_teklifi_provider.dart';
import 'hub_provider.dart' show bugunProvider;

class ReklamIzni {
  final bool acik; // Ana anahtar açık, onay durumu biliniyor ve SDK başladı: reklam istenebilir
  final bool tercihGerekli; // Profilim'de "Reklam tercihlerim" görünür

  const ReklamIzni({this.acik = false, this.tercihGerekli = false});
}

// Reklam istemenin tek kapısı. Ana kabuk açılınca bir kez çalışır: ayarlar okunur, ana anahtar açıksa onay durumu
// öğrenilir (gerekiyorsa form gösterilir) ve SDK başlatılır. Ana anahtar kapalıysa Google'a hiçbir istek gitmez.
// Bu adımlardan biri başarısızsa uygulama bu açılışta reklamsız çalışır.
class ReklamIzniNotifier extends Notifier<ReklamIzni> {
  bool _denendi = false;
  bool _basladi = false;
  bool _kisisel = false;

  ReklamKaynagi get _kaynak => ref.read(reklamKaynagiProvider);

  @override
  ReklamIzni build() => const ReklamIzni();

  Future<void> baslat() async {
    if (_denendi) return;
    _denendi = true;
    try {
      // İlk açılış günü anahtar kapalıyken de yazılır: muafiyet o günden sayılır
      await ref.read(gecisDeposuProvider).ilkAcilis(ref.read(bugunProvider));
      final ayar = await ref.read(reklamDeposuProvider).ayarlar();
      if (!ayar.anaAcik) return;
      _kisisel = ayar.kisiselAcik;
      await _kaynak.onayiGuncelle();
      await _yenile();
    } catch (_) {}
  }

  // Profilim'deki "Reklam tercihlerim". false: form açılamadı.
  Future<bool> tercihleriAc() async {
    try {
      if (!await _kaynak.tercihleriAc()) return false;
      await _yenile();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _yenile() async {
    final izinli = await _kaynak.istekIzni();
    if (izinli && !_basladi) {
      await _kaynak.baslat(kisisel: _kisisel);
      _basladi = true;
    }
    final tercihGerekli = await _kaynak.tercihGerekli();
    if (ref.mounted) state = ReklamIzni(acik: izinli, tercihGerekli: tercihGerekli);
  }
}

final reklamIzniProvider = NotifierProvider<ReklamIzniNotifier, ReklamIzni>(ReklamIzniNotifier.new);

// İzin yokken boş hâl: hiçbir zaman hazır değildir, teklif çıkmaz
final odulluReklamProvider = Provider<OdulluReklam>((ref) =>
    ref.watch(reklamIzniProvider).acik ? ref.watch(reklamKaynagiProvider).odullu : const KapaliReklam());

// Geçiş reklamı: sadece biten oyunun ekranından Ana Sayfa'ya dönerken. Karar oyun bitince arka planda verilir
// (ayarlar, sıklık, açık oyun) ve reklam o sırada yüklenir; dönüşte hiçbir şey beklenmez.
class GecisYoneticisi {
  final Ref _ref;

  GecisYoneticisi(this._ref);

  // Biten oyunun kararı. null: bu dönüşte reklam yok ve sayaç ilerlemez.
  ({GecisSayaci sayac, bool sira})? _karar;
  int _oyunNo = 0;

  GecisReklami get _reklam => _ref.read(reklamKaynagiProvider).gecis;
  GecisDeposu get _depo => _ref.read(gecisDeposuProvider);

  // Oyun oynanırken bitti (services/oyun_sonu.dart çağırır; bitmiş oyunu açmak sayılmaz)
  Future<void> oyunBitti(String gunlukOyunTipi) async {
    final no = ++_oyunNo;
    _karar = null;
    if (!_ref.read(reklamIzniProvider).acik) return;
    if (_ref.read(devamTeklifiProvider(gunlukOyunTipi).notifier).odulluIzlendi) return;

    // Anahtar oyun sırasında kapatılmış olabilir: her oyunda yeniden okunur
    final ayar = await _ref.read(reklamDeposuProvider).ayarlar();
    if (!ayar.anaAcik || !ayar.gecisAcik) return;

    final bugun = _ref.read(bugunProvider);
    final ilk = await _depo.ilkAcilis(bugun);
    if (_gunFarki(ilk, bugun) < ayar.gecisMuafiyetGun) return;

    final kayit = await _depo.oku();
    final gunluk = kayit.gun == bugun ? kayit.gunluk : 0;
    if (gunluk >= ayar.gecisGunlukSinir) return;

    final sira = kayit.oyun + 1 >= ayar.gecisAraligi;
    if (sira && await _ref.read(reklamDeposuProvider).sureliOyunAcik()) return;
    if (no != _oyunNo) return; // Bu arada menüye dönüldü

    _karar = (sayac: (oyun: kayit.oyun, gun: bugun, gunluk: gunluk), sira: sira);
    if (sira) _reklam.yukle();
  }

  // Oyun ekranı kapandı. Bitiş ekranından Sıralama'ya geçildiyse reklam yok.
  void ekranKapandi() {
    final karar = _karar;
    _karar = null;
    _oyunNo++;
    if (karar == null || _ref.read(anaSekmeProvider) != AnaSekme.anaSayfa) return;

    final (:oyun, :gun, :gunluk) = karar.sayac;
    if (!karar.sira) {
      _yaz((oyun: oyun + 1, gun: gun, gunluk: gunluk));
    } else if (_reklam.hazir) {
      _reklam.goster();
      _yaz((oyun: 0, gun: gun, gunluk: gunluk + 1));
    }
  }

  void _yaz(GecisSayaci sayac) => unawaited(_depo.yaz(sayac).catchError((_) {}));

  static int _gunFarki(String once, String sonra) =>
      DateTime.parse('${sonra}T00:00:00Z').difference(DateTime.parse('${once}T00:00:00Z')).inDays;
}

final gecisYoneticisiProvider = Provider<GecisYoneticisi>(GecisYoneticisi.new);
