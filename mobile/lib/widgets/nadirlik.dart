import 'package:flutter/material.dart';
import '../dil/dil.dart';
import '../models/nadirlik.dart';
import '../theme/renkler.dart';
import '../theme/yazi.dart';
import 'oyuncu_fotografi.dart';

// Bitiş ekranındaki nadirlik parçaları (062): kutudaki yüzde hapı, tahtanın altındaki nadirlik satırı ve kutuya
// dokununca açılan "en çok yazılanlar" sayfası.

// Kutunun sağ alt köşesindeki küçük hap: "%4". Nadir (%10 ve altı) cevap vurgu renginde.
class YuzdeHapi extends StatelessWidget {
  final int yuzde;

  const YuzdeHapi({super.key, required this.yuzde});

  @override
  Widget build(BuildContext context) {
    final renk = yuzde <= nadirEsigi ? Renkler.vurgu : Renkler.metinIkincil;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: Renkler.arkaPlan.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: renk.withValues(alpha: 0.7)),
      ),
      child: Text(
        yuzdeYazisi(yuzde),
        style: TextStyle(
          fontFamily: Yazi.govdeAilesi,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: renk,
          height: 1.2,
        ),
      ),
    );
  }
}

// Tahtanın altında: "Nadirlik: 143" ve açıklaması; bitiren azsa eşik metni
class NadirlikSatiri extends StatelessWidget {
  final IzgaraNadirlik nadirlik;

  const NadirlikSatiri({super.key, required this.nadirlik});

  @override
  Widget build(BuildContext context) {
    final skor = nadirlik.nadirlik;
    if (!nadirlik.yeterli || skor == null) {
      return Text(
        nadirlikEsikMetni,
        textAlign: TextAlign.center,
        style: const TextStyle(color: Renkler.metinSoluk, fontSize: 13),
      );
    }
    return Column(
      children: [
        Text(ceviri('rarity.score', {'score': skor}), textAlign: TextAlign.center, style: Yazi.tebesir(26, renk: Renkler.vurgu)),
        const SizedBox(height: 2),
        Text(
          ceviri('rarity.lower_is_rarer'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Renkler.metinSoluk, fontSize: 13),
        ),
      ],
    );
  }
}

// Kutuya dokununca: o kutuya en çok yazılan 3 oyuncu ve kullanıcının kendi oyuncusu
Future<void> enCokYazilanlariGoster(
  BuildContext context, {
  required IzgaraNadirlik nadirlik,
  required int hucre,
  required String kutuAdi,
}) {
  final kutu = nadirlik.hucreler[hucre];
  final benim = kutu?.benim;

  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(Yazi.buyuk(ceviri('rarity.most_picked')), style: Yazi.baslik(24, kalinlik: FontWeight.w900)),
            const SizedBox(height: 4),
            Text(kutuAdi, style: const TextStyle(color: Renkler.metinIkincil, fontSize: 14)),
            const SizedBox(height: 14),
            if (!nadirlik.yeterli)
              Text(nadirlikEsikMetni, style: const TextStyle(color: Renkler.metinSoluk, fontSize: 14))
            else if (kutu != null && !kutu.yeterli)
              Text(azDolduranMetni, style: const TextStyle(color: Renkler.metinSoluk, fontSize: 14))
            else if (kutu == null || kutu.enCok.isEmpty)
              Text(ceviri('rarity.nobody_filled'), style: const TextStyle(color: Renkler.metinSoluk, fontSize: 14))
            else
              for (final (i, oyuncu) in kutu.enCok.indexed) _OyuncuSatiri(sira: i + 1, oyuncu: oyuncu),
            const SizedBox(height: 10),
            const Divider(color: Renkler.kenar, height: 1),
            const SizedBox(height: 12),
            if (benim == null)
              Text(ceviri('rarity.left_empty'), style: const TextStyle(color: Renkler.metinIkincil, fontSize: 14))
            else
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: '${ceviri('rarity.your_player')} ', style: const TextStyle(color: Renkler.metinIkincil)),
                  TextSpan(text: benim.isim, style: const TextStyle(color: Renkler.metin, fontWeight: FontWeight.w700)),
                  if (nadirlik.yuzde(hucre) case final y?)
                    TextSpan(
                      text: '  ${yuzdeYazisi(y)}',
                      style: TextStyle(
                        color: y <= nadirEsigi ? Renkler.vurgu : Renkler.metinIkincil,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ]),
                style: const TextStyle(fontSize: 15),
              ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: Text(Yazi.buyuk(ceviri('common.ok'))),
            ),
          ],
        ),
      ),
    ),
  );
}

class _OyuncuSatiri extends StatelessWidget {
  final int sira;
  final NadirlikOyuncusu oyuncu;

  const _OyuncuSatiri({required this.sira, required this.oyuncu});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          SizedBox(width: 22, child: Text('$sira', style: Yazi.tebesir(18, renk: Renkler.metinIkincil))),
          OyuncuFotografi(isim: oyuncu.isim, fotoUrl: oyuncu.fotoUrl, boyut: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              oyuncu.isim,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Renkler.metin, fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
          if (oyuncu.yuzde case final y?) Text(yuzdeYazisi(y), style: Yazi.tebesir(18, renk: Renkler.vurgu)),
        ],
      ),
    );
  }
}

// Bingo kutusunun altındaki oran: "%38"
class KutuOraniYazisi extends StatelessWidget {
  final int yuzde;

  const KutuOraniYazisi({super.key, required this.yuzde});

  @override
  Widget build(BuildContext context) {
    return Text(
      yuzdeMetni(yuzde),
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontFamily: Yazi.govdeAilesi,
        fontSize: 10,
        fontWeight: FontWeight.w700,
        color: Renkler.metinIkincil,
        height: 1.2,
      ),
    );
  }
}
