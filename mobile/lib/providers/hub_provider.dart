import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/izgara.dart';
import '../models/oyun_modu.dart';
import '../models/seri.dart';

// Oyunlar Türkiye saatiyle 00.00'da yenilendiği için cihazın saat dilimine güvenmiyoruz.
// Türkiye'de yaz saati uygulaması yok, saat her zaman UTC+3.
DateTime turkiyeSaati() => DateTime.now().toUtc().add(const Duration(hours: 3));

String bugununTarihi() => DateFormat('yyyy-MM-dd').format(turkiyeSaati());

const _aylar = ['Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'];
const _gunler = ['Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'];

// "25 Ekim, Cumartesi"
String tarihMetni(DateTime tarih) => '${tarih.day} ${_aylar[tarih.month - 1]}, ${_gunler[tarih.weekday - 1]}';

// "16 Aralık 2026" (paylaşım kartı)
String gunAyYil(DateTime tarih) => '${tarih.day} ${_aylar[tarih.month - 1]} ${tarih.year}';

// Oyun günü: sunucudan gelen tarih (yyyy-MM-dd) okunamazsa bugün (Türkiye saatiyle)
DateTime oyunGunu(String? tarih) => (tarih == null ? null : DateTime.tryParse(tarih)) ?? turkiyeSaati();

Duration yenilenmeyeKalanSure() {
  final simdi = turkiyeSaati();
  final geceYarisi = DateTime.utc(simdi.year, simdi.month, simdi.day + 1);
  return geceYarisi.difference(simdi);
}

// Bugünün tarihi (Türkiye saatiyle). Gece yarısı ve uygulama arka plandan dönünce güncellenir; bugünkü oyunları okuyan
// provider'lar bunu izler ve gün değişince yeniden okunur. Yoksa uygulama açık kalınca ya da ertesi gün arka plandan
// dönünce dünkü zorluk ve süre bugünün oyunu gibi açılıyordu.
class BugunNotifier extends Notifier<String> {
  Timer? _zamanlayici;

  @override
  String build() {
    final dinleyici = AppLifecycleListener(onResume: kontrolEt);
    ref.onDispose(() {
      _zamanlayici?.cancel();
      dinleyici.dispose();
    });
    _geceYarisinaKur();
    return bugununTarihi();
  }

  // Gün değiştiyse tarihi günceller
  void kontrolEt() {
    final bugun = bugununTarihi();
    if (bugun != state) state = bugun;
    _geceYarisinaKur();
  }

  void _geceYarisinaKur() {
    _zamanlayici?.cancel();
    _zamanlayici = Timer(yenilenmeyeKalanSure() + const Duration(seconds: 1), kontrolEt);
  }
}

final bugunProvider = NotifierProvider<BugunNotifier, String>(BugunNotifier.new);

class KullaniciBilgisi {
  final String ad; // Tam ad
  final String? eposta;
  final String? fotoUrl;

  const KullaniciBilgisi({required this.ad, this.eposta, this.fotoUrl});

  String get ilkAd => ad.split(' ').first;
}

// Giriş yapmış kullanıcının Google hesabından gelen bilgileri
final kullaniciProvider = Provider<KullaniciBilgisi?>((ref) {
  final kullanici = Supabase.instance.client.auth.currentUser;
  if (kullanici == null) return null;

  final bilgiler = kullanici.userMetadata ?? const {};
  final ad = (bilgiler['full_name'] ?? bilgiler['name'] ?? kullanici.email?.split('@').first ?? 'Futbolsever') as String;
  return KullaniciBilgisi(
    ad: ad,
    eposta: kullanici.email,
    fotoUrl: (bilgiler['avatar_url'] ?? bilgiler['picture']) as String?,
  );
});

// Seri: art arda en az bir oyun bitirilen gün sayısı (035_seri.sql). Bugün oynanmadıysa dünden geriye sayılır.
// Ana menüde gösterilmez (oyun başına seri gösterilir: seriOyunlarProvider); akşam hatırlatmaları bunu kullanır.
// Bugünkü sonuçlar yenilenince (oyundan dönünce) seri de yenilenir. Okunamazsa (fonksiyon yoksa, bağlantı yoksa) 0.
final seriProvider = FutureProvider.autoDispose<int>((ref) async {
  ref.watch(bugunProvider);
  await ref.watch(bugunOynananlarProvider.future);
  try {
    final seri = await Supabase.instance.client.rpc('seri_getir');
    return (seri as num?)?.toInt() ?? 0;
  } catch (_) {
    return 0;
  }
});

// Kullanıcının bugün oynadığı oyunlar: oyun_tipi -> skor
final bugunOynananlarProvider = FutureProvider.autoDispose<Map<String, int>>((ref) async {
  final bugun = ref.watch(bugunProvider);
  final supabase = Supabase.instance.client;
  final userId = supabase.auth.currentUser?.id;
  if (userId == null) return {};

  final kayitlar = await supabase
      .from('kullanici_oyun_gecmisi')
      .select('oyun_tipi, skor, durum')
      .eq('kullanici_id', userId)
      .eq('tarih', bugun);

  return {
    for (final kayit in kayitlar)
      // Yarıda bırakılan oyun kaldığı yerden devam eder, bitmiş sayılmaz
      if (kayit['durum'] != 'basladi') kayit['oyun_tipi'] as String: (kayit['skor'] as num?)?.toInt() ?? 0,
  };
});

// Bugün biten oyunların puanları (038/039): oyun_tipi -> puan; puansız oyunlar yoktur.
// Bugünkü sonuçlar yenilenince yenilenir. Okunamazsa (bağlantı yoksa) boş: ana menüde puan yazmaz.
final bugunkuPuanlarProvider = FutureProvider.autoDispose<Map<String, int>>((ref) async {
  final bugun = ref.watch(bugunProvider);
  await ref.watch(bugunOynananlarProvider.future);
  try {
    final supabase = Supabase.instance.client;
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) return {};
    final kayitlar = await supabase
        .from('kullanici_oyun_gecmisi')
        .select('oyun_tipi, puan')
        .eq('kullanici_id', userId)
        .eq('tarih', bugun)
        .not('puan', 'is', null);
    return {for (final k in kayitlar) k['oyun_tipi'] as String: (k['puan'] as num).toInt()};
  } catch (_) {
    return {};
  }
});

// Bugünkü puanların toplamı (ana menünün üstündeki ⭐)
final bugunkuPuanProvider = FutureProvider.autoDispose<int>((ref) async {
  final puanlar = await ref.watch(bugunkuPuanlarProvider.future);
  return puanlar.values.fold<int>(0, (toplam, puan) => toplam + puan);
});

// Oyun başına seri (039 seri_oyunlar): oyun (kesisim, bonservis, izgara, bingo, top10) -> art arda o oyunun
// bitirildiği gün sayısı. Ana menüde her oyunun kutucuğunda gösterilir. Okunamazsa boş.
final seriOyunlarProvider = FutureProvider.autoDispose<Map<String, int>>((ref) async {
  ref.watch(bugunProvider);
  await ref.watch(bugunOynananlarProvider.future);
  try {
    final sonuc = await Supabase.instance.client.rpc('seri_oyunlar');
    return {
      for (final MapEntry(:key, :value) in (sonuc as Map<String, dynamic>).entries) key: (value as num).toInt(),
    };
  } catch (_) {
    return {};
  }
});

// Oyun başına seri ayrıntıları (061 seri_ayrintilari): seri, seri koruma durumu, son korunan gün ve en uzun seri.
// Ana menüdeki kalkan, bitiş ekranındaki "seri koruman serini kurtardı" ve İstatistiklerim kullanır.
// Okunamazsa (fonksiyon yoksa, bağlantı yoksa) boş: hiçbir ekranı bozmaz.
final seriAyrintilariProvider = FutureProvider.autoDispose<Map<String, SeriAyrintisi>>((ref) async {
  ref.watch(bugunProvider);
  try {
    await ref.watch(bugunOynananlarProvider.future);
    return seriAyrintilariniOku(await Supabase.instance.client.rpc('seri_ayrintilari'));
  } catch (_) {
    return const {};
  }
});

bool izgaraTipiMi(String oyunTipi) => oyunTipi.startsWith('izgara_');

// Zorluklu bir oyunun bugün açılmış zorluğu: altTipler'deki sırası (0 kolay, 1 orta, 2 zor) ve bitip bitmediği.
// Kullanıcı her oyunda günde tek zorluk oynar: varsa hub'da oyuna dokununca zorluk sorulmadan bu oyun açılır.
typedef BugunkuMod = ({int zorluk, bool bitti});

// Parametre oyunun tipidir: kesisim, bonservis, izgara ya da bingo. Zorluk modu olmayan oyunda (Bingo) zorluk 0'dır.
final bugunkuModProvider = FutureProvider.autoDispose.family<BugunkuMod?, String>((ref, oyun) async {
  final bugun = ref.watch(bugunProvider);
  final supabase = Supabase.instance.client;
  final userId = supabase.auth.currentUser?.id;
  final altTipler = oyunModlari.firstWhere((m) => m.tip == oyun).oyunTipleri;
  if (userId == null || altTipler.isEmpty) return null;

  final kayitlar = await supabase
      .from('kullanici_oyun_gecmisi')
      .select('oyun_tipi, durum')
      .eq('kullanici_id', userId)
      .eq('tarih', bugun)
      .inFilter('oyun_tipi', altTipler);

  final durumlar = {for (final kayit in kayitlar) kayit['oyun_tipi'] as String: kayit['durum'] as String?};
  // Kural gelmeden önce birden fazla zorluk oynanmış olabilir: yarım kalan önce, yoksa kolaydan zora ilki
  for (var i = 0; i < altTipler.length; i++) {
    if (durumlar[altTipler[i]] == 'basladi') return (zorluk: i, bitti: false);
  }
  for (var i = 0; i < altTipler.length; i++) {
    if (durumlar.containsKey(altTipler[i])) return (zorluk: i, bitti: true);
  }
  return null;
});

// Kullanıcının bugünkü Izgara tahtası (yarım ya da bitmiş)
typedef BugunkuIzgara = ({IzgaraZorlugu zorluk, bool bitti});

final bugunkuIzgaraProvider = FutureProvider.autoDispose<BugunkuIzgara?>((ref) async {
  final mod = await ref.watch(bugunkuModProvider('izgara').future);
  return mod == null ? null : (zorluk: IzgaraZorlugu.values[mod.zorluk], bitti: mod.bitti);
});
