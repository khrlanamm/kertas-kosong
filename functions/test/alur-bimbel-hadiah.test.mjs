// Tes alur kampanye poin (hadiah) di emulator (kontrak bagian 3, 4.10, 4.11a, 4.11b, 8.6, A-112): `kelolaPresensi.{kampanyeSimpan,
// hadiahAtur, kampanyeBatal}`, kolom skor `hadiah`, dan kerja samanya dengan koreksi, bonus, hapus hadir, dan `hitungUlangSkor`.
// Data awal disemai langsung (rules mati); operasi lewat callable asli. Jalankan lewat `npm run test:emulator`.
import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { doc, Timestamp, writeBatch } from "firebase/firestore";
import { buatKlien, tutupKlien } from "./bantu.mjs";
import { PROYEK, fixtureSah, galatDari as galatMentah, siapkanAlur } from "./bantu-alur-bimbel.mjs";

const S = await import("../lib/bimbel/skema.js");

const MENIT = 60_000;
const HARI = 24 * 60 * MENIT;
const ts = (milidetik) => Timestamp.fromMillis(milidetik);
const ms = (v) => (v !== null && typeof v === "object" && typeof v.toMillis === "function" ? v.toMillis() : v);
const MSG_ADMIN = "Hanya admin yang boleh melakukan ini.";
const MSG_VERIFIKASI = "Verifikasi email kamu terlebih dahulu.";
const MSG_TIDAK_ADA = "Kampanye tidak ditemukan.";
const MSG_DIBATALKAN = "Kampanye ini sudah dibatalkan.";
const MSG_JUDUL = "Judul kampanye minimal 3 karakter.";
const ALASAN_BUKAN = "Bukan peserta yang diterima di program ini.";

/** `{code, message}` galat sebuah janji (atau null), tanpa akhiran " [status]" dari klien Functions. */
const galatDari = async (janji) => {
  const g = await galatMentah(janji);
  return g === null ? null : { ...g, message: g.message.replace(/ \[\d{3}\]$/, "") };
};

let alur;
let admin;
let admin2;
let fasil;
let tentor;
let biasa;
let belumVerifikasi;
let tamu;
const klienLain = [];

before(async () => {
  alur = await siapkanAlur();
  admin = await alur.akun("hadiah-admin", { admin: true });
  admin2 = await alur.akun("hadiah-admin2", { admin: true });
  fasil = await alur.akun("hadiah-fasil");
  tentor = await alur.akun("hadiah-tentor");
  biasa = await alur.akun("hadiah-biasa");
  belumVerifikasi = await alur.akun("hadiah-belum", { terverifikasi: false });
  tamu = buatKlien(PROYEK, "hadiah-tamu", klienLain);
});

after(async () => {
  await tutupKlien(klienLain);
  await alur?.bersihkan();
});

// ---------------------------------------------------------------------------------------------
// Penyemaian data (rules mati)
// ---------------------------------------------------------------------------------------------

async function tulis(daftar) {
  await alur.seed(async (db) => {
    for (let i = 0; i < daftar.length; i += 300) {
      const batch = writeBatch(db);
      for (const [jalur, data] of daftar.slice(i, i + 300)) batch.set(doc(db, jalur), data);
      await batch.commit();
    }
  });
}

const PROGRAM_FIXTURE = fixtureSah("program", "bimbel lengkap 7 mapel 2 kelas 3 fase").data;
const dokProgram = (ubah = {}) => ({ ...PROGRAM_FIXTURE, status: "terbit", uji: false, ...ubah });

function dokPertemuan(id) {
  const [kelas, mapel, fase] = id.split("_");
  const sekarang = Date.now();
  return {
    ...fixtureSah("pertemuan", "terjadwal dua jam").data,
    kelas,
    mapel,
    fase: Number(fase),
    judul: `Pertemuan ${id}`,
    mulai: ts(sekarang - 10 * MENIT),
    selesai: ts(sekarang + 80 * MENIT),
  };
}

function dokSlot(slotId, { tentor: t = [], fasilitator: f = [] } = {}) {
  const [kelas, mapel] = slotId.split("_");
  const anggota = (u) => ({ uid: u, nama: `Nama ${u}` });
  return { kelas, mapel, tentor: t.map(anggota), tentorUid: [...t], fasilitator: f.map(anggota), fasilitatorUid: [...f], diperbarui: ts(Date.now()) };
}

const dokKeanggotaan = (uid, o) => {
  const { programId, peran = "peserta", status = "diterima", kelas = "A", nama = "Siti Aminah" } = o;
  const waktu = ts(Date.now() - HARI);
  return { uid, programId, peran, status, kelas: peran === "peserta" ? kelas : null, mapel: [], nama, dibuat: waktu, diperbarui: waktu };
};

function dokAbsen(pid, { uid, pertemuanId = "A_pu_1", poinDasar = 10, poinBonus = 0 }) {
  const [kelasPertemuan, mapel, fase] = pertemuanId.split("_");
  return {
    uid,
    programId: pid,
    pertemuanId,
    mapel,
    fase: Number(fase),
    kelasAsal: kelasPertemuan,
    kelasPertemuan,
    lintasKelas: false,
    waktu: ts(Date.now() - HARI),
    poinDasar,
    poinBonus,
  };
}

const dokKoreksi = (uid, delta) => ({ uid, delta, alasan: "Koreksi contoh", olehUid: null, waktu: ts(Date.now() - HARI) });
const dokAbstrak = (uid, pertemuanId, poin) => ({
  uid,
  pertemuanId,
  teks: "Ringkasan pertemuan dengan kata-kata sendiri. ".repeat(4),
  tautan: "",
  status: "diterima",
  catatan: "",
  poin,
  dibuat: ts(Date.now() - HARI),
  ditinjauOlehUid: null,
  ditinjauPada: null,
});
const dokKampanye = (o = {}) => ({
  judul: "Juara Tryout Lama",
  keterangan: "",
  status: "aktif",
  sumber: null,
  jumlahPenerima: 0,
  totalPoin: 0,
  dibuat: ts(Date.now() - HARI),
  dibuatOlehUid: null,
  diperbarui: ts(Date.now() - HARI),
  diperbaruiOlehUid: null,
  ...o,
});
const dokHadiah = (uid, kampanyeId, poin, judul = "Juara Tryout Lama") => ({
  uid,
  kampanyeId,
  judul,
  catatan: "",
  poin,
  olehUid: null,
  waktu: ts(Date.now() - HARI),
  diperbarui: ts(Date.now() - HARI),
});
const dokSkor = (uid, o = {}) => ({ uid, nama: "Siti A.", kelas: "A", poin: 0, hadir: 0, lintas: 0, bonus: 0, abstrak: 0, hadiah: 0, koreksi: 0, diperbarui: ts(Date.now() - HARI), ...o });

/** Hitungan skor dari dokumen sumber, dengan aritmetika polos (bukan kode yang diuji). */
function hitungSkorTes(absen, koreksi, abstrak, hadiah) {
  const dasar = absen.reduce((j, a) => j + a.poinDasar, 0);
  const bonus = absen.reduce((j, a) => j + (a.poinBonus ?? 0), 0);
  const ab = abstrak.filter((x) => x.status === "diterima").reduce((j, x) => j + x.poin, 0);
  const ko = koreksi.reduce((j, k) => j + k.delta, 0);
  const ha = hadiah.reduce((j, h) => j + h.poin, 0);
  return { hadir: absen.length, lintas: absen.filter((a) => a.lintasKelas).length, bonus, abstrak: ab, hadiah: ha, koreksi: ko, poin: dasar + bonus + ab + ha + ko };
}

/**
 * Semai satu program. `peserta`: `{uid, kelas?, status?, peran?, nama?, anggota?}`. `kampanye`: `{id: ubahan}`; `hadiah`:
 * `[{uid, kampanyeId, poin}]` (penghitung kampanye diisi dari sini). Skor dibuat konsisten dari semua sumber untuk peserta
 * diterima yang punya sumber, kecuali `skor` memberi dokumennya (null = tanpa skor).
 */
async function semai(pid, { program = {}, peserta = [], absen = [], koreksi = [], abstrak = [], kampanye = {}, hadiah = [], skor = {}, seminar = false } = {}) {
  const dasar = seminar ? fixtureSah("program", "seminar lama dengan kuota besar").data : dokProgram();
  const daftar = [[`program/${pid}`, { ...dasar, ...program }]];
  daftar.push([`program/${pid}/slot/A_pu`, dokSlot("A_pu", { tentor: [tentor.uid], fasilitator: [fasil.uid] })]);
  daftar.push([`program/${pid}/pertemuan/A_pu_1`, dokPertemuan("A_pu_1")], [`program/${pid}/pertemuan/A_pu_2`, dokPertemuan("A_pu_2")]);
  for (const p of peserta) if (p.anggota !== false) daftar.push([`keanggotaan/${p.uid}`, dokKeanggotaan(p.uid, { programId: pid, ...p })]);
  for (const a of absen) daftar.push([`program/${pid}/absen/${a.pertemuanId ?? "A_pu_1"}_${a.uid}`, dokAbsen(pid, a)]);
  koreksi.forEach((k, i) => daftar.push([`program/${pid}/koreksi/k-${k.uid}-${i}`, dokKoreksi(k.uid, k.delta)]));
  for (const a of abstrak) daftar.push([`program/${pid}/abstrak/${a.pertemuanId}_${a.uid}`, dokAbstrak(a.uid, a.pertemuanId, a.poin)]);
  for (const [id, o] of Object.entries(kampanye)) {
    const milik = hadiah.filter((h) => h.kampanyeId === id);
    daftar.push([`program/${pid}/kampanye/${id}`, dokKampanye({ jumlahPenerima: milik.length, totalPoin: milik.reduce((j, h) => j + h.poin, 0), ...o })]);
  }
  for (const h of hadiah) daftar.push([`program/${pid}/hadiah/${h.kampanyeId}_${h.uid}`, dokHadiah(h.uid, h.kampanyeId, h.poin, kampanye[h.kampanyeId]?.judul)]);

  const uids = new Set([...absen, ...koreksi, ...abstrak, ...hadiah].map((x) => x.uid));
  for (const uid of uids) {
    if (Object.hasOwn(skor, uid)) continue;
    const p = peserta.find((x) => x.uid === uid);
    if (p === undefined || (p.status ?? "diterima") !== "diterima" || (p.peran ?? "peserta") !== "peserta" || p.anggota === false) continue;
    const hitung = hitungSkorTes(
      absen.filter((a) => a.uid === uid).map((a) => dokAbsen(pid, a)),
      koreksi.filter((k) => k.uid === uid),
      abstrak.filter((a) => a.uid === uid).map((a) => ({ ...a, status: "diterima" })),
      hadiah.filter((h) => h.uid === uid),
    );
    daftar.push([`program/${pid}/skor/${uid}`, dokSkor(uid, { ...hitung, nama: S.namaTampil(p.nama ?? "Siti Aminah", "singkat"), kelas: p.kelas ?? "A" })]);
  }
  for (const [uid, o] of Object.entries(skor)) if (o !== null) daftar.push([`program/${pid}/skor/${uid}`, o]);
  await tulis(daftar);
}

// ---------------------------------------------------------------------------------------------
// Pembacaan keadaan dan pemeriksaan
// ---------------------------------------------------------------------------------------------

const indeks = (daftar) => Object.fromEntries(daftar.map(({ id, ...d }) => [id, d]));
const keadaan = async (pid) => ({
  kampanye: indeks(await alur.bacaKoleksi(`program/${pid}/kampanye`)),
  hadiah: indeks(await alur.bacaKoleksi(`program/${pid}/hadiah`)),
  skor: indeks(await alur.bacaKoleksi(`program/${pid}/skor`)),
});

const KOLOM_HITUNG = ["hadir", "lintas", "bonus", "abstrak", "hadiah", "koreksi", "poin"];
const hitungan = (skor) => Object.fromEntries(KOLOM_HITUNG.map((k) => [k, skor[k]]));

/** Skor sama dengan hitungan dari semua sumbernya (absen, koreksi, abstrak diterima, hadiah) dan berbentuk sah. */
async function periksaSkorKonsisten(pid, uid) {
  const milik = async (k) => (await alur.bacaKoleksi(`program/${pid}/${k}`)).filter((d) => d.uid === uid);
  const harapan = hitungSkorTes(await milik("absen"), await milik("koreksi"), await milik("abstrak"), await milik("hadiah"));
  const skor = await alur.baca(`program/${pid}/skor/${uid}`);
  assert.notEqual(skor, undefined, `${uid}: skor ada`);
  assert.deepEqual(hitungan(skor), harapan, `${uid}: skor sama dengan hitungan dari sumber`);
  assert.deepEqual(S.periksaBentukDokumen("skor", skor, uid), [], `${uid}: bentuk skor sah`);
  return harapan;
}

/** Penghitung kampanye sama dengan dokumen hadiahnya. */
async function periksaKampanyeKonsisten(pid, id) {
  const hadiah = (await alur.bacaKoleksi(`program/${pid}/hadiah`)).filter((h) => h.kampanyeId === id);
  const k = await alur.baca(`program/${pid}/kampanye/${id}`);
  assert.equal(k.jumlahPenerima, hadiah.length, `${id}: jumlahPenerima`);
  assert.equal(k.totalPoin, hadiah.reduce((j, h) => j + h.poin, 0), `${id}: totalPoin`);
  assert.deepEqual(S.periksaBentukDokumen("kampanye", k, id), [], `${id}: bentuk kampanye sah`);
  for (const { id: idDok, ...h } of hadiah) assert.deepEqual(S.periksaBentukDokumen("hadiah", h, idDok), [], `${idDok}: bentuk hadiah sah`);
}

// ---------------------------------------------------------------------------------------------
// Pemanggilan
// ---------------------------------------------------------------------------------------------

const kelola = (pelaku, data) => pelaku.panggil("kelolaPresensi", data);
const simpan = (pelaku, pid, idKampanye, judul, o = {}) => kelola(pelaku, { aksi: "kampanyeSimpan", programId: pid, idKampanye, judul, keterangan: "", ...o });
const atur = (pelaku, pid, idKampanye, daftar) => kelola(pelaku, { aksi: "hadiahAtur", programId: pid, idKampanye, daftar: daftar.map((b) => ({ catatan: "", ...b })) });
const batal = (pelaku, pid, idKampanye) => kelola(pelaku, { aksi: "kampanyeBatal", programId: pid, idKampanye });
const keluaranSah = (aksi, r) => assert.deepEqual(S.periksaKeluaran("kelolaPresensi", r, aksi), [], `keluaran ${aksi} sesuai skema`);
const diTolak = async (janji, kode, pesan, nama) => {
  const g = await galatDari(janji);
  assert.equal(g?.code, kode, `${nama}: kode (pesan: ${g?.message})`);
  if (pesan !== undefined) assert.equal(g.message, pesan, `${nama}: pesan`);
};

// ---------------------------------------------------------------------------------------------
// Gerbang dan validasi
// ---------------------------------------------------------------------------------------------

test("gerbang: ketiga aksi kampanye hanya admin (fasilitator dan tentor slot pun ditolak); admin diperiksa sebelum bentuk masukan", async () => {
  const P = "pr-hadiah-gerbang";
  await semai(P, { peserta: [{ uid: "hg1" }], kampanye: { "kam-g": {} }, hadiah: [{ uid: "hg1", kampanyeId: "kam-g", poin: 5 }] });
  const awal = await keadaan(P);
  const masukan = [
    { aksi: "kampanyeSimpan", programId: P, idKampanye: "kam-g", judul: "Judul baru", keterangan: "" },
    { aksi: "hadiahAtur", programId: P, idKampanye: "kam-g", daftar: [{ uid: "hg1", poin: 50, catatan: "" }] },
    { aksi: "kampanyeBatal", programId: P, idKampanye: "kam-g" },
    { aksi: "hadiahAtur", programId: "../x" },
  ];
  for (const m of masukan) {
    for (const [nama, pelaku] of [["akun biasa", biasa], ["fasilitator slot", fasil], ["tentor slot", tentor]]) {
      await diTolak(kelola(pelaku, m), "permission-denied", MSG_ADMIN, `${m.aksi}: ${nama}`);
    }
    await diTolak(kelola(belumVerifikasi, m), "failed-precondition", MSG_VERIFIKASI, `${m.aksi}: belum verifikasi`);
    await diTolak(kelola(tamu, m), "unauthenticated", undefined, `${m.aksi}: tamu`);
  }
  assert.deepEqual(await keadaan(P), awal, "tidak ada yang berubah");
});

test("validasi: bentuk tak sah, judul pendek setelah dipangkas, program bukan bimbel atau tidak ada, dan kampanye tidak ada", async () => {
  const P = "pr-hadiah-valid";
  await semai(P, { peserta: [{ uid: "hv1" }], kampanye: { "kam-v": {} } });
  const awal = await keadaan(P);
  const banyak = Array.from({ length: 101 }, (_, i) => ({ uid: `x${i}`, poin: 1 }));
  const salah = [
    ["judul 2 karakter setelah dipangkas", () => simpan(admin, P, "kam-baru", "  ab  "), MSG_JUDUL],
    ["judul 101 karakter", () => simpan(admin, P, "kam-baru", "j".repeat(101))],
    ["keterangan 501 karakter", () => simpan(admin, P, "kam-baru", "Juara", { keterangan: "k".repeat(501) })],
    ["id kampanye memuat garis bawah", () => simpan(admin, P, "kam_baru", "Juara")],
    ["sumber tanpa judul tryout", () => simpan(admin, P, "kam-baru", "Juara", { sumber: { ujianId: "u1" } })],
    ["poin 1001", () => atur(admin, P, "kam-v", [{ uid: "hv1", poin: 1001 }])],
    ["poin negatif", () => atur(admin, P, "kam-v", [{ uid: "hv1", poin: -1 }])],
    ["poin desimal", () => atur(admin, P, "kam-v", [{ uid: "hv1", poin: 1.5 }])],
    ["catatan 101 karakter", () => atur(admin, P, "kam-v", [{ uid: "hv1", poin: 5, catatan: "c".repeat(101) }])],
    ["daftar kosong", () => atur(admin, P, "kam-v", [])],
    ["daftar 101", () => atur(admin, P, "kam-v", banyak)],
    ["uid kembar", () => atur(admin, P, "kam-v", [{ uid: "hv1", poin: 5 }, { uid: "hv1", poin: 6 }])],
  ];
  // Janji dibuat satu per satu (bukan sekaligus) supaya penolakan tidak menjadi galat tak tertangani sebelum ditunggu.
  for (const [nama, panggil, pesan] of salah) await diTolak(panggil(), "invalid-argument", pesan, nama);

  await diTolak(atur(admin, P, "kam-tidak-ada", [{ uid: "hv1", poin: 5 }]), "not-found", MSG_TIDAK_ADA, "hadiahAtur kampanye tidak ada");
  await diTolak(batal(admin, P, "kam-tidak-ada"), "not-found", MSG_TIDAK_ADA, "kampanyeBatal kampanye tidak ada");
  await diTolak(simpan(admin, "pr-tidak-ada", "kam-1", "Juara"), "not-found", "Program tidak ditemukan.", "program tidak ada");
  const SEM = "pr-hadiah-seminar";
  await semai(SEM, { seminar: true });
  await diTolak(simpan(admin, SEM, "kam-1", "Juara"), "failed-precondition", "Fitur ini hanya untuk program bimbel.", "program seminar");
  const HAPUS = "pr-hadiah-dihapus";
  await semai(HAPUS, { program: { status: "dihapus" } });
  await diTolak(simpan(admin, HAPUS, "kam-1", "Juara"), "failed-precondition", "Program sedang dihapus.", "program sedang dihapus");
  assert.deepEqual(await keadaan(P), awal, "tidak ada yang berubah");
});

// ---------------------------------------------------------------------------------------------
// Alur utama
// ---------------------------------------------------------------------------------------------

test("kampanye: buat, beri hadiah ke peserta diterima, lewati yang bukan, kirim ulang tanpa perubahan, ubah nilai dan catatan, keluarkan", async () => {
  const P = "pr-hadiah-alur";
  await semai(P, {
    program: { status: "selesai" }, // program yang sudah selesai tetap boleh (sama dengan koreksi)
    peserta: [
      { uid: "ha1" },
      { uid: "ha2", nama: "Muhammad Rizky Pratama", kelas: "B" },
      { uid: "ha3" },
      { uid: "ha-menunggu", status: "menunggu" },
      { uid: "ha-tentor", peran: "tentor" },
    ],
    absen: [{ uid: "ha1", poinBonus: 2 }],
    koreksi: [{ uid: "ha1", delta: 3 }],
  });

  const sebelum = Date.now();
  const r = await simpan(admin, P, "kam-akbar-1", "  Juara Tryout Akbar 1  ", { keterangan: " Tiga besar ", sumber: { ujianId: "ujian-1", judulUjian: "Tryout Akbar 1" } });
  keluaranSah("kampanyeSimpan", r);
  assert.deepEqual(r, { dibuat: true });
  const k = await alur.baca(`program/${P}/kampanye/kam-akbar-1`);
  assert.deepEqual(
    { ...k, dibuat: undefined, diperbarui: undefined },
    {
      judul: "Juara Tryout Akbar 1",
      keterangan: "Tiga besar",
      status: "aktif",
      sumber: { ujianId: "ujian-1", judulUjian: "Tryout Akbar 1" },
      jumlahPenerima: 0,
      totalPoin: 0,
      dibuat: undefined,
      dibuatOlehUid: admin.uid,
      diperbarui: undefined,
      diperbaruiOlehUid: admin.uid,
    },
  );
  assert.ok(ms(k.dibuat) >= sebelum - 5000, "waktu dari jam server");
  // Kirim ulang isi sama (mis. klien mengulang karena jaringan): tidak membuat ulang dan tidak menulis.
  assert.deepEqual(await simpan(admin2, P, "kam-akbar-1", "Juara Tryout Akbar 1", { keterangan: "Tiga besar" }), { dibuat: false });
  assert.deepEqual(await alur.baca(`program/${P}/kampanye/kam-akbar-1`), k, "kampanye tidak berubah");

  const r2 = await atur(admin, P, "kam-akbar-1", [
    { uid: "ha1", poin: 50, catatan: " Peringkat 1 " },
    { uid: "ha2", poin: 30, catatan: "Peringkat 2" },
    { uid: "ha3", poin: 20 },
    { uid: "ha-menunggu", poin: 10 },
    { uid: "ha-tentor", poin: 10 },
    { uid: "ha-orang-lain", poin: 10 },
    { uid: "ha-nol", poin: 0 },
  ]);
  keluaranSah("hadiahAtur", r2);
  assert.deepEqual(r2, {
    diperbarui: 3,
    dilewati: [
      { uid: "ha-menunggu", alasan: ALASAN_BUKAN },
      { uid: "ha-tentor", alasan: ALASAN_BUKAN },
      { uid: "ha-orang-lain", alasan: ALASAN_BUKAN },
    ],
  });
  const h1 = await alur.baca(`program/${P}/hadiah/kam-akbar-1_ha1`);
  assert.deepEqual(
    { ...h1, waktu: undefined, diperbarui: undefined },
    { uid: "ha1", kampanyeId: "kam-akbar-1", judul: "Juara Tryout Akbar 1", catatan: "Peringkat 1", poin: 50, olehUid: admin.uid, waktu: undefined, diperbarui: undefined },
  );
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/ha1`)), { hadir: 1, lintas: 0, bonus: 2, abstrak: 0, hadiah: 50, koreksi: 3, poin: 10 + 2 + 3 + 50 });
  // Peserta tanpa skor: skor dibuat dengan nama tampil dan kelas dari keanggotaan.
  const s2 = await alur.baca(`program/${P}/skor/ha2`);
  assert.deepEqual({ ...s2, diperbarui: undefined }, { uid: "ha2", nama: "Muhammad R.", kelas: "B", poin: 30, hadir: 0, lintas: 0, bonus: 0, abstrak: 0, hadiah: 30, koreksi: 0, diperbarui: undefined });
  for (const uid of ["ha-menunggu", "ha-tentor", "ha-orang-lain", "ha-nol"]) {
    assert.equal(await alur.baca(`program/${P}/hadiah/kam-akbar-1_${uid}`), undefined, `${uid}: tidak menerima`);
    assert.equal(await alur.baca(`program/${P}/skor/${uid}`), undefined, `${uid}: tanpa skor`);
  }
  for (const uid of ["ha1", "ha2", "ha3"]) await periksaSkorKonsisten(P, uid);
  await periksaKampanyeKonsisten(P, "kam-akbar-1");
  assert.equal((await alur.baca(`program/${P}/kampanye/kam-akbar-1`)).totalPoin, 100);

  // Kirim ulang daftar yang sama: idempoten.
  const awal = await keadaan(P);
  assert.deepEqual(await atur(admin, P, "kam-akbar-1", [{ uid: "ha1", poin: 50, catatan: "Peringkat 1" }, { uid: "ha2", poin: 30, catatan: "Peringkat 2" }]), { diperbarui: 0, dilewati: [] });
  assert.deepEqual(await keadaan(P), awal, "tidak ada yang berubah");

  // Ubah nilai, ubah catatan saja, dan keluarkan.
  assert.deepEqual(await atur(admin2, P, "kam-akbar-1", [{ uid: "ha1", poin: 20, catatan: "Peringkat 1" }, { uid: "ha2", poin: 30, catatan: "Juara 2" }, { uid: "ha3", poin: 0 }]), { diperbarui: 3, dilewati: [] });
  assert.equal((await alur.baca(`program/${P}/hadiah/kam-akbar-1_ha1`)).poin, 20);
  assert.equal((await alur.baca(`program/${P}/hadiah/kam-akbar-1_ha1`)).olehUid, admin2.uid);
  assert.equal((await alur.baca(`program/${P}/hadiah/kam-akbar-1_ha2`)).catatan, "Juara 2");
  assert.equal(await alur.baca(`program/${P}/hadiah/kam-akbar-1_ha3`), undefined, "ha3 dikeluarkan");
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/ha3`)), { hadir: 0, lintas: 0, bonus: 0, abstrak: 0, hadiah: 0, koreksi: 0, poin: 0 });
  for (const uid of ["ha1", "ha2", "ha3"]) await periksaSkorKonsisten(P, uid);
  await periksaKampanyeKonsisten(P, "kam-akbar-1");
  const akhir = await alur.baca(`program/${P}/kampanye/kam-akbar-1`);
  assert.deepEqual([akhir.jumlahPenerima, akhir.totalPoin, akhir.diperbaruiOlehUid], [2, 50, admin2.uid]);
});

test("kampanyeSimpan: ganti judul menyalin judul ke semua hadiah; keterangan dan sumber diubah; sumber yang tidak dikirim dibiarkan", async () => {
  const P = "pr-hadiah-judul";
  await semai(P, {
    peserta: [{ uid: "hj1" }, { uid: "hj2" }],
    kampanye: { "kam-j": { judul: "Judul Lama", sumber: { ujianId: "u1", judulUjian: "TO 1" } }, "kam-lain": { judul: "Kampanye Lain" } },
    hadiah: [
      { uid: "hj1", kampanyeId: "kam-j", poin: 10 },
      { uid: "hj2", kampanyeId: "kam-j", poin: 5 },
      { uid: "hj1", kampanyeId: "kam-lain", poin: 7 },
    ],
  });
  assert.deepEqual(await simpan(admin2, P, "kam-j", "Judul Baru", { keterangan: "Dipakai untuk TO 1" }), { dibuat: false });
  const k = await alur.baca(`program/${P}/kampanye/kam-j`);
  assert.deepEqual([k.judul, k.keterangan, k.sumber, k.diperbaruiOlehUid, k.dibuatOlehUid], ["Judul Baru", "Dipakai untuk TO 1", { ujianId: "u1", judulUjian: "TO 1" }, admin2.uid, null]);
  for (const uid of ["hj1", "hj2"]) assert.equal((await alur.baca(`program/${P}/hadiah/kam-j_${uid}`)).judul, "Judul Baru");
  assert.equal((await alur.baca(`program/${P}/hadiah/kam-lain_hj1`)).judul, "Kampanye Lain", "kampanye lain tidak tersentuh");
  assert.deepEqual(await simpan(admin, P, "kam-j", "Judul Baru", { keterangan: "Dipakai untuk TO 1", sumber: null }), { dibuat: false });
  assert.equal((await alur.baca(`program/${P}/kampanye/kam-j`)).sumber, null);
  // Penghitung dan skor tidak tersentuh oleh perubahan judul.
  await periksaKampanyeKonsisten(P, "kam-j");
  for (const uid of ["hj1", "hj2"]) await periksaSkorKonsisten(P, uid);
});

test("kampanyeBatal: semua hadiah ditarik dan skor kembali; kampanye final (atur dan simpan ditolak); panggilan ulang aman; kampanye lain utuh", async () => {
  const P = "pr-hadiah-batal";
  await semai(P, {
    peserta: [{ uid: "hb1" }, { uid: "hb2" }, { uid: "hb3" }],
    absen: [{ uid: "hb1" }],
    kampanye: { "kam-b": {}, "kam-tetap": {} },
    hadiah: [
      { uid: "hb1", kampanyeId: "kam-b", poin: 40 },
      { uid: "hb2", kampanyeId: "kam-b", poin: 25 },
      { uid: "hb3", kampanyeId: "kam-b", poin: 5 },
      { uid: "hb1", kampanyeId: "kam-tetap", poin: 7 },
    ],
    // Skor hb3 rusak: dibangun ulang dari sumbernya saat hadiahnya ditarik.
    skor: { hb3: dokSkor("hb3", { poin: "rusak" }) },
  });
  const r = await batal(admin, P, "kam-b");
  keluaranSah("kampanyeBatal", r);
  assert.deepEqual(r, { ditarik: 3, selesai: true });
  const k = await alur.baca(`program/${P}/kampanye/kam-b`);
  assert.deepEqual([k.status, k.jumlahPenerima, k.totalPoin, k.diperbaruiOlehUid], ["dibatalkan", 0, 0, admin.uid]);
  assert.deepEqual((await alur.bacaKoleksi(`program/${P}/hadiah`)).map((h) => h.id), ["kam-tetap_hb1"]);
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/hb1`)), { hadir: 1, lintas: 0, bonus: 0, abstrak: 0, hadiah: 7, koreksi: 0, poin: 17 });
  for (const uid of ["hb1", "hb2", "hb3"]) await periksaSkorKonsisten(P, uid);
  await periksaKampanyeKonsisten(P, "kam-tetap");

  const awal = await keadaan(P);
  await diTolak(atur(admin, P, "kam-b", [{ uid: "hb1", poin: 10 }]), "failed-precondition", MSG_DIBATALKAN, "hadiahAtur sesudah batal");
  await diTolak(simpan(admin, P, "kam-b", "Judul baru"), "failed-precondition", MSG_DIBATALKAN, "kampanyeSimpan sesudah batal");
  assert.deepEqual(await batal(admin2, P, "kam-b"), { ditarik: 0, selesai: true }, "panggilan ulang");
  const sesudah = await keadaan(P);
  assert.equal(sesudah.kampanye["kam-b"].diperbaruiOlehUid, admin.uid, "batal ulang tidak menulis kampanye");
  assert.deepEqual(sesudah, awal, "tidak ada yang berubah");
});

test("kampanyeBatal melanjutkan penarikan yang tertinggal pada kampanye yang sudah dibatalkan", async () => {
  const P = "pr-hadiah-batal-sisa";
  await semai(P, {
    peserta: [{ uid: "hs1" }, { uid: "hs2" }],
    kampanye: { "kam-s": { status: "dibatalkan" } },
    hadiah: [{ uid: "hs1", kampanyeId: "kam-s", poin: 9 }, { uid: "hs2", kampanyeId: "kam-s", poin: 4 }],
  });
  assert.deepEqual(await batal(admin, P, "kam-s"), { ditarik: 2, selesai: true });
  for (const uid of ["hs1", "hs2"]) assert.equal((await periksaSkorKonsisten(P, uid)).hadiah, 0);
  await periksaKampanyeKonsisten(P, "kam-s");
});

test("kampanyeBatal menolkan penghitung yang sudah melenceng: penerimanya pernah keluar program sebelum penghitungnya ikut berkurang (A-225)", async () => {
  const P = "pr-hadiah-batal-melenceng";
  await semai(P, {
    peserta: [{ uid: "hm1" }],
    // Penghitung lama masih memuat orang yang hadiahnya sudah dihapus.
    kampanye: { "kam-m": { jumlahPenerima: 2, totalPoin: 80 }, "kam-kosong": { status: "dibatalkan", jumlahPenerima: 1, totalPoin: 30 } },
    hadiah: [{ uid: "hm1", kampanyeId: "kam-m", poin: 30 }],
  });
  assert.deepEqual(await batal(admin, P, "kam-m"), { ditarik: 1, selesai: true });
  await periksaKampanyeKonsisten(P, "kam-m");
  assert.deepEqual(await batal(admin, P, "kam-kosong"), { ditarik: 0, selesai: true }, "kampanye yang sudah dibatalkan");
  await periksaKampanyeKonsisten(P, "kam-kosong");
});

// ---------------------------------------------------------------------------------------------
// Kerja sama dengan sumber poin lain
// ---------------------------------------------------------------------------------------------

test("skor lama tanpa kolom hadiah dibaca 0: hadiah, koreksi, dan bonus bertahap menulis kolom itu; skor rusak dibangun ulang dengan hadiah kampanye lain", async () => {
  const P = "pr-hadiah-lama";
  const { hadiah: _, ...skorLama } = dokSkor("hl1", { poin: 13, hadir: 1, koreksi: 3 });
  await semai(P, {
    peserta: [{ uid: "hl1" }, { uid: "hl2" }, { uid: "hl3" }],
    absen: [{ uid: "hl1" }, { uid: "hl2" }],
    koreksi: [{ uid: "hl1", delta: 3 }],
    abstrak: [{ uid: "hl2", pertemuanId: "A_pu_2", poin: 5 }],
    kampanye: { "kam-lama": {}, "kam-baru": {} },
    hadiah: [{ uid: "hl2", kampanyeId: "kam-lama", poin: 11 }],
    skor: { hl1: skorLama, hl2: dokSkor("hl2", { poin: "rusak", hadir: 1 }), hl3: (() => { const { hadiah: __, ...s } = dokSkor("hl3"); return s; })() },
  });
  assert.equal("hadiah" in (await alur.baca(`program/${P}/skor/hl1`)), false, "prasyarat: skor lama tanpa hadiah");

  // hl1: skor lama dinaikkan bertahap. hl2: skor rusak, dibangun ulang termasuk hadiah kampanye lain dan abstrak.
  assert.deepEqual(await atur(admin, P, "kam-baru", [{ uid: "hl1", poin: 30 }, { uid: "hl2", poin: 6 }]), { diperbarui: 2, dilewati: [] });
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/hl1`)), { hadir: 1, lintas: 0, bonus: 0, abstrak: 0, hadiah: 30, koreksi: 3, poin: 43 });
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/hl2`)), { hadir: 1, lintas: 0, bonus: 0, abstrak: 5, hadiah: 17, koreksi: 0, poin: 32 });

  // Koreksi pada skor lama tanpa hadiah menulis hadiah 0 (bukan menganggapnya rusak).
  await kelola(admin, { aksi: "koreksi", programId: P, uid: "hl3", delta: 4, alasan: "Poin kegiatan", idKoreksi: "k-hl3" });
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/hl3`)), { hadir: 0, lintas: 0, bonus: 0, abstrak: 0, hadiah: 0, koreksi: 4, poin: 4 });

  // Bonus dan hapus hadir (admin) tetap menjaga hadiah.
  await kelola(admin, { aksi: "bonus", programId: P, pertemuanId: "A_pu_1", daftar: [{ uid: "hl1", bonus: 2 }] });
  assert.equal((await periksaSkorKonsisten(P, "hl1")).poin, 45);
  await kelola(admin, { aksi: "hapusHadir", programId: P, pertemuanId: "A_pu_1", uid: "hl1" });
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/hl1`)), { hadir: 0, lintas: 0, bonus: 0, abstrak: 0, hadiah: 30, koreksi: 3, poin: 33 });
  for (const uid of ["hl1", "hl2", "hl3"]) await periksaSkorKonsisten(P, uid);

  // hitungUlangSkor menghasilkan skor yang sama (tidak ada yang berubah selain stempel waktu).
  const sebelum = indeks(await alur.bacaKoleksi(`program/${P}/skor`));
  await admin.panggil("hitungUlangSkor", { programId: P });
  const sesudah = indeks(await alur.bacaKoleksi(`program/${P}/skor`));
  for (const uid of ["hl1", "hl2", "hl3"]) assert.deepEqual(hitungan(sesudah[uid]), hitungan(sebelum[uid]), `${uid}: hitung ulang sama`);
});

test("hitungUlangSkor memperbaiki skor yang kehilangan hadiahnya dari dokumen hadiah", async () => {
  const P = "pr-hadiah-hitung";
  await semai(P, {
    peserta: [{ uid: "hh1" }],
    absen: [{ uid: "hh1" }],
    kampanye: { "kam-h": {} },
    hadiah: [{ uid: "hh1", kampanyeId: "kam-h", poin: 15 }],
    skor: { hh1: dokSkor("hh1", { poin: 10, hadir: 1 }) },
  });
  await admin.panggil("hitungUlangSkor", { programId: P });
  assert.deepEqual(hitungan(await alur.baca(`program/${P}/skor/hh1`)), { hadir: 1, lintas: 0, bonus: 0, abstrak: 0, hadiah: 15, koreksi: 0, poin: 25 });
});

test("hadiah orang yang sudah bukan peserta: nilai tidak bisa diubah (dilewati) tetapi bisa dikeluarkan", async () => {
  const P = "pr-hadiah-keluar";
  await semai(P, {
    peserta: [{ uid: "hk1" }, { uid: "hk2", anggota: false }],
    kampanye: { "kam-k": {} },
    hadiah: [{ uid: "hk1", kampanyeId: "kam-k", poin: 10 }, { uid: "hk2", kampanyeId: "kam-k", poin: 8 }],
    skor: { hk2: null },
  });
  assert.deepEqual(await atur(admin, P, "kam-k", [{ uid: "hk2", poin: 20 }]), { diperbarui: 0, dilewati: [{ uid: "hk2", alasan: ALASAN_BUKAN }] });
  assert.deepEqual(await atur(admin, P, "kam-k", [{ uid: "hk2", poin: 0 }]), { diperbarui: 1, dilewati: [] });
  assert.equal(await alur.baca(`program/${P}/hadiah/kam-k_hk2`), undefined);
  assert.equal(await alur.baca(`program/${P}/skor/hk2`), undefined, "tidak ada skor yang dibuat untuk bukan peserta");
  await periksaKampanyeKonsisten(P, "kam-k");
});

test("hadiahAtur 45 penerima dalam satu panggilan (tiga transaksi) lalu 45 dikeluarkan: skor dan penghitung konsisten", async () => {
  const P = "pr-hadiah-banyak";
  const uid = (n) => `hm${String(n).padStart(2, "0")}`;
  const nomor = Array.from({ length: 45 }, (_, i) => i + 1);
  await semai(P, { peserta: nomor.map((n) => ({ uid: uid(n), kelas: n % 2 === 1 ? "A" : "B" })), absen: nomor.filter((n) => n % 3 === 0).map((n) => ({ uid: uid(n) })) });
  await simpan(admin, P, "kam-m", "Hadiah massal");
  assert.deepEqual(await atur(admin, P, "kam-m", nomor.map((n) => ({ uid: uid(n), poin: n }))), { diperbarui: 45, dilewati: [] });
  await periksaKampanyeKonsisten(P, "kam-m");
  assert.equal((await alur.baca(`program/${P}/kampanye/kam-m`)).totalPoin, (45 * 46) / 2);
  for (const n of [1, 20, 21, 40, 45]) assert.equal((await periksaSkorKonsisten(P, uid(n))).hadiah, n);
  assert.deepEqual(await batal(admin, P, "kam-m"), { ditarik: 45, selesai: true });
  for (const n of [1, 3, 45]) assert.equal((await periksaSkorKonsisten(P, uid(n))).hadiah, 0);
  await periksaKampanyeKonsisten(P, "kam-m");
});

test("serentak: dua admin mengatur nilai berbeda untuk peserta yang sama; skor dan penghitung tetap konsisten", async () => {
  const P = "pr-hadiah-serentak";
  await semai(P, { peserta: [{ uid: "hr1" }, { uid: "hr2" }], kampanye: { "kam-r": {} } });
  const hasil = await Promise.allSettled([
    atur(admin, P, "kam-r", [{ uid: "hr1", poin: 10 }, { uid: "hr2", poin: 5 }]),
    atur(admin2, P, "kam-r", [{ uid: "hr1", poin: 30 }, { uid: "hr2", poin: 0 }]),
    batal(admin, P, "kam-r").catch(() => null),
  ]);
  for (const h of hasil) {
    if (h.status === "rejected") assert.ok(["failed-precondition", "aborted", "unavailable"].includes(String(h.reason?.code ?? "").replace(/^functions\//, "")), String(h.reason?.message));
  }
  for (const uid of ["hr1", "hr2"]) if (await alur.baca(`program/${P}/skor/${uid}`)) await periksaSkorKonsisten(P, uid);
  await periksaKampanyeKonsisten(P, "kam-r");
});
