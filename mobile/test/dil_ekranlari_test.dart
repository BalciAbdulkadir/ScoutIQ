import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/dil/dil.dart';
import 'package:mobile/kis/kis_temasi.dart';
import 'package:mobile/models/gunluk_kiyas.dart';
import 'package:mobile/models/istatistik.dart';
import 'package:mobile/models/izgara.dart';
import 'package:mobile/models/nadirlik.dart';
import 'package:mobile/models/oyun_modu.dart';
import 'package:mobile/models/oyuncu_oneri.dart';
import 'package:mobile/models/puan.dart';
import 'package:mobile/models/top10.dart';
import 'package:mobile/providers/auth_provider.dart';
import 'package:mobile/providers/hub_provider.dart';
import 'package:mobile/screens/bingo_screen.dart';
import 'package:mobile/screens/bonservis_screen.dart';
import 'package:mobile/screens/game_screen.dart';
import 'package:mobile/screens/guncelleme_screen.dart';
import 'package:mobile/screens/home_screen.dart';
import 'package:mobile/screens/istatistik_screen.dart';
import 'package:mobile/screens/izgara_screen.dart';
import 'package:mobile/screens/kariyer_screen.dart';
import 'package:mobile/screens/liderlik_screen.dart';
import 'package:mobile/screens/login_screen.dart';
import 'package:mobile/screens/profil_screen.dart';
import 'package:mobile/screens/top10_screen.dart';
import 'package:mobile/services/oyun_deposu.dart';
import 'package:mobile/services/surum_kontrolu.dart';
import 'package:mobile/theme/tema.dart';
import 'package:mobile/theme/yazi.dart';
import 'package:mobile/widgets/bildirim_izni_sayfasi.dart';

import 'bonservis_test.dart' show bonservisDeposu;
import 'profil_test.dart' show SahteAuthService;
import 'yardimcilar/sahte_oyun_deposu.dart';

// Bütün ekranlar iki dilde açılır ve sonuna kadar kaydırılır: taşma olmaz, İngilizcede ekranda Türkçe cümle kalmaz.
// Yazılar gerçek yazı tipleriyle çizilir. Ekranları gözle görmek için:
// EKRAN_KLASORU=<klasör> flutter test test/dil_ekranlari_test.dart
final _klasor = Platform.environment['EKRAN_KLASORU'];

Future<void> _yaziTipleriniYukle() async {
  final aileler = <String, List<String>>{
    'BigShoulders': [for (final k in ['Medium', 'Bold', 'ExtraBold', 'Black']) 'BigShouldersDisplay-$k.ttf'],
    'Barlow': [for (final k in ['Regular', 'SemiBold', 'Bold']) 'BarlowSemiCondensed-$k.ttf'],
    'InstrumentSans': [for (final k in ['Regular', 'Medium', 'SemiBold', 'Bold']) 'InstrumentSans-$k.ttf'],
  };
  for (final MapEntry(key: aile, value: dosyalar) in aileler.entries) {
    final yukleyici = FontLoader(aile);
    for (final d in dosyalar) {
      yukleyici.addFont(Future.value(ByteData.sublistView(File('assets/fonts/$d').readAsBytesSync())));
    }
    await yukleyici.load();
  }
}

// Sunucudan gelen içerik: eski sürümlerin Türkçe alanları ve anahtarlı hâlleri
Map<String, dynamic> _baslik(String tip, String isim, Map<String, dynamic> metin) =>
    {'tip': tip, 'id': null, 'tm_id': '1', 'anahtar': '1', 'isim': isim, 'isim_metni': metin, 'logo': null, 'aciklama': 'Türkçe açıklama'};
Map<String, dynamic> _a(String anahtar, [Map<String, dynamic>? degerler]) => {'anahtar': anahtar, 'degerler': ?degerler};

final _kulupler = [
  for (final (id, isim) in [('141', 'Galatasaray'), ('985', 'Manchester United'), ('16', 'Borussia Dortmund'), ('27', 'Bayern Münih')])
    _baslik('kulup', isim, {'anahtar': 'club.$id', 'isim': isim}),
];
final _digerleri = [
  _baslik('milli', 'ABD', _a('country.us')),
  _baslik('kita', 'Kuzey ve Orta Amerika', _a('continent.north_central_america')),
  _baslik('milli', 'Hollanda', _a('country.nl')),
  _baslik('lig', 'Premier Lig', _a('league.gb1')),
  _baslik('lig', 'Bundesliga', _a('league.l1')),
  _baslik('basari', 'Avrupa Şampiyonası', _a('achievement.european_championship')),
  _baslik('transfer', '80 M€+', _a('category.transfer_over_80m_short')),
  _baslik('basari', 'Premier Lig şampiyonu', _a('achievement.premier_league')),
];

SahteOyunDeposu _depo(Object soru) => SahteOyunDeposu()
  ..oyun = {'id': 'oyun-1', 'soru_verisi': soru}
  ..oneriler = const [OyuncuOneri(id: 'o-1', isim: 'Wayne Rooney'), OyuncuOneri(id: 'o-2', isim: 'Robin van Persie')]
  ..ornekCevaplar = {for (var i = 0; i < 5; i++) i: 'Wayne Rooney'};

void _bitir(SahteOyunDeposu d, int skor) => d
  ..kayit = {'skor': skor, 'durum': 'tamamlandi'}
  ..puan = const PuanDetayi(puan: 316, taban: 100, kusursuz: true, zorlukCarpani: 2, sureCarpani: 1.5, sure: 40, kalanSaniye: 8, hizBonusu: 16)
  ..kiyas = GunlukKiyas(
      diger: 1239, yeterli: true, sendenDusuk: 892, esit: 120, skor: skor, dagilim: const {0: 12, 2: 40, 4: 121, 6: 30, 8: 200});

final _kesisim = [
  for (var i = 0; i < 5; i++) {'kulup_a': 'Manchester United', 'kulup_b': 'Borussia Dortmund', 'zorluk': 'kolay'},
];
final _kariyer = [
  for (var i = 0; i < 5; i++)
    {
      'duraklar': [
        for (var d = 0; d < 8; d++)
          {'isim': 'Borussia Dortmund', 'logo_url': null, 'baslangic': 2010 + d, 'bitis': d == 7 ? null : 2011 + d, 'kiralik': d.isOdd},
      ],
    },
];
final _tahta = {
  'satirlar': _kulupler.sublist(1),
  'sutunlar': [_digerleri[1], _digerleri[3], _digerleri[5]],
  'cevap_sayilari': [5, 4, 6, 3, 8, 4, 7, 3, 5],
};
final _kart = {
  'hucreler': [..._kulupler, ..._digerleri],
  'oyuncular': [for (var i = 1; i <= 16; i++) {'id': 'o-$i', 'isim': 'Christian Pulisic', 'foto': null}],
};
Map<String, dynamic> _top10(String liste, String cevap, Map<String, dynamic> baslik, List<dynamic> alt, List<dynamic>? ipucu) => {
      'baslik': 'Türkçe başlık', 'baslik_metni': baslik, 'alt_baslik': 'Türkçe alt başlık', 'alt_baslik_metni': alt, //
      'liste_turu': liste, 'cevap_tipi': cevap,
      'satirlar': [
        for (var i = 1; i <= 10; i++)
          {
            'sira': i, 'ulke': 'Spain', 'bayrak': null, 'deger': 'Türkçe', 'deger_metni': _a('top10.value.appearances', {'count': 210 - i}), //
            if (ipucu != null) ...{'ipucu': 'şampiyon', 'ipucu_metni': ipucu},
          },
      ],
    };
final _top10Sirali = _top10('sirala', 'oyuncu',
    _a('top10.title.club_appearances_since_2000', {'club': {'anahtar': 'club.985', 'isim': 'Manchester United'}}),
    [_a('top10.note.all_competitions'), '2000/01–2025/26', _a('top10.note.tie_more_minutes')], null);
final _top10Final = _top10('son10', 'kulup', _a('top10.title.cup_last_finals', {'cup': {'anahtar': 'cup.frc', 'isim': 'Coupe de France'}}),
    [_a('top10.note.all_official_matches')], ['2025/26', _a('top10.value.runner_up')]);

final _liderlik = LiderlikSonucu(
  liste: [
    for (var i = 1; i <= 8; i++)
      LiderlikSatiri(sira: i, ad: i.isEven ? 'Oyuncu 3FA9' : 'striker_$i', varsayilan: i.isEven, puan: 4210 - i, oyun: 12, kullaniciId: 'k$i'),
  ],
  ben: const LiderlikSatiri(sira: 1240, ad: 'Oyuncu 0B1C', varsayilan: true, puan: 120, oyun: 2, ben: true),
  katilimci: 1500,
);
final _istatistik = Istatistikler.fromJson({
  'genel': {'oyun': 1214, 'puan': 18420, 'ilk_gun': '2026-11-20'},
  'oyunlar': {
    for (final oyun in ['kesisim', 'bonservis', 'izgara', 'bingo', 'top10'])
      oyun: {
        'gun': 31, 'ortalama': 6.4, 'en_iyi': 9, 'puan': 4210, 'seri': 3, 'en_uzun': 11, 'koruma_hazir': oyun == 'bingo', //
        'son_koruma': oyun == 'bingo' ? null : '2026-12-16',
        'dagilim': [{'skor': 4, 'sayi': 9}, {'skor': 8, 'sayi': 4}],
        if (oyun != 'bingo' && oyun != 'top10') 'zorluk': {'kolay': 10, 'orta': 15, 'zor': 6},
      },
  },
});
final _nadirlik = IzgaraNadirlik.fromJson({
  'bitiren': 1240, 'yeterli': true, 'nadirlik': 143, //
  'hucreler': [
    for (var h = 0; h < 9; h++)
      {
        'hucre': h, 'dolduran': 980, 'benim': h == 4 ? {'oyuncu_isim': 'Wayne Rooney', 'yuzde': 4} : null, //
        'en_cok': [{'oyuncu_isim': 'Wayne Rooney', 'foto_url': null, 'yuzde': 41}],
      },
  ],
});

void main() {
  setUpAll(_yaziTipleriniYukle);
  for (final dil in ['en', 'tr']) {
    group(dil, () => _ekranlar(dil));
  }
}

void _ekranlar(String dil) {
  setUp(() => seciliDil = dil);
  tearDown(() => seciliDil = 'tr');

  // Kulüp, lig ve ülke adlarında kalan harfler
  final ozelAdlar = RegExp('Süper Lig|Türkiye|Türkçe|Fenerbahçe|Beşiktaş|Copa América', caseSensitive: false);

  void kontrol(WidgetTester tester, String ad) {
    expect(tester.takeException(), isNull, reason: ad);
    for (final p in tester.allRenderObjects.whereType<RenderParagraph>()) {
      final metin = p.text.toPlainText();
      if (dil == 'en') expect(metin.replaceAll(ozelAdlar, ''), isNot(matches(RegExp('[çğışöüÇĞİŞÖÜ]'))), reason: ad);
      if (_klasor != null && p.didExceedMaxLines) debugPrint('KESİLDİ ${dil}_$ad: $metin');
    }
  }

  Future<void> ciz(WidgetTester tester, String ad) async {
    if (_klasor == null) return;
    final sinir = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('goruntu')));
    await tester.runAsync(() async {
      final resim = await sinir.toImage(pixelRatio: 1.5);
      final png = await resim.toByteData(format: ui.ImageByteFormat.png);
      File('$_klasor/${dil}_$ad.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  Future<void> ac(WidgetTester tester, String ad, Widget ekran, {SahteOyunDeposu? depo, List<Override> ek = const []}) async {
    for (final (boy, olcek) in [(const Size(360, 640), 1.0), (const Size(411, 914), 1.0), (const Size(360, 780), 1.3)]) {
      tester.view.physicalSize = boy;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = olcek;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final bicim = '${ad}_${boy.width.toInt()}x${boy.height.toInt()}';
      await tester.pumpWidget(RepaintBoundary(
        key: const ValueKey('goruntu'),
        child: ProviderScope(
          key: UniqueKey(),
          overrides: [
            oyunDeposuProvider.overrideWithValue(depo ?? SahteOyunDeposu()),
            authServiceProvider.overrideWithValue(SahteAuthService()),
            kullaniciProvider.overrideWithValue(const KullaniciBilgisi(ad: 'Alex Hunter', eposta: 'alex@example.com')),
            kisSaatiProvider.overrideWithValue(DateTime.utc(2026, 12, 20, 9)),
            karYagisiAcikProvider.overrideWithBuild((ref, _) => false),
            bugunProvider.overrideWithBuild((ref, _) => '2026-12-20'),
            ...ek,
          ],
          child: MaterialApp(theme: uygulamaTemasi(), debugShowCheckedModeBanner: false, home: ekran),
        ),
      ));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      kontrol(tester, bicim);
      await ciz(tester, '${bicim}_0');
      // Sonuna kadar kaydır
      final kaydir = find.byType(Scrollable);
      for (var i = 1; i < 12 && kaydir.evaluate().isNotEmpty; i++) {
        final dikey = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
        if (dikey.evaluate().isEmpty) break;
        final konum = tester.state<ScrollableState>(dikey.first).position;
        if (!konum.hasContentDimensions || konum.pixels >= konum.maxScrollExtent) break;
        konum.jumpTo((konum.pixels + boy.height * 0.7).clamp(0, konum.maxScrollExtent));
        await tester.pump(const Duration(milliseconds: 100));
        kontrol(tester, bicim);
        await ciz(tester, '${bicim}_$i');
      }
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }

  testWidgets('ana sayfa', (tester) async {
    await ac(tester, 'ana', const HomeScreen(), ek: [
      bugunOynananlarProvider.overrideWith((ref) async => {'kesisim_kolay': 6}),
      bugunkuPuanlarProvider.overrideWith((ref) async => {'kesisim_kolay': 1240}),
      bugunkuModProvider.overrideWith((ref, oyun) async => oyun == 'kesisim' ? (zorluk: 0, bitti: true) : oyun == 'bingo' ? (zorluk: 0, bitti: false) : null),
      bugunkuIzgaraProvider.overrideWith((ref) async => null),
      seriOyunlarProvider.overrideWith((ref) async => {'kesisim': 14}),
    ]);
  });

  testWidgets('kurallar, zorluk ve süre seçimi', (tester) async {
    for (final oyun in [for (final m in oyunModlari) Yazi.buyuk(m.baslik)]) {
      await tester.pumpWidget(const SizedBox());
      for (final boy in [const Size(360, 640), const Size(411, 914)]) {
        tester.view.physicalSize = boy;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(RepaintBoundary(
          key: const ValueKey('goruntu'),
          child: ProviderScope(
            key: UniqueKey(),
            overrides: [
              oyunDeposuProvider.overrideWithValue(SahteOyunDeposu()),
              kullaniciProvider.overrideWithValue(const KullaniciBilgisi(ad: 'Alex Hunter')),
              bugunOynananlarProvider.overrideWith((ref) async => {}),
              bugunkuModProvider.overrideWith((ref, _) async => null),
              bugunkuIzgaraProvider.overrideWith((ref) async => null),
              kisSaatiProvider.overrideWithValue(DateTime.utc(2026, 7, 1)),
            ],
            child: MaterialApp(theme: uygulamaTemasi(), debugShowCheckedModeBanner: false, home: const HomeScreen()),
          ),
        ));
        await tester.pump(const Duration(milliseconds: 300));
        Future<void> bekle() async {
          for (var i = 0; i < 10; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
        }

        final kart = find.text(oyun);
        await tester.scrollUntilVisible(kart, 100, scrollable: find.byType(Scrollable).first);
        await tester.ensureVisible(kart);
        await tester.pump(); // Kaydırma ekrana yansısın, yoksa dokunuş kutucuğun eski yerine gider
        await tester.tap(kart);
        await bekle();
        final ad = '${oyun.replaceAll(' ', '_')}_${boy.width.toInt()}';
        expect(find.byType(BottomSheet), findsOneWidget, reason: ad);
        kontrol(tester, '${ad}_kurallar');
        await ciz(tester, '${ad}_kurallar');
        await tester.tap(find.textContaining(Yazi.buyuk(ceviri('setup.got_it_start').split(' ·').first)), warnIfMissed: false);
        await bekle();
        kontrol(tester, '${ad}_secim');
        await ciz(tester, '${ad}_secim');
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      }
    }
  });

  testWidgets('Kesişim', (tester) async {
    await ac(tester, 'kesisim', const GameScreen(oyunTipi: 'kesisim_kolay'), depo: _depo(_kesisim));
    final bitti = _depo(_kesisim);
    _bitir(bitti, 6);
    await ac(tester, 'kesisim_bitti', const GameScreen(oyunTipi: 'kesisim_kolay'), depo: bitti);
  });

  testWidgets('Bonservis', (tester) async {
    await ac(tester, 'bonservis', const BonservisScreen(oyunTipi: 'bonservis_zor'), depo: bonservisDeposu());
  });

  testWidgets('Kariyer', (tester) async {
    await ac(tester, 'kariyer', const KariyerScreen(oyunTipi: 'kariyer_zor', sure: 60), depo: _depo(_kariyer));
    final bitti = _depo(_kariyer);
    _bitir(bitti, 6);
    await ac(tester, 'kariyer_bitti', const KariyerScreen(oyunTipi: 'kariyer_zor', sure: 60), depo: bitti);
  });

  testWidgets('Izgara', (tester) async {
    await ac(tester, 'izgara', const IzgaraScreen(zorluk: IzgaraZorlugu.zor), depo: _depo(_tahta));
    final bitti = _depo(_tahta)
      ..nadirlik = _nadirlik
      ..izgaraTahminListesi = const [IzgaraTahmini(sira: 1, oyuncuIsim: 'Wayne Rooney', hucre: 4)]
      ..izgaraOrnekleri = {for (var i = 0; i < 9; i++) i: const IzgaraOyuncusu(isim: 'Christian Pulisic')};
    _bitir(bitti, 1);
    await ac(tester, 'izgara_bitti', const IzgaraScreen(zorluk: IzgaraZorlugu.zor), depo: bitti);
  });

  testWidgets('Bingo', (tester) async {
    await ac(tester, 'bingo', const BingoScreen(), depo: _depo(_kart)..oneriler = []);
    final bitti = _depo(_kart)..bingoOrnekleri = {};
    _bitir(bitti, 8);
    await ac(tester, 'bingo_bitti', const BingoScreen(), depo: bitti);
  });

  testWidgets('Top 10', (tester) async {
    await ac(tester, 'top10', const Top10Screen(), depo: _depo(_top10Sirali));
    await ac(tester, 'top10_final', const Top10Screen(), depo: _depo(_top10Final));
    final bitti = _depo(_top10Sirali)
      ..top10TahminListesi = const [Top10Tahmini(oyuncuIsim: 'Wayne Rooney', sira: 3)]
      ..top10Listesi = {
        for (var i = 1; i <= 10; i++) i: ('o-$i', const Top10Oyuncusu(isim: 'Robin van Persie', deger: '209 apps')),
      };
    _bitir(bitti, 1);
    await ac(tester, 'top10_bitti', const Top10Screen(), depo: bitti);
  });

  testWidgets('sıralama, Profilim, istatistikler', (tester) async {
    await ac(tester, 'siralama', const LiderlikScreen(), depo: SahteOyunDeposu()..liderlik = _liderlik);
    await ac(tester, 'profil', const ProfilScreen(),
        depo: SahteOyunDeposu()..profil = const Profil(takmaAd: 'Oyuncu 0B1C', varsayilan: true));
    await ac(tester, 'istatistik', const IstatistikScreen(), depo: SahteOyunDeposu()..istatistikler = _istatistik);
  });

  testWidgets('giriş, güncelleme, bildirim izni', (tester) async {
    await ac(tester, 'giris', const LoginScreen());
    await ac(tester, 'guncelleme', GuncellemeScreen(mesaj: guncellemeMesaji(null), surumKodu: '12'));
    await ac(tester, 'bildirim_izni', const Scaffold(body: BildirimIzniSayfasi()));
  });
}
