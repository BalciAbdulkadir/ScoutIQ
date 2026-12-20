import '../dil/dil.dart';
import '../dil/sunucu_metni.dart';
import 'oyuncu_oneri.dart';
import 'devam_teklifi.dart';

// 3x3 Izgara oyununun verileri. Tahta oyun_ac'ın soru verisinden okunur (biçim: 011_izgara.sql, 040_oyun_ac.sql).

const izgaraBoyutu = 3;


// Bir Izgara ekranını açan seçim. Süre sadece yeni başlanan tahtada kullanılır;
// yarım kalan tahtanın süresi sunucudan okunur.
typedef IzgaraAcilisi = ({IzgaraZorlugu zorluk, int? sure});

// Kolay, orta ve zor ayrı oyunlardır; her biri günde bir kez oynanır
enum IzgaraZorlugu {
  kolay('izgara_kolay'),
  orta('izgara_orta'),
  zor('izgara_zor');

  final String oyunTipi;

  const IzgaraZorlugu(this.oyunTipi);

  String get ad => zorlukMetni(name);

  String get aciklama => switch (this) {
        kolay => ceviri('difficulty.grid_easy'),
        orta => ceviri('difficulty.grid_medium'),
        zor => ceviri('difficulty.grid_hard'),
      };
}

// Başlığın türü. Orta ve Zor tahtada kulüp ve milli takımın yanında lig, kıta, başarı ve 80 M€ üstü transfer de gelir.
enum IzgaraBaslikTipi { kulup, milli, lig, kita, basari, transfer }

// Satır ya da sütun başlığı
class IzgaraBasligi {
  final IzgaraBaslikTipi tip;
  final String isim;
  final String? logoUrl;
  // Başlığın altında küçük yazı ("liginde oynadı", "kazandı" ...). Eski tahtalarda yoktur.
  final String? aciklama;

  const IzgaraBasligi({required this.tip, required this.isim, this.logoUrl, this.aciklama});

  factory IzgaraBasligi.fromJson(Map<String, dynamic> json) {
    // Açıklama başlığın türünden yazılır; tanınmayan türde sunucunun cümlesi. Eski tahtalarda (açıklamasız) yazılmaz.
    final sunucuAciklamasi = json['aciklama'] as String?;
    final aciklamali = (sunucuAciklamasi != null && sunucuAciklamasi.trim().isNotEmpty) || json['isim_metni'] != null;
    final aciklama = !aciklamali
        ? null
        : switch (json['tip']) {
            'kulup' => ceviri('category.club'),
            'milli' => ceviri('category.national_team'),
            'lig' => ceviri('category.league'),
            'kita' => ceviri('category.continent'),
            'basari' => ceviri('category.achievement'),
            'transfer' => ceviri('category.transfer'),
            _ => sunucuAciklamasi?.trim().isEmpty ?? true ? null : sunucuAciklamasi,
          };
    return IzgaraBasligi(
      // Tanınmayan tip kulüp gibi isimle gösterilir
      tip: switch (json['tip']) {
        'milli' => IzgaraBaslikTipi.milli,
        'lig' => IzgaraBaslikTipi.lig,
        'kita' => IzgaraBaslikTipi.kita,
        'basari' => IzgaraBaslikTipi.basari,
        'transfer' => IzgaraBaslikTipi.transfer,
        _ => IzgaraBaslikTipi.kulup,
      },
      isim: sunucuMetni(json['isim_metni'], json['isim'] as String?) ?? '—',
      // Kulüpte kulüp logosu, milli takımda ülkenin bayrağı (federasyon arması değil), ligde lig logosu.
      // Kıta, başarı ve transferde logo yoktur; uygulamada simge gösterilir.
      logoUrl: json['logo'] as String?,
      aciklama: aciklama,
    );
  }
}

class IzgaraTahtasi {
  final List<IzgaraBasligi> satirlar;
  final List<IzgaraBasligi> sutunlar;

  const IzgaraTahtasi({required this.satirlar, required this.sutunlar});

  // Tahta eksik ya da bozuksa null
  static IzgaraTahtasi? oku(Object? veri) {
    if (veri is! Map<String, dynamic>) return null;
    List<IzgaraBasligi>? basliklar(Object? liste) {
      if (liste is! List || liste.length != izgaraBoyutu) return null;
      return liste.cast<Map<String, dynamic>>().map(IzgaraBasligi.fromJson).toList();
    }

    final satirlar = basliklar(veri['satirlar']);
    final sutunlar = basliklar(veri['sutunlar']);
    if (satirlar == null || sutunlar == null) return null;
    return IzgaraTahtasi(satirlar: satirlar, sutunlar: sutunlar);
  }

  IzgaraBasligi satiri(int hucre) => satirlar[hucre ~/ izgaraBoyutu];
  IzgaraBasligi sutunu(int hucre) => sutunlar[hucre % izgaraBoyutu];
}

// Hücreye yerleşmiş oyuncu
class IzgaraOyuncusu {
  final String isim;
  final String? fotoUrl;

  const IzgaraOyuncusu({required this.isim, this.fotoUrl});
}

// izgara_tahminleri tablosundaki bir satır. hucre null: yanlış tahmin.
class IzgaraTahmini {
  final int sira;
  final String oyuncuIsim;
  final int? hucre;
  final String? fotoUrl;

  const IzgaraTahmini({required this.sira, required this.oyuncuIsim, this.hucre, this.fotoUrl});

  factory IzgaraTahmini.fromJson(Map<String, dynamic> json) {
    final oyuncu = json['oyuncular'];
    return IzgaraTahmini(
      sira: (json['sira'] as num).toInt(),
      oyuncuIsim: json['oyuncu_isim'] as String,
      hucre: (json['hucre'] as num?)?.toInt(),
      fotoUrl: oyuncu is Map<String, dynamic> ? oyuncu['foto_url'] as String? : null,
    );
  }
}

// izgara_tahmin fonksiyonunun cevabı
class IzgaraTahminSonucu {
  final bool dogru;
  final int? hucre;
  final bool tekrar; // Oyuncu bu tahtada zaten kullanılmış: tahmin sayılmadı
  final bool sureDoldu; // Süre dolduğu için tahmin kabul edilmedi, oyun bitti
  // Oyuncu birden fazla boş kutuya uyuyor: kayıt yapılmadı, kullanıcı secenekler'den birini seçer (046)
  final bool secim;
  final List<int> secenekler;
  final String oyuncuIsim;
  final String? fotoUrl;
  final int skor;
  final bool bitti;
  // Süreli tahtada kalan süre (saniye). Yanlış tahminde 2 saniye ceza düşülmüştür (060). Süresiz tahtada ve 060'tan
  // önceki sunucuda null.
  final int? kalan;
  final DevamTeklifi? teklif; // Ceza süreyi bitirdi ama oyun bitmedi: ek süre teklifi açıldı (070)

  const IzgaraTahminSonucu({
    required this.dogru,
    this.hucre,
    this.tekrar = false,
    this.sureDoldu = false,
    this.secim = false,
    this.secenekler = const [],
    required this.oyuncuIsim,
    this.fotoUrl,
    required this.skor,
    required this.bitti,
    this.kalan,
    this.teklif,
  });

  factory IzgaraTahminSonucu.fromJson(Map<String, dynamic> json) {
    return IzgaraTahminSonucu(
      dogru: json['dogru'] == true,
      hucre: (json['hucre'] as num?)?.toInt(),
      tekrar: json['tekrar'] == true,
      sureDoldu: json['sure_doldu'] == true,
      secim: json['secim'] == true,
      secenekler: [for (final h in (json['hucreler'] as List<dynamic>? ?? const [])) (h as num).toInt()],
      oyuncuIsim: json['oyuncu_isim'] as String,
      fotoUrl: json['foto_url'] as String?,
      skor: (json['skor'] as num).toInt(),
      bitti: json['bitti'] == true,
      kalan: (json['kalan'] as num?)?.toInt(),
      teklif: DevamTeklifi.oku(json['teklif']),
    );
  }
}

// Birden fazla boş kutuya uyan oyuncu: kullanıcı vurgulanan kutulardan birine dokunarak yerleştirir
class IzgaraKutuSecimi {
  final OyuncuOneri oyuncu;
  final Set<int> hucreler;

  const IzgaraKutuSecimi({required this.oyuncu, required this.hucreler});
}
