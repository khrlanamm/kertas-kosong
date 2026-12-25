// Tes verifikasi email, hapus akun, dan hapus data pendaftar. Jalankan lewat `npm run test:emulator`.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { after, before, test } from "node:test";
import { initializeTestEnvironment } from "@firebase/rules-unit-testing";
import { signInWithEmailAndPassword } from "firebase/auth";
import { doc, getDoc, serverTimestamp, setDoc, Timestamp, updateDoc } from "firebase/firestore";
import { buatKlien, daftarAkun, FOTO, tandaiTerverifikasi, tutupKlien, unggahFoto } from "./bantu.mjs";
import { pendaftaranTerbuka, profilLengkap, setuju } from "./bantu-profil.mjs";

const PROJECT = "demo-kertas-kosong";
const jam = 3_600_000;
const aplikasi = [];
let env, admin;

const seed = (fn) => env.withSecurityRulesDisabled((ctx) => fn(ctx.firestore()));
const baca = async (jalur) => {
  let hasil;
  await seed(async (db) => {
    hasil = (await getDoc(doc(db, jalur))).data();
  });
  return hasil;
};

const dataPendaftaran = { setuju: setuju("seminar") };
const profil = profilLengkap();

before(async () => {
  const [host, port] = process.env.FIRESTORE_EMULATOR_HOST.split(":");
  env = await initializeTestEnvironment({
    projectId: PROJECT,
    firestore: { rules: readFileSync(new URL("../../firestore.rules", import.meta.url), "utf8"), host, port: Number(port) },
  });
  await env.clearFirestore();
  admin = buatKlien(PROJECT, "akun-admin", aplikasi);
  const uidAdmin = await daftarAkun(PROJECT, admin, `akun-a${Date.now()}@contoh.id`);
  await seed(async (db) => {
    await setDoc(doc(db, `pengguna/${uidAdmin}`), { peran: "admin" }, { merge: true });
    const buka = Timestamp.fromMillis(Date.now() - jam);
    const tutup = Timestamp.fromMillis(Date.now() + jam);
    await setDoc(doc(db, "program/sem"), { jenis: "seminar", judul: "Seminar", status: "terbit", buka, tutup, seleksi: "otomatis", pendaftaran: pendaftaranTerbuka(), jumlahPendaftar: 0 });
    await setDoc(doc(db, "ujian/to"), {
      judul: "Tryout",
      status: "terbit",
      buka,
      tutup,
      subtes: [{ id: "pu", nama: "PU", durasiDetik: 600 }],
      pengaturan: { tampilkanHasil: "segera" },
    });
    await setDoc(doc(db, "ujian/to/soal/s1"), { subtesId: "pu", urutan: 1, tipe: "pg", teks: "?", opsi: [{ id: "a", teks: "A" }, { id: "b", teks: "B" }], kunci: "a" });
  });
});

after(async () => {
  await tutupKlien(aplikasi);
  await env?.cleanup();
});

test("akun email harus terverifikasi sebelum mendaftar atau mengerjakan tryout", async () => {
  const k = buatKlien(PROJECT, "akun-belum", aplikasi);
  await daftarAkun(PROJECT, k, `akun-b${Date.now()}@contoh.id`, { terverifikasi: false });
  await assert.rejects(k.panggil("daftarProgram", { programId: "sem", data: dataPendaftaran }), /Verifikasi email/);
  await assert.rejects(k.panggil("mulaiSubtes", { ujianId: "to", subtesId: "pu" }), /Verifikasi email/);

  await tandaiTerverifikasi(PROJECT, k.auth.currentUser);
  await unggahFoto(k);
  assert.equal((await k.panggil("daftarProgram", { programId: "sem", data: dataPendaftaran })).status, "diterima");
  await k.panggil("batalDaftarProgram", { programId: "sem" });
});

test("hapus akun menghapus profil, pendaftaran, hasil tryout, dan akun masuk", async () => {
  const k = buatKlien(PROJECT, "akun-hapus", aplikasi);
  const email = `akun-h${Date.now()}@contoh.id`;
  const uid = await daftarAkun(PROJECT, k, email);
  await k.panggil("daftarProgram", { programId: "sem", data: dataPendaftaran });
  await k.panggil("mulaiSubtes", { ujianId: "to", subtesId: "pu" });
  assert.equal((await baca("program/sem")).jumlahPendaftar, 1);

  assert.deepEqual(await k.panggil("hapusAkunSaya", {}), { dihapus: true });

  assert.equal(await baca(`pengguna/${uid}`), undefined);
  assert.equal(await baca(`program/sem/pendaftar/${uid}`), undefined);
  assert.equal(await baca(`sesi/to_${uid}`), undefined);
  assert.equal(await baca(`sesi/to_${uid}/pengerjaan/pu`), undefined);
  assert.equal((await baca("program/sem")).jumlahPendaftar, 0);
  await assert.rejects(signInWithEmailAndPassword(k.auth, email, "rahasia123"), /user-not-found|invalid-credential/);
});

test("sesudah akun dihapus, perangkat lain yang masih masuk tidak bisa membuat lagi profil, foto, atau pendaftaran (A-219)", async () => {
  const [satu, dua] = [buatKlien(PROJECT, "akun-dua-a", aplikasi), buatKlien(PROJECT, "akun-dua-b", aplikasi)];
  const email = `akun-d${Date.now()}@contoh.id`;
  const uid = await daftarAkun(PROJECT, satu, email);
  await signInWithEmailAndPassword(dua.auth, email, "rahasia123");
  const program = { ...(await baca("program/sem")), judul: "Seminar dua perangkat", jumlahPendaftar: 0 };
  await seed((db) => setDoc(doc(db, "program/sem-dua"), program));

  assert.deepEqual(await satu.panggil("hapusAkunSaya", {}), { dihapus: true });

  // Token perangkat kedua masih berlaku: ditolak karena akunnya sudah dihapus, bukan karena tokennya.
  await assert.rejects(
    setDoc(doc(dua.db, `pengguna/${uid}`), { ...profil, email, peran: "siswa", dibuat: serverTimestamp(), diperbarui: serverTimestamp() }),
    { code: "permission-denied" },
  );
  await assert.rejects(dua.panggil("ambilFoto", { aksi: "akunSimpan", foto: FOTO }), /Lengkapi profil terlebih dahulu/);
  await assert.rejects(dua.panggil("daftarProgram", { programId: "sem-dua", data: dataPendaftaran }), /Lengkapi profil terlebih dahulu/);

  assert.equal(await baca(`pengguna/${uid}`), undefined);
  assert.deepEqual(await dua.panggil("ambilFoto", { aksi: "akun" }), { ada: false });
  assert.equal(await baca(`program/sem-dua/pendaftar/${uid}`), undefined);
  assert.equal((await baca("program/sem-dua")).jumlahPendaftar, 0);
  assert.deepEqual(Object.keys(await baca(`akunDihapus/${uid}`)), ["pada"], "penanda hanya memuat waktu penghapusan");

  // Orang yang sama boleh mendaftar lagi dengan email yang sama: akunnya baru.
  const lagi = buatKlien(PROJECT, "akun-dua-c", aplikasi);
  assert.notEqual(await daftarAkun(PROJECT, lagi, email), uid);
});

test("akun admin tidak bisa menghapus dirinya sendiri", async () => {
  await assert.rejects(admin.panggil("hapusAkunSaya", {}), /Akun admin/);
});

test("data pendaftar dihapus admin setelah pendaftaran ditutup; data di profil tetap sampai akun dihapus (A-148)", async () => {
  const k = buatKlien(PROJECT, "akun-retensi", aplikasi);
  const uid = await daftarAkun(PROJECT, k, `akun-r${Date.now()}@contoh.id`);
  await k.panggil("daftarProgram", { programId: "sem", data: dataPendaftaran });
  assert.equal((await baca(`program/sem/pendaftar/${uid}`)).data.alamat, profil.alamat);

  await assert.rejects(k.panggil("hapusPendaftarProgram", { programId: "sem" }), /Hanya admin/);
  await assert.rejects(admin.panggil("hapusPendaftarProgram", { programId: "sem" }), /setelah pendaftaran ditutup/);

  await seed((db) => updateDoc(doc(db, "program/sem"), { tutup: Timestamp.fromMillis(Date.now() - 1000) }));
  assert.deepEqual(await admin.panggil("hapusPendaftarProgram", { programId: "sem" }), { dihapus: 1 });

  assert.equal(await baca(`program/sem/pendaftar/${uid}`), undefined);
  assert.equal((await baca("program/sem")).jumlahPendaftar, 0);
  assert.ok((await baca("program/sem")).dataDihapus, "penanda data dihapus terisi");
  const tersimpan = await baca(`pengguna/${uid}`);
  for (const kunci of ["nama", "alamat", "noHp", "minat"]) assert.deepEqual(tersimpan[kunci], profil[kunci], kunci);

  // Hapus akun menghapus dokumen profil utuh, termasuk data pendaftaran di profil.
  assert.deepEqual(await k.panggil("hapusAkunSaya", {}), { dihapus: true });
  assert.equal(await baca(`pengguna/${uid}`), undefined);
});

test("hapusPendaftarProgram: tanggal tutup yang kosong memberi galat yang jelas, bukan galat internal", async () => {
  await seed((db) => setDoc(doc(db, "program/sem-tanpa-tutup"), { jenis: "seminar", judul: "Seminar", status: "terbit", jumlahPendaftar: 0 }));
  await assert.rejects(admin.panggil("hapusPendaftarProgram", { programId: "sem-tanpa-tutup" }), /Tanggal tutup pendaftaran belum diisi/);
  await assert.rejects(admin.panggil("hapusPendaftarProgram", { programId: "tidak-ada" }), /Program tidak ditemukan/);
});

test("hapusAkunSaya: hanya yang sudah masuk boleh menghapus akun", async () => {
  const tamu = buatKlien(PROJECT, "akun-tamu", aplikasi);
  await assert.rejects(tamu.panggil("hapusAkunSaya", {}), /Silakan masuk/);
});
