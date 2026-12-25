import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../dil/dil.dart';
import '../models/paylasim_karti.dart';
import '../providers/hub_provider.dart' show oyunGunu;
import '../models/oyuncu_oneri.dart';
import '../models/top10.dart';
import '../providers/top10_provider.dart';
import '../theme/renkler.dart';
import '../theme/yazi.dart';
import '../widgets/gunluk_kiyas.dart';
import '../widgets/seri_koruma_notu.dart';
import '../widgets/puan_karti.dart';
import '../widgets/kulup_logosu.dart';
import '../widgets/devam_kapisi.dart';
import '../widgets/oyun_mesaj_karti.dart';
import '../widgets/oyun_ortak.dart';
import '../widgets/oyuncu_arama.dart';
import '../widgets/oyuncu_fotografi.dart';
import '../widgets/tebesir.dart';
import '../widgets/oyun_kurallari.dart';
import '../services/paylasim.dart';
import '../widgets/paylas_dugmesi.dart';
import '../widgets/cevap_bildirimi.dart';

// Top 10: başlıktaki listenin 10 satırını bulma oyunu. Her satırda oyuncunun uyruğunun bayrağı ipucu olarak açıktır.
// Kullanıcı sıra seçmez; listedeki cevap kendi sırasındaki satıra sunucu tarafından yerleştirilir.
// Liste kronolojik "son 10" olabilir (satırda sezon ya da yıl aralığı); cevap oyuncu, teknik direktör ya da kulüp
// olabilir. Aynı cevap birden fazla satırdaysa tek doğru tahmin hepsini doldurur (055).
class Top10Screen extends ConsumerStatefulWidget {
  // Günlük oyunun tipi. Top 10'un zorluk modu yoktur: 'top10'
  final String oyunTipi;
  // Top 10'da süre yoktur; ana menünün ortak açılışı için tutulur
  final int? sure;
  // Oyun yeni açılacaksa cansız (puansız) açılsın (045). Bugün açılmış oyunun modu sunucudan gelir.
  final bool cansiz;

  const Top10Screen({super.key, this.oyunTipi = 'top10', this.sure, this.cansiz = false});

  @override
  ConsumerState<Top10Screen> createState() => _Top10ScreenState();
}

class _Top10ScreenState extends ConsumerState<Top10Screen> {
  String get oyunTipi => widget.oyunTipi;
  Top10Acilis get _acilis => Top10Acilis(oyunTipi: oyunTipi, cansiz: widget.cansiz);

  // Oyun bu ekranda bitti (oynanıyor -> bitti): bitiş ekranı kutlamayla açılır. Bitmiş oyun tekrar açılınca false kalır.
  bool _kutla = false;

  @override
  Widget build(BuildContext context) {
    ref.listen(top10Provider(_acilis), (onceki, simdiki) {
      if (onceki?.durum == Top10Durumu.oynaniyor && simdiki.durum == Top10Durumu.bitti) _kutla = true;
    });
    final state = ref.watch(top10Provider(_acilis));
    final oynaniyor = state.durum == Top10Durumu.oynaniyor;

    return Scaffold(
      appBar: AppBar(
        title: Text(Yazi.buyuk(oyunAdiMetni('top10'))),
        actions: [
          const KurallarDugmesi(oyun: 'top10'),
          if (oynaniyor)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton.icon(
                onPressed: state.gonderiliyor ? null : () => _pesEt(context, ref, state),
                style: TextButton.styleFrom(
                  foregroundColor: Renkler.metinIkincil,
                  textStyle: Yazi.tebesir(16, kalinlik: FontWeight.w400),
                ),
                icon: const Icon(Icons.flag_outlined, size: 18),
                label: Text(ceviri('game.give_up')),
              ),
            ),
        ],
      ),
      body: TahtaZemini(
        child: SafeArea(child: DevamKapisi(oyunTipi: oyunTipi, child: _govde(context, ref, state))),
      ),
    );
  }

  Future<void> _pesEt(BuildContext context, WidgetRef ref, Top10State state) async {
    final onay = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(ceviri('game.give_up_title')),
        content: Text(ceviri('top10.give_up_body', {'score': state.skor, 'total': top10Boyu})),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            style: TextButton.styleFrom(foregroundColor: Renkler.metinIkincil),
            child: Text(ceviri('common.cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Renkler.hata),
            child: Text(ceviri('game.give_up')),
          ),
        ],
      ),
    );
    if (onay != true) return;

    final hata = await ref.read(top10Provider(_acilis).notifier).pesEt();
    if (hata != null && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(hata)));
    }
  }

  Widget _govde(BuildContext context, WidgetRef ref, Top10State state) {
    switch (state.durum) {
      case Top10Durumu.yukleniyor:
        return const Center(child: CircularProgressIndicator());
      case Top10Durumu.hata:
        return OyunMesajKarti(
          ikon: Icons.wifi_off_rounded,
          baslik: ceviri('common.connection_problem'),
          aciklama: state.hataMesaji ?? ceviri('common.please_try_later'),
          onTekrarDene: () => ref.invalidate(top10Provider(_acilis)),
        );
      case Top10Durumu.oyunYok:
        return OyunMesajKarti(
          ikon: Icons.schedule_rounded,
          baslik: ceviri('top10.not_ready'),
          aciklama: ceviri('common.try_later'),
        );
      case Top10Durumu.oynaniyor:
        return _oyun(context, ref, state);
      case Top10Durumu.bitti:
        return _bitis(context, state);
    }
  }

  Widget _oyun(BuildContext context, WidgetRef ref, Top10State state) {
    final notifier = ref.read(top10Provider(_acilis).notifier);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        _Baslik(soru: state.soru!),
        const SizedBox(height: 14),
        Row(
          children: [
            TebesirCentikleri(toplam: top10Boyu, biten: state.skor),
            const Spacer(),
            Text('${state.skor}/$top10Boyu', style: Yazi.tebesir(16)),
          ],
        ),
        const SizedBox(height: 16),
        Top10Listesi(state: state),
        // Canlar listeyle yazma alanının arasında; yazma alanı listenin altında. Cansız oyunda kalp yerine mod yazar.
        const SizedBox(height: 14),
        if (state.cansiz)
          Center(
            child: Text(
              Yazi.buyuk(ceviri('top10.no_lives_badge')),
              style: Yazi.etiket(renk: Renkler.metinSoluk),
            ),
          )
        else
          Top10Canlari(kalan: state.kalanCan),
        const SizedBox(height: 6),
        OyuncuArama(
          // Cevap tipi değişince (başka gün) alan sıfırdan kurulsun: önbellekteki oyuncu sonuçları hoca aramasına karışmasın
          key: ValueKey(state.soru!.cevapTipi),
          renk: Renkler.top10,
          gonderiliyor: state.gonderiliyor,
          ara: notifier.ara,
          gonder: (oyuncu) => _tahminEt(ref, oyuncu),
          kullanilanlar: state.denenenler,
          kullanildiEtiketi: ceviri('top10.tried'),
          ipucuMetni: state.soru!.cevapTipi.aramaIpucu,
          gorsel: oneriGorseli(state.soru!.cevapTipi),
        ),
        const SizedBox(height: 12),
        _SonTahmin(sonuc: state.sonTahmin, cansiz: state.cansiz, soru: state.soru!),
      ],
    );
  }

  // Tahmini gönderir: daha önce denenmiş oyuncu sayılmaz, alan sessizce temizlenir
  Future<TahminSonucu> _tahminEt(WidgetRef ref, OyuncuOneri oyuncu) async {
    final hata = await ref.read(top10Provider(_acilis).notifier).tahminEt(oyuncu);
    if (hata != null) throw TahminHatasi(hata);

    return switch (ref.read(top10Provider(_acilis)).sonTahmin) {
      Top10TahminSonucu(tekrar: true) || null => TahminSonucu.notr,
      Top10TahminSonucu(dogru: true) => TahminSonucu.dogru,
      _ => TahminSonucu.yanlis,
    };
  }

  Widget _bitis(BuildContext context, Top10State state) {
    final tam = state.skor == top10Boyu;
    final soru = state.soru!;
    // Sıralama + oyuncu listesinde skor bulunan oyuncu sayısıdır; diğerlerinde dolan satır sayısı (055)
    final skorEtiketi = !soru.son10 && soru.cevapTipi == Top10CevapTipi.oyuncu ? ceviri('result.unit_players') : ceviri('result.unit_rows');

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        const SizedBox(height: 8),
        Text(
          Yazi.buyuk(bitisBasligi(state.skor, top10Boyu)),
          textAlign: TextAlign.center,
          style: Yazi.baslik(34, kalinlik: FontWeight.w900),
        ),
        const SizedBox(height: 10),
        // Dar ekranda büyük skor yazısı sığmazsa küçülür
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              TebesirKutlamasi(
                kutla: _kutla,
                toz: _kutla && TebesirKutlamasi.iyiSonuc(state.skor, top10Boyu),
                child: Text('${state.skor}/$top10Boyu', style: Yazi.tebesir(52, renk: Renkler.vurgu)),
              ),
              const SizedBox(width: 8),
              Text(skorEtiketi, style: Yazi.tebesir(18, renk: Renkler.metinIkincil, kalinlik: FontWeight.w400)),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          tam
              ? ceviri('top10.new_list')
              : [if (state.canBitti) ceviri('top10.out_of_lives'), ceviri('top10.missed_in_red', {'nouns': soru.cevapTipi.cogul})].join(' '),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Renkler.metinSoluk, fontSize: 14),
        ),
        const SizedBox(height: 16),
        PuanKarti(oyunTipi: oyunTipi),
        GunlukKiyasi(oyunId: state.oyunId, oyun: 'top10', skor: state.skor),
        SeriKorumaNotu(oyunTipi: oyunTipi),
        const SizedBox(height: 20),
        _Baslik(soru: state.soru!),
        const SizedBox(height: 14),
        Top10Listesi(state: state),
        const SizedBox(height: 28),
        PaylasDugmesi(
          oyun: 'top10',
          oyunTipi: oyunTipi,
          metin: (seri, puan) => top10Paylasimi(
            bulunanSiralar: state.bulunanlar.keys.toSet(),
            kalanCan: state.kalanCan,
            toplamCan: top10Can,
            cansiz: state.cansiz,
            seri: seri,
            puan: puan,
          ),
          kart: (seri, puan) => top10Karti(
            bulunanSiralar: state.bulunanlar.keys.toSet(),
            kalanCan: state.kalanCan,
            toplamCan: top10Can,
            cansiz: state.cansiz,
            tarih: oyunGunu(null),
            seri: seri,
            puan: puan,
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          child: Text(ceviri('common.back_to_menu')),
        ),
        if (state.oyunId case final oyunId?) ...[
          const SizedBox(height: 8),
          // Hoca ve kulüp listelerinde oyuncu aranmaz, eksik ya da yanlış olan yazılır
          CevapBildirDugmesi(
            oyunId: oyunId,
            metin: ceviri('top10.report_list'),
            oyuncuAranir: soru.cevapTipi == Top10CevapTipi.oyuncu,
          ),
        ],
      ],
    );
  }
}

// Listenin başlığı ve verinin dönemi
class _Baslik extends StatelessWidget {
  final Top10Sorusu soru;

  const _Baslik({required this.soru});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(soru.baslik, style: Yazi.baslik(22, kalinlik: FontWeight.w800).copyWith(height: 1.2)),
        if (soru.altBaslik != null) ...[
          const SizedBox(height: 4),
          Text(soru.altBaslik!, style: const TextStyle(color: Renkler.metinSoluk, fontSize: 12.5)),
        ],
      ],
    );
  }
}

// Kalan canlar: dolu kırmızı kalpler, giden can boş kalp. Can gidince kalp kısa bir an küçülüp boşalır.
class Top10Canlari extends StatelessWidget {
  final int kalan;

  const Top10Canlari({super.key, required this.kalan});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: ceviri('top10.lives_left_semantics', {'count': kalan}),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < top10Can; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                transitionBuilder: (child, animasyon) => ScaleTransition(scale: animasyon, child: child),
                child: Icon(
                  i < kalan ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  key: ValueKey(i < kalan),
                  color: i < kalan ? Renkler.can : Renkler.can.withValues(alpha: 0.4),
                  size: 30,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// Cevap tipine göre önerilerin görseli: oyuncuda portre, hocada yuvarlak fotoğraf (yoksa baş harfler), kulüpte logo
OneriGorseli oneriGorseli(Top10CevapTipi tip) => switch (tip) {
      Top10CevapTipi.oyuncu => OneriGorseli.portre,
      Top10CevapTipi.teknikDirektor => OneriGorseli.yuvarlak,
      Top10CevapTipi.kulup => OneriGorseli.logo,
    };

// "1., 4. ve 7."
String _siraMetni(List<int> siralar) {
  final metinler = [for (final s in siralar) ceviri('top10.rank_item', {'rank': s})];
  if (metinler.length < 2) return metinler.join();
  return ceviri('format.list_and', {'items': metinler.sublist(0, metinler.length - 1).join(', '), 'last': metinler.last});
}

// Son tahminin sonucu: "Doğru · Arda Güler → 3. sıra". Son 10'da bir tahmin birden çok satırı doldurursa
// "3 satır! · Lewandowski → 1., 4. ve 7. sıra".
class _SonTahmin extends StatelessWidget {
  final Top10TahminSonucu? sonuc;
  final bool cansiz;
  final Top10Sorusu soru;

  const _SonTahmin({required this.sonuc, required this.cansiz, required this.soru});

  @override
  Widget build(BuildContext context) {
    final s = sonuc;
    final ad = soru.cevapTipi.ad;
    if (s == null) {
      final canMetni = cansiz ? ceviri('top10.no_lives_hint') : ceviri('top10.lives_hint', {'noun': ad});
      final ipucu = soru.son10
          ? ceviri('top10.hint_last10', {'noun': ad})
          : soru.cevapTipi == Top10CevapTipi.oyuncu
              ? ceviri('top10.hint_players')
              : ceviri('top10.hint_others', {'nouns': soru.cevapTipi.cogul, 'noun': ad});
      return Text(
        '$ipucu $canMetni',
        style: const TextStyle(color: Renkler.metinSoluk, fontSize: 13, height: 1.4),
      );
    }

    final (ikon, renk, baslik, ayrinti) = switch (s) {
      Top10TahminSonucu(tekrar: true) => (Icons.info_rounded, Renkler.orta, ceviri('top10.already_tried'), ceviri('top10.already_tried_body', {'name': s.oyuncuIsim})),
      Top10TahminSonucu(dogru: true, siralar: final siralar) when siralar.length > 1 => (
          Icons.check_circle_rounded,
          Renkler.basari,
          ceviri('top10.rows_filled', {'count': siralar.length}),
          ceviri('top10.filled_ranks', {'name': s.oyuncuIsim, 'ranks': _siraMetni(siralar)}),
        ),
      Top10TahminSonucu(dogru: true, sira: final sira?) => (Icons.check_circle_rounded, Renkler.basari, ceviri('game.correct'), ceviri('top10.filled_rank', {'name': s.oyuncuIsim, 'rank': sira})),
      _ => (
          Icons.cancel_rounded,
          Renkler.hata,
          ceviri('top10.not_in_list'),
          cansiz
              ? ceviri('top10.not_in_list_body', {'name': s.oyuncuIsim})
              : ceviri('top10.not_in_list_life_lost', {'name': s.oyuncuIsim}),
        ),
    };

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: Row(
        key: ValueKey(s),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(ikon, color: renk, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: baslik, style: TextStyle(color: renk, fontWeight: FontWeight.w700)),
                TextSpan(text: '  ·  $ayrinti', style: const TextStyle(color: Renkler.metinIkincil)),
              ]),
              style: const TextStyle(fontSize: 14, height: 1.3),
            ),
          ),
        ],
      ),
    );
  }
}

// 1'den 10'a satırlar: sıra, son 10'da sezon ya da yıl aralığı, bayrak, varsa değer ipucu ve (bulunduysa ya da oyun
// bittiyse) cevap
class Top10Listesi extends StatelessWidget {
  final Top10State state;

  const Top10Listesi({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final bitti = state.durum == Top10Durumu.bitti;
    final soru = state.soru!;
    final son = state.sonTahmin;
    return Column(
      children: [
        for (final satir in soru.satirlar) ...[
          _Satir(
            satir: satir,
            soru: soru,
            oyuncu: state.bulunanlar[satir.sira] ?? (bitti ? state.cevaplar[satir.sira] : null),
            bulundu: state.bulunanlar.containsKey(satir.sira),
            // Son doğru tahminin doldurduğu bütün satırlar aynı anda parlar
            yeni: !bitti && son != null && son.dogru && son.siralar.contains(satir.sira),
          ),
          const SizedBox(height: 6),
        ],
      ],
    );
  }
}

class _Satir extends StatelessWidget {
  final Top10Satiri satir;
  final Top10Sorusu soru;
  final Top10Oyuncusu? oyuncu; // Bulunan cevap ya da oyun bitince açılan cevap
  final bool bulundu; // false ve oyuncu doluysa: kullanıcının bulamadığı, oyun bitince açılan cevap
  final bool yeni; // Son doğru tahminle dolan satır: kısa bir an sarı parlar

  const _Satir({required this.satir, required this.soru, this.oyuncu, required this.bulundu, this.yeni = false});

  // Cevabın görseli: oyuncuda portre, hocada yuvarlak fotoğraf ya da baş harf yuvarlağı, kulüpte logo
  Widget _gorsel(Top10Oyuncusu o) => switch (soru.cevapTipi) {
        Top10CevapTipi.oyuncu => OyuncuFotografi(isim: o.isim, fotoUrl: o.fotoUrl, boyut: 28),
        Top10CevapTipi.teknikDirektor => OyuncuFotografi.yuvarlak(isim: o.isim, fotoUrl: o.fotoUrl, boyut: 30),
        Top10CevapTipi.kulup => KulupLogosu(logoUrl: o.fotoUrl, boyut: 30),
      };

  @override
  Widget build(BuildContext context) {
    final o = oyuncu;
    final renk = o == null ? Renkler.kenar : (bulundu ? Renkler.basari : Renkler.hata);
    // Son 10'da satırın sezonu ya da yıl aralığı solda; değer ipucunun içindedir, sağda ayrıca yazılmaz
    final ipucu = soru.son10 ? satir.ipucu : null;
    final deger = ipucu != null ? null : (o?.deger ?? satir.deger);
    // Hoca ve kulüp listelerinde bayrak yoktur; sıralama listelerinde bayrak her zaman yer tutar (eski görünüm)
    final bayrakVar = satir.bayrakUrl != null || !soru.son10 && soru.cevapTipi == Top10CevapTipi.oyuncu;

    return TweenAnimationBuilder<double>(
      key: ValueKey((o?.isim, yeni)),
      tween: Tween(begin: yeni ? 1 : 0, end: 0),
      duration: const Duration(milliseconds: 1400),
      curve: Curves.easeInCubic,
      builder: (context, parlama, child) => Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: o == null ? null : Color.lerp(renk.withValues(alpha: 0.10), Renkler.vurgu.withValues(alpha: 0.2), parlama),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Color.lerp(renk.withValues(alpha: o == null ? 1 : 0.6), Renkler.vurgu, parlama)!, width: 1.4),
        ),
        child: child,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 30,
            child: Text('${satir.sira}', style: Yazi.tebesir(20, renk: o == null ? Renkler.metinSoluk : renk)),
          ),
          if (ipucu != null) ...[
            SizedBox(
              width: 74,
              child: Text(
                ipucu,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Yazi.tebesir(13.5, renk: Renkler.metinIkincil, kalinlik: FontWeight.w400).copyWith(height: 1.1),
              ),
            ),
            const SizedBox(width: 6),
          ],
          if (bayrakVar) ...[
            KulupLogosu(logoUrl: satir.bayrakUrl, boyut: 30, yedekIkon: Icons.flag_rounded),
            const SizedBox(width: 10),
          ],
          if (o != null) ...[
            _gorsel(o),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                o.isim,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: bulundu ? Renkler.metin : Renkler.metinIkincil,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (yeni) const TebesirTiki(boyut: 24),
            if (deger != null) ...[
              const SizedBox(width: 8),
              Text(deger, style: Yazi.tebesir(15, renk: Renkler.metinIkincil, kalinlik: FontWeight.w400)),
            ],
          ] else ...[
            const Spacer(),
            // Değer ipucu: oyuncu bulunmadan da görünür (sadece değeri sayı olan sorularda)
            if (deger != null)
              Text(deger, style: Yazi.tebesir(15, renk: Renkler.metinIkincil, kalinlik: FontWeight.w400)),
          ],
        ],
      ),
    );
  }
}
