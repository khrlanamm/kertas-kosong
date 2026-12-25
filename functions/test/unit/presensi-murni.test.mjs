// Tes unit bagian murni presensi staf dan admin (kontrak bagian 3, 4.9 sampai 4.12, 8.6, A-20, A-21, A-30, A-61, A-63).
// Mencakup `presensi/umum.ts`: konfigurasi poin, keadaan program dan jendela manual, keanggotaan sasaran, bonus, skor bertahap
// lawan bangun ulang, absen manual, pencarian peserta, koreksi, dan paginasi `hitungUlangSkor`. Tanpa emulator.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { describe, test } from "node:test";

const U = await import("../../lib/bimbel/presensi/umum.js");
const S = await import("../../lib/bimbel/skema.js");
const P = await import("../../lib/bimbel/poin.js");

// lib/ berformat CommonJS: pakai HttpsError dari require supaya instanceof cocok dengan kelas milik lib.
const { HttpsError } = createRequire(import.meta.url)("firebase-functions/v2/https");

const MENIT = 60_000;
const HARI = 24 * 60 * MENIT;

/** Pembangkit acak deterministik (mulberry32) supaya kegagalan bisa diulang. */
function acak(benih) {
  let a = benih >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/** Penguji HttpsError: kode dan (bila diberikan) pesan persis. */
const galatHttps = (kode, pesan) => (e) => {
  assert.ok(e instanceof HttpsError, `bukan HttpsError: ${e}`);
  assert.equal(e.code, kode);
  if (pesan !== undefined) assert.equal(e.message, pesan);
  return true;
};

const stempel = (n) => ({ toMillis: () => n });
const KONFIG = { hadir: 10, lintasKelas: 3, bonusMaks: 5, kodeDetik: 60, absenMenit: 120, abstrak: 5, abstrakHari: 14 };
const program = (ubah = {}) => ({ jenis: "bimbel", status: "terbit", tampilNama: "singkat", poin: { ...KONFIG }, ...ubah });

// ---------------------------------------------------------------------------------------------
// konfigPoin dan modeTampil
// ---------------------------------------------------------------------------------------------

describe("konfigPoin", () => {
  test("nilai sah dipakai apa adanya, termasuk batas rentang", () => {
    assert.deepEqual(U.konfigPoin({ poin: { ...KONFIG } }), KONFIG);
    const batas = { hadir: 100, lintasKelas: 100, bonusMaks: 50, kodeDetik: 300, absenMenit: 480, abstrak: 100, abstrakHari: 60 };
    assert.deepEqual(U.konfigPoin({ poin: batas }), batas);
    const bawah = { hadir: 0, lintasKelas: 0, bonusMaks: 0, kodeDetik: 20, absenMenit: 15, abstrak: 0, abstrakHari: 1 };
    assert.deepEqual(U.konfigPoin({ poin: bawah }), bawah);
  });

  test("poin hilang atau bukan objek memberi nilai bawaan kontrak", () => {
    for (const p of [{}, { poin: null }, { poin: "10" }, { poin: 5 }, { poin: [] }, { poin: true }]) {
      assert.deepEqual(U.konfigPoin(p), S.POIN_BAWAAN, JSON.stringify(p));
    }
  });

  test("kolom rusak (teks, pecahan, NaN, di luar rentang) diganti bawaan per kolom, kolom sah dipertahankan", () => {
    const r = U.konfigPoin({ poin: { hadir: "10", lintasKelas: 2.5, bonusMaks: 51, kodeDetik: 19, absenMenit: NaN, abstrak: -1, abstrakHari: 7 } });
    assert.deepEqual(r, { ...S.POIN_BAWAAN, abstrakHari: 7 });
    assert.equal(U.konfigPoin({ poin: { hadir: 101 } }).hadir, S.POIN_BAWAAN.hadir);
    assert.equal(U.konfigPoin({ poin: { abstrakHari: 61 } }).abstrakHari, S.POIN_BAWAAN.abstrakHari);
    assert.equal(U.konfigPoin({ poin: { abstrakHari: 0 } }).abstrakHari, S.POIN_BAWAAN.abstrakHari);
  });
});

describe("modeTampil", () => {
  test("lengkap hanya bila diminta; selain itu singkat", () => {
    assert.equal(U.modeTampil({ tampilNama: "lengkap" }), "lengkap");
    for (const m of ["singkat", undefined, null, "Lengkap", 1, {}]) assert.equal(U.modeTampil({ tampilNama: m }), "singkat");
  });
});

// ---------------------------------------------------------------------------------------------
// wajibProgramAktif
// ---------------------------------------------------------------------------------------------

describe("wajibProgramAktif", () => {
  const SEKARANG = Date.parse("2026-11-23T10:00:00Z");

  test("program bimbel terbit atau draf yang belum berakhir lolos", () => {
    assert.doesNotThrow(() => U.wajibProgramAktif(program(), SEKARANG));
    assert.doesNotThrow(() => U.wajibProgramAktif(program({ status: "draf" }), SEKARANG));
    assert.doesNotThrow(() => U.wajibProgramAktif(program({ berakhir: stempel(SEKARANG + 1) }), SEKARANG));
    assert.doesNotThrow(() => U.wajibProgramAktif(program({ berakhir: SEKARANG + HARI }), SEKARANG));
  });

  test("seminar ditolak dengan pesan kontrak", () => {
    assert.throws(() => U.wajibProgramAktif(program({ jenis: "seminar" }), SEKARANG), galatHttps("failed-precondition", "Fitur ini hanya untuk program bimbel."));
    assert.throws(() => U.wajibProgramAktif({}, SEKARANG), galatHttps("failed-precondition", "Fitur ini hanya untuk program bimbel."));
  });

  test("dihapus, selesai, dan berakhir (waktu terlewat, termasuk tepat di batas) ditolak", () => {
    assert.throws(() => U.wajibProgramAktif(program({ status: "dihapus" }), SEKARANG), galatHttps("failed-precondition", "Program sedang dihapus."));
    const selesai = galatHttps("failed-precondition", "Program yang sudah selesai tidak bisa diubah.");
    assert.throws(() => U.wajibProgramAktif(program({ status: "selesai" }), SEKARANG), selesai);
    assert.throws(() => U.wajibProgramAktif(program({ berakhir: stempel(SEKARANG - 1) }), SEKARANG), selesai);
    assert.throws(() => U.wajibProgramAktif(program({ berakhir: stempel(SEKARANG) }), SEKARANG), selesai, "tepat di batas = berakhir");
    assert.throws(() => U.wajibProgramAktif(program({ status: "dihapus", berakhir: SEKARANG - 1 }), SEKARANG), galatHttps("failed-precondition", "Program sedang dihapus."));
  });
});

// ---------------------------------------------------------------------------------------------
// wajibJendelaManual
// ---------------------------------------------------------------------------------------------

describe("wajibJendelaManual", () => {
  const MULAI = Date.parse("2026-11-23T10:00:00Z");
  const SELESAI = MULAI + 90 * MENIT;
  const pertemuan = { mulai: stempel(MULAI), selesai: stempel(SELESAI) };
  const belumMulai = galatHttps("failed-precondition", "Kehadiran baru bisa diubah setelah kelas dimulai.");
  const lewat = galatHttps("failed-precondition", "Batas waktu mengubah kehadiran sudah lewat.");
  const tanpaJadwal = galatHttps("failed-precondition", "Jadwal pertemuan belum diatur panitia.");

  test("fasilitator: tidak sebelum mulai, boleh tepat saat mulai, sampai selesai + abstrakHari hari (inklusif)", () => {
    assert.throws(() => U.wajibJendelaManual(pertemuan, program(), MULAI - 1, false), belumMulai);
    assert.doesNotThrow(() => U.wajibJendelaManual(pertemuan, program(), MULAI, false));
    assert.doesNotThrow(() => U.wajibJendelaManual(pertemuan, program(), SELESAI, false));
    assert.doesNotThrow(() => U.wajibJendelaManual(pertemuan, program(), SELESAI + 14 * HARI, false), "tepat 14 hari");
    assert.throws(() => U.wajibJendelaManual(pertemuan, program(), SELESAI + 14 * HARI + 1, false), lewat);
  });

  test("abstrakHari program menggeser batas; nilai rusak memakai bawaan 14 hari", () => {
    const tiga = program({ poin: { ...KONFIG, abstrakHari: 3 } });
    assert.doesNotThrow(() => U.wajibJendelaManual(pertemuan, tiga, SELESAI + 3 * HARI, false));
    assert.throws(() => U.wajibJendelaManual(pertemuan, tiga, SELESAI + 3 * HARI + 1, false), lewat);
    for (const rusak of [0, 61, 2.5, "14", null, NaN]) {
      const p = program({ poin: { ...KONFIG, abstrakHari: rusak } });
      assert.doesNotThrow(() => U.wajibJendelaManual(pertemuan, p, SELESAI + 14 * HARI, false), String(rusak));
      assert.throws(() => U.wajibJendelaManual(pertemuan, p, SELESAI + 14 * HARI + 1, false), lewat, String(rusak));
    }
  });

  test("admin bebas sebelum mulai dan sesudah batas", () => {
    assert.doesNotThrow(() => U.wajibJendelaManual(pertemuan, program(), MULAI - 30 * HARI, true));
    assert.doesNotThrow(() => U.wajibJendelaManual(pertemuan, program(), SELESAI + 400 * HARI, true));
  });

  test("pertemuan tanpa jadwal ditolak untuk semua, juga admin (A-63)", () => {
    for (const p of [{ mulai: null, selesai: null }, {}, { mulai: stempel(MULAI), selesai: null }, { mulai: null, selesai: stempel(SELESAI) }]) {
      assert.throws(() => U.wajibJendelaManual(p, program(), MULAI, false), tanpaJadwal);
      assert.throws(() => U.wajibJendelaManual(p, program(), MULAI, true), tanpaJadwal);
    }
  });

  test("waktu berupa angka dan Timestamp sama saja", () => {
    assert.doesNotThrow(() => U.wajibJendelaManual({ mulai: MULAI, selesai: SELESAI }, program(), MULAI, false));
    assert.throws(() => U.wajibJendelaManual({ mulai: MULAI, selesai: SELESAI }, program(), MULAI - 1, false), belumMulai);
  });
});

// ---------------------------------------------------------------------------------------------
// Keanggotaan sasaran
// ---------------------------------------------------------------------------------------------

describe("pesertaDiterima dan wajibPesertaBerkelas", () => {
  const anggota = (ubah = {}) => ({ programId: "p1", peran: "peserta", status: "diterima", kelas: "A", nama: "Siti Aminah", ...ubah });

  test("peserta diterima program ini dikenali; nama dan kelas dibaca", () => {
    assert.deepEqual(U.pesertaDiterima(anggota(), "p1"), { nama: "Siti Aminah", kelas: "A" });
    assert.deepEqual(U.pesertaDiterima(anggota({ kelas: null }), "p1"), { nama: "Siti Aminah", kelas: null });
  });

  test("program lain, status bukan diterima, peran staf, dan dokumen kosong ditolak (null)", () => {
    assert.equal(U.pesertaDiterima(undefined, "p1"), null);
    assert.equal(U.pesertaDiterima({}, "p1"), null);
    assert.equal(U.pesertaDiterima(anggota({ programId: "p2" }), "p1"), null);
    assert.equal(U.pesertaDiterima(anggota({ status: "menunggu" }), "p1"), null);
    assert.equal(U.pesertaDiterima(anggota({ status: "ditolak" }), "p1"), null);
    assert.equal(U.pesertaDiterima(anggota({ peran: "tentor" }), "p1"), null);
    assert.equal(U.pesertaDiterima(anggota({ peran: "fasilitator" }), "p1"), null);
    assert.equal(U.pesertaDiterima(anggota({ peran: undefined }), "p1"), null);
  });

  test("kelas yang bukan id kelas sah dibaca belum berkelas; nama bukan teks dibaca kosong", () => {
    for (const k of [null, undefined, "", "A_B", "A B", "kelasterlalupanjang", 5, {}, "../x"]) {
      assert.equal(U.pesertaDiterima(anggota({ kelas: k }), "p1").kelas, null, JSON.stringify(k));
    }
    assert.equal(U.pesertaDiterima(anggota({ nama: 5 }), "p1").nama, "");
  });

  test("wajibPesertaBerkelas: pesan kontrak untuk bukan peserta dan belum berkelas", () => {
    assert.deepEqual(U.wajibPesertaBerkelas(anggota(), "p1"), { nama: "Siti Aminah", kelas: "A" });
    assert.throws(() => U.wajibPesertaBerkelas(undefined, "p1"), galatHttps("failed-precondition", U.GALAT_BUKAN_PESERTA));
    assert.throws(() => U.wajibPesertaBerkelas(anggota({ status: "menunggu" }), "p1"), galatHttps("failed-precondition", U.GALAT_BUKAN_PESERTA));
    assert.throws(() => U.wajibPesertaBerkelas(anggota({ kelas: null }), "p1"), galatHttps("failed-precondition", U.GALAT_BELUM_BERKELAS));
    assert.equal(U.GALAT_BUKAN_PESERTA, "Orang ini bukan peserta yang diterima di program ini.");
    assert.equal(U.GALAT_BELUM_BERKELAS, "Peserta ini belum dibagi ke kelas.");
  });
});

// ---------------------------------------------------------------------------------------------
// Bonus
// ---------------------------------------------------------------------------------------------

describe("periksaBonus dan POLA_GALAT_BONUS", () => {
  test("0..bonusMaks diterima (batas program, bukan 50)", () => {
    for (let n = 0; n <= 5; n++) assert.equal(U.periksaBonus(n, 5), n);
    assert.equal(U.periksaBonus(50, 50), 50);
    assert.equal(U.periksaBonus(0, 0), 0);
  });

  test("di luar batas, negatif, pecahan, NaN, teks, null: invalid-argument dengan pesan kontrak", () => {
    for (const v of [6, 100, -1, -0.5, 0.5, 5.0001, NaN, Infinity, "3", "", null, undefined, true, [], {}, 2 ** 53]) {
      assert.throws(() => U.periksaBonus(v, 5), galatHttps("invalid-argument", "Bonus harus bilangan bulat 0 sampai 5."), String(v));
    }
    assert.throws(() => U.periksaBonus(1, 0), galatHttps("invalid-argument", "Bonus harus bilangan bulat 0 sampai 0."));
    assert.throws(() => U.periksaBonus(NaN, 12), galatHttps("invalid-argument", "Bonus harus bilangan bulat 0 sampai 12."));
  });

  const bentuk = (bonus) => ({ aksi: "bonus", programId: "p1", pertemuanId: "A_pu_1", daftar: [{ uid: "u1", bonus }] });

  test("galat skema pada nilai bonus cocok pola (untuk diganti pesan kontrak); galat lain tidak", () => {
    for (const bonus of [-1, 0.5, null, "3", 51, 1e9, undefined]) {
      const galat = S.periksaMasukan("kelolaPresensi", bentuk(bonus));
      assert.ok(galat.length > 0, `bonus ${String(bonus)} harus ditolak skema`);
      assert.match(galat[0], U.POLA_GALAT_BONUS, `bonus ${String(bonus)}: ${galat[0]}`);
    }
    // Nilai di dalam rentang skema (0..50) lolos skema; batas program yang menolaknya (periksaBonus).
    assert.deepEqual(S.periksaMasukan("kelolaPresensi", bentuk(6)), []);
    const lain = [
      S.periksaMasukan("kelolaPresensi", { ...bentuk(1), pertemuanId: "salah" })[0],
      S.periksaMasukan("kelolaPresensi", { ...bentuk(1), daftar: [] })[0],
      S.periksaMasukan("kelolaPresensi", { ...bentuk(1), daftar: [{ uid: "../x", bonus: 1 }] })[0],
    ];
    for (const g of lain) assert.doesNotMatch(g, U.POLA_GALAT_BONUS, g);
  });
});

describe("potong", () => {
  test("potongan berukuran paling banyak ukuran dengan urutan tetap", () => {
    assert.deepEqual(U.potong([], 20), []);
    assert.deepEqual(U.potong([1, 2, 3], 20), [[1, 2, 3]]);
    const seratus = Array.from({ length: 100 }, (_, i) => i);
    const bagian = U.potong(seratus, S.BATAS.bonusPotonganTransaksi);
    assert.equal(S.BATAS.bonusPotonganTransaksi, 20);
    assert.equal(bagian.length, 5);
    assert.ok(bagian.every((b) => b.length === 20));
    assert.deepEqual(bagian.flat(), seratus);
    assert.deepEqual(U.potong(Array.from({ length: 21 }, (_, i) => i), 20).map((b) => b.length), [20, 1]);
  });

  test("ukuran tidak sah dipaksa minimal 1", () => {
    assert.deepEqual(U.potong([1, 2, 3], 0), [[1], [2], [3]]);
    assert.deepEqual(U.potong([1, 2, 3], -5), [[1], [2], [3]]);
    assert.deepEqual(U.potong([1, 2, 3], 2.9), [[1, 2], [3]]);
  });

  test("tidak mengubah masukan", () => {
    const masukan = [1, 2, 3, 4, 5];
    U.potong(masukan, 2);
    assert.deepEqual(masukan, [1, 2, 3, 4, 5]);
  });
});

// ---------------------------------------------------------------------------------------------
// Skor: dokumen, bertahap lawan bangun ulang
// ---------------------------------------------------------------------------------------------

const skor = (ubah = {}) => ({ hadir: 2, lintas: 1, bonus: 3, abstrak: 5, hadiah: 0, koreksi: -2, poin: 31, ...ubah });

describe("skorDariDokumen, kolomSkor, poinDariDokumen, poinKeluaran", () => {
  test("dokumen yang masuk akal dibaca; koreksi dan poin boleh negatif (A-30, A-61)", () => {
    assert.deepEqual(U.skorDariDokumen(skor()), skor());
    assert.deepEqual(U.skorDariDokumen(skor({ koreksi: -50, poin: -40 })), skor({ koreksi: -50, poin: -40 }));
    assert.deepEqual(U.skorDariDokumen({ ...skor(), nama: "Rani C.", kelas: "A", uji: true, diperbarui: 1 }), skor(), "kolom lain dibuang");
  });

  test("hilang, rusak, teks, pecahan, NaN, tak aman, atau hitungan negatif memberi null", () => {
    assert.equal(U.skorDariDokumen(null), null);
    assert.equal(U.skorDariDokumen(undefined), null);
    assert.equal(U.skorDariDokumen({}), null);
    for (const kolom of ["hadir", "lintas", "bonus", "abstrak", "koreksi", "poin"]) {
      for (const v of ["5", 1.5, NaN, Infinity, null, undefined, 2 ** 60, {}]) {
        assert.equal(U.skorDariDokumen(skor({ [kolom]: v })), null, `${kolom}=${String(v)}`);
      }
    }
    for (const kolom of ["hadir", "lintas", "bonus", "abstrak", "hadiah"]) {
      assert.equal(U.skorDariDokumen(skor({ [kolom]: -1 })), null, `${kolom} negatif`);
    }
    for (const v of ["5", 1.5, NaN, Infinity, null, 2 ** 60, {}]) {
      assert.equal(U.skorDariDokumen(skor({ hadiah: v })), null, `hadiah=${String(v)}`);
    }
  });

  test("skor sebelum kampanye poin (tanpa kolom hadiah) dibaca hadiah 0, bukan rusak", () => {
    const { hadiah: _, ...lama } = skor();
    assert.deepEqual(U.skorDariDokumen(lama), skor());
    assert.deepEqual(U.skorDariDokumen(skor({ hadiah: 7, poin: 38 })), skor({ hadiah: 7, poin: 38 }));
  });

  test("kolomSkor hanya tujuh kolom hitungan", () => {
    assert.deepEqual(Object.keys(U.kolomSkor({ ...skor(), nama: "x", uji: true })).sort(), [
      "abstrak",
      "bonus",
      "hadiah",
      "hadir",
      "koreksi",
      "lintas",
      "poin",
    ]);
  });

  test("poinDariDokumen dan poinKeluaran", () => {
    assert.equal(U.poinDariDokumen(skor({ poin: -4 })), -4);
    assert.equal(U.poinDariDokumen(skor({ poin: "9" })), 0);
    assert.equal(U.poinDariDokumen(null), 0);
    assert.equal(U.poinDariDokumen(undefined), 0);
    assert.equal(U.poinKeluaran(10), 10);
    assert.equal(U.poinKeluaran(0), 0);
    for (const v of [-1, 1.5, NaN, "10", null, undefined]) assert.equal(U.poinKeluaran(v), 0, String(v));
  });
});

describe("absenPoinDari", () => {
  test("kolom dibaca apa adanya; poinDasar hilang dihitung dari poin program dan lintas kelas", () => {
    assert.deepEqual(U.absenPoinDari({ poinDasar: 10, poinBonus: 2, lintasKelas: false }, program()), { poinDasar: 10, poinBonus: 2, lintas: false });
    assert.deepEqual(U.absenPoinDari({ poinBonus: 1, lintasKelas: true }, program()), { poinDasar: 13, poinBonus: 1, lintas: true });
    assert.deepEqual(U.absenPoinDari({ lintasKelas: false }, program({ poin: { ...KONFIG, hadir: 7 } })), { poinDasar: 7, poinBonus: 0, lintas: false });
  });

  test("bonus rusak dibaca nol; poin program hilang atau bukan objek memakai bawaan", () => {
    assert.equal(U.absenPoinDari({ poinDasar: 10, poinBonus: "x" }, program()).poinBonus, 0);
    assert.equal(U.absenPoinDari({ poinDasar: 10, poinBonus: NaN }, program()).poinBonus, 0);
    assert.equal(U.absenPoinDari({}, { poin: "rusak" }).poinDasar, S.POIN_BAWAAN.hadir);
    assert.equal(U.absenPoinDari({}, {}).poinDasar, S.POIN_BAWAAN.hadir);
  });
});

const absenDok = (id, dasar, bonus = 0, lintas = false) => ({ id, data: { poinDasar: dasar, poinBonus: bonus, lintasKelas: lintas } });
const sumberMentah = (ubah = {}) => ({ absen: [], koreksi: [], abstrak: [], ...ubah });
const anggotaA = { nama: "Siti Aminah", kelas: "A" };
const susun = (m) => U.susunUlangSkor({ uid: "u1", anggota: anggotaA, program: program(), skorLama: null, sumber: sumberMentah(), ...m });

describe("susunUlangSkor", () => {
  test("dibangun dari absen, koreksi, dan hanya abstrak diterima; nama tampil menurut program", () => {
    const r = susun({
      sumber: sumberMentah({
        absen: [absenDok("A_pu_1_u1", 10, 2), absenDok("B_pk_1_u1", 13, 0, true)],
        koreksi: [{ delta: 5 }, { delta: -2 }],
        abstrak: [{ status: "diterima", poin: 5 }, { status: "diajukan", poin: 0 }, { status: "ditolak", poin: 5 }],
      }),
    });
    assert.equal(r.aksi, "tulis");
    assert.deepEqual(r.dokumen, { uid: "u1", nama: "Siti A.", kelas: "A", poin: 23 + 2 + 5 + 3, hadir: 2, lintas: 1, bonus: 2, abstrak: 5, hadiah: 0, koreksi: 3 });
    const lengkap = susun({ program: program({ tampilNama: "lengkap" }), sumber: sumberMentah({ koreksi: [{ delta: 1 }] }) });
    assert.equal(lengkap.dokumen.nama, "Siti Aminah");
  });

  test("tanpa sumber: dilewati bila skor belum ada; skor lama biasa ditulis nol; skor lama uji tidak ditimpa", () => {
    assert.deepEqual(susun({}), { aksi: "lewati", alasan: "kosong" });
    const nol = susun({ skorLama: { poin: 99, hadir: 9, bonus: 4, nama: "Basi B." } });
    assert.equal(nol.aksi, "tulis");
    assert.deepEqual(nol.dokumen, { uid: "u1", nama: "Siti A.", kelas: "A", poin: 0, hadir: 0, lintas: 0, bonus: 0, abstrak: 0, hadiah: 0, koreksi: 0 });
    assert.deepEqual(susun({ skorLama: { poin: 25, hadir: 20, uji: true } }), { aksi: "lewati", alasan: "skorUji" });
  });

  test("ubahAbsen: ganti, tambah, atau buang satu absen tanpa mengubah masukan", () => {
    const sumber = sumberMentah({ absen: [absenDok("A_pu_1_u1", 10, 0), absenDok("A_pu_2_u1", 10, 1)], koreksi: [{ delta: 4 }] });
    const salinan = JSON.stringify(sumber);
    // ganti bonus A_pu_1_u1 menjadi 5
    const ganti = susun({ sumber, ubahAbsen: { id: "A_pu_1_u1", data: { poinDasar: 10, poinBonus: 5, lintasKelas: false } } });
    assert.deepEqual([ganti.dokumen.hadir, ganti.dokumen.bonus, ganti.dokumen.poin], [2, 6, 10 + 10 + 6 + 4]);
    // tambah absen baru lintas kelas
    const tambah = susun({ sumber, ubahAbsen: { id: "B_pk_3_u1", data: { poinDasar: 13, poinBonus: 0, lintasKelas: true } } });
    assert.deepEqual([tambah.dokumen.hadir, tambah.dokumen.lintas, tambah.dokumen.poin], [3, 1, 10 + 10 + 1 + 13 + 4]);
    // buang A_pu_2_u1
    const buang = susun({ sumber, ubahAbsen: { id: "A_pu_2_u1", data: null } });
    assert.deepEqual([buang.dokumen.hadir, buang.dokumen.bonus, buang.dokumen.poin], [1, 0, 10 + 4]);
    // buang satu-satunya absen tanpa sumber lain: lewati (skor belum ada)
    assert.deepEqual(susun({ sumber: sumberMentah({ absen: [absenDok("A_pu_1_u1", 10)] }), ubahAbsen: { id: "A_pu_1_u1", data: null } }), { aksi: "lewati", alasan: "kosong" });
    assert.equal(JSON.stringify(sumber), salinan, "masukan tidak berubah");
  });

  test("koreksiBaru ikut dihitung dan membuat sumber tidak kosong", () => {
    const r = susun({ koreksiBaru: -3 });
    assert.equal(r.aksi, "tulis");
    assert.deepEqual([r.dokumen.koreksi, r.dokumen.poin, r.dokumen.hadir], [-3, -3, 0]);
    const lagi = susun({ sumber: sumberMentah({ koreksi: [{ delta: 5 }] }), koreksiBaru: 2 });
    assert.deepEqual([lagi.dokumen.koreksi, lagi.dokumen.poin], [7, 7]);
  });

  test("data jelek: angka hilang atau rusak dibaca nol dan poinDasar hilang dihitung dari pengaturan program", () => {
    const r = susun({
      program: program({ poin: { ...KONFIG, hadir: 8, lintasKelas: 2 } }),
      sumber: sumberMentah({ absen: [{ id: "a", data: { poinDasar: "x", poinBonus: NaN, lintasKelas: true } }, { id: "b", data: {} }], koreksi: [{ delta: "5" }] }),
    });
    assert.deepEqual([r.dokumen.hadir, r.dokumen.lintas, r.dokumen.bonus, r.dokumen.koreksi, r.dokumen.poin], [2, 1, 0, 0, 10 + 8]);
  });

  test("kelas null dan nama kosong dibawa apa adanya", () => {
    const r = susun({ anggota: { nama: "", kelas: null }, sumber: sumberMentah({ koreksi: [{ delta: 1 }] }) });
    assert.deepEqual([r.dokumen.nama, r.dokumen.kelas], ["", null]);
  });

  test("rencanaDariHasil: berubah hanya bila dokumen berbeda dari skor lama", () => {
    const hasil = susun({ sumber: sumberMentah({ koreksi: [{ delta: 5 }] }) });
    const ref = { id: "u1" };
    assert.equal(U.rencanaDariHasil(ref, null, hasil).berubah, true);
    assert.equal(U.rencanaDariHasil(ref, { ...hasil.dokumen, diperbarui: 1 }, hasil).berubah, false);
    assert.equal(U.rencanaDariHasil(ref, { ...hasil.dokumen, poin: 99 }, hasil).berubah, true);
    assert.equal(U.rencanaDariHasil(ref, { ...hasil.dokumen, uji: true }, hasil).berubah, true, "skor uji yang dibangun ulang berubah");
    assert.equal(U.rencanaDariHasil(ref, null, { aksi: "lewati", alasan: "kosong" }).berubah, false);
    assert.equal(U.rencanaDariHasil(ref, null, hasil).ref, ref);
  });
});

describe("pembaruan bertahap = bangun ulang (acak, deterministik)", () => {
  test("urutan tambah absen, ubah bonus, hapus absen, dan koreksi: skor bertahap selalu sama dengan bangun ulang", () => {
    const hitung = { tambah: 0, bonus: 0, hapus: 0, koreksi: 0, koreksiDitolak: 0 };
    for (let benih = 1; benih <= 60; benih++) {
      const rnd = acak(benih * 7919);
      const prog = program({ poin: { ...KONFIG, lintasKelas: 3 } });
      /** @type {Map<string, {poinDasar:number, poinBonus:number, lintasKelas:boolean}>} */
      const absen = new Map();
      const koreksi = [];
      let s = { ...P.SKOR_KOSONG };
      let nomor = 0;
      for (let langkah = 0; langkah < 40; langkah++) {
        const aksi = rnd();
        const ids = [...absen.keys()];
        if (aksi < 0.3 || ids.length === 0) {
          const lintas = rnd() < 0.4;
          const dasar = P.poinAbsen(lintas, KONFIG);
          const id = `A_pu_${(nomor += 1)}_u1`;
          // Sama dengan `manual`: perubahan transaksi ikut dihitung lewat ubahAbsen sebelum ditulis.
          const sumber = { absen: [...absen].map(([i, data]) => ({ id: i, data })), koreksi: koreksi.map((delta) => ({ delta })), abstrak: [] };
          const baru = { poinDasar: dasar, poinBonus: 0, lintasKelas: lintas };
          const hasil = susun({ program: prog, sumber, ubahAbsen: { id, data: baru }, skorLama: {} });
          s = P.tambahAbsen(s, { poinDasar: dasar, lintas });
          absen.set(id, baru);
          hitung.tambah += 1;
          assert.deepEqual(pilihSkor(hasil.dokumen), s, `benih ${benih} langkah ${langkah}: tambah`);
        } else if (aksi < 0.6) {
          const id = ids[Math.floor(rnd() * ids.length)];
          const lama = absen.get(id);
          const bonusBaru = Math.floor(rnd() * 6);
          const sumber = { absen: [...absen].map(([i, data]) => ({ id: i, data })), koreksi: koreksi.map((delta) => ({ delta })), abstrak: [] };
          const baru = { ...lama, poinBonus: bonusBaru };
          const hasil = susun({ program: prog, sumber, ubahAbsen: { id, data: baru }, skorLama: {} });
          s = P.ubahBonus(s, lama.poinBonus, bonusBaru);
          absen.set(id, baru);
          hitung.bonus += 1;
          assert.deepEqual(pilihSkor(hasil.dokumen), s, `benih ${benih} langkah ${langkah}: bonus`);
        } else if (aksi < 0.8) {
          const id = ids[Math.floor(rnd() * ids.length)];
          const lama = absen.get(id);
          const sumber = { absen: [...absen].map(([i, data]) => ({ id: i, data })), koreksi: koreksi.map((delta) => ({ delta })), abstrak: [] };
          const hasil = susun({ program: prog, sumber, ubahAbsen: { id, data: null }, skorLama: {} });
          s = P.hapusAbsen(s, { poinDasar: lama.poinDasar, poinBonus: lama.poinBonus, lintas: lama.lintasKelas });
          absen.delete(id);
          hitung.hapus += 1;
          assert.deepEqual(pilihSkor(hasil.dokumen), s, `benih ${benih} langkah ${langkah}: hapus`);
        } else {
          const delta = (Math.floor(rnd() * 20) + 1) * (rnd() < 0.5 ? -1 : 1);
          let berikut;
          try {
            berikut = P.tambahKoreksi(s, delta);
          } catch (g) {
            assert.ok(g instanceof RangeError);
            assert.equal(g.message, U.GALAT_KOREKSI_NEGATIF);
            const sumber = { absen: [...absen].map(([i, data]) => ({ id: i, data })), koreksi: koreksi.map((d) => ({ delta: d })), abstrak: [] };
            const hasil = susun({ program: prog, sumber, koreksiBaru: delta, skorLama: {} });
            assert.ok(delta < 0 && hasil.dokumen.poin < 0, "bangun ulang melihat poin negatif yang sama: tolak");
            hitung.koreksiDitolak += 1;
            continue;
          }
          const sumber = { absen: [...absen].map(([i, data]) => ({ id: i, data })), koreksi: koreksi.map((d) => ({ delta: d })), abstrak: [] };
          const hasil = susun({ program: prog, sumber, koreksiBaru: delta, skorLama: {} });
          s = berikut;
          koreksi.push(delta);
          hitung.koreksi += 1;
          assert.deepEqual(pilihSkor(hasil.dokumen), s, `benih ${benih} langkah ${langkah}: koreksi`);
        }
      }
      const akhir = susun({ program: prog, sumber: { absen: [...absen].map(([i, data]) => ({ id: i, data })), koreksi: koreksi.map((delta) => ({ delta })), abstrak: [] }, skorLama: {} });
      assert.deepEqual(pilihSkor(akhir.dokumen), s, `benih ${benih}: keadaan akhir`);
    }
    // Tes tidak boleh kosong makna: setiap jenis langkah, termasuk koreksi yang ditolak, benar-benar terjadi.
    for (const [jenis, jumlah] of Object.entries(hitung)) assert.ok(jumlah >= (jenis === "koreksiDitolak" ? 10 : 50), `${jenis} hanya ${jumlah} kali`);
  });
});

function pilihSkor(d) {
  return { hadir: d.hadir, lintas: d.lintas, bonus: d.bonus, abstrak: d.abstrak, hadiah: 0, koreksi: d.koreksi, poin: d.poin };
}

// ---------------------------------------------------------------------------------------------
// Absen manual
// ---------------------------------------------------------------------------------------------

describe("susunAbsenManual", () => {
  const dasar = { uid: "u1", programId: "p1", pertemuanId: "A_pu_1", kelasAsal: "A", pelaku: "f1", poin: { hadir: 10, lintasKelas: 3 }, waktu: 1_800_000_000_000 };

  test("sekelas: poin dasar hadir, tanpa lintas; jejak manual terisi; tanpa nama dan tanpa catatan", () => {
    const r = U.susunAbsenManual(dasar);
    assert.equal(r.poinDasar, 10);
    assert.equal(r.lintas, false);
    assert.deepEqual(r.dokumen, {
      uid: "u1",
      programId: "p1",
      pertemuanId: "A_pu_1",
      mapel: "pu",
      fase: 1,
      kelasAsal: "A",
      kelasPertemuan: "A",
      lintasKelas: false,
      waktu: 1_800_000_000_000,
      poinDasar: 10,
      poinBonus: 0,
      manual: true,
      manualOlehUid: "f1",
      manualPada: 1_800_000_000_000,
    });
    assert.deepEqual(S.periksaBentukDokumen("absen", r.dokumen, "A_pu_1_u1"), [], "bentuk dokumen sah menurut skema");
  });

  test("lintas kelas: kelas peserta beda dari kelas pertemuan menambah lintasKelas ke poin dasar", () => {
    const r = U.susunAbsenManual({ ...dasar, kelasAsal: "B" });
    assert.equal(r.lintas, true);
    assert.equal(r.poinDasar, 13);
    assert.equal(r.dokumen.kelasAsal, "B");
    assert.equal(r.dokumen.kelasPertemuan, "A");
    assert.equal(r.dokumen.lintasKelas, true);
    assert.deepEqual(S.periksaBentukDokumen("absen", r.dokumen, "A_pu_1_u1"), []);
    assert.equal(U.susunAbsenManual({ ...dasar, kelasAsal: "B", poin: { hadir: 10, lintasKelas: 0 } }).poinDasar, 10, "lintasKelas 0 tidak menambah");
  });

  test("mapel dan fase diambil dari id pertemuan; id buruk ditolak", () => {
    const r = U.susunAbsenManual({ ...dasar, pertemuanId: "B_lbe_12", kelasAsal: "B" });
    assert.deepEqual([r.dokumen.mapel, r.dokumen.fase, r.dokumen.kelasPertemuan, r.lintas], ["lbe", 12, "B", false]);
    for (const buruk of ["A_pu", "A_pu_0", "A_pu_13", "x", ""]) {
      assert.throws(() => U.susunAbsenManual({ ...dasar, pertemuanId: buruk }), galatHttps("invalid-argument", "Pertemuan tidak valid."), buruk);
    }
  });
});

// ---------------------------------------------------------------------------------------------
// cariPeserta
// ---------------------------------------------------------------------------------------------

describe("normalCari dan cocokAwalan", () => {
  test("tanpa beda huruf besar-kecil, tanpa aksen, spasi dipadatkan", () => {
    assert.equal(U.normalCari("  Éka   PUTRI "), "eka putri");
    assert.equal(U.normalCari("Sítí Ámînah"), "siti aminah");
    assert.equal(U.normalCari(""), "");
    assert.equal(U.normalCari("   "), "");
  });

  test("hanya awalan nama tampil yang cocok; kueri kosong tidak cocok", () => {
    assert.equal(U.cocokAwalan("Siti A.", "si"), true);
    assert.equal(U.cocokAwalan("Siti A.", "SITI"), true);
    assert.equal(U.cocokAwalan("Siti A.", "siti a"), true);
    assert.equal(U.cocokAwalan("Siti A.", "Siti   A."), true);
    assert.equal(U.cocokAwalan("Siti A.", "siti am"), false, "nama lengkap tidak boleh bocor lewat pencarian");
    assert.equal(U.cocokAwalan("Siti A.", "aminah"), false, "bukan awalan");
    assert.equal(U.cocokAwalan("Siti A.", "iti"), false);
    assert.equal(U.cocokAwalan("Siti A.", ""), false);
    assert.equal(U.cocokAwalan("Siti A.", "   "), false);
    assert.equal(U.cocokAwalan("Éka P.", "eka"), true);
    assert.equal(U.cocokAwalan("Eka P.", "éka"), true);
  });
});

describe("pembedaNama", () => {
  test("kata kedua dipanjangkan sampai berbeda, paling sedikit 3 huruf; kata yang sudah utuh tanpa titik", () => {
    for (const [lengkap, beda] of [
      [["Alya Rahmawati", "Alya Ramadhani"], ["Alya Rah.", "Alya Ram."]],
      [["Alya Rizky", "Alya Rahma"], ["Alya Riz.", "Alya Rah."]],
      [["Alya Ram", "Alya Ramadhani"], ["Alya Ram", "Alya Rama."]],
      [["Alya R", "Alya Ramadhani"], ["Alya R", "Alya Ram."]],
      [["Alya Rahma", "Alya Rahmawati"], ["Alya Rahma", "Alya Rahmaw."]],
    ]) assert.deepEqual(U.pembedaNama(lengkap), beda, lengkap.join(" / "));
  });

  test("kata kedua yang sama ditulis utuh, lalu lanjut ke kata berikutnya", () => {
    for (const [lengkap, beda] of [
      [["Alya Rahma Putri", "Alya Rahma Sari"], ["Alya Rahma P.", "Alya Rahma S."]],
      [["Alya Rahma Putri", "Alya Rahma Pertiwi"], ["Alya Rahma Put.", "Alya Rahma Per."]],
      [["Alya Rahma", "Alya Rahma Putri"], ["Alya Rahma", "Alya Rahma P."]],
      [["Alya Rahma Putri", "Alya Rahma Sari", "Alya Ramadhani", "Alya Rizky"], ["Alya Rahma P.", "Alya Rahma S.", "Alya Ram.", "Alya Riz."]],
    ]) assert.deepEqual(U.pembedaNama(lengkap), beda, lengkap.join(" / "));
  });

  test("nama lengkap yang sama persis tetap sama; huruf besar-kecil, aksen, dan spasi tidak dianggap pembeda", () => {
    assert.deepEqual(U.pembedaNama(["Siti Aminah", "Siti Aminah"]), ["Siti A.", "Siti A."]);
    assert.deepEqual(U.pembedaNama(["Siti Aminah", " siti  AMINAH "]), ["Siti A.", "siti A."]);
    assert.deepEqual(U.pembedaNama(["Siti Aminah", "Siti Aminah", "siti amalia"]), ["Siti Ami.", "Siti Ami.", "siti Ama."]);
    assert.deepEqual(U.pembedaNama(["Zoé Rámadhani", "Zoe Rahmawati"]), ["Zoé Rám.", "Zoe Rah."]);
    assert.deepEqual(U.pembedaNama(["Alya", "Alya"]), ["Alya", "Alya"]);
    assert.deepEqual(U.pembedaNama([]), []);
  });
});

describe("cariDiAnggota", () => {
  const ang = (uid, nama, ubah = {}) => ({ uid, data: { programId: "p1", peran: "peserta", status: "diterima", kelas: "A", nama, ...ubah } });
  const data = [
    ang("u1", "Siti Aminah"),
    ang("u2", "Sinta Dewi", { kelas: "B" }),
    ang("u3", "Siti Rahma", { status: "menunggu" }),
    ang("u4", "Siti Nurhaliza", { peran: "tentor" }),
    ang("u5", "Siti Lestari", { programId: "p2" }),
    ang("u6", "Siti Wulandari", { kelas: null }),
    ang("u7", "Siti Zahra", { peran: "fasilitator" }),
    ang("u8", "siti binti", {}),
    ang("u9", "Budi Santoso"),
    ang("u10", "Siti Marlina", { kelas: "kelas buruk" }),
  ];

  test("hanya peserta diterima berkelas program ini; nama tampil singkat; urut nama", () => {
    const r = U.cariDiAnggota(data, "p1", "singkat", "si");
    // "sinta d." < "siti a." < "siti b." (tanpa beda huruf besar-kecil); u3 menunggu, u4 tentor, u5 program lain, u6 tanpa kelas,
    // u7 fasilitator, u10 kelas rusak, dan u9 (Budi) tidak ikut.
    assert.deepEqual(r, [
      { uid: "u2", nama: "Sinta D.", kelas: "B" },
      { uid: "u1", nama: "Siti A.", kelas: "A" },
      { uid: "u8", nama: "siti B.", kelas: "A" },
    ]);
    for (const h of r) assert.ok(S.idKelasValid(h.kelas));
  });

  test("pencocokan pada nama tampil: nama lengkap hanya terbuka bila program memakai tampilNama lengkap", () => {
    assert.deepEqual(U.cariDiAnggota(data, "p1", "singkat", "siti am"), [], "singkat: 'siti am' bukan awalan 'Siti A.'");
    assert.deepEqual(U.cariDiAnggota(data, "p1", "lengkap", "siti am"), [{ uid: "u1", nama: "Siti Aminah", kelas: "A" }]);
    assert.deepEqual(U.cariDiAnggota(data, "p1", "singkat", "siti a"), [{ uid: "u1", nama: "Siti A.", kelas: "A" }]);
    assert.deepEqual(U.cariDiAnggota(data, "p1", "singkat", "budi"), [{ uid: "u9", nama: "Budi S.", kelas: "A" }]);
    assert.deepEqual(U.cariDiAnggota(data, "p1", "singkat", "tidak ada"), []);
  });

  test("maksimal 20 hasil, urut nama lalu uid", () => {
    const banyak = Array.from({ length: 35 }, (_, i) => ang(`m${String(i).padStart(2, "0")}`, `Maya Tester${String(i).padStart(2, "0")}`));
    const r = U.cariDiAnggota(banyak, "p1", "lengkap", "maya");
    assert.equal(r.length, 20);
    assert.deepEqual(r.map((h) => h.uid), banyak.slice(0, 20).map((a) => a.uid));
    // Nama sama tanpa beda huruf besar-kecil: urut nama apa adanya ("D" sebelum "d"), lalu uid.
    const kembar = [ang("z2", "Dina Sari"), ang("z1", "Dina Sari"), ang("z3", "dina sari")];
    assert.deepEqual(U.cariDiAnggota(kembar, "p1", "lengkap", "dina").map((h) => h.uid), ["z1", "z2", "z3"]);
  });

  test("nama tampil yang sama di kelas yang sama dipanjangkan seperlunya; kelas lain, nama lain, dan mode lengkap tetap (A-215)", () => {
    const alya = [ang("k1", "Alya Rahmawati"), ang("k2", "Alya Ramadhani"), ang("k3", "Alya Rizky", { kelas: "B" }), ang("k4", "Alya Putri"), ang("k5", "Alya Rahmadani", { status: "menunggu" })];
    assert.deepEqual(U.cariDiAnggota(alya, "p1", "singkat", "alya"), [
      { uid: "k4", nama: "Alya P.", kelas: "A" },
      { uid: "k3", nama: "Alya R.", kelas: "B" },
      { uid: "k1", nama: "Alya Rah.", kelas: "A" },
      { uid: "k2", nama: "Alya Ram.", kelas: "A" },
    ]);
    // Yang ditanyakan layar fasilitator: nama kembarnya sendiri.
    assert.deepEqual(U.cariDiAnggota(alya, "p1", "singkat", "Alya R.").map((h) => h.nama), ["Alya R.", "Alya Rah.", "Alya Ram."]);
    assert.deepEqual(U.cariDiAnggota(alya, "p1", "singkat", "alya rah"), [], "pencocokan tetap pada nama tampil");
    assert.deepEqual(U.cariDiAnggota(alya, "p1", "lengkap", "alya ra").map((h) => h.nama), ["Alya Rahmawati", "Alya Ramadhani"]);
    assert.deepEqual(S.periksaKeluaran("kelolaPresensi", { hasil: U.cariDiAnggota(alya, "p1", "singkat", "alya") }, "cariPeserta"), []);
  });

  test("kembaran di luar 20 hasil pertama tetap memengaruhi nama yang tampil (A-215)", () => {
    const r = U.cariDiAnggota([ang("aminah", "Rara Aminah"), ...Array.from({ length: 20 }, (_, i) => ang(`amalia${i}`, "Rara Amalia"))], "p1", "singkat", "rara");
    assert.equal(r.length, 20);
    assert.ok(r.every((h) => h.uid !== "aminah" && h.nama === "Rara Ama."), JSON.stringify(r));
  });

  test("keluaran lolos skema keluaran cariPeserta", () => {
    const r = U.cariDiAnggota(data, "p1", "singkat", "si");
    assert.deepEqual(S.periksaKeluaran("kelolaPresensi", { hasil: r }, "cariPeserta"), []);
    assert.deepEqual(S.periksaKeluaran("kelolaPresensi", { hasil: [] }, "cariPeserta"), []);
  });

  test("nama panjang dipotong ke batas skema", () => {
    const panjang = ang("pj", "A".repeat(150));
    const r = U.cariDiAnggota([panjang], "p1", "lengkap", "aa");
    assert.equal(r[0].nama.length, S.BATAS.namaMaks);
    assert.deepEqual(S.periksaKeluaran("kelolaPresensi", { hasil: r }, "cariPeserta"), []);
  });

  test("tidak mengubah masukan", () => {
    const salinan = JSON.stringify(data);
    U.cariDiAnggota(data, "p1", "singkat", "si");
    assert.equal(JSON.stringify(data), salinan);
  });
});

describe("pesanGalatKueri", () => {
  test("kueri terlalu pendek atau terlalu panjang (mentah) memakai pesan Indonesia; galat lain apa adanya", () => {
    const skema = "masukan.kueri: panjang harus 2..100";
    for (const kueri of ["", "s", "é"]) assert.equal(U.pesanGalatKueri(skema, kueri), "Kata kunci pencarian minimal 2 karakter.");
    // Tepat di batas atas lolos skema, jadi tidak ada galat panjang yang perlu diganti; 101 ke atas diganti pesan Indonesia.
    for (const panjang of [101, 150, 5000]) {
      assert.equal(U.pesanGalatKueri(skema, "a".repeat(panjang)), "Kata kunci pencarian maksimal 100 karakter.", `${panjang} karakter`);
    }
    assert.equal(U.pesanGalatKueri("masukan.kueri: harus teks", 12), "masukan.kueri: harus teks");
    assert.equal(U.pesanGalatKueri("masukan.kueri: harus teks", undefined), "masukan.kueri: harus teks");
    assert.equal(U.pesanGalatKueri("masukan.programId: wajib", "s"), "masukan.programId: wajib");
  });

  test("cocok dengan pesan skema yang sebenarnya untuk kueri satu karakter", () => {
    const galat = S.periksaMasukan("kelolaPresensi", { aksi: "cariPeserta", programId: "p1", kueri: "s" });
    assert.equal(U.pesanGalatKueri(galat[0], "s"), U.GALAT_KUERI_PENDEK);
  });

  test("kueri 101 karakter: pesan skema yang sebenarnya diganti pesan Indonesia, tanpa teks skema mentah", () => {
    const kueri = "a".repeat(S.BATAS.namaMaks + 1);
    const galat = S.periksaMasukan("kelolaPresensi", { aksi: "cariPeserta", programId: "p1", kueri });
    assert.match(galat[0], /^masukan\.kueri: panjang harus 2\.\.100$/, "pesan skema mentah (yang dulu sampai ke fasilitator)");
    const pesan = U.pesanGalatKueri(galat[0], kueri);
    assert.equal(pesan, U.GALAT_KUERI_PANJANG);
    assert.equal(pesan, "Kata kunci pencarian maksimal 100 karakter.");
    assert.doesNotMatch(pesan, /masukan\.|\.\./, "tanpa jalur skema");
    // Tepat 100 karakter lolos skema sehingga tidak ada galat sama sekali.
    assert.deepEqual(S.periksaMasukan("kelolaPresensi", { aksi: "cariPeserta", programId: "p1", kueri: "a".repeat(S.BATAS.namaMaks) }), []);
  });

  test("batas panjang memakai BATAS.namaMaks (sumber tunggal), bukan angka kembar", () => {
    assert.equal(U.GALAT_KUERI_PANJANG, `Kata kunci pencarian maksimal ${S.BATAS.namaMaks} karakter.`);
  });
});

// ---------------------------------------------------------------------------------------------
// koreksi
// ---------------------------------------------------------------------------------------------

describe("koreksiSama", () => {
  const ada = { uid: "u1", delta: -3, alasan: "Salah catat.", olehUid: "a1", waktu: 1 };
  test("sama bila uid, delta, dan alasan sama; pelaku dan waktu tidak dibandingkan", () => {
    assert.equal(U.koreksiSama(ada, { uid: "u1", delta: -3, alasan: "Salah catat." }), true);
    assert.equal(U.koreksiSama({ ...ada, olehUid: "a2", waktu: 99 }, { uid: "u1", delta: -3, alasan: "Salah catat." }), true);
  });
  test("beda pada salah satu dari uid, delta, atau alasan", () => {
    assert.equal(U.koreksiSama(ada, { uid: "u2", delta: -3, alasan: "Salah catat." }), false);
    assert.equal(U.koreksiSama(ada, { uid: "u1", delta: 3, alasan: "Salah catat." }), false);
    assert.equal(U.koreksiSama(ada, { uid: "u1", delta: -3, alasan: "Salah catat" }), false);
    assert.equal(U.koreksiSama({}, { uid: "u1", delta: -3, alasan: "x" }), false);
  });
});

// ---------------------------------------------------------------------------------------------
// hitungUlangSkor: halaman uid
// ---------------------------------------------------------------------------------------------

describe("halamanUid", () => {
  const uid = (n) => `u${String(n).padStart(3, "0")}`;
  const semua = (n) => Array.from({ length: n }, (_, i) => uid(i + 1));

  test("95 uid: tiga halaman 40, 40, 15; lanjut null di akhir", () => {
    const daftar = semua(95);
    const a = U.halamanUid(daftar, undefined, 40);
    assert.equal(a.halaman.length, 40);
    assert.equal(a.lanjut, uid(40));
    const b = U.halamanUid(daftar, a.lanjut, 40);
    assert.equal(b.halaman.length, 40);
    assert.equal(b.halaman[0], uid(41));
    assert.equal(b.lanjut, uid(80));
    const c = U.halamanUid(daftar, b.lanjut, 40);
    assert.equal(c.halaman.length, 15);
    assert.equal(c.lanjut, null);
    assert.deepEqual([...a.halaman, ...b.halaman, ...c.halaman], daftar);
  });

  test("tepat satu atau dua halaman penuh: lanjut null (tanpa halaman kosong tambahan)", () => {
    assert.deepEqual(U.halamanUid(semua(40), undefined, 40).lanjut, null);
    assert.equal(U.halamanUid(semua(80), uid(40), 40).lanjut, null);
    assert.equal(U.halamanUid(semua(80), undefined, 40).lanjut, uid(40));
    assert.equal(U.halamanUid(semua(41), undefined, 40).lanjut, uid(40));
    assert.deepEqual(U.halamanUid(semua(41), uid(40), 40), { halaman: [uid(41)], lanjut: null });
  });

  test("urut uid, tanpa duplikat, tidak peduli urutan masukan; setelah eksklusif", () => {
    assert.deepEqual(U.halamanUid(["c", "a", "b", "a", "c"], undefined, 10), { halaman: ["a", "b", "c"], lanjut: null });
    assert.deepEqual(U.halamanUid(["c", "a", "b"], "a", 10), { halaman: ["b", "c"], lanjut: null });
    assert.deepEqual(U.halamanUid(["c", "a", "b"], "b", 10), { halaman: ["c"], lanjut: null });
  });

  test("setelah yang tidak ada di daftar, di luar ujung, atau daftar kosong", () => {
    assert.deepEqual(U.halamanUid(["a", "c", "e"], "b", 10), { halaman: ["c", "e"], lanjut: null });
    assert.deepEqual(U.halamanUid(["a", "c", "e"], "z", 10), { halaman: [], lanjut: null });
    assert.deepEqual(U.halamanUid(["a", "c", "e"], "", 10), { halaman: ["a", "c", "e"], lanjut: null });
    assert.deepEqual(U.halamanUid([], undefined, 40), { halaman: [], lanjut: null });
    assert.deepEqual(U.halamanUid([], "a", 40), { halaman: [], lanjut: null });
  });

  test("ukuran kecil: lanjut selalu uid terakhir halaman", () => {
    const daftar = ["a", "b", "c", "d", "e"];
    let setelah;
    const potongan = [];
    for (let i = 0; i < 10; i++) {
      const h = U.halamanUid(daftar, setelah, 2);
      potongan.push(h.halaman);
      if (h.lanjut === null) break;
      assert.equal(h.lanjut, h.halaman[h.halaman.length - 1]);
      setelah = h.lanjut;
    }
    assert.deepEqual(potongan, [["a", "b"], ["c", "d"], ["e"]]);
  });

  test("tidak mengubah masukan", () => {
    const daftar = ["b", "a"];
    U.halamanUid(daftar, undefined, 10);
    assert.deepEqual(daftar, ["b", "a"]);
  });
});

// ---------------------------------------------------------------------------------------------
// jalankanTransaksi
// ---------------------------------------------------------------------------------------------

describe("jalankanTransaksi", () => {
  // Paling banyak yang sah: satu percobaan awal, satu ulangan ALREADY_EXISTS, dan tiga ulangan transaksi tertutup (empat sudah
  // cukup untuk tes mana pun di sini). Lebih dari itu berarti batas ulangan hilang: gagal cepat, jangan menggantung.
  const BATAS_PANGGILAN = 8;
  const dbPalsu = (perilaku) => {
    const panggilan = [];
    return {
      panggilan,
      runTransaction: async (kerja, opsi) => {
        panggilan.push(opsi);
        if (panggilan.length > BATAS_PANGGILAN) assert.fail(`transaksi diulang tanpa batas (${panggilan.length} panggilan)`);
        return perilaku(panggilan.length, kerja);
      },
    };
  };

  test("hasil diteruskan dan percobaan ulang transaksi diturunkan ke 5 (anggaran waktu; tes anggaran di anggaran-percobaan-m5.test.mjs)", async () => {
    const db = dbPalsu(async (_n, kerja) => kerja({}));
    assert.equal(await U.jalankanTransaksi(db, async () => 42), 42);
    assert.deepEqual(db.panggilan, [{ maxAttempts: 5 }]);
    assert.deepEqual(U.OPSI_TRANSAKSI, { maxAttempts: 5 });
  });

  test("ALREADY_EXISTS diulang sekali: bacaan ulang melihat dokumen yang dibuat pihak lain", async () => {
    const db = dbPalsu(async (n) => {
      if (n === 1) throw Object.assign(new Error("6 ALREADY_EXISTS"), { code: 6 });
      return "jawaban idempoten";
    });
    assert.equal(await U.jalankanTransaksi(db, async () => "x"), "jawaban idempoten");
    assert.equal(db.panggilan.length, 2);
  });

  test("ALREADY_EXISTS yang menetap dilempar setelah satu ulangan sebagai already-exists", async () => {
    const db = dbPalsu(async () => {
      throw Object.assign(new Error("6 ALREADY_EXISTS"), { code: 6 });
    });
    await assert.rejects(U.jalankanTransaksi(db, async () => "x"), galatHttps("already-exists", "Data sudah ada."));
    assert.equal(db.panggilan.length, 2);
  });

  test("HttpsError dari pengendali tidak diulang, termasuk already-exists kontrak (id koreksi)", async () => {
    const db = dbPalsu(async (_n, kerja) => kerja({}));
    const kontrak = new HttpsError("already-exists", U.GALAT_ID_KOREKSI);
    await assert.rejects(U.jalankanTransaksi(db, async () => { throw kontrak; }), (e) => e === kontrak);
    assert.equal(db.panggilan.length, 1, "tidak diulang");
    const lain = new HttpsError("failed-precondition", U.GALAT_BUKAN_PESERTA);
    await assert.rejects(U.jalankanTransaksi(db, async () => { throw lain; }), (e) => e === lain);
    assert.equal(db.panggilan.length, 2);
  });

  test("ABORTED dipetakan ke aborted dan tidak diulang di sini (Firestore sudah mengulang)", async () => {
    const db = dbPalsu(async () => {
      throw Object.assign(new Error("10 ABORTED"), { code: 10 });
    });
    await assert.rejects(U.jalankanTransaksi(db, async () => "x"), galatHttps("aborted", "Server sedang sibuk. Coba lagi."));
    assert.equal(db.panggilan.length, 1);
  });

  const tertutup = () => Object.assign(new Error("3 INVALID_ARGUMENT: Transaction is invalid or closed."), { code: 3 });

  test("transaksi tertutup di tengah jalan (INVALID_ARGUMENT) diulang dari awal sampai berhasil", async () => {
    const db = dbPalsu(async (n) => {
      if (n <= 2) throw tertutup();
      return "berhasil";
    });
    assert.equal(await U.jalankanTransaksi(db, async () => "x"), "berhasil");
    assert.equal(db.panggilan.length, 3);
  });

  test("transaksi tertutup yang menetap menjadi aborted setelah tiga ulangan tambahan", async () => {
    const db = dbPalsu(async () => {
      throw tertutup();
    });
    await assert.rejects(U.jalankanTransaksi(db, async () => "x"), galatHttps("aborted", "Server sedang sibuk. Coba lagi."));
    assert.equal(db.panggilan.length, 4, "satu percobaan awal dan tiga ulangan");
  });

  test("INVALID_ARGUMENT lain (bukan transaksi tertutup) tidak diulang", async () => {
    const lain = Object.assign(new Error("3 INVALID_ARGUMENT: dokumen terlalu besar"), { code: 3 });
    const db = dbPalsu(async () => {
      throw lain;
    });
    await assert.rejects(U.jalankanTransaksi(db, async () => "x"), (e) => e === lain);
    assert.equal(db.panggilan.length, 1);
  });

  test("transaksiTertutup hanya mengenali kode 3 dengan pesan transaksi tertutup", () => {
    assert.equal(U.transaksiTertutup(tertutup()), true);
    assert.equal(U.transaksiTertutup(Object.assign(new Error("Transaction is invalid or closed."), { code: 3 })), true);
    assert.equal(U.transaksiTertutup(Object.assign(new Error("Transaction is invalid or closed."), { code: 10 })), false);
    assert.equal(U.transaksiTertutup(Object.assign(new Error("lain"), { code: 3 })), false);
    for (const v of [null, undefined, "teks", 3, {}, { code: 3 }, new HttpsError("aborted", "x")]) assert.equal(U.transaksiTertutup(v), false, String(v));
  });

  test("ALREADY_EXISTS dan transaksi tertutup bergantian: masing-masing diulang sesuai jatahnya", async () => {
    const db = dbPalsu(async (n) => {
      if (n === 1) throw Object.assign(new Error("6 ALREADY_EXISTS"), { code: 6 });
      if (n === 2) throw tertutup();
      return "ok";
    });
    assert.equal(await U.jalankanTransaksi(db, async () => "x"), "ok");
    assert.equal(db.panggilan.length, 3);
  });

  test("galat tak dikenal diteruskan apa adanya", async () => {
    const aneh = Object.assign(new Error("lain"), { code: 14 });
    const db = dbPalsu(async () => {
      throw aneh;
    });
    await assert.rejects(U.jalankanTransaksi(db, async () => "x"), (e) => e === aneh);
  });
});

// ---------------------------------------------------------------------------------------------
// Pesan kontrak
// ---------------------------------------------------------------------------------------------

describe("pesan galat kontrak bagian 8.6", () => {
  test("persis seperti kontrak", () => {
    assert.equal(U.GALAT_BUKAN_FASILITATOR, "Hanya fasilitator kelas ini yang bisa mengubah kehadiran.");
    assert.equal(U.GALAT_BELUM_ABSEN, "Peserta ini belum absen di pertemuan ini.");
    assert.equal(U.GALAT_KOREKSI_NEGATIF, "Koreksi ini membuat poin peserta menjadi negatif.");
    assert.equal(U.GALAT_ID_KOREKSI, "Id koreksi sudah dipakai untuk koreksi lain.");
    assert.equal(U.GALAT_KUERI_PENDEK, "Kata kunci pencarian minimal 2 karakter.");
    assert.equal(U.GALAT_ALASAN_PENDEK, "Alasan koreksi minimal 3 karakter.");
    assert.equal(U.LIMIT_KEANGGOTAAN, 900);
  });

  test("pesan koreksi negatif sama dengan pesan RangeError poin.ts (pemetaan berdasarkan pesan)", () => {
    assert.throws(() => P.tambahKoreksi({ ...P.SKOR_KOSONG }, -1), { name: "RangeError", message: U.GALAT_KOREKSI_NEGATIF });
  });
});

// ---------------------------------------------------------------------------------------------
// Penjaga kerangka (A-54) dan larangan lain
// ---------------------------------------------------------------------------------------------

describe("pengendali presensi dan hitungUlangSkor memenuhi kerangka A-54", () => {
  const sumber = (jalur) => readFileSync(new URL(`../../src/bimbel/${jalur}.ts`, import.meta.url), "utf8").replace(/\/\*[\s\S]*?\*\//g, "").replace(/^\s*\/\/.*$/gm, "");

  const adminSaja = [
    ["presensi/koreksi", "periksaMasukan(CALLABLE.kelolaPresensi"],
    ["presensi/resetCoba", "periksaMasukan(CALLABLE.kelolaPresensi"],
    ["hitungUlangSkor/pengendali", "periksaMasukan(CALLABLE.hitungUlangSkor"],
    // Absen seminar (A-112): keempat aksi lewat satu gerbang `gerbangAdmin` di berkas yang sama.
    ["presensi/seminar", "periksaMasukan(CALLABLE.kelolaPresensi"],
  ];
  for (const [berkas, pemeriksa] of adminSaja) {
    test(`${berkas}: wajibMasuk, wajibAdmin, lalu periksaMasukan; galat pertama menjadi invalid-argument`, () => {
      const src = sumber(berkas);
      const iMasuk = src.indexOf("wajibMasuk(req)");
      const iAdmin = src.indexOf("await wajibAdmin(");
      const iPeriksa = src.indexOf(pemeriksa);
      assert.ok(iMasuk >= 0 && iAdmin > iMasuk && iPeriksa > iAdmin, `${berkas}: urutan wajibMasuk, wajibAdmin, periksaMasukan`);
      assert.match(src, /new HttpsError\("invalid-argument", galat\[0\]\)/);
    });
  }

  const staf = [
    ["presensi/bonus", "gerbangPeranPertemuan(req, uid)"],
    ["presensi/manual", "gerbangPeranPertemuan(req, uid)"],
    ["presensi/hapusHadir", "gerbangPeranPertemuan(req, uid)"],
    ["presensi/cariPeserta", "gerbangPeranProgram(req, uid)"],
  ];
  for (const [berkas, gerbang] of staf) {
    test(`${berkas}: wajibMasuk, gerbang peran (admin atau fasilitator), lalu periksaMasukan`, () => {
      const src = sumber(berkas);
      const iMasuk = src.indexOf("wajibMasuk(req)");
      const iGerbang = src.indexOf(gerbang);
      const iPeriksa = src.indexOf("periksaMasukan(CALLABLE.kelolaPresensi");
      assert.ok(iMasuk >= 0 && iGerbang > iMasuk && iPeriksa > iGerbang, `${berkas}: urutan wajibMasuk, gerbang, periksaMasukan`);
    });
  }

  const semua = ["presensi/bonus", "presensi/manual", "presensi/hapusHadir", "presensi/cariPeserta", "presensi/koreksi", "presensi/resetCoba", "presensi/seminar", "presensi/umum", "hitungUlangSkor/pengendali"];
  for (const berkas of semua) {
    test(`${berkas}: bukan rintisan, tidak membaca jam dari payload, tidak memakai klien Web SDK`, () => {
      const src = sumber(berkas);
      assert.doesNotMatch(src, /belumDiimplementasikan/);
      assert.doesNotMatch(src, /req\.data\??\.(sekarang|waktuMs|sekarangMs)/);
      assert.doesNotMatch(src, /\bmasukan\.(sekarang|waktuMs|sekarangMs)\b/);
      assert.doesNotMatch(src, /from "firebase\/firestore"/);
    });
  }

  test("tindakan yang menulis memakai Timestamp.fromMillis atau serverTimestamp, bukan jam payload", () => {
    for (const berkas of ["presensi/bonus", "presensi/manual", "presensi/koreksi"]) {
      assert.match(sumber(berkas), /Timestamp\.fromMillis\(Date\.now\(\)\)/, berkas);
    }
  });

  test("kepemilikan: aksi buka dan tutup bukan bagian berkas ini (tetap rintisan atau milik tugas lain)", () => {
    for (const berkas of ["presensi/bonus", "presensi/manual", "presensi/hapusHadir", "presensi/cariPeserta", "presensi/koreksi", "presensi/resetCoba", "presensi/umum"]) {
      assert.doesNotMatch(sumber(berkas), /from "\.\/(buka|tutup)\.js"/, berkas);
    }
  });
});
