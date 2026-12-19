import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/models/kariyer.dart';
import 'package:mobile/models/paylasim_karti.dart';
import 'package:mobile/providers/kariyer_provider.dart';
import 'package:mobile/screens/kariyer_screen.dart';
import 'package:mobile/services/oyun_deposu.dart';
import 'package:mobile/services/paylasim.dart';
import 'package:mobile/theme/renkler.dart';
import 'package:mobile/widgets/kariyer_yolu.dart';

import 'yardimcilar/sahte_oyun_deposu.dart';

const aramaBeklemesi = Duration(milliseconds: 300);

Map<String, dynamic> durak(String isim, int? bas, int? son, {bool kiralik = false}) =>
    {'kulup_id': null, 'kulup_tm_id': 1, 'isim': isim, 'logo_url': null, 'baslangic': bas, 'bitis': son, 'kiralik': kiralik};

// Soru i: üç duraklı bir yol, ikinci durak kiralık, son durak süren
List<Map<String, dynamic>> kariyerSorulari() => [
      for (var i = 0; i < 5; i++)
        {
          'duraklar': [
            durak('Kulüp A$i', 2010, 2014),
            durak('Kulüp K$i', 2014, 2015, kiralik: true),
            durak('Kulüp C$i', 2023, null),
          ],
        },
    ];

Future<SahteOyunDeposu> ekraniAc(WidgetTester tester, {void Function(SahteOyunDeposu)? ayarla, int? sure = 60}) async {
  final depo = SahteOyunDeposu()..oyun = {'id': 'oyun-k', 'soru_verisi': kariyerSorulari()};
  ayarla?.call(depo);
  await tester.pumpWidget(ProviderScope(
    overrides: [oyunDeposuProvider.overrideWithValue(depo)],
    child: MaterialApp(home: KariyerScreen(oyunTipi: 'kariyer_orta', sure: sure)),
  ));
  await tester.pumpAndSettle();
  return depo;
}

final gonderButonu = find.widgetWithText(FilledButton, 'GÖNDER');

// Oyuncuyu arayıp seçer, gönderir ve sonucun 1,5 sn gösterilmesini bekler
Future<void> cevapla(WidgetTester tester, String isim) async {
  await tester.enterText(find.byType(TextField), isim.substring(0, 2));
  await tester.pump(aramaBeklemesi);
  await tester.pump();
  await tester.tap(find.text(isim));
  await tester.pump();
  await tester.tap(gonderButonu);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> sonrakiSoru(WidgetTester tester) async {
  await tester.pump(KariyerNotifier.geriBildirimSuresi);
  await tester.pumpAndSettle();
}

Color ilerlemeRengi(WidgetTester tester, int i) =>
    (tester.widget<AnimatedContainer>(find.byKey(ValueKey('ilerleme_$i'))).decoration! as BoxDecoration).color!;

void main() {
  testWidgets('yol eskiden yeniye çizilir: kiralık rozeti ve süren durakta "2023 –"', (tester) async {
    await ekraniAc(tester);

    expect(find.text('FL KARİYER'), findsOneWidget);
    expect(find.text('Soru 1/5'), findsOneWidget);
    expect(find.text('ORTA'), findsOneWidget);
    expect(find.text('Kulüp A0'), findsOneWidget);
    expect(find.text('2010–2014'), findsOneWidget);
    expect(find.text('2023 –'), findsOneWidget);
    // Sadece kiralık durakta rozet var
    expect(find.byKey(const ValueKey('kiralik_rozeti')), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const ValueKey('durak_1')), matching: find.byKey(const ValueKey('kiralik_rozeti'))),
      findsOneWidget,
    );
    // Logosu olmayan kulüpte adın ilk iki harfi
    expect(find.text('KU'), findsNWidgets(3));
  });

  testWidgets('12 duraklı yol küçük ekranda taşmadan çizilir', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await ekraniAc(tester, ayarla: (d) {
      final sorular = kariyerSorulari();
      sorular[0] = {
        'duraklar': [
          for (var i = 0; i < 12; i++)
            durak('Çok Uzun Adlı Futbol Kulübü Spor Derneği $i', 2000 + i, i == 11 ? null : 2001 + i, kiralik: i.isOdd),
        ],
      };
      d.oyun = {'id': 'oyun-k', 'soru_verisi': sorular};
    });

    expect(tester.takeException(), isNull);
    expect(find.byType(KariyerYolu), findsOneWidget);
    expect(find.byKey(const ValueKey('durak_11')), findsOneWidget);
    expect(find.byKey(const ValueKey('kiralik_rozeti')), findsNWidgets(6));
  });

  test('satır yüksekliği yola sığar, en küçük satırın altına inmez', () {
    expect(kariyerSatirYuksekligi(yukseklik: 480, durakSayisi: 12), 40);
    expect(kariyerSatirYuksekligi(yukseklik: 200, durakSayisi: 12), kariyerEnKucukSatir);
    expect(kariyerSatirYuksekligi(yukseklik: 900, durakSayisi: 3), kariyerEnBuyukSatir);
  });

  test('durak yılları', () {
    expect(const KariyerDuragi(isim: 'a', baslangic: 2010, bitis: 2014).yillar, '2010–2014');
    expect(const KariyerDuragi(isim: 'a', baslangic: 2014, bitis: 2014).yillar, '2014');
    expect(const KariyerDuragi(isim: 'a', baslangic: 2023).yillar, '2023 –');
  });

  testWidgets('süreli oyunda ipucu düğmesinin altında puan etkisi yazar, ipucu açılınca bayrak ve yıl görünür',
      (tester) async {
    final depo = await ekraniAc(tester);

    expect(find.text('İpucu aç'), findsOneWidget);
    expect(find.text('Doğru cevap 20 → 14 puan'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('ipucu_ac')));
    await tester.pumpAndSettle();

    expect(depo.kariyerIpucuIstekleri, [0]);
    expect(find.text('İpucu 1:  '), findsOneWidget);
    expect(find.text('  ·  1987'), findsOneWidget);
    // Ülke adı yazmaz, sadece bayrak
    expect(find.textContaining('Arjantin'), findsNothing);
    expect(find.text('14 → 8'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('ipucu_ac')));
    await tester.pumpAndSettle();

    expect(find.text('L. M.'), findsOneWidget);
    // İki ipucu açılınca düğme kaybolur
    expect(find.byKey(const ValueKey('ipucu_ac')), findsNothing);
  });

  testWidgets('süresiz oyunda ipucu puan yazısı görünmez', (tester) async {
    await ekraniAc(tester, sure: null);

    expect(find.text('İpucu aç'), findsOneWidget);
    expect(find.textContaining('puan'), findsNothing);
    expect(find.textContaining('→'), findsNothing);
  });

  testWidgets('açılmış ipuçları oyundan çıkıp dönünce oyun_ac dönüşünden geri gelir', (tester) async {
    await ekraniAc(tester, ayarla: (d) {
      d.kayit = {'skor': 0, 'durum': 'basladi'};
      d.oyunSureToplam = 60;
      d.oyunSureKalan = 40;
      d.kariyerIpucuSeviyeleri = {0: 2};
    });

    expect(find.text('  ·  1987'), findsOneWidget);
    expect(find.text('L. M.'), findsOneWidget);
    expect(find.byKey(const ValueKey('ipucu_ac')), findsNothing);
  });

  testWidgets('Bilmiyorum onay ister; onaylanınca yanlış sayılır, doğru futbolcu gösterilir, sıradaki soru gelir',
      (tester) async {
    final depo = await ekraniAc(tester);

    await tester.tap(find.byKey(const ValueKey('bilmiyorum')));
    await tester.pumpAndSettle();
    expect(find.text('Bu soruyu boş geç?'), findsOneWidget);

    await tester.tap(find.text('Vazgeç'));
    await tester.pumpAndSettle();
    expect(depo.kariyerCevapIstekleri, isEmpty);

    await tester.tap(find.byKey(const ValueKey('bilmiyorum')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Boş geç'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(depo.kariyerCevapIstekleri, [null]);
    expect(find.text('Boş geçildi'), findsOneWidget);
    expect(find.text('Doğru Oyuncu 0'), findsOneWidget);
    expect(find.text('Soru 1/5'), findsOneWidget);

    await sonrakiSoru(tester);

    expect(find.text('Soru 2/5'), findsOneWidget);
    expect(find.text('Kulüp A1'), findsOneWidget);
    expect(ilerlemeRengi(tester, 0), Renkler.hata);
  });

  testWidgets('ilerleme: ipucusuz doğru yeşil, ipuçlu doğru sarı, yanlış kırmızı', (tester) async {
    await ekraniAc(tester);

    await cevapla(tester, 'Arda Güler');
    expect(find.text('Doğru'), findsOneWidget);
    await sonrakiSoru(tester);

    await tester.tap(find.byKey(const ValueKey('ipucu_ac')));
    await tester.pumpAndSettle();
    await cevapla(tester, 'Arda Güler');
    await sonrakiSoru(tester);

    await cevapla(tester, 'Mesut Özil');
    expect(find.text('Yanlış'), findsOneWidget);
    expect(find.text('Doğru Oyuncu 2'), findsOneWidget);
    await sonrakiSoru(tester);

    expect(ilerlemeRengi(tester, 0), Renkler.basari);
    expect(ilerlemeRengi(tester, 1), Renkler.vurgu);
    expect(ilerlemeRengi(tester, 2), Renkler.hata);
    expect(find.text('Soru 4/5'), findsOneWidget);
    expect(find.text('2 doğru'), findsOneWidget);
  });

  testWidgets('beş soru bitince özet: doğru futbolcu, cevap ve "Aynı yol"', (tester) async {
    final depo = await ekraniAc(tester, ayarla: (d) {
      final sorular = kariyerSorulari();
      sorular[0] = {
        ...sorular[0],
        'cevap': {'isim': 'Asıl Futbolcu', 'foto_url': null, 'ayni_yol': ['İkiz Futbolcu']},
      };
      d.oyun = {'id': 'oyun-k', 'soru_verisi': sorular};
    });

    for (var i = 0; i < 5; i++) {
      await cevapla(tester, 'Arda Güler');
      await sonrakiSoru(tester);
    }

    expect(depo.kayit!['durum'], 'tamamlandi');
    expect(find.text('5/5'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Aynı yol: İkiz Futbolcu'), 200);
    expect(find.text('1. Asıl Futbolcu'), findsOneWidget);
    expect(find.text('Aynı yol: İkiz Futbolcu'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Hatalı yol bildir'), 200);
    expect(find.text('Hatalı yol bildir'), findsOneWidget);
  });

  testWidgets('süre dolunca oyun o anki skorla biter ve kayıt kapatılır', (tester) async {
    final depo = await ekraniAc(tester, ayarla: (d) {
      d.kayit = {'skor': 0, 'durum': 'basladi'};
      d.oyunSureToplam = 60;
      d.oyunSureKalan = 0;
    });

    expect(depo.oyunuBitirSayisi, 1);
    expect(find.text('SÜRE DOLDU'), findsOneWidget);
    expect(find.text('0/5'), findsOneWidget);
  });

  group('paylaşım', () {
    const sonuclar = [KariyerNoktasi.dogru, KariyerNoktasi.ipuclu, KariyerNoktasi.yanlis];

    test('metin: 🟩 ipucusuz doğru, 🟨 ipuçlu doğru, 🟥 yanlış, ⬛ cevaplanmadı; isim ve kulüp yok', () {
      final metin = kariyerPaylasimi(sonuclar: sonuclar, zorluk: 'orta', sure: 60, seri: 3, puan: 80);
      expect(metin, contains('FL Kariyer'));
      expect(metin, contains('🟩🟨🟥⬛⬛   2/5'));
      expect(metin, isNot(contains('Kulüp')));
      expect(metin, isNot(contains('Doğru Oyuncu')));
    });

    test('kart: ipuçlu doğru ipuclu kutudur ve skora sayılır', () {
      final kart = kariyerKarti(sonuclar: sonuclar, zorluk: 'zor', sure: 40, tarih: DateTime(2026, 12, 19));
      expect(kart.oyunAdi, 'FL KARİYER');
      expect(kart.kutular,
          [KutuDurumu.dolu, KutuDurumu.ipuclu, KutuDurumu.yanlis, KutuDurumu.bos, KutuDurumu.bos]);
      expect(kart.skor, 2);
      expect((kart.satir, kart.sutun), (1, 5));
    });

    test('ilerleme öğesinden nokta', () {
      expect(KariyerSonucu.fromJson({'dogru': true, 'ipucu': 0}).nokta, KariyerNoktasi.dogru);
      expect(KariyerSonucu.fromJson({'dogru': true, 'ipucu': 2}).nokta, KariyerNoktasi.ipuclu);
      expect(KariyerSonucu.fromJson({'dogru': false, 'ipucu': 1}).nokta, KariyerNoktasi.yanlis);
    });
  });
}
