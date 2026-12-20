import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/dil/dil.dart';
import 'package:mobile/models/devam_teklifi.dart';
import 'package:mobile/models/istatistik.dart';
import 'package:mobile/models/oyuncu_oneri.dart';
import 'package:mobile/models/puan.dart';
import 'package:mobile/models/izgara.dart';
import 'package:mobile/models/top10.dart';
import 'package:mobile/providers/bingo_provider.dart';
import 'package:mobile/providers/bonservis_provider.dart';
import 'package:mobile/providers/game_provider.dart';
import 'package:mobile/providers/hub_provider.dart';
import 'package:mobile/providers/izgara_provider.dart';
import 'package:mobile/providers/kariyer_provider.dart';
import 'package:mobile/providers/top10_provider.dart';
import 'package:mobile/screens/bingo_screen.dart';
import 'package:mobile/screens/bonservis_screen.dart';
import 'package:mobile/screens/game_screen.dart';
import 'package:mobile/screens/istatistik_screen.dart';
import 'package:mobile/screens/izgara_screen.dart';
import 'package:mobile/screens/kariyer_screen.dart';
import 'package:mobile/screens/top10_screen.dart';
import 'package:mobile/services/odul_deposu.dart';
import 'package:mobile/providers/reklam_provider.dart';
import 'package:mobile/services/oyun_deposu.dart';
import 'package:mobile/theme/tema.dart';
import 'package:mobile/widgets/puan_karti.dart';

import 'bingo_test.dart' show ornekKart;
import 'bonservis_test.dart' as bonservis show sorular;
import 'izgara_test.dart' show ornekTahta;
import 'kariyer_test.dart' show kariyerSorulari;
import 'top10_test.dart' show ornekSoru;
import 'yardimcilar/sahte_odul.dart';
import 'yardimcilar/sahte_oyun_deposu.dart';

// Ödüllü reklam (070): ek süre, ek can ve seri koruma. Sunucu kuralları supabase/testler/070_odullu_reklam_test.sql'de.

const _yanlis = OyuncuOneri(id: 'o-2', isim: 'Mesut Özil');

final _kart = find.byKey(const ValueKey('devam_teklifi'));
final _izle = find.text('Reklam izle, +15 sn');
final _bitir = find.text('Bitir');

class _Ortam {
  final depo = SahteOyunDeposu();
  final odul = SahteOdulDeposu();
  SahteReklam reklam = SahteReklam();
  late ProviderContainer container;
}

Future<_Ortam> _ac(WidgetTester tester, Widget ekran, [void Function(_Ortam)? ayarla]) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  final o = _Ortam();
  ayarla?.call(o);
  o.container = ProviderContainer(overrides: [
    oyunDeposuProvider.overrideWithValue(o.depo),
    odulDeposuProvider.overrideWithValue(o.odul),
    odulluReklamProvider.overrideWithValue(o.reklam),
    bugunProvider.overrideWithBuild((ref, _) => '2026-12-19'),
  ]);
  addTearDown(o.container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: o.container,
    child: MaterialApp(theme: uygulamaTemasi(), home: ekran),
  ));
  await tester.pumpAndSettle();
  return o;
}

const _kesisim = (oyunTipi: 'kesisim_kolay', sure: 60);

Future<_Ortam> _kesisimAc(WidgetTester tester, [void Function(_Ortam)? ayarla]) =>
    _ac(tester, const GameScreen(oyunTipi: 'kesisim_kolay', sure: 60), ayarla);

GameState _durum(_Ortam o) => o.container.read(gameProvider(_kesisim));

// Ekrandaki sayaç sıfıra indi
Future<void> _sureBitti(WidgetTester tester, _Ortam o) async {
  unawaited(o.container.read(gameProvider(_kesisim).notifier).sureDoldu());
  await tester.pump();
  await tester.pump();
}

void main() {
  group('Teklif çıkmaz, oyun doğrudan biter', () {
    Future<void> dogrudanBiter(WidgetTester tester, _Ortam o) async {
      await _sureBitti(tester, o);
      await tester.pumpAndSettle();
      expect(_kart, findsNothing);
      expect(_durum(o).status, 'completed');
      expect(_durum(o).sureDoldu, isTrue);
      expect(o.depo.oyunuBitirSayisi, 1);
      expect(o.odul.teklifIstekleri, isEmpty);
    }

    testWidgets('anahtar kapalıyken; reklam da yüklenmez', (tester) async {
      final o = await _kesisimAc(tester, (o) => o.odul.acik = false);
      expect(o.reklam.yuklemeSayisi, 0);
      await dogrudanBiter(tester, o);
    });

    testWidgets('ayar okunamazsa', (tester) async {
      final o = await _kesisimAc(tester, (o) => o.odul.ayarHataVerir = true);
      expect(o.reklam.yuklemeSayisi, 0);
      await dogrudanBiter(tester, o);
    });

    testWidgets('reklam yüklenmediyse', (tester) async {
      final o = await _kesisimAc(tester, (o) => o.reklam = SahteReklam(yuklenir: false));
      expect(o.reklam.yuklemeSayisi, 1);
      await dogrudanBiter(tester, o);
    });

    testWidgets('süresiz oyunda reklam yüklenmez', (tester) async {
      final o = await _ac(tester, const GameScreen(oyunTipi: 'kesisim_kolay'));
      expect(o.reklam.yuklemeSayisi, 0);
    });

    testWidgets('sunucu teklif açmazsa', (tester) async {
      final o = await _kesisimAc(tester, (o) => o.odul.teklif = null);
      await _sureBitti(tester, o);
      await tester.pumpAndSettle();
      expect(_kart, findsNothing);
      expect(_durum(o).status, 'completed');
    });
  });

  group('Devam bekliyor', () {
    testWidgets('tahta bulanık, okunamaz ve girdi almaz; geri sayım görünür', (tester) async {
      final o = await _kesisimAc(tester);
      final semantik = tester.ensureSemantics();
      await tester.pump();
      expect(find.semantics.byLabel('Kulüp A0'), findsOne);
      expect(tester.widget<ImageFiltered>(find.byType(ImageFiltered).first).enabled, isFalse);
      await tester.enterText(find.byType(TextField), 'Arda');
      await tester.pump(const Duration(milliseconds: 300));
      expect(FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<TextField>(), isNotNull);

      await _sureBitti(tester, o);
      await tester.pump();

      expect(_kart, findsOneWidget);
      expect(find.text('Süre doldu! Devam etmek ister misin?'), findsOneWidget);
      expect(_izle, findsOneWidget);
      expect(find.text('30 sn içinde kapanır'), findsOneWidget);
      expect(_durum(o).status, 'playing');

      final bulanik = find.ancestor(of: find.text('Kulüp A0'), matching: find.byType(ImageFiltered));
      expect(tester.widget<ImageFiltered>(bulanik.first).enabled, isTrue);
      expect(find.semantics.byLabel('Kulüp A0'), findsNothing); // Ekran okuyucu da okuyamaz
      expect(find.byType(TextField).hitTestable(), findsNothing);
      // Klavye kapanır
      expect(FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<TextField>(), isNull);
      // Oyun mantığı da hamle almaz
      await o.container.read(gameProvider(_kesisim).notifier).makeGuess(o.depo.oneriler.first);
      expect(o.depo.cevapKontrolSayisi, 0);

      await tester.pump(const Duration(seconds: 5));
      expect(find.text('25 sn içinde kapanır'), findsOneWidget);
      await tester.tap(_bitir);
      await tester.pumpAndSettle();
      semantik.dispose();
    });

    testWidgets('"Bitir": oyun ödülsüz biter, reklam gösterilmez', (tester) async {
      final o = await _kesisimAc(tester);
      await _sureBitti(tester, o);
      await tester.tap(_bitir);
      await tester.pumpAndSettle();

      expect(_kart, findsNothing);
      expect(_durum(o).status, 'completed');
      expect(o.depo.oyunuBitirSayisi, 1);
      expect(o.reklam.gosterilenler, isEmpty);
      expect(find.text('Ödül alınamadı.'), findsNothing);
    });

    testWidgets('30 saniye dolunca oyun biter', (tester) async {
      final o = await _kesisimAc(tester);
      await _sureBitti(tester, o);
      await tester.pump(const Duration(seconds: 29));
      expect(_durum(o).status, 'playing');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(_durum(o).status, 'completed');
      expect(_kart, findsNothing);
    });

    testWidgets('ekrandan çıkılınca istemci oyunu bitirmez: süreyi sunucu tutar', (tester) async {
      final o = await _kesisimAc(tester);
      await _sureBitti(tester, o);
      await tester.pumpWidget(UncontrolledProviderScope(container: o.container, child: const SizedBox()));
      await tester.pump(const Duration(minutes: 1));
      expect(o.depo.oyunuBitirSayisi, 0);
    });

    testWidgets('oyuna dönünce süren teklif kalan süresiyle açılır', (tester) async {
      final o = await _kesisimAc(tester, (o) {
        o.depo
          ..kayit = {'skor': 2, 'durum': 'basladi'}
          ..ilerleme = [
            {'dogru': true, 'cevap': 'Arda Güler'},
          ]
          ..oyunSureToplam = 60
          ..oyunSureKalan = 12
          ..acikTeklif = const DevamTeklifi(id: 'teklif-1', ekSaniye: 15, kalan: 12);
      });
      expect(find.text('12 sn içinde kapanır'), findsOneWidget);
      expect(_durum(o).gonderiliyor, isTrue);
      await tester.pump(const Duration(seconds: 12));
      await tester.pumpAndSettle();
      expect(_durum(o).status, 'completed');
    });

    testWidgets('süresi dolmuş teklife dönünce oyun bitmiştir', (tester) async {
      final o = await _kesisimAc(tester, (o) {
        o.depo
          ..kayit = {'skor': 2, 'durum': 'basladi'}
          ..oyunSureToplam = 60
          ..oyunSureKalan = 0; // Sunucu bekleme süresi dolunca kaydı kapatır, teklif göndermez
      });
      expect(_kart, findsNothing);
      expect(_durum(o).status, 'completed');
    });

    testWidgets('reklam sırasında kapanan uygulama açılınca sadece doğrulama beklenir', (tester) async {
      final o = await _kesisimAc(tester, (o) {
        o.depo
          ..kayit = {'skor': 0, 'durum': 'basladi'}
          ..oyunSureToplam = 60
          ..oyunSureKalan = 100
          ..acikTeklif = const DevamTeklifi(id: 'teklif-1', ekSaniye: 15, kalan: 100, izlendi: true);
      });
      expect(o.reklam.gosterilenler, isEmpty);
      expect(_durum(o).status, 'playing');
      expect(_durum(o).gonderiliyor, isFalse);
      expect(_kart, findsNothing);
    });
  });

  group('Reklam', () {
    testWidgets('doğrulanan ödül: oyun kaldığı yerden ek süreyle sürer', (tester) async {
      final o = await _kesisimAc(tester);
      await tester.enterText(find.byType(TextField), 'Arda');
      await tester.pump(const Duration(milliseconds: 300));
      await _sureBitti(tester, o);
      final once = DateTime.now();
      await tester.tap(_izle);
      await tester.pumpAndSettle();

      expect(o.reklam.gosterilenler, [(teklifId: 'teklif-1', kullaniciId: 'kullanici-1')]);
      expect(o.odul.izlenenler, ['teklif-1']);
      expect(_kart, findsNothing);
      final d = _durum(o);
      expect((d.status, d.gonderiliyor, d.currentIndex), ('playing', false, 0));
      expect(d.bitisZamani!.difference(once).inSeconds, inInclusiveRange(14, 16));
      expect(o.depo.oyunuBitirSayisi, 0);
      expect(find.widgetWithText(TextField, 'Arda'), findsOneWidget); // Yazılan yerinde

      // Cevap yine verilebilir
      await o.container.read(gameProvider(_kesisim).notifier).makeGuess(o.depo.oneriler.first);
      await tester.pump();
      expect(_durum(o).score, 2);
    });

    testWidgets('ikinci kez süre bitince teklif çıkmaz', (tester) async {
      final o = await _kesisimAc(tester);
      await _sureBitti(tester, o);
      await tester.tap(_izle);
      await tester.pumpAndSettle();
      o.reklam.hazir.value = true;

      await _sureBitti(tester, o);
      await tester.pumpAndSettle();
      expect(_kart, findsNothing);
      expect(_durum(o).status, 'completed');
      expect(o.odul.teklifIstekleri, hasLength(1));
    });

    testWidgets('ödül daha önce alındıysa dönünce de teklif çıkmaz, reklam yüklenmez', (tester) async {
      final o = await _kesisimAc(tester, (o) => o.depo.odulAlindi = true);
      expect(o.reklam.yuklemeSayisi, 0);
      await _sureBitti(tester, o);
      await tester.pumpAndSettle();
      expect(_durum(o).status, 'completed');
      expect(o.odul.teklifIstekleri, isEmpty);
    });

    testWidgets('yarıda kapatılırsa ödül sorulmaz, oyun biter', (tester) async {
      final o = await _kesisimAc(tester, (o) => o.reklam.sonunaKadarIzlenir = false);
      await _sureBitti(tester, o);
      await tester.tap(_izle);
      await tester.pumpAndSettle();
      expect(o.odul.odulIstekSayisi, 0);
      expect(_durum(o).status, 'completed');
      expect(find.text('Ödül alınamadı.'), findsOneWidget);
    });

    testWidgets('teklif sunucuda kapanmışsa reklam gösterilmez', (tester) async {
      final o = await _kesisimAc(tester, (o) => o.odul.izlemeKabul = false);
      await _sureBitti(tester, o);
      await tester.tap(_izle);
      await tester.pumpAndSettle();
      expect(o.reklam.gosterilenler, isEmpty);
      expect(_durum(o).status, 'completed');
    });

    testWidgets('reklam ekrandayken teklifin geri sayımı durur', (tester) async {
      final bekletici = Completer<void>();
      final o = await _kesisimAc(tester, (o) => o.reklam.bekletici = bekletici);
      await _sureBitti(tester, o);
      await tester.tap(_izle);
      await tester.pump(const Duration(seconds: 45));
      expect(_durum(o).status, 'playing');
      bekletici.complete();
      await tester.pumpAndSettle();
      expect(_durum(o).gonderiliyor, isFalse);
      expect(_durum(o).status, 'playing');
    });

    testWidgets('doğrulama 10 saniyede gelmezse ödül yok, oyun biter', (tester) async {
      final o = await _kesisimAc(tester, (o) => o.odul.dogrulandi = false);
      await _sureBitti(tester, o);
      await tester.tap(_izle);
      await tester.pump();
      await tester.pump();
      expect(find.text('Ödül kontrol ediliyor…'), findsOneWidget);
      await tester.pump(const Duration(seconds: 9));
      expect(_durum(o).status, 'playing');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(_durum(o).status, 'completed');
      expect(find.text('Ödül alınamadı.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('geç gelen doğrulama 10 saniye içindeyse ödül verilir', (tester) async {
      final o = await _kesisimAc(tester, (o) => o.odul.dogrulandi = false);
      await _sureBitti(tester, o);
      await tester.tap(_izle);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      o.odul.dogrulandi = true;
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect((_durum(o).status, _durum(o).gonderiliyor), ('playing', false));
    });
  });

  group('Diğer süreli oyunlar', () {
    Future<void> sureli(
      WidgetTester tester,
      Widget ekran, {
      required Future<void> Function(ProviderContainer) sureDoldu,
      required (bool, DateTime?) Function(ProviderContainer) durum,
      void Function(_Ortam)? ayarla,
    }) async {
      final o = await _ac(tester, ekran, ayarla);
      expect(o.reklam.yuklemeSayisi, 1);
      unawaited(sureDoldu(o.container));
      await tester.pump();
      await tester.pump();
      expect(_izle, findsOneWidget);
      final once = DateTime.now();
      await tester.tap(_izle);
      await tester.pumpAndSettle();
      final (oynaniyor, bitis) = durum(o.container);
      expect(oynaniyor, isTrue);
      expect(bitis!.difference(once).inSeconds, inInclusiveRange(14, 16));

      // İkinci bitişte teklif yok
      o.reklam.hazir.value = true;
      unawaited(sureDoldu(o.container));
      await tester.pumpAndSettle();
      expect(_kart, findsNothing);
      expect(durum(o.container).$1, isFalse);
    }

    testWidgets('Bonservis', (tester) async {
      const secim = (oyunTipi: 'bonservis_kolay', sure: 60);
      await sureli(
        tester,
        const BonservisScreen(oyunTipi: 'bonservis_kolay', sure: 60),
        ayarla: (o) => o.depo.oyun = {'id': 'oyun-1', 'soru_verisi': bonservis.sorular},
        sureDoldu: (c) => c.read(bonservisProvider(secim).notifier).sureDoldu(),
        durum: (c) {
          final d = c.read(bonservisProvider(secim));
          return (d.durum == BonservisDurumu.oynaniyor && !d.gonderiliyor, d.bitisZamani);
        },
      );
    });

    testWidgets('Kariyer', (tester) async {
      const secim = (oyunTipi: 'kariyer_kolay', sure: 60);
      await sureli(
        tester,
        const KariyerScreen(oyunTipi: 'kariyer_kolay', sure: 60),
        ayarla: (o) => o.depo.oyun = {'id': 'oyun-1', 'soru_verisi': kariyerSorulari()},
        sureDoldu: (c) => c.read(kariyerProvider(secim).notifier).sureDoldu(),
        durum: (c) {
          final d = c.read(kariyerProvider(secim));
          return (d.status == 'playing' && !d.gonderiliyor, d.bitisZamani);
        },
      );
    });

    testWidgets('Izgara', (tester) async {
      const IzgaraAcilisi acilis = (zorluk: IzgaraZorlugu.kolay, sure: 60);
      await sureli(
        tester,
        const IzgaraScreen(zorluk: IzgaraZorlugu.kolay, sure: 60),
        ayarla: (o) => o.depo.oyun = {'id': 'oyun-1', 'soru_verisi': ornekTahta},
        sureDoldu: (c) => c.read(izgaraProvider(acilis).notifier).sureDoldu(),
        durum: (c) {
          final d = c.read(izgaraProvider(acilis));
          return (d.durum == IzgaraDurumu.oynaniyor && !d.gonderiliyor, d.bitisZamani);
        },
      );
    });

    testWidgets('Bingo', (tester) async {
      const secim = (oyunTipi: 'bingo', sure: 60);
      await sureli(
        tester,
        const BingoScreen(sure: 60),
        ayarla: (o) => o.depo.oyun = {'id': 'oyun-1', 'soru_verisi': ornekKart},
        sureDoldu: (c) => c.read(bingoProvider(secim).notifier).sureDoldu(),
        durum: (c) {
          final d = c.read(bingoProvider(secim));
          return (d.durum == BingoDurumu.oynaniyor && !d.gonderiliyor, d.bitisZamani);
        },
      );
    });

    testWidgets('Izgara: 2 saniyelik ceza süreyi bitirince de teklif çıkar', (tester) async {
      const IzgaraAcilisi acilis = (zorluk: IzgaraZorlugu.kolay, sure: 60);
      final o = await _ac(tester, const IzgaraScreen(zorluk: IzgaraZorlugu.kolay, sure: 60), (o) {
        o.depo
          ..oyun = {'id': 'oyun-1', 'soru_verisi': ornekTahta}
          ..izgaraCezaVar = true
          ..hamleTeklifi = const DevamTeklifi(id: 'teklif-1', ekSaniye: 15, kalan: 30);
      });
      tester.view.physicalSize = const Size(1400, 2400); // Test yazı tipi geniştir, ceza işareti sığsın
      o.depo.izgaraSureKalan = 2;
      await o.container.read(izgaraProvider(acilis).notifier).tahminEt(_yanlis);
      await tester.pump();
      expect(o.depo.reklamHazirIstekleri, [true]);
      expect(_izle, findsOneWidget);
      // Beklerken pes edilemez
      expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Pes et')).onPressed, isNull);
      await tester.tap(_izle);
      await tester.pumpAndSettle();
      expect(o.container.read(izgaraProvider(acilis)).durum, IzgaraDurumu.oynaniyor);
      expect(o.container.read(izgaraProvider(acilis)).gonderiliyor, isFalse);
      expect(o.depo.izgaraPesSayisi, 0);
    });

    testWidgets('Bingo: 2 saniyelik ceza süreyi bitirince teklif, "Bitir" oyunu süre doldu diye bitirir', (tester) async {
      const secim = (oyunTipi: 'bingo', sure: 60);
      final o = await _ac(tester, const BingoScreen(sure: 60), (o) {
        o.depo
          ..oyun = {'id': 'oyun-1', 'soru_verisi': ornekKart}
          ..hamleTeklifi = const DevamTeklifi(id: 'teklif-1', ekSaniye: 15, kalan: 30);
      });
      o.depo.oyunSureKalan = 2;
      await o.container.read(bingoProvider(secim).notifier).yerlestir(3);
      await tester.pump();
      expect(_izle, findsOneWidget);
      await tester.tap(_bitir);
      await tester.pumpAndSettle();
      final d = o.container.read(bingoProvider(secim));
      expect((d.durum, d.sureDoldu), (BingoDurumu.bitti, true));
      expect(o.depo.bingoPesSayisi, 1);
    });
  });

  group('Top 10: ek can', () {
    const acilis = Top10Acilis();
    const yanlislar = [
      OyuncuOneri(id: 'y-1', isim: 'Yanlış 1'),
      OyuncuOneri(id: 'y-2', isim: 'Yanlış 2'),
      OyuncuOneri(id: 'y-3', isim: 'Yanlış 3'),
      OyuncuOneri(id: 'y-4', isim: 'Yanlış 4'),
    ];
    final canIzle = find.text('Reklam izle, +1 can');

    Future<_Ortam> ac(WidgetTester tester, {bool cansiz = false, void Function(_Ortam)? ayarla}) =>
        _ac(tester, Top10Screen(cansiz: cansiz), (o) {
          o.depo
            ..oyun = {'id': 'oyun-1', 'soru_verisi': ornekSoru}
            ..oneriler = [...o.depo.oneriler, ...yanlislar]
            ..hamleTeklifi = const DevamTeklifi(id: 'teklif-1', kalan: 30);
          o.odul.odulKalan = null;
          ayarla?.call(o);
        });

    Top10State durum(_Ortam o, {bool cansiz = false}) =>
        o.container.read(top10Provider(cansiz ? const Top10Acilis(cansiz: true) : acilis));

    Future<void> yanlisYap(WidgetTester tester, _Ortam o, Iterable<OyuncuOneri> oyuncular) async {
      for (final y in oyuncular) {
        await o.container.read(top10Provider(acilis).notifier).tahminEt(y);
        await tester.pump();
      }
    }

    testWidgets('son can gidince teklif; ödülle bir can gelir, o da gidince oyun biter', (tester) async {
      final o = await ac(tester);
      await yanlisYap(tester, o, yanlislar.take(3));
      expect(find.text('Canların bitti! Bir can daha?'), findsOneWidget);
      expect(durum(o).durum, Top10Durumu.oynaniyor);

      await tester.tap(canIzle);
      o.depo.odulAlindi = true;
      await tester.pumpAndSettle();
      expect((durum(o).ekCan, durum(o).kalanCan, durum(o).gonderiliyor), (true, 1, false));

      await yanlisYap(tester, o, [yanlislar[3]]);
      await tester.pumpAndSettle();
      expect(canIzle, findsNothing);
      expect((durum(o).durum, durum(o).canBitti, durum(o).kalanCan), (Top10Durumu.bitti, true, 0));
    });

    testWidgets('ek candan sonra doğru tahmin canı yanlış saymaz', (tester) async {
      final o = await ac(tester);
      await yanlisYap(tester, o, yanlislar.take(3));
      await tester.tap(canIzle);
      o.depo.odulAlindi = true;
      await tester.pumpAndSettle();
      await o.container.read(top10Provider(acilis).notifier).tahminEt(o.depo.oneriler.first);
      await tester.pump();
      expect((durum(o).skor, durum(o).kalanCan, durum(o).yanlisSayisi), (1, 1, 3));
    });

    testWidgets('"Bitir": canlar bittiği için biter, liste açılır', (tester) async {
      final o = await ac(tester);
      await yanlisYap(tester, o, yanlislar.take(3));
      await tester.tap(_bitir);
      await tester.pumpAndSettle();
      expect((durum(o).durum, durum(o).canBitti), (Top10Durumu.bitti, true));
      expect(durum(o).cevaplar, hasLength(10));
    });

    testWidgets('reklam hazır değilse üçüncü yanlışta biter', (tester) async {
      final o = await ac(tester, ayarla: (o) => o.reklam = SahteReklam(yuklenir: false));
      await yanlisYap(tester, o, yanlislar.take(3));
      await tester.pumpAndSettle();
      expect(o.depo.reklamHazirIstekleri, [false, false, false]);
      expect(_kart, findsNothing);
      expect(durum(o).durum, Top10Durumu.bitti);
    });

    testWidgets('cansız oyunda reklam yüklenmez', (tester) async {
      final o = await ac(tester, cansiz: true);
      expect(durum(o, cansiz: true).cansiz, isTrue);
      expect(o.reklam.yuklemeSayisi, 0);
    });

    testWidgets('oyuna dönünce: süren teklif açılır, alınmış can sayılır', (tester) async {
      void ucYanlis(_Ortam o) => o.depo
        ..kayit = {'skor': 0, 'durum': 'basladi'}
        ..top10TahminListesi = [for (final y in yanlislar.take(3)) Top10Tahmini(oyuncuIsim: y.isim)];
      var o = await ac(tester, ayarla: (o) {
        ucYanlis(o);
        o.depo.acikTeklif = const DevamTeklifi(id: 'teklif-1', kalan: 20);
      });
      expect(canIzle, findsOneWidget);
      expect(find.text('20 sn içinde kapanır'), findsOneWidget);
      await tester.tap(_bitir);
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());

      o = await ac(tester, ayarla: (o) {
        ucYanlis(o);
        o.depo.odulAlindi = true;
      });
      expect((durum(o).durum, durum(o).kalanCan), (Top10Durumu.oynaniyor, 1));
      expect(o.reklam.yuklemeSayisi, 0);
    });
  });

  group('Puan kartı', () {
    testWidgets('ek süre ve ek can notu, sunucunun puan ayrıntısından', (tester) async {
      for (final (json, not) in [
        ({'puan': 90, 'ek_saniye': 15}, 'Ek süreyle oynadın, puanın toplam süreye göre hesaplandı. Hız bonusu yok.'),
        ({'puan': 90, 'ek_can': true}, 'Reklamla gelen can, kalan can bonusuna girmez.'),
        ({'puan': 90}, null),
      ]) {
        await tester.pumpWidget(const SizedBox());
        await _ac(tester, const GameScreen(oyunTipi: 'kesisim_kolay'), (o) {
          o.depo
            ..kayit = {'skor': 10, 'durum': 'tamamlandi'}
            ..puan = PuanDetayi.fromJson(json);
        });
        expect(find.byType(PuanKarti), findsOneWidget);
        expect(find.text('+90'), findsOneWidget);
        expect(find.textContaining('Hız bonusu yok'), not?.contains('Hız') == true ? findsOneWidget : findsNothing);
        expect(find.textContaining('Reklamla gelen'), not?.contains('Reklamla') == true ? findsOneWidget : findsNothing);
        if (not != null) expect(find.text(not), findsOneWidget);
      }
    });
  });

  group('Seri koruma', () {
    final dugme = find.text('Reklam izle, seri korumayı hemen doldur');

    Map<String, dynamic> oyun({required bool hazir}) => {
          'gun': 5, 'ortalama': 6, 'en_iyi': 10, 'puan': 100, 'seri': 3, 'en_uzun': 11, //
          'koruma_hazir': hazir, 'son_koruma': hazir ? null : '2026-12-16', 'dagilim': <dynamic>[],
        };
    Istatistikler istatistik({bool kesisimHazir = false}) => Istatistikler.fromJson({
          'genel': {'oyun': 10, 'puan': 200, 'ilk_gun': '2026-11-20'},
          'oyunlar': {'kesisim': oyun(hazir: kesisimHazir), 'bingo': oyun(hazir: true)},
        });

    Future<_Ortam> ac(WidgetTester tester, [void Function(_Ortam)? ayarla]) =>
        _ac(tester, const IstatistikScreen(), (o) {
          o.depo.istatistikler = istatistik();
          ayarla?.call(o);
        });

    testWidgets('düğme sadece bekleyen korumanın altında; doğrulanınca koruma dolar', (tester) async {
      final o = await ac(tester);
      expect(dugme, findsOneWidget); // Kesişim bekliyor, Bingo hazır
      o.depo.istatistikler = istatistik(kesisimHazir: true);
      await tester.tap(dugme);
      await tester.pumpAndSettle();
      expect(o.reklam.gosterilenler, [(teklifId: 'seri-teklif', kullaniciId: 'kullanici-1')]);
      expect(find.text('Seri koruma hazır 🛡️'), findsOneWidget);
      expect(find.text('🛡️ Seri koruma hazır'), findsNWidgets(2));
      expect(dugme, findsNothing);
    });

    testWidgets('koruma hazırsa, anahtar kapalıysa ya da reklam yoksa düğme yok', (tester) async {
      for (final ayarla in <void Function(_Ortam)>[
        (o) => o.depo.istatistikler = istatistik(kesisimHazir: true),
        (o) => o.odul.acik = false,
        (o) => o.reklam = SahteReklam(yuklenir: false),
      ]) {
        await tester.pumpWidget(const SizedBox());
        await ac(tester, ayarla);
        expect(dugme, findsNothing);
        expect(find.textContaining('Bu hafta reklamla'), findsNothing);
      }
    });

    testWidgets('haftalık hak kullanıldıysa düğme yerine sonraki tarih', (tester) async {
      await ac(tester, (o) => o.odul.seriOdulu = (kullanilabilir: false, sonraki: DateTime(2026, 12, 25)));
      expect(dugme, findsNothing);
      expect(find.text('Bu hafta reklamla doldurdun. Sonraki hak 25 Aralık 2026.'), findsOneWidget);
    });

    testWidgets('doğrulama gelmezse ya da reklam yarıda kalırsa dolmaz', (tester) async {
      final o = await ac(tester, (o) => o.odul.dogrulandi = false);
      await tester.tap(dugme);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(find.text('Ödül alınamadı.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));

      await tester.pumpWidget(const SizedBox());
      final yarida = await ac(tester, (o) => o.reklam.sonunaKadarIzlenir = false);
      await tester.tap(dugme);
      await tester.pumpAndSettle();
      expect(yarida.odul.odulIstekSayisi, 0);
      expect(o.odul.odulIstekSayisi, greaterThan(1));
    });
  });

  testWidgets('İngilizce teklif', (tester) async {
    seciliDil = 'en';
    addTearDown(() => seciliDil = 'tr');
    final o = await _kesisimAc(tester);
    await _sureBitti(tester, o);
    expect(find.text("Time's up! Want to keep going?"), findsOneWidget);
    expect(find.text('Watch an ad, +15s'), findsOneWidget);
    expect(find.text('Closes in 30s'), findsOneWidget);
    await tester.tap(find.text('End game'));
    await tester.pumpAndSettle();
    expect(_durum(o).status, 'completed');
  });

  test('sunucu teklifinin biçimi', () {
    expect(DevamTeklifi.oku(null), isNull);
    final sure = DevamTeklifi.oku({'id': 't', 'tur': 'ek_sure', 'durum': 'acik', 'ek_saniye': 10, 'kalan': 30})!;
    expect((sure.ekSaniye, sure.kalan, sure.izlendi, sure.ekCan), (10, 30, false, false));
    final can = DevamTeklifi.oku({'id': 't', 'tur': 'ek_can', 'durum': 'izleniyor', 'ek_saniye': null, 'kalan': 9})!;
    expect((can.izlendi, can.ekCan), (true, true));
  });
}
