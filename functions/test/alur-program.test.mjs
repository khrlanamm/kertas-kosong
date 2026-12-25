// Tes alur pendaftaran program, akses tryout khusus peserta, dan catatan pelanggaran.
// Pendaftaran memakai profil dan foto profil akun, persetujuan kebijakan versi terbaru, dan izin orang tua untuk yang
// di bawah 18 tahun; rincian tiap peran ada di alur-bimbel-daftar.test.mjs.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { after, before, test } from "node:test";
import { initializeApp, deleteApp } from "firebase/app";
import { connectAuthEmulator, getAuth } from "firebase/auth";
import { arrayUnion, connectFirestoreEmulator, deleteField, doc, getDoc, getFirestore, increment, serverTimestamp, setDoc, Timestamp, updateDoc } from "firebase/firestore";
import { connectFunctionsEmulator, getFunctions, httpsCallable } from "firebase/functions";
import { initializeTestEnvironment } from "@firebase/rules-unit-testing";
import { BYTE_FOTO, daftarAkun } from "./bantu.mjs";
import { pendaftaranTerbuka, profilAnak, setuju } from "./bantu-profil.mjs";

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

const seed = (fn) => env.withSecurityRulesDisabled((ctx) => fn(ctx.firestore()));
// `a` berusia di bawah 18 tahun, jadi setiap pendaftarannya memerlukan izin orang tua; `b` dewasa.
const dataSeminar = (ubah = {}) => ({ setuju: setuju("seminar", ubah) });
const dataBimbel = (ubah = {}) => ({ setuju: setuju("peserta", ubah) });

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
  const { tanggalLahir, kelas, setujuWali } = profilAnak();
  uidA = await daftarAkun(PROJECT, a, `a${Date.now()}@k3.id`, { profil: { tanggalLahir, kelas, setujuWali } });
  uidB = await daftarAkun(PROJECT, b, `b${Date.now()}@k3.id`);
  await seed(async (db) => {
    const buka = Timestamp.fromMillis(Date.now() - jam);
    const tutup = Timestamp.fromMillis(Date.now() + jam);
    const pendaftaran = pendaftaranTerbuka();
    await setDoc(doc(db, "program/sem"), { jenis: "seminar", judul: "Seminar", status: "terbit", buka, tutup, kuota: 1, seleksi: "otomatis", pendaftaran, jumlahPendaftar: 0 });
    // Kuota bimbel 1..300 (kuota 0 berarti penuh, tidak ada "tanpa batas").
    await setDoc(doc(db, "program/bim"), {
      jenis: "bimbel",
      judul: "Bimbel",
      status: "terbit",
      buka,
      tutup,
      kuota: 10,
      seleksi: "manual",
      pendaftaran,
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

test("seminar: langsung diterima dari profil, dan kuota dijaga", async () => {
  const izin = { izinOrangTua: true };
  await assert.rejects(a.panggil("daftarProgram", { programId: "sem", data: dataSeminar() }), /Persetujuan orang tua atau wali/);
  const r = await a.panggil("daftarProgram", { programId: "sem", data: dataSeminar(izin) });
  assert.equal(r.status, "diterima");
  const pendaftar = (await getDoc(doc(a.db, `program/sem/pendaftar/${uidA}`))).data();
  const profil = (await getDoc(doc(a.db, `pengguna/${uidA}`))).data();
  assert.equal(pendaftar.data.alamat, profil.alamat);
  assert.deepEqual(pendaftar.data.minat, profil.minat);

  await assert.rejects(b.panggil("daftarProgram", { programId: "sem", data: dataSeminar() }), /Kuota/);
  await assert.rejects(a.panggil("daftarProgram", { programId: "lama", data: dataSeminar(izin) }), /sudah ditutup/);
  await updateDoc(doc(a.db, `pengguna/${uidA}`), { alamat: "", diperbarui: serverTimestamp() });
  await assert.rejects(a.panggil("daftarProgram", { programId: "sem", data: dataSeminar(izin) }), /Lengkapi profil/);
  await updateDoc(doc(a.db, `pengguna/${uidA}`), { alamat: profil.alamat, diperbarui: serverTimestamp() });

  // Seminar tidak menyalin foto dan tidak membuat keanggotaan.
  assert.equal(pendaftar.fotoPath, undefined);
  assert.equal(pendaftar.peran, undefined);
  assert.equal((await getDoc(doc(a.db, `keanggotaan/${uidA}`))).exists(), false);
});

test("bimbel: butuh persetujuan dan foto profil; menunggu seleksi; tryout khusus terkunci sampai diterima", async () => {
  const daftar = (data) => a.panggil("daftarProgram", { programId: "bim", data });
  await assert.rejects(daftar({ setuju: { data: true, rekaman: true, kontrak: true } }), /Setujui kebijakan privasi/);
  // Peserta di bawah 18 tahun butuh izin orang tua atau wali.
  await assert.rejects(daftar(dataBimbel()), /Persetujuan orang tua atau wali/);
  const data = dataBimbel({ izinOrangTua: true });
  await seed((db) => updateDoc(doc(db, `pengguna/${uidA}`), { adaFoto: deleteField() }));
  await assert.rejects(daftar(data), /Foto profil belum ada/);
  assert.equal((await getDoc(doc(a.db, `program/bim/pendaftar/${uidA}`))).exists(), false);
  await seed((db) => updateDoc(doc(db, `pengguna/${uidA}`), { adaFoto: true }));

  const r = await daftar(data);
  assert.equal(r.status, "menunggu");
  const pendaftar = (await getDoc(doc(a.db, `program/bim/pendaftar/${uidA}`))).data();
  assert.equal(pendaftar.peran, "peserta");
  assert.equal(pendaftar.data.jenjang, "sma");
  assert.equal(pendaftar.data.kelas, "X");
  assert.equal(pendaftar.data.setuju.izinOrangTua, true);
  assert.equal(pendaftar.fotoPath, `foto/bim/${uidA}/formal`);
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
  await b.panggil("daftarProgram", { programId: "bim", data: dataBimbel() });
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
