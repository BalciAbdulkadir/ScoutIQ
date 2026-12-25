import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../dil/dil.dart';
import '../models/kariyer.dart';
import '../theme/renkler.dart';
import '../theme/yazi.dart';
import 'kulup_logosu.dart';

// FL Kariyer'in kulüp yolu: duraklar yukarıdan aşağıya eskiden yeniye, aralarında tebeşir çizgi. Kiralık durağa giden
// ve oradan çıkan çizgi kesiktir, durağın yanında sarı "K" rozeti vardır. Satır yüksekliği dışarıdan verilir: oyun
// ekranı 12 durağı kaydırmadan sığdırmak için ekran yüksekliğinden hesaplar (kariyerSatirYuksekligi).
class KariyerYolu extends StatelessWidget {
  final List<KariyerDuragi> duraklar;
  final double satirYuksekligi;
  // Bitiş özetindeki küçük hâl: yazılar küçük, dokununca tam ad açılmaz
  final bool kucuk;

  const KariyerYolu({super.key, required this.duraklar, this.satirYuksekligi = 44, this.kucuk = false});

  @override
  Widget build(BuildContext context) {
    final logo = math.min(satirYuksekligi * 0.74, kucuk ? 24.0 : 52.0);
    final sutun = math.max(logo, kucuk ? 26.0 : 56.0);
    final yazi = kucuk ? 12.5 : (satirYuksekligi >= 64 ? 18.0 : (satirYuksekligi < 34 ? 14.0 : 16.0));
    final yilYazisi = kucuk ? 11.5 : (satirYuksekligi < 34 ? 12.5 : 14.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < duraklar.length; i++)
          SizedBox(
            key: ValueKey('durak_$i'),
            height: satirYuksekligi,
            child: Row(
              children: [
                SizedBox(
                  width: sutun,
                  height: satirYuksekligi,
                  child: CustomPaint(
                    painter: _BaglantiCizeri(
                      logo: logo,
                      ust: i == 0 ? null : (duraklar[i - 1].kiralik || duraklar[i].kiralik),
                      alt: i == duraklar.length - 1 ? null : (duraklar[i].kiralik || duraklar[i + 1].kiralik),
                    ),
                    child: Center(
                      child: KulupLogosu(
                        logoUrl: duraklar[i].logoUrl,
                        boyut: logo,
                        yedek: _Harfler(duraklar[i].isim, boyut: logo),
                      ),
                    ),
                  ),
                ),
                SizedBox(width: kucuk ? 8 : 12),
                Expanded(child: _KulupAdi(duraklar[i].isim, boyut: yazi, dokununcaAc: !kucuk)),
                if (duraklar[i].kiralik) ...[const SizedBox(width: 6), _KiralikRozeti(kucuk: kucuk)],
                const SizedBox(width: 8),
                Text(
                  duraklar[i].yillar,
                  style: Yazi.tebesir(yilYazisi, renk: Renkler.metinIkincil, kalinlik: FontWeight.w400),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

// Oyun ekranında yolun satır yüksekliği: duraklar verilen yüksekliğe kaydırmadan sığsın. En küçük satır sığmazsa
// yol kaydırılır.
const kariyerEnKucukSatir = 28.0;
const kariyerEnBuyukSatir = 72.0;

double kariyerSatirYuksekligi({required double yukseklik, required int durakSayisi}) {
  if (durakSayisi <= 0) return kariyerEnBuyukSatir;
  return (yukseklik / durakSayisi).clamp(kariyerEnKucukSatir, kariyerEnBuyukSatir);
}

// Uzun ad tek satıra sığmazsa "…" ile kısalır; dokununca tam ad görünür
class _KulupAdi extends StatelessWidget {
  final String isim;
  final double boyut;
  final bool dokununcaAc;

  const _KulupAdi(this.isim, {required this.boyut, required this.dokununcaAc});

  @override
  Widget build(BuildContext context) {
    final metin = Text(
      isim,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Yazi.baslik(boyut, kalinlik: FontWeight.w700),
    );
    if (!dokununcaAc) return metin;
    return Tooltip(
      message: isim,
      triggerMode: TooltipTriggerMode.tap,
      showDuration: const Duration(seconds: 2),
      child: Align(alignment: Alignment.centerLeft, child: metin),
    );
  }
}

// Logo yoksa ya da yüklenemezse armanın içinde kulüp adının ilk iki harfi
class _Harfler extends StatelessWidget {
  final String isim;
  final double boyut;

  const _Harfler(this.isim, {required this.boyut});

  static String harfler(String isim) {
    final temiz = isim.replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');
    if (temiz.isEmpty) return '?';
    final iki = temiz.characters.take(2).toString();
    return iki.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      harfler(isim),
      style: Yazi.tebesir(boyut * 0.36, renk: Renkler.arkaPlan),
    );
  }
}

class _KiralikRozeti extends StatelessWidget {
  final bool kucuk;

  const _KiralikRozeti({required this.kucuk});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: ceviri('career.loan_semantics'),
      child: Container(
        key: const ValueKey('kiralik_rozeti'),
        padding: EdgeInsets.fromLTRB(kucuk ? 4 : 5, 1, kucuk ? 4 : 5, 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: Renkler.vurgu, width: 1.4),
        ),
        child: ExcludeSemantics(child: Text(ceviri('career.loan_badge'), style: Yazi.etiket(boyut: kucuk ? 9.5 : 11, renk: Renkler.vurgu))),
      ),
    );
  }
}

// Logonun üstünde ve altında duraklar arası çizgi. null: çizgi yok (ilk ya da son durak); true: kesik (kiralık)
class _BaglantiCizeri extends CustomPainter {
  final double logo;
  final bool? ust;
  final bool? alt;

  _BaglantiCizeri({required this.logo, required this.ust, required this.alt});

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    final orta = size.height / 2;
    final kalem = Paint()
      ..color = Renkler.metinIkincil
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;

    void cizgi(double bas, double son, bool kesik) {
      if (son <= bas) return;
      if (!kesik) {
        canvas.drawLine(Offset(x, bas), Offset(x, son), kalem);
        return;
      }
      for (var y = bas; y < son; y += 6) {
        canvas.drawLine(Offset(x, y), Offset(x, math.min(y + 2.5, son)), kalem);
      }
    }

    const pay = 2.0;
    if (ust != null) cizgi(0, orta - logo / 2 - pay, ust!);
    if (alt != null) cizgi(orta + logo / 2 + pay, size.height, alt!);
  }

  @override
  bool shouldRepaint(_BaglantiCizeri eski) => eski.logo != logo || eski.ust != ust || eski.alt != alt;
}
