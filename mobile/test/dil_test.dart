import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/message_format.dart';
import 'package:mobile/dil/dil.dart';
import 'package:mobile/dil/en.dart';
import 'package:mobile/dil/tr.dart';
import 'package:mobile/theme/yazi.dart';
import 'package:mobile/widgets/yeni_oyun_geri_sayimi.dart';

// Kullanıcıya görünen bütün metinler dil dosyasındadır (lib/dil/). Buradaki testler anahtarların kodla uyuştuğunu ve
// kodda elle yazılmış Türkçe metin kalmadığını kontrol eder.
void main() {
  final dosyalar = [
    for (final d in Directory('lib').listSync(recursive: true).whereType<File>())
      if (d.path.endsWith('.dart')) (yol: d.path.replaceAll(r'\', '/'), metin: d.readAsStringSync()),
  ];
  final kod = [for (final d in dosyalar) if (!d.yol.endsWith('dil/tr.dart') && !d.yol.endsWith('dil/en.dart')) d];
  final anahtarKalibi = RegExp(r"'([a-z0-9]+(?:_[a-z0-9]+)*(?:\.[a-z0-9_]+)+)'");

  // Metindeki değişkenler: {name}, {count, plural, ...}. Çoğul seçeneğinin metni (other{puan}) değişken değildir.
  Set<String> degiskenler(String metin) =>
      {for (final m in RegExp(r'(?<!\w)\{(\w+)(?=[,}])').allMatches(metin)) m.group(1)!};

  test('kodda kullanılan her anahtar dil dosyasında var, dil dosyasında kullanılmayan anahtar yok', () {
    final kullanilan = <String>{};
    for (final d in kod) {
      for (final m in RegExp(r"ceviri\(\s*'([^']+)'").allMatches(d.metin)) {
        expect(trMetinleri, contains(m.group(1)), reason: d.yol);
      }
      kullanilan.addAll([for (final m in anahtarKalibi.allMatches(d.metin)) m.group(1)!]);
    }
    // Sunucunun gönderdiği anahtarlar kodda geçmez (backend Metinler.cs, SunucuMetinleriTests)
    final sunucudan = RegExp(r'^(top10\.(title|note|value)|league|tournament|cup|award|achievement|continent|category|club|country|nationality)\.');
    // Yerlerini game.dont_know ve game.skipped aldı (25 Aralık 2026); eski anahtarlar bilerek dosyalarda bırakıldı
    const birakilan = {'career.dont_know', 'career.skipped'};
    expect(
      trMetinleri.keys.where((a) => !kullanilan.contains(a) && !sunucudan.hasMatch(a) && !birakilan.contains(a)),
      isEmpty,
    );
  });

  test('her çağrı metnin istediği değişkenleri verir', () {
    for (final d in kod) {
      for (final m in RegExp(r"ceviri\(\s*'([^']+)'").allMatches(d.metin)) {
        // Çağrının kapanan parantezine kadar olan kısım
        var derinlik = 1, son = m.end;
        while (derinlik > 0) {
          if (d.metin[son] == '(') derinlik++;
          if (d.metin[son] == ')') derinlik--;
          son++;
        }
        final verilen = {
          for (final a in RegExp(r"[{,]\s*'(\w+)':").allMatches(d.metin.substring(m.end, son))) a.group(1)!,
        };
        expect(verilen, degiskenler(trMetinleri[m.group(1)]!), reason: '${d.yol}: ${m.group(1)}');
      }
    }
  });

  test('iki dilde aynı anahtarlar ve aynı değişkenler var', () {
    expect(enMetinleri.keys.toSet(), trMetinleri.keys.toSet());
    // Türkçede ek alan değişken ({club_gen}) aynı değerdir; yüzde eki ({suffix}) sadece Türkçe cümlededir
    Set<String> yalin(String metin) =>
        {for (final d in degiskenler(metin)) d.replaceFirst(RegExp(r'_(gen|loc|abl)$'), '')}..remove('suffix');
    trMetinleri.forEach((anahtar, metin) => expect(yalin(enMetinleri[anahtar]!), yalin(metin), reason: anahtar));
  });

  for (final (dil, metinler) in [('tr', trMetinleri), ('en', enMetinleri)]) {
    test('bütün metinlerin biçimi geçerli: değişkenler yerine konur, parantez kalmaz ($dil)', () {
      metinler.forEach((anahtar, metin) {
        expect(metin.trim(), metin, reason: anahtar);
        expect(metin, isNotEmpty, reason: anahtar);
        if (!metin.contains('{')) {
          expect(metin, isNot(contains("''")), reason: anahtar);
          return;
        }
        final sayilar = {for (final m in RegExp(r'\{(\w+), plural').allMatches(metin)) m.group(1)!};
        final yazilan = MessageFormat(metin, locale: dil)
            .format({for (final d in degiskenler(metin)) d: sayilar.contains(d) ? 7 : '<$d>'});
        expect(yazilan, isNot(anyOf(contains('{'), contains('}'), contains('Undefined'))), reason: anahtar);
        for (final d in degiskenler(metin)) {
          if (sayilar.contains(d) && !metin.contains('#')) continue; // Sadece birim (points.unit), sayı ayrı yazılır
          expect(yazilan, contains(sayilar.contains(d) ? '7' : '<$d>'), reason: anahtar);
        }
      });
    });
  }

  test('İngilizce metinlerde Türkçe kalmamış; "soccer" ve "midnight" yazılmaz', () {
    final ozelAdlar = RegExp('Süper Lig|Türkiye|Fenerbahçe|Beşiktaş|Curaçao|Copa América|Müller|Türkçe');
    enMetinleri.forEach((anahtar, metin) {
      expect(metin.replaceAll(ozelAdlar, ''), isNot(matches(RegExp('[çğışöüÇĞİŞÖÜ]'))), reason: anahtar);
      expect(metin.toLowerCase(), isNot(anyOf(contains('soccer'), contains('midnight'), contains('turkey time'))), reason: anahtar);
    });
  });

  test('kodda elle yazılmış Türkçe metin yok', () {
    // Yüzde eki sadece Türkçe cümlede kullanılır; hata günlükleri ekranda görünmez; oyuncu adı çevrilmez
    const serbest = {
      'ından', 'ünden', 'sından', //
      'Kart PNG yapılamadı', 'Türkçe', 'bugunun_tarihi boş döndü', 'Oyun açık değil', 'İbrahimović',
    };
    final turkce = RegExp('[çğışöüÇĞİŞÖÜ]');
    for (final d in kod) {
      if (d.yol.endsWith('dil/dil.dart') || d.yol.endsWith('dil/tr_ekler.dart')) continue;
      final satirlar = const LineSplitter().convert(d.metin);
      for (var i = 0; i < satirlar.length; i++) {
        final satir = satirlar[i].replaceFirst(RegExp(r'(^|\s)///?.*$'), '');
        for (final m in RegExp(r"'((?:[^'\\]|\\.)*)'" r'|"((?:[^"\\]|\\.)*)"').allMatches(satir)) {
          final metin = m.group(1) ?? m.group(2)!;
          if (metin.length <= 1 || serbest.contains(metin)) continue;
          expect(turkce.hasMatch(metin), isFalse, reason: '${d.yol}:${i + 1}: $metin');
        }
      }
    }
  });

  test('sayı, yüzde, para ve tarih Türkçe biçimde yazılır', () {
    expect(binlik(0), '0');
    expect(binlik(999), '999');
    expect(binlik(1240), '1.240');
    expect(binlik(1234567), '1.234.567');
    expect(ondalik(77.4, 1), '77,4');
    expect(ondalik(80, 0), '80');
    expect(yuzdeMetni(72), '%72');
    final tarih = DateTime(2026, 12, 16);
    expect(tarihBicimle(tarih, 'format.date_weekday'), '16 Aralık, Çarşamba');
    expect(tarihBicimle(tarih, 'format.date_full'), '16 Aralık 2026');
    expect(tarihBicimle(tarih, 'format.date_day_month'), '16 Aralık');
  });

  test('İngilizcede sayı, yüzde, para ve tarih', () {
    seciliDil = 'en';
    addTearDown(() => seciliDil = 'tr');
    expect(binlik(1240), '1,240');
    expect(ondalik(77.4, 1), '77.4');
    expect(yuzdeMetni(72), '72%');
    expect(ceviri('format.million_euro', {'amount': '7.5'}), '€7.5M');
    expect(tarihBicimle(DateTime(2026, 12, 16), 'format.date_weekday'), 'Wednesday, 16 December');
    expect(tarihBicimle(DateTime(2026, 12, 16), 'format.date_full'), '16 December 2026');
    expect(ceviri('share.points', {'count': 1}), isNot(ceviri('share.points', {'count': 2}).replaceFirst('2', '1')));
    expect(oyunAdiMetni('kesisim'), startsWith('FL '));
  });

  test('yeni soruya kalan süre: saat ve dakika, yukarı yuvarlanır', () {
    expect(geriSayimMetni(const Duration(hours: 5, minutes: 12)), '5 sa 12 dk');
    expect(geriSayimMetni(const Duration(hours: 4, minutes: 59, seconds: 30)), '5 sa 0 dk');
    expect(geriSayimMetni(const Duration(minutes: 12)), '12 dk');
    expect(geriSayimMetni(const Duration(seconds: 5)), '1 dk');
  });

  test('değişkenli metinler', () {
    expect(ceviri('nickname_report.body', {'name': 'ali'}), startsWith("'ali' "));
    expect(ceviri('share.points', {'count': 240}), '240 puan');
    expect(oyunAdiMetni('kesisim'), 'FL Kesişim');
    expect(Yazi.buyuk(oyunAdiMetni('bingo')), 'FL BİNGO');
  });
}
