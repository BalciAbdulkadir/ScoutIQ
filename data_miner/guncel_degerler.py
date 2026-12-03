"""
Değerli ve ünlü oyuncuların güncel kulübünü ve güncel piyasa değerini Transfermarkt API'den çekip oyuncular'a yazar.
Top 10'un "şu an en değerli" listeleri bu veriden kurulur. Oyuncu başına tek istek atılır: /profile.

Kimler: guncel_piyasa_degeri en az 5 milyon € olanlar ya da kademesi 'unlu' olanlar (yaklaşık 3-4 bin oyuncu).
Yazılanlar: guncel_kulup_tm_id (emekli ve kulüpsüz oyuncuda boş), guncel_piyasa_degeri, profil_cekim_tarihi.

AYDA BİR ÇALIŞIR: Top 10 bankası "şu an" listelerini sadece profil_cekim_tarihi son 35 gün içindeyse üretir.
Her ayın 1'inde Cloud Run'daki zamanlanmış işle kendiliğinden çalışır (aylik_guncel_degerler.py, kurulum: CLOUD_RUN.md).
En son çekim 35 günden eskiyse backend'in 20.00 çalışması başarısız biter ve uyarı e-postası gelir.
Hatalı oyuncu oranı HATA_SINIRI'nı geçerse script 1 koduyla biter (Cloud Run'da başarısız çalışma, uyarı e-postası).

Kullanım:
    python guncel_degerler.py          # son 7 günde çekilmemiş oyuncular (yarıda kesilirse kaldığı yerden)
    python guncel_degerler.py --hepsi  # hepsi baştan
    python guncel_degerler.py --is 8   # API'ye aynı anda atılan istek sayısı (varsayılan 4)

Önce supabase/migrations/049_sezon_istatistikleri.sql çalıştırılmış ve Transfermarkt API (Docker) açık olmalıdır.
"""
import sys
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import datetime, timedelta, timezone

from main import api_istek_at, supabase, tm_cekilebilir

SAYFA_BOYUTU = 1000
VARSAYILAN_IS_SAYISI = 4
MIN_DEGER = 5_000_000
ATLAMA_GUN = 7  # Bu kadar gün içinde çekilmiş oyuncu, --hepsi verilmedikçe atlanır
SONRAKI_CALISTIRMA_GUN = 30
HATA_SINIRI = 0.10  # Profili alınamayan ya da yazılamayan oyuncu oranı bunu geçerse çıkış kodu 1

# Profilde güncel kulüp yerine gelen sözde kulüpler: emekli (Retired) ve kulüpsüz (Without Club)
KULUP_DEGIL = {"123", "515"}


def is_sayisini_oku():
    if "--is" not in sys.argv:
        return VARSAYILAN_IS_SAYISI
    try:
        return max(1, int(sys.argv[sys.argv.index("--is") + 1]))
    except (IndexError, ValueError):
        print("Kullanım: python guncel_degerler.py [--hepsi] [--is SAYI]")
        exit(1)


def oyunculari_oku(hepsi):
    oyuncular = []
    bas = 0
    while True:
        sayfa = (
            supabase.table("oyuncular")
            .select("id, transfermarkt_id, isim, guncel_piyasa_degeri, kademe, kademe_override, profil_cekim_tarihi")
            .or_(f"guncel_piyasa_degeri.gte.{MIN_DEGER},kademe.eq.unlu,kademe_override.eq.unlu")
            .order("id")
            .range(bas, bas + SAYFA_BOYUTU - 1)
            .execute().data
        )
        oyuncular.extend(sayfa)
        if len(sayfa) < SAYFA_BOYUTU:
            break
        bas += SAYFA_BOYUTU

    # Elle düzeltilmiş kademe (kademe_override) asıl kademenin yerine geçer
    secilen = [o for o in oyuncular if tm_cekilebilir(o) and (
               (o["guncel_piyasa_degeri"] or 0) >= MIN_DEGER or (o["kademe_override"] or o["kademe"]) == "unlu")]
    if hepsi:
        return secilen
    esik = datetime.now(timezone.utc) - timedelta(days=ATLAMA_GUN)
    return [o for o in secilen if not o["profil_cekim_tarihi"] or datetime.fromisoformat(o["profil_cekim_tarihi"]) < esik]


def profil_getir(oyuncu):
    """API isteği iş parçacıklarında atılır; veritabanına yazma ana akışta yapılır."""
    data = api_istek_at(f"/players/{oyuncu['transfermarkt_id']}/profile")
    time.sleep(0.3)  # Rate limit'e takılmamak için nefes aldırıyoruz
    return oyuncu, data


def guncel_kulup(profil):
    kulup_id = str((profil.get("club") or {}).get("id") or "")
    if not kulup_id.isdigit() or kulup_id in KULUP_DEGIL:
        return None
    return int(kulup_id)


def kaydet(oyuncu_id, kulup_tm_id, deger):
    supabase.table("oyuncular").update({
        "guncel_kulup_tm_id": kulup_tm_id,
        "guncel_piyasa_degeri": deger,
        "profil_cekim_tarihi": datetime.now(timezone.utc).isoformat(),
    }).eq("id", oyuncu_id).execute()


if __name__ == "__main__":
    hepsi = "--hepsi" in sys.argv
    is_sayisi = is_sayisini_oku()
    oyuncular = oyunculari_oku(hepsi)
    toplam = len(oyuncular)
    print(f"Güncel değer çekimi başlatılıyor. İşlenecek oyuncu: {toplam}, aynı anda istek: {is_sayisi}")

    hata_sayisi = 0
    baslangic = time.time()
    havuz = ThreadPoolExecutor(max_workers=is_sayisi)

    try:
        isler = [havuz.submit(profil_getir, o) for o in oyuncular]
        for sira, is_ in enumerate(as_completed(isler), start=1):
            oyuncu, profil = is_.result()
            if not profil or "id" not in profil:
                print(f"!! [{sira}/{toplam}] {oyuncu['isim']}: profil alınamadı.")
                hata_sayisi += 1
                continue

            try:
                kulup = guncel_kulup(profil)
                deger = profil.get("marketValue")
                kaydet(oyuncu["id"], kulup, deger)
            except Exception as e:
                print(f"!! [{sira}/{toplam}] {oyuncu['isim']} kaydedilemedi: {e}")
                hata_sayisi += 1
                continue

            gecen = time.time() - baslangic
            kalan_dk = gecen / sira * (toplam - sira) / 60
            deger_metni = f"{deger / 1_000_000:g} M€" if deger else "değer yok"
            print(f">> [{sira}/{toplam}] {oyuncu['isim']}: {(profil.get('club') or {}).get('name')}, {deger_metni} "
                  f"(kalan ~{kalan_dk:.0f} dk)")
    except KeyboardInterrupt:
        havuz.shutdown(wait=False, cancel_futures=True)
        print("\nDurduruldu. Tekrar çalıştırınca kalan oyuncular çekilir.")
        exit(1)

    havuz.shutdown()
    sonraki = (datetime.now() + timedelta(days=SONRAKI_CALISTIRMA_GUN)).strftime("%d.%m.%Y")
    if hata_sayisi:
        print(f"\nİşlem tamamlandı ama {hata_sayisi} oyuncuda hata oluştu. Tekrar çalıştırınca sadece eksikler çekilir.")
    else:
        print("\nİşlem hatasız tamamlandı.")
    print(f"Bir sonraki çalıştırma: {sonraki} (ayda bir; 35 günü geçerse 'şu an' listeleri üretilmez).")
    if toplam and hata_sayisi / toplam > HATA_SINIRI:
        print(f"HATA: oyuncuların %{hata_sayisi / toplam * 100:.0f}'inde hata (sınır %{HATA_SINIRI * 100:.0f}).")
        exit(1)
