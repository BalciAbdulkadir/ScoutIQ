import 'package:flutter/foundation.dart';

// Ödüllü reklamın kendisi. Reklam SDK'sı bu arayüzün arkasında durur: oyunlar ve testler SDK'yı bilmez.
abstract class OdulluReklam {
  // Yüklenmiş, gösterilebilir reklam var mı. Yoksa teklif hiç çıkmaz.
  ValueListenable<bool> get hazir;

  // Arka planda reklam yükler; yüklüyse ya da yükleniyorsa bir şey yapmaz
  void yukle();

  // Reklamı gösterir, kapanınca döner. true: sonuna kadar izlendi. Bu ödül vermez, sadece sunucu doğrulamasının
  // beklenmesini başlatır. teklifId AdMob'a custom_data, kullaniciId user_id olarak verilir (SSV bildirimiyle döner).
  Future<bool> goster({required String teklifId, required String kullaniciId});
}

// Reklam izni yokken (providers/reklam_provider.dart): hiçbir zaman hazır değildir, teklif çıkmaz
class KapaliReklam implements OdulluReklam {
  const KapaliReklam();

  static final _hazir = ValueNotifier(false);

  @override
  ValueListenable<bool> get hazir => _hazir;

  @override
  void yukle() {}

  @override
  Future<bool> goster({required String teklifId, required String kullaniciId}) async => false;
}
