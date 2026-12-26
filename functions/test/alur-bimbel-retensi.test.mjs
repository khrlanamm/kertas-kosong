// Tes alur retensi (kontrak bagian 3, 8.0, 8.3, 8.9, 8.10, 8.11, 12; amandemen A-08, A-56, A-77, A-219): pelaksana `jalankanRetensi`
// dan pengendali `pengendali` dipanggil langsung dengan jam disuntik (tanpa menunggu 12 atau 24 bulan) dan Admin SDK yang
// terhubung ke emulator Firestore dan Storage. Butuh emulator auth, firestore, functions, dan storage:
//   npm run build && firebase emulators:exec --project demo-kertas-kosong --only auth,firestore,functions,storage \
//     "node --test --test-concurrency=1 test/alur-bimbel-retensi.test.mjs"
// Data uji palsu (@contoh.id). Setiap tes mulai dari Firestore dan Storage kosong.
import assert from "node:assert/strict";
import { after, before, beforeEach, describe, test } from "node:test";
import { isDeepStrictEqual } from "node:util";
import { performance } from "node:perf_hooks";
import { deleteApp as tutupAplikasiAdmin, initializeApp as mulaiAplikasiAdmin } from "firebase-admin/app";
import { getFirestore as firestoreAdmin, Timestamp } from "firebase-admin/firestore";
import { getStorage as storageAdmin } from "firebase-admin/storage";
import { fixtureSah, PROYEK, siapkanAlur } from "./bantu-alur-bimbel.mjs";

const S = await import("../lib/bimbel/skema.js");
const R = await import("../lib/bimbel/retensi/jalankan.js");
const P = await import("../lib/bimbel/retensi/pengendali.js");
const { turunkanRekamanProgram } = await import("../lib/bimbel/program/turunkanRekaman.js");

const HARI = 86_400_000;
const BUCKET = `${PROYEK}.appspot.com`;

/** Jam yang disuntik ke pelaksana. Semua tanggal berakhir di bawah ini ditulis sebagai literal supaya tidak bergantung pada kode yang diuji. */
const SEKARANG = Date.parse("2029-06-15T03:00:00.000Z");
const BERAKHIR_11 = Date.parse("2028-07-15T00:00:00.000Z"); // 11 bulan sebelum SEKARANG: belum 12 bulan
const BERAKHIR_13 = Date.parse("2028-05-15T00:00:00.000Z"); // 13 bulan: rekaman saja
const BERAKHIR_23 = Date.parse("2027-07-15T00:00:00.000Z"); // 23 bulan: data peserta belum
const BERAKHIR_25 = Date.parse("2027-05-15T00:00:00.000Z"); // 25 bulan: rekaman dan data peserta
const BERAKHIR_30 = Date.parse("2026-12-15T00:00:00.000Z"); // 30 bulan

let alur, appAdmin, dbA, bucket;

// ---------------------------------------------------------------------------------------------
// Pembantu: data seed (semuanya lewat Admin SDK; aturan keamanan tidak berlaku)
// ---------------------------------------------------------------------------------------------

const T = (ms) => Timestamp.fromMillis(ms);

/** Fixture memakai Timestamp SDK klien; ganti dengan Timestamp Admin (rekursif). */
function keAdmin(nilai) {
  if (Array.isArray(nilai)) return nilai.map(keAdmin);
  if (nilai !== null && typeof nilai === "object") {
    if (typeof nilai.toMillis === "function") return Timestamp.fromMillis(nilai.toMillis());
    return Object.fromEntries(Object.entries(nilai).map(([k, v]) => [k, keAdmin(v)]));
  }
  return nilai;
}
const F = (berkas, nama) => keAdmin(fixtureSah(berkas, nama).data);
const DASAR = {
  program: F("program", "bimbel lengkap 7 mapel 2 kelas 3 fase"),
  pendaftarPeserta: F("pendaftar", "peserta dewasa gap year, diterima berkelas"),
  pendaftarTentor: F("pendaftar", "tentor menunggu"),
  pendaftarFasilitator: F("pendaftar", "fasilitator diterima"),
  keanggotaanPeserta: F("keanggotaan", "peserta diterima berkelas"),
  keanggotaanTentor: F("keanggotaan", "tentor diterima dengan mapel dari slot"),
  skor: F("skor", "skor biasa"),
  absen: F("absen", "dengan bonus dan jejak bonus"),
  abstrak: F("abstrak", "diterima dengan poin"),
  koreksi: F("koreksi", "koreksi positif"),
  coba: F("coba", "dua gagal beruntun"),
  catatan: F("catatan-internal", "catatan biasa"),
  materi: F("materi", "tautan https"),
  meet: F("meet", "Google Meet"),
  pertemuan: F("pertemuan", "terjadwal dua jam"),
  slot: F("slot", "slot lengkap"),
  soal: F("bank-soal", "disetujui dengan stimulus dan jejak pemakaian"),
};

const UID_PENGURUS = "uid-ret-pengurus";
/** Teks yang sengaja dimasukkan ke pesan galat tiruan: tidak boleh pernah muncul di hasil atau log. */
const RAHASIA = "uid-ret-rahasia-9";

const PROFIL = { nama: "Adik Pejuang", sekolah: "SMAN 1 Contoh", kelas: "Kelas XII", kota: "Gresik", peran: "siswa", setujuData: true };
/** Data pendaftaran di profil `pengguna/{uid}` (diisi di Profil). A-148: retensi tidak menyentuhnya; tetap sampai akun dihapus. */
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

/** Pertemuan: tiga berisi tautan rekaman, satu kosong. `A_pu_1` dan `A_pu_2` juga dipakai absen dan percobaan kode. */
const LINK = {
  A_pu_1: "https://youtu.be/abc123",
  A_pu_2: "https://drive.google.com/file/d/xyz",
  B_pk_3: "https://us02web.zoom.us/rec/share/abc",
};
const PERTEMUAN_BERLINK = Object.keys(LINK);
const SEMUA_PERTEMUAN = [...PERTEMUAN_BERLINK, "B_pu_1"];
const PERTEMUAN_KEGIATAN = ["A_pu_1", "A_pu_2"];

/** Program bimbel contoh: selesai, tidak uji, berakhir 25 bulan sebelum SEKARANG, penghitung 10. Nilai `undefined` pada `patch` menghapus kolom. */
function dataProgram(patch = {}) {
  const hasil = {
    ...DASAR.program,
    uji: false,
    status: "selesai",
    berakhir: T(BERAKHIR_25),
    jumlahPendaftar: 10,
    jumlahTentor: 10,
    jumlahFasilitator: 10,
    ...patch,
  };
  for (const [k, v] of Object.entries(hasil)) if (v === undefined) delete hasil[k];
  return hasil;
}

const dokPertemuan = (id, patch = {}) => {
  const [kelas, mapel, fase] = id.split("_");
  return { ...DASAR.pertemuan, kelas, mapel, fase: Number(fase), judul: `Judul ${id}`, catatan: "Catatan tetap", linkRekaman: LINK[id] ?? "", ...patch };
};

/** Operasi tulis `[jalur, data]` untuk satu program: dokumen program dan (bawaan) empat pertemuannya. */
function opsProgram(pid, patch = {}, { pertemuan = true } = {}) {
  const ops = [[`program/${pid}`, dataProgram(patch)]];
  if (pertemuan) {
    for (const id of SEMUA_PERTEMUAN) ops.push([`program/${pid}/pertemuan/${id}`, dokPertemuan(id, id === "A_pu_1" ? { diperbaruiOleh: "uid-ret-fasilitator" } : {})]);
  }
  return ops;
}

function dokPendaftar(pid, uid, { peran = "peserta", status = "diterima", kelas = "A" } = {}) {
  const dasar = peran === "tentor" ? DASAR.pendaftarTentor : peran === "fasilitator" ? DASAR.pendaftarFasilitator : DASAR.pendaftarPeserta;
  return {
    ...dasar,
    uid,
    email: `${uid}@contoh.id`,
    programId: pid,
    peran,
    status,
    kelas: peran === "peserta" ? kelas : null,
    fotoPath: `foto/${pid}/${uid}/formal`,
    diputuskanOleh: UID_PENGURUS,
  };
}

const dokKeanggotaan = (pid, uid, { peran = "peserta", status = "diterima", kelas = "A" } = {}) => ({
  ...(peran === "peserta" ? DASAR.keanggotaanPeserta : DASAR.keanggotaanTentor),
  uid,
  programId: pid,
  peran,
  status,
  kelas: peran === "peserta" ? kelas : null,
});

/** Peserta lengkap di satu program: pendaftar, catatan internal, keanggotaan, skor, absen dan coba (dua pertemuan), abstrak, koreksi, profil. Foto: `unggahFoto`. */
function opsPeserta(pid, uid, { denganSalinan = true, ...opsi } = {}) {
  return [
    [`program/${pid}/pendaftar/${uid}`, dokPendaftar(pid, uid, opsi)],
    [`program/${pid}/catatanInternal/${uid}`, { ...DASAR.catatan, uid }],
    [`keanggotaan/${uid}`, dokKeanggotaan(pid, uid, opsi)],
    [`program/${pid}/skor/${uid}`, { ...DASAR.skor, uid }],
    ...PERTEMUAN_KEGIATAN.flatMap((id) => [
      [`program/${pid}/absen/${id}_${uid}`, { ...DASAR.absen, uid, programId: pid, pertemuanId: id, bonusOlehUid: UID_PENGURUS }],
      [`program/${pid}/pertemuan/${id}/coba/${uid}`, { ...DASAR.coba, uid }],
    ]),
    [`program/${pid}/abstrak/A_pu_1_${uid}`, { ...DASAR.abstrak, uid, ditinjauOlehUid: UID_PENGURUS }],
    [`program/${pid}/koreksi/k-${uid}`, { ...DASAR.koreksi, uid, olehUid: UID_PENGURUS }],
    [`pengguna/${uid}`, { ...PROFIL, ...(denganSalinan ? SALINAN_PROFIL : {}) }],
  ];
}

/** Tryout yang sudah dikerjakan: sesi dan satu pengerjaan. Bukan data per program, jadi hanya hapus akun yang menghapusnya. */
const opsTryout = (uid, ujianId = "ret-ujian") => [
  [`sesi/${ujianId}_${uid}`, { uid, ujianId, nama: "Adik Pejuang", status: "selesai", hasil: { twk: { benar: 1, skor: 5 } } }],
  [`sesi/${ujianId}_${uid}/pengerjaan/twk`, { uid, jawaban: { s1: "A" }, ragu: {}, pelanggaran: [{ jenis: "pindahTab" }], selesai: true }],
];

/** Staf: pendaftar, keanggotaan, profil. */
const opsStaf = (pid, uid, peran) => [
  [`program/${pid}/pendaftar/${uid}`, dokPendaftar(pid, uid, { peran })],
  [`keanggotaan/${uid}`, dokKeanggotaan(pid, uid, { peran })],
  [`pengguna/${uid}`, { ...PROFIL, ...SALINAN_PROFIL }],
];

/** Tim pengajar satu program: slot berisi nama, materi, tautan Meet, dan butir bank soal berkaitan. */
const opsTimPengajar = (pid, tentor, fasilitator) => [
  [
    `program/${pid}/slot/A_pu`,
    {
      ...DASAR.slot,
      kelas: "A",
      mapel: "pu",
      tentor: [{ uid: tentor, nama: "Budi Contoh" }],
      tentorUid: [tentor],
      fasilitator: [{ uid: fasilitator, nama: "Dewi Contoh" }],
      fasilitatorUid: [fasilitator],
    },
  ],
  [`program/${pid}/materi/A_pu_1_1`, { ...DASAR.materi, penulisUid: tentor }],
  [`program/${pid}/meet/A_pu_1`, { ...DASAR.meet, diperbaruiOleh: tentor }],
  [`bank_soal/ret-soal-${pid}`, { ...DASAR.soal, status: "diajukan", penulisUid: tentor, programId: pid }],
];

/** Dari `opsTimPengajar`, yang tetap persis setelah data peserta dihapus. */
const TIM_TETAP = (pid) => [`program/${pid}/materi/A_pu_1_1`, `bank_soal/ret-soal-${pid}`];

// ---------------------------------------------------------------------------------------------
// Pembantu: akses data
// ---------------------------------------------------------------------------------------------

/** Tulis banyak dokumen sekaligus (kelompok 400). Jalur yang sama: yang terakhir menang. */
async function tulisBanyak(daftar) {
  const peta = new Map();
  for (const [jalur, data] of daftar) peta.set(jalur, data);
  const semua = [...peta];
  for (let i = 0; i < semua.length; i += 400) {
    const kelompok = dbA.batch();
    for (const [jalur, data] of semua.slice(i, i + 400)) kelompok.set(dbA.doc(jalur), data);
    await kelompok.commit();
  }
}

const baca = async (jalur) => (await dbA.doc(jalur).get()).data();
const ada = async (jalur) => (await dbA.doc(jalur).get()).exists;
const koleksi = async (jalur) => (await dbA.collection(jalur).get()).docs.map((d) => ({ id: d.id, ...d.data() }));

const jalurFoto = (pid, uid) => `foto/${pid}/${uid}/formal`;
/** Emulator Storage sesekali memutus koneksi (ECONNRESET) saat suite penuh sedang berat: ulangi unggahan benih sampai 4 kali. */
async function unggahFoto(pid, uid) {
  for (let percobaan = 1; ; percobaan += 1) {
    try {
      return await bucket.file(jalurFoto(pid, uid)).save(Buffer.from("foto-contoh"), { contentType: "image/jpeg", resumable: false });
    } catch (galat) {
      if (percobaan >= 4) throw galat;
      await new Promise((selesai) => setTimeout(selesai, 250 * percobaan));
    }
  }
}
const adaFoto = async (pid, uid) => (await bucket.file(jalurFoto(pid, uid)).exists())[0];
const jumlahFoto = async (pid) => (await bucket.getFiles({ prefix: `foto/${pid}/` }))[0].length;
const unggahFotoSemua = (pid, daftarUid) => Promise.all(daftarUid.map((uid) => unggahFoto(pid, uid)));

/** Berkas Storage yang dihapus serentak per putaran oleh `kosongkanPenyimpanan`. */
const HAPUS_SERENTAK = 10;

/**
 * Kosongkan bucket emulator. Dihapus per potongan kecil secara berurutan, bukan semuanya sekaligus: ratusan `DELETE` serentak
 * (sisa berkas dari berkas tes lain) membuat emulator Storage memutus sambungan (`ECONNRESET 127.0.0.1:9199`) dan `before` gagal.
 */
async function kosongkanPenyimpanan() {
  const [berkas] = await bucket.getFiles();
  for (let i = 0; i < berkas.length; i += HAPUS_SERENTAK) {
    await Promise.all(berkas.slice(i, i + HAPUS_SERENTAK).map((b) => b.delete({ ignoreNotFound: true })));
  }
}

const JEJAK_ADA = { pendaftar: true, catatanInternal: true, keanggotaan: true, skor: true, absen: 2, abstrak: true, koreksi: true, coba: 2, foto: true };
const JEJAK_TIADA = { pendaftar: false, catatanInternal: false, keanggotaan: false, skor: false, absen: 0, abstrak: false, koreksi: false, coba: 0, foto: false };

/** Jejak peserta (dari `opsPeserta` dan `unggahFoto`) di satu program. `keanggotaan` benar hanya bila menunjuk program itu. */
async function jejakPeserta(pid, uid) {
  const absen = (await koleksi(`program/${pid}/absen`)).filter((d) => d.uid === uid).length;
  let coba = 0;
  for (const id of PERTEMUAN_KEGIATAN) if (await ada(`program/${pid}/pertemuan/${id}/coba/${uid}`)) coba += 1;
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
  return [p.jumlahPendaftar, p.jumlahTentor, p.jumlahFasilitator];
};

// ---------------------------------------------------------------------------------------------
// Pembantu: potret seluruh emulator dan pemindaian jejak
// ---------------------------------------------------------------------------------------------

/** Nilai dokumen yang bisa dibandingkan dengan `deepEqual`: Timestamp menjadi `{_t: ms}`, referensi menjadi jalur. */
function serial(nilai) {
  if (nilai === null || nilai === undefined) return null;
  if (Array.isArray(nilai)) return nilai.map(serial);
  if (typeof nilai === "object") {
    if (typeof nilai.toMillis === "function") return { _t: nilai.toMillis() };
    if (typeof nilai.path === "string" && nilai.firestore !== undefined) return { _ref: nilai.path };
    return Object.fromEntries(Object.entries(nilai).map(([k, v]) => [k, serial(v)]));
  }
  return nilai;
}

/** Semua dokumen Firestore (semua koleksi dan subkoleksi, termasuk dokumen hilang yang masih punya anak) dan semua objek Storage. */
async function potretSemua() {
  const hasil = {};
  const telusuri = async (kol) => {
    for (const ref of await kol.listDocuments()) {
      const snap = await ref.get();
      if (snap.exists) hasil[ref.path] = serial(snap.data());
      for (const sub of await ref.listCollections()) await telusuri(sub);
    }
  };
  for (const kol of await dbA.listCollections()) await telusuri(kol);
  const [berkas] = await bucket.getFiles();
  for (const b of berkas) hasil[`storage:${b.name}`] = { ukuran: b.metadata.size, generasi: b.metadata.generation };
  return hasil;
}

/** Jalur yang isinya berbeda antara dua potret (ditambah, dihapus, atau diubah), terurut. */
const selisih = (a, b) =>
  [...new Set([...Object.keys(a), ...Object.keys(b)])].filter((k) => JSON.stringify(a[k]) !== JSON.stringify(b[k])).sort();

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
    if (typeof nilai.toMillis === "function") return;
    for (const [k, v] of Object.entries(nilai)) {
      const sub = jalur === "" ? k : `${jalur}.${k}`;
      yield [sub, k];
      yield* aplatkan(v, sub);
    }
  }
}

/** Indeks SELURUH Firestore dan Storage untuk pencarian teks (id, nama kolom, nilai teks, nama berkas, metadata). Satu kali penelusuran untuk banyak pencarian. */
async function indeksJejak() {
  const entri = [];
  const telusuri = async (kol) => {
    for (const ref of await kol.listDocuments()) {
      entri.push({ jalur: ref.path, kolom: "(id)", teks: ref.path });
      const snap = await ref.get();
      if (snap.exists) for (const [kolom, teks] of aplatkan(snap.data())) entri.push({ jalur: ref.path, kolom, teks });
      for (const sub of await ref.listCollections()) await telusuri(sub);
    }
  };
  for (const kol of await dbA.listCollections()) await telusuri(kol);
  const [berkas] = await bucket.getFiles();
  for (const b of berkas) {
    entri.push({ jalur: b.name, kolom: "(nama berkas)", teks: b.name });
    entri.push({ jalur: b.name, kolom: "(metadata)", teks: JSON.stringify(b.metadata ?? {}) });
  }
  return entri;
}
const cariJejak = (indeks, cari) => indeks.filter((e) => e.teks.includes(cari)).map(({ jalur, kolom }) => ({ jalur, kolom }));

/**
 * Jejak pelaku di dokumen MILIK ORANG LAIN yang diizinkan tersisa (inventaris bagian 12, baris jejak pelaku; A-56). Daftar
 * putih eksplisit: pola jalur dokumen dan nama kolom (sama dengan tes redteam kaskade).
 */
const DAFTAR_PUTIH = [
  { pola: /^program\/[^/]+\/absen\/[^/]+$/, kolom: "bonusOlehUid" },
  { pola: /^program\/[^/]+\/absen\/[^/]+$/, kolom: "manualOlehUid" },
  { pola: /^program\/[^/]+\/abstrak\/[^/]+$/, kolom: "ditinjauOlehUid" },
  { pola: /^program\/[^/]+\/pendaftar\/[^/]+$/, kolom: "diputuskanOleh" },
  { pola: /^program\/[^/]+$/, kolom: "dibuatOleh" },
  { pola: /^program\/[^/]+$/, kolom: "diperbaruiOleh" },
];
const diizinkan = (h, tambahan = []) => [...DAFTAR_PUTIH, ...tambahan].some((w) => w.pola.test(h.jalur) && w.kolom === h.kolom);

// ---------------------------------------------------------------------------------------------
// Pembantu: kegagalan yang disengaja
// ---------------------------------------------------------------------------------------------

/**
 * Bucket yang gagal menyebut isi folder `foto/{pid}/` (listing berkas program itu), seperti Storage yang sedang bermasalah.
 * `gagal` = id program (kode galat 503) atau peta id program -> kode galat. Pesan galat tiruan sengaja memuat jalur berisi
 * "uid": pelaksana tidak boleh meneruskannya. `sebelum` (bila ada) dijalankan sebagai ganti kegagalan dan listing diteruskan
 * ke bucket asli.
 */
function bucketGagal(gagal, { sebelum } = {}) {
  const peta = typeof gagal === "string" ? { [gagal]: 503 } : gagal;
  return new Proxy(bucket, {
    get(target, prop) {
      if (prop === "getFiles") {
        return async (opsi) => {
          const awalan = String(opsi?.prefix ?? "");
          const pid = Object.keys(peta).find((p) => awalan.startsWith(`foto/${p}/`));
          if (pid !== undefined) {
            if (sebelum === undefined) throw Object.assign(new Error(`Storage tidak tersedia: foto/${pid}/${RAHASIA}/formal`), { code: peta[pid] });
            await sebelum();
          }
          return target.getFiles(opsi);
        };
      }
      const nilai = Reflect.get(target, prop, target);
      return typeof nilai === "function" ? nilai.bind(target) : nilai;
    },
  });
}

/** Firestore yang transaksi ke-`gagalKe`-nya gagal (kode gRPC 14) dan yang dapat menjalankan `sebelum(nomor)` sebelum tiap transaksi. */
function dbTransaksiGagal({ gagalKe, sebelum } = {}) {
  let panggilan = 0;
  return new Proxy(dbA, {
    get(target, prop) {
      if (prop === "runTransaction") {
        return async (...args) => {
          panggilan += 1;
          if (sebelum !== undefined) await sebelum(panggilan);
          if (panggilan === gagalKe) throw Object.assign(new Error(`transaksi gagal untuk ${RAHASIA}`), { code: 14 });
          return target.runTransaction(...args);
        };
      }
      const nilai = Reflect.get(target, prop, target);
      return typeof nilai === "function" ? nilai.bind(target) : nilai;
    },
  });
}

const jalankan = (opsi = {}, jam = SEKARANG) => R.jalankanRetensi(dbA, jam, { bucket, ...opsi });
const idUrut = (...id) => [...id].sort();

// ---------------------------------------------------------------------------------------------
// Persiapan
// ---------------------------------------------------------------------------------------------

before(async () => {
  alur = await siapkanAlur();
  if (!process.env.STORAGE_EMULATOR_HOST && process.env.FIREBASE_STORAGE_EMULATOR_HOST) {
    process.env.STORAGE_EMULATOR_HOST = `http://${process.env.FIREBASE_STORAGE_EMULATOR_HOST}`;
  }
  appAdmin = mulaiAplikasiAdmin({ projectId: PROYEK, storageBucket: BUCKET }, "uji-retensi");
  dbA = firestoreAdmin(appAdmin);
  bucket = storageAdmin(appAdmin).bucket();
});

beforeEach(async () => {
  await alur.env.clearFirestore();
  await kosongkanPenyimpanan();
});

after(async () => {
  await alur?.bersihkan();
  if (appAdmin) await tutupAplikasiAdmin(appAdmin);
});

// ---------------------------------------------------------------------------------------------
// Butir (a): rekaman diturunkan 12 bulan setelah berakhir
// ---------------------------------------------------------------------------------------------

describe("butir (a): rekaman diturunkan 12 bulan setelah program berakhir", () => {
  test("berakhir 13 bulan lalu: rekaman diturunkan dan tautan Meet dihapus; data peserta, foto, slot, dan materi tetap", async () => {
    const pid = "ret-a-13";
    const [p1, p2] = ["uid-ret-a-p1", "uid-ret-a-p2"];
    await tulisBanyak([
      ...opsProgram(pid, { berakhir: T(BERAKHIR_13) }),
      ...opsPeserta(pid, p1),
      ...opsPeserta(pid, p2),
      ...opsStaf(pid, "uid-ret-a-tentor", "tentor"),
      ...opsTimPengajar(pid, "uid-ret-a-tentor", "uid-ret-a-fasil"),
    ]);
    await unggahFotoSemua(pid, [p1, p2]);
    const sebelum = await potretSemua();
    const bSebelum = await baca(`program/${pid}/pertemuan/B_pu_1`);
    const aSebelum = await baca(`program/${pid}/pertemuan/A_pu_1`);
    const programSebelum = await baca(`program/${pid}`);
    assert.equal(aSebelum.linkRekaman, LINK.A_pu_1, "prasyarat: tautan ada");
    assert.equal(aSebelum.diperbaruiOleh, "uid-ret-fasilitator");

    const hasil = await jalankan();
    assert.deepEqual(hasil, { diperiksa: 1, meetDihapus: [pid], rekamanDiturunkan: [pid], dataDihapus: [], galat: [] });

    for (const id of PERTEMUAN_BERLINK) assert.equal((await baca(`program/${pid}/pertemuan/${id}`)).linkRekaman, "", `tautan ${id} dikosongkan`);
    assert.deepEqual(await baca(`program/${pid}/pertemuan/B_pu_1`), bSebelum, "pertemuan yang memang kosong tidak ditulis");
    // Kolom pertemuan lain tidak berubah; pelaku tindakan sistem tidak tercatat sebagai uid siapa pun.
    const aSesudah = await baca(`program/${pid}/pertemuan/A_pu_1`);
    const { linkRekaman: _a, diperbarui: _b, diperbaruiOleh: _c, ...tetap } = aSesudah;
    const { linkRekaman: _d, diperbarui: _e, diperbaruiOleh: _f, ...tetapSebelum } = aSebelum;
    assert.deepEqual(tetap, tetapSebelum, "kolom lain pertemuan tidak berubah (judul, catatan, jadwal)");
    assert.equal(aSesudah.diperbaruiOleh, null, "tindakan sistem: tanpa uid pelaku");
    assert.deepEqual(S.periksaBentukDokumen("pertemuan", aSesudah, "A_pu_1"), []);

    const program = await baca(`program/${pid}`);
    assert.ok(program.rekamanDiturunkan, "rekamanDiturunkan terisi");
    assert.ok(Math.abs(program.rekamanDiturunkan.toMillis() - Date.now()) < 10 * 60_000, "memakai jam server, bukan jam yang disuntik");
    assert.equal(program.dataDihapus, undefined, "data peserta belum waktunya");
    assert.equal(program.status, "selesai");
    assert.deepEqual(S.periksaBentukDokumen("program", program, pid), []);
    const { rekamanDiturunkan: _penanda, ...programTetap } = program;
    assert.deepEqual(programTetap, programSebelum, "hanya penanda rekamanDiturunkan yang ditambahkan; `diperbarui` (token konkurensi simpan) tidak berubah");
    assert.deepEqual(await penghitung(pid), [10, 10, 10], "penghitung tidak disentuh");
    assert.deepEqual(await jejakPeserta(pid, p1), JEJAK_ADA, "data peserta tetap");
    assert.deepEqual(await jejakPeserta(pid, p2), JEJAK_ADA);
    assert.ok(await salinanAda(p1), "data profil tetap");

    // Yang berubah hanya program (penanda), tiga pertemuan berisi tautan, dan tautan Meet.
    const sesudah = await potretSemua();
    assert.deepEqual(
      selisih(sebelum, sesudah),
      [`program/${pid}`, `program/${pid}/meet/A_pu_1`, ...PERTEMUAN_BERLINK.map((id) => `program/${pid}/pertemuan/${id}`)].sort(),
      "hanya penanda program, pertemuan berisi tautan, dan tautan Meet yang berubah",
    );
  });

  test("status draf, terbit, dan selesai sama-sama diproses menurut berakhir", async () => {
    await tulisBanyak(["draf", "terbit", "selesai"].flatMap((s) => opsProgram(`ret-a-${s}`, { status: s, berakhir: T(BERAKHIR_13) })));
    const hasil = await jalankan();
    assert.deepEqual(hasil, { diperiksa: 3, meetDihapus: [], rekamanDiturunkan: ["ret-a-draf", "ret-a-selesai", "ret-a-terbit"], dataDihapus: [], galat: [] });
    for (const s of ["draf", "terbit", "selesai"]) {
      assert.equal((await baca(`program/ret-a-${s}/pertemuan/A_pu_1`)).linkRekaman, "", s);
      assert.equal((await baca(`program/ret-a-${s}`)).status, s, "status tidak berubah");
    }
  });

  test("batas tepat: 12 bulan persis diproses, satu milidetik sebelumnya tidak", async () => {
    const tepat = Date.parse("2028-06-15T03:00:00.000Z"); // SEKARANG - 12 bulan kalender
    await tulisBanyak([...opsProgram("ret-a-tepat", { berakhir: T(tepat) }), ...opsProgram("ret-a-kurang", { berakhir: T(tepat + 1) })]);
    const hasil = await jalankan();
    assert.deepEqual(hasil, { diperiksa: 2, meetDihapus: [], rekamanDiturunkan: ["ret-a-tepat"], dataDihapus: [], galat: [] });
    assert.equal((await baca("program/ret-a-tepat/pertemuan/A_pu_1")).linkRekaman, "");
    assert.equal((await baca("program/ret-a-kurang/pertemuan/A_pu_1")).linkRekaman, LINK.A_pu_1, "satu milidetik sebelum 12 bulan: belum");
    assert.equal((await baca("program/ret-a-kurang")).rekamanDiturunkan, undefined);
  });

  test("jam yang disuntik menentukan: di jam awal tidak ada, setelah 12 bulan ada, tanpa mengubah data", async () => {
    await tulisBanyak(opsProgram("ret-a-jam", { berakhir: T(BERAKHIR_11) }));
    assert.deepEqual(await jalankan({}, SEKARANG), { diperiksa: 1, meetDihapus: [], rekamanDiturunkan: [], dataDihapus: [], galat: [] });
    assert.equal((await baca("program/ret-a-jam/pertemuan/A_pu_1")).linkRekaman, LINK.A_pu_1);
    // Dua bulan kemudian (13 bulan sejak berakhir): sah.
    const nanti = Date.parse("2029-08-15T03:00:00.000Z");
    assert.deepEqual(await jalankan({}, nanti), { diperiksa: 1, meetDihapus: [], rekamanDiturunkan: ["ret-a-jam"], dataDihapus: [], galat: [] });
    assert.equal((await baca("program/ret-a-jam/pertemuan/A_pu_1")).linkRekaman, "");
  });

  test("penanda rekamanDiturunkan yang sudah terisi: rekaman tidak diturunkan lagi", async () => {
    const pid = "ret-a-penanda";
    await tulisBanyak(opsProgram(pid, { berakhir: T(BERAKHIR_13), rekamanDiturunkan: T(BERAKHIR_13 + 400 * HARI) }));
    const sebelum = await potretSemua();
    assert.deepEqual(await jalankan(), { diperiksa: 1, meetDihapus: [], rekamanDiturunkan: [], dataDihapus: [], galat: [] });
    assert.deepEqual(await potretSemua(), sebelum);
  });

  test("rekaman yang ditempel setelah admin menurunkan rekaman program tetap diturunkan pada 12 bulan, sekali saja (A-219)", async () => {
    const pid = "ret-a-manual";
    await tulisBanyak(opsProgram(pid, { berakhir: T(BERAKHIR_13), status: "terbit" }));
    const ref = dbA.doc(`program/${pid}`);
    assert.equal(await turunkanRekamanProgram(dbA, ref, UID_PENGURUS), 3, "penurunan manual oleh admin");
    assert.equal((await baca(`program/${pid}`)).rekamanDiturunkan, undefined, "penurunan manual tidak menandai jadwal 12 bulan sebagai selesai");
    await dbA.doc(`program/${pid}/pertemuan/A_pu_2`).update({ linkRekaman: LINK.A_pu_2 });

    assert.deepEqual(await jalankan(), { diperiksa: 1, meetDihapus: [], rekamanDiturunkan: [pid], dataDihapus: [], galat: [] });
    assert.equal((await baca(`program/${pid}/pertemuan/A_pu_2`)).linkRekaman, "", "rekaman yang ditempel sesudahnya ikut diturunkan");
    assert.ok((await baca(`program/${pid}`)).rekamanDiturunkan, "penanda ditulis retensi");

    const potret = await potretSemua();
    assert.deepEqual(await jalankan(), { diperiksa: 1, meetDihapus: [], rekamanDiturunkan: [], dataDihapus: [], galat: [] });
    assert.deepEqual(await potretSemua(), potret, "jalan kedua tidak menulis apa pun");
  });

  test("program tanpa pertemuan: penanda tetap terisi", async () => {
    await tulisBanyak(opsProgram("ret-a-kosong", { berakhir: T(BERAKHIR_13) }, { pertemuan: false }));
    assert.deepEqual(await jalankan(), { diperiksa: 1, meetDihapus: [], rekamanDiturunkan: ["ret-a-kosong"], dataDihapus: [], galat: [] });
    assert.ok((await baca("program/ret-a-kosong")).rekamanDiturunkan);
  });
});

// ---------------------------------------------------------------------------------------------
// Tautan Meet: dihapus begitu program berakhir
// ---------------------------------------------------------------------------------------------

/** Tautan Meet di semua pertemuan contoh. */
const opsMeet = (pid) => SEMUA_PERTEMUAN.map((id) => [`program/${pid}/meet/${id}`, { ...DASAR.meet, diperbaruiOleh: "uid-ret-fasilitator" }]);

describe("tautan Meet dihapus setelah program berakhir (A-219)", () => {
  test("sehari sesudah berakhir atau sesudah ditandai selesai: semua tautan Meet hilang, yang lain tetap; program berjalan dan uji tidak disentuh", async () => {
    const [lewat, selesai, berjalan, uji] = ["ret-t-lewat", "ret-t-selesai", "ret-t-berjalan", "ret-t-uji"];
    const besok = T(SEKARANG + HARI);
    await tulisBanyak([
      ...opsProgram(lewat, { status: "terbit", berakhir: T(SEKARANG - HARI) }),
      ...opsPeserta(lewat, "uid-ret-t-peserta"),
      ...opsTimPengajar(lewat, "uid-ret-t-tentor", "uid-ret-t-fasil"),
      // Ditandai selesai sebelum tanggal berakhirnya: tetap program yang berakhir (bagian 1).
      ...opsProgram(selesai, { status: "selesai", berakhir: besok }),
      ...opsProgram(berjalan, { status: "terbit", berakhir: besok }),
      ...opsProgram(uji, { uji: true, status: "terbit", berakhir: T(SEKARANG - HARI) }),
      ...[lewat, selesai, berjalan, uji].flatMap(opsMeet),
    ]);
    await unggahFoto(lewat, "uid-ret-t-peserta");
    const sebelum = await potretSemua();

    assert.deepEqual(await jalankan(), { diperiksa: 4, meetDihapus: [lewat, selesai], rekamanDiturunkan: [], dataDihapus: [], galat: [] });
    const sesudah = await potretSemua();
    assert.deepEqual(selisih(sebelum, sesudah), [lewat, selesai].flatMap((pid) => SEMUA_PERTEMUAN.map((id) => `program/${pid}/meet/${id}`)).sort(), "hanya tautan Meet dua program itu yang hilang");
    for (const pid of [lewat, selesai]) assert.deepEqual(await koleksi(`program/${pid}/meet`), []);
    assert.equal((await koleksi(`program/${berjalan}/meet`)).length, SEMUA_PERTEMUAN.length, "program berjalan tetap punya tautan");

    // Besoknya tidak ada lagi yang ditulis; program yang baru berakhir menyusul.
    assert.deepEqual(await jalankan(), { diperiksa: 4, meetDihapus: [], rekamanDiturunkan: [], dataDihapus: [], galat: [] });
    assert.deepEqual(await potretSemua(), sesudah);
    assert.deepEqual((await jalankan({}, SEKARANG + HARI)).meetDihapus, [berjalan], "tepat pada tanggal berakhir");
  });

  test("tautan yang masih ada pada program yang rekaman dan data pesertanya sudah dibersihkan tetap dihapus", async () => {
    const pid = "ret-t-lama";
    await tulisBanyak([...opsProgram(pid, { rekamanDiturunkan: T(BERAKHIR_25 + 400 * HARI), dataDihapus: T(BERAKHIR_25 + 750 * HARI) }), ...opsMeet(pid)]);
    assert.deepEqual(await jalankan(), { diperiksa: 1, meetDihapus: [pid], rekamanDiturunkan: [], dataDihapus: [], galat: [] });
    assert.deepEqual(await koleksi(`program/${pid}/meet`), []);
  });

  test("gagal menghapus tautan satu program: butir (a) dan (b) program itu dan program lain tetap berjalan, besok dicoba lagi", async () => {
    const [a, b] = ["ret-t-gagal", "ret-t-sehat"];
    await tulisBanyak([...opsProgram(a), ...opsMeet(a), ...opsPeserta(a, "uid-ret-t-gagal"), ...opsProgram(b, { berakhir: T(BERAKHIR_13) }), ...opsMeet(b)]);
    let panggilan = 0;
    const db = new Proxy(dbA, {
      get(target, prop) {
        if (prop === "bulkWriter") {
          return (...args) => {
            panggilan += 1;
            if (panggilan === 1) throw Object.assign(new Error(`penulis gagal untuk ${RAHASIA}`), { code: 14 });
            return target.bulkWriter(...args);
          };
        }
        const nilai = Reflect.get(target, prop, target);
        return typeof nilai === "function" ? nilai.bind(target) : nilai;
      },
    });
    const hasil = await R.jalankanRetensi(db, SEKARANG, { bucket });
    assert.deepEqual(hasil, {
      diperiksa: 2,
      meetDihapus: [b],
      rekamanDiturunkan: [a, b],
      dataDihapus: [a],
      galat: [{ programId: a, pesan: "Gagal menghapus tautan Meet (kode 14)." }],
    });
    assert.ok(!JSON.stringify(hasil).includes(RAHASIA));
    assert.equal((await koleksi(`program/${a}/meet`)).length, SEMUA_PERTEMUAN.length);
    assert.deepEqual(await jalankan(), { diperiksa: 2, meetDihapus: [a], rekamanDiturunkan: [], dataDihapus: [], galat: [] });
  });
});

// ---------------------------------------------------------------------------------------------
// Butir (b): data peserta dihapus 24 bulan setelah berakhir
// ---------------------------------------------------------------------------------------------

describe("butir (b): data peserta dihapus 24 bulan setelah program berakhir", () => {
  test("berakhir 25 bulan lalu: semua data peserta, nama tim pengajar, dan tautan Meet hilang; materi, bank soal, dan data profil tetap; dataDihapus terisi; penghitung 0; rekaman ikut diturunkan", async () => {
    const pid = "ret-b-25";
    const lain = "ret-b-aktif";
    const [p1, p2, tentor, fasil, ditolak, diLain] = ["uid-ret-b-p1", "uid-ret-b-p2", "uid-ret-b-tentor", "uid-ret-b-fasil", "uid-ret-b-ditolak", "uid-ret-b-dilain"];
    await tulisBanyak([
      ...opsProgram(pid, { jumlahPendaftar: 4, jumlahTentor: 2, jumlahFasilitator: 2 }),
      ...opsProgram(lain, { status: "terbit", berakhir: T(SEKARANG + 30 * HARI), jumlahPendaftar: 1 }, { pertemuan: false }),
      ...opsPeserta(pid, p1),
      ...opsPeserta(pid, p2),
      ...opsPeserta(pid, diLain),
      ...opsStaf(pid, tentor, "tentor"),
      ...opsStaf(pid, fasil, "fasilitator"),
      ...opsTimPengajar(pid, tentor, fasil),
      [`program/${pid}/pendaftar/${ditolak}`, dokPendaftar(pid, ditolak, { status: "ditolak" })],
      [`pengguna/${ditolak}`, { ...PROFIL, ...SALINAN_PROFIL }],
      // Orang yang masih terdaftar di program lain yang masih aktif: keanggotaan menunjuk ke sana.
      [`program/${lain}/pendaftar/${diLain}`, dokPendaftar(lain, diLain)],
      [`keanggotaan/${diLain}`, dokKeanggotaan(lain, diLain)],
      // Sisa tanpa pintu masuk: pendaftar tanpa profil, catatan dan keanggotaan yatim, dan data kegiatan tanpa pendaftar.
      [`program/${pid}/pendaftar/uid-ret-b-tanpa-profil`, dokPendaftar(pid, "uid-ret-b-tanpa-profil")],
      [`program/${pid}/catatanInternal/uid-ret-b-catatan-yatim`, { ...DASAR.catatan, uid: "uid-ret-b-catatan-yatim" }],
      ["keanggotaan/uid-ret-b-anggota-yatim", dokKeanggotaan(pid, "uid-ret-b-anggota-yatim")],
      [`program/${pid}/skor/uid-ret-b-sisa-skor`, { ...DASAR.skor, uid: "uid-ret-b-sisa-skor" }],
      [`program/${pid}/absen/A_pu_1_uid-ret-b-sisa-absen`, { ...DASAR.absen, uid: "uid-ret-b-sisa-absen", programId: pid, pertemuanId: "A_pu_1" }],
      [`program/${pid}/abstrak/A_pu_1_uid-ret-b-sisa-abstrak`, { ...DASAR.abstrak, uid: "uid-ret-b-sisa-abstrak" }],
      [`program/${pid}/koreksi/k-uid-ret-b-sisa-koreksi`, { ...DASAR.koreksi, uid: "uid-ret-b-sisa-koreksi", olehUid: UID_PENGURUS }],
      [`program/${pid}/pertemuan/A_pu_2/coba/uid-ret-b-sisa-coba`, { ...DASAR.coba, uid: "uid-ret-b-sisa-coba" }],
    ]);
    await unggahFotoSemua(pid, [p1, p2, diLain, tentor, fasil, "uid-ret-b-foto-yatim"]);
    await unggahFoto(lain, diLain);
    const tetapSebelum = {};
    for (const jalur of TIM_TETAP(pid)) tetapSebelum[jalur] = await baca(jalur);
    const slotSebelum = await baca(`program/${pid}/slot/A_pu`);
    const programLainSebelum = await baca(`program/${lain}`);
    const programSebelum = await baca(`program/${pid}`);
    for (const uid of [p1, p2]) assert.deepEqual(await jejakPeserta(pid, uid), JEJAK_ADA, `prasyarat: ${uid}`);
    assert.deepEqual(await jejakPeserta(pid, diLain), { ...JEJAK_ADA, keanggotaan: false }, "prasyarat: keanggotaan diLain menunjuk program lain");

    const hasil = await jalankan();
    assert.deepEqual(hasil, { diperiksa: 2, meetDihapus: [pid], rekamanDiturunkan: [pid], dataDihapus: [pid], galat: [] });

    for (const uid of [p1, p2, diLain]) assert.deepEqual(await jejakPeserta(pid, uid), JEJAK_TIADA, `semua data ${uid} di program ini`);
    for (const nama of ["pendaftar", "catatanInternal", "skor", "absen", "abstrak", "koreksi"]) {
      assert.equal((await koleksi(`program/${pid}/${nama}`)).length, 0, `tidak ada ${nama} tersisa (termasuk yang yatim)`);
    }
    for (const id of PERTEMUAN_KEGIATAN) assert.equal((await koleksi(`program/${pid}/pertemuan/${id}/coba`)).length, 0, `tidak ada coba di ${id}`);
    assert.equal((await koleksi("keanggotaan")).filter((d) => d.programId === pid).length, 0, "keanggotaan yang menunjuk program ini hilang, termasuk yang yatim");
    assert.equal(await jumlahFoto(pid), 0, "semua foto program hilang, termasuk foto yatim dan foto staf");

    // Yang BUKAN data peserta tetap persis (isinya sama dengan sebelum).
    for (const jalur of TIM_TETAP(pid)) assert.deepEqual(await baca(jalur), tetapSebelum[jalur], `tidak disentuh: ${jalur}`);
    assert.equal((await baca(`program/${pid}/materi/A_pu_1_1`)).penulisUid, tentor);
    assert.equal((await baca(`bank_soal/ret-soal-${pid}`)).penulisUid, tentor);

    // Nama tim pengajar (A-219): slotnya tetap ada, tetapi kosong. Tautan Meet hilang karena program sudah berakhir.
    const slot = await baca(`program/${pid}/slot/A_pu`);
    const { diperbarui: _baru, ...isiSlot } = slot;
    const { diperbarui: _lama, ...isiSlotSebelum } = slotSebelum;
    assert.deepEqual(isiSlot, { ...isiSlotSebelum, tentor: [], tentorUid: [], fasilitator: [], fasilitatorUid: [] });
    assert.deepEqual(S.periksaBentukDokumen("slot", slot, "A_pu"), []);
    assert.deepEqual(await koleksi(`program/${pid}/meet`), []);

    // Rekaman ikut diturunkan karena sudah lewat 12 bulan juga.
    for (const id of PERTEMUAN_BERLINK) assert.equal((await baca(`program/${pid}/pertemuan/${id}`)).linkRekaman, "", id);

    const program = await baca(`program/${pid}`);
    assert.ok(program.dataDihapus, "dataDihapus terisi");
    assert.ok(program.rekamanDiturunkan, "rekamanDiturunkan terisi");
    assert.deepEqual(await penghitung(pid), [0, 0, 0], "tiga penghitung 0");
    assert.equal(program.status, "selesai", "status tidak berubah");
    assert.deepEqual(S.periksaBentukDokumen("program", program, pid), []);
    const { rekamanDiturunkan: _p1, dataDihapus: _p2, jumlahPendaftar: _p3, jumlahTentor: _p4, jumlahFasilitator: _p5, ...programTetap } = program;
    const { jumlahPendaftar: _q1, jumlahTentor: _q2, jumlahFasilitator: _q3, ...programTetapSebelum } = programSebelum;
    assert.deepEqual(programTetap, programTetapSebelum, "kolom program lain (termasuk `diperbarui` dan pelaku) tidak berubah");

    // Data pendaftaran di profil milik akun (A-148): retensi tidak menyentuhnya, terdaftar di program lain atau tidak.
    for (const uid of [p1, p2, tentor, fasil, ditolak, diLain]) {
      assert.ok(await salinanAda(uid), `data profil ${uid} tetap`);
      assert.equal((await baca(`pengguna/${uid}`)).nama, "Adik Pejuang", "isian profil milik pengguna tetap");
    }
    assert.equal((await baca(`keanggotaan/${diLain}`)).programId, lain, "keanggotaan program lain tetap");
    assert.equal(await ada(`program/${lain}/pendaftar/${diLain}`), true);
    assert.equal(await adaFoto(lain, diLain), true, "foto program lain tetap");
    assert.deepEqual(await baca(`program/${lain}`), programLainSebelum, "program lain tidak tersentuh");
  });

  test("data kegiatan, foto, dan keanggotaan program lain milik orang yang sama tidak tersentuh", async () => {
    const [pid, lain, uid] = ["ret-b-sekat", "ret-b-sekat-lain", "uid-ret-b-sekat"];
    await tulisBanyak([
      ...opsProgram(pid, { jumlahPendaftar: 1 }),
      ...opsProgram(lain, { status: "terbit", berakhir: T(SEKARANG + 30 * HARI), jumlahPendaftar: 1 }),
      ...opsPeserta(pid, uid),
      [`program/${lain}/pendaftar/${uid}`, dokPendaftar(lain, uid)],
      [`program/${lain}/skor/${uid}`, { ...DASAR.skor, uid }],
      [`program/${lain}/absen/A_pu_1_${uid}`, { ...DASAR.absen, uid, programId: lain, pertemuanId: "A_pu_1" }],
      [`program/${lain}/pertemuan/A_pu_1/coba/${uid}`, { ...DASAR.coba, uid }],
    ]);
    await unggahFoto(pid, uid);
    await unggahFoto(lain, uid);

    const hasil = await jalankan();
    assert.deepEqual(hasil.dataDihapus, [pid]);
    assert.deepEqual(await jejakPeserta(pid, uid), { ...JEJAK_TIADA, keanggotaan: false });
    assert.equal(await ada(`program/${lain}/pendaftar/${uid}`), true, "pendaftaran di program lain utuh");
    assert.equal(await ada(`program/${lain}/skor/${uid}`), true, "skor di program lain utuh");
    assert.equal(await ada(`program/${lain}/absen/A_pu_1_${uid}`), true, "absen di program lain utuh");
    assert.equal(await ada(`program/${lain}/pertemuan/A_pu_1/coba/${uid}`), true, "coba di program lain utuh");
    assert.equal(await adaFoto(lain, uid), true, "foto di program lain utuh");
    assert.ok(await salinanAda(uid), "data profil tetap");
    assert.equal((await baca(`program/${lain}`)).jumlahPendaftar, 1);
  });

  test("batas tepat: 24 bulan persis menghapus data, satu milidetik sebelumnya tidak (rekaman sudah diturunkan di keduanya)", async () => {
    const tepat = Date.parse("2027-06-15T03:00:00.000Z"); // SEKARANG - 24 bulan kalender
    const [a, b] = ["ret-b-tepat", "ret-b-kurang"];
    await tulisBanyak([
      ...opsProgram(a, { berakhir: T(tepat) }),
      ...opsProgram(b, { berakhir: T(tepat + 1) }),
      ...opsPeserta(a, "uid-ret-b-tepat"),
      ...opsPeserta(b, "uid-ret-b-kurang"),
    ]);
    const hasil = await jalankan();
    assert.deepEqual(hasil, { diperiksa: 2, meetDihapus: [], rekamanDiturunkan: idUrut(a, b), dataDihapus: [a], galat: [] });
    assert.deepEqual(await jejakPeserta(a, "uid-ret-b-tepat"), JEJAK_TIADA);
    assert.deepEqual(await jejakPeserta(b, "uid-ret-b-kurang"), { ...JEJAK_ADA, foto: false }, "satu milidetik sebelum 24 bulan: data tetap");
    assert.equal((await baca(`program/${b}`)).dataDihapus, undefined);
    assert.deepEqual(await penghitung(b), [10, 10, 10]);
  });

  test("dataDihapus sudah terisi (mis. hapusPendaftarProgram lebih dulu): rekaman tetap diturunkan, data tidak dihapus lagi dan penanda tidak berubah", async () => {
    const pid = "ret-b-manual";
    const penandaAwal = T(BERAKHIR_25 + 10 * HARI);
    await tulisBanyak([...opsProgram(pid, { dataDihapus: penandaAwal, jumlahPendaftar: 3 }), ...opsPeserta(pid, "uid-ret-b-manual")]);
    const hasil = await jalankan();
    assert.deepEqual(hasil, { diperiksa: 1, meetDihapus: [], rekamanDiturunkan: [pid], dataDihapus: [], galat: [] });
    assert.equal((await baca(`program/${pid}`)).dataDihapus.toMillis(), penandaAwal.toMillis(), "penanda pertama dipertahankan");
    assert.deepEqual(await jejakPeserta(pid, "uid-ret-b-manual"), { ...JEJAK_ADA, foto: false }, "yang sudah ditandai selesai tidak dikerjakan ulang");
    assert.deepEqual(await penghitung(pid), [3, 10, 10]);
  });

  test("rekaman sudah diturunkan, data belum: hanya data yang dihapus", async () => {
    const pid = "ret-b-rekaman-lebih-dulu";
    await tulisBanyak([...opsProgram(pid, { rekamanDiturunkan: T(BERAKHIR_25 + 400 * HARI) }), ...opsPeserta(pid, "uid-ret-b-rld")]);
    const hasil = await jalankan();
    assert.deepEqual(hasil, { diperiksa: 1, meetDihapus: [], rekamanDiturunkan: [], dataDihapus: [pid], galat: [] });
    assert.deepEqual(await jejakPeserta(pid, "uid-ret-b-rld"), { ...JEJAK_TIADA, foto: false });
    for (const id of PERTEMUAN_BERLINK) assert.equal((await baca(`program/${pid}/pertemuan/${id}`)).linkRekaman, LINK[id], "penanda terisi: tautan tidak disentuh");
  });

  test("program tanpa peserta sama sekali: dataDihapus tetap terisi dan penghitung 0", async () => {
    await tulisBanyak(opsProgram("ret-b-kosong", {}, { pertemuan: false }));
    assert.deepEqual(await jalankan(), { diperiksa: 1, meetDihapus: [], rekamanDiturunkan: ["ret-b-kosong"], dataDihapus: ["ret-b-kosong"], galat: [] });
    assert.ok((await baca("program/ret-b-kosong")).dataDihapus);
    assert.deepEqual(await penghitung("ret-b-kosong"), [0, 0, 0]);
  });
});

// ---------------------------------------------------------------------------------------------
// Butir (b) untuk seminar
// ---------------------------------------------------------------------------------------------

/** Seminar contoh: selesai, tidak uji, pendaftarannya ditutup 25 bulan sebelum SEKARANG. */
const dokSeminar = (patch = {}) => ({ jenis: "seminar", judul: "Seminar Contoh", status: "selesai", uji: false, tutup: T(BERAKHIR_25), jumlahPendaftar: 2, ...patch });

/** Pendaftar seminar dengan semua yang bisa menempel padanya: pendaftar (beserta hadir), catatan internal, jawaban formulir, dan penunjuk Konsultasi Jurusan. */
const opsPendaftarSeminar = (pid, uid) => [
  [`program/${pid}/pendaftar/${uid}`, { ...dokPendaftar(pid, uid), jenis: "seminar", kelas: null, hadir: { pada: T(BERAKHIR_25), cara: "qr", olehUid: null } }],
  [`program/${pid}/catatanInternal/${uid}`, { ...DASAR.catatan, uid }],
  [`program/${pid}/jawaban/f_${uid}`, { uid, kabarId: "f", isian: { asal: { teks: "Jawaban contoh" } }, dikirim: T(BERAKHIR_25), diperbarui: T(BERAKHIR_25) }],
  [`konsultasiSeminar/${uid}`, { programId: pid, diperbarui: T(BERAKHIR_25) }],
];

describe("butir (b) seminar: data pendaftar dihapus 24 bulan setelah pendaftaran atau absennya ditutup (A-219)", () => {
  test("seminar 25 bulan: semua data pendaftarnya hilang; seminar yang belum 24 bulan dan data bimbel orang yang sama utuh", async () => {
    const [lama, baru, bimbel] = ["ret-m-lama", "ret-m-baru", "ret-m-bimbel"];
    const [a, b] = ["uid-ret-m-a", "uid-ret-m-b"];
    await tulisBanyak([
      [`program/${lama}`, dokSeminar()],
      // Pendaftarannya ditutup 25 bulan lalu, tetapi absennya baru ditutup 23 bulan lalu.
      [`program/${baru}`, dokSeminar({ absenSampai: T(BERAKHIR_23), absenDibuka: false, bukaKe: 1 })],
      ...opsProgram(bimbel, { status: "terbit", berakhir: T(SEKARANG + 30 * HARI), jumlahPendaftar: 1 }),
      ...opsPeserta(bimbel, a),
      ...opsPendaftarSeminar(lama, a),
      ...opsPendaftarSeminar(baru, a),
      ...opsPendaftarSeminar(lama, b),
      // Penunjuk `a` menunjuk seminar yang belum jatuh tempo (terakhir menang), penunjuk `b` seminar yang jatuh tempo.
      [`konsultasiSeminar/${a}`, { programId: baru, diperbarui: T(BERAKHIR_23) }],
      // Penunjuk milik orang yang sudah membatalkan pendaftarannya (tanpa pendaftar).
      ["konsultasiSeminar/uid-ret-m-batal", { programId: lama, diperbarui: T(BERAKHIR_25) }],
      [`pengguna/${b}`, { ...PROFIL, ...SALINAN_PROFIL }],
    ]);
    await Promise.all([unggahFoto(bimbel, a), unggahFoto(lama, a), unggahFoto(lama, b), unggahFoto(lama, "uid-ret-m-yatim"), unggahFoto(baru, a)]);
    const sebelum = await potretSemua();

    const hasil = await jalankan();
    assert.deepEqual(hasil, { diperiksa: 3, meetDihapus: [], rekamanDiturunkan: [], dataDihapus: [lama], galat: [] });

    for (const nama of ["pendaftar", "catatanInternal", "jawaban"]) assert.deepEqual(await koleksi(`program/${lama}/${nama}`), [], `${nama} seminar lama`);
    assert.equal(await jumlahFoto(lama), 0, "berkas jawaban pendaftaran ikut hilang, termasuk yang yatim");
    const program = await baca(`program/${lama}`);
    assert.ok(program.dataDihapus, "dataDihapus terisi");
    assert.equal(program.jumlahPendaftar, 0);
    assert.equal(program.rekamanDiturunkan, undefined, "seminar tidak punya rekaman");
    assert.equal("jumlahTentor" in program, false, "seminar tidak mendapat penghitung bimbel");
    assert.equal(program.status, "selesai", "status tidak berubah");

    // Yang berubah hanya milik seminar lama dan penunjuk yang menunjuknya.
    const berubah = selisih(sebelum, await potretSemua());
    const penunjukLama = [`konsultasiSeminar/${b}`, "konsultasiSeminar/uid-ret-m-batal"];
    const milikLama = (j) => j === `program/${lama}` || j.startsWith(`program/${lama}/`) || j.startsWith(`storage:foto/${lama}/`) || penunjukLama.includes(j);
    assert.deepEqual(berubah.filter((j) => !milikLama(j)), [], "tidak ada data lain yang tersentuh");
    for (const jalur of penunjukLama) assert.equal(await ada(jalur), false, `penunjuk ke seminar lama ikut hilang: ${jalur}`);
    assert.deepEqual(await jejakPeserta(bimbel, a), JEJAK_ADA, "keanggotaan dan data bimbel orang yang sama utuh");

    // Panggilan kedua tidak menulis apa pun.
    const potret = await potretSemua();
    assert.deepEqual(await jalankan(), { diperiksa: 3, meetDihapus: [], rekamanDiturunkan: [], dataDihapus: [], galat: [] });
    assert.deepEqual(await potretSemua(), potret);
  });

  test("seminar uji, sedang dihapus, dan tanpa tanggal akhir tidak disentuh walau sudah lama", async () => {
    const id = ["ret-m-uji", "ret-m-dihapus", "ret-m-kosong"];
    await tulisBanyak([
      [`program/${id[0]}`, dokSeminar({ uji: true, tutup: T(BERAKHIR_30) })],
      [`program/${id[1]}`, dokSeminar({ status: "dihapus", tutup: T(BERAKHIR_30) })],
      // `berakhir` bukan kolom seminar: tidak dipakai sebagai pengganti.
      [`program/${id[2]}`, dokSeminar({ tutup: null, berakhir: T(BERAKHIR_30) })],
      ...id.flatMap((pid, i) => opsPendaftarSeminar(pid, `uid-ret-m-lewat-${i}`)),
    ]);
    const sebelum = await potretSemua();
    assert.deepEqual(await jalankan(), { diperiksa: 3, meetDihapus: [], rekamanDiturunkan: [], dataDihapus: [], galat: [] });
    assert.deepEqual(await potretSemua(), sebelum);
  });
});

// ---------------------------------------------------------------------------------------------
// Program yang tidak disentuh
// ---------------------------------------------------------------------------------------------

describe("program yang tidak disentuh", () => {
  test("berakhir 11 bulan lalu: tidak ada yang berubah", async () => {
    const pid = "ret-n-11";
    await tulisBanyak([...opsProgram(pid, { berakhir: T(BERAKHIR_11), status: "terbit" }), ...opsPeserta(pid, "uid-ret-n-11")]);
    await unggahFoto(pid, "uid-ret-n-11");
    const sebelum = await potretSemua();
    assert.deepEqual(await jalankan(), { diperiksa: 1, meetDihapus: [], rekamanDiturunkan: [], dataDihapus: [], galat: [] });
    assert.deepEqual(await potretSemua(), sebelum, "seluruh Firestore dan Storage tidak berubah");
  });

  test("draf yang masih kosong tidak ditandai, jadi tanggal yang salah tahun bisa dibetulkan; draf yang menyimpan pendaftar tetap diproses (A-210)", async () => {
    const [kosong, seminar, ditolak] = ["ret-n-draf", "ret-n-draf-seminar", "ret-n-draf-ditolak"];
    const draf = { status: "draf", jumlahPendaftar: 0, jumlahTentor: 0, jumlahFasilitator: 0 };
    await tulisBanyak([
      ...opsProgram(kosong, draf),
      [`program/${seminar}`, dokSeminar({ status: "draf", jumlahPendaftar: 0 })],
      ...opsProgram(ditolak, draf),
      // Pendaftar yang ditolak tidak ikut dihitung penghitung, tetapi datanya ada.
      [`program/${ditolak}/pendaftar/uid-ret-n-ditolak`, dokPendaftar(ditolak, "uid-ret-n-ditolak", { status: "ditolak" })],
    ]);
    const sebelum = await potretSemua();
    assert.deepEqual(await jalankan(), { diperiksa: 3, meetDihapus: [], rekamanDiturunkan: [ditolak], dataDihapus: [ditolak], galat: [] });
    const sesudah = await potretSemua();
    assert.deepEqual(selisih(sebelum, sesudah).filter((j) => j !== `program/${ditolak}` && !j.startsWith(`program/${ditolak}/`)), [], "draf kosong tidak berubah sama sekali");
    assert.equal(await ada(`program/${ditolak}/pendaftar/uid-ret-n-ditolak`), false);

    assert.deepEqual(await jalankan({}, SEKARANG + HARI), { diperiksa: 3, meetDihapus: [], rekamanDiturunkan: [], dataDihapus: [], galat: [] });
    assert.deepEqual(await potretSemua(), sesudah, "hari berikutnya juga tidak ada yang ditulis");
  });

  test("program uji, program sedang dihapus, dan berakhir kosong atau tidak sah: tidak ada yang berubah walau sudah 30 bulan", async () => {
    await tulisBanyak([
      ...opsProgram("ret-n-uji", { uji: true, berakhir: T(BERAKHIR_30), status: "terbit" }),
      ...opsPeserta("ret-n-uji", "uid-ret-n-uji"),
      ...opsProgram("ret-n-dihapus", { status: "dihapus", berakhir: T(BERAKHIR_30) }),
      ...opsPeserta("ret-n-dihapus", "uid-ret-n-dihapus"),
      ...opsProgram("ret-n-kosong", { berakhir: null }),
      ...opsProgram("ret-n-tanpa-kolom", { berakhir: undefined }),
      ...opsProgram("ret-n-teks", { berakhir: "2027-05-15" }),
      ...opsProgram("ret-n-peta", { berakhir: { seconds: 1, nanoseconds: 0 } }),
      ...opsProgram("ret-n-nan", { berakhir: Number.NaN }),
    ]);
    await unggahFoto("ret-n-uji", "uid-ret-n-uji");
    await unggahFoto("ret-n-dihapus", "uid-ret-n-dihapus");
    const sebelum = await potretSemua();

    const hasil = await jalankan();
    // Ketujuh program diperiksa dan dilewati.
    assert.deepEqual(hasil, { diperiksa: 7, meetDihapus: [], rekamanDiturunkan: [], dataDihapus: [], galat: [] });
    assert.deepEqual(await potretSemua(), sebelum, "seluruh Firestore dan Storage tidak berubah");
  });
});

// ---------------------------------------------------------------------------------------------
// Idempoten
// ---------------------------------------------------------------------------------------------

describe("idempoten", () => {
  test("panggilan kedua dan ketiga tidak mengubah apa pun (potret seluruh Firestore dan Storage sama)", async () => {
    const [a, b, c, uji] = ["ret-i-a", "ret-i-b", "ret-i-c", "ret-i-uji"];
    await tulisBanyak([
      ...opsProgram(a, { berakhir: T(BERAKHIR_13) }),
      ...opsPeserta(a, "uid-ret-i-a"),
      ...opsProgram(b, { jumlahPendaftar: 3 }),
      ...opsPeserta(b, "uid-ret-i-b1"),
      ...opsPeserta(b, "uid-ret-i-b2"),
      ...opsStaf(b, "uid-ret-i-tentor", "tentor"),
      ...opsTimPengajar(b, "uid-ret-i-tentor", "uid-ret-i-fasil"),
      ...opsProgram(c, { berakhir: T(BERAKHIR_11), status: "terbit" }),
      ...opsProgram(uji, { uji: true }),
    ]);
    await unggahFotoSemua(a, ["uid-ret-i-a"]);
    await unggahFotoSemua(b, ["uid-ret-i-b1", "uid-ret-i-b2", "uid-ret-i-tentor"]);

    const pertama = await jalankan();
    assert.deepEqual(pertama, { diperiksa: 4, meetDihapus: [b], rekamanDiturunkan: [a, b], dataDihapus: [b], galat: [] });
    const potretPertama = await potretSemua();

    for (let i = 0; i < 2; i++) {
      assert.deepEqual(await jalankan(), { diperiksa: 4, meetDihapus: [], rekamanDiturunkan: [], dataDihapus: [], galat: [] }, `panggilan ke-${i + 2}`);
      assert.deepEqual(await potretSemua(), potretPertama, `panggilan ke-${i + 2} tidak mengubah apa pun`);
    }
  });

  test("jam mundur setelah penanda terisi: tidak mengulang dan tidak membatalkan apa pun", async () => {
    await tulisBanyak([...opsProgram("ret-i-mundur"), ...opsPeserta("ret-i-mundur", "uid-ret-i-mundur")]);
    assert.deepEqual((await jalankan()).dataDihapus, ["ret-i-mundur"]);
    const potret = await potretSemua();
    assert.deepEqual(await jalankan({}, BERAKHIR_25), { diperiksa: 1, meetDihapus: [], rekamanDiturunkan: [], dataDihapus: [], galat: [] });
    assert.deepEqual(await potretSemua(), potret);
  });
});

// ---------------------------------------------------------------------------------------------
// Galat: satu program gagal tidak menghentikan yang lain
// ---------------------------------------------------------------------------------------------

describe("galat per program", () => {
  test("Storage gagal untuk satu program: program lain selesai, galat dikumpulkan tanpa data pribadi, besok dilanjutkan", async () => {
    const [a, gagal, c] = ["ret-g-1-ok", "ret-g-2-gagal", "ret-g-3-ok"];
    await tulisBanyak([
      ...opsProgram(a, { jumlahPendaftar: 1 }),
      ...opsPeserta(a, "uid-ret-g-1"),
      ...opsProgram(gagal, { jumlahPendaftar: 2 }),
      ...opsPeserta(gagal, "uid-ret-g-2a"),
      ...opsPeserta(gagal, "uid-ret-g-2b"),
      ...opsProgram(c, { jumlahPendaftar: 1 }),
      ...opsPeserta(c, "uid-ret-g-3"),
    ]);
    await unggahFoto(a, "uid-ret-g-1");
    await unggahFotoSemua(gagal, ["uid-ret-g-2a", "uid-ret-g-2b"]);
    await unggahFoto(c, "uid-ret-g-3");

    const hasil = await jalankan({ bucket: bucketGagal(gagal) });
    assert.equal(hasil.diperiksa, 3);
    assert.deepEqual(hasil.rekamanDiturunkan, [a, gagal, c], "butir (a) tidak memakai Storage: ketiganya selesai");
    assert.deepEqual(hasil.dataDihapus, [a, c], "program yang gagal tidak dicatat selesai");
    assert.deepEqual(hasil.galat, [{ programId: gagal, pesan: "Gagal menghapus data peserta (kode 503)." }]);
    // Tanpa data pribadi: tidak ada uid, jalur, atau teks pesan asli di hasil.
    const teks = JSON.stringify(hasil);
    assert.ok(!teks.includes("uid"), `hasil memuat uid: ${teks}`);
    assert.ok(!teks.includes(RAHASIA));
    assert.ok(!teks.includes("foto/"));

    for (const [pid, uid] of [[a, "uid-ret-g-1"], [c, "uid-ret-g-3"]]) {
      assert.deepEqual(await jejakPeserta(pid, uid), JEJAK_TIADA, `${pid} selesai`);
      assert.ok((await baca(`program/${pid}`)).dataDihapus, `${pid} bertanda`);
    }
    // Program yang gagal: tidak bertanda, foto masih ada (langkah terakhir yang gagal), jadi besok dikerjakan lagi.
    const programGagal = await baca(`program/${gagal}`);
    assert.equal(programGagal.dataDihapus, undefined, "dataDihapus kosong: retensi mencoba lagi besok");
    assert.ok(programGagal.rekamanDiturunkan);
    assert.equal(await jumlahFoto(gagal), 2);

    // Besok (Storage pulih): melanjutkan program yang gagal saja.
    const lanjut = await jalankan();
    assert.deepEqual(lanjut, { diperiksa: 3, meetDihapus: [], rekamanDiturunkan: [], dataDihapus: [gagal], galat: [] });
    assert.ok((await baca(`program/${gagal}`)).dataDihapus);
    assert.equal(await jumlahFoto(gagal), 0);
    for (const uid of ["uid-ret-g-2a", "uid-ret-g-2b"]) assert.deepEqual(await jejakPeserta(gagal, uid), JEJAK_TIADA);
    assert.deepEqual(await penghitung(gagal), [0, 0, 0]);
  });

  test("beberapa program gagal sekaligus: semua galat dikumpulkan berurutan dengan kodenya masing-masing, yang sehat tetap selesai", async () => {
    const id = ["ret-g2-a", "ret-g2-b", "ret-g2-c"];
    await tulisBanyak(id.flatMap((pid, i) => [...opsProgram(pid), ...opsPeserta(pid, `uid-ret-g2-${i}`)]));
    await unggahFotoSemua(id[0], ["uid-ret-g2-0"]);
    const hasil = await jalankan({ bucket: bucketGagal({ [id[0]]: "unavailable", [id[1]]: 503 }) });
    assert.equal(hasil.diperiksa, 3);
    assert.deepEqual(hasil.rekamanDiturunkan, id);
    assert.deepEqual(hasil.dataDihapus, [id[2]]);
    assert.deepEqual(hasil.galat, [
      { programId: id[0], pesan: "Gagal menghapus data peserta (kode unavailable)." },
      { programId: id[1], pesan: "Gagal menghapus data peserta (kode 503)." },
    ]);
    assert.ok(!JSON.stringify(hasil).includes(RAHASIA));
    assert.equal((await baca(`program/${id[0]}`)).dataDihapus, undefined);
    assert.equal((await baca(`program/${id[1]}`)).dataDihapus, undefined);
  });

  test("butir (a) gagal tidak menghentikan butir (b) program yang sama; keduanya dilaporkan terpisah", async () => {
    const pid = "ret-g-ab";
    // Tanpa pertemuan: satu-satunya transaksi butir (a) adalah transaksi akhir penanda. Transaksi pertama digagalkan.
    await tulisBanyak([...opsProgram(pid, { jumlahPendaftar: 1 }, { pertemuan: false }), ...opsPeserta(pid, "uid-ret-g-ab")]);
    await unggahFoto(pid, "uid-ret-g-ab");
    const hasil = await R.jalankanRetensi(dbTransaksiGagal({ gagalKe: 1 }), SEKARANG, { bucket });
    assert.deepEqual(hasil, {
      diperiksa: 1,
      meetDihapus: [],
      rekamanDiturunkan: [],
      dataDihapus: [pid],
      galat: [{ programId: pid, pesan: "Gagal menurunkan rekaman (kode 14)." }],
    });
    assert.ok(!JSON.stringify(hasil).includes(RAHASIA));
    assert.deepEqual(await jejakPeserta(pid, "uid-ret-g-ab"), JEJAK_TIADA, "butir (b) tetap berjalan");
    assert.equal((await baca(`program/${pid}`)).rekamanDiturunkan, undefined, "penanda rekaman kosong: dicoba lagi besok");
    assert.ok((await baca(`program/${pid}`)).dataDihapus);

    assert.deepEqual(await jalankan(), { diperiksa: 1, meetDihapus: [], rekamanDiturunkan: [pid], dataDihapus: [], galat: [] }, "besok: hanya butir (a) yang tersisa");
  });

  test("program dihapus di tengah proses (dokumen hilang): dilewati, bukan galat", async () => {
    const pid = "ret-g-hilang";
    await tulisBanyak([...opsProgram(pid), ...opsPeserta(pid, "uid-ret-g-hilang")]);
    const hasil = await jalankan({ bucket: bucketGagal(pid, { sebelum: () => dbA.doc(`program/${pid}`).delete() }) });
    assert.deepEqual(hasil, { diperiksa: 1, meetDihapus: [], rekamanDiturunkan: [pid], dataDihapus: [], galat: [] });
    assert.equal(await ada(`program/${pid}`), false);
  });

  test("program ditandai dihapus di tengah butir (a): dilewati, bukan galat; isinya diurus hapusProgram", async () => {
    const pid = "ret-g-menghapus";
    await tulisBanyak([...opsProgram(pid), ...opsPeserta(pid, "uid-ret-g-menghapus")]);
    const db = dbTransaksiGagal({ sebelum: (nomor) => (nomor === 1 ? dbA.doc(`program/${pid}`).update({ status: "dihapus" }) : undefined) });
    const hasil = await R.jalankanRetensi(db, SEKARANG, { bucket });
    assert.deepEqual(hasil, { diperiksa: 1, meetDihapus: [], rekamanDiturunkan: [], dataDihapus: [], galat: [] });
    const program = await baca(`program/${pid}`);
    assert.equal(program.status, "dihapus");
    assert.equal(program.rekamanDiturunkan, undefined);
    assert.equal(program.dataDihapus, undefined, "butir (b) tidak dijalankan pada program yang sedang dihapus");
  });

  test("dokumen rusak (tipe salah, kolom hilang, kosong) tidak menggagalkan retensi: yang bisa dijangkau terhapus tanpa galat", async () => {
    const pid = "ret-g-rusak";
    await tulisBanyak([
      ...opsProgram(pid, { jumlahPendaftar: "banyak", jumlahTentor: null }),
      ...opsPeserta(pid, "uid-ret-rusak-sehat"),
      [`program/${pid}/pendaftar/uid-ret-rusak-1`, {}],
      [`program/${pid}/pendaftar/uid-ret-rusak-2`, { uid: 5, peran: 123, status: ["x"], fotoPath: null, data: "bukan peta" }],
      [`program/${pid}/catatanInternal/uid-ret-rusak-3`, { teks: 42 }],
      ["keanggotaan/uid-ret-rusak-4", { programId: pid }],
      [`program/${pid}/skor/uid-ret-rusak-5`, { poin: "banyak" }],
      [`program/${pid}/absen/A_pu_1_uid-ret-rusak-6`, { uid: "uid-ret-rusak-6" }],
      [`program/${pid}/abstrak/A_pu_1_uid-ret-rusak-7`, { uid: "uid-ret-rusak-7", teks: null }],
      [`program/${pid}/koreksi/k-uid-ret-rusak-8`, { uid: "uid-ret-rusak-8", olehUid: 99 }],
      [`program/${pid}/pertemuan/A_pu_2/coba/uid-ret-rusak-9`, { gagalBeruntun: "dua" }],
      [`program/${pid}/pertemuan/B_pu_1`, { linkRekaman: 123 }],
      [`program/${pid}/pertemuan/C_pu_1`, { linkRekaman: null }],
      [`program/${pid}/pertemuan/D_pu_1`, {}],
    ]);
    await unggahFoto(pid, "uid-ret-rusak-sehat");

    const hasil = await jalankan();
    assert.deepEqual(hasil, { diperiksa: 1, meetDihapus: [], rekamanDiturunkan: [pid], dataDihapus: [pid], galat: [] });
    for (const nama of ["pendaftar", "catatanInternal", "skor", "absen", "abstrak", "koreksi"]) {
      assert.equal((await koleksi(`program/${pid}/${nama}`)).length, 0, `tidak ada ${nama} tersisa`);
    }
    assert.equal((await koleksi("keanggotaan")).filter((d) => d.programId === pid).length, 0);
    assert.equal((await koleksi(`program/${pid}/pertemuan/A_pu_2/coba`)).length, 0);
    assert.equal(await jumlahFoto(pid), 0);
    assert.equal((await baca(`program/${pid}/pertemuan/B_pu_1`)).linkRekaman, "", "tautan bertipe salah dianggap berisi dan dikosongkan");
    assert.equal((await baca(`program/${pid}/pertemuan/C_pu_1`)).linkRekaman, null, "kolom null tidak disentuh");
    assert.deepEqual(await baca(`program/${pid}/pertemuan/D_pu_1`), {}, "dokumen kosong tidak disentuh");
    assert.deepEqual(await penghitung(pid), [0, 0, 0], "penghitung bertipe salah diatur ulang ke 0");
    assert.ok((await baca(`program/${pid}`)).dataDihapus);
  });

  test("pesanGalat: hanya langkah dan kode yang aman; teks pesan asli tidak pernah ikut", () => {
    assert.equal(R.pesanGalat("menurunkan rekaman", Object.assign(new Error("jalur foto/p/uid-1/formal"), { code: 14 })), "Gagal menurunkan rekaman (kode 14).");
    assert.equal(R.pesanGalat("menghapus data peserta", Object.assign(new Error("x"), { code: "not-found" })), "Gagal menghapus data peserta (kode not-found).");
    assert.equal(R.pesanGalat("menghapus data peserta", Object.assign(new Error("x"), { code: "ECONNRESET" })), "Gagal menghapus data peserta (kode ECONNRESET).");
    for (const galat of [new Error("uid-rahasia"), "teks uid", null, undefined, 5, { code: "ada spasi dan uid" }, { code: "a".repeat(41) }, { code: 1.5 }, { code: {} }, { code: "" }]) {
      assert.equal(R.pesanGalat("menurunkan rekaman", galat), "Gagal menurunkan rekaman.", String(JSON.stringify(galat)));
    }
  });
});

// ---------------------------------------------------------------------------------------------
// Halaman query
// ---------------------------------------------------------------------------------------------

describe("halaman query program", () => {
  test("ukuran halaman kecil: semua program dibaca tepat sekali, termasuk di batas halaman; ukuran tidak sah memakai bawaan", async () => {
    // 9 program bimbel: yang bernomor ganjil sudah 13 bulan, yang genap 11 bulan.
    const id = Array.from({ length: 9 }, (_, i) => `ret-h-${i + 1}`);
    await tulisBanyak(id.flatMap((pid, i) => opsProgram(pid, { berakhir: T(i % 2 === 0 ? BERAKHIR_13 : BERAKHIR_11) }, { pertemuan: false })));
    assert.equal(R.HALAMAN_PROGRAM, 200);

    const pertama = await jalankan({ ukuranHalaman: 4 });
    assert.deepEqual(pertama, { diperiksa: 9, meetDihapus: [], rekamanDiturunkan: idUrut(id[0], id[2], id[4], id[6], id[8]), dataDihapus: [], galat: [] });
    for (const ukuran of [1, 2, 3, 4, 8, 9, 10, 200, 1000, 0, -1, 1.5, Number.NaN, "4", null]) {
      assert.deepEqual(await jalankan({ ukuranHalaman: ukuran }), { diperiksa: 9, meetDihapus: [], rekamanDiturunkan: [], dataDihapus: [], galat: [] }, `ukuran ${String(ukuran)}`);
    }
  });

  test("program yang jatuh tempo di halaman berikutnya tetap ditemukan (ukuran halaman 1)", async () => {
    const id = ["ret-h2-a", "ret-h2-b", "ret-h2-c"];
    await tulisBanyak([...opsProgram(id[0], { berakhir: T(BERAKHIR_11) }), ...opsProgram(id[1], { berakhir: T(BERAKHIR_11) }), ...opsProgram(id[2], { berakhir: T(BERAKHIR_25) })]);
    assert.deepEqual(await jalankan({ ukuranHalaman: 1 }), { diperiksa: 3, meetDihapus: [], rekamanDiturunkan: [id[2]], dataDihapus: [id[2]], galat: [] });
  });

  test("bimbel dan seminar bercampur: tiap program dibaca tepat sekali pada ukuran halaman apa pun; jenis lain tidak dibaca", async () => {
    // Id berselang-seling supaya batas halaman jatuh di antara dua jenis.
    const id = Array.from({ length: 7 }, (_, i) => `ret-h3-${i + 1}`);
    const jatuhTempo = id.filter((_, i) => i % 2 === 1);
    await tulisBanyak([
      ...id.flatMap((pid, i) => (i % 2 === 0 ? opsProgram(pid, { berakhir: T(BERAKHIR_11) }, { pertemuan: false }) : [[`program/${pid}`, dokSeminar()]])),
      ["program/ret-h3-lain", { jenis: "lomba", status: "selesai", tutup: T(BERAKHIR_30), berakhir: T(BERAKHIR_30) }],
    ]);
    assert.deepEqual(await jalankan({ ukuranHalaman: 2 }), { diperiksa: 7, meetDihapus: [], rekamanDiturunkan: [], dataDihapus: jatuhTempo, galat: [] });
    for (const ukuran of [1, 3, 6, 7, 8]) assert.equal((await jalankan({ ukuranHalaman: ukuran })).diperiksa, 7, `ukuran ${ukuran}`);
  });

  test("tanpa program sama sekali: hasil kosong", async () => {
    assert.deepEqual(await jalankan(), { diperiksa: 0, meetDihapus: [], rekamanDiturunkan: [], dataDihapus: [], galat: [] });
  });
});

// ---------------------------------------------------------------------------------------------
// Redteam: tidak ada jejak setelah retensi
// ---------------------------------------------------------------------------------------------

describe("redteam: tidak ada jejak peserta setelah retensi", () => {
  test("redteam: tidak ada jejak uid peserta sesudah retensi (kecuali jejak pelaku yang diizinkan, profil milik pengguna, dan data tryoutnya)", async () => {
    const pid = "ret-r-25";
    const peserta = ["uid-ret-r-p1", "uid-ret-r-p2", "uid-ret-r-p3"];
    const [tentor, fasil] = ["uid-ret-r-tentor", "uid-ret-r-fasil"];
    await tulisBanyak([
      ...opsProgram(pid, { jumlahPendaftar: 3, jumlahTentor: 1, jumlahFasilitator: 1 }),
      ...peserta.flatMap((uid) => [...opsPeserta(pid, uid), ...opsTryout(uid)]),
      // Pratinjau skornya menyalin nama dan sekolah peserta, jadi ikut terhapus bersama data pendaftar; tryout program lain tidak.
      ["ujian/ret-ujian", { judul: "Tryout 1", programId: pid }],
      ["ujian/ret-ujian/olahan/skor", { versi: "v1", keadaan: "terbit", skor: peserta.map((uid) => ({ uid, nama: "Adik Pejuang", asal: "SMAN 1" })) }],
      ["ujian/ret-ujian-lain", { judul: "Tryout lain", programId: "program-lain" }],
      ["ujian/ret-ujian-lain/olahan/skor", { versi: "v1", keadaan: "terbit", skor: [{ uid: "uid-ret-r-lain", nama: "Orang Lain" }] }],
      ...opsStaf(pid, tentor, "tentor"),
      ...opsStaf(pid, fasil, "fasilitator"),
      ...opsTimPengajar(pid, tentor, fasil),
      // Tentor tercatat sebagai pelaku di absen dan abstrak peserta, dan sebagai pengubah satu pertemuan.
      [`program/${pid}/absen/A_pu_2_uid-ret-r-p1`, { ...DASAR.absen, uid: "uid-ret-r-p1", programId: pid, pertemuanId: "A_pu_2", bonusOlehUid: tentor, manualOlehUid: tentor }],
      [`program/${pid}/pertemuan/B_pk_3`, dokPertemuan("B_pk_3", { diperbaruiOleh: tentor })],
    ]);
    await unggahFotoSemua(pid, [...peserta, tentor, fasil]);

    const indeksSebelum = await indeksJejak();
    for (const uid of [...peserta, tentor, fasil]) {
      assert.ok(cariJejak(indeksSebelum, uid).length >= 6, `prasyarat: pemindai menemukan jejak ${uid} sebelum retensi`);
    }
    assert.ok(cariJejak(indeksSebelum, peserta[0]).some((h) => h.jalur.startsWith("foto/")), "pemindai menjangkau Storage");

    const hasil = await jalankan();
    assert.deepEqual(hasil, { diperiksa: 1, meetDihapus: [pid], rekamanDiturunkan: [pid], dataDihapus: [pid], galat: [] });

    assert.equal(await ada("ujian/ret-ujian/olahan/skor"), false, "pratinjau skor terhapus");
    assert.ok(await ada("ujian/ret-ujian"), "tryoutnya sendiri tetap");
    assert.ok(await ada("ujian/ret-ujian-lain/olahan/skor"), "pratinjau tryout program lain tetap");

    const indeks = await indeksJejak();
    // Peserta: hanya profil dan data tryout milik pengguna (akun tetap ada; bagian 12) dan kolom pelaku daftar putih yang boleh tersisa.
    for (const uid of peserta) {
      const tambahan = [
        { pola: new RegExp(`^pengguna/${uid}$`), kolom: "(id)" },
        { pola: new RegExp(`^sesi/ret-ujian_${uid}$`), kolom: "(id)" },
        { pola: new RegExp(`^sesi/ret-ujian_${uid}$`), kolom: "uid" },
        { pola: new RegExp(`^sesi/ret-ujian_${uid}/pengerjaan/twk$`), kolom: "(id)" },
        { pola: new RegExp(`^sesi/ret-ujian_${uid}/pengerjaan/twk$`), kolom: "uid" },
      ];
      for (const [jalur] of opsTryout(uid)) assert.ok(await ada(jalur), `${jalur}: data tryout tetap sampai akun dihapus`);
      const liar = cariJejak(indeks, uid).filter((h) => !diizinkan(h, tambahan));
      assert.deepEqual(liar, [], `uid ${uid} masih tersisa: ${JSON.stringify(liar)}`);
      assert.ok(await salinanAda(uid), "A-148: data pendaftaran di profil tetap sampai akun dihapus");
      assert.equal((await baca(`pengguna/${uid}`)).nama, "Adik Pejuang", "isian profil milik pengguna tetap");
    }
    // Staf: pendaftar, keanggotaan, foto, nama di slot, dan tautan Meet hilang; profil, materi, dan bank soal tetap
    // (kontrak 8.11, A-77, A-219); `pertemuan.diperbaruiOleh` pada pertemuan yang tautannya diturunkan dikosongkan.
    const jalurTentor = cariJejak(indeks, tentor).map((h) => h.jalur);
    assert.deepEqual(
      [...new Set(jalurTentor)].sort(),
      [`bank_soal/ret-soal-${pid}`, `pengguna/${tentor}`, `program/${pid}/materi/A_pu_1_1`].sort(),
      "jejak tentor yang tersisa hanya di tempat yang sengaja tidak disentuh",
    );
    const jalurFasil = cariJejak(indeks, fasil).map((h) => h.jalur);
    assert.deepEqual([...new Set(jalurFasil)], [`pengguna/${fasil}`]);
    assert.equal((await baca(`program/${pid}/pertemuan/B_pk_3`)).diperbaruiOleh, null, "pelaku di pertemuan yang diubah retensi dikosongkan");
    assert.ok(await salinanAda(tentor), "data profil tentor tetap");
    assert.ok(await salinanAda(fasil), "data profil fasilitator tetap");
  });
});

// ---------------------------------------------------------------------------------------------
// Pengendali terjadwal
// ---------------------------------------------------------------------------------------------

describe("pengendali terjadwal", () => {
  /** Pencatat tiruan: menyimpan semua panggilan log. */
  const perekam = () => {
    const catatan = [];
    return { catatan, log: { info: (pesan, data) => catatan.push({ aras: "info", pesan, data }), error: (pesan, data) => catatan.push({ aras: "error", pesan, data }) } };
  };

  test("semua program berhasil: mengembalikan hasil, tidak melempar, mencatat ringkasan berisi jumlah dan id program saja", async () => {
    await tulisBanyak([
      ...opsProgram("ret-c-a"),
      ...opsPeserta("ret-c-a", "uid-ret-c-a"),
      ...opsProgram("ret-c-b", { berakhir: T(BERAKHIR_13) }),
      ["program/ret-c-b/meet/A_pu_1", { ...DASAR.meet, diperbaruiOleh: "uid-ret-c-fasil" }],
    ]);
    await unggahFoto("ret-c-a", "uid-ret-c-a");
    const { catatan, log } = perekam();
    const hasil = await P.pengendali({ db: dbA, sekarangMs: SEKARANG, bucket, log });
    assert.deepEqual(hasil, { diperiksa: 2, meetDihapus: ["ret-c-b"], rekamanDiturunkan: ["ret-c-a", "ret-c-b"], dataDihapus: ["ret-c-a"], galat: [] });
    assert.equal(catatan.length, 1);
    assert.deepEqual(catatan[0], {
      aras: "info",
      pesan: "retensi: selesai",
      data: { diperiksa: 2, meetDihapus: ["ret-c-b"], rekamanDiturunkan: ["ret-c-a", "ret-c-b"], dataDihapus: ["ret-c-a"], penandaAkun: 0, galat: 0 },
    });
    const teks = JSON.stringify(catatan);
    assert.ok(!teks.includes("uid"), "log tidak memuat uid");
    assert.ok(!teks.includes("contoh.id") && !teks.includes("Adik") && !teks.includes("Siti"), "log tidak memuat nama atau email");
  });

  test("ada program gagal: program lain tetap diproses, galat dilempar (supaya muncul di pemantauan) tanpa data pribadi", async () => {
    await tulisBanyak([
      ...opsProgram("ret-c-ok"),
      ...opsPeserta("ret-c-ok", "uid-ret-c-ok"),
      ...opsProgram("ret-c-gagal"),
      ...opsPeserta("ret-c-gagal", "uid-ret-c-gagal"),
    ]);
    await unggahFoto("ret-c-gagal", "uid-ret-c-gagal");
    const { catatan, log } = perekam();
    await assert.rejects(
      P.pengendali({ db: dbA, sekarangMs: SEKARANG, bucket: bucketGagal("ret-c-gagal"), log }),
      (galat) => {
        assert.ok(galat instanceof Error);
        assert.equal(galat.message, "Retensi gagal untuk 1 program: ret-c-gagal.");
        assert.ok(!galat.message.includes("uid") && !galat.message.includes(RAHASIA));
        assert.ok(!String(galat.stack).includes(RAHASIA), "tumpukan galat tidak membawa pesan asli");
        return true;
      },
    );
    assert.ok((await baca("program/ret-c-ok")).dataDihapus, "program yang sehat tetap selesai");
    assert.equal((await baca("program/ret-c-gagal")).dataDihapus, undefined);

    assert.deepEqual(
      catatan.map((c) => [c.aras, c.pesan]),
      [["info", "retensi: selesai"], ["error", "retensi: sebagian program gagal diproses"]],
    );
    assert.deepEqual(catatan[0].data, { diperiksa: 2, meetDihapus: [], rekamanDiturunkan: ["ret-c-gagal", "ret-c-ok"], dataDihapus: ["ret-c-ok"], penandaAkun: 0, galat: 1 });
    assert.deepEqual(catatan[1].data, { galat: [{ programId: "ret-c-gagal", pesan: "Gagal menghapus data peserta (kode 503)." }] });
    const teks = JSON.stringify(catatan);
    assert.ok(!teks.includes("uid") && !teks.includes(RAHASIA) && !teks.includes("contoh.id"), "log tidak memuat uid, pesan asli, atau email");
  });

  test("dua program gagal: pesan galat menyebut keduanya, urut id", async () => {
    await tulisBanyak([
      ...opsProgram("ret-c2-a", {}, { pertemuan: false }),
      ...opsPeserta("ret-c2-a", "uid-ret-c2-a"),
      ...opsProgram("ret-c2-b", {}, { pertemuan: false }),
      ...opsProgram("ret-c2-c", {}, { pertemuan: false }),
    ]);
    const { catatan, log } = perekam();
    await assert.rejects(
      P.pengendali({ db: dbA, sekarangMs: SEKARANG, bucket: bucketGagal({ "ret-c2-a": 503, "ret-c2-c": 503 }), log }),
      (galat) => galat.message === "Retensi gagal untuk 2 program: ret-c2-a, ret-c2-c.",
    );
    assert.equal(catatan[1].data.galat.length, 2);
    assert.ok((await baca("program/ret-c2-b")).dataDihapus, "program yang sehat selesai");
  });

  test("satu program gagal di kedua butir: id disebut sekali, kedua galat dicatat", async () => {
    // Tanpa pertemuan: transaksi pertama adalah transaksi akhir butir (a); foto gagal di butir (b).
    await tulisBanyak([...opsProgram("ret-c3", {}, { pertemuan: false }), ...opsPeserta("ret-c3", "uid-ret-c3")]);
    const { catatan, log } = perekam();
    await assert.rejects(
      P.pengendali({ db: dbTransaksiGagal({ gagalKe: 1 }), sekarangMs: SEKARANG, bucket: bucketGagal("ret-c3"), log }),
      (galat) => galat.message === "Retensi gagal untuk 1 program: ret-c3.",
    );
    assert.deepEqual(catatan[1].data.galat, [
      { programId: "ret-c3", pesan: "Gagal menurunkan rekaman (kode 14)." },
      { programId: "ret-c3", pesan: "Gagal menghapus data peserta (kode 503)." },
    ]);
    assert.ok(!JSON.stringify(catatan).includes(RAHASIA));
  });

  test("penanda akun terhapus yang berumur 1 hari atau lebih disapu, yang lebih baru tetap; log hanya jumlahnya (A-219)", async () => {
    await tulisBanyak([
      ["akunDihapus/uid-ret-c-dua-hari", { pada: T(SEKARANG - 2 * HARI) }],
      ["akunDihapus/uid-ret-c-sehari", { pada: T(SEKARANG - HARI) }],
      ["akunDihapus/uid-ret-c-sejam", { pada: T(SEKARANG - HARI / 24) }],
    ]);
    const { catatan, log } = perekam();
    await P.pengendali({ db: dbA, sekarangMs: SEKARANG, bucket, log });
    assert.deepEqual((await koleksi("akunDihapus")).map((d) => d.id), ["uid-ret-c-sejam"]);
    assert.deepEqual(catatan.map((c) => c.data), [{ diperiksa: 0, meetDihapus: [], rekamanDiturunkan: [], dataDihapus: [], penandaAkun: 2, galat: 0 }]);
  });

  test("sapuan penanda akun yang gagal dicatat sebagai galat tanpa pesan asli, dan tidak membatalkan hasil program", async () => {
    await tulisBanyak([...opsProgram("ret-c4", { berakhir: T(BERAKHIR_13) }), ["akunDihapus/uid-ret-c4", { pada: T(SEKARANG - 2 * HARI) }]]);
    const db = new Proxy(dbA, {
      get(target, prop) {
        if (prop === "collection") {
          return (nama) => {
            if (nama === "akunDihapus") throw Object.assign(new Error(`kueri gagal untuk ${RAHASIA}`), { code: 14 });
            return target.collection(nama);
          };
        }
        const nilai = Reflect.get(target, prop, target);
        return typeof nilai === "function" ? nilai.bind(target) : nilai;
      },
    });
    const { catatan, log } = perekam();
    assert.deepEqual((await P.pengendali({ db, sekarangMs: SEKARANG, bucket, log })).rekamanDiturunkan, ["ret-c4"]);
    assert.deepEqual(
      catatan.map((c) => [c.aras, c.pesan]),
      [["error", "retensi: penanda akun terhapus gagal disapu"], ["info", "retensi: selesai"]],
    );
    assert.deepEqual(catatan[0].data, { kode: "14" });
    assert.ok(!JSON.stringify(catatan).includes(RAHASIA));
  });
});

// ---------------------------------------------------------------------------------------------
// Skala
// ---------------------------------------------------------------------------------------------

describe("skala", () => {
  test("30 program (campuran) selesai dalam waktu wajar dan hasilnya tepat", { timeout: 600_000 }, async (t) => {
    const nomor = (n) => String(n).padStart(2, "0");
    const hanyaRekaman = Array.from({ length: 10 }, (_, i) => `ret-s-a${nomor(i)}`);
    const rekamanDanData = Array.from({ length: 10 }, (_, i) => `ret-s-b${nomor(i)}`);
    const belumWaktunya = Array.from({ length: 5 }, (_, i) => `ret-s-c${nomor(i)}`);
    const uji = Array.from({ length: 3 }, (_, i) => `ret-s-u${nomor(i)}`);
    const seminar = Array.from({ length: 2 }, (_, i) => `ret-s-z${nomor(i)}`);

    const ops = [];
    const foto = [];
    for (const pid of hanyaRekaman) {
      ops.push(...opsProgram(pid, { berakhir: T(BERAKHIR_13) }), ...opsPeserta(pid, `uid-${pid}`));
    }
    for (const pid of rekamanDanData) {
      ops.push(...opsProgram(pid, { jumlahPendaftar: 2 }), ...opsPeserta(pid, `uid-${pid}-1`), ...opsPeserta(pid, `uid-${pid}-2`));
      foto.push(unggahFoto(pid, `uid-${pid}-1`), unggahFoto(pid, `uid-${pid}-2`));
    }
    for (const pid of belumWaktunya) ops.push(...opsProgram(pid, { berakhir: T(BERAKHIR_11), status: "terbit" }), ...opsPeserta(pid, `uid-${pid}`));
    for (const pid of uji) ops.push(...opsProgram(pid, { uji: true, berakhir: T(BERAKHIR_30) }), ...opsPeserta(pid, `uid-${pid}`));
    for (const pid of seminar) {
      ops.push([`program/${pid}`, { jenis: "seminar", judul: "Seminar", status: "selesai", uji: false, berakhir: T(BERAKHIR_30), tutup: T(BERAKHIR_30), jumlahPendaftar: 1 }]);
    }
    await tulisBanyak(ops);
    await Promise.all(foto);

    const mulai = performance.now();
    const hasil = await jalankan();
    const detik = (performance.now() - mulai) / 1000;
    t.diagnostic(`30 program diproses dalam ${detik.toFixed(1)} detik`);

    assert.deepEqual(hasil, {
      diperiksa: 30,
      meetDihapus: [],
      rekamanDiturunkan: idUrut(...hanyaRekaman, ...rekamanDanData),
      dataDihapus: idUrut(...rekamanDanData, ...seminar),
      galat: [],
    });
    assert.ok(detik < 180, `30 program harus selesai dalam waktu wajar, bukan ${detik.toFixed(1)} detik`);

    for (const pid of hanyaRekaman) {
      assert.equal((await baca(`program/${pid}/pertemuan/A_pu_1`)).linkRekaman, "", pid);
      assert.deepEqual(await jejakPeserta(pid, `uid-${pid}`), { ...JEJAK_ADA, foto: false }, `data ${pid} tetap`);
    }
    for (const pid of rekamanDanData) {
      assert.deepEqual(await jejakPeserta(pid, `uid-${pid}-1`), JEJAK_TIADA, pid);
      assert.deepEqual(await jejakPeserta(pid, `uid-${pid}-2`), JEJAK_TIADA, pid);
      assert.deepEqual(await penghitung(pid), [0, 0, 0], pid);
      assert.ok((await baca(`program/${pid}`)).dataDihapus, pid);
    }
    for (const pid of [...belumWaktunya, ...uji]) {
      assert.deepEqual(await jejakPeserta(pid, `uid-${pid}`), { ...JEJAK_ADA, foto: false }, `${pid} tidak disentuh`);
      assert.equal((await baca(`program/${pid}/pertemuan/A_pu_1`)).linkRekaman, LINK.A_pu_1, `${pid} rekaman tetap`);
    }
    assert.equal((await koleksi("program")).filter((d) => d.dataDihapus !== undefined).length, 12);
    assert.equal((await koleksi("program")).filter((d) => d.rekamanDiturunkan !== undefined).length, 20);

    // Ulang: tidak ada yang tersisa.
    assert.deepEqual(await jalankan(), { diperiksa: 30, meetDihapus: [], rekamanDiturunkan: [], dataDihapus: [], galat: [] });
  });
});
