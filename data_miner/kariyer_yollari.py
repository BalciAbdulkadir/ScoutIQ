"""
FL Kariyer (Mod 6) için oyuncuların kulüp kariyer yolunu transferler tablosundan kurar ve Supabase'e yazar.

Kullanım:
    python kariyer_yollari.py --kulupler        # a) kulüp tablosu (kariyer_kulupleri): sahte kulüpler, altyapı -> ana
                                                #    takım eşlemesi, soru adaylarının kulüplerinin logo ve ülkesi.
                                                #    Transfermarkt API açık olmalı; kaldığı yerden devam eder.
    python kariyer_yollari.py --dene            # b) yolları hesaplar, yazmaz: kariyer_rapor.txt ve CSV'ler
    python kariyer_yollari.py                   # c) yolları hesaplar ve yazar (kariyer_yollari, kariyer_yolu_ozet)
    python kariyer_yollari.py --oyuncu 128223   # tek oyuncunun yolunu adım adım yazdırır (Morata), yazmaz
    python kariyer_yollari.py --kulupler --is 8 # API'ye aynı anda atılan istek sayısı (varsayılan 4)

Önce supabase/migrations/066_kariyer_yollari.sql çalıştırılmış olmalıdır. Sıra: --kulupler, --dene, rapor ve CSV'lerin
kontrolü (gerekirse kariyer_kulup_duzeltme.csv ve tekrar --kulupler), sonra yazma. Yollar her çalıştırmada baştan
hesaplanır (API'ye gitmez); yarıda kalırsa tekrar çalıştırmak yeterli, yazılmış oyuncuların satırları silinip yeniden
yazılır. Transfer dönemlerinden sonra (2 Şubat, 2 Eylül civarı) transferler.py'den sonra elle çalıştırılır.

KULÜPLER (--kulupler)
  - transferler'de geçen her kulüp kariyer_kulupleri'ne yazılır. Transfermarkt'ın kulüp olmayan kayıtları (515 Without
    Club, 123 Retired, 2113 Career break, 75 Unknown ve adı SAHTE_ISIM'e uyanlar) sahte = true.
  - Altyapı / B / II / U takımı (efsaneler.py'deki ALT_TAKIM ve aşağıdaki ekler): ek atılır, kalan ad tek bir A takımın
    adıyla eşleşiyorsa ana_tm_id o olur. Doküman "aynı ülkedeki A takım" diyor; profili çekilmeyen kulüplerin ülkesi
    bilinmediği için bunun yerine eşleşmenin tek olması aranır. Birden fazla A takımla (ve kulupler tablosunda tek
    olmayan) ya da hiçbiriyle eşleşmeyen ekli kulüpler kariyer_ana_takim_aday.csv'ye yazılır.
  - Logo ve ülke sadece soru adaylarının (kademe unlu, bilinen, diger) transferlerinde geçen A takımlar için çözülür. A
    takım kulupler tablosundaysa ad ve logo oradan alınır; ülke 6 ligin kimliğinden (LIG_ULKE) gelir, ligi tanınmayan
    kulüplerin (efsanelerin ligsiz kulüpleri) ülkesi için profil çekilir. Profil: /clubs/{id}/profile, ülke
    league.countryName.
  - kaynak = 'elle' satırlarının isim, ana_tm_id ve sahte alanlarına dokunulmaz; logo ve ülke boşsa doldurulur.
    Elle düzeltmeler kariyer_kulup_duzeltme.csv'den okunur (kolonlar: tm_id, ana_tm_id, sahte, isim, ulke). CSV'de boş
    ana_tm_id "A takım", boş sahte "hayır", boş isim "otomatik ad", boş ulke "değiştirme" demektir.

YOL (her oyuncu)
  1. Transferler tarihe göre sıralanır (aynı tarihte Transfermarkt transfer id'si sırası). Tarihi ya da gittiği kulübü
     olmayan transfer varsa oyuncu tutarsızdır.
  2. İlk transferin çıktığı kulüp ilk parçadır, sonra her transferin gittiği kulüp yeni bir parçadır. Parça bir sonraki
     parçanın başladığı gün biter. Her kulüp ailesine çevrilir (ana_tm_id varsa o).
  3. Sahte kulüp parçaları atılır, art arda aynı ailedeki parçalar tek durak olur.
  4. Durak, oyuncu o dönemde ailenin A takımında en az 1 resmi maça çıktıysa gösterilir. Maç kaynağı (dokümandan farkı):
     oyuncu_sezon_istatistikleri sadece beyaz listedeki turnuvaları tutar (6 lig, Avrupa kupaları, 6 ülkenin kupaları);
     Malmö, Ajax gibi kulüplerin maçları orada yoktur. Bu yüzden önce sezon istatistiğine (durağın sezonlarında A takım
     maçı) bakılır. oyuncu_kulup_istatistikleri (bütün turnuvalar, bütün dönemlerin toplamı) sadece o kulüpteki sezon
     istatistiği toplamı kulüp toplamının yarısından azsa (maçlar çoğunlukla beyaz liste dışında) kullanılır: A takımda
     maçı var ve ilk–son sezonu durağın sezonlarıyla kesişiyorsa durak gösterilir. Yoksa kiralıktan dönüp oynamadan
     giden oyuncunun dönüş durağı, kulübün başka dönemindeki maçlar yüzünden görünürdü.
     Dönemin sezonları efsaneler.py'deki gelis_sezonu / ayrilis_sezonu ile bulunur; başlangıç sezonu bitişten sonraysa
     (aynı gün dönüp giden kiralık dönüşü) durakta maç yoktur.
     İstisna: A takımın kendisine (altyapısına değil) bedelli bir transfer ya da kiralıkla girildiyse maçsız da
     gösterilir.
     Maç verisi yoksa durak, A takımın kendisine internal olmayan bir hareketle girildiyse gösterilir. Maç verisi yok:
     oyuncunun hiç istatistiği yok (onem_verisi_cekim_tarihi boş ve satır yok) ya da durak 2000'den ve oyuncunun ilk
     istatistik sezonundan önce bitiyor ve o kulüpte hiç istatistik satırı yok (efsanelerin eski kulüpleri).
  5. Gösterilmeyen duraklar atılır, art arda aynı aile kaldıysa yine birleşir.
  6. Kiralık: birleşen durağın bütün girişleri (internal hariç) kiralıksa "K". Kiralık + satın alma tek durak, K'siz.
  7. Yıllar: başlangıç, A takımdaki ilk maçın sezonu (durağa giriş yılından önce olamaz; bilinmiyorsa giriş yılı); ilk
     durağın giriş tarihi yoktur, ilk maç sezonundan gelir. Bitiş, sonraki durağa (ya da sahte kulübe) geçiş yılı. Son
     durak süren duraktır (bitiş boş); güncel kulübü (oyuncular.guncel_kulup_tm_id) sahte (emekli) olan ya da son 2
     sezondur maçı olmayan oyuncunun son durağı kapanır (son maç sezonu + 1).

TUTARLILIK (soru adayları; biri tutmazsa sebep 'tutarsiz', kariyer_tutarsiz.csv)
  - oyuncu_kulup_istatistikleri'nde A takımında en az 10 maçı olan her kulüp yolda olmalı.
  - kariyer_gecmisi'ndeki her kulüp yolda olmalı. Dokümandan farkı: sadece mac_sayisi > 0 olanlar (kadroda görünüp hiç
    oynamayan oyuncunun durağı kural gereği gösterilmez).
  - Güncel kulübü biliniyorsa ve sahte değilse son durak o kulüp olmalı.
  - Yoldaki her kulüp kariyer_kulupleri'nde olmalı (kariyer_yollari.kulup_tm_id yabancı anahtar; yoksa --kulupler
    tekrar çalıştırılır). Bu oyuncunun yol satırları yazılmaz, imzası yazılır.
  - İlk durağın yılı belli olmalı ve doğum yılından en az 15 sonra olmalı.

UYGUNLUK (kariyer_yolu_ozet.uygun; uygun değilse sebep, bu öncelikle):
  kademe_disi (kademe unlu/bilinen/diger değil; coalesce(kademe_override, kademe)), yasakli (yasakli_oyuncular),
  transfer_yok, tutarsiz, yasakli_ulke (yolda yasakli_ulkeler'deki bir ülkenin kulübü), ulke_yok (yoldaki bir kulübün
  ülkesi çözülemedi; --kulupler tekrar ya da düzeltme CSV'si), kisa_yol (3'ten az farklı kulüp), uzun_yol (12'den fazla
  durak), uyruk_yok.
  İmza bütün oyuncular için yazılır (uygun olmayanlar ve cevap kademesi dahil). Yol satırları (kariyer_yollari) sadece
  soru kademesindeki oyuncular için yazılır.

Rapor: kariyer_rapor.txt; CSV'ler: kariyer_tutarsiz.csv, kariyer_ana_takim_aday.csv, kariyer_yollar.csv (soru
kademesindeki bütün oyuncuların okunur yolu). Hiçbiri repoya girmez; kariyer_kulup_duzeltme.csv repoya girer.
"""
import csv
import random
import re
import sys
import time
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field
from datetime import date, datetime, timezone
from pathlib import Path

from efsaneler import ALT_TAKIM, ayrilis_sezonu, gelis_sezonu
from logolar import logo_adresi
from main import api_istek_at, supabase, tm_cekilebilir

SAYFA_BOYUTU = 1000  # Supabase tek istekte en fazla 1000 satır döndürür
IN_PARCA = 100  # in_() filtresine tek seferde verilen oyuncu sayısı (UUID'ler adresi uzatır)
YAZMA_PARCA = 500  # Tek istekte yazılan kulüp satırı
VARSAYILAN_IS_SAYISI = 4

KLASOR = Path(__file__).parent
RAPOR = KLASOR / "kariyer_rapor.txt"
TUTARSIZ_CSV = KLASOR / "kariyer_tutarsiz.csv"
ANA_TAKIM_ADAY_CSV = KLASOR / "kariyer_ana_takim_aday.csv"
YOLLAR_CSV = KLASOR / "kariyer_yollar.csv"
DUZELTME_CSV = KLASOR / "kariyer_kulup_duzeltme.csv"

SORU_KADEMELERI = ("unlu", "bilinen", "diger")
MIN_FARKLI_KULUP = 3
MAX_DURAK = 12
TUTARLILIK_MIN_MAC = 10
VERI_ONCESI_SEZON = 2000  # Bu sezondan önce biten ve istatistiği olmayan durak "maç verisi yok" sayılır
KULUP_IST_ORANI = 0.5  # Sezon istatistiği kulübün toplam maçının bu oranından azsa maçlar beyaz liste dışında demektir
MIN_ILK_DURAK_YASI = 15
UNLU_UYARI_ESIGI = 250
EMEKLI_SEZON_ARALIGI = 2  # Son bu kadar sezondur maçı olmayan, güncel kulübü bilinmeyen oyuncunun son durağı kapanır
ORNEK_SAYISI = 20
# Örnek yollarda önce bunlar (doküman "Bitti mi?"): Morata, Messi, Zlatan
ORNEK_TM_IDLERI = ("128223", "28003", "3455")

# Transfermarkt'ın kulüp olmayan kayıtları. Raporun "en sık geçen kulüpler" bölümünden doğrulanır.
SAHTE_IDLER = {515, 123, 2113, 75}
SAHTE_ISIM = re.compile(
    r"without club|retired|career break|unknown|vereinslos|karriereende|\bpause\b", re.IGNORECASE)

# Altyapı takımı adından atılacak ekler. ALT_TAKIM (efsaneler.py) altyapı takımını tanır, bu ifadeler ana takımın adını
# çıkarır. Sondaki "(- 2015)" gibi tarih ekleri önce atılır.
TARIH_EKI = re.compile(r"\s*\([^)]*\)\s*$")
SON_EKLER = re.compile(
    r"\s+(U\d{2}|Under \d{2}|Sub-\d{2}|II|B|C|Yth\.?|Youth|Jgd\.?|Jugend|Juvenil|Juv\.?|Primavera|Reserves?|Res\.?|"
    r"Academy|Amateure?|Next Gen)$",
    re.IGNORECASE,
)
ONEK = re.compile(r"^Jong\s+", re.IGNORECASE)
EK_ALT_TAKIM = re.compile(r"\bJgd\.?$|\bJuv\.?$|\bRes\.?$|\bNext Gen$", re.IGNORECASE)
# Eki atınca ana takımın adı çıkmayan özel adlar
OZEL_ANA_AD = [
    (re.compile(r"^(real madrid )?castilla$", re.IGNORECASE), "Real Madrid"),
    (re.compile(r"^bar(ç|c)a atl(è|e)tic$|^barcelona atl(è|e)tic$", re.IGNORECASE), "Barcelona"),
    (re.compile(r"^bilbao athletic$", re.IGNORECASE), "Athletic Bilbao"),
]

# kulupler'de ülke kolonu yok, sadece lig kimliği var (kariyer_istatistikten_tamamla.py ile aynı yol)
LIG_ULKE = {
    "TR1": "Turkey", "GB1": "England", "ES1": "Spain", "IT1": "Italy", "L1": "Germany", "FR1": "France",
}
LIG_ONEK_ULKE = {"ISR": "Israel"}

SEBEP_SIRASI = ("kademe_disi", "yasakli", "transfer_yok", "tutarsiz", "yasakli_ulke", "ulke_yok", "kisa_yol",
                "uzun_yol", "uyruk_yok")

EKSI_SONSUZ = -10 ** 6
ARTI_SONSUZ = 10 ** 6


# ---------------------------------------------------------------------------------------------------------------------
# Saf yardımcılar (veritabanına gitmez)
# ---------------------------------------------------------------------------------------------------------------------

def tm_int(deger):
    """Transfermarkt kimliğini sayıya çevirir; sayı değilse None (transferler'de kimlikler varchar)."""
    if deger is None:
        return None
    metin = str(deger).strip()
    return int(metin) if metin.isdigit() else None


def ad_sade(isim):
    return " ".join((isim or "").casefold().split())


def ana_takim_adi(isim):
    """Altyapı / B takımıysa ana takımın adı, A takımıysa None. Altyapı takımı olduğu belli ama ana adı
    çıkarılamıyorsa boş metin (eşlenemeyen ekli kulüp olarak rapora gider)."""
    if not isim:
        return None
    temiz = TARIH_EKI.sub("", isim).strip()
    for desen, ad in OZEL_ANA_AD:
        if desen.search(temiz):
            return ad
    if not (ALT_TAKIM.search(temiz) or ALT_TAKIM.search(isim) or EK_ALT_TAKIM.search(temiz)):
        return None
    onceki = None
    while onceki != temiz:
        onceki = temiz
        temiz = ONEK.sub("", SON_EKLER.sub("", temiz)).strip()
    return temiz if temiz and temiz != isim else ""


def sahte_mi(tm_id, isim):
    return tm_id in SAHTE_IDLER or bool(SAHTE_ISIM.search(isim or ""))


def kulupleri_siniflandir(isimler, kulupler_isim):
    """isimler: {tm_id: transferlerdeki ad}; kulupler_isim: {tm_id: kulupler.isim} (6 lig ve efsanelerin A takımları).
    {tm_id: {isim, ana_tm_id, sahte}} ve eşlenemeyen ekli kulüpler [(tm_id, isim, taban ad, aday id'ler)] döndürür."""
    sonuc, tabanlar = {}, {}
    a_takim_adlari = defaultdict(set)
    for tm_id in set(isimler) | set(kulupler_isim):
        ad = isimler.get(tm_id) or kulupler_isim.get(tm_id)
        sahte = sahte_mi(tm_id, ad)
        taban = None if (sahte or tm_id in kulupler_isim) else ana_takim_adi(ad)
        sonuc[tm_id] = {"isim": kulupler_isim.get(tm_id) or ad, "ana_tm_id": None, "sahte": sahte}
        if taban is not None:
            tabanlar[tm_id] = taban
        elif not sahte:
            for a in {ad, kulupler_isim.get(tm_id)}:
                if a:
                    a_takim_adlari[ad_sade(a)].add(tm_id)

    adaylar = []
    for tm_id, taban in tabanlar.items():
        eslesen = a_takim_adlari.get(ad_sade(taban), set()) if taban else set()
        if len(eslesen) > 1:
            kuluptekiler = eslesen & set(kulupler_isim)
            if len(kuluptekiler) == 1:
                eslesen = kuluptekiler
        if len(eslesen) == 1:
            sonuc[tm_id]["ana_tm_id"] = next(iter(eslesen))
        else:
            adaylar.append((tm_id, sonuc[tm_id]["isim"], taban, sorted(eslesen)))
    return sonuc, adaylar


@dataclass
class Parca:
    """Bir harekete (transfer) ile başlayan kesintisiz dönem, ham kulüp kimliğiyle."""
    kulup: int
    isim: str
    bas: date | None          # ilk parçada None (oyuncunun çıktığı kulüp)
    tip: str | None = None
    bedel: int | None = None
    son: date | None = None


@dataclass
class Durak:
    aile: int
    parcalar: list = field(default_factory=list)

    @property
    def bas(self):
        return self.parcalar[0].bas

    @property
    def son(self):
        return self.parcalar[-1].son

    def sezonlar(self):
        """(ilk sezon, son sezon). Başlangıç sezonu bitişten sonraysa durakta oynanmış sezon yoktur."""
        ilk = gelis_sezonu(self.bas) if self.bas else EKSI_SONSUZ
        son = ayrilis_sezonu(self.son) if self.son else ARTI_SONSUZ
        return ilk, son


@dataclass
class OyuncuVerisi:
    transferler: list                     # transferler satırları
    sezon_mac: dict = field(default_factory=dict)    # {(kulup_tm_id, sezon): maç}  (beyaz liste turnuvaları)
    kulup_ist: dict = field(default_factory=dict)    # {kulup_tm_id: (maç, ilk sezon, son sezon)} (bütün turnuvalar)
    veri_var: bool = False                # istatistik çekilmiş mi (yoksa "maç yok" ile "bilinmiyor" ayrılamaz)
    guncel_kulup: int | None = None
    kariyer_kulupleri: set = field(default_factory=set)   # kariyer_gecmisi'nde mac_sayisi > 0 olan kulüpler (tm_id)
    dogum_yili: int | None = None


@dataclass
class YolSonucu:
    duraklar: list = field(default_factory=list)     # [{sira, aile, isim, baslangic, bitis, kiralik, mac}]
    sorunlar: list = field(default_factory=list)     # tutarsızlık nedenleri
    notlar: list = field(default_factory=list)       # rapora sayılan bilgiler (emeklilik kaydı yok vb.)


def _sira_anahtari(t):
    tm = tm_int(t.get("transfermarkt_id"))
    return (t["tarih"], tm if tm is not None else 0, str(t.get("transfermarkt_id")))


def _tarih(deger):
    if not deger:
        return None
    if isinstance(deger, date):
        return deger
    return date.fromisoformat(str(deger)[:10])


def yol_kur(veri, kulupler, bugun, gunluk=None):
    """Oyuncunun gösterilecek yolunu kurar. kulupler: {tm_id: {isim, ana_tm_id, sahte, ulke}}.
    gunluk(metin) verilirse adımlar yazdırılır (--oyuncu)."""
    yaz = gunluk or (lambda _m: None)
    sonuc = YolSonucu()

    def bilgi(tm_id):
        return kulupler.get(tm_id) or {}

    def aile(tm_id):
        return bilgi(tm_id).get("ana_tm_id") or tm_id

    def ad(tm_id, yedek=None):
        return bilgi(tm_id).get("isim") or yedek or str(tm_id)

    transferler = []
    for t in veri.transferler:
        if not t.get("tarih"):
            sonuc.sorunlar.append("tarihsiz transfer")
            continue
        if tm_int(t.get("yeni_kulup_tm_id")) is None:
            sonuc.sorunlar.append("gittiği kulübü olmayan transfer")
            continue
        transferler.append(t)
    transferler.sort(key=_sira_anahtari)
    if not transferler:
        return sonuc

    # 1) Parçalar
    parcalar = []
    ilk = transferler[0]
    eski = tm_int(ilk.get("eski_kulup_tm_id"))
    if eski is not None:
        parcalar.append(Parca(eski, ad(eski, ilk.get("eski_kulup_isim")), None))
    for t in transferler:
        yeni = tm_int(t["yeni_kulup_tm_id"])
        parcalar.append(Parca(yeni, ad(yeni, t.get("yeni_kulup_isim")), _tarih(t["tarih"]), t.get("tip"),
                              t.get("bedel")))
    for onceki, sonraki in zip(parcalar, parcalar[1:]):
        onceki.son = sonraki.bas

    yaz("Parçalar (ham kulüp, giriş tarihi, hareket tipi, bedel):")
    for p in parcalar:
        etiket = " [sahte]" if bilgi(p.kulup).get("sahte") else (
            f" [altyapı -> {ad(aile(p.kulup))}]" if aile(p.kulup) != p.kulup else "")
        yaz(f"   {p.isim} ({p.kulup}){etiket}: {p.bas or '?'} – {p.son or '…'}, {p.tip or '-'}, {p.bedel or '-'}")

    son_parca_sahte = bool(bilgi(parcalar[-1].kulup).get("sahte"))

    # 2) Sahte kulüpler atılır, art arda aynı aile birleşir
    def birlestir(duraklar):
        birlesik = []
        for d in duraklar:
            if birlesik and birlesik[-1].aile == d.aile:
                birlesik[-1].parcalar.extend(d.parcalar)
            else:
                birlesik.append(Durak(d.aile, list(d.parcalar)))
        return birlesik

    duraklar = birlestir([Durak(aile(p.kulup), [p]) for p in parcalar if not bilgi(p.kulup).get("sahte")])

    # 3) Görünürlük
    def sezon_maci(aile_id, ilk_s, son_s):
        return sum(m for (k, s), m in veri.sezon_mac.items() if k == aile_id and ilk_s <= s <= son_s)

    sezon_toplam = Counter()
    for (k, _s), m in veri.sezon_mac.items():
        sezon_toplam[k] += m
    ilk_veri_sezonu = min([s for (_k, s) in veri.sezon_mac] + [v[1] for v in veri.kulup_ist.values()
                                                                if v[1] is not None], default=ARTI_SONSUZ)

    def gorunur_mu(d):
        ilk_s, son_s = d.sezonlar()
        bos = ilk_s > son_s or (d.bas is not None and d.son is not None and d.son <= d.bas)
        kist = veri.kulup_ist.get(d.aile)
        if not bos:
            mac = sezon_maci(d.aile, ilk_s, son_s)
            if mac > 0:
                return True, f"sezon istatistiği {mac} maç"
            # Kulüp istatistiği bütün dönemleri toplar: sadece kulübün maçları çoğunlukla beyaz liste dışındaysa
            # (Malmö, Ajax gibi) ona bakılır. Yoksa sezon istatistiğinin "bu dönemde 0 maç"ı geçerlidir.
            if kist and kist[0] > 0 and sezon_toplam[d.aile] < KULUP_IST_ORANI * kist[0]:
                k_ilk, k_son = kist[1], kist[2]
                if k_ilk is None or k_son is None or (k_ilk <= son_s and k_son >= ilk_s):
                    return True, f"kulüp istatistiği {kist[0]} maç ({k_ilk}–{k_son})"
        for p in d.parcalar:
            if p.kulup == d.aile and p.tip in ("transfer", "loan") and (p.bedel or 0) > 0:
                return True, f"bedelli giriş ({p.bedel})"
        # Maç verisi yok: oyuncunun hiç istatistiği yok ya da durak istatistiklerden (ve 2000'den) önce bitiyor ve bu
        # kulüpte hiç satırı yok (efsanelerin eski kulüpleri)
        veri_yok = not veri.veri_var or (
            son_s < VERI_ONCESI_SEZON and son_s < ilk_veri_sezonu and not kist and not sezon_toplam[d.aile])
        if veri_yok and not bos:
            if any(p.kulup == d.aile and p.tip != "internal" for p in d.parcalar):
                return True, "maç verisi yok, A takıma giriş"
        return False, "A takımda bu dönemde maç yok" if not bos else "süresiz dönem"

    yaz("Duraklar (sahte atıldı, aynı aile birleşti):")
    gorunen = []
    for d in duraklar:
        evet, neden = gorunur_mu(d)
        yaz(f"   {'+' if evet else '-'} {ad(d.aile)} {d.bas or '?'} – {d.son or '…'}: {neden}")
        if evet:
            gorunen.append(d)
    duraklar = birlestir(gorunen)

    # 4) Yıllar, kiralık, maç
    ailede_durak = Counter(d.aile for d in duraklar)
    for sira, d in enumerate(duraklar, start=1):
        ilk_s, son_s = d.sezonlar()
        oynanan = sorted(s for (k, s), m in veri.sezon_mac.items() if k == d.aile and ilk_s <= s <= son_s and m > 0)
        kist = veri.kulup_ist.get(d.aile)
        ilk_mac = oynanan[0] if oynanan else None
        if ilk_mac is None and kist and kist[1] is not None and ilk_s <= kist[1] <= son_s:
            ilk_mac = kist[1]
        if d.bas is None:
            baslangic = ilk_mac
        else:
            baslangic = max(d.bas.year, ilk_mac) if ilk_mac is not None else d.bas.year
        bitis = d.son.year if d.son else None
        if baslangic is not None and bitis is not None and baslangic > bitis:
            baslangic = bitis
        girisler = [p.tip for p in d.parcalar if p.tip not in (None, "internal")]
        kiralik = bool(girisler) and all(t == "loan" for t in girisler)
        mac = sezon_maci(d.aile, ilk_s, son_s) or None
        if mac is None and kist and ailede_durak[d.aile] == 1:
            mac = kist[0] or None
        sonuc.duraklar.append({"sira": sira, "aile": d.aile, "isim": ad(d.aile), "baslangic": baslangic,
                               "bitis": bitis, "kiralik": kiralik, "mac": mac})

    # 5) Son durak: süren durak mı?
    if sonuc.duraklar and sonuc.duraklar[-1]["bitis"] is None and not son_parca_sahte:
        son = sonuc.duraklar[-1]
        kist = veri.kulup_ist.get(son["aile"])
        son_mac_sezonu = kist[2] if kist else None
        guncel = veri.guncel_kulup
        kapanis = False
        if guncel is not None:
            if bilgi(guncel).get("sahte"):
                kapanis = True
            elif aile(guncel) != son["aile"]:
                sonuc.sorunlar.append(f"güncel kulüp yolda yok: {ad(aile(guncel))} ({guncel})")
        elif son_mac_sezonu is not None:
            simdiki_sezon = gelis_sezonu(bugun)
            if son_mac_sezonu < simdiki_sezon - EMEKLI_SEZON_ARALIGI:
                kapanis = True
                sonuc.notlar.append("emeklilik_kaydi_yok")
        if kapanis:
            if son_mac_sezonu is not None:
                son["bitis"] = max(son_mac_sezonu + 1, son["baslangic"] or 0)
            else:
                sonuc.notlar.append("bitis_yili_bilinmiyor")
            yaz(f"Son durak kapandı (güncel kulüp {guncel}, son maç sezonu {son_mac_sezonu}): bitiş {son['bitis']}")

    # 6) Tutarlılık
    yoldakiler = {d["aile"] for d in sonuc.duraklar}
    for kulup_tm_id, (mac, _ilk, _son) in veri.kulup_ist.items():
        b = bilgi(kulup_tm_id)
        if b.get("sahte") or b.get("ana_tm_id"):
            continue
        if mac >= TUTARLILIK_MIN_MAC and kulup_tm_id not in yoldakiler:
            sonuc.sorunlar.append(f"istatistikte {TUTARLILIK_MIN_MAC}+ maç, yolda yok: {ad(kulup_tm_id)} "
                                  f"({kulup_tm_id}, {mac} maç)")
    for kulup_tm_id in sorted(veri.kariyer_kulupleri):
        if aile(kulup_tm_id) not in yoldakiler:
            sonuc.sorunlar.append(f"kariyer_gecmisi'nde var, yolda yok: {ad(kulup_tm_id)} ({kulup_tm_id})")
    if sonuc.duraklar:
        ilk_yil = sonuc.duraklar[0]["baslangic"]
        if ilk_yil is None:
            sonuc.sorunlar.append("ilk durağın yılı bilinmiyor")
        elif veri.dogum_yili and ilk_yil < veri.dogum_yili + MIN_ILK_DURAK_YASI:
            sonuc.sorunlar.append(f"ilk durak doğumdan {MIN_ILK_DURAK_YASI} yıl önce: {ilk_yil}, "
                                  f"doğum {veri.dogum_yili}")

    # Zincir kopukluğu (sadece rapor): bir transferin çıktığı kulüp, öncekinin gittiği kulüp değil
    for onceki, sonraki in zip(transferler, transferler[1:]):
        a, b = tm_int(onceki.get("yeni_kulup_tm_id")), tm_int(sonraki.get("eski_kulup_tm_id"))
        if a is not None and b is not None and aile(a) != aile(b) \
                and not bilgi(a).get("sahte") and not bilgi(b).get("sahte"):
            sonuc.notlar.append("zincir_kopuk")
            break

    yaz("Yol:")
    for d in sonuc.duraklar:
        yaz(f"   {d['sira']}. {yol_duragi_yazisi(d)}" + (f"  [{d['mac']} maç]" if d["mac"] else ""))
    for s in sonuc.sorunlar:
        yaz(f"   !! {s}")
    return sonuc


def sorun_turu(sorun):
    return sorun.split(":")[0]


def yol_duragi_yazisi(d):
    yillar = f"{d['baslangic'] or '?'}–{d['bitis']}" if d["bitis"] is not None else f"{d['baslangic'] or '?'} –"
    return f"{d['isim']}{' (K)' if d['kiralik'] else ''} {yillar}"


def yol_yazisi(duraklar):
    return " · ".join(yol_duragi_yazisi(d) for d in duraklar)


def imza(duraklar):
    return ">".join(str(d["aile"]) for d in duraklar) or None


def uygunluk(oyuncu, sonuc, transfer_var, kulupler, yasakli_oyuncular, yasakli_ulkeler):
    """(uygun, sebep). Sebepler SEBEP_SIRASI önceliğiyle."""
    kademe = oyuncu.get("kademe_override") or oyuncu.get("kademe")
    duraklar = sonuc.duraklar
    ulkeler = [(kulupler.get(d["aile"]) or {}).get("ulke") for d in duraklar]
    kosullar = {
        "kademe_disi": kademe not in SORU_KADEMELERI,
        "yasakli": oyuncu["id"] in yasakli_oyuncular,
        "transfer_yok": not transfer_var,
        "tutarsiz": bool(sonuc.sorunlar),
        "yasakli_ulke": any(u in yasakli_ulkeler for u in ulkeler if u),
        "ulke_yok": any(u is None for u in ulkeler),
        "kisa_yol": len({d["aile"] for d in duraklar}) < MIN_FARKLI_KULUP,
        "uzun_yol": len(duraklar) > MAX_DURAK,
        "uyruk_yok": not (oyuncu.get("uyruk") or "").strip(),
    }
    for sebep in SEBEP_SIRASI:
        if kosullar[sebep]:
            return False, sebep
    return True, None


# ---------------------------------------------------------------------------------------------------------------------
# Veritabanı
# ---------------------------------------------------------------------------------------------------------------------

def tekrar_dene(is_yap, aciklama):
    """Bağlantı anlık koparsa 5 kez dener, yine olmazsa hatayı yükseltir."""
    for deneme in range(1, 6):
        try:
            return is_yap()
        except Exception as e:
            if deneme == 5:
                raise
            print(f"Bağlantı hatası ({aciklama}: {e}). Tekrar deneniyor... ({deneme}/5)")
            time.sleep(3)


def sayfa_sayfa_oku(sorgu_kur, aciklama):
    """sorgu_kur(bas, son) bir Supabase sorgusu döndürür; bütün sayfalar okunur. Sıralama tekil olmalıdır."""
    satirlar = []
    bas = 0
    while True:
        sayfa = tekrar_dene(lambda: sorgu_kur(bas, bas + SAYFA_BOYUTU - 1).execute().data, aciklama)
        satirlar.extend(sayfa)
        if len(sayfa) < SAYFA_BOYUTU:
            return satirlar
        bas += SAYFA_BOYUTU


def parca_parca(liste, boyut=IN_PARCA):
    for i in range(0, len(liste), boyut):
        yield liste[i:i + boyut]


def oyunculari_oku(tm_id=None):
    kolonlar = ("id, isim, transfermarkt_id, uyruk, dogum_tarihi, kademe, kademe_override, guncel_kulup_tm_id, "
                "onem_verisi_cekim_tarihi")
    if tm_id is not None:
        return tekrar_dene(lambda: supabase.table("oyuncular").select(kolonlar).eq("transfermarkt_id", tm_id)
                           .execute().data, "oyuncular")
    return sayfa_sayfa_oku(lambda bas, son: supabase.table("oyuncular").select(kolonlar).order("id")
                           .range(bas, son), "oyuncular")


def soru_kademesinde(oyuncu):
    return (oyuncu.get("kademe_override") or oyuncu.get("kademe")) in SORU_KADEMELERI


def kulupler_tablosunu_oku():
    """kulupler: {tm_id: satır} (A takımlar) ve {uuid: tm_id}."""
    satirlar = sayfa_sayfa_oku(lambda bas, son: supabase.table("kulupler")
                               .select("id, isim, lig, logo_url, transfermarkt_id").order("id").range(bas, son),
                               "kulupler")
    tm, uuid = {}, {}
    for k in satirlar:
        t = tm_int(k["transfermarkt_id"])
        if t is not None:
            tm[t] = k
            uuid[k["id"]] = t
    return tm, uuid


def kariyer_kuluplerini_oku():
    satirlar = sayfa_sayfa_oku(lambda bas, son: supabase.table("kariyer_kulupleri")
                               .select("tm_id, isim, logo_url, ulke, ana_tm_id, sahte, kaynak, guncelleme")
                               .order("tm_id").range(bas, son), "kariyer_kulupleri")
    return {k["tm_id"]: k for k in satirlar}


def yasaklilari_oku():
    oyuncular = {r["oyuncu_id"] for r in sayfa_sayfa_oku(
        lambda bas, son: supabase.table("yasakli_oyuncular").select("oyuncu_id").order("oyuncu_id").range(bas, son),
        "yasakli_oyuncular")}
    ulkeler = {r["ulke"] for r in tekrar_dene(
        lambda: supabase.table("yasakli_ulkeler").select("ulke").execute().data, "yasakli_ulkeler")}
    return oyuncular, ulkeler


def transferleri_oku(oyuncu_idleri):
    return sayfa_sayfa_oku(lambda bas, son: supabase.table("transferler")
                           .select("transfermarkt_id, oyuncu_id, eski_kulup_tm_id, eski_kulup_isim, yeni_kulup_tm_id, "
                                   "yeni_kulup_isim, tarih, tip, bedel")
                           .in_("oyuncu_id", oyuncu_idleri).order("id").range(bas, son), "transferler")


def oyuncu_verilerini_oku(oyuncular, kulup_uuid_tm):
    """{oyuncu_id: OyuncuVerisi} (oyuncular en fazla IN_PARCA). Sadece transferi olanların istatistiği okunur."""
    idler = [o["id"] for o in oyuncular]
    veriler = {o["id"]: OyuncuVerisi([]) for o in oyuncular}
    for t in transferleri_oku(idler):
        veriler[t["oyuncu_id"]].transferler.append(t)
    transferli = [i for i in idler if veriler[i].transferler]
    if not transferli:
        return veriler

    for s in sayfa_sayfa_oku(lambda bas, son: supabase.table("oyuncu_sezon_istatistikleri")
                             .select("oyuncu_id, sezon, kulup_tm_id, turnuva_id, mac").in_("oyuncu_id", transferli)
                             .gt("mac", 0).order("oyuncu_id").order("sezon").order("kulup_tm_id").order("turnuva_id")
                             .range(bas, son), "oyuncu_sezon_istatistikleri"):
        v = veriler[s["oyuncu_id"]]
        anahtar = (int(s["kulup_tm_id"]), int(s["sezon"]))
        v.sezon_mac[anahtar] = v.sezon_mac.get(anahtar, 0) + s["mac"]
        v.veri_var = True
    for k in sayfa_sayfa_oku(lambda bas, son: supabase.table("oyuncu_kulup_istatistikleri")
                             .select("oyuncu_id, kulup_tm_id, mac, ilk_sezon, son_sezon").in_("oyuncu_id", transferli)
                             .order("oyuncu_id").order("kulup_tm_id").range(bas, son), "oyuncu_kulup_istatistikleri"):
        kulup = tm_int(k["kulup_tm_id"])
        if kulup is not None:
            veriler[k["oyuncu_id"]].kulup_ist[kulup] = (k["mac"] or 0, k["ilk_sezon"], k["son_sezon"])
            veriler[k["oyuncu_id"]].veri_var = True

    adaylar = [o["id"] for o in oyuncular if o["id"] in transferli and soru_kademesinde(o)]
    if adaylar:
        for r in sayfa_sayfa_oku(lambda bas, son: supabase.table("kariyer_gecmisi")
                                 .select("oyuncu_id, kulup_id, mac_sayisi").in_("oyuncu_id", adaylar)
                                 .order("id").range(bas, son), "kariyer_gecmisi"):
            tm = kulup_uuid_tm.get(r["kulup_id"])
            if tm is not None and (r["mac_sayisi"] or 0) > 0:
                veriler[r["oyuncu_id"]].kariyer_kulupleri.add(tm)

    for o in oyuncular:
        v = veriler[o["id"]]
        v.veri_var = v.veri_var or bool(o.get("onem_verisi_cekim_tarihi"))
        v.guncel_kulup = tm_int(o.get("guncel_kulup_tm_id"))
        v.dogum_yili = _tarih(o["dogum_tarihi"]).year if o.get("dogum_tarihi") else None
    return veriler


# ---------------------------------------------------------------------------------------------------------------------
# a) Kulüpler
# ---------------------------------------------------------------------------------------------------------------------

def duzeltmeleri_oku():
    """kariyer_kulup_duzeltme.csv: {tm_id: {ana_tm_id, sahte, isim, ulke}}."""
    if not DUZELTME_CSV.exists():
        return {}
    duzeltmeler = {}
    with DUZELTME_CSV.open(encoding="utf-8-sig", newline="") as f:
        for satir_no, r in enumerate(csv.DictReader(f), start=2):
            tm = tm_int(r.get("tm_id"))
            if tm is None:
                if any((v or "").strip() for v in r.values()):
                    print(f"!! {DUZELTME_CSV.name} satır {satir_no}: tm_id sayı değil, atlandı.")
                continue
            ana = (r.get("ana_tm_id") or "").strip()
            if ana and tm_int(ana) is None:
                print(f"!! {DUZELTME_CSV.name} satır {satir_no}: ana_tm_id sayı değil, atlandı.")
                continue
            duzeltmeler[tm] = {
                "ana_tm_id": tm_int(ana),
                "sahte": (r.get("sahte") or "").strip().casefold() in ("true", "1", "evet", "e", "yes"),
                "isim": (r.get("isim") or "").strip() or None,
                "ulke": (r.get("ulke") or "").strip() or None,
            }
    return duzeltmeler


def aday_csv_yaz(adaylar):
    with ANA_TAKIM_ADAY_CSV.open("w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f)
        w.writerow(["tm_id", "isim", "taban_ad", "eslesen_a_takimlar"])
        for tm_id, isim, taban, eslesen in sorted(adaylar, key=lambda a: a[1]):
            w.writerow([tm_id, isim, taban, " ".join(map(str, eslesen))])


def kulup_profili_getir(tm_id):
    profil = api_istek_at(f"/clubs/{tm_id}/profile")
    time.sleep(0.3)  # Rate limit'e takılmamak için nefes aldırıyoruz
    return tm_id, profil


def lig_ulkesi(lig):
    lig = (lig or "").upper()
    if lig in LIG_ULKE:
        return LIG_ULKE[lig]
    for onek, ulke in LIG_ONEK_ULKE.items():
        if lig.startswith(onek):
            return ulke
    return None


def kulupleri_kur(is_sayisi):
    print("transferler okunuyor (bütün oyuncular, uzun sürebilir)...")
    transferler = sayfa_sayfa_oku(lambda bas, son: supabase.table("transferler")
                                  .select("oyuncu_id, eski_kulup_tm_id, eski_kulup_isim, yeni_kulup_tm_id, "
                                          "yeni_kulup_isim").order("id").range(bas, son), "transferler")
    ad_sayaci = defaultdict(Counter)
    oyuncu_kulupleri = defaultdict(set)
    for t in transferler:
        for kol in ("eski", "yeni"):
            tm = tm_int(t[f"{kol}_kulup_tm_id"])
            if tm is not None:
                ad_sayaci[tm][t[f"{kol}_kulup_isim"] or str(tm)] += 1
                oyuncu_kulupleri[t["oyuncu_id"]].add(tm)
    isimler = {tm: sayac.most_common(1)[0][0] for tm, sayac in ad_sayaci.items()}

    print("kulupler, kariyer_kulupleri ve oyuncular okunuyor...")
    kulupler_tm, _ = kulupler_tablosunu_oku()
    mevcut = kariyer_kuluplerini_oku()
    duzeltmeler = duzeltmeleri_oku()

    siniflar, adaylar = kulupleri_siniflandir(isimler, {tm: k["isim"] for tm, k in kulupler_tm.items()})
    elle = {tm for tm, k in mevcut.items() if k["kaynak"] == "elle"} | set(duzeltmeler)
    adaylar = [a for a in adaylar if a[0] not in elle]

    otomatik = [{"tm_id": tm, "isim": s["isim"], "ana_tm_id": s["ana_tm_id"], "sahte": s["sahte"],
                 "kaynak": "otomatik"} for tm, s in siniflar.items() if tm not in elle]
    elle_satirlar = []
    for tm, d in duzeltmeler.items():
        satir = {"tm_id": tm, "isim": d["isim"] or (siniflar.get(tm) or {}).get("isim") or
                 (mevcut.get(tm) or {}).get("isim") or str(tm),
                 "ana_tm_id": d["ana_tm_id"], "sahte": d["sahte"], "kaynak": "elle"}
        if d["ulke"]:
            satir["ulke"] = d["ulke"]
        elle_satirlar.append(satir)

    print(f"{len(otomatik)} kulüp (otomatik) ve {len(elle_satirlar)} elle düzeltme yazılıyor...")
    for parca in parca_parca(otomatik, YAZMA_PARCA):
        tekrar_dene(lambda: supabase.table("kariyer_kulupleri").upsert(parca, on_conflict="tm_id").execute(),
                    "kariyer_kulupleri")
    for satir in elle_satirlar:  # kolonları farklı olabilir (ulke), tek tek
        tekrar_dene(lambda: supabase.table("kariyer_kulupleri").upsert(satir, on_conflict="tm_id").execute(),
                    "kariyer_kulupleri elle")
    aday_csv_yaz(adaylar)

    # Logo ve ülke: soru adaylarının transferlerindeki A takımlar
    tablo = kariyer_kuluplerini_oku()
    adaylar_o = [o for o in oyunculari_oku() if soru_kademesinde(o) and tm_cekilebilir(o)]

    def aile(tm):
        return (tablo.get(tm) or {}).get("ana_tm_id") or tm

    gereken = set()
    for o in adaylar_o:
        for tm in oyuncu_kulupleri.get(o["id"], ()):
            a = aile(tm)
            if a in tablo and not tablo[a]["sahte"] and tablo[a]["guncelleme"] is None:
                gereken.add(a)

    simdi = datetime.now(timezone.utc).isoformat()
    api_gereken = []
    tablodan = 0
    for tm in sorted(gereken):
        k = kulupler_tm.get(tm)
        ulke = tablo[tm]["ulke"] or (lig_ulkesi(k["lig"]) if k else None)
        if k and ulke:
            guncelle = {"guncelleme": simdi, "ulke": ulke}
            if not tablo[tm]["logo_url"] and k.get("logo_url"):
                guncelle["logo_url"] = k["logo_url"]
            tekrar_dene(lambda: supabase.table("kariyer_kulupleri").update(guncelle).eq("tm_id", tm).execute(),
                        "kariyer_kulupleri")
            tablodan += 1
        else:
            api_gereken.append(tm)

    print(f"Logo ve ülke: {len(gereken)} A takım; {tablodan} kulupler tablosundan, {len(api_gereken)} profil çekilecek "
          f"(aynı anda {is_sayisi} istek).")
    hata = 0
    ulkesiz = []
    havuz = ThreadPoolExecutor(max_workers=is_sayisi)
    try:
        for sira, (tm, profil) in enumerate(havuz.map(kulup_profili_getir, api_gereken), start=1):
            if profil is None:
                print(f"!! [{sira}/{len(api_gereken)}] {tablo[tm]['isim']} ({tm}): profil alınamadı.")
                hata += 1
                continue
            ulke = tablo[tm]["ulke"] or ((profil.get("league") or {}).get("countryName") or None)
            k = kulupler_tm.get(tm)
            logo = tablo[tm]["logo_url"] or (k or {}).get("logo_url") or logo_adresi(profil)
            guncelle = {"guncelleme": simdi, "ulke": ulke, "logo_url": logo}
            tekrar_dene(lambda: supabase.table("kariyer_kulupleri").update(guncelle).eq("tm_id", tm).execute(),
                        "kariyer_kulupleri")
            if not ulke:
                ulkesiz.append(tm)
            if sira % 100 == 0:
                print(f">> {sira}/{len(api_gereken)} profil")
    except KeyboardInterrupt:
        havuz.shutdown(wait=False, cancel_futures=True)
        print("\nDurduruldu. Tekrar çalıştırınca kalan kulüpler çekilir.")
        exit(1)
    havuz.shutdown()

    sahte = sorted((tm for tm, s in siniflar.items() if s["sahte"]), key=lambda t: -sum(ad_sayaci[t].values()))
    print(f"\nKulüp: {len(siniflar)}, altyapı/B eşlenen: {sum(1 for s in siniflar.values() if s['ana_tm_id'])}, "
          f"eşlenemeyen ekli kulüp: {len(adaylar)} ({ANA_TAKIM_ADAY_CSV.name}), sahte: {len(sahte)}")
    print("Sahte kulüpler (en sık 15): " + ", ".join(f"{isimler.get(t, t)} ({t})" for t in sahte[:15]))
    if ulkesiz:
        print(f"Ülkesi bulunamayan {len(ulkesiz)} kulüp (düzeltme CSV'sine ulke yazılabilir): "
              + ", ".join(f"{tablo[t]['isim']} ({t})" for t in ulkesiz[:30]))
    if hata:
        print(f"{hata} profil alınamadı; tekrar çalıştırınca sadece eksikler çekilir.")
    print("Sıradaki: python kariyer_yollari.py --dene")


# ---------------------------------------------------------------------------------------------------------------------
# b/c) Yollar
# ---------------------------------------------------------------------------------------------------------------------

def tek_oyuncu(tm_id):
    oyuncular = oyunculari_oku(tm_id)
    if not oyuncular:
        print(f"transfermarkt_id {tm_id} olan oyuncu yok.")
        exit(1)
    oyuncu = oyuncular[0]
    _, kulup_uuid_tm = kulupler_tablosunu_oku()
    kulupler = kariyer_kuluplerini_oku()
    yasakli_o, yasakli_u = yasaklilari_oku()
    veri = oyuncu_verilerini_oku([oyuncu], kulup_uuid_tm)[oyuncu["id"]]
    if not kulupler:
        # 066'dan sonra --kulupler çalışmadıysa sınıflandırma sadece bu oyuncunun transferlerinden yapılır
        print("!! kariyer_kulupleri boş: altyapı eşlemesi sadece bu oyuncunun transferlerinden yapılıyor.")
        kulupler_tm, _ = kulupler_tablosunu_oku()
        isimler = {}
        for t in veri.transferler:
            for kol in ("eski", "yeni"):
                tm = tm_int(t[f"{kol}_kulup_tm_id"])
                if tm is not None:
                    isimler[tm] = t[f"{kol}_kulup_isim"] or str(tm)
        kulupler, _ = kulupleri_siniflandir(isimler, {tm: k["isim"] for tm, k in kulupler_tm.items()})
    kademe = oyuncu.get("kademe_override") or oyuncu.get("kademe")
    print(f"{oyuncu['isim']} (tm {oyuncu['transfermarkt_id']}, kademe {kademe}, uyruk {oyuncu.get('uyruk')}, "
          f"doğum {veri.dogum_yili}, güncel kulüp {veri.guncel_kulup}, istatistik {'var' if veri.veri_var else 'yok'})")
    sonuc = yol_kur(veri, kulupler, date.today(), gunluk=print)
    uygun, sebep = uygunluk(oyuncu, sonuc, bool(veri.transferler), kulupler, yasakli_o, yasakli_u)
    print(f"İmza: {imza(sonuc.duraklar)}")
    print(f"Uygun: {'evet' if uygun else 'hayır (' + sebep + ')'}")
    if sonuc.notlar:
        print(f"Notlar: {', '.join(sonuc.notlar)}")


def yollari_hesapla(yaz):
    bugun = date.today()
    print("oyuncular, kulüpler ve yasaklılar okunuyor...")
    oyuncular = [o for o in oyunculari_oku() if tm_cekilebilir(o)]
    _, kulup_uuid_tm = kulupler_tablosunu_oku()
    kulupler = kariyer_kuluplerini_oku()
    if not kulupler:
        print("Hata: kariyer_kulupleri boş. Önce: python kariyer_yollari.py --kulupler")
        exit(1)
    yasakli_o, yasakli_u = yasaklilari_oku()

    sonuclar = {}       # soru kademesindeki oyuncular: id -> (oyuncu, sonuc, uygun, sebep)
    imzalar = {}        # bütün oyuncular: id -> imza
    kulup_sayaci = Counter()
    notlar = Counter()
    toplam = len(oyuncular)
    baslangic = time.time()
    print(f"{toplam} oyuncunun yolu hesaplanıyor ({'yazılıyor' if yaz else 'sadece rapor'})...")
    try:
        for parca_no, parca in enumerate(parca_parca(oyuncular), start=1):
            veriler = oyuncu_verilerini_oku(parca, kulup_uuid_tm)
            ozetler, yollar = [], []
            for o in parca:
                veri = veriler[o["id"]]
                aday = soru_kademesinde(o)
                if not veri.transferler and not aday:
                    continue
                for t in veri.transferler:
                    for kol in ("eski", "yeni"):
                        tm = tm_int(t[f"{kol}_kulup_tm_id"])
                        if tm is not None:
                            kulup_sayaci[tm] += 1
                sonuc = yol_kur(veri, kulupler, bugun)
                tabloda_yok = sorted({d["aile"] for d in sonuc.duraklar if d["aile"] not in kulupler})
                if tabloda_yok:
                    # kariyer_yollari.kulup_tm_id yabancı anahtardır: yol satırı yazılamaz (--kulupler tekrar)
                    sonuc.sorunlar.append("kulüp kariyer_kulupleri'nde yok: " + ", ".join(map(str, tabloda_yok)))
                uygun, sebep = uygunluk(o, sonuc, bool(veri.transferler), kulupler, yasakli_o, yasakli_u)
                im = imza(sonuc.duraklar)
                imzalar[o["id"]] = im
                notlar.update(set(sonuc.notlar))
                ozetler.append({"oyuncu_id": o["id"], "imza": im, "durak_sayisi": len(sonuc.duraklar),
                                "farkli_kulup": len({d["aile"] for d in sonuc.duraklar}), "uygun": uygun,
                                "sebep": sebep})
                if aday:
                    sonuclar[o["id"]] = (o, sonuc, uygun, sebep)
                if aday and not tabloda_yok:
                    yollar.extend({"oyuncu_id": o["id"], "sira": d["sira"], "kulup_tm_id": d["aile"],
                                   "baslangic_yili": d["baslangic"], "bitis_yili": d["bitis"],
                                   "kiralik": d["kiralik"], "mac": min(d["mac"], 32767) if d["mac"] else None}
                                  for d in sonuc.duraklar)
            if yaz:
                tekrar_dene(lambda: supabase.rpc("kariyer_yolu_yaz", {
                    "p_oyuncu_idleri": [o["id"] for o in parca], "p_ozetler": ozetler, "p_yollar": yollar,
                }).execute(), "kariyer_yolu_yaz")
            if parca_no % 20 == 0:
                bitti = min(parca_no * IN_PARCA, toplam)
                kalan_dk = (time.time() - baslangic) / bitti * (toplam - bitti) / 60
                print(f">> {bitti}/{toplam} oyuncu (kalan ~{kalan_dk:.0f} dk)")
    except KeyboardInterrupt:
        print("\nDurduruldu. Tekrar çalıştırınca bütün yollar baştan hesaplanır (yazılmış olanlar yeniden yazılır).")
        exit(1)

    isimler = {o["id"]: (o["isim"], o.get("kademe_override") or o.get("kademe") or "-") for o in oyuncular}
    rapor_yaz(sonuclar, imzalar, isimler, kulupler, kulup_sayaci, notlar, yaz)


def rapor_yaz(sonuclar, imzalar, isim_kademe, kulupler, kulup_sayaci, notlar, yazildi):
    def kademe(o):
        return o.get("kademe_override") or o.get("kademe")

    satirlar = []
    uygun_sayisi = Counter(kademe(o) for o, _s, u, _e in sonuclar.values() if u)
    if uygun_sayisi["unlu"] < UNLU_UYARI_ESIGI:
        satirlar += [f"!! UYARI: uygun ünlü oyuncu {uygun_sayisi['unlu']} (< {UNLU_UYARI_ESIGI}). Kolay mod her gün 5 "
                     f"ünlü kullanır, tekrar sıklaşır: celal'a sorulmalı.", ""]
    satirlar += [f"Kariyer yolu raporu ({date.today().isoformat()}, {'YAZILDI' if yazildi else 'sadece rapor'})",
                 f"İmzası hesaplanan oyuncu: {len(imzalar)}, imzası boş: {sum(1 for i in imzalar.values() if not i)}",
                 ""]

    satirlar.append("Kademe başına uygun oyuncu ve uygun olmama sebepleri:")
    for k in SORU_KADEMELERI:
        kayitlar = [(u, e) for o, _s, u, e in sonuclar.values() if kademe(o) == k]
        sebepler = Counter(e for u, e in kayitlar if not u)
        dagilim = ", ".join(f"{e} {sebepler[e]}" for e in SEBEP_SIRASI if sebepler[e]) or "-"
        satirlar.append(f"  {k}: {len(kayitlar)} oyuncu, uygun {uygun_sayisi[k]}; uygun değil: {dagilim}")
    satirlar.append("Tutarsızlık türleri (soru kademesi; bir oyuncuda birden fazla olabilir):")
    for k in SORU_KADEMELERI:
        turler = Counter(t for o, s, _u, _e in sonuclar.values() if kademe(o) == k
                         for t in {sorun_turu(x) for x in s.sorunlar})
        satirlar.append(f"  {k}: " + (", ".join(f"{t} {n}" for t, n in turler.most_common()) or "-"))
    satirlar += [f"Notlar (soru kademesi ve diğerleri): emeklilik kaydı olmayıp kapanan son durak "
                 f"{notlar['emeklilik_kaydi_yok']}, bitiş yılı bilinmeyen {notlar['bitis_yili_bilinmiyor']}, "
                 f"transfer zinciri kopuk {notlar['zincir_kopuk']}", ""]

    ulkesiz = sorted({d["aile"] for _o, s, _u, _e in sonuclar.values() for d in s.duraklar
                      if not (kulupler.get(d["aile"]) or {}).get("ulke")})
    satirlar.append(f"Soru adaylarının yolunda ülkesi boş kulüp: {len(ulkesiz)}"
                    + (": " + ", ".join(f"{kulupler.get(t, {}).get('isim', t)} ({t})" for t in ulkesiz[:40])
                       if ulkesiz else ""))
    satirlar.append("")

    # Aynı imza: uygun en az bir oyuncusu olan, en az 2 oyunculu gruplar
    gruplar = defaultdict(list)
    for oid, im in imzalar.items():
        if im:
            gruplar[im].append(oid)
    uygunlar = {oid for oid, (_o, _s, u, _e) in sonuclar.items() if u}
    ortak = sorted(((im, ids) for im, ids in gruplar.items() if len(ids) > 1 and uygunlar & set(ids)),
                   key=lambda g: (-len(g[1]), g[0]))
    satirlar.append(f"Aynı yolu paylaşan gruplar (uygun oyuncusu olan): {len(ortak)} (ilk 50)")
    for im, ids in ortak[:50]:
        adlar = ", ".join(f"{isim_kademe[i][0]} ({isim_kademe[i][1]})" for i in ids)
        yol = " > ".join((kulupler.get(int(t)) or {}).get("isim", t) for t in im.split(">"))
        satirlar.append(f"  {yol}: {adlar}")
    satirlar.append("")

    satirlar.append("En sık geçen 30 kulüp (sahte kulüp kontrolü):")
    for tm, sayi in kulup_sayaci.most_common(30):
        k = kulupler.get(tm) or {}
        etiket = "sahte" if k.get("sahte") else (f"altyapı -> {k['ana_tm_id']}" if k.get("ana_tm_id") else "A takım")
        satirlar.append(f"  {tm} | {k.get('isim', '?')} | {sayi} | {etiket}")
    satirlar.append("")

    aday_sayisi = 0
    if ANA_TAKIM_ADAY_CSV.exists():
        with ANA_TAKIM_ADAY_CSV.open(encoding="utf-8-sig") as f:
            aday_sayisi = max(0, sum(1 for _ in f) - 1)
    satirlar += [f"Eşlenemeyen ekli kulüp ({ANA_TAKIM_ADAY_CSV.name}, --kulupler'de yazıldı): {aday_sayisi}", ""]

    # Örnek ünlü yollar
    unluler = {o["transfermarkt_id"]: (o, s, u, e) for o, s, u, e in sonuclar.values() if kademe(o) == "unlu"}
    secilen = [unluler[t] for t in ORNEK_TM_IDLERI if t in unluler]
    kalan = sorted((v for t, v in unluler.items() if t not in ORNEK_TM_IDLERI and v[2]), key=lambda v: v[0]["id"])
    random.Random(date.today().isoformat()).shuffle(kalan)
    secilen += kalan[:max(0, ORNEK_SAYISI - len(secilen))]
    satirlar.append(f"Örnek {len(secilen)} ünlü oyuncunun yolu (göz kontrolü):")
    for o, s, u, e in secilen:
        satirlar.append(f"  {o['isim']}{'' if u else ' [' + e + ']'}: {yol_yazisi(s.duraklar)}")

    metin = "\n".join(satirlar)
    print("\n" + metin)
    RAPOR.write_text(metin + "\n", encoding="utf-8")

    with TUTARSIZ_CSV.open("w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f)
        w.writerow(["transfermarkt_id", "isim", "kademe", "sorunlar", "yol"])
        for o, s, u, e in sorted(sonuclar.values(), key=lambda v: v[0]["isim"]):
            if s.sorunlar:
                w.writerow([o["transfermarkt_id"], o["isim"], kademe(o), " | ".join(s.sorunlar),
                            yol_yazisi(s.duraklar)])
    with YOLLAR_CSV.open("w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f)
        w.writerow(["transfermarkt_id", "isim", "kademe", "uygun", "sebep", "durak", "yol"])
        for o, s, u, e in sorted(sonuclar.values(), key=lambda v: (SORU_KADEMELERI.index(kademe(v[0])),
                                                                     v[0]["isim"])):
            w.writerow([o["transfermarkt_id"], o["isim"], kademe(o), "evet" if u else "hayır", e or "",
                        len(s.duraklar), yol_yazisi(s.duraklar)])
    print(f"\nRapor {RAPOR.name}, CSV'ler {TUTARSIZ_CSV.name} ve {YOLLAR_CSV.name} dosyalarına yazıldı.")
    if not yazildi:
        print("Yazmak için: python kariyer_yollari.py")


def is_sayisini_oku():
    if "--is" not in sys.argv:
        return VARSAYILAN_IS_SAYISI
    try:
        return max(1, int(sys.argv[sys.argv.index("--is") + 1]))
    except (IndexError, ValueError):
        print("Kullanım: python kariyer_yollari.py --kulupler [--is SAYI]")
        exit(1)


if __name__ == "__main__":
    if "--oyuncu" in sys.argv:
        try:
            tek_oyuncu(sys.argv[sys.argv.index("--oyuncu") + 1])
        except IndexError:
            print("Kullanım: python kariyer_yollari.py --oyuncu TRANSFERMARKT_ID   örn: --oyuncu 128223")
            exit(1)
    elif "--kulupler" in sys.argv:
        kulupleri_kur(is_sayisini_oku())
    else:
        yollari_hesapla(yaz="--dene" not in sys.argv)
