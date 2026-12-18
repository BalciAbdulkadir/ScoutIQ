import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/istatistik.dart';
import '../models/oyun_modu.dart';
import '../models/puan.dart' show binlik;
import '../providers/hub_provider.dart' show bugunProvider, gunAyYil;
import '../providers/istatistik_provider.dart';
import '../theme/renkler.dart';
import '../theme/yazi.dart';
import '../widgets/skor_cubuklari.dart';
import '../widgets/tebesir.dart';

// Profilim → İstatistiklerim (064): kullanıcının kendi bitmiş oyunları. Üstte genel üç kutu, altında ana menüdeki
// sırayla her oyunun kartı (gün, ortalama, en iyi, puan, seri, skor ve zorluk dağılımı). Alt menü görünmez.
class IstatistikScreen extends ConsumerWidget {
  const IstatistikScreen({super.key});

  // Kesişim ve Bonservis'te her doğru 2 skordur (034): çubuklar 2'şer çizilir
  static const _skorAdimi = {'kesisim': 2, 'bonservis': 2};

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sonuc = ref.watch(istatistiklerProvider);
    final bugun = DateTime.tryParse(ref.watch(bugunProvider)) ?? DateTime.now();

    return Scaffold(
      appBar: AppBar(title: const Text('İSTATİSTİKLERİM')),
      body: TahtaZemini(
        child: SafeArea(
          child: RefreshIndicator(
            color: Renkler.vurgu,
            backgroundColor: Renkler.yuzey,
            onRefresh: () => ref.refresh(istatistiklerProvider.future),
            child: sonuc.hasValue
                ? (sonuc.requireValue.bos
                    ? const _Bos()
                    : _Liste(istatistik: sonuc.requireValue, bugun: bugun, skorAdimi: _skorAdimi))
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
  final Map<String, int> skorAdimi;

  const _Liste({required this.istatistik, required this.bugun, required this.skorAdimi});

  @override
  Widget build(BuildContext context) {
    final ilk = istatistik.ilkGun;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Row(
          children: [
            Expanded(child: _GenelKutu(baslik: 'Bitirilen oyun', deger: binlik(istatistik.oyun))),
            const SizedBox(width: 8),
            Expanded(child: _GenelKutu(baslik: 'Toplam puan', deger: binlik(istatistik.puan))),
            const SizedBox(width: 8),
            Expanded(child: _GenelKutu(baslik: 'İlk oyun', deger: ilk == null ? '-' : gunAyYil(ilk), kucuk: true)),
          ],
        ),
        for (final mod in oyunModlari)
          if (istatistik.oyunlar[mod.tip] case final oyun?) ...[
            const SizedBox(height: 14),
            _OyunKarti(mod: mod, oyun: oyun, bugun: bugun, adim: skorAdimi[mod.tip] ?? 1),
          ],
        const SizedBox(height: 20),
        const Text(
          'Seri koruma: Bir gün oynamazsan serin bozulmaz. Bu hak 7 günde bir yenilenir. '
          'Art arda iki gün kaçırırsan seri sıfırlanır.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Renkler.metinSoluk, fontSize: 13, height: 1.4),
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
  final int adim;

  const _OyunKarti({required this.mod, required this.oyun, required this.bugun, required this.adim});

  @override
  Widget build(BuildContext context) {
    final seri = oyun.seri;
    final kalan = seri.korumayaKalanGun(bugun);
    final zorluk = oyun.zorluk;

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
              Expanded(child: _Sayi(baslik: 'Oynanan gün', deger: '${oyun.gun}')),
              Expanded(child: _Sayi(baslik: 'Ortalama', deger: oyun.ortalama.toStringAsFixed(1).replaceAll('.', ','))),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _Sayi(baslik: 'En iyi', deger: '${oyun.enIyi}')),
              Expanded(child: _Sayi(baslik: 'Puan', deger: binlik(oyun.puan))),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '🔥 ${seri.seri} gün · En uzun ${seri.enUzun}',
            style: Yazi.tebesir(17, kalinlik: FontWeight.w400),
          ),
          const SizedBox(height: 2),
          Text(
            kalan == 0 ? '🛡️ Seri koruma hazır' : '🛡️ Seri koruma $kalan gün sonra hazır',
            style: const TextStyle(color: Renkler.metinIkincil, fontSize: 13),
          ),
          if (oyun.dagilim.isNotEmpty && (mod.maksimumSkor ?? 0) > 0) ...[
            const SizedBox(height: 14),
            SkorCubuklari(dagilim: oyun.dagilim, enYuksek: mod.maksimumSkor!, adim: adim, vurgu: oyun.enSikSkor),
          ],
          if (zorluk != null) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _ZorlukHapi('Kolay', zorluk['kolay'] ?? 0, Renkler.kolay),
                _ZorlukHapi('Orta', zorluk['orta'] ?? 0, Renkler.orta),
                _ZorlukHapi('Zor', zorluk['zor'] ?? 0, Renkler.zor),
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
      children: const [
        SizedBox(height: 100),
        Icon(Icons.bar_chart_rounded, size: 44, color: Renkler.metinSoluk),
        SizedBox(height: 12),
        Text(
          'Henüz bitirilmiş oyunun yok. İlk oyununu bitirince istatistiklerin burada görünür.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Renkler.metinIkincil, fontSize: 15, height: 1.4),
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
        const Text(
          'İstatistikler yüklenemedi.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Renkler.metinIkincil, fontSize: 15),
        ),
        const SizedBox(height: 12),
        Center(child: FilledButton(onPressed: onTekrar, child: const Text('Tekrar dene'))),
      ],
    );
  }
}
