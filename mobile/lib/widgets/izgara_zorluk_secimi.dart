import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../dil/dil.dart';
import '../models/izgara.dart';
import '../models/oyun_modu.dart';
import '../models/puan.dart';
import '../providers/hub_provider.dart';
import '../providers/reklam_provider.dart';
import '../screens/izgara_screen.dart';
import '../screens/top10_screen.dart';
import '../theme/renkler.dart';
import '../theme/yazi.dart';
import 'oyun_kurallari.dart';
import 'tebesir.dart';

// Ana menüde Kesişim, Bonservis ya da Bingo kutucuğuna dokununca çağrılır. ekran, seçilen zorluğun oyun tipi ve süreyle
// oyun ekranını kurar.
// - Bugün bir zorluk açıldıysa sorulmadan o zorluk açılır: yarımsa sunucudaki kalan süresiyle kaldığı yerden,
//   bittiyse sonucuyla. Her oyunda günde tek zorluk oynanır, sunucu da buna izin vermez (019_zorluk_modlari.sql).
// - Yoksa önce zorluk, sonra süre seçilir ve oyun açılır.
// Dönünce ana menü tazelenir.
Future<void> zorlukluOyunuAc(
  BuildContext context,
  WidgetRef ref,
  OyunModu mod,
  Widget Function(String oyunTipi, int? sure) ekran,
) async {
  final oyun = mod.tip!;
  final altTipler = mod.altTipler!;
  int? zorluk;
  OyunSuresi sure = OyunSuresi.suresiz;

  // Gün değiştiyse dünkü zorluk bugüne taşınmasın: bugünkü kayıt yeni tarihle okunur
  ref.read(bugunProvider.notifier).kontrolEt();
  try {
    zorluk = (await ref.read(bugunkuModProvider(oyun).future))?.zorluk;
  } catch (_) {
    // Bilinmiyorsa seçim gösterilir; sunucu ikinci bir zorluğun başlatılmasına zaten izin vermez
  }
  if (!context.mounted) return;

  if (zorluk == null) {
    final secim = await showModalBottomSheet<ZorlukSureSecimi>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => ZorlukSureSecimSayfasi(
        oyunAdi: mod.baslik,
        oyun: oyun,
        cizim: mod.cizim ?? TebesirCizimi.kesisim,
        zorluklar: [
          for (var i = 0; i < altTipler.length; i++) (ad: zorlukAdlari[i], aciklama: mod.zorlukAciklamalari?[i] ?? ''),
        ],
        sureler: mod.sureSecenekleri,
        onizleme: mod.onizleme,
      ),
    );
    if (secim == null || !context.mounted) return;
    zorluk = secim.zorluk!;
    sure = secim.sure;
  }

  final oyunTipi = altTipler[zorluk];
  await Navigator.push(context, MaterialPageRoute(builder: (context) => ekran(oyunTipi, sure.saniye)));
  if (!context.mounted) return;
  ref.read(gecisYoneticisiProvider).ekranKapandi();
  ref.invalidate(bugunOynananlarProvider);
  ref.invalidate(bugunkuModProvider(oyun));
}

// Ana menüde zorluk modu olmayan bir oyunun (Bingo) kutucuğuna dokununca çağrılır.
// - Bugün başlandıysa sorulmadan açılır: yarımsa sunucudaki kalan süresiyle kaldığı yerden, bittiyse sonucuyla.
// - Yoksa sadece süre seçilir (oyunun süre seçenekleriyle) ve oyun açılır.
// Dönünce ana menü tazelenir.
Future<void> tekModluOyunuAc(
  BuildContext context,
  WidgetRef ref,
  OyunModu mod,
  Widget Function(String oyunTipi, int? sure) ekran,
) async {
  final oyunTipi = mod.tip!;
  var sure = OyunSuresi.suresiz;
  bool baslandi;

  ref.read(bugunProvider.notifier).kontrolEt();
  try {
    baslandi = await ref.read(bugunkuModProvider(oyunTipi).future) != null;
  } catch (_) {
    baslandi = false; // Bilinmiyorsa seçim gösterilir; başlanmış oyunda sunucudaki süre geçerli olur
  }
  if (!context.mounted) return;

  if (!baslandi) {
    final secim = await showModalBottomSheet<ZorlukSureSecimi>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => ZorlukSureSecimSayfasi(
        oyunAdi: mod.baslik,
        oyun: oyunTipi,
        cizim: mod.cizim ?? TebesirCizimi.kesisim,
        sureler: mod.sureSecenekleri,
        onizleme: mod.onizleme,
      ),
    );
    if (secim == null || !context.mounted) return;
    sure = secim.sure;
  }

  await Navigator.push(context, MaterialPageRoute(builder: (context) => ekran(oyunTipi, sure.saniye)));
  if (!context.mounted) return;
  ref.read(gecisYoneticisiProvider).ekranKapandi();
  ref.invalidate(bugunOynananlarProvider);
  ref.invalidate(bugunkuModProvider(oyunTipi));
}

// Ana menüde Top 10 kutucuğuna dokununca çağrılır.
// - Bugün başlandıysa sorulmadan açılır: yarımsa kaldığı yerden (canlı ya da cansız, sunucudaki kayda göre), bittiyse
//   sonucuyla.
// - Yoksa kurallardan sonra mod seçilir: 3 canla (puanlı) ya da cansız (puansız, 045_top10_cansiz.sql).
// Dönünce ana menü tazelenir.
Future<void> top10Ac(BuildContext context, WidgetRef ref, OyunModu mod) async {
  final oyunTipi = mod.tip!;
  var cansiz = false;
  bool baslandi;

  ref.read(bugunProvider.notifier).kontrolEt();
  try {
    baslandi = await ref.read(bugunkuModProvider(oyunTipi).future) != null;
  } catch (_) {
    baslandi = false; // Bilinmiyorsa seçim gösterilir; başlanmış oyunda sunucudaki mod geçerli olur
  }
  if (!context.mounted) return;

  if (!baslandi) {
    final secim = await showModalBottomSheet<ZorlukSureSecimi>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => ZorlukSureSecimSayfasi(
        oyunAdi: mod.baslik,
        oyun: oyunTipi,
        cizim: mod.cizim ?? TebesirCizimi.top10,
        sureler: mod.sureSecenekleri,
        onizleme: mod.onizleme,
        canSecimi: true,
      ),
    );
    if (secim == null || !context.mounted) return;
    cansiz = secim.cansiz;
  }

  await Navigator.push(context, MaterialPageRoute(builder: (context) => Top10Screen(oyunTipi: oyunTipi, cansiz: cansiz)));
  if (!context.mounted) return;
  ref.read(gecisYoneticisiProvider).ekranKapandi();
  ref.invalidate(bugunOynananlarProvider);
  ref.invalidate(bugunkuModProvider(oyunTipi));
}

// Ana menüde Izgara kutucuğuna dokununca çağrılır.
// - Bugün bir tahtaya başlandıysa sorulmadan o tahta açılır: yarımsa kaldığı yerden (sunucudaki kalan süresiyle),
//   bittiyse sonucuyla. Zorluklu oyunlarda günde tek zorluk oynanır, sunucu da buna izin vermez (019).
// - Yoksa önce zorluk, sonra süre seçilir ve tahta açılır.
// Dönünce ana menü tazelenir.
Future<void> izgaraAc(BuildContext context, WidgetRef ref) async {
  IzgaraZorlugu? acilacak;
  OyunSuresi sure = OyunSuresi.suresiz;

  ref.read(bugunProvider.notifier).kontrolEt();
  try {
    acilacak = (await ref.read(bugunkuIzgaraProvider.future))?.zorluk;
  } catch (_) {
    // Bilinmiyorsa seçim gösterilir; sunucu ikinci bir Izgara'nın başlatılmasına zaten izin vermez
  }
  if (!context.mounted) return;

  if (acilacak == null) {
    final secim = await showModalBottomSheet<ZorlukSureSecimi>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => ZorlukSureSecimSayfasi(
        oyunAdi: oyunAdiMetni('izgara'),
        oyun: 'izgara',
        cizim: TebesirCizimi.izgara,
        zorluklar: [for (final z in IzgaraZorlugu.values) (ad: z.ad, aciklama: z.aciklama)],
        onizleme: oyunModlari.firstWhere((m) => m.tip == 'izgara').onizleme,
      ),
    );
    if (secim == null || !context.mounted) return;
    acilacak = IzgaraZorlugu.values[secim.zorluk!];
    sure = secim.sure;
  }

  final zorluk = acilacak;
  await Navigator.push(context, MaterialPageRoute(builder: (context) => IzgaraScreen(zorluk: zorluk, sure: sure.saniye)));
  if (!context.mounted) return;
  ref.read(gecisYoneticisiProvider).ekranKapandi();
  ref.invalidate(bugunOynananlarProvider);
  ref.invalidate(bugunkuModProvider('izgara'));
  ref.invalidate(bugunkuIzgaraProvider);
}

// Seçim sayfasının sonucu: zorluğun sırası (0 kolay, 1 orta, 2 zor; zorluksuz oyunda null), süre ve Top 10'da cansız
// mod (diğer oyunlarda false)
typedef ZorlukSureSecimi = ({int? zorluk, OyunSuresi sure, bool cansiz});

// Oyun başlamadan açılan alt sayfa. Önizleme verildiyse önce oyunun kuralları gösterilir.
// Zorluklu oyunda sonra 3 zorluktan biri, ardından süre seçilir. Zorluksuz oyunda (Bingo) sadece süre seçilir.
// canSecimi (Top 10): kurallardan sonra 3 can (puanlı) ya da cansız (puansız) seçilir.
class ZorlukSureSecimSayfasi extends StatefulWidget {
  final String oyunAdi;
  final String? oyun; // kesisim, bonservis, izgara, bingo: seçime göre en yüksek puanı yazmak için
  final TebesirCizimi cizim;
  final List<({String ad, String aciklama})>? zorluklar; // null: zorluksuz oyun
  final List<OyunSuresi> sureler; // Seçilebilen süreler
  final OyunOnizlemesi? onizleme; // Doluysa sayfa kurallarla açılır
  final bool canSecimi; // Top 10: canlı ya da cansız oynama seçimi

  const ZorlukSureSecimSayfasi({
    super.key,
    required this.oyunAdi,
    this.oyun,
    required this.cizim,
    this.zorluklar,
    this.sureler = OyunSuresi.values,
    this.onizleme,
    this.canSecimi = false,
  });

  @override
  State<ZorlukSureSecimSayfasi> createState() => _ZorlukSureSecimSayfasiState();
}

class _ZorlukSureSecimSayfasiState extends State<ZorlukSureSecimSayfasi> {
  int? _zorluk;
  OyunSuresi? _sure;
  late bool _onizlemede = widget.onizleme != null;

  // Zorluk yok ve tek süre seçeneği var: kurallardan sonra seçim adımı gösterilmez
  bool get _secimsiz => widget.zorluklar == null && widget.sureler.length == 1 && !widget.canSecimi;

  @override
  Widget build(BuildContext context) {
    final zorluk = _zorluk;
    final zorluksuz = widget.zorluklar == null;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: _onizlemede
                ? _onizlemeAdimi(widget.onizleme!)
                : widget.canSecimi
                    ? _canAdimi()
                    : zorluksuz || zorluk != null
                    ? _sureAdimi(zorluk)
                    : _zorlukAdimi(),
          ),
        ),
      ),
    );
  }

  Widget _baslik({required String aciklama, String? secilenZorluk}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TebesirIkonu(cizim: widget.cizim, boyut: 38),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(child: Text(Yazi.buyuk(widget.oyunAdi), style: Yazi.baslik(26, kalinlik: FontWeight.w900))),
                  if (secilenZorluk != null) ...[
                    const SizedBox(width: 8),
                    TebesirEtiket(secilenZorluk, secili: true),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              Text(aciklama, style: const TextStyle(color: Renkler.metinIkincil, fontSize: 13.5, height: 1.35)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _adim(String metin) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 10),
        child: Text(Yazi.buyuk(metin), style: Yazi.etiket(renk: Renkler.vurgu)),
      );

  // Seçim adımından kurallara geri dönüş
  Widget _kurallaraDon() {
    if (widget.onizleme == null) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton(
        onPressed: () => setState(() => _onizlemede = true),
        style: TextButton.styleFrom(foregroundColor: Renkler.metinIkincil, padding: EdgeInsets.zero),
        child: Text(ceviri('setup.back_to_rules')),
      ),
    );
  }

  // Oyunun önizlemesi: ne olduğu, numaralı kurallar ve puanlama. Uzun metin kaydırılır, buton hep altta durur.
  Widget _onizlemeAdimi(OyunOnizlemesi onizleme) {
    final zorluksuz = widget.zorluklar == null;
    return ConstrainedBox(
      key: const ValueKey('onizleme'),
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _baslik(aciklama: zorluksuz ? ceviri('setup.single_mode_note') : ceviri('setup.difficulty_note')),
          Flexible(
            child: SingleChildScrollView(child: OyunKurallari(onizleme: onizleme, cizim: widget.cizim)),
          ),
          const SizedBox(height: 16),
          FilledButton(
            // Zorluk yok ve tek süre seçeneği varsa (Top 10) seçilecek bir şey kalmaz: oyun hemen açılır
            onPressed: _secimsiz
                ? () => Navigator.pop(context, (zorluk: null, sure: widget.sureler.single, cansiz: false))
                : () => setState(() => _onizlemede = false),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            child: Text(Yazi.buyuk(_secimsiz
                ? ceviri('setup.got_it_start')
                : widget.canSecimi
                    ? ceviri('setup.got_it_mode')
                    : zorluksuz
                        ? ceviri('setup.got_it_timer')
                        : ceviri('setup.got_it_difficulty'))),
          ),
        ],
      ),
    );
  }

  Widget _zorlukAdimi() {
    final zorluklar = widget.zorluklar!;
    return Column(
      key: const ValueKey('zorluk'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _baslik(aciklama: ceviri('setup.one_difficulty_today')),
        _kurallaraDon(),
        _adim(ceviri('setup.step_difficulty')),
        for (var i = 0; i < zorluklar.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _SecimSatiri(
            baslik: zorluklar[i].ad,
            aciklama: zorluklar[i].aciklama,
            carpan: '×${carpanMetni(zorlukCarpanlari[_zorlukKodlari[i]]!)}',
            onTap: () => setState(() => _zorluk = i),
          ),
        ],
      ],
    );
  }

  static const _zorlukKodlari = ['kolay', 'orta', 'zor'];

  // Top 10: 3 canla (puanlı) ya da cansız (puansız). Seçince oyun hemen açılır.
  Widget _canAdimi() {
    void sec(bool cansiz) => Navigator.pop(context, (zorluk: null, sure: widget.sureler.first, cansiz: cansiz));
    return Column(
      key: const ValueKey('can'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _baslik(aciklama: ceviri('setup.choose_mode_hint')),
        _kurallaraDon(),
        _adim(ceviri('setup.choose_mode')),
        _SecimSatiri(
          baslik: ceviri('setup.lives_title'),
          aciklama: ceviri('setup.lives_body'),
          carpan: ceviri('setup.with_points'),
          onTap: () => sec(false),
        ),
        const SizedBox(height: 8),
        _SecimSatiri(
          baslik: ceviri('setup.no_lives_title'),
          aciklama: ceviri('setup.no_lives_body'),
          carpan: ceviri('setup.without_points'),
          carpanRengi: Renkler.metinSoluk,
          onTap: () => sec(true),
        ),
        const SizedBox(height: 14),
        Text(
          ceviri('setup.mode_locked'),
          style: const TextStyle(color: Renkler.metinSoluk, fontSize: 12.5, height: 1.35),
        ),
      ],
    );
  }

  // "En fazla 360 puan" ya da süresizde "Süresiz oyunlar tabloya girmez"
  String _puanOzeti(int? zorluk, OyunSuresi sure) {
    if (sure.saniye == null) return ceviri('setup.untimed_no_board');
    final oyun = widget.oyun;
    final enFazla = oyun == null
        ? null
        : enFazlaPuan(oyun: oyun, zorluk: zorluk == null ? null : _zorlukKodlari[zorluk], sure: sure.saniye);
    return enFazla == null ? ceviri('setup.timer_earns_points') : ceviri('setup.max_points', {'count': enFazla});
  }

  Widget _sureAdimi(int? zorluk) {
    final sure = _sure;
    final zorlukAdi = zorluk == null ? null : widget.zorluklar![zorluk].ad;

    final dar = widget.sureler.length == 3;

    Widget sureKutusu(OyunSuresi s) {
      final secili = s == sure;
      final saniye = s.saniye;
      // Puan çarpanı; süresiz oyun puansızdır
      final carpanYazisi = Text(
        saniye == null ? ceviri('setup.without_points') : '×${carpanMetni(sureCarpanlari[saniye] ?? 1)}',
        style: Yazi.tebesir(16, renk: saniye == null ? Renkler.metinSoluk : Renkler.vurgu, kalinlik: FontWeight.w400),
      );
      return Expanded(
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () => setState(() => _sure = s),
            borderRadius: BorderRadius.circular(6),
            child: TebesirKutusu(
              kenarRengi: secili ? Renkler.vurgu : Renkler.kenar,
              dolgu: secili ? Renkler.vurgu.withValues(alpha: 0.08) : null,
              padding: EdgeInsets.symmetric(horizontal: dar ? 8 : 14, vertical: 12),
              // Üç kutu yan yana durunca sayı ve etiket alt alta yazılır, dar kutuya sığsın
              child: Flex(
                direction: dar ? Axis.vertical : Axis.horizontal,
                crossAxisAlignment: dar ? CrossAxisAlignment.center : CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(saniye == null ? '∞' : '$saniye', style: Yazi.tebesir(30, renk: secili ? Renkler.vurgu : Renkler.metin)),
                  if (!dar) const SizedBox(width: 6),
                  Text(Yazi.buyuk(saniye == null ? ceviri('setup.untimed_unit') : ceviri('setup.seconds_unit')), style: Yazi.etiket(boyut: 10)),
                  // Dar kutuda alta yazılır; geniş kutuda sağa yaslanır ve sığmazsa küçülür
                  if (dar) ...[const SizedBox(height: 4), carpanYazisi]
                  else ...[
                    const SizedBox(width: 6),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: FittedBox(fit: BoxFit.scaleDown, child: carpanYazisi),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    // Üst kısım küçük ekranda kayar; puan özeti ve başla düğmesi hep altta görünür
    final ust = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _baslik(aciklama: ceviri('setup.choose_timer_hint'), secilenZorluk: zorlukAdi),
        if (zorlukAdi == null) _kurallaraDon(),
        if (zorlukAdi != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() {
                _zorluk = null;
                _sure = null;
              }),
              style: TextButton.styleFrom(foregroundColor: Renkler.metinIkincil, padding: EdgeInsets.zero),
              child: Text(ceviri('setup.change_difficulty')),
            ),
          ),
        _adim(zorlukAdi == null ? ceviri('setup.choose_timer') : ceviri('setup.step_timer')),
        // Üç ya da daha az seçenek tek satırda, dört seçenek iki satırda
        for (final (i, satir) in _satirlar(widget.sureler).indexed) ...[
          if (i > 0) const SizedBox(height: 8),
          Row(children: [
            for (final (j, s) in satir.indexed) ...[
              if (j > 0) const SizedBox(width: 8),
              sureKutusu(s),
            ],
          ]),
        ],
        const SizedBox(height: 14),
        Text(
          zorlukAdi == null
              ? ceviri('setup.timer_runs')
              : ceviri('setup.choice_locked'),
          style: const TextStyle(color: Renkler.metinSoluk, fontSize: 12.5, height: 1.35),
        ),
      ],
    );

    return ConstrainedBox(
      key: const ValueKey('sure'),
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(child: SingleChildScrollView(child: ust)),
          // Süre seçilmeden de yer tutar: seçim yapınca sayfanın boyu değişmesin
          const SizedBox(height: 12),
          Text(
            sure == null ? ceviri('setup.choose_timer_points') : _puanOzeti(zorluk, sure),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Yazi.tebesir(17, renk: sure?.saniye == null ? Renkler.metinSoluk : Renkler.vurgu),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: sure == null ? null : () => Navigator.pop(context, (zorluk: zorluk, sure: sure, cansiz: false)),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            child: Text(
              Yazi.buyuk(
                sure == null
                    ? ceviri('setup.choose_timer')
                    : zorlukAdi == null
                        ? ceviri('setup.start_timer', {'timer': sure.ad})
                        : ceviri('setup.start_difficulty_timer', {'difficulty': zorlukAdi, 'timer': sure.ad}),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

List<List<OyunSuresi>> _satirlar(List<OyunSuresi> sureler) =>
    sureler.length <= 3 ? [sureler] : [for (var i = 0; i < sureler.length; i += 2) sureler.skip(i).take(2).toList()];

class _SecimSatiri extends StatelessWidget {
  final String baslik;
  final String aciklama;
  final String? carpan; // Puan çarpanı, ör. "×1.5"
  final Color carpanRengi;
  final VoidCallback onTap;

  const _SecimSatiri({
    required this.baslik,
    required this.aciklama,
    this.carpan,
    this.carpanRengi = Renkler.vurgu,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: TebesirKutusu(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(Yazi.buyuk(baslik), style: Yazi.baslik(19)),
                    const SizedBox(height: 4),
                    Text(aciklama, style: const TextStyle(color: Renkler.metinIkincil, fontSize: 12.5)),
                  ],
                ),
              ),
              if (carpan != null) ...[
                const SizedBox(width: 10),
                Text(carpan!, style: Yazi.tebesir(18, renk: carpanRengi)),
              ],
              const SizedBox(width: 10),
              Text('→', style: Yazi.tebesir(20, renk: Renkler.metinIkincil)),
            ],
          ),
        ),
      ),
    );
  }
}
