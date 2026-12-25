import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../theme/renkler.dart';
import '../theme/yazi.dart';

// Taktik tahtasının tebeşir parçaları: oyun çizimleri, çentikler, skor damgası, kesik çizgiler.

// Her oyunun ana menüdeki kendi tebeşir çizimi
enum TebesirCizimi { kesisim, bonservis, izgara, bingo, top10, kariyer }

class TebesirIkonu extends StatelessWidget {
  final TebesirCizimi cizim;
  final double boyut;
  final bool soluk; // Yakındaki oyunlar ve bitmiş kutucuklar için

  const TebesirIkonu({super.key, required this.cizim, this.boyut = 34, this.soluk = false});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: boyut,
      height: boyut,
      child: CustomPaint(painter: _IkonCizeri(cizim, soluk)),
    );
  }
}

class _IkonCizeri extends CustomPainter {
  final TebesirCizimi cizim;
  final bool soluk;

  _IkonCizeri(this.cizim, this.soluk);

  @override
  void paint(Canvas canvas, Size size) {
    // Çizimler 44x44'lük bir tahtaya göre yazıldı, boyuta göre ölçeklenir
    final o = size.width / 44;
    canvas.scale(o);

    final beyaz = Paint()
      ..color = soluk ? Renkler.metinSoluk : Renkler.metin
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final sari = Paint()
      ..color = soluk ? Renkler.metinSoluk : Renkler.vurgu
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round;

    switch (cizim) {
      case TebesirCizimi.kesisim:
        canvas.drawCircle(const Offset(17, 22), 11, beyaz);
        canvas.drawCircle(const Offset(27, 22), 11, beyaz);
        for (var y = 13.5; y < 30.5; y += 5) {
          canvas.drawLine(Offset(22, y), Offset(22, math.min(y + 2, 30.5)), sari);
        }
      case TebesirCizimi.bonservis:
        canvas.drawPath(
          Path()
            ..moveTo(14, 32)
            ..lineTo(14, 12)
            ..moveTo(9, 17)
            ..lineTo(14, 12)
            ..lineTo(19, 17),
          beyaz,
        );
        canvas.drawPath(
          Path()
            ..moveTo(30, 12)
            ..lineTo(30, 32)
            ..moveTo(25, 27)
            ..lineTo(30, 32)
            ..lineTo(35, 27),
          sari,
        );
      case TebesirCizimi.izgara:
        canvas.drawPath(
          Path()
            ..moveTo(8, 17)
            ..lineTo(36, 17)
            ..moveTo(8, 27)
            ..lineTo(36, 27)
            ..moveTo(17, 8)
            ..lineTo(17, 36)
            ..moveTo(27, 8)
            ..lineTo(27, 36),
          beyaz,
        );
        canvas.drawPath(
          Path()
            ..moveTo(10, 10.5)
            ..lineTo(14, 14.5)
            ..moveTo(14, 10.5)
            ..lineTo(10, 14.5),
          sari,
        );
        canvas.drawCircle(const Offset(31.5, 31.5), 2.6, sari);
      case TebesirCizimi.bingo:
        // Oyundaki kart gibi 4 satır, 3 sütun
        for (final x in [11.0, 22.0, 33.0]) {
          for (final y in [7.0, 17.0, 27.0, 37.0]) {
            canvas.drawCircle(Offset(x, y), 2.8, beyaz);
          }
        }
      case TebesirCizimi.top10:
        // Sıralı liste: solda sıra çizgileri (sarı), sağda satırlar; ilk iki satır dolu, kalanlar boş
        for (final (i, y) in [9.0, 17.0, 25.0, 33.0].indexed) {
          canvas.drawLine(Offset(7, y), Offset(10, y), sari);
          if (i < 2) {
            canvas.drawLine(Offset(15, y), Offset(37, y), beyaz);
          } else {
            for (var x = 15.0; x < 37; x += 5) {
              canvas.drawLine(Offset(x, y), Offset(math.min(x + 2, 37), y), beyaz);
            }
          }
        }
      case TebesirCizimi.kariyer:
        // Kulüp yolu: oklarla bağlı üç küçük arma, sonuncusu sarı
        Path arma(double x, double y) => Path()
          ..moveTo(x - 5, y - 5)
          ..lineTo(x + 5, y - 5)
          ..lineTo(x + 5, y + 1)
          ..quadraticBezierTo(x + 5, y + 5, x, y + 7)
          ..quadraticBezierTo(x - 5, y + 5, x - 5, y + 1)
          ..close();
        canvas.drawPath(arma(9, 13), beyaz);
        canvas.drawPath(arma(22, 30), beyaz);
        canvas.drawPath(arma(35, 13), sari);
        canvas.drawPath(
          Path()
            ..moveTo(12, 23)
            ..lineTo(17, 28)
            ..moveTo(14, 28.5)
            ..lineTo(17, 28)
            ..lineTo(16.5, 25)
            ..moveTo(27, 28)
            ..lineTo(32, 23)
            ..moveTo(29, 23)
            ..lineTo(32, 23)
            ..lineTo(32, 26),
          beyaz,
        );
    }
  }

  @override
  bool shouldRepaint(_IkonCizeri eski) => eski.cizim != cizim || eski.soluk != soluk;
}

// Günlük ilerleme: biten her oyun için sarı, kalan her oyun için soluk bir tebeşir çentiği
class TebesirCentikleri extends StatelessWidget {
  final int toplam;
  final int biten;

  const TebesirCentikleri({super.key, required this.toplam, required this.biten});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < toplam; i++)
          Padding(
            padding: const EdgeInsets.only(right: 5),
            child: Transform.rotate(
              angle: 0.1,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                width: 2.2,
                height: 17,
                decoration: BoxDecoration(
                  color: i < biten ? Renkler.vurgu : Renkler.kenar,
                  borderRadius: BorderRadius.circular(1),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// Biten oyunun skoru: tebeşirle yazılıp elle daire içine alınmış gibi
class TebesirDamga extends StatelessWidget {
  final String metin;
  final double genislik;

  const TebesirDamga({super.key, required this.metin, this.genislik = 64});

  @override
  Widget build(BuildContext context) {
    final yukseklik = genislik * 0.64;
    return Transform.rotate(
      angle: -0.16,
      child: SizedBox(
        width: genislik,
        height: yukseklik,
        child: CustomPaint(
          painter: _DamgaCizeri(),
          child: Center(
            // Uzun skor ("12/12") ovale değmesin diye biraz küçük yazılır
            child: Text(metin, style: Yazi.tebesir(genislik * (metin.length > 4 ? 0.27 : 0.32), renk: Renkler.vurgu)),
          ),
        ),
      ),
    );
  }
}

// 62x40'lık taslaktan ölçeklenir: bir kez dolanıp başlangıcı geçen el çizimi bir oval
Path _ovalYolu(Size size) {
  final sx = size.width / 62;
  final sy = size.height / 40;
  return Path()
    ..moveTo(9 * sx, 23 * sy)
    ..cubicTo(5 * sx, 9 * sy, 50 * sx, 3 * sy, 56 * sx, 17 * sy)
    ..cubicTo(61 * sx, 31 * sy, 22 * sx, 39 * sy, 10 * sx, 29 * sy)
    ..cubicTo(5 * sx, 25 * sy, 11 * sx, 13 * sy, 24 * sx, 10 * sy);
}

class _DamgaCizeri extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      _ovalYolu(size),
      Paint()
        ..color = Renkler.vurgu
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.7
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_DamgaCizeri eski) => false;
}

// Doğru cevapta bir kez çizilip kaybolan tebeşir tiki: 350 ms çizilir, 500 ms durur, 250 ms'de kaybolur.
// Telefonda animasyonlar kapalıysa tam tik 600 ms görünür.
class TebesirTiki extends StatefulWidget {
  final double boyut;
  final Color renk;

  const TebesirTiki({super.key, this.boyut = 40, this.renk = Renkler.basari});

  @override
  State<TebesirTiki> createState() => _TebesirTikiState();
}

class _TebesirTikiState extends State<TebesirTiki> with SingleTickerProviderStateMixin {
  static const _cizim = 350;
  static const _durma = 500;
  static const _kaybolma = 250;
  static const _toplam = _cizim + _durma + _kaybolma;

  // preserve: animasyonlar kapalıyken Flutter süreyi kısaltır, tik görünmeden kaybolurdu
  late final _animasyon = AnimationController(vsync: this, animationBehavior: AnimationBehavior.preserve);
  bool _basladi = false;
  bool _animasyonsuz = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_basladi) return;
    _basladi = true;
    _animasyonsuz = MediaQuery.disableAnimationsOf(context);
    _animasyon
      ..duration = Duration(milliseconds: _animasyonsuz ? 600 : _toplam)
      ..forward();
  }

  @override
  void dispose() {
    _animasyon.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: _animasyon,
          builder: (context, _) {
            if (_animasyon.isCompleted) return const SizedBox.shrink();
            final ms = _animasyon.value * _toplam;
            return CustomPaint(
              size: Size.square(widget.boyut),
              painter: _TikCizeri(
                renk: widget.renk,
                oran: _animasyonsuz ? 1 : Curves.easeOut.transform((ms / _cizim).clamp(0.0, 1.0)),
                opaklik: _animasyonsuz ? 1 : ((_toplam - ms) / _kaybolma).clamp(0.0, 1.0),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _TikCizeri extends CustomPainter {
  final Color renk;
  final double oran; // Yolun çizilen bölümü
  final double opaklik;

  _TikCizeri({required this.renk, required this.oran, required this.opaklik});

  @override
  void paint(Canvas canvas, Size size) {
    final o = size.width / 100;
    final yol = Path()
      ..moveTo(10 * o, 52 * o)
      ..lineTo(38 * o, 80 * o)
      ..lineTo(90 * o, 18 * o);
    final olcu = yol.computeMetrics().first;
    final cizilen = olcu.extractPath(0, olcu.length * oran);
    Paint kalem(double alfa) => Paint()
      ..color = renk.withValues(alpha: alfa * opaklik)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.11
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(cizilen.shift(const Offset(0.7, 0.5)), kalem(0.28));
    canvas.drawPath(cizilen, kalem(0.92));
  }

  @override
  bool shouldRepaint(_TikCizeri eski) => eski.oran != oran || eski.opaklik != opaklik || eski.renk != renk;
}

// Bitiş ekranında skorun etrafına çizilen sarı oval ve iyi sonuçta bir kez saçılan tebeşir tozu.
// kutla: oyun bu oturumda bitti, oval 500 ms'de çizilir. false ise (bitmiş oyun tekrar açıldı) oval hazır gelir, toz yoktur.
class TebesirKutlamasi extends StatefulWidget {
  final Widget child;
  final bool kutla;
  final bool toz;

  const TebesirKutlamasi({super.key, required this.child, this.kutla = false, this.toz = false});

  // Tozun çıktığı en düşük skor oranı ("ÇOK İYİ" ve "KUSURSUZ")
  static bool iyiSonuc(int skor, int toplam) => toplam > 0 && skor / toplam >= 0.6;

  @override
  State<TebesirKutlamasi> createState() => _TebesirKutlamasiState();
}

// Canlı tutulur: bitiş ekranı kaydırılıp geri gelinince kutlama tekrar oynamasın
class _TebesirKutlamasiState extends State<TebesirKutlamasi>
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  static const _ovalSuresi = 500;
  static const _tozSuresi = 1200;

  late final _animasyon =
      AnimationController(vsync: this, duration: const Duration(milliseconds: _tozSuresi), value: 1);
  bool _basladi = false;

  @override
  bool get wantKeepAlive => widget.kutla;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_basladi) return;
    _basladi = true;
    if (widget.kutla && !MediaQuery.disableAnimationsOf(context)) _animasyon.forward(from: 0);
  }

  @override
  void dispose() {
    _animasyon.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return AnimatedBuilder(
      animation: _animasyon,
      builder: (context, child) {
        final t = _animasyon.value;
        return CustomPaint(
          foregroundPainter: _KutlamaCizeri(
            oval: Curves.easeInOut.transform((t * _tozSuresi / _ovalSuresi).clamp(0.0, 1.0)),
            toz: widget.toz && t < 1 ? t : null,
          ),
          child: child,
        );
      },
      // Yanlarda ovalin payı: yanındaki birim yazısına ("kutu", "doğru") değmez
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: widget.child),
    );
  }
}

class _KutlamaCizeri extends CustomPainter {
  final double oval; // Ovalin çizilen bölümü
  final double? toz; // Tozun ilerlemesi (0-1); null: toz yok

  _KutlamaCizeri({required this.oval, required this.toz});

  // Taslaktaki ovalin gerçek sınırları (62x40'lık tahtada)
  static const _taslak = Rect.fromLTRB(8.2, 9.0, 56.4, 33.5);

  // Sabit tohum: her seferinde aynı saçılma
  static final List<({double aci, double uzaklik, double boy, Color renk, bool arti})> _parcalar = () {
    final r = math.Random(7);
    const renkler = [Renkler.vurgu, Renkler.metin, Renkler.basari];
    return [
      for (var i = 0; i < 40; i++)
        (
          aci: r.nextDouble() * 2 * math.pi,
          uzaklik: 0.45 + r.nextDouble() * 0.55,
          boy: 1.4 + r.nextDouble() * 1.6,
          renk: renkler[i % renkler.length],
          arti: i.isEven,
        ),
    ];
  }();

  @override
  void paint(Canvas canvas, Size size) {
    // Oval skorun üstüne ve altına en fazla 4 px taşar, başlığa değmez
    final hedef = Rect.fromLTRB(2, -4, size.width - 2, size.height + 4);
    final tuval = Size(62 * hedef.width / _taslak.width, 40 * hedef.height / _taslak.height);
    final yol = _ovalYolu(tuval).shift(Offset(
      hedef.left - _taslak.left * tuval.width / 62,
      hedef.top - _taslak.top * tuval.height / 40,
    ));
    final kalem = Paint()
      ..color = Renkler.vurgu
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    for (final olcu in yol.computeMetrics()) {
      canvas.drawPath(olcu.extractPath(0, olcu.length * oval), kalem);
    }

    final t = toz;
    if (t == null) return;
    final merkez = size.center(Offset.zero);
    final yayilma = Curves.easeOutCubic.transform(t);
    for (final p in _parcalar) {
      final d = p.uzaklik * yayilma;
      final yer = merkez + Offset(math.cos(p.aci) * size.width * 1.1 * d, math.sin(p.aci) * size.height * 1.3 * d);
      final boya = Paint()
        ..color = p.renk.withValues(alpha: (1 - t) * 0.9)
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round;
      if (p.arti) {
        canvas.drawLine(yer - Offset(p.boy + 1, 0), yer + Offset(p.boy + 1, 0), boya);
        canvas.drawLine(yer - Offset(0, p.boy + 1), yer + Offset(0, p.boy + 1), boya);
      } else {
        canvas.drawCircle(yer, p.boy, boya);
      }
    }
  }

  @override
  bool shouldRepaint(_KutlamaCizeri eski) => eski.oval != oval || eski.toz != toz;
}

// Yatay tebeşir kesik çizgisi (bölüm ayırıcı)
class KesikCizgi extends StatelessWidget {
  final Color renk;

  const KesikCizgi({super.key, this.renk = Renkler.kenar});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 1.5,
      width: double.infinity,
      child: CustomPaint(painter: _KesikCizgiCizeri(renk)),
    );
  }
}

class _KesikCizgiCizeri extends CustomPainter {
  final Color renk;

  _KesikCizgiCizeri(this.renk);

  @override
  void paint(Canvas canvas, Size size) {
    final kalem = Paint()
      ..color = renk
      ..strokeWidth = size.height;
    for (var x = 0.0; x < size.width; x += 9) {
      canvas.drawLine(Offset(x, size.height / 2), Offset(math.min(x + 5, size.width), size.height / 2), kalem);
    }
  }

  @override
  bool shouldRepaint(_KesikCizgiCizeri eski) => eski.renk != renk;
}

// Kenarı tebeşirle çizilmiş kutu. Kesik kenar "yarım kaldı" ya da "yakında" demektir.
class TebesirKutusu extends StatelessWidget {
  final Widget child;
  final Color kenarRengi;
  final bool kesik;
  final Color? dolgu;
  final EdgeInsetsGeometry padding;
  final double kose;

  const TebesirKutusu({
    super.key,
    required this.child,
    this.kenarRengi = Renkler.kenar,
    this.kesik = false,
    this.dolgu,
    this.padding = const EdgeInsets.all(12),
    this.kose = 6,
  });

  @override
  Widget build(BuildContext context) {
    if (!kesik) {
      return AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: padding,
        decoration: BoxDecoration(
          color: dolgu,
          borderRadius: BorderRadius.circular(kose),
          border: Border.all(color: kenarRengi, width: 1.5),
        ),
        child: child,
      );
    }
    return CustomPaint(
      painter: _KesikKenarCizeri(kenarRengi, kose),
      child: Container(
        padding: padding,
        decoration: BoxDecoration(color: dolgu, borderRadius: BorderRadius.circular(kose)),
        child: child,
      ),
    );
  }
}

class _KesikKenarCizeri extends CustomPainter {
  final Color renk;
  final double kose;

  _KesikKenarCizeri(this.renk, this.kose);

  @override
  void paint(Canvas canvas, Size size) {
    final kalem = Paint()
      ..color = renk
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final cerceve = RRect.fromRectAndRadius((Offset.zero & size).deflate(0.75), Radius.circular(kose));
    for (final olcu in (Path()..addRRect(cerceve)).computeMetrics()) {
      for (var d = 0.0; d < olcu.length; d += 9) {
        canvas.drawPath(olcu.extractPath(d, math.min(d + 5, olcu.length)), kalem);
      }
    }
  }

  @override
  bool shouldRepaint(_KesikKenarCizeri eski) => eski.renk != renk || eski.kose != kose;
}

// Ekranların arkasındaki tahta: üstten hafif ışık alan koyu yeşil
class TahtaZemini extends StatelessWidget {
  final Widget child;

  const TahtaZemini({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -1.1),
          radius: 1.3,
          colors: [Renkler.arkaPlanAcik, Renkler.arkaPlan],
        ),
      ),
      child: child,
    );
  }
}

// Küçük büyük harfli tebeşir etiketi: "K", "ORTA · 60 SN", "TEK MOD"
class TebesirEtiket extends StatelessWidget {
  final String metin;
  final bool secili;
  final bool kesik;

  const TebesirEtiket(this.metin, {super.key, this.secili = false, this.kesik = false});

  @override
  Widget build(BuildContext context) {
    final renk = secili ? Renkler.vurgu : Renkler.metinIkincil;
    return TebesirKutusu(
      kenarRengi: secili ? Renkler.vurgu : Renkler.kenar,
      kesik: kesik,
      kose: 3,
      padding: const EdgeInsets.fromLTRB(5, 3, 5, 2),
      child: Text(Yazi.buyuk(metin), style: Yazi.etiket(boyut: 9.5, renk: renk)),
    );
  }
}
