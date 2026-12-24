#!/usr/bin/env node
/**
 * Impor butir bank soal dari berkas JSON ke `bank_soal` (kontrak bagian 4.14). Skrip ini tidak memuat soal: naskah, kunci,
 * dan gambar disimpan di luar repo (repo ini publik).
 *
 *   node functions/scripts/impor-bank-soal.mjs --naskah=<bank.json> --gambar=<folder> --penulis=<email admin> \
 *     --target=emulator|produksi [--proyek=kertas-kosong] [--awalan=to1-pk,to2-pk] [--timpa] [--tulis]
 *
 * Tanpa `--tulis` hanya memeriksa dan melaporkan rencana. Id dokumen tetap (diambil dari naskah), jadi aman diulang:
 * - butir yang belum ada dibuat;
 * - butir yang isinya sama dilewati;
 * - butir yang berbeda hanya ditulis ulang dengan `--timpa`, dan tidak pernah bila isinya sudah disunting orang sesudah impor
 *   terakhir (dibandingkan dengan jejak `<naskah>.jejak-<proyek>.json`).
 *
 * Putusan naskah menentukan status: Layak = disetujui, Diperbaiki dan Diganti = draf, Gagal = perlu_revisi. Gambar ditulis
 * sebagai `![](gbr:nama.png)` di naskah, diunggah ke `bank/{uid}/`, lalu diganti URL unduhannya.
 *
 * Kode keluar: 0 berhasil, 1 ada butir ditolak, 2 opsi atau lingkungan salah.
 */
import { createHash, randomUUID } from "node:crypto";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";
import { cert, initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { getFirestore, Timestamp } from "firebase-admin/firestore";
import { getStorage } from "firebase-admin/storage";
import { periksaBentukDokumen } from "../lib/bimbel/skema.js";
import { idSoalTargetSah, validasiButir } from "../lib/bimbel/banksoal/salin/pemeta.js";

const AKAR = resolve(dirname(fileURLToPath(import.meta.url)), "../..");
const STATUS = { Layak: "disetujui", Diperbaiki: "draf", Diganti: "draf", Gagal: "perlu_revisi" };
const KOLOM_ISI = ["mapel", "tipe", "teks", "opsi", "pernyataan", "labelBs", "kunci", "pembahasan", "stimulus", "kelompok", "tingkat"];

const { values: o } = parseArgs({
  options: {
    naskah: { type: "string" },
    gambar: { type: "string" },
    penulis: { type: "string" },
    target: { type: "string" },
    proyek: { type: "string" },
    awalan: { type: "string" },
    timpa: { type: "boolean", default: false },
    tulis: { type: "boolean", default: false },
  },
  strict: true,
});

function berhenti(pesan) {
  console.error(`impor-bank-soal: ${pesan}`);
  process.exit(2);
}

for (const wajib of ["naskah", "gambar", "penulis", "target"]) if (!o[wajib]) berhenti(`--${wajib} wajib diisi.`);
const adaEmulator = Boolean(process.env.FIRESTORE_EMULATOR_HOST);
let proyek = o.proyek;
let bucketNama;
let app;
if (o.target === "emulator") {
  if (!adaEmulator || !process.env.FIREBASE_AUTH_EMULATOR_HOST || !process.env.FIREBASE_STORAGE_EMULATOR_HOST) {
    berhenti("target emulator butuh emulator Auth, Firestore, dan Storage yang aktif.");
  }
  proyek ??= "demo-kertas-kosong";
  if (!proyek.startsWith("demo-")) berhenti("target emulator hanya untuk proyek demo-*.");
  bucketNama = `${proyek}.appspot.com`;
  app = initializeApp({ projectId: proyek, storageBucket: bucketNama });
} else if (o.target === "produksi") {
  if (adaEmulator) berhenti("target produksi menolak berjalan saat variabel emulator aktif.");
  if (!proyek) berhenti("target produksi wajib --proyek=<id-proyek>.");
  const sa = JSON.parse(readFileSync(join(AKAR, "secrets/firebase-adminsdk.json"), "utf8"));
  if (sa.project_id !== proyek) berhenti(`kredensial untuk proyek ${sa.project_id}, bukan ${proyek}.`);
  bucketNama = JSON.parse(readFileSync(join(AKAR, "apps/portal/env/produksi.json"), "utf8")).FIREBASE_STORAGE_BUCKET;
  app = initializeApp({ credential: cert(sa), storageBucket: bucketNama });
} else berhenti("--target harus emulator atau produksi.");

const db = getFirestore(app);
const bucket = getStorage(app).bucket();
const jalurJejak = `${o.naskah}.jejak-${proyek}.json`;
const jejak = existsSync(jalurJejak) ? JSON.parse(readFileSync(jalurJejak, "utf8")) : { gambar: {}, butir: {} };
const simpanJejak = () => writeFileSync(jalurJejak, `${JSON.stringify(jejak, null, 1)}\n`);

const urut = (v) =>
  Array.isArray(v) ? v.map(urut) : v !== null && typeof v === "object" ? Object.fromEntries(Object.keys(v).sort().map((k) => [k, urut(v[k])])) : v;
const sidik = (dok) => createHash("sha256").update(JSON.stringify(KOLOM_ISI.map((k) => urut(dok[k] ?? null)))).digest("hex").slice(0, 32);

const akun = await getAuth(app).getUserByEmail(o.penulis).catch(() => null);
if (!akun) berhenti("akun penulis tidak ditemukan.");
const profil = await db.doc(`pengguna/${akun.uid}`).get();
if (profil.get("peran") !== "admin") berhenti("akun penulis bukan admin.");
const nama = String(profil.get("nama") ?? "").slice(0, 100);

/** URL unduhan gambar; diunggah sekali, nama berkas memuat sidik isi supaya gambar yang berubah memakai alamat baru. */
async function urlGambar(berkas) {
  const data = readFileSync(join(o.gambar, berkas));
  if (data.length >= 2 * 1024 * 1024) throw new Error(`gambar ${berkas} 2 MB atau lebih`);
  const jenis = data[0] === 0x89 ? "image/png" : data[0] === 0xff ? "image/jpeg" : null;
  if (!jenis) throw new Error(`gambar ${berkas} bukan PNG atau JPEG`);
  const tanda = createHash("sha256").update(data).digest("hex").slice(0, 12);
  const jalur = `bank/${akun.uid}/impor-${tanda}-${berkas.replace(/[^A-Za-z0-9._-]/g, "_")}`;
  if (!jejak.gambar[jalur]) {
    if (!o.tulis) return `https://firebasestorage.googleapis.com/v0/b/${bucketNama}/o/${encodeURIComponent(jalur)}?alt=media`;
    const token = randomUUID();
    await bucket.file(jalur).save(data, { resumable: false, contentType: jenis, metadata: { metadata: { firebaseStorageDownloadTokens: token } } });
    jejak.gambar[jalur] = `https://firebasestorage.googleapis.com/v0/b/${bucketNama}/o/${encodeURIComponent(jalur)}?alt=media&token=${token}`;
    simpanJejak();
  }
  return jejak.gambar[jalur];
}

async function isiGambar(teks) {
  let hasil = teks;
  for (const m of new Set([...teks.matchAll(/\(gbr:([^)]+)\)/g)].map((x) => x[1]))) hasil = hasil.replaceAll(`(gbr:${m})`, `(${await urlGambar(m)})`);
  return hasil;
}

const awalan = o.awalan?.split(",").map((x) => `${x.trim()}-`);
const naskah = JSON.parse(readFileSync(o.naskah, "utf8")).filter((h) => !awalan || awalan.some((a) => h.id.startsWith(a)));
const hitung = { dibuat: 0, ditimpa: 0, sama: 0, berbeda: 0, disunting: 0, ditolak: 0 };
const perStatus = {};

for (const h of naskah) {
  const status = STATUS[h.putusan];
  const isi = {
    mapel: h.mapel,
    tipe: h.tipe,
    teks: await isiGambar(h.teks),
    opsi: await Promise.all(h.opsi.map(async (x) => ({ id: x.id, teks: await isiGambar(x.teks) }))),
    pernyataan: h.pernyataan.map((x) => ({ id: x.id, teks: x.teks })),
    labelBs: h.tipe === "bs" ? h.labelBs : [],
    kunci: h.kunci,
    pembahasan: await isiGambar(h.pembahasan),
    stimulus: h.stimulus ? { judul: h.stimulus.judul, teks: await isiGambar(h.stimulus.teks) } : null,
    kelompok: h.kelompok ?? "",
    tingkat: h.tingkat ?? "",
  };
  const kini = Timestamp.now();
  const dok = {
    ...isi,
    status,
    penulisUid: akun.uid,
    penulisNama: nama,
    programId: null,
    catatanAdmin: status === "disetujui" ? "" : h.catatanAdmin,
    ditinjauOleh: status === "draf" ? null : akun.uid,
    ditinjauPada: status === "draf" ? null : kini,
    dipakaiDi: [],
    dibuat: kini,
    diperbarui: kini,
  };
  const galat = periksaBentukDokumen("bankSoal", dok, h.id);
  const v = validasiButir(dok);
  if (!v.ok) galat.push(v.alasan);
  if (!status) galat.push(`putusan ${h.putusan} tidak dikenal`);
  if (!idSoalTargetSah(h.id)) galat.push("id terlalu panjang");
  if (galat.length > 0) {
    hitung.ditolak++;
    console.error(`DITOLAK ${h.id}: ${galat.join("; ")}`);
    continue;
  }
  perStatus[status] = (perStatus[status] ?? 0) + 1;
  const ref = db.doc(`bank_soal/${h.id}`);
  const lama = await ref.get();
  const baru = sidik(isi);
  if (!lama.exists) {
    hitung.dibuat++;
    if (o.tulis) await ref.create(dok);
  } else {
    const kiniSidik = sidik(lama.data());
    if (kiniSidik === baru) {
      hitung.sama++;
      continue;
    }
    if (jejak.butir[h.id] !== kiniSidik) {
      hitung.disunting++;
      console.log(`DILEWATI ${h.id}: isinya sudah disunting sesudah impor.`);
      continue;
    }
    if (!o.timpa) {
      hitung.berbeda++;
      continue;
    }
    hitung.ditimpa++;
    const { dibuat: _dibuat, dipakaiDi: _dipakaiDi, ...ubah } = dok;
    if (o.tulis) await ref.update(ubah, { lastUpdateTime: lama.updateTime });
  }
  if (o.tulis) {
    jejak.butir[h.id] = baru;
    simpanJejak();
  }
}

console.log(`${o.tulis ? "DITULIS" : "PERIKSA SAJA"} ke ${proyek}: ${naskah.length} butir`, hitung, perStatus);
process.exit(hitung.ditolak > 0 ? 1 : 0);
