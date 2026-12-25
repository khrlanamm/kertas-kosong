// Pemeriksa murni program bimbel: periksaProgram, nilai awal, dan penyusun salinan (kontrak 1, 2, 3, 4.1, 5, 8.3; A-04, A-10,
// A-11, A-29, A-33, A-48, A-58, A-64). Tanpa emulator.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { describe, test } from "node:test";

import {
  MS_HARI,
  PERTANYAAN_MOTIVASI,
  PESAN_SALINAN_TERLALU_JAUH,
  nilaiAwalProgram,
  pendaftaranKosong,
  susunPerubahanSalinan,
} from "../../lib/bimbel/program/bawaan.js";
import {
  PESAN_BELUM_LEWAT_FASE,
  PESAN_KONSULTASI_BOOL,
  PESAN_KUOTA,
  PESAN_SERTIFIKAT_TEMPLAT,
  PESAN_TUTUP_SETELAH_BUKA,
  WAKTU_MAKS_MS,
  berakhirBawaanMs,
  periksaProgram,
  pesanJenjangKosong,
  pesanKuota,
  peringatanJadwalLuarFase,
  petakanWaktuProgram,
  tanggalWibDariMs,
} from "../../lib/bimbel/program/periksaProgram.js";
import {
  BATAS,
  MAPEL_BAWAAN,
  POIN_BAWAAN,
  POIN_RENTANG,
  akhirFaseMs,
  awalHariWibMs,
  batasBerakhirMinimalMs,
  periksaBentukDokumen,
  periksaKeluaran,
} from "../../lib/bimbel/skema.js";

const JAM = 3_600_000;
const MENIT = 60_000;
/** 2026-11-23 10:00 WIB: jam server yang disuntik. */
const SEKARANG = Date.parse("2026-11-23T03:00:00Z");

/** Timestamp tiruan: objek ber-`toMillis`, seperti Timestamp Firestore. */
const stempel = (iso) => ({ toMillis: () => Date.parse(iso) });

/** Ubah penanda `{"_t": "ISO"}` pada data fixture menjadi Timestamp tiruan (rekursif). */
function dariFixture(nilai) {
  if (Array.isArray(nilai)) return nilai.map(dariFixture);
  if (nilai !== null && typeof nilai === "object") {
    const kunci = Object.keys(nilai);
    if (kunci.length === 1 && kunci[0] === "_t") return stempel(nilai._t);
    return Object.fromEntries(kunci.map((k) => [k, dariFixture(nilai[k])]));
  }
  return nilai;
}

function fixtureProgram(nama) {
  const isi = JSON.parse(readFileSync(new URL("../fixtures/bimbel/program.json", import.meta.url), "utf8"));
  const butir = isi.sah.find((x) => x.nama === nama);
  assert.ok(butir, `fixture program ${nama} tidak ada`);
  return dariFixture(butir.data);
}

const PROGRAM_LENGKAP = "bimbel lengkap 7 mapel 2 kelas 3 fase";
const SEMINAR_LAMA = "seminar lama dengan kuota besar";

/** Program bimbel contoh yang sudah ada (draf, belum berpertemuan, bukan uji) dengan perubahan `ubah`. */
const lamaBimbel = (ubah = {}) => ({ ...fixtureProgram(PROGRAM_LENGKAP), status: "draf", pertemuanDibuat: false, uji: false, ...ubah });
/** Seminar contoh yang sudah memilih jenjang peserta (program terbit wajib punya, A-164). */
const lamaSeminar = (ubah = {}) => ({
  ...fixtureProgram(SEMINAR_LAMA),
  pendaftaran: { ...pendaftaranKosong(), peserta: { info: "", pertanyaan: [], jenjang: ["sma", "gapYear"] } },
  ...ubah,
});

const keMsTes = (v) => (v === null ? null : v.toMillis());
/** `pendaftaran` program contoh dengan waktu berupa milidetik, seperti yang dikirim klien (JSON tidak membawa Timestamp). */
const pendaftaranMs = () => petakanWaktuProgram(lamaBimbel(), keMsTes).pendaftaran;

const FASE_3 = fixtureProgram(PROGRAM_LENGKAP).fase;
const BATAS_BERAKHIR = batasBerakhirMinimalMs("2027-04-11", 14); // 2027-04-25 23:59 WIB

/** Bekukan seluruh pohon supaya penulisan tak sengaja melempar galat. */
function bekukan(nilai) {
  if (nilai !== null && typeof nilai === "object" && !Object.isFrozen(nilai)) {
    Object.freeze(nilai);
    for (const v of Object.values(nilai)) bekukan(v);
  }
  return nilai;
}

const periksa = (lama, perubahan, tambahan = {}) =>
  periksaProgram({ lama, perubahan, jenis: lama?.jenis ?? tambahan.jenis, sekarangMs: SEKARANG, ...tambahan });

const buat = (jenis, perubahan, tambahan = {}) => periksaProgram({ lama: null, perubahan, jenis, sekarangMs: SEKARANG, ...tambahan });

function harusOk(hasil, pesan = "") {
  assert.equal(hasil.ok, true, `${pesan} harus ok tetapi: ${hasil.galat}`);
  return hasil;
}

function harusGagal(hasil, pesan, kode = "invalid-argument") {
  assert.equal(hasil.ok, false, `harus gagal dengan: ${pesan}`);
  if (pesan instanceof RegExp) assert.match(hasil.galat, pesan);
  else assert.equal(hasil.galat, pesan);
  assert.equal(hasil.kode, kode);
  return hasil;
}

/** Pesan untuk isian langkah Pendaftaran yang kurang, bila yang disimpan langkah lain (A-216). */
const diLangkahPendaftaran = (pesan) => `${pesan} Isi dulu di langkah Pendaftaran.`;

const faseNomor = (no, mulai, selesai) => ({ no, nama: `Fase ${no}`, mulai, selesai });

describe("nilai awal dokumen program", () => {
  test("bimbel: meniru buatProgram lama ditambah 7 mapel UTBK, poin bawaan, tampilNama singkat, pendaftaran kosong", () => {
    const d = nilaiAwalProgram("bimbel", SEKARANG);
    assert.equal(d.jenis, "bimbel");
    assert.equal(d.status, "draf");
    assert.equal(d.uji, false);
    assert.equal(d.deskripsi, "");
    assert.equal(d.buka, SEKARANG);
    assert.equal(d.tutup, SEKARANG + 14 * MS_HARI);
    assert.equal(d.kuota, null, "kuota bimbel tidak boleh 0 di dokumen");
    assert.equal(d.seleksi, "manual");
    assert.deepEqual(d.kelas, ["A", "B"]);
    assert.deepEqual(d.mapel, MAPEL_BAWAAN);
    assert.equal(d.mapel.length, 7);
    assert.deepEqual(d.fase, []);
    assert.equal(d.berakhir, null);
    assert.deepEqual(d.poin, POIN_BAWAAN);
    assert.equal(d.tampilNama, "singkat");
    assert.equal(d.pertemuanDibuat, false);
    assert.deepEqual([d.jumlahPendaftar, d.jumlahTentor, d.jumlahFasilitator], [0, 0, 0]);
    assert.deepEqual(d.panduan, { peserta: "", tentor: "", fasilitator: "" });
    assert.deepEqual(d.pendaftaran.peserta, { info: "", pertanyaan: [{ ...PERTANYAAN_MOTIVASI }], jenjang: [] });
    for (const peran of ["tentor", "fasilitator"]) {
      assert.deepEqual(d.pendaftaran[peran], { buka: null, tutup: null, kuota: null, info: "", pertanyaan: [], jenjang: [] });
    }
  });

  test("seminar: hanya kolom lama (kuota 0 tanpa batas, seleksi otomatis, tanpa kelas)", () => {
    const d = nilaiAwalProgram("seminar", SEKARANG);
    assert.equal(d.jenis, "seminar");
    assert.equal(d.kuota, 0);
    assert.equal(d.seleksi, "otomatis");
    assert.deepEqual(d.kelas, []);
    assert.equal(d.waktuAcara, "");
    assert.equal(d.tempat, "");
    assert.deepEqual(d.pendaftaran, pendaftaranKosong(), "seminar: tanpa pertanyaan bawaan, jenjang belum dipilih");
    for (const k of ["mapel", "fase", "poin", "panduan", "tampilNama", "pertemuanDibuat", "berakhir"]) {
      assert.equal(k in d, false, `seminar tidak punya ${k}`);
    }
  });

  test("dengan judul, dokumen awal lolos periksaBentukDokumen untuk kedua jenis", () => {
    for (const jenis of ["bimbel", "seminar"]) {
      const d = { ...nilaiAwalProgram(jenis, SEKARANG), judul: "Contoh" };
      assert.deepEqual(periksaBentukDokumen("program", d), [], jenis);
    }
  });

  test("setiap panggilan menghasilkan objek baru (tidak berbagi larik atau objek)", () => {
    const a = nilaiAwalProgram("bimbel", SEKARANG);
    a.kelas.push("Z");
    a.mapel[0].nama = "diubah";
    a.poin.hadir = 99;
    a.pendaftaran.tentor.pertanyaan.push({});
    const b = nilaiAwalProgram("bimbel", SEKARANG);
    assert.deepEqual(b.kelas, ["A", "B"]);
    assert.equal(b.mapel[0].nama, "Penalaran Umum");
    assert.equal(b.poin.hadir, 10);
    assert.deepEqual(b.pendaftaran.tentor.pertanyaan, []);
    assert.equal(MAPEL_BAWAAN[0].nama, "Penalaran Umum");
    assert.equal(POIN_BAWAAN.hadir, 10);
  });
});

describe("periksaProgram: buat program baru", () => {
  test("bimbel: hanya judul; hasil lolos bentuk dokumen, nilai awal terpasang, tulis hanya perubahan", () => {
    const h = harusOk(buat("bimbel", { judul: "Bimbel A" }));
    assert.deepEqual(periksaBentukDokumen("program", h.dokumenBaru), []);
    assert.equal(h.dokumenBaru.judul, "Bimbel A");
    assert.equal(h.dokumenBaru.status, "draf");
    assert.equal(h.dokumenBaru.uji, false);
    assert.equal(h.dokumenBaru.pertemuanDibuat, false);
    assert.equal(h.dokumenBaru.mapel.length, 7);
    assert.deepEqual(h.peringatan, []);
    assert.equal(h.perluHitungUlang, false);
    assert.deepEqual(h.tulis, { judul: "Bimbel A" });
    assert.equal(h.dokumenBaru.dibuat, SEKARANG);
    assert.equal(h.dokumenBaru.diperbarui, SEKARANG);
  });

  test("seminar: hanya judul; hasil lolos bentuk dokumen", () => {
    const h = harusOk(buat("seminar", { judul: "Seminar A" }));
    assert.deepEqual(periksaBentukDokumen("program", h.dokumenBaru), []);
    assert.equal(h.dokumenBaru.kuota, 0);
    assert.equal(h.dokumenBaru.seleksi, "otomatis");
  });

  test("perubahan menggantikan nilai awal seluruhnya (larik diganti utuh)", () => {
    const h = harusOk(
      buat("bimbel", {
        judul: "B",
        deskripsi: "Deskripsi",
        kelas: ["X"],
        mapel: [{ id: "pu", nama: "Penalaran Umum", singkatan: "PU" }],
        kuota: 50,
        seleksi: "otomatis",
        tampilNama: "lengkap",
        poin: { ...POIN_BAWAAN, hadir: 20 },
      }),
    );
    assert.deepEqual(h.dokumenBaru.kelas, ["X"]);
    assert.equal(h.dokumenBaru.mapel.length, 1);
    assert.equal(h.dokumenBaru.kuota, 50);
    assert.equal(h.dokumenBaru.seleksi, "otomatis");
    assert.equal(h.dokumenBaru.poin.hadir, 20);
    assert.equal(h.perluHitungUlang, false, "program baru belum punya skor");
    assert.deepEqual(periksaBentukDokumen("program", h.dokumenBaru), []);
  });

  test("uji: dari perubahan.uji, dari parameter uji, perubahan menang, bawaan false", () => {
    assert.equal(harusOk(buat("bimbel", { judul: "J" })).dokumenBaru.uji, false);
    assert.equal(harusOk(buat("bimbel", { judul: "J", uji: true })).dokumenBaru.uji, true);
    assert.equal(harusOk(buat("bimbel", { judul: "J" }, { uji: true })).dokumenBaru.uji, true);
    assert.equal(harusOk(buat("bimbel", { judul: "J", uji: false }, { uji: true })).dokumenBaru.uji, false);
    assert.equal(harusOk(buat("seminar", { judul: "J", uji: true })).dokumenBaru.uji, true);
  });

  test("jenis wajib dan harus dikenal; jenis di dalam perubahan ditolak", () => {
    harusGagal(buat(undefined, { judul: "J" }), "Jenis program wajib diisi.");
    harusGagal(buat("kursus", { judul: "J" }), "Jenis program tidak dikenal.");
    harusGagal(buat("bimbel", { judul: "J", jenis: "bimbel" }), "Jenis program dikirim di luar perubahan.");
  });

  test("judul wajib: hilang, kosong, atau hanya spasi ditolak", () => {
    harusGagal(buat("bimbel", {}), "Judul program wajib diisi.");
    harusGagal(buat("bimbel", { judul: "" }), "Judul program wajib diisi.");
    harusGagal(buat("seminar", { judul: "   " }), "Judul program wajib diisi.");
  });

  test("status awal hanya draf: terbit, selesai, dihapus, dan nilai asing ditolak", () => {
    harusOk(buat("bimbel", { judul: "J", status: "draf" }));
    harusGagal(buat("bimbel", { judul: "J", status: "terbit" }), "Program baru harus dimulai sebagai draf.");
    harusGagal(buat("seminar", { judul: "J", status: "selesai" }), "Program baru harus dimulai sebagai draf.");
    harusGagal(buat("bimbel", { judul: "J", status: "dihapus" }), "Status dihapus tidak bisa dipilih.");
    harusGagal(buat("bimbel", { judul: "J", status: "arsip" }), "Status program tidak dikenal.");
  });

  test("fase pada program baru mengisi berakhir bawaan dari fase terakhir", () => {
    const h = harusOk(buat("bimbel", { judul: "J", fase: FASE_3 }));
    assert.equal(h.dokumenBaru.berakhir, BATAS_BERAKHIR);
    assert.equal(h.tulis.berakhir, BATAS_BERAKHIR);
    assert.deepEqual(h.peringatan, []);
  });

  test("berakhir yang dikirim bersama fase dipakai apa adanya dan tetap diperiksa", () => {
    const lebih = BATAS_BERAKHIR + 3 * MS_HARI;
    assert.equal(harusOk(buat("bimbel", { judul: "J", fase: FASE_3, berakhir: lebih })).dokumenBaru.berakhir, lebih);
    harusGagal(buat("bimbel", { judul: "J", fase: FASE_3, berakhir: BATAS_BERAKHIR - 1 }), "Tanggal berakhir harus minimal 25 April 2027.");
    assert.equal(harusOk(buat("bimbel", { judul: "J", fase: FASE_3, berakhir: null })).dokumenBaru.berakhir, null);
  });

  test("tidak mengubah masukan (masukan dibekukan)", () => {
    const perubahan = bekukan({ judul: "J", fase: FASE_3.map((f) => ({ ...f })), poin: { ...POIN_BAWAAN } });
    harusOk(buat("bimbel", perubahan));
  });
});

describe("periksaProgram: kunci yang boleh dikirim", () => {
  const KUNCI_SERVER = [
    ["jumlahPendaftar", 5],
    ["jumlahTentor", 1],
    ["jumlahFasilitator", 1],
    ["pertemuanDibuat", true],
    ["rekamanDiturunkan", 1],
    ["dataDihapus", 1],
    ["dibuatOleh", "uid-x"],
    ["diperbaruiOleh", "uid-x"],
    ["dibuat", 1],
    ["diperbarui", 1],
    ["kolomBaru", "x"],
  ];

  for (const [kunci, nilai] of KUNCI_SERVER) {
    test(`kolom ${kunci} ditolak saat ubah dan saat buat`, () => {
      harusGagal(periksa(lamaBimbel(), { [kunci]: nilai }), `Kolom ${kunci} tidak bisa dikirim.`);
      harusGagal(buat("bimbel", { judul: "J", [kunci]: nilai }), `Kolom ${kunci} tidak bisa dikirim.`);
    });
  }

  test("perubahan bukan objek ditolak", () => {
    for (const salah of [null, [], "x", 5, undefined]) {
      harusGagal(periksa(lamaBimbel(), salah), "Perubahan harus berupa objek.");
    }
  });

  test("kunci bernilai undefined dianggap absen", () => {
    const h = harusOk(periksa(lamaBimbel(), { deskripsi: undefined, judul: "Baru" }));
    assert.deepEqual(h.tulis, { judul: "Baru" });
    assert.equal(h.dokumenBaru.deskripsi, lamaBimbel().deskripsi);
  });
});

describe("periksaProgram: ubah program yang ada", () => {
  test("perubahan kecil: hanya kunci yang dikirim berubah, penghitung dan kolom server tidak disentuh", () => {
    const lama = lamaBimbel({ jumlahPendaftar: 7, jumlahTentor: 2, jumlahFasilitator: 3 });
    const h = harusOk(periksa(lama, { deskripsi: "Baru" }));
    assert.deepEqual(h.tulis, { deskripsi: "Baru" });
    assert.equal(h.dokumenBaru.deskripsi, "Baru");
    assert.equal(h.dokumenBaru.judul, lama.judul);
    assert.deepEqual([h.dokumenBaru.jumlahPendaftar, h.dokumenBaru.jumlahTentor, h.dokumenBaru.jumlahFasilitator], [7, 2, 3]);
    assert.equal(h.dokumenBaru.pertemuanDibuat, false);
    assert.deepEqual(h.dokumenBaru.fase, lama.fase);
    assert.deepEqual(h.peringatan, []);
    assert.equal(h.perluHitungUlang, false);
  });

  test("hasil gabungan memakai milidetik di semua kolom waktu (Timestamp lama dibaca ke milidetik)", () => {
    const h = harusOk(periksa(lamaBimbel(), { judul: "Baru" }));
    const d = h.dokumenBaru;
    assert.equal(d.buka, Date.parse("2027-01-05T01:00:00Z"));
    assert.equal(d.tutup, Date.parse("2027-02-20T16:59:00Z"));
    assert.equal(d.berakhir, Date.parse("2027-04-26T00:00:00Z"));
    assert.equal(d.pendaftaran.tentor.buka, Date.parse("2027-01-05T01:00:00Z"));
    assert.equal(d.pendaftaran.fasilitator.tutup, Date.parse("2027-02-20T16:59:00Z"));
    assert.equal(d.dibuat, Date.parse("2027-01-02T03:00:00Z"));
    assert.equal(d.diperbarui, SEKARANG, "diperbarui dokumen hasil = jam server yang disuntik");
    assert.deepEqual(periksaBentukDokumen("program", d), []);
  });

  test("tidak mengubah masukan (lama dan perubahan dibekukan)", () => {
    const lama = bekukan(lamaBimbel());
    const perubahan = bekukan({ fase: FASE_3.map((f) => ({ ...f })), kuota: 120, pendaftaran: { ...pendaftaranMs(), peserta: { info: "x", pertanyaan: [], jenjang: ["sma"] } } });
    harusOk(periksa(lama, perubahan));
  });

  test("tulis berisi waktu masukan sebagai milidetik (pengendali mengubahnya ke Timestamp)", () => {
    const buka = Date.parse("2027-01-10T00:00:00Z");
    const tutup = Date.parse("2027-02-10T00:00:00Z");
    const h = harusOk(periksa(lamaBimbel(), { buka, tutup }));
    assert.deepEqual(h.tulis, { buka, tutup });
  });

  test("program selesai dan program dihapus tidak bisa diubah", () => {
    harusGagal(periksa(lamaBimbel({ status: "selesai" }), { deskripsi: "x" }), "Program yang sudah selesai tidak bisa diubah.", "failed-precondition");
    harusGagal(periksa(lamaBimbel({ status: "dihapus" }), { deskripsi: "x" }), "Program sedang dihapus.", "failed-precondition");
    harusGagal(periksa(lamaSeminar({ status: "selesai" }), { tempat: "x" }), "Program yang sudah selesai tidak bisa diubah.", "failed-precondition");
    harusGagal(periksa(lamaBimbel({ status: "selesai" }), { status: "draf" }), "Program yang sudah selesai tidak bisa diubah.", "failed-precondition");
  });

  test("program yang data pesertanya sudah dihapus menjadi arsip: hanya status selesai dan sertifikat yang diterima (A-209)", () => {
    const arsip = { status: "terbit", dataDihapus: stempel("2029-05-01T00:00:00Z") };
    const sertifikat = { templatNomor: "{n}/K3/2027", terbuka: true };
    const lama = lamaBimbel({ ...arsip, pertemuanDibuat: true, fase: [{ no: 1, nama: "Fase 1", mulai: "2026-01-01", selesai: "2026-01-07" }], berakhir: stempel("2026-02-01T00:00:00Z") });
    for (const perubahan of [
      { berakhir: BATAS_BERAKHIR },
      { tutup: BATAS_BERAKHIR },
      { fase: FASE_3 },
      { pendaftaran: pendaftaranMs() },
      { status: "draf" },
      { status: "selesai", judul: "Angkatan baru" },
    ]) {
      harusGagal(periksa(lama, perubahan), "Data peserta program ini sudah dihapus. Salin program untuk angkatan baru.", "failed-precondition");
    }
    assert.deepEqual(harusOk(periksa(lama, { sertifikat })).tulis, { sertifikat });
    assert.equal(harusOk(periksa(lama, { status: "selesai" }, { konfirmasi: lama.judul })).dokumenBaru.status, "selesai");

    // Seminar tidak punya Salin program.
    const seminar = lamaSeminar(arsip);
    harusGagal(periksa(seminar, { tutup: BATAS_BERAKHIR }), "Data pendaftar seminar ini sudah dihapus. Buat program baru untuk acara berikutnya.", "failed-precondition");
    harusOk(periksa(seminar, { status: "selesai" }, { konfirmasi: seminar.judul }));
  });

  test("jenis tidak bisa diubah: parameter jenis beda, atau jenis di dalam perubahan", () => {
    harusGagal(periksa(lamaBimbel(), { judul: "x" }, { jenis: "seminar" }), "Jenis program tidak bisa diubah.");
    harusGagal(periksa(lamaBimbel(), { jenis: "seminar" }), "Jenis program tidak bisa diubah.");
    harusGagal(periksa(lamaSeminar(), { jenis: "bimbel" }), "Jenis program tidak bisa diubah.");
    harusOk(periksa(lamaBimbel(), { judul: "x" }, { jenis: "bimbel" }));
    harusOk(periksa(lamaBimbel(), { judul: "x" }, { jenis: undefined }));
  });

  test("jenis tersimpan yang tidak dikenal ditolak sebagai failed-precondition", () => {
    harusGagal(periksa({ ...lamaBimbel(), jenis: "kursus" }, { judul: "x" }), "Jenis program tersimpan tidak dikenal.", "failed-precondition");
    const { jenis: _jenis, ...tanpaJenis } = lamaBimbel();
    harusGagal(periksa(tanpaJenis, { judul: "x" }), "Jenis program tersimpan tidak dikenal.", "failed-precondition");
  });

  test("status dihapus tidak boleh dikirim klien; status asing ditolak", () => {
    harusGagal(periksa(lamaBimbel(), { status: "dihapus" }), "Status dihapus tidak bisa dipilih.");
    harusGagal(periksa(lamaBimbel({ status: "terbit" }), { status: "dihapus" }), "Status dihapus tidak bisa dipilih.");
    harusGagal(periksa(lamaSeminar(), { status: "dihapus" }), "Status dihapus tidak bisa dipilih.");
    harusGagal(periksa(lamaBimbel(), { status: "arsip" }), "Status program tidak dikenal.");
    harusGagal(periksa(lamaBimbel(), { status: 1 }), "Status program tidak dikenal.");
  });

  test("judul tidak boleh dikosongkan; judul tersimpan yang tidak sah dilaporkan terpisah", () => {
    harusGagal(periksa(lamaBimbel(), { judul: "" }), "Judul program wajib diisi.");
    harusGagal(periksa(lamaBimbel(), { judul: "  " }), "Judul program wajib diisi.");
    harusGagal(periksa(lamaBimbel({ judul: "" }), { deskripsi: "x" }), "Judul program tersimpan tidak sah.");
    harusGagal(periksa(lamaBimbel(), { judul: "x".repeat(BATAS.judulProgramMaks + 1) }), /judul/);
    harusOk(periksa(lamaBimbel(), { judul: "x".repeat(BATAS.judulProgramMaks) }));
  });
});

describe("periksaProgram: uji hanya saat dibuat", () => {
  test("mengubah uji ditolak, dari false ke true maupun dari true ke false", () => {
    const pesan = "Status uji coba hanya bisa ditentukan saat program dibuat.";
    harusGagal(periksa(lamaBimbel({ uji: false }), { uji: true }), pesan);
    harusGagal(periksa(lamaBimbel({ uji: true }), { uji: false }), pesan);
    harusGagal(periksa(lamaSeminar(), { uji: true }), pesan);
  });

  test("uji yang sama (atau hilang di dokumen lama dan dikirim false) tidak mengubah apa pun dan tidak ditulis", () => {
    const h1 = harusOk(periksa(lamaBimbel({ uji: true }), { uji: true, judul: "Baru" }));
    assert.deepEqual(h1.tulis, { judul: "Baru" });
    assert.equal(h1.dokumenBaru.uji, true);
    const h2 = harusOk(periksa(lamaSeminar(), { uji: false }));
    assert.deepEqual(h2.tulis, {});
    assert.equal("uji" in h2.dokumenBaru, false, "dokumen lama tanpa uji tetap tanpa uji");
  });

  test("uji bukan boolean ditolak", () => {
    harusGagal(periksa(lamaBimbel(), { uji: "ya" }), "Status uji coba harus true atau false.");
    harusGagal(buat("bimbel", { judul: "J", uji: 1 }), "Status uji coba harus true atau false.");
  });
});

describe("periksaProgram: konsultasi (A-117)", () => {
  test("bimbel baru bawaan konsultasi false; boleh dinyalakan saat dibuat dan saat diubah", () => {
    assert.equal(nilaiAwalProgram("bimbel", SEKARANG).konsultasi, false);
    assert.equal("konsultasi" in nilaiAwalProgram("seminar", SEKARANG), false);
    const baru = harusOk(buat("bimbel", { judul: "B", konsultasi: true }));
    assert.equal(baru.dokumenBaru.konsultasi, true);
    assert.deepEqual(baru.tulis, { judul: "B", konsultasi: true });
    assert.deepEqual(periksaBentukDokumen("program", baru.dokumenBaru), []);
    const ubah = harusOk(periksa(lamaBimbel({ konsultasi: false }), { konsultasi: true }));
    assert.deepEqual(ubah.tulis, { konsultasi: true });
    const mati = harusOk(periksa(lamaBimbel({ konsultasi: true }), { konsultasi: false }));
    assert.deepEqual(mati.tulis, { konsultasi: false });
  });

  test("seminar boleh menyalakan dan mematikan konsultasi (A-179)", () => {
    const baru = harusOk(buat("seminar", { judul: "S", konsultasi: true }));
    assert.equal(baru.dokumenBaru.konsultasi, true);
    assert.deepEqual(periksaBentukDokumen("program", baru.dokumenBaru), []);
    assert.deepEqual(harusOk(periksa(lamaSeminar(), { konsultasi: true })).tulis, { konsultasi: true });
    assert.deepEqual(harusOk(periksa(lamaSeminar({ konsultasi: true }), { konsultasi: false })).tulis, { konsultasi: false });
  });

  test("konsultasi bukan boolean ditolak", () => {
    harusGagal(buat("bimbel", { judul: "B", konsultasi: "ya" }), PESAN_KONSULTASI_BOOL);
    harusGagal(periksa(lamaBimbel(), { konsultasi: 1 }), PESAN_KONSULTASI_BOOL);
  });

  test("program selesai atau arsip: konsultasi boleh dibuka dan ditutup, sendiri atau bersama sertifikat (A-210)", () => {
    const BEKU = "Program yang sudah selesai tidak bisa diubah.";
    const ARSIP_SEMINAR = "Data pendaftar seminar ini sudah dihapus. Buat program baru untuk acara berikutnya.";
    const ARSIP_BIMBEL = "Data peserta program ini sudah dihapus. Salin program untuk angkatan baru.";
    const sertifikat = { templatNomor: "{n}/K3/2027", terbuka: true };
    const arsip = { status: "terbit", dataDihapus: stempel("2029-05-01T00:00:00Z") };
    for (const [lama, pesan] of [
      [lamaBimbel({ status: "selesai" }), BEKU],
      [lamaSeminar({ status: "selesai", konsultasi: true }), BEKU],
      [lamaBimbel({ ...arsip, konsultasi: true }), ARSIP_BIMBEL],
      [lamaSeminar(arsip), ARSIP_SEMINAR],
    ]) {
      for (const konsultasi of [true, false]) {
        const h = harusOk(periksa(lama, { konsultasi }));
        assert.deepEqual(h.tulis, { konsultasi });
        assert.equal(h.dokumenBaru.konsultasi, konsultasi);
        assert.equal(h.dokumenBaru.status, lama.status);
      }
      assert.deepEqual(harusOk(periksa(lama, { konsultasi: true, sertifikat })).tulis, { sertifikat, konsultasi: true });
      harusGagal(periksa(lama, { konsultasi: "ya" }), PESAN_KONSULTASI_BOOL);
      harusGagal(periksa(lama, { konsultasi: true, sertifikat: { templatNomor: "KK/2027", terbuka: true } }), PESAN_SERTIFIKAT_TEMPLAT);
      harusGagal(periksa(lama, { konsultasi: true, deskripsi: "x" }), pesan, "failed-precondition");
      harusGagal(periksa(lama, {}), pesan, "failed-precondition");
    }
    harusGagal(periksa(lamaBimbel({ status: "dihapus" }), { konsultasi: false }), "Program sedang dihapus.", "failed-precondition");
  });

  test("salinan membawa pilihan konsultasi sumber", () => {
    const nyala = susunPerubahanSalinan(lamaBimbel({ konsultasi: true }), "Baru", "2027-06-07");
    assert.equal(nyala.ok, true);
    assert.equal(nyala.perubahan.konsultasi, true);
    const tanpa = susunPerubahanSalinan(lamaBimbel(), "Baru", "2027-06-07");
    assert.equal("konsultasi" in tanpa.perubahan, false);
  });
});

describe("periksaProgram: jenjang per peran (A-164)", () => {
  /** Pendaftaran contoh dengan `jenjang` peran tertentu diganti; `undefined` menghapus kolomnya. */
  const dengan = (peran, jenjang) => {
    const p = pendaftaranMs();
    const konfig = { ...p[peran], jenjang };
    if (jenjang === undefined) delete konfig.jenjang;
    return { ...p, [peran]: konfig };
  };

  test("pesan persis kontrak", () => {
    assert.equal(pesanJenjangKosong("tentor"), "Centang status yang boleh mendaftar sebagai tentor sebelum program diterbitkan.");
  });

  test("draf boleh kosong; menerbitkan butuh jenjang peserta dan staf yang berjendela", () => {
    for (const peran of ["peserta", "tentor", "fasilitator"]) {
      for (const kosong of [[], undefined]) {
        const pendaftaran = dengan(peran, kosong);
        harusOk(periksa(lamaBimbel(), { pendaftaran }), `draf ${peran}`);
        harusGagal(periksa(lamaBimbel(), { status: "terbit", pendaftaran }), pesanJenjangKosong(peran));
        harusGagal(periksa(lamaBimbel({ status: "terbit" }), { pendaftaran }), pesanJenjangKosong(peran));
      }
    }
  });

  test("staf tanpa jendela pendaftaran tidak perlu jenjang", () => {
    const pendaftaran = pendaftaranMs();
    pendaftaran.tentor = { ...pendaftaran.tentor, buka: null, tutup: null, jenjang: [] };
    harusOk(periksa(lamaBimbel(), { status: "terbit", pendaftaran }));
  });

  test("seminar: hanya jenjang peserta; seminar tanpa pendaftaran tidak bisa terbit", () => {
    harusOk(periksa(lamaSeminar({ status: "draf" }), { status: "terbit" }));
    harusGagal(periksa(lamaSeminar({ status: "draf", pendaftaran: undefined }), { status: "terbit" }), diLangkahPendaftaran(pesanJenjangKosong("peserta")));
    harusGagal(periksa(lamaSeminar(), { pendaftaran: pendaftaranKosong() }), pesanJenjangKosong("peserta"));
  });

  test("jenjang asing atau ganda ditolak pada status apa pun", () => {
    for (const salah of [["s3"], ["sma", "sma"], "sma"]) {
      assert.equal(periksa(lamaBimbel(), { pendaftaran: dengan("peserta", salah) }).ok, false, JSON.stringify(salah));
    }
  });

  test("program baru mulai tertutup dan tetap sah sebagai draf", () => {
    for (const jenis of ["bimbel", "seminar"]) {
      const baru = harusOk(buat(jenis, { judul: "X" }));
      assert.deepEqual(baru.dokumenBaru.pendaftaran.peserta.jenjang, []);
      assert.deepEqual(periksaBentukDokumen("program", baru.dokumenBaru), []);
    }
  });
});

describe("periksaProgram: waktu masukan", () => {
  test("waktu harus null atau milidetik bilangan bulat tak negatif", () => {
    for (const k of ["buka", "tutup", "berakhir"]) {
      for (const salah of [1.5, -1, "2027-01-01", Number.NaN, Number.POSITIVE_INFINITY, true, {}]) {
        harusGagal(periksa(lamaBimbel(), { [k]: salah }), `Waktu ${k} harus berupa milidetik bilangan bulat atau kosong.`);
      }
    }
    for (const peran of ["tentor", "fasilitator"]) {
      for (const k of ["buka", "tutup"]) {
        const pendaftaran = { ...pendaftaranMs(), [peran]: { ...pendaftaranMs()[peran], [k]: 2.5 } };
        harusGagal(periksa(lamaBimbel(), { pendaftaran }), `Waktu pendaftaran ${peran} (${k}) harus berupa milidetik bilangan bulat atau kosong.`);
      }
    }
  });

  test("null dan 0 sah sebagai waktu", () => {
    harusOk(periksa(lamaBimbel(), { buka: null, tutup: null, berakhir: null }));
    harusOk(periksa(lamaBimbel(), { buka: 0, tutup: 1 }));
  });

  test("batas atas Timestamp Firestore: tepat 9999-12-31 23:59:59.999 UTC diterima, satu milidetik lebih ditolak", () => {
    assert.equal(WAKTU_MAKS_MS, Date.parse("9999-12-31T23:59:59.999Z"));
    harusOk(periksa(lamaBimbel(), { buka: 0, tutup: WAKTU_MAKS_MS }));
    harusOk(periksa(lamaBimbel(), { berakhir: WAKTU_MAKS_MS }));
    for (const lebih of [WAKTU_MAKS_MS + 1, 9e15, Number.MAX_SAFE_INTEGER]) {
      harusGagal(periksa(lamaBimbel(), { tutup: lebih }), "Waktu tutup harus berupa milidetik bilangan bulat atau kosong.");
      harusGagal(periksa(lamaBimbel(), { berakhir: lebih }), "Waktu berakhir harus berupa milidetik bilangan bulat atau kosong.");
      const pendaftaran = { ...pendaftaranMs(), fasilitator: { ...pendaftaranMs().fasilitator, tutup: lebih } };
      harusGagal(periksa(lamaBimbel(), { pendaftaran }), "Waktu pendaftaran fasilitator (tutup) harus berupa milidetik bilangan bulat atau kosong.");
    }
  });

  test("berakhir bawaan dari fase yang berakhir di ujung kalender melewati batas Timestamp: ditolak, bukan melempar", () => {
    const fase = [faseNomor(1, "9999-12-01", "9999-12-31")];
    harusGagal(buat("bimbel", { judul: "J", fase }), "Tanggal berakhir terlalu jauh di masa depan.");
    harusGagal(periksa(lamaBimbel({ fase: [], berakhir: null }), { fase }), "Tanggal berakhir terlalu jauh di masa depan.");
    // berakhir kosong eksplisit tidak dihitung, jadi fase yang sama sah
    harusOk(buat("bimbel", { judul: "J", fase, berakhir: null }));
  });
});

describe("periksaProgram: tutup harus setelah buka", () => {
  const PESAN = PESAN_TUTUP_SETELAH_BUKA;

  test("pesan persis kontrak", () => {
    assert.equal(PESAN, "Tutup harus setelah buka.");
  });

  test("peserta (tingkat atas): tutup sama dengan atau sebelum buka ditolak", () => {
    harusGagal(periksa(lamaBimbel(), { buka: 1_000, tutup: 1_000 }), PESAN);
    harusGagal(periksa(lamaBimbel(), { buka: 2_000, tutup: 1_000 }), PESAN);
    harusOk(periksa(lamaBimbel(), { buka: 1_000, tutup: 1_001 }));
  });

  test("hanya satu sisi yang dikirim: dibandingkan dengan sisi lain di dokumen lama", () => {
    const lama = lamaBimbel();
    harusGagal(periksa(lama, { tutup: Date.parse("2027-01-04T00:00:00Z") }), PESAN);
    harusGagal(periksa(lama, { buka: Date.parse("2027-03-01T00:00:00Z") }), PESAN);
    harusOk(periksa(lama, { tutup: Date.parse("2027-03-01T00:00:00Z") }));
  });

  for (const peran of ["tentor", "fasilitator"]) {
    test(`${peran}: tutup sama dengan atau sebelum buka ditolak`, () => {
      const lama = lamaBimbel();
      const dengan = (buka, tutup) => ({ pendaftaran: { ...pendaftaranMs(), [peran]: { ...pendaftaranMs()[peran], buka, tutup } } });
      harusGagal(periksa(lama, dengan(5_000, 5_000)), PESAN);
      harusGagal(periksa(lama, dengan(5_000, 4_000)), PESAN);
      harusOk(periksa(lama, dengan(5_000, 5_001)));
    });

    test(`${peran}: salah satu sisi null tidak diperiksa`, () => {
      const lama = lamaBimbel();
      for (const [buka, tutup] of [[null, 100], [100, null], [null, null]]) {
        harusOk(periksa(lama, { pendaftaran: { ...pendaftaranMs(), [peran]: { ...pendaftaranMs()[peran], buka, tutup } } }));
      }
    });
  }

  test("pasangan peserta dan staf diperiksa sendiri-sendiri (tutup staf boleh sebelum buka peserta)", () => {
    const lama = lamaBimbel();
    harusOk(
      periksa(lama, {
        buka: 10_000,
        tutup: 20_000,
        pendaftaran: { ...pendaftaranMs(), tentor: { ...pendaftaranMs().tentor, buka: 1, tutup: 2 } },
      }),
    );
  });

  test("seminar memakai aturan yang sama", () => {
    harusGagal(periksa(lamaSeminar(), { buka: 10, tutup: 5 }), PESAN);
  });
});

describe("periksaProgram: struktur (kelas, mapel, fase)", () => {
  const mapel = (n) => Array.from({ length: n }, (_, i) => ({ id: `m${i + 1}`, nama: `Mapel ${i + 1}`, singkatan: `M${i + 1}` }));

  test("kelas lebih dari 4, kelas ganda, dan id kelas tak sah ditolak lewat periksaStruktur", () => {
    harusGagal(periksa(lamaBimbel(), { kelas: ["A", "B", "C", "D", "E"] }), /Kelas maksimal 4/);
    harusGagal(periksa(lamaBimbel(), { kelas: ["A", "A"] }), "Kelas A muncul lebih dari sekali.");
    harusGagal(periksa(lamaBimbel(), { kelas: ["A_1"] }), /Kelas ke-1 tidak sah/);
    harusGagal(periksa(lamaBimbel(), { kelas: ["x".repeat(11)] }), /Kelas ke-1 tidak sah/);
  });

  test("mapel lebih dari 10, mapel ganda, dan id mapel tak sah ditolak", () => {
    harusGagal(periksa(lamaBimbel({ kelas: ["A"], fase: [FASE_3[0]] }), { mapel: mapel(11) }), /Mapel maksimal 10/);
    harusGagal(
      periksa(lamaBimbel(), { mapel: [{ id: "pu", nama: "A", singkatan: "A" }, { id: "pu", nama: "B", singkatan: "B" }] }),
      "Mapel pu muncul lebih dari sekali.",
    );
    harusGagal(periksa(lamaBimbel(), { mapel: [{ id: "PU", nama: "A", singkatan: "A" }] }), /Mapel ke-1: id tidak sah/);
    harusGagal(periksa(lamaBimbel(), { mapel: [{ id: "pu_1", nama: "A", singkatan: "A" }] }), /Mapel ke-1: id tidak sah/);
  });

  test("fase: tumpang tindih, tidak berurutan, mulai setelah selesai, tanggal tak ada, lebih dari 12", () => {
    const f = (...butir) => butir.map(([no, mulai, selesai]) => faseNomor(no, mulai, selesai));
    harusGagal(periksa(lamaBimbel(), { fase: f([1, "2027-03-01", "2027-03-14"], [2, "2027-03-14", "2027-03-20"]) }), /tumpang tindih/);
    harusGagal(periksa(lamaBimbel(), { fase: f([2, "2027-03-01", "2027-03-14"]) }), /nomor harus 1/);
    harusGagal(periksa(lamaBimbel(), { fase: f([1, "2027-03-14", "2027-03-01"]) }), /tidak boleh setelah/);
    harusGagal(periksa(lamaBimbel(), { fase: f([1, "2027-02-30", "2027-03-01"]) }), /tanggal mulai tidak sah/);
    harusGagal(periksa(lamaBimbel(), { fase: f([1, "2027-03-1", "2027-03-02"]) }), /tanggal mulai tidak sah/);
    const tiga = Array.from({ length: 13 }, (_, i) => faseNomor(i + 1, `2027-0${(i % 9) + 1}-01`, `2027-0${(i % 9) + 1}-02`));
    harusGagal(periksa(lamaBimbel({ kelas: ["A"], mapel: mapel(1) }), { fase: tiga }), /Fase maksimal 12/);
  });

  test("batas pertemuan 100: 4 kelas x 5 mapel x 6 fase ditolak, 4 x 5 x 5 diterima (A-48)", () => {
    const fase = (n) => Array.from({ length: n }, (_, i) => faseNomor(i + 1, `2027-0${i + 1}-01`, `2027-0${i + 1}-10`));
    harusGagal(
      periksa(lamaBimbel(), { kelas: ["A", "B", "C", "D"], mapel: mapel(5), fase: fase(6) }),
      "Kelas x mapel x fase menghasilkan 120 pertemuan; maksimal 100. Kurangi kelas, mapel, atau fase.",
    );
    harusOk(periksa(lamaBimbel(), { kelas: ["A", "B", "C", "D"], mapel: mapel(5), fase: fase(5), berakhir: null }));
    harusOk(periksa(lamaBimbel(), { kelas: ["A", "B", "C", "D"], mapel: mapel(10), fase: fase(2), berakhir: null }));
  });

  test("daftar kosong sah untuk draf (kesiapan yang menolaknya sebelum terbit)", () => {
    harusOk(periksa(lamaBimbel(), { kelas: [], mapel: [], fase: [] }));
  });

  test("struktur dokumen lama ikut diperiksa walau tidak dikirim", () => {
    harusGagal(periksa(lamaBimbel({ kelas: ["A", "A"] }), { deskripsi: "x" }), "Kelas A muncul lebih dari sekali.");
  });
});

describe("periksaProgram: rentang poin", () => {
  for (const [kunci, [min, maks]] of Object.entries(POIN_RENTANG)) {
    test(`poin.${kunci}: ${min}..${maks} diterima; di luar rentang, desimal, dan teks ditolak`, () => {
      // berakhir dikosongkan supaya abstrakHari besar tidak tertolak oleh batas berakhir (diuji terpisah)
      const lama = lamaBimbel({ berakhir: null });
      const dengan = (nilai) => ({ poin: { ...lama.poin, [kunci]: nilai } });
      const pesan = `Poin ${kunci} harus bilangan bulat ${min} sampai ${maks}.`;
      harusOk(periksa(lama, dengan(min)));
      harusOk(periksa(lama, dengan(maks)));
      harusGagal(periksa(lama, dengan(min - 1)), pesan);
      harusGagal(periksa(lama, dengan(maks + 1)), pesan);
      harusGagal(periksa(lama, dengan(min + 0.5)), pesan);
      harusGagal(periksa(lama, dengan(String(min))), pesan);
    });
  }

  test("poin yang kurang kunci, berlebih kunci, atau bukan objek ditolak", () => {
    const { hadir: _hadir, ...kurang } = POIN_BAWAAN;
    harusGagal(periksa(lamaBimbel(), { poin: kurang }), "Poin hadir harus bilangan bulat 0 sampai 100.");
    harusGagal(periksa(lamaBimbel(), { poin: { ...POIN_BAWAAN, ekstra: 1 } }), /ekstra: kunci tidak dikenal/);
    harusGagal(periksa(lamaBimbel(), { poin: 5 }), "Pengaturan poin tidak sah.");
    harusGagal(periksa(lamaBimbel(), { poin: [] }), "Pengaturan poin tidak sah.");
  });

  test("seminar tanpa poin sah", () => {
    harusOk(periksa(lamaSeminar(), { tempat: "Aula" }));
  });
});

describe("periksaProgram: kuota (A-04, A-58)", () => {
  test("pesan kuota", () => {
    assert.equal(PESAN_KUOTA, "Kuota peserta harus bilangan bulat 1 sampai 300.");
  });

  test("bimbel draf: null dan 0 sah; 0 disimpan sebagai null supaya dokumen tetap sah", () => {
    const h0 = harusOk(periksa(lamaBimbel(), { kuota: 0 }));
    assert.equal(h0.dokumenBaru.kuota, null);
    assert.deepEqual(h0.tulis, { kuota: null });
    assert.deepEqual(periksaBentukDokumen("program", h0.dokumenBaru), []);
    const hn = harusOk(periksa(lamaBimbel(), { kuota: null }));
    assert.equal(hn.dokumenBaru.kuota, null);
    assert.deepEqual(hn.tulis, { kuota: null });
  });

  test("bimbel: 1 dan 300 sah; 301, -1, desimal, dan teks ditolak pada status apa pun", () => {
    for (const status of ["draf", "terbit"]) {
      const lama = lamaBimbel({ status });
      harusOk(periksa(lama, { kuota: 1 }));
      harusOk(periksa(lama, { kuota: 300 }));
      for (const salah of [301, -1, 1.5, "10", 1000]) harusGagal(periksa(lama, { kuota: salah }), PESAN_KUOTA);
    }
  });

  test("bimbel menuju terbit: kuota null atau 0 ditolak, 1..300 diterima", () => {
    const lama = lamaBimbel({ kuota: null });
    harusGagal(periksa(lama, { status: "terbit" }), diLangkahPendaftaran(PESAN_KUOTA));
    harusGagal(periksa(lama, { status: "terbit", kuota: 0 }), PESAN_KUOTA);
    harusGagal(periksa(lama, { status: "terbit", kuota: null }), PESAN_KUOTA);
    harusOk(periksa(lama, { status: "terbit", kuota: 1 }));
    harusOk(periksa(lama, { status: "terbit", kuota: 300 }));
  });

  test("bimbel yang sudah terbit tidak boleh dikosongkan kuotanya", () => {
    const lama = lamaBimbel({ status: "terbit", kuota: 200 });
    harusGagal(periksa(lama, { kuota: null }), PESAN_KUOTA);
    harusGagal(periksa(lama, { kuota: 0 }), PESAN_KUOTA);
    harusOk(periksa(lama, { deskripsi: "x" }));
  });

  test("dokumen bimbel lama yang berkuota 0 (dibuat klien lama) tetap bisa diubah selama draf", () => {
    const h = harusOk(periksa(lamaBimbel({ kuota: 0 }), { deskripsi: "x" }));
    assert.equal(h.dokumenBaru.kuota, null);
    assert.deepEqual(h.tulis, { deskripsi: "x" });
    harusGagal(periksa(lamaBimbel({ kuota: 0 }), { status: "terbit" }), diLangkahPendaftaran(PESAN_KUOTA));
  });

  test("seminar: 0 (tanpa batas), 1000, dan null sah; negatif ditolak", () => {
    harusOk(periksa(lamaSeminar(), { kuota: 0 }));
    harusOk(periksa(lamaSeminar(), { kuota: 1000 }));
    harusOk(periksa(lamaSeminar(), { kuota: null }));
    assert.equal(periksa(lamaSeminar(), { kuota: 0 }).dokumenBaru.kuota, 0, "seminar menyimpan 0");
    assert.equal(periksa(lamaSeminar(), { kuota: -1 }).ok, false);
    harusOk(periksa(lamaSeminar({ status: "draf" }), { status: "terbit" }));
  });

  test("kuota staf di luar 1..300 ditolak oleh bentuk dokumen", () => {
    const lama = lamaBimbel();
    const dengan = (peran, kuota) => ({ pendaftaran: { ...pendaftaranMs(), [peran]: { ...pendaftaranMs()[peran], kuota } } });
    for (const peran of ["tentor", "fasilitator"]) {
      harusOk(periksa(lama, dengan(peran, 1)));
      harusOk(periksa(lama, dengan(peran, 300)));
      harusOk(periksa(lama, dengan(peran, null)));
      assert.equal(periksa(lama, dengan(peran, 0)).ok, false);
      assert.equal(periksa(lama, dengan(peran, 301)).ok, false);
    }
  });

  for (const peran of ["tentor", "fasilitator"]) {
    test(`${peran}: saat terbit kuotanya wajib bila buka dan tutupnya terisi (A-209)`, () => {
      const dengan = (ubah) => ({ ...pendaftaranMs(), [peran]: { ...pendaftaranMs()[peran], ...ubah } });
      assert.equal(pesanKuota(peran), `Kuota ${peran} harus bilangan bulat 1 sampai 300.`);
      const kosong = dengan({ kuota: null });
      harusGagal(periksa(lamaBimbel(), { status: "terbit", pendaftaran: kosong }), pesanKuota(peran));
      harusGagal(periksa(lamaBimbel({ status: "terbit" }), { pendaftaran: kosong }), pesanKuota(peran));
      harusGagal(periksa(lamaBimbel({ status: "terbit", pendaftaran: kosong }), { deskripsi: "x" }), diLangkahPendaftaran(pesanKuota(peran)));
      harusOk(periksa(lamaBimbel(), { pendaftaran: kosong }), "draf");
      harusOk(periksa(lamaBimbel({ status: "terbit", pendaftaran: kosong }), { status: "draf" }), "kembali ke draf");
      // Pendaftaran yang memang tidak dibuka tidak perlu kuota.
      for (const tanpaPeriode of [{ buka: null, tutup: null }, { buka: null }, { tutup: null }]) {
        harusOk(periksa(lamaBimbel(), { status: "terbit", pendaftaran: dengan({ ...tanpaPeriode, kuota: null }) }), JSON.stringify(tanpaPeriode));
      }
    });
  }
});

describe("periksaProgram: isian Pendaftaran yang kurang menahan simpanan langkah lain (A-216)", () => {
  const tanpa = (peran, ubah) => ({ ...pendaftaranMs(), [peran]: { ...pendaftaranMs()[peran], ...ubah } });
  const LANGKAH_POIN = { poin: { ...POIN_BAWAAN, hadir: 15 } };

  test("pesannya menyebut langkah Pendaftaran, karena layar yang disimpan tidak punya kolomnya", () => {
    harusGagal(periksa(lamaBimbel({ status: "terbit", kuota: null }), LANGKAH_POIN), "Kuota peserta harus bilangan bulat 1 sampai 300. Isi dulu di langkah Pendaftaran.");
    for (const peran of ["tentor", "fasilitator"]) {
      harusGagal(
        periksa(lamaBimbel({ status: "terbit", pendaftaran: tanpa(peran, { kuota: null }) }), LANGKAH_POIN),
        `Kuota ${peran} harus bilangan bulat 1 sampai 300. Isi dulu di langkah Pendaftaran.`,
      );
    }
    for (const peran of ["peserta", "tentor", "fasilitator"]) {
      harusGagal(
        periksa(lamaBimbel({ status: "terbit", pendaftaran: tanpa(peran, { jenjang: [] }) }), LANGKAH_POIN),
        `Centang status yang boleh mendaftar sebagai ${peran} sebelum program diterbitkan. Isi dulu di langkah Pendaftaran.`,
      );
    }
  });

  test("simpanan langkah Pendaftaran sendiri tidak disuruh ke langkah yang sedang dibuka", () => {
    const terbit = lamaBimbel({ status: "terbit" });
    harusGagal(periksa(terbit, { kuota: null, pendaftaran: pendaftaranMs() }), PESAN_KUOTA);
    harusGagal(periksa(terbit, { kuota: 30, pendaftaran: tanpa("tentor", { kuota: null }) }), pesanKuota("tentor"));
    harusGagal(periksa(terbit, { kuota: 30, pendaftaran: tanpa("tentor", { jenjang: [] }) }), pesanJenjangKosong("tentor"));
  });
});

describe("periksaProgram: kuota di bawah jumlah pendaftar yang sudah ada (A-209)", () => {
  const terbit = (ubah = {}) => lamaBimbel({ status: "terbit", kuota: 30, jumlahPendaftar: 5, jumlahTentor: 0, jumlahFasilitator: 0, ...ubah });
  const pesan = (peran, kuota, terisi) => `Kuota ${peran} ${kuota}, padahal sudah ada ${terisi} pendaftar. Pendaftaran ${peran} tertutup sampai kuotanya dinaikkan.`;

  test("peserta: tersimpan dengan satu peringatan; tepat sama atau lebih tanpa peringatan", () => {
    const h = harusOk(periksa(terbit(), { kuota: 2 }));
    assert.deepEqual(h.peringatan, [pesan("peserta", 2, 5)]);
    assert.deepEqual(h.tulis, { kuota: 2 });
    for (const kuota of [5, 6, 300]) assert.deepEqual(harusOk(periksa(terbit(), { kuota })).peringatan, [], String(kuota));
  });

  test("kuota yang tidak berubah tidak mengulang peringatannya", () => {
    assert.deepEqual(harusOk(periksa(terbit({ kuota: 2 }), { kuota: 2 })).peringatan, []);
    assert.deepEqual(harusOk(periksa(terbit({ kuota: 2 }), { deskripsi: "x" })).peringatan, []);
  });

  for (const [peran, penghitung] of [["tentor", "jumlahTentor"], ["fasilitator", "jumlahFasilitator"]]) {
    test(`${peran} memakai penghitungnya sendiri`, () => {
      const pendaftaran = { ...pendaftaranMs(), [peran]: { ...pendaftaranMs()[peran], kuota: 3 } };
      assert.deepEqual(harusOk(periksa(terbit({ [penghitung]: 4 }), { pendaftaran })).peringatan, [pesan(peran, 3, 4)]);
      assert.deepEqual(harusOk(periksa(terbit({ jumlahPendaftar: 99 }), { pendaftaran })).peringatan, []);
    });
  }

  test("seminar: kuota 0 atau kosong berarti tanpa batas; penghitung yang hilang dibaca 0; program baru tanpa peringatan", () => {
    const seminar = lamaSeminar({ kuota: 100, jumlahPendaftar: 40 });
    assert.deepEqual(harusOk(periksa(seminar, { kuota: 0 })).peringatan, []);
    assert.deepEqual(harusOk(periksa(seminar, { kuota: null })).peringatan, []);
    assert.deepEqual(harusOk(periksa(seminar, { kuota: 10 })).peringatan, [pesan("peserta", 10, 40)]);
    assert.deepEqual(harusOk(periksa(terbit({ jumlahPendaftar: undefined }), { kuota: 1 })).peringatan, []);
    assert.deepEqual(harusOk(buat("bimbel", { judul: "X", kuota: 1 })).peringatan, []);
  });
});

describe("periksaProgram: batas berakhir (A-11, A-50)", () => {
  test("tepat di batas diterima; satu milidetik kurang ditolak dengan tanggal WIB", () => {
    harusOk(periksa(lamaBimbel(), { berakhir: BATAS_BERAKHIR }));
    harusGagal(periksa(lamaBimbel(), { berakhir: BATAS_BERAKHIR - 1 }), "Tanggal berakhir harus minimal 25 April 2027.");
    harusGagal(periksa(lamaBimbel(), { berakhir: Date.parse("2027-03-01T00:00:00Z") }), "Tanggal berakhir harus minimal 25 April 2027.");
  });

  test("batas = akhir fase terakhir (23:59 WIB) + max(7, abstrakHari) hari", () => {
    assert.equal(BATAS_BERAKHIR, akhirFaseMs("2027-04-11") + 14 * MS_HARI);
    assert.equal(BATAS_BERAKHIR, Date.parse("2027-04-25T16:59:00Z"));
  });

  test("abstrakHari 30 menggeser batas; abstrakHari 3 tetap memakai 7 hari", () => {
    const lama = lamaBimbel({ berakhir: stempel("2027-05-11T16:59:00Z"), poin: { ...POIN_BAWAAN, abstrakHari: 30 } });
    harusOk(periksa(lama, { deskripsi: "x" }));
    harusGagal(periksa(lama, { berakhir: Date.parse("2027-05-11T16:58:59Z") }), "Tanggal berakhir harus minimal 11 Mei 2027.");
    const tujuh = Date.parse("2027-04-18T16:59:00Z");
    harusOk(periksa(lamaBimbel({ berakhir: stempel("2027-04-18T16:59:00Z") }), { poin: { ...POIN_BAWAAN, abstrakHari: 3 } }));
    harusGagal(periksa(lamaBimbel(), { berakhir: tujuh - 1, poin: { ...POIN_BAWAAN, abstrakHari: 3 } }), "Tanggal berakhir harus minimal 18 April 2027.");
    harusOk(periksa(lamaBimbel(), { berakhir: tujuh, poin: { ...POIN_BAWAAN, abstrakHari: 3 } }));
  });

  test("menaikkan abstrakHari tanpa berakhir baru: tanggal buatan admin yang jadi terlalu awal ditolak, dan pesannya menunjuk langkah Info", () => {
    harusGagal(periksa(lamaBimbel(), { poin: { ...POIN_BAWAAN, abstrakHari: 30 } }), "Tanggal berakhir harus minimal 11 Mei 2027. Ubah dulu di langkah Info.");
  });

  test("berakhir null sah; tanpa fase tidak diperiksa", () => {
    harusOk(periksa(lamaBimbel(), { berakhir: null }));
    harusOk(periksa(lamaBimbel({ fase: [], berakhir: null }), { berakhir: 5 }));
  });

  test("berakhir yang tersimpan di bawah batas ikut ditolak saat ubah kolom lain", () => {
    harusGagal(periksa(lamaBimbel({ berakhir: stempel("2027-04-01T00:00:00Z") }), { deskripsi: "x" }), "Tanggal berakhir harus minimal 25 April 2027. Ubah dulu di langkah Info.");
  });
});

describe("periksaProgram: perubahan fase menyentuh berakhir (A-11, A-64)", () => {
  const faseDengan = (selesai3) => FASE_3.map((f, i) => (i === 2 ? { ...f, selesai: selesai3 } : { ...f }));

  test("berakhir sama dengan bawaan lama: dihitung ulang, dan admin diberi tahu tanggal barunya", () => {
    const lama = lamaBimbel({ berakhir: stempel("2027-04-25T16:59:00Z") });
    const h = harusOk(periksa(lama, { fase: faseDengan("2027-04-18") }));
    const baru = batasBerakhirMinimalMs("2027-04-18", 14);
    assert.equal(baru, Date.parse("2027-05-02T16:59:00Z"));
    assert.equal(h.dokumenBaru.berakhir, baru);
    assert.equal(h.tulis.berakhir, baru);
    assert.deepEqual(h.peringatan, ["Tanggal berakhir ikut berubah menjadi 2 Mei 2027."]);
  });

  test("fase dimajukan: berakhir bawaan ikut maju", () => {
    const lama = lamaBimbel({ berakhir: stempel("2027-04-25T16:59:00Z") });
    const h = harusOk(periksa(lama, { fase: faseDengan("2027-04-04") }));
    assert.equal(h.dokumenBaru.berakhir, batasBerakhirMinimalMs("2027-04-04", 14));
  });

  test("bawaan lama dihitung dengan poin lama dan bawaan baru dengan poin baru (keduanya diubah sekaligus)", () => {
    const lama = lamaBimbel({ berakhir: stempel("2027-04-25T16:59:00Z") });
    const h = harusOk(periksa(lama, { fase: faseDengan("2027-04-18"), poin: { ...POIN_BAWAAN, abstrakHari: 30 } }));
    assert.equal(h.dokumenBaru.berakhir, batasBerakhirMinimalMs("2027-04-18", 30));
  });

  test("berakhir diubah admin dan masih sah: dibiarkan dan keluar peringatan dengan tanggalnya", () => {
    // fixture: berakhir 2027-04-26 00:00 UTC = 07:00 WIB 2027-04-26 (bukan nilai bawaan)
    const h = harusOk(periksa(lamaBimbel(), { fase: faseDengan("2027-04-04") }));
    assert.equal(h.dokumenBaru.berakhir, Date.parse("2027-04-26T00:00:00Z"));
    assert.equal("berakhir" in h.tulis, false);
    assert.deepEqual(h.peringatan, ["Tanggal fase berubah, tetapi tanggal berakhir tetap 26 April 2027. Periksa kembali."]);
  });

  test("berakhir diubah admin tetapi fase dimundurkan melewati batas: ditolak, bukan peringatan", () => {
    harusGagal(periksa(lamaBimbel(), { fase: faseDengan("2027-04-30") }), "Tanggal berakhir harus minimal 14 Mei 2027. Ubah dulu di langkah Info.");
  });

  test("berakhir baru dikirim bersama fase: dipakai dan tidak dihitung ulang", () => {
    const lama = lamaBimbel({ berakhir: stempel("2027-04-25T16:59:00Z") });
    const eksplisit = Date.parse("2027-06-30T00:00:00Z");
    const h = harusOk(periksa(lama, { fase: faseDengan("2027-04-18"), berakhir: eksplisit }));
    assert.equal(h.dokumenBaru.berakhir, eksplisit);
    assert.deepEqual(h.peringatan, []);
    harusGagal(periksa(lama, { fase: faseDengan("2027-04-18"), berakhir: Date.parse("2027-04-30T00:00:00Z") }), "Tanggal berakhir harus minimal 2 Mei 2027.");
  });

  test("fase pertama kali diisi: berakhir kosong terisi bawaan", () => {
    const lama = lamaBimbel({ fase: [], berakhir: null });
    const h = harusOk(periksa(lama, { fase: FASE_3 }));
    assert.equal(h.dokumenBaru.berakhir, BATAS_BERAKHIR);
    assert.equal(h.tulis.berakhir, BATAS_BERAKHIR);
    assert.deepEqual(h.peringatan, [], "diisi pertama kali, bukan berubah");
  });

  test("fase dikosongkan: berakhir bawaan ikut kosong; berakhir buatan admin dipertahankan tanpa peringatan galat", () => {
    const sama = lamaBimbel({ berakhir: stempel("2027-04-25T16:59:00Z") });
    const h = harusOk(periksa(sama, { fase: [] }));
    assert.equal(h.dokumenBaru.berakhir, null);
    assert.equal(h.tulis.berakhir, null);
    const buatan = harusOk(periksa(lamaBimbel(), { fase: [] }));
    assert.equal(buatan.dokumenBaru.berakhir, Date.parse("2027-04-26T00:00:00Z"));
    assert.equal(buatan.peringatan.length, 1);
  });

  test("fase yang tidak mengubah tanggal selesai terakhir (ganti nama, geser fase awal) tidak menyentuh berakhir dan tanpa peringatan", () => {
    const lama = lamaBimbel();
    const ganti = FASE_3.map((f, i) => (i === 0 ? { ...f, nama: "Pekan Pertama" } : { ...f }));
    const h = harusOk(periksa(lama, { fase: ganti }));
    assert.deepEqual(h.peringatan, []);
    assert.equal("berakhir" in h.tulis, false);
    const sama = harusOk(periksa(lama, { fase: FASE_3.map((f) => ({ ...f })) }));
    assert.deepEqual(sama.peringatan, []);
  });

  test("perubahan tanpa kunci fase dan poin tidak menghitung ulang berakhir", () => {
    const lama = lamaBimbel({ berakhir: stempel("2027-04-25T16:59:00Z") });
    const h = harusOk(periksa(lama, { deskripsi: "x" }));
    assert.equal("berakhir" in h.tulis, false);
  });

  describe("masa abstrak menyentuh berakhir (A-209)", () => {
    const poin = (abstrakHari) => ({ ...POIN_BAWAAN, abstrakHari });
    const berakhirBawaan = (hari) => ({ toMillis: () => batasBerakhirMinimalMs("2027-04-11", hari) });

    test("berakhir bawaan ikut mundur saat dinaikkan dan ikut maju saat diturunkan, dengan peringatan", () => {
      for (const [dari, ke, tanggal] of [[14, 30, "11 Mei 2027"], [30, 14, "25 April 2027"]]) {
        const h = harusOk(periksa(lamaBimbel({ poin: poin(dari), berakhir: berakhirBawaan(dari) }), { poin: poin(ke) }));
        assert.equal(h.dokumenBaru.berakhir, batasBerakhirMinimalMs("2027-04-11", ke));
        assert.equal(h.tulis.berakhir, h.dokumenBaru.berakhir);
        assert.deepEqual(h.peringatan, [`Tanggal berakhir ikut berubah menjadi ${tanggal}.`]);
      }
    });

    test("berakhir buatan admin yang masih cukup dibiarkan tanpa peringatan", () => {
      const h = harusOk(periksa(lamaBimbel({ berakhir: stempel("2027-06-30T00:00:00Z") }), { poin: poin(30) }));
      assert.deepEqual([Object.keys(h.tulis), h.peringatan], [["poin"], []]);
    });

    test("poin lain yang diubah, atau masa abstrak yang batasnya tetap 7 hari, tidak menyentuh berakhir", () => {
      const lain = harusOk(periksa(lamaBimbel({ berakhir: berakhirBawaan(14) }), { poin: { ...POIN_BAWAAN, hadir: 12 } }));
      assert.deepEqual([Object.keys(lain.tulis), lain.peringatan], [["poin"], []]);
      const tujuh = harusOk(periksa(lamaBimbel({ poin: poin(3), berakhir: berakhirBawaan(3) }), { poin: poin(7) }));
      assert.deepEqual([Object.keys(tujuh.tulis), tujuh.peringatan], [["poin"], []]);
    });
  });
});

describe("periksaProgram: transisi status", () => {
  const dariTerbit = (ubah = {}) => lamaBimbel({ status: "terbit", pertemuanDibuat: true, ...ubah });

  test("draf ke terbit dan terbit ke terbit lolos bagian murni (gerbang kesiapan ada di pengendali)", () => {
    const h = harusOk(periksa(lamaBimbel(), { status: "terbit" }));
    assert.equal(h.dokumenBaru.status, "terbit");
    assert.deepEqual(h.tulis, { status: "terbit" });
    harusOk(periksa(dariTerbit(), { status: "terbit", deskripsi: "x" }));
    harusOk(periksa(lamaBimbel(), { status: "draf", deskripsi: "x" }));
  });

  describe("terbit ke draf", () => {
    test("bimbel boleh bila semua penghitung 0 atau tidak ada", () => {
      harusOk(periksa(dariTerbit({ jumlahPendaftar: 0, jumlahTentor: 0, jumlahFasilitator: 0 }), { status: "draf" }));
      const { jumlahPendaftar: _a, jumlahTentor: _b, jumlahFasilitator: _c, ...tanpa } = dariTerbit();
      harusOk(periksa(tanpa, { status: "draf" }));
    });

    for (const penghitung of ["jumlahPendaftar", "jumlahTentor", "jumlahFasilitator"]) {
      test(`bimbel ditolak bila ${penghitung} > 0`, () => {
        harusGagal(
          periksa(dariTerbit({ [penghitung]: 1 }), { status: "draf" }),
          "Program yang sudah punya pendaftar tidak bisa dikembalikan ke draf.",
          "failed-precondition",
        );
      });
    }

    test("seminar mengikuti aturan yang sama: ditolak selama punya pendaftar, boleh sesudah pendaftar terakhirnya dihapus (A-210)", () => {
      harusGagal(periksa(lamaSeminar({ jumlahPendaftar: 1 }), { status: "draf" }), "Program yang sudah punya pendaftar tidak bisa dikembalikan ke draf.", "failed-precondition");
      for (const jumlahPendaftar of [0, undefined]) {
        assert.equal(harusOk(periksa(lamaSeminar({ jumlahPendaftar }), { status: "draf" })).dokumenBaru.status, "draf");
      }
    });
  });

  describe("selesai", () => {
    const AKHIR_FASE = akhirFaseMs("2027-04-11");

    test("hanya dari terbit: draf langsung ke selesai ditolak", () => {
      harusGagal(
        periksa(lamaBimbel({ uji: true }), { status: "selesai" }, { konfirmasi: lamaBimbel().judul }),
        "Program harus diterbitkan dulu sebelum diselesaikan.",
        "failed-precondition",
      );
    });

    test("butuh konfirmasi yang sama persis dengan judul", () => {
      const lama = dariTerbit();
      const pesan = "Konfirmasi harus sama dengan judul program.";
      harusGagal(periksa(lama, { status: "selesai" }, { sekarangMs: AKHIR_FASE }), pesan);
      harusGagal(periksa(lama, { status: "selesai" }, { sekarangMs: AKHIR_FASE, konfirmasi: "" }), pesan);
      harusGagal(periksa(lama, { status: "selesai" }, { sekarangMs: AKHIR_FASE, konfirmasi: "bimbel utbk angkatan contoh" }), pesan);
      harusGagal(periksa(lama, { status: "selesai" }, { sekarangMs: AKHIR_FASE, konfirmasi: `${lama.judul} ` }), pesan);
      harusOk(periksa(lama, { status: "selesai" }, { sekarangMs: AKHIR_FASE, konfirmasi: lama.judul }));
    });

    test("konfirmasi dicocokkan dengan judul hasil gabungan", () => {
      const lama = dariTerbit();
      harusGagal(periksa(lama, { status: "selesai", judul: "Judul Baru" }, { sekarangMs: AKHIR_FASE, konfirmasi: lama.judul }), "Konfirmasi harus sama dengan judul program.");
      harusOk(periksa(lama, { status: "selesai", judul: "Judul Baru" }, { sekarangMs: AKHIR_FASE, konfirmasi: "Judul Baru" }));
    });

    test("bukan uji: sekarang harus >= akhir fase terakhir (23:59 WIB), tepat di batas diterima", () => {
      const lama = dariTerbit();
      const k = { konfirmasi: lama.judul };
      harusGagal(periksa(lama, { status: "selesai" }, { ...k, sekarangMs: SEKARANG }), PESAN_BELUM_LEWAT_FASE, "failed-precondition");
      harusGagal(periksa(lama, { status: "selesai" }, { ...k, sekarangMs: AKHIR_FASE - 1 }), PESAN_BELUM_LEWAT_FASE, "failed-precondition");
      harusOk(periksa(lama, { status: "selesai" }, { ...k, sekarangMs: AKHIR_FASE }));
      harusOk(periksa(lama, { status: "selesai" }, { ...k, sekarangMs: AKHIR_FASE + 40 * MS_HARI }));
    });

    test("pesan belum lewat fase persis kontrak", () => {
      assert.equal(
        PESAN_BELUM_LEWAT_FASE,
        "Program belum melewati fase terakhir. Bila ingin menutup lebih awal, ubah dulu tanggal selesai fase terakhir di langkah Struktur menjadi sebelum hari ini.",
      );
    });

    test("cara menutup lebih awal yang ditulis pesannya bekerja; memajukan tanggal berakhir tidak (A-210)", () => {
      const lama = dariTerbit();
      const k = { konfirmasi: lama.judul, sekarangMs: Date.parse("2027-04-01T03:00:00Z") };
      harusGagal(periksa(lama, { berakhir: k.sekarangMs }, k), "Tanggal berakhir harus minimal 25 April 2027.");
      const dimajukan = harusOk(periksa(lama, { fase: FASE_3.map((f, i) => (i === 2 ? { ...f, selesai: "2027-03-31" } : f)) }, k));
      harusOk(periksa({ ...lama, ...dimajukan.tulis }, { status: "selesai" }, k));
    });

    test("syarat fase terakhir memakai fase TERSIMPAN: mengubah fase di panggilan yang sama tidak melewatinya", () => {
      const lama = dariTerbit(); // fase terakhir tersimpan selesai 2027-04-11, jauh di depan SEKARANG (2026-11-23)
      const k = { konfirmasi: lama.judul };
      // Fase baru sudah lewat; berakhir lama (2027-04-26) tetap sah untuk fase yang lebih awal, jadi satu-satunya penghalang
      // adalah syarat selesai, dan syarat itu menilai fase yang sudah tersimpan.
      const faseLampau = [faseNomor(1, "2026-01-01", "2026-01-07")];
      harusGagal(periksa(lama, { status: "selesai", fase: faseLampau }, k), PESAN_BELUM_LEWAT_FASE, "failed-precondition");
      // Fase diperpendek lebih dulu (panggilan terpisah); sesudah tersimpan, selesai boleh.
      harusOk(periksa({ ...lama, fase: faseLampau }, { status: "selesai" }, k));
    });

    test("fase tersimpan yang sudah lewat tidak dihalangi fase lain di panggilan yang sama; uji tetap bebas", () => {
      const lama = dariTerbit({ fase: [faseNomor(1, "2026-01-01", "2026-01-07")], berakhir: stempel("2026-02-01T00:00:00Z") });
      const k = { konfirmasi: lama.judul };
      harusOk(periksa(lama, { status: "selesai" }, k));
      const faseDepan = [faseNomor(1, "2027-03-01", "2027-03-07")];
      harusOk(periksa(lama, { status: "selesai", fase: faseDepan, berakhir: BATAS_BERAKHIR }, k));
      const uji = dariTerbit({ uji: true });
      harusOk(periksa(uji, { status: "selesai", fase: [faseNomor(1, "2027-06-01", "2027-06-07")], berakhir: Date.parse("2027-07-30T00:00:00Z") }, { konfirmasi: uji.judul }));
    });

    test("program uji bebas dari syarat tanggal tetapi tetap butuh konfirmasi", () => {
      const lama = dariTerbit({ uji: true });
      harusOk(periksa(lama, { status: "selesai" }, { konfirmasi: lama.judul }));
      harusGagal(periksa(lama, { status: "selesai" }), "Konfirmasi harus sama dengan judul program.");
    });

    test("seminar tanpa fase: cukup konfirmasi (tidak ada fase terakhir)", () => {
      const lama = lamaSeminar();
      harusOk(periksa(lama, { status: "selesai" }, { konfirmasi: lama.judul }));
      harusGagal(periksa(lama, { status: "selesai" }), "Konfirmasi harus sama dengan judul program.");
    });

    test("terbit ke terbit tidak meminta konfirmasi", () => {
      harusOk(periksa(dariTerbit(), { deskripsi: "x" }));
    });
  });

  test("urutan kegagalan: kolom tidak sah dilaporkan sebelum aturan transisi", () => {
    harusGagal(periksa(dariTerbit({ jumlahPendaftar: 3 }), { status: "draf", kuota: 999 }), PESAN_KUOTA);
  });
});

describe("periksaProgram: perluHitungUlang (tampilNama)", () => {
  test("berubah: true; sama atau tidak dikirim: false", () => {
    const lama = lamaBimbel();
    assert.equal(harusOk(periksa(lama, { tampilNama: "lengkap" })).perluHitungUlang, true);
    assert.equal(harusOk(periksa(lama, { tampilNama: "singkat" })).perluHitungUlang, false);
    assert.equal(harusOk(periksa(lama, { deskripsi: "x" })).perluHitungUlang, false);
    const lengkap = lamaBimbel({ tampilNama: "lengkap" });
    assert.equal(harusOk(periksa(lengkap, { tampilNama: "singkat" })).perluHitungUlang, true);
    assert.equal(harusOk(periksa(lengkap, { tampilNama: "lengkap" })).perluHitungUlang, false);
  });

  test("dokumen lama tanpa tampilNama dibaca singkat", () => {
    const { tampilNama: _t, ...tanpa } = lamaBimbel();
    assert.equal(harusOk(periksa(tanpa, { tampilNama: "singkat" })).perluHitungUlang, false);
    assert.equal(harusOk(periksa(tanpa, { tampilNama: "lengkap" })).perluHitungUlang, true);
  });

  test("nilai tidak dikenal ditolak oleh bentuk dokumen", () => {
    assert.equal(periksa(lamaBimbel(), { tampilNama: "kapital" }).ok, false);
  });
});

describe("periksaProgram: dokumen lama dari klien lama", () => {
  test("tanpa dibuat dan diperbarui (buatProgram lama tidak menulis diperbarui): tetap bisa diubah", () => {
    const { dibuat: _a, diperbarui: _b, ...lama } = lamaSeminar();
    const h = harusOk(periksa(lama, { tempat: "Aula Baru" }));
    assert.equal(h.dokumenBaru.tempat, "Aula Baru");
    assert.equal(h.dokumenBaru.diperbarui, SEKARANG);
    assert.equal(h.dokumenBaru.dibuat, SEKARANG);
  });

  test("kolom asing di dokumen lama tidak ikut diperiksa dan tidak hilang dari dokumenBaru", () => {
    const h = harusOk(periksa({ ...lamaSeminar(), kolomLama: { a: 1 } }, { tempat: "x" }));
    assert.deepEqual(h.dokumenBaru.kolomLama, { a: 1 });
    assert.equal("kolomLama" in h.tulis, false);
  });

  test("seminar lama: ubah beberapa kolom sekaligus", () => {
    const h = harusOk(periksa(lamaSeminar(), { judul: "Seminar Baru", tempat: "Aula B", waktuAcara: "Minggu", kuota: 500, seleksi: "manual" }));
    assert.deepEqual(h.tulis, { judul: "Seminar Baru", tempat: "Aula B", waktuAcara: "Minggu", kuota: 500, seleksi: "manual" });
    assert.deepEqual(periksaBentukDokumen("program", h.dokumenBaru), []);
  });
});

describe("periksaProgram: pertanyaan tersimpan dari sebelum ada jenis", () => {
  /** Bentuk lama: `{id, label, wajib, maks?}` saja, tanpa jenjang. */
  const PERTANYAAN_LAMA = [{ id: "motivasi", label: "Surat motivasi", wajib: true, maks: 1000 }, { id: "qlama", label: "Asal info", wajib: false }];
  const pendaftaranLama = () => {
    const p = pendaftaranMs();
    return { ...p, peserta: { info: "", pertanyaan: PERTANYAAN_LAMA } };
  };
  const BENTUK_BARU = [
    { id: "motivasi", label: "Surat motivasi", keterangan: "", jenis: "teks", wajib: true, banyak: false, opsi: [], maks: 1000, tampilJika: null, ilustrasi: null },
    { id: "qlama", label: "Asal info", keterangan: "", jenis: "teks", wajib: false, banyak: false, opsi: [], maks: 300, tampilJika: null, ilustrasi: null },
  ];

  test("kolom lain tetap bisa disimpan tanpa menulis ulang pendaftaran", () => {
    const h = harusOk(periksa(lamaBimbel({ pendaftaran: pendaftaranLama() }), { judul: "Judul Baru" }));
    assert.deepEqual(h.tulis, { judul: "Judul Baru" });
    assert.deepEqual(h.dokumenBaru.pendaftaran.peserta.pertanyaan, BENTUK_BARU);
  });

  test("program terbit dengan pertanyaan lama bisa diselesaikan", () => {
    const lama = lamaBimbel({ status: "terbit", uji: true, pendaftaran: pendaftaranLama() });
    harusOk(periksa(lama, { status: "selesai" }, { konfirmasi: lama.judul }));
  });

  test("salinan program lama menulis bentuk baru", () => {
    const susun = susunPerubahanSalinan(lamaBimbel({ pendaftaran: pendaftaranLama() }), "Angkatan Baru", "2027-06-07");
    assert.equal(susun.ok, true);
    const h = harusOk(buat("bimbel", susun.perubahan));
    assert.deepEqual(h.dokumenBaru.pendaftaran.peserta.pertanyaan, BENTUK_BARU);
  });

  test("kiriman klien tetap wajib menyebut jenis", () => {
    harusGagal(periksa(lamaBimbel(), { pendaftaran: pendaftaranLama() }), /jenis/);
  });
});

describe("periksaProgram: bentuk dokumen sebagai jaring terakhir", () => {
  test("pertanyaan pendaftaran: lebih dari 15, id ganda, id huruf besar, dan lebih dari 5 unggahan ditolak", () => {
    const lama = lamaBimbel();
    const dengan = (pertanyaan) => ({ pendaftaran: { ...pendaftaranMs(), peserta: { info: "", pertanyaan, jenjang: ["sma"] } } });
    const butir = (id, jenis = "teks") => ({ id, label: `Pertanyaan ${id}`, jenis, wajib: false });
    const banyak = (n, jenis) => Array.from({ length: n }, (_, i) => butir(`q${i}`, jenis));
    harusOk(periksa(lama, dengan(banyak(15))));
    assert.equal(periksa(lama, dengan(banyak(16))).ok, false);
    harusOk(periksa(lama, dengan(banyak(5, "gambar"))));
    assert.equal(periksa(lama, dengan(banyak(6, "berkas"))).ok, false);
    assert.equal(periksa(lama, dengan([butir("a"), butir("a")])).ok, false);
    assert.equal(periksa(lama, dengan([butir("Asal")])).ok, false);
  });

  test("pertanyaan dinormalkan sebelum disimpan, juga untuk seminar", () => {
    const pendaftaran = pendaftaranKosong();
    pendaftaran.peserta = {
      info: "",
      jenjang: ["sma"],
      pertanyaan: [{ id: "asal", label: "  Asal  ", jenis: "teks", wajib: false }],
    };
    for (const lama of [lamaSeminar(), lamaBimbel()]) {
      const h = harusOk(periksa(lama, { pendaftaran }));
      assert.deepEqual(h.tulis.pendaftaran.peserta.pertanyaan[0], {
        id: "asal",
        label: "Asal",
        keterangan: "",
        jenis: "teks",
        wajib: false,
        banyak: false,
        opsi: [],
        maks: BATAS.kabarTeksBawaan,
        tampilJika: null,
        ilustrasi: null,
      });
    }
  });

  test("teks terlalu panjang dan enum asing ditolak", () => {
    assert.equal(periksa(lamaBimbel(), { deskripsi: "x".repeat(BATAS.deskripsiMaks + 1) }).ok, false);
    assert.equal(periksa(lamaBimbel(), { seleksi: "acak" }).ok, false);
    assert.equal(periksa(lamaBimbel(), { panduan: { peserta: "x".repeat(BATAS.panduanMaks + 1), tentor: "", fasilitator: "" } }).ok, false);
  });
});

describe("petakanWaktuProgram", () => {
  test("mengubah kolom waktu tingkat atas dan buka/tutup staf; kolom lain tetap", () => {
    const d = lamaBimbel({ rekamanDiturunkan: stempel("2028-05-01T00:00:00Z") });
    const hasil = petakanWaktuProgram(d, (v) => (v === null ? null : `T:${v.toMillis()}`));
    assert.equal(hasil.buka, `T:${Date.parse("2027-01-05T01:00:00Z")}`);
    assert.equal(hasil.berakhir, `T:${Date.parse("2027-04-26T00:00:00Z")}`);
    assert.equal(hasil.rekamanDiturunkan, `T:${Date.parse("2028-05-01T00:00:00Z")}`);
    assert.equal(hasil.dibuat, `T:${Date.parse("2027-01-02T03:00:00Z")}`);
    assert.equal(hasil.pendaftaran.tentor.buka, `T:${Date.parse("2027-01-05T01:00:00Z")}`);
    assert.equal(hasil.pendaftaran.fasilitator.tutup, `T:${Date.parse("2027-02-20T16:59:00Z")}`);
    assert.equal(hasil.judul, d.judul);
    assert.equal(hasil.kuota, d.kuota);
    assert.deepEqual(hasil.fase, d.fase);
    assert.equal(hasil.pendaftaran.peserta, d.pendaftaran.peserta);
    assert.equal(hasil.pendaftaran.tentor.kuota, d.pendaftaran.tentor.kuota);
  });

  test("null dikirim ke fungsi pengubah; kolom yang absen tidak dibuat; tidak mengubah masukan", () => {
    const panggilan = [];
    const d = bekukan({ judul: "x", buka: null, pendaftaran: { peserta: { info: "" }, tentor: { buka: null, tutup: 5 } } });
    const hasil = petakanWaktuProgram(d, (v) => {
      panggilan.push(v);
      return v === null ? null : v + 1;
    });
    assert.deepEqual(panggilan.sort(), [5, null, null].sort());
    assert.equal(hasil.buka, null);
    assert.equal(hasil.pendaftaran.tentor.tutup, 6);
    assert.equal("berakhir" in hasil, false);
    assert.equal("fasilitator" in hasil.pendaftaran, false);
    assert.equal(d.pendaftaran.tentor.tutup, 5);
  });

  test("pendaftaran yang bukan objek dibiarkan", () => {
    const hasil = petakanWaktuProgram({ pendaftaran: "rusak", buka: 1 }, (v) => v);
    assert.equal(hasil.pendaftaran, "rusak");
  });
});

describe("berakhirBawaanMs dan tanggalWibDariMs", () => {
  test("berakhirBawaanMs: null tanpa fase sah; batas minimal dengan abstrakHari dari poin", () => {
    assert.equal(berakhirBawaanMs([], POIN_BAWAAN), null);
    assert.equal(berakhirBawaanMs(undefined, POIN_BAWAAN), null);
    assert.equal(berakhirBawaanMs("x", POIN_BAWAAN), null);
    assert.equal(berakhirBawaanMs([{ no: 1, nama: "F", mulai: "2027-03-01", selesai: "2027-02-30" }], POIN_BAWAAN), null);
    assert.equal(berakhirBawaanMs(FASE_3, POIN_BAWAAN), BATAS_BERAKHIR);
    assert.equal(berakhirBawaanMs(FASE_3, { ...POIN_BAWAAN, abstrakHari: 30 }), batasBerakhirMinimalMs("2027-04-11", 30));
    assert.equal(berakhirBawaanMs(FASE_3, { ...POIN_BAWAAN, abstrakHari: 3 }), batasBerakhirMinimalMs("2027-04-11", 7));
  });

  test("abstrakHari di luar rentang atau bukan bilangan bulat memakai bawaan 14", () => {
    for (const salah of [0, 61, 1.5, "30", null]) {
      assert.equal(berakhirBawaanMs(FASE_3, { ...POIN_BAWAAN, abstrakHari: salah }), BATAS_BERAKHIR, String(salah));
    }
    assert.equal(berakhirBawaanMs(FASE_3, undefined), BATAS_BERAKHIR);
  });

  test("tanggalWibDariMs: pergantian hari pada 17:00 UTC (00:00 WIB)", () => {
    assert.equal(tanggalWibDariMs(Date.parse("2027-04-25T16:59:59.999Z")), "2027-04-25");
    assert.equal(tanggalWibDariMs(Date.parse("2027-04-25T17:00:00Z")), "2027-04-26");
    assert.equal(tanggalWibDariMs(awalHariWibMs("2027-12-31")), "2027-12-31");
    assert.equal(tanggalWibDariMs(awalHariWibMs("2027-12-31") - 1), "2027-12-30");
  });
});

describe("peringatanJadwalLuarFase", () => {
  const f = (no, mulai, selesai) => ({ no, mulai, selesai });
  const lama = [f(1, "2027-03-01", "2027-03-14"), f(2, "2027-03-15", "2027-03-28")];
  const jam = (tanggal, h, m = 0) => awalHariWibMs(tanggal) + h * JAM + m * MENIT;
  const jadwal = (id, mulaiMs, selesaiMs, fase) => ({ id, mulaiMs, selesaiMs, fase });

  test("pertemuan yang tadinya di dalam rentang dan kini di luar dilaporkan sekali, ids terurut", () => {
    const baru = [f(1, "2027-03-05", "2027-03-14"), f(2, "2027-03-15", "2027-03-28")];
    const hasil = peringatanJadwalLuarFase(lama, baru, [
      jadwal("B_pu_1", jam("2027-03-02", 8), jam("2027-03-02", 10)),
      jadwal("A_pu_1", jam("2027-03-03", 8), jam("2027-03-03", 10)),
      jadwal("A_ppu_1", jam("2027-03-06", 8), jam("2027-03-06", 10)),
      jadwal("A_pu_2", jam("2027-03-16", 8), jam("2027-03-16", 10)),
    ]);
    assert.deepEqual(hasil, ["2 pertemuan terjadwal di luar rentang fase yang baru: A_pu_1, B_pu_1. Jadwal tidak diubah otomatis."]);
  });

  test("tepat di tepi rentang baru masih sah (selesai 00:00 hari berikutnya)", () => {
    const baru = [f(1, "2027-03-05", "2027-03-10"), f(2, "2027-03-15", "2027-03-28")];
    assert.deepEqual(peringatanJadwalLuarFase(lama, baru, [jadwal("A_pu_1", jam("2027-03-05", 0), jam("2027-03-05", 2))]), []);
    assert.deepEqual(peringatanJadwalLuarFase(lama, baru, [jadwal("A_pu_1", jam("2027-03-10", 22), awalHariWibMs("2027-03-11"))]), []);
    assert.equal(peringatanJadwalLuarFase(lama, baru, [jadwal("A_pu_1", jam("2027-03-04", 23), jam("2027-03-05", 1))]).length, 1);
  });

  test("tidak dilaporkan: belum berjadwal, sudah di luar rentang sebelumnya, fase tidak ada lagi, fase tidak berubah", () => {
    const baru = [f(1, "2027-03-05", "2027-03-14")];
    assert.deepEqual(peringatanJadwalLuarFase(lama, baru, [jadwal("A_pu_1", null, null)]), []);
    assert.deepEqual(peringatanJadwalLuarFase(lama, baru, [jadwal("A_pu_1", jam("2027-02-20", 8), jam("2027-02-20", 10))]), [], "sudah di luar sebelumnya");
    assert.deepEqual(peringatanJadwalLuarFase(lama, baru, [jadwal("A_pu_2", jam("2027-03-16", 8), jam("2027-03-16", 10))]), [], "fase 2 sudah tiada");
    assert.deepEqual(peringatanJadwalLuarFase(lama, lama, [jadwal("A_pu_1", jam("2027-03-02", 8), jam("2027-03-02", 10))]), []);
    assert.deepEqual(peringatanJadwalLuarFase(lama, baru, []), []);
  });

  test("nomor fase dibaca dari id bila tidak diberikan; id tak dikenal dilewati", () => {
    const baru = [f(1, "2027-03-05", "2027-03-14"), f(2, "2027-03-15", "2027-03-28")];
    const hasil = peringatanJadwalLuarFase(lama, baru, [
      { id: "A_pu_1", mulaiMs: jam("2027-03-02", 8), selesaiMs: jam("2027-03-02", 10) },
      { id: "rusak", mulaiMs: jam("2027-03-02", 8), selesaiMs: jam("2027-03-02", 10) },
    ]);
    assert.equal(hasil.length, 1);
    assert.match(hasil[0], /^1 pertemuan terjadwal di luar rentang fase yang baru: A_pu_1\./);
  });

  test("lebih dari 5 id diringkas dan pesan tetap muat di skema keluaran", () => {
    const baru = [f(1, "2027-03-10", "2027-03-14"), f(2, "2027-03-15", "2027-03-28")];
    const daftar = ["A", "B", "C", "D"].flatMap((k) => ["pu", "ppu", "pbm"].map((m) => jadwal(`${k}_${m}_1`, jam("2027-03-02", 8), jam("2027-03-02", 10))));
    const hasil = peringatanJadwalLuarFase(lama, baru, daftar);
    assert.equal(hasil.length, 1);
    assert.match(hasil[0], /^12 pertemuan terjadwal di luar rentang fase yang baru: A_pbm_1, A_ppu_1, A_pu_1, B_pbm_1, B_ppu_1 dan 7 lainnya\./);
    assert.ok(hasil[0].length <= 500);
    assert.deepEqual(periksaKeluaran("kelolaProgram", { programId: "p1", peringatan: hasil }, "simpan"), []);
  });
});

describe("susunPerubahanSalinan", () => {
  const SUMBER = () => lamaBimbel({ jumlahPendaftar: 9, jumlahTentor: 3, jumlahFasilitator: 3, uji: true, status: "selesai", pertemuanDibuat: true, dibuatOleh: "uid-lama" });

  test("tanggal fase bergeser sebesar selisih hari kalender (98 hari ke 2027-06-07)", () => {
    const h = susunPerubahanSalinan(SUMBER(), "Angkatan Baru", "2027-06-07");
    assert.equal(h.ok, true);
    assert.equal(h.selisihHari, 98);
    assert.deepEqual(h.perubahan.fase, [
      faseNomor(1, "2027-06-07", "2027-06-20"),
      faseNomor(2, "2027-06-21", "2027-07-04"),
      faseNomor(3, "2027-07-05", "2027-07-18"),
    ]);
  });

  test("semua waktu digeser tepat selisih hari x 86400000 ms (buka, tutup, berakhir, buka/tutup staf)", () => {
    const geser = 98 * MS_HARI;
    const sumber = SUMBER();
    const h = susunPerubahanSalinan(sumber, "Baru", "2027-06-07");
    const p = h.perubahan;
    assert.equal(p.buka, Date.parse("2027-01-05T01:00:00Z") + geser);
    assert.equal(p.tutup, Date.parse("2027-02-20T16:59:00Z") + geser);
    assert.equal(p.berakhir, Date.parse("2027-04-26T00:00:00Z") + geser);
    for (const peran of ["tentor", "fasilitator"]) {
      assert.equal(p.pendaftaran[peran].buka, Date.parse("2027-01-05T01:00:00Z") + geser);
      assert.equal(p.pendaftaran[peran].tutup, Date.parse("2027-02-20T16:59:00Z") + geser);
      assert.equal(p.pendaftaran[peran].kuota, 14);
      assert.equal(p.pendaftaran[peran].info, sumber.pendaftaran[peran].info);
    }
    assert.deepEqual(p.pendaftaran.peserta, sumber.pendaftaran.peserta);
    assert.deepEqual(p.pendaftaran.peserta.pertanyaan[0], { id: "asal", label: "Dari mana kamu tahu program ini?", jenis: "teks", wajib: false, maks: 300 });
  });

  test("jam dinding WIB tetap: pukul 08:00 WIB tetap 08:00 WIB setelah digeser", () => {
    const geser = 98 * MS_HARI;
    const mulai = awalHariWibMs("2027-03-01") + 8 * JAM;
    const baru = mulai + geser;
    assert.equal(tanggalWibDariMs(baru), "2027-06-07");
    assert.equal((baru + 7 * JAM) % MS_HARI, 8 * JAM);
  });

  test("menyalin isi konfigurasi dan tidak membawa penghitung, status, uji, penanda, atau pelaku", () => {
    const sumber = SUMBER();
    const { perubahan } = susunPerubahanSalinan(sumber, "Baru", "2027-06-07");
    assert.equal(perubahan.judul, "Baru");
    for (const k of ["deskripsi", "kelas", "mapel", "kuota", "seleksi", "panduan", "poin", "tampilNama"]) {
      assert.deepEqual(perubahan[k], sumber[k], k);
    }
    for (const k of ["jumlahPendaftar", "jumlahTentor", "jumlahFasilitator", "status", "uji", "pertemuanDibuat", "dibuatOleh", "diperbaruiOleh", "dibuat", "diperbarui", "waktuAcara", "tempat", "rekamanDiturunkan", "dataDihapus"]) {
      assert.equal(k in perubahan, false, `${k} tidak boleh ikut`);
    }
  });

  test("templat nomor sertifikat tidak ikut: nomornya memuat angkatan dan tahun program lama (A-210)", () => {
    const { perubahan } = susunPerubahanSalinan({ ...SUMBER(), sertifikat: { templatNomor: "{n}/KK/UTBK/2027", terbuka: true } }, "Baru", "2027-06-07");
    assert.equal("sertifikat" in perubahan, false);
    assert.equal("sertifikat" in harusOk(buat("bimbel", perubahan)).dokumenBaru, false);
  });

  test("hasilnya lolos periksaProgram sebagai program baru: draf, penghitung 0, uji dari parameter, berakhir minimal terpenuhi", () => {
    const { perubahan } = susunPerubahanSalinan(SUMBER(), "Baru", "2027-06-07");
    const h = harusOk(buat("bimbel", perubahan, { uji: false }));
    const d = h.dokumenBaru;
    assert.equal(d.status, "draf");
    assert.equal(d.uji, false);
    assert.deepEqual([d.jumlahPendaftar, d.jumlahTentor, d.jumlahFasilitator], [0, 0, 0]);
    assert.equal(d.pertemuanDibuat, false);
    assert.equal(d.berakhir, Date.parse("2027-04-26T00:00:00Z") + 98 * MS_HARI);
    assert.ok(d.berakhir >= batasBerakhirMinimalMs("2027-07-18", 14));
    assert.deepEqual(periksaBentukDokumen("program", d), []);
    assert.equal(harusOk(buat("bimbel", perubahan, { uji: true })).dokumenBaru.uji, true);
  });

  test("selisih nol dan selisih negatif (menyalin ke tanggal yang lebih awal)", () => {
    const nol = susunPerubahanSalinan(SUMBER(), "Baru", "2027-03-01");
    assert.equal(nol.selisihHari, 0);
    assert.deepEqual(nol.perubahan.fase, FASE_3);
    assert.equal(nol.perubahan.buka, Date.parse("2027-01-05T01:00:00Z"));
    const mundur = susunPerubahanSalinan(SUMBER(), "Baru", "2027-02-01");
    assert.equal(mundur.selisihHari, -28);
    assert.equal(mundur.perubahan.fase[0].mulai, "2027-02-01");
    assert.equal(mundur.perubahan.berakhir, Date.parse("2027-04-26T00:00:00Z") - 28 * MS_HARI);
    harusOk(buat("bimbel", mundur.perubahan));
  });

  test("selisih melintasi tahun kabisat dan akhir bulan dihitung dalam hari kalender", () => {
    const sumber = lamaBimbel({ fase: [faseNomor(1, "2027-12-20", "2028-01-02")], berakhir: stempel("2028-02-01T00:00:00Z") });
    const h = susunPerubahanSalinan(sumber, "Baru", "2028-02-28");
    assert.equal(h.selisihHari, 70);
    assert.deepEqual(h.perubahan.fase, [faseNomor(1, "2028-02-28", "2028-03-12")]);
  });

  test("sumber dengan Timestamp tiruan dan dengan milidetik sama hasilnya; sumber tidak diubah", () => {
    const stempelan = SUMBER();
    const angka = petakanWaktuProgram(stempelan, (v) => (v === null ? null : v.toMillis()));
    assert.deepEqual(susunPerubahanSalinan(angka, "Baru", "2027-06-07"), susunPerubahanSalinan(stempelan, "Baru", "2027-06-07"));
    susunPerubahanSalinan(bekukan(SUMBER()), "Baru", "2027-06-07");
  });

  test("berakhir kosong di sumber tidak disalin; periksaProgram mengisi bawaan dari fase baru", () => {
    const { perubahan } = susunPerubahanSalinan(lamaBimbel({ berakhir: null }), "Baru", "2027-06-07");
    assert.equal("berakhir" in perubahan, false);
    const h = harusOk(buat("bimbel", perubahan));
    assert.equal(h.dokumenBaru.berakhir, batasBerakhirMinimalMs("2027-07-18", 14));
  });

  test("galat: tanpa fase (seminar atau draf kosong), tanggal baru tidak sah, fase sumber rusak", () => {
    const tanpaFase = "Program sumber belum punya fase, jadi tanggalnya tidak bisa digeser.";
    assert.deepEqual(susunPerubahanSalinan(lamaSeminar(), "Baru", "2027-06-07"), { ok: false, galat: tanpaFase });
    assert.deepEqual(susunPerubahanSalinan(lamaBimbel({ fase: [] }), "Baru", "2027-06-07"), { ok: false, galat: tanpaFase });
    assert.deepEqual(susunPerubahanSalinan({ judul: "x" }, "Baru", "2027-06-07"), { ok: false, galat: tanpaFase });
    assert.deepEqual(susunPerubahanSalinan(SUMBER(), "Baru", "2027-02-30"), { ok: false, galat: "Tanggal mulai fase 1 yang baru tidak sah." });
    assert.deepEqual(susunPerubahanSalinan(SUMBER(), "Baru", "7 Juni 2027"), { ok: false, galat: "Tanggal mulai fase 1 yang baru tidak sah." });
    const rusak = lamaBimbel({ fase: [faseNomor(1, "bukan-tanggal", "2027-03-14")] });
    assert.deepEqual(susunPerubahanSalinan(rusak, "Baru", "2027-06-07"), { ok: false, galat: "Tanggal mulai fase 1 program sumber tidak sah." });
    const rusakKedua = lamaBimbel({ fase: [faseNomor(1, "2027-03-01", "2027-03-14"), faseNomor(2, "2027-03-15", "2027-13-40")] });
    assert.deepEqual(susunPerubahanSalinan(rusakKedua, "Baru", "2027-06-07"), { ok: false, galat: "Program sumber memuat fase dengan tanggal yang tidak sah." });
  });

  test("tanggal yang melewati jangkauan setelah digeser ditolak sebagai masukan salah, bukan melempar", () => {
    const salah = { ok: false, galat: PESAN_SALINAN_TERLALU_JAUH, kode: "invalid-argument" };
    // fase bergeser melewati tahun 9999 (tanggal teks tidak sah) dan waktu melewati batas Timestamp
    assert.deepEqual(susunPerubahanSalinan(SUMBER(), "Baru", "9999-12-20"), salah);
    // fase tetap sah, tetapi buka/tutup/berakhir (di luar fase) melewati batas atas Timestamp
    const fasePendek = lamaBimbel({ fase: [faseNomor(1, "2027-03-01", "2027-03-02")], buka: stempel("2027-01-05T01:00:00Z"), berakhir: stempel("2027-12-30T00:00:00Z") });
    assert.deepEqual(susunPerubahanSalinan(fasePendek, "Baru", "9999-12-29"), salah);
    // ke masa lalu sebelum tahun 1970: waktu menjadi negatif
    assert.deepEqual(susunPerubahanSalinan(SUMBER(), "Baru", "1960-01-01"), salah);
    // tahun di bawah 100 sudah ditolak sebagai tanggal tidak sah
    assert.deepEqual(susunPerubahanSalinan(SUMBER(), "Baru", "0001-01-01"), { ok: false, galat: "Tanggal mulai fase 1 yang baru tidak sah." });
    // masih di dalam jangkauan: lolos susun dan lolos periksaProgram
    const ok = susunPerubahanSalinan(SUMBER(), "Baru", "2100-01-01");
    assert.equal(ok.ok, true);
    harusOk(buat("bimbel", ok.perubahan));
  });

  test("kuota 0 pada sumber bimbel lama menjadi null di salinan", () => {
    const { perubahan } = susunPerubahanSalinan(lamaBimbel({ kuota: 0 }), "Baru", "2027-06-07");
    assert.equal(harusOk(buat("bimbel", perubahan)).dokumenBaru.kuota, null);
  });
});
