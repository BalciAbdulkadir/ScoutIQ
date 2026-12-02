"""
Oyuncuların sezon × kulüp × turnuva istatistiklerini (maç, gol, asist, dakika) Transfermarkt API'den çekip
oyuncu_sezon_istatistikleri'ne yazar. Top 10'un sezon şablonları (gol krallığı, asist, kulübün sezonda en çok maça
çıkanları...) bu tablodan kurulur. Oyuncu başına tek istek atılır: /stats.

Kullanım:
    python sezon_istatistikleri.py                    # sadece sezonu henüz çekilmemiş oyuncular
    python sezon_istatistikleri.py --hepsi            # tüm oyuncular baştan (satırları yenisiyle değiştirilir)
    python sezon_istatistikleri.py --guncelle         # her yaz: son iki sezonda satırı olan oyuncular yeniden çekilir
    python sezon_istatistikleri.py --is 8             # API'ye aynı anda atılan istek sayısı (varsayılan 4)
    python sezon_istatistikleri.py --beyaz-liste      # sadece BEYAZ_LISTE'deki turnuvalar yazılır (yer darsa)
    python sezon_istatistikleri.py --boyut-siniri 450 # veritabanı bu kadar MB'ı geçince durur (varsayılan 450)

Önce supabase/migrations/049_sezon_istatistikleri.sql çalıştırılmış ve Transfermarkt API (Docker) açık olmalıdır.
Yarıda kesilirse (Ctrl+C) aynı komutu tekrar çalıştırmak yeterli: çekilmiş oyuncular atlanır.
Hata alan oyuncular işaretlenmez, bir sonraki çalıştırmada tekrar denenir.

0 maçlı satırlar (kadroda olup oynamadığı sezonlar) yazılmaz. Milli maçlar /stats'ta gelmez.
Güvenlik freni: her 500 oyuncuda veritabanı boyutuna bakılır. Ücretsiz planda 500 MB aşılırsa proje salt okunur olur
ve canlı uygulama bozulur; bu yüzden sınır geçilince çekim durur.
"""
import sys
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import datetime, timezone

from main import api_istek_at, supabase

SAYFA_BOYUTU = 1000  # Supabase tek istekte en fazla 1000 satır döndürür
VARSAYILAN_IS_SAYISI = 4
VARSAYILAN_BOYUT_SINIRI_MB = 450
BOYUT_KONTROL_ARALIGI = 500  # Kaç oyuncuda bir veritabanı boyutuna bakılır
ORTALAMA_ISTEK_SN = 0.8  # Başlangıçtaki süre tahmini için (istek + bekleme); gerçek hız ilerledikçe yazılır
GUNCELLE_ATLAMA_GUN = 3

# Yer darsa (--beyaz-liste) sadece bu turnuvalar yazılır. Kimlikler 2 Aralık 2026 keşfinden.
BEYAZ_LISTE = {
    # 6 lig
    "TR1", "GB1", "ES1", "IT1", "L1", "FR1",
    # Avrupa ve dünya: Şampiyonlar Ligi (+ eleme), Avrupa Ligi (+ eleme), UEFA Kupası (2009'a kadar), Konferans Ligi
    # (+ eleme), UEFA Süper Kupa, Kulüpler Dünya Kupası, Kıtalararası Kupa, Intertoto
    "CL", "CLQ", "EL", "ELQ", "UEFA", "UCOL", "ECLQ", "USC", "KLUB", "FIC1", "UI",
    # Türkiye: Türkiye Kupası, Süper Kupa
    "TRP", "TRS",
    # İngiltere: FA Cup, Lig Kupası (EFL Cup), Community Shield
    "FAC", "CGB", "GBCS",
    # İspanya: Copa del Rey, Supercopa
    "CDR", "SUC",
    # İtalya: Coppa Italia, Supercoppa
    "CIT", "SCI",
    # Almanya: DFB-Pokal, Süper Kupa
    "DFB", "DFL",
    # Fransa: Coupe de France, Lig Kupası, Trophée des Champions
    "FRC", "FRL", "FRCH",
}


def parametre_oku(ad, varsayilan):
    if ad not in sys.argv:
        return varsayilan
    try:
        return max(1, int(sys.argv[sys.argv.index(ad) + 1]))
    except (IndexError, ValueError):
        print(f"Kullanım: python sezon_istatistikleri.py [--hepsi | --guncelle] [--is SAYI] [--beyaz-liste] "
              f"[--boyut-siniri MB]")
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
        return [o for o in oyuncular if o["sezon_cekim_tarihi"] is None]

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


def istatistik_getir(oyuncu):
    """API isteği iş parçacıklarında atılır; veritabanına yazma ana akışta yapılır."""
    data = api_istek_at(f"/players/{oyuncu['transfermarkt_id']}/stats")
    time.sleep(0.3)  # Rate limit'e takılmamak için nefes aldırıyoruz
    return oyuncu, data


def satirlari_hazirla(oyuncu_id, istatistikler, sadece_beyaz_liste=False):
    """API satırlarını tablo satırlarına çevirir. (satırlar, {turnuva_id: turnuva_adi}) döndürür.
    0 maçlı satırlar atlanır. Aynı sezon × kulüp × turnuva iki kez gelirse toplanır."""
    satirlar = {}
    turnuvalar = {}
    for s in istatistikler:
        mac = int(s.get("appearances") or 0)
        sezon = str(s.get("seasonId") or "")
        kulup = str(s.get("clubId") or "")
        turnuva = s.get("competitionId")
        if mac <= 0 or not sezon.isdigit() or not kulup.isdigit() or not turnuva:
            continue
        if sadece_beyaz_liste and turnuva not in BEYAZ_LISTE:
            continue

        turnuvalar[turnuva] = s.get("competitionName") or turnuva
        anahtar = (int(sezon), int(kulup), turnuva)
        satir = satirlar.setdefault(anahtar, {
            "oyuncu_id": oyuncu_id, "sezon": anahtar[0], "kulup_tm_id": anahtar[1], "turnuva_id": turnuva,
            "mac": 0, "gol": 0, "asist": 0, "dakika": 0,
        })
        satir["mac"] += mac
        satir["gol"] += int(s.get("goals") or 0)
        satir["asist"] += int(s.get("assists") or 0)
        satir["dakika"] += int(s.get("minutesPlayed") or 0)
    return list(satirlar.values()), turnuvalar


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


def boyut_freni(sinir_mb, havuz=None):
    """Sınır geçildiyse çekimi durdurur."""
    boyut = veritabani_mb()
    if boyut <= sinir_mb:
        return boyut
    if havuz:
        havuz.shutdown(wait=False, cancel_futures=True)
    print(f"\n{'!' * 70}\nDURDU: veritabanı {boyut:.0f} MB, sınır {sinir_mb} MB.\n"
          f"Ücretsiz planda 500 MB aşılırsa proje salt okunur olur ve canlı uygulama bozulur.\n"
          f"Çekilen oyuncular kayıtlı. Devam etmeden önce yer açılmalı: beyaz liste dışındaki turnuvaların satırları\n"
          f"silinip (bkz. sezon_kontrol.py 1. bölüm) çekim 'python sezon_istatistikleri.py --beyaz-liste' ile sürdürülür.\n"
          f"{'!' * 70}")
    exit(2)


if __name__ == "__main__":
    mod = "hepsi" if "--hepsi" in sys.argv else "guncelle" if "--guncelle" in sys.argv else "eksik"
    is_sayisi = parametre_oku("--is", VARSAYILAN_IS_SAYISI)
    sinir_mb = parametre_oku("--boyut-siniri", VARSAYILAN_BOYUT_SINIRI_MB)
    sadece_beyaz_liste = "--beyaz-liste" in sys.argv
    eskileri_sil = mod != "eksik"

    baslangic_mb = boyut_freni(sinir_mb)
    oyuncular = oyunculari_oku(mod)
    bilinen_turnuvalar = turnuvalari_oku()
    toplam = len(oyuncular)
    tahmini_dk = toplam * ORTALAMA_ISTEK_SN / is_sayisi / 60
    print(f"Sezon istatistiği çekimi başlatılıyor. İşlenecek oyuncu: {toplam}, aynı anda istek: {is_sayisi}, "
          f"turnuvalar: {'sadece beyaz liste' if sadece_beyaz_liste else 'hepsi'}.")
    print(f"Tahmini süre: ~{tahmini_dk / 60:.1f} saat. Veritabanı: {baslangic_mb:.0f} MB, durma sınırı: {sinir_mb} MB.")

    hata_sayisi = 0
    satir_sayisi = 0
    baslangic = time.time()
    havuz = ThreadPoolExecutor(max_workers=is_sayisi)

    try:
        isler = [havuz.submit(istatistik_getir, o) for o in oyuncular]
        for sira, is_ in enumerate(as_completed(isler), start=1):
            oyuncu, data = is_.result()
            if data is None or "stats" not in data:
                print(f"!! [{sira}/{toplam}] {oyuncu['isim']}: istatistik alınamadı.")
                hata_sayisi += 1
            else:
                try:
                    satirlar, turnuvalar = satirlari_hazirla(oyuncu["id"], data["stats"] or [], sadece_beyaz_liste)
                    yeni = {k: v for k, v in turnuvalar.items() if k not in bilinen_turnuvalar}
                    kaydet(oyuncu["id"], satirlar, yeni, eskileri_sil)
                    bilinen_turnuvalar.update(yeni)
                    satir_sayisi += len(satirlar)
                    print(f">> [{sira}/{toplam}] {oyuncu['isim']}: {len(satirlar)} satır")
                except Exception as e:
                    print(f"!! [{sira}/{toplam}] {oyuncu['isim']} kaydedilemedi: {e}")
                    hata_sayisi += 1

            if sira % BOYUT_KONTROL_ARALIGI == 0:
                boyut = boyut_freni(sinir_mb, havuz)
                gecen = time.time() - baslangic
                kalan_dk = gecen / sira * (toplam - sira) / 60
                print(f"== {sira}/{toplam} oyuncu, {satir_sayisi} satır yazıldı, veritabanı {boyut:.0f} MB, "
                      f"kalan ~{kalan_dk:.0f} dk", flush=True)
    except KeyboardInterrupt:
        # Sıradaki istekler iptal edilir; o an süren birkaç istek bitince program kapanır
        havuz.shutdown(wait=False, cancel_futures=True)
        print("\nDurduruldu. Aynı komutu tekrar çalıştırınca kalan oyuncular çekilir.")
        exit(1)

    havuz.shutdown()
    print(f"\n{satir_sayisi} satır yazıldı. Veritabanı: {veritabani_mb():.0f} MB.")
    if hata_sayisi:
        print(f"İşlem tamamlandı ama {hata_sayisi} oyuncuda hata oluştu. Tekrar çalıştırınca sadece eksikler çekilir.")
    else:
        print("İşlem hatasız tamamlandı.")
    print("Sıradaki: python guncel_degerler.py, sonra python sezon_kontrol.py")
