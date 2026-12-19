import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/dil/dil.dart';
import 'package:mobile/dil/sunucu_metni.dart';
import 'package:mobile/models/bingo.dart';
import 'package:mobile/models/izgara.dart';
import 'package:mobile/models/top10.dart';

// Sunucunun gönderdiği anahtarlı metinler. test/veri/sunucu_metinleri.json'ı backend'in testi yazar
// (SunucuMetinleriTests.cs): sunucunun Türkçe cümlesi -> anahtarlı hâli.
void main() {
  final veri = jsonDecode(File('test/veri/sunucu_metinleri.json').readAsStringSync()) as Map<String, dynamic>;
  final metinler = [for (final b in veri.values) ...(b as Map<String, dynamic>).entries];
  tearDown(() => seciliDil = 'tr');

  test('Türkçede sunucunun bugün yazdığı cümle harfi harfine kurulur', () {
    expect(metinler.length, greaterThan(500));
    for (final m in metinler) {
      expect(sunucuMetni(m.value, null), m.key, reason: jsonEncode(m.value));
    }
  });

  test('İngilizcede her metin kurulur, Türkçe cümle kalmaz', () {
    seciliDil = 'en';
    // Özel adlarda kalan harfler: Süper Lig, Beşiktaş, Atlético, Türkiye ...
    final ozelAdlar = RegExp("Süper Lig|Fenerbahçe|Beşiktaş|Başakşehir|Türkiye|Copa América");
    for (final m in metinler) {
      final ingilizce = sunucuMetni(m.value, null);
      expect(ingilizce, isNotNull, reason: m.key);
      expect(ingilizce!.replaceAll(ozelAdlar, ''), isNot(matches(RegExp('[çğışöüÇĞİŞÖÜ]'))), reason: m.key);
    }
    String en(String turkce) => sunucuMetni(metinler.firstWhere((m) => m.key == turkce).value, null)!;
    expect(en("Galatasaray'ın en pahalı 10 transferi"), "Galatasaray's 10 most expensive signings");
    expect(en("Bayern Münih'te 10 numarayı giyen son 10 oyuncu"), 'Last 10 players to wear No. 10 at Bayern Munich');
    expect(en("2000'den bugüne · Aralık 2026 itibarıyla"), '2000 to date · As of December 2026');
    expect(en('Kulübe gelen bedelli transferler · 27 Mayıs 2016 – 18 Aralık 2018'),
        'Paid transfers into the club · 27 May 2016 – 18 December 2018');
    expect(en('ABD'), 'USA');
  });

  test('anahtar yoksa ya da bu sürüm tanımıyorsa sunucunun Türkçe cümlesi gösterilir', () {
    expect(sunucuMetni(null, 'Eski cümle'), 'Eski cümle');
    expect(sunucuMetni({'anahtar': 'top10.title.yeni_sablon', 'degerler': <String, dynamic>{}}, 'Yedek'), 'Yedek');
    // Değeri eksik ya da tanınmayan cümle yarım kurulmaz
    expect(sunucuMetni({'anahtar': 'top10.title.club_record_signings'}, 'Yedek'), 'Yedek');
    expect(
      sunucuMetni({
        'anahtar': 'top10.title.most_expensive_by_nationality',
        'degerler': {
          'nationality': {'anahtar': 'nationality.zz'}
        }
      }, 'Yedek'),
      'Yedek',
    );
    expect(sunucuMetni([{'anahtar': 'top10.note.league_only'}, {'anahtar': 'top10.note.yok'}], 'Yedek'), 'Yedek');
    // Dil dosyasında olmayan kulüp kendi adıyla yazılır
    expect(sunucuMetni({'anahtar': 'club.99999', 'isim': 'Göztepe'}, null), 'Göztepe');
  });

  group('modeller', () {
    Map<String, dynamic> soru() => {
          'baslik': "Galatasaray'ın en pahalı 10 transferi",
          'baslik_metni': {
            'anahtar': 'top10.title.club_record_signings',
            'degerler': {
              'club': {'anahtar': 'club.141', 'isim': 'Galatasaray'}
            }
          },
          'alt_baslik': 'Sadece lig maçları',
          'alt_baslik_metni': [
            {'anahtar': 'top10.note.league_only'}
          ],
          'satirlar': [
            for (var i = 1; i <= 10; i++)
              {
                'sira': i,
                'deger': '7,5 M€',
                'deger_metni': {
                  'anahtar': 'format.million_euro',
                  'degerler': {'amount': 7.5}
                },
                'ipucu': '2024/25 · 1 gol',
                'ipucu_metni': [
                  '2024/25',
                  {
                    'anahtar': 'top10.value.goals',
                    'degerler': {'count': 1}
                  }
                ],
              },
          ],
        };

    test('Top 10 sorusu ve tahmin cevabı seçili dilde', () {
      var s = Top10Sorusu.oku(soru())!;
      expect((s.baslik, s.altBaslik), ("Galatasaray'ın en pahalı 10 transferi", 'Sadece lig maçları'));
      expect((s.satirlar.first.deger, s.satirlar.first.ipucu), ('7,5 M€', '2024/25 · 1 gol'));

      seciliDil = 'en';
      s = Top10Sorusu.oku(soru())!;
      expect((s.baslik, s.altBaslik), ("Galatasaray's 10 most expensive signings", 'League matches only'));
      expect((s.satirlar.first.deger, s.satirlar.first.ipucu), ('€7.5M', '2024/25 · 1 goal'));
      final sonuc = Top10TahminSonucu.fromJson({
        'dogru': true, 'siralar': [1], 'isim': 'Icardi', 'skor': 1, 'bitti': false, //
        'satirlar': [
          {'sira': 1, 'deger': '1055 puan', 'deger_metni': {'anahtar': 'top10.value.points', 'degerler': {'points': '1055'}}}
        ],
      });
      expect(sonuc.degerler[1], '1055 pts');

      // Anahtarsız eski kayıt
      final eski = soru()..removeWhere((a, _) => a.endsWith('_metni'));
      expect(Top10Sorusu.oku(eski)!.baslik, "Galatasaray'ın en pahalı 10 transferi");
    });

    test('Izgara ve Bingo kutuları seçili dilde; açıklama türden yazılır', () {
      final ulke = {'tip': 'milli', 'isim': 'Ghana', 'isim_metni': {'anahtar': 'country.gh'}, 'aciklama': 'milli takımında oynadı'};
      expect(IzgaraBasligi.fromJson(ulke).isim, 'Gana');
      expect(IzgaraBasligi.fromJson(ulke).aciklama, 'milli takımında oynadı');
      seciliDil = 'en';
      expect(IzgaraBasligi.fromJson(ulke).isim, 'Ghana');
      expect(IzgaraBasligi.fromJson(ulke).aciklama, 'nat. team');
      expect(BingoKategorisi.fromJson(ulke).aciklama, 'nat. team');
      final transfer = {'tip': 'transfer', 'isim': '80 M€+', 'isim_metni': {'anahtar': 'category.transfer_over_80m_short'}};
      expect(BingoKategorisi.fromJson(transfer).isim, '€80M+');
      // Tanınmayan tür: sunucunun açıklaması
      final yeni = {'tip': 'kaptan', 'isim': 'Kaptan', 'aciklama': 'kaptanlık yaptı'};
      expect(BingoKategorisi.fromJson(yeni).aciklama, 'kaptanlık yaptı');
      expect(IzgaraBasligi.fromJson(yeni).aciklama, 'kaptanlık yaptı');
    });
  });
}
