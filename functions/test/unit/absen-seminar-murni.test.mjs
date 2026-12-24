// Tes unit absen SEMINAR (kontrak 8.6 bagian seminar dan 9; A-112 sampai A-116): urutan pemeriksaan `absen` (langkah 3 sampai 7),
// rahasia tertutup/kedaluwarsa/rusak, kunci percobaan (5 dan 15, reset implisit saat `bukaKe` baru, reset setelah berhasil),
// keputusan `bukaSeminar` (idempoten, rotasi, pemulihan), `tutupSeminar` (min(sekarang, lama)), `kodeAbsen` seminar, hadir manual,
// dan lapisan transaksi dengan Firestore palsu (hanya rahasia dan pendaftar yang dibaca di transaksi). Semua keluaran diperiksa
// dengan `periksaKeluaran`. Tanpa emulator; jam disuntik.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { describe, test } from "node:test";
import { FieldValue } from "firebase-admin/firestore";

const SM = await import("../../lib/bimbel/absen/seminar.js");
const TS = await import("../../lib/bimbel/absen/transaksiSeminar.js");
const KJ = await import("../../lib/bimbel/kodeJendela.js");
const S = await import("../../lib/bimbel/skema.js");
const A = await import("../../lib/bimbel/daftar/aturan.js");

// ---------------------------------------------------------------------------------------------
// Data uji
// ---------------------------------------------------------------------------------------------

const T0 = 1_800_000_000_000;
const MENIT = 60_000;
const RAHASIA = "0123456789abcdef".repeat(4);
const RAHASIA_LAIN = "fedcba9876543210".repeat(4);
const LABEL = S.LABEL_KODE_SEMINAR;
const PERIODE = 60;
const W = KJ.nomorJendela(T0, PERIODE);
const { kodeGagalBeruntunKunci: GAGAL_KUNCI, kodeTebakanMaks: TEBAKAN_MAKS, kodeKunciMenit: KUNCI_MENIT } = S.BATAS;

const stempel = (ms) => ({ toMillis: () => ms });

const program = (u = {}) => ({
  jenis: "seminar",
  status: "terbit",
  uji: false,
  seleksi: "otomatis",
  absenDibuka: true,
  absenSampai: stempel(T0 + 60 * MENIT),
  bukaKe: 1,
  ...u,
});
const rahasia = (u = {}) => ({ kunci: RAHASIA, bukaKe: 1, periodeDetik: PERIODE, dibuka: true, absenSampai: stempel(T0 + 60 * MENIT), dibuat: stempel(T0 - MENIT), ...u });
const pendaftar = (u = {}) => ({ uid: "u1", programId: "sem1", jenis: "seminar", status: "diterima", ...u });
const admin = { peran: "admin" };
const siswa = { peran: "siswa" };

const turunan = (bukaKe = 1, w = W, kunci = RAHASIA, label = LABEL) => KJ.turunkanKode(kunci, label, bukaKe, w);
const token = (bukaKe, w, kunci, label) => ({ jenis: "token", nilai: turunan(bukaKe, w, kunci, label).token });
const kode = (bukaKe, w, kunci, label) => ({ jenis: "kode", nilai: turunan(bukaKe, w, kunci, label).kode });
/** Kode 6 digit yang bukan kode jendela W maupun W-1. */
function kodeSalah(bukaKe = 1) {
  const sah = new Set([turunan(bukaKe, W).kode, turunan(bukaKe, W - 1).kode]);
  for (let n = 111111; ; n++) {
    const k = String(n).padStart(6, "0");
    if (!sah.has(k)) return { jenis: "kode", nilai: k };
  }
}
/** Token yang bukan token jendela W maupun W-1. */
const tokenSalah = () => ({ jenis: "token", nilai: "AAAAAAAAAAAAAAAA" });

const putus = (u = {}) => SM.putuskanAbsenSeminar({ sekarangMs: T0, bentuk: token(), rahasia: rahasia(), pendaftar: pendaftar(), ...u });
const prasyarat = (u = {}) => SM.periksaPrasyaratSeminar({ sekarangMs: T0, program: program(), pendaftar: pendaftar(), profil: siswa, ...u });

/** Galat absen dengan kode, pesan, dan alasan persis katalog. */
function galatAlasan(g, alasan) {
  assert.ok(g, `harus galat ${alasan}`);
  assert.equal(g.alasan, alasan);
  if (alasan !== "terkunci") {
    const M = { belumDaftar: "Kamu belum terdaftar di seminar ini.", belumDiterima: "Pendaftaranmu belum diterima panitia. Minta bantuan panitia di lokasi." };
    if (M[alasan] !== undefined) assert.equal(g.pesan, M[alasan]);
  }
}

// ---------------------------------------------------------------------------------------------
// Langkah 3 sampai 6: pemeriksaan awal tanpa kunci
// ---------------------------------------------------------------------------------------------

describe("periksaPrasyaratSeminar (langkah 3 sampai 6, cermin program)", () => {
  test("lolos: seminar terbit, cermin terbuka, pendaftar diterima", () => {
    assert.equal(prasyarat(), null);
    assert.equal(prasyarat({ profil: null }), null, "profil hilang dibaca bukan admin");
  });

  test("(3) program hilang, bukan seminar, bukan terbit, atau datanya sudah dihapus: programTidakAktif", () => {
    for (const p of [null, program({ jenis: "bimbel" }), program({ jenis: undefined }), program({ status: "draf" }), program({ status: "selesai" }), program({ status: "dihapus" }), program({ dataDihapus: stempel(T0 - MENIT) })]) {
      const g = prasyarat({ program: p });
      galatAlasan(g, "programTidakAktif");
      assert.equal(g.kode, "failed-precondition");
      assert.equal(g.pesan, "Program ini sudah tidak aktif.");
    }
  });

  test("(3) admin hanya boleh absen di program uji (selain itu programTidakAktif); di program uji admin tetap perlu pendaftar diterima", () => {
    galatAlasan(prasyarat({ profil: admin }), "programTidakAktif");
    galatAlasan(prasyarat({ profil: admin, program: program({ uji: "true" }) }), "programTidakAktif");
    assert.equal(prasyarat({ profil: admin, program: program({ uji: true }) }), null);
    galatAlasan(prasyarat({ profil: admin, program: program({ uji: true }), pendaftar: null }), "belumDaftar");
  });

  test("(4) cermin tertutup, kedaluwarsa (batas eksklusif), atau rusak: absenTutup", () => {
    for (const u of [
      { absenDibuka: false },
      { absenDibuka: "true" },
      { absenDibuka: undefined, absenSampai: undefined, bukaKe: undefined },
      { absenSampai: stempel(T0) },
      { absenSampai: stempel(T0 - 1) },
      { absenSampai: null },
      { absenSampai: "besok" },
    ]) {
      const g = prasyarat({ program: program(u) });
      galatAlasan(g, "absenTutup");
      assert.equal(g.pesan, "Absen belum dibuka atau sudah ditutup.", JSON.stringify(u));
    }
    assert.equal(prasyarat({ program: program({ absenSampai: stempel(T0 + 1) }) }), null, "satu milidetik sebelum batas masih terbuka");
  });

  test("(5) dan (6): belum daftar, menunggu, ditolak, status rusak", () => {
    const g5 = prasyarat({ pendaftar: null });
    galatAlasan(g5, "belumDaftar");
    assert.equal(g5.kode, "failed-precondition");
    const g6 = prasyarat({ pendaftar: pendaftar({ status: "menunggu" }) });
    galatAlasan(g6, "belumDiterima");
    assert.equal(g6.kode, "failed-precondition");
    for (const status of ["ditolak", undefined, "Diterima", null]) {
      const g = prasyarat({ pendaftar: pendaftar({ status }) });
      galatAlasan(g, "bukanAnggota");
      assert.equal(g.kode, "permission-denied");
      assert.equal(g.pesan, "Hanya peserta program ini yang bisa absen.");
    }
  });

  test("urutan: program, lalu cermin, lalu pendaftar ada, lalu status", () => {
    const semuaSalah = { program: program({ status: "draf", absenDibuka: false }), pendaftar: null };
    galatAlasan(prasyarat(semuaSalah), "programTidakAktif");
    galatAlasan(prasyarat({ program: program({ absenDibuka: false }), pendaftar: null }), "absenTutup");
    galatAlasan(prasyarat({ program: program({ absenDibuka: false }), pendaftar: pendaftar({ status: "menunggu" }) }), "absenTutup");
    galatAlasan(prasyarat({ pendaftar: null }), "belumDaftar");
  });
});

// ---------------------------------------------------------------------------------------------
// Langkah 7: keputusan di dalam transaksi
// ---------------------------------------------------------------------------------------------

describe("putuskanAbsenSeminar (langkah 7, rahasia dan pendaftar)", () => {
  test("token benar: berhasil dengan cara qr; kode benar: cara kode; jendela sebelumnya juga diterima", () => {
    assert.deepEqual(putus({ bentuk: token() }), { jenis: "berhasil", cara: "qr" });
    assert.deepEqual(putus({ bentuk: kode() }), { jenis: "berhasil", cara: "kode" });
    assert.deepEqual(putus({ bentuk: token(1, W - 1) }), { jenis: "berhasil", cara: "qr" });
    assert.deepEqual(putus({ bentuk: kode(1, W - 1) }), { jenis: "berhasil", cara: "kode" });
  });

  test("jendela W-2 dan W+1 ditolak; token tidak dihitung, kode dihitung", () => {
    for (const w of [W - 2, W + 1]) {
      const t = putus({ bentuk: token(1, w) });
      assert.equal(t.jenis, "tolak");
      galatAlasan(t.galat, "kodeTidakValid");
      const k = putus({ bentuk: kode(1, w) });
      if (turunan(1, w).kode === turunan(1, W).kode || turunan(1, w).kode === turunan(1, W - 1).kode) continue; // tabrakan kebetulan
      assert.equal(k.jenis, "catatSalah");
      galatAlasan(k.galat, "kodeTidakValid");
    }
  });

  test("rahasia hilang, tertutup, kedaluwarsa, atau rusak (termasuk bukaKe salah): absenTutup sebelum apa pun", () => {
    const rusak = [
      null,
      rahasia({ dibuka: false }),
      rahasia({ dibuka: "true" }),
      rahasia({ absenSampai: stempel(T0) }),
      rahasia({ absenSampai: stempel(T0 - MENIT) }),
      rahasia({ absenSampai: null }),
      rahasia({ absenSampai: undefined }),
      rahasia({ bukaKe: 0 }),
      rahasia({ bukaKe: 1.5 }),
      rahasia({ bukaKe: "1" }),
      rahasia({ bukaKe: undefined }),
      rahasia({ kunci: "ab" }),
      rahasia({ kunci: "zz".repeat(32) }),
      rahasia({ periodeDetik: 19 }),
      rahasia({ periodeDetik: 301 }),
      rahasia({ periodeDetik: undefined }),
    ];
    for (const r of rusak) {
      // Pendaftar yang tidak ada dan kode yang salah tidak mengubah jawaban: rahasia diperiksa lebih dulu, dan tidak ada yang dicatat.
      for (const u of [{}, { pendaftar: null }, { bentuk: kodeSalah() }]) {
        const h = putus({ rahasia: r, ...u });
        assert.equal(h.jenis, "tolak", JSON.stringify(r));
        galatAlasan(h.galat, "absenTutup");
      }
    }
  });

  test("kode dari pembukaan lain (bukaKe lama), rahasia lain, atau label pertemuan tidak diterima", () => {
    const r2 = rahasia({ bukaKe: 2 });
    assert.equal(putus({ rahasia: r2, bentuk: token(1) }).jenis, "tolak");
    assert.equal(putus({ rahasia: r2, bentuk: token(2) }).jenis, "berhasil");
    assert.equal(putus({ bentuk: token(1, W, RAHASIA_LAIN) }).jenis, "tolak");
    const pertemuan = putus({ bentuk: token(1, W, RAHASIA, "A_pu_1") });
    assert.equal(pertemuan.jenis, "tolak");
    galatAlasan(pertemuan.galat, "kodeTidakValid");
  });

  test("pendaftar diperiksa ulang di transaksi: hilang, menunggu, ditolak", () => {
    galatAlasan(putus({ pendaftar: null }).galat, "belumDaftar");
    galatAlasan(putus({ pendaftar: pendaftar({ status: "menunggu" }) }).galat, "belumDiterima");
    galatAlasan(putus({ pendaftar: pendaftar({ status: "ditolak" }) }).galat, "bukanAnggota");
    // pendaftar diperiksa sebelum kunci dan kode: tebakan orang yang belum diterima tidak dihitung
    assert.equal(putus({ pendaftar: pendaftar({ status: "menunggu" }), bentuk: kodeSalah() }).jenis, "tolak");
  });

  test("token salah ditolak tanpa dihitung; kode salah dicatat (gagalBeruntun dan totalTebakan naik)", () => {
    const t = putus({ bentuk: tokenSalah() });
    assert.equal(t.jenis, "tolak");
    galatAlasan(t.galat, "kodeTidakValid");
    assert.equal(t.galat.kode, "failed-precondition");
    const k = putus({ bentuk: kodeSalah() });
    assert.equal(k.jenis, "catatSalah");
    galatAlasan(k.galat, "kodeTidakValid");
    assert.deepEqual(k.coba, { bukaKe: 1, gagalBeruntun: 1, totalTebakan: 1, jumlahKunci: 0, sampaiMs: null });
  });

  test("sudahAbsen: kode harus benar dulu (tanpa petunjuk), lalu waktu hadir dikembalikan tanpa tulisan", () => {
    const hadir = { waktu: stempel(T0 - 5 * MENIT), cara: "manual", olehUid: "adm" };
    assert.deepEqual(putus({ pendaftar: pendaftar({ hadir }) }), { jenis: "sudahAbsen", waktuMs: T0 - 5 * MENIT });
    assert.deepEqual(putus({ pendaftar: pendaftar({ hadir: { cara: "qr", olehUid: null } }) }), { jenis: "sudahAbsen", waktuMs: null });
    assert.equal(putus({ pendaftar: pendaftar({ hadir }), bentuk: tokenSalah() }).jenis, "tolak");
    assert.equal(putus({ pendaftar: pendaftar({ hadir }), bentuk: kodeSalah() }).jenis, "catatSalah");
    assert.deepEqual(putus({ pendaftar: pendaftar({ hadir: null }) }), { jenis: "berhasil", cara: "qr" }, "hadir null = belum hadir");
  });

  /** Jalankan `n` percobaan kode salah berurutan pada `sekarangMs`, mengumpankan `coba` hasil ke percobaan berikutnya. */
  function tebakSalah(n, { coba = undefined, sekarangMs = T0, bukaKe = 1 } = {}) {
    let c = coba;
    const hasil = [];
    for (let i = 0; i < n; i++) {
      const h = SM.putuskanAbsenSeminar({ sekarangMs, bentuk: kodeSalah(bukaKe), rahasia: rahasia({ bukaKe, absenSampai: stempel(sekarangMs + 60 * MENIT) }), pendaftar: pendaftar(c === undefined ? {} : { coba: c }) });
      hasil.push(h);
      if (h.jenis === "catatSalah") c = { ...h.coba, sampai: h.coba.sampaiMs === null ? null : stempel(h.coba.sampaiMs) };
    }
    return { hasil, coba: c };
  }

  test(`kunci sementara setelah ${GAGAL_KUNCI} kode salah beruntun; kode benar pun ditolak selama terkunci, dengan sisaDetik`, () => {
    const { hasil, coba } = tebakSalah(GAGAL_KUNCI);
    assert.ok(hasil.every((h) => h.jenis === "catatSalah"));
    assert.equal(coba.gagalBeruntun, 0);
    assert.equal(coba.jumlahKunci, 1);
    assert.equal(coba.totalTebakan, GAGAL_KUNCI);
    assert.equal(coba.sampaiMs, T0 + KUNCI_MENIT * MENIT);
    const kunci = putus({ pendaftar: pendaftar({ coba }), bentuk: kode() });
    assert.equal(kunci.jenis, "tolak");
    galatAlasan(kunci.galat, "terkunci");
    assert.equal(kunci.galat.kode, "resource-exhausted");
    assert.equal(kunci.galat.sisaDetik, KUNCI_MENIT * 60);
    assert.equal(kunci.galat.pesan, `Terlalu banyak percobaan. Coba lagi dalam ${KUNCI_MENIT} menit.`);
    // Setelah kunci lewat, kode benar diterima.
    const nanti = T0 + KUNCI_MENIT * MENIT;
    const lewat = SM.putuskanAbsenSeminar({ sekarangMs: nanti, bentuk: kode(1, KJ.nomorJendela(nanti, PERIODE)), rahasia: rahasia({ absenSampai: stempel(nanti + MENIT) }), pendaftar: pendaftar({ coba }) });
    assert.deepEqual(lewat, { jenis: "berhasil", cara: "kode" });
  });

  test(`berhenti menetap pada ${TEBAKAN_MAKS} tebakan (terlaluBanyak didahulukan atas terkunci) sampai dibuka ulang`, () => {
    let coba;
    let sekarang = T0;
    let total = 0;
    while (total < TEBAKAN_MAKS) {
      const { hasil, coba: c } = tebakSalah(GAGAL_KUNCI, { coba, sekarangMs: sekarang });
      assert.ok(hasil.every((h) => h.jenis === "catatSalah"), `putaran pada ${total}`);
      coba = c;
      total += GAGAL_KUNCI;
      sekarang += KUNCI_MENIT * MENIT; // tunggu kunci sementara lewat
    }
    assert.equal(coba.totalTebakan, TEBAKAN_MAKS);
    for (const t of [T0 + (TEBAKAN_MAKS / GAGAL_KUNCI) * KUNCI_MENIT * MENIT - 1, sekarang + 24 * 60 * MENIT]) {
      const h = SM.putuskanAbsenSeminar({ sekarangMs: t, bentuk: kode(1, KJ.nomorJendela(t, PERIODE)), rahasia: rahasia({ absenSampai: stempel(t + MENIT) }), pendaftar: pendaftar({ coba }) });
      assert.equal(h.jenis, "tolak");
      galatAlasan(h.galat, "terlaluBanyak");
      assert.equal(h.galat.kode, "resource-exhausted");
      assert.equal(h.galat.sisaDetik, undefined);
    }
    // Reset implisit: pembukaan baru (bukaKe 2) membaca coba milik bukaKe 1 sebagai nol.
    const baru = putus({ rahasia: rahasia({ bukaKe: 2 }), pendaftar: pendaftar({ coba }), bentuk: kode(2) });
    assert.deepEqual(baru, { jenis: "berhasil", cara: "kode" });
    const salahBaru = putus({ rahasia: rahasia({ bukaKe: 2 }), pendaftar: pendaftar({ coba }), bentuk: kodeSalah(2) });
    assert.deepEqual(salahBaru.coba, { bukaKe: 2, gagalBeruntun: 1, totalTebakan: 1, jumlahKunci: 0, sampaiMs: null });
  });

  test("berhasil setelah beberapa kode salah: keputusan berhasil (lapisan transaksi menghapus coba), lalu mulai dari nol", () => {
    const { coba } = tebakSalah(GAGAL_KUNCI - 1);
    assert.equal(coba.gagalBeruntun, GAGAL_KUNCI - 1);
    assert.deepEqual(putus({ pendaftar: pendaftar({ coba }), bentuk: kode() }), { jenis: "berhasil", cara: "kode" });
    // Setelah berhasil, `coba` dihapus: kode salah berikutnya (mis. peserta mencoba lagi) mulai dari satu.
    const lagi = putus({ pendaftar: pendaftar({ hadir: { waktu: stempel(T0), cara: "kode", olehUid: null } }), bentuk: kodeSalah() });
    assert.equal(lagi.coba.gagalBeruntun, 1);
  });

  test("coba rusak dinormalkan (bukan objek atau angka aneh dibaca nol)", () => {
    for (const coba of ["x", 5, [], { bukaKe: 1, gagalBeruntun: -3, totalTebakan: "15", jumlahKunci: NaN, sampai: "nanti" }]) {
      assert.deepEqual(putus({ pendaftar: pendaftar({ coba }), bentuk: kode() }), { jenis: "berhasil", cara: "kode" }, JSON.stringify(coba));
    }
  });
});

// ---------------------------------------------------------------------------------------------
// bukaSeminar dan tutupSeminar
// ---------------------------------------------------------------------------------------------

const keluaranSah = (callable, r, aksi) => assert.deepEqual(S.periksaKeluaran(callable, r, aksi), [], `${callable}.${aksi}: ${JSON.stringify(r)}`);

describe("periksaProgramSeminar", () => {
  test("urutan dan pesan: tidak ada, bukan seminar, dihapus, data dihapus, lalu status per aksi", () => {
    const cek = (p, aksi = "bukaSeminar") => SM.periksaProgramSeminar(p, aksi);
    assert.deepEqual(cek(null), { kode: "not-found", pesan: "Program tidak ditemukan." });
    assert.deepEqual(cek(program({ jenis: "bimbel", status: "dihapus" })), { kode: "failed-precondition", pesan: "Fitur ini hanya untuk program seminar." });
    assert.deepEqual(cek(program({ status: "dihapus", dataDihapus: stempel(1) })), { kode: "failed-precondition", pesan: "Program sedang dihapus." });
    assert.deepEqual(cek(program({ status: "draf", dataDihapus: stempel(1) })), { kode: "failed-precondition", pesan: SM.PESAN_DATA_SEMINAR_DIHAPUS });
    for (const status of ["draf", "selesai", undefined]) {
      assert.deepEqual(cek(program({ status })), { kode: "failed-precondition", pesan: "Absen seminar hanya bisa dibuka saat program sudah terbit." });
    }
    assert.equal(cek(program()), null);
    for (const aksi of ["tutupSeminar", "hadirSeminar", "hapusHadirSeminar"]) {
      assert.equal(cek(program(), aksi), null, aksi);
      assert.equal(cek(program({ status: "selesai" }), aksi), null, `${aksi} selesai`);
      assert.deepEqual(cek(program({ status: "draf" }), aksi), { kode: "failed-precondition", pesan: SM.PESAN_STATUS_SEMINAR }, `${aksi} draf`);
    }
  });
});

describe("putuskanBukaSeminar", () => {
  const buka = (u = {}) => SM.putuskanBukaSeminar({ program: program(), rahasia: rahasia(), rotasi: false, sekarangMs: T0, ...u });

  test("pembukaan pertama: bukaKe 1, absenSampai = sekarang + 240 menit, periode bawaan", () => {
    const h = buka({ program: program({ absenDibuka: undefined, absenSampai: undefined, bukaKe: undefined }), rahasia: null });
    assert.deepEqual(h, { jenis: "buka", bukaKe: 1, absenSampaiMs: T0 + S.BATAS.absenSeminarMenit * MENIT, periodeDetik: S.POIN_BAWAAN.kodeDetik });
    assert.equal(S.BATAS.absenSeminarMenit, 240);
    keluaranSah("kelolaPresensi", { absenDibuka: true, absenSampaiMs: h.absenSampaiMs, bukaKe: h.bukaKe }, "bukaSeminar");
  });

  test("sudah terbuka dan sejalan, tanpa rotasi: kembalikan keadaan sekarang tanpa menulis (idempoten)", () => {
    const h = buka();
    assert.deepEqual(h, { jenis: "kembalikan", absenSampaiMs: T0 + 60 * MENIT, bukaKe: 1 });
    assert.deepEqual(buka(), h, "klik kedua sama");
    keluaranSah("kelolaPresensi", { absenDibuka: true, absenSampaiMs: h.absenSampaiMs, bukaKe: h.bukaKe }, "bukaSeminar");
  });

  test("rotasi, kedaluwarsa, atau tertutup: rahasia baru dengan bukaKe + 1", () => {
    assert.equal(buka({ rotasi: true }).jenis, "buka");
    assert.equal(buka({ rotasi: true }).bukaKe, 2);
    assert.equal(buka({ program: program({ absenSampai: stempel(T0) }), rahasia: rahasia({ absenSampai: stempel(T0) }) }).bukaKe, 2);
    assert.equal(buka({ program: program({ absenDibuka: false }), rahasia: rahasia({ dibuka: false }) }).bukaKe, 2);
  });

  test("cermin tidak sejalan dengan rahasia (keadaan rusak): dibuka ulang, bukan dikembalikan", () => {
    for (const u of [{ absenDibuka: false }, { bukaKe: 2 }, { absenSampai: stempel(T0 + 59 * MENIT) }, { absenSampai: null }]) {
      const h = buka({ program: program(u) });
      assert.equal(h.jenis, "buka", JSON.stringify(u));
    }
    assert.equal(buka({ rahasia: rahasia({ kunci: "rusak" }) }).jenis, "buka", "rahasia rusak");
  });

  test("bukaKe baru = maks(program, rahasia) + 1; nilai rusak dibaca 0", () => {
    assert.equal(buka({ rotasi: true, program: program({ bukaKe: 3 }), rahasia: rahasia({ bukaKe: 2 }) }).bukaKe, 4);
    assert.equal(buka({ rotasi: true, program: program({ bukaKe: 1 }), rahasia: rahasia({ bukaKe: 5 }) }).bukaKe, 6);
    assert.equal(buka({ rotasi: true, program: program({ bukaKe: -2 }), rahasia: rahasia({ bukaKe: "9" }) }).bukaKe, 1);
  });

  test("ditolak sebelum melihat rahasia: draf, selesai, bimbel, dihapus, data dihapus, tidak ada", () => {
    for (const [p, kode, pesan] of [
      [program({ status: "draf" }), "failed-precondition", SM.PESAN_BUKA_BELUM_TERBIT],
      [program({ status: "selesai" }), "failed-precondition", SM.PESAN_BUKA_BELUM_TERBIT],
      [program({ jenis: "bimbel" }), "failed-precondition", "Fitur ini hanya untuk program seminar."],
      [program({ status: "dihapus" }), "failed-precondition", "Program sedang dihapus."],
      [program({ dataDihapus: stempel(1) }), "failed-precondition", SM.PESAN_DATA_SEMINAR_DIHAPUS],
      [null, "not-found", "Program tidak ditemukan."],
    ]) {
      assert.deepEqual(buka({ program: p, rotasi: true }), { jenis: "tolak", galat: { kode, pesan } });
    }
  });
});

describe("putuskanTutupSeminar", () => {
  const tutup = (u = {}) => SM.putuskanTutupSeminar({ program: program(), rahasia: rahasia(), sekarangMs: T0, ...u });

  test("terbuka: tutup dengan absenSampai = min(sekarang, lama) di rahasia dan cermin", () => {
    assert.deepEqual(tutup(), { jenis: "tutup", absenSampaiMs: T0, tulisRahasia: true });
    // `absenSampai` yang sudah lewat tidak dimajukan
    const lewat = tutup({ program: program({ absenSampai: stempel(T0 - MENIT) }), rahasia: rahasia({ absenSampai: stempel(T0 - MENIT) }) });
    assert.deepEqual(lewat, { jenis: "tutup", absenSampaiMs: T0 - MENIT, tulisRahasia: true });
    // `lama` dari rahasia (sumber kebenaran), cadangannya cermin, lalu sekarang
    assert.equal(tutup({ program: program({ absenSampai: stempel(T0 - 2 * MENIT) }), rahasia: rahasia({ absenSampai: stempel(T0 - MENIT) }) }).absenSampaiMs, T0 - MENIT);
    assert.equal(tutup({ rahasia: rahasia({ absenSampai: null }), program: program({ absenSampai: stempel(T0 - 2 * MENIT) }) }).absenSampaiMs, T0 - 2 * MENIT);
    assert.equal(tutup({ rahasia: null, program: program({ absenSampai: null }) }).absenSampaiMs, T0);
  });

  test("sudah tertutup atau belum pernah dibuka: sudahTutup (idempoten, tanpa tulisan)", () => {
    assert.deepEqual(tutup({ program: program({ absenDibuka: false }), rahasia: rahasia({ dibuka: false }) }), { jenis: "sudahTutup" });
    assert.deepEqual(tutup({ program: program({ absenDibuka: undefined, absenSampai: undefined, bukaKe: undefined }), rahasia: null }), { jenis: "sudahTutup" });
  });

  test("keadaan tidak sejalan tetap ditutup di keduanya; rahasia yang tidak ada tidak dibuat", () => {
    assert.deepEqual(tutup({ rahasia: null }), { jenis: "tutup", absenSampaiMs: T0, tulisRahasia: false });
    assert.equal(tutup({ rahasia: rahasia({ dibuka: false }) }).jenis, "tutup");
    assert.equal(tutup({ program: program({ absenDibuka: false }) }).jenis, "tutup");
  });

  test("boleh saat selesai; ditolak saat draf, dihapus, data dihapus, bukan seminar", () => {
    assert.equal(tutup({ program: program({ status: "selesai" }) }).jenis, "tutup");
    assert.deepEqual(tutup({ program: program({ status: "draf" }) }).galat, { kode: "failed-precondition", pesan: SM.PESAN_STATUS_SEMINAR });
    assert.equal(tutup({ program: program({ status: "dihapus" }) }).galat.pesan, "Program sedang dihapus.");
    assert.equal(tutup({ program: program({ dataDihapus: stempel(1) }) }).galat.pesan, SM.PESAN_DATA_SEMINAR_DIHAPUS);
    assert.equal(tutup({ program: program({ jenis: "bimbel" }) }).galat.pesan, "Fitur ini hanya untuk program seminar.");
    keluaranSah("kelolaPresensi", { ditutup: true }, "tutupSeminar");
  });
});

// ---------------------------------------------------------------------------------------------
// kodeAbsen seminar
// ---------------------------------------------------------------------------------------------

describe("siapkanKodeAbsenSeminar", () => {
  const siapkan = (u = {}) => SM.siapkanKodeAbsenSeminar({ admin: true, program: program(), rahasia: rahasia(), sekarangMs: T0, ...u });

  test("admin, absen terbuka: enam jendela berlabel seminar, absenSampai dari rahasia, lolos skema; rahasia tidak keluar", () => {
    const h = siapkan({ program: program({ absenSampai: stempel(T0 + 59 * MENIT) }) });
    assert.equal(h.jenis, "ok");
    const k = h.keluaran;
    assert.equal(k.sekarangMs, T0);
    assert.equal(k.periodeDetik, PERIODE);
    assert.equal(k.bukaKe, 1);
    assert.equal(k.absenSampaiMs, T0 + 60 * MENIT, "dari rahasia, bukan cermin");
    assert.equal(k.daftar.length, S.BATAS.kodeBerlakuDepan + 1);
    k.daftar.forEach((d, i) => {
      assert.deepEqual(Object.keys(d).sort(), ["berlakuSampaiMs", "kode", "mulaiMs", "token"]);
      assert.deepEqual({ token: d.token, kode: d.kode }, turunan(1, W + i));
    });
    assert.ok(!JSON.stringify(k).includes(RAHASIA));
    keluaranSah("kodeAbsen", k);
    // Token dari kodeAbsen diterima absen seminar.
    assert.deepEqual(putus({ bentuk: { jenis: "token", nilai: k.daftar[0].token } }), { jenis: "berhasil", cara: "qr" });
  });

  test("urutan: admin lebih dulu, lalu program (tidak ada, bukan seminar, tidak aktif), lalu absen terbuka", () => {
    assert.deepEqual(siapkan({ admin: false, program: null }).galat, { kode: "permission-denied", pesan: "Hanya admin yang boleh melakukan ini." });
    assert.deepEqual(siapkan({ program: null }).galat, { kode: "not-found", pesan: "Program tidak ditemukan." });
    assert.deepEqual(siapkan({ program: program({ jenis: "bimbel" }) }).galat, { kode: "failed-precondition", pesan: "Fitur ini hanya untuk program seminar." });
    for (const p of [program({ status: "draf" }), program({ status: "selesai" }), program({ status: "dihapus" }), program({ dataDihapus: stempel(1) })]) {
      assert.deepEqual(siapkan({ program: p, rahasia: null }).galat, { kode: "failed-precondition", pesan: "Program ini sudah tidak aktif.", alasan: "programTidakAktif" });
    }
    for (const r of [null, rahasia({ dibuka: false }), rahasia({ absenSampai: stempel(T0) }), rahasia({ bukaKe: 0 })]) {
      assert.deepEqual(siapkan({ rahasia: r }).galat, { kode: "failed-precondition", pesan: "Absen belum dibuka atau sudah ditutup.", alasan: "absenTutup" });
    }
  });
});

// ---------------------------------------------------------------------------------------------
// Hadir manual
// ---------------------------------------------------------------------------------------------

describe("hadirSeminar dan hapusHadirSeminar", () => {
  test("hadir manual: hanya pendaftar diterima; yang sudah hadir tidak ditimpa", () => {
    assert.deepEqual(SM.putuskanHadirSeminar(null), { jenis: "tolak", galat: { kode: "not-found", pesan: "Pendaftar tidak ditemukan." } });
    for (const status of ["menunggu", "ditolak"]) {
      assert.deepEqual(SM.putuskanHadirSeminar(pendaftar({ status })), {
        jenis: "tolak",
        galat: { kode: "failed-precondition", pesan: "Terima pendaftar ini dulu sebelum menandai hadir." },
      });
    }
    assert.deepEqual(SM.putuskanHadirSeminar(pendaftar()), { jenis: "berhasil" });
    assert.deepEqual(SM.putuskanHadirSeminar(pendaftar({ hadir: null })), { jenis: "berhasil" });
    for (const cara of ["qr", "kode", "manual"]) {
      assert.deepEqual(SM.putuskanHadirSeminar(pendaftar({ hadir: { waktu: stempel(T0), cara, olehUid: cara === "manual" ? "adm" : null } })), { jenis: "sudahAbsen" });
    }
    keluaranSah("kelolaPresensi", { status: "berhasil" }, "hadirSeminar");
    keluaranSah("kelolaPresensi", { status: "sudahAbsen" }, "hadirSeminar");
  });

  test("hapus hadir: idempoten, status pendaftar tidak menghalangi", () => {
    assert.equal(SM.putuskanHapusHadirSeminar(null), false);
    assert.equal(SM.putuskanHapusHadirSeminar(pendaftar()), false);
    assert.equal(SM.putuskanHapusHadirSeminar(pendaftar({ hadir: null })), false);
    assert.equal(SM.putuskanHapusHadirSeminar(pendaftar({ hadir: { cara: "qr" } })), true);
    assert.equal(SM.putuskanHapusHadirSeminar(pendaftar({ status: "menunggu", hadir: { cara: "qr" } })), true);
    keluaranSah("kelolaPresensi", { dihapus: true }, "hapusHadirSeminar");
    keluaranSah("kelolaPresensi", { dihapus: false }, "hapusHadirSeminar");
  });

  test("sudahHadirSeminar: hanya objek", () => {
    for (const v of [undefined, null, 0, "ya", true]) assert.equal(SM.sudahHadirSeminar(v), false, String(v));
    assert.equal(SM.sudahHadirSeminar({}), true);
  });
});

// ---------------------------------------------------------------------------------------------
// Daftar di tempat dan batal setelah hadir (aturan pendaftaran murni)
// ---------------------------------------------------------------------------------------------

describe("galatJendelaSeminar (daftar di tempat, A-113)", () => {
  test("periode buka: selalu lolos", () => {
    for (const absen of [true, false]) for (const lama of [true, false]) assert.equal(A.galatJendelaSeminar("buka", absen, lama), null);
  });

  test("di luar periode: pendaftar BARU lolos hanya bila absen terbuka; kirim ulang tetap mengikuti periode", () => {
    for (const jendela of ["belum", "tutup"]) {
      const pesan = A.galatJendela(jendela, null);
      assert.equal(A.galatJendelaSeminar(jendela, true, false), null, `${jendela}: baru, absen terbuka`);
      assert.equal(A.galatJendelaSeminar(jendela, false, false), pesan, `${jendela}: baru, absen tertutup`);
      assert.equal(A.galatJendelaSeminar(jendela, true, true), pesan, `${jendela}: kirim ulang`);
      assert.equal(A.galatJendelaSeminar(jendela, false, true), pesan);
    }
    assert.equal(A.galatJendelaSeminar("tutup", false, false), "Pendaftaran sudah ditutup.");
    assert.equal(A.galatJendelaSeminar("belum", false, false), "Pendaftaran belum dibuka.");
  });

  test("cermin yang dipakai transaksi daftar: cerminSeminarTerbuka", () => {
    assert.equal(SM.cerminSeminarTerbuka(program(), T0), true);
    assert.equal(SM.cerminSeminarTerbuka(program({ absenSampai: stempel(T0) }), T0), false);
    assert.equal(SM.cerminSeminarTerbuka(program({ absenDibuka: false }), T0), false);
    assert.equal(SM.cerminSeminarTerbuka({ jenis: "seminar" }, T0), false);
  });

  test("pesan batal setelah hadir persis kontrak", () => {
    assert.equal(A.GALAT_BATAL_SUDAH_HADIR, "Kamu sudah tercatat hadir di seminar ini. Pendaftaran tidak bisa dibatalkan.");
  });
});

describe("adaTebakanBerjalan (batal dan keluar menunggu absen ditutup, A-219)", () => {
  const coba = (u = {}) => ({ bukaKe: 1, gagalBeruntun: 1, totalTebakan: 1, jumlahKunci: 0, sampai: null, terakhir: stempel(T0 - MENIT), ...u });
  const ada = (p, u) => SM.adaTebakanBerjalan(program(p), pendaftar(u), T0);

  test("benar bila absen terbuka dan ada kode salah pada pembukaan ini", () => {
    assert.equal(ada({}, { coba: coba() }), true);
    assert.equal(ada({}, { coba: coba({ totalTebakan: 15, gagalBeruntun: 0, jumlahKunci: 3 }) }), true);
  });

  test("salah bila absen tertutup, kode salahnya dari pembukaan lama, atau belum ada kode salah", () => {
    assert.equal(ada({ absenDibuka: false }, { coba: coba() }), false, "sudah ditutup");
    assert.equal(ada({ absenSampai: stempel(T0) }, { coba: coba() }), false, "waktunya sudah lewat");
    assert.equal(ada({ bukaKe: 2 }, { coba: coba() }), false, "dibuka lagi dengan kode baru");
    assert.equal(ada({}, { coba: coba({ totalTebakan: 0 }) }), false);
    for (const nilai of [undefined, null, "teks", [], {}]) assert.equal(ada({}, { coba: nilai }), false, String(nilai));
    assert.equal(SM.adaTebakanBerjalan({ jenis: "bimbel" }, pendaftar({ coba: coba() }), T0), false, "program tanpa absen seminar");
  });

  test("pesan persis kontrak", () => {
    assert.equal(A.GALAT_BATAL_ABSEN_DIBUKA, "Absen sedang dibuka. Batalkan pendaftaran setelah absen ditutup.");
    assert.equal(A.GALAT_KELUAR_ABSEN_DIBUKA, "Absen sedang dibuka. Hapus pendaftaran ini setelah absen ditutup.");
  });
});

// ---------------------------------------------------------------------------------------------
// Lapisan transaksi dengan Firestore palsu
// ---------------------------------------------------------------------------------------------

/**
 * Firestore palsu seperlunya untuk `jalankanAbsenSeminar`: rujukan berjalur, `getAll`, dan `runTransaction` yang merekam bacaan dan
 * tulisan transaksi. `dok`: peta jalur ke data.
 */
function dbPalsu(dok) {
  const catatan = { getAll: [], runTransaction: 0, bacaTx: [], tulis: [] };
  const snap = (jalur) => {
    const ada = Object.hasOwn(dok, jalur);
    return { exists: ada, data: () => (ada ? dok[jalur] : undefined), get: (k) => (ada ? dok[jalur][k] : undefined) };
  };
  const ref = (jalur) => ({ path: jalur, id: jalur.split("/").at(-1), collection: (nama) => ({ doc: (id) => ref(`${jalur}/${nama}/${id}`) }) });
  const tx = {
    getAll: async (...refs) => {
      catatan.bacaTx.push(refs.map((r) => r.path));
      return refs.map((r) => snap(r.path));
    },
    get: async (r) => {
      catatan.bacaTx.push([r.path]);
      return snap(r.path);
    },
    set: (r, data) => catatan.tulis.push({ jenis: "set", jalur: r.path, data }),
    create: (r, data) => catatan.tulis.push({ jenis: "create", jalur: r.path, data }),
    update: (r, data) => catatan.tulis.push({ jenis: "update", jalur: r.path, data }),
    delete: (r) => catatan.tulis.push({ jenis: "delete", jalur: r.path }),
  };
  const db = {
    collection: (nama) => ({ doc: (id) => ref(`${nama}/${id}`) }),
    getAll: async (...refs) => {
      catatan.getAll.push(refs.map((r) => r.path));
      return refs.map((r) => snap(r.path));
    },
    runTransaction: async (fn) => {
      catatan.runTransaction += 1;
      catatan.bacaTx.length = 0;
      catatan.tulis.length = 0;
      return fn(tx);
    },
  };
  return { db, catatan };
}

const jProgram = "program/sem1";
const jRahasia = `${jProgram}/rahasia/kunci`;
const jPendaftar = `${jProgram}/pendaftar/u1`;
const dokDasar = (u = {}) => ({ [jProgram]: program(), [jRahasia]: rahasia(), [jPendaftar]: pendaftar(), "pengguna/u1": siswa, ...u });
const jalankan = (dok, bentuk = token()) => TS.jalankanAbsenSeminar(dbPalsu(dok).db, { uid: "u1", programId: "sem1", bentuk });

describe("jalankanAbsenSeminar dengan Firestore palsu", () => {
  test("berhasil: pemeriksaan awal satu getAll; transaksi HANYA membaca rahasia dan pendaftar; satu update hadir + hapus coba", async (t) => {
    t.mock.method(Date, "now", () => T0);
    const { db, catatan } = dbPalsu(dokDasar({ [jPendaftar]: pendaftar({ coba: { bukaKe: 1, gagalBeruntun: 2 } }) }));
    const h = await TS.jalankanAbsenSeminar(db, { uid: "u1", programId: "sem1", bentuk: kode() });
    assert.deepEqual(h, { jenis: "selesai", keluaran: { status: "berhasil", waktuMs: T0, sekarangMs: T0 } });
    keluaranSah("absen", h.keluaran);
    assert.deepEqual(catatan.getAll, [[jProgram, jPendaftar, "pengguna/u1"]]);
    assert.equal(catatan.runTransaction, 1);
    assert.deepEqual(catatan.bacaTx, [[jRahasia, jPendaftar]], "transaksi tidak membaca dokumen program");
    assert.equal(catatan.tulis.length, 1);
    const [w] = catatan.tulis;
    assert.deepEqual([w.jenis, w.jalur, Object.keys(w.data).sort()], ["update", jPendaftar, ["coba", "hadir"]]);
    assert.ok(w.data.coba.isEqual(FieldValue.delete()), "coba dihapus");
    assert.equal(w.data.hadir.cara, "kode");
    assert.equal(w.data.hadir.olehUid, null);
    assert.ok(w.data.hadir.waktu.isEqual(FieldValue.serverTimestamp()));
    assert.ok(!("diperbarui" in w.data), "diperbarui pendaftar tidak disentuh");
  });

  test("token: cara qr", async () => {
    const { db, catatan } = dbPalsu(dokDasar());
    await TS.jalankanAbsenSeminar(db, { uid: "u1", programId: "sem1", bentuk: token(1, KJ.nomorJendela(Date.now(), PERIODE)) });
    assert.equal(catatan.tulis[0].data.hadir.cara, "qr");
  });

  test("pemeriksaan awal gagal: tanpa transaksi (belumDaftar, belumDiterima, absenTutup, programTidakAktif)", async () => {
    for (const [u, alasan] of [
      [{ [jPendaftar]: undefined }, "belumDaftar"],
      [{ [jPendaftar]: pendaftar({ status: "menunggu" }) }, "belumDiterima"],
      [{ [jProgram]: program({ absenDibuka: false }) }, "absenTutup"],
      [{ [jProgram]: program({ status: "selesai" }) }, "programTidakAktif"],
      [{ "pengguna/u1": admin }, "programTidakAktif"],
    ]) {
      const dok = dokDasar(u);
      for (const [k, v] of Object.entries(dok)) if (v === undefined) delete dok[k];
      const { db, catatan } = dbPalsu(dok);
      const h = await TS.jalankanAbsenSeminar(db, { uid: "u1", programId: "sem1", bentuk: token() });
      assert.equal(h.jenis, "galat", alasan);
      assert.equal(h.galat.alasan, alasan);
      assert.equal(catatan.runTransaction, 0, `${alasan}: tidak membuka transaksi`);
    }
  });

  test("kode salah: coba ditulis (tanpa uid) dan galat dikembalikan sebagai nilai; token salah: tanpa tulisan", async (t) => {
    t.mock.method(Date, "now", () => T0);
    const salah = dbPalsu(dokDasar());
    const h = await TS.jalankanAbsenSeminar(salah.db, { uid: "u1", programId: "sem1", bentuk: kodeSalah() });
    assert.equal(h.jenis, "galat");
    assert.equal(h.galat.alasan, "kodeTidakValid");
    assert.equal(salah.catatan.tulis.length, 1);
    const coba = salah.catatan.tulis[0].data.coba;
    assert.deepEqual(Object.keys(salah.catatan.tulis[0].data), ["coba"]);
    assert.deepEqual({ ...coba, terakhir: coba.terakhir.toMillis() }, { bukaKe: 1, gagalBeruntun: 1, totalTebakan: 1, jumlahKunci: 0, sampai: null, terakhir: T0 });
    assert.ok(!("uid" in coba));

    const tok = dbPalsu(dokDasar());
    const ht = await TS.jalankanAbsenSeminar(tok.db, { uid: "u1", programId: "sem1", bentuk: tokenSalah() });
    assert.equal(ht.galat.alasan, "kodeTidakValid");
    assert.deepEqual(tok.catatan.tulis, []);
  });

  test("sudahAbsen tanpa tulisan, waktuMs dari hadir.waktu; rahasia tertutup di transaksi walau cermin terbuka: absenTutup", async (t) => {
    t.mock.method(Date, "now", () => T0);
    const sudah = dbPalsu(dokDasar({ [jPendaftar]: pendaftar({ hadir: { waktu: stempel(T0 - MENIT), cara: "manual", olehUid: "adm" } }) }));
    const h = await TS.jalankanAbsenSeminar(sudah.db, { uid: "u1", programId: "sem1", bentuk: token() });
    assert.deepEqual(h.keluaran, { status: "sudahAbsen", waktuMs: T0 - MENIT, sekarangMs: T0 });
    keluaranSah("absen", h.keluaran);
    assert.deepEqual(sudah.catatan.tulis, []);

    const tutup = dbPalsu(dokDasar({ [jRahasia]: rahasia({ dibuka: false }) }));
    const g = await TS.jalankanAbsenSeminar(tutup.db, { uid: "u1", programId: "sem1", bentuk: token() });
    assert.equal(g.galat.alasan, "absenTutup");
    assert.deepEqual(tutup.catatan.tulis, []);
  });

  test("dokCobaSeminar: bentuk pendaftar.coba lolos skema pendaftar", () => {
    const c = TS.dokCobaSeminar({ bukaKe: 2, gagalBeruntun: 0, totalTebakan: 5, jumlahKunci: 1, sampaiMs: T0 + 5 * MENIT }, T0);
    assert.equal(c.sampai.toMillis(), T0 + 5 * MENIT);
    const d = { uid: "u1", email: "u1@contoh.id", programId: "sem1", jenis: "seminar", data: {}, status: "diterima", dibuat: c.terakhir, diperbarui: c.terakhir, coba: c };
    const galat = S.periksaBentukDokumen("pendaftar", d, "u1").filter((g) => g.includes("coba"));
    assert.deepEqual(galat, []);
  });
});

// ---------------------------------------------------------------------------------------------
// Penjaga sumber
// ---------------------------------------------------------------------------------------------

describe("penjaga sumber absen seminar", () => {
  const sumber = (jalur) => readFileSync(new URL(`../../src/bimbel/${jalur}.ts`, import.meta.url), "utf8").replace(/\/\*[\s\S]*?\*\//g, "").replace(/^\s*\/\/.*$/gm, "");

  test("presensi/seminar.ts tidak memakai gerbang bimbel dan tidak menulis diperbarui program", () => {
    const src = sumber("presensi/seminar");
    assert.doesNotMatch(src, /wajibProgramAktif|wajibBimbel|programAktif\(/);
    for (const baris of src.split("\n").filter((b) => b.includes("tx.update(refProg"))) assert.doesNotMatch(baris, /diperbarui/, baris);
  });

  test("absen/pengendali.ts bercabang ke seminar sebelum mengurai pertemuan; kodeAbsen bercabang setelah periksaMasukan", () => {
    const absen = sumber("absen/pengendali");
    const iCabang = absen.indexOf("data.pertemuanId === undefined");
    assert.ok(iCabang > 0 && iCabang < absen.indexOf("uraiPertemuanAtauGalat("), "cabang seminar sebelum uraiPertemuanAtauGalat");
    assert.match(absen, /berurutan\(`absen\|\$\{uid\}`/);
    const kodeAbsen = sumber("kodeAbsen/pengendali");
    const iPeriksa = kodeAbsen.indexOf("periksaMasukan(CALLABLE.kodeAbsen");
    const iSeminar = kodeAbsen.indexOf("masukan.pertemuanId === undefined");
    assert.ok(iPeriksa > 0 && iSeminar > iPeriksa && iSeminar < kodeAbsen.indexOf("uraiPertemuanAtauGalat("));
  });
});
