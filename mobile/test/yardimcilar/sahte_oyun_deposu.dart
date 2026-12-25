import 'dart:async';

import 'package:mobile/models/bingo.dart';
import 'package:mobile/models/bonservis_sorusu.dart';
import 'package:mobile/models/devam_teklifi.dart';
import 'package:mobile/models/gunluk_kiyas.dart';
import 'package:mobile/models/kesisim.dart';
import 'package:mobile/models/nadirlik.dart';
import 'package:mobile/models/istatistik.dart';
import 'package:mobile/models/izgara.dart';
import 'package:mobile/models/kariyer.dart';
import 'package:mobile/models/oyun_paketi.dart';
import 'package:mobile/models/oyuncu_oneri.dart';
import 'package:mobile/models/puan.dart';
import 'package:mobile/models/top10.dart';
import 'package:mobile/services/oyun_deposu.dart';

// Testler için bellekte çalışan depo. Supabase'e bağlanmaz, yapılan çağrıları kaydeder.
// oyunAc, 040_oyun_ac.sql'deki oyun_ac fonksiyonunun basit bir kopyasıdır: kayıt yoksa açar ve seçilen süreyi başlatır,
// açık oyunda sırası gelmemiş soruları ve Bingo'da görülmemiş oyuncuları göndermez.
class SahteOyunDeposu implements OyunDeposu {
  @override
  String? kullaniciId = 'kullanici-1';

  String tarih = '2026-10-23';
  bool oyunYuklemeHataVerir = false;
  // oyunAc'ın fırlatacağı hata (ör. sunucunun PostgrestException'ı); null: hata yok
  Object? oyunAcHatasi;

  // Kullanıcının o günkü kaydı: {'skor': int, 'durum': String}
  Map<String, dynamic>? kayit;
  // Kayıttaki ilerleme (cevaplanan sorular)
  List<Map<String, dynamic>> ilerleme = [];

  // Kesişim/Bonservis/Bingo süresi: başlatılan toplam süre ve sunucuya göre kalan süre (saniye). null: süresiz.
  int? oyunSureToplam;
  int? oyunSureKalan;

  // oyunAc yeni kayıt açarken kullanıcı bu oyunu bugün başka bir zorlukta oynamış gibi davranılsın mı
  bool baskaModOynandi = false;

  Map<String, dynamic>? oyun = {
    'id': 'oyun-1',
    'soru_verisi': [
      for (var i = 0; i < 5; i++)
        {'kulup_a': 'Kulüp A$i', 'kulup_b': 'Kulüp B$i', 'zorluk': i < 2 ? 'kolay' : (i < 4 ? 'orta' : 'zor')},
    ],
  };

  List<OyuncuOneri> oneriler = const [
    OyuncuOneri(id: 'o-1', isim: 'Arda Güler'),
    OyuncuOneri(id: 'o-2', isim: 'Mesut Özil'),
  ];

  // Doğru kabul edilecek oyuncu ID'leri
  Set<String> dogruCevaplar = {'o-1'};
  bool cevapKontrolHataVerir = false;

  // Doluysa cevap kontrolü bu Completer tamamlanana kadar bekler (çift gönderim testleri için)
  Completer<void>? cevapKontrolBekletici;

  // Oyun bitince sunucunun döndüreceği örnek doğru cevaplar: soru index'i -> oyuncu
  Map<int, String> ornekCevaplar = {
    for (var i = 0; i < 5; i++) i: 'Doğru Oyuncu $i',
  };
  bool ornekCevaplarHataVerir = false;
  int ornekCevaplarSayisi = 0;

  // Doluysa sunucunun skoru yazması (Kesişim cevabı, Bonservis tahmini, oyunu bitirme) bu Completer tamamlanana kadar bekler
  Completer<void>? skorYazBekletici;
  bool skorYazHataVerir = false;
  // Bonservis: sunucunun bonservisBedelleri ile döndürdüğü bedeller sorulsun mu
  int bonservisBedelIstekSayisi = 0;
  int oyunuBitirSayisi = 0;

  // Izgara: oyuncu ID'si -> yerleşeceği hücre. Listede olmayan oyuncu yanlış sayılır.
  Map<String, int> izgaraHucreleri = {'o-1': 4};
  // Birden fazla hücreye uyan oyuncular: oyuncu ID'si -> uyduğu hücreler (izgaraHucreleri'nin yerine geçer).
  // Sunucu gibi: birden fazla boş hücreye uyuyorsa kutu sorulur, seçilen hücre gönderilince oraya yerleşir.
  Map<String, List<int>> izgaraCokluHucreler = {};
  // Gönderilen tahminler: (oyuncu ID'si, seçilen hücre)
  final List<(String, int?)> izgaraGonderilenler = [];
  // Sunucudaki tahminler (uygulama yeniden açılınca okunur)
  List<IzgaraTahmini> izgaraTahminListesi = [];
  bool izgaraTahminHataVerir = false;
  int izgaraPesSayisi = 0;
  Map<int, IzgaraOyuncusu> izgaraOrnekleri = {
    for (var i = 0; i < 9; i++) i: IzgaraOyuncusu(isim: 'Örnek Oyuncu $i', fotoUrl: 'https://foto.test/$i.jpg'),
  };

  // Izgara süresi: başlatılan toplam süre ve sunucuya göre kalan süre (saniye). null: süresiz.
  int? izgaraSureToplam;
  int? izgaraSureKalan;
  // Doluysa sunucu süre dolmuş gibi tahmini reddeder
  bool izgaraSuresiDoldu = false;
  // 060_izgara_yanlis_ceza.sql çalıştırılmış sunucu: süreli tahtada yanlış tahmin 2 saniye götürür, dönüşte 'kalan' var.
  // false: eski sunucu (kalan dönmez, ceza yok)
  bool izgaraCezaVar = false;
  int? get _izgaraKalan => izgaraCezaVar && izgaraSureToplam != null ? (izgaraSureKalan ?? izgaraSureToplam) : null;

  // Kulüp ID'si -> logo (Kesişim'de logosu olmayan eski sorular için)
  Map<String, String> logolar = {};
  int logoIstekSayisi = 0;

  // Bingo: destedeki sıra (1'den) -> oyuncunun uyduğu kutular. Listede olmayan oyuncu hiçbir kutuya uymaz.
  Map<int, List<int>> bingoEslesmeleri = {1: [0], 2: [5, 6]};
  int bingoDesteBoyutu = 16;
  int bingoKutuSayisi = 12;
  // Sunucudaki hamleler (uygulama yeniden açılınca okunur)
  List<BingoHamlesi> bingoHamleListesi = [];
  bool bingoHamleHataVerir = false;
  // Doluysa sunucu süre dolmuş gibi hamleyi reddeder
  bool bingoSuresiDoldu = false;
  int bingoPesSayisi = 0;
  final List<({int sira, int? hucre})> bingoHamleIstekleri = [];
  Map<int, BingoOyuncusu> bingoOrnekleri = {
    for (var i = 0; i < 12; i++) i: BingoOyuncusu(isim: 'Örnek Oyuncu $i'),
  };

  // Top 10: listedeki cevaplar, sıra -> (cevap ID'si, cevap). Listede olmayan cevap yanlış sayılır. Son 10'da aynı
  // cevap birden fazla satırda olabilir (055).
  Map<int, (String, Top10Oyuncusu)> top10Listesi = {
    3: ('o-1', const Top10Oyuncusu(isim: 'Arda Güler', deger: '30 M€')),
    for (var i = 1; i <= 10; i++)
      if (i != 3) i: ('liste-$i', Top10Oyuncusu(isim: 'Liste Oyuncusu $i', deger: '${20 - i} M€')),
  };
  // Sunucudaki tahminler (uygulama yeniden açılınca okunur). sira: tahminin doldurduğu ilk satır, null ise yanlış.
  List<Top10Tahmini> top10TahminListesi = [];
  // Bir tahminin ilk satırından sonra doldurduğu satırlar (055, top10_tahmin_siralari). Dolan satırlar = bunlar +
  // tahminlerin sira'ları.
  Set<int> top10EkSiralar = {};
  // 055'ten önceki sunucu: top10_cevaplar bulundu alanını göndermez
  bool top10EskiSunucu = false;
  // Teknik direktör ve kulüp aramalarının sonuçları (teknik_direktor_ara, kulup_ara)
  List<OyuncuOneri> hocaOnerileri = const [];
  List<OyuncuOneri> kulupOnerileri = const [];
  final List<(Top10CevapTipi, String)> top10AramaIstekleri = [];
  final List<(Top10CevapTipi, String)> top10TahminIstekleri = [];
  bool top10TahminHataVerir = false;
  int top10PesSayisi = 0;
  // Kayıt cansız açıldı (045): yanlış tahmin can götürmez, kalan can null döner. oyunAc yeni kayıtta yazar.
  bool top10Cansiz = false;

  // Ödüllü reklam (070). acikTeklif: oyunAc'ın döndürdüğü süren teklif. odulAlindi: bu oyunda ödül alınmış.
  // hamleTeklifi: ceza süreyi ya da yanlış tahmin canları bitirince, reklam hazırsa oyunu bitirmek yerine dönen teklif.
  DevamTeklifi? acikTeklif;
  bool odulAlindi = false;
  DevamTeklifi? hamleTeklifi;
  final List<bool> reklamHazirIstekleri = []; // Izgara, Bingo ve Top 10 hamleleriyle gelen reklamHazir

  DevamTeklifi? _teklifAc(bool reklamHazir) {
    if (!reklamHazir || odulAlindi) return null;
    final teklif = hamleTeklifi;
    hamleTeklifi = null; // Oyun başına bir kez
    return teklif;
  }

  // Çağrı kayıtları
  final List<({String oyunTipi, int? sure, bool cansiz})> acilisIstekleri = []; // oyunAc çağrıları
  int kayitAcSayisi = 0; // oyunAc'ın açtığı yeni kayıtlar
  int cevapKontrolSayisi = 0;
  final List<String> arananlar = [];
  // Sunucunun yazdığı skorlar (034_skor_sunucuda.sql: skor artık sadece sunucuda yazılır)
  final List<({int skor, bool bitti})> yazilanSkorlar = [];
  final List<String> istenenOyunTipleri = []; // oyunAc ile istenen oyun tipleri
  final List<String> acilanKayitTipleri = []; // oyunAc'ın yeni kayıt açtığı oyun tipleri

  @override
  Future<String> oyunTarihi() async => tarih;

  @override
  Future<OyunPaketi> oyunAc(String oyunTipi, {int? sure, bool cansiz = false}) async {
    istenenOyunTipleri.add(oyunTipi);
    acilisIstekleri.add((oyunTipi: oyunTipi, sure: sure, cansiz: cansiz));
    if (oyunYuklemeHataVerir) throw Exception('bağlantı yok');
    if (oyunAcHatasi case final hata?) throw hata;
    final oyun = this.oyun;
    if (oyun == null) return OyunPaketi(durum: OyunPaketiDurumu.yok, tarih: tarih);

    final izgara = oyunTipi.startsWith('izgara');
    var yeni = false;
    if (kayit == null) {
      if (baskaModOynandi) throw BaskaModOynandi();
      kayitAcSayisi++;
      acilanKayitTipleri.add(oyunTipi);
      kayit = {'skor': 0, 'durum': 'basladi'};
      yeni = true;
      if (cansiz) top10Cansiz = true;
      // Süre kayıtla aynı anda başlar
      if (sure != null && izgara) {
        izgaraSureToplam = sure;
        izgaraSureKalan = sure;
      } else if (sure != null) {
        oyunSureToplam = sure;
        oyunSureKalan = sure;
      }
    }

    final toplam = izgara ? izgaraSureToplam : oyunSureToplam;
    final kalan = toplam == null ? null : (izgara ? izgaraSureKalan : oyunSureKalan) ?? toplam;
    var sureDoldu = false;
    if (kayit!['durum'] == 'basladi' && kalan != null && kalan <= 0) {
      // Oyun kapalıyken süre dolmuş: kayıt kapatılır
      kayit = {...kayit!, 'durum': 'tamamlandi'};
      sureDoldu = true;
    }
    final acik = kayit!['durum'] == 'basladi';

    Object? veri = oyun['soru_verisi'];
    int? soruSayisi;
    int? siradaki;
    if (veri is List) {
      soruSayisi = veri.length;
      if (acik) veri = [for (final soru in veri.take(ilerleme.length + 1)) _bedelsiz(soru)];
    } else if (oyunTipi.startsWith('bingo') && veri is Map<String, dynamic> && acik) {
      siradaki = _bingoSiradaki;
      final gorulen = {for (final h in bingoHamleListesi) h.oyuncu, ?siradaki};
      final deste = veri['oyuncular'] as List;
      veri = {
        ...veri,
        'oyuncular': [for (var i = 0; i < deste.length; i++) gorulen.contains(i + 1) ? deste[i] : null],
      };
    }

    return OyunPaketi(
      durum: acik ? OyunPaketiDurumu.acik : OyunPaketiDurumu.bitti,
      yeni: yeni,
      oyunId: oyun['id'] as String,
      tarih: tarih,
      skor: _kayitSkoru,
      ilerleme: ilerleme,
      sure: toplam,
      kalan: sureDoldu ? 0 : kalan,
      sureDoldu: sureDoldu,
      soruSayisi: soruSayisi,
      siradaki: siradaki,
      soruVerisi: veri,
      cansiz: top10Cansiz,
      teklif: acik ? acikTeklif : null,
      odulAlindi: odulAlindi,
      ipucu: acik && oyunTipi.startsWith('kariyer') ? _kariyerIpucuVerisi(ilerleme.length) : null,
    );
  }

  // Kariyer (067): soru index'i -> açılmış ipucu seviyesi (1–2). Doğru cevaplar dogruCevaplar'dan.
  Map<int, int> kariyerIpucuSeviyeleri = {};
  final List<int> kariyerIpucuIstekleri = [];
  final List<String?> kariyerCevapIstekleri = [];

  Map<String, dynamic>? _kariyerIpucuVerisi(int soruIndex) {
    final seviye = kariyerIpucuSeviyeleri[soruIndex];
    if (seviye == null) return null;
    return {
      'seviye': seviye,
      'uyruk': 'Arjantin',
      'bayrak_url': 'https://flagcdn.com/w160/ar.png',
      'dogum_yili': 1987,
      'bas_harfler': seviye >= 2 ? 'L. M.' : null,
    };
  }

  // 067'deki kariyer_ipucu fonksiyonunun basit bir kopyası
  @override
  Future<KariyerIpucuSonucu> kariyerIpucu({required String oyunId, required int soruIndex}) async {
    kariyerIpucuIstekleri.add(soruIndex);
    if (skorYazHataVerir) throw Exception('bağlantı yok');
    if (kayit?['durum'] != 'basladi') throw OyunAcikDegil();
    if (_sureDolduysaKapat()) return const KariyerIpucuSonucu(ipucu: KariyerIpucu.yok, sureDoldu: true);
    if (soruIndex != ilerleme.length) throw Exception('Sıra hatalı');
    kariyerIpucuSeviyeleri[soruIndex] = ((kariyerIpucuSeviyeleri[soruIndex] ?? 0) + 1).clamp(1, 2);
    return KariyerIpucuSonucu.fromJson({..._kariyerIpucuVerisi(soruIndex)!, 'sure_doldu': false});
  }

  // 067'deki kariyer_cevap fonksiyonunun basit bir kopyası. oyuncuId null: "Bilmiyorum".
  @override
  Future<KariyerCevapSonucu> kariyerCevap({required String oyunId, required int soruIndex, String? oyuncuId}) async {
    cevapKontrolSayisi++;
    kariyerCevapIstekleri.add(oyuncuId);
    if (cevapKontrolBekletici != null) await cevapKontrolBekletici!.future;
    if (cevapKontrolHataVerir) throw Exception('bağlantı yok');
    if (skorYazHataVerir) throw Exception('bağlantı yok');
    if (kayit?['durum'] != 'basladi') throw OyunAcikDegil();

    if (_sureDolduysaKapat()) return KariyerCevapSonucu(dogru: false, skor: _kayitSkoru, bitti: true, sureDoldu: true);
    if (soruIndex != ilerleme.length) throw Exception('Sıra hatalı');

    final dogru = oyuncuId != null && dogruCevaplar.contains(oyuncuId);
    final isim = oyuncuId == null
        ? null
        : oneriler.firstWhere((o) => o.id == oyuncuId, orElse: () => OyuncuOneri(id: oyuncuId, isim: oyuncuId)).isim;
    final skor = _kayitSkoru + (dogru ? 2 : 0);
    final dogruIsim = 'Doğru Oyuncu $soruIndex';
    ilerleme = [
      ...ilerleme,
      {'dogru': dogru, 'cevap': isim, 'ipucu': kariyerIpucuSeviyeleri[soruIndex] ?? 0, 'dogru_isim': dogruIsim, 'dogru_foto': null},
    ];
    final bitti = ilerleme.length >= _soruSayisi;
    _skoruYaz(skor, bitti);
    return KariyerCevapSonucu(
        dogru: dogru, dogruIsim: dogruIsim, skor: skor, bitti: bitti, siradakiSoru: _siradakiSoru(bitti));
  }

  // bitmis_oyun_sorulari (042): oyun id'siyle okunur, hiçbir şey açmaz. Gece yarısını geçen testlerde yeni günün oyunu
  // `oyun`a konur, eski günün soruları gecmisOyunlar'dan okunur (oyun id -> soru verisi).
  final Map<String, Object?> gecmisOyunlar = {};
  final List<String> bitmisOyunIstekleri = [];
  bool bitmisOyunHataVerir = false;

  @override
  Future<List<dynamic>?> bitmisOyunSorulari(String oyunId) async {
    bitmisOyunIstekleri.add(oyunId);
    if (bitmisOyunHataVerir) throw Exception('bağlantı yok');
    if (kayit?['durum'] != 'tamamlandi') return null;
    final veri = oyun?['id'] == oyunId ? oyun!['soru_verisi'] : gecmisOyunlar[oyunId];
    return veri is List ? veri : null;
  }

  // Gece yarısı: gün değişir, bugünün oyunu artık başka bir oyundur. Önceki günün soruları gecmisOyunlar'da kalır.
  void geceYarisiGecti() {
    final eski = oyun;
    if (eski != null) gecmisOyunlar[eski['id'] as String] = eski['soru_verisi'];
    tarih = '2026-10-24';
    oyun = {
      'id': 'oyun-yeni-gun',
      'soru_verisi': [
        for (var i = 0; i < 5; i++) {'kulup_a': 'Yeni Gün A$i', 'kulup_b': 'Yeni Gün B$i'},
      ],
    };
  }

  // Açık oyunda sağdaki oyuncunun bedeli gönderilmez (eski Bonservis soruları)
  static Object? _bedelsiz(Object? soru) =>
      soru is Map<String, dynamic> ? ({...soru}..remove('oyuncu_b_bonservis')) : soru;

  // Sıradaki soru (cevaplanan soru sayısı kadar ilerlemiş): oyun bitmediyse
  Map<String, dynamic>? _siradakiSoru(bool bitti) {
    final sorular = (oyun?['soru_verisi'] as List?) ?? const [];
    if (bitti || ilerleme.length >= sorular.length) return null;
    return _bedelsiz(sorular[ilerleme.length]) as Map<String, dynamic>?;
  }

  @override
  Future<List<OyuncuOneri>> oyuncuAra(String metin) async {
    arananlar.add(metin);
    return oneriler;
  }

  // Sunucunun açık kaydı alması: kayıt yoksa ya da kapalıysa OyunAcikDegil; süre dolduysa kaydı kapatır (acik_kaydi_al)
  bool _sureDolduysaKapat() {
    if (kayit?['durum'] != 'basladi') throw OyunAcikDegil();
    if (oyunSureKalan != null && oyunSureKalan! <= 0) {
      kayit = {...kayit!, 'durum': 'tamamlandi'};
      return true;
    }
    return false;
  }

  void _skoruYaz(int skor, bool bitti) {
    yazilanSkorlar.add((skor: skor, bitti: bitti));
    kayit = {'skor': skor, 'durum': bitti ? 'tamamlandi' : 'basladi'};
  }

  int get _kayitSkoru => (kayit?['skor'] as int?) ?? 0;

  int get _soruSayisi => ((oyun?['soru_verisi'] as List?) ?? const []).length;

  // Kesişim'e gönderilen cevaplar, sırayla; null: "Bilmiyorum"
  final List<String?> kesisimCevapIstekleri = [];

  // 072_kesisim_gec.sql'deki kesisim_cevap fonksiyonunun basit bir kopyası. oyuncuId null: "Bilmiyorum".
  @override
  Future<KesisimCevapSonucu> kesisimCevap({required String oyunId, required int soruIndex, String? oyuncuId}) async {
    cevapKontrolSayisi++;
    kesisimCevapIstekleri.add(oyuncuId);
    if (cevapKontrolBekletici != null) await cevapKontrolBekletici!.future;
    if (cevapKontrolHataVerir) throw Exception('bağlantı yok');
    if (skorYazBekletici != null) await skorYazBekletici!.future;
    if (skorYazHataVerir) throw Exception('bağlantı yok');

    if (_sureDolduysaKapat()) return KesisimCevapSonucu(dogru: false, skor: _kayitSkoru, bitti: true, sureDoldu: true);
    if (soruIndex != ilerleme.length) throw Exception('Sıra hatalı');

    final dogru = oyuncuId != null && dogruCevaplar.contains(oyuncuId);
    final skor = _kayitSkoru + (dogru ? 2 : 0);
    ilerleme = [
      ...ilerleme,
      if (oyuncuId == null)
        {'dogru': false, 'cevap': null, 'gecildi': true}
      else
        {
          'dogru': dogru,
          'cevap': oneriler.firstWhere((o) => o.id == oyuncuId, orElse: () => OyuncuOneri(id: oyuncuId, isim: oyuncuId)).isim,
        },
    ];
    final bitti = ilerleme.length >= _soruSayisi;
    _skoruYaz(skor, bitti);
    return KesisimCevapSonucu(dogru: dogru, skor: skor, bitti: bitti, siradakiSoru: _siradakiSoru(bitti));
  }

  // 034_skor_sunucuda.sql'deki bonservis_tahmin fonksiyonunun basit bir kopyası. Bedeller soru verisinden okunur.
  @override
  Future<BonservisTahminSonucu> bonservisTahmin({required String oyunId, required int soruIndex, required bool dahaFazla}) async {
    if (skorYazBekletici != null) await skorYazBekletici!.future;
    if (skorYazHataVerir) throw Exception('bağlantı yok');

    if (_sureDolduysaKapat()) return BonservisTahminSonucu(dogru: false, skor: _kayitSkoru, bitti: true, sureDoldu: true);
    if (soruIndex != ilerleme.length) throw Exception('Sıra hatalı');

    final soru = (oyun!['soru_verisi'] as List)[soruIndex] as Map<String, dynamic>;
    final referans = (soru['oyuncu_a_bonservis'] as num).toInt();
    final rakip = _rakipBedeli(soruIndex)!;
    final dogru = dahaFazla == (rakip > referans);
    final skor = _kayitSkoru + (dogru ? 2 : 0);
    ilerleme = [...ilerleme, {'dogru': dogru}];
    final bitti = ilerleme.length >= _soruSayisi;
    _skoruYaz(skor, bitti);
    return BonservisTahminSonucu(
        dogru: dogru, rakipBonservis: rakip, skor: skor, bitti: bitti, siradakiSoru: _siradakiSoru(bitti));
  }

  // Sunucudaki bonservis_cevaplari tablosu: testler doldurmazsa soru verisindeki eski usul bedel kullanılır
  Map<int, int> bonservisCevaplari = {};

  int? _rakipBedeli(int soruIndex) {
    final soru = (oyun!['soru_verisi'] as List)[soruIndex] as Map<String, dynamic>;
    return bonservisCevaplari[soruIndex] ?? (soru['oyuncu_b_bonservis'] as num?)?.toInt();
  }

  @override
  Future<Map<int, int>> bonservisBedelleri(String oyunId) async {
    bonservisBedelIstekSayisi++;
    final kadar = kayit?['durum'] == 'tamamlandi' ? _soruSayisi : ilerleme.length;
    return {
      for (var i = 0; i < kadar; i++)
        if (_rakipBedeli(i) != null) i: _rakipBedeli(i)!,
    };
  }

  @override
  Future<void> oyunuBitir(String oyunId) async {
    oyunuBitirSayisi++;
    if (skorYazBekletici != null) await skorYazBekletici!.future;
    if (skorYazHataVerir) throw Exception('bağlantı yok');
    if (kayit?['durum'] != 'basladi') return;
    _skoruYaz(_kayitSkoru, true);
  }

  @override
  Future<Map<int, String>> kesisimOrnekCevaplar(String oyunId) async {
    ornekCevaplarSayisi++;
    if (ornekCevaplarHataVerir) throw Exception('bağlantı yok');
    // Gerçek sunucu gibi: oyun bitmeden cevap vermez
    if (kayit?['durum'] != 'tamamlandi') return {};
    return ornekCevaplar;
  }

  @override
  Future<List<IzgaraTahmini>> izgaraTahminleri(String oyunId) async => izgaraTahminListesi;

  @override
  Future<IzgaraTahminSonucu> izgaraTahmin(
      {required String oyunId, required String oyuncuId, int? hucre, bool reklamHazir = false}) async {
    reklamHazirIstekleri.add(reklamHazir);
    if (izgaraTahminHataVerir) throw Exception('bağlantı yok');
    izgaraGonderilenler.add((oyuncuId, hucre));
    final isim = oneriler.firstWhere((o) => o.id == oyuncuId).isim;
    final dolu = izgaraTahminListesi.where((t) => t.hucre != null).length;

    if (izgaraSuresiDoldu) {
      kayit = {'skor': dolu, 'durum': 'tamamlandi'};
      return IzgaraTahminSonucu(
          dogru: false, sureDoldu: true, oyuncuIsim: isim, skor: dolu, bitti: true);
    }

    if (izgaraTahminListesi.any((t) => t.oyuncuIsim == isim)) {
      return IzgaraTahminSonucu(
        dogru: false, tekrar: true, oyuncuIsim: isim, skor: dolu, bitti: false, kalan: _izgaraKalan);
    }

    // Oyuncunun uyduğu boş hücreler
    final uyanlar = izgaraCokluHucreler[oyuncuId] ??
        [if (izgaraHucreleri[oyuncuId] != null) izgaraHucreleri[oyuncuId]!];
    final boslar = uyanlar.where((h) => !izgaraTahminListesi.any((t) => t.hucre == h)).toList();
    int? yer;
    if (hucre != null) {
      if (!boslar.contains(hucre)) throw Exception('Kutu uygun değil');
      yer = hucre;
    } else if (boslar.length > 1) {
      return IzgaraTahminSonucu(
          dogru: false, secim: true, secenekler: boslar, oyuncuIsim: isim, skor: dolu, bitti: false, kalan: _izgaraKalan);
    } else {
      yer = boslar.isEmpty ? null : boslar.first;
    }
    final bos = yer != null;
    izgaraTahminListesi = [
      ...izgaraTahminListesi,
      IzgaraTahmini(sira: izgaraTahminListesi.length + 1, oyuncuIsim: isim, hucre: yer),
    ];
    final skor = dolu + (bos ? 1 : 0);
    // Tahmin hakkı sınırı yoktur: oyun dokuz kutu dolunca ya da ceza süreyi bitirince biter
    var bitti = skor == 9;
    var cezaBitirdi = false;
    DevamTeklifi? teklif;
    if (!bos && _izgaraKalan != null) {
      izgaraSureKalan = (_izgaraKalan! - 2).clamp(0, izgaraSureToplam!);
      if (izgaraSureKalan == 0) {
        teklif = _teklifAc(reklamHazir);
        if (teklif == null) bitti = cezaBitirdi = true;
      }
    }
    kayit = {'skor': skor, 'durum': bitti ? 'tamamlandi' : 'basladi'};
    return IzgaraTahminSonucu(
        dogru: bos,
        hucre: yer,
        oyuncuIsim: isim,
        skor: skor,
        bitti: bitti,
        sureDoldu: cezaBitirdi,
        kalan: _izgaraKalan,
        teklif: teklif);
  }

  @override
  Future<int> izgaraPesEt(String oyunId) async {
    izgaraPesSayisi++;
    final skor = izgaraTahminListesi.where((t) => t.hucre != null).length;
    kayit = {'skor': skor, 'durum': 'tamamlandi'};
    return skor;
  }

  @override
  Future<Map<int, IzgaraOyuncusu>> izgaraOrnekCevaplar(String oyunId) async {
    if (kayit?['durum'] != 'tamamlandi') return {};
    return izgaraOrnekleri;
  }

  // Nadirlik ve kutu oranları (062): null ise sunucuda fonksiyon yokmuş gibi hata verir
  IzgaraNadirlik? nadirlik;
  BingoKutuOranlari? kutuOranlari;
  int nadirlikIstekSayisi = 0;

  @override
  Future<IzgaraNadirlik> izgaraNadirlik(String oyunId) async {
    nadirlikIstekSayisi++;
    if (kayit?['durum'] != 'tamamlandi') throw Exception('Oyun bitmedi');
    return nadirlik ?? (throw Exception('izgara_nadirlik yok'));
  }

  @override
  Future<BingoKutuOranlari> bingoKutuOranlari(String oyunId) async {
    if (kayit?['durum'] != 'tamamlandi') throw Exception('Oyun bitmedi');
    return kutuOranlari ?? (throw Exception('bingo_kutu_oranlari yok'));
  }

  // İstatistiklerim (064): null ise sunucuda fonksiyon yokmuş gibi hata verir
  Istatistikler? istatistikler;
  int istatistikIstekSayisi = 0;

  @override
  Future<Istatistikler> istatistiklerim() async {
    istatistikIstekSayisi++;
    return istatistikler ?? (throw Exception('istatistiklerim yok'));
  }

  // Günlük kıyas (063): null ise sunucuda fonksiyon yokmuş gibi hata verir. Bekletici doluysa cevap onu bekler.
  GunlukKiyas? kiyas;
  Completer<void>? kiyasBekletici;
  final List<String> kiyasIstekleri = [];

  // Bugünkü bitmiş kaydın oyun kimliği: kayıt bitmişse oyun['id'], değilse null; hata verdirilebilir
  bool bugunkuOyunIdHataVerir = false;

  @override
  Future<String?> bugunkuBitmisOyunId(String oyunTipi) async {
    if (bugunkuOyunIdHataVerir) throw Exception('bağlantı yok');
    if (kayit?['durum'] != 'tamamlandi') return null;
    return oyun?['id'] as String?;
  }

  @override
  Future<GunlukKiyas> gunlukKiyas(String oyunId) async {
    kiyasIstekleri.add(oyunId);
    await kiyasBekletici?.future;
    return kiyas ?? (throw Exception('gunluk_kiyas yok'));
  }

  @override
  Future<Map<String, String>> kulupLogolari(List<String> kulupIdleri) async {
    logoIstekSayisi++;
    return {for (final id in kulupIdleri) if (logolar[id] != null) id: logolar[id]!};
  }

  int get _bingoSkoru => bingoHamleListesi.where((h) => h.dogru).length;

  @override
  Future<List<BingoHamlesi>> bingoHamleleri(String oyunId) async => List.of(bingoHamleListesi);

  Set<int> get _bingoYerlesenler => {for (final h in bingoHamleListesi) if (h.dogru) h.oyuncu};

  // 023_bingo_sinirsiz_pas.sql'deki bingo_siradaki: son gelen oyuncudan sonraki, henüz yerleşmemiş ilk oyuncu;
  // destenin sonundan başa dönülür. Yerleşmemiş oyuncu kalmadıysa null.
  int? get _bingoSiradaki {
    final son = bingoHamleListesi.isEmpty ? 0 : bingoHamleListesi.last.oyuncu;
    for (var adim = 1; adim <= bingoDesteBoyutu; adim++) {
      final sira = (son + adim - 1) % bingoDesteBoyutu + 1;
      if (!_bingoYerlesenler.contains(sira)) return sira;
    }
    return null;
  }

  // Destedeki oyuncu (soru verisinden): sunucu sıradaki oyuncuyu hamlenin cevabında gönderir
  BingoOyuncusu? _bingoOyuncusu(int? sira) {
    final deste = (oyun?['soru_verisi'] as Map<String, dynamic>?)?['oyuncular'] as List?;
    if (sira == null || deste == null || sira < 1 || sira > deste.length) return null;
    return BingoOyuncusu.fromJson(deste[sira - 1] as Map<String, dynamic>);
  }

  // 023_bingo_sinirsiz_pas.sql'deki bingo_hamle fonksiyonunun basit bir kopyası: destede sıra döner, yanlış kutu
  // kaydedilmez. Kalan oyuncuların hiçbiri boş kutulara uymuyorsa oyun biter.
  @override
  Future<BingoHamleSonucu> bingoHamle(
      {required String oyunId, required int sira, int? hucre, bool reklamHazir = false}) async {
    reklamHazirIstekleri.add(reklamHazir);
    bingoHamleIstekleri.add((sira: sira, hucre: hucre));
    if (bingoHamleHataVerir) throw Exception('bağlantı yok');
    if (bingoSuresiDoldu) {
      kayit = {...?kayit, 'skor': _bingoSkoru, 'durum': 'tamamlandi'};
      return BingoHamleSonucu(dogru: false, skor: _bingoSkoru, bitti: true, sureDoldu: true);
    }
    if (sira != bingoHamleListesi.length + 1) throw Exception('Sıra hatalı');
    final oyuncu = _bingoSiradaki!;
    final dogru = hucre != null && (bingoEslesmeleri[oyuncu] ?? const []).contains(hucre);
    if (hucre != null && !dogru) {
      // Süreli oyunda 2 saniye ceza (043); ceza süreyi bitirirse oyun biter
      int? kalan;
      if (oyunSureToplam != null) {
        kalan = ((oyunSureKalan ?? oyunSureToplam!) - 2).clamp(0, 1 << 30);
        oyunSureKalan = kalan;
        if (kalan == 0) {
          if (_teklifAc(reklamHazir) case final teklif?) {
            return BingoHamleSonucu(
                dogru: false,
                hucre: hucre,
                skor: _bingoSkoru,
                bitti: false,
                siradaki: oyuncu,
                siradakiOyuncu: _bingoOyuncusu(oyuncu),
                kalan: 0,
                teklif: teklif);
          }
          kayit = {...?kayit, 'skor': _bingoSkoru, 'durum': 'tamamlandi'};
          return BingoHamleSonucu(dogru: false, hucre: hucre, skor: _bingoSkoru, bitti: true, sureDoldu: true, kalan: 0);
        }
      }
      return BingoHamleSonucu(
          dogru: false,
          hucre: hucre,
          skor: _bingoSkoru,
          bitti: false,
          siradaki: oyuncu,
          siradakiOyuncu: _bingoOyuncusu(oyuncu),
          kalan: kalan);
    }
    bingoHamleListesi.add(BingoHamlesi(sira: sira, oyuncu: oyuncu, hucre: hucre, dogru: dogru));

    final dolular = {for (final h in bingoHamleListesi) if (h.dogru) h.hucre};
    final yerlesenler = _bingoYerlesenler;
    final uyanVar = [
      for (var o = 1; o <= bingoDesteBoyutu; o++)
        if (!yerlesenler.contains(o)) ...(bingoEslesmeleri[o] ?? const <int>[]),
    ].any((h) => !dolular.contains(h));
    final bitti = _bingoSkoru == bingoKutuSayisi || !uyanVar;
    kayit = {...?kayit, 'skor': _bingoSkoru, 'durum': bitti ? 'tamamlandi' : 'basladi'};
    return BingoHamleSonucu(
      dogru: dogru,
      hucre: hucre,
      skor: _bingoSkoru,
      bitti: bitti,
      siradaki: bitti ? null : _bingoSiradaki,
      siradakiOyuncu: bitti ? null : _bingoOyuncusu(_bingoSiradaki),
    );
  }

  @override
  Future<int> bingoPesEt(String oyunId) async {
    bingoPesSayisi++;
    kayit = {...?kayit, 'skor': _bingoSkoru, 'durum': 'tamamlandi'};
    return _bingoSkoru;
  }

  @override
  Future<Map<int, BingoOyuncusu>> bingoOrnekCevaplar(String oyunId) async {
    if (kayit?['durum'] != 'tamamlandi') return {};
    final dolular = bingoHamleListesi.where((h) => h.dogru).map((h) => h.hucre).toSet();
    return {for (final e in bingoOrnekleri.entries) if (!dolular.contains(e.key)) e.key: e.value};
  }

  Set<int> get _top10Dolanlar => {...top10EkSiralar, for (final t in top10TahminListesi) ?t.sira};
  int get _top10Skoru => _top10Dolanlar.length;

  @override
  Future<List<Top10Tahmini>> top10Tahminleri(String oyunId) async => List.of(top10TahminListesi);

  @override
  Future<List<OyuncuOneri>> top10Ara(Top10CevapTipi cevapTipi, String metin) async {
    top10AramaIstekleri.add((cevapTipi, metin));
    return switch (cevapTipi) {
      Top10CevapTipi.oyuncu => oyuncuAra(metin),
      Top10CevapTipi.teknikDirektor => hocaOnerileri,
      Top10CevapTipi.kulup => kulupOnerileri,
    };
  }

  int get _top10KalanCan =>
      top10Can + (odulAlindi ? 1 : 0) - top10TahminListesi.where((t) => t.sira == null).length;
  int? get _top10KalanCanCevabi => top10Cansiz ? null : _top10KalanCan;

  // 055_top10_son10_cevap_tipleri.sql'deki top10_tahmin_cevap fonksiyonunun basit bir kopyası: oyuncuda isim, hoca ve
  // kulüpte kimlik eşleşmesi; doğru tahmin cevabın dolmamış bütün satırlarını doldurur; tekrar sayılmaz ve can götürmez,
  // yanlış tahmin bir can götürür; 10 satır dolunca ya da canlar bitince biter. Cansız oyunda (045) can yoktur.
  @override
  Future<Top10TahminSonucu> top10Tahmin({
    required String oyunId,
    required Top10CevapTipi cevapTipi,
    required String cevapId,
    bool reklamHazir = false,
  }) async {
    reklamHazirIstekleri.add(reklamHazir);
    if (top10TahminHataVerir) throw Exception('bağlantı yok');
    top10TahminIstekleri.add((cevapTipi, cevapId));
    final adaylar = switch (cevapTipi) {
      Top10CevapTipi.oyuncu => oneriler,
      Top10CevapTipi.teknikDirektor => hocaOnerileri,
      Top10CevapTipi.kulup => kulupOnerileri,
    };
    final isim = adaylar.firstWhere((o) => o.id == cevapId, orElse: () => OyuncuOneri(id: cevapId, isim: cevapId)).isim;
    if (top10TahminListesi.any((t) => t.oyuncuIsim == isim)) {
      return Top10TahminSonucu(
          dogru: false, tekrar: true, oyuncuIsim: isim, skor: _top10Skoru, kalanCan: _top10KalanCanCevabi, bitti: false);
    }
    final dolanlar = _top10Dolanlar;
    final siralar = [
      for (final e in top10Listesi.entries)
        if (!dolanlar.contains(e.key) &&
            (cevapTipi == Top10CevapTipi.oyuncu ? e.value.$2.isim == isim : e.value.$1 == cevapId))
          e.key,
    ]..sort();
    top10TahminListesi.add(Top10Tahmini(oyuncuIsim: isim, sira: siralar.firstOrNull));
    top10EkSiralar.addAll(siralar.skip(1));
    final canBitti = !top10Cansiz && _top10KalanCan <= 0;
    final teklif = canBitti && _top10Skoru < top10Boyu ? _teklifAc(reklamHazir) : null;
    final bitti = teklif == null && (_top10Skoru == top10Boyu || canBitti);
    kayit = {...?kayit, 'skor': _top10Skoru, 'durum': bitti ? 'tamamlandi' : 'basladi'};
    return Top10TahminSonucu(
      dogru: siralar.isNotEmpty,
      siralar: siralar,
      degerler: {for (final s in siralar) s: top10Listesi[s]!.$2.deger},
      oyuncuIsim: isim,
      fotoUrl: siralar.isEmpty ? null : top10Listesi[siralar.first]!.$2.fotoUrl,
      skor: _top10Skoru,
      kalanCan: _top10KalanCanCevabi,
      bitti: bitti,
      teklif: teklif,
    );
  }

  @override
  Future<int> top10PesEt(String oyunId) async {
    top10PesSayisi++;
    kayit = {...?kayit, 'skor': _top10Skoru, 'durum': 'tamamlandi'};
    return _top10Skoru;
  }

  // Oyun bitmediyse sadece dolan satırlar, bittiyse bütün liste; bulundu: satırı kullanıcı doldurdu (055)
  @override
  Future<Map<int, Top10Oyuncusu>> top10Cevaplar(String oyunId) async {
    final bitti = kayit?['durum'] == 'tamamlandi';
    final dolanlar = _top10Dolanlar;
    return {
      for (final e in top10Listesi.entries)
        if (bitti || dolanlar.contains(e.key))
          e.key: Top10Oyuncusu(
            isim: e.value.$2.isim,
            fotoUrl: e.value.$2.fotoUrl,
            deger: e.value.$2.deger,
            bulundu: top10EskiSunucu ? null : dolanlar.contains(e.key),
          ),
    };
  }

  // Puan ve liderlik tablosu

  // Oyun bitince sunucunun yazacağı puan; null: puan yok (038 çalışmadı ya da kayıt kapanmadı)
  PuanDetayi? puan;
  bool puanHataVerir = false;
  final List<String> puanIstekleri = [];

  LiderlikSonucu liderlik = const LiderlikSonucu(liste: []);
  final List<(LiderlikDonemi, String?)> liderlikIstekleri = [];
  bool liderlikHataVerir = false;

  Profil profil = const Profil(takmaAd: 'Oyuncu 3FA9', varsayilan: true);
  String? takmaAdHatasi; // Doluysa takmaAdKaydet bu mesajla reddeder
  final List<String> kaydedilenTakmaAdlar = [];
  final List<String> bildirilenler = [];
  bool bildirmeHataVerir = false;
  String? bildirmeReddi; // Doluysa takmaAdBildir sunucu reddi gibi bu mesajla TakmaAdHatasi fırlatır

  @override
  Future<PuanDetayi?> puanGetir(String oyunTipi, {String? tarih}) async {
    puanIstekleri.add(oyunTipi);
    if (puanHataVerir) throw Exception('bağlantı yok');
    return puan;
  }

  @override
  Future<LiderlikSonucu> liderlikTablosu(LiderlikDonemi donem, {String? oyun}) async {
    liderlikIstekleri.add((donem, oyun));
    if (liderlikHataVerir) throw Exception('bağlantı yok');
    return liderlik;
  }

  @override
  Future<Profil> profilGetir() async => profil;

  @override
  Future<String> takmaAdKaydet(String ad) async {
    if (takmaAdHatasi != null) throw TakmaAdHatasi(takmaAdHatasi!);
    kaydedilenTakmaAdlar.add(ad);
    profil = Profil(takmaAd: ad, varsayilan: false, degistirilebilirTarih: DateTime.now().add(const Duration(days: 7)));
    return ad;
  }

  final List<String> kaydedilenDiller = [];
  bool dilHataVerir = false;
  String? sunucudakiDil;

  @override
  Future<void> dilKaydet(String dil) async {
    if (dilHataVerir) throw Exception('bağlantı yok');
    kaydedilenDiller.add(dil);
    sunucudakiDil = dil;
  }

  @override
  Future<String?> dilGetir() async {
    if (dilHataVerir) throw Exception('bağlantı yok');
    return sunucudakiDil;
  }

  @override
  Future<void> takmaAdBildir(String kullaniciId) async {
    if (bildirmeHataVerir) throw Exception('bağlantı yok');
    if (bildirmeReddi != null) throw TakmaAdHatasi(bildirmeReddi!);
    bildirilenler.add(kullaniciId);
  }

  // Eksik oyuncu bildirimleri (056): gönderilenler ve sunucunun reddi (doluysa bu mesajla CevapBildirimHatasi)
  final List<({String oyunId, int? yer, String? oyuncuId, String? serbestMetin, String? not})> cevapBildirimleri = [];
  String? cevapBildirimReddi;

  @override
  Future<void> cevapBildir({
    required String oyunId,
    int? yer,
    String? oyuncuId,
    String? serbestMetin,
    String? not,
  }) async {
    if (cevapBildirimReddi != null) throw CevapBildirimHatasi(cevapBildirimReddi!);
    cevapBildirimleri.add((oyunId: oyunId, yer: yer, oyuncuId: oyuncuId, serbestMetin: serbestMetin, not: not));
  }
}
