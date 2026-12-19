import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/hub_provider.dart';
import '../services/oyun_deposu.dart';
import 'dil.dart';

// Uygulamanın dili: cihaz dili Türkçeyse Türkçe, değilse İngilizce. Kullanıcı Profilim'den seçerse seçimi cihazda
// saklanır ve sunucudaki profiline de yazılır (069 dil_kaydet). Girişten sonra profildeki dil okunur (069 dil_getir):
// kullanıcı yeni telefonda da seçtiği dille karşılaşır. Profilde kayıt yoksa cihazın dili kullanılır.

const dilAnahtari = 'dil';
const dilBekliyorAnahtari = 'dil_bekliyor'; // true: seçim sunucuya henüz yazılamadı

// Dillerin kendi adları (her dilde aynı yazılır)
const dilAdlari = {'tr': 'Türkçe', 'en': 'English'};

String cihazDili(Locale cihaz) => cihaz.languageCode == 'tr' ? 'tr' : 'en';

// Açılışta kullanılacak dil. Seçim okunamazsa cihazın dili.
Future<String> baslangicDili(Locale cihaz) async => await _kayitliSecim() ?? cihazDili(cihaz);

Future<String?> _kayitliSecim() async {
  try {
    final dil = (await SharedPreferences.getInstance()).getString(dilAnahtari);
    return dilAdlari.containsKey(dil) ? dil : null;
  } catch (_) {
    return null;
  }
}

class DilNotifier extends Notifier<String> {
  @override
  String build() => seciliDil;

  void _uygula(String dil) {
    if (dil == state) return;
    seciliDil = dil;
    state = dil; // Ekranları DilDegisinceCiz yeniden çizer
    ref.invalidate(seriProvider); // Bekleyen hatırlatmalar yeni dille yeniden kurulur (home_screen)
  }

  // Kullanıcının Profilim'deki seçimi
  Future<void> sec(String dil) async {
    if (dil == state) return;
    _uygula(dil);
    try {
      final kayit = await SharedPreferences.getInstance();
      await kayit.setString(dilAnahtari, dil);
      await kayit.setBool(dilBekliyorAnahtari, true);
      await _bekleyeniYaz(kayit);
    } catch (_) {}
  }

  Future<void> _bekleyeniYaz(SharedPreferences kayit) async {
    final dil = kayit.getString(dilAnahtari);
    if (!dilAdlari.containsKey(dil)) return;
    await ref.read(oyunDeposuProvider).dilKaydet(dil!);
    // Yazılırken dil yeniden değiştiyse yenisi hâlâ bekliyor
    if (kayit.getString(dilAnahtari) == dil) await kayit.remove(dilBekliyorAnahtari);
  }

  // Girişten sonra (ana kabuk açılırken) cihaz ile profil eşitlenir. Yazılamamış seçim varsa yazılır, yoksa profildeki
  // dil geçerlidir. Profilde dil yoksa cihazda kalmış seçim başka hesabındır: silinir, cihazın diline dönülür.
  // Bağlantı yoksa bir şey değişmez.
  Future<void> esitle() async {
    try {
      final kayit = await SharedPreferences.getInstance();
      if (kayit.getBool(dilBekliyorAnahtari) ?? false) return await _bekleyeniYaz(kayit);

      final onceki = state;
      final profildeki = await ref.read(oyunDeposuProvider).dilGetir();
      if (!ref.mounted || state != onceki || (kayit.getBool(dilBekliyorAnahtari) ?? false)) return; // Bu sırada seçim yapıldı
      if (dilAdlari.containsKey(profildeki)) {
        await kayit.setString(dilAnahtari, profildeki!);
        _uygula(profildeki);
      } else if (kayit.containsKey(dilAnahtari)) {
        await kayit.remove(dilAnahtari);
        _uygula(cihazDili(WidgetsBinding.instance.platformDispatcher.locale));
      }
    } catch (_) {}
  }
}

final dilProvider = NotifierProvider<DilNotifier, String>(DilNotifier.new);

// Dil değişince altındaki bütün ekranları yeniden çizer (const olanları da); açık sekme ve kaydırma konumu korunur
class DilDegisinceCiz extends ConsumerWidget {
  final Widget child;

  const DilDegisinceCiz({super.key, required this.child});

  static void _ciz(Element oge) {
    oge.markNeedsBuild();
    oge.visitChildren(_ciz);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(dilProvider, (_, _) => (context as Element).visitChildren(_ciz));
    return child;
  }
}
