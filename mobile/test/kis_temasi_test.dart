// GEÇİCİ KIŞ TEMASI testleri (15 Aralık 2026). Kış bitince lib/kis/ ile birlikte silinecek.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/kis/kar_yagisi.dart';
import 'package:mobile/kis/kis_temasi.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ana_kabuk_test.dart' show kabuguAc;
import 'home_screen_test.dart' show ekraniKapat, mevsimDisi;

// Türkiye saatiyle 15 Aralık 2026 öğlen
final mevsimde = DateTime.utc(2026, 12, 15, 9);

// Kar yağarken pumpAndSettle bitmez: zaman elle ilerletilir (400 ms'lik solma dahil)
Future<void> bekle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> sekmeyeGec(WidgetTester tester, String etiket) async {
  await tester.tap(find.text(etiket));
  await bekle(tester);
}

SwitchListTile karAnahtari(WidgetTester tester) =>
    tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Kar yağışı'));

void main() {
  group('kisMevsimiMi (Türkiye saati)', () {
    test('30 Kasım 2026 mevsim dışı', () {
      expect(kisMevsimiMi(DateTime.utc(2026, 11, 30, 20, 59)), isFalse); // 23.59 TR
    });

    test('1 Aralık 2026 mevsimde', () {
      expect(kisMevsimiMi(DateTime.utc(2026, 11, 30, 21)), isTrue); // 1 Aralık 00.00 TR
      expect(kisMevsimiMi(DateTime.utc(2026, 12, 1, 12)), isTrue);
    });

    test('28 Şubat 2027 23.59 mevsimde', () {
      expect(kisMevsimiMi(DateTime.utc(2027, 2, 28, 20, 59)), isTrue);
    });

    test('1 Mart 2027 mevsim dışı', () {
      expect(kisMevsimiMi(DateTime.utc(2027, 2, 28, 21)), isFalse); // 1 Mart 00.00 TR
      expect(kisMevsimiMi(DateTime.utc(2027, 3, 1, 12)), isFalse);
    });
  });

  testWidgets('mevsimde Ana Sayfa\'da kar düğmesi var, kar yağıyor; Profilim\'de "Kar yağışı" açık', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await kabuguAc(tester, saat: mevsimde);
    await bekle(tester);

    expect(find.byTooltip('Karı kapat'), findsOneWidget);
    expect(find.byType(KarYagisi), findsOneWidget);
    expect(find.byType(KarBirikintisi), findsOneWidget);

    await sekmeyeGec(tester, 'Profilim');
    expect(find.text('Kar yağışı'), findsOneWidget);
    expect(karAnahtari(tester).value, isTrue);
    // Kar ana ekranın bütün sekmelerinde yağar
    expect(find.byType(KarYagisi), findsOneWidget);
    await ekraniKapat(tester);
  });

  testWidgets('mevsim dışında kar düğmesi, kar ve "Kar yağışı" satırı yok', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await kabuguAc(tester, saat: mevsimDisi);
    await tester.pumpAndSettle();

    expect(find.byTooltip('Karı kapat'), findsNothing);
    expect(find.byTooltip('Karı aç'), findsNothing);
    expect(find.byType(KarYagisi), findsNothing);

    await tester.tap(find.text('Profilim'));
    await tester.pumpAndSettle();
    expect(find.text('PROFİLİM'), findsOneWidget);
    expect(find.text('Kar yağışı'), findsNothing);
    await ekraniKapat(tester);
  });

  testWidgets('kar düğmesi karı kapatır, tercih cihaza yazılır, Profilim\'deki anahtar da kapanır', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await kabuguAc(tester, saat: mevsimde);
    await bekle(tester);

    await tester.tap(find.byTooltip('Karı kapat'));
    await bekle(tester);
    expect(find.text('Kar yağışı kapatıldı'), findsOneWidget);
    expect(find.byType(KarYagisi), findsNothing);
    expect(find.byTooltip('Karı aç'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getBool(karYagisiAnahtari), isFalse);

    await sekmeyeGec(tester, 'Profilim');
    expect(karAnahtari(tester).value, isFalse);

    // Anahtardan tekrar açılır, düğme de güncellenir
    await tester.tap(find.text('Kar yağışı'));
    await bekle(tester);
    expect(karAnahtari(tester).value, isTrue);
    expect(find.byType(KarYagisi), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getBool(karYagisiAnahtari), isTrue);

    await sekmeyeGec(tester, 'Ana Sayfa');
    expect(find.byTooltip('Karı kapat'), findsOneWidget);
    await ekraniKapat(tester);
  });

  testWidgets('kar_yagisi_acik = false ile açılan uygulamada kar yağmaz', (tester) async {
    SharedPreferences.setMockInitialValues({karYagisiAnahtari: false});
    await kabuguAc(tester, saat: mevsimde);
    await bekle(tester);

    expect(find.byType(KarYagisi), findsNothing);
    expect(find.byTooltip('Karı aç'), findsOneWidget);
    // Birikinti mevsim boyunca kalır, sadece yağan kar kapanır
    expect(find.byType(KarBirikintisi), findsOneWidget);
    await ekraniKapat(tester);
  });

  testWidgets('"Animasyonları kaldır" açıkken kar yağmaz', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await kabuguAc(tester, saat: mevsimde, animasyonsuz: true);
    await bekle(tester);

    expect(find.byType(KarYagisi), findsNothing);
    await ekraniKapat(tester);
  });
}
