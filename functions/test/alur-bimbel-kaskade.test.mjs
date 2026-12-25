// Tes alur kaskade per-uid (kontrak bagian 2, 4, 8.2, 8.5, 8.10, 8.11, 12; amandemen A-06, A-08, A-34, A-36, A-56):
// keluarProgram, kelolaPendaftar.hapus, hapusPendaftarProgram, hapusAkunSaya, tes generik "redteam: tidak ada jejak
// setelah hapus" (memindai seluruh Firestore dan Storage), pelaksana `hapusDataUid` yang dipanggil langsung, tes skala,
// dan gating tryout program di ujian.ts. Butuh emulator auth, firestore, functions, dan storage:
//   npm run build && firebase emulators:exec --project demo-kertas-kosong --only auth,firestore,functions,storage \
//     "node --test --test-concurrency=1 test/alur-bimbel-kaskade.test.mjs"
// Data uji palsu (@contoh.id). Tes balapan menegaskan KEADAAN AKHIR (bukan siapa yang menang) dan himpunan galat sah.
import assert from "node:assert/strict";
import { after, before, describe, test } from "node:test";
import { isDeepStrictEqual } from "node:util";
import { deleteApp as tutupAplikasiAdmin, initializeApp as mulaiAplikasiAdmin } from "firebase-admin/app";
import { getAuth as authAdmin } from "firebase-admin/auth";
import { getFirestore as firestoreAdmin } from "firebase-admin/firestore";
import { getStorage as storageAdmin } from "firebase-admin/storage";
import { doc, setDoc, Timestamp, writeBatch } from "firebase/firestore";
import { buatKlien, tutupKlien } from "./bantu.mjs";
import { fixtureSah, galatDari as galatMentah, PROYEK, siapkanAlur } from "./bantu-alur-bimbel.mjs";

const S = await import("../lib/bimbel/skema.js");
const K = await import("../lib/bimbel/kaskadeUid.js");

/** Seperti `galatDari`, tetapi tanpa akhiran status HTTP ` [404]` yang ditambahkan SDK klien pada pesan galat. */
async function galatDari(janji) {
  const g = await galatMentah(janji);
  return g === null ? null : { ...g, message: g.message.replace(/ \[\d{3}\]$/, "") };
}

const HARI = 86_400_000;
const BUCKET = `${PROYEK}.appspot.com`;
const PERTEMUAN = ["A_pu_1", "A_pu_2"];

let alur, admin, appAdmin, dbA, authA, bucket;
const aplikasiTamu = [];
let urutId = 0;
const idBaru = (awalan) => `${awalan}-${++urutId}`;

// ---------------------------------------------------------------------------------------------
// Pembantu: akses data
// ---------------------------------------------------------------------------------------------

const T = (ms) => Timestamp.fromMillis(ms);
const tulis = (jalur, data) => alur.seed((db) => setDoc(doc(db, jalur), data));
const gabung = (jalur, data) => alur.seed((db) => setDoc(doc(db, jalur), data, { merge: true }));
const baca = (jalur) => alur.baca(jalur);
const ada = async (jalur) => (await baca(jalur)) !== undefined;
const koleksi = (jalur) => alur.bacaKoleksi(jalur);

const F = (berkas, nama) => fixtureSah(berkas, nama).data;
const DASAR = {
  program: F("program", "bimbel lengkap 7 mapel 2 kelas 3 fase"),
  pendaftarPeserta: F("pendaftar", "peserta dewasa gap year, diterima berkelas"),
  pendaftarTentor: F("pendaftar", "tentor menunggu"),
  pendaftarFasilitator: F("pendaftar", "fasilitator diterima"),
  pendaftarSeminar: F("pendaftar", "seminar tanpa foto dan tanpa peran"),
  keanggotaanPeserta: F("keanggotaan", "peserta diterima berkelas"),
  keanggotaanTentor: F("keanggotaan", "tentor diterima dengan mapel dari slot"),
  skor: F("skor", "skor biasa"),
  absen: F("absen", "dengan bonus dan jejak bonus"),
  abstrak: F("abstrak", "diterima dengan poin"),
  koreksi: F("koreksi", "koreksi positif"),
  hadiah: F("hadiah", "hadiah dengan catatan"),
  kampanye: F("kampanye", "kampanye dari tryout"),
  coba: F("coba", "dua gagal beruntun"),
  catatan: F("catatan-internal", "catatan biasa"),
  materi: F("materi", "tautan https"),
  meet: F("meet", "Google Meet"),
  pertemuan: F("pertemuan", "terjadwal dua jam"),
  soal: F("bank-soal", "disetujui dengan stimulus dan jejak pemakaian"),
};

/**
 * Data pendaftaran di profil `pengguna/{uid}` (diisi dan diubah di Profil). A-148: tetap sampai AKUN dihapus; keluar program,
 * batal, `kelolaPendaftar.hapus`, `hapusPendaftarProgram`, dan retensi tidak menyentuhnya.
 */
const SALINAN_PROFIL = {
  noHp: "081234567890",
  alamat: "Jalan Contoh Nomor 1, Kota Contoh",
  tanggalLahir: "2005-01-20",
  eligibleSnbp: "tidak",
  nomorSnbp: "",
  minat: [{ kampus: "Universitas Contoh", jurusan: "Teknik Contoh" }],
  wali: { nama: "Ibu Contoh", noHp: "081211112222", hubungan: "Ibu" },
};
const KOLOM_SALINAN = Object.keys(SALINAN_PROFIL);

// ---------------------------------------------------------------------------------------------
// Pembantu: data seed
// ---------------------------------------------------------------------------------------------

/** Program bimbel contoh (fixture). Bawaan: belum berakhir (fase Maret 2027) dan berpenghitung 10. */
const dataProgram = (patch = {}) => ({
  ...DASAR.program,
  uji: false,
  jumlahPendaftar: 10,
  jumlahTentor: 10,
  jumlahFasilitator: 10,
  ...patch,
});
const berakhirLalu = () => T(Date.now() - HARI);
const berakhirNanti = () => T(Date.now() + 30 * HARI);

async function semaiProgram(pid, patch = {}) {
  await tulis(`program/${pid}`, dataProgram(patch));
  for (const id of PERTEMUAN) await tulis(`program/${pid}/pertemuan/${id}`, { ...DASAR.pertemuan, judul: id });
}

function dokPendaftar(pid, uid, { peran = "peserta", status = "diterima", kelas = "A", tanpaPeran = false } = {}) {
  const dasar = peran === "tentor" ? DASAR.pendaftarTentor : peran === "fasilitator" ? DASAR.pendaftarFasilitator : DASAR.pendaftarPeserta;
  const hasil = {
    ...dasar,
    uid,
    email: `${uid}@contoh.id`,
    programId: pid,
    peran,
    status,
    kelas: peran === "peserta" ? kelas : null,
    fotoPath: `foto/${pid}/${uid}/formal`,
  };
  if (tanpaPeran) delete hasil.peran;
  return hasil;
}

const dokKeanggotaan = (pid, uid, { peran = "peserta", status = "diterima", kelas = "A" } = {}) => ({
  ...(peran === "peserta" ? DASAR.keanggotaanPeserta : DASAR.keanggotaanTentor),
  uid,
  programId: pid,
  peran,
  status,
  kelas: peran === "peserta" ? kelas : null,
});

const unggahFoto = (pid, uid) =>
  bucket.file(`foto/${pid}/${uid}/formal`).save(Buffer.from("foto-contoh"), { contentType: "image/jpeg", resumable: false });
const adaFoto = async (pid, uid) => (await bucket.file(`foto/${pid}/${uid}/formal`).exists())[0];

/** Kampanye poin beserta hadiahnya (`{idKampanye: {uid: poin}}`); penghitungnya cocok dengan hadiahnya. */
async function semaiKampanye(pid, kampanye) {
  for (const [id, penerima] of Object.entries(kampanye)) {
    const poin = Object.values(penerima);
    await tulis(`program/${pid}/kampanye/${id}`, { ...DASAR.kampanye, status: "aktif", jumlahPenerima: poin.length, totalPoin: poin.reduce((j, p) => j + p, 0) });
    for (const [uid, p] of Object.entries(penerima)) await tulis(`program/${pid}/hadiah/${id}_${uid}`, { ...DASAR.hadiah, uid, kampanyeId: id, poin: p });
  }
}
/** `[jumlahPenerima, totalPoin]` satu kampanye. */
const angkaKampanye = async (pid, id) => {
  const k = await baca(`program/${pid}/kampanye/${id}`);
  return [k.jumlahPenerima, k.totalPoin];
};

/** Berkas jawaban formulir kabar (A-130) di Storage `jawaban/{pid}/{uid}/{nama}`. */
const unggahJawaban = (pid, uid, nama) =>
  bucket.file(`jawaban/${pid}/${uid}/${nama}`).save(Buffer.from("%PDF-1.4 contoh"), { contentType: "application/pdf", resumable: false, metadata: { metadata: { pemilik: uid } } });

/** Gambar soal bank milik uid di Storage (`bank/{uid}/{nama}`). */
const unggahBank = (uid, nama) =>
  bucket.file(`bank/${uid}/${nama}`).save(Buffer.from("gambar-soal-contoh"), { contentType: "image/png", resumable: false, metadata: { metadata: { pemilik: uid } } });
/** Nama berkas (tanpa awalan) di folder bank milik uid, terurut. */
const daftarBank = async (uid) => (await bucket.getFiles({ prefix: `bank/${uid}/` }))[0].map((b) => b.name.slice(`bank/${uid}/`.length)).sort();
/** URL unduhan Storage (bentuk yang ditanam editor) ke berkas bank milik uid, untuk disisipkan ke teks butir. */
const urlBank = (uid, nama) => `http://127.0.0.1:9199/v0/b/${BUCKET}/o/${encodeURIComponent(`bank/${uid}/${nama}`)}?alt=media&token=tok-contoh`;

/** Peserta lengkap di satu program: pendaftar, catatan internal, keanggotaan, skor, absen, abstrak, koreksi, coba, foto, data profil. */
async function semaiPeserta(pid, uid, opsi = {}) {
  await tulis(`program/${pid}/pendaftar/${uid}`, dokPendaftar(pid, uid, opsi));
  await tulis(`program/${pid}/catatanInternal/${uid}`, { ...DASAR.catatan, uid });
  await tulis(`keanggotaan/${uid}`, dokKeanggotaan(pid, uid, opsi));
  await tulis(`program/${pid}/skor/${uid}`, { ...DASAR.skor, uid });
  for (const id of PERTEMUAN) {
    await tulis(`program/${pid}/absen/${id}_${uid}`, { ...DASAR.absen, uid, programId: pid, pertemuanId: id, bonusOlehUid: "uid-pengurus-1" });
    await tulis(`program/${pid}/pertemuan/${id}/coba/${uid}`, { ...DASAR.coba, uid });
  }
  await tulis(`program/${pid}/abstrak/A_pu_1_${uid}`, { ...DASAR.abstrak, uid, ditinjauOlehUid: "uid-pengurus-1" });
  await tulis(`program/${pid}/koreksi/k-${uid}`, { ...DASAR.koreksi, uid, olehUid: "uid-pengurus-1" });
  await unggahFoto(pid, uid);
  await gabung(`pengguna/${uid}`, SALINAN_PROFIL);
}

/** Staf di satu program: pendaftar, keanggotaan, foto, data profil. */
async function semaiStaf(pid, uid, peran, opsi = {}) {
  await tulis(`program/${pid}/pendaftar/${uid}`, dokPendaftar(pid, uid, { peran, ...opsi }));
  await tulis(`keanggotaan/${uid}`, dokKeanggotaan(pid, uid, { peran, ...opsi }));
  await unggahFoto(pid, uid);
  await gabung(`pengguna/${uid}`, SALINAN_PROFIL);
}

const larikSlot = (uids) => uids.map((uid) => ({ uid, nama: `Nama ${uid.slice(0, 4)}` }));
const semaiSlot = (pid, id, { tentor = [], fasilitator = [] }) =>
  tulis(`program/${pid}/slot/${id}`, {
    kelas: id.split("_")[0],
    mapel: id.split("_")[1],
    tentor: larikSlot(tentor),
    tentorUid: [...tentor],
    fasilitator: larikSlot(fasilitator),
    fasilitatorUid: [...fasilitator],
    diperbarui: T(Date.now()),
  });

const soalBank = (id, { status, penulisUid, programId }) =>
  tulis(`bank_soal/${id}`, { ...DASAR.soal, status, penulisUid, penulisNama: "Budi Contoh", programId, catatanAdmin: "Catatan rahasia admin" });
/** Butir bank dengan isi yang diganti (untuk menyisipkan rujukan gambar ke teks, pilihan, pernyataan, pembahasan, bacaan). */
const soalBankIsi = (id, meta, isi) => soalBank(id, meta).then(() => gabung(`bank_soal/${id}`, isi));

// ---------------------------------------------------------------------------------------------
// Pembantu: keadaan
// ---------------------------------------------------------------------------------------------

const JEJAK_ADA = { pendaftar: true, catatanInternal: true, keanggotaan: true, skor: true, absen: 2, abstrak: true, koreksi: true, coba: 2, foto: true };
const JEJAK_TIADA = { pendaftar: false, catatanInternal: false, keanggotaan: false, skor: false, absen: 0, abstrak: false, koreksi: false, coba: 0, foto: false };

/** Jejak peserta (dari `semaiPeserta`) di satu program. `keanggotaan` benar hanya bila menunjuk program itu. */
async function jejakPeserta(pid, uid) {
  const absen = (await koleksi(`program/${pid}/absen`)).filter((d) => d.uid === uid).length;
  let coba = 0;
  for (const id of PERTEMUAN) if (await ada(`program/${pid}/pertemuan/${id}/coba/${uid}`)) coba += 1;
  return {
    pendaftar: await ada(`program/${pid}/pendaftar/${uid}`),
    catatanInternal: await ada(`program/${pid}/catatanInternal/${uid}`),
    keanggotaan: (await baca(`keanggotaan/${uid}`))?.programId === pid,
    skor: await ada(`program/${pid}/skor/${uid}`),
    absen,
    abstrak: await ada(`program/${pid}/abstrak/A_pu_1_${uid}`),
    koreksi: await ada(`program/${pid}/koreksi/k-${uid}`),
    coba,
    foto: await adaFoto(pid, uid),
  };
}

/** Data pendaftaran di profil masih utuh, nilai demi nilai (A-148). */
const salinanAda = async (uid) => {
  const p = await baca(`pengguna/${uid}`);
  return p !== undefined && KOLOM_SALINAN.every((k) => isDeepStrictEqual(p[k], SALINAN_PROFIL[k]));
};

const penghitung = async (pid) => {
  const p = await baca(`program/${pid}`);
  return { peserta: p.jumlahPendaftar, tentor: p.jumlahTentor, fasilitator: p.jumlahFasilitator };
};

const periksaKeluaran = (callable, hasil, aksi) => assert.deepEqual(S.periksaKeluaran(callable, hasil, aksi), [], `keluaran ${callable}${aksi ? `.${aksi}` : ""}`);

/** Akun Auth sudah tidak ada (Admin SDK Auth di emulator). */
async function akunHilang(uid) {
  try {
    await authA.getUser(uid);
    return false;
  } catch (e) {
    assert.equal(e.code, "auth/user-not-found");
    return true;
  }
}

const KODE_SAH_BALAPAN = new Set(["aborted"]);
/** Hasil panggilan serentak: setiap penolakan harus galat sah (`aborted`); kembalikan jumlah yang berhasil. */
async function jalankanBalapan(janji) {
  const hasil = await Promise.allSettled(janji);
  let berhasil = 0;
  for (const h of hasil) {
    if (h.status === "fulfilled") berhasil += 1;
    else {
      const kode = String(h.reason?.code ?? "").replace(/^functions\//, "");
      assert.ok(KODE_SAH_BALAPAN.has(kode), `galat balapan tidak sah: ${kode} ${h.reason?.message}`);
    }
  }
  return berhasil;
}

// ---------------------------------------------------------------------------------------------
// Pembantu: pemindaian seluruh emulator (redteam)
// ---------------------------------------------------------------------------------------------

/** Semua pasangan [jalurKolom, nilaiTeks] dalam nilai dokumen (rekursif; larik memakai `[i]`; kunci peta ikut diperiksa). */
function* aplatkan(nilai, jalur = "") {
  if (nilai === null || nilai === undefined) return;
  if (typeof nilai === "string") {
    yield [jalur, nilai];
    return;
  }
  if (Array.isArray(nilai)) {
    for (const [i, x] of nilai.entries()) yield* aplatkan(x, `${jalur}[${i}]`);
    return;
  }
  if (typeof nilai === "object") {
    if (typeof nilai.path === "string" && nilai.firestore !== undefined) {
      yield [jalur, nilai.path];
      return;
    }
    for (const [k, v] of Object.entries(nilai)) {
      const sub = jalur === "" ? k : `${jalur}.${k}`;
      yield [sub, k];
      yield* aplatkan(v, sub);
    }
  }
}

/** Pindai SELURUH Firestore (semua koleksi dan subkoleksi, termasuk dokumen hilang yang masih punya subkoleksi). */
async function pindaiFirestore(cari) {
  const hasil = [];
  const telusuri = async (kol) => {
    for (const ref of await kol.listDocuments()) {
      if (ref.path.includes(cari)) hasil.push({ jalur: ref.path, kolom: "(id)" });
      const snap = await ref.get();
      if (snap.exists) {
        for (const [kolom, teks] of aplatkan(snap.data())) if (teks.includes(cari)) hasil.push({ jalur: ref.path, kolom });
      }
      for (const sub of await ref.listCollections()) await telusuri(sub);
    }
  };
  for (const kol of await dbA.listCollections()) await telusuri(kol);
  return hasil;
}

/** Pindai SEMUA objek Storage (nama dan metadata). */
async function pindaiStorage(cari) {
  const hasil = [];
  const [berkas] = await bucket.getFiles();
  for (const b of berkas) {
    if (b.name.includes(cari)) hasil.push({ jalur: b.name, kolom: "(nama berkas)" });
    else if (JSON.stringify(b.metadata ?? {}).includes(cari)) hasil.push({ jalur: b.name, kolom: "(metadata)" });
  }
  return hasil;
}

/**
 * Jejak pelaku di dokumen MILIK ORANG LAIN yang diizinkan tersisa (inventaris bagian 12, baris jejak pelaku; A-56).
 * Daftar putih eksplisit: pola jalur dokumen dan nama kolom.
 */
const DAFTAR_PUTIH = [
  { nama: "absen.bonusOlehUid", pola: /^program\/[^/]+\/absen\/[^/]+$/, kolom: "bonusOlehUid" },
  { nama: "absen.manualOlehUid", pola: /^program\/[^/]+\/absen\/[^/]+$/, kolom: "manualOlehUid" },
  { nama: "abstrak.ditinjauOlehUid", pola: /^program\/[^/]+\/abstrak\/[^/]+$/, kolom: "ditinjauOlehUid" },
  { nama: "pendaftar.diputuskanOleh", pola: /^program\/[^/]+\/pendaftar\/[^/]+$/, kolom: "diputuskanOleh" },
  { nama: "program.dibuatOleh", pola: /^program\/[^/]+$/, kolom: "dibuatOleh" },
  { nama: "program.diperbaruiOleh", pola: /^program\/[^/]+$/, kolom: "diperbaruiOleh" },
];
const diizinkan = (h, tambahan = []) => [...DAFTAR_PUTIH, ...tambahan].some((w) => w.pola.test(h.jalur) && w.kolom === h.kolom);

// ---------------------------------------------------------------------------------------------
// Persiapan
// ---------------------------------------------------------------------------------------------

before(async () => {
  alur = await siapkanAlur();
  admin = await alur.akun("kas-admin", { admin: true });
  if (!process.env.STORAGE_EMULATOR_HOST && process.env.FIREBASE_STORAGE_EMULATOR_HOST) {
    process.env.STORAGE_EMULATOR_HOST = `http://${process.env.FIREBASE_STORAGE_EMULATOR_HOST}`;
  }
  appAdmin = mulaiAplikasiAdmin({ projectId: PROYEK, storageBucket: BUCKET }, "uji-kaskade");
  dbA = firestoreAdmin(appAdmin);
  authA = authAdmin(appAdmin);
  bucket = storageAdmin(appAdmin).bucket();
});

after(async () => {
  await tutupKlien(aplikasiTamu);
  await alur?.bersihkan();
  if (appAdmin) await tutupAplikasiAdmin(appAdmin);
});

const tamu = () => buatKlien(PROYEK, `kas-tamu-${++urutId}`, aplikasiTamu);

// ---------------------------------------------------------------------------------------------
// keluarProgram
// ---------------------------------------------------------------------------------------------

describe("keluarProgram", () => {
  test("peserta diterima keluar: semua jejaknya di program itu hilang, penghitung berkurang, orang lain utuh", async () => {
    const pid = idBaru("kl-peserta");
    const u = await alur.akun("kl-peserta");
    await semaiProgram(pid, { jumlahPendaftar: 3 });
    await semaiPeserta(pid, u.uid);
    await semaiPeserta(pid, "uid-kontrol-1");
    assert.deepEqual(await jejakPeserta(pid, u.uid), JEJAK_ADA, "prasyarat: seed lengkap");
    assert.ok(await salinanAda(u.uid), "prasyarat: data profil ada");

    const hasil = await u.panggil("keluarProgram", { programId: pid });
    assert.deepEqual(hasil, { keluar: true });
    periksaKeluaran("keluarProgram", hasil);

    assert.deepEqual(await jejakPeserta(pid, u.uid), JEJAK_TIADA);
    assert.deepEqual(await penghitung(pid), { peserta: 2, tentor: 10, fasilitator: 10 });
    assert.ok(await salinanAda(u.uid), "A-148: data pendaftaran di profil tetap walau tidak terdaftar di program lain");
    const profil = await baca(`pengguna/${u.uid}`);
    assert.equal(profil.nama, "Adik Pejuang", "isian profil milik pengguna tetap");
    assert.equal(profil.kota, "Kabupaten Gresik");
    assert.equal(profil.peran, "siswa", "akun tidak dihapus");
    assert.deepEqual(await jejakPeserta(pid, "uid-kontrol-1"), JEJAK_ADA, "orang lain tidak tersentuh");
    assert.equal((await baca("keanggotaan/uid-kontrol-1")).programId, pid);
  });

  test("keluar berulang: idempoten, penghitung tidak berkurang dua kali", async () => {
    const pid = idBaru("kl-ulang");
    const u = await alur.akun("kl-ulang");
    await semaiProgram(pid, { jumlahPendaftar: 4 });
    await semaiPeserta(pid, u.uid);
    for (let i = 0; i < 3; i++) assert.deepEqual(await u.panggil("keluarProgram", { programId: pid }), { keluar: true });
    assert.deepEqual(await jejakPeserta(pid, u.uid), JEJAK_TIADA);
    assert.equal((await penghitung(pid)).peserta, 3);
  });

  test("keluar dari satu program tidak menyentuh program lain; keanggotaan program lain dan data profil dipertahankan", async () => {
    const [p1, p2] = [idBaru("kl-dua-a"), idBaru("kl-dua-b")];
    const u = await alur.akun("kl-dua");
    await semaiProgram(p1, { jumlahPendaftar: 2 });
    await semaiProgram(p2, { jumlahPendaftar: 2 });
    await semaiPeserta(p1, u.uid);
    await semaiPeserta(p2, u.uid); // keanggotaan menunjuk p2 (ditulis terakhir)
    assert.equal((await baca(`keanggotaan/${u.uid}`)).programId, p2);

    await u.panggil("keluarProgram", { programId: p1 });
    const sisaP1 = await jejakPeserta(p1, u.uid);
    assert.deepEqual({ ...sisaP1, keanggotaan: false }, JEJAK_TIADA);
    assert.deepEqual(await jejakPeserta(p2, u.uid), JEJAK_ADA, "p2 utuh, termasuk keanggotaan yang menunjuk p2 (invarian 3)");
    assert.ok(await salinanAda(u.uid), "masih terdaftar di p2: data profil dipertahankan");
    assert.deepEqual(await penghitung(p1), { peserta: 1, tentor: 10, fasilitator: 10 });
    assert.deepEqual(await penghitung(p2), { peserta: 2, tentor: 10, fasilitator: 10 });

    await u.panggil("keluarProgram", { programId: p2 });
    assert.deepEqual(await jejakPeserta(p2, u.uid), JEJAK_TIADA);
    assert.ok(await salinanAda(u.uid), "A-148: tidak terdaftar di mana pun, data profil tetap sampai akun dihapus");
  });

  test("keanggotaan yang menunjuk program lain tidak dihapus walau pendaftaran di program ini ada", async () => {
    const [lama, baru] = [idBaru("kl-lama"), idBaru("kl-baru")];
    const u = await alur.akun("kl-anggota");
    await semaiProgram(lama);
    await semaiProgram(baru);
    await tulis(`program/${lama}/pendaftar/${u.uid}`, dokPendaftar(lama, u.uid, { status: "diterima" }));
    await tulis(`keanggotaan/${u.uid}`, dokKeanggotaan(baru, u.uid));
    await u.panggil("keluarProgram", { programId: lama });
    assert.equal(await ada(`program/${lama}/pendaftar/${u.uid}`), false);
    assert.equal((await baca(`keanggotaan/${u.uid}`)).programId, baru, "keanggotaan program lain tetap");
  });

  test("tentor di slot: keluar dari slot, butir bank soal program itu (draf dihapus, diajukan/disetujui dianonimkan), penulis materi dikosongkan", async () => {
    const pid = idBaru("kl-tentor");
    const [lainProgram, t, tLain, fas] = [idBaru("kl-tentor-lain"), await alur.akun("kl-tentor"), "uid-tentor-lain", "uid-fasil-lain"];
    await semaiProgram(pid, { jumlahTentor: 3 });
    await semaiProgram(lainProgram);
    await semaiStaf(pid, t.uid, "tentor");
    await semaiSlot(pid, "A_pu", { tentor: [t.uid, tLain], fasilitator: [fas] });
    await semaiSlot(pid, "A_pk", { tentor: [t.uid] });
    await semaiSlot(pid, "B_pu", { tentor: [tLain] });
    await tulis(`program/${pid}/materi/A_pu_1_1`, { ...DASAR.materi, penulisUid: t.uid });
    await tulis(`program/${pid}/pertemuan/A_pu_1`, { ...DASAR.pertemuan, diperbaruiOleh: t.uid });
    await tulis(`program/${pid}/meet/A_pu_1`, { ...DASAR.meet, diperbaruiOleh: t.uid });
    await soalBank("kl-soal-draf", { status: "draf", penulisUid: t.uid, programId: pid });
    await soalBank("kl-soal-revisi", { status: "perlu_revisi", penulisUid: t.uid, programId: pid });
    await soalBank("kl-soal-ajuan", { status: "diajukan", penulisUid: t.uid, programId: pid });
    await soalBank("kl-soal-setuju", { status: "disetujui", penulisUid: t.uid, programId: pid });
    await soalBank("kl-soal-program-lain", { status: "disetujui", penulisUid: t.uid, programId: lainProgram });
    await soalBank("kl-soal-tanpa-program", { status: "draf", penulisUid: t.uid, programId: null });
    await soalBank("kl-soal-orang-lain", { status: "draf", penulisUid: tLain, programId: pid });

    assert.deepEqual(await t.panggil("keluarProgram", { programId: pid }), { keluar: true });

    const a = await baca(`program/${pid}/slot/A_pu`);
    assert.deepEqual(a.tentorUid, [tLain]);
    assert.deepEqual(a.tentor.map((x) => x.uid), [tLain], "larik peta ikut dikeluarkan");
    assert.deepEqual(a.fasilitatorUid, [fas], "fasilitator lain tetap");
    assert.equal(a.fasilitator.length, 1);
    const b = await baca(`program/${pid}/slot/A_pk`);
    assert.deepEqual([b.tentorUid, b.tentor], [[], []]);
    assert.deepEqual((await baca(`program/${pid}/slot/B_pu`)).tentorUid, [tLain], "slot yang tidak memuat uid tidak berubah");

    assert.equal(await ada("bank_soal/kl-soal-draf"), false, "draf dihapus");
    assert.equal(await ada("bank_soal/kl-soal-revisi"), false, "perlu_revisi dihapus");
    for (const id of ["kl-soal-ajuan", "kl-soal-setuju"]) {
      const s = await baca(`bank_soal/${id}`);
      assert.equal(s.penulisUid, null, id);
      assert.equal(s.penulisNama, "", id);
      assert.equal(s.catatanAdmin, "", id);
      assert.equal(s.teks, DASAR.soal.teks, `${id}: isi soal tetap`);
      assert.equal(s.programId, pid);
    }
    assert.deepEqual((await baca("bank_soal/kl-soal-setuju")).dipakaiDi, DASAR.soal.dipakaiDi, "jejak pemakaian tryout tetap");
    assert.equal((await baca("bank_soal/kl-soal-program-lain")).penulisUid, t.uid, "butir program lain tidak tersentuh");
    assert.equal((await baca("bank_soal/kl-soal-tanpa-program")).penulisUid, t.uid, "butir tanpa program tidak tersentuh");
    assert.equal((await baca("bank_soal/kl-soal-orang-lain")).penulisUid, tLain);

    const materi = await baca(`program/${pid}/materi/A_pu_1_1`);
    assert.equal(materi.penulisUid, null, "penulis dikosongkan");
    assert.equal(materi.judul, DASAR.materi.judul, "isi materi tetap");
    assert.equal((await baca(`program/${pid}/pertemuan/A_pu_1`)).diperbaruiOleh, null);
    assert.equal((await baca(`program/${pid}/meet/A_pu_1`)).diperbaruiOleh, null);
    assert.equal((await baca(`program/${pid}/meet/A_pu_1`)).tautan, DASAR.meet.tautan);

    assert.deepEqual(await penghitung(pid), { peserta: 10, tentor: 2, fasilitator: 10 }, "hanya penghitung tentor yang berkurang");
    assert.equal(await ada(`program/${pid}/pendaftar/${t.uid}`), false);
    assert.equal(await ada(`keanggotaan/${t.uid}`), false);
    assert.equal(await adaFoto(pid, t.uid), false);

    // Ulang: tidak ada perubahan lagi.
    await t.panggil("keluarProgram", { programId: pid });
    assert.equal((await penghitung(pid)).tentor, 2);
    assert.deepEqual((await baca(`program/${pid}/slot/A_pu`)).tentorUid, [tLain]);
  });

  test("fasilitator di slot: keluar dari slot; jejak pelaku di absen orang lain tetap (inventaris bagian 12)", async () => {
    const pid = idBaru("kl-fasil");
    const f = await alur.akun("kl-fasil");
    await semaiProgram(pid, { jumlahFasilitator: 2 });
    await semaiStaf(pid, f.uid, "fasilitator");
    await semaiSlot(pid, "A_pu", { tentor: ["uid-tentor-lain"], fasilitator: [f.uid, "uid-fasil-lain"] });
    await tulis(`program/${pid}/meet/A_pu_1`, { ...DASAR.meet, diperbaruiOleh: f.uid });
    await tulis(`program/${pid}/absen/A_pu_1_uid-kontrol-2`, { ...DASAR.absen, uid: "uid-kontrol-2", bonusOlehUid: f.uid, manualOlehUid: f.uid });
    await tulis(`program/${pid}/abstrak/A_pu_1_uid-kontrol-2`, { ...DASAR.abstrak, uid: "uid-kontrol-2", ditinjauOlehUid: f.uid });

    await f.panggil("keluarProgram", { programId: pid });

    assert.deepEqual((await baca(`program/${pid}/slot/A_pu`)).fasilitatorUid, ["uid-fasil-lain"]);
    assert.deepEqual((await baca(`program/${pid}/slot/A_pu`)).tentorUid, ["uid-tentor-lain"]);
    assert.equal((await baca(`program/${pid}/meet/A_pu_1`)).diperbaruiOleh, null);
    assert.deepEqual(await penghitung(pid), { peserta: 10, tentor: 10, fasilitator: 1 });
    const absen = await baca(`program/${pid}/absen/A_pu_1_uid-kontrol-2`);
    assert.equal(absen.bonusOlehUid, f.uid, "jejak pelaku di dokumen milik orang lain tetap (anonim setelah akun dihapus)");
    assert.equal(absen.manualOlehUid, f.uid);
    assert.equal((await baca(`program/${pid}/abstrak/A_pu_1_uid-kontrol-2`)).ditinjauOlehUid, f.uid);
  });

  test("penghitung: status ditolak tidak mengurangi, pendaftar lama tanpa peran dibaca peserta, tidak pernah di bawah 0", async () => {
    const pid = idBaru("kl-hitung");
    const [ditolak, lama, kosong] = [await alur.akun("kl-ditolak"), await alur.akun("kl-lama-peran"), await alur.akun("kl-nol")];
    await semaiProgram(pid, { jumlahPendaftar: 5, jumlahTentor: 3, jumlahFasilitator: 0 });
    await tulis(`program/${pid}/pendaftar/${ditolak.uid}`, dokPendaftar(pid, ditolak.uid, { status: "ditolak" }));
    await tulis(`program/${pid}/pendaftar/${lama.uid}`, dokPendaftar(pid, lama.uid, { status: "menunggu", tanpaPeran: true }));
    await tulis(`program/${pid}/pendaftar/${kosong.uid}`, dokPendaftar(pid, kosong.uid, { peran: "fasilitator", status: "diterima" }));

    await ditolak.panggil("keluarProgram", { programId: pid });
    assert.equal((await penghitung(pid)).peserta, 5, "ditolak tidak ikut dihitung, jadi tidak dikurangi");
    assert.equal(await ada(`program/${pid}/pendaftar/${ditolak.uid}`), false);

    await lama.panggil("keluarProgram", { programId: pid });
    assert.equal((await penghitung(pid)).peserta, 4, "tanpa peran dibaca peserta");

    await kosong.panggil("keluarProgram", { programId: pid });
    assert.equal((await penghitung(pid)).fasilitator, 0, "penghitung 0 tidak menjadi negatif");
    assert.equal((await penghitung(pid)).tentor, 3);
  });

  test("seminar: keluar boleh dengan status apa pun, juga setelah hadir (A-219); jawaban, sertifikat, dan penunjuk Konsultasi Jurusan ikut hilang, bimbelnya utuh", async () => {
    const [seminar, bimbel] = [idBaru("kl-seminar"), idBaru("kl-seminar-bimbel")];
    const [hadir, ditolak] = [await alur.akun("kl-seminar-hadir"), await alur.akun("kl-seminar-ditolak")];
    await tulis(`program/${seminar}`, { jenis: "seminar", judul: "Seminar", status: "selesai", buka: T(Date.now() - 9 * HARI), tutup: T(Date.now() - HARI), seleksi: "manual", jumlahPendaftar: 2 });
    const semai = (uid, isi) => tulis(`program/${seminar}/pendaftar/${uid}`, { ...DASAR.pendaftarSeminar, uid, programId: seminar, ...isi });
    await semai(hadir.uid, { status: "diterima", hadir: { waktu: T(Date.now() - HARI), cara: "qr", olehUid: null } });
    await semai(ditolak.uid, { status: "ditolak" });
    await tulis(`program/${seminar}/jawaban/k-1_${hadir.uid}`, { uid: hadir.uid, kabarId: "k-1", isian: {}, dikirim: T(Date.now()), diperbarui: T(Date.now()) });
    await unggahJawaban(seminar, hadir.uid, "k-1_bukti");
    const [kodeSeminar, kodeBimbel] = [kodeSertifikatUji(), kodeSertifikatUji()];
    await semaiSertifikat(kodeSeminar, hadir.uid, seminar);
    await semaiSertifikat(kodeBimbel, hadir.uid, bimbel);
    await tulis(`konsultasiSeminar/${hadir.uid}`, { programId: seminar, diperbarui: T(Date.now()) });
    await semaiProgram(bimbel, { jumlahPendaftar: 1 });
    await semaiPeserta(bimbel, hadir.uid);

    assert.deepEqual(await hadir.panggil("keluarProgram", { programId: seminar }), { keluar: true });
    assert.equal(await ada(`program/${seminar}/pendaftar/${hadir.uid}`), false);
    assert.equal((await koleksi(`program/${seminar}/jawaban`)).length, 0);
    assert.equal((await bucket.getFiles({ prefix: `jawaban/${seminar}/` }))[0].length, 0);
    for (const kol of ["sertifikat", "verifikasi", "berkasSertifikat"]) {
      assert.equal(await ada(`${kol}/${kodeSeminar}`), false, `${kol} seminar`);
      assert.equal(await ada(`${kol}/${kodeBimbel}`), true, `${kol} bimbel`);
    }
    assert.equal(await ada(`konsultasiSeminar/${hadir.uid}`), false);
    assert.equal((await baca(`program/${seminar}`)).jumlahPendaftar, 1);
    assert.deepEqual(await jejakPeserta(bimbel, hadir.uid), JEJAK_ADA, "data bimbel, termasuk keanggotaan, utuh");
    assert.equal((await penghitung(bimbel)).peserta, 1);

    assert.deepEqual(await ditolak.panggil("keluarProgram", { programId: seminar }), { keluar: true });
    assert.equal(await ada(`program/${seminar}/pendaftar/${ditolak.uid}`), false);
    assert.equal((await baca(`program/${seminar}`)).jumlahPendaftar, 1, "yang ditolak tidak ikut dihitung");
  });

  test("tidak terdaftar, atau program tidak ada: berhasil tanpa mengubah atau membuat apa pun", async () => {
    const pid = idBaru("kl-kosong");
    const u = await alur.akun("kl-kosong");
    await semaiProgram(pid, { jumlahPendaftar: 7 });
    assert.deepEqual(await u.panggil("keluarProgram", { programId: pid }), { keluar: true });
    assert.equal((await penghitung(pid)).peserta, 7);

    const hilang = idBaru("kl-tidak-ada");
    assert.deepEqual(await u.panggil("keluarProgram", { programId: hilang }), { keluar: true });
    assert.equal(await ada(`program/${hilang}`), false, "tidak membuat dokumen program");
    assert.equal((await koleksi(`program/${hilang}/pendaftar`)).length, 0);
  });

  test("pendaftar yatim (dokumen program sudah hilang) tetap bisa keluar", async () => {
    const pid = idBaru("kl-yatim");
    const u = await alur.akun("kl-yatim");
    await tulis(`program/${pid}/pendaftar/${u.uid}`, dokPendaftar(pid, u.uid));
    await unggahFoto(pid, u.uid);
    assert.deepEqual(await u.panggil("keluarProgram", { programId: pid }), { keluar: true });
    assert.equal(await ada(`program/${pid}/pendaftar/${u.uid}`), false);
    assert.equal(await adaFoto(pid, u.uid), false);
    assert.equal(await ada(`program/${pid}`), false, "program tidak dibuat ulang oleh pengurangan penghitung");
  });

  test("masukan tidak sah ditolak invalid-argument", async () => {
    const u = await alur.akun("kl-masukan");
    for (const masukan of [{}, { programId: "" }, { programId: ".." }, { programId: "." }, { programId: "a/b" }, { programId: "__x__" }, { programId: 5 }, { programId: null }, { programId: "p1", lain: 1 }, { programId: "x".repeat(129) }]) {
      const g = await galatDari(u.panggil("keluarProgram", masukan));
      assert.equal(g?.code, "invalid-argument", JSON.stringify(masukan));
    }
  });

  test("tamu ditolak unauthenticated, akun belum verifikasi ditolak failed-precondition", async () => {
    const pid = idBaru("kl-gerbang");
    await semaiProgram(pid, { jumlahPendaftar: 3 });
    const belum = await alur.akun("kl-belum", { terverifikasi: false });
    await tulis(`program/${pid}/pendaftar/${belum.uid}`, dokPendaftar(pid, belum.uid));
    assert.equal((await galatDari(tamu().panggil("keluarProgram", { programId: pid })))?.code, "unauthenticated");
    const g = await galatDari(belum.panggil("keluarProgram", { programId: pid }));
    assert.equal(g?.code, "failed-precondition");
    assert.match(g.message, /Verifikasi email/);
    assert.equal(await ada(`program/${pid}/pendaftar/${belum.uid}`), true, "tidak ada yang dihapus");
    assert.equal((await penghitung(pid)).peserta, 3);
  });

  test("balapan: keluar serentak berkali-kali memberi keadaan akhir yang sama dan penghitung berkurang tepat sekali", async () => {
    const pid = idBaru("kl-balap");
    const u = await alur.akun("kl-balap");
    await semaiProgram(pid, { jumlahPendaftar: 5 });
    await semaiPeserta(pid, u.uid);
    await semaiPeserta(pid, "uid-kontrol-3");
    const berhasil = await jalankanBalapan(Array.from({ length: 6 }, () => u.panggil("keluarProgram", { programId: pid })));
    assert.ok(berhasil >= 1, "paling tidak satu panggilan berhasil");
    await u.panggil("keluarProgram", { programId: pid }); // menuntaskan bila ada yang aborted
    assert.deepEqual(await jejakPeserta(pid, u.uid), JEJAK_TIADA);
    assert.equal((await penghitung(pid)).peserta, 4, "tepat satu pengurangan");
    assert.deepEqual(await jejakPeserta(pid, "uid-kontrol-3"), JEJAK_ADA);
  });

  test("penerima hadiah keluar: jumlah penerima dan total poin kampanyenya berkurang tepat sekali, juga saat panggilannya serentak (A-225)", async () => {
    const pid = idBaru("kl-hadiah");
    const u = await alur.akun("kl-hadiah");
    await semaiProgram(pid, { jumlahPendaftar: 5 });
    await semaiPeserta(pid, u.uid);
    await semaiKampanye(pid, { "kam-a": { [u.uid]: 50, "uid-lain": 30 }, "kam-b": { [u.uid]: 7 }, "kam-c": { "uid-lain": 4 } });
    // Hadiah yang kampanyenya sudah hilang tidak membuat gagal.
    await tulis(`program/${pid}/hadiah/kam-hilang_${u.uid}`, { ...DASAR.hadiah, uid: u.uid, kampanyeId: "kam-hilang", poin: 9 });
    const sebelum = await baca(`program/${pid}/kampanye/kam-c`);

    await jalankanBalapan(Array.from({ length: 4 }, () => u.panggil("keluarProgram", { programId: pid })));
    for (let i = 0; i < 2; i++) await u.panggil("keluarProgram", { programId: pid });

    assert.deepEqual(await angkaKampanye(pid, "kam-a"), [1, 30]);
    assert.deepEqual(await angkaKampanye(pid, "kam-b"), [0, 0]);
    assert.deepEqual(await baca(`program/${pid}/kampanye/kam-c`), sebelum, "kampanye tanpa orang itu tidak ditulis");
    assert.equal(await ada(`program/${pid}/kampanye/kam-hilang`), false);
    assert.deepEqual((await koleksi(`program/${pid}/hadiah`)).map((h) => h.id).sort(), ["kam-a_uid-lain", "kam-c_uid-lain"]);
  });

  test("penghitung kampanye yang sudah terlalu kecil tidak menjadi negatif (A-225)", async () => {
    const pid = idBaru("kl-hadiah-kecil");
    const uid = "uid-hadiah-kecil";
    await semaiProgram(pid);
    await semaiKampanye(pid, { "kam-a": { [uid]: 50 } });
    await gabung(`program/${pid}/kampanye/kam-a`, { jumlahPenerima: 0, totalPoin: 20 });
    // Seperti `batalDaftarProgram`: penghitung program diatur sendiri, penghitung kampanye tetap ikut berkurang.
    const r = await K.hapusDataUid(dbA, uid, { programId: pid, hanya: ["hadiah"], penghitung: false });
    assert.deepEqual(r.entri, { hadiah: 1 });
    assert.deepEqual(await angkaKampanye(pid, "kam-a"), [0, 0]);
  });

  test("balapan: peserta keluar dan admin menghapus orang yang sama serentak", async () => {
    const pid = idBaru("kl-balap-admin");
    const u = await alur.akun("kl-balap-admin");
    await semaiProgram(pid, { jumlahPendaftar: 5 });
    await semaiPeserta(pid, u.uid);
    await jalankanBalapan([
      u.panggil("keluarProgram", { programId: pid }),
      admin.panggil("kelolaPendaftar", { aksi: "hapus", programId: pid, uid: u.uid }),
      u.panggil("keluarProgram", { programId: pid }),
      admin.panggil("kelolaPendaftar", { aksi: "hapus", programId: pid, uid: u.uid }),
    ]);
    await admin.panggil("kelolaPendaftar", { aksi: "hapus", programId: pid, uid: u.uid });
    assert.deepEqual(await jejakPeserta(pid, u.uid), JEJAK_TIADA);
    assert.equal((await penghitung(pid)).peserta, 4, "tepat satu pengurangan");
  });
});

// ---------------------------------------------------------------------------------------------
// kelolaPendaftar.hapus (admin)
// ---------------------------------------------------------------------------------------------

describe("kelolaPendaftar.hapus", () => {
  test("admin melepas peserta diterima: kaskade lengkap, keluaran sesuai kontrak, idempoten", async () => {
    const pid = idBaru("hp-peserta");
    const u = await alur.akun("hp-peserta");
    await semaiProgram(pid, { jumlahPendaftar: 3 });
    await semaiPeserta(pid, u.uid);
    await semaiPeserta(pid, "uid-kontrol-4");

    const hasil = await admin.panggil("kelolaPendaftar", { aksi: "hapus", programId: pid, uid: u.uid });
    assert.deepEqual(hasil, { dihapus: true });
    periksaKeluaran("kelolaPendaftar", hasil, "hapus");
    assert.deepEqual(await jejakPeserta(pid, u.uid), JEJAK_TIADA);
    assert.deepEqual(await penghitung(pid), { peserta: 2, tentor: 10, fasilitator: 10 });
    assert.ok(await salinanAda(u.uid), "A-148: data profil tetap setelah admin menghapus pendaftar");
    assert.deepEqual(await jejakPeserta(pid, "uid-kontrol-4"), JEJAK_ADA, "orang lain utuh");

    assert.deepEqual(await admin.panggil("kelolaPendaftar", { aksi: "hapus", programId: pid, uid: u.uid }), { dihapus: true });
    assert.deepEqual(await penghitung(pid), { peserta: 2, tentor: 10, fasilitator: 10 }, "ulang tidak mengurangi lagi");
  });

  test("admin melepas staf: keluar dari slot, penghitung perannya berkurang", async () => {
    const pid = idBaru("hp-staf");
    const [f, t] = [await alur.akun("hp-fasil"), await alur.akun("hp-tentor")];
    await semaiProgram(pid, { jumlahTentor: 2, jumlahFasilitator: 2 });
    await semaiStaf(pid, f.uid, "fasilitator");
    await semaiStaf(pid, t.uid, "tentor");
    await semaiSlot(pid, "A_pu", { tentor: [t.uid], fasilitator: [f.uid] });
    await semaiSlot(pid, "B_pu", { tentor: [t.uid], fasilitator: [] });

    await admin.panggil("kelolaPendaftar", { aksi: "hapus", programId: pid, uid: f.uid });
    assert.deepEqual((await baca(`program/${pid}/slot/A_pu`)).fasilitatorUid, []);
    assert.deepEqual((await baca(`program/${pid}/slot/A_pu`)).tentorUid, [t.uid], "tentor tidak ikut keluar");
    assert.deepEqual(await penghitung(pid), { peserta: 10, tentor: 2, fasilitator: 1 });

    await admin.panggil("kelolaPendaftar", { aksi: "hapus", programId: pid, uid: t.uid });
    assert.deepEqual((await baca(`program/${pid}/slot/A_pu`)).tentorUid, []);
    assert.deepEqual((await baca(`program/${pid}/slot/B_pu`)).tentorUid, []);
    assert.deepEqual(await penghitung(pid), { peserta: 10, tentor: 1, fasilitator: 1 });
  });

  test("pendaftar ditolak bisa dihapus (orangnya bebas lagi) tanpa mengurangi penghitung", async () => {
    const pid = idBaru("hp-ditolak");
    const u = await alur.akun("hp-ditolak");
    await semaiProgram(pid, { jumlahPendaftar: 6 });
    await tulis(`program/${pid}/pendaftar/${u.uid}`, dokPendaftar(pid, u.uid, { status: "ditolak" }));
    assert.deepEqual(await admin.panggil("kelolaPendaftar", { aksi: "hapus", programId: pid, uid: u.uid }), { dihapus: true });
    assert.equal(await ada(`program/${pid}/pendaftar/${u.uid}`), false);
    assert.equal((await penghitung(pid)).peserta, 6);
  });

  test("orang atau program yang tidak ada: tetap berhasil dan tidak membuat apa pun", async () => {
    const pid = idBaru("hp-kosong");
    await semaiProgram(pid, { jumlahPendaftar: 2 });
    assert.deepEqual(await admin.panggil("kelolaPendaftar", { aksi: "hapus", programId: pid, uid: "uid-tidak-ada" }), { dihapus: true });
    assert.deepEqual(await admin.panggil("kelolaPendaftar", { aksi: "hapus", programId: idBaru("hp-hilang"), uid: "uid-tidak-ada" }), { dihapus: true });
    assert.equal((await penghitung(pid)).peserta, 2);
  });

  test("non-admin ditolak permission-denied, akun belum verifikasi ditolak, tamu ditolak; data tidak berubah", async () => {
    const pid = idBaru("hp-gerbang");
    const [biasa, belum, korban] = [await alur.akun("hp-biasa"), await alur.akun("hp-belum", { terverifikasi: false }), await alur.akun("hp-korban")];
    await semaiProgram(pid, { jumlahPendaftar: 2 });
    await semaiPeserta(pid, korban.uid);
    const masukan = { aksi: "hapus", programId: pid, uid: korban.uid };
    const g1 = await galatDari(biasa.panggil("kelolaPendaftar", masukan));
    assert.equal(g1?.code, "permission-denied");
    assert.match(g1.message, /Hanya admin/);
    assert.equal((await galatDari(korban.panggil("kelolaPendaftar", masukan)))?.code, "permission-denied", "pemilik data pun bukan admin");
    assert.equal((await galatDari(belum.panggil("kelolaPendaftar", masukan)))?.code, "failed-precondition");
    assert.equal((await galatDari(tamu().panggil("kelolaPendaftar", masukan)))?.code, "unauthenticated");
    assert.deepEqual(await jejakPeserta(pid, korban.uid), JEJAK_ADA);
    assert.equal((await penghitung(pid)).peserta, 2);
  });

  test("masukan tidak sah ditolak invalid-argument", async () => {
    const pid = idBaru("hp-masukan");
    for (const masukan of [
      { aksi: "hapus" },
      { aksi: "hapus", programId: pid },
      { aksi: "hapus", uid: "u1" },
      { aksi: "hapus", programId: "", uid: "u1" },
      { aksi: "hapus", programId: pid, uid: "" },
      { aksi: "hapus", programId: pid, uid: ".." },
      { aksi: "hapus", programId: pid, uid: "a/b" },
      { aksi: "hapus", programId: "..", uid: "u1" },
      { aksi: "hapus", programId: pid, uid: "__x__" },
      { aksi: "hapus", programId: pid, uid: 5 },
      { aksi: "hapus", programId: pid, uid: "u1", sekarang: 1 },
    ]) {
      const g = await galatDari(admin.panggil("kelolaPendaftar", masukan));
      assert.equal(g?.code, "invalid-argument", JSON.stringify(masukan));
    }
  });
});

// ---------------------------------------------------------------------------------------------
// hapusPendaftarProgram (admin)
// ---------------------------------------------------------------------------------------------

describe("hapusPendaftarProgram", () => {
  test("non-admin, akun belum verifikasi, dan tamu ditolak; masukan tidak sah dan program tidak ada ditolak", async () => {
    const pid = idBaru("hpp-gerbang");
    await semaiProgram(pid, { berakhir: berakhirLalu() });
    const [biasa, belum] = [await alur.akun("hpp-biasa"), await alur.akun("hpp-belum", { terverifikasi: false })];
    const g1 = await galatDari(biasa.panggil("hapusPendaftarProgram", { programId: pid }));
    assert.equal(g1?.code, "permission-denied");
    assert.match(g1.message, /Hanya admin/);
    assert.equal((await galatDari(belum.panggil("hapusPendaftarProgram", { programId: pid })))?.code, "failed-precondition");
    assert.equal((await galatDari(tamu().panggil("hapusPendaftarProgram", { programId: pid })))?.code, "unauthenticated");
    assert.equal((await baca(`program/${pid}`)).dataDihapus, undefined, "tidak ada yang berubah");

    for (const masukan of [{}, { programId: "" }, { programId: ".." }, { programId: "a/b" }, { programId: 5 }, { programId: pid, sekarang: 1 }]) {
      assert.equal((await galatDari(admin.panggil("hapusPendaftarProgram", masukan)))?.code, "invalid-argument", JSON.stringify(masukan));
    }
    const g2 = await galatDari(admin.panggil("hapusPendaftarProgram", { programId: idBaru("hpp-tidak-ada") }));
    assert.equal(g2?.code, "not-found");
    assert.equal(g2.message, "Program tidak ditemukan.");
  });

  test("bimbel sebelum berakhir ditolak; berakhir kosong memberi galat jelas; program dihapus ditolak; status selesai boleh", async () => {
    const u = "uid-hpp-1";
    const sebelum = idBaru("hpp-sebelum");
    await semaiProgram(sebelum, { berakhir: berakhirNanti(), jumlahPendaftar: 1 });
    await tulis(`program/${sebelum}/pendaftar/${u}`, dokPendaftar(sebelum, u));
    const g1 = await galatDari(admin.panggil("hapusPendaftarProgram", { programId: sebelum }));
    assert.equal(g1?.code, "failed-precondition");
    assert.equal(g1.message, "Data pendaftar bisa dihapus setelah program berakhir.");
    assert.equal(await ada(`program/${sebelum}/pendaftar/${u}`), true);
    assert.equal((await baca(`program/${sebelum}`)).dataDihapus, undefined);

    const kosong = idBaru("hpp-kosong");
    await semaiProgram(kosong, { berakhir: null });
    const g2 = await galatDari(admin.panggil("hapusPendaftarProgram", { programId: kosong }));
    assert.equal(g2?.code, "failed-precondition", "galat jelas, bukan internal");
    assert.equal(g2.message, "Tanggal berakhir program belum diisi.");
    const tanpaKolom = idBaru("hpp-tanpa-kolom");
    await tulis(`program/${tanpaKolom}`, (({ berakhir, ...sisa }) => sisa)(dataProgram()));
    assert.equal((await galatDari(admin.panggil("hapusPendaftarProgram", { programId: tanpaKolom })))?.code, "failed-precondition");

    const dihapus = idBaru("hpp-dihapus");
    await semaiProgram(dihapus, { berakhir: berakhirLalu(), status: "dihapus" });
    const g3 = await galatDari(admin.panggil("hapusPendaftarProgram", { programId: dihapus }));
    assert.equal(g3?.code, "failed-precondition");
    assert.equal(g3.message, "Program sedang dihapus.");

    const selesai = idBaru("hpp-selesai");
    await semaiProgram(selesai, { berakhir: berakhirNanti(), status: "selesai", jumlahPendaftar: 1 });
    await tulis(`program/${selesai}/pendaftar/${u}`, dokPendaftar(selesai, u));
    const hasil = await admin.panggil("hapusPendaftarProgram", { programId: selesai });
    assert.deepEqual(hasil, { dihapus: 1 }, "status selesai berarti berakhir");
    periksaKeluaran("hapusPendaftarProgram", hasil);
  });

  test("bimbel setelah berakhir: SEMUA data peserta dan nama tim pengajar hilang (retensi butir b); materi, pertemuan, bank soal, dan data profil tetap; penghitung nol", async () => {
    const pid = idBaru("hpp-bimbel");
    const lainProgram = idBaru("hpp-lain");
    const [p1, p2, tentor, fasil, ditolak, di_lain] = await Promise.all(
      ["hpp-p1", "hpp-p2", "hpp-tentor", "hpp-fasil", "hpp-ditolak", "hpp-dilain"].map((n) => alur.akun(n)),
    );
    await semaiProgram(pid, { berakhir: berakhirLalu(), jumlahPendaftar: 4, jumlahTentor: 2, jumlahFasilitator: 2 });
    await semaiProgram(lainProgram, { berakhir: berakhirNanti(), jumlahPendaftar: 1 });
    await semaiPeserta(pid, p1.uid);
    await semaiPeserta(pid, p2.uid);
    await semaiStaf(pid, tentor.uid, "tentor");
    await semaiStaf(pid, fasil.uid, "fasilitator");
    await semaiSlot(pid, "A_pu", { tentor: [tentor.uid], fasilitator: [fasil.uid] });
    await semaiSlot(pid, "B_pu", { tentor: [tentor.uid], fasilitator: [] });
    await semaiSlot(pid, "B_pk", { tentor: [], fasilitator: [] });
    // Yang BUKAN data peserta dan harus tetap: materi dan tautan Meet tim pengajar, jejak pelaku di pertemuan, butir bank soal.
    await tulis(`program/${pid}/materi/A_pu_1_1`, { ...DASAR.materi, penulisUid: tentor.uid });
    await tulis(`program/${pid}/meet/A_pu_1`, { ...DASAR.meet, diperbaruiOleh: tentor.uid });
    await gabung(`program/${pid}/pertemuan/A_pu_1`, { diperbaruiOleh: tentor.uid });
    await soalBank("hpp-soal-tentor", { status: "diajukan", penulisUid: tentor.uid, programId: pid });
    await tulis(`program/${pid}/pendaftar/${ditolak.uid}`, dokPendaftar(pid, ditolak.uid, { status: "ditolak" }));
    await gabung(`pengguna/${ditolak.uid}`, SALINAN_PROFIL);
    // Orang yang masih terdaftar di program lain yang masih ada.
    await semaiPeserta(pid, di_lain.uid);
    await tulis(`program/${lainProgram}/pendaftar/${di_lain.uid}`, dokPendaftar(lainProgram, di_lain.uid));
    await tulis(`keanggotaan/${di_lain.uid}`, dokKeanggotaan(lainProgram, di_lain.uid)); // keanggotaan menunjuk program lain
    // Pengguna yang sudah hilang (tanpa dokumen `pengguna`), foto yatim tanpa pendaftar, dan sisa proses terputus.
    await tulis(`program/${pid}/pendaftar/uid-tanpa-profil`, dokPendaftar(pid, "uid-tanpa-profil"));
    await unggahFoto(pid, "uid-foto-yatim");
    await tulis(`program/${pid}/catatanInternal/uid-catatan-yatim`, { ...DASAR.catatan, uid: "uid-catatan-yatim" });
    await tulis("keanggotaan/uid-anggota-yatim", dokKeanggotaan(pid, "uid-anggota-yatim"));
    await unggahFoto(lainProgram, "uid-foto-lain");
    // Data kegiatan tanpa dokumen pendaftar, catatan, atau keanggotaan (mis. orang yang membatalkan setelah diterima otomatis,
    // atau penghapusan yang terputus): tidak ada pintu masuk lain, dan setelah `dataDihapus` terisi `retensi` melewatinya.
    await tulis(`program/${pid}/skor/uid-sisa-skor`, { ...DASAR.skor, uid: "uid-sisa-skor" });
    await tulis(`program/${pid}/absen/A_pu_1_uid-sisa-absen`, { ...DASAR.absen, uid: "uid-sisa-absen", programId: pid, pertemuanId: "A_pu_1" });
    await tulis(`program/${pid}/abstrak/A_pu_1_uid-sisa-abstrak`, { ...DASAR.abstrak, uid: "uid-sisa-abstrak" });
    await tulis(`program/${pid}/koreksi/k-uid-sisa-koreksi`, { ...DASAR.koreksi, uid: "uid-sisa-koreksi", olehUid: "uid-pengurus-1" });
    await tulis(`program/${pid}/pertemuan/A_pu_2/coba/uid-sisa-coba`, { ...DASAR.coba, uid: "uid-sisa-coba" });
    const jumlahPendaftar = (await koleksi(`program/${pid}/pendaftar`)).length;
    const slotSebelum = await koleksi(`program/${pid}/slot`);
    const materiSebelum = await baca(`program/${pid}/materi/A_pu_1_1`);
    const meetSebelum = await baca(`program/${pid}/meet/A_pu_1`);
    const pertemuanSebelum = await koleksi(`program/${pid}/pertemuan`);
    const soalSebelum = await baca("bank_soal/hpp-soal-tentor");

    const hasil = await admin.panggil("hapusPendaftarProgram", { programId: pid });
    assert.deepEqual(hasil, { dihapus: jumlahPendaftar });
    periksaKeluaran("hapusPendaftarProgram", hasil);

    assert.equal((await koleksi(`program/${pid}/pendaftar`)).length, 0, "semua pendaftar terhapus");
    assert.equal((await koleksi(`program/${pid}/catatanInternal`)).length, 0, "termasuk catatan internal yatim");
    for (const uid of [p1.uid, p2.uid, tentor.uid, fasil.uid, ditolak.uid, di_lain.uid, "uid-tanpa-profil", "uid-foto-yatim", "uid-anggota-yatim"]) {
      assert.equal(await adaFoto(pid, uid), false, `foto ${uid}`);
      assert.notEqual((await baca(`keanggotaan/${uid}`))?.programId, pid, `keanggotaan ${uid} tidak lagi menunjuk program ini`);
    }
    assert.equal((await baca(`keanggotaan/${di_lain.uid}`)).programId, lainProgram, "keanggotaan program lain tetap");
    assert.equal(await adaFoto(lainProgram, "uid-foto-lain"), true, "foto program lain tetap");

    // SEMUA data peserta ikut hilang (bukan hanya PII pendaftar): `dataDihapus` yang terisi membuat `retensi` (butir b) melewati
    // program ini, jadi absen, skor, abstrak, koreksi, dan coba yang tertinggal di sini tidak akan pernah dibersihkan.
    for (const uid of [p1.uid, p2.uid, di_lain.uid]) assert.deepEqual(await jejakPeserta(pid, uid), JEJAK_TIADA, `semua data ${uid}`);
    assert.equal((await koleksi(`program/${pid}/skor`)).length, 0, "tidak ada skor tersisa");
    assert.equal((await koleksi(`program/${pid}/absen`)).length, 0, "tidak ada absen tersisa");
    assert.equal((await koleksi(`program/${pid}/abstrak`)).length, 0, "tidak ada abstrak tersisa");
    assert.equal((await koleksi(`program/${pid}/koreksi`)).length, 0, "tidak ada koreksi tersisa");
    for (const id of PERTEMUAN) assert.equal((await koleksi(`program/${pid}/pertemuan/${id}/coba`)).length, 0, `tidak ada coba di ${id}`);
    for (const jalur of [
      `program/${pid}/skor/uid-sisa-skor`,
      `program/${pid}/absen/A_pu_1_uid-sisa-absen`,
      `program/${pid}/abstrak/A_pu_1_uid-sisa-abstrak`,
      `program/${pid}/koreksi/k-uid-sisa-koreksi`,
      `program/${pid}/pertemuan/A_pu_2/coba/uid-sisa-coba`,
    ]) {
      assert.equal(await ada(jalur), false, `sisa kegiatan tanpa pendaftar, catatan, atau keanggotaan ikut dihapus: ${jalur}`);
    }

    // Nama tim pengajar ikut dihapus dari semua slot (A-219): `retensi` tidak akan memproses program ini lagi. Dokumen slotnya tetap.
    const slotSesudah = await koleksi(`program/${pid}/slot`);
    const KOSONG = { tentor: [], tentorUid: [], fasilitator: [], fasilitatorUid: [] };
    const tanpaJam = ({ diperbarui: _jam, ...sisa }) => sisa;
    assert.deepEqual(slotSesudah.map(tanpaJam), slotSebelum.map((s) => ({ ...tanpaJam(s), ...KOSONG })), "semua slot kosong, kolom lain tetap");
    for (const { id, ...s } of slotSesudah) assert.deepEqual(S.periksaBentukDokumen("slot", s, id), [], id);
    assert.deepEqual(slotSesudah.find((s) => s.id === "B_pk"), slotSebelum.find((s) => s.id === "B_pk"), "slot yang sudah kosong tidak ditulis");

    // Yang BUKAN data peserta tetap persis: materi, Meet, dokumen pertemuan, dan bank soal.
    assert.deepEqual(await baca(`program/${pid}/materi/A_pu_1_1`), materiSebelum, "materi tidak disentuh (penulisUid tetap)");
    assert.equal((await baca(`program/${pid}/materi/A_pu_1_1`)).penulisUid, tentor.uid);
    assert.deepEqual(await baca(`program/${pid}/meet/A_pu_1`), meetSebelum, "tautan Meet tidak disentuh (kolom pelaku tetap)");
    assert.deepEqual(await koleksi(`program/${pid}/pertemuan`), pertemuanSebelum, "dokumen pertemuan tidak berubah");
    assert.deepEqual(await baca("bank_soal/hpp-soal-tentor"), soalSebelum, "bank soal tidak disentuh");

    // Data pendaftaran di profil milik akun (A-148): tetap untuk semua orang, terdaftar di program lain atau tidak.
    for (const u of [p1, p2, tentor, fasil, ditolak, di_lain]) assert.ok(await salinanAda(u.uid), `data profil ${u.nama} tetap`);
    assert.equal((await baca(`pengguna/${p1.uid}`)).nama, "Adik Pejuang");

    const program = await baca(`program/${pid}`);
    assert.deepEqual([program.jumlahPendaftar, program.jumlahTentor, program.jumlahFasilitator], [0, 0, 0], "tiga penghitung diatur ulang");
    assert.ok(program.dataDihapus, "dataDihapus terisi");
    assert.equal((await baca(`program/${lainProgram}`)).jumlahPendaftar, 1, "program lain tidak tersentuh");

    // Ulang: idempoten. Tidak ada yang berubah (juga tidak ada pengurangan penghitung, tidak ada penulisan ke dokumen yang
    // dipertahankan), nilai dataDihapus pertama dipertahankan, dan data peserta tetap hilang.
    const pertama = program.dataDihapus.toMillis();
    assert.deepEqual(await admin.panggil("hapusPendaftarProgram", { programId: pid }), { dihapus: 0 });
    const programUlang = await baca(`program/${pid}`);
    assert.equal(programUlang.dataDihapus.toMillis(), pertama);
    assert.deepEqual([programUlang.jumlahPendaftar, programUlang.jumlahTentor, programUlang.jumlahFasilitator], [0, 0, 0]);
    for (const uid of [p1.uid, p2.uid, di_lain.uid]) assert.deepEqual(await jejakPeserta(pid, uid), JEJAK_TIADA, `ulang: ${uid}`);
    assert.deepEqual(await koleksi(`program/${pid}/slot`), slotSesudah, "ulang: slot tidak ditulis lagi");
    assert.deepEqual(await baca(`program/${pid}/materi/A_pu_1_1`), materiSebelum, "ulang: materi tetap");
    assert.deepEqual(await koleksi(`program/${pid}/pertemuan`), pertemuanSebelum, "ulang: pertemuan tetap");
    assert.equal((await baca(`program/${lainProgram}`)).jumlahPendaftar, 1, "ulang: program lain tidak tersentuh");
  });

  test("kampanye poin disimpan sebagai catatan panitia: hadiahnya hilang, jumlah penerima dan total poinnya tetap (A-225)", async () => {
    const pid = idBaru("hpp-hadiah");
    const u = await alur.akun("hpp-hadiah");
    await semaiProgram(pid, { berakhir: berakhirLalu(), jumlahPendaftar: 1 });
    await semaiPeserta(pid, u.uid);
    await semaiKampanye(pid, { "kam-a": { [u.uid]: 50, "uid-hpp-lain": 30 } });
    const sebelum = await baca(`program/${pid}/kampanye/kam-a`);
    await admin.panggil("hapusPendaftarProgram", { programId: pid });
    assert.deepEqual(await koleksi(`program/${pid}/hadiah`), []);
    assert.deepEqual(await baca(`program/${pid}/kampanye/kam-a`), sebelum);
  });

  test("bimbel: kegiatan peserta yang masih ada di program lain tidak tersentuh; hanya program yang dihapus datanya", async () => {
    const [pid, lain] = [idBaru("hpp-sekat"), idBaru("hpp-sekat-lain")];
    const u = await alur.akun("hpp-sekat");
    await semaiProgram(pid, { berakhir: berakhirLalu(), jumlahPendaftar: 1 });
    await semaiProgram(lain, { berakhir: berakhirNanti(), jumlahPendaftar: 1 });
    await semaiPeserta(pid, u.uid);
    await tulis(`program/${lain}/pendaftar/${u.uid}`, dokPendaftar(lain, u.uid));
    await tulis(`program/${lain}/skor/${u.uid}`, { ...DASAR.skor, uid: u.uid });
    await tulis(`program/${lain}/absen/A_pu_1_${u.uid}`, { ...DASAR.absen, uid: u.uid, programId: lain, pertemuanId: "A_pu_1" });
    await tulis(`program/${lain}/pertemuan/A_pu_1/coba/${u.uid}`, { ...DASAR.coba, uid: u.uid });

    assert.deepEqual(await admin.panggil("hapusPendaftarProgram", { programId: pid }), { dihapus: 1 });
    assert.deepEqual(await jejakPeserta(pid, u.uid), { ...JEJAK_TIADA, keanggotaan: false });
    assert.equal(await ada(`program/${lain}/pendaftar/${u.uid}`), true, "pendaftaran di program lain utuh");
    assert.equal(await ada(`program/${lain}/skor/${u.uid}`), true, "skor di program lain utuh");
    assert.equal(await ada(`program/${lain}/absen/A_pu_1_${u.uid}`), true, "absen di program lain utuh");
    assert.equal(await ada(`program/${lain}/pertemuan/A_pu_1/coba/${u.uid}`), true, "coba di program lain utuh");
    assert.ok(await salinanAda(u.uid), "data profil tetap");
    assert.equal((await baca(`program/${lain}`)).jumlahPendaftar, 1);
  });

  test("seminar: semantik lama (setelah tutup); tutup kosong memberi galat jelas; foto dan keanggotaan tidak dipakai", async () => {
    const pid = idBaru("hpp-seminar");
    const u = await alur.akun("hpp-seminar");
    const buka = T(Date.now() - 3 * HARI);
    await tulis(`program/${pid}`, { jenis: "seminar", judul: "Seminar", status: "terbit", buka, tutup: T(Date.now() + HARI), seleksi: "otomatis", jumlahPendaftar: 1 });
    await tulis(`program/${pid}/pendaftar/${u.uid}`, { ...DASAR.pendaftarSeminar, uid: u.uid, programId: pid });
    await tulis(`konsultasiSeminar/${u.uid}`, { programId: pid, diperbarui: T(Date.now()) });
    await gabung(`pengguna/${u.uid}`, SALINAN_PROFIL);
    const g1 = await galatDari(admin.panggil("hapusPendaftarProgram", { programId: pid }));
    assert.equal(g1?.code, "failed-precondition");
    assert.equal(g1.message, "Data pendaftar bisa dihapus setelah pendaftaran ditutup.");

    const tanpaTutup = idBaru("hpp-seminar-kosong");
    await tulis(`program/${tanpaTutup}`, { jenis: "seminar", judul: "Seminar", status: "terbit", buka, seleksi: "otomatis", jumlahPendaftar: 0 });
    const g2 = await galatDari(admin.panggil("hapusPendaftarProgram", { programId: tanpaTutup }));
    assert.equal(g2?.code, "failed-precondition", "dulu crash");
    assert.equal(g2.message, "Tanggal tutup pendaftaran belum diisi.");

    await gabung(`program/${pid}`, { tutup: T(Date.now() - 1000) });
    assert.deepEqual(await admin.panggil("hapusPendaftarProgram", { programId: pid }), { dihapus: 1 });
    assert.equal(await ada(`program/${pid}/pendaftar/${u.uid}`), false);
    assert.equal(await ada(`konsultasiSeminar/${u.uid}`), false, "penunjuk Konsultasi Jurusan ke seminar ini ikut hilang (A-219)");
    const program = await baca(`program/${pid}`);
    assert.equal(program.jumlahPendaftar, 0);
    assert.ok(program.dataDihapus);
    assert.equal("jumlahTentor" in program, false, "seminar tidak mendapat penghitung bimbel");
    assert.ok(await salinanAda(u.uid), "A-148: data profil tetap setelah data pendaftar seminar dihapus");
  });

  test("balapan: dua admin menghapus serentak memberi keadaan akhir yang sama", async () => {
    const pid = idBaru("hpp-balap");
    const [u1, u2] = [await alur.akun("hpp-balap-1"), await alur.akun("hpp-balap-2")];
    await semaiProgram(pid, { berakhir: berakhirLalu(), jumlahPendaftar: 2 });
    await semaiPeserta(pid, u1.uid);
    await semaiPeserta(pid, u2.uid);
    const admin2 = await alur.akun("kas-admin-2", { admin: true });
    const berhasil = await jalankanBalapan([
      admin.panggil("hapusPendaftarProgram", { programId: pid }),
      admin2.panggil("hapusPendaftarProgram", { programId: pid }),
      admin.panggil("hapusPendaftarProgram", { programId: pid }),
    ]);
    assert.ok(berhasil >= 1);
    await admin.panggil("hapusPendaftarProgram", { programId: pid });
    assert.equal((await koleksi(`program/${pid}/pendaftar`)).length, 0);
    for (const u of [u1, u2]) {
      // Seluruh data peserta hilang, termasuk skor, absen, abstrak, koreksi, dan coba (dulu skor tetap sampai retensi).
      assert.deepEqual(await jejakPeserta(pid, u.uid), JEJAK_TIADA);
      assert.ok(await salinanAda(u.uid), "data profil tetap");
    }
    assert.equal((await baca(`program/${pid}`)).jumlahPendaftar, 0);
  });
});

// ---------------------------------------------------------------------------------------------
// hapusAkunSaya
// ---------------------------------------------------------------------------------------------

describe("hapusAkunSaya", () => {
  test("peserta berisi pendaftar, absen, skor, abstrak, koreksi, keanggotaan, foto, sesi: semua hilang, penghitung berkurang, akun Auth terhapus", async () => {
    const [bimbel, seminar] = [idBaru("ha-bimbel"), idBaru("ha-seminar")];
    const u = await alur.akun("ha-peserta");
    await semaiProgram(bimbel, { jumlahPendaftar: 3 });
    await semaiProgram(seminar, { jenis: "seminar", jumlahPendaftar: 5 });
    await semaiPeserta(bimbel, u.uid);
    await semaiPeserta(bimbel, "uid-kontrol-5");
    await tulis(`program/${seminar}/pendaftar/${u.uid}`, { ...DASAR.pendaftarSeminar, uid: u.uid, programId: seminar });
    await tulis(`sesi/to-1_${u.uid}`, { ujianId: "to-1", uid: u.uid, status: "berjalan" });
    await tulis(`sesi/to-1_${u.uid}/pengerjaan/pu`, { uid: u.uid, jawaban: {} });
    await tulis("sesi/to-1_uid-kontrol-5", { ujianId: "to-1", uid: "uid-kontrol-5", status: "berjalan" });
    assert.ok(await salinanAda(u.uid), "prasyarat: data pendaftaran di profil ada");

    const hasil = await u.panggil("hapusAkunSaya", {});
    assert.deepEqual(hasil, { dihapus: true });
    periksaKeluaran("hapusAkunSaya", hasil);

    assert.deepEqual(await jejakPeserta(bimbel, u.uid), JEJAK_TIADA);
    assert.equal(await ada(`program/${seminar}/pendaftar/${u.uid}`), false);
    assert.equal(await ada(`pengguna/${u.uid}`), false, "profil beserta data pendaftaran di profil terhapus utuh");
    assert.equal(await ada(`sesi/to-1_${u.uid}`), false);
    assert.equal(await ada(`sesi/to-1_${u.uid}/pengerjaan/pu`), false);
    assert.equal(await akunHilang(u.uid), true, "akun Auth terhapus");
    assert.equal((await baca(`program/${bimbel}`)).jumlahPendaftar, 2);
    assert.equal((await baca(`program/${seminar}`)).jumlahPendaftar, 4);
    assert.deepEqual(await jejakPeserta(bimbel, "uid-kontrol-5"), JEJAK_ADA, "orang lain utuh");
    assert.equal(await ada("sesi/to-1_uid-kontrol-5"), true);

    // Ulang dengan token yang sama: aman, tidak ada yang berkurang lagi.
    assert.deepEqual(await u.panggil("hapusAkunSaya", {}), { dihapus: true });
    assert.equal((await baca(`program/${bimbel}`)).jumlahPendaftar, 2);
    assert.equal((await baca(`program/${seminar}`)).jumlahPendaftar, 4);
  });

  test("tentor dengan slot, bank soal (draf dan disetujui), materi, dan jejak pelaku: dibersihkan di semua program", async () => {
    const [p1, p2] = [idBaru("ha-tentor-a"), idBaru("ha-tentor-b")];
    const t = await alur.akun("ha-tentor");
    await semaiProgram(p1, { jumlahTentor: 2 });
    await semaiProgram(p2, { jumlahTentor: 2 });
    await semaiStaf(p1, t.uid, "tentor");
    await tulis(`program/${p2}/pendaftar/${t.uid}`, dokPendaftar(p2, t.uid, { peran: "tentor" }));
    await semaiSlot(p1, "A_pu", { tentor: [t.uid, "uid-tentor-lain"] });
    await semaiSlot(p2, "A_pk", { tentor: ["uid-tentor-lain", t.uid] });
    await tulis(`program/${p1}/materi/A_pu_1_1`, { ...DASAR.materi, penulisUid: t.uid });
    await soalBank("ha-soal-draf", { status: "draf", penulisUid: t.uid, programId: p1 });
    await soalBank("ha-soal-tanpa-program", { status: "draf", penulisUid: t.uid, programId: null });
    await soalBank("ha-soal-setuju", { status: "disetujui", penulisUid: t.uid, programId: p2 });
    await soalBank("ha-soal-ajuan-lepas", { status: "diajukan", penulisUid: t.uid, programId: null });
    await soalBank("ha-soal-lain", { status: "disetujui", penulisUid: "uid-tentor-lain", programId: p1 });

    assert.deepEqual(await t.panggil("hapusAkunSaya", {}), { dihapus: true });

    assert.deepEqual((await baca(`program/${p1}/slot/A_pu`)).tentorUid, ["uid-tentor-lain"]);
    assert.deepEqual((await baca(`program/${p2}/slot/A_pk`)).tentorUid, ["uid-tentor-lain"]);
    assert.deepEqual((await baca(`program/${p2}/slot/A_pk`)).tentor.map((x) => x.uid), ["uid-tentor-lain"]);
    assert.equal(await ada("bank_soal/ha-soal-draf"), false);
    assert.equal(await ada("bank_soal/ha-soal-tanpa-program"), false, "draf tanpa program ikut dihapus pada hapus akun");
    for (const id of ["ha-soal-setuju", "ha-soal-ajuan-lepas"]) {
      const s = await baca(`bank_soal/${id}`);
      assert.deepEqual([s.penulisUid, s.penulisNama, s.catatanAdmin], [null, "", ""], id);
      assert.equal(s.teks, DASAR.soal.teks);
    }
    assert.equal((await baca("bank_soal/ha-soal-lain")).penulisUid, "uid-tentor-lain");
    assert.equal((await baca(`program/${p1}/materi/A_pu_1_1`)).penulisUid, null);
    assert.equal((await baca(`program/${p1}/materi/A_pu_1_1`)).judul, DASAR.materi.judul);
    assert.equal((await baca(`program/${p1}`)).jumlahTentor, 1);
    assert.equal((await baca(`program/${p2}`)).jumlahTentor, 1);
    assert.equal(await akunHilang(t.uid), true);
    assert.equal(await adaFoto(p1, t.uid), false);

    assert.deepEqual(await t.panggil("hapusAkunSaya", {}), { dihapus: true }, "ulang aman");
    assert.equal((await baca(`program/${p1}`)).jumlahTentor, 1);
  });

  test("program yang sudah hilang tidak membuat gagal; sisa pendaftar dan foto yatim ikut terhapus", async () => {
    const [hilang, ada1] = [idBaru("ha-hilang"), idBaru("ha-ada")];
    const u = await alur.akun("ha-yatim");
    await semaiProgram(ada1, { jumlahPendaftar: 2 });
    await tulis(`program/${ada1}/pendaftar/${u.uid}`, dokPendaftar(ada1, u.uid));
    await tulis(`program/${hilang}/pendaftar/${u.uid}`, dokPendaftar(hilang, u.uid)); // dokumen program tidak ada
    await tulis(`program/${hilang}/skor/${u.uid}`, { ...DASAR.skor, uid: u.uid });
    await tulis(`keanggotaan/${u.uid}`, dokKeanggotaan(hilang, u.uid));
    await unggahFoto(hilang, u.uid);
    await unggahFoto(idBaru("ha-foto-yatim"), u.uid); // tanpa program dan tanpa pendaftar: hanya tersapu pada sapuan akhir

    assert.deepEqual(await u.panggil("hapusAkunSaya", {}), { dihapus: true });
    assert.equal(await ada(`program/${hilang}/pendaftar/${u.uid}`), false);
    assert.equal(await ada(`program/${hilang}/skor/${u.uid}`), false);
    assert.equal(await ada(`program/${hilang}`), false, "dokumen program yang hilang tidak dibuat");
    assert.equal(await ada(`keanggotaan/${u.uid}`), false);
    assert.equal((await pindaiStorage(u.uid)).length, 0, "tidak ada berkas bernama uid ini di Storage");
    assert.equal((await baca(`program/${ada1}`)).jumlahPendaftar, 1);
    assert.equal(await akunHilang(u.uid), true);
  });

  test("hanya yang masuk boleh; akun belum verifikasi boleh menghapus dirinya; admin ditolak dan tidak ada yang berubah", async () => {
    const g = await galatDari(tamu().panggil("hapusAkunSaya", {}));
    assert.equal(g?.code, "unauthenticated");
    assert.equal(g.message, "Silakan masuk terlebih dahulu.");

    const pid = idBaru("ha-belum");
    await semaiProgram(pid, { jumlahPendaftar: 2 });
    const belum = await alur.akun("ha-belum", { terverifikasi: false });
    await tulis(`program/${pid}/pendaftar/${belum.uid}`, dokPendaftar(pid, belum.uid, { status: "menunggu" }));
    assert.deepEqual(await belum.panggil("hapusAkunSaya", {}), { dihapus: true });
    assert.equal(await ada(`program/${pid}/pendaftar/${belum.uid}`), false);
    assert.equal((await baca(`program/${pid}`)).jumlahPendaftar, 1);
    assert.equal(await akunHilang(belum.uid), true);

    const gAdmin = await galatDari(admin.panggil("hapusAkunSaya", {}));
    assert.equal(gAdmin?.code, "failed-precondition");
    assert.match(gAdmin.message, /Akun admin tidak bisa dihapus/);
    assert.equal(await akunHilang(admin.uid), false);
    assert.equal(await ada(`pengguna/${admin.uid}`), true);
  });

  test("balapan: dua panggilan serentak memberi keadaan akhir yang sama dan penghitung berkurang tepat sekali", async () => {
    const [p1, p2] = [idBaru("ha-balap-a"), idBaru("ha-balap-b")];
    const u = await alur.akun("ha-balap");
    await semaiProgram(p1, { jumlahPendaftar: 4 });
    await semaiProgram(p2, { jumlahTentor: 4 });
    await semaiPeserta(p1, u.uid);
    await tulis(`program/${p2}/pendaftar/${u.uid}`, dokPendaftar(p2, u.uid, { peran: "tentor" }));
    await semaiSlot(p2, "A_pu", { tentor: [u.uid, "uid-tentor-lain"] });
    const berhasil = await jalankanBalapan([u.panggil("hapusAkunSaya", {}), u.panggil("hapusAkunSaya", {}), u.panggil("hapusAkunSaya", {})]);
    assert.ok(berhasil >= 1);
    await u.panggil("hapusAkunSaya", {});
    assert.deepEqual(await jejakPeserta(p1, u.uid), JEJAK_TIADA);
    assert.equal((await baca(`program/${p1}`)).jumlahPendaftar, 3, "tepat satu pengurangan di p1");
    assert.equal((await baca(`program/${p2}`)).jumlahTentor, 3, "tepat satu pengurangan di p2");
    assert.deepEqual((await baca(`program/${p2}/slot/A_pu`)).tentorUid, ["uid-tentor-lain"]);
    assert.equal(await ada(`pengguna/${u.uid}`), false);
    assert.equal(await akunHilang(u.uid), true);
  });
});

// ---------------------------------------------------------------------------------------------
// Gambar soal bank di Storage (bank/{uid}/): hanya hapus akun yang menghapusnya
// ---------------------------------------------------------------------------------------------

describe("gambar soal bank (Storage bank/{uid}/)", () => {
  const NAMA = {
    // Tidak dirujuk butir yang dipertahankan: dihapus saat hapus akun.
    draf: "01-draf.png",
    revisi: "02-revisi.png",
    yatim: "03-yatim-tanpa-butir.png",
    // Dirujuk butir disetujui lewat URL unduhan terenkode (teks, pilihan, pernyataan, pembahasan, bacaan): dipertahankan.
    teks: "11-teks.png",
    opsi: "12-opsi.png",
    pernyataan: "13-pernyataan.png",
    pembahasan: "14-pembahasan.png",
    stimulus: "15-stimulus.png",
    // Dirujuk butir diajukan, dan lewat jalur polos.
    ajuan: "21-ajuan.png",
    polos: "22-polos.png",
    // Dirujuk draf DAN butir disetujui: tetap, karena butir disetujui masih membutuhkannya.
    bersama: "31-bersama.png",
  };
  const DIPERTAHANKAN = [NAMA.teks, NAMA.opsi, NAMA.pernyataan, NAMA.pembahasan, NAMA.stimulus, NAMA.ajuan, NAMA.polos, NAMA.bersama].sort();

  /** Tentor dengan semua berkas di atas, empat butir, dan folder orang lain (uid lain dan uid berawalan sama). */
  async function semaiTentorBergambar(awalan) {
    const pid = idBaru(`${awalan}-prog`);
    const t = await alur.akun(`${awalan}-tentor`);
    const lain = `uid-${awalan}-lain`;
    const mirip = `${t.uid}0`; // uid lain yang berawalan sama dengan uid tentor
    await semaiProgram(pid, { jumlahTentor: 2 });
    await semaiStaf(pid, t.uid, "tentor");
    for (const nama of Object.values(NAMA)) await unggahBank(t.uid, nama);
    await unggahBank(lain, "milik-lain.png");
    await unggahBank(mirip, "uid-mirip.png");
    const meta = (status) => ({ status, penulisUid: t.uid, programId: pid });
    await soalBankIsi(`${awalan}-draf`, meta("draf"), {
      teks: `Soal draf ![](${urlBank(t.uid, NAMA.draf)}) dan ![](${urlBank(t.uid, NAMA.bersama)})`,
    });
    await soalBankIsi(`${awalan}-revisi`, meta("perlu_revisi"), { teks: `Soal revisi ![](${urlBank(t.uid, NAMA.revisi)})` });
    await soalBankIsi(`${awalan}-setuju`, meta("disetujui"), {
      teks: `Perhatikan ![grafik](${urlBank(t.uid, NAMA.teks)}) dan ![](${urlBank(t.uid, NAMA.bersama)}).`,
      opsi: [
        { id: "A", teks: `![](${urlBank(t.uid, NAMA.opsi)})` },
        { id: "B", teks: "4" },
      ],
      pernyataan: [{ id: "p1", teks: `![](${urlBank(t.uid, NAMA.pernyataan)})` }],
      pembahasan: `Lihat ![](${urlBank(t.uid, NAMA.pembahasan)}).`,
      stimulus: { judul: "Bacaan", teks: `![](${urlBank(t.uid, NAMA.stimulus)})` },
    });
    await soalBankIsi(`${awalan}-ajuan`, meta("diajukan"), {
      teks: `Soal ajuan ![](${urlBank(t.uid, NAMA.ajuan)}) dan ![](bank/${t.uid}/${NAMA.polos})`,
    });
    return { pid, t, lain, mirip };
  }

  test("hapusAkunSaya: berkas yang tidak dirujuk butir yang dipertahankan dihapus; yang dirujuk tetap; folder lain tidak tersentuh", async () => {
    const { pid, t, lain, mirip } = await semaiTentorBergambar("gb-akun");
    assert.equal((await daftarBank(t.uid)).length, Object.keys(NAMA).length, "prasyarat: semua berkas ada");

    assert.deepEqual(await t.panggil("hapusAkunSaya", {}), { dihapus: true });

    assert.deepEqual(await daftarBank(t.uid), DIPERTAHANKAN, "hanya berkas yang dirujuk butir diajukan atau disetujui yang tersisa");
    assert.deepEqual(await daftarBank(lain), ["milik-lain.png"], "folder uid lain tidak tersentuh");
    assert.deepEqual(await daftarBank(mirip), ["uid-mirip.png"], "folder uid berawalan sama tidak tersentuh");

    // Butirnya sendiri: draf dan perlu revisi dihapus, sisanya dianonimkan dengan teks (dan rujukan gambar) utuh.
    assert.equal(await ada("bank_soal/gb-akun-draf"), false);
    assert.equal(await ada("bank_soal/gb-akun-revisi"), false);
    for (const id of ["gb-akun-setuju", "gb-akun-ajuan"]) {
      const butir = await baca(`bank_soal/${id}`);
      assert.deepEqual([butir.penulisUid, butir.penulisNama, butir.catatanAdmin], [null, "", ""], id);
      assert.ok(butir.teks.includes("bank%2F") || butir.teks.includes("bank/"), `${id}: rujukan gambar di teks tetap`);
    }
    assert.equal(await akunHilang(t.uid), true);
    assert.equal(await adaFoto(pid, t.uid), false);

    // Ulang dengan token yang sama dan lewat pelaksana langsung: butir sudah dianonimkan, tetapi rujukannya tetap terbaca
    // dari teks, jadi gambar yang masih dipakai tidak ikut terhapus oleh panggilan kedua.
    assert.deepEqual(await t.panggil("hapusAkunSaya", {}), { dihapus: true });
    assert.deepEqual(await daftarBank(t.uid), DIPERTAHANKAN, "panggilan ulang tidak menghapus gambar yang masih dirujuk");
    const ulang = await K.hapusDataUid(dbA, t.uid, { programId: null, hanya: ["bank", "bank_soal"], bucket });
    assert.equal(ulang.entri.bank, 0);
    assert.deepEqual(await daftarBank(t.uid), DIPERTAHANKAN);
  });

  test("pelaksana langsung: ringkasan memuat jumlah berkas yang dihapus; butir yang SUDAH dianonimkan tetap menahan berkasnya", async () => {
    const uid = "uid-gb-langsung";
    const butir = (id, status, teks) => soalBankIsi(id, { status, penulisUid: null, programId: null }, { teks, penulisNama: "", catatanAdmin: "" });
    for (const nama of ["dipakai.png", "dipakai-juga.webp", "bebas-1.png", "bebas-2.png", "aneh.png"]) await unggahBank(uid, nama);
    // Keadaan setelah panggilan yang terputus: butir sudah dianonimkan (penulisUid null), teksnya masih merujuk berkas.
    await butir("gb-langsung-1", "disetujui", `![](${urlBank(uid, "dipakai.png")})`);
    await butir("gb-langsung-2", "diajukan", `![](bank/${uid}/dipakai-juga.webp)`);
    await soalBankIsi("gb-langsung-3", { status: "statusTidakDikenal", penulisUid: uid, programId: null }, { teks: `![](${urlBank(uid, "aneh.png")})` });
    // Butir anonim yang merujuk folder uid LAIN tidak menahan apa pun di folder ini.
    await butir("gb-langsung-lain", "disetujui", `![](${urlBank("uid-gb-lain", "bebas-1.png")})`);

    const r = await K.hapusDataUid(dbA, uid, { programId: null, hanya: ["bank", "bank_soal"], bucket });
    assert.equal(r.entri.bank, 2, "dua berkas bebas dihapus");
    assert.deepEqual(await daftarBank(uid), ["aneh.png", "dipakai-juga.webp", "dipakai.png"]);
    assert.equal(r.entri.bank_soal, 1, "butir berstatus tidak dikenal dianonimkan, bukan dihapus");

    const ulang = await K.hapusDataUid(dbA, uid, { programId: null, hanya: ["bank", "bank_soal"], bucket });
    assert.equal(ulang.entri.bank, 0);
    assert.deepEqual(await daftarBank(uid), ["aneh.png", "dipakai-juga.webp", "dipakai.png"]);
  });

  test("gambar yang diunggah bekas admin ke soal orang lain tetap ada; yang hanya dirujuk draf atau revisinya sendiri dihapus", async () => {
    const uid = "uid-gb-bekas-admin";
    const butir = (id, status, penulisUid, nama) => soalBankIsi(id, { status, penulisUid, programId: null }, { teks: `![](${urlBank(uid, nama)})` });
    for (const nama of ["di-soal-orang.png", "di-draf-orang.png", "di-soal-sendiri.png", "di-draf-sendiri.png", "di-revisi-sendiri.png"]) {
      await unggahBank(uid, nama);
    }
    await butir("gb-admin-orang", "disetujui", "uid-gb-orang", "di-soal-orang.png");
    await butir("gb-admin-orang-draf", "draf", "uid-gb-orang", "di-draf-orang.png");
    await butir("gb-admin-sendiri", "disetujui", uid, "di-soal-sendiri.png");
    await butir("gb-admin-sendiri-draf", "draf", uid, "di-draf-sendiri.png");
    await butir("gb-admin-sendiri-revisi", "perlu_revisi", uid, "di-revisi-sendiri.png");

    const r = await K.hapusDataUid(dbA, uid, { programId: null, hanya: ["bank", "bank_soal"], bucket });
    assert.equal(r.entri.bank, 2);
    assert.deepEqual(await daftarBank(uid), ["di-draf-orang.png", "di-soal-orang.png", "di-soal-sendiri.png"]);
  });

  test("tanpa butir sama sekali: semua gambar dihapus; tanpa gambar: tidak ada yang terjadi", async () => {
    const [ada1, ada0] = ["uid-gb-tanpa-butir", "uid-gb-tanpa-gambar"];
    for (const nama of ["a.png", "b.png", "c.png"]) await unggahBank(ada1, nama);
    assert.equal((await K.hapusDataUid(dbA, ada1, { programId: null, hanya: ["bank", "bank_soal"], bucket })).entri.bank, 3);
    assert.deepEqual(await daftarBank(ada1), []);
    assert.equal((await K.hapusDataUid(dbA, ada0, { programId: null, hanya: ["bank", "bank_soal"], bucket })).entri.bank, 0);
  });

  test("keluarProgram dan kelolaPendaftar.hapus (per program) tidak menyentuh gambar bank milik akun", async () => {
    const { pid, t } = await semaiTentorBergambar("gb-keluar");
    const sebelum = await daftarBank(t.uid);
    assert.equal(sebelum.length, Object.keys(NAMA).length);

    assert.deepEqual(await t.panggil("keluarProgram", { programId: pid }), { keluar: true });
    assert.deepEqual(await daftarBank(t.uid), sebelum, "keluar dari program tidak menghapus gambar milik akun");
    assert.equal(await ada(`program/${pid}/pendaftar/${t.uid}`), false, "prasyarat: kaskade program berjalan");

    const r = await K.hapusDataUid(dbA, t.uid, { programId: pid, bucket });
    assert.equal(r.entri.bank, 0);
    await semaiStaf(pid, t.uid, "tentor");
    assert.deepEqual(await admin.panggil("kelolaPendaftar", { aksi: "hapus", programId: pid, uid: t.uid }), { dihapus: true });
    assert.deepEqual(await daftarBank(t.uid), sebelum, "admin melepas dari program: gambar milik akun tetap");
    // Butir bank program itu tetap diproses per program (draf dihapus), tetapi berkasnya baru hilang saat hapus akun.
    assert.equal(await ada("bank_soal/gb-keluar-draf"), false);
    assert.equal((await baca("bank_soal/gb-keluar-setuju")).penulisUid, null);
  });

  test("pindai Storage setelah hapus akun: hanya berkas yang dirujuk butir yang dipertahankan memuat uid itu", async () => {
    const { t } = await semaiTentorBergambar("gb-pindai");
    await t.panggil("hapusAkunSaya", {});
    // Folder uid lain yang berawalan sama (`{uid}0`) ikut cocok dengan pencarian teks; bukan milik tentor ini.
    const hasil = (await pindaiStorage(t.uid)).filter((h) => !h.jalur.startsWith(`bank/${t.uid}0/`));
    assert.deepEqual(hasil.map((h) => h.jalur).sort(), DIPERTAHANKAN.map((n) => `bank/${t.uid}/${n}`).sort());
    assert.deepEqual(hasil.filter((h) => h.jalur.startsWith("foto/")), [], "foto formal tidak tersisa");
  });
});

// ---------------------------------------------------------------------------------------------
// redteam: tidak ada jejak setelah hapus
// ---------------------------------------------------------------------------------------------

/**
 * Penyemai SETIAP entri `KOLEKSI_DATA_PER_UID` untuk satu uid. `ps` = id program: `utama` (peserta), `staf`, `pelaku`
 * (program yang hanya memuat jejak pelaku, tanpa pendaftar), dan `hilang` (dokumen program tidak ada; null = tidak dipakai).
 * `ada()` benar bila ada SATU SAJA jejak entri itu.
 */
function penyemaiRegistri(uid, lain, ps) {
  const sama = (x, y) => x === y;
  return {
    pendaftar: {
      semai: async () => {
        await tulis(`program/${ps.utama}/pendaftar/${uid}`, dokPendaftar(ps.utama, uid));
        if (!sama(ps.staf, ps.utama)) await tulis(`program/${ps.staf}/pendaftar/${uid}`, dokPendaftar(ps.staf, uid, { peran: "tentor" }));
        if (ps.hilang) await tulis(`program/${ps.hilang}/pendaftar/${uid}`, dokPendaftar(ps.hilang, uid));
      },
      ada: async () => (await ada(`program/${ps.utama}/pendaftar/${uid}`)) || (await ada(`program/${ps.staf}/pendaftar/${uid}`)) || (ps.hilang ? ada(`program/${ps.hilang}/pendaftar/${uid}`) : false),
    },
    catatanInternal: {
      semai: async () => {
        await tulis(`program/${ps.utama}/catatanInternal/${uid}`, { ...DASAR.catatan, uid });
        await tulis(`program/${ps.pelaku}/catatanInternal/${uid}`, { ...DASAR.catatan, uid });
      },
      ada: async () => (await ada(`program/${ps.utama}/catatanInternal/${uid}`)) || (await ada(`program/${ps.pelaku}/catatanInternal/${uid}`)),
    },
    keanggotaan: {
      semai: () => tulis(`keanggotaan/${uid}`, dokKeanggotaan(ps.utama, uid)),
      ada: () => ada(`keanggotaan/${uid}`),
    },
    skor: {
      semai: () => tulis(`program/${ps.utama}/skor/${uid}`, { ...DASAR.skor, uid }),
      ada: () => ada(`program/${ps.utama}/skor/${uid}`),
    },
    absen: {
      semai: async () => {
        for (const id of PERTEMUAN) await tulis(`program/${ps.utama}/absen/${id}_${uid}`, { ...DASAR.absen, uid, programId: ps.utama, pertemuanId: id, bonusOlehUid: lain });
      },
      ada: async () => (await koleksi(`program/${ps.utama}/absen`)).some((d) => d.uid === uid),
    },
    abstrak: {
      semai: () => tulis(`program/${ps.utama}/abstrak/A_pu_1_${uid}`, { ...DASAR.abstrak, uid, ditinjauOlehUid: lain }),
      ada: () => ada(`program/${ps.utama}/abstrak/A_pu_1_${uid}`),
    },
    koreksi: {
      semai: () => tulis(`program/${ps.utama}/koreksi/k-${uid}`, { ...DASAR.koreksi, uid, olehUid: lain }),
      ada: () => ada(`program/${ps.utama}/koreksi/k-${uid}`),
    },
    coba: {
      semai: async () => {
        await tulis(`program/${ps.utama}/pertemuan/A_pu_1/coba/${uid}`, { ...DASAR.coba, uid });
        await tulis(`program/${ps.pelaku}/pertemuan/A_pu_1/coba/${uid}`, { ...DASAR.coba, uid }); // program tanpa pendaftar uid ini
      },
      ada: async () => (await ada(`program/${ps.utama}/pertemuan/A_pu_1/coba/${uid}`)) || (await ada(`program/${ps.pelaku}/pertemuan/A_pu_1/coba/${uid}`)),
    },
    slot: {
      semai: () => semaiSlot(ps.staf, "A_pu", { tentor: [uid, lain], fasilitator: [uid] }),
      ada: async () => {
        const s = await baca(`program/${ps.staf}/slot/A_pu`);
        return [s.tentorUid, s.fasilitatorUid].some((l) => l.includes(uid)) || [s.tentor, s.fasilitator].some((l) => l.some((x) => x.uid === uid));
      },
    },
    "materi.penulisUid": {
      semai: () => tulis(`program/${ps.staf}/materi/A_pu_1_1`, { ...DASAR.materi, penulisUid: uid }),
      ada: async () => (await baca(`program/${ps.staf}/materi/A_pu_1_1`)).penulisUid === uid,
    },
    "pertemuan.diperbaruiOleh": {
      semai: async () => {
        await gabung(`program/${ps.pelaku}/pertemuan/A_pu_1`, { diperbaruiOleh: uid });
        await tulis(`program/${ps.staf}/pertemuan/B_pu_1`, { ...DASAR.pertemuan, diperbaruiOleh: uid });
      },
      ada: async () => (await baca(`program/${ps.pelaku}/pertemuan/A_pu_1`)).diperbaruiOleh === uid || (await baca(`program/${ps.staf}/pertemuan/B_pu_1`)).diperbaruiOleh === uid,
    },
    "meet.diperbaruiOleh": {
      semai: () => tulis(`program/${ps.pelaku}/meet/A_pu_1`, { ...DASAR.meet, diperbaruiOleh: uid }),
      ada: async () => (await baca(`program/${ps.pelaku}/meet/A_pu_1`)).diperbaruiOleh === uid,
    },
    "koreksi.olehUid": {
      semai: () => tulis(`program/${ps.pelaku}/koreksi/k-oleh-pengurus`, { ...DASAR.koreksi, uid: lain, olehUid: uid }),
      ada: async () => (await baca(`program/${ps.pelaku}/koreksi/k-oleh-pengurus`)).olehUid === uid,
    },
    hadiah: {
      semai: () => tulis(`program/${ps.utama}/hadiah/kam-rt_${uid}`, { ...DASAR.hadiah, uid, kampanyeId: "kam-rt", olehUid: lain }),
      ada: async () => (await koleksi(`program/${ps.utama}/hadiah`)).some((d) => d.uid === uid),
    },
    "hadiah.olehUid": {
      semai: () => tulis(`program/${ps.pelaku}/hadiah/kam-rt_${lain}`, { ...DASAR.hadiah, uid: lain, kampanyeId: "kam-rt", olehUid: uid }),
      ada: async () => (await baca(`program/${ps.pelaku}/hadiah/kam-rt_${lain}`)).olehUid === uid,
    },
    jawaban: {
      semai: () =>
        tulis(`program/${ps.utama}/jawaban/k-rt_${uid}`, {
          uid,
          kabarId: "k-rt",
          isian: { status: { pilihan: ["ya"] }, bukti: { berkas: { path: `jawaban/${ps.utama}/${uid}/k-rt_bukti`, nama: "bukti.pdf", tipe: "application/pdf", ukuran: 9 } } },
          dikirim: T(Date.now() - HARI),
          diperbarui: T(Date.now() - HARI),
        }),
      ada: async () => (await koleksi(`program/${ps.utama}/jawaban`)).some((d) => d.uid === uid),
    },
    jawabanBerkas: {
      // Berkas jawaban (A-130): yang dirujuk jawaban dan yang yatim (transaksi jawab yang gagal) di program yang sama.
      semai: async () => {
        await unggahJawaban(ps.utama, uid, "k-rt_bukti");
        await unggahJawaban(ps.utama, uid, "k-yatim_bukti");
      },
      ada: async () => (await bucket.getFiles({ prefix: `jawaban/${ps.utama}/${uid}/` }))[0].length > 0,
    },
    bacaanKabar: {
      // Milik akun, tanpa programId: hanya hapus akun yang menghapusnya (keluar program dan hapus pendaftar tidak).
      semai: () => tulis(`bacaanKabar/${uid}`, { terakhirDilihat: T(Date.now() - HARI), dikonfirmasi: [`${ps.utama}/k-rt`, "_/umum-1"], diperbarui: T(Date.now() - HARI) }),
      ada: () => ada(`bacaanKabar/${uid}`),
    },
    konsultasiSeminar: {
      // Penunjuk seminar Konsultasi Jurusan (A-179): dokumen akun berisi programId, jadi ikut terhapus saat orang itu keluar atau
      // dihapus dari seminar yang ditunjuknya (seperti keanggotaan), dan selalu saat akun dihapus.
      semai: () => tulis(`konsultasiSeminar/${uid}`, { programId: ps.utama, diperbarui: T(Date.now() - HARI) }),
      ada: () => ada(`konsultasiSeminar/${uid}`),
    },
    "kampanye.dibuatOlehUid": {
      semai: () => tulis(`program/${ps.pelaku}/kampanye/kam-rt-buat`, { ...DASAR.kampanye, dibuatOlehUid: uid, diperbaruiOlehUid: lain }),
      ada: async () => (await baca(`program/${ps.pelaku}/kampanye/kam-rt-buat`)).dibuatOlehUid === uid,
    },
    "kampanye.diperbaruiOlehUid": {
      semai: () => tulis(`program/${ps.pelaku}/kampanye/kam-rt-ubah`, { ...DASAR.kampanye, dibuatOlehUid: lain, diperbaruiOlehUid: uid }),
      ada: async () => (await baca(`program/${ps.pelaku}/kampanye/kam-rt-ubah`)).diperbaruiOlehUid === uid,
    },
    bank: {
      // Gambar soal milik akun: tidak dirujuk butir mana pun, jadi hilang saat hapus akun (tetapi tidak saat keluar dari satu program).
      semai: async () => {
        await unggahBank(uid, "rt-gambar-draf.png");
        await unggahBank(uid, "rt-gambar-lepas.png");
      },
      ada: async () => (await daftarBank(uid)).length > 0,
    },
    bank_soal: {
      semai: async () => {
        // Id butir tidak memuat uid: butir yang dianonimkan tetap ada dan tidak boleh membocorkan uid lewat id-nya.
        await soalBank(`rt-draf-${ps.utama}`, { status: "draf", penulisUid: uid, programId: ps.staf });
        await soalBank(`rt-revisi-${ps.utama}`, { status: "perlu_revisi", penulisUid: uid, programId: ps.lepas ? null : ps.staf });
        await soalBank(`rt-ajuan-${ps.utama}`, { status: "diajukan", penulisUid: uid, programId: ps.lepas ? null : ps.staf });
        await soalBank(`rt-setuju-${ps.utama}`, { status: "disetujui", penulisUid: uid, programId: ps.staf });
      },
      ada: async () => (await koleksi("bank_soal")).some((d) => d.penulisUid === uid),
    },
    foto: {
      semai: async () => {
        await unggahFoto(ps.utama, uid);
        await unggahFoto(ps.staf, uid);
        if (ps.hilang) await unggahFoto(ps.hilang, uid);
        // Tanpa program dan tanpa pendaftar: hanya tersapu oleh sapuan akhir hapus akun.
        if (ps.lepas) await unggahFoto("rt-program-tanpa-dokumen", uid);
      },
      ada: async () => (await bucket.getFiles({ prefix: "foto/" }))[0].some((b) => b.name.includes(`/${uid}/`)),
    },
    fotoAkun: {
      // Foto formal akun (A-144): milik akun, tanpa programId. Hanya hapus akun yang menghapusnya.
      semai: () =>
        bucket.file(`fotoAkun/${uid}/formal`).save(Buffer.from("foto-akun-contoh"), { contentType: "image/jpeg", resumable: false, metadata: { metadata: { pemilik: uid } } }),
      ada: async () => (await bucket.file(`fotoAkun/${uid}/formal`).exists())[0],
    },
    sertifikat: {
      // Sertifikat (A-154) di program peserta dan program staf, masing-masing dengan verifikasi publik dan tautan berkasnya.
      // Keluar dari satu program menghapus sertifikat program itu saja; hapus akun menghapus semuanya.
      semai: async () => {
        const kode = [];
        for (const pid of [...new Set([ps.utama, ps.staf])]) {
          const k = kodeSertifikatUji();
          kode.push(k);
          await semaiSertifikat(k, uid, pid);
        }
        kodeSertifikatPer.set(uid, kode);
      },
      ada: async () => {
        for (const k of kodeSertifikatPer.get(uid) ?? []) {
          if ((await ada(`sertifikat/${k}`)) || (await ada(`verifikasi/${k}`)) || (await ada(`berkasSertifikat/${k}`))) return true;
        }
        return (await koleksi("sertifikat")).some((d) => d.uid === uid);
      },
    },
  };
}

/** Kode sertifikat uji yang unik dan sah (Crockford base32, 12 karakter). */
let urutSertifikat = 0;
const kodeSertifikatUji = () => `RT${String(++urutSertifikat).padStart(10, "0")}`;
/** Kode sertifikat yang disemai per uid (untuk memeriksa verifikasi dan berkas yang tanpa uid). */
const kodeSertifikatPer = new Map();

/** Sertifikat aktif beserta verifikasi dan tautan berkas (A-149), disemai langsung. */
async function semaiSertifikat(kode, uid, pid) {
  const t = T(Date.now() - HARI);
  const s = {
    uid,
    programId: pid,
    judulProgram: "Program uji",
    peran: "peserta",
    kelas: "A",
    nama: "Siti Aminah",
    nomor: `${kode.slice(-3)}/KK`,
    peranLabel: "Peserta",
    keterangan: "",
    periode: "",
    terbit: "2027-05-03",
    status: "aktif",
    alasanCabut: null,
    dicabutPada: null,
    adaBerkas: true,
    syaratTerpenuhi: null,
    dibuat: t,
    diperbarui: t,
  };
  await tulis(`sertifikat/${kode}`, s);
  await tulis(`verifikasi/${kode}`, { nomor: s.nomor, nama: s.nama, peranLabel: s.peranLabel, judulProgram: s.judulProgram, periode: "", keterangan: "", terbit: s.terbit, status: "aktif", dicabutPada: null });
  await tulis(`berkasSertifikat/${kode}`, { url: "https://contoh.id/sertifikat.pdf", diperbarui: t });
}

/** Jejak pelaku di dokumen milik orang lain (daftar putih): kolom, bukan data uid itu sendiri. */
async function semaiJejakPelaku(uid, lain, ps) {
  await tulis(`program/${ps.utama}/absen/A_pu_2_${lain}`, { ...DASAR.absen, uid: lain, programId: ps.utama, pertemuanId: "A_pu_2", bonusOlehUid: uid, manualOlehUid: uid });
  await tulis(`program/${ps.utama}/abstrak/A_pu_1_${lain}`, { ...DASAR.abstrak, uid: lain, ditinjauOlehUid: uid });
  await tulis(`program/${ps.utama}/pendaftar/${lain}`, { ...dokPendaftar(ps.utama, lain), diputuskanOleh: uid });
  await gabung(`program/${ps.pelaku}`, { dibuatOleh: uid, diperbaruiOleh: uid });
}

async function semaiProgramRedteam(ps) {
  const unik = [...new Set([ps.utama, ps.staf, ps.pelaku])];
  for (const pid of unik) await semaiProgram(pid, { jumlahPendaftar: 5, jumlahTentor: 5, jumlahFasilitator: 5 });
}

describe("redteam: tidak ada jejak setelah hapus", () => {
  test("redteam: tidak ada jejak setelah hapus akun (satu uid menyentuh SETIAP entri registri)", async () => {
    const u = await alur.akun("rt-akun");
    const lain = "uid-rt-lain";
    const ps = { utama: idBaru("rt-utama"), staf: idBaru("rt-staf"), pelaku: idBaru("rt-pelaku"), hilang: idBaru("rt-hilang"), lepas: true };
    await semaiProgramRedteam(ps);
    const penyemai = penyemaiRegistri(u.uid, lain, ps);

    // Setiap entri registri punya penyemai, dan sebaliknya (entri baru tanpa penyemai membuat tes ini gagal).
    assert.deepEqual(Object.keys(penyemai).sort(), S.KOLEKSI_DATA_PER_UID.map((e) => e.nama).sort(), "penyemai mencakup seluruh registri");

    for (const p of Object.values(penyemai)) await p.semai();
    // Profil bukan entri registri (A-148), tetapi hapus akun menghapus dokumennya utuh, termasuk data pendaftaran di profil.
    await gabung(`pengguna/${u.uid}`, SALINAN_PROFIL);
    assert.ok(await salinanAda(u.uid), "prasyarat: data profil ada");
    await semaiJejakPelaku(u.uid, lain, ps);
    await tulis(`sesi/rt-to_${u.uid}`, { ujianId: "rt-to", uid: u.uid, status: "berjalan" });
    await tulis(`sesi/rt-to_${u.uid}/pengerjaan/pu`, { uid: u.uid, jawaban: {} });
    for (const [nama, p] of Object.entries(penyemai)) assert.equal(await p.ada(), true, `prasyarat: jejak ${nama} ada`);

    const sebelum = [...(await pindaiFirestore(u.uid)), ...(await pindaiStorage(u.uid))];
    assert.ok(sebelum.length >= 25, `pemindai menemukan jejak sebelum dihapus (${sebelum.length})`);
    assert.ok(sebelum.some((h) => h.jalur.startsWith("foto/")), "pemindai menjangkau Storage");

    const hasil = await u.panggil("hapusAkunSaya", {});
    assert.deepEqual(hasil, { dihapus: true });

    for (const [nama, p] of Object.entries(penyemai)) assert.equal(await p.ada(), false, `jejak ${nama} masih ada setelah hapus akun`);
    assert.equal(await ada(`pengguna/${u.uid}`), false, "profil beserta data pendaftaran di profil terhapus");

    // Penanda akun terhapus (A-219) hanya memuat waktu penghapusan dan disapu `retensi` setelah 1 hari. Selain itu tidak ada jejak.
    const penanda = `akunDihapus/${u.uid}`;
    assert.deepEqual(Object.keys(await baca(penanda)), ["pada"]);
    const sisa = [...(await pindaiFirestore(u.uid)), ...(await pindaiStorage(u.uid))].filter((h) => h.jalur !== penanda);
    const liar = sisa.filter((h) => !diizinkan(h));
    assert.deepEqual(liar, [], `uid masih tersisa di luar daftar putih: ${JSON.stringify(liar)}`);
    // Daftar putih tidak kosong semu: keenam jejak pelaku memang masih ada (dokumen milik orang lain tidak dihapus).
    assert.deepEqual(
      sisa.map((h) => DAFTAR_PUTIH.find((w) => w.pola.test(h.jalur) && w.kolom === h.kolom).nama).sort(),
      DAFTAR_PUTIH.map((w) => w.nama).sort(),
      "tepat enam jejak pelaku tersisa",
    );
    // Dokumen milik orang lain tidak ikut terhapus.
    assert.equal((await baca(`program/${ps.utama}/pendaftar/${lain}`)).diputuskanOleh, u.uid);
    assert.equal((await baca(`program/${ps.utama}/absen/A_pu_2_${lain}`)).uid, lain);
    assert.equal((await baca(`program/${ps.pelaku}/koreksi/k-oleh-pengurus`)).uid, lain, "dokumen koreksi tetap, hanya pelakunya dikosongkan");
    assert.equal((await baca(`program/${ps.staf}/slot/A_pu`)).tentorUid.includes(lain), true);
    assert.equal(await akunHilang(u.uid), true);
    // Penghitung: peserta di `utama`, tentor di `staf`.
    assert.equal((await baca(`program/${ps.utama}`)).jumlahPendaftar, 4);
    assert.equal((await baca(`program/${ps.staf}`)).jumlahTentor, 4);
  });

  test("redteam: tidak ada jejak setelah keluar dari program (satu program memuat SETIAP entri registri)", async () => {
    const u = await alur.akun("rt-keluar");
    const lain = "uid-rt-lain-2";
    const q = idBaru("rt-satu");
    const ps = { utama: q, staf: q, pelaku: q, hilang: null, lepas: false };
    await semaiProgramRedteam(ps);
    const penyemai = penyemaiRegistri(u.uid, lain, ps);
    for (const p of Object.values(penyemai)) await p.semai();
    await gabung(`pengguna/${u.uid}`, SALINAN_PROFIL);
    await semaiJejakPelaku(u.uid, lain, ps);
    for (const [nama, p] of Object.entries(penyemai)) assert.equal(await p.ada(), true, `prasyarat: jejak ${nama} ada`);

    assert.deepEqual(await u.panggil("keluarProgram", { programId: q }), { keluar: true });

    // Akun tetap ada, jadi dokumen `pengguna/{uid}` (profil, termasuk data pendaftaran di profil; A-148) tetap utuh. Gambar soal
    // bank, foto formal akun, dan status baca kabar milik AKUN (bukan program) tidak disentuh keluar program; hanya hapus akun
    // yang menghapusnya.
    const tambahan = [
      { pola: new RegExp(`^pengguna/${u.uid}$`), kolom: "(id)" },
      { pola: new RegExp(`^bank/${u.uid}/`), kolom: "(nama berkas)" },
      { pola: new RegExp(`^fotoAkun/${u.uid}/formal$`), kolom: "(nama berkas)" },
      { pola: new RegExp(`^bacaanKabar/${u.uid}$`), kolom: "(id)" },
    ];
    const sisa = [...(await pindaiFirestore(u.uid)), ...(await pindaiStorage(u.uid))];
    const liar = sisa.filter((h) => !diizinkan(h, tambahan));
    assert.deepEqual(liar, [], `uid masih tersisa setelah keluar program: ${JSON.stringify(liar)}`);
    assert.ok(await salinanAda(u.uid), "A-148: data pendaftaran di profil tetap setelah keluar program");
    for (const nama of Object.keys(penyemai)) {
      if (nama === "bank" || nama === "bacaanKabar" || nama === "fotoAkun") continue;
      assert.equal(await penyemai[nama].ada(), false, `jejak ${nama} masih ada setelah keluar program`);
    }
    assert.equal(await penyemai.bacaanKabar.ada(), true, "status baca kabar milik akun tetap setelah keluar program");
    assert.equal(await penyemai.fotoAkun.ada(), true, "foto formal akun tetap setelah keluar program");
    assert.deepEqual(await daftarBank(u.uid), ["rt-gambar-draf.png", "rt-gambar-lepas.png"], "gambar bank milik akun tetap setelah keluar program");
    assert.equal((await baca(`program/${q}`)).jumlahPendaftar, 4);
  });

  test("redteam: tidak ada jejak setelah admin menghapus pendaftar (hapus)", async () => {
    const u = await alur.akun("rt-hapus");
    const lain = "uid-rt-lain-3";
    const q = idBaru("rt-hapus");
    const ps = { utama: q, staf: q, pelaku: q, hilang: null, lepas: false };
    await semaiProgramRedteam(ps);
    const penyemai = penyemaiRegistri(u.uid, lain, ps);
    for (const p of Object.values(penyemai)) await p.semai();
    await gabung(`pengguna/${u.uid}`, SALINAN_PROFIL);
    await semaiJejakPelaku(u.uid, lain, ps);

    assert.deepEqual(await admin.panggil("kelolaPendaftar", { aksi: "hapus", programId: q, uid: u.uid }), { dihapus: true });

    // Profil (termasuk data pendaftaran di profil; A-148), gambar soal bank, foto formal akun, dan status baca kabar milik akun
    // tidak termasuk data program: tetap setelah admin melepas orang itu dari program.
    const tambahan = [
      { pola: new RegExp(`^pengguna/${u.uid}$`), kolom: "(id)" },
      { pola: new RegExp(`^bank/${u.uid}/`), kolom: "(nama berkas)" },
      { pola: new RegExp(`^fotoAkun/${u.uid}/formal$`), kolom: "(nama berkas)" },
      { pola: new RegExp(`^bacaanKabar/${u.uid}$`), kolom: "(id)" },
    ];
    const sisa = [...(await pindaiFirestore(u.uid)), ...(await pindaiStorage(u.uid))];
    const liar = sisa.filter((h) => !diizinkan(h, tambahan));
    assert.deepEqual(liar, [], `uid masih tersisa setelah hapus: ${JSON.stringify(liar)}`);
    assert.ok(await salinanAda(u.uid), "A-148: data pendaftaran di profil tetap");
    assert.deepEqual(await daftarBank(u.uid), ["rt-gambar-draf.png", "rt-gambar-lepas.png"], "gambar bank milik akun tetap setelah hapus dari program");
    assert.equal(await penyemai.jawaban.ada(), false, "jawaban formulir ikut terhapus");
    assert.equal(await penyemai.jawabanBerkas.ada(), false, "berkas jawaban ikut terhapus");
    assert.equal(await penyemai.bacaanKabar.ada(), true, "status baca kabar milik akun tetap");
    assert.equal(await penyemai.konsultasiSeminar.ada(), false, "penunjuk seminar Konsultasi Jurusan ke program ini ikut terhapus");
    assert.equal(await penyemai.fotoAkun.ada(), true, "foto formal akun tetap");
  });
});

// ---------------------------------------------------------------------------------------------
// hapusDataUid dipanggil langsung (pelaksana yang juga dipakai retensi dan hapusProgram)
// ---------------------------------------------------------------------------------------------

describe("hapusDataUid: pelaksana dipanggil langsung", () => {
  const SEMUA_NOL = Object.fromEntries(S.KOLEKSI_DATA_PER_UID.map((e) => [e.nama, 0]));

  test("ringkasan memuat setiap entri registri dengan jumlah yang dihapus, dan program yang diproses; ulang memberi nol", async () => {
    const pid = idBaru("hd-ringkasan");
    const uid = "uid-hd-1";
    await semaiProgram(pid, { jumlahPendaftar: 3 });
    await semaiPeserta(pid, uid);
    await tulis(`program/${pid}/meet/A_pu_1`, { ...DASAR.meet, diperbaruiOleh: uid });

    const r = await K.hapusDataUid(dbA, uid, { programId: pid, bucket });
    assert.equal(r.uid, uid);
    assert.equal(r.programId, pid);
    assert.deepEqual(r.program, [pid]);
    assert.deepEqual(r.entri, {
      ...SEMUA_NOL,
      pendaftar: 1,
      catatanInternal: 1,
      keanggotaan: 1,
      skor: 1,
      absen: 2,
      abstrak: 1,
      koreksi: 1,
      coba: 2,
      "meet.diperbaruiOleh": 1,
      foto: 1,
    });
    assert.deepEqual(await jejakPeserta(pid, uid), JEJAK_TIADA);
    assert.ok(await salinanAda(uid), "A-148: pelaksana per program tidak menyentuh profil");
    assert.equal((await penghitung(pid)).peserta, 2);

    const ulang = await K.hapusDataUid(dbA, uid, { programId: pid, bucket });
    assert.deepEqual(ulang.entri, SEMUA_NOL, "panggilan kedua tidak mengubah apa pun");
    assert.equal((await penghitung(pid)).peserta, 2);
  });

  test("opsi hanya, kecuali, dan penghitung:false", async () => {
    const pid = idBaru("hd-opsi");
    const uid = "uid-hd-2";
    await semaiProgram(pid, { jumlahPendaftar: 5 });
    await semaiPeserta(pid, uid);

    await K.hapusDataUid(dbA, uid, { programId: pid, hanya: ["foto"], bucket });
    assert.deepEqual(await jejakPeserta(pid, uid), { ...JEJAK_ADA, foto: false }, "hanya foto");

    await K.hapusDataUid(dbA, uid, { programId: pid, kecuali: ["pendaftar", "keanggotaan"], bucket });
    assert.deepEqual(await jejakPeserta(pid, uid), { ...JEJAK_TIADA, pendaftar: true, keanggotaan: true }, "kecuali pendaftar dan keanggotaan");
    await assert.rejects(K.hapusDataUid(dbA, uid, { programId: pid, kecuali: ["profil"], bucket }), /tidak dikenal: profil/, "profil bukan entri registri (A-148)");
    assert.equal((await penghitung(pid)).peserta, 5);

    await K.hapusDataUid(dbA, uid, { programId: pid, penghitung: false, bucket });
    assert.deepEqual(await jejakPeserta(pid, uid), JEJAK_TIADA);
    assert.equal((await penghitung(pid)).peserta, 5, "penghitung:false tidak menyentuh penghitung program");
    assert.ok(await salinanAda(uid), "data profil tetap");
  });

  test("semua program (programId null): program ditemukan dari dokumen program dan dari sisa subkoleksi; keanggotaan dihapus apa pun programnya", async () => {
    const [p1, p2, hilang] = [idBaru("hd-semua-a"), idBaru("hd-semua-b"), idBaru("hd-semua-hilang")];
    const uid = "uid-hd-3";
    await semaiProgram(p1, { jumlahPendaftar: 2 });
    await semaiProgram(p2, { jumlahTentor: 2 });
    await tulis(`program/${p1}/pendaftar/${uid}`, dokPendaftar(p1, uid));
    await tulis(`program/${p2}/pendaftar/${uid}`, dokPendaftar(p2, uid, { peran: "tentor" }));
    await tulis(`program/${hilang}/pendaftar/${uid}`, dokPendaftar(hilang, uid));
    await tulis(`keanggotaan/${uid}`, dokKeanggotaan(p2, uid, { peran: "tentor" }));
    await soalBank("hd-soal-1", { status: "diajukan", penulisUid: uid, programId: null });

    const r = await K.hapusDataUid(dbA, uid, { programId: null, bucket });
    assert.equal(r.programId, null);
    for (const pid of [p1, p2, hilang]) assert.ok(r.program.includes(pid), `program ${pid} diproses`);
    assert.equal(r.entri.pendaftar, 3);
    assert.equal(r.entri.keanggotaan, 1);
    assert.equal(r.entri.bank_soal, 1);
    assert.equal((await baca(`program/${p1}`)).jumlahPendaftar, 1);
    assert.equal((await baca(`program/${p2}`)).jumlahTentor, 1);
    assert.equal(await ada(`program/${hilang}`), false, "program hilang tidak dibuat");
    assert.equal(await ada(`keanggotaan/${uid}`), false);
    assert.equal((await baca("bank_soal/hd-soal-1")).penulisUid, null);

    const ulang = await K.hapusDataUid(dbA, uid, { programId: null, bucket });
    assert.deepEqual(ulang.entri, SEMUA_NOL);
  });

  test("hapusFotoProgram dan sapuFotoUid", async () => {
    const [p1, p2] = [idBaru("hd-foto-a"), idBaru("hd-foto-b")];
    for (const uid of ["uid-ft-1", "uid-ft-2", "uid-ft-10"]) {
      await unggahFoto(p1, uid);
      await unggahFoto(p2, uid);
    }
    assert.equal(await K.sapuFotoUid("uid-ft-1", bucket), 2, "dua foto milik uid-ft-1; uid-ft-10 tidak ikut");
    assert.equal(await adaFoto(p1, "uid-ft-10"), true);
    assert.equal(await K.hapusFotoProgram(p1, bucket), 2, "sisa foto di p1");
    assert.equal(await adaFoto(p2, "uid-ft-2"), true, "foto program lain tidak tersentuh");
    assert.equal(await K.hapusFotoProgram("..", bucket), 0, "id tidak aman diabaikan");
    assert.equal(await K.hapusFotoProgram(p1, bucket), 0, "ulang aman");
  });

  test("sapuFotoAkunUid (A-144): hanya fotoAkun/{uid}/, bukan u10 dan bukan foto pendaftar", async () => {
    const p1 = idBaru("hd-foto-akun");
    for (const uid of ["uid-fa-1", "uid-fa-10"]) {
      await bucket.file(`fotoAkun/${uid}/formal`).save(Buffer.from("foto-akun"), { contentType: "image/jpeg", resumable: false });
      await unggahFoto(p1, uid);
    }
    assert.equal(await K.sapuFotoAkunUid("uid-fa-1", bucket), 1);
    assert.equal((await bucket.file("fotoAkun/uid-fa-1/formal").exists())[0], false);
    assert.equal((await bucket.file("fotoAkun/uid-fa-10/formal").exists())[0], true, "garis miring penutup: u10 tidak ikut");
    assert.equal(await adaFoto(p1, "uid-fa-1"), true, "salinan foto pendaftar bukan urusan sapuan foto akun");
    assert.equal(await K.sapuFotoAkunUid("uid-fa-1", bucket), 0, "ulang aman");
    await assert.rejects(() => K.sapuFotoAkunUid("..", bucket), /tidak valid/);
    // hapusDataUid per program (keluar, batal, retensi) tidak menyentuh foto akun; hanya hapus akun (programId null).
    const r = await K.hapusDataUid(dbA, "uid-fa-10", { programId: p1, bucket });
    assert.equal(r.entri.fotoAkun, 0);
    assert.equal((await bucket.file("fotoAkun/uid-fa-10/formal").exists())[0], true);
    const akun = await K.hapusDataUid(dbA, "uid-fa-10", { programId: null, bucket });
    assert.equal(akun.entri.fotoAkun, 1);
    assert.equal((await bucket.file("fotoAkun/uid-fa-10/formal").exists())[0], false);
  });
});

// ---------------------------------------------------------------------------------------------
// Skala
// ---------------------------------------------------------------------------------------------

describe("skala", () => {
  test("hapusPendaftarProgram: 150 peserta lengkap dengan skor dan absen (ratusan penulisan) tanpa ada yang tertinggal", async () => {
    const pid = idBaru("skala-hpp");
    await semaiProgram(pid, { berakhir: berakhirLalu(), jumlahPendaftar: 150 });
    const uids = Array.from({ length: 150 }, (_, i) => `uid-skala-${i}`);
    await alur.seed(async (db) => {
      const kelompok = writeBatch(db);
      for (const uid of uids) {
        kelompok.set(doc(db, `program/${pid}/pendaftar/${uid}`), dokPendaftar(pid, uid));
        kelompok.set(doc(db, `program/${pid}/catatanInternal/${uid}`), { ...DASAR.catatan, uid });
        kelompok.set(doc(db, `keanggotaan/${uid}`), dokKeanggotaan(pid, uid));
      }
      await kelompok.commit();
      // Data kegiatan masing-masing (skor dan satu absen), dalam kelompok tersendiri (batas 500 penulisan per kelompok).
      const kegiatan = writeBatch(db);
      for (const uid of uids) {
        kegiatan.set(doc(db, `program/${pid}/skor/${uid}`), { ...DASAR.skor, uid });
        kegiatan.set(doc(db, `program/${pid}/absen/A_pu_1_${uid}`), { ...DASAR.absen, uid, programId: pid, pertemuanId: "A_pu_1" });
      }
      await kegiatan.commit();
      // Sebagian punya profil berisi data pendaftaran (A-148: tetap setelah data pendaftar program dihapus).
      const profil = writeBatch(db);
      for (const uid of uids.slice(0, 40)) profil.set(doc(db, `pengguna/${uid}`), { nama: "Calon Contoh", ...SALINAN_PROFIL });
      await profil.commit();
    });
    for (const uid of uids.slice(0, 5)) await unggahFoto(pid, uid);

    const hasil = await admin.panggil("hapusPendaftarProgram", { programId: pid });
    assert.deepEqual(hasil, { dihapus: 150 });
    assert.equal((await koleksi(`program/${pid}/pendaftar`)).length, 0);
    assert.equal((await koleksi(`program/${pid}/catatanInternal`)).length, 0);
    assert.equal((await koleksi(`program/${pid}/skor`)).length, 0, "150 skor ikut terhapus");
    assert.equal((await koleksi(`program/${pid}/absen`)).length, 0, "150 absen ikut terhapus");
    assert.equal((await koleksi("keanggotaan")).filter((d) => d.programId === pid).length, 0);
    assert.equal((await bucket.getFiles({ prefix: `foto/${pid}/` }))[0].length, 0);
    for (const uid of uids.slice(0, 40)) assert.ok(await salinanAda(uid), `data profil ${uid} tetap`);
    assert.deepEqual(await penghitung(pid), { peserta: 0, tentor: 0, fasilitator: 0 });
  });

  test("hapusAkunSaya: pendaftar di 25 program dengan slot masing-masing (diproses beberapa program serentak)", async () => {
    const u = await alur.akun("skala-akun");
    const program = Array.from({ length: 25 }, () => idBaru("skala-akun"));
    for (const pid of program) {
      await semaiProgram(pid, { jumlahTentor: 3 });
      await tulis(`program/${pid}/pendaftar/${u.uid}`, dokPendaftar(pid, u.uid, { peran: "tentor" }));
      await semaiSlot(pid, "A_pu", { tentor: [u.uid, "uid-tentor-lain"] });
    }
    assert.deepEqual(await u.panggil("hapusAkunSaya", {}), { dihapus: true });
    for (const pid of program) {
      assert.equal(await ada(`program/${pid}/pendaftar/${u.uid}`), false, pid);
      assert.deepEqual((await baca(`program/${pid}/slot/A_pu`)).tentorUid, ["uid-tentor-lain"], pid);
      assert.equal((await baca(`program/${pid}`)).jumlahTentor, 2, pid);
    }
    assert.equal(await akunHilang(u.uid), true);
    const sisa = (await pindaiFirestore(u.uid)).filter((h) => h.jalur !== `akunDihapus/${u.uid}`);
    assert.deepEqual(sisa, [], "tidak ada jejak uid di seluruh Firestore selain penanda akun terhapus (A-219)");
  });
});

// ---------------------------------------------------------------------------------------------
// Gating tryout program (ujian.ts)
// ---------------------------------------------------------------------------------------------

describe("ujian.ts: tryout program", () => {
  const ujianId = "kas-tryout";
  const programId = "kas-tryout-program";
  before(async () => {
    await semaiProgram(programId);
    await tulis(`ujian/${ujianId}`, {
      judul: "Tryout program",
      status: "terbit",
      programId,
      buka: T(Date.now() - 3_600_000),
      tutup: T(Date.now() + 3_600_000),
      subtes: [{ id: "pu", nama: "PU", durasiDetik: 600 }],
      pengaturan: { tampilkanHasil: "segera" },
    });
    await tulis(`ujian/${ujianId}/soal/s1`, { subtesId: "pu", urutan: 1, tipe: "pg", teks: "?", opsi: [{ id: "a", teks: "A" }, { id: "b", teks: "B" }], kunci: "a" });
  });

  const mulai = (u) => u.panggil("mulaiSubtes", { ujianId, subtesId: "pu" });

  test("peserta diterima boleh; pendaftar lama tanpa peran dan peran kosong dibaca peserta", async () => {
    const [peserta, lama, kosong] = [await alur.akun("tp-peserta"), await alur.akun("tp-lama"), await alur.akun("tp-kosong")];
    await tulis(`program/${programId}/pendaftar/${peserta.uid}`, dokPendaftar(programId, peserta.uid, { peran: "peserta", status: "diterima" }));
    await tulis(`program/${programId}/pendaftar/${lama.uid}`, dokPendaftar(programId, lama.uid, { status: "diterima", tanpaPeran: true }));
    await tulis(`program/${programId}/pendaftar/${kosong.uid}`, { ...dokPendaftar(programId, kosong.uid, { status: "diterima" }), peran: "" });
    for (const [nama, u] of Object.entries({ peserta, lama, kosong })) {
      const r = await mulai(u);
      assert.equal(r.status, "baru", nama);
      assert.equal(r.soal.length, 1, nama);
    }
  });

  test("tentor dan fasilitator diterima ditolak (khusus peserta), walau pendaftarannya diterima", async () => {
    for (const peran of ["tentor", "fasilitator"]) {
      const u = await alur.akun(`tp-${peran}`);
      await tulis(`program/${programId}/pendaftar/${u.uid}`, dokPendaftar(programId, u.uid, { peran, status: "diterima" }));
      await tulis(`keanggotaan/${u.uid}`, dokKeanggotaan(programId, u.uid, { peran, status: "diterima" }));
      const g = await galatDari(mulai(u));
      assert.equal(g?.code, "permission-denied", peran);
      assert.equal(g.message, "Tryout ini khusus peserta bimbel yang sudah diterima.", peran);
      assert.equal(await ada(`sesi/${ujianId}_${u.uid}`), false, `${peran}: tidak ada sesi yang dibuat`);
    }
  });

  test("peserta menunggu, ditolak, peran tak dikenal, dan yang tidak terdaftar ditolak", async () => {
    const kasus = {
      menunggu: (u) => dokPendaftar(programId, u.uid, { status: "menunggu" }),
      ditolak: (u) => dokPendaftar(programId, u.uid, { status: "ditolak" }),
      "peran tak dikenal": (u) => ({ ...dokPendaftar(programId, u.uid, { status: "diterima" }), peran: "admin" }),
      "tidak terdaftar": () => null,
    };
    for (const [nama, buat] of Object.entries(kasus)) {
      const u = await alur.akun(`tp-${nama.replace(/\s/g, "")}`);
      const dok = buat(u);
      if (dok) await tulis(`program/${programId}/pendaftar/${u.uid}`, dok);
      const g = await galatDari(mulai(u));
      assert.equal(g?.code, "permission-denied", nama);
      assert.match(g.message, /khusus peserta/, nama);
    }
  });

  test("tryout yang gating-nya bergantung pada pendaftar, bukan keanggotaan", async () => {
    // Keanggotaan peserta diterima tetapi tidak ada dokumen pendaftar: ditolak (tetap membaca pendaftar).
    const u = await alur.akun("tp-hanya-anggota");
    await tulis(`keanggotaan/${u.uid}`, dokKeanggotaan(programId, u.uid, { peran: "peserta", status: "diterima" }));
    assert.equal((await galatDari(mulai(u)))?.code, "permission-denied");
  });

  test("kumpulkanSubtes dan pembahasan menolak akun sandi belum verifikasi", async () => {
    const belum = await alur.akun("tp-belum", { terverifikasi: false });
    for (const [nama, masukan] of [
      ["kumpulkanSubtes", { ujianId, subtesId: "pu" }],
      ["pembahasan", { ujianId }],
      ["mulaiSubtes", { ujianId, subtesId: "pu" }],
    ]) {
      const g = await galatDari(belum.panggil(nama, masukan));
      assert.equal(g?.code, "failed-precondition", nama);
      assert.match(g.message, /Verifikasi email/, nama);
    }
    // Akun terverifikasi tidak terhalang gerbang ini (galat berikutnya bukan soal verifikasi).
    const sah = await alur.akun("tp-sah");
    const g = await galatDari(sah.panggil("kumpulkanSubtes", { ujianId, subtesId: "pu" }));
    assert.ok(g === null || !/Verifikasi email/.test(g.message));
  });

  test("id ujian dan subtes memakai idDokumen: '.', '..', '__x__', dan jalur ditolak invalid-argument", async () => {
    const u = await alur.akun("tp-id");
    const buruk = ["", ".", "..", "__x__", "a/b", " x", "x".repeat(129), 5, null];
    for (const id of buruk) {
      for (const [nama, masukan] of [
        ["mulaiSubtes", { ujianId: id, subtesId: "pu" }],
        ["mulaiSubtes", { ujianId, subtesId: id }],
        ["kumpulkanSubtes", { ujianId: id, subtesId: "pu" }],
        ["kumpulkanSubtes", { ujianId, subtesId: id }],
        ["pembahasan", { ujianId: id }],
      ]) {
        const g = await galatDari(u.panggil(nama, masukan));
        assert.equal(g?.code, "invalid-argument", `${nama} ${JSON.stringify(masukan)}`);
        assert.match(g.message, /tidak valid/);
      }
      assert.equal((await galatDari(admin.panggil("hitungSkor", { ujianId: id })))?.code, "invalid-argument", `hitungSkor ${String(id)}`);
      assert.equal(
        (await galatDari(admin.panggil("aturPengerjaan", { ujianId: id, uid: "u1", subtesId: "pu", aksi: "tambahWaktu", menit: 5 })))?.code,
        "invalid-argument",
        `aturPengerjaan ujianId ${String(id)}`,
      );
      assert.equal(
        (await galatDari(admin.panggil("aturPengerjaan", { ujianId, uid: id, subtesId: "pu", aksi: "tambahWaktu", menit: 5 })))?.code,
        "invalid-argument",
        `aturPengerjaan uid ${String(id)}`,
      );
    }
  });

  test("admin tetap boleh mencoba tryout program tanpa pendaftaran", async () => {
    const r = await mulai(admin);
    assert.equal(r.status, "baru");
    assert.equal((await baca(`sesi/${ujianId}_${admin.uid}`)).uji, true);
  });
});

// ---------------------------------------------------------------------------------------------
// Bukti media sosial (A-128): semua jalur penghapusan membersihkan seluruh awalan foto/{pid}/{uid}/
// ---------------------------------------------------------------------------------------------

describe("bukti media sosial ikut terhapus (A-128)", () => {
  const unggahBukti = async (pid, uid) => {
    for (const platform of ["instagram", "youtube"]) {
      await bucket.file(`foto/${pid}/${uid}/bukti-${platform}`).save(Buffer.from(`bukti-${platform}`), { contentType: "image/png", resumable: false });
    }
  };
  /** Nama berkas (tanpa awalan) di folder pendaftar, terurut. */
  const berkasPendaftar = async (pid, uid) =>
    (await bucket.getFiles({ prefix: `foto/${pid}/${uid}/` }))[0].map((b) => b.name.slice(`foto/${pid}/${uid}/`.length)).sort();
  const SEMUA = ["bukti-instagram", "bukti-youtube", "formal"];
  const buktiPath = (pid, uid) => ({ instagram: `foto/${pid}/${uid}/bukti-instagram`, youtube: `foto/${pid}/${uid}/bukti-youtube` });

  test("keluarProgram: foto formal dan kedua bukti hilang; berkas orang lain utuh", async () => {
    const pid = idBaru("bk-keluar");
    const u = await alur.akun("bk-keluar");
    await semaiProgram(pid, { jumlahPendaftar: 2 });
    await semaiPeserta(pid, u.uid);
    await gabung(`program/${pid}/pendaftar/${u.uid}`, { buktiPath: buktiPath(pid, u.uid) });
    await unggahBukti(pid, u.uid);
    await semaiPeserta(pid, "uid-kontrol-bk1");
    await unggahBukti(pid, "uid-kontrol-bk1");
    assert.deepEqual(await berkasPendaftar(pid, u.uid), SEMUA, "prasyarat");

    assert.deepEqual(await u.panggil("keluarProgram", { programId: pid }), { keluar: true });
    assert.deepEqual(await berkasPendaftar(pid, u.uid), []);
    assert.deepEqual(await berkasPendaftar(pid, "uid-kontrol-bk1"), SEMUA, "orang lain utuh");
  });

  test("kelolaPendaftar.hapus oleh admin: semua berkas pendaftar hilang", async () => {
    const pid = idBaru("bk-hapus");
    const u = await alur.akun("bk-hapus");
    await semaiProgram(pid, { jumlahPendaftar: 1 });
    await semaiPeserta(pid, u.uid);
    await unggahBukti(pid, u.uid);
    assert.deepEqual(await admin.panggil("kelolaPendaftar", { aksi: "hapus", programId: pid, uid: u.uid }), { dihapus: true });
    assert.deepEqual(await berkasPendaftar(pid, u.uid), []);
  });

  test("hapusAkunSaya: berkas di program bimbel dan bukti seminar hilang", async () => {
    const [bimbel, seminar] = [idBaru("bk-ha-bimbel"), idBaru("bk-ha-seminar")];
    const u = await alur.akun("bk-ha");
    await semaiProgram(bimbel, { jumlahPendaftar: 1 });
    await semaiProgram(seminar, { jenis: "seminar", jumlahPendaftar: 1 });
    await semaiPeserta(bimbel, u.uid);
    await unggahBukti(bimbel, u.uid);
    await tulis(`program/${seminar}/pendaftar/${u.uid}`, { ...DASAR.pendaftarSeminar, uid: u.uid, programId: seminar, buktiPath: buktiPath(seminar, u.uid) });
    await unggahBukti(seminar, u.uid);

    assert.deepEqual(await u.panggil("hapusAkunSaya", {}), { dihapus: true });
    assert.deepEqual(await berkasPendaftar(bimbel, u.uid), []);
    assert.deepEqual(await berkasPendaftar(seminar, u.uid), []);
  });

  test("hapusPendaftarProgram seminar: bukti semua pendaftar ikut hilang (dulu seminar tidak membersihkan Storage)", async () => {
    const pid = idBaru("bk-hpp-seminar");
    const u = await alur.akun("bk-hpp-seminar");
    await tulis(`program/${pid}`, {
      jenis: "seminar",
      judul: "Seminar",
      status: "terbit",
      buka: T(Date.now() - 3 * HARI),
      tutup: T(Date.now() - 1000),
      seleksi: "otomatis",
      jumlahPendaftar: 1,
    });
    await tulis(`program/${pid}/pendaftar/${u.uid}`, { ...DASAR.pendaftarSeminar, uid: u.uid, programId: pid, buktiPath: buktiPath(pid, u.uid) });
    await unggahBukti(pid, u.uid);
    assert.deepEqual(await admin.panggil("hapusPendaftarProgram", { programId: pid }), { dihapus: 1 });
    assert.deepEqual(await berkasPendaftar(pid, u.uid), []);
  });
});
