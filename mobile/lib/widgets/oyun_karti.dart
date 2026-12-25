import 'package:flutter/material.dart';
import '../dil/dil.dart';
import '../models/oyun_modu.dart';
import '../theme/renkler.dart';
import '../theme/yazi.dart';
import 'tebesir.dart';
import 'tebesir_resmi.dart';

// Ana menüdeki oyun kutucuğu. Dört hâli var: oynanmadı ("Oyna"), yarım kaldı ("Devam et", sarı kesik kenar),
// bitti (çizimin üstünde skor damgası, altta etiket ve bugün kazanılan puan) ve yakında (silik, kesik kenar).
// Oyunun serisi varsa sağ üstte "🔥 3" yazar (CLAUDE.md madde 15). Seri koruma hazırsa (061) alevin yanında küçük kalkan.
class OyunKarti extends StatelessWidget {
  final OyunModu mod;
  final int? bugunkuSkor; // null ise bugün henüz oynanmadı ; doluysa skor damgada yazar
  final int? bugunkuPuan; // Bugün bu oyundan kazanılan puan; süresiz oynandıysa ya da okunamadıysa null
  final int seri; // Art arda bu oyunun bitirildiği gün sayısı; 0 ise gösterilmez
  final bool korumaHazir; // Seri koruma hazır: seri en az 2 ise alevin yanında kalkan
  final String? oynananZorluk; // Zorluklu modlarda bugün oynanan zorluğun adı (ör. "Orta")
  final bool devamEdiyor; // Yarım kalan oyun var: "Oyna" yerine "Devam et"
  final VoidCallback? onTap;

  const OyunKarti({
    super.key,
    required this.mod,
    required this.bugunkuSkor,
    this.bugunkuPuan,
    this.seri = 0,
    this.korumaHazir = false,
    this.onTap,
    this.oynananZorluk,
    this.devamEdiyor = false,
  });

  bool get _yakinda => mod.durum == OyunDurumu.yakinda;
  bool get _bitti => bugunkuSkor != null && !devamEdiyor;

  @override
  Widget build(BuildContext context) {
    final alt = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          Yazi.buyuk(mod.baslik),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Yazi.baslik(19, renk: _yakinda ? Renkler.metinSoluk : Renkler.metin),
        ),
        const SizedBox(height: 5),
        Text(
          mod.aciklama,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: _yakinda || _bitti ? Renkler.metinSoluk : Renkler.metinIkincil,
            fontSize: 12,
            fontWeight: FontWeight.w500,
            height: 1.3,
          ),
        ),
        if (!_yakinda) ...[
          const SizedBox(height: 10),
          _etiketler(),
        ],
      ],
    );

    final icerik = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _ikon(),
            const SizedBox(width: 8),
            // Dar ekranda sağ üstteki yazılar küçülür, taşmaz
            Expanded(
              child: Align(
                alignment: Alignment.topRight,
                child: FittedBox(fit: BoxFit.scaleDown, child: _sagUst()),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        alt,
      ],
    );

    final kutu = TebesirKutusu(
      kenarRengi: devamEdiyor ? Renkler.vurgu : Renkler.kenar,
      kesik: devamEdiyor || _yakinda,
      dolgu: _yakinda ? null : const Color(0x08FFFFFF),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: icerik,
    );

    if (_yakinda) return kutu;

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        splashColor: Renkler.vurgu.withValues(alpha: 0.08),
        highlightColor: Renkler.vurgu.withValues(alpha: 0.05),
        child: kutu,
      ),
    );
  }

  // Bugünkü sonuç. Kesişim, Bonservis ve Kariyer'de skor doğru×2 olarak tutulur.
  String get _sonuc {
    final skor = bugunkuSkor!;
    return switch (mod.tip) {
      'izgara' => '$skor/9',
      'bingo' => '$skor/12',
      'top10' => '$skor/10',
      _ => '${skor ~/ 2}/5',
    };
  }

  Widget _ikon() {
    if (!_bitti) return _cizim();
    return Stack(
      alignment: Alignment.center,
      children: [
        Opacity(opacity: 0.3, child: _cizim()),
        TebesirDamga(metin: _sonuc, genislik: 74),
      ],
    );
  }

  Widget _cizim() {
    final cizim = mod.cizim;
    if (cizim != null) return TebesirResmi(cizim: cizim, yukseklik: 50, soluk: _yakinda || _bitti);
    return Icon(mod.ikon, size: 30, color: _yakinda ? Renkler.metinSoluk : Renkler.metin);
  }

  Widget _sagUst() {
    if (_yakinda) return Text(Yazi.buyuk(ceviri('card.coming_soon')), style: Yazi.etiket(boyut: 9.5, renk: Renkler.metinSoluk));
    if (mod.durum != OyunDurumu.aktif) {
      return Text(ceviri('card.preparing'), style: const TextStyle(color: Renkler.metinSoluk, fontSize: 12));
    }
    final Widget? durum = _bitti
        // Bitmiş oyunda sadece seri kalır; puan alttaki etiketin yanındadır
        ? null
        // Elle yazılıp altı çizilmiş "Oyna"
        : Container(
            padding: const EdgeInsets.only(bottom: 1),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Renkler.vurgu, width: 1.6))),
            child: Text(devamEdiyor ? ceviri('card.resume') : ceviri('card.play'), style: Yazi.tebesir(16, renk: Renkler.vurgu)),
          );
    if (seri <= 0) return durum ?? const SizedBox.shrink();

    final seriSatiri = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          label: ceviri('card.streak_semantics', {'count': seri}),
          child: ExcludeSemantics(child: Text('🔥 $seri', style: Yazi.tebesir(16, renk: Renkler.vurgu))),
        ),
        if (seri >= 2 && korumaHazir)
          Padding(
            padding: const EdgeInsets.only(left: 3),
            child: Semantics(
              label: ceviri('card.streak_freeze_semantics'),
              child: const Icon(Icons.shield_outlined, size: 12, color: Renkler.metinIkincil),
            ),
          ),
      ],
    );
    if (durum == null) return seriSatiri;
    // Büyük çizimin yanında ikisi yan yana sığmaz: seri üstte, "Oyna" / "Devam et" altında
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [seriSatiri, const SizedBox(height: 4), durum],
    );
  }

  Widget _etiketler() {
    if (_bitti) {
      final puan = bugunkuPuan; // Süresiz oynandıysa puan yoktur
      return Row(
        children: [
          TebesirEtiket(oynananZorluk ?? ceviri('card.done'), secili: true),
          if (puan != null) ...[
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                ceviri('card.points_earned', {'count': puan}),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Yazi.tebesir(15, renk: Renkler.vurgu),
              ),
            ),
          ],
        ],
      );
    }
    if (devamEdiyor && oynananZorluk != null) return TebesirEtiket(oynananZorluk!, secili: true);
    if (mod.zorluklu) {
      return Wrap(
        spacing: 4,
        children: [TebesirEtiket(ceviri('difficulty.easy_initial')), TebesirEtiket(ceviri('difficulty.medium_initial')), TebesirEtiket(ceviri('difficulty.hard_initial'))],
      );
    }
    return TebesirEtiket(ceviri('card.single_mode'), kesik: true);
  }
}
