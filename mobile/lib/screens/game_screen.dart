import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../dil/dil.dart';
import '../models/paylasim_karti.dart';
import '../providers/hub_provider.dart' show oyunGunu;
import '../models/oyuncu_oneri.dart';
import '../providers/game_provider.dart';
import '../services/gunluk_oyun.dart' show GunlukOyunSecimi, baskaZorlukMesaji;
import '../theme/renkler.dart';
import '../theme/yazi.dart';
import '../widgets/gunluk_kiyas.dart';
import '../widgets/seri_koruma_notu.dart';
import '../widgets/puan_karti.dart';
import '../widgets/kulup_logosu.dart';
import '../widgets/devam_kapisi.dart';
import '../widgets/oyun_mesaj_karti.dart';
import '../widgets/oyun_ortak.dart';
import '../widgets/oyuncu_arama.dart';
import '../widgets/tebesir.dart';
import '../widgets/oyun_kurallari.dart';
import '../services/analitik.dart';
import '../services/paylasim.dart';
import '../widgets/paylas_dugmesi.dart';

// Kesişim: iki kulübün ikisinde de oynamış bir oyuncuyu bulma oyunu
class GameScreen extends ConsumerStatefulWidget {
  // Oynanan zorluğun günlük oyunu: kesisim_kolay, kesisim_orta ya da kesisim_zor
  final String oyunTipi;
  final int? sure; // Seçilen süre, saniye; null: süresiz

  const GameScreen({super.key, required this.oyunTipi, this.sure});

  @override
  ConsumerState<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends ConsumerState<GameScreen> {
  GunlukOyunSecimi get _secim => (oyunTipi: widget.oyunTipi, sure: widget.sure);

  static const _soruSayisi = 5;

  // Oyun bu ekranda bitti (oynanıyor -> bitti): bitiş ekranı kutlamayla açılır. Bitmiş oyun tekrar açılınca false kalır.
  bool _kutla = false;

  @override
  Widget build(BuildContext context) {
    ref.listen(gameProvider(_secim), (onceki, simdiki) {
      if (onceki?.status == 'playing' && simdiki.status == 'completed') _kutla = true;
    });
    final state = ref.watch(gameProvider(_secim));

    return Scaffold(
      appBar: AppBar(title: Text(Yazi.buyuk(oyunAdiMetni('kesisim'))), actions: const [KurallarDugmesi(oyun: 'kesisim'), SizedBox(width: 4)]),
      body: TahtaZemini(
        child: SafeArea(child: DevamKapisi(oyunTipi: widget.oyunTipi, child: _govde(state))),
      ),
    );
  }

  Widget _govde(GameState state) {
    switch (state.status) {
      case 'loading':
        return const Center(child: CircularProgressIndicator());
      case 'error' when state.hataMesaji == baskaZorlukMesaji:
        return OyunMesajKarti(
          ikon: Icons.lock_clock_rounded,
          baslik: ceviri('game.one_shot_used'),
          aciklama: baskaZorlukMesaji,
          geriSayim: true,
        );
      case 'error':
        return OyunMesajKarti(
          ikon: Icons.wifi_off_rounded,
          baslik: ceviri('common.connection_problem'),
          aciklama: state.hataMesaji ?? ceviri('common.please_try_later'),
          onTekrarDene: () => ref.invalidate(gameProvider(_secim)),
        );
      case 'no_game':
        return OyunMesajKarti(
          ikon: Icons.schedule_rounded,
          baslik: ceviri('game.not_ready'),
          aciklama: ceviri('common.try_later'),
        );
      case 'already_played':
        return OyunMesajKarti(
          ikon: Icons.check_circle_outline_rounded,
          baslik: ceviri('game.already_played'),
          aciklama: ceviri('game.already_played_score', {'correct': state.score ~/ 2, 'total': _soruSayisi}),
          geriSayim: true,
          ek: Column(children: [
            PuanKarti(oyunTipi: widget.oyunTipi),
            GunlukKiyasi(
              oyunId: null,
              oyunTipi: widget.oyunTipi,
              oyun: 'kesisim',
              soruSayisi: _soruSayisi,
              skor: state.score,
            ),
            if (state.sonuclar.isNotEmpty) ...[const SizedBox(height: 12), _paylas(state)],
          ]),
        );
      case 'completed':
        return _bitis(state);
      default:
        return _oyun(state);
    }
  }

  Widget _oyun(GameState state) {
    final soru = state.questions[state.currentIndex] as Map<String, dynamic>;
    // Etiket oynanan modu gösterir. Sorudaki 'zorluk' sorunun kendi kademesidir: zor modda da ünlü sorular vardır.
    final zorluk = _zorluk(widget.oyunTipi.split('_').last);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OyunIlerlemesi(
            soruSayisi: state.soruSayisi,
            mevcutSoru: state.currentIndex,
            sonuclar: state.sonuclar,
            renk: Renkler.kesisim,
            sagMetin: ceviri('game.correct_count', {'count': state.sonuclar.where((d) => d).length}),
            sayac: state.bitisZamani == null
                ? null
                : SureSayaci(
                    bitisZamani: state.bitisZamani!,
                    onBitti: ref.read(gameProvider(_secim).notifier).sureDoldu,
                  ),
          ),
          const SizedBox(height: 28),
          Row(
            children: [
              if (zorluk != null) ...[OyunEtiketi(metin: zorluk.$1, renk: zorluk.$2), const SizedBox(width: 10)],
              Expanded(
                child: Text(
                  ceviri('crossover.question'),
                  style: const TextStyle(color: Renkler.metinIkincil, fontSize: 14, height: 1.3),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: _KulupEslesmesi(
              key: ValueKey(state.currentIndex),
              kulupA: soru['kulup_a'] as String? ?? '—',
              kulupB: soru['kulup_b'] as String? ?? '—',
              logoA: soru['kulup_a_logo'] as String?,
              logoB: soru['kulup_b_logo'] as String?,
            ),
          ),
          const SizedBox(height: 20),
          OyuncuArama(
            // Soru boş geçilince alan baştan kurulur: yazılmış metin ve seçim temizlenir. Cevaptan sonra kurulmaz,
            // alan kendi geri bildirimini gösterip boşalır.
            key: ValueKey('arama_${state.cevaplar.where((c) => c == null).length}'),
            renk: Renkler.kesisim,
            gonderiliyor: state.gonderiliyor,
            ara: ref.read(gameProvider(_secim).notifier).oyuncuAra,
            gonder: _tahminEt,
          ),
          const SizedBox(height: 6),
          BilmiyorumDugmesi(onPressed: state.gonderiliyor ? null : _bilmiyorum),
          const SizedBox(height: 16),
          _oncekiSonuc(state),
        ],
      ),
    );
  }

  // Cevabı gönderir; yeni bir soru sonucu eklendiyse onun doğru ya da yanlış olduğunu döndürür
  Future<TahminSonucu> _tahminEt(OyuncuOneri oyuncu) async {
    final notifier = ref.read(gameProvider(_secim).notifier);
    final onceki = ref.read(gameProvider(_secim)).sonuclar.length;
    final hata = await notifier.makeGuess(oyuncu);
    if (hata != null) throw TahminHatasi(hata);

    final sonuclar = ref.read(gameProvider(_secim)).sonuclar;
    if (sonuclar.length <= onceki) return TahminSonucu.notr;
    return sonuclar.last ? TahminSonucu.dogru : TahminSonucu.yanlis;
  }

  // Soruyu onay sormadan boş geçer; sıradaki iki takım hemen gelir
  Future<void> _bilmiyorum() async {
    final hata = await ref.read(gameProvider(_secim).notifier).gec();
    if (mounted && hata != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(hata)));
    }
  }

  (String, Color)? _zorluk(String? zorluk) => switch (zorluk) {
        'kolay' => (zorlukMetni('kolay'), Renkler.kolay),
        'orta' => (zorlukMetni('orta'), Renkler.orta),
        'zor' => (zorlukMetni('zor'), Renkler.zor),
        _ => null,
      };

  Widget _paylas(GameState state) {
    final oyun = oyunVeZorluk(widget.oyunTipi);
    return PaylasDugmesi(
      oyun: oyun.oyun,
      oyunTipi: widget.oyunTipi,
      metin: (seri, puan) => kesisimPaylasimi(
        sonuclar: state.sonuclar,
        soruSayisi: state.soruSayisi,
        zorluk: oyun.zorluk,
        sure: widget.sure,
        seri: seri,
        puan: puan,
      ),
      kart: (seri, puan) => kesisimKarti(
        sonuclar: state.sonuclar,
        soruSayisi: state.soruSayisi,
        zorluk: oyun.zorluk,
        sure: widget.sure,
        tarih: oyunGunu(state.tarih),
        seri: seri,
        puan: puan,
      ),
    );
  }

  // Bir önceki sorunun sonucu: "Doğru · Arda Güler". Boş geçilen soruda nötr renkte sadece "Boş geçildi".
  Widget _oncekiSonuc(GameState state) {
    if (state.sonuclar.isEmpty) return const SizedBox.shrink();

    final dogru = state.sonuclar.last;
    final cevap = state.cevaplar.last;
    final (ikon, renk, metin) = switch ((dogru, cevap)) {
      (true, _) => (Icons.check_circle_rounded, Renkler.basari, ceviri('game.correct')),
      (false, null) => (Icons.remove_circle_outline_rounded, Renkler.metinIkincil, ceviri('game.skipped')),
      (false, _) => (Icons.cancel_rounded, Renkler.hata, ceviri('game.wrong')),
    };

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: Row(
        key: ValueKey(state.sonuclar.length),
        children: [
          Icon(ikon, color: renk, size: 18),
          const SizedBox(width: 8),
          Text(metin, style: Yazi.tebesir(16, renk: renk)),
          Expanded(
            child: Text(
              cevap == null ? '' : '  ·  $cevap',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Renkler.metinIkincil, fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }

  String _ozetCevabi(GameState state, int i) {
    if (i >= state.cevaplar.length) return ceviri('result.not_answered');
    final cevap = state.cevaplar[i];
    return cevap == null ? ceviri('game.skipped') : ceviri('result.your_answer', {'answer': cevap});
  }

  Widget _bitis(GameState state) {
    final dogruSayisi = state.sonuclar.where((s) => s).length;

    return OyunBitisEkrani(
      paylas: _paylas(state),
      skor: '$dogruSayisi/${state.soruSayisi}',
      skorAciklamasi: ceviri('result.unit_correct'),
      puan: Column(children: [
        PuanKarti(oyunTipi: widget.oyunTipi),
        GunlukKiyasi(oyunId: state.gameId, oyun: 'kesisim', soruSayisi: state.soruSayisi, skor: state.score),
        SeriKorumaNotu(oyunTipi: widget.oyunTipi),
      ]),
      baslik: state.sureDoldu ? ceviri('result.time_up') : bitisBasligi(dogruSayisi, state.soruSayisi),
      renk: Renkler.kesisim,
      kutla: _kutla,
      toz: _kutla && TebesirKutlamasi.iyiSonuc(dogruSayisi, state.soruSayisi),
      ozetSatirlari: [
        for (var i = 0; i < state.questions.length; i++)
          OzetSatiri(
            dogru: i < state.sonuclar.length ? state.sonuclar[i] : null,
            baslik: '${state.questions[i]['kulup_a']}  ×  ${state.questions[i]['kulup_b']}',
            altBaslik: _ozetCevabi(state, i),
            // Doğru cevap yanlış bilinen ve süre dolduğu için cevaplanmayan sorularda gösterilir
            dogruCevap: (i < state.sonuclar.length && state.sonuclar[i]) ? null : state.ornekCevaplar[i],
          ),
      ],
    );
  }
}

// İki kulüp tahtada kesişen iki tebeşir dairesinin içinde; ortak oyuncu kesişimde aranır.
// Logolar dairelerin tam merkezinde, kulüp adları dairelerin altında, her biri kendi dairesine ortalı.
class _KulupEslesmesi extends StatelessWidget {
  final String kulupA;
  final String kulupB;
  final String? logoA;
  final String? logoB;

  const _KulupEslesmesi({super.key, required this.kulupA, required this.kulupB, this.logoA, this.logoB});

  // Yarıçap genişlikle büyür ama geniş ekranda (tablet) sınırlıdır; merkezler arası mesafe yarıçaptan biraz
  // kısa tutulur ki daireler ortada kesişsin
  static const _yaricapOrani = 0.26;
  static const _enBuyukYaricap = 100.0;
  static const _merkezUzakligiOrani = 0.88;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, kisitlar) {
        final genislik = kisitlar.maxWidth;
        final yaricap = (genislik * _yaricapOrani).clamp(0.0, _enBuyukYaricap);
        final ortaX = genislik / 2;
        final solX = ortaX - yaricap * _merkezUzakligiOrani;
        final sagX = ortaX + yaricap * _merkezUzakligiOrani;
        final logoBoyutu = (yaricap * 0.78).clamp(48.0, 76.0);
        // Çizginin kalınlığı kesilmesin diye dairelerin üstünde ve altında küçük pay
        const pay = 2.0;
        final merkezY = yaricap + pay;

        Widget logo(String? url, double merkezX) => Positioned(
              left: merkezX - logoBoyutu / 2,
              top: merkezY - logoBoyutu / 2,
              child: KulupLogosu(logoUrl: url, boyut: logoBoyutu, ikonRengi: Renkler.arkaPlan),
            );

        // Ad kutusu dairenin merkezine ortalı, iki kutu birbirine taşmaz
        final adGenisligi = (sagX - solX) - 8;
        Widget ad(String isim, double merkezX) => Positioned(
              left: merkezX - adGenisligi / 2,
              width: adGenisligi,
              top: 0,
              child: Text(
                isim,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Yazi.baslik(18, kalinlik: FontWeight.w800).copyWith(height: 1.05),
              ),
            );

        return Column(
          children: [
            SizedBox(
              width: genislik,
              height: 2 * merkezY,
              child: CustomPaint(
                painter: _VennCizeri(solX: solX, sagX: sagX, merkezY: merkezY, yaricap: yaricap),
                child: Stack(children: [logo(logoA, solX), logo(logoB, sagX)]),
              ),
            ),
            const SizedBox(height: 12),
            // İki satırlık isme yer: kısa isimde de yükseklik değişmez, alttaki içerik kaymaz
            SizedBox(
              width: genislik,
              height: 18 * 1.05 * 2 + 4,
              child: Stack(children: [ad(kulupA, solX), ad(kulupB, sagX)]),
            ),
          ],
        );
      },
    );
  }
}

class _VennCizeri extends CustomPainter {
  final double solX;
  final double sagX;
  final double merkezY;
  final double yaricap;

  const _VennCizeri({required this.solX, required this.sagX, required this.merkezY, required this.yaricap});

  @override
  void paint(Canvas canvas, Size size) {
    final kalem = Paint()
      ..color = Renkler.kenar
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawCircle(Offset(solX, merkezY), yaricap, kalem);
    canvas.drawCircle(Offset(sagX, merkezY), yaricap, kalem);

    // Kesişimde sarı kesik çizgi: oyuncunun yazılacağı yer
    final sari = Paint()
      ..color = Renkler.vurgu
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final ortaX = (solX + sagX) / 2;
    final yari = (yaricap * yaricap - (ortaX - solX) * (ortaX - solX));
    if (yari > 0) {
      final h = math.sqrt(yari) * 0.8;
      for (var y = merkezY - h; y < merkezY + h; y += 7) {
        canvas.drawLine(Offset(ortaX, y), Offset(ortaX, math.min(y + 3, merkezY + h)), sari);
      }
    }
  }

  @override
  bool shouldRepaint(_VennCizeri eski) =>
      eski.solX != solX || eski.sagX != sagX || eski.merkezY != merkezY || eski.yaricap != yaricap;
}
