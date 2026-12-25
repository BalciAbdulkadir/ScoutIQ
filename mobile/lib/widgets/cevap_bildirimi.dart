import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../dil/dil.dart';
import '../models/oyuncu_oneri.dart';
import '../services/oyun_deposu.dart';
import '../theme/renkler.dart';
import '../theme/yazi.dart';
import 'oyuncu_fotografi.dart';

// Eksik oyuncu / hatalı liste bildirimi (056_cevap_bildirimleri.sql). Izgara, Bingo ve Top 10'un bitiş ekranında küçük
// bir metin düğmesidir; dokununca alttan sayfa açılır: kutu seçilir (Top 10'da yok), oyuncu aranır ya da ismi yazılır,
// isteğe bağlı not eklenir. Sunucu sadece bitmiş oyunda ve günde en fazla 10 bildirim alır. Analitik olayı yoktur.
// Kariyer'de "Hatalı yol bildir" (hataliYol): soru seçilir (1–5), kısa açıklama yazılır, isteğe bağlı olarak "bu yol
// şu oyuncunun da" diye bir oyuncu seçilir (067; açıklama oyuncu seçilse de saklanır, ikisinden biri dolu olmalı).

// Bildirimin yapılabileceği bir kutu: Izgara'da hücre (0-8), Bingo'da kart kutusu
class BildirimYeri {
  final int yer;
  final String etiket;

  const BildirimYeri(this.yer, this.etiket);
}

// Bu oturumda bildirim yapılmış oyunlar (oyun id). Düğme bunlarda "Bildirildi" olur.
class BildirilenOyunlar extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void ekle(String oyunId) => state = {...state, oyunId};
}

final bildirilenOyunlarProvider = NotifierProvider<BildirilenOyunlar, Set<String>>(BildirilenOyunlar.new);

class CevapBildirDugmesi extends ConsumerWidget {
  final String oyunId;
  final String metin;
  // Seçilebilecek kutular; boşsa (Top 10) bütün liste bildirilir
  final List<BildirimYeri> yerler;
  final int sutunSayisi;
  // false: oyuncu aranmaz, sadece isim yazılır (Top 10'da teknik direktör ve kulüp listeleri)
  final bool oyuncuAranir;
  // Kariyer: "Hatalı yol bildir" akışı (yerler sorulardır)
  final bool hataliYol;

  const CevapBildirDugmesi({
    super.key,
    required this.oyunId,
    required this.metin,
    this.yerler = const [],
    this.sutunSayisi = 3,
    this.oyuncuAranir = true,
    this.hataliYol = false,
  });

  Future<void> _ac(BuildContext context, WidgetRef ref) async {
    final gonderildi = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Renkler.yuzeyYuksek,
      builder: (context) => CevapBildirimSayfasi(
        oyunId: oyunId,
        yerler: yerler,
        sutunSayisi: sutunSayisi,
        oyuncuAranir: oyuncuAranir,
        hataliYol: hataliYol,
      ),
    );
    if (gonderildi != true) return;
    ref.read(bildirilenOyunlarProvider.notifier).ekle(oyunId);
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(ceviri('common.thanks_will_review'))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bildirildi = ref.watch(bildirilenOyunlarProvider).contains(oyunId);
    return Center(
      // Ayrı anahtarlar: iki düğmenin yazı stilleri arasında geçiş animasyonu kurulmasın
      child: bildirildi
          ? TextButton.icon(
              key: const ValueKey('bildirildi'),
              onPressed: null,
              icon: const Icon(Icons.check_rounded, size: 18),
              label: Text(ceviri('report.reported')),
              style: TextButton.styleFrom(disabledForegroundColor: Renkler.metinSoluk),
            )
          : TextButton.icon(
              key: const ValueKey('bildir'),
              onPressed: () => _ac(context, ref),
              icon: const Icon(Icons.flag_outlined, size: 18),
              label: Text(metin),
              style: TextButton.styleFrom(
                foregroundColor: Renkler.metinIkincil,
                textStyle: const TextStyle(fontFamily: Yazi.govdeAilesi, fontSize: 14, decoration: TextDecoration.underline),
              ),
            ),
    );
  }
}

class CevapBildirimSayfasi extends ConsumerStatefulWidget {
  final String oyunId;
  final List<BildirimYeri> yerler;
  final int sutunSayisi;
  final bool oyuncuAranir;
  final bool hataliYol;

  const CevapBildirimSayfasi({
    super.key,
    required this.oyunId,
    required this.yerler,
    required this.sutunSayisi,
    required this.oyuncuAranir,
    this.hataliYol = false,
  });

  @override
  ConsumerState<CevapBildirimSayfasi> createState() => _CevapBildirimSayfasiState();
}

class _CevapBildirimSayfasiState extends ConsumerState<CevapBildirimSayfasi> {
  static const _enFazlaOneri = 6;
  static const _aramaBeklemesi = Duration(milliseconds: 250);

  final _arama = TextEditingController();
  final _isim = TextEditingController();
  final _not = TextEditingController();

  int? _yer;
  OyuncuOneri? _oyuncu;
  bool _elleYaz = false; // "Listede yok, ismini yaz" seçildi
  List<OyuncuOneri> _oneriler = [];
  bool _araniyor = false;
  bool _aramaHatasi = false;
  Timer? _aramaZamanlayici;
  int _aramaNo = 0;
  bool _gonderiliyor = false;
  String? _hata;

  bool get _top10 => widget.yerler.isEmpty;
  bool get _isimYaziliyor => _elleYaz || !widget.oyuncuAranir;

  bool get _hazir => widget.hataliYol
      ? _yer != null && (_oyuncu != null || _not.text.trim().isNotEmpty)
      : (_top10 || _yer != null) && (_oyuncu != null || (_isimYaziliyor && _isim.text.trim().isNotEmpty));

  @override
  void dispose() {
    _aramaZamanlayici?.cancel();
    _arama.dispose();
    _isim.dispose();
    _not.dispose();
    super.dispose();
  }

  void _aramaDegisti(String metin) {
    _aramaZamanlayici?.cancel();
    final arama = metin.trim();
    if (arama.length < 2) {
      _aramaNo++;
      setState(() {
        _oneriler = [];
        _araniyor = false;
        _aramaHatasi = false;
      });
      return;
    }
    setState(() => _araniyor = true);
    _aramaZamanlayici = Timer(_aramaBeklemesi, () => _ara(arama));
  }

  Future<void> _ara(String arama) async {
    final buArama = ++_aramaNo;
    try {
      final sonuc = (await ref.read(oyunDeposuProvider).oyuncuAra(arama)).take(_enFazlaOneri).toList();
      if (!mounted || buArama != _aramaNo) return;
      setState(() {
        _oneriler = sonuc;
        _araniyor = false;
        _aramaHatasi = false;
      });
    } catch (_) {
      if (!mounted || buArama != _aramaNo) return;
      setState(() {
        _oneriler = [];
        _araniyor = false;
        _aramaHatasi = true;
      });
    }
  }

  void _oyuncuSec(OyuncuOneri oyuncu) {
    FocusScope.of(context).unfocus();
    setState(() {
      _oyuncu = oyuncu;
      _hata = null;
    });
  }

  void _oyuncuyuKaldir() => setState(() => _oyuncu = null);

  void _elleYazmayaGec() {
    _isim.text = _arama.text.trim();
    setState(() {
      _elleYaz = true;
      _hata = null;
    });
  }

  void _aramayaDon() => setState(() => _elleYaz = false);

  Future<void> _gonder() async {
    if (!_hazir || _gonderiliyor) return;
    final not = _not.text.trim();
    setState(() {
      _gonderiliyor = true;
      _hata = null;
    });
    try {
      // Kariyer'de açıklama serbest metin olarak gider (oyuncu seçilse de saklanır, 067)
      await ref.read(oyunDeposuProvider).cevapBildir(
            oyunId: widget.oyunId,
            yer: _top10 ? null : _yer,
            oyuncuId: _oyuncu?.id,
            serbestMetin: widget.hataliYol
                ? (not.isEmpty ? null : not)
                : (_oyuncu == null ? _isim.text.trim() : null),
            not: widget.hataliYol || not.isEmpty ? null : not,
          );
      if (mounted) Navigator.pop(context, true);
    } on CevapBildirimHatasi catch (e) {
      if (mounted) setState(() => _hata = e.mesaj);
    } catch (_) {
      if (mounted) setState(() => _hata = cevapBildirimHataMesaji(null));
    } finally {
      if (mounted) setState(() => _gonderiliyor = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.hataliYol) return _hataliYolSayfasi(context);
    var adim = 0;
    return SafeArea(
      child: Padding(
        // Klavye açılınca sayfa yukarı kalkar
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                Yazi.buyuk(_top10 ? ceviri('report.list_title') : ceviri('report.player_title')),
                style: Yazi.baslik(26, kalinlik: FontWeight.w900),
              ),
              const SizedBox(height: 6),
              Text(
                _top10
                    ? ceviri('report.list_body')
                    : ceviri('report.player_body'),
                style: const TextStyle(color: Renkler.metinIkincil, fontSize: 14, height: 1.35),
              ),
              if (!_top10) ...[
                const SizedBox(height: 18),
                _AdimBasligi(no: ++adim, metin: ceviri('report.choose_box')),
                const SizedBox(height: 8),
                _YerIzgarasi(
                  yerler: widget.yerler,
                  sutunSayisi: widget.sutunSayisi,
                  secili: _yer,
                  onSec: _gonderiliyor ? null : (yer) => setState(() => _yer = yer),
                ),
              ],
              const SizedBox(height: 18),
              _AdimBasligi(no: ++adim, metin: widget.oyuncuAranir ? ceviri('report.choose_player') : ceviri('report.write_name')),
              const SizedBox(height: 8),
              _oyuncuAlani(),
              const SizedBox(height: 18),
              _AdimBasligi(no: ++adim, metin: ceviri('report.note')),
              const SizedBox(height: 4),
              TextField(
                controller: _not,
                enabled: !_gonderiliyor,
                maxLength: 200,
                maxLines: 2,
                minLines: 1,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(hintText: ceviri('report.note_hint')),
              ),
              if (_hata != null) ...[
                const SizedBox(height: 6),
                Text(_hata!, style: Yazi.tebesir(16, renk: Renkler.hata)),
              ],
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _hazir && !_gonderiliyor ? _gonder : null,
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                child: _gonderiliyor
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(Yazi.buyuk(ceviri('common.submit'))),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Kariyer: soru, kısa açıklama, isteğe bağlı oyuncu
  Widget _hataliYolSayfasi(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(Yazi.buyuk(ceviri('report.path_title')), style: Yazi.baslik(26, kalinlik: FontWeight.w900)),
              const SizedBox(height: 6),
              Text(
                ceviri('report.path_body'),
                style: const TextStyle(color: Renkler.metinIkincil, fontSize: 14, height: 1.35),
              ),
              const SizedBox(height: 18),
              _AdimBasligi(no: 1, metin: ceviri('report.choose_question')),
              const SizedBox(height: 8),
              _YerIzgarasi(
                yerler: widget.yerler,
                sutunSayisi: widget.sutunSayisi,
                secili: _yer,
                onSec: _gonderiliyor ? null : (yer) => setState(() => _yer = yer),
              ),
              const SizedBox(height: 18),
              _AdimBasligi(no: 2, metin: ceviri('report.path_note')),
              const SizedBox(height: 4),
              TextField(
                key: const ValueKey('bildirim_aciklama'),
                controller: _not,
                enabled: !_gonderiliyor,
                maxLength: 200,
                maxLines: 3,
                minLines: 1,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => setState(() => _hata = null),
                decoration: InputDecoration(hintText: ceviri('report.path_note_hint')),
              ),
              const SizedBox(height: 14),
              _AdimBasligi(no: 3, metin: ceviri('report.path_other_player')),
              const SizedBox(height: 8),
              _oyuncuAlani(),
              if (_hata != null) ...[
                const SizedBox(height: 6),
                Text(_hata!, style: Yazi.tebesir(16, renk: Renkler.hata)),
              ],
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _hazir && !_gonderiliyor ? _gonder : null,
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                child: _gonderiliyor
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(Yazi.buyuk(ceviri('common.submit'))),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _oyuncuAlani() {
    final secilen = _oyuncu;
    if (secilen != null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: Renkler.vurgu, width: 1.6),
            color: Renkler.vurgu.withValues(alpha: 0.08),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              OyuncuFotografi.yuvarlak(isim: secilen.isim, fotoUrl: secilen.fotoUrl, boyut: 30, harfRengi: Renkler.vurgu),
              const SizedBox(width: 10),
              Flexible(
                child: Text(secilen.isim,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: Yazi.tebesir(19, renk: Renkler.vurgu)),
              ),
              IconButton(
                tooltip: ceviri('common.remove_selection'),
                visualDensity: VisualDensity.compact,
                onPressed: _gonderiliyor ? null : _oyuncuyuKaldir,
                icon: const Icon(Icons.close_rounded, color: Renkler.metinIkincil, size: 18),
              ),
            ],
          ),
        ),
      );
    }

    if (_isimYaziliyor) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('bildirim_isim'),
            controller: _isim,
            enabled: !_gonderiliyor,
            maxLength: 60,
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => setState(() => _hata = null),
            style: Yazi.tebesir(20),
            decoration: InputDecoration(hintText: widget.oyuncuAranir ? ceviri('report.player_name') : ceviri('report.missing_or_wrong')),
          ),
          if (widget.oyuncuAranir)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _gonderiliyor ? null : _aramayaDon,
                style: TextButton.styleFrom(foregroundColor: Renkler.metinIkincil),
                child: Text(ceviri('report.back_to_search')),
              ),
            ),
        ],
      );
    }

    final aranan = _arama.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const ValueKey('bildirim_arama'),
          controller: _arama,
          enabled: !_gonderiliyor,
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.words,
          onChanged: _aramaDegisti,
          style: Yazi.tebesir(20),
          decoration: InputDecoration(
            hintText: ceviri('report.search_player'),
            suffixIcon: _araniyor
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : null,
          ),
        ),
        if (_aramaHatasi)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(ceviri('common.search_failed'), style: const TextStyle(color: Renkler.hata, fontSize: 13)),
          ),
        for (final oyuncu in _oneriler)
          InkWell(
            borderRadius: BorderRadius.circular(7),
            onTap: () => _oyuncuSec(oyuncu),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Row(
                children: [
                  OyuncuFotografi(isim: oyuncu.isim, fotoUrl: oyuncu.fotoUrl, boyut: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(oyuncu.isim,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Renkler.metin, fontSize: 16, fontWeight: FontWeight.w500)),
                  ),
                ],
              ),
            ),
          ),
        if (aranan.length >= 2 && !_araniyor && _oneriler.isEmpty && !_aramaHatasi)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(ceviri('common.no_name_match'), style: const TextStyle(color: Renkler.metinSoluk, fontSize: 13)),
          ),
        if (!widget.hataliYol)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _gonderiliyor ? null : _elleYazmayaGec,
            icon: const Icon(Icons.edit_outlined, size: 16),
            label: Text(ceviri('report.not_listed')),
            style: TextButton.styleFrom(foregroundColor: Renkler.vurgu),
          ),
        ),
      ],
    );
  }
}

class _AdimBasligi extends StatelessWidget {
  final int no;
  final String metin;

  const _AdimBasligi({required this.no, required this.metin});

  @override
  Widget build(BuildContext context) => Text(Yazi.buyuk(ceviri('report.step', {'number': no, 'title': metin})), style: Yazi.etiket(boyut: 12));
}

// Kutular, kartın ya da tahtanın dizilişiyle. Seçilen kutu tebeşir sarısıyla çizilir.
class _YerIzgarasi extends StatelessWidget {
  final List<BildirimYeri> yerler;
  final int sutunSayisi;
  final int? secili;
  final void Function(int yer)? onSec;

  const _YerIzgarasi({required this.yerler, required this.sutunSayisi, required this.secili, required this.onSec});

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: sutunSayisi,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 6,
      crossAxisSpacing: 6,
      childAspectRatio: 2,
      children: [
        for (final yer in yerler)
          _YerKutusu(yer: yer, secili: yer.yer == secili, onTap: onSec == null ? null : () => onSec!(yer.yer)),
      ],
    );
  }
}

class _YerKutusu extends StatelessWidget {
  final BildirimYeri yer;
  final bool secili;
  final VoidCallback? onTap;

  const _YerKutusu({required this.yer, required this.secili, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final renk = secili ? Renkler.vurgu : Renkler.kenar;
    return Semantics(
      selected: secili,
      button: true,
      child: Material(
        color: secili ? Renkler.vurgu.withValues(alpha: 0.12) : Renkler.yuzey,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: renk, width: secili ? 2 : 1.2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Center(
              child: Text(
                yer.etiket,
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: secili ? Renkler.vurgu : Renkler.metinIkincil,
                  fontSize: 11.5,
                  height: 1.15,
                  fontWeight: secili ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
