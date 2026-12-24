// Tes alur geser jadwal di emulator (kontrak 3, 4.6, 6, 7 butir 6, 8.6, 8.12, A-122): `kelolaPresensi.geserJadwal` untuk
// fasilitator slot dan admin, kolom `pertemuan.riwayatJadwal`, peringatan bentrok, rules `pertemuan` yang tidak berubah, dan
// `kelolaProgram.salin` yang tidak menyalin riwayat. Data awal disemai langsung (rules mati); operasi lewat callable asli dan
// klien Web SDK (rules aktif). Jalankan lewat `npm run test:emulator`.
import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { doc, serverTimestamp, Timestamp, updateDoc, writeBatch } from "firebase/firestore";
import { buatKlien, tutupKlien } from "./bantu.mjs";
import { PROYEK, fixtureSah, galatDari as galatMentah, siapkanAlur } from "./bantu-alur-bimbel.mjs";

const S = await import("../lib/bimbel/skema.js");

const MENIT = 60_000;
const JAM = 60 * MENIT;
const HARI = 24 * JAM;
const ts = (milidetik) => Timestamp.fromMillis(milidetik);
const ms = (v) => (v !== null && typeof v === "object" && typeof v.toMillis === "function" ? v.toMillis() : v);

const MSG_PERAN = "Hanya fasilitator kelas ini yang bisa menggeser jadwal.";
const MSG_VERIFIKASI = "Verifikasi email kamu terlebih dahulu.";
const MSG = {
  alasanPendek: "Alasan minimal 5 karakter.",
  alasanRapat: "Alasan tidak boleh memuat tautan rapat.",
  belumTerjadwal: "Jadwal pertemuan belum diatur panitia.",
  sama: "Jadwal baru sama dengan jadwal sekarang.",
  sudahDibuka: "Absen pertemuan ini sudah pernah dibuka. Hubungi panitia.",
  sudahAdaAbsen: "Pertemuan ini sudah punya absen. Hubungi panitia.",
  lampau: "Jadwal baru harus setelah sekarang.",
  riwayatPenuh: "Jadwal pertemuan ini sudah digeser 20 kali. Hubungi panitia.",
  selesai: "Program yang sudah selesai tidak bisa diubah.",
  tidakAda: "Pertemuan tidak ditemukan.",
  luarFase: "Waktu di luar rentang Fase 1.",
  durasi: "Durasi pertemuan harus 15 menit sampai 6 jam.",
  urutan: "Jam selesai harus setelah jam mulai.",
  bukanBimbel: "Fitur ini hanya untuk program bimbel.",
};

/** `{code, message}` galat sebuah janji (atau null), tanpa akhiran " [status]" dari klien Functions. */
const galatDari = async (janji) => {
  const g = await galatMentah(janji);
  return g === null ? null : { ...g, message: g.message.replace(/ \[\d{3}\]$/, "") };
};

let alur;
let admin;
let fasil;
let fasilLain;
let tentor;
let peserta;
let biasa;
let belumVerifikasi;
let tamu;
const klienLain = [];

before(async () => {
  alur = await siapkanAlur();
  admin = await alur.akun("geser-admin", { admin: true });
  fasil = await alur.akun("geser-fasil");
  fasilLain = await alur.akun("geser-fasil-lain");
  tentor = await alur.akun("geser-tentor");
  peserta = await alur.akun("geser-peserta");
  biasa = await alur.akun("geser-biasa");
  belumVerifikasi = await alur.akun("geser-belum", { terverifikasi: false });
  tamu = buatKlien(PROYEK, "geser-tamu", klienLain);
});

after(async () => {
  await tutupKlien(klienLain);
  await alur?.bersihkan();
});

// ---------------------------------------------------------------------------------------------
// Waktu WIB relatif terhadap hari ini (fase program mengelilingi tanggal tes, bukan tanggal tetap)
// ---------------------------------------------------------------------------------------------

/** Tanggal WIB `YYYY-MM-DD` untuk milidetik [t]. */
const tanggalWib = (t) => new Date(t + 7 * JAM).toISOString().slice(0, 10);
const geserHari = (tanggal, n) => tanggalWib(Date.parse(`${tanggal}T00:00:00+07:00`) + n * HARI);
/** Milidetik jam [jam]:[menit] WIB pada tanggal [tanggal]. */
const jamWib = (tanggal, jam, menit = 0) => Date.parse(`${tanggal}T${String(jam).padStart(2, "0")}:${String(menit).padStart(2, "0")}:00+07:00`);

const HARI_INI = tanggalWib(Date.now());
const FASE = [
  { no: 1, nama: "Fase 1", mulai: geserHari(HARI_INI, -5), selesai: geserHari(HARI_INI, 20) },
  { no: 2, nama: "Fase 2", mulai: geserHari(HARI_INI, 21), selesai: geserHari(HARI_INI, 40) },
  { no: 3, nama: "Fase 3", mulai: geserHari(HARI_INI, 41), selesai: geserHari(HARI_INI, 60) },
];
/** Jadwal awal A_pu_1: tiga hari lagi, 08.00 sampai 10.00 WIB. */
const H3 = geserHari(HARI_INI, 3);
const AWAL = { mulai: jamWib(H3, 8), selesai: jamWib(H3, 10) };
/** Jadwal baru yang sah untuk fasilitator: empat hari lagi, 13.00 sampai 15.00 WIB. */
const H4 = geserHari(HARI_INI, 4);
const BARU = { mulai: jamWib(H4, 13), selesai: jamWib(H4, 15) };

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

const PROGRAM_FIXTURE = fixtureSah("program", "bimbel lengkap 7 mapel 2 kelas 3 fase").data;
const dokProgram = (ubah = {}) => ({
  ...PROGRAM_FIXTURE,
  status: "terbit",
  uji: false,
  fase: FASE,
  berakhir: ts(Date.parse(`${geserHari(FASE[2].selesai, 30)}T00:00:00+07:00`)),
  ...ubah,
});

/** Pertemuan; `jadwal` null = belum dijadwalkan. */
function dokPertemuan(id, { jadwal = AWAL, ...ubah } = {}) {
  const [kelas, mapel, fase] = id.split("_");
  return {
    ...fixtureSah("pertemuan", "terjadwal dua jam").data,
    kelas,
    mapel,
    fase: Number(fase),
    judul: `Pertemuan ${id}`,
    mulai: jadwal === null ? null : ts(jadwal.mulai),
    selesai: jadwal === null ? null : ts(jadwal.selesai),
    ...ubah,
  };
}

function dokSlot(slotId, { tentor: t = [], fasilitator: f = [] } = {}) {
  const [kelas, mapel] = slotId.split("_");
  const anggota = (u) => ({ uid: u, nama: `Nama ${u}` });
  return { kelas, mapel, tentor: t.map(anggota), tentorUid: [...t], fasilitator: f.map(anggota), fasilitatorUid: [...f], diperbarui: ts(Date.now()) };
}

function dokAbsen(pid, uid, pertemuanId) {
  const [kelas, mapel, fase] = pertemuanId.split("_");
  return {
    uid,
    programId: pid,
    pertemuanId,
    mapel,
    fase: Number(fase),
    kelasAsal: kelas,
    kelasPertemuan: kelas,
    lintasKelas: false,
    waktu: ts(Date.now() - HARI),
    poinDasar: 10,
    poinBonus: 0,
  };
}

const entriRiwayat = (i, olehPeran = "fasilitator") => ({
  mulaiLama: ts(AWAL.mulai - (i + 1) * JAM),
  selesaiLama: ts(AWAL.selesai - (i + 1) * JAM),
  mulaiBaru: ts(AWAL.mulai - i * JAM),
  selesaiBaru: ts(AWAL.selesai - i * JAM),
  alasan: `Alasan lama nomor ${i}`,
  olehPeran,
  pada: ts(Date.now() - (30 - i) * HARI),
});

/**
 * Semai satu program: slot A_pu (tentor, fasil), B_pu (fasil juga: bentrok orang), A_pk (fasilLain), pertemuan A_pu_1 (jadwal
 * [AWAL]) dan pertemuan lain dari `pertemuan` (`{id: ubahan}`), keanggotaan peserta kelas A, dan `absen` (`[pertemuanId]`).
 */
async function semai(pid, { program = {}, pertemuan = {}, absen = [], seminar = false } = {}) {
  const dasar = seminar ? fixtureSah("program", "seminar lama dengan kuota besar").data : dokProgram();
  const daftar = [[`program/${pid}`, { ...dasar, ...program }]];
  daftar.push([`program/${pid}/slot/A_pu`, dokSlot("A_pu", { tentor: [tentor.uid], fasilitator: [fasil.uid] })]);
  daftar.push([`program/${pid}/slot/B_pu`, dokSlot("B_pu", { fasilitator: [fasil.uid] })]);
  daftar.push([`program/${pid}/slot/A_pk`, dokSlot("A_pk", { fasilitator: [fasilLain.uid] })]);
  const semua = { A_pu_1: {}, ...pertemuan };
  for (const [id, ubah] of Object.entries(semua)) if (ubah !== null) daftar.push([`program/${pid}/pertemuan/${id}`, dokPertemuan(id, ubah)]);
  const waktu = ts(Date.now() - HARI);
  daftar.push([
    `keanggotaan/${peserta.uid}`,
    { uid: peserta.uid, programId: pid, peran: "peserta", status: "diterima", kelas: "A", mapel: [], nama: "Siti Aminah", dibuat: waktu, diperbarui: waktu },
  ]);
  for (const id of absen) daftar.push([`program/${pid}/absen/${id}_${peserta.uid}`, dokAbsen(pid, peserta.uid, id)]);
  await tulis(daftar);
}

const bacaPertemuan = (pid, id = "A_pu_1") => alur.baca(`program/${pid}/pertemuan/${id}`);

// ---------------------------------------------------------------------------------------------
// Pemanggilan
// ---------------------------------------------------------------------------------------------

const geser = (pelaku, pid, o = {}) =>
  pelaku.panggil("kelolaPresensi", {
    aksi: "geserJadwal",
    programId: pid,
    pertemuanId: "A_pu_1",
    mulaiMs: BARU.mulai,
    selesaiMs: BARU.selesai,
    alasan: "Bentrok dengan ujian sekolah.",
    ...o,
  });
const keluaranSah = (r) => assert.deepEqual(S.periksaKeluaran("kelolaPresensi", r, "geserJadwal"), [], "keluaran geserJadwal sesuai skema");
const diTolak = async (janji, kode, pesan, nama) => {
  const g = await galatDari(janji);
  assert.equal(g?.code, kode, `${nama}: kode (pesan: ${g?.message})`);
  if (pesan !== undefined) assert.equal(g.message, pesan, `${nama}: pesan`);
};
/** Tolak tanpa mengubah pertemuan apa pun. [panggil] baru dijalankan sesudah keadaan awal dibaca (janji yang ditolak sebelum
 * ditunggu menjadi penolakan tak tertangani di node:test). */
async function ditolakTanpaJejak(pid, panggil, kode, pesan, nama, id = "A_pu_1") {
  const sebelum = await bacaPertemuan(pid, id);
  await diTolak(panggil(), kode, pesan, nama);
  assert.deepEqual(await bacaPertemuan(pid, id), sebelum, `${nama}: pertemuan tidak berubah`);
}

// ---------------------------------------------------------------------------------------------
// Gerbang dan bentuk masukan
// ---------------------------------------------------------------------------------------------

test("gerbang: hanya fasilitator slot itu dan admin; peran diperiksa sebelum bentuk masukan", async () => {
  const P = "pr-geser-gerbang";
  await semai(P);
  const masukan = [{}, { alasan: "x" }, { pertemuanId: "A_pu_1", mulaiMs: "besok" }];
  for (const o of masukan) {
    for (const [nama, pelaku] of [["akun biasa", biasa], ["peserta program", peserta], ["tentor slot", tentor], ["fasilitator slot lain", fasilLain]]) {
      await ditolakTanpaJejak(P, () => geser(pelaku, P, o), "permission-denied", MSG_PERAN, `${nama} ${JSON.stringify(o)}`);
    }
    await ditolakTanpaJejak(P, () => geser(belumVerifikasi, P, o), "failed-precondition", MSG_VERIFIKASI, "belum verifikasi");
    await ditolakTanpaJejak(P, () => geser(tamu, P, o), "unauthenticated", undefined, "tamu");
  }
  // Id program atau pertemuan yang tidak sah ditolak sebelum peran (tanpa membaca apa pun).
  await diTolak(geser(biasa, "../x"), "invalid-argument", undefined, "programId tidak sah");
  await diTolak(geser(biasa, P, { pertemuanId: "A_pu" }), "invalid-argument", undefined, "pertemuanId tidak sah");
  // Fasilitator slot A_pk tidak bisa menggeser A_pu_1, tetapi bisa menggeser pertemuan slotnya sendiri.
  await semai("pr-geser-gerbang-2", { pertemuan: { A_pk_1: {} } });
  const r = await geser(fasilLain, "pr-geser-gerbang-2", { pertemuanId: "A_pk_1" });
  keluaranSah(r);
});

test("bentuk masukan: alasan dipangkas (5..200, tanpa tautan rapat), waktu bilangan bulat, kunci tak dikenal ditolak", async () => {
  const P = "pr-geser-bentuk";
  await semai(P);
  const salah = [
    ["alasan 4 karakter setelah dipangkas", { alasan: "   Izin    " }, MSG.alasanPendek],
    ["alasan 3 karakter mentah", { alasan: "abc" }, MSG.alasanPendek],
    ["alasan spasi saja", { alasan: "          " }, MSG.alasanPendek],
    ["alasan dengan tautan Meet", { alasan: "Pindah ke meet.google.com/abc-defg-hij" }, MSG.alasanRapat],
    ["alasan dengan tautan Zoom rapat", { alasan: "Lewat https://zoom.us/j/123456" }, MSG.alasanRapat],
    ["alasan 201 karakter", { alasan: "a".repeat(201) }],
    ["alasan bukan teks", { alasan: 12345 }],
    ["tanpa alasan", { alasan: undefined }],
    ["mulai null", { mulaiMs: null }],
    ["selesai pecahan", { selesaiMs: BARU.selesai + 0.5 }],
    ["mulai negatif", { mulaiMs: -1 }],
    ["kunci judul", { judul: "Judul baru" }],
    ["jam dari klien", { sekarang: Date.now() }],
  ];
  for (const [nama, o, pesan] of salah) {
    for (const pelaku of [fasil, admin]) await ditolakTanpaJejak(P, () => geser(pelaku, P, o), "invalid-argument", pesan, nama);
  }
});

// ---------------------------------------------------------------------------------------------
// Fasilitator: jalur berhasil dan batasnya
// ---------------------------------------------------------------------------------------------

test("fasilitator menggeser: mulai, selesai, diperbarui, diperbaruiOleh, dan satu entri riwayat; geser kedua menambah entri", async () => {
  const P = "pr-geser-fasil";
  await semai(P);
  const sebelum = Date.now();
  const r = await geser(fasil, P, { alasan: "   Bentrok dengan ujian sekolah.  " });
  const sesudah = Date.now();
  keluaranSah(r);
  assert.deepEqual(r, { mulaiMs: BARU.mulai, selesaiMs: BARU.selesai, peringatan: [], sudahAdaAbsen: false });

  const p = await bacaPertemuan(P);
  assert.deepEqual(S.periksaBentukDokumen("pertemuan", p, "A_pu_1"), [], "bentuk pertemuan sah");
  assert.equal(ms(p.mulai), BARU.mulai);
  assert.equal(ms(p.selesai), BARU.selesai);
  assert.equal(p.diperbaruiOleh, fasil.uid);
  assert.ok(ms(p.diperbarui) >= sebelum - 5000 && ms(p.diperbarui) <= sesudah + 5000, "diperbarui stempel server");
  assert.equal(p.riwayatJadwal.length, 1);
  const [e] = p.riwayatJadwal;
  assert.deepEqual(Object.keys(e).sort(), ["alasan", "mulaiBaru", "mulaiLama", "olehPeran", "pada", "selesaiBaru", "selesaiLama"]);
  assert.deepEqual(
    [ms(e.mulaiLama), ms(e.selesaiLama), ms(e.mulaiBaru), ms(e.selesaiBaru)],
    [AWAL.mulai, AWAL.selesai, BARU.mulai, BARU.selesai],
  );
  assert.equal(e.alasan, "Bentrok dengan ujian sekolah.", "alasan dipangkas");
  assert.equal(e.olehPeran, "fasilitator", "peran, bukan uid");
  assert.ok(!JSON.stringify(p.riwayatJadwal).includes(fasil.uid), "riwayat tidak memuat uid pelaku");
  assert.ok(ms(e.pada) >= sebelum - 5000 && ms(e.pada) <= sesudah + 5000, "pada = jam fungsi");
  // Kolom lain tidak berubah.
  assert.equal(p.bukaKe, 0);
  assert.equal(p.absenDibuka, false);
  assert.equal(p.judul, "Pertemuan A_pu_1");

  // Geser lagi (hanya jam selesai berbeda): entri kedua di akhir, entri pertama tetap.
  const r2 = await geser(fasil, P, { selesaiMs: BARU.selesai + 30 * MENIT, alasan: "Materi tambahan." });
  keluaranSah(r2);
  const p2 = await bacaPertemuan(P);
  assert.equal(p2.riwayatJadwal.length, 2);
  assert.equal(p2.riwayatJadwal[0].alasan, "Bentrok dengan ujian sekolah.");
  assert.deepEqual([ms(p2.riwayatJadwal[1].mulaiLama), ms(p2.riwayatJadwal[1].selesaiBaru)], [BARU.mulai, BARU.selesai + 30 * MENIT]);
  assert.equal(ms(p2.selesai), BARU.selesai + 30 * MENIT);

  // Kabar otomatis (A-134, A-136): satu kabar program per pergeseran, info terbit tanpa popup untuk kelas A, rujukan pertemuan.
  const kabar = await alur.bacaKoleksi(`program/${P}/kabar`);
  assert.equal(kabar.length, 2, "satu kabar per geser");
  for (const { id, ...k } of kabar) {
    assert.deepEqual(S.periksaBentukDokumen("kabar", k, id), [], "bentuk kabar sah");
    assert.equal(k.sumber, "jadwal");
    assert.equal(k.rujukan, "A_pu_1");
    assert.equal(k.jenis, "info");
    assert.equal(k.popup, false);
    assert.equal(k.status, "terbit");
    assert.deepEqual(k.sasaran, { peran: [], kelas: ["A"] });
    assert.match(k.judul, /^Jadwal PU Fase 1 Kelas A digeser ke .+ WIB$/);
    assert.ok(!JSON.stringify(k).includes(fasil.uid), "kabar tidak memuat uid pelaku");
  }
  assert.ok(kabar.some((k) => k.isi.includes("Alasan: Bentrok dengan ujian sekolah.")), "isi memuat alasan");
  // Pertemuan disebut satu kali; judul yang diubah admin ikut disebut, judul bawaan tidak.
  assert.ok(
    kabar.every((k) => k.isi.startsWith("Jadwal Penalaran Umum kelas A, Fase 1 dipindah. Judul pertemuan: Pertemuan A\\_pu\\_1.\n")),
    kabar.map((k) => k.isi).join("\n---\n"),
  );
  const P3 = "pr-geser-judul-bawaan";
  await semai(P3, { pertemuan: { A_pu_1: { judul: "PU Fase 1 Kelas A" } } });
  await geser(fasil, P3);
  const [kabarBawaan] = await alur.bacaKoleksi(`program/${P3}/kabar`);
  assert.ok(kabarBawaan.isi.startsWith("Jadwal Penalaran Umum kelas A, Fase 1 dipindah.\n"), kabarBawaan.isi);
});

test("fasilitator: belum terjadwal, absen pernah dibuka atau terbuka, sudah ada absen, dan pertemuan tidak ada ditolak", async () => {
  const P = "pr-geser-batas";
  await semai(P, {
    pertemuan: {
      B_pu_1: { jadwal: null },
      B_pu_2: { bukaKe: 1 },
      B_pu_3: { absenDibuka: true, absenSampai: ts(AWAL.selesai), bukaKe: 0 },
    },
  });
  await ditolakTanpaJejak(P, () => geser(fasil, P, { pertemuanId: "B_pu_1" }), "failed-precondition", MSG.belumTerjadwal, "belum terjadwal", "B_pu_1");
  const fase2 = { mulaiMs: jamWib(geserHari(FASE[1].mulai, 1), 8), selesaiMs: jamWib(geserHari(FASE[1].mulai, 1), 10) };
  await ditolakTanpaJejak(P, () => geser(fasil, P, { pertemuanId: "B_pu_2", ...fase2 }), "failed-precondition", MSG.sudahDibuka, "bukaKe 1", "B_pu_2");
  const fase3 = { mulaiMs: jamWib(geserHari(FASE[2].mulai, 1), 8), selesaiMs: jamWib(geserHari(FASE[2].mulai, 1), 10) };
  await ditolakTanpaJejak(P, () => geser(fasil, P, { pertemuanId: "B_pu_3", ...fase3 }), "failed-precondition", MSG.sudahDibuka, "absen terbuka", "B_pu_3");
  // Pertemuan yang direncanakan struktur tetapi dokumennya tidak ada.
  await diTolak(geser(fasil, P, { pertemuanId: "A_pu_2", ...fase2 }), "not-found", MSG.tidakAda, "pertemuan tidak ada");

  const P2 = "pr-geser-absen";
  await semai(P2, { absen: ["A_pu_1"] });
  await ditolakTanpaJejak(P2, () => geser(fasil, P2), "failed-precondition", MSG.sudahAdaAbsen, "sudah ada absen");
});

test("fasilitator: waktu lampau, di luar fase, durasi, urutan jam, sama dengan sekarang, dan riwayat penuh ditolak", async () => {
  const P = "pr-geser-waktu";
  await semai(P);
  const kemarin = geserHari(HARI_INI, -1);
  const salah = [
    ["mulai kemarin (masih di fase)", { mulaiMs: jamWib(kemarin, 8), selesaiMs: jamWib(kemarin, 10) }, "failed-precondition", MSG.lampau],
    ["mulai satu menit lalu", { mulaiMs: Date.now() - MENIT, selesaiMs: Date.now() + JAM }, "failed-precondition", MSG.lampau],
    ["sebelum fase", { mulaiMs: jamWib(geserHari(FASE[0].mulai, -1), 8), selesaiMs: jamWib(geserHari(FASE[0].mulai, -1), 10) }, "invalid-argument", MSG.luarFase],
    ["di fase berikutnya", { mulaiMs: jamWib(FASE[1].mulai, 8), selesaiMs: jamWib(FASE[1].mulai, 10) }, "invalid-argument", MSG.luarFase],
    ["durasi 10 menit", { mulaiMs: BARU.mulai, selesaiMs: BARU.mulai + 10 * MENIT }, "invalid-argument", MSG.durasi],
    ["durasi 7 jam", { mulaiMs: BARU.mulai, selesaiMs: BARU.mulai + 7 * JAM }, "invalid-argument", MSG.durasi],
    ["selesai sebelum mulai", { mulaiMs: BARU.selesai, selesaiMs: BARU.mulai }, "invalid-argument", MSG.urutan],
    ["sama dengan jadwal sekarang", { mulaiMs: AWAL.mulai, selesaiMs: AWAL.selesai }, "failed-precondition", MSG.sama],
  ];
  for (const [nama, o, kode, pesan] of salah) await ditolakTanpaJejak(P, () => geser(fasil, P, o), kode, pesan, nama);

  const P2 = "pr-geser-penuh";
  await semai(P2, { pertemuan: { A_pu_1: { riwayatJadwal: Array.from({ length: 20 }, (_, i) => entriRiwayat(i)) } } });
  await ditolakTanpaJejak(P2, () => geser(fasil, P2), "failed-precondition", MSG.riwayatPenuh, "riwayat 20");
  const P3 = "pr-geser-19";
  await semai(P3, { pertemuan: { A_pu_1: { riwayatJadwal: Array.from({ length: 19 }, (_, i) => entriRiwayat(i)) } } });
  keluaranSah(await geser(fasil, P3));
  assert.equal((await bacaPertemuan(P3)).riwayatJadwal.length, 20, "riwayat 19 masih boleh, menjadi 20");
});

test("keadaan program: selesai ditolak untuk semua; berakhir (tanggal lewat) hanya admin; seminar dan program tidak ada ditolak", async () => {
  const P = "pr-geser-selesai";
  await semai(P, { program: { status: "selesai" } });
  for (const [nama, pelaku] of [["fasilitator", fasil], ["admin", admin]]) {
    await ditolakTanpaJejak(P, () => geser(pelaku, P), "failed-precondition", MSG.selesai, `${nama}: program selesai`);
  }
  const P2 = "pr-geser-berakhir";
  await semai(P2, { program: { berakhir: ts(Date.now() - HARI) } });
  await ditolakTanpaJejak(P2, () => geser(fasil, P2), "failed-precondition", MSG.selesai, "fasilitator: program berakhir");
  keluaranSah(await geser(admin, P2));

  const P3 = "pr-geser-seminar";
  await semai(P3, { seminar: true });
  await diTolak(geser(admin, P3), "failed-precondition", MSG.bukanBimbel, "seminar");
  await diTolak(geser(admin, "pr-geser-tidak-ada"), "not-found", "Program tidak ditemukan.", "program tidak ada");
  // Non-admin pada program yang tidak ada: slot tidak ada, jadi ditolak peran (tanpa petunjuk keberadaan program).
  await diTolak(geser(fasil, "pr-geser-tidak-ada"), "permission-denied", MSG_PERAN, "fasilitator, program tidak ada");
});

// ---------------------------------------------------------------------------------------------
// Admin
// ---------------------------------------------------------------------------------------------

test("admin bebas dari batas fasilitator: absen ada, pernah dibuka, dan waktu lampau; peringatan sudahAdaAbsen", async () => {
  const P = "pr-geser-admin";
  await semai(P, { pertemuan: { A_pu_1: { bukaKe: 2 }, B_pu_1: {} }, absen: ["B_pu_1"] });
  const kemarin = geserHari(HARI_INI, -1);
  const r = await geser(admin, P, { mulaiMs: jamWib(kemarin, 8), selesaiMs: jamWib(kemarin, 10), alasan: "Mencatat jam kelas yang sebenarnya." });
  keluaranSah(r);
  assert.equal(r.sudahAdaAbsen, true, "pernah dibuka");
  const p = await bacaPertemuan(P);
  assert.equal(ms(p.mulai), jamWib(kemarin, 8));
  assert.equal(p.diperbaruiOleh, admin.uid);
  assert.equal(p.bukaKe, 2, "bukaKe tidak disentuh");
  assert.equal(p.riwayatJadwal.at(-1).olehPeran, "admin");
  assert.deepEqual(S.periksaBentukDokumen("pertemuan", p, "A_pu_1"), []);

  const r2 = await geser(admin, P, { pertemuanId: "B_pu_1" });
  assert.equal(r2.sudahAdaAbsen, true, "sudah ada absen");
  // Belum terjadwal dan jadwal yang sama tetap ditolak untuk admin (geser bukan mengisi jadwal; aturJadwal untuk itu).
  await semai("pr-geser-admin-2", { pertemuan: { B_pu_1: { jadwal: null } } });
  await ditolakTanpaJejak("pr-geser-admin-2", () => geser(admin, "pr-geser-admin-2", { pertemuanId: "B_pu_1" }), "failed-precondition", MSG.belumTerjadwal, "admin: belum terjadwal", "B_pu_1");
  await ditolakTanpaJejak("pr-geser-admin-2", () => geser(admin, "pr-geser-admin-2", { mulaiMs: AWAL.mulai, selesaiMs: AWAL.selesai }), "failed-precondition", MSG.sama, "admin: sama");
});

test("admin: riwayat yang sudah 20 membuang entri tertua dan tetap 20", async () => {
  const P = "pr-geser-admin-penuh";
  await semai(P, { pertemuan: { A_pu_1: { riwayatJadwal: Array.from({ length: 20 }, (_, i) => entriRiwayat(i)) } } });
  const r = await geser(admin, P, { alasan: "Narasumber berhalangan." });
  keluaranSah(r);
  assert.equal(r.sudahAdaAbsen, false);
  const p = await bacaPertemuan(P);
  assert.equal(p.riwayatJadwal.length, 20);
  assert.equal(p.riwayatJadwal[0].alasan, "Alasan lama nomor 1", "entri tertua (nomor 0) dibuang");
  assert.equal(p.riwayatJadwal[19].alasan, "Narasumber berhalangan.");
  assert.equal(p.riwayatJadwal[19].olehPeran, "admin");
  assert.deepEqual(S.periksaBentukDokumen("pertemuan", p, "A_pu_1"), []);
});

// ---------------------------------------------------------------------------------------------
// Kabar: jadwal yang diubah lagi lewat Simpan biasa, dan jam yang sudah lewat (A-207)
// ---------------------------------------------------------------------------------------------

/** Kabar program [pid], urut dari yang tertua (id memuat milidetik penulisannya). */
const bacaKabar = async (pid) => (await alur.bacaKoleksi(`program/${pid}/kabar`)).sort((a, b) => Number(a.id.split("-").at(-1)) - Number(b.id.split("-").at(-1)));

test("pertemuan yang pernah digeser lalu diubah lewat Simpan biasa mendapat kabar baru dengan jam terbarunya", async () => {
  const P = "pr-geser-simpan";
  await semai(P, { pertemuan: { A_pu_1: { judul: "PU Fase 1 Kelas A" }, A_pk_1: { judul: "PK Fase 1 Kelas A" } } });
  const atur = (id, mulaiMs, selesaiMs, ubah = {}) =>
    admin.panggil("kelolaProgram", { aksi: "aturJadwal", programId: P, pertemuan: [{ id, mulaiMs, selesaiMs, ...ubah }] });
  const jumlah = async (n, nama) => assert.equal((await bacaKabar(P)).length, n, nama);

  await atur("A_pu_1", AWAL.mulai + JAM, AWAL.selesai + JAM);
  await jumlah(0, "belum pernah digeser: tanpa kabar");
  await geser(fasil, P);
  await jumlah(1, "geser menulis kabar");

  const h5 = jamWib(geserHari(HARI_INI, 5), 19);
  await atur("A_pu_1", h5, h5 + 2 * JAM);
  await jumlah(2, "Simpan biasa menulis kabar kedua");
  const kedua = (await bacaKabar(P))[1];
  const { id: idKabar, ...isiKabar } = kedua;
  assert.deepEqual(S.periksaBentukDokumen("kabar", isiKabar, idKabar), [], "bentuk kabar sah");
  assert.deepEqual([kedua.sumber, kedua.rujukan, kedua.popup, kedua.sasaran], ["jadwal", "A_pu_1", false, { peran: [], kelas: ["A"] }]);
  assert.match(kedua.judul, /^Jadwal PU Fase 1 Kelas A digeser ke .+, 19\.00 WIB$/);
  assert.match(kedua.isi, /^Jadwal Penalaran Umum kelas A, Fase 1 dipindah\.\n\n- Semula: .+, 13\.00 sampai 15\.00 WIB\n- Menjadi: \*\*.+, 19\.00 sampai 21\.00 WIB\*\*$/);
  assert.equal((await bacaPertemuan(P)).riwayatJadwal.length, 1, "riwayat hanya untuk geser dengan alasan");

  await atur("A_pu_1", h5 + JAM, h5 + 3 * JAM, { judul: "Latihan soal" });
  await jumlah(3, "jam lain lagi: kabar ketiga");
  await atur("A_pu_1", h5 + JAM, h5 + 3 * JAM);
  await admin.panggil("kelolaProgram", { aksi: "aturJadwal", programId: P, pertemuan: [{ id: "A_pu_1", judul: "Judul lain" }] });
  await atur("A_pk_1", h5, h5 + 2 * JAM);
  await jumlah(3, "jam yang sama, judul saja, dan pertemuan yang belum pernah digeser: tanpa kabar");

  await atur("A_pu_1", null, null);
  await jumlah(4, "dikosongkan: kabar");
  const kosong = (await bacaKabar(P))[3];
  assert.equal(kosong.judul, "Jadwal PU Fase 1 Kelas A menunggu waktu baru");
  assert.match(kosong.isi, /^Pertemuan Penalaran Umum kelas A, Fase 1 tidak jadi pada .+, 20\.00 sampai 22\.00 WIB\. Waktu barunya belum ditentukan\.$/);
  await atur("A_pu_1", h5, h5 + 2 * JAM);
  await jumlah(5, "diisi lagi: kabar");
  const terisi = (await bacaKabar(P))[4];
  assert.match(terisi.judul, /digeser ke .+, 19\.00 WIB$/);
  assert.ok(!terisi.isi.includes("Semula"), terisi.isi);

  const kemarin = jamWib(geserHari(HARI_INI, -1), 8);
  await atur("A_pu_1", kemarin, kemarin + 2 * JAM);
  await jumlah(6, "jam lamanya masih di depan: peserta tetap diberi tahu");
  await atur("A_pu_1", kemarin + JAM, kemarin + 3 * JAM);
  await atur("A_pu_1", null, null);
  await jumlah(6, "semua jamnya sudah lewat: tanpa kabar");
});

test("admin membetulkan jam kelas yang sudah lewat: riwayat bertambah tanpa kabar; selama salah satu jamnya di depan, kabar tetap ditulis", async () => {
  const P = "pr-geser-lewat";
  const kemarin = geserHari(HARI_INI, -1);
  const lewat = { mulai: jamWib(kemarin, 8), selesai: jamWib(kemarin, 10) };
  const depan = { mulai: jamWib(geserHari(HARI_INI, 1), 8), selesai: jamWib(geserHari(HARI_INI, 1), 10) };
  await semai(P, { pertemuan: { A_pu_1: { jadwal: lewat }, B_pu_1: { jadwal: depan }, A_pk_1: { jadwal: lewat } } });
  const rujukan = async () => (await bacaKabar(P)).map((k) => k.rujukan);

  keluaranSah(await geser(admin, P, { mulaiMs: jamWib(kemarin, 13), selesaiMs: jamWib(kemarin, 15), alasan: "Mencatat jam kelas yang sebenarnya." }));
  const p = await bacaPertemuan(P);
  assert.equal(ms(p.mulai), jamWib(kemarin, 13), "jadwal tersimpan");
  assert.equal(p.riwayatJadwal.length, 1, "riwayat tetap ditulis");
  assert.deepEqual(await rujukan(), [], "kemarin ke kemarin: tanpa kabar");

  await geser(admin, P, { pertemuanId: "B_pu_1", mulaiMs: Date.now() - 3 * JAM, selesaiMs: Date.now() - JAM, alasan: "Kelasnya sudah dimajukan tadi." });
  assert.deepEqual(await rujukan(), ["B_pu_1"], "besok ke jam yang baru lewat: peserta masih menunggu jam yang lama");
  await geser(admin, P, { pertemuanId: "A_pk_1", mulaiMs: depan.mulai + 4 * JAM, selesaiMs: depan.selesai + 4 * JAM, alasan: "Kelas kemarin diulang besok." });
  assert.deepEqual(await rujukan(), ["B_pu_1", "A_pk_1"], "kemarin ke besok");
});

// ---------------------------------------------------------------------------------------------
// Peringatan bentrok
// ---------------------------------------------------------------------------------------------

test("peringatan bentrok hanya yang melibatkan pertemuan itu (kelas sama dan orang sama), dan tidak memblokir", async () => {
  const P = "pr-geser-bentrok";
  const H5 = geserHari(HARI_INI, 5);
  await semai(P, {
    pertemuan: {
      // Kelas A pada jam baru: bentrok kelas.
      A_pk_1: { jadwal: BARU },
      // Fasilitator A_pu juga memegang B_pu: bentrok orang.
      B_pu_1: { jadwal: { mulai: BARU.mulai + JAM, selesai: BARU.selesai + JAM } },
      // Dua pertemuan lain yang saling bentrok tidak ikut dilaporkan.
      B_pk_1: { jadwal: { mulai: jamWib(H5, 8), selesai: jamWib(H5, 10) } },
      B_lbi_1: { jadwal: { mulai: jamWib(H5, 9), selesai: jamWib(H5, 11) } },
    },
  });
  const r = await geser(fasil, P);
  keluaranSah(r);
  assert.deepEqual(r.peringatan, [
    { jenis: "kelas", ids: ["A_pk_1", "A_pu_1"] },
    { jenis: "orang", ids: ["A_pu_1", "B_pu_1"], uid: fasil.uid },
  ]);
  assert.equal(ms((await bacaPertemuan(P)).mulai), BARU.mulai, "jadwal tetap tersimpan");
});

// ---------------------------------------------------------------------------------------------
// Rules: klien tetap tidak menulis jadwal; kolom yang diizinkan tetap bisa diubah walau ada riwayat
// ---------------------------------------------------------------------------------------------

test("rules: fasilitator dan admin tetap bisa mengubah catatan dan rekaman pertemuan yang punya riwayat; jadwal dan riwayat tidak", async () => {
  const P = "pr-geser-rules";
  await semai(P);
  await geser(fasil, P);
  const ref = (pelaku) => doc(pelaku.db, `program/${P}/pertemuan/A_pu_1`);
  const kolom = (pelaku, o) => ({ diperbarui: serverTimestamp(), diperbaruiOleh: pelaku.uid, ...o });

  await updateDoc(ref(fasil), kolom(fasil, { catatan: "Bawa kalkulator.", linkRekaman: "https://youtu.be/abc123" }));
  await updateDoc(ref(admin), kolom(admin, { judul: "Judul baru", catatan: "Catatan admin." }));
  const p = await bacaPertemuan(P);
  assert.equal(p.catatan, "Catatan admin.");
  assert.equal(p.riwayatJadwal.length, 1, "riwayat tetap");

  const terlarang = [
    ["riwayat dikosongkan", { riwayatJadwal: [] }],
    ["riwayat diubah", { riwayatJadwal: [{ ...entriRiwayat(0), alasan: "Diubah klien." }] }],
    ["mulai diubah", { mulai: ts(BARU.mulai + JAM), selesai: ts(BARU.selesai + JAM) }],
  ];
  for (const [nama, o] of terlarang) {
    for (const pelaku of [fasil, admin]) {
      await diTolak(updateDoc(ref(pelaku), kolom(pelaku, o)), "permission-denied", undefined, `${nama} (${pelaku.nama})`);
    }
  }
  // Peserta tetap hanya membaca (dan melihat alasan).
  await diTolak(updateDoc(ref(peserta), kolom(peserta, { catatan: "x" })), "permission-denied", undefined, "peserta menulis");
  assert.deepEqual((await bacaPertemuan(P)).riwayatJadwal, p.riwayatJadwal);
});

// ---------------------------------------------------------------------------------------------
// salin
// ---------------------------------------------------------------------------------------------

test("salin: jadwal ikut digeser, riwayat geser tidak disalin", async () => {
  const P = "pr-geser-salin";
  await semai(P);
  await geser(fasil, P);
  const { programId } = await admin.panggil("kelolaProgram", {
    aksi: "salin",
    sumberId: P,
    judul: "Salinan geser jadwal",
    mulaiFase1Baru: geserHari(FASE[0].mulai, 7),
  });
  const baru = await bacaPertemuan(programId);
  assert.equal(ms(baru.mulai), BARU.mulai + 7 * HARI, "jadwal ikut digeser 7 hari");
  assert.equal(Object.hasOwn(baru, "riwayatJadwal"), false, "riwayat tidak disalin");
  assert.equal(baru.diperbaruiOleh, admin.uid);
});
