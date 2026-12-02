"""
Oyuncuların sezon × kulüp × turnuva istatistiklerini (maç, gol, asist, dakika) Transfermarkt API'den çekip
oyuncu_sezon_istatistikleri'ne yazar. Top 10'un sezon şablonları (gol krallığı, asist, kulübün sezonda en çok maça
çıkanları...) bu tablodan kurulur. Oyuncu başına tek istek atılır: /stats.

Kullanım:
    python sezon_istatistikleri.py                    # sadece sezonu henüz çekilmemiş oyuncular
    python sezon_istatistikleri.py --hepsi            # tüm oyuncular baştan (satırları yenisiyle değiştirilir)
    python sezon_istatistikleri.py --guncelle         # her yaz: son iki sezonda satırı olan oyuncular yeniden çekilir
    python sezon_istatistikleri.py --is 8             # API'ye aynı anda atılan istek sayısı (varsayılan 4)
    python sezon_istatistikleri.py --boyut-siniri 450 # veritabanı bu kadar MB'ı geçince durur (varsayılan 450)

Önce supabase/migrations/049_sezon_istatistikleri.sql çalıştırılmış ve Transfermarkt API (Docker) açık olmalıdır.
Yarıda kesilirse (Ctrl+C) aynı komutu tekrar çalıştırmak yeterli: çekilmiş oyuncular atlanır.
Hata alan oyuncular işaretlenmez, bir sonraki çalıştırmada tekrar denenir.
BEYAZ_LISTE değişince BEYAZ_LISTE_TARIHI de güncellenir: o andan önce çekilmiş oyuncular normal çalıştırmada yeniden çekilir.

Sadece BEYAZ_LISTE'deki turnuvaların satırları yazılır (ücretsiz planın 500 MB sınırı). Listede olmayan turnuvaların
atlanan satır sayıları turnuva bazında ATLANAN_LOG'a yazılır; sezon_kontrol.py özetini rapora koyar. Bu sayım 500
oyuncuda bir ve çekim bitince/durunca kaydedilir.
0 maçlı satırlar (kadroda olup oynamadığı sezonlar) yazılmaz ve sayılmaz. Milli maçlar /stats'ta gelmez.
Güvenlik freni: her 500 oyuncuda veritabanı boyutuna bakılır. Ücretsiz planda 500 MB aşılırsa proje salt okunur olur
ve canlı uygulama bozulur; bu yüzden sınır geçilince çekim durur.
"""
import sys
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import datetime, timezone
from pathlib import Path

from main import api_istek_at, supabase

SAYFA_BOYUTU = 1000  # Supabase tek istekte en fazla 1000 satır döndürür
VARSAYILAN_IS_SAYISI = 4
VARSAYILAN_BOYUT_SINIRI_MB = 450
KONTROL_ARALIGI = 500  # Kaç oyuncuda bir veritabanı boyutuna bakılır ve atlanan sayım kaydedilir
ORTALAMA_ISTEK_SN = 0.8  # Başlangıçtaki süre tahmini için (istek + bekleme); gerçek hız ilerledikçe yazılır
GUNCELLE_ATLAMA_GUN = 3

# İlk çekimin (ve yarıda kalınca devamının) atlanan satır sayımı. --hepsi baştan sayar, --guncelle ayrı dosyaya yazar.
ATLANAN_LOG = Path(__file__).with_name("sezon_atlanan_turnuvalar.log")
ATLANAN_LOG_GUNCELLE = Path(__file__).with_name("sezon_atlanan_turnuvalar_guncelle.log")

# Beyaz listenin son değiştiği an (UTC). Bundan önce çekilmiş oyuncular eski listeyle yazıldığı için normal çalıştırmada
# yeniden çekilir (satırları yenisiyle değiştirilir) ve atlanan sayımı baştan başlar. BEYAZ_LISTE her değiştiğinde güncellenir.
BEYAZ_LISTE_TARIHI = "2026-12-02T12:15:00+00:00"  # ikinci ligler eklendi

# Sadece bu turnuvaların satırları yazılır. Kimlikler 2 Aralık 2026 keşfinden (Transfermarkt competitionId).
BEYAZ_LISTE = {
    # 6 lig: Süper Lig, Premier Lig, La Liga, Serie A, Bundesliga, Ligue 1
    "TR1", "GB1", "ES1", "IT1", "L1", "FR1",
    # İkinci ligler: 1. Lig, Championship, LaLiga2, Serie B, 2. Bundesliga, Ligue 2. Atlético, Sevilla, Napoli, Juventus,
    # Newcastle, Aston Villa ve Monaco 2000'den sonra ikinci ligde oynadı; bu sezonlar olmadan kulüp-sezon listeleri eksik kalır.
    "TR2", "GB2", "ES2", "IT2", "L2", "FR2",
    # Avrupa ve dünya: Şampiyonlar Ligi (+ eleme), Avrupa Ligi (+ eleme), UEFA Kupası (2009'a kadar), Konferans Ligi
    # (+ eleme), UEFA Süper Kupa, Intertoto, Kulüpler Dünya Kupası, Kıtalararası Kupa
    "CL", "CLQ", "EL", "ELQ", "UEFA", "UCOL", "ECLQ", "USC", "UI", "KLUB", "FIC1",
    # Türkiye: Türkiye Kupası, TFF Süper Kupa
    "TRP", "TRS",
    # İngiltere: FA Cup, Lig Kupası (EFL Cup), Community Shield
    "FAC", "CGB", "GBCS",
    # İspanya: Copa del Rey, Supercopa
    "CDR", "SUC",
    # İtalya: Coppa Italia, Supercoppa Italiana
    "CIT", "SCI",
    # Almanya: DFB-Pokal, DFL Süper Kupa (Franz-Beckenbauer-Supercup)
    "DFB", "DFL",
    # Fransa: Coupe de France, Coupe de la Ligue, Trophée des Champions
    "FRC", "FRL", "FRCH",
}


def parametre_oku(ad, varsayilan):
    if ad not in sys.argv:
        return varsayilan
    try:
        return max(1, int(sys.argv[sys.argv.index(ad) + 1]))
    except (IndexError, ValueError):
        print("Kullanım: python sezon_istatistikleri.py [--hepsi | --guncelle] [--is SAYI] [--boyut-siniri MB]")
        exit(1)


def sayfa_sayfa_oku(sorgu_kur):
    """sorgu_kur(bas, son) bir Supabase sorgusu döndürür; bütün sayfalar okunur."""
    satirlar = []
    bas = 0
    while True:
        sayfa = sorgu_kur(bas, bas + SAYFA_BOYUTU - 1).execute().data
        satirlar.extend(sayfa)
        if len(sayfa) < SAYFA_BOYUTU:
            return satirlar
        bas += SAYFA_BOYUTU


def oyunculari_oku(mod):
    oyuncular = sayfa_sayfa_oku(lambda bas, son: (
        supabase.table("oyuncular")
        .select("id, transfermarkt_id, isim, sezon_cekim_tarihi")
        .order("id")
        .range(bas, son)
    ))
    if mod == "hepsi":
        return oyuncular
    if mod == "eksik":
        # Hiç çekilmemiş ya da beyaz liste değişmeden önce çekilmiş oyuncular
        degisim = datetime.fromisoformat(BEYAZ_LISTE_TARIHI)
        return [o for o in oyuncular
                if o["sezon_cekim_tarihi"] is None or datetime.fromisoformat(o["sezon_cekim_tarihi"]) < degisim]

    # guncelle: tablodaki en yeni sezon ve bir öncekinde satırı olanlar. Biten sezonun son hâli böyle gelir.
    en_yeni = (
        supabase.table("oyuncu_sezon_istatistikleri").select("sezon").order("sezon", desc=True).limit(1).execute().data
    )
    if not en_yeni:
        print("Tabloda hiç satır yok: önce 'python sezon_istatistikleri.py' çalıştırılmalı.")
        exit(1)
    esik = en_yeni[0]["sezon"] - 1
    satirlar = sayfa_sayfa_oku(lambda bas, son: (
        supabase.table("oyuncu_sezon_istatistikleri")
        .select("oyuncu_id")
        .gte("sezon", esik)
        .order("oyuncu_id")
        .range(bas, son)
    ))
    hedef = {s["oyuncu_id"] for s in satirlar}
    # Yarıda kesilen --guncelle tekrar çalıştırılınca son 3 günde çekilenler atlanır
    yakin = datetime.now(timezone.utc).timestamp() - GUNCELLE_ATLAMA_GUN * 86400
    kalan = [o for o in oyuncular if o["id"] in hedef and not (
        o["sezon_cekim_tarihi"] and datetime.fromisoformat(o["sezon_cekim_tarihi"]).timestamp() > yakin)]
    print(f"--guncelle: {esik}/{str(esik + 1)[-2:]} ve sonrasında satırı olan {len(hedef)} oyuncu; "
          f"son {GUNCELLE_ATLAMA_GUN} günde çekilmemiş {len(kalan)} tanesi yeniden çekilecek.")
    return kalan


def turnuvalari_oku():
    return {t["turnuva_id"] for t in sayfa_sayfa_oku(lambda bas, son: (
        supabase.table("turnuvalar").select("turnuva_id").order("turnuva_id").range(bas, son)
    ))}


LOG_BASLIGI = f"# beyaz liste {BEYAZ_LISTE_TARIHI}"


def atlanan_oku(dosya, sadece_guncel_liste=False):
    """{turnuva_id: [satır sayısı, turnuva adı]}. Dosya biçimi: başlık satırı, sonra kimlik<TAB>satır<TAB>ad.
    sadece_guncel_liste: dosya eski beyaz listeyle yazıldıysa boş döner (sayım baştan başlar)."""
    atlanan = {}
    if not dosya.exists():
        return atlanan
    satirlar = dosya.read_text(encoding="utf-8").splitlines()
    if sadece_guncel_liste and (not satirlar or satirlar[0] != LOG_BASLIGI):
        return atlanan
    for satir in satirlar:
        parcalar = satir.split("\t")
        if len(parcalar) == 3 and parcalar[1].isdigit():
            atlanan[parcalar[0]] = [int(parcalar[1]), parcalar[2]]
    return atlanan


def atlanan_yaz(dosya, atlanan):
    sirali = sorted(atlanan.items(), key=lambda t: -t[1][0])
    dosya.write_text(LOG_BASLIGI + "\n" + "".join(f"{k}\t{v[0]}\t{v[1]}\n" for k, v in sirali), encoding="utf-8")


def istatistik_getir(oyuncu):
    """API isteği iş parçacıklarında atılır; veritabanına yazma ana akışta yapılır."""
    data = api_istek_at(f"/players/{oyuncu['transfermarkt_id']}/stats")
    time.sleep(0.3)  # Rate limit'e takılmamak için nefes aldırıyoruz
    return oyuncu, data


def satirlari_hazirla(oyuncu_id, istatistikler):
    """API satırlarını tablo satırlarına çevirir. (satırlar, {turnuva_id: ad}, {atlanan turnuva_id: [sayı, ad]})
    döndürür. 0 maçlı satırlar atlanır, sayılmaz. Beyaz liste dışındakiler yazılmaz, sayılır.
    Aynı sezon × kulüp × turnuva iki kez gelirse toplanır."""
    satirlar = {}
    turnuvalar = {}
    atlanan = {}
    for s in istatistikler:
        mac = int(s.get("appearances") or 0)
        sezon = str(s.get("seasonId") or "")
        kulup = str(s.get("clubId") or "")
        turnuva = s.get("competitionId")
        if mac <= 0 or not sezon.isdigit() or not kulup.isdigit() or not turnuva:
            continue
        ad = s.get("competitionName") or turnuva
        if turnuva not in BEYAZ_LISTE:
            atlanan.setdefault(turnuva, [0, ad])[0] += 1
            continue

        turnuvalar[turnuva] = ad
        anahtar = (int(sezon), int(kulup), turnuva)
        satir = satirlar.setdefault(anahtar, {
            "oyuncu_id": oyuncu_id, "sezon": anahtar[0], "kulup_tm_id": anahtar[1], "turnuva_id": turnuva,
            "mac": 0, "gol": 0, "asist": 0, "dakika": 0,
        })
        satir["mac"] += mac
        satir["gol"] += int(s.get("goals") or 0)
        satir["asist"] += int(s.get("assists") or 0)
        satir["dakika"] += int(s.get("minutesPlayed") or 0)
    return list(satirlar.values()), turnuvalar, atlanan


def kaydet(oyuncu_id, satirlar, yeni_turnuvalar, eskileri_sil):
    if yeni_turnuvalar:
        supabase.table("turnuvalar").upsert(
            [{"turnuva_id": k, "turnuva_adi": v} for k, v in yeni_turnuvalar.items()], on_conflict="turnuva_id"
        ).execute()
    if eskileri_sil:
        supabase.table("oyuncu_sezon_istatistikleri").delete().eq("oyuncu_id", oyuncu_id).execute()
    if satirlar:
        supabase.table("oyuncu_sezon_istatistikleri").upsert(
            satirlar, on_conflict="oyuncu_id,sezon,kulup_tm_id,turnuva_id"
        ).execute()
    supabase.table("oyuncular").update({
        "sezon_cekim_tarihi": datetime.now(timezone.utc).isoformat(),
    }).eq("id", oyuncu_id).execute()


def veritabani_mb():
    return supabase.rpc("veritabani_boyutu").execute().data / 1024 / 1024


def boyut_freni(sinir_mb, durunca=None):
    """Sınır geçildiyse çekimi durdurur. durunca: durmadan önce yapılacak iş (havuzu kapatma, sayımı kaydetme)."""
    boyut = veritabani_mb()
    if boyut <= sinir_mb:
        return boyut
    if durunca:
        durunca()
    print(f"\n{'!' * 70}\nDURDU: veritabanı {boyut:.0f} MB, sınır {sinir_mb} MB.\n"
          f"Ücretsiz planda 500 MB aşılırsa proje salt okunur olur ve canlı uygulama bozulur.\n"
          f"Çekilen oyuncular kayıtlı. Devam etmeden önce yer açılmalı; neyin ne kadar yer kapladığı için:\n"
          f"python sezon_kontrol.py (0. ve 1. bölüm). Yer açılınca aynı komut kaldığı yerden devam eder.\n"
          f"{'!' * 70}")
    exit(2)


if __name__ == "__main__":
    mod = "hepsi" if "--hepsi" in sys.argv else "guncelle" if "--guncelle" in sys.argv else "eksik"
    is_sayisi = parametre_oku("--is", VARSAYILAN_IS_SAYISI)
    sinir_mb = parametre_oku("--boyut-siniri", VARSAYILAN_BOYUT_SINIRI_MB)
    log_dosyasi = ATLANAN_LOG_GUNCELLE if mod == "guncelle" else ATLANAN_LOG
    atlanan = atlanan_oku(log_dosyasi, sadece_guncel_liste=True) if mod == "eksik" else {}

    baslangic_mb = boyut_freni(sinir_mb)
    oyuncular = oyunculari_oku(mod)
    bilinen_turnuvalar = turnuvalari_oku()
    toplam = len(oyuncular)
    tahmini_dk = toplam * ORTALAMA_ISTEK_SN / is_sayisi / 60
    print(f"Sezon istatistiği çekimi başlatılıyor. İşlenecek oyuncu: {toplam}, aynı anda istek: {is_sayisi}, "
          f"beyaz listede {len(BEYAZ_LISTE)} turnuva.")
    print(f"Tahmini süre: ~{tahmini_dk / 60:.1f} saat. Veritabanı: {baslangic_mb:.0f} MB, durma sınırı: {sinir_mb} MB.")

    hata_sayisi = 0
    satir_sayisi = 0
    baslangic = time.time()
    havuz = ThreadPoolExecutor(max_workers=is_sayisi)

    def durdur():
        havuz.shutdown(wait=False, cancel_futures=True)
        atlanan_yaz(log_dosyasi, atlanan)

    try:
        isler = [havuz.submit(istatistik_getir, o) for o in oyuncular]
        for sira, is_ in enumerate(as_completed(isler), start=1):
            oyuncu, data = is_.result()
            if data is None or "stats" not in data:
                print(f"!! [{sira}/{toplam}] {oyuncu['isim']}: istatistik alınamadı.")
                hata_sayisi += 1
            else:
                try:
                    satirlar, turnuvalar, oyuncu_atlanan = satirlari_hazirla(oyuncu["id"], data["stats"] or [])
                    yeni = {k: v for k, v in turnuvalar.items() if k not in bilinen_turnuvalar}
                    # Daha önce çekilmiş oyuncunun eski satırları silinir (liste daraldıysa fazlası kalmasın)
                    kaydet(oyuncu["id"], satirlar, yeni, eskileri_sil=oyuncu["sezon_cekim_tarihi"] is not None)
                    bilinen_turnuvalar.update(yeni)
                    for k, (sayi, ad) in oyuncu_atlanan.items():
                        atlanan.setdefault(k, [0, ad])[0] += sayi
                    satir_sayisi += len(satirlar)
                    print(f">> [{sira}/{toplam}] {oyuncu['isim']}: {len(satirlar)} satır, "
                          f"{sum(v[0] for v in oyuncu_atlanan.values())} atlandı")
                except Exception as e:
                    print(f"!! [{sira}/{toplam}] {oyuncu['isim']} kaydedilemedi: {e}")
                    hata_sayisi += 1

            if sira % KONTROL_ARALIGI == 0:
                atlanan_yaz(log_dosyasi, atlanan)
                boyut = boyut_freni(sinir_mb, durdur)
                gecen = time.time() - baslangic
                kalan_dk = gecen / sira * (toplam - sira) / 60
                print(f"== {sira}/{toplam} oyuncu, {satir_sayisi} satır yazıldı, veritabanı {boyut:.0f} MB, "
                      f"kalan ~{kalan_dk:.0f} dk", flush=True)
    except KeyboardInterrupt:
        # Sıradaki istekler iptal edilir; o an süren birkaç istek bitince program kapanır
        durdur()
        print("\nDurduruldu. Aynı komutu tekrar çalıştırınca kalan oyuncular çekilir.")
        exit(1)

    havuz.shutdown()
    atlanan_yaz(log_dosyasi, atlanan)
    print(f"\n{satir_sayisi} satır yazıldı. Veritabanı: {veritabani_mb():.0f} MB. "
          f"Beyaz liste dışı atlanan satırlar: {log_dosyasi.name}")
    if hata_sayisi:
        print(f"İşlem tamamlandı ama {hata_sayisi} oyuncuda hata oluştu. Tekrar çalıştırınca sadece eksikler çekilir.")
    else:
        print("İşlem hatasız tamamlandı.")
    print("Sıradaki: python guncel_degerler.py, sonra python sezon_kontrol.py")
