"""
Top 10'un Wikipedia kaynaklı listelerini (01_soru_havuzu.md K1–K10, B2, B3) İngilizce Wikipedia'dan çekip
top10_kaynak_listeleri tablosuna yazar. Gece işi bu listeleri Adım 5'te soru bankasına alır.

K11 ("Süper Lig tarihinde {Kulüp} formasıyla en çok gol atan 10 oyuncu") Wikipedia'da tablosu olmayan kulüpler için
kendi verimizden hesaplanır (biçim "veri"): oyuncu_sezon_istatistikleri'nde kulübün Süper Lig (TR1) gol ve maçları,
son biten sezon dahil. Transfermarkt'ta sezonu eksik oyuncunun değeri başka kaynaktan elle verilir (duzeltmeler) ve
satırda kaynak_notu olarak yazılır. kaynak_url Wikipedia'nın Süper Lig golcüler listesidir.

Hangi sayfanın hangi bölümünden hangi tablonun okunacağı kaynakli_sayfalar.json'dadır: biçimi farklı bir sayfa için
kod değil yapılandırma değişir.

Eşleştirme isimle değil bağlantıyla yapılır: satırdaki bağlantı -> Wikipedia sayfası -> Wikidata kimliği ->
Transfermarkt kimliği (oyuncu P2446, teknik direktör P2447, kulüp P7223) -> bizim tablodaki kayıt.
Wikipedia bir kişiye sayfada sadece ilk geçtiği yerde bağlantı verir; bağlantısız isimler sayfadaki aynı metinli
bağlantıyla eşleştirilir.

Listedeki biri bizde yoksa Transfermarkt API'den eklenir:
  oyuncu : /players/{id}/profile (isim, uyruk, fotoğraf, doğum tarihi) ve /stats (oyuncu_sezon_istatistikleri)
  hoca   : /coaches/{id}/profile (isim, uyruk Türkçeye çevrilerek, fotoğraf, doğum tarihi), kaynak = wikipedia
  kulüp  : /clubs/{id}/profile (isim, logo), ligsiz
Wikidata'da Transfermarkt kimliği olmayan satır Transfermarkt'ta Wikipedia sayfa adıyla (bulunamazsa tablodaki isimle)
aranır; sadece tek ve birebir aynı isimli sonuç kabul edilir ve raporda ayrıca listelenir. O da yoksa satır "eşleşmedi"
sayılır ve liste hatalı olur.
K7 ve K8 sayfalarındaki bütün kalıcı hocalar (1990'dan beri görevde olanlar) da teknik_direktorler'e eklenir: Adım 6'daki
hoca araması sadece cevaplardan oluşursa ipucu olur.
K7 sayfalarındaki bu kalıcı dönemler ayrıca HOCA_DONEMLERI koduyla (anahtar kulüp, satır başına bir dönem; başlangıç ve
bitiş tarihi sayfada gün-ay-yıl yazıyorsa bas_tarih / bit_tarih) saklanır: gece işi bunlardan H1'i ("{Hoca} döneminde
{Kulüp}'ün en pahalı 10 transferi", Adım 7c) üretir.

Kullanım:
    python kaynakli_listeler.py               # bütün aileler
    python kaynakli_listeler.py --kod K7,K8   # sadece verilen aileler (K11: kendi verimizden, Wikipedia'ya gitmez)
    python kaynakli_listeler.py --dene        # çeker ve raporlar, veritabanına hiçbir şey yazmaz (eklemez de)

Önce supabase/migrations/050_kaynakli_listeler.sql çalıştırılmış ve Transfermarkt API (Docker) açık olmalıdır.
Tekrar çalıştırmak güvenlidir: her liste (kod, anahtar) ile üzerine yazılır, oyuncu/hoca/kulüp Transfermarkt
kimliğiyle eşleştiği için çoğalmaz. Başarısız sayfa çalışmayı durdurmaz, liste 'hatali' yazılır.
Rapor terminale ve kaynakli_rapor.txt'ye yazılır.

Yenileme: K7 ve K8 ayda bir (hoca değişince liste değişir), K1–K3, K9–K10, B2–B3 her yaz yeni sezon için.
Yeni eklenen oyuncuların bilinirliği için sonra sırayla: python wikipedia.py, python milli_takimlar.py,
python kademeler.py (script sonunda da hatırlatılır).
"""
import json
import re
import sys
import time
import unicodedata
from concurrent.futures import ThreadPoolExecutor
from datetime import date, datetime, timezone
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import quote, unquote

from ballon_dor import SPARQL, WIKI_API, istek_at, wikidata_kimlikleri
from dogum_tarihleri import dogum_tarihi
from logolar import logo_adresi
from main import api_istek_at, foto_adresi, supabase
from sezon_istatistikleri import kaydet as sezon_kaydet, satirlari_hazirla, turnuvalari_oku

YAPILANDIRMA = Path(__file__).with_name("kaynakli_sayfalar.json")
RAPOR = Path(__file__).with_name("kaynakli_rapor.txt")
SAYFA_BOYUTU = 1000
IS_SAYISI = 4
WIKI_BEKLEME_SN = 0.5        # Wikipedia'ya iki istek arası
HOCA_HAVUZU_ILK_YIL = 1990   # K7/K8 sayfalarından teknik_direktorler'e eklenecek hocalar bu yıldan beri görevde olanlar
SIRALAMA_SATIR = 11          # Sıralama listelerinde saklanan satır (11. satır 10. ile eşitlik kontrolü için)
TM_OZELLIGI = {"oyuncu": "P2446", "teknik_direktor": "P2447", "kulup": "P7223"}
AILE_SIRASI = ["K1", "K2", "K3", "K4", "K5", "K6", "K7", "K8", "K9", "K10", "K11", "B2", "B3"]
ORNEK_LISTELER = [("K1", None), ("K4", "141"), ("K7", "36"), ("K10", "TRP")]  # Raporda tam yazılan listeler (None: son)

# Hoca uyruğu: Transfermarkt İngilizce verir, teknik_direktorler.ulke Türkçe tutulur. Tabloda olmayan ülke İngilizce yazılır.
ULKELER = {
    "Turkey": "Türkiye", "Türkiye": "Türkiye", "Spain": "İspanya", "Italy": "İtalya", "Germany": "Almanya",
    "France": "Fransa", "England": "İngiltere", "Scotland": "İskoçya", "Wales": "Galler", "Northern Ireland": "Kuzey İrlanda",
    "Ireland": "İrlanda", "Portugal": "Portekiz", "Netherlands": "Hollanda", "Belgium": "Belçika", "Croatia": "Hırvatistan",
    "Serbia": "Sırbistan", "Bosnia-Herzegovina": "Bosna-Hersek", "Slovenia": "Slovenya", "Montenegro": "Karadağ",
    "North Macedonia": "Kuzey Makedonya", "Yugoslavia": "Yugoslavya", "Austria": "Avusturya", "Switzerland": "İsviçre",
    "Denmark": "Danimarka", "Sweden": "İsveç", "Norway": "Norveç", "Finland": "Finlandiya", "Iceland": "İzlanda",
    "Poland": "Polonya", "Czech Republic": "Çekya", "Czechia": "Çekya", "Slovakia": "Slovakya", "Hungary": "Macaristan",
    "Romania": "Romanya", "Bulgaria": "Bulgaristan", "Greece": "Yunanistan", "Russia": "Rusya", "Ukraine": "Ukrayna",
    "Belarus": "Belarus", "Georgia": "Gürcistan", "Albania": "Arnavutluk", "Kosovo": "Kosova", "Israel": "İsrail",
    "Cyprus": "Kıbrıs", "Argentina": "Arjantin", "Brazil": "Brezilya", "Uruguay": "Uruguay", "Colombia": "Kolombiya",
    "Chile": "Şili", "Paraguay": "Paraguay", "Peru": "Peru", "Ecuador": "Ekvador", "Venezuela": "Venezuela",
    "Mexico": "Meksika", "United States": "ABD", "Canada": "Kanada", "Morocco": "Fas", "Algeria": "Cezayir",
    "Tunisia": "Tunus", "Egypt": "Mısır", "Senegal": "Senegal", "Cameroon": "Kamerun", "Nigeria": "Nijerya",
    "Ghana": "Gana", "Ivory Coast": "Fildişi Sahili", "Cote d'Ivoire": "Fildişi Sahili", "South Africa": "Güney Afrika",
    "Japan": "Japonya", "Korea, South": "Güney Kore", "South Korea": "Güney Kore", "China": "Çin", "Australia": "Avustralya",
    "Iran": "İran", "Saudi Arabia": "Suudi Arabistan", "Qatar": "Katar", "Azerbaijan": "Azerbaycan",
    "Soviet Union": "Sovyetler Birliği", "CSSR": "Çekoslovakya", "Czechoslovakia": "Çekoslovakya", "DDR": "Doğu Almanya",
    "East Germany": "Doğu Almanya", "Luxembourg": "Lüksemburg", "Lithuania": "Litvanya", "Latvia": "Letonya",
    "Estonia": "Estonya", "Moldova": "Moldova", "Armenia": "Ermenistan", "Kazakhstan": "Kazakistan",
}

rapor_satirlari = []


def yaz(metin=""):
    print(metin)
    rapor_satirlari.append(metin)


# --------------------------------------------------------------------------------------------------------------------
# Wikipedia sayfası -> küçük DOM
# --------------------------------------------------------------------------------------------------------------------
BOS_ETIKETLER = {"br", "img", "hr", "meta", "link", "input", "wbr", "col", "source", "area", "base"}


class Dugum:
    def __init__(self, etiket, nit, ebeveyn=None):
        self.etiket, self.nit, self.ebeveyn, self.cocuklar = etiket, nit, ebeveyn, []

    def sinif(self):
        return self.nit.get("class") or ""

    def hepsi(self, etiket):
        for c in self.cocuklar:
            if isinstance(c, Dugum):
                if c.etiket == etiket:
                    yield c
                yield from c.hepsi(etiket)

    def gizli(self):
        """Metne katılmayan düğümler: dipnotlar, sıralama anahtarları, bayraklar, resimler, stiller."""
        sinif = self.sinif()
        stil = (self.nit.get("style") or "").replace(" ", "")
        return (
            self.etiket in ("style", "script", "img", "figure")
            or (self.etiket == "sup" and ("reference" in sinif or "noprint" in sinif))
            or "display:none" in stil
            or any(s in sinif for s in ("sortkey", "flagicon", "mw-editsection", "reference", "noprint", "mw-file"))
        )

    def metin(self):
        if self.gizli():
            return ""
        return "".join(c if isinstance(c, str) else c.metin() for c in self.cocuklar)

    def baglantilar(self, italikte=False):
        """[(sayfa adı, bağlantı metni, italik mi)]: gizli düğümlerdeki ve dosya/kategori bağlantıları hariç."""
        if self.gizli():
            return []
        sonuc = []
        italik = italikte or self.etiket in ("i", "em")
        if self.etiket == "a":
            href = (self.nit.get("href") or "").split("#")[0]
            if href.startswith("/wiki/") and ":" not in href[6:]:
                sonuc.append((unquote(href[6:]).replace("_", " "), temiz(self.metin()), italik))
            return sonuc
        for c in self.cocuklar:
            if isinstance(c, Dugum):
                sonuc += c.baglantilar(italik)
        return sonuc


class DomKurucu(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.kok = Dugum("kok", {})
        self._su_an = self.kok

    def handle_starttag(self, etiket, nitelikler):
        d = Dugum(etiket, dict(nitelikler), self._su_an)
        self._su_an.cocuklar.append(d)
        if etiket not in BOS_ETIKETLER:
            self._su_an = d

    def handle_endtag(self, etiket):
        d = self._su_an
        while d is not self.kok and d.etiket != etiket:
            d = d.ebeveyn
        if d is not self.kok:
            self._su_an = d.ebeveyn

    def handle_data(self, veri):
        self._su_an.cocuklar.append(veri)


def temiz(metin):
    """Dipnot işaretleri ([1], [a]) ve fazla boşluklar silinir."""
    return " ".join(re.sub(r"\[[^\]]*\]", " ", metin or "").split())


_sayfa_onbellegi = {}


def sayfa_getir(sayfa):
    """(kök düğüm, son sayfa adı) ya da sayfa yoksa None. Aynı sayfa bir çalışmada bir kez çekilir."""
    if sayfa in _sayfa_onbellegi:
        return _sayfa_onbellegi[sayfa]
    r = istek_at("GET", WIKI_API, params={"action": "parse", "page": sayfa, "prop": "text", "format": "json",
                                          "redirects": 1})
    time.sleep(WIKI_BEKLEME_SN)
    sonuc = None
    if r is not None and r.status_code == 200 and "error" not in r.json():
        veri = r.json()["parse"]
        kurucu = DomKurucu()
        kurucu.feed(veri["text"]["*"])
        sonuc = (kurucu.kok, veri["title"])
    _sayfa_onbellegi[sayfa] = sonuc
    return sonuc


def sayfa_url(baslik):
    return "https://en.wikipedia.org/wiki/" + baslik.replace(" ", "_")


def icerik_kok(kok):
    """Sayfa içeriğinin kökü (div.mw-parser-output); başlıklar ve tablolar bunun doğrudan çocuklarıdır."""
    return next((c for c in kok.cocuklar if isinstance(c, Dugum) and "mw-parser-output" in c.sinif()), kok)


def baslik_seviyesi(d):
    """Başlık düğümüyse (seviye, metin), değilse None. Başlıklar div.mw-heading > hN içindedir."""
    if not isinstance(d, Dugum):
        return None
    if d.etiket == "div" and "mw-heading" in d.sinif():
        h = next((c for c in d.cocuklar if isinstance(c, Dugum) and re.fullmatch(r"h[2-6]", c.etiket)), None)
        if h is not None:
            return int(h.etiket[1]), temiz(h.metin())
    if re.fullmatch(r"h[2-6]", d.etiket):
        return int(d.etiket[1]), temiz(d.metin())
    return None


def akis(d):
    """Sayfanın belge sırasıyla düz akışı: başlıklar ((seviye, metin)), wikitable'lar ve p/dt/li düğümleri.
    Bazı sayfalarda başlıklar düzen tablolarının (col-begin) içinde olduğu için ağaç düz okunur."""
    for c in d.cocuklar:
        if not isinstance(c, Dugum) or c.gizli():
            continue
        b = baslik_seviyesi(c)
        if b:
            yield b
        elif c.etiket == "table":
            # Veri tablosu akışa girer; içinde wikitable olan düzen tablosunun içine inilir
            if "wikitable" in c.sinif() or not (DUZEN_TABLOSU.search(c.sinif()) or icinde_tablo_var(c)):
                yield c
            else:
                yield from akis(c)
        elif c.etiket in ("p", "dt", "li"):
            yield c
        else:
            yield from akis(c)


def icinde_tablo_var(d):
    return any(True for _ in d.hepsi("table"))


def bolum(kok, desen, kacinci=0):
    """Başlığı desene uyan bölümün düğümleri (alt bölümler dahil). desen boşsa bütün sayfa. Bulunamazsa None."""
    ogeler = list(akis(icerik_kok(kok)))
    if not desen:
        return [o for o in ogeler if isinstance(o, Dugum)]
    bulunan = 0
    for i, o in enumerate(ogeler):
        if isinstance(o, tuple) and re.search(desen, o[1], re.I):
            if bulunan < kacinci:
                bulunan += 1
                continue
            sonuc = []
            for o2 in ogeler[i + 1:]:
                if isinstance(o2, tuple):
                    if o2[0] <= o[0]:
                        break
                    continue
                sonuc.append(o2)
            return sonuc
    return None


DUZEN_TABLOSU = re.compile(r"infobox|navbox|nowraplinks|col-begin|box-|sidebar|metadata")


def tablolar(dugumler, her_tablo=False):
    """Düğümlerdeki wikitable'lar (iç içe tablolar hariç). her_tablo: düzen tabloları dışındaki bütün tablolar."""
    sonuc = []

    def gez(d):
        if not isinstance(d, Dugum):
            return
        if d.etiket == "table":
            if "wikitable" in d.sinif() or (her_tablo and not DUZEN_TABLOSU.search(d.sinif())
                                            and not icinde_tablo_var(d)):
                sonuc.append(d)
                return
        for c in d.cocuklar:
            gez(c)

    for d in dugumler:
        gez(d)
    return sonuc


class Hucre:
    def __init__(self, dugum):
        self.th = dugum.etiket == "th"
        self.metin = temiz(dugum.metin())
        self.baglantilar = dugum.baglantilar()
        stil = (dugum.nit.get("style") or "") + " " + (dugum.nit.get("bgcolor") or "")
        self.renkli = bool(re.search(r"background|^\s*#", stil))
        # İtalik: kişi bağlantısı italik yazılmış ya da (bağlantı yoksa) hücrenin bütün metni italik
        if self.baglantilar:
            # Hücrede asıl kişi düz, yardımcılar italik yazılmış olabilir (Almanya): hepsi italikse italiktir
            adaylar = [b for b in self.baglantilar if b[1] and not BAGLANTI_DISI.search(b[0])] or self.baglantilar
            self.italik = all(b[2] for b in adaylar)
        else:
            self.italik = bool(self.metin) and all(
                isinstance(c, Dugum) and c.etiket in ("i", "em") or (isinstance(c, str) and not c.strip())
                for c in dugum.cocuklar if not (isinstance(c, Dugum) and c.gizli()))


def izgara(tablo):
    """Tablonun satırları: rowspan/colspan açılmış Hucre listeleri."""
    satirlar = []

    def tablonun_satirlari(d):
        for c in d.cocuklar:
            if isinstance(c, Dugum):
                if c.etiket == "tr":
                    yield c
                elif c.etiket in ("thead", "tbody", "tfoot"):
                    yield from tablonun_satirlari(c)

    bekleyen = {}  # sütun -> [kalan satır, Hucre]
    for tr in tablonun_satirlari(tablo):
        satir = []
        sutun = 0
        hucreler = [c for c in tr.cocuklar if isinstance(c, Dugum) and c.etiket in ("td", "th")]
        for dugum in hucreler:
            while sutun in bekleyen:
                satir.append(bekleyen[sutun][1])
                bekleyen[sutun][0] -= 1
                if bekleyen[sutun][0] == 0:
                    del bekleyen[sutun]
                sutun += 1
            hucre = Hucre(dugum)
            colspan = int(re.sub(r"\D", "", dugum.nit.get("colspan") or "1") or 1)
            rowspan = int(re.sub(r"\D", "", dugum.nit.get("rowspan") or "1") or 1)
            for _ in range(min(colspan, 30)):
                satir.append(hucre)
                if rowspan > 1:
                    bekleyen[sutun] = [rowspan - 1, hucre]
                sutun += 1
        while sutun in bekleyen:
            satir.append(bekleyen[sutun][1])
            bekleyen[sutun][0] -= 1
            if bekleyen[sutun][0] == 0:
                del bekleyen[sutun]
            sutun += 1
        satirlar.append(satir)
    return satirlar


def baslik_ve_veri(satirlar):
    """(sütun başlıkları, veri satırları). Baştaki tamamı th olan satırlar başlıktır; iki satırlı başlık birleştirilir.
    Aradaki tekrar başlık satırları atlanır."""
    i = 0
    basliklar = []
    while i < len(satirlar) and satirlar[i] and all(h.th for h in satirlar[i]):
        for j, h in enumerate(satirlar[i]):
            if j >= len(basliklar):
                basliklar.append("")
            if h.metin and h.metin.lower() not in basliklar[j]:
                basliklar[j] = (basliklar[j] + " " + h.metin.lower()).strip()
        i += 1
        if basliklar and i < len(satirlar) and not any(h.th for h in satirlar[i]):
            break
    if not basliklar and satirlar and not any(sayi(h.metin) for h in satirlar[0]):
        # Başlık satırı th değil td ile yazılmış (sayı içermeyen ilk satır başlıktır)
        basliklar = [h.metin.lower() for h in satirlar[0]]
        i = 1
    veri = [s for s in satirlar[i:] if s and not all(h.th for h in s)]
    return basliklar, veri


def sutun_bul(basliklar, desen, haric=()):
    if not desen:
        return None
    return next((i for i, b in enumerate(basliklar) if re.search(desen, b, re.I) and i not in haric), None)


def tablo_sec(dugumler, ayar, gerekli_sutunlar):
    """Bölümdeki uygun tablolardan ayar['tablo']'ıncısı: (başlıklar, veri) ya da None.
    gerekli_sutunlar: ayar anahtarları; bir öğe demet ise içindekilerden biri yeterlidir (ör. başlangıç ya da dönem).
    tablo_adet: bölünmüş tablolarda (ör. 1909–1974 ve 1974– ayrı) art arda kaç tablonun satırları birleştirilir.
    her_tablo: wikitable sınıfı olmayan tablolar da aranır."""
    def var(anahtar):
        if anahtar == "deger_sutunu" and "deger_sutun_no" in ayar:
            return True
        return not ayar.get(anahtar) or sutun_bul(basliklar, ayar[anahtar]) is not None

    def zorunlu(g):
        return any(var(a) and ayar.get(a) for a in g) if isinstance(g, tuple) else var(g)

    adaylar = []
    for t in tablolar(dugumler, ayar.get("her_tablo", False)):
        basliklar, veri = baslik_ve_veri(izgara(t))
        if all(zorunlu(g) for g in gerekli_sutunlar):
            adaylar.append((basliklar, veri))
    sira = ayar.get("tablo", 0)
    if sira >= len(adaylar):
        return None
    basliklar, veri = adaylar[sira]
    for b2, v2 in adaylar[sira + 1:sira + ayar.get("tablo_adet", 1)]:
        # Birleştirilen tabloların sütunları ilk tabloya göre hizalanır
        hiza = [b2.index(b) if b in b2 else None for b in basliklar]
        veri = veri + [[s[i] if i is not None and i < len(s) else Hucre(Dugum("td", {})) for i in hiza] for s in v2]
    return basliklar, veri


def sayi(metin, kacinci=0):
    """Metindeki kacinci'ncı tam sayı ('1,108' -> 1108) ya da None."""
    sayilar = re.findall(r"\d[\d,]*", metin or "")
    return int(sayilar[kacinci].replace(",", "")) if kacinci < len(sayilar) else None


# Kişi/kulüp bağlantısı sayılmayan sayfalar
BAGLANTI_DISI = re.compile(r"national (football|under)|Interim management|Caretaker|^List of|season$|"
                           r"^(UEFA|FIFA|Copa|Coppa|Coupe|FA Cup|DFB|Supercopa|Premier League|La Liga|Serie A|Bundesliga|"
                           r"Ligue 1|Süper Lig)\b", re.I)


def kisi_baglantisi(hucre, sayfa_baglantilari):
    """(sayfa adı ya da None, isim). Hücrede bağlantı yoksa sayfadaki aynı metinli bağlantı kullanılır."""
    adaylar = [b for b in hucre.baglantilar if b[1] and not BAGLANTI_DISI.search(b[0])]
    # Düz ve italik bağlantı birlikteyse asıl kişi düz yazılandır (italikler yardımcı, ör. Almanya)
    adaylar = [b for b in adaylar if not b[2]] or adaylar
    if adaylar:
        b = max(adaylar, key=lambda b: len(b[1]))
        return b[0], b[1]
    isim = re.sub(r"\s*\(.*?\)\s*", " ", hucre.metin).strip(" *†‡§#^¶")
    isim = " ".join(isim.split())
    return sayfa_baglantilari.get(isim), isim


def sayfa_baglanti_haritasi(kok):
    """Bağlantı metni -> sayfa adı (bağlantısız tekrar eden isimler için)."""
    harita = {}
    for a in kok.hepsi("a"):
        href = (a.nit.get("href") or "").split("#")[0]
        if href.startswith("/wiki/") and ":" not in href[6:]:
            metin = temiz(a.metin())
            if metin and metin not in harita:
                harita[metin] = unquote(href[6:]).replace("_", " ")
    return harita


# --------------------------------------------------------------------------------------------------------------------
# Liste aileleri: her ayrıştırıcı (satırlar, hata) döndürür. Satır: {isim, wiki, deger, ipucu}
# --------------------------------------------------------------------------------------------------------------------
class ListeHatasi(Exception):
    pass


def siralama_ayristir(kok, dugumler, ayar):
    """K1, K2, K4, K5, K6, B2, B3: isim ve değer sütunlu tablo."""
    secim = tablo_sec(dugumler, ayar, ["isim_sutunu", "deger_sutunu", "sira_sutunu"])
    if secim is None:
        raise ListeHatasi(f"uygun tablo yok (isim: {ayar.get('isim_sutunu')}, değer: {ayar.get('deger_sutunu')})")
    basliklar, veri = secim
    i_isim = sutun_bul(basliklar, ayar["isim_sutunu"])
    # deger_sutun_no: başlığı boş ya da belirsiz sütun için sütun numarası (0'dan)
    i_deger = ayar.get("deger_sutun_no", sutun_bul(basliklar, ayar.get("deger_sutunu"), haric=(i_isim,)))
    i_sira = sutun_bul(basliklar, ayar.get("sira_sutunu"), haric=(i_isim,))
    parca = ayar.get("deger_parca", 0)  # hücrede birden fazla sayı varsa kaçıncısı ("377 / 228" -> 1)
    # Maç sayısı (K4'te eşitlikte az maç önde): mac_sutunu'na uyan sütundan ya da değer hücresindeki mac_parca'ncı sayıdan
    # ("82 (131)" -> mac_parca 1). Tabloda yoksa satırda maç olmaz.
    i_mac = sutun_bul(basliklar, ayar.get("mac_sutunu"), haric=(i_isim, i_deger, i_sira))
    mac_parca = ayar.get("mac_parca")
    harita = sayfa_baglanti_haritasi(kok)
    satirlar = []
    for s in veri:
        if max(i_isim, i_deger or 0, i_sira or 0) >= len(s):
            continue
        hucre = s[i_isim]
        if not hucre.metin or re.search(ayar.get("atla", r"^(total|others?|own goals?)\b|\bplayers?$"), hucre.metin, re.I):
            continue
        deger = sayi(s[i_deger].metin, parca) if i_deger is not None else None
        sira = sayi(s[i_sira].metin) if i_sira is not None else None
        if (i_deger is not None and deger is None) or (i_sira is not None and sira is None):
            continue
        if mac_parca is not None and i_deger is not None:
            mac = sayi(s[i_deger].metin, mac_parca)
        else:
            mac = sayi(s[i_mac].metin) if i_mac is not None and i_mac < len(s) else None
        wiki, isim = kisi_baglantisi(hucre, harita)
        satirlar.append({"isim": isim, "wiki": wiki, "deger": deger, "mac": mac, "kaynak_sira": sira})

    if i_sira is not None:
        # Ödül sıralamaları: sıra sütununa göre; değer (puan) varsa saklanır ama ekranda görünmez
        if any(a["kaynak_sira"] > b["kaynak_sira"] for a, b in zip(satirlar, satirlar[1:])):
            raise ListeHatasi("tablo sıra sütununa göre dizili değil")
        for s in satirlar:
            s["sira"] = s["kaynak_sira"]
    else:
        if any(a["deger"] < b["deger"] for a, b in zip(satirlar, satirlar[1:])):
            raise ListeHatasi("tablo değere göre büyükten küçüğe dizili değil (yanlış tablo seçilmiş olabilir)")
        for n, s in enumerate(satirlar):
            s["sira"] = satirlar[n - 1]["sira"] if n and s["deger"] == satirlar[n - 1]["deger"] else n + 1
    return satirlar[:SIRALAMA_SATIR]


GOL_GRUBU = re.compile(r"^(\d+)\s+goals?\b", re.I)


def gruplu_ayristir(kok, dugumler, ayar):
    """K3: "6 goals" başlıklı gruplu liste. Aynı gruptakiler eşittir."""
    harita = sayfa_baglanti_haritasi(kok)
    satirlar = []
    deger = None

    def gez(d):
        nonlocal deger
        if not isinstance(d, Dugum) or d.gizli():
            return
        if d.etiket in ("p", "dt"):
            m = GOL_GRUBU.match(temiz(d.metin()))
            if m:
                deger = int(m.group(1))
                return
            if re.match(r"^\d+\s+own goals?", temiz(d.metin()), re.I):
                deger = None
                return
        if d.etiket == "li" and deger is not None:
            hucre = Hucre(d)
            wiki, isim = kisi_baglantisi(hucre, harita)
            satirlar.append({"isim": re.sub(r"\s*\(.*$", "", isim), "wiki": wiki, "deger": deger})
            return
        for c in d.cocuklar:
            gez(c)

    for d in dugumler:
        gez(d)
    if not satirlar:
        raise ListeHatasi("gol grubu ('N goals') bulunamadı")
    for n, s in enumerate(satirlar):
        s["sira"] = satirlar[n - 1]["sira"] if n and s["deger"] == satirlar[n - 1]["deger"] else n + 1
    return satirlar[:SIRALAMA_SATIR]


YIL = re.compile(r"(18|19|20)\d{2}")
GOREVDE = re.compile(r"present|current|incumbent|today|active|now\b", re.I)
ARALIK = re.compile(r"((?:18|19|20)\d{2})(\s*[–—-]\s*(?:(?:\d{1,2}\s+)?[A-Za-z]{3,9}\.?,?\s+(?:\d{1,2},?\s+)?)?"
                    r"((?:18|19|20)\d{2}|(?<=[–—-])\d{2}(?!\d))?)?")


def yil_araligi(metin):
    """Bir hücredeki yıl aralıkları: '1996–00, 2002–04' -> (1996, 2004); '2025–' ya da '2026–present' -> (2025, None);
    '1928–29 1927–28' -> (1927, 1929). Yıl yoksa (None, None)."""
    baslar, bitler, acik = [], [], False
    for m in ARALIK.finditer(metin or ""):
        bas = int(m.group(1))
        baslar.append(bas)
        if m.group(2) is None:
            bitler.append(bas)
        elif m.group(3) is None:
            acik = True
        else:
            bit = int(m.group(3))
            if bit < 100:
                bit = bas // 100 * 100 + bit
                bit = bit if bit >= bas else bit + 100
            bitler.append(bit)
    if not baslar:
        return None, None
    if acik or GOREVDE.search(metin or ""):
        return min(baslar), None
    return min(baslar), max(bitler)


AYLAR = {a: i for i, a in enumerate(
    ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"], start=1)}
TARIH = re.compile(r"(?:(\d{1,2})\s+)?(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?\s+(?:(\d{1,2}),?\s+)?"
                   r"((?:18|19|20)\d{2})", re.I)


def tarihler(metin):
    """Metindeki ay içeren tarihler (gün yoksa ayın 15'i): '9 September 2025 – 27 April 2026' -> [date, date]."""
    sonuc = []
    for m in TARIH.finditer(metin or ""):
        gun = int(m.group(1) or m.group(3) or 15)
        try:
            sonuc.append(date(int(m.group(4)), AYLAR[m.group(2).lower()[:3]], min(gun, 28)))
        except ValueError:
            pass
    return sonuc


KESIN_TARIH = re.compile(r"\b(\d{1,2})\s+(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?,?\s+((?:18|19|20)\d{2})"
                         r"|\b(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?\s+(\d{1,2}),?\s+((?:18|19|20)\d{2})",
                         re.I)


def kesin_tarihler(metin):
    """Metindeki gün, ay ve yılı yazan tarihler (H1 dönem sınırları): '27 May 2016 – 17 December 2018' -> [date, date].
    tarihler()'den farkı: gün yazmayan tarih alınmaz, gün kırpılmaz (31 May 31 May'dır)."""
    sonuc = []
    for m in KESIN_TARIH.finditer(metin or ""):
        gun, ay, yil = (m.group(1), m.group(2), m.group(3)) if m.group(1) else (m.group(5), m.group(4), m.group(6))
        try:
            sonuc.append(date(int(yil), AYLAR[ay.lower()[:3]], int(gun)))
        except ValueError:
            pass
    return sonuc


def donem_tarihleri(bas_metin, bit_metin, donem_metin):
    """(başlangıç, bitiş) kesin tarihleri; gün-ay-yıl yazmayan uç None. Tek dönem sütununda iki tarih gerekir."""
    if donem_metin is not None:
        t = kesin_tarihler(donem_metin)
        return (t[0], t[1]) if len(t) == 2 else (t[0] if t else None, None)
    t1, t2 = kesin_tarihler(bas_metin), kesin_tarihler(bit_metin)
    return (t1[0] if t1 else None), (t2[0] if t2 else None)


def gorev_gunu(bas_metin, bit_metin, donem_metin):
    """Görev süresi (gün) ya da tarihler ay hassasiyetinde değilse None."""
    if donem_metin is not None:
        t = tarihler(donem_metin)
        return (t[1] - t[0]).days if len(t) == 2 else None
    t1, t2 = tarihler(bas_metin), tarihler(bit_metin)
    return (t2[0] - t1[0]).days if t1 and t2 else None


def donem_yillari(bas_metin, bit_metin, donem_metin):
    """(başlangıç yılı, bitiş yılı ya da None = görevde). Okunamazsa (None, None)."""
    if donem_metin is not None:
        return yil_araligi(donem_metin)
    m = YIL.search(bas_metin or "")
    if not m:
        return None, None
    bas = int(m.group())
    m2 = YIL.search(bit_metin or "")
    if not m2 or GOREVDE.search(bit_metin or ""):
        return bas, None  # bitişte yıl yok ("—", boş): görevde sayılır; görevde olmayan eski satır sonra düzeltilir
    return bas, int(m2.group())


def gecici_mi(ayar, isim, metinler, hucre=None, bas=None, bit=None):
    """gecici_isimler: sayfada işaretlenmemiş geçici hocalar. "İsim" bütün dönemleri, ["İsim", başlangıç yılı] ya da
    ["İsim", başlangıç, bitiş] sadece o dönemi geçici sayar."""
    elle = any(g == isim if isinstance(g, str) else (g[0] == isim and g[1] == bas and (len(g) < 3 or g[2] == bit))
               for g in ayar.get("gecici_isimler", []))
    return (elle or any(re.search(ayar["gecici"], m, re.I) for m in metinler)
            or (hucre is not None and ayar.get("italik_gecici") and hucre.italik)
            or (hucre is not None and ayar.get("renkli_gecici") and hucre.renkli))


def hoca_tablosu(kok, dugumler, ayar):
    """Hoca tablosundan dönemler: [{isim, wiki, bas, bit, gecici}]. Dönem ya başlangıç/bitiş sütunlarından ya da tek
    dönem sütunundan (ör. '1996–2000', '2001–02' sezon satırları) okunur."""
    secim = tablo_sec(dugumler, ayar, ["isim_sutunu", ("bas_sutunu", "donem_sutunu")])
    if secim is None:
        raise ListeHatasi("uygun hoca tablosu yok")
    basliklar, veri = secim
    w = ayar.get("blok_genislik")
    if w:
        # Yan yana bloklu tablo ("Yıl | Hoca | Yıl | Hoca ..."): bloklar sırayla alt alta okunur
        veri = [s[b * w:(b + 1) * w] for b in range(len(basliklar) // w) for s in veri
                if len(s) >= (b + 1) * w and s[b * w].metin]
        basliklar = basliklar[:w]
    i_isim = sutun_bul(basliklar, ayar["isim_sutunu"])
    i_bas = sutun_bul(basliklar, ayar.get("bas_sutunu"), haric=(i_isim,))
    i_bit = sutun_bul(basliklar, ayar.get("bit_sutunu"), haric=(i_isim, i_bas)) if i_bas is not None else None
    i_donem = sutun_bul(basliklar, ayar.get("donem_sutunu"), haric=(i_isim,)) if i_bas is None else None
    i_not = sutun_bul(basliklar, ayar.get("not_sutunu"), haric=(i_isim,))
    harita = sayfa_baglanti_haritasi(kok)

    def hucre_metni(s, i):
        return s[i].metin if i is not None and i < len(s) else None

    donemler = []
    for s in veri:
        if i_isim >= len(s):
            continue
        hucre = s[i_isim]
        if not hucre.metin or re.match(r"^total\b", hucre.metin, re.I):
            continue
        bas, bit = donem_yillari(hucre_metni(s, i_bas), hucre_metni(s, i_bit), hucre_metni(s, i_donem))
        if bas is None:
            continue
        if ayar.get("sadece_baslangic"):
            bit = None  # Sadece göreve başlama yılı yazan listeler: bitiş bir sonraki kalıcı hocanın başlangıcıdır
        # Geçici işareti: isim hücresi, isimden önceki hücre (sıra / "int" sütunu), not ve dönem sütunları
        kontrol = [hucre.metin] + [m for m in (hucre_metni(s, i_not), hucre_metni(s, i_donem), hucre_metni(s, i_bas),
                                               hucre_metni(s, i_bit)) if m]
        if i_isim > 0 and s[i_isim - 1] is not hucre:
            kontrol.append(s[i_isim - 1].metin)
        wiki, isim = kisi_baglantisi(hucre, harita)
        isim = re.sub(r"\s*\((caretaker|interim|c)\)", "", isim, flags=re.I)
        # Sayfada işaretlenmemiş geçici hocalar: tarihleri tam yazılmış ve görevi kisa_donem_gun'den kısa sürmüş
        gun = gorev_gunu(hucre_metni(s, i_bas), hucre_metni(s, i_bit), hucre_metni(s, i_donem))
        kisa = gun is not None and gun < ayar.get("kisa_donem_gun", 0)
        # H1 için kesin tarihler; sadece başlangıç yılı yazan listelerde bitiş tarihi yoktur
        bas_tarih, bit_tarih = donem_tarihleri(hucre_metni(s, i_bas), hucre_metni(s, i_bit), hucre_metni(s, i_donem))
        if ayar.get("sadece_baslangic") or bit is None:
            bit_tarih = None
        donemler.append({"isim": isim, "wiki": wiki, "bas": bas, "bit": bit, "bas_tarih": bas_tarih,
                         "bit_tarih": bit_tarih, "gecici": kisa or gecici_mi(ayar, isim, kontrol, hucre, bas, bit)})
    return donemler


def hoca_listesi(kok, dugumler, ayar):
    """Madde listesi biçimindeki hocalar: 'Lori Polster (1950)', 'Theo Kirchberg (1965–71)'."""
    harita = sayfa_baglanti_haritasi(kok)
    donemler = []
    for d in dugumler:
        if not isinstance(d, Dugum) or d.etiket != "li":
            continue
        hucre = Hucre(d)
        m = re.search(r"\(([^)]*\d{4}[^)]*)\)", hucre.metin)
        if not m:
            continue
        bas, bit = yil_araligi(m.group(1))
        wiki, isim = kisi_baglantisi(hucre, harita)
        # Şablon listelerinde geçici hoca ismin yanında üst simgeyle işaretlenir: "Coito<sup>c</sup>"
        ust_simge = any(u.metin().strip().lower() in ("c", "ct", "i", "int") for u in d.hepsi("sup"))
        donemler.append({"isim": isim, "wiki": wiki, "bas": bas, "bit": bit, "bas_tarih": None, "bit_tarih": None,
                         "gecici": ust_simge or gecici_mi(ayar, isim, [hucre.metin], hucre, bas, bit)})
    return donemler


def hoca_ayristir(kok, dugumler, ayar):
    """K7, K8: hoca dönemleri tablosu, eskiden yeniye ya da yeniden eskiye. (son 10 kalıcı dönem, bütün kalıcılar)
    Kalıcı dönemlerde bas_tarih / bit_tarih kesin tarihtir (gün-ay-yıl) ya da None (H1, HOCA_DONEMLERI)."""
    donemler = (hoca_listesi if ayar.get("liste_bicimi") else hoca_tablosu)(kok, dugumler, ayar)
    if not donemler:
        raise ListeHatasi("hoca dönemi okunamadı")
    if donemler[0]["bas"] > donemler[-1]["bas"]:
        donemler.reverse()
    # Tabloda art arda bölünmüş aynı kişi tek dönemdir
    birlesik = []
    for d in donemler:
        onceki = birlesik[-1] if birlesik else None
        if onceki and not d["gecici"] and not onceki["gecici"] and (d["wiki"] or d["isim"]) == (onceki["wiki"] or onceki["isim"]):
            onceki["bit"] = d["bit"]
            onceki["bit_tarih"] = d["bit_tarih"]  # Birleşen dönem ilk satırın başlangıcından son satırın bitişine
        else:
            birlesik.append(d)
    kalicilar = [d for d in birlesik if not d["gecici"]]
    # Görevde görünen eski satır (bitişi boş) en son satır değilse bitişi bir sonrakinin başlangıcıdır
    for n, d in enumerate(kalicilar[:-1]):
        if d["bit"] is None:
            d["bit"] = kalicilar[n + 1]["bas"]
            d["bit_tarih"] = None  # Tahmin edilen bitiş kesin tarih değildir
    if kalicilar and kalicilar[-1] is birlesik[-1] and (kalicilar[-1]["bit"] or 0) >= date.today().year:
        kalicilar[-1]["bit"] = None
        kalicilar[-1]["bit_tarih"] = None  # Görevde: H1 sadece biten dönemler
    son10 = list(reversed(kalicilar))[:10]
    satirlar = [{"isim": d["isim"], "wiki": d["wiki"], "deger": None,
                 "ipucu": f"{d['bas']}–{d['bit'] if d['bit'] is not None else ''}"} for d in son10]
    for n, s in enumerate(satirlar, start=1):
        s["sira"] = n
    havuz = [d for d in kalicilar if (d["bit"] or 9999) >= HOCA_HAVUZU_ILK_YIL]
    return satirlar, havuz


def sezon_adi(sezon):
    return f"{sezon}/{str(sezon + 1)[-2:]}"


def final_sezonu(metin):
    """Final hücresinden sezon başlangıç yılı: '2024–25' -> 2024, '22 May 2026' -> 2025, '2003' -> 2002."""
    m = re.search(r"((?:18|19|20)\d{2})\s*[–—/-]\s*(\d{2,4})\b", metin)
    if m:
        return int(m.group(1))
    m = YIL.search(metin)
    if not m:
        return None
    yil = int(m.group())
    # Temmuz-Ağustos finalleri biten sezonundur (2020'de finaller COVID yüzünden yaza kaydı)
    ay = re.search(r"\b(Sep|Oct|Nov|Dec)", metin)
    return yil if ay else yil - 1


def kupa_ayristir(kok, dugumler, ayar, son_sezon):
    """K9, K10: finaller tablosu. [(sezon, şampiyon satırı, finalist satırı)] yeniden eskiye."""
    secim = tablo_sec(dugumler, ayar, ["sezon_sutunu", "kazanan_sutunu", "ikinci_sutunu"])
    if secim is None:
        raise ListeHatasi("uygun finaller tablosu yok")
    basliklar, veri = secim
    i_sezon = sutun_bul(basliklar, ayar["sezon_sutunu"])
    i_kazanan = sutun_bul(basliklar, ayar["kazanan_sutunu"])
    i_ikinci = sutun_bul(basliklar, ayar["ikinci_sutunu"])
    harita = sayfa_baglanti_haritasi(kok)
    finaller = {}
    for s in veri:
        if max(i_sezon, i_kazanan, i_ikinci) >= len(s):
            continue
        sezon = final_sezonu(s[i_sezon].metin)
        if sezon is None or sezon > son_sezon or not s[i_kazanan].metin:
            continue
        kazanan = kisi_baglantisi(s[i_kazanan], harita)
        ikinci = kisi_baglantisi(s[i_ikinci], harita)
        finaller[sezon] = (
            {"isim": re.sub(r"\s*\(\d+\)", "", kazanan[1]), "wiki": kazanan[0]},
            {"isim": re.sub(r"\s*\(\d+\)", "", ikinci[1]), "wiki": ikinci[0]},
        )
    if not finaller:
        raise ListeHatasi("final satırı okunamadı")
    return [(sezon, *finaller[sezon]) for sezon in sorted(finaller, reverse=True)]


def veri_ayristir(ayar, son_sezon):
    """K11: kulübün (anahtar: Transfermarkt kulüp kimliği) turnuvadaki gol ve maç toplamları, son biten sezon dahil
    (süren sezon sayılmaz). Sıra gole göre (eşit golde aynı sıra, az maçlı önce yazılır)."""
    toplam = {}
    bas = 0
    while True:
        sayfa = (supabase.table("oyuncu_sezon_istatistikleri").select("oyuncu_id, gol, mac")
                 .eq("kulup_tm_id", int(ayar["anahtar"])).eq("turnuva_id", ayar["turnuva"]).lte("sezon", son_sezon)
                 .order("oyuncu_id").order("sezon").range(bas, bas + SAYFA_BOYUTU - 1).execute().data)
        for r in sayfa:
            t = toplam.setdefault(r["oyuncu_id"], [0, 0])
            t[0] += r["gol"] or 0
            t[1] += r["mac"] or 0
        if len(sayfa) < SAYFA_BOYUTU:
            break
        bas += SAYFA_BOYUTU
    if not toplam:
        raise ListeHatasi(f"veri yok: kulüp {ayar['anahtar']}, turnuva {ayar['turnuva']}")
    oyuncular = tablodan_oku("oyuncular", "id", list(toplam), "isim, transfermarkt_id")
    satirlar = [{"isim": oyuncular[i]["isim"], "wiki": None, "cevap_id": i, "deger": g, "mac": m,
                 "tm": oyuncular[i]["transfermarkt_id"]} for i, (g, m) in toplam.items()]
    # duzeltmeler: Transfermarkt'ta sezonu eksik oyuncu için başka kaynaktan değer (TM kimliği -> deger, mac, kaynak_notu)
    duzeltmeler = ayar.get("duzeltmeler", {})
    for s in satirlar:
        if s["tm"] in duzeltmeler:
            d = duzeltmeler[s["tm"]]
            s.update(deger=d["deger"], mac=d.get("mac", s["mac"]), kaynak_notu=d["kaynak_notu"])
    eksik = set(duzeltmeler) - {s["tm"] for s in satirlar}
    if eksik:
        raise ListeHatasi("düzeltilecek oyuncu listede yok: " + ", ".join(sorted(eksik)))
    satirlar.sort(key=lambda s: (-s["deger"], s["mac"]))
    for n, s in enumerate(satirlar):
        s["sira"] = satirlar[n - 1]["sira"] if n and s["deger"] == satirlar[n - 1]["deger"] else n + 1
    return satirlar[:ayar.get("satir", SIRALAMA_SATIR)]


# --------------------------------------------------------------------------------------------------------------------
# Yapılandırma -> liste tanımları
# --------------------------------------------------------------------------------------------------------------------
def son_biten_sezon():
    bugun = date.today()
    return bugun.year - 1 if bugun.month >= 7 else bugun.year - 2


def liste_tanimlari(aile_kodlari):
    """[(kod, ayar)]: ayar ailenin ortak ayarlarıyla listenin kendi ayarlarının birleşimi."""
    yapilandirma = json.loads(YAPILANDIRMA.read_text(encoding="utf-8"))["aileler"]
    son_sezon = son_biten_sezon()
    tanimlar = []
    for kod in aile_kodlari:
        aile = yapilandirma[kod]
        ortak = {k: v for k, v in aile.items() if k not in ("sezonlar", "yillar", "listeler", "ozel")}
        listeler = list(aile.get("listeler", []))
        for aralik in aile.get("sezonlar", []):
            for sezon in range(aralik["ilk"], min(aralik.get("son") or son_sezon, son_sezon) + 1):
                listeler.append({"anahtar": str(sezon), "baslik": sezon_adi(sezon),
                                 "sayfa": aralik["sayfa"].format(sezon=sezon, sezon2=f"{(sezon + 1) % 100:02d}")})
        if "yillar" in aile:
            y = aile["yillar"]
            for yil in range(y["ilk"], date.today().year + 1):
                if yil in y.get("haric", []):
                    continue
                listeler.append({"anahtar": str(yil), "baslik": str(yil),
                                 "sayfa": [s.format(yil=yil) for s in y["sayfa"]],
                                 "yoksa_atla": yil >= date.today().year})
        for liste in listeler:
            ayar = {**ortak, **liste, **aile.get("ozel", {}).get(liste["anahtar"], {})}
            tanimlar.append((kod, ayar))
    return tanimlar


def listeyi_ayristir(kod, ayar, son_sezon):
    """{'kod', 'anahtar', 'baslik', 'url', 'satirlar', 'havuz', 'hata'}; sayfası yoksa ve atlanabilirse None."""
    liste = {"kod": kod, "anahtar": ayar["anahtar"], "baslik": ayar["baslik"], "url": None, "satirlar": [],
             "havuz": [], "hata": None, "cevap": ayar["cevap"], "tur": ayar["tur"]}
    if ayar["bicim"] == "veri":
        liste["url"] = sayfa_url(ayar["kaynak_sayfa"])
        try:
            liste["satirlar"] = veri_ayristir(ayar, son_sezon)
        except ListeHatasi as e:
            liste["hata"] = str(e)
        return liste
    sayfalar = ayar["sayfa"] if isinstance(ayar["sayfa"], list) else [ayar["sayfa"]]
    sonuc = None
    for sayfa in sayfalar:
        sonuc = sayfa_getir(sayfa)
        if sonuc:
            break
    if sonuc is None:
        if ayar.get("yoksa_atla"):
            return None
        liste["url"] = sayfa_url(sayfalar[0])
        liste["hata"] = f"sayfa yok: {sayfalar[0]}"
        return liste
    kok, baslik = sonuc
    liste["url"] = sayfa_url(baslik)
    dugumler = bolum(kok, ayar.get("bolum"), ayar.get("bolum_sira", 0))
    if dugumler is None:
        if ayar.get("yoksa_atla"):
            return None
        liste["hata"] = f"bölüm yok: {ayar.get('bolum')}"
        return liste
    try:
        bicim = ayar["bicim"]
        if bicim == "tablo":
            liste["satirlar"] = siralama_ayristir(kok, dugumler, ayar)
        elif bicim == "gruplu":
            liste["satirlar"] = gruplu_ayristir(kok, dugumler, ayar)
        elif bicim == "hoca":
            liste["satirlar"], liste["havuz"] = hoca_ayristir(kok, dugumler, ayar)
        elif bicim == "kupa":
            finaller = kupa_ayristir(kok, dugumler, ayar, son_sezon)
            if kod == "K9":
                liste["satirlar"] = [{**k, "deger": None, "ipucu": sezon_adi(s)} for s, k, _ in finaller[:10]]
            else:
                liste["satirlar"] = [r for s, k, i in finaller[:5] for r in (
                    {**k, "deger": None, "ipucu": f"{sezon_adi(s)} · şampiyon"},
                    {**i, "deger": None, "ipucu": f"{sezon_adi(s)} · finalist"})]
            for n, s in enumerate(liste["satirlar"], start=1):
                s["sira"] = n
        else:
            raise ListeHatasi(f"bilinmeyen biçim: {bicim}")
    except ListeHatasi as e:
        liste["hata"] = str(e)
    return liste


# --------------------------------------------------------------------------------------------------------------------
# Eşleştirme ve eksikleri ekleme
# --------------------------------------------------------------------------------------------------------------------
def tm_kimlikleri(qidler, ozellik):
    """Wikidata kimliği -> [Transfermarkt kimlikleri]"""
    sonuc = {}
    qidler = sorted(set(qidler))
    for bas in range(0, len(qidler), 200):
        degerler = " ".join(f"wd:{q}" for q in qidler[bas:bas + 200])
        sorgu = f"SELECT ?item ?tm WHERE {{ VALUES ?item {{ {degerler} }} ?item wdt:{ozellik} ?tm . }}"
        r = istek_at("POST", SPARQL, data={"query": sorgu, "format": "json"})
        if r is None or r.status_code != 200:
            raise RuntimeError(f"Wikidata sorgusu başarısız ({ozellik}); tekrar çalıştırın.")
        for b in r.json()["results"]["bindings"]:
            sonuc.setdefault(b["item"]["value"].rsplit("/", 1)[-1], []).append(b["tm"]["value"])
    return sonuc


def tablodan_oku(tablo, kolon, degerler, secim="id"):
    """kolon değeri -> satır (kolon, id ve secim kolonları)"""
    sonuc = {}
    degerler = sorted(set(degerler))
    for bas in range(0, len(degerler), 200):
        veri = supabase.table(tablo).select(f"id, {kolon}" + (f", {secim}" if secim != "id" else "")).in_(
            kolon, degerler[bas:bas + 200]).execute().data
        sonuc.update({str(v[kolon]): v for v in veri})
    return sonuc


def oyuncu_ekle(tm_id):
    profil = api_istek_at(f"/players/{tm_id}/profile")
    istatistik = api_istek_at(f"/players/{tm_id}/stats")
    time.sleep(0.3)
    return tm_id, profil, istatistik


def hoca_getir(tm_id):
    profil = api_istek_at(f"/coaches/{tm_id}/profile")
    time.sleep(0.3)
    return tm_id, profil


def kulup_getir(tm_id):
    profil = api_istek_at(f"/clubs/{tm_id}/profile")
    time.sleep(0.3)
    return tm_id, profil


def isim_duzelt(isim):
    return " ".join((isim or "").split())


def eksikleri_ekle(eksik, dene):
    """eksik: {cevap tipi: {tm_id: kaynak isim}}. (tip -> {tm_id: yeni id}, eklenen sayıları, hatalar) döndürür.
    Denemede eklenmez; eklenecekler sahte kimlikle eşleşmiş sayılır."""
    eklenen = {t: {} for t in TM_OZELLIGI}
    hatalar = []
    if dene:
        for tip, kimlikler in eksik.items():
            eklenen[tip] = {tm: f"(eklenecek {tm})" for tm in kimlikler}
        return eklenen, hatalar

    with ThreadPoolExecutor(max_workers=IS_SAYISI) as havuz:
        if eksik["oyuncu"]:
            bilinen_turnuvalar = turnuvalari_oku()
            for tm_id, profil, istatistik in havuz.map(oyuncu_ekle, eksik["oyuncu"]):
                if not profil or not profil.get("name"):
                    hatalar.append(f"oyuncu {eksik['oyuncu'][tm_id]} (TM {tm_id}): profil alınamadı")
                    continue
                uyruklar = profil.get("citizenship") or []
                kayit = supabase.table("oyuncular").upsert({
                    "transfermarkt_id": tm_id, "isim": isim_duzelt(profil["name"]),
                    "uyruk": uyruklar[0] if uyruklar else None, "foto_url": foto_adresi(profil),
                    "dogum_tarihi": dogum_tarihi(profil),
                }, on_conflict="transfermarkt_id").execute().data[0]
                eklenen["oyuncu"][tm_id] = kayit["id"]
                if istatistik and "stats" in istatistik:
                    satirlar, turnuvalar, _ = satirlari_hazirla(kayit["id"], istatistik["stats"] or [])
                    yeni = {k: v for k, v in turnuvalar.items() if k not in bilinen_turnuvalar}
                    sezon_kaydet(kayit["id"], satirlar, yeni, eskileri_sil=False)
                    bilinen_turnuvalar.update(yeni)
                else:
                    hatalar.append(f"oyuncu {profil['name']} (TM {tm_id}): sezon istatistiği alınamadı "
                                   f"(python sezon_istatistikleri.py tamamlar)")
                print(f">> oyuncu eklendi: {isim_duzelt(profil['name'])}")

        for tm_id, profil in havuz.map(hoca_getir, eksik["teknik_direktor"]):
            if not profil or not profil.get("name"):
                hatalar.append(f"hoca {eksik['teknik_direktor'][tm_id]} (TM {tm_id}): profil alınamadı")
                continue
            uyruklar = profil.get("citizenship") or []
            ulke = ULKELER.get(uyruklar[0], uyruklar[0]) if uyruklar else "?"
            foto = profil.get("imageUrl")
            kayit = supabase.table("teknik_direktorler").upsert({
                "transfermarkt_id": tm_id, "isim": isim_duzelt(profil["name"]), "ulke": ulke,
                "dogum_tarihi": dogum_tarihi(profil), "foto_url": None if not foto or "/default." in foto else foto,
                "kaynak": "wikipedia",
            }, on_conflict="transfermarkt_id").execute().data[0]
            eklenen["teknik_direktor"][tm_id] = kayit["id"]
            print(f">> hoca eklendi: {isim_duzelt(profil['name'])} ({ulke})")

        for tm_id, profil in havuz.map(kulup_getir, eksik["kulup"]):
            if not profil or not profil.get("name"):
                hatalar.append(f"kulüp {eksik['kulup'][tm_id]} (TM {tm_id}): profil alınamadı")
                continue
            kayit = supabase.table("kulupler").upsert({
                "transfermarkt_id": tm_id, "isim": isim_duzelt(profil["name"]), "logo_url": logo_adresi(profil),
            }, on_conflict="transfermarkt_id").execute().data[0]
            eklenen["kulup"][tm_id] = kayit["id"]
            print(f">> kulüp eklendi: {isim_duzelt(profil['name'])}")
    return eklenen, hatalar


TABLO = {"oyuncu": "oyuncular", "teknik_direktor": "teknik_direktorler", "kulup": "kulupler"}
ARAMA = {"oyuncu": "players", "teknik_direktor": "coaches", "kulup": "clubs"}


def sade(isim):
    """Karşılaştırma için: aksansız, küçük harf, tek boşluk."""
    isim = unicodedata.normalize("NFKD", isim or "")
    return " ".join("".join(c for c in isim if not unicodedata.combining(c)).lower().split())


def isimle_ara(tip, isim):
    """Wikidata'da Transfermarkt kimliği olmayanlar için yedek: Transfermarkt aramasında isim birebir (aksansız)
    tek sonuç varsa (tm_id, Transfermarkt ismi), yoksa None."""
    sonuc = api_istek_at(f"/{ARAMA[tip]}/search/{quote(isim)}")
    time.sleep(0.3)
    sonuclar = (sonuc or {}).get("results", [])
    tam = [r for r in sonuclar if sade(r.get("name")) == sade(isim)]
    # Sadece soyadı yazılmış listeler ("Ahuntchaín"): aramada tek sonuç varsa ve soyadı tutuyorsa
    if not tam and len(isim.split()) == 1 and len(sonuclar) == 1 and sade(sonuclar[0].get("name")).split()[-1:] == [sade(isim)]:
        tam = sonuclar
    return (str(tam[0]["id"]), tam[0]["name"]) if len(tam) == 1 else None


def eslestir(listeler, dene):
    """Satırlara cevap_id yazar; eksikleri ekler. (eklenen sayıları, ekleme hataları) döndürür."""
    # Hoca havuzu da eşleştirilir (eklenmek için)
    kayitlar = [(l["cevap"], s) for l in listeler for s in l["satirlar"]]
    kayitlar += [("teknik_direktor", h) for l in listeler for h in l["havuz"]]
    qid = wikidata_kimlikleri([s["wiki"] for _, s in kayitlar if s.get("wiki")])
    tm = {tip: tm_kimlikleri({qid[s["wiki"]] for t, s in kayitlar if t == tip and qid.get(s.get("wiki"))},
                             TM_OZELLIGI[tip]) for tip in TM_OZELLIGI}

    mevcut = {tip: tablodan_oku(TABLO[tip], "transfermarkt_id",
                                [k for liste in tm[tip].values() for k in liste]) for tip in TM_OZELLIGI}
    # Oyuncularda Wikidata kimliği de kayıtlı (wikipedia.py): TM kimliği Wikidata'da yoksa ya da farklıysa yedek
    oyuncu_wd = tablodan_oku("oyuncular", "wikidata_id", [qid[s["wiki"]] for t, s in kayitlar
                                                         if t == "oyuncu" and qid.get(s.get("wiki"))])

    eksik = {tip: {} for tip in TM_OZELLIGI}
    for tip, s in kayitlar:
        if s.get("cevap_id"):  # K11: kendi verimizden, zaten eşleşmiş
            continue
        q = qid.get(s.get("wiki"))
        s["qid"] = q
        if tip == "oyuncu" and q in oyuncu_wd:
            s["cevap_id"] = oyuncu_wd[q]["id"]
            continue
        adaylar = tm[tip].get(q, [])
        bulunan = next((mevcut[tip][k]["id"] for k in adaylar if k in mevcut[tip]), None)
        if bulunan:
            s["cevap_id"] = bulunan
        elif adaylar:
            s["tm_id"] = adaylar[0]
            eksik[tip].setdefault(adaylar[0], s["isim"])

    # Yedek: listede (havuzda değil) eşleşmeyenler Transfermarkt'ta Wikipedia sayfa adıyla, bulunamazsa tablodaki
    # isimle aranır
    isimle = {}
    aranacak = {}
    for l in listeler:
        for s in l["satirlar"]:
            if not s.get("cevap_id") and not s.get("tm_id"):
                adlar = [re.sub(r"\s*\(.*?\)", "", s["wiki"]).strip()] if s.get("wiki") else []
                adlar += [s["isim"]] if s["isim"] not in adlar else []
                aranacak.setdefault((l["cevap"], tuple(adlar)), []).append(s)
    for (tip, adlar), satirlar in aranacak.items():
        bulunan, ad = None, None
        for ad in adlar:
            bulunan = isimle_ara(tip, ad)
            if bulunan:
                break
        if not bulunan:
            continue
        tm_id, tm_isim = bulunan
        isimle[(tip, tm_id)] = f"{ad} -> {tm_isim} (TM {tm_id})"
        kayit = tablodan_oku(TABLO[tip], "transfermarkt_id", [tm_id]).get(tm_id)
        for s in satirlar:
            if kayit:
                s["cevap_id"] = kayit["id"]
            else:
                s["tm_id"] = tm_id
                eksik[tip].setdefault(tm_id, s["isim"])

    eklenen, hatalar = eksikleri_ekle(eksik, dene)
    for tip, s in kayitlar:
        if not s.get("cevap_id") and s.get("tm_id"):
            s["cevap_id"] = eklenen[tip].get(s["tm_id"])
    return {tip: len(eklenen[tip]) for tip in TM_OZELLIGI}, hatalar, sorted(isimle.values())


# --------------------------------------------------------------------------------------------------------------------
# Kontrol, yazma, rapor
# --------------------------------------------------------------------------------------------------------------------
def kontrol(liste):
    """Listenin hatası ya da None."""
    if liste["hata"]:
        return liste["hata"]
    satirlar = liste["satirlar"]
    if len(satirlar) < 10:
        return f"{len(satirlar)} satır var, en az 10 gerekir"
    eslesmeyen = [s["isim"] for s in satirlar[:10] if not s.get("cevap_id")]
    if eslesmeyen:
        return "eşleşmedi: " + ", ".join(eslesmeyen)
    if liste["tur"] == "son10":
        farkli = len({s["cevap_id"] for s in satirlar})
        en_az = 5 if liste["cevap"] == "kulup" else 6
        if farkli < en_az:
            return f"{farkli} farklı cevap var, en az {en_az} gerekir"
    return None


def kayda_yaz(liste, hata):
    supabase.table("top10_kaynak_listeleri").upsert({
        "kod": liste["kod"], "anahtar": liste["anahtar"], "baslik_degiskeni": liste["baslik"],
        "kaynak_url": liste["url"], "cekim_tarihi": datetime.now(timezone.utc).isoformat(),
        "satirlar": [{"sira": s["sira"], "cevap_tipi": liste["cevap"], "cevap_id": s.get("cevap_id"),
                      "kaynak_isim": s["isim"], "deger": s.get("deger"), "ipucu": s.get("ipucu"),
                      **({"mac": s["mac"]} if s.get("mac") is not None else {}),
                      **({"kaynak_notu": s["kaynak_notu"]} if s.get("kaynak_notu") else {})}
                     for s in liste["satirlar"]],
        "durum": "hatali" if hata else "tamam", "hata": hata,
    }, on_conflict="kod,anahtar").execute()


HOCA_DONEMLERI = "HOCA_DONEMLERI"  # K7 sayfalarındaki bütün kalıcı dönemler, kesin tarihleriyle (H1)
H1_ILK_YIL = 2000                 # Transfer verisi 2000'den başlar: daha önce başlayan dönem H1'e girmez


def hoca_donemleri(liste):
    """K7 listesinin kalıcı hoca dönemleri (havuz) HOCA_DONEMLERI satırları olarak. Gece işi H1'i ("{Hoca} döneminde
    {Kulüp}'ün en pahalı 10 transferi") sadece başlangıcı ve bitişi kesin tarihli, 2000'den sonra başlamış, bitmiş
    dönemlerden üretir; tarihi kesin olmayan dönem de saklanır (tarih alanları boş)."""
    return [{"sira": n, "cevap_tipi": "teknik_direktor", "cevap_id": d.get("cevap_id"), "kaynak_isim": d["isim"],
             "deger": None, "ipucu": f"{d['bas']}–{d['bit'] if d['bit'] is not None else ''}",
             "bas_tarih": d["bas_tarih"].isoformat() if d.get("bas_tarih") else None,
             "bit_tarih": d["bit_tarih"].isoformat() if d.get("bit_tarih") else None}
            for n, d in enumerate(liste["havuz"], start=1)]


def h1_uygun(satir):
    return bool(satir["cevap_id"] and satir["bas_tarih"] and satir["bit_tarih"]
                and int(satir["bas_tarih"][:4]) >= H1_ILK_YIL)


def hoca_donemlerini_yaz(liste, satirlar):
    supabase.table("top10_kaynak_listeleri").upsert({
        "kod": HOCA_DONEMLERI, "anahtar": liste["anahtar"], "baslik_degiskeni": liste["baslik"],
        "kaynak_url": liste["url"], "cekim_tarihi": datetime.now(timezone.utc).isoformat(), "satirlar": satirlar,
        "durum": "tamam", "hata": None,
    }, on_conflict="kod,anahtar").execute()


def liste_yaz(liste):
    yaz(f"{liste['kod']} {liste['baslik']} ({liste['url']})")
    for s in liste["satirlar"]:
        ek = s.get("ipucu") or (s.get("deger") if s.get("deger") is not None else "")
        if s.get("mac") is not None:
            ek = f"{ek} ({s['mac']} maç)"
        if s.get("kaynak_notu"):
            ek = f"{ek} [kaynak: {s['kaynak_notu']}]"
        eslesme = "" if s.get("cevap_id") else "  <- eşleşmedi"
        yaz(f"  {s['sira']:>2}. {s['isim']}  {ek}{eslesme}")


def aileleri_oku():
    if "--kod" not in sys.argv:
        return AILE_SIRASI
    try:
        kodlar = [k.strip().upper() for k in sys.argv[sys.argv.index("--kod") + 1].split(",")]
    except IndexError:
        kodlar = []
    if not kodlar or any(k not in AILE_SIRASI for k in kodlar):
        print(f"Kullanım: python kaynakli_listeler.py [--kod {','.join(AILE_SIRASI)}] [--dene]")
        exit(1)
    return [k for k in AILE_SIRASI if k in kodlar]


if __name__ == "__main__":
    dene = "--dene" in sys.argv
    aileler = aileleri_oku()
    son_sezon = son_biten_sezon()
    tanimlar = liste_tanimlari(aileler)
    print(f"Kaynaklı listeler çekiliyor: {', '.join(aileler)} ({len(tanimlar)} liste), son biten sezon "
          f"{sezon_adi(son_sezon)}{' · DENEME: veritabanına yazılmaz' if dene else ''}")

    listeler = []
    for sira, (kod, ayar) in enumerate(tanimlar, start=1):
        liste = listeyi_ayristir(kod, ayar, son_sezon)
        if liste is None:
            print(f"   [{sira}/{len(tanimlar)}] {kod} {ayar['baslik']}: sayfa henüz yok, atlandı")
            continue
        listeler.append(liste)
        durum = liste["hata"] or f"{len(liste['satirlar'])} satır"
        print(f"   [{sira}/{len(tanimlar)}] {kod} {liste['baslik']}: {durum}")

    print("\nWikidata ve veritabanıyla eşleştiriliyor...")
    eklenen, ekleme_hatalari, isimle_eslesen = eslestir(listeler, dene)

    sonuclar = []
    for liste in listeler:
        hata = kontrol(liste)
        sonuclar.append((liste, hata))
        if not dene:
            kayda_yaz(liste, hata)

    # K7 sayfalarının bütün kalıcı dönemleri (H1). K7 listesi hatalı olsa da sayfa okunduysa yazılır: son 10 kontrolü
    # (eşleşmeyen hoca, satır sayısı) dönemleri etkilemez.
    donem_ozeti = []
    for liste in listeler:
        if liste["kod"] != "K7" or not liste["havuz"]:
            continue
        satirlar = hoca_donemleri(liste)
        donem_ozeti.append((liste["baslik"], len(satirlar), sum(1 for s in satirlar if h1_uygun(s))))
        if not dene:
            hoca_donemlerini_yaz(liste, satirlar)

    # Rapor
    yaz(f"Kaynaklı listeler raporu · {date.today():%d.%m.%Y} · son biten sezon {sezon_adi(son_sezon)}"
        + (" · DENEME (veritabanına yazılmadı)" if dene else ""))
    yaz()
    yaz("1. Aile başına sonuç")
    for kod in aileler:
        aile = [h for l, h in sonuclar if l["kod"] == kod]
        yaz(f"  {kod:<4} tamam {sum(1 for h in aile if not h):>3}   hatali {sum(1 for h in aile if h):>3}")
    yaz(f"  Toplam: {sum(1 for _, h in sonuclar if not h)} tamam, {sum(1 for _, h in sonuclar if h)} hatali")
    yaz()
    yaz("2. Hatalı listeler")
    for liste, hata in sonuclar:
        if hata:
            yaz(f"  {liste['kod']} {liste['anahtar']} ({liste['baslik']}): {hata}")
    yaz()
    fiil = "eklenecek" if dene else "eklendi"
    yaz(f"3. Veritabanına {fiil}: {eklenen['oyuncu']} oyuncu, {eklenen['teknik_direktor']} hoca, {eklenen['kulup']} kulüp")
    for h in ekleme_hatalari:
        yaz(f"  !! {h}")
    if isimle_eslesen:
        yaz(f"  Wikidata'da Transfermarkt kimliği yoktu, Transfermarkt'ta isimle bulundu ({len(isimle_eslesen)}; "
            f"yanlışsa bildirin):")
        for e in isimle_eslesen:
            yaz(f"    {e}")
    if donem_ozeti:
        yaz()
        yaz(f"3b. Hoca dönemleri ({HOCA_DONEMLERI}, H1): kulüp, kalıcı dönem, H1'e uygun (kesin tarihli, "
            f"{H1_ILK_YIL}'den sonra başlamış, bitmiş, hocası eşleşmiş)")
        for baslik, toplam, uygun in donem_ozeti:
            yaz(f"  {baslik:<20} {toplam:>3}   {uygun:>3}")
        yaz(f"  Toplam H1'e uygun dönem: {sum(u for _, _, u in donem_ozeti)}")
    yaz()
    yaz("4. Örnek listeler")
    for kod, anahtar in ORNEK_LISTELER:
        adaylar = [l for l, _ in sonuclar if l["kod"] == kod and (anahtar is None or l["anahtar"] == anahtar)]
        if adaylar:
            yaz()
            liste_yaz(max(adaylar, key=lambda l: l["anahtar"]) if anahtar is None else adaylar[0])
    RAPOR.write_text("\n".join(rapor_satirlari) + "\n", encoding="utf-8")
    print(f"\nRapor dosyaya da yazıldı: {RAPOR}")
    if eklenen["oyuncu"] and not dene:
        print("\nYeni oyuncuların bilinirliği için sırayla çalıştırın: python wikipedia.py, python milli_takimlar.py, "
              "python kademeler.py. Yapılmazsa eklenen efsaneler kademesiz kalır ve K4–K6 listeleri haksız yere reddedilir.")
