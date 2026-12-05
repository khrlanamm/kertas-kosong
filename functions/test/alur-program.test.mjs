// Tes alur pendaftaran program, akses tryout khusus peserta, dan catatan pelanggaran.
// Seminar tetap seperti semula. Bimbel kini butuh foto formal, persetujuan kebijakan versi terbaru, surat motivasi, dan
// data wali yang lengkap untuk peserta di bawah 18 tahun; rincian tiap peran ada di alur-bimbel-daftar.test.mjs.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { after, before, test } from "node:test";
import { initializeApp, deleteApp } from "firebase/app";
import { connectAuthEmulator, createUserWithEmailAndPassword, getAuth } from "firebase/auth";
import { arrayUnion, connectFirestoreEmulator, doc, getDoc, getFirestore, increment, setDoc, Timestamp, updateDoc } from "firebase/firestore";
import { connectFunctionsEmulator, getFunctions, httpsCallable } from "firebase/functions";
import { initializeTestEnvironment } from "@firebase/rules-unit-testing";
import { tandaiTerverifikasi } from "./bantu.mjs";

const PROJECT = "demo-kertas-kosong";
const jam = 3_600_000;
let env;
const aplikasi = [];

function klien(nama) {
  const app = initializeApp({ apiKey: "demo", projectId: PROJECT, authDomain: `${PROJECT}.firebaseapp.com` }, nama);
  aplikasi.push(app);
  const auth = getAuth(app);
  connectAuthEmulator(auth, `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}`, { disableWarnings: true });
  const db = getFirestore(app);
  const [fh, fp] = process.env.FIRESTORE_EMULATOR_HOST.split(":");
  connectFirestoreEmulator(db, fh, Number(fp));
  const fungsi = getFunctions(app, "asia-southeast2");
  connectFunctionsEmulator(fungsi, "127.0.0.1", 5001);
  return { auth, db, panggil: (n, d) => httpsCallable(fungsi, n)(d).then((r) => r.data) };
}

async function daftarAkun(k, email) {
  const { user } = await createUserWithEmailAndPassword(k.auth, email, "rahasia123");
  await tandaiTerverifikasi(PROJECT, user);
  await setDoc(doc(k.db, `pengguna/${user.uid}`), { nama: "Calon", email, peran: "siswa", sekolah: "SMA", kelas: "Kelas XII", kota: "Gresik", setujuData: true });
  return user.uid;
}

const seed = (fn) => env.withSecurityRulesDisabled((ctx) => fn(ctx.firestore()));
const dataSeminar = {
  nama: "Adik Pejuang",
  sekolah: "SMAN 1 Dukun",
  kelas: "Kelas XII",
  kota: "Gresik",
  noHp: "081234567890",
  alamat: "Jl. Raya Dukun 1",
  minat: [{ kampus: "UNESA", jurusan: "Pendidikan Matematika" }],
};

const { VERSI_KEBIJAKAN } = await import("../lib/bimbel/skema.js");
const tahunIni = new Date().getUTCFullYear();
/** Tanggal lahir yang selalu berusia tepat `usia` tahun (lahir 1 Januari), supaya tes tidak basi saat tahun berganti. */
const lahirUsia = (usia) => `${tahunIni - usia}-01-01`;
const setuju = { data: true, rekaman: true, kontrak: true, versi: VERSI_KEBIJAKAN };
const motivasi = "Saya ingin belajar bersama dan bertumbuh di program ini. ".repeat(3);
const waliLengkap = { nama: "Ibu Pejuang", noHp: "081211112222", hubungan: "Ibu" };
/** Foto JPEG kecil (tanda tangan JPEG + isi) dalam bentuk kiriman callable. */
const BYTE_FOTO = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46, 0x00, 0x01]), Buffer.alloc(1024, 7)]);
const foto = { tipe: "image/jpeg", base64: BYTE_FOTO.toString("base64") };
/** Data peserta bimbel dewasa; `lebih` menimpa. */
const dataBimbel = (lebih = {}) => ({
  ...dataSeminar,
  tanggalLahir: lahirUsia(20),
  eligibleSnbp: "belumTahu",
  nomorSnbp: "",
  motivasi,
  setuju,
  ...lebih,
});

let a, b, uidA, uidB;
before(async () => {
  const [host, port] = process.env.FIRESTORE_EMULATOR_HOST.split(":");
  env = await initializeTestEnvironment({
    projectId: PROJECT,
    firestore: { rules: readFileSync(new URL("../../firestore.rules", import.meta.url), "utf8"), host, port: Number(port) },
  });
  await env.clearFirestore();
  a = klien("a");
  b = klien("b");
  uidA = await daftarAkun(a, `a${Date.now()}@k3.id`);
  uidB = await daftarAkun(b, `b${Date.now()}@k3.id`);
  await seed(async (db) => {
    const buka = Timestamp.fromMillis(Date.now() - jam);
    const tutup = Timestamp.fromMillis(Date.now() + jam);
    await setDoc(doc(db, "program/sem"), { jenis: "seminar", judul: "Seminar", status: "terbit", buka, tutup, kuota: 1, seleksi: "otomatis", jumlahPendaftar: 0 });
    // Kuota bimbel 1..300 (kuota 0 berarti penuh, tidak ada "tanpa batas").
    await setDoc(doc(db, "program/bim"), {
      jenis: "bimbel",
      judul: "Bimbel",
      status: "terbit",
      buka,
      tutup,
      kuota: 10,
      seleksi: "manual",
      jumlahPendaftar: 0,
      jumlahTentor: 0,
      jumlahFasilitator: 0,
    });
    await setDoc(doc(db, "program/lama"), { jenis: "seminar", judul: "Lama", status: "terbit", buka, tutup: Timestamp.fromMillis(Date.now() - 1000), seleksi: "otomatis" });
    await setDoc(doc(db, "ujian/khusus"), {
      judul: "Tryout khusus",
      status: "terbit",
      programId: "bim",
      buka,
      tutup,
      subtes: [{ id: "pu", nama: "PU", durasiDetik: 600 }],
      pengaturan: { tampilkanHasil: "segera", pengawasan: { aktif: true, batasPelanggaran: 3 } },
    });
    await setDoc(doc(db, "ujian/khusus/soal/s1"), { subtesId: "pu", urutan: 1, tipe: "pg", teks: "?", opsi: [{ id: "a", teks: "A" }, { id: "b", teks: "B" }], kunci: "a" });
  });
});

after(async () => {
  await Promise.all(aplikasi.map((x) => deleteApp(x)));
  await env?.cleanup();
});

test("seminar: langsung diterima, profil terisi, dan kuota dijaga", async () => {
  const r = await a.panggil("daftarProgram", { programId: "sem", data: dataSeminar });
  assert.equal(r.status, "diterima");
  const profil = (await getDoc(doc(a.db, `pengguna/${uidA}`))).data();
  assert.equal(profil.alamat, "Jl. Raya Dukun 1");
  assert.deepEqual(profil.minat, dataSeminar.minat);

  await assert.rejects(b.panggil("daftarProgram", { programId: "sem", data: dataSeminar }), /Kuota/);
  await assert.rejects(a.panggil("daftarProgram", { programId: "lama", data: dataSeminar }), /sudah ditutup/);
  await assert.rejects(a.panggil("daftarProgram", { programId: "sem", data: { ...dataSeminar, alamat: "" } }), /Alamat/);

  // Seminar tidak memakai foto dan tidak membuat keanggotaan.
  await assert.rejects(a.panggil("daftarProgram", { programId: "sem", data: dataSeminar, foto }), /Seminar tidak memakai foto/);
  assert.equal((await getDoc(doc(a.db, `keanggotaan/${uidA}`))).exists(), false);
  assert.equal((await getDoc(doc(a.db, `program/sem/pendaftar/${uidA}`))).data().peran, undefined);
});

test("bimbel: butuh persetujuan, data lengkap, dan foto; menunggu seleksi; tryout khusus terkunci sampai diterima", async () => {
  // Formulir seminar saja tidak cukup: persetujuan kebijakan terbaru diperiksa lebih dulu, lalu data bimbel.
  await assert.rejects(a.panggil("daftarProgram", { programId: "bim", data: dataSeminar, foto }), /Setujui kebijakan privasi/);
  await assert.rejects(a.panggil("daftarProgram", { programId: "bim", data: { ...dataSeminar, setuju }, foto }), /Tanggal lahir/);

  // Peserta di bawah 18 tahun butuh persetujuan wali; foto formal wajib pada pendaftaran pertama.
  const anak = dataBimbel({ tanggalLahir: lahirUsia(16), eligibleSnbp: "ya", nomorSnbp: "4270012345", wali: waliLengkap });
  await assert.rejects(a.panggil("daftarProgram", { programId: "bim", data: anak, foto }), /Persetujuan orang tua atau wali/);
  const dataAnak = { ...anak, setuju: { ...setuju, waliRekaman: true, waliFoto: true } };
  await assert.rejects(a.panggil("daftarProgram", { programId: "bim", data: dataAnak }), /Foto formal belum ada di profil/);
  assert.equal((await getDoc(doc(a.db, `program/bim/pendaftar/${uidA}`))).exists(), false);

  const r = await a.panggil("daftarProgram", { programId: "bim", data: dataAnak, foto });
  assert.equal(r.status, "menunggu");
  const pendaftar = (await getDoc(doc(a.db, `program/bim/pendaftar/${uidA}`))).data();
  assert.equal(pendaftar.peran, "peserta");
  assert.equal(pendaftar.data.nomorSnbp, "4270012345");
  assert.equal(pendaftar.data.wali.nama, "Ibu Pejuang");
  assert.equal(pendaftar.data.wali.hubungan, "Ibu");
  assert.equal(pendaftar.data.setuju.waliFoto, true);
  assert.equal(pendaftar.fotoPath, `foto/bim/${uidA}/formal`);
  assert.equal((await getDoc(doc(a.db, `pengguna/${uidA}`))).data().wali.noHp, "081211112222");
  assert.equal(pendaftar.kelas, null);
  assert.equal((await getDoc(doc(a.db, `keanggotaan/${uidA}`))).data().programId, "bim");

  // Foto hanya terbaca lewat server: pemilik mengambilnya dengan ambilFoto, orang lain ditolak.
  const kembali = await a.panggil("ambilFoto", { programId: "bim" });
  assert.equal(kembali.tipe, "image/jpeg");
  assert.ok(Buffer.from(kembali.base64, "base64").equals(BYTE_FOTO));
  await assert.rejects(b.panggil("ambilFoto", { programId: "bim", uid: uidA }), /Hanya admin atau pemilik/);

  await assert.rejects(a.panggil("mulaiSubtes", { ujianId: "khusus", subtesId: "pu" }), /khusus peserta/);
  await seed((db) => updateDoc(doc(db, `program/bim/pendaftar/${uidA}`), { status: "diterima", kelas: "A" }));
  const mulai = await a.panggil("mulaiSubtes", { ujianId: "khusus", subtesId: "pu" });
  assert.equal(mulai.pengawasan.batasPelanggaran, 3);
  assert.equal(mulai.pelanggaran, 0);

  const ref = doc(a.db, `sesi/khusus_${uidA}/pengerjaan/pu`);
  await updateDoc(ref, { "jawaban.s1": "a", pelanggaran: increment(2), jejak: arrayUnion(`keluarTab@${Date.now()}`, `salin@${Date.now()}`) });
  await a.panggil("kumpulkanSubtes", { ujianId: "khusus", subtesId: "pu" });
  const sesi = (await getDoc(doc(a.db, `sesi/khusus_${uidA}`))).data();
  assert.equal(sesi.pelanggaran, 2);
  assert.equal(sesi.hasil.pu.pelanggaran, 2);
  assert.equal(sesi.hasil.pu.benar, 1);
});

test("pendaftaran bisa dibatalkan selama masih menunggu; foto, keanggotaan, dan penghitung ikut dibersihkan", async () => {
  await b.panggil("daftarProgram", { programId: "bim", data: dataBimbel(), foto });
  assert.equal((await getDoc(doc(b.db, "program/bim"))).data().jumlahPendaftar, 2);
  assert.equal((await b.panggil("ambilFoto", { programId: "bim" })).tipe, "image/jpeg");

  assert.deepEqual(await b.panggil("batalDaftarProgram", { programId: "bim" }), { dibatalkan: true });
  assert.equal((await getDoc(doc(b.db, `program/bim/pendaftar/${uidB}`))).exists(), false);
  assert.equal((await getDoc(doc(b.db, `keanggotaan/${uidB}`))).exists(), false);
  assert.equal((await getDoc(doc(b.db, "program/bim"))).data().jumlahPendaftar, 1);
  await assert.rejects(b.panggil("ambilFoto", { programId: "bim" }), /Foto tidak ditemukan/);

  // Yang sudah diterima panitia tidak bisa membatalkan sendiri, dan datanya tetap utuh.
  await assert.rejects(a.panggil("batalDaftarProgram", { programId: "bim" }), /sudah diputuskan/);
  assert.equal((await getDoc(doc(a.db, `program/bim/pendaftar/${uidA}`))).data().status, "diterima");
  assert.equal((await a.panggil("ambilFoto", { programId: "bim" })).tipe, "image/jpeg");
});
