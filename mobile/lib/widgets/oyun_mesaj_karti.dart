import 'package:flutter/material.dart';
import '../dil/dil.dart';
import '../theme/renkler.dart';
import '../theme/yazi.dart';
import 'yeni_oyun_geri_sayimi.dart';

// Oyun ekranlarında oyun yerine gösterilen durum mesajı (oyun yok, bugün oynandı, bağlantı sorunu...)
class OyunMesajKarti extends StatelessWidget {
  final IconData ikon;
  final String baslik;
  final String aciklama;
  final bool geriSayim; // Kilitli oyunda açıklamanın altında yeni soruya kalan süre
  final VoidCallback? onTekrarDene; // Doluysa ana menü butonunun yanında "Tekrar dene" de çıkar
  final Widget? ek; // Doluysa açıklamanın altında gösterilir (ör. bugün oynanmış oyunda "Sonucu paylaş")

  const OyunMesajKarti({
    super.key,
    required this.ikon,
    required this.baslik,
    required this.aciklama,
    this.geriSayim = false,
    this.onTekrarDene,
    this.ek,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Renkler.kenar, width: 1.5)),
              child: Icon(ikon, size: 30, color: Renkler.vurgu),
            ),
            const SizedBox(height: 20),
            Text(
              baslik,
              textAlign: TextAlign.center,
              style: Yazi.baslik(26, kalinlik: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            Text(
              aciklama,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, height: 1.4, color: Renkler.metinIkincil),
            ),
            if (geriSayim) const YeniOyunGeriSayimi(),
            const SizedBox(height: 28),
            if (ek != null) ...[ek!, const SizedBox(height: 12)],
            if (onTekrarDene != null) ...[
              FilledButton(
                onPressed: onTekrarDene,
                style: FilledButton.styleFrom(minimumSize: const Size(200, 48)),
                child: Text(ceviri('common.retry')),
              ),
              const SizedBox(height: 8),
            ],
            TextButton(
              onPressed: () => Navigator.pop(context),
              style: TextButton.styleFrom(foregroundColor: Renkler.metinIkincil, minimumSize: const Size(200, 48)),
              child: Text(ceviri('common.back_to_menu')),
            ),
          ],
        ),
      ),
    );
  }
}
