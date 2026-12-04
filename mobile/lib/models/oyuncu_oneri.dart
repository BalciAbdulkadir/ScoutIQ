// Cevap kutusunun altındaki öneri listesindeki bir oyuncu (oyuncu_ara RPC'sinin bir satırı). Top 10'un hoca ve kulüp
// listelerinde teknik direktör ya da kulüp (teknik_direktor_ara, kulup_ara; 055): kulüpte fotoUrl logodur.
class OyuncuOneri {
  final String id;
  final String isim;
  final String? fotoUrl;

  const OyuncuOneri({required this.id, required this.isim, this.fotoUrl});

  factory OyuncuOneri.fromJson(Map<String, dynamic> json) {
    return OyuncuOneri(id: json['id'] as String, isim: json['isim'] as String, fotoUrl: json['foto_url'] as String?);
  }
}
