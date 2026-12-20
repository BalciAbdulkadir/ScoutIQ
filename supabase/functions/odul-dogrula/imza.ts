// AdMob'un sunucu doğrulama (SSV) bildiriminin imza kontrolü. Deno'ya bağlı değildir, Node ile de test edilir
// (imza_test.ts). Kaynak: developers.google.com/admob/android/ssv

export interface GoogleAnahtari {
  keyId: number;
  base64: string; // SPKI, base64
}

/** İmzası kontrol edilmiş bildirimin alanları. */
export interface OdulBildirimi {
  reklamBirimi: string;
  teklifId: string;
  kullaniciId: string;
  islemNo: string;
}

/**
 * Sorgunun imzalı kısmını, imzayı ve anahtar numarasını ayırır. signature ve key_id AdMob'da her zaman son iki
 * parametredir; aralarına ya da sonrasına eklenen parametre imzasız olacağı için kabul edilmez.
 */
export function sorguyuAyir(sorgu: string): { icerik: string; imza: string; anahtarNo: number } | null {
  const eslesme = /^(.+)&signature=([A-Za-z0-9_-]+=*)&key_id=(\d+)$/.exec(sorgu);
  if (!eslesme || eslesme[1].includes("&signature=")) return null;
  return { icerik: eslesme[1], imza: eslesme[2], anahtarNo: Number(eslesme[3]) };
}

function base64Coz(metin: string): Uint8Array<ArrayBuffer> {
  const duz = metin.replaceAll("-", "+").replaceAll("_", "/").replace(/=+$/, "");
  return Uint8Array.from(atob(duz), (c) => c.charCodeAt(0));
}

/** DER imzayı (Google) WebCrypto'nun istediği 64 baytlık r||s biçimine çevirir. Biçim bozuksa null. */
export function derdenHama(der: Uint8Array): Uint8Array<ArrayBuffer> | null {
  if (der.length < 8 || der[0] !== 0x30 || der[1] !== der.length - 2) return null;
  const ham = new Uint8Array(64);
  let konum = 2;
  for (const hedef of [0, 32]) {
    if (der[konum] !== 0x02) return null;
    const uzunluk = der[konum + 1];
    let sayi = der.subarray(konum + 2, konum + 2 + uzunluk);
    if (sayi.length !== uzunluk || uzunluk === 0) return null;
    while (sayi.length > 1 && sayi[0] === 0) sayi = sayi.subarray(1);
    if (sayi.length > 32) return null;
    ham.set(sayi, hedef + 32 - sayi.length);
    konum += 2 + uzunluk;
  }
  return konum === der.length ? ham : null;
}

export async function imzaGecerli(icerik: string, imza: string, anahtar: GoogleAnahtari): Promise<boolean> {
  let ham: Uint8Array<ArrayBuffer> | null;
  try {
    ham = derdenHama(base64Coz(imza));
  } catch {
    return false;
  }
  if (ham === null) return false;

  const acikAnahtar = await crypto.subtle.importKey(
    "spki",
    base64Coz(anahtar.base64),
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["verify"],
  );
  // Google'ın kendi doğrulayıcısı çözülmüş (decode) sorguyu kontrol eder; ikisi yalnızca özel karakter varken farklıdır
  const adaylar = new Set([icerik]);
  try {
    adaylar.add(decodeURIComponent(icerik));
  } catch {
    // bozuk yüzde kodu: sadece ham hâli denenir
  }
  for (const aday of adaylar) {
    const gecerli = await crypto.subtle.verify(
      { name: "ECDSA", hash: "SHA-256" },
      acikAnahtar,
      ham,
      new TextEncoder().encode(aday),
    );
    if (gecerli) return true;
  }
  return false;
}

export function bildirimiOku(icerik: string): OdulBildirimi {
  const alanlar = new URLSearchParams(icerik);
  return {
    reklamBirimi: alanlar.get("ad_unit") ?? "",
    teklifId: alanlar.get("custom_data") ?? "",
    kullaniciId: alanlar.get("user_id") ?? "",
    islemNo: alanlar.get("transaction_id") ?? "",
  };
}

/** AdMob bildirimde birimin sadece son kısmını yollar; ayarda tam kimlik (ca-app-pub-.../123) de yazılabilir. */
export function birimBizim(reklamBirimi: string, ayar: string): boolean {
  return reklamBirimi !== "" &&
    ayar.split(",").some((birim) => birim.trim().split("/").pop() === reklamBirimi);
}

export function uuidMi(metin: string): boolean {
  return /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(metin);
}
