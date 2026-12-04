// Tes unit bagian murni absen QR (kontrak bagian 8.6, 9, 13; A-02, A-35, A-61 sampai A-63, A-69): urutan keputusan `absen`,
// pemeta galat, keputusan `buka`/`tutup`/`kodeAbsen`, antrean per kunci, dan lapisan transaksi dengan Firestore palsu (urutan
// baca lalu tulis, ALREADY_EXISTS, ABORTED, peringkat). Tanpa emulator; jam disuntik.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { describe, mock, test } from "node:test";
import { FieldValue, Timestamp } from "firebase-admin/firestore";

// lib/ berformat CommonJS: logger dan galat diambil lewat require supaya objek modulnya sama dengan yang dipakai lib.
const logger = createRequire(import.meta.url)("firebase-functions/logger");

const M = await import("../../lib/bimbel/absen/murni.js");
const P = await import("../../lib/bimbel/absen/pembukaan.js");
const A = await import("../../lib/bimbel/absen/antrian.js");
const G = await import("../../lib/bimbel/absen/galat.js");
const T = await import("../../lib/bimbel/absen/transaksi.js");
const B = await import("../../lib/bimbel/batasCoba.js");
const KJ = await import("../../lib/bimbel/kodeJendela.js");
const S = await import("../../lib/bimbel/skema.js");
const U = await import("../../lib/bimbel/program/umum.js");

// ---------------------------------------------------------------------------------------------
// Data uji
// ---------------------------------------------------------------------------------------------

const T0 = 1_800_000_000_000;
const MENIT = 60_000;
const HARI = 24 * 60 * MENIT;
const RAHASIA = "0123456789abcdef".repeat(4);
const PID = "prog1";
const PERTEMUAN = "A_pu_1";
const W = KJ.nomorJendela(T0, 60);

const stempel = (ms) => ({ toMillis: () => ms });

const program = (u = {}) => ({
  jenis: "bimbel",
  status: "terbit",
  uji: false,
  berakhir: stempel(T0 + 30 * HARI),
  poin: { hadir: 10, lintasKelas: 0, bonusMaks: 5, kodeDetik: 60, absenMenit: 120, abstrak: 5, abstrakHari: 14 },
  tampilNama: "singkat",
  ...u,
});
const pertemuan = (u = {}) => ({
  kelas: "A",
  mapel: "pu",
  fase: 1,
  mulai: stempel(T0 - 10 * MENIT),
  selesai: stempel(T0 + 110 * MENIT),
  absenDibuka: true,
  absenSampai: stempel(T0 + 60 * MENIT),
  bukaKe: 1,
  ...u,
});
const rahasia = (u = {}) => ({ kunci: RAHASIA, bukaKe: 1, periodeDetik: 60, ...u });
const anggota = (u = {}) => ({ uid: "u1", programId: PID, peran: "peserta", status: "diterima", kelas: "A", nama: "Siti Aminah", ...u });
const profilAdmin = (u = {}) => ({ peran: "admin", nama: "Dewi Kartika", ...u });
const cobaDok = (k) => ({
  uid: "u1",
  bukaKe: k.bukaKe,
  gagalBeruntun: k.gagalBeruntun,
  totalTebakan: k.totalTebakan,
  jumlahKunci: k.jumlahKunci,
  sampai: k.sampaiMs === null ? null : stempel(k.sampaiMs),
  terakhir: stempel(T0),
});

const kodeJendela = (w, { bukaKe = 1, pid = PERTEMUAN, rahasiaHex = RAHASIA } = {}) => KJ.turunkanKode(rahasiaHex, pid, bukaKe, w);
const dengan = (jenis, nilai) => ({ jenis, nilai });
const tokenSah = () => dengan("token", kodeJendela(W).token);
const kodeSah = () => dengan("kode", kodeJendela(W).kode);
/** Kode 6 digit yang pasti salah untuk jendela W dan W-1. */
const kodeSalah = () => {
  const sah = new Set([kodeJendela(W).kode, kodeJendela(W - 1).kode]);
  for (let n = 0; n < 1_000_000; n++) {
    const k = String(n).padStart(6, "0");
    if (!sah.has(k)) return dengan("kode", k);
  }
  throw new Error("tak mungkin");
};
const tokenSalah = () => dengan("token", "A".repeat(16));

function masukan(u = {}) {
  return {
    uid: "u1",
    programId: PID,
    pertemuanId: PERTEMUAN,
    mapel: "pu",
    fase: 1,
    kelasPertemuan: "A",
    sekarangMs: T0,
    bentuk: tokenSah(),
    program: program(),
    pertemuan: pertemuan(),
    rahasia: rahasia(),
    coba: null,
    anggota: anggota(),
    absen: null,
    skor: null,
    profil: null,
    ...u,
  };
}

const galatDari = (k) => {
  assert.equal(k.jenis === "tolak" || k.jenis === "catatSalah", true, `harus galat, dapat ${k.jenis}`);
  return k.galat;
};

// ---------------------------------------------------------------------------------------------
// Katalog galat
// ---------------------------------------------------------------------------------------------

describe("katalog galat absen", () => {
  test("setiap alasan di ENUM punya kode, dan pesan persis kontrak 8.6", () => {
    assert.deepEqual(Object.keys(M.KODE_GALAT_ABSEN).sort(), [...S.ENUM.alasanAbsen].sort());
    const tetap = S.ENUM.alasanAbsen.filter((a) => a !== "terkunci");
    assert.deepEqual(Object.keys(M.PESAN_ABSEN).sort(), [...tetap].sort());
    assert.equal(M.PESAN_ABSEN.bukanAnggota, "Hanya peserta program ini yang bisa absen.");
    assert.equal(M.PESAN_ABSEN.bukanPeserta, "Hanya peserta program ini yang bisa absen.");
    assert.equal(M.PESAN_ABSEN.belumDapatKelas, "Kelasmu belum ditentukan panitia.");
    assert.equal(M.PESAN_ABSEN.absenTutup, "Absensi belum dibuka atau sudah ditutup.");
    assert.equal(M.PESAN_ABSEN.kodeTidakValid, "Kode tidak valid atau sudah kedaluwarsa.");
    // A-108: nilai baru; failed-precondition seperti kodeTidakValid, pesan persis kontrak.
    assert.equal(M.PESAN_ABSEN.abstrakDiterima, "Abstrakmu untuk pertemuan ini sudah diterima, jadi kamu tidak perlu absen.");
    assert.equal(M.KODE_GALAT_ABSEN.abstrakDiterima, "failed-precondition");
    // Absen seminar: belum mendaftar, atau pendaftaran masih menunggu panitia.
    assert.equal(M.PESAN_ABSEN.belumDaftar, "Kamu belum terdaftar di seminar ini.");
    assert.equal(M.PESAN_ABSEN.belumDiterima, "Pendaftaranmu belum diterima panitia. Minta bantuan panitia di lokasi.");
    assert.equal(M.KODE_GALAT_ABSEN.belumDaftar, "failed-precondition");
    assert.equal(M.KODE_GALAT_ABSEN.belumDiterima, "failed-precondition");
    assert.ok(S.ENUM.alasanAbsen.includes("abstrakDiterima"));
    assert.equal(M.PESAN_ABSEN.terlaluBanyak, "Terlalu banyak percobaan. Minta fasilitator membuka ulang absensi.");
    assert.equal(M.PESAN_ABSEN.programTidakAktif, "Program ini sudah tidak aktif.");
  });

  test("galatAbsen: kode dan alasan; terlaluBanyak menetap tanpa sisaDetik", () => {
    for (const alasan of Object.keys(M.PESAN_ABSEN)) {
      const g = M.galatAbsen(alasan);
      assert.equal(g.alasan, alasan);
      assert.equal(g.pesan, M.PESAN_ABSEN[alasan]);
      assert.equal(g.kode, M.KODE_GALAT_ABSEN[alasan]);
      assert.equal("sisaDetik" in g, false);
    }
    assert.equal(M.galatAbsen("terlaluBanyak").kode, "resource-exhausted");
    assert.equal(M.galatAbsen("bukanAnggota").kode, "permission-denied");
    assert.equal(M.galatAbsen("absenTutup").kode, "failed-precondition");
  });

  test("terkunci: pesan memuat menit dibulatkan ke atas (minimal 1) dan sisaDetik ikut", () => {
    for (const [detik, menit] of [[1, 1], [59, 1], [60, 1], [61, 2], [120, 2], [121, 3], [287, 5], [299, 5], [300, 5]]) {
      const g = M.galatTerkunci(detik);
      assert.equal(g.pesan, `Terlalu banyak percobaan. Coba lagi dalam ${menit} menit.`, `${detik} detik`);
      assert.equal(g.sisaDetik, detik);
      assert.equal(g.alasan, "terkunci");
      assert.equal(g.kode, "resource-exhausted");
    }
    assert.equal(M.pesanTerkunci(0), "Terlalu banyak percobaan. Coba lagi dalam 1 menit.");
  });

  test("keHttpsError: details {alasan} (+ sisaDetik) bila ada alasan, selain itu tanpa details", () => {
    const e1 = G.keHttpsError(M.galatAbsen("absenTutup"));
    assert.equal(e1.code, "failed-precondition");
    assert.equal(e1.message, "Absensi belum dibuka atau sudah ditutup.");
    assert.deepEqual(e1.details, { alasan: "absenTutup" });
    const e2 = G.keHttpsError(M.galatTerkunci(90));
    assert.equal(e2.code, "resource-exhausted");
    assert.deepEqual(e2.details, { alasan: "terkunci", sisaDetik: 90 });
    const e3 = G.keHttpsError({ kode: "permission-denied", pesan: "Tidak boleh." });
    assert.equal(e3.details, undefined);
  });
});

// ---------------------------------------------------------------------------------------------
// Pembantu data
// ---------------------------------------------------------------------------------------------

describe("pembantu data", () => {
  test("poinProgram: kolom hilang atau di luar rentang diganti nilai bawaan", () => {
    assert.deepEqual(M.poinProgram({}), S.POIN_BAWAAN);
    assert.deepEqual(M.poinProgram({ poin: null }), S.POIN_BAWAAN);
    assert.deepEqual(M.poinProgram({ poin: { hadir: 7, lintasKelas: 3 } }), { ...S.POIN_BAWAAN, hadir: 7, lintasKelas: 3 });
    const rusak = M.poinProgram({ poin: { hadir: -1, lintasKelas: 101, bonusMaks: 2.5, kodeDetik: 19, absenMenit: "120", abstrak: NaN, abstrakHari: 61 } });
    assert.deepEqual(rusak, S.POIN_BAWAAN);
    assert.equal(M.poinProgram({ poin: { kodeDetik: 20 } }).kodeDetik, 20);
    assert.equal(M.poinProgram({ poin: { kodeDetik: 300 } }).kodeDetik, 300);
  });

  test("modeNama: lengkap hanya bila persis 'lengkap'", () => {
    assert.equal(M.modeNama({ tampilNama: "lengkap" }), "lengkap");
    for (const v of ["singkat", undefined, "LENGKAP", 1, null]) assert.equal(M.modeNama({ tampilNama: v }), "singkat");
  });

  test("rahasiaSah: kunci 64 heksadesimal, bukaKe sama dengan pertemuan dan >= 1, periode dalam rentang", () => {
    const p = pertemuan();
    assert.deepEqual(M.rahasiaSah(rahasia(), p), { kunci: RAHASIA, bukaKe: 1, periodeDetik: 60 });
    assert.equal(M.rahasiaSah(null, p), null);
    assert.equal(M.rahasiaSah(rahasia({ kunci: "abc" }), p), null);
    assert.equal(M.rahasiaSah(rahasia({ kunci: RAHASIA.toUpperCase() }), p), null);
    assert.equal(M.rahasiaSah(rahasia({ kunci: `${RAHASIA}0` }), p), null);
    assert.equal(M.rahasiaSah(rahasia({ kunci: 5 }), p), null);
    assert.equal(M.rahasiaSah(rahasia({ bukaKe: 2 }), p), null, "bukaKe tidak sinkron");
    assert.equal(M.rahasiaSah(rahasia({ bukaKe: 0 }), pertemuan({ bukaKe: 0 })), null, "bukaKe 0 belum pernah dibuka");
    assert.equal(M.rahasiaSah(rahasia({ bukaKe: "1" }), p), null);
    assert.equal(M.rahasiaSah(rahasia({ periodeDetik: 19 }), p), null);
    assert.equal(M.rahasiaSah(rahasia({ periodeDetik: 301 }), p), null);
    assert.equal(M.rahasiaSah(rahasia({ periodeDetik: 60.5 }), p), null);
    assert.equal(M.rahasiaSah(rahasia({ periodeDetik: 20 }), p).periodeDetik, 20);
    assert.equal(M.rahasiaSah(rahasia({ periodeDetik: 300 }), p).periodeDetik, 300);
  });

  test("keadaanDariDok dan skorDariDok", () => {
    assert.equal(M.keadaanDariDok(null), null);
    assert.deepEqual(M.keadaanDariDok(cobaDok({ bukaKe: 2, gagalBeruntun: 1, totalTebakan: 6, jumlahKunci: 1, sampaiMs: T0 + 5000 })), {
      bukaKe: 2,
      gagalBeruntun: 1,
      totalTebakan: 6,
      jumlahKunci: 1,
      sampaiMs: T0 + 5000,
    });
    assert.equal(M.keadaanDariDok({ bukaKe: 1, gagalBeruntun: 0, totalTebakan: 0, jumlahKunci: 0, sampai: null }).sampaiMs, null);
    assert.deepEqual(M.skorDariDok(null), { hadir: 0, lintas: 0, bonus: 0, abstrak: 0, hadiah: 0, koreksi: 0, poin: 0 });
    assert.deepEqual(M.skorDariDok({ poin: -5, hadir: 2, lintas: 1, bonus: 3, abstrak: 0, hadiah: 0, koreksi: -10 }), { poin: -5, hadir: 2, lintas: 1, bonus: 3, abstrak: 0, hadiah: 0, koreksi: -10 });
    assert.deepEqual(M.skorDariDok({ poin: "x", hadir: NaN, lintas: undefined }), { hadir: 0, lintas: 0, bonus: 0, abstrak: 0, hadiah: 0, koreksi: 0, poin: 0 });
  });

  test("hasilSudahAbsen: poin dasar + bonus, totalPoin dari skor (atau poin absen bila skor hilang), waktu dari dokumen", () => {
    const absen = { poinDasar: 10, poinBonus: 3, lintasKelas: true, waktu: stempel(T0 - 5000) };
    assert.deepEqual(M.hasilSudahAbsen(absen, { poin: 41 }, T0), { poin: 13, lintas: true, totalPoin: 41, waktuMs: T0 - 5000 });
    assert.deepEqual(M.hasilSudahAbsen(absen, null, T0), { poin: 13, lintas: true, totalPoin: 13, waktuMs: T0 - 5000 });
    assert.deepEqual(M.hasilSudahAbsen({ poinDasar: 10, poinBonus: 0 }, { poin: -2 }, T0), { poin: 10, lintas: false, totalPoin: -2, waktuMs: T0 });
  });

  test("susunAbsen: kolom sesuai kontrak 4.9 dan lolos periksaBentukDokumen; uji hanya bila diminta", () => {
    const dasar = { uid: "u1", programId: PID, pertemuanId: PERTEMUAN, mapel: "pu", fase: 1, kelasAsal: "A", kelasPertemuan: "A", poinDasar: 10, uji: false };
    const a = M.susunAbsen(dasar);
    assert.deepEqual(a, { uid: "u1", programId: PID, pertemuanId: PERTEMUAN, mapel: "pu", fase: 1, kelasAsal: "A", kelasPertemuan: "A", lintasKelas: false, poinDasar: 10, poinBonus: 0 });
    assert.deepEqual(S.periksaBentukDokumen("absen", { ...a, waktu: stempel(T0) }, `${PERTEMUAN}_u1`), []);
    const lintas = M.susunAbsen({ ...dasar, kelasAsal: "B", poinDasar: 15 });
    assert.equal(lintas.lintasKelas, true);
    assert.deepEqual(S.periksaBentukDokumen("absen", { ...lintas, waktu: stempel(T0) }, `${PERTEMUAN}_u1`), []);
    const uji = M.susunAbsen({ ...dasar, uji: true });
    assert.equal(uji.uji, true);
    assert.deepEqual(S.periksaBentukDokumen("absen", { ...uji, waktu: stempel(T0) }, `${PERTEMUAN}_u1`), []);
  });
});

// ---------------------------------------------------------------------------------------------
// periksaPrasyarat: langkah 3 sampai 5 kontrak 8.6
// ---------------------------------------------------------------------------------------------

describe("periksaPrasyarat (langkah 3 sampai 5)", () => {
  const pra = (u = {}) => M.periksaPrasyarat({ programId: PID, kelasPertemuan: "A", sekarangMs: T0, program: program(), pertemuan: pertemuan(), anggota: anggota(), profil: null, ...u });
  const alasan = (h) => (h.ok ? null : h.galat.alasan);

  test("peserta diterima berkelas pada absen terbuka lolos", () => {
    const h = pra();
    assert.equal(h.ok, true);
    assert.deepEqual(h.pemanggil, { jenis: "peserta", kelas: "A", namaLengkap: "Siti Aminah" });
  });

  test("program: hilang, selesai, dihapus, berakhir (sekarang >= berakhir) tidak aktif; draf aktif", () => {
    assert.equal(alasan(pra({ program: null })), "programTidakAktif");
    assert.equal(alasan(pra({ program: program({ status: "selesai" }) })), "programTidakAktif");
    assert.equal(alasan(pra({ program: program({ status: "dihapus" }) })), "programTidakAktif");
    assert.equal(alasan(pra({ program: program({ berakhir: stempel(T0) }) })), "programTidakAktif", "tepat pada berakhir sudah berakhir");
    assert.equal(alasan(pra({ program: program({ berakhir: stempel(T0 - 1) }) })), "programTidakAktif");
    assert.equal(pra({ program: program({ berakhir: stempel(T0 + 1) }) }).ok, true);
    assert.equal(pra({ program: program({ status: "draf" }) }).ok, true);
    assert.equal(pra({ program: program({ berakhir: undefined }) }).ok, true);
  });

  test("pemanggil: bukanAnggota (tidak ada, program lain, menunggu), bukanPeserta (peran lain), belumDapatKelas", () => {
    assert.equal(alasan(pra({ anggota: null })), "bukanAnggota");
    assert.equal(alasan(pra({ anggota: anggota({ programId: "prog2" }) })), "bukanAnggota");
    assert.equal(alasan(pra({ anggota: anggota({ status: "menunggu" }) })), "bukanAnggota");
    assert.equal(alasan(pra({ anggota: anggota({ status: "ditolak" }) })), "bukanAnggota");
    assert.equal(alasan(pra({ anggota: anggota({ status: "menunggu", peran: "tentor", kelas: null }) })), "bukanAnggota", "staf menunggu belum anggota");
    assert.equal(alasan(pra({ anggota: anggota({ peran: "tentor", kelas: null }) })), "bukanPeserta");
    assert.equal(alasan(pra({ anggota: anggota({ peran: "fasilitator", kelas: null }) })), "bukanPeserta");
    assert.equal(alasan(pra({ anggota: anggota({ kelas: null }) })), "belumDapatKelas");
    assert.equal(alasan(pra({ anggota: anggota({ kelas: "" }) })), "belumDapatKelas");
    assert.equal(alasan(pra({ anggota: anggota({ kelas: undefined }) })), "belumDapatKelas");
  });

  test("absen terbuka: absenDibuka true dan sekarang < absenSampai (batas atas eksklusif)", () => {
    assert.equal(alasan(pra({ pertemuan: null })), "absenTutup");
    assert.equal(alasan(pra({ pertemuan: pertemuan({ absenDibuka: false }) })), "absenTutup");
    assert.equal(alasan(pra({ pertemuan: pertemuan({ absenSampai: stempel(T0) }) })), "absenTutup");
    assert.equal(alasan(pra({ pertemuan: pertemuan({ absenSampai: stempel(T0 - 1) }) })), "absenTutup");
    assert.equal(alasan(pra({ pertemuan: pertemuan({ absenSampai: null }) })), "absenTutup");
    assert.equal(alasan(pra({ pertemuan: pertemuan({ absenDibuka: "true" }) })), "absenTutup");
    assert.equal(pra({ pertemuan: pertemuan({ absenSampai: stempel(T0 + 1) }) }).ok, true);
    assert.equal(pra({ pertemuan: pertemuan({ absenSampai: T0 + 1 }) }).ok, true, "absenSampai berupa milidetik pun dibaca");
  });

  test("urutan: program, lalu pemanggil, lalu absen terbuka", () => {
    const luar = { anggota: null, pertemuan: pertemuan({ absenDibuka: false }) };
    assert.equal(alasan(pra({ ...luar, program: null })), "programTidakAktif");
    assert.equal(alasan(pra({ ...luar })), "bukanAnggota", "orang luar tidak diberi tahu soal absen yang tertutup");
    assert.equal(alasan(pra({ anggota: anggota({ peran: "tentor" }), pertemuan: null })), "bukanPeserta");
    assert.equal(alasan(pra({ anggota: anggota({ kelas: null }), pertemuan: null })), "belumDapatKelas");
    assert.equal(alasan(pra({ pertemuan: null })), "absenTutup");
  });

  test("admin: hanya di program uji (kelas pertemuan, nama dari keanggotaan atau profil); di program biasa diperlakukan seperti pengguna lain", () => {
    const uji = program({ uji: true });
    const h = pra({ program: uji, anggota: null, profil: profilAdmin() });
    assert.equal(h.ok, true);
    assert.deepEqual(h.pemanggil, { jenis: "admin", kelas: "A", namaLengkap: "Dewi Kartika" });
    const dgnAnggota = pra({ program: uji, anggota: anggota({ kelas: "B", nama: "Dewi Kartika Sari" }), profil: profilAdmin() });
    assert.deepEqual(dgnAnggota.pemanggil, { jenis: "admin", kelas: "A", namaLengkap: "Dewi Kartika Sari" }, "kelas admin = kelas pertemuan walau anggota berkelas B");
    assert.equal(alasan(pra({ program: program({ uji: false }), anggota: null, profil: profilAdmin() })), "bukanAnggota");
    assert.equal(alasan(pra({ program: uji, anggota: null, profil: { peran: "siswa", nama: "Rani" } })), "bukanAnggota");
    assert.equal(alasan(pra({ program: uji, anggota: null, profil: null })), "bukanAnggota");
    assert.equal(pra({ program: uji, anggota: anggota(), profil: { peran: "siswa" } }).pemanggil.jenis, "peserta");
    assert.equal(alasan(pra({ program: uji, anggota: null, profil: profilAdmin(), pertemuan: pertemuan({ absenDibuka: false }) })), "absenTutup");
    assert.equal(alasan(pra({ program: program({ uji: true, status: "selesai" }), anggota: null, profil: profilAdmin() })), "programTidakAktif");
  });
});

// ---------------------------------------------------------------------------------------------
// putuskanAbsen
// ---------------------------------------------------------------------------------------------

describe("putuskanAbsen: jalur sukses", () => {
  test("token benar: berhasil dengan dokumen absen, skor baru, tanpa reset coba", () => {
    const k = M.putuskanAbsen(masukan());
    assert.equal(k.jenis, "berhasil");
    const t = k.tulis;
    assert.deepEqual(t.absen, { uid: "u1", programId: PID, pertemuanId: PERTEMUAN, mapel: "pu", fase: 1, kelasAsal: "A", kelasPertemuan: "A", lintasKelas: false, poinDasar: 10, poinBonus: 0 });
    assert.equal(t.poinDasar, 10);
    assert.equal(t.lintas, false);
    assert.deepEqual(t.skor, { ada: false, baru: { hadir: 1, lintas: 0, bonus: 0, abstrak: 0, hadiah: 0, koreksi: 0, poin: 10 }, nama: "Siti A.", kelas: "A", uji: false });
    assert.equal(t.resetCoba, null);
  });

  test("kode 6 digit benar juga berhasil", () => {
    assert.equal(M.putuskanAbsen(masukan({ bentuk: kodeSah() })).jenis, "berhasil");
  });

  test("jendela sekarang (w) dan sebelumnya (w-1) diterima; w-2 dan w+1 ditolak", () => {
    const di = (w, jenis) => dengan(jenis, kodeJendela(w)[jenis]);
    for (const jenis of ["token", "kode"]) {
      assert.equal(M.putuskanAbsen(masukan({ bentuk: di(W, jenis) })).jenis, "berhasil", `${jenis} w`);
      assert.equal(M.putuskanAbsen(masukan({ bentuk: di(W - 1, jenis) })).jenis, "berhasil", `${jenis} w-1`);
      for (const w of [W - 2, W + 1, W + 5]) {
        const k = M.putuskanAbsen(masukan({ bentuk: di(w, jenis) }));
        assert.equal(galatDari(k).alasan, "kodeTidakValid", `${jenis} ${w - W}`);
      }
    }
  });

  test("periode snapshot dari rahasia dipakai, bukan poin.kodeDetik program sekarang", () => {
    const periode20 = KJ.nomorJendela(T0, 20);
    const bentuk = dengan("token", KJ.turunkanKode(RAHASIA, PERTEMUAN, 1, periode20).token);
    const k = M.putuskanAbsen(masukan({ bentuk, rahasia: rahasia({ periodeDetik: 20 }), program: program({ poin: { ...program().poin, kodeDetik: 300 } }) }));
    assert.equal(k.jenis, "berhasil");
  });

  test("token untuk pertemuan lain, pembukaan lain, atau rahasia lain ditolak tanpa menghitung", () => {
    const tolakToken = (nilai) => {
      const k = M.putuskanAbsen(masukan({ bentuk: dengan("token", nilai) }));
      assert.equal(k.jenis, "tolak");
      assert.equal(k.galat.alasan, "kodeTidakValid");
    };
    tolakToken(kodeJendela(W, { pid: "B_pu_1" }).token);
    tolakToken(kodeJendela(W, { pid: "A_pu_2" }).token);
    tolakToken(kodeJendela(W, { bukaKe: 2 }).token);
    tolakToken(kodeJendela(W, { rahasiaHex: "f".repeat(64) }).token);
  });

  test("lintas kelas: kelasAsal dari keanggotaan, poinDasar memuat lintasKelas, skor.lintas naik", () => {
    const poin = { ...program().poin, lintasKelas: 5 };
    const k = M.putuskanAbsen(masukan({ anggota: anggota({ kelas: "B" }), program: program({ poin }) }));
    assert.equal(k.jenis, "berhasil");
    assert.equal(k.tulis.absen.kelasAsal, "B");
    assert.equal(k.tulis.absen.kelasPertemuan, "A");
    assert.equal(k.tulis.absen.lintasKelas, true);
    assert.equal(k.tulis.absen.poinDasar, 15);
    assert.equal(k.tulis.lintas, true);
    assert.deepEqual(k.tulis.skor.baru, { hadir: 1, lintas: 1, bonus: 0, abstrak: 0, hadiah: 0, koreksi: 0, poin: 15 });
    assert.equal(k.tulis.skor.kelas, "B", "skor.kelas dari keanggotaan");
    const sama = M.putuskanAbsen(masukan({ anggota: anggota({ kelas: "A" }), program: program({ poin }) }));
    assert.equal(sama.tulis.absen.poinDasar, 10, "kelas sendiri tanpa tambahan lintasKelas");
    assert.equal(sama.tulis.absen.lintasKelas, false);
  });

  test("poin per hadir mengikuti program; program tanpa poin memakai nilai bawaan", () => {
    assert.equal(M.putuskanAbsen(masukan({ program: program({ poin: { ...program().poin, hadir: 7 } }) })).tulis.poinDasar, 7);
    assert.equal(M.putuskanAbsen(masukan({ program: program({ poin: undefined }) })).tulis.poinDasar, 10);
    assert.equal(M.putuskanAbsen(masukan({ program: program({ poin: { ...program().poin, hadir: 0 } }) })).tulis.poinDasar, 0);
  });

  test("skor yang ada diperbarui: hadir dan poin naik, bonus, abstrak, koreksi dipertahankan", () => {
    const skor = { uid: "u1", nama: "Siti A.", kelas: "A", poin: 25, hadir: 2, lintas: 1, bonus: 3, abstrak: 5, hadiah: 0, koreksi: -2 };
    const k = M.putuskanAbsen(masukan({ skor }));
    assert.equal(k.tulis.skor.ada, true);
    assert.deepEqual(k.tulis.skor.baru, { hadir: 3, lintas: 1, bonus: 3, abstrak: 5, hadiah: 0, koreksi: -2, poin: 35 });
  });

  test("nama tampil: singkat, lengkap, tiga kata, satu kata", () => {
    const nama = (n, mode) => M.putuskanAbsen(masukan({ anggota: anggota({ nama: n }), program: program({ tampilNama: mode }) })).tulis.skor.nama;
    assert.equal(nama("Siti Aminah", "singkat"), "Siti A.");
    assert.equal(nama("Siti Aminah", "lengkap"), "Siti Aminah");
    assert.equal(nama("Muhammad Rizky Pratama", "singkat"), "Muhammad R.");
    assert.equal(nama("Muhammad Rizky Pratama", "lengkap"), "Muhammad Rizky Pratama");
    assert.equal(nama("Rani", "singkat"), "Rani");
    assert.equal(nama("", "singkat"), "");
  });

  test("skor hasil lolos periksaBentukDokumen dan absen lolos juga", () => {
    const k = M.putuskanAbsen(masukan());
    const t = k.tulis;
    assert.deepEqual(S.periksaBentukDokumen("skor", { uid: "u1", nama: t.skor.nama, kelas: t.skor.kelas, ...t.skor.baru, diperbarui: stempel(T0) }, "u1"), []);
  });
});

describe("putuskanAbsen: sudahAbsen", () => {
  const absenAda = { uid: "u1", poinDasar: 10, poinBonus: 2, lintasKelas: false, waktu: stempel(T0 - 3000) };

  test("kode benar dan absen sudah ada: sudahAbsen tanpa tulis, dari data yang ada", () => {
    const k = M.putuskanAbsen(masukan({ absen: absenAda, skor: { poin: 12 } }));
    assert.deepEqual(k, { jenis: "sudahAbsen", hasil: { poin: 12, lintas: false, totalPoin: 12, waktuMs: T0 - 3000 } });
  });

  test("urutan kontrak: kode diperiksa SEBELUM sudahAbsen (kode 6 digit salah tetap dicatat)", () => {
    const k = M.putuskanAbsen(masukan({ absen: absenAda, bentuk: kodeSalah() }));
    assert.equal(k.jenis, "catatSalah");
    const t = M.putuskanAbsen(masukan({ absen: absenAda, bentuk: tokenSalah() }));
    assert.equal(t.jenis, "tolak");
  });

  test("terkunci tetap menolak walau absen sudah ada (kunci mendahului kode)", () => {
    const coba = cobaDok({ bukaKe: 1, gagalBeruntun: 0, totalTebakan: 5, jumlahKunci: 1, sampaiMs: T0 + 2 * MENIT });
    const k = M.putuskanAbsen(masukan({ absen: absenAda, coba }));
    assert.equal(galatDari(k).alasan, "terkunci");
  });

  test("sudahAbsen tidak menyentuh coba: tidak ada reset", () => {
    const coba = cobaDok({ bukaKe: 1, gagalBeruntun: 2, totalTebakan: 2, jumlahKunci: 0, sampaiMs: null });
    const k = M.putuskanAbsen(masukan({ absen: absenAda, coba }));
    assert.equal(k.jenis, "sudahAbsen");
    assert.equal("tulis" in k, false);
  });
});

describe("putuskanAbsen: abstrak yang sudah diterima (A-108)", () => {
  const abstrak = (status) => ({ uid: "u1", pertemuanId: PERTEMUAN, status, poin: 5 });
  const absenAda = { uid: "u1", poinDasar: 10, poinBonus: 0, lintasKelas: false, waktu: stempel(T0 - 3000) };
  const PESAN = "Abstrakmu untuk pertemuan ini sudah diterima, jadi kamu tidak perlu absen.";

  test("diterima menolak absen baru dengan token atau kode benar: failed-precondition abstrakDiterima, pesan persis kontrak, tanpa tulis", () => {
    for (const bentuk of [tokenSah(), kodeSah()]) {
      const k = M.putuskanAbsen(masukan({ abstrak: abstrak("diterima"), bentuk }));
      assert.equal(k.jenis, "tolak", `${bentuk.jenis}: bukan berhasil`);
      assert.deepEqual(k.galat, { kode: "failed-precondition", pesan: PESAN, alasan: "abstrakDiterima" });
      assert.deepEqual(G.keHttpsError(k.galat).details, { alasan: "abstrakDiterima" }, "details.alasan untuk klien");
    }
  });

  test("tebakan salah TIDAK dihitung: kode 6 digit atau token salah pada abstrak diterima tetap abstrakDiterima, bukan catatSalah", () => {
    for (const bentuk of [kodeSalah(), tokenSalah()]) {
      const k = M.putuskanAbsen(masukan({ abstrak: abstrak("diterima"), bentuk }));
      assert.equal(k.jenis, "tolak", `${bentuk.jenis}: tanpa catatSalah`);
      assert.equal(k.galat.alasan, "abstrakDiterima");
      assert.equal("coba" in k, false, "tidak ada keadaan coba yang akan ditulis");
    }
  });

  test("mendahului kunci percobaan: peserta terkunci atau terlaluBanyak tetap mendapat abstrakDiterima dan penghitungnya tidak bertambah", () => {
    const terkunci = cobaDok({ bukaKe: 1, gagalBeruntun: 0, totalTebakan: 5, jumlahKunci: 1, sampaiMs: T0 + 2 * MENIT });
    const menetap = cobaDok({ bukaKe: 1, gagalBeruntun: 0, totalTebakan: 15, jumlahKunci: 3, sampaiMs: null });
    for (const coba of [terkunci, menetap]) {
      for (const bentuk of [tokenSah(), kodeSah(), kodeSalah()]) {
        const k = M.putuskanAbsen(masukan({ abstrak: abstrak("diterima"), coba, bentuk }));
        assert.equal(k.jenis, "tolak");
        assert.equal(k.galat.alasan, "abstrakDiterima");
      }
    }
  });

  test("didahului pemeriksaan program, pemanggil, dan absen terbuka: orang luar tidak mendapat petunjuk tentang abstrak", () => {
    const diterima = abstrak("diterima");
    const kasus = [
      [{ program: program({ status: "selesai" }) }, "programTidakAktif"],
      [{ program: null }, "programTidakAktif"],
      [{ anggota: null }, "bukanAnggota"],
      [{ anggota: anggota({ programId: "prog2" }) }, "bukanAnggota"],
      [{ anggota: anggota({ peran: "tentor", kelas: null }) }, "bukanPeserta"],
      [{ anggota: anggota({ kelas: null }) }, "belumDapatKelas"],
      [{ pertemuan: pertemuan({ absenDibuka: false }) }, "absenTutup"],
      [{ pertemuan: null }, "absenTutup"],
    ];
    for (const [keadaan, alasan] of kasus) {
      for (const bentuk of [tokenSah(), kodeSalah()]) {
        const k = M.putuskanAbsen(masukan({ ...keadaan, abstrak: diterima, bentuk }));
        assert.equal(k.jenis, "tolak");
        assert.equal(k.galat.alasan, alasan, JSON.stringify(Object.keys(keadaan)));
      }
    }
  });

  test("abstrak diajukan, ditolak, tanpa abstrak, atau dokumen tanpa status tidak menghalangi hadir", () => {
    for (const a of [abstrak("diajukan"), abstrak("ditolak"), null, undefined, {}, { status: "Diterima" }, { status: null }]) {
      const k = M.putuskanAbsen(masukan({ abstrak: a }));
      assert.equal(k.jenis, "berhasil", JSON.stringify(a));
      assert.equal(k.tulis.poinDasar, 10);
    }
    // Pemanggil lama yang tidak mengirim `abstrak` sama sekali (tes lain di berkas ini) juga tetap berhasil.
    assert.equal(M.putuskanAbsen(masukan()).jenis, "berhasil");
  });

  test("kode salah pada abstrak yang BUKAN diterima tetap dihitung seperti biasa", () => {
    for (const status of ["diajukan", "ditolak"]) {
      const k = M.putuskanAbsen(masukan({ abstrak: abstrak(status), bentuk: kodeSalah() }));
      assert.equal(k.jenis, "catatSalah", status);
      assert.equal(k.coba.totalTebakan, 1);
    }
  });

  test("data lama yang sudah punya absen DAN abstrak diterima dibiarkan: kode benar sudahAbsen, kode 6 digit salah dicatat, token salah ditolak biasa", () => {
    const lama = { absen: absenAda, skor: { poin: 15 }, abstrak: abstrak("diterima") };
    assert.deepEqual(M.putuskanAbsen(masukan({ ...lama })), { jenis: "sudahAbsen", hasil: { poin: 10, lintas: false, totalPoin: 15, waktuMs: T0 - 3000 } });
    assert.equal(M.putuskanAbsen(masukan({ ...lama, bentuk: kodeSalah() })).jenis, "catatSalah");
    const t = M.putuskanAbsen(masukan({ ...lama, bentuk: tokenSalah() }));
    assert.equal(t.jenis, "tolak");
    assert.equal(t.galat.alasan, "kodeTidakValid");
  });
});

describe("putuskanAbsen: admin di program uji", () => {
  const uji = (u = {}) => masukan({ program: program({ uji: true }), anggota: null, profil: profilAdmin(), ...u });

  test("admin mendapat poin, kelasAsal = kelas pertemuan, tidak lintas, ditandai uji, nama dari profil", () => {
    const k = M.putuskanAbsen(uji());
    assert.equal(k.jenis, "berhasil");
    assert.equal(k.tulis.absen.kelasAsal, "A");
    assert.equal(k.tulis.absen.lintasKelas, false);
    assert.equal(k.tulis.absen.uji, true);
    assert.equal(k.tulis.poinDasar, 10);
    assert.deepEqual(k.tulis.skor, { ada: false, baru: { hadir: 1, lintas: 0, bonus: 0, abstrak: 0, hadiah: 0, koreksi: 0, poin: 10 }, nama: "Dewi K.", kelas: "A", uji: true });
    assert.deepEqual(S.periksaBentukDokumen("absen", { ...k.tulis.absen, waktu: stempel(T0) }, `${PERTEMUAN}_u1`), []);
  });

  test("admin di kelas lain tetap tidak dihitung lintas", () => {
    const k = M.putuskanAbsen(uji({ pertemuanId: "B_pu_1", kelasPertemuan: "B", bentuk: dengan("token", kodeJendela(W, { pid: "B_pu_1" }).token) }));
    assert.equal(k.jenis, "berhasil");
    assert.equal(k.tulis.absen.kelasAsal, "B");
    assert.equal(k.tulis.absen.lintasKelas, false);
  });

  test("admin di program biasa ditolak (bukanAnggota) walau kodenya benar", () => {
    const k = M.putuskanAbsen(uji({ program: program({ uji: false }) }));
    assert.equal(galatDari(k).alasan, "bukanAnggota");
  });
});

describe("putuskanAbsen: galat dan urutannya", () => {
  test("programTidakAktif didahulukan di atas semua keadaan lain", () => {
    const k = M.putuskanAbsen(
      masukan({
        program: program({ status: "selesai" }),
        anggota: null,
        pertemuan: null,
        rahasia: null,
        coba: cobaDok({ bukaKe: 1, gagalBeruntun: 0, totalTebakan: 15, jumlahKunci: 3, sampaiMs: null }),
      }),
    );
    assert.equal(galatDari(k).alasan, "programTidakAktif");
  });

  test("orang luar mendapat galat yang sama untuk kode benar maupun salah dan tidak pernah dicatat", () => {
    const luar = [
      { anggota: null },
      { anggota: anggota({ programId: "prog2" }) },
      { anggota: anggota({ status: "menunggu" }) },
      { anggota: anggota({ status: "menunggu", peran: "tentor", kelas: null }) },
    ];
    const bentuk = [tokenSah(), tokenSalah(), kodeSah(), kodeSalah()];
    const keadaan = [{}, { pertemuan: pertemuan({ absenDibuka: false }) }, { pertemuan: null }, { rahasia: null }];
    for (const l of luar) {
      for (const b of bentuk) {
        for (const e of keadaan) {
          const k = M.putuskanAbsen(masukan({ ...l, ...e, bentuk: b }));
          assert.equal(k.jenis, "tolak", "tidak ada catatSalah untuk orang luar");
          assert.deepEqual(k.galat, M.galatAbsen("bukanAnggota"));
        }
      }
    }
  });

  test("bukanPeserta dan belumDapatKelas juga mendahului kode dan keadaan absen", () => {
    for (const b of [tokenSah(), kodeSalah()]) {
      assert.deepEqual(galatDari(M.putuskanAbsen(masukan({ anggota: anggota({ peran: "tentor" }), bentuk: b, pertemuan: null }))), M.galatAbsen("bukanPeserta"));
      assert.deepEqual(galatDari(M.putuskanAbsen(masukan({ anggota: anggota({ kelas: null }), bentuk: b, pertemuan: null }))), M.galatAbsen("belumDapatKelas"));
    }
  });

  test("absenTutup (absen tertutup, kedaluwarsa, atau rahasia tidak sah) mendahului kunci dan kode; kode salah tidak dicatat", () => {
    const terkunci = cobaDok({ bukaKe: 1, gagalBeruntun: 0, totalTebakan: 5, jumlahKunci: 1, sampaiMs: T0 + MENIT });
    const kasus = [
      { pertemuan: pertemuan({ absenDibuka: false }) },
      { pertemuan: pertemuan({ absenSampai: stempel(T0) }) },
      { pertemuan: null },
      { rahasia: null },
      { rahasia: rahasia({ bukaKe: 2 }) },
      { rahasia: rahasia({ kunci: "xyz" }) },
      { rahasia: rahasia({ periodeDetik: 1 }) },
    ];
    for (const e of kasus) {
      for (const b of [tokenSah(), kodeSalah()]) {
        const k = M.putuskanAbsen(masukan({ ...e, coba: terkunci, bentuk: b }));
        assert.equal(k.jenis, "tolak");
        assert.deepEqual(k.galat, M.galatAbsen("absenTutup"));
      }
    }
  });

  test("kunci mendahului kode: terkunci menolak token dan kode, benar maupun salah, tanpa mencatat", () => {
    const coba = cobaDok({ bukaKe: 1, gagalBeruntun: 0, totalTebakan: 5, jumlahKunci: 1, sampaiMs: T0 + 287_000 });
    for (const b of [tokenSah(), kodeSah(), tokenSalah(), kodeSalah()]) {
      const k = M.putuskanAbsen(masukan({ coba, bentuk: b }));
      assert.equal(k.jenis, "tolak");
      assert.equal(k.galat.alasan, "terkunci");
      assert.equal(k.galat.sisaDetik, 287);
      assert.equal(k.galat.pesan, "Terlalu banyak percobaan. Coba lagi dalam 5 menit.");
    }
    // kunci sudah lewat (batas eksklusif): boleh lagi
    const lewat = cobaDok({ bukaKe: 1, gagalBeruntun: 0, totalTebakan: 5, jumlahKunci: 1, sampaiMs: T0 });
    assert.equal(M.putuskanAbsen(masukan({ coba: lewat })).jenis, "berhasil");
  });

  test("terlaluBanyak: 15 tebakan atau 3 kunci, menetap walau kunci lewat, didahulukan atas terkunci", () => {
    const kasus = [
      cobaDok({ bukaKe: 1, gagalBeruntun: 0, totalTebakan: 15, jumlahKunci: 2, sampaiMs: null }),
      cobaDok({ bukaKe: 1, gagalBeruntun: 0, totalTebakan: 10, jumlahKunci: 3, sampaiMs: T0 - 1_000_000 }),
      cobaDok({ bukaKe: 1, gagalBeruntun: 0, totalTebakan: 15, jumlahKunci: 3, sampaiMs: T0 + 5 * MENIT }),
    ];
    for (const coba of kasus) {
      for (const b of [tokenSah(), kodeSah(), kodeSalah()]) {
        const k = M.putuskanAbsen(masukan({ coba, bentuk: b }));
        assert.equal(k.jenis, "tolak");
        assert.deepEqual(k.galat, M.galatAbsen("terlaluBanyak"));
        assert.equal("sisaDetik" in k.galat, false);
      }
    }
  });

  test("coba milik pembukaan lain dianggap nol (reset implisit lewat bukaKe)", () => {
    const lama = cobaDok({ bukaKe: 1, gagalBeruntun: 0, totalTebakan: 15, jumlahKunci: 3, sampaiMs: T0 + 5 * MENIT });
    const k = M.putuskanAbsen(
      masukan({
        coba: lama,
        pertemuan: pertemuan({ bukaKe: 2 }),
        rahasia: rahasia({ bukaKe: 2 }),
        bentuk: dengan("token", kodeJendela(W, { bukaKe: 2 }).token),
      }),
    );
    assert.equal(k.jenis, "berhasil");
    assert.equal(k.tulis.resetCoba, null, "coba lama bukan milik pembukaan ini: tak perlu ditulis");
  });

  test("token salah: ditolak kodeTidakValid tanpa mencatat apa pun", () => {
    const k = M.putuskanAbsen(masukan({ bentuk: tokenSalah() }));
    assert.deepEqual(k, { jenis: "tolak", galat: M.galatAbsen("kodeTidakValid") });
  });

  test("kode 6 digit salah: dicatat (gagalBeruntun+1, totalTebakan+1) dan galat kodeTidakValid menyertainya", () => {
    const k = M.putuskanAbsen(masukan({ bentuk: kodeSalah() }));
    assert.equal(k.jenis, "catatSalah");
    assert.deepEqual(k.galat, M.galatAbsen("kodeTidakValid"));
    assert.deepEqual(k.coba, { bukaKe: 1, gagalBeruntun: 1, totalTebakan: 1, jumlahKunci: 0, sampaiMs: null });
  });

  test("simulasi berurutan: lima kode salah mengunci 5 menit, enam kali mengunci tiga kali menjadi menetap", () => {
    let coba = null;
    let sekarang = T0;
    const hasil = [];
    for (let i = 0; i < 40 && hasil.at(-1)?.alasan !== "terlaluBanyak"; i++) {
      const k = M.putuskanAbsen(masukan({ coba, sekarangMs: sekarang, bentuk: kodeSalah() }));
      if (k.jenis === "catatSalah") {
        coba = cobaDok(k.coba);
        hasil.push({ alasan: "kodeTidakValid", total: k.coba.totalTebakan, kunci: k.coba.jumlahKunci });
      } else {
        assert.equal(k.jenis, "tolak");
        hasil.push({ alasan: k.galat.alasan, sisa: k.galat.sisaDetik });
        if (k.galat.alasan === "terkunci") sekarang += k.galat.sisaDetik * 1000;
      }
    }
    const alasan = hasil.map((h) => h.alasan);
    assert.deepEqual(alasan, [
      ...Array(5).fill("kodeTidakValid"), "terkunci",
      ...Array(5).fill("kodeTidakValid"), "terkunci",
      ...Array(5).fill("kodeTidakValid"), "terlaluBanyak",
    ]);
    assert.equal(hasil[5].sisa, 300);
    assert.equal(hasil.filter((h) => h.alasan === "kodeTidakValid").length, 15, "tepat 15 tebakan yang pernah dievaluasi");
  });

  test("kode benar mereset penghitung yang berisi (batasCoba.catatBerhasil), dan tidak menulis bila sudah nol", () => {
    const berisi = cobaDok({ bukaKe: 1, gagalBeruntun: 3, totalTebakan: 3, jumlahKunci: 0, sampaiMs: null });
    assert.deepEqual(M.putuskanAbsen(masukan({ coba: berisi })).tulis.resetCoba, B.keadaanNol(1));
    const kunciLewat = cobaDok({ bukaKe: 1, gagalBeruntun: 0, totalTebakan: 5, jumlahKunci: 1, sampaiMs: T0 - 1 });
    assert.deepEqual(M.putuskanAbsen(masukan({ coba: kunciLewat })).tulis.resetCoba, B.keadaanNol(1));
    const nol = cobaDok({ bukaKe: 1, gagalBeruntun: 0, totalTebakan: 0, jumlahKunci: 0, sampaiMs: null });
    assert.equal(M.putuskanAbsen(masukan({ coba: nol })).tulis.resetCoba, null);
    assert.equal(M.putuskanAbsen(masukan({ coba: null })).tulis.resetCoba, null);
  });

  test("tidak mengubah masukan", () => {
    const m = masukan({ coba: cobaDok({ bukaKe: 1, gagalBeruntun: 1, totalTebakan: 1, jumlahKunci: 0, sampaiMs: null }), skor: { poin: 5, hadir: 1, lintas: 0, bonus: 0, abstrak: 0, hadiah: 0, koreksi: 0 } });
    const salinan = JSON.stringify(m);
    M.putuskanAbsen(m);
    M.putuskanAbsen({ ...m, bentuk: kodeSalah() });
    assert.equal(JSON.stringify(m), salinan);
  });
});

// ---------------------------------------------------------------------------------------------
// Staf: periksaKonteksStaf, buka, tutup, kodeAbsen
// ---------------------------------------------------------------------------------------------

const staf = (u = {}) => ({ admin: false, fasilitator: true, program: program(), pertemuan: pertemuan(), sekarangMs: T0, ...u });

describe("periksaKonteksStaf", () => {
  const cek = (aksi, u = {}) => P.periksaKonteksStaf({ aksi, ...staf(u) });

  test("bukan fasilitator slot dan bukan admin: permission-denied dengan pesan per aksi, apa pun keadaan program", () => {
    for (const aksi of ["buka", "tutup", "kodeAbsen"]) {
      for (const u of [{}, { program: null }, { program: program({ status: "selesai" }) }, { pertemuan: null }]) {
        const g = cek(aksi, { admin: false, fasilitator: false, ...u });
        assert.equal(g.kode, "permission-denied");
        assert.equal(g.pesan, P.PESAN_BUKAN_STAF[aksi]);
        assert.equal(g.alasan, undefined);
      }
    }
    assert.equal(P.PESAN_BUKAN_STAF.buka, "Hanya fasilitator kelas ini yang bisa membuka absensi.");
  });

  test("urutan: program ada, bimbel, aktif; lalu pertemuan ada", () => {
    for (const aksi of ["buka", "tutup", "kodeAbsen"]) {
      assert.deepEqual(cek(aksi, { program: null }), { kode: "not-found", pesan: "Program tidak ditemukan." });
      assert.deepEqual(cek(aksi, { program: program({ jenis: "seminar" }) }), { kode: "failed-precondition", pesan: "Fitur ini hanya untuk program bimbel." });
      for (const status of ["selesai", "dihapus"]) {
        assert.deepEqual(cek(aksi, { program: program({ status }) }), { kode: "failed-precondition", pesan: "Program ini sudah tidak aktif.", alasan: "programTidakAktif" });
      }
      assert.equal(cek(aksi, { program: program({ berakhir: stempel(T0) }) }).alasan, "programTidakAktif");
      assert.deepEqual(cek(aksi, { pertemuan: null }), { kode: "not-found", pesan: "Pertemuan tidak ditemukan." });
      assert.equal(cek(aksi), null);
      assert.equal(cek(aksi, { admin: true, fasilitator: false }), null);
    }
  });

  test("pesan 'hanya bimbel' sama dengan wajibBimbel di program/umum.ts", () => {
    assert.throws(() => U.wajibBimbel({ jenis: "seminar" }), (e) => e.message === P.PESAN_HANYA_BIMBEL && e.code === "failed-precondition");
  });
});

describe("putuskanBuka", () => {
  const buka = (u = {}) =>
    P.putuskanBuka({
      ...staf({ pertemuan: pertemuan({ absenDibuka: false, absenSampai: null, bukaKe: 0 }) }),
      rahasia: null,
      rotasi: false,
      ...u,
    });

  test("pertemuan tertutup: rahasia baru, bukaKe 1, absenSampai = sekarang + absenMenit, periode snapshot dari kodeDetik", () => {
    assert.deepEqual(buka(), { jenis: "buka", bukaKe: 1, absenSampaiMs: T0 + 120 * MENIT, periodeDetik: 60 });
    const poin = { ...program().poin, absenMenit: 45, kodeDetik: 25 };
    assert.deepEqual(buka({ program: program({ poin }) }), { jenis: "buka", bukaKe: 1, absenSampaiMs: T0 + 45 * MENIT, periodeDetik: 25 });
    assert.deepEqual(buka({ program: program({ poin: undefined }) }), { jenis: "buka", bukaKe: 1, absenSampaiMs: T0 + 120 * MENIT, periodeDetik: 60 });
  });

  test("bukaKe naik dari yang tertinggi antara pertemuan dan rahasia", () => {
    const tutupLama = pertemuan({ absenDibuka: false, absenSampai: stempel(T0 - MENIT), bukaKe: 3 });
    assert.equal(buka({ pertemuan: tutupLama, rahasia: rahasia({ bukaKe: 3 }) }).bukaKe, 4);
    assert.equal(buka({ pertemuan: tutupLama, rahasia: rahasia({ bukaKe: 9 }) }).bukaKe, 10, "rahasia lebih tinggi: tetap lebih besar dari semua yang pernah dipakai");
    assert.equal(buka({ pertemuan: pertemuan({ absenDibuka: false, bukaKe: "x" }) }).bukaKe, 1);
  });

  test("sudah terbuka dan bukan rotasi: keadaan sekarang dikembalikan tanpa memutar rahasia", () => {
    const k = buka({ pertemuan: pertemuan(), rahasia: rahasia() });
    assert.deepEqual(k, { jenis: "kembalikan", absenSampaiMs: T0 + 60 * MENIT, bukaKe: 1 });
  });

  test("rotasi memutar walau terbuka: bukaKe naik dan absenSampai diperbarui", () => {
    const k = buka({ pertemuan: pertemuan(), rahasia: rahasia(), rotasi: true });
    assert.deepEqual(k, { jenis: "buka", bukaKe: 2, absenSampaiMs: T0 + 120 * MENIT, periodeDetik: 60 });
  });

  test("terbuka tetapi sudah kedaluwarsa (absenSampai lewat atau sama dengan sekarang): dibuka ulang", () => {
    for (const sampai of [T0, T0 - 1]) {
      const k = buka({ pertemuan: pertemuan({ absenSampai: stempel(sampai) }), rahasia: rahasia() });
      assert.equal(k.jenis, "buka");
      assert.equal(k.bukaKe, 2);
    }
  });

  test("tampak terbuka tetapi rahasia hilang atau tidak sinkron: dibuka ulang (memulihkan keadaan rusak)", () => {
    for (const r of [null, rahasia({ bukaKe: 5 }), rahasia({ kunci: "salah" })]) {
      const k = buka({ pertemuan: pertemuan(), rahasia: r });
      assert.equal(k.jenis, "buka");
      assert.ok(k.bukaKe >= 2);
    }
  });

  test("jendela fasilitator: dari mulai-60 menit sampai selesai+180 menit, kedua ujung inklusif", () => {
    const di = (mulai, selesai, u = {}) => buka({ pertemuan: pertemuan({ absenDibuka: false, absenSampai: null, bukaKe: 0, mulai: stempel(mulai), selesai: stempel(selesai) }), ...u });
    const durasi = 120 * MENIT;
    assert.equal(di(T0 + 60 * MENIT, T0 + 60 * MENIT + durasi).jenis, "buka", "tepat 60 menit sebelum mulai");
    const awal = di(T0 + 60 * MENIT + 1, T0 + 60 * MENIT + 1 + durasi);
    assert.equal(awal.jenis, "tolak");
    assert.deepEqual(awal.galat, { kode: "failed-precondition", pesan: "Absensi baru bisa dibuka 60 menit sebelum kelas." });
    assert.equal(di(T0 - durasi - 180 * MENIT, T0 - 180 * MENIT).jenis, "buka", "tepat selesai+180 menit");
    const akhir = di(T0 - durasi - 180 * MENIT - 1, T0 - 180 * MENIT - 1);
    assert.equal(akhir.jenis, "tolak");
    assert.deepEqual(akhir.galat, { kode: "failed-precondition", pesan: "Waktu untuk membuka absensi sudah lewat." });
  });

  test("admin bebas jendela, tetapi pertemuan tanpa jadwal ditolak untuk semua", () => {
    const jauh = pertemuan({ absenDibuka: false, absenSampai: null, bukaKe: 0, mulai: stempel(T0 + 30 * HARI), selesai: stempel(T0 + 30 * HARI + 2 * 60 * MENIT) });
    assert.equal(buka({ admin: true, fasilitator: false, pertemuan: jauh }).jenis, "buka");
    const lampau = pertemuan({ absenDibuka: false, absenSampai: null, bukaKe: 0, mulai: stempel(T0 - 30 * HARI), selesai: stempel(T0 - 30 * HARI + 2 * 60 * MENIT) });
    assert.equal(buka({ admin: true, fasilitator: false, pertemuan: lampau }).jenis, "buka");
    assert.equal(buka({ pertemuan: jauh }).jenis, "tolak", "fasilitator tetap terikat jendela");
    const tanpaJadwal = pertemuan({ absenDibuka: false, absenSampai: null, bukaKe: 0, mulai: null, selesai: null });
    for (const admin of [false, true]) {
      const k = buka({ admin, fasilitator: !admin, pertemuan: tanpaJadwal });
      assert.equal(k.jenis, "tolak");
      assert.deepEqual(k.galat, { kode: "failed-precondition", pesan: "Jadwal pertemuan belum diatur admin." });
    }
  });

  test("galat konteks diteruskan: bukan staf, program tidak aktif, pertemuan hilang", () => {
    assert.equal(buka({ admin: false, fasilitator: false }).galat.kode, "permission-denied");
    assert.equal(buka({ program: program({ status: "selesai" }) }).galat.alasan, "programTidakAktif");
    assert.equal(buka({ pertemuan: null }).galat.kode, "not-found");
  });

  test("jendela diperiksa sebelum keadaan terbuka: di luar jendela, buka ulang ditolak walau sudah terbuka", () => {
    const k = buka({ pertemuan: pertemuan({ mulai: stempel(T0 + 5 * 60 * MENIT), selesai: stempel(T0 + 7 * 60 * MENIT) }), rahasia: rahasia() });
    assert.equal(k.jenis, "tolak");
  });
});

describe("putuskanTutup", () => {
  test("terbuka: tutup dengan absenSampai = sekarang", () => {
    assert.deepEqual(P.putuskanTutup(staf()), { jenis: "tutup", absenSampaiMs: T0 });
  });

  test("sudah tertutup (absenDibuka false): idempoten, tanpa tulis", () => {
    assert.deepEqual(P.putuskanTutup(staf({ pertemuan: pertemuan({ absenDibuka: false, absenSampai: stempel(T0 - 1000) }) })), { jenis: "sudahTutup" });
    assert.deepEqual(P.putuskanTutup(staf({ pertemuan: pertemuan({ absenDibuka: false, absenSampai: null, bukaKe: 0 }) })), { jenis: "sudahTutup" });
  });

  test("terbuka tetapi sudah kedaluwarsa: absenDibuka dibersihkan dan absenSampai tidak dimajukan", () => {
    assert.deepEqual(P.putuskanTutup(staf({ pertemuan: pertemuan({ absenSampai: stempel(T0 - 5000) }) })), { jenis: "tutup", absenSampaiMs: T0 - 5000 });
    assert.deepEqual(P.putuskanTutup(staf({ pertemuan: pertemuan({ absenSampai: null }) })), { jenis: "tutup", absenSampaiMs: T0 });
  });

  test("tanpa syarat jadwal atau jendela; admin boleh; bukan staf ditolak; program tidak aktif ditolak", () => {
    assert.equal(P.putuskanTutup(staf({ pertemuan: pertemuan({ mulai: null, selesai: null }) })).jenis, "tutup", "absen yang terlanjur terbuka selalu bisa ditutup");
    assert.equal(P.putuskanTutup(staf({ admin: true, fasilitator: false })).jenis, "tutup");
    const luar = P.putuskanTutup(staf({ fasilitator: false }));
    assert.equal(luar.galat.kode, "permission-denied");
    assert.equal(luar.galat.pesan, "Hanya fasilitator kelas ini yang bisa menutup absensi.");
    assert.equal(P.putuskanTutup(staf({ program: program({ status: "selesai" }) })).galat.alasan, "programTidakAktif");
    assert.equal(P.putuskanTutup(staf({ pertemuan: null })).galat.kode, "not-found");
  });
});

describe("siapkanKodeAbsen", () => {
  const siap = (u = {}) => P.siapkanKodeAbsen({ ...staf(), rahasia: rahasia(), ...u }, PERTEMUAN);

  test("keluaran: enam jendela mulai dari sekarang, konsisten dengan turunkanKode, kunci persis kontrak, tanpa rahasia", () => {
    const h = siap();
    assert.equal(h.jenis, "ok");
    const k = h.keluaran;
    assert.deepEqual(Object.keys(k).sort(), ["absenSampaiMs", "bukaKe", "daftar", "periodeDetik", "sekarangMs"]);
    assert.equal(k.sekarangMs, T0);
    assert.equal(k.periodeDetik, 60);
    assert.equal(k.bukaKe, 1);
    assert.equal(k.absenSampaiMs, T0 + 60 * MENIT);
    assert.equal(k.daftar.length, 6);
    k.daftar.forEach((d, i) => {
      assert.deepEqual(Object.keys(d).sort(), ["berlakuSampaiMs", "kode", "mulaiMs", "token"]);
      const w = W + i;
      assert.equal(d.mulaiMs, w * 60_000);
      assert.equal(d.berlakuSampaiMs, (w + 2) * 60_000);
      assert.deepEqual({ token: d.token, kode: d.kode }, kodeJendela(w));
    });
    assert.equal(JSON.stringify(k).includes(RAHASIA), false, "rahasia tidak ikut keluar");
    assert.deepEqual(S.periksaKeluaran("kodeAbsen", k), []);
  });

  test("periode snapshot dari rahasia, bukan dari program", () => {
    const k = siap({ rahasia: rahasia({ periodeDetik: 20 }), program: program({ poin: { ...program().poin, kodeDetik: 300 } }) }).keluaran;
    assert.equal(k.periodeDetik, 20);
    const w20 = KJ.nomorJendela(T0, 20);
    assert.equal(k.daftar[0].mulaiMs, w20 * 20_000);
    assert.equal(k.daftar[1].mulaiMs - k.daftar[0].mulaiMs, 20_000);
    assert.equal(k.daftar[0].token, KJ.turunkanKode(RAHASIA, PERTEMUAN, 1, w20).token);
  });

  test("bukaKe baru menghasilkan kode berbeda", () => {
    const a = siap().keluaran.daftar[0];
    const b = siap({ pertemuan: pertemuan({ bukaKe: 2 }), rahasia: rahasia({ bukaKe: 2 }) }).keluaran.daftar[0];
    assert.notEqual(a.token, b.token);
    assert.notEqual(a.kode, b.kode);
  });

  test("absen tertutup atau kedaluwarsa atau rahasia tidak sah: failed-precondition absenTutup", () => {
    const tutupGalat = { kode: "failed-precondition", pesan: "Absensi belum dibuka atau sudah ditutup.", alasan: "absenTutup" };
    for (const u of [
      { pertemuan: pertemuan({ absenDibuka: false }) },
      { pertemuan: pertemuan({ absenSampai: stempel(T0) }) },
      { pertemuan: pertemuan({ absenSampai: null }) },
      { rahasia: null },
      { rahasia: rahasia({ bukaKe: 2 }) },
      { rahasia: rahasia({ kunci: "salah" }) },
    ]) {
      assert.deepEqual(siap(u), { jenis: "tolak", galat: tutupGalat });
    }
  });

  test("bukan staf, program tidak aktif, pertemuan hilang: galat konteks", () => {
    assert.equal(siap({ admin: false, fasilitator: false }).galat.pesan, "Hanya fasilitator kelas ini yang bisa menampilkan kode absensi.");
    assert.equal(siap({ program: program({ status: "selesai" }) }).galat.alasan, "programTidakAktif");
    assert.equal(siap({ pertemuan: null }).galat.kode, "not-found");
    assert.equal(siap({ admin: true, fasilitator: false }).jenis, "ok");
  });
});

// ---------------------------------------------------------------------------------------------
// Antrean per kunci dan pengenal galat Firestore
// ---------------------------------------------------------------------------------------------

describe("berurutan (antrean per kunci)", () => {
  const tidur = (ms) => new Promise((r) => setTimeout(r, ms));

  test("kunci sama: berjalan satu per satu menurut kedatangan; hasil dan galat diteruskan", async () => {
    const urutan = [];
    let bersamaan = 0;
    let puncak = 0;
    const tugas = (nama, ms, galat = false) => () =>
      (async () => {
        bersamaan += 1;
        puncak = Math.max(puncak, bersamaan);
        urutan.push(`mulai ${nama}`);
        await tidur(ms);
        urutan.push(`selesai ${nama}`);
        bersamaan -= 1;
        if (galat) throw new Error(`galat ${nama}`);
        return nama;
      })();
    const hasil = await Promise.allSettled([A.berurutan("k", tugas("a", 30)), A.berurutan("k", tugas("b", 5, true)), A.berurutan("k", tugas("c", 1))]);
    assert.deepEqual(hasil.map((h) => (h.status === "fulfilled" ? h.value : h.reason.message)), ["a", "galat b", "c"]);
    assert.deepEqual(urutan, ["mulai a", "selesai a", "mulai b", "selesai b", "mulai c", "selesai c"]);
    assert.equal(puncak, 1);
    assert.equal(A.jumlahAntrean(), 0, "antrean dibersihkan");
  });

  test("kunci berbeda berjalan bersamaan", async () => {
    let bersamaan = 0;
    let puncak = 0;
    const kerja = async () => {
      bersamaan += 1;
      puncak = Math.max(puncak, bersamaan);
      await tidur(20);
      bersamaan -= 1;
    };
    await Promise.all(["a", "b", "c", "d"].map((k) => A.berurutan(k, kerja)));
    assert.equal(puncak, 4);
    assert.equal(A.jumlahAntrean(), 0);
  });

  test("galat tidak memblokir pekerjaan berikutnya dan kunci dipakai ulang setelah kosong", async () => {
    await assert.rejects(A.berurutan("x", async () => Promise.reject(new Error("rusak"))), /rusak/);
    assert.equal(await A.berurutan("x", async () => 7), 7);
    assert.equal(A.jumlahAntrean(), 0);
  });

  test("banyak pekerjaan kunci sama tetap berurutan", async () => {
    const urutan = [];
    await Promise.all(Array.from({ length: 25 }, (_, i) => A.berurutan("ramai", async () => {
      await tidur(i % 3);
      urutan.push(i);
    })));
    assert.deepEqual(urutan, Array.from({ length: 25 }, (_, i) => i));
  });
});

describe("pengenal galat Firestore", () => {
  test("galatSudahAda: ALREADY_EXISTS dalam tiga bentuk, selain itu bukan", () => {
    assert.equal(T.galatSudahAda({ code: 6 }), true);
    assert.equal(T.galatSudahAda({ code: "already-exists" }), true);
    assert.equal(T.galatSudahAda({ code: "ALREADY_EXISTS" }), true);
    for (const x of [{ code: 10 }, { code: 3 }, null, undefined, "x", {}, new Error("x")]) assert.equal(T.galatSudahAda(x), false);
  });

  test("transaksiTertutup: INVALID_ARGUMENT 'Transaction is invalid or closed' saja", () => {
    assert.equal(T.transaksiTertutup({ code: 3, message: "3 INVALID_ARGUMENT: Transaction is invalid or closed." }), true);
    assert.equal(T.transaksiTertutup({ code: "invalid-argument", message: "transaction is invalid or closed" }), true);
    assert.equal(T.transaksiTertutup({ code: 3, message: "bad field" }), false);
    assert.equal(T.transaksiTertutup({ code: 10, message: "Transaction is invalid or closed" }), false);
    assert.equal(T.transaksiTertutup(null), false);
  });
});

// ---------------------------------------------------------------------------------------------
// Lapisan transaksi dengan Firestore palsu
// ---------------------------------------------------------------------------------------------

/**
 * Firestore palsu seperlunya: rujukan berjalur (`collection().doc().collection().doc()`), `getAll`, `get`, query `count()`, dan
 * `runTransaction` dengan transaksi yang merekam tulisan. `dok`: peta jalur ke data (boleh diubah tes di tengah jalan).
 * `jalankan(fn, tx, ke)` menimpa perilaku `runTransaction` (mis. melempar galat Firestore); bawaannya menjalankan `fn(tx)`.
 *
 * Query peringkat TIDAK lagi diabaikan: `where(kolom, operator, nilai)` dicatat di `catatan.kueri` bersama jalur koleksinya,
 * dan bila `skorPeringkat` (daftar `{poin}`) diberikan, `count()` menghitung dokumen yang BENAR-BENAR memenuhi operatornya
 * (operator yang tak dikenal melempar), sehingga mengubah `>` menjadi `>=` atau salah kolom mengubah peringkat dan menggagalkan tes.
 * Tanpa `skorPeringkat`, `count()` memberi `lebihBesar` tetap. `hitungMenggantung` membuat `count().get()` tidak pernah selesai
 * (nilai `tolakHitung` di `catatan` bisa dipakai tes untuk menolaknya belakangan); `galatHitung` menentukan galat `hitungGagal`.
 * `catatan.urutan` merekam urutan "baca" dan "tulis" di dalam transaksi.
 */
const OPERATOR_QUERY = {
  ">": (a, b) => a > b,
  ">=": (a, b) => a >= b,
  "<": (a, b) => a < b,
  "<=": (a, b) => a <= b,
  "==": (a, b) => a === b,
};

function dbPalsu(opsi = {}) {
  const { dok = {}, lebihBesar = 0, hitungGagal = false, hitungMenggantung = false, galatHitung, skorPeringkat, jalankan } = opsi;
  const catatan = { runTransaction: 0, getAll: 0, tulis: [], bacaTx: [], urutan: [], kueri: [], tolakHitung: null };
  const snap = (jalur) => {
    const ada = Object.hasOwn(dok, jalur);
    return { id: jalur.split("/").at(-1), exists: ada, ref: { path: jalur }, data: () => (ada ? dok[jalur] : undefined), get: (k) => (ada ? dok[jalur][k] : undefined) };
  };
  const ref = (jalur) => ({
    path: jalur,
    id: jalur.split("/").at(-1),
    get: async () => snap(jalur),
    collection: (nama) => ({
      doc: (id) => ref(`${jalur}/${nama}/${id}`),
      where: (kolom, operator, nilai) => {
        catatan.kueri.push({ koleksi: `${jalur}/${nama}`, kolom, operator, nilai });
        return {
          count: () => ({
            get: () => {
              if (hitungMenggantung) return new Promise((_, tolak) => (catatan.tolakHitung = tolak));
              return (async () => {
                if (hitungGagal) throw galatHitung ?? new Error("hitung gagal");
                let hitungan = lebihBesar;
                if (skorPeringkat !== undefined) {
                  const bandingkan = OPERATOR_QUERY[operator];
                  if (bandingkan === undefined) throw new Error(`operator query tidak didukung fake: ${operator}`);
                  hitungan = skorPeringkat.filter((d) => bandingkan(d[kolom], nilai)).length;
                }
                return { data: () => ({ count: Object.hasOwn(opsi, "hitungAneh") ? opsi.hitungAneh : hitungan }) };
              })();
            },
          }),
        };
      },
    }),
  });
  const tx = {
    getAll: async (...refs) => {
      catatan.bacaTx.push(refs.map((r) => r.path));
      catatan.urutan.push("baca");
      return refs.map((r) => snap(r.path));
    },
    create: (r, data) => {
      catatan.urutan.push("tulis");
      catatan.tulis.push({ jenis: "create", jalur: r.path, data });
    },
    set: (r, data) => {
      catatan.urutan.push("tulis");
      catatan.tulis.push({ jenis: "set", jalur: r.path, data });
    },
    update: (r, data) => {
      catatan.urutan.push("tulis");
      catatan.tulis.push({ jenis: "update", jalur: r.path, data });
    },
  };
  const db = {
    collection: (nama) => ({ doc: (id) => ref(`${nama}/${id}`) }),
    getAll: async (...refs) => {
      catatan.getAll += 1;
      return refs.map((r) => snap(r.path));
    },
    runTransaction: async (fn, opsiTx) => {
      catatan.runTransaction += 1;
      // Batas: kode yang kehilangan batas ulangan harus GAGAL cepat di sini, bukan menggantung tes dalam putaran tanpa akhir.
      if (catatan.runTransaction > 20) assert.fail(`transaksi diulang tanpa batas (${catatan.runTransaction} kali)`);
      catatan.opsiTransaksi = opsiTx;
      catatan.tulis.length = 0; // tiap percobaan mulai bersih, seperti SDK
      catatan.bacaTx.length = 0;
      catatan.urutan.length = 0;
      if (jalankan) return jalankan(fn, tx, catatan.runTransaction);
      return fn(tx);
    },
  };
  return { db, catatan, dok };
}

const jProgram = `program/${PID}`;
const jPertemuan = `${jProgram}/pertemuan/${PERTEMUAN}`;
const jAbsen = `${jProgram}/absen/${PERTEMUAN}_u1`;
const jSkor = `${jProgram}/skor/u1`;
const jAbstrak = `${jProgram}/abstrak/${PERTEMUAN}_u1`;
const jCoba = `${jPertemuan}/coba/u1`;
const dokDasar = (u = {}) => ({
  [jProgram]: program(),
  [jPertemuan]: pertemuan(),
  [`${jPertemuan}/rahasia/kunci`]: rahasia(),
  "keanggotaan/u1": anggota(),
  ...u,
});
const masukanTr = (u = {}) => ({ uid: "u1", programId: PID, pertemuanId: PERTEMUAN, kelas: "A", mapel: "pu", fase: 1, bentuk: tokenSah(), ...u });
const ringkasTulis = (catatan) => catatan.tulis.map((w) => [w.jenis, w.jalur]);

describe("jalankanAbsen dengan Firestore palsu", () => {
  test("berhasil: satu transaksi, semua dokumen dibaca dalam satu getAll lalu absen (create), skor (set); peringkat dari count", async (t) => {
    t.mock.method(Date, "now", () => T0);
    const { db, catatan } = dbPalsu({ dok: dokDasar(), lebihBesar: 3 });
    const h = await T.jalankanAbsen(db, masukanTr());
    assert.equal(h.jenis, "selesai");
    assert.deepEqual(h.keluaran, { status: "berhasil", poin: 10, lintas: false, totalPoin: 10, peringkat: 4, waktuMs: T0, sekarangMs: T0 });
    assert.deepEqual(S.periksaKeluaran("absen", h.keluaran), []);
    assert.equal(catatan.runTransaction, 1);
    assert.deepEqual(
      catatan.bacaTx,
      [[jProgram, jPertemuan, `${jPertemuan}/rahasia/kunci`, jCoba, "keanggotaan/u1", jAbsen, jSkor, jAbstrak]],
      "semua bacaan sekaligus (termasuk abstrak, A-108), tanpa pengguna",
    );
    assert.deepEqual(catatan.urutan, ["baca", "tulis", "tulis"], "satu putaran baca, semua tulisan sesudahnya (abstrak dibaca sebelum tulisan pertama)");
    assert.deepEqual(catatan.opsiTransaksi, T.OPSI_TRANSAKSI_ABSEN, "opsi transaksi eksplisit (anggaran waktu)");
    assert.deepEqual(
      catatan.kueri,
      [{ koleksi: `${jProgram}/skor`, kolom: "poin", operator: ">", nilai: h.keluaran.totalPoin }],
      "peringkat = skor dengan poin LEBIH BESAR dari total peserta ini (seri berarti peringkat sama, A-61)",
    );
    assert.deepEqual(ringkasTulis(catatan), [["create", jAbsen], ["set", jSkor]], "tanpa tulisan ke coba, pertemuan, program, rahasia, atau abstrak");
    const { waktu, ...absen } = catatan.tulis[0].data;
    assert.ok(waktu.isEqual(FieldValue.serverTimestamp()), "waktu memakai stempel server");
    assert.deepEqual(absen, { uid: "u1", programId: PID, pertemuanId: PERTEMUAN, mapel: "pu", fase: 1, kelasAsal: "A", kelasPertemuan: "A", lintasKelas: false, poinDasar: 10, poinBonus: 0 });
    const { diperbarui, ...skor } = catatan.tulis[1].data;
    assert.ok(diperbarui.isEqual(FieldValue.serverTimestamp()));
    assert.deepEqual(skor, { uid: "u1", nama: "Siti A.", kelas: "A", poin: 10, hadir: 1, lintas: 0, bonus: 0, abstrak: 0, hadiah: 0, koreksi: 0 });
  });

  test("skor yang ada diperbarui dengan update (poin, hadir, lintas, kelas, diperbarui saja); lintas kelas tercatat", async (t) => {
    t.mock.method(Date, "now", () => T0);
    const dok = dokDasar({
      "keanggotaan/u1": anggota({ kelas: "B" }),
      [jSkor]: { uid: "u1", nama: "Siti A.", kelas: "B", poin: 25, hadir: 2, lintas: 0, bonus: 3, abstrak: 5, hadiah: 0, koreksi: 2 },
      [jProgram]: program({ poin: { ...program().poin, lintasKelas: 5 } }),
    });
    const { db, catatan } = dbPalsu({ dok });
    const h = await T.jalankanAbsen(db, masukanTr());
    assert.equal(h.keluaran.status, "berhasil");
    assert.equal(h.keluaran.lintas, true);
    assert.equal(h.keluaran.poin, 15);
    assert.equal(h.keluaran.totalPoin, 40);
    assert.deepEqual(ringkasTulis(catatan), [["create", jAbsen], ["update", jSkor]]);
    assert.equal(catatan.tulis[0].data.kelasAsal, "B");
    assert.equal(catatan.tulis[0].data.lintasKelas, true);
    const { diperbarui, ...ubah } = catatan.tulis[1].data;
    assert.ok(diperbarui.isEqual(FieldValue.serverTimestamp()));
    assert.deepEqual(ubah, { poin: 40, hadir: 3, lintas: 1, kelas: "B" });
  });

  test("kode berhasil mereset coba yang berisi (set nol); tanpa penghitung tidak menulis coba", async (t) => {
    t.mock.method(Date, "now", () => T0);
    const berisi = cobaDok({ bukaKe: 1, gagalBeruntun: 3, totalTebakan: 3, jumlahKunci: 0, sampaiMs: null });
    const { db, catatan } = dbPalsu({ dok: dokDasar({ [jCoba]: berisi }) });
    const h = await T.jalankanAbsen(db, masukanTr({ bentuk: kodeSah() }));
    assert.equal(h.keluaran.status, "berhasil");
    assert.deepEqual(ringkasTulis(catatan), [["create", jAbsen], ["set", jSkor], ["set", jCoba]]);
    const c = catatan.tulis[2].data;
    assert.deepEqual({ ...c, terakhir: c.terakhir.toMillis() }, { uid: "u1", bukaKe: 1, gagalBeruntun: 0, totalTebakan: 0, jumlahKunci: 0, sampai: null, terakhir: T0 });
  });

  test("kode 6 digit salah: coba ditulis (transaksi tetap commit) dan galat dikembalikan sebagai nilai; kelima menulis kunci 5 menit", async (t) => {
    t.mock.method(Date, "now", () => T0);
    const kosong = dbPalsu({ dok: dokDasar() });
    const h1 = await T.jalankanAbsen(kosong.db, masukanTr({ bentuk: kodeSalah() }));
    assert.deepEqual(h1, { jenis: "galat", galat: M.galatAbsen("kodeTidakValid") });
    assert.deepEqual(ringkasTulis(kosong.catatan), [["set", jCoba]]);
    const c1 = kosong.catatan.tulis[0].data;
    assert.deepEqual({ ...c1, terakhir: c1.terakhir.toMillis() }, { uid: "u1", bukaKe: 1, gagalBeruntun: 1, totalTebakan: 1, jumlahKunci: 0, sampai: null, terakhir: T0 });

    const keLima = dbPalsu({ dok: dokDasar({ [jCoba]: cobaDok({ bukaKe: 1, gagalBeruntun: 4, totalTebakan: 4, jumlahKunci: 0, sampaiMs: null }) }) });
    const h5 = await T.jalankanAbsen(keLima.db, masukanTr({ bentuk: kodeSalah() }));
    assert.equal(h5.galat.alasan, "kodeTidakValid");
    const c5 = keLima.catatan.tulis[0].data;
    assert.deepEqual(
      { ...c5, sampai: c5.sampai.toMillis(), terakhir: c5.terakhir.toMillis() },
      { uid: "u1", bukaKe: 1, gagalBeruntun: 0, totalTebakan: 5, jumlahKunci: 1, sampai: T0 + 5 * MENIT, terakhir: T0 },
    );
    assert.deepEqual(ringkasTulis(keLima.catatan), [["set", jCoba]], "tanpa absen atau skor");
  });

  test("token salah, terkunci, dan terlaluBanyak ditolak tanpa tulisan apa pun", async (t) => {
    t.mock.method(Date, "now", () => T0);
    const a = dbPalsu({ dok: dokDasar() });
    assert.deepEqual(await T.jalankanAbsen(a.db, masukanTr({ bentuk: tokenSalah() })), { jenis: "galat", galat: M.galatAbsen("kodeTidakValid") });
    assert.deepEqual(a.catatan.tulis, []);
    const terkunci = dbPalsu({ dok: dokDasar({ [jCoba]: cobaDok({ bukaKe: 1, gagalBeruntun: 0, totalTebakan: 5, jumlahKunci: 1, sampaiMs: T0 + 90_000 }) }) });
    const h = await T.jalankanAbsen(terkunci.db, masukanTr({ bentuk: kodeSah() }));
    assert.deepEqual(h.galat, M.galatTerkunci(90));
    assert.deepEqual(terkunci.catatan.tulis, []);
    const banyak = dbPalsu({ dok: dokDasar({ [jCoba]: cobaDok({ bukaKe: 1, gagalBeruntun: 0, totalTebakan: 15, jumlahKunci: 3, sampaiMs: null }) }) });
    assert.deepEqual((await T.jalankanAbsen(banyak.db, masukanTr())).galat, M.galatAbsen("terlaluBanyak"));
    assert.deepEqual(banyak.catatan.tulis, []);
  });

  test("abstrak diterima (A-108): dibaca di getAll yang sama, absen ditolak abstrakDiterima tanpa satu tulisan pun (juga untuk kode salah)", async (t) => {
    t.mock.method(Date, "now", () => T0);
    const dok = dokDasar({ [jAbstrak]: { uid: "u1", pertemuanId: PERTEMUAN, status: "diterima", poin: 5 } });
    for (const bentuk of [tokenSah(), kodeSah(), kodeSalah(), tokenSalah()]) {
      const { db, catatan } = dbPalsu({ dok });
      const h = await T.jalankanAbsen(db, masukanTr({ bentuk }));
      assert.deepEqual(h, { jenis: "galat", galat: M.galatAbsen("abstrakDiterima") }, bentuk.jenis);
      assert.equal(catatan.runTransaction, 1);
      assert.equal(catatan.bacaTx.length, 1, "abstrak dibaca di getAll transaksi yang sama, bukan bacaan terpisah");
      assert.ok(catatan.bacaTx[0].includes(jAbstrak));
      assert.deepEqual(catatan.tulis, [], `${bentuk.jenis}: tanpa absen, skor, maupun coba (tebakan tidak dihitung)`);
      assert.deepEqual(catatan.urutan, ["baca"]);
      assert.deepEqual(catatan.kueri, [], "tanpa hitung peringkat untuk absen yang ditolak");
    }
  });

  test("abstrak diajukan atau ditolak tidak menghalangi; abstrak diterima milik pertemuan lain tidak ikut dibaca", async (t) => {
    t.mock.method(Date, "now", () => T0);
    for (const status of ["diajukan", "ditolak"]) {
      const { db, catatan } = dbPalsu({ dok: dokDasar({ [jAbstrak]: { uid: "u1", pertemuanId: PERTEMUAN, status, poin: 0 } }) });
      const h = await T.jalankanAbsen(db, masukanTr());
      assert.equal(h.keluaran.status, "berhasil", status);
      assert.deepEqual(ringkasTulis(catatan), [["create", jAbsen], ["set", jSkor]], "abstrak hanya dibaca, tidak pernah ditulis");
    }
    const lain = dokDasar({ [`${jProgram}/abstrak/A_pu_2_u1`]: { status: "diterima" }, [`${jProgram}/abstrak/${PERTEMUAN}_u2`]: { status: "diterima" } });
    const { db } = dbPalsu({ dok: lain });
    assert.equal((await T.jalankanAbsen(db, masukanTr())).keluaran.status, "berhasil", "abstrak pertemuan lain dan peserta lain tidak menghalangi");
  });

  test("abstrak diterima pada admin di program uji juga dibaca setelah dokumen utama (profil tetap di posisi terakhir)", async (t) => {
    t.mock.method(Date, "now", () => T0);
    const dok = dokDasar({ [jProgram]: program({ uji: true }), "pengguna/u1": profilAdmin() });
    delete dok["keanggotaan/u1"];
    const { db, catatan } = dbPalsu({ dok });
    await T.jalankanAbsen(db, masukanTr());
    assert.deepEqual(catatan.bacaTx[0].slice(-2), [jAbstrak, "pengguna/u1"]);
  });

  test("orang luar, program tidak aktif, dan absen tertutup ditolak oleh pra-periksa: tanpa transaksi sama sekali", async (t) => {
    t.mock.method(Date, "now", () => T0);
    const kasus = [
      [dokDasar({ "keanggotaan/u1": anggota({ programId: "lain" }) }), "bukanAnggota"],
      [dokDasar({ [jProgram]: program({ status: "selesai" }) }), "programTidakAktif"],
      [dokDasar({ [jPertemuan]: pertemuan({ absenDibuka: false }) }), "absenTutup"],
      [{}, "programTidakAktif"],
    ];
    for (const [dok, alasan] of kasus) {
      const { db, catatan } = dbPalsu({ dok });
      const h = await T.jalankanAbsen(db, masukanTr());
      assert.equal(h.jenis, "galat");
      assert.equal(h.galat.alasan, alasan);
      assert.equal(catatan.runTransaction, 0, `${alasan}: tidak membuka transaksi`);
      assert.equal(catatan.getAll, 1, `${alasan}: satu pembacaan biasa`);
    }
  });

  test("ALREADY_EXISTS dari tx.create (klik ganda serentak): baca ulang dan kembalikan sudahAbsen dari data yang ada", async (t) => {
    t.mock.method(Date, "now", () => T0);
    const { db, catatan, dok } = dbPalsu({
      dok: dokDasar(),
      lebihBesar: 1,
      jalankan: async (fn, tx) => {
        await fn(tx); // membaca absen belum ada dan merencanakan create
        dok[jAbsen] = { uid: "u1", poinDasar: 10, poinBonus: 2, lintasKelas: false, waktu: stempel(T0 - 1500) }; // pemenang commit lebih dulu
        dok[jSkor] = { uid: "u1", poin: 12, hadir: 1 };
        throw Object.assign(new Error("6 ALREADY_EXISTS: entity already exists"), { code: 6 });
      },
    });
    const h = await T.jalankanAbsen(db, masukanTr());
    assert.equal(h.jenis, "selesai");
    assert.deepEqual(h.keluaran, { status: "sudahAbsen", poin: 12, lintas: false, totalPoin: 12, peringkat: 2, waktuMs: T0 - 1500, sekarangMs: T0 });
    assert.equal(catatan.runTransaction, 1, "tidak diulang");
  });

  test("ALREADY_EXISTS tetapi dokumen absen ternyata tidak ada: diulang paling banyak tiga kali lalu already-exists", async (t) => {
    t.mock.method(Date, "now", () => T0);
    const { db, catatan } = dbPalsu({
      dok: dokDasar(),
      jalankan: async () => {
        throw Object.assign(new Error("6 ALREADY_EXISTS"), { code: 6 });
      },
    });
    await assert.rejects(T.jalankanAbsen(db, masukanTr()), (e) => e.code === "already-exists" && e.message === "Data sudah ada.");
    assert.equal(catatan.runTransaction, 3);
  });

  test("ABORTED setelah percobaan ulang SDK menjadi aborted 'Server sedang sibuk. Coba lagi.'", async (t) => {
    t.mock.method(Date, "now", () => T0);
    const { db } = dbPalsu({
      dok: dokDasar(),
      jalankan: async () => {
        throw Object.assign(new Error("10 ABORTED: Transaction lock timeout."), { code: 10 });
      },
    });
    await assert.rejects(T.jalankanAbsen(db, masukanTr()), (e) => e.code === "aborted" && e.message === "Server sedang sibuk. Coba lagi.");
  });

  test("galat lain dari Firestore diteruskan apa adanya (bukan disamarkan sebagai sudahAbsen atau aborted)", async (t) => {
    t.mock.method(Date, "now", () => T0);
    const { db } = dbPalsu({
      dok: dokDasar(),
      jalankan: async () => {
        throw Object.assign(new Error("14 UNAVAILABLE"), { code: 14 });
      },
    });
    await assert.rejects(T.jalankanAbsen(db, masukanTr()), (e) => e.code === 14);
  });

  test("transaksi yang ditutup karena rebutan diulang dari awal; setelah empat kali menjadi aborted", async (t) => {
    t.mock.method(Date, "now", () => T0);
    const tertutup = () => Object.assign(new Error("3 INVALID_ARGUMENT: Transaction is invalid or closed."), { code: 3 });
    const pulih = dbPalsu({
      dok: dokDasar(),
      jalankan: async (fn, tx, ke) => {
        if (ke <= 2) throw tertutup();
        return fn(tx);
      },
    });
    const h = await T.jalankanAbsen(pulih.db, masukanTr());
    assert.equal(h.keluaran.status, "berhasil");
    assert.equal(pulih.catatan.runTransaction, 3);
    const gagal = dbPalsu({
      dok: dokDasar(),
      jalankan: async () => {
        throw tertutup();
      },
    });
    await assert.rejects(T.jalankanAbsen(gagal.db, masukanTr()), (e) => e.code === "aborted" && e.message === "Server sedang sibuk. Coba lagi.");
    assert.equal(gagal.catatan.runTransaction, 4);
  });

  test("putaran ulang transaksi tertutup berhenti setelah setengah timeout (15 detik), jauh sebelum empat putaran", async (t) => {
    let jam = T0;
    t.mock.method(Date, "now", () => jam);
    assert.equal(T.TENGGAT_ULANG_MS, (S.KONFIGURASI_FUNGSI.absen.timeoutSeconds * 1000) / 2, "setengah timeout fungsi absen, dari satu sumber");
    assert.equal(T.TENGGAT_ULANG_MS, 15_000);
    let panggilan = 0;
    const db = {
      runTransaction: async () => {
        panggilan += 1;
        if (panggilan > 8) assert.fail("transaksi diulang tanpa batas");
        jam += 10_000; // satu putaran penuh (percobaan ulang SDK dengan jeda) memakan 10 detik
        throw Object.assign(new Error("3 INVALID_ARGUMENT: Transaction is invalid or closed."), { code: 3 });
      },
    };
    await assert.rejects(T.jalankanMentah(db, async () => 1), (e) => e.code === "aborted" && e.message === "Server sedang sibuk. Coba lagi.");
    assert.equal(panggilan, 2, "putaran kedua berakhir di detik ke-20 (lewat tenggat 15 detik): tidak ada putaran ketiga dan keempat");
  });

  test("tenggat tidak mengubah jalur cepat: putaran ulang yang cepat tetap sampai empat putaran, dan opsi transaksi diteruskan", async (t) => {
    t.mock.method(Date, "now", () => T0);
    const opsiDiterima = [];
    let panggilan = 0;
    const db = {
      runTransaction: async (_fn, opsiTx) => {
        opsiDiterima.push(opsiTx);
        panggilan += 1;
        throw Object.assign(new Error("3 INVALID_ARGUMENT: Transaction is invalid or closed."), { code: 3 });
      },
    };
    await assert.rejects(T.jalankanMentah(db, async () => 1), (e) => e.code === "aborted");
    assert.equal(panggilan, 4);
    assert.deepEqual(opsiDiterima, Array(4).fill({ maxAttempts: 5 }));
    assert.deepEqual(T.OPSI_TRANSAKSI_ABSEN, { maxAttempts: 5 });
  });

  test("peringkat gagal dihitung: absen tetap berhasil dengan peringkat terbaik (1)", async (t) => {
    t.mock.method(Date, "now", () => T0);
    const { db } = dbPalsu({ dok: dokDasar(), hitungGagal: true });
    const h = await T.jalankanAbsen(db, masukanTr());
    assert.equal(h.keluaran.status, "berhasil");
    assert.equal(h.keluaran.peringkat, 1);
    assert.deepEqual(S.periksaKeluaran("absen", h.keluaran), []);
  });

  test("admin di program uji: profil ikut dibaca, absen dan skor ditandai uji, nama dari profil", async (t) => {
    t.mock.method(Date, "now", () => T0);
    const dok = dokDasar({ [jProgram]: program({ uji: true }), "pengguna/u1": profilAdmin() });
    delete dok["keanggotaan/u1"];
    const { db, catatan } = dbPalsu({ dok });
    const h = await T.jalankanAbsen(db, masukanTr());
    assert.equal(h.keluaran.status, "berhasil");
    assert.equal(h.keluaran.lintas, false);
    assert.deepEqual(catatan.bacaTx[0].at(-1), "pengguna/u1", "profil dibaca dalam transaksi yang sama");
    assert.deepEqual(ringkasTulis(catatan), [["create", jAbsen], ["set", jSkor]]);
    assert.equal(catatan.tulis[0].data.uji, true);
    assert.equal(catatan.tulis[1].data.uji, true);
    assert.equal(catatan.tulis[1].data.nama, "Dewi K.");
    assert.equal(catatan.tulis[1].data.kelas, "A");
  });

  test("uid yang bukan id dokumen aman ditolak sebelum menyentuh Firestore", async (t) => {
    t.mock.method(Date, "now", () => T0);
    const { db, catatan } = dbPalsu({ dok: dokDasar() });
    await assert.rejects(T.jalankanAbsen(db, masukanTr({ uid: "a/b" })), (e) => e.code === "invalid-argument");
    assert.equal(catatan.getAll, 0);
  });
});

describe("hitungPeringkat dan penjalan transaksi", () => {
  test("hitungPeringkat: 1 + hitungan; hitungan tak sah atau galat memberi 1 (dengan catatan peringatan di log)", async () => {
    for (const [lebih, harapan] of [[0, 1], [3, 4], [299, 300]]) {
      assert.equal(await T.hitungPeringkat(dbPalsu({ lebihBesar: lebih }).db, PID, 10), harapan);
    }
    for (const aneh of [NaN, -1, 1.5, "3", undefined, null]) {
      assert.equal(await T.hitungPeringkat(dbPalsu({ hitungAneh: aneh }).db, PID, 10), 1, `hitungan ${String(aneh)}`);
    }
    assert.equal(await T.hitungPeringkat(dbPalsu({ hitungGagal: true }).db, PID, 10), 1);
  });

  test("jalankanTransaksi: ABORTED menjadi aborted, HttpsError diteruskan, galat lain diteruskan; jalankanMentah tanpa pemetaan", async () => {
    const lempar = (galat) => ({ runTransaction: async () => Promise.reject(galat) });
    await assert.rejects(T.jalankanTransaksi(lempar({ code: 10 }), async () => 1), (e) => e.code === "aborted" && e.message === "Server sedang sibuk. Coba lagi.");
    await assert.rejects(T.jalankanTransaksi(lempar({ code: "ABORTED" }), async () => 1), (e) => e.code === "aborted");
    await assert.rejects(T.jalankanTransaksi(lempar({ code: 6 }), async () => 1), (e) => e.code === "already-exists");
    const sendiri = G.keHttpsError({ kode: "not-found", pesan: "Hilang." });
    await assert.rejects(T.jalankanTransaksi(lempar(sendiri), async () => 1), (e) => e === sendiri);
    const biasa = new Error("lain");
    await assert.rejects(T.jalankanTransaksi(lempar(biasa), async () => 1), (e) => e === biasa);
    await assert.rejects(T.jalankanMentah(lempar({ code: 10 }), async () => 1), (e) => e.code === 10, "jalankanMentah tidak memetakan");
    assert.equal(await T.jalankanTransaksi({ runTransaction: async (fn) => fn({}) }, async () => 7), 7);
  });
});

describe("hitungPeringkat: operator, batas waktu, dan isi log", () => {
  const skorPeringkat = [{ poin: 30 }, { poin: 20 }, { poin: 20 }, { poin: 10 }, { poin: 0 }];

  test("fake menghitung sungguhan: hanya poin yang LEBIH BESAR dihitung, jadi seri mendapat peringkat yang sama (A-61)", async () => {
    for (const [poin, harapan] of [[40, 1], [30, 1], [20, 2], [10, 4], [5, 5], [0, 5]]) {
      const { db, catatan } = dbPalsu({ skorPeringkat });
      assert.equal(await T.hitungPeringkat(db, PID, poin), harapan, `poin ${poin}`);
      assert.deepEqual(catatan.kueri, [{ koleksi: `${jProgram}/skor`, kolom: "poin", operator: ">", nilai: poin }]);
    }
  });

  test("jalankanAbsen memakai total sesudah absen untuk peringkat: tiga skor di atas 10 berarti peringkat 4, seri di 10 tidak dihitung", async (t) => {
    t.mock.method(Date, "now", () => T0);
    const { db, catatan } = dbPalsu({ dok: dokDasar(), skorPeringkat: [{ poin: 30 }, { poin: 20 }, { poin: 11 }, { poin: 10 }, { poin: 10 }] });
    const h = await T.jalankanAbsen(db, masukanTr());
    assert.equal(h.keluaran.totalPoin, 10);
    assert.equal(h.keluaran.peringkat, 4);
    assert.equal(catatan.kueri.length, 1);
  });

  test("count() yang menggantung: jatuh ke peringkat 1 setelah batas 2 detik, dan penolakan yang datang belakangan tidak bocor", async (t) => {
    assert.equal(T.BATAS_WAKTU_PERINGKAT_MS, 2000);
    const catat = t.mock.method(logger, "warn", () => undefined);
    t.mock.timers.enable({ apis: ["setTimeout"] });
    const { db, catatan } = dbPalsu({ hitungMenggantung: true });
    let selesai = false;
    const janji = T.hitungPeringkat(db, PID, 10).then((n) => {
      selesai = true;
      return n;
    });
    t.mock.timers.tick(T.BATAS_WAKTU_PERINGKAT_MS - 1);
    await new Promise((r) => setImmediate(r));
    assert.equal(selesai, false, "sebelum batas waktu masih menunggu count()");
    t.mock.timers.tick(1);
    assert.equal(await janji, 1, "peringkat cadangan (A-81)");
    assert.equal(catat.mock.callCount(), 1);
    assert.deepEqual(catat.mock.calls[0].arguments[1], { programId: PID, kode: "batas-waktu" });
    // count() yang kalah balapan lalu gagal belakangan tidak boleh menjadi unhandledRejection (yang mematikan proses tes).
    catatan.tolakHitung(Object.assign(new Error("14 UNAVAILABLE"), { code: 14 }));
    await new Promise((r) => setImmediate(r));
  });

  test("count() yang cepat tidak meninggalkan pewaktu: jawaban langsung tanpa menunggu batas waktu", async (t) => {
    t.mock.timers.enable({ apis: ["setTimeout"] });
    assert.equal(await T.hitungPeringkat(dbPalsu({ lebihBesar: 2 }).db, PID, 10), 3);
    assert.equal(await T.hitungPeringkat(dbPalsu({ hitungGagal: true }).db, PID, 10), 1);
  });

  test("log kegagalan hanya memuat id program dan KODE galat: pesan Firestore (jalur dokumen berisi uid) tidak ikut", async (t) => {
    const catat = t.mock.method(logger, "warn", () => undefined);
    const jalurRahasia = "projects/demo/databases/(default)/documents/program/prog1/skor/uid-rahasia-123";
    const galatHitung = Object.assign(new Error(`7 PERMISSION_DENIED: ${jalurRahasia}`), { code: 7 });
    assert.equal(await T.hitungPeringkat(dbPalsu({ hitungGagal: true, galatHitung }).db, PID, 10), 1);
    assert.equal(catat.mock.callCount(), 1);
    assert.deepEqual(catat.mock.calls[0].arguments[1], { programId: PID, kode: "7" });
    assert.doesNotMatch(JSON.stringify(catat.mock.calls[0].arguments), /uid-rahasia|documents|PERMISSION_DENIED/);
  });
});

describe("kunciRahasiaBaru: rahasia per pembukaan (kontrak bagian 9)", () => {
  test("meminta tepat 32 byte dari pembangkit dan mengembalikannya sebagai 64 heksadesimal, tanpa campuran lain", () => {
    const diminta = [];
    const kunci = P.kunciRahasiaBaru((n) => {
      diminta.push(n);
      return Buffer.alloc(n, 0xab);
    });
    assert.deepEqual(diminta, [32], "satu permintaan, 32 byte");
    assert.equal(P.BYTE_RAHASIA, 32);
    assert.equal(kunci, "ab".repeat(32), "keluaran = byte pembangkit apa adanya");
    const urut = Buffer.from(Array.from({ length: 32 }, (_, i) => i));
    assert.equal(P.kunciRahasiaBaru(() => urut), urut.toString("hex"));
  });

  test("pembangkit yang mengembalikan panjang lain ditolak (rahasia pendek tidak pernah ditulis)", () => {
    for (const n of [0, 16, 31, 33, 64]) assert.throws(() => P.kunciRahasiaBaru(() => Buffer.alloc(n, 1)), RangeError, `${n} byte`);
  });

  test("bawaan memakai pembangkit acak kriptografis: 64 heksadesimal, dan 200 rahasia semuanya berbeda", () => {
    const semua = Array.from({ length: 200 }, () => P.kunciRahasiaBaru());
    for (const k of semua) assert.match(k, /^[0-9a-f]{64}$/);
    assert.equal(new Set(semua).size, semua.length);
    // Tiap posisi karakter harus bervariasi: turunan dengan awalan tetap (mis. hash id pertemuan + penghitung) gagal di sini.
    for (let i = 0; i < 64; i++) assert.ok(new Set(semua.map((k) => k[i])).size >= 8, `posisi ${i} hampir tetap`);
  });

  test("sumber: rahasia tidak diturunkan dari hash atau id, dan buka menulis kunci HANYA lewat kunciRahasiaBaru dengan bawaan randomBytes", () => {
    const sumber = (jalur) => readFileSync(new URL(`../../src/bimbel/${jalur}.ts`, import.meta.url), "utf8").replace(/\/\*[\s\S]*?\*\//g, "").replace(/^\s*\/\/.*$/gm, "");
    const pembukaan = sumber("absen/pembukaan");
    const buka = sumber("presensi/buka");
    assert.match(pembukaan, /import \{ randomBytes \} from "node:crypto";/);
    assert.match(pembukaan, /export function kunciRahasiaBaru\(acak: PembangkitAcak = randomBytes\): string/);
    for (const [nama, teks] of [["pembukaan", pembukaan], ["buka", buka]]) {
      assert.doesNotMatch(teks, /createHash|createHmac|Math\.random|pbkdf|scrypt/, `${nama}: rahasia tidak boleh diturunkan`);
    }
    assert.deepEqual(buka.match(/kunci: [^,\n]+/g), ["kunci: kunciRahasiaBaru(acak)"], "satu-satunya penulisan kunci");
    assert.match(buka, /acak: PembangkitAcak = randomBytes\)/, "bawaan jalankanBuka adalah crypto.randomBytes");
    assert.match(buka, /jalankanBuka\(db, \{ uid, programId, pertemuan, rotasi \}\)\)/, "callable buka tidak menyuntik pembangkit lain");
  });
});
