import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:mobile/models/devam_teklifi.dart';
import 'package:mobile/services/odul_deposu.dart';
import 'package:mobile/services/odullu_reklam.dart';

// 070'teki ödül fonksiyonlarının basit bir kopyası: teklif oyun başına bir kez açılır, ödül sadece doğrulama gelince
// verilir.
class SahteOdulDeposu implements OdulDeposu {
  bool acik = true;
  bool ayarHataVerir = false;
  DevamTeklifi? teklif = const DevamTeklifi(id: 'teklif-1', ekSaniye: 15, kalan: 30);
  bool izlemeKabul = true;
  // AdMob'un sunucu doğrulaması gelmiş mi; gelmediyse odulAl 'bekliyor' der
  bool dogrulandi = true;
  int? odulKalan = 15;
  SeriKorumaOdulu? seriOdulu = (kullanilabilir: true, sonraki: null);
  String? seriTeklifi = 'seri-teklif';

  final List<String> teklifIstekleri = [];
  final List<String> izlenenler = [];
  int odulIstekSayisi = 0;

  @override
  Future<bool> odulluAcik() async => ayarHataVerir ? throw Exception('bağlantı yok') : acik;

  @override
  Future<DevamTeklifi?> devamTeklifiAc(String oyunId) async {
    teklifIstekleri.add(oyunId);
    final acilan = teklif;
    teklif = null;
    return acilan;
  }

  @override
  Future<bool> izlemeBaslat(String teklifId) async {
    izlenenler.add(teklifId);
    return izlemeKabul;
  }

  @override
  Future<OdulSonucu> odulAl(String teklifId) async {
    odulIstekSayisi++;
    return dogrulandi
        ? (durum: OdulDurumu.verildi, kalan: odulKalan)
        : (durum: OdulDurumu.bekliyor, kalan: null);
  }

  @override
  Future<SeriKorumaOdulu?> seriKorumaOdulu() async => acik ? seriOdulu : null;

  @override
  Future<String?> seriKorumaTeklifiAc() async => seriTeklifi;
}

class SahteReklam implements OdulluReklam {
  final bool yuklenir; // yukle() çağrılınca reklam hazır olur mu
  SahteReklam({this.yuklenir = true});

  @override
  final ValueNotifier<bool> hazir = ValueNotifier(false);

  bool sonunaKadarIzlenir = true;
  Completer<void>? bekletici; // Doluysa reklam bu tamamlanana kadar ekranda kalır
  int yuklemeSayisi = 0;
  final List<({String teklifId, String kullaniciId})> gosterilenler = [];

  @override
  void yukle() {
    yuklemeSayisi++;
    if (yuklenir) hazir.value = true;
  }

  @override
  Future<bool> goster({required String teklifId, required String kullaniciId}) async {
    gosterilenler.add((teklifId: teklifId, kullaniciId: kullaniciId));
    if (bekletici != null) await bekletici!.future;
    hazir.value = false;
    return sonunaKadarIzlenir;
  }
}
