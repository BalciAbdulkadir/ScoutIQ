import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../dil/dil.dart';
import '../models/puan.dart';
import '../providers/ana_sekme_provider.dart';
import '../providers/puan_provider.dart';
import '../services/oyun_deposu.dart';
import '../theme/renkler.dart';
import '../theme/yazi.dart';
import 'takma_ad_sayfasi.dart';

// Bitiş ekranındaki puan (038_puan_ve_liderlik.sql). Parametre günlük oyun tipidir (ör. kesisim_zor).
// - Puan gelene kadar küçük bir yükleniyor göstergesi; okunamazsa hiçbir şey gösterilmez (oyunu asla bozmasın).
// - Puanlıysa tebeşir çerçeveli kart: "+316 puan" ve "Sıralamaya bak →". Puanın nasıl hesaplandığı burada
//   gösterilmez, kural ekranında kısaca anlatılır.
// - Süresiz oynandıysa tek satır soluk açıklama.
// Kullanıcının ilk puanlı oyununda takma ad bir kez sorulur.
class PuanKarti extends ConsumerStatefulWidget {
  final String oyunTipi;

  const PuanKarti({super.key, required this.oyunTipi});

  @override
  ConsumerState<PuanKarti> createState() => _PuanKartiState();
}

class _PuanKartiState extends ConsumerState<PuanKarti> {
  bool _takmaAdBakildi = false;

  // Takma ad hiç seçilmediyse ve daha önce sorulmadıysa bir kez sorulur
  Future<void> _takmaAdiSor() async {
    final soru = ref.read(takmaAdSorusuProvider);
    try {
      if (await soru.soruldu()) return;
      final profil = await ref.read(oyunDeposuProvider).profilGetir();
      if (!profil.varsayilan || !mounted) return;
      await soru.isaretle();
      if (mounted) await takmaAdSayfasiniAc(context);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final durum = ref.watch(oyunPuaniProvider(widget.oyunTipi));
    final puan = durum?.value;

    if (durum == null || durum.hasError || (!durum.isLoading && puan == null)) return const SizedBox.shrink();

    if (durum.isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 14),
        child: Center(
          child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Renkler.vurgu)),
        ),
      );
    }

    if (puan!.puansiz) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(
          puansizMetni(puan),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Renkler.metinSoluk, fontSize: 14, height: 1.4),
        ),
      );
    }

    if (!_takmaAdBakildi) {
      _takmaAdBakildi = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _takmaAdiSor());
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      decoration: BoxDecoration(
        color: Renkler.yuzey,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Renkler.kenar, width: 1.5),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text('+${binlik(puan.puan!)}', style: Yazi.tebesir(44, renk: Renkler.vurgu)),
              const SizedBox(width: 8),
              Text(ceviri('points.unit', {'count': puan.puan!}), style: Yazi.tebesir(18, renk: Renkler.metinIkincil, kalinlik: FontWeight.w400)),
            ],
          ),
          if (puan.ekSaniye != null) _Not(ceviri('ad.extended_note')),
          if (puan.ekCan) _Not(ceviri('ad.extra_life_note')),
          // Oyun ekranı kapanır, ana kabuk Sıralama sekmesine "Bugün" dönemiyle kayar (iki sıralama üst üste binmez)
          TextButton(
            onPressed: () {
              final sekmeler = ref.read(anaSekmeProvider.notifier);
              Navigator.of(context).popUntil((route) => route.isFirst);
              sekmeler.sec(AnaSekme.siralama, donem: LiderlikDonemi.gun);
            },
            style: TextButton.styleFrom(foregroundColor: Renkler.vurgu),
            child: Text(ceviri('points.see_leaderboard')),
          ),
        ],
      ),
    );
  }
}

// Reklamla alınan ek süre ya da canın puana etkisi (070)
class _Not extends StatelessWidget {
  final String metin;

  const _Not(this.metin);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 2),
        child: Text(
          metin,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Renkler.metinSoluk, fontSize: 13, height: 1.4),
        ),
      );
}

// Puansız bitişin açıklaması: süresiz oyun ya da cansız Top 10 (045)
String puansizMetni(PuanDetayi puan) => puan.suresiz
    ? ceviri('points.untimed')
    : puan.cansiz
        ? ceviri('points.no_lives')
        : ceviri('points.none');
