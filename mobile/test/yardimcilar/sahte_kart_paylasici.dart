import 'dart:typed_data';

import 'package:flutter/rendering.dart';
import 'package:mobile/services/kart_paylasimi.dart';

// Testler için: kartı gerçekten PNG'ye çevirmez (widget testlerinde toImage runAsync ister), dosya yazmaz, paylaşmaz
class SahteKartPaylasici implements KartPaylasici {
  final bool cizimHatasi; // true: kart çizilemedi gibi davranır (sadece metin paylaşılmalı)
  final List<String> kaydedilenler = []; // Dosya adları
  final List<({String yol, String metin})> paylasilanlar = [];

  SahteKartPaylasici({this.cizimHatasi = false});

  @override
  Future<Uint8List> ciz(RenderRepaintBoundary sinir) async {
    if (cizimHatasi) throw StateError('çizilemedi');
    return Uint8List.fromList([1, 2, 3]);
  }

  @override
  Future<String> kaydet(Uint8List png, String dosyaAdi) async {
    kaydedilenler.add(dosyaAdi);
    return '/gecici/paylasim/$dosyaAdi';
  }

  @override
  Future<void> paylas(String dosyaYolu, String metin) async => paylasilanlar.add((yol: dosyaYolu, metin: metin));
}

class SahteInstagramPaylasici implements InstagramPaylasici {
  final bool yuklu;
  final bool acilir; // Hikaye düzenleyicisi açılır mı (App ID boşsa false)
  final List<String> paylasilanlar = [];

  SahteInstagramPaylasici({this.yuklu = false, this.acilir = true});

  @override
  Future<bool> yukluMu() async => yuklu;

  @override
  Future<bool> hikayeyePaylas(String dosyaYolu) async {
    if (!yuklu || !acilir) return false;
    paylasilanlar.add(dosyaYolu);
    return true;
  }
}
