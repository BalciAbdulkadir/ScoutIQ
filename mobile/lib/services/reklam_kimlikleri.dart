import 'package:flutter/foundation.dart';

// AdMob kimlikleri. Gerçek kimlikler geldiğinde SADECE bu dosya ve AndroidManifest.xml'deki APPLICATION_ID değişir
// (Android uygulama kimliğini manifest'ten okur; ikisinin aynı olduğunu android_yapilandirma_test.dart denetler).
//
// Reklam birimleri: gerçekleri sadece release derlemede kullanılır. Debug derlemede ve gerçek kimlik boşken Google'ın
// test birimleri gelir. Test biriminde ödül verilmez: sunucu sadece kendi ödüllü birimimizin doğrulamasını kabul eder.

const admobUygulamaKimligi = 'ca-app-pub-3940256099942544~3347511713'; // Google'ın test uygulaması

const _gercekGecisBirimi = '';
const _gercekOdulluBirimi = '';

const testGecisBirimi = 'ca-app-pub-3940256099942544/1033173712';
const testOdulluBirimi = 'ca-app-pub-3940256099942544/5224354917';

String reklamBirimi({required String gercek, required String test, bool release = kReleaseMode}) =>
    release && gercek.isNotEmpty ? gercek : test;

final gecisBirimi = reklamBirimi(gercek: _gercekGecisBirimi, test: testGecisBirimi);
final odulluBirimi = reklamBirimi(gercek: _gercekOdulluBirimi, test: testOdulluBirimi);
