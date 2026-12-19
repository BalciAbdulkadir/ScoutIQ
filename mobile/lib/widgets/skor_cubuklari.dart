import 'package:flutter/material.dart';
import '../dil/dil.dart';
import '../theme/renkler.dart';
import '../theme/yazi.dart';

// Skor dağılımı: 0'dan en yüksek skora kadar her skor için bir çubuk, yüksekliği o skoru kaç kez (kaç kişi) aldığı.
// vurgu skorunun çubuğu sarı, diğerleri soluk tebeşir. Eksen yazısı yok, sadece çubukların altında skor rakamları.
// adim: skorun artış miktarı (Kesişim ve Bonservis'te her doğru 2, ara skorlar çizilmez).
// Bitiş ekranındaki günlük kıyasta (063) ve İstatistiklerim'de kullanılır.
class SkorCubuklari extends StatelessWidget {
  final Map<int, int> dagilim;
  final int enYuksek;
  final int adim;
  final int? vurgu;
  final double yukseklik; // Sadece çubuk alanı; altındaki rakamlar ayrıca yer kaplar

  const SkorCubuklari({
    super.key,
    required this.dagilim,
    required this.enYuksek,
    this.adim = 1,
    this.vurgu,
    this.yukseklik = 56,
  });

  @override
  Widget build(BuildContext context) {
    final adimlar = adim < 1 ? 1 : adim;
    // Dağılımda en yüksekten büyük skor varsa (eski kayıt) eksen ona kadar uzar
    final ust = [enYuksek, ...dagilim.keys].reduce((a, b) => a > b ? a : b);
    final skorlar = [for (var s = 0; s <= ust; s += adimlar) s];
    final enCok = dagilim.values.fold<int>(0, (a, b) => a > b ? a : b);

    return Semantics(
      label: ceviri('comparison.distribution_semantics'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (i, skor) in skorlar.indexed) ...[
            if (i > 0) const SizedBox(width: 3),
            Expanded(child: _Cubuk(skor: skor, oran: enCok == 0 ? 0 : (dagilim[skor] ?? 0) / enCok, vurgu: skor == vurgu, yukseklik: yukseklik)),
          ],
        ],
      ),
    );
  }
}

class _Cubuk extends StatelessWidget {
  final int skor;
  final double oran;
  final bool vurgu;
  final double yukseklik;

  const _Cubuk({required this.skor, required this.oran, required this.vurgu, required this.yukseklik});

  @override
  Widget build(BuildContext context) {
    final renk = vurgu ? Renkler.vurgu : Renkler.metin.withValues(alpha: 0.35);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: yukseklik,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              // Hiç alınmamış skor da ince bir çizgiyle görünür
              height: oran == 0 ? 2 : (yukseklik * oran).clamp(3, yukseklik),
              decoration: BoxDecoration(
                color: oran == 0 ? Renkler.kenar : renk,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(2)),
              ),
            ),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          '$skor',
          maxLines: 1,
          style: TextStyle(
            fontFamily: Yazi.govdeAilesi,
            fontSize: 10,
            fontWeight: vurgu ? FontWeight.w700 : FontWeight.w500,
            color: vurgu ? Renkler.vurgu : Renkler.metinSoluk,
            height: 1.1,
          ),
        ),
      ],
    );
  }
}
