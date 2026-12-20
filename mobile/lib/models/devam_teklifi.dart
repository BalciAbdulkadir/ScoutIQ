// Ödüllü reklam teklifleri (070_odullu_reklam.sql). Teklifi, bekleme süresini ve ödülü sunucu tutar; ödül sadece
// AdMob'un sunucu doğrulamasıyla yazılır (supabase/functions/odul-dogrula).

// Süresi ya da canı biten oyunun "devam bekliyor" teklifi. Oyun başına bir kez açılır.
class DevamTeklifi {
  final String id;
  final int? ekSaniye; // Ek süre teklifinde eklenecek saniye; ek canda (Top 10) null
  final int kalan; // Teklifin kapanmasına kalan saniye
  final bool izlendi; // Reklam başlatılmış (uygulama reklam sırasında kapanmış): sadece doğrulama beklenir

  const DevamTeklifi({required this.id, this.ekSaniye, required this.kalan, this.izlendi = false});

  bool get ekCan => ekSaniye == null;

  static DevamTeklifi? oku(Object? json) {
    if (json is! Map<String, dynamic> || json['id'] is! String) return null;
    return DevamTeklifi(
      id: json['id'] as String,
      ekSaniye: (json['ek_saniye'] as num?)?.toInt(),
      kalan: (json['kalan'] as num?)?.toInt() ?? 0,
      izlendi: json['durum'] != 'acik',
    );
  }
}

// Oyuna yazılmış ödül. kalan: ek sürede oyunun kalan süresi (saniye); ek canda null.
class Odul {
  final int? kalan;
  const Odul({this.kalan});
}

enum OdulDurumu { bekliyor, verildi, bitti }

typedef OdulSonucu = ({OdulDurumu durum, int? kalan});

// Seri korumanın reklamla doldurulması: 7 günde bir. sonraki: hak kullanıldıysa yeniden açılacağı gün.
typedef SeriKorumaOdulu = ({bool kullanilabilir, DateTime? sonraki});
