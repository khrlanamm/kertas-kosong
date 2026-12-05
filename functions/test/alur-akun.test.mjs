// Tes verifikasi email, hapus akun, dan hapus data pendaftar. Jalankan lewat `npm run test:emulator`.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { after, before, test } from "node:test";
import { initializeTestEnvironment } from "@firebase/rules-unit-testing";
import { signInWithEmailAndPassword } from "firebase/auth";
import { doc, getDoc, setDoc, Timestamp, updateDoc } from "firebase/firestore";
import { buatKlien, daftarAkun, tandaiTerverifikasi, tutupKlien } from "./bantu.mjs";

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

const dataPendaftaran = {
  nama: "Adik Pejuang",
  sekolah: "SMAN 1 Dukun",
  kelas: "Kelas XII",
  kota: "Gresik",
  noHp: "081234567890",
  alamat: "Jl. Raya Dukun 1",
  minat: [{ kampus: "UNESA", jurusan: "Pendidikan Matematika" }],
};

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
    await setDoc(doc(db, "program/sem"), { jenis: "seminar", judul: "Seminar", status: "terbit", buka, tutup, seleksi: "otomatis", jumlahPendaftar: 0 });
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

test("akun admin tidak bisa menghapus dirinya sendiri", async () => {
  await assert.rejects(admin.panggil("hapusAkunSaya", {}), /Akun admin/);
});

test("data pendaftar dihapus admin setelah pendaftaran ditutup; data di profil tetap sampai akun dihapus (A-148)", async () => {
  const k = buatKlien(PROJECT, "akun-retensi", aplikasi);
  const uid = await daftarAkun(PROJECT, k, `akun-r${Date.now()}@contoh.id`);
  await k.panggil("daftarProgram", { programId: "sem", data: dataPendaftaran });
  assert.equal((await baca(`pengguna/${uid}`)).alamat, dataPendaftaran.alamat);

  await assert.rejects(k.panggil("hapusPendaftarProgram", { programId: "sem" }), /Hanya admin/);
  await assert.rejects(admin.panggil("hapusPendaftarProgram", { programId: "sem" }), /setelah pendaftaran ditutup/);

  await seed((db) => updateDoc(doc(db, "program/sem"), { tutup: Timestamp.fromMillis(Date.now() - 1000) }));
  assert.deepEqual(await admin.panggil("hapusPendaftarProgram", { programId: "sem" }), { dihapus: 1 });

  assert.equal(await baca(`program/sem/pendaftar/${uid}`), undefined);
  assert.equal((await baca("program/sem")).jumlahPendaftar, 0);
  assert.ok((await baca("program/sem")).dataDihapus, "penanda data dihapus terisi");
  const profil = await baca(`pengguna/${uid}`);
  assert.equal(profil.nama, "Adik Pejuang");
  assert.equal(profil.alamat, dataPendaftaran.alamat);
  assert.equal(profil.noHp, dataPendaftaran.noHp);
  assert.deepEqual(profil.minat, dataPendaftaran.minat);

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
