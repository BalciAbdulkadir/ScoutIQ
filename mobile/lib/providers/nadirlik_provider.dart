import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/nadirlik.dart';
import '../services/oyun_deposu.dart';

// Bitiş ekranındaki nadirlik (Izgara) ve kutu oranları (Bingo), 062. Okunamazsa (fonksiyon yok, bağlantı yok, oyun
// bitmemiş) null: bitiş ekranı eskisi gibi görünür.
final izgaraNadirlikProvider = FutureProvider.autoDispose.family<IzgaraNadirlik?, String>((ref, oyunId) async {
  try {
    return await ref.read(oyunDeposuProvider).izgaraNadirlik(oyunId);
  } catch (_) {
    return null;
  }
});

final bingoKutuOranlariProvider = FutureProvider.autoDispose.family<BingoKutuOranlari?, String>((ref, oyunId) async {
  try {
    return await ref.read(oyunDeposuProvider).bingoKutuOranlari(oyunId);
  } catch (_) {
    return null;
  }
});
