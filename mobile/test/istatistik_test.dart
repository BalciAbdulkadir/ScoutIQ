import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/models/istatistik.dart';
import 'package:mobile/providers/hub_provider.dart';
import 'package:mobile/screens/istatistik_screen.dart';
import 'package:mobile/services/oyun_deposu.dart';
import 'package:mobile/theme/tema.dart';
import 'package:mobile/widgets/skor_cubuklari.dart';
import 'profil_test.dart' show profiliAc;
import 'yardimcilar/sahte_oyun_deposu.dart';

// Sunucunun (064) döndürdüğü biçimde: Kesişim (zorluklu, koruma 4 gün sonra hazır) ve Bingo (zorluksuz, koruma hazır)
final _json = <String, dynamic>{
  'genel': {'oyun': 1214, 'puan': 18420, 'ilk_gun': '2026-11-20'},
  'oyunlar': {
    'bingo': {
      'gun': 5,
      'ortalama': 9.4,
      'en_iyi': 12,
      'puan': 900,
      'seri': 2,
      'en_uzun': 4,
      'koruma_hazir': true,
      'son_koruma': null,
      'dagilim': [
        {'skor': 8, 'sayi': 2},
        {'skor': 12, 'sayi': 3},
      ],
    },
    'kesisim': {
      'gun': 31,
      'ortalama': 6.4,
      'en_iyi': 10,
      'puan': 4210,
      'seri': 3,
      'en_uzun': 11,
      'koruma_hazir': false,
      'son_koruma': '2026-12-16',
      'dagilim': [
        {'skor': 4, 'sayi': 9},
        {'skor': 6, 'sayi': 9},
        {'skor': 10, 'sayi': 4},
      ],
      'zorluk': {'kolay': 10, 'orta': 15, 'zor': 6},
    },
  },
};

Future<SahteOyunDeposu> _ekran(WidgetTester tester, [void Function(SahteOyunDeposu)? ayarla]) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  final depo = SahteOyunDeposu()..istatistikler = Istatistikler.fromJson(_json);
  ayarla?.call(depo);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      oyunDeposuProvider.overrideWithValue(depo),
      bugunProvider.overrideWithBuild((ref, _) => '2026-12-19'),
    ],
    child: MaterialApp(theme: uygulamaTemasi(), home: const IstatistikScreen()),
  ));
  await tester.pumpAndSettle();
  return depo;
}

void main() {
  group('Model', () {
    test('sunucu dönüşü okunur, eksik zorluk 0 sayılır', () {
      final i = Istatistikler.fromJson(_json);
      expect((i.oyun, i.puan, i.ilkGun), (1214, 18420, DateTime(2026, 11, 20)));
      final k = i.oyunlar['kesisim']!;
      expect((k.gun, k.ortalama, k.enIyi, k.puan, k.seri.seri, k.seri.enUzun), (31, 6.4, 10, 4210, 3, 11));
      expect(k.zorluk, {'kolay': 10, 'orta': 15, 'zor': 6});
      expect(i.oyunlar['bingo']!.zorluk, isNull);
      expect(
        OyunIstatistigi.fromJson({
          'zorluk': {'orta': 2},
        }).zorluk,
        {'kolay': 0, 'orta': 2, 'zor': 0},
      );
    });

    test('en sık skor; eşitlikte yüksek olan', () {
      expect(Istatistikler.fromJson(_json).oyunlar['kesisim']!.enSikSkor, 6);
      expect(Istatistikler.fromJson(_json).oyunlar['bingo']!.enSikSkor, 12);
    });

    test('hiç oyun yoksa boş', () {
      expect(Istatistikler.fromJson({'genel': {'oyun': 0, 'puan': 0, 'ilk_gun': null}, 'oyunlar': {}}).bos, isTrue);
    });
  });

  group('Ekran', () {
    testWidgets('genel kutular ve oyun kartları ana menü sırasıyla', (tester) async {
      await _ekran(tester);

      expect(find.text('1.214'), findsOneWidget);
      expect(find.text('18.420'), findsOneWidget);
      expect(find.text('20 Kasım 2026'), findsOneWidget);
      expect(find.text('3,2'), findsOneWidget); // Kesişim ortalaması doğru sayısıyla: 6,4 / 2
      expect(find.text('5'), findsWidgets); // En iyi 10 / 2
      expect(find.text('9,4'), findsOneWidget); // Bingo bölünmez
      expect(find.text('4.210'), findsOneWidget);
      // Kesişim, ana menüde Bingo'dan önce
      final kesisim = tester.getTopLeft(find.text('FL KESİŞİM')).dy;
      final bingo = tester.getTopLeft(find.text('FL BİNGO')).dy;
      expect(kesisim, lessThan(bingo));
      // Oynanmamış oyunun kartı yok
      expect(find.text('FL IZGARA'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Kariyer ortalaması ve en iyisi doğru sayısıyla (skor ÷ 2)', (tester) async {
      await _ekran(tester, (d) => d.istatistikler = Istatistikler.fromJson({
            'genel': {'oyun': 4, 'puan': 300, 'ilk_gun': '2026-12-19'},
            'oyunlar': {
              'kariyer': {
                'gun': 4,
                'ortalama': 7.0,
                'en_iyi': 10,
                'puan': 300,
                'seri': 1,
                'en_uzun': 4,
                'koruma_hazir': true,
                'son_koruma': null,
                'dagilim': [
                  {'skor': 6, 'sayi': 2},
                  {'skor': 8, 'sayi': 2},
                ],
                'zorluk': {'kolay': 1, 'orta': 3, 'zor': 0},
              },
            },
          }));

      expect(find.text('FL KARİYER'), findsOneWidget);
      expect(find.text('3,5'), findsOneWidget); // 7 / 2
      final cubuk = tester.widget<SkorCubuklari>(find.byType(SkorCubuklari));
      expect(cubuk.enYuksek, 5);
      expect(cubuk.dagilim, {3: 2, 4: 2});
      expect(tester.takeException(), isNull);
    });

    testWidgets('seri, koruma durumu ve zorluk hapları', (tester) async {
      await _ekran(tester);

      expect(find.text('🔥 3 gün · En uzun 11'), findsOneWidget);
      expect(find.text('🛡️ Seri koruma 4 gün sonra hazır'), findsOneWidget); // 16 Aralık + 7 - 19 Aralık
      expect(find.text('🛡️ Seri koruma hazır'), findsOneWidget); // Bingo
      expect(find.text('Kolay 10'), findsOneWidget);
      expect(find.text('Orta 15'), findsOneWidget);
      expect(find.text('Zor 6'), findsOneWidget);
      expect(find.textContaining('Seri koruma: Bir gün oynamazsan'), findsOneWidget);
    });

    testWidgets('skor dağılımı: Kesişim doğru sayısıyla (0–5), en sık skor vurgulu', (tester) async {
      await _ekran(tester);

      final cubuklar = tester.widgetList<SkorCubuklari>(find.byType(SkorCubuklari)).toList();
      expect(cubuklar.length, 2);
      final kesisim = cubuklar.firstWhere((c) => c.enYuksek == 5);
      expect((kesisim.adim, kesisim.vurgu), (1, 3));
      expect(kesisim.dagilim, {2: 9, 3: 9, 5: 4});
      final bingo = cubuklar.firstWhere((c) => c.enYuksek == 12);
      expect((bingo.adim, bingo.vurgu), (1, 12));
    });

    testWidgets('hiç oyun yoksa açıklama', (tester) async {
      await _ekran(tester, (d) => d.istatistikler = const Istatistikler(oyun: 0, puan: 0));

      expect(
        find.text('Henüz bitirilmiş oyunun yok. İlk oyununu bitirince istatistiklerin burada görünür.'),
        findsOneWidget,
      );
      expect(find.byType(SkorCubuklari), findsNothing);
    });

    testWidgets('hata olursa "Tekrar dene", dokununca yüklenir', (tester) async {
      final depo = await _ekran(tester, (d) => d.istatistikler = null);

      expect(find.text('İstatistikler yüklenemedi.'), findsOneWidget);
      depo.istatistikler = Istatistikler.fromJson(_json);
      final once = depo.istatistikIstekSayisi;
      await tester.tap(find.text('Tekrar dene'));
      await tester.pumpAndSettle();

      expect(find.text('FL KESİŞİM'), findsOneWidget);
      expect(depo.istatistikIstekSayisi, greaterThan(once));
    });

    testWidgets('aşağı çekince yenilenir', (tester) async {
      final depo = await _ekran(tester);

      await tester.fling(find.text('Bitirilen oyun'), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();

      expect(depo.istatistikIstekSayisi, 2);
    });
  });

  testWidgets('Profilim\'de takma adın altında satır; dokununca sayfa açılır, geri okuyla döner', (tester) async {
    final depo = SahteOyunDeposu()..istatistikler = Istatistikler.fromJson(_json);
    await profiliAc(tester, ek: [oyunDeposuProvider.overrideWithValue(depo)]);

    expect(find.text('İstatistiklerim'), findsOneWidget);
    await tester.tap(find.text('İstatistiklerim'));
    await tester.pumpAndSettle();

    expect(find.byType(IstatistikScreen), findsOneWidget);
    expect(find.text('İSTATİSTİKLERİM'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(IstatistikScreen), findsNothing);
    expect(find.text('İstatistiklerim'), findsOneWidget);
  });
}
