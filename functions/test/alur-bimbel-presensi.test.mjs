// Tes alur presensi staf dan admin serta hitungUlangSkor di emulator (kontrak bagian 3, 4.9 sampai 4.13, 8.6, 8.12, A-20, A-21,
// A-30, A-61, A-63). Mencakup `kelolaPresensi.{bonus, manual, hapusHadir, cariPeserta, koreksi, resetCoba}` dan `hitungUlangSkor`.
// Aksi `buka` dan `tutup` bukan bagian berkas ini. Data awal disemai langsung (rules mati) lewat fixture; operasi lewat callable
// asli. Jam fungsi di emulator adalah jam NYATA, jadi jendela waktu diuji dengan pertemuan berjadwal relatif `Date.now()`.
// Tes balapan menegaskan KEADAAN AKHIR yang konsisten dan himpunan galat sah, bukan siapa yang menang. Jalankan lewat
// `npm run test:emulator` (ikut pola test/alur*.test.mjs).
import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { deleteApp as hapusAplikasiAdmin, initializeApp as mulaiAdmin } from "firebase-admin/app";
import { Timestamp as StempelAdmin, getFirestore as firestoreAdmin } from "firebase-admin/firestore";
import { doc, Timestamp, writeBatch } from "firebase/firestore";
import { buatKlien, tutupKlien } from "./bantu.mjs";
import { PROYEK, fixtureSah, galatDari as galatMentah, siapkanAlur } from "./bantu-alur-bimbel.mjs";

const S = await import("../lib/bimbel/skema.js");
const KJ = await import("../lib/bimbel/kodeJendela.js");

const MENIT = 60_000;
const HARI = 24 * 60 * MENIT;
const ts = (milidetik) => Timestamp.fromMillis(milidetik);
const ms = (v) => (v !== null && typeof v === "object" && typeof v.toMillis === "function" ? v.toMillis() : v);
const SIBUK = "Server sedang sibuk. Coba lagi.";
const MSG_STAF = "Hanya fasilitator kelas ini yang bisa mengubah kehadiran.";
const MSG_CARI = "Hanya fasilitator program ini yang bisa mencari peserta.";
const MSG_ADMIN = "Hanya admin yang boleh melakukan ini.";
const MSG_VERIFIKASI = "Verifikasi email kamu terlebih dahulu.";
const MSG_BUKAN_PESERTA = "Orang ini bukan peserta yang diterima di program ini.";
const MSG_BELUM_KELAS = "Peserta ini belum dibagi ke kelas.";
const MSG_BELUM_ABSEN = "Peserta ini belum absen di pertemuan ini.";
const MSG_KOREKSI_NEGATIF = "Koreksi ini membuat poin peserta menjadi negatif.";
const MSG_ID_KOREKSI = "Id koreksi sudah dipakai untuk koreksi lain.";

/** `{code, message}` galat sebuah janji (atau null). Klien Functions menambahkan " [status]" di ujung pesan galat; dibuang di sini. */
const galatDari = async (janji) => {
  const g = await galatMentah(janji);
  return g === null ? null : { ...g, message: g.message.replace(/ \[\d{3}\]$/, "") };
};
const kodeGalat = (h) => String(h.reason?.code ?? "").replace(/^functions\//, "");

let alur;
let admin;
let admin2;
let fasil;
let fasil2;
let tentor;
let biasa;
let belumVerifikasi;
let tamu;
let appAdmin;
let dbAdmin;
const klienLain = [];

before(async () => {
  alur = await siapkanAlur();
  admin = await alur.akun("presensi-admin", { admin: true });
  admin2 = await alur.akun("presensi-admin2", { admin: true });
  fasil = await alur.akun("presensi-fasil");
  fasil2 = await alur.akun("presensi-fasil2");
  tentor = await alur.akun("presensi-tentor");
  biasa = await alur.akun("presensi-biasa");
  belumVerifikasi = await alur.akun("presensi-belum", { terverifikasi: false });
  tamu = buatKlien(PROYEK, "presensi-tamu", klienLain);
  appAdmin = mulaiAdmin({ projectId: PROYEK }, "presensi-admin-sdk");
  dbAdmin = firestoreAdmin(appAdmin);
});

after(async () => {
  if (appAdmin) await hapusAplikasiAdmin(appAdmin);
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

const PROGRAM_FIXTURE = fixtureSah("program", "bimbel lengkap 7 mapel 2 kelas 3 fase").data;
const POIN_DASAR = PROGRAM_FIXTURE.poin;
const dokProgram = (ubah = {}) => ({ ...PROGRAM_FIXTURE, status: "terbit", uji: false, ...ubah });
const poin = (ubah) => ({ ...POIN_DASAR, ...ubah });

/**
 * Pertemuan berjadwal RELATIF jam sekarang (menit dari sekarang). Fasilitator boleh mengubah kehadiran dari `mulai` sampai
 * `selesai + abstrakHari` hari (bawaan 14); admin kapan saja selama terjadwal.
 */
const PERTEMUAN_STANDAR = {
  A_pu_1: { mulaiMenit: -10, selesaiMenit: 80 }, // berlangsung
  A_pu_2: { mulaiMenit: 60, selesaiMenit: 150 }, // belum mulai
  A_pu_3: { mulaiMenit: -20 * 1440 - 90, selesaiMenit: -20 * 1440 }, // selesai 20 hari lalu (lewat batas 14 hari)
  A_pu_4: { terjadwal: false }, // belum dijadwalkan
  A_pu_5: { mulaiMenit: -2 * 1440 - 90, selesaiMenit: -2 * 1440 }, // selesai 2 hari lalu (masih dalam batas)
  B_pu_1: { mulaiMenit: -10, selesaiMenit: 80 }, // kelas B, slot B_pu (fasilitator lain)
};

function dokPertemuan(id, { mulaiMenit = 0, selesaiMenit = 90, terjadwal = true } = {}) {
  const [kelas, mapel, fase] = id.split("_");
  const dasar = fixtureSah("pertemuan", "terjadwal dua jam").data;
  const sekarang = Date.now();
  return {
    ...dasar,
    kelas,
    mapel,
    fase: Number(fase),
    judul: `Pertemuan ${id}`,
    mulai: terjadwal ? ts(sekarang + mulaiMenit * MENIT) : null,
    selesai: terjadwal ? ts(sekarang + selesaiMenit * MENIT) : null,
  };
}

function dokSlot(slotId, { tentor: t = [], fasilitator: f = [] } = {}) {
  const [kelas, mapel] = slotId.split("_");
  const anggota = (u) => ({ uid: u, nama: `Nama ${u}` });
  return { kelas, mapel, tentor: t.map(anggota), tentorUid: [...t], fasilitator: f.map(anggota), fasilitatorUid: [...f], diperbarui: ts(Date.now()) };
}

const dokKeanggotaan = (uid, o) => {
  const { programId, peran = "peserta", status = "diterima", kelas = "A", nama = "Siti Aminah" } = o;
  const waktu = ts(Date.now() - HARI);
  return { uid, programId, peran, status, kelas: peran === "peserta" ? kelas : null, mapel: [], nama, dibuat: waktu, diperbarui: waktu };
};

function dokAbsen(pid, { uid, pertemuanId = "A_pu_1", poinDasar = 10, poinBonus = 0, lintas = false }) {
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
    waktu: ts(Date.now() - HARI),
    poinDasar,
    poinBonus,
  };
}

const dokKoreksi = (uid, delta, alasan = "Koreksi contoh") => ({ uid, delta, alasan, olehUid: null, waktu: ts(Date.now() - HARI) });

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

const dokSkor = (uid, o = {}) => ({ uid, nama: "Siti A.", kelas: "A", poin: 0, hadir: 0, lintas: 0, bonus: 0, abstrak: 0, koreksi: 0, diperbarui: ts(Date.now() - HARI), ...o });

/** Hitungan skor dari dokumen sumber, dengan aritmetika polos (bukan kode yang diuji). */
function hitungSkorTes(absen, koreksi, abstrak) {
  let hadir = 0;
  let lintas = 0;
  let bonus = 0;
  let dasar = 0;
  for (const a of absen) {
    hadir += 1;
    if (a.lintasKelas) lintas += 1;
    bonus += a.poinBonus ?? 0;
    dasar += a.poinDasar;
  }
  const ab = abstrak.filter((x) => x.status === "diterima").reduce((jumlah, x) => jumlah + x.poin, 0);
  const ko = koreksi.reduce((jumlah, k) => jumlah + k.delta, 0);
  return { hadir, lintas, bonus, abstrak: ab, koreksi: ko, poin: dasar + bonus + ab + ko };
}

/**
 * Semai satu program. `peserta`: `{uid, kelas?, status?, peran?, nama?, anggota?}`; keanggotaan dibuat untuk semuanya kecuali
 * `anggota: false`. Skor dibuat OTOMATIS konsisten dari absen, koreksi, dan abstrak bagi tiap peserta yang punya sumber, kecuali
 * `skor` memberi dokumen untuk uid itu (nilai `null` = tanpa skor sama sekali). `staf` menimpa penempatan slot bawaan
 * (`A_pu`: tentor dan `fasil`; `B_pu`: `fasil2`). `bukaAbsen`: `{rahasia, bukaKe, periodeDetik}` membuka absen `A_pu_1`.
 */
async function semai(
  pid,
  { program = {}, pertemuan = PERTEMUAN_STANDAR, peserta = [], staf, absen = [], koreksi = [], abstrak = [], skor = {}, coba = [], seminar = false, bukaAbsen } = {},
) {
  const slot = staf ?? { A_pu: { tentor: [tentor.uid], fasilitator: [fasil.uid] }, B_pu: { fasilitator: [fasil2.uid] } };
  const dasar = seminar ? fixtureSah("program", "seminar lama dengan kuota besar").data : dokProgram();
  const daftar = [[`program/${pid}`, { ...dasar, ...program }]];
  for (const [id, s] of Object.entries(slot)) daftar.push([`program/${pid}/slot/${id}`, dokSlot(id, s)]);
  for (const [id, o] of Object.entries(pertemuan)) {
    const dok = dokPertemuan(id, o);
    if (bukaAbsen && id === "A_pu_1") Object.assign(dok, { absenDibuka: true, absenSampai: ts(Date.now() + 60 * MENIT), bukaKe: bukaAbsen.bukaKe });
    daftar.push([`program/${pid}/pertemuan/${id}`, dok]);
  }
  if (bukaAbsen) {
    daftar.push([`program/${pid}/pertemuan/A_pu_1/rahasia/kunci`, { kunci: bukaAbsen.rahasia, bukaKe: bukaAbsen.bukaKe, periodeDetik: bukaAbsen.periodeDetik, dibuat: ts(Date.now()) }]);
  }
  for (const p of peserta) {
    if (p.anggota === false) continue;
    daftar.push([`keanggotaan/${p.uid}`, dokKeanggotaan(p.uid, { programId: pid, ...p })]);
  }
  const dokAbsenSemua = absen.map((a) => [`program/${pid}/absen/${a.pertemuanId ?? "A_pu_1"}_${a.uid}`, dokAbsen(pid, a)]);
  daftar.push(...dokAbsenSemua);
  const dokKoreksiSemua = koreksi.map((k, i) => [`program/${pid}/koreksi/k-${k.uid}-${i}`, dokKoreksi(k.uid, k.delta)]);
  daftar.push(...dokKoreksiSemua);
  const dokAbstrakSemua = abstrak.map((a) => [`program/${pid}/abstrak/${a.pertemuanId}_${a.uid}`, dokAbstrak(a.uid, a.pertemuanId, a.status, a.poin)]);
  daftar.push(...dokAbstrakSemua);

  const uids = new Set([...absen, ...koreksi, ...abstrak].map((x) => x.uid));
  for (const uid of uids) {
    if (Object.hasOwn(skor, uid)) continue;
    const p = peserta.find((x) => x.uid === uid);
    if (p === undefined || (p.status ?? "diterima") !== "diterima" || (p.peran ?? "peserta") !== "peserta" || p.anggota === false) continue;
    const hitung = hitungSkorTes(
      absen.filter((a) => a.uid === uid).map((a) => dokAbsen(pid, a)),
      koreksi.filter((k) => k.uid === uid),
      abstrak.filter((a) => a.uid === uid),
    );
    const mode = program.tampilNama === "lengkap" ? "lengkap" : "singkat";
    daftar.push([`program/${pid}/skor/${uid}`, dokSkor(uid, { ...hitung, nama: S.namaTampil(p.nama ?? "Siti Aminah", mode), kelas: p.kelas ?? "A" })]);
  }
  for (const [uid, o] of Object.entries(skor)) if (o !== null) daftar.push([`program/${pid}/skor/${uid}`, dokSkor(uid, o)]);
  coba.forEach((c) => daftar.push([`program/${pid}/pertemuan/${c.pertemuanId ?? "A_pu_1"}/coba/${c.uid}`, { uid: c.uid, bukaKe: 1, gagalBeruntun: 2, totalTebakan: 3, jumlahKunci: 0, sampai: null, terakhir: ts(Date.now()) }]));
  await tulis(daftar);
}

// ---------------------------------------------------------------------------------------------
// Pembacaan keadaan dan pemeriksaan konsistensi
// ---------------------------------------------------------------------------------------------

const indeks = (daftar) => Object.fromEntries(daftar.map(({ id, ...d }) => [id, d]));

/** Keadaan yang bisa diubah aksi presensi: absen, skor, koreksi, dan coba semua pertemuan standar. */
async function keadaan(pid) {
  const coba = {};
  for (const id of ["A_pu_1", "A_pu_2", "B_pu_1"]) coba[id] = indeks(await alur.bacaKoleksi(`program/${pid}/pertemuan/${id}/coba`));
  return {
    absen: indeks(await alur.bacaKoleksi(`program/${pid}/absen`)),
    skor: indeks(await alur.bacaKoleksi(`program/${pid}/skor`)),
    koreksi: indeks(await alur.bacaKoleksi(`program/${pid}/koreksi`)),
    coba,
  };
}

const KOLOM_HITUNG = ["hadir", "lintas", "bonus", "abstrak", "koreksi", "poin"];
const hitungan = (skor) => Object.fromEntries(KOLOM_HITUNG.map((k) => [k, skor[k]]));

/**
 * Invarian 11: `skor.poin = Σ(poinDasar + poinBonus) + abstrak + koreksi` dan kolom hitungan lain sama dengan sumbernya. Tanpa sumber
 * sama sekali, skor boleh tidak ada (atau nol). Mengembalikan skor yang diharapkan.
 */
async function periksaSkorKonsisten(pid, uid) {
  const absen = (await alur.bacaKoleksi(`program/${pid}/absen`)).filter((a) => a.uid === uid);
  const koreksi = (await alur.bacaKoleksi(`program/${pid}/koreksi`)).filter((k) => k.uid === uid);
  const abstrak = (await alur.bacaKoleksi(`program/${pid}/abstrak`)).filter((a) => a.uid === uid);
  const harapan = hitungSkorTes(absen, koreksi, abstrak);
  const skor = await alur.baca(`program/${pid}/skor/${uid}`);
  if (skor === undefined) {
    assert.deepEqual(harapan, { hadir: 0, lintas: 0, bonus: 0, abstrak: 0, koreksi: 0, poin: 0 }, `${uid}: tanpa skor hanya bila tanpa sumber`);
    return harapan;
  }
  assert.deepEqual(hitungan(skor), harapan, `${uid}: skor sama dengan hitungan dari sumber`);
  assert.deepEqual(S.periksaBentukDokumen("skor", skor, uid), [], `${uid}: bentuk skor sah`);
  return harapan;
}

// ---------------------------------------------------------------------------------------------
// Pemanggilan
// ---------------------------------------------------------------------------------------------

const kelola = (pelaku, data) => pelaku.panggil("kelolaPresensi", data);
const bonus = (pelaku, pid, pertemuanId, daftar) => kelola(pelaku, { aksi: "bonus", programId: pid, pertemuanId, daftar });
const manual = (pelaku, pid, pertemuanId, uid) => kelola(pelaku, { aksi: "manual", programId: pid, pertemuanId, uid });
const hapusHadir = (pelaku, pid, pertemuanId, uid) => kelola(pelaku, { aksi: "hapusHadir", programId: pid, pertemuanId, uid });
const cari = (pelaku, pid, kueri) => kelola(pelaku, { aksi: "cariPeserta", programId: pid, kueri });
const koreksi = (pelaku, pid, uid, delta, alasan, idKoreksi) => kelola(pelaku, { aksi: "koreksi", programId: pid, uid, delta, alasan, idKoreksi });
const resetCoba = (pelaku, pid, pertemuanId, uid) => kelola(pelaku, { aksi: "resetCoba", programId: pid, pertemuanId, ...(uid === undefined ? {} : { uid }) });
const hitungUlang = (pelaku, pid, setelahUid) => pelaku.panggil("hitungUlangSkor", { programId: pid, ...(setelahUid === undefined ? {} : { setelahUid }) });
const keluaranSah = (aksi, r) => assert.deepEqual(S.periksaKeluaran("kelolaPresensi", r, aksi), [], `keluaran ${aksi} sesuai skema`);
const keluaranHitungSah = (r) => assert.deepEqual(S.periksaKeluaran("hitungUlangSkor", r), [], "keluaran hitungUlangSkor sesuai skema");
const diTolak = async (janji, kode, pesan, nama) => {
  const g = await galatDari(janji);
  assert.equal(g?.code, kode, `${nama}: kode (pesan: ${g?.message})`);
  if (pesan !== undefined) assert.equal(g.message, pesan, `${nama}: pesan`);
};

// ---------------------------------------------------------------------------------------------
// Gerbang
// ---------------------------------------------------------------------------------------------

test("gerbang: bonus, manual, hapusHadir menolak akun biasa, tentor, fasilitator slot lain, akun belum verifikasi, dan tamu", async () => {
  const P = "pr-gerbang-staf";
  await semai(P, { peserta: [{ uid: "g1" }], absen: [{ uid: "g1" }] });
  const awal = await keadaan(P);
  const masukan = [
    { aksi: "bonus", programId: P, pertemuanId: "A_pu_1", daftar: [{ uid: "g1", bonus: 3 }] },
    { aksi: "manual", programId: P, pertemuanId: "A_pu_1", uid: "g1" },
    { aksi: "hapusHadir", programId: P, pertemuanId: "A_pu_1", uid: "g1" },
  ];
  for (const m of masukan) {
    for (const [nama, pelaku] of [["akun biasa", biasa], ["tentor slot ini", tentor], ["fasilitator slot lain", fasil2]]) {
      await diTolak(kelola(pelaku, m), "permission-denied", MSG_STAF, `${m.aksi}: ${nama}`);
    }
    await diTolak(kelola(belumVerifikasi, m), "failed-precondition", MSG_VERIFIKASI, `${m.aksi}: belum verifikasi`);
    await diTolak(kelola(tamu, m), "unauthenticated", undefined, `${m.aksi}: tamu`);
  }
  assert.deepEqual(await keadaan(P), awal, "tidak ada yang berubah");
});

test("gerbang: program yang tidak ada tidak membocorkan keberadaan program bagi non-staf (permission-denied), admin mendapat not-found", async () => {
  const m = (aksi) => ({ aksi, programId: "pr-tidak-ada", pertemuanId: "A_pu_1", uid: "x1" });
  for (const aksi of ["manual", "hapusHadir"]) {
    await diTolak(kelola(biasa, m(aksi)), "permission-denied", MSG_STAF, `${aksi}: biasa`);
    await diTolak(kelola(fasil, m(aksi)), "permission-denied", MSG_STAF, `${aksi}: fasilitator`);
    await diTolak(kelola(admin, m(aksi)), "not-found", "Program tidak ditemukan.", `${aksi}: admin`);
  }
});

test("gerbang: cariPeserta hanya untuk admin dan fasilitator di slot mana pun pada program itu (tentor, akun biasa, belum verifikasi, tamu ditolak)", async () => {
  const P = "pr-gerbang-cari";
  await semai(P, { peserta: [{ uid: "gc1", nama: "Siti Aminah" }] });
  const m = { aksi: "cariPeserta", programId: P, kueri: "si" };
  await diTolak(kelola(biasa, m), "permission-denied", MSG_CARI, "akun biasa");
  await diTolak(kelola(tentor, m), "permission-denied", MSG_CARI, "tentor");
  await diTolak(kelola(belumVerifikasi, m), "failed-precondition", MSG_VERIFIKASI, "belum verifikasi");
  await diTolak(kelola(tamu, m), "unauthenticated", undefined, "tamu");
  for (const [nama, pelaku] of [["fasilitator A_pu", fasil], ["fasilitator B_pu (slot lain)", fasil2], ["admin", admin]]) {
    const r = await kelola(pelaku, m);
    keluaranSah("cariPeserta", r);
    assert.deepEqual(r.hasil, [{ uid: "gc1", nama: "Siti A.", kelas: "A" }], nama);
  }
  // Fasilitator program lain tidak punya hak di program ini.
  await semai("pr-gerbang-cari-lain", { staf: { A_pu: { fasilitator: [biasa.uid] } } });
  await diTolak(kelola(biasa, m), "permission-denied", MSG_CARI, "fasilitator program lain");
});

test("gerbang: koreksi, resetCoba, dan hitungUlangSkor hanya admin (fasilitator slot pun ditolak); admin diperiksa sebelum bentuk masukan", async () => {
  const P = "pr-gerbang-admin";
  await semai(P, { peserta: [{ uid: "ga1" }], absen: [{ uid: "ga1" }], coba: [{ uid: "ga1" }] });
  const awal = await keadaan(P);
  const kelolaan = [
    { aksi: "koreksi", programId: P, uid: "ga1", delta: 5, alasan: "Salah catat", idKoreksi: "k-gerbang" },
    { aksi: "resetCoba", programId: P, pertemuanId: "A_pu_1" },
    { aksi: "koreksi", programId: "../x" },
    { aksi: "resetCoba" },
  ];
  for (const m of kelolaan) {
    for (const [nama, pelaku] of [["akun biasa", biasa], ["fasilitator slot", fasil], ["tentor slot", tentor]]) {
      await diTolak(kelola(pelaku, m), "permission-denied", MSG_ADMIN, `${m.aksi}: ${nama}`);
    }
    await diTolak(kelola(belumVerifikasi, m), "failed-precondition", MSG_VERIFIKASI, `${m.aksi}: belum verifikasi`);
    await diTolak(kelola(tamu, m), "unauthenticated", undefined, `${m.aksi}: tamu`);
  }
  for (const data of [{ programId: P }, { programId: "../x" }, {}]) {
    for (const [nama, pelaku] of [["akun biasa", biasa], ["fasilitator slot", fasil]]) {
      await diTolak(hitungUlang(pelaku, data.programId ?? "x"), "permission-denied", MSG_ADMIN, `hitungUlangSkor ${JSON.stringify(data)}: ${nama}`);
    }
    await diTolak(belumVerifikasi.panggil("hitungUlangSkor", data), "failed-precondition", MSG_VERIFIKASI, "hitungUlangSkor: belum verifikasi");
    await diTolak(tamu.panggil("hitungUlangSkor", data), "unauthenticated", undefined, "hitungUlangSkor: tamu");
  }
  assert.deepEqual(await keadaan(P), awal, "tidak ada yang berubah");
});

// ---------------------------------------------------------------------------------------------
// Validasi masukan
// ---------------------------------------------------------------------------------------------

test("validasi masukan: bentuk tak sah ditolak invalid-argument tanpa menulis apa pun (termasuk catatan teks dan payload jam)", async () => {
  const P = "pr-valid";
  await semai(P, { peserta: [{ uid: "v1" }, { uid: "v2" }], absen: [{ uid: "v1" }] });
  const awal = await keadaan(P);
  const d = (...butir) => ({ aksi: "bonus", programId: P, pertemuanId: "A_pu_1", daftar: butir });
  const banyak = Array.from({ length: 101 }, (_, i) => ({ uid: `x${i}`, bonus: 1 }));
  const tidakSah = [
    ["bonus tanpa daftar", { aksi: "bonus", programId: P, pertemuanId: "A_pu_1" }],
    ["bonus daftar kosong", d()],
    ["bonus 101 butir", { aksi: "bonus", programId: P, pertemuanId: "A_pu_1", daftar: banyak }],
    ["bonus daftar bukan larik", { aksi: "bonus", programId: P, pertemuanId: "A_pu_1", daftar: "v1" }],
    ["bonus butir bukan objek", d("v1")],
    ["bonus tanpa uid", d({ bonus: 1 })],
    ["bonus uid tak aman", d({ uid: "../v1", bonus: 1 })],
    ["bonus tanpa nilai", d({ uid: "v1" })],
    ["bonus dengan catatan teks", d({ uid: "v1", bonus: 1, catatan: "bagus" })],
    ["bonus dengan payload jam", { ...d({ uid: "v1", bonus: 1 }), sekarangMs: 1 }],
    ["manual tanpa uid", { aksi: "manual", programId: P, pertemuanId: "A_pu_1" }],
    ["manual uid tak aman", { aksi: "manual", programId: P, pertemuanId: "A_pu_1", uid: "a/b" }],
    ["manual uid bukan teks", { aksi: "manual", programId: P, pertemuanId: "A_pu_1", uid: 5 }],
    ["manual dengan payload jam", { aksi: "manual", programId: P, pertemuanId: "A_pu_1", uid: "v2", waktuMs: 1 }],
    ["manual dengan catatan", { aksi: "manual", programId: P, pertemuanId: "A_pu_1", uid: "v2", catatan: "x" }],
    ["hapusHadir tanpa uid", { aksi: "hapusHadir", programId: P, pertemuanId: "A_pu_1" }],
    ["hapusHadir uid tak aman", { aksi: "hapusHadir", programId: P, pertemuanId: "A_pu_1", uid: ".." }],
    ["cariPeserta tanpa kueri", { aksi: "cariPeserta", programId: P }],
    ["cariPeserta kueri bukan teks", { aksi: "cariPeserta", programId: P, kueri: 12 }],
    ["cariPeserta kueri 101 karakter", { aksi: "cariPeserta", programId: P, kueri: "a".repeat(101) }],
    ["cariPeserta dengan pertemuanId", { aksi: "cariPeserta", programId: P, pertemuanId: "A_pu_1", kueri: "si" }],
  ];
  for (const [nama, m] of tidakSah) {
    for (const [peran, pelaku] of [["fasilitator", fasil], ["admin", admin]]) {
      await diTolak(kelola(pelaku, m), "invalid-argument", undefined, `${nama} (${peran})`);
    }
  }
  // programId dan pertemuanId diurai lebih dulu (peran bergantung padanya): bentuk salah ditolak untuk siapa pun.
  const idBuruk = [
    ["programId tak aman", { aksi: "manual", programId: "a/b", pertemuanId: "A_pu_1", uid: "v2" }, "Parameter programId tidak valid."],
    ["programId hilang", { aksi: "manual", pertemuanId: "A_pu_1", uid: "v2" }, "Parameter programId tidak valid."],
    ["pertemuanId bentuk salah", { aksi: "manual", programId: P, pertemuanId: "A_pu", uid: "v2" }, "Pertemuan tidak valid."],
    ["pertemuanId fase 0", { aksi: "bonus", programId: P, pertemuanId: "A_pu_0", daftar: [{ uid: "v1", bonus: 1 }] }, "Pertemuan tidak valid."],
    ["pertemuanId fase 13", { aksi: "hapusHadir", programId: P, pertemuanId: "A_pu_13", uid: "v1" }, "Pertemuan tidak valid."],
    ["pertemuanId bukan teks", { aksi: "manual", programId: P, pertemuanId: 7, uid: "v2" }, "Pertemuan tidak valid."],
  ];
  for (const [nama, m, pesan] of idBuruk) {
    await diTolak(kelola(fasil, m), "invalid-argument", pesan, nama);
    await diTolak(kelola(admin, m), "invalid-argument", pesan, `${nama} (admin)`);
  }
  assert.deepEqual(await keadaan(P), awal, "masukan tak sah tidak menulis apa pun");
});

test("validasi masukan admin: koreksi, resetCoba, dan hitungUlangSkor menolak bentuk tak sah", async () => {
  const P = "pr-valid-admin";
  await semai(P, { peserta: [{ uid: "va1" }], absen: [{ uid: "va1" }], coba: [{ uid: "va1" }] });
  const awal = await keadaan(P);
  const k = (ubah) => ({ aksi: "koreksi", programId: P, uid: "va1", delta: 5, alasan: "Salah catat", idKoreksi: "k-valid", ...ubah });
  const tidakSah = [
    ["delta 0", k({ delta: 0 })],
    ["delta 1001", k({ delta: 1001 })],
    ["delta -1001", k({ delta: -1001 })],
    ["delta pecahan", k({ delta: 1.5 })],
    ["delta teks", k({ delta: "5" })],
    ["delta null (NaN dan Infinity menjadi null di kawat JSON)", k({ delta: null })],
    ["alasan 2 karakter", k({ alasan: "ab" })],
    ["alasan 201 karakter", k({ alasan: "a".repeat(201) })],
    ["alasan bukan teks", k({ alasan: 5 })],
    ["alasan hilang", { aksi: "koreksi", programId: P, uid: "va1", delta: 5, idKoreksi: "k-valid" }],
    ["idKoreksi tak aman", k({ idKoreksi: "../x" })],
    ["idKoreksi kosong", k({ idKoreksi: "" })],
    ["idKoreksi hilang", { aksi: "koreksi", programId: P, uid: "va1", delta: 5, alasan: "Salah catat" }],
    ["uid tak aman", k({ uid: "a/b" })],
    ["programId tak aman", k({ programId: "a/b" })],
    ["kunci tak dikenal", k({ olehUid: "x" })],
    ["payload jam", k({ sekarangMs: 1 })],
    ["resetCoba tanpa pertemuanId", { aksi: "resetCoba", programId: P }],
    ["resetCoba pertemuanId salah", { aksi: "resetCoba", programId: P, pertemuanId: "xyz" }],
    ["resetCoba uid tak aman", { aksi: "resetCoba", programId: P, pertemuanId: "A_pu_1", uid: "../x" }],
    ["resetCoba uid null", { aksi: "resetCoba", programId: P, pertemuanId: "A_pu_1", uid: null }],
    ["resetCoba kunci tak dikenal", { aksi: "resetCoba", programId: P, pertemuanId: "A_pu_1", semua: true }],
  ];
  for (const [nama, m] of tidakSah) await diTolak(kelola(admin, m), "invalid-argument", undefined, nama);
  // Alasan hanya spasi lolos skema tetapi ditolak sesudah dipangkas; begitu pula alasan yang tinggal 2 karakter.
  for (const alasan of ["   ", " ab ", "\n\n\n"]) {
    await diTolak(kelola(admin, k({ alasan })), "invalid-argument", "Alasan koreksi minimal 3 karakter.", `alasan ${JSON.stringify(alasan)}`);
  }
  const hitungTidakSah = [
    ["tanpa programId", {}],
    ["programId tak aman", { programId: "../x" }],
    ["setelahUid tak aman", { programId: P, setelahUid: "../x" }],
    ["setelahUid kosong", { programId: P, setelahUid: "" }],
    ["setelahUid null", { programId: P, setelahUid: null }],
    ["setelahUid angka", { programId: P, setelahUid: 5 }],
    ["kunci tak dikenal", { programId: P, halaman: 2 }],
    ["payload jam", { programId: P, sekarangMs: 1 }],
  ];
  for (const [nama, data] of hitungTidakSah) await diTolak(admin.panggil("hitungUlangSkor", data), "invalid-argument", undefined, `hitungUlangSkor: ${nama}`);
  assert.deepEqual(await keadaan(P), awal, "masukan tak sah tidak menulis apa pun");
});

// ---------------------------------------------------------------------------------------------
// Keadaan program dan pertemuan
// ---------------------------------------------------------------------------------------------

test("program: aksi staf ditolak bila selesai, dihapus, atau berakhir; operasi poin admin hanya ditolak bila dihapus; seminar ditolak untuk semua", async () => {
  const kasus = [
    ["pr-st-selesai", { status: "selesai" }, "Program yang sudah selesai tidak bisa diubah."],
    ["pr-st-dihapus", { status: "dihapus" }, "Program sedang dihapus."],
    ["pr-st-berakhir", { berakhir: ts(Date.now() - HARI) }, "Program yang sudah selesai tidak bisa diubah."],
  ];
  for (const [P, ubah, pesan] of kasus) {
    await semai(P, { program: ubah, peserta: [{ uid: "ps1" }], absen: [{ uid: "ps1" }], coba: [{ uid: "ps1" }] });
    const awal = await keadaan(P);
    const permintaan = [
      ["manual", (p) => manual(p, P, "A_pu_1", "ps1")],
      ["hapusHadir", (p) => hapusHadir(p, P, "A_pu_1", "ps1")],
      ["bonus", (p) => bonus(p, P, "A_pu_1", [{ uid: "ps1", bonus: 2 }])],
      ["cariPeserta", (p) => cari(p, P, "si")],
    ];
    for (const [aksi, jalan] of permintaan) {
      await diTolak(jalan(fasil), "failed-precondition", pesan, `${P} ${aksi} fasilitator`);
      await diTolak(jalan(admin), "failed-precondition", pesan, `${P} ${aksi} admin`);
    }
    if (P === "pr-st-dihapus") {
      // Program sedang dihapus: operasi poin admin juga ditolak.
      await diTolak(koreksi(admin, P, "ps1", 5, "Salah catat", "k-st"), "failed-precondition", pesan, `${P} koreksi`);
      await diTolak(resetCoba(admin, P, "A_pu_1"), "failed-precondition", pesan, `${P} resetCoba`);
      await diTolak(hitungUlang(admin, P), "failed-precondition", pesan, `${P} hitungUlangSkor`);
      assert.deepEqual(await keadaan(P), awal, `${P}: tidak ada yang berubah`);
    } else {
      // Program selesai atau berakhir: aksi staf ditolak dan tidak mengubah apa pun (A-80)...
      assert.deepEqual(await keadaan(P), awal, `${P}: aksi staf tidak mengubah apa pun`);
      // ...tetapi operasi poin admin tetap boleh, untuk memperbaiki papan akhir (A-80).
      const k = await koreksi(admin, P, "ps1", 5, "Salah catat", "k-st");
      assert.equal(typeof k.poin, "number", `${P} koreksi diterima`);
      assert.ok(Number.isInteger((await resetCoba(admin, P, "A_pu_1")).direset), `${P} resetCoba diterima`);
      assert.ok(Number.isInteger((await hitungUlang(admin, P)).diperiksa), `${P} hitungUlangSkor diterima`);
    }
  }

  await semai("pr-st-seminar", { seminar: true, peserta: [{ uid: "ps2" }] });
  const seminar = "Fitur ini hanya untuk program bimbel.";
  await diTolak(manual(fasil, "pr-st-seminar", "A_pu_1", "ps2"), "failed-precondition", seminar, "seminar manual");
  await diTolak(bonus(admin, "pr-st-seminar", "A_pu_1", [{ uid: "ps2", bonus: 1 }]), "failed-precondition", seminar, "seminar bonus");
  await diTolak(cari(admin, "pr-st-seminar", "si"), "failed-precondition", seminar, "seminar cariPeserta");
  await diTolak(koreksi(admin, "pr-st-seminar", "ps2", 5, "Salah catat", "k-sem"), "failed-precondition", seminar, "seminar koreksi");
  await diTolak(hitungUlang(admin, "pr-st-seminar"), "failed-precondition", seminar, "seminar hitungUlangSkor");
});

test("program dan pertemuan tidak ada: not-found dengan pesan kontrak (admin)", async () => {
  const P = "pr-tidak-ada-2";
  await semai(P, { peserta: [{ uid: "pt1" }] });
  await diTolak(koreksi(admin, "pr-tak-ada", "pt1", 5, "Salah catat", "k-1"), "not-found", "Program tidak ditemukan.", "koreksi");
  await diTolak(resetCoba(admin, "pr-tak-ada", "A_pu_1"), "not-found", "Program tidak ditemukan.", "resetCoba");
  await diTolak(hitungUlang(admin, "pr-tak-ada"), "not-found", "Program tidak ditemukan.", "hitungUlangSkor");
  await diTolak(cari(admin, "pr-tak-ada", "si"), "not-found", "Program tidak ditemukan.", "cariPeserta");
  await diTolak(resetCoba(admin, P, "A_pu_9"), "not-found", "Pertemuan tidak ditemukan.", "resetCoba pertemuan");
  for (const pelaku of [fasil, admin]) {
    await diTolak(manual(pelaku, P, "A_pu_9", "pt1"), "not-found", "Pertemuan tidak ditemukan.", "manual pertemuan");
    await diTolak(hapusHadir(pelaku, P, "A_pu_9", "pt1"), "not-found", "Pertemuan tidak ditemukan.", "hapusHadir pertemuan");
    await diTolak(bonus(pelaku, P, "A_pu_9", [{ uid: "pt1", bonus: 1 }]), "not-found", "Pertemuan tidak ditemukan.", "bonus pertemuan");
  }
});

test("jendela waktu: fasilitator hanya dari mulai sampai selesai + abstrakHari hari; admin bebas; tanpa jadwal ditolak untuk semua (manual, hapusHadir, bonus)", async () => {
  const P = "pr-jendela";
  // Satu peserta per (pertemuan, aksi, pelaku) supaya hasil satu kasus tidak mengganggu yang lain.
  const kasus = [
    ["A_pu_1", "fasilitator", null],
    ["A_pu_1", "admin", null],
    ["A_pu_2", "fasilitator", "Kehadiran baru bisa diubah setelah kelas dimulai."],
    ["A_pu_2", "admin", null],
    ["A_pu_3", "fasilitator", "Batas waktu mengubah kehadiran sudah lewat."],
    ["A_pu_3", "admin", null],
    ["A_pu_4", "fasilitator", "Jadwal pertemuan belum diatur panitia."],
    ["A_pu_4", "admin", "Jadwal pertemuan belum diatur panitia."],
    ["A_pu_5", "fasilitator", null],
    ["A_pu_5", "admin", null],
  ];
  const aksiUji = ["manual", "hapusHadir", "bonus"];
  const peserta = [];
  const absen = [];
  for (const [i, [pid]] of kasus.entries()) {
    for (const aksi of aksiUji) {
      const uid = `jw-${i}-${aksi}`;
      peserta.push({ uid });
      if (aksi !== "manual") absen.push({ uid, pertemuanId: pid });
    }
  }
  await semai(P, { peserta, absen });
  for (const [i, [pid, peran, galatHarapan]] of kasus.entries()) {
    const pelaku = peran === "admin" ? admin : fasil;
    const jalan = {
      manual: (uid) => manual(pelaku, P, pid, uid),
      hapusHadir: (uid) => hapusHadir(pelaku, P, pid, uid),
      bonus: (uid) => bonus(pelaku, P, pid, [{ uid, bonus: 2 }]),
    };
    for (const aksi of aksiUji) {
      const uid = `jw-${i}-${aksi}`;
      const nama = `${pid} ${peran} ${aksi}`;
      const sebelum = await keadaan(P);
      if (galatHarapan === null) {
        const r = await jalan[aksi](uid);
        keluaranSah(aksi, r);
        if (aksi === "manual") assert.deepEqual(r, { status: "berhasil", poin: 10 }, nama);
        if (aksi === "hapusHadir") assert.deepEqual(r, { dihapus: true }, nama);
        if (aksi === "bonus") assert.deepEqual(r, { diperbarui: 1 }, nama);
        await periksaSkorKonsisten(P, uid);
      } else {
        await diTolak(jalan[aksi](uid), "failed-precondition", galatHarapan, nama);
        assert.deepEqual(await keadaan(P), sebelum, `${nama}: tidak ada yang berubah`);
      }
    }
  }
});

test("jendela waktu: abstrakHari program menggeser batas fasilitator (3 hari) dan batas inklusif di sekitarnya", async () => {
  const P = "pr-jendela-hari";
  const sekarang = Date.now();
  // selesai 2 hari lalu: masih dalam 3 hari. selesai 4 hari lalu: lewat.
  const pertemuan = {
    A_pu_1: { mulaiMenit: -2 * 1440 - 90, selesaiMenit: -2 * 1440 },
    A_pu_2: { mulaiMenit: -4 * 1440 - 90, selesaiMenit: -4 * 1440 },
  };
  await semai(P, { program: { poin: poin({ abstrakHari: 3 }) }, pertemuan, peserta: [{ uid: "jh1" }, { uid: "jh2" }] });
  assert.ok(Date.now() - sekarang < 60 * MENIT);
  assert.deepEqual(await manual(fasil, P, "A_pu_1", "jh1"), { status: "berhasil", poin: 10 });
  await diTolak(manual(fasil, P, "A_pu_2", "jh2"), "failed-precondition", "Batas waktu mengubah kehadiran sudah lewat.", "4 hari dengan abstrakHari 3");
  assert.deepEqual(await manual(admin, P, "A_pu_2", "jh2"), { status: "berhasil", poin: 10 });
});

// ---------------------------------------------------------------------------------------------
// manual
// ---------------------------------------------------------------------------------------------

test("manual: fasilitator dan admin mencatat hadir; absen manual lengkap dengan jejak, skor dibuat, keluaran sesuai skema", async () => {
  const P = "pr-manual-sukses";
  await semai(P, { peserta: [{ uid: "ms1", nama: "Siti Aminah", kelas: "A" }, { uid: "ms2", nama: "Muhammad Rizky Pratama", kelas: "A" }] });
  const sebelum = Date.now();
  const r = await manual(fasil, P, "A_pu_1", "ms1");
  const sesudah = Date.now();
  keluaranSah("manual", r);
  assert.deepEqual(r, { status: "berhasil", poin: 10 });

  const absen = await alur.baca(`program/${P}/absen/A_pu_1_ms1`);
  assert.deepEqual(
    { ...absen, waktu: undefined, manualPada: undefined },
    {
      uid: "ms1",
      programId: P,
      pertemuanId: "A_pu_1",
      mapel: "pu",
      fase: 1,
      kelasAsal: "A",
      kelasPertemuan: "A",
      lintasKelas: false,
      waktu: undefined,
      poinDasar: 10,
      poinBonus: 0,
      manual: true,
      manualOlehUid: fasil.uid,
      manualPada: undefined,
    },
  );
  for (const kolom of ["waktu", "manualPada"]) {
    assert.ok(ms(absen[kolom]) >= sebelum - 5000 && ms(absen[kolom]) <= sesudah + 5000, `${kolom} dari jam server`);
  }
  assert.deepEqual(S.periksaBentukDokumen("absen", absen, "A_pu_1_ms1"), [], "bentuk absen sah menurut skema");
  assert.equal(absen.nama, undefined, "absen tanpa nama");
  const skor = await alur.baca(`program/${P}/skor/ms1`);
  assert.deepEqual({ ...skor, diperbarui: undefined }, { uid: "ms1", nama: "Siti A.", kelas: "A", poin: 10, hadir: 1, lintas: 0, bonus: 0, abstrak: 0, hadiah: 0, koreksi: 0, diperbarui: undefined });
  assert.ok(skor.diperbarui, "diperbarui dari jam server");
  await periksaSkorKonsisten(P, "ms1");

  // Admin juga bisa; pelaku tercatat; nama tampil "Muhammad R.".
  const r2 = await manual(admin, P, "A_pu_1", "ms2");
  keluaranSah("manual", r2);
  assert.deepEqual(r2, { status: "berhasil", poin: 10 });
  assert.equal((await alur.baca(`program/${P}/absen/A_pu_1_ms2`)).manualOlehUid, admin.uid);
  assert.equal((await alur.baca(`program/${P}/skor/ms2`)).nama, "Muhammad R.");
});

test("manual idempoten: kali kedua sudahAbsen tanpa tulis, juga bila absen dibuat pihak lain; poin tidak bertambah", async () => {
  const P = "pr-manual-ulang";
  await semai(P, { peserta: [{ uid: "mu1" }, { uid: "mu2" }], absen: [{ uid: "mu2", poinDasar: 12, poinBonus: 3 }] });
  const pertama = await manual(fasil, P, "A_pu_1", "mu1");
  assert.equal(pertama.status, "berhasil");
  const sesudahPertama = await keadaan(P);
  const kedua = await manual(admin, P, "A_pu_1", "mu1");
  keluaranSah("manual", kedua);
  assert.deepEqual(kedua, { status: "sudahAbsen", poin: 10 });
  assert.deepEqual(await keadaan(P), sesudahPertama, "tidak ada tulisan pada panggilan kedua");
  assert.equal(sesudahPertama.absen["A_pu_1_mu1"].manualOlehUid, fasil.uid, "jejak pembuat pertama tetap");

  // Absen yang sudah ada (mis. dari absen QR, tanpa jejak manual): tidak ditimpa; poin dasarnya yang dilaporkan.
  const sebelumMu2 = await keadaan(P);
  const lewatQr = await manual(fasil, P, "A_pu_1", "mu2");
  assert.deepEqual(lewatQr, { status: "sudahAbsen", poin: 12 });
  assert.deepEqual(await keadaan(P), sebelumMu2);
  assert.equal(sebelumMu2.absen["A_pu_1_mu2"].manual, undefined);
  await periksaSkorKonsisten(P, "mu1");
  await periksaSkorKonsisten(P, "mu2");
});

test("manual lintas kelas dihitung: kelas peserta beda dari kelas pertemuan menambah poin.lintasKelas dan mencatat lintas di skor", async () => {
  const P = "pr-manual-lintas";
  await semai(P, { program: { poin: poin({ lintasKelas: 3 }) }, peserta: [{ uid: "ml1", kelas: "B" }, { uid: "ml2", kelas: "A" }] });
  const r = await manual(fasil, P, "A_pu_1", "ml1");
  assert.deepEqual(r, { status: "berhasil", poin: 13 });
  const absen = await alur.baca(`program/${P}/absen/A_pu_1_ml1`);
  assert.deepEqual([absen.kelasAsal, absen.kelasPertemuan, absen.lintasKelas, absen.poinDasar], ["B", "A", true, 13]);
  assert.deepEqual(S.periksaBentukDokumen("absen", absen, "A_pu_1_ml1"), []);
  const skor = await alur.baca(`program/${P}/skor/ml1`);
  assert.deepEqual([skor.poin, skor.hadir, skor.lintas, skor.kelas], [13, 1, 1, "B"]);
  // Sekelas: tanpa tambahan.
  assert.deepEqual(await manual(fasil, P, "A_pu_1", "ml2"), { status: "berhasil", poin: 10 });
  // Kelas B ke pertemuan kelas B oleh fasilitator B_pu: sekelas.
  assert.deepEqual(await manual(fasil2, P, "B_pu_1", "ml1"), { status: "berhasil", poin: 10 });
  // Lintas kelas dengan lintasKelas 0 (bawaan kontrak): poin sama dengan hadir.
  const P2 = "pr-manual-lintas0";
  await semai(P2, { peserta: [{ uid: "ml3", kelas: "B" }] });
  assert.deepEqual(await manual(fasil, P2, "A_pu_1", "ml3"), { status: "berhasil", poin: 10 });
  const absen0 = await alur.baca(`program/${P2}/absen/A_pu_1_ml3`);
  assert.equal(absen0.lintasKelas, true, "tetap tercatat lintas");
  await periksaSkorKonsisten(P, "ml1");
  await periksaSkorKonsisten(P2, "ml3");
});

test("manual: sasaran harus peserta diterima program ini dan berkelas (bukan anggota, program lain, menunggu, staf, tanpa kelas)", async () => {
  const P = "pr-manual-sasaran";
  await semai(P, {
    peserta: [
      { uid: "sa-menunggu", status: "menunggu" },
      { uid: "sa-tentor", peran: "tentor" },
      { uid: "sa-fasil", peran: "fasilitator" },
      { uid: "sa-lain", programId: "program-lain" },
      { uid: "sa-tanpa-kelas", kelas: null },
      { uid: "sa-ok" },
    ],
  });
  // `programId` dari peserta menimpa program yang disemai: keanggotaan menunjuk program lain.
  await tulis([["keanggotaan/sa-lain", dokKeanggotaan("sa-lain", { programId: "program-lain" })]]);
  const awal = await keadaan(P);
  for (const uid of ["sa-menunggu", "sa-tentor", "sa-fasil", "sa-lain", "sa-tidak-ada"]) {
    for (const pelaku of [fasil, admin]) await diTolak(manual(pelaku, P, "A_pu_1", uid), "failed-precondition", MSG_BUKAN_PESERTA, `manual ${uid}`);
  }
  await diTolak(manual(fasil, P, "A_pu_1", "sa-tanpa-kelas"), "failed-precondition", MSG_BELUM_KELAS, "manual tanpa kelas");
  await diTolak(manual(admin, P, "A_pu_1", "sa-tanpa-kelas"), "failed-precondition", MSG_BELUM_KELAS, "manual tanpa kelas (admin)");
  assert.deepEqual(await keadaan(P), awal, "tidak ada absen atau skor yang dibuat");
  assert.deepEqual(await manual(fasil, P, "A_pu_1", "sa-ok"), { status: "berhasil", poin: 10 });
});

test("manual: skor yang ada dinaikkan; skor hilang, rusak, atau tidak masuk akal dibangun ulang dari semua sumber (absen, koreksi, abstrak diterima)", async () => {
  const P = "pr-manual-skor";
  const peserta = ["mk-ada", "mk-hilang", "mk-rusak", "mk-negatif", "mk-uji"].map((uid) => ({ uid }));
  await semai(P, {
    peserta,
    absen: ["mk-ada", "mk-hilang", "mk-rusak", "mk-negatif", "mk-uji"].map((uid) => ({ uid, pertemuanId: "A_pu_5", poinDasar: 10, poinBonus: 2 })),
    koreksi: ["mk-hilang", "mk-rusak", "mk-negatif", "mk-uji"].map((uid) => ({ uid, delta: 4 })),
    abstrak: ["mk-hilang", "mk-rusak"].flatMap((uid) => [
      { uid, pertemuanId: "A_pu_5", status: "diterima", poin: 5 },
      { uid, pertemuanId: "A_pu_3", status: "ditolak", poin: 5 },
    ]),
    skor: {
      "mk-hilang": null,
      "mk-rusak": { poin: "banyak", hadir: 1, bonus: 2, koreksi: 4, abstrak: 5 },
      "mk-negatif": { poin: 16, hadir: -1, lintas: 0, bonus: 2, abstrak: 0, koreksi: 4 },
      "mk-uji": { poin: 999, hadir: 77, lintas: 0, bonus: 0, abstrak: 0, koreksi: 0, uji: true },
    },
  });
  for (const uid of ["mk-ada", "mk-hilang", "mk-rusak", "mk-negatif", "mk-uji"]) {
    assert.deepEqual(await manual(fasil, P, "A_pu_1", uid), { status: "berhasil", poin: 10 }, uid);
  }
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/mk-ada`)), { hadir: 2, lintas: 0, bonus: 2, abstrak: 0, koreksi: 0, poin: 22 });
  for (const uid of ["mk-ada", "mk-hilang", "mk-rusak", "mk-negatif"]) await periksaSkorKonsisten(P, uid);
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/mk-hilang`)), { hadir: 2, lintas: 0, bonus: 2, abstrak: 5, koreksi: 4, poin: 20 + 2 + 5 + 4 });
  const skorUji = await alur.baca(`program/${P}/skor/mk-uji`);
  assert.equal(skorUji.uji, true, "skor contoh yang masuk akal dinaikkan bertahap dan tetap bertanda uji");
  assert.deepEqual([skorUji.hadir, skorUji.poin], [78, 1009]);
  for (const uid of ["mk-ada", "mk-hilang", "mk-rusak", "mk-negatif"]) {
    const s = await alur.baca(`program/${P}/skor/${uid}`);
    assert.deepEqual(S.periksaBentukDokumen("skor", s, uid), [], `${uid}: bentuk sah`);
  }
});

test("manual: abstrak yang sudah diterima untuk pertemuan itu menolak hadir manual (satu pertemuan, satu jenis poin; A-108); diajukan, ditolak, dan pertemuan lain tidak menghalangi", async () => {
  const P = "pr-manual-abstrak";
  const MSG_ABSTRAK = "Abstrak peserta ini sudah diterima untuk pertemuan ini. Tolak abstraknya dulu bila peserta ternyata hadir.";
  await semai(P, {
    peserta: ["ma-terima", "ma-ajukan", "ma-tolak", "ma-lain", "ma-lama"].map((uid) => ({ uid })),
    abstrak: [
      { uid: "ma-terima", pertemuanId: "A_pu_5", status: "diterima", poin: 5 },
      { uid: "ma-ajukan", pertemuanId: "A_pu_5", status: "diajukan", poin: 0 },
      { uid: "ma-tolak", pertemuanId: "A_pu_5", status: "ditolak", poin: 0 },
      { uid: "ma-lain", pertemuanId: "A_pu_3", status: "diterima", poin: 5 },
      // Data lama dari sebelum aturan ini: hadir DAN abstrak diterima untuk pertemuan yang sama. Dibiarkan, tetap idempoten.
      { uid: "ma-lama", pertemuanId: "A_pu_5", status: "diterima", poin: 5 },
    ],
    absen: [{ uid: "ma-lama", pertemuanId: "A_pu_5" }],
  });
  const sebelum = await keadaan(P);
  assert.deepEqual(hitungan(sebelum.skor["ma-terima"]), { hadir: 0, lintas: 0, bonus: 0, abstrak: 5, koreksi: 0, poin: 5 });

  // Fasilitator slot (dalam jendela: A_pu_5 selesai 2 hari lalu) maupun admin sama-sama ditolak, tanpa satu tulisan pun.
  for (const [nama, pelaku] of [["fasilitator", fasil], ["admin", admin]]) {
    await diTolak(manual(pelaku, P, "A_pu_5", "ma-terima"), "failed-precondition", MSG_ABSTRAK, nama);
  }
  assert.deepEqual(await keadaan(P), sebelum, "penolakan tidak menulis absen maupun skor");
  assert.equal(await alur.baca(`program/${P}/absen/A_pu_5_ma-terima`), undefined);
  await periksaSkorKonsisten(P, "ma-terima");

  // Abstrak yang belum diputuskan atau ditolak tidak menghalangi hadir.
  for (const uid of ["ma-ajukan", "ma-tolak"]) {
    assert.deepEqual(await manual(fasil, P, "A_pu_5", uid), { status: "berhasil", poin: 10 }, uid);
    assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/${uid}`)), { hadir: 1, lintas: 0, bonus: 0, abstrak: 0, koreksi: 0, poin: 10 }, uid);
  }
  // Abstrak diterima untuk pertemuan LAIN tidak menghalangi: dua pertemuan, dua poin.
  assert.deepEqual(await manual(fasil, P, "A_pu_5", "ma-lain"), { status: "berhasil", poin: 10 });
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/ma-lain`)), { hadir: 1, lintas: 0, bonus: 0, abstrak: 5, koreksi: 0, poin: 15 });
  // ma-terima sendiri tetap bisa hadir di pertemuan lain yang abstraknya tidak ada.
  assert.deepEqual(await manual(fasil, P, "A_pu_1", "ma-terima"), { status: "berhasil", poin: 10 });
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/ma-terima`)), { hadir: 1, lintas: 0, bonus: 0, abstrak: 5, koreksi: 0, poin: 15 });
  // Data lama: absen sudah ada, jadi jawabannya tetap sudahAbsen (bukan galat) dan skor tidak berubah.
  assert.deepEqual(await manual(fasil, P, "A_pu_5", "ma-lama"), { status: "sudahAbsen", poin: 10 });
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/ma-lama`)), hitungan(sebelum.skor["ma-lama"]));
  for (const uid of ["ma-terima", "ma-ajukan", "ma-tolak", "ma-lain", "ma-lama"]) await periksaSkorKonsisten(P, uid);
});

test("manual setelah abstrak diterima: jalan keluarnya menolak abstrak dulu; sesudah itu hadir tercatat dan poin abstrak sudah dicabut (10, bukan 15)", async () => {
  const P = "pr-manual-abstrak-tolak";
  await semai(P, { peserta: [{ uid: "mt-1" }], abstrak: [{ uid: "mt-1", pertemuanId: "A_pu_5", status: "diajukan", poin: 0 }] });
  const tinjau = (status) => fasil.panggil("kelolaAbstrak", { aksi: "tinjau", programId: P, pertemuanId: "A_pu_5", uid: "mt-1", status });
  assert.deepEqual(await tinjau("diterima"), { poin: 5 });
  await diTolak(manual(fasil, P, "A_pu_5", "mt-1"), "failed-precondition", undefined, "sesudah diterima");
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/mt-1`)), { hadir: 0, lintas: 0, bonus: 0, abstrak: 5, koreksi: 0, poin: 5 }, "tetap 5, tidak pernah 15");
  assert.deepEqual(await tinjau("ditolak"), { poin: 0 });
  assert.deepEqual(await manual(fasil, P, "A_pu_5", "mt-1"), { status: "berhasil", poin: 10 });
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/mt-1`)), { hadir: 1, lintas: 0, bonus: 0, abstrak: 0, koreksi: 0, poin: 10 });
  await periksaSkorKonsisten(P, "mt-1");
  // Arah sebaliknya (A-80): sesudah hadir, abstrak tidak bisa diterima lagi.
  await diTolak(tinjau("diterima"), "failed-precondition", "Peserta ini sudah hadir di pertemuan ini, jadi abstraknya tidak perlu diterima.", "A-80");
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/mt-1`)), { hadir: 1, lintas: 0, bonus: 0, abstrak: 0, koreksi: 0, poin: 10 });
});

test("balapan: hadir manual dan penerimaan abstrak serentak untuk peserta dan pertemuan yang sama tidak pernah sama-sama lolos (poin 10 atau 5, tidak 15)", async () => {
  const menang = { manual: 0, abstrak: 0 };
  for (let ronde = 0; ronde < 6; ronde++) {
    const P = `pr-balap-abstrak-${ronde}`;
    const uid = `ba-${ronde}`;
    await semai(P, { peserta: [{ uid }], abstrak: [{ uid, pertemuanId: "A_pu_5", status: "diajukan", poin: 0 }] });
    const terima = () => admin.panggil("kelolaAbstrak", { aksi: "tinjau", programId: P, pertemuanId: "A_pu_5", uid, status: "diterima" });
    const urut = ronde % 2 === 0 ? [() => manual(fasil, P, "A_pu_5", uid), terima] : [terima, () => manual(fasil, P, "A_pu_5", uid)];
    const hasil = await Promise.allSettled(urut.map((f) => f()));
    const [hManual, hAbstrak] = ronde % 2 === 0 ? hasil : [hasil[1], hasil[0]];
    for (const h of hasil) {
      if (h.status === "rejected") assert.ok(["aborted", "failed-precondition"].includes(kodeGalat(h)), `ronde ${ronde}: galat sah: ${h.reason}`);
    }
    const absen = await alur.baca(`program/${P}/absen/A_pu_5_${uid}`);
    const abstrak = await alur.baca(`program/${P}/abstrak/A_pu_5_${uid}`);
    const skor = await periksaSkorKonsisten(P, uid);
    assert.ok(!(absen !== undefined && abstrak.status === "diterima"), `ronde ${ronde}: hadir dan abstrak diterima tidak boleh dua-duanya`);
    assert.ok([0, 5, 10].includes(skor.poin), `ronde ${ronde}: poin ${skor.poin}`);
    assert.equal(skor.poin, (absen !== undefined ? 10 : 0) + (abstrak.status === "diterima" ? 5 : 0), `ronde ${ronde}`);
    if (hManual.status === "fulfilled") {
      assert.deepEqual(hManual.value, { status: "berhasil", poin: 10 });
      assert.notEqual(absen, undefined);
      menang.manual += 1;
    }
    if (hAbstrak.status === "fulfilled") {
      assert.equal(abstrak.status, "diterima");
      menang.abstrak += 1;
    }
    assert.ok(!(hManual.status === "fulfilled" && hAbstrak.status === "fulfilled"), `ronde ${ronde}: paling banyak satu pemenang`);
  }
  assert.ok(menang.manual + menang.abstrak >= 1, `setidaknya satu ronde punya pemenang: ${JSON.stringify(menang)}`);
});

// ---------------------------------------------------------------------------------------------
// bonus
// ---------------------------------------------------------------------------------------------

test("bonus: batas 0..bonusMaks program; nilai tak sah (negatif, pecahan, NaN, teks, null, di atas batas) ditolak dengan pesan kontrak tanpa menulis apa pun", async () => {
  const P = "pr-bonus-nilai";
  await semai(P, { peserta: [{ uid: "bn1" }, { uid: "bn2" }], absen: [{ uid: "bn1" }, { uid: "bn2" }] });
  const awal = await keadaan(P);
  const pesan = "Bonus harus bilangan bulat 0 sampai 5.";
  // NaN dan Infinity tidak bisa dikirim klien Functions (galat sisi klien); di kawat JSON keduanya menjadi null, yang dicakup di sini.
  const nilaiBuruk = [6, 7, 50, 51, 1000, -1, -0.5, 0.5, 2.5, "3", "", null, true, [], {}];
  for (const nilai of nilaiBuruk) {
    for (const pelaku of [fasil, admin]) {
      await diTolak(bonus(pelaku, P, "A_pu_1", [{ uid: "bn1", bonus: nilai }]), "invalid-argument", pesan, `bonus ${JSON.stringify(nilai)}`);
    }
  }
  // Tanpa kunci bonus sama sekali.
  await diTolak(kelola(fasil, { aksi: "bonus", programId: P, pertemuanId: "A_pu_1", daftar: [{ uid: "bn1" }] }), "invalid-argument", pesan, "tanpa nilai");
  // Satu nilai tak sah menolak seluruh permintaan: butir sebelumnya yang sah tidak tertulis.
  await diTolak(bonus(fasil, P, "A_pu_1", [{ uid: "bn1", bonus: 3 }, { uid: "bn2", bonus: 6 }]), "invalid-argument", pesan, "campuran");
  await diTolak(bonus(fasil, P, "A_pu_1", [{ uid: "bn1", bonus: 3 }, { uid: "bn2", bonus: -1 }]), "invalid-argument", pesan, "campuran negatif");
  assert.deepEqual(await keadaan(P), awal, "tidak ada yang berubah");

  // Batas mengikuti pengaturan program: bonusMaks 2 menolak 3 dan menerima 2; bonusMaks 0 hanya menerima 0.
  await semai("pr-bonus-maks2", { program: { poin: poin({ bonusMaks: 2 }) }, peserta: [{ uid: "bn3" }], absen: [{ uid: "bn3" }] });
  await diTolak(bonus(fasil, "pr-bonus-maks2", "A_pu_1", [{ uid: "bn3", bonus: 3 }]), "invalid-argument", "Bonus harus bilangan bulat 0 sampai 2.", "bonusMaks 2");
  assert.deepEqual(await bonus(fasil, "pr-bonus-maks2", "A_pu_1", [{ uid: "bn3", bonus: 2 }]), { diperbarui: 1 });
  await semai("pr-bonus-maks0", { program: { poin: poin({ bonusMaks: 0 }) }, peserta: [{ uid: "bn4" }], absen: [{ uid: "bn4" }] });
  await diTolak(bonus(fasil, "pr-bonus-maks0", "A_pu_1", [{ uid: "bn4", bonus: 1 }]), "invalid-argument", "Bonus harus bilangan bulat 0 sampai 0.", "bonusMaks 0");
  assert.deepEqual(await bonus(fasil, "pr-bonus-maks0", "A_pu_1", [{ uid: "bn4", bonus: 0 }]), { diperbarui: 0 });
  // Batas program 50 (maksimum kontrak): 50 sah, 51 ditolak skema dengan pesan yang sama.
  await semai("pr-bonus-maks50", { program: { poin: poin({ bonusMaks: 50 }) }, peserta: [{ uid: "bn5" }], absen: [{ uid: "bn5" }] });
  assert.deepEqual(await bonus(fasil, "pr-bonus-maks50", "A_pu_1", [{ uid: "bn5", bonus: 50 }]), { diperbarui: 1 });
  await diTolak(bonus(fasil, "pr-bonus-maks50", "A_pu_1", [{ uid: "bn5", bonus: 51 }]), "invalid-argument", "Bonus harus bilangan bulat 0 sampai 50.", "51");
  await periksaSkorKonsisten("pr-bonus-maks50", "bn5");
});

test("bonus: nilai mutlak, idempoten, jejak pelaku; skor konsisten saat naik, turun, dan kembali nol", async () => {
  const P = "pr-bonus-mutlak";
  await semai(P, {
    peserta: [{ uid: "bm1" }, { uid: "bm2" }, { uid: "bm3" }],
    absen: [{ uid: "bm1" }, { uid: "bm2" }, { uid: "bm3" }, { uid: "bm1", pertemuanId: "A_pu_5", poinBonus: 1 }],
    koreksi: [{ uid: "bm1", delta: 4 }],
  });
  const sebelum = Date.now();
  const r = await bonus(fasil, P, "A_pu_1", [{ uid: "bm1", bonus: 5 }, { uid: "bm2", bonus: 0 }, { uid: "bm3", bonus: 3 }]);
  const sesudah = Date.now();
  keluaranSah("bonus", r);
  assert.deepEqual(r, { diperbarui: 2 }, "bm2 sudah 0: tidak berubah");
  const a1 = await alur.baca(`program/${P}/absen/A_pu_1_bm1`);
  assert.deepEqual([a1.poinBonus, a1.bonusOlehUid], [5, fasil.uid]);
  assert.ok(ms(a1.bonusPada) >= sebelum - 5000 && ms(a1.bonusPada) <= sesudah + 5000, "bonusPada dari jam server");
  assert.deepEqual(S.periksaBentukDokumen("absen", a1, "A_pu_1_bm1"), []);
  const a2 = await alur.baca(`program/${P}/absen/A_pu_1_bm2`);
  assert.equal(a2.poinBonus, 0);
  assert.equal(a2.bonusOlehUid, undefined, "yang tidak berubah tidak diberi jejak");
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/bm1`)), { hadir: 2, lintas: 0, bonus: 6, abstrak: 0, koreksi: 4, poin: 20 + 6 + 4 });
  for (const uid of ["bm1", "bm2", "bm3"]) await periksaSkorKonsisten(P, uid);

  // Mengulang permintaan yang sama: tidak ada tulisan sama sekali (bonusPada, skor.diperbarui tetap).
  const tersimpan = await keadaan(P);
  const ulang = await bonus(admin, P, "A_pu_1", [{ uid: "bm1", bonus: 5 }, { uid: "bm2", bonus: 0 }, { uid: "bm3", bonus: 3 }]);
  assert.deepEqual(ulang, { diperbarui: 0 });
  assert.deepEqual(await keadaan(P), tersimpan, "idempoten: keadaan identik, termasuk jejak dan waktu");

  // Admin menurunkan, lalu menaikkan ke batas, lalu mengosongkan: jejak pelaku mengikuti yang terakhir mengubah.
  assert.deepEqual(await bonus(admin, P, "A_pu_1", [{ uid: "bm1", bonus: 1 }]), { diperbarui: 1 });
  let k = await keadaan(P);
  assert.deepEqual([k.absen["A_pu_1_bm1"].poinBonus, k.absen["A_pu_1_bm1"].bonusOlehUid], [1, admin.uid]);
  assert.equal(k.skor.bm1.bonus, 2);
  assert.deepEqual(await bonus(fasil, P, "A_pu_1", [{ uid: "bm1", bonus: 5 }, { uid: "bm3", bonus: 0 }]), { diperbarui: 2 });
  k = await keadaan(P);
  assert.equal(k.skor.bm3.bonus, 0, "turun ke nol mengembalikan poin");
  assert.equal(k.skor.bm3.poin, 10);
  for (const uid of ["bm1", "bm2", "bm3"]) await periksaSkorKonsisten(P, uid);
});

test("bonus: peserta harus sudah absen di pertemuan itu dan masih peserta diterima berkelas; satu potongan semua-atau-tidak", async () => {
  const P = "pr-bonus-syarat";
  await semai(P, {
    peserta: [{ uid: "bs-ok" }, { uid: "bs-belum" }, { uid: "bs-menunggu", status: "menunggu" }, { uid: "bs-tanpa-kelas", kelas: null }, { uid: "bs-tentor", peran: "tentor" }],
    absen: [{ uid: "bs-ok" }, { uid: "bs-menunggu" }, { uid: "bs-tanpa-kelas" }, { uid: "bs-tentor" }, { uid: "bs-belum", pertemuanId: "A_pu_5" }],
  });
  const awal = await keadaan(P);
  await diTolak(bonus(fasil, P, "A_pu_1", [{ uid: "bs-belum", bonus: 2 }]), "failed-precondition", MSG_BELUM_ABSEN, "belum absen di pertemuan ini (absen hanya di pertemuan lain)");
  await diTolak(bonus(fasil, P, "A_pu_1", [{ uid: "bs-tidak-ada", bonus: 2 }]), "failed-precondition", MSG_BUKAN_PESERTA, "bukan anggota");
  await diTolak(bonus(fasil, P, "A_pu_1", [{ uid: "bs-menunggu", bonus: 2 }]), "failed-precondition", MSG_BUKAN_PESERTA, "menunggu");
  await diTolak(bonus(fasil, P, "A_pu_1", [{ uid: "bs-tentor", bonus: 2 }]), "failed-precondition", MSG_BUKAN_PESERTA, "tentor");
  await diTolak(bonus(fasil, P, "A_pu_1", [{ uid: "bs-tanpa-kelas", bonus: 2 }]), "failed-precondition", MSG_BELUM_KELAS, "tanpa kelas");
  // Satu potongan: butir sah di depan tidak tertulis bila butir berikutnya gagal.
  await diTolak(bonus(fasil, P, "A_pu_1", [{ uid: "bs-ok", bonus: 4 }, { uid: "bs-belum", bonus: 2 }]), "failed-precondition", MSG_BELUM_ABSEN, "campuran sah dan belum absen");
  await diTolak(bonus(admin, P, "A_pu_1", [{ uid: "bs-ok", bonus: 4 }, { uid: "bs-menunggu", bonus: 1 }]), "failed-precondition", MSG_BUKAN_PESERTA, "campuran sah dan menunggu");
  assert.deepEqual(await keadaan(P), awal, "tidak ada yang berubah");
  assert.deepEqual(await bonus(fasil, P, "A_pu_1", [{ uid: "bs-ok", bonus: 4 }]), { diperbarui: 1 });
});

test("bonus: 25 peserta = dua potongan; potongan sebelum galat tertulis, potongan yang gagal utuh tidak tertulis, sesudahnya tidak disentuh; galat dilempar", async () => {
  const P = "pr-bonus-potongan";
  const uid = (n) => `bp${String(n).padStart(2, "0")}`;
  const semua = Array.from({ length: 25 }, (_, i) => uid(i + 1));
  // bp23 tidak punya absen: potongan kedua (peserta 21..25) gagal.
  await semai(P, { peserta: semua.map((u) => ({ uid: u })), absen: semua.filter((u) => u !== uid(23)).map((u) => ({ uid: u })) });
  const awal = await keadaan(P);
  await diTolak(bonus(fasil, P, "A_pu_1", semua.map((u) => ({ uid: u, bonus: 2 }))), "failed-precondition", MSG_BELUM_ABSEN, "potongan kedua gagal");
  const k = await keadaan(P);
  for (const u of semua.slice(0, 20)) assert.equal(k.absen[`A_pu_1_${u}`].poinBonus, 2, `${u}: potongan pertama tertulis`);
  for (const u of semua.slice(20).filter((x) => x !== uid(23))) assert.deepEqual(k.absen[`A_pu_1_${u}`], awal.absen[`A_pu_1_${u}`], `${u}: potongan yang gagal tidak tertulis sebagian`);
  for (const u of semua.slice(0, 20)) await periksaSkorKonsisten(P, u);
  for (const u of semua.slice(20).filter((x) => x !== uid(23))) assert.deepEqual(k.skor[u], awal.skor[u], `${u}: skor tidak berubah`);
  // Mengulang setelah perbaikan menyelesaikan sisanya (nilai mutlak): potongan pertama tidak berubah lagi.
  await tulis([[`program/${P}/absen/A_pu_1_${uid(23)}`, dokAbsen(P, { uid: uid(23) })], [`program/${P}/skor/${uid(23)}`, dokSkor(uid(23), { poin: 10, hadir: 1 })]]);
  assert.deepEqual(await bonus(fasil, P, "A_pu_1", semua.map((u) => ({ uid: u, bonus: 2 }))), { diperbarui: 5 });
  for (const u of semua) await periksaSkorKonsisten(P, u);
});

test("bonus: 100 peserta campuran (lima potongan) dengan nilai berbeda; diperbarui menghitung yang berubah; mengulang 0; skor semua konsisten", async () => {
  const P = "pr-bonus-seratus";
  const uid = (n) => `bj${String(n).padStart(3, "0")}`;
  const semua = Array.from({ length: 100 }, (_, i) => uid(i + 1));
  const bonusAwal = (n) => (n % 4 === 0 ? 2 : 0);
  const bonusBaru = (n) => (n * 7) % 6;
  await semai(P, {
    peserta: semua.map((u) => ({ uid: u, kelas: Number(u.slice(2)) % 2 === 0 ? "A" : "B" })),
    absen: semua.map((u, i) => ({ uid: u, poinBonus: bonusAwal(i + 1), lintas: (i + 1) % 2 === 1 })),
    koreksi: semua.filter((_, i) => i % 9 === 0).map((u) => ({ uid: u, delta: 3 })),
  });
  const harapanBerubah = semua.filter((_, i) => bonusAwal(i + 1) !== bonusBaru(i + 1)).length;
  const r = await bonus(fasil, P, "A_pu_1", semua.map((u, i) => ({ uid: u, bonus: bonusBaru(i + 1) })));
  keluaranSah("bonus", r);
  assert.deepEqual(r, { diperbarui: harapanBerubah });
  for (const [i, u] of semua.entries()) {
    assert.equal((await alur.baca(`program/${P}/absen/A_pu_1_${u}`)).poinBonus, bonusBaru(i + 1), `${u}: bonus tersimpan`);
  }
  for (const u of semua) await periksaSkorKonsisten(P, u);
  const tersimpan = await keadaan(P);
  assert.deepEqual(await bonus(admin, P, "A_pu_1", semua.map((u, i) => ({ uid: u, bonus: bonusBaru(i + 1) }))), { diperbarui: 0 });
  assert.deepEqual(await keadaan(P), tersimpan, "idempoten untuk seluruh daftar");
});

test("bonus: duplikat uid ditolak ('Daftar memuat duplikat.') sebelum menulis; lebih dari 100 butir ditolak", async () => {
  const P = "pr-bonus-duplikat";
  await semai(P, { peserta: [{ uid: "bd1" }, { uid: "bd2" }], absen: [{ uid: "bd1" }, { uid: "bd2" }] });
  const awal = await keadaan(P);
  await diTolak(bonus(fasil, P, "A_pu_1", [{ uid: "bd1", bonus: 1 }, { uid: "bd2", bonus: 2 }, { uid: "bd1", bonus: 3 }]), "invalid-argument", "Daftar memuat duplikat.", "uid ganda");
  await diTolak(bonus(admin, P, "A_pu_1", [{ uid: "bd1", bonus: 1 }, { uid: "bd1", bonus: 1 }]), "invalid-argument", "Daftar memuat duplikat.", "uid ganda sama nilai");
  const banyak = Array.from({ length: 101 }, (_, i) => ({ uid: `bx${i}`, bonus: 1 }));
  await diTolak(bonus(fasil, P, "A_pu_1", banyak), "invalid-argument", undefined, "101 butir");
  assert.deepEqual(await keadaan(P), awal, "tidak ada yang berubah");
});

test("bonus: skor yang hilang, rusak, atau tidak konsisten dengan bonus tersimpan dipulihkan dengan membangun ulang (bukan gagal)", async () => {
  const P = "pr-bonus-pulih";
  const u = ["bh-hilang", "bh-rusak", "bh-turun", "bh-pecahan"];
  await semai(P, {
    peserta: u.map((uid) => ({ uid })),
    absen: [
      { uid: "bh-hilang" },
      { uid: "bh-rusak" },
      { uid: "bh-turun", poinBonus: 4 },
      { uid: "bh-turun", pertemuanId: "A_pu_5" },
      { uid: "bh-pecahan", poinBonus: 2 },
    ],
    koreksi: [{ uid: "bh-hilang", delta: 6 }],
    abstrak: [{ uid: "bh-rusak", pertemuanId: "A_pu_5", status: "diterima", poin: 5 }],
    skor: {
      "bh-hilang": null,
      "bh-rusak": { poin: "x", hadir: "1" },
      // Skor mengira bonus 0 padahal absen menyimpan 4: menurunkan bonus ke 0 membuat bonus skor negatif (RangeError) -> bangun ulang.
      "bh-turun": { poin: 14, hadir: 1, bonus: 0 },
      // Hitungan pecahan: tidak masuk akal -> bangun ulang.
      "bh-pecahan": { poin: 12.5, hadir: 1, bonus: 2 },
    },
  });
  const r = await bonus(fasil, P, "A_pu_1", [{ uid: "bh-hilang", bonus: 3 }, { uid: "bh-rusak", bonus: 2 }, { uid: "bh-turun", bonus: 0 }, { uid: "bh-pecahan", bonus: 1 }]);
  assert.deepEqual(r, { diperbarui: 4 });
  for (const uid of u) await periksaSkorKonsisten(P, uid);
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/bh-hilang`)), { hadir: 1, lintas: 0, bonus: 3, abstrak: 0, koreksi: 6, poin: 10 + 3 + 6 });
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/bh-turun`)), { hadir: 2, lintas: 0, bonus: 0, abstrak: 0, koreksi: 0, poin: 20 });
});

// ---------------------------------------------------------------------------------------------
// hapusHadir
// ---------------------------------------------------------------------------------------------

test("hapusHadir: absen dihapus dan poin dasar serta bonus kembali tepat; idempoten ({dihapus: false}); sumber lain tidak tersentuh", async () => {
  const P = "pr-hapus";
  await semai(P, {
    program: { poin: poin({ lintasKelas: 3 }) },
    peserta: [{ uid: "hh1" }, { uid: "hh2", kelas: "B" }],
    absen: [
      { uid: "hh1", poinDasar: 10, poinBonus: 4 },
      { uid: "hh1", pertemuanId: "A_pu_5", poinDasar: 10, poinBonus: 1 },
      { uid: "hh2", poinDasar: 13, poinBonus: 2, lintas: true },
      { uid: "hh2", pertemuanId: "B_pu_1", poinDasar: 10 },
    ],
    koreksi: [{ uid: "hh1", delta: 5 }],
    abstrak: [{ uid: "hh1", pertemuanId: "A_pu_3", status: "diterima", poin: 5 }],
  });
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/hh1`)), { hadir: 2, lintas: 0, bonus: 5, abstrak: 5, koreksi: 5, poin: 20 + 5 + 5 + 5 });
  const r = await hapusHadir(fasil, P, "A_pu_1", "hh1");
  keluaranSah("hapusHadir", r);
  assert.deepEqual(r, { dihapus: true });
  assert.equal(await alur.baca(`program/${P}/absen/A_pu_1_hh1`), undefined, "absen terhapus");
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/hh1`)), { hadir: 1, lintas: 0, bonus: 1, abstrak: 5, koreksi: 5, poin: 10 + 1 + 5 + 5 }, "poin dasar 10 dan bonus 4 kembali");
  await periksaSkorKonsisten(P, "hh1");

  // Idempoten.
  const tersimpan = await keadaan(P);
  const ulang = await hapusHadir(admin, P, "A_pu_1", "hh1");
  keluaranSah("hapusHadir", ulang);
  assert.deepEqual(ulang, { dihapus: false });
  assert.deepEqual(await keadaan(P), tersimpan, "panggilan kedua tidak menulis");

  // Lintas kelas: hitungan lintas ikut berkurang.
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/hh2`)), { hadir: 2, lintas: 1, bonus: 2, abstrak: 0, koreksi: 0, poin: 13 + 10 + 2 });
  assert.deepEqual(await hapusHadir(admin, P, "A_pu_1", "hh2"), { dihapus: true });
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/hh2`)), { hadir: 1, lintas: 0, bonus: 0, abstrak: 0, koreksi: 0, poin: 10 });
  await periksaSkorKonsisten(P, "hh2");

  // Menghapus absen terakhir: skor tetap ada dengan angka nol (tidak dihapus).
  assert.deepEqual(await hapusHadir(fasil2, P, "B_pu_1", "hh2"), { dihapus: true });
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/hh2`)), { hadir: 0, lintas: 0, bonus: 0, abstrak: 0, koreksi: 0, poin: 0 });
});

test("hapusHadir: hasil hitungan tidak konsisten dan skor hilang atau rusak dipulihkan dengan membangun ulang dari sumber yang tersisa", async () => {
  const P = "pr-hapus-pulih";
  const u = ["hp-turun", "hp-hilang", "hp-rusak", "hp-kosong"];
  await semai(P, {
    peserta: u.map((uid) => ({ uid })),
    absen: [
      { uid: "hp-turun", poinDasar: 10, poinBonus: 4 },
      { uid: "hp-turun", pertemuanId: "A_pu_5", poinBonus: 1 },
      { uid: "hp-hilang", poinBonus: 2 },
      { uid: "hp-hilang", pertemuanId: "A_pu_5" },
      { uid: "hp-rusak", poinBonus: 3 },
      { uid: "hp-rusak", pertemuanId: "A_pu_5" },
      { uid: "hp-kosong", poinBonus: 3 },
    ],
    koreksi: [{ uid: "hp-hilang", delta: 7 }],
    skor: {
      // Skor mengira bonus total 1 padahal absen yang dihapus menyimpan 4: hapusAbsen -> bonus negatif (RangeError) -> bangun ulang.
      "hp-turun": { poin: 31, hadir: 2, bonus: 1 },
      "hp-hilang": null,
      "hp-rusak": { poin: null, hadir: "2" },
      // Satu-satunya absen dihapus, skor tidak ada: tidak ada sumber, jadi tidak ada skor yang dibuat.
      "hp-kosong": null,
    },
  });
  for (const uid of u) assert.deepEqual(await hapusHadir(fasil, P, "A_pu_1", uid), { dihapus: true }, uid);
  for (const uid of u) await periksaSkorKonsisten(P, uid);
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/hp-turun`)), { hadir: 1, lintas: 0, bonus: 1, abstrak: 0, koreksi: 0, poin: 11 });
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/hp-hilang`)), { hadir: 1, lintas: 0, bonus: 0, abstrak: 0, koreksi: 7, poin: 17 });
  assert.equal(await alur.baca(`program/${P}/skor/hp-kosong`), undefined, "tanpa sumber dan tanpa skor lama: tidak ada skor");
});

test("hapusHadir: peserta tanpa kelas ditolak; tanpa absen menjawab {dihapus: false} tanpa memeriksa keanggotaan", async () => {
  const P = "pr-hapus-sasaran";
  await semai(P, {
    peserta: [{ uid: "hs-tanpa-kelas", kelas: null }, { uid: "hs-ok" }],
    absen: [{ uid: "hs-tanpa-kelas" }, { uid: "hs-ok" }],
  });
  const awal = await keadaan(P);
  await diTolak(hapusHadir(admin, P, "A_pu_1", "hs-tanpa-kelas"), "failed-precondition", MSG_BELUM_KELAS, "tanpa kelas dengan absen");
  assert.deepEqual(await keadaan(P), awal);
  assert.deepEqual(await hapusHadir(fasil, P, "A_pu_1", "orang-tak-dikenal"), { dihapus: false }, "tidak ada absen: tidak ada yang diubah");
  assert.deepEqual(await hapusHadir(fasil, P, "A_pu_5", "hs-ok"), { dihapus: false }, "absen hanya di pertemuan lain");
  assert.deepEqual(await keadaan(P), awal);
  assert.deepEqual(await hapusHadir(fasil, P, "A_pu_1", "hs-ok"), { dihapus: true });
});

test("hapusHadir: hadir orang yang bukan peserta lagi bisa dihapus tanpa menyentuh skor, dan tidak dihitung lagi bila ia diterima kembali (A-215)", async () => {
  const P = "pr-hapus-bukan-peserta";
  const uid = "hb-dikeluarkan";
  const contoh = fixtureSah("pendaftar", "peserta dewasa gap year, diterima berkelas").data;
  await semai(P, {
    program: { jumlahPendaftar: 1 },
    peserta: [{ uid, nama: "Tono Wijaya" }, { uid: "hb-menunggu", status: "menunggu" }],
    absen: [{ uid, poinBonus: 3 }, { uid, pertemuanId: "A_pu_5" }, { uid: "hb-menunggu" }],
  });
  await tulis([[`program/${P}/pendaftar/${uid}`, { ...contoh, uid, email: `${uid}@contoh.id`, programId: P, kelas: "A", fotoPath: `foto/${P}/${uid}/formal`, data: { ...contoh.data, nama: "Tono Wijaya" } }]]);
  const putuskan = (keputusan) => admin.panggil("kelolaPendaftar", { aksi: "putuskan", programId: P, keputusan: [{ uid, ...keputusan }] });

  assert.deepEqual((await putuskan({ status: "ditolak" })).hasil, [{ uid, ok: true, peringatan: "Orang ini punya absen." }]);
  assert.equal(await alur.baca(`program/${P}/skor/${uid}`), undefined, "penolakan menghapus skornya");
  const r = await hapusHadir(fasil, P, "A_pu_1", uid);
  assert.deepEqual(r, { dihapus: true });
  keluaranSah("hapusHadir", r);
  assert.deepEqual(await hapusHadir(fasil, P, "A_pu_1", "hb-menunggu"), { dihapus: true }, "pendaftarannya kembali menunggu");
  const sesudah = await keadaan(P);
  assert.deepEqual(Object.keys(sesudah.absen), [`A_pu_5_${uid}`]);
  assert.deepEqual(sesudah.skor, {}, "tidak ada skor yang dibuat");
  assert.deepEqual(await hapusHadir(fasil, P, "A_pu_1", uid), { dihapus: false }, "idempoten");

  assert.equal((await putuskan({ status: "diterima", kelas: "A" })).hasil[0].ok, true);
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/${uid}`)), { hadir: 1, lintas: 0, bonus: 0, abstrak: 0, koreksi: 0, poin: 10 });
  await periksaSkorKonsisten(P, uid);
});

// ---------------------------------------------------------------------------------------------
// cariPeserta
// ---------------------------------------------------------------------------------------------

test("cariPeserta: peserta sekelas dengan nama tampil yang sama dibedakan, sedangkan namanya di skor tetap (A-215)", async () => {
  const P = "pr-cari-kembar";
  await semai(P, {
    peserta: [{ uid: "k1", nama: "Alya Rahmawati" }, { uid: "k2", nama: "Alya Ramadhani" }, { uid: "k3", nama: "Alya Rizky", kelas: "B" }],
    absen: [{ uid: "k1" }],
  });
  const r = await cari(fasil, P, "Alya R.");
  keluaranSah("cariPeserta", r);
  assert.deepEqual(r.hasil, [
    { uid: "k3", nama: "Alya R.", kelas: "B" },
    { uid: "k1", nama: "Alya Rah.", kelas: "A" },
    { uid: "k2", nama: "Alya Ram.", kelas: "A" },
  ]);
  assert.equal((await alur.baca(`program/${P}/skor/k1`)).nama, "Alya R.");
});

test("cariPeserta: awalan NAMA TAMPIL (bukan nama lengkap), tanpa beda huruf besar-kecil dan aksen; hanya peserta diterima berkelas program ini; urut nama", async () => {
  const P = "pr-cari";
  await semai(P, {
    peserta: [
      { uid: "c01", nama: "Siti Aminah" },
      { uid: "c02", nama: "Sinta Dewi", kelas: "B" },
      { uid: "c03", nama: "Siti Rahma", status: "menunggu" },
      { uid: "c04", nama: "Siti Nurhaliza", peran: "tentor" },
      { uid: "c05", nama: "Siti Lestari", kelas: null },
      { uid: "c06", nama: "Budi Santoso" },
      { uid: "c07", nama: "Éka Putri", kelas: "B" },
      { uid: "c08", nama: "siti binti" },
      { uid: "c09", nama: "Siti Fasilitator", peran: "fasilitator" },
    ],
  });
  await tulis([["keanggotaan/c10", dokKeanggotaan("c10", { programId: "program-lain", nama: "Siti Zahra" })]]);
  const cariHasil = async (kueri, pelaku = fasil) => {
    const r = await cari(pelaku, P, kueri);
    keluaranSah("cariPeserta", r);
    return r.hasil;
  };
  assert.deepEqual(await cariHasil("si"), [
    { uid: "c02", nama: "Sinta D.", kelas: "B" },
    { uid: "c01", nama: "Siti A.", kelas: "A" },
    { uid: "c08", nama: "siti B.", kelas: "A" },
  ]);
  assert.deepEqual((await cariHasil("SITI")).map((h) => h.uid), ["c01", "c08"], "tanpa beda huruf besar-kecil");
  assert.deepEqual((await cariHasil("siti a")).map((h) => h.uid), ["c01"]);
  assert.deepEqual((await cariHasil("Siti A.")).map((h) => h.uid), ["c01"]);
  assert.deepEqual((await cariHasil("siti   a")).map((h) => h.uid), ["c01"], "spasi dipadatkan");
  assert.deepEqual(await cariHasil("siti am"), [], "'siti am' bukan awalan nama tampil 'Siti A.': nama lengkap tidak bocor");
  assert.deepEqual(await cariHasil("aminah"), [], "bukan awalan");
  assert.deepEqual((await cariHasil("eka")).map((h) => h.uid), ["c07"], "tanpa aksen");
  assert.deepEqual((await cariHasil("éka")).map((h) => h.uid), ["c07"]);
  assert.deepEqual((await cariHasil("  budi  ")).map((h) => h.uid), ["c06"], "tepi dipangkas");
  assert.deepEqual(await cariHasil("zahra"), [], "peserta program lain tidak ikut");
  assert.deepEqual(await cariHasil("siti r"), [], "menunggu tidak ikut");
  assert.deepEqual(await cariHasil("siti n"), [], "tentor tidak ikut");
  assert.deepEqual(await cariHasil("siti l"), [], "tanpa kelas tidak ikut");
  assert.deepEqual(await cariHasil("siti f"), [], "fasilitator tidak ikut");
  assert.deepEqual((await cariHasil("si", admin)).map((h) => h.uid), ["c02", "c01", "c08"], "admin sama dengan fasilitator");
  assert.deepEqual((await cariHasil("si", fasil2)).map((h) => h.uid), ["c02", "c01", "c08"], "fasilitator slot lain pada program yang sama");
  assert.deepEqual(await cariHasil("si"), await cariHasil("si"), "hanya baca: mengulang memberi hasil yang sama");

  // Kueri minimal 2 karakter SETELAH dipangkas.
  for (const kueri of ["s", " s", "s ", "  ", " \t "]) {
    await diTolak(cari(fasil, P, kueri), "invalid-argument", "Kata kunci pencarian minimal 2 karakter.", `kueri ${JSON.stringify(kueri)}`);
  }
  assert.deepEqual(await cariHasil("zz"), [], "tanpa hasil: larik kosong");
});

test("cariPeserta: tampilNama lengkap membuka pencarian nama lengkap; maksimal 20 hasil urut nama", async () => {
  const P = "pr-cari-lengkap";
  const peserta = [{ uid: "cl0", nama: "Siti Aminah" }, ...Array.from({ length: 30 }, (_, i) => ({ uid: `cm${String(i).padStart(2, "0")}`, nama: `Maya Uji${String(i).padStart(2, "0")}` }))];
  await semai(P, { program: { tampilNama: "lengkap" }, peserta });
  const lengkap = await cari(fasil, P, "siti am");
  assert.deepEqual(lengkap.hasil, [{ uid: "cl0", nama: "Siti Aminah", kelas: "A" }]);
  const maya = await cari(admin, P, "maya");
  keluaranSah("cariPeserta", maya);
  assert.equal(maya.hasil.length, 20);
  assert.deepEqual(maya.hasil.map((h) => h.uid), peserta.slice(1, 21).map((p) => p.uid), "20 pertama menurut urutan nama");
  assert.equal(maya.hasil[0].nama, "Maya Uji00");
  // Program singkat: nama panjang hanya terbuka sebagai nama tampil.
  await semai("pr-cari-singkat", { peserta: [{ uid: "cs1", nama: "Muhammad Rizky Pratama" }] });
  assert.deepEqual((await cari(fasil, "pr-cari-singkat", "muhammad")).hasil, [{ uid: "cs1", nama: "Muhammad R.", kelas: "A" }]);
  assert.deepEqual((await cari(fasil, "pr-cari-singkat", "muhammad rizky")).hasil, []);
});

// ---------------------------------------------------------------------------------------------
// koreksi
// ---------------------------------------------------------------------------------------------

test("koreksi: tambah dan kurangi poin dengan alasan; dokumen koreksi dan skor konsisten; alasan dipangkas; keluaran sesuai skema", async () => {
  const P = "pr-koreksi";
  await semai(P, { peserta: [{ uid: "kr1" }], absen: [{ uid: "kr1", poinBonus: 2 }], koreksi: [{ uid: "kr1", delta: 1 }] });
  const sebelum = Date.now();
  const r = await koreksi(admin, P, "kr1", 5, "  Salah catat kehadiran minggu lalu  ", "k-kr-1");
  const sesudah = Date.now();
  keluaranSah("koreksi", r);
  assert.deepEqual(r, { poin: 10 + 2 + 1 + 5 });
  const dok = await alur.baca(`program/${P}/koreksi/k-kr-1`);
  assert.deepEqual({ ...dok, waktu: undefined }, { uid: "kr1", delta: 5, alasan: "Salah catat kehadiran minggu lalu", olehUid: admin.uid, waktu: undefined });
  assert.ok(ms(dok.waktu) >= sebelum - 5000 && ms(dok.waktu) <= sesudah + 5000, "waktu dari jam server");
  assert.deepEqual(S.periksaBentukDokumen("koreksi", dok, "k-kr-1"), []);
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/kr1`)), { hadir: 1, lintas: 0, bonus: 2, abstrak: 0, koreksi: 6, poin: 18 });
  await periksaSkorKonsisten(P, "kr1");

  const r2 = await koreksi(admin2, P, "kr1", -3, "Poin dobel", "k-kr-2");
  keluaranSah("koreksi", r2);
  assert.deepEqual(r2, { poin: 15 });
  assert.equal((await alur.baca(`program/${P}/koreksi/k-kr-2`)).olehUid, admin2.uid);
  await periksaSkorKonsisten(P, "kr1");
  // Batas delta: +1000 dan -1000 sah (yang -1000 hanya bila poin cukup).
  assert.deepEqual(await koreksi(admin, P, "kr1", 1000, "Bonus kegiatan besar", "k-kr-3"), { poin: 1015 });
  assert.deepEqual(await koreksi(admin, P, "kr1", -1000, "Koreksi bonus kegiatan", "k-kr-4"), { poin: 15 });
  await periksaSkorKonsisten(P, "kr1");
});

test("koreksi: skor dibuat bila belum ada (peserta diterima tanpa absen), dengan nama tampil dan kelas dari keanggotaan", async () => {
  const P = "pr-koreksi-baru";
  await semai(P, { peserta: [{ uid: "kb1", nama: "Muhammad Rizky Pratama", kelas: "B" }, { uid: "kb2", nama: "Rani Contoh", kelas: null }] });
  assert.equal(await alur.baca(`program/${P}/skor/kb1`), undefined);
  assert.deepEqual(await koreksi(admin, P, "kb1", 7, "Poin kegiatan relawan", "k-kb-1"), { poin: 7 });
  const skor = await alur.baca(`program/${P}/skor/kb1`);
  assert.deepEqual({ ...skor, diperbarui: undefined }, { uid: "kb1", nama: "Muhammad R.", kelas: "B", poin: 7, hadir: 0, lintas: 0, bonus: 0, abstrak: 0, hadiah: 0, koreksi: 7, diperbarui: undefined });
  assert.deepEqual(S.periksaBentukDokumen("skor", skor, "kb1"), []);
  // Peserta diterima yang belum berkelas boleh dikoreksi; skor.kelas null.
  assert.deepEqual(await koreksi(admin, P, "kb2", 2, "Poin awal", "k-kb-2"), { poin: 2 });
  assert.equal((await alur.baca(`program/${P}/skor/kb2`)).kelas, null);
  // Skor rusak dibangun ulang dengan koreksi baru ikut dihitung.
  const P2 = "pr-koreksi-rusak";
  await semai(P2, { peserta: [{ uid: "kb3" }], absen: [{ uid: "kb3" }], koreksi: [{ uid: "kb3", delta: 3 }], skor: { kb3: { poin: "rusak", hadir: 1 } } });
  assert.deepEqual(await koreksi(admin, P2, "kb3", 4, "Poin tambahan", "k-kb-3"), { poin: 10 + 3 + 4 });
  await periksaSkorKonsisten(P2, "kb3");
});

test("koreksi idempoten: id sama isi sama menjawab {poin, sudah: true} tanpa menulis; id sama isi beda ditolak", async () => {
  const P = "pr-koreksi-idem";
  await semai(P, { peserta: [{ uid: "ki1" }, { uid: "ki2" }], absen: [{ uid: "ki1" }, { uid: "ki2" }] });
  const pertama = await koreksi(admin, P, "ki1", 5, "Salah catat", "k-ki-1");
  assert.deepEqual(pertama, { poin: 15 });
  const tersimpan = await keadaan(P);
  const kedua = await koreksi(admin, P, "ki1", 5, "Salah catat", "k-ki-1");
  keluaranSah("koreksi", kedua);
  assert.deepEqual(kedua, { poin: 15, sudah: true });
  assert.deepEqual(await keadaan(P), tersimpan, "tidak ada tulisan");
  const admin2Ulang = await koreksi(admin2, P, "ki1", 5, "Salah catat", "k-ki-1");
  assert.deepEqual(admin2Ulang, { poin: 15, sudah: true }, "admin lain dengan isi sama juga idempoten; pelaku asli tetap");
  assert.equal((await alur.baca(`program/${P}/koreksi/k-ki-1`)).olehUid, admin.uid);
  // Alasan dengan spasi tepi sama setelah dipangkas.
  assert.deepEqual(await koreksi(admin, P, "ki1", 5, "  Salah catat ", "k-ki-1"), { poin: 15, sudah: true });

  for (const [nama, argumen] of [
    ["delta beda", ["ki1", 6, "Salah catat"]],
    ["alasan beda", ["ki1", 5, "Salah hitung"]],
    ["uid beda", ["ki2", 5, "Salah catat"]],
    ["tanda berlawanan", ["ki1", -5, "Salah catat"]],
  ]) {
    await diTolak(koreksi(admin, P, ...argumen, "k-ki-1"), "already-exists", MSG_ID_KOREKSI, nama);
  }
  assert.deepEqual(await keadaan(P), tersimpan, "isi beda tidak mengubah apa pun");
  await periksaSkorKonsisten(P, "ki1");
  await periksaSkorKonsisten(P, "ki2");
});

test("koreksi: negatif yang membuat poin < 0 ditolak; nol boleh; positif selalu boleh, juga pada poin negatif (A-61)", async () => {
  const P = "pr-koreksi-negatif";
  await semai(P, {
    peserta: [{ uid: "kn1" }, { uid: "kn2" }, { uid: "kn3" }],
    absen: [{ uid: "kn1", poinDasar: 5 }],
    koreksi: [{ uid: "kn2", delta: -10 }],
    skor: { kn2: { poin: -10, koreksi: -10 } },
  });
  const awal = await keadaan(P);
  // kn1 punya 5 poin: -6 ditolak, tidak ada dokumen koreksi.
  await diTolak(koreksi(admin, P, "kn1", -6, "Terlalu besar", "k-kn-1"), "failed-precondition", MSG_KOREKSI_NEGATIF, "kn1 -6");
  assert.equal(await alur.baca(`program/${P}/koreksi/k-kn-1`), undefined, "koreksi yang ditolak tidak meninggalkan dokumen");
  // kn3 tanpa skor dan tanpa sumber: -1 ditolak dan tidak membuat skor.
  await diTolak(koreksi(admin, P, "kn3", -1, "Tidak ada poin", "k-kn-2"), "failed-precondition", MSG_KOREKSI_NEGATIF, "kn3 -1");
  assert.equal(await alur.baca(`program/${P}/skor/kn3`), undefined, "tanpa skor baru");
  // kn2 sudah -10: koreksi negatif lagi ditolak, positif boleh walau tetap negatif.
  await diTolak(koreksi(admin, P, "kn2", -1, "Makin turun", "k-kn-3"), "failed-precondition", MSG_KOREKSI_NEGATIF, "kn2 -1");
  assert.deepEqual(await keadaan(P), awal, "semua penolakan tanpa tulisan");

  assert.deepEqual(await koreksi(admin, P, "kn1", -5, "Tepat ke nol", "k-kn-4"), { poin: 0 }, "tepat nol boleh");
  assert.deepEqual(await koreksi(admin, P, "kn2", 3, "Pulihkan sebagian", "k-kn-5"), { poin: -7 }, "positif pada poin negatif boleh, tetap negatif");
  assert.deepEqual(await koreksi(admin, P, "kn2", 7, "Pulihkan penuh", "k-kn-6"), { poin: 0 });
  assert.deepEqual(await koreksi(admin, P, "kn3", 2, "Poin pertama", "k-kn-7"), { poin: 2 });
  for (const uid of ["kn1", "kn2", "kn3"]) await periksaSkorKonsisten(P, uid);
  // Pengulangan koreksi negatif yang sudah tercatat tetap {sudah: true} walau sekarang akan membuat poin negatif.
  assert.deepEqual(await koreksi(admin, P, "kn1", -5, "Tepat ke nol", "k-kn-4"), { poin: 0, sudah: true });
});

test("koreksi: sasaran harus peserta diterima program ini atau sudah punya skor; bukan anggota, menunggu, staf ditolak", async () => {
  const P = "pr-koreksi-sasaran";
  await semai(P, {
    peserta: [{ uid: "kt-menunggu", status: "menunggu" }, { uid: "kt-tentor", peran: "tentor" }, { uid: "kt-yatim", anggota: false }, { uid: "kt-ok" }],
    skor: { "kt-yatim": { poin: 10, hadir: 1 } },
  });
  const awal = await keadaan(P);
  for (const uid of ["kt-menunggu", "kt-tentor", "kt-tidak-ada"]) {
    await diTolak(koreksi(admin, P, uid, 5, "Salah catat", `k-kt-${uid}`), "failed-precondition", MSG_BUKAN_PESERTA, uid);
  }
  assert.deepEqual(await keadaan(P), awal, "tidak ada koreksi atau skor yang dibuat");
  assert.deepEqual(await koreksi(admin, P, "kt-ok", 5, "Peserta sah", "k-kt-1"), { poin: 5 });
  assert.deepEqual(await koreksi(admin, P, "kt-yatim", 5, "Sudah punya skor", "k-kt-2"), { poin: 15 }, "skor yang ada cukup sebagai bukti anggota");
});

test("koreksi: alasan 3..200 karakter dihitung setelah dipangkas; batas delta ±1000 (A-30)", async () => {
  const P = "pr-koreksi-batas";
  await semai(P, { peserta: [{ uid: "kz1" }] });
  assert.deepEqual(await koreksi(admin, P, "kz1", 1, "abc", "k-kz-1"), { poin: 1 }, "alasan tepat 3");
  assert.deepEqual(await koreksi(admin, P, "kz1", 1, "a".repeat(200), "k-kz-2"), { poin: 2 }, "alasan tepat 200");
  // Skema menghitung panjang mentah (maks 200); spasi tepi lalu dipangkas sebelum disimpan.
  assert.deepEqual(await koreksi(admin, P, "kz1", 1, `  ${"a".repeat(196)}  `, "k-kz-3"), { poin: 3 }, "mentah 200, dipangkas menjadi 196");
  assert.equal((await alur.baca(`program/${P}/koreksi/k-kz-3`)).alasan, "a".repeat(196));
  await diTolak(koreksi(admin, P, "kz1", 1, `  ${"a".repeat(197)}  `, "k-kz-5"), "invalid-argument", undefined, "mentah 201");
  assert.deepEqual(await koreksi(admin, P, "kz1", 1000, "Batas atas", "k-kz-4"), { poin: 1003 });
  await periksaSkorKonsisten(P, "kz1");
});

// ---------------------------------------------------------------------------------------------
// resetCoba
// ---------------------------------------------------------------------------------------------

test("resetCoba: satu uid atau semua di satu pertemuan; menghitung dokumen yang dihapus; mengulang aman; pertemuan lain tidak tersentuh", async () => {
  const P = "pr-reset";
  await semai(P, {
    peserta: [{ uid: "rc1" }, { uid: "rc2" }, { uid: "rc3" }],
    coba: [
      { uid: "rc1" },
      { uid: "rc2" },
      { uid: "rc3" },
      { uid: "rc4" },
      { uid: "rc1", pertemuanId: "A_pu_2" },
      { uid: "rc2", pertemuanId: "B_pu_1" },
    ],
  });
  const r1 = await resetCoba(admin, P, "A_pu_1", "rc1");
  keluaranSah("resetCoba", r1);
  assert.deepEqual(r1, { direset: 1 });
  let k = await keadaan(P);
  assert.deepEqual(Object.keys(k.coba.A_pu_1).sort(), ["rc2", "rc3", "rc4"]);
  assert.deepEqual(Object.keys(k.coba.A_pu_2), ["rc1"], "pertemuan lain tidak tersentuh");
  assert.deepEqual(await resetCoba(admin, P, "A_pu_1", "rc1"), { direset: 0 }, "mengulang aman");
  assert.deepEqual(await resetCoba(admin2, P, "A_pu_1", "tidak-ada"), { direset: 0 }, "uid tanpa dokumen");

  const semua = await resetCoba(admin, P, "A_pu_1");
  keluaranSah("resetCoba", semua);
  assert.deepEqual(semua, { direset: 3 });
  k = await keadaan(P);
  assert.deepEqual(Object.keys(k.coba.A_pu_1), []);
  assert.deepEqual(Object.keys(k.coba.A_pu_2), ["rc1"]);
  assert.deepEqual(Object.keys(k.coba.B_pu_1), ["rc2"]);
  assert.deepEqual(await resetCoba(admin, P, "A_pu_1"), { direset: 0 }, "semua sudah kosong");
  assert.deepEqual(await resetCoba(admin, P, "B_pu_1"), { direset: 1 });
});

test("resetCoba: banyak dokumen (di atas satu batch) terhapus semua; tidak memerlukan jadwal atau jendela waktu", async () => {
  const P = "pr-reset-banyak";
  const uids = Array.from({ length: 450 }, (_, i) => `rb${String(i).padStart(3, "0")}`);
  await semai(P, { coba: [...uids.map((uid) => ({ uid })), { uid: "rb-belum", pertemuanId: "A_pu_2" }, { uid: "rb-tanpa-jadwal", pertemuanId: "A_pu_4" }] });
  assert.deepEqual(await resetCoba(admin, P, "A_pu_1"), { direset: 450 });
  assert.equal((await alur.bacaKoleksi(`program/${P}/pertemuan/A_pu_1/coba`)).length, 0);
  // Pertemuan belum mulai dan pertemuan tanpa jadwal: admin tetap bisa mereset.
  assert.deepEqual(await resetCoba(admin, P, "A_pu_2"), { direset: 1 });
  assert.deepEqual(await resetCoba(admin, P, "A_pu_4", "rb-tanpa-jadwal"), { direset: 1 });
});

// ---------------------------------------------------------------------------------------------
// hitungUlangSkor
// ---------------------------------------------------------------------------------------------

test("hitungUlangSkor: 95 peserta (+5 skor liar) dalam tiga halaman 40, 40, 20; memperbaiki yang rusak, menghapus yang liar, tidak menimpa skor uji; mengulang tanpa tulisan", async () => {
  const P = "pr-hitung";
  const uid = (n) => `hu${String(n).padStart(3, "0")}`;
  const nomor = Array.from({ length: 95 }, (_, i) => i + 1);
  const nama = (n) => `Peserta ${["Alfa", "Beta", "Gama", "Delta", "Epsilon"][n % 5]} ${["Nurul", "Rizky", "Putri"][n % 3]}`;
  const kelasDari = (n) => (n % 2 === 1 ? "A" : "B");
  const peserta = nomor.map((n) => ({ uid: uid(n), nama: nama(n), kelas: kelasDari(n) }));
  const absen = [];
  const koreksiSemai = [];
  const abstrakSemai = [];
  for (const n of nomor) {
    const u = uid(n);
    if (n % 3 === 0) {
      absen.push({ uid: u, pertemuanId: "A_pu_1", poinDasar: 10, poinBonus: n % 6 }, { uid: u, pertemuanId: "B_pu_1", poinDasar: 13, poinBonus: 0, lintas: true });
    }
    if (n % 7 === 0) koreksiSemai.push({ uid: u, delta: 4 });
    if (n % 11 === 0) abstrakSemai.push({ uid: u, pertemuanId: "A_pu_3", status: "diterima", poin: 5 }, { uid: u, pertemuanId: "A_pu_5", status: "ditolak", poin: 5 });
  }
  const sumberUntuk = (u) => ({
    absen: absen.filter((x) => x.uid === u).map((x) => dokAbsen(P, x)),
    koreksi: koreksiSemai.filter((x) => x.uid === u),
    abstrak: abstrakSemai.filter((x) => x.uid === u),
  });
  const punyaSumber = (u) => {
    const sm = sumberUntuk(u);
    return sm.absen.length + sm.koreksi.length + sm.abstrak.length > 0;
  };
  const benar = (n) => {
    const sm = sumberUntuk(uid(n));
    return { ...hitungSkorTes(sm.absen, sm.koreksi, sm.abstrak), nama: S.namaTampil(nama(n), "singkat"), kelas: kelasDari(n) };
  };

  // Skor yang disemai: benar, rusak (kelipatan 5), hilang (n % 4 == 1), nol berisi angka basi, dan skor contoh (uji) dengan atau tanpa sumber.
  const UJI_TANPA_SUMBER = 94;
  const UJI_DENGAN_SUMBER = 93;
  const NOL_BASI = [10, 13, 16];
  assert.ok(!punyaSumber(uid(UJI_TANPA_SUMBER)) && punyaSumber(uid(UJI_DENGAN_SUMBER)) && NOL_BASI.every((n) => !punyaSumber(uid(n))), "penyemaian sesuai maksud");
  const skorSemai = {};
  for (const n of nomor) {
    const u = uid(n);
    if (n === UJI_TANPA_SUMBER) skorSemai[u] = { nama: "Rani C.", kelas: "A", poin: 25, hadir: 20, abstrak: 5, uji: true };
    else if (n === UJI_DENGAN_SUMBER) skorSemai[u] = { ...benar(n), poin: 999, uji: true };
    else if (!punyaSumber(u)) skorSemai[u] = NOL_BASI.includes(n) ? { nama: "Basi B.", kelas: "A", poin: 99, hadir: 9, bonus: 4 } : null;
    else if (n % 5 === 0) skorSemai[u] = { ...benar(n), poin: benar(n).poin + 7 };
    else if (n % 4 === 1) skorSemai[u] = null;
    else skorSemai[u] = benar(n);
  }
  // Skor liar: peserta menunggu, tanpa keanggotaan, tentor, keanggotaan program lain, dan yatim.
  const liar = ["hx01", "hx02", "hx03", "hx04", "hx05"];
  await semai(P, {
    peserta: [...peserta, { uid: "hx01", status: "menunggu" }, { uid: "hx03", peran: "tentor" }, { uid: "hx04", programId: "program-lain" }],
    absen,
    koreksi: koreksiSemai,
    abstrak: abstrakSemai,
    skor: { ...skorSemai, ...Object.fromEntries(liar.map((u) => [u, { poin: 50, hadir: 5, nama: "Liar L." }])) },
  });

  // Harapan independen sesudah hitung ulang, dan banyaknya dokumen yang berbeda dari yang disemai.
  const sebelum = indeks(await alur.bacaKoleksi(`program/${P}/skor`));
  const lamaDoc = (u) => (skorSemai[u] === null ? undefined : dokSkor(u, skorSemai[u]));
  const harapanAkhir = {};
  let harapanDiperbaiki = liar.length;
  for (const n of nomor) {
    const u = uid(n);
    const lama = lamaDoc(u);
    let baru;
    if (punyaSumber(u)) baru = benar(n);
    else if (lama !== undefined && lama.uji === true) baru = "biarkan";
    else if (lama !== undefined) baru = { hadir: 0, lintas: 0, bonus: 0, abstrak: 0, koreksi: 0, poin: 0, nama: S.namaTampil(nama(n), "singkat"), kelas: kelasDari(n) };
    else baru = null;
    harapanAkhir[u] = baru;
    if (baru === "biarkan" || baru === null) continue;
    if (lama === undefined || lama.uji !== undefined || ["nama", "kelas", ...KOLOM_HITUNG].some((c) => lama[c] !== baru[c])) harapanDiperbaiki += 1;
  }
  assert.ok(harapanDiperbaiki > 25, `tes bermakna: banyak skor perlu diperbaiki (${harapanDiperbaiki})`);
  assert.ok(Object.values(harapanAkhir).includes("biarkan"));

  const r1 = await hitungUlang(admin, P);
  keluaranHitungSah(r1);
  assert.equal(r1.diperiksa, 40);
  assert.equal(r1.lanjut, uid(40));
  const r2 = await hitungUlang(admin, P, r1.lanjut);
  keluaranHitungSah(r2);
  assert.equal(r2.diperiksa, 40);
  assert.equal(r2.lanjut, uid(80));
  const r3 = await hitungUlang(admin2, P, r2.lanjut);
  keluaranHitungSah(r3);
  assert.equal(r3.diperiksa, 20, "15 peserta terakhir + 5 skor liar");
  assert.equal(r3.lanjut, null, "tiga panggilan sampai lanjut null");
  assert.equal(r1.diperbaiki + r2.diperbaiki + r3.diperbaiki, harapanDiperbaiki);

  const sesudah = indeks(await alur.bacaKoleksi(`program/${P}/skor`));
  for (const u of liar) assert.equal(sesudah[u], undefined, `${u}: skor liar dihapus`);
  for (const [u, baru] of Object.entries(harapanAkhir)) {
    if (baru === null) assert.equal(sesudah[u], undefined, `${u}: tanpa sumber dan tanpa skor: tidak dibuat`);
    else if (baru === "biarkan") assert.deepEqual(sesudah[u], sebelum[u], `${u}: skor contoh tidak ditimpa`);
    else {
      assert.ok(sesudah[u], `${u}: skor ada`);
      assert.deepEqual({ ...hitungan(sesudah[u]), nama: sesudah[u].nama, kelas: sesudah[u].kelas }, baru, `${u}: skor sama dengan hitungan dari sumber`);
      assert.equal(sesudah[u].uji, undefined, `${u}: tanda uji hilang saat dibangun ulang`);
      assert.deepEqual(S.periksaBentukDokumen("skor", sesudah[u], u), [], `${u}: bentuk sah`);
    }
  }
  assert.equal(sesudah[uid(UJI_TANPA_SUMBER)].uji, true, "skor contoh tanpa sumber utuh");
  assert.equal(sesudah[uid(UJI_TANPA_SUMBER)].poin, 25);
  assert.notEqual(sesudah[uid(UJI_DENGAN_SUMBER)].poin, 999, "skor contoh yang punya sumber dibangun ulang");

  // Mengulang semua halaman: tidak ada yang diperbaiki dan tidak ada tulisan (waktu perbarui tetap).
  let setelah;
  let total = 0;
  for (let halaman = 0; halaman < 4; halaman++) {
    const r = await hitungUlang(admin, P, setelah);
    assert.equal(r.diperbaiki, 0, `halaman ${halaman}: tidak ada yang diperbaiki`);
    total += r.diperiksa;
    if (r.lanjut === null) break;
    setelah = r.lanjut;
  }
  assert.equal(total, 95, "kini yang diperiksa hanya peserta diterima (skor liar sudah tiada)");
  assert.deepEqual(indeks(await alur.bacaKoleksi(`program/${P}/skor`)), sesudah, "idempoten: tidak ada tulisan");
});

test("hitungUlangSkor: setelahUid eksklusif dan boleh uid yang tidak ada; di luar ujung memberi halaman kosong; tepat 80 peserta berakhir di halaman kedua", async () => {
  const P = "pr-hitung-halaman";
  const uid = (n) => `hh${String(n).padStart(3, "0")}`;
  await semai(P, { peserta: Array.from({ length: 80 }, (_, i) => ({ uid: uid(i + 1) })) });
  const a = await hitungUlang(admin, P);
  assert.deepEqual([a.diperiksa, a.lanjut], [40, uid(40)]);
  const b = await hitungUlang(admin, P, uid(40));
  assert.deepEqual([b.diperiksa, b.lanjut], [40, null], "80 persis: halaman kedua penuh dan tepat habis");
  assert.deepEqual(await hitungUlang(admin, P, uid(75)), { diperiksa: 5, diperbaiki: 0, lanjut: null });
  assert.deepEqual(await hitungUlang(admin, P, "hh0405"), { diperiksa: 40, diperbaiki: 0, lanjut: null }, "uid yang tidak ada: mulai dari yang berikutnya (hh041..hh080)");
  assert.deepEqual(await hitungUlang(admin, P, "zzz"), { diperiksa: 0, diperbaiki: 0, lanjut: null }, "melewati ujung");
  await semai("pr-hitung-kosong", {});
  assert.deepEqual(await hitungUlang(admin, "pr-hitung-kosong"), { diperiksa: 0, diperbaiki: 0, lanjut: null }, "program tanpa peserta");
});

test("hitungUlangSkor: nama tampil disegarkan bila tampilNama berubah (lengkap), dan kembali singkat bila diubah lagi", async () => {
  const P = "pr-hitung-nama";
  await semai(P, {
    program: { tampilNama: "lengkap" },
    peserta: [{ uid: "hn1", nama: "Muhammad Rizky Pratama" }, { uid: "hn2", nama: "Siti Aminah" }],
    absen: [{ uid: "hn1" }, { uid: "hn2" }],
    skor: { hn1: { nama: "Muhammad R.", kelas: "A", poin: 10, hadir: 1 }, hn2: { nama: "Siti Aminah", kelas: "A", poin: 10, hadir: 1 } },
  });
  const r = await hitungUlang(admin, P);
  assert.deepEqual(r, { diperiksa: 2, diperbaiki: 1, lanjut: null }, "hanya hn1 yang namanya berubah");
  assert.equal((await alur.baca(`program/${P}/skor/hn1`)).nama, "Muhammad Rizky Pratama");
  await tulis([[`program/${P}`, dokProgram({ tampilNama: "singkat" })]]);
  const lagi = await hitungUlang(admin, P);
  assert.deepEqual(lagi, { diperiksa: 2, diperbaiki: 2, lanjut: null });
  assert.equal((await alur.baca(`program/${P}/skor/hn1`)).nama, "Muhammad R.");
  assert.equal((await alur.baca(`program/${P}/skor/hn2`)).nama, "Siti A.");
});

test("hitungUlangSkor: perubahan kelas keanggotaan dan peserta yang dikeluarkan tercermin di skor", async () => {
  const P = "pr-hitung-kelas";
  await semai(P, {
    peserta: [{ uid: "hk1", kelas: "B" }, { uid: "hk2", kelas: "A", status: "menunggu" }],
    absen: [{ uid: "hk1", poinDasar: 10, poinBonus: 2 }, { uid: "hk2" }],
    skor: { hk1: { nama: "Siti A.", kelas: "A", poin: 12, hadir: 1, bonus: 2 }, hk2: { nama: "Siti A.", kelas: "A", poin: 10, hadir: 1 } },
  });
  const r = await hitungUlang(admin, P);
  assert.deepEqual(r, { diperiksa: 2, diperbaiki: 2, lanjut: null });
  assert.equal((await alur.baca(`program/${P}/skor/hk1`)).kelas, "B", "kelas mengikuti keanggotaan");
  assert.equal(await alur.baca(`program/${P}/skor/hk2`), undefined, "peserta menunggu tidak punya skor");
  assert.equal((await alur.baca(`program/${P}/absen/A_pu_1_hk2`)).poinDasar, 10, "absen tetap");
});

// ---------------------------------------------------------------------------------------------
// Balapan: keadaan akhir konsisten
// ---------------------------------------------------------------------------------------------

test("balapan: dua bonus serentak untuk peserta yang sama dengan nilai berbeda berakhir pada salah satunya; skor = poinDasar + bonus + abstrak + koreksi", async () => {
  for (let ronde = 0; ronde < 4; ronde++) {
    const P = `pr-balap-bonus-${ronde}`;
    const uid = `bb${ronde}`;
    await semai(P, { peserta: [{ uid }], absen: [{ uid, poinBonus: 1 }, { uid, pertemuanId: "A_pu_5", poinBonus: 2 }], koreksi: [{ uid, delta: 3 }] });
    const hasil = await Promise.allSettled([bonus(fasil, P, "A_pu_1", [{ uid, bonus: 2 }]), bonus(admin, P, "A_pu_1", [{ uid, bonus: 4 }])]);
    for (const h of hasil) if (h.status === "rejected") assert.equal(kodeGalat(h), "aborted", `galat sah hanya aborted: ${h.reason}`);
    assert.ok(hasil.some((h) => h.status === "fulfilled"), "paling sedikit satu berhasil");
    const a = await alur.baca(`program/${P}/absen/A_pu_1_${uid}`);
    assert.ok([2, 4].includes(a.poinBonus), `ronde ${ronde}: bonus akhir salah satunya (${a.poinBonus})`);
    assert.equal(a.bonusOlehUid, a.poinBonus === 2 ? fasil.uid : admin.uid, `ronde ${ronde}: jejak pelaku cocok dengan nilai yang tersimpan`);
    const skor = await periksaSkorKonsisten(P, uid);
    assert.equal(skor.bonus, a.poinBonus + 2);
    assert.equal(skor.poin, 20 + a.poinBonus + 2 + 3);
    if (hasil.every((h) => h.status === "fulfilled")) {
      for (const h of hasil) keluaranSah("bonus", h.value);
    }
  }
});

test("balapan: manual serentak dari dua pihak untuk peserta yang sama menghasilkan satu absen dan skor sekali hitung; salah satunya sudahAbsen", async () => {
  for (let ronde = 0; ronde < 4; ronde++) {
    const P = `pr-balap-manual-${ronde}`;
    const uid = `bq${ronde}`;
    await semai(P, { peserta: [{ uid }] });
    const hasil = await Promise.allSettled([manual(fasil, P, "A_pu_1", uid), manual(admin, P, "A_pu_1", uid)]);
    for (const h of hasil) if (h.status === "rejected") assert.equal(kodeGalat(h), "aborted", `galat sah hanya aborted: ${h.reason}`);
    const berhasil = hasil.filter((h) => h.status === "fulfilled").map((h) => h.value);
    assert.ok(berhasil.length >= 1, "paling sedikit satu berhasil");
    assert.equal(berhasil.filter((v) => v.status === "berhasil").length, 1, `ronde ${ronde}: tepat satu yang membuat absen`);
    for (const v of berhasil) {
      keluaranSah("manual", v);
      assert.equal(v.poin, 10);
    }
    const semuaAbsen = (await alur.bacaKoleksi(`program/${P}/absen`)).filter((a) => a.uid === uid);
    assert.equal(semuaAbsen.length, 1, "satu dokumen absen");
    assert.ok([fasil.uid, admin.uid].includes(semuaAbsen[0].manualOlehUid));
    const skor = await periksaSkorKonsisten(P, uid);
    assert.deepEqual([skor.hadir, skor.poin], [1, 10], "skor sekali hitung");
  }
});

test("balapan: manual dan absen serentak untuk peserta yang sama menghasilkan satu dokumen absen dan skor sekali hitung", async (t) => {
  // Bila `absen` belum diimplementasikan di pohon ini (rintisan), pesaing dijalankan sebagai transaksi Admin SDK yang meniru
  // algoritma kontrak 8.6 (baca absen dan skor, `create` bila belum ada). Pada pohon terpadu dipakai callable `absen` yang asli.
  const probe = await galatDari(biasa.panggil("absen", { programId: "pr-tidak-ada", pertemuanId: "A_pu_1", kode: "000000" }));
  const nyata = probe?.code !== "unimplemented";
  t.diagnostic(nyata ? "pesaing: callable absen asli" : "pesaing: tiruan transaksi Admin SDK (absen masih rintisan)");
  const pesertaAkun = await alur.akun("presensi-peserta");
  const periode = 60;
  for (let ronde = 0; ronde < 4; ronde++) {
    const P = `pr-balap-absen-${ronde}`;
    const rahasia = Buffer.from(Array.from({ length: 32 }, (_, i) => (i * 7 + ronde * 13 + 5) % 256)).toString("hex");
    await semai(P, { peserta: [{ uid: pesertaAkun.uid, kelas: "A", nama: "Peserta Satu" }], bukaAbsen: { rahasia, bukaKe: 1, periodeDetik: periode } });
    const absenSaingan = nyata
      ? () => {
          const { token } = KJ.turunkanKode(rahasia, "A_pu_1", 1, KJ.nomorJendela(Date.now(), periode));
          return pesertaAkun.panggil("absen", { programId: P, pertemuanId: "A_pu_1", token });
        }
      : () =>
          dbAdmin.runTransaction(
            async (tx) => {
              const refAbsenDok = dbAdmin.doc(`program/${P}/absen/A_pu_1_${pesertaAkun.uid}`);
              const refSkorDok = dbAdmin.doc(`program/${P}/skor/${pesertaAkun.uid}`);
              const [ada, skor] = await tx.getAll(refAbsenDok, refSkorDok);
              if (ada.exists) return { status: "sudahAbsen" };
              tx.create(refAbsenDok, { ...dokAbsen(P, { uid: pesertaAkun.uid, poinDasar: 10 }), waktu: StempelAdmin.now() });
              if (skor.exists) tx.update(refSkorDok, { hadir: skor.get("hadir") + 1, poin: skor.get("poin") + 10, diperbarui: StempelAdmin.now() });
              else tx.set(refSkorDok, { uid: pesertaAkun.uid, nama: "Peserta S.", kelas: "A", poin: 10, hadir: 1, lintas: 0, bonus: 0, abstrak: 0, koreksi: 0, diperbarui: StempelAdmin.now() });
              return { status: "berhasil" };
            },
            { maxAttempts: 10 },
          );
    const hasil = await Promise.allSettled([manual(fasil, P, "A_pu_1", pesertaAkun.uid), absenSaingan()]);
    const galatSah = nyata ? ["aborted", "unavailable"] : ["aborted"];
    for (const h of hasil) if (h.status === "rejected") assert.ok(galatSah.includes(kodeGalat(h)) || /ABORTED|aborted/.test(String(h.reason)), `galat sah: ${h.reason}`);
    const semuaAbsen = (await alur.bacaKoleksi(`program/${P}/absen`)).filter((a) => a.uid === pesertaAkun.uid);
    assert.equal(semuaAbsen.length, 1, `ronde ${ronde}: satu dokumen absen`);
    const skor = await periksaSkorKonsisten(P, pesertaAkun.uid);
    assert.deepEqual([skor.hadir, skor.poin], [1, 10], `ronde ${ronde}: skor sekali hitung`);
    const m = hasil[0];
    if (m.status === "fulfilled") {
      assert.equal(m.value.status === "berhasil", semuaAbsen[0].manual === true, "manual berhasil bila dan hanya bila dokumen akhir bertanda manual");
    }
  }
});

test("balapan: koreksi dengan idKoreksi sama serentak dari dua admin tercatat sekali; satu dokumen koreksi dan skor sekali hitung", async () => {
  for (let ronde = 0; ronde < 4; ronde++) {
    const P = `pr-balap-koreksi-${ronde}`;
    const uid = `bk${ronde}`;
    await semai(P, { peserta: [{ uid }], absen: [{ uid }] });
    const hasil = await Promise.allSettled([koreksi(admin, P, uid, 6, "Poin kegiatan", "k-balap"), koreksi(admin2, P, uid, 6, "Poin kegiatan", "k-balap")]);
    for (const h of hasil) if (h.status === "rejected") assert.equal(kodeGalat(h), "aborted", `galat sah hanya aborted: ${h.reason}`);
    const berhasil = hasil.filter((h) => h.status === "fulfilled").map((h) => h.value);
    assert.ok(berhasil.length >= 1, "paling sedikit satu berhasil");
    for (const v of berhasil) keluaranSah("koreksi", v);
    assert.equal(berhasil.filter((v) => v.sudah === undefined).length, 1, `ronde ${ronde}: tepat satu yang mencatat`);
    for (const v of berhasil.filter((x) => x.sudah === true)) assert.equal(v.poin, 16);
    const dok = (await alur.bacaKoleksi(`program/${P}/koreksi`)).filter((k) => k.uid === uid);
    assert.equal(dok.length, 1, "satu dokumen koreksi");
    assert.ok([admin.uid, admin2.uid].includes(dok[0].olehUid));
    const skor = await periksaSkorKonsisten(P, uid);
    assert.deepEqual([skor.koreksi, skor.poin], [6, 16], "skor sekali hitung");
  }
});

test("balapan: bonus dan hapusHadir serentak untuk absen yang sama berakhir konsisten (absen ada dengan bonus utuh, atau terhapus dan poinnya kembali)", async () => {
  for (let ronde = 0; ronde < 4; ronde++) {
    const P = `pr-balap-hapus-${ronde}`;
    const uid = `bx${ronde}`;
    await semai(P, { peserta: [{ uid }], absen: [{ uid, poinBonus: 1 }, { uid, pertemuanId: "A_pu_5" }], koreksi: [{ uid, delta: 2 }] });
    const hasil = await Promise.allSettled([bonus(fasil, P, "A_pu_1", [{ uid, bonus: 3 }]), hapusHadir(admin, P, "A_pu_1", uid)]);
    for (const h of hasil) {
      if (h.status === "rejected") assert.ok(["aborted", "failed-precondition"].includes(kodeGalat(h)), `galat sah: ${h.reason}`);
    }
    const a = await alur.baca(`program/${P}/absen/A_pu_1_${uid}`);
    const skor = await periksaSkorKonsisten(P, uid);
    if (a === undefined) assert.deepEqual([skor.hadir, skor.poin], [1, 10 + 2], `ronde ${ronde}: terhapus, poin kembali`);
    else {
      assert.ok([1, 3].includes(a.poinBonus), `ronde ${ronde}: bonus ${a.poinBonus}`);
      assert.deepEqual([skor.hadir, skor.bonus], [2, a.poinBonus]);
    }
  }
});

test("balapan: dua puluh hadir manual serentak untuk peserta berbeda semuanya tercatat tepat sekali dengan skor konsisten", async () => {
  const P = "pr-balap-banyak";
  const uid = (n) => `bn${String(n).padStart(2, "0")}`;
  const semua = Array.from({ length: 20 }, (_, i) => uid(i + 1));
  // Semua sudah punya skor (nol): hadir manual menaikkan bertahap tanpa membangun ulang.
  await semai(P, { peserta: semua.map((u) => ({ uid: u })), skor: Object.fromEntries(semua.map((u) => [u, {}])) });
  const hasil = await Promise.allSettled(semua.map((u, i) => manual(i % 2 === 0 ? fasil : admin, P, "A_pu_1", u)));
  const gagal = hasil.filter((h) => h.status === "rejected");
  for (const h of gagal) assert.equal(kodeGalat(h), "aborted", `galat sah hanya aborted: ${h.reason}`);
  // Yang kebetulan gagal berebut diulang (aman: idempoten).
  for (const [i, h] of hasil.entries()) if (h.status === "rejected") assert.equal((await manual(admin, P, "A_pu_1", semua[i])).status, "berhasil");
  assert.equal((await alur.bacaKoleksi(`program/${P}/absen`)).length, 20);
  for (const u of semua) await periksaSkorKonsisten(P, u);
});
