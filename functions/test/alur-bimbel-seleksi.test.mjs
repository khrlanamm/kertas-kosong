// Tes alur seleksi, kelas, penempatan, dan skor di emulator (kontrak bagian 2 invarian 11 sampai 15, 4.2, 4.4, 4.5, 4.10, 5, 8.5,
// A-15, A-21, A-26, A-30, A-61, A-65). Mencakup `kelolaPendaftar.{putuskan, bagiKelas, aturSlot}` dan `bangunSkorUntuk`.
// Data awal disemai langsung (rules mati) lewat fixture; kelola lewat callable asli. Tes balapan menegaskan KEADAAN AKHIR yang
// konsisten, bukan siapa yang menang. Jalankan lewat `npm run test:emulator` (ikut pola test/alur*.test.mjs).
import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { deleteApp as hapusAplikasiAdmin, initializeApp as mulaiAdmin } from "firebase-admin/app";
import { getFirestore as firestoreAdmin } from "firebase-admin/firestore";
import { doc, Timestamp, writeBatch } from "firebase/firestore";
import { buatKlien, tutupKlien } from "./bantu.mjs";
import { PROYEK, fixtureSah, galatDari as galatMentah, siapkanAlur } from "./bantu-alur-bimbel.mjs";

const S = await import("../lib/bimbel/skema.js");
const KS = await import("../lib/bimbel/skor.js");
const PU = await import("../lib/bimbel/pendaftar/putuskan.js");
const BK = await import("../lib/bimbel/pendaftar/bagiKelas.js");

const MAPEL = ["pu", "ppu", "pbm", "pk", "lbi", "lbe", "pm"];
const SEMUA_SLOT = ["A", "B"].flatMap((k) => MAPEL.map((m) => `${k}_${m}`));
const BASIS = Date.parse("2026-11-01T00:00:00Z");
const ts = (milidetik) => Timestamp.fromMillis(milidetik);
const ms = (v) => (v !== null && typeof v === "object" && typeof v.toMillis === "function" ? v.toMillis() : v);
const urut = (daftar) => [...daftar].sort();
const SIBUK = "Server sedang sibuk. Coba lagi.";

/** `{code, message}` galat sebuah janji (atau null). Klien Functions menambahkan " [status]" di ujung pesan galat; dibuang di sini. */
const galatDari = async (janji) => {
  const g = await galatMentah(janji);
  return g === null ? null : { ...g, message: g.message.replace(/ \[\d{3}\]$/, "") };
};

let alur;
let admin;
let admin2;
let biasa;
let belumVerifikasi;
let tamu;
let appAdmin;
let dbAdmin;
const klienLain = [];

before(async () => {
  alur = await siapkanAlur();
  admin = await alur.akun("seleksi-admin", { admin: true });
  admin2 = await alur.akun("seleksi-admin2", { admin: true });
  biasa = await alur.akun("seleksi-biasa");
  belumVerifikasi = await alur.akun("seleksi-belum", { terverifikasi: false });
  tamu = buatKlien(PROYEK, "seleksi-tamu", klienLain);
  appAdmin = mulaiAdmin({ projectId: PROYEK }, "seleksi-skor");
  dbAdmin = firestoreAdmin(appAdmin);
});

after(async () => {
  if (appAdmin) await hapusAplikasiAdmin(appAdmin);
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

const dokProgram = (ubah = {}) => ({ ...fixtureSah("program", "bimbel lengkap 7 mapel 2 kelas 3 fase").data, status: "terbit", uji: false, ...ubah });

function dokPendaftar(pid, uid, o = {}) {
  const { peran = "peserta", status = "menunggu", kelas = null, nama = "Siti Aminah", tampilTim = false, menit = 0, jenis = "bimbel" } = o;
  const waktu = ts(BASIS + menit * 60_000);
  if (jenis === "seminar") {
    const f = fixtureSah("pendaftar", "seminar tanpa foto dan tanpa peran").data;
    return { ...f, uid, email: `${uid}@contoh.id`, programId: pid, status, data: { ...f.data, nama }, dibuat: waktu, diperbarui: waktu };
  }
  const peserta = peran === "peserta" || peran === "";
  const f = fixtureSah("pendaftar", peserta ? "peserta dewasa gap year, diterima berkelas" : "tentor menunggu").data;
  const dokumen = {
    ...f,
    uid,
    email: `${uid}@contoh.id`,
    programId: pid,
    peran,
    status,
    kelas,
    fotoPath: `foto/${pid}/${uid}/formal`,
    data: { ...f.data, nama },
    catatanAdmin: "",
    dibuat: waktu,
    diperbarui: waktu,
  };
  delete dokumen.diputuskanOleh;
  delete dokumen.diputuskanPada;
  if (!peserta) dokumen.data = { ...dokumen.data, setuju: { ...dokumen.data.setuju, tampilTim } };
  return dokumen;
}

const dokKeanggotaan = (uid, o) => {
  const { programId, peran = "peserta", status = "diterima", kelas = null, mapel = [], nama = "Siti Aminah", menit = 0 } = o;
  const waktu = ts(BASIS + menit * 60_000);
  return { uid, programId, peran, status, kelas, mapel, nama, dibuat: waktu, diperbarui: waktu };
};

/** Slot sah. `tentorUid` dan `fasilitatorUid` boleh diberikan terpisah untuk menyemai dokumen yang rusak (tidak sama dengan larik peta). */
function dokSlot(slotId, o = {}) {
  const [kelas, mapel] = slotId.split("_");
  const { tentor = [], fasilitator = [], tentorUid = tentor, fasilitatorUid = fasilitator } = o;
  const anggota = (u) => ({ uid: u, nama: `Nama ${u}` });
  return {
    kelas,
    mapel,
    tentor: tentor.map(anggota),
    tentorUid: [...tentorUid],
    fasilitator: fasilitator.map(anggota),
    fasilitatorUid: [...fasilitatorUid],
    diperbarui: ts(BASIS),
  };
}

function dokAbsen(pid, { uid, pertemuanId = "A_pu_1", poinDasar = 10, poinBonus = 0, lintas = false }) {
  const [kelasPertemuan, mapel, fase] = pertemuanId.split("_");
  return {
    uid,
    programId: pid,
    pertemuanId,
    mapel,
    fase: Number(fase),
    kelasAsal: lintas ? (kelasPertemuan === "A" ? "B" : "A") : kelasPertemuan,
    kelasPertemuan,
    lintasKelas: lintas,
    waktu: ts(BASIS),
    poinDasar,
    poinBonus,
  };
}

const dokKoreksi = (uid, delta) => ({ uid, delta, alasan: "Koreksi contoh", olehUid: null, waktu: ts(BASIS) });

const dokAbstrak = (uid, pertemuanId, status, poin) => ({
  uid,
  pertemuanId,
  teks: "Ringkasan pertemuan dengan kata-kata sendiri. ".repeat(4),
  tautan: "",
  status,
  catatan: "",
  poin,
  dibuat: ts(BASIS),
  ditinjauOlehUid: null,
  ditinjauPada: null,
});

const dokSkor = (uid, o = {}) => ({ uid, nama: "Rani C.", kelas: null, poin: 0, hadir: 0, lintas: 0, bonus: 0, abstrak: 0, koreksi: 0, diperbarui: ts(BASIS), ...o });

/**
 * Semai satu program uji. `pendaftar`: daftar `{uid, peran?, status?, kelas?, nama?, tampilTim?, menit?, anggota?}`; keanggotaan dibuat
 * otomatis untuk yang bukan `ditolak` (kecuali `anggota: false`) dengan `mapel` staf dari `slot`, dan penghitung program dihitung dari
 * pendaftar yang bukan `ditolak` (bisa ditimpa lewat `program`). `slot`: `{A_pu: {tentor: [uid], fasilitator: [uid]}}` menimpa 14 slot kosong.
 */
async function semai(pid, { program = {}, pendaftar = [], slot = {}, seminar = false, absen = [], koreksi = [], abstrak = [], skor = [] } = {}) {
  const hitung = { jumlahPendaftar: 0, jumlahTentor: 0, jumlahFasilitator: 0 };
  for (const p of pendaftar) {
    if ((p.status ?? "menunggu") === "ditolak") continue;
    const peran = p.peran ?? "peserta";
    hitung[peran === "tentor" ? "jumlahTentor" : peran === "fasilitator" ? "jumlahFasilitator" : "jumlahPendaftar"] += 1;
  }
  const dasar = seminar ? fixtureSah("program", "seminar lama dengan kuota besar").data : dokProgram();
  const daftar = [[`program/${pid}`, { ...dasar, ...(seminar ? { jumlahPendaftar: hitung.jumlahPendaftar } : hitung), ...program }]];
  const mapelStaf = {};
  if (!seminar) {
    for (const id of SEMUA_SLOT) {
      const s = slot[id] ?? {};
      daftar.push([`program/${pid}/slot/${id}`, dokSlot(id, s)]);
      const semua = [...(s.tentor ?? []), ...(s.fasilitator ?? []), ...(s.tentorUid ?? []), ...(s.fasilitatorUid ?? [])];
      for (const u of semua) (mapelStaf[u] ??= new Set()).add(id.split("_")[1]);
    }
  }
  for (const p of pendaftar) {
    const status = p.status ?? "menunggu";
    daftar.push([`program/${pid}/pendaftar/${p.uid}`, dokPendaftar(pid, p.uid, { jenis: seminar ? "seminar" : "bimbel", ...p })]);
    if (seminar || status === "ditolak" || p.anggota === false) continue;
    const peran = p.peran === "" || p.peran === undefined ? "peserta" : p.peran;
    daftar.push([
      `keanggotaan/${p.uid}`,
      dokKeanggotaan(p.uid, {
        programId: pid,
        peran,
        status,
        kelas: peran === "peserta" ? (p.kelas ?? null) : null,
        mapel: urut(mapelStaf[p.uid] ?? []),
        nama: p.nama ?? "Siti Aminah",
        menit: p.menit,
      }),
    ]);
  }
  for (const a of absen) daftar.push([`program/${pid}/absen/${a.pertemuanId ?? "A_pu_1"}_${a.uid}`, dokAbsen(pid, a)]);
  koreksi.forEach((k, i) => daftar.push([`program/${pid}/koreksi/k-${k.uid}-${i}`, dokKoreksi(k.uid, k.delta)]));
  for (const a of abstrak) daftar.push([`program/${pid}/abstrak/${a.pertemuanId}_${a.uid}`, dokAbstrak(a.uid, a.pertemuanId, a.status, a.poin)]);
  for (const s of skor) daftar.push([`program/${pid}/skor/${s.uid}`, dokSkor(s.uid, s)]);
  await tulis(daftar);
}

// ---------------------------------------------------------------------------------------------
// Pembacaan keadaan dan pemeriksaan konsistensi
// ---------------------------------------------------------------------------------------------

const indeks = (daftar) => Object.fromEntries(daftar.map(({ id, ...d }) => [id, d]));

/** Keadaan program: dokumen program, pendaftar, keanggotaan (hanya uid pendaftar), slot, dan skor. */
async function keadaan(pid) {
  const program = await alur.baca(`program/${pid}`);
  const pendaftar = indeks(await alur.bacaKoleksi(`program/${pid}/pendaftar`));
  const semuaAnggota = indeks(await alur.bacaKoleksi("keanggotaan"));
  const keanggotaan = Object.fromEntries(Object.keys(pendaftar).filter((u) => semuaAnggota[u]).map((u) => [u, semuaAnggota[u]]));
  const slot = indeks(await alur.bacaKoleksi(`program/${pid}/slot`));
  const skor = indeks(await alur.bacaKoleksi(`program/${pid}/skor`));
  return { program, pendaftar, keanggotaan, slot, skor };
}

const peranDari = (p) => (p.peran === "tentor" || p.peran === "fasilitator" ? p.peran : "peserta");

/**
 * Invarian lintas dokumen (kontrak bagian 2): penghitung = jumlah pendaftar bukan `ditolak` per peran; keanggotaan mengikuti pendaftar
 * (ada hanya bila bukan `ditolak`, status/peran/kelas sama); larik `*Uid` slot sama dengan larik petanya; uid di slot hanya bila
 * pendaftar `diterima` dengan peran cocok (invarian 13); `keanggotaan.mapel` = mapel semua slot yang memuat staf; skor hanya untuk
 * peserta `diterima`; bentuk dokumen sah menurut skema.
 */
function periksaKonsistensi(k, pid, { penghitung = true } = {}) {
  const hitung = { peserta: 0, tentor: 0, fasilitator: 0 };
  for (const p of Object.values(k.pendaftar)) if (p.status !== "ditolak") hitung[peranDari(p)] += 1;
  if (penghitung) {
    assert.equal(k.program.jumlahPendaftar, hitung.peserta, `${pid}: jumlahPendaftar`);
    assert.equal(k.program.jumlahTentor, hitung.tentor, `${pid}: jumlahTentor`);
    assert.equal(k.program.jumlahFasilitator, hitung.fasilitator, `${pid}: jumlahFasilitator`);
  }

  const mapelDariSlot = {};
  for (const [id, s] of Object.entries(k.slot)) {
    assert.deepEqual(S.periksaBentukDokumen("slot", s, id), [], `slot ${id}: bentuk`);
    assert.deepEqual(s.tentor.map((a) => a.uid), s.tentorUid, `slot ${id}: tentorUid sama dengan larik peta`);
    assert.deepEqual(s.fasilitator.map((a) => a.uid), s.fasilitatorUid, `slot ${id}: fasilitatorUid sama dengan larik peta`);
    const semua = [...s.tentorUid, ...s.fasilitatorUid];
    assert.equal(new Set(semua).size, semua.length, `slot ${id}: tanpa uid ganda`);
    for (const [peran, uids] of [["tentor", s.tentorUid], ["fasilitator", s.fasilitatorUid]]) {
      for (const uid of uids) {
        const p = k.pendaftar[uid];
        assert.ok(p !== undefined && p.status === "diterima" && peranDari(p) === peran, `slot ${id}: ${uid} harus ${peran} diterima (invarian 13)`);
        (mapelDariSlot[uid] ??= new Set()).add(s.mapel);
      }
    }
  }

  for (const [uid, p] of Object.entries(k.pendaftar)) {
    const peran = peranDari(p);
    assert.deepEqual(S.periksaBentukDokumen("pendaftar", p, uid), [], `pendaftar ${uid}: bentuk`);
    const a = k.keanggotaan[uid];
    if (p.status === "ditolak") {
      assert.ok(a === undefined || a.programId !== pid, `${uid}: ditolak tidak punya keanggotaan program ini`);
    } else {
      assert.ok(a !== undefined && a.programId === pid, `${uid}: keanggotaan program ini ada`);
      assert.deepEqual(S.periksaBentukDokumen("keanggotaan", a, uid), [], `keanggotaan ${uid}: bentuk`);
      assert.equal(a.status, p.status, `${uid}: status keanggotaan = status pendaftar`);
      assert.equal(a.peran, peran, `${uid}: peran keanggotaan`);
      assert.equal(a.kelas ?? null, p.kelas ?? null, `${uid}: kelas keanggotaan = kelas pendaftar`);
      if (peran !== "peserta") assert.deepEqual(a.mapel, urut(mapelDariSlot[uid] ?? []), `${uid}: mapel dari gabungan slot`);
    }
    const peserta = peran === "peserta";
    if (!(peserta && p.status === "diterima")) assert.equal(k.skor[uid], undefined, `${uid}: tanpa skor`);
    else if (k.skor[uid] !== undefined) assert.equal(k.skor[uid].kelas ?? null, p.kelas ?? null, `${uid}: skor.kelas mengikuti pendaftar`);
  }
  for (const [uid, s] of Object.entries(k.skor)) assert.deepEqual(S.periksaBentukDokumen("skor", s, uid), [], `skor ${uid}: bentuk`);

  // Kelas yang menempel pada pendaftar, keanggotaan, dan skor harus ada di `program.kelas` (tinjauan independen, temuan 1 dan 3):
  // tidak boleh ada kelas yang menggantung karena dibuang dari struktur atau ditulis sesudah dibuang.
  const kelasProgram = new Set(Array.isArray(k.program.kelas) ? k.program.kelas : []);
  const kelasSah = (dok, label) => {
    const kelas = dok.kelas ?? null;
    assert.ok(kelas === null || kelasProgram.has(kelas), `${label}: kelas ${kelas} tidak ada di program.kelas [${[...kelasProgram]}]`);
  };
  for (const [uid, p] of Object.entries(k.pendaftar)) kelasSah(p, `pendaftar ${uid}`);
  for (const [uid, a] of Object.entries(k.keanggotaan)) kelasSah(a, `keanggotaan ${uid}`);
  for (const [uid, s] of Object.entries(k.skor)) kelasSah(s, `skor ${uid}`);
}

/** Salinan keadaan tanpa kolom `diperbarui` (untuk membandingkan "tidak ada perubahan bermakna"). */
function tanpaDiperbarui(nilai) {
  const salin = JSON.parse(JSON.stringify(nilai));
  const bersih = (x) => {
    if (Array.isArray(x)) return x.forEach(bersih);
    if (x !== null && typeof x === "object") {
      delete x.diperbarui;
      Object.values(x).forEach(bersih);
    }
  };
  bersih(salin);
  return salin;
}

const pilih = (obj, kunci) => Object.fromEntries(kunci.map((x) => [x, obj[x]]));
const kodeGalat = (h) => String(h.reason?.code ?? "").replace(/^functions\//, "");

// ---------------------------------------------------------------------------------------------
// Pemanggilan
// ---------------------------------------------------------------------------------------------

const kelola = (pelaku, data) => pelaku.panggil("kelolaPendaftar", data);
const putuskan = (pid, keputusan, pelaku = admin) => kelola(pelaku, { aksi: "putuskan", programId: pid, keputusan });
const bagiKelas = (pid, pelaku = admin) => kelola(pelaku, { aksi: "bagiKelas", programId: pid });
const aturSlot = (pid, slot, pelaku = admin) => kelola(pelaku, { aksi: "aturSlot", programId: pid, slot });
const keluaranSah = (aksi, r) => assert.deepEqual(S.periksaKeluaran("kelolaPendaftar", r, aksi), [], `keluaran ${aksi} sesuai skema`);
const hasilDari = (r) => Object.fromEntries(r.hasil.map((h) => [h.uid, h]));

// ---------------------------------------------------------------------------------------------
// Gerbang dan validasi
// ---------------------------------------------------------------------------------------------

test("gerbang: non-admin, akun belum verifikasi, dan tamu ditolak untuk semua aksi (admin diperiksa sebelum bentuk masukan)", async () => {
  const P = "sel-gerbang";
  await semai(P, { pendaftar: [{ uid: "g1" }, { uid: "gt1", peran: "tentor", status: "diterima" }] });
  const awal = await keadaan(P);
  const masukan = [
    { aksi: "putuskan", programId: P, keputusan: [{ uid: "g1", status: "diterima", kelas: "A" }] },
    { aksi: "bagiKelas", programId: P },
    { aksi: "aturSlot", programId: P, slot: [{ slotId: "A_pu", tentor: ["gt1"], fasilitator: [] }] },
    { aksi: "putuskan", programId: "../x", keputusan: [] },
    { aksi: "aturSlot" },
  ];
  for (const m of masukan) {
    const g = await galatDari(biasa.panggil("kelolaPendaftar", m));
    assert.equal(g?.code, "permission-denied", `${m.aksi}: non-admin`);
    assert.equal(g.message, "Hanya admin yang boleh melakukan ini.");
    const b = await galatDari(belumVerifikasi.panggil("kelolaPendaftar", m));
    assert.equal(b?.code, "failed-precondition", `${m.aksi}: akun belum verifikasi`);
    assert.equal(b.message, "Verifikasi email kamu terlebih dahulu.");
    const t = await galatDari(tamu.panggil("kelolaPendaftar", m));
    assert.equal(t?.code, "unauthenticated", `${m.aksi}: tamu`);
  }
  assert.deepEqual(await keadaan(P), awal, "tidak ada yang berubah");
});

test("validasi masukan: bentuk tak sah, duplikat, dan batas jumlah ditolak invalid-argument tanpa menulis apa pun", async () => {
  const P = "sel-valid";
  await semai(P, { pendaftar: [{ uid: "v1" }, { uid: "v2" }, { uid: "vt1", peran: "tentor", status: "diterima" }] });
  const awal = await keadaan(P);
  const banyak = Array.from({ length: 301 }, (_, i) => ({ uid: `x${i}`, status: "diterima" }));
  const slotKosong = (n) => Array.from({ length: n }, (_, i) => ({ slotId: `S${i}`, tentor: [], fasilitator: [] }));
  const tidakSah = [
    ["putuskan tanpa programId", { aksi: "putuskan", keputusan: [{ uid: "v1", status: "diterima" }] }],
    ["programId tak aman", { aksi: "putuskan", programId: "a/b", keputusan: [{ uid: "v1", status: "diterima" }] }],
    ["keputusan kosong", { aksi: "putuskan", programId: P, keputusan: [] }],
    ["keputusan 301 butir", { aksi: "putuskan", programId: P, keputusan: banyak }],
    ["status tak dikenal", { aksi: "putuskan", programId: P, keputusan: [{ uid: "v1", status: "selesai" }] }],
    ["kelas tak berpola", { aksi: "putuskan", programId: P, keputusan: [{ uid: "v1", status: "diterima", kelas: "A_B" }] }],
    ["uid tak aman", { aksi: "putuskan", programId: P, keputusan: [{ uid: "../v1", status: "diterima" }] }],
    ["bagiKelas tanpa programId", { aksi: "bagiKelas" }],
    ["aturSlot tanpa slot", { aksi: "aturSlot", programId: P }],
    ["aturSlot kosong", { aksi: "aturSlot", programId: P, slot: [] }],
    ["aturSlot 41 slot", { aksi: "aturSlot", programId: P, slot: slotKosong(41) }],
    ["aturSlot uid tak aman", { aksi: "aturSlot", programId: P, slot: [{ slotId: "A_pu", tentor: ["../x"], fasilitator: [] }] }],
    ["aturSlot tentor bukan larik", { aksi: "aturSlot", programId: P, slot: [{ slotId: "A_pu", tentor: "vt1", fasilitator: [] }] }],
    ["aturSlot tanpa tentor dan fasilitator", { aksi: "aturSlot", programId: P, slot: [{ slotId: "A_pu", dasar: { tentor: [] } }] }],
    ["aturSlot dasar bukan larik", { aksi: "aturSlot", programId: P, slot: [{ slotId: "A_pu", tentor: [], dasar: { tentor: "vt1" } }] }],
  ];
  for (const [nama, m] of tidakSah) {
    const g = await galatDari(admin.panggil("kelolaPendaftar", m));
    assert.equal(g?.code, "invalid-argument", nama);
  }
  const duplikat = [
    ["uid ganda di keputusan", { aksi: "putuskan", programId: P, keputusan: [{ uid: "v1", status: "diterima" }, { uid: "v2", status: "ditolak" }, { uid: "v1", status: "menunggu" }] }],
    ["slotId ganda", { aksi: "aturSlot", programId: P, slot: [{ slotId: "A_pu", tentor: ["vt1"], fasilitator: [] }, { slotId: "A_pu", tentor: [], fasilitator: [] }] }],
    ["uid ganda di tentor", { aksi: "aturSlot", programId: P, slot: [{ slotId: "A_pu", tentor: ["vt1", "vt1"], fasilitator: [] }] }],
    ["uid ganda di fasilitator", { aksi: "aturSlot", programId: P, slot: [{ slotId: "A_pu", tentor: [], fasilitator: ["vt1", "vt1"] }] }],
    ["uid sama di tentor dan fasilitator satu slot", { aksi: "aturSlot", programId: P, slot: [{ slotId: "A_pu", tentor: ["vt1"], fasilitator: ["vt1"] }] }],
  ];
  for (const [nama, m] of duplikat) {
    const g = await galatDari(admin.panggil("kelolaPendaftar", m));
    assert.equal(g?.code, "invalid-argument", nama);
    assert.equal(g.message, "Daftar memuat duplikat.", nama);
  }
  assert.deepEqual(await keadaan(P), awal, "masukan tak sah tidak menulis apa pun");
});

test("program: tidak ditemukan, selesai, dihapus, dan seminar (bagiKelas, aturSlot) ditolak dengan pesan kontrak", async () => {
  await semai("sel-selesai", { program: { status: "selesai" }, pendaftar: [{ uid: "se1" }, { uid: "set1", peran: "tentor", status: "diterima" }] });
  await semai("sel-dihapus", { program: { status: "dihapus" }, pendaftar: [{ uid: "dh1" }, { uid: "dht1", peran: "tentor", status: "diterima" }] });
  await semai("sel-seminar-ditolak", { seminar: true, pendaftar: [{ uid: "sm1" }] });
  const awalSelesai = await keadaan("sel-selesai");
  const awalDihapus = await keadaan("sel-dihapus");

  const permintaan = (pid, uid, tentor) => [
    ["putuskan", () => putuskan(pid, [{ uid, status: "diterima", kelas: "A" }])],
    ["bagiKelas", () => bagiKelas(pid)],
    ["aturSlot", () => aturSlot(pid, [{ slotId: "A_pu", tentor: [tentor], fasilitator: [] }])],
  ];
  for (const [aksi, jalan] of permintaan("sel-tidakada", "x1", "x2")) {
    const g = await galatDari(jalan());
    assert.equal(g?.code, "not-found", `${aksi}: program tidak ada`);
    assert.equal(g.message, "Program tidak ditemukan.");
  }
  for (const [aksi, jalan] of permintaan("sel-selesai", "se1", "set1")) {
    const g = await galatDari(jalan());
    assert.equal(g?.code, "failed-precondition", `${aksi}: selesai`);
    assert.equal(g.message, "Program yang sudah selesai tidak bisa diubah.");
  }
  for (const [aksi, jalan] of permintaan("sel-dihapus", "dh1", "dht1")) {
    const g = await galatDari(jalan());
    assert.equal(g?.code, "failed-precondition", `${aksi}: dihapus`);
    assert.equal(g.message, "Program sedang dihapus.");
  }
  for (const [aksi, jalan] of permintaan("sel-seminar-ditolak", "sm1", "sm1").slice(1)) {
    const g = await galatDari(jalan());
    assert.equal(g?.code, "failed-precondition", `${aksi}: seminar`);
    assert.equal(g.message, "Fitur ini hanya untuk program bimbel.");
  }
  assert.deepEqual(await keadaan("sel-selesai"), awalSelesai);
  assert.deepEqual(await keadaan("sel-dihapus"), awalDihapus);
});

// ---------------------------------------------------------------------------------------------
// putuskan
// ---------------------------------------------------------------------------------------------

test("putuskan terima: peserta berkelas, tanpa kelas, kelas tak dikenal, dan staf (kelas diabaikan); ulang = keadaan sama", async () => {
  const P = "sel-terima";
  await semai(P, {
    pendaftar: [
      { uid: "tp1" },
      { uid: "tp2" },
      { uid: "tp3" },
      { uid: "tt1", peran: "tentor", nama: "Budi Santoso" },
      { uid: "tf1", peran: "fasilitator", nama: "Dewi Anggraini" },
      { uid: "tp4", peran: "" },
    ],
  });
  const keputusan = [
    { uid: "tp1", status: "diterima", kelas: "A" },
    { uid: "tp2", status: "diterima" },
    { uid: "tp3", status: "diterima", kelas: "Z" },
    { uid: "tt1", status: "diterima", kelas: "B" },
    { uid: "tf1", status: "diterima", kelas: null },
    { uid: "tp4", status: "diterima", kelas: "B" },
  ];
  const r = await putuskan(P, keputusan);
  keluaranSah("putuskan", r);
  assert.deepEqual(r.hasil.map((h) => [h.uid, h.ok]), [["tp1", true], ["tp2", true], ["tp3", false], ["tt1", true], ["tf1", true], ["tp4", true]]);
  assert.equal(r.hasil[2].galat, "Kelas tidak dikenal.");

  const k = await keadaan(P);
  assert.equal(k.pendaftar.tp1.status, "diterima");
  assert.equal(k.pendaftar.tp1.kelas, "A");
  assert.equal(k.pendaftar.tp1.diputuskanOleh, admin.uid, "pelaku keputusan dicatat");
  assert.ok(k.pendaftar.tp1.diputuskanPada, "waktu keputusan dicatat");
  assert.deepEqual(pilih(k.keanggotaan.tp1, ["uid", "programId", "peran", "status", "kelas", "mapel", "nama"]), {
    uid: "tp1",
    programId: P,
    peran: "peserta",
    status: "diterima",
    kelas: "A",
    mapel: [],
    nama: "Siti Aminah",
  });
  assert.equal(k.pendaftar.tp2.status, "diterima");
  assert.equal(k.pendaftar.tp2.kelas, null, "kelas tidak dikirim, belum ada: tanpa kelas");
  assert.equal(k.keanggotaan.tp2.kelas, null);
  assert.equal(k.pendaftar.tp3.status, "menunggu", "kelas tak dikenal: tidak ada yang berubah");
  assert.equal(k.keanggotaan.tp3.status, "menunggu");
  assert.equal(k.pendaftar.tt1.status, "diterima");
  assert.equal(k.pendaftar.tt1.kelas, null, "staf: kelas diabaikan");
  assert.deepEqual(pilih(k.keanggotaan.tt1, ["peran", "status", "kelas", "mapel", "nama"]), { peran: "tentor", status: "diterima", kelas: null, mapel: [], nama: "Budi Santoso" });
  assert.equal(k.keanggotaan.tf1.peran, "fasilitator");
  assert.equal(k.pendaftar.tp4.kelas, "B", "peran kosong dibaca peserta");
  assert.equal(k.keanggotaan.tp4.peran, "peserta");
  assert.deepEqual([k.program.jumlahPendaftar, k.program.jumlahTentor, k.program.jumlahFasilitator], [4, 1, 1], "terima tidak mengubah penghitung");
  assert.deepEqual(Object.keys(k.skor), [], "tanpa absen tidak ada skor");
  periksaKonsistensi(k, P);

  // Mengulang permintaan yang sama: keadaan mutlak, tidak ada yang berubah (selain waktu perbarui).
  const r2 = await putuskan(P, keputusan);
  assert.deepEqual(r2.hasil.map((h) => [h.uid, h.ok, h.galat]), r.hasil.map((h) => [h.uid, h.ok, h.galat]));
  const k2 = await keadaan(P);
  assert.deepEqual(tanpaDiperbarui(k2), tanpaDiperbarui(k), "idempoten");
  periksaKonsistensi(k2, P);
});

test("putuskan: pelaku dan waktu keputusan hanya dicatat saat statusnya berubah; peserta yang diterima otomatis lalu diberi kelas tetap tanpa keduanya (A-203)", async () => {
  const P = "sel-waktu-putus";
  await semai(P, { pendaftar: [{ uid: "wo1", status: "diterima" }, { uid: "wo2" }] });
  await putuskan(P, [{ uid: "wo1", status: "diterima", kelas: "A" }, { uid: "wo2", status: "diterima" }]);
  const k = await keadaan(P);
  assert.equal(k.pendaftar.wo1.kelas, "A");
  assert.equal(k.pendaftar.wo1.diputuskanPada, undefined, "diterima otomatis: hanya kelasnya yang ditentukan");
  assert.equal(k.pendaftar.wo1.diputuskanOleh, undefined);
  assert.ok(k.pendaftar.wo2.diputuskanPada);
  assert.equal(k.pendaftar.wo2.diputuskanOleh, admin.uid);
  // Memindahkan kelas sesudah keputusan tidak mengubah waktunya.
  await putuskan(P, [{ uid: "wo2", status: "diterima", kelas: "B" }]);
  const k2 = await keadaan(P);
  assert.equal(k2.pendaftar.wo2.kelas, "B");
  assert.equal(k2.pendaftar.wo2.diputuskanPada.toMillis(), k.pendaftar.wo2.diputuskanPada.toMillis());
});

test("putuskan terima peserta: skor dibangun ulang dari absen, koreksi, dan abstrak diterima; skor contoh tidak ditimpa", async () => {
  const P = "sel-skor";
  await semai(P, {
    pendaftar: [{ uid: "sp1" }, { uid: "sp2" }, { uid: "sp3" }, { uid: "sp4" }],
    absen: [
      { uid: "sp1", pertemuanId: "A_pu_1", poinDasar: 10, poinBonus: 2 },
      { uid: "sp1", pertemuanId: "B_pk_1", poinDasar: 12, poinBonus: 0, lintas: true },
      { uid: "sp5", pertemuanId: "A_pu_1", poinDasar: 10 },
    ],
    koreksi: [{ uid: "sp1", delta: 5 }, { uid: "sp1", delta: -2 }, { uid: "sp5", delta: 100 }],
    abstrak: [
      { uid: "sp1", pertemuanId: "A_pu_1", status: "diterima", poin: 5 },
      { uid: "sp1", pertemuanId: "B_pk_1", status: "diajukan", poin: 0 },
      { uid: "sp1", pertemuanId: "A_pk_1", status: "ditolak", poin: 5 },
    ],
    skor: [
      { uid: "sp2", poin: 99, hadir: 9, bonus: 4, nama: "Basi B." },
      { uid: "sp3", poin: 25, hadir: 20, abstrak: 5, uji: true },
    ],
  });
  const r = await putuskan(P, [
    { uid: "sp1", status: "diterima", kelas: "A" },
    { uid: "sp2", status: "diterima", kelas: "A" },
    { uid: "sp3", status: "diterima", kelas: "B" },
    { uid: "sp4", status: "diterima", kelas: "A" },
  ]);
  keluaranSah("putuskan", r);
  assert.ok(r.hasil.every((h) => h.ok), JSON.stringify(r.hasil));

  const k = await keadaan(P);
  assert.deepEqual(pilih(k.skor.sp1, ["uid", "nama", "kelas", "poin", "hadir", "lintas", "bonus", "abstrak", "koreksi"]), {
    uid: "sp1",
    nama: "Siti A.",
    kelas: "A",
    poin: 22 + 2 + 5 + 3,
    hadir: 2,
    lintas: 1,
    bonus: 2,
    abstrak: 5,
    koreksi: 3,
  });
  assert.ok(k.skor.sp1.diperbarui, "diperbarui dari jam server");
  assert.deepEqual(pilih(k.skor.sp2, ["nama", "kelas", "poin", "hadir", "bonus"]), { nama: "Siti A.", kelas: "A", poin: 0, hadir: 0, bonus: 0 }, "skor biasa tanpa sumber dibangun ulang menjadi nol");
  assert.equal(k.skor.sp3.uji, true, "skor contoh tidak ditimpa");
  assert.deepEqual(pilih(k.skor.sp3, ["poin", "hadir", "abstrak", "nama"]), { poin: 25, hadir: 20, abstrak: 5, nama: "Rani C." });
  assert.equal(k.skor.sp3.kelas, "B", "kelas skor contoh tetap mengikuti keanggotaan");
  assert.equal(k.skor.sp4, undefined, "tanpa absen, koreksi, dan abstrak tidak ada skor yang dibuat");
  assert.equal(k.skor.sp5, undefined, "absen milik uid lain tidak ikut dihitung dan tidak membuat skor");
  periksaKonsistensi(k, P);

  // Mengubah kelas: pendaftar, keanggotaan, dan skor ikut berubah; angka skor tetap.
  const ubah = await putuskan(P, [{ uid: "sp1", status: "diterima", kelas: "B" }]);
  assert.equal(ubah.hasil[0].ok, true);
  let k2 = await keadaan(P);
  assert.equal(k2.pendaftar.sp1.kelas, "B");
  assert.equal(k2.keanggotaan.sp1.kelas, "B");
  assert.equal(k2.skor.sp1.kelas, "B");
  assert.equal(k2.skor.sp1.poin, 32);
  assert.equal(k2.pendaftar.sp1.diputuskanOleh, admin.uid);
  assert.deepEqual(ms(k2.pendaftar.sp1.diputuskanPada), ms(k.pendaftar.sp1.diputuskanPada), "status sama: waktu keputusan tidak berubah");
  periksaKonsistensi(k2, P);

  // Kelas tidak dikirim: kelas yang ada dipertahankan. Kelas null: dikosongkan di ketiga tempat.
  await putuskan(P, [{ uid: "sp1", status: "diterima" }]);
  k2 = await keadaan(P);
  assert.equal(k2.pendaftar.sp1.kelas, "B");
  assert.equal(k2.skor.sp1.kelas, "B");
  await putuskan(P, [{ uid: "sp1", status: "diterima", kelas: null }]);
  k2 = await keadaan(P);
  assert.equal(k2.pendaftar.sp1.kelas, null);
  assert.equal(k2.keanggotaan.sp1.kelas, null);
  assert.equal(k2.skor.sp1.kelas, null);
  periksaKonsistensi(k2, P);

  // Tolak: keanggotaan dan skor dihapus, absen, koreksi, abstrak tetap, penghitung -1, peringatan ada absen. Mengulang idempoten.
  const tolak = await putuskan(P, [{ uid: "sp1", status: "ditolak" }]);
  assert.deepEqual(tolak.hasil, [{ uid: "sp1", ok: true, peringatan: "Orang ini punya absen." }]);
  keluaranSah("putuskan", tolak);
  let k3 = await keadaan(P);
  assert.equal(k3.pendaftar.sp1.status, "ditolak");
  assert.equal(k3.pendaftar.sp1.kelas, null);
  assert.equal(k3.keanggotaan.sp1, undefined);
  assert.equal(k3.skor.sp1, undefined);
  assert.equal(k3.program.jumlahPendaftar, 3);
  assert.equal((await alur.bacaKoleksi(`program/${P}/absen`)).filter((a) => a.uid === "sp1").length, 2, "absen tetap");
  assert.equal((await alur.bacaKoleksi(`program/${P}/koreksi`)).filter((a) => a.uid === "sp1").length, 2, "koreksi tetap");
  assert.equal((await alur.bacaKoleksi(`program/${P}/abstrak`)).filter((a) => a.uid === "sp1").length, 3, "abstrak tetap");
  periksaKonsistensi(k3, P);
  const tolakLagi = await putuskan(P, [{ uid: "sp1", status: "ditolak" }]);
  assert.equal(tolakLagi.hasil[0].ok, true);
  k3 = await keadaan(P);
  assert.equal(k3.program.jumlahPendaftar, 3, "menolak yang sudah ditolak tidak mengurangi penghitung lagi");

  // Diterima kembali dari ditolak: kunci diambil lagi, penghitung +1, skor dibangun ulang dari absen yang tetap ada.
  const kembali = await putuskan(P, [{ uid: "sp1", status: "diterima", kelas: "A" }]);
  assert.deepEqual(kembali.hasil, [{ uid: "sp1", ok: true }]);
  const k4 = await keadaan(P);
  assert.equal(k4.program.jumlahPendaftar, 4);
  assert.equal(k4.keanggotaan.sp1.status, "diterima");
  assert.equal(k4.keanggotaan.sp1.kelas, "A");
  assert.deepEqual(pilih(k4.skor.sp1, ["kelas", "poin", "hadir", "lintas", "bonus", "abstrak", "koreksi"]), { kelas: "A", poin: 32, hadir: 2, lintas: 1, bonus: 2, abstrak: 5, koreksi: 3 });
  periksaKonsistensi(k4, P);
});

test("putuskan terima: nama keanggotaan dari pendaftar; bila nama pendaftar kosong, nama keanggotaan lama, lalu cadangan", async () => {
  const P = "sel-nama";
  await semai(P, { pendaftar: [{ uid: "nm1", anggota: false }, { uid: "nm2" }, { uid: "nm3", nama: "Nama Baru" }] });
  const tanpaNama = (uid) => tulis([[`program/${P}/pendaftar/${uid}`, { ...dokPendaftar(P, uid), data: {} }]]);
  await tanpaNama("nm1");
  await tanpaNama("nm2");
  await tulis([["keanggotaan/nm2", dokKeanggotaan("nm2", { programId: P, status: "menunggu", nama: "Nama Lama" })]]);
  await tulis([["keanggotaan/nm3", dokKeanggotaan("nm3", { programId: P, status: "menunggu", nama: "Nama Lama" })]]);
  const r = await putuskan(P, ["nm1", "nm2", "nm3"].map((uid) => ({ uid, status: "diterima", kelas: "A" })));
  assert.ok(r.hasil.every((h) => h.ok), JSON.stringify(r.hasil));
  const nama = async (uid) => (await alur.baca(`keanggotaan/${uid}`)).nama;
  assert.equal(await nama("nm1"), "Tanpa nama", "tanpa nama di mana pun: cadangan");
  assert.equal(await nama("nm2"), "Nama Lama", "nama pendaftar kosong: nama keanggotaan lama");
  assert.equal(await nama("nm3"), "Nama Baru", "nama pendaftar menggantikan nama keanggotaan");
});

test("putuskan: nama tampil skor mengikuti tampilNama program (lengkap)", async () => {
  const P = "sel-skor-lengkap";
  await semai(P, {
    program: { tampilNama: "lengkap" },
    pendaftar: [{ uid: "sl1", nama: "Muhammad Rizky Pratama" }],
    absen: [{ uid: "sl1", poinDasar: 10 }],
  });
  const r = await putuskan(P, [{ uid: "sl1", status: "diterima", kelas: "B" }]);
  assert.equal(r.hasil[0].ok, true);
  const k = await keadaan(P);
  assert.equal(k.skor.sl1.nama, "Muhammad Rizky Pratama");
  assert.equal(k.keanggotaan.sl1.nama, "Muhammad Rizky Pratama", "keanggotaan menyimpan nama lengkap");
  periksaKonsistensi(k, P);
});

test("putuskan tolak dan menunggu: staf keluar dari slot (larik peta dan *Uid konsisten), keanggotaan dihapus, penghitung dijaga", async () => {
  const P = "sel-staf";
  await semai(P, {
    pendaftar: [
      { uid: "st1", peran: "tentor", status: "diterima", nama: "Budi Santoso" },
      { uid: "st2", peran: "tentor", status: "diterima", nama: "Citra Lestari" },
      { uid: "sf1", peran: "fasilitator", status: "diterima", nama: "Dewi Anggraini" },
      { uid: "sf2", peran: "fasilitator", status: "diterima", nama: "Gita Permata" },
      { uid: "su1", status: "diterima", kelas: "A" },
    ],
    slot: {
      A_pu: { tentor: ["st1", "st2"], fasilitator: ["sf1"] },
      A_pk: { tentor: ["st1"], fasilitator: ["sf1", "sf2"] },
      B_pu: { tentor: ["st2"] },
      // Dokumen rusak: st1 ada di larik peta tetapi tidak di tentorUid. Harus menjadi konsisten saat ditulis ulang.
      B_pk: { tentor: ["st1", "st2"], tentorUid: ["st2"] },
    },
  });
  const sebelum = await keadaan(P);
  assert.deepEqual(sebelum.keanggotaan.st1.mapel, ["pk", "pu"]);

  // Menerima lagi staf yang sudah diterima dan ditempatkan: tetap di slotnya, mapel tetap, tanpa peringatan.
  const terimaLagi = await putuskan(P, [{ uid: "st2", status: "diterima", kelas: "A" }]);
  assert.deepEqual(terimaLagi.hasil, [{ uid: "st2", ok: true }]);
  const setelahTerimaLagi = await keadaan(P);
  assert.deepEqual(setelahTerimaLagi.slot, sebelum.slot, "slot tidak disentuh");
  assert.deepEqual(setelahTerimaLagi.keanggotaan.st2.mapel, ["pk", "pu"]);
  assert.equal(setelahTerimaLagi.keanggotaan.st2.kelas, null);

  // Tolak tentor yang ditempatkan di tiga slot.
  const r = await putuskan(P, [{ uid: "st1", status: "ditolak" }]);
  keluaranSah("putuskan", r);
  assert.deepEqual(r.hasil, [{ uid: "st1", ok: true, peringatan: "Dikeluarkan dari slot A_pk, A_pu, B_pk." }]);
  let k = await keadaan(P);
  assert.equal(k.pendaftar.st1.status, "ditolak");
  assert.equal(k.pendaftar.st1.kelas, null);
  assert.equal(k.keanggotaan.st1, undefined, "keanggotaan program ini dihapus");
  assert.deepEqual(k.slot.A_pu.tentorUid, ["st2"]);
  assert.deepEqual(k.slot.A_pu.tentor, [{ uid: "st2", nama: "Nama st2" }]);
  assert.deepEqual(k.slot.A_pu.fasilitatorUid, ["sf1"], "anggota lain tidak berubah");
  assert.deepEqual(k.slot.A_pk.tentorUid, []);
  assert.deepEqual(k.slot.A_pk.tentor, []);
  assert.deepEqual(k.slot.A_pk.fasilitatorUid, ["sf1", "sf2"]);
  assert.deepEqual(k.slot.B_pk.tentor, [{ uid: "st2", nama: "Nama st2" }], "dokumen rusak menjadi konsisten");
  assert.deepEqual(k.slot.B_pk.tentorUid, ["st2"]);
  assert.deepEqual(k.slot.B_pu, sebelum.slot.B_pu, "slot yang tidak memuat staf itu tidak disentuh");
  assert.equal(k.program.jumlahTentor, 1);
  assert.deepEqual(k.keanggotaan.st2.mapel, ["pk", "pu"], "mapel staf lain tetap");
  periksaKonsistensi(k, P);

  // Mengulang menolak: tidak ada yang berubah, penghitung tidak berkurang lagi, tanpa peringatan.
  const ulang = await putuskan(P, [{ uid: "st1", status: "ditolak" }]);
  assert.deepEqual(ulang.hasil, [{ uid: "st1", ok: true }]);
  const kUlang = await keadaan(P);
  assert.deepEqual(tanpaDiperbarui(kUlang), tanpaDiperbarui(k));

  // Fasilitator kembali ke menunggu: keluar dari semua slot, keanggotaan menunggu tanpa mapel, penghitung tetap.
  const menunggu = await putuskan(P, [{ uid: "sf1", status: "menunggu" }]);
  assert.deepEqual(menunggu.hasil, [{ uid: "sf1", ok: true, peringatan: "Dikeluarkan dari slot A_pk, A_pu." }]);
  k = await keadaan(P);
  assert.equal(k.pendaftar.sf1.status, "menunggu");
  assert.equal(k.pendaftar.sf1.diputuskanOleh, null);
  assert.equal(k.pendaftar.sf1.diputuskanPada, null);
  assert.deepEqual(pilih(k.keanggotaan.sf1, ["status", "mapel", "peran"]), { status: "menunggu", mapel: [], peran: "fasilitator" });
  assert.deepEqual(k.slot.A_pu.fasilitatorUid, []);
  assert.deepEqual(k.slot.A_pk.fasilitatorUid, ["sf2"]);
  assert.deepEqual(k.slot.A_pk.fasilitator, [{ uid: "sf2", nama: "Nama sf2" }]);
  assert.equal(k.program.jumlahFasilitator, 2);
  assert.deepEqual(k.keanggotaan.sf2.mapel, ["pk"]);
  periksaKonsistensi(k, P);

  // Diterima kembali: tetap di luar slot (admin menempatkan lagi lewat aturSlot), mapel kosong.
  const terima = await putuskan(P, [{ uid: "sf1", status: "diterima" }]);
  assert.deepEqual(terima.hasil, [{ uid: "sf1", ok: true }]);
  k = await keadaan(P);
  assert.equal(k.pendaftar.sf1.diputuskanOleh, admin.uid);
  assert.deepEqual(pilih(k.keanggotaan.sf1, ["status", "mapel"]), { status: "diterima", mapel: [] });
  periksaKonsistensi(k, P);

  // Peserta tanpa absen: ditolak tanpa peringatan; dari diterima ke menunggu: kelas dan skor hilang.
  const tolakPeserta = await putuskan(P, [{ uid: "su1", status: "menunggu" }]);
  assert.deepEqual(tolakPeserta.hasil, [{ uid: "su1", ok: true }]);
  k = await keadaan(P);
  assert.equal(k.pendaftar.su1.kelas, null);
  assert.deepEqual(pilih(k.keanggotaan.su1, ["status", "kelas"]), { status: "menunggu", kelas: null });
  periksaKonsistensi(k, P);
});

test("putuskan peserta diterima ke menunggu: skor dihapus, kelas dikosongkan, absen tetap, penghitung tidak berubah", async () => {
  const P = "sel-balik";
  await semai(P, {
    pendaftar: [{ uid: "bk1", status: "diterima", kelas: "A" }],
    absen: [{ uid: "bk1", poinDasar: 10 }],
    skor: [{ uid: "bk1", kelas: "A", poin: 10, hadir: 1 }],
  });
  const r = await putuskan(P, [{ uid: "bk1", status: "menunggu" }]);
  assert.deepEqual(r.hasil, [{ uid: "bk1", ok: true, peringatan: "Orang ini punya absen." }]);
  const k = await keadaan(P);
  assert.equal(k.program.jumlahPendaftar, 1);
  assert.equal(k.skor.bk1, undefined);
  assert.equal(k.pendaftar.bk1.kelas, null);
  assert.equal(k.keanggotaan.bk1.status, "menunggu");
  assert.equal((await alur.bacaKoleksi(`program/${P}/absen`)).length, 1);
  periksaKonsistensi(k, P);
});

test("putuskan dari ditolak: kunci keanggotaan diambil lagi; ditolak bila masih terkunci di program lain yang aktif", async () => {
  const P = "sel-ditolak";
  await semai(P, {
    pendaftar: [
      { uid: "dt1", status: "ditolak" },
      { uid: "dt2", status: "ditolak" },
      { uid: "dt3", status: "ditolak" },
      { uid: "dt4", status: "ditolak" },
      { uid: "dt5", status: "ditolak", peran: "tentor" },
      { uid: "dt6", status: "ditolak" },
      { uid: "dt7", status: "ditolak" },
    ],
  });
  await semai("sel-lain-aktif", {});
  await semai("sel-lain-selesai", { program: { status: "selesai" } });
  await semai("sel-lain-lewat", { program: { berakhir: ts(Date.parse("2026-01-01T00:00:00Z")) } });
  await tulis([
    ["keanggotaan/dt2", dokKeanggotaan("dt2", { programId: "sel-lain-aktif", kelas: "A" })],
    ["keanggotaan/dt3", dokKeanggotaan("dt3", { programId: "sel-lain-selesai", kelas: "A" })],
    ["keanggotaan/dt4", dokKeanggotaan("dt4", { programId: "sel-program-hilang", kelas: "A" })],
    ["keanggotaan/dt6", dokKeanggotaan("dt6", { programId: P, status: "menunggu" })],
    ["keanggotaan/dt7", dokKeanggotaan("dt7", { programId: "sel-lain-lewat", kelas: "B" })],
  ]);
  const r = await putuskan(P, [
    { uid: "dt1", status: "diterima", kelas: "A" },
    { uid: "dt2", status: "diterima", kelas: "A" },
    { uid: "dt3", status: "diterima", kelas: "B" },
    { uid: "dt4", status: "diterima", kelas: "A" },
    { uid: "dt5", status: "menunggu" },
    { uid: "dt6", status: "menunggu" },
    { uid: "dt7", status: "diterima", kelas: "A" },
  ]);
  keluaranSah("putuskan", r);
  const h = hasilDari(r);
  assert.equal(h.dt1.ok, true, "tanpa keanggotaan lama: buat");
  assert.equal(h.dt2.ok, false);
  assert.equal(h.dt2.galat, "Orang ini sudah terdaftar di program lain.");
  for (const u of ["dt3", "dt4", "dt5", "dt6", "dt7"]) assert.equal(h[u].ok, true, `${u}: ${h[u].galat}`);

  let k = await keadaan(P);
  assert.deepEqual(pilih(k.keanggotaan.dt1, ["programId", "status", "kelas", "peran"]), { programId: P, status: "diterima", kelas: "A", peran: "peserta" });
  assert.equal(k.pendaftar.dt2.status, "ditolak", "tidak berubah");
  assert.equal((await alur.baca("keanggotaan/dt2")).programId, "sel-lain-aktif", "keanggotaan program lain tidak disentuh");
  assert.deepEqual(pilih(k.keanggotaan.dt3, ["programId", "kelas"]), { programId: P, kelas: "B" }, "program lama selesai: ditimpa");
  assert.equal(k.keanggotaan.dt4.programId, P, "program lama hilang: ditimpa");
  assert.equal(k.keanggotaan.dt7.programId, P, "program lama sudah lewat berakhir: ditimpa");
  assert.deepEqual(pilih(k.keanggotaan.dt5, ["peran", "status", "mapel", "kelas"]), { peran: "tentor", status: "menunggu", mapel: [], kelas: null });
  assert.deepEqual(pilih(k.keanggotaan.dt6, ["status", "kelas"]), { status: "menunggu", kelas: null });
  // Penghitung: dt1, dt3, dt4, dt6, dt7 peserta kembali (+5), tentor dt5 (+1).
  assert.deepEqual([k.program.jumlahPendaftar, k.program.jumlahTentor], [5, 1]);
  periksaKonsistensi(k, P);

  // Setelah program lain selesai, orang itu boleh diterima di sini.
  await tulis([["program/sel-lain-aktif", dokProgram({ status: "selesai" })]]);
  const lagi = await putuskan(P, [{ uid: "dt2", status: "diterima", kelas: "B" }]);
  assert.deepEqual(lagi.hasil, [{ uid: "dt2", ok: true }]);
  k = await keadaan(P);
  assert.equal(k.keanggotaan.dt2.programId, P);
  assert.equal(k.program.jumlahPendaftar, 6);
  periksaKonsistensi(k, P);
});

test("putuskan dari ditolak: kuota diperiksa dan ditegakkan; yang lebih dulu di daftar mendapat kuota; tanpa kuota baru tidak ada yang lolos", async () => {
  const P = "sel-kuota";
  await semai(P, {
    program: { kuota: 3, pendaftaran: { ...dokProgram().pendaftaran, tentor: { ...dokProgram().pendaftaran.tentor, kuota: 1 } } },
    pendaftar: [
      { uid: "kq1", status: "diterima", kelas: "A" },
      { uid: "kq2", status: "diterima", kelas: "A" },
      { uid: "ke1", status: "ditolak" },
      { uid: "ke2", status: "ditolak" },
      { uid: "ke3", status: "ditolak" },
      { uid: "kta", peran: "tentor", status: "diterima" },
      { uid: "ktb", peran: "tentor", status: "ditolak" },
      { uid: "ktc", peran: "tentor", status: "ditolak" },
    ],
  });
  const r = await putuskan(P, [
    { uid: "ke1", status: "diterima", kelas: "A" },
    { uid: "ke2", status: "diterima", kelas: "A" },
    { uid: "ke3", status: "menunggu" },
    { uid: "ktb", status: "menunggu" },
    { uid: "ktc", status: "diterima" },
  ]);
  keluaranSah("putuskan", r);
  const h = hasilDari(r);
  const peserta = ["ke1", "ke2", "ke3"].map((u) => h[u]);
  assert.equal(peserta.filter((x) => x.ok).length, 1, "kuota 3 dengan 2 terisi: tepat satu lolos");
  assert.equal(h.ke1.ok, true, "yang lebih dulu di daftar mendapat kuota (jalur kuota berjalan satu per satu)");
  for (const x of peserta.filter((y) => !y.ok)) assert.equal(x.galat, "Kuota penuh; naikkan kuota dulu.");
  for (const u of ["ktb", "ktc"]) {
    assert.equal(h[u].ok, false, `${u}: kuota tentor 1 sudah terisi`);
    assert.equal(h[u].galat, "Kuota penuh; naikkan kuota dulu.");
  }
  let k = await keadaan(P);
  assert.deepEqual([k.program.jumlahPendaftar, k.program.jumlahTentor], [3, 1]);
  periksaKonsistensi(k, P);

  // Kuota dinaikkan: yang tersisa lolos.
  await tulis([["program/" + P, { ...k.program, kuota: 10, pendaftaran: { ...k.program.pendaftaran, tentor: { ...k.program.pendaftaran.tentor, kuota: 5 } } }]]);
  const tersisa = ["ke1", "ke2", "ke3"].filter((u) => !h[u].ok);
  const lagi = await putuskan(P, [...tersisa.map((u) => ({ uid: u, status: "diterima", kelas: "B" })), { uid: "ktb", status: "menunggu" }]);
  assert.ok(lagi.hasil.every((x) => x.ok), JSON.stringify(lagi.hasil));
  k = await keadaan(P);
  assert.deepEqual([k.program.jumlahPendaftar, k.program.jumlahTentor], [5, 2]);
  periksaKonsistensi(k, P);
});

test("putuskan: menunggu ke diterima tidak diblokir kuota yang sudah terpakai (sudah dihitung)", async () => {
  const P = "sel-kuota-menunggu";
  await semai(P, { program: { kuota: 1 }, pendaftar: [{ uid: "km1" }] });
  const r = await putuskan(P, [{ uid: "km1", status: "diterima", kelas: "A" }]);
  assert.deepEqual(r.hasil, [{ uid: "km1", ok: true }]);
  const k = await keadaan(P);
  assert.equal(k.program.jumlahPendaftar, 1);
  periksaKonsistensi(k, P);
});

test("putuskan: penolakan dalam permintaan yang sama membebaskan kuota lebih dulu, walau terdaftar sesudah pemulihan", async () => {
  const P = "sel-kuota-urut";
  await semai(P, {
    program: { kuota: 2 },
    pendaftar: [
      { uid: "ku1", status: "diterima", kelas: "A" },
      { uid: "ku2", status: "diterima", kelas: "B" },
      { uid: "ku3", status: "ditolak" },
    ],
  });
  const r = await putuskan(P, [
    { uid: "ku3", status: "diterima", kelas: "A" },
    { uid: "ku1", status: "ditolak" },
  ]);
  keluaranSah("putuskan", r);
  assert.deepEqual(r.hasil, [{ uid: "ku3", ok: true }, { uid: "ku1", ok: true }]);
  const k = await keadaan(P);
  assert.equal(k.program.jumlahPendaftar, 2);
  assert.deepEqual([k.pendaftar.ku1.status, k.pendaftar.ku2.status, k.pendaftar.ku3.status], ["ditolak", "diterima", "diterima"]);
  periksaKonsistensi(k, P);
});

test("balapan: dua admin memulihkan orang berbeda untuk sisa kuota yang sama: tepat sebanyak sisa yang lolos", async () => {
  for (let ronde = 0; ronde < 3; ronde++) {
    const P = `sel-balap-kuota-${ronde}`;
    const u = (n) => `bk${ronde}${n}`;
    await semai(P, {
      program: { kuota: 3 },
      pendaftar: [
        { uid: u("a"), status: "diterima", kelas: "A" },
        { uid: u("b"), status: "diterima", kelas: "B" },
        ...[1, 2, 3, 4].map((n) => ({ uid: u(`r${n}`), status: "ditolak" })),
      ],
    });
    const pulihkan = (daftar, pelaku) => putuskan(P, daftar.map((n) => ({ uid: u(`r${n}`), status: "diterima", kelas: "A" })), pelaku);
    const hasil = await Promise.all([pulihkan([1, 2], admin), pulihkan([3, 4], admin2)]);
    const semua = hasil.flatMap((r) => r.hasil);
    for (const h of semua) {
      if (!h.ok) assert.ok(["Kuota penuh; naikkan kuota dulu.", SIBUK].includes(h.galat), `galat sah: ${h.galat}`);
    }
    const lolos = semua.filter((h) => h.ok).length;
    const k = await keadaan(P);
    assert.ok(lolos <= 1, `kuota 3 dengan 2 terisi: paling banyak satu lolos, ternyata ${lolos}`);
    assert.equal(k.program.jumlahPendaftar, 2 + lolos, "penghitung = terisi + yang lolos");
    assert.ok(k.program.jumlahPendaftar <= 3, "kuota tidak terlampaui");
    periksaKonsistensi(k, P);
    if (semua.every((h) => h.ok || h.galat === "Kuota penuh; naikkan kuota dulu.")) assert.equal(lolos, 1, `ronde ${ronde}: sisa satu kuota terpakai`);
  }
});

test("putuskan: orang yang statusnya sudah diubah admin lain sejak dilihat (`dasar`) ditolak sendiri, yang lain tetap berjalan (A-212)", async () => {
  const P = "sel-putus-dasar";
  await semai(P, {
    pendaftar: [
      { uid: "pd1", status: "diterima", kelas: "B" },
      { uid: "pd2", status: "diterima" },
      { uid: "pd3" },
      { uid: "pd4" },
      { uid: "pd5", status: "diterima", kelas: "A" },
    ],
  });
  const galatStatus = (kini) => `Status orang ini baru diubah admin lain menjadi ${kini}. Periksa lagi, lalu ulangi.`;
  const dari = (status) => ({ dasar: { status } });

  // Dialog "Tentukan kelas" admin 1 terbuka saat pd1 dan pd2 diterima; admin 2 lalu menolak pd1.
  await putuskan(P, [{ uid: "pd1", status: "ditolak" }], admin2);
  let r = await putuskan(P, [
    { uid: "pd1", status: "diterima", kelas: "A", ...dari("diterima") },
    { uid: "pd2", status: "diterima", kelas: "A", ...dari("diterima") },
  ]);
  keluaranSah("putuskan", r);
  assert.deepEqual(r.hasil, [{ uid: "pd1", ok: false, galat: galatStatus("tidak diterima") }, { uid: "pd2", ok: true }]);
  let k = await keadaan(P);
  assert.equal(k.pendaftar.pd1.status, "ditolak", "keputusan admin 2 tetap");
  assert.equal(k.keanggotaan.pd1, undefined);
  assert.equal(k.program.jumlahPendaftar, 4);
  assert.equal(k.pendaftar.pd2.kelas, "A");
  periksaKonsistensi(k, P);

  // Dua admin yang memutuskan hal yang sama sama-sama berhasil; keputusan yang berbeda dari yang tersimpan ditolak.
  const terima = [{ uid: "pd3", status: "diterima", ...dari("menunggu") }];
  assert.deepEqual((await putuskan(P, terima, admin2)).hasil, [{ uid: "pd3", ok: true }]);
  assert.deepEqual((await putuskan(P, terima)).hasil, [{ uid: "pd3", ok: true }]);
  await putuskan(P, [{ uid: "pd5", status: "menunggu" }], admin2);
  r = await putuskan(P, [
    { uid: "pd3", status: "ditolak", ...dari("menunggu") },
    { uid: "pd4", status: "ditolak", ...dari("menunggu") },
    { uid: "pd5", status: "ditolak", ...dari("diterima") },
  ]);
  assert.deepEqual(r.hasil, [
    { uid: "pd3", ok: false, galat: galatStatus("diterima") },
    { uid: "pd4", ok: true },
    { uid: "pd5", ok: false, galat: galatStatus("menunggu") },
  ]);
  k = await keadaan(P);
  assert.deepEqual(["pd3", "pd4", "pd5"].map((u) => k.pendaftar[u].status), ["diterima", "ditolak", "menunggu"]);
  periksaKonsistensi(k, P);

  // Tanpa `dasar` (portal yang terbuka sejak rilis lama): keputusan mutlak seperti sebelumnya.
  assert.deepEqual((await putuskan(P, [{ uid: "pd1", status: "diterima", kelas: "A" }])).hasil, [{ uid: "pd1", ok: true }]);
  k = await keadaan(P);
  assert.equal(k.keanggotaan.pd1.kelas, "A");
  periksaKonsistensi(k, P);
});

test("putuskan seminar: `dasar` berlaku sama seperti bimbel (A-212)", async () => {
  const P = "sel-putus-dasar-seminar";
  await semai(P, { seminar: true, pendaftar: [{ uid: "ds1", status: "diterima" }, { uid: "ds2" }] });
  await putuskan(P, [{ uid: "ds1", status: "ditolak" }], admin2);
  const r = await putuskan(P, [
    { uid: "ds1", status: "menunggu", dasar: { status: "diterima" } },
    { uid: "ds2", status: "diterima", dasar: { status: "menunggu" } },
  ]);
  assert.deepEqual(r.hasil, [
    { uid: "ds1", ok: false, galat: "Status orang ini baru diubah admin lain menjadi tidak diterima. Periksa lagi, lalu ulangi." },
    { uid: "ds2", ok: true },
  ]);
  const k = await keadaan(P);
  assert.deepEqual([k.pendaftar.ds1.status, k.pendaftar.ds2.status, k.program.jumlahPendaftar], ["ditolak", "diterima", 1]);
});

test("putuskan massal: 40 uid dengan sebagian gagal tidak membatalkan yang lain; lalu tolak 34 sekaligus menjaga penghitung", async () => {
  const P = "sel-massal";
  const uid = (n) => `m${String(n).padStart(2, "0")}`;
  await semai(P, { pendaftar: Array.from({ length: 37 }, (_, i) => ({ uid: uid(i + 1), menit: i })) });
  const keputusan = Array.from({ length: 40 }, (_, i) => {
    const n = i + 1;
    if (n <= 34) return { uid: uid(n), status: "diterima", kelas: n % 2 === 1 ? "A" : "B" };
    return { uid: uid(n), status: "diterima", kelas: "Z" };
  });
  const r = await putuskan(P, keputusan);
  keluaranSah("putuskan", r);
  assert.equal(r.hasil.length, 40);
  assert.deepEqual(r.hasil.map((h) => h.uid), keputusan.map((x) => x.uid), "urutan hasil mengikuti masukan");
  assert.equal(r.hasil.filter((h) => h.ok).length, 34);
  for (const h of r.hasil.slice(34, 37)) assert.deepEqual(pilih(h, ["ok", "galat"]), { ok: false, galat: "Kelas tidak dikenal." });
  for (const h of r.hasil.slice(37)) assert.deepEqual(pilih(h, ["ok", "galat"]), { ok: false, galat: "Pendaftar tidak ditemukan." });

  let k = await keadaan(P);
  for (let n = 1; n <= 34; n++) {
    assert.equal(k.pendaftar[uid(n)].status, "diterima", uid(n));
    assert.equal(k.pendaftar[uid(n)].kelas, n % 2 === 1 ? "A" : "B");
  }
  for (let n = 35; n <= 37; n++) assert.equal(k.pendaftar[uid(n)].status, "menunggu", `${uid(n)} tidak berubah`);
  assert.equal(k.program.jumlahPendaftar, 37);
  assert.equal(Object.keys(k.pendaftar).length, 37, "uid yang tidak ada tidak dibuat");
  periksaKonsistensi(k, P);

  const tolak = await putuskan(P, Array.from({ length: 34 }, (_, i) => ({ uid: uid(i + 1), status: "ditolak" })));
  assert.ok(tolak.hasil.every((h) => h.ok), JSON.stringify(tolak.hasil.filter((h) => !h.ok)));
  k = await keadaan(P);
  assert.equal(k.program.jumlahPendaftar, 3, "34 pengurangan serentak tidak ada yang hilang");
  assert.equal(Object.keys(k.keanggotaan).length, 3);
  periksaKonsistensi(k, P);
});

test("putuskan massal: batas 300 uid sekali panggil (terima semua lalu tolak semua)", async () => {
  const P = "sel-maks";
  const uid = (n) => `mk${String(n).padStart(3, "0")}`;
  await semai(P, { program: { kuota: 300 }, pendaftar: Array.from({ length: 300 }, (_, i) => ({ uid: uid(i + 1), menit: i })) });
  const terima = await putuskan(P, Array.from({ length: 300 }, (_, i) => ({ uid: uid(i + 1), status: "diterima", kelas: i % 2 === 0 ? "A" : "B" })));
  keluaranSah("putuskan", terima);
  assert.equal(terima.hasil.filter((h) => h.ok).length, 300, JSON.stringify(terima.hasil.filter((h) => !h.ok).slice(0, 3)));
  let k = await keadaan(P);
  assert.equal(Object.values(k.pendaftar).filter((p) => p.status === "diterima").length, 300);
  periksaKonsistensi(k, P);

  const tolak = await putuskan(P, Array.from({ length: 300 }, (_, i) => ({ uid: uid(i + 1), status: "ditolak" })));
  assert.equal(tolak.hasil.filter((h) => h.ok).length, 300, JSON.stringify(tolak.hasil.filter((h) => !h.ok).slice(0, 3)));
  k = await keadaan(P);
  assert.equal(k.program.jumlahPendaftar, 0, "300 pengurangan serentak: penghitung tepat");
  assert.deepEqual(Object.keys(k.keanggotaan), []);
  periksaKonsistensi(k, P);
});

test("putuskan dari ditolak: memulihkan 30 orang sekaligus (semua membaca dan menaikkan penghitung yang sama) berhasil tanpa kehilangan hitungan", async () => {
  const P = "sel-pulih-massal";
  const uid = (n) => `pm${String(n).padStart(2, "0")}`;
  await semai(P, { pendaftar: Array.from({ length: 30 }, (_, i) => ({ uid: uid(i + 1), status: "ditolak", menit: i })) });
  const r = await putuskan(P, Array.from({ length: 30 }, (_, i) => ({ uid: uid(i + 1), status: "diterima", kelas: i % 2 === 0 ? "A" : "B" })));
  keluaranSah("putuskan", r);
  assert.equal(r.hasil.filter((h) => h.ok).length, 30, JSON.stringify(r.hasil.filter((h) => !h.ok).slice(0, 3)));
  const k = await keadaan(P);
  assert.equal(k.program.jumlahPendaftar, 30, "30 kenaikan serentak: penghitung tepat");
  periksaKonsistensi(k, P);
});

test("putuskan seminar: hanya status dan penghitung; kelas diabaikan; tanpa keanggotaan, slot, atau skor", async () => {
  const P = "sel-seminar";
  await semai(P, {
    seminar: true,
    program: { kuota: 2 },
    pendaftar: [
      { uid: "sn1", status: "menunggu" },
      { uid: "sn2", status: "diterima" },
      { uid: "sn3", status: "ditolak" },
    ],
  });
  // Penuh (2 dari 2): memulihkan yang ditolak ditolak oleh kuota; menerima yang menunggu tidak memakai kuota baru.
  const r1 = await putuskan(P, [
    { uid: "sn3", status: "diterima" },
    { uid: "sn1", status: "diterima", kelas: "A" },
  ]);
  keluaranSah("putuskan", r1);
  assert.deepEqual(r1.hasil, [{ uid: "sn3", ok: false, galat: "Kuota penuh; naikkan kuota dulu." }, { uid: "sn1", ok: true }]);
  let k = await keadaan(P);
  assert.equal(k.pendaftar.sn1.status, "diterima");
  assert.equal("kelas" in k.pendaftar.sn1, false, "seminar tidak menulis kelas");
  assert.equal(k.program.jumlahPendaftar, 2);
  assert.deepEqual(Object.keys(k.keanggotaan), [], "seminar tidak menyentuh keanggotaan");
  assert.deepEqual(Object.keys(k.slot), []);
  assert.deepEqual(Object.keys(k.skor), []);

  const r2 = await putuskan(P, [{ uid: "sn2", status: "ditolak" }]);
  assert.deepEqual(r2.hasil, [{ uid: "sn2", ok: true }]);
  k = await keadaan(P);
  assert.equal(k.program.jumlahPendaftar, 1);
  const r3 = await putuskan(P, [{ uid: "sn3", status: "menunggu" }, { uid: "sn2", status: "ditolak" }]);
  assert.deepEqual(r3.hasil, [{ uid: "sn3", ok: true }, { uid: "sn2", ok: true }]);
  k = await keadaan(P);
  assert.equal(k.pendaftar.sn3.status, "menunggu");
  assert.equal(k.pendaftar.sn2.status, "ditolak");
  assert.equal(k.program.jumlahPendaftar, 2, "ditolak yang diulang tidak mengubah penghitung");
  assert.deepEqual(Object.keys(k.keanggotaan), []);
  const hitung = Object.values(k.pendaftar).filter((p) => p.status !== "ditolak").length;
  assert.equal(k.program.jumlahPendaftar, hitung);
});

// ---------------------------------------------------------------------------------------------
// putuskan: perbaikan dari tinjauan independen (temuan 3, 4, 7)
// ---------------------------------------------------------------------------------------------

// `proses` (transaksi satu uid, `PU.proses`) dipanggil langsung dengan bacaan luar yang BASI, seperti blok transaksi langsung pada tes daftar.
const prosesLangsung = (pid, programBasi, k) => dbAdmin.runTransaction((tx) => PU.proses(tx, dbAdmin, "uid-admin-uji", pid, programBasi, k));
const galatKode = (kode, pesan) => (e) => {
  assert.equal(e.code, kode, `${e.code}: ${e.message}`);
  if (pesan !== undefined) assert.equal(e.message, pesan);
  return true;
};

test("proses: program yang sudah dihapus atau selesai menurut bacaan terbaru ditolak di dalam transaksi, walau bacaan luar masih terbit (temuan 3)", async () => {
  const P = "sel-tx-status";
  await semai(P, { pendaftar: [{ uid: "tx1" }, { uid: "tx2", status: "diterima", kelas: "A" }] });
  const basi = await alur.baca(`program/${P}`);
  assert.equal(basi.status, "terbit");
  for (const [status, pesan] of [
    ["dihapus", "Program sedang dihapus."],
    ["selesai", "Program yang sudah selesai tidak bisa diubah."],
  ]) {
    await tulis([[`program/${P}`, { ...basi, status }]]);
    const awal = await keadaan(P);
    for (const k of [
      { uid: "tx1", status: "diterima", kelas: "A" },
      { uid: "tx1", status: "menunggu" },
      { uid: "tx2", status: "diterima" },
    ]) {
      await assert.rejects(prosesLangsung(P, basi, k), galatKode("failed-precondition", pesan), `${status} ${JSON.stringify(k)}`);
    }
    assert.deepEqual(await keadaan(P), awal, `${status}: tidak ada yang ditulis ke keanggotaan, skor, atau pendaftar`);
  }
  // kontrol: program terbit lagi, transaksi yang sama berhasil
  await tulis([[`program/${P}`, basi]]);
  await prosesLangsung(P, basi, { uid: "tx1", status: "diterima", kelas: "A" });
  const k = await keadaan(P);
  assert.equal(k.pendaftar.tx1.status, "diterima");
  assert.equal(k.keanggotaan.tx1.kelas, "A");
  periksaKonsistensi(k, P);
});

test("proses: kelas yang sudah dibuang dari program ditolak ('Kelas tidak dikenal.'), dan kelas lama tanpa kiriman kelas dikosongkan, menurut program terbaru (temuan 3)", async () => {
  const P = "sel-tx-kelas";
  await semai(P, {
    pendaftar: [{ uid: "tk1" }, { uid: "tk2", status: "diterima", kelas: "B" }],
    skor: [{ uid: "tk2", nama: "Siti A.", kelas: "B" }],
  });
  const basi = await alur.baca(`program/${P}`);
  assert.deepEqual(basi.kelas, ["A", "B"]);
  await tulis([[`program/${P}`, { ...basi, kelas: ["A"] }]]); // kelas B dibuang sesudah bacaan luar

  const awal = await keadaan(P);
  await assert.rejects(prosesLangsung(P, basi, { uid: "tk1", status: "diterima", kelas: "B" }), galatKode("invalid-argument", "Kelas tidak dikenal."));
  assert.deepEqual(await keadaan(P), awal, "kelas tak dikenal: tidak ada yang ditulis");

  await prosesLangsung(P, basi, { uid: "tk1", status: "diterima", kelas: "A" });
  // peserta berkelas B yang diputuskan ulang tanpa kelas: kelas lama sudah tidak dikenal, jadi null di ketiga tempat
  await prosesLangsung(P, basi, { uid: "tk2", status: "diterima" });
  const k = await keadaan(P);
  assert.equal(k.pendaftar.tk1.kelas, "A");
  assert.equal(k.pendaftar.tk2.kelas, null);
  assert.equal(k.keanggotaan.tk2.kelas, null);
  assert.equal(k.skor.tk2.kelas, null);
  periksaKonsistensi(k, P);
});

test("proses: jalur tolak (hanya menghapus) tidak bergantung pada bacaan program yang segar, jadi tetap berhasil dengan bacaan luar basi", async () => {
  const P = "sel-tx-tolak";
  await semai(P, { pendaftar: [{ uid: "tt1", status: "diterima", kelas: "A" }, { uid: "tt2", status: "menunggu" }] });
  const basi = await alur.baca(`program/${P}`);
  await prosesLangsung(P, basi, { uid: "tt1", status: "ditolak" });
  await prosesLangsung(P, basi, { uid: "tt2", status: "ditolak" });
  const k = await keadaan(P);
  assert.deepEqual([k.pendaftar.tt1.status, k.pendaftar.tt2.status], ["ditolak", "ditolak"]);
  assert.equal(k.program.jumlahPendaftar, 0);
  periksaKonsistensi(k, P);
});

test("balapan: simpan menghapus kelas B serentak dengan putuskan menerima ke kelas B; keadaan akhir tidak pernah menyisakan kelas yang sudah dibuang (temuan 1 dan 3)", async () => {
  for (let ronde = 0; ronde < 4; ronde++) {
    const P = `sel-balap-kelas-${ronde}`;
    const u = `bk${ronde}x`;
    await semai(P, { pendaftar: [{ uid: u }] });
    const hasil = await Promise.allSettled([
      putuskan(P, [{ uid: u, status: "diterima", kelas: "B" }], admin),
      admin2.panggil("kelolaProgram", { aksi: "simpan", programId: P, perubahan: { kelas: ["A"] } }),
    ]);
    for (const h of hasil) {
      if (h.status === "rejected") assert.ok(["failed-precondition", "aborted"].includes(kodeGalat(h)), `ronde ${ronde}: galat tak terduga ${h.reason}`);
    }
    const k = await keadaan(P);
    // apa pun pemenangnya: kelas yang menempel pada pendaftar, keanggotaan, dan skor selalu ada di program.kelas
    periksaKonsistensi(k, P);
    if (!k.program.kelas.includes("B")) assert.notEqual(k.pendaftar[u].kelas, "B", `ronde ${ronde}: kelas B sudah dibuang`);
    if (k.pendaftar[u].kelas === "B") assert.ok(k.program.kelas.includes("B"), `ronde ${ronde}: kelas B masih dipakai`);
  }
});

test("putuskan dari ditolak: kuota null atau 0 pada bimbel berarti penuh (sama dengan daftarProgram); seminar kuota 0 tetap tanpa batas (temuan 4)", async () => {
  const pesanPenuh = "Kuota penuh; naikkan kuota dulu.";
  for (const [nama, kuota] of [["nol", 0], ["null", null]]) {
    const P = `sel-kuota-${nama}-nol`;
    await semai(P, { program: { kuota }, pendaftar: [{ uid: `kn1${nama}`, status: "ditolak" }, { uid: `kn2${nama}`, status: "ditolak" }] });
    const r = await putuskan(P, [{ uid: `kn1${nama}`, status: "diterima", kelas: "A" }, { uid: `kn2${nama}`, status: "menunggu" }]);
    keluaranSah("putuskan", r);
    assert.deepEqual(r.hasil, [
      { uid: `kn1${nama}`, ok: false, galat: pesanPenuh },
      { uid: `kn2${nama}`, ok: false, galat: pesanPenuh },
    ]);
    const k = await keadaan(P);
    assert.equal(k.program.jumlahPendaftar, 0, "penghitung tidak berubah");
    assert.deepEqual([k.pendaftar[`kn1${nama}`].status, k.pendaftar[`kn2${nama}`].status], ["ditolak", "ditolak"]);
    periksaKonsistensi(k, P);
  }

  // staf: kuota tentor null atau 0 juga penuh
  for (const [nama, kuota] of [["nol", 0], ["null", null]]) {
    const P = `sel-kuota-staf-${nama}`;
    const p = dokProgram();
    await semai(P, { program: { pendaftaran: { ...p.pendaftaran, tentor: { ...p.pendaftaran.tentor, kuota } } }, pendaftar: [{ uid: `kt${nama}`, peran: "tentor", status: "ditolak" }] });
    const r = await putuskan(P, [{ uid: `kt${nama}`, status: "diterima" }]);
    assert.deepEqual(r.hasil, [{ uid: `kt${nama}`, ok: false, galat: pesanPenuh }], `kuota tentor ${nama}`);
  }

  // kuota yang cukup tetap meloloskan; kuota sama dengan terpakai penuh
  const P = "sel-kuota-cukup";
  await semai(P, { program: { kuota: 1 }, pendaftar: [{ uid: "kc1", status: "diterima", kelas: "A" }, { uid: "kc2", status: "ditolak" }] });
  assert.deepEqual((await putuskan(P, [{ uid: "kc2", status: "diterima", kelas: "A" }])).hasil, [{ uid: "kc2", ok: false, galat: pesanPenuh }]);
  await tulis([["program/" + P, { ...dokProgram(), kuota: 2, jumlahPendaftar: 1 }]]);
  assert.deepEqual((await putuskan(P, [{ uid: "kc2", status: "diterima", kelas: "A" }])).hasil, [{ uid: "kc2", ok: true }]);

  // seminar: kuota 0 atau kosong tetap tanpa batas (perilaku lama)
  for (const [nama, kuota] of [["nol", 0], ["kosong", undefined]]) {
    const S2 = `sel-kuota-seminar-${nama}`;
    await semai(S2, { seminar: true, program: kuota === undefined ? { kuota: null } : { kuota }, pendaftar: [{ uid: `ks${nama}`, status: "ditolak" }] });
    const r = await putuskan(S2, [{ uid: `ks${nama}`, status: "diterima" }]);
    assert.deepEqual(r.hasil, [{ uid: `ks${nama}`, ok: true }], `seminar kuota ${nama}`);
    assert.equal((await keadaan(S2)).program.jumlahPendaftar, 1);
  }
});

test("putuskan terima: skor yang tidak berubah tidak ditulis ulang; skor yang berubah ditulis (temuan 7)", async () => {
  const P = "sel-skor-sama";
  await semai(P, {
    pendaftar: [{ uid: "ss1", status: "diterima", kelas: "A", nama: "Siti Aminah" }],
    absen: [{ uid: "ss1", pertemuanId: "A_pu_1", poinDasar: 10 }],
    skor: [{ uid: "ss1", nama: "Siti A.", kelas: "A", poin: 10, hadir: 1 }],
  });
  const sebelum = await alur.baca(`program/${P}/skor/ss1`);
  const r = await putuskan(P, [{ uid: "ss1", status: "diterima", kelas: "A" }]);
  assert.deepEqual(r.hasil, [{ uid: "ss1", ok: true }]);
  const sesudah = await alur.baca(`program/${P}/skor/ss1`);
  assert.equal(ms(sesudah.diperbarui), ms(sebelum.diperbarui), "skor yang sama tidak ditulis ulang (diperbarui tidak bergerak)");
  assert.deepEqual(pilih(sesudah, ["nama", "kelas", "poin", "hadir"]), { nama: "Siti A.", kelas: "A", poin: 10, hadir: 1 });

  // kelas berpindah: skor.kelas ikut berubah, jadi ditulis ulang
  const pindah = await putuskan(P, [{ uid: "ss1", status: "diterima", kelas: "B" }]);
  assert.deepEqual(pindah.hasil, [{ uid: "ss1", ok: true }]);
  const dipindah = await alur.baca(`program/${P}/skor/ss1`);
  assert.equal(dipindah.kelas, "B");
  assert.notEqual(ms(dipindah.diperbarui), ms(sebelum.diperbarui), "skor yang berubah ditulis ulang");
  periksaKonsistensi(await keadaan(P), P);

  // sumber bertambah (absen baru): angka berubah, jadi ditulis ulang
  await tulis([[`program/${P}/absen/B_pk_1_ss1`, dokAbsen(P, { uid: "ss1", pertemuanId: "B_pk_1", poinDasar: 10 })]]);
  await putuskan(P, [{ uid: "ss1", status: "diterima", kelas: "B" }]);
  const dihitung = await alur.baca(`program/${P}/skor/ss1`);
  assert.deepEqual(pilih(dihitung, ["poin", "hadir"]), { poin: 20, hadir: 2 });
});

// ---------------------------------------------------------------------------------------------
// bagiKelas
// ---------------------------------------------------------------------------------------------

test("bagiKelas: peserta diterima tanpa kelas dibagi seimbang menurut urutan daftar; yang lain tidak disentuh; idempoten", async () => {
  const P = "sel-bagi";
  // Urutan daftar: b3, b1, b5, b2, b7, b4, b6 (menit naik).
  const urutan = ["b3", "b1", "b5", "b2", "b7", "b4", "b6"];
  await semai(P, {
    pendaftar: [
      ...urutan.map((uid, i) => ({ uid, status: "diterima", menit: i + 1 })),
      { uid: "bw1", status: "menunggu" },
      { uid: "bz1", status: "ditolak" },
      { uid: "bt1", peran: "tentor", status: "diterima" },
    ],
    skor: [{ uid: "b3", kelas: null, poin: 5, koreksi: 5 }],
  });
  const r = await bagiKelas(P);
  keluaranSah("bagiKelas", r);
  assert.deepEqual(r, { dibagi: 7 });
  let k = await keadaan(P);
  const kelas = (u) => k.pendaftar[u].kelas;
  assert.deepEqual(urutan.map(kelas), ["A", "B", "A", "B", "A", "B", "A"], "bergantian menurut urutan daftar");
  for (const u of urutan) assert.equal(k.keanggotaan[u].kelas, kelas(u), `${u}: keanggotaan.kelas`);
  assert.equal(k.skor.b3.kelas, "A", "skor yang ada ikut berkelas");
  assert.equal(k.skor.b3.poin, 5, "angka skor tidak berubah");
  assert.equal(k.pendaftar.bw1.kelas, null);
  assert.equal(k.pendaftar.bt1.kelas, null);
  assert.equal(k.keanggotaan.bt1.kelas, null);
  assert.equal(k.pendaftar.bz1.kelas, null);
  periksaKonsistensi(k, P);

  // Idempoten.
  const sebelum = tanpaDiperbarui(k);
  const lagi = await bagiKelas(P);
  assert.deepEqual(lagi, { dibagi: 0 });
  k = await keadaan(P);
  assert.deepEqual(tanpaDiperbarui(k), sebelum);

  // Peserta baru: yang sudah berkelas ikut dihitung (A 4, B 3), waktu daftar sama dipecah menurut uid.
  await tulis(
    ["c1", "c2", "c3", "c4"].flatMap((uid, i) => {
      const menit = i < 2 ? 20 : 21 + i;
      return [
        [`program/${P}/pendaftar/${uid}`, dokPendaftar(P, uid, { status: "diterima", menit })],
        [`keanggotaan/${uid}`, dokKeanggotaan(uid, { programId: P, kelas: null })],
      ];
    }),
  );
  await tulis([[`program/${P}`, { ...k.program, jumlahPendaftar: 12 }]]);
  const r2 = await bagiKelas(P);
  assert.deepEqual(r2, { dibagi: 4 });
  k = await keadaan(P);
  assert.deepEqual(["c1", "c2", "c3", "c4"].map((u) => k.pendaftar[u].kelas), ["B", "A", "B", "A"]);
  assert.equal(Object.values(k.pendaftar).filter((p) => p.kelas === "A").length, 6);
  assert.equal(Object.values(k.pendaftar).filter((p) => p.kelas === "B").length, 5);
  periksaKonsistensi(k, P);
});

test("bagiKelas: program tanpa kelas ditolak; tanpa calon dibagi nol", async () => {
  await semai("sel-bagi-tanpa-kelas", { program: { kelas: [] }, pendaftar: [{ uid: "bk-1", status: "diterima" }] });
  const g = await galatDari(bagiKelas("sel-bagi-tanpa-kelas"));
  assert.equal(g?.code, "failed-precondition");
  assert.equal(g.message, "Program belum punya kelas.");
  assert.equal((await alur.baca("program/sel-bagi-tanpa-kelas/pendaftar/bk-1")).kelas, null);

  await semai("sel-bagi-kosong", { pendaftar: [{ uid: "bq-1" }, { uid: "bq-2", status: "diterima", kelas: "B" }] });
  assert.deepEqual(await bagiKelas("sel-bagi-kosong"), { dibagi: 0 });
  assert.equal((await alur.baca("program/sel-bagi-kosong/pendaftar/bq-2")).kelas, "B", "kelas yang ada dipertahankan");
});

test("bagiKelas: peserta yang kelasnya sudah tidak ada di program ikut dibagi, beserta keanggotaan dan skornya; kelas yang sah tetap (A-212)", async () => {
  const P = "sel-bagi-yatim";
  await semai(P, {
    program: { kelas: ["A", "C"] },
    pendaftar: [
      { uid: "by1", status: "diterima", kelas: "B", menit: 1 },
      { uid: "by2", status: "diterima", kelas: "A", menit: 2 },
      { uid: "by3", status: "diterima", menit: 3 },
    ],
    skor: [{ uid: "by1", kelas: "B", poin: 7, koreksi: 7 }, { uid: "by2", kelas: "A" }],
  });
  assert.deepEqual(await bagiKelas(P), { dibagi: 2 });
  const k = await keadaan(P);
  // Kelas B tidak ikut dihitung: A berisi 1 dan C kosong, jadi by1 ke C, lalu by3 ke A.
  assert.deepEqual(["by1", "by2", "by3"].map((u) => k.pendaftar[u].kelas), ["C", "A", "A"]);
  assert.deepEqual([k.skor.by1.kelas, k.skor.by1.poin, k.skor.by2.kelas], ["C", 7, "A"]);
  periksaKonsistensi(k, P);
  assert.deepEqual(await bagiKelas(P), { dibagi: 0 });
});

test("terapkanKelas: kelas yang dibuang sesudah daftar kelas dibaca ditolak di dalam transaksi, tanpa tulisan (A-212)", async () => {
  const P = "sel-bagi-basi";
  await semai(P, { program: { kelas: ["A"] }, pendaftar: [{ uid: "bb1", status: "diterima" }, { uid: "bb2", status: "diterima", kelas: "A" }] });
  const program = await alur.baca(`program/${P}`);
  const awal = await keadaan(P);
  const pesan = "Daftar kelas baru diubah admin lain. Tekan Bagi kelas otomatis sekali lagi.";
  await assert.rejects(BK.terapkanKelas(dbAdmin, P, "bb1", "B"), galatKode("failed-precondition", pesan));
  assert.equal(await BK.terapkanKelas(dbAdmin, P, "bb2", "B"), false, "yang sudah berkelas sah dilewati, bukan digagalkan");
  await tulis([[`program/${P}`, { ...program, status: "dihapus" }]]);
  await assert.rejects(BK.terapkanKelas(dbAdmin, P, "bb1", "A"), galatKode("failed-precondition", "Program sedang dihapus."));
  await tulis([[`program/${P}`, program]]);
  assert.deepEqual(tanpaDiperbarui(await keadaan(P)), tanpaDiperbarui(awal), "tidak ada yang ditulis");
  assert.equal(await BK.terapkanKelas(dbAdmin, P, "bb1", "A"), true);
  periksaKonsistensi(await keadaan(P), P);
});

// ---------------------------------------------------------------------------------------------
// aturSlot
// ---------------------------------------------------------------------------------------------

const PESERTA_SLOT = [
  { uid: "at1", peran: "tentor", status: "diterima", nama: "Budi Santoso", tampilTim: true },
  { uid: "at2", peran: "tentor", status: "diterima", nama: "Citra Dewi Lestari", tampilTim: false },
  { uid: "at3", peran: "tentor", status: "menunggu", nama: "Eko Prasetyo" },
  { uid: "at4", peran: "tentor", status: "ditolak", nama: "Fajar Nugroho" },
  { uid: "af1", peran: "fasilitator", status: "diterima", nama: "Dewi Anggraini", tampilTim: true },
  { uid: "af2", peran: "fasilitator", status: "diterima", nama: "Gita Permata", tampilTim: false },
  { uid: "ap1", status: "diterima", kelas: "A", nama: "Hana Putri" },
];

test("aturSlot: menempatkan staf, nama mengikuti persetujuan tampil tim, mapel dihitung dari gabungan slot, peringatan lunak", async () => {
  const P = "sel-slot";
  await semai(P, { pendaftar: PESERTA_SLOT });
  const r = await aturSlot(P, [
    { slotId: "A_pu", tentor: ["at1", "at2"], fasilitator: ["af1"] },
    { slotId: "B_pu", tentor: ["at1"], fasilitator: [] },
    { slotId: "A_pk", tentor: ["at2"], fasilitator: ["af1", "af2"] },
    { slotId: "B_pk", tentor: [], fasilitator: ["af2"] },
  ]);
  keluaranSah("aturSlot", r);
  assert.equal(r.diperbarui, 4);
  assert.deepEqual(r.peringatan, [
    "Slot B_pk belum punya tentor.",
    "Budi Santoso ditempatkan di 2 slot (A_pu, B_pu).",
    "Citra Dewi Lestari ditempatkan di 2 slot (A_pk, A_pu).",
    "Dewi Anggraini memegang 2 mapel (pk, pu); biasanya satu fasilitator untuk satu mapel.",
  ]);
  const k = await keadaan(P);
  assert.deepEqual(k.slot.A_pu.tentor, [{ uid: "at1", nama: "Budi Santoso" }, { uid: "at2", nama: "Citra D." }], "setuju tampil tim: lengkap; selain itu singkat");
  assert.deepEqual(k.slot.A_pu.tentorUid, ["at1", "at2"]);
  assert.deepEqual(k.slot.A_pu.fasilitator, [{ uid: "af1", nama: "Dewi Anggraini" }]);
  assert.deepEqual(k.slot.A_pk.fasilitator, [{ uid: "af1", nama: "Dewi Anggraini" }, { uid: "af2", nama: "Gita P." }]);
  assert.deepEqual(k.slot.B_pk.tentor, []);
  assert.deepEqual(k.slot.B_pk.fasilitatorUid, ["af2"]);
  assert.deepEqual(pilih(k.slot.A_pu, ["kelas", "mapel"]), { kelas: "A", mapel: "pu" }, "kelas dan mapel slot tidak berubah");
  assert.ok(ms(k.slot.A_pu.diperbarui) > BASIS, "diperbarui dari jam server");
  assert.deepEqual(k.slot.A_ppu.tentorUid, [], "slot yang tidak disebut tidak disentuh");
  assert.deepEqual(k.keanggotaan.at1.mapel, ["pu"], "dua slot satu mapel: satu mapel");
  assert.deepEqual(k.keanggotaan.at2.mapel, ["pk", "pu"]);
  assert.deepEqual(k.keanggotaan.af1.mapel, ["pk", "pu"]);
  assert.deepEqual(k.keanggotaan.af2.mapel, ["pk"], "dua kelas satu mapel: satu mapel (tanpa peringatan)");
  assert.deepEqual(k.keanggotaan.at3.mapel, []);
  periksaKonsistensi(k, P);

  // Menyebut lagi isi yang sama: keadaan sama (idempoten); peringatan sama.
  const ulang = await aturSlot(P, [{ slotId: "A_pu", tentor: ["at1", "at2"], fasilitator: ["af1"] }]);
  assert.equal(ulang.diperbarui, 1);
  assert.deepEqual(tanpaDiperbarui(await keadaan(P)), tanpaDiperbarui(k));
});

test("aturSlot: semua-atau-tidak, satu uid tidak sah membatalkan seluruh permintaan (pesan kontrak)", async () => {
  const P = "sel-slot-semua";
  await semai(P, { pendaftar: PESERTA_SLOT, slot: { A_pu: { tentor: ["at1"] } } });
  const awal = await keadaan(P);
  const sah = { slotId: "A_pk", tentor: ["at2"], fasilitator: ["af1"] };
  const kasus = [
    ["tentor belum diterima", { slotId: "B_pu", tentor: ["at3"], fasilitator: [] }, "Eko Prasetyo belum diterima sebagai tentor."],
    ["tentor ditolak", { slotId: "B_pu", tentor: ["at4"], fasilitator: [] }, "Fajar Nugroho belum diterima sebagai tentor."],
    ["peran salah: fasilitator di larik tentor", { slotId: "B_pu", tentor: ["af1"], fasilitator: [] }, "Dewi Anggraini belum diterima sebagai tentor."],
    ["peran salah: tentor di larik fasilitator", { slotId: "B_pu", tentor: [], fasilitator: ["at1"] }, "Budi Santoso belum diterima sebagai fasilitator."],
    ["peserta di larik tentor", { slotId: "B_pu", tentor: ["ap1"], fasilitator: [] }, "Hana Putri belum diterima sebagai tentor."],
    ["uid tanpa pendaftar", { slotId: "B_pu", tentor: ["hantu1"], fasilitator: [] }, "hantu1 belum diterima sebagai tentor."],
  ];
  for (const [nama, tidakSah, pesan] of kasus) {
    // Satu butir sah diletakkan sebelum dan sesudah butir yang tidak sah.
    for (const susunan of [[sah, tidakSah], [tidakSah, sah]]) {
      const g = await galatDari(aturSlot(P, susunan));
      assert.equal(g?.code, "failed-precondition", nama);
      assert.equal(g.message, pesan, nama);
      assert.deepEqual(await keadaan(P), awal, `${nama}: tidak ada yang berubah (semua-atau-tidak)`);
    }
  }
  const tidakAda = await galatDari(aturSlot(P, [sah, { slotId: "Z_pu", tentor: [], fasilitator: [] }]));
  assert.equal(tidakAda?.code, "not-found");
  assert.equal(tidakAda.message, "Slot tidak ditemukan.");
  assert.deepEqual(await keadaan(P), awal, "slot tidak ditemukan membatalkan semuanya");
});

test("aturSlot: pindah dan ganti penempatan menghitung ulang keanggotaan.mapel yang masuk DAN yang keluar", async () => {
  const P = "sel-slot-pindah";
  await semai(P, { pendaftar: PESERTA_SLOT });
  const mapel = async (uid) => (await alur.baca(`keanggotaan/${uid}`)).mapel;

  await aturSlot(P, [{ slotId: "A_pu", tentor: ["at1"], fasilitator: [] }, { slotId: "B_pu", tentor: ["at1"], fasilitator: [] }]);
  assert.deepEqual(await mapel("at1"), ["pu"]);

  // B_pu diganti at2: at1 tinggal di A_pu (masih pu); at2 masuk pu.
  await aturSlot(P, [{ slotId: "B_pu", tentor: ["at2"], fasilitator: [] }]);
  assert.deepEqual(await mapel("at1"), ["pu"], "masih di A_pu");
  assert.deepEqual(await mapel("at2"), ["pu"]);
  periksaKonsistensi(await keadaan(P), P);

  // A_pu juga diganti at2: at1 keluar dari semua slot, mapel kosong.
  const r = await aturSlot(P, [{ slotId: "A_pu", tentor: ["at2"], fasilitator: [] }]);
  assert.deepEqual(r.peringatan, ["Citra Dewi Lestari ditempatkan di 2 slot (A_pu, B_pu)."]);
  assert.deepEqual(await mapel("at1"), [], "keluar dari semua slot");
  assert.deepEqual(await mapel("at2"), ["pu"], "dua slot satu mapel");

  // Pindah mapel: at2 hanya di A_pk.
  await aturSlot(P, [
    { slotId: "A_pu", tentor: [], fasilitator: [] },
    { slotId: "B_pu", tentor: [], fasilitator: [] },
    { slotId: "A_pk", tentor: ["at2"], fasilitator: [] },
  ]);
  assert.deepEqual(await mapel("at2"), ["pk"]);

  // Mengosongkan slot: peringatan slot tanpa tentor, fasilitator yang keluar kehilangan mapel.
  await aturSlot(P, [{ slotId: "A_pk", tentor: [], fasilitator: ["af1"] }]);
  assert.deepEqual(await mapel("at2"), []);
  assert.deepEqual(await mapel("af1"), ["pk"]);
  const kosong = await aturSlot(P, [{ slotId: "A_pk", tentor: [], fasilitator: [] }]);
  assert.deepEqual(kosong.peringatan, ["Slot A_pk belum punya tentor."]);
  assert.deepEqual(await mapel("af1"), []);
  const k = await keadaan(P);
  assert.deepEqual(k.slot.A_pk.tentorUid, []);
  assert.deepEqual(k.slot.A_pk.fasilitatorUid, []);
  periksaKonsistensi(k, P);
});

test("aturSlot: slot kelas atau mapel yang sudah tidak ada di struktur hanya boleh dikosongkan (A-206)", async () => {
  const P = "sel-slot-yatim";
  const LUAR = "Slot ini sudah tidak ada di struktur. Tekan Selaraskan pertemuan di langkah Struktur.";
  const dasar = dokProgram();
  await semai(P, {
    program: { kelas: ["A"], mapel: dasar.mapel.filter((m) => m.id !== "pk") },
    pendaftar: PESERTA_SLOT,
    slot: { B_pu: { tentor: ["at1", "at2"], fasilitator: ["af1"] } },
  });
  const awal = await keadaan(P);
  for (const [nama, slot] of [
    ["kelas sudah dihapus", { slotId: "B_ppu", tentor: ["at1"], fasilitator: [] }],
    ["mapel sudah dihapus", { slotId: "A_pk", tentor: ["at1"], fasilitator: [] }],
    ["fasilitator", { slotId: "A_pk", tentor: [], fasilitator: ["af1"] }],
    ["orang baru di samping yang lama", { slotId: "B_pu", tentor: ["at1", "at2"], fasilitator: ["af1", "af2"] }],
  ]) {
    const g = await galatDari(aturSlot(P, [{ slotId: "A_pu", tentor: ["at1"], fasilitator: [] }, slot]));
    assert.equal(g?.code, "failed-precondition", nama);
    assert.equal(g.message, LUAR, nama);
    assert.deepEqual(await keadaan(P), awal, `${nama}: tidak ada yang berubah (semua-atau-tidak)`);
  }

  // Orangnya dikeluarkan satu per satu, lalu slotnya kosong.
  await aturSlot(P, [{ slotId: "B_pu", tentor: ["at2"], dasar: { tentor: ["at1", "at2"] } }]);
  const satu = await alur.baca(`program/${P}/slot/B_pu`);
  assert.deepEqual([satu.tentorUid, satu.fasilitatorUid], [["at2"], ["af1"]]);
  assert.deepEqual((await alur.baca("keanggotaan/at1")).mapel, []);
  const kosong = await aturSlot(P, [{ slotId: "B_pu", tentor: [], fasilitator: [] }, { slotId: "A_pk", tentor: [], fasilitator: [] }]);
  assert.deepEqual(kosong, { diperbarui: 2, peringatan: [] }, "slot yang memang harus kosong tidak disebut belum punya tentor");
  const k = await keadaan(P);
  assert.deepEqual([k.slot.B_pu.tentorUid, k.slot.B_pu.fasilitatorUid], [[], []]);
  assert.deepEqual(k.keanggotaan.at2.mapel, []);
  // Slot di dalam struktur tetap bisa diisi.
  await aturSlot(P, [{ slotId: "A_pu", tentor: ["at1"], fasilitator: ["af1"] }]);
  assert.deepEqual((await alur.baca("keanggotaan/at1")).mapel, ["pu"]);
});

test("aturSlot: hanya peran yang dikirim yang berubah; orang di peran lain dan aksesnya tetap (A-208)", async () => {
  const P = "sel-slot-peran";
  await semai(P, { pendaftar: PESERTA_SLOT, slot: { A_pu: { fasilitator: ["af1"] }, B_pu: { fasilitator: ["af1"] }, A_pk: { fasilitator: ["af1"] } } });
  const r = await aturSlot(P, [{ slotId: "A_pu", tentor: ["at1"], dasar: { tentor: [] } }]);
  keluaranSah("aturSlot", r);
  assert.deepEqual(r, { diperbarui: 1, peringatan: ["Nama af1 memegang 2 mapel (pk, pu); biasanya satu fasilitator untuk satu mapel."] });
  let k = await keadaan(P);
  assert.deepEqual(k.slot.A_pu.tentor, [{ uid: "at1", nama: "Budi Santoso" }]);
  assert.deepEqual(k.slot.A_pu.fasilitator, [{ uid: "af1", nama: "Nama af1" }], "apa adanya, termasuk namanya");
  assert.deepEqual(k.keanggotaan.af1.mapel, ["pk", "pu"]);
  periksaKonsistensi(k, P);

  // Sebaliknya: mengosongkan fasilitator tidak menyentuh tentornya.
  await aturSlot(P, [{ slotId: "A_pu", fasilitator: [], dasar: { fasilitator: ["af1"] } }, { slotId: "B_pu", fasilitator: [], dasar: { fasilitator: ["af1"] } }]);
  k = await keadaan(P);
  assert.deepEqual([k.slot.A_pu.tentorUid, k.slot.A_pu.fasilitatorUid, k.slot.B_pu.fasilitatorUid], [["at1"], [], []]);
  assert.deepEqual([k.keanggotaan.at1.mapel, k.keanggotaan.af1.mapel], [["pu"], ["pk"]]);
  periksaKonsistensi(k, P);
});

test("aturSlot: isi yang sudah diubah orang lain sejak dilihat admin ditolak tanpa tulisan (A-208)", async () => {
  const P = "sel-slot-dasar";
  await semai(P, { pendaftar: PESERTA_SLOT, slot: { A_pu: { tentor: ["at1"], fasilitator: ["af1"] } } });
  const awal = await keadaan(P);
  for (const [nama, slot] of [
    ["mengisi", { slotId: "A_pu", tentor: ["at2"], dasar: { tentor: [] } }],
    ["mengosongkan", { slotId: "A_pu", tentor: [], dasar: { tentor: ["at2"] } }],
    ["satu dari dua peran", { slotId: "A_pu", tentor: ["at2"], fasilitator: ["af2"], dasar: { tentor: ["at1"], fasilitator: [] } }],
  ]) {
    const g = await galatDari(aturSlot(P, [{ slotId: "A_pk", tentor: ["at2"], dasar: { tentor: [] } }, slot]));
    assert.equal(g?.code, "failed-precondition", nama);
    assert.equal(g.message, "Penempatan PU kelas A baru diubah orang lain. Periksa lagi, lalu simpan ulang.", nama);
    assert.deepEqual(await keadaan(P), awal, `${nama}: tidak ada yang berubah (semua-atau-tidak)`);
  }

  const dua = [{ slotId: "A_pu", tentor: ["at1", "at2"], dasar: { tentor: ["at1"] } }];
  await aturSlot(P, dua);
  await aturSlot(P, dua); // kirim ulang sesudah koneksi putus: isinya sudah tersimpan
  await aturSlot(P, [{ slotId: "A_pu", tentor: [], dasar: { tentor: ["at2", "at1"] } }]); // urutan orang diabaikan
  const k = await keadaan(P);
  assert.deepEqual([k.slot.A_pu.tentorUid, k.slot.A_pu.fasilitatorUid], [[], ["af1"]]);
  periksaKonsistensi(k, P);
});

test("aturSlot: orang yang masih tercatat di peran lain slot itu ditolak sebagai duplikat (A-208)", async () => {
  const P = "sel-slot-lintas-peran";
  await semai(P, { pendaftar: PESERTA_SLOT, slot: { A_pu: { fasilitator: ["at1"] } } });
  const awal = await keadaan(P);
  const g = await galatDari(aturSlot(P, [{ slotId: "A_pu", tentor: ["at1"], dasar: { tentor: [] } }]));
  assert.equal(g?.code, "invalid-argument");
  assert.equal(g.message, "Daftar memuat duplikat.");
  assert.deepEqual(await keadaan(P), awal);
});

test("aturSlot: staf yang slot lamanya rusak, dan keanggotaan program lain tidak disentuh", async () => {
  const P = "sel-slot-rusak";
  await semai(P, {
    pendaftar: [
      { uid: "ar1", peran: "tentor", status: "diterima", nama: "Budi Santoso" },
      { uid: "ar2", peran: "tentor", status: "diterima", nama: "Citra Lestari", anggota: false },
    ],
    // ar1 hanya tercantum di larik *Uid (rusak); dokumen menjadi konsisten setelah ditulis ulang.
    slot: { A_pu: { tentor: [], tentorUid: ["ar1"] } },
  });
  await tulis([["keanggotaan/ar2", dokKeanggotaan("ar2", { programId: "sel-lain-aktif", peran: "tentor", mapel: ["pm"] })]]);
  const r = await aturSlot(P, [{ slotId: "A_pu", tentor: ["ar2"], fasilitator: [] }]);
  assert.equal(r.diperbarui, 1);
  const k = await keadaan(P);
  assert.deepEqual(k.slot.A_pu.tentor, [{ uid: "ar2", nama: "Citra L." }]);
  assert.deepEqual(k.slot.A_pu.tentorUid, ["ar2"]);
  assert.deepEqual(k.keanggotaan.ar1.mapel, [], "ar1 yang keluar dari slot rusak dihitung ulang");
  const lain = await alur.baca("keanggotaan/ar2");
  assert.equal(lain.programId, "sel-lain-aktif", "keanggotaan program lain tidak disentuh");
  assert.deepEqual(lain.mapel, ["pm"]);
});

// ---------------------------------------------------------------------------------------------
// bangunSkorUntuk (langsung lewat Admin SDK di dalam transaksi)
// ---------------------------------------------------------------------------------------------

const bangunSkor = (pid, uid, opsi) => dbAdmin.runTransaction((tx) => KS.bangunSkorUntuk(tx, dbAdmin, pid, uid, opsi));
const bacaSkor = (pid, uid) => alur.baca(`program/${pid}/skor/${uid}`);

test("bangunSkorUntuk: membangun dari absen, koreksi, dan abstrak diterima; tx.set mengganti seluruh dokumen; hasil sama bila diulang", async () => {
  const P = "sel-bs-bangun";
  await semai(P, {
    pendaftar: [{ uid: "bs1", status: "diterima", kelas: "B", nama: "Siti Aminah" }],
    absen: [
      { uid: "bs1", pertemuanId: "B_pu_1", poinDasar: 10, poinBonus: 3 },
      { uid: "bs1", pertemuanId: "A_pk_1", poinDasar: 12, poinBonus: 0, lintas: true },
      { uid: "bs2", pertemuanId: "B_pu_1", poinDasar: 10, poinBonus: 5 },
    ],
    koreksi: [{ uid: "bs1", delta: -4 }, { uid: "bs1", delta: 9 }, { uid: "bs2", delta: 50 }],
    abstrak: [
      { uid: "bs1", pertemuanId: "B_pu_1", status: "diterima", poin: 5 },
      { uid: "bs1", pertemuanId: "A_pk_1", status: "ditolak", poin: 5 },
      { uid: "bs1", pertemuanId: "A_pu_1", status: "diajukan", poin: 0 },
    ],
    skor: [{ uid: "bs1", poin: 999, hadir: 99, kelas: "A", nama: "Basi", uji: false }],
  });
  const h = await bangunSkor(P, "bs1");
  assert.equal(h.aksi, "ditulis");
  assert.equal(h.berubah, true);
  const diharapkan = { uid: "bs1", nama: "Siti A.", kelas: "B", hadir: 2, lintas: 1, bonus: 3, abstrak: 5, hadiah: 0, koreksi: 5, poin: 22 + 3 + 5 + 5 };
  assert.deepEqual(h.skor, diharapkan);
  const tersimpan = await bacaSkor(P, "bs1");
  assert.deepEqual(pilih(tersimpan, Object.keys(diharapkan)), diharapkan);
  assert.ok(tersimpan.diperbarui, "diperbarui ditulis");
  assert.equal("uji" in tersimpan, false, "tx.set mengganti seluruh dokumen lama");
  assert.deepEqual(S.periksaBentukDokumen("skor", tersimpan, "bs1"), []);

  const ulang = await bangunSkor(P, "bs1");
  assert.equal(ulang.aksi, "ditulis");
  assert.equal(ulang.berubah, false, "angka sama dengan yang tersimpan");
  assert.deepEqual(pilih(await bacaSkor(P, "bs1"), Object.keys(diharapkan)), diharapkan);
});

test("bangunSkorUntuk: tanpa sumber skor contoh tidak ditimpa, skor biasa menjadi nol, skor nol hanya bila diminta", async () => {
  const P = "sel-bs-kosong";
  await semai(P, {
    pendaftar: ["bu1", "bu2", "bu3", "bu4"].map((uid) => ({ uid, status: "diterima", kelas: "A" })),
    skor: [
      { uid: "bu1", poin: 25, hadir: 20, abstrak: 5, uji: true },
      { uid: "bu2", poin: 40, hadir: 4 },
    ],
  });
  const uji = await bangunSkor(P, "bu1", { buatBilaKosong: true });
  assert.deepEqual(pilih(uji, ["aksi", "alasan", "berubah"]), { aksi: "dilewati", alasan: "skorUji", berubah: false });
  const lama = await bacaSkor(P, "bu1");
  assert.deepEqual(pilih(lama, ["poin", "hadir", "abstrak", "uji", "nama"]), { poin: 25, hadir: 20, abstrak: 5, uji: true, nama: "Rani C." });

  const biasaNol = await bangunSkor(P, "bu2");
  assert.equal(biasaNol.aksi, "ditulis");
  assert.equal(biasaNol.berubah, true);
  assert.deepEqual(pilih(await bacaSkor(P, "bu2"), ["poin", "hadir", "kelas"]), { poin: 0, hadir: 0, kelas: "A" });

  const kosong = await bangunSkor(P, "bu3");
  assert.deepEqual(pilih(kosong, ["aksi", "alasan"]), { aksi: "dilewati", alasan: "kosong" });
  assert.equal(await bacaSkor(P, "bu3"), undefined, "tanpa apa-apa tidak ada skor yang dibuat");
  const nol = await bangunSkor(P, "bu3", { buatBilaKosong: true });
  assert.equal(nol.aksi, "ditulis");
  assert.deepEqual(pilih(await bacaSkor(P, "bu3"), ["uid", "nama", "kelas", "poin", "hadir", "lintas", "bonus", "abstrak", "koreksi"]), {
    uid: "bu3",
    nama: "Siti A.",
    kelas: "A",
    poin: 0,
    hadir: 0,
    lintas: 0,
    bonus: 0,
    abstrak: 0,
    koreksi: 0,
  });
});

test("bangunSkorUntuk: bukan anggota program ini dilewati; nama tampil, opsi anggota dan program, dan galat program hilang", async () => {
  const P = "sel-bs-anggota";
  await semai(P, {
    program: { tampilNama: "lengkap" },
    pendaftar: [{ uid: "ba1", status: "diterima", kelas: "A", nama: "Muhammad Rizky Pratama" }],
    absen: [
      { uid: "ba1", pertemuanId: "A_pu_1", poinDasar: 10 },
      { uid: "ba2", pertemuanId: "A_pu_1", poinDasar: 10 },
      { uid: "ba3", pertemuanId: "A_pu_1", poinDasar: 10 },
    ],
  });
  await tulis([["keanggotaan/ba3", dokKeanggotaan("ba3", { programId: "sel-lain-aktif", kelas: "A" })]]);

  const lengkap = await bangunSkor(P, "ba1");
  assert.equal(lengkap.skor.nama, "Muhammad Rizky Pratama", "tampilNama lengkap");
  const tanpaAnggota = await bangunSkor(P, "ba2");
  assert.deepEqual(pilih(tanpaAnggota, ["aksi", "alasan"]), { aksi: "dilewati", alasan: "bukanAnggota" });
  assert.equal(await bacaSkor(P, "ba2"), undefined);
  const programLain = await bangunSkor(P, "ba3");
  assert.deepEqual(pilih(programLain, ["aksi", "alasan"]), { aksi: "dilewati", alasan: "bukanAnggota" });
  assert.equal(await bacaSkor(P, "ba3"), undefined);

  // Pemanggil yang menulis keanggotaan di transaksi yang sama menyuplai nama dan kelas SETELAH transaksinya.
  const lewatOpsi = await bangunSkor(P, "ba2", { anggota: { nama: "Budi Santoso", kelas: "B" }, program: { tampilNama: "singkat", poin: { hadir: 7, lintasKelas: 0 } } });
  assert.equal(lewatOpsi.aksi, "ditulis");
  assert.deepEqual(pilih(await bacaSkor(P, "ba2"), ["nama", "kelas", "poin", "hadir"]), { nama: "Budi S.", kelas: "B", poin: 10, hadir: 1 });

  const hilang = await bangunSkor("sel-bs-tidak-ada", "ba1").then(
    () => null,
    (e) => ({ code: e.code, message: e.message }),
  );
  assert.deepEqual(hilang, { code: "not-found", message: "Program tidak ditemukan." });
});

test("bangunSkorUntuk: poinDasar yang hilang di dokumen absen dihitung dari pengaturan poin program", async () => {
  const P = "sel-bs-poin";
  await semai(P, {
    program: { poin: { ...dokProgram().poin, hadir: 12, lintasKelas: 3 } },
    pendaftar: [{ uid: "bp1", status: "diterima", kelas: "A" }],
  });
  const a = dokAbsen(P, { uid: "bp1", pertemuanId: "A_pu_1" });
  const b = dokAbsen(P, { uid: "bp1", pertemuanId: "B_pu_1", lintas: true });
  delete a.poinDasar;
  delete b.poinDasar;
  await tulis([
    [`program/${P}/absen/A_pu_1_bp1`, a],
    [`program/${P}/absen/B_pu_1_bp1`, b],
  ]);
  const h = await bangunSkor(P, "bp1");
  assert.equal(h.skor.poin, 12 + 15, "hadir 12 dan lintas kelas 12 + 3");
  assert.equal(h.skor.hadir, 2);
  assert.equal(h.skor.lintas, 1);
});

test("bangunSkorUntuk: lewatiBilaSama melewati tulisan yang tidak mengubah apa pun; bawaan tetap menulis (hitungUlangSkor memperbaiki)", async () => {
  const P = "sel-bs-sama";
  await semai(P, {
    pendaftar: [{ uid: "bz1", status: "diterima", kelas: "A", nama: "Siti Aminah" }],
    absen: [{ uid: "bz1", pertemuanId: "A_pu_1", poinDasar: 10 }],
    skor: [{ uid: "bz1", nama: "Siti A.", kelas: "A", poin: 10, hadir: 1 }],
  });
  const awal = await bacaSkor(P, "bz1");
  const lewat = await bangunSkor(P, "bz1", { lewatiBilaSama: true });
  assert.deepEqual(pilih(lewat, ["aksi", "alasan", "berubah"]), { aksi: "dilewati", alasan: "tidakBerubah", berubah: false });
  assert.equal(ms((await bacaSkor(P, "bz1")).diperbarui), ms(awal.diperbarui), "tidak ditulis");

  const bawaan = await bangunSkor(P, "bz1");
  assert.deepEqual(pilih(bawaan, ["aksi", "berubah"]), { aksi: "ditulis", berubah: false });
  assert.notEqual(ms((await bacaSkor(P, "bz1")).diperbarui), ms(awal.diperbarui), "bawaan menulis ulang");

  // angka berubah: lewatiBilaSama tetap menulis
  await tulis([[`program/${P}/koreksi/k-bz1-x`, dokKoreksi("bz1", 4)]]);
  const berubah = await bangunSkor(P, "bz1", { lewatiBilaSama: true });
  assert.deepEqual(pilih(berubah, ["aksi", "berubah"]), { aksi: "ditulis", berubah: true });
  assert.equal((await bacaSkor(P, "bz1")).poin, 14);
});

// ---------------------------------------------------------------------------------------------
// Balapan: keadaan akhir konsisten
// ---------------------------------------------------------------------------------------------

test("balapan: dua admin aturSlot serentak pada slot yang sama berakhir konsisten (larik *Uid = larik peta, mapel cocok)", async () => {
  for (let ronde = 0; ronde < 4; ronde++) {
    const P = `sel-balap-slot-${ronde}`;
    const u = (n) => `bs${ronde}${n}`;
    await semai(P, {
      pendaftar: [
        { uid: u("t1"), peran: "tentor", status: "diterima", nama: "Budi Santoso", tampilTim: true },
        { uid: u("t2"), peran: "tentor", status: "diterima", nama: "Citra Lestari" },
        { uid: u("t3"), peran: "tentor", status: "diterima", nama: "Eko Prasetyo" },
        { uid: u("f1"), peran: "fasilitator", status: "diterima", nama: "Dewi Anggraini" },
        { uid: u("f2"), peran: "fasilitator", status: "diterima", nama: "Gita Permata" },
      ],
      slot: { A_pu: { tentor: [u("t1")] }, B_pu: { tentor: [u("t2")] } },
    });
    const dataA = [
      { slotId: "A_pu", tentor: [u("t1"), u("t2")], fasilitator: [u("f1")] },
      { slotId: "A_pk", tentor: [u("t3")], fasilitator: [] },
      { slotId: "B_pu", tentor: [u("t2")], fasilitator: [] },
    ];
    const dataB = [
      { slotId: "A_pu", tentor: [u("t3")], fasilitator: [u("f2")] },
      { slotId: "A_pk", tentor: [u("t1")], fasilitator: [u("f1")] },
      { slotId: "B_pu", tentor: [], fasilitator: [] },
    ];
    const hasil = await Promise.allSettled([aturSlot(P, dataA, ronde % 2 === 0 ? admin : admin2), aturSlot(P, dataB, ronde % 2 === 0 ? admin2 : admin)]);
    for (const h of hasil) if (h.status === "rejected") assert.equal(kodeGalat(h), "aborted", `galat sah hanya aborted: ${h.reason}`);
    assert.ok(hasil.some((h) => h.status === "fulfilled"), "paling sedikit satu berhasil");
    const k = await keadaan(P);
    periksaKonsistensi(k, P);
    const sama = (data) =>
      data.every((s) => JSON.stringify([k.slot[s.slotId].tentorUid, k.slot[s.slotId].fasilitatorUid]) === JSON.stringify([s.tentor, s.fasilitator]));
    assert.ok(sama(dataA) || sama(dataB), `ronde ${ronde}: keadaan akhir sama persis dengan salah satu permintaan (tanpa campuran)`);
  }
});

test("balapan: putuskan terima vs tolak serentak untuk uid yang sama berakhir konsisten (pendaftar, keanggotaan, penghitung, slot)", async () => {
  for (let ronde = 0; ronde < 6; ronde++) {
    const P = `sel-balap-putus-${ronde}`;
    const u = (n) => `bp${ronde}${n}`;
    await semai(P, {
      pendaftar: [
        { uid: u("p1") },
        { uid: u("p2"), status: "diterima", kelas: "A" },
        { uid: u("t1"), peran: "tentor", status: "diterima", nama: "Budi Santoso" },
        { uid: u("t2"), peran: "tentor" },
      ],
      slot: { A_pu: { tentor: [u("t1")] } },
      absen: [{ uid: u("p2"), poinDasar: 10 }],
      skor: [{ uid: u("p2"), kelas: "A", poin: 10, hadir: 1 }],
    });
    const terima = [
      { uid: u("p1"), status: "diterima", kelas: "B" },
      { uid: u("p2"), status: "diterima", kelas: "B" },
      { uid: u("t1"), status: "diterima" },
      { uid: u("t2"), status: "diterima" },
    ];
    const tolak = [
      { uid: u("p1"), status: "ditolak" },
      { uid: u("p2"), status: "ditolak" },
      { uid: u("t1"), status: "ditolak" },
      { uid: u("t2"), status: "menunggu" },
    ];
    const urutan = ronde % 2 === 0;
    const hasil = await Promise.all([putuskan(P, terima, urutan ? admin : admin2), putuskan(P, tolak, urutan ? admin2 : admin)]);
    for (const r of hasil) {
      keluaranSah("putuskan", r);
      for (const h of r.hasil) if (!h.ok) assert.equal(h.galat, SIBUK, `galat sah hanya aborted (ronde ${ronde}): ${h.galat}`);
    }
    const k = await keadaan(P);
    periksaKonsistensi(k, P);
    for (const x of ["p1", "p2"]) {
      const p = k.pendaftar[u(x)];
      assert.ok(["diterima", "ditolak"].includes(p.status), `${x}: status ${p.status}`);
      if (p.status === "ditolak") assert.equal(k.skor[u(x)], undefined, `${x}: ditolak tanpa skor`);
    }
    assert.ok(["diterima", "ditolak"].includes(k.pendaftar[u("t1")].status));
    assert.ok(["diterima", "menunggu"].includes(k.pendaftar[u("t2")].status));
  }
});

test("balapan: putuskan serentak dari dua admin atas uid yang sama dengan kelas berbeda berakhir konsisten", async () => {
  const P = "sel-balap-kelas";
  const uid = (n) => `bq${String(n).padStart(2, "0")}`;
  await semai(P, { pendaftar: Array.from({ length: 30 }, (_, i) => ({ uid: uid(i + 1), menit: i })) });
  const dari = (kelas) => Array.from({ length: 30 }, (_, i) => ({ uid: uid(i + 1), status: "diterima", kelas }));
  const [a, b] = await Promise.all([putuskan(P, dari("A"), admin), putuskan(P, dari("B"), admin2)]);
  for (const r of [a, b]) {
    keluaranSah("putuskan", r);
    for (const h of r.hasil) if (!h.ok) assert.equal(h.galat, SIBUK);
  }
  const k = await keadaan(P);
  periksaKonsistensi(k, P);
  for (let n = 1; n <= 30; n++) {
    assert.equal(k.pendaftar[uid(n)].status, "diterima");
    assert.ok(["A", "B"].includes(k.pendaftar[uid(n)].kelas), `${uid(n)}: kelas ${k.pendaftar[uid(n)].kelas}`);
  }
});

test("balapan: dua bagiKelas serentak membagi tiap peserta tepat satu kali; semua berkelas dan hampir seimbang", async () => {
  const P = "sel-balap-bagi";
  const uid = (n) => `bg${String(n).padStart(2, "0")}`;
  await semai(P, { pendaftar: Array.from({ length: 21 }, (_, i) => ({ uid: uid(i + 1), status: "diterima", menit: i })) });
  const hasil = await Promise.allSettled([bagiKelas(P, admin), bagiKelas(P, admin2)]);
  for (const h of hasil) if (h.status === "rejected") assert.equal(kodeGalat(h), "aborted", `galat sah hanya aborted: ${h.reason}`);
  // Sisa (bila ada yang gagal karena berebut) diselesaikan panggilan berikutnya yang aman diulang.
  const sisa = await bagiKelas(P);
  const k = await keadaan(P);
  periksaKonsistensi(k, P);
  const jumlah = { A: 0, B: 0 };
  for (const p of Object.values(k.pendaftar)) {
    assert.ok(p.kelas === "A" || p.kelas === "B", "setiap peserta berkelas");
    jumlah[p.kelas] += 1;
  }
  assert.equal(jumlah.A + jumlah.B, 21);
  assert.ok(Math.abs(jumlah.A - jumlah.B) <= 2, `hampir seimbang: ${JSON.stringify(jumlah)}`);
  if (hasil.every((h) => h.status === "fulfilled")) {
    const dibagi = hasil.reduce((total, h) => total + h.value.dibagi, 0) + sisa.dibagi;
    assert.equal(dibagi, 21, "tiap peserta dihitung tepat satu kali di seluruh panggilan");
  }
  assert.deepEqual(await bagiKelas(P), { dibagi: 0 }, "setelah reda tidak ada yang tersisa");
});

test("balapan: bagiKelas serentak dengan simpan yang menghapus kelas kosong: tidak ada peserta di kelas yang sudah tidak ada (A-212)", async () => {
  for (let ronde = 0; ronde < 4; ronde++) {
    const P = `sel-balap-bagi-kelas-${ronde}`;
    const uid = (n) => `bn${ronde}${String(n).padStart(2, "0")}`;
    await semai(P, { pendaftar: Array.from({ length: 40 }, (_, i) => ({ uid: uid(i + 1), status: "diterima", menit: i })) });
    const [bagi, simpan] = await Promise.allSettled([
      bagiKelas(P, admin),
      admin2.panggil("kelolaProgram", { aksi: "simpan", programId: P, perubahan: { kelas: ["A"] } }),
    ]);
    for (const h of [bagi, simpan]) {
      if (h.status === "rejected") assert.ok(["failed-precondition", "aborted"].includes(kodeGalat(h)), `ronde ${ronde}: galat tak terduga ${h.reason}`);
    }
    // Yang tersisa karena daftar kelasnya berubah selesai dengan menekan tombolnya sekali lagi, sesuai pesannya.
    await bagiKelas(P);
    const k = await keadaan(P);
    periksaKonsistensi(k, P);
    for (const [u, p] of Object.entries(k.pendaftar)) assert.notEqual(p.kelas, null, `ronde ${ronde}: ${u} berkelas`);
  }
});

test("balapan: menolak staf serentak dengan aturSlot yang menyebutnya: uid di slot hanya bila masih diterima (invarian 13)", async () => {
  for (let ronde = 0; ronde < 4; ronde++) {
    const P = `sel-balap-staf-${ronde}`;
    const u = (n) => `bf${ronde}${n}`;
    await semai(P, {
      pendaftar: [
        { uid: u("t1"), peran: "tentor", status: "diterima", nama: "Budi Santoso" },
        { uid: u("t2"), peran: "tentor", status: "diterima", nama: "Citra Lestari" },
        { uid: u("f1"), peran: "fasilitator", status: "diterima", nama: "Dewi Anggraini" },
      ],
      slot: { A_pu: { tentor: [u("t1")], fasilitator: [u("f1")] } },
    });
    const hasil = await Promise.allSettled([
      putuskan(P, [{ uid: u("t1"), status: "ditolak" }, { uid: u("f1"), status: "menunggu" }], admin),
      aturSlot(P, [{ slotId: "A_pu", tentor: [u("t1"), u("t2")], fasilitator: [u("f1")] }, { slotId: "B_pu", tentor: [u("t1")], fasilitator: [] }], admin2),
    ]);
    const [kep, slot] = hasil;
    assert.equal(kep.status, "fulfilled", `ronde ${ronde}: putuskan selesai`);
    for (const h of kep.value.hasil) if (!h.ok) assert.equal(h.galat, SIBUK);
    if (slot.status === "rejected") {
      assert.ok(["aborted", "failed-precondition"].includes(kodeGalat(slot)), `galat aturSlot sah: ${slot.reason}`);
    }
    const k = await keadaan(P);
    periksaKonsistensi(k, P);
  }
});
