import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/gunluk_kiyas.dart';
import '../models/oyun_modu.dart';
import '../providers/kiyas_provider.dart';
import '../theme/renkler.dart';
import '../theme/yazi.dart';
import 'skor_cubuklari.dart';

// Bitiş ekranında puan kartının altında: "Bugün bitiren 1.239 kişinin %72'sinden iyisin." ve skor dağılımı (063).
// Yüklenirken ve okunamazsa hiçbir şey göstermez; bitiş ekranı eskisi gibi kalır. Paylaşıma eklenmez.
class GunlukKiyasi extends StatelessWidget {
  final String? oyunId;
  final String oyun; // kesisim, bonservis, izgara, bingo, top10
  final int? enYuksek; // Verilmezse oyunun en yüksek skoru (oyunModlari)
  // Sorulu oyunlarda (Kesişim, Bonservis) soru sayısı: çubuklar en yüksek skor / soru sayısı adımla çizilir
  // (her doğru 2 skor, ara skorlar olmaz)
  final int? soruSayisi;
  final int? skor; // Sunucu skoru göndermezse vurgulanacak skor

  const GunlukKiyasi({super.key, required this.oyunId, required this.oyun, this.enYuksek, this.soruSayisi, this.skor});

  @override
  Widget build(BuildContext context) {
    final id = oyunId;
    if (id == null) return const SizedBox.shrink();
    return Consumer(
      builder: (context, ref, _) {
        final kiyas = ref.watch(gunlukKiyasProvider(id)).value;
        if (kiyas == null) return const SizedBox.shrink();
        final ust = enYuksek ?? _oyununEnYuksegi();
        final adim = soruSayisi == null || soruSayisi! <= 0 ? 1 : ust ~/ soruSayisi!;
        return _Kiyas(kiyas: kiyas, enYuksek: ust, adim: adim < 1 ? 1 : adim, skor: kiyas.skor ?? skor);
      },
    );
  }

  int _oyununEnYuksegi() => oyunModlari.where((m) => m.tip == oyun).firstOrNull?.maksimumSkor ?? 0;
}

class _Kiyas extends StatelessWidget {
  final GunlukKiyas kiyas;
  final int enYuksek;
  final int adim;
  final int? skor;

  const _Kiyas({required this.kiyas, required this.enYuksek, required this.adim, required this.skor});

  @override
  Widget build(BuildContext context) {
    final c = kiyasCumlesi(kiyas);
    final yazi = Yazi.tebesir(18, renk: c.soluk ? Renkler.metinSoluk : Renkler.metin, kalinlik: FontWeight.w400);

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        children: [
          Text.rich(
            TextSpan(children: [
              TextSpan(text: c.once),
              if (c.vurgu case final v?)
                TextSpan(text: v, style: const TextStyle(color: Renkler.vurgu, fontWeight: FontWeight.w700)),
              if (c.sonra.isNotEmpty) TextSpan(text: c.sonra),
            ]),
            textAlign: TextAlign.center,
            style: c.soluk ? yazi.copyWith(fontSize: 15) : yazi,
          ),
          if (kiyas.yeterli && kiyas.dagilim.isNotEmpty && enYuksek > 0) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: SkorCubuklari(dagilim: kiyas.dagilim, enYuksek: enYuksek, adim: adim, vurgu: skor),
            ),
          ],
        ],
      ),
    );
  }
}
