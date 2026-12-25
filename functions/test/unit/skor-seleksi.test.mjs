// Tes unit bagian murni seleksi, penempatan, dan skor (kontrak bagian 4.10, 8.5, A-15, A-21, A-30, A-65). Tanpa emulator.
// Mencakup `skor.ts` (penyusun skor) dan `pendaftar/umum.ts` (rencana keputusan, pembagian kelas, slot, peringatan, kolam kerja).
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { describe, test } from "node:test";

const S = await import("../../lib/bimbel/skema.js");
const P = await import("../../lib/bimbel/poin.js");
const K = await import("../../lib/bimbel/skor.js");
const U = await import("../../lib/bimbel/pendaftar/umum.js");
const I = await import("../../lib/bimbel/program/isiDataUji.js");

// lib/ berformat CommonJS: pakai HttpsError dari require supaya instanceof cocok dengan kelas milik lib.
const { HttpsError } = createRequire(import.meta.url)("firebase-functions/v2/https");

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

const absen = (dasar, bonus = 0, lintas = false) => ({ poinDasar: dasar, poinBonus: bonus, lintasKelas: lintas });
const sumberKosong = { absen: [], koreksi: [], abstrakDiterima: [] };
const skorUji = { uid: "u1", nama: "Rani C.", kelas: null, poin: 25, hadir: 20, lintas: 0, bonus: 0, abstrak: 5, hadiah: 0, koreksi: 0, uji: true };

// ---------------------------------------------------------------------------------------------
// skor.ts: sumberDariDokumen
// ---------------------------------------------------------------------------------------------

describe("sumberDariDokumen", () => {
  test("absen, koreksi, dan abstrak diterima dibaca apa adanya", () => {
    const s = K.sumberDariDokumen({
      absen: [absen(10, 2), absen(13, 0, true)],
      koreksi: [{ delta: 5 }, { delta: -3 }],
      abstrak: [{ status: "diterima", poin: 5 }, { status: "diajukan", poin: 0 }, { status: "ditolak", poin: 5 }],
    });
    assert.deepEqual(s.absen, [
      { poinDasar: 10, poinBonus: 2, lintas: false },
      { poinDasar: 13, poinBonus: 0, lintas: true },
    ]);
    assert.deepEqual(s.koreksi, [5, -3]);
    assert.deepEqual(s.abstrakDiterima, [5]);
  });

  test("hanya abstrak berstatus diterima yang dihitung, dengan poin yang tersimpan di dokumennya", () => {
    const s = K.sumberDariDokumen(
      { absen: [], koreksi: [], abstrak: [{ status: "diterima", poin: 7 }, { status: "diterima", poin: 3 }] },
      { hadir: 10, lintasKelas: 0, bonusMaks: 5, kodeDetik: 60, absenMenit: 120, abstrak: 99, abstrakHari: 14 },
    );
    assert.deepEqual(s.abstrakDiterima, [7, 3]);
  });

  test("angka yang hilang atau rusak dibaca nol; poinDasar hilang dihitung dari pengaturan poin program", () => {
    const rusak = [NaN, Infinity, -Infinity, "10", null, undefined, {}, []];
    for (const v of rusak) {
      const s = K.sumberDariDokumen({
        absen: [{ poinDasar: 10, poinBonus: v, lintasKelas: false }],
        koreksi: [{ delta: v }],
        abstrak: [{ status: "diterima", poin: v }],
      });
      assert.equal(s.absen[0].poinBonus, 0, `bonus ${String(v)}`);
      assert.deepEqual(s.koreksi, [0], `koreksi ${String(v)}`);
      assert.deepEqual(s.abstrakDiterima, [0], `abstrak ${String(v)}`);
    }
    const konfig = { hadir: 12, lintasKelas: 3 };
    const s = K.sumberDariDokumen({ absen: [{ lintasKelas: true }, { lintasKelas: false }, { poinDasar: NaN }], koreksi: [], abstrak: [] }, konfig);
    assert.deepEqual(s.absen.map((a) => a.poinDasar), [15, 12, 12]);
    // Tanpa pengaturan: bawaan kontrak (hadir 10, lintas 0).
    const b = K.sumberDariDokumen({ absen: [{ lintasKelas: true }], koreksi: [], abstrak: [] });
    assert.equal(b.absen[0].poinDasar, 10);
  });

  test("lintasKelas hanya true bila persis true", () => {
    const s = K.sumberDariDokumen({ absen: [{ poinDasar: 10, lintasKelas: "true" }, { poinDasar: 10, lintasKelas: 1 }, { poinDasar: 10 }], koreksi: [], abstrak: [] });
    assert.deepEqual(s.absen.map((a) => a.lintas), [false, false, false]);
  });
});

// ---------------------------------------------------------------------------------------------
// skor.ts: susunDokumenSkor
// ---------------------------------------------------------------------------------------------

describe("susunDokumenSkor", () => {
  const dasar = { uid: "u1", nama: "Siti Aminah", kelas: "A", tampilNama: "singkat", skorLama: null };

  test("membangun skor dari absen, koreksi, dan abstrak (poin = Σdasar + bonus + abstrak + koreksi)", () => {
    const sumber = K.sumberDariDokumen({
      absen: [absen(10), absen(13, 5, true), absen(10, 2)],
      koreksi: [{ delta: -3 }, { delta: 8 }],
      abstrak: [{ status: "diterima", poin: 5 }],
    });
    const h = K.susunDokumenSkor({ ...dasar, sumber });
    assert.equal(h.aksi, "tulis");
    assert.deepEqual(h.dokumen, {
      uid: "u1",
      nama: "Siti A.",
      kelas: "A",
      hadir: 3,
      lintas: 1,
      bonus: 7,
      abstrak: 5,
      hadiah: 0,
      koreksi: 5,
      poin: 33 + 7 + 5 + 5,
    });
  });

  test("hadiah kampanye: poin = Σdasar + bonus + abstrak + hadiah + koreksi; hadiah saja cukup untuk menulis skor", () => {
    const sumber = K.sumberDariDokumen({
      absen: [absen(10)],
      koreksi: [{ delta: -2 }],
      abstrak: [],
      hadiah: [{ poin: 50 }, { poin: 25 }, { poin: "rusak" }],
    });
    assert.deepEqual(sumber.hadiah, [50, 25, 0]);
    const h = K.susunDokumenSkor({ ...dasar, sumber });
    assert.equal(h.dokumen.hadiah, 75);
    assert.equal(h.dokumen.poin, 10 + 75 - 2);
    const hanyaHadiah = K.susunDokumenSkor({ ...dasar, sumber: K.sumberDariDokumen({ absen: [], koreksi: [], abstrak: [], hadiah: [{ poin: 30 }] }) });
    assert.equal(hanyaHadiah.aksi, "tulis");
    assert.equal(hanyaHadiah.dokumen.poin, 30);
  });

  test("nama tampil mengikuti tampilNama program: singkat, lengkap, dan nilai tak dikenal dianggap singkat", () => {
    const sumber = { ...sumberKosong, absen: [{ poinDasar: 10, poinBonus: 0, lintas: false }] };
    assert.equal(K.susunDokumenSkor({ ...dasar, sumber, tampilNama: "singkat" }).dokumen.nama, "Siti A.");
    assert.equal(K.susunDokumenSkor({ ...dasar, sumber, tampilNama: "lengkap" }).dokumen.nama, "Siti Aminah");
    for (const mode of ["aneh", null, undefined, ""]) {
      assert.equal(K.susunDokumenSkor({ ...dasar, sumber, tampilNama: mode }).dokumen.nama, "Siti A.", String(mode));
    }
    assert.equal(K.susunDokumenSkor({ ...dasar, sumber, nama: "Muhammad Rizky Pratama" }).dokumen.nama, "Muhammad R.");
    assert.equal(K.susunDokumenSkor({ ...dasar, sumber, nama: "Budi" }).dokumen.nama, "Budi");
  });

  test("kelas null (peserta belum berkelas) dibawa apa adanya", () => {
    const sumber = { ...sumberKosong, koreksi: [5] };
    assert.equal(K.susunDokumenSkor({ ...dasar, kelas: null, sumber }).dokumen.kelas, null);
  });

  test("poin tanpa klem: koreksi negatif boleh membuat poin di bawah nol", () => {
    const sumber = K.sumberDariDokumen({ absen: [], koreksi: [{ delta: -5 }], abstrak: [] });
    const h = K.susunDokumenSkor({ ...dasar, sumber });
    assert.equal(h.aksi, "tulis");
    assert.equal(h.dokumen.poin, -5);
    assert.equal(h.dokumen.koreksi, -5);
  });

  test("koreksi yang saling meniadakan tetap sumber: skor ditulis, bukan dilewati", () => {
    const sumber = K.sumberDariDokumen({ absen: [], koreksi: [{ delta: 5 }, { delta: -5 }], abstrak: [] });
    const h = K.susunDokumenSkor({ ...dasar, sumber });
    assert.equal(h.aksi, "tulis");
    assert.equal(h.dokumen.poin, 0);
    assert.equal(h.dokumen.koreksi, 0);
  });

  test("tanpa sumber dan skor belum ada: dilewati, kecuali buatBilaKosong (skor nol)", () => {
    assert.deepEqual(K.susunDokumenSkor({ ...dasar, sumber: sumberKosong }), { aksi: "lewati", alasan: "kosong" });
    assert.deepEqual(K.susunDokumenSkor({ ...dasar, sumber: sumberKosong, buatBilaKosong: false }), { aksi: "lewati", alasan: "kosong" });
    const h = K.susunDokumenSkor({ ...dasar, sumber: sumberKosong, buatBilaKosong: true });
    assert.equal(h.aksi, "tulis");
    assert.deepEqual(h.dokumen, { uid: "u1", nama: "Siti A.", kelas: "A", poin: 0, hadir: 0, lintas: 0, bonus: 0, abstrak: 0, hadiah: 0, koreksi: 0 });
  });

  test("tanpa sumber dan skor lama bertanda uji: JANGAN menimpa (juga bila buatBilaKosong)", () => {
    for (const buatBilaKosong of [undefined, false, true]) {
      const h = K.susunDokumenSkor({ ...dasar, sumber: sumberKosong, skorLama: skorUji, buatBilaKosong });
      assert.deepEqual(h, { aksi: "lewati", alasan: "skorUji" }, `buatBilaKosong=${buatBilaKosong}`);
    }
  });

  test("tanpa sumber dan skor lama biasa: ditulis ulang sebagai skor nol", () => {
    const lama = { ...skorUji, uji: undefined, poin: 99, hadir: 9 };
    delete lama.uji;
    const h = K.susunDokumenSkor({ ...dasar, sumber: sumberKosong, skorLama: lama });
    assert.equal(h.aksi, "tulis");
    assert.equal(h.dokumen.poin, 0);
    assert.equal(h.dokumen.hadir, 0);
    // uji: false juga bukan skor contoh.
    const h2 = K.susunDokumenSkor({ ...dasar, sumber: sumberKosong, skorLama: { ...lama, uji: false } });
    assert.equal(h2.aksi, "tulis");
  });

  test("ada sumber dan skor lama bertanda uji: dibangun ulang dari sumber, tanpa tanda uji", () => {
    const sumber = K.sumberDariDokumen({ absen: [absen(10)], koreksi: [], abstrak: [] });
    const h = K.susunDokumenSkor({ ...dasar, sumber, skorLama: skorUji });
    assert.equal(h.aksi, "tulis");
    assert.equal(h.dokumen.poin, 10);
    assert.equal(h.dokumen.hadir, 1);
    assert.ok(!("uji" in h.dokumen));
  });

  test("peserta data contoh: poin contohnya bertahan walau sudah punya sumber; akun sungguhan tetap dibangun ulang (A-216)", () => {
    const uid = I.uidUji("p1", 1);
    const contoh = { ...skorUji, uid, poin: 210 };
    const ragam = {
      koreksi: { koreksi: [{ delta: 5 }] },
      "hadir manual": { absen: [absen(10)] },
      abstrak: { abstrak: [{ status: "diterima", poin: 5 }] },
      hadiah: { hadiah: [{ poin: 50 }] },
    };
    for (const [nama, isi] of Object.entries(ragam)) {
      const sumber = K.sumberDariDokumen({ absen: [], koreksi: [], abstrak: [], ...isi });
      for (const buatBilaKosong of [undefined, true]) {
        assert.deepEqual(K.susunDokumenSkor({ ...dasar, uid, sumber, skorLama: contoh, buatBilaKosong }), { aksi: "lewati", alasan: "skorUji" }, nama);
      }
      // Admin yang mencoba sendiri di program uji: skornya bertanda uji, tetapi uid-nya akun sungguhan.
      const admin = K.susunDokumenSkor({ ...dasar, sumber, skorLama: skorUji });
      assert.equal(admin.aksi, "tulis", nama);
      assert.notEqual(admin.dokumen.poin, skorUji.poin, nama);
      // Tanpa tanda uji, skor uid contoh pun mengikuti sumbernya.
      const { uji: _uji, ...tanpaTanda } = contoh;
      assert.equal(K.susunDokumenSkor({ ...dasar, uid, sumber, skorLama: tanpaTanda }).aksi, "tulis", nama);
      assert.equal(K.susunDokumenSkor({ ...dasar, uid, sumber, skorLama: null }).aksi, "tulis", nama);
    }
  });

  test("adalahUidUji: hanya uid data contoh; uid akun tidak memuat tanda hubung", () => {
    for (const uid of [I.uidUji("p1", 1), I.uidUji("AbC123", 300)]) assert.equal(K.adalahUidUji(uid), true, uid);
    for (const uid of ["u1", "uji", "ujian-1", "ujiKx3PqLmN8vRtYwZaBcDeFgHiJ", "Uji-p1-1", ""]) assert.equal(K.adalahUidUji(uid), false, uid);
  });

  test("sama dengan bangunSkor dari poin.ts", () => {
    const sumber = K.sumberDariDokumen({
      absen: [absen(10, 1), absen(11, 0, true)],
      koreksi: [{ delta: 2 }],
      abstrak: [{ status: "diterima", poin: 4 }],
    });
    const h = K.susunDokumenSkor({ ...dasar, sumber });
    const { hadir, lintas, bonus, abstrak, hadiah, koreksi, poin } = h.dokumen;
    assert.deepEqual({ hadir, lintas, bonus, abstrak, hadiah, koreksi, poin }, P.bangunSkor(sumber));
  });

  test("hasil lolos periksaBentukDokumen('skor') untuk berbagai bentuk masukan", () => {
    const acakan = acak(7);
    for (let i = 0; i < 200; i++) {
      const n = Math.floor(acakan() * 6);
      const sumber = K.sumberDariDokumen({
        absen: Array.from({ length: n }, () => absen(Math.floor(acakan() * 14), Math.floor(acakan() * 6), acakan() < 0.3)),
        koreksi: Array.from({ length: Math.floor(acakan() * 3) }, () => ({ delta: Math.floor(acakan() * 20) - 10 })),
        abstrak: Array.from({ length: Math.floor(acakan() * 3) }, () => ({ status: "diterima", poin: 5 })),
      });
      const kelas = acakan() < 0.5 ? null : "B";
      const h = K.susunDokumenSkor({ ...dasar, kelas, sumber, buatBilaKosong: true });
      assert.equal(h.aksi, "tulis");
      assert.deepEqual(S.periksaBentukDokumen("skor", { ...h.dokumen, diperbarui: 0 }, "u1"), [], JSON.stringify(h.dokumen));
    }
  });

  test("bangun ulang dari sumber sama dengan penerapan bertahap fungsi poin.ts (acak, deterministik)", () => {
    const acakan = acak(2026);
    for (let putaran = 0; putaran < 100; putaran++) {
      let bertahap = { ...P.SKOR_KOSONG };
      const dokAbsen = [];
      const dokKoreksi = [];
      const dokAbstrak = [];
      for (let i = 0; i < 12; i++) {
        const r = acakan();
        if (r < 0.5) {
          const lintas = acakan() < 0.3;
          const a = { poinDasar: lintas ? 13 : 10, poinBonus: 0, lintasKelas: lintas };
          bertahap = P.tambahAbsen(bertahap, { poinDasar: a.poinDasar, lintas });
          const bonus = Math.floor(acakan() * 6);
          bertahap = P.ubahBonus(bertahap, 0, bonus);
          a.poinBonus = bonus;
          dokAbsen.push(a);
        } else if (r < 0.75) {
          const delta = Math.floor(acakan() * 11) - 5;
          if (delta === 0) continue;
          bertahap = { ...bertahap, koreksi: bertahap.koreksi + delta, poin: bertahap.poin + delta };
          dokKoreksi.push({ delta });
        } else {
          bertahap = P.ubahAbstrak(bertahap, 0, 5);
          dokAbstrak.push({ status: "diterima", poin: 5 });
        }
      }
      const h = K.susunDokumenSkor({
        ...dasar,
        sumber: K.sumberDariDokumen({ absen: dokAbsen, koreksi: dokKoreksi, abstrak: dokAbstrak }),
        buatBilaKosong: true,
      });
      const { nama, uid, kelas, ...angka } = h.dokumen;
      assert.deepEqual(angka, bertahap, `putaran ${putaran}`);
    }
  });
});

describe("skorBerubah", () => {
  const dok = { uid: "u1", nama: "Siti A.", kelas: "A", poin: 10, hadir: 1, lintas: 0, bonus: 0, abstrak: 0, hadiah: 0, koreksi: 0 };
  test("skor belum ada: berubah", () => assert.equal(K.skorBerubah(dok, null), true));
  test("sama persis: tidak berubah (diperbarui tidak dibandingkan)", () => {
    assert.equal(K.skorBerubah(dok, { ...dok, diperbarui: 123 }), false);
  });
  test("satu kolom berbeda: berubah", () => {
    for (const k of ["nama", "kelas", "poin", "hadir", "lintas", "bonus", "abstrak", "hadiah", "koreksi"]) {
      assert.equal(K.skorBerubah(dok, { ...dok, [k]: k === "nama" || k === "kelas" ? "x" : 99 }), true, k);
    }
  });
  test("skor lama masih bertanda uji: berubah walau angkanya sama", () => {
    assert.equal(K.skorBerubah(dok, { ...dok, uji: true }), true);
  });
  test("skor lama tanpa kolom hadiah (sebelum A-121) sama dengan hadiah 0; hadiah baru selain 0 tetap berubah", () => {
    const { hadiah: _h, ...lama } = dok;
    assert.equal(K.skorBerubah(dok, lama), false);
    assert.equal(K.skorBerubah({ ...dok, hadiah: 5, poin: 15 }, { ...lama, poin: 15 }), true);
    assert.equal(K.skorBerubah(dok, { ...lama, hadiah: null }), true, "null bukan nol: dokumen rusak tetap diperbaiki");
  });
});

// `putuskan` tidak menulis ulang skor yang tidak berubah (tinjauan independen, biaya tulis); `hitungUlangSkor` tetap memakai
// bawaan (selalu menulis, supaya dokumen yang rusak diganti utuh).
describe("terapkanSkor: lewatiBilaSama", () => {
  const dok = { uid: "u1", nama: "Siti A.", kelas: "A", poin: 10, hadir: 1, lintas: 0, bonus: 0, abstrak: 0, hadiah: 0, koreksi: 0 };
  const txPalsu = () => {
    const tulis = [];
    return { tulis, set: (ref, data) => void tulis.push({ ref, data }) };
  };
  const rencanaTulis = (berubah) => ({ ref: { path: "program/p1/skor/u1" }, skorLama: berubah ? null : { ...dok }, hasil: { aksi: "tulis", dokumen: dok }, berubah });

  test("bawaan: selalu menulis, juga bila tidak berubah (dokumen diganti utuh)", () => {
    const tx = txPalsu();
    const hasil = K.terapkanSkor(tx, rencanaTulis(false));
    assert.equal(tx.tulis.length, 1);
    assert.deepEqual(tx.tulis[0].data.uid, "u1");
    assert.ok("diperbarui" in tx.tulis[0].data, "diperbarui ditulis");
    assert.deepEqual([hasil.aksi, hasil.berubah], ["ditulis", false]);
  });

  test("lewatiBilaSama dan tidak berubah: tidak ada tulisan, aksi dilewati dengan alasan tidakBerubah", () => {
    const tx = txPalsu();
    const hasil = K.terapkanSkor(tx, rencanaTulis(false), { lewatiBilaSama: true });
    assert.equal(tx.tulis.length, 0, "tidak ada tx.set");
    assert.deepEqual([hasil.aksi, hasil.alasan, hasil.berubah], ["dilewati", "tidakBerubah", false]);
  });

  test("lewatiBilaSama tetapi berubah: tetap menulis", () => {
    const tx = txPalsu();
    const hasil = K.terapkanSkor(tx, rencanaTulis(true), { lewatiBilaSama: true });
    assert.equal(tx.tulis.length, 1);
    assert.deepEqual([hasil.aksi, hasil.berubah], ["ditulis", true]);
  });

  test("opsi lain atau tanpa opsi tidak mengubah perilaku; rencana yang sudah dilewati tetap dilewati", () => {
    for (const opsi of [undefined, {}, { lewatiBilaSama: false }]) {
      const tx = txPalsu();
      K.terapkanSkor(tx, rencanaTulis(false), opsi);
      assert.equal(tx.tulis.length, 1, JSON.stringify(opsi));
    }
    const tx = txPalsu();
    const lewati = { ref: { path: "x" }, skorLama: null, hasil: { aksi: "lewati", alasan: "skorUji" }, berubah: false };
    assert.deepEqual(K.terapkanSkor(tx, lewati, { lewatiBilaSama: true }), { aksi: "dilewati", alasan: "skorUji", berubah: false });
    assert.equal(tx.tulis.length, 0);
  });
});

// ---------------------------------------------------------------------------------------------
// umum.ts: pembacaan longgar
// ---------------------------------------------------------------------------------------------

describe("pembacaan longgar data pendaftar", () => {
  test("peranDari: kosong atau tak dikenal dibaca peserta", () => {
    assert.equal(U.peranDari({ peran: "tentor" }), "tentor");
    assert.equal(U.peranDari({ peran: "fasilitator" }), "fasilitator");
    for (const p of [{ peran: "" }, { peran: "admin" }, { peran: 1 }, {}, undefined, { peran: null }]) {
      assert.equal(U.peranDari(p), "peserta", JSON.stringify(p));
    }
  });
  test("statusDari: nilai tak dikenal dibaca menunggu", () => {
    for (const s of ["menunggu", "diterima", "ditolak"]) assert.equal(U.statusDari({ status: s }), s);
    for (const p of [{ status: "dihapus" }, { status: 1 }, {}, undefined]) assert.equal(U.statusDari(p), "menunggu");
  });
  test("kelasDari: teks tak kosong atau null", () => {
    assert.equal(U.kelasDari({ kelas: "A" }), "A");
    for (const p of [{ kelas: "" }, { kelas: null }, { kelas: 1 }, {}, undefined]) assert.equal(U.kelasDari(p), null);
  });
  test("namaLengkap: dari data.nama (dipangkas dan dipotong), cadangan bila kosong", () => {
    assert.equal(U.namaLengkap({ data: { nama: "  Siti Aminah " } }, "?"), "Siti Aminah");
    assert.equal(U.namaLengkap({ data: { nama: "x".repeat(150) } }, "?").length, S.BATAS.namaMaks);
    for (const p of [{ data: { nama: "   " } }, { data: {} }, { data: { nama: 5 } }, {}, undefined]) assert.equal(U.namaLengkap(p, "cadangan"), "cadangan");
  });
  test("kelasProgram: hanya teks tak kosong", () => {
    assert.deepEqual(U.kelasProgram({ kelas: ["A", "B"] }), ["A", "B"]);
    assert.deepEqual(U.kelasProgram({ kelas: ["A", "", 3, null, "B"] }), ["A", "B"]);
    assert.deepEqual(U.kelasProgram({}), []);
    assert.deepEqual(U.kelasProgram({ kelas: "A" }), []);
  });
  test("angkaAman", () => {
    assert.equal(U.angkaAman(5), 5);
    for (const v of [NaN, Infinity, "5", null, undefined, {}]) assert.equal(U.angkaAman(v), 0);
  });
});

// ---------------------------------------------------------------------------------------------
// umum.ts: rencanaPutusan
// ---------------------------------------------------------------------------------------------

describe("rencanaPutusan", () => {
  const dasar = {
    jenis: "bimbel",
    peran: "peserta",
    statusLama: "menunggu",
    kelasLama: null,
    statusBaru: "diterima",
    kelasMasukan: "A",
    kelasProgram: ["A", "B"],
  };
  const rencana = (lebih = {}) => {
    const h = U.rencanaPutusan({ ...dasar, ...lebih });
    assert.ok("rencana" in h, `galat tak terduga: ${JSON.stringify(h)}`);
    return h.rencana;
  };

  test("terima peserta berkelas: kunci, bangun skor, tanpa perubahan penghitung", () => {
    assert.deepEqual(rencana(), {
      kelasAkhir: "A",
      deltaPenghitung: 0,
      periksaKuota: false,
      perluKunci: true,
      hapusKeanggotaan: false,
      keluarkanDariSlot: false,
      hapusSkor: false,
      bangunSkor: true,
      cekAbsen: false,
    });
  });

  test("kelas tidak dikenal ditolak dengan pesan kontrak", () => {
    assert.deepEqual(U.rencanaPutusan({ ...dasar, kelasMasukan: "Z" }), { galat: "Kelas tidak dikenal." });
    assert.deepEqual(U.rencanaPutusan({ ...dasar, kelasMasukan: "a" }), { galat: "Kelas tidak dikenal." });
    assert.deepEqual(U.rencanaPutusan({ ...dasar, kelasMasukan: "A", kelasProgram: [] }), { galat: "Kelas tidak dikenal." });
  });

  test("kelas tidak dikirim: kelas yang ada dipertahankan selama masih dikenal, selain itu null", () => {
    assert.equal(rencana({ kelasMasukan: undefined, kelasLama: "B", statusLama: "diterima" }).kelasAkhir, "B");
    assert.equal(rencana({ kelasMasukan: undefined, kelasLama: "Z", statusLama: "diterima" }).kelasAkhir, null);
    assert.equal(rencana({ kelasMasukan: undefined, kelasLama: null }).kelasAkhir, null);
  });

  test("kelas null eksplisit mengosongkan kelas; kelas baru menggantikan kelas lama", () => {
    assert.equal(rencana({ kelasMasukan: null, kelasLama: "B", statusLama: "diterima" }).kelasAkhir, null);
    assert.equal(rencana({ kelasMasukan: "A", kelasLama: "B", statusLama: "diterima" }).kelasAkhir, "A");
  });

  test("staf: kelas selalu null dan kelas masukan diabaikan tanpa galat; tanpa skor", () => {
    for (const peran of ["tentor", "fasilitator"]) {
      for (const kelasMasukan of ["A", "Z", null, undefined]) {
        const r = rencana({ peran, kelasMasukan });
        assert.equal(r.kelasAkhir, null, `${peran} ${kelasMasukan}`);
        assert.equal(r.bangunSkor, false);
        assert.equal(r.hapusSkor, false);
        assert.equal(r.cekAbsen, false);
        assert.equal(r.keluarkanDariSlot, false, "diterima tidak dikeluarkan dari slot");
        assert.equal(r.perluKunci, true);
      }
    }
  });

  test("menolak dari menunggu atau diterima: penghitung -1, keanggotaan dan skor dihapus, tanpa kelas", () => {
    for (const statusLama of ["menunggu", "diterima"]) {
      const r = rencana({ statusLama, statusBaru: "ditolak", kelasLama: "A", kelasMasukan: "A" });
      assert.deepEqual(r, {
        kelasAkhir: null,
        deltaPenghitung: -1,
        periksaKuota: false,
        perluKunci: false,
        hapusKeanggotaan: true,
        keluarkanDariSlot: false,
        hapusSkor: true,
        bangunSkor: false,
        cekAbsen: true,
      });
    }
  });

  test("menolak staf: keluar dari slot, keanggotaan dihapus, tanpa skor", () => {
    for (const peran of ["tentor", "fasilitator"]) {
      const r = rencana({ peran, statusLama: "diterima", statusBaru: "ditolak" });
      assert.equal(r.keluarkanDariSlot, true);
      assert.equal(r.hapusKeanggotaan, true);
      assert.equal(r.hapusSkor, false);
      assert.equal(r.deltaPenghitung, -1);
    }
  });

  test("menolak yang sudah ditolak: idempoten, penghitung tidak berubah", () => {
    const r = rencana({ statusLama: "ditolak", statusBaru: "ditolak" });
    assert.equal(r.deltaPenghitung, 0);
    assert.equal(r.periksaKuota, false);
    assert.equal(r.hapusKeanggotaan, true);
  });

  test("keluar dari ditolak (ke diterima atau menunggu): penghitung +1, kuota diperiksa, kunci diambil lagi", () => {
    for (const statusBaru of ["diterima", "menunggu"]) {
      const r = rencana({ statusLama: "ditolak", statusBaru });
      assert.equal(r.deltaPenghitung, 1, statusBaru);
      assert.equal(r.periksaKuota, true, statusBaru);
      assert.equal(r.perluKunci, true, statusBaru);
      assert.equal(r.hapusKeanggotaan, false, statusBaru);
    }
  });

  test("diterima ke menunggu: peserta kehilangan skor dan kelas, staf keluar dari slot, penghitung tetap", () => {
    const p = rencana({ statusLama: "diterima", statusBaru: "menunggu", kelasLama: "A", kelasMasukan: "A" });
    assert.equal(p.kelasAkhir, null);
    assert.equal(p.hapusSkor, true);
    assert.equal(p.cekAbsen, true);
    assert.equal(p.bangunSkor, false);
    assert.equal(p.deltaPenghitung, 0);
    assert.equal(p.perluKunci, true);
    assert.equal(p.hapusKeanggotaan, false);
    const s = rencana({ peran: "tentor", statusLama: "diterima", statusBaru: "menunggu" });
    assert.equal(s.keluarkanDariSlot, true);
    assert.equal(s.hapusSkor, false);
  });

  test("menunggu ke menunggu: tanpa perubahan penghitung (idempoten)", () => {
    const r = rencana({ statusLama: "menunggu", statusBaru: "menunggu" });
    assert.equal(r.deltaPenghitung, 0);
    assert.equal(r.periksaKuota, false);
  });

  test("seminar: hanya status dan penghitung; tanpa kelas, keanggotaan, slot, atau skor", () => {
    const mati = ["perluKunci", "hapusKeanggotaan", "keluarkanDariSlot", "hapusSkor", "bangunSkor", "cekAbsen"];
    for (const [lama, baru, delta] of [
      ["menunggu", "diterima", 0],
      ["menunggu", "ditolak", -1],
      ["diterima", "ditolak", -1],
      ["ditolak", "diterima", 1],
      ["ditolak", "menunggu", 1],
      ["ditolak", "ditolak", 0],
      ["diterima", "menunggu", 0],
    ]) {
      // Kelas masukan (bahkan yang tak dikenal) diabaikan untuk seminar.
      const r = rencana({ jenis: "seminar", statusLama: lama, statusBaru: baru, kelasMasukan: "Z", kelasProgram: [] });
      for (const k of mati) assert.equal(r[k], false, `${lama}->${baru} ${k}`);
      assert.equal(r.kelasAkhir, null);
      assert.equal(r.deltaPenghitung, delta, `${lama}->${baru}`);
      assert.equal(r.periksaKuota, lama === "ditolak" && baru !== "ditolak");
    }
  });

  test("kelas masukan tak dikenal tidak menjadi galat bila status bukan diterima", () => {
    for (const statusBaru of ["menunggu", "ditolak"]) {
      const h = U.rencanaPutusan({ ...dasar, statusBaru, kelasMasukan: "Z" });
      assert.ok("rencana" in h, statusBaru);
      assert.equal(h.rencana.kelasAkhir, null);
    }
  });

  test("tabel lengkap 3x3 status x 3 peran: aturan penghitung dan penghapusan konsisten", () => {
    const status = ["menunggu", "diterima", "ditolak"];
    for (const peran of ["peserta", "tentor", "fasilitator"]) {
      for (const lama of status) {
        for (const baru of status) {
          const r = rencana({ peran, statusLama: lama, statusBaru: baru, kelasMasukan: null });
          const nama = `${peran} ${lama}->${baru}`;
          const delta = baru === "ditolak" && lama !== "ditolak" ? -1 : lama === "ditolak" && baru !== "ditolak" ? 1 : 0;
          assert.equal(r.deltaPenghitung, delta, nama);
          assert.equal(r.hapusKeanggotaan, baru === "ditolak", nama);
          assert.equal(r.perluKunci, baru !== "ditolak", nama);
          assert.equal(r.hapusKeanggotaan && r.perluKunci, false, nama);
          assert.equal(r.bangunSkor && r.hapusSkor, false, nama);
          assert.equal(r.keluarkanDariSlot, peran !== "peserta" && baru !== "diterima", nama);
          assert.equal(r.hapusSkor, peran === "peserta" && baru !== "diterima", nama);
          assert.equal(r.bangunSkor, peran === "peserta" && baru === "diterima", nama);
        }
      }
    }
  });
});

// ---------------------------------------------------------------------------------------------
// umum.ts: kolam kerja berbatas
// ---------------------------------------------------------------------------------------------

describe("jalankanBerbatas", () => {
  const tunggu = (ms) => new Promise((r) => setTimeout(r, ms));

  test("tidak pernah melebihi batas serentak, hasil berurutan seperti masukan", async () => {
    let berjalan = 0;
    let puncak = 0;
    const masukan = Array.from({ length: 40 }, (_, i) => i);
    const hasil = await U.jalankanBerbatas(masukan, 10, async (n) => {
      berjalan += 1;
      puncak = Math.max(puncak, berjalan);
      await tunggu(n % 3 === 0 ? 8 : 2);
      berjalan -= 1;
      return n * 2;
    });
    assert.ok(puncak <= 10, `puncak ${puncak}`);
    assert.ok(puncak >= 5, `kolam tidak terpakai (puncak ${puncak})`);
    assert.deepEqual(hasil.map((h) => h.nilai), masukan.map((n) => n * 2));
    assert.ok(hasil.every((h) => h.ok));
  });

  test("galat satu butir dicatat dan tidak menghentikan yang lain", async () => {
    const selesai = [];
    const hasil = await U.jalankanBerbatas([1, 2, 3, 4, 5, 6], 2, async (n) => {
      await tunggu(2);
      if (n % 2 === 0) throw new Error(`gagal ${n}`);
      selesai.push(n);
      return n;
    });
    assert.deepEqual(hasil.map((h) => h.ok), [true, false, true, false, true, false]);
    assert.equal(hasil[1].galat.message, "gagal 2");
    assert.deepEqual(selesai.sort(), [1, 3, 5]);
  });

  test("batas lebih besar dari jumlah butir, batas nol atau negatif (minimal satu), daftar kosong", async () => {
    assert.deepEqual((await U.jalankanBerbatas([1, 2], 50, async (n) => n)).map((h) => h.nilai), [1, 2]);
    let berjalan = 0;
    let puncak = 0;
    for (const batas of [0, -3, 0.4]) {
      puncak = 0;
      await U.jalankanBerbatas([1, 2, 3], batas, async () => {
        berjalan += 1;
        puncak = Math.max(puncak, berjalan);
        await tunggu(2);
        berjalan -= 1;
      });
      assert.equal(puncak, 1, `batas ${batas}`);
    }
    assert.deepEqual(await U.jalankanBerbatas([], 10, async () => 1), []);
  });

  test("kerja menerima indeks butir", async () => {
    const hasil = await U.jalankanBerbatas(["a", "b", "c"], 2, async (x, i) => `${x}${i}`);
    assert.deepEqual(hasil.map((h) => h.nilai), ["a0", "b1", "c2"]);
  });
});

// ---------------------------------------------------------------------------------------------
// umum.ts: bagiKelas
// ---------------------------------------------------------------------------------------------

describe("urutkanCalon dan bagiSeimbang", () => {
  test("urutan: waktu daftar naik, lalu uid; masukan tidak berubah", () => {
    const masukan = [
      { uid: "c", dibuatMs: 20 },
      { uid: "b", dibuatMs: 10 },
      { uid: "a", dibuatMs: 20 },
      { uid: "d", dibuatMs: 0 },
    ];
    const salinan = structuredClone(masukan);
    assert.deepEqual(U.urutkanCalon(masukan).map((c) => c.uid), ["d", "b", "a", "c"]);
    assert.deepEqual(masukan, salinan);
  });

  test("tanpa peserta berkelas: bergantian menurut urutan kelas", () => {
    const h = U.bagiSeimbang(["A", "B"], {}, ["u1", "u2", "u3", "u4", "u5"]);
    assert.deepEqual([...h], [["u1", "A"], ["u2", "B"], ["u3", "A"], ["u4", "B"], ["u5", "A"]]);
  });

  test("peserta yang sudah berkelas ikut dihitung: kelas paling sedikit lebih dulu, seri ke kelas pertama", () => {
    const h = U.bagiSeimbang(["A", "B"], { A: 3, B: 0 }, ["c1", "c2", "c3", "c4", "c5"]);
    assert.deepEqual([...h.values()], ["B", "B", "B", "A", "B"]);
    // Akhirnya A 4, B 4.
  });

  test("tiga dan empat kelas", () => {
    // C sudah punya satu: A, B, lalu seri tiga (A menang), B, lalu C, lalu seri tiga lagi (A).
    assert.deepEqual([...U.bagiSeimbang(["A", "B", "C"], { C: 1 }, ["1", "2", "3", "4", "5", "6"]).values()], ["A", "B", "A", "B", "C", "A"]);
    const empat = U.bagiSeimbang(["A", "B", "C", "D"], { A: 2, B: 2, C: 1, D: 0 }, ["1", "2", "3"]);
    assert.deepEqual([...empat.values()], ["D", "C", "D"]);
  });

  test("satu kelas: semua ke kelas itu; tanpa kelas atau tanpa calon: kosong", () => {
    assert.deepEqual([...U.bagiSeimbang(["A"], {}, ["1", "2"]).values()], ["A", "A"]);
    assert.equal(U.bagiSeimbang([], {}, ["1"]).size, 0);
    assert.equal(U.bagiSeimbang(["A", "B"], {}, []).size, 0);
  });

  test("hitungan awal negatif atau kelas tak dikenal di hitungan tidak merusak", () => {
    const h = U.bagiSeimbang(["A", "B"], { A: -5, Z: 99 }, ["1", "2"]);
    assert.deepEqual([...h.values()], ["A", "B"]);
  });

  test("deterministik: masukan sama memberi hasil sama (idempoten antar panggilan)", () => {
    const calon = Array.from({ length: 37 }, (_, i) => `u${i}`);
    assert.deepEqual([...U.bagiSeimbang(["A", "B"], { A: 2, B: 5 }, calon)], [...U.bagiSeimbang(["A", "B"], { A: 2, B: 5 }, calon)]);
  });

  test("sifat: tiap penempatan masuk ke kelas dengan hitungan terkecil (seri ke yang lebih dulu); selisih akhir terjaga", () => {
    const acakan = acak(99);
    for (let putaran = 0; putaran < 200; putaran++) {
      const jumlahKelas = 1 + Math.floor(acakan() * 4);
      const kelas = ["A", "B", "C", "D"].slice(0, jumlahKelas);
      const sudah = Object.fromEntries(kelas.map((k) => [k, Math.floor(acakan() * 20)]));
      const calon = Array.from({ length: Math.floor(acakan() * 60) }, (_, i) => `u${i}`);
      const hitung = { ...sudah };
      const awal = Math.max(...Object.values(sudah)) - Math.min(...Object.values(sudah));
      for (const [uid, k] of U.bagiSeimbang(kelas, sudah, calon)) {
        const minimum = Math.min(...kelas.map((x) => hitung[x]));
        const pertama = kelas.find((x) => hitung[x] === minimum);
        assert.equal(k, pertama, `putaran ${putaran} ${uid}`);
        hitung[k] += 1;
      }
      const akhir = Math.max(...Object.values(hitung)) - Math.min(...Object.values(hitung));
      assert.ok(akhir <= Math.max(1, awal), `selisih ${akhir} > ${Math.max(1, awal)} (putaran ${putaran})`);
    }
  });

  test("tanpa peserta berkelas dan jumlah genap atau ganjil: selisih paling banyak satu", () => {
    for (const n of [1, 2, 3, 99, 100, 101]) {
      const h = U.bagiSeimbang(["A", "B"], {}, Array.from({ length: n }, (_, i) => `u${i}`));
      const a = [...h.values()].filter((k) => k === "A").length;
      const b = n - a;
      assert.ok(Math.abs(a - b) <= 1, `n=${n}: A=${a} B=${b}`);
    }
  });
});

// ---------------------------------------------------------------------------------------------
// umum.ts: slot
// ---------------------------------------------------------------------------------------------

const slotData = (lebih = {}) => ({
  kelas: "A",
  mapel: "pk",
  tentor: [{ uid: "t1", nama: "Budi C." }],
  tentorUid: ["t1"],
  fasilitator: [{ uid: "f1", nama: "Dewi C." }],
  fasilitatorUid: ["f1"],
  ...lebih,
});

describe("anggota slot", () => {
  test("anggotaSlot mengikuti *Uid lalu larik peta, tanpa duplikat, nama dari peta", () => {
    const d = slotData({ tentor: [{ uid: "t2", nama: "Dua" }, { uid: "t1", nama: "Satu" }], tentorUid: ["t1", "t2"] });
    assert.deepEqual(U.anggotaSlot(d, "tentor"), [{ uid: "t1", nama: "Satu" }, { uid: "t2", nama: "Dua" }]);
    assert.deepEqual(U.uidDiSlot(d, "fasilitator"), ["f1"]);
  });

  test("dokumen rusak (peta dan *Uid tidak sama) terbaca sebagai gabungan dan menjadi konsisten saat ditulis ulang", () => {
    const rusak = slotData({ tentor: [{ uid: "t1", nama: "Satu" }, { uid: "t9", nama: "Sembilan" }], tentorUid: ["t1", "t5"] });
    const anggota = U.anggotaSlot(rusak, "tentor");
    assert.deepEqual(anggota.map((a) => a.uid), ["t1", "t5", "t9"]);
    assert.equal(anggota[1].nama, "t5", "nama hilang dibaca dari uid");
    const bidang = U.keluarkanDariSlot(rusak, "zzz");
    assert.deepEqual(bidang.tentorUid, bidang.tentor.map((a) => a.uid));
    assert.deepEqual(bidang.fasilitatorUid, bidang.fasilitator.map((a) => a.uid));
  });

  test("bidang tak ada atau bukan larik dibaca kosong; unsur aneh dibuang", () => {
    assert.deepEqual(U.anggotaSlot({}, "tentor"), []);
    assert.deepEqual(U.anggotaSlot({ tentor: "x", tentorUid: 5 }, "tentor"), []);
    assert.deepEqual(U.anggotaSlot({ tentor: [null, 1, {}, { uid: "" }, { uid: 3 }, { uid: "ok" }], tentorUid: [null, "", 7] }, "tentor"), [{ uid: "ok", nama: "ok" }]);
  });

  test("adaDiSlot: tentor atau fasilitator", () => {
    const d = slotData();
    assert.equal(U.adaDiSlot(d, "t1"), true);
    assert.equal(U.adaDiSlot(d, "f1"), true);
    assert.equal(U.adaDiSlot(d, "x"), false);
  });

  test("keluarkanDariSlot mengeluarkan dari kedua peran, urutan lain tetap, larik *Uid konsisten", () => {
    const d = slotData({
      tentor: [{ uid: "t1", nama: "A" }, { uid: "t2", nama: "B" }, { uid: "t3", nama: "C" }],
      tentorUid: ["t1", "t2", "t3"],
    });
    const h = U.keluarkanDariSlot(d, "t2");
    assert.deepEqual(h.tentorUid, ["t1", "t3"]);
    assert.deepEqual(h.tentor, [{ uid: "t1", nama: "A" }, { uid: "t3", nama: "C" }]);
    assert.deepEqual(h.fasilitatorUid, ["f1"]);
    const f = U.keluarkanDariSlot(d, "f1");
    assert.deepEqual(f.fasilitator, []);
    assert.deepEqual(f.fasilitatorUid, []);
    // Uid yang tidak ada: tidak ada yang berubah.
    assert.deepEqual(U.keluarkanDariSlot(d, "tidak-ada").tentorUid, ["t1", "t2", "t3"]);
  });

  test("gantiNamaSlot: nama satu orang di kedua peran; urutan, uid, dan orang lain tetap; null bila tidak ada yang berubah (A-219)", () => {
    const d = slotData({
      tentor: [{ uid: "t1", nama: "Budi C." }, { uid: "t2", nama: "Rangga Saputra" }],
      tentorUid: ["t1", "t2"],
      fasilitator: [{ uid: "t2", nama: "Rangga S." }, { uid: "f1", nama: "Dewi C." }],
      fasilitatorUid: ["t2", "f1"],
    });
    assert.deepEqual(U.gantiNamaSlot(d, "t2", "Rangga S."), {
      tentor: [{ uid: "t1", nama: "Budi C." }, { uid: "t2", nama: "Rangga S." }],
      tentorUid: ["t1", "t2"],
      fasilitator: [{ uid: "t2", nama: "Rangga S." }, { uid: "f1", nama: "Dewi C." }],
      fasilitatorUid: ["t2", "f1"],
    });
    assert.equal(d.tentor[1].nama, "Rangga Saputra", "masukan tidak diubah");
    assert.equal(U.gantiNamaSlot(d, "t1", "Budi C."), null, "namanya sudah sama");
    assert.equal(U.gantiNamaSlot(d, "tidak-ada", "Siapa"), null, "tidak ada di slot ini");
  });

  test("bidangSlot: larik *Uid persis sama dengan uid larik peta; lolos periksaBentukDokumen('slot')", () => {
    const b = U.bidangSlot([{ uid: "t1", nama: "Budi" }, { uid: "t2", nama: "Sari" }], [{ uid: "f1", nama: "Dewi" }]);
    assert.deepEqual(b.tentorUid, ["t1", "t2"]);
    assert.deepEqual(b.fasilitatorUid, ["f1"]);
    assert.deepEqual(S.periksaBentukDokumen("slot", { kelas: "A", mapel: "pk", ...b, diperbarui: 0 }, "A_pk"), []);
    const kosong = U.bidangSlot([], []);
    assert.deepEqual(S.periksaBentukDokumen("slot", { kelas: "A", mapel: "pk", ...kosong, diperbarui: 0 }, "A_pk"), []);
    // Hasil pengeluaran juga sah.
    const k = U.keluarkanDariSlot(slotData(), "t1");
    assert.deepEqual(S.periksaBentukDokumen("slot", { kelas: "A", mapel: "pk", ...k, diperbarui: 0 }, "A_pk"), []);
  });

  test("bidangSlot menyalin unsur (tidak berbagi objek dengan masukan)", () => {
    const masuk = [{ uid: "t1", nama: "Budi", tambahan: "x" }];
    const b = U.bidangSlot(masuk, []);
    assert.deepEqual(b.tentor, [{ uid: "t1", nama: "Budi" }]);
    assert.notEqual(b.tentor[0], masuk[0]);
  });
});

describe("mapelStaf dan mapelSlot", () => {
  const berkas = (id, data) => ({ id, data });
  test("himpunan mapel dari semua slot yang memuat uid, terurut abjad dan tanpa duplikat", () => {
    const slot = [
      berkas("A_pu", slotData({ mapel: "pu", tentor: [{ uid: "t1", nama: "x" }], tentorUid: ["t1"], fasilitator: [], fasilitatorUid: [] })),
      berkas("A_pk", slotData({ mapel: "pk" })),
      berkas("B_pk", slotData({ kelas: "B", mapel: "pk", tentor: [{ uid: "t2", nama: "y" }], tentorUid: ["t2"] })),
      berkas("B_pu", slotData({ kelas: "B", mapel: "pu", tentor: [], tentorUid: [], fasilitator: [{ uid: "f1", nama: "z" }], fasilitatorUid: ["f1"] })),
    ];
    assert.deepEqual(U.mapelStaf(slot, "t1"), ["pk", "pu"]);
    assert.deepEqual(U.mapelStaf(slot, "t2"), ["pk"]);
    assert.deepEqual(U.mapelStaf(slot, "f1"), ["pk", "pu"]);
    assert.deepEqual(U.mapelStaf(slot, "tidak-ada"), []);
    assert.deepEqual(U.mapelStaf([], "t1"), []);
  });

  test("hasil tidak bergantung urutan slot", () => {
    const slot = [berkas("A_pu", slotData({ mapel: "pu" })), berkas("A_pk", slotData({ mapel: "pk" })), berkas("A_lbi", slotData({ mapel: "lbi" }))];
    const maju = U.mapelStaf(slot, "t1");
    const mundur = U.mapelStaf([...slot].reverse(), "t1");
    assert.deepEqual(maju, mundur);
    assert.deepEqual(maju, ["lbi", "pk", "pu"]);
  });

  test("kolom mapel hilang: dibaca dari id slot; tidak terbaca: dilewati", () => {
    const d = slotData();
    delete d.mapel;
    assert.equal(U.mapelSlot(berkas("A_pk", d)), "pk");
    assert.equal(U.mapelSlot(berkas("rusak", d)), "");
    assert.deepEqual(U.mapelStaf([berkas("rusak", d)], "t1"), []);
    assert.deepEqual(U.mapelStaf([berkas("A_pk", d)], "t1"), ["pk"]);
  });
});

describe("namaDiSlot dan samaLarik", () => {
  const pend = (nama, tampilTim) => ({ data: { nama, setuju: { tampilTim } } });
  test("nama lengkap bila setuju tampil di tim, selain itu nama singkat", () => {
    assert.equal(U.namaDiSlot(pend("Budi Santoso", true), "x"), "Budi Santoso");
    assert.equal(U.namaDiSlot(pend("Budi Santoso", false), "x"), "Budi S.");
    assert.equal(U.namaDiSlot(pend("Muhammad Rizky Pratama", false), "x"), "Muhammad R.");
    assert.equal(U.namaDiSlot(pend("Budi", false), "x"), "Budi");
  });
  test("persetujuan hilang atau bukan true dianggap tidak setuju", () => {
    assert.equal(U.namaDiSlot({ data: { nama: "Budi Santoso" } }, "x"), "Budi S.");
    assert.equal(U.namaDiSlot(pend("Budi Santoso", "true"), "x"), "Budi S.");
    assert.equal(U.namaDiSlot(undefined, "uid-1"), "uid-1");
  });
  test("samaLarik membandingkan isi dan urutan", () => {
    assert.equal(U.samaLarik(["a", "b"], ["a", "b"]), true);
    assert.equal(U.samaLarik(["b", "a"], ["a", "b"]), false);
    assert.equal(U.samaLarik([], []), true);
    assert.equal(U.samaLarik(undefined, []), false);
    assert.equal(U.samaLarik("ab", ["a", "b"]), false);
  });
});

describe("peringatanPenempatan", () => {
  const berkas = (id, data) => ({ id, data });
  const nama = new Map([["t1", "Budi"], ["t2", "Sari"], ["f1", "Dewi"], ["f2", "Joko"]]);
  const slot = (kelas, mapel, tentor, fasilitator) =>
    berkas(`${kelas}_${mapel}`, { kelas, mapel, ...U.bidangSlot(tentor.map((u) => ({ uid: u, nama: u })), fasilitator.map((u) => ({ uid: u, nama: u }))) });

  test("tanpa peringatan bila semua slot punya tentor dan tidak ada yang berlebih", () => {
    const akhir = [slot("A", "pu", ["t1"], ["f1"]), slot("B", "pu", ["t2"], ["f1"])];
    const masukan = [{ slotId: "A_pu", tentor: ["t1"], fasilitator: ["f1"] }, { slotId: "B_pu", tentor: ["t2"], fasilitator: ["f1"] }];
    assert.deepEqual(U.peringatanPenempatan({ masukan, slotAkhir: akhir, nama }), []);
  });

  test("slot dalam permintaan tanpa tentor", () => {
    const akhir = [slot("A", "pu", [], ["f1"]), slot("B", "pu", [], [])];
    const masukan = [{ slotId: "A_pu", tentor: [], fasilitator: ["f1"] }, { slotId: "B_pu", tentor: [], fasilitator: [] }];
    assert.deepEqual(U.peringatanPenempatan({ masukan, slotAkhir: akhir, nama }), ["Slot A_pu belum punya tentor.", "Slot B_pu belum punya tentor."]);
  });

  test("slot tanpa tentor yang tidak ada di permintaan tidak dilaporkan", () => {
    const akhir = [slot("A", "pu", ["t1"], []), slot("B", "pu", [], [])];
    const masukan = [{ slotId: "A_pu", tentor: ["t1"], fasilitator: [] }];
    assert.deepEqual(U.peringatanPenempatan({ masukan, slotAkhir: akhir, nama }), []);
  });

  test("tentor di lebih dari satu slot: dihitung dari seluruh slot hasil akhir, termasuk yang tidak ada di permintaan", () => {
    const akhir = [slot("A", "pk", ["t1"], []), slot("B", "pk", ["t1"], []), slot("A", "pu", ["t2"], [])];
    const masukan = [{ slotId: "A_pk", tentor: ["t1"], fasilitator: [] }];
    assert.deepEqual(U.peringatanPenempatan({ masukan, slotAkhir: akhir, nama }), ["Budi ditempatkan di 2 slot (A_pk, B_pk)."]);
  });

  test("fasilitator memegang lebih dari satu MAPEL; dua kelas satu mapel wajar", () => {
    const wajar = [slot("A", "pu", ["t1"], ["f1"]), slot("B", "pu", ["t2"], ["f1"])];
    const masukanWajar = [{ slotId: "A_pu", tentor: ["t1"], fasilitator: ["f1"] }, { slotId: "B_pu", tentor: ["t2"], fasilitator: ["f1"] }];
    assert.deepEqual(U.peringatanPenempatan({ masukan: masukanWajar, slotAkhir: wajar, nama }), []);

    const dua = [slot("A", "pu", ["t1"], ["f1"]), slot("A", "pk", ["t2"], ["f1"])];
    const masukanDua = [{ slotId: "A_pu", tentor: ["t1"], fasilitator: ["f1"] }, { slotId: "A_pk", tentor: ["t2"], fasilitator: ["f1"] }];
    assert.deepEqual(U.peringatanPenempatan({ masukan: masukanDua, slotAkhir: dua, nama }), [
      "Dewi memegang 2 mapel (pu, pk); biasanya satu fasilitator untuk satu mapel.",
    ]);
  });

  test("urutan: slot tanpa tentor, lalu tentor berlebih, lalu fasilitator berlebih; satu orang dilaporkan sekali", () => {
    const akhir = [slot("A", "pu", [], ["f1"]), slot("A", "pk", ["t1"], ["f1"]), slot("B", "pk", ["t1"], ["f2"])];
    const masukan = [
      { slotId: "A_pu", tentor: [], fasilitator: ["f1"] },
      { slotId: "A_pk", tentor: ["t1"], fasilitator: ["f1"] },
      { slotId: "B_pk", tentor: ["t1"], fasilitator: ["f2"] },
    ];
    assert.deepEqual(U.peringatanPenempatan({ masukan, slotAkhir: akhir, nama }), [
      "Slot A_pu belum punya tentor.",
      "Budi ditempatkan di 2 slot (A_pk, B_pk).",
      "Dewi memegang 2 mapel (pu, pk); biasanya satu fasilitator untuk satu mapel.",
    ]);
  });

  test("uid tanpa nama di peta disebut dengan uid-nya", () => {
    const akhir = [slot("A", "pk", ["x9"], []), slot("B", "pk", ["x9"], [])];
    const masukan = [{ slotId: "A_pk", tentor: ["x9"], fasilitator: [] }];
    assert.deepEqual(U.peringatanPenempatan({ masukan, slotAkhir: akhir, nama: new Map() }), ["x9 ditempatkan di 2 slot (A_pk, B_pk)."]);
  });

  test("permintaan tanpa orang sama sekali menghasilkan hanya peringatan slot kosong", () => {
    assert.deepEqual(U.peringatanPenempatan({ masukan: [], slotAkhir: [], nama }), []);
  });
});

// ---------------------------------------------------------------------------------------------
// umum.ts: pembantu kecil
// ---------------------------------------------------------------------------------------------

describe("bebasDuplikatBila", () => {
  const tolak = (e) => {
    assert.ok(e instanceof HttpsError);
    assert.equal(e.code, "invalid-argument");
    assert.equal(e.message, "Daftar memuat duplikat.");
    return true;
  };
  test("duplikat pada kunci ditolak dengan pesan kontrak", () => {
    assert.throws(() => U.bebasDuplikatBila([{ uid: "a" }, { uid: "b" }, { uid: "a" }], "uid"), tolak);
    assert.throws(() => U.bebasDuplikatBila(["a", "b", "a"]), tolak);
  });
  test("daftar unik lolos", () => {
    assert.doesNotThrow(() => U.bebasDuplikatBila([{ uid: "a" }, { uid: "b" }], "uid"));
    assert.doesNotThrow(() => U.bebasDuplikatBila(["a", "b"]));
    assert.doesNotThrow(() => U.bebasDuplikatBila([], "uid"));
  });
  test("daftar yang bentuknya salah dibiarkan (pemeriksa bentuk yang melaporkannya)", () => {
    for (const v of [undefined, null, "a", 5, {}, [{ x: 1 }, { x: 1 }], [1, 1], [null, null]]) {
      assert.doesNotThrow(() => U.bebasDuplikatBila(v, "uid"), JSON.stringify(v));
    }
    assert.doesNotThrow(() => U.bebasDuplikatBila([{ uid: 1 }, { uid: 1 }], "uid"));
    assert.doesNotThrow(() => U.bebasDuplikatBila(["a", 1, "a"]));
  });
});

// Transaksi yang ditutup backend saat berebut kunci (emulator membalas INVALID_ARGUMENT "Transaction is invalid or closed"; SDK
// tidak mengulangnya) dilaporkan sama dengan transaksi yang dibatalkan, bukan sebagai galat tak terduga.
describe("transaksiTertutup dan petakanTransaksiTertutup", () => {
  const tertutup = { code: 3, message: "3 INVALID_ARGUMENT: Transaction is invalid or closed." };

  test("PESAN_SIBUK sama dengan pesan transaksi yang dibatalkan", () => {
    assert.equal(U.PESAN_SIBUK, "Server sedang sibuk. Coba lagi.");
  });

  test("hanya INVALID_ARGUMENT dengan pesan transaksi tertutup yang dikenali", () => {
    assert.equal(U.transaksiTertutup(tertutup), true);
    assert.equal(U.transaksiTertutup({ code: "invalid-argument", message: "transaction is invalid or closed" }), true);
    assert.equal(U.transaksiTertutup(Object.assign(new Error("3 INVALID_ARGUMENT: Transaction is invalid or closed."), { code: 3 })), true);
    for (const lain of [
      { code: 3, message: "3 INVALID_ARGUMENT: Nilai tidak sah." },
      { code: 10, message: "10 ABORTED: Transaction is invalid or closed." },
      { code: 14, message: "Transaction is invalid or closed" },
      { code: 3 },
      { message: "Transaction is invalid or closed" },
      {},
      new Error("Transaction is invalid or closed"),
      "Transaction is invalid or closed",
      null,
      undefined,
      42,
    ]) {
      assert.equal(U.transaksiTertutup(lain), false, JSON.stringify(lain) ?? String(lain));
    }
  });

  test("transaksi tertutup menjadi aborted dengan pesan sibuk; hasil dan galat lain diteruskan apa adanya", async () => {
    await assert.rejects(
      () => U.petakanTransaksiTertutup(() => Promise.reject(tertutup)),
      (e) => e instanceof HttpsError && e.code === "aborted" && e.message === "Server sedang sibuk. Coba lagi.",
    );
    assert.equal(await U.petakanTransaksiTertutup(async () => 42), 42);
    const asli = new HttpsError("failed-precondition", "Program sedang dihapus.");
    await assert.rejects(() => U.petakanTransaksiTertutup(() => Promise.reject(asli)), (e) => e === asli);
    const lain = Object.assign(new Error("lain"), { code: 5 });
    await assert.rejects(() => U.petakanTransaksiTertutup(() => Promise.reject(lain)), (e) => e === lain);
  });
});

describe("potongTeks dan unik", () => {
  test("potongTeks: pendek dibiarkan, panjang dipotong ke batas dengan elipsis", () => {
    assert.equal(U.potongTeks("abc"), "abc");
    assert.equal(U.potongTeks("x".repeat(500)).length, 500);
    const panjang = U.potongTeks("x".repeat(900));
    assert.equal(panjang.length, 500);
    assert.ok(panjang.endsWith("…"));
    assert.equal(U.potongTeks("abcdef", 4), "abc…");
  });
  test("unik: urutan kemunculan pertama", () => {
    assert.deepEqual(U.unik(["b", "a", "b", "c", "a"]), ["b", "a", "c"]);
    assert.deepEqual(U.unik([]), []);
  });
});

// ---------------------------------------------------------------------------------------------
// Penjaga kerangka (A-54): setiap pengendali admin memeriksa masuk, admin, dan bentuk masukan
// ---------------------------------------------------------------------------------------------

describe("pengendali admin seleksi memenuhi kerangka A-54", () => {
  const baca = (nama) => readFileSync(new URL(`../../src/bimbel/pendaftar/${nama}.ts`, import.meta.url), "utf8");
  for (const nama of ["putuskan", "bagiKelas", "aturSlot"]) {
    test(`${nama}: wajibMasuk, wajibAdmin, lalu periksaMasukan`, () => {
      const src = baca(nama).replace(/\/\*[\s\S]*?\*\//g, "").replace(/^\s*\/\/.*$/gm, "");
      const iMasuk = src.indexOf("wajibMasuk(req)");
      const iAdmin = src.indexOf("await wajibAdmin(");
      const iPeriksa = src.indexOf("periksaMasukan(CALLABLE.kelolaPendaftar");
      assert.ok(iMasuk >= 0 && iAdmin > iMasuk && iPeriksa > iAdmin, `${nama}: urutan wajibMasuk, wajibAdmin, periksaMasukan`);
      assert.match(src, /new HttpsError\("invalid-argument", galat\[0\]\)/, `${nama}: galat pertama menjadi invalid-argument`);
    });

    test(`${nama}: tidak membaca jam dari payload dan tidak memakai klien Web SDK`, () => {
      const src = baca(nama);
      assert.doesNotMatch(src, /req\.data\??\.(sekarang|waktuMs|sekarangMs)/);
      assert.doesNotMatch(src, /from "firebase\/firestore"/);
    });

    test(`${nama}: transaksi yang ditutup saat berebut dokumen dijawab "Server sedang sibuk", bukan galat tak terduga (A-212)`, () => {
      assert.match(baca(nama), /petakanTransaksiTertutup\(\(\) => db\.runTransaction\(/);
    });
  }
});
