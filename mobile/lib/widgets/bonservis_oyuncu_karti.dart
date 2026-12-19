import 'package:flutter/material.dart';
import '../models/bonservis_sorusu.dart';
import '../theme/renkler.dart';
import '../theme/yazi.dart';
import 'oyuncu_fotografi.dart';

// Bonservis oyunundaki oyuncu kartı. Bedel gizliyse "?" gösterir; açılınca bedel sayarak yükselir.
class BonservisOyuncuKarti extends StatelessWidget {
  final BonservisOyuncusu oyuncu;
  final bool bedelGorunur;
  final bool? dogru; // Doluysa kart sonuca göre yeşil ya da kırmızı kenarlanır
  final bool bedelAnimasyonlu; // Bedel yeni açıldıysa sayarak gösterilir

  const BonservisOyuncuKarti({
    super.key,
    required this.oyuncu,
    required this.bedelGorunur,
    this.dogru,
    this.bedelAnimasyonlu = false,
  });

  @override
  Widget build(BuildContext context) {
    final kenarRengi = switch (dogru) {
      true => Renkler.basari,
      false => Renkler.hata,
      null => Renkler.kenar,
    };

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0x08FFFFFF),
        borderRadius: BorderRadius.circular(6),
        // Kenar kalınlığı sabit: sonuç gösterilince kart boyutu değişip yerleşim kaymasın
        border: Border.all(color: kenarRengi, width: 1.5),
      ),
      child: Row(
        children: [
          OyuncuFotografi(isim: oyuncu.isim, fotoUrl: oyuncu.fotoUrl, harfRengi: Renkler.vurgu),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  oyuncu.isim,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Yazi.baslik(22).copyWith(height: 1.05),
                ),
                const SizedBox(height: 4),
                _bedel(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bedel() {
    // Bedel tahtaya tebeşirle yazılır
    final stil = Yazi.tebesir(30);

    // Tahmin edilen oyuncunun bedeli tahminden sonra sunucudan gelir; gelene kadar "?" kalır
    final bedel = oyuncu.toplamBonservis;
    if (!bedelGorunur || bedel == null) {
      return Text(bonservisMetni(null), style: stil.copyWith(color: Renkler.metinSoluk));
    }

    final renk = switch (dogru) {
      true => Renkler.basari,
      false => Renkler.hata,
      null => Renkler.metin,
    };

    if (!bedelAnimasyonlu) {
      return Text(bonservisMetni(bedel), style: stil.copyWith(color: renk));
    }

    // Bedel sıfırdan gerçek değerine sayarak yükselir
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: bedel.toDouble()),
      duration: const Duration(milliseconds: 800),
      curve: Curves.easeOutCubic,
      builder: (context, deger, _) {
        // Ara değerler tam milyona yuvarlanır, son karede gerçek değer gösterilir
        final gosterilen = deger >= bedel ? bedel : (deger / 1000000).round() * 1000000;
        return Text(bonservisMetni(gosterilen), style: stil.copyWith(color: renk));
      },
    );
  }
}
