// Tes alur abstrak di emulator (kontrak bagian 3, 4.10, 4.12, 5, 6, 8.7, 8.12; A-21, A-30, A-58, A-61). Mencakup
// `kelolaAbstrak.{kirim, tinjau}`: gerbang peran, bentuk masukan, setiap cabang syarat kirim (kelas, selesai, rekaman, absen,
// batas hari), siklus dokumen (buat, ubah, terkunci saat diterima, kirim ulang setelah ditolak), semua transisi tinjau
// dengan `skor.abstrak` dan `skor.poin` yang benar dan tidak ganda, serta balapan.
//
// Data awal disemai langsung (rules mati); yang diuji lewat callable asli. Fungsi di emulator memakai jam NYATA, jadi
// jadwal pertemuan disemai relatif `Date.now()` dan batas hari diuji dengan selisih beberapa menit di kedua sisi.
// Tes balapan menegaskan KEADAAN AKHIR yang konsisten dan himpunan galat yang sah, bukan siapa yang menang.
// Jalankan lewat `npm run test:emulator` (ikut pola test/alur*.test.mjs).
import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { deleteDoc, doc, Timestamp, writeBatch } from "firebase/firestore";
import { buatKlien, tutupKlien } from "./bantu.mjs";
import { PROYEK, fixtureSah, galatDari as galatMentah, siapkanAlur } from "./bantu-alur-bimbel.mjs";

const S = await import("../lib/bimbel/skema.js");

const MENIT = 60_000;
const JAM = 60 * MENIT;
const HARI = 24 * JAM;
const BASIS = Date.now();
const ts = (milidetik) => Timestamp.fromMillis(milidetik);
const ms = (v) => (v !== null && typeof v === "object" && typeof v.toMillis === "function" ? v.toMillis() : v);

const SIBUK = "Server sedang sibuk. Coba lagi.";
const PESAN_DITERIMA = "Abstrak yang sudah diterima tidak bisa diubah.";
const TEKS = "Ringkasan pertemuan dengan kata-kata sendiri, ditulis setelah menonton rekaman. ".repeat(2).trim();
const TEKS_LAIN = "Catatan versi kedua tentang pertemuan ini, ditulis ulang dengan lebih rinci dan runtut. ".repeat(2).trim();

/** `{code, message}` galat sebuah janji (atau null). Klien Functions menambahkan " [status]" di ujung pesan galat; dibuang di sini. */
const galatDari = async (janji) => {
  const g = await galatMentah(janji);
  return g === null ? null : { ...g, message: g.message.replace(/ \[\d{3}\]$/, "") };
};

/** Ringkasan hasil `Promise.allSettled`: `{ok: true, nilai}` atau `{ok: false, code, message}`. */
const ringkas = (h) =>
  h.status === "fulfilled"
    ? { ok: true, nilai: h.value }
    : {
        ok: false,
        code: String(h.reason?.code ?? "").replace(/^functions\//, ""),
        message: String(h.reason?.message ?? "").replace(/ \[\d{3}\]$/, ""),
      };

let alur;
let admin;
let biasa;
let belumVerifikasi;
let tamu;
let fasil;
let fasilLain;
let tentor;
let peserta;
const klienLain = [];

before(async () => {
  alur = await siapkanAlur();
  admin = await alur.akun("abstrak-admin", { admin: true });
  biasa = await alur.akun("abstrak-biasa");
  belumVerifikasi = await alur.akun("abstrak-belum", { terverifikasi: false });
  tamu = buatKlien(PROYEK, "abstrak-tamu", klienLain);
  fasil = await alur.akun("abstrak-fasil");
  fasilLain = await alur.akun("abstrak-fasil2");
  tentor = await alur.akun("abstrak-tentor");
  peserta = [];
  for (let i = 1; i <= 6; i++) peserta.push(await alur.akun(`abstrak-p${i}`));
});

after(async () => {
  await tutupKlien(klienLain);
  await alur?.bersihkan();
});

// ---------------------------------------------------------------------------------------------
// Penyemaian data (rules mati)
// ---------------------------------------------------------------------------------------------

async function tulis(daftar) {
  await alur.seed(async (db) => {
    for (let i = 0; i < daftar.length; i += 300) {
      const batch = writeBatch(db);
      for (const [jalur, data] of daftar.slice(i, i + 300)) batch.set(doc(db, jalur), data);
      await batch.commit();
    }
  });
}

const dokProgram = (ubah = {}) => {
  const f = fixtureSah("program", "bimbel lengkap 7 mapel 2 kelas 3 fase").data;
  const { poin, ...sisa } = ubah;
  return { ...f, status: "terbit", uji: false, ...sisa, poin: { ...f.poin, ...poin } };
};

const dokKeanggotaan = (uid, { programId, peran = "peserta", status = "diterima", kelas = "A", mapel = [], nama = "Siti Aminah" }) => ({
  uid,
  programId,
  peran,
  status,
  kelas: peran === "peserta" ? kelas : null,
  mapel,
  nama,
  dibuat: ts(BASIS),
  diperbarui: ts(BASIS),
});

function dokSlot(slotId, { tentor: t = [], fasilitator: f = [] } = {}) {
  const [kelas, mapel] = slotId.split("_");
  const anggota = (u) => ({ uid: u, nama: `Nama ${u}` });
  return { kelas, mapel, tentor: t.map(anggota), tentorUid: [...t], fasilitator: f.map(anggota), fasilitatorUid: [...f], diperbarui: ts(BASIS) };
}

/** Pertemuan yang sudah selesai dua jam lalu, berekaman. `jadwal: false` = belum dijadwalkan (mulai dan selesai null). */
function dokPertemuan(id, { selesaiMs = Date.now() - 2 * JAM, linkRekaman = "https://youtu.be/abc123", jadwal = true } = {}) {
  const [kelas, mapel, fase] = id.split("_");
  return {
    kelas,
    mapel,
    fase: Number(fase),
    judul: `Pertemuan ${id}`,
    mulai: jadwal ? ts(selesaiMs - 2 * JAM) : null,
    selesai: jadwal ? ts(selesaiMs) : null,
    linkRekaman,
    catatan: "",
    absenDibuka: false,
    absenSampai: null,
    bukaKe: 0,
    dibuat: ts(BASIS),
    diperbarui: ts(BASIS),
    diperbaruiOleh: null,
  };
}

function dokAbsen(pid, { uid, pertemuanId, poinDasar = 10, poinBonus = 0, lintas = false }) {
  const [kelasPertemuan, mapel, fase] = pertemuanId.split("_");
  return {
    uid,
    programId: pid,
    pertemuanId,
    mapel,
    fase: Number(fase),
    kelasAsal: lintas ? (kelasPertemuan === "A" ? "B" : "A") : kelasPertemuan,
    kelasPertemuan,
    lintasKelas: lintas,
    waktu: ts(BASIS),
    poinDasar,
    poinBonus,
  };
}

const dokAbstrak = ({ uid, pertemuanId, status = "diajukan", poin = 0, teks = TEKS, tautan = "", catatan = "" }) => ({
  uid,
  pertemuanId,
  teks,
  tautan,
  status,
  catatan,
  poin,
  dibuat: ts(BASIS),
  ditinjauOlehUid: status === "diajukan" ? null : "uid-peninjau-lama",
  ditinjauPada: status === "diajukan" ? null : ts(BASIS),
});

const dokSkor = (uid, o = {}) => ({ uid, nama: "Siti A.", kelas: "A", poin: 0, hadir: 0, lintas: 0, bonus: 0, abstrak: 0, koreksi: 0, diperbarui: ts(BASIS), ...o });

function dokPendaftarPeserta(pid, uid, { status = "diterima", kelas = "A", nama = "Siti Aminah" } = {}) {
  const f = fixtureSah("pendaftar", "peserta dewasa gap year, diterima berkelas").data;
  const d = {
    ...f,
    uid,
    email: `${uid}@contoh.id`,
    programId: pid,
    peran: "peserta",
    status,
    kelas,
    fotoPath: `foto/${pid}/${uid}/formal`,
    data: { ...f.data, nama },
    catatanAdmin: "",
    dibuat: ts(BASIS),
    diperbarui: ts(BASIS),
  };
  delete d.diputuskanOleh;
  delete d.diputuskanPada;
  return d;
}

/**
 * Semai satu program bimbel dengan: peserta (`{uid, kelas?, status?, nama?, programId?, tanpaKeanggotaan?}`), tiga staf tetap
 * (fasilitator `A_pu`, tentor `A_pu`, fasilitator `A_ppu`), slot, pertemuan, absen, abstrak, koreksi, dan skor. Satu uid hanya punya satu
 * dokumen `keanggotaan` (invarian 1), jadi uid yang dipakai ulang di program lain ditimpa.
 */
async function semai(pid, { program = {}, peserta: daftarPeserta = [], pertemuan = [], absen = [], abstrak = [], koreksi = [], skor = [], pendaftar = false, seminar = false } = {}) {
  const dasar = seminar ? { ...fixtureSah("program", "seminar lama dengan kuota besar").data, status: "terbit" } : dokProgram();
  const daftar = [[`program/${pid}`, { ...dasar, ...program }]];
  if (!seminar) {
    daftar.push([`program/${pid}/slot/A_pu`, dokSlot("A_pu", { tentor: [tentor.uid], fasilitator: [fasil.uid] })]);
    daftar.push([`program/${pid}/slot/A_ppu`, dokSlot("A_ppu", { fasilitator: [fasilLain.uid] })]);
    daftar.push([`keanggotaan/${fasil.uid}`, dokKeanggotaan(fasil.uid, { programId: pid, peran: "fasilitator", mapel: ["pu"] })]);
    daftar.push([`keanggotaan/${tentor.uid}`, dokKeanggotaan(tentor.uid, { programId: pid, peran: "tentor", mapel: ["pu"] })]);
    daftar.push([`keanggotaan/${fasilLain.uid}`, dokKeanggotaan(fasilLain.uid, { programId: pid, peran: "fasilitator", mapel: ["ppu"] })]);
  }
  for (const p of daftarPeserta) {
    const { uid, tanpaKeanggotaan = false, ...sisa } = p;
    if (!tanpaKeanggotaan) daftar.push([`keanggotaan/${uid}`, dokKeanggotaan(uid, { programId: pid, ...sisa })]);
    if (pendaftar) daftar.push([`program/${pid}/pendaftar/${uid}`, dokPendaftarPeserta(pid, uid, sisa)]);
  }
  for (const [id, o] of pertemuan) daftar.push([`program/${pid}/pertemuan/${id}`, dokPertemuan(id, o)]);
  for (const a of absen) daftar.push([`program/${pid}/absen/${a.pertemuanId}_${a.uid}`, dokAbsen(pid, a)]);
  for (const a of abstrak) daftar.push([`program/${pid}/abstrak/${a.pertemuanId}_${a.uid}`, dokAbstrak(a)]);
  koreksi.forEach((k, i) => daftar.push([`program/${pid}/koreksi/k-${k.uid}-${i}`, { uid: k.uid, delta: k.delta, alasan: "Koreksi contoh", olehUid: null, waktu: ts(BASIS) }]));
  for (const s of skor) daftar.push([`program/${pid}/skor/${s.uid}`, dokSkor(s.uid, s)]);
  await tulis(daftar);
}

// ---------------------------------------------------------------------------------------------
// Pembacaan keadaan dan pemeriksaan konsistensi
// ---------------------------------------------------------------------------------------------

const bacaAbstrak = (pid, pertemuanId, uid) => alur.baca(`program/${pid}/abstrak/${pertemuanId}_${uid}`);
const bacaSkor = (pid, uid) => alur.baca(`program/${pid}/skor/${uid}`);

/** Seluruh isi koleksi yang bisa berubah karena abstrak, tanpa tipe Timestamp (untuk membandingkan "tidak ada yang berubah"). */
async function keadaan(pid) {
  const hasil = {};
  for (const koleksi of ["abstrak", "skor", "absen", "koreksi"]) {
    const dokumen = await alur.bacaKoleksi(`program/${pid}/${koleksi}`);
    hasil[koleksi] = Object.fromEntries(dokumen.map(({ id, ...d }) => [id, JSON.parse(JSON.stringify(d))]));
  }
  return hasil;
}

/**
 * Skor yang seharusnya, dihitung langsung dari dokumen sumber (absen, koreksi, abstrak diterima) tanpa kode produksi:
 * `poin = Σ(poinDasar + poinBonus) + skor.abstrak + skor.koreksi` (invarian 11).
 */
async function skorDariSumber(pid, uid) {
  const milik = async (koleksi) => (await alur.bacaKoleksi(`program/${pid}/${koleksi}`)).filter((d) => d.uid === uid);
  const [absen, koreksi, abstrak] = await Promise.all([milik("absen"), milik("koreksi"), milik("abstrak")]);
  const jumlah = (daftar, f) => daftar.reduce((s, x) => s + f(x), 0);
  const hasil = {
    hadir: absen.length,
    lintas: absen.filter((a) => a.lintasKelas === true).length,
    bonus: jumlah(absen, (a) => a.poinBonus),
    abstrak: jumlah(abstrak.filter((a) => a.status === "diterima"), (a) => a.poin),
    koreksi: jumlah(koreksi, (k) => k.delta),
  };
  return { ...hasil, poin: jumlah(absen, (a) => a.poinDasar + a.poinBonus) + hasil.abstrak + hasil.koreksi };
}

/** Skor di Firestore sama dengan skor dari sumbernya, dan bentuknya sah. */
async function skorSesuaiSumber(pid, uid, pesan = "") {
  const skor = await bacaSkor(pid, uid);
  assert.ok(skor !== undefined, `${pesan} skor ada`);
  assert.deepEqual(S.periksaBentukDokumen("skor", skor, uid), [], `${pesan} bentuk skor`);
  const harapan = await skorDariSumber(pid, uid);
  assert.deepEqual({ hadir: skor.hadir, lintas: skor.lintas, bonus: skor.bonus, abstrak: skor.abstrak, koreksi: skor.koreksi, poin: skor.poin }, harapan, `${pesan} skor sesuai sumber`);
  return skor;
}

/** Semua abstrak milik uid sah menurut skema dan konsisten dengan statusnya. */
async function abstrakSah(pid, uid) {
  const semua = (await alur.bacaKoleksi(`program/${pid}/abstrak`)).filter((d) => d.uid === uid);
  for (const { id, ...d } of semua) {
    assert.deepEqual(S.periksaBentukDokumen("abstrak", d, id), [], `abstrak ${id} sah menurut skema`);
    if (d.status !== "diterima") assert.equal(d.poin, 0, `abstrak ${id}: yang tidak diterima berpoin 0`);
  }
  return semua;
}

// ---------------------------------------------------------------------------------------------
// Pemanggilan
// ---------------------------------------------------------------------------------------------

const kelola = (pelaku, data) => pelaku.panggil("kelolaAbstrak", data);
const kirim = (pelaku, pid, pertemuanId, teks = TEKS, tautan) =>
  kelola(pelaku, { aksi: "kirim", programId: pid, pertemuanId, teks, ...(tautan === undefined ? {} : { tautan }) });
const tinjau = (pelaku, pid, pertemuanId, uid, status, catatan) =>
  kelola(pelaku, { aksi: "tinjau", programId: pid, pertemuanId, uid, status, ...(catatan === undefined ? {} : { catatan }) });
const keluaranSah = (aksi, r) => assert.deepEqual(S.periksaKeluaran("kelolaAbstrak", r, aksi), [], `keluaran ${aksi} sesuai skema`);

/** Penanda "hapus kunci ini dari masukan": SDK klien mengubah `undefined` menjadi `null`, jadi kunci yang hilang harus benar-benar dibuang. */
const HILANG = Symbol("hilang");
function susun(dasar, ubah) {
  const hasil = { ...dasar };
  for (const [k, v] of Object.entries(ubah)) {
    if (v === HILANG) delete hasil[k];
    else hasil[k] = v;
  }
  return hasil;
}

/** Panggilan harus gagal dengan kode dan pesan ini. */
async function harusGagal(janji, code, message, konteks = "") {
  const g = await galatDari(janji);
  assert.ok(g !== null, `${konteks}: harus ditolak`);
  assert.equal(g.code, code, `${konteks}: kode (pesan: ${g.message})`);
  if (message instanceof RegExp) assert.match(g.message, message, `${konteks}: pesan`);
  else assert.equal(g.message, message, `${konteks}: pesan`);
}

// ---------------------------------------------------------------------------------------------
// Gerbang peran
// ---------------------------------------------------------------------------------------------

test("gerbang: tamu, akun belum verifikasi, bukan anggota, staf, dan admin bukan peserta ditolak untuk kirim; non-peninjau untuk tinjau", async () => {
  const P = "abs-gerbang";
  const [p1, p2, p3] = peserta;
  await semai(P, {
    peserta: [{ uid: p1.uid }, { uid: p2.uid, status: "menunggu" }, { uid: p3.uid, programId: "program-lain" }],
    pertemuan: [["A_pu_1", {}]],
    abstrak: [{ uid: p1.uid, pertemuanId: "A_pu_1" }],
  });
  const awal = await keadaan(P);

  for (const masukan of [
    { aksi: "kirim", programId: P, pertemuanId: "A_pu_1", teks: TEKS },
    { aksi: "tinjau", programId: P, pertemuanId: "A_pu_1", uid: p1.uid, status: "diterima" },
  ]) {
    await harusGagal(tamu.panggil("kelolaAbstrak", masukan), "unauthenticated", "Silakan masuk terlebih dahulu.", `tamu ${masukan.aksi}`);
    await harusGagal(belumVerifikasi.panggil("kelolaAbstrak", masukan), "failed-precondition", "Verifikasi email kamu terlebih dahulu.", `belum verifikasi ${masukan.aksi}`);
  }

  const bukanPeserta = "Hanya peserta program ini yang bisa mengirim abstrak.";
  for (const [siapa, pelaku] of [
    ["akun biasa bukan anggota", biasa],
    ["peserta yang masih menunggu", p2],
    ["peserta program lain", p3],
    ["tentor slot ini", tentor],
    ["fasilitator slot ini", fasil],
    ["admin yang bukan peserta", admin],
  ]) {
    await harusGagal(kirim(pelaku, P, "A_pu_1"), "permission-denied", bukanPeserta, `kirim: ${siapa}`);
  }

  const bukanPeninjau = "Hanya fasilitator kelas ini yang bisa meninjau abstrak.";
  for (const [siapa, pelaku] of [
    ["akun biasa bukan anggota", biasa],
    ["peserta pemilik abstrak", p1],
    ["peserta yang masih menunggu", p2],
    ["tentor slot ini", tentor],
    ["fasilitator slot lain", fasilLain],
  ]) {
    await harusGagal(tinjau(pelaku, P, "A_pu_1", p1.uid, "diterima"), "permission-denied", bukanPeninjau, `tinjau: ${siapa}`);
  }
  assert.deepEqual(await keadaan(P), awal, "tidak ada yang berubah");
});

test("tinjau: hak pemanggil diperiksa sebelum keberadaan abstrak dan peserta, jadi orang luar tidak bisa menguji abstrak", async () => {
  const P = "abs-hak-dulu";
  const [p1] = peserta;
  await semai(P, { peserta: [{ uid: p1.uid }], pertemuan: [["A_pu_1", {}]] });
  // Abstrak tidak ada: peninjau sah mendapat "tidak ditemukan", orang luar tetap "ditolak" (bukan petunjuk keberadaan).
  await harusGagal(tinjau(fasil, P, "A_pu_1", p1.uid, "diterima"), "not-found", "Abstrak tidak ditemukan.", "fasilitator sah");
  await harusGagal(tinjau(biasa, P, "A_pu_1", p1.uid, "diterima"), "permission-denied", /^Hanya fasilitator/, "orang luar, abstrak tidak ada");
  await harusGagal(tinjau(biasa, P, "A_pu_1", "uid-tidak-ada", "diterima"), "permission-denied", /^Hanya fasilitator/, "orang luar, uid tidak ada");
  await harusGagal(tinjau(p1, P, "A_pu_1", p1.uid, "diterima"), "permission-denied", /^Hanya fasilitator/, "peserta sendiri");
});

test("tinjau: fasilitator yang sudah dikeluarkan dari slot kehilangan hak (invarian 13); fasilitator slot lain tidak berhak atas slot ini", async () => {
  const P = "abs-slot";
  const [p1] = peserta;
  await semai(P, {
    peserta: [{ uid: p1.uid }],
    pertemuan: [["A_pu_1", {}]],
    abstrak: [{ uid: p1.uid, pertemuanId: "A_pu_1" }],
  });
  // Fasilitator dikeluarkan dari slot A_pu (slot kosong).
  await tulis([[`program/${P}/slot/A_pu`, dokSlot("A_pu", { tentor: [tentor.uid], fasilitator: [] })]]);
  const awal = await keadaan(P);
  await harusGagal(tinjau(fasil, P, "A_pu_1", p1.uid, "diterima"), "permission-denied", /^Hanya fasilitator/, "fasilitator yang sudah keluar");
  await harusGagal(tinjau(fasilLain, P, "A_pu_1", p1.uid, "diterima"), "permission-denied", /^Hanya fasilitator/, "fasilitator slot lain");
  assert.deepEqual(await keadaan(P), awal);
  // Dikembalikan ke slot: boleh lagi.
  await tulis([[`program/${P}/slot/A_pu`, dokSlot("A_pu", { tentor: [tentor.uid], fasilitator: [fasil.uid] })]]);
  assert.deepEqual(await tinjau(fasil, P, "A_pu_1", p1.uid, "diterima"), { poin: 5 });
});

test("tinjau: slot ditentukan oleh kelas dan mapel pertemuan: fasilitator A_pu tidak bisa meninjau pertemuan B_pu atau A_ppu", async () => {
  const P = "abs-slot-lain";
  const [p1] = peserta;
  await semai(P, {
    peserta: [{ uid: p1.uid }],
    pertemuan: [["B_pu_1", {}], ["A_ppu_1", {}]],
    abstrak: [{ uid: p1.uid, pertemuanId: "B_pu_1" }, { uid: p1.uid, pertemuanId: "A_ppu_1" }],
  });
  const awal = await keadaan(P);
  await harusGagal(tinjau(fasil, P, "B_pu_1", p1.uid, "diterima"), "permission-denied", /^Hanya fasilitator/, "kelas lain");
  await harusGagal(tinjau(fasil, P, "A_ppu_1", p1.uid, "diterima"), "permission-denied", /^Hanya fasilitator/, "mapel lain");
  assert.deepEqual(await keadaan(P), awal);
  assert.deepEqual(await tinjau(fasilLain, P, "A_ppu_1", p1.uid, "diterima"), { poin: 5 }, "fasilitator slot yang tepat");
  assert.deepEqual(await tinjau(admin, P, "B_pu_1", p1.uid, "diterima"), { poin: 5 }, "admin boleh di slot mana pun");
});

// ---------------------------------------------------------------------------------------------
// Bentuk masukan
// ---------------------------------------------------------------------------------------------

test("kirim: masukan tidak sah ditolak invalid-argument dengan pesan kontrak; tidak ada dokumen tertulis", async () => {
  const P = "abs-masukan-kirim";
  const [p1] = peserta;
  await semai(P, { peserta: [{ uid: p1.uid }], pertemuan: [["A_pu_1", {}]] });
  const dasar = { aksi: "kirim", programId: P, pertemuanId: "A_pu_1", teks: TEKS };
  const panggil = (ubah) => p1.panggil("kelolaAbstrak", susun(dasar, ubah));
  const url = (n) => `https://contoh.id/${"a".repeat(n - 18)}`;

  const kasus = [
    ["teks 99 karakter", { teks: "x".repeat(99) }, "Abstrak minimal 100 karakter."],
    ["teks kosong", { teks: "" }, "Abstrak minimal 100 karakter."],
    ["teks 100 spasi di tepi + 99 huruf", { teks: `  ${"x".repeat(99)}  ` }, "Abstrak minimal 100 karakter."],
    ["teks 1501 karakter", { teks: "x".repeat(1501) }, "Abstrak maksimal 1500 karakter."],
    ["teks 751 emoji (1502 unit UTF-16)", { teks: "😀".repeat(751) }, "Abstrak maksimal 1500 karakter."],
    ["tautan http", { tautan: "http://contoh.id/x" }, "Tautan tidak valid."],
    ["tautan javascript", { tautan: "javascript:alert(1)" }, "Tautan tidak valid."],
    ["tautan data", { tautan: "data:text/html,x" }, "Tautan tidak valid."],
    ["tautan memakai kredensial", { tautan: "https://pengguna@contoh.id/x" }, "Tautan tidak valid."],
    ["tautan 501 karakter", { tautan: url(501) }, "Tautan tidak valid."],
    ["tautan null (kunci opsional null ditolak)", { tautan: null }, "Tautan tidak valid."],
    ["tautan bukan teks", { tautan: 5 }, "Tautan tidak valid."],
    ["pertemuan fase 13", { pertemuanId: "A_pu_13" }, "Pertemuan tidak valid."],
    ["pertemuan fase 0", { pertemuanId: "A_pu_0" }, "Pertemuan tidak valid."],
    ["pertemuan fase 01", { pertemuanId: "A_pu_01" }, "Pertemuan tidak valid."],
    ["pertemuan tanpa fase", { pertemuanId: "A_pu" }, /^masukan\.pertemuanId:/],
    ["pertemuan jalur lain", { pertemuanId: "../x" }, /^masukan\.pertemuanId:/],
    ["program jalur lain", { programId: "../x" }, /^masukan\.programId:/],
    ["program tanpa id", { programId: HILANG }, /^masukan\.programId: wajib/],
    ["program id null", { programId: null }, /^masukan\.programId:/],
    ["teks bukan teks", { teks: 5 }, /^masukan\.teks:/],
    ["teks hilang", { teks: HILANG }, /^masukan\.teks: wajib/],
    ["teks null", { teks: null }, /^masukan\.teks:/],
    ["menyelipkan nama", { nama: "Siti Aminah" }, /^masukan\.nama: kunci tidak dikenal/],
    ["menyelipkan uid", { uid: "orang-lain" }, /^masukan\.uid: kunci tidak dikenal/],
    ["menyelipkan status", { status: "diterima" }, /^masukan\.status: kunci tidak dikenal/],
    ["jam dari klien", { sekarang: 1 }, /^masukan\.sekarang: kunci tidak dikenal/],
  ];
  for (const [nama, ubah, pesan] of kasus) await harusGagal(panggil(ubah), "invalid-argument", pesan, nama);
  assert.equal((await alur.bacaKoleksi(`program/${P}/abstrak`)).length, 0, "tidak ada abstrak tertulis");

  // Batas sah diterima.
  assert.deepEqual(await panggil({ teks: "x".repeat(100) }), { status: "diajukan" }, "tepat 100 karakter");
  assert.deepEqual(await panggil({ teks: "x".repeat(1500), tautan: url(500) }), { status: "diajukan" }, "tepat 1500 karakter dan tautan 500");
  assert.deepEqual(await panggil({ teks: `\n  ${"x".repeat(100)}  \r\n`, tautan: "" }), { status: "diajukan" }, "spasi tepi tidak dihitung; tautan kosong sah");
});

test("tinjau: masukan tidak sah ditolak invalid-argument; status diajukan tidak boleh dikirim (A-58)", async () => {
  const P = "abs-masukan-tinjau";
  const [p1] = peserta;
  await semai(P, { peserta: [{ uid: p1.uid }], pertemuan: [["A_pu_1", {}]], abstrak: [{ uid: p1.uid, pertemuanId: "A_pu_1" }] });
  const awal = await keadaan(P);
  const dasar = { aksi: "tinjau", programId: P, pertemuanId: "A_pu_1", uid: p1.uid, status: "diterima" };
  const panggil = (pelaku, ubah) => pelaku.panggil("kelolaAbstrak", susun(dasar, ubah));

  const kasus = [
    ["status diajukan", { status: "diajukan" }, /^masukan\.status:/],
    ["status tak dikenal", { status: "selesai" }, /^masukan\.status:/],
    ["status hilang", { status: HILANG }, /^masukan\.status: wajib/],
    ["status null", { status: null }, /^masukan\.status:/],
    ["catatan 1001 karakter", { catatan: "c".repeat(1001) }, /^masukan\.catatan:/],
    ["catatan null", { catatan: null }, /^masukan\.catatan:/],
    ["uid hilang", { uid: HILANG }, /^masukan\.uid: wajib/],
    ["uid null", { uid: null }, /^masukan\.uid:/],
    ["uid jalur lain", { uid: "../x" }, /^masukan\.uid:/],
    ["uid kosong", { uid: "" }, /^masukan\.uid:/],
    ["pertemuan fase 13", { pertemuanId: "A_pu_13" }, "Pertemuan tidak valid."],
    ["pertemuan jalur lain", { pertemuanId: "a/b" }, /^masukan\.pertemuanId:/],
    ["program jalur lain", { programId: ".." }, /^masukan\.programId:/],
    ["poin dari klien", { poin: 100 }, /^masukan\.poin: kunci tidak dikenal/],
    ["jam dari klien", { sekarangMs: 1 }, /^masukan\.sekarangMs: kunci tidak dikenal/],
  ];
  for (const [nama, ubah, pesan] of kasus) {
    await harusGagal(panggil(fasil, ubah), "invalid-argument", pesan, `fasilitator: ${nama}`);
    await harusGagal(panggil(admin, ubah), "invalid-argument", pesan, `admin: ${nama}`);
  }
  assert.deepEqual(await keadaan(P), awal, "tidak ada yang berubah");

  // Bentuk masukan diperiksa sebelum peran (kontrak: pemeriksaan murah dulu); orang luar tetap tidak belajar apa pun tentang data.
  await harusGagal(panggil(biasa, { status: "diajukan" }), "invalid-argument", /^masukan\.status:/, "orang luar, masukan buruk");

  // Batas sah diterima.
  assert.deepEqual(await panggil(fasil, { status: "ditolak", catatan: "c".repeat(1000) }), { poin: 0 }, "catatan tepat 1000 karakter");
  const d = await bacaAbstrak(P, "A_pu_1", p1.uid);
  assert.equal(d.catatan.length, 1000);
});

// ---------------------------------------------------------------------------------------------
// Program dan pertemuan
// ---------------------------------------------------------------------------------------------

test("program: tidak ada, seminar, selesai, berakhir, atau sedang dihapus ditolak untuk kirim dan tinjau (admin tetap boleh meninjau sesudah selesai atau berakhir); orang luar mendapat jawaban yang sama untuk semua keadaan", async () => {
  const [p1, p2] = peserta;
  const TIDAK_AKTIF = "Program ini sudah tidak aktif."; // kalimat yang sama dengan absen, kodeAbsen, buka, dan tutup (A-81)
  const bukanPeserta = "Hanya peserta program ini yang bisa mengirim abstrak.";
  const bukanPeninjau = "Hanya fasilitator kelas ini yang bisa meninjau abstrak.";
  // Orang luar: pemanggil diperiksa lebih dulu dari keadaan program, jadi jawabannya tidak membedakan program yang tidak ada,
  // seminar, selesai, berakhir, atau sedang dihapus.
  const orangLuar = async (P, nama) => {
    for (const [siapa, pelaku] of [["akun biasa", biasa], ["peserta program lain", p2]]) {
      await harusGagal(kirim(pelaku, P, "A_pu_1"), "permission-denied", bukanPeserta, `kirim ${siapa}: ${nama}`);
      await harusGagal(tinjau(pelaku, P, "A_pu_1", p1.uid, "diterima"), "permission-denied", bukanPeninjau, `tinjau ${siapa}: ${nama}`);
    }
  };
  await semai("abs-program-lain", { peserta: [{ uid: p2.uid }] });
  const kasus = [
    ["program selesai", { program: { status: "selesai" } }, "failed-precondition", TIDAK_AKTIF, true],
    ["program lewat tanggal berakhir", { program: { berakhir: ts(Date.now() - HARI) } }, "failed-precondition", TIDAK_AKTIF, true],
    ["program sedang dihapus", { program: { status: "dihapus" } }, "failed-precondition", TIDAK_AKTIF, false],
    ["program seminar", { seminar: true }, "failed-precondition", "Fitur ini hanya untuk program bimbel.", false],
  ];
  for (const [nama, opsi, code, pesan, adminBoleh] of kasus) {
    const P = `abs-program-${nama.replaceAll(" ", "-")}`;
    await semai(P, { ...opsi, peserta: [{ uid: p1.uid }], pertemuan: [["A_pu_1", {}]], abstrak: [{ uid: p1.uid, pertemuanId: "A_pu_1" }] });
    const awal = await keadaan(P);
    // Pemanggil yang sah (peserta program itu, admin, dan fasilitator slotnya) tetap mendapat pesan yang spesifik.
    await harusGagal(kirim(p1, P, "A_pu_1"), code, pesan, `kirim: ${nama}`);
    if (!adminBoleh) await harusGagal(tinjau(admin, P, "A_pu_1", p1.uid, "diterima"), code, pesan, `tinjau admin: ${nama}`);
    if (opsi.seminar !== true) await harusGagal(tinjau(fasil, P, "A_pu_1", p1.uid, "diterima"), code, pesan, `tinjau fasilitator: ${nama}`);
    await orangLuar(P, nama);
    assert.deepEqual(await keadaan(P), awal, `${nama}: tidak ada yang berubah`);
  }
  await orangLuar("abs-program-tidak-ada", "program tidak ada");
  // p1 masih peserta program lain: untuk program yang tidak ada ia orang luar.
  await harusGagal(kirim(p1, "abs-program-tidak-ada", "A_pu_1"), "permission-denied", bukanPeserta, "kirim: program tidak ada, bukan pesertanya");
  // Keanggotaan yang menunjuk program yang sudah tiada (pemanggil sah) dan admin: pesan spesifik.
  await tulis([[`keanggotaan/${p1.uid}`, dokKeanggotaan(p1.uid, { programId: "abs-program-tidak-ada" })]]);
  await harusGagal(kirim(p1, "abs-program-tidak-ada", "A_pu_1"), "not-found", "Program tidak ditemukan.", "kirim: program tidak ada");
  await harusGagal(tinjau(admin, "abs-program-tidak-ada", "A_pu_1", p1.uid, "diterima"), "not-found", "Program tidak ditemukan.", "tinjau: program tidak ada");
});

test("tinjau: sesudah program selesai atau berakhir admin masih bisa meninjau dan skornya ikut berubah; peserta dan fasilitator tidak (A-210)", async () => {
  const [p1] = peserta;
  const TIDAK_AKTIF = "Program ini sudah tidak aktif.";
  for (const [P, program] of [["abs-susulan-selesai", { status: "selesai" }], ["abs-susulan-berakhir", { berakhir: ts(Date.now() - HARI) }]]) {
    await semai(P, { program, peserta: [{ uid: p1.uid }], pertemuan: [["A_pu_1", {}]], abstrak: [{ uid: p1.uid, pertemuanId: "A_pu_1" }] });
    await harusGagal(tinjau(fasil, P, "A_pu_1", p1.uid, "diterima"), "failed-precondition", TIDAK_AKTIF, `${P}: fasilitator`);
    const r = await tinjau(admin, P, "A_pu_1", p1.uid, "diterima", "Ringkasannya lengkap.");
    assert.deepEqual(r, { poin: 5 }, P);
    keluaranSah("tinjau", r);
    const abstrak = await bacaAbstrak(P, "A_pu_1", p1.uid);
    assert.deepEqual([abstrak.status, abstrak.poin, abstrak.ditinjauOlehUid], ["diterima", 5, admin.uid], P);
    assert.equal((await skorSesuaiSumber(P, p1.uid, P)).poin, 5, P);
    assert.deepEqual(await tinjau(admin, P, "A_pu_1", p1.uid, "ditolak", "Tautannya tidak bisa dibuka."), { poin: 0 }, P);
    assert.equal((await skorSesuaiSumber(P, p1.uid, `${P} ditolak`)).poin, 0, P);
    await harusGagal(kirim(p1, P, "A_pu_1", TEKS_LAIN), "failed-precondition", TIDAK_AKTIF, `${P}: kirim ulang`);
  }
});

test("kirim: setiap cabang syarat ditolak dengan pesan kontrak, sah bila semua terpenuhi, dan tidak menulis apa pun saat ditolak", async () => {
  const P = "abs-syarat";
  const [p1, p2] = peserta;
  const t0 = Date.now();
  await semai(P, {
    peserta: [{ uid: p1.uid, kelas: "A" }, { uid: p2.uid, kelas: null }],
    pertemuan: [
      ["A_pu_1", { selesaiMs: t0 - 2 * JAM }], // sah
      ["B_pu_1", { selesaiMs: t0 - 2 * JAM }], // kelas lain
      ["A_pu_2", { selesaiMs: t0 + 10 * MENIT }], // belum selesai
      ["A_pu_3", { jadwal: false }], // belum dijadwalkan
      ["A_ppu_1", { linkRekaman: "" }], // rekaman belum ada
      ["A_pbm_1", {}], // sudah absen
      ["A_pk_1", { selesaiMs: t0 - 14 * HARI - 5 * MENIT }], // lewat batas hari
      ["A_lbi_1", { selesaiMs: t0 - 14 * HARI + 5 * MENIT }], // masih di dalam batas hari
      ["B_ppu_1", { selesaiMs: t0 + 5 * HARI, linkRekaman: "" }], // kelas lain + belum selesai + tanpa rekaman: kelas dahulu
      ["A_pbm_2", { selesaiMs: t0 - 30 * HARI }], // sudah absen DAN lewat batas: absen dahulu
      ["A_pm_1", { selesaiMs: t0 - 30 * HARI, linkRekaman: "" }], // tanpa rekaman DAN lewat batas: rekaman dahulu
    ],
    absen: [{ uid: p1.uid, pertemuanId: "A_pbm_1" }, { uid: p1.uid, pertemuanId: "A_pbm_2" }],
  });
  const ditolak = [
    ["kelas lain", "B_pu_1", "permission-denied", "Abstrak hanya untuk pertemuan kelasmu."],
    ["pertemuan belum selesai", "A_pu_2", "failed-precondition", "Pertemuan ini belum selesai."],
    ["pertemuan belum dijadwalkan", "A_pu_3", "failed-precondition", "Pertemuan ini belum selesai."],
    ["rekaman belum tersedia", "A_ppu_1", "failed-precondition", "Rekaman belum tersedia."],
    ["peserta sudah hadir", "A_pbm_1", "failed-precondition", "Kamu sudah hadir di pertemuan ini."],
    ["lewat batas hari (5 menit)", "A_pk_1", "failed-precondition", "Batas waktu mengirim abstrak sudah lewat."],
    ["urutan: kelas didahulukan atas selesai dan rekaman", "B_ppu_1", "permission-denied", "Abstrak hanya untuk pertemuan kelasmu."],
    ["urutan: sudah hadir didahulukan atas batas hari", "A_pbm_2", "failed-precondition", "Kamu sudah hadir di pertemuan ini."],
    ["urutan: rekaman didahulukan atas batas hari", "A_pm_1", "failed-precondition", "Rekaman belum tersedia."],
    ["pertemuan tidak ada", "A_lbe_1", "not-found", "Pertemuan tidak ditemukan."],
  ];
  const awal = await keadaan(P);
  for (const [nama, pertemuanId, code, pesan] of ditolak) await harusGagal(kirim(p1, P, pertemuanId), code, pesan, nama);
  await harusGagal(kirim(p2, P, "A_pu_1"), "failed-precondition", "Kelasmu belum ditentukan panitia.", "peserta belum berkelas");
  assert.deepEqual(await keadaan(P), awal, "penolakan tidak menulis apa pun");

  // Sah: pertemuan kelas sendiri, selesai, berekaman, belum absen, dalam batas hari (5 menit sebelum batas).
  for (const pertemuanId of ["A_pu_1", "A_lbi_1"]) {
    const r = await kirim(p1, P, pertemuanId);
    assert.deepEqual(r, { status: "diajukan" }, pertemuanId);
    keluaranSah("kirim", r);
  }
  assert.equal((await abstrakSah(P, p1.uid)).length, 2);
});

test("kirim: batas hari mengikuti poin.abstrakHari program (1 hari dan 60 hari), 5 menit di kedua sisi", async () => {
  const [p1] = peserta;
  for (const hari of [1, 60]) {
    const P = `abs-batas-${hari}`;
    const t0 = Date.now();
    await semai(P, {
      program: { poin: { abstrakHari: hari } },
      peserta: [{ uid: p1.uid }],
      pertemuan: [["A_pu_1", { selesaiMs: t0 - hari * HARI + 5 * MENIT }], ["A_pu_2", { selesaiMs: t0 - hari * HARI - 5 * MENIT }]],
    });
    await harusGagal(kirim(p1, P, "A_pu_2"), "failed-precondition", "Batas waktu mengirim abstrak sudah lewat.", `${hari} hari: 5 menit lewat`);
    assert.equal(await bacaAbstrak(P, "A_pu_2", p1.uid), undefined, `${hari} hari: tidak tertulis`);
    assert.deepEqual(await kirim(p1, P, "A_pu_1"), { status: "diajukan" }, `${hari} hari: 5 menit di dalam`);
  }
  // Pengaturan rusak (di luar 1..60) dibaca bawaan 14 hari.
  const P = "abs-batas-rusak";
  const t0 = Date.now();
  await semai(P, {
    program: { poin: { abstrakHari: 999 } },
    peserta: [{ uid: p1.uid }],
    pertemuan: [["A_pu_1", { selesaiMs: t0 - 14 * HARI + 5 * MENIT }], ["A_pu_2", { selesaiMs: t0 - 14 * HARI - 5 * MENIT }]],
  });
  await harusGagal(kirim(p1, P, "A_pu_2"), "failed-precondition", "Batas waktu mengirim abstrak sudah lewat.", "bawaan 14 hari");
  assert.deepEqual(await kirim(p1, P, "A_pu_1"), { status: "diajukan" });
});

// ---------------------------------------------------------------------------------------------
// Siklus dokumen abstrak
// ---------------------------------------------------------------------------------------------

test("kirim: membuat dokumen tanpa nama, mengubah selama diajukan, satu dokumen per pertemuan dan peserta", async () => {
  const P = "abs-siklus";
  const [p1, p2] = peserta;
  await semai(P, {
    peserta: [{ uid: p1.uid }, { uid: p2.uid, nama: "Budi Santoso" }],
    pertemuan: [["A_pu_1", {}], ["A_pu_2", {}]],
  });
  const id1 = `A_pu_1_${p1.uid}`;

  const r1 = await kirim(p1, P, "A_pu_1", `  \r\n${TEKS}\r\n  `, "https://contoh.id/catatan");
  assert.deepEqual(r1, { status: "diajukan" });
  keluaranSah("kirim", r1);
  const d1 = await bacaAbstrak(P, "A_pu_1", p1.uid);
  assert.deepEqual(S.periksaBentukDokumen("abstrak", d1, id1), [], "dokumen sah menurut skema");
  assert.deepEqual(Object.keys(d1).sort(), ["catatan", "dibuat", "ditinjauOlehUid", "ditinjauPada", "pertemuanId", "poin", "status", "tautan", "teks", "uid"], "tanpa nama (invarian 12)");
  assert.equal(d1.uid, p1.uid);
  assert.equal(d1.pertemuanId, "A_pu_1");
  assert.equal(d1.teks, TEKS, "teks disimpan ternormalisasi (tepi dipangkas, CRLF jadi LF)");
  assert.equal(d1.tautan, "https://contoh.id/catatan");
  assert.equal(d1.status, "diajukan");
  assert.equal(d1.poin, 0);
  assert.equal(d1.catatan, "");
  assert.equal(d1.ditinjauOlehUid, null);
  assert.equal(d1.ditinjauPada, null);
  assert.ok(Math.abs(ms(d1.dibuat) - Date.now()) < 5 * MENIT, "`dibuat` adalah jam server");
  const skorNol = (nama) => ({ nama, kelas: "A", poin: 0, hadir: 0, lintas: 0, bonus: 0, abstrak: 0, hadiah: 0, koreksi: 0 });
  const isiSkor = async (uid) => {
    const { uid: milik, diperbarui, ...isi } = await bacaSkor(P, uid);
    assert.equal(milik, uid);
    return isi;
  };
  assert.deepEqual(await isiSkor(p1.uid), skorNol("Siti A."), "skor nol dibuat supaya peninjau melihat nama tampilnya (A-215)");
  assert.deepEqual(S.periksaBentukDokumen("skor", await bacaSkor(P, p1.uid), p1.uid), []);
  const skorPertama = await bacaSkor(P, p1.uid);

  // Ubah selama diajukan: teks diganti, tautan yang tidak dikirim dikosongkan, `dibuat` tetap, tetap satu dokumen.
  const r2 = await kirim(p1, P, "A_pu_1", TEKS_LAIN);
  assert.deepEqual(r2, { status: "diajukan" });
  const d2 = await bacaAbstrak(P, "A_pu_1", p1.uid);
  assert.deepEqual(S.periksaBentukDokumen("abstrak", d2, id1), []);
  assert.equal(d2.teks, TEKS_LAIN);
  assert.equal(d2.tautan, "");
  assert.equal(ms(d2.dibuat), ms(d1.dibuat), "`dibuat` tidak berubah saat diubah");
  assert.equal(d2.status, "diajukan");

  // Kirim ulang isi yang sama: idempoten.
  assert.deepEqual(await kirim(p1, P, "A_pu_1", TEKS_LAIN), { status: "diajukan" });
  assert.deepEqual(await bacaAbstrak(P, "A_pu_1", p1.uid), d2);

  // Pertemuan lain dan peserta lain punya dokumen sendiri.
  assert.deepEqual(await kirim(p1, P, "A_pu_2", TEKS), { status: "diajukan" });
  assert.deepEqual(await kirim(p2, P, "A_pu_1", TEKS), { status: "diajukan" });
  const semua = (await alur.bacaKoleksi(`program/${P}/abstrak`)).map((d) => d.id).sort();
  assert.deepEqual(semua, [`A_pu_1_${p1.uid}`, `A_pu_1_${p2.uid}`, `A_pu_2_${p1.uid}`].sort());
  assert.equal((await bacaAbstrak(P, "A_pu_1", p2.uid)).teks, TEKS, "dokumen peserta lain tidak tersentuh");
  assert.equal((await bacaAbstrak(P, "A_pu_1", p1.uid)).teks, TEKS_LAIN, "dokumen peserta ini tidak tersentuh");
  assert.deepEqual(await bacaSkor(P, p1.uid), skorPertama, "kiriman berikutnya tidak menyentuh skor");
  assert.deepEqual(await isiSkor(p2.uid), skorNol("Budi S."));
});

test("kirim: skor yang sudah ada tidak disentuh, yang hilang dibangun ulang dari sumbernya, dan kiriman yang ditolak tidak membuat skor (A-215)", async () => {
  const P = "abs-skor-pertama";
  const [p1, p2, p3] = peserta;
  await semai(P, {
    peserta: [{ uid: p1.uid }, { uid: p2.uid, nama: "Budi Santoso" }, { uid: p3.uid }],
    pertemuan: [["A_pu_1", {}], ["A_pu_2", { linkRekaman: "" }], ["A_ppu_1", {}]],
    absen: [{ uid: p2.uid, pertemuanId: "A_ppu_1", poinBonus: 2 }],
    koreksi: [{ uid: p2.uid, delta: 3 }],
    skor: [{ uid: p1.uid, hadir: 4, poin: 40 }],
  });
  const awal = await bacaSkor(P, p1.uid);
  assert.deepEqual(await kirim(p1, P, "A_pu_1"), { status: "diajukan" });
  assert.deepEqual(await bacaSkor(P, p1.uid), awal);

  assert.deepEqual(await kirim(p2, P, "A_pu_1"), { status: "diajukan" });
  const skor = await skorSesuaiSumber(P, p2.uid, "skor hilang padahal ada absen dan koreksi");
  assert.deepEqual({ nama: skor.nama, kelas: skor.kelas, hadir: skor.hadir, poin: skor.poin }, { nama: "Budi S.", kelas: "A", hadir: 1, poin: 15 });

  await harusGagal(kirim(p3, P, "A_pu_2"), "failed-precondition", "Rekaman belum tersedia.", "syarat belum terpenuhi");
  await tulis([[`program/${P}/abstrak/A_pu_1_${p3.uid}`, dokAbstrak({ uid: p3.uid, pertemuanId: "A_pu_1", status: "diterima", poin: 5 })]]);
  await harusGagal(kirim(p3, P, "A_pu_1"), "failed-precondition", PESAN_DITERIMA, "abstrak terkunci");
  assert.equal(await bacaSkor(P, p3.uid), undefined);
});

test("putuskan dan hitungUlangSkor: pengirim abstrak yang belum punya poin mendapat skor nol lagi dengan nama tampilnya, yang tidak pernah mengirim tidak (A-217)", async () => {
  const P = "abs-diterima-lagi";
  const [rani, budi, tanpaAbstrak] = peserta;
  await semai(P, {
    program: { jumlahPendaftar: 3 },
    pendaftar: true,
    peserta: [{ uid: rani.uid, nama: "Rani Wulandari" }, { uid: budi.uid, nama: "Budi Santoso" }, { uid: tanpaAbstrak.uid }],
    pertemuan: [["A_pu_1", {}]],
    abstrak: [{ uid: budi.uid, pertemuanId: "A_pu_1", status: "ditolak" }],
  });
  const putuskan = async (akun, keputusan) => {
    const { hasil } = await admin.panggil("kelolaPendaftar", { aksi: "putuskan", programId: P, keputusan: [{ uid: akun.uid, ...keputusan }] });
    assert.equal(hasil[0].ok, true, JSON.stringify(hasil));
  };
  const periksaSkorNol = async (ket) => {
    for (const [akun, nama] of [[rani, "Rani W."], [budi, "Budi S."]]) {
      const { diperbarui, ...isi } = await bacaSkor(P, akun.uid);
      assert.deepEqual(isi, { uid: akun.uid, nama, kelas: "A", poin: 0, hadir: 0, lintas: 0, bonus: 0, abstrak: 0, hadiah: 0, koreksi: 0 }, ket);
    }
    assert.equal(await bacaSkor(P, tanpaAbstrak.uid), undefined, `${ket}: tanpa abstrak tetap tanpa skor`);
  };

  assert.deepEqual(await kirim(rani, P, "A_pu_1"), { status: "diajukan" });
  for (const antara of ["ditolak", "menunggu"]) {
    for (const akun of [rani, budi, tanpaAbstrak]) {
      await putuskan(akun, { status: antara });
      assert.equal(await bacaSkor(P, akun.uid), undefined, `${antara}: skornya dihapus`);
      await putuskan(akun, { status: "diterima", kelas: "A" });
    }
    await periksaSkorNol(`${antara} lalu diterima lagi`);
  }

  await alur.seed((db) => deleteDoc(doc(db, `program/${P}/skor/${rani.uid}`)));
  assert.equal((await admin.panggil("hitungUlangSkor", { programId: P })).diperbaiki, 1);
  await periksaSkorNol("sesudah hitung ulang");
});

test("kirim: abstrak diterima terkunci; ditolak boleh dikirim ulang dan kembali diajukan tanpa jejak tinjauan lama", async () => {
  const P = "abs-kunci";
  const [p1] = peserta;
  await semai(P, { peserta: [{ uid: p1.uid }], pertemuan: [["A_pu_1", {}]] });
  assert.deepEqual(await kirim(p1, P, "A_pu_1", TEKS, "https://contoh.id/awal"), { status: "diajukan" });

  assert.deepEqual(await tinjau(fasil, P, "A_pu_1", p1.uid, "diterima"), { poin: 5 });
  const diterima = await bacaAbstrak(P, "A_pu_1", p1.uid);
  const skorDiterima = await bacaSkor(P, p1.uid);
  await harusGagal(kirim(p1, P, "A_pu_1", TEKS_LAIN, "https://contoh.id/baru"), "failed-precondition", PESAN_DITERIMA, "diubah saat diterima");
  assert.deepEqual(await bacaAbstrak(P, "A_pu_1", p1.uid), diterima, "dokumen diterima tidak berubah");
  assert.deepEqual(await bacaSkor(P, p1.uid), skorDiterima, "skor tidak berubah");

  // Ditolak: boleh dikirim ulang. Jejak tinjauan dan catatan lama dibersihkan, poin tetap 0, skor kembali 0.
  assert.deepEqual(await tinjau(fasil, P, "A_pu_1", p1.uid, "ditolak", "Terlalu singkat."), { poin: 0 });
  const ditolak = await bacaAbstrak(P, "A_pu_1", p1.uid);
  assert.equal(ditolak.status, "ditolak");
  assert.equal(ditolak.catatan, "Terlalu singkat.");
  assert.equal(ditolak.ditinjauOlehUid, fasil.uid);
  assert.equal((await skorSesuaiSumber(P, p1.uid, "setelah ditolak")).abstrak, 0);

  assert.deepEqual(await kirim(p1, P, "A_pu_1", TEKS_LAIN), { status: "diajukan" });
  const ulang = await bacaAbstrak(P, "A_pu_1", p1.uid);
  assert.deepEqual(S.periksaBentukDokumen("abstrak", ulang, `A_pu_1_${p1.uid}`), []);
  assert.equal(ulang.status, "diajukan");
  assert.equal(ulang.teks, TEKS_LAIN);
  assert.equal(ulang.tautan, "");
  assert.equal(ulang.catatan, "");
  assert.equal(ulang.poin, 0);
  assert.equal(ulang.ditinjauOlehUid, null);
  assert.equal(ulang.ditinjauPada, null);
  assert.equal(ms(ulang.dibuat), ms(diterima.dibuat), "`dibuat` tetap sejak pengiriman pertama");
  assert.equal((await skorSesuaiSumber(P, p1.uid, "setelah kirim ulang")).poin, 0);

  // Diterima lagi setelah dikirim ulang: poin sekali.
  assert.deepEqual(await tinjau(admin, P, "A_pu_1", p1.uid, "diterima"), { poin: 5 });
  const akhir = await skorSesuaiSumber(P, p1.uid, "diterima kembali");
  assert.equal(akhir.abstrak, 5);
  assert.equal(akhir.poin, 5);
});

// ---------------------------------------------------------------------------------------------
// Tinjau: transisi dan skor
// ---------------------------------------------------------------------------------------------

test("tinjau: diajukan -> diterima -> diterima -> ditolak -> ditolak -> diterima; skor.abstrak dan skor.poin benar dan tidak ganda di tiap langkah", async () => {
  const P = "abs-transisi";
  const [p1] = peserta;
  await semai(P, { peserta: [{ uid: p1.uid }], pertemuan: [["A_pu_1", {}]], abstrak: [{ uid: p1.uid, pertemuanId: "A_pu_1" }] });
  const langkah = async (pelaku, status, catatan, harapan) => {
    const nama = `${status} oleh ${pelaku === admin ? "admin" : "fasilitator"}`;
    const r = await tinjau(pelaku, P, "A_pu_1", p1.uid, status, catatan);
    assert.deepEqual(r, { poin: harapan.poin }, `${nama}: keluaran`);
    keluaranSah("tinjau", r);
    const a = await bacaAbstrak(P, "A_pu_1", p1.uid);
    assert.deepEqual(S.periksaBentukDokumen("abstrak", a, `A_pu_1_${p1.uid}`), [], `${nama}: abstrak sah`);
    assert.equal(a.status, status, `${nama}: status`);
    assert.equal(a.poin, harapan.poin, `${nama}: abstrak.poin`);
    assert.equal(a.catatan, catatan ?? "", `${nama}: catatan`);
    assert.equal(a.ditinjauOlehUid, pelaku.uid, `${nama}: peninjau`);
    assert.ok(Math.abs(ms(a.ditinjauPada) - Date.now()) < 5 * MENIT, `${nama}: ditinjauPada`);
    assert.equal(a.teks, TEKS, `${nama}: teks tidak berubah`);
    const skor = harapan.skor === null ? await bacaSkor(P, p1.uid) : await skorSesuaiSumber(P, p1.uid, nama);
    if (harapan.skor === null) assert.equal(skor, undefined, `${nama}: skor tidak dibuat`);
    else assert.deepEqual({ abstrak: skor.abstrak, poin: skor.poin, hadir: skor.hadir }, harapan.skor, `${nama}: skor`);
    return skor;
  };

  // Mulai tanpa skor.
  assert.equal(await bacaSkor(P, p1.uid), undefined);
  const s1 = await langkah(fasil, "diterima", undefined, { poin: 5, skor: { abstrak: 5, poin: 5, hadir: 0 } });
  assert.equal(s1.nama, "Siti A.", "nama tampil singkat");
  assert.equal(s1.kelas, "A");
  assert.equal(s1.uid, p1.uid);
  const s2 = await langkah(admin, "diterima", "Bagus.", { poin: 5, skor: { abstrak: 5, poin: 5, hadir: 0 } });
  assert.deepEqual(ms(s2.diperbarui), ms(s1.diperbarui), "diterima ke diterima tidak menulis skor lagi");
  await langkah(fasil, "ditolak", "Kurang tepat.", { poin: 0, skor: { abstrak: 0, poin: 0, hadir: 0 } });
  await langkah(fasil, "ditolak", undefined, { poin: 0, skor: { abstrak: 0, poin: 0, hadir: 0 } });
  await langkah(admin, "diterima", undefined, { poin: 5, skor: { abstrak: 5, poin: 5, hadir: 0 } });
});

test("tinjau: diajukan -> ditolak pada peserta tanpa skor tidak membuat skor; ditolak -> diterima memberi poin", async () => {
  const P = "abs-ditolak-dulu";
  const [p1] = peserta;
  await semai(P, { peserta: [{ uid: p1.uid }], pertemuan: [["A_pu_1", {}]], abstrak: [{ uid: p1.uid, pertemuanId: "A_pu_1" }] });
  assert.deepEqual(await tinjau(fasil, P, "A_pu_1", p1.uid, "ditolak", "Belum sesuai."), { poin: 0 });
  assert.equal(await bacaSkor(P, p1.uid), undefined, "tidak ada skor untuk peserta tanpa sumber");
  assert.equal((await bacaAbstrak(P, "A_pu_1", p1.uid)).catatan, "Belum sesuai.");
  assert.deepEqual(await tinjau(fasil, P, "A_pu_1", p1.uid, "diterima"), { poin: 5 });
  const skor = await skorSesuaiSumber(P, p1.uid, "diterima setelah ditolak");
  assert.deepEqual({ abstrak: skor.abstrak, poin: skor.poin }, { abstrak: 5, poin: 5 });
  assert.equal((await bacaAbstrak(P, "A_pu_1", p1.uid)).catatan, "", "keputusan baru menggantikan catatan lama");
});

test("tinjau: skor yang sudah ada (absen, bonus, koreksi) bertambah dan berkurang tepat sebesar poin abstrak, kolom lain tetap", async () => {
  const P = "abs-skor-ada";
  const [p1] = peserta;
  await semai(P, {
    peserta: [{ uid: p1.uid }],
    pertemuan: [["A_pu_1", {}], ["A_pu_2", {}], ["A_ppu_1", {}]],
    absen: [{ uid: p1.uid, pertemuanId: "A_ppu_1", poinBonus: 3 }, { uid: p1.uid, pertemuanId: "B_pu_1", lintas: true, poinDasar: 12 }],
    koreksi: [{ uid: p1.uid, delta: 4 }],
    abstrak: [{ uid: p1.uid, pertemuanId: "A_pu_1" }, { uid: p1.uid, pertemuanId: "A_pu_2" }],
    skor: [{ uid: p1.uid, hadir: 2, lintas: 1, bonus: 3, abstrak: 0, koreksi: 4, poin: 10 + 3 + 12 + 4 }],
  });
  const awal = await bacaSkor(P, p1.uid);
  assert.equal(awal.poin, 29);

  assert.deepEqual(await tinjau(fasil, P, "A_pu_1", p1.uid, "diterima"), { poin: 5 });
  let skor = await skorSesuaiSumber(P, p1.uid, "satu diterima");
  assert.deepEqual({ hadir: skor.hadir, lintas: skor.lintas, bonus: skor.bonus, koreksi: skor.koreksi, abstrak: skor.abstrak, poin: skor.poin }, { hadir: 2, lintas: 1, bonus: 3, koreksi: 4, abstrak: 5, poin: 34 });
  assert.equal(skor.nama, awal.nama, "bagian lain dari skor tidak berubah");

  assert.deepEqual(await tinjau(admin, P, "A_pu_2", p1.uid, "diterima"), { poin: 5 });
  skor = await skorSesuaiSumber(P, p1.uid, "dua diterima");
  assert.deepEqual({ abstrak: skor.abstrak, poin: skor.poin }, { abstrak: 10, poin: 39 });

  assert.deepEqual(await tinjau(fasil, P, "A_pu_1", p1.uid, "ditolak"), { poin: 0 });
  skor = await skorSesuaiSumber(P, p1.uid, "satu dibatalkan");
  assert.deepEqual({ abstrak: skor.abstrak, poin: skor.poin, hadir: skor.hadir, bonus: skor.bonus, koreksi: skor.koreksi }, { abstrak: 5, poin: 34, hadir: 2, bonus: 3, koreksi: 4 });

  assert.deepEqual(await tinjau(admin, P, "A_pu_2", p1.uid, "ditolak"), { poin: 0 });
  skor = await skorSesuaiSumber(P, p1.uid, "semua dibatalkan");
  assert.deepEqual({ abstrak: skor.abstrak, poin: skor.poin }, { abstrak: 0, poin: 29 }, "kembali persis ke skor awal");
});

test("tinjau: poin mengikuti poin.abstrak program (termasuk 0 dan 100); perubahan pengaturan tidak menghitung ulang yang sudah diterima", async () => {
  const [p1] = peserta;
  for (const poinProgram of [7, 0, 100]) {
    const P = `abs-poin-${poinProgram}`;
    await semai(P, { program: { poin: { abstrak: poinProgram } }, peserta: [{ uid: p1.uid }], pertemuan: [["A_pu_1", {}]], abstrak: [{ uid: p1.uid, pertemuanId: "A_pu_1" }] });
    assert.deepEqual(await tinjau(fasil, P, "A_pu_1", p1.uid, "diterima"), { poin: poinProgram }, `poin program ${poinProgram}`);
    const a = await bacaAbstrak(P, "A_pu_1", p1.uid);
    assert.equal(a.status, "diterima");
    assert.equal(a.poin, poinProgram);
    const skor = await skorSesuaiSumber(P, p1.uid, `poin ${poinProgram}`);
    assert.deepEqual({ abstrak: skor.abstrak, poin: skor.poin }, { abstrak: poinProgram, poin: poinProgram });
  }

  // Pengaturan berubah setelah diterima: diterima lagi tidak menghitung ulang; ditolak mengembalikan poin TERSIMPAN; diterima lagi memakai pengaturan baru.
  const P = "abs-poin-berubah";
  await semai(P, { peserta: [{ uid: p1.uid }], pertemuan: [["A_pu_1", {}]], abstrak: [{ uid: p1.uid, pertemuanId: "A_pu_1" }] });
  assert.deepEqual(await tinjau(fasil, P, "A_pu_1", p1.uid, "diterima"), { poin: 5 });
  await tulis([[`program/${P}`, dokProgram({ poin: { abstrak: 9 } })]]);
  assert.deepEqual(await tinjau(fasil, P, "A_pu_1", p1.uid, "diterima"), { poin: 5 }, "tidak dihitung ulang");
  assert.equal((await skorSesuaiSumber(P, p1.uid, "setelah diterima ulang")).abstrak, 5);
  assert.deepEqual(await tinjau(fasil, P, "A_pu_1", p1.uid, "ditolak"), { poin: 0 });
  assert.equal((await skorSesuaiSumber(P, p1.uid, "setelah ditolak")).abstrak, 0, "yang dikembalikan 5 (tersimpan), bukan 9");
  assert.deepEqual(await tinjau(fasil, P, "A_pu_1", p1.uid, "diterima"), { poin: 9 }, "diterima lagi memakai pengaturan sekarang");
  assert.equal((await skorSesuaiSumber(P, p1.uid, "diterima dengan pengaturan baru")).abstrak, 9);
});

test("tinjau: nama tampil di skor yang baru dibuat mengikuti program.tampilNama; kelas mengikuti keanggotaan", async () => {
  const [p1, p2] = peserta;
  const P = "abs-nama-lengkap";
  await semai(P, { program: { tampilNama: "lengkap" }, peserta: [{ uid: p1.uid, nama: "Muhammad Rizky Pratama", kelas: "B" }], pertemuan: [["B_pu_1", {}]], abstrak: [{ uid: p1.uid, pertemuanId: "B_pu_1" }] });
  await tulis([[`program/${P}/slot/B_pu`, dokSlot("B_pu", { fasilitator: [fasil.uid] })]]);
  await tinjau(fasil, P, "B_pu_1", p1.uid, "diterima");
  const skor = await bacaSkor(P, p1.uid);
  assert.equal(skor.nama, "Muhammad Rizky Pratama");
  assert.equal(skor.kelas, "B");
  const P2 = "abs-nama-singkat";
  await semai(P2, { peserta: [{ uid: p2.uid, nama: "Muhammad Rizky Pratama" }], pertemuan: [["A_pu_1", {}]], abstrak: [{ uid: p2.uid, pertemuanId: "A_pu_1" }] });
  await tinjau(fasil, P2, "A_pu_1", p2.uid, "diterima");
  const skor2 = await bacaSkor(P2, p2.uid);
  assert.equal(skor2.nama, "Muhammad R.", "tiga kata: kata pertama + inisial kata kedua");
  assert.equal(skor2.kelas, "A");
});

test("tinjau: skor yang tidak konsisten dengan sumbernya dipulihkan lewat pembangunan ulang (A-61), tanpa skor negatif", async () => {
  const [p1, p2, p3] = peserta;

  // (a) Skor tercatat abstrak 0 padahal abstrak ini sudah diterima 5: membatalkannya akan membuat skor.abstrak -5 (RangeError) lalu dipulihkan.
  const P = "abs-pulih-rangeerror";
  await semai(P, {
    peserta: [{ uid: p1.uid }],
    pertemuan: [["A_pu_1", {}], ["A_ppu_1", {}]],
    abstrak: [{ uid: p1.uid, pertemuanId: "A_pu_1", status: "diterima", poin: 5 }],
    absen: [{ uid: p1.uid, pertemuanId: "A_ppu_1", poinBonus: 2 }],
    skor: [{ uid: p1.uid, hadir: 1, bonus: 2, abstrak: 0, poin: 12 }], // seharusnya abstrak 5, poin 17
  });
  assert.deepEqual(await tinjau(fasil, P, "A_pu_1", p1.uid, "ditolak"), { poin: 0 });
  let skor = await skorSesuaiSumber(P, p1.uid, "RangeError dipulihkan");
  assert.deepEqual({ abstrak: skor.abstrak, poin: skor.poin, hadir: skor.hadir, bonus: skor.bonus }, { abstrak: 0, poin: 12, hadir: 1, bonus: 2 });
  assert.ok(skor.abstrak >= 0);

  // (b) Skor belum ada padahal ada absen dan abstrak lain yang diterima: dibangun dari semua sumber, bukan hanya abstrak ini.
  const P2 = "abs-pulih-tanpa-skor";
  await semai(P2, {
    peserta: [{ uid: p2.uid }],
    pertemuan: [["A_pu_1", {}], ["A_pu_2", {}], ["A_ppu_1", {}]],
    abstrak: [{ uid: p2.uid, pertemuanId: "A_pu_1", status: "diterima", poin: 5 }, { uid: p2.uid, pertemuanId: "A_pu_2" }],
    absen: [{ uid: p2.uid, pertemuanId: "A_ppu_1", poinBonus: 1 }],
    koreksi: [{ uid: p2.uid, delta: -3 }],
  });
  assert.equal(await bacaSkor(P2, p2.uid), undefined);
  assert.deepEqual(await tinjau(fasil, P2, "A_pu_2", p2.uid, "diterima"), { poin: 5 });
  skor = await skorSesuaiSumber(P2, p2.uid, "dibangun dari semua sumber");
  assert.deepEqual({ hadir: skor.hadir, bonus: skor.bonus, koreksi: skor.koreksi, abstrak: skor.abstrak, poin: skor.poin }, { hadir: 1, bonus: 1, koreksi: -3, abstrak: 10, poin: 10 + 1 - 3 + 10 });

  // (c) Skor rusak (angka bukan bilangan bulat): dibangun ulang, bukan dihitung bertahap di atas angka rusak.
  const P3 = "abs-pulih-rusak";
  await semai(P3, {
    peserta: [{ uid: p3.uid }],
    pertemuan: [["A_pu_1", {}]],
    abstrak: [{ uid: p3.uid, pertemuanId: "A_pu_1" }],
    absen: [{ uid: p3.uid, pertemuanId: "A_ppu_1" }],
    skor: [{ uid: p3.uid, hadir: 1, abstrak: 0, poin: 1.5 }],
  });
  assert.deepEqual(await tinjau(fasil, P3, "A_pu_1", p3.uid, "diterima"), { poin: 5 });
  skor = await skorSesuaiSumber(P3, p3.uid, "skor rusak dibangun ulang");
  assert.deepEqual({ hadir: skor.hadir, abstrak: skor.abstrak, poin: skor.poin }, { hadir: 1, abstrak: 5, poin: 15 });
});

test("tinjau: yang diterima harus milik peserta diterima program ini; abstrak harus ada", async () => {
  const P = "abs-target";
  const [p1, p2, p3, p4, p5] = peserta;
  await semai(P, {
    peserta: [
      { uid: p1.uid },
      { uid: p2.uid, status: "menunggu" },
      { uid: p3.uid, programId: "program-lain" },
      { uid: p4.uid, tanpaKeanggotaan: true }, // ditolak atau keluar: keanggotaan sudah tidak ada
    ],
    pertemuan: [["A_pu_1", {}]],
    abstrak: [
      { uid: p2.uid, pertemuanId: "A_pu_1" },
      { uid: p3.uid, pertemuanId: "A_pu_1" },
      { uid: p4.uid, pertemuanId: "A_pu_1", status: "diterima", poin: 5 },
    ],
    skor: [{ uid: p4.uid, hadir: 0, abstrak: 5, poin: 5 }],
  });
  const awal = await keadaan(P);
  await harusGagal(tinjau(fasil, P, "A_pu_1", p1.uid, "diterima"), "not-found", "Abstrak tidak ditemukan.", "peserta diterima tanpa abstrak");
  await harusGagal(tinjau(fasil, P, "A_pu_1", p2.uid, "diterima"), "not-found", "Peserta tidak ditemukan.", "peserta masih menunggu");
  await harusGagal(tinjau(fasil, P, "A_pu_1", p3.uid, "diterima"), "not-found", "Peserta tidak ditemukan.", "peserta program lain");
  await harusGagal(tinjau(admin, P, "A_pu_1", p4.uid, "diterima"), "not-found", "Peserta tidak ditemukan.", "admin pun tidak bisa menerima abstrak peserta yang sudah tiada");
  for (const status of ["diterima", "ditolak"]) {
    await harusGagal(tinjau(fasil, P, "A_pu_1", p5.uid, status), "not-found", "Abstrak tidak ditemukan.", `${status}: uid tanpa abstrak dan tanpa keanggotaan`);
  }
  assert.deepEqual(await keadaan(P), awal, "tidak ada yang berubah (skor peserta yang sudah ditolak tidak dihidupkan lagi)");

  // Peran bukan peserta: abstrak yatim milik staf tidak bisa diterima.
  await tulis([[`program/${P}/abstrak/A_pu_1_${tentor.uid}`, dokAbstrak({ uid: tentor.uid, pertemuanId: "A_pu_1" })]]);
  await harusGagal(tinjau(fasil, P, "A_pu_1", tentor.uid, "diterima"), "not-found", "Peserta tidak ditemukan.", "target bukan peserta");
  assert.equal(await bacaSkor(P, tentor.uid), undefined);
});

test("tinjau: abstrak milik orang yang bukan peserta lagi bisa ditolak supaya antreannya bersih, tanpa menyentuh skor (A-215)", async () => {
  const P = "abs-bukan-peserta-lagi";
  const [, p2, p3, p4] = peserta;
  await semai(P, {
    peserta: [{ uid: p2.uid, status: "menunggu" }, { uid: p3.uid, programId: "program-lain" }, { uid: p4.uid, tanpaKeanggotaan: true }],
    pertemuan: [["A_pu_1", {}]],
    abstrak: [
      { uid: p2.uid, pertemuanId: "A_pu_1" },
      { uid: p3.uid, pertemuanId: "A_pu_1" },
      { uid: p4.uid, pertemuanId: "A_pu_1", status: "diterima", poin: 5 },
    ],
    skor: [{ uid: p4.uid, hadir: 0, abstrak: 5, poin: 5 }],
  });
  const awal = await keadaan(P);
  for (const [pelaku, p, catatan] of [[fasil, p2, "Pendaftarannya tidak diterima."], [fasil, p3], [admin, p4]]) {
    const r = await tinjau(pelaku, P, "A_pu_1", p.uid, "ditolak", catatan);
    assert.deepEqual(r, { poin: 0 });
    keluaranSah("tinjau", r);
    const [a] = await abstrakSah(P, p.uid);
    assert.deepEqual(
      { status: a.status, poin: a.poin, catatan: a.catatan, oleh: a.ditinjauOlehUid },
      { status: "ditolak", poin: 0, catatan: catatan ?? "", oleh: pelaku.uid },
    );
  }
  assert.deepEqual((await keadaan(P)).skor, awal.skor, "tidak ada skor yang dibuat, diubah, atau dihapus");
  await harusGagal(tinjau(fasilLain, P, "A_pu_1", p2.uid, "ditolak"), "permission-denied", "Hanya fasilitator kelas ini yang bisa meninjau abstrak.", "fasilitator slot lain tetap tidak boleh");
});

test("tinjau: peserta program yang sudah berakhir yang mendaftar di program berikutnya tetap pesertanya: diterima memberi poin, ditolak mengembalikannya (A-201)", async () => {
  const P = "abs-pindah-program";
  const [p1, p2, p3] = peserta;
  await semai(P, {
    program: { berakhir: ts(Date.now() - HARI) },
    pendaftar: true,
    // Keanggotaannya sudah menunjuk program berikutnya; pendaftarannya di program ini tetap diterima, kecuali p3.
    peserta: [
      { uid: p1.uid, kelas: "A", nama: "Rani Wulandari" },
      { uid: p2.uid, kelas: "A", nama: "Budi Santoso" },
      { uid: p3.uid, status: "ditolak" },
    ],
    pertemuan: [["A_pu_1", {}], ["A_pu_2", {}]],
    abstrak: [
      { uid: p1.uid, pertemuanId: "A_pu_1" },
      { uid: p1.uid, pertemuanId: "A_pu_2", status: "diterima", poin: 5 },
      { uid: p2.uid, pertemuanId: "A_pu_1" },
      { uid: p3.uid, pertemuanId: "A_pu_1" },
    ],
    skor: [{ uid: p1.uid, nama: "Rani W.", abstrak: 5, poin: 5 }],
  });
  await tulis([p1, p2, p3].map((p) => [`keanggotaan/${p.uid}`, dokKeanggotaan(p.uid, { programId: "program-berikutnya", status: "menunggu", kelas: null })]));

  assert.deepEqual(await tinjau(admin, P, "A_pu_1", p1.uid, "diterima"), { poin: 5 });
  assert.equal((await skorSesuaiSumber(P, p1.uid, "diterima")).poin, 10);
  assert.deepEqual(await tinjau(admin, P, "A_pu_2", p1.uid, "ditolak"), { poin: 0 });
  assert.equal((await skorSesuaiSumber(P, p1.uid, "ditolak")).poin, 5);

  // Tanpa skor: dibangun dengan nama dan kelas dari pendaftarannya di program ini.
  assert.deepEqual(await tinjau(admin, P, "A_pu_1", p2.uid, "diterima"), { poin: 5 });
  const skor = await skorSesuaiSumber(P, p2.uid, "dibangun");
  assert.deepEqual([skor.nama, skor.kelas, skor.poin], ["Budi S.", "A", 5]);

  await harusGagal(tinjau(admin, P, "A_pu_1", p3.uid, "diterima"), "not-found", "Peserta tidak ditemukan.", "yang ditolak di program ini");
  assert.equal(await bacaSkor(P, p3.uid), undefined);
});

// ---------------------------------------------------------------------------------------------
// Balapan: keadaan akhir konsisten, galat hanya yang sah
// ---------------------------------------------------------------------------------------------

test("balapan: beberapa tinjau 'diterima' serentak (admin dan fasilitator) memberi poin sekali", async () => {
  const P = "abs-balap-diterima";
  const [p1] = peserta;
  await semai(P, { peserta: [{ uid: p1.uid }], pertemuan: [["A_pu_1", {}]], abstrak: [{ uid: p1.uid, pertemuanId: "A_pu_1" }] });
  const hasil = (await Promise.allSettled([
    tinjau(admin, P, "A_pu_1", p1.uid, "diterima"),
    tinjau(fasil, P, "A_pu_1", p1.uid, "diterima"),
    tinjau(admin, P, "A_pu_1", p1.uid, "diterima"),
    tinjau(fasil, P, "A_pu_1", p1.uid, "diterima"),
  ])).map(ringkas);
  for (const h of hasil) {
    if (h.ok) assert.deepEqual(h.nilai, { poin: 5 });
    else assert.equal(h.message, SIBUK, `galat sah hanya aborted, dapat: ${h.code} ${h.message}`);
  }
  assert.ok(hasil.some((h) => h.ok), "paling sedikit satu berhasil");
  const a = await bacaAbstrak(P, "A_pu_1", p1.uid);
  assert.equal(a.status, "diterima");
  assert.equal(a.poin, 5);
  const skor = await skorSesuaiSumber(P, p1.uid, "keadaan akhir");
  assert.deepEqual({ abstrak: skor.abstrak, poin: skor.poin }, { abstrak: 5, poin: 5 }, "poin hanya sekali");

  // Diulang setelah keadaan akhir tercapai: idempoten.
  assert.deepEqual(await tinjau(fasil, P, "A_pu_1", p1.uid, "diterima"), { poin: 5 });
  assert.equal((await bacaSkor(P, p1.uid)).poin, 5);
});

test("balapan: tinjau diterima dan ditolak bergantian serentak berakhir konsisten (poin abstrak = poin skor)", async () => {
  const [p1] = peserta;
  for (let putaran = 0; putaran < 3; putaran++) {
    const P = `abs-balap-bolak-balik-${putaran}`;
    await semai(P, {
      peserta: [{ uid: p1.uid }],
      pertemuan: [["A_pu_1", {}]],
      abstrak: [{ uid: p1.uid, pertemuanId: "A_pu_1" }],
      absen: [{ uid: p1.uid, pertemuanId: "A_ppu_1" }],
      skor: [{ uid: p1.uid, hadir: 1, poin: 10 }],
    });
    const panggilan = Array.from({ length: 8 }, (_, i) => tinjau(i % 2 === 0 ? admin : fasil, P, "A_pu_1", p1.uid, i % 2 === 0 ? "diterima" : "ditolak"));
    const hasil = (await Promise.allSettled(panggilan)).map(ringkas);
    for (const h of hasil) {
      if (h.ok) assert.ok(h.nilai.poin === 0 || h.nilai.poin === 5, `keluaran sah: ${JSON.stringify(h.nilai)}`);
      else assert.equal(h.message, SIBUK, `galat sah hanya aborted, dapat: ${h.code} ${h.message}`);
    }
    assert.ok(hasil.some((h) => h.ok), "paling sedikit satu berhasil");
    const a = await bacaAbstrak(P, "A_pu_1", p1.uid);
    assert.ok(a.status === "diterima" || a.status === "ditolak", "status akhir salah satu keputusan");
    assert.equal(a.poin, a.status === "diterima" ? 5 : 0, `putaran ${putaran}: abstrak.poin mengikuti status`);
    const skor = await skorSesuaiSumber(P, p1.uid, `putaran ${putaran}`);
    assert.equal(skor.abstrak, a.poin, `putaran ${putaran}: skor.abstrak = abstrak.poin`);
    assert.equal(skor.poin, 10 + a.poin, `putaran ${putaran}: skor.poin = absen + abstrak`);
  }
});

test("balapan: kirim dan tinjau 'diterima' serentak berakhir diterima, poin sekali, teks salah satu versi", async () => {
  const [p1] = peserta;
  const putaran = ["A_pu_1", "A_pu_2", "A_pu_3", "A_ppu_1"];
  const P = "abs-balap-kirim-tinjau";
  await semai(P, {
    peserta: [{ uid: p1.uid }],
    pertemuan: putaran.map((id) => [id, {}]),
    abstrak: putaran.map((id) => ({ uid: p1.uid, pertemuanId: id })),
  });
  const galatSah = new Set([SIBUK, PESAN_DITERIMA]);
  for (const pertemuanId of putaran) {
    const peninjau = pertemuanId === "A_ppu_1" ? fasilLain : fasil;
    const hasil = (await Promise.allSettled([kirim(p1, P, pertemuanId, TEKS_LAIN), tinjau(peninjau, P, pertemuanId, p1.uid, "diterima")])).map(ringkas);
    const [k, t] = hasil;
    if (!k.ok) assert.ok(galatSah.has(k.message), `galat kirim sah: ${k.code} ${k.message}`);
    else assert.deepEqual(k.nilai, { status: "diajukan" });
    if (t.ok) assert.deepEqual(t.nilai, { poin: 5 });
    else assert.equal(t.message, SIBUK, `galat tinjau sah: ${t.code} ${t.message}`);
    // Bila tinjau tidak berhasil (aborted), ulangi: keadaan akhir tetap diterima.
    if (!t.ok) assert.deepEqual(await tinjau(peninjau, P, pertemuanId, p1.uid, "diterima"), { poin: 5 });
    const a = await bacaAbstrak(P, pertemuanId, p1.uid);
    assert.equal(a.status, "diterima", `${pertemuanId}: keadaan akhir diterima`);
    assert.equal(a.poin, 5);
    assert.ok(a.teks === TEKS || a.teks === TEKS_LAIN, `${pertemuanId}: teks salah satu versi`);
    assert.deepEqual(S.periksaBentukDokumen("abstrak", a, `${pertemuanId}_${p1.uid}`), []);
  }
  const skor = await skorSesuaiSumber(P, p1.uid, "setelah empat putaran");
  assert.deepEqual({ abstrak: skor.abstrak, poin: skor.poin }, { abstrak: 20, poin: 20 }, "tepat satu poin abstrak per pertemuan");
});

test("balapan: kirim dan tinjau 'ditolak' serentak pada abstrak diterima berakhir konsisten (poin dikembalikan sekali)", async () => {
  const [p1] = peserta;
  const putaran = ["A_pu_1", "A_pu_2", "A_pu_3"];
  const P = "abs-balap-kirim-tolak";
  await semai(P, {
    peserta: [{ uid: p1.uid }],
    pertemuan: putaran.map((id) => [id, {}]),
    abstrak: putaran.map((id) => ({ uid: p1.uid, pertemuanId: id, status: "diterima", poin: 5 })),
    skor: [{ uid: p1.uid, abstrak: 15, poin: 15 }],
  });
  for (const [i, pertemuanId] of putaran.entries()) {
    const hasil = (await Promise.allSettled([kirim(p1, P, pertemuanId, TEKS_LAIN), tinjau(fasil, P, pertemuanId, p1.uid, "ditolak", "Perlu revisi.")])).map(ringkas);
    const [k, t] = hasil;
    if (!k.ok) assert.ok(k.message === PESAN_DITERIMA || k.message === SIBUK, `galat kirim sah: ${k.code} ${k.message}`);
    if (!t.ok) {
      assert.equal(t.message, SIBUK, `galat tinjau sah: ${t.code} ${t.message}`);
      await tinjau(fasil, P, pertemuanId, p1.uid, "ditolak", "Perlu revisi.");
    }
    const a = await bacaAbstrak(P, pertemuanId, p1.uid);
    // Urutan tinjau lebih dulu: ditolak lalu kirim mengembalikan ke diajukan; kirim lebih dulu ditolak (terkunci), lalu ditolak.
    assert.ok(a.status === "ditolak" || a.status === "diajukan", `${pertemuanId}: status akhir ${a.status}`);
    assert.equal(a.poin, 0);
    const skor = await skorSesuaiSumber(P, p1.uid, `putaran ${i}`);
    assert.equal(skor.abstrak, 5 * (putaran.length - i - 1), `putaran ${i}: poin dikembalikan tepat sekali`);
  }
  assert.equal((await bacaSkor(P, p1.uid)).poin, 0);
});

test("balapan: dua kirim serentak (klik ganda) menghasilkan satu dokumen diajukan", async () => {
  const [p1] = peserta;
  for (const [i, pertemuanId] of ["A_pu_1", "A_pu_2", "A_pu_3"].entries()) {
    const P = `abs-balap-klik-ganda-${i}`;
    await semai(P, { peserta: [{ uid: p1.uid }], pertemuan: [[pertemuanId, {}]] });
    const hasil = (await Promise.allSettled([kirim(p1, P, pertemuanId, TEKS), kirim(p1, P, pertemuanId, TEKS_LAIN, "https://contoh.id/a"), kirim(p1, P, pertemuanId, TEKS)])).map(ringkas);
    for (const h of hasil) {
      if (h.ok) assert.deepEqual(h.nilai, { status: "diajukan" });
      else assert.equal(h.message, SIBUK, `galat sah hanya aborted, dapat: ${h.code} ${h.message}`);
    }
    assert.ok(hasil.some((h) => h.ok), "paling sedikit satu berhasil");
    const semua = await alur.bacaKoleksi(`program/${P}/abstrak`);
    assert.deepEqual(semua.map((d) => d.id), [`${pertemuanId}_${p1.uid}`], "tepat satu dokumen");
    const { id, ...a } = semua[0];
    assert.deepEqual(S.periksaBentukDokumen("abstrak", a, id), []);
    assert.equal(a.status, "diajukan");
    assert.ok(a.teks === TEKS || a.teks === TEKS_LAIN);
    assert.ok(a.tautan === "" || a.tautan === "https://contoh.id/a", "tautan sesuai versi teksnya atau kosong");
    assert.equal(a.teks === TEKS_LAIN, a.tautan === "https://contoh.id/a", "teks dan tautan berasal dari satu pengiriman yang sama");
  }
});

test("balapan: tinjau dua abstrak berbeda milik peserta yang sama serentak tidak kehilangan poin (skor.abstrak = jumlah)", async () => {
  const [p1] = peserta;
  for (let putaran = 0; putaran < 3; putaran++) {
    const P = `abs-balap-dua-abstrak-${putaran}`;
    await semai(P, {
      peserta: [{ uid: p1.uid }],
      pertemuan: [["A_pu_1", {}], ["A_pu_2", {}], ["A_pu_3", {}]],
      abstrak: ["A_pu_1", "A_pu_2", "A_pu_3"].map((id) => ({ uid: p1.uid, pertemuanId: id })),
      ...(putaran === 1 ? { absen: [{ uid: p1.uid, pertemuanId: "A_ppu_1" }], skor: [{ uid: p1.uid, hadir: 1, poin: 10 }] } : {}),
    });
    const hasil = (await Promise.allSettled([
      tinjau(admin, P, "A_pu_1", p1.uid, "diterima"),
      tinjau(fasil, P, "A_pu_2", p1.uid, "diterima"),
      tinjau(admin, P, "A_pu_3", p1.uid, "diterima"),
    ])).map(ringkas);
    for (const h of hasil) {
      if (h.ok) assert.deepEqual(h.nilai, { poin: 5 });
      else assert.equal(h.message, SIBUK, `galat sah hanya aborted, dapat: ${h.code} ${h.message}`);
    }
    // Yang gagal aborted diulang; keadaan akhir tetap tiga diterima.
    for (const [i, h] of hasil.entries()) if (!h.ok) await tinjau(admin, P, ["A_pu_1", "A_pu_2", "A_pu_3"][i], p1.uid, "diterima");
    const skor = await skorSesuaiSumber(P, p1.uid, `putaran ${putaran}`);
    assert.equal(skor.abstrak, 15, `putaran ${putaran}: tiga abstrak diterima`);
    assert.equal(skor.poin, 15 + (putaran === 1 ? 10 : 0));
  }
});

test("balapan: tinjau 'diterima' dan putuskan 'ditolak' serentak tidak meninggalkan skor yatim (A-21)", async () => {
  const [p1] = peserta;
  for (let putaran = 0; putaran < 3; putaran++) {
    const P = `abs-balap-putuskan-${putaran}`;
    await semai(P, {
      program: { jumlahPendaftar: 1 },
      pendaftar: true,
      peserta: [{ uid: p1.uid }],
      pertemuan: [["A_pu_1", {}]],
      abstrak: [{ uid: p1.uid, pertemuanId: "A_pu_1" }],
    });
    const hasil = (await Promise.allSettled([
      tinjau(fasil, P, "A_pu_1", p1.uid, "diterima"),
      admin.panggil("kelolaPendaftar", { aksi: "putuskan", programId: P, keputusan: [{ uid: p1.uid, status: "ditolak" }] }),
    ])).map(ringkas);
    const [t, p] = hasil;
    if (t.ok) assert.deepEqual(t.nilai, { poin: 5 });
    else assert.ok(t.message === "Peserta tidak ditemukan." || t.message === SIBUK, `galat tinjau sah: ${t.code} ${t.message}`);
    assert.ok(p.ok, `putuskan berhasil: ${JSON.stringify(p)}`);
    assert.deepEqual(p.nilai.hasil.map((h) => ({ uid: h.uid, ok: h.ok })), [{ uid: p1.uid, ok: true }], "putuskan ok");
    assert.equal((await alur.baca(`program/${P}/pendaftar/${p1.uid}`)).status, "ditolak");
    assert.equal(await alur.baca(`keanggotaan/${p1.uid}`), undefined, "keanggotaan program ini dihapus");
    assert.equal(await bacaSkor(P, p1.uid), undefined, `putaran ${putaran}: tidak ada skor untuk peserta yang ditolak`);
    const a = await bacaAbstrak(P, "A_pu_1", p1.uid);
    assert.deepEqual(S.periksaBentukDokumen("abstrak", a, `A_pu_1_${p1.uid}`), []);
    assert.equal(a.poin, a.status === "diterima" ? 5 : 0);
    // Setelah penolakan, meninjau ditolak dengan pesan kontrak dan tidak menghidupkan skor.
    await harusGagal(tinjau(fasil, P, "A_pu_1", p1.uid, "diterima"), "not-found", "Peserta tidak ditemukan.", "setelah ditolak");
    assert.deepEqual(await tinjau(fasil, P, "A_pu_1", p1.uid, "ditolak"), { poin: 0 }, "antreannya tetap bisa dibersihkan");
    assert.equal(await bacaSkor(P, p1.uid), undefined);
  }
});

test("balapan: tinjau dan keluarProgram serentak tidak meninggalkan abstrak, skor, atau keanggotaan", async () => {
  const [p1] = peserta;
  for (let putaran = 0; putaran < 3; putaran++) {
    const P = `abs-balap-keluar-${putaran}`;
    await semai(P, {
      program: { jumlahPendaftar: 1 },
      pendaftar: true,
      peserta: [{ uid: p1.uid }],
      pertemuan: [["A_pu_1", {}], ["A_pu_2", {}]],
      abstrak: [{ uid: p1.uid, pertemuanId: "A_pu_1" }, { uid: p1.uid, pertemuanId: "A_pu_2", status: "diterima", poin: 5 }],
      skor: [{ uid: p1.uid, abstrak: 5, poin: 5 }],
    });
    const hasil = (await Promise.allSettled([
      tinjau(fasil, P, "A_pu_1", p1.uid, "diterima"),
      tinjau(admin, P, "A_pu_2", p1.uid, "ditolak"),
      p1.panggil("keluarProgram", { programId: P }),
    ])).map(ringkas);
    const galatSah = new Set(["Peserta tidak ditemukan.", "Abstrak tidak ditemukan.", SIBUK]);
    for (const h of hasil.slice(0, 2)) if (!h.ok) assert.ok(galatSah.has(h.message), `galat tinjau sah: ${h.code} ${h.message}`);
    assert.ok(hasil[2].ok, `keluarProgram berhasil: ${JSON.stringify(hasil[2])}`);
    assert.deepEqual(hasil[2].nilai, { keluar: true });
    assert.equal(await alur.baca(`keanggotaan/${p1.uid}`), undefined, "keanggotaan terhapus");
    assert.equal(await bacaSkor(P, p1.uid), undefined, `putaran ${putaran}: skor terhapus`);
    assert.equal((await alur.bacaKoleksi(`program/${P}/abstrak`)).filter((d) => d.uid === p1.uid).length, 0, `putaran ${putaran}: abstrak terhapus`);
  }
});
