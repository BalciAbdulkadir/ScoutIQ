import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/kis/kis_temasi.dart';
import 'package:mobile/models/puan.dart';
import 'package:mobile/providers/ana_sekme_provider.dart';
import 'package:mobile/providers/devam_teklifi_provider.dart';
import 'package:mobile/providers/game_provider.dart';
import 'package:mobile/providers/hub_provider.dart';
import 'package:mobile/providers/reklam_provider.dart';
import 'package:mobile/screens/game_screen.dart';
import 'package:mobile/screens/home_screen.dart';
import 'package:mobile/screens/profil_screen.dart';
import 'package:mobile/services/admob.dart';
import 'package:mobile/services/odul_deposu.dart';
import 'package:mobile/services/odullu_reklam.dart';
import 'package:mobile/services/oyun_deposu.dart';
import 'package:mobile/services/reklam_deposu.dart';
import 'package:mobile/services/reklam_kaynagi.dart';
import 'package:mobile/services/reklam_kimlikleri.dart';
import 'package:mobile/theme/tema.dart';
import 'package:mobile/widgets/paylas_dugmesi.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'home_screen_test.dart' show ekraniKapat, mevsimDisi;
import 'yardimcilar/sahte_odul.dart';
import 'yardimcilar/sahte_oyun_deposu.dart';
import 'yardimcilar/sahte_reklam.dart';

// Reklam yerleşimi (070, 071): tek izin kapısı, geçiş reklamının sıklığı ve yeri. Ödüllü teklifin kendi akışı
// odullu_reklam_test.dart'ta.

class _Bugun extends BugunNotifier {
  @override
  String build() => '2026-12-20';

  @override
  void kontrolEt() {}

  void gun(String tarih) => state = tarih;
}

class _Ortam {
  final kaynak = SahteReklamKaynagi();
  final depo = SahteReklamDeposu();
  final telefon = BellekGecisDeposu()..ilk = '2026-12-01';
  final odul = SahteOdulDeposu();
  final oyun = SahteOyunDeposu();

  late final ProviderContainer container = ProviderContainer(overrides: [
    reklamKaynagiProvider.overrideWithValue(kaynak),
    reklamDeposuProvider.overrideWithValue(depo),
    gecisDeposuProvider.overrideWithValue(telefon),
    odulDeposuProvider.overrideWithValue(odul),
    oyunDeposuProvider.overrideWithValue(oyun),
    bugunProvider.overrideWith(_Bugun.new),
    kullaniciProvider.overrideWithValue(const KullaniciBilgisi(ad: 'Celal Test')),
    bugunOynananlarProvider.overrideWith((ref) async => const {}),
    bugunkuIzgaraProvider.overrideWith((ref) async => null),
    // Kesişim'in kolayı açık: kutucuğa dokununca seçim sorulmadan oyun açılır
    bugunkuModProvider.overrideWith((ref, oyun) async => oyun == 'kesisim' ? (zorluk: 0, bitti: false) : null),
    kisSaatiProvider.overrideWithValue(mevsimDisi),
  ]);

  SahteGecis get gecis => kaynak.gecis;
  ReklamIzni get izin => container.read(reklamIzniProvider);
  GecisYoneticisi get yonetici => container.read(gecisYoneticisiProvider);

  Future<void> izinAl() => container.read(reklamIzniProvider.notifier).baslat();

  // Bir oyun biter ve bitiş ekranından ana menüye dönülür
  Future<void> oyna() async {
    await yonetici.oyunBitti('kesisim_kolay');
    yonetici.ekranKapandi();
    await Future<void>.delayed(Duration.zero);
  }
}

Future<_Ortam> _ortam([void Function(_Ortam o)? ayarla]) async {
  final o = _Ortam();
  addTearDown(o.container.dispose);
  ayarla?.call(o);
  await o.izinAl();
  return o;
}

void main() {
  group('İzin kapısı', () {
    test('ana anahtar kapalıyken onay bile sorulmaz, hiçbir reklam istenmez', () async {
      final o = await _ortam((o) => o.depo.ayar = const ReklamAyarlari());
      expect(o.kaynak.cagrilar, isEmpty);
      expect(o.izin.acik, isFalse);
      expect(o.container.read(odulluReklamProvider), isA<KapaliReklam>());
      await o.oyna();
      await o.oyna();
      expect(o.gecis.yuklemeSayisi, 0);
    });

    test('ayar okunamazsa kapalı', () async {
      final o = await _ortam((o) => o.depo.hataVerir = true);
      expect(o.kaynak.cagrilar, isEmpty);
      expect(o.izin.acik, isFalse);
    });

    test('onay durumu öğrenilmeden ödüllü ve geçiş reklamı istenmez', () async {
      final o = _Ortam();
      addTearDown(o.container.dispose);
      final form = Completer<void>();
      o.kaynak.onayBekletici = form.future;
      final izin = o.izinAl();
      await Future<void>.delayed(Duration.zero);
      expect(o.kaynak.cagrilar, ['onay']);

      await o.container.read(devamTeklifiProvider('kesisim_kolay').notifier).hazirla();
      await o.oyna();
      await o.oyna();
      expect(o.kaynak.odullu.yuklemeSayisi, 0);
      expect(o.gecis.yuklemeSayisi, 0);

      form.complete();
      await izin;
      expect(o.kaynak.cagrilar, ['onay', 'baslat:kisisel_degil']);
      await o.container.read(devamTeklifiProvider('kesisim_kolay').notifier).hazirla();
      expect(o.kaynak.odullu.yuklemeSayisi, 1);
    });

    test('onay reklam istemeye izin vermiyorsa SDK başlamaz; karar değişince başlar', () async {
      final o = await _ortam((o) => o.kaynak
        ..izin = false
        ..tercih = true);
      expect(o.kaynak.cagrilar, ['onay']);
      expect((o.izin.acik, o.izin.tercihGerekli), (false, true));

      o.kaynak.izin = true;
      expect(await o.container.read(reklamIzniProvider.notifier).tercihleriAc(), isTrue);
      expect(o.kaynak.cagrilar, ['onay', 'tercih', 'baslat:kisisel_degil']);
      expect(o.izin.acik, isTrue);
    });

    test('istek kişiselleştirilmemiş gider; sadece sunucudaki ayar açar', () async {
      expect(reklamIstegi(kisisel: false).nonPersonalizedAds, isTrue);
      expect(reklamIstegi(kisisel: true).nonPersonalizedAds, isFalse);
      final o = await _ortam((o) => o.depo.ayar = const ReklamAyarlari(anaAcik: true, kisiselAcik: true));
      expect(o.kaynak.cagrilar.last, 'baslat:kisisel');
    });

    test('gerçek reklam birimi sadece release derlemede ve kimlik varsa', () {
      expect(reklamBirimi(gercek: 'gercek', test: 'test', release: true), 'gercek');
      expect(reklamBirimi(gercek: 'gercek', test: 'test', release: false), 'test');
      expect(reklamBirimi(gercek: '', test: 'test', release: true), 'test');
      expect(gecisBirimi, testGecisBirimi);
      expect(odulluBirimi, testOdulluBirimi);
    });
  });

  group('Geçiş reklamının sıklığı', () {
    test('iki oyunda bir, günde en fazla üç, ertesi gün yeniden', () async {
      final o = await _ortam();
      final gosterimler = <int>[];
      for (var i = 0; i < 8; i++) {
        await o.oyna();
        gosterimler.add(o.gecis.gosterimSayisi);
      }
      expect(gosterimler, [0, 1, 1, 2, 2, 3, 3, 3]);
      expect(o.gecis.yuklemeSayisi, 3, reason: 'sırası gelmeyen oyunda reklam yüklenmez');

      (o.container.read(bugunProvider.notifier) as _Bugun).gun('2026-12-21');
      await o.oyna();
      await o.oyna();
      expect(o.gecis.gosterimSayisi, 4);
    });

    test('ilk açılıştan itibaren üç gün yok, dördüncü gün başlar', () async {
      final o = await _ortam((o) => o
        ..telefon.ilk = '2026-12-18'
        ..depo.ayar = const ReklamAyarlari(anaAcik: true, gecisAraligi: 1));
      await o.oyna();
      expect(o.gecis.yuklemeSayisi, 0);
      (o.container.read(bugunProvider.notifier) as _Bugun).gun('2026-12-21');
      await o.oyna();
      expect(o.gecis.gosterimSayisi, 1);
    });

    test('ilk açılış günü reklamlar kapalıyken de yazılır', () async {
      final o = await _ortam((o) => o
        ..telefon.ilk = null
        ..depo.ayar = const ReklamAyarlari());
      expect(o.telefon.ilk, '2026-12-20');
    });

    test('reklam hazır değilse gösterilmez, sayaç ilerlemez; sonraki dönüşte gösterilir', () async {
      final o = await _ortam((o) => o.gecis.yuklenir = false);
      await o.oyna();
      expect(o.telefon.sayac.oyun, 1);
      await o.oyna();
      expect(o.gecis.gosterimSayisi, 0);
      expect(o.telefon.sayac.oyun, 1);
      o.gecis.yuklenir = true;
      await o.oyna();
      expect(o.gecis.gosterimSayisi, 1);
      expect(o.telefon.sayac, (oyun: 0, gun: '2026-12-20', gunluk: 1));
    });

    test('süreli bir oyun açıkken yok', () async {
      final o = await _ortam((o) => o.depo
        ..sureliAcik = true
        ..ayar = const ReklamAyarlari(anaAcik: true, gecisAraligi: 1));
      await o.oyna();
      expect(o.gecis.yuklemeSayisi, 0);
      expect(o.gecis.gosterimSayisi, 0);
    });

    test('ödüllü reklam izlenen oyundan dönüşte yok, sayaç ilerlemez', () async {
      final o = await _ortam();
      await o.oyna();
      final teklif = devamTeklifiProvider('kesisim_kolay');
      final dinleyici = o.container.listen(teklif, (_, _) {});
      o.container.read(teklif.notifier).odulluIzlendi = true;
      await o.oyna();
      expect(o.gecis.gosterimSayisi, 0);
      expect(o.telefon.sayac.oyun, 1);
      dinleyici.close();
      await Future<void>.delayed(Duration.zero);
      await o.oyna();
      expect(o.gecis.gosterimSayisi, 1);
    });

    test('anahtar oyun sırasında kapatılırsa reklam kesilir', () async {
      final o = await _ortam();
      await o.oyna();
      o.depo.ayar = const ReklamAyarlari(anaAcik: true, gecisAcik: false);
      await o.oyna();
      o.depo.ayar = const ReklamAyarlari();
      await o.oyna();
      expect(o.gecis.yuklemeSayisi, 0);
    });

    test('karar verilmeden menüye dönülürse beklenmez, reklam sonradan çıkmaz', () async {
      final o = await _ortam((o) => o.depo.ayar = const ReklamAyarlari(anaAcik: true, gecisAraligi: 1));
      final karar = o.yonetici.oyunBitti('kesisim_kolay');
      o.yonetici.ekranKapandi();
      await karar;
      o.yonetici.ekranKapandi();
      expect(o.gecis.gosterimSayisi, 0);
    });

    test('bitiş ekranından Sıralama\'ya geçilince yok', () async {
      final o = await _ortam((o) => o.depo.ayar = const ReklamAyarlari(anaAcik: true, gecisAraligi: 1));
      final dinleyici = o.container.listen(anaSekmeProvider, (_, _) {});
      addTearDown(dinleyici.close);
      o.container.read(anaSekmeProvider.notifier).sec(AnaSekme.siralama, donem: LiderlikDonemi.gun);
      await o.oyna();
      expect(o.gecis.gosterimSayisi, 0);
    });

    test('sayaçlar telefonda saklanır, ilk açılış günü değişmez', () async {
      SharedPreferences.setMockInitialValues({});
      final depo = YerelGecisDeposu();
      expect(await depo.ilkAcilis('2026-12-20'), '2026-12-20');
      expect(await depo.ilkAcilis('2026-12-25'), '2026-12-20');
      expect(await depo.oku(), (oyun: 0, gun: null, gunluk: 0));
      await depo.yaz((oyun: 1, gun: '2026-12-25', gunluk: 2));
      expect(await YerelGecisDeposu().oku(), (oyun: 1, gun: '2026-12-25', gunluk: 2));
    });
  });

  group('Ekranlarda', () {
    Future<void> anaSayfaAc(WidgetTester tester, _Ortam o) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: o.container,
        child: MaterialApp(theme: uygulamaTemasi(), home: const HomeScreen()),
      ));
      await tester.pump();
      await tester.tap(find.text('FL KESİŞİM'));
      await tester.pumpAndSettle();
      expect(find.byType(GameScreen), findsOneWidget);
    }

    // Oyun açıkken bütün sorular cevaplanır
    Future<void> bitir(WidgetTester tester, _Ortam o) async {
      final oyun = gameProvider((oyunTipi: 'kesisim_kolay', sure: null));
      for (var i = 0; i < 5; i++) {
        await o.container.read(oyun.notifier).makeGuess(o.oyun.oneriler.first);
      }
      await tester.pumpAndSettle();
      expect(o.container.read(oyun).status, 'completed');
    }

    _Ortam herOyunda(_Ortam o) => o..depo.ayar = const ReklamAyarlari(anaAcik: true, gecisAraligi: 1);

    testWidgets('bitişte yüklenir, ekranda ve paylaşırken gösterilmez, geri dönünce gösterilir', (tester) async {
      final o = await _ortam(herOyunda);
      await anaSayfaAc(tester, o);
      expect(o.gecis.yuklemeSayisi, 0, reason: 'oyun sürerken istek yok');
      await bitir(tester, o);
      expect((o.gecis.yuklemeSayisi, o.gecis.gosterimSayisi), (1, 0));

      await tester.ensureVisible(find.byType(PaylasDugmesi));
      await tester.tap(find.byType(PaylasDugmesi));
      await tester.pump(const Duration(milliseconds: 500));
      expect(o.gecis.gosterimSayisi, 0);
      Navigator.of(tester.element(find.byType(GameScreen))).pop(); // Paylaşım sayfası kapanır
      await tester.pump(const Duration(milliseconds: 500));
      expect(o.gecis.gosterimSayisi, 0);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(o.gecis.gosterimSayisi, 1);
      await ekraniKapat(tester);
    });

    testWidgets('bitmemiş oyundan çıkınca gösterilmez', (tester) async {
      final o = await _ortam(herOyunda);
      await anaSayfaAc(tester, o);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect((o.gecis.yuklemeSayisi, o.gecis.gosterimSayisi), (0, 0));
      await ekraniKapat(tester);
    });

    testWidgets('bitmiş oyuna tekrar bakıp dönünce gösterilmez', (tester) async {
      final o = await _ortam((o) {
        herOyunda(o);
        o.oyun.kayit = {'skor': 10, 'durum': 'tamamlandi'};
      });
      await anaSayfaAc(tester, o);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect((o.gecis.yuklemeSayisi, o.gecis.gosterimSayisi), (0, 0));
      await ekraniKapat(tester);
    });

    testWidgets('Profilim: "Reklam tercihlerim" sadece gerekliyse görünür, formu açar, açılamazsa söyler', (tester) async {
      final o = await _ortam((o) => o.kaynak.tercih = true);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: o.container,
        child: MaterialApp(theme: uygulamaTemasi(), home: const ProfilScreen()),
      ));
      await tester.pump();
      expect(find.text('Kişiselleştirilmiş reklam iznini değiştir'), findsOneWidget);
      await tester.tap(find.text('Reklam tercihlerim'));
      await tester.pumpAndSettle();
      expect(o.kaynak.cagrilar.last, 'tercih');
      expect(find.byType(SnackBar), findsNothing);

      o.kaynak.formAcilir = false;
      await tester.tap(find.text('Reklam tercihlerim'));
      await tester.pump();
      expect(find.text('Reklam tercihleri açılamadı. Tekrar dene.'), findsOneWidget);
    });
  });
}
