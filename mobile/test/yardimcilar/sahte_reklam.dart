import 'package:mobile/services/reklam_deposu.dart';
import 'package:mobile/services/reklam_kaynagi.dart';

import 'sahte_odul.dart';

class SahteGecis implements GecisReklami {
  bool yuklenir = true;
  int yuklemeSayisi = 0;
  int gosterimSayisi = 0;

  @override
  bool hazir = false;

  @override
  void yukle() {
    yuklemeSayisi++;
    if (yuklenir) hazir = true;
  }

  @override
  void goster() {
    gosterimSayisi++;
    hazir = false;
  }
}

// Reklam SDK'sının sahtesi: sırayla yapılan çağrıları tutar
class SahteReklamKaynagi implements ReklamKaynagi {
  bool izin = true;
  bool tercih = false;
  bool formAcilir = true;
  Future<void>? onayBekletici; // Doluysa onay formu bu tamamlanana kadar açık kalır
  final List<String> cagrilar = [];

  @override
  final SahteReklam odullu = SahteReklam();

  @override
  final SahteGecis gecis = SahteGecis();

  @override
  Future<void> onayiGuncelle() async {
    cagrilar.add('onay');
    await onayBekletici;
  }

  @override
  Future<bool> istekIzni() async => izin;

  @override
  Future<bool> tercihGerekli() async => tercih;

  @override
  Future<bool> tercihleriAc() async {
    cagrilar.add('tercih');
    return formAcilir;
  }

  @override
  Future<void> baslat({required bool kisisel}) async => cagrilar.add(kisisel ? 'baslat:kisisel' : 'baslat:kisisel_degil');
}

class SahteReklamDeposu implements ReklamDeposu {
  ReklamAyarlari ayar = const ReklamAyarlari(anaAcik: true);
  bool hataVerir = false;
  bool sureliAcik = false;

  @override
  Future<ReklamAyarlari> ayarlar() async => hataVerir ? throw Exception('bağlantı yok') : ayar;

  @override
  Future<bool> sureliOyunAcik() async => sureliAcik;
}
