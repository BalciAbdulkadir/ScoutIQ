import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../theme/renkler.dart';
import 'tebesir.dart';

// Ana menü kutucuğunun üstündeki büyük tebeşir çizimi. Çizimler 100x60'lık bir tahtaya göre yazıldı, boyuta göre
// ölçeklenir. Her çizgi iki kez çizilir: asıl çizgi ve yanında hafif kaymış soluk bir iz (tebeşir dokusu).
class TebesirResmi extends StatelessWidget {
  final TebesirCizimi cizim;
  final double yukseklik;
  final bool soluk;

  const TebesirResmi({super.key, required this.cizim, this.yukseklik = 56, this.soluk = false});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: yukseklik * 100 / 60,
      height: yukseklik,
      child: CustomPaint(painter: _ResimCizeri(cizim, soluk)),
    );
  }
}

class _ResimCizeri extends CustomPainter {
  final TebesirCizimi cizim;
  final bool soluk;

  _ResimCizeri(this.cizim, this.soluk);

  late Canvas _c;

  Color get _beyaz => soluk ? Renkler.metinSoluk : Renkler.metin;
  Color get _sari => soluk ? Renkler.metinSoluk : Renkler.vurgu;

  void _ciz(Path yol, Color renk, {double kalinlik = 2.0, bool dolu = false}) {
    final iz = Paint()
      ..color = renk.withValues(alpha: 0.28)
      ..style = dolu ? PaintingStyle.fill : PaintingStyle.stroke
      ..strokeWidth = kalinlik * 0.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final ana = Paint()
      ..color = renk.withValues(alpha: 0.92)
      ..style = dolu ? PaintingStyle.fill : PaintingStyle.stroke
      ..strokeWidth = kalinlik
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    _c.drawPath(yol.shift(const Offset(0.7, 0.5)), iz);
    _c.drawPath(yol, ana);
  }

  void _kesik(Path yol, Color renk, {double cizgi = 3, double bosluk = 3, double kalinlik = 1.8}) {
    final parcali = Path();
    for (final olcu in yol.computeMetrics()) {
      for (var d = 0.0; d < olcu.length; d += cizgi + bosluk) {
        parcali.addPath(olcu.extractPath(d, math.min(d + cizgi, olcu.length)), Offset.zero);
      }
    }
    _ciz(parcali, renk, kalinlik: kalinlik);
  }

  Path _arma(double x, double y, double r) => Path()
    ..moveTo(x - r, y - r)
    ..lineTo(x + r, y - r)
    ..lineTo(x + r, y + r * 0.2)
    ..quadraticBezierTo(x + r, y + r, x, y + r * 1.4)
    ..quadraticBezierTo(x - r, y + r, x - r, y + r * 0.2)
    ..close();

  Path _kafa(double x, double y, double r) => Path()
    ..addOval(Rect.fromCircle(center: Offset(x, y - r * 0.9), radius: r))
    ..moveTo(x - r * 1.8, y + r * 1.9)
    ..quadraticBezierTo(x, y - r * 0.5, x + r * 1.8, y + r * 1.9);

  Path _tik(double x, double y, double r) => Path()
    ..moveTo(x - r, y)
    ..lineTo(x - r * 0.3, y + r * 0.7)
    ..lineTo(x + r, y - r * 0.8);

  @override
  void paint(Canvas canvas, Size size) {
    _c = canvas;
    canvas.scale(size.width / 100, size.height / 60);

    switch (cizim) {
      case TebesirCizimi.kesisim:
        // İki kulübün dairesi, kesişimde sarı oyuncu
        _ciz(Path()..addOval(Rect.fromCircle(center: const Offset(37, 30), radius: 24)), _beyaz);
        _ciz(Path()..addOval(Rect.fromCircle(center: const Offset(63, 30), radius: 24)), _beyaz);
        _ciz(_arma(24, 27, 6), _beyaz, kalinlik: 1.7);
        _ciz(_arma(76, 27, 6), _beyaz, kalinlik: 1.7);
        _ciz(_kafa(50, 30, 4.2), _sari, kalinlik: 2.2);
      case TebesirCizimi.bonservis:
        // İki fiyat etiketi; birinin üstünde sarı yukarı, ötekinin üstünde aşağı ok
        Path etiket(double x, double y) => Path()
          ..moveTo(x, y)
          ..lineTo(x + 32, y)
          ..lineTo(x + 42, y + 13)
          ..lineTo(x + 32, y + 26)
          ..lineTo(x, y + 26)
          ..close()
          ..addOval(Rect.fromCircle(center: Offset(x + 34, y + 13), radius: 2.2));
        Path euro(double x, double y) => Path()
          ..addArc(Rect.fromCircle(center: Offset(x, y), radius: 7.5), 0.9, 4.5)
          ..moveTo(x - 11, y - 2)
          ..lineTo(x + 1, y - 2)
          ..moveTo(x - 11, y + 2.5)
          ..lineTo(x + 1, y + 2.5);
        _ciz(etiket(3, 31), _beyaz);
        _ciz(euro(18, 44), _beyaz, kalinlik: 1.9);
        _ciz(etiket(55, 31), _beyaz);
        _ciz(euro(70, 44), _beyaz, kalinlik: 1.9);
        _ciz(Path()..moveTo(20, 25)..lineTo(20, 3)..moveTo(13, 10)..lineTo(20, 3)..lineTo(27, 10), _sari, kalinlik: 2.6);
        _ciz(Path()..moveTo(72, 3)..lineTo(72, 25)..moveTo(65, 18)..lineTo(72, 25)..lineTo(79, 18), _beyaz, kalinlik: 2.6);
      case TebesirCizimi.izgara:
        // 3x3 tahta: iki kutuda oyuncu, birinde sarı tik
        const x0 = 22.0, y0 = 2.0, h = 18.6;
        final cizgiler = Path();
        for (var i = 0; i <= 3; i++) {
          cizgiler
            ..moveTo(x0 + i * h, y0)
            ..lineTo(x0 + i * h, y0 + 3 * h)
            ..moveTo(x0, y0 + i * h)
            ..lineTo(x0 + 3 * h, y0 + i * h);
        }
        _ciz(cizgiler, _beyaz, kalinlik: 1.7);
        _ciz(_kafa(x0 + h * 0.5, y0 + h * 0.55, 3), _beyaz, kalinlik: 1.6);
        _ciz(_kafa(x0 + h * 2.5, y0 + h * 1.55, 3), _beyaz, kalinlik: 1.6);
        _ciz(_tik(x0 + h * 1.5, y0 + h * 2.5, 5), _sari, kalinlik: 2.4);
      case TebesirCizimi.bingo:
        // Gelen oyuncu (solda) ve 4x3 kart; dolan kutularda sarı tik
        _ciz(_kafa(12, 30, 5), _sari, kalinlik: 2.0);
        _kesik(Path()..moveTo(22, 30)..lineTo(32, 30), _sari, cizgi: 2.5, bosluk: 2.5);
        const x0 = 38.0, y0 = 2.0, w = 19.0, h = 14.0;
        final dolu = {0, 4, 5, 9};
        for (var s = 0; s < 4; s++) {
          for (var t = 0; t < 3; t++) {
            final r = Rect.fromLTWH(x0 + t * w + 1, y0 + s * h + 1, w - 2, h - 2);
            _ciz(Path()..addRRect(RRect.fromRectAndRadius(r, const Radius.circular(1.5))), _beyaz, kalinlik: 1.4);
            if (dolu.contains(s * 3 + t)) _ciz(_tik(r.center.dx, r.center.dy, 3.6), _sari, kalinlik: 1.9);
          }
        }
      case TebesirCizimi.top10:
        // Sıralı liste: sarı sıra numaraları, ilk iki satır dolu, kalanlar boş
        for (var i = 0; i < 5; i++) {
          final y = 6.0 + i * 12;
          final rakam = TextPainter(
            text: TextSpan(text: '${i + 1}', style: TextStyle(fontFamily: 'BigShoulders', fontWeight: FontWeight.w800, fontSize: 13, color: i == 0 ? _sari : _beyaz)),
            textDirection: TextDirection.ltr,
          )..layout();
          rakam.paint(_c, Offset(24 - rakam.width, y - rakam.height / 2));
          if (i < 2) {
            _ciz(Path()..moveTo(32, y)..lineTo(i == 0 ? 82 : 74, y), i == 0 ? _sari : _beyaz, kalinlik: 2.2);
          } else {
            _kesik(Path()..moveTo(32, y)..lineTo(78, y), _beyaz, cizgi: 4, bosluk: 3.5, kalinlik: 1.9);
          }
        }
      case TebesirCizimi.kariyer:
        // Kıvrılan kulüp yolu: dört arma, sonuncusu sarı
        final yol = Path()
          ..moveTo(12, 42)
          ..quadraticBezierTo(22, 12, 38, 22)
          ..quadraticBezierTo(52, 32, 62, 40)
          ..quadraticBezierTo(76, 48, 88, 18);
        _kesik(yol, _beyaz, cizgi: 3, bosluk: 3.5, kalinlik: 1.5);
        for (final (i, p) in [const Offset(12, 42), const Offset(38, 22), const Offset(62, 40), const Offset(88, 18)].indexed) {
          final arma = _arma(p.dx, p.dy - 2, 6.5);
          _ciz(arma, Renkler.arkaPlan, dolu: true);
          _ciz(arma, i == 3 ? _sari : _beyaz, kalinlik: 1.9);
        }
    }
  }

  @override
  bool shouldRepaint(_ResimCizeri eski) => eski.cizim != cizim || eski.soluk != soluk;
}
