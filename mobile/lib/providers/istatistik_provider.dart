import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/istatistik.dart';
import '../services/oyun_deposu.dart';

// Profilim → İstatistiklerim (064). Hata ekranda "Tekrar dene" ile gösterilir; aşağı çekince yenilenir.
final istatistiklerProvider = FutureProvider.autoDispose<Istatistikler>((ref) {
  return ref.read(oyunDeposuProvider).istatistiklerim();
});
