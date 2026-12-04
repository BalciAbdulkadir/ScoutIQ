// Top 10'da son 10 listeleri, teknik direktör ve kulüp cevapları (055, Adım 6)
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/models/oyun_modu.dart';
import 'package:mobile/models/oyuncu_oneri.dart';
import 'package:mobile/models/top10.dart';
import 'package:mobile/providers/top10_provider.dart';
import 'package:mobile/screens/top10_screen.dart';
import 'package:mobile/services/oyun_deposu.dart';
import 'package:mobile/widgets/kulup_logosu.dart';

import 'yardimcilar/sahte_oyun_deposu.dart';

// Bayern'in son 10 sezonda sezonluk en golcüleri gibi: Lewandowski 1, 4 ve 7. satırda
const lewy = OyuncuOneri(id: 'lewy', isim: 'Robert Lewandowski', fotoUrl: 'https://ornek/lewy.jpg');
const muller = OyuncuOneri(id: 'muller', isim: 'Thomas Müller');
const yokOyuncu = OyuncuOneri(id: 'yok', isim: 'Listede Yok');
const lewySiralari = [1, 4, 7];
const mullerSiralari = [2, 5];

final son10Soru = {
  'sablon': 'S4',
  'baslik': "Bayern'in son 10 sezonda sezonluk en golcüleri",
  'alt_baslik': 'Bütün kulvarlar',
  'liste_turu': 'son10',
  'cevap_tipi': 'oyuncu',
  'satirlar': [
    for (var i = 1; i <= 10; i++)
      {'sira': i, 'ulke': 'Poland', 'bayrak': null, 'deger': '${40 - i} gol', 'ipucu': '${2025 - i}/${26 - i} · ${40 - i} gol'},
  ],
};

Map<int, (String, Top10Oyuncusu)> son10Listesi() => {
      for (var i = 1; i <= 10; i++)
        i: lewySiralari.contains(i)
            ? ('lewy', Top10Oyuncusu(isim: lewy.isim, fotoUrl: lewy.fotoUrl, deger: '${40 - i} gol'))
            : mullerSiralari.contains(i)
                ? ('muller', Top10Oyuncusu(isim: muller.isim, deger: '${40 - i} gol'))
                : ('o$i', Top10Oyuncusu(isim: 'Golcü $i', deger: '${40 - i} gol')),
    };

// Fenerbahçe'nin son 10 teknik direktörü gibi. Emre Belözoğlu hem oyuncu hem hoca: hoca kimliği 'emre-hoca'.
const emreHoca = OyuncuOneri(id: 'emre-hoca', isim: 'Emre Belözoğlu', fotoUrl: 'https://ornek/emre_hoca.jpg');
const fotosuzHoca = OyuncuOneri(id: 'fotosuz', isim: 'Fatih Hoca'); // fotoğrafı yok: baş harfler "FH"

final hocaSoru = {
  'sablon': 'K7',
  'baslik': "Fenerbahçe'nin son 10 teknik direktörü",
  'liste_turu': 'son10',
  'cevap_tipi': 'teknik_direktor',
  'satirlar': [
    for (var i = 1; i <= 10; i++) {'sira': i, 'ulke': null, 'bayrak': null, 'ipucu': '${2025 - i}–${2026 - i}'},
  ],
};

Map<int, (String, Top10Oyuncusu)> hocaListesi() => {
      for (var i = 1; i <= 10; i++)
        i: i == 1 || i == 6
            ? ('emre-hoca', Top10Oyuncusu(isim: emreHoca.isim, fotoUrl: emreHoca.fotoUrl))
            : i == 2
                ? ('fotosuz', const Top10Oyuncusu(isim: 'Fatih Hoca'))
                : ('h$i', Top10Oyuncusu(isim: 'Hoca $i', fotoUrl: 'https://ornek/h$i.jpg')),
    };

// Kupanın son 10 şampiyonu gibi
const galatasaray = OyuncuOneri(id: 'gs', isim: 'Galatasaray', fotoUrl: 'https://ornek/gs.png');

final kulupSoru = {
  'sablon': 'K9',
  'baslik': 'Türkiye Kupası\'nın son 10 şampiyonu',
  'liste_turu': 'son10',
  'cevap_tipi': 'kulup',
  'satirlar': [
    for (var i = 1; i <= 10; i++) {'sira': i, 'ulke': null, 'bayrak': null, 'ipucu': '${2025 - i}/${26 - i}'},
  ],
};

Map<int, (String, Top10Oyuncusu)> kulupListesi() => {
      for (var i = 1; i <= 10; i++)
        i: i == 3
            ? ('gs', Top10Oyuncusu(isim: galatasaray.isim, fotoUrl: galatasaray.fotoUrl))
            : ('k$i', Top10Oyuncusu(isim: 'Kulüp $i', fotoUrl: 'https://ornek/k$i.png')),
    };

SahteOyunDeposu son10Deposu() => SahteOyunDeposu()
  ..oyun = {'id': 'top10-s4', 'soru_verisi': son10Soru}
  ..top10Listesi = son10Listesi()
  ..oneriler = [
    lewy,
    muller,
    yokOyuncu,
    for (var i = 1; i <= 10; i++) OyuncuOneri(id: 'o$i', isim: 'Golcü $i'),
  ];

SahteOyunDeposu hocaDeposu() => SahteOyunDeposu()
  ..oyun = {'id': 'top10-k7', 'soru_verisi': hocaSoru}
  ..top10Listesi = hocaListesi()
  // Oyuncu araması Emre'yi oyuncu kimliğiyle döndürürdü; hoca listesinde bu arama kullanılmamalı
  ..oneriler = [const OyuncuOneri(id: 'emre-oyuncu', isim: 'Emre Belözoğlu')]
  ..hocaOnerileri = [
    emreHoca,
    fotosuzHoca,
    const OyuncuOneri(id: 'listede-olmayan-hoca', isim: 'Listede Olmayan Hoca'),
    for (var i = 3; i <= 10; i++) OyuncuOneri(id: 'h$i', isim: 'Hoca $i'),
  ];

SahteOyunDeposu kulupDeposu() => SahteOyunDeposu()
  ..oyun = {'id': 'top10-k9', 'soru_verisi': kulupSoru}
  ..top10Listesi = kulupListesi()
  ..kulupOnerileri = [galatasaray, const OyuncuOneri(id: 'yok-kulup', isim: 'Listede Olmayan Kulüp')];

Future<(ProviderContainer, SahteOyunDeposu)> ac(SahteOyunDeposu depo) async {
  final container = ProviderContainer(overrides: [oyunDeposuProvider.overrideWithValue(depo)]);
  addTearDown(container.dispose);
  final provider = top10Provider(const Top10Acilis());
  container.listen(provider, (_, _) {});
  for (var i = 0; i < 100 && container.read(provider).durum == Top10Durumu.yukleniyor; i++) {
    await Future<void>.delayed(Duration.zero);
  }
  return (container, depo);
}

Top10State durum(ProviderContainer c) => c.read(top10Provider(const Top10Acilis()));
Top10Notifier notifier(ProviderContainer c) => c.read(top10Provider(const Top10Acilis()).notifier);

void main() {
  group('Model', () {
    test('liste türü, cevap tipi ve satır ipucu okunur', () {
      final soru = Top10Sorusu.oku(hocaSoru)!;

      expect(soru.son10, isTrue);
      expect(soru.cevapTipi, Top10CevapTipi.teknikDirektor);
      expect(soru.satirlar.first.ipucu, '2024–2025');
    });

    test('alanları olmayan eski soru sıralama ve oyuncu sayılır', () {
      final soru = Top10Sorusu.oku({
        'baslik': 'x',
        'satirlar': [for (var i = 1; i <= 10; i++) {'sira': i}],
      })!;

      expect(soru.son10, isFalse);
      expect(soru.cevapTipi, Top10CevapTipi.oyuncu);
      expect(soru.satirlar.first.ipucu, isNull);
    });

    test('yeni tahmin cevabı birden fazla satırı ve değerlerini okur', () {
      final s = Top10TahminSonucu.fromJson({
        'dogru': true,
        'siralar': [1, 4, 7],
        'satirlar': [
          {'sira': 1, 'deger': '39 gol'},
          {'sira': 4, 'deger': '36 gol'},
          {'sira': 7, 'deger': null},
        ],
        'tekrar': false,
        'isim': 'Robert Lewandowski',
        'gorsel': 'https://ornek/lewy.jpg',
        'skor': 3,
        'kalan_can': 3,
        'bitti': false,
      });

      expect(s.siralar, [1, 4, 7]);
      expect(s.sira, 1);
      expect(s.degerler, {1: '39 gol', 4: '36 gol', 7: null});
      expect(s.oyuncuIsim, 'Robert Lewandowski');
      expect(s.fotoUrl, 'https://ornek/lewy.jpg');
    });

    test('eski top10_tahmin cevabı da okunur', () {
      final s = Top10TahminSonucu.fromJson({
        'dogru': true,
        'sira': 3,
        'deger': '30 M€',
        'tekrar': false,
        'oyuncu_isim': 'Arda Güler',
        'foto_url': null,
        'skor': 1,
        'kalan_can': 3,
        'bitti': false,
      });

      expect(s.siralar, [3]);
      expect(s.degerler, {3: '30 M€'});
      expect(s.oyuncuIsim, 'Arda Güler');
    });
  });

  group('Son 10, oyuncu', () {
    test('Lewandowski üç satırdaysa tek tahmin üçünü doldurur, skor 3 olur', () async {
      final (c, depo) = await ac(son10Deposu());

      await notifier(c).tahminEt(lewy);

      expect(durum(c).bulunanlar.keys.toSet(), {1, 4, 7});
      expect(durum(c).skor, 3);
      expect(durum(c).bulunanlar[4]?.deger, '36 gol');
      expect(durum(c).sonTahmin?.siralar, [1, 4, 7]);
      expect(durum(c).kalanCan, 3);
      expect(depo.top10TahminIstekleri.single, (Top10CevapTipi.oyuncu, 'lewy'));
    });

    test('aynı oyuncu ikinci kez tekrar sayılır, can gitmez', () async {
      final (c, _) = await ac(son10Deposu());

      await notifier(c).tahminEt(lewy);
      await notifier(c).tahminEt(lewy);

      expect(durum(c).sonTahmin?.tekrar, isTrue);
      expect(durum(c).skor, 3);
      expect(durum(c).kalanCan, 3);
    });

    test('10 satır dolunca oyun biter', () async {
      final (c, _) = await ac(son10Deposu());

      await notifier(c).tahminEt(lewy);
      await notifier(c).tahminEt(muller);
      for (final i in [3, 6, 8, 9, 10]) {
        await notifier(c).tahminEt(OyuncuOneri(id: 'o$i', isim: 'Golcü $i'));
      }

      expect(durum(c).durum, Top10Durumu.bitti);
      expect(durum(c).skor, 10);
    });

    test('yarım kalan son 10 oyunu tekrar açılınca bütün dolan satırlar gelir', () async {
      // Sunucuda tek tahmin (sira = ilk satır 1); 4 ve 7 sıralar tablosunda
      final (c, _) = await ac(son10Deposu()
        ..kayit = {'skor': 3, 'durum': 'basladi'}
        ..top10TahminListesi = [Top10Tahmini(oyuncuIsim: lewy.isim, sira: 1)]
        ..top10EkSiralar = {4, 7});

      expect(durum(c).durum, Top10Durumu.oynaniyor);
      expect(durum(c).bulunanlar.keys.toSet(), {1, 4, 7});
      expect(durum(c).skor, 3);
    });

    test('bulundu alanını göndermeyen eski sunucuda tahminlerin sırası kullanılır', () async {
      final (c, _) = await ac(SahteOyunDeposu()
        ..oyun = {'id': 'top10-1', 'soru_verisi': son10Soru}
        ..top10Listesi = son10Listesi()
        ..top10EskiSunucu = true
        ..kayit = {'skor': 1, 'durum': 'basladi'}
        ..top10TahminListesi = [Top10Tahmini(oyuncuIsim: muller.isim, sira: 2)]);

      expect(durum(c).bulunanlar.keys, [2]);
    });
  });

  group('Teknik direktör', () {
    test('arama teknik_direktor_ara ile yapılır, Emre hoca kimliğiyle eşleşir', () async {
      final (c, depo) = await ac(hocaDeposu());

      final oneriler = await notifier(c).ara('emre');
      expect(depo.top10AramaIstekleri.single, (Top10CevapTipi.teknikDirektor, 'emre'));
      expect(depo.arananlar, isEmpty); // oyuncu araması çağrılmadı
      expect(oneriler.first.id, 'emre-hoca');

      await notifier(c).tahminEt(oneriler.first);

      expect(depo.top10TahminIstekleri.single, (Top10CevapTipi.teknikDirektor, 'emre-hoca'));
      expect(durum(c).bulunanlar.keys.toSet(), {1, 6});
      expect(durum(c).bulunanlar[1]?.fotoUrl, 'https://ornek/emre_hoca.jpg');
    });

    test('aynı hoca ikinci kez can götürmez, listede olmayan hoca götürür', () async {
      final (c, _) = await ac(hocaDeposu());

      await notifier(c).tahminEt(emreHoca);
      await notifier(c).tahminEt(emreHoca);
      expect(durum(c).kalanCan, 3);

      await notifier(c).tahminEt(const OyuncuOneri(id: 'listede-olmayan-hoca', isim: 'Listede Olmayan Hoca'));
      expect(durum(c).kalanCan, 2);
    });
  });

  group('Kulüp', () {
    test('arama kulup_ara ile yapılır, tahmin kulüp kimliğiyle gider', () async {
      final (c, depo) = await ac(kulupDeposu());

      await notifier(c).ara('gala');
      await notifier(c).tahminEt(galatasaray);

      expect(depo.top10AramaIstekleri.single.$1, Top10CevapTipi.kulup);
      expect(depo.top10TahminIstekleri.single, (Top10CevapTipi.kulup, 'gs'));
      expect(durum(c).bulunanlar.keys, [3]);
    });

    test('listede olmayan kulüp can götürür', () async {
      final (c, _) = await ac(kulupDeposu());

      await notifier(c).tahminEt(const OyuncuOneri(id: 'yok-kulup', isim: 'Listede Olmayan Kulüp'));

      expect(durum(c).kalanCan, 2);
    });
  });

  group('Taşınmış eski oyun (055)', () {
    test('bitmiş eski oyun aynı skorla açılır, bulunanlar bulundu alanından gelir', () async {
      // 055'ten önce oynanmış sıralama listesi: tahminler eski biçimde (her biri tek sıra), sıralar tablosuna taşındı
      final (c, _) = await ac(SahteOyunDeposu()
        ..oyun = {
          'id': 'top10-eski',
          'soru_verisi': {
            'sablon': 'T1',
            'baslik': 'Eski liste',
            'satirlar': [for (var i = 1; i <= 10; i++) {'sira': i, 'ulke': 'Spain', 'bayrak': null}],
          },
        }
        ..kayit = {'skor': 2, 'durum': 'tamamlandi'}
        ..top10TahminListesi = [
          const Top10Tahmini(oyuncuIsim: 'Arda Güler', sira: 3),
          const Top10Tahmini(oyuncuIsim: 'Mesut Özil'),
          const Top10Tahmini(oyuncuIsim: 'Liste Oyuncusu 5', sira: 5),
        ]);

      expect(durum(c).durum, Top10Durumu.bitti);
      expect(durum(c).skor, 2);
      expect(durum(c).bulunanlar.keys.toSet(), {3, 5});
      expect(durum(c).cevaplar, hasLength(10));
      expect(durum(c).kalanCan, 2);
    });
  });

  group('Ekran', () {
    Future<SahteOyunDeposu> ekraniAc(WidgetTester tester, SahteOyunDeposu depo) async {
      await tester.pumpWidget(ProviderScope(
        key: UniqueKey(), // Aynı testte başka bir depoyla yeniden açılabilsin
        overrides: [oyunDeposuProvider.overrideWithValue(depo)],
        child: const MaterialApp(home: Top10Screen()),
      ));
      await tester.pumpAndSettle();
      return depo;
    }

    // Sayfanın kendi listesi (yazma alanının içindeki kaydırıcı değil)
    Future<void> kaydir(WidgetTester tester, Finder hedef, double adim) =>
        tester.scrollUntilVisible(hedef, adim, scrollable: find.byType(Scrollable).first);

    Future<void> yazVeGonder(WidgetTester tester, String metin, String secilen) async {
      await kaydir(tester, find.byType(TextField), 200);
      await tester.enterText(find.byType(TextField), metin);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      await tester.tap(find.text(secilen).last);
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'GÖNDER'));
      await tester.pump();
    }

    Future<String?> yerTutucu(WidgetTester tester) async {
      await kaydir(tester, find.byType(TextField), 200);
      return tester.widget<TextField>(find.byType(TextField)).decoration?.hintText;
    }

    testWidgets('arama kutusunun yer tutucusu cevap tipine göre değişir', (tester) async {
      await ekraniAc(tester, son10Deposu());
      expect(await yerTutucu(tester), 'Oyuncu ara…');

      await ekraniAc(tester, hocaDeposu());
      expect(await yerTutucu(tester), 'Teknik direktör ara…');

      await ekraniAc(tester, kulupDeposu());
      expect(await yerTutucu(tester), 'Kulüp ara…');
    });

    testWidgets('son 10 satırında sezon ipucu solda görünür, değer ayrıca yazılmaz', (tester) async {
      await ekraniAc(tester, son10Deposu());

      expect(find.text('2024/25 · 39 gol'), findsOneWidget);
      expect(find.text('39 gol'), findsNothing);
    });

    testWidgets('tek tahmin üç satırı aynı anda doldurur ve "3 satır!" yazar', (tester) async {
      await ekraniAc(tester, son10Deposu());

      await yazVeGonder(tester, 'lew', 'Robert Lewandowski');
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.textContaining('3 satır!'), findsOneWidget);
      expect(find.textContaining('1., 4. ve 7. sıra'), findsOneWidget);
      await tester.pumpAndSettle();
      await kaydir(tester, find.text('3/10'), -200);
      expect(find.text('Robert Lewandowski'), findsNWidgets(3));
      expect(find.text('3/10'), findsOneWidget);
    });

    testWidgets('fotoğrafsız hoca arama listesinde baş harf yuvarlağıyla görünür', (tester) async {
      await ekraniAc(tester, hocaDeposu());

      await kaydir(tester, find.byType(TextField), 200);
      await tester.enterText(find.byType(TextField), 'fa');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();

      expect(find.text('Fatih Hoca'), findsOneWidget);
      expect(find.text('FH'), findsOneWidget);
    });

    testWidgets('bitişte bulunamayan fotoğrafsız hoca baş harf yuvarlağıyla gösterilir', (tester) async {
      await ekraniAc(tester, hocaDeposu()
        ..kayit = {'skor': 2, 'durum': 'tamamlandi'}
        ..top10TahminListesi = [Top10Tahmini(oyuncuIsim: emreHoca.isim, sira: 1)]
        ..top10EkSiralar = {6});

      expect(find.text('2/10'), findsOneWidget);
      expect(find.text('satır'), findsOneWidget);
      await kaydir(tester, find.text('Fatih Hoca'), 200);
      expect(find.text('FH'), findsOneWidget);
      expect(find.textContaining('Bulamadığın teknik direktörler'), findsOneWidget);
    });

    testWidgets('kulüp listesinde bulunan kulübün logosu görünür', (tester) async {
      await ekraniAc(tester, kulupDeposu());

      await yazVeGonder(tester, 'gala', 'Galatasaray');
      await tester.pumpAndSettle();

      await kaydir(tester, find.text('1/10'), -200);
      final logolar = tester.widgetList<KulupLogosu>(find.byType(KulupLogosu)).map((l) => l.logoUrl);
      expect(logolar, contains('https://ornek/gs.png'));
    });

    testWidgets('taşınmış eski oyunun bitiş ekranı aynı skorla açılır', (tester) async {
      await ekraniAc(tester, SahteOyunDeposu()
        ..oyun = {
          'id': 'top10-eski',
          'soru_verisi': {
            'sablon': 'T1',
            'baslik': 'Eski liste',
            'satirlar': [for (var i = 1; i <= 10; i++) {'sira': i, 'ulke': 'Spain', 'bayrak': null}],
          },
        }
        ..kayit = {'skor': 1, 'durum': 'tamamlandi'}
        ..top10TahminListesi = [const Top10Tahmini(oyuncuIsim: 'Arda Güler', sira: 3)]);

      expect(find.text('1/10'), findsOneWidget);
      expect(find.text('oyuncu'), findsOneWidget);
      expect(find.text('Arda Güler'), findsOneWidget);
      expect(find.textContaining('Bulamadığın oyuncular'), findsOneWidget);
    });

    testWidgets('küçük ekranda son 10 satırları taşmaz', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await ekraniAc(tester, son10Deposu()
        ..kayit = {'skor': 3, 'durum': 'tamamlandi'}
        ..top10TahminListesi = [Top10Tahmini(oyuncuIsim: lewy.isim, sira: 1)]
        ..top10EkSiralar = {4, 7});

      expect(tester.takeException(), isNull);
    });
  });

  test('kurallarda son 10 ve hoca / kulüp cevapları örnekle anlatılır', () {
    final kurallar = oyunModlari.firstWhere((m) => m.tip == 'top10').onizleme!.kurallar.join(' ');

    expect(kurallar, contains('kronolojik'));
    expect(kurallar, contains('tek tahmin hepsini doldurur'));
    expect(kurallar, contains('teknik direktör ya da kulüp'));
  });
}
