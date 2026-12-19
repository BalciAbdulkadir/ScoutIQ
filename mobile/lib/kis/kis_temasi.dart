// GEÇİCİ KIŞ TEMASI (15 Aralık 2026). Kış bitince kaldırılacak.
// Kaldırma: lib/kis/ klasörünü sil, "KIŞ TEMASI" yorumlu satırları (ana_kabuk.dart, home_screen.dart,
// profil_screen.dart; testlerde ana_kabuk_test.dart, home_screen_test.dart, profil_test.dart,
// seri_hatirlatma_test.dart) sil, test/kis_temasi_test.dart'ı sil.
// Silmeden kapatmak için: kisTemasiAcik = false.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../dil/dil.dart';
import '../theme/renkler.dart';

const bool kisTemasiAcik = true;
final DateTime kisBaslangic = DateTime(2026, 12, 1); // dahil
final DateTime kisBitis = DateTime(2027, 3, 1); // hariç

// Tarihler Türkiye saatiyle sayılır (UTC+3, yaz saati yok; hub_provider.dart'taki turkiyeSaati ile aynı hesap).
// Cihazın saat dilimine bakılmaz: 1 Mart 2027 Türkiye saatiyle 00.00'dan itibaren kar kendiliğinden kaybolur.
bool kisMevsimiMi(DateTime simdi) {
  if (!kisTemasiAcik) return false;
  final tr = simdi.toUtc().add(const Duration(hours: 3));
  final gun = DateTime.utc(tr.year, tr.month, tr.day);
  return !gun.isBefore(_gun(kisBaslangic)) && gun.isBefore(_gun(kisBitis));
}

DateTime _gun(DateTime tarih) => DateTime.utc(tarih.year, tarih.month, tarih.day);

// Mevsim kontrolünün saati. Testler bunu ezer, gerçek tarihe bağlı kalmaz.
final kisSaatiProvider = Provider<DateTime>((ref) => DateTime.now());

final kisMevsimiProvider = Provider<bool>((ref) => kisMevsimiMi(ref.watch(kisSaatiProvider)));

// Oyuncunun yağan kar tercihi. Cihaz ayarıdır: çıkışta ve hesap silinince silinmez. Varsayılan açık.
// Okunamazsa (eklenti yok, testler) açık sayılır.
const karYagisiAnahtari = 'kar_yagisi_acik';

class KarYagisiNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    try {
      return (await SharedPreferences.getInstance()).getBool(karYagisiAnahtari) ?? true;
    } catch (_) {
      return true;
    }
  }

  Future<void> ayarla(bool acik) async {
    state = AsyncData(acik);
    try {
      await (await SharedPreferences.getInstance()).setBool(karYagisiAnahtari, acik);
    } catch (_) {}
  }
}

final karYagisiAcikProvider = AsyncNotifierProvider<KarYagisiNotifier, bool>(KarYagisiNotifier.new);

// Ana Sayfa'nın sağ üstündeki kar düğmesi: yağan karı kapatır / açar. Mevsim dışında görünmez.
class KarDugmesi extends ConsumerWidget {
  const KarDugmesi({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(kisMevsimiProvider)) return const SizedBox.shrink();
    final acik = ref.watch(karYagisiAcikProvider).value ?? true;
    final etiket = acik ? ceviri('winter.turn_off') : ceviri('winter.turn_on');

    // Tooltip, ekran okuyucunun etiketi de olur ("Karı kapat" / "Karı aç")
    return IconButton(
      tooltip: etiket,
      onPressed: () {
        ref.read(karYagisiAcikProvider.notifier).ayarla(!acik);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(acik ? ceviri('winter.turned_off') : ceviri('winter.turned_on'))));
      },
      icon: acik ? const Icon(Icons.ac_unit, color: Renkler.metin, size: 24) : const _UstuCiziliKar(),
    );
  }
}

// Kar kapalıyken: soluk kar tanesi, üstünde çapraz tebeşir çizgisi
class _UstuCiziliKar extends StatelessWidget {
  const _UstuCiziliKar();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 24,
      height: 24,
      child: CustomPaint(
        foregroundPainter: _CaprazCizgi(),
        child: Icon(Icons.ac_unit, color: Renkler.metinSoluk, size: 24),
      ),
    );
  }
}

class _CaprazCizgi extends CustomPainter {
  const _CaprazCizgi();

  @override
  void paint(Canvas canvas, Size size) {
    final kalem = Paint()
      ..color = Renkler.metin
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(size.width * 0.12, size.height * 0.12), Offset(size.width * 0.88, size.height * 0.88), kalem);
  }

  @override
  bool shouldRepaint(_CaprazCizgi oldDelegate) => false;
}

// Profilim'deki "Kar yağışı" anahtarı (Günlük hatırlatma satırının altında). Mevsim dışında görünmez.
class KarYagisiAyari extends ConsumerWidget {
  const KarYagisiAyari({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(kisMevsimiProvider)) return const SizedBox.shrink();
    final acik = ref.watch(karYagisiAcikProvider).value;

    return SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      secondary: const Icon(Icons.ac_unit, color: Renkler.metinIkincil),
      title: Text(
        ceviri('winter.snowfall'),
        style: const TextStyle(color: Renkler.metin, fontSize: 16, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        ceviri('winter.snowfall_body'),
        style: const TextStyle(color: Renkler.metinSoluk, fontSize: 13),
      ),
      activeThumbColor: Renkler.vurgu,
      value: acik ?? true,
      onChanged: acik == null ? null : ref.read(karYagisiAcikProvider.notifier).ayarla,
    );
  }
}
