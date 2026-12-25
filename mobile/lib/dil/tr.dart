// Türkçe metinler. Anahtarlar İngilizcedir ve değişmez; yeni dil aynı anahtarlarla ayrı dosyadır (biçim: dil.dart).
// "Ekran:" satırları metnin göründüğü yeri, "Not:" satırları çevirmene açıklamayı yazar.
const trMetinleri = <String, String>{
  // Ekran: Ortak düğmeler ve mesajlar (bütün uygulama)
  'common.cancel': 'Vazgeç',
  'common.continue': 'Devam',
  'common.ok': 'Tamam',
  'common.save': 'Kaydet',
  'common.submit': 'Gönder',
  'common.retry': 'Tekrar dene',
  'common.back_to_menu': 'Ana menüye dön',
  'common.clear': 'Temizle',
  'common.remove_selection': 'Seçimi kaldır',
  'common.thanks_will_review': 'Teşekkürler, inceleyeceğiz.',
  'common.connection_problem': 'Bağlantı sorunu',
  'common.connection_retry': 'Bağlantı sorunu. İnternet bağlantını kontrol edip tekrar dene.',
  'common.please_try_later': 'Lütfen biraz sonra tekrar dene.',
  'common.try_later': 'Biraz sonra tekrar dene.',
  'common.search_failed': 'Arama yapılamadı. Bağlantını kontrol et.',
  'common.no_name_match': 'Bu isimde kimse yok.',
  'common.error_details': 'Hata: {error}',

  // Ekran: Sayı, yüzde, para ve tarih biçimleri (bütün uygulama)
  'format.percent': '%{value}',
  'format.percent_under_one': '<%1',
  // Not: milyon avro, ör. "77,4 M€"
  'format.million_euro': '{amount} M€',
  'format.unknown_fee': '? M€',
  // Not: tarih deseni, çevrilecek metin değil: 25 Ekim, Cumartesi
  'format.date_weekday': 'd MMMM, EEEE',
  // Not: tarih deseni, çevrilecek metin değil: 16 Aralık 2026
  'format.date_full': 'd MMMM y',
  // Not: tarih deseni, çevrilecek metin değil: 16 Aralık
  'format.date_day_month': 'd MMMM',
  // Not: geri sayım
  'format.hours_minutes': '{hours} sa {minutes} dk',
  // Not: geri sayım, bir saatten az kalınca
  'format.minutes': '{minutes} dk',
  // Not: "1., 4. ve 7." listesinin son bağlacı
  'format.list_and': '{items} ve {last}',

  // Ekran: Oyun adları (ana menü, oyun başlıkları, sıralama filtresi, paylaşım)
  'game.crossover': 'FL Kesişim',
  'game.transfer_fee': 'FL Bonservis',
  'game.grid': 'FL Izgara',
  'game.bingo': 'FL Bingo',
  'game.top10': 'FL Top 10',
  'game.career': 'FL Kariyer',

  // Ekran: Zorluk adları (zorluk seçimi, oyun etiketleri, istatistikler, paylaşım)
  'difficulty.easy': 'Kolay',
  'difficulty.medium': 'Orta',
  'difficulty.hard': 'Zor',
  // Ekran: Ana menü, oyun kutucuğundaki tek harflik zorluk etiketleri
  'difficulty.easy_initial': 'K',
  'difficulty.medium_initial': 'O',
  'difficulty.hard_initial': 'Z',
  // Ekran: Zorluk seçimi, Kesişim ve Bonservis zorluklarının açıklaması
  'difficulty.players_easy': 'Sadece ünlü oyuncular',
  'difficulty.players_medium': 'Yarısı ünlü, yarısı bilinen oyuncular',
  'difficulty.players_hard': 'Ünlü, bilinen ve az bilinen oyuncular',
  // Ekran: Zorluk seçimi, Izgara zorluklarının açıklaması
  'difficulty.grid_easy': 'Sadece kulüpler, her kutuda ünlü bir oyuncu',
  'difficulty.grid_medium': 'Tanınmış milli takımlar, ünlü ve bilinen oyuncular',
  'difficulty.grid_hard': 'Diğer milli takımlar, az bilinen oyuncular da var',

  // Ekran: Süre seçenekleri (süre seçimi, paylaşım)
  'timer.untimed': 'Süresiz',
  'timer.seconds_short': '{seconds} sn',

  // Ekran: Giriş
  'login.tagline': 'futbol zekanı her gün test et',
  // Not: düğmede büyük harfle görünür
  'login.google_button': 'Google ile giriş yap',
  'login.daily_note': "Her oyun günde bir kez oynanır. Yeni oyunlar her gece 00.00'da gelir.",
  'login.cancelled': 'Giriş iptal edildi.',
  'login.google_failed': 'Google giriş bilgileri alınamadı.',

  // Ekran: Zorunlu güncelleme
  'update.title': 'Güncelleme gerekli',
  'update.button': 'Güncelle',
  'update.unsupported': "Bu sürüm artık desteklenmiyor. Oynamaya devam etmek için FootyLore'u güncelle.",
  'update.new_version': "FootyLore'un yeni sürümü çıktı. Oynamaya devam etmek için güncelle.",
  'update.version_code': 'Sürüm kodun: {code}',
  'update.store_failed': 'Play Store açılamadı: {link}',

  // Ekran: Alt menü; Sıralama ve Profilim sayfalarının başlığı (başlıkta büyük harfle görünür)
  'nav.home': 'Ana Sayfa',
  'nav.leaderboard': 'Sıralama',
  'nav.profile': 'Profilim',

  // Ekran: Ana menü
  'home.hello': 'Merhaba',
  'home.hello_name': 'Merhaba, {name}',
  // Not: Google hesabında ad yoksa kullanılan ad
  'home.default_name': 'Futbolsever',
  'home.midnight_note': 'gece yarısı tahta silinir, yeni oyunlar yazılır',
  'home.game_not_ready': '{game} henüz hazır değil.',
  'home.all_done': 'Hepsi bitti',
  // Not: altında geri sayım durur; büyük harfle görünür
  'home.countdown_label': 'Yeni oyunlara',
  // Not: ekran okuyucu metni
  'home.today_points_semantics': '{count, plural, other{Bugün # puan, sıralamayı aç}}',

  // Ekran: Ana menü, oyun kutucuğu
  'card.crossover': 'İki kulübün ortak oyuncusunu bul.',
  'card.transfer_fee': 'Toplam bonservis daha mı az, daha mı fazla?',
  'card.grid': 'Satır ve sütuna uyan oyuncuları bul.',
  'card.bingo': 'Gelen oyuncuyu uyduğu kutuya koy, kartı doldur.',
  'card.top10': 'Listedeki 10 oyuncuyu bul.',
  'card.career': 'Kulüplerinden futbolcuyu bul.',
  'card.play': 'Oyna',
  'card.resume': 'Devam et',
  'card.done': 'Bitti',
  'card.single_mode': 'Tek mod',
  // Not: büyük harfle görünür
  'card.coming_soon': 'Yakında',
  'card.preparing': 'Hazırlanıyor',
  'card.points_earned': '{count, plural, other{+# puan}}',
  // Not: ekran okuyucu metni
  'card.streak_semantics': '{count, plural, other{# günlük seri}}',
  // Not: ekran okuyucu metni
  'card.streak_freeze_semantics': 'Seri koruma hazır',

  // Ekran: Oyun önizlemesi ve "?" kuralları
  'rules.example': 'Örnek',
  'rules.how_to_play': 'Nasıl oynanır',
  'rules.points': 'Puan',
  'rules.back_to_game': 'Oyuna dön',
  'rules.once_a_day': 'Her oyun günde bir kez oynanır. Oyundan çıksan da kaldığın yerden devam edersin.',
  // Ekran: Kesişim kuralları
  'rules.crossover.summary':
      'Ekranda iki kulüp var. Kariyerinde bu iki kulübün ikisinde de forma giymiş bir oyuncu bul.',
  'rules.crossover.1': '5 soru var. Her soruda oyuncunun adını yaz ve listeden seç.',
  'rules.crossover.2': 'Birden fazla doğru cevap olabilir, herhangi biri kabul edilir.',
  'rules.crossover.3': 'Her soruda tek hakkın var. Doğru da bilsen yanlış da, sıradaki soruya geçilir.',
  'rules.crossover.4': 'Zorluk, sorulardaki oyuncuların ne kadar tanındığına göre değişir.',
  'rules.crossover.scoring':
      'Her doğru 20 puan. Zor mod ve kısa süre puanı artırır, hızlı bitirene bonus var. Süresiz oynarsan puan yok.',
  // Ekran: Bonservis kuralları
  'rules.transfer_fee.summary': 'İki oyuncunun kariyerleri boyunca hakkında ödenen toplam bonservisi karşılaştır.',
  'rules.transfer_fee.1': 'Üstteki oyuncunun toplam bonservisi açıkça yazar.',
  'rules.transfer_fee.2': 'Alttaki oyuncunun toplamı ondan daha fazla mı, daha az mı? Tahminini yap.',
  'rules.transfer_fee.3': '5 soru var. Yanlış tahminde oyun bitmez, sıradaki soruya geçilir.',
  'rules.transfer_fee.4': 'Zorluk, sorulardaki oyuncuların ne kadar tanındığına göre değişir.',
  'rules.transfer_fee.scoring':
      'Her doğru 12 puan. Zor mod ve kısa süre puanı artırır, hızlı bitirene bonus var. Süresiz oynarsan puan yok.',
  // Ekran: Izgara kuralları
  'rules.grid.summary':
      '3x3 tahtada her kutu bir satır ve bir sütun başlığının kesiştiği yerdir. '
      'Kutuya, iki başlığa da uyan bir oyuncu gerekir.',
  'rules.grid.1':
      'Oyuncunun adını yaz ve listeden seç. Tek kutuya uyan oyuncu oraya kendisi yerleşir; birden fazla kutuya uyuyorsa '
      'uyduğu kutular sarı yanar, koymak istediğine dokunursun.',
  'rules.grid.2':
      'Başlıklar çoğunlukla kulüptür. Orta ve Zor tahtada milli takım, lig, kıta, başarı ya da 80 M€ üstü transfer '
      'başlıkları da gelir; başlığın altındaki küçük yazı ne sorulduğunu söyler.',
  'rules.grid.3':
      'Örnek: "Şampiyonlar Ligi" başlığı o kupayı kazanmış oyuncular demek. "Afrika" başlığı Afrika ülkelerinden oyuncular demek.',
  'rules.grid.4': 'Tahmin hakkın sınırsız. Aynı oyuncuyu iki kez kullanamazsın.',
  'rules.grid.5': 'Süreli oyunda her yanlış tahmin süreden 2 saniye düşer.',
  'rules.grid.6': 'Oyun dokuz kutu dolunca, pes edince ya da süre bitince sona erer.',
  'rules.grid.scoring':
      'Her dolu kutu 10 puan, tahta dolarsa +10. Zor mod ve kısa süre puanı artırır. Süresiz oynarsan puan yok.',
  // Ekran: Bingo kuralları
  'rules.bingo.summary':
      '12 kutulu bir kart var: kulüpler, milli takımlar, ligler ve başarılar. '
      'Desteden oyuncular sırayla gelir, her birini uyduğu kutuya koy.',
  'rules.bingo.1': 'Gelen oyuncuyu kariyerine uyan kutuya dokunarak yerleştir. Uyan kutu yoksa pas geç.',
  'rules.bingo.2':
      'Kutunun altındaki küçük yazı ne sorulduğunu söyler. Örnek: "Afrika" kutusu: Afrika ülkelerinden bir oyuncu. '
      '"80 M€+" kutusu: en az 80 milyon euroya transfer olmuş bir oyuncu.',
  'rules.bingo.3':
      'Yanlış kutuya dokunursan oyuncu gitmez, başka kutu deneyebilirsin. Süreli oyunda her yanlış kutu 2 saniye götürür.',
  'rules.bingo.4':
      'Pas sınırsız. Pas geçtiğin oyuncu, boş kutulardan birine uyduğu sürece sırası gelince tekrar gelir; kutuya '
      'yerleşen oyuncu bir daha gelmez.',
  'rules.bingo.5':
      'Arada hiçbir kutuya uymayan birkaç oyuncu da gelir, onları pas geç. Kart her zaman tamamen doldurulabilir.',
  'rules.bingo.6':
      'Zorluk modu yok, herkes aynı kartı oynar. Oyun kart dolunca, pes edince ya da süre bitince sona erer.',
  'rules.bingo.scoring': 'Her dolu kutu 8 puan, kart dolarsa +4. Kısa süre puanı artırır. Süresiz oynarsan puan yok.',
  // Ekran: Top 10 kuralları
  'rules.top10.summary':
      'Ekranda bir liste başlığı var, ör. "Galatasaray\'ın en pahalı 10 transferi". Listedeki 10 oyuncuyu bul.',
  'rules.top10.1':
      'Oyuncunun adını yaz ve listeden seç. Sırayı bilmen gerekmez, bulduğun oyuncu kendi sırasına yerleşir.',
  'rules.top10.2':
      'Her satırda oyuncunun uyruğu, bedel ya da maç sayısı gibi sorularda değeri de ipucu olarak görünür.',
  'rules.top10.3':
      'Bazı listeler kronolojiktir (en yeniden eskiye), ör. "Bayern\'in son 10 sezonda en golcüleri". Satırda sezon ya da '
      'yıl aralığı görünür. Aynı kişi birden fazla satırdaysa tek tahmin hepsini doldurur: Lewandowski üç sezon '
      'listedeyse üç satır birden dolar.',
  'rules.top10.4':
      'Bazı listelerde cevap teknik direktör ya da kulüptür, ör. "Fenerbahçe\'nin son 10 teknik direktörü"; arama '
      'kutusu ona göre değişir.',
  'rules.top10.5':
      '3 canın var. Listede olmayan cevap bir can götürür; daha önce denediğin cevap sayılmaz, can da götürmez.',
  'rules.top10.6': 'Sadece eğlenmek istersen cansız oyna: istediğin kadar tahmin edersin ama puan almazsın.',
  'rules.top10.7':
      'Zorluk modu ve süre yok, herkes aynı listeyi oynar. Oyun 10 satır dolunca, canların bitince ya da pes edince sona erer.',
  'rules.top10.scoring':
      'Her dolan satır 10 puan. Hepsini bulursan kalan her can +10 puan. Cansız oynarsan puan yok.',
  // Ekran: Kariyer kuralları
  'rules.career.summary':
      'Ekranda bir futbolcunun kulüp kariyeri var, eskiden yeniye. Bu yolu izleyen futbolcuyu bul.',
  'rules.career.1': '5 soru var. Her soruda futbolcunun adını yaz ve listeden seç.',
  // Not: "K" harfi career.loan_badge ile aynı olmalı
  'rules.career.2':
      'Her durakta kulübün yanında yıllar yazar. "K" işareti kiralık demek; altyapı ve B takımları yolda görünmez.',
  'rules.career.3':
      'Her soruda tek hakkın var. Bilmiyorsan "Bilmiyorum" de; doğru da bilsen yanlış da, cevap görünür ve sıradaki '
      'soruya geçilir.',
  'rules.career.4':
      'Takılırsan tahminden önce iki ipucu açabilirsin: önce uyruğun bayrağı ve doğum yılı, sonra ismin baş harfleri.',
  'rules.career.5': 'Aynı yolu izleyen başka bir futbolcu da doğru sayılır.',
  'rules.career.6': 'Zorluk, sorulardaki futbolcuların ne kadar tanındığına göre değişir.',
  'rules.career.scoring':
      'Her doğru 20 puan; bir ipucuyla 14, iki ipucuyla 8. Zor mod ve kısa süre puanı artırır, ipucusuz hepsini bilene '
      'hız bonusu var. Süresiz oynarsan puan yok.',

  // Ekran: Oyun önizlemesindeki çizimli örnekler
  // Not: iki oyuncunun arasındaki küçük yazı
  'example.vs': 'vs',
  'example.player_1': '1. oyuncu',
  'example.player_2': '2. oyuncu',
  'example.fee': '95 mn €',
  'example.next_player': 'Sıradaki',
  // Not: dar kutu, kısa olmalı (Şampiyonlar Ligi)
  'example.champions_league': 'Ş. Ligi',
  // Not: dar kutu, kısa olmalı (Premier Lig şampiyonluğu)
  'example.premier_league_title': 'Premier Lig şamp.',
  'example.top10_title': "PSG'nin en pahalı 10 transferi",
  'country.br': 'Brezilya',
  'country.fr': 'Fransa',
  'country.pt': 'Portekiz',
  'achievement.world_cup': 'Dünya Kupası',

  // Ekran: Oyun başlangıcı (zorluk, süre ve can seçimi)
  'setup.single_mode_note': 'Tek mod · günde bir oyun',
  'setup.difficulty_note': 'Kolay, Orta ya da Zor · günde bir zorluk',
  'setup.got_it_start': 'Anladım · başla',
  'setup.got_it_mode': 'Anladım · mod seç',
  'setup.got_it_timer': 'Anladım · süre seç',
  'setup.got_it_difficulty': 'Anladım · zorluk seç',
  'setup.back_to_rules': '← Kurallara dön',
  'setup.change_difficulty': '← Zorluğu değiştir',
  'setup.one_difficulty_today': 'Bugün yalnızca bir zorluk oynayabilirsin.',
  'setup.step_difficulty': '1 · Zorluk seç',
  'setup.step_timer': '2 · Süre seç',
  'setup.choose_timer': 'Süre seç',
  'setup.choose_timer_hint': 'Süreyi seç, sonra başla.',
  'setup.choose_timer_points': 'Süre seç, puanını gör',
  'setup.choose_mode': 'Mod seç',
  'setup.choose_mode_hint': 'Nasıl oynamak istediğini seç.',
  'setup.lives_title': '3 Can',
  'setup.lives_body': 'Listede olmayan oyuncu bir can götürür. Puan kazanırsın.',
  // Not: paylaşım kartında da büyük harfle görünür
  'setup.no_lives_title': 'Cansız',
  'setup.no_lives_body': 'İstediğin kadar tahmin et, sadece eğlence için. Puan ve liderlik tablosu yok.',
  'setup.with_points': 'puanlı',
  'setup.without_points': 'puansız',
  'setup.mode_locked': 'Başladıktan sonra bugün mod değiştirilemez.',
  'setup.untimed_no_board': 'Süresiz oyunlar tabloya girmez',
  'setup.timer_earns_points': 'Bu süreyle puan kazanırsın',
  'setup.max_points': '{count, plural, other{En fazla # puan}}',
  // Not: süre kutusunda sayının yanındaki birim; büyük harfle görünür
  'setup.seconds_unit': 'saniye',
  // Not: süre kutusunda ∞ işaretinin yanında; büyük harfle görünür
  'setup.untimed_unit': 'süresiz',
  'setup.timer_runs':
      'Süre bütün oyun içindir ve oyundan çıksan da işler. Süre bitmediyse kaldığın yerden devam edersin.',
  'setup.choice_locked':
      'Başladıktan sonra bugün başka zorluk ya da süre seçilemez. Süre oyundan çıksan da işler; '
      'bitmediyse kaldığın yerden devam edersin.',
  // Not: düğme, ör. "60 SN BAŞLA"
  'setup.start_timer': '{timer} başla',
  // Not: düğme, ör. "ZOR · 60 SN BAŞLA"
  'setup.start_difficulty_timer': '{difficulty} · {timer} başla',

  // Ekran: Bütün oyun ekranları, açılış mesajları
  'game.session_closed': 'Oturumun kapanmış görünüyor. Lütfen tekrar giriş yap.',
  'game.load_failed': 'Oyun yüklenemedi. İnternet bağlantını kontrol edip tekrar dene.',
  'game.send_failed': 'Cevap gönderilemedi. İnternet bağlantını kontrol edip tekrar dene.',
  'game.other_difficulty_played': 'Bu oyunu bugün başka bir zorlukta oynadın.',
  // Not: game.other_difficulty_played ya da grid.other_difficulty_played cümlesinin başlığı
  'game.one_shot_used': 'Bugünkü hakkını kullandın',
  'game.not_ready': 'Bugünün oyunu henüz hazır değil',
  // Not: başlık; altında skor ve game.next_puzzle_in yazar
  'game.already_played': 'Bugünkünü oynadın',
  'game.already_played_score': 'Skorun: {correct}/{total} doğru',
  // Not: {countdown} = "5 sa 12 dk" (format.hours_minutes) ya da "12 dk" (format.minutes)
  'game.next_puzzle_in': 'Yeni soruya {countdown} kaldı.',
  // Ekran: Bütün oyun ekranları, oyun sırasında
  'game.question_progress': 'Soru {current}/{total}',
  'game.correct_count': '{count, plural, other{# doğru}}',
  'game.boxes_progress': '{filled}/{total} kutu',
  'game.correct': 'Doğru',
  'game.wrong': 'Yanlış',
  // Not: Kesişim ve Kariyer'de soruyu boş geçme düğmesi ve sonucu
  'game.dont_know': 'Bilmiyorum',
  'game.skipped': 'Boş geçildi',
  // Not: yanlış cevapta sayacın yanında kısa süre görünür
  'game.time_penalty': '−2 sn',
  'game.give_up': 'Pes et',
  'game.give_up_title': 'Pes etmek istiyor musun?',

  // Ekran: Bitiş ekranı (bütün oyunlar)
  'result.time_up': 'Süre doldu',
  'result.game_over': 'Oyun bitti',
  'result.perfect': 'Kusursuz',
  'result.great': 'Çok iyi',
  'result.good': 'İyi iş',
  'result.not_bad': 'Fena değil',
  'result.not_today': 'Bugün olmadı',
  // Not: büyük skorun yanındaki birim, ör. "4/5 doğru"
  'result.unit_correct': 'doğru',
  // Not: büyük skorun yanındaki birim, ör. "7/9 kutu"
  'result.unit_boxes': 'kutu',
  // Not: büyük skorun yanındaki birim, ör. "6/10 oyuncu"
  'result.unit_players': 'oyuncu',
  // Not: büyük skorun yanındaki birim, ör. "6/10 satır"
  'result.unit_rows': 'satır',
  'result.new_game_note': 'yeni oyun gece yarısı tahtaya yazılır',
  // Not: soru soru sonuçların başlığı; büyük harfle görünür
  'result.summary': 'Özet',
  'result.your_answer': 'Cevabın: {answer}',
  'result.not_answered': 'Cevaplanmadı',
  'result.correct_answer': 'Doğru cevap: {answer}',
  'result.share': 'Sonucu paylaş',
  'result.missing_player': 'Eksik oyuncu mu var? Bildir',

  // Ekran: Bitiş ekranı, puan kartı
  // Not: büyük puanın yanındaki birim, ör. "+120 puan"
  'points.unit': '{count, plural, other{puan}}',
  'points.see_leaderboard': 'Sıralamaya bak →',
  'points.untimed': 'Süresiz oynadın, bu oyun tabloya girmez.',
  'points.no_lives': 'Cansız oynadın, bu oyun tabloya girmez.',
  'points.none': 'Bu oyundan puan alamadın.',
  'points.streak_saved': 'Dün oynamadın ama seri koruman serini kurtardı 🛡️',

  // Ödüllü reklam (070)
  'ad.time_up_title': 'Süre doldu! Devam etmek ister misin?',
  'ad.extra_time_button': 'Reklam izle, +{seconds} sn',
  'ad.out_of_lives_title': 'Canların bitti! Bir can daha?',
  'ad.extra_life_button': 'Reklam izle, +1 can',
  'ad.decline': 'Bitir',
  'ad.offer_expires': '{seconds} sn içinde kapanır',
  'ad.verifying': 'Ödül kontrol ediliyor…',
  'ad.reward_failed': 'Ödül alınamadı.',
  'ad.extended_note': 'Ek süreyle oynadın, puanın toplam süreye göre hesaplandı. Hız bonusu yok.',
  'ad.extra_life_note': 'Reklamla gelen can, kalan can bonusuna girmez.',
  'ad.freeze_button': 'Reklam izle, seri korumayı hemen doldur',
  'ad.freeze_done': 'Seri koruma hazır 🛡️',
  'ad.freeze_used_week': 'Bu hafta reklamla doldurdun. Sonraki hak {date}.',
  'ad.preferences': 'Reklam tercihlerim',
  'ad.preferences_body': 'Kişiselleştirilmiş reklam iznini değiştir',
  'ad.preferences_failed': 'Reklam tercihleri açılamadı. Tekrar dene.',

  // Ekran: Bitiş ekranı, kusursuz bitiş cümlesi
  'perfect.crossover': 'Beş kesişimin beşini de buldun. Kusursuz!',
  'perfect.transfer_fee': 'Bütün bonservisleri doğru bildin. Kusursuz!',
  'perfect.grid': 'Dokuz kutunun dokuzu da dolu. Kusursuz bir tahta!',
  'perfect.bingo': 'Kartta boş kutu kalmadı. Tam bingo!',
  'perfect.top10': 'Listenin onunu da buldun. Kusursuz!',
  'perfect.career': 'Beş kariyerin beşini de bildin. Kusursuz!',

  // Ekran: Bitiş ekranı, diğer oyuncularla kıyas
  'comparison.timed_only': 'Kıyas sadece süreli oyunlarda yapılır.',
  'comparison.lives_only': 'Kıyas sadece canlı oyunlarda yapılır.',
  'comparison.waiting': 'Kıyas için biraz daha oyuncu bekleniyor.',
  'comparison.best_today': 'Bugün herkesten iyisin! 🏆',
  'comparison.tough_day': 'Bugün zor geçti. Yarın yeni tahta var.',
  // Not: {percent} hazır yüzdedir (%72), vurgulu yazılır. {suffix} Türkçe ektir ('sinden), İngilizcede kullanılmaz. {count} en az 10
  'comparison.better_than': 'Bugün bitiren {count} kişinin {percent}{suffix} iyisin.',
  // Not: ekran okuyucu metni
  'comparison.distribution_semantics': 'Skor dağılımı',

  // Ekran: Izgara bitişi, nadirlik
  'rarity.score': 'Nadirlik: {score}',
  'rarity.lower_is_rarer': 'Ne kadar düşükse o kadar nadir',
  'rarity.needs_players': 'Nadirlik için en az 10 kişinin bitirmesi gerekiyor',
  'rarity.few_filled': 'Bu kutuyu az kişi doldurdu',
  'rarity.most_picked': 'Bu kutuya en çok yazılanlar',
  'rarity.nobody_filled': 'Bu kutuyu bugün henüz kimse doldurmadı.',
  'rarity.left_empty': 'Bu kutuyu boş bıraktın.',
  // Not: ardından oyuncunun adı gelir
  'rarity.your_player': 'Senin oyuncun:',

  // Ekran: Kesişim oyunu
  'crossover.question': 'İki takımda da forma giymiş bir oyuncu bul',
  'crossover.rules_skip': 'Bilmiyorsan "Bilmiyorum"a bas, sıradaki iki takım gelir. Boş geçtiğin soru puan getirmez.',

  // Ekran: Kariyer oyunu
  'career.question': 'Bu kulüp yolu hangi futbolcunun?',
  'career.search_placeholder': 'futbolcu yaz…',
  'career.dont_know': 'Bilmiyorum',
  'career.open_hint': 'İpucu aç',
  'career.open_second_hint': 'İkinci ipucunu aç',
  // Not: points "20 → 14" gibi görünür
  'career.hint_effect': 'Doğru cevap {points} puan',
  'career.hint_failed': 'İpucu açılamadı. İnternet bağlantını kontrol edip tekrar dene.',
  'career.hint_label': 'İpucu {number}:',
  'career.skip_title': 'Bu soruyu boş geç?',
  'career.skip_body': 'Boş geçilen soru yanlış sayılır, cevap gösterilir ve sıradaki soru gelir.',
  'career.skip': 'Boş geç',
  'career.skipped': 'Boş geçildi',
  // Not: bitiş özetinde, sorudaki açılmış ipucu sayısı
  'career.hints_used': '{count, plural, other{# ipucu}}',
  'career.same_path': 'Aynı yol: {names}',
  // Not: kiralık durağın yanındaki rozet, tek harf
  'career.loan_badge': 'K',
  // Not: ekran okuyucu metni
  'career.loan_semantics': 'Kiralık',

  // Ekran: Bonservis oyunu
  'transfer_fee.question': 'Alttaki oyuncunun kariyeri boyunca ödenen toplam bonservis daha fazla mı, daha az mı?',
  'transfer_fee.less': 'Daha az',
  'transfer_fee.more': 'Daha fazla',
  // Not: iki oyuncu kartının arasındaki rozet
  'transfer_fee.vs': 'VS',
  // Not: {amount} iki oyuncu arasındaki fark, ör. "Neymar, 42 M€ daha pahalı"
  'transfer_fee.difference': '{name}, {amount} daha pahalı',
  'transfer_fee.see_results': 'Sonuçları gör',

  // Ekran: Izgara oyunu
  'grid.not_ready': 'Bugünün tahtası henüz hazır değil',
  'grid.other_difficulty_played':
      'Bugünün Izgarasını başka bir zorlukta oynadın.',
  'grid.give_up_body': "Oyun şu anki skorunla ({score}/{total}) biter. Bugün Izgara'yı tekrar oynayamazsın.",
  'grid.guess_count': '{count, plural, other{# tahmin}}',
  'grid.hint':
      'Satır ve sütundaki iki takımda da oynamış oyuncuları bul. Oyuncu tek kutuya uyuyorsa oraya kendiliğinden '
      'yerleşir; birden fazla kutuya uyuyorsa hangisine koyacağını sen seçersin.',
  'grid.already_used': 'Zaten kullandın',
  'grid.already_used_body': '{name} bu tahtada zaten var',
  'grid.no_fit': '{name} boş kutuların hiçbirine uymuyor',
  'grid.choose_box': 'Kutuyu seç',
  'grid.choose_box_body': '{name} birden fazla kutuya uyuyor. Koymak istediğin sarı kutuya dokun.',
  // Not: ekran okuyucu metni
  'grid.place_here_semantics': 'Oyuncuyu bu kutuya koy',
  'grid.new_board': 'Yeni tahta gece yarısı açılıyor.',
  'grid.example_answers': 'Boş kutularda örnek doğru cevaplar gösteriliyor.',

  // Ekran: Bingo oyunu
  'bingo.not_ready': 'Bugünün kartı henüz hazır değil',
  'bingo.give_up_body': "Oyun şu anki skorunla ({score}/{total}) biter. Bugün Bingo'yu tekrar oynayamazsın.",
  'bingo.tap_box': 'Uyduğu kutuya dokun',
  // Not: düğme ve son hamlenin başlığı
  'bingo.pass': 'Pas',
  'bingo.passed': '{name} geçildi',
  'bingo.hint':
      'Gelen oyuncuyu uyduğu kategorinin kutusuna koy. Yanlış kutuda oyuncu gitmez, başka kutu deneyebilirsin. '
      'Uyan kutu yoksa pas geç.',
  'bingo.no_fit': '{name} {category} kutusuna uymuyor, başka kutu dene',
  // Not: kart tamamen dolunca bitiş başlığı
  'bingo.full_card': 'Bingo!',
  'bingo.new_card': 'Yeni kart gece yarısı açılıyor.',
  'bingo.example_answers': 'Boş kutularda desteden uyan bir oyuncu gösteriliyor.',
  'bingo.box_rate_note': 'Kutulardaki sayı, bugün o kutuyu dolduranların oranı.',

  // Ekran: Bingo kutuları ve Izgara başlıkları, adın altındaki küçük yazı
  // Not: üstte kulüp adı yazar
  'category.club': 'kulübünde oynadı',
  // Not: üstte ülke adı yazar
  'category.national_team': 'milli takımda oynadı',
  // Not: üstte lig adı yazar
  'category.league': 'liginde oynadı',
  // Not: üstte başarının adı yazar, ör. "Dünya Kupası"
  'category.achievement': 'kazandı',
  // Not: üstte kıta adı yazar, ör. "Afrika"
  'category.continent': 'uyruklu',
  // Not: üstte "80 M€+" yazar
  'category.transfer': 'bedelle transfer oldu',

  // Ekran: Top 10 oyunu
  // Not: cevap tipi; {noun} olarak cümlelerin içine girer
  'top10.noun_player': 'oyuncu',
  // Not: cevap tipi; {noun} olarak cümlelerin içine girer
  'top10.noun_manager': 'teknik direktör',
  // Not: cevap tipi; {noun} olarak cümlelerin içine girer
  'top10.noun_club': 'kulüp',
  // Not: cevap tipi, çoğul; {nouns} olarak cümlelerin içine girer
  'top10.nouns_player': 'oyuncular',
  // Not: cevap tipi, çoğul; {nouns} olarak cümlelerin içine girer
  'top10.nouns_manager': 'teknik direktörler',
  // Not: cevap tipi, çoğul; {nouns} olarak cümlelerin içine girer
  'top10.nouns_club': 'kulüpler',
  'top10.search_player': 'Oyuncu ara…',
  'top10.search_manager': 'Teknik direktör ara…',
  'top10.search_club': 'Kulüp ara…',
  'top10.not_ready': 'Bugünün listesi henüz hazır değil',
  'top10.give_up_body': "Oyun şu anki skorunla ({score}/{total}) biter. Bugün Top 10'u tekrar oynayamazsın.",
  // Not: büyük harfle görünür
  'top10.no_lives_badge': 'Cansız · puansız',
  // Not: öneri listesinde daha önce denenmiş cevabın etiketi; büyük harfle görünür
  'top10.tried': 'denendi',
  // Not: ekran okuyucu metni
  'top10.lives_left_semantics': '{count, plural, other{# can kaldı}}',
  'top10.no_lives_hint': 'Cansız oynuyorsun: istediğin kadar tahmin edebilirsin.',
  'top10.lives_hint': 'Listede olmayan {noun} bir can götürür.',
  'top10.hint_last10':
      'Liste en yeniden eskiye sıralı; her satırda sezon ya da yıl aralığı var. Aynı {noun} birden fazla satırdaysa '
      'tek tahmin hepsini doldurur.',
  'top10.hint_players':
      'Listedeki oyuncuları bul. Her satırda oyuncunun uyruğunun bayrağı var; bulduğun oyuncu kendi sırasına '
      'yerleşir.',
  'top10.hint_others': 'Listedeki {nouns} bul; bulduğun {noun} kendi sırasına yerleşir.',
  'top10.already_tried': 'Zaten denedin',
  'top10.already_tried_body': '{name} daha önce denendi',
  'top10.rows_filled': '{count, plural, other{# satır!}}',
  'top10.filled_rank': '{name} → {rank}. sıra',
  // Not: {ranks} = "1., 4. ve 7." (top10.rank_item ve format.list_and ile kurulur)
  'top10.filled_ranks': '{name} → {ranks} sıra',
  'top10.rank_item': '{rank}.',
  'top10.not_in_list': 'Listede değil',
  'top10.not_in_list_body': '{name} bu listede yok',
  'top10.not_in_list_life_lost': '{name} bu listede yok · bir can gitti',
  'top10.new_list': 'Yeni liste gece yarısı açılıyor.',
  // Not: ardından top10.missed_in_red gelir
  'top10.out_of_lives': 'Canların bitti.',
  'top10.missed_in_red': 'Bulamadığın {nouns} kırmızıyla gösteriliyor.',
  'top10.report_list': 'Bu listede hata mı var? Bildir',

  // Ekran: Oyuncu yazma alanı (Kesişim, Izgara, Top 10)
  'search.placeholder': 'oyuncu yaz…',
  // Not: öneri listesinde Izgara'da kullanılmış oyuncunun etiketi; büyük harfle görünür
  'search.on_board': 'tahtada',
  'search.pick_from_list': 'Listeden bir oyuncu seç.',
  'search.change_hint': 'Değiştirmek için × ile kaldır.',
  // Not: common.no_name_match cümlesinin ardından gelir
  'search.try_surname': 'Soyadıyla ya da farklı yazımla dene.',

  // Ekran: Eksik oyuncu / hatalı liste bildirimi
  'report.reported': 'Bildirildi',
  'report.list_title': 'Listede hata bildir',
  'report.player_title': 'Eksik oyuncu bildir',
  'report.list_body': 'Listede eksik ya da yanlış biri varsa yaz, inceleyelim.',
  'report.player_body': 'Doğru bildiğin bir oyuncu kabul edilmediyse yaz, inceleyelim.',
  // Not: numaralı adım başlığı, ör. "1. KUTUYU SEÇ"
  'report.step': '{number}. {title}',
  'report.choose_box': 'Kutuyu seç',
  'report.choose_player': 'Oyuncuyu seç',
  'report.write_name': 'İsmini yaz',
  'report.note': 'Not (isteğe bağlı)',
  'report.note_hint': "ör. 2019'da kiralık oynadı",
  'report.player_name': 'Oyuncunun adı',
  'report.missing_or_wrong': 'Eksik ya da yanlış olan',
  'report.back_to_search': 'Aramaya dön',
  'report.search_player': 'Oyuncu ara…',
  'report.not_listed': 'Listede yok, ismini yaz',
  // Ekran: Kariyer, hatalı yol bildirimi
  'report.path_title': 'Hatalı yol bildir',
  'report.path_body': 'Bir sorudaki kulüp yolu yanlış ya da eksikse yaz, inceleyelim.',
  'report.choose_question': 'Soruyu seç',
  'report.question': 'Soru {number}',
  'report.path_note': 'Ne yanlış?',
  'report.path_note_hint': "ör. 2015'te Porto'ya kiralık gitti, yolda yok",
  'report.path_other_player': 'Bu yol başka bir futbolcunun da mı? (isteğe bağlı)',
  'report.error_limit': 'Bugün en fazla 10 bildirim yapabilirsin. Yarın tekrar dene.',
  'report.error_not_finished': 'Bildirim sadece bitmiş oyunda yapılabilir.',
  'report.error_too_long': 'Yazdığın metin çok uzun.',
  'report.error_empty': 'Bir oyuncu seç ya da ismini yaz.',
  'report.error_no_box': 'Bir kutu seç.',
  'report.error_no_player': 'Bu oyuncu bulunamadı.',
  'report.error_failed': 'Gönderilemedi. Bağlantını kontrol et.',

  // Ekran: Sıralama (liderlik tablosu)
  'leaderboard.today': 'Bugün',
  'leaderboard.this_week': 'Bu Hafta',
  'leaderboard.all_time': 'Tüm Zamanlar',
  'leaderboard.all_games': 'Hepsi',
  'leaderboard.scoring': 'Puanlama',
  'leaderboard.scoring_1': 'Her doğru cevap ve her dolu kutu puan getirir.',
  'leaderboard.scoring_2': 'Zor mod ve kısa süre puanı artırır.',
  'leaderboard.scoring_3': 'Oyunu kusursuz ve hızlı bitirene bonus var.',
  'leaderboard.scoring_4': 'Süresiz oyunlar tabloya girmez. Top 10 her zaman puanlıdır.',
  'leaderboard.shown_as': "Tabloda ''{name}'' görünüyorsun.",
  'leaderboard.choose_nickname': 'Takma ad seç →',
  'leaderboard.empty_today': 'Bugün tahta boş. İlk puanı sen yaz.',
  'leaderboard.empty_week': 'Bu hafta tahta boş. İlk puanı sen yaz.',
  'leaderboard.empty_all_time': 'Tahta boş. İlk puanı sen yaz.',
  // Not: ardından leaderboard.play_timed gelir
  'leaderboard.no_points_today': 'Bugün puanlı oyun oynamadın.',
  // Not: ardından leaderboard.play_timed gelir
  'leaderboard.no_points_week': 'Bu hafta puanlı oyun oynamadın.',
  // Not: ardından leaderboard.play_timed gelir
  'leaderboard.no_points_all_time': 'Henüz puanlı oyun oynamadın.',
  'leaderboard.play_timed': 'Süreli bir oyun oyna, tabloya gir.',
  // Not: kullanıcının kendi satırı
  'leaderboard.you': '{name} (sen)',
  'leaderboard.games_count': '{count, plural, other{# oyun}}',
  // Not: kullanıcı ilk 50'de değilse alttaki satır, ör. "Sen · 73. · 1.240 puan"
  'leaderboard.my_row': 'Sen · {rank}. · {count, plural, other{# puan}}',
  'leaderboard.load_failed': 'Sıralama yüklenemedi.',
  // Ekran: Sıralama, başkasının takma adını bildirme
  'nickname_report.title': 'Bu adı bildir',
  'nickname_report.body': "''{name}'' uygunsuz bir takma ad mı? Bildirimini inceleyeceğiz.",
  'nickname_report.button': 'Bildir',
  'nickname_report.error_too_early': 'Ad bildirmek için en az 3 farklı gün oyun bitirmiş olman gerekir.',
  'nickname_report.error_default_name': 'Bu ad bildirilemez.',
  'nickname_report.error_own_name': 'Kendi adını bildiremezsin.',
  'nickname_report.error_failed': 'Bildirim gönderilemedi. Tekrar dene.',

  // Ekran: Takma ad sayfası
  'nickname.title': 'Takma adın',
  'nickname.body': 'Sıralamada bu ad görünür. Google adın ve fotoğrafın gösterilmez.',
  'nickname.placeholder': 'ör. tribun_kartali',
  'nickname.rules': '3-16 karakter; harf, rakam, _ ve .',
  'nickname.confirm_title': 'Takma adın kaydedilsin mi?',
  'nickname.confirm_body': 'Takma adını 7 gün boyunca değiştiremezsin. Devam?',
  'nickname.reset_title': 'Takma adın sıfırlandı',
  'nickname.reset_body':
      'Takma adın bildirildiği için sıfırlandı, yeni bir ad seç. Puanın ve sıralamadaki yerin duruyor.',
  'nickname.later': 'Sonra',
  'nickname.choose_new': 'Yeni ad seç',
  'nickname.error_invalid': '3-16 karakter; harf, rakam, _ ve . kullanılabilir',
  'nickname.error_forbidden': 'Bu takma ad kullanılamaz',
  'nickname.error_taken': 'Bu takma ad alınmış',
  'nickname.error_too_early': 'Takma adını 7 günde bir değiştirebilirsin',
  'nickname.error_locked': 'Takma adını değiştiremezsin',
  'nickname.error_reset_name': 'Bu ad bildirildiği için kullanılamaz, başka bir ad seç',
  'nickname.error_failed': 'Takma ad kaydedilemedi. İnternet bağlantını kontrol edip tekrar dene.',

  // Ekran: Profilim
  'profile.nickname': 'Takma ad',
  'profile.nickname_default': '{name} · sıralamada bu ad görünüyor',
  'profile.nickname_change_date': 'Takma adını {date} tarihinde değiştirebilirsin.',
  // Not: İstatistiklerim sayfasının başlığında büyük harfle görünür
  'profile.statistics': 'İstatistiklerim',
  // Not: iki dilde aynı yazılır, yanlış dili seçen kullanıcı da satırı tanısın
  'profile.language': 'Dil / Language',
  'profile.reminder': 'Günlük hatırlatma',
  'profile.reminder_body': "O gün oyun bitirmediysen akşam 20.00'de",
  'profile.privacy': 'Gizlilik politikası',
  'profile.link_failed': 'Bağlantı açılamadı: {link}',
  'profile.sign_out': 'Çıkış yap',
  'profile.sign_out_title': 'Çıkış yapılsın mı?',
  'profile.sign_out_body': 'Tekrar oynamak için Google hesabınla yeniden giriş yapman gerekecek.',
  'profile.sign_out_failed': 'Çıkış yapılamadı. Bağlantını kontrol edip tekrar dene.',
  'profile.delete_account': 'Hesabımı sil',
  'profile.delete_note': 'Hesabın ve bütün oyun geçmişin kalıcı olarak silinir.',
  'profile.delete_title': 'Hesabın silinsin mi?',
  'profile.delete_body': 'Tüm oyun geçmişin silinecek, geri alınamaz.',
  'profile.delete_confirm_title': 'Emin misin?',
  'profile.delete_confirm_body':
      'Hesabın ve bütün oyun geçmişin kalıcı olarak silinecek. Bu işlem geri alınamaz.',
  'profile.delete_failed': 'Hesap silinemedi. Bağlantını kontrol edip tekrar dene.',

  // Ekran: İstatistiklerim
  'stats.games_finished': 'Bitirilen oyun',
  'stats.total_points': 'Toplam puan',
  'stats.first_game': 'İlk oyun',
  'stats.days_played': 'Oynanan gün',
  'stats.average': 'Ortalama',
  'stats.best': 'En iyi',
  'stats.points': 'Puan',
  'stats.streak': '🔥 {count, plural, other{# gün}} · En uzun {longest}',
  'stats.freeze_ready': '🛡️ Seri koruma hazır',
  'stats.freeze_ready_in': '🛡️ Seri koruma {count, plural, other{# gün}} sonra hazır',
  'stats.freeze_explained':
      'Seri koruma: Bir gün oynamazsan serin bozulmaz. Bu hak 7 günde bir yenilenir. '
      'Art arda iki gün kaçırırsan seri sıfırlanır.',
  'stats.empty': 'Henüz bitirilmiş oyunun yok. İlk oyununu bitirince istatistiklerin burada görünür.',
  'stats.load_failed': 'İstatistikler yüklenemedi.',

  // Ekran: Sonucu paylaş sayfası
  'share.title': 'Sonucunu paylaş',
  // Not: kartın biçimi (Instagram hikayesi, 9:16)
  'share.format_story': 'Hikaye',
  // Not: kartın biçimi (1:1)
  'share.format_square': 'Kare',
  'share.button': 'Paylaş',
  'share.failed': 'Paylaşım açılamadı.',
  // Ekran: Paylaşım kartı (görsel)
  'share.daily_board': 'Günün tahtası',
  'share.daily_card': 'Günün kartı',
  'share.daily_list': 'Günün listesi',
  'share.daily_questions': 'Günün soruları',
  'share.challenge_boxes': 'Sen kaç kutu doldurursun?',
  'share.challenge_find': 'Sen kaçını bulursun?',
  'share.challenge_know': 'Sen kaçını bilirsin?',
  'share.challenge_square': 'Sen kaç yaparsın?',
  // Ekran: Paylaşım kartı (görsel) ve paylaşım metni
  'share.points': '{count, plural, other{# puan}}',
  'share.streak': '{count, plural, other{# gün seri}}',
  'share.rarity': 'Nadirlik {score}',
  // Ekran: Paylaşım metni, son satır
  // Not: {link} uygulamanın Play Store adresi
  'share.call_to_action': 'Futbolu bildiğini mi düşünüyorsun? Kanıtla 👉 {link}',

  // Ekran: Akşam hatırlatması (bildirim)
  'notification.reminder': 'Bugünün bulmacaları seni bekliyor 🔥',
  'notification.reminder_streak':
      '{count, plural, other{Bugünün bulmacaları seni bekliyor 🔥 # günlük serini kaçırma}}',
  // Not: telefonun bildirim ayarlarında görünür
  'notification.channel_name': 'Günlük hatırlatma',
  // Not: telefonun bildirim ayarlarında görünür
  'notification.channel_description': "O gün oyun oynamadıysan akşam 20.00'de hatırlatır",

  // Ekran: Bildirim izni sayfası
  'notification_permission.title': 'Serini kaçırma',
  'notification_permission.body':
      "O gün hiç oynamadıysan akşam 20.00'de tek bir hatırlatma gönderelim. Başka bildirim yok.",
  'notification_permission.allow': 'Bildirimleri aç',
  'notification_permission.not_now': 'Şimdi değil',
  'notification_permission.system_note':
      "Sonra telefonun izin penceresi açılır, oradan 'İzin ver'e dokun. Profilim sayfasından istediğin zaman kapatabilirsin.",
  // Not: örnek bildirimin saati
  'notification_permission.sample_time': '· 20:00',

  // Ekran: Kış teması, ana sayfadaki kar düğmesi ve Profilim'deki anahtar (1 Mart 2027'de silinecek)
  'winter.turn_off': 'Karı kapat',
  'winter.turn_on': 'Karı aç',
  'winter.turned_off': 'Kar yağışı kapatıldı',
  'winter.turned_on': 'Kar yağışı açıldı',
  'winter.snowfall': 'Kar yağışı',
  'winter.snowfall_body': 'Kış boyunca ana ekranda kar yağar',

  // ---------------- Sunucudan gelen içerik ----------------
  // Gece işi bu anahtarları ve değerlerini yazar (backend Metinler.cs), metni sunucu_metni.dart kurar.
  // {club_gen}, {league_loc} ... ekli hâllerdir, yalnız Türkçede vardır (tr_ekler.dart).
  // Ekran: Top 10, soru başlığı
  // Not: ör. "Galatasaray'ın en pahalı 10 transferi"
  'top10.title.club_record_signings': '{club_gen} en pahalı 10 transferi',
  // Not: ör. "Galatasaray'ın en pahalı 10 satışı"
  'top10.title.club_record_sales': '{club_gen} en pahalı 10 satışı',
  // Not: ör. "Premier Lig'in en pahalı 10 transferi"
  'top10.title.league_record_signings': '{league_gen} en pahalı 10 transferi',
  // Not: ör. "En pahalı 10 Brezilyalı oyuncu"
  'top10.title.most_expensive_by_nationality': 'En pahalı 10 {nationality} oyuncu',
  // Not: {season} = 2018/19
  'top10.title.season_record_signings': '{season} sezonunun en pahalı 10 transferi',
  // Not: ör. "Süper Lig'den ayrılan en pahalı 10 oyuncu"
  'top10.title.league_record_departures': '{league_abl} ayrılan en pahalı 10 oyuncu',
  // Not: ör. "José Mourinho döneminde Manchester United'ın en pahalı 10 transferi (2016–2018)"
  'top10.title.manager_record_signings': '{manager} döneminde {club_gen} en pahalı 10 transferi ({years})',
  // Not: ör. "2010 FIFA Ballon d'Or sıralamasında ilk 10"; {award} = award.* anahtarları
  'top10.title.award_ranking': '{year} {award} sıralamasında ilk 10',
  // Not: ör. "2005/06 Premier Lig gol krallığı: ilk 10"
  'top10.title.league_top_scorers': '{season} {league} gol krallığı: ilk 10',
  // Not: ör. "2018/19 La Liga'nın en çok asist yapan 10 oyuncusu"
  'top10.title.league_top_assists': '{season} {league_gen} en çok asist yapan 10 oyuncusu',
  'top10.title.club_season_appearances': '{club} {season}: en çok maça çıkan 10 oyuncu',
  // Not: ör. "Bayern Münih'in son 10 sezonda sezonluk en golcüleri"; her sezonun en golcüsü bir satır
  'top10.title.club_top_scorer_by_season': '{club_gen} son 10 sezonda sezonluk en golcüleri',
  'top10.title.club_scorers_since_2000': "2000'den beri {club} formasıyla en çok gol atan 10 oyuncu",
  'top10.title.club_appearances_since_2000': "2000'den beri {club} formasıyla en çok maça çıkan 10 oyuncu",
  // Not: ör. "2000'den beri Arsenal'in Şampiyonlar Ligi'nde en golcü 10 oyuncusu"
  'top10.title.club_ucl_scorers_since_2000': "2000'den beri {club_gen} Şampiyonlar Ligi'nde en golcü 10 oyuncusu",
  // Not: ör. "2010–2020 Serie A'nın en golcü 10 oyuncusu"
  'top10.title.league_period_scorers': '{years} {league_gen} en golcü 10 oyuncusu',
  // Not: ör. "Premier Lig'de en çok maça çıkan 10 Brezilyalı oyuncu"
  'top10.title.league_appearances_by_nationality': '{league_loc} en çok maça çıkan 10 {nationality} oyuncu',
  'top10.title.world_most_valuable': 'Şu an dünyanın en değerli 10 oyuncusu',
  // Not: ör. "La Liga'nın şu an en değerli 10 oyuncusu"
  'top10.title.league_most_valuable': '{league_gen} şu an en değerli 10 oyuncusu',
  'top10.title.club_most_valuable': '{club} kadrosunun şu an en değerli 10 oyuncusu',
  'top10.title.nationality_most_valuable': 'Şu an en değerli 10 {nationality} oyuncu',
  // Not: {tournament} = Şampiyonlar Ligi, UEFA Kupası ya da Avrupa Ligi
  'top10.title.tournament_season_scorers': '{season} {tournament} gol krallığı: ilk 10',
  // Not: {tournament} = "2022 Dünya Kupası" ya da "EURO 2024"
  'top10.title.tournament_scorers': '{tournament} gol krallığı: ilk 10',
  'top10.title.club_all_time_scorers': '{club} tarihinin en golcü 10 oyuncusu',
  // Not: sadece Süper Lig (Beşiktaş, Trabzonspor)
  'top10.title.league_all_time_scorers_for_club': '{league} tarihinde {club} formasıyla en çok gol atan 10 oyuncu',
  'top10.title.national_team_all_time_scorers': '{country} Milli Takımı tarihinin en golcü 10 oyuncusu',
  'top10.title.national_team_all_time_appearances': '{country} Milli Takımı tarihinin en çok maça çıkan 10 oyuncusu',
  // Not: ör. "Fenerbahçe'nin son 10 teknik direktörü"
  'top10.title.club_last_managers': '{club_gen} son 10 teknik direktörü',
  'top10.title.national_team_last_managers': "{country} Milli Takımı'nın son 10 teknik direktörü",
  // Not: ör. "FA Cup'ın son 10 şampiyonu"
  'top10.title.cup_last_winners': '{cup_gen} son 10 şampiyonu',
  'top10.title.cup_last_finals': 'Son 5 {cup} finali: şampiyonlar ve finalistler',
  // Not: ör. "Liverpool'da 7 numarayı giyen son 10 oyuncu"; {number} = 7 ya da 10
  'top10.title.club_shirt_number': '{club_loc} {number} numarayı giyen son 10 oyuncu',
  'top10.title.national_team_shirt_number': "{country} Milli Takımı'nda {number} numarayı giyen son 10 farklı oyuncu",

  // Ekran: Top 10, başlığın altındaki küçük yazı (parçalar " · " ile birleşir)
  // Not: {year} = 2000
  'top10.note.since_until': "{year}'den bugüne",
  // Not: {month} = "Aralık 2026"
  'top10.note.as_of': '{month} itibarıyla',
  'top10.note.highest_fee': 'Oyuncunun en yüksek bonservisi',
  'top10.note.tie_older_transfer': 'Eşitlikte eski tarihli transfer üstte',
  'top10.note.tie_fewer_games_scored': 'Eşitlikte daha az maçta atan üstte',
  'top10.note.tie_fewer_appearances': 'Eşitlikte daha az maça çıkan üstte',
  'top10.note.tie_more_minutes': 'Eşitlikte daha çok dakika oynayan üstte',
  'top10.note.tie_younger': 'Eşitlikte genç olan üstte',
  'top10.note.season_tie_fewer_games': 'Sezonda eşitlikte daha az maçta atan yazılır',
  'top10.note.by_vote_share': 'Oy yüzdesine göre',
  'top10.note.by_points': 'Aldığı puana göre',
  'top10.note.league_only': 'Sadece lig maçları',
  'top10.note.all_competitions': 'Lig, kupa ve Avrupa maçları',
  'top10.note.group_stage_onwards': 'Grup ve sonrası, eleme turları hariç',
  'top10.note.no_qualifiers': 'Eleme turları hariç',
  'top10.note.all_official_matches': 'Bütün resmi maçlar',
  'top10.note.super_lig_only': 'Sadece Süper Lig maçları',
  'top10.note.until_season_end': '{season} sonuna kadar',
  'top10.note.market_value': 'Transfermarkt piyasa değeri',
  'top10.note.no_caretakers': 'Geçici hocalar hariç',
  'top10.note.manager_spells': 'Aynı hocanın iki dönemi ayrı satırdır',
  'top10.note.player_spells': 'Aynı oyuncunun ayrı dönemleri ayrı satırdır',
  'top10.note.season_squads': 'Sezon kadrolarına göre',
  'top10.note.squads_wc_euro': 'Dünya Kupası ve EURO kadroları',
  'top10.note.squads_wc_copa': 'Dünya Kupası ve Copa América kadroları',
  // Not: ardından dönemin tarihleri gelir: "27 Mayıs 2016 – 18 Aralık 2018"
  'top10.note.paid_transfers_in': 'Kulübe gelen bedelli transferler',
  'top10.note.second_division_tr2': "Kulüp o sezon 1. Lig'deydi",
  'top10.note.second_division_gb2': "Kulüp o sezon Championship'teydi",
  'top10.note.second_division_es2': "Kulüp o sezon LaLiga2'deydi",
  'top10.note.second_division_it2': "Kulüp o sezon Serie B'deydi",
  'top10.note.second_division_l2': "Kulüp o sezon 2. Bundesliga'daydı",
  'top10.note.second_division_fr2': "Kulüp o sezon Ligue 2'deydi",

  // Ekran: Top 10, satırdaki değer
  'top10.value.goals': '{count, plural, other{# gol}}',
  'top10.value.assists': '{count, plural, other{# asist}}',
  'top10.value.appearances': '{count, plural, other{# maç}}',
  // Not: Ballon d'Or puanı, kesirli olabilir
  'top10.value.points': '{points} puan',
  // Not: kupa finali satırı: "2023/24 · şampiyon"
  'top10.value.winner': 'şampiyon',
  // Not: kupa finali satırı: "2023/24 · finalist"
  'top10.value.runner_up': 'finalist',

  // Ekran: Izgara ve Bingo kutuları, Top 10 başlıkları
  // Not: lig adı
  'league.tr1': 'Süper Lig',
  // Not: lig adı
  'league.gb1': 'Premier Lig',
  // Not: lig adı
  'league.es1': 'La Liga',
  // Not: lig adı
  'league.it1': 'Serie A',
  // Not: lig adı
  'league.l1': 'Bundesliga',
  // Not: lig adı
  'league.fr1': 'Ligue 1',

  // Ekran: Top 10 başlıkları
  // Not: turnuva adı
  'tournament.champions_league': 'Şampiyonlar Ligi',
  // Not: turnuva adı
  'tournament.uefa_cup': 'UEFA Kupası',
  // Not: turnuva adı
  'tournament.europa_league': 'Avrupa Ligi',
  // Not: turnuva adı
  'tournament.world_cup': '{year} Dünya Kupası',
  // Not: turnuva adı
  'tournament.euro': 'EURO {year}',
  // Not: kupa adı
  'cup.trp': 'Türkiye Kupası',
  // Not: kupa adı
  'cup.fac': 'FA Cup',
  // Not: kupa adı
  'cup.cdr': 'Copa del Rey',
  // Not: kupa adı
  'cup.cit': 'Coppa Italia',
  // Not: kupa adı
  'cup.dfb': 'DFB-Pokal',
  // Not: kupa adı
  'cup.frc': 'Coupe de France',
  // Not: ödül adı
  'award.ballon_dor': "Ballon d'Or",
  // Not: ödül adı
  'award.fifa_ballon_dor': "FIFA Ballon d'Or",
  // Not: ödül adı
  'award.kopa': 'Kopa Trofesi',
  // Not: ödül adı
  'award.yashin': 'Yashin Trofesi',

  // Ekran: Izgara başlıkları ve Bingo kutuları (altında "kazandı" yazar)
  // Not: başarı adı; "Dünya Kupası" yukarıda achievement.world_cup
  'achievement.champions_league': 'Şampiyonlar Ligi',
  // Not: başarı adı; "Dünya Kupası" yukarıda achievement.world_cup
  'achievement.europa_league': 'UEFA Avrupa Ligi',
  // Not: başarı adı; "Dünya Kupası" yukarıda achievement.world_cup
  'achievement.european_championship': 'Avrupa Şampiyonası',
  // Not: başarı adı; "Dünya Kupası" yukarıda achievement.world_cup
  'achievement.copa_america': 'Copa América',
  // Not: başarı adı; "Dünya Kupası" yukarıda achievement.world_cup
  'achievement.ballon_dor': "Ballon d'Or",
  // Not: başarı adı; "Dünya Kupası" yukarıda achievement.world_cup
  'achievement.super_lig': 'Süper Lig şampiyonu',
  // Not: başarı adı; "Dünya Kupası" yukarıda achievement.world_cup
  'achievement.premier_league': 'Premier Lig şampiyonu',
  // Not: başarı adı; "Dünya Kupası" yukarıda achievement.world_cup
  'achievement.la_liga': 'La Liga şampiyonu',
  // Not: başarı adı; "Dünya Kupası" yukarıda achievement.world_cup
  'achievement.serie_a': 'Serie A şampiyonu',
  // Not: başarı adı; "Dünya Kupası" yukarıda achievement.world_cup
  'achievement.bundesliga': 'Bundesliga şampiyonu',
  // Not: başarı adı; "Dünya Kupası" yukarıda achievement.world_cup
  'achievement.ligue_1': 'Ligue 1 şampiyonu',

  // Ekran: Izgara başlıkları ve Bingo kutuları (altında "uyruklu" yazar)
  // Not: kıta adı
  'continent.africa': 'Afrika',
  // Not: kıta adı
  'continent.south_america': 'Güney Amerika',
  // Not: kıta adı
  'continent.north_central_america': 'Kuzey ve Orta Amerika',
  // Not: kıta adı
  'continent.asia_oceania': 'Asya ve Okyanusya',

  // Ekran: Izgara başlığı
  // Not: altında "bedelle transfer oldu" yazar
  'category.transfer_over_80m': '80 M€ üstü transfer',

  // Ekran: Bingo kutusu
  // Not: dar kutu
  'category.transfer_over_80m_short': '80 M€+',

  // Ekran: Sıralama ve Profilim
  // Not: takma ad seçmemiş kullanıcının adı, ör. "Oyuncu 3FA9"; sunucuda üretiliyor
  'leaderboard.default_nickname': 'Oyuncu {code}',

  // Ekran: Kesişim, Izgara, Bingo, Top 10 (kulüp adı)
  // Not: veride: FC Bayern Munich
  'club.27': 'Bayern Münih',
  // Not: veride: Olympique Marseille
  'club.244': 'Marsilya',

  // Ekran: Izgara, Bingo, Top 10 (milli takım / ülke)
  // Not: veride: Afghanistan
  'country.af': 'Afganistan',
  // Not: veride: Albania; bugün ekranda İngilizce yazıyor
  'country.al': 'Arnavutluk',
  // Not: veride: Algeria; bugün ekranda İngilizce yazıyor
  'country.dz': 'Cezayir',
  // Not: veride: Andorra
  'country.ad': 'Andorra',
  // Not: veride: Angola
  'country.ao': 'Angola',
  // Not: veride: Antigua and Barbuda
  'country.ag': 'Antigua ve Barbuda',
  // Not: veride: Argentina
  'country.ar': 'Arjantin',
  // Not: veride: Armenia; bugün ekranda İngilizce yazıyor
  'country.am': 'Ermenistan',
  // Not: veride: Aruba
  'country.aw': 'Aruba',
  // Not: veride: Australia; bugün ekranda İngilizce yazıyor
  'country.au': 'Avustralya',
  // Not: veride: Austria; bugün ekranda İngilizce yazıyor
  'country.at': 'Avusturya',
  // Not: veride: Azerbaijan; bugün ekranda İngilizce yazıyor
  'country.az': 'Azerbaycan',
  // Not: veride: Bahrain
  'country.bh': 'Bahreyn',
  // Not: veride: Bangladesh
  'country.bd': 'Bangladeş',
  // Not: veride: Barbados
  'country.bb': 'Barbados',
  // Not: veride: Belarus
  'country.by': 'Belarus',
  // Not: veride: Belgium
  'country.be': 'Belçika',
  // Not: veride: Benin
  'country.bj': 'Benin',
  // Not: veride: Bermuda
  'country.bm': 'Bermuda',
  // Not: veride: Bolivia
  'country.bo': 'Bolivya',
  // Not: veride: Bosnia-Herzegovina; bugün ekranda İngilizce yazıyor
  'country.ba': 'Bosna-Hersek',
  // Not: veride: Bulgaria; bugün ekranda İngilizce yazıyor
  'country.bg': 'Bulgaristan',
  // Not: veride: Burkina Faso
  'country.bf': 'Burkina Faso',
  // Not: veride: Burundi
  'country.bi': 'Burundi',
  // Not: veride: Cambodia
  'country.kh': 'Kamboçya',
  // Not: veride: Cameroon; bugün ekranda İngilizce yazıyor
  'country.cm': 'Kamerun',
  // Not: veride: Canada; bugün ekranda İngilizce yazıyor
  'country.ca': 'Kanada',
  // Not: veride: Cape Verde
  'country.cv': 'Yeşil Burun Adaları',
  // Not: veride: Central African Republic
  'country.cf': 'Orta Afrika Cumhuriyeti',
  // Not: veride: Chad
  'country.td': 'Çad',
  // Not: veride: Chile; bugün ekranda İngilizce yazıyor
  'country.cl': 'Şili',
  // Not: veride: China; bugün ekranda İngilizce yazıyor
  'country.cn': 'Çin',
  // Not: veride: Colombia
  'country.co': 'Kolombiya',
  // Not: veride: Comoros
  'country.km': 'Komorlar',
  // Not: veride: Costa Rica
  'country.cr': 'Kosta Rika',
  // Not: veride: Croatia
  'country.hr': 'Hırvatistan',
  // Not: veride: Cuba
  'country.cu': 'Küba',
  // Not: veride: Curaçao / Curacao
  'country.cw': 'Curaçao',
  // Not: veride: Cyprus; bugün ekranda İngilizce yazıyor
  'country.cy': 'Kıbrıs',
  // Not: veride: Czechia / Czech Republic; bugün ekranda İngilizce yazıyor
  'country.cz': 'Çekya',
  // Not: veride: Democratic Republic of the Congo / DR Congo
  'country.cd': 'Kongo Demokratik Cumhuriyeti',
  // Not: veride: Denmark; bugün ekranda İngilizce yazıyor
  'country.dk': 'Danimarka',
  // Not: veride: Dominican Republic
  'country.do': 'Dominik Cumhuriyeti',
  // Not: veride: Ecuador; bugün ekranda İngilizce yazıyor
  'country.ec': 'Ekvador',
  // Not: veride: Egypt; bugün ekranda İngilizce yazıyor
  'country.eg': 'Mısır',
  // Not: veride: El Salvador
  'country.sv': 'El Salvador',
  // Not: veride: England
  'country.gb_eng': 'İngiltere',
  // Not: veride: Equatorial Guinea
  'country.gq': 'Ekvator Ginesi',
  // Not: veride: Eritrea
  'country.er': 'Eritre',
  // Not: veride: Estonia; bugün ekranda İngilizce yazıyor
  'country.ee': 'Estonya',
  // Not: veride: Ethiopia
  'country.et': 'Etiyopya',
  // Not: veride: Faroe Islands
  'country.fo': 'Faroe Adaları',
  // Not: veride: Finland; bugün ekranda İngilizce yazıyor
  'country.fi': 'Finlandiya',
  // Not: veride: French Guiana
  'country.gf': 'Fransız Guyanası',
  // Not: veride: Gabon
  'country.ga': 'Gabon',
  // Not: veride: Georgia; bugün ekranda İngilizce yazıyor
  'country.ge': 'Gürcistan',
  // Not: veride: Germany
  'country.de': 'Almanya',
  // Not: veride: Ghana; bugün ekranda İngilizce yazıyor
  'country.gh': 'Gana',
  // Not: veride: Gibraltar
  'country.gi': 'Cebelitarık',
  // Not: veride: Great Britain
  'country.gb': 'Büyük Britanya',
  // Not: veride: Greece; bugün ekranda İngilizce yazıyor
  'country.gr': 'Yunanistan',
  // Not: veride: Grenada
  'country.gd': 'Grenada',
  // Not: veride: Guadeloupe
  'country.gp': 'Guadeloupe',
  // Not: veride: Guam
  'country.gu': 'Guam',
  // Not: veride: Guatemala
  'country.gt': 'Guatemala',
  // Not: veride: Guinea
  'country.gn': 'Gine',
  // Not: veride: Guinea-Bissau
  'country.gw': 'Gine-Bissau',
  // Not: veride: Guyana
  'country.gy': 'Guyana',
  // Not: veride: Haiti
  'country.ht': 'Haiti',
  // Not: veride: Honduras
  'country.hn': 'Honduras',
  // Not: veride: Hongkong
  'country.hk': 'Hong Kong',
  // Not: veride: Hungary; bugün ekranda İngilizce yazıyor
  'country.hu': 'Macaristan',
  // Not: veride: Iceland; bugün ekranda İngilizce yazıyor
  'country.is': 'İzlanda',
  // Not: veride: India
  'country.in': 'Hindistan',
  // Not: veride: Indonesia
  'country.id': 'Endonezya',
  // Not: veride: Iran; bugün ekranda İngilizce yazıyor
  'country.ir': 'İran',
  // Not: veride: Iraq
  'country.iq': 'Irak',
  // Not: veride: Italy
  'country.it': 'İtalya',
  // Not: veride: Ivory Coast / Cote d'Ivoire; bugün ekranda İngilizce yazıyor
  'country.ci': 'Fildişi Sahili',
  // Not: veride: Jamaica
  'country.jm': 'Jamaika',
  // Not: veride: Japan
  'country.jp': 'Japonya',
  // Not: veride: Jordan
  'country.jo': 'Ürdün',
  // Not: veride: Kazakhstan; bugün ekranda İngilizce yazıyor
  'country.kz': 'Kazakistan',
  // Not: veride: Kenya
  'country.ke': 'Kenya',
  // Not: veride: Kosovo; bugün ekranda İngilizce yazıyor
  'country.xk': 'Kosova',
  // Not: veride: Kyrgyzstan
  'country.kg': 'Kırgızistan',
  // Not: veride: Laos
  'country.la': 'Laos',
  // Not: veride: Latvia; bugün ekranda İngilizce yazıyor
  'country.lv': 'Letonya',
  // Not: veride: Lebanon
  'country.lb': 'Lübnan',
  // Not: veride: Liberia
  'country.lr': 'Liberya',
  // Not: veride: Libya
  'country.ly': 'Libya',
  // Not: veride: Liechtenstein
  'country.li': 'Lihtenştayn',
  // Not: veride: Lithuania; bugün ekranda İngilizce yazıyor
  'country.lt': 'Litvanya',
  // Not: veride: Luxembourg; bugün ekranda İngilizce yazıyor
  'country.lu': 'Lüksemburg',
  // Not: veride: Macao
  'country.mo': 'Makao',
  // Not: veride: Madagascar
  'country.mg': 'Madagaskar',
  // Not: veride: Malawi
  'country.mw': 'Malavi',
  // Not: veride: Malaysia
  'country.my': 'Malezya',
  // Not: veride: Mali
  'country.ml': 'Mali',
  // Not: veride: Malta
  'country.mt': 'Malta',
  // Not: veride: Martinique
  'country.mq': 'Martinik',
  // Not: veride: Mauritania
  'country.mr': 'Moritanya',
  // Not: veride: Mauritius
  'country.mu': 'Mauritius',
  // Not: veride: Mexico
  'country.mx': 'Meksika',
  // Not: veride: Moldova
  'country.md': 'Moldova',
  // Not: veride: Monaco
  'country.mc': 'Monako',
  // Not: veride: Montenegro; bugün ekranda İngilizce yazıyor
  'country.me': 'Karadağ',
  // Not: veride: Montserrat
  'country.ms': 'Montserrat',
  // Not: veride: Morocco
  'country.ma': 'Fas',
  // Not: veride: Mozambique
  'country.mz': 'Mozambik',
  // Not: veride: Namibia
  'country.na': 'Namibya',
  // Not: veride: Netherlands
  'country.nl': 'Hollanda',
  // Not: veride: New Caledonia
  'country.nc': 'Yeni Kaledonya',
  // Not: veride: New Zealand
  'country.nz': 'Yeni Zelanda',
  // Not: veride: Niger
  'country.ne': 'Nijer',
  // Not: veride: Nigeria; bugün ekranda İngilizce yazıyor
  'country.ng': 'Nijerya',
  // Not: veride: North Korea / Korea, North
  'country.kp': 'Kuzey Kore',
  // Not: veride: North Macedonia; bugün ekranda İngilizce yazıyor
  'country.mk': 'Kuzey Makedonya',
  // Not: veride: Northern Ireland; bugün ekranda İngilizce yazıyor
  'country.gb_nir': 'Kuzey İrlanda',
  // Not: veride: Norway
  'country.no': 'Norveç',
  // Not: veride: Oman
  'country.om': 'Umman',
  // Not: veride: Pakistan
  'country.pk': 'Pakistan',
  // Not: veride: Palestine
  'country.ps': 'Filistin',
  // Not: veride: Panama
  'country.pa': 'Panama',
  // Not: veride: Paraguay
  'country.py': 'Paraguay',
  // Not: veride: Peru
  'country.pe': 'Peru',
  // Not: veride: Philippines
  'country.ph': 'Filipinler',
  // Not: veride: Poland; bugün ekranda İngilizce yazıyor
  'country.pl': 'Polonya',
  // Not: veride: Puerto Rico
  'country.pr': 'Porto Riko',
  // Not: veride: Qatar; bugün ekranda İngilizce yazıyor
  'country.qa': 'Katar',
  // Not: veride: Republic of Ireland / Ireland; bugün ekranda İngilizce yazıyor
  'country.ie': 'İrlanda',
  // Not: veride: Republic of the Congo / Congo
  'country.cg': 'Kongo',
  // Not: veride: Romania; bugün ekranda İngilizce yazıyor
  'country.ro': 'Romanya',
  // Not: veride: Russia; bugün ekranda İngilizce yazıyor
  'country.ru': 'Rusya',
  // Not: veride: Rwanda
  'country.rw': 'Ruanda',
  // Not: veride: Réunion
  'country.re': 'Réunion',
  // Not: veride: Saint Kitts and Nevis / St. Kitts & Nevis
  'country.kn': 'Saint Kitts ve Nevis',
  // Not: veride: Saint Lucia / St. Lucia
  'country.lc': 'Saint Lucia',
  // Not: veride: Saint-Martin
  'country.mf': 'Saint-Martin',
  // Not: veride: San Marino
  'country.sm': 'San Marino',
  // Not: veride: Saudi Arabia; bugün ekranda İngilizce yazıyor
  'country.sa': 'Suudi Arabistan',
  // Not: veride: Scotland; bugün ekranda İngilizce yazıyor
  'country.gb_sct': 'İskoçya',
  // Not: veride: Senegal
  'country.sn': 'Senegal',
  // Not: veride: Serbia; bugün ekranda İngilizce yazıyor
  'country.rs': 'Sırbistan',
  // Not: veride: Seychelles
  'country.sc': 'Seyşeller',
  // Not: veride: Sierra Leone
  'country.sl': 'Sierra Leone',
  // Not: veride: Slovakia; bugün ekranda İngilizce yazıyor
  'country.sk': 'Slovakya',
  // Not: veride: Slovenia; bugün ekranda İngilizce yazıyor
  'country.si': 'Slovenya',
  // Not: veride: Somalia
  'country.so': 'Somali',
  // Not: veride: South Africa; bugün ekranda İngilizce yazıyor
  'country.za': 'Güney Afrika',
  // Not: veride: South Korea / Korea, South; bugün ekranda İngilizce yazıyor
  'country.kr': 'Güney Kore',
  // Not: veride: Spain
  'country.es': 'İspanya',
  // Not: veride: Suriname
  'country.sr': 'Surinam',
  // Not: veride: Sweden; bugün ekranda İngilizce yazıyor
  'country.se': 'İsveç',
  // Not: veride: Switzerland
  'country.ch': 'İsviçre',
  // Not: veride: Syria
  'country.sy': 'Suriye',
  // Not: veride: São Tomé and Príncipe / Sao Tome and Principe
  'country.st': 'São Tomé ve Príncipe',
  // Not: veride: Tahiti
  'country.pf': 'Tahiti',
  // Not: veride: Tajikistan
  'country.tj': 'Tacikistan',
  // Not: veride: Tanzania
  'country.tz': 'Tanzanya',
  // Not: veride: Thailand
  'country.th': 'Tayland',
  // Not: veride: The Gambia
  'country.gm': 'Gambiya',
  // Not: veride: Togo
  'country.tg': 'Togo',
  // Not: veride: Trinidad and Tobago
  'country.tt': 'Trinidad ve Tobago',
  // Not: veride: Tunisia; bugün ekranda İngilizce yazıyor
  'country.tn': 'Tunus',
  // Not: veride: Turkiye / Türkiye; Zor Izgara'da bugün "Turkiye" yazıyor
  'country.tr': 'Türkiye',
  // Not: veride: Turks and Caicos Islands / Turks- and Caicosinseln
  'country.tc': 'Turks ve Caicos Adaları',
  // Not: veride: Uganda
  'country.ug': 'Uganda',
  // Not: veride: Ukraine; bugün ekranda İngilizce yazıyor
  'country.ua': 'Ukrayna',
  // Not: veride: United Arab Emirates
  'country.ae': 'Birleşik Arap Emirlikleri',
  // Not: veride: United States
  'country.us': 'ABD',
  // Not: veride: Uruguay
  'country.uy': 'Uruguay',
  // Not: veride: Uzbekistan
  'country.uz': 'Özbekistan',
  // Not: veride: Venezuela
  'country.ve': 'Venezuela',
  // Not: veride: Wales; bugün ekranda İngilizce yazıyor
  'country.gb_wls': 'Galler',
  // Not: veride: Yemen
  'country.ye': 'Yemen',
  // Not: veride: Zambia
  'country.zm': 'Zambiya',
  // Not: veride: Zimbabwe
  'country.zw': 'Zimbabve',
  // Not: veride: Yugoslavia; artık olmayan ülke
  'country.former_yugoslavia': 'Yugoslavya',
  // Not: veride: Serbia and Montenegro; artık olmayan ülke
  'country.former_serbia_montenegro': 'Sırbistan-Karadağ',
  // Not: veride: Soviet Union; artık olmayan ülke
  'country.former_soviet_union': 'Sovyetler Birliği',
  // Not: veride: East Germany; artık olmayan ülke
  'country.former_east_germany': 'Doğu Almanya',
  // Not: veride: Czechoslovakia; artık olmayan ülke
  'country.former_czechoslovakia': 'Çekoslovakya',
  // Not: veride: Netherlands Antilles; artık olmayan ülke
  'country.former_netherlands_antilles': 'Hollanda Antilleri',
  // Not: veride: Zaire; artık olmayan ülke
  'country.former_zaire': 'Zaire',

  // Ekran: Top 10 başlıkları ({nationality})
  // Not: uyruk sıfatı, Türkiye
  'nationality.tr': 'Türk',
  // Not: uyruk sıfatı, Spain
  'nationality.es': 'İspanyol',
  // Not: uyruk sıfatı, England
  'nationality.gb_eng': 'İngiliz',
  // Not: uyruk sıfatı, France
  'nationality.fr': 'Fransız',
  // Not: uyruk sıfatı, Brazil
  'nationality.br': 'Brezilyalı',
  // Not: uyruk sıfatı, Italy
  'nationality.it': 'İtalyan',
  // Not: uyruk sıfatı, Germany
  'nationality.de': 'Alman',
  // Not: uyruk sıfatı, Argentina
  'nationality.ar': 'Arjantinli',
  // Not: uyruk sıfatı, Portugal
  'nationality.pt': 'Portekizli',
  // Not: uyruk sıfatı, Netherlands
  'nationality.nl': 'Hollandalı',
  // Not: uyruk sıfatı, Belgium
  'nationality.be': 'Belçikalı',
  // Not: uyruk sıfatı, Croatia
  'nationality.hr': 'Hırvat',
  // Not: uyruk sıfatı, Switzerland
  'nationality.ch': 'İsviçreli',
  // Not: uyruk sıfatı, Uruguay
  'nationality.uy': 'Uruguaylı',
  // Not: uyruk sıfatı, Colombia
  'nationality.co': 'Kolombiyalı',
  // Not: uyruk sıfatı, Senegal
  'nationality.sn': 'Senegalli',
  // Not: uyruk sıfatı, Morocco
  'nationality.ma': 'Faslı',
  // Not: uyruk sıfatı, Serbia
  'nationality.rs': 'Sırp',
  // Not: uyruk sıfatı, Denmark
  'nationality.dk': 'Danimarkalı',
  // Not: uyruk sıfatı, Norway
  'nationality.no': 'Norveçli',
  // Not: uyruk sıfatı, Nigeria
  'nationality.ng': 'Nijeryalı',
  // Not: uyruk sıfatı, Cote d'Ivoire
  'nationality.ci': 'Fildişili',
  // Not: uyruk sıfatı, Japan
  'nationality.jp': 'Japon',
  // Not: uyruk sıfatı, Poland
  'nationality.pl': 'Polonyalı',
  // Not: uyruk sıfatı, Ghana
  'nationality.gh': 'Ganalı',
  // Not: uyruk sıfatı, Mexico
  'nationality.mx': 'Meksikalı',
  // Not: uyruk sıfatı, United States
  'nationality.us': 'Amerikalı',
  // Not: uyruk sıfatı, Sweden
  'nationality.se': 'İsveçli',
  // Not: uyruk sıfatı, Austria
  'nationality.at': 'Avusturyalı',
  // Not: uyruk sıfatı, Scotland
  'nationality.gb_sct': 'İskoç',
  // Not: uyruk sıfatı, Wales
  'nationality.gb_wls': 'Galli',
  // Not: uyruk sıfatı, Ukraine
  'nationality.ua': 'Ukraynalı',
  // Not: uyruk sıfatı, Russia
  'nationality.ru': 'Rus',
  // Not: uyruk sıfatı, Czech Republic
  'nationality.cz': 'Çek',
  // Not: uyruk sıfatı, Algeria
  'nationality.dz': 'Cezayirli',
  // Not: uyruk sıfatı, Cameroon
  'nationality.cm': 'Kamerunlu',
  // Not: uyruk sıfatı, Egypt
  'nationality.eg': 'Mısırlı',
  // Not: uyruk sıfatı, Chile
  'nationality.cl': 'Şilili',
  // Not: uyruk sıfatı, Greece
  'nationality.gr': 'Yunan',
  // Not: uyruk sıfatı, Korea, South
  'nationality.kr': 'Güney Koreli',
};
