import '../dil/dil.dart';
import '../dil/sunucu_metni.dart';
import 'devam_teklifi.dart';

// Top 10 oyununun verileri. Soru oyun_ac'ın soru verisinden okunur (biçim: 029_top10.sql, 040_oyun_ac.sql).
// Cevaplar soru verisinde yoktur; tahminler sunucuda kontrol edilir, liste oyun bitince açılır.

const top10Boyu = 10;
// Can sayısı: listede olmayan oyuncuyu tahmin etmek bir can götürür, canlar bitince oyun biter (031_top10_can.sql)
const top10Can = 3;

// Listenin cevabı (055): oyuncu, teknik direktör ya da kulüp. Arama kutusu ve satırın görseli buna göre değişir.
enum Top10CevapTipi {
  oyuncu('oyuncu'),
  teknikDirektor('teknik_direktor'),
  kulup('kulup');

  final String sunucuAdi; // Sunucudaki adı (top10_tahmin_cevap'ın p_cevap_tipi'si)

  const Top10CevapTipi(this.sunucuAdi);

  // Metinlerde: "Listede olmayan teknik direktör bir can götürür"
  String get ad => switch (this) {
        oyuncu => ceviri('top10.noun_player'),
        teknikDirektor => ceviri('top10.noun_manager'),
        kulup => ceviri('top10.noun_club'),
      };

  // "Bulamadığın kulüpler kırmızıyla gösteriliyor"
  String get cogul => switch (this) {
        oyuncu => ceviri('top10.nouns_player'),
        teknikDirektor => ceviri('top10.nouns_manager'),
        kulup => ceviri('top10.nouns_club'),
      };

  // Arama kutusunun yer tutucusu
  String get aramaIpucu => switch (this) {
        oyuncu => ceviri('top10.search_player'),
        teknikDirektor => ceviri('top10.search_manager'),
        kulup => ceviri('top10.search_club'),
      };

  // Alan yoksa (eski soru verisi) ya da tanınmıyorsa oyuncu
  static Top10CevapTipi oku(Object? deger) =>
      values.firstWhere((t) => t.sunucuAdi == deger, orElse: () => Top10CevapTipi.oyuncu);
}

// Listedeki bir satırın ipucu: oyuncunun uyruğunun bayrağı ve değeri sayı olan sorularda (transfer bedeli gibi)
// oyuncunun değeri. Ballon d'Or'da ve eski soru verisinde değer yoktur (1 Aralık 2026 kararı). Son 10 listelerinde
// satırın sezonu ya da yıl aralığı da ipucudur ("2024/25 · 31 gol", "2021–2024"); hoca ve kulüpte bayrak yoktur.
class Top10Satiri {
  final int sira;
  final String? ulke; // Transfermarkt'taki İngilizce ülke adı
  final String? bayrakUrl;
  final String? deger; // "75 M€"
  final String? ipucu; // Son 10'da sezon ya da yıl aralığı (055)

  const Top10Satiri({required this.sira, this.ulke, this.bayrakUrl, this.deger, this.ipucu});

  factory Top10Satiri.fromJson(Map<String, dynamic> json) {
    return Top10Satiri(
      sira: (json['sira'] as num).toInt(),
      ulke: json['ulke'] as String?,
      bayrakUrl: json['bayrak'] as String?,
      deger: sunucuMetni(json['deger_metni'], json['deger'] as String?),
      ipucu: sunucuMetni(json['ipucu_metni'], json['ipucu'] as String?),
    );
  }
}

// Günün sorusu: başlık ve 10 satırın ipuçları. Liste sıralama (sirala) ya da kronolojik son 10 (son10) olabilir;
// alan yoksa (eski soru verisi) sıralama ve oyuncu sayılır (055).
class Top10Sorusu {
  final String baslik;
  final String? altBaslik; // Verinin dönemi ve tarihi: "2000'den bugüne · Kasım 2026 itibarıyla"
  final List<Top10Satiri> satirlar;
  final bool son10; // Kronolojik liste (en yeniden eskiye): aynı cevap birden fazla satırda olabilir
  final Top10CevapTipi cevapTipi;

  const Top10Sorusu({
    required this.baslik,
    this.altBaslik,
    required this.satirlar,
    this.son10 = false,
    this.cevapTipi = Top10CevapTipi.oyuncu,
  });

  // Soru eksik ya da bozuksa null
  static Top10Sorusu? oku(Object? veri) {
    if (veri is! Map<String, dynamic>) return null;
    final baslik = veri['baslik'];
    final satirlar = veri['satirlar'];
    if (baslik is! String || satirlar is! List || satirlar.length != top10Boyu) return null;
    return Top10Sorusu(
      baslik: sunucuMetni(veri['baslik_metni'], baslik)!,
      altBaslik: sunucuMetni(veri['alt_baslik_metni'], veri['alt_baslik'] as String?),
      satirlar: satirlar.cast<Map<String, dynamic>>().map(Top10Satiri.fromJson).toList()
        ..sort((a, b) => a.sira.compareTo(b.sira)),
      son10: veri['liste_turu'] == 'son10',
      cevapTipi: Top10CevapTipi.oku(veri['cevap_tipi']),
    );
  }
}

// Listede bulunmuş (ya da oyun bitince açılmış) bir cevap: oyuncu, teknik direktör ya da kulüp
class Top10Oyuncusu {
  final String isim;
  final String? fotoUrl; // Oyuncu ve hocada fotoğraf, kulüpte logo
  final String? deger; // "222 M€", "1055 puan"; hoca ve kulüp listelerinde yok
  // top10_cevaplar'ın bulundu alanı (055): satırı kullanıcı doldurdu. 055'ten önceki sunucu göndermez (null).
  final bool? bulundu;

  const Top10Oyuncusu({required this.isim, this.fotoUrl, this.deger, this.bulundu});
}

// top10_tahminleri tablosundaki bir satır. sira: tahminin doldurduğu ilk sıra, null ise yanlış tahmin (055).
// Doldurulan bütün sıralar uygulamaya top10_cevaplar'ın bulundu alanıyla gelir.
class Top10Tahmini {
  final String oyuncuIsim;
  final int? sira;

  const Top10Tahmini({required this.oyuncuIsim, this.sira});

  factory Top10Tahmini.fromJson(Map<String, dynamic> json) {
    return Top10Tahmini(oyuncuIsim: json['oyuncu_isim'] as String, sira: (json['sira'] as num?)?.toInt());
  }
}

// top10_tahmin_cevap fonksiyonunun cevabı (055). Bir doğru tahmin, cevabın listedeki bütün dolmamış satırlarını
// doldurur: siralar (küçükten büyüğe) ve her satırın değeri (degerler) gelir.
class Top10TahminSonucu {
  final bool dogru;
  final List<int> siralar;
  final Map<int, String?> degerler; // sıra -> değer ("41 gol"); hoca ve kulüp listelerinde boş
  final bool tekrar; // Cevap daha önce denenmiş: tahmin sayılmadı
  final String oyuncuIsim; // Cevabın ismi (oyuncu, hoca ya da kulüp)
  final String? fotoUrl; // Oyuncu ve hocada fotoğraf, kulüpte logo
  final int skor;
  final int? kalanCan; // 031'den önceki sunucu göndermez: o zaman uygulama kendisi hesaplar
  final bool bitti;
  final DevamTeklifi? teklif; // Son can gitti ama oyun bitmedi: ek can teklifi açıldı (070)

  const Top10TahminSonucu({
    required this.dogru,
    this.siralar = const [],
    this.degerler = const {},
    this.tekrar = false,
    required this.oyuncuIsim,
    this.fotoUrl,
    required this.skor,
    this.kalanCan,
    required this.bitti,
    this.teklif,
  });

  // Doldurulan ilk satır (yanlışta ve tekrarda null)
  int? get sira => siralar.isEmpty ? null : siralar.first;

  // Hem yeni (top10_tahmin_cevap) hem eski (top10_tahmin: tek sira, deger, oyuncu_isim, foto_url) biçimini okur
  factory Top10TahminSonucu.fromJson(Map<String, dynamic> json) {
    final List<int> siralar;
    final Map<int, String?> degerler;
    if (json['siralar'] is List) {
      siralar = [for (final s in json['siralar'] as List) (s as num).toInt()];
      degerler = {
        for (final satir in (json['satirlar'] as List? ?? const []).cast<Map<String, dynamic>>())
          (satir['sira'] as num).toInt(): sunucuMetni(satir['deger_metni'], satir['deger'] as String?),
      };
    } else {
      final sira = (json['sira'] as num?)?.toInt();
      siralar = [?sira];
      degerler = {?sira: json['deger'] as String?};
    }
    return Top10TahminSonucu(
      dogru: json['dogru'] == true,
      siralar: siralar,
      degerler: degerler,
      tekrar: json['tekrar'] == true,
      oyuncuIsim: (json['isim'] ?? json['oyuncu_isim']) as String,
      fotoUrl: (json['gorsel'] ?? json['foto_url']) as String?,
      skor: (json['skor'] as num).toInt(),
      kalanCan: (json['kalan_can'] as num?)?.toInt(),
      bitti: json['bitti'] == true,
      teklif: DevamTeklifi.oku(json['teklif']),
    );
  }
}
