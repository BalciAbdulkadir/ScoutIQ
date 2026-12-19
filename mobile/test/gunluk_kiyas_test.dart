import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/models/bingo.dart';
import 'package:mobile/models/gunluk_kiyas.dart';
import 'package:mobile/models/izgara.dart';
import 'package:mobile/models/oyun_modu.dart';
import 'package:mobile/screens/bingo_screen.dart';
import 'package:mobile/screens/bonservis_screen.dart';
import 'package:mobile/screens/game_screen.dart';
import 'package:mobile/screens/izgara_screen.dart';
import 'package:mobile/screens/top10_screen.dart';
import 'package:mobile/services/oyun_deposu.dart';
import 'package:mobile/widgets/gunluk_kiyas.dart';
import 'package:mobile/widgets/skor_cubuklari.dart';
import 'bingo_test.dart' show bingoDeposu;
import 'bonservis_test.dart' show bonservisDeposu;
import 'izgara_test.dart' show izgaraDeposu;
import 'top10_test.dart' show top10Deposu;
import 'yardimcilar/sahte_oyun_deposu.dart';

GunlukKiyas _kiyas({int diger = 1239, int dusuk = 892, int esit = 120, int skor = 7}) => GunlukKiyas(
      diger: diger,
      yeterli: diger >= 10,
      sendenDusuk: diger >= 10 ? dusuk : null,
      esit: diger >= 10 ? esit : null,
      skor: skor,
      dagilim: diger >= 10 ? {0: 12, 3: 40, 7: 121, 9: 30} : const {},
    );

String _duz(KiyasCumlesi c) => '${c.once}${c.vurgu ?? ''}${c.sonra}';

Future<void> _ekran(WidgetTester tester, SahteOyunDeposu depo, Widget ekran) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [oyunDeposuProvider.overrideWithValue(depo)],
    child: MaterialApp(home: ekran),
  ));
  await tester.pumpAndSettle();
}

void main() {
  group('Metin', () {
    test('yüzde aşağı yuvarlanır, binlik ayırıcı nokta', () {
      expect(_kiyas().yuzde, 71); // 892 / 1239 = %71,99
      expect(_duz(kiyasCumlesi(_kiyas())), "Bugün bitiren 1.239 kişinin %71'inden iyisin.");
      expect(kiyasCumlesi(_kiyas()).vurgu, '%71');
    });

    test('herkesten iyiyse kupa', () {
      expect(_duz(kiyasCumlesi(_kiyas(diger: 40, dusuk: 40, esit: 0))), 'Bugün herkesten iyisin! 🏆');
    });

    test('kimseyi geçemediyse küçümsemez', () {
      expect(_duz(kiyasCumlesi(_kiyas(diger: 400, dusuk: 3))), 'Bugün zor geçti. Yarın yeni tahta var.');
    });

    test('diğer bitiren 10 kişiden azsa bekleme metni, soluk', () {
      final c = kiyasCumlesi(_kiyas(diger: 9));
      expect(_duz(c), 'Kıyas için biraz daha oyuncu bekleniyor.');
      expect(c.soluk, isTrue);
    });

    test('Türkçe ek yüzdenin okunuşuna göre', () {
      const beklenen = {
        72: 'sinden',
        71: 'inden',
        40: 'ından',
        30: 'undan',
        10: 'undan',
        50: 'sinden',
        60: 'ından',
        80: 'inden',
        90: 'ından',
        3: 'ünden',
        4: 'ünden',
        6: 'sından',
        9: 'undan',
        100: 'ünden',
      };
      for (final MapEntry(:key, :value) in beklenen.entries) {
        expect(yuzdeAyrilmaEki(key), value, reason: '%$key');
      }
    });

    test('sunucu dönüşü okunur; yeterli değilse dağılım boş', () {
      final k = GunlukKiyas.fromJson({
        'diger': 1239,
        'yeterli': true,
        'senden_dusuk': 892,
        'esit': 120,
        'skor': 7,
        'dagilim': [
          {'skor': 0, 'sayi': 12},
          {'skor': 7, 'sayi': 121},
        ],
      });
      expect((k.diger, k.sendenDusuk, k.esit, k.skor), (1239, 892, 120, 7));
      expect(k.dagilim, {0: 12, 7: 121});

      final az = GunlukKiyas.fromJson({'diger': 4, 'yeterli': false, 'senden_dusuk': null, 'skor': 3, 'dagilim': null});
      expect(az.yuzde, isNull);
      expect(az.dagilim, isEmpty);
      expect(az.sebep, isNull); // 063: sebep alanı yok
    });

    test('puansız oyunda sebep okunur, "az kişi" metniyle karışmaz (065)', () {
      KiyasCumlesi cumle(String sebep) => kiyasCumlesi(
            GunlukKiyas.fromJson({'diger': 25, 'yeterli': false, 'sebep': sebep, 'skor': 3, 'dagilim': null}),
          );
      expect(_duz(cumle('suresiz')), 'Kıyas sadece süreli oyunlarda yapılır.');
      expect(_duz(cumle('cansiz')), 'Kıyas sadece canlı oyunlarda yapılır.');
      expect(_duz(cumle('az_kisi')), 'Kıyas için biraz daha oyuncu bekleniyor.');
      expect(cumle('suresiz').soluk, isTrue);
    });

    test('beş oyunun da kusursuz cümlesi var, hiçbirinde rakam ve yüzde yok', () {
      expect(kusursuzCumleleri.keys, unorderedEquals(oyunModlari.map((m) => m.tip)));
      for (final c in kusursuzCumleleri.values) {
        expect(RegExp(r'[\d%]').hasMatch(c), isFalse, reason: c);
      }
    });
  });

  group('Kusursuz bitiş (065)', () {
    Future<void> kiyasi(
      WidgetTester tester, {
      required String oyun,
      required int skor,
      GunlukKiyas? kiyas,
      int? soruSayisi,
    }) async {
      final depo = SahteOyunDeposu()..kiyas = kiyas;
      await _ekran(
        tester,
        depo,
        Scaffold(body: GunlukKiyasi(oyunId: 'oyun-1', oyun: oyun, skor: skor, soruSayisi: soruSayisi)),
      );
    }

    const kusursuz = {'kesisim': 10, 'bonservis': 10, 'izgara': 9, 'bingo': 12, 'top10': 10, 'kariyer': 10};

    for (final MapEntry(key: oyun, value: tam) in kusursuz.entries) {
      testWidgets('$oyun: $tam skorda özel cümle, bir eksiğinde kıyas', (tester) async {
        await kiyasi(tester, oyun: oyun, skor: tam, kiyas: _kiyas(dusuk: 190, skor: tam));
        expect(find.text(kusursuzCumleleri[oyun]!), findsOneWidget);
        expect(find.textContaining('iyisin', findRichText: true), findsNothing);
        expect(find.byType(SkorCubuklari), findsOneWidget); // Dağılım kusursuz oyuncuya da görünür

        await tester.pumpWidget(const SizedBox());
        await kiyasi(tester, oyun: oyun, skor: tam - 1, kiyas: _kiyas(dusuk: 190, skor: tam - 1));
        expect(find.text(kusursuzCumleleri[oyun]!), findsNothing);
        expect(find.textContaining("%15'inden iyisin", findRichText: true), findsOneWidget);
      });
    }

    testWidgets('az kişi, süresiz, cansız ve okunamayan kıyasta da görünür; çubuk ve bilgi metni yok', (tester) async {
      for (final kiyas in [
        const GunlukKiyas(diger: 3, yeterli: false, sebep: KiyasSebebi.azKisi, skor: 10),
        const GunlukKiyas(diger: 40, yeterli: false, sebep: KiyasSebebi.suresiz, skor: 10),
        const GunlukKiyas(diger: 40, yeterli: false, sebep: KiyasSebebi.cansiz, skor: 10),
        null,
      ]) {
        await tester.pumpWidget(const SizedBox());
        await kiyasi(tester, oyun: 'top10', skor: 10, kiyas: kiyas);
        expect(find.text(kusursuzCumleleri['top10']!), findsOneWidget, reason: '${kiyas?.sebep}');
        expect(find.textContaining('Kıyas', findRichText: true), findsNothing, reason: '${kiyas?.sebep}');
        expect(find.byType(SkorCubuklari), findsNothing, reason: '${kiyas?.sebep}');
      }
    });

    testWidgets('puansız oyunda kıyas yerine bilgi, çubuk yok', (tester) async {
      await kiyasi(
        tester,
        oyun: 'izgara',
        skor: 4,
        kiyas: const GunlukKiyas(diger: 40, yeterli: false, sebep: KiyasSebebi.suresiz, skor: 4),
      );
      expect(find.text('Kıyas sadece süreli oyunlarda yapılır.', findRichText: true), findsOneWidget);
      expect(find.byType(SkorCubuklari), findsNothing);
    });
  });

  group('Çubuklar', () {
    testWidgets('0dan en yüksek skora her skor bir çubuk; adım 2 ise ara skorlar yok', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: SkorCubuklari(dagilim: {0: 1, 4: 3, 10: 2}, enYuksek: 10, adim: 2, vurgu: 4)),
      ));
      for (final s in [0, 2, 4, 6, 8, 10]) {
        expect(find.text('$s'), findsOneWidget, reason: '$s');
      }
      expect(find.text('3'), findsNothing);
    });
  });

  group('Widget', () {
    Future<SahteOyunDeposu> izgaraBitti(WidgetTester tester, void Function(SahteOyunDeposu) ayarla) async {
      final depo = izgaraDeposu((d) {
        d.kayit = {'skor': 1, 'durum': 'tamamlandi'};
        d.izgaraTahminListesi = const [IzgaraTahmini(sira: 1, oyuncuIsim: 'Arda Güler', hucre: 4)];
        ayarla(d);
      });
      await _ekran(tester, depo, const IzgaraScreen(zorluk: IzgaraZorlugu.orta));
      return depo;
    }

    testWidgets('kıyas ve dağılım görünür, kullanıcının skoru vurgulu', (tester) async {
      final depo = await izgaraBitti(tester, (d) => d.kiyas = _kiyas());

      expect(depo.kiyasIstekleri, ['izgara-1']);
      expect(find.textContaining("%71'inden iyisin", findRichText: true), findsOneWidget);
      final cubuklar = tester.widget<SkorCubuklari>(find.byType(SkorCubuklari));
      expect((cubuklar.enYuksek, cubuklar.adim, cubuklar.vurgu), (9, 1, 7));
      expect(tester.takeException(), isNull);
    });

    testWidgets('yüklenirken hiçbir şey görünmez', (tester) async {
      final bekletici = Completer<void>();
      await izgaraBitti(tester, (d) {
        d.kiyas = _kiyas();
        d.kiyasBekletici = bekletici;
      });

      expect(find.byType(SkorCubuklari), findsNothing);
      expect(find.textContaining('iyisin', findRichText: true), findsNothing);

      bekletici.complete();
      await tester.pumpAndSettle();
      expect(find.byType(SkorCubuklari), findsOneWidget);
    });

    testWidgets('okunamazsa widget görünmez, bitiş ekranı eskisi gibi', (tester) async {
      await izgaraBitti(tester, (d) => d.kiyas = null);

      expect(find.byType(SkorCubuklari), findsNothing);
      expect(find.textContaining('iyisin', findRichText: true), findsNothing);
      expect(find.textContaining('bekleniyor', findRichText: true), findsNothing);
      expect(find.text('1/9'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('yeterli değilse soluk bekleme metni, çubuk yok', (tester) async {
      await izgaraBitti(tester, (d) => d.kiyas = _kiyas(diger: 3));

      expect(find.text('Kıyas için biraz daha oyuncu bekleniyor.', findRichText: true), findsOneWidget);
      expect(find.byType(SkorCubuklari), findsNothing);
    });
  });

  group('Bütün bitiş ekranları', () {
    testWidgets('Kesişim: çubuklar doğru sayısıyla (skor / 2, 0–5), yüzde sunucu skoruyla', (tester) async {
      final depo = SahteOyunDeposu()
        ..kayit = {'skor': 2, 'durum': 'basladi'}
        ..ilerleme = [
          {'dogru': true, 'cevap': 'Arda Güler'},
        ]
        ..oyunSureToplam = 60
        ..oyunSureKalan = 0
        ..kiyas = GunlukKiyas(
          diger: 1239,
          yeterli: true,
          sendenDusuk: 892,
          esit: 120,
          skor: 2,
          dagilim: const {0: 12, 2: 40, 6: 121, 10: 30},
        );
      await _ekran(tester, depo, const GameScreen(oyunTipi: 'kesisim_kolay', sure: 60));

      expect(find.byType(GunlukKiyasi), findsOneWidget);
      expect(find.textContaining("%71'inden iyisin", findRichText: true), findsOneWidget);
      final cubuklar = tester.widget<SkorCubuklari>(find.byType(SkorCubuklari));
      expect((cubuklar.enYuksek, cubuklar.adim, cubuklar.vurgu), (5, 1, 1));
      expect(cubuklar.dagilim, {0: 12, 1: 40, 3: 121, 5: 30});
      for (final s in ['0', '1', '2', '3', '4', '5']) {
        expect(find.descendant(of: find.byType(SkorCubuklari), matching: find.text(s)), findsOneWidget, reason: s);
      }
      expect(find.descendant(of: find.byType(SkorCubuklari), matching: find.text('10')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Bonservis', (tester) async {
      final depo = bonservisDeposu()
        ..kayit = {'skor': 2, 'durum': 'basladi'}
        ..ilerleme = [
          {'dogru': true},
        ]
        ..oyunSureToplam = 60
        ..oyunSureKalan = 0
        ..kiyas = _kiyas(skor: 2);
      await _ekran(tester, depo, const BonservisScreen(oyunTipi: 'bonservis_zor', sure: 60));

      expect(depo.kiyasIstekleri, ['oyun-b']);
      final cubuklar = tester.widget<SkorCubuklari>(find.byType(SkorCubuklari));
      expect((cubuklar.enYuksek, cubuklar.adim, cubuklar.vurgu), (5, 1, 1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Bingo: en yüksek skor kartın kutu sayısı', (tester) async {
      final depo = bingoDeposu()
        ..kayit = {'skor': 1, 'durum': 'tamamlandi'}
        ..bingoHamleListesi = const [BingoHamlesi(sira: 1, hucre: 0, dogru: true)]
        ..kiyas = _kiyas(skor: 1);
      await _ekran(tester, depo, const BingoScreen());

      final cubuklar = tester.widget<SkorCubuklari>(find.byType(SkorCubuklari));
      expect(cubuklar.enYuksek, 12);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Top 10', (tester) async {
      final depo = top10Deposu()
        ..kayit = {'skor': 0, 'durum': 'tamamlandi'}
        ..kiyas = _kiyas(skor: 0);
      await _ekran(tester, depo, const Top10Screen());

      final cubuklar = tester.widget<SkorCubuklari>(find.byType(SkorCubuklari));
      expect((cubuklar.enYuksek, cubuklar.vurgu), (10, 0));
      expect(tester.takeException(), isNull);
    });
  });

  group('"Bugünkü oyununu oynadın" kartı', () {
    SahteOyunDeposu oynanmis(SahteOyunDeposu depo) => depo
      ..kayit = {'skor': 6, 'durum': 'tamamlandi'}
      ..kiyas = GunlukKiyas(
        diger: 40,
        yeterli: true,
        sendenDusuk: 20,
        esit: 5,
        skor: 6,
        dagilim: const {2: 10, 6: 6, 10: 30},
      );

    testWidgets('Kesişim: bugünkü kaydın oyun kimliğiyle kıyas', (tester) async {
      final depo = oynanmis(SahteOyunDeposu());
      await _ekran(tester, depo, const GameScreen(oyunTipi: 'kesisim_kolay'));

      expect(find.text('Bugünkü oyununu oynadın'), findsOneWidget);
      expect(depo.kiyasIstekleri, ['oyun-1']);
      expect(find.textContaining("%50'sinden iyisin", findRichText: true), findsOneWidget);
      final cubuklar = tester.widget<SkorCubuklari>(find.byType(SkorCubuklari));
      expect((cubuklar.enYuksek, cubuklar.vurgu), (5, 3));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Bonservis', (tester) async {
      final depo = oynanmis(bonservisDeposu());
      await _ekran(tester, depo, const BonservisScreen(oyunTipi: 'bonservis_zor'));

      expect(find.text('Bugünkü oyununu oynadın'), findsOneWidget);
      expect(depo.kiyasIstekleri, ['oyun-b']);
      expect(find.byType(SkorCubuklari), findsOneWidget);
    });

    testWidgets('kusursuz oyunda kartta da özel cümle, çubuklar kalır (065)', (tester) async {
      GunlukKiyas tam() => const GunlukKiyas(
            diger: 40,
            yeterli: true,
            sendenDusuk: 6,
            esit: 34,
            skor: 10,
            dagilim: {6: 6, 10: 35},
          );
      await _ekran(
        tester,
        SahteOyunDeposu()
          ..kayit = {'skor': 10, 'durum': 'tamamlandi'}
          ..kiyas = tam(),
        const GameScreen(oyunTipi: 'kesisim_kolay'),
      );
      expect(find.text(kusursuzCumleleri['kesisim']!), findsOneWidget);
      expect(find.byType(SkorCubuklari), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await _ekran(
        tester,
        bonservisDeposu()
          ..kayit = {'skor': 10, 'durum': 'tamamlandi'}
          ..kiyas = tam(),
        const BonservisScreen(oyunTipi: 'bonservis_zor'),
      );
      expect(find.text(kusursuzCumleleri['bonservis']!), findsOneWidget);
      expect(find.textContaining('iyisin', findRichText: true), findsNothing);
    });

    testWidgets('oyun kimliği okunamazsa kart eskisi gibi', (tester) async {
      final depo = oynanmis(SahteOyunDeposu())..bugunkuOyunIdHataVerir = true;
      await _ekran(tester, depo, const GameScreen(oyunTipi: 'kesisim_kolay'));

      expect(find.text('Bugünkü oyununu oynadın'), findsOneWidget);
      expect(depo.kiyasIstekleri, isEmpty);
      expect(find.byType(SkorCubuklari), findsNothing);
      expect(find.textContaining('iyisin', findRichText: true), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('kıyas okunamazsa kart eskisi gibi', (tester) async {
      final depo = oynanmis(bonservisDeposu())..kiyas = null;
      await _ekran(tester, depo, const BonservisScreen(oyunTipi: 'bonservis_zor'));

      expect(find.text('Bugünkü oyununu oynadın'), findsOneWidget);
      expect(find.byType(SkorCubuklari), findsNothing);
      expect(find.textContaining('iyisin', findRichText: true), findsNothing);
    });
  });
}
