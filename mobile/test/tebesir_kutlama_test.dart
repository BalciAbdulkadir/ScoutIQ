import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/models/izgara.dart';
import 'package:mobile/screens/bingo_screen.dart';
import 'package:mobile/screens/izgara_screen.dart';
import 'package:mobile/services/oyun_deposu.dart';
import 'package:mobile/widgets/tebesir.dart';

import 'bingo_test.dart' show bingoDeposu;
import 'game_screen_test.dart' show ekraniAc, gonder, gonderButonu, yaz;
import 'izgara_test.dart' show izgaraDeposu;
import 'yardimcilar/sahte_oyun_deposu.dart';

final tik = find.byType(TebesirTiki);
final tikCizimi = find.descendant(of: tik, matching: find.byType(CustomPaint));

TebesirKutlamasi kutlama(WidgetTester tester) =>
    tester.widget<TebesirKutlamasi>(find.byType(TebesirKutlamasi, skipOffstage: false));

void telefon(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
}

Future<void> ac(WidgetTester tester, SahteOyunDeposu depo, Widget ekran) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [oyunDeposuProvider.overrideWithValue(depo)],
    child: MaterialApp(home: ekran),
  ));
  await tester.pumpAndSettle();
}

// Kesişim'i oynar: verilen sıradaki sorular yanlış, diğerleri doğru cevaplanır
Future<void> kesisimiBitir(WidgetTester tester, {Set<int> yanlislar = const {}}) async {
  for (var i = 0; i < 5; i++) {
    await yaz(tester, 'ar');
    await tester.tap(find.text(yanlislar.contains(i) ? 'Mesut Özil' : 'Arda Güler'));
    await tester.pump();
    await gonder(tester);
  }
}

void main() {
  group('TebesirTiki', () {
    Future<void> tahmin(WidgetTester tester, String isim) async {
      await ekraniAc(tester);
      await yaz(tester, 'ar');
      await tester.tap(find.text(isim));
      await tester.pump();
      await tester.tap(gonderButonu);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('doğru tahminde çıkar, 1,2 saniye sonra çizmez', (tester) async {
      await tahmin(tester, 'Arda Güler');
      expect(tikCizimi, findsOneWidget);

      await tester.pump(const Duration(milliseconds: 900));
      await tester.pump();
      expect(tikCizimi, findsNothing);
      await tester.pumpAndSettle();
    });

    testWidgets('yanlış tahminde çıkmaz', (tester) async {
      await tahmin(tester, 'Mesut Özil');
      expect(tik, findsNothing);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
    });

    testWidgets('kendi süresi 1,1 saniyedir; animasyonlar kapalıyken 600 ms görünür', (tester) async {
      Future<void> goster({required bool kapali}) => tester.pumpWidget(MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: kapali),
              child: Center(child: TebesirTiki(key: ValueKey(kapali))),
            ),
          ));

      await goster(kapali: false);
      await tester.pump(const Duration(milliseconds: 1000));
      expect(tikCizimi, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 150));
      expect(tikCizimi, findsNothing);

      // Telefonun ayarı: Flutter normal animasyonların süresini kısaltır
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await goster(kapali: true);
      await tester.pump(const Duration(milliseconds: 500));
      expect(tikCizimi, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 150));
      expect(tikCizimi, findsNothing);
    });

    testWidgets("Bingo'da sadece son doğru kutuda çıkar", (tester) async {
      telefon(tester);
      await ac(tester, bingoDeposu(), const BingoScreen());

      await tester.tap(find.text('Kulüp 3')); // yanlış kutu
      await tester.pumpAndSettle();
      expect(tik, findsNothing);

      await tester.tap(find.text('Kulüp 0'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tikCizimi, findsOneWidget);
      await tester.pumpAndSettle();
      expect(tikCizimi, findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('TebesirKutlamasi', () {
    testWidgets('oyun iyi sonuçla bitince oval ve toz vardır (4/5)', (tester) async {
      telefon(tester);
      await ekraniAc(tester);
      await kesisimiBitir(tester, yanlislar: {1});

      expect(find.descendant(of: find.byType(TebesirKutlamasi), matching: find.text('4/5')), findsOneWidget);
      expect(kutlama(tester).kutla, isTrue);
      expect(kutlama(tester).toz, isTrue);
    });

    testWidgets('düşük skorda toz yoktur, oval çizilir (2/5)', (tester) async {
      telefon(tester);
      await ekraniAc(tester);
      await kesisimiBitir(tester, yanlislar: {0, 1, 2});

      expect(kutlama(tester).kutla, isTrue);
      expect(kutlama(tester).toz, isFalse);
    });

    // Kesişim, Bonservis ve Kariyer'de bitmiş oyun tekrar açılınca bitiş ekranı değil mesaj kartı gelir
    testWidgets('bitmiş oyun tekrar açılınca kutlama oynamaz', (tester) async {
      telefon(tester);
      final depo = izgaraDeposu((d) {
        d.kayit = {'skor': 9, 'durum': 'tamamlandi'};
        d.izgaraTahminListesi = [
          for (var i = 0; i < 9; i++) IzgaraTahmini(sira: i + 1, oyuncuIsim: 'Oyuncu $i', hucre: i),
        ];
      });
      await ac(tester, depo, const IzgaraScreen(zorluk: IzgaraZorlugu.orta));

      expect(find.text('9/9'), findsOneWidget);
      expect(kutlama(tester).kutla, isFalse);
      expect(kutlama(tester).toz, isFalse);
    });

    testWidgets('bitiş ekranı kaydırılıp geri gelinince kutlama tekrar oynamaz', (tester) async {
      Widget liste(bool kutla) => MaterialApp(
            home: ListView(children: [
              TebesirKutlamasi(kutla: kutla, toz: kutla, child: const Text('5/5')),
              const SizedBox(height: 5000),
            ]),
          );
      await tester.pumpWidget(liste(true));
      await tester.pumpAndSettle();
      final once = tester.state(find.byType(TebesirKutlamasi));

      await tester.drag(find.byType(ListView), const Offset(0, -4000));
      await tester.pumpAndSettle();
      expect(tester.state(find.byType(TebesirKutlamasi, skipOffstage: false)), same(once));
    });
  });
}
