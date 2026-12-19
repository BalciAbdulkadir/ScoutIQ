import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../dil/dil.dart';
import '../models/oyun_modu.dart';
import '../models/puan.dart';
import '../models/seri.dart';
// KIŞ TEMASI: geçici, kış bitince silinecek
import '../kis/kis_temasi.dart';
import '../providers/ana_sekme_provider.dart';
import '../providers/hub_provider.dart';
import '../providers/liderlik_provider.dart';
import '../services/hatirlatma.dart';
import '../theme/renkler.dart';
import '../theme/yazi.dart';
import '../widgets/bildirim_izni_sayfasi.dart';
import '../widgets/gunluk_kart.dart';
import '../widgets/izgara_zorluk_secimi.dart';
import '../widgets/oyun_karti.dart';
import '../widgets/logo.dart';
import '../widgets/takma_ad_sayfasi.dart';
import '../widgets/tebesir.dart';
import 'bingo_screen.dart';
import 'bonservis_screen.dart';
import 'game_screen.dart';
import 'kariyer_screen.dart';

// Ana Sayfa: oyun kutucukları. Ana kabuğun ilk sekmesidir (alt menünün üstünde bir sayfa olarak durur).
class HomeScreen extends ConsumerWidget {
  // Ana kabuk verir: açık sekmeye tekrar dokununca liste en üste kayar
  final ScrollController? kaydirma;

  const HomeScreen({super.key, this.kaydirma});

  Future<void> _modaTiklandi(BuildContext context, WidgetRef ref, OyunModu mod) async {
    // Her oyunda önce zorluk seçilir (bugün bir zorluk açıldıysa o açılır). Izgara'da zorluktan sonra süre de seçilir.
    final Widget Function(String oyunTipi, int? sure)? ekran = switch (mod.tip) {
      'kesisim' => (oyunTipi, sure) => GameScreen(oyunTipi: oyunTipi, sure: sure),
      'bonservis' => (oyunTipi, sure) => BonservisScreen(oyunTipi: oyunTipi, sure: sure),
      'bingo' => (oyunTipi, sure) => BingoScreen(oyunTipi: oyunTipi, sure: sure),
      'kariyer' => (oyunTipi, sure) => KariyerScreen(oyunTipi: oyunTipi, sure: sure),
      _ => null,
    };
    if (mod.tip == 'izgara') return izgaraAc(context, ref);
    // Top 10'da kurallardan sonra canlı ya da cansız oynama seçilir
    if (mod.tip == 'top10') return top10Ac(context, ref, mod);
    if (ekran != null) {
      return mod.zorluklu ? zorlukluOyunuAc(context, ref, mod, ekran) : tekModluOyunuAc(context, ref, mod, ekran);
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(ceviri('home.game_not_ready', {'game': mod.baslik}))));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final oynananlar = ref.watch(bugunOynananlarProvider);
    final skorlar = oynananlar.hasValue ? oynananlar.requireValue : const <String, int>{};
    final kullanici = ref.watch(kullaniciProvider);
    final bugunkuIzgara = ref.watch(bugunkuIzgaraProvider).value;
    final bugunkuPuan = ref.watch(bugunkuPuanProvider).value ?? 0;
    final puanlar = ref.watch(bugunkuPuanlarProvider).value ?? const <String, int>{};
    final seriler = ref.watch(seriOyunlarProvider).value ?? const <String, int>{};
    final ayrintilar = ref.watch(seriAyrintilariProvider).value ?? const <String, SeriAyrintisi>{};

    // Seri ya da bugünkü sonuçlar değişince akşam hatırlatmaları yeniden kurulur
    ref.listen(seriProvider, (_, yeni) {
      final guncelSeri = yeni.value;
      if (guncelSeri == null) return;
      final bugunBitirdi = (ref.read(bugunOynananlarProvider).value ?? const {}).isNotEmpty;
      ref.read(hatirlatmaProvider).planla(seri: guncelSeri, bugunBitirdi: bugunBitirdi).catchError((_) {});
    });

    // Takma ad bildirildiği için sıfırlandıysa (041) açılışta yeni ad seçmesi istenir; ad seçilene kadar her açılışta
    ref.listen(profilProvider, (onceki, yeni) {
      if (yeni.value?.sifirlandi == true && onceki?.value?.sifirlandi != true) takmaAdSifirlandiPenceresi(context);
    });

    // Bildirim izni: bugün bir oyun bittiyse (ilk biten oyundan sonra) uygulamanın kendi sayfasıyla bir kez sorulur
    if (skorlar.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) bildirimIzniniSor(context, ref);
      });
    }

    // Zorluklu oyunun bugün açılmış zorluğu (yarım ya da bitmiş)
    BugunkuMod? bugunku(OyunModu mod) {
      if (mod.tip == 'izgara') {
        return bugunkuIzgara == null ? null : (zorluk: bugunkuIzgara.zorluk.index, bitti: bugunkuIzgara.bitti);
      }
      // Zorluk modu olmayan oyunda da (Bingo) bugünkü kayıt okunur: yarım kalan oyunda "Devam et" yazar
      return mod.tip != null && mod.durum == OyunDurumu.aktif ? ref.watch(bugunkuModProvider(mod.tip!)).value : null;
    }

    // Oynanabilenler önce, yakındakiler en sonda; hepsi tek bir ızgarada, kategorisiz
    final modlar = [
      ...oyunModlari.where((m) => m.durum != OyunDurumu.yakinda),
      ...oyunModlari.where((m) => m.durum == OyunDurumu.yakinda),
    ];

    // İlerleme oyun sayar: zorluklu bir oyunda herhangi bir zorluk bittiyse o oyun bugünlük bitmiştir
    final aktifModlar = oyunModlari.where((m) => m.durum == OyunDurumu.aktif).toList();
    final tamamlanan = aktifModlar.where((m) => m.oyunTipleri.any(skorlar.containsKey)).length;

    final kutucuklar = [
      for (final mod in modlar)
        _kutucuk(context, ref, mod, skorlar, puanlar, seriler[mod.tip] ?? 0, ayrintilar[mod.tip]?.korumaHazir ?? false,
            bugunku(mod)),
    ];

    // Ana menüde AppBar yok: durum çubuğu simgelerinin koyu zeminde açık renk olduğunu kendimiz söylüyoruz
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: TahtaZemini(
          child: SafeArea(
            child: RefreshIndicator(
              color: Renkler.vurgu,
              backgroundColor: Renkler.yuzey,
              onRefresh: () {
                ref.invalidate(bugunkuModProvider);
                ref.invalidate(bugunkuIzgaraProvider);
                return ref.refresh(bugunOynananlarProvider.future);
              },
              child: ListView(
                controller: kaydirma,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 32),
                children: [
                  const _UstBar(),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Text(
                          kullanici != null ? ceviri('home.hello_name', {'name': kullanici.ilkAd}) : ceviri('home.hello'),
                          style: Yazi.tebesir(26, kalinlik: FontWeight.w400),
                        ),
                      ),
                      if (bugunkuPuan > 0) BugunkuPuanRozeti(puan: bugunkuPuan),
                    ],
                  ),
                  const SizedBox(height: 16),
                  GunlukSerit(tamamlanan: tamamlanan, toplam: aktifModlar.length),
                  const SizedBox(height: 18),
                  // İki sütunlu ızgara: yan yana iki kutucuk aynı boyda durur
                  for (var i = 0; i < kutucuklar.length; i += 2)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: kutucuklar[i]),
                            const SizedBox(width: 10),
                            Expanded(child: i + 1 < kutucuklar.length ? kutucuklar[i + 1] : const SizedBox()),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 14),
                  Text(
                    ceviri('home.midnight_note'),
                    textAlign: TextAlign.center,
                    style: Yazi.tebesir(15, renk: Renkler.metinSoluk, kalinlik: FontWeight.w400),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _kutucuk(
    BuildContext context,
    WidgetRef ref,
    OyunModu mod,
    Map<String, int> skorlar,
    Map<String, int> puanlar,
    int seri,
    bool korumaHazir,
    BugunkuMod? bugunku,
  ) {
    if (mod.zorluklu) {
      // Zorluklu oyunda günde tek zorluk oynanır: bugün açılan zorluk kutucukta gösterilir.
      // Yarım kalan oyunda "Devam et", bitmiş oyunda o zorluğun skoru yazar.
      final altTipler = mod.altTipler!;
      final devamEdiyor = bugunku != null && !bugunku.bitti;
      final oynanan = devamEdiyor ? -1 : altTipler.indexWhere(skorlar.containsKey);
      return OyunKarti(
        mod: mod,
        bugunkuSkor: oynanan >= 0 ? skorlar[altTipler[oynanan]] : null,
        bugunkuPuan: oynanan >= 0 ? puanlar[altTipler[oynanan]] : null,
        seri: seri,
        korumaHazir: korumaHazir,
        oynananZorluk: oynanan >= 0 ? zorlukAdlari[oynanan] : (bugunku != null ? zorlukAdlari[bugunku.zorluk] : null),
        devamEdiyor: devamEdiyor,
        onTap: () => _modaTiklandi(context, ref, mod),
      );
    }
    return OyunKarti(
      mod: mod,
      bugunkuSkor: skorlar[mod.tip],
      bugunkuPuan: puanlar[mod.tip],
      seri: seri,
      korumaHazir: korumaHazir,
      devamEdiyor: bugunku != null && !bugunku.bitti,
      onTap: () => _modaTiklandi(context, ref, mod),
    );
  }
}

// Solda logo. Sıralama ve profil alt menüdedir; sağ üstte (kış boyunca) kar düğmesi durur.
class _UstBar extends StatelessWidget {
  const _UstBar();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        FootyLoreLogo(),
        Spacer(),
        // KIŞ TEMASI: geçici, kış bitince silinecek
        KarDugmesi(),
      ],
    );
  }
}

// Bugün biten oyunların puan toplamı, tebeşirle "⭐ 316". Dokununca sıralama "Bugün" sekmesiyle açılır.
class BugunkuPuanRozeti extends ConsumerWidget {
  final int puan;

  const BugunkuPuanRozeti({super.key, required this.puan});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Semantics(
      button: true,
      label: ceviri('home.today_points_semantics', {'count': puan}),
      child: ExcludeSemantics(
        child: InkWell(
          onTap: () => liderligiAc(ref, donem: LiderlikDonemi.gun),
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.only(left: 12, bottom: 4),
            child: Text('⭐ ${binlik(puan)}', style: Yazi.tebesir(22, renk: Renkler.vurgu)),
          ),
        ),
      ),
    );
  }
}
