import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../dil/dil.dart';
import '../providers/devam_teklifi_provider.dart';
import '../providers/reklam_provider.dart';
import '../theme/renkler.dart';
import '../theme/yazi.dart';

// Oyun ekranının gövdesini sarar. Oyun "devam bekliyor" durumundayken (070) tahta bulanıktır ve okunamaz, hiçbir
// girdi alınmaz; üstte reklam teklifi durur. Teklif yokken gövde olduğu gibi görünür.
class DevamKapisi extends ConsumerWidget {
  final String oyunTipi; // Günlük oyun tipi (ör. kesisim_zor)
  final Widget child;

  const DevamKapisi({super.key, required this.oyunTipi, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final durum = ref.watch(devamTeklifiProvider(oyunTipi));
    ref.listen(devamTeklifiProvider(oyunTipi), (onceki, simdiki) {
      if (simdiki.basarisiz && onceki?.basarisiz != true) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(ceviri('ad.reward_failed'))));
      }
    });

    // Ağaç iki durumda da aynıdır: yazma alanı ve kaydırma konumu, oyun devam edince yerinde kalır
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          excluding: durum.bekliyor,
          child: ExcludeFocus(
            excluding: durum.bekliyor, // Klavye de kapanır
            child: AbsorbPointer(
              absorbing: durum.bekliyor,
              child: ImageFiltered(
                enabled: durum.bekliyor,
                imageFilter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: child,
              ),
            ),
          ),
        ),
        if (durum.bekliyor) _Teklif(oyunTipi: oyunTipi, durum: durum),
      ],
    );
  }
}

class _Teklif extends ConsumerWidget {
  final String oyunTipi;
  final DevamDurumu durum;

  const _Teklif({required this.oyunTipi, required this.durum});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ColoredBox(
      color: Renkler.arkaPlan.withValues(alpha: 0.6),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Container(
            key: const ValueKey('devam_teklifi'),
            constraints: const BoxConstraints(maxWidth: 380),
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 14),
            decoration: BoxDecoration(
              color: Renkler.yuzey,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Renkler.kenar, width: 1.5),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: durum.asama == DevamAsamasi.teklif ? _teklif(ref) : _bekleme(),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _teklif(WidgetRef ref) {
    final teklif = durum.teklif!;
    final notifier = ref.read(devamTeklifiProvider(oyunTipi).notifier);
    return [
      Text(
        teklif.ekCan ? ceviri('ad.out_of_lives_title') : ceviri('ad.time_up_title'),
        textAlign: TextAlign.center,
        style: Yazi.baslik(24, kalinlik: FontWeight.w900),
      ),
      const SizedBox(height: 18),
      // Oyuna dönünce süren teklifte reklam henüz yüklenmemiş olabilir: yüklenince açılır
      ValueListenableBuilder(
        valueListenable: ref.watch(odulluReklamProvider).hazir,
        builder: (context, hazir, _) => FilledButton.icon(
          onPressed: hazir ? notifier.izle : null,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          icon: const Icon(Icons.play_circle_outline_rounded),
          label: Text(
            teklif.ekCan ? ceviri('ad.extra_life_button') : ceviri('ad.extra_time_button', {'seconds': teklif.ekSaniye!}),
          ),
        ),
      ),
      const SizedBox(height: 6),
      TextButton(
        onPressed: notifier.bitir,
        style: TextButton.styleFrom(foregroundColor: Renkler.metinIkincil),
        child: Text(ceviri('ad.decline')),
      ),
      const SizedBox(height: 4),
      Text(
        ceviri('ad.offer_expires', {'seconds': durum.kalan}),
        textAlign: TextAlign.center,
        style: const TextStyle(color: Renkler.metinSoluk, fontSize: 13),
      ),
    ];
  }

  List<Widget> _bekleme() => [
        const Center(
          child: SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.5, color: Renkler.vurgu)),
        ),
        if (durum.asama == DevamAsamasi.kontrol) ...[
          const SizedBox(height: 14),
          Text(
            ceviri('ad.verifying'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Renkler.metinIkincil, fontSize: 15),
          ),
        ],
        const SizedBox(height: 8),
      ];
}
