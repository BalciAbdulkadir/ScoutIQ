// Çalıştırma (repo kökünden): node --test supabase/functions/odul-dogrula/imza_test.ts
import assert from "node:assert/strict";
import { createSign, generateKeyPairSync } from "node:crypto";
import { test } from "node:test";
import { bildirimiOku, birimBizim, derdenHama, imzaGecerli, sorguyuAyir, uuidMi } from "./imza.ts";

function anahtarCifti() {
  const { publicKey, privateKey } = generateKeyPairSync("ec", { namedCurve: "P-256" });
  const base64 = publicKey.export({ type: "spki", format: "der" }).toString("base64");
  return { privateKey, anahtar: { keyId: 1, base64 } };
}

const { privateKey, anahtar } = anahtarCifti();
const imzala = (metin: string) => createSign("SHA256").update(metin).sign(privateKey).toString("base64url");
const icerik = "ad_network=5450213213286189855&ad_unit=2747237135" +
  "&custom_data=11111111-2222-3333-4444-555555555555&reward_amount=1&reward_item=Reward&timestamp=1507770365237823" +
  "&transaction_id=abc123&user_id=66666666-7777-8888-9999-000000000000";

test("geçerli imza kabul edilir, alanlar okunur", async () => {
  // DER'de r ve s'nin başındaki sıfır baytı imzadan imzaya değişir; hepsi denensin diye çok imza
  for (let i = 0; i < 300; i++) {
    const ayrilan = sorguyuAyir(`${icerik}&signature=${imzala(icerik)}&key_id=1`);
    assert.ok(ayrilan);
    assert.equal(ayrilan.anahtarNo, 1);
    assert.equal(await imzaGecerli(ayrilan.icerik, ayrilan.imza, anahtar), true);
  }
  assert.deepEqual(bildirimiOku(icerik), {
    reklamBirimi: "2747237135",
    teklifId: "11111111-2222-3333-4444-555555555555",
    kullaniciId: "66666666-7777-8888-9999-000000000000",
    islemNo: "abc123",
  });
});

test("değiştirilmiş içerik ve başka anahtar reddedilir", async () => {
  const imza = imzala(icerik);
  assert.equal(await imzaGecerli(icerik.replace("abc123", "abc124"), imza, anahtar), false);
  assert.equal(await imzaGecerli(icerik, imza, anahtarCifti().anahtar), false);
  assert.equal(await imzaGecerli(icerik, "AAAA", anahtar), false);
});

test("çözülmüş sorgu üzerinden atılan imza da geçer", async () => {
  const kodlu = "ad_unit=1&reward_item=Ek%20s%C3%BCre&transaction_id=x";
  assert.equal(await imzaGecerli(kodlu, imzala(decodeURIComponent(kodlu)), anahtar), true);
});

test("imzadan sonra ya da imza yerine eklenen parametre reddedilir", () => {
  const imza = imzala(icerik);
  assert.equal(sorguyuAyir(icerik), null);
  assert.equal(sorguyuAyir(`${icerik}&signature=${imza}&key_id=1&user_id=baska`), null);
  assert.equal(sorguyuAyir(`${icerik}&signature=${imza}&user_id=baska&key_id=1`), null);
  assert.equal(sorguyuAyir(`${icerik}&signature=${imza}&key_id=1&signature=${imza}&key_id=1`), null);
  assert.equal(sorguyuAyir(""), null);
});

test("bozuk DER null döner", () => {
  assert.equal(derdenHama(new Uint8Array()), null);
  assert.equal(derdenHama(new Uint8Array([0x30, 6, 2, 1, 1, 2, 9, 1])), null);
});

test("sadece kendi birimimiz", () => {
  assert.equal(birimBizim("2747237135", "ca-app-pub-123/2747237135"), true);
  assert.equal(birimBizim("2747237135", "111, 2747237135"), true);
  assert.equal(birimBizim("999", "ca-app-pub-123/2747237135"), false);
  assert.equal(birimBizim("", ""), false);
});

test("uuid biçimi", () => {
  assert.equal(uuidMi("11111111-2222-3333-4444-555555555555"), true);
  assert.equal(uuidMi("SAMPLE_CUSTOM_DATA"), false);
});
