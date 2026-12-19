import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/dil/dil.dart';
import 'package:mobile/dil/dil_secimi.dart';
import 'package:mobile/kis/kis_temasi.dart';
import 'package:mobile/models/puan.dart';
import 'package:mobile/providers/auth_provider.dart';
import 'package:mobile/providers/hub_provider.dart';
import 'package:mobile/screens/guncelleme_screen.dart';
import 'package:mobile/screens/profil_screen.dart';
import 'package:mobile/services/oyun_deposu.dart';
import 'package:mobile/services/surum_kontrolu.dart';
import 'package:mobile/theme/tema.dart';
import 'package:shared_preferences/shared_preferences.dart';

// KIŞ TEMASI: geçici, kış bitince silinecek
import 'home_screen_test.dart' show mevsimDisi;
import 'profil_test.dart' show SahteAuthService;
import 'yardimcilar/sahte_oyun_deposu.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => seciliDil = 'tr');

  test('varsayılan dil: cihaz Türkçeyse Türkçe, diğer her durumda İngilizce; elle seçim önce gelir', () async {
    expect(await baslangicDili(const Locale('tr', 'TR')), 'tr');
    expect(await baslangicDili(const Locale('en', 'GB')), 'en');
    expect(await baslangicDili(const Locale('de')), 'en');
    SharedPreferences.setMockInitialValues({dilAnahtari: 'tr'});
    expect(await baslangicDili(const Locale('en')), 'tr');
    SharedPreferences.setMockInitialValues({dilAnahtari: 'fr'}); // Bozuk kayıt
    expect(await baslangicDili(const Locale('tr')), 'tr');
  });

  test('seçim cihazda saklanır, sunucuya yazılır; bağlantı yoksa ana kabuk açılınca yeniden yazılır', () async {
    final depo = SahteOyunDeposu()..dilHataVerir = true;
    final c = ProviderContainer(overrides: [oyunDeposuProvider.overrideWithValue(depo)]);
    addTearDown(c.dispose);

    await c.read(dilProvider.notifier).sec('en');
    expect((seciliDil, c.read(dilProvider)), ('en', 'en'));
    expect((await SharedPreferences.getInstance()).getString(dilAnahtari), 'en');
    expect(depo.kaydedilenDiller, isEmpty);

    depo.dilHataVerir = false;
    depo.sunucudakiDil = 'tr'; // Profilde eski dil dursa da yazılamamış seçim kazanır
    await c.read(dilProvider.notifier).esitle();
    expect(depo.kaydedilenDiller, ['en']);
    expect((seciliDil, depo.sunucudakiDil), ('en', 'en'));
    await c.read(dilProvider.notifier).esitle();
    expect(depo.kaydedilenDiller, ['en']); // Yazıldıktan sonra tekrar yazılmaz
  });

  test('yeni telefonda profildeki dil okunur ve cihazda saklanır', () async {
    final depo = SahteOyunDeposu()..sunucudakiDil = 'en';
    final c = ProviderContainer(overrides: [oyunDeposuProvider.overrideWithValue(depo)]);
    addTearDown(c.dispose);
    await c.read(dilProvider.notifier).esitle();
    expect((seciliDil, c.read(dilProvider)), ('en', 'en'));
    expect((await SharedPreferences.getInstance()).getString(dilAnahtari), 'en');
    expect(depo.kaydedilenDiller, isEmpty);
  });

  testWidgets('profilde dil yoksa cihazın dili: aynı telefonda kalmış başka hesabın seçimi geçmez', (tester) async {
    tester.platformDispatcher.localeTestValue = const Locale('tr', 'TR');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    SharedPreferences.setMockInitialValues({dilAnahtari: 'en'});
    seciliDil = 'en';
    final depo = SahteOyunDeposu();
    final c = ProviderContainer(overrides: [oyunDeposuProvider.overrideWithValue(depo)]);
    addTearDown(c.dispose);
    await c.read(dilProvider.notifier).esitle();
    expect(seciliDil, 'tr');
    expect(depo.kaydedilenDiller, isEmpty);
  });

  test('bağlantı yoksa dil olduğu gibi kalır', () async {
    SharedPreferences.setMockInitialValues({dilAnahtari: 'en'});
    seciliDil = 'en';
    final depo = SahteOyunDeposu()..dilHataVerir = true;
    final c = ProviderContainer(overrides: [oyunDeposuProvider.overrideWithValue(depo)]);
    addTearDown(c.dispose);
    await c.read(dilProvider.notifier).esitle();
    expect(seciliDil, 'en');
    expect((await SharedPreferences.getInstance()).getString(dilAnahtari), 'en');
  });

  test('elle seçim yapılmadıysa sunucuya dil yazılmaz', () async {
    final depo = SahteOyunDeposu();
    final c = ProviderContainer(overrides: [oyunDeposuProvider.overrideWithValue(depo)]);
    addTearDown(c.dispose);
    await c.read(dilProvider.notifier).esitle();
    expect(depo.kaydedilenDiller, isEmpty);
  });

  testWidgets('Profilim\'de dil değişince ekran yeni dilde yazılır', (tester) async {
    final depo = SahteOyunDeposu();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        oyunDeposuProvider.overrideWithValue(depo),
        authServiceProvider.overrideWithValue(SahteAuthService()),
        kullaniciProvider.overrideWithValue(const KullaniciBilgisi(ad: 'Celal Test')),
        // KIŞ TEMASI: geçici, kış bitince silinecek
        kisSaatiProvider.overrideWithValue(mevsimDisi),
      ],
      // Uygulamadaki gibi: const ekran da yeniden çizilir
      child: DilDegisinceCiz(child: MaterialApp(theme: uygulamaTemasi(), home: const ProfilScreen())),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Çıkış yap'), findsOneWidget);
    expect(find.text('Türkçe'), findsOneWidget);

    await tester.tap(find.text('Dil / Language'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();

    expect(find.text('Sign out'), findsOneWidget);
    expect(find.text('Çıkış yap'), findsNothing);
    expect(depo.kaydedilenDiller, ['en']);
  });

  test('takma ad seçmemiş kullanıcının adı seçili dilde; seçilmiş ada dokunulmaz', () {
    const satir = LiderlikSatiri(sira: 1, ad: 'Oyuncu 3FA9', puan: 1, oyun: 1, varsayilan: true);
    const profil = Profil(takmaAd: 'Oyuncu 3FA9', varsayilan: true);
    expect((satir.ad, profil.takmaAd), ('Oyuncu 3FA9', 'Oyuncu 3FA9'));
    seciliDil = 'en';
    expect((satir.ad, profil.takmaAd), ('Player 3FA9', 'Player 3FA9'));
    expect(const Profil(takmaAd: 'Oyuncu', varsayilan: false).takmaAd, 'Oyuncu');
  });

  testWidgets('zorunlu güncelleme: sunucunun Türkçe mesajı İngilizcede gösterilmez', (tester) async {
    expect(guncellemeMesaji('Yeni oyun geldi'), 'Yeni oyun geldi');
    seciliDil = 'en';
    expect(guncellemeMesaji('Yeni oyun geldi'), startsWith('This version is no longer supported'));
    await tester.pumpWidget(ProviderScope(child: MaterialApp(home: GuncellemeScreen(mesaj: guncellemeMesaji(null)))));
    expect(find.text('UPDATE REQUIRED'), findsOneWidget);
  });
}
