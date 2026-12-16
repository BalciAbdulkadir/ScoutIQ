import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

// Paylaşım kartının PNG'si ve gönderilmesi. Metin paylaşımı (services/paylasim.dart) ayrı kalır: kart çizilemezse
// eski davranışa (sadece metin) dönülür. Ekranlar bu arayüzleri kullanır; testlerde sahteleri verilir.

// Kartı PNG'ye çevirir, geçici klasöre yazar ve telefonun paylaşım penceresiyle gönderir
abstract class KartPaylasici {
  // RepaintBoundary'nin içini 3 katı çözünürlükle PNG yapar (360 x 640 -> 1080 x 1920)
  Future<Uint8List> ciz(RenderRepaintBoundary sinir);
  // Geçici klasörde paylasim/<dosyaAdi> olarak yazar, dosyanın yolunu döner
  Future<String> kaydet(Uint8List png, String dosyaAdi);
  // Resmi ve açıklama metnini paylaşım penceresiyle gönderir (WhatsApp, X, Telegram, Instagram ...)
  Future<void> paylas(String dosyaYolu, String metin);
}

class SistemKartPaylasici implements KartPaylasici {
  const SistemKartPaylasici();

  @override
  Future<Uint8List> ciz(RenderRepaintBoundary sinir) async {
    final resim = await sinir.toImage(pixelRatio: 3);
    try {
      final veri = await resim.toByteData(format: ui.ImageByteFormat.png);
      if (veri == null) throw StateError('Kart PNG yapılamadı');
      return veri.buffer.asUint8List();
    } finally {
      resim.dispose();
    }
  }

  @override
  Future<String> kaydet(Uint8List png, String dosyaAdi) async {
    // Android'de geçici klasör uygulamanın cache klasörüdür; Instagram'a giden FileProvider sadece
    // cache/paylasim/ klasörünü açar (res/xml/paylasim_dosyalari.xml)
    final klasor = Directory('${(await getTemporaryDirectory()).path}/paylasim');
    await klasor.create(recursive: true);
    final dosya = File('${klasor.path}/$dosyaAdi');
    await dosya.writeAsBytes(png, flush: true);
    return dosya.path;
  }

  @override
  Future<void> paylas(String dosyaYolu, String metin) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(dosyaYolu, mimeType: 'image/png')],
        text: metin,
      ),
    );
  }
}

final kartPaylasiciProvider = Provider<KartPaylasici>((ref) => const SistemKartPaylasici());

// Instagram Hikayesi: Meta'nın "Sharing to Stories" intent'i (com.instagram.share.ADD_TO_STORY), MainActivity.kt'deki
// footylore/instagram kanalıyla. Facebook App ID (res/values/strings.xml, facebook_app_id) boşsa hikayeyePaylas false döner.
abstract class InstagramPaylasici {
  Future<bool> yukluMu();
  // Hikaye düzenleyicisi açıldıysa true
  Future<bool> hikayeyePaylas(String dosyaYolu);
}

class KanalInstagramPaylasici implements InstagramPaylasici {
  static const _kanal = MethodChannel('footylore/instagram');

  const KanalInstagramPaylasici();

  @override
  Future<bool> yukluMu() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _kanal.invokeMethod<bool>('yukluMu') ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> hikayeyePaylas(String dosyaYolu) async {
    if (!Platform.isAndroid) return false;
    try {
      return await _kanal.invokeMethod<bool>('hikayeyePaylas', {'dosyaYolu': dosyaYolu}) ?? false;
    } catch (_) {
      return false;
    }
  }
}

final instagramPaylasiciProvider = Provider<InstagramPaylasici>((ref) => const KanalInstagramPaylasici());
