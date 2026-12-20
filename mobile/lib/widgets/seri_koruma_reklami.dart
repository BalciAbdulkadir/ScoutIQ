import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../dil/dil.dart';
import '../providers/hub_provider.dart' show gunAyYil;
import '../providers/seri_koruma_reklami_provider.dart';
import '../providers/reklam_provider.dart';
import '../theme/renkler.dart';

// İstatistiklerim'de, dolmayı bekleyen seri koruma satırının altında: reklam izleyip korumayı hemen doldurma (070).
// Tek reklam bekleyen bütün oyunların korumasını doldurur, 7 günde bir. Ödüllü reklam kapalıysa ya da reklam hazır
// değilse hiçbir şey görünmez.
class SeriKorumaReklami extends ConsumerWidget {
  const SeriKorumaReklami({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final odul = ref.watch(seriKorumaOduluProvider).value;
    final mesgul = ref.watch(seriKorumaDoldurProvider);
    if (odul == null) return const SizedBox.shrink();

    if (!odul.kullanilabilir) {
      final sonraki = odul.sonraki;
      if (sonraki == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          ceviri('ad.freeze_used_week', {'date': gunAyYil(sonraki)}),
          style: const TextStyle(color: Renkler.metinSoluk, fontSize: 13, height: 1.4),
        ),
      );
    }

    return ValueListenableBuilder(
      valueListenable: ref.watch(odulluReklamProvider).hazir,
      builder: (context, hazir, _) {
        if (!hazir && !mesgul) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: OutlinedButton.icon(
            onPressed: mesgul ? null : () => _doldur(context, ref),
            style: OutlinedButton.styleFrom(
              foregroundColor: Renkler.vurgu,
              side: BorderSide(color: mesgul ? Renkler.kenar : Renkler.vurgu, width: 1.4),
            ),
            icon: const Icon(Icons.play_circle_outline_rounded, size: 18),
            label: Text(mesgul ? ceviri('ad.verifying') : ceviri('ad.freeze_button'), textAlign: TextAlign.center),
          ),
        );
      },
    );
  }

  Future<void> _doldur(BuildContext context, WidgetRef ref) async {
    final mesajlar = ScaffoldMessenger.of(context);
    final doldu = await ref.read(seriKorumaDoldurProvider.notifier).doldur();
    if (doldu == null) return;
    mesajlar
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(doldu ? ceviri('ad.freeze_done') : ceviri('ad.reward_failed'))));
  }
}
