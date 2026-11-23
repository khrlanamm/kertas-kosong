// Tes murni keputusan retensi (kontrak bagian 3, 8.9, 12; amandemen A-08, A-77). Tanpa emulator dan tanpa Firebase; jam disuntik.
import assert from "node:assert/strict";
import { describe, test } from "node:test";

import { KOLOM_RETENSI, tambahMsBulan, tentukanTindakanRetensi } from "../../lib/bimbel/retensi/jadwalRetensi.js";
import { RETENSI } from "../../lib/bimbel/skema.js";

const utc = (iso) => Date.parse(iso);
const iso = (ms) => new Date(ms).toISOString();

/** Bentuk Timestamp tanpa Firebase. */
const ts = (ms) => ({ toMillis: () => ms });

const BERAKHIR = utc("2027-04-26T00:00:00.000Z");
const BATAS_REKAMAN = utc("2028-04-26T00:00:00.000Z"); // berakhir + 12 bulan
const BATAS_DATA = utc("2029-04-26T00:00:00.000Z"); // berakhir + 24 bulan

const program = (lebih = {}) => ({ jenis: "bimbel", uji: false, status: "selesai", berakhir: ts(BERAKHIR), ...lebih });
const tindakan = (lebih, sekarangMs) => tentukanTindakanRetensi({ program: program(lebih), sekarangMs });

const HANYA_REKAMAN = { turunkanRekaman: true, hapusDataPeserta: false };
const HANYA_DATA = { turunkanRekaman: false, hapusDataPeserta: true };
const KEDUANYA = { turunkanRekaman: true, hapusDataPeserta: true };

/** Tidak ada tindakan: kedua penanda false dan ada `alasan`. */
function harapTidakAda(hasil, alasan) {
  assert.equal(hasil.turunkanRekaman, false);
  assert.equal(hasil.hapusDataPeserta, false);
  assert.equal(typeof hasil.alasan, "string");
  if (alasan !== undefined) assert.equal(hasil.alasan, alasan);
}

describe("konstanta", () => {
  test("literal tes sesuai RETENSI (12 dan 24 bulan)", () => {
    assert.equal(RETENSI.rekamanBulan, 12);
    assert.equal(RETENSI.dataPesertaBulan, 24);
    assert.equal(tambahMsBulan(BERAKHIR, RETENSI.rekamanBulan), BATAS_REKAMAN);
    assert.equal(tambahMsBulan(BERAKHIR, RETENSI.dataPesertaBulan), BATAS_DATA);
  });
});

describe("tambahMsBulan", () => {
  test("menambah bulan kalender UTC dan mempertahankan jam dalam hari sampai milidetik", () => {
    assert.equal(iso(tambahMsBulan(utc("2027-03-10T05:00:00.000Z"), 12)), "2028-03-10T05:00:00.000Z");
    assert.equal(iso(tambahMsBulan(utc("2027-03-10T05:00:00.000Z"), 24)), "2029-03-10T05:00:00.000Z");
    assert.equal(iso(tambahMsBulan(utc("2027-03-10T23:59:59.999Z"), 1)), "2027-04-10T23:59:59.999Z");
    assert.equal(iso(tambahMsBulan(utc("2027-03-10T00:00:00.001Z"), 12)), "2028-03-10T00:00:00.001Z");
  });

  test("bulan berbeda panjang tidak mengubah hari bila hari itu ada di bulan tujuan", () => {
    assert.equal(iso(tambahMsBulan(utc("2026-12-15T00:00:00.000Z"), 1)), "2027-01-15T00:00:00.000Z");
    assert.equal(iso(tambahMsBulan(utc("2026-12-15T00:00:00.000Z"), 13)), "2028-01-15T00:00:00.000Z");
    assert.equal(iso(tambahMsBulan(utc("2027-01-28T00:00:00.000Z"), 1)), "2027-02-28T00:00:00.000Z");
    assert.equal(iso(tambahMsBulan(utc("2027-05-30T00:00:00.000Z"), 1)), "2027-06-30T00:00:00.000Z");
  });

  test("akhir bulan: dipangkas ke hari terakhir bulan tujuan, tidak melimpah ke bulan berikutnya", () => {
    assert.equal(iso(tambahMsBulan(utc("2027-01-31T00:00:00.000Z"), 1)), "2027-02-28T00:00:00.000Z"); // bukan 3 Maret
    assert.equal(iso(tambahMsBulan(utc("2027-03-31T00:00:00.000Z"), 1)), "2027-04-30T00:00:00.000Z");
    assert.equal(iso(tambahMsBulan(utc("2027-08-31T00:00:00.000Z"), 6)), "2028-02-29T00:00:00.000Z"); // 2028 kabisat
    assert.equal(iso(tambahMsBulan(utc("2026-08-31T00:00:00.000Z"), 6)), "2027-02-28T00:00:00.000Z");
    assert.equal(iso(tambahMsBulan(utc("2026-11-30T12:00:00.000Z"), 3)), "2027-02-28T12:00:00.000Z");
    assert.equal(iso(tambahMsBulan(utc("2027-10-31T12:00:00.000Z"), 4)), "2028-02-29T12:00:00.000Z");
  });

  test("31 Januari + 12 dan 24 bulan tetap 31 Januari (tidak melimpah)", () => {
    assert.equal(iso(tambahMsBulan(utc("2027-01-31T08:30:00.000Z"), 12)), "2028-01-31T08:30:00.000Z");
    assert.equal(iso(tambahMsBulan(utc("2027-01-31T08:30:00.000Z"), 24)), "2029-01-31T08:30:00.000Z");
    assert.equal(iso(tambahMsBulan(utc("2027-12-31T23:59:59.999Z"), 12)), "2028-12-31T23:59:59.999Z");
  });

  test("tahun kabisat: 29 Februari + 12 bulan menjadi 28 Februari tahun biasa, +48 bulan kembali 29 Februari", () => {
    assert.equal(iso(tambahMsBulan(utc("2028-02-29T10:00:00.000Z"), 12)), "2029-02-28T10:00:00.000Z");
    assert.equal(iso(tambahMsBulan(utc("2028-02-29T10:00:00.000Z"), 24)), "2030-02-28T10:00:00.000Z");
    assert.equal(iso(tambahMsBulan(utc("2028-02-29T10:00:00.000Z"), 48)), "2032-02-29T10:00:00.000Z");
    assert.equal(iso(tambahMsBulan(utc("2024-02-29T00:00:00.000Z"), 12)), "2025-02-28T00:00:00.000Z");
    assert.equal(iso(tambahMsBulan(utc("2028-02-29T10:00:00.000Z"), 1)), "2028-03-29T10:00:00.000Z");
  });

  test("tahun kabisat: 28 Februari tetap 28 Februari walau tahun tujuan kabisat; 29 Februari bisa dicapai dari 29 Januari", () => {
    assert.equal(iso(tambahMsBulan(utc("2027-02-28T00:00:00.000Z"), 12)), "2028-02-28T00:00:00.000Z");
    assert.equal(iso(tambahMsBulan(utc("2027-01-29T00:00:00.000Z"), 13)), "2028-02-29T00:00:00.000Z");
    assert.equal(iso(tambahMsBulan(utc("2027-01-30T00:00:00.000Z"), 13)), "2028-02-29T00:00:00.000Z");
    assert.equal(iso(tambahMsBulan(utc("2027-01-29T00:00:00.000Z"), 1)), "2027-02-28T00:00:00.000Z");
    // 2100 bukan kabisat (kelipatan 100), 2400 kabisat (kelipatan 400).
    assert.equal(iso(tambahMsBulan(utc("2099-02-28T00:00:00.000Z"), 12)), "2100-02-28T00:00:00.000Z");
    assert.equal(iso(tambahMsBulan(utc("2099-03-31T00:00:00.000Z"), 11)), "2100-02-28T00:00:00.000Z");
    assert.equal(iso(tambahMsBulan(utc("2399-03-31T00:00:00.000Z"), 11)), "2400-02-29T00:00:00.000Z");
  });

  test("nol dan bulan negatif", () => {
    assert.equal(tambahMsBulan(BERAKHIR, 0), BERAKHIR);
    assert.equal(iso(tambahMsBulan(utc("2028-03-31T00:00:00.000Z"), -1)), "2028-02-29T00:00:00.000Z");
    assert.equal(iso(tambahMsBulan(utc("2027-03-31T00:00:00.000Z"), -1)), "2027-02-28T00:00:00.000Z");
    assert.equal(iso(tambahMsBulan(utc("2027-01-15T00:00:00.000Z"), -1)), "2026-12-15T00:00:00.000Z");
    assert.equal(iso(tambahMsBulan(utc("2029-04-26T00:00:00.000Z"), -24)), "2027-04-26T00:00:00.000Z");
  });

  test("tidak ada limpahan: hasil selalu di bulan yang diminta (semua hari sepanjang dua tahun kabisat dan biasa)", () => {
    for (const awal of [utc("2027-01-01T00:00:00.000Z"), utc("2028-01-01T00:00:00.000Z")]) {
      for (let hari = 0; hari < 366; hari += 1) {
        const ms = awal + hari * 86_400_000 + 3_600_000;
        const dari = new Date(ms);
        for (const bulan of [1, 12, 24]) {
          const hasil = new Date(tambahMsBulan(ms, bulan));
          const bulanTujuan = (dari.getUTCFullYear() * 12 + dari.getUTCMonth() + bulan) % 12;
          assert.equal(hasil.getUTCMonth(), bulanTujuan, `${iso(ms)} + ${bulan} bulan melimpah ke ${iso(hasil.getTime())}`);
          assert.ok(hasil.getUTCDate() <= dari.getUTCDate(), `${iso(ms)} + ${bulan}: hari tidak boleh membesar`);
          assert.equal(hasil.getUTCHours(), 1, "jam tetap");
        }
      }
    }
  });

  test("masukan tidak sah menghasilkan NaN, bukan galat atau tanggal palsu", () => {
    for (const ms of [Number.NaN, Number.POSITIVE_INFINITY, Number.NEGATIVE_INFINITY, undefined, null, "2027-01-01", {}]) {
      assert.ok(Number.isNaN(tambahMsBulan(ms, 12)), `ms ${String(ms)}`);
    }
    for (const bulan of [Number.NaN, 1.5, Number.POSITIVE_INFINITY, undefined, null, "12"]) {
      assert.ok(Number.isNaN(tambahMsBulan(BERAKHIR, bulan)), `bulan ${String(bulan)}`);
    }
    assert.ok(Number.isNaN(tambahMsBulan(8.64e15, 12)), "di luar jangkauan Date");
    assert.ok(Number.isNaN(tambahMsBulan(-8.64e15, -12)), "di luar jangkauan Date");
  });

  test("tidak membaca jam global dan tidak mengubah masukan", () => {
    const asli = Date.now;
    Date.now = () => {
      throw new Error("jam global dipakai");
    };
    try {
      assert.equal(iso(tambahMsBulan(utc("2028-02-29T10:00:00.000Z"), 12)), "2029-02-28T10:00:00.000Z");
    } finally {
      Date.now = asli;
    }
  });
});

describe("tentukanTindakanRetensi: batas 12 dan 24 bulan", () => {
  test("sebelum 12 bulan: tidak ada tindakan, belum waktunya", () => {
    harapTidakAda(tindakan({}, BATAS_REKAMAN - 1), "belum waktunya");
    harapTidakAda(tindakan({}, BERAKHIR), "belum waktunya");
    harapTidakAda(tindakan({}, BERAKHIR - 1), "belum waktunya");
  });

  test("12 bulan: satu milidetik sebelumnya tidak, tepat sah, sesudahnya sah (hanya rekaman)", () => {
    harapTidakAda(tindakan({}, BATAS_REKAMAN - 1));
    assert.deepEqual(tindakan({}, BATAS_REKAMAN), HANYA_REKAMAN);
    assert.deepEqual(tindakan({}, BATAS_REKAMAN + 1), HANYA_REKAMAN);
    assert.deepEqual(tindakan({}, BATAS_DATA - 1), HANYA_REKAMAN, "satu milidetik sebelum 24 bulan: data belum");
  });

  test("24 bulan: satu milidetik sebelumnya data belum, tepat sah (rekaman ikut bila belum diturunkan)", () => {
    assert.deepEqual(tindakan({}, BATAS_DATA - 1), HANYA_REKAMAN);
    assert.deepEqual(tindakan({}, BATAS_DATA), KEDUANYA);
    assert.deepEqual(tindakan({}, BATAS_DATA + 1), KEDUANYA);
    assert.deepEqual(tindakan({}, BATAS_DATA + 3650 * 86_400_000), KEDUANYA, "sepuluh tahun kemudian tetap sah");
  });

  test("rekaman sudah diturunkan: sebelum 24 bulan tidak ada tindakan; sesudahnya hanya data", () => {
    const rekaman = { rekamanDiturunkan: ts(BATAS_REKAMAN + 5000) };
    harapTidakAda(tindakan(rekaman, BATAS_REKAMAN), "belum waktunya");
    harapTidakAda(tindakan(rekaman, BATAS_DATA - 1), "belum waktunya");
    assert.deepEqual(tindakan(rekaman, BATAS_DATA), HANYA_DATA);
    assert.deepEqual(tindakan(rekaman, BATAS_DATA + 1), HANYA_DATA);
  });

  test("data sudah dihapus (mis. lewat hapusPendaftarProgram): rekaman tetap diturunkan pada 12 bulan, data tidak diulang", () => {
    const data = { dataDihapus: ts(BERAKHIR + 86_400_000) };
    harapTidakAda(tindakan(data, BATAS_REKAMAN - 1));
    assert.deepEqual(tindakan(data, BATAS_REKAMAN), HANYA_REKAMAN);
    assert.deepEqual(tindakan(data, BATAS_DATA), HANYA_REKAMAN);
    assert.deepEqual(tindakan(data, BATAS_DATA + 1), HANYA_REKAMAN);
  });

  test("keduanya sudah dilaksanakan: tidak ada tindakan, sudah dilaksanakan", () => {
    const selesai = { rekamanDiturunkan: ts(BATAS_REKAMAN), dataDihapus: ts(BATAS_DATA) };
    harapTidakAda(tindakan(selesai, BATAS_DATA), "sudah dilaksanakan");
    harapTidakAda(tindakan(selesai, BATAS_DATA + 1), "sudah dilaksanakan");
    harapTidakAda(tindakan(selesai, BATAS_DATA + 3650 * 86_400_000), "sudah dilaksanakan");
  });

  test("penanda terisi: Timestamp, angka, objek lain; kosong: undefined dan null", () => {
    for (const nilai of [ts(BATAS_REKAMAN), BATAS_REKAMAN, 0, { _seconds: 1 }, "2028-05-01"]) {
      assert.equal(tindakan({ rekamanDiturunkan: nilai }, BATAS_REKAMAN).turunkanRekaman, false, `terisi ${JSON.stringify(nilai)}`);
      assert.equal(tindakan({ dataDihapus: nilai }, BATAS_DATA).hapusDataPeserta, false, `terisi ${JSON.stringify(nilai)}`);
    }
    for (const nilai of [undefined, null]) {
      assert.equal(tindakan({ rekamanDiturunkan: nilai }, BATAS_REKAMAN).turunkanRekaman, true, `kosong ${String(nilai)}`);
      assert.equal(tindakan({ dataDihapus: nilai }, BATAS_DATA).hapusDataPeserta, true, `kosong ${String(nilai)}`);
    }
  });

  test("bentuk hasil: tanpa tindakan memuat alasan; dengan tindakan tidak ada kunci alasan sama sekali", () => {
    assert.deepEqual(Object.keys(tindakan({}, BATAS_REKAMAN)).sort(), ["hapusDataPeserta", "turunkanRekaman"]);
    assert.deepEqual(Object.keys(tindakan({}, BATAS_DATA)).sort(), ["hapusDataPeserta", "turunkanRekaman"]);
    assert.deepEqual(Object.keys(tindakan({}, BERAKHIR)).sort(), ["alasan", "hapusDataPeserta", "turunkanRekaman"]);
  });
});

describe("tentukanTindakanRetensi: tahun kabisat dan akhir bulan", () => {
  test("berakhir 29 Februari kabisat: 12 bulan = 28 Februari, 24 bulan = 28 Februari dua tahun kemudian", () => {
    const berakhir = { berakhir: ts(utc("2028-02-29T10:00:00.000Z")) };
    const b12 = utc("2029-02-28T10:00:00.000Z");
    const b24 = utc("2030-02-28T10:00:00.000Z");
    harapTidakAda(tindakan(berakhir, b12 - 1));
    assert.deepEqual(tindakan(berakhir, b12), HANYA_REKAMAN);
    assert.deepEqual(tindakan(berakhir, b24 - 1), HANYA_REKAMAN);
    assert.deepEqual(tindakan(berakhir, b24), KEDUANYA);
    // Tidak melimpah ke 1 Maret (cara menambah bulan yang naif): satu hari lagi tentu sudah sah.
    assert.deepEqual(tindakan(berakhir, utc("2029-03-01T00:00:00.000Z")), HANYA_REKAMAN);
  });

  test("berakhir 31 Januari: 12 dan 24 bulan tetap 31 Januari, bukan awal Maret", () => {
    const berakhir = { berakhir: ts(utc("2027-01-31T00:00:00.000Z")) };
    harapTidakAda(tindakan(berakhir, utc("2028-01-30T23:59:59.999Z")));
    assert.deepEqual(tindakan(berakhir, utc("2028-01-31T00:00:00.000Z")), HANYA_REKAMAN);
    assert.deepEqual(tindakan(berakhir, utc("2029-01-30T23:59:59.999Z")), HANYA_REKAMAN);
    assert.deepEqual(tindakan(berakhir, utc("2029-01-31T00:00:00.000Z")), KEDUANYA);
  });

  test("berakhir 28 Februari tahun biasa: 24 bulan = 28 Februari kabisat (bukan 29)", () => {
    const berakhir = { berakhir: ts(utc("2027-02-28T00:00:00.000Z")) };
    assert.deepEqual(tindakan(berakhir, utc("2028-02-28T00:00:00.000Z")), HANYA_REKAMAN);
    assert.deepEqual(tindakan(berakhir, utc("2029-02-27T23:59:59.999Z")), HANYA_REKAMAN);
    assert.deepEqual(tindakan(berakhir, utc("2029-02-28T00:00:00.000Z")), KEDUANYA);
  });

  test("berakhir 30 Desember 23:59:59.999 (batas hari dan tahun): jam dipertahankan sampai milidetik", () => {
    const berakhir = { berakhir: ts(utc("2026-12-30T23:59:59.999Z")) };
    harapTidakAda(tindakan(berakhir, utc("2027-12-30T23:59:59.998Z")));
    assert.deepEqual(tindakan(berakhir, utc("2027-12-30T23:59:59.999Z")), HANYA_REKAMAN);
    assert.deepEqual(tindakan(berakhir, utc("2028-12-30T23:59:59.998Z")), HANYA_REKAMAN);
    assert.deepEqual(tindakan(berakhir, utc("2028-12-30T23:59:59.999Z")), KEDUANYA);
  });
});

describe("tentukanTindakanRetensi: program yang tidak diproses", () => {
  const LAMA = BATAS_DATA + 86_400_000;

  test("program uji tidak diproses walau sudah lama berakhir", () => {
    harapTidakAda(tindakan({ uji: true }, LAMA), "program uji");
    harapTidakAda(tindakan({ uji: true, status: "terbit" }, LAMA), "program uji");
  });

  test("hanya uji === true yang dianggap uji (nilai lain dari dokumen rusak tetap diproses, supaya retensi tidak tertahan)", () => {
    for (const uji of [false, undefined, null, "true", 1, "ya", {}]) {
      assert.deepEqual(tindakan({ uji }, LAMA), KEDUANYA, `uji ${JSON.stringify(uji)}`);
    }
  });

  test("seminar dan jenis lain tidak diproses (tetap manual lewat hapusPendaftarProgram)", () => {
    for (const jenis of ["seminar", "", "Bimbel", "BIMBEL", undefined, null, 1, true, ["bimbel"]]) {
      harapTidakAda(tindakan({ jenis }, LAMA), "bukan program bimbel");
    }
    harapTidakAda(tentukanTindakanRetensi({ program: { status: "selesai", berakhir: ts(BERAKHIR) }, sekarangMs: LAMA }), "bukan program bimbel");
  });

  test("program kosong atau hilang tidak diproses", () => {
    harapTidakAda(tentukanTindakanRetensi({ program: null, sekarangMs: LAMA }), "bukan program bimbel");
    harapTidakAda(tentukanTindakanRetensi({ program: undefined, sekarangMs: LAMA }), "bukan program bimbel");
    harapTidakAda(tentukanTindakanRetensi({ program: {}, sekarangMs: LAMA }), "bukan program bimbel");
  });

  test("status dihapus tidak diproses (kaskade hapusProgram yang mengurus)", () => {
    harapTidakAda(tindakan({ status: "dihapus" }, LAMA), "program sedang dihapus");
  });

  test("draf, terbit, dan selesai sama-sama diproses menurut berakhir", () => {
    for (const status of ["draf", "terbit", "selesai"]) {
      harapTidakAda(tindakan({ status }, BATAS_REKAMAN - 1));
      assert.deepEqual(tindakan({ status }, BATAS_REKAMAN), HANYA_REKAMAN, status);
      assert.deepEqual(tindakan({ status }, BATAS_DATA), KEDUANYA, status);
    }
    // Status hilang atau tidak dikenal (dokumen lama): tetap menurut berakhir.
    assert.deepEqual(tindakan({ status: undefined }, BATAS_DATA), KEDUANYA);
    assert.deepEqual(tindakan({ status: "aneh" }, BATAS_DATA), KEDUANYA);
  });

  test("selesai tidak mempercepat: yang dihitung berakhir, bukan status", () => {
    harapTidakAda(tindakan({ status: "selesai", berakhir: ts(LAMA + 400 * 86_400_000) }, LAMA), "belum waktunya");
  });
});

describe("tentukanTindakanRetensi: berakhir kosong atau tidak sah", () => {
  const SEKARANG = BATAS_DATA + 86_400_000;
  const TIDAK_SAH = "berakhir kosong atau tidak sah";

  test("berakhir kosong: null, undefined, atau kolom tidak ada", () => {
    harapTidakAda(tindakan({ berakhir: null }, SEKARANG), TIDAK_SAH);
    harapTidakAda(tindakan({ berakhir: undefined }, SEKARANG), TIDAK_SAH);
    const { berakhir: _hapus, ...tanpa } = program();
    harapTidakAda(tentukanTindakanRetensi({ program: tanpa, sekarangMs: SEKARANG }), TIDAK_SAH);
  });

  test("berakhir bukan waktu: teks, boolean, objek tanpa toMillis, NaN, Infinity, toMillis yang melempar atau bukan angka", () => {
    const tidakSah = [
      "2027-04-26",
      "2027-04-26T00:00:00Z",
      "",
      true,
      false,
      {},
      [],
      { seconds: 1, nanoseconds: 0 },
      { toMillis: 5 },
      { toMillis: () => Number.NaN },
      { toMillis: () => Number.POSITIVE_INFINITY },
      { toMillis: () => "123" },
      { toMillis: () => null },
      {
        toMillis: () => {
          throw new Error("rusak");
        },
      },
      Number.NaN,
      Number.POSITIVE_INFINITY,
      Number.NEGATIVE_INFINITY,
    ];
    for (const berakhir of tidakSah) harapTidakAda(tindakan({ berakhir }, SEKARANG), TIDAK_SAH);
  });

  test("berakhir di luar jangkauan tanggal: batas 24 bulan tidak bisa dihitung, tidak ada tindakan", () => {
    harapTidakAda(tindakan({ berakhir: 8.64e15 }, Number.MAX_SAFE_INTEGER), TIDAK_SAH);
    harapTidakAda(tindakan({ berakhir: ts(8.64e15 - 1) }, Number.MAX_SAFE_INTEGER), TIDAK_SAH);
  });

  test("berakhir nol (1970) sah: angka terhingga apa pun dipakai", () => {
    assert.deepEqual(tindakan({ berakhir: 0 }, utc("1971-01-01T00:00:00.000Z")), HANYA_REKAMAN);
    assert.deepEqual(tindakan({ berakhir: 0 }, utc("1972-01-01T00:00:00.000Z")), KEDUANYA);
  });

  test("jam sekarang tidak sah: tidak ada tindakan", () => {
    for (const sekarangMs of [Number.NaN, Number.POSITIVE_INFINITY, undefined, null, "2030-01-01"]) {
      harapTidakAda(tentukanTindakanRetensi({ program: program(), sekarangMs }), "waktu sekarang tidak sah");
    }
  });
});

describe("tentukanTindakanRetensi: tipe waktu campuran", () => {
  test("berakhir sebagai Timestamp (toMillis) dan sebagai angka milidetik memberi keputusan yang sama di semua batas", () => {
    for (const sekarangMs of [BERAKHIR, BATAS_REKAMAN - 1, BATAS_REKAMAN, BATAS_DATA - 1, BATAS_DATA, BATAS_DATA + 1]) {
      assert.deepEqual(tindakan({ berakhir: ts(BERAKHIR) }, sekarangMs), tindakan({ berakhir: BERAKHIR }, sekarangMs), String(sekarangMs));
    }
  });

  test("penanda rekamanDiturunkan dan dataDihapus bertipe campuran (Timestamp, angka) sama-sama terisi", () => {
    assert.deepEqual(tindakan({ rekamanDiturunkan: ts(1), dataDihapus: 2 }, BATAS_DATA), { turunkanRekaman: false, hapusDataPeserta: false, alasan: "sudah dilaksanakan" });
    assert.deepEqual(tindakan({ rekamanDiturunkan: 1, dataDihapus: ts(2) }, BATAS_DATA), { turunkanRekaman: false, hapusDataPeserta: false, alasan: "sudah dilaksanakan" });
    assert.deepEqual(tindakan({ rekamanDiturunkan: ts(1), dataDihapus: null }, BATAS_DATA), HANYA_DATA);
    assert.deepEqual(tindakan({ rekamanDiturunkan: undefined, dataDihapus: 2 }, BATAS_DATA), HANYA_REKAMAN);
  });

  test("Timestamp Firestore sungguhan (seconds dan nanoseconds) dibaca lewat toMillis", () => {
    class Stempel {
      constructor(detik, nano) {
        this.seconds = detik;
        this.nanoseconds = nano;
      }
      toMillis() {
        return this.seconds * 1000 + Math.floor(this.nanoseconds / 1e6);
      }
    }
    const berakhir = new Stempel(Math.floor(BERAKHIR / 1000), 0);
    assert.deepEqual(tindakan({ berakhir }, BATAS_REKAMAN), HANYA_REKAMAN);
    harapTidakAda(tindakan({ berakhir }, BATAS_REKAMAN - 1));
  });
});

describe("tentukanTindakanRetensi: kemurnian", () => {
  test("tidak membaca jam global dan tidak mengubah masukan", () => {
    const asli = Date.now;
    Date.now = () => {
      throw new Error("jam global dipakai");
    };
    const masukan = Object.freeze({ ...program({ rekamanDiturunkan: undefined }), berakhir: Object.freeze(ts(BERAKHIR)) });
    try {
      assert.deepEqual(tentukanTindakanRetensi({ program: masukan, sekarangMs: BATAS_DATA }), KEDUANYA);
      harapTidakAda(tentukanTindakanRetensi({ program: masukan, sekarangMs: BERAKHIR }));
    } finally {
      Date.now = asli;
    }
  });

  test("hasil yang sama untuk panggilan berulang (deterministik)", () => {
    for (const sekarangMs of [BERAKHIR, BATAS_REKAMAN, BATAS_DATA]) {
      assert.deepEqual(tindakan({}, sekarangMs), tindakan({}, sekarangMs));
    }
  });

  test("KOLOM_RETENSI memuat semua kolom yang dibaca: dokumen yang hanya berisi kolom itu memberi keputusan yang sama", () => {
    assert.deepEqual([...KOLOM_RETENSI].sort(), ["berakhir", "dataDihapus", "jenis", "rekamanDiturunkan", "status", "uji"]);
    const penuh = [
      program({ judul: "Bimbel Contoh", kuota: 100, pendaftaran: { peserta: {} }, jumlahPendaftar: 7 }),
      program({ uji: true, judul: "Uji" }),
      program({ status: "dihapus" }),
      program({ rekamanDiturunkan: ts(BATAS_REKAMAN), dataDihapus: ts(BATAS_DATA) }),
      program({ jenis: "seminar" }),
      program({ berakhir: "rusak" }),
    ];
    for (const p of penuh) {
      const terproyeksi = Object.fromEntries(KOLOM_RETENSI.filter((k) => k in p).map((k) => [k, p[k]]));
      for (const sekarangMs of [BERAKHIR, BATAS_REKAMAN, BATAS_DATA]) {
        assert.deepEqual(
          tentukanTindakanRetensi({ program: terproyeksi, sekarangMs }),
          tentukanTindakanRetensi({ program: p, sekarangMs }),
          `${JSON.stringify(Object.keys(p))} @ ${sekarangMs}`,
        );
      }
    }
  });
});
