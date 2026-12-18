import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/models/oyun_modu.dart';
import 'package:mobile/models/seri.dart';
import 'package:mobile/providers/hub_provider.dart';
import 'package:mobile/widgets/oyun_karti.dart';
import 'package:mobile/widgets/seri_koruma_notu.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _izgara = oyunModlari.firstWhere((m) => m.tip == 'izgara');

Future<void> _kutucuk(WidgetTester tester, {required int seri, required bool korumaHazir}) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OyunKarti(mod: _izgara, bugunkuSkor: null, seri: seri, korumaHazir: korumaHazir, onTap: () {}),
        ),
      ),
    );

Future<void> _notuAc(WidgetTester tester, Map<String, SeriAyrintisi> ayrintilar) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [
      bugunProvider.overrideWithBuild((ref, _) => '2026-12-18'),
      seriAyrintilariProvider.overrideWith((ref) async => ayrintilar),
    ],
    child: const MaterialApp(home: Scaffold(body: SeriKorumaNotu(oyunTipi: 'izgara_zor'))),
  ));
  await tester.pumpAndSettle();
}

const _notMetni = 'Dün oynamadın ama seri koruman serini kurtardı 🛡️';

void main() {
  group('Model', () {
    test('seri_ayrintilari dönüşü okunur, bozuk oyun atlanır', () {
      final ayrintilar = seriAyrintilariniOku({
        'izgara': {'seri': 3, 'koruma_hazir': false, 'son_koruma': '2026-12-16', 'en_uzun': 11},
        'bingo': 'bozuk',
      });

      expect(ayrintilar.keys, ['izgara']);
      final izgara = ayrintilar['izgara']!;
      expect((izgara.seri, izgara.korumaHazir, izgara.enUzun), (3, false, 11));
      expect(izgara.sonKoruma, DateTime(2026, 12, 16));
      expect(seriAyrintilariniOku(null), isEmpty);
    });

    test('koruma kaç gün sonra hazır, dün korundu mu', () {
      final ayrinti = SeriAyrintisi(seri: 3, korumaHazir: false, sonKoruma: DateTime(2026, 12, 16), enUzun: 3);

      expect(ayrinti.korumayaKalanGun(DateTime(2026, 12, 19)), 4);
      expect(ayrinti.dunKorundu(DateTime(2026, 12, 17)), isTrue);
      expect(ayrinti.dunKorundu(DateTime(2026, 12, 18)), isFalse);
      expect(const SeriAyrintisi(seri: 3, korumaHazir: true, enUzun: 3).korumayaKalanGun(DateTime(2026, 12, 19)), 0);
    });
  });

  group('Kutucuk', () {
    testWidgets('koruma hazırsa ve seri en az 2 ise alevin yanında kalkan', (tester) async {
      await _kutucuk(tester, seri: 3, korumaHazir: true);
      expect(find.text('🔥 3'), findsOneWidget);
      expect(find.byIcon(Icons.shield_outlined), findsOneWidget);
    });

    testWidgets('seri 1 ya da koruma hazır değilse kalkan yok', (tester) async {
      await _kutucuk(tester, seri: 1, korumaHazir: true);
      expect(find.byIcon(Icons.shield_outlined), findsNothing);

      await _kutucuk(tester, seri: 5, korumaHazir: false);
      expect(find.byIcon(Icons.shield_outlined), findsNothing);
    });
  });

  group('Bitiş notu', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    testWidgets('dün korunarak süren seride bir kez gösterilir', (tester) async {
      final ayrintilar = {
        'izgara': SeriAyrintisi(seri: 4, korumaHazir: false, sonKoruma: DateTime(2026, 12, 17), enUzun: 4),
      };
      await _notuAc(tester, ayrintilar);
      expect(find.text(_notMetni), findsOneWidget);
      final tercihler = await SharedPreferences.getInstance();
      expect(tercihler.getBool(SeriKorumaNotu.anahtar('izgara', '2026-12-18')), isTrue);

      // Aynı gün ikinci açılışta gösterilmez
      await tester.pumpWidget(const SizedBox());
      await _notuAc(tester, ayrintilar);
      expect(find.text(_notMetni), findsNothing);
    });

    testWidgets('dün korunmadıysa ya da seri okunamadıysa not yok', (tester) async {
      await _notuAc(tester, {
        'izgara': SeriAyrintisi(seri: 4, korumaHazir: false, sonKoruma: DateTime(2026, 12, 10), enUzun: 4),
      });
      expect(find.text(_notMetni), findsNothing);

      await _notuAc(tester, const {});
      expect(find.text(_notMetni), findsNothing);
    });
  });
}
