// Kabar dan formulir (A-130): keputusan murni kelolaKabar (functions/src/bimbel/kabar/murni.ts) dan skema masukan simpan/jawab.
// Perilaku dengan Firestore dan Storage diuji di test/alur-bimbel-kabar.test.mjs (emulator).
import { test, describe } from "node:test";
import assert from "node:assert/strict";
import * as M from "../../lib/bimbel/kabar/murni.js";
import * as S from "../../lib/bimbel/skema.js";

const MULAI = Date.parse("2027-03-25T01:00:00Z");
const SAMPAI = Date.parse("2027-04-30T17:00:00Z");
const waktu = (ms) => ({ toMillis: () => ms });
/** Token acak nama berkas unik (A-138). */
const ACAK = "0123456789abcdef0123";

const pilihan = (id, label, opsi, lain = {}) => ({ id, label, jenis: "pilihan", wajib: false, opsi: opsi.map((o) => ({ id: o, label: o.toUpperCase() })), ...lain });
const teks = (id, label, lain = {}) => ({ id, label, jenis: "teks", wajib: false, ...lain });
const berkas = (id, label, lain = {}) => ({ id, label, jenis: "berkas", wajib: false, ...lain });

/** Formulir masukan (bentuk ringkas) contoh: status wajib, kampus dan bukti bersyarat pada status=ya, saran bebas, minat ganda. */
const formulirMasuk = () => ({
  pertanyaan: [
    pilihan("status", "Status SNBP", ["ya", "tidak", "belum"], { wajib: true }),
    teks("kampus", "Kampus", { wajib: true, maks: 50, tampilJika: { id: "status", nilai: "ya" } }),
    berkas("bukti", "Bukti", { tampilJika: { id: "status", nilai: "ya" } }),
    teks("saran", "Saran"),
    pilihan("minat", "Minat", ["to", "kj", "km"], { banyak: true }),
  ],
  syaratSertifikat: true,
});
const formulir = () => S.normalFormulirKabar(formulirMasuk());

const masukanSimpan = (lain = {}) => ({
  aksi: "simpan",
  programId: "prog-1",
  id: "snbp-2027",
  judul: "Formulir SNBP",
  isi: "Isi sebelum 30 April.",
  jenis: "formulir",
  popup: true,
  mulaiMs: MULAI,
  sampaiMs: SAMPAI,
  sasaran: { peran: [], kelas: [] },
  formulir: formulirMasuk(),
  ...lain,
});
const programBimbel = { jenis: "bimbel", kelas: ["A", "B", "C"] };
const programSeminar = { jenis: "seminar", kelas: [] };

/** Dokumen kabar tersimpan dari hasil rencana (untuk tes kunci setelah dijawab). */
function kabarTersimpan(isi, lain = {}) {
  return {
    judul: isi.judul,
    isi: isi.isi,
    jenis: isi.jenis,
    popup: isi.popup,
    mulai: waktu(isi.mulaiMs),
    sampai: isi.sampaiMs === null ? null : waktu(isi.sampaiMs),
    status: "terbit",
    sasaran: isi.sasaran,
    formulir: isi.formulir,
    sumber: "admin",
    rujukan: null,
    jumlahJawaban: 0,
    dibuat: waktu(MULAI),
    diperbarui: waktu(MULAI),
    terbitPada: waktu(MULAI),
    ...lain,
  };
}

const ok = (h) => {
  assert.equal(h.galat, null, h.galat?.pesan);
  return h;
};
const galat = (h, kode, pesan) => {
  assert.ok(h.galat, "seharusnya ditolak");
  assert.equal(h.galat.kode, kode);
  if (pesan !== undefined) assert.equal(h.galat.pesan, pesan);
};

describe("pesan galat persis kontrak (bagian 8.13)", () => {
  test("teks tetap", () => {
    assert.equal(M.GALAT_KABAR_TIDAK_ADA, "Kabar tidak ditemukan.");
    assert.equal(M.GALAT_PROGRAM_DIHAPUS, "Program sedang dihapus.");
    assert.equal(M.GALAT_JUDUL_PENDEK, "Judul kabar minimal 3 karakter.");
    assert.equal(M.GALAT_KELAS_SEMINAR, "Program seminar tidak punya kelas; kosongkan filter kelas.");
    assert.equal(M.GALAT_KELAS_TIDAK_ADA, "Kelas sasaran tidak ada di program ini.");
    assert.equal(M.GALAT_TERKUNCI_PERTANYAAN, "Formulir sudah dijawab; pertanyaan tidak bisa dihapus atau diubah jenisnya.");
    assert.equal(M.GALAT_TERKUNCI_WAJIB, "Formulir sudah dijawab; pertanyaan baru tidak boleh wajib.");
    assert.equal(M.GALAT_TERKUNCI_KABAR, "Kabar ini sudah dijawab; jenis, waktu mulai, dan syarat sertifikat tidak bisa diubah.");
    assert.equal(M.GALAT_SASARAN_SEMPIT, "Kabar ini sudah dijawab; sasarannya hanya bisa diperluas.");
    assert.equal(M.GALAT_BELUM_TERBIT, "Kabar ini belum terbit.");
    assert.equal(M.GALAT_HAPUS_DIJAWAB, "Kabar yang sudah dijawab tidak bisa dihapus. Tarik kabarnya saja.");
    assert.equal(M.GALAT_BUKAN_FORMULIR, "Kabar ini bukan formulir.");
    assert.equal(M.GALAT_BUKAN_ANGGOTA, "Formulir ini hanya untuk anggota program yang sudah diterima.");
    assert.equal(M.GALAT_DITARIK, "Kabar ini sudah ditarik.");
    assert.equal(M.GALAT_BELUM_DIBUKA, "Formulir ini belum dibuka.");
    assert.equal(M.GALAT_DITUTUP, "Formulir ini sudah ditutup.");
    assert.equal(M.GALAT_BUKAN_SASARAN, "Formulir ini bukan untuk kamu.");
    assert.equal(M.GALAT_BELUM_HADIR, "Survei ini hanya untuk peserta yang sudah tercatat hadir.");
    assert.equal(M.GALAT_PENERIMAAN_KOSONG, "Tulis isi pesannya, misalnya tautan grup WhatsApp.");
    assert.equal(M.GALAT_PERTANYAAN_TIDAK_DIKENAL, "Jawaban memuat pertanyaan yang tidak ada di formulir ini.");
    assert.equal(M.GALAT_ISIAN_SALAH_JENIS, "Bentuk jawaban tidak sesuai jenis pertanyaannya.");
    assert.equal(M.GALAT_OPSI_TIDAK_DIKENAL, "Pilihan jawaban tidak dikenal.");
    assert.equal(M.GALAT_SATU_PILIHAN, "Pertanyaan ini hanya boleh dijawab satu pilihan.");
    assert.equal(M.GALAT_BERKAS, "Berkas harus PDF, JPG, PNG, atau WebP dengan ukuran paling besar 2 MB.");
    assert.equal(M.GALAT_NAMA_BERKAS, "Nama berkas tidak valid.");
    assert.equal(M.GALAT_BERKAS_TIDAK_ADA, "Berkas tidak ditemukan.");
    assert.equal(M.GALAT_JAWABAN_TIDAK_ADA, "Jawaban tidak ditemukan.");
    assert.equal(M.galatWajib("Status"), 'Pertanyaan "Status" wajib diisi.');
    assert.equal(M.galatTeksPanjang("Kampus", 50), 'Jawaban "Kampus" maksimal 50 karakter.');
  });
});

describe("id dan jalur", () => {
  test("idJawaban dan jalurBerkasJawaban: nama tetap lama, atau nama unik dengan token acak (A-138)", () => {
    assert.equal(M.idJawaban("snbp-2027", "uid-1"), "snbp-2027_uid-1");
    assert.equal(M.jalurBerkasJawaban("prog-1", "uid-1", "snbp-2027", "bukti"), "jawaban/prog-1/uid-1/snbp-2027_bukti");
    assert.equal(M.jalurBerkasJawaban("prog-1", "uid-1", "snbp-2027", "bukti", ACAK), `jawaban/prog-1/uid-1/snbp-2027_bukti_${ACAK}`);
    for (const x of ["", "0123", ACAK.toUpperCase(), `${ACAK}0`, "../../foto/p/u/formal"]) {
      assert.throws(() => M.jalurBerkasJawaban("prog-1", "uid-1", "snbp-2027", "bukti", x), /acak/, x);
    }
  });

  test("jalurBerkasSah: hanya nama tetap lama atau nama unik untuk program, uid, kabar, dan pertanyaan itu", () => {
    const sah = (path, qid = "bukti") => M.jalurBerkasSah(path, "prog-1", "uid-1", "snbp-2027", qid);
    assert.equal(sah("jawaban/prog-1/uid-1/snbp-2027_bukti"), true, "nama tetap sebelum A-138");
    assert.equal(sah(`jawaban/prog-1/uid-1/snbp-2027_bukti_${ACAK}`), true);
    for (const x of [
      `jawaban/prog-1/uid-2/snbp-2027_bukti_${ACAK}`,
      `jawaban/prog-2/uid-1/snbp-2027_bukti_${ACAK}`,
      `jawaban/prog-1/uid-1/lain_bukti_${ACAK}`,
      `jawaban/prog-1/uid-1/snbp-2027_kampus_${ACAK}`,
      `jawaban/prog-1/uid-1/snbp-2027_bukti_${ACAK.toUpperCase()}`,
      `jawaban/prog-1/uid-1/snbp-2027_bukti_${ACAK.slice(1)}`,
      `jawaban/prog-1/uid-1/snbp-2027_bukti_${ACAK}/x`,
      "jawaban/prog-1/uid-1/snbp-2027_bukti_../../uid-2/snbp-2027_bukti",
      "jawaban/prog-1/uid-1/snbp-2027_bukti/../../uid-2/snbp-2027_bukti",
      "jawaban/prog-1/uid-1/snbp-2027_buktilain",
      "jawaban/prog-1/uid-1/snbp-2027_bukti_",
      "foto/prog-1/uid-1/formal",
      "",
      null,
      5,
    ]) {
      assert.equal(sah(x), false, String(x));
    }
    // Pertanyaan berawalan sama tidak tertukar: `b` tidak membuka berkas `bukti`.
    assert.equal(sah("jawaban/prog-1/uid-1/snbp-2027_bukti", "b"), false);
    assert.equal(sah(`jawaban/prog-1/uid-1/snbp-2027_b_${ACAK}`, "b"), true);
  });

  test("pola id kabar: tanpa garis bawah (pemisah id jawaban), 1..60, diawali huruf atau angka", () => {
    const re = new RegExp(S.POLA.idKabar);
    for (const x of ["a", "snbp-2027", "Pengumuman-1", "x".repeat(60), "jadwal-A-pu-1-1804741200000"]) assert.ok(re.test(x), x);
    for (const x of ["", "-a", "snbp_2027", "x".repeat(61), "a b", "a/b", "a.b"]) assert.ok(!re.test(x), x);
    const qid = new RegExp(S.POLA.idPertanyaan);
    for (const x of ["status", "q1", "x".repeat(12)]) assert.ok(qid.test(x), x);
    for (const x of ["", "Status", "q_1", "q-1", "x".repeat(13)]) assert.ok(!qid.test(x), x);
  });

  test("kunci bacaanKabar: `{programId}/{kabarId}`, `_` untuk kabar umum", () => {
    const re = new RegExp(S.POLA.kunciBacaanKabar);
    for (const x of ["prog-1/snbp-2027", "_/Pengumuman-1", "prog_uji/a"]) assert.ok(re.test(x), x);
    for (const x of ["snbp-2027", "/a", "_/", "prog-1/a_b", "prog-1/a/b", "__/a"]) assert.ok(!re.test(x), x);
  });

  test("kunci bacaanKabar bernomor terbitan: detik terbit sesudah @, dan kunci lama tanpa @ tetap sah (A-217)", () => {
    const re = new RegExp(S.POLA.kunciBacaanKabar);
    for (const x of ["_/a@1767225600", "prog-1/snbp-2027@1767225600", "prog-1/snbp-2027"]) assert.ok(re.test(x), x);
    for (const x of ["_/a@", "_/a@x", "_/a@-1", "_/a@1.5", "_/a@1@2", "@1767225600", "_/a@1767225600000"]) assert.ok(!re.test(x), x);
    // Kunci terpanjang yang bisa dibuat (id program 128, id kabar 60, 12 angka) masih diterima dokumennya.
    const terpanjang = `${"p".repeat(128)}/${"k".repeat(60)}@${"9".repeat(12)}`;
    const dok = { terakhirDilihat: waktu(MULAI), dikonfirmasi: [terpanjang, "_/a"], diperbarui: waktu(MULAI) };
    assert.deepEqual(S.periksaBentukDokumen("bacaanKabar", dok, "uid-1"), []);
  });
});

describe("anggota dan sasaran", () => {
  test("anggotaDariPendaftar: hanya status diterima; peran kosong dibaca peserta; kelas hanya untuk peserta", () => {
    assert.deepEqual(M.anggotaDariPendaftar({ status: "diterima", peran: "peserta", kelas: "A" }), { peran: "peserta", kelas: "A" });
    assert.deepEqual(M.anggotaDariPendaftar({ status: "diterima", kelas: "B" }), { peran: "peserta", kelas: "B" });
    assert.deepEqual(M.anggotaDariPendaftar({ status: "diterima", peran: "tentor", kelas: "A" }), { peran: "tentor", kelas: null });
    assert.deepEqual(M.anggotaDariPendaftar({ status: "diterima", peran: "peserta", kelas: null }), { peran: "peserta", kelas: null });
    for (const d of [null, undefined, {}, { status: "menunggu" }, { status: "ditolak" }, { status: "diterima", peran: "admin" }]) {
      assert.equal(M.anggotaDariPendaftar(d), null, JSON.stringify(d));
    }
  });

  test("sasaranCocok: kosong berarti semua; kelas hanya menyaring peserta; peserta tanpa kelas tidak cocok sasaran berkelas", () => {
    const semua = { peran: [], kelas: [] };
    const pA = { peran: "peserta", kelas: "A" };
    const pTanpa = { peran: "peserta", kelas: null };
    const tentor = { peran: "tentor", kelas: null };
    assert.ok(M.sasaranCocok(semua, pA) && M.sasaranCocok(semua, tentor) && M.sasaranCocok(semua, pTanpa));
    assert.ok(M.sasaranCocok({ peran: ["peserta"], kelas: [] }, pA));
    assert.ok(!M.sasaranCocok({ peran: ["peserta"], kelas: [] }, tentor));
    assert.ok(M.sasaranCocok({ peran: [], kelas: ["A"] }, pA));
    assert.ok(!M.sasaranCocok({ peran: [], kelas: ["B"] }, pA));
    assert.ok(!M.sasaranCocok({ peran: [], kelas: ["A"] }, pTanpa));
    assert.ok(M.sasaranCocok({ peran: [], kelas: ["B"] }, tentor), "staf tidak disaring kelas");
    assert.ok(M.sasaranCocok({ peran: ["peserta", "tentor"], kelas: ["B"] }, tentor));
    assert.ok(!M.sasaranCocok({ peran: ["peserta", "fasilitator"], kelas: ["B"] }, tentor));
  });

  test("sasaranMeluas: kosong selalu meluas; dari kosong ke berisi menyempit; superset meluas", () => {
    const s = (peran, kelas) => ({ peran, kelas });
    assert.ok(M.sasaranMeluas(s(["peserta"], ["A"]), s([], [])));
    assert.ok(M.sasaranMeluas(s(["peserta"], ["A"]), s(["peserta", "tentor"], ["A", "B"])));
    assert.ok(M.sasaranMeluas(s([], []), s([], [])));
    assert.ok(!M.sasaranMeluas(s([], []), s(["peserta"], [])));
    assert.ok(!M.sasaranMeluas(s([], []), s([], ["A"])));
    assert.ok(!M.sasaranMeluas(s(["peserta", "tentor"], []), s(["peserta"], [])));
    assert.ok(!M.sasaranMeluas(s([], ["A", "B"]), s([], ["A"])));
  });

  test("sasaranDari: bentuk rusak dibaca sebagai semua", () => {
    assert.deepEqual(M.sasaranDari(undefined), { peran: [], kelas: [] });
    assert.deepEqual(M.sasaranDari({ peran: ["peserta", 5], kelas: "A" }), { peran: ["peserta"], kelas: [] });
  });
});

describe("syaratBerlaku: survei sertifikat seminar hanya untuk yang tercatat hadir (A-217)", () => {
  const survei = { formulir: { pertanyaan: [], syaratSertifikat: true } };
  const hadir = { waktu: waktu(MULAI), cara: "qr", olehUid: null };

  test("pendaftar seminar tanpa catatan hadir tidak terkena; yang hadir terkena", () => {
    assert.equal(M.syaratBerlaku(survei, { jenis: "seminar", hadir }), true);
    for (const h of [undefined, null, true, "ya", []]) assert.equal(M.syaratBerlaku(survei, { jenis: "seminar", hadir: h }), false, String(h));
  });

  test("bimbel, kabar tanpa syarat sertifikat, dan pendaftaran yang tidak ada tidak ikut disaring", () => {
    assert.equal(M.syaratBerlaku(survei, { jenis: "bimbel" }), true);
    assert.equal(M.syaratBerlaku(survei, undefined), true);
    assert.equal(M.syaratBerlaku(survei, null), true);
    for (const k of [{ formulir: { pertanyaan: [], syaratSertifikat: false } }, { formulir: null }, {}]) {
      assert.equal(M.syaratBerlaku(k, { jenis: "seminar" }), true, JSON.stringify(k));
    }
  });
});

describe("skema masukan simpan (formulir ringkas, normalisasi, silang)", () => {
  test("contoh sah lolos; normalFormulirKabar mengisi bawaan", () => {
    assert.deepEqual(S.periksaMasukan("kelolaKabar", masukanSimpan()), []);
    const f = formulir();
    assert.deepEqual(f.pertanyaan[3], { id: "saran", label: "Saran", keterangan: "", jenis: "teks", wajib: false, banyak: false, opsi: [], maks: 300, tampilJika: null });
    assert.equal(f.pertanyaan[2].maks, null);
    assert.equal(f.pertanyaan[0].maks, null);
    assert.equal(f.pertanyaan[1].maks, 50);
    assert.equal(f.syaratSertifikat, true);
  });

  const tolak = (ubah, pecahan) => {
    const m = masukanSimpan();
    ubah(m);
    const g = S.periksaMasukan("kelolaKabar", m);
    assert.ok(g.some((x) => x.includes(pecahan)), `galat "${pecahan}" tidak ada di: ${g.join(" | ")}`);
  };

  test("formulir: aturan per jenis dan pertanyaan bersyarat satu tingkat", () => {
    tolak((m) => (m.formulir.pertanyaan[0].opsi = m.formulir.pertanyaan[0].opsi.slice(0, 1)), "Pertanyaan pilihan butuh 2 sampai 10 opsi.");
    tolak((m) => (m.formulir.pertanyaan[3].opsi = [{ id: "a", label: "A" }]), "hanya untuk pertanyaan pilihan");
    tolak((m) => (m.formulir.pertanyaan[3].banyak = true), "hanya untuk pertanyaan pilihan");
    tolak((m) => (m.formulir.pertanyaan[2].maks = 10), "maks");
    tolak((m) => (m.formulir.pertanyaan[0].maks = 10), "maks");
    tolak((m) => (m.formulir.pertanyaan[0].tampilJika = { id: "minat", nilai: "to" }), "Pertanyaan bersyarat hanya boleh merujuk");
    tolak((m) => (m.formulir.pertanyaan[3].tampilJika = { id: "kampus", nilai: "ya" }), "Pertanyaan bersyarat hanya boleh merujuk");
    tolak((m) => (m.formulir.pertanyaan[3].tampilJika = { id: "saran", nilai: "ya" }), "Pertanyaan bersyarat hanya boleh merujuk");
    // Rantai status, lanjut, saran: "lanjut" pertanyaan pilihan satu jawaban di atas "saran", jadi yang salah hanya tingkatnya.
    const rantai = (m, syaratLanjut) => {
      m.formulir.pertanyaan.splice(3, 0, pilihan("lanjut", "Daftar ulang", ["ya", "tidak"], syaratLanjut));
      m.formulir.pertanyaan[4].tampilJika = { id: "lanjut", nilai: "ya" };
    };
    tolak((m) => rantai(m, { tampilJika: { id: "status", nilai: "ya" } }), "yang tidak bersyarat");
    const datar = masukanSimpan();
    rantai(datar, {});
    assert.deepEqual(S.periksaMasukan("kelolaKabar", datar), [], "tanpa syarat di tengahnya, rujukan yang sama diterima");
    tolak((m) => (m.formulir.pertanyaan[3].tampilJika = { id: "status", nilai: "zz" }), "bukan opsi pertanyaan yang dirujuk");
    tolak((m) => m.formulir.pertanyaan.push(berkas("b2", "B2"), berkas("b3", "B3")), "Paling banyak 2 pertanyaan unggah berkas per formulir.");
    tolak((m) => (m.formulir.pertanyaan[3].id = "status"), "Daftar memuat duplikat.");
    tolak((m) => (m.formulir.pertanyaan[0].opsi[1].id = m.formulir.pertanyaan[0].opsi[0].id), "Daftar memuat duplikat.");
    tolak((m) => (m.formulir.pertanyaan = []), "jumlah harus 1..20");
    tolak((m) => (m.formulir.pertanyaan = Array.from({ length: 21 }, (_, i) => teks(`q${i}`, `Q${i}`))), "jumlah harus 1..20");
    tolak((m) => (m.formulir.pertanyaan[3].maks = 2001), "maks");
    tolak((m) => (m.formulir.pertanyaan[3].label = "  "), "label");
  });

  test("silang: jenis dan formulir, waktu, kabar umum, sasaran", () => {
    tolak((m) => (m.formulir = null), "Kabar formulir butuh minimal satu pertanyaan.");
    tolak((m) => (m.jenis = "info"), "Kabar info tidak punya formulir.");
    tolak((m) => (m.sampaiMs = m.mulaiMs), "Waktu selesai harus setelah waktu mulai.");
    tolak((m) => Object.assign(m, { programId: null }), "Kabar umum hanya berupa info");
    tolak((m) => Object.assign(m, { programId: null, jenis: "info", formulir: null, sasaran: { peran: ["peserta"], kelas: [] } }), "Kabar umum hanya berupa info");
    tolak((m) => (m.sasaran = { peran: ["tentor"], kelas: ["A"] }), "Filter kelas hanya berlaku untuk peserta.");
    tolak((m) => (m.sasaran = { peran: ["admin"], kelas: [] }), "nilai tidak dikenal");
    tolak((m) => (m.sasaran = { peran: [], kelas: ["A", "A"] }), "Daftar memuat duplikat.");
    tolak((m) => (m.judul = "ab"), "panjang harus 3..120");
    tolak((m) => (m.isi = "x".repeat(5001)), "panjang harus 0..5000");
    tolak((m) => (m.id = "a_b"), "bentuk tidak sah");
    assert.deepEqual(S.periksaMasukan("kelolaKabar", masukanSimpan({ programId: null, jenis: "info", formulir: null, sampaiMs: null })), []);
    assert.deepEqual(S.periksaMasukan("kelolaKabar", masukanSimpan({ sasaran: { peran: ["peserta", "tentor"], kelas: ["A"] } })), []);
  });
});

describe("rencanaSimpan", () => {
  test("baru: judul dipangkas, isi dinormalkan, sasaran diurutkan menurut enum dan urutan kelas program", () => {
    const h = ok(
      M.rencanaSimpan(masukanSimpan({ judul: "  Formulir SNBP  ", isi: "a\r\nb  ", sasaran: { peran: ["tentor", "peserta"], kelas: ["C", "A"] } }), programBimbel, null),
    );
    assert.equal(h.isi.judul, "Formulir SNBP");
    assert.equal(h.isi.isi, "a\nb");
    assert.deepEqual(h.isi.sasaran, { peran: ["peserta", "tentor"], kelas: ["A", "C"] });
    assert.deepEqual(h.isi.formulir, formulir());
    assert.equal(h.isi.mulaiMs, MULAI);
    assert.equal(h.isi.sampaiMs, SAMPAI);
  });

  test("judul kosong setelah dipangkas, kelas tak dikenal, dan kelas di seminar ditolak", () => {
    galat(M.rencanaSimpan(masukanSimpan({ judul: "  ab  " }), programBimbel, null), "invalid-argument", M.GALAT_JUDUL_PENDEK);
    galat(M.rencanaSimpan(masukanSimpan({ sasaran: { peran: [], kelas: ["Z"] } }), programBimbel, null), "invalid-argument", M.GALAT_KELAS_TIDAK_ADA);
    galat(M.rencanaSimpan(masukanSimpan({ sasaran: { peran: [], kelas: ["A"] } }), programSeminar, null), "invalid-argument", M.GALAT_KELAS_SEMINAR);
    ok(M.rencanaSimpan(masukanSimpan({ sasaran: { peran: ["tentor"], kelas: [] } }), programSeminar, null));
    ok(M.rencanaSimpan(masukanSimpan({ programId: null, jenis: "info", formulir: null }), null, null));
  });

  test("belum dijawab: semua boleh berubah", () => {
    const awal = ok(M.rencanaSimpan(masukanSimpan(), programBimbel, null)).isi;
    const lama = kabarTersimpan(awal);
    const m = masukanSimpan({ mulaiMs: MULAI + 1000, formulir: { pertanyaan: [teks("lain", "Lain", { wajib: true })], syaratSertifikat: false } });
    ok(M.rencanaSimpan(m, programBimbel, lama));
    ok(M.rencanaSimpan(masukanSimpan({ jenis: "info", formulir: null }), programBimbel, lama));
  });

  describe("sudah dijawab (jumlahJawaban > 0)", () => {
    const awal = ok(M.rencanaSimpan(masukanSimpan({ sasaran: { peran: ["peserta"], kelas: ["A"] } }), programBimbel, null)).isi;
    const lama = kabarTersimpan(awal, { jumlahJawaban: 3 });
    const ubahForm = (f) => {
      const x = formulirMasuk();
      f(x);
      return masukanSimpan({ sasaran: { peran: ["peserta"], kelas: ["A"] }, formulir: x });
    };

    test("boleh: judul, isi, sampai, popup, label, keterangan, label opsi, pertanyaan tambahan tidak wajib, sasaran diperluas", () => {
      ok(M.rencanaSimpan(masukanSimpan({ judul: "Judul baru", isi: "isi baru", popup: false, sampaiMs: null, sasaran: { peran: ["peserta"], kelas: ["A"] } }), programBimbel, lama));
      ok(
        M.rencanaSimpan(
          ubahForm((f) => {
            f.pertanyaan[0].label = "Status SNBP kamu";
            f.pertanyaan[0].keterangan = "Pilih satu.";
            f.pertanyaan[0].opsi[0].label = "Ya, lolos";
            f.pertanyaan.push(teks("tambah", "Tambahan"));
          }),
          programBimbel,
          lama,
        ),
      );
      ok(M.rencanaSimpan(masukanSimpan({ sasaran: { peran: [], kelas: [] } }), programBimbel, lama));
      ok(M.rencanaSimpan(masukanSimpan({ sasaran: { peran: ["peserta", "tentor"], kelas: ["A", "B"] } }), programBimbel, lama));
    });

    test("terkunci: jenis, mulai, syaratSertifikat", () => {
      const k = "failed-precondition";
      galat(M.rencanaSimpan(masukanSimpan({ jenis: "info", formulir: null, sasaran: { peran: ["peserta"], kelas: ["A"] } }), programBimbel, lama), k, M.GALAT_TERKUNCI_KABAR);
      galat(M.rencanaSimpan(masukanSimpan({ mulaiMs: MULAI + 1, sasaran: { peran: ["peserta"], kelas: ["A"] } }), programBimbel, lama), k, M.GALAT_TERKUNCI_KABAR);
      galat(M.rencanaSimpan(ubahForm((f) => (f.syaratSertifikat = false)), programBimbel, lama), k, M.GALAT_TERKUNCI_KABAR);
    });

    test("terkunci: inti pertanyaan lama (hapus, urutan, jenis, wajib, banyak, maks, tampilJika, id opsi) dan tambahan wajib", () => {
      const k = "failed-precondition";
      const p = M.GALAT_TERKUNCI_PERTANYAAN;
      galat(M.rencanaSimpan(ubahForm((f) => f.pertanyaan.pop()), programBimbel, lama), k, p);
      galat(M.rencanaSimpan(ubahForm((f) => f.pertanyaan.reverse()), programBimbel, lama), k, p);
      galat(M.rencanaSimpan(ubahForm((f) => Object.assign(f.pertanyaan[3], { jenis: "berkas", maks: null })), programBimbel, lama), k, p);
      galat(M.rencanaSimpan(ubahForm((f) => (f.pertanyaan[3].wajib = true)), programBimbel, lama), k, p);
      galat(M.rencanaSimpan(ubahForm((f) => (f.pertanyaan[4].banyak = false)), programBimbel, lama), k, p);
      galat(M.rencanaSimpan(ubahForm((f) => (f.pertanyaan[1].maks = 60)), programBimbel, lama), k, p);
      galat(M.rencanaSimpan(ubahForm((f) => (f.pertanyaan[1].tampilJika = { id: "status", nilai: "tidak" })), programBimbel, lama), k, p);
      galat(M.rencanaSimpan(ubahForm((f) => f.pertanyaan[4].opsi.push({ id: "baru", label: "Baru" })), programBimbel, lama), k, p);
      galat(M.rencanaSimpan(ubahForm((f) => (f.pertanyaan[4].opsi[0].id = "ganti")), programBimbel, lama), k, p);
      // Pertanyaan baru yang wajib mendapat pesan sendiri: tidak ada pertanyaan yang dihapus atau diubah jenisnya (A-217).
      galat(M.rencanaSimpan(ubahForm((f) => f.pertanyaan.push(teks("tambah", "Tambahan", { wajib: true }))), programBimbel, lama), k, M.GALAT_TERKUNCI_WAJIB);
    });

    test("terkunci: sasaran menyempit", () => {
      galat(M.rencanaSimpan(masukanSimpan({ sasaran: { peran: ["peserta"], kelas: [] } }), programBimbel, kabarTersimpan(awal, { jumlahJawaban: 1, sasaran: { peran: [], kelas: [] } })), "failed-precondition", M.GALAT_SASARAN_SEMPIT);
      galat(M.rencanaSimpan(masukanSimpan({ sasaran: { peran: ["tentor"], kelas: [] } }), programBimbel, lama), "failed-precondition", M.GALAT_SASARAN_SEMPIT);
    });
  });
});

describe("periksaTerbuka", () => {
  const dasar = () => ({ status: "terbit", jenis: "formulir", formulir: formulir(), mulai: waktu(MULAI), sampai: waktu(SAMPAI) });
  test("terbuka pada [mulai, sampai); sampai null tanpa batas", () => {
    assert.equal(M.periksaTerbuka(dasar(), MULAI), null);
    assert.equal(M.periksaTerbuka(dasar(), SAMPAI - 1), null);
    assert.equal(M.periksaTerbuka({ ...dasar(), sampai: null }, SAMPAI + 1e10), null);
  });
  test("urutan galat: tidak ada/draf, ditarik, bukan formulir, belum dibuka, ditutup", () => {
    assert.deepEqual(M.periksaTerbuka(null, MULAI), { kode: "not-found", pesan: M.GALAT_KABAR_TIDAK_ADA });
    assert.deepEqual(M.periksaTerbuka({ ...dasar(), status: "draf" }, MULAI), { kode: "not-found", pesan: M.GALAT_KABAR_TIDAK_ADA });
    assert.deepEqual(M.periksaTerbuka({ ...dasar(), status: "arsip" }, MULAI), { kode: "not-found", pesan: M.GALAT_KABAR_TIDAK_ADA });
    assert.deepEqual(M.periksaTerbuka({ ...dasar(), status: "ditarik" }, MULAI), { kode: "failed-precondition", pesan: M.GALAT_DITARIK });
    assert.deepEqual(M.periksaTerbuka({ ...dasar(), jenis: "info", formulir: null }, MULAI), { kode: "failed-precondition", pesan: M.GALAT_BUKAN_FORMULIR });
    assert.deepEqual(M.periksaTerbuka(dasar(), MULAI - 1), { kode: "failed-precondition", pesan: M.GALAT_BELUM_DIBUKA });
    assert.deepEqual(M.periksaTerbuka(dasar(), SAMPAI), { kode: "failed-precondition", pesan: M.GALAT_DITUTUP });
  });
});

describe("putuskanIsian", () => {
  const jalur = (qid) => `jawaban/prog-1/uid-1/snbp-2027_${qid}`;
  const pdf = { tipe: "application/pdf", nama: "bukti.pdf", ukuran: 1234 };
  const putus = (masukan, baru = {}, lama = null) => M.putuskanIsian(formulir(), masukan, baru, lama, jalur);

  test("jawaban lengkap: pertanyaan bersyarat tampil, berkas baru ditulis, pilihan disimpan menurut urutan opsi", () => {
    const h = ok(
      putus({ status: { pilihan: ["ya"] }, kampus: { teks: "  UI  " }, saran: { teks: "" }, minat: { pilihan: ["kj", "to"] } }, { bukti: pdf }),
    );
    assert.deepEqual(h.isian, {
      status: { pilihan: ["ya"] },
      kampus: { teks: "UI" },
      bukti: { berkas: { path: jalur("bukti"), nama: "bukti.pdf", tipe: "application/pdf", ukuran: 1234 } },
      minat: { pilihan: ["to", "kj"] },
    });
    assert.deepEqual(h.tulis, ["bukti"]);
    assert.deepEqual(h.buang, []);
  });

  test("pertanyaan tersembunyi dibuang, termasuk berkas lamanya; wajib tersembunyi tidak ditagih", () => {
    const lama = { status: { pilihan: ["ya"] }, kampus: { teks: "UI" }, bukti: { berkas: { path: jalur("bukti"), nama: "b.pdf", tipe: "application/pdf", ukuran: 9 } } };
    const h = ok(putus({ status: { pilihan: ["tidak"] }, kampus: { teks: "UI" } }, {}, lama));
    assert.deepEqual(h.isian, { status: { pilihan: ["tidak"] } });
    assert.deepEqual(h.buang, ["bukti"]);
    assert.deepEqual(h.tulis, []);
  });

  test("kirim ulang tanpa berkas mempertahankan berkas lama; berkas baru menggantikannya", () => {
    const b = { path: jalur("bukti"), nama: "lama.pdf", tipe: "application/pdf", ukuran: 9 };
    const lama = { status: { pilihan: ["ya"] }, kampus: { teks: "UI" }, bukti: { berkas: b } };
    const tetap = ok(putus({ status: { pilihan: ["ya"] }, kampus: { teks: "ITB" } }, {}, lama));
    assert.deepEqual(tetap.isian.bukti, { berkas: b });
    assert.deepEqual(tetap.tulis, []);
    const ganti = ok(putus({ status: { pilihan: ["ya"] }, kampus: { teks: "ITB" } }, { bukti: pdf }, lama));
    assert.equal(ganti.isian.bukti.berkas.nama, "bukti.pdf");
    assert.deepEqual(ganti.tulis, ["bukti"]);
  });

  test("wajib: pilihan kosong, teks kosong, spasi saja, atau karakter tak terlihat saja ditolak dengan label pertanyaan", () => {
    galat(putus({}), "invalid-argument", M.galatWajib("Status SNBP"));
    galat(putus({ status: { pilihan: [] } }), "invalid-argument", M.galatWajib("Status SNBP"));
    galat(putus({ status: { pilihan: ["ya"] }, kampus: { teks: "   " } }), "invalid-argument", M.galatWajib("Kampus"));
    galat(putus({ status: { pilihan: ["ya"] }, kampus: { teks: "\u200B\u200B\u200B" } }), "invalid-argument", M.galatWajib("Kampus"));
    galat(putus({ status: { pilihan: ["ya"] } }), "invalid-argument", M.galatWajib("Kampus"));
  });

  test("bentuk, opsi, dan panjang", () => {
    galat(putus({ status: { pilihan: ["tidak"] }, lain: { teks: "x" } }), "invalid-argument", M.GALAT_PERTANYAAN_TIDAK_DIKENAL);
    galat(putus({ status: { teks: "ya" } }), "invalid-argument", M.GALAT_ISIAN_SALAH_JENIS);
    galat(putus({ status: { pilihan: ["tidak"] }, saran: { pilihan: ["to"] } }), "invalid-argument", M.GALAT_ISIAN_SALAH_JENIS);
    galat(putus({ status: { pilihan: ["tidak"] }, bukti: { teks: "x" } }), "invalid-argument", M.GALAT_ISIAN_SALAH_JENIS);
    galat(putus({ status: { pilihan: ["tidak"] } }, { saran: pdf }), "invalid-argument", M.GALAT_ISIAN_SALAH_JENIS);
    galat(putus({ status: { pilihan: ["tidak"] } }, { lain: pdf }), "invalid-argument", M.GALAT_PERTANYAAN_TIDAK_DIKENAL);
    galat(putus({ status: { pilihan: ["zz"] } }), "invalid-argument", M.GALAT_OPSI_TIDAK_DIKENAL);
    galat(putus({ status: { pilihan: ["ya", "tidak"] } }), "invalid-argument", M.GALAT_SATU_PILIHAN);
    galat(putus({ status: { pilihan: ["ya"] }, kampus: { teks: "x".repeat(51) } }), "invalid-argument", M.galatTeksPanjang("Kampus", 50));
    ok(putus({ status: { pilihan: ["ya"] }, kampus: { teks: "x".repeat(50) } }));
    ok(putus({ status: { pilihan: ["tidak"] }, saran: { teks: "y".repeat(300) } }));
    galat(putus({ status: { pilihan: ["tidak"] }, saran: { teks: "y".repeat(301) } }), "invalid-argument", M.galatTeksPanjang("Saran", 300));
  });

  test("berkas untuk pertanyaan tersembunyi tidak ditulis", () => {
    const h = ok(putus({ status: { pilihan: ["tidak"] } }, { bukti: pdf }));
    assert.deepEqual(h.tulis, []);
    assert.equal(h.isian.bukti, undefined);
  });

  test("berkasLepas: berkas lama yang diganti atau tersembunyi; yang dipertahankan dan jalur rusak tidak", () => {
    const lamaB = { path: jalur("bukti"), nama: "lama.pdf", tipe: "application/pdf", ukuran: 9 };
    const lama = { status: { pilihan: ["ya"] }, kampus: { teks: "UI" }, bukti: { berkas: lamaB } };
    const sah = (qid, path) => M.jalurBerkasSah(path, "prog-1", "uid-1", "snbp-2027", qid);
    const tetapDari = (isian) => ok(putus({ status: { pilihan: ["ya"] }, kampus: { teks: "ITB" } }, {}, isian)).isian;
    const jalurUnik = (qid) => M.jalurBerkasJawaban("prog-1", "uid-1", "snbp-2027", qid, ACAK);
    const ganti = ok(M.putuskanIsian(formulir(), { status: { pilihan: ["ya"] }, kampus: { teks: "ITB" } }, { bukti: pdf }, lama, jalurUnik));
    assert.equal(ganti.isian.bukti.berkas.path, jalurUnik("bukti"));
    assert.deepEqual(M.berkasLepas(lama, ganti.isian, sah), [jalur("bukti")], "diganti berkas baru");
    assert.deepEqual(M.berkasLepas(ganti.isian, tetapDari(ganti.isian), sah), [], "berkas unik yang dipertahankan");
    const tetap = ok(putus({ status: { pilihan: ["ya"] }, kampus: { teks: "ITB" } }, {}, lama));
    assert.deepEqual(M.berkasLepas(lama, tetap.isian, sah), [], "dipertahankan");
    const sembunyi = ok(putus({ status: { pilihan: ["tidak"] } }, {}, lama));
    assert.deepEqual(M.berkasLepas(lama, sembunyi.isian, sah), [jalur("bukti")], "pertanyaannya kini tersembunyi");
    assert.deepEqual(M.berkasLepas(null, ganti.isian, sah), [], "kiriman pertama");
    const rusak = { bukti: { berkas: { ...lamaB, path: "jawaban/prog-1/uid-2/snbp-2027_bukti" } }, kampus: { berkas: { ...lamaB, path: jalur("kampus") } } };
    assert.deepEqual(M.berkasLepas(rusak, {}, sah), [jalur("kampus")], "jalur milik orang lain tidak pernah dihapus");
  });

  test("isian hasil selalu lolos skema dokumen jawaban", () => {
    const h = ok(putus({ status: { pilihan: ["ya"] }, kampus: { teks: "UI" }, minat: { pilihan: ["km"] } }, { bukti: pdf }));
    const dok = { uid: "uid-1", kabarId: "snbp-2027", isian: h.isian, dikirim: waktu(MULAI), diperbarui: waktu(MULAI) };
    // Jalur berkas di dokumen memakai programId dari id dokumen jawaban; periksaBentukDokumen memeriksa uid dan kabarId.
    const galatDok = S.periksaBentukDokumen("jawaban", dok, "snbp-2027_uid-1");
    assert.deepEqual(galatDok, []);
    const unik = M.putuskanIsian(formulir(), { status: { pilihan: ["ya"] }, kampus: { teks: "UI" } }, { bukti: pdf }, null, (qid) => M.jalurBerkasJawaban("prog-1", "uid-1", "snbp-2027", qid, ACAK));
    assert.equal(unik.isian.bukti.berkas.path, `jawaban/prog-1/uid-1/snbp-2027_bukti_${ACAK}`);
    assert.deepEqual(S.periksaBentukDokumen("jawaban", { ...dok, isian: unik.isian }, "snbp-2027_uid-1"), []);
  });
});

describe("kabarBerubah (A-139)", () => {
  const awal = () => ({ status: "terbit", diperbarui: waktu(MULAI), formulir: formulir(), jumlahJawaban: 1 });
  test("status, diperbarui, atau formulir berbeda; jumlahJawaban tidak dihitung", () => {
    assert.equal(M.kabarBerubah(awal(), awal()), false);
    assert.equal(M.kabarBerubah(awal(), { ...awal(), jumlahJawaban: 7 }), false, "kiriman pertama orang lain");
    assert.equal(M.kabarBerubah(awal(), { ...awal(), status: "ditarik" }), true);
    assert.equal(M.kabarBerubah(awal(), { ...awal(), diperbarui: waktu(MULAI + 1) }), true);
    const f = formulir();
    f.pertanyaan[0].wajib = !f.pertanyaan[0].wajib;
    assert.equal(M.kabarBerubah(awal(), { ...awal(), formulir: f }), true);
    assert.equal(M.kabarBerubah(awal(), { ...awal(), formulir: null }), true);
  });
});

describe("berkas jawaban", () => {
  const PDF = Buffer.from("%PDF-1.4\n%\xE2\xE3\n1 0 obj<<>>endobj\ntrailer<<>>\n%%EOF\n", "latin1");
  const PNG = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0, 0, 0, 0x0d, 0x49, 0x48, 0x44, 0x52]);
  const JPEG = Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0, 0x10, 0x4a, 0x46, 0x49, 0x46, 0, 1]);
  const WEBP = Buffer.concat([Buffer.from("RIFF"), Buffer.from([0x10, 0, 0, 0]), Buffer.from("WEBPVP8 ")]);

  test("deteksiTipeBerkas menurut tanda tangan byte", () => {
    assert.equal(M.deteksiTipeBerkas(PDF), "application/pdf");
    assert.equal(M.deteksiTipeBerkas(PNG), "image/png");
    assert.equal(M.deteksiTipeBerkas(JPEG), "image/jpeg");
    assert.equal(M.deteksiTipeBerkas(WEBP), "image/webp");
    for (const x of [Buffer.from("<html>"), Buffer.from("%PDF"), Buffer.from("GIF89a"), Buffer.alloc(0), null, "teks"]) assert.equal(M.deteksiTipeBerkas(x), null);
  });

  test("dekodeBerkasJawaban: base64 kanonik, tipe dinyatakan harus sama, ukuran 1..2 MiB, tanpa awalan data:", () => {
    const b64 = PDF.toString("base64");
    const h = M.dekodeBerkasJawaban(b64, "application/pdf");
    assert.equal(h.galat, null);
    assert.equal(h.tipe, "application/pdf");
    assert.deepEqual(h.byte, PDF);
    assert.equal(M.dekodeBerkasJawaban(PNG.toString("base64"), "image/png").galat, null);
    const gagal = (s, t) => assert.equal(M.dekodeBerkasJawaban(s, t).galat, M.GALAT_BERKAS, `${String(s).slice(0, 20)} ${t}`);
    gagal(b64, "image/png");
    gagal(PNG.toString("base64"), "application/pdf");
    gagal(Buffer.from("<html><script>").toString("base64"), "application/pdf");
    gagal(`data:application/pdf;base64,${b64}`, "application/pdf");
    gagal(b64.replace(/=+$/, ""), "application/pdf");
    gagal(` ${b64}`, "application/pdf");
    gagal("", "application/pdf");
    gagal(5, "application/pdf");
    gagal(PDF.toString("base64url").replace(/=+$/, "") + "-_", "application/pdf");
    const besar = Buffer.concat([PDF, Buffer.alloc(2 * 1024 * 1024 - PDF.length + 1)]);
    gagal(besar.toString("base64"), "application/pdf");
    const pas = Buffer.concat([PDF, Buffer.alloc(2 * 1024 * 1024 - PDF.length)]);
    assert.equal(M.dekodeBerkasJawaban(pas.toString("base64"), "application/pdf").galat, null);
    gagal("A".repeat(S.panjangBase64Maks(2 * 1024 * 1024) + 4), "application/pdf");
  });

  test("normalNamaBerkas: dipangkas, 1..200, tanpa karakter kendali", () => {
    assert.equal(M.normalNamaBerkas("  bukti.pdf "), "bukti.pdf");
    assert.equal(M.normalNamaBerkas("x".repeat(200)), "x".repeat(200));
    for (const x of ["", "   ", "x".repeat(201), "a\nb", "a\u0000b", 5, null]) assert.equal(M.normalNamaBerkas(x), null, JSON.stringify(x));
  });

  test("keluaranBerkas: tipe dibaca ulang dari byte; nama rusak menjadi 'berkas'; byte tak dikenal null", () => {
    const k = M.keluaranBerkas(PDF, "bukti.pdf");
    assert.deepEqual(k, { tipe: "application/pdf", base64: PDF.toString("base64"), nama: "bukti.pdf" });
    assert.deepEqual(S.periksaKeluaran("kelolaKabar", k, "ambilBerkas"), []);
    assert.equal(M.keluaranBerkas(PNG, "\n").nama, "berkas");
    assert.equal(M.keluaranBerkas(Buffer.from("<html>"), "x.html"), null);
  });
});

describe("isianKeluaran (hasil)", () => {
  test("berkas tanpa path; butir rusak dilewati; lolos skema keluaran", () => {
    const isian = {
      status: { pilihan: ["ya"] },
      kampus: { teks: "UI" },
      bukti: { berkas: { path: "jawaban/p/u/k_bukti", nama: "b.pdf", tipe: "application/pdf", ukuran: 10 } },
      rusak: { teks: 5 },
      Salah: { teks: "x" },
      kosong: { teks: "" },
    };
    const k = M.isianKeluaran(isian);
    assert.deepEqual(k, { status: { pilihan: ["ya"] }, kampus: { teks: "UI" }, bukti: { berkas: { nama: "b.pdf", tipe: "application/pdf", ukuran: 10 } } });
    const keluaran = { jumlahJawaban: 1, terpotong: false, jawaban: [{ uid: "u1", nama: "Siti", peran: "peserta", kelas: "A", isian: k, dikirimMs: 1, diperbaruiMs: 2 }], belum: [] };
    assert.deepEqual(S.periksaKeluaran("kelolaKabar", keluaran, "hasil"), []);
    assert.deepEqual(M.isianKeluaran(null), {});
  });
});

describe("rencanaKabarJadwal (dipakai geserJadwal, M1)", () => {
  test("info terbit tanpa popup untuk kelas pertemuan, sumber jadwal, rujukan pertemuan; lolos skema", () => {
    const sekarang = Date.parse("2027-03-10T05:00:00Z");
    const r = M.rencanaKabarJadwal({ pertemuanId: "A_pu_1", judul: "  Jadwal PU digeser ", isi: "Pindah ke Sabtu.\r\n", sekarangMs: sekarang });
    assert.equal(r.id, `jadwal-A-pu-1-${sekarang}`);
    assert.deepEqual(r.data, {
      judul: "Jadwal PU digeser",
      isi: "Pindah ke Sabtu.",
      jenis: "info",
      popup: false,
      mulai: sekarang,
      sampai: null,
      status: "terbit",
      sasaran: { peran: [], kelas: ["A"] },
      formulir: null,
      sumber: "jadwal",
      rujukan: "A_pu_1",
      jumlahJawaban: 0,
      dibuat: sekarang,
      diperbarui: sekarang,
      terbitPada: sekarang,
    });
    const hidrasi = Object.fromEntries(Object.entries(r.data).map(([k, v]) => [k, ["mulai", "dibuat", "diperbarui", "terbitPada"].includes(k) ? waktu(v) : v]));
    assert.deepEqual(S.periksaBentukDokumen("kabar", hidrasi, r.id), []);
    assert.equal(M.rencanaKabarJadwal({ pertemuanId: "B10_lbe_12", judul: "abc", isi: "", sekarangMs: 1, sampaiMs: 2 }).data.sampai, 2);
  });

  test("pertemuanId, judul, atau waktu tidak sah melempar", () => {
    assert.throws(() => M.rencanaKabarJadwal({ pertemuanId: "A-pu-1", judul: "Jadwal", isi: "", sekarangMs: 1 }));
    assert.throws(() => M.rencanaKabarJadwal({ pertemuanId: "A_pu_1", judul: "  a ", isi: "", sekarangMs: 1 }));
    assert.throws(() => M.rencanaKabarJadwal({ pertemuanId: "A_pu_1", judul: "Jadwal", isi: "x".repeat(5001), sekarangMs: 1 }));
    assert.throws(() => M.rencanaKabarJadwal({ pertemuanId: "A_pu_1", judul: "Jadwal", isi: "", sekarangMs: 10, sampaiMs: 10 }));
  });
});

describe("registri query klien kabar (bagian 11)", () => {
  test("kabarProgram dan kabarUmum memakai saringan status dan indeks komposit; admin tanpa saringan; jawaban dengan limit", () => {
    const k = Object.fromEntries(S.KUERI_KLIEN.map((q) => [q.id, q]));
    for (const id of ["kabarProgram", "kabarUmum", "kabarProgramAdmin", "kabarAdmin", "jawabanSaya", "jawabanKabar"]) assert.ok(k[id], id);
    assert.equal(k.kabarProgram.limit, 100);
    assert.equal(k.kabarUmum.limit, 100);
    assert.equal(k.kabarAdmin.limit, 200);
    assert.equal(k.jawabanSaya.limit, 100);
    assert.equal(k.jawabanKabar.limit, 900);
    assert.ok(S.INDEKS_FIRESTORE.komposit.some((x) => x.koleksi === "kabar" && x.bidang === "status:ASC,mulai:DESC"));
  });
});

describe("pesan penerimaan (A-183)", () => {
  const masukan = (lain = {}) => ({
    aksi: "penerimaanSimpan",
    programId: "prog-uji-2027",
    peran: "fasilitator",
    judul: "  Selamat bergabung  ",
    isi: "Gabung grup: https://chat.whatsapp.com/contoh",
    pertanyaan: [],
    labelKonfirmasi: "  Sudah bergabung  ",
    ...lain,
  });
  const T0 = Date.UTC(2027, 1, 1, 1);

  test("id tetap per peran; simpan biasa menolak id dan sumber penerimaan", () => {
    assert.equal(M.idKabarPenerimaan("tentor"), "penerimaan-tentor");
    assert.ok(M.simpanDitolakPenerimaan("penerimaan-peserta", null));
    assert.ok(M.simpanDitolakPenerimaan("abc", { sumber: "penerimaan" }));
    assert.ok(!M.simpanDitolakPenerimaan("abc", { sumber: "admin" }));
    assert.ok(!M.simpanDitolakPenerimaan("abc", null));
  });

  test("pengumuman: formulir berpopup tanpa batas, satu peran, label dipangkas, mulai = sekarang", () => {
    const { isi } = ok(M.rencanaPenerimaan(masukan(), programBimbel, null, T0));
    assert.deepEqual(isi, {
      judul: "Selamat bergabung",
      isi: "Gabung grup: https://chat.whatsapp.com/contoh",
      jenis: "formulir",
      popup: true,
      mulaiMs: T0,
      sampaiMs: null,
      sasaran: { peran: ["fasilitator"], kelas: [] },
      formulir: { pertanyaan: [], syaratSertifikat: false, labelKonfirmasi: "Sudah bergabung" },
    });
    assert.deepEqual(S.periksaBentukDokumen("kabar", { ...isi, mulai: new Date(T0), sampai: null, mulaiMs: undefined, sampaiMs: undefined }, "penerimaan-fasilitator").filter((g) => g.includes("formulir")), []);
  });

  test("formulir: tanpa labelKonfirmasi; mulai lama dipertahankan", () => {
    const m = masukan({ labelKonfirmasi: null, pertanyaan: [pilihan("ukuran", "Ukuran kaos", ["m", "l"], { wajib: true })] });
    const lama = { sumber: "penerimaan", mulai: { toMillis: () => T0 }, jumlahJawaban: 0 };
    const { isi } = ok(M.rencanaPenerimaan(m, programBimbel, lama, T0 + 86_400_000));
    assert.equal(isi.mulaiMs, T0);
    assert.equal(isi.formulir.pertanyaan.length, 1);
    assert.equal("labelKonfirmasi" in isi.formulir, false);
  });

  test("seminar hanya peserta; dokumen lama bukan penerimaan ditolak", () => {
    galat(M.rencanaPenerimaan(masukan(), programSeminar, null, T0), "invalid-argument", M.GALAT_PENERIMAAN_SEMINAR);
    ok(M.rencanaPenerimaan(masukan({ peran: "peserta" }), programSeminar, null, T0));
    galat(M.rencanaPenerimaan(masukan(), programBimbel, { sumber: "admin" }, T0), "failed-precondition", M.GALAT_PENERIMAAN_LEWAT_PENDAFTARAN);
  });

  test("pengumuman tanpa isi ditolak; formulir boleh tanpa isi (A-217)", () => {
    for (const isi of ["", "   ", "\n \n"]) galat(M.rencanaPenerimaan(masukan({ isi }), programBimbel, null, T0), "invalid-argument", M.GALAT_PENERIMAAN_KOSONG);
    ok(M.rencanaPenerimaan(masukan({ isi: "", labelKonfirmasi: null, pertanyaan: [teks("saran", "Saran")] }), programBimbel, null, T0));
    // Pesan lama yang sudah terlanjur kosong bisa diperbaiki, tetapi tidak bisa disimpan kosong lagi.
    const lama = { sumber: "penerimaan", jenis: "formulir", isi: "", mulai: { toMillis: () => T0 }, jumlahJawaban: 0 };
    galat(M.rencanaPenerimaan(masukan({ isi: "" }), programBimbel, lama, T0), "invalid-argument", M.GALAT_PENERIMAAN_KOSONG);
    ok(M.rencanaPenerimaan(masukan(), programBimbel, lama, T0));
  });

  test("sudah dikonfirmasi: boleh tambah pertanyaan tidak wajib, formulir yang dijawab tidak bisa kembali jadi pengumuman", () => {
    const lamaPengumuman = {
      sumber: "penerimaan",
      jenis: "formulir",
      mulai: { toMillis: () => T0 },
      jumlahJawaban: 2,
      sasaran: { peran: ["fasilitator"], kelas: [] },
      formulir: { pertanyaan: [], syaratSertifikat: false, labelKonfirmasi: "Sudah" },
    };
    ok(M.rencanaPenerimaan(masukan({ labelKonfirmasi: null, pertanyaan: [teks("saran", "Saran")] }), programBimbel, lamaPengumuman, T0 + 1));
    galat(
      M.rencanaPenerimaan(masukan({ labelKonfirmasi: null, pertanyaan: [teks("saran", "Saran", { wajib: true })] }), programBimbel, lamaPengumuman, T0 + 1),
      "failed-precondition",
      M.GALAT_TERKUNCI_WAJIB,
    );
    const lamaFormulir = { ...lamaPengumuman, formulir: { pertanyaan: [{ ...teks("saran", "Saran"), keterangan: "", banyak: false, opsi: [], maks: 300, tampilJika: null }], syaratSertifikat: false } };
    galat(M.rencanaPenerimaan(masukan(), programBimbel, lamaFormulir, T0 + 1), "failed-precondition", M.GALAT_TERKUNCI_PERTANYAAN);
  });

  test("masukan: pengumuman wajib label, formulir tanpa label, pertanyaan diperiksa", () => {
    assert.deepEqual(S.periksaMasukan("kelolaKabar", masukan()), []);
    const g = (m) => S.periksaMasukan("kelolaKabar", m).join(" | ");
    assert.match(g(masukan({ labelKonfirmasi: null })), /Pengumuman butuh label tombol konfirmasi/);
    assert.match(g(masukan({ labelKonfirmasi: "   " })), /Pengumuman butuh label tombol konfirmasi/);
    assert.match(g(masukan({ pertanyaan: [teks("a", "A")] })), /Formulir tidak memakai label/);
    assert.match(g(masukan({ labelKonfirmasi: null, pertanyaan: [pilihan("a", "A", ["x"])] })), /2 sampai 10 opsi/);
    assert.match(g(masukan({ labelKonfirmasi: "x".repeat(41) })), /1\.\.40/);
  });
});
