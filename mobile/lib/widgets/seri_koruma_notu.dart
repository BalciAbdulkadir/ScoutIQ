import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../dil/dil.dart';
import '../providers/hub_provider.dart';
import '../services/analitik.dart' show oyunVeZorluk;
import '../theme/renkler.dart';
import '../theme/yazi.dart';

// Bitiş ekranında bir kez: oyunun serisi dün korunarak sürdüyse (061, son korunan gün = dün) tek satır not.
// Gösterildiği cihazda oyun + tarih anahtarıyla tutulur, aynı gün tekrar gösterilmez. Seri okunamazsa hiçbir şey yok.
class SeriKorumaNotu extends ConsumerStatefulWidget {
  final String oyunTipi; // Günlük oyun tipi (ör. izgara_zor); seri oyun başına sayılır (izgara)

  const SeriKorumaNotu({super.key, required this.oyunTipi});

  static String anahtar(String oyun, String bugun) => 'seri_koruma_notu_${oyun}_$bugun';

  @override
  ConsumerState<SeriKorumaNotu> createState() => _SeriKorumaNotuState();
}

class _SeriKorumaNotuState extends ConsumerState<SeriKorumaNotu> {
  bool _bakildi = false;
  bool _goster = false;

  Future<void> _bak(String anahtar) async {
    _bakildi = true;
    try {
      final tercihler = await SharedPreferences.getInstance();
      if (tercihler.getBool(anahtar) == true) return;
      await tercihler.setBool(anahtar, true);
      if (mounted) setState(() => _goster = true);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final oyun = oyunVeZorluk(widget.oyunTipi).oyun;
    final bugun = ref.watch(bugunProvider);
    final ayrinti = ref.watch(seriAyrintilariProvider).value?[oyun];
    final tarih = DateTime.tryParse(bugun);

    if (!_bakildi && ayrinti != null && tarih != null && ayrinti.dunKorundu(tarih)) {
      _bak(SeriKorumaNotu.anahtar(oyun, bugun));
    }
    if (!_goster) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text(
        ceviri('points.streak_saved'),
        textAlign: TextAlign.center,
        style: Yazi.tebesir(16, renk: Renkler.metinIkincil, kalinlik: FontWeight.w400),
      ),
    );
  }
}
