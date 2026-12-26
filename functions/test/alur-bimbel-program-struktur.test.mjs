// Tes alur struktur program bimbel di emulator: kelolaProgram.buatPertemuan, aturJadwal, dan kesiapan
// (kontrak bagian 3, 4.5, 4.6, 8.3, A-28, A-32, A-63, A-64). Jalankan lewat pembungkus emulator (lihat tugas BE-S).
import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { after, before, describe, test } from "node:test";
import { deleteDoc, doc, setDoc, Timestamp } from "firebase/firestore";
import { PROYEK, fixtureSah, galatDari, siapkanAlur } from "./bantu-alur-bimbel.mjs";
import { buatKlien, tutupKlien } from "./bantu.mjs";
import { sinkronkanPertemuan } from "../lib/bimbel/program/sinkron.js";
import { awalHariWibMs, geserTanggal, periksaBentukDokumen, periksaKeluaran } from "../lib/bimbel/skema.js";
import { periksaStruktur } from "../lib/bimbel/struktur.js";

// Fungsi baru diakses lewat namespace supaya fungsi yang belum ada hanya menggagalkan tesnya sendiri.
const BuatPertemuan = await import("../lib/bimbel/program/buatPertemuan.js");

// lib/ berformat CommonJS: ambil Admin SDK lewat require supaya kelasnya sama dengan yang dipakai lib.
const requireCjs = createRequire(import.meta.url);
const { initializeApp: mulaiAdmin, deleteApp: hapusAdmin } = requireCjs("firebase-admin/app");
const { getFirestore: firestoreAdmin } = requireCjs("firebase-admin/firestore");

const MENIT = 60_000;
const JAM = 3_600_000;
const PROGRAM_LENGKAP = "bimbel lengkap 7 mapel 2 kelas 3 fase";
const MAPEL = ["pu", "ppu", "pbm", "pk", "lbi", "lbe", "pm"];

let alur;
let admin;
let adminLain;
let biasa;
let belumVerifikasi;
let tamu;
let appAdmin;
let dbAdmin;
const aplikasiTamu = [];

before(async () => {
  appAdmin = mulaiAdmin({ projectId: PROYEK }, "uji-struktur");
  dbAdmin = firestoreAdmin(appAdmin);
  alur = await siapkanAlur();
  admin = await alur.akun("struktur-admin", { admin: true });
  adminLain = await alur.akun("struktur-admin-lain", { admin: true });
  biasa = await alur.akun("struktur-biasa");
  belumVerifikasi = await alur.akun("struktur-belum", { terverifikasi: false });
  tamu = buatKlien(PROYEK, "struktur-tamu", aplikasiTamu);
});

after(async () => {
  await tutupKlien(aplikasiTamu);
  await alur?.bersihkan();
  if (appAdmin) await hapusAdmin(appAdmin);
});

// ----------------------------------------------------------------------------- pembantu

/** Seperti `galatDari`, tetapi tanpa akhiran status HTTP (` [400]`) yang ditambahkan jalur callable emulator pada pesan. */
async function galat(janji) {
  const g = await galatDari(janji);
  return g === null ? null : { ...g, message: g.message.replace(/ \[\d{3}\]$/, "") };
}

const aksi = (akun, nama, data) => akun.panggil("kelolaProgram", { aksi: nama, ...data });
const sah = (nama, hasil) => assert.deepEqual(periksaKeluaran("kelolaProgram", hasil, nama), [], `keluaran ${nama} tidak lolos skema`);

let urut = 0;
const idBaru = (awalan) => `${awalan}-${++urut}`;

/** Isi dokumen program contoh (bimbel lengkap 2 kelas x 7 mapel x 3 fase, status terbit) lalu terapkan `ubah`. */
function dasarProgram(ubah = {}, nama = PROGRAM_LENGKAP) {
  // dibuat dan diperbarui di masa lalu (jam server nyata) supaya kenaikan `diperbarui` bisa diuji
  const lampau = Timestamp.fromMillis(Date.now() - 24 * JAM);
  const data = { ...fixtureSah("program", nama).data, dibuat: lampau, diperbarui: lampau, ...ubah };
  for (const k of Object.keys(data)) if (data[k] === undefined) delete data[k];
  return data;
}

/** Tulis (ganti seluruhnya) dokumen program lewat seed. Program contoh berstatus `draf` dan belum punya pertemuan. */
async function semaiProgram(id, ubah = {}, nama = PROGRAM_LENGKAP) {
  const data = dasarProgram({ status: "draf", pertemuanDibuat: false, ...ubah }, nama);
  await alur.seed((db) => setDoc(doc(db, `program/${id}`), data));
  return id;
}

/** Semai program lalu jalankan buatPertemuan sebagai admin. */
async function programSiap(awalan, ubah = {}) {
  const id = await semaiProgram(idBaru(awalan), ubah);
  await aksi(admin, "buatPertemuan", { programId: id });
  return id;
}

const tulis = (jalur, data, gabung = true) => alur.seed((db) => setDoc(doc(db, jalur), data, { merge: gabung }));
const hapus = (jalur) => alur.seed((db) => deleteDoc(doc(db, jalur)));
const bacaDok = (id, anak) => alur.bacaKoleksi(`program/${id}/${anak}`);
const idUrut = (daftar) => daftar.map((d) => d.id).sort();
const tanpaId = ({ id: _id, ...data }) => data;

/** Peta id ke milidetik `diperbarui`, untuk memastikan dokumen tidak ditulis ulang. */
const petaDiperbarui = (daftar) => Object.fromEntries(daftar.map((d) => [d.id, d.diperbarui.toMillis()]));

/** Milidetik jam dinding WIB pada tanggal `YYYY-MM-DD`. */
const wib = (tanggal, jam, menit = 0) => awalHariWibMs(tanggal) + jam * JAM + menit * MENIT;

const idSlotRencana = (kelas, mapel = MAPEL) => kelas.flatMap((k) => mapel.map((m) => `${k}_${m}`));
const idPertemuanRencana = (kelas, mapel, fase) => kelas.flatMap((k) => mapel.flatMap((m) => fase.map((f) => `${k}_${m}_${f}`)));

const item = (id, mulaiMs, selesaiMs, judul) => (judul === undefined ? { id, mulaiMs, selesaiMs } : { id, mulaiMs, selesaiMs, judul });

const kode = (daftar) => daftar.map((b) => b.kode);

const FASE_5 = [
  { no: 1, nama: "Fase 1", mulai: "2027-03-01", selesai: "2027-03-07" },
  { no: 2, nama: "Fase 2", mulai: "2027-03-08", selesai: "2027-03-14" },
  { no: 3, nama: "Fase 3", mulai: "2027-03-15", selesai: "2027-03-21" },
  { no: 4, nama: "Fase 4", mulai: "2027-03-22", selesai: "2027-03-28" },
  { no: 5, nama: "Fase 5", mulai: "2027-03-29", selesai: "2027-04-04" },
];

// ----------------------------------------------------------------------------- (a) gerbang tiap aksi

const AKSI_DIUJI = {
  buatPertemuan: (programId) => ({ programId }),
  aturJadwal: (programId) => ({ programId, pertemuan: [item("A_pu_1", wib("2027-03-01", 8), wib("2027-03-01", 10))] }),
  kesiapan: (programId) => ({ programId }),
};

const MUTASI_TIDAK_SAH = [
  ["programId hilang", (d) => void delete d.programId],
  ["programId bukan teks", (d) => void (d.programId = 123)],
  ["programId berbahaya", (d) => void (d.programId = "../x")],
  ["programId memuat garis miring", (d) => void (d.programId = "a/b")],
  ["programId kosong", (d) => void (d.programId = "")],
  ["kunci tidak dikenal", (d) => void (d.ekstra = 1)],
  ["jam dari klien diabaikan sebagai kunci tak dikenal", (d) => void (d.sekarang = 1)],
];

for (const [nama, bentuk] of Object.entries(AKSI_DIUJI)) {
  describe(`gerbang ${nama}`, () => {
    let id;
    before(async () => {
      id = await programSiap(`gerbang-${nama}`);
    });

    test("akun biasa (bukan admin) ditolak permission-denied dan tidak ada yang berubah", async () => {
      const sebelum = await bacaDok(id, "pertemuan");
      const g = await galat(aksi(biasa, nama, bentuk(id)));
      assert.equal(g?.code, "permission-denied");
      assert.equal(g.message, "Hanya admin yang boleh melakukan ini.");
      assert.deepEqual(await bacaDok(id, "pertemuan"), sebelum);
    });

    test("akun sandi belum verifikasi ditolak", async () => {
      const g = await galat(aksi(belumVerifikasi, nama, bentuk(id)));
      assert.equal(g?.code, "failed-precondition");
      assert.equal(g.message, "Verifikasi email kamu terlebih dahulu.");
    });

    test("tamu yang belum masuk ditolak unauthenticated", async () => {
      const g = await galat(aksi(tamu, nama, bentuk(id)));
      assert.equal(g?.code, "unauthenticated");
    });

    test("non-admin dengan masukan tidak sah tetap permission-denied (peran diperiksa lebih dulu)", async () => {
      const g = await galat(aksi(biasa, nama, { programId: "../x" }));
      assert.equal(g?.code, "permission-denied");
    });

    for (const [judul, ubah] of MUTASI_TIDAK_SAH) {
      test(`admin dengan masukan tidak sah (${judul}) ditolak invalid-argument`, async () => {
        const data = bentuk(id);
        ubah(data);
        const g = await galat(aksi(admin, nama, data));
        assert.equal(g?.code, "invalid-argument", JSON.stringify(g));
      });
    }

    test("admin dengan masukan sah diterima", async () => {
      const hasil = await aksi(admin, nama, bentuk(id));
      sah(nama, hasil);
    });
  });
}

// ----------------------------------------------------------------------------- (b) buatPertemuan

describe("buatPertemuan: sinkronisasi slot dan pertemuan", () => {
  test("7 mapel x 2 kelas x 3 fase membuat 14 slot dan 42 pertemuan, program ditandai", async () => {
    const id = await semaiProgram(idBaru("bp-baru"));
    const sebelum = await alur.baca(`program/${id}`);
    const r = await aksi(admin, "buatPertemuan", { programId: id });
    assert.deepEqual(r, { dibuat: 42, ada: 0, dihapus: 0, peringatan: [] });
    sah("buatPertemuan", r);

    const slot = await bacaDok(id, "slot");
    assert.deepEqual(idUrut(slot), idSlotRencana(["A", "B"]).sort());
    for (const s of slot) {
      assert.deepEqual(periksaBentukDokumen("slot", tanpaId(s), s.id), [], s.id);
      assert.deepEqual([s.tentor, s.tentorUid, s.fasilitator, s.fasilitatorUid], [[], [], [], []], s.id);
    }

    const pertemuan = await bacaDok(id, "pertemuan");
    assert.deepEqual(idUrut(pertemuan), idPertemuanRencana(["A", "B"], MAPEL, [1, 2, 3]).sort());
    for (const p of pertemuan) {
      assert.deepEqual(periksaBentukDokumen("pertemuan", tanpaId(p), p.id), [], p.id);
      assert.equal(p.mulai, null, p.id);
      assert.equal(p.selesai, null, p.id);
      assert.equal(p.linkRekaman, "", p.id);
      assert.equal(p.catatan, "", p.id);
      assert.equal(p.absenDibuka, false, p.id);
      assert.equal(p.absenSampai, null, p.id);
      assert.equal(p.bukaKe, 0, p.id);
      assert.equal(p.diperbaruiOleh, null, p.id);
    }
    const contoh = Object.fromEntries(pertemuan.map((p) => [p.id, p]));
    assert.equal(contoh.A_pu_1.judul, "PU Fase 1 Kelas A");
    assert.equal(contoh.B_pm_3.judul, "PM Fase 3 Kelas B");
    assert.equal(contoh.A_lbe_2.judul, "LBE Fase 2 Kelas A");
    assert.equal(contoh.A_pu_1.kelas, "A");
    assert.equal(contoh.B_pm_3.fase, 3);

    const sesudah = await alur.baca(`program/${id}`);
    assert.equal(sesudah.pertemuanDibuat, true);
    assert.equal(sesudah.diperbaruiOleh, admin.uid);
    assert.ok(sesudah.diperbarui.toMillis() > sebelum.diperbarui.toMillis(), "diperbarui naik saat penanda berubah");
    const { pertemuanDibuat: _a, diperbarui: _b, diperbaruiOleh: _c, ...lainSebelum } = sebelum;
    const { pertemuanDibuat: _d, diperbarui: _e, diperbaruiOleh: _f, ...lainSesudah } = sesudah;
    assert.deepEqual(lainSesudah, lainSebelum, "kolom program lain tidak tersentuh");
  });

  test("dipanggil ulang idempoten: dibuat 0, ada 42, tidak ada dokumen yang ditulis ulang", async () => {
    const id = await semaiProgram(idBaru("bp-ulang"));
    await aksi(admin, "buatPertemuan", { programId: id });
    // isi pertemuan dan slot dengan data nyata: tidak boleh tertimpa
    await tulis(`program/${id}/pertemuan/A_pu_1`, { judul: "Judul admin", catatan: "Catatan tentor", mulai: Timestamp.fromMillis(wib("2027-03-01", 8)), selesai: Timestamp.fromMillis(wib("2027-03-01", 10)) });
    await tulis(`program/${id}/slot/A_pu`, { tentor: [{ uid: "uid-tentor-1", nama: "Budi Contoh" }], tentorUid: ["uid-tentor-1"] });
    const [pertemuanSebelum, slotSebelum, programSebelum] = await Promise.all([bacaDok(id, "pertemuan"), bacaDok(id, "slot"), alur.baca(`program/${id}`)]);

    for (let i = 0; i < 2; i++) {
      const r = await aksi(admin, "buatPertemuan", { programId: id });
      assert.deepEqual(r, { dibuat: 0, ada: 42, dihapus: 0, peringatan: [] });
      sah("buatPertemuan", r);
    }
    assert.deepEqual(await bacaDok(id, "pertemuan"), pertemuanSebelum);
    assert.deepEqual(await bacaDok(id, "slot"), slotSebelum);
    assert.deepEqual(await alur.baca(`program/${id}`), programSebelum, "program yang sudah ditandai tidak disentuh (token diperbarui tetap)");
  });

  test("tambah kelas C dan fase 4 lewat program lalu buatPertemuan: dokumen baru bertambah, yang lama utuh", async () => {
    const id = await programSiap("bp-tambah");
    const sebelum = petaDiperbarui(await bacaDok(id, "pertemuan"));
    const fase4 = { no: 4, nama: "Fase 4", mulai: "2027-04-12", selesai: "2027-04-18" };
    const dasar = dasarProgram();
    await semaiProgram(id, { kelas: ["A", "B", "C"], fase: [...dasar.fase, fase4], pertemuanDibuat: true });

    const r = await aksi(admin, "buatPertemuan", { programId: id });
    assert.deepEqual(r, { dibuat: 84 - 42, ada: 42, dihapus: 0, peringatan: [] });
    assert.deepEqual(idUrut(await bacaDok(id, "slot")), idSlotRencana(["A", "B", "C"]).sort());
    const pertemuan = await bacaDok(id, "pertemuan");
    assert.deepEqual(idUrut(pertemuan), idPertemuanRencana(["A", "B", "C"], MAPEL, [1, 2, 3, 4]).sort());
    const sesudah = petaDiperbarui(pertemuan);
    for (const [pid, waktu] of Object.entries(sebelum)) assert.equal(sesudah[pid], waktu, `${pid} tidak boleh ditulis ulang`);
    assert.equal(pertemuan.find((p) => p.id === "C_pm_4").judul, "PM Fase 4 Kelas C");

    // ulang: stabil
    assert.deepEqual(await aksi(admin, "buatPertemuan", { programId: id }), { dibuat: 0, ada: 84, dihapus: 0, peringatan: [] });
  });

  test("kelas, mapel, dan fase kosong yang dibuang menghapus dokumennya (pertemuan dan slot)", async () => {
    const id = await programSiap("bp-hapus");
    const dasar = dasarProgram();
    await semaiProgram(id, { kelas: ["A"], pertemuanDibuat: true });
    assert.deepEqual(await aksi(admin, "buatPertemuan", { programId: id }), { dibuat: 0, ada: 21, dihapus: 21, peringatan: [] });
    assert.deepEqual(idUrut(await bacaDok(id, "slot")), idSlotRencana(["A"]).sort());
    assert.deepEqual(idUrut(await bacaDok(id, "pertemuan")), idPertemuanRencana(["A"], MAPEL, [1, 2, 3]).sort());

    // buang mapel pm dan fase 3 sekaligus
    await semaiProgram(id, { kelas: ["A"], mapel: dasar.mapel.slice(0, 6), fase: dasar.fase.slice(0, 2), pertemuanDibuat: true });
    assert.deepEqual(await aksi(admin, "buatPertemuan", { programId: id }), { dibuat: 0, ada: 12, dihapus: 9, peringatan: [] });
    assert.deepEqual(idUrut(await bacaDok(id, "slot")), idSlotRencana(["A"], MAPEL.slice(0, 6)).sort());
    assert.deepEqual(idUrut(await bacaDok(id, "pertemuan")), idPertemuanRencana(["A"], MAPEL.slice(0, 6), [1, 2]).sort());
  });

  test("kelas yang pertemuannya punya meet, materi, absen, abstrak, rekaman, catatan, absen dibuka, bukaKe, atau jadwal ditahan dengan peringatan", async () => {
    const id = await programSiap("bp-tahan");
    const p = (anak) => `program/${id}/${anak}`;
    const sekarang = Timestamp.now();
    await tulis(p("meet/B_pu_1"), { tautan: "https://meet.google.com/abc-defg-hij", diperbarui: sekarang, diperbaruiOleh: "uid-fasil-1" });
    await tulis(p("materi/B_ppu_1_1"), { pertemuanId: "B_ppu_1", jenis: "tautan", judul: "Materi", url: "https://contoh.id/a", penulisUid: "uid-tentor-1", dibuat: sekarang, diperbarui: sekarang });
    await tulis(p("absen/B_pbm_1_uid-peserta-2"), {
      uid: "uid-peserta-2",
      programId: id,
      pertemuanId: "B_pbm_1",
      mapel: "pbm",
      fase: 1,
      kelasAsal: "B",
      kelasPertemuan: "B",
      lintasKelas: false,
      waktu: sekarang,
      poinDasar: 10,
      poinBonus: 0,
    });
    await tulis(p("abstrak/B_pk_1_uid-peserta-2"), { uid: "uid-peserta-2", pertemuanId: "B_pk_1", teks: "Ringkasan", tautan: "", status: "diajukan", catatan: "", poin: 0, dibuat: sekarang, ditinjauOlehUid: null, ditinjauPada: null });
    await tulis(p("pertemuan/B_lbi_1"), { linkRekaman: "https://youtu.be/abc" });
    await tulis(p("pertemuan/B_lbe_1"), { catatan: "Catatan tentor" });
    await tulis(p("pertemuan/B_pu_2"), { absenDibuka: true, absenSampai: Timestamp.fromMillis(Date.now() + JAM), bukaKe: 1 });
    await tulis(p("pertemuan/B_ppu_2"), { bukaKe: 3 });
    await tulis(p("pertemuan/B_pbm_2"), { mulai: Timestamp.fromMillis(wib("2027-03-15", 8)), selesai: Timestamp.fromMillis(wib("2027-03-15", 10)) });
    const ditahan = ["B_pu_1", "B_ppu_1", "B_pbm_1", "B_pk_1", "B_lbi_1", "B_lbe_1", "B_pu_2", "B_ppu_2", "B_pbm_2"];

    await semaiProgram(id, { kelas: ["A"], pertemuanDibuat: true });
    const sebelumA = petaDiperbarui((await bacaDok(id, "pertemuan")).filter((d) => d.kelas === "A"));
    const r = await aksi(admin, "buatPertemuan", { programId: id });
    assert.deepEqual(r, { dibuat: 0, ada: 21, dihapus: 21 - ditahan.length, peringatan: ["Kelas B tidak bisa dihapus karena sudah punya data."] });
    sah("buatPertemuan", r);

    const pertemuan = await bacaDok(id, "pertemuan");
    assert.deepEqual(idUrut(pertemuan), [...idPertemuanRencana(["A"], MAPEL, [1, 2, 3]), ...ditahan].sort());
    // slot kelas B: hanya yang masih punya pertemuan tertahan; B_pm tidak punya apa-apa dan terhapus
    assert.deepEqual(idUrut(await bacaDok(id, "slot")), [...idSlotRencana(["A"]), "B_pu", "B_ppu", "B_pbm", "B_pk", "B_lbi", "B_lbe"].sort());
    // data milik pertemuan tidak tersentuh
    for (const anak of ["meet/B_pu_1", "materi/B_ppu_1_1", "absen/B_pbm_1_uid-peserta-2", "abstrak/B_pk_1_uid-peserta-2"]) {
      assert.ok(await alur.baca(p(anak)), `${anak} harus tetap ada`);
    }
    assert.equal((await alur.baca(p("pertemuan/B_lbe_1"))).catatan, "Catatan tentor");
    const sesudahA = petaDiperbarui(pertemuan.filter((d) => d.kelas === "A"));
    assert.deepEqual(sesudahA, sebelumA, "pertemuan kelas A tidak ditulis ulang");

    // ulang: hasil dan peringatan sama, tidak ada lagi yang dihapus
    assert.deepEqual(await aksi(admin, "buatPertemuan", { programId: id }), { ...r, dihapus: 0 });
    assert.deepEqual(idUrut(await bacaDok(id, "pertemuan")), idUrut(pertemuan));

    // setelah semua isi dikosongkan, sinkronisasi berikutnya menghapus sisanya
    for (const anak of ["meet/B_pu_1", "materi/B_ppu_1_1", "absen/B_pbm_1_uid-peserta-2", "abstrak/B_pk_1_uid-peserta-2"]) await hapus(p(anak));
    await tulis(p("pertemuan/B_lbi_1"), { linkRekaman: "" });
    await tulis(p("pertemuan/B_lbe_1"), { catatan: "" });
    await tulis(p("pertemuan/B_pu_2"), { absenDibuka: false, absenSampai: null, bukaKe: 0 });
    await tulis(p("pertemuan/B_ppu_2"), { bukaKe: 0 });
    await tulis(p("pertemuan/B_pbm_2"), { mulai: null, selesai: null });
    assert.deepEqual(await aksi(admin, "buatPertemuan", { programId: id }), { dibuat: 0, ada: 21, dihapus: ditahan.length, peringatan: [] });
    assert.deepEqual(idUrut(await bacaDok(id, "pertemuan")), idPertemuanRencana(["A"], MAPEL, [1, 2, 3]).sort());
    assert.deepEqual(idUrut(await bacaDok(id, "slot")), idSlotRencana(["A"]).sort());
  });

  test("mapel dan fase yang dibuang tetapi sudah punya data: peringatan menyebut mapel dan fasenya", async () => {
    const id = await programSiap("bp-tahan-mapel");
    const dasar = dasarProgram();
    await tulis(`program/${id}/pertemuan/A_pm_1`, { catatan: "Catatan pm" });
    await tulis(`program/${id}/pertemuan/B_pu_3`, { linkRekaman: "https://drive.google.com/file/d/abc" });
    await semaiProgram(id, { mapel: dasar.mapel.slice(0, 6), fase: dasar.fase.slice(0, 2), pertemuanDibuat: true });
    const r = await aksi(admin, "buatPertemuan", { programId: id });
    assert.deepEqual(r.peringatan, ["Mapel pm tidak bisa dihapus karena sudah punya data.", "Fase 3 tidak bisa dihapus karena sudah punya data."]);
    assert.equal(r.dibuat, 0);
    assert.equal(r.ada, 24);
    const pertemuan = idUrut(await bacaDok(id, "pertemuan"));
    assert.deepEqual(pertemuan, [...idPertemuanRencana(["A", "B"], MAPEL.slice(0, 6), [1, 2]), "A_pm_1", "B_pu_3"].sort());
    // slot A_pm tetap (A_pm_1 tertahan); B_pm terhapus; slot mapel lain utuh
    assert.deepEqual(idUrut(await bacaDok(id, "slot")), [...idSlotRencana(["A", "B"], MAPEL.slice(0, 6)), "A_pm"].sort());
  });

  test("slot yatim yang masih punya staf ditahan walau pertemuannya kosong dan terhapus", async () => {
    const id = await programSiap("bp-slot-staf", { kelas: ["A", "B", "C"] });
    await tulis(`program/${id}/slot/C_pu`, { tentor: [{ uid: "uid-tentor-1", nama: "Budi Contoh" }], tentorUid: ["uid-tentor-1"] });
    await semaiProgram(id, { kelas: ["A", "B"], pertemuanDibuat: true });
    const r = await aksi(admin, "buatPertemuan", { programId: id });
    assert.deepEqual(r, { dibuat: 0, ada: 42, dihapus: 21, peringatan: ["Slot C_pu tidak bisa dihapus karena masih punya tentor atau fasilitator."] });
    assert.deepEqual(idUrut(await bacaDok(id, "slot")), [...idSlotRencana(["A", "B"]), "C_pu"].sort());
    assert.deepEqual(idUrut(await bacaDok(id, "pertemuan")), idPertemuanRencana(["A", "B"], MAPEL, [1, 2, 3]).sort());
    const slot = await alur.baca(`program/${id}/slot/C_pu`);
    assert.deepEqual(slot.tentorUid, ["uid-tentor-1"], "staf tidak tersentuh");

    // staf dikeluarkan lebih dulu: sinkronisasi berikutnya membersihkan slot
    await tulis(`program/${id}/slot/C_pu`, { tentor: [], tentorUid: [] });
    assert.deepEqual(await aksi(admin, "buatPertemuan", { programId: id }), { dibuat: 0, ada: 42, dihapus: 0, peringatan: [] });
    assert.deepEqual(idUrut(await bacaDok(id, "slot")), idSlotRencana(["A", "B"]).sort());
  });

  test("struktur kosong ditolak failed-precondition dan tidak ada yang dibuat", async () => {
    const dasar = dasarProgram();
    const kasus = [
      ["kelas kosong", { kelas: [] }, "Belum ada kelas. Tambahkan minimal satu kelas."],
      ["mapel kosong", { mapel: [] }, "Belum ada mapel. Tambahkan minimal satu mapel."],
      ["fase kosong", { fase: [] }, "Belum ada fase. Tambahkan minimal satu fase."],
      ["kelas hilang", { kelas: undefined }, "Belum ada kelas. Tambahkan minimal satu kelas."],
      ["semua kosong", { kelas: [], mapel: [], fase: [] }, "Belum ada kelas. Tambahkan minimal satu kelas."],
    ];
    for (const [nama, ubah, pesan] of kasus) {
      const id = await semaiProgram(idBaru("bp-kosong"), ubah);
      const g = await galat(aksi(admin, "buatPertemuan", { programId: id }));
      assert.equal(g?.code, "failed-precondition", nama);
      assert.equal(g.message, pesan, nama);
      assert.equal((await bacaDok(id, "pertemuan")).length, 0, `${nama}: tanpa pertemuan`);
      assert.equal((await bacaDok(id, "slot")).length, 0, `${nama}: tanpa slot`);
      assert.equal((await alur.baca(`program/${id}`)).pertemuanDibuat, false, `${nama}: tidak ditandai`);
    }
    const draf = await semaiProgram(idBaru("bp-kosong"), {}, "bimbel draf kosong");
    const g = await galat(aksi(admin, "buatPertemuan", { programId: draf }));
    assert.equal(g?.code, "failed-precondition");
    assert.equal(g.message, "Belum ada kelas. Tambahkan minimal satu kelas.");
    assert.ok(dasar.kelas.length > 0);
  });

  test("struktur tersimpan yang tidak sah ditolak failed-precondition (kelas terlalu banyak, pertemuan lebih dari 100)", async () => {
    const lima = await semaiProgram(idBaru("bp-tidaksah"), { kelas: ["A", "B", "C", "D", "E"] });
    const g1 = await galat(aksi(admin, "buatPertemuan", { programId: lima }));
    assert.equal(g1?.code, "failed-precondition");
    assert.match(g1.message, /Kelas maksimal 4/);

    const dasar = dasarProgram();
    const fase4 = [...dasar.fase, { no: 4, nama: "Fase 4", mulai: "2027-04-12", selesai: "2027-04-18" }];
    const kelebihan = await semaiProgram(idBaru("bp-tidaksah"), { kelas: ["A", "B", "C", "D"], fase: fase4 });
    const g2 = await galat(aksi(admin, "buatPertemuan", { programId: kelebihan }));
    assert.equal(g2?.code, "failed-precondition");
    assert.match(g2.message, /112 pertemuan; maksimal 100/);
    assert.equal((await bacaDok(kelebihan, "pertemuan")).length, 0);
  });

  test("program seminar, selesai, dihapus, atau tidak ada ditolak", async () => {
    const seminar = await semaiProgram(idBaru("bp-jenis"), {}, "seminar lama dengan kuota besar");
    let g = await galat(aksi(admin, "buatPertemuan", { programId: seminar }));
    assert.equal(g?.code, "failed-precondition");
    assert.equal(g.message, "Fitur ini hanya untuk program bimbel.");

    const selesai = await semaiProgram(idBaru("bp-selesai"), { status: "selesai" });
    g = await galat(aksi(admin, "buatPertemuan", { programId: selesai }));
    assert.equal(g?.code, "failed-precondition");
    assert.equal(g.message, "Program yang sudah selesai tidak bisa diubah.");

    const dihapus = await semaiProgram(idBaru("bp-dihapus"), { status: "dihapus" });
    g = await galat(aksi(admin, "buatPertemuan", { programId: dihapus }));
    assert.equal(g?.code, "failed-precondition");
    assert.equal(g.message, "Program sedang dihapus.");

    for (const id of [seminar, selesai, dihapus]) {
      assert.equal((await bacaDok(id, "pertemuan")).length, 0, `${id} tanpa pertemuan`);
      assert.equal((await bacaDok(id, "slot")).length, 0, `${id} tanpa slot`);
    }

    g = await galat(aksi(admin, "buatPertemuan", { programId: "program-yang-tidak-ada" }));
    assert.equal(g?.code, "not-found");
    assert.equal(g.message, "Program tidak ditemukan.");
  });

  test("program terbit boleh disinkronkan (struktur hanya bertambah) dan hanya program itu yang tersentuh", async () => {
    const id = await semaiProgram(idBaru("bp-terbit"), { status: "terbit" });
    const lain = await semaiProgram(idBaru("bp-lain"));
    const r = await aksi(admin, "buatPertemuan", { programId: id });
    assert.equal(r.dibuat, 42);
    assert.equal((await bacaDok(lain, "pertemuan")).length, 0);
    assert.equal((await bacaDok(lain, "slot")).length, 0);
    assert.equal((await alur.baca(`program/${lain}`)).pertemuanDibuat, false);
    assert.equal((await alur.baca(`program/${id}`)).status, "terbit");
  });

  test("balapan: dua buatPertemuan serentak berakhir dengan 14 slot dan 42 pertemuan tanpa dokumen ganda", async () => {
    const id = await semaiProgram(idBaru("bp-balap"));
    const hasil = await Promise.allSettled([aksi(admin, "buatPertemuan", { programId: id }), aksi(admin, "buatPertemuan", { programId: id })]);
    const galatSah = new Set(["aborted"]);
    for (const h of hasil) {
      if (h.status === "rejected") assert.ok(galatSah.has(String(h.reason.code).replace(/^functions\//, "")), `galat tak terduga: ${h.reason}`);
    }
    const berhasil = hasil.filter((h) => h.status === "fulfilled").map((h) => h.value);
    assert.ok(berhasil.length >= 1, "paling tidak satu panggilan berhasil");
    for (const r of berhasil) {
      assert.equal(r.dibuat + r.ada, 42);
      assert.deepEqual(r.peringatan, []);
    }
    assert.equal(
      berhasil.reduce((n, r) => n + r.dibuat, 0),
      42,
      "tiap dokumen dibuat tepat satu kali",
    );
    assert.deepEqual(idUrut(await bacaDok(id, "slot")), idSlotRencana(["A", "B"]).sort());
    assert.deepEqual(idUrut(await bacaDok(id, "pertemuan")), idPertemuanRencana(["A", "B"], MAPEL, [1, 2, 3]).sort());
    assert.equal((await alur.baca(`program/${id}`)).pertemuanDibuat, true);
    // satu panggilan susulan: keadaan stabil
    assert.deepEqual(await aksi(admin, "buatPertemuan", { programId: id }), { dibuat: 0, ada: 42, dihapus: 0, peringatan: [] });
  });

  test("balapan: buatPertemuan serentak dengan penghapusan kelas kosong berakhir konsisten dengan struktur terakhir", async () => {
    const id = await programSiap("bp-balap-hapus", { kelas: ["A", "B", "C"] });
    const hapusKelasC = () => aksi(admin, "simpan", { programId: id, perubahan: { kelas: ["A", "B"] } });
    const buat = () => aksi(admin, "buatPertemuan", { programId: id });
    const hasil = await Promise.allSettled([buat(), hapusKelasC(), buat()]);
    for (const h of hasil) {
      if (h.status === "rejected") {
        assert.ok(["aborted", "failed-precondition"].includes(String(h.reason.code).replace(/^functions\//, "")), `galat tak terduga: ${h.reason}`);
      }
    }
    if (hasil[1].status === "rejected") await hapusKelasC();
    assert.deepEqual((await alur.baca(`program/${id}`)).kelas, ["A", "B"]);
    // apa pun yang menang, panggilan susulan menuntaskan: kelas C hilang, A dan B utuh
    await buat();
    assert.deepEqual(await buat(), { dibuat: 0, ada: 42, dihapus: 0, peringatan: [] });
    assert.deepEqual(idUrut(await bacaDok(id, "pertemuan")), idPertemuanRencana(["A", "B"], MAPEL, [1, 2, 3]).sort());
    assert.deepEqual(idUrut(await bacaDok(id, "slot")), idSlotRencana(["A", "B"]).sort());
  });
});

// ----------------------------------------------------------------------------- penanda pertemuanDibuat

describe("buatPertemuan: penanda hanya dipasang bila struktur masih sama dengan yang disinkronkan (tinjauan independen, temuan 2)", () => {
  const PESAN = "Struktur berubah saat pertemuan disiapkan. Tekan tombolnya sekali lagi.";
  const ids = (kelas, mapel = MAPEL, fase = [1, 2, 3]) => new Set(idPertemuanRencana(kelas, mapel, fase));
  const tandai = (id, disinkronkan) => BuatPertemuan.tandaiPertemuanDibuat(dbAdmin, id, "uid-admin-uji", disinkronkan);
  const harapAborted = async (janji, catatan) => {
    const g = await galat(janji);
    assert.ok(g !== null, `${catatan}: harus aborted`);
    assert.equal(g.code, "aborted", `${catatan}: ${JSON.stringify(g)}`);
    assert.equal(g.message, PESAN, catatan);
  };

  test("struktur sama dengan yang disinkronkan: penanda dipasang dan pelaku tercatat", async () => {
    const id = await semaiProgram(idBaru("tp-sama"));
    await tandai(id, ids(["A", "B"]));
    const data = await alur.baca(`program/${id}`);
    assert.equal(data.pertemuanDibuat, true);
    assert.equal(data.diperbaruiOleh, "uid-admin-uji");
  });

  test("kelas, mapel, atau fase berubah sesudah sinkronisasi: aborted, penanda dan dokumen program tidak disentuh", async () => {
    const dasar = dasarProgram();
    const kasus = [
      ["kelas C ditambah", { kelas: ["A", "B", "C"] }, ids(["A", "B"])],
      ["kelas B dibuang", { kelas: ["A"] }, ids(["A", "B"])],
      ["mapel dibuang", { mapel: dasar.mapel.slice(0, 6) }, ids(["A", "B"])],
      ["fase dibuang", { fase: dasar.fase.slice(0, 2), berakhir: null }, ids(["A", "B"])],
      ["fase ditambah", { fase: [...dasar.fase, { no: 4, nama: "Fase 4", mulai: "2027-04-12", selesai: "2027-04-18" }], berakhir: Timestamp.fromMillis(Date.UTC(2027, 4, 30)) }, ids(["A", "B"])],
      ["yang disinkronkan sudah usang (struktur kini A dan B, disinkronkan A saja)", {}, ids(["A"])],
    ];
    for (const [nama, ubah, disinkronkan] of kasus) {
      const id = await semaiProgram(idBaru("tp-beda"), ubah);
      const sebelum = await alur.baca(`program/${id}`);
      await harapAborted(tandai(id, disinkronkan), nama);
      assert.deepEqual(await alur.baca(`program/${id}`), sebelum, `${nama}: dokumen program tidak berubah`);
      assert.equal(sebelum.pertemuanDibuat, false, `${nama}: tidak ditandai`);
    }
  });

  test("sudah ditandai: struktur sama tidak menulis ulang dokumen program; struktur beda tetap aborted", async () => {
    const id = await programSiap("tp-sudah");
    const sebelum = await alur.baca(`program/${id}`);
    await tandai(id, ids(["A", "B"]));
    assert.deepEqual(await alur.baca(`program/${id}`), sebelum, "token diperbarui milik simpan tetap berlaku");
    await harapAborted(tandai(id, ids(["A", "B", "C"])), "disinkronkan lebih banyak dari struktur");
    assert.deepEqual(await alur.baca(`program/${id}`), sebelum);
  });

  test("program selesai atau sedang dihapus ditolak seperti sebelumnya; struktur kosong ditolak jelas", async () => {
    for (const [status, pesan] of [
      ["selesai", "Program yang sudah selesai tidak bisa diubah."],
      ["dihapus", "Program sedang dihapus."],
    ]) {
      const id = await semaiProgram(idBaru("tp-status"), { status });
      const g = await galat(tandai(id, ids(["A", "B"])));
      assert.equal(g?.code, "failed-precondition", status);
      assert.equal(g.message, pesan, status);
      assert.equal((await alur.baca(`program/${id}`)).pertemuanDibuat, false);
    }
    const kosong = await semaiProgram(idBaru("tp-kosong"), { kelas: [] });
    const g = await galat(tandai(kosong, ids([])));
    assert.equal(g?.code, "failed-precondition");
    assert.equal(g.message, "Belum ada kelas. Tambahkan minimal satu kelas.");
  });

  test("buatPertemuan penuh tetap berhasil dan idempoten bila struktur diam", async () => {
    const id = await semaiProgram(idBaru("tp-penuh"));
    assert.deepEqual(await aksi(admin, "buatPertemuan", { programId: id }), { dibuat: 42, ada: 0, dihapus: 0, peringatan: [] });
    assert.equal((await alur.baca(`program/${id}`)).pertemuanDibuat, true);
    assert.deepEqual(await aksi(admin, "buatPertemuan", { programId: id }), { dibuat: 0, ada: 42, dihapus: 0, peringatan: [] });
  });

  test("kelas ditambah sesudah pertemuan dibuat: kesiapan dan terbit menahan sampai buatPertemuan dijalankan lagi", async () => {
    const PESAN_BLOKIR = "Slot atau pertemuan belum sesuai struktur. Tekan Selaraskan pertemuan di langkah Struktur.";
    const id = await programSiap("tp-alur", { kuota: 200 });
    const tambah = await aksi(admin, "simpan", { programId: id, perubahan: { kelas: ["A", "B", "C"] } });
    sah("simpan", tambah);
    const r = await aksi(admin, "kesiapan", { programId: id });
    sah("kesiapan", r);
    assert.deepEqual(kode(r.blokir), ["pertemuanTidakSinkron"]);
    assert.deepEqual([r.blokir[0].pesan, r.blokir[0].langkah, r.tahap], [PESAN_BLOKIR, "struktur", "terbit"]);

    const g = await galat(aksi(admin, "simpan", { programId: id, perubahan: { status: "terbit" } }));
    assert.equal(g?.code, "failed-precondition");
    assert.equal(g.message, `Program belum siap diterbitkan: ${PESAN_BLOKIR}`);
    assert.equal((await alur.baca(`program/${id}`)).status, "draf");

    assert.deepEqual(await aksi(admin, "buatPertemuan", { programId: id }), { dibuat: 21, ada: 42, dihapus: 0, peringatan: [] });
    assert.deepEqual((await aksi(admin, "kesiapan", { programId: id })).blokir, []);
    sah("simpan", await aksi(admin, "simpan", { programId: id, perubahan: { status: "terbit" } }));
    assert.equal((await alur.baca(`program/${id}`)).status, "terbit");
  });

  test("balapan: buatPertemuan serentak dengan simpan yang menambah kelas; penanda true hanya bila dokumen menutupi rencana, atau kesiapan memblokir", async () => {
    for (let ronde = 0; ronde < 4; ronde++) {
      const id = await semaiProgram(idBaru(`tp-balap-${ronde}`));
      const hasil = await Promise.allSettled([aksi(admin, "buatPertemuan", { programId: id }), aksi(admin, "simpan", { programId: id, perubahan: { kelas: ["A", "B", "C"] } })]);
      for (const h of hasil) {
        if (h.status === "rejected") assert.equal(String(h.reason.code).replace(/^functions\//, ""), "aborted", `ronde ${ronde}: galat tak terduga ${h.reason}`);
      }
      const program = await alur.baca(`program/${id}`);
      const dokumen = new Set(idUrut(await bacaDok(id, "pertemuan")));
      const slotAda = new Set(idUrut(await bacaDok(id, "slot")));
      const rencana = idPertemuanRencana(program.kelas, MAPEL, [1, 2, 3]);
      const lengkap = rencana.every((p) => dokumen.has(p)) && idSlotRencana(program.kelas).every((s) => slotAda.has(s));
      const r = await aksi(admin, "kesiapan", { programId: id });
      if (program.pertemuanDibuat === true && !lengkap) assert.ok(kode(r.blokir).includes("pertemuanTidakSinkron"), `ronde ${ronde}: ditandai tetapi dokumen kurang harus diblokir`);
      if (lengkap) assert.equal(kode(r.blokir).includes("pertemuanTidakSinkron"), false, `ronde ${ronde}: dokumen lengkap tidak boleh diblokir`);
      // satu panggilan susulan menuntaskan apa pun interleaving-nya
      await aksi(admin, "buatPertemuan", { programId: id });
      const akhir = await alur.baca(`program/${id}`);
      assert.equal(akhir.pertemuanDibuat, true, `ronde ${ronde}`);
      assert.deepEqual((await aksi(admin, "kesiapan", { programId: id })).blokir, [], `ronde ${ronde}`);
      assert.deepEqual(idUrut(await bacaDok(id, "pertemuan")).filter((p) => akhir.kelas.includes(p.split("_")[0])), idPertemuanRencana(akhir.kelas, MAPEL, [1, 2, 3]).sort());
    }
  });
});

// ----------------------------------------------------------------------------- sinkronkanPertemuan (dipanggil langsung)

describe("sinkronkanPertemuan: dipanggil langsung dengan Admin SDK (dipakai buatPertemuan dan salin)", () => {
  /** Struktur sah dari program contoh, dengan `ubah` pada kelas/mapel/fase. */
  function struktur(ubah = {}) {
    const p = dasarProgram(ubah);
    const hasil = periksaStruktur({ kelas: p.kelas ?? [], mapel: p.mapel ?? [], fase: p.fase ?? [] });
    assert.ok(hasil.ok, JSON.stringify(hasil.galat));
    return hasil.data;
  }

  test("program tanpa dokumen: membuat 14 slot dan 42 pertemuan; ulang tidak mengubah apa pun", async () => {
    const id = idBaru("sk-langsung");
    assert.deepEqual(await sinkronkanPertemuan(dbAdmin, id, struktur()), { dibuat: 42, ada: 0, dihapus: 0, tertahan: [], peringatan: [] });
    assert.equal((await bacaDok(id, "slot")).length, 14);
    const pertemuan = await bacaDok(id, "pertemuan");
    assert.equal(pertemuan.length, 42);
    const sebelum = petaDiperbarui(pertemuan);
    assert.deepEqual(await sinkronkanPertemuan(dbAdmin, id, struktur()), { dibuat: 0, ada: 42, dihapus: 0, tertahan: [], peringatan: [] });
    assert.deepEqual(petaDiperbarui(await bacaDok(id, "pertemuan")), sebelum);
    assert.equal(await alur.baca(`program/${id}`), undefined, "tidak membuat atau menyentuh dokumen program");
  });

  test("sekarangMs: dibuat dan diperbarui dokumen baru memakai jam yang disuntik, tanpa sekarangMs memakai jam server", async () => {
    const t = Date.UTC(2026, 10, 23, 5, 0, 0);
    const id = idBaru("sk-jam");
    await sinkronkanPertemuan(dbAdmin, id, struktur({ kelas: ["A"] }), t);
    const pertemuan = await alur.baca(`program/${id}/pertemuan/A_pu_1`);
    const slot = await alur.baca(`program/${id}/slot/A_pu`);
    assert.equal(pertemuan.dibuat.toMillis(), t);
    assert.equal(pertemuan.diperbarui.toMillis(), t);
    assert.equal(slot.diperbarui.toMillis(), t);

    const lain = idBaru("sk-jam");
    const sebelum = Date.now();
    await sinkronkanPertemuan(dbAdmin, lain, struktur({ kelas: ["A"] }));
    const dibuat = (await alur.baca(`program/${lain}/pertemuan/A_pu_1`)).dibuat.toMillis();
    assert.ok(dibuat >= sebelum - 60_000 && dibuat <= Date.now() + 60_000, "jam server nyata");
  });

  test("yatim: dihapus, tertahan (pertemuan lalu slot, terurut), dan peringatan jelas", async () => {
    const id = idBaru("sk-yatim");
    await sinkronkanPertemuan(dbAdmin, id, struktur());
    await tulis(`program/${id}/pertemuan/B_pu_1`, { catatan: "Catatan tentor" });
    await tulis(`program/${id}/pertemuan/B_pu_2`, { bukaKe: 1 });
    await tulis(`program/${id}/slot/B_ppu`, { fasilitator: [{ uid: "uid-fasil-1", nama: "Dewi Contoh" }], fasilitatorUid: ["uid-fasil-1"] });

    const hasil = await sinkronkanPertemuan(dbAdmin, id, struktur({ kelas: ["A"] }));
    assert.deepEqual(hasil, {
      dibuat: 0,
      ada: 21,
      dihapus: 19,
      tertahan: ["B_pu_1", "B_pu_2", "B_ppu", "B_pu"],
      peringatan: ["Kelas B tidak bisa dihapus karena sudah punya data.", "Slot B_ppu tidak bisa dihapus karena masih punya tentor atau fasilitator."],
    });
    assert.deepEqual(idUrut(await bacaDok(id, "slot")), [...idSlotRencana(["A"]), "B_ppu", "B_pu"].sort());
    assert.deepEqual(idUrut(await bacaDok(id, "pertemuan")), [...idPertemuanRencana(["A"], MAPEL, [1, 2, 3]), "B_pu_1", "B_pu_2"].sort());
    // diulang: tidak ada yang berubah lagi
    assert.deepEqual(await sinkronkanPertemuan(dbAdmin, id, struktur({ kelas: ["A"] })), { ...hasil, dihapus: 0 });
  });

  test("struktur kosong menghapus semua yang kosong dan tidak membuat apa pun", async () => {
    const id = idBaru("sk-kosong");
    await sinkronkanPertemuan(dbAdmin, id, struktur());
    const hasil = await sinkronkanPertemuan(dbAdmin, id, { kelas: [], mapel: [], fase: [] });
    assert.deepEqual(hasil, { dibuat: 0, ada: 0, dihapus: 42, tertahan: [], peringatan: [] });
    assert.equal((await bacaDok(id, "slot")).length, 0);
    assert.equal((await bacaDok(id, "pertemuan")).length, 0);
  });

  test("dokumen yatim yang id-nya tidak dikenal ikut dinilai: kosong dihapus, berisi dilaporkan per id", async () => {
    const id = idBaru("sk-aneh");
    await sinkronkanPertemuan(dbAdmin, id, struktur({ kelas: ["A"] }));
    await tulis(`program/${id}/pertemuan/contoh-kosong`, { kelas: "A", mapel: "pu", fase: 1, mulai: null, selesai: null, linkRekaman: "", catatan: "", absenDibuka: false, bukaKe: 0 }, false);
    await tulis(`program/${id}/pertemuan/contoh-berisi`, { kelas: "A", mapel: "pu", fase: 1, catatan: "isi" }, false);
    const hasil = await sinkronkanPertemuan(dbAdmin, id, struktur({ kelas: ["A"] }));
    assert.deepEqual(hasil, {
      dibuat: 0,
      ada: 21,
      dihapus: 1,
      tertahan: ["contoh-berisi"],
      peringatan: ["Pertemuan contoh-berisi tidak bisa dihapus karena sudah punya data."],
    });
    assert.ok(await alur.baca(`program/${id}/pertemuan/contoh-berisi`));
    assert.equal(await alur.baca(`program/${id}/pertemuan/contoh-kosong`), undefined);
  });

  test("id program tidak sah ditolak sebelum menyentuh apa pun", async () => {
    for (const id of ["../x", "a/b", "", "__x__"]) {
      await assert.rejects(sinkronkanPertemuan(dbAdmin, id, struktur()), (e) => {
        assert.equal(e.code, "invalid-argument", id);
        assert.equal(e.message, "Parameter programId tidak valid.");
        return true;
      });
    }
  });

  test("balapan: dua sinkronisasi serentak membuat setiap dokumen tepat satu kali", async () => {
    const id = idBaru("sk-balap");
    const [a, b] = await Promise.all([sinkronkanPertemuan(dbAdmin, id, struktur()), sinkronkanPertemuan(dbAdmin, id, struktur())]);
    assert.equal(a.dibuat + a.ada, 42);
    assert.equal(b.dibuat + b.ada, 42);
    assert.equal(a.dibuat + b.dibuat, 42);
    assert.equal((await bacaDok(id, "pertemuan")).length, 42);
    assert.equal((await bacaDok(id, "slot")).length, 14);
  });
});

// ----------------------------------------------------------------------------- (c) aturJadwal

describe("aturJadwal: jam pertemuan di dalam rentang fase", () => {
  const T1 = wib("2027-03-01", 8);

  test("sukses: jam dan judul tertulis, pertemuan lain tidak berubah, keluaran lolos skema", async () => {
    const id = await programSiap("aj-sukses");
    const sebelum = await alur.baca(`program/${id}/pertemuan/A_pk_1`);
    const r = await aksi(admin, "aturJadwal", {
      programId: id,
      pertemuan: [
        item("A_pu_1", T1, T1 + 2 * JAM, "Pengantar Penalaran Umum"),
        item("A_ppu_1", T1 + 150 * MENIT, T1 + 270 * MENIT),
        item("B_pu_2", wib("2027-03-15", 8), wib("2027-03-15", 10)),
      ],
    });
    assert.deepEqual(r, { diterapkan: 3, peringatan: [] });
    sah("aturJadwal", r);

    const a = await alur.baca(`program/${id}/pertemuan/A_pu_1`);
    assert.equal(a.mulai.toMillis(), T1);
    assert.equal(a.selesai.toMillis(), T1 + 2 * JAM);
    assert.equal(a.judul, "Pengantar Penalaran Umum");
    assert.equal(a.diperbaruiOleh, admin.uid);
    assert.deepEqual(periksaBentukDokumen("pertemuan", a, "A_pu_1"), []);

    const b = await alur.baca(`program/${id}/pertemuan/A_ppu_1`);
    assert.equal(b.judul, "PPU Fase 1 Kelas A", "judul tidak dikirim: judul lama tetap");
    assert.equal(b.mulai.toMillis(), T1 + 150 * MENIT);
    const c = await alur.baca(`program/${id}/pertemuan/B_pu_2`);
    assert.equal(c.selesai.toMillis(), wib("2027-03-15", 10));
    assert.deepEqual(await alur.baca(`program/${id}/pertemuan/A_pk_1`), sebelum);
  });

  test("batas rentang fase (WIB): tepat 00:00 hari mulai sah, 1 ms sebelumnya tidak; selesai sampai 00:00 hari setelah fase selesai sah", async () => {
    const id = await programSiap("aj-batas");
    const awal = awalHariWibMs("2027-03-01");
    assert.equal(new Date(awal).toISOString(), "2027-02-28T17:00:00.000Z");
    const akhir = awalHariWibMs(geserTanggal("2027-03-14", 1));

    // tepat di batas: sah
    let r = await aksi(admin, "aturJadwal", {
      programId: id,
      pertemuan: [item("A_pu_1", awal, awal + 2 * JAM), item("A_ppu_1", akhir - 2 * JAM, akhir)],
    });
    assert.equal(r.diterapkan, 2);
    assert.equal((await alur.baca(`program/${id}/pertemuan/A_pu_1`)).mulai.toMillis(), awal);
    assert.equal((await alur.baca(`program/${id}/pertemuan/A_ppu_1`)).selesai.toMillis(), akhir);

    // 1 ms di luar: ditolak, dan item sah di depannya tidak ikut diterapkan
    const kosongSebelum = await alur.baca(`program/${id}/pertemuan/A_pbm_1`);
    for (const [nama, buruk] of [
      ["mulai 1 ms sebelum fase", item("A_pu_1", awal - 1, awal + 2 * JAM)],
      ["selesai 1 ms setelah fase", item("A_ppu_1", akhir - 2 * JAM, akhir + 1)],
    ]) {
      const g = await galat(aksi(admin, "aturJadwal", { programId: id, pertemuan: [item("A_pbm_1", T1, T1 + 2 * JAM), buruk] }));
      assert.equal(g?.code, "invalid-argument", nama);
      assert.equal(g.message, "Waktu di luar rentang Fase 1.", nama);
      assert.deepEqual(await alur.baca(`program/${id}/pertemuan/A_pbm_1`), kosongSebelum, `${nama}: tanpa penerapan sebagian`);
    }
    // jadwal sah tadi tidak berubah oleh percobaan gagal
    assert.equal((await alur.baca(`program/${id}/pertemuan/A_pu_1`)).mulai.toMillis(), awal);
  });

  test("fase lain memakai rentangnya sendiri: pertemuan fase 2 di jam fase 1 ditolak dengan nama Fase 2", async () => {
    const id = await programSiap("aj-fase");
    const g = await galat(aksi(admin, "aturJadwal", { programId: id, pertemuan: [item("A_pu_2", T1, T1 + 2 * JAM)] }));
    assert.equal(g?.code, "invalid-argument");
    assert.equal(g.message, "Waktu di luar rentang Fase 2.");
    const awalFase3 = awalHariWibMs("2027-03-29");
    const ok = await aksi(admin, "aturJadwal", { programId: id, pertemuan: [item("B_pm_3", awalFase3, awalFase3 + 3 * JAM)] });
    assert.equal(ok.diterapkan, 1);
  });

  test("selesai harus setelah mulai (sama atau lebih awal ditolak)", async () => {
    const id = await programSiap("aj-urutan");
    for (const selesai of [T1, T1 - MENIT, T1 - JAM]) {
      const g = await galat(aksi(admin, "aturJadwal", { programId: id, pertemuan: [item("A_pu_1", T1, selesai)] }));
      assert.equal(g?.code, "invalid-argument");
      assert.equal(g.message, "Jam selesai harus setelah jam mulai.");
    }
    assert.equal((await alur.baca(`program/${id}/pertemuan/A_pu_1`)).mulai, null);
  });

  test("durasi: kurang dari 15 menit dan lebih dari 6 jam ditolak; tepat 15 menit dan 6 jam sah", async () => {
    const id = await programSiap("aj-durasi");
    const pesan = "Durasi pertemuan harus 15 menit sampai 6 jam.";
    for (const durasi of [MENIT, 14 * MENIT, 15 * MENIT - 1, 6 * JAM + 1, 7 * JAM, 12 * JAM]) {
      const g = await galat(aksi(admin, "aturJadwal", { programId: id, pertemuan: [item("A_pu_1", T1, T1 + durasi)] }));
      assert.equal(g?.code, "invalid-argument", `${durasi} ms`);
      assert.equal(g.message, pesan, `${durasi} ms`);
    }
    const r = await aksi(admin, "aturJadwal", {
      programId: id,
      pertemuan: [item("A_pu_1", T1, T1 + 15 * MENIT), item("A_ppu_1", wib("2027-03-02", 8), wib("2027-03-02", 14))],
    });
    assert.equal(r.diterapkan, 2);
  });

  test("hanya salah satu dari mulai dan selesai null ditolak invalid-argument", async () => {
    const id = await programSiap("aj-separuh");
    for (const [nama, butir] of [
      ["selesai null", item("A_pu_1", T1, null)],
      ["mulai null", item("A_pu_1", null, T1 + 2 * JAM)],
    ]) {
      const g = await galat(aksi(admin, "aturJadwal", { programId: id, pertemuan: [butir] }));
      assert.equal(g?.code, "invalid-argument", nama);
      assert.equal(g.message, "Isi jam mulai dan jam selesai, atau kosongkan keduanya.", nama);
    }
    assert.equal((await alur.baca(`program/${id}/pertemuan/A_pu_1`)).mulai, null);
  });

  test("jam dan judul dikirim terpisah: judul saja tidak menyentuh jam yang sudah digeser orang lain, jam saja tidak menyentuh judul (A-207)", async () => {
    const id = await programSiap("aj-kolom");
    const jalur = `program/${id}/pertemuan/A_pu_1`;
    await aksi(admin, "aturJadwal", { programId: id, pertemuan: [item("A_pu_1", T1, T1 + 2 * JAM)] });
    // Fasilitator menggeser pertemuan ini selagi admin mengubah judulnya.
    await aksi(adminLain, "aturJadwal", { programId: id, pertemuan: [item("A_pu_1", T1 + 24 * JAM, T1 + 26 * JAM)] });
    let r = await aksi(admin, "aturJadwal", { programId: id, pertemuan: [{ id: "A_pu_1", judul: "Latihan soal", dasar: { judul: "PU Fase 1 Kelas A" } }] });
    assert.deepEqual(r, { diterapkan: 1, peringatan: [] });
    let p = await alur.baca(jalur);
    assert.equal(p.judul, "Latihan soal");
    assert.equal(p.mulai.toMillis(), T1 + 24 * JAM, "jam hasil geser tetap");
    assert.equal(p.selesai.toMillis(), T1 + 26 * JAM);
    assert.equal(p.diperbaruiOleh, admin.uid);

    r = await aksi(admin, "aturJadwal", { programId: id, pertemuan: [{ ...item("A_pu_1", T1, T1 + 2 * JAM), dasar: { mulaiMs: T1 + 24 * JAM, selesaiMs: T1 + 26 * JAM } }] });
    assert.equal(r.diterapkan, 1, "dasar yang cocok diterima");
    p = await alur.baca(jalur);
    assert.equal(p.mulai.toMillis(), T1);
    assert.equal(p.judul, "Latihan soal", "judul tetap");
    // Tanpa dasar (portal yang masih terbuka dari rilis lama): judul saja juga tidak menyentuh jam.
    await aksi(admin, "aturJadwal", { programId: id, pertemuan: [{ id: "A_pu_1", judul: "" }] });
    p = await alur.baca(jalur);
    assert.deepEqual([p.judul, p.mulai.toMillis()], ["", T1]);
    // Judul tersimpan yang kosong dibaca "".
    await aksi(admin, "aturJadwal", { programId: id, pertemuan: [{ id: "A_pu_1", judul: "Pengantar", dasar: { judul: "" } }] });
    assert.equal((await alur.baca(jalur)).judul, "Pengantar");
  });

  test("dasar yang sudah berubah ditolak tanpa satu pun tulisan; kirim ulang yang sudah tersimpan diterima (A-207)", async () => {
    const id = await programSiap("aj-dasar");
    const kosong = { mulaiMs: null, selesaiMs: null };
    const masukan = { programId: id, pertemuan: [{ ...item("A_ppu_1", T1, T1 + 2 * JAM), dasar: kosong }] };
    assert.equal((await aksi(admin, "aturJadwal", masukan)).diterapkan, 1, "sel yang tadinya kosong berdasar kosong");
    assert.equal((await aksi(admin, "aturJadwal", masukan)).diterapkan, 1, "kirim ulang sesudah koneksi putus: isinya sudah sama");

    // Admin lain berangkat dari sel kosong yang sama: isian pertama tidak tertimpa, dan item lain di simpanan itu ikut batal.
    const lain = { ...item("A_ppu_1", T1 + 48 * JAM, T1 + 50 * JAM), dasar: kosong };
    const g = await galat(aksi(adminLain, "aturJadwal", { programId: id, pertemuan: [item("A_pbm_1", T1 + 72 * JAM, T1 + 74 * JAM), lain] }));
    assert.equal(g?.code, "failed-precondition");
    assert.equal(g.message, "Jadwal PPU kelas A Fase 1 baru diubah orang lain. Periksa lagi, lalu simpan ulang.");
    assert.deepEqual(g.details, { alasan: "berubah" });
    assert.equal((await alur.baca(`program/${id}/pertemuan/A_ppu_1`)).mulai.toMillis(), T1, "isi tetap milik yang pertama");
    assert.equal((await alur.baca(`program/${id}/pertemuan/A_pbm_1`)).mulai, null, "tanpa penerapan sebagian");
    // Hanya jam selesainya yang sudah berubah.
    const selesaiLama = await galat(
      aksi(admin, "aturJadwal", { programId: id, pertemuan: [{ ...item("A_ppu_1", T1 + JAM, T1 + 3 * JAM), dasar: { mulaiMs: T1, selesaiMs: T1 + JAM } }] }),
    );
    assert.deepEqual(selesaiLama?.details, { alasan: "berubah" });

    // Judul diperiksa dengan cara yang sama, dan kolom yang tidak dikirim tidak ikut diperiksa.
    await aksi(admin, "aturJadwal", { programId: id, pertemuan: [{ id: "A_ppu_1", judul: "Latihan soal", dasar: { judul: "PPU Fase 1 Kelas A" } }] });
    const judul = await galat(aksi(adminLain, "aturJadwal", { programId: id, pertemuan: [{ id: "A_ppu_1", judul: "Kuis", dasar: { judul: "PPU Fase 1 Kelas A" } }] }));
    assert.equal(judul?.code, "failed-precondition");
    assert.deepEqual(judul.details, { alasan: "berubah" });
    assert.equal((await alur.baca(`program/${id}/pertemuan/A_ppu_1`)).judul, "Latihan soal");
    assert.equal((await aksi(adminLain, "aturJadwal", { programId: id, pertemuan: [{ ...lain, dasar: { mulaiMs: T1, selesaiMs: T1 + 2 * JAM } }] })).diterapkan, 1);
  });

  test("dua admin menyimpan sel yang sama serentak dari dasar yang sama: tepat satu yang tersimpan (A-207)", async () => {
    const id = await programSiap("aj-dua-admin");
    const kirim = (pelaku, mulai) =>
      aksi(pelaku, "aturJadwal", { programId: id, pertemuan: [{ ...item("A_ppu_2", mulai, mulai + 2 * JAM), dasar: { mulaiMs: null, selesaiMs: null } }] });
    const jam = [wib("2027-03-16", 16), wib("2027-03-18", 16)];
    const hasil = await Promise.all([admin, adminLain].map(async (a, i) => ({ jam: jam[i], galat: await galat(kirim(a, jam[i])) })));
    const berhasil = hasil.filter((h) => h.galat === null);
    assert.equal(berhasil.length, 1, JSON.stringify(hasil));
    assert.ok(["failed-precondition", "aborted"].includes(hasil.find((h) => h.galat !== null).galat.code));
    assert.equal((await alur.baca(`program/${id}/pertemuan/A_ppu_2`)).mulai.toMillis(), berhasil[0].jam);
  });

  test("hanya satu dari dua waktu, atau tanpa jam dan judul, ditolak invalid-argument (A-207)", async () => {
    const id = await programSiap("aj-tanpa-isi");
    const T2 = T1 + 2 * JAM;
    for (const [nama, butir, pesan] of [
      ["tanpa selesai", { id: "A_pu_1", mulaiMs: T1 }, "Jam mulai dan jam selesai harus dikirim bersama."],
      ["tanpa mulai", { id: "A_pu_1", selesaiMs: T2, judul: "Judul" }, "Jam mulai dan jam selesai harus dikirim bersama."],
      ["dasar separuh", { ...item("A_pu_1", T1, T2), dasar: { mulaiMs: null } }, "Jam mulai dan jam selesai harus dikirim bersama."],
      ["hanya id", { id: "A_pu_1" }, "Tidak ada yang diubah."],
      ["hanya dasar", { id: "A_pu_1", dasar: { judul: "" } }, "Tidak ada yang diubah."],
    ]) {
      const g = await galat(aksi(admin, "aturJadwal", { programId: id, pertemuan: [item("A_ppu_1", T1, T2), butir] }));
      assert.equal(g?.code, "invalid-argument", nama);
      assert.equal(g.message, pesan, nama);
    }
    assert.equal((await alur.baca(`program/${id}/pertemuan/A_ppu_1`)).mulai, null);
  });

  test("mengosongkan jadwal ditolak selama absennya terbuka; mengubah jamnya, dan mengosongkan sesudah absen ditutup, tetap boleh (A-207)", async () => {
    const id = await programSiap("aj-absen-terbuka");
    const jalur = `program/${id}/pertemuan/A_pu_1`;
    await aksi(admin, "aturJadwal", { programId: id, pertemuan: [item("A_pu_1", T1, T1 + 2 * JAM)] });
    const absen = (absenDibuka, sampaiMs) => tulis(jalur, { absenDibuka, absenSampai: Timestamp.fromMillis(sampaiMs), bukaKe: 1 });
    const kosongkan = () => aksi(admin, "aturJadwal", { programId: id, pertemuan: [item("A_ppu_1", T1 + 3 * JAM, T1 + 5 * JAM), item("A_pu_1", null, null)] });

    await absen(true, Date.now() + JAM);
    const g = await galat(kosongkan());
    assert.equal(g?.code, "failed-precondition");
    assert.equal(g.message, "Absen Penalaran Umum kelas A Fase 1 sedang dibuka. Tutup absennya dulu sebelum mengosongkan jadwalnya.");
    assert.equal((await alur.baca(jalur)).mulai.toMillis(), T1, "jadwalnya tetap");
    assert.equal((await alur.baca(`program/${id}/pertemuan/A_ppu_1`)).mulai, null, "item lain di simpanan itu ikut batal");
    assert.equal((await aksi(admin, "aturJadwal", { programId: id, pertemuan: [item("A_pu_1", T1 + JAM, T1 + 3 * JAM)] })).diterapkan, 1, "mengubah jam tetap boleh");
    assert.equal((await aksi(admin, "aturJadwal", { programId: id, pertemuan: [{ id: "A_pu_1", judul: "Pengantar" }] })).diterapkan, 1, "judul saja tetap boleh");

    // Lewat batas waktunya berarti sudah tertutup walau `absenDibuka` masih true.
    await absen(true, Date.now() - MENIT);
    assert.equal((await kosongkan()).diterapkan, 2);
    await aksi(admin, "aturJadwal", { programId: id, pertemuan: [item("A_pu_1", T1, T1 + 2 * JAM)] });
    await absen(false, Date.now() + JAM);
    assert.equal((await kosongkan()).diterapkan, 2);
    assert.equal((await alur.baca(jalur)).mulai, null);
  });

  test("id ganda ditolak sebelum menulis apa pun", async () => {
    const id = await programSiap("aj-ganda");
    const g = await galat(
      aksi(admin, "aturJadwal", {
        programId: id,
        pertemuan: [item("A_pu_1", T1, T1 + 2 * JAM), item("A_ppu_1", T1, T1 + 2 * JAM), item("A_pu_1", T1 + 3 * JAM, T1 + 5 * JAM)],
      }),
    );
    assert.equal(g?.code, "invalid-argument");
    assert.equal(g.message, "Daftar memuat duplikat.");
    assert.equal((await alur.baca(`program/${id}/pertemuan/A_ppu_1`)).mulai, null);
    assert.equal((await alur.baca(`program/${id}/pertemuan/A_pu_1`)).mulai, null);
  });

  test("id yang tidak ada sebagai dokumen pertemuan ditolak not-found, tanpa penerapan sebagian", async () => {
    const id = await programSiap("aj-hilang");
    const tidakAda = ["A_pu_9", "Z_pu_1", "A_xx_1", "A_pu", "A_pu_01"];
    for (const pid of tidakAda) {
      const g = await galat(aksi(admin, "aturJadwal", { programId: id, pertemuan: [item("A_pu_1", T1, T1 + 2 * JAM), item(pid, T1, T1 + 2 * JAM)] }));
      assert.equal(g?.code, "not-found", pid);
      assert.equal(g.message, "Pertemuan tidak ditemukan.", pid);
    }
    assert.equal((await alur.baca(`program/${id}/pertemuan/A_pu_1`)).mulai, null, "item sah di depannya tidak diterapkan");

    // id berbahaya ditolak oleh pemeriksaan masukan
    for (const pid of ["../x", "a/b", "", "__x__", "a b"]) {
      const g = await galat(aksi(admin, "aturJadwal", { programId: id, pertemuan: [item(pid, T1, T1 + 2 * JAM)] }));
      assert.equal(g?.code, "invalid-argument", JSON.stringify(pid));
    }
  });

  test("pertemuan yang belum dibuat (sebelum buatPertemuan) dan yatim di luar struktur sama dengan tidak ada", async () => {
    const belum = await semaiProgram(idBaru("aj-belum"));
    let g = await galat(aksi(admin, "aturJadwal", { programId: belum, pertemuan: [item("A_pu_1", T1, T1 + 2 * JAM)] }));
    assert.equal(g?.code, "not-found");
    assert.equal(g.message, "Pertemuan tidak ditemukan.");

    const id = await programSiap("aj-yatim");
    await tulis(`program/${id}/pertemuan/B_pu_1`, { catatan: "Catatan tentor" });
    await semaiProgram(id, { kelas: ["A"], pertemuanDibuat: true });
    await aksi(admin, "buatPertemuan", { programId: id }); // B_pu_1 tertahan di luar struktur
    assert.ok(await alur.baca(`program/${id}/pertemuan/B_pu_1`));
    g = await galat(aksi(admin, "aturJadwal", { programId: id, pertemuan: [item("B_pu_1", T1, T1 + 2 * JAM)] }));
    assert.equal(g?.code, "not-found");
    assert.equal(g.message, "Pertemuan tidak ditemukan.");
  });

  test("mengosongkan jadwal: keduanya null mengembalikan pertemuan ke belum dijadwalkan; boleh diulang", async () => {
    const id = await programSiap("aj-kosong");
    await aksi(admin, "aturJadwal", { programId: id, pertemuan: [item("A_pu_1", T1, T1 + 2 * JAM, "Judul sementara"), item("A_ppu_1", T1 + 3 * JAM, T1 + 5 * JAM)] });
    assert.ok((await alur.baca(`program/${id}/pertemuan/A_pu_1`)).mulai);

    const r = await aksi(admin, "aturJadwal", { programId: id, pertemuan: [item("A_pu_1", null, null), item("A_pbm_1", null, null)] });
    assert.deepEqual(r, { diterapkan: 2, peringatan: [] });
    sah("aturJadwal", r);
    const a = await alur.baca(`program/${id}/pertemuan/A_pu_1`);
    assert.equal(a.mulai, null);
    assert.equal(a.selesai, null);
    assert.equal(a.judul, "Judul sementara", "judul tidak ikut terhapus");
    assert.equal(a.diperbaruiOleh, admin.uid);
    assert.deepEqual(periksaBentukDokumen("pertemuan", a, "A_pu_1"), []);
    assert.ok((await alur.baca(`program/${id}/pertemuan/A_ppu_1`)).mulai, "pertemuan lain tetap terjadwal");

    // ulang: sama saja; mengosongkan sambil mengganti judul
    assert.deepEqual(await aksi(admin, "aturJadwal", { programId: id, pertemuan: [item("A_pu_1", null, null, "Judul baru")] }), { diterapkan: 1, peringatan: [] });
    assert.equal((await alur.baca(`program/${id}/pertemuan/A_pu_1`)).judul, "Judul baru");
  });

  test("mengulang jadwal yang sama idempoten; jadwal bisa digeser dan dikembalikan", async () => {
    const id = await programSiap("aj-ulang");
    const masukan = { programId: id, pertemuan: [item("A_pu_1", T1, T1 + 2 * JAM)] };
    for (let i = 0; i < 2; i++) assert.deepEqual(await aksi(admin, "aturJadwal", masukan), { diterapkan: 1, peringatan: [] });
    assert.equal((await alur.baca(`program/${id}/pertemuan/A_pu_1`)).mulai.toMillis(), T1);
    await aksi(admin, "aturJadwal", { programId: id, pertemuan: [item("A_pu_1", T1 + JAM, T1 + 3 * JAM)] });
    assert.equal((await alur.baca(`program/${id}/pertemuan/A_pu_1`)).mulai.toMillis(), T1 + JAM);
  });

  test("daftar kosong, lebih dari 100 butir, dan bentuk butir yang salah ditolak invalid-argument", async () => {
    const id = await programSiap("aj-bentuk");
    const dasar = item("A_pu_1", T1, T1 + 2 * JAM);
    const kasus = [
      ["daftar kosong", []],
      ["bukan larik", "A_pu_1"],
      ["101 butir", Array.from({ length: 101 }, (_, i) => item(`X_pu_${i + 1}`, T1, T1 + 2 * JAM))],
      ["butir bukan objek", [5]],
      ["mulaiMs teks", [{ ...dasar, mulaiMs: "1800000000000" }]],
      ["mulaiMs pecahan", [{ ...dasar, mulaiMs: T1 + 0.5 }]],
      ["mulaiMs negatif", [{ ...dasar, mulaiMs: -1 }]],
      ["mulaiMs hilang", [{ id: "A_pu_1", selesaiMs: T1 + 2 * JAM }]],
      ["judul terlalu panjang", [{ ...dasar, judul: "x".repeat(121) }]],
      ["judul bukan teks", [{ ...dasar, judul: 5 }]],
      ["kunci tak dikenal di butir", [{ ...dasar, sekarang: 1 }]],
    ];
    for (const [nama, pertemuan] of kasus) {
      const g = await galat(aksi(admin, "aturJadwal", { programId: id, pertemuan }));
      assert.equal(g?.code, "invalid-argument", nama);
    }
    // 120 karakter tepat sah
    const r = await aksi(admin, "aturJadwal", { programId: id, pertemuan: [{ ...dasar, judul: "x".repeat(120) }] });
    assert.equal(r.diterapkan, 1);
  });

  test("bentrok: fasilitator yang sama di slot A dan B pada jam beririsan menjadi peringatan orang dan tidak memblokir", async () => {
    const id = await programSiap("aj-bentrok");
    const fasilitator = { fasilitator: [{ uid: "uid-fasil-1", nama: "Dewi Contoh" }], fasilitatorUid: ["uid-fasil-1"] };
    await tulis(`program/${id}/slot/A_pu`, fasilitator);
    await tulis(`program/${id}/slot/B_pu`, fasilitator);

    let r = await aksi(admin, "aturJadwal", { programId: id, pertemuan: [item("A_pu_1", T1, T1 + 2 * JAM)] });
    assert.deepEqual(r.peringatan, []);

    r = await aksi(admin, "aturJadwal", { programId: id, pertemuan: [item("B_pu_1", T1 + JAM, T1 + 3 * JAM)] });
    assert.deepEqual(r, { diterapkan: 1, peringatan: [{ jenis: "orang", ids: ["A_pu_1", "B_pu_1"], uid: "uid-fasil-1" }] });
    sah("aturJadwal", r);
    assert.equal((await alur.baca(`program/${id}/pertemuan/B_pu_1`)).mulai.toMillis(), T1 + JAM, "peringatan tidak memblokir: jadwal tertulis");

    // kelas yang sama: peringatan kelas; semua pertemuan terjadwal dihitung (bukan hanya yang baru diubah), kelas lebih dulu
    r = await aksi(admin, "aturJadwal", { programId: id, pertemuan: [item("A_ppu_1", T1 + 30 * MENIT, T1 + 150 * MENIT)] });
    assert.deepEqual(r.peringatan, [
      { jenis: "kelas", ids: ["A_ppu_1", "A_pu_1"] },
      { jenis: "orang", ids: ["A_pu_1", "B_pu_1"], uid: "uid-fasil-1" },
    ]);
    sah("aturJadwal", r);

    // bersentuhan di ujung tidak bentrok; hari lain tidak bentrok
    r = await aksi(admin, "aturJadwal", {
      programId: id,
      pertemuan: [item("A_pbm_1", T1 + 2 * JAM + 30 * MENIT, T1 + 4 * JAM), item("B_pk_1", wib("2027-03-03", 8), wib("2027-03-03", 10))],
    });
    assert.deepEqual(
      r.peringatan.map((x) => x.ids.join("+")).sort(),
      ["A_ppu_1+A_pu_1", "A_pu_1+B_pu_1"].sort(),
    );

    // mengosongkan salah satu jadwal menghapus peringatannya
    r = await aksi(admin, "aturJadwal", { programId: id, pertemuan: [item("A_pu_1", null, null)] });
    assert.deepEqual(r.peringatan, []);
  });

  test("bentrok kelas: dua mapel kelas yang sama pada jam yang sama diperingatkan; kelas berbeda tanpa staf yang sama tidak", async () => {
    const id = await programSiap("aj-bentrok-kelas");
    const r = await aksi(admin, "aturJadwal", {
      programId: id,
      pertemuan: [item("A_pu_1", T1, T1 + 2 * JAM), item("A_pk_1", T1, T1 + 2 * JAM), item("B_pu_1", T1, T1 + 2 * JAM)],
    });
    assert.deepEqual(r.peringatan, [{ jenis: "kelas", ids: ["A_pk_1", "A_pu_1"] }]);
    for (const p of ["A_pu_1", "A_pk_1", "B_pu_1"]) assert.equal((await alur.baca(`program/${id}/pertemuan/${p}`)).mulai.toMillis(), T1, p);
  });

  test("program seminar, selesai, dihapus, atau tidak ada ditolak", async () => {
    const masukan = (programId) => ({ programId, pertemuan: [item("A_pu_1", T1, T1 + 2 * JAM)] });
    const seminar = await semaiProgram(idBaru("aj-jenis"), {}, "seminar lama dengan kuota besar");
    let g = await galat(aksi(admin, "aturJadwal", masukan(seminar)));
    assert.equal(g?.code, "failed-precondition");
    assert.equal(g.message, "Fitur ini hanya untuk program bimbel.");

    const selesai = await programSiap("aj-selesai");
    await semaiProgram(selesai, { status: "selesai", pertemuanDibuat: true });
    g = await galat(aksi(admin, "aturJadwal", masukan(selesai)));
    assert.equal(g?.code, "failed-precondition");
    assert.equal(g.message, "Program yang sudah selesai tidak bisa diubah.");
    assert.equal((await alur.baca(`program/${selesai}/pertemuan/A_pu_1`)).mulai, null);

    const dihapus = await programSiap("aj-dihapus");
    await semaiProgram(dihapus, { status: "dihapus", pertemuanDibuat: true });
    g = await galat(aksi(admin, "aturJadwal", masukan(dihapus)));
    assert.equal(g?.code, "failed-precondition");
    assert.equal(g.message, "Program sedang dihapus.");

    g = await galat(aksi(admin, "aturJadwal", masukan("program-yang-tidak-ada")));
    assert.equal(g?.code, "not-found");
    assert.equal(g.message, "Program tidak ditemukan.");
  });

  test("program terbit boleh dijadwalkan", async () => {
    const id = await programSiap("aj-terbit");
    await semaiProgram(id, { status: "terbit", pertemuanDibuat: true });
    const r = await aksi(admin, "aturJadwal", { programId: id, pertemuan: [item("A_pu_1", T1, T1 + 2 * JAM)] });
    assert.equal(r.diterapkan, 1);
  });

  test("struktur tersimpan yang tidak sah menghentikan penjadwalan dengan failed-precondition", async () => {
    const id = await programSiap("aj-struktur");
    await semaiProgram(id, { kelas: ["A", "B", "C", "D", "E"], pertemuanDibuat: true });
    const g = await galat(aksi(admin, "aturJadwal", { programId: id, pertemuan: [item("A_pu_1", T1, T1 + 2 * JAM)] }));
    assert.equal(g?.code, "failed-precondition");
    assert.match(g.message, /Kelas maksimal 4/);
  });

  test("balapan: dua aturJadwal serentak pada pertemuan yang sama berakhir dengan salah satu jadwal utuh", async () => {
    const id = await programSiap("aj-balap");
    const a = [item("A_pu_1", T1, T1 + 2 * JAM)];
    const b = [item("A_pu_1", T1 + 5 * JAM, T1 + 8 * JAM)];
    const hasil = await Promise.allSettled([
      aksi(admin, "aturJadwal", { programId: id, pertemuan: a }),
      aksi(admin, "aturJadwal", { programId: id, pertemuan: b }),
      aksi(admin, "aturJadwal", { programId: id, pertemuan: [item("A_pu_1", null, null)] }),
    ]);
    for (const h of hasil) {
      if (h.status === "rejected") assert.equal(String(h.reason.code).replace(/^functions\//, ""), "aborted", `galat tak terduga: ${h.reason}`);
    }
    assert.ok(hasil.some((h) => h.status === "fulfilled"), "paling tidak satu berhasil");
    const p = await alur.baca(`program/${id}/pertemuan/A_pu_1`);
    const pasangan = p.mulai === null ? "kosong" : `${p.mulai.toMillis()}-${p.selesai.toMillis()}`;
    assert.ok([`${T1}-${T1 + 2 * JAM}`, `${T1 + 5 * JAM}-${T1 + 8 * JAM}`, "kosong"].includes(pasangan), `jadwal campur aduk: ${pasangan}`);
    assert.deepEqual(periksaBentukDokumen("pertemuan", p, "A_pu_1"), [], "mulai dan selesai selalu berpasangan");
  });

  test("batas 100: program 4 kelas x 5 mapel x 5 fase dibuat dan seluruh 100 pertemuan dijadwalkan sekaligus", async () => {
    const id = await semaiProgram(idBaru("aj-seratus"), {
      kelas: ["A", "B", "C", "D"],
      mapel: dasarProgram().mapel.slice(0, 5),
      fase: FASE_5,
      berakhir: Timestamp.fromMillis(Date.UTC(2027, 4, 1)),
    });
    const dibuat = await aksi(admin, "buatPertemuan", { programId: id });
    assert.deepEqual(dibuat, { dibuat: 100, ada: 0, dihapus: 0, peringatan: [] });
    assert.equal((await bacaDok(id, "slot")).length, 20);

    const kelas = ["A", "B", "C", "D"];
    const daftar = [];
    kelas.forEach((k, ik) =>
      MAPEL.slice(0, 5).forEach((m, im) =>
        FASE_5.forEach((f) => {
          const mulai = awalHariWibMs(geserTanggal(f.mulai, im)) + (8 + 3 * ik) * JAM;
          daftar.push(item(`${k}_${m}_${f.no}`, mulai, mulai + 2 * JAM));
        }),
      ),
    );
    assert.equal(daftar.length, 100);
    const r = await aksi(admin, "aturJadwal", { programId: id, pertemuan: daftar });
    assert.equal(r.diterapkan, 100);
    sah("aturJadwal", r);
    assert.deepEqual(r.peringatan, [], "tanpa irisan: tiap kelas berjam beda, mapel berhari beda");
    assert.deepEqual(await bacaDok(id, "kabar"), [], "menyusun jadwal yang belum pernah digeser tidak mengirim kabar");
    const pertemuan = await bacaDok(id, "pertemuan");
    assert.equal(pertemuan.filter((p) => p.mulai !== null && p.selesai !== null).length, 100);
    assert.ok(pertemuan.every((p) => periksaBentukDokumen("pertemuan", tanpaId(p), p.id).length === 0));
  });
});

// ----------------------------------------------------------------------------- (d) kesiapan

describe("kesiapan: blokir dan peringatan program bimbel", () => {
  test("program draf kosong punya blokir struktur, berakhir, pertemuan, dan kuota peserta; tahap terbit", async () => {
    const id = await semaiProgram(idBaru("ks-kosong"), {}, "bimbel draf kosong");
    const r = await aksi(admin, "kesiapan", { programId: id });
    sah("kesiapan", r);
    assert.equal(r.tahap, "terbit");
    assert.deepEqual(kode(r.blokir), ["kelasKosong", "mapelKosong", "faseKosong", "berakhirKosong", "pertemuanBelumDibuat", "kuotaPeserta"]);
    assert.ok(r.blokir.every((b) => b.pesan.length > 0 && ["info", "struktur", "pendaftaran"].includes(b.langkah)));
    assert.equal(kode(r.peringatan).includes("kuotaPeserta"), false, "butir yang sama tidak muncul dua kali");
  });

  test("setelah struktur lengkap dan buatPertemuan blokir hilang; slot tanpa staf dan jadwal kosong menjadi peringatan", async () => {
    const id = await semaiProgram(idBaru("ks-lengkap"));
    let r = await aksi(admin, "kesiapan", { programId: id });
    assert.deepEqual(kode(r.blokir), ["pertemuanBelumDibuat"], "struktur dan berakhir sudah sah");
    assert.equal(r.tahap, "terbit");
    assert.deepEqual(kode(r.peringatan), [], "belum ada slot dan pertemuan yang bisa diperingatkan");

    await aksi(admin, "buatPertemuan", { programId: id });
    r = await aksi(admin, "kesiapan", { programId: id });
    sah("kesiapan", r);
    assert.deepEqual(r.blokir, []);
    assert.equal(r.tahap, "mulaiKelas");
    assert.deepEqual(kode(r.peringatan), ["slotTanpaTentor", "slotTanpaFasilitator", "pertemuanBelumBerjadwal", "pertemuanTanpaMeet"]);
    assert.match(r.peringatan[0].pesan, /^14 slot belum punya tentor: /);
    assert.match(r.peringatan[2].pesan, /^14 pertemuan fase 1 belum berjadwal: /);
    assert.deepEqual(
      r.peringatan.map((b) => b.langkah),
      ["penempatan", "penempatan", "jadwal", "jadwal"],
    );
  });

  test("peringatan hilang satu per satu: jadwal fase 1, staf semua slot, tautan Meet, lalu bersih", async () => {
    const id = await programSiap("ks-bertahap");
    const fase1 = [];
    ["A", "B"].forEach((k, ik) =>
      MAPEL.forEach((m, im) => {
        const mulai = wib("2027-03-01", 8 + 3 * ik) + im * 24 * JAM;
        fase1.push(item(`${k}_${m}_1`, mulai, mulai + 2 * JAM));
      }),
    );
    // fase 1: tanggal 1..7 Maret, tiga hari pertama sudah cukup untuk tujuh mapel (satu per hari)
    await aksi(admin, "aturJadwal", { programId: id, pertemuan: fase1 });
    let r = await aksi(admin, "kesiapan", { programId: id });
    assert.deepEqual(kode(r.peringatan), ["slotTanpaTentor", "slotTanpaFasilitator", "pertemuanTanpaMeet"]);

    for (const s of idSlotRencana(["A", "B"])) {
      await tulis(`program/${id}/slot/${s}`, {
        tentor: [{ uid: `uid-tentor-${s}`, nama: "Tentor Contoh" }],
        tentorUid: [`uid-tentor-${s}`],
        fasilitator: [{ uid: `uid-fasil-${s}`, nama: "Fasilitator Contoh" }],
        fasilitatorUid: [`uid-fasil-${s}`],
      });
    }
    r = await aksi(admin, "kesiapan", { programId: id });
    assert.deepEqual(kode(r.peringatan), ["pertemuanTanpaMeet"]);

    // Meet dengan tautan kosong tidak dihitung; Meet fase 1 yang lengkap menutup peringatan
    await tulis(`program/${id}/meet/A_pu_1`, { tautan: "", diperbarui: Timestamp.now(), diperbaruiOleh: "uid-fasil-A_pu" });
    r = await aksi(admin, "kesiapan", { programId: id });
    assert.match(r.peringatan[0].pesan, /^14 pertemuan fase 1 belum punya tautan Meet: /);
    for (const p of fase1) {
      await tulis(`program/${id}/meet/${p.id}`, { tautan: "https://meet.google.com/abc-defg-hij", diperbarui: Timestamp.now(), diperbaruiOleh: "uid-fasil-contoh" });
    }
    r = await aksi(admin, "kesiapan", { programId: id });
    assert.deepEqual(r, { tahap: "mulaiKelas", blokir: [], peringatan: [] });
  });

  test("jadwal yang bertabrakan dan yang keluar dari fasenya disebut sampai dibereskan, tanpa memblokir (A-207)", async () => {
    const id = await programSiap("ks-luar-fase");
    for (const s of ["A_pu", "B_pu"]) await tulis(`program/${id}/slot/${s}`, { fasilitator: [{ uid: "uid-fasil-pu", nama: "Fasilitator Contoh" }], fasilitatorUid: ["uid-fasil-pu"] });
    await aksi(admin, "aturJadwal", {
      programId: id,
      pertemuan: [item("A_pu_2", wib("2027-03-15", 8), wib("2027-03-15", 10)), item("B_pu_2", wib("2027-03-15", 9), wib("2027-03-15", 11))],
    });
    const butirJadwal = async () => {
      const r = await aksi(admin, "kesiapan", { programId: id });
      sah("kesiapan", r);
      assert.deepEqual(r.blokir, []);
      return r.peringatan.filter((b) => ["pertemuanLuarFase", "jadwalBentrok"].includes(b.kode));
    };
    const bentrok = { kode: "jadwalBentrok", pesan: "1 jadwal bertabrakan. Periksa di langkah Jadwal.", langkah: "jadwal" };
    assert.deepEqual(await butirJadwal(), [bentrok]);

    // Fase 2 baru mulai 17 Maret: `simpan` hanya memberi tahu sekali, kesiapan mengingatkan terus.
    const fase = (await alur.baca(`program/${id}`)).fase.map((f) => (f.no === 2 ? { ...f, mulai: "2027-03-17" } : f));
    await aksi(admin, "simpan", { programId: id, perubahan: { fase } });
    const luar = { kode: "pertemuanLuarFase", pesan: "2 pertemuan terjadwal di luar tanggal fasenya: A_pu_2, B_pu_2. Atur ulang di langkah Jadwal.", langkah: "jadwal" };
    assert.deepEqual(await butirJadwal(), [luar, bentrok]);

    await aksi(admin, "aturJadwal", { programId: id, pertemuan: [item("B_pu_2", wib("2027-03-17", 8), wib("2027-03-17", 10))] });
    assert.deepEqual(await butirJadwal(), [{ ...luar, pesan: "1 pertemuan terjadwal di luar tanggal fasenya: A_pu_2. Atur ulang di langkah Jadwal." }]);
    await aksi(admin, "aturJadwal", { programId: id, pertemuan: [item("A_pu_2", wib("2027-03-17", 10), wib("2027-03-17", 12))] });
    assert.deepEqual(await butirJadwal(), []);
  });

  test("pendaftar: peserta diterima tanpa kelas dan pendaftar menunggu menumpuk (lebih dari 10, semua peran) menjadi peringatan", async () => {
    const id = await programSiap("ks-pendaftar");
    const pendaftar = (n, status, peran, kelas) =>
      tulis(`program/${id}/pendaftar/uid-${n}`, { uid: `uid-${n}`, email: `p${n}@contoh.id`, programId: id, jenis: "bimbel", peran, status, kelas, dibuat: Timestamp.now(), diperbarui: Timestamp.now() });
    for (let n = 1; n <= 10; n++) await pendaftar(n, "menunggu", n % 3 === 0 ? "tentor" : n % 3 === 1 ? "peserta" : "fasilitator", null);
    await pendaftar(11, "diterima", "peserta", "A");
    await pendaftar(12, "ditolak", "peserta", null);
    await pendaftar(13, "diterima", "tentor", null);

    let r = await aksi(admin, "kesiapan", { programId: id });
    assert.equal(kode(r.peringatan).includes("pendaftarMenumpuk"), false, "tepat 10 belum menumpuk");
    assert.equal(kode(r.peringatan).includes("pesertaTanpaKelas"), false);

    await pendaftar(14, "menunggu", "peserta", null);
    await pendaftar(15, "diterima", "peserta", null);
    await pendaftar(16, "diterima", "", null); // peran kosong dibaca peserta
    r = await aksi(admin, "kesiapan", { programId: id });
    sah("kesiapan", r);
    const peringatan = Object.fromEntries(r.peringatan.map((b) => [b.kode, b.pesan]));
    assert.equal(peringatan.pendaftarMenumpuk, "11 pendaftar masih menunggu keputusan.");
    assert.equal(peringatan.pesertaTanpaKelas, "2 peserta diterima belum mendapat kelas. Tekan Bagi kelas otomatis di langkah Pendaftar.");
  });

  test("peringatan pendaftaran dan blokir berakhir mengikuti isi program", async () => {
    const dasar = dasarProgram();
    // Pertemuan benar-benar dibuat (programSiap): gerbang terbit kini menilai kesesuaian dokumen dengan struktur, jadi program
    // yang ditandai dibuat tanpa dokumen akan mendapat blokir tambahan (pertemuanTidakSinkron) dan itu bukan yang diuji di sini.
    const id = await programSiap("ks-isi", {
      panduan: { peserta: "", tentor: "Ada", fasilitator: "Ada" },
      kuota: null,
      pendaftaran: { ...dasar.pendaftaran, tentor: { ...dasar.pendaftaran.tentor, buka: null, kuota: null } },
      berakhir: Timestamp.fromMillis(Date.UTC(2027, 3, 12)),
    });
    const r = await aksi(admin, "kesiapan", { programId: id });
    sah("kesiapan", r);
    assert.deepEqual(kode(r.blokir), ["berakhirTerlaluAwal", "kuotaPeserta"]);
    assert.equal(r.blokir[0].pesan, "Tanggal berakhir harus minimal 25 April 2027.");
    assert.equal(r.tahap, "terbit");
    // dokumen sudah ada tetapi masih kosong: peringatan gerbang mulaiKelas ikut muncul di samping peringatan pendaftaran
    assert.deepEqual(
      new Set(kode(r.peringatan)),
      new Set(["panduanPeserta", "waktuDaftarTentor", "kuotaTentor", "slotTanpaTentor", "slotTanpaFasilitator", "pertemuanBelumBerjadwal", "pertemuanTanpaMeet"]),
    );
  });

  test("pertemuanTidakSinkron: ditandai dibuat tanpa dokumen, atau struktur bertambah sesudah penanda, memblokir terbit sampai buatPertemuan", async () => {
    const PESAN = "Slot atau pertemuan belum sesuai struktur. Tekan Selaraskan pertemuan di langkah Struktur.";
    // ditandai dibuat tetapi tidak ada satu pun dokumen (mis. dihapus tangan)
    const kosong = await semaiProgram(idBaru("ks-tanda-kosong"), { pertemuanDibuat: true });
    let r = await aksi(admin, "kesiapan", { programId: kosong });
    sah("kesiapan", r);
    assert.deepEqual(kode(r.blokir), ["pertemuanTidakSinkron"]);
    assert.equal(r.blokir[0].pesan, PESAN);
    assert.equal(r.blokir[0].langkah, "struktur");
    assert.equal(r.tahap, "terbit");
    await aksi(admin, "buatPertemuan", { programId: kosong });
    assert.deepEqual((await aksi(admin, "kesiapan", { programId: kosong })).blokir, []);

    // kelas C ditambah sesudah penanda: blokir sampai buatPertemuan dijalankan lagi
    const id = await programSiap("ks-tambah");
    assert.deepEqual((await aksi(admin, "kesiapan", { programId: id })).blokir, []);
    await semaiProgram(id, { kelas: ["A", "B", "C"], pertemuanDibuat: true });
    r = await aksi(admin, "kesiapan", { programId: id });
    assert.deepEqual(kode(r.blokir), ["pertemuanTidakSinkron"]);
    assert.equal(r.blokir[0].pesan, PESAN);
    await aksi(admin, "buatPertemuan", { programId: id });
    r = await aksi(admin, "kesiapan", { programId: id });
    assert.deepEqual(r.blokir, []);

    // satu slot atau satu pertemuan yang hilang saja sudah cukup
    await hapus(`program/${id}/slot/C_pm`);
    assert.deepEqual(kode((await aksi(admin, "kesiapan", { programId: id })).blokir), ["pertemuanTidakSinkron"]);
    await aksi(admin, "buatPertemuan", { programId: id });
    await hapus(`program/${id}/pertemuan/C_pm_3`);
    assert.deepEqual(kode((await aksi(admin, "kesiapan", { programId: id })).blokir), ["pertemuanTidakSinkron"]);
    await aksi(admin, "buatPertemuan", { programId: id });
    assert.deepEqual((await aksi(admin, "kesiapan", { programId: id })).blokir, []);
  });

  test("dokumen yatim (kelas dibuang dari struktur tetapi dokumennya masih ada) bukan blokir dan tidak disebut di peringatan", async () => {
    const id = await programSiap("ks-yatim");
    await semaiProgram(id, { kelas: ["A"], pertemuanDibuat: true });
    assert.equal((await bacaDok(id, "pertemuan")).length, 42, "dokumen kelas B masih ada sebagai yatim");
    const r = await aksi(admin, "kesiapan", { programId: id });
    assert.deepEqual(r.blokir, []);
    // Yang dihitung hanya 7 slot dan 7 pertemuan fase 1 kelas A (A-206).
    const pesan = r.peringatan.map((b) => b.pesan).join(" ");
    assert.match(pesan, /7 slot belum punya tentor: A_/);
    assert.match(pesan, /7 pertemuan fase 1 belum berjadwal: A_/);
    assert.doesNotMatch(pesan, /B_/);
  });

  test("program seminar mengembalikan hasil kosong", async () => {
    const id = await semaiProgram(idBaru("ks-seminar"), {}, "seminar lama dengan kuota besar");
    const r = await aksi(admin, "kesiapan", { programId: id });
    assert.deepEqual(r, { tahap: "mulaiKelas", blokir: [], peringatan: [] });
    sah("kesiapan", r);
  });

  test("hanya baca: tidak mengubah apa pun dan boleh pada program selesai atau dihapus; program tidak ada not-found", async () => {
    const id = await programSiap("ks-baca");
    const sebelum = { program: await alur.baca(`program/${id}`), pertemuan: await bacaDok(id, "pertemuan"), slot: await bacaDok(id, "slot") };
    await aksi(admin, "kesiapan", { programId: id });
    assert.deepEqual({ program: await alur.baca(`program/${id}`), pertemuan: await bacaDok(id, "pertemuan"), slot: await bacaDok(id, "slot") }, sebelum);

    for (const status of ["selesai", "dihapus"]) {
      await semaiProgram(id, { status, pertemuanDibuat: true });
      const r = await aksi(admin, "kesiapan", { programId: id });
      sah("kesiapan", r);
      assert.deepEqual(r.blokir, [], status);
    }

    const g = await galat(aksi(admin, "kesiapan", { programId: "program-yang-tidak-ada" }));
    assert.equal(g?.code, "not-found");
    assert.equal(g.message, "Program tidak ditemukan.");
  });

  test("kesiapan menerima keadaan terbaru: setelah struktur dirusak, blokir kembali muncul", async () => {
    const id = await programSiap("ks-rusak");
    assert.deepEqual((await aksi(admin, "kesiapan", { programId: id })).blokir, []);
    await semaiProgram(id, { kelas: ["A", "A"], pertemuanDibuat: true });
    const r = await aksi(admin, "kesiapan", { programId: id });
    assert.deepEqual(kode(r.blokir), ["kelasTidakSah"]);
    assert.match(r.blokir[0].pesan, /Kelas A muncul lebih dari sekali/);
  });
});
