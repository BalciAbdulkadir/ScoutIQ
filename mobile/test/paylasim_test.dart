import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/dil/dil.dart';
import 'package:mobile/models/kariyer.dart';
import 'package:mobile/models/top10.dart';
import 'package:mobile/providers/hub_provider.dart';
import 'package:mobile/screens/game_screen.dart';
import 'package:mobile/screens/top10_screen.dart';
import 'package:mobile/services/analitik.dart';
import 'package:mobile/services/kart_paylasimi.dart';
import 'package:mobile/services/oyun_deposu.dart';
import 'package:mobile/services/paylasim.dart';

import 'top10_test.dart' show top10Deposu;
import 'yardimcilar/sahte_analitik.dart';
import 'yardimcilar/sahte_kart_paylasici.dart';
import 'yardimcilar/sahte_oyun_deposu.dart';

class SahtePaylasici implements Paylasici {
  final List<String> paylasilanlar = [];

  @override
  Future<void> paylas(String metin) async => paylasilanlar.add(metin);
}

const _sonSatir = 'Futbolu bildiğini mi düşünüyorsun? Kanıtla 👉 $playStoreLinki';

void main() {
  group('Metinler', () {
    test('başlık: zorluk ve süre varsa yazar, yoksa yazmaz', () {
      expect(paylasimBasligi(oyunAdi: 'FL Izgara', zorluk: 'zor', sure: 60), 'FootyLore · FL Izgara · Zor · 60 sn');
      expect(paylasimBasligi(oyunAdi: 'FL Bingo', sure: 90), 'FootyLore · FL Bingo · 90 sn');
      expect(paylasimBasligi(oyunAdi: 'FL Top 10'), 'FootyLore · FL Top 10');
      expect(paylasimBasligi(oyunAdi: 'FL Kesişim', zorluk: 'kolay', sure: null), 'FootyLore · FL Kesişim · Kolay');
    });

    test('Izgara: 3x3 kare, skor son satırda, seri ve Play linki', () {
      final metin = izgaraPaylasimi(doluHucreler: {0, 1, 3, 4, 5, 7, 8}, zorluk: 'zor', sure: 60, seri: 6);

      expect(metin, 'FootyLore · FL Izgara · Zor · 60 sn\n'
          '🟩🟩⬛\n'
          '🟩🟩🟩\n'
          '⬛🟩🟩   7/9\n'
          '🔥 6 gün seri\n'
          'Futbolu bildiğini mi düşünüyorsun? Kanıtla 👉 $playStoreLinki');
    });

    test('Izgara: nadirlik varsa kutuların altında yazar', () {
      final metin = izgaraPaylasimi(doluHucreler: {0, 1, 3, 4, 5, 7, 8}, zorluk: 'zor', sure: 60, seri: 6, puan: 120, nadirlik: 143);
      expect(metin, 'FootyLore · FL Izgara · Zor · 60 sn\n'
          '🟩🟩⬛\n'
          '🟩🟩🟩\n'
          '⬛🟩🟩   7/9\n'
          '💎 Nadirlik 143\n'
          '⭐ 120 puan\n'
          '🔥 6 gün seri\n'
          'Futbolu bildiğini mi düşünüyorsun? Kanıtla 👉 $playStoreLinki');
    });

    test('Izgara: nadirlik yoksa satır yazmaz', () {
      expect(izgaraPaylasimi(doluHucreler: {4}, seri: 1), isNot(contains('💎')));
    });

    test('Kesişim: 5 soru için doğru/yanlış sırası; süre dolunca cevaplanmayanlar boş', () {
      expect(kesisimPaylasimi(sonuclar: [true, false, true, true, false], zorluk: 'orta').split('\n')[1],
          '🟩🟥🟩🟩🟥   3/5');
      expect(kesisimPaylasimi(sonuclar: [true, true], zorluk: 'zor', sure: 30).split('\n')[1], '🟩🟩⬛⬛⬛   2/5');
    });

    test('Kariyer: 🟩 ipucusuz doğru, 🟨 ipuçlu doğru, 🟥 yanlış, ⬛ cevaplanmadı; diğer oyunlarda 🟨 yok', () {
      final metin = kariyerPaylasimi(
        sonuclar: [KariyerNoktasi.ipuclu, KariyerNoktasi.dogru, KariyerNoktasi.yanlis],
        zorluk: 'zor',
        sure: 40,
      );
      expect(metin.split('\n'), ['FootyLore · FL Kariyer · Zor · 40 sn', '🟨🟩🟥⬛⬛   2/5', _sonSatir]);
      expect(kesisimPaylasimi(sonuclar: [true, true, false]), isNot(contains('🟨')));
      expect(bonservisPaylasimi(sonuclar: [true, true, false]), isNot(contains('🟨')));
    });

    test('Bonservis: 5 tahmin için doğru/yanlış sırası', () {
      final metin = bonservisPaylasimi(sonuclar: [false, true, true, true, true], zorluk: 'kolay', sure: 90);

      expect(metin.split('\n'), ['FootyLore · FL Bonservis · Kolay · 90 sn', '🟥🟩🟩🟩🟩   4/5', _sonSatir]);
    });

    test('Bingo: 4x3 kart, zorluk yazmaz', () {
      final metin = bingoPaylasimi(doluKutular: {0, 1, 2, 3, 5, 6, 8, 9, 11}, sure: null);

      expect(metin.split('\n'), [
        'FootyLore · FL Bingo',
        '🟩🟩🟩',
        '🟩⬛🟩',
        '🟩⬛🟩',
        '🟩⬛🟩   9/12',
        _sonSatir,
      ]);
    });

    test('Top 10: 10 satır bulundu/bulunamadı, skor ve kalan canlar', () {
      final metin = top10Paylasimi(bulunanSiralar: {1, 2, 4, 6, 7, 9, 10}, kalanCan: 1, seri: 3);

      expect(metin.split('\n'), [
        'FootyLore · FL Top 10',
        '🟩🟩⬛🟩⬛',
        '🟩🟩⬛🟩🟩   7/10',
        '❤️🤍🤍',
        '🔥 3 gün seri',
        _sonSatir,
      ]);
    });

    test('seri yoksa seri satırı yazmaz', () {
      expect(top10Paylasimi(bulunanSiralar: {}, kalanCan: 3, seri: 0), isNot(contains('seri')));
      expect(izgaraPaylasimi(doluHucreler: {}, seri: null), isNot(contains('🔥')));
    });

    test('İngilizce: biçim aynı, etiketler ve çağrı cümlesi İngilizce', () {
      seciliDil = 'en';
      addTearDown(() => seciliDil = 'tr');

      expect(
        izgaraPaylasimi(doluHucreler: {0, 1, 3, 4, 5, 7, 8}, zorluk: 'zor', sure: 60, seri: 6, puan: 1200, nadirlik: 143),
        'FootyLore · FL Grid · Hard · 60s\n'
        '🟩🟩⬛\n'
        '🟩🟩🟩\n'
        '⬛🟩🟩   7/9\n'
        '💎 Rarity 143\n'
        '⭐ 1,200 points\n'
        '🔥 6-day streak\n'
        'Think you know football? Prove it 👉 $playStoreLinki',
      );
      expect(kesisimPaylasimi(sonuclar: [true], zorluk: 'kolay'), startsWith('FootyLore · FL Crossover · Easy\n'));
      expect(bonservisPaylasimi(sonuclar: [true], zorluk: 'orta'), startsWith('FootyLore · FL Transfer Fee · Medium\n'));
      expect(bingoPaylasimi(doluKutular: {}), startsWith('FootyLore · FL Bingo\n'));
      expect(top10Paylasimi(bulunanSiralar: {}, kalanCan: 3), startsWith('FootyLore · FL Top 10\n'));
    });
  });

  group('Düğme', () {
    testWidgets('Top 10 bitince "Sonucu paylaş" kartı ve metni paylaşır, analitiğe sonuc_paylasildi gider', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      final paylasici = SahtePaylasici();
      final kartPaylasici = SahteKartPaylasici();
      final analitik = SahteAnalitik();

      await tester.pumpWidget(ProviderScope(
        overrides: [
          oyunDeposuProvider.overrideWithValue(top10Deposu()
            ..kayit = {'skor': 1, 'durum': 'tamamlandi'}
            ..top10TahminListesi = [const Top10Tahmini(oyuncuIsim: 'Arda Güler', sira: 3)]),
          paylasiciProvider.overrideWithValue(paylasici),
          kartPaylasiciProvider.overrideWithValue(kartPaylasici),
          analitikProvider.overrideWithValue(analitik),
          seriProvider.overrideWith((ref) async => 4),
        ],
        child: const MaterialApp(home: Top10Screen()),
      ));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('Sonucu paylaş'), 300);
      await tester.tap(find.text('Sonucu paylaş'));
      await tester.pumpAndSettle();
      // Paylaşım alt sayfası: resim ve metin "Paylaş"la telefonun paylaşım penceresine gider
      await tester.tap(find.text('Paylaş'));
      await tester.pumpAndSettle();

      final paylasilan = kartPaylasici.paylasilanlar.single;
      expect(paylasilan.yol, endsWith('_hikaye.png'));
      expect(paylasilan.metin, startsWith('FootyLore · FL Top 10\n⬛⬛🟩⬛⬛'));
      expect(paylasilan.metin, contains('🔥 4 gün seri'));
      expect(paylasilan.metin, isNot(contains('Arda')));
      expect(paylasici.paylasilanlar, isEmpty);
      expect(analitik.son('sonuc_paylasildi'), {'oyun_tipi': 'top10', 'hedef': 'hikaye'});
    });

    testWidgets('bugün oynanmış Kesişim açılınca da paylaşılabilir', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      final paylasici = SahtePaylasici();
      final kartPaylasici = SahteKartPaylasici();

      await tester.pumpWidget(ProviderScope(
        overrides: [
          oyunDeposuProvider.overrideWithValue(SahteOyunDeposu()
            ..kayit = {'skor': 4, 'durum': 'tamamlandi'}
            ..ilerleme = [
              {'dogru': true},
              {'dogru': false},
              {'dogru': true},
              {'dogru': false},
              {'dogru': false},
            ]),
          paylasiciProvider.overrideWithValue(paylasici),
          kartPaylasiciProvider.overrideWithValue(kartPaylasici),
          seriProvider.overrideWith((ref) async => 0),
        ],
        child: const MaterialApp(home: GameScreen(oyunTipi: 'kesisim_zor')),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Bugünkünü oynadın'), findsOneWidget);
      await tester.tap(find.text('Sonucu paylaş'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Paylaş'));
      await tester.pumpAndSettle();

      expect(kartPaylasici.paylasilanlar.single.metin.split('\n').take(2),
          ['FootyLore · FL Kesişim · Zor', '🟩🟥🟩🟥🟥   2/5']);
    });
  });
}
