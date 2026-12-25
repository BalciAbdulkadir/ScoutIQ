import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../dil/dil.dart';
import '../models/paylasim_karti.dart';
import '../providers/hub_provider.dart' show oyunGunu;
import '../models/bonservis_sorusu.dart';
import '../providers/bonservis_provider.dart';
import '../services/gunluk_oyun.dart' show GunlukOyunSecimi, baskaZorlukMesaji;
import '../theme/renkler.dart';
import '../theme/yazi.dart';
import '../widgets/gunluk_kiyas.dart';
import '../widgets/seri_koruma_notu.dart';
import '../widgets/puan_karti.dart';
import '../widgets/bonservis_oyuncu_karti.dart';
import '../widgets/devam_kapisi.dart';
import '../widgets/oyun_mesaj_karti.dart';
import '../widgets/oyun_ortak.dart';
import '../widgets/tebesir.dart';
import '../widgets/oyun_kurallari.dart';
import '../services/analitik.dart';
import '../services/paylasim.dart';
import '../widgets/paylas_dugmesi.dart';

// Bonservis: üstteki oyuncunun toplam bonservisi görünür, alttakinin daha fazla mı daha az mı olduğu tahmin edilir
class BonservisScreen extends ConsumerStatefulWidget {
  // Oynanan zorluğun günlük oyunu: bonservis_kolay, bonservis_orta ya da bonservis_zor
  final String oyunTipi;
  final int? sure; // Seçilen süre, saniye; null: süresiz

  const BonservisScreen({super.key, required this.oyunTipi, this.sure});

  // Sonuç gösterildikten sonra sıradaki soruya kendiliğinden geçmeden önceki bekleme
  static const sonucBeklemesi = Duration(milliseconds: 1800);

  @override
  ConsumerState<BonservisScreen> createState() => _BonservisScreenState();
}

class _BonservisScreenState extends ConsumerState<BonservisScreen> {
  GunlukOyunSecimi get _secim => (oyunTipi: widget.oyunTipi, sure: widget.sure);

  static const _soruSayisi = 5;

  // Oyun bu ekranda bitti (oynanıyor -> bitti): bitiş ekranı kutlamayla açılır. Bitmiş oyun tekrar açılınca false kalır.
  bool _kutla = false;

  Timer? _devamZamanlayici;

  @override
  void dispose() {
    _devamZamanlayici?.cancel();
    super.dispose();
  }

  Future<void> _tahminEt(bool dahaFazla) async {
    final hata = await ref.read(bonservisProvider(_secim).notifier).tahminEt(dahaFazla: dahaFazla);
    if (!mounted) return;

    if (hata != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(hata)));
      return;
    }

    // Bedel açıldı: kullanıcı sonucu görsün, sonra sıradaki soruya geç
    if (ref.read(bonservisProvider(_secim)).sonCevapDogru != null) {
      _devamZamanlayici?.cancel();
      _devamZamanlayici = Timer(BonservisScreen.sonucBeklemesi, _devamEt);
    }
  }

  void _devamEt() {
    _devamZamanlayici?.cancel();
    if (!mounted) return;
    ref.read(bonservisProvider(_secim).notifier).devamEt();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(bonservisProvider(_secim), (onceki, simdiki) {
      if (onceki?.durum == BonservisDurumu.oynaniyor && simdiki.durum == BonservisDurumu.bitti) _kutla = true;
    });
    final durum = ref.watch(bonservisProvider(_secim));

    return Scaffold(
      appBar: AppBar(title: Text(Yazi.buyuk(oyunAdiMetni('bonservis'))), actions: const [KurallarDugmesi(oyun: 'bonservis'), SizedBox(width: 4)]),
      body: TahtaZemini(
        child: SafeArea(child: DevamKapisi(oyunTipi: widget.oyunTipi, child: _govde(durum))),
      ),
    );
  }

  Widget _govde(BonservisState durum) {
    switch (durum.durum) {
      case BonservisDurumu.yukleniyor:
        return const Center(child: CircularProgressIndicator());
      case BonservisDurumu.hata when durum.hataMesaji == baskaZorlukMesaji:
        return OyunMesajKarti(
          ikon: Icons.lock_clock_rounded,
          baslik: ceviri('game.one_shot_used'),
          aciklama: baskaZorlukMesaji,
          geriSayim: true,
        );
      case BonservisDurumu.hata:
        return OyunMesajKarti(
          ikon: Icons.wifi_off_rounded,
          baslik: ceviri('common.connection_problem'),
          aciklama: durum.hataMesaji ?? ceviri('common.please_try_later'),
          onTekrarDene: () => ref.invalidate(bonservisProvider(_secim)),
        );
      case BonservisDurumu.oyunYok:
        return OyunMesajKarti(
          ikon: Icons.schedule_rounded,
          baslik: ceviri('game.not_ready'),
          aciklama: ceviri('common.try_later'),
        );
      case BonservisDurumu.zatenOynandi:
        return OyunMesajKarti(
          ikon: Icons.check_circle_outline_rounded,
          baslik: ceviri('game.already_played'),
          aciklama: ceviri('game.already_played_score', {'correct': durum.skor ~/ 2, 'total': _soruSayisi}),
          geriSayim: true,
          ek: Column(children: [
            PuanKarti(oyunTipi: widget.oyunTipi),
            GunlukKiyasi(
              oyunId: null,
              oyunTipi: widget.oyunTipi,
              oyun: 'bonservis',
              soruSayisi: _soruSayisi,
              skor: durum.skor,
            ),
            if (durum.sonuclar.isNotEmpty) ...[const SizedBox(height: 12), _paylas(durum)],
          ]),
        );
      case BonservisDurumu.bitti:
        return _bitis(durum);
      case BonservisDurumu.oynaniyor:
        return _oyun(durum);
    }
  }

  Widget _oyun(BonservisState durum) {
    final soru = durum.soru!;
    final cevaplandi = durum.sonCevapDogru != null;

    // Kartlar ortada, butonlar altta durur; küçük ekranda içerik sığmazsa sayfa kaydırılır
    return LayoutBuilder(
      builder: (context, kisitlar) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: kisitlar.maxHeight - 28),
          child: IntrinsicHeight(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OyunIlerlemesi(
                  soruSayisi: durum.soruSayisi,
                  mevcutSoru: durum.soruIndex,
                  sonuclar: durum.sonuclar,
                  renk: Renkler.bonservis,
                  sagMetin: ceviri('game.correct_count', {'count': durum.sonuclar.where((d) => d).length}),
                  sayac: durum.bitisZamani == null
                      ? null
                      : SureSayaci(
                          bitisZamani: durum.bitisZamani!,
                          onBitti: ref.read(bonservisProvider(_secim).notifier).sureDoldu,
                        ),
                ),
                const SizedBox(height: 24),
                const Spacer(),
                Text(
                  ceviri('transfer_fee.question'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Renkler.metinIkincil, fontSize: 14, height: 1.4),
                ),
                const SizedBox(height: 16),
                _gecisli(
                  BonservisOyuncuKarti(key: ValueKey('ref-${soru.referans.id}'), oyuncu: soru.referans, bedelGorunur: true),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Center(child: VsRozeti()),
                ),
                _gecisli(
                  BonservisOyuncuKarti(
                    key: ValueKey('rakip-${soru.rakip.id}'),
                    oyuncu: soru.rakip,
                    bedelGorunur: cevaplandi,
                    bedelAnimasyonlu: cevaplandi,
                    dogru: durum.sonCevapDogru,
                  ),
                ),
                const Spacer(),
                const SizedBox(height: 24),
                // Butonlar ve sonuç bandı aynı yükseklikte: cevap verilince kartlar kaymasın
                SizedBox(
                  height: 64,
                  child: cevaplandi
                      ? _SonucBandi(soru: soru, dogru: durum.sonCevapDogru!, sonSoru: durum.sonSoru, onDevam: _devamEt)
                      : _tahminButonlari(durum),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Yeni oyuncu geldiğinde kart hafifçe kayarak girer
  Widget _gecisli(Widget kart) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      transitionBuilder: (child, animasyon) => SlideTransition(
        position: Tween(begin: const Offset(0.08, 0), end: Offset.zero).animate(animasyon),
        child: FadeTransition(opacity: animasyon, child: child),
      ),
      child: kart,
    );
  }

  Widget _tahminButonlari(BonservisState durum) {
    final aktif = durum.tahminEdilebilir;

    Widget buton({required String metin, required IconData ikon, required bool dahaFazla}) {
      return Expanded(
        child: FilledButton.icon(
          onPressed: aktif ? () => _tahminEt(dahaFazla) : null,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(64),
            backgroundColor: dahaFazla ? Renkler.vurgu : Colors.transparent,
            foregroundColor: dahaFazla ? Renkler.arkaPlan : Renkler.metin,
            disabledBackgroundColor: Colors.transparent,
            disabledForegroundColor: Renkler.metinSoluk,
            textStyle: Yazi.baslik(19, kalinlik: FontWeight.w900),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
              side: BorderSide(color: dahaFazla && aktif ? Renkler.vurgu : Renkler.kenar, width: 1.5),
            ),
          ),
          icon: Icon(ikon, size: 20),
          label: Text(metin),
        ),
      );
    }

    return Row(
      children: [
        buton(metin: ceviri('transfer_fee.less'), ikon: Icons.arrow_downward_rounded, dahaFazla: false),
        const SizedBox(width: 12),
        buton(metin: ceviri('transfer_fee.more'), ikon: Icons.arrow_upward_rounded, dahaFazla: true),
      ],
    );
  }

  Widget _bitis(BonservisState durum) {
    final dogruSayisi = durum.sonuclar.where((d) => d).length;

    return OyunBitisEkrani(
      paylas: _paylas(durum),
      skor: '$dogruSayisi/${durum.soruSayisi}',
      skorAciklamasi: ceviri('result.unit_correct'),
      puan: Column(children: [
        PuanKarti(oyunTipi: widget.oyunTipi),
        GunlukKiyasi(
          oyunId: ref.read(bonservisProvider(_secim).notifier).oyunId,
          oyun: 'bonservis',
          soruSayisi: durum.soruSayisi,
          skor: durum.skor,
        ),
        SeriKorumaNotu(oyunTipi: widget.oyunTipi),
      ]),
      baslik: durum.sureDoldu ? ceviri('result.time_up') : bitisBasligi(dogruSayisi, durum.soruSayisi),
      renk: Renkler.bonservis,
      kutla: _kutla,
      toz: _kutla && TebesirKutlamasi.iyiSonuc(dogruSayisi, durum.soruSayisi),
      ozetSatirlari: [
        // Süre dolduysa cevaplanmayan sorular da boş işaretle gösterilir
        for (var i = 0; i < durum.sorular.length; i++)
          if (i < durum.sonuclar.length || durum.sureDoldu)
            _ozetSatiri(durum.sorular[i], i < durum.sonuclar.length ? durum.sonuclar[i] : null),
      ],
    );
  }

  Widget _paylas(BonservisState durum) {
    final oyun = oyunVeZorluk(widget.oyunTipi);
    return PaylasDugmesi(
      oyun: oyun.oyun,
      oyunTipi: widget.oyunTipi,
      metin: (seri, puan) => bonservisPaylasimi(
        sonuclar: durum.sonuclar,
        soruSayisi: durum.soruSayisi,
        zorluk: oyun.zorluk,
        sure: widget.sure,
        seri: seri,
        puan: puan,
      ),
      kart: (seri, puan) => bonservisKarti(
        sonuclar: durum.sonuclar,
        soruSayisi: durum.soruSayisi,
        zorluk: oyun.zorluk,
        sure: widget.sure,
        tarih: oyunGunu(durum.tarih),
        seri: seri,
        puan: puan,
      ),
    );
  }

  Widget _ozetSatiri(BonservisSorusu soru, bool? dogru) {
    return OzetSatiri(
      dogru: dogru,
      baslik: '${soru.referans.isim}  –  ${soru.rakip.isim}',
      altBaslik: '${bonservisMetni(soru.referans.toplamBonservis)}  –  ${bonservisMetni(soru.rakip.toplamBonservis)}',
    );
  }
}

// Tahminden sonra butonların yerine çıkan sonuç
class _SonucBandi extends StatelessWidget {
  final BonservisSorusu soru;
  final bool dogru;
  final bool sonSoru;
  final VoidCallback onDevam;

  const _SonucBandi({required this.soru, required this.dogru, required this.sonSoru, required this.onDevam});

  @override
  Widget build(BuildContext context) {
    final renk = dogru ? Renkler.basari : Renkler.hata;
    final fark = soru.fark;
    final butonMetni = sonSoru ? ceviri('transfer_fee.see_results') : ceviri('common.continue');

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: renk, width: 1.5),
      ),
      child: Row(
        children: [
          Icon(dogru ? Icons.check_circle_rounded : Icons.cancel_rounded, color: renk, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dogru ? ceviri('game.correct') : ceviri('game.wrong'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Yazi.tebesir(17, renk: renk).copyWith(height: 1.0),
                ),
                // Bedel sunucudan gelmediyse (eski sürümlü sunucu) fark yazılmaz
                if (fark != null)
                  Text(
                    ceviri('transfer_fee.difference', {'name': soru.pahaliOlan.isim, 'amount': bonservisMetni(fark)}),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Renkler.metinIkincil, fontSize: 13),
                  ),
              ],
            ),
          ),
          TextButton(
            onPressed: onDevam,
            style: TextButton.styleFrom(foregroundColor: Renkler.vurgu),
            child: Text(butonMetni, style: Yazi.tebesir(15, renk: Renkler.vurgu)),
          ),
        ],
      ),
    );
  }
}
