import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/models/izgara.dart';
import 'package:mobile/models/paylasim_karti.dart';
import 'package:mobile/providers/hub_provider.dart';
import 'package:mobile/screens/izgara_screen.dart';
import 'package:mobile/services/analitik.dart';
import 'package:mobile/services/kart_paylasimi.dart';
import 'package:mobile/services/oyun_deposu.dart';
import 'package:mobile/services/paylasim.dart';
import 'package:mobile/theme/tema.dart';
import 'package:mobile/widgets/paylasim_karti.dart';
import 'package:mobile/widgets/paylasim_sayfasi.dart';

import 'izgara_test.dart' show izgaraDeposu;
import 'yardimcilar/sahte_analitik.dart';
import 'yardimcilar/sahte_kart_paylasici.dart';

class SahtePaylasici implements Paylasici {
  final List<String> paylasilanlar = [];

  @override
  Future<void> paylas(String metin) async => paylasilanlar.add(metin);
}

// Testlerde pubspec'teki yazı tipleri yüklenmez (her harf kare çizilir); taşma kontrolü gerçek yazı tipleriyle yapılsın
Future<void> _yaziTipleriniYukle() async {
  final aileler = <String, Iterable<String>>{
    'BigShoulders': ['Medium', 'Bold', 'ExtraBold', 'Black'].map((k) => 'BigShouldersDisplay-$k.ttf'),
    'Kalam': ['Kalam-Regular.ttf', 'Kalam-Bold.ttf'],
    'InstrumentSans': ['Regular', 'Medium', 'SemiBold', 'Bold'].map((k) => 'InstrumentSans-$k.ttf'),
  };
  for (final MapEntry(key: aile, value: dosyalar) in aileler.entries) {
    final yukleyici = FontLoader(aile);
    for (final dosya in dosyalar) {
      final baytlar = File('assets/fonts/$dosya').readAsBytesSync();
      yukleyici.addFont(Future.value(ByteData.sublistView(baytlar)));
    }
    await yukleyici.load();
  }
}

final _tarih = DateTime(2026, 12, 16);

// Her oyunun en kalabalık kartı: zorluk, süre, büyük puan ve seri dolu
final _kalabaliklar = {
  'kesisim': kesisimKarti(
    sonuclar: [true, false, true, true],
    zorluk: 'zor',
    sure: 60,
    tarih: _tarih,
    seri: 365,
    puan: 9999,
  ),
  'bonservis': bonservisKarti(
    sonuclar: [false, true, true, true, true],
    zorluk: 'kolay',
    sure: 90,
    tarih: _tarih,
    seri: 365,
    puan: 9999,
  ),
  'izgara': izgaraKarti(
    doluHucreler: {0, 1, 3, 4, 5, 7, 8},
    zorluk: 'orta',
    sure: 40,
    tarih: _tarih,
    seri: 365,
    puan: 9999,
  ),
  'bingo': bingoKarti(doluKutular: {0, 1, 2, 3, 5, 6, 8, 9, 11}, sure: 90, tarih: _tarih, seri: 365, puan: 9999),
  'top10': top10Karti(bulunanSiralar: {1, 2, 4, 6, 7, 9, 10}, kalanCan: 1, tarih: _tarih, seri: 365, puan: 9999),
  // Gerçekte olmayan en kötü durum: Top 10'un 10 kutusu ve 3 kalbi + zorluk + süre + cansız hapı aynı anda
  'top10_hepsi': PaylasimKartiVerisi(
    oyun: 'top10',
    zorluk: 'orta',
    sure: 90,
    tarih: DateTime(2026, 11, 28),
    kutular: List.filled(10, KutuDurumu.dolu),
    satir: 2,
    sutun: 5,
    kalanCan: 3,
    toplamCan: 3,
    seri: 1000,
    puan: 99999,
  ),
  'bingo_hepsi': PaylasimKartiVerisi(
    oyun: 'bingo',
    zorluk: 'zor',
    sure: 90,
    cansiz: true,
    tarih: DateTime(2026, 9, 28),
    kutular: List.filled(12, KutuDurumu.yanlis),
    satir: 4,
    sutun: 3,
    seri: 1000,
    puan: 99999,
  ),
};

Future<void> _kartiCiz(WidgetTester tester, PaylasimKartiVerisi veri, KartBicimi bicim, {double yaziOlcegi = 1}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: uygulamaTemasi(),
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(yaziOlcegi)),
          child: Scaffold(
            body: Center(
              child: PaylasimKarti(veri: veri, bicim: bicim),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

Finder _kartta(Finder bulucu) => find.descendant(of: find.byType(PaylasimKarti), matching: bulucu);

void main() {
  setUpAll(_yaziTipleriniYukle);

  group('Kart', () {
    for (final MapEntry(key: ad, value: veri) in _kalabaliklar.entries) {
      for (final bicim in KartBicimi.values) {
        testWidgets('$ad ${bicim.name} kartı taşmadan çizilir', (tester) async {
          await _kartiCiz(tester, veri, bicim);

          expect(tester.takeException(), isNull);
          expect(tester.getSize(find.byType(PaylasimKarti)), bicim.boyut);
        });
      }
    }

    testWidgets('telefonun büyük yazı ayarı kartı taşırmaz', (tester) async {
      for (final bicim in KartBicimi.values) {
        await _kartiCiz(tester, _kalabaliklar['bingo_hepsi']!, bicim, yaziOlcegi: 2);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('hikaye: oyun adı, tarih, haplar, skor, puan, seri ve çağrı cümlesi', (tester) async {
      await _kartiCiz(tester, _kalabaliklar['izgara']!, KartBicimi.hikaye);

      expect(find.text('FL IZGARA'), findsOneWidget);
      expect(find.text('16 Aralık 2026 · Günün tahtası'), findsOneWidget);
      expect(find.text('ORTA'), findsOneWidget);
      expect(find.text('40 SN'), findsOneWidget);
      expect(find.text('7 / 9'), findsOneWidget);
      expect(find.text('9999 puan'), findsOneWidget);
      expect(find.text('365 gün seri'), findsOneWidget);
      expect(find.text('Sen kaç kutu doldurursun?'), findsOneWidget);
      expect(find.text('Google Play · FootyLore'), findsOneWidget);
    });

    testWidgets('kare: tek satırda zorluk ve süre, puan ve seri', (tester) async {
      await _kartiCiz(tester, _kalabaliklar['kesisim']!, KartBicimi.kare);

      expect(find.text('FL KESİŞİM'), findsOneWidget);
      expect(find.text('16 Aralık 2026'), findsOneWidget);
      expect(find.text('ZOR · 60 SN'), findsOneWidget);
      expect(find.text('3 / 5'), findsOneWidget);
      expect(find.text('9999 puan · 365 gün seri'), findsOneWidget);
      expect(find.text('Sen kaç yaparsın?'), findsOneWidget);
    });

    testWidgets('puansız (süresiz) bitişte puan yazmaz; seri yoksa seri de yazmaz', (tester) async {
      final veri = izgaraKarti(doluHucreler: {0, 4}, zorluk: 'kolay', tarih: _tarih, seri: 0);
      for (final bicim in KartBicimi.values) {
        await _kartiCiz(tester, veri, bicim);

        expect(find.textContaining('puan'), findsNothing);
        expect(find.textContaining('seri'), findsNothing);
        expect(find.textContaining('SN'), findsNothing);
        expect(find.byIcon(Icons.star_rounded), findsNothing);
      }
    });

    testWidgets('cansız Top 10: kalp yok, "CANSIZ" hapı var', (tester) async {
      final veri = top10Karti(bulunanSiralar: {1, 5}, kalanCan: 3, cansiz: true, tarih: _tarih);
      await _kartiCiz(tester, veri, KartBicimi.hikaye);

      expect(find.text('CANSIZ'), findsOneWidget);
      expect(find.byIcon(Icons.favorite_rounded), findsNothing);
      expect(find.byIcon(Icons.favorite_border_rounded), findsNothing);
      expect(find.text('FL TOP 10'), findsOneWidget);
      expect(find.text('2 / 10'), findsOneWidget);
    });

    testWidgets('canlı Top 10: kalan can dolu, giden can boş kalp; sıra numaraları 1-10', (tester) async {
      await _kartiCiz(tester, _kalabaliklar['top10']!, KartBicimi.hikaye);

      expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
      expect(find.byIcon(Icons.favorite_border_rounded), findsNWidgets(2));
      for (var s = 1; s <= 10; s++) {
        expect(find.text('$s'), findsOneWidget);
      }
      expect(find.text('16 Aralık 2026 · Günün listesi'), findsOneWidget);
    });

    testWidgets('zorluksuz oyunda (Bingo) zorluk hapı yok', (tester) async {
      await _kartiCiz(tester, _kalabaliklar['bingo']!, KartBicimi.hikaye);

      for (final zorluk in ['KOLAY', 'ORTA', 'ZOR']) {
        expect(find.textContaining(zorluk), findsNothing);
      }
      expect(find.text('FL BİNGO'), findsOneWidget);
      expect(find.text('90 SN'), findsOneWidget);
      expect(find.text('9 / 12'), findsOneWidget);
    });

    test('model: kutular, skor ve payda', () {
      final kesisim = kesisimKarti(sonuclar: [true, false], soruSayisi: 5, tarih: _tarih, sure: 0);
      expect(kesisim.kutular, [KutuDurumu.dolu, KutuDurumu.yanlis, KutuDurumu.bos, KutuDurumu.bos, KutuDurumu.bos]);
      expect((kesisim.skor, kesisim.payda, kesisim.sure), (1, 5, null));

      final top10 = top10Karti(bulunanSiralar: {1, 10}, kalanCan: 2, tarih: _tarih);
      expect(top10.kutular.first, KutuDurumu.dolu);
      expect(top10.kutular.last, KutuDurumu.dolu);
      expect((top10.skor, top10.payda, top10.kalanCan, top10.toplamCan), (2, 10, 2, 3));
      expect(gunAyYil(DateTime(2026, 2, 3)), '3 Şubat 2026');
    });
  });

  group('Alt sayfa', () {
    late SahteKartPaylasici kartPaylasici;
    late SahteInstagramPaylasici instagram;
    late SahtePaylasici paylasici;
    late SahteAnalitik analitik;

    Future<void> sayfayiAc(
      WidgetTester tester, {
      bool cizimHatasi = false,
      bool yuklu = false,
      bool acilir = true,
    }) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      kartPaylasici = SahteKartPaylasici(cizimHatasi: cizimHatasi);
      instagram = SahteInstagramPaylasici(yuklu: yuklu, acilir: acilir);
      paylasici = SahtePaylasici();
      analitik = SahteAnalitik();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            kartPaylasiciProvider.overrideWithValue(kartPaylasici),
            instagramPaylasiciProvider.overrideWithValue(instagram),
            paylasiciProvider.overrideWithValue(paylasici),
            analitikProvider.overrideWithValue(analitik),
          ],
          child: MaterialApp(
            theme: uygulamaTemasi(),
            home: Scaffold(
              body: PaylasimSayfasi(
                oyun: 'izgara',
                oyunTipi: 'izgara_orta',
                veri: _kalabaliklar['izgara']!,
                metin: 'FootyLore · FL Izgara',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> dokun(WidgetTester tester, String metin) async {
      await tester.tap(find.text(metin));
      await tester.pumpAndSettle();
    }

    testWidgets('iki kart da çizili; varsayılan sekme Hikaye, taşma yok', (tester) async {
      await sayfayiAc(tester);

      expect(tester.takeException(), isNull);
      expect(find.text('Sonucunu paylaş'), findsOneWidget);
      expect(find.byType(PaylasimKarti), findsNWidgets(2));
      expect(find.text('16 Aralık 2026 · Günün tahtası'), findsOneWidget); // Sadece hikayede
    });

    testWidgets('Instagram yüklü ve açılıyorsa hikaye kartı Instagram\'a gider', (tester) async {
      await sayfayiAc(tester, yuklu: true);
      await dokun(tester, 'Kare'); // Kare sekmesindeyken de 9:16 kart gider
      await dokun(tester, 'Instagram Hikayesi');

      expect(kartPaylasici.kaydedilenler.single, 'footylore_izgara_orta_2026-12-16_hikaye.png');
      expect(instagram.paylasilanlar.single, endsWith('_hikaye.png'));
      expect(kartPaylasici.paylasilanlar, isEmpty);
      expect(analitik.son('sonuc_paylasildi'), {'oyun_tipi': 'izgara', 'hedef': 'instagram_hikaye'});
    });

    testWidgets('Instagram yoksa hikaye kartı paylaşım penceresinde açılır ve bilgi verilir', (tester) async {
      await sayfayiAc(tester);
      await dokun(tester, 'Instagram Hikayesi');

      expect(kartPaylasici.paylasilanlar.single.yol, endsWith('_hikaye.png'));
      expect(kartPaylasici.paylasilanlar.single.metin, 'FootyLore · FL Izgara');
      expect(find.text('Instagram bulunamadı, paylaşım penceresi açıldı.'), findsOneWidget);
      expect(analitik.son('sonuc_paylasildi'), {'oyun_tipi': 'izgara', 'hedef': 'diger_hikaye'});
    });

    testWidgets('App ID boşken (intent açılmaz) paylaşım penceresi açılır, bilgi yazmaz', (tester) async {
      await sayfayiAc(tester, yuklu: true, acilir: false);
      await dokun(tester, 'Instagram Hikayesi');

      expect(kartPaylasici.paylasilanlar.single.yol, endsWith('_hikaye.png'));
      expect(find.textContaining('Instagram bulunamadı'), findsNothing);
      expect(analitik.son('sonuc_paylasildi'), {'oyun_tipi': 'izgara', 'hedef': 'diger_hikaye'});
    });

    testWidgets('"Diğer uygulamalar" seçili sekmedeki kartı gönderir', (tester) async {
      await sayfayiAc(tester);
      await dokun(tester, 'Kare');
      await dokun(tester, 'Diğer uygulamalar');

      expect(kartPaylasici.paylasilanlar.single.yol, '/gecici/paylasim/footylore_izgara_orta_2026-12-16_kare.png');
      expect(analitik.son('sonuc_paylasildi'), {'oyun_tipi': 'izgara', 'hedef': 'diger_kare'});

      await dokun(tester, 'Hikaye');
      await dokun(tester, 'Diğer uygulamalar');
      expect(kartPaylasici.paylasilanlar.last.yol, endsWith('_hikaye.png'));
      expect(analitik.son('sonuc_paylasildi'), {'oyun_tipi': 'izgara', 'hedef': 'diger_hikaye'});
    });

    testWidgets('kart çizilemezse sadece metin paylaşılır', (tester) async {
      await sayfayiAc(tester, cizimHatasi: true);
      await dokun(tester, 'Diğer uygulamalar');

      expect(paylasici.paylasilanlar.single, 'FootyLore · FL Izgara');
      expect(kartPaylasici.paylasilanlar, isEmpty);
      expect(analitik.son('sonuc_paylasildi'), {'oyun_tipi': 'izgara', 'hedef': 'metin'});
    });

    testWidgets('seçili olmayan kart da gerçek PNG olur: hikaye 1080x1920, kare 1080x1080', (tester) async {
      await sayfayiAc(tester);
      await dokun(tester, 'Kare'); // Hikaye kartı artık arkada

      for (final bicim in KartBicimi.values) {
        final sinir = tester.renderObject<RenderRepaintBoundary>(
          find
              .ancestor(
                of: find.byWidgetPredicate((w) => w is PaylasimKarti && w.bicim == bicim),
                matching: find.byType(RepaintBoundary),
              )
              .first,
        );
        final (genislik, yukseklik, opak) = (await tester.runAsync(() async {
          final png = await const SistemKartPaylasici().ciz(sinir);
          final codec = await ui.instantiateImageCodec(png);
          final resim = (await codec.getNextFrame()).image;
          final piksel = await resim.toByteData(format: ui.ImageByteFormat.rawRgba);
          // Kartın ortasındaki pikselin opaklığı: zemin çizildiyse 255
          final orta = ((resim.height ~/ 2) * resim.width + resim.width ~/ 2) * 4;
          return (resim.width, resim.height, piksel!.getUint8(orta + 3));
        }))!;

        expect((genislik, yukseklik), bicim == KartBicimi.hikaye ? (1080, 1920) : (1080, 1080));
        expect(opak, 255);
      }
    });
  });

  group('Bitiş ekranı', () {
    testWidgets('Izgara kartında oyuncu ve başlık adı geçmez', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      final depo = izgaraDeposu((d) {
        d.kayit = {'skor': 1, 'durum': 'tamamlandi'};
        d.izgaraTahminListesi = const [IzgaraTahmini(sira: 1, oyuncuIsim: 'Arda Güler', hucre: 4)];
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [oyunDeposuProvider.overrideWithValue(depo), seriProvider.overrideWith((ref) async => 2)],
          child: MaterialApp(
            theme: uygulamaTemasi(),
            home: const IzgaraScreen(zorluk: IzgaraZorlugu.orta),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Bitiş ekranında oyuncu adı yazıyor; kartta yazmamalı
      expect(find.text('Arda Güler'), findsWidgets);

      await tester.scrollUntilVisible(find.text('Sonucu paylaş'), 300);
      await tester.tap(find.text('Sonucu paylaş'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(PaylasimKarti), findsNWidgets(2));
      expect(_kartta(find.text('FL IZGARA')), findsNWidgets(2));
      expect(_kartta(find.text('1 / 9')), findsNWidgets(2));
      expect(_kartta(find.text('ORTA')), findsNWidgets(2)); // Hikayede hap, karede etiket
      for (final ad in ['Arda', 'Güler', 'Galatasaray', 'Real Madrid', 'Fenerbahçe', 'Türkiye', 'Fransa', 'Juventus']) {
        expect(_kartta(find.textContaining(ad)), findsNothing, reason: ad);
      }
      // Kartta sadece sabit metinler, sayılar ve tarih var: her yazı tek tek kontrol edilir
      final yazilar = tester
          .widgetList<Text>(_kartta(find.byType(Text)))
          .map((t) => t.data ?? t.textSpan!.toPlainText())
          .toSet();
      expect(
        yazilar.every(
          (y) => RegExp(
            r'^(FL IZGARA|ORTA|\d+ / 9|\d+ gün seri|Sen kaç kutu doldurursun\?|Sen kaç yaparsın\?|'
            r'Google Play · FootyLore|\d+ \S+ \d{4}( · Günün tahtası)?)$',
          ).hasMatch(y),
        ),
        isTrue,
        reason: '$yazilar',
      );
    });
  });
}
