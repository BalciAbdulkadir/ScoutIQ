import 'package:flutter/material.dart';
import '../dil/dil.dart';
import '../theme/renkler.dart';
import '../widgets/tebesir.dart';

enum OyunDurumu { aktif, hazirlaniyor, yakinda }

class OyunModu {
  final String? tip; // Supabase'deki oyun_tipi değeri. Veritabanında henüz karşılığı olmayan modlar için null.
  final String baslik;
  final String aciklama;
  final IconData ikon;
  final TebesirCizimi? cizim; // Ana menüdeki tebeşir çizimi; boşsa ikon kullanılır
  final Color renk;
  final OyunDurumu durum;
  final int? maksimumSkor;
  // Doluysa mod birden fazla ayrı günlük oyundan oluşur: kolay, orta ve zor (ör. kesisim_kolay, kesisim_orta, kesisim_zor)
  final List<String>? altTipler;
  // Zorluk seçim sayfasında her zorluğun altında yazan açıklama, altTipler ile aynı sırada
  final List<String>? zorlukAciklamalari;
  // Oyun başlarken seçilebilen süreler
  final List<OyunSuresi> sureSecenekleri;
  // Oyuna ilk dokunuşta gösterilen kurallar
  final OyunOnizlemesi? onizleme;

  const OyunModu({
    this.tip,
    required this.baslik,
    required this.aciklama,
    required this.ikon,
    this.cizim,
    required this.renk,
    required this.durum,
    this.maksimumSkor,
    this.altTipler,
    this.zorlukAciklamalari,
    this.sureSecenekleri = OyunSuresi.values,
    this.onizleme,
  });

  // Bu modun veritabanındaki günlük oyun tipleri
  List<String> get oyunTipleri => altTipler ?? [?tip];

  // Zorluk seçilerek oynanan mod. Bu modlarda günde yalnızca bir zorluk oynanır.
  bool get zorluklu => altTipler != null;
}

// Oyun başlamadan gösterilen önizleme: oyunun ne olduğu, kuralları ve puanlaması
class OyunOnizlemesi {
  final String ozet;
  final List<String> kurallar;
  final String puanlama;

  const OyunOnizlemesi({required this.ozet, required this.kurallar, required this.puanlama});
}

// Zorluklu oyunlarda altTipler sırasıyla zorlukların adı
List<String> get zorlukAdlari => [for (final z in const ['kolay', 'orta', 'zor']) zorlukMetni(z)];

// Kesişim, Bonservis ve Kariyer'de zorluk, soruların oyuncu kademesinden gelir (backend: Oyunlar/Zorluk.cs)
List<String> get _oyuncuZorluklari => [
      ceviri('difficulty.players_easy'),
      ceviri('difficulty.players_medium'),
      ceviri('difficulty.players_hard'),
    ];

// Oyun başlarken seçilen süre. Oyunların çoğunda dört seçenek de vardır; Bingo'da 40 saniye yoktur, Top 10 süresizdir.
// 30 saniye 23 Kasım 2026'da 40 saniye oldu (043_sure_40_bingo_ceza.sql).
enum OyunSuresi {
  suresiz(null),
  saniye40(40),
  saniye60(60),
  saniye90(90);

  final int? saniye; // null: süre sınırı yok

  const OyunSuresi(this.saniye);

  String get ad => switch (saniye) {
        null => ceviri('timer.untimed'),
        final s => ceviri('timer.seconds_short', {'seconds': s}),
      };
}

// Hub'da gösterilen modlar: FL Kesişim, FL Bonservis, FL Izgara, FL Bingo, FL Top 10 ve FL Kariyer.
// Adlar ve kurallar seçili dilde kurulur.
List<OyunModu> get oyunModlari => [
  OyunModu(
    tip: 'kesisim',
    baslik: oyunAdiMetni('kesisim'),
    aciklama: ceviri('card.crossover'),
    ikon: Icons.join_inner,
    cizim: TebesirCizimi.kesisim,
    renk: Renkler.kesisim,
    durum: OyunDurumu.aktif,
    maksimumSkor: 10,
    altTipler: ['kesisim_kolay', 'kesisim_orta', 'kesisim_zor'],
    zorlukAciklamalari: _oyuncuZorluklari,
    onizleme: OyunOnizlemesi(
      ozet: ceviri('rules.crossover.summary'),
      kurallar: [
        ceviri('rules.crossover.1'),
        ceviri('rules.crossover.2'),
        ceviri('rules.crossover.3'),
        ceviri('crossover.rules_skip'),
        ceviri('rules.crossover.4'),
      ],
      puanlama: ceviri('rules.crossover.scoring'),
    ),
  ),
  OyunModu(
    tip: 'bonservis',
    baslik: oyunAdiMetni('bonservis'),
    aciklama: ceviri('card.transfer_fee'),
    ikon: Icons.euro,
    cizim: TebesirCizimi.bonservis,
    renk: Renkler.bonservis,
    durum: OyunDurumu.aktif,
    maksimumSkor: 10, // 5 soru, her doğru 2 (skor; liderlik puanı değil)
    altTipler: ['bonservis_kolay', 'bonservis_orta', 'bonservis_zor'],
    zorlukAciklamalari: _oyuncuZorluklari,
    onizleme: OyunOnizlemesi(
      ozet: ceviri('rules.transfer_fee.summary'),
      kurallar: [
        ceviri('rules.transfer_fee.1'),
        ceviri('rules.transfer_fee.2'),
        ceviri('rules.transfer_fee.3'),
        ceviri('rules.transfer_fee.4'),
      ],
      puanlama: ceviri('rules.transfer_fee.scoring'),
    ),
  ),
  OyunModu(
    tip: 'izgara',
    baslik: oyunAdiMetni('izgara'),
    aciklama: ceviri('card.grid'),
    ikon: Icons.grid_view_rounded,
    cizim: TebesirCizimi.izgara,
    renk: Renkler.izgara,
    durum: OyunDurumu.aktif,
    maksimumSkor: 9,
    // Her zorluk ayrı bir tahta; kullanıcı günde bunlardan yalnızca birini seçip oynar
    altTipler: ['izgara_kolay', 'izgara_orta', 'izgara_zor'],
    // Zorluk açıklamaları IzgaraZorlugu'nda
    onizleme: OyunOnizlemesi(
      ozet: ceviri('rules.grid.summary'),
      kurallar: [
        ceviri('rules.grid.1'),
        ceviri('rules.grid.2'),
        ceviri('rules.grid.3'),
        ceviri('rules.grid.4'),
        ceviri('rules.grid.5'),
        ceviri('rules.grid.6'),
      ],
      puanlama: ceviri('rules.grid.scoring'),
    ),
  ),
  OyunModu(
    tip: 'bingo',
    baslik: oyunAdiMetni('bingo'),
    aciklama: ceviri('card.bingo'),
    ikon: Icons.apps_rounded,
    cizim: TebesirCizimi.bingo,
    renk: Renkler.bingo,
    durum: OyunDurumu.aktif,
    maksimumSkor: 12,
    // Zorluk modu yoktur: 12 kutulu tek kart, destede ünlü ve bilinen oyuncular. Kart her zaman doldurulabilir.
    sureSecenekleri: [OyunSuresi.suresiz, OyunSuresi.saniye60, OyunSuresi.saniye90],
    onizleme: OyunOnizlemesi(
      ozet: ceviri('rules.bingo.summary'),
      kurallar: [
        ceviri('rules.bingo.1'),
        ceviri('rules.bingo.2'),
        ceviri('rules.bingo.3'),
        ceviri('rules.bingo.4'),
        ceviri('rules.bingo.5'),
        ceviri('rules.bingo.6'),
      ],
      puanlama: ceviri('rules.bingo.scoring'),
    ),
  ),
  OyunModu(
    tip: 'top10',
    baslik: oyunAdiMetni('top10'),
    aciklama: ceviri('card.top10'),
    ikon: Icons.format_list_numbered_rounded,
    cizim: TebesirCizimi.top10,
    renk: Renkler.top10,
    durum: OyunDurumu.aktif,
    maksimumSkor: 10,
    // Zorluk modu ve süre yoktur: günde tek liste. Kurallardan sonra 3 canla ya da cansız oynama seçilir (045).
    sureSecenekleri: [OyunSuresi.suresiz],
    onizleme: OyunOnizlemesi(
      ozet: ceviri('rules.top10.summary'),
      kurallar: [
        ceviri('rules.top10.1'),
        ceviri('rules.top10.2'),
        ceviri('rules.top10.3'),
        ceviri('rules.top10.4'),
        ceviri('rules.top10.5'),
        ceviri('rules.top10.6'),
        ceviri('rules.top10.7'),
      ],
      puanlama: ceviri('rules.top10.scoring'),
    ),
  ),
  OyunModu(
    tip: 'kariyer',
    baslik: oyunAdiMetni('kariyer'),
    aciklama: ceviri('card.career'),
    ikon: Icons.route_rounded,
    cizim: TebesirCizimi.kariyer,
    renk: Renkler.kariyer,
    durum: OyunDurumu.aktif,
    maksimumSkor: 10, // 5 soru, her doğru 2 (skor; liderlik puanı değil)
    altTipler: const ['kariyer_kolay', 'kariyer_orta', 'kariyer_zor'],
    zorlukAciklamalari: _oyuncuZorluklari,
    onizleme: OyunOnizlemesi(
      ozet: ceviri('rules.career.summary'),
      kurallar: [
        ceviri('rules.career.1'),
        ceviri('rules.career.2'),
        ceviri('rules.career.3'),
        ceviri('rules.career.4'),
        ceviri('rules.career.5'),
        ceviri('rules.career.6'),
      ],
      puanlama: ceviri('rules.career.scoring'),
    ),
  ),
];
