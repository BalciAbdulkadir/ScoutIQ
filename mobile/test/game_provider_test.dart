import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/models/oyuncu_oneri.dart';
import 'package:mobile/providers/game_provider.dart';
import 'package:mobile/services/gunluk_oyun.dart' show baskaZorlukMesaji;
import 'package:mobile/services/oyun_deposu.dart';

import 'yardimcilar/sahte_oyun_deposu.dart';

// Testler Kesişim'in orta zorluğunu oynar
const testOyunTipi = 'kesisim_orta';

const dogruOyuncu = OyuncuOneri(id: 'o-1', isim: 'Arda Güler');
const yanlisOyuncu = OyuncuOneri(id: 'o-2', isim: 'Mesut Özil');

// Testteki oyunun seçilen süresi (saniye); null: süresiz. oyunuBaslat ayarlar.
int? testSuresi;

// Sahte depoyla bir ProviderContainer kurar ve oyunun yüklenmesini bekler
Future<(ProviderContainer, SahteOyunDeposu)> oyunuBaslat([void Function(SahteOyunDeposu)? ayarla, int? sure]) async {
  testSuresi = sure;
  final depo = SahteOyunDeposu();
  ayarla?.call(depo);

  final container = ProviderContainer(overrides: [oyunDeposuProvider.overrideWithValue(depo)]);
  addTearDown(container.dispose);

  // autoDispose provider test boyunca canlı kalsın
  container.listen(gameProvider((oyunTipi: testOyunTipi, sure: testSuresi)), (_, _) {});
  await yuklenmesiniBekle(container);
  return (container, depo);
}

Future<void> yuklenmesiniBekle(ProviderContainer container) async {
  for (var i = 0; i < 100 && container.read(gameProvider((oyunTipi: testOyunTipi, sure: testSuresi))).status == 'loading'; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

GameNotifier notifier(ProviderContainer c) => c.read(gameProvider((oyunTipi: testOyunTipi, sure: testSuresi)).notifier);
GameState durum(ProviderContainer c) => c.read(gameProvider((oyunTipi: testOyunTipi, sure: testSuresi)));

void main() {
  group('Oyunun açılması', () {
    test('günün oyunu varsa oyun başlar ve kayıt "basladi" olarak açılır', () async {
      final (c, depo) = await oyunuBaslat();

      expect(durum(c).status, 'playing');
      expect(depo.kayitAcSayisi, 1);
      expect(depo.kayit, {'skor': 0, 'durum': 'basladi'});
    });

    test('sorular tek tek gelir: başta sadece ilk soru, toplam soru sayısı ayrı', () async {
      final (c, _) = await oyunuBaslat();

      expect(durum(c).questions, hasLength(1));
      expect(durum(c).questions[0]['kulup_a'], 'Kulüp A0');
      expect(durum(c).soruSayisi, 5);
    });

    test('sıradaki soru cevabın içinde gelir', () async {
      final (c, depo) = await oyunuBaslat();

      await notifier(c).makeGuess(yanlisOyuncu);

      expect(durum(c).questions, hasLength(2));
      expect(durum(c).questions[1]['kulup_a'], 'Kulüp A1');
      expect(durum(c).currentIndex, 1);
      expect(depo.acilisIstekleri, hasLength(1)); // Ayrı bir istek atılmaz
    });

    test('seçilen zorluğun günlük oyunu açılır', () async {
      final (_, depo) = await oyunuBaslat();

      expect(depo.istenenOyunTipleri, [testOyunTipi]);
      expect(depo.acilanKayitTipleri, [testOyunTipi]);
    });

    test('kayıt, süre ve soru tek çağrıyla açılır', () async {
      final (_, depo) = await oyunuBaslat(null, 60);

      expect(depo.acilisIstekleri, [(oyunTipi: testOyunTipi, sure: 60, cansiz: false)]);
    });

    test('bugün başka bir zorluk oynandıysa oyun açılmaz, nedeni söylenir', () async {
      final (c, _) = await oyunuBaslat((d) => d.baskaModOynandi = true);

      expect(durum(c).status, 'error');
      expect(durum(c).hataMesaji, baskaZorlukMesaji);
    });

    test('günün oyunu yoksa "no_game" gösterilir ve kayıt açılmaz (hak yanmaz)', () async {
      final (c, depo) = await oyunuBaslat((d) => d.oyun = null);

      expect(durum(c).status, 'no_game');
      expect(depo.kayitAcSayisi, 0);
    });

    test('tarih sunucudan alınır', () async {
      final (c, _) = await oyunuBaslat((d) => d.tarih = '2030-01-15');

      expect(durum(c).tarih, '2030-01-15');
    });

    test('oturum yoksa hata mesajı gösterilir', () async {
      final (c, depo) = await oyunuBaslat((d) => d.kullaniciId = null);

      expect(durum(c).status, 'error');
      expect(durum(c).hataMesaji, contains('Oturum'));
      expect(depo.kayitAcSayisi, 0);
    });

    test('oyun yüklenemezse "oyun bulunamadı" değil, bağlantı hatası gösterilir', () async {
      final (c, _) = await oyunuBaslat((d) => d.oyunYuklemeHataVerir = true);

      expect(durum(c).status, 'error');
      expect(durum(c).hataMesaji, contains('İnternet'));
    });
  });

  group('Kulüp logoları', () {
    test('logosu olmayan eski sorularda logolar kulüp kimliğinden tamamlanır', () async {
      final (c, depo) = await oyunuBaslat((d) {
        // İlk soru cevaplanmış: iki soru birden gelir
        d.kayit = {'skor': 0, 'durum': 'basladi'};
        d.ilerleme = [
          {'dogru': false, 'cevap': 'Mesut Özil'},
        ];
        d.oyun = {
          'id': 'oyun-1',
          'soru_verisi': [
            {'kulup_a': 'Galatasaray', 'kulup_b': 'Juventus', 'kulup_a_id': 'k-gs', 'kulup_b_id': 'k-juve'},
            {'kulup_a': 'Fenerbahçe', 'kulup_b': 'Ajax', 'kulup_a_id': 'k-fb', 'kulup_b_id': 'k-ajax', 'kulup_a_logo': 'fb.png'},
          ],
        };
        d.logolar = {'k-gs': 'gs.png', 'k-juve': 'juve.png', 'k-ajax': 'ajax.png', 'k-fb': 'baska.png'};
      });
      // Logolar oyun açıldıktan sonra gelir
      await Future<void>.delayed(Duration.zero);

      final sorular = durum(c).questions.cast<Map<String, dynamic>>();
      expect(sorular[0]['kulup_a_logo'], 'gs.png');
      expect(sorular[0]['kulup_b_logo'], 'juve.png');
      expect(sorular[1]['kulup_a_logo'], 'fb.png'); // Soruda olan logo değişmez
      expect(sorular[1]['kulup_b_logo'], 'ajax.png');
      expect(depo.logoIstekSayisi, 1);
    });

    test('sorularda logo varsa kulüpler tekrar sorgulanmaz', () async {
      final (_, depo) = await oyunuBaslat((d) {
        d.oyun = {
          'id': 'oyun-1',
          'soru_verisi': [
            {'kulup_a': 'A', 'kulup_b': 'B', 'kulup_a_id': 'a', 'kulup_b_id': 'b', 'kulup_a_logo': 'a.png', 'kulup_b_logo': 'b.png'},
          ],
        };
      });
      await Future<void>.delayed(Duration.zero);

      expect(depo.logoIstekSayisi, 0);
    });
  });

  group('Günde tek atış', () {
    test('bugün bitirilmiş oyun tekrar açılmaz, skor gösterilir', () async {
      final (c, depo) = await oyunuBaslat((d) => d.kayit = {'skor': 6, 'durum': 'tamamlandi'});

      expect(durum(c).status, 'already_played');
      expect(durum(c).score, 6);
      expect(depo.kayitAcSayisi, 0);
    });

    test('yarıda bırakılan oyun kapanmaz, kaldığı sorudan skoruyla devam eder', () async {
      final (c, depo) = await oyunuBaslat((d) {
        d.kayit = {'skor': 2, 'durum': 'basladi'};
        d.ilerleme = [
          {'dogru': true, 'cevap': 'Arda Güler'},
          {'dogru': false, 'cevap': 'Mesut Özil'},
        ];
      });

      expect(durum(c).status, 'playing');
      expect(durum(c).currentIndex, 2);
      expect(durum(c).score, 2);
      expect(durum(c).sonuclar, [true, false]);
      expect(durum(c).cevaplar, ['Arda Güler', 'Mesut Özil']);
      expect(depo.kayit!['durum'], 'basladi');
      expect(depo.kayitAcSayisi, 0);
    });

    test('devam eden oyunda ilerleme önceki cevaplarla birlikte yazılır', () async {
      final (c, depo) = await oyunuBaslat((d) {
        d.kayit = {'skor': 2, 'durum': 'basladi'};
        d.ilerleme = [
          {'dogru': true, 'cevap': 'Arda Güler'},
        ];
      });

      await notifier(c).makeGuess(yanlisOyuncu);

      expect(depo.ilerleme, [
        {'dogru': true, 'cevap': 'Arda Güler'},
        {'dogru': false, 'cevap': 'Mesut Özil'},
      ]);
      expect(durum(c).currentIndex, 2);
    });

  });

  group('Cevap kontrolü', () {
    test('doğru cevap +2 puan verir ve skor kayda yazılır', () async {
      final (c, depo) = await oyunuBaslat();

      final hata = await notifier(c).makeGuess(dogruOyuncu);

      expect(hata, isNull);
      expect(durum(c).score, 2);
      expect(durum(c).currentIndex, 1);
      expect(durum(c).lastGuessStatus, 'correct');
      expect(depo.yazilanSkorlar.single, (skor: 2, bitti: false));
    });

    test('yanlış cevap puan vermez ama sonraki soruya geçer', () async {
      final (c, depo) = await oyunuBaslat();

      await notifier(c).makeGuess(yanlisOyuncu);

      expect(durum(c).score, 0);
      expect(durum(c).currentIndex, 1);
      expect(durum(c).lastGuessStatus, 'wrong');
      expect(depo.yazilanSkorlar.single, (skor: 0, bitti: false));
    });

    test('son soruda oyun tamamlanır ve kayıt kilitlenir', () async {
      final (c, depo) = await oyunuBaslat();

      for (var i = 0; i < 5; i++) {
        await notifier(c).makeGuess(i.isEven ? dogruOyuncu : yanlisOyuncu);
      }

      expect(durum(c).status, 'completed');
      expect(durum(c).score, 6);
      expect(durum(c).sonuclar, [true, false, true, false, true]);
      expect(durum(c).cevaplar, ['Arda Güler', 'Mesut Özil', 'Arda Güler', 'Mesut Özil', 'Arda Güler']);
      expect(depo.kayit, {'skor': 6, 'durum': 'tamamlandi'});
      expect(depo.yazilanSkorlar.last, (skor: 6, bitti: true));
    });

    test('skor sunucudan gelir, uygulama kendisi hesaplamaz', () async {
      final (c, depo) = await oyunuBaslat((d) => d.kayit = {'skor': 0, 'durum': 'basladi'});
      // Sunucudaki skor uygulamanın bildiğinden farklı (ör. başka cihazda yazılmış): sunucununki geçerli
      depo.kayit = {'skor': 4, 'durum': 'basladi'};

      await notifier(c).makeGuess(dogruOyuncu);

      expect(durum(c).score, 6);
    });

    test('süre sunucuda dolduysa cevap sayılmaz, oyun o anki skorla biter', () async {
      final (c, depo) = await oyunuBaslat();
      await notifier(c).makeGuess(dogruOyuncu);
      depo.oyunSureKalan = 0;

      await notifier(c).makeGuess(dogruOyuncu);

      expect(durum(c).status, 'completed');
      expect(durum(c).sureDoldu, isTrue);
      expect(durum(c).score, 2);
      expect(durum(c).sonuclar, [true]);
      expect(depo.kayit?['durum'], 'tamamlandi');
    });

    test('kayıt başka yerde kapatıldıysa oyun "bugün oynandı" olur', () async {
      final (c, depo) = await oyunuBaslat();
      depo.kayit = {'skor': 2, 'durum': 'tamamlandi'};

      final hata = await notifier(c).makeGuess(dogruOyuncu);

      expect(hata, isNull);
      expect(durum(c).status, 'already_played');
    });

    test('cevap gönderilemezse hata döner, soru ilerlemez ve tekrar denenebilir', () async {
      final (c, depo) = await oyunuBaslat((d) => d.cevapKontrolHataVerir = true);

      final hata = await notifier(c).makeGuess(dogruOyuncu);

      expect(hata, contains('gönderilemedi'));
      expect(durum(c).currentIndex, 0);
      expect(durum(c).gonderiliyor, isFalse);

      depo.cevapKontrolHataVerir = false;
      await notifier(c).makeGuess(dogruOyuncu);
      expect(durum(c).currentIndex, 1);
    });

    test('kayıt başka yerden kapatıldıysa oyun kilitlenir', () async {
      final (c, depo) = await oyunuBaslat();
      depo.kayit = {'skor': 0, 'durum': 'tamamlandi'};

      await notifier(c).makeGuess(dogruOyuncu);

      expect(durum(c).status, 'already_played');
    });
  });

  group('Oyun sonu doğru cevaplar', () {
    test('oyun bitince yanlış cevap varsa örnek doğru cevaplar getirilir', () async {
      final (c, depo) = await oyunuBaslat();

      for (var i = 0; i < 5; i++) {
        await notifier(c).makeGuess(i == 1 ? yanlisOyuncu : dogruOyuncu);
      }

      expect(depo.ornekCevaplarSayisi, 1);
      expect(durum(c).ornekCevaplar[1], 'Doğru Oyuncu 1');
    });

    test('oyun sürerken doğru cevaplar istenmez', () async {
      final (c, depo) = await oyunuBaslat();

      await notifier(c).makeGuess(yanlisOyuncu);
      await notifier(c).makeGuess(yanlisOyuncu);

      expect(depo.ornekCevaplarSayisi, 0);
      expect(durum(c).ornekCevaplar, isEmpty);
    });

    test('hepsi doğruysa doğru cevaplar istenmez', () async {
      final (c, depo) = await oyunuBaslat();

      for (var i = 0; i < 5; i++) {
        await notifier(c).makeGuess(dogruOyuncu);
      }

      expect(depo.ornekCevaplarSayisi, 0);
    });

    test('doğru cevaplar getirilemezse oyun yine düzgün biter', () async {
      final (c, _) = await oyunuBaslat((d) => d.ornekCevaplarHataVerir = true);

      String? sonHata;
      for (var i = 0; i < 5; i++) {
        sonHata = await notifier(c).makeGuess(yanlisOyuncu);
      }

      expect(sonHata, isNull);
      expect(durum(c).status, 'completed');
      expect(durum(c).ornekCevaplar, isEmpty);
    });
  });

  group('Bilmiyorum', () {
    test('soru boş geçilir: skor artmaz, sıradaki soru gelir', () async {
      final (c, depo) = await oyunuBaslat();
      await notifier(c).makeGuess(dogruOyuncu);

      final hata = await notifier(c).gec();

      expect(hata, isNull);
      expect(depo.kesisimCevapIstekleri, ['o-1', null]);
      expect(durum(c).score, 2);
      expect(durum(c).sonuclar, [true, false]);
      expect(durum(c).cevaplar, ['Arda Güler', null]);
      expect(durum(c).currentIndex, 2);
      expect(durum(c).questions[2]['kulup_a'], 'Kulüp A2');
      expect(durum(c).gonderiliyor, isFalse);
    });

    test('sınır yok: bütün sorular geçilebilir, son soruda oyun biter ve örnek cevaplar gelir', () async {
      final (c, depo) = await oyunuBaslat();

      for (var i = 0; i < 5; i++) {
        await notifier(c).gec();
      }

      expect(durum(c).status, 'completed');
      expect(durum(c).score, 0);
      expect(depo.kayit, {'skor': 0, 'durum': 'tamamlandi'});
      expect(durum(c).ornekCevaplar, hasLength(5));

      await notifier(c).gec();
      expect(depo.cevapKontrolSayisi, 5);
    });

    test('cevap gönderilirken çalışmaz', () async {
      final (c, depo) = await oyunuBaslat((d) => d.cevapKontrolBekletici = Completer<void>());

      final cevap = notifier(c).makeGuess(dogruOyuncu);
      await notifier(c).gec();
      depo.cevapKontrolBekletici!.complete();
      await cevap;

      expect(depo.kesisimCevapIstekleri, ['o-1']);
      expect(durum(c).currentIndex, 1);
    });

    test('süre dolmuşsa sunucuya gitmez', () async {
      final (c, depo) = await oyunuBaslat(null, 1);
      await Future<void>.delayed(durum(c).bitisZamani!.difference(DateTime.now()) + const Duration(milliseconds: 20));

      expect(await notifier(c).gec(), isNull);

      expect(depo.cevapKontrolSayisi, 0);
      expect(durum(c).sonuclar, isEmpty);
    });

    test('gönderilemezse mesaj döner, soru yerinde kalır ve tekrar denenebilir', () async {
      final (c, depo) = await oyunuBaslat((d) => d.cevapKontrolHataVerir = true);

      expect(await notifier(c).gec(), contains('İnternet'));
      expect(durum(c).currentIndex, 0);
      expect(durum(c).cevaplar, isEmpty);

      depo.cevapKontrolHataVerir = false;
      expect(await notifier(c).gec(), isNull);
      expect(durum(c).currentIndex, 1);
    });

    test('yarım kalan oyun açılınca geçilen soru tanınır, ismi olmayan eski cevap "—" kalır', () async {
      final (c, _) = await oyunuBaslat((d) {
        d.kayit = {'skor': 0, 'durum': 'basladi'};
        d.ilerleme = [
          {'dogru': false, 'cevap': null, 'gecildi': true},
          {'dogru': false, 'cevap': null},
        ];
      });

      expect(durum(c).cevaplar, [null, '—']);
      expect(durum(c).currentIndex, 2);
    });
  });

  group('Çift gönderim', () {
    test('cevap kontrol edilirken ikinci gönderim yok sayılır', () async {
      final (c, depo) = await oyunuBaslat((d) => d.cevapKontrolBekletici = Completer<void>());

      final ilk = notifier(c).makeGuess(dogruOyuncu);
      expect(durum(c).gonderiliyor, isTrue);
      final ikinci = notifier(c).makeGuess(dogruOyuncu);

      depo.cevapKontrolBekletici!.complete();
      await Future.wait([ilk, ikinci]);

      expect(depo.cevapKontrolSayisi, 1);
      expect(durum(c).score, 2);
      expect(durum(c).currentIndex, 1);
    });

    test('son soruda çift gönderim skoru iki kez yazmaz', () async {
      final (c, depo) = await oyunuBaslat();
      for (var i = 0; i < 4; i++) {
        await notifier(c).makeGuess(dogruOyuncu);
      }

      depo.cevapKontrolBekletici = Completer<void>();
      final ilk = notifier(c).makeGuess(dogruOyuncu);
      final ikinci = notifier(c).makeGuess(dogruOyuncu);
      depo.cevapKontrolBekletici!.complete();
      await Future.wait([ilk, ikinci]);

      expect(depo.cevapKontrolSayisi, 5);
      expect(depo.yazilanSkorlar.where((s) => s.bitti), hasLength(1));
      expect(durum(c).score, 10);
    });

    test('oyun bittikten sonra gelen gönderim yok sayılır', () async {
      final (c, depo) = await oyunuBaslat();
      for (var i = 0; i < 5; i++) {
        await notifier(c).makeGuess(dogruOyuncu);
      }

      await notifier(c).makeGuess(dogruOyuncu);

      expect(depo.cevapKontrolSayisi, 5);
      expect(durum(c).gonderiliyor, isTrue);
    });
  });

  group('Süre', () {
    test('süresiz oyunda sayaç yoktur', () async {
      final (c, _) = await oyunuBaslat();

      expect(durum(c).bitisZamani, isNull);
    });

    test('süre seçildiyse sunucuda başlatılır ve sayaç kurulur', () async {
      final once = DateTime.now();
      final (c, depo) = await oyunuBaslat(null, 30);

      expect(depo.oyunSureToplam, 30);
      final kalan = durum(c).bitisZamani!.difference(once).inSeconds;
      expect(kalan, inInclusiveRange(29, 30));
    });

    test('yarım kalan süreli oyun sunucudaki kalan süreyle açılır, süre yeniden başlatılmaz', () async {
      final once = DateTime.now();
      final (c, depo) = await oyunuBaslat((d) {
        d.kayit = {'skor': 2, 'durum': 'basladi'};
        d.ilerleme = [
          {'dogru': true, 'cevap': 'Arda Güler'},
        ];
        d.oyunSureToplam = 60;
        d.oyunSureKalan = 25;
      }, 30);

      // Yeni seçilen süre yok sayılır, saat sıfırlanmaz
      expect(depo.oyunSureToplam, 60);
      expect(durum(c).status, 'playing');
      expect(durum(c).currentIndex, 1);
      expect(durum(c).bitisZamani!.difference(once).inSeconds, inInclusiveRange(24, 25));
    });

    test('oyun kapalıyken süre dolduysa oyun o anki skorla kapanır ve sonuç gösterilir', () async {
      final (c, depo) = await oyunuBaslat((d) {
        d.kayit = {'skor': 2, 'durum': 'basladi'};
        d.ilerleme = [
          {'dogru': true, 'cevap': 'Arda Güler'},
        ];
        d.oyunSureToplam = 30;
        d.oyunSureKalan = 0;
      });

      expect(durum(c).status, 'completed');
      expect(durum(c).sureDoldu, isTrue);
      expect(durum(c).score, 2);
      expect(depo.kayit, {'skor': 2, 'durum': 'tamamlandi'});
      // Sunucu kaydı kapattığı için bütün sorular gelir, özette cevaplanmayanlar da görünür
      expect(durum(c).questions, hasLength(5));
    });

    test('süre dolunca oyun o anki skorla biter, kayıt kilitlenir ve cevaplanmayanların doğru cevabı gelir', () async {
      final (c, depo) = await oyunuBaslat(null, 30);
      await notifier(c).makeGuess(dogruOyuncu);

      await notifier(c).sureDoldu();

      expect(durum(c).status, 'completed');
      expect(durum(c).sureDoldu, isTrue);
      expect(durum(c).score, 2);
      expect(depo.kayit, {'skor': 2, 'durum': 'tamamlandi'});
      expect(durum(c).ornekCevaplar, isNotEmpty);
      // Gelmemiş sorular oyun bitince gelir (bitiş özeti için)
      expect(durum(c).questions, hasLength(5));
    });

    test('bitiş özetinin soruları oyun id\'siyle gelir, oyun yeniden açılmaz', () async {
      final (c, depo) = await oyunuBaslat(null, 30);

      await notifier(c).sureDoldu();

      expect(depo.bitmisOyunIstekleri, ['oyun-1']);
      expect(depo.acilisIstekleri, hasLength(1));
    });

    test('gece yarısı: süre 00.00\'dan sonra dolarsa özet dünün sorularıyla gelir, yeni günün oyunu açılmaz', () async {
      final (c, depo) = await oyunuBaslat(null, 30);
      await notifier(c).makeGuess(dogruOyuncu);
      depo.geceYarisiGecti();

      await notifier(c).sureDoldu();

      expect(durum(c).status, 'completed');
      expect(durum(c).questions, hasLength(5));
      expect(durum(c).questions[4]['kulup_a'], 'Kulüp A4');
      // Yeni günün oyununa kayıt açılmadı: kullanıcı yeni günde o zorluğa kilitlenmez
      expect(depo.acilisIstekleri, hasLength(1));
      expect(depo.kayitAcSayisi, 1);
    });

    test('bitmiş oyunun soruları alınamazsa özet gelen sorularla gösterilir', () async {
      final (c, depo) = await oyunuBaslat(null, 30);
      depo.bitmisOyunHataVerir = true;

      await notifier(c).sureDoldu();

      expect(durum(c).status, 'completed');
      expect(durum(c).questions, hasLength(1));
      expect(depo.acilisIstekleri, hasLength(1));
    });

    test('cevap gönderilirken süre dolarsa bildirim yok sayılır, cevap işlenir', () async {
      final (c, depo) = await oyunuBaslat(null, 30);
      depo.skorYazBekletici = Completer<void>();

      final cevap = notifier(c).makeGuess(dogruOyuncu);
      await Future<void>.delayed(Duration.zero);
      await notifier(c).sureDoldu();
      expect(durum(c).status, 'playing');

      depo.skorYazBekletici!.complete();
      await cevap;
      expect(durum(c).score, 2);

      // Sayaç sıfırda kaldıkça tekrar çağırır: bu sefer oyun biter
      await notifier(c).sureDoldu();
      expect(durum(c).status, 'completed');
      expect(depo.kayit, {'skor': 2, 'durum': 'tamamlandi'});
    });

    test('bağlantı yoksa da oyun bitmiş gösterilir', () async {
      final (c, depo) = await oyunuBaslat(null, 30);
      depo.skorYazHataVerir = true;

      await notifier(c).sureDoldu();

      expect(durum(c).status, 'completed');
      expect(durum(c).sureDoldu, isTrue);
    });
  });
}
