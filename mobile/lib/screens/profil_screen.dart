import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
// KIŞ TEMASI: geçici, kış bitince silinecek
import '../dil/dil.dart';
import '../dil/dil_secimi.dart';
import '../kis/kis_temasi.dart';
import '../providers/auth_provider.dart';
import '../providers/hub_provider.dart';
import '../models/puan.dart';
import '../providers/liderlik_provider.dart';
import '../providers/reklam_provider.dart';
import '../services/hatirlatma.dart';
import '../theme/renkler.dart';
import '../theme/yazi.dart';
import '../widgets/kullanici_avatari.dart';
import 'istatistik_screen.dart';
import '../widgets/takma_ad_sayfasi.dart';
import '../widgets/tebesir.dart';

// Gizlilik politikasının yayınlandığı sayfa (repo kökündeki web_sitesi/, Firebase Hosting'deki footylore sitesi)
// Uygulama İngilizceyse İngilizce sayfa açılır.
String get gizlilikPolitikasiAdresi => 'https://footylore.web.app/${seciliDil == 'tr' ? 'gizlilik' : 'privacy'}';

// Profilim (hesap) sayfası: giriş yapılan hesap, çıkış, gizlilik politikası ve hesap silme (Google Play zorunluluğu).
// Ana kabuğun sağdaki sekmesidir, geri oku yoktur.
// Çıkış ya da silme sonrası oturum kapanınca uygulama giriş ekranına döner (main.dart oturumu dinler);
// üstte açık sayfa varsa o da kapanır ki giriş ekranının üstünde kalmasın.
class ProfilScreen extends ConsumerStatefulWidget {
  const ProfilScreen({super.key});

  @override
  ConsumerState<ProfilScreen> createState() => _ProfilScreenState();
}

class _ProfilScreenState extends ConsumerState<ProfilScreen> {
  bool _isleniyor = false;
  bool? _hatirlatmaAcik; // Cihazdan okununca dolar

  @override
  void initState() {
    super.initState();
    ref.read(hatirlatmaProvider).acikMi().then((acik) {
      if (mounted) setState(() => _hatirlatmaAcik = acik);
    }).catchError((_) {});
  }

  Future<void> _hatirlatmayiDegistir(bool acik) async {
    setState(() => _hatirlatmaAcik = acik);
    try {
      await ref.read(hatirlatmaProvider).ayarla(acik);
      // Açılınca bildirimler ana menüdeki seriyle yeniden kurulur
      if (acik) ref.invalidate(seriProvider);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final kullanici = ref.watch(kullaniciProvider);
    final profil = ref.watch(profilProvider).value;

    return Scaffold(
      appBar: AppBar(automaticallyImplyLeading: false, title: Text(Yazi.buyuk(ceviri('nav.profile')))),
      body: TahtaZemini(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              Row(
                children: [
                  KullaniciAvatari(kullanici: kullanici, yaricap: 28),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(kullanici?.ad ?? '', style: Yazi.baslik(22)),
                        if (kullanici?.eposta != null) ...[
                          const SizedBox(height: 2),
                          Text(kullanici!.eposta!, style: const TextStyle(color: Renkler.metinIkincil, fontSize: 14)),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              const Divider(color: Renkler.kenar, height: 1),
              // Sıralamada görünen ad (okunamazsa satır gösterilmez)
              if (profil != null)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: const Icon(Icons.badge_outlined, color: Renkler.metinIkincil),
                  title: Text(
                    ceviri('profile.nickname'),
                    style: const TextStyle(color: Renkler.metin, fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    profil.varsayilan ? ceviri('profile.nickname_default', {'name': profil.takmaAd}) : profil.takmaAd,
                    style: const TextStyle(color: Renkler.metinSoluk, fontSize: 13),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded, color: Renkler.metinSoluk),
                  onTap: _isleniyor ? null : () => _takmaAdiDegistir(profil),
                ),
              // Kendi bitmiş oyunlarının özeti (064). Kök navigasyonda açılır: alt menü görünmez, geri okuyla döner.
              _Satir(
                ikon: Icons.bar_chart_rounded,
                metin: ceviri('profile.statistics'),
                sonIkon: Icons.chevron_right_rounded,
                onTap: _isleniyor
                    ? null
                    : () => Navigator.of(context, rootNavigator: true)
                        .push(MaterialPageRoute<void>(builder: (_) => const IstatistikScreen())),
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: const Icon(Icons.language_rounded, color: Renkler.metinIkincil),
                title: Text(
                  ceviri('profile.language'),
                  style: const TextStyle(color: Renkler.metin, fontSize: 16, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  dilAdlari[ref.watch(dilProvider)]!,
                  style: const TextStyle(color: Renkler.metinSoluk, fontSize: 13),
                ),
                trailing: const Icon(Icons.chevron_right_rounded, color: Renkler.metinSoluk),
                onTap: _isleniyor ? null : _dilSec,
              ),
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                secondary: const Icon(Icons.notifications_outlined, color: Renkler.metinIkincil),
                title: Text(
                  ceviri('profile.reminder'),
                  style: const TextStyle(color: Renkler.metin, fontSize: 16, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  ceviri('profile.reminder_body'),
                  style: const TextStyle(color: Renkler.metinSoluk, fontSize: 13),
                ),
                activeThumbColor: Renkler.vurgu,
                value: _hatirlatmaAcik ?? true,
                onChanged: _hatirlatmaAcik == null || _isleniyor ? null : _hatirlatmayiDegistir,
              ),
              // KIŞ TEMASI: geçici, kış bitince silinecek
              const KarYagisiAyari(),
              // Sadece onay aracı gerekli dediğinde (AB, Birleşik Krallık, İsviçre)
              if (ref.watch(reklamIzniProvider).tercihGerekli)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: const Icon(Icons.ads_click_rounded, color: Renkler.metinIkincil),
                  title: Text(
                    ceviri('ad.preferences'),
                    style: const TextStyle(color: Renkler.metin, fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    ceviri('ad.preferences_body'),
                    style: const TextStyle(color: Renkler.metinSoluk, fontSize: 13),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded, color: Renkler.metinSoluk),
                  onTap: _isleniyor ? null : _reklamTercihleriniAc,
                ),
              _Satir(
                ikon: Icons.privacy_tip_outlined,
                metin: ceviri('profile.privacy'),
                sonIkon: Icons.open_in_new_rounded,
                onTap: _isleniyor ? null : _gizlilikPolitikasiniAc,
              ),
              _Satir(
                ikon: Icons.logout_rounded,
                metin: ceviri('profile.sign_out'),
                onTap: _isleniyor ? null : _cikisYap,
              ),
              const Divider(color: Renkler.kenar, height: 1),
              const SizedBox(height: 32),
              OutlinedButton.icon(
                onPressed: _isleniyor ? null : _hesabiSil,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Renkler.can,
                  side: const BorderSide(color: Renkler.can, width: 1.4),
                  minimumSize: const Size.fromHeight(50),
                ),
                icon: _isleniyor
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Renkler.can),
                      )
                    : const Icon(Icons.delete_forever_rounded),
                label: Text(ceviri('profile.delete_account')),
              ),
              const SizedBox(height: 10),
              Text(
                ceviri('profile.delete_note'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Renkler.metinSoluk, fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // 7 gün dolmadıysa sayfa açılmaz, ne zaman değiştirilebileceği yazılır
  Future<void> _takmaAdiDegistir(Profil profil) async {
    final tarih = profil.degistirilebilirTarih;
    if (!profil.degistirilebilir(DateTime.now()) && tarih != null) {
      _mesajGoster(ceviri('profile.nickname_change_date', {'date': tarihBicimle(tarih, 'format.date_day_month')}));
      return;
    }
    await takmaAdSayfasiniAc(context, mevcut: profil.varsayilan ? null : profil.takmaAd);
  }

  Future<void> _reklamTercihleriniAc() async {
    final acildi = await ref.read(reklamIzniProvider.notifier).tercihleriAc();
    if (!acildi && mounted) _mesajGoster(ceviri('ad.preferences_failed'));
  }

  Future<void> _gizlilikPolitikasiniAc() async {
    final adres = gizlilikPolitikasiAdresi;
    final acildi = await launchUrl(Uri.parse(adres), mode: LaunchMode.externalApplication)
        .catchError((_) => false);
    if (!acildi && mounted) _mesajGoster(ceviri('profile.link_failed', {'link': adres}));
  }

  Future<void> _cikisYap() async {
    final onay = await _onayIste(
      baslik: ceviri('profile.sign_out_title'),
      icerik: ceviri('profile.sign_out_body'),
      onayMetni: ceviri('profile.sign_out'),
    );
    if (!onay || !mounted) return;

    setState(() => _isleniyor = true);
    try {
      await ref.read(authServiceProvider).signOut();
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isleniyor = false);
      _mesajGoster(ceviri('profile.sign_out_failed'));
    }
  }

  Future<void> _dilSec() async {
    final dil = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final MapEntry(key: kod, value: ad) in dilAdlari.entries)
                ListTile(
                  title: Text(ad, style: Yazi.tebesir(20)),
                  selected: kod == seciliDil,
                  trailing: kod == seciliDil ? const Icon(Icons.check_rounded, color: Renkler.vurgu) : null,
                  onTap: () => Navigator.pop(context, kod),
                ),
            ],
          ),
        ),
      ),
    );
    if (dil != null && mounted) await ref.read(dilProvider.notifier).sec(dil);
  }

  // İki adımlı onay: önce ne olacağı, sonra son karar
  Future<void> _hesabiSil() async {
    final ilk = await _onayIste(
      baslik: ceviri('profile.delete_title'),
      icerik: ceviri('profile.delete_body'),
      onayMetni: ceviri('common.continue'),
    );
    if (!ilk || !mounted) return;

    final son = await _onayIste(
      baslik: ceviri('profile.delete_confirm_title'),
      icerik: ceviri('profile.delete_confirm_body'),
      onayMetni: ceviri('profile.delete_account'),
    );
    if (!son || !mounted) return;

    setState(() => _isleniyor = true);
    try {
      await ref.read(authServiceProvider).hesabimiSil();
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isleniyor = false);
      _mesajGoster(ceviri('profile.delete_failed'));
    }
  }

  Future<bool> _onayIste({required String baslik, required String icerik, required String onayMetni}) async {
    final onay = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Renkler.yuzey,
        title: Text(baslik),
        content: Text(icerik),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            style: TextButton.styleFrom(foregroundColor: Renkler.metinIkincil),
            child: Text(ceviri('common.cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Renkler.can),
            child: Text(onayMetni),
          ),
        ],
      ),
    );
    return onay ?? false;
  }

  void _mesajGoster(String mesaj) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mesaj)));
  }
}

class _Satir extends StatelessWidget {
  final IconData ikon;
  final String metin;
  final IconData? sonIkon;
  final VoidCallback? onTap;

  const _Satir({required this.ikon, required this.metin, this.sonIkon, this.onTap});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Icon(ikon, color: Renkler.metinIkincil),
      title: Text(metin, style: const TextStyle(color: Renkler.metin, fontSize: 16, fontWeight: FontWeight.w600)),
      trailing: sonIkon == null ? null : Icon(sonIkon, color: Renkler.metinSoluk, size: 18),
      onTap: onTap,
    );
  }
}
