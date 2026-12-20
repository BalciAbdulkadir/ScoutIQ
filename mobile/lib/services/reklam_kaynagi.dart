import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'odullu_reklam.dart';

// Tam ekran (geçiş) reklam
abstract class GecisReklami {
  // Yüklenmiş, gösterilebilir reklam var mı
  bool get hazir;

  // Arka planda yükler; yüklüyse ya da yükleniyorsa bir şey yapmaz
  void yukle();

  // Yüklü reklamı gösterir, kapanmasını beklemez
  void goster();
}

// Reklam SDK'sının tamamı: kullanıcı onayı (UMP), geçiş ve ödüllü reklam. Ekranlar ve oyunlar SDK'yı doğrudan
// çağırmaz; gerçek hâli services/admob.dart'tadır. Reklam isteği için izin reklamIzniProvider'dadır.
abstract class ReklamKaynagi {
  // Onay durumunu öğrenir; gerekiyorsa (AB, Birleşik Krallık, İsviçre) onay formunu gösterir ve kapanmasını bekler
  Future<void> onayiGuncelle();

  // Onay durumu reklam istemeye izin veriyor mu
  Future<bool> istekIzni();

  // Kullanıcı kararını sonradan değiştirebilmeli mi (Profilim'deki "Reklam tercihlerim")
  Future<bool> tercihGerekli();

  // Onay formunu yeniden açar. false: açılamadı.
  Future<bool> tercihleriAc();

  // SDK'yı başlatır. kisisel false iken bütün istekler kişiselleştirilmemiş gider.
  Future<void> baslat({required bool kisisel});

  OdulluReklam get odullu;
  GecisReklami get gecis;
}

class KapaliGecisReklami implements GecisReklami {
  const KapaliGecisReklami();

  @override
  bool get hazir => false;

  @override
  void yukle() {}

  @override
  void goster() {}
}

// Testlerde ve Android dışında: hiçbir şey yapmaz
class KapaliReklamKaynagi implements ReklamKaynagi {
  const KapaliReklamKaynagi();

  @override
  Future<void> onayiGuncelle() async {}

  @override
  Future<bool> istekIzni() async => false;

  @override
  Future<bool> tercihGerekli() async => false;

  @override
  Future<bool> tercihleriAc() async => false;

  @override
  Future<void> baslat({required bool kisisel}) async {}

  @override
  OdulluReklam get odullu => const KapaliReklam();

  @override
  GecisReklami get gecis => const KapaliGecisReklami();
}

// main.dart Android'de AdmobKaynagi ile ezer
final reklamKaynagiProvider = Provider<ReklamKaynagi>((ref) => const KapaliReklamKaynagi());
