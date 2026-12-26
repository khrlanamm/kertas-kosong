// Tes alur absen QR di emulator (kontrak bagian 3, 4.9, 4.10, 4.13, 8.6, 9, 13; A-02, A-35, A-61 sampai A-63, A-69).
// Mencakup `kelolaPresensi.{buka, tutup}`, `kodeAbsen`, dan `absen`. Data awal disemai langsung (rules mati); semua tindakan lewat
// callable asli. Jam fungsi adalah jam NYATA, jadi jadwal disemai relatif Date.now() dan token/kode dihitung dari rahasia yang
// disemai atau dibaca (kodeJendela.turunkanKode/nomorJendela), tanpa menunggu waktu nyata. Tes balapan ada di
// alur-bimbel-absen-balapan.test.mjs. Jalankan lewat `npm run test:emulator` (ikut pola test/alur*.test.mjs).
import assert from "node:assert/strict";
import { createHash, createHmac } from "node:crypto";
import { after, before, test } from "node:test";
import { deleteDoc, doc, getDoc, setDoc, Timestamp, updateDoc, writeBatch } from "firebase/firestore";
import { buatKlien, tutupKlien } from "./bantu.mjs";
import { PROYEK, fixtureSah, siapkanAlur } from "./bantu-alur-bimbel.mjs";

const S = await import("../lib/bimbel/skema.js");
const KJ = await import("../lib/bimbel/kodeJendela.js");

const MENIT = 60_000;
const HARI = 24 * 60 * MENIT;
const RAHASIA = "9f".repeat(32);
/** Periode terpanjang yang sah: batas jendela jarang terlewati saat tes berjalan. */
const PERIODE = 300;
const SIBUK = "Server sedang sibuk. Coba lagi.";

const ts = (milidetik) => Timestamp.fromMillis(milidetik);
const ms = (v) => (v !== null && typeof v === "object" && typeof v.toMillis === "function" ? v.toMillis() : v);
const tidur = (d) => new Promise((r) => setTimeout(r, d));

/** `{code, message, details}` galat sebuah janji (atau null). Klien Functions menambahkan " [status]" di ujung pesan; dibuang di sini. */
async function galatDari(janji) {
  try {
    await janji;
    return null;
  } catch (e) {
    return {
      code: String(e.code ?? "").replace(/^functions\//, ""),
      message: String(e.message ?? "").replace(/ \[\d{3}\]$/, ""),
      details: e.details,
    };
  }
}

/** Galat harus berkode, berpesan, dan beralasan persis ini. */
function harusGalat(g, { code, pesan, alasan, sisaDetik, ket = "" }) {
  assert.notEqual(g, null, `harus galat ${ket}`);
  assert.equal(g.code, code, `kode ${ket}: ${JSON.stringify(g)}`);
  assert.equal(g.message, pesan, `pesan ${ket}`);
  if (alasan === undefined) assert.equal(g.details, undefined, `tanpa details ${ket}`);
  else if (sisaDetik === undefined) assert.deepEqual(g.details, { alasan }, `details ${ket}`);
  else assert.deepEqual(g.details, { alasan, sisaDetik }, `details ${ket}`);
}

let alur;
let admin;
let biasa;
let belumVerifikasi;
let tamu;
let fasilitator;
let fasilitatorLain;
let tentor;
const klienLain = [];
const kolam = [];

before(async () => {
  alur = await siapkanAlur();
  admin = await alur.akun("absen-admin", { admin: true });
  biasa = await alur.akun("absen-biasa");
  belumVerifikasi = await alur.akun("absen-belum", { terverifikasi: false });
  fasilitator = await alur.akun("absen-fasilitator");
  fasilitatorLain = await alur.akun("absen-fasilitator-lain");
  tentor = await alur.akun("absen-tentor");
  tamu = buatKlien(PROYEK, "absen-tamu", klienLain);
});

after(async () => {
  await tutupKlien(klienLain);
  await alur?.bersihkan();
});

/** Akun peserta ke-`n` (dibuat sekali, dipakai ulang antar tes; keanggotaannya disemai ulang tiap tes). */
async function akunKe(n) {
  while (kolam.length < n) kolam.push(await alur.akun(`absen-peserta-${kolam.length + 1}`));
  return kolam[n - 1];
}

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

const hapusAnggota = (uid) => alur.seed((db) => deleteDoc(doc(db, `keanggotaan/${uid}`)));

const dokProgram = (u = {}) => ({ ...fixtureSah("program", "bimbel lengkap 7 mapel 2 kelas 3 fase").data, status: "terbit", uji: false, ...u });

function dokPertemuan(id, u = {}) {
  const [kelas, mapel, fase] = id.split("_");
  const n = Date.now();
  return {
    kelas,
    mapel,
    fase: Number(fase),
    judul: "Pertemuan contoh",
    mulai: ts(n - 10 * MENIT),
    selesai: ts(n + 110 * MENIT),
    linkRekaman: "",
    catatan: "",
    absenDibuka: false,
    absenSampai: null,
    bukaKe: 0,
    dibuat: ts(n - HARI),
    diperbarui: ts(n - HARI),
    diperbaruiOleh: null,
    ...u,
  };
}

/** Penggantian untuk pertemuan dengan absen terbuka satu jam lagi, pembukaan ke-1. */
const terbuka = (u = {}) => ({ absenDibuka: true, absenSampai: ts(Date.now() + 60 * MENIT), bukaKe: 1, ...u });

const dokRahasia = (u = {}) => ({ kunci: RAHASIA, bukaKe: 1, periodeDetik: PERIODE, dibuat: ts(Date.now()), ...u });

function dokSlot(slotId, { tentor: t = [], fasilitator: f = [] } = {}) {
  const [kelas, mapel] = slotId.split("_");
  const anggota = (u) => ({ uid: u, nama: `Nama ${u}` });
  return { kelas, mapel, tentor: t.map(anggota), tentorUid: [...t], fasilitator: f.map(anggota), fasilitatorUid: [...f], diperbarui: ts(Date.now()) };
}

function dokAnggota(uid, { programId, peran = "peserta", status = "diterima", kelas = "A", nama = "Siti Aminah" }) {
  const n = Date.now();
  return { uid, programId, peran, status, kelas: peran === "peserta" ? kelas : null, mapel: [], nama, dibuat: ts(n), diperbarui: ts(n) };
}

const dokCoba = (uid, u = {}) => ({ uid, bukaKe: 1, gagalBeruntun: 0, totalTebakan: 0, jumlahKunci: 0, sampai: null, terakhir: ts(Date.now()), ...u });

const dokSkor = (uid, u = {}) => ({ uid, nama: "Rani C.", kelas: "A", poin: 0, hadir: 0, lintas: 0, bonus: 0, abstrak: 0, koreksi: 0, diperbarui: ts(Date.now()), ...u });

/**
 * Semai satu program. `pertemuan` dan `rahasia`: peta id pertemuan ke penggantian dokumen (bawaan: `A_pu_1` dengan absen terbuka dan
 * rahasia sah; `{}` berarti tidak ada). `slot`: `{A_pu: {fasilitator: [uid], tentor: [uid]}}`. `anggota`: `{uid, programId?, peran?, status?, kelas?, nama?}`.
 */
async function semai(P, { program = {}, pertemuan = { A_pu_1: terbuka() }, rahasia = { A_pu_1: {} }, slot = {}, anggota = [], coba = [], skor = [], absen = [] } = {}) {
  const daftar = [[`program/${P}`, dokProgram(program)]];
  for (const [id, u] of Object.entries(pertemuan)) daftar.push([`program/${P}/pertemuan/${id}`, dokPertemuan(id, u)]);
  for (const [id, u] of Object.entries(rahasia)) daftar.push([`program/${P}/pertemuan/${id}/rahasia/kunci`, dokRahasia(u)]);
  for (const [id, u] of Object.entries(slot)) daftar.push([`program/${P}/slot/${id}`, dokSlot(id, u)]);
  for (const a of anggota) daftar.push([`keanggotaan/${a.uid}`, dokAnggota(a.uid, { programId: P, ...a })]);
  for (const c of coba) daftar.push([`program/${P}/pertemuan/${c.pertemuanId ?? "A_pu_1"}/coba/${c.uid}`, dokCoba(c.uid, c.data ?? {})]);
  for (const s of skor) daftar.push([`program/${P}/skor/${s.uid}`, dokSkor(s.uid, s)]);
  for (const a of absen) daftar.push([`program/${P}/absen/${a.pertemuanId ?? "A_pu_1"}_${a.uid}`, a.data]);
  await tulis(daftar);
}

const baca = {
  pertemuan: (P, id = "A_pu_1") => alur.baca(`program/${P}/pertemuan/${id}`),
  rahasia: (P, id = "A_pu_1") => alur.baca(`program/${P}/pertemuan/${id}/rahasia/kunci`),
  coba: (P, uid, id = "A_pu_1") => alur.baca(`program/${P}/pertemuan/${id}/coba/${uid}`),
  absen: (P, uid, id = "A_pu_1") => alur.baca(`program/${P}/absen/${id}_${uid}`),
  skor: (P, uid) => alur.baca(`program/${P}/skor/${uid}`),
  absenSemua: (P) => alur.bacaKoleksi(`program/${P}/absen`),
};

/** Jangan kirim token di ujung jendela: tunggu bila sisa jendela kurang dari 8 detik (jarang, paling lama 8 detik). */
async function amanJendela(periode = PERIODE) {
  const sisa = periode * 1000 - (Date.now() % (periode * 1000));
  if (sisa < 8000) await tidur(sisa + 100);
}

/** Token dan kode jendela sekarang (+ `selisih`) dari rahasia yang disemai. */
async function kode(selisih = 0, { pertemuanId = "A_pu_1", bukaKe = 1, rahasiaHex = RAHASIA, periode = PERIODE } = {}) {
  await amanJendela(periode);
  return KJ.turunkanKode(rahasiaHex, pertemuanId, bukaKe, KJ.nomorJendela(Date.now(), periode) + selisih);
}

/** Kode 6 digit yang salah untuk jendela sekarang dan sebelumnya. */
async function kodeSalah(opsi = {}) {
  const sah = new Set([(await kode(0, opsi)).kode, (await kode(-1, opsi)).kode]);
  for (let n = 123456; ; n++) {
    const k = String(n % 1_000_000).padStart(6, "0");
    if (!sah.has(k)) return k;
  }
}

const absen = (akun, P, data, pertemuanId = "A_pu_1") => akun.panggil("absen", { programId: P, pertemuanId, ...data });
const presensi = (akun, aksi, P, data = {}, pertemuanId = "A_pu_1") => akun.panggil("kelolaPresensi", { aksi, programId: P, pertemuanId, ...data });
const kodeAbsen = (akun, P, pertemuanId = "A_pu_1") => akun.panggil("kodeAbsen", { programId: P, pertemuanId });

const keluaranSah = (callable, r, aksi) => assert.deepEqual(S.periksaKeluaran(callable, r, aksi), [], `keluaran ${callable}: ${JSON.stringify(r)}`);

// ---------------------------------------------------------------------------------------------
// buka
// ---------------------------------------------------------------------------------------------

test("buka: fasilitator slot membuka absen: rahasia baru, pertemuan terbuka, keluaran dan dokumen sesuai kontrak", async () => {
  const P = "ab-buka-dasar";
  await semai(P, { pertemuan: { A_pu_1: {} }, rahasia: {}, slot: { A_pu: { fasilitator: [fasilitator.uid] } } });
  const sebelum = Date.now();
  const r = await presensi(fasilitator, "buka", P);
  const sesudah = Date.now();
  keluaranSah("kelolaPresensi", r, "buka");
  assert.equal(r.absenDibuka, true);
  assert.equal(r.bukaKe, 1);
  assert.ok(r.absenSampaiMs >= sebelum + 120 * MENIT && r.absenSampaiMs <= sesudah + 120 * MENIT, "absenSampai = sekarang + poin.absenMenit (120)");

  const p = await baca.pertemuan(P);
  assert.equal(p.absenDibuka, true);
  assert.equal(p.bukaKe, 1);
  assert.equal(ms(p.absenSampai), r.absenSampaiMs);
  assert.equal(p.diperbaruiOleh, fasilitator.uid);
  assert.ok(ms(p.diperbarui) >= sebelum - 2000, "diperbarui memakai stempel server");
  assert.deepEqual(S.periksaBentukDokumen("pertemuan", p, "A_pu_1"), []);

  const k = await baca.rahasia(P);
  assert.match(k.kunci, /^[0-9a-f]{64}$/);
  assert.equal(k.bukaKe, 1);
  assert.equal(k.periodeDetik, 60, "snapshot poin.kodeDetik program");
  assert.deepEqual(S.periksaBentukDokumen("rahasiaKunci", k), []);
});

test("buka: periode kode di-snapshot dari poin.kodeDetik dan absenSampai dari poin.absenMenit saat buka", async () => {
  const P = "ab-buka-snapshot";
  const poin = { ...dokProgram().poin, kodeDetik: 90, absenMenit: 45 };
  await semai(P, { program: { poin }, pertemuan: { A_pu_1: {} }, rahasia: {}, slot: { A_pu: { fasilitator: [fasilitator.uid] } } });
  const sebelum = Date.now();
  const r = await presensi(fasilitator, "buka", P);
  assert.ok(Math.abs(r.absenSampaiMs - (sebelum + 45 * MENIT)) < 15_000);
  assert.equal((await baca.rahasia(P)).periodeDetik, 90);
  // Mengubah pengaturan program sesudahnya tidak mengubah snapshot rahasia yang sedang berlaku.
  await tulis([[`program/${P}`, dokProgram({ poin: { ...poin, kodeDetik: 200 } })]]);
  const lagi = await kodeAbsen(fasilitator, P);
  assert.equal(lagi.periodeDetik, 90);
});

test("buka dua kali tidak memutar rahasia (aman klik ganda); keadaan sekarang dikembalikan tanpa tulis", async () => {
  const P = "ab-buka-ganda";
  await semai(P, { pertemuan: { A_pu_1: {} }, rahasia: {}, slot: { A_pu: { fasilitator: [fasilitator.uid] } } });
  const r1 = await presensi(fasilitator, "buka", P);
  const kunci1 = (await baca.rahasia(P)).kunci;
  const diperbarui1 = ms((await baca.pertemuan(P)).diperbarui);
  await tidur(20);
  const r2 = await presensi(fasilitator, "buka", P);
  keluaranSah("kelolaPresensi", r2, "buka");
  assert.deepEqual(r2, r1, "keluaran sama persis");
  assert.equal((await baca.rahasia(P)).kunci, kunci1, "rahasia tidak diputar");
  assert.equal(ms((await baca.pertemuan(P)).diperbarui), diperbarui1, "tidak ada tulisan");
  const r3 = await presensi(admin, "buka", P);
  assert.deepEqual(r3, r1, "admin juga mendapat keadaan yang sama");
  assert.equal((await baca.rahasia(P)).kunci, kunci1);
});

test("buka dengan rotasi memutar rahasia, menaikkan bukaKe, dan menyegarkan absenSampai; kode lama tidak berlaku lagi", async () => {
  const P = "ab-buka-rotasi";
  const peserta = await akunKe(1);
  await semai(P, { pertemuan: { A_pu_1: {} }, rahasia: {}, slot: { A_pu: { fasilitator: [fasilitator.uid] } }, anggota: [{ uid: peserta.uid }] });
  const r1 = await presensi(fasilitator, "buka", P);
  const k1 = await baca.rahasia(P);
  const lama = KJ.turunkanKode(k1.kunci, "A_pu_1", 1, KJ.nomorJendela(Date.now(), k1.periodeDetik));
  await tidur(30);
  const r2 = await presensi(fasilitator, "buka", P, { rotasi: true });
  keluaranSah("kelolaPresensi", r2, "buka");
  assert.equal(r2.bukaKe, 2);
  assert.ok(r2.absenSampaiMs > r1.absenSampaiMs, "absenSampai disegarkan");
  const k2 = await baca.rahasia(P);
  assert.notEqual(k2.kunci, k1.kunci);
  assert.equal(k2.bukaKe, 2);
  assert.equal((await baca.pertemuan(P)).bukaKe, 2);
  // token pembukaan pertama sudah tidak berlaku, token pembukaan kedua berlaku
  harusGalat(await galatDari(absen(peserta, P, { token: lama.token })), {
    code: "failed-precondition",
    pesan: "Kode tidak valid atau sudah kedaluwarsa.",
    alasan: "kodeTidakValid",
    ket: "token lama",
  });
  const baru = KJ.turunkanKode(k2.kunci, "A_pu_1", 2, KJ.nomorJendela(Date.now(), k2.periodeDetik));
  assert.equal((await absen(peserta, P, { token: baru.token })).status, "berhasil");
  const r3 = await presensi(fasilitator, "buka", P, { rotasi: false });
  assert.equal(r3.bukaKe, 2, "rotasi false tidak memutar");
});

test("rahasia per pembukaan acak: dua program dengan id pertemuan dan bukaKe yang sama mendapat kunci berbeda, dan kunci bukan turunan dari id yang bisa ditebak", async () => {
  const kunci = [];
  for (const P of ["ab-rahasia-acak-1", "ab-rahasia-acak-2"]) {
    await semai(P, { pertemuan: { A_pu_1: {} }, rahasia: {}, slot: { A_pu: { fasilitator: [fasilitator.uid] } } });
    assert.equal((await presensi(fasilitator, "buka", P)).bukaKe, 1);
    const k = await baca.rahasia(P);
    assert.match(k.kunci, /^[0-9a-f]{64}$/);
    // Turunan deterministik dari yang diketahui siapa pun (id program, id pertemuan, bukaKe, uid pembuka) tidak boleh cocok.
    const bahan = [P, "A_pu_1", "1", fasilitator.uid];
    const kandidat = [];
    for (const pemisah of ["|", ":", "/", "_", ""]) {
      for (const urutan of [bahan.slice(0, 3), bahan.slice(1, 3), bahan, [P, "A_pu_1"], ["A_pu_1"], [P]]) {
        const teks = urutan.join(pemisah);
        kandidat.push(createHash("sha256").update(teks).digest("hex"), createHmac("sha256", P).update(teks).digest("hex"));
      }
    }
    assert.ok(!kandidat.includes(k.kunci), "kunci bukan hash id");
    kunci.push(k.kunci);
  }
  assert.notEqual(kunci[0], kunci[1], "program berbeda, pertemuan dan bukaKe sama: rahasia tetap berbeda");
  // Mengembalikan program yang sama ke keadaan awal (pertemuan tertutup, rahasia dihapus) lalu membuka lagi: bukaKe kembali 1,
  // jadi semua masukan persis sama dengan pembukaan pertama, tetapi kuncinya tetap baru.
  await semai("ab-rahasia-acak-1", { pertemuan: { A_pu_1: {} }, rahasia: {}, slot: { A_pu: { fasilitator: [fasilitator.uid] } } });
  await alur.seed((db) => deleteDoc(doc(db, "program/ab-rahasia-acak-1/pertemuan/A_pu_1/rahasia/kunci")));
  await presensi(fasilitator, "buka", "ab-rahasia-acak-1");
  const ulang = await baca.rahasia("ab-rahasia-acak-1");
  assert.equal(ulang.bukaKe, 1);
  assert.ok(!kunci.includes(ulang.kunci), "masukan yang persis sama tidak menghasilkan kunci yang sama");
});

test("buka: jendela fasilitator (60 menit sebelum mulai sampai 180 menit sesudah selesai); admin bebas jendela", async () => {
  const P = "ab-buka-jendela";
  const n = Date.now();
  const di = (mulaiRelatif, selesaiRelatif) => ({ mulai: ts(n + mulaiRelatif * MENIT), selesai: ts(n + selesaiRelatif * MENIT) });
  const kasus = {
    A_pu_1: di(62, 182), // 62 menit lagi: terlalu awal
    A_pu_2: di(58, 178), // 58 menit lagi: sudah boleh
    A_pk_1: di(-300, -182), // selesai 182 menit lalu: terlambat
    A_pk_2: di(-300, -178), // selesai 178 menit lalu: masih boleh
    B_pu_1: di(30 * 24 * 60, 30 * 24 * 60 + 120), // sebulan lagi: hanya admin
    B_pu_2: di(-30 * 24 * 60, -30 * 24 * 60 + 120), // sebulan lalu: hanya admin
  };
  const pertemuan = Object.fromEntries(Object.entries(kasus).map(([id, u]) => [id, u]));
  await semai(P, {
    pertemuan,
    rahasia: {},
    slot: { A_pu: { fasilitator: [fasilitator.uid] }, A_pk: { fasilitator: [fasilitator.uid] }, B_pu: { fasilitator: [fasilitator.uid] } },
  });
  harusGalat(await galatDari(presensi(fasilitator, "buka", P, {}, "A_pu_1")), { code: "failed-precondition", pesan: "Absen baru bisa dibuka 60 menit sebelum kelas.", ket: "terlalu awal" });
  assert.equal((await presensi(fasilitator, "buka", P, {}, "A_pu_2")).bukaKe, 1);
  harusGalat(await galatDari(presensi(fasilitator, "buka", P, {}, "A_pk_1")), { code: "failed-precondition", pesan: "Waktu untuk membuka absen sudah lewat.", ket: "terlambat" });
  assert.equal((await presensi(fasilitator, "buka", P, {}, "A_pk_2")).bukaKe, 1);
  harusGalat(await galatDari(presensi(fasilitator, "buka", P, {}, "B_pu_1")), { code: "failed-precondition", pesan: "Absen baru bisa dibuka 60 menit sebelum kelas.", ket: "sebulan lagi" });
  harusGalat(await galatDari(presensi(fasilitator, "buka", P, {}, "B_pu_2")), { code: "failed-precondition", pesan: "Waktu untuk membuka absen sudah lewat.", ket: "sebulan lalu" });
  for (const id of ["A_pu_1", "A_pk_1", "B_pu_1", "B_pu_2"]) {
    const r = await presensi(admin, "buka", P, {}, id);
    assert.equal(r.bukaKe, 1, `admin membuka ${id}`);
  }
  assert.equal((await baca.pertemuan(P, "A_pu_1")).absenDibuka, true);
  assert.equal(await baca.rahasia(P, "B_pu_1").then((k) => k.bukaKe), 1);
  assert.equal((await baca.pertemuan(P, "B_pu_1")).diperbaruiOleh, admin.uid);
  // yang ditolak fasilitator tidak meninggalkan jejak
  assert.equal(await baca.rahasia(P, "A_pk_1").then((k) => k.bukaKe), 1, "A_pk_1 dibuka admin");
  const dariFasilitator = await baca.pertemuan(P, "A_pu_2");
  assert.equal(dariFasilitator.diperbaruiOleh, fasilitator.uid);
});

test("buka: pertemuan belum berjadwal ditolak, juga untuk admin", async () => {
  const P = "ab-buka-tanpa-jadwal";
  await semai(P, { pertemuan: { A_pu_1: { mulai: null, selesai: null } }, rahasia: {}, slot: { A_pu: { fasilitator: [fasilitator.uid] } } });
  for (const akun of [fasilitator, admin]) {
    harusGalat(await galatDari(presensi(akun, "buka", P)), { code: "failed-precondition", pesan: "Jadwal pertemuan belum diatur panitia.", ket: akun.nama });
  }
  assert.equal(await baca.rahasia(P), undefined, "tidak ada rahasia dibuat");
  assert.equal((await baca.pertemuan(P)).absenDibuka, false);
});

test("buka: setiap aktor non-staf ditolak (peserta, orang biasa, tentor slot ini, fasilitator slot lain), tanpa jejak", async () => {
  const P = "ab-buka-aktor";
  const peserta = await akunKe(1);
  await semai(P, {
    pertemuan: { A_pu_1: {} },
    rahasia: {},
    slot: { A_pu: { fasilitator: [fasilitator.uid], tentor: [tentor.uid] }, A_pk: { fasilitator: [fasilitatorLain.uid] } },
    anggota: [{ uid: peserta.uid }, { uid: tentor.uid, peran: "tentor" }],
  });
  const pesan = "Hanya fasilitator kelas ini yang bisa membuka absen.";
  for (const [nama, akun] of [["peserta", peserta], ["orang biasa", biasa], ["tentor slot ini", tentor], ["fasilitator slot lain", fasilitatorLain]]) {
    harusGalat(await galatDari(presensi(akun, "buka", P)), { code: "permission-denied", pesan, ket: nama });
  }
  const p = await baca.pertemuan(P);
  assert.equal(p.absenDibuka, false);
  assert.equal(p.bukaKe, 0);
  assert.equal(await baca.rahasia(P), undefined);
});

test("buka: akun belum verifikasi dan tamu ditolak", async () => {
  const P = "ab-buka-gerbang";
  await semai(P, { pertemuan: { A_pu_1: {} }, rahasia: {}, slot: { A_pu: { fasilitator: [belumVerifikasi.uid] } } });
  const g1 = await galatDari(presensi(belumVerifikasi, "buka", P));
  assert.equal(g1?.code, "failed-precondition");
  assert.equal(g1.message, "Verifikasi email kamu terlebih dahulu.");
  const g2 = await galatDari(presensi(tamu, "buka", P));
  assert.equal(g2?.code, "unauthenticated");
  assert.equal(await baca.rahasia(P), undefined);
});

test("buka: program non-bimbel, selesai, berakhir, dihapus, atau tidak ada ditolak; pertemuan tidak ada ditolak", async () => {
  const slot = { A_pu: { fasilitator: [fasilitator.uid] } };
  const kasus = [
    ["seminar", { jenis: "seminar" }, "failed-precondition", "Fitur ini hanya untuk program bimbel."],
    ["selesai", { status: "selesai" }, "failed-precondition", "Program ini sudah tidak aktif."],
    ["berakhir", { berakhir: ts(Date.now() - MENIT) }, "failed-precondition", "Program ini sudah tidak aktif."],
    ["dihapus", { status: "dihapus" }, "failed-precondition", "Program ini sudah tidak aktif."],
  ];
  for (const [nama, program, code, pesan] of kasus) {
    const P = `ab-buka-program-${nama}`;
    await semai(P, { program, pertemuan: { A_pu_1: {} }, rahasia: {}, slot });
    for (const akun of [fasilitator, admin]) {
      const g = await galatDari(presensi(akun, "buka", P));
      assert.equal(g?.code, code, `${nama} ${akun.nama}`);
      assert.equal(g.message, pesan, `${nama} ${akun.nama}`);
    }
    assert.equal(await baca.rahasia(P), undefined, `${nama}: tanpa rahasia`);
  }
  const g1 = await galatDari(presensi(admin, "buka", "ab-buka-tidak-ada"));
  assert.equal(g1?.code, "not-found");
  assert.equal(g1.message, "Program tidak ditemukan.");
  const P2 = "ab-buka-tanpa-pertemuan";
  await semai(P2, { pertemuan: {}, rahasia: {}, slot });
  const g2 = await galatDari(presensi(admin, "buka", P2));
  assert.equal(g2?.code, "not-found");
  assert.equal(g2.message, "Pertemuan tidak ditemukan.");
  // orang biasa tidak mendapat petunjuk soal keberadaan program atau pertemuan
  for (const [P, id] of [["ab-buka-tidak-ada", "A_pu_1"], [P2, "A_pu_1"]]) {
    const g = await galatDari(presensi(biasa, "buka", P, {}, id));
    assert.equal(g?.code, "permission-denied");
  }
});

test("buka: masukan tidak sah ditolak invalid-argument (id, rotasi, kunci asing termasuk payload jam)", async () => {
  const P = "ab-buka-masukan";
  await semai(P, { pertemuan: { A_pu_1: {} }, rahasia: {}, slot: { A_pu: { fasilitator: [fasilitator.uid] } } });
  const buruk = [
    { programId: "../x", pertemuanId: "A_pu_1" },
    { programId: P, pertemuanId: "x" },
    { programId: P, pertemuanId: "A_pu_01" },
    { programId: P, pertemuanId: "A_pu_13" },
    { programId: P, pertemuanId: "A_pu_1", rotasi: "ya" },
    { programId: P, pertemuanId: "A_pu_1", rotasi: null },
    { programId: P, pertemuanId: "A_pu_1", sekarang: 0 },
    { programId: P, pertemuanId: "A_pu_1", sekarangMs: 1 },
    { programId: P },
    { pertemuanId: "A_pu_1" },
  ];
  for (const data of buruk) {
    const g = await galatDari(fasilitator.panggil("kelolaPresensi", { aksi: "buka", ...data }));
    assert.equal(g?.code, "invalid-argument", JSON.stringify(data));
  }
  assert.equal(await baca.rahasia(P), undefined, "tidak ada yang dibuka");
});

// ---------------------------------------------------------------------------------------------
// tutup
// ---------------------------------------------------------------------------------------------

test("tutup: fasilitator menutup (absenDibuka false, absenSampai sekarang); menutup lagi idempoten tanpa tulis", async () => {
  const P = "ab-tutup-dasar";
  await semai(P, { slot: { A_pu: { fasilitator: [fasilitator.uid] } } });
  const sebelum = Date.now();
  const r = await presensi(fasilitator, "tutup", P);
  const sesudah = Date.now();
  assert.deepEqual(r, { ditutup: true });
  keluaranSah("kelolaPresensi", r, "tutup");
  const p = await baca.pertemuan(P);
  assert.equal(p.absenDibuka, false);
  assert.ok(ms(p.absenSampai) >= sebelum - 1000 && ms(p.absenSampai) <= sesudah + 1000, "absenSampai = sekarang");
  assert.equal(p.diperbaruiOleh, fasilitator.uid);
  assert.equal(p.bukaKe, 1, "bukaKe tidak berubah");
  assert.deepEqual(S.periksaBentukDokumen("pertemuan", p, "A_pu_1"), []);
  const diperbarui = ms(p.diperbarui);
  await tidur(20);
  assert.deepEqual(await presensi(fasilitator, "tutup", P), { ditutup: true });
  assert.deepEqual(await presensi(admin, "tutup", P), { ditutup: true });
  assert.equal(ms((await baca.pertemuan(P)).diperbarui), diperbarui, "menutup yang sudah tertutup tidak menulis");
});

test("tutup: absen yang ditutup menolak peserta (absenTutup) dan kodeAbsen; dibuka lagi berjalan normal", async () => {
  const P = "ab-tutup-efek";
  const peserta = await akunKe(1);
  await semai(P, { slot: { A_pu: { fasilitator: [fasilitator.uid] } }, anggota: [{ uid: peserta.uid }] });
  await presensi(fasilitator, "tutup", P);
  harusGalat(await galatDari(absen(peserta, P, { token: (await kode()).token })), {
    code: "failed-precondition",
    pesan: "Absen belum dibuka atau sudah ditutup.",
    alasan: "absenTutup",
    ket: "absen sesudah tutup",
  });
  harusGalat(await galatDari(kodeAbsen(fasilitator, P)), {
    code: "failed-precondition",
    pesan: "Absen belum dibuka atau sudah ditutup.",
    alasan: "absenTutup",
    ket: "kodeAbsen sesudah tutup",
  });
  const buka = await presensi(fasilitator, "buka", P);
  assert.equal(buka.bukaKe, 2, "dibuka lagi: pembukaan baru");
  const k = await baca.rahasia(P);
  const token = KJ.turunkanKode(k.kunci, "A_pu_1", 2, KJ.nomorJendela(Date.now(), k.periodeDetik)).token;
  assert.equal((await absen(peserta, P, { token })).status, "berhasil");
});

test("tutup: tetap bisa menutup absen yang terlanjur terbuka pada pertemuan tanpa jadwal; absen yang kedaluwarsa dibersihkan", async () => {
  const P = "ab-tutup-khusus";
  await semai(P, {
    pertemuan: { A_pu_1: terbuka({ mulai: null, selesai: null }), A_pu_2: terbuka({ absenSampai: ts(Date.now() - 5000) }) },
    rahasia: {},
    slot: { A_pu: { fasilitator: [fasilitator.uid] } },
  });
  assert.deepEqual(await presensi(fasilitator, "tutup", P, {}, "A_pu_1"), { ditutup: true });
  assert.equal((await baca.pertemuan(P, "A_pu_1")).absenDibuka, false);
  const sampaiLama = ms((await baca.pertemuan(P, "A_pu_2")).absenSampai);
  assert.deepEqual(await presensi(fasilitator, "tutup", P, {}, "A_pu_2"), { ditutup: true });
  const p2 = await baca.pertemuan(P, "A_pu_2");
  assert.equal(p2.absenDibuka, false);
  assert.equal(ms(p2.absenSampai), sampaiLama, "absenSampai yang sudah lewat tidak dimajukan");
});

test("tutup: non-staf ditolak, belum verifikasi dan tamu ditolak, program selesai ditolak, id tidak sah ditolak", async () => {
  const P = "ab-tutup-aktor";
  const peserta = await akunKe(1);
  await semai(P, {
    slot: { A_pu: { fasilitator: [fasilitator.uid], tentor: [tentor.uid] }, A_pk: { fasilitator: [fasilitatorLain.uid] } },
    anggota: [{ uid: peserta.uid }, { uid: tentor.uid, peran: "tentor" }],
  });
  for (const [nama, akun] of [["peserta", peserta], ["orang biasa", biasa], ["tentor", tentor], ["fasilitator lain", fasilitatorLain]]) {
    harusGalat(await galatDari(presensi(akun, "tutup", P)), { code: "permission-denied", pesan: "Hanya fasilitator kelas ini yang bisa menutup absen.", ket: nama });
  }
  assert.equal((await galatDari(presensi(belumVerifikasi, "tutup", P)))?.code, "failed-precondition");
  assert.equal((await galatDari(presensi(tamu, "tutup", P)))?.code, "unauthenticated");
  assert.equal((await baca.pertemuan(P)).absenDibuka, true, "tidak ada yang tertutup");
  assert.equal((await galatDari(presensi(fasilitator, "tutup", P, {}, "x")))?.code, "invalid-argument");
  assert.equal((await galatDari(fasilitator.panggil("kelolaPresensi", { aksi: "tutup", programId: P, pertemuanId: "A_pu_1", rotasi: true })))?.code, "invalid-argument");
  const PS = "ab-tutup-selesai";
  await semai(PS, { program: { status: "selesai" }, slot: { A_pu: { fasilitator: [fasilitator.uid] } } });
  harusGalat(await galatDari(presensi(fasilitator, "tutup", PS)), { code: "failed-precondition", pesan: "Program ini sudah tidak aktif.", alasan: "programTidakAktif", ket: "selesai" });
  assert.equal((await baca.pertemuan(PS)).absenDibuka, true, "program beku tidak diubah");
});

// ---------------------------------------------------------------------------------------------
// kodeAbsen
// ---------------------------------------------------------------------------------------------

test("kodeAbsen: setelah buka mengembalikan enam jendela yang konsisten dengan turunkanKode dari rahasia yang dibaca", async () => {
  const P = "ab-kode-dasar";
  await semai(P, { pertemuan: { A_pu_1: {} }, rahasia: {}, slot: { A_pu: { fasilitator: [fasilitator.uid] } } });
  const buka = await presensi(fasilitator, "buka", P);
  const sebelum = Date.now();
  const r = await kodeAbsen(fasilitator, P);
  const sesudah = Date.now();
  keluaranSah("kodeAbsen", r);
  assert.deepEqual(Object.keys(r).sort(), ["absenSampaiMs", "bukaKe", "daftar", "periodeDetik", "sekarangMs"]);
  assert.ok(r.sekarangMs >= sebelum - 50 && r.sekarangMs <= sesudah + 50, "jam server");
  assert.equal(r.periodeDetik, 60);
  assert.equal(r.bukaKe, 1);
  assert.equal(r.absenSampaiMs, buka.absenSampaiMs);
  assert.equal(r.daftar.length, 6);
  const k = await baca.rahasia(P);
  const w0 = KJ.nomorJendela(r.sekarangMs, r.periodeDetik);
  r.daftar.forEach((d, i) => {
    assert.deepEqual(Object.keys(d).sort(), ["berlakuSampaiMs", "kode", "mulaiMs", "token"]);
    const turunan = KJ.turunkanKode(k.kunci, "A_pu_1", 1, w0 + i);
    assert.equal(d.token, turunan.token, `token ${i}`);
    assert.equal(d.kode, turunan.kode, `kode ${i}`);
    assert.equal(d.mulaiMs, (w0 + i) * 60_000);
    assert.equal(d.berlakuSampaiMs, (w0 + i + 2) * 60_000);
  });
  assert.equal(JSON.stringify(r).includes(k.kunci), false, "rahasia tidak pernah keluar");
});

test("kodeAbsen: tanpa penulisan, deterministik dalam jendela yang sama; admin boleh; periode snapshot dipakai", async () => {
  const P = "ab-kode-snapshot";
  await semai(P, {
    pertemuan: { A_pu_1: terbuka() },
    rahasia: { A_pu_1: { periodeDetik: 20 } },
    slot: { A_pu: { fasilitator: [fasilitator.uid] } },
  });
  const p0 = await baca.pertemuan(P);
  const k0 = await baca.rahasia(P);
  const r1 = await kodeAbsen(fasilitator, P);
  const r2 = await kodeAbsen(admin, P);
  assert.equal(r1.periodeDetik, 20, "snapshot dari rahasia (program berkodeDetik 60)");
  assert.equal(r2.periodeDetik, 20);
  assert.equal(r1.daftar[1].mulaiMs - r1.daftar[0].mulaiMs, 20_000);
  if (r1.daftar[0].mulaiMs === r2.daftar[0].mulaiMs) assert.deepEqual(r1.daftar, r2.daftar);
  assert.deepEqual(await baca.pertemuan(P), p0, "pertemuan tidak berubah");
  assert.deepEqual(await baca.rahasia(P), k0, "rahasia tidak berubah");
  assert.deepEqual(await baca.coba(P, fasilitator.uid), undefined);
});

test("kodeAbsen: pembukaan ulang menghasilkan bukaKe dan kode baru", async () => {
  const P = "ab-kode-rotasi";
  await semai(P, { pertemuan: { A_pu_1: {} }, rahasia: {}, slot: { A_pu: { fasilitator: [fasilitator.uid] } } });
  await presensi(fasilitator, "buka", P);
  const a = await kodeAbsen(fasilitator, P);
  await presensi(fasilitator, "buka", P, { rotasi: true });
  const b = await kodeAbsen(fasilitator, P);
  assert.equal(a.bukaKe, 1);
  assert.equal(b.bukaKe, 2);
  assert.notEqual(a.daftar[0].token, b.daftar[0].token);
  assert.notEqual(a.daftar[0].kode, b.daftar[0].kode);
});

test("kodeAbsen: ditolak saat tertutup, kedaluwarsa, belum pernah dibuka, atau rahasia tidak sinkron (failed-precondition absenTutup)", async () => {
  const kasus = {
    tertutup: { pertemuan: { A_pu_1: terbuka({ absenDibuka: false }) }, rahasia: { A_pu_1: {} } },
    kedaluwarsa: { pertemuan: { A_pu_1: terbuka({ absenSampai: ts(Date.now() - 1000) }) }, rahasia: { A_pu_1: {} } },
    belumPernahDibuka: { pertemuan: { A_pu_1: {} }, rahasia: {} },
    rahasiaHilang: { pertemuan: { A_pu_1: terbuka() }, rahasia: {} },
    rahasiaTidakSinkron: { pertemuan: { A_pu_1: terbuka({ bukaKe: 2 }) }, rahasia: { A_pu_1: { bukaKe: 1 } } },
  };
  for (const [nama, data] of Object.entries(kasus)) {
    const P = `ab-kode-tutup-${nama}`;
    await semai(P, { ...data, slot: { A_pu: { fasilitator: [fasilitator.uid] } } });
    for (const akun of [fasilitator, admin]) {
      harusGalat(await galatDari(kodeAbsen(akun, P)), {
        code: "failed-precondition",
        pesan: "Absen belum dibuka atau sudah ditutup.",
        alasan: "absenTutup",
        ket: `${nama} ${akun.nama}`,
      });
    }
  }
});

test("kodeAbsen: non-staf ditolak (peserta, tentor, fasilitator slot lain, orang biasa); belum verifikasi dan tamu ditolak", async () => {
  const P = "ab-kode-aktor";
  const peserta = await akunKe(1);
  await semai(P, {
    slot: { A_pu: { fasilitator: [fasilitator.uid], tentor: [tentor.uid] }, A_pk: { fasilitator: [fasilitatorLain.uid] } },
    anggota: [{ uid: peserta.uid }, { uid: tentor.uid, peran: "tentor" }],
  });
  for (const [nama, akun] of [["peserta", peserta], ["tentor", tentor], ["fasilitator lain", fasilitatorLain], ["orang biasa", biasa]]) {
    const g = await galatDari(kodeAbsen(akun, P));
    assert.equal(g?.code, "permission-denied", nama);
    assert.equal(g.message, "Hanya fasilitator kelas ini yang bisa menampilkan kode absen.", nama);
    assert.equal(JSON.stringify(g).includes(RAHASIA), false);
  }
  assert.equal((await galatDari(kodeAbsen(belumVerifikasi, P)))?.code, "failed-precondition");
  assert.equal((await galatDari(kodeAbsen(tamu, P)))?.code, "unauthenticated");
  assert.equal((await kodeAbsen(fasilitator, P)).bukaKe, 1, "fasilitator slot ini tetap bisa");
});

test("rahasia dan penghitung coba tidak terbaca atau tertulis oleh klien mana pun (aturan Firestore), termasuk admin dan fasilitator slot", async () => {
  const P = "ab-rahasia-tertutup";
  const peserta = await akunKe(1);
  await semai(P, {
    slot: { A_pu: { fasilitator: [fasilitator.uid] } },
    anggota: [{ uid: peserta.uid }],
    coba: [{ uid: peserta.uid, data: { gagalBeruntun: 2, totalTebakan: 2 } }],
  });
  const jalurRahasia = `program/${P}/pertemuan/A_pu_1/rahasia/kunci`;
  const jalurCoba = `program/${P}/pertemuan/A_pu_1/coba/${peserta.uid}`;
  for (const akun of [admin, fasilitator, peserta, biasa]) {
    for (const jalur of [jalurRahasia, jalurCoba]) {
      assert.equal((await galatDari(getDoc(doc(akun.db, jalur))))?.code, "permission-denied", `baca ${jalur} oleh ${akun.nama}`);
      assert.equal((await galatDari(setDoc(doc(akun.db, jalur), { bukaKe: 9 })))?.code, "permission-denied", `tulis ${jalur} oleh ${akun.nama}`);
    }
  }
  assert.equal((await baca.rahasia(P)).kunci, RAHASIA, "rahasia tidak berubah");
  assert.equal((await baca.coba(P, peserta.uid)).totalTebakan, 2);
});

test("kodeAbsen: id tidak sah, kunci asing, program tidak aktif, program atau pertemuan tidak ada", async () => {
  const P = "ab-kode-galat";
  await semai(P, { slot: { A_pu: { fasilitator: [fasilitator.uid] } } });
  for (const data of [
    { programId: "../x", pertemuanId: "A_pu_1" },
    { programId: P, pertemuanId: "A_pu_01" },
    { programId: P, pertemuanId: "x" },
    { programId: P, pertemuanId: "A_pu_1", sekarang: 5 },
    { programId: P, pertemuanId: null },
    {},
  ]) {
    assert.equal((await galatDari(fasilitator.panggil("kodeAbsen", data)))?.code, "invalid-argument", JSON.stringify(data));
  }
  // Tanpa `pertemuanId` = jalur seminar (A-112): admin saja, dan program bimbel bukan seminar.
  harusGalat(await galatDari(fasilitator.panggil("kodeAbsen", { programId: P })), { code: "permission-denied", pesan: "Hanya admin yang boleh melakukan ini.", ket: "seminar oleh fasilitator" });
  harusGalat(await galatDari(admin.panggil("kodeAbsen", { programId: P })), { code: "failed-precondition", pesan: "Fitur ini hanya untuk program seminar.", ket: "seminar pada bimbel" });
  const PS = "ab-kode-selesai";
  await semai(PS, { program: { status: "selesai" }, slot: { A_pu: { fasilitator: [fasilitator.uid] } } });
  harusGalat(await galatDari(kodeAbsen(fasilitator, PS)), { code: "failed-precondition", pesan: "Program ini sudah tidak aktif.", alasan: "programTidakAktif", ket: "selesai" });
  const g1 = await galatDari(kodeAbsen(admin, "ab-kode-tidak-ada"));
  assert.equal(g1?.code, "not-found");
  const PT = "ab-kode-tanpa-pertemuan";
  await semai(PT, { pertemuan: {}, rahasia: {}, slot: { A_pu: { fasilitator: [fasilitator.uid] } } });
  const g2 = await galatDari(kodeAbsen(fasilitator, PT));
  assert.equal(g2?.code, "not-found");
  assert.equal(g2.message, "Pertemuan tidak ditemukan.");
});

// ---------------------------------------------------------------------------------------------
// absen: jalur sukses
// ---------------------------------------------------------------------------------------------

test("absen dengan token: berhasil, dokumen absen dan skor tepat, keluaran sesuai skema, tanpa catatan coba", async () => {
  const P = "ab-sukses-token";
  const peserta = await akunKe(1);
  await semai(P, { anggota: [{ uid: peserta.uid, nama: "Siti Aminah", kelas: "A" }] });
  const sebelum = Date.now();
  const r = await absen(peserta, P, { token: (await kode()).token });
  const sesudah = Date.now();
  keluaranSah("absen", r);
  assert.equal(r.status, "berhasil");
  assert.equal(r.poin, 10);
  assert.equal(r.lintas, false);
  assert.equal(r.totalPoin, 10);
  assert.equal(r.peringkat, 1);
  assert.ok(r.sekarangMs >= sebelum - 50 && r.sekarangMs <= sesudah + 50, "jam server");
  assert.ok(r.waktuMs >= sebelum - 50 && r.waktuMs <= sesudah + 50);

  const a = await baca.absen(P, peserta.uid);
  assert.deepEqual(S.periksaBentukDokumen("absen", a, `A_pu_1_${peserta.uid}`), []);
  const { waktu, ...tanpaWaktu } = a;
  assert.deepEqual(tanpaWaktu, {
    uid: peserta.uid,
    programId: P,
    pertemuanId: "A_pu_1",
    mapel: "pu",
    fase: 1,
    kelasAsal: "A",
    kelasPertemuan: "A",
    lintasKelas: false,
    poinDasar: 10,
    poinBonus: 0,
  });
  assert.ok(ms(waktu) >= sebelum - 2000 && ms(waktu) <= sesudah + 2000, "waktu memakai stempel server");

  const s = await baca.skor(P, peserta.uid);
  assert.deepEqual(S.periksaBentukDokumen("skor", s, peserta.uid), []);
  const { diperbarui, ...skorTanpaStempel } = s;
  assert.deepEqual(skorTanpaStempel, { uid: peserta.uid, nama: "Siti A.", kelas: "A", poin: 10, hadir: 1, lintas: 0, bonus: 0, abstrak: 0, hadiah: 0, koreksi: 0 });
  assert.ok(diperbarui);
  assert.equal(await baca.coba(P, peserta.uid), undefined, "tanpa tebakan, tanpa dokumen coba");
});

test("absen dengan kode 6 digit, juga dengan spasi, strip, dan spasi di tepi", async () => {
  const P = "ab-sukses-kode";
  const bentuk = [(k) => k, (k) => `${k.slice(0, 3)} ${k.slice(3)}`, (k) => `${k.slice(0, 3)}-${k.slice(3)}`, (k) => ` ${k.slice(0, 2)} ${k.slice(2, 4)} - ${k.slice(4)} `];
  for (let i = 0; i < bentuk.length; i++) {
    const peserta = await akunKe(i + 1);
    const PP = `${P}-${i}`;
    await semai(PP, { anggota: [{ uid: peserta.uid }] });
    const r = await absen(peserta, PP, { kode: bentuk[i]((await kode()).kode) });
    assert.equal(r.status, "berhasil", `bentuk ${i}`);
    assert.equal(r.totalPoin, 10);
    assert.equal(await baca.coba(PP, peserta.uid), undefined);
  }
});

test("jendela kode: w dan w-1 diterima, w-2 dan w+1 ditolak (token tanpa hitungan, kode 6 digit dihitung)", async () => {
  await amanJendela();
  const kasus = [
    ["w", 0, true],
    ["w-1", -1, true],
    ["w-2", -2, false],
    ["w+1", 1, false],
  ];
  for (const jenis of ["token", "kode"]) {
    for (let i = 0; i < kasus.length; i++) {
      const [nama, selisih, diterima] = kasus[i];
      const peserta = await akunKe(i + 1);
      const P = `ab-jendela-${jenis}-${i}`;
      await semai(P, { anggota: [{ uid: peserta.uid }] });
      const nilai = (await kode(selisih))[jenis];
      const janji = absen(peserta, P, { [jenis]: nilai });
      if (diterima) {
        assert.equal((await janji).status, "berhasil", `${jenis} ${nama}`);
        assert.equal(await baca.coba(P, peserta.uid), undefined);
      } else {
        harusGalat(await galatDari(janji), { code: "failed-precondition", pesan: "Kode tidak valid atau sudah kedaluwarsa.", alasan: "kodeTidakValid", ket: `${jenis} ${nama}` });
        assert.equal(await baca.absen(P, peserta.uid), undefined, `${jenis} ${nama}: tanpa absen`);
        const c = await baca.coba(P, peserta.uid);
        if (jenis === "token") assert.equal(c, undefined, "token salah tidak dihitung");
        else assert.equal(c.totalTebakan, 1, "kode 6 digit salah dihitung");
      }
    }
  }
});

test("token untuk pertemuan lain, pembukaan lain, atau rahasia lain ditolak tanpa menghitung dan tanpa menulis", async () => {
  const P = "ab-token-lain";
  const peserta = await akunKe(1);
  await semai(P, { anggota: [{ uid: peserta.uid }] });
  const lain = [
    ["pertemuan lain (kelas)", (await kode(0, { pertemuanId: "B_pu_1" })).token],
    ["pertemuan lain (fase)", (await kode(0, { pertemuanId: "A_pu_2" })).token],
    ["pembukaan lain", (await kode(0, { bukaKe: 2 })).token],
    ["rahasia lain", (await kode(0, { rahasiaHex: "ab".repeat(32) })).token],
    ["tebakan acak", "AAAAAAAAAAAAAAAA"],
  ];
  for (const [nama, token] of lain) {
    harusGalat(await galatDari(absen(peserta, P, { token })), { code: "failed-precondition", pesan: "Kode tidak valid atau sudah kedaluwarsa.", alasan: "kodeTidakValid", ket: nama });
  }
  assert.equal(await baca.coba(P, peserta.uid), undefined, "token salah tidak dihitung");
  assert.equal(await baca.absen(P, peserta.uid), undefined);
  assert.equal(await baca.skor(P, peserta.uid), undefined);
});

test("bentuk masukan salah: invalid-argument tanpa menghitung (dua-duanya, kosong, panjang salah, bukan teks, id salah)", async () => {
  const P = "ab-bentuk";
  const peserta = await akunKe(1);
  await semai(P, { anggota: [{ uid: peserta.uid }] });
  const k = await kode();
  const bentukSalah = [
    { token: k.token, kode: k.kode },
    {},
    { token: null, kode: null },
    { token: "" },
    { kode: "" },
    { token: k.token.slice(0, 15) },
    { token: `${k.token}A` },
    { token: "!".repeat(16) },
    { token: "spasi di tengah1" },
    { kode: "12345" },
    { kode: "1234567" },
    { kode: "12345a" },
    { kode: "12 34" },
    { kode: 123456 },
    { token: 1234567890123456 },
    { token: ["a"] },
    { kode: { a: 1 } },
  ];
  for (const data of bentukSalah) {
    const g = await galatDari(absen(peserta, P, data));
    assert.equal(g?.code, "invalid-argument", JSON.stringify(data));
    assert.equal(g.message, "Kirim tepat satu token (16 karakter) atau kode (6 digit).", JSON.stringify(data));
    assert.equal(g.details, undefined);
  }
  for (const data of [
    { programId: "../x", pertemuanId: "A_pu_1", token: k.token },
    { programId: P, pertemuanId: "A_pu_01", token: k.token },
    { programId: P, pertemuanId: "A", token: k.token },
    { programId: P, pertemuanId: null, token: k.token },
    { pertemuanId: "A_pu_1", token: k.token },
    { programId: 5, pertemuanId: "A_pu_1", token: k.token },
  ]) {
    const g = await galatDari(peserta.panggil("absen", data));
    assert.equal(g?.code, "invalid-argument", JSON.stringify(data));
  }
  // Tanpa `pertemuanId` = jalur seminar (A-112): program bimbel bukan seminar aktif.
  harusGalat(await galatDari(peserta.panggil("absen", { programId: P, token: k.token })), {
    code: "failed-precondition",
    pesan: "Program ini sudah tidak aktif.",
    alasan: "programTidakAktif",
    ket: "seminar pada bimbel",
  });
  assert.equal(await baca.coba(P, peserta.uid), undefined, "bentuk salah tidak dihitung");
  assert.equal(await baca.absen(P, peserta.uid), undefined);
});

test("sudahAbsen: absen kedua mengembalikan data yang ada tanpa menggandakan poin; dokumen absen tidak berubah", async () => {
  const P = "ab-sudah";
  const peserta = await akunKe(1);
  await semai(P, { anggota: [{ uid: peserta.uid }] });
  const r1 = await absen(peserta, P, { token: (await kode()).token });
  const a1 = await baca.absen(P, peserta.uid);
  const s1 = await baca.skor(P, peserta.uid);
  await tidur(30);
  const r2 = await absen(peserta, P, { kode: (await kode()).kode });
  keluaranSah("absen", r2);
  assert.equal(r2.status, "sudahAbsen");
  assert.equal(r2.poin, 10);
  assert.equal(r2.totalPoin, 10);
  assert.equal(r2.lintas, false);
  assert.equal(r2.peringkat, 1);
  assert.ok(Math.abs(r2.waktuMs - r1.waktuMs) < 3000, "waktu absen pertama");
  assert.equal(r2.waktuMs, ms(a1.waktu), "waktuMs dari dokumen yang ada");
  assert.ok(r2.sekarangMs >= r1.sekarangMs);
  assert.deepEqual(await baca.absen(P, peserta.uid), a1, "dokumen absen tidak berubah");
  assert.deepEqual(await baca.skor(P, peserta.uid), s1, "skor tidak berubah");
  assert.equal((await baca.absenSemua(P)).length, 1);
  // pesan kedua dengan bonus yang sudah diberikan fasilitator: poin = dasar + bonus, totalPoin dari skor
  await tulis([
    [`program/${P}/absen/A_pu_1_${peserta.uid}`, { ...a1, poinBonus: 3 }],
    [`program/${P}/skor/${peserta.uid}`, { ...s1, poin: 13, bonus: 3 }],
  ]);
  const r3 = await absen(peserta, P, { token: (await kode()).token });
  assert.equal(r3.status, "sudahAbsen");
  assert.equal(r3.poin, 13);
  assert.equal(r3.totalPoin, 13);
});

const dokAbstrak = (uid, pertemuanId, status, nilai) => ({
  uid,
  pertemuanId,
  teks: "Ringkasan pertemuan dengan kata-kata sendiri. ".repeat(4),
  tautan: "",
  status,
  catatan: "",
  poin: nilai,
  dibuat: ts(Date.now() - HARI),
  ditinjauOlehUid: null,
  ditinjauPada: null,
});

test("abstrak sudah diterima (A-108): absen dengan token maupun kode ditolak abstrakDiterima, tanpa absen, tanpa poin hadir, dan tanpa menghitung tebakan salah", async () => {
  const P = "ab-abstrak-diterima";
  const peserta = await akunKe(1);
  const PESAN = "Abstrakmu untuk pertemuan ini sudah diterima, jadi kamu tidak perlu absen.";
  await semai(P, { anggota: [{ uid: peserta.uid }], skor: [{ uid: peserta.uid, abstrak: 5, poin: 5 }] });
  await tulis([[`program/${P}/abstrak/A_pu_1_${peserta.uid}`, dokAbstrak(peserta.uid, "A_pu_1", "diterima", 5)]]);
  const k = await kode();
  const salah = await kodeSalah();
  const bentuk = [
    ["token benar", { token: k.token }],
    ["kode benar", { kode: k.kode }],
    ["kode salah", { kode: salah }],
    ["token salah", { token: "AAAAAAAAAAAAAAAA" }],
  ];
  // Kode salah dikirim berkali-kali: bila ikut dihitung, tebakan kelima akan mengunci dan jawabannya berubah menjadi terkunci.
  for (const [nama, data] of [...bentuk, ...Array.from({ length: 6 }, () => bentuk[2])]) {
    harusGalat(await galatDari(absen(peserta, P, data)), { code: "failed-precondition", pesan: PESAN, alasan: "abstrakDiterima", ket: nama });
  }
  assert.equal(await baca.absen(P, peserta.uid), undefined, "tanpa dokumen absen");
  assert.equal(await baca.coba(P, peserta.uid), undefined, "tebakan salah tidak dihitung");
  const s = await baca.skor(P, peserta.uid);
  assert.deepEqual([s.poin, s.hadir, s.abstrak], [5, 0, 5], "skor tetap 5: satu pertemuan, satu jenis poin");

  // Penghitung yang sudah terisi (bahkan terkunci) tidak berubah dan tidak mengubah jawabannya.
  const terkunci = { totalTebakan: 5, jumlahKunci: 1, gagalBeruntun: 0, sampai: ts(Date.now() + 4 * MENIT) };
  await tulis([[`program/${P}/pertemuan/A_pu_1/coba/${peserta.uid}`, dokCoba(peserta.uid, terkunci)]]);
  for (const [nama, data] of bentuk) {
    harusGalat(await galatDari(absen(peserta, P, data)), { code: "failed-precondition", pesan: PESAN, alasan: "abstrakDiterima", ket: `terkunci, ${nama}` });
  }
  const c = await baca.coba(P, peserta.uid);
  assert.deepEqual([c.totalTebakan, c.jumlahKunci, c.gagalBeruntun], [5, 1, 0]);
  assert.equal(await baca.absen(P, peserta.uid), undefined);
});

test("abstrak diajukan, ditolak, atau diterima untuk pertemuan lain tidak menghalangi absen; abstrak ditolak sesudah diterima membuka absen lagi", async () => {
  const P = "ab-abstrak-lain";
  const [ajukan, tolak, lain, balik] = [await akunKe(1), await akunKe(2), await akunKe(3), await akunKe(4)];
  await semai(P, {
    pertemuan: { A_pu_1: terbuka(), A_pu_2: {} },
    slot: { A_pu: { fasilitator: [fasilitator.uid] } },
    anggota: [ajukan, tolak, lain, balik].map((a) => ({ uid: a.uid })),
    skor: [{ uid: lain.uid, abstrak: 5, poin: 5 }],
  });
  await tulis([
    [`program/${P}/abstrak/A_pu_1_${ajukan.uid}`, dokAbstrak(ajukan.uid, "A_pu_1", "diajukan", 0)],
    [`program/${P}/abstrak/A_pu_1_${tolak.uid}`, dokAbstrak(tolak.uid, "A_pu_1", "ditolak", 0)],
    [`program/${P}/abstrak/A_pu_2_${lain.uid}`, dokAbstrak(lain.uid, "A_pu_2", "diterima", 5)],
    [`program/${P}/abstrak/A_pu_1_${balik.uid}`, dokAbstrak(balik.uid, "A_pu_1", "diajukan", 0)],
  ]);
  const k = await kode();
  assert.equal((await absen(ajukan, P, { token: k.token })).status, "berhasil");
  assert.equal((await absen(tolak, P, { kode: k.kode })).status, "berhasil");
  const rLain = await absen(lain, P, { token: k.token });
  assert.equal(rLain.status, "berhasil");
  assert.equal(rLain.totalPoin, 15, "abstrak pertemuan lain (5) + hadir pertemuan ini (10)");
  // Kode salah pada abstrak yang bukan diterima tetap dihitung seperti biasa.
  harusGalat(await galatDari(absen(balik, P, { kode: await kodeSalah() })), {
    code: "failed-precondition",
    pesan: "Kode tidak valid atau sudah kedaluwarsa.",
    alasan: "kodeTidakValid",
    ket: "diajukan, kode salah",
  });
  assert.equal((await baca.coba(P, balik.uid)).totalTebakan, 1);

  // Lewat callable asli: fasilitator menerima abstrak (absen tertolak), lalu menolaknya (absen boleh, poin abstrak dicabut).
  const tinjau = (status) => fasilitator.panggil("kelolaAbstrak", { aksi: "tinjau", programId: P, pertemuanId: "A_pu_1", uid: balik.uid, status });
  assert.deepEqual(await tinjau("diterima"), { poin: 5 });
  assert.equal((await galatDari(absen(balik, P, { token: (await kode()).token })))?.details?.alasan, "abstrakDiterima");
  assert.deepEqual(await tinjau("ditolak"), { poin: 0 });
  const r = await absen(balik, P, { token: (await kode()).token });
  assert.equal(r.status, "berhasil");
  assert.equal(r.totalPoin, 10, "10, bukan 15");
  const s = await baca.skor(P, balik.uid);
  assert.deepEqual([s.poin, s.hadir, s.abstrak], [10, 1, 0]);
});

test("data lama (absen DAN abstrak diterima untuk pertemuan yang sama) dibiarkan: absen ulang tetap sudahAbsen tanpa mengubah skor", async () => {
  const P = "ab-abstrak-data-lama";
  const peserta = await akunKe(1);
  await semai(P, { anggota: [{ uid: peserta.uid }] });
  const k = await kode();
  assert.equal((await absen(peserta, P, { token: k.token })).status, "berhasil");
  await tulis([
    [`program/${P}/abstrak/A_pu_1_${peserta.uid}`, dokAbstrak(peserta.uid, "A_pu_1", "diterima", 5)],
    [`program/${P}/skor/${peserta.uid}`, dokSkor(peserta.uid, { poin: 15, hadir: 1, abstrak: 5 })],
  ]);
  const r = await absen(peserta, P, { kode: k.kode });
  assert.equal(r.status, "sudahAbsen");
  assert.equal(r.totalPoin, 15);
  assert.equal((await baca.absenSemua(P)).length, 1);
});

test("lintas kelas: kelasAsal dari keanggotaan, poinDasar memuat poin.lintasKelas, skor.lintas naik", async () => {
  const P = "ab-lintas";
  const [satu, dua] = [await akunKe(1), await akunKe(2)];
  const poin = { ...dokProgram().poin, lintasKelas: 5 };
  await semai(P, { program: { poin }, anggota: [{ uid: satu.uid, kelas: "B" }, { uid: dua.uid, kelas: "A" }] });
  const lintas = await absen(satu, P, { token: (await kode()).token });
  assert.equal(lintas.status, "berhasil");
  assert.equal(lintas.lintas, true);
  assert.equal(lintas.poin, 15);
  assert.equal(lintas.totalPoin, 15);
  const a = await baca.absen(P, satu.uid);
  assert.equal(a.kelasAsal, "B");
  assert.equal(a.kelasPertemuan, "A");
  assert.equal(a.lintasKelas, true);
  assert.equal(a.poinDasar, 15);
  assert.deepEqual(S.periksaBentukDokumen("absen", a, `A_pu_1_${satu.uid}`), []);
  const s = await baca.skor(P, satu.uid);
  assert.equal(s.kelas, "B");
  assert.equal(s.lintas, 1);
  assert.equal(s.hadir, 1);
  assert.equal(s.poin, 15);

  const sama = await absen(dua, P, { token: (await kode()).token });
  assert.equal(sama.lintas, false);
  assert.equal(sama.poin, 10, "kelas sendiri tanpa tambahan");
  assert.equal((await baca.absen(P, dua.uid)).lintasKelas, false);
  assert.equal((await baca.skor(P, dua.uid)).lintas, 0);
});

test("lintasKelas bawaan 0: lintas tetap tercatat tetapi poin sama dengan kelas sendiri", async () => {
  const P = "ab-lintas-nol";
  const peserta = await akunKe(1);
  await semai(P, { anggota: [{ uid: peserta.uid, kelas: "B" }] });
  const r = await absen(peserta, P, { token: (await kode()).token });
  assert.equal(r.lintas, true);
  assert.equal(r.poin, 10);
  assert.equal((await baca.absen(P, peserta.uid)).lintasKelas, true);
});

test("mapel dan fase pada dokumen absen mengikuti id pertemuan; satu peserta di dua pertemuan: hadir 2, poin 20", async () => {
  const P = "ab-dua-pertemuan";
  const peserta = await akunKe(1);
  await semai(P, {
    pertemuan: { A_pu_1: terbuka(), A_pk_2: terbuka() },
    rahasia: { A_pu_1: {}, A_pk_2: {} },
    anggota: [{ uid: peserta.uid }],
  });
  const r1 = await absen(peserta, P, { token: (await kode(0, { pertemuanId: "A_pu_1" })).token }, "A_pu_1");
  const r2 = await absen(peserta, P, { token: (await kode(0, { pertemuanId: "A_pk_2" })).token }, "A_pk_2");
  assert.equal(r1.totalPoin, 10);
  assert.equal(r2.totalPoin, 20);
  const a2 = await baca.absen(P, peserta.uid, "A_pk_2");
  assert.equal(a2.mapel, "pk");
  assert.equal(a2.fase, 2);
  assert.deepEqual(S.periksaBentukDokumen("absen", a2, `A_pk_2_${peserta.uid}`), []);
  const s = await baca.skor(P, peserta.uid);
  assert.equal(s.hadir, 2);
  assert.equal(s.poin, 20);
  const ulang = await absen(peserta, P, { token: (await kode(0, { pertemuanId: "A_pu_1" })).token }, "A_pu_1");
  assert.equal(ulang.status, "sudahAbsen");
  assert.equal((await baca.skor(P, peserta.uid)).hadir, 2);
});

test("skor yang sudah ada: poin, hadir, dan lintas naik; bonus, abstrak, koreksi dipertahankan; nama tidak disegarkan", async () => {
  const P = "ab-skor-ada";
  const peserta = await akunKe(1);
  await semai(P, {
    program: { tampilNama: "lengkap" },
    anggota: [{ uid: peserta.uid, nama: "Siti Aminah" }],
    skor: [{ uid: peserta.uid, nama: "Siti A.", kelas: "A", poin: 25, hadir: 2, lintas: 1, bonus: 3, abstrak: 5, koreksi: 2 }],
  });
  const r = await absen(peserta, P, { token: (await kode()).token });
  assert.equal(r.totalPoin, 35);
  const { diperbarui, ...s } = await baca.skor(P, peserta.uid);
  assert.ok(diperbarui);
  assert.deepEqual(s, { uid: peserta.uid, nama: "Siti A.", kelas: "A", poin: 35, hadir: 3, lintas: 1, bonus: 3, abstrak: 5, koreksi: 2 });
});

test("nama tampil di skor mengikuti tampilNama program: singkat, lengkap, tiga kata", async () => {
  const kasus = [
    ["singkat", "Siti Aminah", "singkat", "Siti A."],
    ["lengkap", "Siti Aminah", "lengkap", "Siti Aminah"],
    ["tiga", "Muhammad Rizky Pratama", "singkat", "Muhammad R."],
    ["satu", "Rani", "singkat", "Rani"],
  ];
  for (let i = 0; i < kasus.length; i++) {
    const [kode_, nama, mode, harapan] = kasus[i];
    const peserta = await akunKe(i + 1);
    const P = `ab-nama-${kode_}`;
    await semai(P, { program: { tampilNama: mode }, anggota: [{ uid: peserta.uid, nama }] });
    await absen(peserta, P, { token: (await kode()).token });
    assert.equal((await baca.skor(P, peserta.uid)).nama, harapan, nama);
  }
});

test("peringkat = 1 + jumlah skor dengan poin lebih besar; poin sama berarti seri", async () => {
  const P = "ab-peringkat";
  const [satu, dua, tiga] = [await akunKe(1), await akunKe(2), await akunKe(3)];
  await semai(P, {
    anggota: [{ uid: satu.uid }, { uid: dua.uid }, { uid: tiga.uid }],
    skor: [
      { uid: "lain1", poin: 30 },
      { uid: "lain2", poin: 20 },
      { uid: "lain3", poin: 20 },
      { uid: "lain4", poin: 10 },
      { uid: dua.uid, nama: "Siti A.", poin: 20, hadir: 2 },
      { uid: tiga.uid, nama: "Siti A.", poin: 45, hadir: 5 },
    ],
  });
  const r1 = await absen(satu, P, { token: (await kode()).token });
  assert.equal(r1.totalPoin, 10);
  assert.equal(r1.peringkat, 6, "lima skor lebih besar (30, 20, 20, 20 milik dua, 45); lain4 yang 10 seri, bukan lebih besar");
  const r2 = await absen(dua, P, { token: (await kode()).token });
  assert.equal(r2.totalPoin, 30);
  assert.equal(r2.peringkat, 2, "hanya 45 yang lebih besar; lain1 yang 30 seri");
  const r3 = await absen(tiga, P, { token: (await kode()).token });
  assert.equal(r3.totalPoin, 55);
  assert.equal(r3.peringkat, 1);
});

test("payload jam klien diabaikan: kunci asing tidak mengubah apa pun, jam respons adalah jam server", async () => {
  const P = "ab-jam-klien";
  const peserta = await akunKe(1);
  await semai(P, { anggota: [{ uid: peserta.uid }] });
  const sebelum = Date.now();
  const r = await absen(peserta, P, { token: (await kode()).token, sekarang: 0, waktuMs: 1, sekarangMs: 2 });
  assert.equal(r.status, "berhasil");
  assert.ok(r.sekarangMs >= sebelum - 50 && Math.abs(r.sekarangMs - Date.now()) < 60_000);
  assert.ok(ms((await baca.absen(P, peserta.uid)).waktu) >= sebelum - 2000, "waktu absen dari server");
});

// ---------------------------------------------------------------------------------------------
// absen: admin di program uji
// ---------------------------------------------------------------------------------------------

test("admin di program uji: berhasil, tetap mendapat poin dan skor, ditandai uji, tidak lintas, nama dari profil", async () => {
  const P = "ab-admin-uji";
  await hapusAnggota(admin.uid);
  await semai(P, { program: { uji: true }, pertemuan: { B_pu_1: terbuka() }, rahasia: { B_pu_1: {} } });
  const r = await absen(admin, P, { token: (await kode(0, { pertemuanId: "B_pu_1" })).token }, "B_pu_1");
  keluaranSah("absen", r);
  assert.equal(r.status, "berhasil");
  assert.equal(r.poin, 10);
  assert.equal(r.lintas, false);
  assert.equal(r.totalPoin, 10);
  const a = await baca.absen(P, admin.uid, "B_pu_1");
  assert.equal(a.kelasAsal, "B", "kelasAsal = kelas pertemuan");
  assert.equal(a.kelasPertemuan, "B");
  assert.equal(a.lintasKelas, false);
  assert.equal(a.uji, true);
  assert.equal(a.poinDasar, 10);
  assert.deepEqual(S.periksaBentukDokumen("absen", a, `B_pu_1_${admin.uid}`), []);
  const s = await baca.skor(P, admin.uid);
  assert.equal(s.nama, "Adik P.", "nama tampil dari profil (Adik Pejuang)");
  assert.equal(s.kelas, "B");
  assert.equal(s.poin, 10);
  assert.equal(s.hadir, 1);
  assert.equal(s.uji, true);
  assert.deepEqual(S.periksaBentukDokumen("skor", s, admin.uid), []);
  assert.equal((await absen(admin, P, { token: (await kode(0, { pertemuanId: "B_pu_1" })).token }, "B_pu_1")).status, "sudahAbsen");
});

test("admin di program uji: Hapus hadir mengembalikan hitungan hadir dan poinnya, dan absen berikutnya dihitung satu kali (A-217)", async () => {
  const P = "ab-admin-uji-hapus";
  await hapusAnggota(admin.uid);
  await semai(P, { program: { uji: true }, pertemuan: { B_pu_1: terbuka() }, rahasia: { B_pu_1: {} } });
  const hadirSekali = { hadir: 1, lintas: 0, bonus: 0, poin: 10 };
  const hitungan = async () => {
    const { hadir, lintas, bonus, poin, uji, nama } = await baca.skor(P, admin.uid);
    assert.deepEqual([uji, nama], [true, "Adik P."], "tetap skor percobaan");
    return { hadir, lintas, bonus, poin };
  };
  const pindai = async () => absen(admin, P, { token: (await kode(0, { pertemuanId: "B_pu_1" })).token }, "B_pu_1");
  const hapus = () => admin.panggil("kelolaPresensi", { aksi: "hapusHadir", programId: P, pertemuanId: "B_pu_1", uid: admin.uid });

  assert.equal((await pindai()).status, "berhasil");
  assert.deepEqual(await hitungan(), hadirSekali);
  assert.deepEqual(await hapus(), { dihapus: true });
  assert.equal(await baca.absen(P, admin.uid, "B_pu_1"), undefined);
  assert.deepEqual(await hitungan(), { hadir: 0, lintas: 0, bonus: 0, poin: 0 });
  assert.deepEqual(await hapus(), { dihapus: false }, "idempoten");

  const lagi = await pindai();
  assert.deepEqual([lagi.status, lagi.totalPoin], ["berhasil", 10]);
  assert.deepEqual(await hitungan(), hadirSekali);

  // Hitungan yang sudah tidak cocok (hadir 0 walau absennya ada) tidak menggagalkan penghapusan dan dibiarkan.
  await alur.seed((db) => updateDoc(doc(db, `program/${P}/skor/${admin.uid}`), { hadir: 0, poin: 0 }));
  assert.deepEqual(await hapus(), { dihapus: true });
  assert.deepEqual(await hitungan(), { hadir: 0, lintas: 0, bonus: 0, poin: 0 });
});

test("admin di program biasa (bukan uji) ditolak seperti orang luar; kode salah tidak dicatat", async () => {
  const P = "ab-admin-biasa";
  await hapusAnggota(admin.uid);
  await semai(P, { program: { uji: false } });
  for (const data of [{ token: (await kode()).token }, { kode: await kodeSalah() }]) {
    harusGalat(await galatDari(absen(admin, P, data)), { code: "permission-denied", pesan: "Hanya peserta program ini yang bisa absen.", alasan: "bukanAnggota", ket: "admin non-uji" });
  }
  assert.equal(await baca.coba(P, admin.uid), undefined);
  assert.equal(await baca.absen(P, admin.uid), undefined);
  assert.equal(await baca.skor(P, admin.uid), undefined);
});

// ---------------------------------------------------------------------------------------------
// absen: galat, alasan, dan urutan
// ---------------------------------------------------------------------------------------------

test("programTidakAktif: program selesai, dihapus, berakhir (tanggal), atau tidak ada", async () => {
  const peserta = await akunKe(1);
  const kasus = [
    ["selesai", { program: { status: "selesai" } }],
    ["dihapus", { program: { status: "dihapus" } }],
    ["berakhir", { program: { berakhir: ts(Date.now() - 1000) } }],
  ];
  for (const [nama, data] of kasus) {
    const P = `ab-tak-aktif-${nama}`;
    await semai(P, { ...data, anggota: [{ uid: peserta.uid }] });
    harusGalat(await galatDari(absen(peserta, P, { token: (await kode()).token })), { code: "failed-precondition", pesan: "Program ini sudah tidak aktif.", alasan: "programTidakAktif", ket: nama });
    assert.equal(await baca.absen(P, peserta.uid), undefined);
  }
  harusGalat(await galatDari(absen(peserta, "ab-tak-aktif-hilang", { token: "AAAAAAAAAAAAAAAA" })), { code: "failed-precondition", pesan: "Program ini sudah tidak aktif.", alasan: "programTidakAktif", ket: "tidak ada" });
});

test("bukanAnggota (menunggu, program lain, tanpa keanggotaan), bukanPeserta (tentor, fasilitator), belumDapatKelas", async () => {
  const [menunggu, programLain, tanpa, tentorAnggota, fasAnggota, tanpaKelas] = [
    await akunKe(1),
    await akunKe(2),
    await akunKe(3),
    await akunKe(4),
    await akunKe(5),
    await akunKe(6),
  ];
  const P = "ab-alasan";
  await hapusAnggota(tanpa.uid);
  await semai(P, {
    anggota: [
      { uid: menunggu.uid, status: "menunggu" },
      { uid: programLain.uid, programId: "program-lain" },
      { uid: tentorAnggota.uid, peran: "tentor" },
      { uid: fasAnggota.uid, peran: "fasilitator" },
      { uid: tanpaKelas.uid, kelas: null },
    ],
  });
  const k = (await kode()).token;
  const anggotaPesan = "Hanya peserta program ini yang bisa absen.";
  harusGalat(await galatDari(absen(menunggu, P, { token: k })), { code: "permission-denied", pesan: anggotaPesan, alasan: "bukanAnggota", ket: "menunggu" });
  harusGalat(await galatDari(absen(programLain, P, { token: k })), { code: "permission-denied", pesan: anggotaPesan, alasan: "bukanAnggota", ket: "program lain" });
  harusGalat(await galatDari(absen(tanpa, P, { token: k })), { code: "permission-denied", pesan: anggotaPesan, alasan: "bukanAnggota", ket: "tanpa keanggotaan" });
  harusGalat(await galatDari(absen(tentorAnggota, P, { token: k })), { code: "permission-denied", pesan: anggotaPesan, alasan: "bukanPeserta", ket: "tentor" });
  harusGalat(await galatDari(absen(fasAnggota, P, { token: k })), { code: "permission-denied", pesan: anggotaPesan, alasan: "bukanPeserta", ket: "fasilitator" });
  harusGalat(await galatDari(absen(tanpaKelas, P, { token: k })), { code: "failed-precondition", pesan: "Kelasmu belum ditentukan panitia.", alasan: "belumDapatKelas", ket: "tanpa kelas" });
  for (const a of [menunggu, programLain, tanpa, tentorAnggota, fasAnggota, tanpaKelas]) {
    assert.equal(await baca.absen(P, a.uid), undefined);
    assert.equal(await baca.coba(P, a.uid), undefined);
  }
});

test("absenTutup: absen tertutup, kedaluwarsa, pertemuan atau rahasia tidak ada, rahasia tidak sinkron", async () => {
  const peserta = await akunKe(1);
  const kasus = {
    tertutup: { pertemuan: { A_pu_1: terbuka({ absenDibuka: false }) }, rahasia: { A_pu_1: {} } },
    kedaluwarsa: { pertemuan: { A_pu_1: terbuka({ absenSampai: ts(Date.now() - 1000) }) }, rahasia: { A_pu_1: {} } },
    belumPernahDibuka: { pertemuan: { A_pu_1: {} }, rahasia: {} },
    pertemuanHilang: { pertemuan: {}, rahasia: {} },
    rahasiaHilang: { pertemuan: { A_pu_1: terbuka() }, rahasia: {} },
    rahasiaTidakSinkron: { pertemuan: { A_pu_1: terbuka({ bukaKe: 2 }) }, rahasia: { A_pu_1: { bukaKe: 1 } } },
  };
  for (const [nama, data] of Object.entries(kasus)) {
    const P = `ab-tutup-${nama}`;
    await semai(P, { ...data, anggota: [{ uid: peserta.uid }] });
    for (const bentuk of [{ token: (await kode()).token }, { kode: await kodeSalah() }]) {
      harusGalat(await galatDari(absen(peserta, P, bentuk)), { code: "failed-precondition", pesan: "Absen belum dibuka atau sudah ditutup.", alasan: "absenTutup", ket: nama });
    }
    assert.equal(await baca.coba(P, peserta.uid), undefined, `${nama}: kode salah pada absen tertutup tidak dihitung`);
    assert.equal(await baca.absen(P, peserta.uid), undefined);
  }
});

test("orang luar tidak mendapat petunjuk: galat bukanAnggota yang sama untuk kode benar maupun salah, juga saat absen tertutup", async () => {
  const luar = await akunKe(1);
  await hapusAnggota(luar.uid);
  const keadaan = [
    ["terbuka", { pertemuan: { A_pu_1: terbuka() }, rahasia: { A_pu_1: {} } }],
    ["tertutup", { pertemuan: { A_pu_1: terbuka({ absenDibuka: false }) }, rahasia: { A_pu_1: {} } }],
    ["tanpa pertemuan", { pertemuan: {}, rahasia: {} }],
  ];
  for (const [nama, data] of keadaan) {
    const P = `ab-luar-${nama.replace(" ", "-")}`;
    await semai(P, data);
    const hasil = [];
    for (const bentuk of [{ token: (await kode()).token }, { token: "AAAAAAAAAAAAAAAA" }, { kode: (await kode()).kode }, { kode: await kodeSalah() }]) {
      hasil.push(await galatDari(absen(luar, P, bentuk)));
    }
    for (const g of hasil) harusGalat(g, { code: "permission-denied", pesan: "Hanya peserta program ini yang bisa absen.", alasan: "bukanAnggota", ket: nama });
    assert.deepEqual(new Set(hasil.map((g) => JSON.stringify(g))).size, 1, `${nama}: galat identik`);
    assert.equal(await baca.coba(P, luar.uid), undefined, `${nama}: tidak ada penghitung untuk orang luar`);
  }
});

test("urutan pemeriksaan: programTidakAktif, lalu pemanggil, lalu absenTutup, lalu kunci, lalu kode", async () => {
  const [luar, anggota] = [await akunKe(1), await akunKe(2)];
  await hapusAnggota(luar.uid);
  const dikunci = { uid: anggota.uid, data: { totalTebakan: 5, jumlahKunci: 1, sampai: ts(Date.now() + 4 * MENIT) } };

  // orang luar di program selesai: programTidakAktif (bukan bukanAnggota)
  await semai("ab-urut-1", { program: { status: "selesai" }, anggota: [{ uid: anggota.uid }] });
  harusGalat(await galatDari(absen(luar, "ab-urut-1", { token: "AAAAAAAAAAAAAAAA" })), { code: "failed-precondition", pesan: "Program ini sudah tidak aktif.", alasan: "programTidakAktif", ket: "luar+selesai" });
  // orang luar saat absen tertutup: bukanAnggota
  await semai("ab-urut-2", { pertemuan: { A_pu_1: terbuka({ absenDibuka: false }) }, anggota: [{ uid: anggota.uid }] });
  harusGalat(await galatDari(absen(luar, "ab-urut-2", { token: "AAAAAAAAAAAAAAAA" })), { code: "permission-denied", pesan: "Hanya peserta program ini yang bisa absen.", alasan: "bukanAnggota", ket: "luar+tertutup" });
  // anggota terkunci tetapi absen tertutup: absenTutup (mendahului kunci)
  await semai("ab-urut-3", { pertemuan: { A_pu_1: terbuka({ absenDibuka: false }) }, anggota: [{ uid: anggota.uid }], coba: [dikunci] });
  harusGalat(await galatDari(absen(anggota, "ab-urut-3", { token: (await kode()).token })), { code: "failed-precondition", pesan: "Absen belum dibuka atau sudah ditutup.", alasan: "absenTutup", ket: "terkunci+tertutup" });
  // anggota terkunci dan absen terbuka: terkunci (mendahului kode), untuk token benar maupun kode benar
  await semai("ab-urut-4", { anggota: [{ uid: anggota.uid }], coba: [dikunci] });
  for (const bentuk of [{ token: (await kode()).token }, { kode: (await kode()).kode }, { token: "AAAAAAAAAAAAAAAA" }, { kode: await kodeSalah() }]) {
    const g = await galatDari(absen(anggota, "ab-urut-4", bentuk));
    assert.equal(g?.code, "resource-exhausted");
    assert.equal(g.details.alasan, "terkunci");
  }
  assert.equal((await baca.coba("ab-urut-4", anggota.uid)).totalTebakan, 5, "yang ditolak karena kunci tidak dihitung");
  assert.equal(await baca.absen("ab-urut-4", anggota.uid), undefined);
});

test("terlaluBanyak: 15 tebakan atau tiga kunci; menetap, mendahului terkunci, berlaku untuk token benar juga", async () => {
  const peserta = await akunKe(1);
  const kasus = [
    ["15 tebakan", { gagalBeruntun: 0, totalTebakan: 15, jumlahKunci: 2, sampai: null }],
    ["tiga kunci, kunci sudah lewat", { gagalBeruntun: 0, totalTebakan: 10, jumlahKunci: 3, sampai: ts(Date.now() - 10 * MENIT) }],
    ["kunci aktif dan batas 15", { gagalBeruntun: 0, totalTebakan: 15, jumlahKunci: 3, sampai: ts(Date.now() + 5 * MENIT) }],
  ];
  for (let i = 0; i < kasus.length; i++) {
    const [nama, data] = kasus[i];
    const P = `ab-terlalu-banyak-${i}`;
    await semai(P, { anggota: [{ uid: peserta.uid }], coba: [{ uid: peserta.uid, data }] });
    for (const bentuk of [{ token: (await kode()).token }, { kode: (await kode()).kode }, { kode: await kodeSalah() }]) {
      harusGalat(await galatDari(absen(peserta, P, bentuk)), {
        code: "resource-exhausted",
        pesan: "Terlalu banyak percobaan. Minta fasilitator membuka ulang absen.",
        alasan: "terlaluBanyak",
        ket: nama,
      });
    }
    assert.equal(await baca.absen(P, peserta.uid), undefined);
    assert.equal((await baca.coba(P, peserta.uid)).totalTebakan, data.totalTebakan, "tidak bertambah");
  }
});

test("terkunci: sisaDetik dibulatkan ke atas, menit di pesan; token benar tidak melewati kunci; kunci lewat berarti boleh lagi", async () => {
  const P = "ab-terkunci";
  const peserta = await akunKe(1);
  // Semua kode dihitung DULU: `kode()` bisa menunggu sampai 8 detik di ujung jendela, dan penantian itu tidak boleh memakan sisa
  // kunci yang diukur di bawah. Batas kunci disemai sesudahnya dan sisaDetik dibandingkan dengan jam di sekitar tiap panggilan.
  const bentukSemua = [{ token: (await kode()).token }, { kode: (await kode()).kode }, { kode: await kodeSalah() }];
  const sampai = Date.now() + 4 * MENIT + 30_000;
  await semai(P, { anggota: [{ uid: peserta.uid }], coba: [{ uid: peserta.uid, data: { totalTebakan: 5, jumlahKunci: 1, sampai: ts(sampai) } }] });
  for (const bentuk of bentukSemua) {
    const sebelum = Date.now();
    const g = await galatDari(absen(peserta, P, bentuk));
    const sesudah = Date.now();
    assert.equal(g?.code, "resource-exhausted");
    assert.equal(g.message, "Terlalu banyak percobaan. Coba lagi dalam 5 menit.");
    assert.equal(g.details.alasan, "terkunci");
    // Jam server ada di antara `sebelum` dan `sesudah` (mesin yang sama), jadi sisa = ceil((sampai - jam) / 1000) terjepit keduanya.
    const bawah = Math.ceil((sampai - sesudah) / 1000);
    const atas = Math.ceil((sampai - sebelum) / 1000);
    assert.ok(g.details.sisaDetik >= bawah && g.details.sisaDetik <= atas, `sisaDetik ${g.details.sisaDetik} di luar ${bawah}..${atas}`);
    assert.ok(g.details.sisaDetik > 240 && g.details.sisaDetik <= 270, `sisaDetik ${g.details.sisaDetik}: masih dibulatkan ke 5 menit`);
  }
  assert.equal(await baca.absen(P, peserta.uid), undefined);
  // kunci sudah lewat: kode benar diterima dan penghitung direset
  await tulis([[`program/${P}/pertemuan/A_pu_1/coba/${peserta.uid}`, dokCoba(peserta.uid, { totalTebakan: 5, jumlahKunci: 1, sampai: ts(Date.now() - 1000) })]]);
  assert.equal((await absen(peserta, P, { token: (await kode()).token })).status, "berhasil");
  const c = await baca.coba(P, peserta.uid);
  assert.deepEqual({ ...c, terakhir: undefined }, { uid: peserta.uid, bukaKe: 1, gagalBeruntun: 0, totalTebakan: 0, jumlahKunci: 0, sampai: null, terakhir: undefined });
});

test("kode salah dicatat: lima gagal beruntun mengunci 5 menit; kunci tidak bisa dilewati dengan token atau kode benar", async () => {
  const P = "ab-kunci-lima";
  const peserta = await akunKe(1);
  await semai(P, { anggota: [{ uid: peserta.uid }] });
  const salah = await kodeSalah();
  for (let i = 1; i <= 5; i++) {
    harusGalat(await galatDari(absen(peserta, P, { kode: salah })), { code: "failed-precondition", pesan: "Kode tidak valid atau sudah kedaluwarsa.", alasan: "kodeTidakValid", ket: `salah ke-${i}` });
    const c = await baca.coba(P, peserta.uid);
    assert.equal(c.totalTebakan, i, `total sesudah ${i}`);
    assert.equal(c.gagalBeruntun, i < 5 ? i : 0);
    assert.equal(c.jumlahKunci, i < 5 ? 0 : 1);
    assert.equal(c.bukaKe, 1);
    assert.deepEqual(S.periksaBentukDokumen("coba", c), []);
  }
  const c5 = await baca.coba(P, peserta.uid);
  const dikunciSampai = ms(c5.sampai);
  assert.ok(dikunciSampai > Date.now() + 4 * MENIT && dikunciSampai <= Date.now() + 5 * MENIT, "kunci 5 menit");
  // percobaan keenam dan seterusnya: terkunci, tidak dihitung
  for (const bentuk of [{ kode: salah }, { token: (await kode()).token }, { kode: (await kode()).kode }]) {
    const g = await galatDari(absen(peserta, P, bentuk));
    assert.equal(g?.code, "resource-exhausted");
    assert.equal(g.details.alasan, "terkunci");
    assert.ok(g.details.sisaDetik > 240 && g.details.sisaDetik <= 300);
    assert.equal(g.message, "Terlalu banyak percobaan. Coba lagi dalam 5 menit.");
  }
  const sesudah = await baca.coba(P, peserta.uid);
  assert.equal(sesudah.totalTebakan, 5, "yang ditolak karena kunci tidak bertambah");
  assert.equal(ms(sesudah.sampai), dikunciSampai);
  assert.equal(await baca.absen(P, peserta.uid), undefined);
});

test("kunci kedua dan ketiga: kunci ketiga menetap (terlaluBanyak) dan tebakan ke-15 adalah yang terakhir dievaluasi", async () => {
  const P = "ab-kunci-tiga";
  const peserta = await akunKe(1);
  // keadaan awal: dua kunci sudah lewat, tebakan ke-10; lima kode salah lagi menghasilkan kunci ketiga dan batas 15 sekaligus
  await semai(P, {
    anggota: [{ uid: peserta.uid }],
    coba: [{ uid: peserta.uid, data: { totalTebakan: 10, jumlahKunci: 2, gagalBeruntun: 0, sampai: ts(Date.now() - 1000) } }],
  });
  const salah = await kodeSalah();
  for (let i = 1; i <= 5; i++) {
    assert.equal((await galatDari(absen(peserta, P, { kode: salah })))?.details.alasan, "kodeTidakValid", `salah ke-${i}`);
  }
  const c = await baca.coba(P, peserta.uid);
  assert.equal(c.totalTebakan, 15);
  assert.equal(c.jumlahKunci, 3);
  harusGalat(await galatDari(absen(peserta, P, { token: (await kode()).token })), {
    code: "resource-exhausted",
    pesan: "Terlalu banyak percobaan. Minta fasilitator membuka ulang absen.",
    alasan: "terlaluBanyak",
    ket: "menetap",
  });
  assert.equal((await baca.coba(P, peserta.uid)).totalTebakan, 15);
});

test("kode benar mereset penghitung coba yang berisi; tanpa penghitung tidak ada dokumen coba baru", async () => {
  const P = "ab-reset-sukses";
  const peserta = await akunKe(1);
  await semai(P, { anggota: [{ uid: peserta.uid }], coba: [{ uid: peserta.uid, data: { gagalBeruntun: 3, totalTebakan: 3 } }] });
  const r = await absen(peserta, P, { kode: (await kode()).kode });
  assert.equal(r.status, "berhasil");
  const c = await baca.coba(P, peserta.uid);
  assert.equal(c.gagalBeruntun, 0);
  assert.equal(c.totalTebakan, 0);
  assert.equal(c.jumlahKunci, 0);
  assert.equal(c.sampai, null);
  assert.equal(c.bukaKe, 1);
});

test("pembukaan ulang (bukaKe baru) mereset penghitung coba: menetap sebelumnya, boleh lagi sesudahnya, dihitung dari nol", async () => {
  const P = "ab-reset-buka";
  const peserta = await akunKe(1);
  await semai(P, {
    pertemuan: { A_pu_1: {} },
    rahasia: {},
    slot: { A_pu: { fasilitator: [fasilitator.uid] } },
    anggota: [{ uid: peserta.uid }],
  });
  await presensi(fasilitator, "buka", P);
  const k1 = await baca.rahasia(P);
  const turunan = (bukaKe, rahasiaHex, selisih = 0) => {
    const periode = 60;
    return KJ.turunkanKode(rahasiaHex, "A_pu_1", bukaKe, KJ.nomorJendela(Date.now(), periode) + selisih);
  };
  await amanJendela(60);
  // buat peserta menetap terkunci pada pembukaan pertama
  await tulis([[`program/${P}/pertemuan/A_pu_1/coba/${peserta.uid}`, dokCoba(peserta.uid, { bukaKe: 1, totalTebakan: 15, jumlahKunci: 3 })]]);
  harusGalat(await galatDari(absen(peserta, P, { token: turunan(1, k1.kunci).token })), {
    code: "resource-exhausted",
    pesan: "Terlalu banyak percobaan. Minta fasilitator membuka ulang absen.",
    alasan: "terlaluBanyak",
    ket: "pembukaan 1",
  });
  // fasilitator membuka ulang (rotasi): pembukaan 2 dimulai dari nol
  const r = await presensi(fasilitator, "buka", P, { rotasi: true });
  assert.equal(r.bukaKe, 2);
  const k2 = await baca.rahasia(P);
  await amanJendela(60);
  const salah = (() => {
    const sah = new Set([turunan(2, k2.kunci).kode, turunan(2, k2.kunci, -1).kode]);
    for (let n = 1; ; n++) {
      const kd = String(n).padStart(6, "0");
      if (!sah.has(kd)) return kd;
    }
  })();
  harusGalat(await galatDari(absen(peserta, P, { kode: salah })), { code: "failed-precondition", pesan: "Kode tidak valid atau sudah kedaluwarsa.", alasan: "kodeTidakValid", ket: "salah di pembukaan 2" });
  const c = await baca.coba(P, peserta.uid);
  assert.equal(c.bukaKe, 2);
  assert.equal(c.totalTebakan, 1, "dihitung dari nol");
  assert.equal(c.jumlahKunci, 0);
  assert.equal(c.gagalBeruntun, 1);
  // dan kode yang benar kini diterima
  assert.equal((await absen(peserta, P, { token: turunan(2, k2.kunci).token })).status, "berhasil");
  assert.equal((await baca.coba(P, peserta.uid)).totalTebakan, 0, "berhasil mereset");
});

// ---------------------------------------------------------------------------------------------
// absen: gerbang masuk dan alur utuh
// ---------------------------------------------------------------------------------------------

test("absen: akun belum verifikasi dan tamu ditolak; tentor dan fasilitator slot tidak bisa absen", async () => {
  const P = "ab-gerbang";
  await semai(P, {
    anggota: [{ uid: belumVerifikasi.uid }, { uid: tentor.uid, peran: "tentor" }, { uid: fasilitator.uid, peran: "fasilitator" }],
    slot: { A_pu: { fasilitator: [fasilitator.uid], tentor: [tentor.uid] } },
  });
  const token = (await kode()).token;
  const g1 = await galatDari(absen(belumVerifikasi, P, { token }));
  assert.equal(g1?.code, "failed-precondition");
  assert.equal(g1.message, "Verifikasi email kamu terlebih dahulu.");
  assert.equal((await galatDari(absen(tamu, P, { token })))?.code, "unauthenticated");
  for (const [nama, akun] of [["tentor", tentor], ["fasilitator", fasilitator]]) {
    harusGalat(await galatDari(absen(akun, P, { token })), { code: "permission-denied", pesan: "Hanya peserta program ini yang bisa absen.", alasan: "bukanPeserta", ket: nama });
  }
  assert.deepEqual(await baca.absenSemua(P), []);
});

test("alur utuh: fasilitator buka, kodeAbsen, peserta absen dengan token dan kode; jendela depan belum berlaku; tutup menutup", async () => {
  const P = "ab-alur-utuh";
  const [satu, dua, tiga] = [await akunKe(1), await akunKe(2), await akunKe(3)];
  await semai(P, {
    pertemuan: { A_pu_1: {} },
    rahasia: {},
    slot: { A_pu: { fasilitator: [fasilitator.uid] } },
    anggota: [{ uid: satu.uid }, { uid: dua.uid, kelas: "B" }, { uid: tiga.uid }],
  });
  await presensi(fasilitator, "buka", P);
  await amanJendela(60);
  const layar = await kodeAbsen(fasilitator, P);
  const tampil = layar.daftar[0];
  assert.equal((await absen(satu, P, { token: tampil.token })).status, "berhasil");
  assert.equal((await absen(dua, P, { kode: tampil.kode })).lintas, true);
  harusGalat(await galatDari(absen(tiga, P, { token: layar.daftar[1].token })), { code: "failed-precondition", pesan: "Kode tidak valid atau sudah kedaluwarsa.", alasan: "kodeTidakValid", ket: "jendela depan" });
  assert.equal((await baca.absenSemua(P)).length, 2);
  await presensi(fasilitator, "tutup", P);
  harusGalat(await galatDari(absen(tiga, P, { token: tampil.token })), { code: "failed-precondition", pesan: "Absen belum dibuka atau sudah ditutup.", alasan: "absenTutup", ket: "sesudah tutup" });
  assert.equal((await absen(satu, P, { token: tampil.token }).catch((e) => e.code)), "functions/failed-precondition", "sudah absen pun mendapat absenTutup setelah ditutup (pemeriksaan buka mendahului)");
});
