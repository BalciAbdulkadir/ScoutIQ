import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../dil/dil.dart';

// Zorunlu güncelleme (041_yayin_oncesi.sql). Uygulama açılışta, girişten önce sunucudaki en düşük sürüm kodunu okur.
// Telefondaki sürüm kodu (pubspec.yaml'da "+"dan sonraki sayı) bundan küçükse "Güncelleme gerekli" sayfası açılır.
// Okuma başarısız olursa (internet yok, tablo yok) uygulama engellenmez, normal açılır.
// Ayrıca (sadece Android) Play'e sorulur: Play'de daha yeni bir FootyLore sürümü varsa aynı sayfa kendiliğinden açılır,
// her sürümde sunucudaki sınırı yükseltmek gerekmez. Sunucudaki sınır yedek olarak kalır.

String get varsayilanGuncellemeMesaji => ceviri('update.unsupported');
String get playGuncellemeMesaji => ceviri('update.new_version');

// Saf karşılaştırma. Sürüm kodu sayı değilse ya da sunucu sınır vermediyse güncelleme istenmez (uygulama engellenmez).
bool guncellemeGerekli({required String surumKodu, required int? enDusukSurumKodu}) {
  final kod = int.tryParse(surumKodu.trim());
  if (kod == null || enDusukSurumKodu == null) return false;
  return kod < enDusukSurumKodu;
}

// Gösterilecek mesaj: sunucudaki mesaj (Türkçe yazılır) boşsa ya da uygulama Türkçe değilse uygulamanın kendi mesajı
String guncellemeMesaji(String? sunucuMesaji) {
  final mesaj = sunucuMesaji?.trim() ?? '';
  return mesaj.isEmpty || seciliDil != 'tr' ? varsayilanGuncellemeMesaji : mesaj;
}

typedef SurumSarti = ({int enDusukSurumKodu, String? mesaj});

// Sunucudaki sürüm sınırı. Testlerde sahtesi verilir.
abstract class SurumDeposu {
  // Satır yoksa null
  Future<SurumSarti?> oku();
}

class SupabaseSurumDeposu implements SurumDeposu {
  final SupabaseClient _supabase;

  SupabaseSurumDeposu(this._supabase);

  @override
  Future<SurumSarti?> oku() async {
    final satir = await _supabase
        .from('uygulama_surumu')
        .select('en_dusuk_surum_kodu, guncelleme_mesaji')
        .eq('id', 1)
        .maybeSingle();
    if (satir == null) return null;
    return (
      enDusukSurumKodu: (satir['en_dusuk_surum_kodu'] as num).toInt(),
      mesaj: satir['guncelleme_mesaji'] as String?,
    );
  }
}

final surumDeposuProvider = Provider<SurumDeposu>((ref) => SupabaseSurumDeposu(Supabase.instance.client));

// Play'de bu telefondaki sürümden daha yeni bir FootyLore sürümü var mı. Testlerde sahtesi verilir.
abstract class PlayGuncellemeDeposu {
  // true: Play'de daha yeni sürüm var. false: yok. Hata: bilinmiyor (uygulama engellenmez).
  Future<bool> yeniSurumVarMi();
  // Play'in kendi tam ekran güncellemesini başlatır. Başlatılamazsa false.
  Future<bool> hemenGuncelle();
}

// Google Play In-App Updates. Uygulama Play'den yüklenmemişse (debug, APK) Play hata verir: uygulama engellenmez.
class InAppUpdatePlayDeposu implements PlayGuncellemeDeposu {
  bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  // Oyuncu güncellemeyi başlatıp yarıda bıraktıysa (developerTriggeredUpdateInProgress) sayfa yine çıksın
  static bool _yeniVar(AppUpdateInfo bilgi) =>
      bilgi.updateAvailability == UpdateAvailability.updateAvailable ||
      bilgi.updateAvailability == UpdateAvailability.developerTriggeredUpdateInProgress;

  @override
  Future<bool> yeniSurumVarMi() async {
    if (!_android) return false;
    return _yeniVar(await InAppUpdate.checkForUpdate());
  }

  @override
  Future<bool> hemenGuncelle() async {
    if (!_android) return false;
    try {
      // Play'in güncelleme sayfası son kontrolün bilgisiyle açılır: bilgi taze olsun diye önce tekrar sorulur
      final bilgi = await InAppUpdate.checkForUpdate();
      final yarida = bilgi.updateAvailability == UpdateAvailability.developerTriggeredUpdateInProgress;
      if (!_yeniVar(bilgi) || !(bilgi.immediateUpdateAllowed || yarida)) return false;
      final sonuc = await InAppUpdate.performImmediateUpdate();
      // Oyuncu Google'ın sayfasını kapattıysa da sayfa açılmıştı: "Güncelleme gerekli" sayfasına geri döner,
      // Play bağlantısı ayrıca açılmaz
      return sonuc != AppUpdateResult.inAppUpdateFailed;
    } catch (_) {
      return false;
    }
  }
}

final playGuncellemeDeposuProvider = Provider<PlayGuncellemeDeposu>((ref) => InAppUpdatePlayDeposu());

// Telefondaki sürüm kodu (Android versionCode). Testlerde sahtesi verilir.
final surumKoduProvider = Provider<Future<String> Function()>(
  (ref) => () async => (await PackageInfo.fromPlatform()).buildNumber,
);

// Yavaş bağlantıda açılış en fazla bu kadar bekler, sonra uygulama normal açılır
const surumKontroluSuresi = Duration(seconds: 5);

// Saf karar. Önce sunucudaki sınır (mesajı sunucudan), sonra Play. playdeYeniVar null: Play'den öğrenilemedi.
// null: güncelleme gerekmiyor ya da öğrenilemedi (uygulama açılır).
({String mesaj, bool playden})? guncellemeKarari({
  required bool sunucuIstiyor,
  String? sunucuMesaji,
  required bool? playdeYeniVar,
}) {
  if (sunucuIstiyor) return (mesaj: guncellemeMesaji(sunucuMesaji), playden: false);
  if (playdeYeniVar == true) return (mesaj: playGuncellemeMesaji, playden: true);
  return null;
}

// "Güncelleme gerekli" sayfasının bilgisi. playden: sayfa Play kontrolünden açıldı ("Güncelle" önce Play'in kendi
// güncellemesini dener). surumKodu: telefondaki sürüm kodu, öğrenilemediyse null.
typedef GuncellemeIstegi = ({String mesaj, bool playden, String? surumKodu});

// Her kontrolün kendi süresi var: biri hata verir ya da yavaş kalırsa diğerlerinin sonucu yine kullanılır
Future<T?> _sinirli<T>(Future<T> Function() islem) async {
  try {
    return await islem().timeout(surumKontroluSuresi);
  } catch (_) {
    return null;
  }
}

// null: güncelleme gerekmiyor ya da öğrenilemedi. Değilse "Güncelleme gerekli" sayfasının bilgisi.
// Sunucu, Play ve telefondaki sürüm kodu paralel okunur; açılış en fazla surumKontroluSuresi kadar bekler.
final zorunluGuncellemeProvider = FutureProvider<GuncellemeIstegi?>((ref) async {
  final (sart, kod, playdeYeniVar) = await (
    _sinirli(() => ref.read(surumDeposuProvider).oku()),
    _sinirli(() => ref.read(surumKoduProvider)()),
    _sinirli(() => ref.read(playGuncellemeDeposuProvider).yeniSurumVarMi()),
  ).wait;
  final sunucuIstiyor =
      sart != null && kod != null && guncellemeGerekli(surumKodu: kod, enDusukSurumKodu: sart.enDusukSurumKodu);
  final karar = guncellemeKarari(sunucuIstiyor: sunucuIstiyor, sunucuMesaji: sart?.mesaj, playdeYeniVar: playdeYeniVar);
  if (karar == null) return null;
  final surumKodu = int.tryParse(kod?.trim() ?? '')?.toString();
  return (mesaj: karar.mesaj, playden: karar.playden, surumKodu: surumKodu);
});

// Uygulama arkadan öne gelince kontrol en fazla bu sıklıkla tekrarlanır
const tekrarKontrolAraligi = Duration(minutes: 30);

// Şimdiki zaman (öne gelişte tekrar kontrol için). Testlerde sahtesi verilir.
final surumSaatiProvider = Provider<DateTime Function()>((ref) => DateTime.now);

// Play sayfasını açar; açılamazsa false. Testlerde sahtesi verilir.
final baglantiAciciProvider = Provider<Future<bool> Function(Uri adres)>(
  (ref) => (adres) => launchUrl(adres, mode: LaunchMode.externalApplication).catchError((_) => false),
);
