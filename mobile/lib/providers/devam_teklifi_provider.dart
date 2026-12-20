import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/devam_teklifi.dart';
import '../services/odul_deposu.dart';
import '../services/odullu_reklam.dart';
import '../services/oyun_deposu.dart';
import 'reklam_provider.dart';

enum DevamAsamasi {
  yok,
  teklif, // Kart açık, geri sayım işliyor
  izleniyor, // Reklam açılıyor ya da ekranda
  kontrol, // Reklam izlendi, sunucu doğrulaması bekleniyor
}

class DevamDurumu {
  final DevamAsamasi asama;
  final DevamTeklifi? teklif;
  final int kalan; // Teklifin kapanmasına kalan saniye
  final bool basarisiz; // Reklam izlenmek istendi ama ödül alınamadı

  const DevamDurumu({this.asama = DevamAsamasi.yok, this.teklif, this.kalan = 0, this.basarisiz = false});

  bool get bekliyor => asama != DevamAsamasi.yok;
}

// "Devam bekliyor": süresi ya da canı biten oyun, ödüllü reklam teklifine cevap verilene kadar durur (070).
// Oyunların provider'ları sureDolunca / bekle'yi çağırıp sonucu bekler: ödül gelirse oyun sürer, null ise oyun biter.
// Ekranı widgets/devam_kapisi.dart çizer. Parametre günlük oyun tipidir (ör. kesisim_zor).
class DevamTeklifiNotifier extends Notifier<DevamDurumu> {
  final String oyunTipi;

  DevamTeklifiNotifier(this.oyunTipi);

  OdulDeposu get _depo => ref.read(odulDeposuProvider);
  OdulluReklam get _reklam => ref.read(odulluReklamProvider);

  bool _acik = false; // Sunucudaki anahtarlar
  bool _teklifCikti = false;

  // Bu oyunda ödüllü reklam açıldı: bitişten dönüşte geçiş reklamı gösterilmez
  bool odulluIzlendi = false;
  Completer<Odul?>? _sonuc;
  Timer? _sayac;

  @override
  DevamDurumu build() {
    ref.onDispose(() {
      _sayac?.cancel();
      if (_sonuc case final s? when !s.isCompleted) s.complete(null);
    });
    return const DevamDurumu();
  }

  // Oyun işlemeye başladı: anahtarlar açıksa reklam arka planda yüklenir. Ayar okunamazsa kapalı sayılır.
  Future<void> hazirla() async {
    try {
      _acik = await _depo.odulluAcik();
    } catch (_) {
      _acik = false;
    }
    if (_acik && ref.mounted) _reklam.yukle();
  }

  // Süre ya da can bittiğinde teklif çıkabilir mi. Oyun başına bir kez; reklam yüklü değilse hiç.
  bool get reklamHazir => _acik && !_teklifCikti && _reklam.hazir.value;

  // Süre sıfıra indi. null: teklif yok ya da ödül alınamadı, oyun biter.
  Future<Odul?> sureDolunca(String oyunId) async {
    if (!reklamHazir) return null;
    final DevamTeklifi? teklif;
    try {
      teklif = await _depo.devamTeklifiAc(oyunId);
    } catch (_) {
      return null;
    }
    if (teklif == null || !ref.mounted) return null;
    return bekle(teklif);
  }

  // Açılmış teklifin sonucunu bekler (hamleyle gelen ya da oyuna dönünce süren teklif)
  Future<Odul?> bekle(DevamTeklifi teklif) {
    _teklifCikti = true;
    final sonuc = _sonuc = Completer<Odul?>();
    if (teklif.izlendi) {
      odulluIzlendi = true;
      state = DevamDurumu(asama: DevamAsamasi.kontrol, teklif: teklif);
      unawaited(_kontrolEt(teklif));
    } else {
      state = DevamDurumu(asama: DevamAsamasi.teklif, teklif: teklif, kalan: teklif.kalan);
      _reklam.yukle();
      _geriSay(teklif);
    }
    return sonuc.future;
  }

  void _geriSay(DevamTeklifi teklif) {
    final kapanis = DateTime.now().add(Duration(seconds: teklif.kalan));
    _sayac = Timer.periodic(const Duration(seconds: 1), (_) {
      // Uygulama arkadayken zamanlayıcı durabilir, saat durmaz: ikisinden az olanı
      final saatle = (kapanis.difference(DateTime.now()).inMilliseconds / 1000).ceil();
      final kalan = math.max(0, math.min(state.kalan - 1, saatle));
      if (kalan == 0) {
        bitir();
      } else {
        state = DevamDurumu(asama: DevamAsamasi.teklif, teklif: teklif, kalan: kalan);
      }
    });
  }

  // "Bitir"e basıldı ya da teklifin süresi doldu
  void bitir() {
    if (state.asama == DevamAsamasi.teklif) _tamamla(null);
  }

  // "Reklam izle"ye basıldı
  Future<void> izle() async {
    final teklif = state.teklif;
    final kullaniciId = ref.read(oyunDeposuProvider).kullaniciId;
    if (state.asama != DevamAsamasi.teklif || teklif == null || kullaniciId == null || !_reklam.hazir.value) return;
    _sayac?.cancel();
    state = DevamDurumu(asama: DevamAsamasi.izleniyor, teklif: teklif);
    odulluIzlendi = true;

    var izlendi = false;
    try {
      izlendi = await _depo.izlemeBaslat(teklif.id) &&
          ref.mounted &&
          await _reklam.goster(teklifId: teklif.id, kullaniciId: kullaniciId);
    } catch (_) {}
    if (!ref.mounted) return;

    if (!izlendi) return _tamamla(null, basarisiz: true);
    state = DevamDurumu(asama: DevamAsamasi.kontrol, teklif: teklif);
    await _kontrolEt(teklif);
  }

  Future<void> _kontrolEt(DevamTeklifi teklif) async {
    final odul = await oduluBekle(_depo, teklif.id, surdur: () => ref.mounted);
    if (ref.mounted) _tamamla(odul, basarisiz: odul == null);
  }

  void _tamamla(Odul? odul, {bool basarisiz = false}) {
    _sayac?.cancel();
    state = DevamDurumu(basarisiz: basarisiz);
    if (_sonuc case final s? when !s.isCompleted) s.complete(odul);
  }
}

final devamTeklifiProvider =
    NotifierProvider.autoDispose.family<DevamTeklifiNotifier, DevamDurumu, String>(DevamTeklifiNotifier.new);
