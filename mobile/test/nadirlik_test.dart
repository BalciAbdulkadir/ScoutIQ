import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/models/bingo.dart';
import 'package:mobile/models/izgara.dart';
import 'package:mobile/models/nadirlik.dart';
import 'package:mobile/screens/bingo_screen.dart';
import 'package:mobile/screens/izgara_screen.dart';
import 'package:mobile/services/oyun_deposu.dart';
import 'package:mobile/widgets/nadirlik.dart';
import 'bingo_test.dart' show bingoDeposu;
import 'izgara_test.dart' show izgaraDeposu;
import 'yardimcilar/sahte_oyun_deposu.dart';

// Sunucunun (062) döndürdüğü biçimde nadirlik: 4. kutuda kullanıcının oyuncusu %4 ile yazılmış
Map<String, dynamic> _nadirlikJson({bool yeterli = true}) => {
      'bitiren': yeterli ? 1240 : 7,
      'yeterli': yeterli,
      'nadirlik': yeterli ? 143 : null,
      'hucreler': [
        for (var h = 0; h < 9; h++)
          {
            'hucre': h,
            'dolduran': yeterli ? 980 : 5,
            'benim': h == 4 ? {'oyuncu_isim': 'Arda Güler', 'yuzde': yeterli ? 4 : null} : null,
            'en_cok': !yeterli
                ? []
                : [
                    {'oyuncu_isim': 'Mauro Icardi', 'foto_url': null, 'yuzde': 41},
                    {'oyuncu_isim': 'Wesley Sneijder', 'foto_url': null, 'yuzde': 22},
                    {'oyuncu_isim': 'Arda Güler', 'foto_url': null, 'yuzde': 4},
                  ],
          },
      ],
    };

SahteOyunDeposu _bitmisIzgara([IzgaraNadirlik? nadirlik]) => izgaraDeposu((d) {
      d.kayit = {'skor': 1, 'durum': 'tamamlandi'};
      d.izgaraTahminListesi = const [IzgaraTahmini(sira: 1, oyuncuIsim: 'Arda Güler', hucre: 4)];
      d.nadirlik = nadirlik;
    });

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
  group('Model', () {
    test('yüzde yazısı: %1 altı "<%1"', () {
      expect(yuzdeYazisi(0), '<%1');
      expect(yuzdeYazisi(4), '%4');
      expect(yuzdeYazisi(100), '%100');
    });

    test('Izgara nadirliği okunur, sadece dolu kutunun yüzdesi döner', () {
      final n = IzgaraNadirlik.fromJson(_nadirlikJson());
      expect(n.bitiren, 1240);
      expect(n.nadirlik, 143);
      expect(n.yuzde(4), 4);
      expect(n.yuzde(0), isNull);
      expect(n.hucreler[0]!.enCok.map((o) => o.isim), ['Mauro Icardi', 'Wesley Sneijder', 'Arda Güler']);
    });

    test('bitiren 10 kişiden azsa nadirlik ve yüzde yoktur', () {
      final n = IzgaraNadirlik.fromJson(_nadirlikJson(yeterli: false));
      expect(n.yeterli, isFalse);
      expect(n.nadirlik, isNull);
      expect(n.yuzde(4), isNull);
      expect(n.hucreler[4]!.benim!.isim, 'Arda Güler');
    });

    test('az doldurulan kutunun yüzdesi yok; kutu bayrağı yoksa (062) yeterli sayılır', () {
      final json = _nadirlikJson();
      expect(IzgaraNadirlik.fromJson(json).hucreler[4]!.yeterli, isTrue);

      // Karar yüzdenin boş gelmesine değil sunucunun bayrağına bakar (065)
      (json['hucreler'] as List)[4]['yeterli'] = false;
      final n = IzgaraNadirlik.fromJson(json);
      expect(n.hucreler[4]!.yeterli, isFalse);
      expect(n.yuzde(4), isNull);
      expect(n.nadirlik, 143); // Toplam yine gelir
    });

    test('Bingo kutu oranları: yeterli değilse boş', () {
      final o = BingoKutuOranlari.fromJson({
        'bitiren': 830,
        'yeterli': true,
        'kutular': [
          {'hucre': 0, 'yuzde': 38},
          {'hucre': 1, 'yuzde': 0},
        ],
      });
      expect(o.kutular, {0: 38, 1: 0});
      expect(
        BingoKutuOranlari.fromJson({
          'bitiren': 3,
          'yeterli': false,
          'kutular': [
            {'hucre': 0, 'yuzde': null},
          ],
        }).kutular,
        isEmpty,
      );
    });
  });

  group('Izgara bitiş ekranı', () {
    testWidgets('dolu kutuda yüzde hapı ve tahtanın altında nadirlik', (tester) async {
      await _ekran(tester, _bitmisIzgara(IzgaraNadirlik.fromJson(_nadirlikJson())), const IzgaraScreen(zorluk: IzgaraZorlugu.orta));

      expect(find.byType(YuzdeHapi), findsOneWidget); // Sadece kullanıcının doldurduğu kutu
      expect(find.text('%4'), findsOneWidget);
      expect(find.text('Nadirlik: 143'), findsOneWidget);
      expect(find.text('Ne kadar düşükse o kadar nadir'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('kutuya dokununca en çok yazılanlar ve kullanıcının oyuncusu açılır', (tester) async {
      await _ekran(tester, _bitmisIzgara(IzgaraNadirlik.fromJson(_nadirlikJson())), const IzgaraScreen(zorluk: IzgaraZorlugu.orta));

      await tester.tap(find.byType(YuzdeHapi));
      await tester.pumpAndSettle();

      expect(find.text('BU KUTUYA EN ÇOK YAZILANLAR'), findsOneWidget);
      expect(find.text('Mauro Icardi'), findsOneWidget);
      expect(find.text('%41'), findsOneWidget);
      expect(find.textContaining('Senin oyuncun: Arda Güler', findRichText: true), findsOneWidget);
    });

    testWidgets('5 kişiden az dolduran kutuda yüzde ve liste yerine "az kişi doldurdu" (065)', (tester) async {
      final json = _nadirlikJson();
      (json['hucreler'] as List)[4]
        ..['dolduran'] = 4
        ..['yeterli'] = false
        ..['benim'] = {'oyuncu_isim': 'Arda Güler', 'yuzde': null}
        ..['en_cok'] = [];
      await _ekran(tester, _bitmisIzgara(IzgaraNadirlik.fromJson(json)), const IzgaraScreen(zorluk: IzgaraZorlugu.orta));

      expect(find.byType(YuzdeHapi), findsNothing);
      expect(find.text('Nadirlik: 143'), findsOneWidget);

      await tester.tap(find.text('Arda Güler').first);
      await tester.pumpAndSettle();
      expect(find.text('Bu kutuyu az kişi doldurdu'), findsOneWidget);
      expect(find.text('Mauro Icardi'), findsNothing);
      expect(find.textContaining('%', findRichText: true), findsNothing);
      expect(find.textContaining('Senin oyuncun: Arda Güler', findRichText: true), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('boş kutuya dokununca da açılır', (tester) async {
      await _ekran(tester, _bitmisIzgara(IzgaraNadirlik.fromJson(_nadirlikJson())), const IzgaraScreen(zorluk: IzgaraZorlugu.orta));

      // Örnek cevap gösterilen boş kutu (sahte depoda 0. kutu)
      final ornek = (_bitmisIzgara().izgaraOrnekleri.entries.firstWhere((e) => e.key != 4)).value.isim;
      await tester.tap(find.text(ornek).first);
      await tester.pumpAndSettle();

      expect(find.text('BU KUTUYA EN ÇOK YAZILANLAR'), findsOneWidget);
      expect(find.text('Bu kutuyu boş bıraktın.'), findsOneWidget);
    });

    testWidgets('bitiren azsa yüzde yerine eşik metni', (tester) async {
      await _ekran(
        tester,
        _bitmisIzgara(IzgaraNadirlik.fromJson(_nadirlikJson(yeterli: false))),
        const IzgaraScreen(zorluk: IzgaraZorlugu.orta),
      );

      expect(find.byType(YuzdeHapi), findsNothing);
      expect(find.text(nadirlikEsikMetni), findsOneWidget);
      expect(find.textContaining('Nadirlik:'), findsNothing);
    });

    testWidgets('nadirlik okunamazsa ekran eskisi gibi', (tester) async {
      final depo = _bitmisIzgara(); // nadirlik null: sahte depo hata fırlatır
      await _ekran(tester, depo, const IzgaraScreen(zorluk: IzgaraZorlugu.orta));

      expect(depo.nadirlikIstekSayisi, 1);
      expect(find.byType(YuzdeHapi), findsNothing);
      expect(find.byType(NadirlikSatiri), findsNothing);
      expect(find.text(nadirlikEsikMetni), findsNothing);
      expect(find.text('1/9'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Kutuya dokunmak bir şey açmaz
      await tester.tap(find.text('Arda Güler').first);
      await tester.pumpAndSettle();
      expect(find.text('BU KUTUYA EN ÇOK YAZILANLAR'), findsNothing);
    });

    testWidgets('oyun sürerken nadirlik istenmez', (tester) async {
      final depo = izgaraDeposu();
      await _ekran(tester, depo, const IzgaraScreen(zorluk: IzgaraZorlugu.orta));

      expect(depo.nadirlikIstekSayisi, 0);
      expect(find.byType(YuzdeHapi), findsNothing);
    });
  });

  group('Bingo bitiş ekranı', () {
    SahteOyunDeposu bitmisBingo([BingoKutuOranlari? oranlar]) => bingoDeposu()
      ..kayit = {'skor': 1, 'durum': 'tamamlandi'}
      ..bingoHamleListesi = const [BingoHamlesi(sira: 1, hucre: 0, dogru: true)]
      ..kutuOranlari = oranlar;

    testWidgets('her kutunun altında oran ve açıklama', (tester) async {
      await _ekran(
        tester,
        bitmisBingo(BingoKutuOranlari(bitiren: 830, yeterli: true, kutular: {for (var k = 0; k < 12; k++) k: 30 + k})),
        const BingoScreen(),
      );

      expect(find.byType(KutuOraniYazisi), findsNWidgets(12));
      expect(find.text('%38'), findsOneWidget);
      expect(find.text('Kutulardaki sayı, bugün o kutuyu dolduranların oranı.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('bitiren azsa ya da okunamazsa oran yok', (tester) async {
      await _ekran(tester, bitmisBingo(const BingoKutuOranlari(bitiren: 4, yeterli: false)), const BingoScreen());
      expect(find.byType(KutuOraniYazisi), findsNothing);
      expect(find.textContaining('Kutulardaki sayı'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await _ekran(tester, bitmisBingo(), const BingoScreen());
      expect(find.byType(KutuOraniYazisi), findsNothing);
      expect(find.text('1/12'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
