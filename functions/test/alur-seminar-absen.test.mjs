// Tes alur absen SEMINAR di emulator (kontrak 8.1, 8.2, 8.5, 8.6 bagian seminar, 9; A-112 sampai A-116). Mencakup
// `kelolaPresensi.{bukaSeminar, tutupSeminar, hadirSeminar, hapusHadirSeminar}`, `kodeAbsen` dan `absen` tanpa `pertemuanId`,
// daftar di tempat (`daftarProgram`), batal setelah hadir, peringatan `putuskan`, `simpan` setelah buka, dan penghapusan
// (`hapusProgram`, `hapusPendaftarProgram`, `hapusAkunSaya`). Data awal disemai langsung (rules mati); tindakan lewat callable asli.
// Jam fungsi adalah jam NYATA: waktu disemai relatif Date.now(), token/kode dihitung dari rahasia yang disemai atau dibaca.
// Jalankan lewat `npm run test:emulator` (ikut pola test/alur*.test.mjs).
import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { deleteApp as hapusAplikasiAdmin, initializeApp as mulaiAdmin } from "firebase-admin/app";
import { getFirestore as firestoreAdmin, Timestamp as TimestampAdmin } from "firebase-admin/firestore";
import { doc, Timestamp, writeBatch } from "firebase/firestore";
import { buatKlien, tutupKlien } from "./bantu.mjs";
import { PROYEK, fixtureSah, siapkanAlur } from "./bantu-alur-bimbel.mjs";
import { pendaftaranTerbuka, setuju } from "./bantu-profil.mjs";

const S = await import("../lib/bimbel/skema.js");
const KJ = await import("../lib/bimbel/kodeJendela.js");
const SM = await import("../lib/bimbel/absen/seminar.js");
const TS = await import("../lib/bimbel/absen/transaksiSeminar.js");
const A = await import("../lib/bimbel/daftar/aturan.js");
const M = await import("../lib/bimbel/absen/murni.js");

const MENIT = 60_000;
const HARI = 24 * 60 * MENIT;
const RAHASIA = "5e".repeat(32);
/** Periode terpanjang yang sah untuk rahasia yang disemai: batas jendela jarang terlewati saat tes berjalan. */
const PERIODE = 300;
const LABEL = S.LABEL_KODE_SEMINAR;
const BUKAN_ADMIN = "Hanya admin yang boleh melakukan ini.";
const HANYA_SEMINAR = "Fitur ini hanya untuk program seminar.";
const SIBUK = "Server sedang sibuk. Coba lagi.";

const ts = (milidetik) => Timestamp.fromMillis(milidetik);
const ms = (v) => (v !== null && typeof v === "object" && typeof v.toMillis === "function" ? v.toMillis() : v);
const tidur = (d) => new Promise((r) => setTimeout(r, d));

/** `{code, message, details}` galat sebuah janji (atau null). Klien Functions menambahkan " [status]" di ujung pesan; dibuang. */
async function galatDari(janji) {
  try {
    await janji;
    return null;
  } catch (e) {
    return { code: String(e.code ?? "").replace(/^functions\//, ""), message: String(e.message ?? "").replace(/ \[\d{3}\]$/, ""), details: e.details };
  }
}

/** Galat harus berkode, berpesan, dan beralasan persis ini (`alasan` undefined: tanpa details). */
function harusGalat(g, { code, pesan, alasan, sisaDetik, ket = "" }) {
  assert.notEqual(g, null, `harus galat ${ket}`);
  assert.equal(g.code, code, `kode ${ket}: ${JSON.stringify(g)}`);
  if (pesan !== undefined) assert.equal(g.message, pesan, `pesan ${ket}`);
  if (alasan === undefined) assert.equal(g.details, undefined, `tanpa details ${ket}`);
  else if (sisaDetik === undefined) assert.deepEqual(g.details, { alasan }, `details ${ket}`);
  else assert.deepEqual(g.details, { alasan, sisaDetik }, `details ${ket}`);
}

/** Galat absen dengan alasan `alasan`: kode dan pesan dari katalog kontrak. */
async function harusAlasan(janji, alasan, ket = "") {
  harusGalat(await galatDari(janji), { code: M.KODE_GALAT_ABSEN[alasan], pesan: M.PESAN_ABSEN[alasan], alasan, ket: `${alasan} ${ket}` });
}

let alur;
let admin;
let peserta;
let fasilitatorLain;
let belumVerifikasi;
let tamu;
let appAdmin;
let dbAdmin;
const klienLain = [];
const kolam = [];

before(async () => {
  alur = await siapkanAlur();
  admin = await alur.akun("sem-admin", { admin: true });
  peserta = await alur.akun("sem-peserta");
  fasilitatorLain = await alur.akun("sem-fasilitator");
  belumVerifikasi = await alur.akun("sem-belum", { terverifikasi: false });
  tamu = buatKlien(PROYEK, "sem-tamu", klienLain);
  appAdmin = mulaiAdmin({ projectId: PROYEK }, "seminar-absen");
  dbAdmin = firestoreAdmin(appAdmin);
  // Fasilitator sungguhan di program bimbel lain: tetap bukan admin bagi seminar.
  await tulis([
    ["program/sem-bimbel-lain", { ...fixtureSah("program", "bimbel lengkap 7 mapel 2 kelas 3 fase").data, status: "terbit" }],
    [
      "program/sem-bimbel-lain/slot/A_pu",
      { kelas: "A", mapel: "pu", tentor: [], tentorUid: [], fasilitator: [{ uid: fasilitatorLain.uid, nama: "F" }], fasilitatorUid: [fasilitatorLain.uid], diperbarui: ts(Date.now()) },
    ],
    [
      `keanggotaan/${fasilitatorLain.uid}`,
      { uid: fasilitatorLain.uid, programId: "sem-bimbel-lain", peran: "fasilitator", status: "diterima", kelas: null, mapel: ["pu"], nama: "F", dibuat: ts(Date.now()), diperbarui: ts(Date.now()) },
    ],
  ]);
});

after(async () => {
  await tutupKlien(klienLain);
  await alur?.bersihkan();
  if (appAdmin) await hapusAplikasiAdmin(appAdmin);
});

/** Akun peserta ke-`n` (dibuat sekali, dipakai ulang antar tes; pendaftarnya per program). */
async function akunKe(n) {
  while (kolam.length < n) kolam.push(await alur.akun(`sem-p${kolam.length + 1}`));
  return kolam[n - 1];
}

// ---------------------------------------------------------------------------------------------
// Penyemaian (rules mati)
// ---------------------------------------------------------------------------------------------

async function tulis(daftar) {
  await alur.seed(async (db) => {
    const batch = writeBatch(db);
    for (const [jalur, data] of daftar) batch.set(doc(db, jalur), data);
    await batch.commit();
  });
}

const DIPERBARUI_LAMA = Date.now() - 3 * HARI;

/** Program seminar terbit dengan periode pendaftaran terbuka; `u` menimpa kolom. */
function dokProgram(u = {}) {
  const n = Date.now();
  return {
    ...fixtureSah("program", "seminar lama dengan kuota besar").data,
    judul: "Seminar Absen Uji",
    buka: ts(n - HARI),
    tutup: ts(n + HARI),
    pendaftaran: pendaftaranTerbuka(),
    jumlahPendaftar: 0,
    dibuat: ts(DIPERBARUI_LAMA),
    diperbarui: ts(DIPERBARUI_LAMA),
    ...u,
  };
}

/** Cermin dan rahasia untuk absen yang terbuka satu jam lagi (pembukaan ke-`bukaKe`). */
const cerminTerbuka = (bukaKe = 1, sampai = Date.now() + 60 * MENIT) => ({ absenDibuka: true, absenSampai: ts(sampai), bukaKe });
const dokRahasia = (u = {}) => ({ kunci: RAHASIA, bukaKe: 1, periodeDetik: PERIODE, dibuka: true, absenSampai: ts(Date.now() + 60 * MENIT), dibuat: ts(Date.now()), ...u });

function dokPendaftar(P, uid, u = {}) {
  return {
    ...fixtureSah("pendaftar", "seminar tanpa foto dan tanpa peran").data,
    uid,
    email: `${uid}@contoh.id`,
    programId: P,
    status: "diterima",
    kelas: null,
    dibuat: ts(DIPERBARUI_LAMA),
    diperbarui: ts(DIPERBARUI_LAMA),
    ...u,
  };
}

/**
 * Semai satu program seminar. `terbuka`: cermin dan rahasia absen terbuka (rahasia `RAHASIA`, periode 300 detik). `pendaftar`:
 * `[{uid, ...penggantian}]`. `rahasia`: penggantian dokumen rahasia (null: tanpa rahasia).
 */
async function semai(P, { program = {}, terbuka = true, rahasia = {}, pendaftar = [] } = {}) {
  const daftar = [[`program/${P}`, dokProgram({ ...(terbuka ? cerminTerbuka() : {}), jumlahPendaftar: pendaftar.length, ...program })]];
  if (terbuka && rahasia !== null) daftar.push([`program/${P}/rahasia/kunci`, dokRahasia(rahasia)]);
  for (const { uid, ...u } of pendaftar) daftar.push([`program/${P}/pendaftar/${uid}`, dokPendaftar(P, uid, u)]);
  await tulis(daftar);
}

const baca = {
  program: (P) => alur.baca(`program/${P}`),
  rahasia: (P) => alur.baca(`program/${P}/rahasia/kunci`),
  pendaftar: (P, uid) => alur.baca(`program/${P}/pendaftar/${uid}`),
};

/** Token dan kode jendela sekarang (+ `selisih`) dengan label seminar. */
function kode(selisih = 0, { bukaKe = 1, rahasiaHex = RAHASIA, periode = PERIODE } = {}) {
  return KJ.turunkanKode(rahasiaHex, LABEL, bukaKe, KJ.nomorJendela(Date.now(), periode) + selisih);
}

/** Kode dari rahasia yang tersimpan (setelah `bukaSeminar` asli). */
async function kodeDariRahasia(P, selisih = 0) {
  const r = await baca.rahasia(P);
  return KJ.turunkanKode(r.kunci, LABEL, r.bukaKe, KJ.nomorJendela(Date.now(), r.periodeDetik) + selisih);
}

/** Kode 6 digit yang salah untuk jendela sekarang dan sebelumnya. */
function kodeSalah(opsi = {}) {
  const sah = new Set([0, -1, 1].map((s) => kode(s, opsi).kode));
  for (let n = 246810; ; n++) {
    const k = String(n % 1_000_000).padStart(6, "0");
    if (!sah.has(k)) return k;
  }
}

const absen = (akun, P, data) => akun.panggil("absen", { programId: P, ...data });
const presensi = (akun, aksi, P, data = {}) => akun.panggil("kelolaPresensi", { aksi, programId: P, ...data });
const kodeAbsen = (akun, P) => akun.panggil("kodeAbsen", { programId: P });
const daftar = (akun, P) => akun.panggil("daftarProgram", { programId: P, data: { setuju: setuju("seminar") } });

const keluaranSah = (callable, r, aksi) => assert.deepEqual(S.periksaKeluaran(callable, r, aksi), [], `keluaran ${callable}.${aksi ?? ""}: ${JSON.stringify(r)}`);
const dokumenSah = (nama, data, id) => assert.deepEqual(S.periksaBentukDokumen(nama, data, id), [], `${nama}: ${JSON.stringify(data)}`);

// ---------------------------------------------------------------------------------------------
// bukaSeminar, tutupSeminar, rotasi
// ---------------------------------------------------------------------------------------------

test("bukaSeminar: admin membuka; rahasia dan cermin ditulis bersama; klik ganda aman; rotasi menaikkan bukaKe; diperbarui program tetap", async () => {
  const P = "sa-buka";
  await semai(P, { terbuka: false });
  const sebelum = Date.now();
  const r = await presensi(admin, "bukaSeminar", P);
  const sesudah = Date.now();
  keluaranSah("kelolaPresensi", r, "bukaSeminar");
  assert.equal(r.absenDibuka, true);
  assert.equal(r.bukaKe, 1);
  assert.ok(r.absenSampaiMs >= sebelum + 240 * MENIT && r.absenSampaiMs <= sesudah + 240 * MENIT, "240 menit dari jam server");

  const rahasia = await baca.rahasia(P);
  dokumenSah("rahasiaSeminar", rahasia, S.DOKUMEN_KUNCI);
  assert.match(rahasia.kunci, /^[0-9a-f]{64}$/);
  assert.deepEqual([rahasia.bukaKe, rahasia.periodeDetik, rahasia.dibuka, ms(rahasia.absenSampai)], [1, S.POIN_BAWAAN.kodeDetik, true, r.absenSampaiMs]);
  const p = await baca.program(P);
  dokumenSah("program", p, P);
  assert.deepEqual([p.absenDibuka, ms(p.absenSampai), p.bukaKe], [true, r.absenSampaiMs, 1]);
  assert.equal(ms(p.diperbarui), DIPERBARUI_LAMA, "membuka absen bukan suntingan program");
  assert.equal(p.diperbaruiOleh, undefined);

  // Klik ganda: keadaan yang sama tanpa memutar rahasia.
  assert.deepEqual(await presensi(admin, "bukaSeminar", P), r);
  assert.equal((await baca.rahasia(P)).kunci, rahasia.kunci);

  // Rotasi: rahasia baru, bukaKe 2, absenSampai baru; cermin ikut.
  const r2 = await presensi(admin, "bukaSeminar", P, { rotasi: true });
  keluaranSah("kelolaPresensi", r2, "bukaSeminar");
  assert.equal(r2.bukaKe, 2);
  assert.ok(r2.absenSampaiMs >= r.absenSampaiMs);
  const rahasia2 = await baca.rahasia(P);
  assert.notEqual(rahasia2.kunci, rahasia.kunci);
  assert.equal(rahasia2.bukaKe, 2);
  const p2 = await baca.program(P);
  assert.deepEqual([p2.absenDibuka, ms(p2.absenSampai), p2.bukaKe], [true, r2.absenSampaiMs, 2]);
  assert.equal(ms(p2.diperbarui), DIPERBARUI_LAMA);

  // kodeAbsen mengikuti rahasia terbaru.
  const k = await kodeAbsen(admin, P);
  keluaranSah("kodeAbsen", k);
  assert.equal(k.bukaKe, 2);
  assert.equal(k.absenSampaiMs, r2.absenSampaiMs);
  const w = KJ.nomorJendela(k.sekarangMs, rahasia2.periodeDetik);
  assert.deepEqual({ token: k.daftar[0].token, kode: k.daftar[0].kode }, KJ.turunkanKode(rahasia2.kunci, LABEL, 2, w));
});

test("tutupSeminar: rahasia dan cermin tertutup (min(sekarang, lama)); idempoten; buka ulang menaikkan bukaKe dan hadir tetap", async () => {
  const P = "sa-tutup";
  const p1 = await akunKe(1);
  await semai(P, { terbuka: false, pendaftar: [{ uid: p1.uid }] });
  await presensi(admin, "bukaSeminar", P);
  assert.equal((await absen(p1, P, { token: (await kodeDariRahasia(P)).token })).status, "berhasil");

  const sebelum = Date.now();
  const r = await presensi(admin, "tutupSeminar", P);
  const sesudah = Date.now();
  assert.deepEqual(r, { ditutup: true });
  keluaranSah("kelolaPresensi", r, "tutupSeminar");
  const rahasia = await baca.rahasia(P);
  const p = await baca.program(P);
  assert.equal(rahasia.dibuka, false);
  assert.equal(p.absenDibuka, false);
  assert.ok(ms(rahasia.absenSampai) >= sebelum && ms(rahasia.absenSampai) <= sesudah);
  assert.equal(ms(p.absenSampai), ms(rahasia.absenSampai));
  assert.equal(p.bukaKe, 1);
  assert.equal(ms(p.diperbarui), DIPERBARUI_LAMA);

  // Idempoten: tanpa tulisan.
  await tidur(20);
  assert.deepEqual(await presensi(admin, "tutupSeminar", P), { ditutup: true });
  assert.deepEqual(await baca.rahasia(P), rahasia);
  assert.deepEqual(await baca.program(P), p);
  await harusAlasan(kodeAbsen(admin, P), "absenTutup", "kodeAbsen setelah tutup");
  await harusAlasan(absen(p1, P, { token: kode().token }), "absenTutup", "absen setelah tutup");

  // Buka ulang: bukaKe 2, hadir tetap.
  const hadir = (await baca.pendaftar(P, p1.uid)).hadir;
  const r2 = await presensi(admin, "bukaSeminar", P);
  assert.equal(r2.bukaKe, 2);
  assert.deepEqual((await baca.pendaftar(P, p1.uid)).hadir, hadir);

  // Tutup tetap boleh setelah program selesai.
  await tulis([[`program/${P}`, { ...(await baca.program(P)), status: "selesai" }]]);
  assert.deepEqual(await presensi(admin, "tutupSeminar", P), { ditutup: true });
  assert.equal((await baca.rahasia(P)).dibuka, false);
});

test("bukan admin ditolak untuk keempat aksi dan kodeAbsen (peserta, fasilitator program lain), tanpa petunjuk dan tanpa tulisan", async () => {
  const P = "sa-bukan-admin";
  const p1 = await akunKe(1);
  await semai(P, { pendaftar: [{ uid: p1.uid }, { uid: peserta.uid }] });
  const awal = { program: await baca.program(P), rahasia: await baca.rahasia(P), p1: await baca.pendaftar(P, p1.uid) };
  for (const akun of [peserta, fasilitatorLain]) {
    for (const [aksi, data] of [
      ["bukaSeminar", {}],
      ["bukaSeminar", { rotasi: true }],
      ["tutupSeminar", {}],
      ["hadirSeminar", { uid: p1.uid }],
      ["hapusHadirSeminar", { uid: p1.uid }],
    ]) {
      for (const pid of [P, "sa-tidak-ada"]) {
        harusGalat(await galatDari(presensi(akun, aksi, pid, data)), { code: "permission-denied", pesan: BUKAN_ADMIN, ket: `${akun.nama} ${aksi} ${pid}` });
      }
    }
    for (const pid of [P, "sa-tidak-ada"]) {
      harusGalat(await galatDari(kodeAbsen(akun, pid)), { code: "permission-denied", pesan: BUKAN_ADMIN, ket: `${akun.nama} kodeAbsen ${pid}` });
    }
  }
  // Masukan rusak dari orang luar tetap dijawab permission-denied (bentuk diperiksa sesudah peran).
  harusGalat(await galatDari(presensi(peserta, "hadirSeminar", P, { uid: "a/b" })), { code: "permission-denied", pesan: BUKAN_ADMIN });
  const g1 = await galatDari(presensi(belumVerifikasi, "bukaSeminar", P));
  assert.deepEqual([g1?.code, g1?.message], ["failed-precondition", "Verifikasi email kamu terlebih dahulu."]);
  assert.equal((await galatDari(presensi(tamu, "bukaSeminar", P)))?.code, "unauthenticated");
  assert.equal((await galatDari(kodeAbsen(tamu, P)))?.code, "unauthenticated");
  assert.deepEqual({ program: await baca.program(P), rahasia: await baca.rahasia(P), p1: await baca.pendaftar(P, p1.uid) }, awal);
});

test("status program: buka ditolak saat draf dan selesai; tutup dan hadir ditolak saat draf; bimbel, dihapus, data dihapus, tidak ada", async () => {
  const p1 = await akunKe(1);
  for (const status of ["draf", "selesai"]) {
    const P = `sa-status-${status}`;
    await semai(P, { terbuka: false, program: { status }, pendaftar: [{ uid: p1.uid }] });
    for (const data of [{}, { rotasi: true }]) {
      harusGalat(await galatDari(presensi(admin, "bukaSeminar", P, data)), { code: "failed-precondition", pesan: "Absen seminar hanya bisa dibuka saat program sudah terbit." });
    }
    assert.equal(await baca.rahasia(P), undefined, `${status}: tanpa rahasia`);
    assert.equal((await baca.program(P)).absenDibuka, undefined, `${status}: tanpa cermin`);
  }
  // Draf: tutup dan hadir juga ditolak; selesai: hadir manual boleh.
  for (const aksi of ["tutupSeminar", "hadirSeminar", "hapusHadirSeminar"]) {
    harusGalat(await galatDari(presensi(admin, aksi, "sa-status-draf", { ...(aksi === "tutupSeminar" ? {} : { uid: p1.uid }) })), {
      code: "failed-precondition",
      pesan: SM.PESAN_STATUS_SEMINAR,
      ket: aksi,
    });
  }
  assert.deepEqual(await presensi(admin, "hadirSeminar", "sa-status-selesai", { uid: p1.uid }), { status: "berhasil" });

  const PB = "sa-status-bimbel";
  await tulis([[`program/${PB}`, { ...fixtureSah("program", "bimbel lengkap 7 mapel 2 kelas 3 fase").data, status: "terbit" }]]);
  const PH = "sa-status-dihapus";
  await semai(PH, { program: { status: "dihapus" } });
  const PD = "sa-status-data-dihapus";
  await semai(PD, { program: { dataDihapus: ts(Date.now() - HARI) } });
  for (const [aksi, data] of [
    ["bukaSeminar", {}],
    ["tutupSeminar", {}],
    ["hadirSeminar", { uid: p1.uid }],
    ["hapusHadirSeminar", { uid: p1.uid }],
  ]) {
    harusGalat(await galatDari(presensi(admin, aksi, PB, data)), { code: "failed-precondition", pesan: HANYA_SEMINAR, ket: `${aksi} bimbel` });
    harusGalat(await galatDari(presensi(admin, aksi, PH, data)), { code: "failed-precondition", pesan: "Program sedang dihapus.", ket: `${aksi} dihapus` });
    harusGalat(await galatDari(presensi(admin, aksi, PD, data)), { code: "failed-precondition", pesan: SM.PESAN_DATA_SEMINAR_DIHAPUS, ket: `${aksi} dataDihapus` });
    harusGalat(await galatDari(presensi(admin, aksi, "sa-tidak-ada", data)), { code: "not-found", pesan: "Program tidak ditemukan.", ket: `${aksi} tidak ada` });
  }
  harusGalat(await galatDari(kodeAbsen(admin, PB)), { code: "failed-precondition", pesan: HANYA_SEMINAR });
  harusGalat(await galatDari(kodeAbsen(admin, "sa-tidak-ada")), { code: "not-found", pesan: "Program tidak ditemukan." });
  for (const P of [PH, PD, "sa-status-draf"]) await harusAlasan(kodeAbsen(admin, P), "programTidakAktif", P);
});

test("masukan tidak sah ditolak invalid-argument (admin), termasuk jam klien dan pertemuanId null", async () => {
  const P = "sa-masukan";
  await semai(P);
  for (const data of [
    { aksi: "bukaSeminar", programId: P, rotasi: "ya" },
    { aksi: "bukaSeminar", programId: P, pertemuanId: "A_pu_1" },
    { aksi: "bukaSeminar", programId: P, sekarangMs: 1 },
    { aksi: "tutupSeminar" },
    { aksi: "hadirSeminar", programId: P },
    { aksi: "hadirSeminar", programId: P, uid: "a/b" },
    { aksi: "hapusHadirSeminar", programId: "../x", uid: "u1" },
  ]) {
    assert.equal((await galatDari(admin.panggil("kelolaPresensi", data)))?.code, "invalid-argument", JSON.stringify(data));
  }
  for (const data of [{ programId: P, sekarangMs: 1 }, { programId: P, pertemuanId: null }, {}]) {
    assert.equal((await galatDari(admin.panggil("kodeAbsen", data)))?.code, "invalid-argument", JSON.stringify(data));
  }
  for (const data of [{ programId: P }, { programId: P, token: kode().token, kode: kode().kode }, { programId: P, kode: "12345" }, { programId: P, pertemuanId: null, token: kode().token }]) {
    assert.equal((await galatDari(peserta.panggil("absen", data)))?.code, "invalid-argument", JSON.stringify(data));
  }
});

// ---------------------------------------------------------------------------------------------
// kodeAbsen seminar
// ---------------------------------------------------------------------------------------------

test("kodeAbsen seminar: admin saja, tanpa penulisan, kode dari rahasia berlabel seminar; tertutup absenTutup", async () => {
  const P = "sa-kode";
  await semai(P);
  const awal = { program: await baca.program(P), rahasia: await baca.rahasia(P) };
  const k = await kodeAbsen(admin, P);
  keluaranSah("kodeAbsen", k);
  assert.equal(k.periodeDetik, PERIODE);
  assert.equal(k.bukaKe, 1);
  assert.equal(k.absenSampaiMs, ms(awal.rahasia.absenSampai));
  assert.equal(k.daftar.length, 6);
  const w = KJ.nomorJendela(k.sekarangMs, PERIODE);
  k.daftar.forEach((d, i) => assert.deepEqual({ token: d.token, kode: d.kode }, KJ.turunkanKode(RAHASIA, LABEL, 1, w + i)));
  // Kode seminar bukan kode pertemuan bimbel dengan rahasia yang sama.
  assert.notEqual(k.daftar[0].token, KJ.turunkanKode(RAHASIA, "A_pu_1", 1, w).token);
  assert.ok(!JSON.stringify(k).includes(RAHASIA), "rahasia tidak keluar");
  assert.deepEqual({ program: await baca.program(P), rahasia: await baca.rahasia(P) }, awal, "tanpa penulisan");

  const PT = "sa-kode-tutup";
  await semai(PT, { rahasia: { dibuka: false } });
  await harusAlasan(kodeAbsen(admin, PT), "absenTutup");
  const PX = "sa-kode-tanpa-rahasia";
  await semai(PX, { terbuka: false });
  await harusAlasan(kodeAbsen(admin, PX), "absenTutup");
});

// ---------------------------------------------------------------------------------------------
// absen peserta
// ---------------------------------------------------------------------------------------------

test("absen dengan token QR dan kode 6 digit: hadir tercatat (cara qr/kode, olehUid null), coba dihapus, diperbarui pendaftar tetap", async () => {
  const P = "sa-absen";
  const [p1, p2] = [await akunKe(1), await akunKe(2)];
  const coba = { bukaKe: 1, gagalBeruntun: 2, totalTebakan: 3, jumlahKunci: 0, sampai: null, terakhir: ts(Date.now() - MENIT) };
  await semai(P, { pendaftar: [{ uid: p1.uid }, { uid: p2.uid, coba }] });

  const sebelum = Date.now();
  const r1 = await absen(p1, P, { token: kode().token });
  const sesudah = Date.now();
  keluaranSah("absen", r1);
  assert.deepEqual(Object.keys(r1).sort(), ["sekarangMs", "status", "waktuMs"], "tanpa poin dan peringkat");
  assert.equal(r1.status, "berhasil");
  assert.ok(r1.waktuMs >= sebelum && r1.waktuMs <= sesudah);
  const d1 = await baca.pendaftar(P, p1.uid);
  dokumenSah("pendaftar", d1, p1.uid);
  assert.deepEqual([d1.hadir.cara, d1.hadir.olehUid], ["qr", null]);
  assert.ok(Math.abs(ms(d1.hadir.waktu) - r1.waktuMs) < 5000);
  assert.equal(ms(d1.diperbarui), DIPERBARUI_LAMA, "diperbarui pendaftar tidak disentuh");
  assert.equal(d1.coba, undefined);

  const r2 = await absen(p2, P, { kode: kode(-1).kode });
  assert.equal(r2.status, "berhasil");
  const d2 = await baca.pendaftar(P, p2.uid);
  dokumenSah("pendaftar", d2, p2.uid);
  assert.deepEqual([d2.hadir.cara, d2.hadir.olehUid], ["kode", null]);
  assert.equal(d2.coba, undefined, "coba dihapus setelah berhasil");

  // sudahAbsen: data yang ada, tanpa tulisan.
  const r3 = await absen(p1, P, { kode: kode().kode });
  keluaranSah("absen", r3);
  assert.equal(r3.status, "sudahAbsen");
  assert.equal(r3.waktuMs, ms(d1.hadir.waktu));
  assert.deepEqual(await baca.pendaftar(P, p1.uid), d1);
  // Program tidak tersentuh absen (penghitung, cermin).
  const p = await baca.program(P);
  assert.equal(p.jumlahPendaftar, 2);
  assert.equal(ms(p.diperbarui), DIPERBARUI_LAMA);
});

test("token salah tidak dihitung; kode salah dihitung; kunci pada 5, berhenti pada 15; buka ulang mereset", async () => {
  const P = "sa-kunci";
  const p1 = await akunKe(1);
  await semai(P, { pendaftar: [{ uid: p1.uid }] });
  for (const token of ["AAAAAAAAAAAAAAAA", KJ.turunkanKode(RAHASIA, "A_pu_1", 1, KJ.nomorJendela(Date.now(), PERIODE)).token, kode(-2).token]) {
    await harusAlasan(absen(p1, P, { token }), "kodeTidakValid", "token salah");
  }
  assert.equal((await baca.pendaftar(P, p1.uid)).coba, undefined, "token salah tidak dicatat");

  const salah = kodeSalah();
  for (let i = 0; i < 5; i++) await harusAlasan(absen(p1, P, { kode: salah }), "kodeTidakValid", `kode salah ${i + 1}`);
  const c = (await baca.pendaftar(P, p1.uid)).coba;
  assert.deepEqual([c.bukaKe, c.gagalBeruntun, c.totalTebakan, c.jumlahKunci], [1, 0, 5, 1]);
  assert.ok(ms(c.sampai) > Date.now() + 4 * MENIT);
  assert.equal(c.uid, undefined, "coba seminar tanpa uid");
  const g = await galatDari(absen(p1, P, { kode: kode().kode }));
  assert.equal(g.code, "resource-exhausted");
  assert.equal(g.details.alasan, "terkunci");
  assert.ok(g.details.sisaDetik > 240 && g.details.sisaDetik <= 300);
  assert.equal(g.message, M.pesanTerkunci(g.details.sisaDetik));

  // Satu langkah dari batas 15, kunci kedua sudah lewat: satu tebakan lagi lalu menetap.
  await tulis([[`program/${P}/pendaftar/${p1.uid}`, dokPendaftar(P, p1.uid, { coba: { ...c, totalTebakan: 14, jumlahKunci: 2, gagalBeruntun: 4, sampai: ts(Date.now() - MENIT) } })]]);
  await harusAlasan(absen(p1, P, { kode: salah }), "kodeTidakValid", "tebakan ke-15");
  assert.equal((await baca.pendaftar(P, p1.uid)).coba.totalTebakan, 15);
  await harusAlasan(absen(p1, P, { kode: kode().kode }), "terlaluBanyak", "kode benar setelah 15");
  await harusAlasan(absen(p1, P, { token: kode().token }), "terlaluBanyak", "token benar setelah 15");
  assert.equal((await baca.pendaftar(P, p1.uid)).hadir, undefined);

  // Admin membuka ulang (rotasi): penghitung lama tidak berlaku lagi, kode pembukaan baru diterima.
  await presensi(admin, "bukaSeminar", P, { rotasi: true });
  await harusAlasan(absen(p1, P, { kode: kode().kode }), "kodeTidakValid", "kode pembukaan lama");
  const r = await absen(p1, P, { kode: (await kodeDariRahasia(P)).kode });
  assert.equal(r.status, "berhasil");
  const akhir = await baca.pendaftar(P, p1.uid);
  assert.equal(akhir.hadir.cara, "kode");
  assert.equal(akhir.coba, undefined);
});

/** `jalankanAbsenSeminar` langsung (Admin SDK, tanpa antrean per akun); `aborted` diulang seperti klien. */
async function tembakLangsung(m) {
  for (let i = 0; ; i++) {
    try {
      return await TS.jalankanAbsenSeminar(dbAdmin, m);
    } catch (e) {
      if (e?.code !== "aborted" || i >= 20) throw e;
      await tidur(20 + Math.floor(Math.random() * 80));
    }
  }
}

/** Ulangi (seperti klien) yang `aborted`; galat lain dan hasil dikembalikan apa adanya. */
async function selesaikan(buat) {
  for (let i = 0; ; i++) {
    const g = await galatDari(buat());
    if (g === null || g.code !== "aborted" || i >= 4) return g;
    assert.equal(g.message, SIBUK);
  }
}

test("tebakan paralel dari satu akun tidak melewati batas: lewat callable dan langsung ke transaksi (tanpa antrean)", async (t) => {
  const P = "sa-paralel";
  const [p1, p2] = [await akunKe(1), await akunKe(2)];
  await semai(P, { pendaftar: [{ uid: p1.uid }, { uid: p2.uid }] });
  const salah = kodeSalah();

  const lewatCallable = await Promise.all(Array.from({ length: 20 }, () => selesaikan(() => absen(p1, P, { kode: salah }))));
  const alasan1 = lewatCallable.map((g) => g?.details?.alasan ?? g?.code);
  t.diagnostic(`callable: ${JSON.stringify(alasan1)}`);
  const c1 = (await baca.pendaftar(P, p1.uid)).coba;
  assert.equal(c1.totalTebakan, alasan1.filter((a) => a === "kodeTidakValid").length, "tiap tebakan yang dievaluasi tercatat tepat sekali");
  assert.equal(c1.totalTebakan, 5, "lima gagal beruntun mengunci; sisanya terkunci");
  assert.equal(c1.jumlahKunci, 1);
  assert.equal(alasan1.filter((a) => a === "terkunci").length, 15);

  // Langsung ke transaksi lewat Admin SDK, tanpa antrean per akun: yang menjaga penghitung hanyalah transaksi Firestore.
  const m = { uid: p2.uid, programId: P, bentuk: { jenis: "kode", nilai: salah } };
  const langsung = await Promise.all(Array.from({ length: 20 }, () => tembakLangsung(m)));
  const alasan2 = langsung.map((h) => (h.jenis === "galat" ? h.galat.alasan : h.keluaran.status));
  t.diagnostic(`langsung: ${JSON.stringify(alasan2)}`);
  assert.ok(alasan2.every((a) => ["kodeTidakValid", "terkunci"].includes(a)), JSON.stringify(alasan2));
  const c2 = (await baca.pendaftar(P, p2.uid)).coba;
  assert.equal(c2.totalTebakan, alasan2.filter((a) => a === "kodeTidakValid").length);
  assert.equal(c2.totalTebakan, 5);
  assert.equal(c2.jumlahKunci, 1);

  // Satu langkah dari batas (14 tebakan, kunci kedua sudah lewat): tepat satu tebakan dievaluasi, totalTebakan tidak lewat 15.
  const p3 = await akunKe(3);
  const awal = { bukaKe: 1, gagalBeruntun: 4, totalTebakan: 14, jumlahKunci: 2, sampai: ts(Date.now() - MENIT), terakhir: ts(Date.now() - MENIT) };
  await tulis([[`program/${P}/pendaftar/${p3.uid}`, dokPendaftar(P, p3.uid, { coba: awal })]]);
  const batas = await Promise.all(Array.from({ length: 20 }, () => tembakLangsung({ ...m, uid: p3.uid })));
  const alasan3 = batas.map((h) => (h.jenis === "galat" ? h.galat.alasan : h.keluaran.status));
  t.diagnostic(`langsung dari 14: ${JSON.stringify(alasan3)}`);
  assert.equal(alasan3.filter((a) => a === "kodeTidakValid").length, 1);
  assert.equal(alasan3.filter((a) => a === "terlaluBanyak").length, 19);
  const c3 = (await baca.pendaftar(P, p3.uid)).coba;
  assert.equal(c3.totalTebakan, 15);
  assert.equal(c3.jumlahKunci, 3);
  for (const uid of [p1.uid, p2.uid, p3.uid]) assert.equal((await baca.pendaftar(P, uid)).hadir, undefined);
});

test("absenTutup: setelah tutup, setelah absenSampai lewat (Admin SDK), dan saat cermin terbuka tetapi rahasia sudah lewat", async () => {
  const P = "sa-lewat";
  const p1 = await akunKe(1);
  await semai(P, { pendaftar: [{ uid: p1.uid }] });
  const lalu = TimestampAdmin.fromMillis(Date.now() - MENIT);
  // Rahasia lewat, cermin masih terbuka: pemeriksaan awal lolos, transaksi menolak. Kode salah pun tidak dicatat.
  await dbAdmin.doc(`program/${P}/rahasia/kunci`).update({ absenSampai: lalu });
  await harusAlasan(absen(p1, P, { kode: kodeSalah() }), "absenTutup", "rahasia lewat");
  await harusAlasan(absen(p1, P, { token: kode().token }), "absenTutup", "rahasia lewat (token)");
  await harusAlasan(kodeAbsen(admin, P), "absenTutup", "kodeAbsen rahasia lewat");
  // Keduanya lewat.
  await dbAdmin.doc(`program/${P}`).update({ absenSampai: lalu });
  await harusAlasan(absen(p1, P, { token: kode().token }), "absenTutup", "cermin lewat");
  assert.equal((await baca.pendaftar(P, p1.uid)).coba, undefined);
  // Ditutup admin.
  const P2 = "sa-lewat-tutup";
  await semai(P2, { pendaftar: [{ uid: p1.uid }] });
  await presensi(admin, "tutupSeminar", P2);
  await harusAlasan(absen(p1, P2, { token: kode().token }), "absenTutup", "tutup");
  // Bimbel tanpa pertemuanId: bukan seminar, programTidakAktif.
  await harusAlasan(absen(p1, "sem-bimbel-lain", { token: kode().token }), "programTidakAktif", "bimbel");
});

test("belumDaftar, belumDiterima, ditolak -> bukanAnggota; program tidak aktif; admin hanya di program uji", async () => {
  const P = "sa-syarat";
  const [p1, p2, p3] = [await akunKe(1), await akunKe(2), await akunKe(3)];
  await semai(P, { pendaftar: [{ uid: p2.uid, status: "menunggu" }, { uid: p3.uid, status: "ditolak" }, { uid: admin.uid }] });
  await harusAlasan(absen(p1, P, { token: kode().token }), "belumDaftar");
  await harusAlasan(absen(p1, P, { kode: kodeSalah() }), "belumDaftar", "kode salah");
  assert.equal(await baca.pendaftar(P, p1.uid), undefined, "tidak ada pendaftar yang dibuat");
  await harusAlasan(absen(p2, P, { token: kode().token }), "belumDiterima");
  await harusAlasan(absen(p3, P, { token: kode().token }), "bukanAnggota");
  for (const [akun, alasan] of [
    [p2, "belumDiterima"],
    [p3, "bukanAnggota"],
  ]) {
    await harusAlasan(absen(akun, P, { kode: kodeSalah() }), alasan, "kode salah");
    const d = await baca.pendaftar(P, akun.uid);
    assert.equal(d.coba, undefined, "tebakan orang yang belum diterima tidak dihitung");
    assert.equal(d.hadir, undefined);
  }
  // Admin dengan pendaftar diterima di program bukan uji: programTidakAktif; di program uji: boleh.
  await harusAlasan(absen(admin, P, { token: kode().token }), "programTidakAktif", "admin bukan uji");
  const PU = "sa-syarat-uji";
  await semai(PU, { program: { uji: true }, pendaftar: [{ uid: admin.uid }] });
  assert.equal((await absen(admin, PU, { token: kode().token })).status, "berhasil");
  // Program draf atau selesai.
  for (const status of ["draf", "selesai"]) {
    const PS = `sa-syarat-${status}`;
    await semai(PS, { program: { status }, pendaftar: [{ uid: p1.uid }] });
    await harusAlasan(absen(p1, PS, { token: kode().token }), "programTidakAktif", status);
  }
  await harusAlasan(absen(p1, "sa-tidak-ada", { token: kode().token }), "programTidakAktif", "tidak ada");
});

// ---------------------------------------------------------------------------------------------
// Hadir manual
// ---------------------------------------------------------------------------------------------

test("hadirSeminar: hadir manual idempoten dan tidak menimpa QR; menolak menunggu dan pendaftar tidak ada; hapusHadirSeminar idempoten", async () => {
  const P = "sa-manual";
  const [p1, p2, p3] = [await akunKe(1), await akunKe(2), await akunKe(3)];
  const coba = { bukaKe: 1, gagalBeruntun: 1, totalTebakan: 1, jumlahKunci: 0, sampai: null, terakhir: ts(Date.now()) };
  await semai(P, { pendaftar: [{ uid: p1.uid, coba }, { uid: p2.uid }, { uid: p3.uid, status: "menunggu" }] });

  const r = await presensi(admin, "hadirSeminar", P, { uid: p1.uid });
  assert.deepEqual(r, { status: "berhasil" });
  keluaranSah("kelolaPresensi", r, "hadirSeminar");
  const d1 = await baca.pendaftar(P, p1.uid);
  dokumenSah("pendaftar", d1, p1.uid);
  assert.deepEqual([d1.hadir.cara, d1.hadir.olehUid], ["manual", admin.uid]);
  assert.ok(Math.abs(ms(d1.hadir.waktu) - Date.now()) < 10_000);
  assert.equal(d1.coba, undefined, "coba dihapus");
  assert.equal(ms(d1.diperbarui), DIPERBARUI_LAMA);
  assert.deepEqual(await presensi(admin, "hadirSeminar", P, { uid: p1.uid }), { status: "sudahAbsen" });
  assert.deepEqual(await baca.pendaftar(P, p1.uid), d1, "idempoten tanpa tulisan");
  // Peserta yang sudah hadir lewat manual mendapat sudahAbsen saat memindai.
  assert.equal((await absen(p1, P, { token: kode().token })).status, "sudahAbsen");

  await absen(p2, P, { token: kode().token });
  const d2 = await baca.pendaftar(P, p2.uid);
  assert.deepEqual(await presensi(admin, "hadirSeminar", P, { uid: p2.uid }), { status: "sudahAbsen" });
  assert.deepEqual(await baca.pendaftar(P, p2.uid), d2, "hadir QR tidak ditimpa");

  harusGalat(await galatDari(presensi(admin, "hadirSeminar", P, { uid: p3.uid })), { code: "failed-precondition", pesan: "Terima pendaftar ini dulu sebelum menandai hadir." });
  harusGalat(await galatDari(presensi(admin, "hadirSeminar", P, { uid: "bukan-pendaftar" })), { code: "not-found", pesan: "Pendaftar tidak ditemukan." });
  assert.equal((await baca.pendaftar(P, p3.uid)).hadir, undefined);
  assert.equal(await baca.pendaftar(P, "bukan-pendaftar"), undefined);

  const h = await presensi(admin, "hapusHadirSeminar", P, { uid: p1.uid });
  assert.deepEqual(h, { dihapus: true });
  keluaranSah("kelolaPresensi", h, "hapusHadirSeminar");
  const tanpa = await baca.pendaftar(P, p1.uid);
  assert.equal("hadir" in tanpa, false, "kolom hadir dihapus");
  assert.equal(ms(tanpa.diperbarui), DIPERBARUI_LAMA);
  assert.deepEqual(await presensi(admin, "hapusHadirSeminar", P, { uid: p1.uid }), { dihapus: false });
  assert.deepEqual(await presensi(admin, "hapusHadirSeminar", P, { uid: "bukan-pendaftar" }), { dihapus: false });
  assert.deepEqual(await presensi(admin, "hapusHadirSeminar", P, { uid: p3.uid }), { dihapus: false });
  // Setelah dihapus, peserta bisa absen lagi selama absen terbuka.
  assert.equal((await absen(p1, P, { kode: kode().kode })).status, "berhasil");
  assert.equal((await baca.pendaftar(P, p1.uid)).hadir.cara, "kode");
});

// ---------------------------------------------------------------------------------------------
// Daftar di tempat, batal, putuskan
// ---------------------------------------------------------------------------------------------

test("daftar di tempat: boleh saat periode tutup dan absen terbuka; kuota penuh ditolak; kirim ulang di luar periode ditolak; ditolak setelah tutup", async () => {
  const P = "sa-tempat";
  const n = Date.now();
  const [lama, a, b, c] = [await akunKe(1), await alur.akun("sem-tempat-a"), await alur.akun("sem-tempat-b"), await alur.akun("sem-tempat-c")];
  await semai(P, { terbuka: false, program: { buka: ts(n - 3 * HARI), tutup: ts(n - HARI), kuota: 2 }, pendaftar: [{ uid: lama.uid }] });
  harusGalat(await galatDari(daftar(a, P)), { code: "failed-precondition", pesan: "Pendaftaran sudah ditutup.", ket: "sebelum absen dibuka" });
  await presensi(admin, "bukaSeminar", P);

  assert.deepEqual(await daftar(a, P), { status: "diterima" });
  const da = await baca.pendaftar(P, a.uid);
  assert.equal(da.status, "diterima");
  assert.equal((await baca.program(P)).jumlahPendaftar, 2);
  // Daftar di tempat lalu absen dengan kode (ujung ke ujung).
  assert.equal((await absen(a, P, { kode: (await kodeDariRahasia(P)).kode })).status, "berhasil");

  harusGalat(await galatDari(daftar(b, P)), { code: "resource-exhausted", pesan: "Kuota pendaftaran sudah penuh.", ket: "kuota penuh" });
  assert.equal(await baca.pendaftar(P, b.uid), undefined);
  // Kirim ulang (pendaftar sudah ada) tetap mengikuti periode biasa.
  harusGalat(await galatDari(daftar(a, P)), { code: "failed-precondition", pesan: "Pendaftaran sudah ditutup.", ket: "kirim ulang" });
  harusGalat(await galatDari(daftar(lama, P)), { code: "failed-precondition", pesan: "Pendaftaran sudah ditutup.", ket: "kirim ulang pendaftar lama" });
  assert.equal((await baca.pendaftar(P, a.uid)).data.alamat, da.data.alamat);

  await presensi(admin, "tutupSeminar", P);
  await tulis([[`program/${P}`, { ...(await baca.program(P)), kuota: 10 }]]);
  harusGalat(await galatDari(daftar(c, P)), { code: "failed-precondition", pesan: "Pendaftaran sudah ditutup.", ket: "setelah tutup" });
  assert.equal(await baca.pendaftar(P, c.uid), undefined);

  // Periode belum dibuka: absen terbuka juga membuka pendaftaran di tempat.
  const PB = "sa-tempat-belum";
  await semai(PB, { terbuka: false, program: { buka: ts(n + HARI), tutup: ts(n + 2 * HARI) } });
  harusGalat(await galatDari(daftar(c, PB)), { code: "failed-precondition", pesan: "Pendaftaran belum dibuka." });
  await presensi(admin, "bukaSeminar", PB);
  assert.deepEqual(await daftar(c, PB), { status: "diterima" });
});

test("daftar di tempat dengan seleksi manual: tetap menunggu, absen belumDiterima; admin menerima lalu menandai hadir", async () => {
  const P = "sa-tempat-manual";
  const n = Date.now();
  const a = await alur.akun("sem-tempat-manual");
  await semai(P, { program: { seleksi: "manual", buka: ts(n - 3 * HARI), tutup: ts(n - HARI) } });
  assert.deepEqual(await daftar(a, P), { status: "menunggu" });
  await harusAlasan(absen(a, P, { token: kode().token }), "belumDiterima");
  harusGalat(await galatDari(presensi(admin, "hadirSeminar", P, { uid: a.uid })), { code: "failed-precondition", pesan: "Terima pendaftar ini dulu sebelum menandai hadir." });
  const putus = await admin.panggil("kelolaPendaftar", { aksi: "putuskan", programId: P, keputusan: [{ uid: a.uid, status: "diterima" }] });
  assert.deepEqual(putus.hasil, [{ uid: a.uid, ok: true }]);
  assert.deepEqual(await presensi(admin, "hadirSeminar", P, { uid: a.uid }), { status: "berhasil" });
  assert.equal((await baca.pendaftar(P, a.uid)).hadir.cara, "manual");
});

test("batal setelah hadir ditolak; setelah hadir dihapus, batal boleh lagi", async () => {
  const P = "sa-batal";
  const a = await alur.akun("sem-batal");
  await semai(P);
  assert.deepEqual(await daftar(a, P), { status: "diterima" });
  await absen(a, P, { token: kode().token });
  harusGalat(await galatDari(a.panggil("batalDaftarProgram", { programId: P })), { code: "failed-precondition", pesan: A.GALAT_BATAL_SUDAH_HADIR });
  assert.equal(A.GALAT_BATAL_SUDAH_HADIR, "Kamu sudah tercatat hadir di seminar ini. Pendaftaran tidak bisa dibatalkan.");
  assert.notEqual(await baca.pendaftar(P, a.uid), undefined, "pendaftar tetap");
  assert.equal((await baca.program(P)).jumlahPendaftar, 1);
  await presensi(admin, "hapusHadirSeminar", P, { uid: a.uid });
  assert.deepEqual(await a.panggil("batalDaftarProgram", { programId: P }), { dibatalkan: true });
  assert.equal(await baca.pendaftar(P, a.uid), undefined);
});

test("batal dan keluar menunggu absen ditutup bila sudah ada kode salah (A-219); tanpa kode salah tetap boleh; hitungan tidak hilang", async () => {
  const P = "sa-batal-tebakan";
  const [a, b, tenang] = [await alur.akun("sem-tebak-batal"), await alur.akun("sem-tebak-keluar"), await alur.akun("sem-tanpa-tebakan")];
  await semai(P);
  for (const akun of [a, b, tenang]) assert.deepEqual(await daftar(akun, P), { status: "diterima" });
  const batalkan = (akun) => akun.panggil("batalDaftarProgram", { programId: P });
  const keluar = (akun) => akun.panggil("keluarProgram", { programId: P });

  // Satu kode salah sudah cukup, juga sebelum terkunci.
  await harusAlasan(absen(b, P, { kode: kodeSalah() }), "kodeTidakValid");
  for (let i = 0; i < 5; i++) await harusAlasan(absen(a, P, { kode: kodeSalah() }), "kodeTidakValid", `ke-${i + 1}`);
  assert.equal((await galatDari(absen(a, P, { kode: kodeSalah() })))?.details?.alasan, "terkunci", "prasyarat: terkunci");
  const sebelum = await baca.pendaftar(P, a.uid);

  for (const akun of [a, b]) {
    harusGalat(await galatDari(batalkan(akun)), { code: "failed-precondition", pesan: "Absen sedang dibuka. Batalkan pendaftaran setelah absen ditutup.", ket: "batal" });
    harusGalat(await galatDari(keluar(akun)), { code: "failed-precondition", pesan: "Absen sedang dibuka. Hapus pendaftaran ini setelah absen ditutup.", ket: "keluar" });
  }
  assert.deepEqual(await baca.pendaftar(P, a.uid), sebelum, "pendaftar dan hitungan kode salah tetap");
  assert.equal((await baca.program(P)).jumlahPendaftar, 3, "penghitung tidak berubah");

  // Orang tanpa kode salah tidak terpengaruh.
  assert.deepEqual(await batalkan(tenang), { dibatalkan: true });
  assert.deepEqual(await daftar(tenang, P), { status: "diterima" });
  assert.deepEqual(await keluar(tenang), { keluar: true });
  assert.equal(await baca.pendaftar(P, tenang.uid), undefined);

  // Kode baru dari panitia (rotasi) memulai hitungan baru, jadi hitungan pembukaan lama tidak menahan siapa pun.
  await tulis([[`program/${P}`, { ...(await baca.program(P)), bukaKe: 2 }]]);
  assert.deepEqual(await keluar(b), { keluar: true }, "hitungan dari pembukaan lama");
  await tulis([[`program/${P}`, { ...(await baca.program(P)), bukaKe: 1 }]]);

  await presensi(admin, "tutupSeminar", P);
  assert.deepEqual(await batalkan(a), { dibatalkan: true });
  assert.equal(await baca.pendaftar(P, a.uid), undefined);
  assert.equal((await baca.program(P)).jumlahPendaftar, 0);
});

test("keluarProgram setelah absen seminar ditutup boleh walau ada kode salah; hapusAkunSaya tidak menunggu absen ditutup (A-219)", async () => {
  const P = "sa-keluar-tebakan";
  const [a, pergi] = [await alur.akun("sem-keluar-tutup"), await alur.akun("sem-hapus-akun-tebak")];
  const coba = { bukaKe: 1, gagalBeruntun: 5, totalTebakan: 5, jumlahKunci: 1, sampai: ts(Date.now() + 5 * MENIT), terakhir: ts(Date.now()) };
  await semai(P, { pendaftar: [{ uid: a.uid, coba }, { uid: pergi.uid, coba }] });
  assert.deepEqual(await pergi.panggil("hapusAkunSaya", {}), { dihapus: true });
  assert.equal(await baca.pendaftar(P, pergi.uid), undefined);

  assert.equal((await galatDari(a.panggil("keluarProgram", { programId: P })))?.code, "failed-precondition", "selama absen dibuka");
  await presensi(admin, "tutupSeminar", P);
  assert.deepEqual(await a.panggil("keluarProgram", { programId: P }), { keluar: true });
  assert.equal(await baca.pendaftar(P, a.uid), undefined);
  assert.equal((await baca.program(P)).jumlahPendaftar, 0);
});

test("putuskan: hadir tetap saat pendaftar keluar dari diterima, dan admin mendapat peringatan yang sama dengan bimbel", async () => {
  const P = "sa-putuskan";
  const [p1, p2] = [await akunKe(1), await akunKe(2)];
  const hadir = { waktu: ts(Date.now() - MENIT), cara: "qr", olehUid: null };
  await semai(P, { pendaftar: [{ uid: p1.uid, hadir }, { uid: p2.uid }] });
  const putuskan = (keputusan) => admin.panggil("kelolaPendaftar", { aksi: "putuskan", programId: P, keputusan });

  const r = await putuskan([
    { uid: p1.uid, status: "menunggu" },
    { uid: p2.uid, status: "menunggu" },
  ]);
  keluaranSah("kelolaPendaftar", r, "putuskan");
  assert.deepEqual(r.hasil, [
    { uid: p1.uid, ok: true, peringatan: "Orang ini punya absen." },
    { uid: p2.uid, ok: true },
  ]);
  const d1 = await baca.pendaftar(P, p1.uid);
  assert.equal(d1.status, "menunggu");
  assert.deepEqual(d1.hadir, hadir, "hadir tetap");
  assert.deepEqual((await putuskan([{ uid: p1.uid, status: "ditolak" }])).hasil, [{ uid: p1.uid, ok: true, peringatan: "Orang ini punya absen." }]);
  assert.deepEqual((await baca.pendaftar(P, p1.uid)).hadir, hadir);
  assert.deepEqual((await putuskan([{ uid: p1.uid, status: "diterima" }])).hasil, [{ uid: p1.uid, ok: true }], "kembali diterima: tanpa peringatan");
  assert.deepEqual((await baca.pendaftar(P, p1.uid)).hadir, hadir);
});

// ---------------------------------------------------------------------------------------------
// simpan dan penghapusan
// ---------------------------------------------------------------------------------------------

test("simpan setelah bukaSeminar tidak basi (PESAN_BASI) dan cermin absen tetap; cermin tidak bisa dikirim lewat simpan", async () => {
  const P = "sa-simpan";
  await semai(P, { terbuka: false });
  const diperbaruiMs = ms((await baca.program(P)).diperbarui);
  const b = await presensi(admin, "bukaSeminar", P);
  const r = await admin.panggil("kelolaProgram", { aksi: "simpan", programId: P, jenis: "seminar", diperbaruiMs, perubahan: { tempat: "Aula Baru" } });
  keluaranSah("kelolaProgram", r, "simpan");
  const p = await baca.program(P);
  assert.equal(p.tempat, "Aula Baru");
  assert.deepEqual([p.absenDibuka, ms(p.absenSampai), p.bukaKe], [true, b.absenSampaiMs, 1], "cermin tetap");
  assert.equal((await baca.rahasia(P)).bukaKe, 1);
  for (const perubahan of [{ absenDibuka: false }, { absenSampai: 1 }, { bukaKe: 5 }]) {
    const g = await galatDari(admin.panggil("kelolaProgram", { aksi: "simpan", programId: P, perubahan }));
    assert.equal(g?.code, "invalid-argument", JSON.stringify(perubahan));
  }
  assert.equal((await baca.program(P)).absenDibuka, true);
});

/** Ubah status program seminar seperti tombol di langkah Lanjutan. */
const simpanStatus = (P, status) =>
  admin.panggil("kelolaProgram", { aksi: "simpan", programId: P, jenis: "seminar", konfirmasi: "Seminar Absen Uji", perubahan: { status } });

test("menandai seminar selesai menutup absen yang masih terbuka: rahasia dan cermin tertutup saat itu juga, hadir tetap (A-210)", async () => {
  const P = "sa-selesai-tutup";
  const [p1, p2] = [await akunKe(1), await akunKe(2)];
  await semai(P, { terbuka: false, pendaftar: [{ uid: p1.uid }, { uid: p2.uid }] });
  const b = await presensi(admin, "bukaSeminar", P);
  assert.equal((await absen(p1, P, { token: (await kodeDariRahasia(P)).token })).status, "berhasil");
  const hadir = (await baca.pendaftar(P, p1.uid)).hadir;
  const { kunci } = await baca.rahasia(P);

  const sebelum = Date.now();
  keluaranSah("kelolaProgram", await simpanStatus(P, "selesai"), "simpan");
  const sesudah = Date.now();
  const p = await baca.program(P);
  const rahasia = await baca.rahasia(P);
  dokumenSah("program", p, P);
  dokumenSah("rahasiaSeminar", rahasia, S.DOKUMEN_KUNCI);
  assert.deepEqual([p.status, p.absenDibuka, p.bukaKe], ["selesai", false, b.bukaKe]);
  assert.deepEqual([rahasia.dibuka, rahasia.bukaKe, rahasia.kunci], [false, b.bukaKe, kunci]);
  assert.ok(ms(p.absenSampai) >= sebelum && ms(p.absenSampai) <= sesudah, "ditutup saat itu, bukan jam tutup yang lama");
  assert.equal(ms(rahasia.absenSampai), ms(p.absenSampai));

  await harusAlasan(kodeAbsen(admin, P), "programTidakAktif", "kodeAbsen sesudah selesai");
  await harusAlasan(absen(p2, P, { token: (await kodeDariRahasia(P)).token }), "programTidakAktif", "absen sesudah selesai");
  assert.equal((await baca.pendaftar(P, p2.uid)).hadir, undefined);
  assert.deepEqual((await baca.pendaftar(P, p1.uid)).hadir, hadir);
  // Daftar hadir masih bisa diperbaiki admin.
  assert.equal((await presensi(admin, "hadirSeminar", P, { uid: p2.uid })).status, "berhasil");
});

test("seminar kembali ke draf: ditolak selama ada pendaftar dan absennya tidak tersentuh; sesudah pendaftar terakhir dihapus boleh dan absennya tertutup (A-210)", async () => {
  const P = "sa-draf-tutup";
  const p1 = await akunKe(1);
  await semai(P, { terbuka: false, pendaftar: [{ uid: p1.uid }] });
  await presensi(admin, "bukaSeminar", P);
  const [program, rahasia] = [await baca.program(P), await baca.rahasia(P)];
  harusGalat(await galatDari(simpanStatus(P, "draf")), { code: "failed-precondition", pesan: "Program yang sudah punya pendaftar tidak bisa dikembalikan ke draf." });
  assert.deepEqual([await baca.program(P), await baca.rahasia(P)], [program, rahasia]);

  assert.deepEqual(await admin.panggil("kelolaPendaftar", { aksi: "hapus", programId: P, uid: p1.uid }), { dihapus: true });
  await simpanStatus(P, "draf");
  const p = await baca.program(P);
  assert.deepEqual([p.status, p.absenDibuka, (await baca.rahasia(P)).dibuka], ["draf", false, false]);

  // Diterbitkan lagi: absen tetap tertutup sampai admin membukanya.
  await simpanStatus(P, "terbit");
  await harusAlasan(kodeAbsen(admin, P), "absenTutup", "terbit lagi");
});

test("menandai seminar selesai: absen yang belum pernah dibuka tidak menulis rahasia atau cermin; jam tutup yang sudah lewat tidak dimajukan (A-210)", async () => {
  await semai("sa-selesai-belum", { terbuka: false });
  await simpanStatus("sa-selesai-belum", "selesai");
  const p = await baca.program("sa-selesai-belum");
  assert.deepEqual([p.status, "absenDibuka" in p, "absenSampai" in p, "bukaKe" in p], ["selesai", false, false, false]);
  assert.equal(await baca.rahasia("sa-selesai-belum"), undefined);

  const lewat = Date.now() - 2 * HARI;
  await semai("sa-selesai-lewat", { program: cerminTerbuka(1, lewat), rahasia: { absenSampai: ts(lewat) } });
  await simpanStatus("sa-selesai-lewat", "selesai");
  const [q, rahasia] = [await baca.program("sa-selesai-lewat"), await baca.rahasia("sa-selesai-lewat")];
  assert.deepEqual([q.absenDibuka, ms(q.absenSampai), rahasia.dibuka, ms(rahasia.absenSampai)], [false, lewat, false, lewat]);
});

test("hapusProgram menghapus rahasia seminar bersama pendaftar dan hadir (hapusPohon rekursif)", async () => {
  const P = "sa-hapus-program";
  const p1 = await akunKe(1);
  await semai(P, { terbuka: false, program: { uji: true }, pendaftar: [{ uid: p1.uid }] });
  await presensi(admin, "bukaSeminar", P);
  await presensi(admin, "hadirSeminar", P, { uid: p1.uid });
  assert.notEqual(await baca.rahasia(P), undefined);
  const r = await admin.panggil("hapusProgram", { programId: P, konfirmasi: "Seminar Absen Uji" });
  assert.equal(r.dihapus, true);
  assert.equal(await baca.program(P), undefined);
  assert.equal(await baca.rahasia(P), undefined, "rahasia ikut terhapus");
  assert.equal(await baca.pendaftar(P, p1.uid), undefined);
  assert.deepEqual(await dbAdmin.doc(`program/${P}`).listCollections(), []);
});

test("hapusPendaftarProgram seminar menghapus pendaftar beserta hadir dan coba; sesudahnya absen seminar ditolak", async () => {
  const P = "sa-hapus-pendaftar";
  const n = Date.now();
  const [p1, p2] = [await akunKe(1), await akunKe(2)];
  const coba = { bukaKe: 1, gagalBeruntun: 2, totalTebakan: 2, jumlahKunci: 0, sampai: null, terakhir: ts(n) };
  await semai(P, {
    program: { buka: ts(n - 3 * HARI), tutup: ts(n - HARI) },
    pendaftar: [{ uid: p1.uid, hadir: { waktu: ts(n), cara: "manual", olehUid: admin.uid } }, { uid: p2.uid, coba }],
  });
  assert.deepEqual(await admin.panggil("hapusPendaftarProgram", { programId: P }), { dihapus: 2 });
  assert.equal(await baca.pendaftar(P, p1.uid), undefined);
  assert.equal(await baca.pendaftar(P, p2.uid), undefined);
  const p = await baca.program(P);
  assert.ok(p.dataDihapus);
  assert.equal(p.jumlahPendaftar, 0);
  harusGalat(await galatDari(presensi(admin, "bukaSeminar", P, { rotasi: true })), { code: "failed-precondition", pesan: SM.PESAN_DATA_SEMINAR_DIHAPUS });
  await harusAlasan(absen(p1, P, { token: kode().token }), "programTidakAktif", "data dihapus");
});

test("hapusAkunSaya menghapus pendaftar seminar beserta hadir dan coba", async () => {
  const P = "sa-hapus-akun";
  const pergi = await alur.akun("sem-pergi");
  const n = Date.now();
  await semai(P, {
    pendaftar: [{ uid: pergi.uid, hadir: { waktu: ts(n), cara: "qr", olehUid: null }, coba: { bukaKe: 1, gagalBeruntun: 1, totalTebakan: 1, jumlahKunci: 0, sampai: null, terakhir: ts(n) } }],
  });
  assert.deepEqual(await pergi.panggil("hapusAkunSaya", {}), { dihapus: true });
  assert.equal(await baca.pendaftar(P, pergi.uid), undefined);
});
