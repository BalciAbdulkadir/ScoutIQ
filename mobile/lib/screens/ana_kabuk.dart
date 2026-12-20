import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
// KIŞ TEMASI: geçici, kış bitince silinecek
import '../dil/dil.dart';
import '../dil/dil_secimi.dart';
import '../kis/kar_yagisi.dart';
import '../providers/ana_sekme_provider.dart';
import '../providers/hub_provider.dart';
import '../providers/reklam_provider.dart';
import '../theme/renkler.dart';
import '../theme/yazi.dart';
import '../widgets/kullanici_avatari.dart';
import 'home_screen.dart';
import 'liderlik_screen.dart';
import 'profil_screen.dart';

// Girişten sonraki kök ekran: altta sabit menü (Ana Sayfa · Sıralama · Profilim), üstünde yana kayan üç sayfa.
// Sekmeye dokununca sayfa kayarak gelir, parmakla da kaydırılır. Oyun ekranları bunun üstüne tam ekran açılır,
// oyunda menü görünmez. Açık sekme anaSekmeProvider'da: başka yerlerden de sekme değiştirilebilir.
class AnaKabuk extends ConsumerStatefulWidget {
  const AnaKabuk({super.key});

  @override
  ConsumerState<AnaKabuk> createState() => _AnaKabukState();
}

class _AnaKabukState extends ConsumerState<AnaKabuk> {
  static const _kaymaSuresi = Duration(milliseconds: 320);

  late final PageController _sayfalar = PageController(initialPage: ref.read(anaSekmeProvider).index);
  final _anaSayfaKaydirma = ScrollController();

  // Sayfanın en son gittiği (ya da parmakla geldiği) sekme; provider bundan farklıysa sayfa oraya kaydırılır
  late AnaSekme _sayfaninSekmesi = ref.read(anaSekmeProvider);
  // Dokunarak başlayan kaymanın hedefi. Kayarken aradan geçilen sayfa (Ana Sayfa'dan Profilim'e giderken Sıralama)
  // sekmeyi değiştirmesin diye o sırada onPageChanged yok sayılır.
  int? _hedef;

  @override
  void initState() {
    super.initState();
    ref.read(dilProvider.notifier).esitle();
    // Reklam ayarları ve onay durumu; ilk çizim bittikten sonra
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(reklamIzniProvider.notifier).baslat();
    });
  }

  @override
  void dispose() {
    _sayfalar.dispose();
    _anaSayfaKaydirma.dispose();
    super.dispose();
  }

  void _sayfayaKay(int sayfa) {
    if (!_sayfalar.hasClients) return;
    if (_sayfalar.page == sayfa.toDouble()) return;
    _hedef = sayfa;
    _sayfalar.animateToPage(sayfa, duration: _kaymaSuresi, curve: Curves.easeOutCubic).whenComplete(() {
      if (_hedef != sayfa) return;
      _hedef = null;
      // Kayma parmakla yarıda kesildiyse sekme sayfanın durduğu yere uyar
      if (!mounted || !_sayfalar.hasClients) return;
      final durulan = _sayfalar.page?.round();
      if (durulan != null && durulan != sayfa) _sayfaDegisti(durulan);
    });
  }

  // Parmakla kaydırınca
  void _sayfaDegisti(int sayfa) {
    if (_hedef != null) return;
    _sayfaninSekmesi = AnaSekme.values[sayfa];
    ref.read(anaSekmeProvider.notifier).sec(_sayfaninSekmesi);
  }

  void _menudenSec(AnaSekme sekme) {
    if (sekme == ref.read(anaSekmeProvider)) {
      // Açık sekmeye tekrar dokununca: Ana Sayfa'da liste en üste kayar
      if (sekme == AnaSekme.anaSayfa && _anaSayfaKaydirma.hasClients) {
        _anaSayfaKaydirma.animateTo(0, duration: _kaymaSuresi, curve: Curves.easeOutCubic);
      }
      return;
    }
    ref.read(anaSekmeProvider.notifier).sec(sekme);
  }

  @override
  Widget build(BuildContext context) {
    final sekme = ref.watch(anaSekmeProvider);
    // Dönem, Sıralama sayfası henüz kurulmadan dışarıdan seçilebilir (⭐ rozeti): kabuk açıkken canlı kalsın
    ref.watch(siralamaDonemiProvider);
    final kullanici = ref.watch(kullaniciProvider);

    // Sekme dışarıdan (menü, rozet, puan kartı) değiştiyse sayfa kayarak gelir
    if (sekme != _sayfaninSekmesi) {
      _sayfaninSekmesi = sekme;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _sayfayaKay(sekme.index);
      });
    }

    // Sıralama ya da Profilim açıkken geri tuşu uygulamadan çıkmaz, Ana Sayfa'ya kayar
    return PopScope(
      canPop: sekme == AnaSekme.anaSayfa,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) ref.read(anaSekmeProvider.notifier).sec(AnaSekme.anaSayfa);
      },
      child: Stack(
        children: [
          Scaffold(
            body: PageView(
              controller: _sayfalar,
              onPageChanged: _sayfaDegisti,
              children: [
                _CanliTut(child: HomeScreen(kaydirma: _anaSayfaKaydirma)),
                const _CanliTut(child: LiderlikScreen(sekmede: true)),
                const _CanliTut(child: ProfilScreen()),
              ],
            ),
            bottomNavigationBar: _AltMenu(
              sayfalar: _sayfalar,
              secili: sekme,
              kullanici: kullanici,
              onSec: _menudenSec,
            ),
          ),
          // KIŞ TEMASI: geçici, kış bitince silinecek
          const Positioned.fill(child: KarKatmani()),
        ],
      ),
    );
  }
}

// Sayfa kaydırılıp ekrandan çıkınca baştan kurulmasın: kaydırma konumu, seçili dönem ve filtre korunur
class _CanliTut extends StatefulWidget {
  final Widget child;

  const _CanliTut({required this.child});

  @override
  State<_CanliTut> createState() => _CanliTutState();
}

class _CanliTutState extends State<_CanliTut> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

// Taktik tahtası görünümünde alt menü: yüzey renginde zemin, üstte tebeşir çizgi, üç eşit düğme.
// Seçili düğmenin üstündeki kısa sarı çizgi sayfayla birlikte kayar (parmakla kaydırırken parmağı izler).
class _AltMenu extends StatelessWidget {
  final PageController sayfalar;
  final AnaSekme secili;
  final KullaniciBilgisi? kullanici;
  final ValueChanged<AnaSekme> onSec;

  const _AltMenu({required this.sayfalar, required this.secili, required this.kullanici, required this.onSec});

  static const _yukseklik = 64.0;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // KIŞ TEMASI: geçici, kış bitince silinecek
        const KarBirikintisi(),
        DecoratedBox(
          decoration: const BoxDecoration(
            color: Renkler.yuzey,
            border: Border(top: BorderSide(color: Renkler.kenar, width: 1)),
          ),
          child: SafeArea(
            top: false,
            child: SizedBox(
              height: _yukseklik,
              child: Stack(
                children: [
                  Row(
                    children: [
                      _MenuDugmesi(
                        etiket: ceviri('nav.home'),
                        secili: secili == AnaSekme.anaSayfa,
                        onTap: () => onSec(AnaSekme.anaSayfa),
                        ikon: (renk) => Icon(Icons.home_rounded, color: renk, size: 26),
                      ),
                      _MenuDugmesi(
                        etiket: ceviri('nav.leaderboard'),
                        secili: secili == AnaSekme.siralama,
                        onTap: () => onSec(AnaSekme.siralama),
                        ikon: (renk) => Icon(
                          secili == AnaSekme.siralama ? Icons.emoji_events : Icons.emoji_events_outlined,
                          color: renk,
                          size: 26,
                        ),
                      ),
                      _MenuDugmesi(
                        etiket: ceviri('nav.profile'),
                        secili: secili == AnaSekme.profil,
                        onTap: () => onSec(AnaSekme.profil),
                        ikon: (_) => Container(
                          padding: const EdgeInsets.all(1),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: secili == AnaSekme.profil ? Renkler.vurgu : Colors.transparent,
                              width: 1.5,
                            ),
                          ),
                          child: KullaniciAvatari(kullanici: kullanici, yaricap: 12),
                        ),
                      ),
                    ],
                  ),
                  Positioned.fill(child: IgnorePointer(child: _Gosterge(sayfalar: sayfalar, secili: secili))),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// Seçili düğmenin üstündeki tebeşir sarısı çizgi. Yeri sayfanın o anki konumundan hesaplanır.
class _Gosterge extends StatelessWidget {
  final PageController sayfalar;
  final AnaSekme secili;

  const _Gosterge({required this.sayfalar, required this.secili});

  static const _genislik = 28.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, kisitlar) {
        final dilim = kisitlar.maxWidth / AnaSekme.values.length;
        return AnimatedBuilder(
          animation: sayfalar,
          builder: (context, _) {
            final konum = sayfalar.positions.length == 1 && sayfalar.position.hasContentDimensions
                ? sayfalar.page ?? secili.index.toDouble()
                : secili.index.toDouble();
            return Stack(
              children: [
                Positioned(
                  top: 0,
                  left: (konum + 0.5) * dilim - _genislik / 2,
                  width: _genislik,
                  height: 2.5,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: Renkler.vurgu, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _MenuDugmesi extends StatelessWidget {
  final String etiket;
  final bool secili;
  final VoidCallback onTap;
  final Widget Function(Color renk) ikon;

  const _MenuDugmesi({required this.etiket, required this.secili, required this.onTap, required this.ikon});

  @override
  Widget build(BuildContext context) {
    final renk = secili ? Renkler.vurgu : Renkler.metinSoluk;
    return Expanded(
      child: Semantics(
        button: true,
        selected: secili,
        label: etiket,
        excludeSemantics: true,
        child: InkResponse(
          onTap: onTap,
          containedInkWell: true,
          highlightShape: BoxShape.rectangle,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ikon(renk),
                const SizedBox(height: 3),
                Text(etiket, style: Yazi.tebesir(13, renk: renk), maxLines: 1),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
