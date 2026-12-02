"""
Sezon istatistiği ve güncel değer verisinin kontrol raporu. Veritabanına yazmaz.
Rapor ekrana basılır ve aynı klasördeki sezon_kontrol.txt'ye (UTF-8) yazılır. Bu dosya repoya girmez.

Kullanım:
    python sezon_kontrol.py          # bütün bölümler -> sezon_kontrol.txt
    python sezon_kontrol.py 0 3      # sadece 0. ve 3. bölüm -> sezon_kontrol_0_3.txt (tam rapor ezilmez)

Önce supabase/migrations/049_sezon_istatistikleri.sql çalıştırılmış, sezon_istatistikleri.py ve guncel_degerler.py
çalışmış olmalıdır.
"""
import sys
from collections import defaultdict
from datetime import date
from pathlib import Path

from main import LIGLER, supabase
from sezon_istatistikleri import ATLANAN_LOG, atlanan_oku, sayfa_sayfa_oku

# Top 10 kataloğundaki 29 kulüp (01_soru_havuzu.md §1), Transfermarkt kimliğiyle
KULUPLER = {
    985: "Manchester United", 281: "Manchester City", 31: "Liverpool", 11: "Arsenal", 631: "Chelsea",
    148: "Tottenham", 405: "Aston Villa", 762: "Newcastle",
    418: "Real Madrid", 131: "Barcelona", 13: "Atlético Madrid", 368: "Sevilla", 1049: "Valencia",
    506: "Juventus", 5: "Milan", 46: "Inter", 12: "Roma", 6195: "Napoli", 398: "Lazio",
    27: "Bayern Münih", 16: "Borussia Dortmund", 15: "Leverkusen",
    583: "PSG", 162: "Monaco", 1041: "Lyon",
    141: "Galatasaray", 36: "Fenerbahçe", 114: "Beşiktaş", 449: "Trabzonspor",
}
LIG_ADLARI = {"TR1": "Süper Lig", "GB1": "Premier Lig", "ES1": "La Liga", "IT1": "Serie A", "L1": "Bundesliga",
              "FR1": "Ligue 1"}
# Kapsam bölümünde kulüp-sezonun ligini bulmak için (beyaz listedeki ikinci ligler)
IKINCI_LIG_ADLARI = {"TR2": "1. Lig", "GB2": "Championship", "ES2": "LaLiga2", "IT2": "Serie B",
                     "L2": "2. Bundesliga", "FR2": "Ligue 2"}
TUM_LIG_ADLARI = {**LIG_ADLARI, **IKINCI_LIG_ADLARI}
ILK_SEZON = 2000
EKSIK_KADRO_SINIRI = 18
BOLUMLER = [0, 1, 2, 3, 4, 5, 6]

satirlar = []


def yaz(metin=""):
    print(metin)
    satirlar.append(metin)


def baslik(metin):
    yaz()
    yaz("=" * 78)
    yaz(metin)
    yaz("=" * 78)


def rapor(bolum, **parametreler):
    return supabase.rpc("sezon_kontrol_raporu", {"p_bolum": bolum, **parametreler}).execute().data


def son_biten_sezon():
    """Sezon başladığı yılla yazılır (2025 = 2025/26). Sezon Haziran sonunda biter, yenisi 1 Temmuz'da başlar."""
    bugun = date.today()
    return bugun.year - 1 if bugun.month >= 7 else bugun.year - 2


def sezon_adi(sezon):
    return f"{sezon}/{str(sezon + 1)[-2:]}"


def mb(bayt):
    return f"{bayt / 1024 / 1024:.0f} MB"


def secilen_bolumler():
    if len(sys.argv) == 1:
        return BOLUMLER
    try:
        secim = sorted({int(a) for a in sys.argv[1:]})
        if all(b in BOLUMLER for b in secim):
            return secim
    except ValueError:
        pass
    print(f"Kullanım: python sezon_kontrol.py [bölüm numaraları, ör. 0 3] (bölümler: {BOLUMLER})")
    exit(1)


def kulup_sezon_ligleri(son_sezon):
    """{(kulup_tm_id, sezon): turnuva_id}: kulüp o sezon hangi ligde oynadı. Kulübün o sezon o ligde maçı olan oyuncu
    sayısı en yüksek lig seçilir. Lig satırı yoksa (ör. 6 ana lig ve ikinci ligler dışında bir lig) anahtar yoktur."""
    kayitlar = sayfa_sayfa_oku(lambda bas, son: (
        supabase.table("oyuncu_sezon_istatistikleri")
        .select("oyuncu_id, sezon, kulup_tm_id, turnuva_id")
        .in_("kulup_tm_id", list(KULUPLER))
        .in_("turnuva_id", list(TUM_LIG_ADLARI))
        .gte("sezon", ILK_SEZON)
        .lte("sezon", son_sezon)
        .order("oyuncu_id").order("sezon").order("kulup_tm_id").order("turnuva_id")
        .range(bas, son)
    ))
    oyuncular = defaultdict(set)
    for k in kayitlar:
        oyuncular[(k["kulup_tm_id"], k["sezon"], k["turnuva_id"])].add(k["oyuncu_id"])
    en_cok = {}
    for (kulup, sezon, lig), kume in oyuncular.items():
        if len(kume) > en_cok.get((kulup, sezon), ("", 0))[1]:
            en_cok[(kulup, sezon)] = (lig, len(kume))
    return {anahtar: lig for anahtar, (lig, _) in en_cok.items()}


def lig_araliklari(kulup_id, sezonlar, ligler):
    """'IT1 2000/01–2005/06, IT2 2006/07, ...': art arda aynı ligde geçen sezonlar tek aralık olarak yazılır."""
    parcalar = []
    for sezon in sezonlar:
        lig = ligler.get((kulup_id, sezon), "?")
        if parcalar and parcalar[-1][0] == lig and parcalar[-1][2] == sezon - 1:
            parcalar[-1][2] = sezon
        else:
            parcalar.append([lig, sezon, sezon])
    return ", ".join(f"{lig} {sezon_adi(bas)}" + (f"–{sezon_adi(son)}" if son != bas else "")
                     for lig, bas, son in parcalar)


if __name__ == "__main__":
    bolumler = secilen_bolumler()
    tam_rapor = bolumler == BOLUMLER
    dosya = Path(__file__).with_name(
        "sezon_kontrol.txt" if tam_rapor else f"sezon_kontrol_{'_'.join(map(str, bolumler))}.txt")
    son_sezon = son_biten_sezon()
    yaz(f"Sezon kontrol raporu · {date.today():%d.%m.%Y} · son biten sezon {sezon_adi(son_sezon)}"
        + ("" if tam_rapor else f" · bölümler: {', '.join(map(str, bolumler))}"))

    # 0) Boyut (1. bölümdeki tahmini MB'lar için her zaman alınır)
    boyut = rapor(7)
    if 0 in bolumler:
        baslik("0. Boyut")
        yaz(f"oyuncu_sezon_istatistikleri: {boyut['satir']:,} satır, {mb(boyut['tablo'])} (indeksler dahil)")
        yaz(f"turnuvalar: {mb(boyut['turnuvalar'])}")
        yaz(f"Veritabanının toplamı: {mb(boyut['veritabani'])} (ücretsiz plan sınırı 500 MB)")

    # 1) Turnuvalar
    if 1 in bolumler:
        baslik("1. En çok satırı olan 40 turnuva (tahmini MB = tablo boyutunun satır payı)")
        turnuvalar = rapor(1)
        yaz(f"{'kimlik':<7} {'turnuva':<45} {'satır':>9} {'~MB':>6}")
        for t in turnuvalar:
            pay = t["satir"] / boyut["satir"] * boyut["tablo"] if boyut["satir"] else 0
            yaz(f"{t['turnuva_id']:<7} {t['turnuva_adi'][:45]:<45} {t['satir']:>9,} {pay / 1024 / 1024:>6.1f}")

        # 1b) Beyaz liste dışında kalanlar (sezon_istatistikleri.py'nin log'u)
        baslik("1b. Beyaz liste dışında atlanan satırlar: en çok atlanan 20 turnuva "
               "(~MB = yazılsaydı kaplayacağı tahmini yer)")
        atlanan = atlanan_oku(ATLANAN_LOG)
        if not atlanan:
            yaz(f"{ATLANAN_LOG.name} yok ya da boş.")
        else:
            satir_basi = boyut["tablo"] / boyut["satir"] if boyut["satir"] else 0
            toplam_atlanan = sum(v[0] for v in atlanan.values())
            yaz(f"Toplam {toplam_atlanan:,} satır, {len(atlanan)} turnuva atlandı "
                f"(yazılsaydı ~{toplam_atlanan * satir_basi / 1024 / 1024:.0f} MB).")
            yaz(f"{'kimlik':<7} {'turnuva':<45} {'satır':>9} {'~MB':>6}")
            for kimlik, (sayi, ad) in sorted(atlanan.items(), key=lambda t: -t[1][0])[:20]:
                yaz(f"{kimlik:<7} {ad[:45]:<45} {sayi:>9,} {sayi * satir_basi / 1024 / 1024:>6.1f}")

    # 2) Gol krallıkları
    if 2 in bolumler:
        sezonlar = [2003, 2012, son_sezon]
        baslik(f"2. Gol krallıkları: ilk 12 ({', '.join(sezon_adi(s) for s in sezonlar)})")
        goller = rapor(2, p_ligler=LIGLER, p_sezonlar=sezonlar)
        for lig in LIGLER:
            for sezon in sezonlar:
                liste = [g for g in goller if g["turnuva_id"] == lig and g["sezon"] == sezon]
                yaz()
                yaz(f"{LIG_ADLARI[lig]} {sezon_adi(sezon)}" + ("" if liste else ": satır yok"))
                for g in liste:
                    yaz(f"  {g['sira']:>2}. {g['isim']} ({g['kulup']}): {g['gol']} gol, {g['mac']} maç")

    # 3) Kapsam
    if 3 in bolumler:
        kapsam_sezonlari = list(range(ILK_SEZON, son_sezon + 1))
        baslik(f"3. Kapsam: 29 kulüp × {sezon_adi(ILK_SEZON)}–{sezon_adi(son_sezon)}, "
               f"o sezon o kulüpte en az 1 maçı olan oyuncu sayısı ve kulübün o sezon oynadığı lig")
        kapsam = rapor(3, p_kulupler=list(KULUPLER), p_sezonlar=kapsam_sezonlari)
        ligler = kulup_sezon_ligleri(son_sezon)
        eksikler = [k for k in kapsam if k["oyuncu"] < EKSIK_KADRO_SINIRI]
        yaz(f"Toplam {len(kapsam)} kulüp-sezon, {len(eksikler)} tanesinde {EKSIK_KADRO_SINIRI}'den az oyuncu var.")
        yaz(f"Lig kimlikleri: {', '.join(f'{k} {v}' for k, v in TUM_LIG_ADLARI.items())}; "
            f"? = tabloda o kulüp-sezon için lig satırı yok.")
        for kulup_id, ad in KULUPLER.items():
            sayilar = [k["oyuncu"] for k in kapsam if k["kulup_tm_id"] == kulup_id]
            if sayilar:
                yaz(f"  {ad:<20} en az {min(sayilar):>3}, ortalama {sum(sayilar) / len(sayilar):>5.1f}")
                yaz(f"  {'':<20} {lig_araliklari(kulup_id, kapsam_sezonlari, ligler)}")
        if eksikler:
            yaz()
            yaz(f"{EKSIK_KADRO_SINIRI}'den az oyunculu kulüp-sezonlar:")
            for k in eksikler:
                lig = ligler.get((k["kulup_tm_id"], k["sezon"]), "?")
                yaz(f"  {KULUPLER[k['kulup_tm_id']]:<20} {sezon_adi(k['sezon'])}: {k['oyuncu']} oyuncu, lig {lig}")

        # 3b) 6 ana lig dışında geçen sezonlar
        oyuncu_sayisi = {(k["kulup_tm_id"], k["sezon"]): k["oyuncu"] for k in kapsam}
        disarida = [(kulup_id, sezon) for kulup_id in KULUPLER for sezon in kapsam_sezonlari
                    if ligler.get((kulup_id, sezon)) not in LIG_ADLARI]
        baslik("3b. 29 kulübün 6 ana lig dışında geçirdiği sezonlar")
        if not disarida:
            yaz("Yok: bütün kulüp-sezonlar 6 ana ligden birinde.")
        for kulup_id, sezon in disarida:
            lig = ligler.get((kulup_id, sezon))
            lig_metni = f"{IKINCI_LIG_ADLARI[lig]} ({lig})" if lig else "lig satırı yok (beyaz liste dışı bir lig olabilir)"
            yaz(f"  {KULUPLER[kulup_id]:<20} {sezon_adi(sezon)}: {lig_metni}, "
                f"{oyuncu_sayisi.get((kulup_id, sezon), 0)} oyuncu")

    # 4) Asist doluluğu
    if 4 in bolumler:
        baslik("4. Asist doluluğu: lig × sezon (asistli satır oranı, asist/gol oranı; normalde asist/gol ~0,6-0,8)")
        asistler = rapor(4, p_ligler=LIGLER)
        for lig in LIGLER:
            yaz()
            yaz(LIG_ADLARI[lig])
            for a in (a for a in asistler if a["turnuva_id"] == lig):
                oran = a["asistli_satir"] / a["satir"] * 100 if a["satir"] else 0
                asist_gol = a["asist"] / a["gol"] if a["gol"] else 0
                yaz(f"  {sezon_adi(a['sezon'])}: {a['satir']:>4} satır, asistli %{oran:>4.0f}, "
                    f"asist/gol {asist_gol:.2f}")

    # 5) Satırı gelmeyen oyuncular
    if 5 in bolumler:
        baslik("5. Çekilmiş ama hiç satırı gelmemiş oyuncular")
        bos = rapor(5)
        yaz(f"Satırı gelmeyen: {bos['sayi']}. Henüz hiç çekilmemiş: {bos['cekilmemis']}.")
        if bos["ornekler"]:
            yaz("Bunlardan ünlü / bilinen olanlar (bilinirliğe göre ilk 30):")
            for o in bos["ornekler"]:
                yaz(f"  {o['isim']} ({o['kademe']}, TM {o['transfermarkt_id']})")

    # 6) Şu an en değerli
    if 6 in bolumler:
        baslik("6. Şu an dünyanın en değerli 15 oyuncusu (guncel_degerler.py)")
        degerliler = rapor(6)
        if not degerliler:
            yaz("Profili çekilmiş oyuncu yok: önce python guncel_degerler.py")
        for i, o in enumerate(degerliler, start=1):
            yaz(f"  {i:>2}. {o['isim']} ({o['kulup'] or 'kulüpsüz'}): {o['deger'] / 1_000_000:g} M€, "
                f"çekim {o['profil_cekim_tarihi'][:10]}")

    dosya.write_text("\n".join(satirlar) + "\n", encoding="utf-8")
    print(f"\nRapor dosyaya da yazıldı: {dosya}")
