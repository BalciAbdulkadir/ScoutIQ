"""
Top 10'un forma numarası listeleri (01_soru_havuzu.md F1–F4, Adım 7b) için forma numaralarını çekip
oyuncu_forma_numaralari tablosuna yazar (057_forma_numaralari.sql). Listeler gece işinde (--top10-banka-doldur) kurulur.

Kulüp numaraları (F1 / F2): Transfermarkt API GET /clubs/{id}/players?season_id=YYYY, her oyuncunun shirtNumber alanı.
  Katalogdaki 19 kulüp (yıldızlılar hariç) × 2000/01'den son biten sezona (~494 istek). Kadrodaki bütün numaralar yazılır:
  gece işi "sezon ortası numara eksik olabilir" kontrolü için numarası olmayan oyuncuyu kadronun tamamından bulur
  (numaranın boş kaldığı ya da el değiştirdiği sezonlarda).
  Oyuncu Transfermarkt kimliğiyle eşleştirilir; wd: kimlikli oyuncular (tm_cekilebilir) eşleşmeye girmez. Veritabanında
  olmayan oyuncu 7 ya da 10 numara giydiyse Transfermarkt'tan eklenir (kaynakli_listeler.py ile aynı yol); diğer
  numaralarda ya da eklenemezse satır oyuncu_id'siz yazılır, liste gece işinde reddedilir (numarayı giyen sessizce düşmesin).

Milli takım numaraları (F3 / F4): İngilizce Wikipedia turnuva kadro sayfaları ("2022 FIFA World Cup squads"): Dünya
  Kupası 2002–2026, EURO 2004–2024, Copa América 2001–2024 (Konfederasyonlar Kupası sayılmaz). 12 milli takım (katalogda
  yıldızlılar hariç). Sadece 7 ve 10 numaralar yazılır. Eşleştirme Adım 4'teki gibi bağlantıyla: Wikipedia sayfası ->
  Wikidata -> Transfermarkt kimliği -> oyuncular; bizde olmayan oyuncu Transfermarkt'tan eklenir.

Kullanım:
    python forma_numaralari.py                 # kulüpler + milli takımlar; kulüpte sadece henüz çekilmemiş kulüp-sezonlar
    python forma_numaralari.py --kulup         # sadece kulüpler
    python forma_numaralari.py --milli         # sadece milli takımlar (her çalıştırmada bütün turnuvalar yeniden)
    python forma_numaralari.py --hepsi         # kulüplerde çekilmiş kulüp-sezonlar da yeniden
    python forma_numaralari.py --dene          # çeker ve raporlar, veritabanına hiçbir şey yazmaz (eklemez de)

Önce supabase/migrations/057_forma_numaralari.sql çalıştırılmış ve Transfermarkt API (Docker) açık olmalıdır.
Tekrar çalıştırmak güvenlidir: bir kulüp-sezonun ya da milli takım-turnuvanın satırları silinip yeniden yazılır.
Kadrosu alınamayan kulüp-sezon yazılmaz ve raporda listelenir (eski satırlar durur); gece işi satırı olmayan kulüp-sezonu
"veri eksik" sayar ve o kulübün listesini reddeder. Tekrar çalıştırınca sadece eksik kulüp-sezonlar çekilir.
Rapor terminale ve forma_rapor.txt'ye yazılır.

Yenileme: her yaz, sezon bittikten sonra (yeni sezon kendiliğinden eksik sayılır) ve her büyük turnuvadan sonra --milli
(yeni turnuva TURNUVALAR'a eklenir).
Yeni oyuncu eklendiyse bilinirlik için sırayla: python wikipedia.py, python milli_takimlar.py, python kademeler.py.
"""
import sys
import time
from datetime import date, datetime, timezone
from pathlib import Path

from kaynakli_listeler import (
    baslik_ve_veri, bolum, eksikleri_ekle, eslestir, izgara, kisi_baglantisi, sayfa_baglanti_haritasi, sayfa_getir,
    sayi, sutun_bul, tablolar,
)
from main import api_istek_at, supabase, tm_cekilebilir

RAPOR = Path(__file__).with_name("forma_rapor.txt")
SAYFA_BOYUTU = 1000
ILK_SEZON = 2000
F_NUMARALARI = (7, 10)  # F1/F3: 10, F2/F4: 7
ILK_KADRO_KONTROLU = 5  # Bu kadar kadroda hiç numara yoksa API alanı yanlış sayılır, çekim durur

# Katalog §1: 29 kulüpten forma sorularında kullanılmayan (*) 10'u çıkınca kalan 19 kulüp (Transfermarkt ID -> isim)
KULUPLER = {
    "985": "Manchester United", "281": "Manchester City", "31": "Liverpool", "11": "Arsenal", "631": "Chelsea",
    "148": "Tottenham", "418": "Real Madrid", "131": "Barcelona", "13": "Atlético Madrid", "506": "Juventus",
    "5": "Milan", "46": "Inter", "12": "Roma", "27": "Bayern Münih", "16": "Borussia Dortmund", "583": "PSG",
    "141": "Galatasaray", "36": "Fenerbahçe", "114": "Beşiktaş",
}

# Katalog §1: 15 milli takımdan yıldızlılar (Kolombiya, Uruguay, Fas) çıkınca kalan 12. Anahtar: oyuncular.uyruk ile aynı
# İngilizce ad (Top10Ureticiler.Ulkeler); değer: Wikipedia kadro sayfasındaki bölüm başlığı deseni.
MILLI_TAKIMLAR = {
    "Türkiye": r"^(Turkey|Türkiye)$", "Brazil": r"^Brazil$", "Argentina": r"^Argentina$", "France": r"^France$",
    "England": r"^England$", "Spain": r"^Spain$", "Germany": r"^Germany$", "Italy": r"^Italy$",
    "Portugal": r"^Portugal$", "Netherlands": r"^Netherlands$", "Belgium": r"^Belgium$", "Croatia": r"^Croatia$",
}

# Büyük turnuvalar: (turnuva kodu, adındaki yıl, Wikipedia sayfası). Konfederasyonlar Kupası sayılmaz.
TURNUVALAR = (
    [("DK", y, f"{y} FIFA World Cup squads") for y in range(2002, 2027, 4)]
    + [("EURO", y, f"UEFA Euro {y} squads") for y in range(2004, 2025, 4)]
    + [("COPA", y, f"{y} Copa América squads") for y in (2001, 2004, 2007, 2011, 2015, 2019, 2021, 2024)]
    + [("COPA", 2016, "Copa América Centenario squads")]
)
TURNUVA_ADI = {"DK": "Dünya Kupası", "EURO": "EURO", "COPA": "Copa América"}

rapor_satirlari = []


def yaz(metin=""):
    print(metin)
    rapor_satirlari.append(metin)


def son_biten_sezon():
    bugun = date.today()
    return bugun.year - 1 if bugun.month >= 7 else bugun.year - 2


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


def forma_numarasi(oyuncu):
    """Kadrodaki oyuncunun numarası (1–99) ya da None. API sayı, "10" ya da "-" verebilir."""
    deger = oyuncu.get("shirtNumber", oyuncu.get("number"))
    if isinstance(deger, int):
        numara = deger
    else:
        numara = sayi(str(deger)) if deger not in (None, "", "-") else None
    return numara if numara is not None and 1 <= numara <= 99 else None


# --------------------------------------------------------------------------------------------------------------------
# Kulüpler (Transfermarkt)
# --------------------------------------------------------------------------------------------------------------------
def tm_oyuncu_haritasi():
    """Transfermarkt kimliği -> oyuncular.id (wd: kimlikliler hariç)"""
    return {str(o["transfermarkt_id"]): o["id"] for o in sayfa_sayfa_oku(lambda bas, son: (
        supabase.table("oyuncular").select("id, transfermarkt_id").order("id").range(bas, son)
    )) if o["transfermarkt_id"] and tm_cekilebilir(o)}


def cekilmis_kulup_sezonlari():
    """Tabloda satırı olan (kulüp, sezon) çiftleri"""
    return {(str(s["kulup_tm_id"]), s["sezon"]) for s in sayfa_sayfa_oku(lambda bas, son: (
        supabase.table("oyuncu_forma_numaralari").select("kulup_tm_id, sezon")
        .eq("kaynak", "transfermarkt").order("id").range(bas, son)
    ))}


def kulup_sezonu_yaz(kulup, sezon, satirlar):
    supabase.table("oyuncu_forma_numaralari").delete().eq("kaynak", "transfermarkt") \
        .eq("kulup_tm_id", int(kulup)).eq("sezon", sezon).execute()
    if satirlar:
        supabase.table("oyuncu_forma_numaralari").insert(satirlar).execute()


def kulupleri_cek(dene, hepsi):
    son = son_biten_sezon()
    harita = tm_oyuncu_haritasi()
    cekilmis = set() if hepsi or dene else cekilmis_kulup_sezonlari()
    isler = [(k, s) for k in KULUPLER for s in range(ILK_SEZON, son + 1) if (k, s) not in cekilmis]
    print(f"Kulüp kadroları: {len(KULUPLER)} kulüp × {ILK_SEZON}/{(ILK_SEZON + 1) % 100:02d}–{son}/{(son + 1) % 100:02d}, "
          f"çekilecek {len(isler)} kulüp-sezon ({len(cekilmis)} tanesi zaten çekilmiş).")

    basarisiz = []
    bos_numara = []   # (kulüp, sezon, numarası olmayan kadro oyuncusu sayısı)
    eksik = {}        # 7/10 giyen, veritabanında olmayan oyuncular: tm_id -> isim
    kadrolar = []     # (kulüp, sezon, [(tm_id, isim, numara)])
    for sira, (kulup, sezon) in enumerate(isler, start=1):
        veri = api_istek_at(f"/clubs/{kulup}/players?season_id={sezon}")
        time.sleep(0.3)
        oyuncular = (veri or {}).get("players")
        if not oyuncular:
            basarisiz.append((kulup, sezon))
            print(f"!! [{sira}/{len(isler)}] {KULUPLER[kulup]} {sezon}: kadro alınamadı")
            continue
        kadro = []
        numarasiz = 0
        for o in oyuncular:
            tm_id = str(o.get("id") or "")
            numara = forma_numarasi(o)
            if not tm_id or not tm_cekilebilir(tm_id):
                continue
            if numara is None:
                numarasiz += 1
                continue
            kadro.append((tm_id, " ".join((o.get("name") or tm_id).split()), numara))
            if tm_id not in harita and numara in F_NUMARALARI:
                eksik.setdefault(tm_id, kadro[-1][1])
        if numarasiz:
            bos_numara.append((kulup, sezon, numarasiz))
        kadrolar.append((kulup, sezon, kadro))
        # API alan adı değiştiyse (shirtNumber gelmiyorsa) bütün sezonlar boş yazılır ve gece işi hepsini "veri eksik"
        # sayar: ilk kadrolarda hiç numara yoksa hiçbir şey yazmadan durulur
        if len(kadrolar) == ILK_KADRO_KONTROLU and not any(k for _, _, k in kadrolar):
            print(f"\nDURDU: ilk {ILK_KADRO_KONTROLU} kadroda hiç forma numarası yok. API oyuncu alanları: "
                  f"{sorted(oyuncular[0].keys())}. forma_numarasi() 'shirtNumber' bekliyor; alan adı değiştiyse "
                  f"oraya yazılmalı. Veritabanına hiçbir şey yazılmadı.")
            exit(2)
        print(f">> [{sira}/{len(isler)}] {KULUPLER[kulup]} {sezon}: {len(kadro)} numaralı, {numarasiz} numarasız oyuncu")

    # 7/10 giyip bizde olmayanlar Transfermarkt'tan eklenir (denemede eklenmez)
    eklenen, ekleme_hatalari = eksikleri_ekle({"oyuncu": eksik, "teknik_direktor": {}, "kulup": {}}, dene)
    harita.update({tm: yeni for tm, yeni in eklenen["oyuncu"].items() if not dene})

    simdi = datetime.now(timezone.utc).isoformat()
    eslesmeyen = []
    for kulup, sezon, kadro in kadrolar:
        satirlar = []
        for tm_id, isim, numara in kadro:
            oyuncu_id = harita.get(tm_id)
            if oyuncu_id is None and numara in F_NUMARALARI and not (dene and tm_id in eklenen["oyuncu"]):
                eslesmeyen.append(f"{KULUPLER[kulup]} {sezon} #{numara} {isim} (TM {tm_id})")
            satirlar.append({"oyuncu_id": oyuncu_id, "oyuncu_tm_id": tm_id, "kaynak_isim": isim, "sezon": sezon,
                             "kulup_tm_id": int(kulup), "numara": numara, "kaynak": "transfermarkt",
                             "cekim_tarihi": simdi})
        if not dene:
            kulup_sezonu_yaz(kulup, sezon, satirlar)

    return {"is": len(isler), "basarisiz": basarisiz, "bos_numara": bos_numara, "eklenen": len(eklenen["oyuncu"]),
            "ekleme_hatalari": ekleme_hatalari, "eslesmeyen": eslesmeyen, "kadrolar": kadrolar}


# --------------------------------------------------------------------------------------------------------------------
# Milli takımlar (Wikipedia)
# --------------------------------------------------------------------------------------------------------------------
def kadro_numaralari(kok, dugumler):
    """Takım bölümündeki kadro tablosundan 7 ve 10 numaralar: [{isim, wiki, numara}]. Tablo yoksa None."""
    harita = sayfa_baglanti_haritasi(kok)
    for t in tablolar(dugumler):
        basliklar, veri = baslik_ve_veri(izgara(t))
        i_no = sutun_bul(basliklar, r"^no\.?$|^number$|^#$")
        i_isim = sutun_bul(basliklar, r"player|name", haric=(i_no,))
        if i_no is None or i_isim is None:
            continue
        satirlar = []
        for s in veri:
            if max(i_no, i_isim) >= len(s):
                continue
            numara = sayi(s[i_no].metin)
            if numara not in F_NUMARALARI:
                continue
            wiki, isim = kisi_baglantisi(s[i_isim], harita)
            isim = " ".join(isim.replace("(captain)", "").replace("(c)", "").split())
            satirlar.append({"isim": isim, "wiki": wiki, "numara": numara})
        return satirlar
    return None


def milli_takimlari_cek(dene):
    listeler = []      # eslestir için: her (takım, turnuva) bir liste
    yok = []           # sayfası alınamayan turnuvalar
    tablosuz = []      # takımın bölümü var ama kadro tablosu okunamadı
    eksik_numara = []  # bölüm ve tablo var ama 7 ya da 10 yok
    for kod, yil, sayfa in TURNUVALAR:
        sonuc = sayfa_getir(sayfa)
        if sonuc is None:
            yok.append(sayfa)
            print(f"!! {sayfa}: sayfa alınamadı")
            continue
        kok, baslik = sonuc
        bulunan = []
        for uyruk, desen in MILLI_TAKIMLAR.items():
            dugumler = bolum(kok, desen)
            if dugumler is None:
                continue  # takım bu turnuvada yok
            satirlar = kadro_numaralari(kok, dugumler)
            if satirlar is None:
                tablosuz.append(f"{TURNUVA_ADI[kod]} {yil} {uyruk}")
                continue
            numaralar = {s["numara"] for s in satirlar}
            for n in F_NUMARALARI:
                if n not in numaralar:
                    eksik_numara.append(f"{TURNUVA_ADI[kod]} {yil} {uyruk}: {n} numara yok")
            listeler.append({"kod": kod, "yil": yil, "uyruk": uyruk, "url": baslik, "cevap": "oyuncu",
                             "satirlar": satirlar, "havuz": []})
            bulunan.append(uyruk)
        print(f">> {sayfa}: {', '.join(bulunan) or 'takımlarımızdan biri yok'}")

    print("\nWikidata ve veritabanıyla eşleştiriliyor...")
    eklenen, ekleme_hatalari, isimle_eslesen = eslestir(listeler, dene)

    simdi = datetime.now(timezone.utc).isoformat()
    eslesmeyen = []
    for l in listeler:
        satirlar = []
        for s in l["satirlar"]:
            oyuncu_id = s.get("cevap_id") if not str(s.get("cevap_id") or "").startswith("(eklenecek") else None
            if not s.get("cevap_id"):
                eslesmeyen.append(f"{TURNUVA_ADI[l['kod']]} {l['yil']} {l['uyruk']} #{s['numara']} {s['isim']}")
            satirlar.append({"oyuncu_id": oyuncu_id, "oyuncu_tm_id": s.get("tm_id"), "kaynak_isim": s["isim"],
                             "sezon": l["yil"], "milli_takim": l["uyruk"], "turnuva": l["kod"], "numara": s["numara"],
                             "kaynak": "wikipedia", "cekim_tarihi": simdi})
        if not dene:
            supabase.table("oyuncu_forma_numaralari").delete().eq("kaynak", "wikipedia") \
                .eq("milli_takim", l["uyruk"]).eq("turnuva", l["kod"]).eq("sezon", l["yil"]).execute()
            if satirlar:
                supabase.table("oyuncu_forma_numaralari").insert(satirlar).execute()

    return {"listeler": listeler, "yok": yok, "tablosuz": tablosuz, "eksik_numara": eksik_numara,
            "eklenen": eklenen["oyuncu"], "ekleme_hatalari": ekleme_hatalari, "isimle_eslesen": isimle_eslesen,
            "eslesmeyen": eslesmeyen}


# --------------------------------------------------------------------------------------------------------------------
# Rapor
# --------------------------------------------------------------------------------------------------------------------
def kulup_raporu(k, dene):
    yaz(f"Kulüpler: {k['is']} kulüp-sezon çekildi, kadrosu alınamayan {len(k['basarisiz'])}.")
    for kulup, sezon in k["basarisiz"]:
        yaz(f"  !! {KULUPLER[kulup]} {sezon}/{(sezon + 1) % 100:02d}: kadro alınamadı (tekrar çalıştırınca denenir)")
    fiil = "eklenecek" if dene else "eklendi"
    yaz(f"  7/10 giyip veritabanında olmayan oyuncu: {k['eklenen']} {fiil}.")
    for h in k["ekleme_hatalari"]:
        yaz(f"  !! {h}")
    if k["eslesmeyen"]:
        yaz(f"  Eşleşmeyen 7/10 (oyuncu_id'siz yazıldı, o kulübün listesi reddedilir): {len(k['eslesmeyen'])}")
        for e in k["eslesmeyen"]:
            yaz(f"    {e}")
    toplam_bos = sum(n for _, _, n in k["bos_numara"])
    yaz(f"  Numarası boş görünen kadro oyuncusu: {toplam_bos} ({len(k['bos_numara'])} kulüp-sezonda). Gece işi bunlardan "
        f"o sezon 5+ maça çıkanları 'sezon ortası numara eksik olabilir' diye işaretler.")
    yaz()
    yaz("  Örnek: Galatasaray ve Real Madrid'in 10 numaraları (bu çalıştırmada çekilen sezonlar, yeniden eskiye)")
    for kulup in ("141", "418"):
        sezonlar = sorted(((s, [(i, n) for _, i, n in kadro if n == 10]) for kl, s, kadro in k["kadrolar"] if kl == kulup),
                          reverse=True)
        yaz(f"  {KULUPLER[kulup]}:")
        for sezon, giyenler in sezonlar:
            yaz(f"    {sezon}/{(sezon + 1) % 100:02d}: {', '.join(i for i, _ in giyenler) or '(boş)'}")


def milli_raporu(m, dene):
    yaz(f"Milli takımlar: {len(TURNUVALAR)} turnuva sayfası, okunan takım-turnuva {len(m['listeler'])}.")
    for s in m["yok"]:
        yaz(f"  !! sayfa alınamadı: {s}")
    for s in m["tablosuz"]:
        yaz(f"  !! kadro tablosu okunamadı: {s}")
    for s in m["eksik_numara"]:
        yaz(f"  ?? {s}")
    fiil = "eklenecek" if dene else "eklendi"
    yaz(f"  Veritabanına {fiil}: {m['eklenen']} oyuncu.")
    for h in m["ekleme_hatalari"]:
        yaz(f"  !! {h}")
    if m["isimle_eslesen"]:
        yaz(f"  Wikidata'da Transfermarkt kimliği yoktu, Transfermarkt'ta isimle bulundu ({len(m['isimle_eslesen'])}; "
            f"yanlışsa bildirin):")
        for e in m["isimle_eslesen"]:
            yaz(f"    {e}")
    if m["eslesmeyen"]:
        yaz(f"  Eşleşmeyen (oyuncu_id'siz yazıldı, o milli takımın listesi reddedilir): {len(m['eslesmeyen'])}")
        for e in m["eslesmeyen"]:
            yaz(f"    {e}")
    yaz()
    yaz("  Örnek: Brezilya'nın 10 numaraları (yeniden eskiye)")
    for l in sorted((l for l in m["listeler"] if l["uyruk"] == "Brazil"), key=lambda l: l["yil"], reverse=True):
        for s in l["satirlar"]:
            if s["numara"] == 10:
                yaz(f"    {TURNUVA_ADI[l['kod']]} {l['yil']}: {s['isim']}" + ("" if s.get("cevap_id") else "  <- eşleşmedi"))


if __name__ == "__main__":
    dene = "--dene" in sys.argv
    hepsi = "--hepsi" in sys.argv
    sadece_kulup = "--kulup" in sys.argv
    sadece_milli = "--milli" in sys.argv
    kulup = sadece_kulup or not sadece_milli
    milli = sadece_milli or not sadece_kulup

    yaz(f"Forma numaraları raporu · {date.today():%d.%m.%Y}" + (" · DENEME (veritabanına yazılmadı)" if dene else ""))
    yaz()
    if kulup:
        kulup_raporu(kulupleri_cek(dene, hepsi), dene)
        yaz()
    if milli:
        milli_raporu(milli_takimlari_cek(dene), dene)
        yaz()
    RAPOR.write_text("\n".join(rapor_satirlari) + "\n", encoding="utf-8")
    print(f"Rapor dosyaya da yazıldı: {RAPOR}")
    print("Listelerin kontrolü (veritabanına yazmaz): backend'de dotnet run -- --top10-forma-kontrol")
    if not dene:
        print("Yeni oyuncu eklendiyse bilinirlik için sırayla: python wikipedia.py, python milli_takimlar.py, "
              "python kademeler.py. Sonra backend'de --top10-banka-doldur.")
