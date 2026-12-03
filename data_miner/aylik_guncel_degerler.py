"""
Cloud Run'daki aylık işin giriş noktası (kurulum: CLOUD_RUN.md). Her ayın 1'inde Cloud Scheduler başlatır.

1. Transfermarkt API'yi aynı imajın içinde açar (127.0.0.1:8000) ve hazır olmasını bekler.
2. guncel_degerler.py'yi çalıştırır.
3. API'yi kapatır, guncel_degerler.py'nin çıkış koduyla biter. 0 dışı kod Cloud Run'da başarısız çalışmadır ve uyarı
   e-postası gönderir.

Yerelde gerekmez: yerelde API Docker'da açıkken doğrudan `python guncel_degerler.py` çalıştırılır.
"""
import os
import subprocess
import sys
import time

import requests

TM_API_KLASORU = os.getenv("TM_API_KLASORU", "/tm")
TM_API_ADRESI = "http://127.0.0.1:8000"
HAZIR_BEKLEME_SN = 120


def api_ac():
    return subprocess.Popen(
        [os.path.join(TM_API_KLASORU, ".venv", "bin", "uvicorn"), "app.main:app",
         "--host", "127.0.0.1", "--port", "8000", "--no-access-log"],
        cwd=TM_API_KLASORU,
    )


def api_hazir_mi(surec):
    bitis = time.time() + HAZIR_BEKLEME_SN
    while time.time() < bitis:
        if surec.poll() is not None:
            print(f"HATA: Transfermarkt API açılırken kapandı (çıkış kodu {surec.returncode}).")
            return False
        try:
            if requests.get(f"{TM_API_ADRESI}/health", timeout=5).status_code == 200:
                return True
        except requests.RequestException:
            pass
        time.sleep(2)
    print(f"HATA: Transfermarkt API {HAZIR_BEKLEME_SN} saniyede açılmadı.")
    return False


if __name__ == "__main__":
    api = api_ac()
    try:
        if not api_hazir_mi(api):
            sys.exit(1)
        print("Transfermarkt API hazır, güncel değer çekimi başlıyor.", flush=True)
        ortam = dict(os.environ, TM_API_URL=TM_API_ADRESI)
        kod = subprocess.run([sys.executable, "guncel_degerler.py", *sys.argv[1:]], env=ortam).returncode
        print(f"guncel_degerler.py bitti, çıkış kodu {kod}.")
        sys.exit(kod)
    finally:
        api.terminate()
        try:
            api.wait(timeout=10)
        except subprocess.TimeoutExpired:
            api.kill()
