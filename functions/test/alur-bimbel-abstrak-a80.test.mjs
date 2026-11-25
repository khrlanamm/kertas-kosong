// Tes alur aturan A-80 pada `kelolaAbstrak.tinjau` di emulator (kontrak 8.7; A-21, A-61, A-80): tinjau MENOLAK menerima abstrak
// peserta yang sudah hadir (ada dokumen `absen` untuk pertemuan YANG SAMA), karena kirim dan absen bisa bersilang. Yang dikunci:
// pesan dan kode persis, abstrak tetap `diajukan`, skor tidak berubah; `diterima` ke `diterima` tetap idempoten dan mengembalikan
// poin tersimpan (data lama yang sudah memuat absen dan abstrak diterima); `ditolak` selalu boleh; absen di pertemuan LAIN atau
// milik peserta lain tidak menghalangi; aturan berlaku sama untuk fasilitator dan admin.
//
// Tes ini lahir dari tinjauan: mutasi pada cabang itu (kondisi dimatikan, id absen salah, klausa `lama.status !== "diterima"`
// dibuang) lolos seluruh tes sebelumnya karena fixture selalu menaruh absen di pertemuan LAIN dari abstrak yang ditinjau.
// Data awal disemai langsung (rules mati); yang diuji lewat callable asli. Jalankan lewat `npm run test:emulator`.
import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { doc, Timestamp, writeBatch } from "firebase/firestore";
import { fixtureSah, galatDari as galatMentah, siapkanAlur } from "./bantu-alur-bimbel.mjs";

const S = await import("../lib/bimbel/skema.js");

const JAM = 3_600_000;
const BASIS = Date.now();
const ts = (milidetik) => Timestamp.fromMillis(milidetik);

const PESAN_A80 = "Peserta ini sudah hadir di pertemuan ini, jadi abstraknya tidak perlu diterima.";
const TEKS = "Ringkasan pertemuan dengan kata-kata sendiri, ditulis setelah menonton rekaman. ".repeat(2).trim();

/** `{code, message}` galat sebuah janji (atau null). Klien Functions menambahkan " [status]" di ujung pesan galat; dibuang di sini. */
const galatDari = async (janji) => {
  const g = await galatMentah(janji);
  return g === null ? null : { ...g, message: g.message.replace(/ \[\d{3}\]$/, "") };
};

let alur;
let admin;
let fasil;
let fasilLain;
let peserta;

before(async () => {
  alur = await siapkanAlur();
  admin = await alur.akun("a80-admin", { admin: true });
  fasil = await alur.akun("a80-fasil");
  fasilLain = await alur.akun("a80-fasil2");
  peserta = [];
  for (let i = 1; i <= 4; i++) peserta.push(await alur.akun(`a80-p${i}`));
});

after(async () => {
  await alur?.bersihkan();
});

// ---------------------------------------------------------------------------------------------
// Penyemaian data (rules mati)
// ---------------------------------------------------------------------------------------------

async function tulis(daftar) {
  await alur.seed(async (db) => {
    const batch = writeBatch(db);
    for (const [jalur, data] of daftar) batch.set(doc(db, jalur), data);
    await batch.commit();
  });
}

const dokProgram = () => ({ ...fixtureSah("program", "bimbel lengkap 7 mapel 2 kelas 3 fase").data, status: "terbit", uji: false });

const dokKeanggotaan = (uid, programId, peran = "peserta") => ({
  uid,
  programId,
  peran,
  status: "diterima",
  kelas: peran === "peserta" ? "A" : null,
  mapel: [],
  nama: "Siti Aminah",
  dibuat: ts(BASIS),
  diperbarui: ts(BASIS),
});

function dokSlot(slotId, fasilitator) {
  const [kelas, mapel] = slotId.split("_");
  return { kelas, mapel, tentor: [], tentorUid: [], fasilitator: fasilitator.map((uid) => ({ uid, nama: `Nama ${uid}` })), fasilitatorUid: [...fasilitator], diperbarui: ts(BASIS) };
}

/** Pertemuan yang sudah selesai dua jam lalu, berekaman. */
function dokPertemuan(id) {
  const [kelas, mapel, fase] = id.split("_");
  return {
    kelas,
    mapel,
    fase: Number(fase),
    judul: `Pertemuan ${id}`,
    mulai: ts(Date.now() - 4 * JAM),
    selesai: ts(Date.now() - 2 * JAM),
    linkRekaman: "https://youtu.be/abc123",
    catatan: "",
    absenDibuka: false,
    absenSampai: null,
    bukaKe: 0,
    dibuat: ts(BASIS),
    diperbarui: ts(BASIS),
    diperbaruiOleh: null,
  };
}

function dokAbsen(pid, uid, pertemuanId, poinDasar = 10) {
  const [kelasPertemuan, mapel, fase] = pertemuanId.split("_");
  return { uid, programId: pid, pertemuanId, mapel, fase: Number(fase), kelasAsal: kelasPertemuan, kelasPertemuan, lintasKelas: false, waktu: ts(BASIS), poinDasar, poinBonus: 0 };
}

const dokAbstrak = (uid, pertemuanId, status = "diajukan", poin = 0) => ({
  uid,
  pertemuanId,
  teks: TEKS,
  tautan: "",
  status,
  catatan: "",
  poin,
  dibuat: ts(BASIS),
  ditinjauOlehUid: status === "diajukan" ? null : "uid-peninjau-lama",
  ditinjauPada: status === "diajukan" ? null : ts(BASIS),
});

const dokSkor = (uid, o = {}) => ({ uid, nama: "Siti A.", kelas: "A", poin: 0, hadir: 0, lintas: 0, bonus: 0, abstrak: 0, koreksi: 0, diperbarui: ts(BASIS), ...o });

/**
 * Semai satu program bimbel dengan fasilitator `fasil` di slot A_pu dan `fasilLain` di A_ppu. `absen`: `[uid, pertemuanId]`
 * (skor yang konsisten dibuat otomatis bagi uid yang punya absen, kecuali `skor` memberi dokumennya).
 */
async function semai(pid, { pertemuan = ["A_pu_1"], anggota = [], absen = [], abstrak = [], skor = {} } = {}) {
  const daftar = [
    [`program/${pid}`, dokProgram()],
    [`program/${pid}/slot/A_pu`, dokSlot("A_pu", [fasil.uid])],
    [`program/${pid}/slot/A_ppu`, dokSlot("A_ppu", [fasilLain.uid])],
    [`keanggotaan/${fasil.uid}`, dokKeanggotaan(fasil.uid, pid, "fasilitator")],
  ];
  for (const uid of anggota) daftar.push([`keanggotaan/${uid}`, dokKeanggotaan(uid, pid)]);
  for (const id of pertemuan) daftar.push([`program/${pid}/pertemuan/${id}`, dokPertemuan(id)]);
  for (const [uid, pertemuanId] of absen) daftar.push([`program/${pid}/absen/${pertemuanId}_${uid}`, dokAbsen(pid, uid, pertemuanId)]);
  for (const a of abstrak) daftar.push([`program/${pid}/abstrak/${a.pertemuanId}_${a.uid}`, dokAbstrak(a.uid, a.pertemuanId, a.status, a.poin)]);
  const jumlahAbsen = (uid) => absen.filter(([u]) => u === uid).length;
  const abstrakDiterima = (uid) => abstrak.filter((a) => a.uid === uid && a.status === "diterima").reduce((n, a) => n + a.poin, 0);
  for (const uid of new Set([...absen.map(([u]) => u), ...abstrak.map((a) => a.uid)])) {
    if (Object.hasOwn(skor, uid)) continue;
    daftar.push([`program/${pid}/skor/${uid}`, dokSkor(uid, { hadir: jumlahAbsen(uid), abstrak: abstrakDiterima(uid), poin: jumlahAbsen(uid) * 10 + abstrakDiterima(uid) })]);
  }
  for (const [uid, o] of Object.entries(skor)) if (o !== null) daftar.push([`program/${pid}/skor/${uid}`, dokSkor(uid, o)]);
  await tulis(daftar);
}

// ---------------------------------------------------------------------------------------------
// Pembacaan keadaan
// ---------------------------------------------------------------------------------------------

const bacaAbstrak = (pid, pertemuanId, uid) => alur.baca(`program/${pid}/abstrak/${pertemuanId}_${uid}`);
const bacaSkor = (pid, uid) => alur.baca(`program/${pid}/skor/${uid}`);

/** Seluruh isi koleksi yang bisa berubah karena tinjau, tanpa tipe Timestamp (untuk membandingkan "tidak ada yang berubah"). */
async function keadaan(pid) {
  const hasil = {};
  for (const koleksi of ["abstrak", "skor", "absen", "koreksi"]) {
    const dokumen = await alur.bacaKoleksi(`program/${pid}/${koleksi}`);
    hasil[koleksi] = Object.fromEntries(dokumen.map(({ id, ...d }) => [id, JSON.parse(JSON.stringify(d))]));
  }
  return hasil;
}

const tinjau = (pelaku, pid, pertemuanId, uid, status, catatan) =>
  pelaku.panggil("kelolaAbstrak", { aksi: "tinjau", programId: pid, pertemuanId, uid, status, ...(catatan === undefined ? {} : { catatan }) });

async function harusGagal(janji, code, message, konteks) {
  const g = await galatDari(janji);
  assert.ok(g !== null, `${konteks}: harus ditolak`);
  assert.equal(g.code, code, `${konteks}: kode (pesan: ${g.message})`);
  assert.equal(g.message, message, `${konteks}: pesan`);
}

/** Skor di Firestore sama dengan hitungan dari dokumen sumbernya (absen dan abstrak diterima); kolom lain nol. */
async function skorSesuaiSumber(pid, uid, pesan) {
  const skor = await bacaSkor(pid, uid);
  assert.ok(skor !== undefined, `${pesan}: skor ada`);
  assert.deepEqual(S.periksaBentukDokumen("skor", skor, uid), [], `${pesan}: bentuk skor`);
  const milik = async (koleksi) => (await alur.bacaKoleksi(`program/${pid}/${koleksi}`)).filter((d) => d.uid === uid);
  const absen = await milik("absen");
  const abstrak = (await milik("abstrak")).filter((a) => a.status === "diterima");
  const hitungAbstrak = abstrak.reduce((n, a) => n + a.poin, 0);
  assert.deepEqual(
    { hadir: skor.hadir, abstrak: skor.abstrak, poin: skor.poin },
    { hadir: absen.length, abstrak: hitungAbstrak, poin: absen.reduce((n, a) => n + a.poinDasar + a.poinBonus, 0) + hitungAbstrak },
    `${pesan}: skor sesuai sumber`,
  );
  return skor;
}

// ---------------------------------------------------------------------------------------------
// Tes
// ---------------------------------------------------------------------------------------------

test("A-80: abstrak diajukan dan absen untuk pertemuan YANG SAMA: tinjau diterima ditolak (pesan persis), abstrak tetap diajukan, skor tak berubah", async () => {
  const P = "a80-sama";
  const [p1] = peserta;
  await semai(P, { anggota: [p1.uid], absen: [[p1.uid, "A_pu_1"]], abstrak: [{ uid: p1.uid, pertemuanId: "A_pu_1" }] });
  const awal = await keadaan(P);
  assert.equal(awal.skor[p1.uid].poin, 10, "prasyarat: skor hanya dari absen");

  await harusGagal(tinjau(fasil, P, "A_pu_1", p1.uid, "diterima"), "failed-precondition", PESAN_A80, "fasilitator");
  await harusGagal(tinjau(admin, P, "A_pu_1", p1.uid, "diterima"), "failed-precondition", PESAN_A80, "admin");
  await harusGagal(tinjau(fasil, P, "A_pu_1", p1.uid, "diterima", "Bagus."), "failed-precondition", PESAN_A80, "fasilitator dengan catatan");

  const a = await bacaAbstrak(P, "A_pu_1", p1.uid);
  assert.equal(a.status, "diajukan", "abstrak tetap diajukan");
  assert.equal(a.poin, 0);
  assert.equal(a.ditinjauOlehUid, null, "tidak tercatat sebagai ditinjau");
  assert.equal(a.catatan, "", "catatan tidak tersimpan");
  assert.deepEqual(await keadaan(P), awal, "tidak ada yang berubah: abstrak, skor, absen, koreksi");
  const skor = await bacaSkor(P, p1.uid);
  assert.deepEqual({ hadir: skor.hadir, abstrak: skor.abstrak, poin: skor.poin }, { hadir: 1, abstrak: 0, poin: 10 }, "skor.abstrak tetap 0");
});

test("A-80: penolakan tetap berlaku sesudah ditolak: diterima dari status ditolak pada peserta yang sudah hadir juga ditolak", async () => {
  const P = "a80-ditolak-lalu-diterima";
  const [p1] = peserta;
  await semai(P, { anggota: [p1.uid], absen: [[p1.uid, "A_pu_1"]], abstrak: [{ uid: p1.uid, pertemuanId: "A_pu_1", status: "ditolak" }] });
  const awal = await keadaan(P);
  await harusGagal(tinjau(fasil, P, "A_pu_1", p1.uid, "diterima"), "failed-precondition", PESAN_A80, "dari ditolak");
  assert.deepEqual(await keadaan(P), awal, "tidak ada yang berubah");
  assert.equal((await bacaAbstrak(P, "A_pu_1", p1.uid)).status, "ditolak");
});

test("A-80: ditolak tetap boleh walau peserta sudah hadir; poin kembali ke yang seharusnya dan skor sesuai sumber", async () => {
  const P = "a80-tolak-boleh";
  const [p1] = peserta;
  await semai(P, { anggota: [p1.uid], absen: [[p1.uid, "A_pu_1"]], abstrak: [{ uid: p1.uid, pertemuanId: "A_pu_1" }] });
  assert.deepEqual(await tinjau(fasil, P, "A_pu_1", p1.uid, "ditolak", "Kamu sudah hadir, abstrak tidak perlu."), { poin: 0 });
  const a = await bacaAbstrak(P, "A_pu_1", p1.uid);
  assert.equal(a.status, "ditolak");
  assert.equal(a.poin, 0);
  assert.equal(a.catatan, "Kamu sudah hadir, abstrak tidak perlu.");
  assert.equal(a.ditinjauOlehUid, fasil.uid);
  const skor = await skorSesuaiSumber(P, p1.uid, "setelah ditolak");
  assert.deepEqual({ hadir: skor.hadir, abstrak: skor.abstrak, poin: skor.poin }, { hadir: 1, abstrak: 0, poin: 10 });
  // Ditolak lagi: idempoten.
  assert.deepEqual(await tinjau(admin, P, "A_pu_1", p1.uid, "ditolak"), { poin: 0 });
  await skorSesuaiSumber(P, p1.uid, "ditolak dua kali");
});

test("A-80: diterima ke diterima tetap idempoten dan mengembalikan poin tersimpan walau absen ada (data lama); diterima ke ditolak mencabut poin abstrak saja", async () => {
  const P = "a80-diterima-lama";
  const [p1] = peserta;
  // Data lama: abstrak sudah diterima (5) dan absen untuk pertemuan yang sama ada; skor memuat keduanya (10 + 5).
  await semai(P, { anggota: [p1.uid], absen: [[p1.uid, "A_pu_1"]], abstrak: [{ uid: p1.uid, pertemuanId: "A_pu_1", status: "diterima", poin: 5 }] });
  const awal = await bacaSkor(P, p1.uid);
  assert.deepEqual({ hadir: awal.hadir, abstrak: awal.abstrak, poin: awal.poin }, { hadir: 1, abstrak: 5, poin: 15 }, "prasyarat");

  // Pengaturan poin berubah: yang tersimpan (5) yang dikembalikan, bukan pengaturan sekarang.
  await tulis([[`program/${P}`, { ...dokProgram(), poin: { ...dokProgram().poin, abstrak: 9 } }]]);
  assert.deepEqual(await tinjau(fasil, P, "A_pu_1", p1.uid, "diterima"), { poin: 5 }, "fasilitator");
  assert.deepEqual(await tinjau(admin, P, "A_pu_1", p1.uid, "diterima", "Tetap diterima."), { poin: 5 }, "admin");
  const a = await bacaAbstrak(P, "A_pu_1", p1.uid);
  assert.equal(a.status, "diterima");
  assert.equal(a.poin, 5);
  const skor = await bacaSkor(P, p1.uid);
  assert.deepEqual({ hadir: skor.hadir, abstrak: skor.abstrak, poin: skor.poin }, { hadir: 1, abstrak: 5, poin: 15 }, "skor tidak berubah");

  // Diterima ke ditolak: hanya poin abstrak yang dicabut.
  assert.deepEqual(await tinjau(fasil, P, "A_pu_1", p1.uid, "ditolak"), { poin: 0 });
  const akhir = await skorSesuaiSumber(P, p1.uid, "setelah dicabut");
  assert.deepEqual({ hadir: akhir.hadir, abstrak: akhir.abstrak, poin: akhir.poin }, { hadir: 1, abstrak: 0, poin: 10 });
  // Sesudah dicabut, menerimanya lagi ditolak karena peserta sudah hadir.
  await harusGagal(tinjau(fasil, P, "A_pu_1", p1.uid, "diterima"), "failed-precondition", PESAN_A80, "diterima lagi sesudah dicabut");
  assert.equal((await bacaAbstrak(P, "A_pu_1", p1.uid)).status, "ditolak");
});

test("A-80: absen di pertemuan LAIN, atau absen peserta lain di pertemuan yang sama, tidak menghalangi", async () => {
  const P = "a80-lain";
  const [p1, p2] = peserta;
  await semai(P, {
    pertemuan: ["A_pu_1", "A_pu_2", "A_ppu_1"],
    anggota: [p1.uid, p2.uid],
    absen: [
      [p1.uid, "A_pu_2"], // peserta yang sama, fase lain
      [p1.uid, "A_ppu_1"], // peserta yang sama, mapel lain
      [p2.uid, "A_pu_1"], // peserta lain, pertemuan yang sama
    ],
    abstrak: [{ uid: p1.uid, pertemuanId: "A_pu_1" }],
  });
  assert.deepEqual(await tinjau(fasil, P, "A_pu_1", p1.uid, "diterima"), { poin: 5 });
  const skor = await skorSesuaiSumber(P, p1.uid, "diterima");
  assert.deepEqual({ hadir: skor.hadir, abstrak: skor.abstrak, poin: skor.poin }, { hadir: 2, abstrak: 5, poin: 25 });
  assert.equal((await bacaAbstrak(P, "A_pu_1", p1.uid)).status, "diterima");
  const skorLain = await bacaSkor(P, p2.uid);
  assert.deepEqual({ hadir: skorLain.hadir, abstrak: skorLain.abstrak, poin: skorLain.poin }, { hadir: 1, abstrak: 0, poin: 10 }, "skor peserta lain tidak tersentuh");
});

test("A-80: aturan mengikuti pertemuan yang ditinjau: hadir di pertemuan itu menolak, hadir di pertemuan lain tidak (dua abstrak peserta yang sama)", async () => {
  const P = "a80-dua-abstrak";
  const [p1] = peserta;
  await semai(P, {
    pertemuan: ["A_pu_1", "A_pu_2"],
    anggota: [p1.uid],
    absen: [[p1.uid, "A_pu_2"]],
    abstrak: [{ uid: p1.uid, pertemuanId: "A_pu_1" }, { uid: p1.uid, pertemuanId: "A_pu_2" }],
  });
  assert.deepEqual(await tinjau(fasil, P, "A_pu_1", p1.uid, "diterima"), { poin: 5 }, "tidak hadir di A_pu_1");
  await harusGagal(tinjau(fasil, P, "A_pu_2", p1.uid, "diterima"), "failed-precondition", PESAN_A80, "hadir di A_pu_2");
  assert.equal((await bacaAbstrak(P, "A_pu_2", p1.uid)).status, "diajukan");
  const skor = await skorSesuaiSumber(P, p1.uid, "akhir");
  assert.deepEqual({ hadir: skor.hadir, abstrak: skor.abstrak, poin: skor.poin }, { hadir: 1, abstrak: 5, poin: 15 });
});

test("A-80: hak peninjau tetap diperiksa lebih dulu: orang luar dan fasilitator slot lain tidak belajar apakah peserta sudah hadir", async () => {
  const P = "a80-hak";
  const [p1] = peserta;
  await semai(P, { anggota: [p1.uid], absen: [[p1.uid, "A_pu_1"]], abstrak: [{ uid: p1.uid, pertemuanId: "A_pu_1" }] });
  const awal = await keadaan(P);
  const bukanPeninjau = "Hanya fasilitator kelas ini yang bisa meninjau abstrak.";
  await harusGagal(tinjau(fasilLain, P, "A_pu_1", p1.uid, "diterima"), "permission-denied", bukanPeninjau, "fasilitator slot lain");
  await harusGagal(tinjau(p1, P, "A_pu_1", p1.uid, "diterima"), "permission-denied", bukanPeninjau, "peserta sendiri");
  assert.deepEqual(await keadaan(P), awal);
});
