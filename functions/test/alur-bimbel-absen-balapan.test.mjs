// Tes balapan absen QR di emulator (kontrak bagian 2 invarian 6, 8.6, 9, 13, 15; A-02, A-39): banyak akun memindai bersamaan,
// satu akun mengirim berkali-kali serentak, tebakan kode paralel, dan pembukaan serentak. Tes balapan menegaskan KEADAAN AKHIR
// dan himpunan galat yang sah (`aborted` "Server sedang sibuk. Coba lagi."), bukan siapa yang menang. Data awal disemai langsung
// (rules mati); jam fungsi adalah jam nyata, jadi token dihitung dari rahasia yang disemai tanpa menunggu waktu.
// Jalankan lewat `npm run test:emulator` (ikut pola test/alur*.test.mjs).
import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { deleteApp as hapusAplikasiAdmin, initializeApp as mulaiAdmin } from "firebase-admin/app";
import { getFirestore as firestoreAdmin } from "firebase-admin/firestore";
import { doc, Timestamp, writeBatch } from "firebase/firestore";
import { PROYEK, fixtureSah, siapkanAlur } from "./bantu-alur-bimbel.mjs";

const S = await import("../lib/bimbel/skema.js");
const KJ = await import("../lib/bimbel/kodeJendela.js");
const TR = await import("../lib/bimbel/absen/transaksi.js");
const BK = await import("../lib/bimbel/presensi/buka.js");
const TT = await import("../lib/bimbel/presensi/tutup.js");

const MENIT = 60_000;
const HARI = 24 * 60 * MENIT;
const RAHASIA = "9f".repeat(32);
const PERIODE = 300;
const JUMLAH_AKUN = 40;
const SIBUK = "Server sedang sibuk. Coba lagi.";

const ts = (milidetik) => Timestamp.fromMillis(milidetik);
const ms = (v) => (v !== null && typeof v === "object" && typeof v.toMillis === "function" ? v.toMillis() : v);
const tidur = (d) => new Promise((r) => setTimeout(r, d));
const bentukStabil = (v) => JSON.stringify(v);

async function galatDari(janji) {
  try {
    await janji;
    return null;
  } catch (e) {
    return {
      code: String(e.code ?? "").replace(/^functions\//, ""),
      message: String(e.message ?? "").replace(/ \[\d{3}\]$/, ""),
      details: e.details,
    };
  }
}

/** Hasil `allSettled` dari panggilan callable menjadi `{ok: keluaran}` atau `{galat: {code, message, details}}`. */
async function selesaikan(janji) {
  try {
    return { ok: await janji };
  } catch (e) {
    return { galat: { code: String(e.code ?? "").replace(/^functions\//, ""), message: String(e.message ?? "").replace(/ \[\d{3}\]$/, ""), details: e.details } };
  }
}

const sibuk = (h) => h.galat !== undefined && h.galat.code === "aborted" && h.galat.message === SIBUK;

let alur;
let admin;
let fasilitator;
let appAdmin;
let dbAdmin;
const akun = [];

before(async (t) => {
  alur = await siapkanAlur();
  admin = await alur.akun("balap-admin", { admin: true });
  fasilitator = await alur.akun("balap-fasilitator");
  // 40 akun dibuat dalam kelompok kecil (Auth emulator).
  for (let awal = 0; awal < JUMLAH_AKUN; awal += 8) {
    const kelompok = await Promise.all(Array.from({ length: Math.min(8, JUMLAH_AKUN - awal) }, (_, i) => alur.akun(`balap-${awal + i + 1}`)));
    akun.push(...kelompok);
  }
  appAdmin = mulaiAdmin({ projectId: PROYEK }, "absen-balapan");
  dbAdmin = firestoreAdmin(appAdmin);
});

after(async (t) => {
  if (appAdmin) await hapusAplikasiAdmin(appAdmin);
  await alur?.bersihkan();
});

// ---------------------------------------------------------------------------------------------
// Penyemaian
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

function dokPertemuan(id, u = {}) {
  const [kelas, mapel, fase] = id.split("_");
  const n = Date.now();
  return {
    kelas,
    mapel,
    fase: Number(fase),
    judul: "Pertemuan contoh",
    mulai: ts(n - 10 * MENIT),
    selesai: ts(n + 110 * MENIT),
    linkRekaman: "",
    catatan: "",
    absenDibuka: false,
    absenSampai: null,
    bukaKe: 0,
    dibuat: ts(n - HARI),
    diperbarui: ts(n - HARI),
    diperbaruiOleh: null,
    ...u,
  };
}

const terbuka = (u = {}) => ({ absenDibuka: true, absenSampai: ts(Date.now() + 60 * MENIT), bukaKe: 1, ...u });

const dokProgram = (u = {}) => ({ ...fixtureSah("program", "bimbel lengkap 7 mapel 2 kelas 3 fase").data, status: "terbit", uji: false, ...u });

function dokAnggota(uid, { programId, peran = "peserta", status = "diterima", kelas = "A", nama = "Siti Aminah" }) {
  const n = Date.now();
  return { uid, programId, peran, status, kelas: peran === "peserta" ? kelas : null, mapel: [], nama, dibuat: ts(n), diperbarui: ts(n) };
}

function dokSlot(slotId, { fasilitator: f = [] } = {}) {
  const [kelas, mapel] = slotId.split("_");
  return { kelas, mapel, tentor: [], tentorUid: [], fasilitator: f.map((u) => ({ uid: u, nama: `Nama ${u}` })), fasilitatorUid: [...f], diperbarui: ts(Date.now()) };
}

const dokCoba = (uid, u = {}) => ({ uid, bukaKe: 1, gagalBeruntun: 0, totalTebakan: 0, jumlahKunci: 0, sampai: null, terakhir: ts(Date.now()), ...u });

/**
 * Semai satu program: pertemuan (bawaan `A_pu_1` terbuka, rahasia sah berperiode 300 detik), slot fasilitator, dan keanggotaan.
 * `anggota`: `{uid, programId?, kelas?, nama?}`; program lain dipakai untuk membuat orang luar.
 */
async function semai(P, { program = {}, pertemuan = { A_pu_1: terbuka() }, anggota = [], coba = [], slot = true } = {}) {
  const daftar = [[`program/${P}`, dokProgram(program)]];
  for (const [id, u] of Object.entries(pertemuan)) {
    daftar.push([`program/${P}/pertemuan/${id}`, dokPertemuan(id, u)]);
    if (u.bukaKe !== undefined && u.bukaKe > 0) {
      daftar.push([`program/${P}/pertemuan/${id}/rahasia/kunci`, { kunci: RAHASIA, bukaKe: u.bukaKe, periodeDetik: PERIODE, dibuat: ts(Date.now()) }]);
    }
  }
  if (slot) daftar.push([`program/${P}/slot/A_pu`, dokSlot("A_pu", { fasilitator: [fasilitator.uid] })]);
  for (const a of anggota) daftar.push([`keanggotaan/${a.uid}`, dokAnggota(a.uid, { programId: P, ...a })]);
  for (const c of coba) daftar.push([`program/${P}/pertemuan/${c.pertemuanId ?? "A_pu_1"}/coba/${c.uid}`, dokCoba(c.uid, c.data ?? {})]);
  await tulis(daftar);
}

const baca = {
  program: (P) => alur.baca(`program/${P}`),
  pertemuan: (P, id = "A_pu_1") => alur.baca(`program/${P}/pertemuan/${id}`),
  rahasia: (P, id = "A_pu_1") => alur.baca(`program/${P}/pertemuan/${id}/rahasia/kunci`),
  coba: (P, uid, id = "A_pu_1") => alur.baca(`program/${P}/pertemuan/${id}/coba/${uid}`),
  cobaSemua: (P, id = "A_pu_1") => alur.bacaKoleksi(`program/${P}/pertemuan/${id}/coba`),
  absen: (P, uid, id = "A_pu_1") => alur.baca(`program/${P}/absen/${id}_${uid}`),
  absenSemua: (P) => alur.bacaKoleksi(`program/${P}/absen`),
  skor: (P, uid) => alur.baca(`program/${P}/skor/${uid}`),
  skorSemua: (P) => alur.bacaKoleksi(`program/${P}/skor`),
};

async function amanJendela(periode = PERIODE) {
  const sisa = periode * 1000 - (Date.now() % (periode * 1000));
  if (sisa < 8000) await tidur(sisa + 100);
}

async function kode(selisih = 0, { pertemuanId = "A_pu_1", bukaKe = 1, rahasiaHex = RAHASIA } = {}) {
  await amanJendela();
  return KJ.turunkanKode(rahasiaHex, pertemuanId, bukaKe, KJ.nomorJendela(Date.now(), PERIODE) + selisih);
}

async function kodeSalah() {
  const sah = new Set([(await kode(0)).kode, (await kode(-1)).kode]);
  for (let n = 777_000; ; n++) {
    const k = String(n % 1_000_000).padStart(6, "0");
    if (!sah.has(k)) return k;
  }
}

const absen = (a, P, data, pertemuanId = "A_pu_1") => a.panggil("absen", { programId: P, pertemuanId, ...data });
const presensi = (a, aksi, P, data = {}, pertemuanId = "A_pu_1") => a.panggil("kelolaPresensi", { aksi, programId: P, pertemuanId, ...data });

const keluaranSah = (callable, r, aksi) => assert.deepEqual(S.periksaKeluaran(callable, r, aksi), [], `keluaran ${callable}: ${JSON.stringify(r)}`);

/** Rangkum galat hasil `selesaikan` per alasan (`details.alasan`) atau kode. */
function hitungGalat(hasil) {
  const peta = {};
  for (const h of hasil) {
    if (h.galat === undefined) continue;
    const kunci = h.galat.details?.alasan ?? h.galat.code;
    peta[kunci] = (peta[kunci] ?? 0) + 1;
  }
  return peta;
}

/** Ringkasan hasil untuk log tes: jumlah per status berhasil atau per alasan/kode galat. */
function ringkas(hasil) {
  const peta = {};
  for (const h of hasil) {
    const kunci =
      h.lempar !== undefined
        ? `lempar:${h.lempar.code}`
        : h.ok !== undefined
          ? (h.ok.status ?? h.ok.keluaran?.status ?? h.ok.galat?.alasan ?? h.ok.jenis ?? "ok")
          : (h.galat.details?.alasan ?? h.galat.code);
    peta[kunci] = (peta[kunci] ?? 0) + 1;
  }
  return JSON.stringify(peta);
}

/** `Promise.all` dengan catatan diagnostik (jumlah, lama, ringkasan hasil) di log tes. */
async function serentak(t, nama, janji) {
  const t0 = Date.now();
  const hasil = await Promise.all(janji);
  t.diagnostic(`${nama}: ${hasil.length} permintaan serentak selesai dalam ${Date.now() - t0} ms; ${ringkas(hasil)}`);
  return hasil;
}

/** Ulangi (seperti klien) permintaan yang `aborted` sampai berhasil; mengembalikan hasil akhir tiap permintaan. */
async function ulangiYangSibuk(hasil, ulang) {
  const akhir = [...hasil];
  for (let putaran = 0; putaran < 3; putaran++) {
    const sibukIndeks = akhir.map((h, i) => (sibuk(h) ? i : -1)).filter((i) => i >= 0);
    if (sibukIndeks.length === 0) break;
    for (const i of sibukIndeks) akhir[i] = await selesaikan(ulang(i));
  }
  return akhir;
}

// ---------------------------------------------------------------------------------------------
// Banyak akun berbeda memindai bersamaan
// ---------------------------------------------------------------------------------------------

test("balapan: 40 akun berbeda memindai bersamaan: tepat satu absen tiap akun, skor konsisten, dokumen bersama tidak tersentuh", async (t) => {
  const P = "bal-banyak";
  const poin = { ...dokProgram().poin, lintasKelas: 5 };
  await semai(P, { program: { poin }, anggota: akun.map((a, i) => ({ uid: a.uid, kelas: i % 2 === 0 ? "A" : "B", nama: `Peserta${i + 1} Contoh` })) });
  const bersamaSebelum = [bentukStabil(await baca.program(P)), bentukStabil(await baca.pertemuan(P)), bentukStabil(await baca.rahasia(P))];
  const token = (await kode()).token;

  const t0 = Date.now();
  const awal = await serentak(t, "40 akun berbeda", akun.map((a) => selesaikan(absen(a, P, { token }))));
  const lama = Date.now() - t0;
  const galat = awal.filter((h) => h.galat !== undefined);
  assert.deepEqual(
    galat.filter((h) => !sibuk(h)),
    [],
    `galat selain aborted/SIBUK tidak sah: ${JSON.stringify(hitungGalat(awal))}`,
  );
  const akhir = await ulangiYangSibuk(awal, (i) => absen(akun[i], P, { token }));
  for (const [i, h] of akhir.entries()) {
    assert.equal(h.galat, undefined, `akun ${i + 1} akhirnya berhasil: ${JSON.stringify(h.galat)}`);
    keluaranSah("absen", h.ok);
    assert.ok(["berhasil", "sudahAbsen"].includes(h.ok.status), `status akun ${i + 1}`);
    assert.ok(h.ok.peringkat >= 1 && h.ok.peringkat <= JUMLAH_AKUN, `peringkat ${h.ok.peringkat}`);
    assert.equal(h.ok.lintas, i % 2 === 1);
    assert.equal(h.ok.poin, i % 2 === 1 ? 15 : 10);
    assert.equal(h.ok.totalPoin, h.ok.poin, "satu absen: total sama dengan poin absen");
  }
  assert.ok(lama < 90_000, `40 pemindai selesai dalam ${lama} ms`);

  // keadaan akhir: tepat satu absen dan satu skor per akun
  const semuaAbsen = await baca.absenSemua(P);
  assert.equal(semuaAbsen.length, JUMLAH_AKUN, "tepat 40 dokumen absen");
  assert.equal(new Set(semuaAbsen.map((a) => a.uid)).size, JUMLAH_AKUN, "satu absen per akun");
  const semuaSkor = await baca.skorSemua(P);
  assert.equal(semuaSkor.length, JUMLAH_AKUN);
  let jumlahPoin = 0;
  for (const [i, a] of akun.entries()) {
    const { id: idAbsen, ...ab } = semuaAbsen.find((x) => x.uid === a.uid);
    assert.equal(idAbsen, `A_pu_1_${a.uid}`);
    assert.deepEqual(S.periksaBentukDokumen("absen", ab, idAbsen), []);
    assert.equal(ab.kelasAsal, i % 2 === 0 ? "A" : "B");
    assert.equal(ab.poinDasar, i % 2 === 0 ? 10 : 15);
    const s = semuaSkor.find((x) => x.uid === a.uid);
    assert.equal(s.hadir, 1, `skor.hadir akun ${i + 1}`);
    assert.equal(s.lintas, i % 2 === 1 ? 1 : 0);
    assert.equal(s.poin, ab.poinDasar + ab.poinBonus, "poin = poinDasar + bonus (+ abstrak + koreksi nol)");
    assert.equal(s.nama, `Peserta${i + 1} C.`);
    assert.equal(s.kelas, i % 2 === 0 ? "A" : "B");
    jumlahPoin += s.poin;
  }
  assert.equal(jumlahPoin, 20 * 10 + 20 * 15, "jumlah poin = jumlah absen x poin");
  assert.equal(
    jumlahPoin,
    semuaAbsen.reduce((n, a) => n + a.poinDasar + a.poinBonus, 0),
    "skor = jumlah absen",
  );
  assert.deepEqual(await baca.cobaSemua(P), [], "tanpa tebakan salah, tanpa dokumen coba");
  assert.deepEqual(
    [bentukStabil(await baca.program(P)), bentukStabil(await baca.pertemuan(P)), bentukStabil(await baca.rahasia(P))],
    bersamaSebelum,
    "absen tidak menulis ke dokumen bersama (program, pertemuan, rahasia)",
  );
});

test("balapan: campuran 40 pemindai (token, kode 6 digit, token salah, orang luar) menghasilkan absen tepat untuk yang sah saja", async (t) => {
  const P = "bal-campuran";
  const sah = akun.slice(0, 24);
  const luar = akun.slice(24, 32);
  const tokenSalah = akun.slice(32, 36);
  const kodeKeliru = akun.slice(36, 40);
  await semai(P, {
    anggota: [
      ...sah.map((a) => ({ uid: a.uid })),
      ...luar.map((a) => ({ uid: a.uid, programId: "program-lain" })),
      ...tokenSalah.map((a) => ({ uid: a.uid })),
      ...kodeKeliru.map((a) => ({ uid: a.uid })),
    ],
  });
  const k = await kode();
  const salah = await kodeSalah();
  const permintaan = [
    ...sah.map((a, i) => ({ a, data: i % 2 === 0 ? { token: k.token } : { kode: i % 4 === 1 ? k.kode : `${k.kode.slice(0, 3)}-${k.kode.slice(3)}` } })),
    ...luar.map((a, i) => ({ a, data: i % 2 === 0 ? { token: k.token } : { kode: salah } })),
    ...tokenSalah.map((a) => ({ a, data: { token: "AAAAAAAAAAAAAAAA" } })),
    ...kodeKeliru.map((a) => ({ a, data: { kode: salah } })),
  ];
  const awal = await serentak(t, "campuran 40 pemindai", permintaan.map(({ a, data }) => selesaikan(absen(a, P, data))));
  const akhir = await ulangiYangSibuk(awal, (i) => absen(permintaan[i].a, P, permintaan[i].data));
  akhir.forEach((h, i) => {
    if (i < 24) {
      assert.equal(h.galat, undefined, `sah ${i}: ${JSON.stringify(h.galat)}`);
      assert.equal(h.ok.status, "berhasil");
      keluaranSah("absen", h.ok);
    } else if (i < 32) {
      assert.equal(h.galat?.details?.alasan, "bukanAnggota", `luar ${i}`);
      assert.equal(h.galat.message, "Hanya peserta program ini yang bisa absen.");
    } else {
      assert.equal(h.galat?.details?.alasan, "kodeTidakValid", `salah ${i}`);
    }
  });
  const semuaAbsen = await baca.absenSemua(P);
  assert.deepEqual(semuaAbsen.map((a) => a.uid).sort(), sah.map((a) => a.uid).sort(), "hanya yang sah punya absen");
  assert.equal((await baca.skorSemua(P)).length, 24);
  // hanya kode 6 digit salah milik anggota yang dihitung; token salah dan orang luar tidak meninggalkan jejak
  const coba = await baca.cobaSemua(P);
  assert.deepEqual(coba.map((c) => c.uid).sort(), kodeKeliru.map((a) => a.uid).sort(), "hanya anggota dengan kode 6 digit salah dicatat");
  for (const c of coba) {
    assert.equal(c.totalTebakan, 1);
    assert.equal(c.gagalBeruntun, 1);
  }
});

// ---------------------------------------------------------------------------------------------
// Satu akun berkali-kali serentak
// ---------------------------------------------------------------------------------------------

test("balapan: satu akun mengirim token benar 10 kali serentak: tepat satu dokumen absen dan skor.hadir 1", async (t) => {
  const P = "bal-token-ganda";
  const peserta = akun[0];
  await semai(P, { anggota: [{ uid: peserta.uid }] });
  const token = (await kode()).token;
  const serentakAwal = await serentak(t, "10 token benar satu akun", Array.from({ length: 10 }, () => selesaikan(absen(peserta, P, { token }))));
  assert.deepEqual(serentakAwal.filter((h) => h.galat !== undefined && !sibuk(h)), [], `galat tidak sah: ${JSON.stringify(hitungGalat(serentakAwal))}`);
  // Seperti klien: yang `aborted` dikirim ulang satu per satu sampai mendapat jawaban.
  const hasil = await ulangiYangSibuk(serentakAwal, () => absen(peserta, P, { token }));
  assert.deepEqual(hasil.filter((h) => h.galat !== undefined), [], `semua akhirnya terjawab: ${JSON.stringify(hitungGalat(hasil))}`);
  const berhasil = hasil.filter((h) => h.ok.status === "berhasil");
  const sudah = hasil.filter((h) => h.ok.status === "sudahAbsen");
  assert.equal(berhasil.length, 1, "tepat satu permintaan yang membuat absen");
  assert.equal(sudah.length, 9);
  for (const h of hasil) {
    keluaranSah("absen", h.ok);
    assert.equal(h.ok.poin, 10);
    assert.equal(h.ok.totalPoin, 10, "tidak pernah melaporkan poin ganda");
    assert.equal(h.ok.peringkat, 1);
  }
  const semua = await baca.absenSemua(P);
  assert.equal(semua.length, 1, "tepat satu dokumen absen");
  assert.equal(semua[0].id, `A_pu_1_${peserta.uid}`);
  const s = await baca.skor(P, peserta.uid);
  assert.equal(s.hadir, 1);
  assert.equal(s.poin, 10);
  assert.equal(s.lintas, 0);
  assert.equal((await baca.skorSemua(P)).length, 1);
  assert.equal(await baca.coba(P, peserta.uid), undefined);
});

test("balapan: satu akun mengirim campuran token dan kode benar 12 kali serentak: tetap satu absen", async (t) => {
  const P = "bal-campur-ganda";
  const peserta = akun[1];
  await semai(P, { anggota: [{ uid: peserta.uid }] });
  const k = await kode();
  const bentuk = (i) => (i % 2 === 0 ? { token: k.token } : { kode: k.kode });
  const serentakAwal = await serentak(t, "12 token dan kode benar satu akun", Array.from({ length: 12 }, (_, i) => selesaikan(absen(peserta, P, bentuk(i)))));
  assert.deepEqual(serentakAwal.filter((h) => h.galat !== undefined && !sibuk(h)), []);
  const hasil = await ulangiYangSibuk(serentakAwal, (i) => absen(peserta, P, bentuk(i)));
  assert.deepEqual(hasil.filter((h) => h.galat !== undefined), []);
  assert.equal(hasil.filter((h) => h.ok.status === "berhasil").length, 1);
  assert.equal((await baca.absenSemua(P)).length, 1);
  assert.equal((await baca.skor(P, peserta.uid)).hadir, 1);
  assert.equal((await baca.skor(P, peserta.uid)).poin, 10);
});

/**
 * Tebakan kode 6 digit salah serentak dari satu akun, lalu dikirim ulang satu per satu bila `aborted` (seperti klien). Kembalikan hasil
 * akhir. Penghitung `coba` harus persis sama dengan jumlah jawaban `kodeTidakValid` (tiap tebakan yang dievaluasi tercatat sekali, yang
 * `aborted` tidak tercatat) dan tak ada satu pun yang berhasil.
 */
async function tembakSalah(t, nama, P, peserta, jumlah) {
  const salah = await kodeSalah();
  const serentakAwal = await serentak(t, nama, Array.from({ length: jumlah }, () => selesaikan(absen(peserta, P, { kode: salah }))));
  assert.deepEqual(serentakAwal.filter((h) => h.ok !== undefined), [], "tidak satu pun berhasil");
  const sah = ["kodeTidakValid", "terkunci", "terlaluBanyak"];
  assert.deepEqual(
    serentakAwal.filter((h) => h.galat !== undefined && !sibuk(h) && !sah.includes(h.galat.details?.alasan)),
    [],
    `galat tidak sah: ${JSON.stringify(hitungGalat(serentakAwal))}`,
  );
  const akhir = await ulangiYangSibuk(serentakAwal, () => absen(peserta, P, { kode: salah }));
  t.diagnostic(`${nama}, setelah percobaan ulang klien: ${ringkas(akhir)}`);
  assert.deepEqual(akhir.filter((h) => h.galat === undefined || !sah.includes(h.galat.details?.alasan)), [], "semua akhirnya terjawab dengan alasan sah");
  return akhir;
}

const jumlahAlasan = (hasil, alasan) => hasil.filter((h) => h.galat?.details?.alasan === alasan).length;

test("balapan: satu akun menembakkan 40 kode 6 digit SALAH serentak: dievaluasi sampai kunci pertama (5), sisanya terkunci; tidak ada absen", async (t) => {
  const P = "bal-tebak-segar";
  const peserta = akun[2];
  await semai(P, { anggota: [{ uid: peserta.uid }] });
  const hasil = await tembakSalah(t, "40 kode salah satu akun (segar)", P, peserta, 40);
  const c = await baca.coba(P, peserta.uid);
  assert.equal(c.totalTebakan, jumlahAlasan(hasil, "kodeTidakValid"), "tiap tebakan yang dievaluasi tercatat tepat satu kali");
  assert.equal(c.totalTebakan, 5, "lima gagal beruntun mengunci; tebakan berikutnya tidak lagi dievaluasi (kunci menahan tebakan paralel juga)");
  assert.equal(c.jumlahKunci, 1);
  assert.equal(c.gagalBeruntun, 0);
  assert.ok(ms(c.sampai) > Date.now() + 4 * MENIT, "kunci 5 menit");
  assert.equal(jumlahAlasan(hasil, "terkunci"), 35);
  for (const h of hasil.filter((x) => x.galat.details.alasan === "terkunci")) {
    assert.equal(h.galat.code, "resource-exhausted");
    assert.ok(h.galat.details.sisaDetik > 240 && h.galat.details.sisaDetik <= 300);
  }
  assert.equal((await baca.absenSemua(P)).length, 0);
  assert.equal(await baca.skor(P, peserta.uid), undefined);
});

test("balapan: 40 tebakan salah serentak sampai batas: dari keadaan dua kunci terlewat tepat 5 dievaluasi lalu menetap; totalTebakan tepat 15", async (t) => {
  const P = "bal-tebak-batas";
  const peserta = akun[3];
  // 10 tebakan sebelumnya dengan dua kunci yang sudah lewat: lima berikutnya menghasilkan kunci ketiga dan batas 15 sekaligus
  await semai(P, {
    anggota: [{ uid: peserta.uid }],
    coba: [{ uid: peserta.uid, data: { totalTebakan: 10, jumlahKunci: 2, gagalBeruntun: 0, sampai: ts(Date.now() - MENIT) } }],
  });
  const hasil = await tembakSalah(t, "40 kode salah satu akun (menuju 15, tiga kunci)", P, peserta, 40);
  const c = await baca.coba(P, peserta.uid);
  assert.equal(jumlahAlasan(hasil, "kodeTidakValid"), 5, "tepat lima tebakan dievaluasi");
  assert.equal(c.totalTebakan, 10 + jumlahAlasan(hasil, "kodeTidakValid"));
  assert.equal(c.totalTebakan, 15, "tepat 15, tidak pernah lebih");
  assert.equal(c.jumlahKunci, 3);
  const menetap = hasil.filter((h) => h.galat.details.alasan === "terlaluBanyak");
  assert.equal(menetap.length, 35);
  for (const h of menetap) {
    assert.equal(h.galat.code, "resource-exhausted");
    assert.equal(h.galat.message, "Terlalu banyak percobaan. Minta fasilitator membuka ulang absensi.");
  }
  assert.equal((await baca.absenSemua(P)).length, 0);
});

test("balapan: 40 tebakan salah serentak satu langkah dari batas 15 (tanpa kunci aktif): hanya satu dievaluasi, totalTebakan tepat 15", async (t) => {
  const P = "bal-tebak-satu";
  const peserta = akun[4];
  await semai(P, {
    anggota: [{ uid: peserta.uid }],
    coba: [{ uid: peserta.uid, data: { totalTebakan: 14, jumlahKunci: 1, gagalBeruntun: 0, sampai: null } }],
  });
  const hasil = await tembakSalah(t, "40 kode salah satu akun (satu langkah dari 15)", P, peserta, 40);
  const c = await baca.coba(P, peserta.uid);
  assert.equal(c.totalTebakan, 15, "penghitung atomik: tidak pernah melewati batas");
  assert.equal(jumlahAlasan(hasil, "kodeTidakValid"), 1, "tepat satu tebakan yang dievaluasi");
  assert.equal(jumlahAlasan(hasil, "terlaluBanyak"), 39);
  assert.equal((await baca.absenSemua(P)).length, 0);
});

test("balapan: 40 tebakan salah serentak dari 40 AKUN berbeda masing-masing dihitung sendiri (satu tebakan tiap akun)", async (t) => {
  const P = "bal-tebak-banyak-akun";
  await semai(P, { anggota: akun.map((a) => ({ uid: a.uid })) });
  const salah = await kodeSalah();
  const hasil = await serentak(t, "40 kode salah dari 40 akun", akun.map((a) => selesaikan(absen(a, P, { kode: salah }))));
  const akhir = await ulangiYangSibuk(hasil, (i) => absen(akun[i], P, { kode: salah }));
  for (const h of akhir) assert.equal(h.galat?.details?.alasan, "kodeTidakValid", JSON.stringify(h));
  const coba = await baca.cobaSemua(P);
  assert.equal(coba.length, JUMLAH_AKUN);
  for (const c of coba) {
    assert.equal(c.totalTebakan, 1);
    assert.equal(c.gagalBeruntun, 1);
    assert.equal(c.jumlahKunci, 0);
  }
  assert.equal((await baca.absenSemua(P)).length, 0);
});

test("balapan: satu akun di dua pertemuan serentak: kedua absen tercatat, skor.hadir 2 dan poin 20 (tanpa pembaruan hilang)", async (t) => {
  const P = "bal-dua-pertemuan";
  const peserta = akun[5];
  await semai(P, { anggota: [{ uid: peserta.uid }], pertemuan: { A_pu_1: terbuka(), A_pk_2: terbuka() } });
  const t1 = (await kode(0, { pertemuanId: "A_pu_1" })).token;
  const t2 = (await kode(0, { pertemuanId: "A_pk_2" })).token;
  const awal = await serentak(t, "satu akun dua pertemuan", [selesaikan(absen(peserta, P, { token: t1 }, "A_pu_1")), selesaikan(absen(peserta, P, { token: t2 }, "A_pk_2"))]);
  assert.deepEqual(awal.filter((h) => h.galat !== undefined && !sibuk(h)), []);
  const akhir = await ulangiYangSibuk(awal, (i) => absen(peserta, P, { token: i === 0 ? t1 : t2 }, i === 0 ? "A_pu_1" : "A_pk_2"));
  for (const h of akhir) assert.ok(["berhasil", "sudahAbsen"].includes(h.ok?.status), JSON.stringify(h));
  assert.equal((await baca.absenSemua(P)).length, 2);
  const s = await baca.skor(P, peserta.uid);
  assert.equal(s.hadir, 2, "tidak ada pembaruan skor yang hilang");
  assert.equal(s.poin, 20);
});

// ---------------------------------------------------------------------------------------------
// Rebutan nyata di Firestore (tanpa antrean di dalam proses)
// ---------------------------------------------------------------------------------------------

test("rebutan nyata: transaksi absen dijalankan langsung (tanpa antrean) serentak untuk satu akun berakhir konsisten dan tanpa galat selain aborted", async (t) => {
  const P = "bal-langsung";
  const peserta = akun[6];
  await semai(P, { anggota: [{ uid: peserta.uid }], pertemuan: { A_pu_1: terbuka(), A_pk_2: terbuka() } });
  const masukan = (pertemuanId, nilai) => ({
    uid: peserta.uid,
    programId: P,
    pertemuanId,
    kelas: "A",
    mapel: pertemuanId.split("_")[1],
    fase: Number(pertemuanId.split("_")[2]),
    bentuk: { jenis: "token", nilai },
  });
  const t1 = (await kode(0, { pertemuanId: "A_pu_1" })).token;
  const t2 = (await kode(0, { pertemuanId: "A_pk_2" })).token;
  const jalankan = (m) =>
    TR.jalankanAbsen(dbAdmin, m).then(
      (r) => ({ ok: r }),
      (e) => ({ lempar: e }),
    );
  const hasil = await serentak(t, "transaksi langsung tanpa antrean", [
    jalankan(masukan("A_pu_1", t1)),
    jalankan(masukan("A_pu_1", t1)),
    jalankan(masukan("A_pu_1", t1)),
    jalankan(masukan("A_pk_2", t2)),
    jalankan(masukan("A_pk_2", t2)),
  ]);
  for (const h of hasil) {
    if (h.lempar !== undefined) {
      assert.equal(h.lempar.code, "aborted", `satu-satunya galat sah: ${h.lempar?.message}`);
      assert.equal(h.lempar.message, SIBUK);
    } else {
      assert.equal(h.ok.jenis, "selesai", JSON.stringify(h.ok));
      assert.ok(["berhasil", "sudahAbsen"].includes(h.ok.keluaran.status));
      keluaranSah("absen", h.ok.keluaran);
    }
  }
  // Di tengah rebutan: tidak ada pembaruan hilang dan tidak ada dokumen ganda.
  const tengah = await baca.absenSemua(P);
  const skorTengah = await baca.skor(P, peserta.uid);
  assert.ok(tengah.length <= 2);
  assert.equal(skorTengah?.hadir ?? 0, tengah.length, "skor.hadir = jumlah dokumen absen");
  assert.equal(skorTengah?.poin ?? 0, tengah.reduce((n, a) => n + a.poinDasar + a.poinBonus, 0));
  // Seperti klien: yang aborted dikirim ulang satu per satu; sesudahnya keadaan akhir pasti.
  const masukanKe = [masukan("A_pu_1", t1), masukan("A_pu_1", t1), masukan("A_pu_1", t1), masukan("A_pk_2", t2), masukan("A_pk_2", t2)];
  for (const [i, h] of hasil.entries()) {
    if (h.lempar === undefined) continue;
    const ulang = await jalankan(masukanKe[i]);
    assert.equal(ulang.ok?.jenis, "selesai", JSON.stringify(ulang.lempar?.message));
    assert.ok(["berhasil", "sudahAbsen"].includes(ulang.ok.keluaran.status));
  }
  const akhir = await baca.absenSemua(P);
  assert.deepEqual(akhir.map((a) => a.id).sort(), [`A_pk_2_${peserta.uid}`, `A_pu_1_${peserta.uid}`].sort(), "tepat satu absen per pertemuan");
  const s = await baca.skor(P, peserta.uid);
  assert.equal(s.hadir, 2, "tidak ada pembaruan skor yang hilang");
  assert.equal(s.poin, 20);
  const ulang = await jalankan(masukan("A_pu_1", t1));
  assert.equal(ulang.ok?.keluaran?.status, "sudahAbsen");
  assert.equal(ulang.ok.keluaran.totalPoin, 20);
});

/** Hasil pemanggilan langsung ke lapisan transaksi (tanpa callable): `{ok: nilai}` atau `{lempar: galat}`. */
const langsung = (janji) =>
  janji.then(
    (r) => ({ ok: r }),
    (e) => ({ lempar: e }),
  );

/** Satu-satunya lemparan yang sah dari lapisan transaksi saat berebut: `aborted` "Server sedang sibuk. Coba lagi.". */
function harusSibuk(h, ket) {
  assert.equal(h.lempar?.code, "aborted", `${ket}: satu-satunya galat sah adalah aborted, dapat ${h.lempar?.code}: ${h.lempar?.message}`);
  assert.equal(h.lempar.message, SIBUK, ket);
}

/**
 * Tebakan kode 6 digit SALAH ditembakkan serentak LANGSUNG ke `jalankanAbsen` (Admin SDK), tanpa callable dan karena itu tanpa
 * antrean per-uid di dalam proses: yang menjaga penghitung hanyalah transaksi Firestore, seperti di produksi saat permintaan
 * jatuh ke instance berbeda. `aborted` sah dan diulang satu per satu (seperti klien). Invarian yang tidak bergantung urutan
 * ditegaskan di sini; mengembalikan alasan akhir tiap tebakan dan dokumen `coba` akhir.
 */
async function tebakLangsung(t, nama, P, peserta, jumlah, awal = { totalTebakan: 0, jumlahKunci: 0 }) {
  const salah = await kodeSalah();
  const m = { uid: peserta.uid, programId: P, pertemuanId: "A_pu_1", kelas: "A", mapel: "pu", fase: 1, bentuk: { jenis: "kode", nilai: salah } };
  const tembak = () => langsung(TR.jalankanAbsen(dbAdmin, m));
  const sah = ["kodeTidakValid", "terkunci", "terlaluBanyak"];
  const periksa = (h, ket) => {
    if (h.lempar !== undefined) return harusSibuk(h, ket);
    assert.equal(h.ok.jenis, "galat", `${ket}: tebakan salah tidak pernah berhasil: ${JSON.stringify(h.ok)}`);
    assert.ok(sah.includes(h.ok.galat.alasan), `${ket}: alasan ${h.ok.galat.alasan}`);
  };
  const dievaluasi = (hasil) => hasil.filter((h) => h.ok?.galat?.alasan === "kodeTidakValid").length;

  const gelombang = await serentak(t, nama, Array.from({ length: jumlah }, tembak));
  gelombang.forEach((h, i) => periksa(h, `${nama} #${i}`));
  // Di tengah rebutan (sebelum ada yang diulang): tiap jawaban kodeTidakValid tercatat TEPAT sekali, yang aborted tidak tercatat.
  const tengah = await baca.coba(P, peserta.uid);
  assert.equal((tengah?.totalTebakan ?? awal.totalTebakan) - awal.totalTebakan, dievaluasi(gelombang), `${nama}: tanpa pembaruan hilang dan tanpa hitungan ganda`);

  const akhir = [...gelombang];
  for (let putaran = 0; putaran < 4 && akhir.some((h) => h.lempar !== undefined); putaran++) {
    for (const [i, h] of akhir.entries()) {
      if (h.lempar === undefined) continue;
      akhir[i] = await tembak();
      periksa(akhir[i], `${nama} #${i} ulang`);
    }
  }
  assert.deepEqual(akhir.filter((h) => h.lempar !== undefined), [], `${nama}: semua akhirnya terjawab`);
  t.diagnostic(`${nama}: gelombang pertama ${gelombang.filter((h) => h.lempar !== undefined).length} aborted; akhir ${ringkas(akhir)}`);

  const c = await baca.coba(P, peserta.uid);
  const n = dievaluasi(akhir);
  assert.equal(c.totalTebakan, awal.totalTebakan + n, `${nama}: totalTebakan = awal + jumlah jawaban kodeTidakValid`);
  assert.ok(c.totalTebakan <= 15, `${nama}: totalTebakan ${c.totalTebakan} tidak pernah melewati 15`);
  assert.ok(c.gagalBeruntun >= 0 && c.gagalBeruntun <= 4, `${nama}: gagalBeruntun ${c.gagalBeruntun}`);
  assert.equal(c.jumlahKunci, awal.jumlahKunci + Math.floor(n / 5), `${nama}: satu kunci tiap lima tebakan yang dievaluasi`);
  assert.ok(c.jumlahKunci <= 3, `${nama}: jumlahKunci ${c.jumlahKunci}`);
  assert.equal((await baca.absenSemua(P)).length, 0, `${nama}: tidak ada absen`);
  assert.equal(await baca.skor(P, peserta.uid), undefined, `${nama}: tidak ada skor`);
  return { alasan: akhir.map((h) => h.ok.galat.alasan), coba: c, dievaluasi: n };
}

const hitung = (daftar, nilai) => daftar.filter((x) => x === nilai).length;

test("rebutan nyata: 40 kode salah langsung ke transaksi (tanpa antrean) dari keadaan segar: tepat 5 dievaluasi, satu kunci, sisanya terkunci", async (t) => {
  const P = "bal-langsung-tebak-segar";
  const peserta = akun[7];
  await semai(P, { anggota: [{ uid: peserta.uid }] });
  const { alasan, coba, dievaluasi } = await tebakLangsung(t, "40 kode salah langsung (segar)", P, peserta, 40);
  assert.equal(dievaluasi, 5, "kunci pertama menahan tebakan paralel: tidak ada tebakan keenam yang lolos lewat celah transaksi");
  assert.equal(coba.totalTebakan, 5);
  assert.equal(coba.jumlahKunci, 1);
  assert.equal(coba.gagalBeruntun, 0);
  assert.ok(ms(coba.sampai) > Date.now() + 3 * MENIT, "kunci 5 menit aktif");
  assert.equal(hitung(alasan, "terkunci"), 35);
});

test("rebutan nyata: 40 kode salah langsung ke transaksi satu langkah dari batas (14 tebakan): tepat satu dievaluasi, totalTebakan tepat 15", async (t) => {
  const P = "bal-langsung-tebak-satu";
  const peserta = akun[8];
  const awal = { totalTebakan: 14, jumlahKunci: 2 };
  await semai(P, { anggota: [{ uid: peserta.uid }], coba: [{ uid: peserta.uid, data: { ...awal, gagalBeruntun: 4, sampai: ts(Date.now() - MENIT) } }] });
  const salah = await kodeSalah();
  const m = { uid: peserta.uid, programId: P, pertemuanId: "A_pu_1", kelas: "A", mapel: "pu", fase: 1, bentuk: { jenis: "kode", nilai: salah } };
  const tembak = () => langsung(TR.jalankanAbsen(dbAdmin, m));
  const gelombang = await serentak(t, "40 kode salah langsung (14 tebakan)", Array.from({ length: 40 }, tembak));
  const akhir = [...gelombang];
  for (let putaran = 0; putaran < 4; putaran++) {
    for (const [i, h] of akhir.entries()) {
      if (h.lempar === undefined) continue;
      harusSibuk(h, `#${i}`);
      akhir[i] = await tembak();
    }
  }
  assert.deepEqual(akhir.filter((h) => h.ok?.jenis !== "galat"), [], "semua terjawab dengan galat absen");
  const alasan = akhir.map((h) => h.ok.galat.alasan);
  assert.equal(hitung(alasan, "kodeTidakValid"), 1, "tepat satu tebakan (yang ke-15) dievaluasi, walau 40 transaksi membaca penghitung 14 bersamaan");
  assert.equal(hitung(alasan, "terlaluBanyak"), 39);
  const c = await baca.coba(P, peserta.uid);
  assert.equal(c.totalTebakan, 15, "penghitung atomik: tidak pernah melewati batas");
  assert.equal(c.jumlahKunci, 3);
  assert.equal((await baca.absenSemua(P)).length, 0);
});

test("rebutan nyata: 40 kode salah langsung ke transaksi dari dua kunci terlewat (10 tebakan): tepat 5 dievaluasi lalu menetap di 15", async (t) => {
  const P = "bal-langsung-tebak-batas";
  const peserta = akun[9];
  const awal = { totalTebakan: 10, jumlahKunci: 2 };
  await semai(P, { anggota: [{ uid: peserta.uid }], coba: [{ uid: peserta.uid, data: { ...awal, gagalBeruntun: 0, sampai: ts(Date.now() - MENIT) } }] });
  const { alasan, coba, dievaluasi } = await tebakLangsung(t, "40 kode salah langsung (10 tebakan, dua kunci)", P, peserta, 40, awal);
  assert.equal(dievaluasi, 5);
  assert.equal(coba.totalTebakan, 15, "tepat 15, tidak pernah lebih");
  assert.equal(coba.jumlahKunci, 3);
  assert.equal(hitung(alasan, "terlaluBanyak"), 35);
  // Sesudah menetap, kode BENAR pun ditolak tanpa absen (lewat jalur langsung yang sama).
  const benar = await langsung(TR.jalankanAbsen(dbAdmin, { uid: peserta.uid, programId: P, pertemuanId: "A_pu_1", kelas: "A", mapel: "pu", fase: 1, bentuk: { jenis: "kode", nilai: (await kode()).kode } }));
  assert.equal(benar.ok?.galat?.alasan, "terlaluBanyak");
  assert.equal((await baca.absenSemua(P)).length, 0);
});

test("rebutan nyata: 20 kode salah dan 20 token benar langsung ke transaksi untuk satu akun: paling banyak satu absen, dan tebakan sebelum absen terhitung tepat", async (t) => {
  const P = "bal-langsung-tebak-campur";
  const peserta = akun[10];
  await semai(P, { anggota: [{ uid: peserta.uid }] });
  const salah = await kodeSalah();
  const token = (await kode()).token;
  const m = (bentuk) => ({ uid: peserta.uid, programId: P, pertemuanId: "A_pu_1", kelas: "A", mapel: "pu", fase: 1, bentuk });
  const hasil = await serentak(
    t,
    "20 kode salah + 20 token benar langsung",
    Array.from({ length: 40 }, (_, i) => langsung(TR.jalankanAbsen(dbAdmin, m(i % 2 === 0 ? { jenis: "kode", nilai: salah } : { jenis: "token", nilai: token })))),
  );
  for (const [i, h] of hasil.entries()) {
    if (h.lempar !== undefined) harusSibuk(h, `#${i}`);
    else if (h.ok.jenis === "selesai") assert.ok(["berhasil", "sudahAbsen"].includes(h.ok.keluaran.status));
    else assert.ok(["kodeTidakValid", "terkunci"].includes(h.ok.galat.alasan), `#${i}: ${h.ok.galat.alasan}`);
  }
  assert.ok(hasil.filter((h) => h.ok?.keluaran?.status === "berhasil").length <= 1, "paling banyak satu transaksi yang membuat absen");
  const semua = await baca.absenSemua(P);
  assert.ok(semua.length <= 1);
  const s = await baca.skor(P, peserta.uid);
  assert.equal(s?.hadir ?? 0, semua.length, "skor.hadir = jumlah dokumen absen");
  assert.equal(s?.poin ?? 0, semua.length * 10);
  const c = await baca.coba(P, peserta.uid);
  assert.ok((c?.totalTebakan ?? 0) <= hasil.filter((h) => h.ok?.galat?.alasan === "kodeTidakValid").length, "penghitung tidak pernah lebih dari tebakan yang dijawab salah");
  assert.ok((c?.totalTebakan ?? 0) <= 5 && (c?.jumlahKunci ?? 0) <= 1);
});

// ---------------------------------------------------------------------------------------------
// Pembukaan, penutupan, dan pemindaian serentak
// ---------------------------------------------------------------------------------------------

test("balapan: empat pembukaan serentak oleh fasilitator dan admin menghasilkan satu pembukaan: bukaKe 1 sama dengan rahasia/kunci", async (t) => {
  const P = "bal-buka-ganda";
  await semai(P, { pertemuan: { A_pu_1: {} } });
  const pengirim = (i) => (i % 2 === 0 ? fasilitator : admin);
  const awal = await serentak(t, "empat pembukaan", Array.from({ length: 4 }, (_, i) => selesaikan(presensi(pengirim(i), "buka", P))));
  assert.deepEqual(awal.filter((h) => h.galat !== undefined && !sibuk(h)), [], `galat tidak sah: ${JSON.stringify(hitungGalat(awal))}`);
  const hasil = await ulangiYangSibuk(awal, (i) => presensi(pengirim(i), "buka", P)); // klien mengulang yang aborted
  assert.deepEqual(hasil.filter((h) => h.ok === undefined), [], "semua akhirnya terjawab");
  for (const h of hasil) keluaranSah("kelolaPresensi", h.ok, "buka");
  const p = await baca.pertemuan(P);
  const k = await baca.rahasia(P);
  assert.equal(p.absenDibuka, true);
  assert.equal(p.bukaKe, k.bukaKe, "bukaKe pertemuan = bukaKe rahasia");
  assert.equal(p.bukaKe, 1, "tanpa rotasi, hanya satu pembukaan yang memutar rahasia");
  for (const h of hasil) {
    assert.equal(h.ok.bukaKe, 1);
    assert.equal(h.ok.absenSampaiMs, ms(p.absenSampai), "semua mendapat keadaan yang sama");
  }
  assert.match(k.kunci, /^[0-9a-f]{64}$/);
});

test("balapan: dua pembukaan dengan rotasi serentak: keadaan akhir konsisten, bukaKe naik tepat dua kali tanpa nomor kembar", async (t) => {
  const P = "bal-buka-rotasi";
  await semai(P, { pertemuan: { A_pu_1: {} } });
  const pengirim = (i) => (i === 0 ? fasilitator : admin);
  const awal = await serentak(t, "dua rotasi", [0, 1].map((i) => selesaikan(presensi(pengirim(i), "buka", P, { rotasi: true }))));
  assert.deepEqual(awal.filter((h) => h.galat !== undefined && !sibuk(h)), []);
  // Rotasi yang aborted tidak mengubah apa pun; klien mengulangnya sehingga kedua rotasi akhirnya terjadi tepat sekali.
  const hasil = await ulangiYangSibuk(awal, (i) => presensi(pengirim(i), "buka", P, { rotasi: true }));
  assert.deepEqual(hasil.filter((h) => h.ok === undefined), []);
  const p = await baca.pertemuan(P);
  const k = await baca.rahasia(P);
  assert.equal(p.bukaKe, k.bukaKe, "bukaKe pertemuan = bukaKe rahasia");
  assert.equal(p.bukaKe, 2, "setiap rotasi menaikkan bukaKe tepat satu");
  assert.deepEqual(hasil.map((h) => h.ok.bukaKe).sort(), [1, 2], "bukaKe tidak kembar");
  assert.equal(ms(p.absenSampai) > Date.now(), true);
});

test("balapan: buka dan tutup bergantian serentak: keadaan akhir konsisten dan rahasia selalu sinkron dengan bukaKe", async (t) => {
  const P = "bal-buka-tutup";
  await semai(P, { pertemuan: { A_pu_1: {} } });
  const aksi = ["buka", "tutup", "buka", "tutup", "buka", "buka", "tutup", "buka"];
  const kirim = (i) => presensi(i % 2 === 0 ? fasilitator : admin, aksi[i], P);
  const awal = await serentak(t, "buka dan tutup bergantian", aksi.map((_, i) => selesaikan(kirim(i))));
  assert.deepEqual(awal.filter((h) => h.galat !== undefined && !sibuk(h)), []);
  const hasil = await ulangiYangSibuk(awal, kirim);
  assert.deepEqual(hasil.filter((h) => h.ok === undefined), [], "semua akhirnya terjawab");
  const p = await baca.pertemuan(P);
  const k = await baca.rahasia(P);
  assert.equal(k?.bukaKe, p.bukaKe, "rahasia ada dan sinkron dengan bukaKe pertemuan");
  assert.deepEqual(S.periksaBentukDokumen("rahasiaKunci", k), []);
  assert.deepEqual(S.periksaBentukDokumen("pertemuan", p, "A_pu_1"), []);
  if (p.absenDibuka) assert.ok(ms(p.absenSampai) > Date.now(), "terbuka berarti absenSampai di masa depan");
  assert.ok(p.bukaKe >= 1 && p.bukaKe <= 4, `bukaKe ${p.bukaKe}: paling banyak jumlah tutup + 1 pembukaan nyata`);
});

// ---------------------------------------------------------------------------------------------
// Rebutan nyata buka dan tutup (transaksi dipanggil langsung, tanpa antrean per-pertemuan di dalam proses)
// ---------------------------------------------------------------------------------------------

const PERTEMUAN_A = { id: "A_pu_1", kelas: "A", mapel: "pu" };
/** Pembangkit rahasia milik pemanggil ke-i: kunci yang tertulis menunjukkan transaksi siapa yang menulisnya. */
const kunciKe = (i) => Buffer.alloc(32, i + 1);
const heksKe = (i) => kunciKe(i).toString("hex");
const pembuka = (i) => (i % 2 === 0 ? fasilitator.uid : admin.uid);

/** Ulangi satu per satu (seperti klien) pemanggilan langsung yang `aborted`; selain `aborted` tidak ada lemparan yang sah. */
async function ulangiLangsung(hasil, ulang, ket) {
  const akhir = [...hasil];
  for (let putaran = 0; putaran < 4 && akhir.some((h) => h.lempar !== undefined); putaran++) {
    for (const [i, h] of akhir.entries()) {
      if (h.lempar === undefined) continue;
      harusSibuk(h, `${ket} #${i}`);
      akhir[i] = await ulang(i);
    }
  }
  assert.deepEqual(akhir.filter((h) => h.lempar !== undefined).map((h) => h.lempar.message), [], `${ket}: semua akhirnya terjawab`);
  return akhir;
}

test("rebutan nyata: enam buka langsung ke transaksi (tanpa antrean) pada pertemuan tertutup menghasilkan TEPAT satu pembukaan; rahasia milik pemenangnya", async (t) => {
  for (let ronde = 0; ronde < 3; ronde++) {
    const P = `bal-langsung-buka-${ronde}`;
    await semai(P, { pertemuan: { A_pu_1: {} } });
    const buka = (i) => langsung(BK.jalankanBuka(dbAdmin, { uid: pembuka(i), programId: P, pertemuan: PERTEMUAN_A, rotasi: false }, () => kunciKe(i)));
    const gelombang = await serentak(t, `enam buka langsung (ronde ${ronde})`, Array.from({ length: 6 }, (_, i) => buka(i)));
    // Sebelum ada yang diulang: yang sudah terjawab tidak boleh memuat dua pembukaan.
    assert.ok(gelombang.filter((h) => h.ok?.jenis === "buka").length <= 1, `ronde ${ronde}: dua transaksi sama-sama merasa membuka`);
    const hasil = await ulangiLangsung(gelombang, buka, `buka ronde ${ronde}`);
    for (const h of hasil) assert.ok(["buka", "kembalikan"].includes(h.ok.jenis), JSON.stringify(h.ok));
    const pemenang = hasil.map((h, i) => (h.ok.jenis === "buka" ? i : -1)).filter((i) => i >= 0);
    assert.equal(pemenang.length, 1, `ronde ${ronde}: tepat satu pembukaan nyata, sisanya mengembalikan keadaan yang ada`);
    const p = await baca.pertemuan(P);
    const k = await baca.rahasia(P);
    assert.equal(p.absenDibuka, true);
    assert.equal(p.bukaKe, 1, "bukaKe naik tepat sekali");
    assert.equal(k.bukaKe, 1, "bukaKe rahasia = bukaKe pertemuan");
    assert.equal(k.kunci, heksKe(pemenang[0]), "rahasia yang tersimpan ditulis transaksi yang sama dengan pembukaannya");
    assert.equal(p.diperbaruiOleh, pembuka(pemenang[0]));
    for (const h of hasil) {
      assert.equal(h.ok.bukaKe, 1);
      assert.equal(h.ok.absenSampaiMs, ms(p.absenSampai), "semua mendapat keadaan yang sama");
    }
    assert.deepEqual(S.periksaBentukDokumen("rahasiaKunci", k), []);
    assert.deepEqual(S.periksaBentukDokumen("pertemuan", p, "A_pu_1"), []);
  }
});

test("rebutan nyata: enam rotasi langsung ke transaksi (tanpa antrean): bukaKe naik tepat enam kali tanpa nomor kembar, rahasia akhir milik rotasi terakhir", async (t) => {
  const P = "bal-langsung-rotasi";
  await semai(P, { pertemuan: { A_pu_1: {} } });
  const rotasi = (i) => langsung(BK.jalankanBuka(dbAdmin, { uid: pembuka(i), programId: P, pertemuan: PERTEMUAN_A, rotasi: true }, () => kunciKe(i)));
  const gelombang = await serentak(t, "enam rotasi langsung", Array.from({ length: 6 }, (_, i) => rotasi(i)));
  const nomorAwal = gelombang.filter((h) => h.ok !== undefined).map((h) => h.ok.bukaKe);
  assert.equal(new Set(nomorAwal).size, nomorAwal.length, `nomor bukaKe kembar di gelombang pertama: ${nomorAwal}`);
  const tengah = await baca.pertemuan(P);
  assert.equal(tengah.bukaKe, nomorAwal.length, "tiap rotasi yang terjawab menaikkan bukaKe tepat satu (tanpa pembaruan hilang)");
  assert.equal((await baca.rahasia(P)).bukaKe, tengah.bukaKe);

  const hasil = await ulangiLangsung(gelombang, rotasi, "rotasi");
  for (const h of hasil) assert.equal(h.ok.jenis, "buka", JSON.stringify(h.ok));
  assert.deepEqual(hasil.map((h) => h.ok.bukaKe).sort((a, b) => a - b), [1, 2, 3, 4, 5, 6], "enam rotasi, enam nomor berurutan");
  const terakhir = hasil.findIndex((h) => h.ok.bukaKe === 6);
  const p = await baca.pertemuan(P);
  const k = await baca.rahasia(P);
  assert.equal(p.bukaKe, 6);
  assert.equal(k.bukaKe, 6);
  assert.equal(k.kunci, heksKe(terakhir), "rahasia akhir ditulis rotasi bernomor terakhir (rahasia dan bukaKe satu transaksi)");
  assert.equal(ms(p.absenSampai), hasil[terakhir].ok.absenSampaiMs);
  assert.equal(p.diperbaruiOleh, pembuka(terakhir));
});

test("rebutan nyata: rotasi melawan tutup langsung ke transaksi (tanpa antrean): rahasia selalu sinkron dengan bukaKe dan keadaan akhir milik satu transaksi utuh", async (t) => {
  const sebaran = { terbuka: 0, tertutup: 0 };
  for (let ronde = 0; ronde < 4; ronde++) {
    const P = `bal-langsung-buka-tutup-${ronde}`;
    await semai(P, {}); // terbuka, bukaKe 1, rahasia disemai
    // Urutan pengiriman digilir supaya bukan selalu jenis yang sama yang berangkat lebih dulu.
    const jenis = Array.from({ length: 8 }, (_, i) => ((i + ronde) % 2 === 0 ? "rotasi" : "tutup"));
    const kirim = (i) =>
      jenis[i] === "rotasi"
        ? langsung(BK.jalankanBuka(dbAdmin, { uid: pembuka(i), programId: P, pertemuan: PERTEMUAN_A, rotasi: true }, () => kunciKe(i)))
        : langsung(TT.jalankanTutup(dbAdmin, { uid: pembuka(i), programId: P, pertemuan: PERTEMUAN_A }));
    const sebelum = Date.now();
    const hasil = await serentak(t, `empat rotasi lawan empat tutup langsung (ronde ${ronde})`, jenis.map((_, i) => kirim(i)));
    const sesudah = Date.now();
    hasil.forEach((h, i) => {
      if (h.lempar !== undefined) return harusSibuk(h, `ronde ${ronde} #${i}`);
      if (jenis[i] === "rotasi") assert.equal(h.ok.jenis, "buka", JSON.stringify(h.ok));
      else assert.ok(["tutup", "sudahTutup"].includes(h.ok.jenis), JSON.stringify(h.ok));
    });
    const rotasiJadi = hasil.map((h, i) => ({ i, h })).filter(({ i, h }) => jenis[i] === "rotasi" && h.ok !== undefined);
    const nomor = rotasiJadi.map(({ h }) => h.ok.bukaKe).sort((a, b) => a - b);
    assert.deepEqual(nomor, rotasiJadi.map((_, n) => n + 2), `ronde ${ronde}: nomor bukaKe berurutan dari 2 tanpa kembar: ${nomor}`);

    const p = await baca.pertemuan(P);
    const k = await baca.rahasia(P);
    assert.equal(p.bukaKe, 1 + rotasiJadi.length, `ronde ${ronde}: bukaKe = 1 + rotasi yang terjawab (tutup tidak menyentuh bukaKe)`);
    assert.equal(k.bukaKe, p.bukaKe, `ronde ${ronde}: rahasia sinkron dengan bukaKe pertemuan`);
    const terakhir = rotasiJadi.find(({ h }) => h.ok.bukaKe === p.bukaKe);
    assert.equal(k.kunci, terakhir === undefined ? RAHASIA : heksKe(terakhir.i), `ronde ${ronde}: rahasia milik rotasi bernomor terakhir`);
    assert.deepEqual(S.periksaBentukDokumen("rahasiaKunci", k), []);
    assert.deepEqual(S.periksaBentukDokumen("pertemuan", p, "A_pu_1"), []);
    if (p.absenDibuka) {
      // Penulis terakhir adalah rotasi: absenSampai harus persis milik rotasi bernomor terakhir (bukan campuran dengan tutup).
      assert.notEqual(terakhir, undefined);
      assert.equal(ms(p.absenSampai), terakhir.h.ok.absenSampaiMs, `ronde ${ronde}: absenSampai milik rotasi terakhir`);
      assert.ok(ms(p.absenSampai) > sesudah);
      sebaran.terbuka += 1;
    } else {
      // Penulis terakhir adalah tutup: absenSampai persis milik salah satu tutup yang terjawab, dan sudah lewat.
      const tutupJadi = hasil.filter((h, i) => jenis[i] === "tutup" && h.ok?.jenis === "tutup").map((h) => h.ok.absenSampaiMs);
      assert.ok(tutupJadi.includes(ms(p.absenSampai)), `ronde ${ronde}: absenSampai ${ms(p.absenSampai)} milik salah satu tutup ${tutupJadi}`);
      assert.ok(ms(p.absenSampai) >= sebelum - 1000 && ms(p.absenSampai) <= sesudah + 1000);
      sebaran.tertutup += 1;
    }
  }
  t.diagnostic(`keadaan akhir per ronde: ${JSON.stringify(sebaran)}`);
});

/**
 * Pemindai ke-i mulai `awalPindai + i x 3` ms sesudah putaran dimulai; aksi staf (tutup atau rotasi) mulai sesudah `tunda` ms, jadi
 * pada enam putaran dasar jatuh di antara pemindai pertama dan terakhir. Tes tidak mengandalkan pembagian "sempat" dan
 * "terlambat" tertentu per putaran (itu ditentukan latensi emulator), tetapi MENEGASKAN bahwa gabungan semua putaran memuat
 * keduanya: tanpa itu tes bisa hijau tanpa pernah menguji batasnya (mis. semua pemindai selalu mendahului aksi staf).
 */
const JEDA_AKSI_STAF = [0, 8, 16, 24, 32, 45].map((tunda) => ({ tunda, awalPindai: 0 }));
/** Paling banyak putaran tambahan untuk mengisi sisi yang belum pernah muncul. */
const PUTARAN_TAMBAHAN_MAKS = 6;

/**
 * Jalankan `putaran({tunda, awalPindai}, nomor)` untuk enam putaran dasar; `putaran` mengembalikan `{sempat, terlambat}` (jumlah
 * pemindai yang lolos dan yang ditolak karena aksi staf). Bila sesudah itu salah satu sisi masih nol, tambah putaran yang menggeser
 * waktunya ke arah sisi itu (aksi staf makin awal atau makin lambat terhadap pemindai), paling banyak `PUTARAN_TAMBAHAN_MAKS`
 * kali. Gagal bila sampai akhir salah satu sisi tetap nol.
 */
async function putaranBerbatas(t, nama, putaran) {
  const jumlah = { sempat: 0, terlambat: 0, campur: 0 };
  const catat = (h) => {
    jumlah.sempat += h.sempat;
    jumlah.terlambat += h.terlambat;
    if (h.sempat > 0 && h.terlambat > 0) jumlah.campur += 1;
  };
  let nomor = 0;
  for (const jeda of JEDA_AKSI_STAF) catat(await putaran(jeda, nomor++));
  for (let tambahan = 1; tambahan <= PUTARAN_TAMBAHAN_MAKS && (jumlah.sempat === 0 || jumlah.terlambat === 0); tambahan++) {
    // Belum ada yang terlambat: pemindai ditahan makin lama sesudah aksi staf. Belum ada yang sempat: aksi staf ditahan makin lama.
    const jeda = jumlah.terlambat === 0 ? { tunda: 0, awalPindai: 60 * tambahan } : { tunda: 150 * tambahan, awalPindai: 0 };
    t.diagnostic(`${nama}: putaran tambahan ${tambahan} ${JSON.stringify(jeda)} (sejauh ini ${JSON.stringify(jumlah)})`);
    catat(await putaran(jeda, nomor++));
  }
  t.diagnostic(`${nama}: ${nomor} putaran; ${JSON.stringify(jumlah)}`);
  assert.ok(jumlah.sempat > 0, `${nama}: tidak ada satu pun pemindai yang lolos sebelum aksi staf, jadi sisi "sempat" tidak teruji`);
  assert.ok(jumlah.terlambat > 0, `${nama}: tidak ada satu pun pemindai yang ditolak karena aksi staf, jadi sisi "terlambat" tidak teruji`);
}

test("balapan: 12 pemindai dan penutupan serentak (enam putaran dengan jeda berbeda): tiap pemindai berhasil atau absenTutup, absen tepat untuk yang berhasil; kedua sisi batas benar-benar terjadi", async (t) => {
  const peserta = akun.slice(0, 12);
  await putaranBerbatas(t, "pemindai lawan tutup", async ({ tunda, awalPindai }, putaran) => {
    const P = `bal-absen-tutup-${putaran}`;
    await semai(P, { anggota: peserta.map((a) => ({ uid: a.uid })) });
    const token = (await kode()).token;
    const permintaan = [
      ...peserta.map((a, i) => tidur(awalPindai + i * 3).then(() => selesaikan(absen(a, P, { token })))),
      tidur(tunda).then(() => selesaikan(presensi(fasilitator, "tutup", P))),
    ];
    const hasil = await serentak(t, `pemindai dan tutup (tutup pada ${tunda} ms, pemindai mulai ${awalPindai} ms)`, permintaan);
    const pindai = hasil.slice(0, 12);
    let tutup = hasil[12];
    if (sibuk(tutup)) tutup = await selesaikan(presensi(fasilitator, "tutup", P)); // klien mengulang
    assert.deepEqual(tutup.ok, { ditutup: true }, `putaran ${putaran}: ${JSON.stringify(tutup)}`);
    const sah = (h) => h.ok?.status === "berhasil" || h.galat?.details?.alasan === "absenTutup" || sibuk(h);
    assert.deepEqual(pindai.filter((h) => !sah(h)), [], `putaran ${putaran}: hasil tidak sah: ${JSON.stringify(hitungGalat(pindai))}`);
    const berhasilUid = peserta.filter((_, i) => pindai[i].ok?.status === "berhasil").map((a) => a.uid).sort();
    const semuaAbsen = await baca.absenSemua(P);
    assert.deepEqual(semuaAbsen.map((a) => a.uid).sort(), berhasilUid, `putaran ${putaran}: dokumen absen persis untuk yang berhasil`);
    const semuaSkor = await baca.skorSemua(P);
    assert.deepEqual(semuaSkor.map((s) => s.uid).sort(), berhasilUid);
    for (const s of semuaSkor) {
      assert.equal(s.hadir, 1);
      assert.equal(s.poin, 10);
    }
    assert.equal((await baca.pertemuan(P)).absenDibuka, false, "akhirnya tertutup");
    // sesudah tutup, yang belum absen ditolak (absenTutup), yang sudah absen pun ditolak karena absen tertutup
    for (const a of peserta.filter((x) => !berhasilUid.includes(x.uid)).slice(0, 2)) {
      assert.equal((await galatDari(absen(a, P, { token })))?.details?.alasan, "absenTutup");
    }
    return { sempat: berhasilUid.length, terlambat: pindai.filter((h) => h.galat?.details?.alasan === "absenTutup").length };
  });
});

test("balapan: pemindai dengan token lama dan rotasi serentak (enam putaran): yang lolos tercatat tepat, yang terlambat ditolak tanpa dihitung; kedua sisi batas benar-benar terjadi", async (t) => {
  const peserta = akun.slice(12, 22);
  await putaranBerbatas(t, "pemindai lawan rotasi", async ({ tunda, awalPindai }, putaran) => {
    const P = `bal-absen-rotasi-${putaran}`;
    await semai(P, { anggota: peserta.map((a) => ({ uid: a.uid })) });
    const lama = (await kode()).token;
    const permintaan = [
      ...peserta.map((a, i) => tidur(awalPindai + i * 3).then(() => selesaikan(absen(a, P, { token: lama })))),
      tidur(tunda).then(() => selesaikan(presensi(fasilitator, "buka", P, { rotasi: true }))),
    ];
    const hasil = await serentak(t, `pemindai dan rotasi (rotasi pada ${tunda} ms, pemindai mulai ${awalPindai} ms)`, permintaan);
    const pindai = hasil.slice(0, 10);
    let rotasi = hasil[10];
    if (sibuk(rotasi)) rotasi = await selesaikan(presensi(fasilitator, "buka", P, { rotasi: true })); // klien mengulang
    assert.ok(rotasi.ok !== undefined, `putaran ${putaran}: ${JSON.stringify(rotasi)}`);
    const sah = (h) => h.ok?.status === "berhasil" || h.galat?.details?.alasan === "kodeTidakValid" || sibuk(h);
    assert.deepEqual(pindai.filter((h) => !sah(h)), [], `putaran ${putaran}: hasil tidak sah: ${JSON.stringify(hitungGalat(pindai))}`);
    const berhasilUid = peserta.filter((_, i) => pindai[i].ok?.status === "berhasil").map((a) => a.uid).sort();
    assert.deepEqual((await baca.absenSemua(P)).map((a) => a.uid).sort(), berhasilUid, `putaran ${putaran}`);
    assert.deepEqual(await baca.cobaSemua(P), [], "token yang kedaluwarsa karena rotasi tidak dihitung");
    const p = await baca.pertemuan(P);
    const k = await baca.rahasia(P);
    assert.equal(p.bukaKe, k.bukaKe, "bukaKe pertemuan = bukaKe rahasia");
    assert.equal(p.bukaKe, 2, "tepat satu rotasi");
    // setelah rotasi, token lama selalu ditolak
    const sisa = peserta.find((x) => !berhasilUid.includes(x.uid));
    if (sisa !== undefined) assert.equal((await galatDari(absen(sisa, P, { token: lama })))?.details?.alasan, "kodeTidakValid");
    return { sempat: berhasilUid.length, terlambat: pindai.filter((h) => h.galat?.details?.alasan === "kodeTidakValid").length };
  });
});
