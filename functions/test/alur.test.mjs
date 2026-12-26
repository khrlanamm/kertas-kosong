// Tes alur ujian lewat Cloud Functions di emulator. Jalankan lewat `npm run test:emulator`.
import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { initializeApp, deleteApp } from "firebase/app";
import { connectAuthEmulator, createUserWithEmailAndPassword, getAuth } from "firebase/auth";
import { connectFirestoreEmulator, deleteField, doc, getDoc, getFirestore, serverTimestamp, setDoc, Timestamp, updateDoc } from "firebase/firestore";
import { connectFunctionsEmulator, getFunctions, httpsCallable } from "firebase/functions";
import { initializeTestEnvironment } from "@firebase/rules-unit-testing";
import { readFileSync } from "node:fs";
import { tandaiTerverifikasi } from "./bantu.mjs";

const PROJECT = "demo-kertas-kosong";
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
  const panggil = (nama, data) => httpsCallable(fungsi, nama)(data).then((r) => r.data);
  return { auth, db, panggil };
}

async function daftar(k, email, nama) {
  const { user } = await createUserWithEmailAndPassword(k.auth, email, "rahasia123");
  await tandaiTerverifikasi(PROJECT, user);
  await setDoc(doc(k.db, `pengguna/${user.uid}`), {
    nama,
    email,
    peran: "siswa",
    sekolah: "SMAN 1 Dukun",
    kelas: "XII",
    kota: "Gresik",
    setujuData: true,
    dibuat: serverTimestamp(),
    diperbarui: serverTimestamp(),
  });
  return user.uid;
}

async function seed(fn) {
  await env.withSecurityRulesDisabled((ctx) => fn(ctx.firestore()));
}

const jam = 3_600_000;
let siswa, admin, uidSiswa, uidAdmin;

before(async () => {
  const [host, port] = process.env.FIRESTORE_EMULATOR_HOST.split(":");
  env = await initializeTestEnvironment({
    projectId: PROJECT,
    firestore: { rules: readFileSync(new URL("../../firestore.rules", import.meta.url), "utf8"), host, port: Number(port) },
  });
  await env.clearFirestore();

  siswa = klien("siswa");
  admin = klien("admin");
  uidSiswa = await daftar(siswa, `siswa${Date.now()}@contoh.id`, "Adik Pejuang");
  uidAdmin = await daftar(admin, `admin${Date.now()}@contoh.id`, "Kakak Admin");

  await seed(async (db) => {
    await setDoc(doc(db, `pengguna/${uidAdmin}`), { peran: "admin" }, { merge: true });
    await setDoc(doc(db, "ujian/to1"), {
      judul: "Tryout 1",
      status: "terbit",
      buka: Timestamp.fromMillis(Date.now() - jam),
      tutup: Timestamp.fromMillis(Date.now() + jam),
      subtes: [
        { id: "pu", nama: "Penalaran Umum", durasiDetik: 1800 },
        { id: "pm", nama: "Penalaran Matematika", durasiDetik: 2550 },
      ],
      pengaturan: { acakSoal: true, acakOpsi: true, tampilkanHasil: "segera", tampilkanPembahasan: true },
    });
    const opsi = ["a", "b", "c", "d", "e"].map((id) => ({ id, teks: `Opsi ${id.toUpperCase()}` }));
    await setDoc(doc(db, "ujian/to1/stimulus/bacaan1"), { subtesId: "pu", judul: "Bacaan 1", teks: "Teks bacaan." });
    await setDoc(doc(db, "ujian/to1/soal/pu1"), { subtesId: "pu", urutan: 1, tipe: "pg", teks: "Soal 1", opsi, kunci: "b", stimulusId: "bacaan1", pembahasan: "Karena B." });
    await setDoc(doc(db, "ujian/to1/soal/pu2"), { subtesId: "pu", urutan: 2, tipe: "pgk", teks: "Soal 2", opsi, kunci: ["a", "c"], stimulusId: "bacaan1" });
    await setDoc(doc(db, "ujian/to1/soal/pu3"), {
      subtesId: "pu",
      urutan: 3,
      tipe: "bs",
      teks: "Soal 3",
      pernyataan: [{ id: "p1", teks: "P1" }, { id: "p2", teks: "P2" }],
      labelBs: ["Benar", "Salah"],
      kunci: { p1: true, p2: false },
    });
    await setDoc(doc(db, "ujian/to1/soal/pm1"), { subtesId: "pm", urutan: 1, tipe: "isian", teks: "Soal 4", kunci: { jawaban: ["0,5"], numerik: true } });
  });
});

after(async () => {
  await Promise.all(aplikasi.map((a) => deleteApp(a)));
  await env?.cleanup();
});

test("subtes harus dikerjakan berurutan", async () => {
  await assert.rejects(siswa.panggil("mulaiSubtes", { ujianId: "to1", subtesId: "pm" }), /Penalaran Umum/);
});

test("peserta mengerjakan ujian dari awal sampai selesai", async () => {
  const mulai = await siswa.panggil("mulaiSubtes", { ujianId: "to1", subtesId: "pu" });
  assert.equal(mulai.status, "baru");
  assert.equal(mulai.soal.length, 3);
  assert.ok(mulai.batas > mulai.sekarang, "batas waktu di masa depan");
  assert.ok(mulai.soal.every((s) => !("kunci" in s) && !("pembahasan" in s)), "kunci tidak dikirim ke peserta");
  assert.equal(mulai.stimulus.bacaan1.teks, "Teks bacaan.");
  const iPu1 = mulai.soal.findIndex((s) => s.id === "pu1");
  const iPu2 = mulai.soal.findIndex((s) => s.id === "pu2");
  assert.equal(Math.abs(iPu1 - iPu2), 1, "soal satu bacaan tetap berdampingan");

  const ref = doc(siswa.db, `sesi/to1_${uidSiswa}/pengerjaan/pu`);
  await updateDoc(ref, { "jawaban.pu1": "b", "jawaban.pu2": ["c", "a"], "jawaban.pu3": { p1: true, p2: true }, "ragu.pu3": true });

  const lanjut = await siswa.panggil("mulaiSubtes", { ujianId: "to1", subtesId: "pu" });
  assert.equal(lanjut.status, "lanjut");
  assert.equal(lanjut.batas, mulai.batas, "batas waktu tidak berubah saat dilanjutkan");
  assert.equal(lanjut.jawaban.pu1, "b");

  const hasilPu = await siswa.panggil("kumpulkanSubtes", { ujianId: "to1", subtesId: "pu" });
  assert.deepEqual(hasilPu, { semuaSelesai: false, benar: 2, jumlah: 3, kosong: 0 });
  await assert.rejects(siswa.panggil("mulaiSubtes", { ujianId: "to1", subtesId: "pu" }), /sudah selesai/);
  await assert.rejects(updateDoc(ref, { "jawaban.pu3": { p1: true, p2: false } }));

  await siswa.panggil("mulaiSubtes", { ujianId: "to1", subtesId: "pm" });
  await updateDoc(doc(siswa.db, `sesi/to1_${uidSiswa}/pengerjaan/pm`), { "jawaban.pm1": "1/2" });
  const hasilPm = await siswa.panggil("kumpulkanSubtes", { ujianId: "to1", subtesId: "pm" });
  assert.deepEqual(hasilPm, { semuaSelesai: true, benar: 1, jumlah: 1, kosong: 0 });

  const sesi = (await getDoc(doc(siswa.db, `sesi/to1_${uidSiswa}`))).data();
  assert.equal(sesi.status, "selesai");
  assert.equal(sesi.totalBenar, 3);
  assert.equal(sesi.uji, false);
});

test("pembahasan dan skor tersedia setelah ujian ditutup", async () => {
  await assert.rejects(siswa.panggil("pembahasan", { ujianId: "to1" }), /setelah tryout ditutup/);
  await assert.rejects(admin.panggil("hitungSkor", { ujianId: "to1" }), /setelah tryout ditutup/);
  await assert.rejects(siswa.panggil("hitungSkor", { ujianId: "to1" }), /admin/);

  await seed((db) => updateDoc(doc(db, "ujian/to1"), { tutup: Timestamp.fromMillis(Date.now() - 1000) }));

  const skor = await admin.panggil("hitungSkor", { ujianId: "to1" });
  assert.equal(skor.peserta, 1);
  const sesi = (await getDoc(doc(siswa.db, `sesi/to1_${uidSiswa}`))).data();
  assert.equal(sesi.hasil.pu.benar, 2);
  assert.ok(sesi.hasil.pu.skor >= 200 && sesi.hasil.pu.skor <= 1000);
  assert.equal(sesi.hasil.pm.skor, 1000);

  const bahas = await siswa.panggil("pembahasan", { ujianId: "to1" });
  const pu3 = bahas.soal.find((s) => s.id === "pu3");
  assert.deepEqual(pu3.kunci, { p1: true, p2: false });
  assert.equal(pu3.benar, false);
  assert.equal(bahas.soal.find((s) => s.id === "pu1").pembahasan, "Karena B.");
});

test("peserta tidak bisa memulai setelah ujian ditutup, admin tetap bisa mencoba", async () => {
  const lain = klien("lain");
  await daftar(lain, `lain${Date.now()}@contoh.id`, "Peserta Telat");
  await assert.rejects(lain.panggil("mulaiSubtes", { ujianId: "to1", subtesId: "pu" }), /sudah berakhir/);

  const coba = await admin.panggil("mulaiSubtes", { ujianId: "to1", subtesId: "pu" });
  assert.equal(coba.status, "baru");
  const sesiAdmin = (await getDoc(doc(admin.db, `sesi/to1_${uidAdmin}`))).data();
  assert.equal(sesiAdmin.uji, true, "percobaan admin ditandai uji dan tidak ikut dinilai");
});

test("akun sandi belum verifikasi ditolak di kumpulkanSubtes dan pembahasan", async () => {
  const belum = klien("belum-verifikasi");
  await createUserWithEmailAndPassword(belum.auth, `belum${Date.now()}@contoh.id`, "rahasia123");
  await assert.rejects(belum.panggil("kumpulkanSubtes", { ujianId: "to1", subtesId: "pu" }), /Verifikasi email/);
  await assert.rejects(belum.panggil("pembahasan", { ujianId: "to1" }), /Verifikasi email/);
});

test("id ujian dan subtes yang tidak aman ditolak sebelum menyentuh data", async () => {
  for (const id of ["..", ".", "__x__", "a/b"]) {
    await assert.rejects(siswa.panggil("mulaiSubtes", { ujianId: id, subtesId: "pu" }), /Parameter ujianId tidak valid/);
    await assert.rejects(siswa.panggil("mulaiSubtes", { ujianId: "to1", subtesId: id }), /Parameter subtesId tidak valid/);
    await assert.rejects(siswa.panggil("kumpulkanSubtes", { ujianId: id, subtesId: "pu" }), /Parameter ujianId tidak valid/);
    await assert.rejects(siswa.panggil("pembahasan", { ujianId: id }), /Parameter ujianId tidak valid/);
  }
});

// Waktu tutup, kunci, dan skor selama masih ada yang mengerjakan (A-220). Tiap tes memakai tryout dan akunnya sendiri.

/** Tryout terbit dua subtes (`pu`, `pm`), satu soal berkunci "a" tiap subtes, terbuka sejam lalu sampai sejam lagi. */
async function semaiTryout(id, pengaturan = {}) {
  const opsi = ["a", "b"].map((o) => ({ id: o, teks: o.toUpperCase() }));
  await seed(async (db) => {
    await setDoc(doc(db, `ujian/${id}`), {
      judul: `Tryout ${id}`,
      status: "terbit",
      buka: Timestamp.fromMillis(Date.now() - jam),
      tutup: Timestamp.fromMillis(Date.now() + jam),
      subtes: [
        { id: "pu", nama: "Penalaran Umum", durasiDetik: 1800 },
        { id: "pm", nama: "Penalaran Matematika", durasiDetik: 1800 },
      ],
      pengaturan: { tampilkanHasil: "segera", ...pengaturan },
    });
    for (const s of ["pu", "pm"]) {
      await setDoc(doc(db, `ujian/${id}/soal/${s}1`), { subtesId: s, urutan: 1, tipe: "pg", teks: "?", opsi, kunci: "a" });
    }
  });
}

const ubahTryout = (id, data) => seed((db) => updateDoc(doc(db, `ujian/${id}`), data));
/** Ditutup lebih lama dari tenggang, supaya Hitung skor tidak menunggu. */
const tutupTryout = (id) => ubahTryout(id, { tutup: Timestamp.fromMillis(Date.now() - 10_000) });

/** Peserta baru di tryout [id], dengan `mulai`, `jawab`, dan `kumpul` untuk satu subtes. */
async function peserta(id, nama) {
  const k = klien(`${id}-${nama}`);
  const uid = await daftar(k, `${id}-${nama}-${Date.now()}@contoh.id`, nama);
  return {
    uid,
    panggil: k.panggil,
    mulai: (subtesId) => k.panggil("mulaiSubtes", { ujianId: id, subtesId }),
    jawab: (subtesId, pilihan) => updateDoc(doc(k.db, `sesi/${id}_${uid}/pengerjaan/${subtesId}`), { [`jawaban.${subtesId}1`]: pilihan }),
    kumpul: (subtesId) => k.panggil("kumpulkanSubtes", { ujianId: id, subtesId }),
    sesi: async () => (await getDoc(doc(k.db, `sesi/${id}_${uid}`))).data(),
  };
}

test("waktu tutup dimajukan: yang sedang mengerjakan tetap melanjutkan sampai batasnya, dan skor menunggu mereka (A-220)", async () => {
  await semaiTryout("maju");
  const [satu, dua, akhir] = [await peserta("maju", "satu"), await peserta("maju", "dua"), await peserta("maju", "akhir")];
  for (const [p, pilihan] of [[satu, "a"], [dua, "b"]]) {
    await p.mulai("pu");
    await p.jawab("pu", pilihan);
    await p.kumpul("pu");
  }
  const mulai = await akhir.mulai("pu");
  await tutupTryout("maju");

  const sebelum = await akhir.sesi();
  await assert.rejects(admin.panggil("hitungSkor", { ujianId: "maju" }), /Masih ada peserta yang mengerjakan/);
  assert.deepEqual(await akhir.sesi(), sebelum, "sesi yang sedang berjalan tidak disentuh");

  const lanjut = await akhir.mulai("pu");
  assert.equal(lanjut.status, "lanjut");
  assert.equal(lanjut.batas, mulai.batas);
  await akhir.jawab("pu", "a");
  await akhir.kumpul("pu");
  await assert.rejects(akhir.mulai("pm"), /sudah berakhir/, "waktu tutup tetap menolak subtes yang baru dimulai");

  assert.equal((await admin.panggil("hitungSkor", { ujianId: "maju" })).peserta, 3);
  const s = await akhir.sesi();
  assert.equal(s.hasil.pu.benar, 1);
  assert.ok(s.skorRata >= 200);
});

test("pembahasan yang sudah dirilis menunggu subtes peserta yang masih berjalan (A-220)", async () => {
  await semaiTryout("kunci", { tampilkanPembahasan: true });
  const [selesai, berjalan] = [await peserta("kunci", "selesai"), await peserta("kunci", "berjalan")];
  await selesai.mulai("pu");
  await selesai.kumpul("pu");
  await berjalan.mulai("pu");
  await admin.panggil("mulaiSubtes", { ujianId: "kunci", subtesId: "pu" });
  await tutupTryout("kunci");

  const buka = async (p) => (await p.panggil("pembahasan", { ujianId: "kunci" })).soal.length;
  await assert.rejects(buka(berjalan), /Selesaikan dulu subtes yang sedang berjalan/);
  assert.equal(await buka(selesai), 2);
  assert.equal(await buka(admin), 2, "admin selalu boleh, juga selagi mencoba tryoutnya");
  await berjalan.kumpul("pu");
  assert.equal(await buka(berjalan), 2);
});

test("tryout dibuka lagi: skor rata-rata lama hilang begitu subtes lain dikerjakan (A-220)", async () => {
  await semaiTryout("lagi");
  const p = await peserta("lagi", "peserta");
  await p.mulai("pu");
  await p.jawab("pu", "a");
  await p.kumpul("pu");
  await tutupTryout("lagi");
  await admin.panggil("hitungSkor", { ujianId: "lagi" });
  assert.equal((await p.sesi()).skorRata, 600, "subtes PM yang tidak dikerjakan bernilai 200");

  await ubahTryout("lagi", { tutup: Timestamp.fromMillis(Date.now() + jam) });
  await p.mulai("pm");
  const s = await p.sesi();
  assert.equal(s.skorRata, undefined, "rata-rata lama menghitung PM tidak dikerjakan, juga bila PM tidak pernah dikumpulkan");
  assert.equal(s.hasil.pu.skor, 1000);
  await p.jawab("pm", "a");
  await p.kumpul("pm");
  assert.equal((await p.sesi()).skorRata, undefined);

  await tutupTryout("lagi");
  await admin.panggil("hitungSkor", { ujianId: "lagi" });
  assert.equal((await p.sesi()).skorRata, 1000);
});

test("mengumpulkan ulang subtes yang selesai hanya menyebut jumlah benar yang memang tersimpan (A-220)", async () => {
  await semaiTryout("ulang", { tampilkanHasil: "setelahTutup" });
  const p = await peserta("ulang", "peserta");
  await p.mulai("pu");
  await p.jawab("pu", "a");
  assert.deepEqual(await p.kumpul("pu"), { semuaSelesai: false });
  await ubahTryout("ulang", { "pengaturan.tampilkanHasil": "segera" });
  assert.deepEqual(await p.kumpul("pu"), { semuaSelesai: false });

  await p.mulai("pm");
  await p.jawab("pm", "a");
  const hasil = { semuaSelesai: true, benar: 1, jumlah: 1, kosong: 0 };
  assert.deepEqual(await p.kumpul("pm"), hasil);
  assert.deepEqual(await p.kumpul("pm"), hasil);
});

test("isian dinilai dengan aturan saat subtesnya dimulai, juga di Hitung skor berulang dan di pembahasan (A-221)", async () => {
  await semaiTryout("isian", { tampilkanPembahasan: true });
  await seed(async (db) => {
    for (const s of ["pu", "pm"]) {
      await setDoc(doc(db, `ujian/isian/soal/${s}1`), { subtesId: s, urutan: 1, tipe: "isian", teks: "?", kunci: { jawaban: ["3,5"], numerik: true } });
    }
  });
  const p = await peserta("isian", "peserta");
  await p.mulai("pu");
  // Pengerjaan yang dimulai sebelum aturan 2 tidak punya kolom ini.
  await seed((db) => updateDoc(doc(db, `sesi/isian_${p.uid}/pengerjaan/pu`), { aturanIsian: deleteField() }));
  await p.jawab("pu", "3 1/2");
  assert.equal((await p.kumpul("pu")).benar, 0);
  await p.mulai("pm");
  await p.jawab("pm", "3 1/2");
  assert.equal((await p.kumpul("pm")).benar, 1);

  await tutupTryout("isian");
  for (let kali = 1; kali <= 2; kali++) {
    await admin.panggil("hitungSkor", { ujianId: "isian" });
    const { hasil } = await p.sesi();
    assert.deepEqual([hasil.pu.benar, hasil.pm.benar], [0, 1], `Hitung skor ke-${kali}`);
  }
  const { soal } = await p.panggil("pembahasan", { ujianId: "isian" });
  assert.deepEqual(soal.map((s) => [s.id, s.benar]), [["pu1", false], ["pm1", true]]);
});

// Subtes hanya dimulai lewat tombol Mulai, dan pengumpulan otomatis memakai batas di server (A-223).

/** Dokumen sesi dan pengerjaan [subtesId] milik [uid] di server, tanpa rules. */
async function dokumenKerja(ujianId, uid, subtesId) {
  let hasil;
  await seed(async (db) => {
    const [sesi, kerja] = await Promise.all([getDoc(doc(db, `sesi/${ujianId}_${uid}`)), getDoc(doc(db, `sesi/${ujianId}_${uid}/pengerjaan/${subtesId}`))]);
    hasil = { sesi: sesi.data(), kerja: kerja.data() };
  });
  return hasil;
}

const pindahBatas = (ujianId, uid, subtesId, ms) =>
  seed((db) => updateDoc(doc(db, `sesi/${ujianId}_${uid}/pengerjaan/${subtesId}`), { batas: Timestamp.fromMillis(ms) }));

test("lanjutSaja melanjutkan subtes yang sudah dimulai, dan tidak pernah memulainya (A-223)", async () => {
  await semaiTryout("lanjut");
  const p = await peserta("lanjut", "peserta");
  const lanjut = (subtesId) => p.panggil("mulaiSubtes", { ujianId: "lanjut", subtesId, lanjutSaja: true });
  const belumDimulai = (e) => e.code === "functions/failed-precondition" && e.message.startsWith("Subtes ini belum dimulai.");

  await assert.rejects(lanjut("pu"), belumDimulai);
  assert.deepEqual(await dokumenKerja("lanjut", p.uid, "pu"), { sesi: undefined, kerja: undefined }, "tidak ada yang ditulis");

  const mulai = await p.mulai("pu");
  await p.jawab("pu", "a");
  const lagi = await lanjut("pu");
  assert.deepEqual([lagi.status, lagi.batas, lagi.jawaban], ["lanjut", mulai.batas, { pu1: "a" }]);
  await p.kumpul("pu");
  await assert.rejects(lanjut("pu"), /sudah selesai dikerjakan/);

  // Subtes berikutnya belum dimulai: tetap ditolak, dan yang waktunya habis tetap ditutup.
  await assert.rejects(lanjut("pm"), belumDimulai);
  await p.mulai("pm");
  await pindahBatas("lanjut", p.uid, "pm", Date.now() - 60_000);
  assert.equal((await lanjut("pm")).status, "waktuHabis");
  assert.equal((await dokumenKerja("lanjut", p.uid, "pm")).kerja.selesai, true);
});

test("pengumpulan otomatis tidak menutup subtes yang batasnya di server belum lewat (A-223)", async () => {
  await semaiTryout("otomatis");
  const p = await peserta("otomatis", "peserta");
  const otomatis = (subtesId) => p.panggil("kumpulkanSubtes", { ujianId: "otomatis", subtesId, otomatis: true });
  const { batas } = await p.mulai("pu");
  await p.jawab("pu", "a");

  const belum = await otomatis("pu");
  assert.deepEqual([belum.belumHabis, belum.batas], [true, batas]);
  assert.ok(Math.abs(belum.sekarang - Date.now()) < 60_000, `jam server ${belum.sekarang}`);
  assert.equal("semuaSelesai" in belum, false);
  assert.equal((await dokumenKerja("otomatis", p.uid, "pu")).kerja.selesai, false);
  await p.jawab("pu", "b"); // jawabannya masih diterima

  await pindahBatas("otomatis", p.uid, "pu", Date.now() - 1000);
  assert.deepEqual(await otomatis("pu"), { semuaSelesai: false, benar: 0, jumlah: 1, kosong: 0 });

  // Tombol Kumpulkan, batas pelanggaran, dan portal lama tidak mengirimnya: selalu menutup.
  await p.mulai("pm");
  const hasil = { semuaSelesai: true, benar: 0, jumlah: 1, kosong: 1 };
  assert.deepEqual(await p.kumpul("pm"), hasil);
  assert.deepEqual(await otomatis("pm"), hasil, "yang sudah terkumpul dijawab terkumpul walau batasnya masih di depan");
});

test("pengumpulan otomatis yang datang sedikit sebelum batas tetap menutup (A-223)", async () => {
  await semaiTryout("sedikit");
  const p = await peserta("sedikit", "peserta");
  await p.mulai("pu");
  await pindahBatas("sedikit", p.uid, "pu", Date.now() + 4000);
  const hasil = await p.panggil("kumpulkanSubtes", { ujianId: "sedikit", subtesId: "pu", otomatis: true });
  assert.deepEqual(hasil, { semuaSelesai: false, benar: 0, jumlah: 1, kosong: 1 });
});

// Pilihan yang ditambah atau dihapus admin selagi subtesnya dikerjakan (A-227).

/** Isi dokumen soal di server. */
const ubahSoal = (ujianId, soalId, data) => seed((db) => setDoc(doc(db, `ujian/${ujianId}/soal/${soalId}`), data, { merge: true }));
const pilihan = (...id) => id.map((o) => ({ id: o, teks: o.toUpperCase() }));
const urutanPilihan = (data, soalId) => data.soal.find((s) => s.id === soalId).opsi.map((o) => o.id);

test("pilihan yang ditambah sesudah peserta mulai tampil paling akhir, dan urutan lainnya tetap (A-227)", async () => {
  await semaiTryout("tambah", { acakOpsi: true });
  await ubahSoal("tambah", "pu1", { opsi: pilihan("a", "b", "c", "d") });
  await ubahSoal("tambah", "pu2", { subtesId: "pu", urutan: 2, tipe: "pgk", teks: "?", opsi: pilihan("a", "b", "c"), kunci: ["a"] });
  const p = await peserta("tambah", "peserta");
  const awal = await p.mulai("pu");

  await ubahSoal("tambah", "pu1", { opsi: pilihan("e", "a", "b", "c", "d"), kunci: "e" });
  const lagi = await p.mulai("pu");
  assert.equal(lagi.status, "lanjut");
  assert.deepEqual(urutanPilihan(lagi, "pu1"), [...urutanPilihan(awal, "pu1"), "e"]);
  assert.deepEqual(urutanPilihan(lagi, "pu2"), urutanPilihan(awal, "pu2"));
  await p.jawab("pu", "e");
  assert.equal((await p.kumpul("pu")).benar, 1);
});

test("jawaban yang pilihannya sudah dihapus tidak dikirim, jadi soalnya kembali belum dijawab (A-227)", async () => {
  await semaiTryout("hapus", { acakOpsi: true });
  await ubahSoal("hapus", "pu1", { opsi: pilihan("a", "b", "c") });
  await ubahSoal("hapus", "pu2", { subtesId: "pu", urutan: 2, tipe: "pgk", teks: "?", opsi: pilihan("a", "b", "c"), kunci: ["a"] });
  await ubahSoal("hapus", "pu3", { subtesId: "pu", urutan: 3, tipe: "pgk", teks: "?", opsi: pilihan("a", "b", "c"), kunci: ["a"] });
  await ubahSoal("hapus", "pu4", { subtesId: "pu", urutan: 4, tipe: "isian", teks: "?", kunci: { jawaban: ["c"], numerik: false } });
  await ubahSoal("hapus", "pu5", { subtesId: "pu", urutan: 5, tipe: "pg", teks: "?", opsi: pilihan("a", "b"), kunci: "a" });
  const p = await peserta("hapus", "peserta");
  await p.mulai("pu");
  const jawaban = { pu1: "c", pu2: ["a", "c"], pu3: ["a"], pu4: "c", pu5: "b" };
  await seed((db) => updateDoc(doc(db, `sesi/hapus_${p.uid}/pengerjaan/pu`), { jawaban, "ragu.pu1": true }));
  assert.deepEqual((await p.mulai("pu")).jawaban, jawaban);

  for (const id of ["pu1", "pu2"]) await ubahSoal("hapus", id, { opsi: pilihan("a", "b") });
  const lagi = await p.mulai("pu");
  // Pilihan ganda kompleks tidak dikirim sebagian: yang tersisa tetap dinilai bersama pilihan yang terhapus sampai peserta menjawab lagi.
  assert.deepEqual(lagi.jawaban, { pu3: ["a"], pu4: "c", pu5: "b" });
  assert.deepEqual(lagi.ragu, { pu1: true });
  assert.deepEqual((await dokumenKerja("hapus", p.uid, "pu")).kerja.jawaban, jawaban, "melanjutkan tidak menulis apa pun");
});
