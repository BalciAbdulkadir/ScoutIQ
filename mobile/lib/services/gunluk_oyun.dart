import '../dil/dil.dart';
import '../models/devam_teklifi.dart';
import '../models/oyun_paketi.dart';
import '../providers/hub_provider.dart';
import 'oyun_deposu.dart';

String get oturumYokMesaji => ceviri('game.session_closed');
String get yuklemeHataMesaji => ceviri('game.load_failed');
String get gonderimHataMesaji => ceviri('game.send_failed');
String get baskaZorlukMesaji => ceviri('game.other_difficulty_played');

// Kesişim ya da Bonservis ekranını açan seçim: zorluğun günlük oyun tipi (ör. kesisim_orta) ve seçilen süre
// (saniye; null: süresiz). Süre sadece yeni başlanan oyunda kullanılır, yarım kalan oyunun süresi sunucudan okunur.
typedef GunlukOyunSecimi = ({String oyunTipi, int? sure});

// Bir günlük oyunu (Kesişim ya da Bonservis, herhangi bir zorluğu) açmaya çalışmanın sonucu.
sealed class OyunAcilisi {}

// Oyun oynanabilir: yeni başladı ya da yarım kalmıştı ve kaldığı yerden devam ediyor.
// Sorular tek tek gelir: sorular cevaplanmış sorular + sıradaki sorudur, toplam sayı soruSayisi'dir (040_oyun_ac.sql).
// Oyun kapalıyken süre dolmuşsa (sureDoldu) sunucu kaydı kapatmıştır, sorular tamdır.
class Oynanabilir extends OyunAcilisi {
  final String oyunId;
  final List<dynamic> sorular;
  final int soruSayisi;
  final String tarih;
  final int skor; // Yarım kalan oyunda o ana kadarki skor
  final List<Map<String, dynamic>> ilerleme; // Cevaplanan sorular, sırayla: {'dogru': bool, 'cevap': String?}
  final int? kalanSaniye; // Süreli oyunda sunucuya göre kalan süre (0: dolmuş); süresizse null
  final bool yeni; // Kayıt şimdi açıldı: oyun yeni başladı (yarım kalan oyun değil)
  final bool sureDoldu; // Oyun kapalıyken süre dolmuş, kayıt kapatıldı
  final Object? ipucu; // Kariyer: sıradaki soruda açılmış ipuçları (067)
  final DevamTeklifi? teklif; // Oyun ödüllü reklam teklifinin cevabını bekliyor (070)
  final bool odulAlindi; // Ek süre bu oyunda alınmış: yeni teklif çıkmaz (070)

  Oynanabilir(this.oyunId, this.sorular, this.tarih,
      {int? soruSayisi,
      this.skor = 0,
      this.ilerleme = const [],
      this.kalanSaniye,
      this.yeni = false,
      this.sureDoldu = false,
      this.ipucu,
      this.teklif,
      this.odulAlindi = false})
      : soruSayisi = soruSayisi ?? sorular.length;

  // Süreli oyunda sürenin dolacağı an; süresizse null. Teklif sürerken sayaç 0'da durur.
  DateTime? get bitisZamani =>
      kalanSaniye == null ? null : DateTime.now().add(Duration(seconds: teklif == null ? kalanSaniye! : 0));

  bool get sureDolmus => teklif == null && kalanSaniye != null && kalanSaniye! <= 0;
}

// Bugün bitirilmiş
class ZatenOynandi extends OyunAcilisi {
  final int skor;
  final List<Map<String, dynamic>> ilerleme; // Cevaplanan sorular (paylaşım metnindeki kareler için)
  ZatenOynandi(this.skor, {this.ilerleme = const []});
}

class OyunYok extends OyunAcilisi {}

class OturumYok extends OyunAcilisi {}

// Kullanıcı bu oyunun bugün başka bir zorluğunu açmış: her oyunda günde tek zorluk oynanır
class BaskaZorlukOynandi extends OyunAcilisi {}

// Günün oyununu açar: kayıt, süre ve soru tek çağrıyla sunucuda açılır (040_oyun_ac.sql). Seçilen süre (saniye)
// sadece yeni açılan oyunda kullanılır. Oyundan çıkınca oyun bitmez: yarım kalan oyun kaldığı yerden, sunucudaki
// kalan süreyle açılır. Bağlantı hatalarında fırlatır.
Future<OyunAcilisi> gunlukOyunuAc(OyunDeposu depo, String oyunTipi, {int? sure}) async {
  if (depo.kullaniciId == null) return OturumYok();

  final OyunPaketi paket;
  try {
    paket = await depo.oyunAc(oyunTipi, sure: sure);
  } on BaskaModOynandi {
    return BaskaZorlukOynandi();
  }

  final sorular = paket.soruVerisi is List ? paket.soruVerisi as List<dynamic> : null;
  if (paket.durum == OyunPaketiDurumu.yok || paket.oyunId == null || sorular == null || sorular.isEmpty) return OyunYok();
  // Süre bu açılışta dolduysa oyun bitiş ekranıyla açılır (yarım kalan oyun gibi), diğer bitmiş oyunlar özetsiz
  if (paket.bitti && !paket.sureDoldu) return ZatenOynandi(paket.skor, ilerleme: paket.ilerleme);

  return Oynanabilir(
    paket.oyunId!,
    sorular,
    paket.tarih ?? bugununTarihi(),
    soruSayisi: paket.soruSayisi,
    skor: paket.skor,
    ilerleme: paket.ilerleme,
    kalanSaniye: paket.sureDoldu ? 0 : paket.kalan,
    yeni: paket.yeni,
    sureDoldu: paket.sureDoldu,
    ipucu: paket.ipucu,
    teklif: paket.teklif,
    odulAlindi: paket.odulAlindi,
  );
}

// Bitmiş oyunun bütün soruları (bitiş özeti için). Oyun id'siyle okunur, oyunAc çağrılmaz: oyun 00.00'dan önce
// başlayıp süre 00.00'dan sonra dolarsa oyunAc yeni günün oyununu açardı (yeni günde o zorluğa süresiz kayıt,
// 042_bitmis_oyun_sorulari.sql). Gelmezse null; özet o ana kadar gelen sorularla gösterilir.
Future<List<dynamic>?> bitmisOyununSorulari(OyunDeposu depo, String oyunId) async {
  try {
    return await depo.bitmisOyunSorulari(oyunId);
  } catch (_) {
    return null;
  }
}
