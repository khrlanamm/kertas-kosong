// Tes alur kabar dan formulir di emulator (kontrak bagian 4.17-4.19, 8.13, 8.10, 8.11; amandemen A-130 sampai A-134):
// callable `kelolaKabar` (admin: simpan, terbit, tarik, hapus, hasil, ambilBerkasJawaban; anggota: jawab, ambilBerkas),
// pembacaan lewat rules oleh klien, berkas jawaban di Storage, dan kaskade (keluarProgram, kelolaPendaftar.hapus,
// hapusAkunSaya, batalDaftarProgram, hapusPendaftarProgram seminar, retensi, hapusProgram). Data awal disemai langsung
// (rules mati); operasi lewat callable asli. Jalankan lewat `npm run test:emulator`.
import assert from "node:assert/strict";
import { after, before, describe, test } from "node:test";
import { deleteApp as tutupAplikasiAdmin, initializeApp as mulaiAplikasiAdmin } from "firebase-admin/app";
import { getFirestore as firestoreAdmin } from "firebase-admin/firestore";
import { getStorage as storageAdmin } from "firebase-admin/storage";
import { collection, doc, getDoc, getDocs, limit, orderBy, query, serverTimestamp, setDoc, Timestamp, where } from "firebase/firestore";
import { buatKlien, tutupKlien } from "./bantu.mjs";
import { fixtureSah, galatDari as galatMentah, PROYEK, siapkanAlur } from "./bantu-alur-bimbel.mjs";

const S = await import("../lib/bimbel/skema.js");
const M = await import("../lib/bimbel/kabar/murni.js");
const J = await import("../lib/bimbel/kabar/jadwal.js");
const R = await import("../lib/bimbel/retensi/jalankan.js");

const HARI = 86_400_000;
const BUCKET = `${PROYEK}.appspot.com`;
const MULAI = Date.now() - HARI;
const SAMPAI = Date.now() + 7 * HARI;
const MSG_ADMIN = "Hanya admin yang boleh melakukan ini.";
const MSG_VERIFIKASI = "Verifikasi email kamu terlebih dahulu.";

/** `{code, message}` galat sebuah janji (atau null), tanpa akhiran " [status]" dari klien Functions. */
const galatDari = async (janji) => {
  const g = await galatMentah(janji);
  return g === null ? null : { ...g, message: g.message.replace(/ \[\d{3}\]$/, "") };
};
const galat = async (janji, code, message) => {
  const g = await galatDari(janji);
  assert.ok(g, `seharusnya gagal dengan ${code}`);
  assert.equal(g.code, code, `${g.code}: ${g.message}`);
  if (message !== undefined) assert.equal(g.message, message);
};

let alur, admin, appAdmin, dbA, bucket;
const klienLain = [];
let urutId = 0;
const idBaru = (awalan) => `${awalan}-${++urutId}`;

const T = (ms) => Timestamp.fromMillis(ms);
const tulis = (jalur, data) => alur.seed((db) => setDoc(doc(db, jalur), data));
const baca = (jalur) => alur.baca(jalur);
const koleksi = (jalur) => alur.bacaKoleksi(jalur);
const ms = (v) => (v !== null && typeof v === "object" && typeof v.toMillis === "function" ? v.toMillis() : v);

const PROGRAM = fixtureSah("program", "bimbel lengkap 7 mapel 2 kelas 3 fase").data;
const SEMINAR = fixtureSah("program", "seminar lama dengan kuota besar").data;
const PENDAFTAR = fixtureSah("pendaftar", "peserta dewasa gap year, diterima berkelas").data;
const PENDAFTAR_SEMINAR = fixtureSah("pendaftar", "seminar tanpa foto dan tanpa peran").data;

/** Program bimbel `uji` (dilewati retensi; boleh dihapus `hapusProgram`) kecuali diubah. */
const semaiProgram = (pid, ubah = {}) => tulis(`program/${pid}`, { ...PROGRAM, status: "terbit", uji: true, ...ubah });
const semaiSeminar = (pid, ubah = {}) => tulis(`program/${pid}`, { ...SEMINAR, status: "terbit", ...ubah });

function semaiPendaftar(pid, uid, { peran = "peserta", status = "diterima", kelas = "A", nama = "Siti Aminah", seminar = false } = {}) {
  if (seminar) {
    return tulis(`program/${pid}/pendaftar/${uid}`, { ...PENDAFTAR_SEMINAR, uid, email: `${uid}@contoh.id`, programId: pid, status, data: { ...PENDAFTAR_SEMINAR.data, nama } });
  }
  return tulis(`program/${pid}/pendaftar/${uid}`, {
    ...PENDAFTAR,
    uid,
    email: `${uid}@contoh.id`,
    programId: pid,
    peran,
    status,
    kelas: peran === "peserta" ? kelas : null,
    fotoPath: `foto/${pid}/${uid}/formal`,
    data: { ...PENDAFTAR.data, nama },
  });
}

const FORMULIR = () => ({
  pertanyaan: [
    { id: "status", label: "Status SNBP", jenis: "pilihan", wajib: true, opsi: [{ id: "ya", label: "Lolos" }, { id: "tidak", label: "Tidak lolos" }] },
    { id: "kampus", label: "Kampus", jenis: "teks", wajib: true, maks: 50, tampilJika: { id: "status", nilai: "ya" } },
    { id: "bukti", label: "Bukti", jenis: "berkas", wajib: false, tampilJika: { id: "status", nilai: "ya" } },
    { id: "saran", label: "Saran", jenis: "teks", wajib: false },
    { id: "minat", label: "Minat", jenis: "pilihan", wajib: false, banyak: true, opsi: [{ id: "to", label: "Tryout" }, { id: "kj", label: "Konsultasi" }] },
  ],
  syaratSertifikat: true,
});

const masukanSimpan = (programId, id, ubah = {}) => ({
  aksi: "simpan",
  programId,
  id,
  judul: "Formulir SNBP",
  isi: "Isi formulir ini.",
  jenis: "formulir",
  popup: true,
  mulaiMs: MULAI,
  sampaiMs: SAMPAI,
  sasaran: { peran: ["peserta"], kelas: ["A"] },
  formulir: FORMULIR(),
  ...ubah,
});
const masukanInfo = (programId, id, ubah = {}) =>
  masukanSimpan(programId, id, { judul: "Pengumuman", jenis: "info", formulir: null, sasaran: { peran: [], kelas: [] }, sampaiMs: null, ...ubah });

/** Simpan lalu terbitkan lewat admin. */
async function kabarTerbit(masukan) {
  await admin.panggil("kelolaKabar", masukan);
  await admin.panggil("kelolaKabar", { aksi: "terbit", programId: masukan.programId, id: masukan.id });
}

const PDF = Buffer.from("%PDF-1.4\n1 0 obj<<>>endobj\ntrailer<<>>\n%%EOF\n", "latin1");
const PNG = Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), Buffer.from("contoh-isi-png")]);
const berkasMasuk = (buf, tipe, nama) => ({ tipe, base64: buf.toString("base64"), nama });
/** Nama tetap berkas jawaban sebelum A-138 (`{kabarId}_{qid}`); berkas baru memakai `{kabarId}_{qid}_{acak}`. */
const jalurBerkas = (pid, uid, kabarId, qid) => `jawaban/${pid}/${uid}/${kabarId}_${qid}`;
/** `isian[qid].berkas.path` jawaban tersimpan. */
const jalurTersimpan = async (pid, uid, kabarId, qid) => (await baca(`program/${pid}/jawaban/${kabarId}_${uid}`))?.isian?.[qid]?.berkas?.path;
/** Jalur berkas baru: nama unik untuk program, uid, kabar, dan pertanyaan itu, bukan nama tetap lama. */
const harapJalurUnik = (path, pid, uid, kabarId, qid) =>
  assert.ok(M.jalurBerkasSah(path, pid, uid, kabarId, qid) && path !== jalurBerkas(pid, uid, kabarId, qid), `bukan nama unik: ${path}`);
const adaBerkas = async (path) => (await bucket.file(path).exists())[0];
const unggah = (path, uid, buf = PDF) => bucket.file(path).save(buf, { contentType: "application/pdf", resumable: false, metadata: { metadata: { pemilik: uid } } });
const berkasDiAwalan = async (awalan) => (await bucket.getFiles({ prefix: awalan }))[0].map((b) => b.name).sort();

const jawabLengkap = (pid, id, ubah = {}) => ({
  aksi: "jawab",
  programId: pid,
  id,
  isian: { status: { pilihan: ["ya"] }, kampus: { teks: "  Universitas Contoh  " }, minat: { pilihan: ["kj", "to"] } },
  berkas: { bukti: berkasMasuk(PDF, "application/pdf", "bukti.pdf") },
  ...ubah,
});

/** Kueri klien `kabarProgram` / `kabarUmum` (rules aktif). */
const kueriKabar = (db, jalur) => getDocs(query(collection(db, jalur), where("status", "==", "terbit"), orderBy("mulai", "desc"), limit(100)));

before(async () => {
  alur = await siapkanAlur();
  admin = await alur.akun("kabar-admin", { admin: true });
  if (!process.env.STORAGE_EMULATOR_HOST && process.env.FIREBASE_STORAGE_EMULATOR_HOST) {
    process.env.STORAGE_EMULATOR_HOST = `http://${process.env.FIREBASE_STORAGE_EMULATOR_HOST}`;
  }
  appAdmin = mulaiAplikasiAdmin({ projectId: PROYEK, storageBucket: BUCKET }, "uji-kabar");
  dbA = firestoreAdmin(appAdmin);
  bucket = storageAdmin(appAdmin).bucket();
});

after(async () => {
  await tutupKlien(klienLain);
  if (appAdmin) await tutupAplikasiAdmin(appAdmin);
  await alur?.bersihkan();
});

// ---------------------------------------------------------------------------------------------
// Gerbang: masuk, verifikasi, admin
// ---------------------------------------------------------------------------------------------

describe("kelolaKabar: gerbang", () => {
  let pid, peserta;
  before(async () => {
    pid = idBaru("kb-gerbang");
    await semaiProgram(pid);
    peserta = await alur.akun("kb-gerbang-peserta");
    await semaiPendaftar(pid, peserta.uid);
    await kabarTerbit(masukanSimpan(pid, "ada"));
  });

  test("tamu ditolak unauthenticated; akun sandi belum verifikasi ditolak", async () => {
    const tamu = buatKlien(PROYEK, "kb-tamu", klienLain);
    await galat(tamu.panggil("kelolaKabar", { aksi: "jawab", programId: pid, id: "ada", isian: {} }), "unauthenticated");
    const belum = await alur.akun("kb-belum", { terverifikasi: false });
    await galat(belum.panggil("kelolaKabar", { aksi: "terbit", programId: pid, id: "ada" }), "failed-precondition", MSG_VERIFIKASI);
  });

  const AKSI_ADMIN = (p) => [
    masukanSimpan(p, "baru-peserta"),
    { aksi: "terbit", programId: p, id: "ada" },
    { aksi: "tarik", programId: p, id: "ada" },
    { aksi: "hapus", programId: p, id: "ada" },
    { aksi: "hasil", programId: p, id: "ada" },
    { aksi: "ambilBerkasJawaban", programId: p, id: "ada", uid: "uid-siapa", qid: "bukti" },
    { aksi: "penerimaanSimpan", programId: p, peran: "peserta", judul: "Selamat", isi: "", pertanyaan: [], labelKonfirmasi: "Oke" },
  ];

  test("non-admin (peserta diterima) ditolak di SETIAP aksi admin, sebelum pemeriksaan masukan, tanpa menulis apa pun", async () => {
    const daftar = AKSI_ADMIN(pid);
    assert.deepEqual(daftar.map((x) => x.aksi).sort(), ["ambilBerkasJawaban", "hapus", "hasil", "penerimaanSimpan", "simpan", "tarik", "terbit"]);
    for (const m of daftar) await galat(peserta.panggil("kelolaKabar", m), "permission-denied", MSG_ADMIN);
    // Masukan rusak tetap ditolak sebagai bukan admin (admin diperiksa lebih dulu).
    await galat(peserta.panggil("kelolaKabar", { aksi: "simpan", programId: pid, id: "a_b" }), "permission-denied", MSG_ADMIN);
    // Kabar umum juga.
    await galat(peserta.panggil("kelolaKabar", masukanInfo(null, "umum-peserta")), "permission-denied", MSG_ADMIN);
    assert.equal(await baca(`program/${pid}/kabar/baru-peserta`), undefined);
    assert.equal(await baca("kabar/umum-peserta"), undefined);
    assert.equal((await baca(`program/${pid}/kabar/ada`)).status, "terbit", "tarik oleh non-admin tidak berlaku");
  });

  test("staf dan akun bukan anggota juga ditolak di aksi admin", async () => {
    const biasa = await alur.akun("kb-gerbang-biasa");
    const tentor = await alur.akun("kb-gerbang-tentor");
    await semaiPendaftar(pid, tentor.uid, { peran: "tentor" });
    for (const k of [biasa, tentor]) for (const m of AKSI_ADMIN(pid)) await galat(k.panggil("kelolaKabar", m), "permission-denied", MSG_ADMIN);
  });

  test("aksi tidak dikenal dan masukan rusak ditolak invalid-argument", async () => {
    await galat(admin.panggil("kelolaKabar", { aksi: "hapusSemua", programId: pid }), "invalid-argument");
    await galat(admin.panggil("kelolaKabar", { aksi: "terbit", programId: pid, id: "a_b" }), "invalid-argument", "masukan.id: bentuk tidak sah");
    await galat(peserta.panggil("kelolaKabar", { aksi: "jawab", programId: pid, id: "ada", isian: { Status: { teks: "x" } } }), "invalid-argument");
  });
});

// ---------------------------------------------------------------------------------------------
// Admin: siklus kabar program dan kabar umum
// ---------------------------------------------------------------------------------------------

describe("admin: simpan, terbit, tarik, hapus", () => {
  let pid, peserta, biasa;
  before(async () => {
    pid = idBaru("kb-siklus");
    await semaiProgram(pid);
    peserta = await alur.akun("kb-siklus-peserta");
    biasa = await alur.akun("kb-siklus-biasa");
    await semaiPendaftar(pid, peserta.uid);
  });

  test("simpan membuat draf dengan bentuk lengkap; simpan ulang mengubah isi tanpa mengubah status", async () => {
    const m = masukanSimpan(pid, "snbp", { judul: "  Formulir SNBP  ", isi: "Baris 1\r\nBaris 2  ", sasaran: { peran: ["tentor", "peserta"], kelas: ["B", "A"] } });
    assert.deepEqual(await admin.panggil("kelolaKabar", m), { dibuat: true });
    const d = await baca(`program/${pid}/kabar/snbp`);
    assert.equal(d.status, "draf");
    assert.equal(d.judul, "Formulir SNBP");
    assert.equal(d.isi, "Baris 1\nBaris 2");
    assert.deepEqual(d.sasaran, { peran: ["peserta", "tentor"], kelas: ["A", "B"] });
    assert.equal(ms(d.mulai), MULAI);
    assert.equal(ms(d.sampai), SAMPAI);
    assert.equal(d.terbitPada, null);
    assert.equal(d.jumlahJawaban, 0);
    assert.equal(d.sumber, "admin");
    assert.equal(d.rujukan, null);
    assert.deepEqual(d.formulir.pertanyaan[3], { id: "saran", label: "Saran", keterangan: "", jenis: "teks", wajib: false, banyak: false, opsi: [], maks: 300, tampilJika: null });
    assert.deepEqual(S.periksaBentukDokumen("kabar", d, "snbp"), [], "dokumen tersimpan lolos skema");

    assert.deepEqual(await admin.panggil("kelolaKabar", masukanSimpan(pid, "snbp", { judul: "Formulir SNBP 2027" })), { dibuat: false });
    const d2 = await baca(`program/${pid}/kabar/snbp`);
    assert.equal(d2.status, "draf");
    assert.equal(d2.judul, "Formulir SNBP 2027");
    assert.ok(ms(d2.diperbarui) >= ms(d.diperbarui));
  });

  test("draf tidak terbaca anggota; terbit membuatnya terbaca lewat rules dan kueri kabarProgram", async () => {
    await assert.rejects(getDoc(doc(peserta.db, `program/${pid}/kabar/snbp`)));
    assert.deepEqual(await admin.panggil("kelolaKabar", { aksi: "terbit", programId: pid, id: "snbp" }), { status: "terbit" });
    const d = await baca(`program/${pid}/kabar/snbp`);
    assert.equal(d.status, "terbit");
    assert.ok(ms(d.terbitPada) > 0);
    assert.equal((await getDoc(doc(peserta.db, `program/${pid}/kabar/snbp`))).data().judul, "Formulir SNBP 2027");
    assert.deepEqual((await kueriKabar(peserta.db, `program/${pid}/kabar`)).docs.map((x) => x.id), ["snbp"]);
    // Akun sah yang bukan pendaftar diterima tidak membaca kabar program.
    await assert.rejects(getDoc(doc(biasa.db, `program/${pid}/kabar/snbp`)));
    // Terbit ulang saat sudah terbit tidak mengubah terbitPada.
    assert.deepEqual(await admin.panggil("kelolaKabar", { aksi: "terbit", programId: pid, id: "snbp" }), { status: "terbit" });
    assert.equal(ms((await baca(`program/${pid}/kabar/snbp`)).terbitPada), ms(d.terbitPada));
  });

  test("tarik menyembunyikan dari anggota; tarik ulang tetap; terbit lagi mengisi terbitPada baru; tarik draf ditolak", async () => {
    assert.deepEqual(await admin.panggil("kelolaKabar", { aksi: "tarik", programId: pid, id: "snbp" }), { status: "ditarik" });
    await assert.rejects(getDoc(doc(peserta.db, `program/${pid}/kabar/snbp`)));
    assert.deepEqual(await admin.panggil("kelolaKabar", { aksi: "tarik", programId: pid, id: "snbp" }), { status: "ditarik" });
    const sebelum = ms((await baca(`program/${pid}/kabar/snbp`)).terbitPada);
    assert.deepEqual(await admin.panggil("kelolaKabar", { aksi: "terbit", programId: pid, id: "snbp" }), { status: "terbit" });
    assert.ok(ms((await baca(`program/${pid}/kabar/snbp`)).terbitPada) >= sebelum);

    await admin.panggil("kelolaKabar", masukanInfo(pid, "draf-saja"));
    await galat(admin.panggil("kelolaKabar", { aksi: "tarik", programId: pid, id: "draf-saja" }), "failed-precondition", M.GALAT_BELUM_TERBIT);
    await galat(admin.panggil("kelolaKabar", { aksi: "terbit", programId: pid, id: "tidak-ada" }), "not-found", M.GALAT_KABAR_TIDAK_ADA);
    await galat(admin.panggil("kelolaKabar", { aksi: "tarik", programId: pid, id: "tidak-ada" }), "not-found", M.GALAT_KABAR_TIDAK_ADA);
  });

  test("hapus kabar tanpa jawaban; kabar yang tidak ada memberi dihapus false", async () => {
    assert.deepEqual(await admin.panggil("kelolaKabar", { aksi: "hapus", programId: pid, id: "draf-saja" }), { dihapus: true });
    assert.equal(await baca(`program/${pid}/kabar/draf-saja`), undefined);
    assert.deepEqual(await admin.panggil("kelolaKabar", { aksi: "hapus", programId: pid, id: "draf-saja" }), { dihapus: false });
  });

  test("galat simpan: judul pendek setelah dipangkas, kelas tak dikenal, program tidak ada atau sedang dihapus, silang skema", async () => {
    await galat(admin.panggil("kelolaKabar", masukanSimpan(pid, "x1", { judul: "  ab  " })), "invalid-argument", M.GALAT_JUDUL_PENDEK);
    await galat(admin.panggil("kelolaKabar", masukanSimpan(pid, "x1", { sasaran: { peran: [], kelas: ["Z"] } })), "invalid-argument", M.GALAT_KELAS_TIDAK_ADA);
    await galat(admin.panggil("kelolaKabar", masukanSimpan("kb-tidak-ada", "x1")), "not-found", "Program tidak ditemukan.");
    const hilang = idBaru("kb-dihapus");
    await semaiProgram(hilang, { status: "dihapus" });
    await galat(admin.panggil("kelolaKabar", masukanSimpan(hilang, "x1")), "failed-precondition", M.GALAT_PROGRAM_DIHAPUS);
    await galat(admin.panggil("kelolaKabar", masukanSimpan(pid, "x1", { formulir: null })), "invalid-argument", "masukan.formulir: Kabar formulir butuh minimal satu pertanyaan.");
    await galat(admin.panggil("kelolaKabar", masukanSimpan(pid, "x1", { sampaiMs: MULAI })), "invalid-argument", "masukan.sampaiMs: Waktu selesai harus setelah waktu mulai.");
    assert.equal(await baca(`program/${pid}/kabar/x1`), undefined);
    // Program selesai tetap boleh (survei pascaprogram).
    const selesai = idBaru("kb-selesai");
    await semaiProgram(selesai, { status: "selesai" });
    assert.deepEqual(await admin.panggil("kelolaKabar", masukanSimpan(selesai, "survei")), { dibuat: true });
  });

  test("kabar umum: info tanpa sasaran, dibaca semua akun sah lewat kueri kabarUmum; formulir dan hasil ditolak", async () => {
    assert.deepEqual(await admin.panggil("kelolaKabar", masukanInfo(null, "umum-1", { popup: true })), { dibuat: true });
    await assert.rejects(getDoc(doc(biasa.db, "kabar/umum-1")), "draf tidak terbaca");
    await admin.panggil("kelolaKabar", { aksi: "terbit", programId: null, id: "umum-1" });
    assert.ok((await kueriKabar(biasa.db, "kabar")).docs.some((x) => x.id === "umum-1"));
    assert.equal((await getDoc(doc(peserta.db, "kabar/umum-1"))).data().popup, true);
    await galat(admin.panggil("kelolaKabar", masukanSimpan(null, "umum-2", { sasaran: { peran: [], kelas: [] } })), "invalid-argument", "masukan.programId: Kabar umum hanya berupa info, tanpa formulir dan tanpa sasaran.");
    await galat(admin.panggil("kelolaKabar", masukanInfo(null, "umum-2", { sasaran: { peran: ["peserta"], kelas: [] } })), "invalid-argument");
    await galat(admin.panggil("kelolaKabar", { aksi: "hasil", programId: null, id: "umum-1" }), "invalid-argument");
    assert.deepEqual(await admin.panggil("kelolaKabar", { aksi: "tarik", programId: null, id: "umum-1" }), { status: "ditarik" });
    assert.deepEqual(await admin.panggil("kelolaKabar", { aksi: "hapus", programId: null, id: "umum-1" }), { dihapus: true });
    assert.equal(await baca("kabar/umum-1"), undefined);
  });
});

// ---------------------------------------------------------------------------------------------
// Anggota menjawab, admin merekap
// ---------------------------------------------------------------------------------------------

describe("jawab, ambilBerkas, hasil, dan kunci perubahan", () => {
  let pid, pA, pA2, pB, tentor, menunggu, biasa;
  const ID = "snbp";
  before(async () => {
    pid = idBaru("kb-jawab");
    await semaiProgram(pid);
    [pA, pA2, pB, tentor, menunggu, biasa] = await Promise.all(
      ["kb-pa", "kb-pa2", "kb-pb", "kb-tentor", "kb-menunggu", "kb-biasa"].map((n) => alur.akun(n)),
    );
    await semaiPendaftar(pid, pA.uid, { kelas: "A", nama: "Ani Lestari" });
    await semaiPendaftar(pid, pA2.uid, { kelas: "A", nama: "Budi Santoso" });
    await semaiPendaftar(pid, pB.uid, { kelas: "B", nama: "Citra Dewi" });
    await semaiPendaftar(pid, tentor.uid, { peran: "tentor", nama: "Dodi Tentor" });
    await semaiPendaftar(pid, menunggu.uid, { status: "menunggu", kelas: null, nama: "Eka Menunggu" });
    await kabarTerbit(masukanSimpan(pid, ID));
  });

  test("kiriman pertama: pilihan, teks bersyarat, pilihan ganda, dan berkas PDF; penghitung naik; berkas hanya di server", async () => {
    const k = await pA.panggil("kelolaKabar", jawabLengkap(pid, ID));
    assert.equal(k.dikirim, true);
    assert.ok(Number.isInteger(k.diperbaruiMs) && k.diperbaruiMs > 0);
    const j = await baca(`program/${pid}/jawaban/${ID}_${pA.uid}`);
    assert.equal(j.uid, pA.uid);
    assert.equal(j.kabarId, ID);
    const path = j.isian.bukti?.berkas?.path;
    harapJalurUnik(path, pid, pA.uid, ID, "bukti");
    assert.deepEqual(j.isian, {
      status: { pilihan: ["ya"] },
      kampus: { teks: "Universitas Contoh" },
      bukti: { berkas: { path, nama: "bukti.pdf", tipe: "application/pdf", ukuran: PDF.length } },
      minat: { pilihan: ["to", "kj"] },
    });
    assert.equal(ms(j.dikirim), k.diperbaruiMs);
    assert.deepEqual(S.periksaBentukDokumen("jawaban", j, `${ID}_${pA.uid}`), []);
    assert.equal((await baca(`program/${pid}/kabar/${ID}`)).jumlahJawaban, 1);
    assert.deepEqual(await berkasDiAwalan(`jawaban/${pid}/${pA.uid}/`), [path]);
    const [meta] = await bucket.file(path).getMetadata();
    assert.equal(meta.contentType, "application/pdf");
    assert.equal(meta.metadata?.pemilik, pA.uid);
    // Pemilik membaca jawabannya lewat rules (kueri jawabanSaya); anggota lain tidak.
    const milik = await getDocs(query(collection(pA.db, `program/${pid}/jawaban`), where("uid", "==", pA.uid), limit(100)));
    assert.equal(milik.size, 1);
    await assert.rejects(getDoc(doc(pB.db, `program/${pid}/jawaban/${ID}_${pA.uid}`)));
  });

  test("ambilBerkas: pemilik mengambil berkasnya; anggota lain tidak punya jawaban sendiri", async () => {
    const b = await pA.panggil("kelolaKabar", { aksi: "ambilBerkas", programId: pid, id: ID, qid: "bukti" });
    assert.deepEqual(b, { tipe: "application/pdf", base64: PDF.toString("base64"), nama: "bukti.pdf" });
    await galat(pA2.panggil("kelolaKabar", { aksi: "ambilBerkas", programId: pid, id: ID, qid: "bukti" }), "not-found", M.GALAT_JAWABAN_TIDAK_ADA);
    await galat(pA.panggil("kelolaKabar", { aksi: "ambilBerkas", programId: pid, id: ID, qid: "saran" }), "not-found", M.GALAT_BERKAS_TIDAK_ADA);
  });

  test("kirim ulang tanpa berkas mempertahankan berkas; penghitung tetap; isian lama diganti utuh", async () => {
    const path = await jalurTersimpan(pid, pA.uid, ID, "bukti");
    const k = await pA.panggil("kelolaKabar", { aksi: "jawab", programId: pid, id: ID, isian: { status: { pilihan: ["ya"] }, kampus: { teks: "ITB" } } });
    assert.equal(k.dikirim, false);
    const j = await baca(`program/${pid}/jawaban/${ID}_${pA.uid}`);
    assert.deepEqual(j.isian, {
      status: { pilihan: ["ya"] },
      kampus: { teks: "ITB" },
      bukti: { berkas: { path, nama: "bukti.pdf", tipe: "application/pdf", ukuran: PDF.length } },
    });
    assert.equal(ms(j.diperbarui), k.diperbaruiMs);
    assert.ok(ms(j.dikirim) <= ms(j.diperbarui));
    assert.equal((await baca(`program/${pid}/kabar/${ID}`)).jumlahJawaban, 1);
    assert.deepEqual(await berkasDiAwalan(`jawaban/${pid}/${pA.uid}/`), [path]);
  });

  test("berkas baru menggantikan yang lama; pertanyaan berkas yang tersembunyi membuang berkasnya", async () => {
    const lama = await jalurTersimpan(pid, pA.uid, ID, "bukti");
    await pA.panggil("kelolaKabar", jawabLengkap(pid, ID, { berkas: { bukti: berkasMasuk(PNG, "image/png", "bukti.png") } }));
    const baru = await jalurTersimpan(pid, pA.uid, ID, "bukti");
    harapJalurUnik(baru, pid, pA.uid, ID, "bukti");
    assert.notEqual(baru, lama, "unggahan baru tidak menimpa berkas lama");
    assert.deepEqual(await berkasDiAwalan(`jawaban/${pid}/${pA.uid}/`), [baru], "berkas lama dihapus setelah jawaban tersimpan");
    const b = await pA.panggil("kelolaKabar", { aksi: "ambilBerkas", programId: pid, id: ID, qid: "bukti" });
    assert.deepEqual(b, { tipe: "image/png", base64: PNG.toString("base64"), nama: "bukti.png" });

    const k = await pA.panggil("kelolaKabar", { aksi: "jawab", programId: pid, id: ID, isian: { status: { pilihan: ["tidak"] }, kampus: { teks: "diabaikan" } } });
    assert.equal(k.dikirim, false);
    assert.deepEqual((await baca(`program/${pid}/jawaban/${ID}_${pA.uid}`)).isian, { status: { pilihan: ["tidak"] } });
    assert.deepEqual(await berkasDiAwalan(`jawaban/${pid}/${pA.uid}/`), []);
    await galat(pA.panggil("kelolaKabar", { aksi: "ambilBerkas", programId: pid, id: ID, qid: "bukti" }), "not-found", M.GALAT_BERKAS_TIDAK_ADA);
    // Kembali menjawab lengkap untuk tes berikutnya.
    await pA.panggil("kelolaKabar", jawabLengkap(pid, ID));
  });

  test("urutan pemeriksaan: bukan anggota, menunggu, bukan sasaran (kelas lain, tentor) ditolak tanpa menulis apa pun", async () => {
    await galat(biasa.panggil("kelolaKabar", jawabLengkap(pid, ID)), "permission-denied", M.GALAT_BUKAN_ANGGOTA);
    await galat(menunggu.panggil("kelolaKabar", jawabLengkap(pid, ID)), "permission-denied", M.GALAT_BUKAN_ANGGOTA);
    // Bukan anggota lebih dulu daripada kabar yang tidak ada.
    await galat(biasa.panggil("kelolaKabar", jawabLengkap(pid, "tidak-ada")), "permission-denied", M.GALAT_BUKAN_ANGGOTA);
    await galat(pB.panggil("kelolaKabar", jawabLengkap(pid, ID)), "permission-denied", M.GALAT_BUKAN_SASARAN);
    await galat(tentor.panggil("kelolaKabar", { aksi: "jawab", programId: pid, id: ID, isian: { status: { pilihan: ["tidak"] } } }), "permission-denied", M.GALAT_BUKAN_SASARAN);
    for (const k of [biasa, menunggu, pB, tentor]) {
      assert.equal(await baca(`program/${pid}/jawaban/${ID}_${k.uid}`), undefined);
      assert.deepEqual(await berkasDiAwalan(`jawaban/${pid}/${k.uid}/`), []);
    }
    assert.equal((await baca(`program/${pid}/kabar/${ID}`)).jumlahJawaban, 1);
  });

  test("isian dan berkas tidak sah ditolak invalid-argument dengan pesan kontrak; berkas tidak tertulis", async () => {
    const jawab = (isian, berkas) => pA2.panggil("kelolaKabar", { aksi: "jawab", programId: pid, id: ID, isian, ...(berkas ? { berkas } : {}) });
    await galat(jawab({}), "invalid-argument", M.galatWajib("Status SNBP"));
    await galat(jawab({ status: { pilihan: ["ya"] } }), "invalid-argument", M.galatWajib("Kampus"));
    await galat(jawab({ status: { pilihan: ["ya", "tidak"] } }), "invalid-argument", M.GALAT_SATU_PILIHAN);
    await galat(jawab({ status: { pilihan: ["mungkin"] } }), "invalid-argument", M.GALAT_OPSI_TIDAK_DIKENAL);
    await galat(jawab({ status: { teks: "ya" } }), "invalid-argument", M.GALAT_ISIAN_SALAH_JENIS);
    await galat(jawab({ status: { pilihan: ["tidak"] }, lain: { teks: "x" } }), "invalid-argument", M.GALAT_PERTANYAAN_TIDAK_DIKENAL);
    await galat(jawab({ status: { pilihan: ["ya"] }, kampus: { teks: "x".repeat(51) } }), "invalid-argument", M.galatTeksPanjang("Kampus", 50));
    const isianYa = { status: { pilihan: ["ya"] }, kampus: { teks: "UI" } };
    await galat(jawab(isianYa, { bukti: berkasMasuk(Buffer.from("<html><script>alert(1)</script>"), "application/pdf", "a.pdf") }), "invalid-argument", M.GALAT_BERKAS);
    await galat(jawab(isianYa, { bukti: berkasMasuk(PDF, "image/png", "a.png") }), "invalid-argument", M.GALAT_BERKAS);
    await galat(jawab(isianYa, { bukti: { ...berkasMasuk(PDF, "application/pdf", "a.pdf"), base64: `data:application/pdf;base64,${PDF.toString("base64")}` } }), "invalid-argument");
    await galat(jawab(isianYa, { bukti: berkasMasuk(PDF, "application/pdf", "a\nb.pdf") }), "invalid-argument", M.GALAT_NAMA_BERKAS);
    await galat(jawab(isianYa, { saran: berkasMasuk(PDF, "application/pdf", "a.pdf") }), "invalid-argument", M.GALAT_ISIAN_SALAH_JENIS);
    assert.equal(await baca(`program/${pid}/jawaban/${ID}_${pA2.uid}`), undefined);
    assert.deepEqual(await berkasDiAwalan(`jawaban/${pid}/${pA2.uid}/`), []);
  });

  test("hasil: jawaban dengan nama lengkap dan berkas tanpa path; belum = sasaran yang belum menjawab; ambilBerkasJawaban", async () => {
    const h = await admin.panggil("kelolaKabar", { aksi: "hasil", programId: pid, id: ID });
    assert.deepEqual(S.periksaKeluaran("kelolaKabar", h, "hasil"), []);
    assert.equal(h.jumlahJawaban, 1);
    assert.equal(h.terpotong, false);
    assert.equal(h.jawaban.length, 1);
    const [j] = h.jawaban;
    assert.equal(j.uid, pA.uid);
    assert.equal(j.nama, "Ani Lestari");
    assert.equal(j.peran, "peserta");
    assert.equal(j.kelas, "A");
    assert.deepEqual(j.isian.bukti, { berkas: { nama: "bukti.pdf", tipe: "application/pdf", ukuran: PDF.length } });
    assert.ok(!JSON.stringify(h).includes(`jawaban/${pid}/`), "jalur Storage tidak keluar");
    assert.deepEqual(h.belum, [{ uid: pA2.uid, nama: "Budi Santoso", peran: "peserta", kelas: "A" }], "kelas B, tentor, dan menunggu bukan sasaran");

    const b = await admin.panggil("kelolaKabar", { aksi: "ambilBerkasJawaban", programId: pid, id: ID, uid: pA.uid, qid: "bukti" });
    assert.deepEqual(b, { tipe: "application/pdf", base64: PDF.toString("base64"), nama: "bukti.pdf" });
    await galat(admin.panggil("kelolaKabar", { aksi: "ambilBerkasJawaban", programId: pid, id: ID, uid: pA2.uid, qid: "bukti" }), "not-found", M.GALAT_JAWABAN_TIDAK_ADA);
    await galat(admin.panggil("kelolaKabar", { aksi: "hasil", programId: pid, id: "tidak-ada" }), "not-found", M.GALAT_KABAR_TIDAK_ADA);
    await kabarTerbit(masukanInfo(pid, "info-1"));
    await galat(admin.panggil("kelolaKabar", { aksi: "hasil", programId: pid, id: "info-1" }), "failed-precondition", M.GALAT_BUKAN_FORMULIR);
    await galat(pA.panggil("kelolaKabar", jawabLengkap(pid, "info-1")), "failed-precondition", M.GALAT_BUKAN_FORMULIR);
  });

  test("setelah dijawab: jenis, mulai, syaratSertifikat, inti pertanyaan, dan penyempitan sasaran terkunci; hapus ditolak", async () => {
    const simpan = (ubah) => admin.panggil("kelolaKabar", masukanSimpan(pid, ID, ubah));
    await galat(simpan({ mulaiMs: MULAI + 60_000 }), "failed-precondition", M.GALAT_TERKUNCI_KABAR);
    await galat(simpan({ formulir: { ...FORMULIR(), syaratSertifikat: false } }), "failed-precondition", M.GALAT_TERKUNCI_KABAR);
    await galat(simpan({ jenis: "info", formulir: null }), "failed-precondition", M.GALAT_TERKUNCI_KABAR);
    await galat(simpan({ formulir: { ...FORMULIR(), pertanyaan: FORMULIR().pertanyaan.slice(0, 4) } }), "failed-precondition", M.GALAT_TERKUNCI_PERTANYAAN);
    const wajibBaru = FORMULIR();
    wajibBaru.pertanyaan.push({ id: "baru", label: "Baru", jenis: "teks", wajib: true });
    await galat(simpan({ formulir: wajibBaru }), "failed-precondition", M.GALAT_TERKUNCI_WAJIB);
    await galat(simpan({ sasaran: { peran: ["peserta"], kelas: [] }, judul: "x".repeat(3) }).then(() => simpan({ sasaran: { peran: ["peserta"], kelas: ["A"] } })), "failed-precondition", M.GALAT_SASARAN_SEMPIT);
    await galat(admin.panggil("kelolaKabar", { aksi: "hapus", programId: pid, id: ID }), "failed-precondition", M.GALAT_HAPUS_DIJAWAB);
    assert.ok(await baca(`program/${pid}/kabar/${ID}`));
  });

  test("perubahan yang boleh: judul, label, pertanyaan tambahan tidak wajib, sasaran diperluas; anggota baru lalu bisa menjawab", async () => {
    const f = FORMULIR();
    f.pertanyaan[0].label = "Status SNBP kamu";
    f.pertanyaan.push({ id: "kesan", label: "Kesan", jenis: "teks", wajib: false });
    const r = await admin.panggil("kelolaKabar", masukanSimpan(pid, ID, { judul: "Formulir SNBP (diperbarui)", sasaran: { peran: [], kelas: [] }, formulir: f }));
    assert.deepEqual(r, { dibuat: false });
    const d = await baca(`program/${pid}/kabar/${ID}`);
    assert.equal(d.status, "terbit");
    assert.equal(d.formulir.pertanyaan.length, 6);
    assert.deepEqual(d.sasaran, { peran: [], kelas: [] });
    const k = await pB.panggil("kelolaKabar", { aksi: "jawab", programId: pid, id: ID, isian: { status: { pilihan: ["tidak"] }, kesan: { teks: "Bagus" } } });
    assert.equal(k.dikirim, true);
    // Tentor kini termasuk sasaran (peran kosong); saringan kelas tidak menyaring staf.
    assert.equal((await tentor.panggil("kelolaKabar", { aksi: "jawab", programId: pid, id: ID, isian: { status: { pilihan: ["tidak"] } } })).dikirim, true);
    assert.equal((await baca(`program/${pid}/kabar/${ID}`)).jumlahJawaban, 3);
    const h = await admin.panggil("kelolaKabar", { aksi: "hasil", programId: pid, id: ID });
    assert.deepEqual(h.jawaban.map((x) => x.uid), [pA.uid, pB.uid, tentor.uid], "urut waktu kirim");
    assert.deepEqual(h.belum.map((x) => x.nama), ["Budi Santoso"]);
    assert.equal(h.jawaban[2].kelas, null);
  });

  test("kabar tertutup, belum dibuka, ditarik, draf, dan tidak ada ditolak dengan pesan kontrak", async () => {
    const jam = Date.now();
    await kabarTerbit(masukanSimpan(pid, "tutup", { mulaiMs: jam - 2 * HARI, sampaiMs: jam - HARI }));
    await kabarTerbit(masukanSimpan(pid, "nanti", { mulaiMs: jam + HARI, sampaiMs: jam + 2 * HARI }));
    await kabarTerbit(masukanSimpan(pid, "tarik"));
    await admin.panggil("kelolaKabar", { aksi: "tarik", programId: pid, id: "tarik" });
    await admin.panggil("kelolaKabar", masukanSimpan(pid, "draf"));
    const isi = { status: { pilihan: ["tidak"] } };
    const jawab = (id) => pA2.panggil("kelolaKabar", { aksi: "jawab", programId: pid, id, isian: isi });
    await galat(jawab("tutup"), "failed-precondition", M.GALAT_DITUTUP);
    await galat(jawab("nanti"), "failed-precondition", M.GALAT_BELUM_DIBUKA);
    await galat(jawab("tarik"), "failed-precondition", M.GALAT_DITARIK);
    await galat(jawab("draf"), "not-found", M.GALAT_KABAR_TIDAK_ADA);
    await galat(jawab("tidak-ada"), "not-found", M.GALAT_KABAR_TIDAK_ADA);
    assert.deepEqual((await koleksi(`program/${pid}/jawaban`)).filter((d) => d.uid === pA2.uid), []);
  });

  test("program sedang dihapus menolak jawab", async () => {
    const hilang = idBaru("kb-jawab-dihapus");
    await semaiProgram(hilang);
    await semaiPendaftar(hilang, pA.uid);
    await kabarTerbit(masukanSimpan(hilang, ID));
    await alur.seed((db) => setDoc(doc(db, `program/${hilang}`), { status: "dihapus" }, { merge: true }));
    await galat(pA.panggil("kelolaKabar", jawabLengkap(hilang, ID)), "failed-precondition", M.GALAT_PROGRAM_DIHAPUS);
    assert.deepEqual(await berkasDiAwalan(`jawaban/${hilang}/`), []);
  });
});

// ---------------------------------------------------------------------------------------------
// Berkas jawaban tidak pernah hilang (A-138) dan kabar dibaca ulang di transaksi (A-139)
// ---------------------------------------------------------------------------------------------

describe("berkas jawaban aman saat diganti, transaksi gagal, atau formulir berubah", () => {
  const ID = "aman";
  let pid, k, A;
  const awalan = () => `jawaban/${pid}/${k.uid}/`;
  const dok = () => baca(`program/${pid}/jawaban/${ID}_${k.uid}`);
  const ambil = (akun = k) => akun.panggil("kelolaKabar", { aksi: "ambilBerkas", programId: pid, id: ID, qid: "bukti" });
  const ambilAdmin = () => admin.panggil("kelolaKabar", { aksi: "ambilBerkasJawaban", programId: pid, id: ID, uid: k.uid, qid: "bukti" });
  /** `jawab` di proses tes (Admin SDK ke emulator) dengan kait di antara unggahan dan transaksi. */
  const jawabLangsung = (masukan, sebelumTransaksi) => A.jawabSebagai(dbA, k.uid, masukan, { bucket, sebelumTransaksi });
  const isianYa = { status: { pilihan: ["ya"] }, kampus: { teks: "UI" } };

  before(async () => {
    A = await import("../lib/bimbel/kabar/anggota.js");
    pid = idBaru("kb-aman");
    await semaiProgram(pid);
    k = await alur.akun("kb-aman-1");
    await semaiPendaftar(pid, k.uid);
    await kabarTerbit(masukanSimpan(pid, ID, { sasaran: { peran: [], kelas: [] } }));
  });

  test("jawaban lama bernama tetap tetap terbaca; ganti berkas memakai nama unik dan menghapus yang lama setelah tersimpan", async () => {
    const lama = jalurBerkas(pid, k.uid, ID, "bukti");
    await unggah(lama, k.uid);
    const jam = T(Date.now());
    await tulis(`program/${pid}/jawaban/${ID}_${k.uid}`, {
      uid: k.uid,
      kabarId: ID,
      isian: { ...isianYa, bukti: { berkas: { path: lama, nama: "lama.pdf", tipe: "application/pdf", ukuran: PDF.length } } },
      dikirim: jam,
      diperbarui: jam,
    });
    const isiLama = { tipe: "application/pdf", base64: PDF.toString("base64"), nama: "lama.pdf" };
    assert.deepEqual(await ambil(), isiLama);
    assert.deepEqual(await ambilAdmin(), isiLama);

    assert.equal((await k.panggil("kelolaKabar", { aksi: "jawab", programId: pid, id: ID, isian: { ...isianYa, kampus: { teks: "ITB" } } })).dikirim, false);
    assert.equal((await dok()).isian.bukti.berkas.path, lama, "kirim ulang tanpa berkas mempertahankan nama lama");
    assert.deepEqual(await berkasDiAwalan(awalan()), [lama]);

    await k.panggil("kelolaKabar", { aksi: "jawab", programId: pid, id: ID, isian: isianYa, berkas: { bukti: berkasMasuk(PNG, "image/png", "baru.png") } });
    const baru = (await dok()).isian.bukti.berkas.path;
    harapJalurUnik(baru, pid, k.uid, ID, "bukti");
    assert.deepEqual(await berkasDiAwalan(awalan()), [baru]);
    assert.deepEqual(await ambil(), { tipe: "image/png", base64: PNG.toString("base64"), nama: "baru.png" });
  });

  test("transaksi gagal sesudah unggahan: jawaban dan berkas lama utuh, hanya berkas baru kiriman itu yang dibuang", async () => {
    const sebelum = await dok();
    const lama = sebelum.isian.bukti.berkas.path;
    const kiriman = { aksi: "jawab", programId: pid, id: ID, isian: isianYa, berkas: { bukti: berkasMasuk(PDF, "application/pdf", "gagal.pdf") } };
    await galat(
      jawabLangsung(kiriman, async () => {
        const ada = await berkasDiAwalan(awalan());
        assert.equal(ada.length, 2, "berkas baru tertulis di samping yang lama, tidak menimpanya");
        assert.ok(ada.includes(lama));
        // hapusProgram menandai program lebih dulu: transaksi jawab lalu ditolak.
        await alur.seed((db) => setDoc(doc(db, `program/${pid}`), { status: "dihapus" }, { merge: true }));
      }),
      "failed-precondition",
      M.GALAT_PROGRAM_DIHAPUS,
    );
    await alur.seed((db) => setDoc(doc(db, `program/${pid}`), { status: "terbit" }, { merge: true }));
    assert.deepEqual(await dok(), sebelum);
    assert.deepEqual(await berkasDiAwalan(awalan()), [lama]);
    assert.deepEqual(await ambil(), { tipe: "image/png", base64: PNG.toString("base64"), nama: "baru.png" });
  });

  test("kabar disunting atau ditarik di sela-sela: 'Formulir baru saja diubah', tanpa menulis; kirim ulang lalu berhasil", async () => {
    const ubahan = [
      ["disunting", () => admin.panggil("kelolaKabar", masukanSimpan(pid, ID, { sasaran: { peran: [], kelas: [] }, judul: "Formulir SNBP (diubah)" })), async () => {}],
      [
        "ditarik",
        () => admin.panggil("kelolaKabar", { aksi: "tarik", programId: pid, id: ID }),
        () => admin.panggil("kelolaKabar", { aksi: "terbit", programId: pid, id: ID }),
      ],
    ];
    for (const [nama, ubah, pulihkan] of ubahan) {
      const sebelum = await dok();
      const lama = sebelum.isian.bukti.berkas.path;
      const kabarSebelum = await baca(`program/${pid}/kabar/${ID}`);
      const kiriman = { aksi: "jawab", programId: pid, id: ID, isian: { ...isianYa, kampus: { teks: "UGM" } }, berkas: { bukti: berkasMasuk(PDF, "application/pdf", "ubah.pdf") } };
      const g = await galatDari(jawabLangsung(kiriman, async () => void (await ubah())));
      assert.deepEqual(g, { code: "aborted", message: A.GALAT_FORMULIR_BERUBAH }, nama);
      assert.deepEqual(await dok(), sebelum, nama);
      assert.deepEqual(await berkasDiAwalan(awalan()), [lama], nama);
      assert.equal((await baca(`program/${pid}/kabar/${ID}`)).jumlahJawaban, kabarSebelum.jumlahJawaban, nama);
      await pulihkan();
      const r = await jawabLangsung(kiriman);
      assert.equal(r.dikirim, false, nama);
      const baru = (await dok()).isian.bukti.berkas.path;
      harapJalurUnik(baru, pid, k.uid, ID, "bukti");
      assert.equal((await dok()).isian.kampus.teks, "UGM", nama);
      assert.deepEqual(await berkasDiAwalan(awalan()), [baru], nama);
    }
    assert.equal(A.GALAT_FORMULIR_BERUBAH, "Formulir baru saja diubah. Kirim ulang jawabanmu.");
  });

  test("kiriman pertama yang kabarnya disunting di sela-sela tidak menaikkan penghitung dan tidak meninggalkan berkas", async () => {
    const lain = await alur.akun("kb-aman-2");
    await semaiPendaftar(pid, lain.uid);
    const jumlah = (await baca(`program/${pid}/kabar/${ID}`)).jumlahJawaban;
    const kiriman = { aksi: "jawab", programId: pid, id: ID, isian: isianYa, berkas: { bukti: berkasMasuk(PDF, "application/pdf", "pertama.pdf") } };
    const g = await galatDari(
      A.jawabSebagai(dbA, lain.uid, kiriman, {
        bucket,
        sebelumTransaksi: async () => void (await admin.panggil("kelolaKabar", masukanSimpan(pid, ID, { sasaran: { peran: [], kelas: [] }, judul: "Formulir SNBP (lagi)" }))),
      }),
    );
    assert.deepEqual(g, { code: "aborted", message: A.GALAT_FORMULIR_BERUBAH });
    assert.equal(await baca(`program/${pid}/jawaban/${ID}_${lain.uid}`), undefined);
    assert.deepEqual(await berkasDiAwalan(`jawaban/${pid}/${lain.uid}/`), []);
    assert.equal((await baca(`program/${pid}/kabar/${ID}`)).jumlahJawaban, jumlah);
  });

  test("jalur rusak di dokumen jawaban tidak membuka dan tidak menghapus berkas orang lain", async () => {
    const korban = `${jalurBerkas(pid, "uid-korban", ID, "bukti")}_${"a".repeat(20)}`;
    await unggah(korban, "uid-korban");
    const sebelum = await dok();
    const milik = sebelum.isian.bukti.berkas.path;
    for (const path of [korban, `jawaban/${pid}/${k.uid}/${ID}_bukti_../../uid-korban/${ID}_bukti_${"a".repeat(20)}`, `${jalurBerkas(pid, k.uid, ID, "kampus")}_${"b".repeat(20)}`]) {
      await tulis(`program/${pid}/jawaban/${ID}_${k.uid}`, { ...sebelum, isian: { ...sebelum.isian, bukti: { berkas: { ...sebelum.isian.bukti.berkas, path } } } });
      await galat(ambil(), "not-found", M.GALAT_BERKAS_TIDAK_ADA);
      await galat(ambilAdmin(), "not-found", M.GALAT_BERKAS_TIDAK_ADA);
    }
    // Pertanyaan berkas kini tersembunyi: jalur rusak tidak ikut dihapus (berkas milik sendiri yang yatim disapu kaskade per uid).
    await k.panggil("kelolaKabar", { aksi: "jawab", programId: pid, id: ID, isian: { status: { pilihan: ["tidak"] } } });
    assert.equal(await adaBerkas(korban), true);
    assert.equal(await adaBerkas(milik), true);
    assert.deepEqual((await dok()).isian, { status: { pilihan: ["tidak"] } });
  });
});

// ---------------------------------------------------------------------------------------------
// Seminar dan kabar otomatis jadwal
// ---------------------------------------------------------------------------------------------

describe("seminar dan kabar otomatis jadwal", () => {
  test("seminar: pendaftar diterima tanpa peran membaca dan menjawab; saringan kelas ditolak", async () => {
    const pid = idBaru("kb-seminar");
    await semaiSeminar(pid);
    const s = await alur.akun("kb-seminar-peserta");
    const m = await alur.akun("kb-seminar-menunggu");
    await semaiPendaftar(pid, s.uid, { seminar: true, status: "diterima" });
    await semaiPendaftar(pid, m.uid, { seminar: true, status: "menunggu" });
    await galat(admin.panggil("kelolaKabar", masukanSimpan(pid, "survei", { sasaran: { peran: [], kelas: ["A"] } })), "invalid-argument", M.GALAT_KELAS_SEMINAR);
    // Tanpa syarat sertifikat: survei sertifikat seminar hanya untuk yang tercatat hadir (A-217), diuji tersendiri di bawah.
    await kabarTerbit(masukanSimpan(pid, "survei", { sasaran: { peran: ["peserta"], kelas: [] }, formulir: { ...FORMULIR(), syaratSertifikat: false } }));
    assert.deepEqual((await kueriKabar(s.db, `program/${pid}/kabar`)).docs.map((d) => d.id), ["survei"]);
    await assert.rejects(getDoc(doc(m.db, `program/${pid}/kabar/survei`)), "pendaftar menunggu tidak membaca kabar program");
    assert.equal((await s.panggil("kelolaKabar", jawabLengkap(pid, "survei"))).dikirim, true);
    await galat(m.panggil("kelolaKabar", jawabLengkap(pid, "survei")), "permission-denied", M.GALAT_BUKAN_ANGGOTA);
    const h = await admin.panggil("kelolaKabar", { aksi: "hasil", programId: pid, id: "survei" });
    assert.deepEqual(h.jawaban.map((x) => [x.uid, x.peran, x.kelas]), [[s.uid, "peserta", null]]);
  });

  test("tulisKabarJadwal: kabar info terbit untuk kelas pertemuan di dalam transaksi pemanggil; terbaca anggota kelas itu", async () => {
    const pid = idBaru("kb-jadwal");
    await semaiProgram(pid);
    const p = await alur.akun("kb-jadwal-peserta");
    await semaiPendaftar(pid, p.uid, { kelas: "A" });
    const sekarang = Date.now();
    const id = await dbA.runTransaction(async (tx) => J.tulisKabarJadwal(tx, dbA, pid, { pertemuanId: "A_pu_1", judul: "Jadwal PU pertemuan 1 digeser", isi: "Pindah ke Sabtu.", sekarangMs: sekarang }));
    assert.equal(id, `jadwal-A-pu-1-${sekarang}`);
    const d = await baca(`program/${pid}/kabar/${id}`);
    assert.deepEqual(S.periksaBentukDokumen("kabar", d, id), []);
    assert.equal(d.sumber, "jadwal");
    assert.equal(d.rujukan, "A_pu_1");
    assert.deepEqual(d.sasaran, { peran: [], kelas: ["A"] });
    assert.equal((await getDoc(doc(p.db, `program/${pid}/kabar/${id}`))).data().status, "terbit");
    await galat(p.panggil("kelolaKabar", jawabLengkap(pid, id)), "failed-precondition", M.GALAT_BUKAN_FORMULIR);
  });
});

// ---------------------------------------------------------------------------------------------
// Kaskade: jawaban dan berkasnya ikut setiap penghapusan; status baca kabar ikut hapus akun saja
// ---------------------------------------------------------------------------------------------

describe("kaskade jawaban, berkas, dan status baca kabar", () => {
  /** Program baru dengan satu formulir terbuka untuk semua anggota (seminar: tanpa syarat sertifikat, supaya yang belum hadir ikut; A-217). */
  async function programDenganFormulir(awalan, { seminar = false, ubah = {} } = {}) {
    const pid = idBaru(awalan);
    if (seminar) await semaiSeminar(pid, ubah);
    else await semaiProgram(pid, ubah);
    await kabarTerbit(masukanSimpan(pid, "f", { sasaran: { peran: [], kelas: [] }, formulir: { ...FORMULIR(), syaratSertifikat: !seminar } }));
    return pid;
  }
  /** Anggota diterima yang menjawab dengan berkas dan menulis status baca kabar sendiri lewat rules. */
  async function anggotaMenjawab(pid, nama, { seminar = false } = {}) {
    const k = await alur.akun(nama);
    await semaiPendaftar(pid, k.uid, { seminar });
    await k.panggil("kelolaKabar", jawabLengkap(pid, "f"));
    await setDoc(doc(k.db, `bacaanKabar/${k.uid}`), { terakhirDilihat: T(Date.now() - 1000), dikonfirmasi: [`${pid}/f`], diperbarui: serverTimestamp() });
    assert.ok(await baca(`program/${pid}/jawaban/f_${k.uid}`));
    harapJalurUnik(await jalurTersimpan(pid, k.uid, "f", "bukti"), pid, k.uid, "f", "bukti");
    assert.deepEqual(await berkasDiAwalan(`jawaban/${pid}/${k.uid}/`), [await jalurTersimpan(pid, k.uid, "f", "bukti")]);
    assert.ok(await baca(`bacaanKabar/${k.uid}`));
    return k;
  }
  const jejakJawaban = async (pid, uid) => ({
    jawaban: (await baca(`program/${pid}/jawaban/f_${uid}`)) !== undefined,
    berkas: (await berkasDiAwalan(`jawaban/${pid}/${uid}/`)).length > 0,
  });

  test("keluarProgram: jawaban dan berkas hilang, status baca kabar tetap; hasil menyamakan penghitung", async () => {
    const pid = await programDenganFormulir("kb-keluar");
    const k = await anggotaMenjawab(pid, "kb-keluar-1");
    const lain = await anggotaMenjawab(pid, "kb-keluar-2");
    assert.deepEqual(await k.panggil("keluarProgram", { programId: pid }), { keluar: true });
    assert.deepEqual(await jejakJawaban(pid, k.uid), { jawaban: false, berkas: false });
    assert.deepEqual(await jejakJawaban(pid, lain.uid), { jawaban: true, berkas: true }, "jawaban orang lain tidak tersentuh");
    assert.ok(await baca(`bacaanKabar/${k.uid}`), "status baca kabar milik akun, bukan program");
    assert.equal((await baca(`program/${pid}/kabar/f`)).jumlahJawaban, 2, "kaskade tidak mengurangi penghitung");
    const h = await admin.panggil("kelolaKabar", { aksi: "hasil", programId: pid, id: "f" });
    assert.equal(h.jumlahJawaban, 1);
    assert.equal((await baca(`program/${pid}/kabar/f`)).jumlahJawaban, 1, "hasil menyamakan penghitung");
  });

  test("kelolaPendaftar.hapus: jawaban dan berkas hilang", async () => {
    const pid = await programDenganFormulir("kb-hapus-pendaftar");
    const k = await anggotaMenjawab(pid, "kb-hapus-pendaftar-1");
    assert.deepEqual(await admin.panggil("kelolaPendaftar", { aksi: "hapus", programId: pid, uid: k.uid }), { dihapus: true });
    assert.deepEqual(await jejakJawaban(pid, k.uid), { jawaban: false, berkas: false });
    assert.ok(await baca(`bacaanKabar/${k.uid}`));
  });

  test("hapusAkunSaya: jawaban, berkas, dan status baca kabar hilang", async () => {
    const pid = await programDenganFormulir("kb-hapus-akun");
    const k = await anggotaMenjawab(pid, "kb-hapus-akun-1");
    assert.deepEqual(await k.panggil("hapusAkunSaya", {}), { dihapus: true });
    assert.deepEqual(await jejakJawaban(pid, k.uid), { jawaban: false, berkas: false });
    assert.equal(await baca(`bacaanKabar/${k.uid}`), undefined);
  });

  test("batalDaftarProgram: sisa jawaban dan berkas pendaftar yang membatalkan ikut dibersihkan", async () => {
    const pid = await programDenganFormulir("kb-batal");
    const k = await alur.akun("kb-batal-1");
    await semaiPendaftar(pid, k.uid, { status: "menunggu", kelas: null });
    // Jejak dari masa diterima (mis. diterima otomatis lalu membatalkan): disemai langsung.
    await tulis(`program/${pid}/jawaban/f_${k.uid}`, { uid: k.uid, kabarId: "f", isian: { status: { pilihan: ["tidak"] } }, dikirim: T(Date.now()), diperbarui: T(Date.now()) });
    await unggah(jalurBerkas(pid, k.uid, "f", "bukti"), k.uid);
    assert.deepEqual(await k.panggil("batalDaftarProgram", { programId: pid }), { dibatalkan: true });
    assert.deepEqual(await jejakJawaban(pid, k.uid), { jawaban: false, berkas: false });
  });

  test("hapusPendaftarProgram seminar: jawaban semua pendaftar dan berkas yatim program hilang; kabar tetap", async () => {
    const pid = await programDenganFormulir("kb-seminar-hapus", { seminar: true });
    const a = await anggotaMenjawab(pid, "kb-seminar-hapus-1", { seminar: true });
    const b = await anggotaMenjawab(pid, "kb-seminar-hapus-2", { seminar: true });
    await unggah(jalurBerkas(pid, "uid-yatim", "f", "bukti"), "uid-yatim");
    await alur.seed((db) => setDoc(doc(db, `program/${pid}`), { tutup: T(Date.now() - HARI) }, { merge: true }));
    const r = await admin.panggil("hapusPendaftarProgram", { programId: pid });
    assert.equal(r.dihapus, 2);
    for (const k of [a, b]) assert.deepEqual(await jejakJawaban(pid, k.uid), { jawaban: false, berkas: false });
    assert.deepEqual(await koleksi(`program/${pid}/jawaban`), []);
    assert.deepEqual(await berkasDiAwalan(`jawaban/${pid}/`), []);
    assert.ok(await baca(`program/${pid}/kabar/f`), "kabar bukan data pribadi; tetap");
  });

  test("retensi bimbel butir (b): jawaban dan berkas program yang lewat masa simpan hilang", async () => {
    const pid = await programDenganFormulir("kb-retensi", { ubah: { uji: false, status: "selesai", berakhir: T(Date.now() - 800 * HARI) } });
    const uid = "uid-retensi-1";
    await semaiPendaftar(pid, uid);
    await tulis(`program/${pid}/jawaban/f_${uid}`, { uid, kabarId: "f", isian: { status: { pilihan: ["tidak"] } }, dikirim: T(Date.now() - 900 * HARI), diperbarui: T(Date.now() - 900 * HARI) });
    await unggah(jalurBerkas(pid, uid, "f", "bukti"), uid);
    await unggah(jalurBerkas(pid, "uid-yatim", "f", "bukti"), "uid-yatim");
    const hasil = await R.jalankanRetensi(dbA, Date.now(), { bucket });
    assert.deepEqual(hasil.galat, []);
    assert.ok(hasil.dataDihapus.includes(pid), JSON.stringify(hasil));
    assert.deepEqual(await koleksi(`program/${pid}/jawaban`), []);
    assert.deepEqual(await berkasDiAwalan(`jawaban/${pid}/`), []);
  });

  test("hapusProgram: kabar, jawaban, dan semua berkas jawaban program hilang", async () => {
    const pid = await programDenganFormulir("kb-hapus-program");
    const k = await anggotaMenjawab(pid, "kb-hapus-program-1");
    await unggah(jalurBerkas(pid, "uid-yatim", "f", "bukti"), "uid-yatim");
    await unggah(`${jalurBerkas(pid, "uid-yatim", "f", "bukti")}_${"0".repeat(20)}`, "uid-yatim");
    const r = await admin.panggil("hapusProgram", { programId: pid, konfirmasi: PROGRAM.judul });
    assert.equal(r.dihapus, true);
    assert.equal(await baca(`program/${pid}`), undefined);
    assert.deepEqual(await koleksi(`program/${pid}/kabar`), []);
    assert.deepEqual(await koleksi(`program/${pid}/jawaban`), []);
    assert.deepEqual(await berkasDiAwalan(`jawaban/${pid}/`), []);
    await galat(k.panggil("kelolaKabar", jawabLengkap(pid, "f")), "not-found", "Program tidak ditemukan.");
  });
});

// ---------------------------------------------------------------------------------------------
// Survei sertifikat seminar (A-217)
// ---------------------------------------------------------------------------------------------

describe("survei sertifikat seminar: hanya untuk peserta yang tercatat hadir (A-217)", () => {
  const catatHadir = (pid, uid) =>
    alur.seed((db) => setDoc(doc(db, `program/${pid}/pendaftar/${uid}`), { hadir: { waktu: T(Date.now() - HARI), cara: "qr", olehUid: null } }, { merge: true }));

  test("sebelum tercatat hadir: jawaban ditolak dan orangnya tidak masuk daftar Belum mengisi; sesudahnya keduanya berlaku", async () => {
    const pid = idBaru("kb-survei-sem");
    await semaiSeminar(pid);
    const datang = await alur.akun("kb-survei-datang");
    const tidak = await alur.akun("kb-survei-tidak");
    await semaiPendaftar(pid, datang.uid, { seminar: true, nama: "Dewi Datang" });
    await semaiPendaftar(pid, tidak.uid, { seminar: true, nama: "Tono Tidak" });
    await catatHadir(pid, datang.uid);
    const sasaran = { peran: [], kelas: [] };
    await kabarTerbit(masukanSimpan(pid, "survei", { sasaran }));
    await kabarTerbit(masukanSimpan(pid, "biasa", { sasaran, formulir: { ...FORMULIR(), syaratSertifikat: false } }));
    const jawab = (k, id) => k.panggil("kelolaKabar", { aksi: "jawab", programId: pid, id, isian: { status: { pilihan: ["tidak"] } } });
    const belum = async (id) => (await admin.panggil("kelolaKabar", { aksi: "hasil", programId: pid, id })).belum.map((x) => x.nama);

    assert.deepEqual(await belum("survei"), ["Dewi Datang"]);
    assert.deepEqual(await belum("biasa"), ["Dewi Datang", "Tono Tidak"], "formulir tanpa syarat sertifikat tetap untuk semua yang diterima");
    await galat(jawab(tidak, "survei"), "permission-denied", M.GALAT_BELUM_HADIR);
    assert.equal(await baca(`program/${pid}/jawaban/survei_${tidak.uid}`), undefined);
    assert.equal((await jawab(tidak, "biasa")).dikirim, true);
    assert.equal((await jawab(datang, "survei")).dikirim, true);

    await catatHadir(pid, tidak.uid);
    assert.deepEqual(await belum("survei"), ["Tono Tidak"]);
    assert.equal((await jawab(tidak, "survei")).dikirim, true);
  });
});

// ---------------------------------------------------------------------------------------------
// Pesan penerimaan (A-183)
// ---------------------------------------------------------------------------------------------

describe("kelolaKabar.penerimaanSimpan: pesan penerimaan (A-183)", () => {
  const masukanPenerimaan = (programId, ubah = {}) => ({
    aksi: "penerimaanSimpan",
    programId,
    peran: "peserta",
    judul: "Selamat, kamu diterima",
    isi: "Gabung grup WhatsApp peserta: https://chat.whatsapp.com/contoh",
    pertanyaan: [],
    labelKonfirmasi: "Sudah bergabung grup",
    ...ubah,
  });

  test("seminar: pengumuman dibuat draf berbentuk tetap; peserta diterima belakangan mengonfirmasi dengan isian kosong; hasil melacak", async () => {
    const pid = idBaru("kb-terima-sem");
    await semaiSeminar(pid);
    const awal = await alur.akun("kb-terima-sem-awal");
    await semaiPendaftar(pid, awal.uid, { seminar: true });

    // Pengumuman tanpa isi ditolak: popupnya hanya berisi ucapan dan tombol (A-217).
    await galat(admin.panggil("kelolaKabar", masukanPenerimaan(pid, { isi: "  " })), "invalid-argument", M.GALAT_PENERIMAAN_KOSONG);
    assert.equal(await baca(`program/${pid}/kabar/penerimaan-peserta`), undefined);

    const r = await admin.panggil("kelolaKabar", masukanPenerimaan(pid));
    assert.deepEqual(r, { id: "penerimaan-peserta", dibuat: true });
    const dok = await baca(`program/${pid}/kabar/penerimaan-peserta`);
    assert.equal(dok.status, "draf");
    assert.equal(dok.sumber, "penerimaan");
    assert.equal(dok.jenis, "formulir");
    assert.equal(dok.popup, true);
    assert.equal(dok.sampai, null);
    assert.deepEqual(dok.sasaran, { peran: ["peserta"], kelas: [] });
    assert.deepEqual(dok.formulir, { pertanyaan: [], syaratSertifikat: false, labelKonfirmasi: "Sudah bergabung grup" });
    assert.deepEqual(S.periksaBentukDokumen("kabar", dok, "penerimaan-peserta"), []);

    // Simpan ulang tidak menggeser waktu mulai.
    const mulai = ms(dok.mulai);
    assert.deepEqual(await admin.panggil("kelolaKabar", masukanPenerimaan(pid, { judul: "Selamat bergabung" })), { id: "penerimaan-peserta", dibuat: false });
    assert.equal(ms((await baca(`program/${pid}/kabar/penerimaan-peserta`)).mulai), mulai);

    await admin.panggil("kelolaKabar", { aksi: "terbit", programId: pid, id: "penerimaan-peserta" });

    // Peserta yang diterima SETELAH pesan terbit tetap kena (tidak ada saringan waktu diterima).
    const belakangan = await alur.akun("kb-terima-sem-belakangan");
    await semaiPendaftar(pid, belakangan.uid, { seminar: true, nama: "Budi Belakangan" });
    const hasilJawab = await belakangan.panggil("kelolaKabar", { aksi: "jawab", programId: pid, id: "penerimaan-peserta", isian: {} });
    assert.equal(hasilJawab.dikirim, true);

    const h = await admin.panggil("kelolaKabar", { aksi: "hasil", programId: pid, id: "penerimaan-peserta" });
    assert.deepEqual(h.jawaban.map((j) => j.uid), [belakangan.uid]);
    assert.deepEqual(h.belum.map((b) => b.uid), [awal.uid]);
    // Pengumuman tidak bisa diberi isian.
    await galat(awal.panggil("kelolaKabar", { aksi: "jawab", programId: pid, id: "penerimaan-peserta", isian: { x: { teks: "a" } } }), "invalid-argument");
  });

  test("seminar hanya peserta; bimbel per peran dengan formulir; simpan biasa ditolak untuk pesan penerimaan", async () => {
    const sem = idBaru("kb-terima-sem2");
    await semaiSeminar(sem);
    await galat(admin.panggil("kelolaKabar", masukanPenerimaan(sem, { peran: "tentor" })), "invalid-argument", M.GALAT_PENERIMAAN_SEMINAR);

    const pid = idBaru("kb-terima-bim");
    await semaiProgram(pid);
    const fasil = await alur.akun("kb-terima-fasil");
    await semaiPendaftar(pid, fasil.uid, { peran: "fasilitator" });
    const peserta = await alur.akun("kb-terima-peserta");
    await semaiPendaftar(pid, peserta.uid);
    const ukuran = { id: "ukuran", label: "Ukuran kaos", jenis: "pilihan", wajib: true, opsi: [{ id: "m", label: "M" }, { id: "l", label: "L" }] };
    await admin.panggil("kelolaKabar", masukanPenerimaan(pid, { peran: "fasilitator", labelKonfirmasi: null, pertanyaan: [ukuran] }));
    await admin.panggil("kelolaKabar", { aksi: "terbit", programId: pid, id: "penerimaan-fasilitator" });
    await galat(peserta.panggil("kelolaKabar", { aksi: "jawab", programId: pid, id: "penerimaan-fasilitator", isian: { ukuran: { pilihan: ["m"] } } }), "permission-denied", M.GALAT_BUKAN_SASARAN);
    await galat(fasil.panggil("kelolaKabar", { aksi: "jawab", programId: pid, id: "penerimaan-fasilitator", isian: {} }), "invalid-argument");
    assert.equal((await fasil.panggil("kelolaKabar", { aksi: "jawab", programId: pid, id: "penerimaan-fasilitator", isian: { ukuran: { pilihan: ["m"] } } })).dikirim, true);

    // Setelah dijawab: tidak bisa kembali menjadi pengumuman.
    await galat(admin.panggil("kelolaKabar", masukanPenerimaan(pid, { peran: "fasilitator" })), "failed-precondition", M.GALAT_TERKUNCI_PERTANYAAN);
    // `simpan` biasa tidak boleh membuat atau mengubah pesan penerimaan.
    await galat(admin.panggil("kelolaKabar", masukanSimpan(pid, "penerimaan-tentor")), "failed-precondition", M.GALAT_PENERIMAAN_LEWAT_PENDAFTARAN);
    await galat(admin.panggil("kelolaKabar", masukanSimpan(pid, "penerimaan-fasilitator")), "failed-precondition", M.GALAT_PENERIMAAN_LEWAT_PENDAFTARAN);
    assert.equal(await baca(`program/${pid}/kabar/penerimaan-tentor`), undefined);
  });
});
