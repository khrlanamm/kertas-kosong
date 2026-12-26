// Tes alur sertifikat terverifikasi di emulator (kontrak bagian 4.20 sampai 4.22, 8.3, 8.4, 8.10, 8.13; amandemen A-149
// sampai A-158): aksi admin `kelolaKabar.sertifikat*` (termasuk sertifikat tambahan), `sertifikatBuka` dengan gerbang survei yang lengket, halaman
// verifikasi publik lewat rules (tamu tanpa login), pengaturan `program.sertifikat` lewat `kelolaProgram`, dan kaskade
// (keluarProgram, kelolaPendaftar.hapus, hapusAkunSaya, hapusProgram uji dan asli). Data awal disemai langsung (rules mati);
// operasi lewat callable asli. Jalankan lewat `npm run test:emulator`.
import assert from "node:assert/strict";
import { after, before, describe, test } from "node:test";
import { collection, doc, getDoc, getDocs, limit, query, setDoc, Timestamp, where } from "firebase/firestore";
import { buatKlien, tutupKlien } from "./bantu.mjs";
import { fixtureSah, PROYEK, siapkanAlur } from "./bantu-alur-bimbel.mjs";

const S = await import("../lib/bimbel/skema.js");
const M = await import("../lib/bimbel/sertifikat/murni.js");

const HARI = 86_400_000;
const MSG_ADMIN = "Hanya admin yang boleh melakukan ini.";

/** `{code, message, details}` galat sebuah janji (atau null), tanpa akhiran " [status]" dan awalan `functions/`. */
async function galatDari(janji) {
  try {
    await janji;
    return null;
  } catch (e) {
    return { code: String(e.code ?? "").replace(/^functions\//, ""), message: String(e.message ?? "").replace(/ \[\d{3}\]$/, ""), details: e.details };
  }
}
async function galat(janji, code, message) {
  const g = await galatDari(janji);
  assert.ok(g, `seharusnya gagal dengan ${code}`);
  assert.equal(g.code, code, `${g.code}: ${g.message}`);
  if (message !== undefined) assert.equal(g.message, message);
  return g;
}

let alur, admin;
const klienLain = [];
let urutId = 0;
const idBaru = (awalan) => `${awalan}-${++urutId}`;

const T = (ms) => Timestamp.fromMillis(ms);
const tulis = (jalur, data) => alur.seed((db) => setDoc(doc(db, jalur), data));
const gabung = (jalur, data) => alur.seed((db) => setDoc(doc(db, jalur), data, { merge: true }));
const baca = (jalur) => alur.baca(jalur);
const koleksi = (jalur) => alur.bacaKoleksi(jalur);

const PROGRAM = fixtureSah("program", "bimbel lengkap 7 mapel 2 kelas 3 fase").data;
const SEMINAR = fixtureSah("program", "seminar lama dengan kuota besar").data;
const PENDAFTAR = fixtureSah("pendaftar", "peserta dewasa gap year, diterima berkelas").data;
const PENDAFTAR_SEMINAR = fixtureSah("pendaftar", "seminar tanpa foto dan tanpa peran").data;
const SKOR = fixtureSah("skor", "skor biasa").data;
const TEMPLAT = "{n}/KK/AK/2027";
const URL_BERKAS = "https://drive.google.com/file/d/1AbCdEf/view";

/** Program bimbel `uji` terbit dengan sertifikat terbuka, kecuali diubah. Tanpa tanggal berakhir: tanggal fixture suatu hari lewat. */
const semaiProgram = (pid, ubah = {}) =>
  tulis(`program/${pid}`, { ...PROGRAM, status: "terbit", uji: true, berakhir: null, sertifikat: { templatNomor: TEMPLAT, terbuka: true }, ...ubah });
const semaiSeminar = (pid, ubah = {}) => tulis(`program/${pid}`, { ...SEMINAR, status: "terbit", uji: true, ...ubah });

function semaiPendaftar(pid, uid, { peran = "peserta", status = "diterima", kelas = "A", nama = "Siti Aminah", seminar = false, hadir = false } = {}) {
  if (seminar) {
    return tulis(`program/${pid}/pendaftar/${uid}`, {
      ...PENDAFTAR_SEMINAR,
      uid,
      email: `${uid}@contoh.id`,
      programId: pid,
      status,
      data: { ...PENDAFTAR_SEMINAR.data, nama },
      ...(hadir ? { hadir: { waktu: T(Date.now() - HARI), cara: "qr", olehUid: null } } : {}),
    });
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

const butir = (uid, n, ubah = {}) => ({ uid, nomor: S.isiTemplatNomor(TEMPLAT, n), nama: "Siti Aminah", peranLabel: "Peserta", keterangan: "", ...ubah });
const siapkan = (pid, daftar, terbit = "2027-05-03") => admin.panggil("kelolaKabar", { aksi: "sertifikatSiapkan", programId: pid, terbit, daftar });
const tautan = (daftar) => admin.panggil("kelolaKabar", { aksi: "sertifikatTautan", daftar });
const buka = (k, kode) => k.panggil("kelolaKabar", { aksi: "sertifikatBuka", kode });
const kodeDari = (hasil, uid) => hasil.sertifikat.find((s) => s.uid === uid)?.kode;

/** Formulir kabar program yang menjadi syarat sertifikat (A-152), langsung terbit lewat admin. */
async function surveiTerbit(pid, id, sasaran = { peran: ["peserta"], kelas: [] }) {
  await admin.panggil("kelolaKabar", {
    aksi: "simpan",
    programId: pid,
    id,
    judul: "Survei akhir program",
    isi: "Isi survei untuk membuka sertifikat.",
    jenis: "formulir",
    popup: false,
    mulaiMs: Date.now() - HARI,
    sampaiMs: Date.now() + 7 * HARI,
    sasaran,
    formulir: { pertanyaan: [{ id: "puas", label: "Puas?", jenis: "pilihan", wajib: true, opsi: [{ id: "ya", label: "Ya" }, { id: "tidak", label: "Tidak" }] }], syaratSertifikat: true },
  });
  await admin.panggil("kelolaKabar", { aksi: "terbit", programId: pid, id });
}
const jawabSurvei = (k, pid, id) => k.panggil("kelolaKabar", { aksi: "jawab", programId: pid, id, isian: { puas: { pilihan: ["ya"] } } });

/** Tiga dokumen sertifikat ada (sertifikat, verifikasi, berkasSertifikat) per kode. */
const jejak = async (kode) => ({
  sertifikat: (await baca(`sertifikat/${kode}`)) !== undefined,
  verifikasi: (await baca(`verifikasi/${kode}`)) !== undefined,
  berkas: (await baca(`berkasSertifikat/${kode}`)) !== undefined,
});
const SEMUA_ADA = { sertifikat: true, verifikasi: true, berkas: true };
const SEMUA_HILANG = { sertifikat: false, verifikasi: false, berkas: false };

before(async () => {
  alur = await siapkanAlur();
  admin = await alur.akun("srt-admin", { admin: true });
});

after(async () => {
  await tutupKlien(klienLain);
  await alur?.bersihkan();
});

// ---------------------------------------------------------------------------------------------
// Gerbang
// ---------------------------------------------------------------------------------------------

describe("sertifikat: gerbang", () => {
  test("aksi admin ditolak untuk peserta sebelum pemeriksaan masukan; tamu ditolak unauthenticated", async () => {
    const pid = idBaru("srt-gerbang");
    await semaiProgram(pid);
    const p = await alur.akun("srt-gerbang-peserta");
    await semaiPendaftar(pid, p.uid);
    const aksi = [
      { aksi: "sertifikatCalon", programId: pid },
      { aksi: "sertifikatSiapkan", programId: pid, terbit: "2027-05-03", daftar: [butir(p.uid, 1)] },
      { aksi: "sertifikatUbah", kode: "000000000000", nomor: "1", nama: "X", peranLabel: "P", keterangan: "", terbit: "2027-05-03" },
      { aksi: "sertifikatTautan", daftar: [{ kode: "000000000000", url: URL_BERKAS }] },
      { aksi: "sertifikatCabut", kode: "000000000000", alasan: "Alasan cabut." },
      { aksi: "sertifikatDaftar", programId: pid },
      { aksi: "sertifikatSiapkan", programId: pid }, // masukan rusak: tetap ditolak sebagai bukan admin
    ];
    for (const m of aksi) await galat(p.panggil("kelolaKabar", m), "permission-denied", MSG_ADMIN);
    assert.deepEqual(await koleksi("sertifikat").then((x) => x.filter((s) => s.programId === pid)), []);
    const tamu = buatKlien(PROYEK, "srt-tamu", klienLain);
    await galat(tamu.panggil("kelolaKabar", { aksi: "sertifikatBuka", kode: "000000000000" }), "unauthenticated");
    await galat(p.panggil("kelolaKabar", { aksi: "sertifikatBuka", kode: "0000-0000-0000" }), "invalid-argument");
  });
});

// ---------------------------------------------------------------------------------------------
// Alur bimbel lengkap
// ---------------------------------------------------------------------------------------------

describe("sertifikat bimbel: calon, siapkan, tautan, buka, ubah, cabut", () => {
  let pid, peserta, pesertaB, tentor, menunggu, kodeP, kodeB, kodeT;
  before(async () => {
    pid = idBaru("srt-bimbel");
    await semaiProgram(pid, { sertifikat: { templatNomor: TEMPLAT, terbuka: false } });
    peserta = await alur.akun("srt-peserta");
    pesertaB = await alur.akun("srt-peserta-b");
    tentor = await alur.akun("srt-tentor");
    menunggu = await alur.akun("srt-menunggu");
    await semaiPendaftar(pid, peserta.uid, { nama: "Budi Peserta" });
    await semaiPendaftar(pid, pesertaB.uid, { kelas: "B", nama: "Ani Peserta" });
    await semaiPendaftar(pid, tentor.uid, { peran: "tentor", nama: "Tono Tentor" });
    await semaiPendaftar(pid, menunggu.uid, { status: "menunggu", kelas: null, nama: "Menunggu" });
    await tulis(`program/${pid}/skor/${peserta.uid}`, { ...SKOR, uid: peserta.uid, kelas: "A", hadir: 12 });
  });

  test("calon: pendaftar diterima semua peran, hadir peserta dari skor, menunggu tidak ikut", async () => {
    const r = await admin.panggil("kelolaKabar", { aksi: "sertifikatCalon", programId: pid });
    assert.equal(r.jenis, "bimbel");
    assert.equal(r.terpotong, false);
    assert.deepEqual(
      r.calon.map((c) => [c.uid, c.peran, c.kelas, c.hadir, c.layak, c.sertifikatKode]),
      [
        [peserta.uid, "peserta", "A", 12, true, null],
        [pesertaB.uid, "peserta", "B", 0, true, null],
        [tentor.uid, "tentor", null, null, true, null],
      ],
    );
    assert.equal(r.calon[0].nama, "Budi Peserta", "nama dari pendaftar");
    await galat(admin.panggil("kelolaKabar", { aksi: "sertifikatCalon", programId: "tidak-ada" }), "not-found");
  });

  test("siapkan: dibuat untuk yang diterima, dilewati yang bukan anggota; verifikasi tanpa uid", async () => {
    const r = await siapkan(pid, [butir(peserta.uid, 1, { nama: "Budi Peserta", keterangan: "Hadir 12 pertemuan" }), butir(tentor.uid, 2, { nama: "Tono Tentor", peranLabel: "Tentor Penalaran Umum" }), butir(menunggu.uid, 3), butir("uid-tidak-ada", 4)]);
    assert.equal(r.dibuat, 2);
    assert.deepEqual(r.dilewati, [
      { uid: menunggu.uid, alasan: "bukanAnggota" },
      { uid: "uid-tidak-ada", alasan: "bukanAnggota" },
    ]);
    kodeP = kodeDari(r, peserta.uid);
    kodeT = kodeDari(r, tentor.uid);
    for (const k of [kodeP, kodeT]) assert.ok(S.kodeSertifikatValid(k), k);
    assert.notEqual(kodeP, kodeT);
    const s = await baca(`sertifikat/${kodeP}`);
    assert.deepEqual(S.periksaBentukDokumen("sertifikat", s, kodeP), []);
    assert.equal(s.uid, peserta.uid);
    assert.equal(s.programId, pid);
    assert.equal(s.judulProgram, PROGRAM.judul);
    assert.equal(s.periode, M.periodeProgram(PROGRAM));
    assert.ok(s.periode.includes(" sampai "), s.periode);
    assert.deepEqual([s.peran, s.kelas, s.nomor, s.status, s.adaBerkas, s.syaratTerpenuhi], ["peserta", "A", "001/KK/AK/2027", "aktif", false, null]);
    assert.equal((await baca(`sertifikat/${kodeT}`)).kelas, null);
    const v = await baca(`verifikasi/${kodeP}`);
    assert.deepEqual(S.periksaBentukDokumen("verifikasi", v, kodeP), []);
    assert.equal("uid" in v, false);
    assert.deepEqual([v.nama, v.nomor, v.status, v.keterangan], ["Budi Peserta", "001/KK/AK/2027", "aktif", "Hadir 12 pertemuan"]);
    assert.equal(await baca(`berkasSertifikat/${kodeP}`), undefined);
  });

  test("siapkan ulang: sudahAda dan nomorDipakai; calon menunjukkan kodenya", async () => {
    const r = await siapkan(pid, [butir(peserta.uid, 9), butir(pesertaB.uid, 1)]);
    assert.equal(r.dibuat, 0);
    assert.deepEqual(r.dilewati, [
      { uid: peserta.uid, alasan: "sudahAda" },
      { uid: pesertaB.uid, alasan: "nomorDipakai" },
    ]);
    const b = await siapkan(pid, [butir(pesertaB.uid, 3, { nama: "Ani Peserta" })]);
    kodeB = kodeDari(b, pesertaB.uid);
    const calon = await admin.panggil("kelolaKabar", { aksi: "sertifikatCalon", programId: pid });
    assert.equal(calon.calon.find((c) => c.uid === peserta.uid).sertifikatKode, kodeP);
  });

  test("program draf dan program yang sedang dihapus ditolak", async () => {
    const draf = idBaru("srt-draf");
    await semaiProgram(draf, { status: "draf" });
    await semaiPendaftar(draf, peserta.uid);
    await galat(siapkan(draf, [butir(peserta.uid, 1)]), "failed-precondition", M.GALAT_PROGRAM_DRAF);
    const dihapus = idBaru("srt-dihapus");
    await semaiProgram(dihapus, { status: "dihapus" });
    await galat(siapkan(dihapus, [butir(peserta.uid, 1)]), "failed-precondition", "Program sedang dihapus.");
    await galat(siapkan("tidak-ada", [butir(peserta.uid, 1)]), "not-found");
  });

  test("klien: pemilik membaca miliknya lewat kueri sertifikatSaya; orang lain dan berkas ditolak", async () => {
    const milik = await getDocs(query(collection(peserta.db, "sertifikat"), where("uid", "==", peserta.uid), limit(S.BATAS.limitSertifikatSaya)));
    assert.deepEqual(
      milik.docs.map((d) => d.id),
      [kodeP],
    );
    await assert.rejects(getDoc(doc(peserta.db, `sertifikat/${kodeT}`)));
    await assert.rejects(getDocs(query(collection(peserta.db, "sertifikat"), where("programId", "==", pid), limit(50))));
    await assert.rejects(getDoc(doc(peserta.db, `berkasSertifikat/${kodeP}`)));
    await assert.rejects(getDoc(doc(admin.db, `berkasSertifikat/${kodeP}`)), "admin pun tidak membaca tautan berkas langsung");
    assert.equal((await getDoc(doc(admin.db, `sertifikat/${kodeP}`))).data().uid, peserta.uid);
  });

  test("buka: belum terbuka, lalu belum ada berkas, lalu terbuka tanpa survei", async () => {
    let g = await galat(buka(peserta, kodeP), "failed-precondition", M.GALAT_BELUM_TERBUKA);
    assert.deepEqual(g.details, { alasan: "belumTerbuka" });
    // Sakelar lewat kelolaProgram.simpan (hanya kunci sertifikat).
    await admin.panggil("kelolaProgram", { aksi: "simpan", programId: pid, perubahan: { sertifikat: { templatNomor: TEMPLAT, terbuka: true } } });
    assert.deepEqual((await baca(`program/${pid}`)).sertifikat, { templatNomor: TEMPLAT, terbuka: true });
    g = await galat(buka(peserta, kodeP), "failed-precondition", M.GALAT_BELUM_ADA_BERKAS);
    assert.deepEqual(g.details, { alasan: "belumAdaBerkas" });
    const t = await tautan([
      { kode: kodeP, url: URL_BERKAS },
      { kode: kodeT, url: "https://contoh.id/tentor.pdf" },
      { kode: "ZZZZZZZZZZZZ", url: URL_BERKAS },
    ]);
    assert.deepEqual(t, { disimpan: 2, dilewati: [{ kode: "ZZZZZZZZZZZZ", alasan: "tidakAda" }] });
    assert.equal((await baca(`sertifikat/${kodeP}`)).adaBerkas, true);
    assert.equal((await baca(`berkasSertifikat/${kodeP}`)).url, URL_BERKAS);
    // Belum ada formulir syarat: terbuka, dan syaratTerpenuhi tercatat. pesertaB belum punya berkas.
    await galat(buka(pesertaB, kodeB), "failed-precondition", M.GALAT_BELUM_ADA_BERKAS);
    assert.deepEqual(await buka(tentor, kodeT), { url: "https://contoh.id/tentor.pdf" });
    assert.ok((await baca(`sertifikat/${kodeT}`)).syaratTerpenuhi, "lolos gerbang tercatat");
  });

  test("buka: kode orang lain dan kode yang tidak ada mendapat galat yang sama", async () => {
    const a = await galat(buka(peserta, kodeT), "permission-denied", M.GALAT_SERTIFIKAT_TIDAK_ADA);
    const b = await galat(buka(peserta, "ZZZZZZZZZZZZ"), "permission-denied", M.GALAT_SERTIFIKAT_TIDAK_ADA);
    assert.deepEqual([a.details, b.details], [undefined, undefined]);
    await galat(buka(admin, kodeP), "permission-denied", M.GALAT_SERTIFIKAT_TIDAK_ADA);
    assert.equal((await baca(`sertifikat/${kodeT}`)).uid, tentor.uid, "tidak menulis apa pun");
  });

  test("survei wajib: terkunci sampai dijawab, lalu lengket walau ada survei baru", async () => {
    await surveiTerbit(pid, "survei-akhir");
    const g = await galat(buka(peserta, kodeP), "failed-precondition", M.GALAT_SURVEI);
    assert.deepEqual(g.details, { alasan: "survei", kabar: ["survei-akhir"] });
    assert.equal((await baca(`sertifikat/${kodeP}`)).syaratTerpenuhi, null);
    await jawabSurvei(peserta, pid, "survei-akhir");
    assert.deepEqual(await buka(peserta, kodeP), { url: URL_BERKAS });
    const lolos = (await baca(`sertifikat/${kodeP}`)).syaratTerpenuhi;
    assert.ok(lolos);
    // Survei baru setelah lolos: tetap terbuka (lengket) dan stempel tidak berubah.
    await surveiTerbit(pid, "survei-susulan");
    assert.deepEqual(await buka(peserta, kodeP), { url: URL_BERKAS });
    assert.equal((await baca(`sertifikat/${kodeP}`)).syaratTerpenuhi.toMillis(), lolos.toMillis());
    // Tentor tidak disasar survei peserta: tetap terbuka.
    assert.deepEqual(await buka(tentor, kodeT), { url: "https://contoh.id/tentor.pdf" });
    // Peserta kelas B: belum menjawab dua survei.
    await tautan([{ kode: kodeB, url: URL_BERKAS }]);
    const gB = await galat(buka(pesertaB, kodeB), "failed-precondition", M.GALAT_SURVEI);
    assert.deepEqual(gB.details.kabar, ["survei-akhir", "survei-susulan"]);
  });

  test("buka: pendaftaran yang tidak lagi diterima tidak ditahan survei, dan lolosnya tidak dicatat (A-203)", async () => {
    const pid = idBaru("srt-tak-diterima");
    await semaiProgram(pid);
    const k = await alur.akun("srt-tak-diterima-1");
    await semaiPendaftar(pid, k.uid);
    const kode = kodeDari(await siapkan(pid, [butir(k.uid, 1)]), k.uid);
    await tautan([{ kode, url: URL_BERKAS }]);
    await surveiTerbit(pid, "survei-akhir");
    const ditahan = { alasan: "survei", kabar: ["survei-akhir"] };
    assert.deepEqual((await galat(buka(k, kode), "failed-precondition", M.GALAT_SURVEI)).details, ditahan);

    // Surveinya hanya bisa diisi anggota yang diterima, jadi tidak boleh menahan sertifikat yang belum dicabut.
    for (const status of ["menunggu", "ditolak"]) {
      await gabung(`program/${pid}/pendaftar/${k.uid}`, { status });
      assert.equal((await galatDari(jawabSurvei(k, pid, "survei-akhir")))?.code, "permission-denied", status);
      assert.deepEqual(await buka(k, kode), { url: URL_BERKAS }, status);
      assert.equal((await baca(`sertifikat/${kode}`)).syaratTerpenuhi, null, `${status}: belum mengisi survei, jadi tidak dicatat lolos`);
    }

    // Diterima lagi: surveinya diminta lagi.
    await gabung(`program/${pid}/pendaftar/${k.uid}`, { status: "diterima" });
    assert.deepEqual((await galat(buka(k, kode), "failed-precondition", M.GALAT_SURVEI)).details, ditahan);
    await jawabSurvei(k, pid, "survei-akhir");
    assert.deepEqual(await buka(k, kode), { url: URL_BERKAS });
    assert.ok((await baca(`sertifikat/${kode}`)).syaratTerpenuhi);
  });

  test("ubah: tidak berubah, berubah (verifikasi ikut), dan nomor yang dipakai", async () => {
    const isi = { nomor: "001/KK/AK/2027", nama: "Budi Peserta", peranLabel: "Peserta", keterangan: "Hadir 12 pertemuan", terbit: "2027-05-03" };
    assert.deepEqual(await admin.panggil("kelolaKabar", { aksi: "sertifikatUbah", kode: kodeP, ...isi }), { diubah: false });
    assert.deepEqual(await admin.panggil("kelolaKabar", { aksi: "sertifikatUbah", kode: kodeP, ...isi, nama: "Budi Santoso" }), { diubah: true });
    assert.equal((await baca(`verifikasi/${kodeP}`)).nama, "Budi Santoso");
    assert.equal((await baca(`sertifikat/${kodeP}`)).nama, "Budi Santoso");
    await galat(admin.panggil("kelolaKabar", { aksi: "sertifikatUbah", kode: kodeP, ...isi, nomor: "002/KK/AK/2027" }), "already-exists", M.GALAT_NOMOR_DIPAKAI);
    // Huruf besar kecil dan spasi tidak membedakan nomor (A-203), kecuali pada nomor miliknya sendiri.
    await galat(admin.panggil("kelolaKabar", { aksi: "sertifikatUbah", kode: kodeP, ...isi, nomor: "002/kk/ak/ 2027" }), "already-exists", M.GALAT_NOMOR_DIPAKAI);
    assert.deepEqual(await admin.panggil("kelolaKabar", { aksi: "sertifikatUbah", kode: kodeP, ...isi, nama: "Budi Santoso", nomor: "001/kk/AK/2027" }), { diubah: true });
    assert.deepEqual(await admin.panggil("kelolaKabar", { aksi: "sertifikatUbah", kode: kodeP, ...isi, nama: "Budi Santoso" }), { diubah: true });
    await galat(admin.panggil("kelolaKabar", { aksi: "sertifikatUbah", kode: kodeP, ...isi, nama: "   " }), "invalid-argument");
    await galat(admin.panggil("kelolaKabar", { aksi: "sertifikatUbah", kode: "ZZZZZZZZZZZZ", ...isi }), "not-found", M.GALAT_SERTIFIKAT_TIDAK_ADA);
  });

  test("halaman verifikasi: tamu membaca lewat kode tanpa login; list dan sertifikat ditolak", async () => {
    const tamu = buatKlien(PROYEK, "srt-tamu-verifikasi", klienLain);
    const v = await getDoc(doc(tamu.db, `verifikasi/${kodeP}`));
    assert.equal(v.data().status, "aktif");
    assert.equal(v.data().nama, "Budi Santoso");
    assert.equal((await getDoc(doc(tamu.db, "verifikasi/ZZZZZZZZZZZZ"))).exists(), false);
    await assert.rejects(getDocs(query(collection(tamu.db, "verifikasi"), limit(1))));
    await assert.rejects(getDoc(doc(tamu.db, `sertifikat/${kodeP}`)));
    await assert.rejects(getDoc(doc(tamu.db, `berkasSertifikat/${kodeP}`)));
  });

  test("cabut: verifikasi menunjukkan dicabut tanpa alasan; buka, ubah, dan tautan ditolak; idempoten", async () => {
    assert.deepEqual(await admin.panggil("kelolaKabar", { aksi: "sertifikatCabut", kode: kodeT, alasan: "Nama tertulis salah." }), { status: "dicabut" });
    const s = await baca(`sertifikat/${kodeT}`);
    assert.deepEqual([s.status, s.alasanCabut], ["dicabut", "Nama tertulis salah."]);
    assert.ok(s.dicabutPada);
    const tamu = buatKlien(PROYEK, "srt-tamu-cabut", klienLain);
    const v = (await getDoc(doc(tamu.db, `verifikasi/${kodeT}`))).data();
    assert.equal(v.status, "dicabut");
    assert.equal(v.dicabutPada.toMillis(), s.dicabutPada.toMillis());
    assert.equal("alasanCabut" in v, false);
    const g = await galat(buka(tentor, kodeT), "failed-precondition", M.GALAT_DICABUT);
    assert.deepEqual(g.details, { alasan: "dicabut" });
    const isi = { nomor: s.nomor, nama: "Lain", peranLabel: s.peranLabel, keterangan: "", terbit: s.terbit };
    await galat(admin.panggil("kelolaKabar", { aksi: "sertifikatUbah", kode: kodeT, ...isi }), "failed-precondition", M.GALAT_UBAH_DICABUT);
    assert.deepEqual(await tautan([{ kode: kodeT, url: null }]), { disimpan: 0, dilewati: [{ kode: kodeT, alasan: "dicabut" }] });
    assert.deepEqual(await admin.panggil("kelolaKabar", { aksi: "sertifikatCabut", kode: kodeT, alasan: "Alasan lain lagi." }), { status: "dicabut" });
    assert.equal((await baca(`sertifikat/${kodeT}`)).alasanCabut, "Nama tertulis salah.", "cabut ulang tidak menulis");
    await galat(admin.panggil("kelolaKabar", { aksi: "sertifikatCabut", kode: "ZZZZZZZZZZZZ", alasan: "Tidak ada." }), "not-found", M.GALAT_SERTIFIKAT_TIDAK_ADA);
    // Nomor yang dicabut tetap terpakai; tentor bisa mendapat sertifikat baru dengan nomor lain.
    const r = await siapkan(pid, [butir(tentor.uid, 2)]);
    assert.deepEqual(r.dilewati, [{ uid: tentor.uid, alasan: "nomorDipakai" }]);
    const baru = await siapkan(pid, [butir(tentor.uid, 4, { nama: "Tono Tentor", peranLabel: "Tentor" })]);
    assert.equal(baru.dibuat, 1);
  });

  test("daftar: semua sertifikat program dengan tautan, urut nomor", async () => {
    const r = await admin.panggil("kelolaKabar", { aksi: "sertifikatDaftar", programId: pid });
    assert.equal(r.terpotong, false);
    assert.deepEqual(
      r.sertifikat.map((s) => [s.nomor, s.status, s.url !== null, s.syaratTerpenuhi]),
      [
        ["001/KK/AK/2027", "aktif", true, true],
        ["002/KK/AK/2027", "dicabut", true, true],
        ["003/KK/AK/2027", "aktif", true, false],
        ["004/KK/AK/2027", "aktif", false, false],
      ],
    );
    const p = r.sertifikat[0];
    assert.equal(p.url, URL_BERKAS);
    assert.equal(p.kode, kodeP);
    assert.equal(r.sertifikat[1].alasanCabut, "Nama tertulis salah.");
    assert.equal(typeof r.sertifikat[1].dicabutMs, "number");
    assert.deepEqual(S.periksaKeluaran("kelolaKabar", r, "sertifikatDaftar"), []);
  });

  test("tautan null menghapus berkas dan adaBerkas", async () => {
    assert.deepEqual(await tautan([{ kode: kodeB, url: null }]), { disimpan: 1, dilewati: [] });
    assert.equal(await baca(`berkasSertifikat/${kodeB}`), undefined);
    assert.equal((await baca(`sertifikat/${kodeB}`)).adaBerkas, false);
  });
});

// ---------------------------------------------------------------------------------------------
// Pengaturan program
// ---------------------------------------------------------------------------------------------

describe("program.sertifikat lewat kelolaProgram", () => {
  test("program selesai: pengaturan sertifikat tetap bisa diubah, judul tidak; templat salah ditolak; salinan mulai tanpa templat (A-210)", async () => {
    const pid = idBaru("srt-selesai");
    const { sertifikat: _, ...tanpaSertifikat } = { ...PROGRAM, status: "selesai", uji: false };
    await tulis(`program/${pid}`, tanpaSertifikat);
    const r = await admin.panggil("kelolaProgram", { aksi: "simpan", programId: pid, perubahan: { sertifikat: { templatNomor: TEMPLAT, terbuka: true } } });
    assert.equal(r.programId, pid);
    const p = await baca(`program/${pid}`);
    assert.deepEqual(p.sertifikat, { templatNomor: TEMPLAT, terbuka: true });
    assert.equal(p.status, "selesai");
    await galat(
      admin.panggil("kelolaProgram", { aksi: "simpan", programId: pid, perubahan: { sertifikat: { templatNomor: TEMPLAT, terbuka: false }, judul: "Judul baru" } }),
      "failed-precondition",
      "Program yang sudah selesai tidak bisa diubah.",
    );
    const g = await galatDari(admin.panggil("kelolaProgram", { aksi: "simpan", programId: pid, perubahan: { sertifikat: { templatNomor: "KK/2027", terbuka: true } } }));
    assert.equal(g.code, "invalid-argument");
    const salin = await admin.panggil("kelolaProgram", { aksi: "salin", sumberId: pid, judul: "Salinan bersertifikat", mulaiFase1Baru: "2028-03-06", uji: true });
    assert.equal("sertifikat" in (await baca(`program/${salin.programId}`)), false, "nomornya memuat angkatan dan tahun program lama");
  });
});

// ---------------------------------------------------------------------------------------------
// Seminar
// ---------------------------------------------------------------------------------------------

describe("sertifikat seminar: hanya yang hadir", () => {
  test("calon layak hanya yang hadir; siapkan melewati yang belum hadir", async () => {
    const pid = idBaru("srt-seminar");
    await semaiSeminar(pid, { sertifikat: { templatNomor: "SEM-{n}", terbuka: true } });
    const hadir = await alur.akun("srt-sem-hadir");
    const absen = await alur.akun("srt-sem-absen");
    await semaiPendaftar(pid, hadir.uid, { seminar: true, hadir: true, nama: "Hadir" });
    await semaiPendaftar(pid, absen.uid, { seminar: true, nama: "Absen" });
    const c = await admin.panggil("kelolaKabar", { aksi: "sertifikatCalon", programId: pid });
    assert.equal(c.jenis, "seminar");
    assert.deepEqual(
      Object.fromEntries(c.calon.map((x) => [x.uid, [x.hadir, x.layak]])),
      { [hadir.uid]: [1, true], [absen.uid]: [0, false] },
    );
    const r = await siapkan(pid, [butir(hadir.uid, 1, { nomor: "SEM-001" }), butir(absen.uid, 2, { nomor: "SEM-002" })]);
    assert.equal(r.dibuat, 1);
    assert.deepEqual(r.dilewati, [{ uid: absen.uid, alasan: "belumHadir" }]);
    const kode = kodeDari(r, hadir.uid);
    const s = await baca(`sertifikat/${kode}`);
    assert.deepEqual([s.peran, s.kelas, s.periode], ["peserta", null, M.periodeProgram(SEMINAR)]);
  });

  test("survei wajib hanya menahan yang tercatat hadir: catatan hadirnya dihapus, sertifikatnya terbuka tanpa dicatat lolos survei (A-217)", async () => {
    const pid = idBaru("srt-sem-survei");
    await semaiSeminar(pid, { sertifikat: { templatNomor: "SEM-{n}", terbuka: true } });
    const k = await alur.akun("srt-sem-survei-1");
    await semaiPendaftar(pid, k.uid, { seminar: true, hadir: true });
    const kode = kodeDari(await siapkan(pid, [butir(k.uid, 1, { nomor: "SEM-101" })]), k.uid);
    await tautan([{ kode, url: URL_BERKAS }]);
    await surveiTerbit(pid, "survei-seminar", { peran: [], kelas: [] });
    const ditahan = { alasan: "survei", kabar: ["survei-seminar"] };
    assert.deepEqual((await galat(buka(k, kode), "failed-precondition", M.GALAT_SURVEI)).details, ditahan);

    // Tanpa catatan hadir surveinya tidak bisa diisi, jadi tidak boleh menahan sertifikat yang sudah disiapkan.
    await gabung(`program/${pid}/pendaftar/${k.uid}`, { hadir: null });
    assert.deepEqual(await buka(k, kode), { url: URL_BERKAS });
    assert.equal((await baca(`sertifikat/${kode}`)).syaratTerpenuhi, null, "belum mengisi survei, jadi tidak dicatat lolos");

    // Tercatat hadir lagi: surveinya diminta lagi.
    await gabung(`program/${pid}/pendaftar/${k.uid}`, { hadir: { waktu: T(Date.now()), cara: "manual", olehUid: admin.uid } });
    assert.deepEqual((await galat(buka(k, kode), "failed-precondition", M.GALAT_SURVEI)).details, ditahan);
    await jawabSurvei(k, pid, "survei-seminar");
    assert.deepEqual(await buka(k, kode), { url: URL_BERKAS });
    assert.ok((await baca(`sertifikat/${kode}`)).syaratTerpenuhi);
  });
});

// ---------------------------------------------------------------------------------------------
// Kaskade
// ---------------------------------------------------------------------------------------------

describe("sertifikat: kaskade", () => {
  /** Program dengan satu sertifikat aktif bertautan untuk `k` (dan satu milik orang lain). */
  async function programBersertifikat(awalan, k, ubah = {}) {
    const pid = idBaru(awalan);
    await semaiProgram(pid, { jumlahPendaftar: 2, ...ubah });
    const lain = await alur.akun(`${awalan}-lain`);
    await semaiPendaftar(pid, k.uid);
    await semaiPendaftar(pid, lain.uid, { nama: "Orang Lain" });
    const r = await siapkan(pid, [butir(k.uid, 1), butir(lain.uid, 2)]);
    const kode = kodeDari(r, k.uid);
    const kodeLain = kodeDari(r, lain.uid);
    await tautan([
      { kode, url: URL_BERKAS },
      { kode: kodeLain, url: URL_BERKAS },
    ]);
    assert.deepEqual(await jejak(kode), SEMUA_ADA);
    return { pid, kode, kodeLain, lain };
  }

  test("keluarProgram menghapus sertifikat program itu saja", async () => {
    const k = await alur.akun("srt-keluar");
    const a = await programBersertifikat("srt-keluar-a", k);
    const b = await programBersertifikat("srt-keluar-b", k);
    assert.deepEqual(await k.panggil("keluarProgram", { programId: a.pid }), { keluar: true });
    assert.deepEqual(await jejak(a.kode), SEMUA_HILANG);
    assert.deepEqual(await jejak(a.kodeLain), SEMUA_ADA, "sertifikat orang lain tetap");
    assert.deepEqual(await jejak(b.kode), SEMUA_ADA, "sertifikat program lain tetap");
  });

  test("kelolaPendaftar.hapus menghapus sertifikat orang itu di program itu", async () => {
    const k = await alur.akun("srt-hapus-pendaftar");
    const a = await programBersertifikat("srt-hapus-pendaftar", k);
    assert.deepEqual(await admin.panggil("kelolaPendaftar", { aksi: "hapus", programId: a.pid, uid: k.uid }), { dihapus: true });
    assert.deepEqual(await jejak(a.kode), SEMUA_HILANG);
    assert.deepEqual(await jejak(a.kodeLain), SEMUA_ADA);
  });

  test("hapusAkunSaya menghapus semua sertifikat akun, termasuk program yang sudah dihapus", async () => {
    const k = await alur.akun("srt-hapus-akun");
    const a = await programBersertifikat("srt-hapus-akun-a", k);
    const b = await programBersertifikat("srt-hapus-akun-b", k);
    // Sertifikat yatim: programnya sudah tidak ada.
    const yatim = "YT0000000001";
    await tulis(`sertifikat/${yatim}`, { ...(await baca(`sertifikat/${a.kode}`)), programId: "program-sudah-hilang", nomor: "999/KK" });
    await tulis(`verifikasi/${yatim}`, await baca(`verifikasi/${a.kode}`));
    assert.deepEqual(await k.panggil("hapusAkunSaya", {}), { dihapus: true });
    for (const kode of [a.kode, b.kode, yatim]) assert.deepEqual(await jejak(kode), SEMUA_HILANG, kode);
    assert.deepEqual(await jejak(a.kodeLain), SEMUA_ADA);
    assert.deepEqual(await jejak(b.kodeLain), SEMUA_ADA);
  });

  test("batalDaftarProgram tidak menyentuh sertifikat", async () => {
    // Sertifikat milik orang yang pendaftarannya sudah tidak diterima (mis. disemai dari masa lalu) tetap ada.
    const k = await alur.akun("srt-batal");
    const a = await programBersertifikat("srt-batal", k);
    await gabung(`program/${a.pid}/pendaftar/${k.uid}`, { status: "menunggu", kelas: null });
    assert.deepEqual(await k.panggil("batalDaftarProgram", { programId: a.pid }), { dibatalkan: true });
    assert.equal(await baca(`program/${a.pid}/pendaftar/${k.uid}`), undefined, "pendaftarannya benar-benar dibatalkan");
    assert.deepEqual(await jejak(a.kode), SEMUA_ADA);
  });

  test("hapusProgram uji menghapus sertifikat program; pratinjau menyebutnya", async () => {
    const k = await alur.akun("srt-uji");
    const a = await programBersertifikat("srt-uji", k);
    const pr = await admin.panggil("kelolaProgram", { aksi: "pratinjauHapus", programId: a.pid });
    assert.deepEqual(pr.sertifikat, { jumlah: 2, ikutDihapus: true });
    const r = await admin.panggil("hapusProgram", { programId: a.pid, konfirmasi: PROGRAM.judul });
    assert.equal(r.dihapus, true);
    for (const kode of [a.kode, a.kodeLain]) assert.deepEqual(await jejak(kode), SEMUA_HILANG, kode);
  });

  test("hapusProgram asli mempertahankan sertifikat; pemegang tetap bisa membuka dan verifikasi tetap sah", async () => {
    const k = await alur.akun("srt-asli");
    const a = await programBersertifikat("srt-asli", k, { uji: false });
    await surveiTerbit(a.pid, "survei-asli");
    await galat(buka(k, a.kode), "failed-precondition", M.GALAT_SURVEI);
    await gabung(`program/${a.pid}`, { status: "selesai", dataDihapus: T(Date.now() - HARI), berakhir: T(Date.now() - 800 * HARI) });
    const pr = await admin.panggil("kelolaProgram", { aksi: "pratinjauHapus", programId: a.pid });
    assert.deepEqual(pr.sertifikat, { jumlah: 2, ikutDihapus: false });
    const r = await admin.panggil("hapusProgram", { programId: a.pid, konfirmasi: PROGRAM.judul });
    assert.equal(r.dihapus, true);
    assert.equal(await baca(`program/${a.pid}`), undefined);
    for (const kode of [a.kode, a.kodeLain]) assert.deepEqual(await jejak(kode), SEMUA_ADA, kode);
    // Program hilang: dianggap terbuka dan gerbang survei dilewati.
    assert.deepEqual(await buka(k, a.kode), { url: URL_BERKAS });
    const tamu = buatKlien(PROYEK, "srt-tamu-asli", klienLain);
    assert.equal((await getDoc(doc(tamu.db, `verifikasi/${a.kode}`))).data().judulProgram, PROGRAM.judul);
    // Daftar admin tetap bisa untuk program yang sudah dihapus.
    const d = await admin.panggil("kelolaKabar", { aksi: "sertifikatDaftar", programId: a.pid });
    assert.equal(d.sertifikat.length, 2);
  });
});

// ---------------------------------------------------------------------------------------------
// Sertifikat tambahan (A-156 sampai A-158)
// ---------------------------------------------------------------------------------------------

describe("sertifikat tambahan: orang yang tidak terdaftar", () => {
  const tambahan = (pid, ubah = {}) =>
    admin.panggil("kelolaKabar", {
      aksi: "sertifikatTambahan",
      programId: pid,
      terbit: "2027-05-03",
      nomor: "045/KK/AK/2027",
      nama: "Dr. Andi Pratama",
      peranLabel: "Pemateri",
      keterangan: "Pemateri Strategi UTBK",
      uid: null,
      setujuTampil: true,
      ...ubah,
    });
  const milikSaya = async (k) =>
    (await getDocs(query(collection(k.db, "sertifikat"), where("uid", "==", k.uid), limit(50)))).docs.map((d) => d.id).sort();

  test("aksi tambahan, sambung, dan hapus hanya untuk admin", async () => {
    const pid = idBaru("srt-tb-gerbang");
    await semaiProgram(pid);
    const p = await alur.akun("srt-tb-gerbang-peserta");
    const aksi = [
      { aksi: "sertifikatTambahan", programId: pid, terbit: "2027-05-03", nomor: "1", nama: "X", peranLabel: "MC", keterangan: "", uid: null, setujuTampil: true },
      { aksi: "sertifikatSambung", kode: "000000000000", uid: p.uid },
      { aksi: "sertifikatHapus", kode: "000000000000" },
    ];
    for (const m of aksi) await galat(p.panggil("kelolaKabar", m), "permission-denied", MSG_ADMIN);
  });

  test("tanpa akun: dibuat tanpa peran dan survei, ikut daftar, verifikasi publik, hanya admin yang membaca sertifikatnya", async () => {
    const pid = idBaru("srt-tb-tanpa-akun");
    await semaiSeminar(pid, { sertifikat: { templatNomor: "{n}/KK/AK/2027", terbuka: true } });
    const r = await tambahan(pid);
    assert.equal(r.nomor, "045/KK/AK/2027");
    assert.ok(S.kodeSertifikatValid(r.kode));
    const s = await baca(`sertifikat/${r.kode}`);
    assert.deepEqual([s.uid, s.peran, s.kelas, s.tambahan, s.status, s.adaBerkas], [null, null, null, true, "aktif", false]);
    assert.ok(s.persetujuanTampil, "persetujuan nama tampil dicatat");
    assert.equal(s.periode, M.periodeProgram(SEMINAR));
    assert.deepEqual(S.periksaBentukDokumen("sertifikat", s, r.kode), []);
    const tamu = buatKlien(PROYEK, "srt-tb-tamu", klienLain);
    const v = (await getDoc(doc(tamu.db, `verifikasi/${r.kode}`))).data();
    assert.deepEqual([v.nama, v.peranLabel, v.status], ["Dr. Andi Pratama", "Pemateri", "aktif"]);
    const orang = await alur.akun("srt-tb-orang");
    assert.equal((await galatDari(getDoc(doc(orang.db, `sertifikat/${r.kode}`))))?.code, "permission-denied");
    const d = await admin.panggil("kelolaKabar", { aksi: "sertifikatDaftar", programId: pid });
    const baris = d.sertifikat.find((x) => x.kode === r.kode);
    assert.deepEqual([baris.uid, baris.peran, baris.kelas, baris.tambahan, baris.peranLabel], [null, null, null, true, "Pemateri"]);
    // Tautan, ubah, dan cabut memakai aksi yang sama dengan sertifikat anggota.
    assert.deepEqual(await tautan([{ kode: r.kode, url: URL_BERKAS }]), { disimpan: 1, dilewati: [] });
    const ubah = await admin.panggil("kelolaKabar", { aksi: "sertifikatUbah", kode: r.kode, nomor: "045/KK/AK/2027", nama: "Dr. Andi Pratama, M.Pd.", peranLabel: "Narasumber", keterangan: "", terbit: "2027-05-03" });
    assert.deepEqual(ubah, { diubah: true });
    assert.equal((await baca(`verifikasi/${r.kode}`)).peranLabel, "Narasumber");
    assert.deepEqual(S.periksaBentukDokumen("sertifikat", await baca(`sertifikat/${r.kode}`), r.kode), []);
  });

  test("ditolak: program draf, nomor sudah dipakai, akun tidak ada, persetujuan tidak dicentang", async () => {
    const draf = idBaru("srt-tb-draf");
    await semaiProgram(draf, { status: "draf" });
    await galat(tambahan(draf), "failed-precondition", M.GALAT_PROGRAM_DRAF);
    const pid = idBaru("srt-tb-tolak");
    await semaiProgram(pid);
    const p = await alur.akun("srt-tb-tolak-peserta");
    await semaiPendaftar(pid, p.uid);
    await siapkan(pid, [butir(p.uid, 1)]);
    await galat(tambahan(pid, { nomor: S.isiTemplatNomor(TEMPLAT, 1) }), "already-exists", M.GALAT_NOMOR_DIPAKAI);
    await tambahan(pid);
    await galat(tambahan(pid, { nama: "Orang lain" }), "already-exists", M.GALAT_NOMOR_DIPAKAI);
    await galat(tambahan(pid, { nomor: "045/kk/ak/2027", nama: "Orang lain" }), "already-exists", M.GALAT_NOMOR_DIPAKAI);
    await galat(tambahan(pid, { nomor: "049/KK/AK/2027", peranLabel: "  " }), "invalid-argument");
    await galat(tambahan(pid, { nomor: "047/KK/AK/2027", uid: "uid-tanpa-profil" }), "not-found", M.GALAT_AKUN_TIDAK_ADA);
    const g = await galat(tambahan(pid, { nomor: "048/KK/AK/2027", setujuTampil: false }), "invalid-argument");
    assert.match(g.message, /setuju namanya tampil/);
    // Nomor tambahan ikut dilewati `sertifikatSiapkan` (nomor unik per program).
    const lain = await alur.akun("srt-tb-tolak-lain");
    await semaiPendaftar(pid, lain.uid, { nama: "Lain" });
    const r = await siapkan(pid, [butir(lain.uid, 2, { nomor: "045/KK/AK/2027" })]);
    assert.deepEqual(r.dilewati, [{ uid: lain.uid, alasan: "nomorDipakai" }]);
  });

  test("tersambung ke akun: muncul di sertifikat saya, buka tanpa survei, tidak mengunci sertifikat anggota", async () => {
    const pid = idBaru("srt-tb-sambung");
    await semaiProgram(pid, { jumlahPendaftar: 1 });
    const k = await alur.akun("srt-tb-sambung");
    // Orang yang sama juga peserta: survei peserta wajib, tetapi sertifikat tambahannya tidak dikunci survei.
    await semaiPendaftar(pid, k.uid);
    await surveiTerbit(pid, "survei-tb", { peran: [], kelas: [] });
    const r = await tambahan(pid, { uid: k.uid, peranLabel: "Panitia" });
    assert.deepEqual(await milikSaya(k), [r.kode]);
    await galat(buka(k, r.kode), "failed-precondition", M.GALAT_BELUM_ADA_BERKAS);
    await tautan([{ kode: r.kode, url: URL_BERKAS }]);
    assert.deepEqual(await buka(k, r.kode), { url: URL_BERKAS });
    assert.equal((await baca(`sertifikat/${r.kode}`)).syaratTerpenuhi, null, "tambahan tidak dicap lolos survei");
    // Sakelar program tetap berlaku.
    await gabung(`program/${pid}`, { sertifikat: { templatNomor: TEMPLAT, terbuka: false } });
    await galat(buka(k, r.kode), "failed-precondition", M.GALAT_BELUM_TERBUKA);
    await gabung(`program/${pid}`, { sertifikat: { templatNomor: TEMPLAT, terbuka: true } });
    // Calon anggota tidak terkunci oleh sertifikat tambahan; sertifikat anggotanya tetap terkena survei.
    const c = await admin.panggil("kelolaKabar", { aksi: "sertifikatCalon", programId: pid });
    assert.equal(c.calon.find((x) => x.uid === k.uid).sertifikatKode, null);
    const s = await siapkan(pid, [butir(k.uid, 1)]);
    assert.equal(s.dibuat, 1);
    const kodeAnggota = kodeDari(s, k.uid);
    await tautan([{ kode: kodeAnggota, url: URL_BERKAS }]);
    await galat(buka(k, kodeAnggota), "failed-precondition", M.GALAT_SURVEI);
    assert.deepEqual(await milikSaya(k), [kodeAnggota, r.kode].sort());
    // Orang lain tidak bisa membukanya.
    const orang = await alur.akun("srt-tb-sambung-orang");
    await galat(buka(orang, r.kode), "permission-denied", M.GALAT_SERTIFIKAT_TIDAK_ADA);
  });

  test("sambung dan putus: hanya sertifikat tambahan, akun harus ada", async () => {
    const pid = idBaru("srt-tb-putus");
    await semaiProgram(pid);
    const k = await alur.akun("srt-tb-putus");
    const r = await tambahan(pid);
    const sambung = (kode, uid) => admin.panggil("kelolaKabar", { aksi: "sertifikatSambung", kode, uid });
    assert.deepEqual(await sambung(r.kode, k.uid), { diubah: true });
    assert.deepEqual(await sambung(r.kode, k.uid), { diubah: false });
    assert.deepEqual(await milikSaya(k), [r.kode]);
    const v = await baca(`verifikasi/${r.kode}`);
    assert.equal("uid" in v, false);
    assert.deepEqual(await sambung(r.kode, null), { diubah: true });
    assert.deepEqual(await milikSaya(k), []);
    assert.equal((await baca(`sertifikat/${r.kode}`)).uid, null);
    await galat(sambung(r.kode, "uid-tanpa-profil"), "not-found", M.GALAT_AKUN_TIDAK_ADA);
    await galat(sambung("000000000000", k.uid), "not-found", M.GALAT_SERTIFIKAT_TIDAK_ADA);
    const p = await alur.akun("srt-tb-putus-peserta");
    await semaiPendaftar(pid, p.uid);
    const kodeAnggota = kodeDari(await siapkan(pid, [butir(p.uid, 1)]), p.uid);
    await galat(sambung(kodeAnggota, k.uid), "failed-precondition", M.GALAT_SAMBUNG_BUKAN_TAMBAHAN);
  });

  test("hapus: tiga dokumen hilang, idempoten, sertifikat anggota ditolak", async () => {
    const pid = idBaru("srt-tb-hapus");
    await semaiProgram(pid);
    const r = await tambahan(pid);
    await tautan([{ kode: r.kode, url: URL_BERKAS }]);
    assert.deepEqual(await jejak(r.kode), SEMUA_ADA);
    const hapus = (kode) => admin.panggil("kelolaKabar", { aksi: "sertifikatHapus", kode });
    assert.deepEqual(await hapus(r.kode), { dihapus: true });
    assert.deepEqual(await jejak(r.kode), SEMUA_HILANG);
    assert.deepEqual(await hapus(r.kode), { dihapus: false });
    // Nomornya bebas lagi.
    assert.equal((await tambahan(pid)).nomor, "045/KK/AK/2027");
    const p = await alur.akun("srt-tb-hapus-peserta");
    await semaiPendaftar(pid, p.uid);
    const kodeAnggota = kodeDari(await siapkan(pid, [butir(p.uid, 1)]), p.uid);
    await galat(hapus(kodeAnggota), "failed-precondition", M.GALAT_HAPUS_BUKAN_TAMBAHAN);
    assert.equal((await jejak(kodeAnggota)).sertifikat, true);
  });

  test("keluarProgram dan kelolaPendaftar.hapus tidak menyentuh tambahan; hapusAkunSaya menghapus yang tersambung", async () => {
    const pid = idBaru("srt-tb-kaskade");
    await semaiProgram(pid, { jumlahPendaftar: 2 });
    const k = await alur.akun("srt-tb-kaskade");
    const h = await alur.akun("srt-tb-kaskade-hapus");
    await semaiPendaftar(pid, k.uid);
    await semaiPendaftar(pid, h.uid, { nama: "Dihapus" });
    const anggota = await siapkan(pid, [butir(k.uid, 1), butir(h.uid, 2)]);
    const tK = await tambahan(pid, { uid: k.uid, nomor: "045/KK/AK/2027" });
    const tH = await tambahan(pid, { uid: h.uid, nomor: "046/KK/AK/2027" });
    const tanpaAkun = await tambahan(pid, { nomor: "047/KK/AK/2027" });
    await tautan([tK, tH, tanpaAkun].map((t) => ({ kode: t.kode, url: URL_BERKAS })));
    assert.deepEqual(await k.panggil("keluarProgram", { programId: pid }), { keluar: true });
    assert.equal((await jejak(kodeDari(anggota, k.uid))).sertifikat, false, "sertifikat anggota ikut terhapus");
    assert.deepEqual(await jejak(tK.kode), SEMUA_ADA, "sertifikat tambahan tetap setelah keluar program");
    assert.deepEqual(await admin.panggil("kelolaPendaftar", { aksi: "hapus", programId: pid, uid: h.uid }), { dihapus: true });
    assert.equal((await jejak(kodeDari(anggota, h.uid))).sertifikat, false);
    assert.deepEqual(await jejak(tH.kode), SEMUA_ADA, "sertifikat tambahan tetap setelah dihapus dari program");
    assert.deepEqual(await k.panggil("hapusAkunSaya", {}), { dihapus: true });
    assert.deepEqual(await jejak(tK.kode), SEMUA_HILANG, "hapus akun menghapus sertifikat tambahan yang tersambung");
    assert.deepEqual(await jejak(tH.kode), SEMUA_ADA);
    assert.deepEqual(await jejak(tanpaAkun.kode), SEMUA_ADA);
  });

  test("hapusProgram uji ikut menghapus sertifikat tambahan", async () => {
    const pid = idBaru("srt-tb-uji");
    await semaiProgram(pid);
    const r = await tambahan(pid);
    const pr = await admin.panggil("kelolaProgram", { aksi: "pratinjauHapus", programId: pid });
    assert.deepEqual(pr.sertifikat, { jumlah: 1, ikutDihapus: true });
    assert.equal((await admin.panggil("hapusProgram", { programId: pid, konfirmasi: PROGRAM.judul })).dihapus, true);
    assert.deepEqual(await jejak(r.kode), { sertifikat: false, verifikasi: false, berkas: false });
  });
});
