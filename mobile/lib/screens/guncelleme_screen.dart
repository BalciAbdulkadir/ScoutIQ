import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../dil/dil.dart';
import '../services/paylasim.dart';
import '../services/surum_kontrolu.dart';
import '../theme/renkler.dart';
import '../theme/yazi.dart';
import '../widgets/logo.dart';
import '../widgets/tebesir.dart';

// Açılışta, girişten önce sürüm kontrolü (041_yayin_oncesi.sql ve Play). Kontrol sürerken bekleme ekranı, güncelleme
// gerekiyorsa "Güncelleme gerekli" sayfası, değilse (ya da sunucuya / Play'e ulaşılamadıysa) uygulamanın kendisi açılır.
// Uygulama arkadan öne gelince, son kontrolden en az 30 dakika geçtiyse kontrol tekrarlanır.
class SurumKapisi extends ConsumerStatefulWidget {
  final Widget child;

  const SurumKapisi({super.key, required this.child});

  @override
  ConsumerState<SurumKapisi> createState() => _SurumKapisiState();
}

class _SurumKapisiState extends ConsumerState<SurumKapisi> {
  late final AppLifecycleListener _dinleyici;
  late DateTime _sonKontrol;

  @override
  void initState() {
    super.initState();
    _sonKontrol = ref.read(surumSaatiProvider)();
    _dinleyici = AppLifecycleListener(onResume: _oneGeldi);
  }

  @override
  void dispose() {
    _dinleyici.dispose();
    super.dispose();
  }

  // Oyuncular uygulamayı günlerce arkada tutuyor: kontrol sadece soğuk açılışta olursa yeni sürüm geç fark edilir
  void _oneGeldi() {
    final simdi = ref.read(surumSaatiProvider)();
    if (simdi.difference(_sonKontrol) < tekrarKontrolAraligi) return;
    _sonKontrol = simdi;
    ref.invalidate(zorunluGuncellemeProvider);
  }

  @override
  Widget build(BuildContext context) {
    // Tekrar kontrolde güncelleme gerekirse üstte açık oyun ya da pencere varsa kapatılır, sayfa görünsün.
    // Oyun kaybolmaz: oyun durumu ve süre sunucuda.
    ref.listen(zorunluGuncellemeProvider, (onceki, sonraki) {
      if (onceki?.value != null || sonraki.value == null) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
      });
    });
    final durum = ref.watch(zorunluGuncellemeProvider);
    // Tekrar kontrol sürerken bekleme ekranı gösterilmez, hata gelirse de mevcut ekran kalır
    return durum.when(
      skipLoadingOnRefresh: true,
      skipError: true,
      data: (istek) => istek == null
          ? widget.child
          : GuncellemeScreen(mesaj: istek.mesaj, playden: istek.playden, surumKodu: istek.surumKodu),
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (_, _) => widget.child,
    );
  }
}

// Tam ekran, kapatılamaz: geri tuşu çalışmaz, uygulamaya geçilemez. Tek çıkış yolu Play'den güncellemek.
class GuncellemeScreen extends ConsumerStatefulWidget {
  final String mesaj;
  // Sayfa Play kontrolünden açıldıysa "Güncelle" önce Play'in kendi tam ekran güncellemesini dener
  final bool playden;
  // Telefondaki sürüm kodu: destek isteyen oyuncunun ekran görüntüsünde görünsün. null ise satır yok.
  final String? surumKodu;

  const GuncellemeScreen({super.key, required this.mesaj, this.playden = false, this.surumKodu});

  @override
  ConsumerState<GuncellemeScreen> createState() => _GuncellemeScreenState();
}

class _GuncellemeScreenState extends ConsumerState<GuncellemeScreen> {
  // İşlem sürerken düğme pasif: hızlı ikinci basış yok sayılır
  bool _isleniyor = false;

  @override
  Widget build(BuildContext context) {
    final surumKodu = widget.surumKodu;
    return PopScope(
      canPop: false,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          body: TahtaZemini(
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(28, 24, 28, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Spacer(flex: 3),
                    const Center(child: FootyLoreLogo(genislik: 240)),
                    const SizedBox(height: 40),
                    Text(
                      Yazi.buyuk(ceviri('update.title')),
                      textAlign: TextAlign.center,
                      style: Yazi.baslik(30, kalinlik: FontWeight.w900),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      widget.mesaj,
                      textAlign: TextAlign.center,
                      style: Yazi.tebesir(20, renk: Renkler.metinIkincil, kalinlik: FontWeight.w400),
                    ),
                    if (surumKodu != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        ceviri('update.version_code', {'code': surumKodu}),
                        textAlign: TextAlign.center,
                        style: Yazi.tebesir(14, renk: Renkler.metinSoluk, kalinlik: FontWeight.w400),
                      ),
                    ],
                    const Spacer(flex: 4),
                    FilledButton.icon(
                      onPressed: _isleniyor ? null : _guncelle,
                      icon: _isleniyor
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Renkler.metin),
                            )
                          : const Icon(Icons.system_update_rounded),
                      label: Text(Yazi.buyuk(ceviri('update.button'))),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Play kontrolünden açıldıysa önce Play'in tam ekran güncellemesi; başlatılamazsa (ya da sayfa sunucu sınırından
  // açıldıysa) Play sayfası; o da açılmazsa bağlantı mesajla gösterilir
  Future<void> _guncelle() async {
    if (_isleniyor) return;
    setState(() => _isleniyor = true);
    try {
      if (widget.playden && await ref.read(playGuncellemeDeposuProvider).hemenGuncelle()) return;
      final acildi = await ref.read(baglantiAciciProvider)(Uri.parse(playStoreLinki));
      if (!acildi && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ceviri('update.store_failed', {'link': playStoreLinki}))),
        );
      }
    } finally {
      if (mounted) setState(() => _isleniyor = false);
    }
  }
}
