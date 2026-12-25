import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../dil/dil.dart';
import '../models/kariyer.dart';
import '../models/oyuncu_oneri.dart';
import '../models/paylasim_karti.dart';
import '../providers/hub_provider.dart' show oyunGunu;
import '../providers/kariyer_provider.dart';
import '../services/analitik.dart';
import '../services/gunluk_oyun.dart' show GunlukOyunSecimi;
import '../services/paylasim.dart';
import '../theme/renkler.dart';
import '../theme/yazi.dart';
import '../widgets/cevap_bildirimi.dart';
import '../widgets/gunluk_kiyas.dart';
import '../widgets/kariyer_yolu.dart';
import '../widgets/oyun_kurallari.dart';
import '../widgets/devam_kapisi.dart';
import '../widgets/oyun_mesaj_karti.dart';
import '../widgets/oyun_ortak.dart';
import '../widgets/oyuncu_arama.dart';
import '../widgets/oyuncu_fotografi.dart';
import '../widgets/paylas_dugmesi.dart';
import '../widgets/puan_karti.dart';
import '../widgets/seri_koruma_notu.dart';
import '../widgets/tebesir.dart';

// FL Kariyer: bir futbolcunun kulüp yolundan futbolcuyu bulma oyunu (Mod 6)
class KariyerScreen extends ConsumerStatefulWidget {
  // Oynanan zorluğun günlük oyunu: kariyer_kolay, kariyer_orta ya da kariyer_zor
  final String oyunTipi;
  final int? sure; // Seçilen süre, saniye; null: süresiz

  const KariyerScreen({super.key, required this.oyunTipi, this.sure});

  @override
  ConsumerState<KariyerScreen> createState() => _KariyerScreenState();
}

class _KariyerScreenState extends ConsumerState<KariyerScreen> {
  GunlukOyunSecimi get _secim => (oyunTipi: widget.oyunTipi, sure: widget.sure);

  static const _soruSayisi = 5;

  // Yolun altındaki alanın (ipuçları, ipucu düğmesi, yazma alanı, Bilmiyorum) yaklaşık yüksekliği: yol bunun dışında
  // kalan yere kaydırmadan sığdırılır
  static const _altAlan = 236.0;
  static const _ustAlan = 92.0;
  static const _ipucuSatiri = 30.0;

  String? _ipucuHatasi;

  KariyerNotifier get _notifier => ref.read(kariyerProvider(_secim).notifier);

  // Oyun bu ekranda bitti (oynanıyor -> bitti): bitiş ekranı kutlamayla açılır. Bitmiş oyun tekrar açılınca false kalır.
  bool _kutla = false;

  @override
  Widget build(BuildContext context) {
    ref.listen(kariyerProvider(_secim), (onceki, simdiki) {
      if (onceki?.status == 'playing' && simdiki.status == 'completed') _kutla = true;
    });
    final state = ref.watch(kariyerProvider(_secim));

    return Scaffold(
      appBar: AppBar(
        title: Text(Yazi.buyuk(oyunAdiMetni('kariyer'))),
        actions: const [KurallarDugmesi(oyun: 'kariyer'), SizedBox(width: 4)],
      ),
      body: TahtaZemini(
        child: SafeArea(child: DevamKapisi(oyunTipi: widget.oyunTipi, child: _govde(state))),
      ),
    );
  }

  Widget _govde(KariyerState state) {
    switch (state.status) {
      case 'loading':
        return const Center(child: CircularProgressIndicator());
      case 'error':
        return OyunMesajKarti(
          ikon: Icons.wifi_off_rounded,
          baslik: ceviri('common.connection_problem'),
          aciklama: state.hataMesaji ?? ceviri('common.please_try_later'),
          onTekrarDene: () => ref.invalidate(kariyerProvider(_secim)),
        );
      case 'no_game':
        return OyunMesajKarti(
          ikon: Icons.schedule_rounded,
          baslik: ceviri('game.not_ready'),
          aciklama: ceviri('common.try_later'),
        );
      case 'already_played':
        return OyunMesajKarti(
          ikon: Icons.check_circle_outline_rounded,
          baslik: ceviri('game.already_played'),
          aciklama: ceviri('game.already_played_score', {'correct': state.skor ~/ 2, 'total': _soruSayisi}),
          geriSayim: true,
          ek: Column(children: [
            PuanKarti(oyunTipi: widget.oyunTipi),
            GunlukKiyasi(
              oyunId: null,
              oyunTipi: widget.oyunTipi,
              oyun: 'kariyer',
              soruSayisi: _soruSayisi,
              skor: state.skor,
            ),
            if (state.sonuclar.isNotEmpty) ...[const SizedBox(height: 12), _paylas(state)],
          ]),
        );
      case 'completed':
        return _bitis(state);
      default:
        return _oyun(state);
    }
  }

  (String, Color)? get _zorluk => switch (widget.oyunTipi.split('_').last) {
        'kolay' => (zorlukMetni('kolay'), Renkler.kolay),
        'orta' => (zorlukMetni('orta'), Renkler.orta),
        'zor' => (zorlukMetni('zor'), Renkler.zor),
        _ => null,
      };

  Widget _oyun(KariyerState state) {
    final soru = state.soru;
    if (soru == null) return const Center(child: CircularProgressIndicator());
    final zorluk = _zorluk;

    // Yolun sığacağı yükseklik klavyeye göre değişmez: klavye açılınca yol küçülmez, sayfa kayar
    final medya = MediaQuery.of(context);
    final govde = medya.size.height - medya.viewPadding.vertical - kToolbarHeight;
    final ipucuSatirlari = state.ipucu.seviye * _ipucuSatiri;
    final satir = kariyerSatirYuksekligi(
      yukseklik: govde - _ustAlan - _altAlan - ipucuSatirlari,
      durakSayisi: soru.duraklar.length,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OyunIlerlemesi(
            soruSayisi: state.soruSayisi,
            mevcutSoru: state.mevcutSoru,
            sonuclar: [for (final s in state.sonuclar) s.dogru],
            ipuclu: [for (final s in state.sonuclar) s.ipucu > 0],
            renk: Renkler.kariyer,
            sagMetin: ceviri('game.correct_count', {'count': state.dogruSayisi}),
            sayac: state.bitisZamani == null
                ? null
                : SureSayaci(bitisZamani: state.bitisZamani!, onBitti: _notifier.sureDoldu),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              if (zorluk != null) ...[OyunEtiketi(metin: zorluk.$1, renk: zorluk.$2), const SizedBox(width: 10)],
              Expanded(
                child: Text(
                  ceviri('career.question'),
                  style: const TextStyle(color: Renkler.metinIkincil, fontSize: 14, height: 1.3),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          KariyerYolu(key: ValueKey('yol_${state.mevcutSoru}'), duraklar: soru.duraklar, satirYuksekligi: satir),
          const SizedBox(height: 14),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: state.geriBildirim != null
                ? _GeriBildirim(key: ValueKey('geri_${state.sonuclar.length}'), sonuc: state.geriBildirim!)
                : _cevapAlani(state),
          ),
        ],
      ),
    );
  }

  Widget _cevapAlani(KariyerState state) {
    return Column(
      key: ValueKey('cevap_${state.mevcutSoru}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.ipucu.seviye >= 1) _IpucuSatiri(ipucu: state.ipucu),
        if (state.ipucu.seviye < 2) _ipucuDugmesi(state),
        if (_ipucuHatasi != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(_ipucuHatasi!, style: const TextStyle(color: Renkler.hata, fontSize: 13)),
          ),
        const SizedBox(height: 8),
        OyuncuArama(
          renk: Renkler.kariyer,
          gonderiliyor: state.gonderiliyor,
          ara: _notifier.oyuncuAra,
          gonder: _tahminEt,
          ipucuMetni: ceviri('career.search_placeholder'),
        ),
        const SizedBox(height: 6),
        BilmiyorumDugmesi(onPressed: state.gonderiliyor ? null : _bilmiyorum),
      ],
    );
  }

  // "İpucu aç" ve altında puan etkisi. Süresiz oyun puansız olduğu için puan yazısı yok.
  Widget _ipucuDugmesi(KariyerState state) {
    final seviye = state.ipucu.seviye;
    final etki = '${kariyerTabanPuani(seviye)} → ${kariyerTabanPuani(seviye + 1)}';
    return Center(
      child: Column(
        children: [
          OutlinedButton.icon(
            key: const ValueKey('ipucu_ac'),
            onPressed: state.gonderiliyor ? null : _ipucuAc,
            icon: const Icon(Icons.lightbulb_outline_rounded, size: 18),
            label: Text(seviye == 0 ? ceviri('career.open_hint') : ceviri('career.open_second_hint')),
            style: OutlinedButton.styleFrom(
              foregroundColor: Renkler.vurgu,
              side: const BorderSide(color: Renkler.vurgu, width: 1.4),
            ),
          ),
          if (widget.sure != null)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                seviye == 0 ? ceviri('career.hint_effect', {'points': etki}) : etki,
                style: const TextStyle(color: Renkler.metinSoluk, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _ipucuAc() async {
    setState(() => _ipucuHatasi = null);
    final hata = await _notifier.ipucuAc();
    if (mounted && hata != null) setState(() => _ipucuHatasi = hata);
  }

  Future<TahminSonucu> _tahminEt(OyuncuOneri oyuncu) async {
    final (:sonuc, :hata) = await _notifier.cevapla(oyuncu);
    if (hata != null) throw TahminHatasi(hata);
    if (sonuc == null) return TahminSonucu.notr;
    return sonuc.dogru ? TahminSonucu.dogru : TahminSonucu.yanlis;
  }

  Future<void> _bilmiyorum() async {
    final onay = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(ceviri('career.skip_title')),
        content: Text(ceviri('career.skip_body')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(ceviri('common.cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(ceviri('career.skip'))),
        ],
      ),
    );
    if (onay != true || !mounted) return;
    final (sonuc: _, :hata) = await _notifier.cevapla(null);
    if (mounted && hata != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(hata)));
    }
  }

  Widget _paylas(KariyerState state) {
    final oyun = oyunVeZorluk(widget.oyunTipi);
    final noktalar = [for (final s in state.sonuclar) s.nokta];
    return PaylasDugmesi(
      oyun: oyun.oyun,
      oyunTipi: widget.oyunTipi,
      metin: (seri, puan) => kariyerPaylasimi(
        sonuclar: noktalar,
        soruSayisi: state.soruSayisi,
        zorluk: oyun.zorluk,
        sure: widget.sure,
        seri: seri,
        puan: puan,
      ),
      kart: (seri, puan) => kariyerKarti(
        sonuclar: noktalar,
        soruSayisi: state.soruSayisi,
        zorluk: oyun.zorluk,
        sure: widget.sure,
        tarih: oyunGunu(state.tarih),
        seri: seri,
        puan: puan,
      ),
    );
  }

  Widget _bitis(KariyerState state) {
    final dogru = state.dogruSayisi;
    return OyunBitisEkrani(
      paylas: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _paylas(state),
          if (state.oyunId != null) ...[
            const SizedBox(height: 4),
            CevapBildirDugmesi(
              oyunId: state.oyunId!,
              metin: ceviri('report.path_title'),
              yerler: [for (var i = 0; i < state.soruSayisi; i++) BildirimYeri(i, ceviri('report.question', {'number': i + 1}))],
              sutunSayisi: 5,
              hataliYol: true,
            ),
          ],
        ],
      ),
      skor: '$dogru/${state.soruSayisi}',
      skorAciklamasi: ceviri('result.unit_correct'),
      puan: Column(children: [
        PuanKarti(oyunTipi: widget.oyunTipi),
        GunlukKiyasi(oyunId: state.oyunId, oyun: 'kariyer', soruSayisi: state.soruSayisi, skor: state.skor),
        SeriKorumaNotu(oyunTipi: widget.oyunTipi),
      ]),
      baslik: state.sureDoldu ? ceviri('result.time_up') : bitisBasligi(dogru, state.soruSayisi),
      renk: Renkler.kariyer,
      kutla: _kutla,
      toz: _kutla && TebesirKutlamasi.iyiSonuc(dogru, state.soruSayisi),
      ozetSatirlari: [
        for (var i = 0; i < state.sorular.length; i++)
          _OzetSorusu(
            no: i + 1,
            soru: state.sorular[i],
            sonuc: i < state.sonuclar.length ? state.sonuclar[i] : null,
          ),
      ],
    );
  }
}

// Açılmış ipuçları: 1. bayrak ve doğum yılı (ülke adı yazmaz), 2. baş harfler
class _IpucuSatiri extends StatelessWidget {
  final KariyerIpucu ipucu;

  const _IpucuSatiri({required this.ipucu});

  @override
  Widget build(BuildContext context) {
    final etiket = Yazi.tebesir(15, renk: Renkler.metinSoluk, kalinlik: FontWeight.w400);
    final deger = Yazi.tebesir(18, renk: Renkler.vurgu);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 28,
            child: Row(
              children: [
                Text('${ceviri('career.hint_label', {'number': 1})}  ', style: etiket),
                _Bayrak(url: ipucu.bayrakUrl),
                Text('  ·  ${ipucu.dogumYili ?? '?'}', key: const ValueKey('ipucu_yil'), style: deger),
              ],
            ),
          ),
          if (ipucu.seviye >= 2)
            SizedBox(
              height: 28,
              child: Row(
                children: [
                  Text('${ceviri('career.hint_label', {'number': 2})}  ', style: etiket),
                  Text(ipucu.basHarfler ?? '?', key: const ValueKey('ipucu_harfler'), style: deger),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Bayrak extends StatelessWidget {
  final String? url;

  const _Bayrak({required this.url});

  @override
  Widget build(BuildContext context) {
    const yedek = Icon(Icons.flag_outlined, size: 18, color: Renkler.metinIkincil);
    final adres = url;
    if (adres == null) return yedek;
    return ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: adres.startsWith('asset:')
          ? Image.asset(adres.substring(6), height: 16, errorBuilder: (_, _, _) => yedek)
          : Image.network(adres, height: 16, errorBuilder: (_, _, _) => yedek),
    );
  }
}

// Cevaptan sonra 1,5 sn: doğruysa yeşil tik, yanlışsa kırmızı çarpı; ikisinde de doğru futbolcunun fotoğrafı ve adı
class _GeriBildirim extends StatelessWidget {
  final KariyerSonucu sonuc;

  const _GeriBildirim({super.key, required this.sonuc});

  @override
  Widget build(BuildContext context) {
    final renk = sonuc.dogru ? (sonuc.ipucu > 0 ? Renkler.vurgu : Renkler.basari) : Renkler.hata;
    final isim = sonuc.dogruIsim ?? '?';
    return TebesirKutusu(
      kenarRengi: renk,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(
        children: [
          Icon(sonuc.dogru ? Icons.check_circle_rounded : Icons.cancel_rounded, color: renk, size: 28),
          const SizedBox(width: 12),
          OyuncuFotografi.yuvarlak(isim: isim, fotoUrl: sonuc.dogruFoto, boyut: 44, harfRengi: renk),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    sonuc.dogru
                            ? ceviri('game.correct')
                            : (sonuc.cevap == null ? ceviri('game.skipped') : ceviri('game.wrong')),
                    style: Yazi.tebesir(16, renk: renk)),
                Text(isim, maxLines: 1, overflow: TextOverflow.ellipsis, style: Yazi.baslik(18)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// Bitiş özetinde bir soru: yolun küçük hâli, doğru futbolcu (foto, ad), kullanıcının cevabı, "Aynı yol: ..."
class _OzetSorusu extends StatelessWidget {
  final int no;
  final KariyerSorusu soru;
  final KariyerSonucu? sonuc; // null: süre dolduğu için cevaplanmadı

  const _OzetSorusu({required this.no, required this.soru, required this.sonuc});

  @override
  Widget build(BuildContext context) {
    final s = sonuc;
    final (ikon, renk) = switch (s?.nokta) {
      KariyerNoktasi.dogru => (Icons.check_circle_rounded, Renkler.basari),
      KariyerNoktasi.ipuclu => (Icons.check_circle_rounded, Renkler.vurgu),
      KariyerNoktasi.yanlis => (Icons.cancel_rounded, Renkler.hata),
      null => (Icons.remove_circle_outline_rounded, Renkler.metinSoluk),
    };
    final isim = soru.cevap?.isim ?? s?.dogruIsim;
    final foto = soru.cevap?.fotoUrl ?? s?.dogruFoto;
    final ayniYol = soru.cevap?.ayniYol ?? const [];
    final cevabin = switch (s) {
      null => ceviri('result.not_answered'),
      KariyerSonucu(cevap: null) => ceviri('result.your_answer', {'answer': ceviri('game.dont_know')}),
      _ => ceviri('result.your_answer', {'answer': s.cevap!}),
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(ikon, size: 20, color: renk),
              const SizedBox(width: 10),
              if (isim != null) ...[
                OyuncuFotografi.yuvarlak(isim: isim, fotoUrl: foto, boyut: 30),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$no. ${isim ?? '?'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Renkler.metin, fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    Text(
                      [cevabin, if (s != null && s.dogru && s.ipucu > 0) ceviri('career.hints_used', {'count': s.ipucu})].join('  ·  '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Renkler.metinIkincil, fontSize: 13),
                    ),
                    if (ayniYol.isNotEmpty)
                      Text(
                        ceviri('career.same_path', {'names': ayniYol.join(', ')}),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Renkler.basari, fontSize: 13),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (soru.duraklar.isNotEmpty) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(left: 30),
              child: KariyerYolu(duraklar: soru.duraklar, satirYuksekligi: 26, kucuk: true),
            ),
          ],
        ],
      ),
    );
  }
}
