import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/dil/dil.dart';
import 'package:mobile/dil/en.dart';
import 'package:mobile/dil/tr.dart';
import 'package:mobile/screens/profil_screen.dart';
import 'package:mobile/services/paylasim.dart';

// Repo kökündeki web_sitesi/ (footylore.web.app): Google izin ekranı ve Google Play için ana sayfa, gizlilik politikası ve
// hesap silme sayfası. Sitede JavaScript, çerez ve takip kodu olmaz; dışarıya istek atılmaz.
void main() {
  final site = Directory('../web_sitesi');
  const turkce = ['index.html', 'gizlilik.html', 'hesap-silme.html', '404.html'];
  const sayfalar = [...turkce, 'privacy.html'];
  String oku(String ad) => File('${site.path}/$ad').readAsStringSync();

  test('dört sayfa ve 404 var', () {
    for (final ad in sayfalar) {
      expect(File('${site.path}/$ad').existsSync(), isTrue, reason: ad);
    }
  });

  test('hiçbir sayfada JavaScript, dış kaynak ya da çerez yok', () {
    for (final ad in [...sayfalar, 'stil.css']) {
      final icerik = oku(ad);
      expect(icerik, isNot(contains('<script')), reason: ad);
      expect(RegExp(r'\son[a-z]+\s*=', caseSensitive: false).hasMatch(icerik), isFalse, reason: '$ad: olay özniteliği');
      expect(icerik, isNot(contains('javascript:')), reason: ad);
      expect(icerik.toLowerCase(), isNot(contains('cookie')), reason: ad);
      // Kaynaklar (stil, görsel, font) sitenin içinden yüklenir; dışarıya sadece tıklanan bağlantılar gider
      for (final m in RegExp(r'''(?:src|href)=["']([^"']+)["']''').allMatches(icerik)) {
        final adres = m.group(1)!;
        final etiket = icerik.substring(icerik.lastIndexOf('<', m.start), m.start);
        if (etiket.startsWith('<a')) continue;
        expect(adres, startsWith('/'), reason: '$ad: $adres');
      }
      expect(RegExp(r'url\(\s*["'"'"']?https?:').hasMatch(icerik), isFalse, reason: '$ad: dış font ya da görsel');
    }
  });

  test('ana sayfa çerez ve takip kodu olmadığını yazar, gizlilik ve Google Play bağlantısı görünür', () {
    final ana = oku('index.html');
    expect(ana, contains('çerez, analitik ve takip kodu yoktur'));
    expect(ana, contains('href="/gizlilik"'));
    // Play bağlantısı uygulamanın paylaşım metnindekiyle aynı
    expect(ana, contains('<a class="play" href="$playStoreLinki">'));
    expect(ana, isNot(contains('Yakında')));
  });

  test('her sayfanın altında gizlilik, hesap silme, iletişim ve son güncelleme var', () {
    for (final ad in turkce) {
      final alt = oku(ad).split('<footer').last;
      expect(alt, contains('href="/gizlilik"'), reason: ad);
      expect(alt, contains('href="/hesap-silme"'), reason: ad);
      expect(alt, contains('mailto:'), reason: ad);
      expect(alt, contains('Son güncelleme'), reason: ad);
    }
  });

  test('hesap silme sayfası uygulamadaki adımlarla aynı', () {
    final silme = oku('hesap-silme.html');
    final profil = File('lib/screens/profil_screen.dart').readAsStringSync();
    // Düğme ve iki onayın metinleri uygulamadakiyle aynı
    for (final anahtar in ['profile.delete_account', 'common.continue']) {
      expect(silme, contains('<strong>${trMetinleri[anahtar]}</strong>'));
      expect(profil, contains("onayMetni: ceviri('$anahtar')"));
    }
    // Sayfa alt menüdeki Profilim düğmesinden açılır
    expect(silme, contains('<strong>${trMetinleri['nav.profile']}</strong>'));
    expect(profil, contains("title: Text(Yazi.buyuk(ceviri('nav.profile')))"));
  });

  test('uygulamadaki gizlilik bağlantısı uygulama dilindeki sayfayı gösterir', () {
    addTearDown(() => seciliDil = 'tr');
    for (final (dil, sayfa) in [('tr', 'gizlilik'), ('en', 'privacy')]) {
      seciliDil = dil;
      expect(gizlilikPolitikasiAdresi, 'https://footylore.web.app/$sayfa');
      expect(oku('$sayfa.html'), contains('<html lang="$dil">'));
    }
  });

  test('gizlilik sayfaları: birbirine bağlı, doldurulmamış yer yok, uygulamadaki adlarla aynı', () {
    final (tr, en) = (oku('gizlilik.html'), oku('privacy.html'));
    expect(tr, contains('<a href="/privacy" lang="en">English</a>'));
    expect(en, contains('<a href="/gizlilik" lang="tr">Türkçe</a>'));
    for (final (sayfa, metinler) in [(tr, trMetinleri), (en, enMetinleri)]) {
      expect(sayfa, isNot(matches(RegExp('[{}]'))));
      expect(sayfa, contains('href="/hesap-silme"'));
      expect(sayfa, contains('AdMob'));
      for (final anahtar in ['ad.preferences', 'profile.delete_account']) {
        expect(sayfa, contains('${metinler['nav.profile']} &gt; ${metinler[anahtar]}'));
      }
    }
    expect(oku('index.html'), isNot(contains('reklam yok')));
  });

  test('Firebase ayarı sadece hosting içerir ve sadece footylore sitesine yayın yapar', () {
    final ayar = jsonDecode(File('../firebase.json').readAsStringSync()) as Map<String, dynamic>;
    expect(ayar.keys, ['hosting']);
    final hosting = (ayar['hosting'] as List).cast<Map<String, dynamic>>();
    expect(hosting, hasLength(1));
    expect(hosting.single['target'], 'footylore');
    expect(hosting.single['public'], 'web_sitesi');
    expect(hosting.single['cleanUrls'], isTrue);
    expect(hosting.single.containsKey('site'), isFalse); // Site hedef üzerinden seçilir, varsayılan siteye gitmez

    final hedefler = jsonDecode(File('../.firebaserc').readAsStringSync()) as Map<String, dynamic>;
    expect(hedefler['projects'], {'default': 'scoutiq-511311'});
    expect(hedefler['targets'], {
      'scoutiq-511311': {
        'hosting': {
          'footylore': ['footylore'],
        },
      },
    });
  });
}
