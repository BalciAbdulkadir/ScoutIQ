import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/devam_teklifi.dart';
import '../services/odul_deposu.dart';
import '../services/odullu_reklam.dart';
import '../services/oyun_deposu.dart';
import 'hub_provider.dart' show seriAyrintilariProvider;
import 'istatistik_provider.dart';

// Seri korumayı reklamla doldurma hakkı (070). null: ödüllü reklam kapalı ya da okunamadı. Hak varsa reklam yüklenir.
final seriKorumaOduluProvider = FutureProvider.autoDispose<SeriKorumaOdulu?>((ref) async {
  try {
    final odul = await ref.read(odulDeposuProvider).seriKorumaOdulu();
    if (odul != null && odul.kullanilabilir && ref.mounted) ref.read(odulluReklamProvider).yukle();
    return odul;
  } catch (_) {
    return null;
  }
});

// true: reklam akışı sürüyor
class SeriKorumaDoldurNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  // Reklamı gösterir, sunucu doğrulamasını bekler. true: koruma doldu, false: ödül alınamadı, null: ekran kapandı.
  Future<bool?> doldur() async {
    final kullaniciId = ref.read(oyunDeposuProvider).kullaniciId;
    if (state || kullaniciId == null) return null;
    state = true;

    final depo = ref.read(odulDeposuProvider);
    var doldu = false;
    try {
      final teklifId = await depo.seriKorumaTeklifiAc();
      if (!ref.mounted) return null;
      if (teklifId != null &&
          await ref.read(odulluReklamProvider).goster(teklifId: teklifId, kullaniciId: kullaniciId)) {
        doldu = await oduluBekle(depo, teklifId, surdur: () => ref.mounted) != null;
      }
    } catch (_) {}
    if (!ref.mounted) return null;

    state = false;
    ref.invalidate(seriKorumaOduluProvider);
    if (doldu) {
      ref.invalidate(istatistiklerProvider);
      ref.invalidate(seriAyrintilariProvider);
    }
    return doldu;
  }
}

final seriKorumaDoldurProvider =
    NotifierProvider.autoDispose<SeriKorumaDoldurNotifier, bool>(SeriKorumaDoldurNotifier.new);
