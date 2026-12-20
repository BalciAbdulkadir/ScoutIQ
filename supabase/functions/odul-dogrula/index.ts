// AdMob ödüllü reklam doğrulaması (SSV). Ödülü yazan tek yol budur: telefonun "izledim" demesi ödül vermez.
// Google reklam bitince bu adresi imzalı bir GET isteğiyle çağırır; imza tutarsa odul_dogrula (070) çalışır.
// Kurulum: supabase/functions/README.md
import { bildirimiOku, birimBizim, type GoogleAnahtari, imzaGecerli, sorguyuAyir, uuidMi } from "./imza.ts";

const ANAHTAR_ADRESI = "https://www.gstatic.com/admob/reward/verifier-keys.json";
const ANAHTAR_OMRU_MS = 24 * 60 * 60 * 1000; // Google en fazla 24 saat saklanmasını istiyor
const YENIDEN_CEKME_MS = 60 * 1000; // uydurma key_id'ler Google'a art arda istek attıramasın

let anahtarlar: GoogleAnahtari[] = [];
let cekilme = 0;

async function anahtarBul(no: number): Promise<GoogleAnahtari | undefined> {
  const yas = Date.now() - cekilme;
  const kayitli = anahtarlar.find((a) => a.keyId === no);
  if (yas < ANAHTAR_OMRU_MS && (kayitli || yas < YENIDEN_CEKME_MS)) return kayitli;

  const cevap = await fetch(ANAHTAR_ADRESI);
  if (!cevap.ok) throw new Error(`Google anahtarları alınamadı: ${cevap.status}`);
  anahtarlar = (await cevap.json()).keys;
  cekilme = Date.now();
  return anahtarlar.find((a) => a.keyId === no);
}

/** Supabase bu anahtarları fonksiyona kendisi verir; elle girilmez, koda yazılmaz. */
function gizliAnahtar(): string {
  const yeni = Deno.env.get("SUPABASE_SECRET_KEYS");
  const anahtar = yeni ? JSON.parse(yeni).default : undefined;
  return anahtar ?? Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
}

async function oduluYaz(teklifId: string, kullaniciId: string, islemNo: string): Promise<string> {
  const anahtar = gizliAnahtar();
  const basliklar: Record<string, string> = { "Content-Type": "application/json", apikey: anahtar };
  if (!anahtar.startsWith("sb_secret_")) basliklar.Authorization = `Bearer ${anahtar}`;

  const cevap = await fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/rpc/odul_dogrula`, {
    method: "POST",
    headers: basliklar,
    body: JSON.stringify({ p_teklif_id: teklifId, p_kullanici: kullaniciId, p_islem_no: islemNo }),
  });
  if (!cevap.ok) throw new Error(`odul_dogrula: ${cevap.status} ${await cevap.text()}`);
  return await cevap.json();
}

Deno.serve(async (istek: Request) => {
  if (istek.method !== "GET") return new Response("yalnızca GET", { status: 405 });

  const birimAyari = Deno.env.get("ADMOB_ODULLU_BIRIM");
  if (!birimAyari) {
    console.error("ADMOB_ODULLU_BIRIM ayarlanmamış, ödül yazılmıyor");
    return new Response("ayar eksik", { status: 500 });
  }

  const ayrilan = sorguyuAyir(new URL(istek.url).search.slice(1));
  if (!ayrilan) return new Response("imza yok", { status: 400 });

  try {
    const anahtar = await anahtarBul(ayrilan.anahtarNo);
    if (!anahtar || !(await imzaGecerli(ayrilan.icerik, ayrilan.imza, anahtar))) {
      return new Response("imza geçersiz", { status: 403 });
    }

    // İmza sadece "Google gönderdi" der. Başkasının AdMob hesabındaki birim de Google imzalıdır, o yüzden birim
    // kontrol edilir. AdMob konsolundaki "Adresi doğrula" denemesi de buraya düşer: 200 döner, ödül yazılmaz.
    const bildirim = bildirimiOku(ayrilan.icerik);
    if (!birimBizim(bildirim.reklamBirimi, birimAyari) || !uuidMi(bildirim.teklifId) || !uuidMi(bildirim.kullaniciId)) {
      console.log("Ödül yazılmadı: başka birim ya da teklifsiz bildirim", bildirim.reklamBirimi);
      return new Response("tamam");
    }

    const sonuc = await oduluYaz(bildirim.teklifId, bildirim.kullaniciId, bildirim.islemNo);
    if (sonuc === "gecersiz") console.log("Ödül yazılmadı: teklif geçersiz", bildirim.teklifId);
    return new Response("tamam");
  } catch (hata) {
    // 200 dışında dönünce AdMob bildirimi birkaç kez daha dener
    console.error("Ödül doğrulanamadı", hata);
    return new Response("hata", { status: 500 });
  }
});
