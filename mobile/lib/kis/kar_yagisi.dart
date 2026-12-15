// GEÇİCİ KIŞ TEMASI (15 Aralık 2026). Kış bitince lib/kis/ klasörüyle birlikte silinecek (bkz. kis_temasi.dart).
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../theme/renkler.dart';
import 'kis_temasi.dart';

// Ana kabuğun üstündeki kar katmanı: mevsimde, oyuncu kapatmadıysa ve telefonda "Animasyonları kaldır" açık
// değilse kar yağar. Açılıp kapanırken 400 ms'de solar. Dokunmaları hiç engellemez.
class KarKatmani extends ConsumerWidget {
  const KarKatmani({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final yagsin = ref.watch(kisMevsimiProvider) &&
        (ref.watch(karYagisiAcikProvider).value ?? false) &&
        !MediaQuery.disableAnimationsOf(context);

    return IgnorePointer(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 400),
        child: yagsin ? const KarYagisi(key: ValueKey('kar')) : const SizedBox.shrink(),
      ),
    );
  }
}

// Tebeşir tozu gibi yumuşak, küçük, yuvarlak taneler. Tek AnimationController + tek CustomPainter:
// her karede taneler yerinde ilerler, sadece daire çizilir, widget kurulmaz.
// Ana kabuğun üstüne bir oyun ekranı açılınca Navigator alttaki sayfanın ticker'ını durdurur, kar da durur;
// oyundan dönünce kaldığı yerden devam eder. Uygulama arka plana geçince de durur.
class KarYagisi extends StatefulWidget {
  const KarYagisi({super.key});

  @override
  State<KarYagisi> createState() => _KarYagisiState();
}

class _KarYagisiState extends State<KarYagisi> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _saat;
  final _rastgele = math.Random();
  final List<_Tane> _taneler = [];
  Size _boyut = Size.zero;
  Duration _oncekiAn = Duration.zero;
  double _zaman = 0; // Salınım için geçen süre (saniye)

  @override
  void initState() {
    super.initState();
    // Süre sadece tekrarın uzunluğu; hareket saniye başına hızla hesaplanır, tekrar başa sarınca taneler zıplamaz
    _saat = AnimationController(vsync: this, duration: const Duration(seconds: 10))
      ..addListener(_ilerle)
      ..repeat();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _saat.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState durum) {
    if (durum == AppLifecycleState.resumed) {
      if (!_saat.isAnimating) _saat.repeat();
    } else if (durum == AppLifecycleState.paused || durum == AppLifecycleState.hidden) {
      _saat.stop();
    }
  }

  void _ilerle() {
    final an = _saat.lastElapsedDuration ?? Duration.zero;
    // Saat durup yeniden başlayınca geçen süre sıfırlanır: o karede ilerleme yok. Takılan karede de taneler sıçramasın.
    final dt = an < _oncekiAn ? 0.0 : math.min((an - _oncekiAn).inMicroseconds / 1e6, 0.05);
    _oncekiAn = an;
    if (_boyut.isEmpty || dt == 0) return;
    _zaman += dt;

    for (final t in _taneler) {
      t.y += t.hiz * dt;
      t.x += _ruzgar * dt;
      // Ekranın altından çıkan tane tepeden yeniden doğar
      if (t.y - t.yaricap > _boyut.height) {
        t.y = -t.yaricap - _rastgele.nextDouble() * 20;
        t.x = _rastgele.nextDouble() * _boyut.width;
      }
      if (t.x > _boyut.width + 20) t.x -= _boyut.width + 40;
    }
  }

  static const double _ruzgar = 5; // Hafif çapraz rüzgâr (dp/sn)

  // Tane sayısı ekran alanına göre 40–70
  void _taneleriKur(Size boyut) {
    _boyut = boyut;
    final sayi = (boyut.width * boyut.height / 6000).round().clamp(40, 70);
    _taneler
      ..clear()
      ..addAll([for (var i = 0; i < sayi; i++) _Tane.rastgele(_rastgele, boyut)]);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, kisitlar) {
        final boyut = kisitlar.biggest;
        if (boyut != _boyut && boyut.isFinite) _taneleriKur(boyut);
        return RepaintBoundary(
          child: CustomPaint(
            size: boyut,
            painter: _KarCizeri(_taneler, () => _zaman, _saat),
          ),
        );
      },
    );
  }
}

class _Tane {
  double x;
  double y;
  final double yaricap;
  final double hiz; // dp/sn; büyük taneler biraz daha hızlı (derinlik hissi)
  final double opaklik;
  final double salinim; // Sağa-sola salınımın genliği (dp)
  final double frekans; // rad/sn
  final double faz;

  _Tane(this.x, this.y, this.yaricap, this.hiz, this.opaklik, this.salinim, this.frekans, this.faz);

  factory _Tane.rastgele(math.Random r, Size boyut) {
    final cap = 1.5 + r.nextDouble() * 2.5; // 1.5–4 dp
    return _Tane(
      r.nextDouble() * boyut.width,
      r.nextDouble() * boyut.height,
      cap / 2,
      14 + cap * 7 + r.nextDouble() * 6,
      0.35 + r.nextDouble() * 0.5, // 0.35–0.85
      4 + r.nextDouble() * 10,
      0.4 + r.nextDouble() * 0.6,
      r.nextDouble() * math.pi * 2,
    );
  }
}

class _KarCizeri extends CustomPainter {
  final List<_Tane> taneler;
  final double Function() zaman;
  final Paint _boya = Paint()..isAntiAlias = true;

  _KarCizeri(this.taneler, this.zaman, Listenable saat) : super(repaint: saat);

  @override
  void paint(Canvas canvas, Size size) {
    final t = zaman();
    for (final tane in taneler) {
      _boya.color = Renkler.metin.withValues(alpha: tane.opaklik);
      final x = tane.x + math.sin(tane.faz + t * tane.frekans) * tane.salinim;
      canvas.drawCircle(Offset(x, tane.y), tane.yaricap, _boya);
    }
  }

  @override
  bool shouldRepaint(_KarCizeri eski) => !identical(eski.taneler, taneler);
}

// Alt menünün üst kenar çizgisine birikmiş ince, dalgalı kar. Statik; yağan kar kapatılsa da mevsim boyunca kalır.
class KarBirikintisi extends ConsumerWidget {
  const KarBirikintisi({super.key});

  static const double yukseklik = 5;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(kisMevsimiProvider)) return const SizedBox.shrink();
    return const ExcludeSemantics(
      child: SizedBox(
        height: yukseklik,
        width: double.infinity,
        child: CustomPaint(painter: _BirikintiCizeri()),
      ),
    );
  }
}

class _BirikintiCizeri extends CustomPainter {
  const _BirikintiCizeri();

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    // Tabanda tam yükseklik; üst kenar iki dalganın toplamıyla 3–5 dp arasında inip çıkar
    final yol = Path()..moveTo(0, h);
    for (double x = 0; x <= size.width; x += 3) {
      final dalga = math.sin(x / 23) * 0.6 + math.sin(x / 9 + 1.3) * 0.4; // -1..1
      yol.lineTo(x, h - (4 + dalga));
    }
    yol
      ..lineTo(size.width, h)
      ..close();
    canvas.drawPath(yol, Paint()..color = Renkler.metin.withValues(alpha: 0.92));
  }

  @override
  bool shouldRepaint(_BirikintiCizeri oldDelegate) => false;
}
