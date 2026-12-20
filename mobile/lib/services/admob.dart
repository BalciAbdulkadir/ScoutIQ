import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'odullu_reklam.dart';
import 'reklam_kaynagi.dart';
import 'reklam_kimlikleri.dart';

// Google'ın verdiği yüklü reklam 1 saat geçerlidir; süresi dolmadan bırakılır
const _reklamOmru = Duration(minutes: 55);

AdRequest reklamIstegi({required bool kisisel}) => AdRequest(nonPersonalizedAds: !kisisel);

// Reklam SDK'sının (google_mobile_ads) kullanıldığı tek dosya
class AdmobKaynagi implements ReklamKaynagi {
  bool _kisisel = false;

  AdRequest _istek() => reklamIstegi(kisisel: _kisisel);

  @override
  late final AdmobOdullu odullu = AdmobOdullu(_istek);

  @override
  late final AdmobGecis gecis = AdmobGecis(_istek);

  @override
  Future<void> onayiGuncelle() {
    final bitti = Completer<void>();
    void bitir() {
      if (!bitti.isCompleted) bitti.complete();
    }

    // Hata olursa (bağlantı yok) önceki oturumda verilen karar geçerlidir: istekIzni onu okur
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () => ConsentForm.loadAndShowConsentFormIfRequired((_) => bitir()).catchError((_) => bitir()),
      (_) => bitir(),
    );
    return bitti.future;
  }

  @override
  Future<bool> istekIzni() => ConsentInformation.instance.canRequestAds();

  @override
  Future<bool> tercihGerekli() async =>
      await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
      PrivacyOptionsRequirementStatus.required;

  @override
  Future<bool> tercihleriAc() async {
    FormError? hata;
    await ConsentForm.showPrivacyOptionsForm((h) => hata = h);
    return hata == null;
  }

  @override
  Future<void> baslat({required bool kisisel}) async {
    _kisisel = kisisel;
    await MobileAds.instance.initialize();
  }
}

class AdmobOdullu implements OdulluReklam {
  final AdRequest Function() _istek;

  AdmobOdullu(this._istek);

  @override
  final ValueNotifier<bool> hazir = ValueNotifier(false);

  RewardedAd? _reklam;
  Timer? _omur;
  bool _yukleniyor = false;

  // Elindeki reklamı verir; artık yüklü reklam yoktur
  RewardedAd? _al() {
    _omur?.cancel();
    final reklam = _reklam;
    _reklam = null;
    hazir.value = false;
    return reklam;
  }

  @override
  void yukle() {
    if (_yukleniyor || _reklam != null) return;
    _yukleniyor = true;
    unawaited(RewardedAd.load(
      adUnitId: odulluBirimi,
      request: _istek(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (reklam) {
          _yukleniyor = false;
          _reklam = reklam;
          _omur = Timer(_reklamOmru, () => _al()?.dispose());
          hazir.value = true;
        },
        onAdFailedToLoad: (_) => _yukleniyor = false,
      ),
    ).catchError((_) {
      _yukleniyor = false;
    }));
  }

  @override
  Future<bool> goster({required String teklifId, required String kullaniciId}) async {
    final reklam = _al();
    if (reklam == null) return false;

    final kapandi = Completer<bool>();
    var kazanildi = false;
    void bitir(bool sonuc) {
      reklam.dispose();
      if (!kapandi.isCompleted) kapandi.complete(sonuc);
    }

    reklam.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (_) => bitir(kazanildi),
      onAdFailedToShowFullScreenContent: (_, _) => bitir(false),
    );
    try {
      // Bu iki değer AdMob'un sunucu doğrulamasıyla geri gelir (supabase/functions/odul-dogrula). Yazılamazsa reklam
      // gösterilmez: izlenen reklamın ödülü doğrulanamazdı.
      await reklam.setServerSideOptions(ServerSideVerificationOptions(userId: kullaniciId, customData: teklifId));
      await reklam.show(onUserEarnedReward: (_, _) => kazanildi = true);
    } catch (_) {
      bitir(false);
    }
    return kapandi.future;
  }
}

class AdmobGecis implements GecisReklami {
  final AdRequest Function() _istek;

  AdmobGecis(this._istek);

  InterstitialAd? _reklam;
  Timer? _omur;
  bool _yukleniyor = false;

  @override
  bool get hazir => _reklam != null;

  InterstitialAd? _al() {
    _omur?.cancel();
    final reklam = _reklam;
    _reklam = null;
    return reklam;
  }

  @override
  void yukle() {
    if (_yukleniyor || _reklam != null) return;
    _yukleniyor = true;
    unawaited(InterstitialAd.load(
      adUnitId: gecisBirimi,
      request: _istek(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (reklam) {
          _yukleniyor = false;
          _reklam = reklam;
          _omur = Timer(_reklamOmru, () => _al()?.dispose());
        },
        onAdFailedToLoad: (_) => _yukleniyor = false,
      ),
    ).catchError((_) {
      _yukleniyor = false;
    }));
  }

  @override
  void goster() {
    final reklam = _al();
    if (reklam == null) return;
    reklam.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (r) => r.dispose(),
      onAdFailedToShowFullScreenContent: (r, _) => r.dispose(),
    );
    unawaited(reklam.show().catchError((_) => reklam.dispose()));
  }
}
