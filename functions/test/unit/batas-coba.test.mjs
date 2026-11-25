// Tes unit batas percobaan kode 6 digit (kontrak bagian 3 dan 4.13). Tanpa emulator; jam disuntik.
import assert from "node:assert/strict";
import { describe, test } from "node:test";

const B = await import("../../lib/bimbel/batasCoba.js");
const S = await import("../../lib/bimbel/skema.js");

const T0 = 1_800_000_000_000;
const LIMA_MENIT = 5 * 60_000;

/** Jalankan n kode salah berturut-turut pada waktu tetap. */
function salah(keadaan, n, bukaKe = 1, ms = T0) {
  let k = keadaan;
  for (let i = 0; i < n; i++) k = B.catatKodeSalah(k, bukaKe, ms);
  return k;
}

describe("konstanta kontrak", () => {
  test("angka batas sesuai kontrak (diambil dari skema)", () => {
    assert.equal(S.BATAS.kodeGagalBeruntunKunci, 5);
    assert.equal(S.BATAS.kodeKunciMenit, 5);
    assert.equal(S.BATAS.kodeJumlahKunciMenetap, 3);
    assert.equal(S.BATAS.kodeTebakanMaks, 15);
  });
});

describe("keadaanNol", () => {
  test("semua nol untuk bukaKe itu", () => {
    assert.deepEqual(B.keadaanNol(4), { bukaKe: 4, gagalBeruntun: 0, totalTebakan: 0, jumlahKunci: 0, sampaiMs: null });
  });
});

describe("putuskan", () => {
  test("tanpa keadaan: izin dengan keadaan nol", () => {
    for (const k of [null, undefined]) {
      const h = B.putuskan(k, 3, T0);
      assert.equal(h.izin, true);
      assert.equal(h.alasan, undefined);
      assert.equal(h.sisaDetik, undefined);
      assert.deepEqual(h.keadaan, B.keadaanNol(3));
    }
  });

  test("keadaan bersih sebagian: izin dan keadaan dikembalikan apa adanya", () => {
    const k = { bukaKe: 2, gagalBeruntun: 4, totalTebakan: 4, jumlahKunci: 0, sampaiMs: null };
    const h = B.putuskan(k, 2, T0);
    assert.equal(h.izin, true);
    assert.deepEqual(h.keadaan, k);
  });

  test("reset implisit nol bila bukaKe berbeda (lebih kecil maupun lebih besar)", () => {
    const k = { bukaKe: 1, gagalBeruntun: 4, totalTebakan: 15, jumlahKunci: 3, sampaiMs: T0 + 10_000 };
    for (const bukaKe of [2, 7, 0]) {
      const h = B.putuskan(k, bukaKe, T0);
      assert.equal(h.izin, true);
      assert.deepEqual(h.keadaan, B.keadaanNol(bukaKe));
    }
    assert.equal(B.putuskan(k, 1, T0).izin, false);
  });

  test("terkunci bila sampaiMs di masa depan, sisaDetik dibulatkan ke atas", () => {
    const k = { bukaKe: 1, gagalBeruntun: 0, totalTebakan: 5, jumlahKunci: 1, sampaiMs: T0 + 90_001 };
    const h = B.putuskan(k, 1, T0);
    assert.equal(h.izin, false);
    assert.equal(h.alasan, "terkunci");
    assert.equal(h.sisaDetik, 91);
    assert.deepEqual(h.keadaan, k);
    assert.equal(B.putuskan({ ...k, sampaiMs: T0 + 1 }, 1, T0).sisaDetik, 1);
    assert.equal(B.putuskan({ ...k, sampaiMs: T0 + 1000 }, 1, T0).sisaDetik, 1);
    assert.equal(B.putuskan({ ...k, sampaiMs: T0 + LIMA_MENIT }, 1, T0).sisaDetik, 300);
  });

  test("tepat pada sampaiMs sudah izin (batas eksklusif)", () => {
    const k = { bukaKe: 1, gagalBeruntun: 0, totalTebakan: 5, jumlahKunci: 1, sampaiMs: T0 + 1000 };
    assert.equal(B.putuskan(k, 1, T0 + 999).izin, false);
    assert.equal(B.putuskan(k, 1, T0 + 1000).izin, true);
    assert.equal(B.putuskan(k, 1, T0 + 1001).izin, true);
  });

  test("terlaluBanyak bila totalTebakan >= 15, walau tidak terkunci", () => {
    const dasar = { bukaKe: 1, gagalBeruntun: 0, jumlahKunci: 2, sampaiMs: null };
    assert.equal(B.putuskan({ ...dasar, totalTebakan: 14 }, 1, T0).izin, true);
    for (const n of [15, 16, 100]) {
      const h = B.putuskan({ ...dasar, totalTebakan: n }, 1, T0);
      assert.equal(h.izin, false);
      assert.equal(h.alasan, "terlaluBanyak");
      assert.equal(h.sisaDetik, undefined);
    }
  });

  test("terlaluBanyak bila jumlahKunci >= 3 (menetap, walau sampaiMs lewat)", () => {
    const dasar = { bukaKe: 1, gagalBeruntun: 0, totalTebakan: 10, sampaiMs: T0 - 1_000_000 };
    assert.equal(B.putuskan({ ...dasar, jumlahKunci: 2 }, 1, T0).izin, true);
    for (const n of [3, 4]) {
      const h = B.putuskan({ ...dasar, jumlahKunci: n }, 1, T0 + 60 * 60_000);
      assert.equal(h.izin, false);
      assert.equal(h.alasan, "terlaluBanyak");
    }
  });

  test("terlaluBanyak didahulukan daripada terkunci", () => {
    const k = { bukaKe: 1, gagalBeruntun: 0, totalTebakan: 15, jumlahKunci: 3, sampaiMs: T0 + LIMA_MENIT };
    const h = B.putuskan(k, 1, T0);
    assert.equal(h.alasan, "terlaluBanyak");
    assert.equal(h.sisaDetik, undefined);
  });

  test("tidak mengubah masukan", () => {
    const k = Object.freeze({ bukaKe: 1, gagalBeruntun: 1, totalTebakan: 1, jumlahKunci: 0, sampaiMs: null });
    const h = B.putuskan(k, 1, T0);
    assert.notEqual(h.keadaan, k);
    assert.deepEqual(h.keadaan, k);
  });

  test("keadaan rusak dianggap nol, tidak melempar", () => {
    const rusak = { bukaKe: 1, gagalBeruntun: -3, totalTebakan: NaN, jumlahKunci: "9", sampaiMs: NaN };
    const h = B.putuskan(rusak, 1, T0);
    assert.equal(h.izin, true);
    assert.deepEqual(h.keadaan, B.keadaanNol(1));
  });
});

describe("catatKodeSalah", () => {
  test("kegagalan 1 sampai 4: hanya penghitung naik, belum terkunci", () => {
    let k = B.keadaanNol(1);
    for (let i = 1; i <= 4; i++) {
      k = B.catatKodeSalah(k, 1, T0);
      assert.deepEqual(k, { bukaKe: 1, gagalBeruntun: i, totalTebakan: i, jumlahKunci: 0, sampaiMs: null });
      assert.equal(B.putuskan(k, 1, T0).izin, true);
    }
  });

  test("kegagalan ke-5 mengunci 5 menit: gagalBeruntun nol, jumlahKunci 1, totalTebakan 5", () => {
    const k = salah(null, 5);
    assert.deepEqual(k, { bukaKe: 1, gagalBeruntun: 0, totalTebakan: 5, jumlahKunci: 1, sampaiMs: T0 + LIMA_MENIT });
    const h = B.putuskan(k, 1, T0);
    assert.equal(h.alasan, "terkunci");
    assert.equal(h.sisaDetik, 300);
  });

  test("setelah kunci habis: boleh lagi, kunci kedua pada lima kegagalan berikutnya", () => {
    let k = salah(null, 5);
    const sesudah = T0 + LIMA_MENIT;
    assert.equal(B.putuskan(k, 1, sesudah - 1).izin, false);
    assert.equal(B.putuskan(k, 1, sesudah).izin, true);
    k = salah(k, 4, 1, sesudah);
    assert.equal(k.jumlahKunci, 1);
    assert.equal(k.gagalBeruntun, 4);
    k = B.catatKodeSalah(k, 1, sesudah + 10);
    assert.deepEqual(k, { bukaKe: 1, gagalBeruntun: 0, totalTebakan: 10, jumlahKunci: 2, sampaiMs: sesudah + 10 + LIMA_MENIT });
    const h = B.putuskan(k, 1, sesudah + 10);
    assert.equal(h.alasan, "terkunci");
    assert.equal(h.sisaDetik, 300);
  });

  test("kunci ketiga menetap (terlaluBanyak) dan tidak lepas oleh waktu", () => {
    let k = salah(null, 5);
    let ms = T0 + LIMA_MENIT;
    k = salah(k, 5, 1, ms);
    assert.equal(k.jumlahKunci, 2);
    ms += LIMA_MENIT;
    k = salah(k, 5, 1, ms);
    assert.equal(k.jumlahKunci, 3);
    assert.equal(k.totalTebakan, 15);
    assert.equal(k.sampaiMs, ms + LIMA_MENIT);
    for (const t of [ms, ms + LIMA_MENIT - 1, ms + LIMA_MENIT, ms + 24 * 60 * 60_000]) {
      const h = B.putuskan(k, 1, t);
      assert.equal(h.izin, false);
      assert.equal(h.alasan, "terlaluBanyak");
    }
  });

  test("tebakan ke-15 tanpa kunci aktif: izin sampai tebakan ke-14, ditolak setelah ke-15", () => {
    // gagalBeruntun disengaja dijaga di bawah 5 dengan keadaan awal buatan
    let k = { bukaKe: 1, gagalBeruntun: 0, totalTebakan: 13, jumlahKunci: 1, sampaiMs: null };
    k = B.catatKodeSalah(k, 1, T0);
    assert.equal(k.totalTebakan, 14);
    assert.equal(B.putuskan(k, 1, T0).izin, true);
    k = B.catatKodeSalah(k, 1, T0);
    assert.equal(k.totalTebakan, 15);
    const h = B.putuskan(k, 1, T0 + 60 * 60_000);
    assert.equal(h.izin, false);
    assert.equal(h.alasan, "terlaluBanyak");
  });

  test("rangkaian lengkap tanpa kunci ketiga: tebakan ke-15 jatuh tepat di batas", () => {
    // 5 gagal (kunci 1) + 5 gagal (kunci 2) + 5 gagal (kunci 3) = 15 tebakan; kunci ketiga dan batas 15 bersamaan.
    let k = null;
    let ms = T0;
    const alasan = [];
    // Batas langkah: bila kunci tidak pernah habis (mis. operator batas berubah dan sisaDetik tetap 0), tes GAGAL dengan
    // pesan jelas, bukan menggantung CI dalam putaran tanpa akhir. Jalan yang sah: 15 tebakan + 2 lompatan kunci = 17 langkah.
    let langkah = 0;
    for (let i = 1; i <= 15; i++) {
      assert.ok(++langkah <= 40, `loop tak berhenti setelah ${langkah} langkah: kunci sementara tidak pernah habis (i=${i}, ms=${ms - T0})`);
      const h = B.putuskan(k, 1, ms);
      if (!h.izin) {
        // lompat melewati kunci sementara
        assert.equal(h.alasan, "terkunci");
        assert.ok(h.sisaDetik >= 1, `sisaDetik harus positif agar lompatan maju (dapat ${h.sisaDetik})`);
        ms += h.sisaDetik * 1000;
        i--;
        continue;
      }
      k = B.catatKodeSalah(k, 1, ms);
      alasan.push(B.putuskan(k, 1, ms).alasan ?? "izin");
    }
    assert.deepEqual(alasan, [
      "izin", "izin", "izin", "izin", "terkunci",
      "izin", "izin", "izin", "izin", "terkunci",
      "izin", "izin", "izin", "izin", "terlaluBanyak",
    ]);
  });

  test("bukaKe baru: penghitung dimulai dari nol (reset implisit)", () => {
    const lama = salah(null, 5, 1);
    assert.equal(lama.jumlahKunci, 1);
    const baru = B.catatKodeSalah(lama, 2, T0 + 1000);
    assert.deepEqual(baru, { bukaKe: 2, gagalBeruntun: 1, totalTebakan: 1, jumlahKunci: 0, sampaiMs: null });
    assert.equal(B.putuskan(lama, 2, T0).izin, true);
  });

  test("reset dengan bukaKe baru melepas kunci ketiga dan terlaluBanyak", () => {
    const k = { bukaKe: 1, gagalBeruntun: 0, totalTebakan: 15, jumlahKunci: 3, sampaiMs: null };
    assert.equal(B.putuskan(k, 1, T0).izin, false);
    assert.equal(B.putuskan(k, 2, T0).izin, true);
  });

  test("tidak mengubah masukan; null diterima", () => {
    const k = Object.freeze({ bukaKe: 1, gagalBeruntun: 1, totalTebakan: 1, jumlahKunci: 0, sampaiMs: null });
    const baru = B.catatKodeSalah(k, 1, T0);
    assert.equal(k.gagalBeruntun, 1);
    assert.equal(baru.gagalBeruntun, 2);
    assert.deepEqual(B.catatKodeSalah(null, 5, T0), { bukaKe: 5, gagalBeruntun: 1, totalTebakan: 1, jumlahKunci: 0, sampaiMs: null });
    assert.deepEqual(B.catatKodeSalah(undefined, 5, T0), B.catatKodeSalah(null, 5, T0));
  });
});

describe("catatBerhasil", () => {
  test("semua penghitung nol untuk bukaKe itu", () => {
    const k = { bukaKe: 3, gagalBeruntun: 4, totalTebakan: 9, jumlahKunci: 1, sampaiMs: T0 };
    assert.deepEqual(B.catatBerhasil(k), B.keadaanNol(3));
  });

  test("setelah berhasil, kegagalan berikutnya mulai dari satu", () => {
    const k = B.catatBerhasil(salah(null, 4));
    assert.deepEqual(B.catatKodeSalah(k, 1, T0), { bukaKe: 1, gagalBeruntun: 1, totalTebakan: 1, jumlahKunci: 0, sampaiMs: null });
  });
});

describe("simulasi berurutan", () => {
  test("invarian: totalTebakan = jumlah salah, jumlahKunci = floor(salah/5) selama bukaKe tetap dan tanpa berhasil", () => {
    for (let n = 0; n <= 15; n++) {
      const k = salah(B.keadaanNol(1), n);
      assert.equal(k.totalTebakan, n);
      assert.equal(k.jumlahKunci, Math.floor(n / 5));
      assert.equal(k.gagalBeruntun, n % 5);
    }
  });
});
