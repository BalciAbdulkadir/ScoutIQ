import 'dart:async';

import 'package:flutter/material.dart';
import '../dil/dil.dart';
import '../providers/hub_provider.dart';
import '../theme/renkler.dart';

// "5 sa 12 dk", bir saatten az kaldıysa "12 dk". Dakika yukarı yuvarlanır: son dakikada "1 dk" yazar, "0 dk" yazmaz.
String geriSayimMetni(Duration kalan) {
  final dakika = (kalan.inSeconds / 60).ceil();
  return dakika < 60
      ? ceviri('format.minutes', {'minutes': dakika})
      : ceviri('format.hours_minutes', {'hours': dakika ~/ 60, 'minutes': dakika % 60});
}

// Bugün oynanmış (kilitli) oyunda yeni soruya kalan süre. Sadece kalan süre yazar, saat dilimi yazmaz.
// Ekran açıkken gün değişirse satır kalkar: yeni soru ana menüden açılır.
class YeniOyunGeriSayimi extends StatefulWidget {
  const YeniOyunGeriSayimi({super.key});

  @override
  State<YeniOyunGeriSayimi> createState() => _YeniOyunGeriSayimiState();
}

class _YeniOyunGeriSayimiState extends State<YeniOyunGeriSayimi> {
  late Duration _kalan = yenilenmeyeKalanSure();
  bool _gunDegisti = false;
  Timer? _zamanlayici;

  @override
  void initState() {
    super.initState();
    _zamanlayici = Timer.periodic(const Duration(seconds: 1), (_) {
      final kalan = yenilenmeyeKalanSure();
      if (kalan > _kalan) {
        _zamanlayici?.cancel();
        setState(() => _gunDegisti = true);
      } else {
        setState(() => _kalan = kalan);
      }
    });
  }

  @override
  void dispose() {
    _zamanlayici?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_gunDegisti) return const SizedBox.shrink();
    return Text(
      ceviri('game.next_puzzle_in', {'countdown': geriSayimMetni(_kalan)}),
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 15, height: 1.4, color: Renkler.metinIkincil),
    );
  }
}
