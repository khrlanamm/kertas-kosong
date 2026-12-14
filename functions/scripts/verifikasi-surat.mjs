#!/usr/bin/env node
/**
 * Catat surat resmi komunitas di `verifikasi/{kode}` (A-178) supaya QR di surat bisa diperiksa di halaman /v portal.
 * Dipakai sampai ada menu admin daftar surat.
 *
 *   node functions/scripts/verifikasi-surat.mjs surat.json             tulis dokumen baru, cetak kode dan URL
 *   node functions/scripts/verifikasi-surat.mjs surat.json --kering    hanya periksa bentuk, tidak menulis
 *   node functions/scripts/verifikasi-surat.mjs --lihat XXXX-XXXX-XXXX baca satu dokumen
 *   node functions/scripts/verifikasi-surat.mjs --cabut XXXX-XXXX-XXXX tandai surat dicabut
 *
 * surat.json: { "nomor", "terbit" (YYYY-MM-DD), "jenisSurat", "hal", "tujuan", "kegiatan", "lampiran"?, "penandaTangan" }
 * Butuh `npm run build` di functions lebih dulu. Kredensial: secrets/firebase-adminsdk.json (tidak masuk git).
 */
import { randomBytes } from "node:crypto";
import { readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { cert, initializeApp } from "firebase-admin/app";
import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { buatKode, formatKode, normalkanKode, urlVerifikasi } from "../lib/bimbel/sertifikat/murni.js";
import { KOLEKSI, periksaBentukDokumen } from "../lib/bimbel/skema.js";

const argumen = process.argv.slice(2);
const kering = argumen.includes("--kering");

function db() {
  const akar = resolve(dirname(fileURLToPath(import.meta.url)), "../..");
  const sa = JSON.parse(readFileSync(join(akar, "secrets/firebase-adminsdk.json"), "utf8"));
  initializeApp({ credential: cert(sa) });
  return getFirestore();
}

function kodeDari(teks) {
  const k = normalkanKode(teks);
  if (!k) {
    console.error(`Kode tidak sah: ${teks}`);
    process.exit(1);
  }
  return k;
}

const iLihat = argumen.indexOf("--lihat");
const iCabut = argumen.indexOf("--cabut");
if (iLihat >= 0 || iCabut >= 0) {
  const kode = kodeDari(argumen[(iLihat >= 0 ? iLihat : iCabut) + 1] ?? "");
  const ref = db().collection(KOLEKSI.verifikasi).doc(kode);
  const snap = await ref.get();
  if (!snap.exists || snap.get("jenis") !== "surat") {
    console.error(`Tidak ada surat dengan kode ${formatKode(kode)}.`);
    process.exit(1);
  }
  if (iCabut >= 0) {
    await ref.update({ status: "dicabut", dicabutPada: FieldValue.serverTimestamp() });
    console.log(`Surat ${formatKode(kode)} dicabut.`);
  } else {
    console.log(JSON.stringify({ kode: formatKode(kode), url: urlVerifikasi(kode), ...snap.data() }, null, 2));
  }
  process.exit(0);
}

const berkas = argumen.find((a) => !a.startsWith("--"));
if (!berkas) {
  console.error("Pakai: verifikasi-surat.mjs surat.json [--kering] | --lihat KODE | --cabut KODE");
  process.exit(1);
}
const m = JSON.parse(readFileSync(berkas, "utf8"));
const dok = {
  jenis: "surat",
  nomor: m.nomor,
  nama: m.tujuan,
  peranLabel: m.jenisSurat,
  judulProgram: m.kegiatan,
  periode: "",
  keterangan: m.hal,
  terbit: m.terbit,
  status: "aktif",
  dicabutPada: null,
  ...(m.lampiran ? { lampiran: m.lampiran } : {}),
  penandaTangan: m.penandaTangan,
};
const kode = buatKode(randomBytes(8));
const galat = periksaBentukDokumen("verifikasi", dok, kode);
if (galat.length) {
  console.error("Data surat tidak sah:\n- " + galat.join("\n- "));
  process.exit(1);
}
if (kering) {
  console.log("Bentuk sah (kering, tidak menulis):");
  console.log(JSON.stringify(dok, null, 2));
  process.exit(0);
}
// create() gagal bila kode kebetulan sudah dipakai, jadi tidak pernah menimpa sertifikat atau surat lain.
await db().collection(KOLEKSI.verifikasi).doc(kode).create(dok);
console.log(JSON.stringify({ kode: formatKode(kode), url: urlVerifikasi(kode) }));
