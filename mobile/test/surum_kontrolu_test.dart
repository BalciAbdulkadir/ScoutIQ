import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/screens/guncelleme_screen.dart';
import 'package:mobile/services/paylasim.dart';
import 'package:mobile/services/surum_kontrolu.dart';
import 'package:mobile/theme/tema.dart';

// Sunucuya gitmeyen sahte depo: istenen sınırı döndürür, istenirse hata verir ya da hiç cevap vermez
class SahteSurumDeposu implements SurumDeposu {
  SurumSarti? sart;
  bool hataVerir = false;
  bool cevapVermez = false;

  SahteSurumDeposu([this.sart]);

  @override
  Future<SurumSarti?> oku() async {
    if (hataVerir) throw Exception('internet yok');
    if (cevapVermez) return Completer<SurumSarti?>().future;
    return sart;
  }
}

// Play'e gitmeyen sahte depo: yeni sürüm var / yok / hata / hiç cevap vermez; hemenGuncelle sonucu ayarlanır
class SahtePlayDeposu implements PlayGuncellemeDeposu {
  bool yeniVar;
  bool hataVerir = false;
  bool cevapVermez = false;
  bool hemenGuncelleSonucu = false;
  // Doluysa hemenGuncelle bunu bekler (işlem sürerken ikinci basışı denemek için)
  Completer<bool>? hemenGuncelleBekler;
  int kontrolSayisi = 0;
  int hemenGuncelleSayisi = 0;

  SahtePlayDeposu({this.yeniVar = false});

  @override
  Future<bool> yeniSurumVarMi() async {
    kontrolSayisi++;
    if (hataVerir) throw Exception('uygulama Play\'den yüklenmemiş');
    if (cevapVermez) return Completer<bool>().future;
    return yeniVar;
  }

  @override
  Future<bool> hemenGuncelle() async {
    hemenGuncelleSayisi++;
    return hemenGuncelleBekler?.future ?? hemenGuncelleSonucu;
  }
}

void main() {
  group('guncellemeGerekli', () {
    test('sürüm kodu sınırdan küçükse güncelleme gerekir', () {
      expect(guncellemeGerekli(surumKodu: '1', enDusukSurumKodu: 2), isTrue);
      expect(guncellemeGerekli(surumKodu: '9', enDusukSurumKodu: 10), isTrue);
    });

    test('sınıra eşit ya da büyükse gerekmez', () {
      expect(guncellemeGerekli(surumKodu: '2', enDusukSurumKodu: 2), isFalse);
      expect(guncellemeGerekli(surumKodu: '10', enDusukSurumKodu: 9), isFalse);
    });

    test('sayılar metin gibi değil sayı gibi karşılaştırılır', () {
      expect(guncellemeGerekli(surumKodu: '100', enDusukSurumKodu: 20), isFalse);
      expect(guncellemeGerekli(surumKodu: ' 3 ', enDusukSurumKodu: 4), isTrue);
    });

    test('sürüm kodu okunamazsa ya da sınır yoksa uygulama engellenmez', () {
      expect(guncellemeGerekli(surumKodu: '', enDusukSurumKodu: 5), isFalse);
      expect(guncellemeGerekli(surumKodu: 'abc', enDusukSurumKodu: 5), isFalse);
      expect(guncellemeGerekli(surumKodu: '1', enDusukSurumKodu: null), isFalse);
    });
  });

  test('sunucu mesajı boşsa uygulamanın mesajı gösterilir', () {
    expect(guncellemeMesaji(null), varsayilanGuncellemeMesaji);
    expect(guncellemeMesaji('  '), varsayilanGuncellemeMesaji);
    expect(guncellemeMesaji('Yeni Top 10 için güncelle'), 'Yeni Top 10 için güncelle');
  });

  group('guncellemeKarari', () {
    test('sunucu istiyorsa Play ne derse desin sunucunun mesajı', () {
      for (final play in [true, false, null]) {
        expect(guncellemeKarari(sunucuIstiyor: true, sunucuMesaji: 'Sunucu', playdeYeniVar: play),
            (mesaj: 'Sunucu', playden: false));
      }
    });

    test('sunucu istiyor ama mesajı boşsa varsayılan mesaj', () {
      expect(guncellemeKarari(sunucuIstiyor: true, sunucuMesaji: null, playdeYeniVar: true),
          (mesaj: varsayilanGuncellemeMesaji, playden: false));
      expect(guncellemeKarari(sunucuIstiyor: true, sunucuMesaji: ' ', playdeYeniVar: false),
          (mesaj: varsayilanGuncellemeMesaji, playden: false));
    });

    test('sunucu istemiyorsa ve Play\'de yeni sürüm varsa Play mesajı', () {
      expect(guncellemeKarari(sunucuIstiyor: false, sunucuMesaji: 'Sunucu', playdeYeniVar: true),
          (mesaj: playGuncellemeMesaji, playden: true));
    });

    test('ikisi de istemiyorsa ya da Play öğrenilemediyse uygulama açılır', () {
      expect(guncellemeKarari(sunucuIstiyor: false, playdeYeniVar: false), isNull);
      expect(guncellemeKarari(sunucuIstiyor: false, playdeYeniVar: null), isNull);
      expect(guncellemeKarari(sunucuIstiyor: false, sunucuMesaji: 'Sunucu', playdeYeniVar: null), isNull);
    });
  });

  group('açılış', () {
    late List<Uri> acilanlar;
    late bool acilabilir;
    late DateTime simdi;

    setUp(() {
      acilanlar = [];
      acilabilir = true;
      simdi = DateTime(2026, 12, 15, 12);
    });

    Widget uygulama(SahteSurumDeposu depo, SahtePlayDeposu play, {String surumKodu = '1'}) => ProviderScope(
          overrides: [
            surumDeposuProvider.overrideWithValue(depo),
            playGuncellemeDeposuProvider.overrideWithValue(play),
            surumKoduProvider.overrideWithValue(() async => surumKodu),
            surumSaatiProvider.overrideWithValue(() => simdi),
            baglantiAciciProvider.overrideWithValue((adres) async {
              acilanlar.add(adres);
              return acilabilir;
            }),
          ],
          child: MaterialApp(
            theme: uygulamaTemasi(),
            home: const SurumKapisi(child: Scaffold(body: Text('giriş ekranı'))),
          ),
        );

    // Mevcut testlerde Play'de yeni sürüm yok
    Future<void> uygulamayiAc(WidgetTester tester, SahteSurumDeposu depo,
        {String surumKodu = '1', SahtePlayDeposu? play}) async {
      await tester.pumpWidget(uygulama(depo, play ?? SahtePlayDeposu(), surumKodu: surumKodu));
      await tester.pumpAndSettle();
    }

    // Uygulama arkaya gidip öne gelir
    Future<void> oneGetir(WidgetTester tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    }

    testWidgets('sürüm güncelse uygulama normal açılır', (tester) async {
      await uygulamayiAc(tester, SahteSurumDeposu((enDusukSurumKodu: 1, mesaj: null)));

      expect(find.text('giriş ekranı'), findsOneWidget);
      expect(find.byType(GuncellemeScreen), findsNothing);
    });

    testWidgets('sürüm eskiyse giriş yerine güncelleme sayfası açılır', (tester) async {
      await uygulamayiAc(tester, SahteSurumDeposu((enDusukSurumKodu: 2, mesaj: 'Yeni sürüm hazır.')));

      expect(find.byType(GuncellemeScreen), findsOneWidget);
      expect(find.text('GÜNCELLEME GEREKLİ'), findsOneWidget);
      expect(find.text('Yeni sürüm hazır.'), findsOneWidget);
      expect(find.text('giriş ekranı'), findsNothing);
    });

    testWidgets('sunucu mesajı yoksa varsayılan mesaj yazar', (tester) async {
      await uygulamayiAc(tester, SahteSurumDeposu((enDusukSurumKodu: 2, mesaj: null)));

      expect(find.text(varsayilanGuncellemeMesaji), findsOneWidget);
    });

    testWidgets('istek başarısız olursa (internet yok) uygulama engellenmez', (tester) async {
      await uygulamayiAc(tester, SahteSurumDeposu()..hataVerir = true);

      expect(find.text('giriş ekranı'), findsOneWidget);
    });

    testWidgets('tabloda satır yoksa uygulama engellenmez', (tester) async {
      await uygulamayiAc(tester, SahteSurumDeposu());

      expect(find.text('giriş ekranı'), findsOneWidget);
    });

    testWidgets('sunucu cevap vermezse açılış süre dolunca normal devam eder', (tester) async {
      await tester.pumpWidget(ProviderScope(
        overrides: [
          surumDeposuProvider.overrideWithValue(SahteSurumDeposu()..cevapVermez = true),
          playGuncellemeDeposuProvider.overrideWithValue(SahtePlayDeposu()),
          surumKoduProvider.overrideWithValue(() async => '1'),
        ],
        child: const MaterialApp(home: SurumKapisi(child: Scaffold(body: Text('giriş ekranı')))),
      ));
      await tester.pump();
      expect(find.text('giriş ekranı'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.pump(surumKontroluSuresi + const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.text('giriş ekranı'), findsOneWidget);
    });

    testWidgets('Güncelle düğmesi Play sayfasını açar', (tester) async {
      await uygulamayiAc(tester, SahteSurumDeposu((enDusukSurumKodu: 2, mesaj: null)));

      await tester.tap(find.text('GÜNCELLE'));
      await tester.pump();

      expect(acilanlar, [Uri.parse(playStoreLinki)]);
    });

    testWidgets('Play açılamazsa bağlantı mesajla gösterilir', (tester) async {
      acilabilir = false;
      await uygulamayiAc(tester, SahteSurumDeposu((enDusukSurumKodu: 2, mesaj: null)));

      await tester.tap(find.text('GÜNCELLE'));
      await tester.pump();

      expect(find.textContaining(playStoreLinki), findsOneWidget);
    });

    testWidgets('güncelleme sayfası geri tuşuyla kapatılamaz', (tester) async {
      await uygulamayiAc(tester, SahteSurumDeposu((enDusukSurumKodu: 2, mesaj: null)));

      final kapanabilir = await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(kapanabilir, isTrue); // Geri tuşu sayfada yakalandı, uygulama kapanmadı
      expect(find.byType(GuncellemeScreen), findsOneWidget);
      final pop = tester.widget<PopScope>(find.byType(PopScope));
      expect(pop.canPop, isFalse);
    });

    testWidgets('Play\'de yeni sürüm varsa sunucu sınırı 1 olsa bile güncelleme sayfası açılır', (tester) async {
      await uygulamayiAc(tester, SahteSurumDeposu((enDusukSurumKodu: 1, mesaj: 'Sunucu mesajı')),
          play: SahtePlayDeposu(yeniVar: true));

      expect(find.byType(GuncellemeScreen), findsOneWidget);
      expect(find.text(playGuncellemeMesaji), findsOneWidget);
      expect(find.text('giriş ekranı'), findsNothing);
    });

    testWidgets('Play\'de yeni sürüm yoksa ve sunucu da istemiyorsa uygulama normal açılır', (tester) async {
      final play = SahtePlayDeposu();
      await uygulamayiAc(tester, SahteSurumDeposu((enDusukSurumKodu: 1, mesaj: null)), play: play);

      expect(play.kontrolSayisi, 1);
      expect(find.text('giriş ekranı'), findsOneWidget);
    });

    testWidgets('Play hata verirse (uygulama Play\'den yüklenmemiş) uygulama engellenmez', (tester) async {
      await uygulamayiAc(tester, SahteSurumDeposu((enDusukSurumKodu: 1, mesaj: null)),
          play: SahtePlayDeposu(yeniVar: true)..hataVerir = true);

      expect(find.text('giriş ekranı'), findsOneWidget);
    });

    testWidgets('Play cevap vermezse açılış süre dolunca normal devam eder', (tester) async {
      await tester.pumpWidget(
          uygulama(SahteSurumDeposu((enDusukSurumKodu: 1, mesaj: null)), SahtePlayDeposu()..cevapVermez = true));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.pump(surumKontroluSuresi + const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.text('giriş ekranı'), findsOneWidget);
    });

    testWidgets('Play cevap vermezken sunucu "güncelle" dediyse sayfa yine açılır', (tester) async {
      await tester.pumpWidget(uygulama(
          SahteSurumDeposu((enDusukSurumKodu: 2, mesaj: 'Sunucu mesajı')), SahtePlayDeposu()..cevapVermez = true));
      await tester.pump(surumKontroluSuresi + const Duration(milliseconds: 100));
      await tester.pump();

      expect(find.byType(GuncellemeScreen), findsOneWidget);
      expect(find.text('Sunucu mesajı'), findsOneWidget);
    });

    testWidgets('sunucu da Play de güncelleme istiyorsa sunucunun mesajı gösterilir', (tester) async {
      await uygulamayiAc(tester, SahteSurumDeposu((enDusukSurumKodu: 2, mesaj: 'Sunucu mesajı')),
          play: SahtePlayDeposu(yeniVar: true));

      expect(find.text('Sunucu mesajı'), findsOneWidget);
      expect(find.text(playGuncellemeMesaji), findsNothing);
    });

    testWidgets('Play\'den açılan sayfada Güncelle önce Play\'in güncellemesini dener', (tester) async {
      final play = SahtePlayDeposu(yeniVar: true)..hemenGuncelleSonucu = true;
      await uygulamayiAc(tester, SahteSurumDeposu((enDusukSurumKodu: 1, mesaj: null)), play: play);

      await tester.tap(find.text('GÜNCELLE'));
      await tester.pump();

      expect(play.hemenGuncelleSayisi, 1);
      expect(acilanlar, isEmpty);
      expect(find.byType(GuncellemeScreen), findsOneWidget);
    });

    testWidgets('Play\'in güncellemesi başlatılamazsa Play sayfası açılır', (tester) async {
      final play = SahtePlayDeposu(yeniVar: true)..hemenGuncelleSonucu = false;
      await uygulamayiAc(tester, SahteSurumDeposu((enDusukSurumKodu: 1, mesaj: null)), play: play);

      await tester.tap(find.text('GÜNCELLE'));
      await tester.pump();

      expect(play.hemenGuncelleSayisi, 1);
      expect(acilanlar, [Uri.parse(playStoreLinki)]);
    });

    testWidgets('sunucudan açılan sayfada Güncelle Play\'in güncellemesini denemez', (tester) async {
      final play = SahtePlayDeposu(yeniVar: true)..hemenGuncelleSonucu = true;
      await uygulamayiAc(tester, SahteSurumDeposu((enDusukSurumKodu: 2, mesaj: null)), play: play);

      await tester.tap(find.text('GÜNCELLE'));
      await tester.pump();

      expect(play.hemenGuncelleSayisi, 0);
      expect(acilanlar, [Uri.parse(playStoreLinki)]);
    });

    testWidgets('Güncelle\'ye hızlı iki basış tek çağrı yapar', (tester) async {
      final bekleyen = Completer<bool>();
      final play = SahtePlayDeposu(yeniVar: true)..hemenGuncelleBekler = bekleyen;
      await uygulamayiAc(tester, SahteSurumDeposu((enDusukSurumKodu: 1, mesaj: null)), play: play);

      await tester.tap(find.text('GÜNCELLE'));
      await tester.pump();
      // İşlem sürerken düğme pasif ve üstünde küçük bekleme göstergesi
      expect(tester.widget<ButtonStyleButton>(find.byWidgetPredicate((w) => w is FilledButton)).enabled, isFalse);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.text('GÜNCELLE'), warnIfMissed: false);
      await tester.pump();

      expect(play.hemenGuncelleSayisi, 1);

      bekleyen.complete(true);
      await tester.pumpAndSettle();
      expect(tester.widget<ButtonStyleButton>(find.byWidgetPredicate((w) => w is FilledButton)).enabled, isTrue);
      expect(acilanlar, isEmpty);
    });

    testWidgets('öne gelişte 30 dk geçmediyse tekrar kontrol yok, geçtiyse bekleme ekranı göstermeden var',
        (tester) async {
      final play = SahtePlayDeposu();
      await uygulamayiAc(tester, SahteSurumDeposu((enDusukSurumKodu: 1, mesaj: null)), play: play);
      expect(play.kontrolSayisi, 1);

      simdi = simdi.add(const Duration(minutes: 29));
      await oneGetir(tester);
      await tester.pumpAndSettle();
      expect(play.kontrolSayisi, 1);

      // Play bu sefer cevap vermiyor: tekrar kontrol sürerken oyun ekranı yerinde kalır
      play.cevapVermez = true;
      simdi = simdi.add(const Duration(minutes: 31));
      await oneGetir(tester);
      await tester.pump();
      expect(play.kontrolSayisi, 2);
      expect(find.text('giriş ekranı'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      await tester.pump(surumKontroluSuresi + const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.text('giriş ekranı'), findsOneWidget);
    });

    testWidgets('öne gelişte yeni sürüm çıktıysa açık oyun kapanır, güncelleme sayfası açılır', (tester) async {
      final play = SahtePlayDeposu();
      await uygulamayiAc(tester, SahteSurumDeposu((enDusukSurumKodu: 1, mesaj: null)), play: play);

      // Oyun ana ekranın üstüne açılmış
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('oyun ekranı'))));
      await tester.pumpAndSettle();
      expect(find.text('oyun ekranı'), findsOneWidget);

      play.yeniVar = true;
      simdi = simdi.add(const Duration(minutes: 30));
      await oneGetir(tester);
      await tester.pumpAndSettle();

      expect(find.text('oyun ekranı'), findsNothing);
      expect(find.byType(GuncellemeScreen), findsOneWidget);
      expect(find.text(playGuncellemeMesaji), findsOneWidget);
    });

    testWidgets('sürüm kodu satırı: kod varsa görünür', (tester) async {
      await uygulamayiAc(tester, SahteSurumDeposu((enDusukSurumKodu: 9, mesaj: null)), surumKodu: '8');

      expect(find.text('Sürüm kodun: 8'), findsOneWidget);
    });

    testWidgets('sürüm kodu satırı: kod öğrenilemezse görünmez', (tester) async {
      await uygulamayiAc(tester, SahteSurumDeposu((enDusukSurumKodu: 1, mesaj: null)),
          surumKodu: '', play: SahtePlayDeposu(yeniVar: true));

      expect(find.byType(GuncellemeScreen), findsOneWidget);
      expect(find.textContaining('Sürüm kodun'), findsNothing);
    });
  });
}
