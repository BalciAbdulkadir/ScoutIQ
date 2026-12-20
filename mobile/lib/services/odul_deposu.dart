import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/devam_teklifi.dart';

// Ödüllü reklamın sunucu işlemleri (070_odullu_reklam.sql). Uygulama ödül yazamaz: teklif açar, reklamın başladığını
// bildirir ve doğrulanmış ödülü ister.
abstract class OdulDeposu {
  // Sunucudaki ana anahtar ve ödüllü reklam anahtarı açık mı
  Future<bool> odulluAcik();

  // Süresi biten oyuna teklif açar. null: teklif yok, oyun her zamanki gibi biter.
  Future<DevamTeklifi?> devamTeklifiAc(String oyunId);

  // Kullanıcı "Reklam izle"ye bastı: bekleme süresi reklam için uzar. false: teklif kapanmış.
  Future<bool> izlemeBaslat(String teklifId);

  // Doğrulanmış ödülü oyuna yazar; doğrulama gelmediyse 'bekliyor'
  Future<OdulSonucu> odulAl(String teklifId);

  // null: ödüllü reklam kapalı
  Future<SeriKorumaOdulu?> seriKorumaOdulu();

  // null: hak yok ya da dolmayı bekleyen koruma yok
  Future<String?> seriKorumaTeklifiAc();
}

class SupabaseOdulDeposu implements OdulDeposu {
  final SupabaseClient _supabase;

  SupabaseOdulDeposu(this._supabase);

  @override
  Future<bool> odulluAcik() async {
    final ayar = await _supabase.from('reklam_ayarlari').select('ana_acik, odullu_acik').eq('id', 1).maybeSingle();
    return ayar != null && ayar['ana_acik'] == true && ayar['odullu_acik'] == true;
  }

  @override
  Future<DevamTeklifi?> devamTeklifiAc(String oyunId) async =>
      DevamTeklifi.oku(await _supabase.rpc('devam_teklifi_ac', params: {'p_oyun_id': oyunId}));

  @override
  Future<bool> izlemeBaslat(String teklifId) async =>
      await _supabase.rpc('odul_izleme_baslat', params: {'p_teklif_id': teklifId}) == true;

  @override
  Future<OdulSonucu> odulAl(String teklifId) async {
    final sonuc = await _supabase.rpc('odul_al', params: {'p_teklif_id': teklifId}) as Map<String, dynamic>;
    return (
      durum: switch (sonuc['durum']) {
        'verildi' => OdulDurumu.verildi,
        'bekliyor' => OdulDurumu.bekliyor,
        _ => OdulDurumu.bitti,
      },
      kalan: (sonuc['kalan'] as num?)?.toInt(),
    );
  }

  @override
  Future<SeriKorumaOdulu?> seriKorumaOdulu() async {
    final sonuc = await _supabase.rpc('seri_koruma_odulu');
    if (sonuc is! Map<String, dynamic>) return null;
    return (
      kullanilabilir: sonuc['kullanilabilir'] == true,
      sonraki: sonuc['sonraki'] is String ? DateTime.tryParse(sonuc['sonraki'] as String) : null,
    );
  }

  @override
  Future<String?> seriKorumaTeklifiAc() async => await _supabase.rpc('seri_koruma_teklifi_ac') as String?;
}

final odulDeposuProvider = Provider<OdulDeposu>((ref) => SupabaseOdulDeposu(Supabase.instance.client));

// Reklam kapandıktan sonra sunucu doğrulaması en fazla bu kadar beklenir
const odulBeklemeSuresi = Duration(seconds: 10);
const _soruAraligi = Duration(seconds: 1);

// Ödülü sunucudan ister. Doğrulama süresinde gelmezse ya da teklif kapandıysa null: ödül yok.
// surdur false dönünce (ekran kapandı) beklemekten vazgeçilir.
Future<Odul?> oduluBekle(OdulDeposu depo, String teklifId, {required bool Function() surdur}) {
  var doldu = false;

  Future<Odul?> sor() async {
    while (!doldu && surdur()) {
      try {
        final sonuc = await depo.odulAl(teklifId);
        if (sonuc.durum == OdulDurumu.verildi) return Odul(kalan: sonuc.kalan);
        if (sonuc.durum == OdulDurumu.bitti) return null;
      } catch (_) {
        // Bağlantı kesintisi: süre dolana kadar yeniden sorulur
      }
      await Future<void>.delayed(_soruAraligi);
    }
    return null;
  }

  return sor().timeout(odulBeklemeSuresi, onTimeout: () {
    doldu = true;
    return null;
  });
}
