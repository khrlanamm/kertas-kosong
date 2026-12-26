// Sertifikat terverifikasi (A-149 sampai A-155): keputusan murni functions/src/bimbel/sertifikat/murni.ts, validator nomor
// dan templat di skema, serta pemeriksa pengaturan sertifikat program. Perilaku dengan Firestore diuji di
// test/alur-bimbel-sertifikat.test.mjs (emulator).
import assert from "node:assert/strict";
import { describe, test } from "node:test";

import { PESAN_SERTIFIKAT_BENTUK, PESAN_SERTIFIKAT_TEMPLAT, hanyaSetelahSelesai, periksaPengaturanSertifikat } from "../../lib/bimbel/program/periksaProgram.js";
import * as M from "../../lib/bimbel/sertifikat/murni.js";
import * as S from "../../lib/bimbel/skema.js";

const waktu = (ms) => ({ toMillis: () => ms });
const SEKARANG = Date.parse("2027-05-05T03:00:00Z");

const pendaftar = (peran, lain = {}) => ({ status: "diterima", peran, ...(peran === "peserta" ? { kelas: "A" } : {}), ...lain });

describe("kode sertifikat", () => {
  test("buatKode: 12 karakter alfabet Crockford dari 8 byte, deterministik", () => {
    assert.equal(M.buatKode(new Uint8Array(8)), "000000000000");
    assert.equal(M.buatKode(new Uint8Array(8).fill(255)), "ZZZZZZZZZZZZ");
    // Bit teratas lebih dulu: 00001 00010 00011 ... 01100 lalu 4 bit sisa dibuang.
    assert.equal(M.buatKode(Uint8Array.from([8, 134, 66, 152, 232, 74, 150, 192])), "123456789ABC");
    for (let i = 0; i < 200; i++) {
      const acak = Uint8Array.from({ length: 8 }, () => Math.floor(Math.random() * 256));
      const k = M.buatKode(acak);
      assert.ok(S.kodeSertifikatValid(k), k);
      assert.match(k, new RegExp(S.POLA.kodeSertifikat));
    }
    assert.throws(() => M.buatKode(new Uint8Array(7)));
  });

  test("buatKode memakai 60 bit pertama: dua byte awal berbeda menghasilkan kode berbeda", () => {
    const a = M.buatKode(Uint8Array.from([1, 0, 0, 0, 0, 0, 0, 0]));
    const b = M.buatKode(Uint8Array.from([2, 0, 0, 0, 0, 0, 0, 0]));
    assert.notEqual(a, b);
    // 4 bit terakhir dibuang: byte terakhir 0x0F tidak mengubah kode.
    assert.equal(M.buatKode(Uint8Array.from([0, 0, 0, 0, 0, 0, 0, 0x0f])), "000000000000");
  });

  test("alfabet tanpa I, L, O, U dan cocok dengan pola", () => {
    assert.equal(S.ALFABET_KODE_SERTIFIKAT.length, 32);
    for (const c of "ILOU") assert.ok(!S.ALFABET_KODE_SERTIFIKAT.includes(c), c);
    assert.ok(S.kodeSertifikatValid(S.ALFABET_KODE_SERTIFIKAT.slice(0, 12)));
    assert.ok(S.kodeSertifikatValid(S.ALFABET_KODE_SERTIFIKAT.slice(20, 32)));
    for (const salah of ["7K3M9QX2HC5", "7K3M9QX2HC5VV", "7k3m9qx2hc5v", "7K3M-9QX2-HC5V", "7K3M9QX2HC5U", "7K3M9QX2HC5I", null, 12]) {
      assert.equal(S.kodeSertifikatValid(salah), false, String(salah));
    }
  });

  test("normalkanKode: huruf besar, tanpa strip dan spasi, O ke 0, I dan L ke 1", () => {
    assert.equal(M.normalkanKode("7k3m-9qx2-hc5v"), "7K3M9QX2HC5V");
    assert.equal(M.normalkanKode(" 7K3M 9QX2 HC5V "), "7K3M9QX2HC5V");
    assert.equal(M.normalkanKode("OOOO-IIII-LLLL"), "000011111111");
    assert.equal(M.normalkanKode("7K3M9QX2HC5U"), null, "U tidak dipetakan");
    assert.equal(M.normalkanKode("7K3M9QX2HC5"), null);
    assert.equal(M.normalkanKode(42), null);
    assert.equal(M.normalkanKode("x".repeat(65)), null);
  });

  test("formatKode dan urlVerifikasi", () => {
    assert.equal(M.formatKode("7K3M9QX2HC5V"), "7K3M-9QX2-HC5V");
    assert.equal(M.urlVerifikasi("7K3M9QX2HC5V"), "https://kertas-kosong-portal.web.app/v/7K3M-9QX2-HC5V");
    assert.equal(S.URL_VERIFIKASI_SERTIFIKAT, "https://kertas-kosong-portal.web.app/v/");
  });
});

describe("nomor dan templat nomor", () => {
  test("nomor sah dan tidak sah", () => {
    for (const ok of ["001/KK/AK/2027", "1", "SEM-01/2027 (umum)", "A.1.", "KK_2027.001", "No. 12"]) assert.ok(S.nomorSertifikatValid(ok), ok);
    for (const salah of ["", "/001", "001/", "001-", "-1", "001\"", "nomor#1", "a".repeat(61), " 001", "001 ", null]) {
      assert.equal(S.nomorSertifikatValid(salah), false, String(salah));
    }
    assert.ok(S.nomorSertifikatValid("a".repeat(60)));
  });

  test("isiTemplatNomor: nomor urut minimal 3 digit", () => {
    assert.equal(S.isiTemplatNomor("{n}/KK/AK/2027", 1), "001/KK/AK/2027");
    assert.equal(S.isiTemplatNomor("KK-{n}", 42), "KK-042");
    assert.equal(S.isiTemplatNomor("KK-{n}", 1234), "KK-1234");
  });

  test("templatNomorValid", () => {
    for (const ok of ["{n}/KK/AK/2027", "KK-{n}", "{n}", "SEM ({n}) 2027", "{n}.2027"]) assert.ok(S.templatNomorValid(ok), ok);
    for (const salah of ["KK/2027", "{n}/{n}", "{N}/KK", "/{n}", "{n}/", "{n}#", "{n}" + "x".repeat(48), "", null, 5]) {
      assert.equal(S.templatNomorValid(salah), false, String(salah));
    }
    assert.ok(S.templatNomorValid("{n}" + "x".repeat(47)), "tepat 50 karakter");
  });

  test("periksaPengaturanSertifikat dan hanyaSetelahSelesai (A-150, A-210)", () => {
    assert.equal(periksaPengaturanSertifikat({ templatNomor: "{n}/KK/2027", terbuka: true }), null);
    assert.equal(periksaPengaturanSertifikat({ templatNomor: "KK/2027", terbuka: false }), PESAN_SERTIFIKAT_TEMPLAT);
    for (const templatNomor of ["/{n}/KK/2027", "KK/{n}/"]) assert.equal(periksaPengaturanSertifikat({ templatNomor, terbuka: true }), PESAN_SERTIFIKAT_TEMPLAT);
    assert.match(PESAN_SERTIFIKAT_TEMPLAT, /Awali dengan huruf, angka, atau \{n\}, dan jangan akhiri dengan/);
    for (const salah of [null, "x", [], { templatNomor: "{n}" }, { templatNomor: "{n}", terbuka: "ya" }, { templatNomor: "{n}", terbuka: true, lain: 1 }]) {
      assert.equal(periksaPengaturanSertifikat(salah), PESAN_SERTIFIKAT_BENTUK, JSON.stringify(salah));
    }
    for (const boleh of [{ sertifikat: {} }, { sertifikat: {}, judul: undefined }, { konsultasi: false }, { konsultasi: true, sertifikat: {} }]) {
      assert.ok(hanyaSetelahSelesai(boleh), JSON.stringify(boleh));
    }
    for (const tidak of [{ sertifikat: {}, judul: "x" }, { konsultasi: true, judul: "x" }, { konsultasi: undefined }, {}]) {
      assert.ok(!hanyaSetelahSelesai(tidak), JSON.stringify(tidak));
    }
  });
});

describe("periode", () => {
  test("tanggalPanjang", () => {
    assert.equal(M.tanggalPanjang("2027-02-01"), "1 Februari 2027");
    assert.equal(M.tanggalPanjang("2027-12-31"), "31 Desember 2027");
  });

  test("periodeProgram bimbel, seminar, dan fase tidak sah", () => {
    const fase = [
      { no: 1, mulai: "2027-02-01", selesai: "2027-02-28" },
      { no: 2, mulai: "2027-03-01", selesai: "2027-04-30" },
    ];
    assert.equal(M.periodeProgram({ jenis: "bimbel", fase }), "1 Februari 2027 sampai 30 April 2027");
    assert.equal(M.periodeProgram({ jenis: "bimbel", fase: [{ mulai: "2027-02-01", selesai: "2027-02-01" }] }), "1 Februari 2027");
    assert.equal(M.periodeProgram({ jenis: "bimbel", fase: [] }), "");
    assert.equal(M.periodeProgram({ jenis: "bimbel" }), "");
    assert.equal(M.periodeProgram({ jenis: "bimbel", fase: [{ mulai: "1 Feb", selesai: "2027-02-01" }] }), "");
    assert.equal(M.periodeProgram({ jenis: "seminar", waktuAcara: "  Sabtu, 14 Maret 2027  " }), "Sabtu, 14 Maret 2027");
    assert.equal(M.periodeProgram({ jenis: "seminar", waktuAcara: "x".repeat(300) }).length, S.BATAS.sertifikatPeriodeMaks);
    assert.equal(M.periodeProgram({ jenis: "seminar" }), "");
  });

  test("judulUntukSertifikat", () => {
    assert.equal(M.judulUntukSertifikat("  Bimbel Ayo Kuliah  "), "Bimbel Ayo Kuliah");
    assert.equal(M.judulUntukSertifikat(""), "Program");
    assert.equal(M.judulUntukSertifikat(undefined), "Program");
  });
});

describe("calon dan rencana siapkan", () => {
  const ada = [
    { kode: "AAAAAAAAAAAA", uid: "u-lama", nomor: "001/KK", status: "aktif" },
    { kode: "BBBBBBBBBBBB", uid: "u-cabut", nomor: "002/KK", status: "dicabut" },
  ];

  test("aktifPerUid hanya sertifikat aktif", () => {
    const peta = M.aktifPerUid(ada);
    assert.equal(peta.get("u-lama"), "AAAAAAAAAAAA");
    assert.equal(peta.has("u-cabut"), false);
  });

  test("daftarCalon bimbel: semua peran diterima, hadir peserta dari skor, urut peran-kelas-nama", () => {
    const calon = M.daftarCalon(
      "bimbel",
      [
        { uid: "u-f", data: pendaftar("fasilitator"), nama: "Fajar" },
        { uid: "u-b", data: pendaftar("peserta", { kelas: "B" }), nama: "Ani" },
        { uid: "u-lama", data: pendaftar("peserta"), nama: "Zaki" },
        { uid: "u-a", data: pendaftar("peserta"), nama: "Budi" },
        { uid: "u-t", data: pendaftar("tentor"), nama: "Tono" },
        { uid: "u-x", data: { status: "menunggu", peran: "peserta" }, nama: "Menunggu" },
      ],
      new Map([["u-a", 12]]),
      ada,
    );
    assert.deepEqual(
      calon.map((c) => [c.uid, c.peran, c.kelas, c.hadir, c.layak, c.sertifikatKode]),
      [
        ["u-a", "peserta", "A", 12, true, null],
        ["u-lama", "peserta", "A", 0, true, "AAAAAAAAAAAA"],
        ["u-b", "peserta", "B", 0, true, null],
        ["u-t", "tentor", null, null, true, null],
        ["u-f", "fasilitator", null, null, true, null],
      ],
    );
  });

  test("daftarCalon seminar: layak hanya yang sudah hadir", () => {
    const calon = M.daftarCalon(
      "seminar",
      [
        { uid: "u-1", data: pendaftar("peserta", { kelas: undefined, hadir: { pada: waktu(1), cara: "qr" } }), nama: "Hadir" },
        { uid: "u-2", data: pendaftar("peserta", { kelas: undefined }), nama: "Absen" },
      ],
      new Map(),
      [],
    );
    assert.deepEqual(
      calon.map((c) => [c.uid, c.hadir, c.layak]),
      [
        ["u-2", 0, false],
        ["u-1", 1, true],
      ],
    );
  });

  test("rencanaSiapkan: urutan alasan lewat dan nomor yang dipakai sertifikat dicabut", () => {
    const butir = (uid, nomor) => ({ uid, nomor, nama: uid, peranLabel: "Peserta", keterangan: "" });
    const peta = new Map([
      ["u-baru", pendaftar("peserta")],
      ["u-lama", pendaftar("peserta")],
      ["u-tentor", pendaftar("tentor")],
      ["u-tunggu", { status: "menunggu", peran: "peserta" }],
      ["u-ganda", pendaftar("peserta")],
    ]);
    const r = M.rencanaSiapkan(
      "bimbel",
      [butir("u-baru", "003/KK"), butir("u-lama", "004/KK"), butir("u-tunggu", "005/KK"), butir("u-hilang", "006/KK"), butir("u-ganda", "002/KK"), butir("u-tentor", "007/KK")],
      peta,
      ada,
    );
    assert.deepEqual(
      r.buat.map((b) => [b.uid, b.peran, b.kelas, b.nomor]),
      [
        ["u-baru", "peserta", "A", "003/KK"],
        ["u-tentor", "tentor", null, "007/KK"],
      ],
    );
    assert.deepEqual(r.dilewati, [
      { uid: "u-lama", alasan: "sudahAda" },
      { uid: "u-tunggu", alasan: "bukanAnggota" },
      { uid: "u-hilang", alasan: "bukanAnggota" },
      { uid: "u-ganda", alasan: "nomorDipakai" },
    ]);
  });

  test("rencanaSiapkan seminar: belum hadir dilewati sebelum sudahAda", () => {
    const peta = new Map([
      ["u-1", pendaftar("peserta", { kelas: undefined })],
      ["u-2", pendaftar("peserta", { kelas: undefined, hadir: { pada: waktu(1) } })],
    ]);
    const r = M.rencanaSiapkan(
      "seminar",
      [
        { uid: "u-1", nomor: "1", nama: "A", peranLabel: "Peserta", keterangan: "" },
        { uid: "u-2", nomor: "2", nama: "B", peranLabel: "Peserta", keterangan: "" },
      ],
      peta,
      [],
    );
    assert.deepEqual(r.dilewati, [{ uid: "u-1", alasan: "belumHadir" }]);
    assert.deepEqual(
      r.buat.map((b) => b.uid),
      ["u-2"],
    );
  });
});

describe("nomor yang sama (A-203)", () => {
  const ada = [
    { kode: "AAAAAAAAAAAA", uid: "u-1", nomor: "001/KK/AK/2027", status: "aktif" },
    { kode: "BBBBBBBBBBBB", uid: "u-2", nomor: "SEM 002", status: "dicabut" },
  ];
  const butir = (uid, nomor) => ({ uid, nomor, nama: uid, peranLabel: "Peserta", keterangan: "" });
  const terdaftar = (uids) => new Map(uids.map((u) => [u, pendaftar("peserta")]));

  test("kunciNomor mengabaikan huruf besar kecil dan spasi, tidak yang lain", () => {
    assert.equal(M.kunciNomor("001/kk/ AK/2027"), M.kunciNomor("001/KK/AK/2027"));
    assert.equal(M.kunciNomor(" sem\u00a0002 "), "SEM002");
    for (const lain of ["01/KK/AK/2027", "001-KK-AK-2027", "001/KK/AK/2028"]) assert.notEqual(M.kunciNomor(lain), M.kunciNomor("001/KK/AK/2027"));
  });

  test("siapkan: dilewati bila hanya beda huruf besar kecil atau spasi, juga di antara butir satu daftar", () => {
    const r = M.rencanaSiapkan("bimbel", [butir("u-3", "001/kk/ak/2027"), butir("u-4", "SEM002"), butir("u-5", "003/KK"), butir("u-6", "003/ kk")], terdaftar(["u-3", "u-4", "u-5", "u-6"]), ada);
    assert.deepEqual(r.buat.map((b) => [b.uid, b.nomor]), [["u-5", "003/KK"]]);
    assert.deepEqual(r.dilewati, ["u-3", "u-4", "u-6"].map((uid) => ({ uid, alasan: "nomorDipakai" })));
  });

  test("tambahan: ditolak dengan aturan yang sama", () => {
    assert.equal(M.galatNomorTambahan("001/kk/ak/2027", ada), M.GALAT_NOMOR_DIPAKAI);
    assert.equal(M.galatNomorTambahan("sem002", ada), M.GALAT_NOMOR_DIPAKAI);
    assert.equal(M.galatNomorTambahan("002/KK/AK/2027", ada), null);
  });

  test("nama dan peran di sertifikat tidak boleh hanya spasi", () => {
    const m = (ubah) => ({ aksi: "sertifikatSiapkan", programId: "prog-uji-2027", terbit: "2027-05-03", daftar: [{ ...butir("uid-1", "001/KK"), ...ubah }] });
    assert.deepEqual(S.periksaMasukan("kelolaKabar", m({})), []);
    assert.ok(S.periksaMasukan("kelolaKabar", m({ nama: "   " })).some((g) => g.includes("nama")));
    assert.ok(S.periksaMasukan("kelolaKabar", m({ peranLabel: " " })).some((g) => g.includes("peranLabel")));
    assert.deepEqual(S.periksaMasukan("kelolaKabar", m({ keterangan: "" })), []);
  });
});

describe("dokumen verifikasi", () => {
  test("dataVerifikasi tanpa uid dan tanpa alasan pencabutan, sah menurut skema", () => {
    const s = {
      uid: "uid-peserta-2",
      programId: "prog-1",
      judulProgram: "Bimbel",
      peran: "peserta",
      kelas: "A",
      nama: "Siti",
      nomor: "001/KK",
      peranLabel: "Peserta",
      keterangan: "",
      periode: "",
      terbit: "2027-05-03",
      status: "dicabut",
      alasanCabut: "Nama salah tulis.",
      dicabutPada: waktu(SEKARANG),
      adaBerkas: true,
      syaratTerpenuhi: null,
    };
    const v = M.dataVerifikasi(s);
    assert.deepEqual(Object.keys(v).sort(), ["dicabutPada", "judulProgram", "keterangan", "nama", "nomor", "peranLabel", "periode", "status", "terbit"]);
    assert.equal("uid" in v, false);
    assert.equal("alasanCabut" in v, false);
    assert.deepEqual(S.periksaBentukDokumen("verifikasi", v, "7K3M9QX2HC5V"), []);
    assert.equal(M.dataVerifikasi({ ...s, status: "aktif", dicabutPada: undefined }).dicabutPada, null);
  });
});

describe("verifikasi surat (A-178)", () => {
  const surat = {
    jenis: "surat",
    nomor: "001.03/SP/GAK/K3/XII/2026",
    nama: "Pimpinan CV. Budi Luhur",
    peranLabel: "Surat Permohonan",
    judulProgram: "Gerakan Ayo Kuliah 2027",
    periode: "",
    keterangan: "Pengantar Proposal Kemitraan Gerakan Ayo Kuliah 2027",
    terbit: "2026-12-14",
    status: "aktif",
    dicabutPada: null,
    lampiran: "1 (satu) berkas proposal",
    penandaTangan: "Gloria Excelcise Muhamad, S.Psi. (Ketua Komunitas Kertas Kosong)",
  };
  test("surat lengkap sah menurut skema; lampiran boleh tidak ada", () => {
    assert.deepEqual(S.periksaBentukDokumen("verifikasi", surat, "7K3M9QX2HC5V"), []);
    const { lampiran: _l, ...tanpaLampiran } = surat;
    assert.deepEqual(S.periksaBentukDokumen("verifikasi", tanpaLampiran, "7K3M9QX2HC5V"), []);
  });
  test("surat tanpa penanda tangan ditolak; jenis tak dikenal ditolak", () => {
    const { penandaTangan: _p, ...tanpa } = surat;
    assert.ok(S.periksaBentukDokumen("verifikasi", tanpa).some((g) => g.includes("penandaTangan")));
    assert.notDeepEqual(S.periksaBentukDokumen("verifikasi", { ...surat, jenis: "memo" }), []);
    assert.notDeepEqual(S.periksaBentukDokumen("verifikasi", { ...surat, penandaTangan: "x".repeat(301) }), []);
  });
  test("sertifikat (tanpa jenis atau jenis sertifikat) tidak boleh membawa lampiran atau penanda tangan", () => {
    const { jenis: _j, lampiran: _l, penandaTangan: _p, ...sertifikat } = surat;
    assert.deepEqual(S.periksaBentukDokumen("verifikasi", sertifikat), []);
    assert.deepEqual(S.periksaBentukDokumen("verifikasi", { ...sertifikat, jenis: "sertifikat" }), []);
    assert.notDeepEqual(S.periksaBentukDokumen("verifikasi", { ...sertifikat, lampiran: "x" }), []);
    assert.notDeepEqual(S.periksaBentukDokumen("verifikasi", { ...sertifikat, jenis: "sertifikat", penandaTangan: "x" }), []);
  });
});

describe("gerbang buka", () => {
  const milik = { uid: "u1", status: "aktif", syaratTerpenuhi: null };
  const terbuka = { status: "selesai", sertifikat: { templatNomor: "{n}", terbuka: true } };

  test("urutan: pemilik, dicabut, sakelar, berkas", () => {
    assert.deepEqual(M.periksaBuka("u1", null, terbuka, true), { kode: "permission-denied", pesan: M.GALAT_SERTIFIKAT_TIDAK_ADA });
    assert.deepEqual(M.periksaBuka("u2", milik, terbuka, true), { kode: "permission-denied", pesan: M.GALAT_SERTIFIKAT_TIDAK_ADA });
    assert.deepEqual(M.periksaBuka("u1", { ...milik, status: "dicabut" }, null, false), { kode: "failed-precondition", pesan: M.GALAT_DICABUT, alasan: "dicabut" });
    assert.deepEqual(M.periksaBuka("u1", milik, { status: "selesai" }, false), { kode: "failed-precondition", pesan: M.GALAT_BELUM_TERBUKA, alasan: "belumTerbuka" });
    assert.deepEqual(M.periksaBuka("u1", milik, { ...terbuka, sertifikat: { templatNomor: "{n}", terbuka: false } }, true).alasan, "belumTerbuka");
    assert.deepEqual(M.periksaBuka("u1", milik, terbuka, false), { kode: "failed-precondition", pesan: M.GALAT_BELUM_ADA_BERKAS, alasan: "belumAdaBerkas" });
    assert.equal(M.periksaBuka("u1", milik, terbuka, true), null);
    // Program sudah dihapus (null) atau sedang dihapus: dianggap terbuka.
    assert.equal(M.periksaBuka("u1", milik, null, true), null);
    assert.equal(M.periksaBuka("u1", milik, { status: "dihapus" }, true), null);
    for (const a of ["dicabut", "belumTerbuka", "belumAdaBerkas", "survei"]) assert.ok(S.ENUM.alasanSertifikat.includes(a), a);
  });

  test("surveiDilewati: lengket, program hilang atau dihapus, data dihapus", () => {
    assert.equal(M.surveiDilewati(milik, terbuka), false);
    assert.equal(M.surveiDilewati({ ...milik, syaratTerpenuhi: waktu(SEKARANG) }, terbuka), true);
    assert.equal(M.surveiDilewati(milik, null), true);
    assert.equal(M.surveiDilewati(milik, { ...terbuka, status: "dihapus" }), true);
    assert.equal(M.surveiDilewati(milik, { ...terbuka, dataDihapus: waktu(SEKARANG) }), true);
  });

  test("kabarSyarat: terbit, formulir syarat, sudah mulai, menyasar; yang ditutup tetap dihitung", () => {
    const formulir = (id, lain = {}) => ({
      id,
      data: {
        status: "terbit",
        jenis: "formulir",
        mulai: waktu(SEKARANG - 1000),
        sampai: null,
        sasaran: { peran: [], kelas: [] },
        formulir: { syaratSertifikat: true, pertanyaan: [] },
        ...lain,
      },
    });
    const kabar = [
      formulir("z-survei"),
      formulir("a-ditutup", { sampai: waktu(SEKARANG - 500) }),
      formulir("draf", { status: "draf" }),
      formulir("ditarik", { status: "ditarik" }),
      formulir("info", { jenis: "info" }),
      formulir("bukan-syarat", { formulir: { syaratSertifikat: false, pertanyaan: [] } }),
      formulir("nanti", { mulai: waktu(SEKARANG + 1000) }),
      formulir("kelas-b", { sasaran: { peran: ["peserta"], kelas: ["B"] } }),
      formulir("tentor", { sasaran: { peran: ["tentor"], kelas: [] } }),
      formulir("kelas-a", { sasaran: { peran: ["peserta"], kelas: ["A"] } }),
    ];
    assert.deepEqual(M.kabarSyarat(kabar, { peran: "peserta", kelas: "A" }, SEKARANG), ["a-ditutup", "kelas-a", "z-survei"]);
    assert.deepEqual(M.kabarSyarat(kabar, { peran: "tentor", kelas: null }, SEKARANG), ["a-ditutup", "tentor", "z-survei"]);
    assert.deepEqual(M.kabarSyarat([], { peran: "peserta", kelas: "A" }, SEKARANG), []);
  });
});

describe("skema masukan sertifikat", () => {
  test("semua aksi sertifikat terdaftar di kelolaKabar", () => {
    for (const a of ["sertifikatCalon", "sertifikatSiapkan", "sertifikatUbah", "sertifikatTautan", "sertifikatCabut", "sertifikatDaftar", "sertifikatBuka"]) {
      assert.ok(S.AKSI.kelolaKabar.includes(a), a);
    }
  });

  test("siapkan tepat 100 butir sah, 101 ditolak", () => {
    const daftar = (n) => Array.from({ length: n }, (_, i) => ({ uid: `uid-${i}`, nomor: S.isiTemplatNomor("{n}/KK", i + 1), nama: "Nama", peranLabel: "Peserta", keterangan: "" }));
    const m = (n) => ({ aksi: "sertifikatSiapkan", programId: "prog-uji-2027", terbit: "2027-05-03", daftar: daftar(n) });
    assert.deepEqual(S.periksaMasukan("kelolaKabar", m(100)), []);
    assert.ok(S.periksaMasukan("kelolaKabar", m(101)).length > 0);
  });

  test("tautan tepat 300 butir sah", () => {
    const kode = (i) => M.buatKode(Uint8Array.from([i >> 8, i & 255, 1, 2, 3, 4, 5, 6]));
    const daftar = Array.from({ length: 300 }, (_, i) => ({ kode: kode(i), url: null }));
    assert.equal(new Set(daftar.map((d) => d.kode)).size, 300);
    assert.deepEqual(S.periksaMasukan("kelolaKabar", { aksi: "sertifikatTautan", daftar }), []);
    const lebih = [...daftar, { kode: kode(300), url: null }];
    assert.ok(S.periksaMasukan("kelolaKabar", { aksi: "sertifikatTautan", daftar: lebih }).length > 0);
  });
});

describe("sertifikat tambahan (A-156, A-157)", () => {
  const ada = [
    { kode: "AAAAAAAAAAAA", uid: "u-anggota", nomor: "001/KK", status: "aktif" },
    { kode: "CCCCCCCCCCCC", uid: "u-tamu", nomor: "045/KK", status: "aktif", tambahan: true },
    { kode: "DDDDDDDDDDDD", uid: "", nomor: "046/KK", status: "aktif", tambahan: true },
  ];

  test("aktifPerUid melewati sertifikat tambahan, termasuk yang tersambung ke akun", () => {
    const peta = M.aktifPerUid(ada);
    assert.deepEqual([...peta.entries()], [["u-anggota", "AAAAAAAAAAAA"]]);
  });

  test("akun yang tersambung ke sertifikat tambahan tetap bisa menerima sertifikat anggota; nomornya tetap terpakai", () => {
    const daftar = [
      { uid: "u-tamu", nomor: "002/KK", nama: "Tamu", peranLabel: "Peserta", keterangan: "" },
      { uid: "u-lain", nomor: "045/KK", nama: "Lain", peranLabel: "Peserta", keterangan: "" },
    ];
    const terdaftar = new Map([
      ["u-tamu", pendaftar("peserta")],
      ["u-lain", pendaftar("peserta")],
    ]);
    const r = M.rencanaSiapkan("bimbel", daftar, terdaftar, ada);
    assert.deepEqual(r.buat.map((b) => b.uid), ["u-tamu"]);
    assert.deepEqual(r.dilewati, [{ uid: "u-lain", alasan: "nomorDipakai" }]);
    const calon = M.daftarCalon("bimbel", [{ uid: "u-tamu", data: pendaftar("peserta"), nama: "Tamu" }], new Map(), ada);
    assert.equal(calon[0].sertifikatKode, null);
  });

  test("galatNomorTambahan: nomor anggota, tambahan, dan yang dicabut terpakai", () => {
    assert.equal(M.galatNomorTambahan("001/KK", ada), M.GALAT_NOMOR_DIPAKAI);
    assert.equal(M.galatNomorTambahan("046/KK", ada), M.GALAT_NOMOR_DIPAKAI);
    assert.equal(M.galatNomorTambahan("002/KK", [...ada, { kode: "EEEEEEEEEEEE", uid: "u", nomor: "002/KK", status: "dicabut" }]), M.GALAT_NOMOR_DIPAKAI);
    assert.equal(M.galatNomorTambahan("047/KK", ada), null);
  });

  test("galatProgramSertifikat: draf dan sedang dihapus ditolak, terbit dan selesai boleh", () => {
    assert.equal(M.galatProgramSertifikat({ status: "draf" }), M.GALAT_PROGRAM_DRAF);
    assert.equal(M.galatProgramSertifikat({ status: "dihapus" }), M.GALAT_PROGRAM_DIHAPUS);
    assert.equal(M.galatProgramSertifikat({ status: "terbit" }), null);
    assert.equal(M.galatProgramSertifikat({ status: "selesai" }), null);
  });

  test("isiSertifikatTambahan: tanpa peran dan kelas, sah menurut skema bersama persetujuan; verifikasi tanpa uid", () => {
    const program = { judul: "Seminar Ayo Kuliah 2027", jenis: "seminar", waktuAcara: "Sabtu, 6 Februari 2027", status: "terbit" };
    const m = { programId: "prog-1", terbit: "2027-02-06", nomor: "045/KK", nama: "Dr. Andi", peranLabel: "Pemateri", keterangan: "", uid: null };
    const isi = M.isiSertifikatTambahan(m, program);
    assert.equal(isi.tambahan, true);
    assert.equal(isi.peran, null);
    assert.equal(isi.kelas, null);
    assert.equal(isi.uid, null);
    assert.equal(isi.periode, "Sabtu, 6 Februari 2027");
    assert.equal(isi.judulProgram, "Seminar Ayo Kuliah 2027");
    const dok = { ...isi, persetujuanTampil: waktu(SEKARANG), dibuat: waktu(SEKARANG), diperbarui: waktu(SEKARANG) };
    assert.deepEqual(S.periksaBentukDokumen("sertifikat", dok, "7K3M9QX2HC5V"), []);
    assert.deepEqual(S.periksaBentukDokumen("sertifikat", { ...dok, uid: "uid-tamu" }, "7K3M9QX2HC5V"), []);
    assert.ok(S.periksaBentukDokumen("sertifikat", { ...dok, persetujuanTampil: null }, "7K3M9QX2HC5V").length > 0);
    const v = M.dataVerifikasi(isi);
    assert.equal("uid" in v, false);
    assert.equal("tambahan" in v, false);
    assert.deepEqual(S.periksaBentukDokumen("verifikasi", v, "7K3M9QX2HC5V"), []);
  });

  test("surveiDilewati: sertifikat tambahan selalu melewati gerbang survei", () => {
    const terbuka = { status: "selesai", sertifikat: { templatNomor: "{n}", terbuka: true } };
    assert.equal(M.surveiDilewati({ uid: "u1", status: "aktif", syaratTerpenuhi: null, tambahan: true }, terbuka), true);
    assert.equal(M.surveiDilewati({ uid: "u1", status: "aktif", syaratTerpenuhi: null, tambahan: false }, terbuka), false);
  });

  test("skema masukan: persetujuan wajib true, uid wajib ada (boleh null), tanpa peran", () => {
    const m = { aksi: "sertifikatTambahan", programId: "prog-uji-2027", terbit: "2027-05-03", nomor: "045/KK", nama: "Dr. Andi", peranLabel: "Pemateri", keterangan: "", uid: null, setujuTampil: true };
    assert.deepEqual(S.periksaMasukan("kelolaKabar", m), []);
    assert.deepEqual(S.periksaMasukan("kelolaKabar", { ...m, uid: "uid-tamu" }), []);
    assert.deepEqual(S.periksaMasukan("kelolaKabar", { ...m, setujuTampil: false }), [`masukan.setujuTampil: ${S.GALAT_SETUJU_TAMPIL}`]);
    assert.ok(S.periksaMasukan("kelolaKabar", { ...m, setujuTampil: "true" }).length > 0);
    assert.ok(S.periksaMasukan("kelolaKabar", { ...m, peran: "tentor" }).length > 0);
    assert.deepEqual(S.periksaMasukan("kelolaKabar", { aksi: "sertifikatSambung", kode: "7K3M9QX2HC5V", uid: null }), []);
    assert.deepEqual(S.periksaMasukan("kelolaKabar", { aksi: "sertifikatHapus", kode: "7K3M9QX2HC5V" }), []);
  });
});
