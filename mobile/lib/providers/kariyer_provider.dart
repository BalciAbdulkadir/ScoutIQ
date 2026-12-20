import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../dil/dil.dart';
import '../models/devam_teklifi.dart';
import '../models/kariyer.dart';
import '../models/oyuncu_oneri.dart';
import '../services/analitik.dart';
import '../services/gunluk_oyun.dart';
import '../services/hata_kaydi.dart';
import '../services/oyun_deposu.dart';
import '../services/oyun_sonu.dart';
import 'devam_teklifi_provider.dart';
import 'puan_provider.dart';

class KariyerState {
  final String status; // 'loading', 'playing', 'completed', 'already_played', 'no_game', 'error'
  final List<KariyerSorusu> sorular; // Gelen sorular: cevaplananlar + sıradaki; oyun bitince hepsi (cevaplarıyla)
  final int soruSayisi;
  final int mevcutSoru;
  final int skor; // Sunucudaki skor: doğru × 2
  final List<KariyerSonucu> sonuclar; // Cevaplanan sorular, sırayla
  final KariyerIpucu ipucu; // Sıradaki soruda açılmış ipuçları
  // Cevaptan sonra 1,5 sn gösterilen sonuç (doğru futbolcunun adı ve fotoğrafı); null: soru bekleniyor
  final KariyerSonucu? geriBildirim;
  final String? oyunId;
  final String? tarih;
  final bool gonderiliyor; // Cevap ya da ipucu sunucuda; geri bildirim sürerken de kilitli
  final String? hataMesaji;
  final DateTime? bitisZamani; // Süreli oyunda sürenin dolacağı an; süresizse null
  final bool sureDoldu;

  const KariyerState({
    this.status = 'loading',
    this.sorular = const [],
    this.soruSayisi = 5,
    this.mevcutSoru = 0,
    this.skor = 0,
    this.sonuclar = const [],
    this.ipucu = KariyerIpucu.yok,
    this.geriBildirim,
    this.oyunId,
    this.tarih,
    this.gonderiliyor = false,
    this.hataMesaji,
    this.bitisZamani,
    this.sureDoldu = false,
  });

  KariyerSorusu? get soru => mevcutSoru < sorular.length ? sorular[mevcutSoru] : null;

  int get dogruSayisi => sonuclar.where((s) => s.dogru).length;

  KariyerState copyWith({
    String? status,
    List<KariyerSorusu>? sorular,
    int? soruSayisi,
    int? mevcutSoru,
    int? skor,
    List<KariyerSonucu>? sonuclar,
    KariyerIpucu? ipucu,
    KariyerSonucu? Function()? geriBildirim,
    String? oyunId,
    String? tarih,
    bool? gonderiliyor,
    String? hataMesaji,
    DateTime? bitisZamani,
    bool? sureDoldu,
  }) {
    return KariyerState(
      status: status ?? this.status,
      sorular: sorular ?? this.sorular,
      soruSayisi: soruSayisi ?? this.soruSayisi,
      mevcutSoru: mevcutSoru ?? this.mevcutSoru,
      skor: skor ?? this.skor,
      sonuclar: sonuclar ?? this.sonuclar,
      ipucu: ipucu ?? this.ipucu,
      geriBildirim: geriBildirim == null ? this.geriBildirim : geriBildirim(),
      oyunId: oyunId ?? this.oyunId,
      tarih: tarih ?? this.tarih,
      gonderiliyor: gonderiliyor ?? this.gonderiliyor,
      hataMesaji: hataMesaji ?? this.hataMesaji,
      bitisZamani: bitisZamani ?? this.bitisZamani,
      sureDoldu: sureDoldu ?? this.sureDoldu,
    );
  }
}

// FL Kariyer oyunu (067). Her zorluk ayrı bir günlük oyundur: kariyer_kolay, kariyer_orta ya da kariyer_zor.
// Akış Kesişim'le aynıdır (game_provider.dart): sorular tek tek gelir, cevap ve skor sunucuda yazılır, süre bütün
// oyun içindir ve sunucuda işler. Farkı: tahminden önce iki ipucu açılabilir (kariyer_ipucu), "Bilmiyorum" yanlış
// cevaptır ve her cevaptan sonra doğru futbolcu 1,5 sn gösterilir.
class KariyerNotifier extends Notifier<KariyerState> {
  final GunlukOyunSecimi secim;

  KariyerNotifier(this.secim);

  // Cevaptan sonra doğru futbolcunun gösterildiği süre
  static Duration geriBildirimSuresi = const Duration(milliseconds: 1500);

  int? get sure => secim.sure;

  late OyunDeposu _depo;

  // Ödüllü reklamla devam (070)
  DevamTeklifiNotifier get _devam => ref.read(devamTeklifiProvider(secim.oyunTipi).notifier);
  late HataKaydi _hatalar;
  late OyunOlaylari _olaylar;
  bool _oynaniyor = false;

  void _hataKaydet(Object hata, StackTrace iz, OyunIslemi islem) =>
      _hatalar.oyunHatasi(hata, iz, islem: islem, oyunTipi: secim.oyunTipi, sure: secim.sure);

  void _olaylariDinle() {
    _olaylar = OyunOlaylari(ref.read(analitikProvider), secim.oyunTipi);
    final puan = oyunPuaniProvider(_olaylar.gunlukOyunTipi);
    ref.listen(puan, (_, _) {});
    ref.listen(devamTeklifiProvider(secim.oyunTipi), (_, _) {});
    listenSelf((onceki, simdiki) {
      _oynaniyor = simdiki.status == 'playing';
      if (onceki != null && onceki.status == 'playing' && simdiki.status == 'completed') {
        final sebep = simdiki.sureDoldu ? BitisSebebi.sureDoldu : BitisSebebi.tamamlandi;
        ref.read(puan.notifier).yukle().then((p) => _olaylar.bitti(skor: simdiki.skor, sebep: sebep, puan: p?.puan));
        ref.read(oyunSonuProvider).oyunBitti(gunlukOyunTipi: _olaylar.gunlukOyunTipi, skor: simdiki.skor);
      }
      const bitmis = {'completed', 'already_played'};
      if (bitmis.contains(simdiki.status) && !bitmis.contains(onceki?.status)) {
        ref.read(puan.notifier).yukle();
      }
    });
    ref.onDispose(() {
      if (_oynaniyor) _olaylar.yaridaBirakildi();
    });
  }

  @override
  KariyerState build() {
    _depo = ref.read(oyunDeposuProvider);
    _hatalar = ref.read(hataKaydiProvider);
    _olaylariDinle();
    Future.microtask(_ac);
    return const KariyerState();
  }

  static List<KariyerSonucu> _sonuclar(List<Map<String, dynamic>> ilerleme) =>
      ilerleme.map(KariyerSonucu.fromJson).toList();

  Future<void> _ac() async {
    try {
      final acilis = await gunlukOyunuAc(_depo, secim.oyunTipi, sure: sure);
      if (!ref.mounted) return;

      state = switch (acilis) {
        Oynanabilir(
          :final oyunId,
          :final sorular,
          :final soruSayisi,
          :final tarih,
          :final skor,
          :final ilerleme,
          :final bitisZamani,
          :final teklif,
          :final ipucu,
        ) =>
          state.copyWith(
            status: 'playing',
            sorular: KariyerSorusu.listeden(sorular),
            soruSayisi: soruSayisi,
            oyunId: oyunId,
            tarih: tarih,
            mevcutSoru: ilerleme.length.clamp(0, sorular.length - 1),
            skor: skor,
            sonuclar: _sonuclar(ilerleme),
            // Oyundan çıkıp dönünce açılmış ipuçları yerinde kalır
            ipucu: KariyerIpucu.fromJson(ipucu),
            bitisZamani: bitisZamani,
            gonderiliyor: teklif != null,
          ),
        ZatenOynandi(:final skor, :final ilerleme) =>
          state.copyWith(status: 'already_played', skor: skor, sonuclar: _sonuclar(ilerleme)),
        OyunYok() => state.copyWith(status: 'no_game'),
        OturumYok() => state.copyWith(status: 'error', hataMesaji: oturumYokMesaji),
        BaskaZorlukOynandi() => state.copyWith(status: 'error', hataMesaji: baskaZorlukMesaji),
      };
      if (acilis is Oynanabilir) {
        if (acilis.yeni) _olaylar.basladi(sure: sure);
        if (acilis.odulAlindi) _devam.odulluIzlendi = true;
        final sureDoldu = acilis.sureDolmus;
        if (sureDoldu || state.sonuclar.length >= state.soruSayisi) {
          await _kapat(sureDoldu: sureDoldu);
          return;
        }
        if (acilis.teklif case final teklif?) {
          unawaited(_devam.bekle(teklif).then(_teklifSonrasi));
        } else if (state.bitisZamani != null && !acilis.odulAlindi) {
          unawaited(_devam.hazirla());
        }
      }
    } catch (e, iz) {
      _hataKaydet(e, iz, OyunIslemi.acilis);
      if (!ref.mounted) return;
      state = state.copyWith(status: 'error', hataMesaji: yuklemeHataMesaji);
    }
  }

  Future<List<OyuncuOneri>> oyuncuAra(String metin) => _depo.oyuncuAra(metin);

  // Sıradaki ipucunu açar (en fazla 2). Hata olursa mesajını döndürür.
  Future<String?> ipucuAc() async {
    if (state.status != 'playing' || state.gonderiliyor || state.ipucu.seviye >= 2) return null;
    if (_depo.kullaniciId == null) return oturumYokMesaji;
    state = state.copyWith(gonderiliyor: true);
    try {
      final sonuc = await _depo.kariyerIpucu(oyunId: state.oyunId!, soruIndex: state.mevcutSoru);
      if (!ref.mounted) return null;
      if (sonuc.sureDoldu) {
        state = state.copyWith(status: 'completed', sureDoldu: true, gonderiliyor: true);
        await _bitisOzetiniYukle();
        return null;
      }
      state = state.copyWith(ipucu: sonuc.ipucu, gonderiliyor: false);
      return null;
    } on OyunAcikDegil {
      if (!ref.mounted) return null;
      state = state.copyWith(status: 'already_played', gonderiliyor: false);
      return null;
    } catch (e, iz) {
      _hataKaydet(e, iz, OyunIslemi.hamle);
      if (!ref.mounted) return null;
      state = state.copyWith(gonderiliyor: false);
      return ceviri('career.hint_failed');
    }
  }

  // Cevabı gönderir. oyuncu null: "Bilmiyorum". Sunucu cevap verince döner: sonuç (yeni cevaplanan soru) ya da hata
  // mesajı; ikisi de null ise cevap sayılmadı (süre dolmuş ya da oyun kapanmış).
  // Cevaptan sonra doğru futbolcu geriBildirimSuresi kadar gösterilir, sonra sıradaki soru gelir (ya da oyun biter).
  Future<({KariyerSonucu? sonuc, String? hata})> cevapla(OyuncuOneri? oyuncu) async {
    const hic = (sonuc: null, hata: null);
    if (state.status != 'playing' || state.gonderiliyor || state.soru == null) return hic;
    if (_depo.kullaniciId == null) return (sonuc: null, hata: oturumYokMesaji);

    state = state.copyWith(gonderiliyor: true);
    final KariyerCevapSonucu sonuc;
    try {
      sonuc = await _depo.kariyerCevap(oyunId: state.oyunId!, soruIndex: state.mevcutSoru, oyuncuId: oyuncu?.id);
    } on OyunAcikDegil {
      if (!ref.mounted) return hic;
      state = state.copyWith(status: 'already_played', gonderiliyor: false);
      return hic;
    } catch (e, iz) {
      _hataKaydet(e, iz, OyunIslemi.hamle);
      if (!ref.mounted) return hic;
      state = state.copyWith(gonderiliyor: false);
      return (sonuc: null, hata: gonderimHataMesaji);
    }
    if (!ref.mounted) return hic;

    if (sonuc.sureDoldu) {
      state = state.copyWith(status: 'completed', sureDoldu: true, skor: sonuc.skor);
      unawaited(_bitisOzetiniYukle());
      return hic;
    }

    final cevaplanan = KariyerSonucu(
      dogru: sonuc.dogru,
      cevap: oyuncu?.isim,
      ipucu: state.ipucu.seviye,
      dogruIsim: sonuc.dogruIsim,
      dogruFoto: sonuc.dogruFoto,
    );
    final siradaki = sonuc.siradakiSoru;
    final bitti = sonuc.bitti || state.mevcutSoru + 1 >= state.soruSayisi || siradaki == null;
    state = state.copyWith(
      skor: sonuc.skor,
      sonuclar: [...state.sonuclar, cevaplanan],
      geriBildirim: () => cevaplanan,
    );
    unawaited(_sonrakiSoruyaGec(bitti: bitti, siradaki: siradaki));
    return (sonuc: cevaplanan, hata: null);
  }

  Future<void> _sonrakiSoruyaGec({required bool bitti, required Map<String, dynamic>? siradaki}) async {
    await Future<void>.delayed(geriBildirimSuresi);
    if (!ref.mounted || state.status != 'playing') return;

    if (bitti) {
      state = state.copyWith(status: 'completed', geriBildirim: () => null);
      await _bitisOzetiniYukle();
    } else {
      state = state.copyWith(
        sorular: [...state.sorular, KariyerSorusu.fromJson(siradaki!)],
        mevcutSoru: state.mevcutSoru + 1,
        ipucu: KariyerIpucu.yok,
        geriBildirim: () => null,
        gonderiliyor: false,
      );
    }
  }

  // Ekrandaki sayaç sıfıra inince çağrılır: ek süre alınmazsa (070) oyun biter. Cevap gönderilirken ya da sonuç
  // gösterilirken yok sayılır; sayaç sıfırda kaldıkça tekrar çağırır.
  Future<void> sureDoldu() async {
    if (state.status != 'playing' || state.gonderiliyor) return;
    state = state.copyWith(gonderiliyor: true);
    await _teklifSonrasi(await _devam.sureDolunca(state.oyunId!));
  }

  // Ek süre geldiyse oyun kaldığı yerden sürer, gelmediyse biter
  Future<void> _teklifSonrasi(Odul? odul) async {
    if (!ref.mounted) return;
    if (odul == null) return _kapat(sureDoldu: true);
    state = state.copyWith(gonderiliyor: false, bitisZamani: DateTime.now().add(Duration(seconds: odul.kalan ?? 0)));
  }

  Future<void> _kapat({required bool sureDoldu}) async {
    state = state.copyWith(gonderiliyor: true);
    if (_depo.kullaniciId != null) {
      try {
        await _depo.oyunuBitir(state.oyunId!);
      } catch (_) {
        // Kayıt kapatılamazsa açık kalır; süre sunucuda da dolduğu için sonradan cevap kabul edilmez
      }
    }
    if (!ref.mounted) return;
    state = state.copyWith(status: 'completed', sureDoldu: sureDoldu);
    await _bitisOzetiniYukle();
  }

  // Bitiş özeti: bütün sorular cevaplarıyla (doğru futbolcu, aynı yolu olanlar). Gelmezse özet o ana kadar gelen
  // sorularla ve cevaplardaki doğru isimlerle gösterilir.
  Future<void> _bitisOzetiniYukle() async {
    final sorular = await bitmisOyununSorulari(_depo, state.oyunId!);
    if (!ref.mounted || sorular == null) return;
    final okunan = KariyerSorusu.listeden(sorular);
    if (okunan.length >= state.sorular.length) state = state.copyWith(sorular: okunan);
  }
}

// Parametre: zorluğun oyun tipi (ör. kariyer_orta) ve seçilen süre
final kariyerProvider =
    NotifierProvider.autoDispose.family<KariyerNotifier, KariyerState, GunlukOyunSecimi>(KariyerNotifier.new);
