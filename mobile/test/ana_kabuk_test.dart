import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
// KIŞ TEMASI: geçici, kış bitince silinecek
import 'package:mobile/kis/kis_temasi.dart';
import 'package:mobile/models/puan.dart';
import 'package:mobile/providers/hub_provider.dart';
import 'package:mobile/screens/ana_kabuk.dart';
import 'package:mobile/services/analitik.dart';
import 'package:mobile/services/oyun_deposu.dart';
import 'package:mobile/theme/renkler.dart';
import 'package:mobile/theme/tema.dart';

// KIŞ TEMASI: geçici, kış bitince "mevsimDisi" adı silinecek
import 'home_screen_test.dart' show ekraniKapat, mevsimDisi;
import 'yardimcilar/sahte_analitik.dart';
import 'yardimcilar/sahte_oyun_deposu.dart';

// Girişten sonraki kök ekranı (alt menülü ana kabuk) açar. Varsayılan saat kış teması dışındadır; kar yağarken
// pumpAndSettle bitmez, kar testleri saati kendisi verir ve zamanı pump ile ilerletir.
Future<void> kabuguAc(
  WidgetTester tester, {
  SahteOyunDeposu? depo,
  Analitik? analitik,
  // KIŞ TEMASI: geçici, kış bitince silinecek
  DateTime? saat,
  bool animasyonsuz = false,
  List<Override> ekOverridelar = const [],
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(ProviderScope(
    overrides: [
      kullaniciProvider.overrideWithValue(const KullaniciBilgisi(ad: 'Celal Test', eposta: 'test@ornek.com')),
      bugunOynananlarProvider.overrideWith((ref) async => const {}),
      bugunkuIzgaraProvider.overrideWith((ref) async => null),
      bugunkuModProvider.overrideWith((ref, oyun) async => null),
      oyunDeposuProvider.overrideWithValue(depo ?? SahteOyunDeposu()),
      analitikProvider.overrideWithValue(analitik ?? SahteAnalitik()),
      // KIŞ TEMASI: geçici, kış bitince silinecek
      kisSaatiProvider.overrideWithValue(saat ?? mevsimDisi),
      ...ekOverridelar,
    ],
    child: MaterialApp(
      theme: uygulamaTemasi(),
      // Telefondaki "Animasyonları kaldır" ayarı
      builder: animasyonsuz
          ? (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: true), child: child!)
          : null,
      home: const AnaKabuk(),
    ),
  ));
  await tester.pump();
}

// Alt menüde seçili düğmenin etiketi tebeşir sarısıdır
bool seciliMi(WidgetTester tester, String etiket) => tester.widget<Text>(find.text(etiket)).style?.color == Renkler.vurgu;

Future<void> dokun(WidgetTester tester, String metin) async {
  await tester.tap(find.text(metin));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('açılışta Ana Sayfa sekmesi seçili, oyun kutucukları görünüyor', (tester) async {
    await kabuguAc(tester);
    await tester.pumpAndSettle();

    expect(find.text('Merhaba, Celal'), findsOneWidget);
    expect(find.text('FL KESİŞİM'), findsOneWidget);
    expect(seciliMi(tester, 'Ana Sayfa'), isTrue);
    expect(seciliMi(tester, 'Sıralama'), isFalse);
    expect(seciliMi(tester, 'Profilim'), isFalse);
    await ekraniKapat(tester);
  });

  testWidgets('alt menüde soldan sağa Ana Sayfa, Sıralama, Profilim', (tester) async {
    await kabuguAc(tester);
    await tester.pumpAndSettle();

    final x = [for (final e in ['Ana Sayfa', 'Sıralama', 'Profilim']) tester.getCenter(find.text(e)).dx];
    expect(x[0] < x[1] && x[1] < x[2], isTrue);
    // Üç düğme ekranın altında
    expect(tester.getCenter(find.text('Sıralama')).dy, greaterThan(tester.getCenter(find.text('FL KESİŞİM')).dy));
    await ekraniKapat(tester);
  });

  testWidgets('Sıralama ve Profilim düğmeleri kendi sayfalarını açar', (tester) async {
    final analitik = SahteAnalitik();
    await kabuguAc(tester, analitik: analitik);
    await tester.pumpAndSettle();

    await dokun(tester, 'Sıralama');
    expect(find.text('SIRALAMA'), findsOneWidget);
    expect(seciliMi(tester, 'Sıralama'), isTrue);
    expect(analitik.son('liderlik_acildi'), {'donem': 'gun'});
    // Sekmede geri oku yok
    expect(find.byType(BackButton), findsNothing);

    await dokun(tester, 'Profilim');
    expect(find.text('PROFİLİM'), findsOneWidget);
    expect(find.text('test@ornek.com'), findsOneWidget);
    expect(find.text('Hesabımı sil'), findsOneWidget);
    expect(seciliMi(tester, 'Profilim'), isTrue);
    expect(find.byType(BackButton), findsNothing);

    await dokun(tester, 'Ana Sayfa');
    expect(find.text('FL KESİŞİM'), findsOneWidget);
    await ekraniKapat(tester);
  });

  testWidgets('parmakla sola kaydırınca bir sonraki sekmeye geçer, menüde seçili düğme değişir', (tester) async {
    await kabuguAc(tester);
    await tester.pumpAndSettle();

    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1500);
    await tester.pumpAndSettle();
    expect(find.text('SIRALAMA'), findsOneWidget);
    expect(seciliMi(tester, 'Sıralama'), isTrue);
    expect(seciliMi(tester, 'Ana Sayfa'), isFalse);

    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1500);
    await tester.pumpAndSettle();
    expect(find.text('PROFİLİM'), findsOneWidget);
    expect(seciliMi(tester, 'Profilim'), isTrue);
    await ekraniKapat(tester);
  });

  testWidgets('Ana Sayfa\'dan Profilim\'e dokununca aradaki Sıralama sekmeyi değiştirmez', (tester) async {
    final analitik = SahteAnalitik();
    await kabuguAc(tester, analitik: analitik);
    await tester.pumpAndSettle();

    await dokun(tester, 'Profilim');
    expect(find.text('PROFİLİM'), findsOneWidget);
    expect(seciliMi(tester, 'Profilim'), isTrue);
    expect(analitik.adlar, isNot(contains('liderlik_acildi')));
    await ekraniKapat(tester);
  });

  testWidgets('Sıralama açıkken geri tuşu Ana Sayfa\'ya döner, uygulama kapanmaz', (tester) async {
    await kabuguAc(tester);
    await tester.pumpAndSettle();
    await dokun(tester, 'Sıralama');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(AnaKabuk), findsOneWidget);
    expect(find.text('FL KESİŞİM'), findsOneWidget);
    expect(seciliMi(tester, 'Ana Sayfa'), isTrue);
    await ekraniKapat(tester);
  });

  testWidgets('⭐ puan rozetine dokununca Sıralama "Bugün" dönemiyle açılır', (tester) async {
    final depo = SahteOyunDeposu();
    final analitik = SahteAnalitik();
    await kabuguAc(tester, depo: depo, analitik: analitik, ekOverridelar: [
      bugunkuPuanProvider.overrideWith((ref) async => 1240),
    ]);
    await tester.pumpAndSettle();

    // Önce başka bir dönem seçilir, sonra Ana Sayfa'ya dönülür
    await dokun(tester, 'Sıralama');
    await dokun(tester, 'BU HAFTA');
    await dokun(tester, 'Ana Sayfa');

    await dokun(tester, '⭐ 1.240');
    expect(find.text('SIRALAMA'), findsOneWidget);
    expect(seciliMi(tester, 'Sıralama'), isTrue);
    expect(tester.widget<Text>(find.text('BUGÜN')).style?.color, Renkler.vurgu);
    expect(depo.liderlikIstekleri.last, (LiderlikDonemi.gun, null));
    expect(analitik.son('liderlik_acildi'), {'donem': 'gun'});
    await ekraniKapat(tester);
  });

  testWidgets('sekmeler arası gidip gelince Sıralama\'da seçilen dönem korunur, liste yenilenir', (tester) async {
    final depo = SahteOyunDeposu();
    final analitik = SahteAnalitik();
    await kabuguAc(tester, depo: depo, analitik: analitik);
    await tester.pumpAndSettle();

    await dokun(tester, 'Sıralama');
    await dokun(tester, 'BU HAFTA');
    await dokun(tester, 'Profilim');
    final istekSayisi = depo.liderlikIstekleri.length;

    await dokun(tester, 'Sıralama');
    expect(tester.widget<Text>(find.text('BU HAFTA')).style?.color, Renkler.vurgu);
    expect(depo.liderlikIstekleri.length, greaterThan(istekSayisi));
    expect(depo.liderlikIstekleri.last, (LiderlikDonemi.hafta, null));
    // Sekmeye her gelişte bir kez
    expect(analitik.adlar.where((a) => a == 'liderlik_acildi').length, 2);
    expect(analitik.son('liderlik_acildi'), {'donem': 'hafta'});
    await ekraniKapat(tester);
  });

  testWidgets('Ana Sayfa açıkken Ana Sayfa\'ya tekrar dokununca liste en üste kayar', (tester) async {
    await kabuguAc(tester);
    await tester.pumpAndSettle();

    await tester.drag(find.text('FL KESİŞİM'), const Offset(0, -300));
    await tester.pumpAndSettle();
    final kaymis = tester.getTopLeft(find.text('Merhaba, Celal')).dy;

    await dokun(tester, 'Ana Sayfa');
    expect(tester.getTopLeft(find.text('Merhaba, Celal')).dy, greaterThan(kaymis));
    expect(seciliMi(tester, 'Ana Sayfa'), isTrue);
    await ekraniKapat(tester);
  });
}
