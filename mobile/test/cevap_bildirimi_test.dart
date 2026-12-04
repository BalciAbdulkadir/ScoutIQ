import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/models/izgara.dart';
import 'package:mobile/models/oyuncu_oneri.dart';
import 'package:mobile/screens/bingo_screen.dart';
import 'package:mobile/screens/izgara_screen.dart';
import 'package:mobile/screens/top10_screen.dart';
import 'package:mobile/services/oyun_deposu.dart';
import 'package:mobile/widgets/cevap_bildirimi.dart';

import 'yardimcilar/sahte_oyun_deposu.dart';

// Eksik oyuncu / hatalı liste bildirimi (056_cevap_bildirimleri.sql): Izgara, Bingo ve Top 10'un bitiş ekranındaki
// düğme ve alttan açılan sayfa.

Map<String, dynamic> kulup(String isim) => {'tip': 'kulup', 'id': 'k-$isim', 'tm_id': '1', 'isim': isim, 'logo': null};

// Satırlar: Galatasaray, Real Madrid, Fenerbahçe; sütunlar: Türkiye, Fransa, Juventus
final izgaraTahtasi = {
  'satirlar': [kulup('Galatasaray'), kulup('Real Madrid'), kulup('Fenerbahçe')],
  'sutunlar': [
    {'tip': 'milli', 'tm_id': '3381', 'isim': 'Türkiye', 'logo': null},
    {'tip': 'milli', 'tm_id': '3377', 'isim': 'Fransa', 'logo': null},
    kulup('Juventus'),
  ],
};

final bingoKarti = {
  'hucreler': [
    for (var i = 0; i < 4; i++) {'tip': 'kulup', 'anahtar': 'k$i', 'isim': 'Kulüp $i', 'id': 'kulup-$i', 'logo': null},
    for (var i = 0; i < 3; i++) {'tip': 'milli', 'anahtar': 'm$i', 'isim': 'Ülke $i'},
    for (var i = 0; i < 2; i++) {'tip': 'lig', 'anahtar': 'l$i', 'isim': 'Lig $i'},
    for (var i = 0; i < 3; i++) {'tip': 'basari', 'anahtar': 'b$i', 'isim': 'Kupa $i'},
  ],
  'oyuncular': [
    for (var i = 1; i <= 16; i++) {'id': 'o-$i', 'isim': 'Oyuncu $i', 'foto': null},
  ],
};

Map<String, dynamic> top10Sorusu({String cevapTipi = 'oyuncu'}) => {
      'sablon': 'T1',
      'baslik': "Galatasaray'ın en pahalı 10 transferi",
      'cevap_tipi': cevapTipi,
      'satirlar': [
        for (var i = 1; i <= 10; i++) {'sira': i, 'ulke': 'Spain', 'bayrak': null},
      ],
    };

const icardi = OyuncuOneri(id: 'o-icardi', isim: 'Mauro Icardi');

Future<SahteOyunDeposu> ekraniAc(WidgetTester tester, Widget ekran, Map<String, dynamic> oyun,
    [void Function(SahteOyunDeposu)? ayarla]) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);

  final depo = SahteOyunDeposu()
    ..oyun = oyun
    ..kayit = {'skor': 0, 'durum': 'tamamlandi'}
    ..oneriler = const [icardi, OyuncuOneri(id: 'o-2', isim: 'Mesut Özil')];
  ayarla?.call(depo);
  await tester.pumpWidget(ProviderScope(
    overrides: [oyunDeposuProvider.overrideWithValue(depo)],
    child: MaterialApp(home: ekran),
  ));
  await tester.pumpAndSettle();
  return depo;
}

Future<void> dugmeyeDokun(WidgetTester tester, String metin) async {
  final dugme = find.text(metin);
  await tester.scrollUntilVisible(dugme, 300, scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(dugme);
  await tester.pumpAndSettle();
  await tester.tap(dugme);
  await tester.pumpAndSettle();
}

Finder get gonder => find.widgetWithText(FilledButton, 'GÖNDER');

bool gonderAcik(WidgetTester tester) => tester.widget<FilledButton>(gonder).onPressed != null;

Future<void> oyuncuAraVeSec(WidgetTester tester, String metin, String isim) async {
  await tester.enterText(find.byKey(const ValueKey('bildirim_arama')), metin);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pumpAndSettle();
  await tester.tap(find.text(isim).last);
  await tester.pumpAndSettle();
}

Future<void> gonderveBekle(WidgetTester tester) async {
  await tester.ensureVisible(gonder);
  await tester.tap(gonder);
  await tester.pumpAndSettle();
}

void main() {
  group('Izgara', () {
    Widget izgara() => const IzgaraScreen(zorluk: IzgaraZorlugu.kolay);
    final oyun = {'id': 'izgara-1', 'soru_verisi': izgaraTahtasi};

    testWidgets('açık oyunda bildirim düğmesi yoktur', (tester) async {
      await ekraniAc(tester, izgara(), oyun, (d) => d.kayit = null);

      expect(find.text('Eksik oyuncu mu var? Bildir'), findsNothing);
    });

    testWidgets('hücre ve aramadan oyuncu seçilir, gönderilince teşekkür edilir ve düğme "Bildirildi" olur', (tester) async {
      final depo = await ekraniAc(tester, izgara(), oyun);

      await dugmeyeDokun(tester, 'Eksik oyuncu mu var? Bildir');
      expect(find.text('EKSİK OYUNCU BİLDİR'), findsOneWidget);
      // Kutular satır × sütun başlıklarıyla
      expect(find.text('Real Madrid × Fransa'), findsOneWidget);
      expect(gonderAcik(tester), isFalse);

      await tester.tap(find.text('Real Madrid × Fransa'));
      await tester.pumpAndSettle();
      expect(gonderAcik(tester), isFalse, reason: 'oyuncu seçilmeden gönderilemez');

      await oyuncuAraVeSec(tester, 'icar', 'Mauro Icardi');
      expect(depo.arananlar, contains('icar'));
      expect(gonderAcik(tester), isTrue);

      await tester.enterText(find.widgetWithText(TextField, 'ör. 2019\'da kiralık oynadı'), '  Kiralık oynadı  ');
      await gonderveBekle(tester);

      expect(depo.cevapBildirimleri, hasLength(1));
      final b = depo.cevapBildirimleri.single;
      expect(b.oyunId, 'izgara-1');
      expect(b.yer, 4); // 1. satır, 1. sütun
      expect(b.oyuncuId, 'o-icardi');
      expect(b.serbestMetin, isNull);
      expect(b.not, 'Kiralık oynadı');

      expect(find.text('EKSİK OYUNCU BİLDİR'), findsNothing);
      expect(find.text('Teşekkürler, inceleyeceğiz.'), findsOneWidget);
      expect(find.text('Bildirildi'), findsOneWidget);
      expect(find.text('Eksik oyuncu mu var? Bildir'), findsNothing);
    });

    testWidgets('listede olmayan oyuncu ismiyle yazılır', (tester) async {
      final depo = await ekraniAc(tester, izgara(), oyun);

      await dugmeyeDokun(tester, 'Eksik oyuncu mu var? Bildir');
      await tester.tap(find.text('Galatasaray × Türkiye'));
      await tester.enterText(find.byKey(const ValueKey('bildirim_arama')), 'Hakan Ün');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Listede yok, ismini yaz'));
      await tester.pumpAndSettle();

      // Aramada yazılan isim alana taşınır
      expect(find.widgetWithText(TextField, 'Hakan Ün'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('bildirim_isim')), 'Hakan Ünsal');
      await tester.pump();
      await gonderveBekle(tester);

      final b = depo.cevapBildirimleri.single;
      expect(b.yer, 0);
      expect(b.oyuncuId, isNull);
      expect(b.serbestMetin, 'Hakan Ünsal');
      expect(b.not, isNull);
    });

    testWidgets('sunucu reddederse mesaj sayfada gösterilir, sayfa açık kalır', (tester) async {
      final depo = await ekraniAc(tester, izgara(), oyun,
          (d) => d.cevapBildirimReddi = cevapBildirimHataMesaji('bildirim_siniri'));

      await dugmeyeDokun(tester, 'Eksik oyuncu mu var? Bildir');
      await tester.tap(find.text('Fenerbahçe × Juventus'));
      await oyuncuAraVeSec(tester, 'icar', 'Mauro Icardi');
      await gonderveBekle(tester);

      expect(find.text('Bugün en fazla 10 bildirim yapabilirsin. Yarın tekrar dene.'), findsOneWidget);
      expect(find.text('EKSİK OYUNCU BİLDİR'), findsOneWidget);
      expect(depo.cevapBildirimleri, isEmpty);
    });

    testWidgets('sayfa kapatılırsa bildirim gönderilmez, düğme kalır', (tester) async {
      final depo = await ekraniAc(tester, izgara(), oyun);

      await dugmeyeDokun(tester, 'Eksik oyuncu mu var? Bildir');
      await tester.tapAt(const Offset(20, 20)); // sayfanın dışı
      await tester.pumpAndSettle();

      expect(depo.cevapBildirimleri, isEmpty);
      expect(find.text('Eksik oyuncu mu var? Bildir'), findsOneWidget);
    });
  });

  group('Bingo', () {
    testWidgets('kutu kartın kategorisiyle seçilir', (tester) async {
      final depo = await ekraniAc(tester, const BingoScreen(), {'id': 'bingo-1', 'soru_verisi': bingoKarti});

      await dugmeyeDokun(tester, 'Eksik oyuncu mu var? Bildir');
      expect(find.text('Kupa 2'), findsWidgets);
      await tester.tap(find.descendant(of: find.byType(CevapBildirimSayfasi), matching: find.text('Kupa 2')));
      await tester.pumpAndSettle();
      await oyuncuAraVeSec(tester, 'icar', 'Mauro Icardi');
      await gonderveBekle(tester);

      final b = depo.cevapBildirimleri.single;
      expect(b.oyunId, 'bingo-1');
      expect(b.yer, 11);
      expect(b.oyuncuId, 'o-icardi');
    });
  });

  group('Top 10', () {
    testWidgets('kutu seçilmez, bütün liste için bildirilir', (tester) async {
      final depo = await ekraniAc(tester, const Top10Screen(), {'id': 'top10-1', 'soru_verisi': top10Sorusu()});

      await dugmeyeDokun(tester, 'Bu listede hata mı var? Bildir');
      expect(find.text('LİSTEDE HATA BİLDİR'), findsOneWidget);
      expect(find.text('1. KUTUYU SEÇ'), findsNothing);
      expect(find.text('1. OYUNCUYU SEÇ'), findsOneWidget);

      await oyuncuAraVeSec(tester, 'icar', 'Mauro Icardi');
      await gonderveBekle(tester);

      final b = depo.cevapBildirimleri.single;
      expect(b.oyunId, 'top10-1');
      expect(b.yer, isNull);
      expect(b.oyuncuId, 'o-icardi');
      expect(find.text('Bildirildi'), findsOneWidget);
    });

    testWidgets('teknik direktör listesinde oyuncu aranmaz, isim yazılır', (tester) async {
      final depo = await ekraniAc(
          tester, const Top10Screen(), {'id': 'top10-1', 'soru_verisi': top10Sorusu(cevapTipi: 'teknik_direktor')});

      await dugmeyeDokun(tester, 'Bu listede hata mı var? Bildir');
      expect(find.byKey(const ValueKey('bildirim_arama')), findsNothing);
      expect(find.text('Listede yok, ismini yaz'), findsNothing);
      expect(find.text('1. İSMİNİ YAZ'), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('bildirim_isim')), 'Jorge Jesus');
      await tester.pump();
      await gonderveBekle(tester);

      final b = depo.cevapBildirimleri.single;
      expect(b.oyuncuId, isNull);
      expect(b.serbestMetin, 'Jorge Jesus');
      expect(depo.arananlar, isEmpty);
    });
  });

  test('sunucunun ipuçları kullanıcı mesajına çevrilir', () {
    expect(cevapBildirimHataMesaji('bildirim_oyun_bitmedi'), 'Bildirim sadece bitmiş oyunda yapılabilir.');
    expect(cevapBildirimHataMesaji('bildirim_uzun'), 'Yazdığın metin çok uzun.');
    expect(cevapBildirimHataMesaji(null), 'Gönderilemedi. Bağlantını kontrol et.');
  });
}
