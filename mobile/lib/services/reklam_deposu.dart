import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Sunucudaki reklam ayarları (reklam_ayarlari: 070, 071). Uygulama sadece okur.
class ReklamAyarlari {
  final bool anaAcik; // Kapalıysa hiçbir reklam isteği yok
  final bool gecisAcik;
  final int gecisAraligi; // Kaç biten oyunda bir tam ekran reklam
  final int gecisGunlukSinir;
  final int gecisMuafiyetGun; // Uygulamanın ilk açıldığı günden başlayarak reklamsız gün sayısı
  final bool kisiselAcik;

  const ReklamAyarlari({
    this.anaAcik = false,
    this.gecisAcik = true,
    this.gecisAraligi = 2,
    this.gecisGunlukSinir = 3,
    this.gecisMuafiyetGun = 3,
    this.kisiselAcik = false,
  });
}

abstract class ReklamDeposu {
  // Okunamazsa hata fırlatır; çağıran reklamı kapalı sayar
  Future<ReklamAyarlari> ayarlar();

  // Kullanıcının arkada süresi işleyen bir oyunu var mı
  Future<bool> sureliOyunAcik();
}

class SupabaseReklamDeposu implements ReklamDeposu {
  final SupabaseClient _supabase;

  SupabaseReklamDeposu(this._supabase);

  @override
  Future<ReklamAyarlari> ayarlar() async {
    final a = await _supabase
        .from('reklam_ayarlari')
        .select('ana_acik, gecis_acik, gecis_araligi, gecis_gunluk_sinir, gecis_muafiyet_gun, kisisel_acik')
        .eq('id', 1)
        .single();
    return ReklamAyarlari(
      anaAcik: a['ana_acik'] as bool,
      gecisAcik: a['gecis_acik'] as bool,
      gecisAraligi: a['gecis_araligi'] as int,
      gecisGunlukSinir: a['gecis_gunluk_sinir'] as int,
      gecisMuafiyetGun: a['gecis_muafiyet_gun'] as int,
      kisiselAcik: a['kisisel_acik'] as bool,
    );
  }

  @override
  Future<bool> sureliOyunAcik() async {
    // Eski günlerin yarım kalmış süresiz oyunları bitmeden durur; süresi işleyen oyun en fazla birkaç dakikalıktır
    final dun = DateTime.now().toUtc().subtract(const Duration(days: 1)).toIso8601String().substring(0, 10);
    final acik = await _supabase
        .from('kullanici_oyun_gecmisi')
        .select('oyun_id, sure_saniye')
        .eq('kullanici_id', _supabase.auth.currentUser!.id)
        .eq('durum', 'basladi')
        .gte('tarih', dun);
    if (acik.any((k) => k['sure_saniye'] != null)) return true;
    if (acik.isEmpty) return false;
    // Izgara'nın süresi ayrı tabloda (013)
    final izgara = await _supabase
        .from('izgara_sureleri')
        .select('oyun_id')
        .inFilter('oyun_id', [for (final k in acik) k['oyun_id'] as String])
        .limit(1);
    return izgara.isNotEmpty;
  }
}

final reklamDeposuProvider = Provider<ReklamDeposu>((ref) => SupabaseReklamDeposu(Supabase.instance.client));

// Geçiş reklamının telefonda tutulan sayaçları. Uygulama kaldırılınca sıfırlanır. Günler yyyy-MM-dd, Türkiye saati.
typedef GecisSayaci = ({
  int oyun, // Son reklamdan beri bitirilen oyun
  String? gun, // Reklam gösterilen son gün
  int gunluk, // O gün gösterilen reklam
});

abstract class GecisDeposu {
  // Uygulamanın ilk açıldığı gün; ilk çağrıda bugün yazılır
  Future<String> ilkAcilis(String bugun);
  Future<GecisSayaci> oku();
  Future<void> yaz(GecisSayaci sayac);
}

class YerelGecisDeposu implements GecisDeposu {
  static const _ilkAcilis = 'reklam_ilk_acilis';
  static const _oyun = 'reklam_oyun_sayaci';
  static const _gun = 'reklam_gunu';
  static const _gunluk = 'reklam_gunluk_sayi';

  @override
  Future<String> ilkAcilis(String bugun) async {
    final tercihler = await SharedPreferences.getInstance();
    final kayitli = tercihler.getString(_ilkAcilis);
    if (kayitli != null) return kayitli;
    await tercihler.setString(_ilkAcilis, bugun);
    return bugun;
  }

  @override
  Future<GecisSayaci> oku() async {
    final tercihler = await SharedPreferences.getInstance();
    return (
      oyun: tercihler.getInt(_oyun) ?? 0,
      gun: tercihler.getString(_gun),
      gunluk: tercihler.getInt(_gunluk) ?? 0,
    );
  }

  @override
  Future<void> yaz(GecisSayaci sayac) async {
    final tercihler = await SharedPreferences.getInstance();
    await tercihler.setInt(_oyun, sayac.oyun);
    if (sayac.gun case final gun?) await tercihler.setString(_gun, gun);
    await tercihler.setInt(_gunluk, sayac.gunluk);
  }
}

// Testlerde ve varsayılan olarak: bellekte tutar
class BellekGecisDeposu implements GecisDeposu {
  String? ilk;
  GecisSayaci sayac = (oyun: 0, gun: null, gunluk: 0);

  @override
  Future<String> ilkAcilis(String bugun) async => ilk ??= bugun;

  @override
  Future<GecisSayaci> oku() async => sayac;

  @override
  Future<void> yaz(GecisSayaci yeni) async => sayac = yeni;
}

// main.dart YerelGecisDeposu ile ezer
final gecisDeposuProvider = Provider<GecisDeposu>((ref) => BellekGecisDeposu());
