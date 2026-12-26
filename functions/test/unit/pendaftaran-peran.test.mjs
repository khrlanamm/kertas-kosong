// Tes murni isi pendaftaran (kontrak 4.2 dan 8.1, A-163 sampai A-166): persetujuan dan data staf, pertanyaan pendaftaran,
// jawaban dan berkas, susunan `pendaftar.data`, dan keselarasannya dengan skema dokumen. Tanpa emulator. Semua data palsu.
import assert from "node:assert/strict";
import { describe, test } from "node:test";
import { dataStaf, profilAnak, profilLengkap, SEMUA_JENJANG, setuju } from "../bantu-profil.mjs";

const D = await import("../../lib/pendaftaran.js");
const S = await import("../../lib/bimbel/skema.js");
const A = await import("../../lib/bimbel/daftar/aturan.js");
const J = await import("../../lib/bimbel/daftar/jawaban.js");
const U = await import("../../lib/bimbel/daftar/susun.js");
const I = await import("../../lib/bimbel/program/ilustrasi.js");
const G = await import("../../lib/bimbel/banksoal/salin/gambar.js");

const SEKARANG = new Date("2026-12-07T03:00:00Z");
const VERSI = S.VERSI_KEBIJAKAN;
const MAPEL = ["pu", "ppu", "pbm", "pk", "lbi", "lbe", "pm"];
const MiB = 1024 * 1024;

const ctx = (ubah = {}) => ({ versiKebijakan: VERSI, mapelIds: MAPEL, anak: false, ...ubah });
const isianSah = (jenis, peran, m, c = ctx()) => {
  const h = D.periksaIsianPendaftaran(jenis, peran, m, c);
  assert.equal(h.galat, null, `harus lolos: ${h.galat}`);
  return h.data;
};
const isianGagal = (jenis, peran, m, c = ctx()) => {
  const h = D.periksaIsianPendaftaran(jenis, peran, m, c);
  assert.equal(h.data, null);
  return h.galat;
};

const berkas = (byte, tipe, nama = "berkas") => ({ tipe, nama, base64: byte.toString("base64") });
const pdf = (n = 64) => berkas(Buffer.concat([Buffer.from("%PDF-1.4\n"), Buffer.alloc(Math.max(0, n - 9), 1)]), "application/pdf", "a.pdf");
const jpg = (n = 64) => berkas(Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.alloc(Math.max(0, n - 4), 1)]), "image/jpeg", "a.jpg");

const q = (id, jenis, ubah = {}) =>
  S.normalPertanyaanPendaftaran({
    id,
    label: `Tanya ${id}`,
    jenis,
    wajib: false,
    ...(jenis === "pilihan" ? { opsi: [{ id: "ya", label: "Ya" }, { id: "tidak", label: "Tidak" }] } : {}),
    ...ubah,
  });

// -------------------------------------------------------------------------------------------------

describe("persetujuan (periksaIsianPendaftaran)", () => {
  test("seminar hanya butuh persetujuan data; kunci lain diabaikan", () => {
    const d = isianSah("seminar", "peserta", { setuju: setuju("seminar", { rekaman: false }), nama: "x", motivasi: "y" });
    assert.deepEqual(d, { setuju: { data: true, versi: VERSI } });
  });

  test("peserta butuh data, rekaman, kontrak", () => {
    assert.deepEqual(isianSah("bimbel", "peserta", { setuju: setuju("peserta") }), {
      setuju: { data: true, versi: VERSI, rekaman: true, kontrak: true },
    });
    for (const k of ["data", "rekaman", "kontrak"]) {
      for (const v of [false, "true", undefined]) {
        assert.equal(isianGagal("bimbel", "peserta", { setuju: setuju("peserta", { [k]: v }) }), D.GALAT_SETUJU, `${k}=${v}`);
      }
    }
  });

  test("versi kebijakan harus sama persis dan dicek lebih dulu", () => {
    for (const jenis of ["seminar", "bimbel"]) {
      for (const v of ["2026-12-05", "", undefined]) {
        assert.equal(isianGagal(jenis, "peserta", { setuju: { versi: v } }), D.GALAT_VERSI);
      }
    }
    assert.equal(isianGagal("bimbel", "peserta", null), D.GALAT_VERSI);
  });

  test("di bawah 18: satu centang izin orang tua untuk semua jenis dan peran", () => {
    const anak = ctx({ anak: true });
    for (const [jenis, peran, m] of [
      ["seminar", "peserta", { setuju: setuju("seminar") }],
      ["bimbel", "peserta", { setuju: setuju("peserta") }],
      ["bimbel", "tentor", dataStaf()],
    ]) {
      assert.equal(isianGagal(jenis, peran, m, anak), D.GALAT_IZIN_ORANG_TUA, `${jenis} ${peran}`);
      const d = isianSah(jenis, peran, { ...m, setuju: { ...m.setuju, izinOrangTua: true } }, anak);
      assert.equal(d.setuju.izinOrangTua, true);
    }
  });

  test("dewasa: izinOrangTua tidak disimpan walau dikirim", () => {
    const d = isianSah("bimbel", "peserta", { setuju: setuju("peserta", { izinOrangTua: true }) });
    assert.equal("izinOrangTua" in d.setuju, false);
  });
});

describe("data staf", () => {
  for (const peran of ["tentor", "fasilitator"]) {
    test(`${peran}: mapel, pengalaman, kesanggupan, tampilTim`, () => {
      const d = isianSah("bimbel", peran, dataStaf({ kampus: "diabaikan", nama: "diabaikan" }));
      assert.deepEqual(d, {
        pilihanMapel: ["pu"],
        pengalaman: "Pernah mengajar privat.",
        kesanggupan: true,
        setuju: { data: true, versi: VERSI, rekaman: true, tampilTim: true },
      });
      assert.equal("pengalaman" in isianSah("bimbel", peran, dataStaf({ pengalaman: "  " })), false);
      assert.equal(isianSah("bimbel", peran, dataStaf({ setuju: setuju(peran, { tampilTim: false }) })).setuju.tampilTim, false);
      assert.equal(isianGagal("bimbel", peran, dataStaf({ setuju: setuju(peran, { tampilTim: "ya" }) })), D.GALAT_SETUJU);
      assert.equal(isianGagal("bimbel", peran, dataStaf({ pilihanMapel: [] })), `Pilih ${S.BATAS.pilihanMapelMin} sampai ${S.BATAS.pilihanMapelMaks} mapel.`);
      assert.equal(isianGagal("bimbel", peran, dataStaf({ pilihanMapel: ["asing"] })), D.GALAT_MAPEL_TIDAK_ADA);
      assert.equal(isianGagal("bimbel", peran, dataStaf({ pilihanMapel: ["pu", "pu"] })), "Daftar memuat duplikat.");
      assert.equal(isianGagal("bimbel", peran, dataStaf({ pengalaman: 5 })), "Pengalaman tidak valid.");
      assert.match(isianGagal("bimbel", peran, dataStaf({ pengalaman: "x".repeat(S.BATAS.pengalamanMaks + 1) })), /terlalu panjang/);
      assert.equal(isianGagal("bimbel", peran, dataStaf({ kesanggupan: "true" })), "Kesanggupan mengikuti program wajib dicentang.");
    });
  }
});

describe("syarat profil dan jenjang", () => {
  test("profil hilang atau belum lengkap, lalu foto", () => {
    const lengkap = { ...profilLengkap("sma"), adaFoto: true };
    assert.equal(A.galatKelengkapanProfil(undefined, SEKARANG), A.GALAT_PROFIL);
    assert.equal(A.galatKelengkapanProfil({ ...lengkap, kodePos: "" }, SEKARANG), A.GALAT_PROFIL);
    assert.equal(A.galatKelengkapanProfil({ ...lengkap, instagram: "" }, SEKARANG), A.GALAT_PROFIL);
    assert.equal(A.galatKelengkapanProfil({ ...lengkap, adaFoto: false }, SEKARANG), A.GALAT_FOTO_AKUN_BELUM);
    assert.equal(A.galatKelengkapanProfil({ ...lengkap, adaFoto: false, nama: "" }, SEKARANG), A.GALAT_PROFIL);
    assert.equal(A.galatKelengkapanProfil(lengkap, SEKARANG), null);
  });

  test("daftar jenjang kosong menutup pendaftaran; jenjang lain ditolak", () => {
    assert.equal(A.galatJenjang([], "sma", "tentor"), "Pendaftaran tentor belum dibuka.");
    assert.equal(A.galatJenjang([], "sma", null), "Pendaftaran belum dibuka.");
    assert.equal(A.galatJenjang(["s1", "s2"], "sma", "peserta"), "Status pendidikan di profilmu tidak diterima untuk pendaftaran ini.");
    assert.equal(A.galatJenjang(["s1"], undefined, "peserta"), A.GALAT_JENJANG);
    assert.equal(A.galatJenjang(["sma"], "sma", "peserta"), null);
  });
});

describe("pertanyaan pendaftaran (A-165)", () => {
  const periksa = (daftar) => S.periksaPertanyaanPendaftaran(daftar);

  test("bentuk tersimpan: bawaan diisi, keterangan banyak baris dipertahankan", () => {
    const p = S.normalPertanyaanPendaftaran({ id: "a", label: " Alasan ", jenis: "teks", wajib: true, keterangan: " baris 1\r\nbaris 2 " });
    assert.deepEqual(p, {
      id: "a",
      label: "Alasan",
      keterangan: "baris 1\nbaris 2",
      jenis: "teks",
      wajib: true,
      banyak: false,
      opsi: [],
      maks: S.BATAS.kabarTeksBawaan,
      tampilJika: null,
      ilustrasi: null,
    });
    assert.deepEqual(periksa([p, q("b", "pilihan"), q("c", "berkas"), q("d", "gambar")]), []);
  });

  test("batas: opsi 2..20, teks 3000, lima unggahan, satu pilihan, tanpa syarat tampil", () => {
    const opsi = (n) => Array.from({ length: n }, (_, i) => ({ id: `o${i}`, label: `O${i}` }));
    assert.deepEqual(periksa([q("a", "pilihan", { opsi: opsi(20) })]), []);
    assert.match(periksa([q("a", "pilihan", { opsi: opsi(21) })]).join(), /opsi/);
    assert.match(periksa([q("a", "pilihan", { opsi: opsi(1) })]).join(), /2 sampai 20 opsi/);
    assert.deepEqual(periksa([q("a", "teks", { maks: 3000 })]), []);
    assert.match(periksa([q("a", "teks", { maks: 3001 })]).join(), /maks/);
    assert.match(periksa([q("a", "gambar", { maks: 10 })]).join(), /hanya untuk pertanyaan teks/);
    const unggah = (n) => Array.from({ length: n }, (_, i) => q(`u${i}`, i % 2 ? "gambar" : "berkas"));
    assert.deepEqual(periksa(unggah(5)), []);
    assert.match(periksa(unggah(6)).join(), /Paling banyak 5 pertanyaan unggahan per peran\./);
    assert.match(periksa([q("a", "pilihan", { banyak: true })]).join(), /satu pilihan/);
    assert.match(periksa([q("a", "pilihan"), q("b", "teks", { tampilJika: { id: "a", nilai: "ya" } })]).join(), /tidak bersyarat/);
    assert.match(periksa([q("a", "teks", { label: "  " })]).join(), /label/);
    assert.deepEqual(periksa([q("a", "teks", { keterangan: "x".repeat(2000) })]), []);
    assert.match(periksa([q("a", "teks", { keterangan: "x".repeat(2001) })]).join(), /keterangan/);
  });

  test("batas formulir kabar tidak berubah dan menolak jenis gambar", () => {
    const kabar = (jenis, ubah = {}) => ({
      pertanyaan: [{ id: "a", label: "A", keterangan: "", jenis, wajib: false, banyak: false, opsi: [], maks: null, tampilJika: null, ...ubah }],
      syaratSertifikat: false,
    });
    assert.deepEqual(S.periksaFormulirKabar(kabar("berkas")), []);
    assert.ok(S.periksaFormulirKabar(kabar("gambar")).length > 0);
    assert.ok(S.periksaFormulirKabar(kabar("teks", { maks: 2001 })).length > 0);
    assert.ok(S.periksaFormulirKabar(kabar("teks", { maks: 100, keterangan: "x".repeat(301) })).length > 0);
    const opsi = Array.from({ length: 11 }, (_, i) => ({ id: `o${i}`, label: `O${i}` }));
    assert.ok(S.periksaFormulirKabar(kabar("pilihan", { opsi })).length > 0);
  });

  test("pertanyaan dari dokumen program: butir rusak dilewati", () => {
    const hasil = J.pertanyaanProgram([q("a", "teks"), null, { id: "b" }, { id: "c", label: "C", jenis: "asing", wajib: true }]);
    assert.deepEqual(hasil.map((x) => x.id), ["a"]);
  });

  test("pertanyaan tersimpan dari sebelum ada jenis tetap ditanyakan sebagai teks", () => {
    const hasil = J.pertanyaanProgram([{ id: "motivasi", label: "Surat motivasi", wajib: true, maks: 1000 }]);
    assert.deepEqual(hasil.map((x) => [x.id, x.jenis, x.wajib, x.maks]), [["motivasi", "teks", true, 1000]]);
  });
});

describe("gambar ilustrasi (A-166)", () => {
  const prod = G.buatKonteksGambar("proyek.appspot.com", {});
  const url = (bucket, objek, host = "https://firebasestorage.googleapis.com") =>
    `${host}/v0/b/${bucket}/o/${encodeURIComponent(objek)}?alt=media&token=t`;

  test("hanya bucket sendiri pada pertanyaan/{pid}/", () => {
    assert.equal(I.ilustrasiSendiri(url("proyek.appspot.com", "pertanyaan/p1/g.png"), prod), true);
    assert.equal(I.ilustrasiSendiri(url("proyek.appspot.com", "pertanyaan/program-lain/g.png"), prod), true);
    for (const salah of [
      url("lain.appspot.com", "pertanyaan/p1/g.png"),
      url("proyek.appspot.com", "foto/p1/u/formal"),
      url("proyek.appspot.com", "pertanyaan/p1/../g.png"),
      url("proyek.appspot.com", "pertanyaan/p1/a/b.png"),
      url("proyek.appspot.com", "pertanyaan/p1/g.png", "https://contoh.com"),
      url("proyek.appspot.com", "pertanyaan/p1/g.png", "http://firebasestorage.googleapis.com"),
      "bukan url",
    ]) {
      assert.equal(I.ilustrasiSendiri(salah, prod), false, salah);
    }
  });

  test("alamatnya paling panjang 1000 karakter (kontrak bagian 3)", () => {
    const alamat = url("proyek.appspot.com", "pertanyaan/p1/g.png").padEnd(1000, "t");
    const periksa = (ilustrasi) => S.periksaPertanyaanPendaftaran([q("a", "teks", { ilustrasi })]);
    assert.deepEqual(periksa(alamat), []);
    assert.match(periksa(`${alamat}t`).join(), /ilustrasi/);
  });

  test("emulator hanya diterima bila lingkungannya emulator", () => {
    const emu = G.buatKonteksGambar("proyek.appspot.com", { FIREBASE_STORAGE_EMULATOR_HOST: "127.0.0.1:9199" });
    const u = url("proyek.appspot.com", "pertanyaan/p1/g.png", "http://127.0.0.1:9199");
    assert.equal(I.ilustrasiSendiri(u, emu), true);
    assert.equal(I.ilustrasiSendiri(u, prod), false);
  });

  test("seluruh pendaftaran diperiksa", () => {
    const sah = url("proyek.appspot.com", "pertanyaan/p1/g.png");
    const p = (u) => ({ peserta: { pertanyaan: [{ id: "a" }, { id: "b", ilustrasi: u }] }, tentor: { pertanyaan: [] } });
    assert.equal(I.ilustrasiPendaftaranSah(p(sah), prod), true);
    assert.equal(I.ilustrasiPendaftaranSah(p(null), prod), true);
    assert.equal(I.ilustrasiPendaftaranSah(p("https://contoh.com/x.png"), prod), false);
    assert.equal(I.ilustrasiPendaftaranSah(undefined, prod), true);
  });
});

describe("berkas jawaban", () => {
  const pertanyaan = [q("p", "berkas"), q("g", "gambar"), q("t", "teks"), q("p2", "berkas"), q("p3", "berkas"), q("p4", "berkas"), q("p5", "berkas")];
  const galat = (masukan) => J.periksaBerkasDaftar(pertanyaan, masukan).galat;

  test("berkas hanya PDF, gambar hanya gambar", () => {
    assert.equal(galat({ p: pdf(), g: jpg() }), null);
    assert.equal(galat({ p: jpg() }), J.GALAT_BERKAS_PDF);
    assert.equal(galat({ g: pdf() }), J.GALAT_BERKAS_GAMBAR);
    assert.equal(galat({ p: { ...pdf(), tipe: "image/jpeg" } }), J.GALAT_BERKAS_PDF);
    assert.equal(galat({ p: { ...pdf(), base64: "bukan base64!" } }), J.GALAT_BERKAS_PDF);
  });

  test("pertanyaan tidak dikenal, bukan unggahan, atau nama rusak", () => {
    assert.equal(galat({ asing: pdf() }), "Jawaban memuat pertanyaan yang tidak ada di formulir ini.");
    assert.equal(galat({ t: pdf() }), "Bentuk jawaban tidak sesuai jenis pertanyaannya.");
    assert.equal(galat({ p: { ...pdf(), nama: " " } }), "Nama berkas tidak valid.");
  });

  test("2 MiB per berkas dan 8 MiB sekali kirim", () => {
    assert.equal(galat({ p: pdf(2 * MiB) }), null);
    assert.equal(galat({ p: pdf(2 * MiB + 1) }), J.GALAT_BERKAS_PDF);
    const empat = { p: pdf(2 * MiB), p2: pdf(2 * MiB), p3: pdf(2 * MiB), p4: pdf(2 * MiB) };
    assert.equal(galat(empat), null);
    assert.equal(galat({ ...empat, p5: pdf(64) }), J.GALAT_BERKAS_TOTAL);
    assert.equal(J.GALAT_BERKAS_TOTAL, "Total berkas paling besar 8 MB sekali kirim.");
  });

  test("jalur: di folder pendaftar, hanya sah untuk orang dan pertanyaan itu", () => {
    const acak = "0123456789abcdef0123";
    const path = J.jalurJawabanDaftar("p1", "u1", "q1", acak);
    assert.equal(path, `foto/p1/u1/tanya_q1_${acak}`);
    assert.equal(J.jalurJawabanDaftarSah(path, "p1", "u1", "q1"), true);
    for (const [pid, uid, qid] of [["p2", "u1", "q1"], ["p1", "u2", "q1"], ["p1", "u1", "q2"]]) {
      assert.equal(J.jalurJawabanDaftarSah(path, pid, uid, qid), false);
    }
    assert.equal(J.jalurJawabanDaftarSah("foto/p1/u1/formal", "p1", "u1", "q1"), false);
    assert.equal(J.jalurJawabanDaftarSah(`${path}/x`, "p1", "u1", "q1"), false);
    assert.throws(() => J.jalurJawabanDaftar("p1", "u1", "q1", "xyz"));
  });
});

describe("susunIsianDaftar: kirim ulang", () => {
  const acak = (c) => c.repeat(20);
  const jalurLama = (qid) => `foto/p1/u1/tanya_${qid}_${acak("a")}`;
  const lama = {
    cv: { berkas: { path: jalurLama("cv"), nama: "cv.pdf", tipe: "application/pdf", ukuran: 10 } },
    t: { teks: "lama" },
  };
  const susun = (ubah) =>
    J.susunIsianDaftar({
      programId: "p1",
      uid: "u1",
      pertanyaan: [q("cv", "berkas", { wajib: true }), q("t", "teks")],
      isian: {},
      berkas: {},
      lama,
      jalur: (qid) => `foto/p1/u1/tanya_${qid}_${acak("b")}`,
      ...ubah,
    });

  test("tanpa berkas baru, berkas lama dipertahankan; teks yang tidak dikirim hilang", () => {
    const h = susun({});
    assert.equal(h.galat, null);
    assert.deepEqual(h.isian, { cv: lama.cv });
    assert.deepEqual([h.tulis, h.lepas], [[], []]);
  });

  test("berkas baru menggantikan dan melepas yang lama", () => {
    const h = susun({ berkas: { cv: { tipe: "application/pdf", nama: "baru.pdf", ukuran: 5, byte: Buffer.alloc(5) } } });
    assert.equal(h.isian.cv.berkas.path, `foto/p1/u1/tanya_cv_${acak("b")}`);
    assert.deepEqual([h.tulis, h.lepas], [["cv"], [jalurLama("cv")]]);
  });

  test("jenis berubah menjadi gambar: PDF lama tidak lagi menjawab, dan dilepas", () => {
    const pertanyaan = [q("cv", "gambar", { wajib: true })];
    assert.equal(susun({ pertanyaan, lama: { cv: lama.cv } }).galat, 'Pertanyaan "Tanya cv" wajib diisi.');
    const h = susun({ pertanyaan: [q("cv", "gambar")], lama: { cv: lama.cv } });
    assert.deepEqual([h.isian, h.lepas], [{}, [jalurLama("cv")]]);
  });

  test("jalur tersimpan yang tidak sah tidak dipakai dan tidak dihapus", () => {
    const rusak = { cv: { berkas: { ...lama.cv.berkas, path: "foto/p1/orang-lain/formal" } } };
    const h = susun({ pertanyaan: [q("cv", "berkas")], lama: rusak });
    assert.deepEqual([h.isian, h.lepas], [{}, []]);
  });

  test("hapusBerkas: berkas opsional tidak dipertahankan dan dilepas; yang lain tetap", () => {
    const dua = { ...lama, ktm: { berkas: { path: jalurLama("ktm"), nama: "ktm.pdf", tipe: "application/pdf", ukuran: 10 } } };
    const pertanyaan = [q("cv", "berkas"), q("ktm", "berkas"), q("t", "teks")];
    const h = susun({ pertanyaan, lama: dua, hapusBerkas: ["cv"] });
    assert.equal(h.galat, null);
    assert.deepEqual(h.isian, { ktm: dua.ktm });
    assert.deepEqual([h.tulis, h.lepas], [[], [jalurLama("cv")]]);
    // Tanpa berkas tersimpan, penghapusan tidak berbuat apa-apa.
    assert.deepEqual([susun({ pertanyaan, lama: null, hapusBerkas: ["cv"] }).lepas, susun({ pertanyaan, lama: null, hapusBerkas: ["cv"] }).isian], [[], {}]);
  });

  test("hapusBerkas: pertanyaan wajib yang jadi kosong tetap ditolak, kecuali diganti berkas baru", () => {
    assert.equal(susun({ hapusBerkas: ["cv"] }).galat, 'Pertanyaan "Tanya cv" wajib diisi.');
    const h = susun({ hapusBerkas: ["cv"], berkas: { cv: { tipe: "application/pdf", nama: "baru.pdf", ukuran: 5, byte: Buffer.alloc(5) } } });
    assert.deepEqual([h.galat, h.isian.cv.berkas.nama, h.lepas], [null, "baru.pdf", [jalurLama("cv")]]);
  });

  test("hapusBerkas: hanya pertanyaan unggahan formulir ini", () => {
    assert.equal(susun({ hapusBerkas: ["asing"] }).galat, "Jawaban memuat pertanyaan yang tidak ada di formulir ini.");
    assert.equal(susun({ hapusBerkas: ["t"] }).galat, "Bentuk jawaban tidak sesuai jenis pertanyaannya.");
    assert.equal(susun({ hapusBerkas: [] }).galat, null);
  });
});

// -------------------------------------------------------------------------------------------------

describe("susunPendaftaran", () => {
  const konfig = (ubah = {}) => ({ pertanyaan: [], jenjang: [...S.ENUM.jenjang], ...ubah });
  const kiriman = (ubah = {}) => ({
    programId: "prog-1",
    uid: "u1",
    jenis: "bimbel",
    peran: "peserta",
    data: { setuju: setuju("peserta") },
    isian: {},
    berkas: {},
    jalur: (qid) => `foto/prog-1/u1/tanya_${qid}_${"c".repeat(20)}`,
    ...ubah,
  });
  const keadaan = (ubah = {}) => ({
    program: { mapel: MAPEL.map((id) => ({ id })) },
    konfig: konfig(),
    profil: { ...profilLengkap("sma"), adaFoto: true },
    lama: null,
    sekarang: SEKARANG,
    ...ubah,
  });
  const ditolak = (k, s, pesan, kode) =>
    assert.throws(
      () => U.susunPendaftaran(k, s),
      (e) => e.message === pesan && (kode === undefined || e.code === kode),
    );

  const stempel = { toMillis: () => SEKARANG.getTime() };
  const dokumen = (k, data) => ({
    uid: "u1",
    email: "u1@contoh.id",
    programId: "prog-1",
    jenis: k.jenis,
    ...(k.jenis === "bimbel" ? { peran: k.peran, fotoPath: "foto/prog-1/u1/formal" } : {}),
    data: { ...data, setuju: { ...data.setuju, pada: stempel } },
    status: "menunggu",
    kelas: null,
    dibuat: stempel,
    diperbarui: stempel,
  });

  for (const jenjang of SEMUA_JENJANG) {
    for (const [jenis, peran, data] of [
      ["bimbel", "peserta", { setuju: setuju("peserta") }],
      ["bimbel", "tentor", dataStaf()],
      ["seminar", "peserta", { setuju: setuju("seminar") }],
    ]) {
      test(`${jenis} ${peran} ${jenjang}: hasilnya lolos skema dokumen pendaftar`, () => {
        const k = kiriman({ jenis, peran, data });
        const h = U.susunPendaftaran(k, keadaan({ profil: { ...profilLengkap(jenjang), adaFoto: true } }));
        assert.equal(h.data.jenjang, jenjang);
        assert.equal("isian" in h.data, false);
        assert.deepEqual(S.periksaBentukDokumen("pendaftar", dokumen(k, h.data), "u1"), []);
      });
    }
  }

  test("data akun dari profil, bukan dari klien", () => {
    const h = U.susunPendaftaran(kiriman({ data: { setuju: setuju("peserta"), nama: "Palsu", noHp: "089999999999" } }), keadaan());
    assert.deepEqual([h.data.nama, h.data.noHp], ["Adik Pejuang", "081234567890"]);
  });

  test("jawaban dan berkas ikut tersimpan dan lolos skema", () => {
    const pertanyaan = [q("motivasi", "teks", { wajib: true }), q("pil", "pilihan"), q("cv", "berkas"), q("ktm", "gambar")];
    const k = kiriman({ isian: { motivasi: { teks: " semangat " }, pil: { pilihan: ["ya"] } }, berkas: { cv: pdf(), ktm: jpg() } });
    const h = U.susunPendaftaran(k, keadaan({ konfig: konfig({ pertanyaan }) }));
    assert.deepEqual(h.data.isian.motivasi, { teks: "semangat" });
    assert.deepEqual(h.data.isian.pil, { pilihan: ["ya"] });
    assert.equal(h.data.isian.cv.berkas.nama, "a.pdf");
    assert.deepEqual(h.tulis.map((x) => x.path), [k.jalur("cv"), k.jalur("ktm")]);
    assert.deepEqual(S.periksaBentukDokumen("pendaftar", dokumen(k, h.data), "u1"), []);
  });

  test("hapusBerkas diteruskan: berkas lama dilepas dan kunci isian hilang dari data", () => {
    const path = `foto/prog-1/u1/tanya_cv_${"a".repeat(20)}`;
    const lama = { data: { isian: { cv: { berkas: { path, nama: "cv.pdf", tipe: "application/pdf", ukuran: 10 } } } } };
    const s = keadaan({ konfig: konfig({ pertanyaan: [q("cv", "berkas")] }), lama });
    assert.deepEqual(U.susunPendaftaran(kiriman(), s).data.isian, lama.data.isian);
    const h = U.susunPendaftaran(kiriman({ hapusBerkas: ["cv"] }), s);
    assert.deepEqual([h.lepas, h.tulis, "isian" in h.data], [[path], [], false]);
    ditolak(kiriman({ hapusBerkas: ["asing"] }), s, "Jawaban memuat pertanyaan yang tidak ada di formulir ini.", "invalid-argument");
  });

  test("urutan galat: profil, foto, jenjang, persetujuan, jawaban", () => {
    const burukData = kiriman({ data: {}, isian: { asing: { teks: "x" } } });
    const burukKonfig = konfig({ jenjang: ["s2"] });
    ditolak(burukData, keadaan({ profil: undefined, konfig: burukKonfig }), A.GALAT_PROFIL, "failed-precondition");
    ditolak(burukData, keadaan({ profil: profilLengkap("sma"), konfig: burukKonfig }), A.GALAT_FOTO_AKUN_BELUM, "failed-precondition");
    ditolak(burukData, keadaan({ konfig: burukKonfig }), A.GALAT_JENJANG, "failed-precondition");
    ditolak(burukData, keadaan(), D.GALAT_VERSI, "invalid-argument");
    ditolak(kiriman({ isian: { asing: { teks: "x" } } }), keadaan(), "Jawaban memuat pertanyaan yang tidak ada di formulir ini.", "invalid-argument");
  });

  test("jenjang hanya diperiksa untuk pendaftar baru", () => {
    const s = keadaan({ konfig: konfig({ jenjang: ["s2"] }) });
    ditolak(kiriman(), s, A.GALAT_JENJANG);
    assert.equal(U.susunPendaftaran(kiriman(), { ...s, lama: { data: {} } }).data.jenjang, "sma");
    ditolak(kiriman(), keadaan({ konfig: konfig({ jenjang: [] }) }), "Pendaftaran peserta belum dibuka.");
    ditolak(kiriman({ jenis: "seminar" }), keadaan({ konfig: konfig({ jenjang: [] }) }), "Pendaftaran belum dibuka.");
  });

  test("di bawah 18 ditentukan dari profil", () => {
    const s = keadaan({ profil: { ...profilAnak({ tanggalLahir: "2010-06-01" }), adaFoto: true } });
    ditolak(kiriman(), s, D.GALAT_IZIN_ORANG_TUA, "invalid-argument");
    const h = U.susunPendaftaran(kiriman({ data: { setuju: setuju("peserta", { izinOrangTua: true }) } }), s);
    assert.equal(h.data.setuju.izinOrangTua, true);
    ditolak(kiriman(), keadaan({ profil: { ...profilAnak({ setujuWali: false }), adaFoto: true } }), A.GALAT_PROFIL);
  });

  test("skema dokumen menolak data yang dirusak (pelindung dari tes yang selalu lolos)", () => {
    const k = kiriman();
    const { data } = U.susunPendaftaran(k, keadaan());
    for (const rusak of [
      { ...data, ekstra: 1 },
      { ...data, kampus: "Universitas Contoh" },
      { ...data, sekolah: undefined },
      { ...data, motivasi: "kolom lama" },
      { ...data, isian: { a: { teks: "x".repeat(3001) } } },
    ]) {
      const bersih = JSON.parse(JSON.stringify(rusak));
      assert.ok(S.periksaBentukDokumen("pendaftar", dokumen(k, bersih), "u1").length > 0, JSON.stringify(rusak).slice(0, 80));
    }
    assert.ok(S.periksaBentukDokumen("pendaftar", { ...dokumen(k, data), fotoPath: "foto/lain/u1/formal" }, "u1").length > 0);
    const sem = kiriman({ jenis: "seminar", data: { setuju: setuju("seminar") } });
    const dok = dokumen(sem, U.susunPendaftaran(sem, keadaan()).data);
    assert.ok(S.periksaBentukDokumen("pendaftar", { ...dok, fotoPath: "foto/prog-1/u1/formal" }, "u1").length > 0, "seminar tanpa foto");
  });
});
