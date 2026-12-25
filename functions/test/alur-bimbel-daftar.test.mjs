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
import { buatKlien, tandaiTerverifikasi, tutupKlien, unggahFoto } from "./bantu.mjs";
import { dataStaf as dataStafDasar, pendaftaranTerbuka, profilAnak, profilLengkap, setuju } from "./bantu-profil.mjs";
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
const T = await import("../lib/bimbel/daftar/transaksi.js");
const { susunPendaftaran } = await import("../lib/bimbel/daftar/susun.js");
const { salinProfil } = await import("../lib/profil.js");

const MENIT = 60_000;
const JAM = 60 * MENIT;
const HARI = 24 * JAM;
const waktu = (selisihMs) => Timestamp.fromMillis(Date.now() + selisihMs);
const MAKS_FOTO = 1572864;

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

/** Semua jenjang diterima, supaya tes yang tidak menguji jenjang bebas memakai satu akun untuk peran apa pun. */
const SEMUA = [...S.ENUM.jenjang];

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
      peserta: { ...dasar.peserta, jenjang: SEMUA },
      tentor: { ...dasar.tentor, buka: waktu(-JAM), tutup: waktu(HARI), kuota: 5, jenjang: SEMUA, ...tentor },
      fasilitator: { ...dasar.fasilitator, buka: waktu(-JAM), tutup: waktu(HARI), kuota: 5, jenjang: SEMUA, ...fasilitator },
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
    pendaftaran: pendaftaranTerbuka(),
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

// `data` yang dikirim formulir: persetujuan (dan isian staf). Data akun diambil server dari profil (A-163).
const dataPeserta = (lebih = {}) => ({ setuju: setuju("peserta"), ...lebih });
const dataPesertaAnak = () => dataPeserta({ setuju: setuju("peserta", { izinOrangTua: true }) });
const dataStaf = (lebih = {}) =>
  dataStafDasar({ pilihanMapel: ["pk", "pm"], pengalaman: "Pernah mengajar privat dua tahun.", ...lebih });
const dataSeminar = (lebih = {}) => ({ setuju: setuju("seminar"), ...lebih });
const PROFIL_ANAK = (() => {
  const { tanggalLahir, kelas, setujuWali } = profilAnak();
  return { tanggalLahir, kelas, setujuWali };
})();
const ubahProfil = (uid, perubahan) => alur.seed((db) => updateDoc(doc(db, `pengguna/${uid}`), perubahan));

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
const FOTO_AKUN_BELUM = "Foto profil belum ada. Unggah di halaman Profil lebih dulu.";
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
  data: { ...salinProfil(profilLengkap()), setuju: { ...setuju("peserta"), pada: waktu(-HARI) } },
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

/** Daftar sebagai peserta (data akun dan foto dari profil); `lebih` menimpa isi permintaan. */
const daftarPeserta = (akun, programId, lebih = {}) => panggil(akun, "daftarProgram", { programId, data: dataPeserta(), ...lebih });
const daftarStaf = (akun, programId, peran, lebih = {}) =>
  panggil(akun, "daftarProgram", { programId, peran, data: dataStaf(), ...lebih });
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
  test("peserta dewasa: pendaftar dari salinan profil, keanggotaan, foto, penghitung; profil tidak ditulis", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("peserta-dewasa");
    const profilAwal = await alur.baca(`pengguna/${a.uid}`);
    assert.equal(profilAwal.adaFoto, true, "prasyarat: server menandai foto profil (A-162)");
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
    const { setuju: tersimpan, ...salinan } = p.data;
    assert.deepEqual(salinan, salinProfil(profilAwal), "data = salinan profil, tanpa isian");
    assert.deepEqual({ ...tersimpan, pada: undefined }, { data: true, rekaman: true, kontrak: true, versi: S.VERSI_KEBIJAKAN, pada: undefined });
    assert.ok(ms(tersimpan.pada) >= sebelum - 1000 && ms(tersimpan.pada) <= Date.now() + 1000, "setuju.pada dari jam server");
    assert.ok(ms(p.dibuat) >= sebelum - 1000);

    const k = await bacaAnggota(a.uid);
    assert.deepEqual(S.periksaBentukDokumen("keanggotaan", k, a.uid), []);
    assert.deepEqual(
      { ...k, dibuat: undefined, diperbarui: undefined },
      { uid: a.uid, programId: pid, peran: "peserta", status: "menunggu", kelas: null, mapel: [], nama: profilAwal.nama, dibuat: undefined, diperbarui: undefined },
    );

    // Salinan foto profil di bucket: isi sama, tipe tersimpan, metadata pemilik.
    assert.ok((await unduhFoto(pid, a.uid)).equals(await unduhFotoAkun(a.uid)));
    const [meta] = await bucket.file(jalurFoto(pid, a.uid)).getMetadata();
    assert.equal(meta.contentType, "image/jpeg");
    assert.equal(meta.metadata.pemilik, a.uid);

    const program = await bacaProgram(pid);
    assert.equal(program.jumlahPendaftar, 1);
    assert.equal(program.jumlahTentor, 0);
    assert.equal(program.jumlahFasilitator, 0);
    assert.equal(ms(program.diperbarui), ms(PROGRAM_DASAR.diperbarui), "program.diperbarui (token konkurensi simpan) tidak disentuh");

    assert.deepEqual(await alur.baca(`pengguna/${a.uid}`), profilAwal, "profil tidak ditulis pendaftaran");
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

  test("di bawah 18 menurut profil: wajib izin orang tua untuk peserta, staf, dan seminar (A-165)", async () => {
    const pid = await semaiProgram();
    const seminar = await semaiSeminar();
    const a = await alur.akun("peserta-anak", { profil: PROFIL_ANAK });
    const pesan = "Persetujuan orang tua atau wali wajib untuk pendaftar di bawah 18 tahun.";
    await harapGalat(daftarPeserta(a, pid), "invalid-argument", pesan, "tanpa izin");
    await harapGalat(daftarPeserta(a, pid, { data: dataPeserta({ setuju: setuju("peserta", { izinOrangTua: false }) }) }), "invalid-argument", pesan, "izin false");
    await harapGalat(daftarStaf(a, pid, "tentor"), "invalid-argument", pesan, "staf");
    await harapGalat(daftarSeminar(a, seminar), "invalid-argument", pesan, "seminar");
    await tidakAdaJejak(pid, a.uid);
    assert.equal(await bacaPendaftar(seminar, a.uid), undefined);

    assert.deepEqual(await daftarPeserta(a, pid, { data: dataPesertaAnak() }), { status: "menunggu" });
    assert.equal((await bacaPendaftar(pid, a.uid)).data.setuju.izinOrangTua, true);
    await daftarSeminar(a, seminar, { data: dataSeminar({ setuju: setuju("seminar", { izinOrangTua: true }) }) });
    assert.equal((await bacaPendaftar(seminar, a.uid)).data.setuju.izinOrangTua, true);

    // Orang dewasa yang mengirim centang itu: tidak disimpan.
    const dewasa = await alur.akun("peserta-dewasa-izin");
    await daftarPeserta(dewasa, pid, { data: dataPesertaAnak() });
    assert.equal("izinOrangTua" in (await bacaPendaftar(pid, dewasa.uid)).data.setuju, false);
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

  test("persetujuan yang tidak lengkap dan isian pertanyaan yang tidak dikenal ditolak; jawaban tersimpan", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("peserta-validasi");
    await harapGalat(
      daftarPeserta(a, pid, { data: dataPeserta({ setuju: setuju("peserta", { kontrak: false }) }) }),
      "invalid-argument",
      "Semua persetujuan wajib dicentang.",
    );
    await harapGalat(
      daftarPeserta(a, pid, { isian: { lain: { teks: "x" } } }),
      "invalid-argument",
      "Jawaban memuat pertanyaan yang tidak ada di formulir ini.",
    );
    await tidakAdaJejak(pid, a.uid);
    await daftarPeserta(a, pid, { isian: { asal: { teks: "Dari teman" } } });
    assert.deepEqual((await bacaPendaftar(pid, a.uid)).data.isian, { asal: { teks: "Dari teman" } });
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
  test("tentor: pendaftar memuat kampus, jurusan, dan angkatan dari profil; keanggotaan, penghitung, foto", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("tentor-ok", { jenjang: "s1" });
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
    assert.deepEqual([p.data.kampus, p.data.fakultas, p.data.jurusan, p.data.angkatan], [profilAwal.s1.kampus, profilAwal.s1.fakultas, profilAwal.s1.prodi, profilAwal.s1.tahunMasuk]);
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
    assert.equal(k.nama, profilAwal.nama);
    assert.equal(k.programId, pid);

    assert.equal(await adaFoto(pid, a.uid), true);
    const program = await bacaProgram(pid);
    assert.equal(program.jumlahTentor, 1);
    assert.equal(program.jumlahPendaftar, 0, "penghitung peserta tidak ikut naik");
    assert.equal(program.jumlahFasilitator, 0);
    assert.deepEqual(await alur.baca(`pengguna/${a.uid}`), profilAwal);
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

  test("persetujuan tampil di tim berupa boolean; kesanggupan wajib; versi kebijakan diperiksa", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("tentor-validasi");
    const tidakTampil = setuju("tentor", { tampilTim: false });
    await daftarStaf(a, pid, "tentor", { data: dataStaf({ setuju: tidakTampil }) });
    assert.equal((await bacaPendaftar(pid, a.uid)).data.setuju.tampilTim, false, "boleh tidak tampil di tim");

    const b = await alur.akun("tentor-validasi-b");
    await harapGalat(daftarStaf(b, pid, "tentor", { data: dataStaf({ kesanggupan: false }) }), "invalid-argument", "Kesanggupan mengikuti program wajib dicentang.");
    await harapGalat(daftarStaf(b, pid, "tentor", { data: dataStaf({ setuju: { ...tidakTampil, tampilTim: "ya" } }) }), "invalid-argument", "Semua persetujuan wajib dicentang.");
    await harapGalat(daftarStaf(b, pid, "tentor", { data: dataStaf({ setuju: { ...tidakTampil, versi: "2026-11" } }) }), "invalid-argument", "Setujui kebijakan privasi terbaru lebih dulu.");
    await tidakAdaJejak(pid, b.uid);
  });

  test("pertanyaan staf: wajib dijawab, batas panjang, dan tersimpan di data.isian", async () => {
    const pertanyaan = [{ id: "motif", label: "Kenapa ingin mengajar?", jenis: "teks", wajib: true, maks: 200 }];
    const pid = await semaiProgram({}, { tentor: { pertanyaan } });
    const a = await alur.akun("tentor-tambahan");
    await harapGalat(daftarStaf(a, pid, "tentor"), "invalid-argument", 'Pertanyaan "Kenapa ingin mengajar?" wajib diisi.');
    await harapGalat(daftarStaf(a, pid, "tentor", { isian: { motif: { teks: "x".repeat(201) } } }), "invalid-argument", 'Jawaban "Kenapa ingin mengajar?" maksimal 200 karakter.');
    await daftarStaf(a, pid, "tentor", { isian: { motif: { teks: "Ingin berbagi ilmu." } } });
    assert.deepEqual((await bacaPendaftar(pid, a.uid)).data.isian, { motif: { teks: "Ingin berbagi ilmu." } });
  });
});

// ---------------------------------------------------------------------------------------------
// Syarat profil dan jenjang (A-163, A-164)

const GALAT_PROFIL = "Lengkapi profil terlebih dahulu.";
const GALAT_JENJANG = "Status pendidikan di profilmu tidak diterima untuk pendaftaran ini.";

describe("syarat profil dan jenjang", () => {
  test("profil yang belum lengkap ditolak untuk semua peran dan seminar, tanpa jejak", async () => {
    const pid = await semaiProgram();
    const seminar = await semaiSeminar();
    const a = await alur.akun("profil-kurang");
    const utuh = await alur.baca(`pengguna/${a.uid}`);
    const kurang = {
      "tanpa kode pos": { kodePos: deleteField() },
      "nomor HP salah": { noHp: "123" },
      "tanpa Instagram": { instagram: deleteField() },
      "tanpa jenjang": { jenjang: deleteField() },
      "tanpa minat": { minat: [] },
      "tanpa persetujuan data": { setujuData: false },
      "luar negeri tanpa kota": { negara: "Jepang" },
    };
    for (const [nama, perubahan] of Object.entries(kurang)) {
      await ubahProfil(a.uid, perubahan);
      await harapGalat(daftarPeserta(a, pid), "failed-precondition", GALAT_PROFIL, nama);
      await harapGalat(daftarStaf(a, pid, "tentor"), "failed-precondition", GALAT_PROFIL, `${nama} (staf)`);
      await harapGalat(daftarSeminar(a, seminar), "failed-precondition", GALAT_PROFIL, `${nama} (seminar)`);
      await alur.seed((db) => setDoc(doc(db, `pengguna/${a.uid}`), utuh));
    }
    await tidakAdaJejak(pid, a.uid);
    assert.equal(await bacaPendaftar(seminar, a.uid), undefined);
    assert.deepEqual(await daftarPeserta(a, pid), { status: "menunggu" }, "profil utuh lolos");
  });

  test("tiap jenjang menyalin kolomnya sendiri; alamat luar negeri ikut", async () => {
    const pid = await semaiProgram();
    const harap = {
      sma: ["alamat", "instagram", "jenisKelamin", "jenjang", "kelas", "kodePos", "kota", "minat", "nama", "noHp", "provinsi", "sekolah", "setuju", "tanggalLahir"],
      gapYear: ["alamat", "instagram", "jenisKelamin", "jenjang", "kodePos", "kota", "minat", "nama", "noHp", "provinsi", "sekolah", "setuju", "tahunLulus", "tanggalLahir"],
      s1: ["alamat", "angkatan", "fakultas", "instagram", "jenisKelamin", "jenjang", "jurusan", "kampus", "kodePos", "kota", "nama", "noHp", "provinsi", "setuju", "tanggalLahir"],
      s2: ["alamat", "angkatan", "fakultas", "instagram", "jenisKelamin", "jenjang", "jurusan", "kampus", "kodePos", "kota", "nama", "noHp", "provinsi", "s1", "setuju", "tanggalLahir"],
    };
    for (const [jenjang, kunci] of Object.entries(harap)) {
      const a = await alur.akun(`salin-${jenjang.toLowerCase()}`, { jenjang });
      await daftarPeserta(a, pid);
      const p = await bacaPendaftar(pid, a.uid);
      assert.deepEqual(Object.keys(p.data).sort(), kunci, jenjang);
      assert.deepEqual(S.periksaBentukDokumen("pendaftar", p, a.uid), [], jenjang);
    }
    const luar = await alur.akun("jenjang-luar", { profil: { negara: "Jepang", kotaLuar: "Osaka", noHp: "+819012345678" } });
    await daftarPeserta(luar, pid);
    const data = (await bacaPendaftar(pid, luar.uid)).data;
    assert.deepEqual([data.negara, data.kotaLuar, data.noHp], ["Jepang", "Osaka", "+819012345678"]);
  });

  test("akun lama tanpa jenis kelamin tetap bisa mendaftar; salinannya tanpa jenisKelamin (A-176)", async () => {
    const pid = await semaiProgram();
    const seminar = await semaiSeminar();
    const a = await alur.akun("tanpa-jenis-kelamin");
    await ubahProfil(a.uid, { jenisKelamin: deleteField() });
    assert.deepEqual(await daftarPeserta(a, pid), { status: "menunggu" });
    assert.deepEqual(await daftarSeminar(a, seminar), { status: "diterima" });
    for (const p of [await bacaPendaftar(pid, a.uid), await bacaPendaftar(seminar, a.uid)]) {
      assert.equal("jenisKelamin" in p.data, false);
      assert.deepEqual(S.periksaBentukDokumen("pendaftar", p, a.uid), []);
    }
    const b = await alur.akun("laki-laki", { profil: { jenisKelamin: "lakiLaki" } });
    await daftarPeserta(b, pid);
    assert.equal((await bacaPendaftar(pid, b.uid)).data.jenisKelamin, "lakiLaki");
  });

  test("jenjang di luar daftar peran ditolak; daftar kosong berarti belum dibuka; seminar juga", async () => {
    const pid = await semaiProgram({}, { tentor: { jenjang: ["s1", "s2"] }, fasilitator: { jenjang: [] } });
    const seminar = await semaiSeminar({ pendaftaran: pendaftaranTerbuka({ peserta: { info: "", pertanyaan: [], jenjang: ["s1"] } }) });
    const tertutup = await semaiSeminar({ pendaftaran: {} });
    const a = await alur.akun("jenjang-sma");
    await harapGalat(daftarStaf(a, pid, "tentor"), "failed-precondition", GALAT_JENJANG, "tentor");
    await harapGalat(daftarStaf(a, pid, "fasilitator"), "failed-precondition", "Pendaftaran fasilitator belum dibuka.", "daftar kosong");
    await harapGalat(daftarSeminar(a, seminar), "failed-precondition", GALAT_JENJANG, "seminar");
    await harapGalat(daftarSeminar(a, tertutup), "failed-precondition", "Pendaftaran belum dibuka.", "seminar tanpa pengaturan");
    await tidakAdaJejak(pid, a.uid);
    assert.deepEqual(await daftarPeserta(a, pid), { status: "menunggu" }, "peran peserta menerima SMA");
  });

  test("syarat jenjang hanya untuk pendaftar baru; yang sudah terdaftar tetap boleh mengubah", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("jenjang-lama");
    await daftarPeserta(a, pid);
    await ubahProgram(pid, { "pendaftaran.peserta.jenjang": ["s1"] });
    assert.deepEqual(await daftarPeserta(a, pid), { status: "menunggu" });
    const b = await alur.akun("jenjang-baru");
    await harapGalat(daftarPeserta(b, pid), "failed-precondition", GALAT_JENJANG);
  });
});

// ---------------------------------------------------------------------------------------------
// Foto profil (A-141, A-142, A-162)

describe("foto profil", () => {
  const simpan = (akun, foto) => panggil(akun, "ambilFoto", { aksi: "akunSimpan", foto });
  const tanpaFoto = (nama) => alur.akun(nama, { foto: false });

  test("tanpa foto profil ditolak untuk semua peran dan seminar (A-142)", async () => {
    const pid = await semaiProgram();
    const seminar = await semaiSeminar();
    const a = await tanpaFoto("foto-tanpa");
    await harapGalat(daftarPeserta(a, pid), "failed-precondition", FOTO_AKUN_BELUM, "peserta");
    await harapGalat(daftarStaf(a, pid, "tentor"), "failed-precondition", FOTO_AKUN_BELUM, "tentor");
    await harapGalat(daftarStaf(a, pid, "fasilitator"), "failed-precondition", FOTO_AKUN_BELUM, "fasilitator");
    await harapGalat(daftarSeminar(a, seminar), "failed-precondition", FOTO_AKUN_BELUM, "seminar");
    await tidakAdaJejak(pid, a.uid);
    assert.equal(await adaFotoAkun(a.uid), false);
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 0);
  });

  test("SVG, GIF, dan HTML yang mengaku gambar ditolak dan tidak menandai adaFoto", async () => {
    const a = await tanpaFoto("foto-palsu");
    const svg = Buffer.from('<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"><script>alert(1)</script></svg>');
    const gif = Buffer.concat([Buffer.from("GIF89a"), Buffer.alloc(64)]);
    const html = Buffer.from("<!DOCTYPE html><html><body>bukan foto</body></html>");
    for (const [nama, byte] of [["svg", svg], ["gif", gif], ["html", html]]) {
      for (const tipe of ["image/png", "image/jpeg", "image/webp"]) {
        await harapGalat(simpan(a, kirimFoto(tipe, byte)), "invalid-argument", "Foto profil tidak valid.", `${nama} sebagai ${tipe}`);
      }
    }
    assert.equal(await adaFotoAkun(a.uid), false);
    assert.equal("adaFoto" in (await alur.baca(`pengguna/${a.uid}`)), false);
  });

  test("tipe yang dinyatakan harus cocok dengan tanda tangan berkas", async () => {
    const a = await tanpaFoto("foto-tipe");
    const kasus = [
      ["PNG sebagai JPEG", kirimFoto("image/jpeg", buatBerkas(PNG))],
      ["WebP sebagai PNG", kirimFoto("image/png", buatBerkas(WEBP))],
      ["JPEG sebagai WebP", kirimFoto("image/webp", buatBerkas(JPEG))],
      // Berkas yang lebih pendek dari 12 byte tidak punya tanda tangan lengkap.
      ["terlalu pendek", kirimFoto("image/jpeg", Buffer.from(JPEG.slice(0, 8)))],
    ];
    for (const [nama, foto] of kasus) await harapGalat(simpan(a, foto), "invalid-argument", "Foto profil tidak valid.", nama);
    assert.equal(await adaFotoAkun(a.uid), false);
  });

  test("JPEG, PNG, dan WebP sah; salinan pendaftaran memakai contentType masing-masing", async () => {
    const pid = await semaiProgram();
    for (const [tipe, awal] of [["image/jpeg", JPEG], ["image/png", PNG], ["image/webp", WEBP]]) {
      const a = await alur.akun(`foto-sah-${tipe.slice(6)}`, { foto: kirimFoto(tipe, buatBerkas(awal, 3000)) });
      await daftarPeserta(a, pid);
      const [meta] = await bucket.file(jalurFoto(pid, a.uid)).getMetadata();
      assert.equal(meta.contentType, tipe);
      assert.equal(Number(meta.size), 3000);
    }
  });

  test("batas ukuran: tepat 1.572.864 byte sah, lebih satu byte ditolak", async () => {
    const pas = await tanpaFoto("foto-pas");
    const lebih = await tanpaFoto("foto-lebih");
    await simpan(pas, fotoJpeg(MAKS_FOTO));
    assert.equal((await unduhFotoAkun(pas.uid)).length, MAKS_FOTO);
    await harapGalat(simpan(lebih, fotoJpeg(MAKS_FOTO + 1)), "invalid-argument", "Foto profil tidak valid.");
    assert.equal(await adaFotoAkun(lebih.uid), false);
  });

  test("base64 rusak ditolak: karakter ilegal, URL data, spasi, base64url, padding salah", async () => {
    const a = await tanpaFoto("foto-base64");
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
      await harapGalat(simpan(a, { tipe: "image/jpeg", base64 }), "invalid-argument", "Foto profil tidak valid.", nama);
    }
    assert.equal(await adaFotoAkun(a.uid), false);
  });

  test("bentuk foto di luar kontrak ditolak sebagai masukan tidak sah", async () => {
    const a = await tanpaFoto("foto-bentuk");
    const kasus = [
      { tipe: "image/gif", base64: "AAAA" },
      { tipe: "image/svg+xml", base64: "AAAA" },
      { tipe: "image/jpeg", base64: "" },
      { tipe: "image/jpeg", base64: "A".repeat(4 * 1024 * 1024 + 4) },
      { tipe: "image/jpeg", base64: "AAAA", url: "https://contoh.id/foto.jpg" },
      { base64: "AAAA" },
      "bukan objek",
    ];
    for (const foto of kasus) await harapGalat(simpan(a, foto), "invalid-argument", undefined, JSON.stringify(foto).slice(0, 60));
  });

  test("kirim ulang: salinan yang hilang dipulihkan dari foto akun; tanpa foto akun ditolak dan data tetap", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("foto-hilang");
    await daftarPeserta(a, pid);
    await bucket.file(jalurFoto(pid, a.uid)).delete();
    assert.deepEqual(await daftarPeserta(a, pid), { status: "menunggu" });
    assert.ok((await unduhFoto(pid, a.uid)).equals(await unduhFotoAkun(a.uid)), "salinan sama dengan foto akun");

    const sebelum = await bacaPendaftar(pid, a.uid);
    await bucket.file(jalurFotoAkun(a.uid)).delete();
    await ubahProfil(a.uid, { alamat: "Jalan Contoh Nomor 7" });
    await harapGalat(daftarPeserta(a, pid), "failed-precondition", FOTO_AKUN_BELUM);
    assert.deepEqual(await bacaPendaftar(pid, a.uid), sebelum);
    await unggahFoto(a);
    assert.deepEqual(await daftarPeserta(a, pid), { status: "menunggu" });
    assert.equal((await bacaPendaftar(pid, a.uid)).data.alamat, "Jalan Contoh Nomor 7");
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

  test("pendaftar lama yang mengirim ulang ditolak; salinan foto, dokumen, dan keanggotaan tidak berubah (semua peran)", async () => {
    const pid = await semaiProgram();
    for (const [peran, daftar] of PERAN) {
      const a = await alur.akun(`berakhir-lama-${peran}`);
      await daftar(a, pid);
      const sebelum = await ambilFoto(a, { programId: pid });
      const dokSebelum = await bacaPendaftar(pid, a.uid);
      const anggotaSebelum = await bacaAnggota(a.uid);

      await ubahProgram(pid, { berakhir: waktu(-MENIT) }); // program berakhir, jendela peran tetap terbuka (tutup besok)
      await simpanFotoAkunSeed(a.uid, buatBerkas(JPEG, 2048, 2)); // foto akun baru yang tidak boleh tersalin
      await ubahProfil(a.uid, { alamat: "Jalan Contoh Nomor 9" });
      await harapGalat(daftar(a, pid), "failed-precondition", `Pendaftaran ${peran} sudah ditutup.`, peran);

      assert.deepEqual(await ambilFoto(a, { programId: pid }), sebelum, `${peran}: foto lama tidak berubah`);
      assert.deepEqual(await bacaPendaftar(pid, a.uid), dokSebelum, `${peran}: dokumen pendaftar tidak ditulis`);
      assert.deepEqual(await bacaAnggota(a.uid), anggotaSebelum, `${peran}: keanggotaan tidak ditulis`);
      await ubahProgram(pid, { berakhir: waktu(90 * HARI) }); // pulihkan untuk peran berikutnya
    }
  });

  test("penolakan tidak menulis apa pun ke Storage: foto yang sudah ada tanpa pendaftar pun tidak tersentuh", async () => {
    const pid = await semaiBerakhir();
    const a = await alur.akun("berakhir-yatim");
    await simpanFotoSeed(pid, a.uid, buatBerkas(JPEG, 3000, 7));
    await harapGalat(daftarPeserta(a, pid), "failed-precondition", "Pendaftaran peserta sudah ditutup.");
    assert.equal(await adaFoto(pid, a.uid), true, "foto yatim tidak dihapus oleh pembersihan karena tidak pernah ditimpa");
    assert.ok((await unduhFoto(pid, a.uid)).equals(buatBerkas(JPEG, 3000, 7)), "isinya sama persis dengan sebelum panggilan");
    assert.equal(await bacaPendaftar(pid, a.uid), undefined);
  });

  test("kirim ulang ke program yang sudah berakhir juga ditolak dan datanya tidak berubah", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("berakhir-ulang");
    await daftarPeserta(a, pid);
    const sebelum = await bacaPendaftar(pid, a.uid);
    await ubahProgram(pid, { berakhir: waktu(-MENIT) });
    await harapGalat(daftarPeserta(a, pid, { isian: { asal: { teks: "Baru" } } }), "failed-precondition", "Pendaftaran peserta sudah ditutup.");
    assert.deepEqual(await bacaPendaftar(pid, a.uid), sebelum);
  });

  test("jendela yang sudah tutup tetap lebih dulu daripada berakhir (urutan galat: periode)", async () => {
    const pid = await semaiBerakhir({ buka: waktu(-3 * HARI), tutup: waktu(-HARI) });
    const belum = await semaiBerakhir({ buka: waktu(2 * HARI), tutup: waktu(3 * HARI) });
    const a = await alur.akun("berakhir-urutan");
    await harapGalat(daftarPeserta(a, pid), "failed-precondition", "Pendaftaran peserta sudah ditutup.");
    await harapGalat(daftarPeserta(a, belum), "failed-precondition", "Pendaftaran peserta belum dibuka.", "belum dibuka didahulukan atas berakhir");
  });

  test("program yang data pesertanya sudah dihapus ditolak seperti program berakhir, seminar juga: tanpa jejak (A-209)", async () => {
    const dataDihapus = waktu(-HARI);
    const pid = await semaiProgram({ dataDihapus });
    const seminar = await semaiSeminar({ dataDihapus });
    for (const [peran, daftar] of PERAN) {
      const a = await alur.akun(`arsip-${peran}`);
      await harapGalat(daftar(a, pid), "failed-precondition", `Pendaftaran ${peran} sudah ditutup.`, peran);
      await tidakAdaJejak(pid, a.uid);
    }
    const s = await alur.akun("arsip-seminar");
    await harapGalat(daftarSeminar(s, seminar), "failed-precondition", "Pendaftaran sudah ditutup.", "seminar");
    assert.equal(await bacaPendaftar(seminar, s.uid), undefined);
    assert.equal((await bacaProgram(seminar)).jumlahPendaftar, 0);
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
    await ubahProfil(a.uid, { kota: "Kota Lain" });
    assert.deepEqual(await daftarPeserta(a, pid), { status: "menunggu" });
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
    await daftarStaf(a, pid, "tentor");
    const foto = await unduhFoto(pid, a.uid);
    await simpanFotoAkunSeed(a.uid, buatBerkas(JPEG, 2048, 9)); // percobaan yang ditolak tidak boleh menyalinnya
    const anggota = await bacaAnggota(a.uid);

    const pesan = "Kamu sudah mendaftar sebagai tentor di program ini.";
    await harapGalat(daftarStaf(a, pid, "fasilitator"), "failed-precondition", pesan, "fasilitator");
    await harapGalat(daftarPeserta(a, pid), "failed-precondition", pesan, "peserta");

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
      assert.equal(k.nama, "Adik Pejuang", nama);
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
    for (let i = 0; i < 3; i++) {
      await ubahProfil(a.uid, { nama: `Adik Pejuang ${i}` });
      assert.deepEqual(await daftarPeserta(a, pid), { status: "menunggu" });
    }
    const sesudah = await bacaAnggota(a.uid);
    assert.deepEqual(sesudah, sebelum, "keanggotaan tidak ditulis ulang (nama dan diperbarui tetap)");
    assert.equal(sesudah.nama, "Adik Pejuang");
    const programSesudah = await bacaProgram(pid);
    assert.equal(programSesudah.jumlahPendaftar, programSebelum.jumlahPendaftar);
    assert.equal((await bacaPendaftar(pid, a.uid)).data.nama, "Adik Pejuang 2");
  });

  test("keanggotaan menunjuk program ini tetapi pendaftarnya belum ada: ditulis ulang mengikuti pendaftar baru", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("kunci-janggal");
    await semaiAnggota(a.uid, pid, { status: "diterima", kelas: "A", nama: "Sisa Lama" });
    assert.deepEqual(await daftarPeserta(a, pid), { status: "menunggu" });
    const k = await bacaAnggota(a.uid);
    assert.equal(k.status, "menunggu");
    assert.equal(k.kelas, null);
    assert.equal(k.nama, "Adik Pejuang");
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
  test("kirim ulang mengambil profil terbaru dan setuju.pada, bukan status, dibuat, atau penghitung", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("ulang-data");
    await daftarPeserta(a, pid);
    const pertama = await bacaPendaftar(pid, a.uid);
    await ubahProfil(a.uid, { alamat: "Jalan Contoh Nomor 3", nama: "Adik Pejuang Putri" });
    assert.deepEqual(await daftarPeserta(a, pid), { status: "menunggu" });
    const kedua = await bacaPendaftar(pid, a.uid);
    assert.equal(kedua.data.alamat, "Jalan Contoh Nomor 3");
    assert.equal(kedua.data.nama, "Adik Pejuang Putri");
    assert.equal(ms(kedua.dibuat), ms(pertama.dibuat));
    assert.ok(ms(kedua.diperbarui) >= ms(pertama.diperbarui));
    assert.ok(ms(kedua.data.setuju.pada) >= ms(pertama.data.setuju.pada));
    assert.equal(kedua.status, "menunggu");
    assert.equal(kedua.uid, a.uid);
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 1);
  });

  test("pendaftar yang sudah diputuskan admin (diterima, kelas A) tetap diterima dan berkelas saat kirim ulang", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("ulang-diterima");
    await daftarPeserta(a, pid);
    await alur.seed(async (db) => {
      await updateDoc(doc(db, `program/${pid}/pendaftar/${a.uid}`), { status: "diterima", kelas: "A", catatanAdmin: "Lengkap." });
      await updateDoc(doc(db, `keanggotaan/${a.uid}`), { status: "diterima", kelas: "A" });
    });
    await ubahProfil(a.uid, { kota: "Kota Pindah" });
    assert.deepEqual(await daftarPeserta(a, pid), { status: "diterima" });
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

  test("staf diterima: nama di slot langsung mengikuti izin tampil di tim dan nama terbaru saat kirim ulang (A-219)", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("ulang-tampil-tim");
    await ubahProfil(a.uid, { nama: "Rangga Saputra" });
    await daftarStaf(a, pid, "tentor");
    const [lain, fasil] = [{ uid: "tentor-lain", nama: "Orang Lain" }, { uid: "fasil-lain", nama: "Fasil L." }];
    const slot = (kelas, mapel, tentor) => ({
      kelas,
      mapel,
      tentor,
      tentorUid: tentor.map((o) => o.uid),
      fasilitator: [fasil],
      fasilitatorUid: [fasil.uid],
      diperbarui: waktu(-HARI),
    });
    const saya = { uid: a.uid, nama: "Rangga Saputra" };
    const awal = { A_pk: slot("A", "pk", [lain, saya]), B_pm: slot("B", "pm", [saya]), A_pm: slot("A", "pm", [lain]) };
    await alur.seed(async (db) => {
      await updateDoc(doc(db, `program/${pid}/pendaftar/${a.uid}`), { status: "diterima" });
      await updateDoc(doc(db, `keanggotaan/${a.uid}`), { status: "diterima", mapel: ["pk", "pm"] });
      for (const [id, isi] of Object.entries(awal)) await setDoc(doc(db, `program/${pid}/slot/${id}`), isi);
    });
    const bacaSlot = async () => Object.fromEntries(await Promise.all(Object.keys(awal).map(async (id) => [id, await alur.baca(`program/${pid}/slot/${id}`)])));
    const kirim = (tampilTim) => daftarStaf(a, pid, "tentor", { data: dataStaf({ setuju: setuju("tentor", { tampilTim }) }) });

    // Izin dicabut: nama depan dan inisial di semua slotnya, tanpa menunggu admin menyimpan penempatan lagi.
    assert.deepEqual(await kirim(false), { status: "diterima" });
    const dicabut = await bacaSlot();
    for (const id of ["A_pk", "B_pm"]) {
      const { tentor, diperbarui, ...sisa } = dicabut[id];
      const { tentor: tentorAwal, diperbarui: lama, ...sisaAwal } = awal[id];
      assert.deepEqual(tentor, tentorAwal.map((o) => (o.uid === a.uid ? { uid: a.uid, nama: "Rangga S." } : o)), id);
      assert.deepEqual(sisa, sisaAwal, `${id}: urutan, uid, dan fasilitator tetap`);
      assert.ok(ms(diperbarui) > ms(lama), id);
    }
    assert.equal(ms(dicabut.A_pm.diperbarui), ms(awal.A_pm.diperbarui), "slot orang lain tidak ditulis");

    // Kirim ulang tanpa perubahan nama tidak menulis slot.
    await kirim(false);
    const tetap = await bacaSlot();
    for (const id of Object.keys(awal)) assert.equal(ms(tetap[id].diperbarui), ms(dicabut[id].diperbarui), id);

    // Izin diberikan lagi, dan nama di profil sudah diperbaiki: nama lengkap yang baru.
    await ubahProfil(a.uid, { nama: "Rangga Putra Saputra" });
    await kirim(true);
    const lagi = await bacaSlot();
    assert.deepEqual(lagi.A_pk.tentor, [lain, { uid: a.uid, nama: "Rangga Putra Saputra" }]);
    assert.deepEqual(lagi.B_pm.tentor, [{ uid: a.uid, nama: "Rangga Putra Saputra" }]);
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
      nama: "Nama Dari Klien",
      setuju: setuju("peserta", { pada: 0, diterima: true }),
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
    const kunciSah = ["alamat", "instagram", "jenisKelamin", "jenjang", "kelas", "kodePos", "kota", "minat", "nama", "noHp", "provinsi", "sekolah", "setuju", "tanggalLahir"];
    assert.deepEqual(Object.keys(p.data).sort(), kunciSah.sort());
    assert.equal(p.data.nama, "Adik Pejuang", "data akun tidak bisa dikirim klien");
    assert.deepEqual(Object.keys(p.data.setuju).sort(), ["data", "kontrak", "pada", "rekaman", "versi"]);
    assert.ok(ms(p.data.setuju.pada) > 1_000_000_000_000, "setuju.pada ditulis server, bukan nilai kiriman");
  });
});

// ---------------------------------------------------------------------------------------------
// Seminar: perilaku lama tetap (tanpa peran, foto, dan keanggotaan)

describe("seminar", () => {
  test("seleksi otomatis: langsung diterima; salinan profil dan persetujuan; tanpa peran, foto, atau keanggotaan", async () => {
    const pid = await semaiSeminar();
    const a = await alur.akun("seminar-ok");
    const profilAwal = await alur.baca(`pengguna/${a.uid}`);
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
    const { setuju: tersimpan, ...salinan } = p.data;
    assert.deepEqual(salinan, salinProfil(profilAwal));
    assert.deepEqual([tersimpan.data, tersimpan.versi], [true, S.VERSI_KEBIJAKAN]);
    assert.equal(await bacaAnggota(a.uid), undefined, "seminar tidak menyentuh keanggotaan");
    assert.equal(await adaFoto(pid, a.uid), false);
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 1);
    assert.deepEqual(await alur.baca(`pengguna/${a.uid}`), profilAwal);
  });

  test("seleksi manual: menunggu", async () => {
    const pid = await semaiSeminar({ seleksi: "manual" });
    const a = await alur.akun("seminar-manual");
    assert.deepEqual(await daftarSeminar(a, pid), { status: "menunggu" });
    assert.equal((await bacaPendaftar(pid, a.uid)).status, "menunggu");
  });

  test("peran selain peserta ditolak; persetujuan seminar wajib; kunci lama foto tidak dikenal", async () => {
    const pid = await semaiSeminar();
    const a = await alur.akun("seminar-foto");
    const g = await harapGalat(daftarSeminar(a, pid, { foto: fotoJpeg() }), "invalid-argument", undefined, "foto");
    assert.match(g.message, /kunci tidak dikenal/);
    for (const peran of ["tentor", "fasilitator"]) {
      await harapGalat(daftarSeminar(a, pid, { peran }), "invalid-argument", "Seminar hanya untuk peserta.", peran);
    }
    await harapGalat(daftarSeminar(a, pid, { data: {} }), "invalid-argument", "Setujui kebijakan privasi terbaru lebih dulu.", "tanpa setuju");
    await harapGalat(daftarSeminar(a, pid, { data: dataSeminar({ setuju: setuju("seminar", { data: false }) }) }), "invalid-argument", "Semua persetujuan wajib dicentang.");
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
    await ubahProfil(a.uid, { kota: "Kota Surabaya" });
    assert.deepEqual(await daftarSeminar(a, batas), { status: "diterima" });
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
    await ubahProfil(a.uid, { alamat: "Jl. Baru 22" });
    assert.deepEqual(await daftarSeminar(a, pid), { status: "diterima" });
    assert.equal((await bacaPendaftar(pid, a.uid)).data.alamat, "Jl. Baru 22");
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 1);
    await alur.seed((db) => updateDoc(doc(db, `program/${pid}/pendaftar/${a.uid}`), { status: "ditolak" }));
    await harapGalat(daftarSeminar(a, pid), "failed-precondition", "Pendaftaranmu di program ini tidak diterima.");
  });

  test("pertanyaan seminar divalidasi dan disimpan", async () => {
    const pertanyaan = [{ id: "harapan", label: "Harapanmu?", jenis: "teks", wajib: true, maks: 200 }];
    const pid = await semaiSeminar({ pendaftaran: pendaftaranTerbuka({ peserta: { info: "", pertanyaan, jenjang: SEMUA } }) });
    const a = await alur.akun("seminar-tanya");
    await harapGalat(daftarSeminar(a, pid), "invalid-argument", 'Pertanyaan "Harapanmu?" wajib diisi.');
    await tidakAdaJejak(pid, a.uid);
    await daftarSeminar(a, pid, { isian: { harapan: { teks: "Tahu jurusan." } } });
    assert.deepEqual((await bacaPendaftar(pid, a.uid)).data.isian, { harapan: { teks: "Tahu jurusan." } });
  });
});

// ---------------------------------------------------------------------------------------------
// batalDaftarProgram

const PESAN_DIPUTUSKAN = "Pendaftaran ini sudah diputuskan panitia. Untuk mundur, buka halaman Data saya.";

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
    assert.deepEqual(await daftarPeserta(a, pid), { status: "menunggu" });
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

  test("setelah batal: catatan internal admin hilang; data profil tetap (A-148); pendaftar, keanggotaan, foto, dan penghitung seperti semula", async () => {
    const pid = await semaiProgram();
    const lain = await semaiProgram({ judul: "Bimbel Lain Catatan" });
    const a = await alur.akun("batal-sisa", { profil: PROFIL_ANAK });
    const kontrol = await alur.akun("batal-sisa-kontrol");
    await daftarPeserta(a, pid, { data: dataPesertaAnak() });
    await daftarPeserta(kontrol, pid);
    const catatan = { uid: a.uid, teks: "Catatan rahasia seleksi: kurang aktif", diperbarui: waktu(-MENIT) };
    await alur.seed(async (db) => {
      await setDoc(doc(db, `program/${pid}/catatanInternal/${a.uid}`), catatan);
      await setDoc(doc(db, `program/${pid}/catatanInternal/${kontrol.uid}`), { ...catatan, uid: kontrol.uid });
      // Catatan di program LAIN tentang orang yang sama bukan urusan pembatalan di program ini.
      await setDoc(doc(db, `program/${lain}/catatanInternal/${a.uid}`), catatan);
    });
    const profil = await alur.baca(`pengguna/${a.uid}`);
    for (const kolom of ["noHp", "alamat", "tanggalLahir", "jenjang", "minat", "setujuWali", "adaFoto"]) assert.ok(kolom in profil, `prasyarat: data profil ${kolom} ada`);
    assert.equal((await pindaiJejakProgram(pid, a.uid)).length > 0, true, "prasyarat: pemindai menemukan jejak sebelum batal");

    assert.deepEqual(await batal(a, pid), { dibatalkan: true });

    await tidakAdaJejak(pid, a.uid);
    assert.equal(await alur.baca(`program/${pid}/catatanInternal/${a.uid}`), undefined, "catatan internal dihapus");
    assert.deepEqual(await pindaiJejakProgram(pid, a.uid), [], "tidak ada jejak uid di dokumen program itu dan keanggotaan");
    // Profil diisi dan diubah di Profil (A-147), jadi milik akun dan tetap sampai akun dihapus (A-148): batal tidak menyentuhnya.
    assert.deepEqual(await alur.baca(`pengguna/${a.uid}`), profil, "profil, termasuk data pendaftaran di profil, tetap persis");
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 1, "penghitung turun tepat satu (tidak dua kali)");
    assert.ok(await alur.baca(`program/${lain}/catatanInternal/${a.uid}`), "catatan di program lain tidak tersentuh");
    // Orang lain di program yang sama tidak tersentuh.
    assert.ok(await alur.baca(`program/${pid}/catatanInternal/${kontrol.uid}`));
    assert.ok(await bacaPendaftar(pid, kontrol.uid));
    assert.equal((await alur.baca(`pengguna/${kontrol.uid}`)).noHp, "081234567890");
  });

  test("data profil tetap setelah batal di program mana pun, juga setelah pendaftaran terakhir batal (A-148)", async () => {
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
    assert.equal(masihTerdaftar.noHp, "081234567890", "masih terdaftar di seminar: data profil tetap");
    assert.ok("alamat" in masihTerdaftar && "minat" in masihTerdaftar);
    assert.ok(await alur.baca(`program/${seminar}/catatanInternal/${a.uid}`), "catatan seminar tidak tersentuh");

    await batal(a, seminar);
    assert.equal(await alur.baca(`program/${seminar}/catatanInternal/${a.uid}`), undefined, "seminar juga dibersihkan setelah batal");
    assert.deepEqual(await alur.baca(`pengguna/${a.uid}`), masihTerdaftar, "tidak terdaftar di mana pun: data profil tetap sampai akun dihapus");
    assert.deepEqual(await pindaiJejakProgram(seminar, a.uid), []);
    assert.deepEqual(await pindaiJejakProgram(bimbel, a.uid), []);
  });

  test("seminar: batal membersihkan catatan internal; data profil tetap (A-148)", async () => {
    const seminar = await semaiSeminar({ seleksi: "manual" });
    const a = await alur.akun("batal-seminar-sisa");
    await daftarSeminar(a, seminar);
    await alur.seed((db) => setDoc(doc(db, `program/${seminar}/catatanInternal/${a.uid}`), { uid: a.uid, teks: "Catatan seminar", diperbarui: waktu(-MENIT) }));
    const profilAwal = await alur.baca(`pengguna/${a.uid}`);
    assert.equal(profilAwal.noHp, "081234567890", "prasyarat: data profil ada");

    assert.deepEqual(await batal(a, seminar), { dibatalkan: true });
    assert.equal(await bacaPendaftar(seminar, a.uid), undefined);
    assert.equal(await alur.baca(`program/${seminar}/catatanInternal/${a.uid}`), undefined);
    assert.deepEqual(await alur.baca(`pengguna/${a.uid}`), profilAwal, "profil, termasuk nomor HP, alamat, dan minat, tetap persis");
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

  test("profil yang sudah hilang atau tanpa data pendaftaran: batal tetap berhasil dan tidak membuat profil", async () => {
    const pid = await semaiProgram({ jumlahPendaftar: 1 });
    const a = await alur.akun("batal-tanpa-salinan");
    await semaiPendaftar(pid, a.uid, { status: "menunggu" });
    await ubahProfil(a.uid, { noHp: deleteField() });
    assert.equal("noHp" in (await alur.baca(`pengguna/${a.uid}`)), false, "prasyarat: profil tanpa data pendaftaran");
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

  test("seminar selama periode buka: menunggu atau diterima otomatis boleh batal, yang diputuskan panitia ditolak; keanggotaan tidak disentuh", async () => {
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
    assert.ok(await bacaPendaftar(manual, a.uid));
    assert.equal((await bacaProgram(manual)).jumlahPendaftar, 1);
  });

  test("seminar setelah periode tutup (A-219): yang menunggu tetap boleh batal, yang diterima otomatis tidak; program yang tidak terbit disembunyikan", async () => {
    const manual = await semaiSeminar({ seleksi: "manual" });
    const otomatis = await semaiSeminar();
    const selesai = await semaiSeminar({ seleksi: "manual" });
    const a = await alur.akun("batal-seminar-tutup");
    for (const pid of [manual, otomatis, selesai]) await daftarSeminar(a, pid);
    for (const pid of [manual, otomatis, selesai]) await ubahProgram(pid, { tutup: waktu(-MENIT) });
    await ubahProgram(selesai, { status: "selesai" });

    assert.equal((await bacaPendaftar(manual, a.uid)).status, "menunggu", "prasyarat");
    assert.deepEqual(await batal(a, manual), { dibatalkan: true });
    assert.equal(await bacaPendaftar(manual, a.uid), undefined);
    assert.equal((await bacaProgram(manual)).jumlahPendaftar, 0);
    await harapGalat(batal(a, manual), "not-found", "Kamu belum terdaftar di program ini.", "sudah batal");

    assert.equal((await bacaPendaftar(otomatis, a.uid)).status, "diterima", "prasyarat");
    await harapGalat(batal(a, otomatis), "failed-precondition", "Pendaftaran sudah ditutup.", "diterima otomatis");
    assert.ok(await bacaPendaftar(otomatis, a.uid));
    assert.equal((await bacaProgram(otomatis)).jumlahPendaftar, 1);

    assert.equal((await bacaPendaftar(selesai, a.uid)).status, "menunggu", "prasyarat");
    await harapGalat(batal(a, selesai), "not-found", "Program tidak ditemukan.", "seminar yang tidak terbit");
    assert.ok(await bacaPendaftar(selesai, a.uid));
  });

  test("seminar: batal menghapus penunjuk Konsultasi Jurusan ke seminar itu; penunjuk ke seminar lain tetap (A-219)", async () => {
    const dituju = await semaiSeminar();
    const lain = await semaiSeminar();
    const [a, b] = [await alur.akun("batal-konsultasi"), await alur.akun("batal-konsultasi-lain")];
    for (const akun of [a, b]) await daftarSeminar(akun, dituju);
    const penunjuk = (akun) => `konsultasiSeminar/${akun.uid}`;
    await alur.seed(async (db) => {
      await setDoc(doc(db, penunjuk(a)), { programId: dituju, diperbarui: waktu(-MENIT) });
      await setDoc(doc(db, penunjuk(b)), { programId: lain, diperbarui: waktu(-MENIT) });
    });

    for (const akun of [a, b]) assert.deepEqual(await batal(akun, dituju), { dibatalkan: true });
    assert.equal(await alur.baca(penunjuk(a)), undefined, "penunjuk ke seminar yang dibatalkan hilang");
    assert.equal((await alur.baca(penunjuk(b)))?.programId, lain, "penunjuk ke seminar lain tidak tersentuh");
  });
});

// ---------------------------------------------------------------------------------------------
// ambilFoto

describe("ambilFoto", () => {
  test("pemilik mengambil fotonya sendiri (tanpa uid atau dengan uid sendiri); isi dan tipe sama", async () => {
    const pid = await semaiProgram();
    const byte = buatBerkas(PNG, 5000, 7);
    const a = await alur.akun("foto-pemilik", { foto: kirimFoto("image/png", byte) });
    await daftarPeserta(a, pid);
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
    const a = await alur.akun("foto-besar", { foto: fotoJpeg(MAKS_FOTO, 3) });
    await daftarPeserta(a, pid);
    const hasil = await ambilFoto(a, { programId: pid });
    assert.deepEqual(S.periksaKeluaran("ambilFoto", hasil), []);
    assert.ok(Buffer.from(hasil.base64, "base64").equals(buatBerkas(JPEG, MAKS_FOTO, 3)));
  });

  test("admin mengambil foto siapa pun, termasuk staf", async () => {
    const pid = await semaiProgram();
    const admin = await alur.akun("foto-admin", { admin: true });
    const a = await alur.akun("foto-admin-peserta", { foto: fotoJpeg(3000, 1) });
    const t = await alur.akun("foto-admin-tentor", { foto: kirimFoto("image/webp", buatBerkas(WEBP, 3000, 2)) });
    await daftarPeserta(a, pid);
    await daftarStaf(t, pid, "tentor");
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
    const dasar = { programId: pid, data: dataPeserta() };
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
      ["kunci foto lama tak dikenal", { ...dasar, foto: fotoJpeg() }],
      ["kunci bukti lama tak dikenal", { ...dasar, bukti: {} }],
      ["isian larik", { ...dasar, isian: [] }],
      ["isian null", { ...dasar, isian: null }],
      ["berkas teks", { ...dasar, berkas: "x" }],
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
    const kirim = (i) => daftarPeserta(a, pids[i]);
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
    const kirim = (i) => daftarPeserta(semua[i], pid);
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
    const kirim = (i) => daftarStaf(semua[i], pid, "tentor");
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
      ...[0, 1, 2].map((i) => () => daftarPeserta(a, p1, { isian: { asal: { teks: `Jawaban ${i}` } } })),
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
    assert.match((await bacaPendaftar(p1, a.uid)).data.isian.asal.teks, /^Jawaban [012]$/);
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
  /** `susunPendaftaran` seperti yang dipakai pengendali, tanpa berkas. */
  const susunDari = (uid, programId, peran, data) => (keadaan) =>
    susunPendaftaran({ programId, uid, jenis: "bimbel", peran, data, isian: {}, berkas: {}, jalur: () => "" }, keadaan);
  const langsung = ({ uid, programId, peran = "peserta", data = peran === "peserta" ? dataPeserta() : dataStaf() }) =>
    T.daftarBimbel({ db: firestoreAdmin(appAdmin), email: "langsung@contoh.id", uid, programId, peran, susun: susunDari(uid, programId, peran, data) });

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

  test("profil hilang, belum lengkap, tanpa foto, atau jenjang tidak diterima ditolak di dalam transaksi", async () => {
    const pid = await semaiProgram();
    const khusus = await semaiProgram({}, { tentor: { jenjang: ["s2"] } });
    const hilang = await akunTanpaProfil("langsung-profil");
    await harapGalat(langsung({ uid: hilang.uid, programId: pid }), "failed-precondition", "Lengkapi profil terlebih dahulu.", "tanpa dokumen");
    const a = await alur.akun("langsung-foto", { foto: false });
    await harapGalat(langsung({ uid: a.uid, programId: pid }), "failed-precondition", FOTO_AKUN_BELUM, "tanpa foto");
    await unggahFoto(a);
    await harapGalat(langsung({ uid: a.uid, programId: khusus, peran: "tentor" }), "failed-precondition", GALAT_JENJANG, "jenjang");
    await ubahProfil(a.uid, { kodePos: "" });
    await harapGalat(langsung({ uid: a.uid, programId: pid }), "failed-precondition", "Lengkapi profil terlebih dahulu.", "belum lengkap");
    assert.equal(await bacaPendaftar(pid, a.uid), undefined);
    assert.equal(await bacaAnggota(a.uid), undefined);
    assert.equal((await bacaProgram(pid)).jumlahPendaftar, 0);

    await ubahProfil(a.uid, { kodePos: "61161" });
    assert.deepEqual(await langsung({ uid: a.uid, programId: pid }), { status: "menunggu", baru: true, lepas: [] });
    assert.deepEqual(await langsung({ uid: a.uid, programId: pid }), { status: "menunggu", baru: false, lepas: [] });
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
    const a = await alur.akun("langsung-berakhir-peserta");
    await harapGalat(langsung({ uid: a.uid, programId: pid }), "failed-precondition", "Pendaftaran peserta sudah ditutup.", "peserta");
    for (const peran of ["tentor", "fasilitator"]) {
      const s = await alur.akun(`langsung-berakhir-${peran}`);
      await harapGalat(
        langsung({ uid: s.uid, programId: pid, peran }),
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

  test("data peserta yang dihapus sesudah pemeriksaan awal: transaksi menolak pendaftar baru, seminar juga (A-209)", async () => {
    const dataDihapus = waktu(-MENIT);
    const pid = await semaiProgram({ dataDihapus });
    const seminar = await semaiSeminar({ dataDihapus });
    const a = await alur.akun("langsung-arsip");
    await harapGalat(langsung({ uid: a.uid, programId: pid }), "failed-precondition", "Pendaftaran peserta sudah ditutup.");
    const susun = (keadaan) =>
      susunPendaftaran({ programId: seminar, uid: a.uid, jenis: "seminar", peran: "peserta", data: dataSeminar(), isian: {}, berkas: {}, jalur: () => "" }, keadaan);
    await harapGalat(
      T.daftarSeminar({ db: firestoreAdmin(appAdmin), uid: a.uid, email: "langsung@contoh.id", programId: seminar, susun }),
      "failed-precondition",
      "Pendaftaran sudah ditutup.",
    );
    for (const id of [pid, seminar]) assert.equal(await bacaPendaftar(id, a.uid), undefined);
  });

  test("pendaftar lama di program yang berakhir: transaksi menolak kirim ulang tanpa menulis", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("langsung-berakhir-lama");
    await daftarPeserta(a, pid);
    const sebelum = await bacaPendaftar(pid, a.uid);
    await ubahProgram(pid, { berakhir: waktu(-MENIT) });
    await harapGalat(langsung({ uid: a.uid, programId: pid }), "failed-precondition", "Pendaftaran peserta sudah ditutup.");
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
// Jawaban dan berkas pendaftaran (A-165, A-166)
// ---------------------------------------------------------------------------------------------

describe("jawaban dan berkas pendaftaran", () => {
  const MIB = 1024 * 1024;
  const PDF = [0x25, 0x50, 0x44, 0x46, 0x2d, 0x31, 0x2e, 0x37, 0x0a, 0x25, 0xe2, 0xe3];
  const pdf = (n = 2048, isi = 1, nama = "surat.pdf") => ({ nama, ...kirimFoto("application/pdf", buatBerkas(PDF, n, isi)) });
  const gambar = (n = 2048, isi = 2, nama = "layar.png") => ({ nama, ...kirimFoto("image/png", buatBerkas(PNG, n, isi)) });
  const PERTANYAAN = [
    { id: "surat", label: "Surat rekomendasi", jenis: "berkas", wajib: true },
    { id: "layar", label: "Tangkapan layar", jenis: "gambar", wajib: false },
    { id: "asal", label: "Asal informasi", jenis: "pilihan", wajib: false, opsi: [{ id: "ig", label: "Instagram" }, { id: "tm", label: "Teman" }] },
  ];
  const bimbelTanya = (lebih = {}, pertanyaan = PERTANYAAN) =>
    semaiProgram({ ...lebih, pendaftaran: { ...programBimbel().pendaftaran, peserta: { info: "", pertanyaan, jenjang: SEMUA } } });
  const seminarTanya = (lebih = {}) => semaiSeminar({ pendaftaran: pendaftaranTerbuka({ peserta: { info: "", pertanyaan: PERTANYAAN, jenjang: SEMUA } }), ...lebih });
  /** Nama berkas di folder pendaftar, terurut. */
  const berkasFolder = async (pid, uid) => (await bucket.getFiles({ prefix: `foto/${pid}/${uid}/` }))[0].map((f) => f.name).sort();
  const unduh = async (jalur) => (await bucket.file(jalur).download())[0];
  const ambilJawaban = (akun, data) => panggil(akun, "ambilFoto", { aksi: "jawaban", ...data });

  test("bimbel: PDF, gambar, dan pilihan tersimpan; berkas ditulis server di folder pendaftar", async () => {
    const pid = await bimbelTanya();
    const a = await alur.akun("tanya-bimbel");
    await daftarPeserta(a, pid, { isian: { asal: { pilihan: ["ig"] } }, berkas: { surat: pdf(), layar: gambar() } });
    const p = await bacaPendaftar(pid, a.uid);
    assert.deepEqual(S.periksaBentukDokumen("pendaftar", p, a.uid), []);
    const { surat, layar, asal } = p.data.isian;
    assert.deepEqual(asal, { pilihan: ["ig"] });
    assert.match(surat.berkas.path, new RegExp(`^foto/${pid}/${a.uid}/tanya_surat_[0-9a-f]{20}$`));
    assert.deepEqual({ ...surat.berkas, path: undefined }, { path: undefined, nama: "surat.pdf", tipe: "application/pdf", ukuran: 2048 });
    assert.equal(layar.berkas.tipe, "image/png");
    assert.deepEqual(await berkasFolder(pid, a.uid), [jalurFoto(pid, a.uid), layar.berkas.path, surat.berkas.path].sort());
    assert.ok((await unduh(surat.berkas.path)).equals(buatBerkas(PDF, 2048, 1)));
    const [meta] = await bucket.file(surat.berkas.path).getMetadata();
    assert.equal(meta.contentType, "application/pdf");
    assert.equal(meta.metadata.pemilik, a.uid);
  });

  test("wajib kosong, jenis berkas salah, dan ukuran lebih ditolak tanpa meninggalkan berkas", async () => {
    const pid = await bimbelTanya();
    const a = await alur.akun("tanya-salah");
    const pesanPdf = "Berkas harus PDF dengan ukuran paling besar 2 MB.";
    const pesanGambar = "Gambar harus JPG, PNG, atau WebP dengan ukuran paling besar 2 MB.";
    await harapGalat(daftarPeserta(a, pid), "invalid-argument", 'Pertanyaan "Surat rekomendasi" wajib diisi.');
    await harapGalat(daftarPeserta(a, pid, { berkas: { surat: gambar() } }), "invalid-argument", pesanPdf, "gambar untuk PDF");
    await harapGalat(daftarPeserta(a, pid, { berkas: { surat: pdf(), layar: pdf() } }), "invalid-argument", pesanGambar, "PDF untuk gambar");
    await harapGalat(daftarPeserta(a, pid, { berkas: { surat: { nama: "x.pdf", ...kirimFoto("application/pdf", buatBerkas(PNG)) } } }), "invalid-argument", pesanPdf, "tanda tangan");
    await harapGalat(daftarPeserta(a, pid, { berkas: { surat: pdf(2 * MIB + 1) } }), "invalid-argument", pesanPdf, "lebih 2 MiB");
    await harapGalat(daftarPeserta(a, pid, { berkas: { surat: pdf(), asal: gambar() } }), "invalid-argument", "Bentuk jawaban tidak sesuai jenis pertanyaannya.");
    await harapGalat(daftarPeserta(a, pid, { berkas: { surat: pdf() }, isian: { asal: { pilihan: ["zz"] } } }), "invalid-argument", "Pilihan jawaban tidak dikenal.");
    await tidakAdaJejak(pid, a.uid);
    assert.deepEqual(await berkasFolder(pid, a.uid), []);
  });

  test("empat berkas 2 MiB (8 MiB) sekali kirim diterima; lima ditolak karena total", async () => {
    const pertanyaan = ["a", "b", "c", "d", "e"].map((id) => ({ id, label: `Berkas ${id}`, jenis: "berkas", wajib: false }));
    const pid = await bimbelTanya({}, pertanyaan);
    const a = await alur.akun("tanya-besar");
    const berkas = (ids) => Object.fromEntries(ids.map((id) => [id, pdf(2 * MIB, 3, `${id}.pdf`)]));
    await harapGalat(daftarPeserta(a, pid, { berkas: berkas(["a", "b", "c", "d", "e"]) }), "invalid-argument", "Total berkas paling besar 8 MB sekali kirim.");
    assert.deepEqual(await berkasFolder(pid, a.uid), []);
    assert.deepEqual(await daftarPeserta(a, pid, { berkas: berkas(["a", "b", "c", "d"]) }), { status: "menunggu" });
    assert.equal((await berkasFolder(pid, a.uid)).length, 5, "empat berkas jawaban dan salinan foto");
  });

  test("kirim ulang tanpa berkas mempertahankannya; berkas pengganti menghapus yang lama setelah tersimpan", async () => {
    const pid = await bimbelTanya();
    const a = await alur.akun("tanya-ulang");
    await daftarPeserta(a, pid, { berkas: { surat: pdf(2048, 1), layar: gambar() } });
    const awal = (await bacaPendaftar(pid, a.uid)).data.isian;

    await daftarPeserta(a, pid, { isian: { asal: { pilihan: ["tm"] } } });
    let isian = (await bacaPendaftar(pid, a.uid)).data.isian;
    assert.deepEqual([isian.surat, isian.layar, isian.asal], [awal.surat, awal.layar, { pilihan: ["tm"] }]);

    await daftarPeserta(a, pid, { berkas: { surat: pdf(3000, 7) } });
    isian = (await bacaPendaftar(pid, a.uid)).data.isian;
    assert.notEqual(isian.surat.berkas.path, awal.surat.berkas.path);
    assert.deepEqual(isian.layar, awal.layar);
    assert.equal("asal" in isian, false, "teks dan pilihan diganti seluruhnya");
    assert.deepEqual(await berkasFolder(pid, a.uid), [jalurFoto(pid, a.uid), isian.layar.berkas.path, isian.surat.berkas.path].sort());
    assert.ok((await unduh(isian.surat.berkas.path)).equals(buatBerkas(PDF, 3000, 7)));
  });

  test("kirim ulang yang gagal tidak merusak berkas tersimpan", async () => {
    const pid = await bimbelTanya();
    const a = await alur.akun("tanya-gagal");
    await daftarPeserta(a, pid, { berkas: { surat: pdf(2048, 1) } });
    const dok = await bacaPendaftar(pid, a.uid);
    const folder = await berkasFolder(pid, a.uid);

    await harapGalat(daftarPeserta(a, pid, { berkas: { surat: pdf(3000, 7), layar: pdf() } }), "invalid-argument", undefined, "berkas kedua salah jenis");
    await harapGalat(daftarPeserta(a, pid, { berkas: { surat: pdf(3000, 7) }, isian: { asal: { pilihan: ["zz"] } } }), "invalid-argument", undefined, "pilihan salah");
    await harapGalat(daftarStaf(a, pid, "tentor"), "failed-precondition", "Kamu sudah mendaftar sebagai peserta di program ini.");
    await ubahProgram(pid, { tutup: waktu(-MENIT) });
    await harapGalat(daftarPeserta(a, pid, { berkas: { surat: pdf(3000, 7) } }), "failed-precondition", "Pendaftaran peserta sudah ditutup.");

    assert.deepEqual(await bacaPendaftar(pid, a.uid), dok);
    assert.deepEqual(await berkasFolder(pid, a.uid), folder);
    assert.ok((await unduh(dok.data.isian.surat.berkas.path)).equals(buatBerkas(PDF, 2048, 1)));
  });

  test("hapusBerkas: kiriman yang ditolak tidak menghapus apa pun; yang berhasil menghapus berkas dari Storage", async () => {
    const pid = await bimbelTanya();
    const a = await alur.akun("tanya-hapus-berkas");
    await daftarPeserta(a, pid, { berkas: { surat: pdf(2048, 1), layar: gambar() } });
    const dok = await bacaPendaftar(pid, a.uid);
    const { surat, layar } = dok.data.isian;
    const folder = await berkasFolder(pid, a.uid);

    const tolak = (lebih, pesan, nama) => harapGalat(daftarPeserta(a, pid, lebih), "invalid-argument", pesan, nama);
    await tolak({ hapusBerkas: ["surat"] }, 'Pertanyaan "Surat rekomendasi" wajib diisi.', "wajib jadi kosong");
    await tolak({ hapusBerkas: ["layar", "asal"] }, "Bentuk jawaban tidak sesuai jenis pertanyaannya.", "bukan unggahan");
    await tolak({ hapusBerkas: ["layar", "asing"] }, "Jawaban memuat pertanyaan yang tidak ada di formulir ini.", "tak dikenal");
    await tolak({ hapusBerkas: ["layar", "layar"] }, undefined, "ganda");
    await tolak({ hapusBerkas: ["layar"], isian: { asal: { pilihan: ["zz"] } } }, "Pilihan jawaban tidak dikenal.", "jawaban lain salah");
    await ubahProgram(pid, { tutup: waktu(-MENIT) });
    await harapGalat(daftarPeserta(a, pid, { hapusBerkas: ["layar"] }), "failed-precondition", "Pendaftaran peserta sudah ditutup.");
    assert.deepEqual(await bacaPendaftar(pid, a.uid), dok);
    assert.deepEqual(await berkasFolder(pid, a.uid), folder);

    await ubahProgram(pid, { tutup: waktu(HARI) });
    assert.deepEqual(await daftarPeserta(a, pid, { hapusBerkas: ["layar"] }), { status: "menunggu" });
    const isian = (await bacaPendaftar(pid, a.uid)).data.isian;
    assert.deepEqual(isian, { surat });
    assert.deepEqual(await berkasFolder(pid, a.uid), [jalurFoto(pid, a.uid), surat.berkas.path].sort());
    assert.equal((await bucket.file(layar.berkas.path).exists())[0], false);
    await harapGalat(ambilJawaban(a, { programId: pid, qid: "layar" }), "not-found", "Berkas tidak ditemukan.");
  });

  test("hapusBerkas: jawaban terakhir yang dihapus tidak menyisakan kunci isian; berlaku juga di seminar", async () => {
    const opsional = [{ id: "layar", label: "Tangkapan layar", jenis: "gambar", wajib: false }];
    const pid = await bimbelTanya({}, opsional);
    const a = await alur.akun("tanya-hapus-terakhir");
    await daftarPeserta(a, pid, { berkas: { layar: gambar() } });
    await daftarPeserta(a, pid, { hapusBerkas: ["layar"] });
    const p = await bacaPendaftar(pid, a.uid);
    assert.equal("isian" in p.data, false);
    assert.deepEqual(S.periksaBentukDokumen("pendaftar", p, a.uid), []);
    assert.deepEqual(await berkasFolder(pid, a.uid), [jalurFoto(pid, a.uid)]);

    const seminar = await seminarTanya();
    await daftarSeminar(a, seminar, { berkas: { surat: pdf(), layar: gambar() } });
    await daftarSeminar(a, seminar, { hapusBerkas: ["layar"] });
    const s = await bacaPendaftar(seminar, a.uid);
    assert.deepEqual(Object.keys(s.data.isian), ["surat"]);
    assert.deepEqual(await berkasFolder(seminar, a.uid), [s.data.isian.surat.berkas.path]);
  });

  test("transaksi gagal (kuota penuh, kunci program lain): berkas yang sudah ditulis dibersihkan", async () => {
    const penuh = await bimbelTanya({ kuota: 1, jumlahPendaftar: 1 });
    const lain = await semaiProgram({ judul: "Bimbel Pengunci Berkas" });
    const bebas = await bimbelTanya();
    const a = await alur.akun("tanya-kuota");
    await harapGalat(daftarPeserta(a, penuh, { berkas: { surat: pdf() } }), "resource-exhausted", "Kuota pendaftaran sudah penuh.");
    await daftarPeserta(a, lain);
    await harapGalat(daftarPeserta(a, bebas, { berkas: { surat: pdf() } }), "failed-precondition", "Kamu masih terdaftar di program lain: Bimbel Pengunci Berkas.");
    for (const pid of [penuh, bebas]) assert.deepEqual(await berkasFolder(pid, a.uid), [], pid);
  });

  test("seminar: berkas tersimpan tanpa foto; daftar di tempat tetap wajib menjawab", async () => {
    const pid = await seminarTanya();
    const a = await alur.akun("tanya-seminar");
    await harapGalat(daftarSeminar(a, pid), "invalid-argument", 'Pertanyaan "Surat rekomendasi" wajib diisi.');
    await daftarSeminar(a, pid, { berkas: { surat: pdf() } });
    const p = await bacaPendaftar(pid, a.uid);
    assert.deepEqual(S.periksaBentukDokumen("pendaftar", p, a.uid), []);
    assert.equal("fotoPath" in p, false);
    assert.deepEqual(await berkasFolder(pid, a.uid), [p.data.isian.surat.berkas.path]);

    const diTempat = await seminarTanya({ buka: waktu(-3 * HARI), tutup: waktu(-HARI), absenDibuka: true, absenSampai: waktu(2 * JAM), bukaKe: 1 });
    const b = await alur.akun("tanya-di-tempat");
    await harapGalat(daftarSeminar(b, diTempat), "invalid-argument", 'Pertanyaan "Surat rekomendasi" wajib diisi.');
    assert.deepEqual(await daftarSeminar(b, diTempat, { berkas: { surat: pdf() } }), { status: "diterima" });
  });

  test("batal: bimbel dan seminar menghapus semua berkas pendaftar", async () => {
    const bimbel = await bimbelTanya();
    const seminar = await seminarTanya();
    const a = await alur.akun("tanya-batal");
    await daftarPeserta(a, bimbel, { berkas: { surat: pdf(), layar: gambar() } });
    await daftarSeminar(a, seminar, { berkas: { surat: pdf() } });
    assert.deepEqual(await batal(a, bimbel), { dibatalkan: true });
    assert.deepEqual(await berkasFolder(bimbel, a.uid), []);
    assert.deepEqual(await batal(a, seminar), { dibatalkan: true });
    assert.deepEqual(await berkasFolder(seminar, a.uid), []);
    assert.equal(await bacaPendaftar(seminar, a.uid), undefined);
  });

  test("keluar, hapus akun, hapus data pendaftar, dan hapus program tidak menyisakan berkas jawaban; gambar pertanyaan tetap", async () => {
    const admin = await alur.akun("tanya-hapus-admin", { admin: true });
    const pid = await bimbelTanya({ uji: true });
    const judul = "Bimbel Hapus Berkas";
    const lain = await bimbelTanya({ uji: true, judul });
    const [keluar, hapus, tinggal, ikutProgram] = await Promise.all(["keluar", "akun", "tinggal", "program"].map((n) => alur.akun(`tanya-hapus-${n}`)));
    const kirim = { berkas: { surat: pdf(), layar: gambar() } };
    for (const x of [keluar, hapus, tinggal]) await daftarPeserta(x, pid, kirim);
    await daftarPeserta(ikutProgram, lain, kirim);
    for (const x of [keluar, hapus, tinggal]) assert.equal((await berkasFolder(pid, x.uid)).length, 3, `prasyarat ${x.nama}`);

    await panggil(keluar, "keluarProgram", { programId: pid });
    assert.deepEqual(await berkasFolder(pid, keluar.uid), []);
    await panggil(hapus, "hapusAkunSaya", {});
    assert.deepEqual(await berkasFolder(pid, hapus.uid), []);
    await ubahProgram(pid, { berakhir: waktu(-MENIT) });
    await panggil(admin, "hapusPendaftarProgram", { programId: pid });
    assert.deepEqual(await berkasFolder(pid, tinggal.uid), []);

    const ilustrasi = bucket.file(`pertanyaan/${lain}/ilustrasi.png`);
    await ilustrasi.save(buatBerkas(PNG), { contentType: "image/png", resumable: false });
    await panggil(admin, "hapusProgram", { programId: lain, konfirmasi: judul });
    assert.deepEqual(await berkasFolder(lain, ikutProgram.uid), []);
    assert.equal((await ilustrasi.exists())[0], true, "program salinan masih merujuk gambar ini");
  });

  test("ambilFoto jawaban: pemilik dan admin membaca (juga 2 MiB); orang lain ditolak; yang tidak ada tidak ditemukan", async () => {
    const pid = await bimbelTanya();
    const a = await alur.akun("tanya-ambil");
    const lain = await alur.akun("tanya-ambil-lain");
    const admin = await alur.akun("tanya-ambil-admin", { admin: true });
    await daftarPeserta(a, pid, { berkas: { surat: pdf(2 * MIB, 5, "Rekomendasi guru.pdf") } });

    const milik = await ambilJawaban(a, { programId: pid, qid: "surat" });
    assert.deepEqual(S.periksaKeluaran("ambilFoto", milik, "jawaban"), []);
    assert.deepEqual([milik.tipe, milik.nama], ["application/pdf", "Rekomendasi guru.pdf"]);
    assert.ok(Buffer.from(milik.base64, "base64").equals(buatBerkas(PDF, 2 * MIB, 5)));
    assert.deepEqual(await ambilJawaban(admin, { programId: pid, uid: a.uid, qid: "surat" }), milik);

    await harapGalat(ambilJawaban(lain, { programId: pid, uid: a.uid, qid: "surat" }), "permission-denied");
    await harapGalat(ambilJawaban(a, { programId: pid, qid: "layar" }), "not-found", "Berkas tidak ditemukan.", "tidak dijawab");
    await harapGalat(ambilJawaban(lain, { programId: pid, qid: "surat" }), "not-found", "Berkas tidak ditemukan.", "bukan pendaftar");
    await harapGalat(ambilJawaban(a, { programId: pid, qid: "a/b" }), "invalid-argument", undefined, "qid berbahaya");
    // Jalur di dokumen yang menunjuk ke luar folder pertanyaan itu tidak dilayani.
    await alur.seed((db) => updateDoc(doc(db, `program/${pid}/pendaftar/${a.uid}`), { "data.isian.surat.berkas.path": jalurFoto(pid, a.uid) }));
    await harapGalat(ambilJawaban(a, { programId: pid, qid: "surat" }), "not-found", "Berkas tidak ditemukan.", "jalur dialihkan");
  });
});

// ---------------------------------------------------------------------------------------------
// Foto formal akun (A-141 sampai A-143)
// ---------------------------------------------------------------------------------------------

describe("foto profil akun: ambilFoto akun dan akunSimpan (A-141, A-143, A-162)", () => {
  const fotoAkun = (akun, data) => panggil(akun, "ambilFoto", data);

  test("akun tanpa foto: lihat, simpan, lalu lihat lagi; server menandai adaFoto", async () => {
    const a = await alur.akun("akun-foto-baru", { foto: false });
    assert.deepEqual(await fotoAkun(a, { aksi: "akun" }), { ada: false });
    await harapGalat(fotoAkun(a, { aksi: "akunAdopsi" }), "invalid-argument", "Aksi tidak dikenal.", "aksi lama dihapus");

    const byte = buatBerkas(PNG, 3000, 4);
    assert.deepEqual(await fotoAkun(a, { aksi: "akunSimpan", foto: kirimFoto("image/png", byte) }), { disinkron: 0 });
    assert.deepEqual(await fotoAkun(a, { aksi: "akun" }), { ada: true, tipe: "image/png", base64: byte.toString("base64") });
    const [meta] = await bucket.file(jalurFotoAkun(a.uid)).getMetadata();
    assert.equal(meta.contentType, "image/png");
    assert.equal(meta.metadata?.pemilik, a.uid);
    assert.equal((await alur.baca(`pengguna/${a.uid}`)).adaFoto, true);
  });

  test("hanya pemilik: uid dan programId tidak diterima; akun tanpa profil ditolak tanpa menulis berkas", async () => {
    const a = await alur.akun("akun-foto-pemilik", { foto: false });
    const admin = await alur.akun("akun-foto-admin", { admin: true, foto: false });
    await simpanFotoAkunSeed(a.uid);
    await harapGalat(fotoAkun(admin, { aksi: "akun", uid: a.uid }), "invalid-argument", undefined, "admin tidak membaca foto akun");
    await harapGalat(fotoAkun(admin, { aksi: "akunSimpan", uid: a.uid, foto: fotoJpeg() }), "invalid-argument", undefined, "admin tidak mengganti foto akun");
    await harapGalat(fotoAkun(a, { aksi: "akun", programId: "p1" }), "invalid-argument");
    await harapGalat(fotoAkun(a, { aksi: "hapus" }), "invalid-argument", "Aksi tidak dikenal.");
    assert.deepEqual(await fotoAkun(admin, { aksi: "akun" }), { ada: false }, "admin hanya melihat foto akunnya sendiri");

    const t = await akunTanpaProfil("akun-foto");
    await harapGalat(fotoAkun(t, { aksi: "akunSimpan", foto: fotoJpeg() }), "failed-precondition", "Lengkapi profil terlebih dahulu.");
    assert.equal(await adaFotoAkun(t.uid), false);
    assert.equal(await alur.baca(`pengguna/${t.uid}`), undefined);
  });

  test("laporGagal (A-187): diterima juga sebelum profil ada, tanpa membuat dokumen atau foto; uid kiriman ditolak", async () => {
    const laporan = { aksi: "laporGagal", tahap: "kirim", kode: "unavailable", ukuran: 4096, percobaan: 3, lamaMs: 9000, tundaMs: 10 };
    const t = await akunTanpaProfil("akun-foto-lapor");
    assert.deepEqual(await fotoAkun(t, laporan), { dicatat: true });
    await harapGalat(fotoAkun(t, { ...laporan, uid: "orang-lain" }), "invalid-argument");
    assert.equal(await adaFotoAkun(t.uid), false);
    assert.equal(await alur.baca(`pengguna/${t.uid}`), undefined);
  });

  test("daftarProgram menyalin foto profil, juga untuk staf; foto akun tidak berubah", async () => {
    const pid = await semaiProgram();
    const a = await alur.akun("akun-foto-daftar");
    const t = await alur.akun("akun-foto-tentor");
    const byte = buatBerkas(WEBP, 2500, 8);
    for (const akun of [a, t]) await fotoAkun(akun, { aksi: "akunSimpan", foto: kirimFoto("image/webp", byte) });
    assert.deepEqual(await daftarPeserta(a, pid), { status: "menunggu" });
    assert.deepEqual(await daftarStaf(t, pid, "tentor"), { status: "menunggu" });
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
    await fotoAkun(a, { aksi: "akunSimpan", foto: kirimFoto("image/jpeg", lama) });
    await daftarPeserta(a, aktif);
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

});

describe("Foto Profil terbaru untuk admin: ambilFoto akunAdmin (A-181)", () => {
  const foto = (akun, data) => panggil(akun, "ambilFoto", data);

  test("admin membaca foto beberapa akun sekaligus; urutan tetap; akun tanpa foto kosong", async () => {
    const admin = await alur.akun("akun-fotoadmin-admin", { admin: true, foto: false });
    const a = await alur.akun("akun-fotoadmin-a", { foto: false });
    const b = await alur.akun("akun-fotoadmin-b", { foto: false });
    const byteA = buatBerkas(JPEG, 3000, 7);
    const byteB = buatBerkas(PNG, 2000, 8);
    await simpanFotoAkunSeed(a.uid, byteA);
    await simpanFotoAkunSeed(b.uid, byteB, "image/png");
    const hasil = await foto(admin, { aksi: "akunAdmin", uids: [b.uid, "tanpa-akun", a.uid] });
    assert.deepEqual(hasil, {
      foto: [
        { uid: b.uid, status: "ada", tipe: "image/png", base64: byteB.toString("base64") },
        { uid: "tanpa-akun", status: "kosong" },
        { uid: a.uid, status: "ada", tipe: "image/jpeg", base64: byteA.toString("base64") },
      ],
    });
    assert.deepEqual(S.periksaKeluaran("ambilFoto", hasil, "akunAdmin"), []);
  });

  test("bukan admin ditolak, juga untuk fotonya sendiri", async () => {
    const a = await alur.akun("akun-fotoadmin-siswa", { foto: false });
    await simpanFotoAkunSeed(a.uid);
    await harapGalat(foto(a, { aksi: "akunAdmin", uids: [a.uid] }), "permission-denied");
  });
});
