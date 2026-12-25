import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/models/izgara.dart';
import 'package:mobile/models/oyuncu_oneri.dart';
import 'package:mobile/providers/izgara_provider.dart';
import 'package:mobile/screens/izgara_screen.dart';
import 'package:mobile/services/oyun_deposu.dart';

import 'yardimcilar/sahte_oyun_deposu.dart';

const dogruOyuncu = OyuncuOneri(id: 'o-1', isim: 'Arda Güler');
const yanlisOyuncu = OyuncuOneri(id: 'o-2', isim: 'Mesut Özil');

Map<String, dynamic> kulup(String isim) => {'tip': 'kulup', 'id': 'k-$isim', 'tm_id': '1', 'isim': isim, 'logo': null};
Map<String, dynamic> milli(String tmId, String isim) =>
    {'tip': 'milli', 'tm_id': tmId, 'isim': isim, 'logo': 'https://flagcdn.com/w160/es.png'};

// Satırlar: Galatasaray, Real Madrid, Fenerbahçe; sütunlar: Türkiye, Fransa, Juventus
final ornekTahta = {
  'satirlar': [kulup('Galatasaray'), kulup('Real Madrid'), kulup('Fenerbahçe')],
  'sutunlar': [milli('3381', 'Türkiye'), milli('3377', 'Fransa'), kulup('Juventus')],
  'cevap_sayilari': [5, 4, 6, 3, 8, 4, 7, 3, 5],
};

// Orta/Zor'un yeni başlık türleriyle bir tahta (kulüp başlıkları satırda, kulüp dışılar aynı eksende)
Map<String, dynamic> yeniBaslik(String tip, String tmId, String isim, String aciklama, [String? logo]) =>
    {'tip': tip, 'id': null, 'tm_id': tmId, 'isim': isim, 'logo': logo, 'aciklama': aciklama};

final yeniBasliklarTahtasi = {
  'satirlar': [
    {...kulup('Galatasaray'), 'aciklama': 'kulübünde oynadı'},
    {...kulup('Real Madrid'), 'aciklama': 'kulübünde oynadı'},
    yeniBaslik('transfer', 'transfer_80m', '80 M€ üstü transfer', 'bedelle transfer oldu'),
  ],
  'sutunlar': [
    yeniBaslik('lig', 'GB1', 'Premier Lig', 'liginde oynadı'),
    yeniBaslik('kita', 'Afrika', 'Afrika', 'uyruklu'),
    yeniBaslik('basari', 'sampiyonlar_ligi', 'Şampiyonlar Ligi', 'kazandı'),
  ],
  'cevap_sayilari': [5, 4, 6, 3, 8, 4, 7, 3, 5],
};

SahteOyunDeposu izgaraDeposu([void Function(SahteOyunDeposu)? ayarla]) {
  final depo = SahteOyunDeposu()..oyun = {'id': 'izgara-1', 'soru_verisi': ornekTahta};
  ayarla?.call(depo);
  return depo;
}

// Testin açtığı tahta: kolay, varsayılan olarak süresiz
IzgaraAcilisi acilis = (zorluk: IzgaraZorlugu.kolay, sure: null);

Future<(ProviderContainer, SahteOyunDeposu)> tahtayiAc([void Function(SahteOyunDeposu)? ayarla, int? sure]) async {
  final depo = izgaraDeposu(ayarla);
  final container = ProviderContainer(overrides: [oyunDeposuProvider.overrideWithValue(depo)]);
  addTearDown(container.dispose);

  acilis = (zorluk: IzgaraZorlugu.kolay, sure: sure);
  final provider = izgaraProvider(acilis);
  container.listen(provider, (_, _) {});
  for (var i = 0; i < 100 && container.read(provider).durum == IzgaraDurumu.yukleniyor; i++) {
    await Future<void>.delayed(Duration.zero);
  }
  return (container, depo);
}

IzgaraState durum(ProviderContainer c) => c.read(izgaraProvider(acilis));
IzgaraNotifier notifier(ProviderContainer c) => c.read(izgaraProvider(acilis).notifier);

void main() {
  group('Tahta verisi', () {
    test('satır ve sütun başlıkları okunur, hücre numarası satır * 3 + sütun', () {
      final tahta = IzgaraTahtasi.oku(ornekTahta)!;

      expect(tahta.satiri(5).isim, 'Real Madrid');
      expect(tahta.sutunu(5).isim, 'Juventus');
    });

    test('milli takımlar bayrakla (federasyon arması değil), kulüpler kendi logosuyla gösterilir', () {
      final tahta = IzgaraTahtasi.oku(ornekTahta)!;

      expect(tahta.sutunlar[1].tip, IzgaraBaslikTipi.milli);
      expect(tahta.sutunlar[1].logoUrl, 'https://flagcdn.com/w160/es.png');
      expect(tahta.satirlar[0].tip, IzgaraBaslikTipi.kulup);
      expect(tahta.satirlar[0].logoUrl, isNull);
    });

    test('yeni başlık türleri ve açıklama okunur, tanınmayan tip kulüp gibi gösterilir', () {
      final tahta = IzgaraTahtasi.oku(yeniBasliklarTahtasi)!;

      expect(tahta.sutunlar.map((b) => b.tip), [IzgaraBaslikTipi.lig, IzgaraBaslikTipi.kita, IzgaraBaslikTipi.basari]);
      expect(tahta.satirlar[2].tip, IzgaraBaslikTipi.transfer);
      expect(tahta.sutunlar[1].aciklama, 'uyruklu');
      expect(tahta.sutunlar[1].logoUrl, isNull);

      final bilinmeyen = IzgaraBasligi.fromJson({'tip': 'yeni_bir_tur', 'isim': 'Gizemli'});
      expect(bilinmeyen.tip, IzgaraBaslikTipi.kulup);
      expect(bilinmeyen.isim, 'Gizemli');
      // Eski tahtalarda açıklama yok
      expect(IzgaraTahtasi.oku(ornekTahta)!.satirlar[0].aciklama, isNull);
    });

    test('bozuk tahta okunmaz', () {
      expect(IzgaraTahtasi.oku(null), isNull);
      expect(IzgaraTahtasi.oku([1, 2, 3]), isNull);
      expect(IzgaraTahtasi.oku({'satirlar': [], 'sutunlar': []}), isNull);
    });
  });

  group('Oyunun açılması', () {
    test('tahta açılır ve kayıt "basladi" olarak atılır', () async {
      final (c, depo) = await tahtayiAc();

      expect(durum(c).durum, IzgaraDurumu.oynaniyor);
      expect(durum(c).tahminSayisi, 0);
      expect(depo.kayitAcSayisi, 1);
    });

    test('yarıda bırakılan tahta önceki tahminlerle kaldığı yerden devam eder', () async {
      final (c, depo) = await tahtayiAc((d) {
        d.kayit = {'skor': 1, 'durum': 'basladi'};
        d.izgaraTahminListesi = const [
          IzgaraTahmini(sira: 1, oyuncuIsim: 'Arda Güler', hucre: 4),
          IzgaraTahmini(sira: 2, oyuncuIsim: 'Mesut Özil'),
        ];
      });

      expect(durum(c).durum, IzgaraDurumu.oynaniyor);
      expect(durum(c).hucreler.keys, [4]);
      expect(durum(c).tahminSayisi, 2);
      expect(depo.kayitAcSayisi, 0);
    });

    test('bitmiş tahta tekrar oynanmaz, örnek cevaplarla gösterilir', () async {
      final (c, depo) = await tahtayiAc((d) {
        d.kayit = {'skor': 1, 'durum': 'tamamlandi'};
        d.izgaraTahminListesi = const [IzgaraTahmini(sira: 1, oyuncuIsim: 'Arda Güler', hucre: 4)];
      });

      expect(durum(c).durum, IzgaraDurumu.bitti);
      expect(durum(c).skor, 1);
      expect(durum(c).ornekCevaplar, hasLength(9));
      expect(depo.kayitAcSayisi, 0);
    });

    test('günün tahtası yoksa oyun açılmaz ve kayıt atılmaz', () async {
      final (c, depo) = await tahtayiAc((d) => d.oyun = null);

      expect(durum(c).durum, IzgaraDurumu.oyunYok);
      expect(depo.kayitAcSayisi, 0);
    });

    test('bugün başka zorlukta Izgara oynandıysa tahta açılmaz', () async {
      final (c, _) = await tahtayiAc((d) => d.baskaModOynandi = true);

      expect(durum(c).durum, IzgaraDurumu.hata);
      expect(durum(c).hataMesaji, baskaIzgaraMesaji);
    });
  });

  group('Tahminler', () {
    test('doğru oyuncu sunucunun söylediği hücreye yerleşir', () async {
      final (c, _) = await tahtayiAc();

      await notifier(c).tahminEt(dogruOyuncu);

      expect(durum(c).hucreler[4]?.isim, 'Arda Güler');
      expect(durum(c).skor, 1);
      expect(durum(c).tahminSayisi, 1);
      expect(durum(c).sonTahmin?.dogru, isTrue);
    });

    test('yanlış tahmin sayılır, hücre dolmaz', () async {
      final (c, _) = await tahtayiAc();

      await notifier(c).tahminEt(yanlisOyuncu);

      expect(durum(c).hucreler, isEmpty);
      expect(durum(c).tahminSayisi, 1);
      expect(durum(c).sonTahmin?.dogru, isFalse);
    });

    test('aynı oyuncu tekrar yazılırsa tahmin sayılmaz', () async {
      final (c, _) = await tahtayiAc();

      await notifier(c).tahminEt(dogruOyuncu);
      await notifier(c).tahminEt(dogruOyuncu);

      expect(durum(c).tahminSayisi, 1);
      expect(durum(c).sonTahmin?.tekrar, isTrue);
    });

    test('tahmin hakkı sınırı yok: dokuzdan fazla yanlış tahminde oyun sürer', () async {
      final (c, _) = await tahtayiAc((d) {
        d.oneriler = [for (var i = 0; i < 12; i++) OyuncuOneri(id: 'y-$i', isim: 'Yanlış $i')];
      });

      for (var i = 0; i < 12; i++) {
        await notifier(c).tahminEt(OyuncuOneri(id: 'y-$i', isim: 'Yanlış $i'));
      }

      expect(durum(c).durum, IzgaraDurumu.oynaniyor);
      expect(durum(c).tahminSayisi, 12);
    });

    test('dokuz kutu dolunca oyun biter', () async {
      final (c, _) = await tahtayiAc((d) {
        d.oneriler = [for (var i = 0; i < 9; i++) OyuncuOneri(id: 'd-$i', isim: 'Doğru $i')];
        d.izgaraHucreleri = {for (var i = 0; i < 9; i++) 'd-$i': i};
      });

      for (var i = 0; i < 9; i++) {
        await notifier(c).tahminEt(OyuncuOneri(id: 'd-$i', isim: 'Doğru $i'));
      }

      expect(durum(c).durum, IzgaraDurumu.bitti);
      expect(durum(c).skor, 9);
    });

    test('tahmin gönderilemezse hata döner, tahmin sayılmaz', () async {
      final (c, _) = await tahtayiAc((d) => d.izgaraTahminHataVerir = true);

      final hata = await notifier(c).tahminEt(dogruOyuncu);

      expect(hata, contains('gönderilemedi'));
      expect(durum(c).tahminSayisi, 0);
      expect(durum(c).gonderiliyor, isFalse);
    });

    test('pes edince oyun o anki skorla biter', () async {
      final (c, depo) = await tahtayiAc();
      await notifier(c).tahminEt(dogruOyuncu);

      await notifier(c).pesEt();

      expect(depo.izgaraPesSayisi, 1);
      expect(durum(c).durum, IzgaraDurumu.bitti);
      expect(durum(c).skor, 1);
      expect(depo.kayit, {'skor': 1, 'durum': 'tamamlandi'});
    });
  });

  group('Süre', () {
    test('süresiz tahtada sayaç yoktur', () async {
      final (c, depo) = await tahtayiAc();

      expect(durum(c).bitisZamani, isNull);
      expect(depo.izgaraSureToplam, isNull);
    });

    test('yeni tahtada seçilen süre sunucuda başlatılır', () async {
      final (c, depo) = await tahtayiAc(null, 60);

      expect(depo.acilisIstekleri, [(oyunTipi: 'izgara_kolay', sure: 60, cansiz: false)]);
      expect(depo.izgaraSureToplam, 60);
      expect(durum(c).sureSaniye, 60);
      final kalan = durum(c).bitisZamani!.difference(DateTime.now()).inSeconds;
      expect(kalan, inInclusiveRange(58, 60));
    });

    test('yarım kalan tahtada yeni süre gönderilmez, sunucudaki kalan süreyle devam edilir', () async {
      final (c, depo) = await tahtayiAc((d) {
        d.kayit = {'skor': 0, 'durum': 'basladi'};
        d.izgaraSureToplam = 90;
        d.izgaraSureKalan = 25;
      }, 30);

      // Seçilen 30 sn yok sayılır, saat sıfırlanmaz
      expect(depo.izgaraSureToplam, 90);
      expect(durum(c).sureSaniye, 90);
      final kalan = durum(c).bitisZamani!.difference(DateTime.now()).inSeconds;
      expect(kalan, inInclusiveRange(23, 25));
    });

    test('uygulama kapalıyken süre dolduysa tahtayı sunucu açılışta kapatır', () async {
      final (c, depo) = await tahtayiAc((d) {
        d.kayit = {'skor': 2, 'durum': 'basladi'};
        d.izgaraSureToplam = 30;
        d.izgaraSureKalan = 0;
      });

      expect(durum(c).durum, IzgaraDurumu.bitti);
      expect(durum(c).sureDoldu, isTrue);
      expect(depo.kayit!['durum'], 'tamamlandi');
      expect(depo.izgaraPesSayisi, 0);
    });

    test('sayaç sıfırlanınca oyun o anki skorla biter', () async {
      final (c, depo) = await tahtayiAc(null, 30);
      await notifier(c).tahminEt(dogruOyuncu);

      await notifier(c).sureDoldu();

      expect(durum(c).durum, IzgaraDurumu.bitti);
      expect(durum(c).sureDoldu, isTrue);
      expect(durum(c).skor, 1);
      expect(depo.izgaraPesSayisi, 1);
    });

    test('süre dolduktan sonra gelen tahmini sunucu reddederse oyun biter', () async {
      final (c, depo) = await tahtayiAc(null, 30);
      depo.izgaraSuresiDoldu = true;

      await notifier(c).tahminEt(dogruOyuncu);

      expect(durum(c).durum, IzgaraDurumu.bitti);
      expect(durum(c).sureDoldu, isTrue);
      expect(durum(c).hucreler, isEmpty);
    });
  });

  group('Kutu seçimi', () {
    // Arda Güler 1. ve 4. kutulara uyuyor
    void ikiKutu(SahteOyunDeposu d) => d.izgaraCokluHucreler = {'o-1': [4, 1]};

    test('birden fazla kutuya uyan oyuncuda kutu sorulur, tahmin sayılmaz', () async {
      final (c, depo) = await tahtayiAc(ikiKutu);

      await notifier(c).tahminEt(dogruOyuncu);

      expect(durum(c).kutuSecimi?.hucreler, {1, 4});
      expect(durum(c).kutuSecimi?.oyuncu.isim, 'Arda Güler');
      expect(durum(c).tahminSayisi, 0);
      expect(durum(c).hucreler, isEmpty);
      expect(depo.izgaraTahminListesi, isEmpty);
      expect(depo.izgaraGonderilenler.single, ('o-1', null));
    });

    test('seçilen kutuya yerleşir, tahmin bir kez sayılır', () async {
      final (c, depo) = await tahtayiAc(ikiKutu);

      await notifier(c).tahminEt(dogruOyuncu);
      await notifier(c).kutuSec(1);

      expect(durum(c).hucreler[1]?.isim, 'Arda Güler');
      expect(durum(c).hucreler.containsKey(4), isFalse);
      expect(durum(c).skor, 1);
      expect(durum(c).tahminSayisi, 1);
      expect(durum(c).kutuSecimi, isNull);
      expect(depo.izgaraGonderilenler.last, ('o-1', 1));
    });

    test('vurgulanmayan kutuya dokunmak bir şey yapmaz', () async {
      final (c, depo) = await tahtayiAc(ikiKutu);

      await notifier(c).tahminEt(dogruOyuncu);
      await notifier(c).kutuSec(7);

      expect(durum(c).hucreler, isEmpty);
      expect(durum(c).kutuSecimi?.hucreler, {1, 4});
      expect(depo.izgaraGonderilenler, hasLength(1));
    });

    test('vazgeçince oyuncu yerleşmez, tahmin sayılmaz', () async {
      final (c, depo) = await tahtayiAc(ikiKutu);

      await notifier(c).tahminEt(dogruOyuncu);
      notifier(c).kutuSecimindenVazgec();

      expect(durum(c).kutuSecimi, isNull);
      expect(durum(c).hucreler, isEmpty);
      expect(durum(c).tahminSayisi, 0);
      expect(depo.izgaraTahminListesi, isEmpty);
    });

    test('uyduğu kutulardan biri doluysa kalan tek kutuya kendiliğinden yerleşir', () async {
      final (c, _) = await tahtayiAc((d) {
        ikiKutu(d);
        d.izgaraTahminListesi = [const IzgaraTahmini(sira: 1, oyuncuIsim: 'Başka Oyuncu', hucre: 4)];
      });

      await notifier(c).tahminEt(dogruOyuncu);

      expect(durum(c).kutuSecimi, isNull);
      expect(durum(c).hucreler[1]?.isim, 'Arda Güler');
      expect(durum(c).skor, 2);
    });

    test('pes edince kutu seçimi temizlenir', () async {
      final (c, _) = await tahtayiAc(ikiKutu);

      await notifier(c).tahminEt(dogruOyuncu);
      await notifier(c).pesEt();

      expect(durum(c).durum, IzgaraDurumu.bitti);
      expect(durum(c).kutuSecimi, isNull);
    });
  });

  group('Yanlış tahmin cezası (060)', () {
    test('süreli tahtada yanlış tahmin sayacı sunucunun kalan süresine çeker, "−2 sn" sayısı artar', () async {
      final (c, _) = await tahtayiAc((d) => d.izgaraCezaVar = true, 60);
      final once = durum(c).bitisZamani!;

      await notifier(c).tahminEt(yanlisOyuncu);

      expect(durum(c).cezaSayisi, 1);
      expect(durum(c).sonTahmin!.kalan, 58);
      expect(once.difference(durum(c).bitisZamani!).inMilliseconds, greaterThan(1500));
      expect(durum(c).durum, IzgaraDurumu.oynaniyor);
    });

    test('doğru tahmin ve aynı oyuncuyu tekrar yazmak ceza değildir', () async {
      final (c, _) = await tahtayiAc((d) => d.izgaraCezaVar = true, 60);

      await notifier(c).tahminEt(dogruOyuncu);
      await notifier(c).tahminEt(dogruOyuncu);

      expect(durum(c).cezaSayisi, 0);
      expect(durum(c).sonTahmin!.kalan, 60);
    });

    test('eski sunucu (kalan dönmez): sayaç yerelde düşmez, ceza işareti çıkmaz', () async {
      final (c, _) = await tahtayiAc(null, 60);
      final once = durum(c).bitisZamani!;

      await notifier(c).tahminEt(yanlisOyuncu);

      expect(durum(c).cezaSayisi, 0);
      expect(durum(c).bitisZamani, once);
    });

    test('süresiz tahtada ceza yoktur', () async {
      final (c, _) = await tahtayiAc((d) => d.izgaraCezaVar = true);

      await notifier(c).tahminEt(yanlisOyuncu);

      expect(durum(c).cezaSayisi, 0);
      expect(durum(c).bitisZamani, isNull);
      expect(durum(c).sonTahmin!.kalan, isNull);
    });

    test('ceza süreyi bitirirse oyun o anki skorla biter', () async {
      final (c, depo) = await tahtayiAc((d) => d.izgaraCezaVar = true, 60);
      depo.izgaraSureKalan = 2; // Sunucuda 2 saniye kaldı

      await notifier(c).tahminEt(yanlisOyuncu);

      expect(durum(c).durum, IzgaraDurumu.bitti);
      expect(durum(c).sureDoldu, isTrue);
      expect(durum(c).skor, 0);
    });
  });

  group('Ekran', () {
    Future<SahteOyunDeposu> ekraniAc(WidgetTester tester, [void Function(SahteOyunDeposu)? ayarla, int? sure]) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);

      final depo = izgaraDeposu(ayarla);
      await tester.pumpWidget(ProviderScope(
        overrides: [oyunDeposuProvider.overrideWithValue(depo)],
        child: MaterialApp(home: IzgaraScreen(zorluk: IzgaraZorlugu.orta, sure: sure)),
      ));
      // Sayaç sürekli güncellendiği için süreli tahtada pumpAndSettle bitmez
      if (sure == null) {
        await tester.pumpAndSettle();
      } else {
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }
      return depo;
    }

    testWidgets('süreli tahtada geri sayım gösterilir', (tester) async {
      await ekraniAc(tester, null, 60);

      expect(find.byIcon(Icons.timer_outlined), findsOneWidget);
      expect(find.textContaining(RegExp(r'^(1:00|0:5\d)$')), findsOneWidget);
      // Sayacın zamanlayıcısı test bitmeden kapansın
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('süresiz tahtada geri sayım yoktur', (tester) async {
      await ekraniAc(tester);

      expect(find.byIcon(Icons.timer_outlined), findsNothing);
    });

    testWidgets('süre dolan tahtanın bitiş ekranında "Süre doldu" yazar', (tester) async {
      await ekraniAc(tester, (d) {
        d.kayit = {'skor': 0, 'durum': 'basladi'};
        d.izgaraSureToplam = 30;
        d.izgaraSureKalan = 0;
      });

      expect(find.text('SÜRE DOLDU'), findsOneWidget);
      expect(find.text('Ana menüye dön'), findsOneWidget);
    });

    testWidgets('başlıklar, ilerleme ve zorluk gösterilir', (tester) async {
      await ekraniAc(tester);

      expect(find.text('ORTA'), findsOneWidget);
      expect(find.text('Galatasaray'), findsOneWidget);
      expect(find.text('Fransa'), findsOneWidget);
      expect(find.text('0 tahmin'), findsOneWidget);
      // Milli takım arması yüklenemezse bayrak ikonu çıkar
      expect(find.byIcon(Icons.flag_rounded), findsWidgets);
    });

    for (final (ad, boyut, oran) in [('geniş', const Size(1080, 2400), 2.625), ('küçük', const Size(720, 1520), 2.0)]) {
      testWidgets('yeni başlık türleri simge ve açıklamayla, taşmadan gösterilir ($ad ekran)', (tester) async {
        tester.view.physicalSize = boyut;
        tester.view.devicePixelRatio = oran;
        addTearDown(tester.view.reset);

        final depo = izgaraDeposu((d) => d.oyun = {'id': 'izgara-1', 'soru_verisi': yeniBasliklarTahtasi});
        await tester.pumpWidget(ProviderScope(
          overrides: [oyunDeposuProvider.overrideWithValue(depo)],
          child: const MaterialApp(home: IzgaraScreen(zorluk: IzgaraZorlugu.orta, sure: null)),
        ));
        await tester.pumpAndSettle();

        expect(find.text('Premier Lig'), findsOneWidget);
        expect(find.text('uyruklu'), findsOneWidget);
        expect(find.text('kazandı'), findsOneWidget);
        expect(find.text('kulübünde oynadı'), findsNWidgets(2));
        // Logosu olmayan kıta, başarı ve transferde türün simgesi
        expect(find.byIcon(Icons.public_rounded), findsOneWidget);
        expect(find.byIcon(Icons.emoji_events_rounded), findsOneWidget);
        expect(find.byIcon(Icons.euro_rounded), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('uzun ekranda kutular dikine uzar, 360x640 ekranda kare kalır', (tester) async {
      Size kutu() => tester.getSize(find
          .descendant(of: find.byType(IzgaraTahtasiGorunumu), matching: find.byType(AnimatedContainer))
          .first);

      await ekraniAc(tester);
      expect(kutu().height / kutu().width, moreOrLessEquals(1.3, epsilon: 0.01));

      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3;
      await tester.pumpAndSettle();
      expect(kutu().height, moreOrLessEquals(kutu().width));
    });

    testWidgets('klavye açılınca kutuların boyu değişmez', (tester) async {
      await ekraniAc(tester);
      Future<Size> kutu({required bool klavye}) async {
        tester.view.physicalSize = const Size(360, 840);
        tester.view.devicePixelRatio = 1;
        // Android'de klavye açılınca alt boşluk (padding) sıfırlanır, viewPadding kalır
        tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 48);
        tester.view.padding = FakeViewPadding(top: 24, bottom: klavye ? 0 : 48);
        tester.view.viewInsets = FakeViewPadding(bottom: klavye ? 300 : 0);
        await tester.pumpAndSettle();
        return tester.getSize(find
            .descendant(of: find.byType(IzgaraTahtasiGorunumu), matching: find.byType(AnimatedContainer))
            .first);
      }

      final kapali = await kutu(klavye: false);
      expect(kapali.height / kapali.width, inExclusiveRange(1.0, 1.3));
      expect(await kutu(klavye: true), kapali);
    });

    testWidgets('listeden seçilen doğru oyuncu tahtaya yerleşir', (tester) async {
      await ekraniAc(tester);

      await tester.enterText(find.byType(TextField), 'ar');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      await tester.tap(find.text('Arda Güler'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'GÖNDER'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(find.text('1 tahmin'), findsOneWidget);
      expect(find.text('1/9 kutu'), findsOneWidget);
      // Sonuç satırında ve tahtadaki kutuda
      expect(find.text('Arda Güler'), findsOneWidget);
      expect(find.textContaining('Real Madrid × Fransa'), findsOneWidget);
    });

    testWidgets('birden fazla kutuya uyan oyuncuda iki "+" görünür, birine dokununca oraya yerleşir', (tester) async {
      await ekraniAc(tester, (d) => d.izgaraCokluHucreler = {'o-1': [4, 1]});

      await tester.enterText(find.byType(TextField), 'ar');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      await tester.tap(find.text('Arda Güler'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'GÖNDER'));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.add_rounded), findsNWidgets(2));
      expect(find.textContaining('birden fazla kutuya uyuyor'), findsOneWidget);
      expect(find.text('0 tahmin'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.add_rounded).first);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.add_rounded), findsNothing);
      expect(find.text('1 tahmin'), findsOneWidget);
      expect(find.text('1/9 kutu'), findsOneWidget);
      // İlk "+" 1. kutudadır (Galatasaray × Fransa)
      expect(find.textContaining('Galatasaray × Fransa'), findsOneWidget);
    });

    testWidgets('kutu seçiminde "Vazgeç" vurguyu kaldırır', (tester) async {
      await ekraniAc(tester, (d) => d.izgaraCokluHucreler = {'o-1': [4, 1]});

      await tester.enterText(find.byType(TextField), 'ar');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      await tester.tap(find.text('Arda Güler'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'GÖNDER'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(TextButton, 'Vazgeç'));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.add_rounded), findsNothing);
      expect(find.text('0 tahmin'), findsOneWidget);
    });

    testWidgets('tahtaya konmuş oyuncu listede soluk durur ve seçilemez', (tester) async {
      await ekraniAc(tester);

      await tester.enterText(find.byType(TextField), 'ar');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      await tester.tap(find.text('Arda Güler'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'GÖNDER'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'ar');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();

      expect(find.text('TAHTADA'), findsOneWidget);
      await tester.tap(find.text('TAHTADA'));
      await tester.pump();
      // Seçim olmadı: yazma alanı duruyor, Gönder çıkmadı
      expect(find.byType(TextField), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'GÖNDER'), findsNothing);
    });

    testWidgets('pes etmek onay ister', (tester) async {
      final depo = await ekraniAc(tester);

      await tester.tap(find.text('Pes et'));
      await tester.pumpAndSettle();
      expect(find.text('Pes etmek istiyor musun?'), findsOneWidget);

      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect(depo.izgaraPesSayisi, 0);
      expect(find.text('0 tahmin'), findsOneWidget);
    });

    testWidgets('bitmiş tahtada boş kutular örnek cevaplarla gösterilir', (tester) async {
      await ekraniAc(tester, (d) {
        d.kayit = {'skor': 1, 'durum': 'tamamlandi'};
        d.izgaraTahminListesi = const [IzgaraTahmini(sira: 1, oyuncuIsim: 'Arda Güler', hucre: 4)];
      });

      expect(find.text('1/9'), findsOneWidget);
      expect(find.text('Arda Güler'), findsOneWidget);
      expect(find.text('Örnek Oyuncu 0'), findsOneWidget);
      // Bulunamayan kutulardaki örnek cevaplar da fotoğrafıyla gösterilir: 1 dolu + 8 örnek
      final fotograflar = tester.widgetList<Image>(find.byType(Image)).where((i) {
        final kaynak = i.image is ResizeImage ? (i.image as ResizeImage).imageProvider : i.image;
        return kaynak is NetworkImage && kaynak.url.startsWith('https://foto.test/');
      });
      expect(fotograflar, hasLength(8));
      expect(find.text('Ana menüye dön'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });
  });
}
