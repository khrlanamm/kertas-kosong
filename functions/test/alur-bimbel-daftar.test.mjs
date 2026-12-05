// Tes alur pendaftaran program (kontrak 8.1, 8.2, 8.9): daftarProgram, batalDaftarProgram, ambilFoto.
// Butuh emulator Auth, Firestore, Functions, dan Storage. Jalankan lewat `npm run test:emulator`.
// Semua tanggal relatif terhadap Date.now() (fungsi di emulator memakai jam nyata); program contoh fixture berfase
// 2027 hanya dipakai sebagai dasar isi, jendela pendaftarannya diganti.
import assert from "node:assert/strict";
import { after, before, describe, test } from "node:test";
import { deleteApp, initializeApp as inisialisasiAdmin } from "firebase-admin/app";
import { getStorage } from "firebase-admin/storage";
import { getFirestore as firestoreAdmin } from "firebase-admin/firestore";
import { createUserWithEmailAndPassword } from "firebase/auth";
import { deleteDoc, deleteField, doc, getDoc, setDoc, Timestamp, updateDoc } from "firebase/firestore";
import { buatKlien, tandaiTerverifikasi, tutupKlien } from "./bantu.mjs";
import { fixtureSah, galatDari as galatMentah, PROYEK, siapkanAlur } from "./bantu-alur-bimbel.mjs";

/**
 * Seperti `galatDari`, tetapi tanpa akhiran ` [400]` yang ditambahkan SDK web ke setiap pesan galat callable, supaya
 * pesan bisa dibandingkan persis dengan kontrak.
 */
async function galatDari(janji) {
  const g = await galatMentah(janji);
  return g === null ? null : { ...g, message: g.message.replace(/ \[\d{3}\]$/, "") };
}

const S = await import("../lib/bimbel/skema.js");
const P = await import("../lib/pendaftaran.js");
const T = await import("../lib/bimbel/daftar/transaksi.js");

const MENIT = 60_000;
const JAM = 60 * MENIT;
const HARI = 24 * JAM;
const waktu = (selisihMs) => Timestamp.fromMillis(Date.now() + selisihMs);
const MAKS_FOTO = 1572864;

// Kunci profil yang boleh ada di pengguna/{uid} (profilValid di firestore.rules).
const KUNCI_PROFIL = [
  "nama", "email", "peran", "sekolah", "kelas", "kota", "noHp", "alamat", "minat", "tanggalLahir", "eligibleSnbp",
  "nomorSnbp", "wali", "setujuData", "setujuWali", "versiPersetujuan", "dibuat", "diperbarui",
];

let alur;
let appAdmin;
let bucket;
const klienTamu = [];

before(async () => {
  alur = await siapkanAlur();
  appAdmin = inisialisasiAdmin({ projectId: PROYEK, storageBucket: `${PROYEK}.appspot.com` }, "tes-daftar-admin");
  bucket = getStorage(appAdmin).bucket();
});

after(async () => {
  await tutupKlien(klienTamu);
  await alur?.bersihkan();
  if (appAdmin) await deleteApp(appAdmin);
});

// ---------------------------------------------------------------------------------------------
// Pembantu: seed, payload, pembacaan

const PROGRAM_DASAR = fixtureSah("program", "bimbel lengkap 7 mapel 2 kelas 3 fase").data;

/** Program bimbel terbit; pendaftaran ketiga peran terbuka sekarang. Bidang boleh ditimpa lewat `lebih` atau `staf`. */
function programBimbel(lebih = {}, { tentor = {}, fasilitator = {} } = {}) {
  const dasar = PROGRAM_DASAR.pendaftaran;
  return {
    ...PROGRAM_DASAR,
    judul: "Bimbel Uji Pendaftaran",
    uji: false,
    status: "terbit",
    buka: waktu(-JAM),
    tutup: waktu(HARI),
    kuota: 50,
    seleksi: "manual",
    jumlahPendaftar: 0,
    jumlahTentor: 0,
    jumlahFasilitator: 0,
    berakhir: waktu(90 * HARI),
    pendaftaran: {
      peserta: dasar.peserta,
      tentor: { ...dasar.tentor, buka: waktu(-JAM), tutup: waktu(HARI), kuota: 5, ...tentor },
      fasilitator: { ...dasar.fasilitator, buka: waktu(-JAM), tutup: waktu(HARI), kuota: 5, ...fasilitator },
    },
    ...lebih,
  };
}

function programSeminar(lebih = {}) {
  return {
    jenis: "seminar",
    judul: "Seminar Uji Pendaftaran",
    deskripsi: "",
    status: "terbit",
    buka: waktu(-JAM),
    tutup: waktu(HARI),
    kuota: 1000,
    seleksi: "otomatis",
    jumlahPendaftar: 0,
    waktuAcara: "Sabtu, 6 Maret 2027",
    tempat: "Aula Contoh",
    dibuat: waktu(-HARI),
    diperbarui: waktu(-HARI),
    ...lebih,
  };
}

let urutProgram = 0;
async function semaiProgram(lebih, staf) {
  const id = `daftar-p${++urutProgram}`;
  await alur.seed((db) => setDoc(doc(db, `program/${id}`), programBimbel(lebih, staf)));
  return id;
}
async function semaiSeminar(lebih) {
  const id = `daftar-s${++urutProgram}`;
  await alur.seed((db) => setDoc(doc(db, `program/${id}`), programSeminar(lebih)));
  return id;
}
const ubahProgram = (id, perubahan) => alur.seed((db) => updateDoc(doc(db, `program/${id}`), perubahan));

const anggotaSeed = (uid, programId, lebih = {}) => ({
  uid,
  programId,
  peran: "peserta",
  status: "menunggu",
  kelas: null,
  mapel: [],
  nama: "Orang Lama",
  dibuat: waktu(-30 * HARI),
  diperbarui: waktu(-30 * HARI),
  ...lebih,
});
const semaiAnggota = (uid, programId, lebih) => alur.seed((db) => setDoc(doc(db, `keanggotaan/${uid}`), anggotaSeed(uid, programId, lebih)));

const tahunIni = new Date().getUTCFullYear();
/** Tanggal lahir yang selalu berusia tepat `usia` tahun (lahir 1 Januari). */
const lahirUsia = (usia) => `${tahunIni - usia}-01-01`;

const motivasi = "Saya ingin belajar bersama dan bertumbuh di program ini. ".repeat(3);

function dataPeserta(lebih = {}) {
  return {
    nama: "Siti Aminah",
    sekolah: "SMA Contoh 1",
    kelas: "Kelas XII",
    kota: "Kota Contoh",
    noHp: "081234567890",
    alamat: "Jalan Contoh Nomor 1, Kota Contoh",
    minat: [{ kampus: "Universitas Contoh", jurusan: "Teknik Contoh" }],
    tanggalLahir: lahirUsia(20),
    eligibleSnbp: "tidak",
    nomorSnbp: "",
    motivasi,
    setuju: { data: true, rekaman: true, kontrak: true, versi: S.VERSI_KEBIJAKAN },
    ...lebih,
  };
}

const wali = { nama: "Aminah Contoh", noHp: "081298765432", hubungan: "Ibu" };
const dataPesertaAnak = (lebih = {}) =>
  dataPeserta({
    tanggalLahir: lahirUsia(16),
    wali,
    setuju: { data: true, rekaman: true, kontrak: true, versi: S.VERSI_KEBIJAKAN, waliRekaman: true, waliFoto: true },
    ...lebih,
  });

function dataStaf(lebih = {}) {
  return {
    nama: "Budi Contoh",
    noHp: "081211112222",
    alamat: "Jalan Contoh Nomor 2, Kota Contoh",
    kota: "Kota Contoh",
    kampus: "Universitas Contoh",
    jurusan: "Matematika",
    angkatan: "2023",
    pilihanMapel: ["pk", "pm"],
    pengalaman: "Pernah mengajar privat dua tahun.",
    kesanggupan: true,
    setuju: { data: true, rekaman: true, tampilTim: true, versi: S.VERSI_KEBIJAKAN },
    ...lebih,
  };
}

const dataSeminar = (lebih = {}) => ({
  nama: "Adik Pejuang",
  sekolah: "SMAN 1 Dukun",
  kelas: "Kelas XII",
  kota: "Gresik",
  noHp: "081234567890",
  alamat: "Jl. Raya Dukun 1",
  minat: [{ kampus: "UNESA", jurusan: "Pendidikan Matematika" }],
  ...lebih,
});

const JPEG = [0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46, 0x00, 0x01];
const PNG = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d];
const WEBP = [0x52, 0x49, 0x46, 0x46, 0x24, 0x00, 0x00, 0x00, 0x57, 0x45, 0x42, 0x50];
/** Buffer `n` byte berawalan tanda tangan `awal`; `isi` membedakan dua foto yang berukuran sama. */
function buatBerkas(awal, n = 2048, isi = 0) {
  const b = Buffer.alloc(n, isi);
  Buffer.from(awal).copy(b);
  return b;
}
const kirimFoto = (tipe, byte) => ({ tipe, base64: byte.toString("base64") });
const fotoJpeg = (n = 2048, isi = 0) => kirimFoto("image/jpeg", buatBerkas(JPEG, n, isi));

const jalurFoto = (pid, uid) => `foto/${pid}/${uid}/formal`;
/** Foto formal akun (A-141): satu per akun, hanya server. */
const jalurFotoAkun = (uid) => `fotoAkun/${uid}/formal`;
const adaFotoAkun = async (uid) => (await bucket.file(jalurFotoAkun(uid)).exists())[0];
const unduhFotoAkun = async (uid) => (await bucket.file(jalurFotoAkun(uid)).download())[0];
const simpanFotoAkunSeed = (uid, byte = buatBerkas(JPEG, 4096, 5), contentType = "image/jpeg") =>
  bucket.file(jalurFotoAkun(uid)).save(byte, { contentType, resumable: false, metadata: { metadata: { pemilik: uid } } });
const FOTO_AKUN_BELUM = "Foto formal belum ada di profil. Unggah foto formal di halaman Profil lebih dulu.";
const adaFoto = async (pid, uid) => (await bucket.file(jalurFoto(pid, uid)).exists())[0];
const unduhFoto = async (pid, uid) => (await bucket.file(jalurFoto(pid, uid)).download())[0];
const simpanFotoSeed = (pid, uid, byte = buatBerkas(JPEG, 4096), contentType = "image/jpeg") =>
  bucket.file(jalurFoto(pid, uid)).save(byte, { contentType, resumable: false, metadata: { metadata: { pemilik: uid } } });

const bacaPendaftar = (pid, uid) => alur.baca(`program/${pid}/pendaftar/${uid}`);
const bacaAnggota = (uid) => alur.baca(`keanggotaan/${uid}`);
const bacaProgram = (pid) => alur.baca(`program/${pid}`);

const pendaftarSeed = (pid, uid, lebih = {}) => ({
  uid,
  email: `${uid}@contoh.id`,
  programId: pid,
  jenis: "bimbel",
  peran: "peserta",
  data: dataPeserta({ setuju: { data: true, rekaman: true, kontrak: true, versi: S.VERSI_KEBIJAKAN, pada: waktu(-HARI) } }),
  fotoPath: jalurFoto(pid, uid),
  status: "menunggu",
  kelas: null,
  catatanAdmin: "",
  dibuat: waktu(-HARI),
  diperbarui: waktu(-HARI),
  ...lebih,
});
const semaiPendaftar = (pid, uid, lebih) => alur.seed((db) => setDoc(doc(db, `program/${pid}/pendaftar/${uid}`), pendaftarSeed(pid, uid, lebih)));

/**
 * SDK callable mengubah `undefined` di dalam objek menjadi `null`, sedangkan kontrak membedakan "kunci tidak ada" dari
 * `null` (bentuk masukan menolak `null` pada kunci opsional). Tes yang bermaksud "tanpa kunci ini" menulis `undefined`;
 * pembersih ini membuangnya sebelum dikirim, seperti klien sungguhan yang tidak menyertakan kuncinya.
 */
function tanpaUndefined(nilai) {
  if (Array.isArray(nilai)) return nilai.map(tanpaUndefined);
  if (nilai !== null && typeof nilai === "object") {
    return Object.fromEntries(Object.entries(nilai).filter(([, v]) => v !== undefined).map(([k, v]) => [k, tanpaUndefined(v)]));
  }
  return nilai;
}
const panggil = (akun, nama, data) => akun.panggil(nama, tanpaUndefined(data));

/** Daftar sebagai peserta dewasa dengan foto JPEG kecil; `lebih` menimpa isi permintaan. */
const daftarPeserta = (akun, programId, lebih = {}) =>
  panggil(akun, "daftarProgram", { programId, data: dataPeserta(), foto: fotoJpeg(), ...lebih });
const daftarStaf = (akun, programId, peran, lebih = {}) =>
  panggil(akun, "daftarProgram", { programId, peran, data: dataStaf(), foto: fotoJpeg(), ...lebih });
const daftarSeminar = (akun, programId, lebih = {}) => panggil(akun, "daftarProgram", { programId, data: dataSeminar(), ...lebih });
const batal = (akun, programId) => panggil(akun, "batalDaftarProgram", { programId });
const ambilFoto = (akun, data) => panggil(akun, "ambilFoto", data);

/** Panggil ulang selama galatnya `aborted` ("Server sedang sibuk"): klien nyata mengulang. Kembalikan galat akhir atau null. */
async function sampaiTenang(buat, maks = 8) {
  for (let i = 0; ; i++) {
    const g = await galatDari(buat());
    if (g === null || (g.code !== "aborted" && g.code !== "already-exists") || i >= maks) return g;
  }
}

/** Akun Auth terverifikasi TANPA dokumen profil `pengguna/{uid}`. */
async function akunTanpaProfil(nama) {
  const klien = buatKlien(PROYEK, `${nama}-tanpa-profil-${Date.now()}`, klienTamu);
  const { user } = await createUserWithEmailAndPassword(klien.auth, `${nama}-${Date.now()}@contoh.id`, "rahasia123");
  await tandaiTerverifikasi(PROYEK, user);
  return { ...klien, uid: user.uid, nama };
}

/** Klien yang tidak masuk (tamu). */
const klienTanpaMasuk = () => buatKlien(PROYEK, `tamu-${Date.now()}-${Math.random()}`, klienTamu);

async function harapGalat(janji, kode, pesan, label = "") {
  const g = await galatDari(janji);
  assert.ok(g, `${label} seharusnya ditolak`);
  assert.equal(g.code, kode, `${label} kode galat (pesan: ${g.message})`);
  if (pesan !== undefined) assert.equal(g.message, pesan, label);
  return g;
}

/** Tidak ada pendaftar, keanggotaan baru, atau foto untuk orang ini di program ini. */
async function tidakAdaJejak(pid, uid, { anggotaAwal = undefined } = {}) {
  assert.equal(await bacaPendaftar(pid, uid), undefined, "pendaftar tidak boleh ada");
  assert.deepEqual(await bacaAnggota(uid), anggotaAwal, "keanggotaan tidak boleh berubah");
  assert.equal(await adaFoto(pid, uid), false, "foto tidak boleh tertinggal");
}

const ms = (t) => t.toMillis();

/** Semua pasangan [jalurKolom, teks] di dalam nilai dokumen (rekursif; kunci peta ikut diperiksa). */
function* aplatkan(nilai, jalur = "") {
  if (nilai === null || nilai === undefined) return;
  if (typeof nilai === "string") {
    yield [jalur, nilai];
  } else if (Array.isArray(nilai)) {
    for (const [i, x] of nilai.entries()) yield* aplatkan(x, `${jalur}[${i}]`);
  } else if (typeof nilai === "object") {
    for (const [k, v] of Object.entries(nilai)) {
      yield [jalur === "" ? k : `${jalur}.${k}`, k];
      yield* aplatkan(v, jalur === "" ? k : `${jalur}.${k}`);
    }
  }
}

/**
 * Cari teks `cari` (uid) di seluruh pohon dokumen `program/{pid}` (semua subkoleksi, termasuk dokumen hilang yang masih punya
 * anak) dan di `keanggotaan`: jalur dokumen dan isi kolom. Kembalikan daftar `{jalur, kolom}`.
 */
async function pindaiJejakProgram(pid, cari) {
  const db = firestoreAdmin(appAdmin);
  const hasil = [];
  const periksa = async (ref) => {
    if (ref.path.includes(cari)) hasil.push({ jalur: ref.path, kolom: "(id)" });
    const snap = await ref.get();
    if (snap.exists) for (const [kolom, teks] of aplatkan(snap.data())) if (teks.includes(cari)) hasil.push({ jalur: ref.path, kolom });
    for (const sub of await ref.listCollections()) for (const anak of await sub.listDocuments()) await periksa(anak);
  };
  await periksa(db.doc(`program/${pid}`));
  const anggota = await db.doc(`keanggotaan/${cari}`).get();
  if (anggota.exists) hasil.push({ jalur: anggota.ref.path, kolom: "(id)" });
  return hasil;
}

// ---------------------------------------------------------------------------------------------
// Peserta

describe("peserta", () => {
  test("peserta dewasa: pendaftar, keanggotaan, foto, penghitung, dan profil", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("peserta-dewasa");
    const sebelum = Date.now();
    const hasil = await daftarPeserta(a, pid);
    assert.deepEqual(hasil, { status: "menunggu" });
    assert.deepEqual(S.periksaKeluaran("daftarProgram", hasil), []);

    const p = await bacaPendaftar(pid, a.uid);
    assert.deepEqual(S.periksaBentukDokumen("pendaftar", p, a.uid), []);
    assert.equal(p.uid, a.uid);
    assert.match(p.email, /@contoh\.id$/);
    assert.equal(p.programId, pid);
    assert.equal(p.jenis, "bimbel");
    assert.equal(p.peran, "peserta");
    assert.equal(p.status, "menunggu");
    assert.equal(p.kelas, null);
    assert.equal(p.catatanAdmin, "");
    assert.equal(p.fotoPath, jalurFoto(pid, a.uid));
    assert.equal(p.data.nama, "Siti Aminah");
    assert.equal(p.data.motivasi.length > 100, true);
    assert.equal("foto" in p.data, false, "foto tidak disimpan di dokumen");
    assert.deepEqual(
      { ...p.data.setuju, pada: undefined },
      { data: true, rekaman: true, kontrak: true, versi: S.VERSI_KEBIJAKAN, pada: undefined },
    );
    assert.ok(ms(p.data.setuju.pada) >= sebelum - 1000 && ms(p.data.setuju.pada) <= Date.now() + 1000, "setuju.pada dari jam server");
    assert.ok(ms(p.dibuat) >= sebelum - 1000);

    const k = await bacaAnggota(a.uid);
    assert.deepEqual(S.periksaBentukDokumen("keanggotaan", k, a.uid), []);
    assert.deepEqual(
      { ...k, dibuat: undefined, diperbarui: undefined },
      { uid: a.uid, programId: pid, peran: "peserta", status: "menunggu", kelas: null, mapel: [], nama: "Siti Aminah", dibuat: undefined, diperbarui: undefined },
    );

    // Foto di bucket: isi sama, tipe tersimpan, metadata pemilik.
    assert.ok((await unduhFoto(pid, a.uid)).equals(buatBerkas(JPEG)));
    const [meta] = await bucket.file(jalurFoto(pid, a.uid)).getMetadata();
    assert.equal(meta.contentType, "image/jpeg");
    assert.equal(meta.metadata.pemilik, a.uid);

    const program = await bacaProgram(pid);
    assert.equal(program.jumlahPendaftar, 1);
    assert.equal(program.jumlahTentor, 0);
    assert.equal(program.jumlahFasilitator, 0);
    assert.equal(ms(program.diperbarui), ms(PROGRAM_DASAR.diperbarui), "program.diperbarui (token konkurensi simpan) tidak disentuh");

    // Profil: bidang lama peserta tersalin, hanya kunci whitelist, dan tetap sah menurut rules (klien bisa menyuntingnya).
    const profil = await alur.baca(`pengguna/${a.uid}`);
    assert.equal(profil.nama, "Siti Aminah");
    assert.equal(profil.noHp, "081234567890");
    assert.equal(profil.alamat, "Jalan Contoh Nomor 1, Kota Contoh");
    assert.equal(profil.kota, "Kota Contoh");
    assert.equal(profil.sekolah, "SMA Contoh 1");
    assert.equal(profil.tanggalLahir, lahirUsia(20));
    assert.equal(profil.eligibleSnbp, "tidak");
    assert.equal(profil.nomorSnbp, "");
    assert.deepEqual(profil.minat, dataPeserta().minat);
    assert.equal("wali" in profil, false);
    assert.equal("motivasi" in profil, false);
    assert.equal("setuju" in profil, false);
    for (const kunci of Object.keys(profil)) assert.ok(KUNCI_PROFIL.includes(kunci), `kunci profil di luar whitelist: ${kunci}`);
    await updateDoc(doc(a.db, `pengguna/${a.uid}`), { kota: "Kota Baru" });
    assert.equal((await alur.baca(`pengguna/${a.uid}`)).kota, "Kota Baru");
  });

  test("pemilik membaca pendaftar dan keanggotaannya lewat rules; orang lain tidak; admin membaca", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("peserta-rules");
    const lain = await alur.akun("peserta-rules-lain");
    const admin = await alur.akun("admin-rules", { admin: true });
    await daftarPeserta(a, pid);
    assert.equal((await getDoc(doc(a.db, `program/${pid}/pendaftar/${a.uid}`))).exists(), true);
    assert.equal((await getDoc(doc(a.db, `keanggotaan/${a.uid}`))).exists(), true);
    assert.equal((await getDoc(doc(admin.db, `program/${pid}/pendaftar/${a.uid}`))).exists(), true);
    assert.equal((await getDoc(doc(admin.db, `keanggotaan/${a.uid}`))).exists(), true);
    await assert.rejects(getDoc(doc(lain.db, `program/${pid}/pendaftar/${a.uid}`)), /permission|insufficient/i);
    await assert.rejects(getDoc(doc(lain.db, `keanggotaan/${a.uid}`)), /permission|insufficient/i);
  });

  test("peserta di bawah 18: butuh persetujuan wali, data wali, dan hubungan; tersimpan lengkap", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("peserta-anak");
    const tanpaPersetujuanWali = dataPesertaAnak({ setuju: { data: true, rekaman: true, kontrak: true, versi: S.VERSI_KEBIJAKAN } });
    await harapGalat(
      daftarPeserta(a, pid, { data: tanpaPersetujuanWali }),
      "invalid-argument",
      "Persetujuan orang tua atau wali wajib untuk peserta di bawah 18 tahun.",
      "tanpa persetujuan wali",
    );
    await harapGalat(
      daftarPeserta(a, pid, { data: dataPesertaAnak({ setuju: { ...dataPesertaAnak().setuju, waliFoto: false } }) }),
      "invalid-argument",
      "Persetujuan orang tua atau wali wajib untuk peserta di bawah 18 tahun.",
      "waliFoto false",
    );
    await harapGalat(
      daftarPeserta(a, pid, { data: dataPesertaAnak({ wali: undefined }) }),
      "invalid-argument",
      "Nama orang tua atau wali wajib diisi untuk peserta di bawah 18 tahun.",
      "tanpa wali",
    );
    await harapGalat(
      daftarPeserta(a, pid, { data: dataPesertaAnak({ wali: { nama: "Aminah Contoh", noHp: "081298765432" } }) }),
      "invalid-argument",
      "Hubungan dengan peserta wajib diisi.",
      "tanpa hubungan",
    );
    await tidakAdaJejak(pid, a.uid);

    assert.deepEqual(await daftarPeserta(a, pid, { data: dataPesertaAnak() }), { status: "menunggu" });
    const p = await bacaPendaftar(pid, a.uid);
    assert.deepEqual(p.data.wali, wali);
    assert.equal(p.data.setuju.waliRekaman, true);
    assert.equal(p.data.setuju.waliFoto, true);
    assert.deepEqual((await alur.baca(`pengguna/${a.uid}`)).wali, wali);
  });

  test("peserta dewasa tidak membawa wali: wali dibuang dari profil bila sebelumnya ada", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("peserta-wali-hilang");
    await alur.seed((db) => updateDoc(doc(db, `pengguna/${a.uid}`), { wali }));
    await daftarPeserta(a, pid);
    assert.equal("wali" in (await alur.baca(`pengguna/${a.uid}`)), false);
    assert.equal("wali" in (await bacaPendaftar(pid, a.uid)).data, false);
  });

  test("versi kebijakan salah atau hilang ditolak dan tidak menulis apa pun", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("peserta-versi");
    for (const versi of ["2026-11", "2027-01", "2026-12 ", "", undefined, 202612]) {
      const data = dataPeserta({ setuju: { data: true, rekaman: true, kontrak: true, versi } });
      await harapGalat(daftarPeserta(a, pid, { data }), "invalid-argument", "Setujui kebijakan privasi terbaru lebih dulu.", `versi ${versi}`);
    }
    const tanpaSetuju = dataPeserta();
    delete tanpaSetuju.setuju;
    await harapGalat(daftarPeserta(a, pid, { data: tanpaSetuju }), "invalid-argument", "Setujui kebijakan privasi terbaru lebih dulu.", "tanpa setuju");
    await tidakAdaJejak(pid, a.uid);
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 0);
  });

  test("persetujuan yang tidak lengkap, surat motivasi pendek, dan pertanyaan tambahan divalidasi", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("peserta-validasi");
    const setuju = { data: true, rekaman: true, kontrak: true, versi: S.VERSI_KEBIJAKAN };
    await harapGalat(
      daftarPeserta(a, pid, { data: dataPeserta({ setuju: { ...setuju, kontrak: false } }) }),
      "invalid-argument",
      "Semua persetujuan wajib dicentang.",
    );
    await harapGalat(
      daftarPeserta(a, pid, { data: dataPeserta({ motivasi: "Terlalu pendek." }) }),
      "invalid-argument",
      "Surat motivasi minimal 100 karakter.",
    );
    await harapGalat(
      daftarPeserta(a, pid, { data: dataPeserta({ tambahan: { tidakAda: "x" } }) }),
      "invalid-argument",
      "Pertanyaan tidak dikenal.",
    );
    await tidakAdaJejak(pid, a.uid);
    // Jawaban pertanyaan program tersimpan di data.tambahan.
    await daftarPeserta(a, pid, { data: dataPeserta({ tambahan: { asal: "Dari teman" } }) });
    assert.deepEqual((await bacaPendaftar(pid, a.uid)).data.tambahan, { asal: "Dari teman" });
  });

  test("seleksi otomatis: peserta langsung diterima dan keanggotaannya diterima", async () => {
    const pid = await semaiProgram({ seleksi: "otomatis" });
    const a = await alur.akun("peserta-otomatis");
    assert.deepEqual(await daftarPeserta(a, pid), { status: "diterima" });
    assert.equal((await bacaPendaftar(pid, a.uid)).status, "diterima");
    const k = await bacaAnggota(a.uid);
    assert.equal(k.status, "diterima");
    assert.equal(k.kelas, null);
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 1);
  });
});

// ---------------------------------------------------------------------------------------------
// Staf

describe("tentor dan fasilitator", () => {
  test("tentor: pendaftar, keanggotaan, penghitung, foto, dan profil terbatas", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("tentor-ok");
    const profilAwal = await alur.baca(`pengguna/${a.uid}`);
    const hasil = await daftarStaf(a, pid, "tentor");
    assert.deepEqual(hasil, { status: "menunggu" });
    assert.deepEqual(S.periksaKeluaran("daftarProgram", hasil), []);

    const p = await bacaPendaftar(pid, a.uid);
    assert.deepEqual(S.periksaBentukDokumen("pendaftar", p, a.uid), []);
    assert.equal(p.peran, "tentor");
    assert.equal(p.jenis, "bimbel");
    assert.equal(p.status, "menunggu");
    assert.equal(p.kelas, null);
    assert.equal(p.email, profilAwal.email);
    assert.equal(p.fotoPath, jalurFoto(pid, a.uid));
    assert.deepEqual(p.data.pilihanMapel, ["pk", "pm"]);
    assert.equal(p.data.angkatan, "2023");
    assert.equal(p.data.kesanggupan, true);
    assert.equal(p.data.setuju.tampilTim, true);
    assert.equal(p.data.setuju.versi, S.VERSI_KEBIJAKAN);
    assert.ok(Math.abs(ms(p.data.setuju.pada) - Date.now()) < 60_000);

    const k = await bacaAnggota(a.uid);
    assert.deepEqual(S.periksaBentukDokumen("keanggotaan", k, a.uid), []);
    assert.equal(k.peran, "tentor");
    assert.equal(k.status, "menunggu");
    assert.equal(k.kelas, null);
    assert.deepEqual(k.mapel, []);
    assert.equal(k.nama, "Budi Contoh");
    assert.equal(k.programId, pid);

    assert.equal(await adaFoto(pid, a.uid), true);
    const program = await bacaProgram(pid);
    assert.equal(program.jumlahTentor, 1);
    assert.equal(program.jumlahPendaftar, 0, "penghitung peserta tidak ikut naik");
    assert.equal(program.jumlahFasilitator, 0);

    // Profil: hanya nama, noHp, alamat, kota yang berubah; tidak ada bidang sekolah atau data staf.
    const profil = await alur.baca(`pengguna/${a.uid}`);
    assert.equal(profil.nama, "Budi Contoh");
    assert.equal(profil.noHp, "081211112222");
    assert.equal(profil.alamat, "Jalan Contoh Nomor 2, Kota Contoh");
    assert.equal(profil.kota, "Kota Contoh");
    assert.equal(profil.sekolah, profilAwal.sekolah);
    assert.equal(profil.kelas, profilAwal.kelas);
    for (const kunci of ["tanggalLahir", "eligibleSnbp", "nomorSnbp", "minat", "wali", "kampus", "jurusan", "angkatan", "pilihanMapel"]) {
      assert.equal(kunci in profil, false, `bidang ${kunci} tidak boleh ada di profil`);
    }
    for (const kunci of Object.keys(profil)) assert.ok(KUNCI_PROFIL.includes(kunci), `kunci profil di luar whitelist: ${kunci}`);
  });

  test("fasilitator: penghitungnya sendiri", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("fasilitator-ok");
    assert.deepEqual(await daftarStaf(a, pid, "fasilitator", { data: dataStaf({ pilihanMapel: ["pu"], pengalaman: undefined }) }), { status: "menunggu" });
    const p = await bacaPendaftar(pid, a.uid);
    assert.equal(p.peran, "fasilitator");
    assert.equal("pengalaman" in p.data, false, "pengalaman opsional");
    assert.equal((await bacaAnggota(a.uid)).peran, "fasilitator");
    const program = await bacaProgram(pid);
    assert.equal(program.jumlahFasilitator, 1);
    assert.equal(program.jumlahTentor, 0);
    assert.equal(program.jumlahPendaftar, 0);
  });

  test("pilihanMapel harus dari mapel program; duplikat dan jumlah di luar 1 sampai 3 ditolak", async () => {
    const pid = await semaiProgram({ mapel: [{ id: "pu", nama: "Penalaran Umum", singkatan: "PU" }, { id: "pk", nama: "Pengetahuan Kuantitatif", singkatan: "PK" }] });
    const a = await alur.akun("tentor-mapel");
    await harapGalat(daftarStaf(a, pid, "tentor", { data: dataStaf({ pilihanMapel: ["pu", "pm"] }) }), "invalid-argument", "Mapel tidak tersedia di program ini.");
    await harapGalat(daftarStaf(a, pid, "tentor", { data: dataStaf({ pilihanMapel: ["pu", "pu"] }) }), "invalid-argument", "Daftar memuat duplikat.");
    await harapGalat(daftarStaf(a, pid, "tentor", { data: dataStaf({ pilihanMapel: [] }) }), "invalid-argument", "Pilih 1 sampai 3 mapel.");
    await harapGalat(daftarStaf(a, pid, "tentor", { data: dataStaf({ pilihanMapel: ["pu", "pk", "pm", "pbm"] }) }), "invalid-argument", "Pilih 1 sampai 3 mapel.");
    await tidakAdaJejak(pid, a.uid);
    await daftarStaf(a, pid, "tentor", { data: dataStaf({ pilihanMapel: ["pu", "pk"] }) });
    assert.deepEqual((await bacaPendaftar(pid, a.uid)).data.pilihanMapel, ["pu", "pk"]);
  });

  test("seleksi staf selalu manual walau program berseleksi otomatis", async () => {
    const pid = await semaiProgram({ seleksi: "otomatis" });
    const t = await alur.akun("staf-manual-t");
    const f = await alur.akun("staf-manual-f");
    assert.deepEqual(await daftarStaf(t, pid, "tentor"), { status: "menunggu" });
    assert.deepEqual(await daftarStaf(f, pid, "fasilitator"), { status: "menunggu" });
    assert.equal((await bacaAnggota(t.uid)).status, "menunggu");
    assert.equal((await bacaAnggota(f.uid)).status, "menunggu");
  });

  test("persetujuan tampil di tim berupa boolean; kesanggupan wajib; data staf divalidasi", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("tentor-validasi");
    const setuju = { data: true, rekaman: true, tampilTim: false, versi: S.VERSI_KEBIJAKAN };
    await daftarStaf(a, pid, "tentor", { data: dataStaf({ setuju }) });
    assert.equal((await bacaPendaftar(pid, a.uid)).data.setuju.tampilTim, false, "boleh tidak tampil di tim");

    const b = await alur.akun("tentor-validasi-b");
    await harapGalat(daftarStaf(b, pid, "tentor", { data: dataStaf({ kesanggupan: false }) }), "invalid-argument", "Kesanggupan mengikuti program wajib dicentang.");
    await harapGalat(daftarStaf(b, pid, "tentor", { data: dataStaf({ setuju: { ...setuju, tampilTim: "ya" } }) }), "invalid-argument", "Semua persetujuan wajib dicentang.");
    await harapGalat(daftarStaf(b, pid, "tentor", { data: dataStaf({ setuju: { ...setuju, versi: "2026-11" } }) }), "invalid-argument", "Setujui kebijakan privasi terbaru lebih dulu.");
    await harapGalat(daftarStaf(b, pid, "tentor", { data: dataStaf({ angkatan: "20" }) }), "invalid-argument", "Angkatan tidak valid. Isi tahun empat digit.");
    await harapGalat(daftarStaf(b, pid, "tentor", { data: dataStaf({ kampus: "" }) }), "invalid-argument", "Kampus wajib diisi.");
    await tidakAdaJejak(pid, b.uid);
  });

  test("pertanyaan tambahan staf: wajib dijawab dan tersimpan", async () => {
    const pid = await semaiProgram({}, { tentor: { pertanyaan: [{ id: "motif", label: "Kenapa ingin mengajar?", wajib: true, maks: 200 }] } });
    const a = await alur.akun("tentor-tambahan");
    await harapGalat(daftarStaf(a, pid, "tentor"), "invalid-argument", 'Pertanyaan "Kenapa ingin mengajar?" wajib dijawab.');
    await harapGalat(daftarStaf(a, pid, "tentor", { data: dataStaf({ tambahan: { motif: "x".repeat(201) } }) }), "invalid-argument");
    await daftarStaf(a, pid, "tentor", { data: dataStaf({ tambahan: { motif: "Ingin berbagi ilmu." } }) });
    assert.deepEqual((await bacaPendaftar(pid, a.uid)).data.tambahan, { motif: "Ingin berbagi ilmu." });
  });
});

// ---------------------------------------------------------------------------------------------
// Foto

describe("foto formal", () => {
  test("pendaftaran pertama tanpa foto akun dan tanpa foto lama ditolak untuk semua peran (A-142)", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("foto-tanpa");
    await harapGalat(daftarPeserta(a, pid, { foto: undefined }), "failed-precondition", FOTO_AKUN_BELUM, "peserta");
    await harapGalat(daftarStaf(a, pid, "tentor", { foto: undefined }), "failed-precondition", FOTO_AKUN_BELUM, "tentor");
    await harapGalat(daftarStaf(a, pid, "fasilitator", { foto: undefined }), "failed-precondition", FOTO_AKUN_BELUM, "fasilitator");
    await tidakAdaJejak(pid, a.uid);
    assert.equal(await adaFotoAkun(a.uid), false);
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 0);
  });

  test("SVG, GIF, dan HTML yang mengaku image/png ditolak", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("foto-palsu");
    const svg = Buffer.from('<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"><script>alert(1)</script></svg>');
    const gif = Buffer.concat([Buffer.from("GIF89a"), Buffer.alloc(64)]);
    const html = Buffer.from("<!DOCTYPE html><html><body>bukan foto</body></html>");
    for (const [nama, byte] of [["svg", svg], ["gif", gif], ["html", html]]) {
      for (const tipe of ["image/png", "image/jpeg", "image/webp"]) {
        await harapGalat(daftarPeserta(a, pid, { foto: kirimFoto(tipe, byte) }), "invalid-argument", "Foto formal tidak valid.", `${nama} sebagai ${tipe}`);
      }
    }
    await tidakAdaJejak(pid, a.uid);
  });

  test("tipe yang dinyatakan harus cocok dengan tanda tangan berkas", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("foto-tipe");
    await harapGalat(daftarPeserta(a, pid, { foto: kirimFoto("image/jpeg", buatBerkas(PNG)) }), "invalid-argument", "Foto formal tidak valid.", "PNG sebagai JPEG");
    await harapGalat(daftarPeserta(a, pid, { foto: kirimFoto("image/png", buatBerkas(WEBP)) }), "invalid-argument", "Foto formal tidak valid.", "WebP sebagai PNG");
    await harapGalat(daftarPeserta(a, pid, { foto: kirimFoto("image/webp", buatBerkas(JPEG)) }), "invalid-argument", "Foto formal tidak valid.", "JPEG sebagai WebP");
    // Berkas yang lebih pendek dari 12 byte tidak punya tanda tangan lengkap.
    await harapGalat(daftarPeserta(a, pid, { foto: kirimFoto("image/jpeg", Buffer.from(JPEG.slice(0, 8))) }), "invalid-argument", "Foto formal tidak valid.", "terlalu pendek");
    await tidakAdaJejak(pid, a.uid);
  });

  test("JPEG, PNG, dan WebP sah disimpan dengan contentType masing-masing", async () => {
    const pid = await semaiProgram();
    for (const [tipe, awal] of [["image/jpeg", JPEG], ["image/png", PNG], ["image/webp", WEBP]]) {
      const a = await alur.akun(`foto-sah-${tipe.slice(6)}`);
      await daftarPeserta(a, pid, { foto: kirimFoto(tipe, buatBerkas(awal, 3000)) });
      const [meta] = await bucket.file(jalurFoto(pid, a.uid)).getMetadata();
      assert.equal(meta.contentType, tipe);
      assert.equal(Number(meta.size), 3000);
    }
  });

  test("batas ukuran: tepat 1.572.864 byte sah, lebih satu byte ditolak", async () => {
    const pid = await semaiProgram();
    const pas = await alur.akun("foto-pas");
    const lebih = await alur.akun("foto-lebih");
    await daftarPeserta(pas, pid, { foto: fotoJpeg(MAKS_FOTO) });
    assert.equal((await unduhFoto(pid, pas.uid)).length, MAKS_FOTO);
    await harapGalat(daftarPeserta(lebih, pid, { foto: fotoJpeg(MAKS_FOTO + 1) }), "invalid-argument", "Foto formal tidak valid.");
    await tidakAdaJejak(pid, lebih.uid);
  });

  test("base64 rusak ditolak: karakter ilegal, URL data, spasi, base64url, padding salah", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("foto-base64");
    const sah = buatBerkas(JPEG, 90).toString("base64");
    const buruk = {
      "karakter ilegal": `${sah}!!`,
      "URL data": `data:image/jpeg;base64,${sah}`,
      "baris baru": `${sah}\n`,
      "spasi di tengah": `${sah.slice(0, 10)} ${sah.slice(10)}`,
      "base64url": buatBerkas([...JPEG, 0xfb, 0xff, 0xfe], 90).toString("base64").replace(/\+/g, "-").replace(/\//g, "_"),
      "tanpa padding": sah.replace(/=+$/, "").slice(0, -1),
      "bukan base64": "bukan foto sama sekali",
    };
    for (const [nama, base64] of Object.entries(buruk)) {
      await harapGalat(daftarPeserta(a, pid, { foto: { tipe: "image/jpeg", base64 } }), "invalid-argument", "Foto formal tidak valid.", nama);
    }
    await tidakAdaJejak(pid, a.uid);
  });

  test("bentuk foto di luar kontrak ditolak sebagai masukan tidak sah", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("foto-bentuk");
    const kasus = [
      { tipe: "image/gif", base64: "AAAA" },
      { tipe: "image/svg+xml", base64: "AAAA" },
      { tipe: "image/jpeg", base64: "" },
      { tipe: "image/jpeg", base64: "A".repeat(4 * 1024 * 1024 + 4) },
      { tipe: "image/jpeg", base64: "AAAA", url: "https://contoh.id/foto.jpg" },
      { base64: "AAAA" },
      "bukan objek",
    ];
    for (const foto of kasus) await harapGalat(daftarPeserta(a, pid, { foto }), "invalid-argument", undefined, JSON.stringify(foto).slice(0, 60));
    await tidakAdaJejak(pid, a.uid);
  });

  test("saat ubah foto opsional: tanpa foto memakai yang lama, dengan foto menggantinya", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("foto-ubah");
    await daftarPeserta(a, pid, { foto: fotoJpeg(2048, 1) });
    const pertama = await unduhFoto(pid, a.uid);

    const alamatBaru = "Jalan Contoh Nomor 9, Kota Contoh";
    assert.deepEqual(await daftarPeserta(a, pid, { data: dataPeserta({ alamat: alamatBaru }), foto: undefined }), { status: "menunggu" });
    assert.equal((await bacaPendaftar(pid, a.uid)).data.alamat, alamatBaru);
    assert.ok((await unduhFoto(pid, a.uid)).equals(pertama), "foto lama tetap");

    await daftarPeserta(a, pid, { foto: fotoJpeg(2048, 2) });
    const kedua = await unduhFoto(pid, a.uid);
    assert.equal(kedua.equals(pertama), false, "foto diganti");
    assert.ok(kedua.equals(buatBerkas(JPEG, 2048, 2)));
    assert.equal((await bacaPendaftar(pid, a.uid)).fotoPath, jalurFoto(pid, a.uid));
  });

  test("foto baru yang tidak valid saat ubah ditolak dan foto lama tetap", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("foto-ubah-buruk");
    await daftarPeserta(a, pid, { foto: fotoJpeg(2048, 1) });
    const lama = await unduhFoto(pid, a.uid);
    await harapGalat(daftarPeserta(a, pid, { foto: kirimFoto("image/png", Buffer.from("<svg/>")) }), "invalid-argument", "Foto formal tidak valid.");
    assert.ok((await unduhFoto(pid, a.uid)).equals(lama));
  });

  test("ubah tanpa foto padahal berkas di Storage hilang: salinan dipulihkan dari foto akun", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("foto-hilang");
    await daftarPeserta(a, pid);
    await bucket.file(jalurFoto(pid, a.uid)).delete();
    const alamatBaru = "Jalan Contoh Nomor 7, Kota Contoh";
    assert.deepEqual(await daftarPeserta(a, pid, { data: dataPeserta({ alamat: alamatBaru }), foto: undefined }), { status: "menunggu" });
    assert.equal((await bacaPendaftar(pid, a.uid)).data.alamat, alamatBaru);
    assert.ok((await unduhFoto(pid, a.uid)).equals(await unduhFotoAkun(a.uid)), "salinan sama dengan foto akun");
  });

  test("ubah tanpa foto saat foto akun dan berkas pendaftaran sama-sama hilang: ditolak dan data tidak berubah", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("foto-hilang-semua");
    await daftarPeserta(a, pid);
    await bucket.file(jalurFoto(pid, a.uid)).delete();
    await bucket.file(jalurFotoAkun(a.uid)).delete();
    await harapGalat(
      daftarPeserta(a, pid, { data: dataPeserta({ alamat: "Jalan Contoh Nomor 7, Kota Contoh" }), foto: undefined }),
      "failed-precondition",
      FOTO_AKUN_BELUM,
    );
    assert.equal((await bacaPendaftar(pid, a.uid)).data.alamat, "Jalan Contoh Nomor 1, Kota Contoh");
    // Mengunggah foto lagi (bentuk lama) memulihkan salinan dan foto akun.
    await daftarPeserta(a, pid);
    assert.equal(await adaFoto(pid, a.uid), true);
    assert.equal(await adaFotoAkun(a.uid), true);
  });

  test("pendaftar lama tanpa fotoPath (data sebelum fitur ini) wajib melengkapi foto saat kirim ulang", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("foto-lama");
    const lama = pendaftarSeed(pid, a.uid);
    delete lama.fotoPath;
    delete lama.peran;
    await alur.seed((db) => setDoc(doc(db, `program/${pid}/pendaftar/${a.uid}`), lama));
    await harapGalat(daftarPeserta(a, pid, { foto: undefined }), "failed-precondition", FOTO_AKUN_BELUM);
    assert.deepEqual(await daftarPeserta(a, pid), { status: "menunggu" });
    const p = await bacaPendaftar(pid, a.uid);
    assert.equal(p.fotoPath, jalurFoto(pid, a.uid));
    assert.equal(p.peran, "peserta");
    // Keanggotaan dibuat untuk pendaftar lama (jalur migrasi), penghitung tidak naik karena pendaftarnya sudah ada.
    assert.equal((await bacaAnggota(a.uid)).programId, pid);
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 0);
  });
});

// ---------------------------------------------------------------------------------------------
// Jendela pendaftaran

describe("jendela pendaftaran", () => {
  test("peserta: belum dibuka dan sudah ditutup, tanpa efek samping", async () => {
    const belum = await semaiProgram({ buka: waktu(2 * HARI), tutup: waktu(3 * HARI) });
    const tutup = await semaiProgram({ buka: waktu(-3 * HARI), tutup: waktu(-HARI) });
    const a = await alur.akun("jendela-peserta");
    await harapGalat(daftarPeserta(a, belum), "failed-precondition", "Pendaftaran peserta belum dibuka.");
    await harapGalat(daftarPeserta(a, tutup), "failed-precondition", "Pendaftaran peserta sudah ditutup.");
    await tidakAdaJejak(belum, a.uid);
    await tidakAdaJejak(tutup, a.uid);
  });

  test("tiap peran punya jendela sendiri", async () => {
    const pid = await semaiProgram(
      {},
      {
        tentor: { buka: waktu(2 * HARI), tutup: waktu(3 * HARI) },
        fasilitator: { buka: waktu(-3 * HARI), tutup: waktu(-HARI) },
      },
    );
    const a = await alur.akun("jendela-peran");
    await harapGalat(daftarStaf(a, pid, "tentor"), "failed-precondition", "Pendaftaran tentor belum dibuka.");
    await harapGalat(daftarStaf(a, pid, "fasilitator"), "failed-precondition", "Pendaftaran fasilitator sudah ditutup.");
    assert.deepEqual(await daftarPeserta(a, pid), { status: "menunggu" }, "jendela peserta terbuka");
  });

  test("peserta ditutup tidak menutup staf", async () => {
    const pid = await semaiProgram({ buka: waktu(-3 * HARI), tutup: waktu(-HARI) });
    const a = await alur.akun("jendela-staf");
    await harapGalat(daftarPeserta(a, pid), "failed-precondition", "Pendaftaran peserta sudah ditutup.");
    assert.deepEqual(await daftarStaf(a, pid, "tentor"), { status: "menunggu" });
  });

  test("peran tanpa konfigurasi (dokumen lama tanpa pendaftaran) tertutup; buka atau tutup kosong juga tertutup", async () => {
    const lama = await semaiProgram();
    await alur.seed((db) => updateDoc(doc(db, `program/${lama}`), { pendaftaran: {} }));
    const tanpaTutup = await semaiProgram({ tutup: null });
    const a = await alur.akun("jendela-lama");
    await harapGalat(daftarStaf(a, lama, "tentor"), "failed-precondition", "Pendaftaran tentor sudah ditutup.");
    await harapGalat(daftarStaf(a, lama, "fasilitator"), "failed-precondition", "Pendaftaran fasilitator sudah ditutup.");
    await harapGalat(daftarPeserta(a, tanpaTutup), "failed-precondition", "Pendaftaran peserta sudah ditutup.");
  });

  test("jam klien diabaikan: kunci jam di masukan ditolak dan tidak membuka jendela", async () => {
    const belum = await semaiProgram({ buka: waktu(2 * HARI), tutup: waktu(3 * HARI) });
    const a = await alur.akun("jendela-jam");
    for (const kunci of ["sekarang", "waktuMs", "sekarangMs"]) {
      const g = await harapGalat(daftarPeserta(a, belum, { [kunci]: Date.now() + 2.5 * HARI }), "invalid-argument", undefined, kunci);
      assert.match(g.message, /kunci tidak dikenal/);
    }
    await harapGalat(daftarPeserta(a, belum), "failed-precondition", "Pendaftaran peserta belum dibuka.");
    await tidakAdaJejak(belum, a.uid);
  });

  test("pendaftar yang sudah ada tidak bisa mengubah data setelah jendela ditutup", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("jendela-ubah");
    await daftarPeserta(a, pid);
    await ubahProgram(pid, { tutup: waktu(-MENIT) });
    await harapGalat(daftarPeserta(a, pid), "failed-precondition", "Pendaftaran peserta sudah ditutup.");
  });
});

// ---------------------------------------------------------------------------------------------
// Program berakhir menutup pendaftaran (A-72): diperiksa SEBELUM foto ditulis, jadi penolakan tidak menimpa foto lama

describe("program berakhir menutup pendaftaran (A-72)", () => {
  /** Program terbit yang jendela semua perannya masih terbuka (tutup besok) tetapi `berakhir` sudah lewat. */
  const semaiBerakhir = (lebih = {}, staf = {}) => semaiProgram({ berakhir: waktu(-MENIT), ...lebih }, staf);
  const PERAN = [
    ["peserta", (a, pid, lebih) => daftarPeserta(a, pid, lebih)],
    ["tentor", (a, pid, lebih) => daftarStaf(a, pid, "tentor", lebih)],
    ["fasilitator", (a, pid, lebih) => daftarStaf(a, pid, "fasilitator", lebih)],
  ];

  test("pendaftar baru ditolak untuk semua peran: tanpa foto, pendaftar, keanggotaan, atau penghitung yang tersisa", async () => {
    const pid = await semaiBerakhir();
    for (const [peran, daftar] of PERAN) {
      const a = await alur.akun(`berakhir-baru-${peran}`);
      await harapGalat(daftar(a, pid), "failed-precondition", `Pendaftaran ${peran} sudah ditutup.`, peran);
      await tidakAdaJejak(pid, a.uid);
    }
    const program = await bacaProgram(pid);
    assert.deepEqual([program.jumlahPendaftar, program.jumlahTentor, program.jumlahFasilitator], [0, 0, 0]);
    assert.equal((await alur.bacaKoleksi(`program/${pid}/pendaftar`)).length, 0);
  });

  test("pendaftar lama yang mengirim foto baru ditolak dan fotonya TIDAK tertimpa (peserta, tentor, fasilitator)", async () => {
    const pid = await semaiProgram();
    for (const [peran, daftar] of PERAN) {
      const a = await alur.akun(`berakhir-lama-${peran}`);
      await daftar(a, pid, { foto: fotoJpeg(2048, 1) });
      const sebelum = await ambilFoto(a, { programId: pid });
      const dokSebelum = await bacaPendaftar(pid, a.uid);
      const anggotaSebelum = await bacaAnggota(a.uid);
      assert.ok(Buffer.from(sebelum.base64, "base64").equals(buatBerkas(JPEG, 2048, 1)), `${peran}: prasyarat foto pertama`);

      await ubahProgram(pid, { berakhir: waktu(-MENIT) }); // program berakhir, jendela peran tetap terbuka (tutup besok)
      const alamatBaru = "Jalan Contoh Nomor 9, Kota Contoh";
      await harapGalat(
        daftar(a, pid, { foto: fotoJpeg(2048, 2), data: peran === "peserta" ? dataPeserta({ alamat: alamatBaru }) : dataStaf({ alamat: alamatBaru }) }),
        "failed-precondition",
        `Pendaftaran ${peran} sudah ditutup.`,
        peran,
      );

      const sesudah = await ambilFoto(a, { programId: pid });
      assert.deepEqual(sesudah, sebelum, `${peran}: foto lama (diambil lewat ambilFoto) tidak berubah`);
      assert.ok((await unduhFoto(pid, a.uid)).equals(buatBerkas(JPEG, 2048, 1)), `${peran}: byte di Storage utuh`);
      const dokSesudah = await bacaPendaftar(pid, a.uid);
      assert.deepEqual(dokSesudah, dokSebelum, `${peran}: dokumen pendaftar tidak ditulis`);
      assert.deepEqual(await bacaAnggota(a.uid), anggotaSebelum, `${peran}: keanggotaan tidak ditulis`);
      await ubahProgram(pid, { berakhir: waktu(90 * HARI) }); // pulihkan untuk peran berikutnya
    }
  });

  test("penolakan tidak menulis apa pun ke Storage: foto yang sudah ada tanpa pendaftar pun tidak tersentuh", async () => {
    const pid = await semaiBerakhir();
    const a = await alur.akun("berakhir-yatim");
    await simpanFotoSeed(pid, a.uid, buatBerkas(JPEG, 3000, 7));
    await harapGalat(daftarPeserta(a, pid, { foto: fotoJpeg(2048, 2) }), "failed-precondition", "Pendaftaran peserta sudah ditutup.");
    assert.equal(await adaFoto(pid, a.uid), true, "foto yatim tidak dihapus oleh pembersihan karena tidak pernah ditimpa");
    assert.ok((await unduhFoto(pid, a.uid)).equals(buatBerkas(JPEG, 3000, 7)), "isinya sama persis dengan sebelum panggilan");
    assert.equal(await bacaPendaftar(pid, a.uid), undefined);
  });

  test("kirim ulang tanpa foto ke program yang sudah berakhir juga ditolak dan datanya tidak berubah", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("berakhir-tanpa-foto");
    await daftarPeserta(a, pid);
    const sebelum = await bacaPendaftar(pid, a.uid);
    await ubahProgram(pid, { berakhir: waktu(-MENIT) });
    await harapGalat(
      daftarPeserta(a, pid, { data: dataPeserta({ alamat: "Jalan Contoh Nomor 9, Kota Contoh" }), foto: undefined }),
      "failed-precondition",
      "Pendaftaran peserta sudah ditutup.",
    );
    assert.deepEqual(await bacaPendaftar(pid, a.uid), sebelum);
  });

  test("jendela yang sudah tutup tetap lebih dulu daripada berakhir (urutan galat: periode)", async () => {
    const pid = await semaiBerakhir({ buka: waktu(-3 * HARI), tutup: waktu(-HARI) });
    const belum = await semaiBerakhir({ buka: waktu(2 * HARI), tutup: waktu(3 * HARI) });
    const a = await alur.akun("berakhir-urutan");
    await harapGalat(daftarPeserta(a, pid), "failed-precondition", "Pendaftaran peserta sudah ditutup.");
    await harapGalat(daftarPeserta(a, belum), "failed-precondition", "Pendaftaran peserta belum dibuka.", "belum dibuka didahulukan atas berakhir");
  });

  test("program yang belum berakhir (berakhir di masa depan atau kosong) tetap menerima pendaftaran", async () => {
    const depan = await semaiProgram({ berakhir: waktu(MENIT) });
    const kosong = await semaiProgram({ berakhir: null });
    const a = await alur.akun("berakhir-belum-a");
    const b = await alur.akun("berakhir-belum-b");
    assert.deepEqual(await daftarPeserta(a, depan), { status: "menunggu" });
    assert.deepEqual(await daftarPeserta(b, kosong), { status: "menunggu" });
  });
});

// ---------------------------------------------------------------------------------------------
// Kuota

describe("kuota", () => {
  test("kuota penuh ditolak untuk peserta dan staf; tidak ada jejak dan foto tidak tertinggal", async () => {
    const pid = await semaiProgram(
      { kuota: 2, jumlahPendaftar: 2 },
      { tentor: { kuota: 1 }, fasilitator: { kuota: 3 } },
    );
    await ubahProgram(pid, { jumlahTentor: 1, jumlahFasilitator: 3 });
    const a = await alur.akun("kuota-penuh");
    await harapGalat(daftarPeserta(a, pid), "resource-exhausted", "Kuota pendaftaran sudah penuh.", "peserta");
    await harapGalat(daftarStaf(a, pid, "tentor"), "resource-exhausted", "Kuota pendaftaran sudah penuh.", "tentor");
    await harapGalat(daftarStaf(a, pid, "fasilitator"), "resource-exhausted", "Kuota pendaftaran sudah penuh.", "fasilitator");
    await tidakAdaJejak(pid, a.uid);
    const program = await bacaProgram(pid);
    assert.equal(program.jumlahPendaftar, 2);
    assert.equal(program.jumlahTentor, 1);
    assert.equal(program.jumlahFasilitator, 3);
  });

  test("penghitung tiap peran terpisah: tentor penuh tidak menahan peserta dan fasilitator", async () => {
    const pid = await semaiProgram({ kuota: 5 }, { tentor: { kuota: 1 } });
    await ubahProgram(pid, { jumlahTentor: 1 });
    const t = await alur.akun("kuota-pisah-t");
    const f = await alur.akun("kuota-pisah-f");
    const p = await alur.akun("kuota-pisah-p");
    await harapGalat(daftarStaf(t, pid, "tentor"), "resource-exhausted", "Kuota pendaftaran sudah penuh.");
    assert.deepEqual(await daftarStaf(f, pid, "fasilitator"), { status: "menunggu" });
    assert.deepEqual(await daftarPeserta(p, pid), { status: "menunggu" });
  });

  test("kuota hanya menahan pendaftar baru; yang sudah terdaftar tetap boleh mengubah data", async () => {
    const pid = await semaiProgram({ kuota: 1 });
    const a = await alur.akun("kuota-ubah-a");
    const b = await alur.akun("kuota-ubah-b");
    await daftarPeserta(a, pid);
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 1);
    await harapGalat(daftarPeserta(b, pid), "resource-exhausted", "Kuota pendaftaran sudah penuh.");
    assert.deepEqual(await daftarPeserta(a, pid, { data: dataPeserta({ kota: "Kota Lain" }) }), { status: "menunggu" });
    assert.equal((await bacaPendaftar(pid, a.uid)).data.kota, "Kota Lain");
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 1);
  });

  test("kuota kosong, nol, atau bukan angka di bimbel dianggap penuh (tidak ada tanpa batas)", async () => {
    const nol = await semaiProgram({ kuota: 0 });
    const kosong = await semaiProgram({ kuota: null });
    const staf = await semaiProgram({}, { tentor: { kuota: null }, fasilitator: { kuota: 0 } });
    const a = await alur.akun("kuota-kosong");
    await harapGalat(daftarPeserta(a, nol), "resource-exhausted", "Kuota pendaftaran sudah penuh.", "nol");
    await harapGalat(daftarPeserta(a, kosong), "resource-exhausted", "Kuota pendaftaran sudah penuh.", "null");
    await harapGalat(daftarStaf(a, staf, "tentor"), "resource-exhausted", "Kuota pendaftaran sudah penuh.", "tentor null");
    await harapGalat(daftarStaf(a, staf, "fasilitator"), "resource-exhausted", "Kuota pendaftaran sudah penuh.", "fasilitator 0");
    for (const pid of [nol, kosong, staf]) await tidakAdaJejak(pid, a.uid);
  });
});

// ---------------------------------------------------------------------------------------------
// Satu orang satu peran, satu program

describe("satu peran per program", () => {
  test("peran kedua di program yang sama ditolak; foto dan data pertama tidak tersentuh", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("peran-kedua");
    await daftarStaf(a, pid, "tentor", { foto: fotoJpeg(2048, 1) });
    const foto = await unduhFoto(pid, a.uid);
    const anggota = await bacaAnggota(a.uid);

    const pesan = "Kamu sudah mendaftar sebagai tentor di program ini.";
    await harapGalat(daftarStaf(a, pid, "fasilitator", { foto: fotoJpeg(2048, 9) }), "failed-precondition", pesan, "fasilitator");
    await harapGalat(daftarPeserta(a, pid, { foto: fotoJpeg(2048, 9) }), "failed-precondition", pesan, "peserta");

    assert.ok((await unduhFoto(pid, a.uid)).equals(foto), "foto tidak ditimpa oleh percobaan yang ditolak");
    assert.deepEqual(await bacaAnggota(a.uid), anggota);
    assert.equal((await bacaPendaftar(pid, a.uid)).peran, "tentor");
    const program = await bacaProgram(pid);
    assert.equal(program.jumlahTentor, 1);
    assert.equal(program.jumlahFasilitator, 0);
    assert.equal(program.jumlahPendaftar, 0);
  });

  test("dokumen lama tanpa peran dibaca sebagai peserta: peran staf ditolak", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("peran-lama");
    const lama = pendaftarSeed(pid, a.uid);
    delete lama.peran;
    await alur.seed((db) => setDoc(doc(db, `program/${pid}/pendaftar/${a.uid}`), lama));
    await harapGalat(daftarStaf(a, pid, "tentor"), "failed-precondition", "Kamu sudah mendaftar sebagai peserta di program ini.");
  });
});

// ---------------------------------------------------------------------------------------------
// Kunci keanggotaan (satu program aktif per orang)

describe("kunci keanggotaan", () => {
  test("program lain yang masih aktif menolak; pendaftar, foto, dan penghitung program kedua bersih", async () => {
    const p1 = await semaiProgram({ judul: "Bimbel Pertama Aktif" });
    const p2 = await semaiProgram({ judul: "Bimbel Kedua" });
    const a = await alur.akun("kunci-lain");
    await daftarPeserta(a, p1);
    const anggota = await bacaAnggota(a.uid);

    await harapGalat(daftarPeserta(a, p2), "failed-precondition", "Kamu masih terdaftar di program lain: Bimbel Pertama Aktif.");
    await harapGalat(daftarStaf(a, p2, "tentor"), "failed-precondition", "Kamu masih terdaftar di program lain: Bimbel Pertama Aktif.", "staf juga terkunci");
    assert.equal(await bacaPendaftar(p2, a.uid), undefined);
    assert.equal(await adaFoto(p2, a.uid), false, "foto program kedua dihapus kembali");
    assert.equal(await adaFoto(p1, a.uid), true, "foto program pertama utuh");
    assert.deepEqual(await bacaAnggota(a.uid), anggota);
    const program2 = await bacaProgram(p2);
    assert.equal(program2.jumlahPendaftar, 0);
    assert.equal(program2.jumlahTentor, 0);
  });

  test("program lama berstatus draf tetap mengunci", async () => {
    const lama = await semaiProgram({ judul: "Bimbel Draf Lama", status: "draf" });
    const baru = await semaiProgram();
    const a = await alur.akun("kunci-draf");
    await semaiAnggota(a.uid, lama);
    await harapGalat(daftarPeserta(a, baru), "failed-precondition", "Kamu masih terdaftar di program lain: Bimbel Draf Lama.");
    assert.equal((await bacaAnggota(a.uid)).programId, lama);
  });

  test("program lama yang sudah berakhir dikunci-timpa: selesai, berakhir terlewat, dihapus, atau hilang", async () => {
    const keadaan = {
      selesai: { status: "selesai" },
      "berakhir terlewat": { berakhir: waktu(-HARI) },
      dihapus: { status: "dihapus" },
    };
    for (const [nama, lebih] of Object.entries(keadaan)) {
      const lama = await semaiProgram({ judul: `Bimbel Lama ${nama}`, ...lebih });
      const baru = await semaiProgram({ judul: `Bimbel Baru ${nama}` });
      const a = await alur.akun(`kunci-timpa-${nama.slice(0, 4)}`);
      await semaiAnggota(a.uid, lama, { peran: "tentor", status: "diterima", mapel: ["pu"], nama: "Nama Lama" });
      const dibuatLama = ms((await bacaAnggota(a.uid)).dibuat);
      assert.deepEqual(await daftarPeserta(a, baru), { status: "menunggu" }, nama);
      const k = await bacaAnggota(a.uid);
      assert.equal(k.programId, baru, nama);
      assert.equal(k.peran, "peserta", nama);
      assert.equal(k.status, "menunggu", nama);
      assert.deepEqual(k.mapel, [], nama);
      assert.equal(k.nama, "Siti Aminah", nama);
      assert.ok(ms(k.dibuat) > dibuatLama, `${nama}: keanggotaan ditimpa seluruhnya (dibuat baru)`);
    }
    // Program lama hilang sama sekali.
    const baru = await semaiProgram();
    const b = await alur.akun("kunci-timpa-hilang");
    await semaiAnggota(b.uid, "program-yang-tidak-ada");
    assert.deepEqual(await daftarPeserta(b, baru), { status: "menunggu" });
    assert.equal((await bacaAnggota(b.uid)).programId, baru);
  });

  test("keanggotaan rusak (programId kosong atau tidak aman) ditimpa", async () => {
    const baru = await semaiProgram();
    const a = await alur.akun("kunci-rusak");
    await alur.seed((db) => setDoc(doc(db, `keanggotaan/${a.uid}`), { uid: a.uid, programId: "", peran: "peserta", status: "menunggu" }));
    assert.deepEqual(await daftarPeserta(a, baru), { status: "menunggu" });
    assert.equal((await bacaAnggota(a.uid)).programId, baru);
    const b = await alur.akun("kunci-rusak-b");
    const baru2 = await semaiProgram();
    await alur.seed((db) => setDoc(doc(db, `keanggotaan/${b.uid}`), { uid: b.uid, programId: "../program", peran: "peserta", status: "menunggu" }));
    assert.deepEqual(await daftarPeserta(b, baru2), { status: "menunggu" });
    assert.equal((await bacaAnggota(b.uid)).programId, baru2);
  });

  test("'sama': kirim ulang ke program yang sama tidak menulis keanggotaan dan tidak menaikkan penghitung", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("kunci-sama");
    await daftarPeserta(a, pid);
    const sebelum = await bacaAnggota(a.uid);
    const programSebelum = await bacaProgram(pid);
    for (let i = 0; i < 3; i++) assert.deepEqual(await daftarPeserta(a, pid, { data: dataPeserta({ nama: `Siti Aminah ${i}` }) }), { status: "menunggu" });
    const sesudah = await bacaAnggota(a.uid);
    assert.deepEqual(sesudah, sebelum, "keanggotaan tidak ditulis ulang (nama dan diperbarui tetap)");
    assert.equal(sesudah.nama, "Siti Aminah");
    const programSesudah = await bacaProgram(pid);
    assert.equal(programSesudah.jumlahPendaftar, programSebelum.jumlahPendaftar);
    assert.equal((await bacaPendaftar(pid, a.uid)).data.nama, "Siti Aminah 2");
  });

  test("keanggotaan menunjuk program ini tetapi pendaftarnya belum ada: ditulis ulang mengikuti pendaftar baru", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("kunci-janggal");
    await semaiAnggota(a.uid, pid, { status: "diterima", kelas: "A", nama: "Sisa Lama" });
    assert.deepEqual(await daftarPeserta(a, pid), { status: "menunggu" });
    const k = await bacaAnggota(a.uid);
    assert.equal(k.status, "menunggu");
    assert.equal(k.kelas, null);
    assert.equal(k.nama, "Siti Aminah");
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 1);
  });

  test("urutan galat: kuota didahulukan atas kunci", async () => {
    const lain = await semaiProgram({ judul: "Bimbel Pengunci" });
    const penuh = await semaiProgram({ kuota: 1, jumlahPendaftar: 1 });
    const a = await alur.akun("kunci-urutan");
    await semaiAnggota(a.uid, lain);
    await harapGalat(daftarPeserta(a, penuh), "resource-exhausted", "Kuota pendaftaran sudah penuh.");
  });
});

// ---------------------------------------------------------------------------------------------
// Kirim ulang dan pendaftar ditolak

describe("kirim ulang dan penolakan", () => {
  test("kirim ulang mengubah data dan setuju.pada, bukan status, dibuat, atau penghitung", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("ulang-data");
    await daftarPeserta(a, pid);
    const pertama = await bacaPendaftar(pid, a.uid);
    const hasil = await daftarPeserta(a, pid, { data: dataPeserta({ alamat: "Jalan Contoh Nomor 3, Kota Contoh", nama: "Siti Aminah Putri" }) });
    assert.deepEqual(hasil, { status: "menunggu" });
    const kedua = await bacaPendaftar(pid, a.uid);
    assert.equal(kedua.data.alamat, "Jalan Contoh Nomor 3, Kota Contoh");
    assert.equal(kedua.data.nama, "Siti Aminah Putri");
    assert.equal(ms(kedua.dibuat), ms(pertama.dibuat));
    assert.ok(ms(kedua.diperbarui) >= ms(pertama.diperbarui));
    assert.ok(ms(kedua.data.setuju.pada) >= ms(pertama.data.setuju.pada));
    assert.equal(kedua.status, "menunggu");
    assert.equal(kedua.uid, a.uid);
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 1);
    assert.equal((await alur.baca(`pengguna/${a.uid}`)).alamat, "Jalan Contoh Nomor 3, Kota Contoh");
  });

  test("pendaftar yang sudah diputuskan admin (diterima, kelas A) tetap diterima dan berkelas saat kirim ulang", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("ulang-diterima");
    await daftarPeserta(a, pid);
    await alur.seed(async (db) => {
      await updateDoc(doc(db, `program/${pid}/pendaftar/${a.uid}`), { status: "diterima", kelas: "A", catatanAdmin: "Lengkap." });
      await updateDoc(doc(db, `keanggotaan/${a.uid}`), { status: "diterima", kelas: "A" });
    });
    assert.deepEqual(await daftarPeserta(a, pid, { data: dataPeserta({ kota: "Kota Pindah" }) }), { status: "diterima" });
    const p = await bacaPendaftar(pid, a.uid);
    assert.equal(p.status, "diterima");
    assert.equal(p.kelas, "A");
    assert.equal(p.catatanAdmin, "Lengkap.");
    assert.equal(p.data.kota, "Kota Pindah");
    const k = await bacaAnggota(a.uid);
    assert.equal(k.status, "diterima");
    assert.equal(k.kelas, "A");
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 1);
  });

  test("ditolak bersifat lengket per program; foto kiriman tidak ditulis; bebas di program lain", async () => {
    const pid = await semaiProgram();
    const lain = await semaiProgram();
    const a = await alur.akun("ditolak-lengket");
    await semaiPendaftar(pid, a.uid, { status: "ditolak" });
    await harapGalat(daftarPeserta(a, pid), "failed-precondition", "Pendaftaranmu di program ini tidak diterima.", "peserta");
    await harapGalat(daftarStaf(a, pid, "tentor"), "failed-precondition", "Pendaftaranmu di program ini tidak diterima.", "peran lain pun ditolak");
    assert.equal(await adaFoto(pid, a.uid), false, "foto kiriman tidak ditulis");
    assert.equal((await bacaPendaftar(pid, a.uid)).status, "ditolak");
    // Orangnya bebas di program lain.
    assert.deepEqual(await daftarPeserta(a, lain), { status: "menunggu" });
    assert.equal((await bacaAnggota(a.uid)).programId, lain);
  });

  test("kirim ulang serentak dari akun yang sama (klik ganda): satu pendaftar, penghitung 1, foto ada", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("ulang-ganda");
    const hasil = await Promise.all([1, 2, 3].map(() => galatDari(daftarPeserta(a, pid))));
    for (const g of hasil) assert.ok(g === null || g.code === "aborted", `galat tak terduga: ${g?.code} ${g?.message}`);
    assert.ok(hasil.some((g) => g === null), "setidaknya satu berhasil");
    assert.deepEqual(await daftarPeserta(a, pid), { status: "menunggu" });
    assert.ok(await bacaPendaftar(pid, a.uid));
    assert.equal((await bacaAnggota(a.uid)).programId, pid);
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 1);
    assert.equal(await adaFoto(pid, a.uid), true);
    assert.equal((await alur.bacaKoleksi(`program/${pid}/pendaftar`)).length, 1);
  });

  test("kunci di dalam data pendaftaran tidak bisa menyetel status, peran, kelas, atau jalur foto; hanya kunci sah yang tersimpan", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("data-berlebih");
    const data = dataPeserta({
      status: "diterima",
      peran: "admin",
      catatanAdmin: "sudah beres",
      fotoPath: "foto/lain/lain/formal",
      uid: "orang-lain",
      programId: "program-lain",
      diputuskanOleh: "admin-palsu",
      setuju: { data: true, rekaman: true, kontrak: true, versi: S.VERSI_KEBIJAKAN, pada: 0, diterima: true },
    });
    assert.deepEqual(await daftarPeserta(a, pid, { data }), { status: "menunggu" });
    const p = await bacaPendaftar(pid, a.uid);
    assert.equal(p.status, "menunggu");
    assert.equal(p.peran, "peserta");
    assert.equal(p.catatanAdmin, "");
    assert.equal(p.uid, a.uid);
    assert.equal(p.programId, pid);
    assert.equal(p.fotoPath, jalurFoto(pid, a.uid));
    assert.equal("diputuskanOleh" in p, false);
    const kunciSah = ["alamat", "eligibleSnbp", "kelas", "kota", "minat", "motivasi", "nama", "noHp", "nomorSnbp", "sekolah", "setuju", "tanggalLahir"];
    assert.deepEqual(Object.keys(p.data).sort(), kunciSah.sort());
    assert.deepEqual(Object.keys(p.data.setuju).sort(), ["data", "kontrak", "pada", "rekaman", "versi"]);
    assert.ok(ms(p.data.setuju.pada) > 1_000_000_000_000, "setuju.pada ditulis server, bukan nilai kiriman");
  });
});

// ---------------------------------------------------------------------------------------------
// Seminar: perilaku lama tetap (tanpa peran, foto, dan keanggotaan)

describe("seminar", () => {
  test("seleksi otomatis: langsung diterima; tanpa peran, foto, atau keanggotaan; profil terisi seperti dulu", async () => {
    const pid = await semaiSeminar();
    const a = await alur.akun("seminar-ok");
    const hasil = await daftarSeminar(a, pid);
    assert.deepEqual(hasil, { status: "diterima" });
    assert.deepEqual(S.periksaKeluaran("daftarProgram", hasil), []);

    const p = await bacaPendaftar(pid, a.uid);
    assert.deepEqual(S.periksaBentukDokumen("pendaftar", p, a.uid), []);
    assert.equal(p.jenis, "seminar");
    assert.equal(p.status, "diterima");
    assert.equal(p.kelas, null);
    assert.equal("peran" in p, false);
    assert.equal("fotoPath" in p, false);
    assert.deepEqual(p.data, dataSeminar());
    assert.equal(await bacaAnggota(a.uid), undefined, "seminar tidak menyentuh keanggotaan");
    assert.equal(await adaFoto(pid, a.uid), false);
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 1);

    const profil = await alur.baca(`pengguna/${a.uid}`);
    assert.equal(profil.alamat, "Jl. Raya Dukun 1");
    assert.deepEqual(profil.minat, dataSeminar().minat);
    for (const kunci of ["tanggalLahir", "eligibleSnbp", "nomorSnbp", "wali"]) assert.equal(kunci in profil, false, kunci);
    for (const kunci of Object.keys(profil)) assert.ok(KUNCI_PROFIL.includes(kunci), `kunci profil di luar whitelist: ${kunci}`);
  });

  test("seleksi manual: menunggu", async () => {
    const pid = await semaiSeminar({ seleksi: "manual" });
    const a = await alur.akun("seminar-manual");
    assert.deepEqual(await daftarSeminar(a, pid), { status: "menunggu" });
    assert.equal((await bacaPendaftar(pid, a.uid)).status, "menunggu");
  });

  test("foto dan peran selain peserta ditolak; galat data mendahului galat foto", async () => {
    const pid = await semaiSeminar();
    const a = await alur.akun("seminar-foto");
    await harapGalat(daftarSeminar(a, pid, { foto: fotoJpeg() }), "invalid-argument", "Seminar tidak memakai foto.", "foto");
    await harapGalat(daftarSeminar(a, pid, { foto: kirimFoto("image/png", buatBerkas(PNG)) }), "invalid-argument", "Seminar tidak memakai foto.", "foto png");
    await harapGalat(
      daftarSeminar(a, pid, { data: dataSeminar({ alamat: "" }), foto: fotoJpeg() }),
      "invalid-argument",
      "Alamat wajib diisi.",
      "galat data mendahului galat foto",
    );
    for (const peran of ["tentor", "fasilitator"]) {
      await harapGalat(daftarSeminar(a, pid, { peran }), "invalid-argument", "Seminar hanya untuk peserta.", peran);
    }
    await tidakAdaJejak(pid, a.uid);
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 0);
    assert.deepEqual(await daftarSeminar(a, pid, { peran: "peserta" }), { status: "diterima" }, "peran peserta eksplisit sah");
  });

  test("bebas dari kunci: orang yang terkunci di bimbel aktif tetap bisa daftar seminar, dan sebaliknya", async () => {
    const bimbel = await semaiProgram({ judul: "Bimbel Pengunci Seminar" });
    const seminar = await semaiSeminar();
    const a = await alur.akun("seminar-kunci");
    await daftarPeserta(a, bimbel);
    const anggota = await bacaAnggota(a.uid);
    assert.deepEqual(await daftarSeminar(a, seminar), { status: "diterima" });
    assert.deepEqual(await bacaAnggota(a.uid), anggota, "keanggotaan bimbel tidak berubah");
    assert.equal(await adaFoto(seminar, a.uid), false);

    const b = await alur.akun("seminar-kunci-b");
    await daftarSeminar(b, seminar);
    assert.deepEqual(await daftarPeserta(b, bimbel), { status: "menunggu" });
    assert.equal((await bacaAnggota(b.uid)).programId, bimbel);
  });

  test("kuota seminar: kosong atau 0 tanpa batas; di atas 0 menjaga penghitung", async () => {
    const nol = await semaiSeminar({ kuota: 0, jumlahPendaftar: 50 });
    const kosong = await semaiSeminar({ kuota: null, jumlahPendaftar: 50 });
    const hilang = await semaiSeminar({ jumlahPendaftar: 50 });
    await alur.seed((db) => updateDoc(doc(db, `program/${hilang}`), { kuota: deleteField() }));
    const batas = await semaiSeminar({ kuota: 1 });
    const a = await alur.akun("seminar-kuota-a");
    const b = await alur.akun("seminar-kuota-b");
    for (const [nama, id] of [["kuota 0", nol], ["kuota null", kosong], ["tanpa kuota", hilang]]) {
      assert.deepEqual(await daftarSeminar(a, id), { status: "diterima" }, nama);
      assert.equal((await bacaProgram(id)).jumlahPendaftar, 51, nama);
    }
    assert.deepEqual(await daftarSeminar(a, batas), { status: "diterima" });
    await harapGalat(daftarSeminar(b, batas), "resource-exhausted", "Kuota pendaftaran sudah penuh.");
    assert.equal(await bacaPendaftar(batas, b.uid), undefined);
    // Yang sudah terdaftar tetap boleh mengubah datanya walau kuota penuh.
    assert.deepEqual(await daftarSeminar(a, batas, { data: dataSeminar({ kota: "Surabaya" }) }), { status: "diterima" });
    assert.equal((await bacaProgram(batas)).jumlahPendaftar, 1);
  });

  test("jendela: belum dibuka dan sudah ditutup memakai kalimat lama tanpa peran", async () => {
    const belum = await semaiSeminar({ buka: waktu(2 * HARI), tutup: waktu(3 * HARI) });
    const tutup = await semaiSeminar({ buka: waktu(-3 * HARI), tutup: waktu(-HARI) });
    const a = await alur.akun("seminar-jendela");
    await harapGalat(daftarSeminar(a, belum), "failed-precondition", "Pendaftaran belum dibuka.");
    await harapGalat(daftarSeminar(a, tutup), "failed-precondition", "Pendaftaran sudah ditutup.");
    assert.equal(await bacaPendaftar(belum, a.uid), undefined);
    assert.equal(await bacaPendaftar(tutup, a.uid), undefined);
  });

  test("kirim ulang mengubah data saja; ditolak bersifat lengket", async () => {
    const pid = await semaiSeminar();
    const a = await alur.akun("seminar-ulang");
    await daftarSeminar(a, pid);
    assert.deepEqual(await daftarSeminar(a, pid, { data: dataSeminar({ alamat: "Jl. Baru 22, Gresik" }) }), { status: "diterima" });
    assert.equal((await bacaPendaftar(pid, a.uid)).data.alamat, "Jl. Baru 22, Gresik");
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 1);
    await alur.seed((db) => updateDoc(doc(db, `program/${pid}/pendaftar/${a.uid}`), { status: "ditolak" }));
    await harapGalat(daftarSeminar(a, pid), "failed-precondition", "Pendaftaranmu di program ini tidak diterima.");
  });

  test("validasi data seminar tetap seperti semula", async () => {
    const pid = await semaiSeminar();
    const a = await alur.akun("seminar-validasi");
    const kasus = [
      [{ nama: "" }, "Nama wajib diisi."],
      [{ sekolah: "" }, "Asal sekolah wajib diisi."],
      [{ kelas: "" }, "Kelas wajib diisi."],
      [{ noHp: "123" }, "Nomor HP tidak valid. Gunakan format 08xxxxxxxxxx."],
      [{ alamat: "ab" }, "Alamat wajib diisi."],
      [{ minat: [] }, "Isi minimal satu pilihan jurusan dan kampus."],
    ];
    for (const [lebih, pesan] of kasus) {
      await harapGalat(daftarSeminar(a, pid, { data: dataSeminar(lebih) }), "invalid-argument", pesan, pesan);
    }
    await tidakAdaJejak(pid, a.uid);
  });
});

// ---------------------------------------------------------------------------------------------
// batalDaftarProgram

const PESAN_DIPUTUSKAN = "Pendaftaran ini sudah diputuskan panitia. Hubungi panitia untuk membatalkan.";

describe("batalDaftarProgram", () => {
  test("peserta menunggu: batal kapan saja, juga setelah jendela ditutup; pendaftar, keanggotaan, foto, penghitung bersih", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("batal-menunggu");
    const lain = await alur.akun("batal-menunggu-lain");
    await daftarPeserta(a, pid);
    await daftarPeserta(lain, pid);
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 2);
    await ubahProgram(pid, { tutup: waktu(-MENIT) });

    const hasil = await batal(a, pid);
    assert.deepEqual(hasil, { dibatalkan: true });
    assert.deepEqual(S.periksaKeluaran("batalDaftarProgram", hasil), []);
    await tidakAdaJejak(pid, a.uid);
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 1);
    // Orang lain tidak tersentuh.
    assert.ok(await bacaPendaftar(pid, lain.uid));
    assert.equal((await bacaAnggota(lain.uid)).programId, pid);
    assert.equal(await adaFoto(pid, lain.uid), true);
  });

  test("setelah batal, daftar ulang berjalan dengan foto akun (A-142): foto akun tidak ikut terhapus saat batal", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("batal-ulang");
    await daftarPeserta(a, pid);
    await batal(a, pid);
    assert.equal(await adaFoto(pid, a.uid), false, "salinan di pendaftaran ikut terhapus");
    assert.equal(await adaFotoAkun(a.uid), true, "foto akun milik akun, bukan milik pendaftaran");
    assert.deepEqual(await daftarPeserta(a, pid, { foto: undefined }), { status: "menunggu" });
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 1);
    assert.ok((await unduhFoto(pid, a.uid)).equals(await unduhFotoAkun(a.uid)));
    assert.equal((await bacaAnggota(a.uid)).programId, pid);
  });

  test("yang sudah diputuskan panitia (diterima manual atau ditolak) tidak bisa batal dan tidak ada yang berubah", async () => {
    const pid = await semaiProgram({ jumlahPendaftar: 1 });
    const a = await alur.akun("batal-diputuskan");
    const b = await alur.akun("batal-ditolak");
    await semaiPendaftar(pid, a.uid, { status: "diterima", kelas: "A" });
    await semaiAnggota(a.uid, pid, { status: "diterima", kelas: "A" });
    await simpanFotoSeed(pid, a.uid);
    await semaiPendaftar(pid, b.uid, { status: "ditolak" });
    await simpanFotoSeed(pid, b.uid);
    await harapGalat(batal(a, pid), "failed-precondition", PESAN_DIPUTUSKAN, "diterima");
    await harapGalat(batal(b, pid), "failed-precondition", PESAN_DIPUTUSKAN, "ditolak");
    for (const u of [a, b]) {
      assert.ok(await bacaPendaftar(pid, u.uid), "pendaftar utuh");
      assert.equal(await adaFoto(pid, u.uid), true, "foto utuh");
    }
    assert.equal((await bacaAnggota(a.uid)).status, "diterima");
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 1);
  });

  test("diterima otomatis: boleh batal selama periode buka; di luar periode sudah diputuskan", async () => {
    const pid = await semaiProgram({ seleksi: "otomatis" });
    const a = await alur.akun("batal-otomatis-a");
    const b = await alur.akun("batal-otomatis-b");
    assert.deepEqual(await daftarPeserta(a, pid), { status: "diterima" });
    assert.deepEqual(await batal(a, pid), { dibatalkan: true });
    await tidakAdaJejak(pid, a.uid);
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 0);

    assert.deepEqual(await daftarPeserta(b, pid), { status: "diterima" });
    await ubahProgram(pid, { tutup: waktu(-MENIT) });
    await harapGalat(batal(b, pid), "failed-precondition", PESAN_DIPUTUSKAN, "sesudah tutup");
    await ubahProgram(pid, { buka: waktu(HARI), tutup: waktu(2 * HARI) });
    await harapGalat(batal(b, pid), "failed-precondition", PESAN_DIPUTUSKAN, "sebelum buka");
    assert.ok(await bacaPendaftar(pid, b.uid));
    assert.equal((await bacaAnggota(b.uid)).status, "diterima");
    assert.equal(await adaFoto(pid, b.uid), true);
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 1);
  });

  test("staf: batal menurunkan penghitung perannya sendiri dan tidak bergantung jendela; staf diterima sudah diputuskan", async () => {
    const pid = await semaiProgram();
    const t = await alur.akun("batal-tentor");
    const f = await alur.akun("batal-fasilitator");
    const d = await alur.akun("batal-tentor-diterima");
    await daftarStaf(t, pid, "tentor");
    await daftarStaf(f, pid, "fasilitator");
    await daftarStaf(d, pid, "tentor");
    await alur.seed(async (db) => {
      await updateDoc(doc(db, `program/${pid}/pendaftar/${d.uid}`), { status: "diterima" });
      await updateDoc(doc(db, `keanggotaan/${d.uid}`), { status: "diterima" });
    });
    assert.equal((await bacaProgram(pid)).jumlahTentor, 2);

    assert.deepEqual(await batal(t, pid), { dibatalkan: true });
    await tidakAdaJejak(pid, t.uid);
    let program = await bacaProgram(pid);
    assert.equal(program.jumlahTentor, 1);
    assert.equal(program.jumlahFasilitator, 1);
    assert.equal(program.jumlahPendaftar, 0);

    await ubahProgram(pid, { tutup: waktu(-MENIT) }); // jendela peserta tidak ada hubungannya dengan staf
    assert.deepEqual(await batal(f, pid), { dibatalkan: true });
    assert.equal((await bacaProgram(pid)).jumlahFasilitator, 0);
    await harapGalat(batal(d, pid), "failed-precondition", PESAN_DIPUTUSKAN, "tentor diterima");
    program = await bacaProgram(pid);
    assert.equal(program.jumlahTentor, 1);
    assert.ok(await bacaPendaftar(pid, d.uid));
  });

  test("keanggotaan yang menunjuk program lain tidak ikut terhapus (invarian 3)", async () => {
    const p1 = await semaiProgram({ judul: "Bimbel Utama" });
    const p2 = await semaiProgram({ judul: "Bimbel Kedua Batal", jumlahPendaftar: 1 });
    const a = await alur.akun("batal-lintas");
    await daftarPeserta(a, p1);
    const anggota = await bacaAnggota(a.uid);
    // Pendaftar di program kedua tanpa keanggotaan yang menunjuknya (mis. sisa data lama).
    await semaiPendaftar(p2, a.uid, { status: "menunggu" });
    await simpanFotoSeed(p2, a.uid);
    assert.deepEqual(await batal(a, p2), { dibatalkan: true });
    assert.equal(await bacaPendaftar(p2, a.uid), undefined);
    assert.equal(await adaFoto(p2, a.uid), false);
    assert.deepEqual(await bacaAnggota(a.uid), anggota, "keanggotaan program lain utuh");
    assert.equal(await adaFoto(p1, a.uid), true);
    assert.equal((await bacaProgram(p2)).jumlahPendaftar, 0);
    assert.equal((await bacaProgram(p1)).jumlahPendaftar, 1);
  });

  test("penghitung tidak turun di bawah nol", async () => {
    const pid = await semaiProgram({ jumlahPendaftar: 0 });
    const a = await alur.akun("batal-nol");
    await semaiPendaftar(pid, a.uid, { status: "menunggu" });
    assert.deepEqual(await batal(a, pid), { dibatalkan: true });
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 0);
  });

  test("belum terdaftar, program tidak ada, program yang sudah tidak aktif, dan batal kedua", async () => {
    const pid = await semaiProgram();
    const selesai = await semaiProgram({ status: "selesai" });
    const lewat = await semaiProgram({ berakhir: waktu(-HARI) });
    const a = await alur.akun("batal-galat");
    await harapGalat(batal(a, pid), "not-found", "Kamu belum terdaftar di program ini.", "belum terdaftar");
    await harapGalat(batal(a, "program-tidak-ada"), "not-found", "Program tidak ditemukan.", "program tidak ada");
    // Program draf atau dihapus dijawab seperti id yang tidak ada (tes "draf dan dihapus tersembunyi" di bawah).
    for (const [nama, id] of [["selesai", selesai], ["berakhir terlewat", lewat]]) {
      await semaiPendaftar(id, a.uid, { status: "menunggu" });
      await harapGalat(batal(a, id), "failed-precondition", "Program sudah tidak aktif. Pendaftaran tidak bisa dibatalkan.", nama);
      assert.ok(await bacaPendaftar(id, a.uid), `${nama}: pendaftar tidak dihapus`);
    }
    await daftarPeserta(a, pid);
    await batal(a, pid);
    await harapGalat(batal(a, pid), "not-found", "Kamu belum terdaftar di program ini.", "batal kedua");
  });

  test("program draf atau dihapus dijawab 'Program tidak ditemukan.' persis seperti id yang tidak ada; selesai dan berakhir tetap 'tidak aktif'", async () => {
    const draf = await semaiProgram({ status: "draf" });
    const drafBerakhir = await semaiProgram({ status: "draf", berakhir: waktu(-HARI) });
    const dihapus = await semaiProgram({ status: "dihapus" });
    const dihapusBerakhir = await semaiProgram({ status: "dihapus", berakhir: waktu(-HARI) });
    const selesai = await semaiProgram({ status: "selesai" });
    const lewat = await semaiProgram({ berakhir: waktu(-HARI) });
    const a = await alur.akun("batal-tersembunyi");
    const kosong = await alur.akun("batal-tersembunyi-kosong");

    const tidakAda = await harapGalat(batal(a, "program-tidak-ada"), "not-found", "Program tidak ditemukan.", "id tidak ada");
    for (const [nama, id] of [["draf", draf], ["draf berakhir", drafBerakhir], ["dihapus", dihapus], ["dihapus berakhir", dihapusBerakhir]]) {
      // Tanpa pendaftar (tidak boleh membocorkan lewat "Kamu belum terdaftar di program ini.") dan dengan sisa pendaftar.
      const tanpaPendaftar = await harapGalat(batal(kosong, id), "not-found", "Program tidak ditemukan.", `${nama}, tanpa pendaftar`);
      assert.deepEqual(tanpaPendaftar, tidakAda, `${nama}: tak bisa dibedakan dari id yang tidak ada`);
      await semaiPendaftar(id, a.uid, { status: "menunggu" });
      const denganPendaftar = await harapGalat(batal(a, id), "not-found", "Program tidak ditemukan.", `${nama}, dengan pendaftar`);
      assert.deepEqual(denganPendaftar, tidakAda, `${nama}: sama dengan id yang tidak ada`);
      assert.ok(await bacaPendaftar(id, a.uid), `${nama}: pendaftar tidak disentuh`);
    }
    for (const [nama, id] of [["selesai", selesai], ["berakhir terlewat", lewat]]) {
      await semaiPendaftar(id, a.uid, { status: "menunggu" });
      await harapGalat(batal(a, id), "failed-precondition", "Program sudah tidak aktif. Pendaftaran tidak bisa dibatalkan.", nama);
    }
  });

  test("setelah batal: catatan internal admin dan salinan profil hilang; pendaftar, keanggotaan, foto, dan penghitung seperti semula", async () => {
    const pid = await semaiProgram();
    const lain = await semaiProgram({ judul: "Bimbel Lain Catatan" });
    const a = await alur.akun("batal-sisa");
    const kontrol = await alur.akun("batal-sisa-kontrol");
    await daftarPeserta(a, pid, { data: dataPesertaAnak() }); // memuat wali
    await daftarPeserta(kontrol, pid);
    const catatan = { uid: a.uid, teks: "Catatan rahasia seleksi: kurang aktif", diperbarui: waktu(-MENIT) };
    await alur.seed(async (db) => {
      await setDoc(doc(db, `program/${pid}/catatanInternal/${a.uid}`), catatan);
      await setDoc(doc(db, `program/${pid}/catatanInternal/${kontrol.uid}`), { ...catatan, uid: kontrol.uid });
      // Catatan di program LAIN tentang orang yang sama bukan urusan pembatalan di program ini.
      await setDoc(doc(db, `program/${lain}/catatanInternal/${a.uid}`), catatan);
    });
    const profil = await alur.baca(`pengguna/${a.uid}`);
    for (const kolom of ["noHp", "alamat", "tanggalLahir", "eligibleSnbp", "nomorSnbp", "minat", "wali"]) assert.ok(kolom in profil, `prasyarat: salinan ${kolom} ada`);
    assert.equal((await pindaiJejakProgram(pid, a.uid)).length > 0, true, "prasyarat: pemindai menemukan jejak sebelum batal");

    assert.deepEqual(await batal(a, pid), { dibatalkan: true });

    await tidakAdaJejak(pid, a.uid);
    assert.equal(await alur.baca(`program/${pid}/catatanInternal/${a.uid}`), undefined, "catatan internal dihapus");
    assert.deepEqual(await pindaiJejakProgram(pid, a.uid), [], "tidak ada jejak uid di dokumen program itu dan keanggotaan");
    const sesudah = await alur.baca(`pengguna/${a.uid}`);
    for (const kolom of ["noHp", "alamat", "tanggalLahir", "eligibleSnbp", "nomorSnbp", "minat", "wali"]) assert.equal(kolom in sesudah, false, `salinan ${kolom} dibersihkan`);
    for (const kolom of ["nama", "email", "peran", "sekolah", "kelas", "kota"]) assert.equal(sesudah[kolom], profil[kolom], `isian profil milik pengguna tetap: ${kolom}`);
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 1, "penghitung turun tepat satu (tidak dua kali)");
    assert.ok(await alur.baca(`program/${lain}/catatanInternal/${a.uid}`), "catatan di program lain tidak tersentuh");
    // Orang lain di program yang sama tidak tersentuh.
    assert.ok(await alur.baca(`program/${pid}/catatanInternal/${kontrol.uid}`));
    assert.ok(await bacaPendaftar(pid, kontrol.uid));
    assert.equal((await alur.baca(`pengguna/${kontrol.uid}`)).noHp, "081234567890");
  });

  test("salinan profil dipertahankan selama orang itu masih terdaftar di program lain (seminar); dibersihkan setelah pendaftaran terakhir batal", async () => {
    const bimbel = await semaiProgram();
    const seminar = await semaiSeminar();
    const a = await alur.akun("batal-profil-lain");
    await daftarPeserta(a, bimbel);
    await daftarSeminar(a, seminar);
    await alur.seed(async (db) => {
      await setDoc(doc(db, `program/${bimbel}/catatanInternal/${a.uid}`), { uid: a.uid, teks: "Catatan bimbel", diperbarui: waktu(-MENIT) });
      await setDoc(doc(db, `program/${seminar}/catatanInternal/${a.uid}`), { uid: a.uid, teks: "Catatan seminar", diperbarui: waktu(-MENIT) });
    });

    await batal(a, bimbel);
    assert.equal(await alur.baca(`program/${bimbel}/catatanInternal/${a.uid}`), undefined, "catatan program yang dibatalkan hilang");
    const masihTerdaftar = await alur.baca(`pengguna/${a.uid}`);
    assert.equal(masihTerdaftar.noHp, "081234567890", "masih terdaftar di seminar: salinan profil tetap");
    assert.ok("alamat" in masihTerdaftar && "minat" in masihTerdaftar);
    assert.ok(await alur.baca(`program/${seminar}/catatanInternal/${a.uid}`), "catatan seminar tidak tersentuh");

    await batal(a, seminar);
    assert.equal(await alur.baca(`program/${seminar}/catatanInternal/${a.uid}`), undefined, "seminar juga dibersihkan setelah batal");
    const bersih = await alur.baca(`pengguna/${a.uid}`);
    for (const kolom of ["noHp", "alamat", "tanggalLahir", "eligibleSnbp", "nomorSnbp", "minat", "wali"]) assert.equal(kolom in bersih, false, `salinan ${kolom} dibersihkan setelah pendaftaran terakhir batal`);
    assert.equal(bersih.nama, "Adik Pejuang", "nama dan isian profil lain milik pengguna tetap (salinan terakhir dari pendaftaran seminar)");
    assert.deepEqual(await pindaiJejakProgram(seminar, a.uid), []);
    assert.deepEqual(await pindaiJejakProgram(bimbel, a.uid), []);
  });

  test("seminar: batal membersihkan catatan internal dan salinan profil", async () => {
    const seminar = await semaiSeminar({ seleksi: "manual" });
    const a = await alur.akun("batal-seminar-sisa");
    await daftarSeminar(a, seminar);
    await alur.seed((db) => setDoc(doc(db, `program/${seminar}/catatanInternal/${a.uid}`), { uid: a.uid, teks: "Catatan seminar", diperbarui: waktu(-MENIT) }));
    assert.equal((await alur.baca(`pengguna/${a.uid}`)).noHp, "081234567890", "prasyarat: salinan ada");

    assert.deepEqual(await batal(a, seminar), { dibatalkan: true });
    assert.equal(await bacaPendaftar(seminar, a.uid), undefined);
    assert.equal(await alur.baca(`program/${seminar}/catatanInternal/${a.uid}`), undefined);
    const profil = await alur.baca(`pengguna/${a.uid}`);
    for (const kolom of ["noHp", "alamat", "minat"]) assert.equal(kolom in profil, false, `salinan ${kolom} dibersihkan`);
    assert.equal(profil.sekolah, "SMAN 1 Dukun", "isian profil milik pengguna tetap");
    assert.equal((await bacaProgram(seminar)).jumlahPendaftar, 0);
    assert.deepEqual(await pindaiJejakProgram(seminar, a.uid), []);
  });

  test("peserta diterima otomatis yang punya skor, absen, abstrak, koreksi, dan kunci percobaan lalu batal: semuanya hilang (tidak tertinggal di papan peringkat); peserta lain dan seminar tidak terdampak", async () => {
    const pid = await semaiProgram({ seleksi: "otomatis" });
    const seminar = await semaiSeminar();
    const a = await alur.akun("batal-kegiatan");
    const kontrol = await alur.akun("batal-kegiatan-kontrol");
    assert.deepEqual(await daftarPeserta(a, pid), { status: "diterima" });
    assert.deepEqual(await daftarPeserta(kontrol, pid), { status: "diterima" });
    await daftarSeminar(kontrol, seminar);
    const kegiatan = (uid) => [
      [`program/${pid}/skor/${uid}`, { uid, nama: "Adik P.", kelas: null, poin: 19, hadir: 1, lintas: 0, bonus: 2, abstrak: 5, koreksi: 2, diperbarui: waktu(-MENIT) }],
      [`program/${pid}/absen/A_pu_1_${uid}`, { uid, programId: pid, pertemuanId: "A_pu_1", mapel: "pu", fase: 1, kelasAsal: "A", kelasPertemuan: "A", lintasKelas: false, waktu: waktu(-MENIT), poinDasar: 10, poinBonus: 2 }],
      [`program/${pid}/abstrak/A_pu_2_${uid}`, { uid, pertemuanId: "A_pu_2", teks: "Ringkasan pertemuan. ".repeat(6), tautan: "", status: "diterima", catatan: "", poin: 5, dibuat: waktu(-MENIT), ditinjauOlehUid: null, ditinjauPada: waktu(-MENIT) }],
      [`program/${pid}/koreksi/k-${uid}`, { uid, delta: 2, alasan: "Koreksi contoh", olehUid: null, waktu: waktu(-MENIT) }],
      [`program/${pid}/pertemuan/A_pu_1/coba/${uid}`, { uid, bukaKe: 1, gagalBeruntun: 2, totalTebakan: 3, jumlahKunci: 0, sampai: null, terakhir: waktu(-MENIT) }],
    ];
    await alur.seed(async (db) => {
      await setDoc(doc(db, `program/${pid}/pertemuan/A_pu_1`), { kelas: "A", mapel: "pu", fase: 1, judul: "Pertemuan contoh" });
      for (const [jalur, data] of [...kegiatan(a.uid), ...kegiatan(kontrol.uid)]) await setDoc(doc(db, jalur), data);
    });
    for (const [jalur] of kegiatan(a.uid)) assert.ok(await alur.baca(jalur), `prasyarat: ${jalur} ada`);

    // Membatalkan seminar tidak menyentuh data kegiatan orang itu di bimbel.
    assert.deepEqual(await batal(kontrol, seminar), { dibatalkan: true });
    for (const [jalur] of kegiatan(kontrol.uid)) assert.ok(await alur.baca(jalur), `batal seminar: ${jalur} bimbel utuh`);
    assert.equal((await bacaAnggota(kontrol.uid)).programId, pid, "keanggotaan bimbel utuh");

    assert.deepEqual(await batal(a, pid), { dibatalkan: true });
    await tidakAdaJejak(pid, a.uid);
    for (const [jalur] of kegiatan(a.uid)) assert.equal(await alur.baca(jalur), undefined, `${jalur} dihapus`);
    assert.deepEqual((await alur.bacaKoleksi(`program/${pid}/skor`)).map((d) => d.id), [kontrol.uid], "papan peringkat hanya memuat peserta yang masih terdaftar");
    assert.deepEqual(await pindaiJejakProgram(pid, a.uid), [], "tidak ada jejak uid di program itu");
    // Peserta lain dan dokumen pertemuan tidak tersentuh; penghitung turun tepat satu.
    for (const [jalur, data] of kegiatan(kontrol.uid)) assert.equal((await alur.baca(jalur))?.uid, data.uid, `${jalur} milik peserta lain utuh`);
    assert.ok(await alur.baca(`program/${pid}/pertemuan/A_pu_1`), "dokumen pertemuan utuh");
    assert.ok(await bacaPendaftar(pid, kontrol.uid));
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 1);
  });

  test("profil yang sudah hilang atau tanpa salinan: batal tetap berhasil dan tidak membuat profil", async () => {
    const pid = await semaiProgram({ jumlahPendaftar: 1 });
    const a = await alur.akun("batal-tanpa-salinan");
    await semaiPendaftar(pid, a.uid, { status: "menunggu" });
    assert.equal("noHp" in (await alur.baca(`pengguna/${a.uid}`)), false, "prasyarat: profil tanpa salinan");
    assert.deepEqual(await batal(a, pid), { dibatalkan: true });
    assert.equal(await bacaPendaftar(pid, a.uid), undefined);

    const b = await alur.akun("batal-profil-hilang");
    await semaiPendaftar(pid, b.uid, { status: "menunggu" });
    await alur.seed((db) => deleteDoc(doc(db, `pengguna/${b.uid}`)));
    assert.deepEqual(await batal(b, pid), { dibatalkan: true });
    assert.equal(await alur.baca(`pengguna/${b.uid}`), undefined, "profil tidak dibuat diam-diam oleh pembersihan");
  });

  test("batal dua kali berturut-turut: yang kedua ditolak 'belum terdaftar' dan pembersihan tidak mengurangi apa pun lagi", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("batal-ulang-bersih");
    const lain = await alur.akun("batal-ulang-bersih-lain");
    await daftarPeserta(a, pid);
    await daftarPeserta(lain, pid);
    await alur.seed((db) => setDoc(doc(db, `program/${pid}/catatanInternal/${a.uid}`), { uid: a.uid, teks: "Catatan", diperbarui: waktu(-MENIT) }));
    await batal(a, pid);
    await harapGalat(batal(a, pid), "not-found", "Kamu belum terdaftar di program ini.");
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 1);
    assert.ok(await bacaPendaftar(pid, lain.uid));
    assert.equal(await adaFoto(pid, lain.uid), true);
  });

  test("seminar: semantik lama (periode buka; menunggu atau diterima otomatis); keanggotaan tidak disentuh", async () => {
    const otomatis = await semaiSeminar();
    const manual = await semaiSeminar({ seleksi: "manual" });
    const bimbel = await semaiProgram();
    const a = await alur.akun("batal-seminar");
    await daftarSeminar(a, otomatis);
    await daftarSeminar(a, manual);
    await daftarPeserta(a, bimbel);
    const anggota = await bacaAnggota(a.uid);

    assert.deepEqual(await batal(a, otomatis), { dibatalkan: true });
    assert.equal(await bacaPendaftar(otomatis, a.uid), undefined);
    assert.equal((await bacaProgram(otomatis)).jumlahPendaftar, 0);
    assert.deepEqual(await bacaAnggota(a.uid), anggota, "keanggotaan bimbel utuh");
    assert.equal(await adaFoto(bimbel, a.uid), true, "foto bimbel utuh");

    const refManual = (db) => doc(db, `program/${manual}/pendaftar/${a.uid}`);
    await alur.seed((db) => updateDoc(refManual(db), { status: "diterima" }));
    await harapGalat(batal(a, manual), "failed-precondition", PESAN_DIPUTUSKAN, "diterima panitia");
    await alur.seed((db) => updateDoc(refManual(db), { status: "menunggu" }));
    await ubahProgram(manual, { tutup: waktu(-MENIT) });
    await harapGalat(batal(a, manual), "failed-precondition", "Pendaftaran sudah ditutup.", "setelah tutup");
    assert.ok(await bacaPendaftar(manual, a.uid));
    assert.equal((await bacaProgram(manual)).jumlahPendaftar, 1);
  });
});

// ---------------------------------------------------------------------------------------------
// ambilFoto

describe("ambilFoto", () => {
  test("pemilik mengambil fotonya sendiri (tanpa uid atau dengan uid sendiri); isi dan tipe sama", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("foto-pemilik");
    const byte = buatBerkas(PNG, 5000, 7);
    await daftarPeserta(a, pid, { foto: kirimFoto("image/png", byte) });
    for (const data of [{ programId: pid }, { programId: pid, uid: a.uid }]) {
      const hasil = await ambilFoto(a, data);
      assert.deepEqual(S.periksaKeluaran("ambilFoto", hasil), []);
      assert.deepEqual(Object.keys(hasil).sort(), ["base64", "tipe"]);
      assert.equal(hasil.tipe, "image/png");
      assert.ok(Buffer.from(hasil.base64, "base64").equals(byte));
    }
  });

  test("foto terbesar (1.572.864 byte) bisa diambil utuh", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("foto-besar");
    await daftarPeserta(a, pid, { foto: fotoJpeg(MAKS_FOTO, 3) });
    const hasil = await ambilFoto(a, { programId: pid });
    assert.deepEqual(S.periksaKeluaran("ambilFoto", hasil), []);
    assert.ok(Buffer.from(hasil.base64, "base64").equals(buatBerkas(JPEG, MAKS_FOTO, 3)));
  });

  test("admin mengambil foto siapa pun, termasuk staf", async () => {
    const pid = await semaiProgram();
    const admin = await alur.akun("foto-admin", { admin: true });
    const a = await alur.akun("foto-admin-peserta");
    const t = await alur.akun("foto-admin-tentor");
    await daftarPeserta(a, pid, { foto: fotoJpeg(3000, 1) });
    await daftarStaf(t, pid, "tentor", { foto: kirimFoto("image/webp", buatBerkas(WEBP, 3000, 2)) });
    const h1 = await ambilFoto(admin, { programId: pid, uid: a.uid });
    assert.equal(h1.tipe, "image/jpeg");
    assert.ok(Buffer.from(h1.base64, "base64").equals(buatBerkas(JPEG, 3000, 1)));
    const h2 = await ambilFoto(admin, { programId: pid, uid: t.uid });
    assert.equal(h2.tipe, "image/webp");
    assert.ok(Buffer.from(h2.base64, "base64").equals(buatBerkas(WEBP, 3000, 2)));
  });

  test("orang lain ditolak, juga staf program itu, dan juga saat foto tidak ada (peran diperiksa lebih dulu)", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("foto-korban");
    const lain = await alur.akun("foto-penyusup");
    const staf = await alur.akun("foto-staf");
    const tanpaFoto = await alur.akun("foto-tanpa-foto");
    await daftarPeserta(a, pid);
    await daftarStaf(staf, pid, "fasilitator");
    await alur.seed(async (db) => {
      await updateDoc(doc(db, `program/${pid}/pendaftar/${staf.uid}`), { status: "diterima" });
      await updateDoc(doc(db, `keanggotaan/${staf.uid}`), { status: "diterima" });
    });
    const pesan = "Hanya admin atau pemilik yang boleh melihat foto.";
    await harapGalat(ambilFoto(lain, { programId: pid, uid: a.uid }), "permission-denied", pesan, "foto ada");
    await harapGalat(ambilFoto(lain, { programId: pid, uid: tanpaFoto.uid }), "permission-denied", pesan, "foto tidak ada");
    await harapGalat(ambilFoto(staf, { programId: pid, uid: a.uid }), "permission-denied", pesan, "staf diterima");
    await harapGalat(ambilFoto(lain, { programId: "program-tidak-ada", uid: a.uid }), "permission-denied", pesan, "program tidak ada");
  });

  test("tidak ada foto: pemilik dan admin mendapat 'Foto tidak ditemukan.'; berkas rusak dianggap tidak ada", async () => {
    const pid = await semaiProgram();
    const lain = await semaiProgram();
    const a = await alur.akun("foto-kosong");
    const admin = await alur.akun("foto-kosong-admin", { admin: true });
    await daftarPeserta(a, pid);
    await harapGalat(ambilFoto(a, { programId: lain }), "not-found", "Foto tidak ditemukan.", "program lain tanpa foto");
    await harapGalat(ambilFoto(admin, { programId: lain, uid: a.uid }), "not-found", "Foto tidak ditemukan.", "admin");
    await harapGalat(ambilFoto(admin, { programId: "program-tidak-ada", uid: a.uid }), "not-found", "Foto tidak ditemukan.", "program tidak ada");
    await bucket.file(jalurFoto(lain, a.uid)).save(Buffer.from("bukan foto sama sekali"), { contentType: "image/jpeg", resumable: false });
    await harapGalat(ambilFoto(a, { programId: lain }), "not-found", "Foto tidak ditemukan.", "berkas rusak");
  });

  test("masukan tidak sah dan uid berbahaya ditolak", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("foto-masukan");
    const kasus = [
      ["tanpa programId", {}],
      ["programId bukan teks", { programId: 5 }],
      ["programId berisi garis miring", { programId: "a/b" }],
      ["programId titik dua", { programId: ".." }],
      ["uid traversal", { programId: pid, uid: "../../foto/lain" }],
      ["uid berisi garis miring", { programId: pid, uid: "a/b" }],
      ["uid kosong", { programId: pid, uid: "" }],
      ["uid bukan teks", { programId: pid, uid: 7 }],
      ["kunci tak dikenal", { programId: pid, jalur: `foto/${pid}/${a.uid}/formal` }],
    ];
    for (const [nama, data] of kasus) await harapGalat(ambilFoto(a, data), "invalid-argument", undefined, nama);
  });
});

// ---------------------------------------------------------------------------------------------
// Akun dan masukan tidak sah

describe("akun dan masukan tidak sah", () => {
  test("tamu (tidak masuk) ditolak oleh ketiga callable", async () => {
    const pid = await semaiProgram();
    const tamu = klienTanpaMasuk();
    await harapGalat(daftarPeserta(tamu, pid), "unauthenticated", undefined, "daftarProgram");
    await harapGalat(batal(tamu, pid), "unauthenticated", undefined, "batalDaftarProgram");
    await harapGalat(ambilFoto(tamu, { programId: pid }), "unauthenticated", undefined, "ambilFoto");
  });

  test("akun sandi belum terverifikasi ditolak oleh ketiga callable dan tidak menulis apa pun", async () => {
    const pid = await semaiProgram();
    const seminar = await semaiSeminar();
    const baru = await alur.akun("belum-verifikasi", { terverifikasi: false });
    const pesan = "Verifikasi email kamu terlebih dahulu.";
    await harapGalat(daftarPeserta(baru, pid), "failed-precondition", pesan, "peserta");
    await harapGalat(daftarStaf(baru, pid, "tentor"), "failed-precondition", pesan, "tentor");
    await harapGalat(daftarSeminar(baru, seminar), "failed-precondition", pesan, "seminar");
    await harapGalat(batal(baru, pid), "failed-precondition", pesan, "batalDaftarProgram");
    await harapGalat(ambilFoto(baru, { programId: pid }), "failed-precondition", pesan, "ambilFoto");
    await tidakAdaJejak(pid, baru.uid);
    assert.equal(await bacaPendaftar(seminar, baru.uid), undefined);
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 0);
    assert.equal((await bacaProgram(seminar)).jumlahPendaftar, 0);
  });

  test("profil belum ada: ditolak untuk semua jenis dan peran tanpa jejak", async () => {
    const bimbel = await semaiProgram();
    const seminar = await semaiSeminar();
    const a = await akunTanpaProfil("tanpa-profil");
    const pesan = "Lengkapi profil terlebih dahulu.";
    await harapGalat(daftarPeserta(a, bimbel), "failed-precondition", pesan, "peserta");
    await harapGalat(daftarStaf(a, bimbel, "tentor"), "failed-precondition", pesan, "tentor");
    await harapGalat(daftarSeminar(a, seminar), "failed-precondition", pesan, "seminar");
    await tidakAdaJejak(bimbel, a.uid);
    assert.equal(await bacaPendaftar(seminar, a.uid), undefined);
    assert.equal(await alur.baca(`pengguna/${a.uid}`), undefined, "profil tidak dibuat diam-diam");
    assert.equal((await bacaProgram(bimbel)).jumlahPendaftar, 0);
    assert.equal((await bacaProgram(seminar)).jumlahPendaftar, 0);
  });

  test("program tidak ditemukan: tidak ada, draf, selesai, atau dihapus", async () => {
    const draf = await semaiProgram({ status: "draf" });
    const selesai = await semaiProgram({ status: "selesai" });
    const dihapus = await semaiProgram({ status: "dihapus" });
    const seminarDraf = await semaiSeminar({ status: "draf" });
    const a = await alur.akun("program-hilang");
    for (const [nama, id] of [["tidak ada", "program-tidak-ada"], ["draf", draf], ["selesai", selesai], ["dihapus", dihapus]]) {
      await harapGalat(daftarPeserta(a, id), "not-found", "Program tidak ditemukan.", nama);
      await harapGalat(daftarStaf(a, id, "tentor"), "not-found", "Program tidak ditemukan.", `${nama} (tentor)`);
    }
    await harapGalat(daftarSeminar(a, seminarDraf), "not-found", "Program tidak ditemukan.", "seminar draf");
    for (const id of [draf, selesai, dihapus]) await tidakAdaJejak(id, a.uid);
    assert.equal(await bacaPendaftar(seminarDraf, a.uid), undefined);
    assert.equal(await bacaAnggota(a.uid), undefined);
  });

  test("bentuk masukan di luar kontrak ditolak: programId, peran, data, kunci tak dikenal, null pada kunci opsional", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("masukan-buruk");
    const dasar = { programId: pid, data: dataPeserta(), foto: fotoJpeg() };
    const kasus = [
      ["tanpa programId", { ...dasar, programId: undefined }],
      ["programId bukan teks", { ...dasar, programId: 7 }],
      ["programId berisi garis miring", { ...dasar, programId: "a/b" }],
      ["programId titik dua", { ...dasar, programId: ".." }],
      ["programId terlalu panjang", { ...dasar, programId: "a".repeat(129) }],
      ["peran tak dikenal", { ...dasar, peran: "admin" }],
      ["peran huruf besar", { ...dasar, peran: "Tentor" }],
      ["peran null", { ...dasar, peran: null }],
      ["data hilang", { ...dasar, data: undefined }],
      ["data larik", { ...dasar, data: [] }],
      ["data teks", { ...dasar, data: "teks" }],
      ["data null", { ...dasar, data: null }],
      ["foto null", { ...dasar, foto: null }],
      ["kunci uid tak dikenal", { ...dasar, uid: "orang-lain" }],
      ["kunci status tak dikenal", { ...dasar, status: "diterima" }],
    ];
    for (const [nama, data] of kasus) await harapGalat(panggil(a, "daftarProgram", data), "invalid-argument", undefined, nama);
    for (const [nama, data] of [["teks", "teks"], ["null", null], ["larik", []], ["angka", 5]]) {
      await harapGalat(a.panggil("daftarProgram", data), "invalid-argument", undefined, `badan ${nama}`);
      await harapGalat(a.panggil("batalDaftarProgram", data), "invalid-argument", undefined, `batal, badan ${nama}`);
    }
    for (const [nama, data] of [
      ["batal tanpa programId", {}],
      ["batal programId bukan teks", { programId: 5 }],
      ["batal programId garis miring", { programId: "a/b" }],
      ["batal kunci tak dikenal", { programId: pid, uid: "orang-lain" }],
    ]) {
      await harapGalat(panggil(a, "batalDaftarProgram", data), "invalid-argument", undefined, nama);
    }
    await tidakAdaJejak(pid, a.uid);
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 0);
  });
});

// ---------------------------------------------------------------------------------------------
// Konkurensi. Tes balapan menegaskan KEADAAN AKHIR, bukan siapa yang menang. Galat balapan yang sah
// (`aborted`, `already-exists`) diulang seperti klien nyata sebelum keadaan dinilai.

/** Ulangi hasil yang berupa galat balapan sah; kembalikan daftar galat akhir (null = berhasil). */
async function selesaikan(hasil, ulangi) {
  const akhir = [...hasil];
  for (let i = 0; i < akhir.length; i++) {
    const g = akhir[i];
    if (g !== null && (g.code === "aborted" || g.code === "already-exists")) akhir[i] = await sampaiTenang(() => ulangi(i));
  }
  return akhir;
}

describe("konkurensi", () => {
  test("satu akun mendaftar ke 5 program berbeda serentak: tepat satu berhasil dan keanggotaan menunjuk satu program", async () => {
    const pids = [];
    for (let i = 0; i < 5; i++) pids.push(await semaiProgram({ judul: `Bimbel Balapan ${i + 1}` }));
    const a = await alur.akun("balapan-lima");
    const kirim = (i) => daftarPeserta(a, pids[i], { foto: fotoJpeg(2048, i + 1) });
    const hasil = await selesaikan(await Promise.all(pids.map((_, i) => galatDari(kirim(i)))), kirim);

    assert.equal(hasil.filter((g) => g === null).length, 1, JSON.stringify(hasil));
    for (const g of hasil) {
      if (g === null) continue;
      assert.equal(g.code, "failed-precondition", JSON.stringify(g));
      assert.match(g.message, /^Kamu masih terdaftar di program lain: Bimbel Balapan \d\.$/);
    }
    const menang = pids[hasil.findIndex((g) => g === null)];
    const adaPendaftar = [];
    for (const pid of pids) adaPendaftar.push(Boolean(await bacaPendaftar(pid, a.uid)));
    assert.deepEqual(adaPendaftar, pids.map((pid) => pid === menang), "pendaftar hanya di program pemenang");
    assert.equal((await bacaAnggota(a.uid)).programId, menang);
    for (const pid of pids) {
      assert.equal((await bacaProgram(pid)).jumlahPendaftar, pid === menang ? 1 : 0, `penghitung ${pid}`);
      assert.equal(await adaFoto(pid, a.uid), pid === menang, `foto ${pid}`);
    }
  });

  test("kuota 5 dengan 12 akun berbeda serentak: tepat 5 berhasil, penghitung 5, foto dan keanggotaan hanya untuk yang diterima", async () => {
    const pid = await semaiProgram({ kuota: 5 });
    const semua = [];
    for (let i = 0; i < 12; i++) semua.push(await alur.akun(`kuota-balapan-${i}`));
    const kirim = (i) => daftarPeserta(semua[i], pid, { foto: fotoJpeg(2048, i + 1) });
    const hasil = await selesaikan(await Promise.all(semua.map((_, i) => galatDari(kirim(i)))), kirim);

    const menang = semua.filter((_, i) => hasil[i] === null);
    assert.equal(menang.length, 5, JSON.stringify(hasil.map((g) => g?.code ?? "ok")));
    for (const g of hasil) {
      if (g === null) continue;
      assert.equal(g.code, "resource-exhausted", JSON.stringify(g));
      assert.equal(g.message, "Kuota pendaftaran sudah penuh.");
    }
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 5);
    const pendaftar = await alur.bacaKoleksi(`program/${pid}/pendaftar`);
    assert.deepEqual(pendaftar.map((d) => d.id).sort(), menang.map((a) => a.uid).sort());
    for (const a of semua) {
      const diterima = menang.includes(a);
      assert.equal(await adaFoto(pid, a.uid), diterima, `foto ${a.nama}`);
      assert.equal((await bacaAnggota(a.uid))?.programId, diterima ? pid : undefined, `keanggotaan ${a.nama}`);
    }
  });

  test("kuota tentor 2 dengan 5 akun serentak: tepat 2 berhasil dan hanya jumlahTentor yang naik", async () => {
    const pid = await semaiProgram({}, { tentor: { kuota: 2 } });
    const semua = [];
    for (let i = 0; i < 5; i++) semua.push(await alur.akun(`kuota-tentor-${i}`));
    const kirim = (i) => daftarStaf(semua[i], pid, "tentor", { foto: fotoJpeg(2048, i + 1) });
    const hasil = await selesaikan(await Promise.all(semua.map((_, i) => galatDari(kirim(i)))), kirim);

    assert.equal(hasil.filter((g) => g === null).length, 2, JSON.stringify(hasil.map((g) => g?.code ?? "ok")));
    for (const g of hasil) if (g !== null) assert.equal(g.code, "resource-exhausted", JSON.stringify(g));
    const program = await bacaProgram(pid);
    assert.equal(program.jumlahTentor, 2);
    assert.equal(program.jumlahPendaftar, 0);
    assert.equal(program.jumlahFasilitator, 0);
    assert.equal((await alur.bacaKoleksi(`program/${pid}/pendaftar`)).length, 2);
  });

  test("satu akun mendaftar sebagai tiga peran serentak di program yang sama: tepat satu peran menang dan penghitungnya konsisten", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("balapan-peran");
    const peranUrut = ["peserta", "tentor", "fasilitator"];
    const kirim = (i) => (i === 0 ? daftarPeserta(a, pid) : daftarStaf(a, pid, peranUrut[i]));
    const hasil = await selesaikan(await Promise.all(peranUrut.map((_, i) => galatDari(kirim(i)))), kirim);

    assert.equal(hasil.filter((g) => g === null).length, 1, JSON.stringify(hasil));
    const pemenang = peranUrut[hasil.findIndex((g) => g === null)];
    for (const g of hasil) {
      if (g === null) continue;
      assert.equal(g.code, "failed-precondition", JSON.stringify(g));
      assert.equal(g.message, `Kamu sudah mendaftar sebagai ${pemenang} di program ini.`);
    }
    assert.equal((await bacaPendaftar(pid, a.uid)).peran, pemenang);
    assert.equal((await bacaAnggota(a.uid)).peran, pemenang);
    const program = await bacaProgram(pid);
    assert.deepEqual(
      { peserta: program.jumlahPendaftar, tentor: program.jumlahTentor, fasilitator: program.jumlahFasilitator },
      { peserta: 0, tentor: 0, fasilitator: 0, [pemenang]: 1 },
    );
    assert.equal(await adaFoto(pid, a.uid), true);
  });

  test("'sama' dan 'tolak' bersamaan: kirim ulang ke program sendiri berhasil, program lain ditolak, keanggotaan utuh", async () => {
    const p1 = await semaiProgram({ judul: "Bimbel Sendiri" });
    const p2 = await semaiProgram({ judul: "Bimbel Orang Lain" });
    const a = await alur.akun("sama-tolak");
    await daftarPeserta(a, p1);
    const anggota = await bacaAnggota(a.uid);
    const pekerjaan = [
      ...[0, 1, 2].map((i) => () => daftarPeserta(a, p1, { data: dataPeserta({ alamat: `Jalan Contoh Nomor 1${i}, Kota Contoh` }) })),
      ...[0, 1, 2].map(() => () => daftarPeserta(a, p2)),
    ];
    const hasil = await Promise.all(pekerjaan.map((f) => sampaiTenang(f)));

    hasil.slice(0, 3).forEach((g, i) => assert.equal(g, null, `sama ${i}: ${JSON.stringify(g)}`));
    hasil.slice(3).forEach((g, i) => {
      assert.equal(g?.code, "failed-precondition", `tolak ${i}: ${JSON.stringify(g)}`);
      assert.equal(g.message, "Kamu masih terdaftar di program lain: Bimbel Sendiri.");
    });
    assert.deepEqual(await bacaAnggota(a.uid), anggota, "keanggotaan tidak ditulis ulang");
    assert.equal(await bacaPendaftar(p2, a.uid), undefined);
    assert.equal(await adaFoto(p2, a.uid), false);
    assert.equal((await bacaProgram(p1)).jumlahPendaftar, 1);
    assert.equal((await bacaProgram(p2)).jumlahPendaftar, 0);
    assert.match((await bacaPendaftar(p1, a.uid)).data.alamat, /^Jalan Contoh Nomor 1[012], Kota Contoh$/);
    assert.equal(await adaFoto(p1, a.uid), true);
  });

  test("batal ganda serentak: penghitung turun tepat satu dan tidak pernah negatif", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("batal-ganda");
    const lain = await alur.akun("batal-ganda-lain");
    await daftarPeserta(a, pid);
    await daftarPeserta(lain, pid);
    const hasil = await Promise.all([1, 2, 3].map(() => sampaiTenang(() => batal(a, pid))));
    assert.equal(hasil.filter((g) => g === null).length, 1, JSON.stringify(hasil));
    for (const g of hasil) {
      if (g === null) continue;
      assert.equal(g.code, "not-found", JSON.stringify(g));
      assert.equal(g.message, "Kamu belum terdaftar di program ini.");
    }
    await tidakAdaJejak(pid, a.uid);
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 1, "hanya milik orang lain yang tersisa");
    assert.ok(await bacaPendaftar(pid, lain.uid));
    assert.equal(await adaFoto(pid, lain.uid), true);
  });
});

// ---------------------------------------------------------------------------------------------
// Transaksi dipanggil langsung (Admin SDK ke emulator), melewati pemeriksaan awal pengendali. Menegaskan bahwa
// keadaan yang bisa berubah antara pemeriksaan awal dan transaksi diperiksa ULANG di dalam transaksi.

describe("transaksi memeriksa ulang keadaan terbaru", () => {
  const dataSah = () =>
    P.periksaPendaftaranPeran("peserta", dataPeserta(), {
      mapelIds: ["pu"],
      pertanyaan: [],
      versiKebijakan: S.VERSI_KEBIJAKAN,
      sekarang: new Date(),
    }).data;
  const langsung = (m) =>
    T.daftarBimbel({ db: firestoreAdmin(appAdmin), email: "langsung@contoh.id", peran: "peserta", data: dataSah(), fotoDikirim: true, ...m });

  test("data sah untuk uji ini memang lolos pemeriksaan", () => {
    assert.ok(dataSah(), "dataPeserta() harus lolos periksaPendaftaranPeran");
  });

  test("jendela: belum dibuka dan sudah ditutup ditolak walau pengendali tidak memeriksanya", async () => {
    const belum = await semaiProgram({ buka: waktu(2 * HARI), tutup: waktu(3 * HARI) });
    const tutup = await semaiProgram({ buka: waktu(-3 * HARI), tutup: waktu(-HARI) });
    const a = await alur.akun("langsung-jendela");
    await harapGalat(langsung({ uid: a.uid, programId: belum }), "failed-precondition", "Pendaftaran peserta belum dibuka.", "belum");
    await harapGalat(langsung({ uid: a.uid, programId: tutup }), "failed-precondition", "Pendaftaran peserta sudah ditutup.", "tutup");
    assert.equal(await bacaPendaftar(belum, a.uid), undefined);
    assert.equal(await bacaPendaftar(tutup, a.uid), undefined);
    assert.equal(await bacaAnggota(a.uid), undefined);
  });

  test("program yang bukan terbit ditolak", async () => {
    const draf = await semaiProgram({ status: "draf" });
    const a = await alur.akun("langsung-draf");
    await harapGalat(langsung({ uid: a.uid, programId: draf }), "not-found", "Program tidak ditemukan.", "draf");
    await harapGalat(langsung({ uid: a.uid, programId: "program-tidak-ada" }), "not-found", "Program tidak ditemukan.", "tidak ada");
  });

  test("profil yang hilang ditolak", async () => {
    const pid = await semaiProgram();
    const a = await akunTanpaProfil("langsung-profil");
    await harapGalat(langsung({ uid: a.uid, programId: pid }), "failed-precondition", "Lengkapi profil terlebih dahulu.");
    assert.equal(await bacaPendaftar(pid, a.uid), undefined);
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 0);
  });

  test("pendaftar BARU tanpa foto ditolak; pendaftar yang sudah ada boleh mengubah data tanpa foto baru", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("langsung-foto");
    await harapGalat(langsung({ uid: a.uid, programId: pid, fotoDikirim: false }), "invalid-argument", "Foto formal belum diunggah.", "baru");
    assert.equal(await bacaPendaftar(pid, a.uid), undefined);
    assert.equal(await bacaAnggota(a.uid), undefined);
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 0);

    await daftarPeserta(a, pid);
    assert.deepEqual(await langsung({ uid: a.uid, programId: pid, fotoDikirim: false }), { status: "menunggu", baru: false });
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 1);
  });

  test("ditolak lengket dan peran lain ditolak di dalam transaksi", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("langsung-ditolak");
    const b = await alur.akun("langsung-peran");
    await semaiPendaftar(pid, a.uid, { status: "ditolak" });
    await harapGalat(langsung({ uid: a.uid, programId: pid }), "failed-precondition", "Pendaftaranmu di program ini tidak diterima.");
    await daftarStaf(b, pid, "tentor");
    await harapGalat(langsung({ uid: b.uid, programId: pid }), "failed-precondition", "Kamu sudah mendaftar sebagai tentor di program ini.");
    assert.equal((await bacaPendaftar(pid, b.uid)).peran, "tentor");
    assert.equal((await bacaProgram(pid)).jumlahTentor, 1);
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 0);
  });

  test("kuota dan kunci diperiksa pada keadaan terbaru: kuota didahulukan, lalu kunci", async () => {
    const lain = await semaiProgram({ judul: "Bimbel Pengunci Langsung" });
    const penuh = await semaiProgram({ kuota: 1, jumlahPendaftar: 1 });
    const bebas = await semaiProgram();
    const a = await alur.akun("langsung-kuota");
    await semaiAnggota(a.uid, lain);
    await harapGalat(langsung({ uid: a.uid, programId: penuh }), "resource-exhausted", "Kuota pendaftaran sudah penuh.", "kuota");
    await harapGalat(
      langsung({ uid: a.uid, programId: bebas }),
      "failed-precondition",
      "Kamu masih terdaftar di program lain: Bimbel Pengunci Langsung.",
      "kunci",
    );
    assert.equal((await bacaAnggota(a.uid)).programId, lain);
    assert.equal(await bacaPendaftar(bebas, a.uid), undefined);
  });

  test("program yang sudah berakhir menutup pendaftaran walau jendela perannya terbuka (A-72), untuk setiap peran", async () => {
    const pid = await semaiProgram({ berakhir: waktu(-MENIT) });
    const dataStafSah = (peran) =>
      P.periksaPendaftaranPeran(peran, dataStaf(), {
        mapelIds: ["pk", "pm"],
        pertanyaan: [],
        versiKebijakan: S.VERSI_KEBIJAKAN,
        sekarang: new Date(),
      }).data;
    const a = await alur.akun("langsung-berakhir-peserta");
    await harapGalat(langsung({ uid: a.uid, programId: pid }), "failed-precondition", "Pendaftaran peserta sudah ditutup.", "peserta");
    for (const peran of ["tentor", "fasilitator"]) {
      const s = await alur.akun(`langsung-berakhir-${peran}`);
      await harapGalat(
        langsung({ uid: s.uid, programId: pid, peran, data: dataStafSah(peran) }),
        "failed-precondition",
        `Pendaftaran ${peran} sudah ditutup.`,
        peran,
      );
      assert.equal(await bacaPendaftar(pid, s.uid), undefined, `${peran}: tidak ada pendaftar`);
    }
    assert.equal(await bacaPendaftar(pid, a.uid), undefined);
    assert.equal(await bacaAnggota(a.uid), undefined);
    const program = await bacaProgram(pid);
    assert.deepEqual([program.jumlahPendaftar, program.jumlahTentor, program.jumlahFasilitator], [0, 0, 0]);
  });

  test("pendaftar lama di program yang berakhir: transaksi menolak kirim ulang tanpa menulis (juga tanpa foto baru)", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("langsung-berakhir-lama");
    await daftarPeserta(a, pid);
    const sebelum = await bacaPendaftar(pid, a.uid);
    await ubahProgram(pid, { berakhir: waktu(-MENIT) });
    await harapGalat(langsung({ uid: a.uid, programId: pid, fotoDikirim: false }), "failed-precondition", "Pendaftaran peserta sudah ditutup.");
    await harapGalat(langsung({ uid: a.uid, programId: pid, fotoDikirim: true }), "failed-precondition", "Pendaftaran peserta sudah ditutup.");
    assert.deepEqual(await bacaPendaftar(pid, a.uid), sebelum);
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 1);
  });

  test("batal: program draf atau dihapus tidak ditemukan di dalam transaksi, selesai dan berakhir tidak aktif; pendaftar tidak disentuh", async () => {
    const langsungBatal = (uid, programId) => T.batalkanPendaftaran({ db: firestoreAdmin(appAdmin), uid, programId });
    const a = await alur.akun("langsung-batal");
    for (const status of ["draf", "dihapus"]) {
      const id = await semaiProgram({ status });
      await semaiPendaftar(id, a.uid, { status: "menunggu" });
      await harapGalat(langsungBatal(a.uid, id), "not-found", "Program tidak ditemukan.", status);
      assert.ok(await bacaPendaftar(id, a.uid), `${status}: pendaftar tidak dihapus`);
    }
    const selesai = await semaiProgram({ status: "selesai" });
    const lewat = await semaiProgram({ berakhir: waktu(-HARI) });
    for (const [nama, id] of [["selesai", selesai], ["berakhir", lewat]]) {
      await semaiPendaftar(id, a.uid, { status: "menunggu" });
      await harapGalat(langsungBatal(a.uid, id), "failed-precondition", "Program sudah tidak aktif. Pendaftaran tidak bisa dibatalkan.", nama);
      assert.ok(await bacaPendaftar(id, a.uid), `${nama}: pendaftar tidak dihapus`);
    }
  });
});



// ---------------------------------------------------------------------------------------------
// Bukti media sosial dan foto lama (A-124 sampai A-128)
// ---------------------------------------------------------------------------------------------

describe("bukti media sosial (A-125)", () => {
  const SOSMED = (wajib) => ({
    sosmed: {
      akun: { instagram: S.AKUN_SOSMED_BAWAAN.instagram, youtube: S.AKUN_SOSMED_BAWAAN.youtube },
      wajib: { peserta: [], tentor: [], fasilitator: [], ...wajib },
    },
  });
  const SEMUA_PERAN = SOSMED({ peserta: ["instagram", "youtube"], tentor: ["instagram", "youtube"], fasilitator: ["instagram"] });
  const buktiPng = (isi = 1) => kirimFoto("image/png", buatBerkas(PNG, 1024, isi));
  const buktiWebp = (isi = 2) => kirimFoto("image/webp", buatBerkas(WEBP, 1024, isi));
  const jalurBukti = (pid, uid, platform) => `foto/${pid}/${uid}/bukti-${platform}`;
  const unduh = async (jalur) => (await bucket.file(jalur).download())[0];
  /** Nama berkas di folder pendaftar, terurut. */
  const berkas = async (pid, uid) => (await bucket.getFiles({ prefix: `foto/${pid}/${uid}/` }))[0].map((f) => f.name.split("/").pop()).sort();
  const lengkap = (pid, uid) => ({ instagram: jalurBukti(pid, uid, "instagram"), youtube: jalurBukti(pid, uid, "youtube") });

  test("bimbel: peserta dan tentor dengan kedua bukti; berkas dan buktiPath ditulis server", async () => {
    const pid = await semaiProgram(SEMUA_PERAN);
    const a = await alur.akun("bukti-peserta");
    const t = await alur.akun("bukti-tentor");
    assert.deepEqual(await daftarPeserta(a, pid, { bukti: { instagram: buktiPng(), youtube: buktiWebp() } }), { status: "menunggu" });
    assert.deepEqual(await daftarStaf(t, pid, "tentor", { bukti: { instagram: buktiPng(3), youtube: buktiPng(4) } }), { status: "menunggu" });

    const p = await bacaPendaftar(pid, a.uid);
    assert.deepEqual(S.periksaBentukDokumen("pendaftar", p, a.uid), []);
    assert.deepEqual(p.buktiPath, lengkap(pid, a.uid));
    assert.deepEqual(await berkas(pid, a.uid), ["bukti-instagram", "bukti-youtube", "formal"]);
    assert.deepEqual(await unduh(jalurBukti(pid, a.uid, "youtube")), buatBerkas(WEBP, 1024, 2));
    const [meta] = await bucket.file(jalurBukti(pid, a.uid, "instagram")).getMetadata();
    assert.equal(meta.contentType, "image/png");
    assert.equal(meta.metadata.pemilik, a.uid);
    assert.deepEqual((await bacaPendaftar(pid, t.uid)).buktiPath, lengkap(pid, t.uid));
  });

  test("bukti kurang ditolak per peran tanpa jejak; peran tanpa syarat boleh tanpa bukti", async () => {
    const pid = await semaiProgram(SOSMED({ peserta: ["instagram", "youtube"], tentor: ["instagram"] }));
    const a = await alur.akun("bukti-kurang");
    const t = await alur.akun("bukti-kurang-tentor");
    const f = await alur.akun("bukti-tanpa-syarat");
    await harapGalat(daftarPeserta(a, pid), "invalid-argument", "Bukti mengikuti Instagram belum diunggah.", "tanpa bukti");
    await harapGalat(daftarPeserta(a, pid, { bukti: { instagram: buktiPng() } }), "invalid-argument", "Bukti subscribe YouTube belum diunggah.", "hanya IG");
    await tidakAdaJejak(pid, a.uid);
    assert.deepEqual(await berkas(pid, a.uid), [], "bukti yang sempat ditulis dibersihkan");
    await harapGalat(daftarStaf(t, pid, "tentor", { bukti: { youtube: buktiPng() } }), "invalid-argument", "Bukti mengikuti Instagram belum diunggah.", "tentor");
    assert.deepEqual(await berkas(pid, t.uid), []);
    assert.deepEqual(await daftarStaf(f, pid, "fasilitator"), { status: "menunggu" }, "fasilitator tanpa syarat");
    assert.equal("buktiPath" in (await bacaPendaftar(pid, f.uid)), false);
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 0);
  });

  test("program lama tanpa sosmed tidak mewajibkan apa pun", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("bukti-program-lama");
    assert.deepEqual(await daftarPeserta(a, pid), { status: "menunggu" });
    assert.equal("buktiPath" in (await bacaPendaftar(pid, a.uid)), false);
  });

  test("ubah pendaftaran: bukti tersimpan cukup; bukti baru menggantikan satu platform saja", async () => {
    const pid = await semaiProgram(SEMUA_PERAN);
    const a = await alur.akun("bukti-ubah");
    await daftarPeserta(a, pid, { bukti: { instagram: buktiPng(1), youtube: buktiPng(2) } });
    assert.deepEqual(await daftarPeserta(a, pid, { foto: undefined, data: dataPeserta({ kota: "Kota Baru" }) }), { status: "menunggu" });
    let p = await bacaPendaftar(pid, a.uid);
    assert.equal(p.data.kota, "Kota Baru");
    assert.deepEqual(p.buktiPath, lengkap(pid, a.uid));

    await daftarPeserta(a, pid, { foto: undefined, bukti: { youtube: buktiWebp(9) } });
    p = await bacaPendaftar(pid, a.uid);
    assert.deepEqual(p.buktiPath, lengkap(pid, a.uid));
    assert.deepEqual(await unduh(jalurBukti(pid, a.uid, "youtube")), buatBerkas(WEBP, 1024, 9));
    assert.deepEqual(await unduh(jalurBukti(pid, a.uid, "instagram")), buatBerkas(PNG, 1024, 1), "instagram tidak tersentuh");

    // Berkas yang hilang dari Storage tidak dihitung tersimpan: kirim ulang tanpa bukti ditolak.
    await bucket.file(jalurBukti(pid, a.uid, "instagram")).delete();
    await harapGalat(daftarPeserta(a, pid, { foto: undefined }), "invalid-argument", "Bukti mengikuti Instagram belum diunggah.", "berkas hilang");
    assert.ok(await bacaPendaftar(pid, a.uid), "pendaftar lama tetap ada");
  });

  test("tipe atau tanda tangan salah ditolak dengan pesan per platform; foto formal salah didahulukan", async () => {
    const pid = await semaiProgram(SEMUA_PERAN);
    const a = await alur.akun("bukti-salah");
    const jpegSebagaiPng = kirimFoto("image/png", buatBerkas(JPEG, 1024));
    const bukanGambar = kirimFoto("image/png", Buffer.from("bukan gambar sama sekali, hanya teks biasa"));
    await harapGalat(daftarPeserta(a, pid, { bukti: { instagram: jpegSebagaiPng, youtube: buktiPng() } }), "invalid-argument", "Bukti mengikuti Instagram tidak valid.", "tanda tangan");
    await harapGalat(daftarPeserta(a, pid, { bukti: { instagram: buktiPng(), youtube: bukanGambar } }), "invalid-argument", "Bukti subscribe YouTube tidak valid.", "bukan gambar");
    const besar = kirimFoto("image/png", buatBerkas(PNG, MAKS_FOTO + 1));
    await harapGalat(daftarPeserta(a, pid, { bukti: { instagram: buktiPng(), youtube: besar } }), "invalid-argument", "Bukti subscribe YouTube tidak valid.", "terlalu besar");
    await harapGalat(
      daftarPeserta(a, pid, { foto: kirimFoto("image/png", buatBerkas(JPEG)), bukti: { instagram: jpegSebagaiPng } }),
      "invalid-argument",
      "Foto formal tidak valid.",
      "foto didahulukan",
    );
    await tidakAdaJejak(pid, a.uid);
    assert.deepEqual(await berkas(pid, a.uid), []);
  });

  test("seminar: bukti peserta wajib, tersimpan tanpa foto formal; foto tetap ditolak", async () => {
    const pid = await semaiSeminar(SOSMED({ peserta: ["instagram", "youtube"] }));
    const a = await alur.akun("bukti-seminar");
    await harapGalat(daftarSeminar(a, pid, { bukti: { instagram: buktiPng() } }), "invalid-argument", "Bukti subscribe YouTube belum diunggah.");
    await harapGalat(daftarSeminar(a, pid, { foto: fotoJpeg(), bukti: { instagram: buktiPng(), youtube: buktiPng() } }), "invalid-argument", "Seminar tidak memakai foto.");
    assert.deepEqual(await berkas(pid, a.uid), []);
    assert.deepEqual(await daftarSeminar(a, pid, { bukti: { instagram: buktiPng(), youtube: buktiWebp() } }), { status: "diterima" });
    const p = await bacaPendaftar(pid, a.uid);
    assert.deepEqual(S.periksaBentukDokumen("pendaftar", p, a.uid), []);
    assert.deepEqual(p.buktiPath, lengkap(pid, a.uid));
    assert.equal("fotoPath" in p, false);
    assert.deepEqual(await berkas(pid, a.uid), ["bukti-instagram", "bukti-youtube"]);
    // Kirim ulang tanpa bukti baru: berkas tersimpan cukup.
    assert.deepEqual(await daftarSeminar(a, pid, { data: dataSeminar({ kota: "Surabaya" }) }), { status: "diterima" });
    assert.deepEqual((await bacaPendaftar(pid, a.uid)).buktiPath, lengkap(pid, a.uid));
  });

  test("seminar daftar di tempat (absen terbuka, di luar periode): bukti tetap wajib seperti pendaftar biasa (A-146)", async () => {
    const pid = await semaiSeminar({
      ...SOSMED({ peserta: ["instagram", "youtube"] }),
      buka: waktu(-3 * HARI),
      tutup: waktu(-HARI),
      absenDibuka: true,
      absenSampai: waktu(2 * JAM),
      bukaKe: 1,
    });
    const a = await alur.akun("bukti-di-tempat");
    await harapGalat(daftarSeminar(a, pid), "invalid-argument", "Bukti mengikuti Instagram belum diunggah.", "di tempat tanpa bukti");
    await harapGalat(daftarSeminar(a, pid, { bukti: { instagram: buktiPng() } }), "invalid-argument", "Bukti subscribe YouTube belum diunggah.");
    assert.equal(await bacaPendaftar(pid, a.uid), undefined);
    assert.deepEqual(await berkas(pid, a.uid), [], "penolakan tidak meninggalkan berkas");
    assert.deepEqual(await daftarSeminar(a, pid, { bukti: { instagram: buktiPng(), youtube: buktiWebp() } }), { status: "diterima" });
    assert.deepEqual((await bacaPendaftar(pid, a.uid)).buktiPath, lengkap(pid, a.uid));

    // Selama absen terbuka dan dalam periode, pendaftar lama juga tetap mengikuti syarat.
    const dalam = await semaiSeminar({ ...SOSMED({ peserta: ["instagram"] }), absenDibuka: true, absenSampai: waktu(2 * JAM), bukaKe: 1 });
    const b = await alur.akun("bukti-di-tempat-lama");
    await alur.seed((db) =>
      setDoc(doc(db, `program/${dalam}/pendaftar/${b.uid}`), {
        uid: b.uid,
        email: `${b.uid}@contoh.id`,
        programId: dalam,
        jenis: "seminar",
        data: dataSeminar(),
        status: "diterima",
        kelas: null,
        catatanAdmin: "",
        dibuat: waktu(-HARI),
        diperbarui: waktu(-HARI),
      }),
    );
    await harapGalat(daftarSeminar(b, dalam), "invalid-argument", "Bukti mengikuti Instagram belum diunggah.", "pendaftar lama");
  });

  test("transaksi gagal (kuota penuh): bukti dan foto yang sudah ditulis dibersihkan", async () => {
    const pid = await semaiProgram({ ...SEMUA_PERAN, kuota: 1, jumlahPendaftar: 1 });
    const a = await alur.akun("bukti-kuota");
    await harapGalat(daftarPeserta(a, pid, { bukti: { instagram: buktiPng(), youtube: buktiPng() } }), "resource-exhausted", "Kuota pendaftaran sudah penuh.");
    await tidakAdaJejak(pid, a.uid);
    assert.deepEqual(await berkas(pid, a.uid), []);
  });

  test("batal: bimbel dan seminar menghapus semua berkas pendaftar", async () => {
    const bimbel = await semaiProgram(SEMUA_PERAN);
    const seminar = await semaiSeminar(SOSMED({ peserta: ["instagram", "youtube"] }));
    const a = await alur.akun("bukti-batal");
    await daftarPeserta(a, bimbel, { bukti: { instagram: buktiPng(), youtube: buktiPng() } });
    await daftarSeminar(a, seminar, { bukti: { instagram: buktiPng(), youtube: buktiPng() } });
    assert.deepEqual(await berkas(bimbel, a.uid), ["bukti-instagram", "bukti-youtube", "formal"]);
    assert.deepEqual(await batal(a, bimbel), { dibatalkan: true });
    assert.deepEqual(await berkas(bimbel, a.uid), []);
    assert.deepEqual(await batal(a, seminar), { dibatalkan: true });
    assert.deepEqual(await berkas(seminar, a.uid), []);
    assert.equal(await bacaPendaftar(seminar, a.uid), undefined);
  });

  test("ambilFoto jenis: pemilik dan admin melihat bukti; orang lain ditolak; bukti yang tidak ada tidak ditemukan", async () => {
    const pid = await semaiProgram(SOSMED({ peserta: ["instagram"] }));
    const a = await alur.akun("bukti-ambil");
    const lain = await alur.akun("bukti-ambil-lain");
    const admin = await alur.akun("bukti-ambil-admin", { admin: true });
    await daftarPeserta(a, pid, { bukti: { instagram: buktiWebp(5) } });
    const milik = await ambilFoto(a, { programId: pid, jenis: "instagram" });
    assert.deepEqual(S.periksaKeluaran("ambilFoto", milik), []);
    assert.deepEqual(milik, { tipe: "image/webp", base64: buatBerkas(WEBP, 1024, 5).toString("base64") });
    assert.deepEqual(await ambilFoto(admin, { programId: pid, uid: a.uid, jenis: "instagram" }), milik);
    assert.equal((await ambilFoto(a, { programId: pid, jenis: "formal" })).tipe, "image/jpeg", "jenis formal sama dengan tanpa jenis");
    await harapGalat(ambilFoto(lain, { programId: pid, uid: a.uid, jenis: "instagram" }), "permission-denied", "Hanya admin atau pemilik yang boleh melihat foto.");
    await harapGalat(ambilFoto(a, { programId: pid, jenis: "youtube" }), "not-found", "Foto tidak ditemukan.");
    await harapGalat(ambilFoto(a, { programId: pid, jenis: "bukti-instagram" }), "invalid-argument", undefined, "jenis asing");
  });
});

describe("foto formal dari pendaftaran sebelumnya (fotoDari, A-127)", () => {
  test("foto lama milik sendiri disalin ke program baru dan diperiksa ulang", async () => {
    const lama = await semaiProgram({ judul: "Bimbel Lama" });
    const baru = await semaiProgram({ judul: "Bimbel Baru" });
    const a = await alur.akun("foto-dari");
    await daftarPeserta(a, lama, { foto: fotoJpeg(3000, 7) });
    // Keluar dulu supaya kunci keanggotaan tidak menghalangi; foto lama ikut terhapus bila pendaftar dihapus, jadi
    // pendaftaran lama disemai ulang sebagai pendaftar ditolak (bebas mendaftar lagi) dengan berkas tetap ada.
    await alur.seed(async (db) => {
      await updateDoc(doc(db, `program/${lama}/pendaftar/${a.uid}`), { status: "ditolak" });
      await deleteDoc(doc(db, `keanggotaan/${a.uid}`));
    });
    assert.deepEqual(await daftarPeserta(a, baru, { foto: undefined, fotoDari: lama }), { status: "menunggu" });
    const p = await bacaPendaftar(baru, a.uid);
    assert.equal(p.fotoPath, jalurFoto(baru, a.uid));
    assert.deepEqual(await unduhFoto(baru, a.uid), buatBerkas(JPEG, 3000, 7));
    assert.ok(await adaFoto(lama, a.uid), "foto lama tidak dipindah");
    assert.deepEqual(await unduhFotoAkun(a.uid), buatBerkas(JPEG, 3000, 7), "bentuk lama fotoDari menjadi foto akun (A-142)");
  });

  test("foto milik orang lain, foto yang hilang, dan program tanpa pendaftaran ditolak tanpa jejak", async () => {
    const lama = await semaiProgram({ judul: "Bimbel Lama Orang" });
    const baru = await semaiProgram({ judul: "Bimbel Baru Orang" });
    const korban = await alur.akun("foto-dari-korban");
    const a = await alur.akun("foto-dari-penyusup");
    await semaiPendaftar(lama, korban.uid, { status: "ditolak" });
    await simpanFotoSeed(lama, korban.uid);
    await harapGalat(daftarPeserta(a, baru, { foto: undefined, fotoDari: lama }), "not-found", "Foto lama tidak ditemukan.", "milik orang lain");
    await harapGalat(daftarPeserta(a, baru, { foto: undefined, fotoDari: "program-tidak-ada" }), "not-found", "Foto lama tidak ditemukan.", "program tidak ada");
    // Pendaftar ada tetapi berkasnya hilang.
    await semaiPendaftar(lama, a.uid, { status: "ditolak" });
    await harapGalat(daftarPeserta(a, baru, { foto: undefined, fotoDari: lama }), "not-found", "Foto lama tidak ditemukan.", "berkas hilang");
    // Berkas lama yang rusak (bukan gambar) diperiksa ulang.
    await bucket.file(jalurFoto(lama, a.uid)).save(Buffer.from("bukan gambar sama sekali"), { contentType: "image/jpeg", resumable: false });
    await harapGalat(daftarPeserta(a, baru, { foto: undefined, fotoDari: lama }), "invalid-argument", "Foto formal tidak valid.", "berkas rusak");
    await tidakAdaJejak(baru, a.uid);
  });

  test("foto dan fotoDari sekaligus ditolak; seminar menolak fotoDari", async () => {
    const lama = await semaiProgram({ judul: "Bimbel Lama Ganda" });
    const baru = await semaiProgram({ judul: "Bimbel Baru Ganda" });
    const seminar = await semaiSeminar();
    const a = await alur.akun("foto-dari-ganda");
    await harapGalat(daftarPeserta(a, baru, { fotoDari: lama }), "invalid-argument", "Pilih satu: unggah foto formal baru atau pakai foto lama.");
    await harapGalat(daftarSeminar(a, seminar, { fotoDari: lama }), "invalid-argument", "Seminar tidak memakai foto.");
    await tidakAdaJejak(baru, a.uid);
  });
});

// ---------------------------------------------------------------------------------------------
// Foto formal akun (A-141 sampai A-143)
// ---------------------------------------------------------------------------------------------

describe("foto formal akun (A-141 sampai A-143)", () => {
  const fotoAkun = (akun, data) => panggil(akun, "ambilFoto", data);

  test("akun baru: belum ada foto dan tidak ada yang bisa diadopsi; simpan lalu lihat; isi diperiksa", async () => {
    const a = await alur.akun("akun-foto-baru");
    assert.deepEqual(await fotoAkun(a, { aksi: "akun" }), { ada: false, bisaAdopsi: false });
    await harapGalat(fotoAkun(a, { aksi: "akunAdopsi" }), "not-found", "Foto lama tidak ditemukan.");
    await harapGalat(fotoAkun(a, { aksi: "akunSimpan", foto: kirimFoto("image/png", Buffer.from("<svg/>")) }), "invalid-argument", "Foto formal tidak valid.");
    await harapGalat(fotoAkun(a, { aksi: "akunSimpan", foto: fotoJpeg(MAKS_FOTO + 1) }), "invalid-argument", "Foto formal tidak valid.");
    assert.equal(await adaFotoAkun(a.uid), false);

    const byte = buatBerkas(PNG, 3000, 4);
    assert.deepEqual(await fotoAkun(a, { aksi: "akunSimpan", foto: kirimFoto("image/png", byte) }), { disinkron: 0 });
    assert.deepEqual(await fotoAkun(a, { aksi: "akun" }), { ada: true, tipe: "image/png", base64: byte.toString("base64") });
    const [meta] = await bucket.file(jalurFotoAkun(a.uid)).getMetadata();
    assert.equal(meta.contentType, "image/png");
    assert.equal(meta.metadata?.pemilik, a.uid);
    await harapGalat(fotoAkun(a, { aksi: "akunAdopsi" }), "failed-precondition", "Foto formal di profil sudah ada.");
  });

  test("hanya pemilik: uid dan programId tidak diterima; akun tanpa profil ditolak tanpa menulis berkas", async () => {
    const a = await alur.akun("akun-foto-pemilik");
    const admin = await alur.akun("akun-foto-admin", { admin: true });
    await simpanFotoAkunSeed(a.uid);
    await harapGalat(fotoAkun(admin, { aksi: "akun", uid: a.uid }), "invalid-argument", undefined, "admin tidak membaca foto akun");
    await harapGalat(fotoAkun(admin, { aksi: "akunSimpan", uid: a.uid, foto: fotoJpeg() }), "invalid-argument", undefined, "admin tidak mengganti foto akun");
    await harapGalat(fotoAkun(a, { aksi: "akun", programId: "p1" }), "invalid-argument");
    await harapGalat(fotoAkun(a, { aksi: "hapus" }), "invalid-argument", "Aksi tidak dikenal.");
    assert.deepEqual(await fotoAkun(admin, { aksi: "akun" }), { ada: false, bisaAdopsi: false }, "admin hanya melihat foto akunnya sendiri");

    const t = await akunTanpaProfil("akun-foto");
    await harapGalat(fotoAkun(t, { aksi: "akunSimpan", foto: fotoJpeg() }), "failed-precondition", "Lengkapi profil terlebih dahulu.");
    await harapGalat(fotoAkun(t, { aksi: "akunAdopsi" }), "failed-precondition", "Lengkapi profil terlebih dahulu.");
    assert.equal(await adaFotoAkun(t.uid), false);
  });

  test("daftarProgram tanpa foto menyalin foto akun, juga untuk staf; foto akun tidak berubah", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("akun-foto-daftar");
    const t = await alur.akun("akun-foto-tentor");
    const byte = buatBerkas(WEBP, 2500, 8);
    for (const akun of [a, t]) await fotoAkun(akun, { aksi: "akunSimpan", foto: kirimFoto("image/webp", byte) });
    assert.deepEqual(await daftarPeserta(a, pid, { foto: undefined }), { status: "menunggu" });
    assert.deepEqual(await daftarStaf(t, pid, "tentor", { foto: undefined }), { status: "menunggu" });
    for (const akun of [a, t]) {
      assert.ok((await unduhFoto(pid, akun.uid)).equals(byte));
      assert.equal((await bucket.file(jalurFoto(pid, akun.uid)).getMetadata())[0].contentType, "image/webp");
      assert.equal((await bacaPendaftar(pid, akun.uid)).fotoPath, jalurFoto(pid, akun.uid));
      assert.ok((await unduhFotoAkun(akun.uid)).equals(byte));
    }
    // Admin tetap melihat salinan per program lewat bentuk lama ambilFoto.
    const admin = await alur.akun("akun-foto-daftar-admin", { admin: true });
    assert.equal((await ambilFoto(admin, { programId: pid, uid: a.uid })).base64, byte.toString("base64"));
  });

  test("mengganti foto akun menyalinnya ke pendaftaran yang masih berjalan saja", async () => {
    const aktif = await semaiProgram({ judul: "Bimbel Aktif" });
    const selesai = await semaiProgram({ judul: "Bimbel Selesai", status: "selesai" });
    const dataHapus = await semaiProgram({ judul: "Bimbel Data Dihapus", status: "selesai", dataDihapus: waktu(-HARI) });
    const seminar = await semaiSeminar();
    const a = await alur.akun("akun-foto-sinkron");
    const lama = buatBerkas(JPEG, 2048, 1);
    await daftarPeserta(a, aktif, { foto: kirimFoto("image/jpeg", lama) });
    for (const pid of [selesai, dataHapus]) {
      await semaiPendaftar(pid, a.uid, { status: "diterima" });
      await simpanFotoSeed(pid, a.uid, lama);
    }
    await daftarSeminar(a, seminar);

    const baru = buatBerkas(PNG, 2048, 2);
    assert.deepEqual(await fotoAkun(a, { aksi: "akunSimpan", foto: kirimFoto("image/png", baru) }), { disinkron: 1 });
    assert.ok((await unduhFoto(aktif, a.uid)).equals(baru), "pendaftaran aktif memakai foto baru");
    assert.ok((await unduhFoto(selesai, a.uid)).equals(lama), "program selesai tidak diubah");
    assert.ok((await unduhFoto(dataHapus, a.uid)).equals(lama), "program yang datanya dihapus tidak diubah");
    assert.equal(await adaFoto(seminar, a.uid), false, "seminar tidak memakai foto");
    assert.equal((await bucket.file(jalurFoto(aktif, a.uid)).getMetadata())[0].contentType, "image/png");
  });

  test("bentuk lama daftarProgram.foto menjadi foto akun dan disalin ke pendaftaran lain yang masih berjalan", async () => {
    const pertama = await semaiProgram({ judul: "Bimbel Pertama" });
    const kedua = await semaiProgram({ judul: "Bimbel Kedua" });
    const a = await alur.akun("akun-foto-lama");
    // Pendaftaran di program kedua dari masa sebelum foto akun (tanpa keanggotaan, jadi tidak mengunci).
    await semaiPendaftar(kedua, a.uid, { status: "ditolak" });
    await simpanFotoSeed(kedua, a.uid, buatBerkas(JPEG, 2048, 1));
    const baru = buatBerkas(JPEG, 2048, 9);
    assert.deepEqual(await daftarPeserta(a, pertama, { foto: kirimFoto("image/jpeg", baru) }), { status: "menunggu" });
    assert.ok((await unduhFoto(pertama, a.uid)).equals(baru));
    assert.ok((await unduhFotoAkun(a.uid)).equals(baru), "foto lama dari portal lama menjadi foto akun");
    assert.ok((await unduhFoto(kedua, a.uid)).equals(baru), "salinan di pendaftaran lain ikut diganti");
  });

  test("adopsi tanpa migrasi: atas permintaan dari Profil, dan otomatis saat daftar tanpa foto akun", async () => {
    const lama = await semaiProgram({ judul: "Bimbel Lama Adopsi", status: "selesai" });
    const lebihLama = await semaiProgram({ judul: "Bimbel Lebih Lama Adopsi", status: "selesai" });
    const a = await alur.akun("akun-foto-adopsi");
    const byteLama = buatBerkas(JPEG, 2048, 3);
    const byteLebihLama = buatBerkas(JPEG, 2048, 4);
    await semaiPendaftar(lama, a.uid, { status: "diterima", dibuat: waktu(-10 * HARI) });
    await simpanFotoSeed(lama, a.uid, byteLama);
    await semaiPendaftar(lebihLama, a.uid, { status: "diterima", dibuat: waktu(-100 * HARI) });
    await simpanFotoSeed(lebihLama, a.uid, byteLebihLama);

    assert.deepEqual(await fotoAkun(a, { aksi: "akun" }), { ada: false, bisaAdopsi: true });
    assert.deepEqual(await fotoAkun(a, { aksi: "akunAdopsi" }), { disinkron: 0 }, "program selesai tidak disinkron");
    assert.ok((await unduhFotoAkun(a.uid)).equals(byteLama), "foto pendaftaran TERBARU yang diadopsi");
    assert.ok((await unduhFoto(lebihLama, a.uid)).equals(byteLebihLama));

    // Otomatis: akun lain tanpa foto akun, dengan pendaftaran lama berfoto, mendaftar ke program baru tanpa foto.
    const b = await alur.akun("akun-foto-adopsi-otomatis");
    await semaiPendaftar(lama, b.uid, { status: "diterima" });
    const byteB = buatBerkas(PNG, 2048, 6);
    await simpanFotoSeed(lama, b.uid, byteB, "image/png");
    const baru = await semaiProgram({ judul: "Bimbel Baru Adopsi" });
    assert.deepEqual(await daftarPeserta(b, baru, { foto: undefined }), { status: "menunggu" });
    assert.ok((await unduhFoto(baru, b.uid)).equals(byteB));
    assert.ok((await unduhFotoAkun(b.uid)).equals(byteB), "foto yang diadopsi otomatis menjadi foto akun");
  });

  test("berkas lama yang rusak tidak diadopsi; galat foto akun mendahului galat bukti", async () => {
    const lama = await semaiProgram({ judul: "Bimbel Rusak", status: "selesai" });
    const baru = await semaiProgram({ sosmed: { akun: { instagram: S.AKUN_SOSMED_BAWAAN.instagram }, wajib: { peserta: ["instagram"], tentor: [], fasilitator: [] } } });
    const a = await alur.akun("akun-foto-rusak");
    await semaiPendaftar(lama, a.uid, { status: "diterima" });
    await bucket.file(jalurFoto(lama, a.uid)).save(Buffer.from("bukan gambar"), { contentType: "image/jpeg", resumable: false });
    assert.deepEqual(await fotoAkun(a, { aksi: "akun" }), { ada: false, bisaAdopsi: true }, "keberadaan berkas saja; isi diperiksa saat adopsi");
    await harapGalat(fotoAkun(a, { aksi: "akunAdopsi" }), "not-found", "Foto lama tidak ditemukan.");
    await harapGalat(daftarPeserta(a, baru, { foto: undefined }), "failed-precondition", FOTO_AKUN_BELUM);
    await tidakAdaJejak(baru, a.uid);
    assert.equal(await adaFotoAkun(a.uid), false);
  });
});
