"""
kariyer_gecmisi'nde eksik kalan oyuncu-kulüp çiftlerini oyuncu_sezon_istatistikleri'nden tamamlar.

Neden: kariyer_gecmisi sezon kadrolarından (main.py) dolar. Devre arasında ayrılan oyuncu (ör. Álvaro Morata, Milan
2024/25) kadroda görünmez, kariyer satırı da oluşmaz. Kesişim, Izgara ve Bingo'nun kulüp kontrolü sadece
kariyer_gecmisi'ne baktığı için doğru cevap yanlış sayılır. Sezon istatistiklerinde ise bu maçlar vardır.

Kullanım:
    python kariyer_istatistikten_tamamla.py          # sadece rapor: eksik çiftler ekrana ve kariyer_tamamla_rapor.txt'ye
    python kariyer_istatistikten_tamamla.py --yaz    # eksik çiftleri kariyer_sezon_ekle ile kariyer_gecmisi'ne yazar

Sonra: python kademeler.py (yeni satırların mac_sayisi orada dolar; kademe ve 20 maç sınırı onu kullanır).

Kurallar:
  - Sadece 2000 <= sezon <= bugünkü yıl ve mac > 0 olan istatistik satırları sayılır (istatistikte 1891 gibi hatalı
    sezonlar var; kariyer_gecmisi 1900 öncesini kabul etmez, kadro verisi de 2000'den başlar).
  - kulup_tm_id, kulupler.transfermarkt_id ile eşlenir. kulupler'de olmayan kulüp atlanır, yeni kulüp eklenmez.
  - yasakli_ulkeler'deki ülkelerin liglerindeki kulüpler (İsrail) atlanır.
  - Var olan kariyer satırlarına dokunulmaz, sadece eksik çiftler eklenir. Tekrar çalıştırmak güvenlidir: yazılmış
    çiftler bir sonraki çalıştırmada artık eksik görünmez.
  - Sezon, Transfermarkt'taki gibi sezonun başladığı yıldır (2024 = 2024/25).
"""
import sys
import time
from collections import defaultdict
from datetime import date
from pathlib import Path

from main import supabase

SAYFA_BOYUTU = 1000  # Supabase tek istekte en fazla 1000 satır döndürür
IN_PARCA = 100  # in_() filtresine tek seferde verilen oyuncu sayısı (UUID'ler adresi uzatır)
ILK_GECERLI_SEZON = 2000
RAPOR = Path(__file__).with_name("kariyer_tamamla_rapor.txt")

# kulupler'de ülke kolonu yok, sadece lig (Transfermarkt yarışma kimliği, ör. "TR1"). Yasaklı ülkenin kulüpleri lig
# kimliğinin önekinden tanınır. yasakli_ulkeler'e yeni ülke eklenirse buraya da önekini eklemek gerekir.
ULKE_LIG_ONEKLERI = {
    "Israel": ("ISR",),
}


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
    """sorgu_kur(bas, son) bir Supabase sorgusu döndürür; bütün sayfalar okunur. Sıralama tekil olmalıdır, yoksa
    sayfa sınırında satır kaçabilir ya da iki kez gelebilir."""
    satirlar = []
    bas = 0
    while True:
        sayfa = tekrar_dene(lambda: sorgu_kur(bas, bas + SAYFA_BOYUTU - 1).execute().data, aciklama)
        satirlar.extend(sayfa)
        if len(sayfa) < SAYFA_BOYUTU:
            return satirlar
        bas += SAYFA_BOYUTU


def satir_say(filtre):
    """oyuncu_sezon_istatistikleri'nde filtreye uyan satır sayısı (satırlar indirilmez)."""
    sorgu = supabase.table("oyuncu_sezon_istatistikleri").select("oyuncu_id", count="exact").limit(1)
    return tekrar_dene(lambda: filtre(sorgu).execute().count or 0, "sayım")


def istatistikleri_oku(son_yil):
    """{(oyuncu_id, kulup_tm_id): [ilk sezon, son sezon, toplam maç]} ve atlanan satır sayıları."""
    eski = satir_say(lambda s: s.lt("sezon", ILK_GECERLI_SEZON))
    ileri = satir_say(lambda s: s.gt("sezon", son_yil))
    satirlar = sayfa_sayfa_oku(lambda bas, son: (
        supabase.table("oyuncu_sezon_istatistikleri")
        .select("oyuncu_id, sezon, kulup_tm_id, mac")
        .gte("sezon", ILK_GECERLI_SEZON)
        .lte("sezon", son_yil)
        .gt("mac", 0)
        .order("oyuncu_id").order("sezon").order("kulup_tm_id").order("turnuva_id")
        .range(bas, son)
    ), "oyuncu_sezon_istatistikleri")

    ciftler = {}
    for s in satirlar:
        anahtar = (s["oyuncu_id"], str(s["kulup_tm_id"]))
        c = ciftler.get(anahtar)
        if c is None:
            ciftler[anahtar] = [s["sezon"], s["sezon"], s["mac"]]
        else:
            c[0] = min(c[0], s["sezon"])
            c[1] = max(c[1], s["sezon"])
            c[2] += s["mac"]
    return ciftler, len(satirlar), eski, ileri


def yasakli_onekler():
    ulkeler = [r["ulke"] for r in tekrar_dene(
        lambda: supabase.table("yasakli_ulkeler").select("ulke").execute().data, "yasakli_ulkeler")]
    onekler = []
    for ulke in ulkeler:
        if ulke in ULKE_LIG_ONEKLERI:
            onekler.extend(ULKE_LIG_ONEKLERI[ulke])
        else:
            print(f"!! Uyarı: yasaklı ülke '{ulke}' için lig öneki tanımlı değil (ULKE_LIG_ONEKLERI). "
                  f"Bu ülkenin kulüpleri ayıklanamaz.")
    return ulkeler, tuple(onekler)


def kulupleri_oku(onekler):
    """{transfermarkt_id: kulüp} (yasaklı ülkelerin kulüpleri hariç) ve atlanan yasaklı kulüpler."""
    kulupler = sayfa_sayfa_oku(lambda bas, son: (
        supabase.table("kulupler").select("id, isim, lig, transfermarkt_id").order("id").range(bas, son)
    ), "kulupler")
    gecerli, yasakli = {}, []
    for k in kulupler:
        if onekler and (k["lig"] or "").upper().startswith(onekler):
            yasakli.append(k)
            continue
        gecerli[str(k["transfermarkt_id"])] = k
    return gecerli, yasakli


def kariyer_ciftlerini_oku():
    return {(r["oyuncu_id"], r["kulup_id"]) for r in sayfa_sayfa_oku(lambda bas, son: (
        supabase.table("kariyer_gecmisi").select("oyuncu_id, kulup_id")
        .order("oyuncu_id").order("kulup_id").range(bas, son)
    ), "kariyer_gecmisi")}


def isimleri_oku(oyuncu_idleri):
    isimler = {}
    idler = sorted(oyuncu_idleri)
    for i in range(0, len(idler), IN_PARCA):
        parca = idler[i:i + IN_PARCA]
        for r in tekrar_dene(lambda: supabase.table("oyuncular").select("id, isim").in_("id", parca).execute().data,
                             "oyuncular"):
            isimler[r["id"]] = r["isim"]
    return isimler


def kulup_istatistigi_olanlar(eksikler):
    """Eksik çiftlerden oyuncu_kulup_istatistikleri'nde satırı olanlar. kademeler.py mac_sayisi'ni oradan doldurur;
    satırı olmayan çiftin mac_sayisi 0 kalır (cevap olarak yine kabul edilir, 20 maç sınırına girmez)."""
    oyuncular = sorted({o for o, _ in eksikler})
    var = set()
    for i in range(0, len(oyuncular), IN_PARCA):
        parca = oyuncular[i:i + IN_PARCA]
        satirlar = sayfa_sayfa_oku(lambda bas, son: (
            supabase.table("oyuncu_kulup_istatistikleri").select("oyuncu_id, kulup_tm_id")
            .in_("oyuncu_id", parca).order("oyuncu_id").order("kulup_tm_id").range(bas, son)
        ), "oyuncu_kulup_istatistikleri")
        var.update((r["oyuncu_id"], str(r["kulup_tm_id"])) for r in satirlar)
    return {c for c in eksikler if c in var}


def sezon_yazisi(sezon):
    return f"{sezon}/{str(sezon + 1)[-2:]}"


def yaz(eksikler, kulupler):
    """Kulüp başına, her farklı sezon değeri için tek RPC: ilk ve son sezon çağrıları aralığı kurar. Bir kulübün
    çağrıları art arda yapılır; biri başarısız olursa iş durur. Yarıda kalırsa satır (ilk, ilk) kalabileceği için
    hangi kulüpte durulduğu yazılır."""
    kulup_bazinda = defaultdict(lambda: defaultdict(set))  # kulup_id -> sezon -> {oyuncu_id}
    for (oyuncu_id, kulup_tm_id), (ilk, son, _) in eksikler.items():
        kulup_id = kulupler[kulup_tm_id]["id"]
        kulup_bazinda[kulup_id][ilk].add(oyuncu_id)
        kulup_bazinda[kulup_id][son].add(oyuncu_id)

    isim = {k["id"]: k["isim"] for k in kulupler.values()}
    for sira, (kulup_id, sezonlar) in enumerate(sorted(kulup_bazinda.items()), 1):
        try:
            for sezon in sorted(sezonlar):
                idler = sorted(sezonlar[sezon])
                tekrar_dene(lambda: supabase.rpc("kariyer_sezon_ekle", {
                    "p_kulup_id": kulup_id, "p_sezon": sezon, "p_oyuncu_ids": idler,
                }).execute(), f"kariyer_sezon_ekle {isim[kulup_id]} {sezon}")
        except Exception as e:
            print(f"\n!! {isim[kulup_id]} yazılırken durdu: {e}")
            print("   Bu kulübün bazı çiftleri sadece ilk sezonla yazılmış olabilir. Sorun giderilince betik tekrar\n"
                  "   çalıştırılırsa bu çiftler artık eksik görünmez; aralıklarını elle kontrol edin.")
            exit(1)
        if sira % 100 == 0:
            print(f"   {sira}/{len(kulup_bazinda)} kulüp yazıldı")
    return len(kulup_bazinda)


if __name__ == "__main__":
    yaz_modu = "--yaz" in sys.argv
    son_yil = date.today().year

    print("yasakli_ulkeler okunuyor...")
    yasakli_ulkeler, onekler = yasakli_onekler()
    print("kulupler okunuyor...")
    kulupler, yasakli_kulupler = kulupleri_oku(onekler)
    print("oyuncu_sezon_istatistikleri okunuyor (uzun sürebilir)...")
    ciftler, okunan, eski, ileri = istatistikleri_oku(son_yil)
    print("kariyer_gecmisi okunuyor...")
    kariyer = kariyer_ciftlerini_oku()

    yasakli_tm = {str(k["transfermarkt_id"]) for k in yasakli_kulupler}
    eksikler, kulupsuz, yasakli_atlanan = {}, set(), 0
    for (oyuncu_id, kulup_tm_id), deger in ciftler.items():
        if kulup_tm_id in yasakli_tm:
            yasakli_atlanan += 1
            continue
        kulup = kulupler.get(kulup_tm_id)
        if kulup is None:
            kulupsuz.add(kulup_tm_id)
            continue
        if (oyuncu_id, kulup["id"]) not in kariyer:
            eksikler[(oyuncu_id, kulup_tm_id)] = deger

    isimler = isimleri_oku({o for o, _ in eksikler})
    istatistikli = kulup_istatistigi_olanlar(eksikler)
    sirali = sorted(eksikler.items(), key=lambda t: (
        kulupler[t[0][1]]["isim"], isimler.get(t[0][0], ""), t[0][0]))

    ligsiz = [c for c in eksikler if not kulupler[c[1]]["lig"]]
    ligsiz_kulupler = {kulupler[c[1]]["isim"] for c in ligsiz}

    satirlar = [
        f"Kariyer tamamlama raporu ({date.today().isoformat()}, {'YAZ' if yaz_modu else 'sadece rapor'})",
        f"Okunan istatistik satırı ({ILK_GECERLI_SEZON}–{son_yil}, maç > 0): {okunan}",
        f"Atlanan satır: {eski} satır {ILK_GECERLI_SEZON} öncesi sezon, {ileri} satır {son_yil} sonrası sezon",
        f"Oyuncu-kulüp çifti: {len(ciftler)}",
        f"kulupler'de olmayan kulüp (atlandı): {len(kulupsuz)} kulüp",
        f"Yasaklı ülke ({', '.join(yasakli_ulkeler) or 'yok'}) kulübü: {len(yasakli_kulupler)} kulüp, "
        f"{yasakli_atlanan} çift atlandı",
        f"Ligi boş kulüpte eksik çift: {len(ligsiz)} çift, {len(ligsiz_kulupler)} kulüp. Yasaklı ülke kontrolü lig "
        f"kimliğine bakar, bu kulüplerde yapılamaz; --yaz'dan önce isimlerine bakın: "
        f"{', '.join(sorted(ligsiz_kulupler)) or '-'}",
        "",
        "isim | kulüp | ilk–son sezon | maç",
    ]
    for (oyuncu_id, kulup_tm_id), (ilk, son, mac) in sirali:
        isim = isimler.get(oyuncu_id, oyuncu_id)
        aralik = sezon_yazisi(ilk) if ilk == son else f"{sezon_yazisi(ilk)}–{sezon_yazisi(son)}"
        satirlar.append(f"{isim} | {kulupler[kulup_tm_id]['isim']} | {aralik} | {mac}")
    satirlar += [
        "",
        f"Toplam eksik çift: {len(eksikler)}",
        f"Bunlardan oyuncu_kulup_istatistikleri'nde satırı olmayan: {len(eksikler) - len(istatistikli)} "
        f"(kademeler.py sonrası mac_sayisi 0 kalır: cevap olarak kabul edilir, 20 maç sınırına girmez)",
    ]

    metin = "\n".join(satirlar)
    print("\n" + metin)
    RAPOR.write_text(metin + "\n", encoding="utf-8")
    print(f"\nRapor {RAPOR.name} dosyasına yazıldı.")

    if not yaz_modu:
        print("Yazmak için: python kariyer_istatistikten_tamamla.py --yaz")
    elif not eksikler:
        print("Eksik çift yok, yazılacak bir şey yok.")
    else:
        print(f"\n{len(eksikler)} eksik çift kariyer_gecmisi'ne yazılıyor...")
        kulup_sayisi = yaz(eksikler, kulupler)
        print(f"Bitti: {len(eksikler)} çift, {kulup_sayisi} kulüp.")
        print("\nSıradaki: python kademeler.py (yeni satırların mac_sayisi orada dolar; kademe ve 20 maç sınırı onu "
              "kullanır).")
