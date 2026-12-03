"""
Transfermarkt'ta bulunamayan oyuncuları (eski efsaneler) Wikidata kimliğiyle oyuncular tablosuna ekler.

Bu yol sadece Wikidata'da Transfermarkt kimliği (P2446) olmayan ve Transfermarkt aramasında da çıkmayan oyuncular
içindir (kaynakli_listeler.py raporunda "eşleşmedi" kalanlar). Wikidata'da Transfermarkt kimliği olan oyuncu eklenmez.

Yazılanlar: transfermarkt_id = "wd:Q12345", wikidata_id, isim (İngilizce Wikipedia sayfa adı, parantezsiz),
uyruk (Wikidata'daki vatandaşlık, Transfermarkt'taki gibi İngilizce ülke adı), doğum tarihi (sadece günü biliniyorsa).
Fotoğraf yoktur.
TM scriptleri bu oyuncuları atlar (main.tm_cekilebilir); wikipedia.py onları Wikidata kimliğiyle puanlar.
Kulüp kariyeri ve istatistiği olmadığı için ust_lig_mac boş kalır.

Kullanım:
    python kimliksiz_oyuncu_ekle.py "Cemil Gürgen Erlertürk" "Melih Kotanca"   # İngilizce Wikipedia sayfa adları
    python kimliksiz_oyuncu_ekle.py --dene "Naci Bastoncu"                     # sadece gösterir, yazmaz

Tekrar çalıştırmak güvenlidir: kayıt transfermarkt_id ile güncellenir, çoğalmaz.
"""
import re
import sys

from ballon_dor import SPARQL, istek_at, wikidata_kimlikleri
from main import WIKIDATA_ONEKI, supabase


# Wikidata'nın İngilizce ülke adı -> Transfermarkt'taki yazım (oyuncular.uyruk)
TM_ULKE_ADI = {"Turkey": "Türkiye"}


def uyruk_sec(ulkeler):
    """Vatandaşlıklardan oyuncular.uyruk'ta zaten kullanılan ilk yazım (Osmanlı İmparatorluğu gibi tarihî devletler
    Transfermarkt'ta yoktur); hiçbiri yoksa ilki."""
    adaylar = [TM_ULKE_ADI.get(u, u) for u in ulkeler]
    for aday in adaylar:
        if supabase.table("oyuncular").select("id").eq("uyruk", aday).limit(1).execute().data:
            return aday
    return adaylar[0] if adaylar else None


def wikidata_bilgileri(qidler):
    """Wikidata kimliği -> {isim, uyruk, dogum_tarihi, tm_var}"""
    degerler = " ".join(f"wd:{q}" for q in qidler)
    sorgu = f"""
    SELECT ?item ?baslik ?etiket ?ulke ?dogum ?hassasiyet ?tm WHERE {{
      VALUES ?item {{ {degerler} }}
      OPTIONAL {{ ?item rdfs:label ?etiket . FILTER(LANG(?etiket) = "en") }}
      OPTIONAL {{ ?sayfa schema:about ?item ; schema:isPartOf <https://en.wikipedia.org/> ; schema:name ?baslik . }}
      OPTIONAL {{ ?item wdt:P27 ?u . ?u rdfs:label ?ulke . FILTER(LANG(?ulke) = "en") }}
      OPTIONAL {{ ?item p:P569/psv:P569 [ wikibase:timeValue ?dogum ; wikibase:timePrecision ?hassasiyet ] . }}
      OPTIONAL {{ ?item wdt:P2446 ?tm . }}
    }}"""
    r = istek_at("POST", SPARQL, data={"query": sorgu, "format": "json"})
    if r is None or r.status_code != 200:
        raise RuntimeError("Wikidata sorgusu başarısız; tekrar çalıştırın.")
    sonuc = {}
    for b in r.json()["results"]["bindings"]:
        q = b["item"]["value"].rsplit("/", 1)[-1]
        if q in sonuc:
            # Birden fazla vatandaşlık: hepsi toplanır, uyruk sonra seçilir
            if "ulke" in b and b["ulke"]["value"] not in sonuc[q]["ulkeler"]:
                sonuc[q]["ulkeler"].append(b["ulke"]["value"])
            continue
        isim = b.get("baslik", b.get("etiket", {})).get("value")
        sonuc[q] = {
            "ulkeler": [b["ulke"]["value"]] if "ulke" in b else [],
            "isim": re.sub(r"\s*\(.*?\)", "", isim or "").strip() or None,
            # Sadece gün hassasiyetindeki tarih (11) yazılır: yalnız yılı bilinen doğum tarihi boş kalır
            "dogum_tarihi": b["dogum"]["value"][:10] if b.get("hassasiyet", {}).get("value") == "11" else None,
            "tm_var": "tm" in b,
        }
    for bilgi in sonuc.values():
        bilgi["uyruk"] = uyruk_sec(bilgi.pop("ulkeler"))
    return sonuc


if __name__ == "__main__":
    dene = "--dene" in sys.argv
    basliklar = [a for a in sys.argv[1:] if a != "--dene"]
    if not basliklar:
        print(__doc__)
        exit(1)
    qid = wikidata_kimlikleri(basliklar)
    bilgiler = wikidata_bilgileri(sorted(set(qid.values()))) if qid else {}
    for baslik in basliklar:
        q = qid.get(baslik)
        bilgi = bilgiler.get(q)
        if not bilgi or not bilgi["isim"]:
            print(f"!! {baslik}: Wikidata kaydı bulunamadı, eklenmedi.")
            continue
        if bilgi["tm_var"]:
            print(f"!! {baslik} ({q}): Wikidata'da Transfermarkt kimliği var, bu yolla eklenmez.")
            continue
        satir = {"transfermarkt_id": f"{WIKIDATA_ONEKI}{q}", "wikidata_id": q, "isim": bilgi["isim"],
                 "uyruk": bilgi["uyruk"], "dogum_tarihi": bilgi["dogum_tarihi"]}
        if not dene:
            supabase.table("oyuncular").upsert(satir, on_conflict="transfermarkt_id").execute()
        print(f"{'(deneme) ' if dene else ''}>> {satir['isim']} | {satir['transfermarkt_id']} | {satir['uyruk']} | "
              f"{satir['dogum_tarihi'] or 'doğum tarihi yok'}")
