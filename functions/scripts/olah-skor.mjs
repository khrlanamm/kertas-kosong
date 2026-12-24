#!/usr/bin/env node
/**
 * Olah ulang skor tryout yang ditahan admin ("Tahan untuk developer", A-189). Skrip ini hanya menulis pratinjau baru; peserta
 * baru melihat skornya setelah admin memeriksa dan menekan Terbitkan skor.
 *
 *   node functions/scripts/olah-skor.mjs --ujian=<id> --target=emulator|produksi [--proyek=kertas-kosong] <pekerjaan> [--tulis]
 *
 * Pekerjaan (pilih satu):
 *   --ambil=<berkas.json>       simpan matriks jawaban tanpa nama (kode peserta sama dengan pratinjau) beserta catatan admin
 *   --tanpa-soal=<id,id>        hitung ulang dengan soal itu dianulir untuk semua peserta
 *   --masuk=<berkas.json>       pakai skor hasil olahan sendiri: { "versi": "...", "skor": { "<subtesId>": { "P001": 512.3 } } }
 *
 * `--tanpa-soal` dan `--masuk` wajib --catatan="..." (tampil ke admin), dan tanpa `--tulis` hanya melaporkan hasilnya.
 * `versi` di berkas masuk harus sama dengan pratinjau yang sekarang, supaya kode peserta tidak tertukar.
 *
 * `--tanpa-soal` selalu menghitung dari jawaban asli: sebutkan SEMUA soal yang dianulir, juga yang dianulir sebelumnya.
 *
 * Skrip memakai hasil kompilasi di functions/lib, jadi jalankan `npm --prefix functions run build` dulu.
 *
 * Kode keluar: 0 berhasil, 1 data ditolak, 2 opsi atau lingkungan salah.
 */
import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";
import { cert, initializeApp } from "firebase-admin/app";
import { getFirestore } from "firebase-admin/firestore";
import { idDokumen } from "../lib/akses.js";
import { pakaiSkorLuar } from "../lib/olahSkor.js";
import { bacaMatriks, batalkanSoal, denganKunciSkor, matriksBerubah, matriksTanpaNama, olahMatriks, refOlahan, sapuOlahan, susunOlahan } from "../lib/skorTryout.js";

const AKAR = resolve(dirname(fileURLToPath(import.meta.url)), "../..");

const { values: o } = parseArgs({
  options: {
    ujian: { type: "string" },
    target: { type: "string" },
    proyek: { type: "string" },
    ambil: { type: "string" },
    "tanpa-soal": { type: "string" },
    masuk: { type: "string" },
    catatan: { type: "string" },
    tulis: { type: "boolean", default: false },
  },
  strict: true,
});

function berhenti(pesan, kode = 2) {
  console.error(`olah-skor: ${pesan}`);
  process.exit(kode);
}

if (!o.ujian) berhenti("--ujian wajib diisi.");
if ([o.ambil, o["tanpa-soal"], o.masuk].filter(Boolean).length !== 1) berhenti("pilih satu: --ambil, --tanpa-soal, atau --masuk.");
const catatan = (o.catatan ?? "").trim();
if (!o.ambil && (catatan === "" || catatan.length > 500)) berhenti("--catatan wajib diisi, maksimal 500 karakter.");

const adaEmulator = Boolean(process.env.FIRESTORE_EMULATOR_HOST);
let app;
if (o.target === "emulator") {
  if (!adaEmulator) berhenti("target emulator butuh emulator Firestore yang aktif.");
  const proyek = o.proyek ?? "demo-kertas-kosong";
  if (!proyek.startsWith("demo-")) berhenti("target emulator hanya untuk proyek demo-*.");
  app = initializeApp({ projectId: proyek });
} else if (o.target === "produksi") {
  if (adaEmulator) berhenti("target produksi menolak berjalan saat variabel emulator aktif.");
  if (!o.proyek) berhenti("target produksi wajib --proyek=<id-proyek>.");
  const sa = JSON.parse(readFileSync(join(AKAR, "secrets/firebase-adminsdk.json"), "utf8"));
  if (sa.project_id !== o.proyek) berhenti(`kredensial untuk proyek ${sa.project_id}, bukan ${o.proyek}.`);
  app = initializeApp({ credential: cert(sa) });
} else berhenti("--target harus emulator atau produksi.");

const db = getFirestore(app);
const ujianId = idDokumen(o.ujian, "ujian");
const ujian = (await db.doc(`ujian/${ujianId}`).get()).data();
if (!ujian) berhenti("tryout tidak ditemukan.", 1);
const kini = (await refOlahan(db, ujianId).get()).data();
if (!kini) berhenti("belum ada pratinjau. Admin perlu menekan Hitung skor dulu.", 1);
const matriks = await bacaMatriks(db, ujianId, ujian, Date.now());
if (matriks.berjalanSampai !== null || matriksBerubah(matriks, kini)) {
  berhenti("kunci atau jawaban berubah sejak pratinjau dibuat. Admin perlu menekan Hitung ulang skor dulu.", 1);
}

if (o.ambil) {
  const isi = { ujianId, judul: ujian.judul, keadaan: kini.keadaan, catatanTahan: kini.catatanTahan, ...matriksTanpaNama(matriks, kini) };
  writeFileSync(o.ambil, `${JSON.stringify(isi, null, 1)}\n`, { flag: "wx" });
  console.log(`${isi.baris.length} peserta, ${isi.soal.length} soal disimpan di ${o.ambil}.`);
  process.exit(0);
}

let olahan;
try {
  if (o.masuk) {
    const berkas = JSON.parse(readFileSync(o.masuk, "utf8"));
    if (berkas.versi !== kini.versi) throw new RangeError("versi berkas berbeda dari pratinjau sekarang. Ambil matriksnya lagi.");
    olahan = pakaiSkorLuar(kini, berkas.skor ?? {});
  } else {
    if (kini.sumber === "developer") console.log(`Catatan: hasil developer sebelumnya ("${kini.catatanSumber}") tidak ikut; perhitungan ini mulai dari jawaban asli.`);
    olahan = olahMatriks(batalkanSoal(matriks, o["tanpa-soal"].split(",").map((x) => x.trim())));
  }
} catch (galat) {
  berhenti(galat.message, 1);
}

for (const s of olahan.subtes) {
  const r = s.skor;
  console.log(`${s.id}: ${s.model}, ${s.peserta} peserta, KR-20 ${s.kr20 ?? "-"}, ${r ? `rata-rata ${r.rata}, ${r.min} sampai ${r.maks}` : "tanpa skor skala"}`);
}
console.log(`Status ${olahan.status}, ${olahan.peringatan.length} peringatan, ${olahan.bisaTerbit ? "bisa" : "TIDAK bisa"} diterbitkan.`);
if (!o.tulis) {
  console.log("Belum ditulis. Tambahkan --tulis untuk menjadikannya pratinjau.");
  process.exit(0);
}
await denganKunciSkor(db, ujianId, async () => {
  await db.runTransaction(async (tx) => {
    const terkini = (await tx.get(refOlahan(db, ujianId))).data();
    if (terkini?.versi !== kini.versi) throw new Error("pratinjau berubah selagi skrip berjalan. Ulangi.");
    tx.set(refOlahan(db, ujianId), susunOlahan(olahan, matriks, { oleh: "developer", sumber: "developer", catatanSumber: catatan, terbit: terkini.terbit }));
  });
  await sapuOlahan(db, ujianId);
}).catch((galat) => berhenti(galat.message, 1));
console.log("Pratinjau baru ditulis. Admin perlu memeriksa dan menerbitkannya.");
