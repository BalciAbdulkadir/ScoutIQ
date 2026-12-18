import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/gunluk_kiyas.dart';
import '../services/oyun_deposu.dart';

// Bitiş ekranındaki günlük kıyas (063). Okunamazsa (fonksiyon yok, bağlantı yok, oyun bitmemiş) null: kıyas görünmez,
// bitiş ekranı eskisi gibi kalır.
final gunlukKiyasProvider = FutureProvider.autoDispose.family<GunlukKiyas?, String>((ref, oyunId) async {
  try {
    return await ref.read(oyunDeposuProvider).gunlukKiyas(oyunId);
  } catch (_) {
    return null;
  }
});
