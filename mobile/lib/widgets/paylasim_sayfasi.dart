import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../dil/dil.dart';
import '../models/paylasim_karti.dart';
import '../services/analitik.dart';
import '../services/kart_paylasimi.dart';
import '../services/paylasim.dart';
import '../theme/renkler.dart';
import '../theme/yazi.dart';
import 'logo.dart';
import 'paylasim_karti.dart';

// "Sonucu paylaş" düğmesinin açtığı alt sayfa: kartın önizlemesi (Hikaye / Kare sekmeleri) ve "Paylaş" (seçili kart
// telefonun paylaşım penceresiyle; Instagram, WhatsApp vb. orada çıkar). İki kart da her zaman çizili tutulur (seçili
// olmayan, seçilinin arkasında kalır ve kırpılır). Opacity(0) ya da Offstage kartı çizmez, PNG'si boş çıkar.
Future<void> paylasimSayfasiniAc(
  BuildContext context, {
  required String oyun,
  required String oyunTipi,
  required PaylasimKartiVerisi veri,
  required String metin,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Renkler.yuzey,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
  builder: (_) => PaylasimSayfasi(oyun: oyun, oyunTipi: oyunTipi, veri: veri, metin: metin),
);

class PaylasimSayfasi extends ConsumerStatefulWidget {
  final String oyun; // Analitik: kesisim, bonservis, izgara, bingo, top10
  final String oyunTipi; // Dosya adı: günlük oyun tipi (ör. izgara_zor)
  final PaylasimKartiVerisi veri;
  final String metin; // Emojili metin: resmin açıklaması, kart çizilemezse tek başına

  const PaylasimSayfasi({
    super.key,
    required this.oyun,
    required this.oyunTipi,
    required this.veri,
    required this.metin,
  });

  @override
  ConsumerState<PaylasimSayfasi> createState() => _PaylasimSayfasiState();
}

class _PaylasimSayfasiState extends ConsumerState<PaylasimSayfasi> {
  KartBicimi _secili = KartBicimi.hikaye;
  bool _hazirlaniyor = false; // PNG hazırlanırken çift basma engellenir
  String? _bilgi; // Düğmenin altındaki kısa bilgi ("Paylaşım açılamadı.")
  final _sinirlar = {for (final b in KartBicimi.values) b: GlobalKey()};
  Future<void>? _logo;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Logo yüklenmeden çekilen PNG'de logo boş kalır
    _logo ??= precacheImage(const AssetImage(FootyLoreLogo.varlik), context, onError: (_, _) {});
  }

  String get _tarih {
    final t = widget.veri.tarih;
    return '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
  }

  // Kartın PNG'sini çizip geçici klasöre yazar. Çizilemezse null (sadece metin paylaşılır).
  Future<String?> _hazirla(KartBicimi bicim) async {
    try {
      await _logo?.timeout(const Duration(seconds: 2), onTimeout: () {});
      // Logo yeni yüklendiyse kart bir sonraki karede çizilir
      await WidgetsBinding.instance.endOfFrame;
      final sinir = _sinirlar[bicim]!.currentContext?.findRenderObject();
      if (sinir is! RenderRepaintBoundary) return null;
      final paylasici = ref.read(kartPaylasiciProvider);
      final png = await paylasici.ciz(sinir);
      return await paylasici.kaydet(png, 'footylore_${widget.oyunTipi}_${_tarih}_${bicim.name}.png');
    } catch (_) {
      return null;
    }
  }

  void _analitik(String hedef) => ref.read(analitikProvider).sonucPaylasildi(oyunTipi: widget.oyun, hedef: hedef);

  // Eski davranış: sadece emojili metin
  Future<void> _sadeceMetin() async {
    await ref.read(paylasiciProvider).paylas(widget.metin);
    _analitik('metin');
  }

  // Seçili sekmedeki kart ve emojili metin, telefonun paylaşım penceresiyle
  Future<void> _paylas() async {
    if (_hazirlaniyor) return;
    setState(() {
      _hazirlaniyor = true;
      _bilgi = null;
    });
    try {
      final bicim = _secili;
      final yol = await _hazirla(bicim);
      if (yol == null) return await _sadeceMetin();
      await ref.read(kartPaylasiciProvider).paylas(yol, widget.metin);
      _analitik(bicim.name);
    } catch (_) {
      _bilgi = ceviri('share.failed');
    } finally {
      if (mounted) setState(() => _hazirlaniyor = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final azamiYukseklik = MediaQuery.sizeOf(context).height * 0.55;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: Renkler.kenar, borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(height: 14),
            Text(ceviri('share.title'), style: Yazi.baslik(22, kalinlik: FontWeight.w900)),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _SekmeHapi(ceviri('share.format_story'), secili: _secili == KartBicimi.hikaye, onTap: () => _sec(KartBicimi.hikaye)),
                const SizedBox(width: 8),
                _SekmeHapi(ceviri('share.format_square'), secili: _secili == KartBicimi.kare, onTap: () => _sec(KartBicimi.kare)),
              ],
            ),
            const SizedBox(height: 16),
            LayoutBuilder(builder: (context, k) => _onizleme(k.maxWidth, azamiYukseklik)),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton.icon(
                onPressed: _hazirlaniyor ? null : _paylas,
                icon: _hazirlaniyor ? const _Yukleniyor(renk: Renkler.metinSoluk) : const Icon(Icons.share_rounded),
                label: Text(ceviri('share.button')),
              ),
            ),
            if (_bilgi case final bilgi?) ...[
              const SizedBox(height: 10),
              Text(
                bilgi,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Renkler.metinIkincil, fontSize: 13),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _sec(KartBicimi bicim) {
    if (_secili != bicim) setState(() => _secili = bicim);
  }

  // Seçili kart önizleme alanına sığacak kadar küçültülür; diğeri aynı ölçekle arkasında çizilir ve kırpılır
  Widget _onizleme(double genislik, double azamiYukseklik) {
    final boyut = _secili.boyut;
    final olcek = math.min(genislik / boyut.width, azamiYukseklik / boyut.height);
    final gizli = _secili == KartBicimi.hikaye ? KartBicimi.kare : KartBicimi.hikaye;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 6))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          width: boyut.width * olcek,
          height: boyut.height * olcek,
          child: Stack(
            children: [
              for (final b in [gizli, _secili])
                Positioned(
                  key: ValueKey(b),
                  left: 0,
                  top: 0,
                  child: ExcludeSemantics(
                    excluding: b != _secili,
                    child: Transform.scale(
                      scale: olcek,
                      alignment: Alignment.topLeft,
                      child: RepaintBoundary(
                        key: _sinirlar[b],
                        child: PaylasimKarti(veri: widget.veri, bicim: b),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SekmeHapi extends StatelessWidget {
  final String etiket;
  final bool secili;
  final VoidCallback onTap;

  const _SekmeHapi(this.etiket, {required this.secili, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: secili,
      child: Material(
        color: secili ? Renkler.vurgu : Colors.transparent,
        shape: StadiumBorder(side: BorderSide(color: secili ? Renkler.vurgu : Renkler.kenar, width: 1.4)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Text(
              etiket,
              style: TextStyle(
                fontFamily: Yazi.govdeAilesi,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: secili ? Renkler.arkaPlan : Renkler.metin,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Yukleniyor extends StatelessWidget {
  final Color renk;

  const _Yukleniyor({required this.renk});

  @override
  Widget build(BuildContext context) =>
      SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: renk));
}
