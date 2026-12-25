// Tes alur kelola program: pratinjauHapus, hapusProgram, isiDataUji, turunkanRekaman (kontrak bagian 4.15, 8.3, 8.4, 8.10, 12;
// amandemen A-09, A-31, A-56). Jalankan lewat emulator (auth, firestore, functions, storage), mis.:
//   npm run build && firebase emulators:exec --project demo-kertas-kosong --only auth,firestore,functions,storage \
//     "node --test --test-concurrency=1 test/alur-bimbel-program-hapus.test.mjs"
//
// Firestore diisi lewat `seed` (rules dimatikan). Storage diisi dan diperiksa lewat Admin SDK (bucket emulator
// `demo-kertas-kosong.appspot.com`, bisa diganti dengan variabel lingkungan BUCKET_UJI). Admin SDK Firestore dipakai untuk
// memindai SELURUH pohon dokumen (termasuk dokumen yang induknya sudah hilang) dan menyiapkan keadaan setengah jalan.
//
// Keputusan yang diuji dan didokumentasikan:
// - `hapusProgram` pada program yang sudah hilang: galat `not-found` ("Program tidak ditemukan."), bukan sukses idempoten.
//   Dokumen program dihapus paling akhir, jadi bila sudah tidak ada maka seluruh isinya sudah terhapus.
// - Pada panggilan PERTAMA, id di `hapusUjianIds` yang tidak ada ditolak ("Tryout tidak terkait program ini."). Pada program
//   berstatus `dihapus` (melanjutkan), id yang SUDAH TIDAK ADA dilewati (sudah terhapus pada putaran sebelumnya), tetapi tryout
//   yang ada dan merujuk program lain tetap ditolak.
import assert from "node:assert/strict";
import { deleteApp, initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { getFirestore } from "firebase-admin/firestore";
import { getStorage } from "firebase-admin/storage";
import { deleteDoc, doc, setDoc, Timestamp } from "firebase/firestore";
import { after, before, describe, test } from "node:test";
import { PROYEK, fixtureSah, galatDari, siapkanAlur } from "./bantu-alur-bimbel.mjs";

const S = await import("../lib/bimbel/skema.js");
const K = await import("../lib/bimbel/kaskade.js");

// Pesan diperluas (amandemen draf kosong): menyebut tiga jalur yang layak. Awalannya tetap kalimat lama.
const PESAN_BELUM_LAYAK = "Program ini belum bisa dihapus. Yang bisa dihapus: program uji, draf tanpa pendaftar, atau program selesai yang datanya sudah dihapus.";

const NAMA_BUCKET = process.env.BUCKET_UJI ?? `${PROYEK}.appspot.com`;
const sekarang = () => Timestamp.now();

let alur;
let admin;
let biasa;
let belumVerifikasi;
let adminBelumVerifikasi;
let aplikasiAdmin;
let dbAdmin;
let bucket;
let cacah = 0;
/**
 * Id program unik dengan nomor selebar tiga angka. Lebar tetap penting: program kembar berawalan sama diberi id `{pid}0`
 * (`hp001` dan `hp0010`), dan tanpa lebar tetap `hp1` + `0` akan sama dengan program ke-10 (`hp10`).
 */
const idProgram = (awalan = "hp") => `${awalan}${String(++cacah).padStart(3, "0")}`;

before(async () => {
  alur = await siapkanAlur();
  admin = await alur.akun("hapus-admin", { admin: true });
  biasa = await alur.akun("hapus-biasa");
  belumVerifikasi = await alur.akun("hapus-belum", { terverifikasi: false });
  adminBelumVerifikasi = await alur.akun("hapus-adminbelum", { admin: true, terverifikasi: false });
  aplikasiAdmin = initializeApp({ projectId: PROYEK, storageBucket: NAMA_BUCKET }, "uji-hapus-program");
  dbAdmin = getFirestore(aplikasiAdmin);
  bucket = getStorage(aplikasiAdmin).bucket();
});

after(async () => {
  await alur?.bersihkan();
  if (aplikasiAdmin) await deleteApp(aplikasiAdmin);
});

// ---------------------------------------------------------------------------------------------
// Pembantu

const unggah = (nama, isi = "isi-berkas", tipe = "image/jpeg") => bucket.file(nama).save(Buffer.from(isi), { contentType: tipe, resumable: false });
const berkas = async (awalan) => {
  const [daftar] = await bucket.getFiles({ prefix: awalan });
  return daftar.map((f) => f.name).sort();
};
const hapusBerkas = (awalan) => bucket.deleteFiles({ prefix: awalan, force: true });

/** Semua jalur dokumen yang ada di bawah `ref` (bertingkat), termasuk dokumen yang induknya sudah tidak ada. */
async function semuaJalur(ref) {
  const hasil = [];
  for (const koleksi of await ref.listCollections()) {
    for (const d of await koleksi.listDocuments()) {
      if ((await d.get()).exists) hasil.push(d.path);
      hasil.push(...(await semuaJalur(d)));
    }
  }
  return hasil.sort();
}
const ada = async (jalur) => (await dbAdmin.doc(jalur).get()).exists;
const data = async (jalur) => (await dbAdmin.doc(jalur).get()).data();
const idDi = async (jalur) => (await dbAdmin.collection(jalur).get()).docs.map((d) => d.id).sort();

const akunAuthAda = async (email) => {
  try {
    await getAuth(aplikasiAdmin).getUserByEmail(email);
    return true;
  } catch (e) {
    if (e?.code === "auth/user-not-found") return false;
    throw e;
  }
};

const kodeGalat = (g) => g?.code;
/** SDK klien menambahkan status HTTP di ujung pesan galat (mis. `... [400]`); pesan kontrak dibandingkan tanpa akhiran itu. */
const pesanBersih = (pesan) => String(pesan ?? "").replace(/ \[\d{3}\]$/, "");
async function harapGalat(janji, kode, pesan) {
  const g = await galatDari(janji);
  assert.ok(g, `seharusnya ditolak dengan ${kode}`);
  assert.equal(g.code, kode, `${g.code}: ${g.message}`);
  const teks = pesanBersih(g.message);
  if (pesan instanceof RegExp) assert.match(teks, pesan);
  else if (pesan !== undefined) assert.equal(teks, pesan);
  return g;
}

const panggilProgram = (pengguna, aksi, masukan) => pengguna.panggil("kelolaProgram", { aksi, ...masukan });
const pratinjau = (p, programId) => panggilProgram(p, "pratinjauHapus", { programId });
const hapus = (p, masukan) => p.panggil("hapusProgram", masukan);
const isi = (p, programId, jumlah) => panggilProgram(p, "isiDataUji", jumlah === undefined ? { programId } : { programId, jumlah });
const turunkan = (p, programId, pertemuanId) => panggilProgram(p, "turunkanRekaman", pertemuanId === undefined ? { programId } : { programId, pertemuanId });

/**
 * Isi program lengkap: dokumen program, semua jenis subkoleksi (termasuk `rahasia` dan `coba` di bawah pertemuan), keanggotaan,
 * dua tryout merujuk program (satu akan dihapus, satu dilepas) dengan `sesi` dan `pengerjaan`, tryout lain yang TIDAK boleh
 * disentuh, butir bank soal, dan berkas Storage. Program kembar berawalan sama (`{pid}0`) memastikan awalan tidak bocor.
 */
async function semaiProgram(pid, opsi = {}) {
  const { status = "terbit", uji = true, jenis = "bimbel", dataDihapus = false, uidA = `${pid}-pa` } = opsi;
  const judul = opsi.judul ?? `Bimbel ${pid}`;
  const s = {
    pid,
    judul,
    pidLain: `${pid}0`,
    uidA,
    uidB: `${pid}-pb`,
    uidT: `${pid}-pt`,
    uidLain: `${pid}-lain`,
    ujianHapus: `u-${pid}-hapus`,
    ujianLepas: `u-${pid}-lepas`,
    ujianLain: `u-${pid}-lain`,
    ujianBebas: `u-${pid}-bebas`,
  };
  const dasar = fixtureSah("program", "bimbel lengkap 7 mapel 2 kelas 3 fase").data;
  const program = { ...dasar, jenis, judul, status, uji };
  if (dataDihapus) program.dataDihapus = sekarang();
  const ujian = (programId, judulUjian, tambahan = {}) => ({
    judul: judulUjian,
    deskripsi: "",
    status: "terbit",
    buka: Timestamp.fromMillis(Date.now() - 3_600_000),
    tutup: Timestamp.fromMillis(Date.now() + 3_600_000),
    subtes: [{ id: "pu", nama: "PU", durasiDetik: 600 }],
    programId,
    ...tambahan,
  });
  const soal = (n) => ({ subtesId: "pu", urutan: n, tipe: "pg", teks: `Soal ${n}`, opsi: [{ id: "a", teks: "A" }, { id: "b", teks: "B" }], kunci: "a" });
  const butir = (programId, status, tambahan = {}) => ({
    mapel: "pu",
    tipe: "pg",
    teks: "Contoh soal.",
    opsi: [{ id: "A", teks: "Satu" }, { id: "B", teks: "Dua" }],
    kunci: "A",
    pembahasan: "",
    status,
    penulisUid: s.uidT,
    penulisNama: "Tentor Contoh",
    programId,
    catatanAdmin: "",
    ditinjauOleh: null,
    ditinjauPada: null,
    dipakaiDi: [],
    dibuat: sekarang(),
    diperbarui: sekarang(),
    ...tambahan,
  });

  await alur.seed(async (db) => {
    const tulis = (jalur, nilai) => setDoc(doc(db, jalur), nilai);
    await tulis(`program/${pid}`, program);
    // program kembar berawalan sama: tidak boleh ikut terhapus
    await tulis(`program/${s.pidLain}`, { ...dasar, judul: "Program Lain", status: "terbit", uji: true });
    await tulis(`program/${s.pidLain}/pendaftar/lain1`, { uid: "lain1", programId: s.pidLain, status: "diterima", peran: "peserta" });

    for (const [uid, peran] of [[uidA, "peserta"], [s.uidB, "peserta"], [s.uidT, "tentor"]]) {
      await tulis(`program/${pid}/pendaftar/${uid}`, { uid, programId: pid, jenis, peran, status: "diterima", data: { nama: "Contoh" }, dibuat: sekarang() });
    }
    await tulis(`program/${pid}/catatanInternal/${uidA}`, { uid: uidA, teks: "catatan", diperbarui: sekarang() });
    await tulis(`program/${pid}/slot/A_pu`, { kelas: "A", mapel: "pu", tentor: [{ uid: s.uidT, nama: "Tentor" }], tentorUid: [s.uidT], fasilitator: [], fasilitatorUid: [], diperbarui: sekarang() });
    await tulis(`program/${pid}/pertemuan/A_pu_1`, { kelas: "A", mapel: "pu", fase: 1, judul: "A pu 1", mulai: null, selesai: null, linkRekaman: "https://youtu.be/abc123", catatan: "", absenDibuka: false, absenSampai: null, bukaKe: 1, dibuat: sekarang(), diperbarui: sekarang(), diperbaruiOleh: null });
    await tulis(`program/${pid}/pertemuan/A_pu_1/rahasia/kunci`, { kunci: "a".repeat(64), bukaKe: 1, periodeDetik: 60, dibuat: sekarang() });
    await tulis(`program/${pid}/pertemuan/A_pu_1/coba/${uidA}`, { uid: uidA, bukaKe: 1, gagalBeruntun: 1, totalTebakan: 1, jumlahKunci: 0, sampai: null, terakhir: sekarang() });
    // dokumen yatim: induknya (pertemuan B_pk_9) tidak ada tetapi subkoleksinya ada; kaskade tidak boleh melewatkannya
    await tulis(`program/${pid}/pertemuan/B_pk_9/coba/${uidA}`, { uid: uidA, bukaKe: 1, gagalBeruntun: 0, totalTebakan: 0, jumlahKunci: 0, sampai: null, terakhir: sekarang() });
    await tulis(`program/${pid}/meet/A_pu_1`, { tautan: "https://meet.google.com/abc-defg-hij", diperbarui: sekarang(), diperbaruiOleh: s.uidT });
    await tulis(`program/${pid}/materi/A_pu_1_1`, { pertemuanId: "A_pu_1", jenis: "catatan", judul: "Catatan", teks: "isi", penulisUid: s.uidT, dibuat: sekarang(), diperbarui: sekarang() });
    await tulis(`program/${pid}/materi/A_pu_1_2`, { pertemuanId: "A_pu_1", jenis: "tautan", judul: "Tautan", url: "https://contoh.id/materi", penulisUid: s.uidT, dibuat: sekarang(), diperbarui: sekarang() });
    for (const [pertemuanId, uid] of [["A_pu_1", uidA], ["A_pu_1", s.uidB], ["A_pu_2", uidA]]) {
      await tulis(`program/${pid}/absen/${pertemuanId}_${uid}`, { uid, programId: pid, pertemuanId, poinDasar: 10, poinBonus: 0 });
    }
    for (const uid of [uidA, s.uidB]) await tulis(`program/${pid}/skor/${uid}`, { uid, nama: "Contoh", kelas: "A", poin: 10, hadir: 1, lintas: 0, bonus: 0, abstrak: 0, koreksi: 0, diperbarui: sekarang() });
    await tulis(`program/${pid}/koreksi/k1`, { uid: uidA, delta: 5, alasan: "koreksi contoh", olehUid: s.uidT, waktu: sekarang() });
    await tulis(`program/${pid}/abstrak/A_pu_1_${uidA}`, { uid: uidA, pertemuanId: "A_pu_1", teks: "abstrak", tautan: "", status: "diajukan", catatan: "", poin: 0, dibuat: sekarang() });

    for (const [uid, peran, kelas] of [[uidA, "peserta", "A"], [s.uidB, "peserta", "B"], [s.uidT, "tentor", null]]) {
      await tulis(`keanggotaan/${uid}`, { uid, programId: pid, peran, status: "diterima", kelas, mapel: peran === "tentor" ? ["pu"] : [], nama: "Contoh", dibuat: sekarang(), diperbarui: sekarang() });
    }
    await tulis(`keanggotaan/${s.uidLain}`, { uid: s.uidLain, programId: s.pidLain, peran: "peserta", status: "diterima", kelas: "A", mapel: [], nama: "Lain", dibuat: sekarang(), diperbarui: sekarang() });

    // tryout: satu dihapus (id ada di hapusUjianIds), satu dilepas, dua tidak terkait
    await tulis(`ujian/${s.ujianHapus}`, ujian(pid, "Tryout Hapus", { jumlahSoal: { pu: 2, pk: 1 } }));
    for (const n of [1, 2, 3]) await tulis(`ujian/${s.ujianHapus}/soal/s${n}`, soal(n));
    await tulis(`ujian/${s.ujianHapus}/stimulus/st1`, { subtesId: "pu", judul: "Stimulus", teks: "Teks stimulus" });
    await tulis(`sesi/${s.ujianHapus}_${uidA}`, { uid: uidA, ujianId: s.ujianHapus, nama: "Contoh", status: "selesai", uji: false });
    await tulis(`sesi/${s.ujianHapus}_${uidA}/pengerjaan/pu`, { uid: uidA, ujianId: s.ujianHapus, subtesId: "pu", selesai: true });
    await tulis(`sesi/${s.ujianHapus}_${s.uidB}`, { uid: s.uidB, ujianId: s.ujianHapus, nama: "Contoh", status: "berlangsung", uji: false });

    await tulis(`ujian/${s.ujianLepas}`, ujian(pid, "Tryout Lepas", { jumlahSoal: { pu: 5 } })); // sengaja tidak sama dengan jumlah dokumen soal
    for (const n of [1, 2]) await tulis(`ujian/${s.ujianLepas}/soal/s${n}`, soal(n));
    await tulis(`sesi/${s.ujianLepas}_${uidA}`, { uid: uidA, ujianId: s.ujianLepas, nama: "Contoh", status: "selesai", uji: false });
    await tulis(`sesi/${s.ujianLepas}_${uidA}/pengerjaan/pu`, { uid: uidA, ujianId: s.ujianLepas, subtesId: "pu", selesai: true });

    await tulis(`ujian/${s.ujianLain}`, ujian(s.pidLain, "Tryout Program Lain"));
    await tulis(`ujian/${s.ujianLain}/soal/s1`, soal(1));
    await tulis(`ujian/${s.ujianBebas}`, ujian(null, "Tryout Umum"));
    await tulis(`ujian/${s.ujianBebas}/soal/s1`, soal(1));

    // bank soal: dua dihapus, tiga dilepas, satu milik program lain
    await tulis("bank_soal/b-draf-" + pid, butir(pid, "draf"));
    await tulis("bank_soal/b-revisi-" + pid, butir(pid, "perlu_revisi"));
    await tulis("bank_soal/b-ajuan-" + pid, butir(pid, "diajukan"));
    await tulis("bank_soal/b-setuju-" + pid, butir(pid, "disetujui", { ditinjauOleh: "admin-x", dipakaiDi: [{ ujianId: s.ujianLepas, soalId: "b-1" }] }));
    await tulis("bank_soal/b-pakai-" + pid, butir(pid, "draf", { dipakaiDi: [{ ujianId: s.ujianLepas, soalId: "b-2" }] }));
    await tulis("bank_soal/b-lain-" + pid, butir(s.pidLain, "draf"));
  });

  await Promise.all([
    unggah(`foto/${pid}/${uidA}/formal`),
    unggah(`foto/${pid}/${s.uidB}/formal`),
    unggah(`foto/${pid}/${s.uidT}/formal`, "isi-berkas", "image/png"),
    unggah(`materi/${pid}/A_pu_1/A_pu_1_1.pdf`, "pdf", "application/pdf"),
    unggah(`materi/${pid}/A_pu_1/A_pu_1_2.pdf`, "pdf", "application/pdf"),
    unggah(`foto/${s.pidLain}/lain1/formal`),
    unggah(`materi/${s.pidLain}/A_pu_1/A_pu_1_1.pdf`, "pdf", "application/pdf"),
    unggah(`soal/${s.ujianHapus}/g1.png`, "png", "image/png"),
    unggah(`soal/${s.ujianLepas}/g1.png`, "png", "image/png"),
    unggah(`soal/${s.ujianLain}/g1.png`, "png", "image/png"),
  ]);
  return s;
}

/** Ringkasan keadaan yang TIDAK boleh berubah oleh penolakan: untuk membuktikan "tidak ada yang tersentuh". */
async function potret(s) {
  return {
    program: await data(`program/${s.pid}`),
    jalur: await semuaJalur(dbAdmin.doc(`program/${s.pid}`)),
    keanggotaan: await idDi("keanggotaan"),
    ujian: await idDi("ujian"),
    bank: await idDi("bank_soal"),
    foto: await berkas(`foto/${s.pid}/`),
    materi: await berkas(`materi/${s.pid}/`),
    soalHapus: await berkas(`soal/${s.ujianHapus}/`),
  };
}

// ---------------------------------------------------------------------------------------------
// (a) Akses dan masukan untuk setiap aksi dan callable

describe("akses: non-admin, belum verifikasi, masukan tidak sah", () => {
  const AKSI = {
    pratinjauHapus: (p, pid) => pratinjau(p, pid),
    isiDataUji: (p, pid) => isi(p, pid),
    turunkanRekaman: (p, pid) => turunkan(p, pid),
    hapusProgram: (p, pid) => hapus(p, { programId: pid, konfirmasi: "apa saja" }),
  };

  test("akun biasa (bukan admin) ditolak permission-denied dan tidak ada yang berubah", async () => {
    const s = await semaiProgram(idProgram());
    const sebelum = await potret(s);
    for (const panggil of Object.values(AKSI)) {
      await harapGalat(panggil(biasa, s.pid), "permission-denied", "Hanya admin yang boleh melakukan ini.");
    }
    assert.deepEqual(await potret(s), sebelum);
  });

  test("akun biasa ditolak permission-denied walau masukannya tidak sah (peran diperiksa lebih dulu)", async () => {
    await harapGalat(panggilProgram(biasa, "isiDataUji", { programId: "a/b", jumlah: -5 }), "permission-denied");
    await harapGalat(hapus(biasa, { programId: 5 }), "permission-denied");
  });

  test("akun sandi belum verifikasi ditolak failed-precondition, juga bila ia admin", async () => {
    const s = await semaiProgram(idProgram());
    const sebelum = await potret(s);
    for (const pengguna of [belumVerifikasi, adminBelumVerifikasi]) {
      for (const panggil of Object.values(AKSI)) {
        await harapGalat(panggil(pengguna, s.pid), "failed-precondition", /Verifikasi email/);
      }
    }
    assert.deepEqual(await potret(s), sebelum);
  });

  test("masukan tidak sah ditolak invalid-argument: pratinjauHapus", async () => {
    for (const masukan of [{}, { programId: "a/b" }, { programId: 5 }, { programId: "" }, { programId: "..", }, { programId: "p1", ekstra: 1 }, { programId: "x".repeat(129) }]) {
      await harapGalat(panggilProgram(admin, "pratinjauHapus", masukan), "invalid-argument");
    }
  });

  test("masukan tidak sah ditolak invalid-argument: isiDataUji", async () => {
    const s = await semaiProgram(idProgram());
    // NaN dan Infinity tidak bisa dikirim: SDK klien menolak menyandikannya ke JSON.
    for (const jumlah of [0, 301, -1, 1.5, "40", null, 1e9, [], {}]) {
      await harapGalat(panggilProgram(admin, "isiDataUji", { programId: s.pid, jumlah }), "invalid-argument");
    }
    for (const masukan of [{}, { programId: "a/b" }, { programId: s.pid, ekstra: true }]) {
      await harapGalat(panggilProgram(admin, "isiDataUji", masukan), "invalid-argument");
    }
    assert.deepEqual(await idDi(`program/${s.pid}/pendaftar`).then((x) => x.filter((id) => id.startsWith("uji-"))), [], "tidak ada data uji yang terbuat");
  });

  test("masukan tidak sah ditolak invalid-argument: turunkanRekaman", async () => {
    const s = await semaiProgram(idProgram());
    for (const pertemuanId of ["tidak sah", "A_pu_99", "A_pu_01", "A_pu_0", "a/b", "", 5, "A_pu", "A_pu_1_1"]) {
      await harapGalat(panggilProgram(admin, "turunkanRekaman", { programId: s.pid, pertemuanId }), "invalid-argument");
    }
    for (const masukan of [{}, { programId: "a/b" }, { programId: s.pid, ekstra: true }]) {
      await harapGalat(panggilProgram(admin, "turunkanRekaman", masukan), "invalid-argument");
    }
    assert.equal((await data(`program/${s.pid}/pertemuan/A_pu_1`)).linkRekaman, "https://youtu.be/abc123", "tautan utuh");
  });

  test("masukan tidak sah ditolak invalid-argument: hapusProgram (dan tidak ada yang berubah)", async () => {
    const s = await semaiProgram(idProgram());
    const sebelum = await potret(s);
    const dasar = { programId: s.pid, konfirmasi: s.judul };
    for (const masukan of [
      {},
      { programId: s.pid },
      { konfirmasi: s.judul },
      { ...dasar, konfirmasi: "" },
      { ...dasar, konfirmasi: 5 },
      { ...dasar, konfirmasi: "x".repeat(121) },
      { ...dasar, programId: "a/b" },
      { ...dasar, hapusUjianIds: "u1" },
      { ...dasar, hapusUjianIds: [5] },
      { ...dasar, hapusUjianIds: ["a/b"] },
      { ...dasar, hapusUjianIds: [""] },
      { ...dasar, hapusUjianIds: [s.ujianHapus, s.ujianHapus] },
      { ...dasar, ekstra: true },
    ]) {
      await harapGalat(hapus(admin, masukan), "invalid-argument");
    }
    const g = await galatDari(hapus(admin, { ...dasar, hapusUjianIds: [s.ujianHapus, s.ujianHapus] }));
    assert.match(g.message, /Daftar memuat duplikat/);
    assert.deepEqual(await potret(s), sebelum, "program dan datanya utuh");
  });

  test("program yang tidak ada: not-found untuk semua aksi", async () => {
    await harapGalat(pratinjau(admin, "tidak-ada-1"), "not-found", "Program tidak ditemukan.");
    await harapGalat(isi(admin, "tidak-ada-1"), "not-found", "Program tidak ditemukan.");
    await harapGalat(turunkan(admin, "tidak-ada-1"), "not-found", "Program tidak ditemukan.");
    await harapGalat(hapus(admin, { programId: "tidak-ada-1", konfirmasi: "apa saja" }), "not-found", "Program tidak ditemukan.");
  });
});

// ---------------------------------------------------------------------------------------------
// (b) pratinjauHapus

describe("pratinjauHapus", () => {
  test("hitungan benar untuk program yang diisi lengkap (hanya milik program ini), dan lolos periksaKeluaran", async () => {
    const s = await semaiProgram(idProgram());
    const r = await pratinjau(admin, s.pid);
    assert.deepEqual(S.periksaKeluaran("kelolaProgram", r, "pratinjauHapus"), []);
    assert.deepEqual(r.hitungan, { pendaftar: 3, keanggotaan: 3, foto: 3, materi: 2, absen: 3 });
    assert.deepEqual(r.tryout, [
      { ujianId: s.ujianHapus, judul: "Tryout Hapus", jumlahSoal: 3 },
      { ujianId: s.ujianLepas, judul: "Tryout Lepas", jumlahSoal: 5 },
    ]);
    assert.equal(r.jumlahBankSoal, 5, "draf, perlu_revisi, diajukan, disetujui, dan draf yang dipakai; bukan milik program lain");
  });

  test("hanya baca: tidak ada dokumen atau berkas yang berubah", async () => {
    const s = await semaiProgram(idProgram());
    const sebelum = await potret(s);
    await pratinjau(admin, s.pid);
    await pratinjau(admin, s.pid);
    assert.deepEqual(await potret(s), sebelum);
    assert.equal((await data(`program/${s.pid}`)).status, "terbit");
  });

  test("jumlah soal tryout tanpa peta jumlahSoal dihitung dari dokumen soal", async () => {
    const pid = idProgram();
    await alur.seed(async (db) => {
      await setDoc(doc(db, `program/${pid}`), { ...fixtureSah("program", "bimbel lengkap 7 mapel 2 kelas 3 fase").data, judul: "Tanpa peta" });
      await setDoc(doc(db, `ujian/u-${pid}`), { judul: "Tanpa peta", status: "draf", programId: pid, subtes: [] });
      for (const n of [1, 2, 3, 4]) await setDoc(doc(db, `ujian/u-${pid}/soal/s${n}`), { subtesId: "pu", urutan: n });
    });
    const r = await pratinjau(admin, pid);
    assert.deepEqual(r.tryout, [{ ujianId: `u-${pid}`, judul: "Tanpa peta", jumlahSoal: 4 }]);
    assert.deepEqual(S.periksaKeluaran("kelolaProgram", r, "pratinjauHapus"), []);
  });

  test("program kosong: semua hitungan nol, tanpa tryout", async () => {
    const pid = idProgram();
    await alur.seed((db) => setDoc(doc(db, `program/${pid}`), { jenis: "bimbel", judul: "Kosong", status: "draf", dibuat: sekarang(), diperbarui: sekarang() }));
    const r = await pratinjau(admin, pid);
    assert.deepEqual(r, { hitungan: { pendaftar: 0, keanggotaan: 0, foto: 0, materi: 0, absen: 0 }, tryout: [], jumlahBankSoal: 0, sertifikat: { jumlah: 0, ikutDihapus: false } });
    assert.deepEqual(S.periksaKeluaran("kelolaProgram", r, "pratinjauHapus"), []);
  });

  test("berlaku untuk program non-uji dan program berstatus dihapus (sisa yang belum terhapus)", async () => {
    const a = await semaiProgram(idProgram(), { uji: false, status: "terbit" });
    assert.equal((await pratinjau(admin, a.pid)).hitungan.pendaftar, 3);
    const b = await semaiProgram(idProgram(), { status: "dihapus" });
    assert.equal((await pratinjau(admin, b.pid)).hitungan.keanggotaan, 3);
  });
});

// ---------------------------------------------------------------------------------------------
// (c) hapusProgram

describe("hapusProgram: penolakan tidak menyentuh apa pun", () => {
  test("konfirmasi salah ditolak dengan pesan kontrak", async () => {
    const s = await semaiProgram(idProgram());
    const sebelum = await potret(s);
    for (const konfirmasi of ["salah", s.judul.toLowerCase(), `${s.judul} `, ` ${s.judul}`, s.judul.slice(1)]) {
      await harapGalat(hapus(admin, { programId: s.pid, konfirmasi }), "invalid-argument", "Ketik judul program dengan benar untuk menghapus.");
    }
    assert.deepEqual(await potret(s), sebelum);
    assert.equal(sebelum.program.status, "terbit");
  });

  test("program bukan uji yang masih terbit, atau draf dan selesai yang berisi (pendaftar dan keanggotaan, tanpa dataDihapus), ditolak", async () => {
    for (const [status, dataDihapus] of [["terbit", false], ["draf", false], ["selesai", false], ["terbit", true], ["draf", true]]) {
      const s = await semaiProgram(idProgram(), { uji: false, status, dataDihapus });
      const sebelum = await potret(s);
      await harapGalat(hapus(admin, { programId: s.pid, konfirmasi: s.judul }), "failed-precondition", PESAN_BELUM_LAYAK);
      assert.deepEqual(await potret(s), sebelum, `${status} dataDihapus=${dataDihapus}`);
    }
  });

  test("konfirmasi diperiksa lebih dulu daripada kelayakan", async () => {
    const s = await semaiProgram(idProgram(), { uji: false, status: "terbit" });
    await harapGalat(hapus(admin, { programId: s.pid, konfirmasi: "salah" }), "invalid-argument", "Ketik judul program dengan benar untuk menghapus.");
  });

  test("tryout yang tidak terkait program ini ditolak (milik program lain, tanpa program, atau tidak ada)", async () => {
    const s = await semaiProgram(idProgram());
    const sebelum = await potret(s);
    for (const hapusUjianIds of [[s.ujianLain], [s.ujianBebas], ["tidak-ada-u"], [s.ujianHapus, s.ujianLain], [s.ujianHapus, "tidak-ada-u"]]) {
      await harapGalat(hapus(admin, { programId: s.pid, konfirmasi: s.judul, hapusUjianIds }), "invalid-argument", "Tryout tidak terkait program ini.");
    }
    assert.deepEqual(await potret(s), sebelum, "ditolak SEBELUM menulis apa pun: status tetap terbit, Storage dan dokumen utuh");
    assert.equal(sebelum.program.status, "terbit");
  });
});

describe("hapusProgram: penghapusan bersih", () => {
  test("program uji terhapus bersih; tryout dihapus atau dilepas; bank soal dihapus atau dilepas; yang lain utuh", async () => {
    const s = await semaiProgram(idProgram());
    const hasil = await hapus(admin, { programId: s.pid, konfirmasi: s.judul, hapusUjianIds: [s.ujianHapus] });

    assert.deepEqual(S.periksaKeluaran("hapusProgram", hasil), []);
    assert.equal(hasil.dihapus, true);
    assert.deepEqual(hasil.dilepas, [s.ujianLepas]);
    assert.deepEqual(hasil.anggota, [s.uidA, s.uidB, s.uidT].sort());

    // dokumen program dan seluruh subpohonnya (termasuk rahasia, coba, dan dokumen yang induknya sudah hilang)
    assert.equal(await ada(`program/${s.pid}`), false);
    assert.deepEqual(await semuaJalur(dbAdmin.doc(`program/${s.pid}`)), []);
    assert.deepEqual(await semuaJalur(dbAdmin.doc(`program/${s.pid}/pertemuan/A_pu_1`)), []);

    // Storage program
    assert.deepEqual(await berkas(`foto/${s.pid}/`), []);
    assert.deepEqual(await berkas(`materi/${s.pid}/`), []);

    // keanggotaan program ini terhapus; milik program lain utuh
    for (const uid of [s.uidA, s.uidB, s.uidT]) assert.equal(await ada(`keanggotaan/${uid}`), false, uid);
    assert.equal(await ada(`keanggotaan/${s.uidLain}`), true);

    // tryout yang dihapus: dokumen, soal, stimulus, sesi, pengerjaan, dan gambar soal
    assert.equal(await ada(`ujian/${s.ujianHapus}`), false);
    assert.deepEqual(await semuaJalur(dbAdmin.doc(`ujian/${s.ujianHapus}`)), []);
    for (const uid of [s.uidA, s.uidB]) {
      assert.equal(await ada(`sesi/${s.ujianHapus}_${uid}`), false);
      assert.deepEqual(await semuaJalur(dbAdmin.doc(`sesi/${s.ujianHapus}_${uid}`)), []);
    }
    assert.deepEqual(await berkas(`soal/${s.ujianHapus}/`), []);

    // tryout yang dilepas: ada, programId null, isinya utuh
    const lepas = await data(`ujian/${s.ujianLepas}`);
    assert.equal(lepas.programId, null);
    assert.equal(lepas.judul, "Tryout Lepas");
    assert.deepEqual(await idDi(`ujian/${s.ujianLepas}/soal`), ["s1", "s2"]);
    assert.equal(await ada(`sesi/${s.ujianLepas}_${s.uidA}`), true);
    assert.equal(await ada(`sesi/${s.ujianLepas}_${s.uidA}/pengerjaan/pu`), true);
    assert.deepEqual(await berkas(`soal/${s.ujianLepas}/`), [`soal/${s.ujianLepas}/g1.png`]);

    // tryout lain tidak tersentuh
    assert.equal((await data(`ujian/${s.ujianLain}`)).programId, s.pidLain);
    assert.equal((await data(`ujian/${s.ujianBebas}`)).programId, null);
    assert.deepEqual(await idDi(`ujian/${s.ujianLain}/soal`), ["s1"]);
    assert.deepEqual(await berkas(`soal/${s.ujianLain}/`), [`soal/${s.ujianLain}/g1.png`]);

    // bank soal: draf dan perlu_revisi dihapus; diajukan, disetujui, dan yang dipakai dilepas; milik program lain utuh
    assert.equal(await ada(`bank_soal/b-draf-${s.pid}`), false);
    assert.equal(await ada(`bank_soal/b-revisi-${s.pid}`), false);
    for (const [id, status] of [["b-ajuan", "diajukan"], ["b-setuju", "disetujui"], ["b-pakai", "draf"]]) {
      const b = await data(`bank_soal/${id}-${s.pid}`);
      assert.ok(b, `${id} dipertahankan`);
      assert.equal(b.programId, null, `${id} dilepas`);
      assert.equal(b.status, status, `${id} isi tidak berubah`);
      assert.equal(b.penulisUid, s.uidT, `${id} penulis tidak diubah`);
    }
    assert.equal((await data(`bank_soal/b-setuju-${s.pid}`)).dipakaiDi.length, 1);
    assert.equal((await data(`bank_soal/b-lain-${s.pid}`)).programId, s.pidLain);

    // program kembar berawalan sama utuh (dokumen, subkoleksi, dan Storage)
    assert.equal(await ada(`program/${s.pidLain}`), true);
    assert.equal(await ada(`program/${s.pidLain}/pendaftar/lain1`), true);
    assert.deepEqual(await berkas(`foto/${s.pidLain}/`), [`foto/${s.pidLain}/lain1/formal`]);
    assert.deepEqual(await berkas(`materi/${s.pidLain}/`), [`materi/${s.pidLain}/A_pu_1/A_pu_1_1.pdf`]);
  });

  test("tanpa hapusUjianIds semua tryout terkait dilepas dan tidak ada yang dihapus", async () => {
    const s = await semaiProgram(idProgram());
    const hasil = await hapus(admin, { programId: s.pid, konfirmasi: s.judul });
    assert.deepEqual(hasil.dilepas, [s.ujianHapus, s.ujianLepas].sort());
    for (const id of [s.ujianHapus, s.ujianLepas]) {
      assert.equal((await data(`ujian/${id}`)).programId, null, id);
      assert.deepEqual(await idDi(`ujian/${id}/soal`), id === s.ujianHapus ? ["s1", "s2", "s3"] : ["s1", "s2"]);
    }
    assert.equal(await ada(`ujian/${s.ujianHapus}/stimulus/st1`), true);
    assert.deepEqual(await berkas(`soal/${s.ujianHapus}/`), [`soal/${s.ujianHapus}/g1.png`], "gambar soal tryout yang dilepas utuh");
    assert.equal(await ada(`program/${s.pid}`), false);
  });

  test("tryout yang dilepas dan belum ditutup kembali menjadi draf, jadi tidak terbuka untuk akun di luar program; yang sudah ditutup tetap terbit (A-210)", async () => {
    const s = await semaiProgram(idProgram());
    const ujianTutup = `u-${s.pid}-tutup`;
    await dbAdmin.doc(`ujian/${ujianTutup}`).set({ ...(await data(`ujian/${s.ujianLepas}`)), judul: "Tryout Tutup", tutup: new Date(Date.now() - 60_000) });
    const mulai = (akun) => akun.panggil("mulaiSubtes", { ujianId: s.ujianLepas, subtesId: "pu" });
    await harapGalat(mulai(biasa), "permission-denied", "Tryout ini khusus peserta bimbel yang sudah diterima.");

    const hasil = await hapus(admin, { programId: s.pid, konfirmasi: s.judul, hapusUjianIds: [s.ujianHapus] });
    assert.deepEqual(hasil.dilepas, [s.ujianLepas, ujianTutup].sort());
    const [lepas, tutup] = [await data(`ujian/${s.ujianLepas}`), await data(`ujian/${ujianTutup}`)];
    assert.deepEqual([lepas.programId, lepas.status], [null, "draf"]);
    assert.deepEqual([tutup.programId, tutup.status], [null, "terbit"]);
    await harapGalat(mulai(biasa), "failed-precondition", "Tryout ini belum dibuka.");

    // Isi dan hasil pengerjaannya utuh.
    assert.deepEqual([lepas.judul, lepas.jumlahSoal], ["Tryout Lepas", { pu: 5 }]);
    assert.deepEqual(await idDi(`ujian/${s.ujianLepas}/soal`), ["s1", "s2"]);
    assert.equal(await ada(`sesi/${s.ujianLepas}_${s.uidA}/pengerjaan/pu`), true);
  });

  test("program bukan uji berstatus selesai dengan dataDihapus layak dihapus", async () => {
    const s = await semaiProgram(idProgram(), { uji: false, status: "selesai", dataDihapus: true });
    const hasil = await hapus(admin, { programId: s.pid, konfirmasi: s.judul, hapusUjianIds: [s.ujianHapus, s.ujianLepas] });
    assert.deepEqual(S.periksaKeluaran("hapusProgram", hasil), []);
    assert.deepEqual(hasil.dilepas, []);
    assert.equal(await ada(`program/${s.pid}`), false);
    assert.equal(await ada(`ujian/${s.ujianHapus}`), false);
    assert.equal(await ada(`ujian/${s.ujianLepas}`), false);
    assert.deepEqual(await berkas(`soal/${s.ujianLepas}/`), []);
    assert.deepEqual(await semuaJalur(dbAdmin.doc(`program/${s.pid}`)), []);
  });

  test("program seminar (tanpa keanggotaan) berstatus selesai dengan dataDihapus layak dihapus", async () => {
    const s = await semaiProgram(idProgram(), { jenis: "seminar", uji: false, status: "selesai", dataDihapus: true });
    // seminar tidak punya keanggotaan: hapus yang disemai agar tidak ada yang ikut terhitung
    await alur.seed(async (db) => {
      for (const uid of [s.uidA, s.uidB, s.uidT]) await deleteDoc(doc(db, `keanggotaan/${uid}`));
    });
    const hasil = await hapus(admin, { programId: s.pid, konfirmasi: s.judul });
    assert.deepEqual(hasil.anggota, []);
    assert.equal(await ada(`program/${s.pid}`), false);
    assert.deepEqual(await semuaJalur(dbAdmin.doc(`program/${s.pid}`)), []);
  });

  test("tidak menghapus akun Auth maupun profil pengguna anggota program", async () => {
    const peserta = await alur.akun("hapus-anggota");
    const s = await semaiProgram(idProgram(), { uidA: peserta.uid });
    const hasil = await hapus(admin, { programId: s.pid, konfirmasi: s.judul });
    assert.ok(hasil.anggota.includes(peserta.uid));
    assert.equal(await ada(`keanggotaan/${peserta.uid}`), false);
    assert.equal(await ada(`pengguna/${peserta.uid}`), true, "profil tetap ada");
    await peserta.auth.currentUser.reload(); // melempar bila akun Auth hilang
    assert.equal(typeof (await peserta.panggil("waktuServer", {})).sekarangMs, "number");
  });

  test("keanggotaan yang dalam sela sudah dialihkan ke program lain tidak ikut terhapus (invarian 2.3)", async () => {
    const s = await semaiProgram(idProgram());
    await alur.seed((db) => setDoc(doc(db, `keanggotaan/${s.uidB}`), { uid: s.uidB, programId: s.pidLain, peran: "peserta", status: "menunggu", kelas: null, mapel: [], nama: "Pindah", dibuat: sekarang(), diperbarui: sekarang() }));
    const hasil = await hapus(admin, { programId: s.pid, konfirmasi: s.judul });
    assert.deepEqual(hasil.anggota, [s.uidA, s.uidT].sort());
    assert.equal((await data(`keanggotaan/${s.uidB}`)).programId, s.pidLain);
  });

  test("program yang sudah hilang: not-found (bukan galat internal), baik setelah penghapusan maupun id acak", async () => {
    const s = await semaiProgram(idProgram());
    await hapus(admin, { programId: s.pid, konfirmasi: s.judul });
    const g = await harapGalat(hapus(admin, { programId: s.pid, konfirmasi: s.judul }), "not-found", "Program tidak ditemukan.");
    assert.notEqual(kodeGalat(g), "internal");
    await harapGalat(hapus(admin, { programId: s.pid, konfirmasi: "judul lain", hapusUjianIds: [s.ujianLepas] }), "not-found", "Program tidak ditemukan.");
    assert.equal((await data(`ujian/${s.ujianLepas}`)).programId, null, "tidak menyentuh tryout yang sudah dilepas");
  });
});

describe("hapusProgram: melanjutkan dari status dihapus", () => {
  test("program uji berstatus dihapus dengan sisa setengah jalan diselesaikan; tryout yang sudah terhapus dilewati", async () => {
    const s = await semaiProgram(idProgram(), { status: "dihapus" });
    // keadaan setelah putaran pertama terputus: Storage program, keanggotaan A, dan tryout yang akan dihapus sudah hilang
    await Promise.all([hapusBerkas(`foto/${s.pid}/`), hapusBerkas(`materi/${s.pid}/`), hapusBerkas(`soal/${s.ujianHapus}/`)]);
    await dbAdmin.doc(`keanggotaan/${s.uidA}`).delete();
    await dbAdmin.recursiveDelete(dbAdmin.doc(`ujian/${s.ujianHapus}`));
    for (const uid of [s.uidA, s.uidB]) await dbAdmin.recursiveDelete(dbAdmin.doc(`sesi/${s.ujianHapus}_${uid}`));
    await dbAdmin.doc(`bank_soal/b-draf-${s.pid}`).delete();

    const hasil = await hapus(admin, { programId: s.pid, konfirmasi: s.judul, hapusUjianIds: [s.ujianHapus] });
    assert.deepEqual(S.periksaKeluaran("hapusProgram", hasil), []);
    assert.deepEqual(hasil.dilepas, [s.ujianLepas]);
    assert.deepEqual(hasil.anggota, [s.uidB, s.uidT].sort(), "hanya yang masih tersisa pada putaran ini");
    assert.equal(await ada(`program/${s.pid}`), false);
    assert.deepEqual(await semuaJalur(dbAdmin.doc(`program/${s.pid}`)), []);
    assert.equal((await data(`ujian/${s.ujianLepas}`)).programId, null);
    assert.equal(await ada(`bank_soal/b-revisi-${s.pid}`), false);
    assert.equal((await data(`bank_soal/b-ajuan-${s.pid}`)).programId, null);
  });

  test("program bukan uji berstatus dihapus dengan dataDihapus layak dilanjutkan", async () => {
    const s = await semaiProgram(idProgram(), { uji: false, status: "dihapus", dataDihapus: true });
    const hasil = await hapus(admin, { programId: s.pid, konfirmasi: s.judul });
    assert.equal(hasil.dihapus, true);
    assert.equal(await ada(`program/${s.pid}`), false);
  });

  test("program bukan uji berstatus dihapus TANPA dataDihapus tidak layak (keadaan rusak tidak dilanjutkan)", async () => {
    const s = await semaiProgram(idProgram(), { uji: false, status: "dihapus", dataDihapus: false });
    await harapGalat(hapus(admin, { programId: s.pid, konfirmasi: s.judul }), "failed-precondition", PESAN_BELUM_LAYAK);
    assert.equal(await ada(`program/${s.pid}`), true);
  });

  test("saat melanjutkan, tryout yang ADA tetapi merujuk program lain tetap ditolak dan tidak disentuh", async () => {
    const s = await semaiProgram(idProgram(), { status: "dihapus" });
    const sebelum = await potret(s);
    await harapGalat(hapus(admin, { programId: s.pid, konfirmasi: s.judul, hapusUjianIds: [s.ujianLain] }), "invalid-argument", "Tryout tidak terkait program ini.");
    await harapGalat(hapus(admin, { programId: s.pid, konfirmasi: s.judul, hapusUjianIds: [s.ujianBebas, s.ujianHapus] }), "invalid-argument", "Tryout tidak terkait program ini.");
    assert.deepEqual(await potret(s), sebelum);
    assert.equal((await data(`ujian/${s.ujianLain}`)).programId, s.pidLain);
  });

  test("saat melanjutkan, konfirmasi judul tetap wajib dan status tetap dihapus", async () => {
    const s = await semaiProgram(idProgram(), { status: "dihapus" });
    await harapGalat(hapus(admin, { programId: s.pid, konfirmasi: "salah" }), "invalid-argument", "Ketik judul program dengan benar untuk menghapus.");
    assert.equal((await data(`program/${s.pid}`)).status, "dihapus");
  });
});

// ---------------------------------------------------------------------------------------------
// (c2) hapusProgram: draf non-uji yang masih kosong (tinjauan independen, temuan 8) dan penulis yang terlambat (temuan 3)

/**
 * Program draf bukan uji TANPA pendaftar dan keanggotaan, berisi struktur (slot, pertemuan, rahasia, meet, materi) dan satu berkas
 * materi di Storage. `ubah` menimpa kolom program (mis. penghitung atau status).
 */
async function semaiDraf(pid, ubah = {}) {
  const judul = `Draf ${pid}`;
  const dasar = fixtureSah("program", "bimbel lengkap 7 mapel 2 kelas 3 fase").data;
  await alur.seed(async (db) => {
    const tulis = (jalur, nilai) => setDoc(doc(db, jalur), nilai);
    await tulis(`program/${pid}`, { ...dasar, judul, status: "draf", uji: false, pertemuanDibuat: true, jumlahPendaftar: 0, jumlahTentor: 0, jumlahFasilitator: 0, ...ubah });
    await tulis(`program/${pid}/slot/A_pu`, { kelas: "A", mapel: "pu", tentor: [], tentorUid: [], fasilitator: [], fasilitatorUid: [], diperbarui: sekarang() });
    await tulis(`program/${pid}/pertemuan/A_pu_1`, { kelas: "A", mapel: "pu", fase: 1, judul: "A pu 1", mulai: null, selesai: null, linkRekaman: "", catatan: "", absenDibuka: false, absenSampai: null, bukaKe: 0, dibuat: sekarang(), diperbarui: sekarang(), diperbaruiOleh: null });
    await tulis(`program/${pid}/pertemuan/A_pu_1/rahasia/kunci`, { kunci: "a".repeat(64), bukaKe: 0, periodeDetik: 60, dibuat: sekarang() });
    await tulis(`program/${pid}/meet/A_pu_1`, { tautan: "https://meet.google.com/abc-defg-hij", diperbarui: sekarang(), diperbaruiOleh: "uid-admin-1" });
    await tulis(`program/${pid}/materi/A_pu_1_1`, { pertemuanId: "A_pu_1", jenis: "catatan", judul: "Catatan", teks: "isi", penulisUid: "uid-tentor-lama", dibuat: sekarang(), diperbarui: sekarang() });
  });
  await unggah(`materi/${pid}/A_pu_1/A_pu_1_1.pdf`, "pdf", "application/pdf");
  return { pid, judul };
}
const potretDraf = async (s) => ({ program: await data(`program/${s.pid}`), jalur: await semuaJalur(dbAdmin.doc(`program/${s.pid}`)), materi: await berkas(`materi/${s.pid}/`) });
const dokPendaftarDraf = (pid, uid, status = "ditolak") => ({ uid, programId: pid, jenis: "bimbel", peran: "peserta", status, kelas: null, data: { nama: "Contoh" }, dibuat: sekarang() });

describe("hapusProgram: draf non-uji yang masih kosong (hasil salin yang keliru)", () => {
  test("draf tanpa penghitung, pendaftar, dan keanggotaan terhapus bersih: dokumen, struktur, materi, dan berkas Storage", async () => {
    const s = await semaiDraf(idProgram());
    const sebelum = await potretDraf(s);
    assert.ok(sebelum.jalur.length >= 5, "ada struktur yang harus ikut terhapus");
    assert.deepEqual(sebelum.materi, [`materi/${s.pid}/A_pu_1/A_pu_1_1.pdf`]);
    const hasil = await hapus(admin, { programId: s.pid, konfirmasi: s.judul });
    assert.deepEqual(S.periksaKeluaran("hapusProgram", hasil), []);
    assert.deepEqual(hasil, { dihapus: true, dilepas: [], anggota: [] });
    assert.equal(await ada(`program/${s.pid}`), false);
    assert.deepEqual(await semuaJalur(dbAdmin.doc(`program/${s.pid}`)), []);
    assert.deepEqual(await berkas(`materi/${s.pid}/`), []);
  });

  test("draf yang hanya dokumen program (tanpa struktur) juga terhapus; penghitung yang hilang dibaca nol", async () => {
    const pid = idProgram();
    await alur.seed((db) => setDoc(doc(db, `program/${pid}`), { jenis: "bimbel", judul: "Hanya dokumen", status: "draf", dibuat: sekarang(), diperbarui: sekarang() }));
    const hasil = await hapus(admin, { programId: pid, konfirmasi: "Hanya dokumen" });
    assert.equal(hasil.dihapus, true);
    assert.equal(await ada(`program/${pid}`), false);
  });

  test("konfirmasi judul tetap wajib dan diperiksa lebih dulu; draf utuh bila salah", async () => {
    const s = await semaiDraf(idProgram());
    const sebelum = await potretDraf(s);
    await harapGalat(hapus(admin, { programId: s.pid, konfirmasi: "salah" }), "invalid-argument", "Ketik judul program dengan benar untuk menghapus.");
    assert.deepEqual(await potretDraf(s), sebelum);
  });

  for (const penghitung of ["jumlahPendaftar", "jumlahTentor", "jumlahFasilitator"]) {
    test(`draf dengan ${penghitung} > 0 ditolak walau tanpa dokumen pendaftar; setelah penghitung 0 boleh`, async () => {
      const s = await semaiDraf(idProgram(), { [penghitung]: 2 });
      const sebelum = await potretDraf(s);
      await harapGalat(hapus(admin, { programId: s.pid, konfirmasi: s.judul }), "failed-precondition", PESAN_BELUM_LAYAK);
      assert.deepEqual(await potretDraf(s), sebelum, "tidak ada yang tersentuh, status tetap draf");
      assert.equal(sebelum.program.status, "draf");
      await alur.seed((db) => setDoc(doc(db, `program/${s.pid}`), { [penghitung]: 0 }, { merge: true }));
      assert.equal((await hapus(admin, { programId: s.pid, konfirmasi: s.judul })).dihapus, true);
      assert.equal(await ada(`program/${s.pid}`), false);
    });
  }

  test("draf dengan dokumen pendaftar ditolak walau semua penghitung 0 (mis. hanya pendaftar yang ditolak)", async () => {
    const s = await semaiDraf(idProgram());
    await alur.seed((db) => setDoc(doc(db, `program/${s.pid}/pendaftar/ditolak-1`), dokPendaftarDraf(s.pid, "ditolak-1")));
    const sebelum = await potretDraf(s);
    await harapGalat(hapus(admin, { programId: s.pid, konfirmasi: s.judul }), "failed-precondition", PESAN_BELUM_LAYAK);
    assert.deepEqual(await potretDraf(s), sebelum);
    await dbAdmin.doc(`program/${s.pid}/pendaftar/ditolak-1`).delete();
    assert.equal((await hapus(admin, { programId: s.pid, konfirmasi: s.judul })).dihapus, true);
  });

  test("draf dengan keanggotaan ber-programId program ini ditolak; keanggotaan program lain tidak menghalangi dan tidak tersentuh", async () => {
    const s = await semaiDraf(idProgram());
    const lain = await semaiDraf(idProgram());
    const anggota = (uid, programId) => ({ uid, programId, peran: "peserta", status: "menunggu", kelas: null, mapel: [], nama: "Contoh", dibuat: sekarang(), diperbarui: sekarang() });
    await alur.seed(async (db) => {
      await setDoc(doc(db, `keanggotaan/anggota-${s.pid}`), anggota(`anggota-${s.pid}`, s.pid));
      await setDoc(doc(db, `keanggotaan/anggota-${lain.pid}`), anggota(`anggota-${lain.pid}`, lain.pid));
    });
    await harapGalat(hapus(admin, { programId: s.pid, konfirmasi: s.judul }), "failed-precondition", PESAN_BELUM_LAYAK);
    assert.equal(await ada(`program/${s.pid}`), true);
    assert.equal(await ada(`keanggotaan/anggota-${s.pid}`), true, "tidak ada yang terhapus");
    // keanggotaan milik program lain saja: program ini kosong
    await dbAdmin.doc(`keanggotaan/anggota-${s.pid}`).delete();
    const hasil = await hapus(admin, { programId: s.pid, konfirmasi: s.judul });
    assert.deepEqual(hasil.anggota, []);
    assert.equal(await ada(`keanggotaan/anggota-${lain.pid}`), true, "keanggotaan program lain utuh");
    assert.equal(await ada(`program/${lain.pid}`), true);
  });

  test("terbit atau selesai (bukan uji, tanpa dataDihapus) tetap ditolak walau kosong", async () => {
    for (const status of ["terbit", "selesai"]) {
      const s = await semaiDraf(idProgram(), { status });
      const sebelum = await potretDraf(s);
      await harapGalat(hapus(admin, { programId: s.pid, konfirmasi: s.judul }), "failed-precondition", PESAN_BELUM_LAYAK);
      assert.deepEqual(await potretDraf(s), sebelum, status);
    }
  });

  test("draf kosong berstatus dihapus (penghapusan yang terputus) dilanjutkan; yang berisi pendaftar tidak", async () => {
    const terputus = await semaiDraf(idProgram(), { status: "dihapus" });
    await dbAdmin.recursiveDelete(dbAdmin.doc(`program/${terputus.pid}/pertemuan/A_pu_1`)); // sisa setengah jalan
    const hasil = await hapus(admin, { programId: terputus.pid, konfirmasi: terputus.judul });
    assert.equal(hasil.dihapus, true);
    assert.equal(await ada(`program/${terputus.pid}`), false);
    assert.deepEqual(await semuaJalur(dbAdmin.doc(`program/${terputus.pid}`)), []);

    const berisi = await semaiDraf(idProgram(), { status: "dihapus" });
    await alur.seed((db) => setDoc(doc(db, `program/${berisi.pid}/pendaftar/p1`), dokPendaftarDraf(berisi.pid, "p1", "diterima")));
    await harapGalat(hapus(admin, { programId: berisi.pid, konfirmasi: berisi.judul }), "failed-precondition", PESAN_BELUM_LAYAK);
    assert.equal(await ada(`program/${berisi.pid}`), true);
  });

  test("pratinjauHapus program draf kosong mengembalikan hitungan seperti biasa (materi dihitung, lainnya nol)", async () => {
    const s = await semaiDraf(idProgram());
    const r = await pratinjau(admin, s.pid);
    assert.deepEqual(S.periksaKeluaran("kelolaProgram", r, "pratinjauHapus"), []);
    assert.deepEqual(r, { hitungan: { pendaftar: 0, keanggotaan: 0, foto: 0, materi: 1, absen: 0 }, tryout: [], jumlahBankSoal: 0, sertifikat: { jumlah: 0, ikutDihapus: false } });
  });

  test("pendaftar yang masuk sesudah pemeriksaan awal tetapi sebelum penandaan menggagalkan penghapusan (diperiksa ulang di dalam transaksi)", async () => {
    const s = await semaiDraf(idProgram());
    let disisipkan = false;
    // Kait: tepat sebelum transaksi pertama (penandaan `dihapus`), satu pendaftar muncul.
    const db = new Proxy(dbAdmin, {
      get(sasaran, nama) {
        if (nama === "runTransaction") {
          return async (...argumen) => {
            if (!disisipkan) {
              disisipkan = true;
              // Admin SDK: waktu sebagai Date (Timestamp milik Web SDK tidak diterima)
              await dbAdmin.doc(`program/${s.pid}/pendaftar/telat-1`).set({ ...dokPendaftarDraf(s.pid, "telat-1", "menunggu"), dibuat: new Date() });
            }
            return sasaran.runTransaction(...argumen);
          };
        }
        const nilai = sasaran[nama];
        return typeof nilai === "function" ? nilai.bind(sasaran) : nilai;
      },
    });
    await assert.rejects(
      K.hapusProgramLengkap(db, bucket, { programId: s.pid, konfirmasi: s.judul, hapusUjianIds: [], olehUid: "uid-admin-uji" }),
      (e) => e.code === "failed-precondition" && e.message === PESAN_BELUM_LAYAK,
    );
    assert.equal(disisipkan, true);
    assert.equal((await data(`program/${s.pid}`)).status, "draf", "tidak ditandai dihapus");
    assert.equal(await ada(`program/${s.pid}/pendaftar/telat-1`), true);
    assert.deepEqual(await berkas(`materi/${s.pid}/`), [`materi/${s.pid}/A_pu_1/A_pu_1_1.pdf`], "Storage tidak tersentuh");
  });
});

describe("hapusProgram: penulis keanggotaan yang terlambat", () => {
  test("keanggotaan yang ditulis sesudah sapuan pertama tetapi sebelum pohon dihapus ikut disapu dan dilaporkan (satu sapuan lagi)", async () => {
    const s = await semaiProgram(idProgram());
    const telat = `telat-${s.pid}`;
    let disisipkan = false;
    // Kait: batch yang melepas tryout berjalan SESUDAH sapuan keanggotaan pertama dan SEBELUM `hapusPohon`; di situ penulis terlambat muncul.
    const db = new Proxy(dbAdmin, {
      get(sasaran, nama) {
        if (nama === "batch") {
          return () => {
            const batch = sasaran.batch();
            const asli = batch.commit.bind(batch);
            batch.commit = async () => {
              if (!disisipkan) {
                disisipkan = true;
                // Admin SDK: waktu sebagai Date (Timestamp milik Web SDK tidak diterima)
                await dbAdmin.doc(`keanggotaan/${telat}`).set({ uid: telat, programId: s.pid, peran: "peserta", status: "menunggu", kelas: null, mapel: [], nama: "Terlambat", dibuat: new Date(), diperbarui: new Date() });
              }
              return asli();
            };
            return batch;
          };
        }
        const nilai = sasaran[nama];
        return typeof nilai === "function" ? nilai.bind(sasaran) : nilai;
      },
    });
    const hasil = await K.hapusProgramLengkap(db, bucket, { programId: s.pid, konfirmasi: s.judul, hapusUjianIds: [], olehUid: "uid-admin-uji" });
    assert.equal(disisipkan, true, "kait terpicu (ada tryout yang dilepas)");
    assert.equal(await ada(`keanggotaan/${telat}`), false, "penulis terlambat tidak meninggalkan keanggotaan yatim");
    assert.deepEqual(hasil.anggota, [s.uidA, s.uidB, s.uidT, telat].sort());
    assert.deepEqual(S.periksaKeluaran("hapusProgram", hasil), []);
    assert.equal(await ada(`program/${s.pid}`), false);
    assert.equal(await ada(`keanggotaan/${s.uidLain}`), true, "program lain utuh");
  });
});

describe("hapusProgram: balapan", () => {
  test("dua pemanggilan serentak: keadaan akhir bersih, galat yang sah hanya not-found atau aborted", async () => {
    const s = await semaiProgram(idProgram());
    const masukan = { programId: s.pid, konfirmasi: s.judul, hapusUjianIds: [s.ujianHapus] };
    const hasil = await Promise.allSettled([galatDari(hapus(admin, masukan)), galatDari(hapus(admin, masukan))]);
    const galat = hasil.map((h) => h.value);
    assert.ok(galat.some((g) => g === null), "setidaknya satu pemanggilan sukses");
    for (const g of galat) if (g !== null) assert.ok(["not-found", "aborted"].includes(g.code), `galat tak terduga ${g.code}: ${g.message}`);

    assert.equal(await ada(`program/${s.pid}`), false);
    assert.deepEqual(await semuaJalur(dbAdmin.doc(`program/${s.pid}`)), []);
    assert.deepEqual(await berkas(`foto/${s.pid}/`), []);
    assert.deepEqual(await berkas(`materi/${s.pid}/`), []);
    assert.deepEqual(await berkas(`soal/${s.ujianHapus}/`), []);
    assert.equal(await ada(`ujian/${s.ujianHapus}`), false);
    assert.equal((await data(`ujian/${s.ujianLepas}`)).programId, null);
    for (const uid of [s.uidA, s.uidB, s.uidT]) assert.equal(await ada(`keanggotaan/${uid}`), false);
    assert.equal(await ada(`keanggotaan/${s.uidLain}`), true);
    assert.equal(await ada(`bank_soal/b-draf-${s.pid}`), false);
    assert.equal((await data(`bank_soal/b-ajuan-${s.pid}`)).programId, null);
  });
});

// ---------------------------------------------------------------------------------------------
// (d) isiDataUji

/** Baca seluruh data uji sebuah program sebagai daftar objek. */
async function bacaDataUji(pid) {
  const awalan = `uji-${pid}-`;
  const [pendaftar, skor, keanggotaan] = await Promise.all([
    alur.bacaKoleksi(`program/${pid}/pendaftar`),
    alur.bacaKoleksi(`program/${pid}/skor`),
    alur.bacaKoleksi("keanggotaan"),
  ]);
  const milik = (daftar) => daftar.filter((d) => d.id.startsWith(awalan));
  return { pendaftar: milik(pendaftar), keanggotaan: milik(keanggotaan), skor: milik(skor) };
}
const urutNomor = (a, b) => Number(a.id.split("-").at(-1)) - Number(b.id.split("-").at(-1));
const hitungPeran = (daftar) => {
  const h = { peserta: 0, tentor: 0, fasilitator: 0 };
  for (const d of daftar) h[d.peran] += 1;
  return h;
};
const bersihId = ({ id, ...sisa }) => sisa;

async function programUji(opsi = {}) {
  const pid = idProgram("uji");
  const { status = "draf", jenis = "bimbel", uji = true, sunting = {} } = opsi;
  await alur.seed((db) => setDoc(doc(db, `program/${pid}`), { ...fixtureSah("program", "bimbel lengkap 7 mapel 2 kelas 3 fase").data, jenis, uji, status, ...sunting }));
  return pid;
}

describe("isiDataUji: syarat program", () => {
  test("program bukan uji ditolak dengan pesan kontrak dan tidak ada data yang dibuat", async () => {
    const pid = await programUji({ uji: false });
    await harapGalat(isi(admin, pid), "failed-precondition", "Hanya program uji yang boleh diisi data contoh.");
    assert.equal((await bacaDataUji(pid)).pendaftar.length, 0);
    assert.equal((await alur.baca(`program/${pid}`)).jumlahPendaftar, 0);
  });

  test("program uji seminar, selesai, dan dihapus ditolak", async () => {
    await harapGalat(isi(admin, await programUji({ jenis: "seminar" })), "failed-precondition", "Fitur ini hanya untuk program bimbel.");
    await harapGalat(isi(admin, await programUji({ status: "selesai" })), "failed-precondition", "Program yang sudah selesai tidak bisa diubah.");
    await harapGalat(isi(admin, await programUji({ status: "dihapus" })), "failed-precondition", "Program sedang dihapus.");
  });

  test("program uji berstatus terbit boleh diisi", async () => {
    const pid = await programUji({ status: "terbit" });
    assert.equal((await isi(admin, pid, 5)).dibuat, 5);
  });
});

describe("isiDataUji: hasil", () => {
  test("bawaan 40 orang: peran campuran, data sah, keanggotaan, skor konsisten, penghitung naik, tanpa akun Auth", async () => {
    const pid = await programUji();
    const r = await isi(admin, pid);
    assert.deepEqual(r, { dibuat: 40 });
    assert.deepEqual(S.periksaKeluaran("kelolaProgram", r, "isiDataUji"), []);

    const { pendaftar, keanggotaan, skor } = await bacaDataUji(pid);
    assert.equal(pendaftar.length, 40);
    assert.equal(keanggotaan.length, 40);
    assert.deepEqual(hitungPeran(pendaftar), { peserta: 28, tentor: 8, fasilitator: 4 }, "70% peserta, sisanya staf");
    assert.deepEqual(hitungPeran(keanggotaan), { peserta: 28, tentor: 8, fasilitator: 4 });
    assert.equal(skor.length, 28, "skor hanya untuk peserta");

    const program = await alur.baca(`program/${pid}`);
    assert.equal(program.jumlahPendaftar, 28);
    assert.equal(program.jumlahTentor, 8);
    assert.equal(program.jumlahFasilitator, 4);

    for (const d of pendaftar) {
      assert.deepEqual(S.periksaBentukDokumen("pendaftar", bersihId(d), d.id), [], `pendaftar ${d.id}`);
      assert.match(d.id, /^uji-uji\d+-\d+$/);
      assert.equal(d.uid, d.id);
      assert.equal(d.status, "diterima");
      assert.equal(d.email, `${d.id}@contoh.id`);
      assert.equal(d.fotoPath, `foto/${pid}/${d.id}/formal`);
      assert.match(d.data.noHp, /^08\d{7,12}$/);
    }
    for (const d of keanggotaan) {
      assert.deepEqual(S.periksaBentukDokumen("keanggotaan", bersihId(d), d.id), [], `keanggotaan ${d.id}`);
      assert.equal(d.status, "diterima");
      assert.equal(d.programId, pid);
    }
    for (const d of skor) {
      assert.deepEqual(S.periksaBentukDokumen("skor", bersihId(d), d.id), [], `skor ${d.id}`);
      assert.equal(d.uji, true);
      assert.equal(d.poin, d.hadir * 10 + d.lintas * 0 + d.bonus + d.abstrak + d.koreksi, `poin konsisten ${d.id}`);
      assert.ok(d.lintas <= d.hadir && d.hadir <= 21);
    }

    // peserta dibagi kelas bergantian; staf tanpa kelas
    const peserta = pendaftar.filter((d) => d.peran === "peserta").sort(urutNomor);
    peserta.forEach((d, i) => assert.equal(d.kelas, ["A", "B"][i % 2], `kelas ${d.id}`));
    for (const d of pendaftar.filter((x) => x.peran !== "peserta")) assert.equal(d.kelas, null);

    // tanpa dokumen absen, foto, dan akun Auth
    assert.deepEqual(await idDi(`program/${pid}/absen`), []);
    assert.deepEqual(await berkas(`foto/${pid}/`), []);
    for (const d of pendaftar.slice(0, 3)) assert.equal(await akunAuthAda(d.email), false, d.email);
  });

  test("tidak menggeser token konkurensi program (diperbarui tidak berubah)", async () => {
    const pid = await programUji();
    const sebelum = (await alur.baca(`program/${pid}`)).diperbarui.toMillis();
    await isi(admin, pid, 10);
    assert.equal((await alur.baca(`program/${pid}`)).diperbarui.toMillis(), sebelum);
  });

  test("idempoten: panggilan kedua tidak menggandakan dan penghitung tetap", async () => {
    const pid = await programUji();
    await isi(admin, pid);
    const sebelum = await bacaDataUji(pid);
    const programSebelum = await alur.baca(`program/${pid}`);
    assert.deepEqual(await isi(admin, pid), { dibuat: 0 });
    assert.deepEqual(await isi(admin, pid, 40), { dibuat: 0 });
    assert.deepEqual(await isi(admin, pid, 25), { dibuat: 0 }, "jumlah lebih kecil tidak menghapus dan tidak menambah");
    const sesudah = await bacaDataUji(pid);
    assert.equal(sesudah.pendaftar.length, 40);
    assert.deepEqual(sesudah.pendaftar.sort(urutNomor), sebelum.pendaftar.sort(urutNomor), "dokumen tidak ditulis ulang");
    const programSesudah = await alur.baca(`program/${pid}`);
    for (const k of ["jumlahPendaftar", "jumlahTentor", "jumlahFasilitator"]) assert.equal(programSesudah[k], programSebelum[k], k);
  });

  test("memperbesar jumlah hanya menambah nomor di belakang (40 lalu 50 menjadi 35 peserta, 10 tentor, 5 fasilitator)", async () => {
    const pid = await programUji();
    await isi(admin, pid, 40);
    const awal = (await bacaDataUji(pid)).pendaftar.sort(urutNomor);
    assert.deepEqual(await isi(admin, pid, 50), { dibuat: 10 });
    const { pendaftar } = await bacaDataUji(pid);
    assert.equal(pendaftar.length, 50);
    assert.deepEqual(hitungPeran(pendaftar), { peserta: 35, tentor: 10, fasilitator: 5 });
    assert.deepEqual(pendaftar.sort(urutNomor).slice(0, 40), awal, "40 pertama tidak berubah");
    const program = await alur.baca(`program/${pid}`);
    assert.deepEqual([program.jumlahPendaftar, program.jumlahTentor, program.jumlahFasilitator], [35, 10, 5]);
  });

  test("jumlah minimal 1: satu peserta", async () => {
    const pid = await programUji();
    assert.deepEqual(await isi(admin, pid, 1), { dibuat: 1 });
    const { pendaftar, skor } = await bacaDataUji(pid);
    assert.deepEqual(hitungPeran(pendaftar), { peserta: 1, tentor: 0, fasilitator: 0 });
    assert.equal(skor.length, 1);
    assert.equal((await alur.baca(`program/${pid}`)).jumlahPendaftar, 1);
  });

  test("jumlah maksimal 300: staf dibatasi 14 tentor dan 7 fasilitator, sisanya peserta; semua dokumen sah", async () => {
    const pid = await programUji();
    assert.deepEqual(await isi(admin, pid, 300), { dibuat: 300 });
    const { pendaftar, keanggotaan, skor } = await bacaDataUji(pid);
    assert.equal(pendaftar.length, 300);
    assert.equal(keanggotaan.length, 300);
    assert.deepEqual(hitungPeran(pendaftar), { peserta: 279, tentor: 14, fasilitator: 7 });
    assert.equal(skor.length, 279);
    const program = await alur.baca(`program/${pid}`);
    assert.deepEqual([program.jumlahPendaftar, program.jumlahTentor, program.jumlahFasilitator], [279, 14, 7]);
    for (const d of pendaftar) assert.deepEqual(S.periksaBentukDokumen("pendaftar", bersihId(d), d.id), [], d.id);
    for (const d of skor) assert.deepEqual(S.periksaBentukDokumen("skor", bersihId(d), d.id), [], d.id);
    assert.deepEqual(await isi(admin, pid, 300), { dibuat: 0 });
  });

  test("nomor yang hilang dilengkapi lagi pada panggilan berikutnya", async () => {
    const pid = await programUji();
    await isi(admin, pid, 12);
    await alur.seed((db) => deleteDoc(doc(db, `program/${pid}/pendaftar/uji-${pid}-4`)));
    assert.deepEqual(await isi(admin, pid, 12), { dibuat: 1 });
    assert.equal((await bacaDataUji(pid)).pendaftar.length, 12);
    assert.ok(await alur.baca(`keanggotaan/uji-${pid}-4`));
  });

  test("struktur program menentukan batas staf: 1 kelas x 3 mapel = paling banyak 3 tentor dan 3 fasilitator", async () => {
    const pid = await programUji({
      sunting: {
        kelas: ["A"],
        mapel: S.MAPEL_BAWAAN.slice(0, 3),
        fase: [{ no: 1, nama: "Fase 1", mulai: "2027-03-01", selesai: "2027-03-14" }],
      },
    });
    await isi(admin, pid, 100);
    const { pendaftar, skor } = await bacaDataUji(pid);
    assert.deepEqual(hitungPeran(pendaftar), { peserta: 94, tentor: 3, fasilitator: 3 });
    for (const d of pendaftar.filter((x) => x.peran === "peserta")) assert.equal(d.kelas, "A");
    for (const d of skor) assert.ok(d.hadir <= 3, `hadir paling banyak mapel x fase: ${d.hadir}`);
  });

  test("balapan: dua pemanggilan serentak menghasilkan keadaan akhir yang benar dan penghitung serasi dengan dokumen", async () => {
    const pid = await programUji();
    const hasil = await Promise.all([galatDari(isi(admin, pid, 60)), galatDari(isi(admin, pid, 60))]);
    for (const g of hasil) if (g !== null) assert.ok(["aborted", "already-exists"].includes(g.code), `galat tak terduga ${g.code}: ${g.message}`);
    // panggilan penutup melengkapi apa pun yang gagal; sesudahnya keadaan akhir harus tepat
    await isi(admin, pid, 60);
    const { pendaftar, skor } = await bacaDataUji(pid);
    assert.equal(pendaftar.length, 60);
    assert.deepEqual(hitungPeran(pendaftar), { peserta: 42, tentor: 12, fasilitator: 6 });
    assert.equal(skor.length, 42);
    const program = await alur.baca(`program/${pid}`);
    assert.deepEqual([program.jumlahPendaftar, program.jumlahTentor, program.jumlahFasilitator], [42, 12, 6], "penghitung = jumlah dokumen (tanpa hitung ganda)");
  });

  test("program yang diisi data uji lalu dihapus bersih (kaskade menjangkau keanggotaan dan skor uji)", async () => {
    const pid = await programUji();
    await isi(admin, pid, 20);
    const judul = (await alur.baca(`program/${pid}`)).judul;
    const hasil = await hapus(admin, { programId: pid, konfirmasi: judul });
    assert.equal(hasil.anggota.length, 20);
    assert.ok(hasil.anggota.every((uid) => uid.startsWith(`uji-${pid}-`)));
    assert.equal(await ada(`program/${pid}`), false);
    assert.deepEqual(await semuaJalur(dbAdmin.doc(`program/${pid}`)), []);
    for (const uid of hasil.anggota) assert.equal(await ada(`keanggotaan/${uid}`), false, uid);
  });

  test("program uji penuh (300 orang) dihapus bersih: 300 keanggotaan dan seluruh subpohonnya", async () => {
    const pid = await programUji();
    await isi(admin, pid, 300);
    const judul = (await alur.baca(`program/${pid}`)).judul;
    const hasil = await hapus(admin, { programId: pid, konfirmasi: judul });
    assert.deepEqual(S.periksaKeluaran("hapusProgram", hasil), []);
    assert.equal(hasil.anggota.length, 300);
    assert.equal(new Set(hasil.anggota).size, 300);
    assert.equal(await ada(`program/${pid}`), false);
    assert.deepEqual(await semuaJalur(dbAdmin.doc(`program/${pid}`)), []);
    assert.deepEqual((await idDi("keanggotaan")).filter((id) => id.startsWith(`uji-${pid}-`)), []);
  });
});

// ---------------------------------------------------------------------------------------------
// (e) turunkanRekaman

/** Program dengan empat pertemuan; tiga di antaranya punya tautan rekaman. */
async function programRekaman(opsi = {}) {
  const pid = idProgram("rek");
  const { status = "selesai", jenis = "bimbel", uji = false, adaPertemuan = true } = opsi;
  const pertemuan = (kelas, mapel, fase, linkRekaman) => ({
    kelas,
    mapel,
    fase,
    judul: `Judul ${kelas}_${mapel}_${fase}`,
    mulai: Timestamp.fromMillis(Date.now() - 7 * 86_400_000),
    selesai: Timestamp.fromMillis(Date.now() - 7 * 86_400_000 + 3_600_000),
    linkRekaman,
    catatan: "Catatan tetap",
    absenDibuka: false,
    absenSampai: null,
    bukaKe: 1,
    dibuat: sekarang(),
    diperbarui: sekarang(),
    diperbaruiOleh: null,
  });
  await alur.seed(async (db) => {
    await setDoc(doc(db, `program/${pid}`), { ...fixtureSah("program", "bimbel lengkap 7 mapel 2 kelas 3 fase").data, jenis, uji, status });
    await setDoc(doc(db, `program/${pid}0`), { ...fixtureSah("program", "bimbel lengkap 7 mapel 2 kelas 3 fase").data, status: "selesai" });
    if (!adaPertemuan) return;
    await setDoc(doc(db, `program/${pid}/pertemuan/A_pu_1`), pertemuan("A", "pu", 1, "https://youtu.be/abc123"));
    await setDoc(doc(db, `program/${pid}/pertemuan/A_pu_2`), pertemuan("A", "pu", 2, "https://drive.google.com/file/d/xyz"));
    await setDoc(doc(db, `program/${pid}/pertemuan/B_pu_1`), pertemuan("B", "pu", 1, ""));
    await setDoc(doc(db, `program/${pid}/pertemuan/B_pk_3`), pertemuan("B", "pk", 3, "https://us02web.zoom.us/rec/share/abc"));
    await setDoc(doc(db, `program/${pid}0/pertemuan/A_pu_1`), pertemuan("A", "pu", 1, "https://youtu.be/lain"));
  });
  return pid;
}
const linkDi = async (pid, id) => (await alur.baca(`program/${pid}/pertemuan/${id}`)).linkRekaman;

describe("turunkanRekaman", () => {
  test("satu pertemuan: tautannya dikosongkan, yang lain dan program tidak berubah", async () => {
    const pid = await programRekaman();
    const sebelum = await alur.baca(`program/${pid}/pertemuan/A_pu_1`);
    const r = await turunkan(admin, pid, "A_pu_1");
    assert.deepEqual(r, { diturunkan: 1 });
    assert.deepEqual(S.periksaKeluaran("kelolaProgram", r, "turunkanRekaman"), []);
    assert.equal(await linkDi(pid, "A_pu_1"), "");
    assert.equal(await linkDi(pid, "A_pu_2"), "https://drive.google.com/file/d/xyz");
    assert.equal(await linkDi(pid, "B_pk_3"), "https://us02web.zoom.us/rec/share/abc");
    assert.equal(await linkDi("" + pid + "0", "A_pu_1"), "https://youtu.be/lain", "program lain utuh");
    assert.equal((await alur.baca(`program/${pid}`)).rekamanDiturunkan, undefined, "penanda program hanya ditulis retensi");

    const sesudah = await alur.baca(`program/${pid}/pertemuan/A_pu_1`);
    const { linkRekaman: _a, diperbarui: _b, diperbaruiOleh: _c, ...tetap } = sesudah;
    const { linkRekaman: _d, diperbarui: _e, diperbaruiOleh: _f, ...tetapSebelum } = sebelum;
    assert.deepEqual(tetap, tetapSebelum, "kolom lain tidak berubah");
    assert.equal(sesudah.diperbaruiOleh, admin.uid);
    assert.ok(sesudah.diperbarui.toMillis() >= sebelum.diperbarui.toMillis());
    assert.deepEqual(S.periksaBentukDokumen("pertemuan", sesudah, "A_pu_1"), []);
  });

  test("idempoten: pertemuan yang sudah kosong menghasilkan 0 dan tidak ditulis", async () => {
    const pid = await programRekaman();
    assert.deepEqual(await turunkan(admin, pid, "A_pu_1"), { diturunkan: 1 });
    const setelahPertama = (await alur.baca(`program/${pid}/pertemuan/A_pu_1`)).diperbarui.toMillis();
    assert.deepEqual(await turunkan(admin, pid, "A_pu_1"), { diturunkan: 0 });
    assert.deepEqual(await turunkan(admin, pid, "B_pu_1"), { diturunkan: 0 }, "memang kosong dari awal");
    assert.equal((await alur.baca(`program/${pid}/pertemuan/A_pu_1`)).diperbarui.toMillis(), setelahPertama);
  });

  test("seluruh program: semua tautan dikosongkan; dokumen program tidak berubah, jadi jadwal 12 bulan retensi tetap berjalan (A-219)", async () => {
    const pid = await programRekaman();
    const sebelum = await alur.baca(`program/${pid}`);
    const r = await turunkan(admin, pid);
    assert.deepEqual(r, { diturunkan: 3 });
    assert.deepEqual(S.periksaKeluaran("kelolaProgram", r, "turunkanRekaman"), []);
    for (const id of ["A_pu_1", "A_pu_2", "B_pu_1", "B_pk_3"]) assert.equal(await linkDi(pid, id), "", id);
    assert.equal((await alur.baca(`program/${pid}/pertemuan/A_pu_1`)).diperbaruiOleh, admin.uid, "pelaku tercatat di pertemuannya");
    const program = await alur.baca(`program/${pid}`);
    assert.equal(program.rekamanDiturunkan, undefined, "penanda rekamanDiturunkan hanya ditulis retensi");
    assert.deepEqual(program, sebelum, "dokumen program tidak berubah");
    assert.equal(await linkDi(pid + "0", "A_pu_1"), "https://youtu.be/lain", "program lain utuh");
  });

  test("seluruh program diulang: 0 pertemuan berubah; rekaman yang ditempel di antaranya ikut diturunkan", async () => {
    const pid = await programRekaman();
    await turunkan(admin, pid);
    assert.deepEqual(await turunkan(admin, pid), { diturunkan: 0 });
    await dbAdmin.doc(`program/${pid}/pertemuan/A_pu_2`).update({ linkRekaman: "https://youtu.be/baru" });
    assert.deepEqual(await turunkan(admin, pid), { diturunkan: 1 });
    assert.equal(await linkDi(pid, "A_pu_2"), "");
  });

  test("seluruh program tanpa pertemuan: 0 dan tidak ada yang ditulis", async () => {
    const pid = await programRekaman({ adaPertemuan: false });
    const sebelum = await alur.baca(`program/${pid}`);
    assert.deepEqual(await turunkan(admin, pid), { diturunkan: 0 });
    assert.deepEqual(await alur.baca(`program/${pid}`), sebelum);
  });

  test("pertemuan yang tidak ada ditolak not-found tanpa mengubah apa pun", async () => {
    const pid = await programRekaman();
    await harapGalat(turunkan(admin, pid, "A_pu_9"), "not-found", "Pertemuan tidak ditemukan.");
    await harapGalat(turunkan(admin, pid, "Z_pu_1"), "not-found", "Pertemuan tidak ditemukan.");
    assert.equal(await linkDi(pid, "A_pu_1"), "https://youtu.be/abc123");
    assert.equal((await alur.baca(`program/${pid}`)).rekamanDiturunkan, undefined);
  });

  test("hanya program bimbel; program yang sedang dihapus ditolak; program selesai dan uji boleh", async () => {
    const seminar = await programRekaman({ jenis: "seminar" });
    await harapGalat(turunkan(admin, seminar), "failed-precondition", "Fitur ini hanya untuk program bimbel.");
    await harapGalat(turunkan(admin, seminar, "A_pu_1"), "failed-precondition", "Fitur ini hanya untuk program bimbel.");
    const dihapus = await programRekaman({ status: "dihapus" });
    await harapGalat(turunkan(admin, dihapus), "failed-precondition", "Program sedang dihapus.");
    await harapGalat(turunkan(admin, dihapus, "A_pu_1"), "failed-precondition", "Program sedang dihapus.");
    assert.equal(await linkDi(dihapus, "A_pu_1"), "https://youtu.be/abc123");
    const uji = await programRekaman({ uji: true, status: "terbit" });
    assert.deepEqual(await turunkan(admin, uji), { diturunkan: 3 });
  });
});
