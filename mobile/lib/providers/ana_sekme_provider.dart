import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/puan.dart';

// Ana ekranın alt menüsündeki sekmeler (soldan sağa): oyunlar, liderlik tablosu, hesap
enum AnaSekme { anaSayfa, siralama, profil }

// Açık sekme. Ana kabuk bunu izler: değişince sayfa kayarak gelir; parmakla kaydırınca da kabuk bunu günceller.
// Başka yerlerden (⭐ puan rozeti, bitiş ekranındaki "Sıralamaya bak →") sekme buradan değiştirilir.
// Ana kabuk kapanınca (çıkış) sıfırlanır: tekrar girişte uygulama Ana Sayfa ile açılır.
class AnaSekmeNotifier extends Notifier<AnaSekme> {
  @override
  AnaSekme build() => AnaSekme.anaSayfa;

  // Dönem verilirse sıralama o dönemle açılır (ör. "Bugün")
  void sec(AnaSekme sekme, {LiderlikDonemi? donem}) {
    if (donem != null) ref.read(siralamaDonemiProvider.notifier).sec(donem);
    state = sekme;
  }
}

final anaSekmeProvider = NotifierProvider.autoDispose<AnaSekmeNotifier, AnaSekme>(AnaSekmeNotifier.new);

// Sıralamada seçili dönem. Sekme dışarıdan bir dönemle açılabildiği için sayfanın içinde değil burada tutulur;
// ana kabuk canlı tuttuğu sürece sekmeler arası gidip gelince korunur.
class SiralamaDonemiNotifier extends Notifier<LiderlikDonemi> {
  @override
  LiderlikDonemi build() => LiderlikDonemi.gun;

  void sec(LiderlikDonemi donem) => state = donem;
}

final siralamaDonemiProvider =
    NotifierProvider.autoDispose<SiralamaDonemiNotifier, LiderlikDonemi>(SiralamaDonemiNotifier.new);

// Sıralama sekmesini açar; dönem verilirse o dönemle
void liderligiAc(WidgetRef ref, {LiderlikDonemi? donem}) =>
    ref.read(anaSekmeProvider.notifier).sec(AnaSekme.siralama, donem: donem);
