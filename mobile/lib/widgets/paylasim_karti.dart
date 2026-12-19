import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';
import '../dil/dil.dart';
import '../models/paylasim_karti.dart';
import '../providers/hub_provider.dart' show gunAyYil;
import '../theme/renkler.dart';
import '../theme/yazi.dart';
import 'logo.dart';

// Sonuç paylaşım kartı (Tebeşir Tahtası). Kart her zaman sabit mantıksal boyutta çizilir; PNG'ye 3 katıyla çevrilir
// (hikaye 1080 x 1920, kare 1080 x 1080). Cevap ele vermez: sadece kutular, skor, puan, seri, oyun, zorluk, süre, tarih
// ve Izgara'da nadirlik skoru.

enum KartBicimi {
  hikaye(Size(360, 640)), // Hikaye (9:16)
  kare(Size(360, 360)); // Kare (1:1)

  final Size boyut;
  const KartBicimi(this.boyut);
}

// Zeminin kenarlarındaki koyu ton (radyal degradenin son durağı)
const _zeminKenari = Color(0xFF0E2C20);

class PaylasimKarti extends StatelessWidget {
  final PaylasimKartiVerisi veri;
  final KartBicimi bicim;

  const PaylasimKarti({super.key, required this.veri, required this.bicim});

  @override
  Widget build(BuildContext context) {
    final hikaye = bicim == KartBicimi.hikaye;
    // Telefonun yazı boyutu ayarı kartı büyütüp taşırmasın: PNG her telefonda aynı çıkar
    return MediaQuery.withNoTextScaling(
      child: DefaultTextStyle(
        style: const TextStyle(fontFamily: Yazi.govdeAilesi, color: Renkler.metin, decoration: TextDecoration.none),
        child: SizedBox.fromSize(
          size: bicim.boyut,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: hikaye ? const Alignment(0, -0.65) : const Alignment(-0.4, -0.6),
                radius: hikaye ? 1.45 : 1.25,
                colors: const [Renkler.arkaPlanAcik, Renkler.arkaPlan, _zeminKenari],
                stops: const [0, 0.55, 1],
              ),
            ),
            child: Stack(
              children: [
                Positioned.fill(child: CustomPaint(painter: _SahaCizimi(bicim))),
                Positioned.fill(child: hikaye ? _HikayeYerlesimi(veri) : _KareYerlesimi(veri)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// --- Hikaye (9:16): yukarıdan aşağıya ortalı. Instagram'ın üst çubuğu ve alt yanıt alanı için güvenli boşluk. ---
class _HikayeYerlesimi extends StatelessWidget {
  final PaylasimKartiVerisi veri;

  const _HikayeYerlesimi(this.veri);

  @override
  Widget build(BuildContext context) {
    final haplar = _haplar(veri);
    return Padding(
      padding: const EdgeInsets.fromLTRB(30, 60, 30, 50),
      child: Column(
        children: [
          Expanded(
            child: Column(
              children: [
                const FootyLoreLogo(genislik: 176),
                const SizedBox(height: 8),
                _TekSatir(
                  Text(
                    '${gunAyYil(veri.tarih)} · ${veri.gununOyunu}',
                    style: Yazi.tebesir(14, renk: Renkler.metinIkincil, kalinlik: FontWeight.w400),
                  ),
                ),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(veri.oyunAdi, maxLines: 1, style: Yazi.baslik(50, kalinlik: FontWeight.w900)),
                ),
                if (haplar.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 6, alignment: WrapAlignment.center, children: haplar),
                ],
                const SizedBox(height: 16),
                // Taşarsa önce gövde kutuları küçülür, yazılar küçülmez
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: _TebesirCercevesi(aci: -1.2, child: _Govde(veri)),
                  ),
                ),
                const SizedBox(height: 14),
                _TekSatir(_Skor(veri, buyuk: 48, kucuk: 30)),
                if (veri.nadirlik case final n?) ...[const SizedBox(height: 4), _TekSatir(_NadirlikYazisi(n))],
                if (_puanSeri(veri, boyut: 14) case final satir?) ...[const SizedBox(height: 8), _TekSatir(satir)],
              ],
            ),
          ),
          const SizedBox(height: 12),
          _TekSatir(Text(veri.cagri, style: Yazi.tebesir(20, kalinlik: FontWeight.w400))),
          const SizedBox(height: 12),
          const _TekSatir(_PlayHapi(boyut: 13)),
        ],
      ),
    );
  }
}

// --- Kare (1:1): üstte logo ve tarih, ortada gövde ve skor yan yana, altta çağrı ve Play hapı ---
class _KareYerlesimi extends StatelessWidget {
  final PaylasimKartiVerisi veri;

  const _KareYerlesimi(this.veri);

  @override
  Widget build(BuildContext context) {
    final etiket = [
      if (veri.zorluk case final z?)
        TextSpan(
          text: Yazi.buyuk(zorlukMetni(z)),
          style: TextStyle(color: _zorlukRengi(z)),
        ),
      if (veri.sure case final s?) TextSpan(text: Yazi.buyuk(ceviri('timer.seconds_short', {'seconds': s}))),
      if (veri.cansiz) TextSpan(text: Yazi.buyuk(ceviri('setup.no_lives_title'))),
    ];
    final altSatir = [if (veri.puanVar) ceviri('share.points', {'count': veri.puan!}), if (veri.seriVar) ceviri('share.streak', {'count': veri.seri!})];

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 22),
      child: Column(
        children: [
          Row(
            children: [
              const FootyLoreLogo(genislik: 128),
              const SizedBox(width: 12),
              Expanded(
                child: _TekSatir(
                  Text(
                    gunAyYil(veri.tarih),
                    style: Yazi.tebesir(13, renk: Renkler.metinIkincil, kalinlik: FontWeight.w400),
                  ),
                  hiza: Alignment.centerRight,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  flex: 11,
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: _TebesirCercevesi(aci: -1.5, child: _Govde(veri)),
                    ),
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  flex: 9,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(veri.oyunAdi, maxLines: 1, style: Yazi.baslik(34, kalinlik: FontWeight.w900)),
                      ),
                      if (etiket.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        _TekSatir(
                          hiza: Alignment.centerLeft,
                          Text.rich(
                            TextSpan(
                              children: [
                                for (final (i, parca) in etiket.indexed) ...[
                                  if (i > 0) const TextSpan(text: ' · '),
                                  parca,
                                ],
                              ],
                            ),
                            maxLines: 1,
                            style: const TextStyle(
                              fontFamily: Yazi.govdeAilesi,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
                              color: Renkler.metinIkincil,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                      _TekSatir(_Skor(veri, buyuk: 46, kucuk: 26), hiza: Alignment.centerLeft),
                      if (veri.nadirlik case final n?) _TekSatir(_NadirlikYazisi(n), hiza: Alignment.centerLeft),
                      if (altSatir.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        _TekSatir(
                          hiza: Alignment.centerLeft,
                          Text(
                            altSatir.join(' · '),
                            maxLines: 1,
                            style: const TextStyle(
                              fontFamily: Yazi.govdeAilesi,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Renkler.metin,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const SizedBox(
            height: 1,
            width: double.infinity,
            child: CustomPaint(painter: _KesikCizgi()),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _TekSatir(
                  Text(ceviri('share.challenge_square'), style: Yazi.tebesir(16, kalinlik: FontWeight.w400)),
                  hiza: Alignment.centerLeft,
                ),
              ),
              const SizedBox(width: 10),
              const Flexible(child: _TekSatir(_PlayHapi(boyut: 11), hiza: Alignment.centerRight)),
            ],
          ),
        ],
      ),
    );
  }
}

// --- Ortak parçalar ---

// Skorun altındaki "Nadirlik 143" (sadece Izgara)
class _NadirlikYazisi extends StatelessWidget {
  final int nadirlik;

  const _NadirlikYazisi(this.nadirlik);

  @override
  Widget build(BuildContext context) =>
      Text(ceviri('share.rarity', {'score': nadirlik}), maxLines: 1, style: Yazi.tebesir(16, renk: Renkler.metinIkincil, kalinlik: FontWeight.w400));
}

// Tek satırlık yazı: sığmazsa küçülür, alt satıra geçmez ve taşmaz (gerçek yazı tipiyle normalde sığar)
class _TekSatir extends StatelessWidget {
  final Widget child;
  final AlignmentGeometry hiza;

  const _TekSatir(this.child, {this.hiza = Alignment.center});

  @override
  Widget build(BuildContext context) => FittedBox(fit: BoxFit.scaleDown, alignment: hiza, child: child);
}

Color _zorlukRengi(String zorluk) => switch (zorluk) {
  'kolay' => Renkler.kolay,
  'orta' => Renkler.orta,
  'zor' => Renkler.zor,
  _ => Renkler.metinIkincil,
};

// Zorluk, süre ve "CANSIZ" hapları; hiçbiri yoksa boş liste (satır yer kaplamaz)
List<Widget> _haplar(PaylasimKartiVerisi veri) => [
  if (veri.zorluk case final z?) _Hap(Yazi.buyuk(zorlukMetni(z)), _zorlukRengi(z)),
  if (veri.sure case final s?) _Hap(Yazi.buyuk(ceviri('timer.seconds_short', {'seconds': s})), Renkler.metinIkincil),
  if (veri.cansiz) _Hap(Yazi.buyuk(ceviri('setup.no_lives_title')), Renkler.metinIkincil),
];

class _Hap extends StatelessWidget {
  final String metin;
  final Color renk;

  const _Hap(this.metin, this.renk);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 4, 11.5, 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: renk, width: 1.4),
      ),
      child: Text(
        metin,
        style: TextStyle(
          fontFamily: Yazi.govdeAilesi,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.5,
          color: renk,
          height: 1.2,
        ),
      ),
    );
  }
}

// "7 / 9": doğru/dolu sayısı sarı ve büyük, payda beyaz
class _Skor extends StatelessWidget {
  final PaylasimKartiVerisi veri;
  final double buyuk;
  final double kucuk;

  const _Skor(this.veri, {required this.buyuk, required this.kucuk});

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '${veri.skor}',
            style: Yazi.tebesir(buyuk, renk: Renkler.vurgu),
          ),
          TextSpan(text: ' / ${veri.payda}', style: Yazi.tebesir(kucuk)),
        ],
      ),
      maxLines: 1,
      style: const TextStyle(fontFeatures: Yazi.sabitRakam),
    );
  }
}

// Puan ve seri satırı (hikaye). İkisi de yoksa null: satır yer kaplamaz.
Widget? _puanSeri(PaylasimKartiVerisi veri, {required double boyut}) {
  if (!veri.puanVar && !veri.seriVar) return null;
  final yazi = TextStyle(
    fontFamily: Yazi.govdeAilesi,
    fontSize: boyut,
    fontWeight: FontWeight.w600,
    color: Renkler.metin,
  );
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (veri.puanVar) ...[
        Icon(Icons.star_rounded, size: boyut + 3, color: Renkler.vurgu),
        const SizedBox(width: 4),
        Text(ceviri('share.points', {'count': veri.puan!}), style: yazi),
      ],
      if (veri.puanVar && veri.seriVar) const SizedBox(width: 18),
      if (veri.seriVar) ...[
        Icon(Icons.local_fire_department_rounded, size: boyut + 2, color: Renkler.hata),
        const SizedBox(width: 3),
        Text(ceviri('share.streak', {'count': veri.seri!}), style: yazi),
      ],
    ],
  );
}

// Sarı hap: oynat üçgeni + "Google Play · FootyLore"
class _PlayHapi extends StatelessWidget {
  final double boyut;

  const _PlayHapi({required this.boyut});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: boyut * 1.3, vertical: boyut * 0.65),
      decoration: BoxDecoration(color: Renkler.vurgu, borderRadius: BorderRadius.circular(99)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.play_arrow_rounded, size: boyut + 5, color: Renkler.arkaPlan),
          SizedBox(width: boyut * 0.3),
          Text(
            'Google Play · FootyLore',
            style: TextStyle(
              fontFamily: Yazi.govdeAilesi,
              fontSize: boyut,
              fontWeight: FontWeight.w700,
              color: Renkler.arkaPlan,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

// Gövdenin etrafındaki kesik çizgili tebeşir çerçeve, hafif eğik
class _TebesirCercevesi extends StatelessWidget {
  final double aci; // Derece
  final Widget child;

  const _TebesirCercevesi({required this.aci, required this.child});

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: aci * math.pi / 180,
      child: CustomPaint(
        painter: _KesikCerceve(renk: Renkler.metin.withValues(alpha: 0.45), kose: 14),
        child: Padding(padding: const EdgeInsets.all(12), child: child),
      ),
    );
  }
}

// Oyunun kutuları: satır satır; Top 10'da sıra numaraları ve altında can kalpleri
class _Govde extends StatelessWidget {
  final PaylasimKartiVerisi veri;

  const _Govde(this.veri);

  @override
  Widget build(BuildContext context) {
    final (boyut, aralik) = switch (veri.oyun) {
      'izgara' => (46.0, 10.0),
      'bingo' => (38.0, 8.0),
      'top10' => (40.0, 8.0),
      _ => (46.0, 8.0),
    };
    final siraNumarali = veri.oyun == 'top10';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var s = 0; s < veri.satir; s++) ...[
          if (s > 0) SizedBox(height: aralik),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var k = 0; k < veri.sutun; k++) ...[
                if (k > 0) SizedBox(width: aralik),
                if (s * veri.sutun + k case final i when i < veri.kutular.length)
                  _Kutu(veri.kutular[i], boyut: boyut, sira: siraNumarali ? i + 1 : null)
                else
                  SizedBox.square(dimension: boyut),
              ],
            ],
          ),
        ],
        if (veri.kalpVar) ...[
          const SizedBox(height: 10),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var c = 0; c < veri.toplamCan!; c++) ...[
                if (c > 0) const SizedBox(width: 6),
                c < veri.kalanCan!
                    ? const Icon(Icons.favorite_rounded, size: 22, color: Renkler.can)
                    : const Icon(Icons.favorite_border_rounded, size: 22, color: Renkler.metinSoluk),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _Kutu extends StatelessWidget {
  final KutuDurumu durum;
  final double boyut;
  final int? sira; // Top 10: sol üstteki sıra numarası

  const _Kutu(this.durum, {required this.boyut, this.sira});

  @override
  Widget build(BuildContext context) {
    final kutu = switch (durum) {
      KutuDurumu.dolu => _doluKutu(Renkler.vurgu, alpha: 0.16, isaret: _Isaret.onay),
      // Kariyer'de ipucuyla bilinen soru: sarı çerçeve, dolgusuz, onayın sağ üstünde küçük ipucu noktası
      KutuDurumu.ipuclu => _doluKutu(Renkler.vurgu, alpha: 0, isaret: _Isaret.ipuclu),
      KutuDurumu.yanlis => _doluKutu(Renkler.hata, alpha: 0.14, isaret: _Isaret.carpi),
      KutuDurumu.bos => CustomPaint(
        painter: _KesikCerceve(renk: Renkler.metin.withValues(alpha: 0.35), kose: 9),
        child: SizedBox.square(dimension: boyut),
      ),
    };
    if (sira == null) return kutu;
    return Stack(
      children: [
        kutu,
        Positioned(
          left: 5,
          top: 3,
          child: Text(
            '$sira',
            style: const TextStyle(
              fontFamily: Yazi.govdeAilesi,
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: Renkler.metinIkincil,
              height: 1,
            ),
          ),
        ),
      ],
    );
  }

  Widget _doluKutu(Color renk, {required double alpha, required _Isaret isaret}) => Container(
    width: boyut,
    height: boyut,
    decoration: BoxDecoration(
      color: renk.withValues(alpha: alpha),
      borderRadius: BorderRadius.circular(9),
      border: Border.all(color: renk, width: 2),
    ),
    child: CustomPaint(painter: _IsaretCizimi(isaret, renk)),
  );
}

enum _Isaret { onay, ipuclu, carpi }

class _IsaretCizimi extends CustomPainter {
  final _Isaret isaret;
  final Color renk;

  _IsaretCizimi(this.isaret, this.renk);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final kalem = Paint()
      ..color = renk
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(2.5, w * 0.075)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final yol = switch (isaret) {
      _Isaret.onay || _Isaret.ipuclu =>
        Path()
          ..moveTo(w * 0.29, h * 0.52)
          ..lineTo(w * 0.44, h * 0.66)
          ..lineTo(w * 0.72, h * 0.36),
      _Isaret.carpi =>
        Path()
          ..moveTo(w * 0.34, h * 0.34)
          ..lineTo(w * 0.66, h * 0.66)
          ..moveTo(w * 0.66, h * 0.34)
          ..lineTo(w * 0.34, h * 0.66),
    };
    canvas.drawPath(yol, kalem);
    if (isaret == _Isaret.ipuclu) {
      canvas.drawCircle(Offset(w * 0.78, h * 0.22), math.max(2.5, w * 0.07), Paint()..color = renk);
    }
  }

  @override
  bool shouldRepaint(_IsaretCizimi eski) => eski.isaret != isaret || eski.renk != renk;
}

// Bir yolu kesik çizgilere böler
Path _kesik(Path kaynak, {double cizgi = 6, double bosluk = 5}) {
  final sonuc = Path();
  for (final PathMetric olcu in kaynak.computeMetrics()) {
    var d = 0.0;
    while (d < olcu.length) {
      sonuc.addPath(olcu.extractPath(d, math.min(d + cizgi, olcu.length)), Offset.zero);
      d += cizgi + bosluk;
    }
  }
  return sonuc;
}

// 2 px kesik çizgili yuvarlak köşeli çerçeve (boş kutu ve gövde çerçevesi)
class _KesikCerceve extends CustomPainter {
  final Color renk;
  final double kose;

  _KesikCerceve({required this.renk, required this.kose});

  @override
  void paint(Canvas canvas, Size size) {
    final kalem = Paint()
      ..color = renk
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final dikdortgen = RRect.fromRectAndRadius((Offset.zero & size).deflate(1), Radius.circular(kose));
    canvas.drawPath(_kesik(Path()..addRRect(dikdortgen), cizgi: 5, bosluk: 4), kalem);
  }

  @override
  bool shouldRepaint(_KesikCerceve eski) => eski.renk != renk || eski.kose != kose;
}

// Karenin altındaki ince kesik ayraç
class _KesikCizgi extends CustomPainter {
  const _KesikCizgi();

  @override
  void paint(Canvas canvas, Size size) {
    final kalem = Paint()
      ..color = Renkler.metin.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    final y = size.height / 2;
    canvas.drawPath(
      _kesik(
        Path()
          ..moveTo(0, y)
          ..lineTo(size.width, y),
        cizgi: 5,
        bosluk: 4,
      ),
      kalem..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_KesikCizgi eski) => false;
}

// Arka plandaki soluk tebeşir saha çizimleri ve taktik işaretleri
class _SahaCizimi extends CustomPainter {
  final KartBicimi bicim;

  _SahaCizimi(this.bicim);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final kalem = Paint()
      ..color = Renkler.metin.withValues(alpha: 0.12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final isaret = Paint()
      ..color = Renkler.metin.withValues(alpha: 0.13)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;

    if (bicim == KartBicimi.hikaye) {
      // Altta orta çizgi ve yarım orta yuvarlak
      final orta = Offset(w / 2, h - 40);
      canvas.drawLine(Offset(0, orta.dy), Offset(w, orta.dy), kalem);
      canvas.drawArc(Rect.fromCircle(center: orta, radius: 92), math.pi, math.pi, false, kalem);
      canvas.drawCircle(orta, 2.5, kalem);
      // Üstte ceza sahası
      canvas.drawRect(Rect.fromLTWH(w / 2 - 110, -2, 220, 74), kalem);
      // Solda kesik çizgili kavisli koşu oku
      final ok = Path()
        ..moveTo(22, 330)
        ..quadraticBezierTo(4, 228, 66, 168);
      canvas.drawPath(_kesik(ok, cizgi: 7, bosluk: 6), isaret);
      canvas.drawPath(
        Path()
          ..moveTo(54, 168)
          ..lineTo(66, 168)
          ..lineTo(64, 180),
        isaret,
      );
      // Sağda küçük X, solda küçük daire
      _carpi(canvas, Offset(w - 38, 462), 7, isaret);
      canvas.drawCircle(const Offset(34, 468), 8, isaret);
    } else {
      // Sağ kenarda yarım orta yuvarlak ve orta çizgi
      final orta = Offset(w, h * 0.42);
      canvas.drawLine(Offset(w - 1, 0), Offset(w - 1, h), kalem);
      canvas.drawArc(Rect.fromCircle(center: orta, radius: 82), math.pi / 2, math.pi, false, kalem);
      _carpi(canvas, Offset(w - 46, h - 92), 6, isaret);
      canvas.drawCircle(Offset(w * 0.44, h - 92), 6, isaret);
    }
  }

  void _carpi(Canvas canvas, Offset merkez, double r, Paint kalem) {
    canvas.drawLine(merkez + Offset(-r, -r), merkez + Offset(r, r), kalem);
    canvas.drawLine(merkez + Offset(r, -r), merkez + Offset(-r, r), kalem);
  }

  @override
  bool shouldRepaint(_SahaCizimi eski) => eski.bicim != bicim;
}
