import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/models/oyun_modu.dart';
import 'package:mobile/widgets/oyun_karti.dart';
import 'package:mobile/widgets/tebesir.dart';

final kesisim = oyunModlari.firstWhere((m) => m.tip == 'kesisim');
final bonservis = oyunModlari.firstWhere((m) => m.tip == 'bonservis');
final izgara = oyunModlari.firstWhere((m) => m.tip == 'izgara');

Future<void> kartiGoster(WidgetTester tester, OyunModu mod, int? skor,
    {String? zorluk, bool devam = false, int? puan, int seri = 0}) {
  return tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: OyunKarti(
        mod: mod,
        bugunkuSkor: skor,
        bugunkuPuan: puan,
        seri: seri,
        oynananZorluk: zorluk,
        devamEdiyor: devam,
        onTap: () {},
      ),
    ),
  ));
}

void main() {
  // 13 Aralık 2026 kararı: her oyunun görünen adı "FL " önekiyle başlar. Yeni eklenen oyunda önek unutulursa kırılır.
  test('her oyunun adı "FL " ile başlar', () {
    for (final mod in oyunModlari) {
      expect(mod.baslik, startsWith('FL '), reason: mod.tip);
    }
  });

  testWidgets('bugün oynanmamış aktif oyunda "Oyna" yazar', (tester) async {
    await kartiGoster(tester, kesisim, null);

    expect(find.text('Oyna'), findsOneWidget);
    expect(find.byType(TebesirDamga), findsNothing);
  });

  testWidgets('bugün oynanmış oyunda "Oyna" yerine skor damgası ve kazanılan puan yazar', (tester) async {
    await kartiGoster(tester, kesisim, 8, puan: 120);

    expect(find.text('Oyna'), findsNothing);
    expect(find.text('+120 puan'), findsOneWidget);
    expect(find.byType(TebesirDamga), findsOneWidget);
    expect(find.text('4/5'), findsOneWidget);
  });

  testWidgets('skor damgası her oyunun kendi toplamıyla yazar', (tester) async {
    const beklenen = {'izgara': '7/9', 'bingo': '7/12', 'top10': '7/10', 'kariyer': '3/5'};
    for (final MapEntry(key: tip, value: metin) in beklenen.entries) {
      await kartiGoster(tester, oyunModlari.firstWhere((m) => m.tip == tip), tip == 'kariyer' ? 6 : 7);
      expect(find.text(metin), findsOneWidget, reason: tip);
    }
  });

  testWidgets('süresiz oynanmış oyunda puan yazmaz', (tester) async {
    await kartiGoster(tester, bonservis, 6);

    expect(find.textContaining('puan'), findsNothing);
    expect(find.text('Oyna'), findsNothing);
  });

  testWidgets('serisi olan oyunun sağ üstünde seri yazar', (tester) async {
    await kartiGoster(tester, kesisim, null, seri: 3);
    expect(find.text('🔥 3'), findsOneWidget);
    expect(find.text('Oyna'), findsOneWidget);

    await kartiGoster(tester, kesisim, 8, puan: 316, seri: 4);
    expect(find.text('🔥 4'), findsOneWidget);
    expect(find.text('+316 puan'), findsOneWidget);
  });

  testWidgets('zorluklu oyunlarda K O Z yazar', (tester) async {
    for (final mod in [kesisim, bonservis, izgara]) {
      await kartiGoster(tester, mod, null);
      expect(find.text('TEK MOD'), findsNothing);
      expect(find.text('K'), findsOneWidget);
      expect(find.text('O'), findsOneWidget);
      expect(find.text('Z'), findsOneWidget);
    }
  });

  testWidgets('zorluklu oyun bitince oynanan zorluk kalır', (tester) async {
    await kartiGoster(tester, izgara, 7, zorluk: 'Orta');

    expect(find.text('ORTA'), findsOneWidget);
    expect(find.text('K'), findsNothing);
  });

  testWidgets('yarım kalan oyunda "Devam et" ve oynanan zorluk yazar', (tester) async {
    await kartiGoster(tester, izgara, null, zorluk: 'Zor', devam: true);

    expect(find.text('Devam et'), findsOneWidget);
    expect(find.text('ZOR'), findsOneWidget);
  });

  testWidgets('henüz hazır olmayan oyunda "Hazırlanıyor" yazar', (tester) async {
    const hazirlanan = OyunModu(
      tip: 'yeni_mod',
      baslik: 'Yeni Mod',
      aciklama: 'Açıklama',
      ikon: Icons.star,
      renk: Colors.grey,
      durum: OyunDurumu.hazirlaniyor,
    );
    await kartiGoster(tester, hazirlanan, null);

    expect(find.text('Hazırlanıyor'), findsOneWidget);
    expect(find.text('Oyna'), findsNothing);
  });

  test('oynanabilir modlar Kesişim, Bonservis, Izgara, Bingo, Top 10 ve Kariyer', () {
    final aktifler = oyunModlari.where((m) => m.durum == OyunDurumu.aktif).map((m) => m.tip);
    expect(aktifler, ['kesisim', 'bonservis', 'izgara', 'bingo', 'top10', 'kariyer']);
  });

  test('her oyun zorlukludur, her zorluğun ayrı günlük oyunu vardır', () {
    expect(izgara.zorluklu, isTrue);
    expect(izgara.oyunTipleri, ['izgara_kolay', 'izgara_orta', 'izgara_zor']);
    expect(kesisim.zorluklu, isTrue);
    expect(bonservis.oyunTipleri, ['bonservis_kolay', 'bonservis_orta', 'bonservis_zor']);
    expect(kesisim.oyunTipleri, ['kesisim_kolay', 'kesisim_orta', 'kesisim_zor']);
  });

  test('süre seçenekleri süresiz, 40, 60 ve 90 saniyedir', () {
    expect(OyunSuresi.values.map((s) => s.saniye), [null, 40, 60, 90]);
  });
}
