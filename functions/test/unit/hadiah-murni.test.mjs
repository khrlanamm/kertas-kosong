// Tes unit kampanye poin (hadiah): keputusan murni `presensi/hadiahMurni.ts` dan pembangunan ulang skor dengan hadiah.
// Tanpa emulator.
import assert from "node:assert/strict";
import { describe, test } from "node:test";

const H = await import("../../lib/bimbel/presensi/hadiahMurni.js");
const U = await import("../../lib/bimbel/presensi/umum.js");

const lama = (ubah = {}) => ({ uid: "u1", kampanyeId: "kam-1", judul: "Juara", catatan: "Peringkat 1", poin: 50, ...ubah });

describe("idHadiah", () => {
  test("{idKampanye}_{uid}", () => {
    assert.equal(H.idHadiah("kam-lq2x9a-7f3k", "uid-1"), "kam-lq2x9a-7f3k_uid-1");
  });
});

describe("poinHadiahTersimpan", () => {
  test("bilangan bulat 1..1000 dibaca apa adanya; lainnya 0", () => {
    assert.equal(H.poinHadiahTersimpan(lama()), 50);
    assert.equal(H.poinHadiahTersimpan(lama({ poin: 1000 })), 1000);
    for (const v of [0, -1, 1001, 1.5, "50", null, undefined, NaN]) assert.equal(H.poinHadiahTersimpan(lama({ poin: v })), 0, String(v));
    assert.equal(H.poinHadiahTersimpan(null), 0);
  });
});

describe("statusKampanye", () => {
  test("tidak ada, aktif, dibatalkan; nilai lain dibaca aktif", () => {
    assert.equal(H.statusKampanye(null), null);
    assert.equal(H.statusKampanye(undefined), null);
    assert.equal(H.statusKampanye({ status: "aktif" }), "aktif");
    assert.equal(H.statusKampanye({ status: "dibatalkan" }), "dibatalkan");
    assert.equal(H.statusKampanye({}), "aktif");
  });
});

describe("rencanaHadiah", () => {
  test("belum ada: poin 0 tidak berbuat apa pun; peserta diterima dibuatkan; bukan peserta dilewati", () => {
    assert.deepEqual(H.rencanaHadiah(null, { poin: 0, catatan: "" }, true), { jenis: "tetap" });
    assert.deepEqual(H.rencanaHadiah(null, { poin: 0, catatan: "" }, false), { jenis: "tetap" });
    assert.deepEqual(H.rencanaHadiah(null, { poin: 30, catatan: "  Peringkat 2 " }, true), { jenis: "buat", poinBaru: 30, catatan: "Peringkat 2" });
    assert.deepEqual(H.rencanaHadiah(null, { poin: 30, catatan: "" }, false), { jenis: "lewati", alasan: H.ALASAN_BUKAN_PESERTA });
  });

  test("sudah ada: nilai dan catatan sama tidak berubah (idempoten), juga untuk yang sudah bukan peserta", () => {
    assert.deepEqual(H.rencanaHadiah(lama(), { poin: 50, catatan: "Peringkat 1" }, true), { jenis: "tetap" });
    assert.deepEqual(H.rencanaHadiah(lama(), { poin: 50, catatan: " Peringkat 1 " }, false), { jenis: "tetap" });
  });

  test("sudah ada: nilai atau catatan berubah", () => {
    assert.deepEqual(H.rencanaHadiah(lama(), { poin: 20, catatan: "Peringkat 1" }, true), { jenis: "ubah", poinLama: 50, poinBaru: 20, catatan: "Peringkat 1" });
    assert.deepEqual(H.rencanaHadiah(lama(), { poin: 50, catatan: "Juara 1" }, true), { jenis: "ubah", poinLama: 50, poinBaru: 50, catatan: "Juara 1" });
    assert.deepEqual(H.rencanaHadiah(lama({ catatan: undefined }), { poin: 50, catatan: "" }, true), { jenis: "tetap" });
  });

  test("sudah ada tetapi bukan peserta lagi: tidak boleh diubah, tetapi boleh dikeluarkan", () => {
    assert.deepEqual(H.rencanaHadiah(lama(), { poin: 20, catatan: "" }, false), { jenis: "lewati", alasan: H.ALASAN_BUKAN_PESERTA });
    assert.deepEqual(H.rencanaHadiah(lama(), { poin: 0, catatan: "" }, false), { jenis: "hapus", poinLama: 50 });
  });

  test("dikeluarkan: poin lama yang rusak dibaca 0", () => {
    assert.deepEqual(H.rencanaHadiah(lama(), { poin: 0, catatan: "x" }, true), { jenis: "hapus", poinLama: 50 });
    assert.deepEqual(H.rencanaHadiah(lama({ poin: "50" }), { poin: 0, catatan: "" }, true), { jenis: "hapus", poinLama: 0 });
  });
});

describe("selisihKampanye", () => {
  test("buat, ubah, hapus, dan yang tidak berubah", () => {
    assert.deepEqual(H.selisihKampanye({ jenis: "buat", poinBaru: 30, catatan: "" }), { poin: 30, penerima: 1 });
    assert.deepEqual(H.selisihKampanye({ jenis: "ubah", poinLama: 50, poinBaru: 20, catatan: "" }), { poin: -30, penerima: 0 });
    assert.deepEqual(H.selisihKampanye({ jenis: "hapus", poinLama: 50 }), { poin: -50, penerima: -1 });
    assert.deepEqual(H.selisihKampanye({ jenis: "tetap" }), { poin: 0, penerima: 0 });
    assert.deepEqual(H.selisihKampanye({ jenis: "lewati", alasan: "x" }), { poin: 0, penerima: 0 });
  });
});

describe("ubahanKampanye", () => {
  const kampanye = { judul: "Juara", keterangan: "", sumber: { ujianId: "u1", judulUjian: "TO 1" } };

  test("sama semua: kosong; sumber yang tidak dikirim dibiarkan", () => {
    assert.deepEqual(H.ubahanKampanye(kampanye, { judul: "Juara", keterangan: "" }), {});
    assert.deepEqual(H.ubahanKampanye(kampanye, { judul: "Juara", keterangan: "", sumber: { ujianId: "u1", judulUjian: "TO 1" } }), {});
  });

  test("hanya kolom yang berubah", () => {
    assert.deepEqual(H.ubahanKampanye(kampanye, { judul: "Juara Baru", keterangan: "" }), { judul: "Juara Baru" });
    assert.deepEqual(H.ubahanKampanye(kampanye, { judul: "Juara", keterangan: "catatan" }), { keterangan: "catatan" });
    assert.deepEqual(H.ubahanKampanye(kampanye, { judul: "Juara", keterangan: "", sumber: null }), { sumber: null });
    assert.deepEqual(H.ubahanKampanye({ ...kampanye, sumber: null }, { judul: "Juara", keterangan: "", sumber: { ujianId: "u2", judulUjian: "TO 2" } }), {
      sumber: { ujianId: "u2", judulUjian: "TO 2" },
    });
    assert.deepEqual(H.ubahanKampanye({ ...kampanye, sumber: null }, { judul: "Juara", keterangan: "", sumber: null }), {});
  });
});

describe("susunUlangSkor dengan hadiah", () => {
  const program = { poin: { hadir: 10, lintasKelas: 0 }, tampilNama: "singkat" };
  const anggota = { nama: "Siti Aminah", kelas: "A" };
  const sumber = {
    absen: [{ id: "A_pu_1_u1", data: { lintasKelas: false, poinDasar: 10, poinBonus: 2 } }],
    koreksi: [{ delta: -1 }],
    abstrak: [],
    hadiah: [{ id: "kam-1_u1", data: { poin: 50 } }],
  };

  test("hadiah yang ada ikut dihitung", () => {
    const h = U.susunUlangSkor({ uid: "u1", anggota, program, skorLama: null, sumber });
    assert.equal(h.dokumen.hadiah, 50);
    assert.equal(h.dokumen.poin, 10 + 2 - 1 + 50);
  });

  test("hadiah baru ditambahkan, yang ada diganti, dan yang dibuang tidak dihitung", () => {
    const baru = U.susunUlangSkor({ uid: "u1", anggota, program, skorLama: null, sumber, ubahHadiah: { id: "kam-2_u1", data: { poin: 30 } } });
    assert.equal(baru.dokumen.hadiah, 80);
    const ganti = U.susunUlangSkor({ uid: "u1", anggota, program, skorLama: null, sumber, ubahHadiah: { id: "kam-1_u1", data: { poin: 20 } } });
    assert.equal(ganti.dokumen.hadiah, 20);
    const buang = U.susunUlangSkor({ uid: "u1", anggota, program, skorLama: null, sumber, ubahHadiah: { id: "kam-1_u1", data: null } });
    assert.equal(buang.dokumen.hadiah, 0);
    assert.equal(buang.dokumen.poin, 11);
  });

  test("sumber tanpa daftar hadiah (pemanggil lama) dibaca kosong", () => {
    const { hadiah: _, ...tanpa } = sumber;
    const h = U.susunUlangSkor({ uid: "u1", anggota, program, skorLama: null, sumber: tanpa });
    assert.equal(h.dokumen.hadiah, 0);
    assert.equal(h.dokumen.poin, 11);
  });
});
