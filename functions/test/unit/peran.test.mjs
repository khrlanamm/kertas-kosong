// Tes murni peran.ts (kontrak bagian 1, 4.1, 8.1). Tanpa emulator dan tanpa Firebase.
import assert from "node:assert/strict";
import { describe, test } from "node:test";

const P = await import("../../lib/bimbel/peran.js");

const MENIT = 60_000;
const HARI = 24 * 60 * MENIT;
const SEKARANG = Date.parse("2027-03-10T05:00:00Z");

/** Bentuk Timestamp tanpa Firebase. */
const ts = (ms) => ({ toMillis: () => ms });

const programBimbel = (lebih = {}) => ({
  status: "terbit",
  buka: ts(SEKARANG - HARI),
  tutup: ts(SEKARANG + HARI),
  kuota: 50,
  seleksi: "otomatis",
  berakhir: ts(SEKARANG + 90 * HARI),
  pendaftaran: {
    peserta: { info: "", pertanyaan: [{ id: "asal", label: "Asal", wajib: false }] },
    tentor: {
      buka: ts(SEKARANG - 2 * HARI),
      tutup: ts(SEKARANG + 2 * HARI),
      kuota: 14,
      info: "",
      pertanyaan: [{ id: "pengalaman", label: "Pengalaman", wajib: true, maks: 200 }],
    },
    fasilitator: { buka: null, tutup: null, kuota: null, info: "", pertanyaan: [] },
  },
  ...lebih,
});

describe("peranValid", () => {
  test("hanya tiga peran sah", () => {
    for (const p of ["peserta", "tentor", "fasilitator"]) assert.equal(P.peranValid(p), true, p);
    for (const p of ["admin", "", "Peserta", "siswa", null, undefined, 1, {}, ["peserta"], "constructor"]) {
      assert.equal(P.peranValid(p), false, String(p));
    }
  });
});

describe("programBerakhir dan programAktif", () => {
  test("selesai selalu berakhir, dan tidak aktif", () => {
    const p = { status: "selesai", berakhir: null };
    assert.equal(P.programBerakhir(p, SEKARANG), true);
    assert.equal(P.programAktif(p, SEKARANG), false);
  });

  test("berakhir terisi: batas tepat sudah berakhir, sedetik sebelum belum", () => {
    const p = { status: "terbit", berakhir: ts(SEKARANG) };
    assert.equal(P.programBerakhir(p, SEKARANG - 1), false);
    assert.equal(P.programAktif(p, SEKARANG - 1), true);
    assert.equal(P.programBerakhir(p, SEKARANG), true);
    assert.equal(P.programAktif(p, SEKARANG), false);
    assert.equal(P.programBerakhir(p, SEKARANG + 1), true);
  });

  test("berakhir kosong atau tidak ada: tidak berakhir selama belum selesai", () => {
    assert.equal(P.programBerakhir({ status: "terbit", berakhir: null }, SEKARANG), false);
    assert.equal(P.programBerakhir({ status: "terbit" }, SEKARANG), false);
    assert.equal(P.programAktif({ status: "draf" }, SEKARANG), true);
    assert.equal(P.programAktif({ status: "terbit" }, SEKARANG), true);
  });

  test("dihapus tidak aktif walau belum berakhir, tetapi bukan berakhir", () => {
    const p = { status: "dihapus", berakhir: null };
    assert.equal(P.programAktif(p, SEKARANG), false);
    assert.equal(P.programBerakhir(p, SEKARANG), false);
  });

  test("program hilang (null atau undefined) tidak aktif dan tidak dianggap berakhir", () => {
    for (const p of [null, undefined]) {
      assert.equal(P.programAktif(p, SEKARANG), false);
      assert.equal(P.programBerakhir(p, SEKARANG), false);
    }
  });

  test("berakhir berupa milidetik angka juga dibaca; nilai rusak diabaikan", () => {
    assert.equal(P.programBerakhir({ status: "terbit", berakhir: SEKARANG - 1 }, SEKARANG), true);
    assert.equal(P.programBerakhir({ status: "terbit", berakhir: Number.NaN }, SEKARANG), false);
    assert.equal(P.programBerakhir({ status: "terbit", berakhir: {} }, SEKARANG), false);
  });
});

describe("konfigPeran", () => {
  test("peserta dari kolom tingkat atas", () => {
    const p = programBimbel();
    const k = P.konfigPeran(p, "peserta");
    assert.equal(k.bukaMs, SEKARANG - HARI);
    assert.equal(k.tutupMs, SEKARANG + HARI);
    assert.equal(k.kuota, 50);
    assert.equal(k.seleksi, "otomatis");
    assert.equal(k.penghitung, "jumlahPendaftar");
    assert.deepEqual(k.pertanyaan, [{ id: "asal", label: "Asal", wajib: false }]);
  });

  test("tentor dari pendaftaran.tentor, seleksi selalu manual", () => {
    const k = P.konfigPeran(programBimbel(), "tentor");
    assert.equal(k.bukaMs, SEKARANG - 2 * HARI);
    assert.equal(k.tutupMs, SEKARANG + 2 * HARI);
    assert.equal(k.kuota, 14);
    assert.equal(k.seleksi, "manual");
    assert.equal(k.penghitung, "jumlahTentor");
    assert.equal(k.pertanyaan.length, 1);
    assert.equal(k.pertanyaan[0].id, "pengalaman");
  });

  test("fasilitator dengan jendela null: konfigurasi ada tetapi tanpa jendela", () => {
    const k = P.konfigPeran(programBimbel(), "fasilitator");
    assert.equal(k.bukaMs, null);
    assert.equal(k.tutupMs, null);
    assert.equal(k.kuota, null);
    assert.equal(k.seleksi, "manual");
    assert.equal(k.penghitung, "jumlahFasilitator");
    assert.deepEqual(k.pertanyaan, []);
  });

  test("seleksi peserta otomatis hanya bila persis 'otomatis'; selain itu manual", () => {
    assert.equal(P.konfigPeran(programBimbel({ seleksi: "manual" }), "peserta").seleksi, "manual");
    assert.equal(P.konfigPeran(programBimbel({ seleksi: undefined }), "peserta").seleksi, "manual");
    assert.equal(P.konfigPeran(programBimbel({ seleksi: "OTOMATIS" }), "peserta").seleksi, "manual");
  });

  test("seleksi staf tidak bisa otomatis walau kolom tingkat atas otomatis", () => {
    assert.equal(P.konfigPeran(programBimbel({ seleksi: "otomatis" }), "tentor").seleksi, "manual");
  });

  test("dokumen lama tanpa pendaftaran: peserta saja, staf tertutup", () => {
    const lama = { status: "terbit", buka: ts(SEKARANG - HARI), tutup: ts(SEKARANG + HARI), kuota: 30, seleksi: "manual" };
    const peserta = P.konfigPeran(lama, "peserta");
    assert.equal(peserta.bukaMs, SEKARANG - HARI);
    assert.equal(peserta.kuota, 30);
    assert.deepEqual(peserta.pertanyaan, []);
    for (const peran of ["tentor", "fasilitator"]) {
      const k = P.konfigPeran(lama, peran);
      assert.equal(k.bukaMs, null, peran);
      assert.equal(k.tutupMs, null, peran);
      assert.equal(k.kuota, null, peran);
      assert.equal(k.seleksi, "manual", peran);
      assert.deepEqual(k.pertanyaan, [], peran);
      assert.equal(P.jendelaDaftar(k, SEKARANG), "tutup", peran);
    }
  });

  test("pendaftaran null atau sebagian: tidak melempar", () => {
    const k1 = P.konfigPeran({ status: "terbit", pendaftaran: null }, "tentor");
    assert.equal(P.jendelaDaftar(k1, SEKARANG), "tutup");
    const k2 = P.konfigPeran({ status: "terbit", pendaftaran: { peserta: { pertanyaan: [] } } }, "fasilitator");
    assert.equal(P.jendelaDaftar(k2, SEKARANG), "tutup");
    assert.deepEqual(P.konfigPeran({ pendaftaran: { peserta: null } }, "peserta").pertanyaan, []);
  });

  test("program null: peserta tanpa jendela, staf tertutup", () => {
    for (const peran of ["peserta", "tentor", "fasilitator"]) {
      const k = P.konfigPeran(null, peran);
      assert.equal(k.bukaMs, null);
      assert.equal(k.tutupMs, null);
      assert.equal(k.kuota, null);
      assert.equal(P.jendelaDaftar(k, SEKARANG), "tutup");
    }
  });

  test("kuota bukan angka terhingga menjadi null; angka apa adanya (termasuk 0)", () => {
    assert.equal(P.konfigPeran(programBimbel({ kuota: "50" }), "peserta").kuota, null);
    assert.equal(P.konfigPeran(programBimbel({ kuota: Number.NaN }), "peserta").kuota, null);
    assert.equal(P.konfigPeran(programBimbel({ kuota: 0 }), "peserta").kuota, 0);
  });

  test("pertanyaan bukan larik menjadi larik kosong", () => {
    const p = programBimbel({ pendaftaran: { peserta: { pertanyaan: "x" }, tentor: { pertanyaan: {} } } });
    assert.deepEqual(P.konfigPeran(p, "peserta").pertanyaan, []);
    assert.deepEqual(P.konfigPeran(p, "tentor").pertanyaan, []);
  });
});

describe("jendelaDaftar", () => {
  const konfig = { bukaMs: 1000, tutupMs: 2000 };

  test("belum, buka, tutup dengan batas: buka termasuk, tutup tidak", () => {
    assert.equal(P.jendelaDaftar(konfig, 999), "belum");
    assert.equal(P.jendelaDaftar(konfig, 1000), "buka");
    assert.equal(P.jendelaDaftar(konfig, 1999), "buka");
    assert.equal(P.jendelaDaftar(konfig, 2000), "tutup");
    assert.equal(P.jendelaDaftar(konfig, 5000), "tutup");
  });

  test("jendela null atau sebagian null: tutup (condong aman)", () => {
    assert.equal(P.jendelaDaftar({ bukaMs: null, tutupMs: null }, 1500), "tutup");
    assert.equal(P.jendelaDaftar({ bukaMs: 1000, tutupMs: null }, 1500), "tutup");
    assert.equal(P.jendelaDaftar({ bukaMs: null, tutupMs: 2000 }, 1500), "tutup");
    assert.equal(P.jendelaDaftar({ bukaMs: 1000, tutupMs: null }, 500), "tutup");
  });

  test("konfigurasi kosong atau rusak: tutup, tidak melempar", () => {
    assert.equal(P.jendelaDaftar(null, 1500), "tutup");
    assert.equal(P.jendelaDaftar(undefined, 1500), "tutup");
    assert.equal(P.jendelaDaftar({}, 1500), "tutup");
    assert.equal(P.jendelaDaftar({ bukaMs: "1000", tutupMs: "2000" }, 1500), "tutup");
    assert.equal(P.jendelaDaftar({ bukaMs: Number.NaN, tutupMs: 2000 }, 1500), "tutup");
    assert.equal(P.jendelaDaftar({ bukaMs: 1000, tutupMs: Number.POSITIVE_INFINITY }, 1500), "tutup");
  });

  test("waktu sekarang tidak terhingga atau bukan angka: tutup", () => {
    assert.equal(P.jendelaDaftar(konfig, Number.NaN), "tutup");
    assert.equal(P.jendelaDaftar(konfig, Number.NEGATIVE_INFINITY), "tutup");
    assert.equal(P.jendelaDaftar(konfig, undefined), "tutup");
  });

  test("jendela terbalik (tutup <= buka) tidak pernah buka", () => {
    const terbalik = { bukaMs: 2000, tutupMs: 1000 };
    for (const t of [500, 1000, 1500, 2000, 3000]) assert.notEqual(P.jendelaDaftar(terbalik, t), "buka", String(t));
  });

  test("menyatu dengan konfigPeran dari dokumen program", () => {
    const p = programBimbel();
    assert.equal(P.jendelaDaftar(P.konfigPeran(p, "peserta"), SEKARANG), "buka");
    assert.equal(P.jendelaDaftar(P.konfigPeran(p, "tentor"), SEKARANG), "buka");
    assert.equal(P.jendelaDaftar(P.konfigPeran(p, "fasilitator"), SEKARANG), "tutup");
    assert.equal(P.jendelaDaftar(P.konfigPeran(p, "peserta"), SEKARANG - 2 * HARI), "belum");
    assert.equal(P.jendelaDaftar(P.konfigPeran(p, "peserta"), SEKARANG + 2 * HARI), "tutup");
  });
});

describe("putusanKunci", () => {
  const baru = "prog-baru";
  const aktif = { status: "terbit", berakhir: ts(SEKARANG + 30 * HARI) };

  const putus = (lama, lebih = {}) => P.putusanKunci({ programBaru: baru, lama, sekarangMs: SEKARANG, ...lebih });

  test("tanpa keanggotaan lama: buat", () => {
    assert.deepEqual(putus(null), { aksi: "buat" });
    assert.deepEqual(putus(undefined), { aksi: "buat" });
  });

  test("program yang sama: sama, apa pun keadaan program lama", () => {
    assert.deepEqual(putus({ programId: baru, program: aktif }), { aksi: "sama" });
    assert.deepEqual(putus({ programId: baru, program: { status: "selesai" } }), { aksi: "sama" });
    assert.deepEqual(putus({ programId: baru, program: null }), { aksi: "sama" });
  });

  test("program lain yang masih aktif: tolak dengan programTerkunci", () => {
    assert.deepEqual(putus({ programId: "prog-lama", program: aktif }), { aksi: "tolak", programTerkunci: "prog-lama" });
  });

  test("program lain berstatus draf tetap aktif: tolak", () => {
    assert.deepEqual(putus({ programId: "prog-lama", program: { status: "draf" } }), {
      aksi: "tolak",
      programTerkunci: "prog-lama",
    });
  });

  test("program lain tanpa tanggal berakhir dan belum selesai: tolak", () => {
    assert.equal(putus({ programId: "prog-lama", program: { status: "terbit", berakhir: null } }).aksi, "tolak");
  });

  test("program lama selesai: timpa", () => {
    const r = putus({ programId: "prog-lama", program: { status: "selesai", berakhir: null } });
    assert.deepEqual(r, { aksi: "timpa" });
    assert.equal("programTerkunci" in r, false);
  });

  test("program lama lewat tanggal berakhir (status masih terbit): timpa", () => {
    assert.deepEqual(putus({ programId: "prog-lama", program: { status: "terbit", berakhir: ts(SEKARANG - 1) } }), { aksi: "timpa" });
    assert.deepEqual(putus({ programId: "prog-lama", program: { status: "terbit", berakhir: ts(SEKARANG) } }), { aksi: "timpa" });
  });

  test("program lama tepat sebelum berakhir: masih tolak", () => {
    assert.equal(putus({ programId: "prog-lama", program: { status: "terbit", berakhir: ts(SEKARANG + 1) } }).aksi, "tolak");
  });

  test("program lama tanpa dokumen (null atau undefined): timpa", () => {
    assert.deepEqual(putus({ programId: "prog-lama", program: null }), { aksi: "timpa" });
    assert.deepEqual(putus({ programId: "prog-lama", program: undefined }), { aksi: "timpa" });
  });

  test("program lama sedang dihapus: timpa", () => {
    assert.deepEqual(putus({ programId: "prog-lama", program: { status: "dihapus" } }), { aksi: "timpa" });
  });

  test("programBaru boleh berupa objek ber-programId", () => {
    const r = P.putusanKunci({ programBaru: { programId: baru }, lama: { programId: baru, program: aktif }, sekarangMs: SEKARANG });
    assert.deepEqual(r, { aksi: "sama" });
    const t = P.putusanKunci({ programBaru: { programId: baru }, lama: { programId: "x", program: aktif }, sekarangMs: SEKARANG });
    assert.deepEqual(t, { aksi: "tolak", programTerkunci: "x" });
  });

  test("jam disuntik: keputusan berubah mengikuti sekarangMs", () => {
    const lama = { programId: "prog-lama", program: { status: "terbit", berakhir: ts(SEKARANG + HARI) } };
    assert.equal(putus(lama, { sekarangMs: SEKARANG }).aksi, "tolak");
    assert.equal(putus(lama, { sekarangMs: SEKARANG + HARI }).aksi, "timpa");
  });

  test("waktu sekarang rusak (NaN): program lama dianggap belum berakhir, jadi tolak", () => {
    const lama = { programId: "prog-lama", program: { status: "terbit", berakhir: ts(SEKARANG - HARI) } };
    assert.equal(putus(lama, { sekarangMs: Number.NaN }).aksi, "tolak");
  });
});
