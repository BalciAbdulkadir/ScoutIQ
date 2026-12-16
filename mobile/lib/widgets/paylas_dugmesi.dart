import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/paylasim_karti.dart';
import '../providers/hub_provider.dart';
import '../providers/puan_provider.dart';
import '../theme/renkler.dart';
import 'paylasim_sayfasi.dart';

// Bitiş ekranındaki "Sonucu paylaş" düğmesi. Basınca paylaşım alt sayfası açılır (widgets/paylasim_sayfasi.dart):
// kartın önizlemesi, "Instagram Hikayesi" ve "Diğer uygulamalar". Kart ve emojili metin (services/paylasim.dart) bilinen
// seri ve liderlik puanıyla kurulur; analitiğe sonuc_paylasildi alt sayfadan, paylaşım açılınca gider.
class PaylasDugmesi extends ConsumerStatefulWidget {
  final String oyun; // kesisim, bonservis, izgara, bingo, top10
  final String oyunTipi; // Günlük oyun tipi (ör. kesisim_zor): puanı bitiş ekranındaki puan kartıyla aynı yerden okunur
  final String Function(int? seri, int? puan) metin; // puan: puansız bitişte ya da okunamadıysa null
  final PaylasimKartiVerisi Function(int? seri, int? puan) kart;

  const PaylasDugmesi({super.key, required this.oyun, required this.oyunTipi, required this.metin, required this.kart});

  @override
  ConsumerState<PaylasDugmesi> createState() => _PaylasDugmesiState();
}

class _PaylasDugmesiState extends ConsumerState<PaylasDugmesi> {
  bool _aciliyor = false; // Çift basınca iki alt sayfa açılmasın

  Future<void> _ac(int? seri) async {
    if (_aciliyor) return;
    _aciliyor = true;
    try {
      // Seri bitiş ekranı açılırken yüklenmeye başlar; basıldığında hâlâ gelmediyse beklenir, okunamazsa yazılmaz
      try {
        seri ??= await ref.read(seriProvider.future).timeout(const Duration(seconds: 3));
      } catch (_) {}
      final puan = ref.read(oyunPuaniProvider(widget.oyunTipi))?.value?.puan;
      if (!mounted) return;
      await paylasimSayfasiniAc(
        context,
        oyun: widget.oyun,
        oyunTipi: widget.oyunTipi,
        veri: widget.kart(seri, puan),
        metin: widget.metin(seri, puan),
      );
    } finally {
      _aciliyor = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final seriDurumu = ref.watch(seriProvider);
    return OutlinedButton.icon(
      onPressed: () => _ac(seriDurumu.value),
      style: OutlinedButton.styleFrom(
        foregroundColor: Renkler.vurgu,
        side: const BorderSide(color: Renkler.vurgu, width: 1.4),
        minimumSize: const Size.fromHeight(50),
      ),
      icon: const Icon(Icons.share_rounded),
      label: const Text('Sonucu paylaş'),
    );
  }
}
