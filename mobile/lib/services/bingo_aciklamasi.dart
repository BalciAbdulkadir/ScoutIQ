import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Bingo'da kartın üstündeki üç satırlık açıklama, kullanıcının ilk Bingo oyunu bitene kadar gösterilir.
// Bayrak telefonda saklanır. Kurallar "?" düğmesinden her zaman açılır.
const bingoAciklamaAnahtari = 'bingo_aciklama_goruldu';

// Okunamazsa açıklama gösterilir
final bingoAciklamaGorulduProvider = FutureProvider.autoDispose<bool>((ref) async {
  try {
    return (await SharedPreferences.getInstance()).getBool(bingoAciklamaAnahtari) ?? false;
  } catch (_) {
    return false;
  }
});

Future<void> bingoAciklamasiGoruldu() async {
  try {
    await (await SharedPreferences.getInstance()).setBool(bingoAciklamaAnahtari, true);
  } catch (_) {
    // Yazılamazsa açıklama bir sonraki oyunda da görünür
  }
}
