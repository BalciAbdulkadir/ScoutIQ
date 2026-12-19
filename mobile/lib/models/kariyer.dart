// FL Kariyer (Mod 6): bir futbolcunun kulüp yolu gösterilir, futbolcu bulunur (067_kariyer_yolu.sql).
// Soru verisinde sadece duraklar vardır; cevap ve ipuçları uygulamaya kapalıdır, sırası gelince fonksiyonlarla gelir.

// Yoldaki bir durak, eskiden yeniye. Altyapı ve B takımları ana takıma sayılmıştır (data_miner/kariyer_yollari.py).
class KariyerDuragi {
  final String isim;
  final String? logoUrl;
  final int? baslangic;
  final int? bitis; // null: süren durak ("2023 –")
  final bool kiralik;

  const KariyerDuragi({required this.isim, this.logoUrl, this.baslangic, this.bitis, this.kiralik = false});

  factory KariyerDuragi.fromJson(Map<String, dynamic> json) => KariyerDuragi(
        isim: json['isim'] as String? ?? '?',
        logoUrl: json['logo_url'] as String?,
        baslangic: (json['baslangic'] as num?)?.toInt(),
        bitis: (json['bitis'] as num?)?.toInt(),
        kiralik: json['kiralik'] == true,
      );

  // "2010–2014", aynı yılsa "2014", süren durakta "2023 –"
  String get yillar {
    final b = baslangic;
    final s = bitis;
    if (b == null && s == null) return '';
    if (s == null) return '${b ?? ''} –';
    if (b == null) return '– $s';
    return b == s ? '$b' : '$b–$s';
  }
}

// Bitmiş oyunda sorunun cevabı (bitmis_oyun_sorulari, 067)
class KariyerCevabi {
  final String isim;
  final String? fotoUrl;
  final List<String> ayniYol; // Aynı yolu olan, doğru kabul edilen diğer futbolcular (en fazla 3)

  const KariyerCevabi({required this.isim, this.fotoUrl, this.ayniYol = const []});

  static KariyerCevabi? fromJson(Object? json) {
    if (json is! Map<String, dynamic> || json['isim'] is! String) return null;
    return KariyerCevabi(
      isim: json['isim'] as String,
      fotoUrl: json['foto_url'] as String?,
      ayniYol: (json['ayni_yol'] as List<dynamic>? ?? const []).whereType<String>().toList(),
    );
  }
}

class KariyerSorusu {
  final List<KariyerDuragi> duraklar;
  final KariyerCevabi? cevap; // Sadece bitmiş oyunda

  const KariyerSorusu({required this.duraklar, this.cevap});

  factory KariyerSorusu.fromJson(Map<String, dynamic> json) => KariyerSorusu(
        duraklar: (json['duraklar'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(KariyerDuragi.fromJson)
            .toList(),
        cevap: KariyerCevabi.fromJson(json['cevap']),
      );

  static List<KariyerSorusu> listeden(List<dynamic> sorular) =>
      sorular.whereType<Map<String, dynamic>>().map(KariyerSorusu.fromJson).toList();
}

// Açılmış ipuçları (kariyer_ipucu ya da oyun_ac'ın ipucu alanı). 1: bayrak ve doğum yılı, 2: baş harfler.
class KariyerIpucu {
  final int seviye; // 0–2
  final String? uyruk;
  final String? bayrakUrl;
  final int? dogumYili;
  final String? basHarfler;

  const KariyerIpucu({this.seviye = 0, this.uyruk, this.bayrakUrl, this.dogumYili, this.basHarfler});

  static const yok = KariyerIpucu();

  static KariyerIpucu fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return yok;
    return KariyerIpucu(
      seviye: (json['seviye'] as num?)?.toInt() ?? 0,
      uyruk: json['uyruk'] as String?,
      bayrakUrl: json['bayrak_url'] as String?,
      dogumYili: (json['dogum_yili'] as num?)?.toInt(),
      basHarfler: json['bas_harfler'] as String?,
    );
  }
}

// kariyer_ipucu'nun cevabı
class KariyerIpucuSonucu {
  final KariyerIpucu ipucu;
  final bool sureDoldu;

  const KariyerIpucuSonucu({required this.ipucu, this.sureDoldu = false});

  factory KariyerIpucuSonucu.fromJson(Map<String, dynamic> json) =>
      KariyerIpucuSonucu(ipucu: KariyerIpucu.fromJson(json), sureDoldu: json['sure_doldu'] == true);
}

// kariyer_cevap'ın cevabı. Doğru cevabın ismi ve fotoğrafı cevaptan sonra gelir (geri bildirim ve özet için).
class KariyerCevapSonucu {
  final bool dogru;
  final String? dogruIsim;
  final String? dogruFoto;
  final int skor;
  final bool bitti;
  final bool sureDoldu;
  final Map<String, dynamic>? siradakiSoru;

  const KariyerCevapSonucu({
    required this.dogru,
    this.dogruIsim,
    this.dogruFoto,
    required this.skor,
    required this.bitti,
    this.sureDoldu = false,
    this.siradakiSoru,
  });

  factory KariyerCevapSonucu.fromJson(Map<String, dynamic> json) => KariyerCevapSonucu(
        dogru: json['dogru'] == true,
        dogruIsim: json['dogru_isim'] as String?,
        dogruFoto: json['dogru_foto'] as String?,
        skor: (json['skor'] as num?)?.toInt() ?? 0,
        bitti: json['bitti'] == true,
        sureDoldu: json['sure_doldu'] == true,
        siradakiSoru: json['siradaki_soru'] as Map<String, dynamic>?,
      );
}

// Cevaplanmış bir soru (kayıttaki ilerleme öğesi: dogru, cevap, ipucu, dogru_isim, dogru_foto)
class KariyerSonucu {
  final bool dogru;
  final String? cevap; // Tahmin edilen isim; null: "Bilmiyorum"
  final int ipucu; // Cevaptan önce açılan ipucu sayısı (0–2)
  final String? dogruIsim;
  final String? dogruFoto;

  const KariyerSonucu({required this.dogru, this.cevap, this.ipucu = 0, this.dogruIsim, this.dogruFoto});

  factory KariyerSonucu.fromJson(Map<String, dynamic> json) => KariyerSonucu(
        dogru: json['dogru'] == true,
        cevap: json['cevap'] as String?,
        ipucu: (json['ipucu'] as num?)?.toInt() ?? 0,
        dogruIsim: json['dogru_isim'] as String?,
        dogruFoto: json['dogru_foto'] as String?,
      );

  // İlerleme noktası ve paylaşım karesi: yeşil ipucusuz doğru, sarı ipuçlu doğru, kırmızı yanlış
  KariyerNoktasi get nokta => !dogru
      ? KariyerNoktasi.yanlis
      : ipucu > 0
          ? KariyerNoktasi.ipuclu
          : KariyerNoktasi.dogru;
}

enum KariyerNoktasi { dogru, ipuclu, yanlis }

// Doğru cevabın taban puanı: ipucusuz 20, bir ipucuyla 14, iki ipucuyla 8 (puan_hesapla, 067)
int kariyerTabanPuani(int ipucu) => switch (ipucu) {
      0 => 20,
      1 => 14,
      _ => 8,
    };
