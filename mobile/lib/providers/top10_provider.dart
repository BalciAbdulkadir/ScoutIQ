import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../dil/dil.dart';
import '../models/devam_teklifi.dart';
import '../models/oyun_paketi.dart';
import '../models/oyuncu_oneri.dart';
import '../models/top10.dart';
import '../services/gunluk_oyun.dart';
import '../services/analitik.dart';
import '../services/hata_kaydi.dart';
import 'devam_teklifi_provider.dart';
import 'puan_provider.dart';
import '../services/oyun_sonu.dart';
import '../services/oyun_deposu.dart';

enum Top10Durumu { yukleniyor, oynaniyor, bitti, oyunYok, hata }

// Ekranın açılış isteği. cansiz: oyun yeni açılacaksa cansız (puansız) açılsın (045_top10_cansiz.sql). Bugün açılmış
// oyunda yok sayılır: oyunun modu sunucudan gelir (Top10State.cansiz).
class Top10Acilis {
  final String oyunTipi;
  final bool cansiz;

  const Top10Acilis({this.oyunTipi = 'top10', this.cansiz = false});

  @override
  bool operator ==(Object other) => other is Top10Acilis && other.oyunTipi == oyunTipi && other.cansiz == cansiz;

  @override
  int get hashCode => Object.hash(oyunTipi, cansiz);
}

class Top10State {
  final Top10Durumu durum;
  final Top10Sorusu? soru;
  final String? oyunId;
  final Map<int, Top10Oyuncusu> bulunanlar; // Dolan satırlar: sıra (1-10) -> cevap. Son 10'da bir cevap birden çok satırda.
  final Set<String> denenenler; // Doğru ya da yanlış denenmiş cevap isimleri
  final int yanlisSayisi; // Listede olmayan oyuncu tahminleri; her biri bir can götürür
  final bool gonderiliyor; // Tahmin ya da pes etme sunucuda işlenirken ikinci isteği engeller
  final String? hataMesaji; // durum 'hata' iken gösterilir
  final Top10TahminSonucu? sonTahmin; // Arama kutusunun altında gösterilen son tahminin sonucu
  final Map<int, Top10Oyuncusu> cevaplar; // Oyun bitince bütün liste (bulunamayanlar dahil)
  final bool cansiz; // Cansız (puansız) oyun: yanlış tahmin can götürmez, oyun canla bitmez (045)
  final bool ekCan; // Reklamla bir can daha alındı (070)

  const Top10State({
    this.durum = Top10Durumu.yukleniyor,
    this.soru,
    this.oyunId,
    this.bulunanlar = const {},
    this.denenenler = const {},
    this.yanlisSayisi = 0,
    this.gonderiliyor = false,
    this.hataMesaji,
    this.sonTahmin,
    this.cevaplar = const {},
    this.cansiz = false,
    this.ekCan = false,
  });

  // Her dolan satır 1 puan (055: son 10'da bir doğru tahmin birden fazla satırı doldurabilir)
  int get skor => bulunanlar.length;

  int get toplamCan => top10Can + (ekCan ? 1 : 0);

  // Cansız oyunda kullanılmaz
  int get kalanCan => (toplamCan - yanlisSayisi).clamp(0, top10Can);

  bool get canBitti => !cansiz && kalanCan == 0;

  Top10State copyWith({
    Top10Durumu? durum,
    Top10Sorusu? soru,
    String? oyunId,
    Map<int, Top10Oyuncusu>? bulunanlar,
    Set<String>? denenenler,
    int? yanlisSayisi,
    bool? gonderiliyor,
    String? hataMesaji,
    Top10TahminSonucu? sonTahmin,
    Map<int, Top10Oyuncusu>? cevaplar,
    bool? cansiz,
    bool? ekCan,
  }) {
    return Top10State(
      durum: durum ?? this.durum,
      soru: soru ?? this.soru,
      oyunId: oyunId ?? this.oyunId,
      bulunanlar: bulunanlar ?? this.bulunanlar,
      denenenler: denenenler ?? this.denenenler,
      yanlisSayisi: yanlisSayisi ?? this.yanlisSayisi,
      gonderiliyor: gonderiliyor ?? this.gonderiliyor,
      hataMesaji: hataMesaji ?? this.hataMesaji,
      sonTahmin: sonTahmin ?? this.sonTahmin,
      cevaplar: cevaplar ?? this.cevaplar,
      cansiz: cansiz ?? this.cansiz,
      ekCan: ekCan ?? this.ekCan,
    );
  }
}

// Top 10 oyunu. Tahminler sunucuda tutulur: yarıda bırakılan oyun tekrar açılınca kaldığı yerden devam eder.
// Süre yoktur. 3 can vardır: listede olmayan oyuncuyu tahmin etmek bir can götürür.
// Oyun 10 oyuncu bulununca, canlar bitince ya da pes edilince biter. Canlar sunucuda, yanlış tahminlerden hesaplanır.
// Cansız oyunda (045) can yoktur ve puan yazılmaz: oyun 10 oyuncu bulununca ya da pes edilince biter.
// Canlar bitince, ödüllü reklam hazırsa oyun bitmeden önce bir kez ek can teklif edilir (070).
class Top10Notifier extends Notifier<Top10State> {
  final Top10Acilis acilis;

  Top10Notifier(this.acilis);

  String get oyunTipi => acilis.oyunTipi;

  late OyunDeposu _depo;

  // Ödüllü reklamla devam (070)
  DevamTeklifiNotifier get _devam => ref.read(devamTeklifiProvider(acilis.oyunTipi).notifier);

  // Açılışta ya da hamlede gelen beklenmeyen hata Crashlytics'e gider (services/hata_kaydi.dart); kullanıcıya
  // gösterilen mesaj değişmez. build'de alınır: hata geldiğinde ekran kapanmış olabilir.
  late HataKaydi _hatalar;

  void _hataKaydet(Object hata, StackTrace iz, OyunIslemi islem) =>
      _hatalar.oyunHatasi(hata, iz, islem: islem, oyunTipi: oyunTipi, sure: null);

  // Analitik olaylar (services/analitik.dart): başladı, bitti, yarıda bırakıldı
  late OyunOlaylari _olaylar;
  bool _oynaniyor = false;
  bool _pesEdildi = false;

  void _olaylariDinle() {
    _olaylar = OyunOlaylari(ref.read(analitikProvider), oyunTipi);
    // Puan bitiş ekranıyla paylaşılır; ekran açık kaldıkça canlı tutulur
    final puan = oyunPuaniProvider(_olaylar.gunlukOyunTipi);
    ref.listen(puan, (_, _) {});
    ref.listen(devamTeklifiProvider(acilis.oyunTipi), (_, _) {});
    listenSelf((onceki, simdiki) {
      _oynaniyor = simdiki.durum == Top10Durumu.oynaniyor;
      // Oynanırken bitti (bitmiş oyunu açmak sayılmaz)
      if (onceki != null && onceki.durum == Top10Durumu.oynaniyor && simdiki.durum == Top10Durumu.bitti) {
        final sebep = _pesEdildi ? BitisSebebi.pes : simdiki.canBitti ? BitisSebebi.canBitti : BitisSebebi.tamamlandi;
        // oyun_bitti puan sunucudan okununca gider (puansız oyunda puan parametresi yok)
        ref.read(puan.notifier).yukle().then((p) => _olaylar.bitti(skor: simdiki.skor, sebep: sebep, puan: p?.puan));
        ref.read(oyunSonuProvider).oyunBitti(gunlukOyunTipi: _olaylar.gunlukOyunTipi, skor: simdiki.skor);
      }
      // Bitmiş oyun açıldıysa da puanı gösterilir
      if (simdiki.durum == Top10Durumu.bitti && onceki?.durum != Top10Durumu.bitti) {
        ref.read(puan.notifier).yukle();
      }
    });
    ref.onDispose(() {
      if (_oynaniyor) _olaylar.yaridaBirakildi();
    });
  }

  @override
  Top10State build() {
    _depo = ref.read(oyunDeposuProvider);
    _hatalar = ref.read(hataKaydiProvider);
    // Veriyi build bittikten sonra yüklüyoruz: build'in döndürdüğü başlangıç durumu sonucun üzerine yazmasın
    _olaylariDinle();
    Future.microtask(_yukle);
    return const Top10State();
  }

  Future<void> _yukle() async {
    try {
      if (_depo.kullaniciId == null) {
        state = state.copyWith(durum: Top10Durumu.hata, hataMesaji: oturumYokMesaji);
        return;
      }

      // Soru ve kayıt tek çağrıyla açılır (040_oyun_ac.sql). Top 10 süresizdir. Kayıt varsa (devam eden ya da bitmiş)
      // liste tahminlerden kurulur; canlı ya da cansız olduğu kayıttan gelir (045).
      final paket = await _depo.oyunAc(oyunTipi, cansiz: acilis.cansiz);
      final soru = Top10Sorusu.oku(paket.soruVerisi);
      if (!ref.mounted) return;
      if (paket.durum == OyunPaketiDurumu.yok || paket.oyunId == null || soru == null) {
        state = state.copyWith(durum: Top10Durumu.oyunYok);
        return;
      }
      final oyunId = paket.oyunId!;
      if (paket.yeni) _olaylar.basladi();
      if (paket.odulAlindi) _devam.odulluIzlendi = true;

      final tahminler = await _depo.top10Tahminleri(oyunId);
      if (!ref.mounted) return;
      // Tahminin sira'sı doldurduğu ilk satırdır, null ise yanlış tahmin (055)
      final yanlisSayisi = tahminler.where((t) => t.sira == null).length;

      // Dolan satırlar (ve oyun bittiyse bütün liste) sunucudan gelir. Son 10'da bir tahmin birden çok satırı doldurur:
      // hangi satırların dolduğunu top10_cevaplar'ın bulundu alanı söyler. Alanı göndermeyen eski sunucuda tahminlerin
      // sırası kullanılır (orada bir tahmin tek satır doldurur).
      // Ek can teklifi sürüyorsa oyun açıktır (070)
      final canBitti =
          !paket.cansiz && paket.teklif == null && yanlisSayisi >= top10Can + (paket.odulAlindi ? 1 : 0);
      final cevaplar = tahminler.any((t) => t.sira != null) || paket.bitti || canBitti
          ? await _depo.top10Cevaplar(oyunId)
          : <int, Top10Oyuncusu>{};
      if (!ref.mounted) return;
      final bulunanSiralar = cevaplar.values.any((c) => c.bulundu != null)
          ? {for (final e in cevaplar.entries) if (e.value.bulundu == true) e.key}
          : {for (final t in tahminler) ?t.sira};
      final bitti = paket.bitti || bulunanSiralar.length >= top10Boyu || canBitti;

      state = state.copyWith(
        durum: bitti ? Top10Durumu.bitti : Top10Durumu.oynaniyor,
        soru: soru,
        oyunId: oyunId,
        bulunanlar: {
          for (final sira in bulunanSiralar)
            if (cevaplar[sira] != null) sira: cevaplar[sira]!,
        },
        denenenler: {for (final t in tahminler) t.oyuncuIsim},
        yanlisSayisi: yanlisSayisi,
        cevaplar: bitti ? cevaplar : const {},
        cansiz: paket.cansiz,
        ekCan: paket.odulAlindi,
        gonderiliyor: !bitti && paket.teklif != null,
      );
      if (bitti) return;
      if (paket.teklif case final teklif?) {
        unawaited(_devam.bekle(teklif).then(_teklifSonrasi));
      } else if (!paket.cansiz && !paket.odulAlindi) {
        unawaited(_devam.hazirla());
      }
    } catch (e, iz) {
      _hataKaydet(e, iz, OyunIslemi.acilis);
      if (!ref.mounted) return;
      state = state.copyWith(durum: Top10Durumu.hata, hataMesaji: yuklemeHataMesaji);
    }
  }

  // Listenin cevap tipine göre oyuncu, teknik direktör ya da kulüp arar (055)
  Future<List<OyuncuOneri>> ara(String metin) =>
      _depo.top10Ara(state.soru?.cevapTipi ?? Top10CevapTipi.oyuncu, metin);

  // Seçilen cevabı sunucuya gönderir. Hata olursa mesajını döndürür, başarılıysa null.
  Future<String?> tahminEt(OyuncuOneri oyuncu) async {
    if (state.durum != Top10Durumu.oynaniyor || state.gonderiliyor) return null;
    state = state.copyWith(gonderiliyor: true);

    Top10TahminSonucu sonuc;
    try {
      sonuc = await _depo.top10Tahmin(
        oyunId: state.oyunId!,
        cevapTipi: state.soru?.cevapTipi ?? Top10CevapTipi.oyuncu,
        cevapId: oyuncu.id,
        reklamHazir: _devam.reklamHazir,
      );
    } catch (e, iz) {
      _hataKaydet(e, iz, OyunIslemi.hamle);
      if (!ref.mounted) return null;
      state = state.copyWith(gonderiliyor: false);
      return gonderimHataMesaji;
    }
    if (!ref.mounted) return null;

    // Doğru tahmin cevabın dolmamış bütün satırlarını doldurur
    final bulunanlar = {...state.bulunanlar};
    if (sonuc.dogru) {
      for (final sira in sonuc.siralar) {
        bulunanlar[sira] = Top10Oyuncusu(
          isim: sonuc.oyuncuIsim,
          fotoUrl: sonuc.fotoUrl ?? oyuncu.fotoUrl,
          deger: sonuc.degerler[sira],
          bulundu: true,
        );
      }
    }

    // Kalan can sunucudan gelir; göndermeyen eski sunucuda ve cansız oyunda yanlış tahmin burada sayılır
    final yanlisSayisi = sonuc.kalanCan != null
        ? state.toplamCan - sonuc.kalanCan!
        : state.yanlisSayisi + (!sonuc.dogru && !sonuc.tekrar ? 1 : 0);

    state = state.copyWith(
      durum: sonuc.bitti ? Top10Durumu.bitti : Top10Durumu.oynaniyor,
      bulunanlar: bulunanlar,
      denenenler: {...state.denenenler, sonuc.oyuncuIsim},
      yanlisSayisi: yanlisSayisi,
      sonTahmin: sonuc,
      gonderiliyor: sonuc.teklif != null,
    );

    if (sonuc.teklif case final teklif?) unawaited(_devam.bekle(teklif).then(_teklifSonrasi));
    if (sonuc.bitti) await _cevaplariYukle();
    return null;
  }

  // Ek can geldiyse (070) oyun sürer, gelmediyse canlar bittiği için biter
  Future<void> _teklifSonrasi(Odul? odul) async {
    if (!ref.mounted) return;
    if (odul != null) {
      state = state.copyWith(ekCan: true, gonderiliyor: false);
      return;
    }

    try {
      await _depo.top10PesEt(state.oyunId!);
    } catch (_) {
      // Bağlantı yoksa oyun yine kapalı gösterilir; teklif kapanınca sunucu kaydı kendisi bitirir
    }
    if (!ref.mounted) return;

    state = state.copyWith(durum: Top10Durumu.bitti, gonderiliyor: false);
    await _cevaplariYukle();
  }

  // Oyunu o anki skorla bitirir
  Future<String?> pesEt() async {
    if (state.durum != Top10Durumu.oynaniyor || state.gonderiliyor) return null;
    state = state.copyWith(gonderiliyor: true);
    _pesEdildi = true;

    try {
      await _depo.top10PesEt(state.oyunId!);
    } catch (e, iz) {
      _hataKaydet(e, iz, OyunIslemi.pes);
      if (!ref.mounted) return null;
      state = state.copyWith(gonderiliyor: false);
      return ceviri('common.connection_retry');
    }
    if (!ref.mounted) return null;

    state = state.copyWith(durum: Top10Durumu.bitti, gonderiliyor: false);
    await _cevaplariYukle();
    return null;
  }

  // Bütün liste oyun bitince açılır. Gelmezse bulunamayan satırlar boş kalır, hata kullanıcıya yansıtılmaz.
  Future<void> _cevaplariYukle() async {
    try {
      final cevaplar = await _depo.top10Cevaplar(state.oyunId!);
      if (!ref.mounted) return;
      state = state.copyWith(cevaplar: cevaplar);
    } catch (_) {}
  }
}

final top10Provider = NotifierProvider.autoDispose.family<Top10Notifier, Top10State, Top10Acilis>(Top10Notifier.new);
