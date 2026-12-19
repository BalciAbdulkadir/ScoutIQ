import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/gunluk_kiyas.dart';
import '../models/oyun_modu.dart';
import '../providers/kiyas_provider.dart';
import '../theme/renkler.dart';
import '../theme/yazi.dart';
import 'skor_cubuklari.dart';

// Bitiş ekranında puan kartının altında: "Bugün bitiren 1.239 kişinin %72'sinden iyisin." ve skor dağılımı (063, 065).
// Yüklenirken ve okunamazsa hiçbir şey göstermez; bitiş ekranı eskisi gibi kalır. Paylaşıma eklenmez.
// Kusursuz bitişte cümlenin yerine oyunun özel cümlesi yazar (kusursuzCumleleri). Kıyas olmadığı için sunucuyu
// beklemez: süresiz ve cansız oyunda, az kişi bitirdiğinde ve kıyas okunamadığında da görünür.
// "Bugünkü oyununu oynadın" kartında oyun kimliği bilinmez: oyunTipi verilir, kimlik kullanıcının bugünkü bitmiş
// kaydından okunur (okunamazsa kıyas görünmez).
class GunlukKiyasi extends StatelessWidget {
  final String? oyunId;
  final String? oyunTipi; // oyunId yoksa bugünkü kaydın oyun tipi (kesisim_orta gibi)
  final String oyun; // kesisim, bonservis, izgara, bingo, top10
  final int? enYuksek; // Verilmezse oyunun en yüksek skoru (oyunModlari)
  // Sorulu oyunlarda (Kesişim, Bonservis) soru sayısı: sunucu skoru her doğruya 2 verir; çubuklar doğru sayısıyla
  // (skor / (en yüksek skor / soru sayısı), 0–5) gösterilir. Kıyas yüzdesi sunucu skoruyla hesaplanır, değişmez.
  final int? soruSayisi;
  final int? skor; // Ekrandaki skor, sunucu ölçüsünde: kusursuz bitiş ve sunucu skoru göndermezse vurgu

  const GunlukKiyasi({
    super.key,
    required this.oyunId,
    this.oyunTipi,
    required this.oyun,
    this.enYuksek,
    this.soruSayisi,
    this.skor,
  });

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, _) {
        final ust = enYuksek ?? _oyununEnYuksegi();
        final tip = oyunTipi;
        final id = oyunId ?? (tip == null ? null : ref.watch(bugunkuOyunIdProvider(tip)).value);
        final kiyas = id == null ? null : ref.watch(gunlukKiyasProvider(id)).value;
        final tam = ust > 0 && [skor, kiyas?.skor].nonNulls.any((s) => s >= ust);
        final kusursuz = tam ? kusursuzCumleleri[oyun] : null;
        if (kiyas == null) {
          if (kusursuz == null) return const SizedBox.shrink();
          return Padding(padding: const EdgeInsets.only(top: 14), child: _KusursuzCumlesi(kusursuz));
        }
        final adim = soruSayisi == null || soruSayisi! <= 0 ? 1 : ust ~/ soruSayisi!;
        final bolen = adim < 1 ? 1 : adim;
        final vurgu = kiyas.skor ?? skor;
        return _Kiyas(
          kiyas: kiyas,
          kusursuz: kusursuz,
          dagilim: bolen == 1
              ? kiyas.dagilim
              : {
                  for (final MapEntry(:key, :value) in kiyas.dagilim.entries) key ~/ bolen: value,
                },
          enYuksek: ust ~/ bolen,
          skor: vurgu == null ? null : vurgu ~/ bolen,
        );
      },
    );
  }

  int _oyununEnYuksegi() => oyunModlari.where((m) => m.tip == oyun).firstOrNull?.maksimumSkor ?? 0;
}

class _KusursuzCumlesi extends StatelessWidget {
  final String cumle;

  const _KusursuzCumlesi(this.cumle);

  @override
  Widget build(BuildContext context) =>
      Text(cumle, textAlign: TextAlign.center, style: Yazi.tebesir(18, renk: Renkler.vurgu));
}

class _Kiyas extends StatelessWidget {
  final GunlukKiyas kiyas;
  final String? kusursuz; // Doluysa kıyas cümlesinin yerine yazılır; çubuklar aynen kalır
  final Map<int, int> dagilim; // Gösterilecek ölçüde (Kesişim ve Bonservis'te doğru sayısı)
  final int enYuksek;
  final int? skor;

  const _Kiyas({required this.kiyas, required this.kusursuz, required this.dagilim, required this.enYuksek, required this.skor});

  @override
  Widget build(BuildContext context) {
    final c = kiyasCumlesi(kiyas);
    final yazi = Yazi.tebesir(18, renk: c.soluk ? Renkler.metinSoluk : Renkler.metin, kalinlik: FontWeight.w400);

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        children: [
          if (kusursuz case final cumle?)
            _KusursuzCumlesi(cumle)
          else
            Text.rich(
              TextSpan(children: [
                TextSpan(text: c.once),
                if (c.vurgu case final v?)
                  TextSpan(text: v, style: const TextStyle(color: Renkler.vurgu, fontWeight: FontWeight.w700)),
                if (c.sonra.isNotEmpty) TextSpan(text: c.sonra),
              ]),
              textAlign: TextAlign.center,
              style: c.soluk ? yazi.copyWith(fontSize: 15) : yazi,
            ),
          if (kiyas.yeterli && dagilim.isNotEmpty && enYuksek > 0) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: SkorCubuklari(dagilim: dagilim, enYuksek: enYuksek, vurgu: skor),
            ),
          ],
        ],
      ),
    );
  }
}
