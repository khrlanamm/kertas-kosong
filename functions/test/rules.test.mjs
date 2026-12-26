// Tes aturan Firestore. Jalankan lewat `npm run test:emulator` (butuh emulator Firestore).
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { after, before, beforeEach, test } from "node:test";
import { assertFails, assertSucceeds, initializeTestEnvironment } from "@firebase/rules-unit-testing";
import { collection, collectionGroup, deleteDoc, deleteField, doc, getDoc, getDocs, serverTimestamp, setDoc, updateDoc, Timestamp } from "firebase/firestore";

let env;

const profil = (email, peran = "siswa") => ({
  nama: "Adik Pejuang",
  email,
  peran,
  sekolah: "SMAN 1 Sukodadi",
  kelas: "XII",
  kota: "Lamongan",
  setujuData: true,
  dibuat: serverTimestamp(),
  diperbarui: serverTimestamp(),
});

/** Perubahan profil seperti yang dikirim portal: selalu dengan waktu server, jadi penolakan di bawah ini karena isinya. */
const perubahan = (isi) => ({ ...isi, diperbarui: serverTimestamp() });

before(async () => {
  const [host, port] = process.env.FIRESTORE_EMULATOR_HOST.split(":");
  env = await initializeTestEnvironment({
    projectId: "demo-kertas-kosong",
    firestore: { rules: readFileSync(new URL("../../firestore.rules", import.meta.url), "utf8"), host, port: Number(port) },
  });
});

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, "pengguna/admin1"), profil("admin@contoh.id", "admin"));
    await setDoc(doc(db, "pengguna/siswa2"), profil("siswa2@contoh.id"));
    await setDoc(doc(db, "ujian/u1"), { judul: "Tryout 1", status: "terbit" });
    await setDoc(doc(db, "ujian/u2"), { judul: "Draf", status: "draf" });
    await setDoc(doc(db, "ujian/u1/soal/s1"), { teks: "?", kunci: "a" });
    await setDoc(doc(db, "sesi/u1_siswa1"), { uid: "siswa1", ujianId: "u1" });
    await setDoc(doc(db, "sesi/u1_siswa1/pengerjaan/pu"), {
      uid: "siswa1",
      soalIds: ["s1", "s2"],
      jawaban: {},
      ragu: {},
      selesai: false,
      batas: Timestamp.fromMillis(Date.now() + 60_000),
    });
    await setDoc(doc(db, "sesi/u1_siswa1/pengerjaan/ppu"), {
      uid: "siswa1",
      soalIds: ["s3"],
      jawaban: {},
      ragu: {},
      selesai: false,
      batas: Timestamp.fromMillis(Date.now() - 60_000),
    });
  });
});

after(async () => {
  await env?.cleanup();
});

const siswa = () => env.authenticatedContext("siswa1", { email: "siswa1@contoh.id" }).firestore();
const admin = () => env.authenticatedContext("admin1", { email: "admin@contoh.id", email_verified: true }).firestore();

test("pengguna baru hanya bisa membuat profilnya sendiri sebagai siswa", async () => {
  await assertSucceeds(setDoc(doc(siswa(), "pengguna/siswa1"), profil("siswa1@contoh.id")));
  await env.clearFirestore();
  await assertFails(setDoc(doc(siswa(), "pengguna/siswa1"), profil("siswa1@contoh.id", "admin")));
  await assertFails(setDoc(doc(siswa(), "pengguna/orang-lain"), profil("siswa1@contoh.id")));
  await assertFails(setDoc(doc(siswa(), "pengguna/siswa1"), { ...profil("siswa1@contoh.id"), setujuData: false }));
  await assertFails(setDoc(doc(siswa(), "pengguna/siswa1"), profil("palsu@contoh.id")));
});

test("profil menyimpan persetujuan orang tua; kunci lama dan penanda foto ditolak", async () => {
  const db = env.authenticatedContext("siswa3", { email: "siswa3@contoh.id" }).firestore();
  const ref = doc(db, "pengguna/siswa3");
  await assertSucceeds(setDoc(ref, { ...profil("siswa3@contoh.id"), setujuWali: true, versiPersetujuan: "2026-12-08" }));
  await assertFails(updateDoc(ref, perubahan({ wali: { nama: "Ibu", noHp: "081211112222" } })));
  await assertFails(updateDoc(ref, perubahan({ setujuWali: "ya" })));
  await assertFails(updateDoc(ref, perubahan({ adaFoto: true })));
});

test("waktu persetujuan profil hanya diisi waktu server dan tidak bisa dihapus; profil tanpa kolom itu tetap bisa disimpan", async () => {
  const ref = doc(siswa(), "pengguna/siswa1");
  const baru = profil("siswa1@contoh.id");
  await assertFails(setDoc(ref, { ...baru, setujuPada: Timestamp.fromMillis(Date.now() - 86_400_000) }));
  await assertFails(setDoc(ref, { ...baru, setujuPada: null }));
  // Akun lama dan portal lama tidak mengirimnya; kolomnya bisa menyusul.
  await assertSucceeds(setDoc(ref, baru));
  await assertSucceeds(updateDoc(ref, perubahan({ kota: "Gresik" })));
  await assertFails(updateDoc(ref, perubahan({ setujuPada: Timestamp.fromMillis(Date.now() - 86_400_000) })));
  await assertSucceeds(updateDoc(ref, perubahan({ setujuPada: serverTimestamp() })));
  const pada = (await getDoc(ref)).data().setujuPada;
  await assertSucceeds(updateDoc(ref, perubahan({ kota: "Lamongan" })));
  assert.deepEqual((await getDoc(ref)).data().setujuPada, pada);
  await assertFails(updateDoc(ref, perubahan({ setujuPada: deleteField() })));
  await assertFails(updateDoc(doc(admin(), "pengguna/siswa1"), perubahan({ setujuPada: serverTimestamp() })));
  await assertSucceeds(updateDoc(ref, perubahan({ setujuPada: serverTimestamp() })));

  await env.clearFirestore();
  await assertSucceeds(setDoc(ref, { ...baru, setujuPada: serverTimestamp() }));
});

test("siswa tidak bisa menaikkan perannya, admin bisa mengatur peran", async () => {
  await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), "pengguna/siswa1"), profil("siswa1@contoh.id")));
  await assertFails(updateDoc(doc(siswa(), "pengguna/siswa1"), perubahan({ peran: "admin" })));
  await assertSucceeds(updateDoc(doc(siswa(), "pengguna/siswa1"), perubahan({ nama: "Nama Baru" })));
  await assertFails(getDoc(doc(siswa(), "pengguna/siswa2")));
  await assertSucceeds(updateDoc(doc(admin(), "pengguna/siswa2"), perubahan({ peran: "admin" })));
  await assertFails(updateDoc(doc(admin(), "pengguna/siswa2"), perubahan({ nama: "Diubah admin" })));
});

test("admin yang emailnya belum diverifikasi belum punya hak admin (A-222)", async () => {
  const db = env.authenticatedContext("admin1", { email: "admin@contoh.id", email_verified: false }).firestore();
  // Profil sendiri tetap terbaca: portal memerlukannya untuk menampilkan layar verifikasi email.
  await assertSucceeds(getDoc(doc(db, "pengguna/admin1")));
  await assertFails(getDoc(doc(db, "pengguna/siswa2")));
  await assertFails(getDocs(collection(db, "pengguna")));
  await assertFails(getDocs(collectionGroup(db, "pendaftar")));
  await assertFails(updateDoc(doc(db, "pengguna/siswa2"), perubahan({ peran: "admin" })));
  await assertFails(getDoc(doc(db, "ujian/u1/soal/s1")));
  await assertFails(getDoc(doc(db, "ujian/u2")));
  await assertFails(getDoc(doc(db, "sesi/u1_siswa1")));
});

test("soal dan kunci hanya bisa dibaca admin", async () => {
  await assertFails(getDoc(doc(siswa(), "ujian/u1/soal/s1")));
  await assertSucceeds(getDoc(doc(admin(), "ujian/u1/soal/s1")));
});

test("soal tryout diperbarui admin tanpa urutan; yang sudah dihapus tidak hidup lagi (A-227)", async () => {
  const ada = doc(admin(), "ujian/u1/soal/ubah-1");
  await assertSucceeds(setDoc(ada, { teks: "?", kunci: { pg: "a" }, urutan: 3 }));
  await assertSucceeds(updateDoc(ada, { teks: "baru", kunci: { pg: "b" } }));
  assert.deepEqual((await getDoc(ada)).data(), { teks: "baru", kunci: { pg: "b" }, urutan: 3 });
  await assertFails(updateDoc(doc(siswa(), "ujian/u1/soal/ubah-1"), { teks: "x" }));
  await assertSucceeds(deleteDoc(ada));
  await assert.rejects(updateDoc(ada, { teks: "hidup lagi" }), { code: "not-found" });
  assert.equal((await getDoc(ada)).exists(), false);
});

test("siswa hanya melihat ujian yang sudah terbit dan tidak bisa mengubahnya", async () => {
  await assertSucceeds(getDoc(doc(siswa(), "ujian/u1")));
  await assertFails(getDoc(doc(siswa(), "ujian/u2")));
  await assertFails(updateDoc(doc(siswa(), "ujian/u1"), { judul: "Diretas" }));
  await assertSucceeds(updateDoc(doc(admin(), "ujian/u1"), { judul: "Tryout 1 (revisi)" }));
});

test("sesi ditulis server; peserta hanya membaca miliknya", async () => {
  await assertSucceeds(getDoc(doc(siswa(), "sesi/u1_siswa1")));
  await assertFails(updateDoc(doc(siswa(), "sesi/u1_siswa1"), { totalBenar: 999 }));
  const lain = env.authenticatedContext("siswa2", { email: "siswa2@contoh.id" }).firestore();
  await assertFails(getDoc(doc(lain, "sesi/u1_siswa1")));
});

test("pengerjaan yang belum ada hanya bisa dibaca pemilik sesinya dan admin (A-222)", async () => {
  const belumAda = "sesi/u1_siswa1/pengerjaan/pm";
  // Halaman tryout memantau pengerjaannya sendiri, juga sesudah admin menghapusnya lewat Ulang dari awal.
  await assertSucceeds(getDoc(doc(siswa(), belumAda)));
  await assertSucceeds(getDoc(doc(siswa(), "sesi/u1_siswa1/pengerjaan/pu")));
  await assertSucceeds(getDoc(doc(admin(), belumAda)));
  await assertSucceeds(getDoc(doc(admin(), "sesi/u1_siswa1/pengerjaan/pu")));

  const akun = (uid) => env.authenticatedContext(uid, { email: `${uid}@contoh.id`, email_verified: true }).firestore();
  for (const lain of ["siswa2", "1", "iswa1"]) {
    // "1" dan "iswa1" adalah akhiran uid pemiliknya: uid harus cocok utuh sesudah garis bawah.
    await assertFails(getDoc(doc(akun(lain), belumAda)));
    await assertFails(getDoc(doc(akun(lain), "sesi/u1_siswa1/pengerjaan/pu")));
  }
  await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), belumAda)));
});

test("jawaban hanya bisa disimpan selama waktu subtes berjalan", async () => {
  const ref = doc(siswa(), "sesi/u1_siswa1/pengerjaan/pu");
  await assertSucceeds(updateDoc(ref, { "jawaban.s1": "a", "ragu.s2": true }));
  await assertFails(updateDoc(ref, { "jawaban.soal-lain": "a" }));
  await assertFails(updateDoc(ref, { batas: Timestamp.fromMillis(Date.now() + 3_600_000) }));
  await assertFails(updateDoc(ref, { selesai: true }));
  await assertFails(updateDoc(ref, { aturanIsian: 2 }));
  await assertFails(updateDoc(doc(siswa(), "sesi/u1_siswa1/pengerjaan/ppu"), { "jawaban.s3": "a" }));

  const lain = env.authenticatedContext("siswa2", { email: "siswa2@contoh.id" }).firestore();
  await assertFails(updateDoc(doc(lain, "sesi/u1_siswa1/pengerjaan/pu"), { "jawaban.s1": "b" }));

  const tersimpan = await getDoc(ref);
  assert.equal(tersimpan.get("jawaban").s1, "a");
});
