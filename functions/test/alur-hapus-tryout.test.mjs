// Tes hapus tryout dan ulang percobaan admin lewat `aturPengerjaan` (A-220). Jalankan lewat `npm run test:emulator`.
import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { deleteApp, initializeApp } from "firebase-admin/app";
import { getFirestore, Timestamp } from "firebase-admin/firestore";
import { getStorage } from "firebase-admin/storage";
import { PROYEK, siapkanAlur } from "./bantu-alur-bimbel.mjs";

const jam = 3_600_000;
let alur, admin, siswa, app, db, bucket;

const hapus = (pemanggil, ujianId) => pemanggil.panggil("aturPengerjaan", { aksi: "hapusTryout", ujianId });
const mulai = (pemanggil, ujianId, subtesId = "pu") => pemanggil.panggil("mulaiSubtes", { ujianId, subtesId });
const berkas = async (ujianId) => (await bucket.getFiles({ prefix: `soal/${ujianId}/` }))[0].map((b) => b.name).sort();

/** Semua dokumen di bawah [ref], juga yang induknya sudah tidak ada. */
async function isi(ref) {
  const hasil = (await ref.get()).exists ? [ref.path] : [];
  for (const koleksi of await ref.listCollections()) for (const d of await koleksi.listDocuments()) hasil.push(...(await isi(d)));
  return hasil.sort();
}

/** Seluruh isi satu tryout: dokumennya, sesi, pengerjaan, dan berkas gambarnya. */
async function potret(ujianId) {
  const sesi = (await db.collection("sesi").listDocuments()).filter((d) => d.id.startsWith(`${ujianId}_`));
  return {
    ujian: await isi(db.doc(`ujian/${ujianId}`)),
    status: (await db.doc(`ujian/${ujianId}`).get()).get("status"),
    sesi: (await Promise.all(sesi.map(isi))).flat().sort(),
    berkas: await berkas(ujianId),
  };
}

/** Tryout satu subtes yang sedang buka, lengkap dengan bacaan, gambar, dan pratinjau skor. */
async function semai(ujianId, lain = {}) {
  await db.doc(`ujian/${ujianId}`).set({
    judul: `Tryout ${ujianId}`,
    status: "terbit",
    buka: Timestamp.fromMillis(Date.now() - jam),
    tutup: Timestamp.fromMillis(Date.now() + jam),
    subtes: [{ id: "pu", nama: "PU", durasiDetik: 1800 }],
    pengaturan: {},
    ...lain,
  });
  await db.doc(`ujian/${ujianId}/soal/pu1`).set({ subtesId: "pu", urutan: 1, tipe: "pg", teks: "?", opsi: [{ id: "a", teks: "A" }, { id: "b", teks: "B" }], kunci: "a" });
  await db.doc(`ujian/${ujianId}/stimulus/bacaan`).set({ subtesId: "pu", judul: "Bacaan", teks: "Teks" });
  await db.doc(`ujian/${ujianId}/olahan/skor`).set({ versi: "v1", skor: [] });
  await bucket.file(`soal/${ujianId}/gambar.png`).save(Buffer.from("isi"), { contentType: "image/png", resumable: false });
}

before(async () => {
  alur = await siapkanAlur();
  admin = await alur.akun("hapus-tryout-admin", { admin: true });
  siswa = await alur.akun("hapus-tryout-siswa");
  app = initializeApp({ projectId: PROYEK, storageBucket: `${PROYEK}.appspot.com` }, "hapus-tryout");
  db = getFirestore(app);
  bucket = getStorage(app).bucket();
});

after(async () => {
  await alur?.bersihkan();
  if (app) await deleteApp(app);
});

test("tryout yang sudah dikerjakan peserta tidak bisa dihapus, dan isinya utuh", async () => {
  await semai("dikerjakan");
  await mulai(admin, "dikerjakan");
  await mulai(siswa, "dikerjakan");
  const sebelum = await potret("dikerjakan");
  assert.equal(sebelum.sesi.length, 4);
  await assert.rejects(hapus(siswa, "dikerjakan"), /Hanya admin/);
  await assert.rejects(hapus(admin, "dikerjakan"), /Tryout yang sudah dikerjakan peserta tidak bisa dihapus\./);
  assert.deepEqual(await potret("dikerjakan"), sebelum);
});

test("tryout yang hanya dicoba admin terhapus beserta semua isinya; tryout lain utuh", async () => {
  // Id tetangga sengaja berawalan sama.
  await semai("coba");
  await semai("coba0");
  await mulai(admin, "coba");
  await mulai(siswa, "coba0");
  const tetangga = await potret("coba0");

  assert.deepEqual(await hapus(admin, "coba"), { dihapus: true });
  assert.deepEqual(await potret("coba"), { ujian: [], status: undefined, sesi: [], berkas: [] });
  assert.deepEqual(await potret("coba0"), tetangga);

  assert.deepEqual(await hapus(admin, "coba"), { dihapus: false }, "panggilan ulang sesudah jawaban pertama hilang di jalan tetap berhasil");
  await assert.rejects(hapus(admin, "../coba"), /Parameter ujianId tidak valid/);
});

test("sesudah tryout ditutup admin tetap bisa mengulang percobaannya sendiri, sedangkan peserta tidak", async () => {
  await semai("ulangi");
  await mulai(admin, "ulangi");
  await mulai(siswa, "ulangi");
  await db.doc("ujian/ulangi").update({ tutup: Timestamp.fromMillis(Date.now() - 10_000) });
  const atur = (uid, aksi) => admin.panggil("aturPengerjaan", { ujianId: "ulangi", uid, subtesId: "pu", aksi, menit: 5 });

  await assert.rejects(atur(siswa.uid, "ulangAwal"), /Perpanjang waktu tutupnya/);
  for (const aksi of ["tambahWaktu", "bukaUlang"]) await assert.rejects(atur(admin.uid, aksi), /Perpanjang waktu tutupnya/);

  await atur(admin.uid, "ulangAwal");
  assert.equal((await db.doc(`sesi/ulangi_${admin.uid}/pengerjaan/pu`).get()).exists, false);
  assert.equal((await mulai(admin, "ulangi")).status, "baru");
  assert.ok((await db.doc(`sesi/ulangi_${siswa.uid}/pengerjaan/pu`).get()).exists);
});
