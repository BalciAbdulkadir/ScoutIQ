import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../dil/dil.dart';
import '../models/istatistik.dart';
import '../models/oyun_modu.dart';
import '../providers/hub_provider.dart' show bugunProvider, gunAyYil;
import '../providers/istatistik_provider.dart';
import '../theme/renkler.dart';
import '../theme/yazi.dart';
import '../widgets/seri_koruma_reklami.dart';
import '../widgets/skor_cubuklari.dart';
import '../widgets/tebesir.dart';

// Profilim → İstatistiklerim (064): kullanıcının kendi bitmiş oyunları. Üstte genel üç kutu, altında ana menüdeki
// sırayla her oyunun kartı (gün, ortalama, en iyi, puan, seri, skor ve zorluk dağılımı). Alt menü görünmez.
class IstatistikScreen extends ConsumerWidget {
  const IstatistikScreen({super.key});

  // Kesişim ve Bonservis'te her doğru 2 skordur (034): ortalama, en iyi ve dağılım doğru sayısıyla (skor / 2, 0–5)
  // gösterilir. Sadece gösterim; sunucudaki skor değişmez.
  static const _skorBoleni = {'kesisim': 2, 'bonservis': 2, 'kariyer': 2};

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sonuc = ref.watch(istatistiklerProvider);
    final bugun = DateTime.tryParse(ref.watch(bugunProvider)) ?? DateTime.now();

    return Scaffold(
      appBar: AppBar(title: Text(Yazi.buyuk(ceviri('profile.statistics')))),
      body: TahtaZemini(
        child: SafeArea(
          child: RefreshIndicator(
            color: Renkler.vurgu,
            backgroundColor: Renkler.yuzey,
            onRefresh: () => ref.refresh(istatistiklerProvider.future),
            child: sonuc.hasValue
                ? (sonuc.requireValue.bos
                    ? const _Bos()
                    : _Liste(istatistik: sonuc.requireValue, bugun: bugun, skorBoleni: _skorBoleni))
                : sonuc.hasError
                    ? _Hata(onTekrar: () => ref.invalidate(istatistiklerProvider))
                    : ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: const [
                          SizedBox(height: 120),
                          Center(child: CircularProgressIndicator(color: Renkler.vurgu)),
                        ],
                      ),
          ),
        ),
      ),
    );
  }
}

class _Liste extends StatelessWidget {
  final Istatistikler istatistik;
  final DateTime bugun;
  final Map<String, int> skorBoleni;

  const _Liste({required this.istatistik, required this.bugun, required this.skorBoleni});

  @override
  Widget build(BuildContext context) {
    final ilk = istatistik.ilkGun;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Row(
          children: [
            Expanded(child: _GenelKutu(baslik: ceviri('stats.games_finished'), deger: binlik(istatistik.oyun))),
            const SizedBox(width: 8),
            Expanded(child: _GenelKutu(baslik: ceviri('stats.total_points'), deger: binlik(istatistik.puan))),
            const SizedBox(width: 8),
            Expanded(child: _GenelKutu(baslik: ceviri('stats.first_game'), deger: ilk == null ? '-' : gunAyYil(ilk), kucuk: true)),
          ],
        ),
        for (final mod in oyunModlari)
          if (istatistik.oyunlar[mod.tip] case final oyun?) ...[
            const SizedBox(height: 14),
            _OyunKarti(mod: mod, oyun: oyun, bugun: bugun, bolen: skorBoleni[mod.tip] ?? 1),
          ],
        const SizedBox(height: 20),
        Text(
          ceviri('stats.freeze_explained'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Renkler.metinSoluk, fontSize: 13, height: 1.4),
        ),
      ],
    );
  }
}

class _GenelKutu extends StatelessWidget {
  final String baslik;
  final String deger;
  final bool kucuk; // Tarih gibi uzun değerler

  const _GenelKutu({required this.baslik, required this.deger, this.kucuk = false});

  @override
  Widget build(BuildContext context) {
    return TebesirKutusu(
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
      child: Column(
        children: [
          SizedBox(
            height: 30,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(deger, maxLines: 1, style: Yazi.tebesir(kucuk ? 18 : 26, renk: Renkler.vurgu)),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            baslik,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Renkler.metinIkincil, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _OyunKarti extends StatelessWidget {
  final OyunModu mod;
  final OyunIstatistigi oyun;
  final DateTime bugun;
  final int bolen; // Gösterimde skor bu sayıya bölünür (Kesişim ve Bonservis'te 2: doğru sayısı)

  const _OyunKarti({required this.mod, required this.oyun, required this.bugun, required this.bolen});

  @override
  Widget build(BuildContext context) {
    final seri = oyun.seri;
    final kalan = seri.korumayaKalanGun(bugun);
    final zorluk = oyun.zorluk;
    final dagilim = <int, int>{};
    for (final MapEntry(:key, :value) in oyun.dagilim.entries) {
      dagilim[key ~/ bolen] = (dagilim[key ~/ bolen] ?? 0) + value;
    }
    final enYuksek = (mod.maksimumSkor ?? 0) ~/ bolen;
    final enSik = oyun.enSikSkor;

    return TebesirKutusu(
      kenarRengi: mod.renk.withValues(alpha: 0.6),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(mod.ikon, color: mod.renk, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text(Yazi.buyuk(mod.baslik), style: Yazi.baslik(22, renk: mod.renk, kalinlik: FontWeight.w900))),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _Sayi(baslik: ceviri('stats.days_played'), deger: '${oyun.gun}')),
              Expanded(child: _Sayi(baslik: ceviri('stats.average'), deger: ondalik(oyun.ortalama / bolen, 1))),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _Sayi(baslik: ceviri('stats.best'), deger: '${oyun.enIyi ~/ bolen}')),
              Expanded(child: _Sayi(baslik: ceviri('stats.points'), deger: binlik(oyun.puan))),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            ceviri('stats.streak', {'count': seri.seri, 'longest': seri.enUzun}),
            style: Yazi.tebesir(17, kalinlik: FontWeight.w400),
          ),
          const SizedBox(height: 2),
          Text(
            kalan == 0 ? ceviri('stats.freeze_ready') : ceviri('stats.freeze_ready_in', {'count': kalan}),
            style: const TextStyle(color: Renkler.metinIkincil, fontSize: 13),
          ),
          if (kalan > 0) const SeriKorumaReklami(),
          if (dagilim.isNotEmpty && enYuksek > 0) ...[
            const SizedBox(height: 14),
            SkorCubuklari(dagilim: dagilim, enYuksek: enYuksek, vurgu: enSik == null ? null : enSik ~/ bolen),
          ],
          if (zorluk != null) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _ZorlukHapi(zorlukMetni('kolay'), zorluk['kolay'] ?? 0, Renkler.kolay),
                _ZorlukHapi(zorlukMetni('orta'), zorluk['orta'] ?? 0, Renkler.orta),
                _ZorlukHapi(zorlukMetni('zor'), zorluk['zor'] ?? 0, Renkler.zor),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Sayi extends StatelessWidget {
  final String baslik;
  final String deger;

  const _Sayi({required this.baslik, required this.deger});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(deger, style: Yazi.tebesir(24)),
        Text(baslik, style: const TextStyle(color: Renkler.metinSoluk, fontSize: 12)),
      ],
    );
  }
}

class _ZorlukHapi extends StatelessWidget {
  final String ad;
  final int sayi;
  final Color renk;

  const _ZorlukHapi(this.ad, this.sayi, this.renk);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: renk.withValues(alpha: 0.7)),
      ),
      child: Text('$ad $sayi', style: TextStyle(color: renk, fontSize: 12, fontWeight: FontWeight.w700)),
    );
  }
}

class _Bos extends StatelessWidget {
  const _Bos();

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 32),
      children: [
        const SizedBox(height: 100),
        const Icon(Icons.bar_chart_rounded, size: 44, color: Renkler.metinSoluk),
        const SizedBox(height: 12),
        Text(
          ceviri('stats.empty'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Renkler.metinIkincil, fontSize: 15, height: 1.4),
        ),
      ],
    );
  }
}

class _Hata extends StatelessWidget {
  final VoidCallback onTekrar;

  const _Hata({required this.onTekrar});

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 80),
        const Icon(Icons.wifi_off_rounded, size: 40, color: Renkler.metinSoluk),
        const SizedBox(height: 12),
        Text(
          ceviri('stats.load_failed'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Renkler.metinIkincil, fontSize: 15),
        ),
        const SizedBox(height: 12),
        Center(child: FilledButton(onPressed: onTekrar, child: Text(ceviri('common.retry')))),
      ],
    );
  }
}
