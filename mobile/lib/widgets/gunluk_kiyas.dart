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
// "Bugünkü oyununu oynadın" kartında oyun kimliği bilinmez: oyunTipi verilir, kimlik kullanıcının bugünkü bitmiş
// kaydından okunur (okunamazsa kıyas görünmez).
class GunlukKiyasi extends StatelessWidget {
  final String? oyunId;
  final String? oyunTipi; // oyunId yoksa bugünkü kaydın oyun tipi (kesisim_orta gibi)
  final String oyun; // kesisim, bonservis, izgara, bingo, top10
  final int? enYuksek; // Verilmezse oyunun en yüksek skoru (oyunModlari)
  // Sorulu oyunlarda (Kesişim, Bonservis) soru sayısı: sunucu skoru her doğruya 2 verir; çubuklar doğru sayısıyla
  // (skor / (en yüksek skor / soru sayısı), 0–5) gösterilir. Kıyas yüzdesi sunucu skoruyla hesaplanır, değişmez.
  final int? soruSayisi;
  final int? skor; // Sunucu skoru göndermezse vurgulanacak skor (sunucu ölçüsünde)

  const GunlukKiyasi({
    super.key,
    required this.oyunId,
    this.oyunTipi,
    required this.oyun,
    this.enYuksek,
    this.soruSayisi,
    this.skor,
  });

  @override
  Widget build(BuildContext context) {
    if (oyunId == null && oyunTipi == null) return const SizedBox.shrink();
    return Consumer(
      builder: (context, ref, _) {
        final id = oyunId ?? ref.watch(bugunkuOyunIdProvider(oyunTipi!)).value;
        if (id == null) return const SizedBox.shrink();
        final kiyas = ref.watch(gunlukKiyasProvider(id)).value;
        if (kiyas == null) return const SizedBox.shrink();
        final ust = enYuksek ?? _oyununEnYuksegi();
        final adim = soruSayisi == null || soruSayisi! <= 0 ? 1 : ust ~/ soruSayisi!;
        final bolen = adim < 1 ? 1 : adim;
        final vurgu = kiyas.skor ?? skor;
        return _Kiyas(
          kiyas: kiyas,
          dagilim: bolen == 1
              ? kiyas.dagilim
              : {
                  for (final MapEntry(:key, :value) in kiyas.dagilim.entries) key ~/ bolen: value,
                },
          enYuksek: ust ~/ bolen,
          skor: vurgu == null ? null : vurgu ~/ bolen,
        );
      },
    );
  }

  int _oyununEnYuksegi() => oyunModlari.where((m) => m.tip == oyun).firstOrNull?.maksimumSkor ?? 0;
}

class _Kiyas extends StatelessWidget {
  final GunlukKiyas kiyas;
  final Map<int, int> dagilim; // Gösterilecek ölçüde (Kesişim ve Bonservis'te doğru sayısı)
  final int enYuksek;
  final int? skor;

  const _Kiyas({required this.kiyas, required this.dagilim, required this.enYuksek, required this.skor});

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
          if (kiyas.yeterli && dagilim.isNotEmpty && enYuksek > 0) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: SkorCubuklari(dagilim: dagilim, enYuksek: enYuksek, vurgu: skor),
            ),
          ],
        ],
      ),
    );
  }
}
