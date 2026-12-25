// Tes rules untuk program, keanggotaan, pendaftar, dan catatan pengawasan tryout.
// Matriks lengkap program bimbel ada di rules-bimbel-matriks.test.mjs dan rules-storage.test.mjs.
import { readFileSync } from "node:fs";
import { after, before, beforeEach, test } from "node:test";
import { assertFails, assertSucceeds, initializeTestEnvironment } from "@firebase/rules-unit-testing";
import {
  arrayUnion,
  collection,
  collectionGroup,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  increment,
  limit,
  query,
  serverTimestamp,
  setDoc,
  Timestamp,
  updateDoc,
  where,
} from "firebase/firestore";
import { profilLengkap } from "./bantu-profil.mjs";

let env;
before(async () => {
  const [host, port] = process.env.FIRESTORE_EMULATOR_HOST.split(":");
  env = await initializeTestEnvironment({
    projectId: "demo-kertas-kosong",
    firestore: { rules: readFileSync(new URL("../../firestore.rules", import.meta.url), "utf8"), host, port: Number(port) },
  });
});

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const profil = { nama: "X", sekolah: "S", kelas: "K", kota: "Kota", setujuData: true };
    await setDoc(doc(db, "pengguna/admin1"), { ...profil, email: "a@k3.id", peran: "admin" });
    await setDoc(doc(db, "program/b27"), { judul: "Bimbel 2027", jenis: "bimbel", status: "terbit" });
    await setDoc(doc(db, "program/b26"), { judul: "Bimbel 2026", jenis: "bimbel", status: "selesai" });
    await setDoc(doc(db, "program/draf"), { judul: "Draf", jenis: "seminar", status: "draf" });
    await setDoc(doc(db, "program/hapus"), { judul: "Dihapus", jenis: "bimbel", status: "dihapus" });
    await setDoc(doc(db, "program/b27/pendaftar/diterima1"), { uid: "diterima1", status: "diterima", kelas: "A", data: { nama: "D" } });
    await setDoc(doc(db, "program/b27/pendaftar/menunggu1"), { uid: "menunggu1", status: "menunggu", kelas: null, data: { nama: "M" } });
    await setDoc(doc(db, "keanggotaan/diterima1"), { uid: "diterima1", programId: "b27", peran: "peserta", status: "diterima", kelas: "A", mapel: [] });
    // Subkoleksi lama yang sudah dipensiunkan: datanya (bila ada) tidak boleh terbaca lagi.
    await setDoc(doc(db, "program/b27/jadwal/j1"), { judul: "PU minggu 1", tautan: "https://zoom.us/j/1" });
    await setDoc(doc(db, "sesi/u1_s1/pengerjaan/pu"), {
      uid: "s1",
      soalIds: ["a"],
      jawaban: {},
      ragu: {},
      selesai: false,
      pelanggaran: 1,
      jejak: ["keluarTab@1"],
      batas: Timestamp.fromMillis(Date.now() + 60_000),
    });
  });
});

after(async () => env?.cleanup());

// Akun sah = email terverifikasi (Google, atau sandi yang sudah diverifikasi). `terverifikasi: false` = sandi belum diverifikasi.
const sebagai = (uid, { terverifikasi = true } = {}) =>
  env.authenticatedContext(uid, { email: `${uid}@k3.id`, email_verified: terverifikasi }).firestore();
const tamu = () => env.unauthenticatedContext().firestore();

test("program terbit dan selesai terbaca akun sah; draf dan dihapus hanya admin", async () => {
  await assertSucceeds(getDoc(doc(sebagai("s1"), "program/b27")));
  await assertSucceeds(getDoc(doc(sebagai("s1"), "program/b26")));
  await assertFails(getDoc(doc(sebagai("s1"), "program/draf")));
  await assertFails(getDoc(doc(sebagai("s1"), "program/hapus")));
  await assertSucceeds(getDoc(doc(sebagai("admin1"), "program/draf")));
  await assertSucceeds(getDoc(doc(sebagai("admin1"), "program/hapus")));

  // Tamu dan akun sandi yang belum diverifikasi tidak membaca program sama sekali.
  await assertFails(getDoc(doc(tamu(), "program/b27")));
  await assertFails(getDoc(doc(sebagai("s1", { terverifikasi: false }), "program/b27")));

  const terbitSelesai = (db) => query(collection(db, "program"), where("status", "in", ["terbit", "selesai"]));
  await assertSucceeds(getDocs(terbitSelesai(sebagai("s1"))));
  await assertFails(getDocs(collection(sebagai("s1"), "program")));
  await assertSucceeds(getDocs(collection(sebagai("admin1"), "program")));
});

test("program tidak bisa ditulis klien, admin pun tidak (semua lewat Cloud Function)", async () => {
  for (const uid of ["s1", "admin1"]) {
    const db = sebagai(uid);
    await assertFails(updateDoc(doc(db, "program/b27"), { judul: "Bimbel Ayo Kuliah 2027" }));
    await assertFails(setDoc(doc(db, "program/baru"), { judul: "Baru", jenis: "bimbel", status: "draf" }));
    await assertFails(deleteDoc(doc(db, "program/draf")));
  }
});

test("pendaftar hanya ditulis lewat Cloud Function; admin hanya menulis catatanAdmin", async () => {
  await assertFails(setDoc(doc(sebagai("baru"), "program/b27/pendaftar/baru"), { uid: "baru", status: "diterima" }));
  await assertSucceeds(getDoc(doc(sebagai("menunggu1"), "program/b27/pendaftar/menunggu1")));
  await assertFails(getDoc(doc(sebagai("menunggu1"), "program/b27/pendaftar/diterima1")));
  await assertFails(getDoc(doc(sebagai("menunggu1", { terverifikasi: false }), "program/b27/pendaftar/menunggu1")));
  await assertFails(updateDoc(doc(sebagai("menunggu1"), "program/b27/pendaftar/menunggu1"), { status: "diterima" }));
  await assertFails(updateDoc(doc(sebagai("menunggu1"), "program/b27/pendaftar/menunggu1"), { catatanAdmin: "lolos", diperbarui: serverTimestamp() }));

  const admin = sebagai("admin1");
  const ref = doc(admin, "program/b27/pendaftar/menunggu1");
  await assertSucceeds(getDoc(ref));
  await assertSucceeds(updateDoc(ref, { catatanAdmin: "Lengkapi alamat.", diperbarui: serverTimestamp() }));
  // Status dan kelas tidak lagi ditulis langsung dari klien: lewat kelolaPendaftar.
  await assertFails(updateDoc(ref, { status: "diterima", kelas: "B", diperbarui: serverTimestamp() }));
  await assertFails(updateDoc(ref, { status: "lulus" }));
  await assertFails(updateDoc(ref, { "data.nama": "diubah", diperbarui: serverTimestamp() }));
  await assertFails(updateDoc(ref, { fotoPath: "foto/b27/lain/formal", diperbarui: serverTimestamp() }));
  await assertFails(updateDoc(ref, { catatanAdmin: "c".repeat(501), diperbarui: serverTimestamp() }));
  // Jam yang berlaku hanya jam server.
  await assertFails(updateDoc(ref, { catatanAdmin: "x", diperbarui: Timestamp.fromMillis(1000) }));
  await assertFails(updateDoc(ref, { catatanAdmin: "x" }));
  await assertFails(deleteDoc(ref));
});

test("absen seminar: hadir dan coba pendaftar serta cermin absen program hanya ditulis server (pemilik dan admin pun ditolak)", async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, "program/sem"), { judul: "Seminar", jenis: "seminar", status: "terbit", absenDibuka: false, absenSampai: null, bukaKe: 0 });
    await setDoc(doc(db, "program/sem/pendaftar/peserta1"), { uid: "peserta1", jenis: "seminar", status: "diterima", kelas: null, data: { nama: "P" }, catatanAdmin: "" });
  });
  const hadir = { waktu: serverTimestamp(), cara: "manual", olehUid: "admin1" };
  const coba = { bukaKe: 1, gagalBeruntun: 0, totalTebakan: 0, jumlahKunci: 0, sampai: null, terakhir: null };
  for (const uid of ["peserta1", "admin1"]) {
    const ref = doc(sebagai(uid), "program/sem/pendaftar/peserta1");
    await assertSucceeds(getDoc(ref));
    await assertFails(updateDoc(ref, { hadir }), `${uid}: hadir`);
    await assertFails(updateDoc(ref, { hadir: null }), `${uid}: hadir null`);
    await assertFails(updateDoc(ref, { coba }), `${uid}: coba`);
    // Menumpang di kolom yang boleh ditulis admin (catatanAdmin) tetap ditolak.
    await assertFails(updateDoc(ref, { catatanAdmin: "x", hadir, diperbarui: serverTimestamp() }), `${uid}: catatanAdmin + hadir`);
    await assertFails(updateDoc(ref, { catatanAdmin: "x", coba, diperbarui: serverTimestamp() }), `${uid}: catatanAdmin + coba`);
  }
  for (const uid of ["peserta1", "admin1"]) {
    const ref = doc(sebagai(uid), "program/sem");
    await assertSucceeds(getDoc(ref));
    await assertFails(updateDoc(ref, { absenDibuka: true }), `${uid}: absenDibuka`);
    await assertFails(updateDoc(ref, { absenSampai: Timestamp.fromMillis(Date.now() + 3_600_000) }), `${uid}: absenSampai`);
    await assertFails(updateDoc(ref, { bukaKe: 9 }), `${uid}: bukaKe`);
  }
  // Rahasia absen seminar: tidak terbaca atau tertulis siapa pun, termasuk admin.
  for (const uid of ["peserta1", "admin1"]) {
    await assertFails(getDoc(doc(sebagai(uid), "program/sem/rahasia/kunci")));
    await assertFails(setDoc(doc(sebagai(uid), "program/sem/rahasia/kunci"), { kunci: "00".repeat(32) }));
  }
});

test("siswa bisa mencari pendaftarannya sendiri di semua program", async () => {
  await assertSucceeds(getDocs(query(collectionGroup(sebagai("diterima1"), "pendaftar"), where("uid", "==", "diterima1"))));
  await assertFails(getDocs(query(collectionGroup(sebagai("diterima1"), "pendaftar"), where("uid", "==", "menunggu1"))));
  await assertFails(getDocs(query(collectionGroup(sebagai("diterima1", { terverifikasi: false }), "pendaftar"), where("uid", "==", "diterima1"))));
  await assertFails(getDocs(query(collectionGroup(tamu(), "pendaftar"), where("uid", "==", "diterima1"))));
  // Admin ikut diizinkan (tanpa saringan uid).
  await assertSucceeds(getDocs(collectionGroup(sebagai("admin1"), "pendaftar")));
});

test("keanggotaan hanya dibaca pemilik dan admin, dan tidak ditulis klien", async () => {
  await assertSucceeds(getDoc(doc(sebagai("diterima1"), "keanggotaan/diterima1")));
  await assertFails(getDoc(doc(sebagai("menunggu1"), "keanggotaan/diterima1")));
  await assertSucceeds(getDoc(doc(sebagai("admin1"), "keanggotaan/diterima1")));
  await assertFails(getDoc(doc(tamu(), "keanggotaan/diterima1")));

  // Aturan memakai variabel path: dokumen milik sendiri yang belum ada tetap terbaca (snapshot kosong, bukan galat izin),
  // supaya listener tidak mati sebelum server membuat keanggotaannya. Milik orang lain tetap ditolak.
  const kosong = await assertSucceeds(getDoc(doc(sebagai("baru1"), "keanggotaan/baru1")));
  if (kosong.exists()) throw new Error("dokumen seharusnya belum ada");
  await assertFails(getDoc(doc(sebagai("baru1"), "keanggotaan/baru2")));
  // Akun sandi belum verifikasi tetap membaca keanggotaan sendiri (masuk(), bukan portalSah()).
  await assertSucceeds(getDoc(doc(sebagai("baru1", { terverifikasi: false }), "keanggotaan/baru1")));

  for (const uid of ["diterima1", "admin1"]) {
    const db = sebagai(uid);
    await assertFails(setDoc(doc(db, "keanggotaan/baru1"), { uid: "baru1", programId: "b27", peran: "tentor", status: "diterima" }));
    await assertFails(updateDoc(doc(db, "keanggotaan/diterima1"), { peran: "tentor" }));
    await assertFails(deleteDoc(doc(db, "keanggotaan/diterima1")));
  }
});

test("subkoleksi jadwal lama dipensiunkan: aturannya dihapus, semua ditolak", async () => {
  for (const uid of ["diterima1", "menunggu1", "admin1"]) {
    await assertFails(getDoc(doc(sebagai(uid), "program/b27/jadwal/j1")));
  }
  await assertFails(setDoc(doc(sebagai("admin1"), "program/b27/jadwal/j2"), { judul: "PM minggu 1" }));
});

test("catatan pelanggaran hanya bisa bertambah", async () => {
  const ref = doc(sebagai("s1"), "sesi/u1_s1/pengerjaan/pu");
  await assertSucceeds(updateDoc(ref, { pelanggaran: increment(1), jejak: arrayUnion("salin@2") }));
  await assertFails(updateDoc(ref, { pelanggaran: 0 }));
  await assertFails(updateDoc(ref, { jejak: [] }));
  await assertFails(updateDoc(ref, { pelanggaran: "nol" }));
  // Titik awal hitungan menuju batas hanya ditulis server saat subtes dibuka ulang (A-220).
  await assertFails(updateDoc(ref, { pelanggaranAwal: 1 }));
});

test("profil boleh menyimpan data pendaftaran sesuai jenjang; kolom lama dan kolom asing ditolak", async () => {
  const db = sebagai("s9");
  const profil = { ...profilLengkap("s2"), email: "s9@k3.id", peran: "siswa", dibuat: serverTimestamp(), diperbarui: serverTimestamp() };
  for (const lama of [{ eligibleSnbp: "ya" }, { nomorSnbp: "4270012345" }]) {
    await assertFails(setDoc(doc(db, "pengguna/s9"), { ...profil, ...lama }));
  }
  await assertSucceeds(setDoc(doc(db, "pengguna/s9"), profil));
  await assertFails(updateDoc(doc(db, "pengguna/s9"), { hobi: "membaca", diperbarui: serverTimestamp() }));
});

// ---------------------------------------------------------------------------------------------
// Kasus tambahan penulis rules: hal yang diputuskan di rules tetapi tidak pasti dari matriks.
// Data uji sendiri (dua program: tentorX tentor slot A_pu di "bx", slot A_pu di "by" kosong).

const HARI = 86_400_000;
const waktu = (selisihMs) => Timestamp.fromMillis(Date.now() + selisihMs);

async function semaiBimbel() {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const profil = { nama: "X", sekolah: "S", kelas: "K", kota: "Kota", setujuData: true };
    for (const uid of ["tentorX", "tentorY", "pesertaX", "pesertaY", "fasX"]) {
      await setDoc(doc(db, `pengguna/${uid}`), { ...profil, email: `${uid}@k3.id`, peran: "siswa" });
    }
    const program = { jenis: "bimbel", judul: "P", status: "terbit", berakhir: waktu(100 * HARI) };
    await setDoc(doc(db, "program/bx"), program);
    await setDoc(doc(db, "program/by"), program);
    const slot = (tentorUid, fasilitatorUid) => ({ tentor: [], tentorUid, fasilitator: [], fasilitatorUid, diperbarui: waktu(-HARI) });
    await setDoc(doc(db, "program/bx/slot/A_pu"), slot(["tentorX"], []));
    await setDoc(doc(db, "program/bx/slot/A_pk"), slot([], ["fasX"]));
    await setDoc(doc(db, "program/by/slot/A_pu"), slot([], []));
    for (const [pid, id] of [["bx", "A_pu_1"], ["bx", "A_pk_1"], ["by", "A_pu_1"]]) {
      await setDoc(doc(db, `program/${pid}/pertemuan/${id}`), {
        kelas: "A", mapel: id.split("_")[1], fase: 1, judul: id, mulai: null, selesai: null, linkRekaman: "", catatan: "",
        absenDibuka: false, absenSampai: null, bukaKe: 0, dibuat: waktu(-HARI), diperbarui: waktu(-HARI), diperbaruiOleh: null,
      });
    }
    const anggota = (uid, peran, mapel) => ({ uid, programId: "bx", peran, status: "diterima", kelas: peran === "peserta" ? "A" : null, mapel, nama: "X", dibuat: waktu(-HARI), diperbarui: waktu(-HARI) });
    await setDoc(doc(db, "keanggotaan/tentorX"), anggota("tentorX", "tentor", ["pu"]));
    await setDoc(doc(db, "keanggotaan/tentorY"), anggota("tentorY", "tentor", ["pk"]));
    await setDoc(doc(db, "keanggotaan/pesertaX"), anggota("pesertaX", "peserta", []));
    // Program terbit yang `berakhir`-nya sudah lewat: tentornya tidak lagi berjalan (dibekukan).
    await setDoc(doc(db, "program/bl"), { jenis: "bimbel", judul: "P lewat", status: "terbit", berakhir: waktu(-HARI) });
    await setDoc(doc(db, "keanggotaan/tentorL"), { ...anggota("tentorL", "tentor", ["pu"]), programId: "bl" });
    await setDoc(doc(db, "pengguna/tentorL"), { ...profil, email: "tentorL@k3.id", peran: "siswa" });
    await setDoc(doc(db, "bank_soal/bs-l"), {
      mapel: "pu", tipe: "pg", teks: "Soal?", opsi: [{ id: "A", teks: "Satu" }], kunci: "A", pembahasan: "", status: "draf",
      penulisUid: "tentorL", penulisNama: "T", programId: "bl", catatanAdmin: "", dibuat: waktu(-HARI), diperbarui: waktu(-HARI),
    });
    const abstrak = (uid, pertemuanId) => ({
      uid, pertemuanId, teks: "t".repeat(120), tautan: "", status: "diajukan", catatan: "", poin: 0, dibuat: waktu(-HARI), ditinjauOlehUid: null, ditinjauPada: null,
    });
    await setDoc(doc(db, "program/bx/abstrak/A_pu_1_pesertaX"), abstrak("pesertaX", "A_pu_1"));
    await setDoc(doc(db, "program/bx/abstrak/A_pk_1_pesertaY"), abstrak("pesertaY", "A_pk_1"));
    for (const uid of ["pesertaX", "pesertaY"]) {
      await setDoc(doc(db, `program/bx/koreksi/k-${uid}`), { uid, delta: 5, alasan: "Koreksi contoh", olehUid: "admin1", waktu: waktu(-HARI) });
      await setDoc(doc(db, `program/bx/pendaftar/${uid}`), { uid, status: "diterima", kelas: "A", data: { nama: "P" } });
    }
    for (const [id, uid] of [["bs-x", "tentorX"], ["bs-y", "tentorY"]]) {
      await setDoc(doc(db, `bank_soal/${id}`), {
        mapel: "pu", tipe: "pg", teks: "Soal?", opsi: [{ id: "A", teks: "Satu" }], kunci: "A", pembahasan: "", status: "draf",
        penulisUid: uid, penulisNama: "T", programId: "bx", catatanAdmin: "", dibuat: waktu(-HARI), diperbarui: waktu(-HARI),
      });
    }
  });
}

const materi = (pertemuanId, uid, ekstra = {}) => ({
  pertemuanId, jenis: "tautan", judul: "Materi", url: "https://contoh.id/materi", penulisUid: uid,
  dibuat: serverTimestamp(), diperbarui: serverTimestamp(), ...ekstra,
});

const soal = (uid, ekstra = {}) => ({
  mapel: "pu", tipe: "pg", teks: "Soal baru?", opsi: [{ id: "A", teks: "Satu" }, { id: "B", teks: "Dua" }], kunci: "A", pembahasan: "Karena A.",
  status: "draf", penulisUid: uid, penulisNama: "Tentor", programId: "bx", dibuat: serverTimestamp(), diperbarui: serverTimestamp(), ...ekstra,
});

test("kueri in dan rentang tidak membocorkan dokumen orang lain", async () => {
  await semaiBimbel();
  const abstrak = (db) => collection(db, "program/bx/abstrak");
  const tentor = sebagai("tentorX");
  await assertSucceeds(getDocs(query(abstrak(tentor), where("pertemuanId", "==", "A_pu_1"), limit(300))));
  // Slot A_pu tidak boleh ikut membaca abstrak slot A_pk lewat daftar nilai.
  await assertFails(getDocs(query(abstrak(tentor), where("pertemuanId", "in", ["A_pu_1", "A_pk_1"]), limit(300))));
  await assertFails(getDocs(query(abstrak(tentor), where("uid", "in", ["pesertaX", "pesertaY"]), limit(300))));
  await assertFails(getDocs(query(abstrak(tentor), where("pertemuanId", ">=", "A"), limit(300))));

  const peserta = sebagai("pesertaX");
  await assertSucceeds(getDocs(query(abstrak(peserta), where("uid", "==", "pesertaX"), limit(300))));
  await assertFails(getDocs(query(abstrak(peserta), where("uid", "in", ["pesertaX", "pesertaY"]), limit(300))));
  await assertFails(getDocs(query(abstrak(peserta), where("uid", "!=", "pesertaY"), limit(300))));
  await assertSucceeds(getDocs(query(collection(peserta, "program/bx/koreksi"), where("uid", "==", "pesertaX"), limit(300))));
  await assertFails(getDocs(query(collection(peserta, "program/bx/koreksi"), where("uid", "in", ["pesertaX", "pesertaY"]), limit(300))));
  await assertSucceeds(getDocs(query(collectionGroup(peserta, "pendaftar"), where("uid", "==", "pesertaX"))));
  await assertFails(getDocs(query(collectionGroup(peserta, "pendaftar"), where("uid", "in", ["pesertaX", "pesertaY"]))));

  await assertSucceeds(getDocs(query(collection(tentor, "bank_soal"), where("penulisUid", "==", "tentorX"))));
  await assertFails(getDocs(query(collection(tentor, "bank_soal"), where("penulisUid", "in", ["tentorX", "tentorY"]))));
});

test("tentor satu program tidak menulis materi di program lain", async () => {
  await semaiBimbel();
  const tentor = sebagai("tentorX");
  await assertSucceeds(setDoc(doc(tentor, "program/bx/materi/A_pu_1_1"), materi("A_pu_1", "tentorX")));
  // Slot A_pu di program "by" tidak memuat tentorX, walau id pertemuan dan slotnya sama.
  await assertFails(setDoc(doc(tentor, "program/by/materi/A_pu_1_1"), materi("A_pu_1", "tentorX")));
});

test("materi: kolom wajib per jenis, path berkas, dan ukuran", async () => {
  await semaiBimbel();
  const db = sebagai("tentorX");
  const buat = (n, data) => setDoc(doc(db, `program/bx/materi/A_pu_1_${n}`), data);
  const berkas = (n, ekstra = {}) =>
    materi("A_pu_1", "tentorX", {
      jenis: "berkas", url: undefined, path: `materi/bx/A_pu_1/A_pu_1_${n}.pdf`, nama: "berkas.pdf", tipe: "application/pdf", ukuran: 2048, ...ekstra,
    });
  const tanpa = (data, ...kunci) => Object.fromEntries(Object.entries(data).filter(([k, v]) => v !== undefined && !kunci.includes(k)));
  await assertSucceeds(buat(1, tanpa(berkas(1))));
  await assertFails(buat(2, tanpa(materi("A_pu_1", "tentorX"), "url"))); // tautan tanpa url
  await assertFails(buat(3, materi("A_pu_1", "tentorX", { url: "" }))); // tautan dengan url kosong
  await assertFails(buat(4, tanpa(materi("A_pu_1", "tentorX", { jenis: "catatan" }), "url"))); // catatan tanpa teks
  await assertFails(buat(5, tanpa(materi("A_pu_1", "tentorX", { jenis: "catatan", teks: "" }), "url")));
  await assertSucceeds(buat(6, tanpa(materi("A_pu_1", "tentorX", { jenis: "catatan", teks: "Catatan tentor." }), "url")));
  await assertFails(buat(7, tanpa(berkas(7), "nama"))); // berkas tanpa nama
  await assertFails(buat(8, tanpa(berkas(8), "ukuran"))); // berkas tanpa ukuran
  await assertFails(buat(9, tanpa(berkas(9, { path: "materi/bx/A_pu_1/A_pu_1_9.PDF" })))); // ekstensi huruf besar
  await assertFails(buat(10, tanpa(berkas(10, { ukuran: -1 }))));
  await assertFails(buat(11, tanpa(berkas(11, { path: "materi/bx/A_pu_1/A_pu_1_11" })))); // tanpa ekstensi
  await assertFails(buat(12, tanpa(berkas(12, { path: "materi/bx/A_pu_1/A_pu_1_12.pdf/../../x.pdf" }))));
  // Path yang ada selalu divalidasi, apa pun jenisnya: tautan tidak boleh membawa path liar ke berkas lain.
  await assertFails(buat(13, materi("A_pu_1", "tentorX", { path: "foto/bx/pesertaX/formal" })));
  await assertSucceeds(buat(14, materi("A_pu_1", "tentorX", { path: "materi/bx/A_pu_1/A_pu_1_14.pdf" })));
});

test("catatanInternal terikat ke uid pada path dan hanya memuat kolom yang diizinkan", async () => {
  await semaiBimbel();
  const admin = sebagai("admin1");
  const ref = (uid) => doc(admin, `program/bx/catatanInternal/${uid}`);
  await assertSucceeds(setDoc(ref("pesertaX"), { uid: "pesertaX", teks: "Wawancara baik.", diperbarui: serverTimestamp() }));
  await assertFails(setDoc(ref("pesertaX"), { uid: "pesertaY", teks: "Uid tidak cocok dengan path.", diperbarui: serverTimestamp() }));
  await assertFails(setDoc(ref("pesertaX"), { uid: "pesertaX", diperbarui: serverTimestamp() }));
  await assertFails(setDoc(ref("pesertaX"), { uid: "pesertaX", teks: 123, diperbarui: serverTimestamp() }));
  await assertSucceeds(deleteDoc(ref("pesertaX")));
  await assertFails(setDoc(doc(sebagai("tentorX"), "program/bx/catatanInternal/pesertaX"), { uid: "pesertaX", teks: "x", diperbarui: serverTimestamp() }));
});

test("meet dan pertemuan: diperbaruiOleh harus uid penulis, juga untuk admin", async () => {
  await semaiBimbel();
  const admin = sebagai("admin1");
  const tautan = "https://meet.google.com/abc-defg-hij";
  await assertSucceeds(setDoc(doc(admin, "program/bx/meet/A_pu_1"), { tautan, diperbarui: serverTimestamp(), diperbaruiOleh: "admin1" }));
  await assertFails(setDoc(doc(admin, "program/bx/meet/A_pk_1"), { tautan, diperbarui: serverTimestamp(), diperbaruiOleh: "fasX" }));
  await assertFails(setDoc(doc(admin, "program/bx/meet/A_pk_1"), { tautan, diperbarui: serverTimestamp() }));
  await assertFails(updateDoc(doc(admin, "program/bx/pertemuan/A_pu_1"), { catatan: "x", diperbarui: serverTimestamp(), diperbaruiOleh: "tentorX" }));
  await assertSucceeds(updateDoc(doc(admin, "program/bx/pertemuan/A_pu_1"), { catatan: "x", diperbarui: serverTimestamp(), diperbaruiOleh: "admin1" }));
  // Fasilitator slot A_pk hanya memegang pertemuan A_pk: tidak bisa memasang Meet di slot lain.
  const fasilitator = sebagai("fasX");
  await assertSucceeds(setDoc(doc(fasilitator, "program/bx/meet/A_pk_1"), { tautan, diperbarui: serverTimestamp(), diperbaruiOleh: "fasX" }));
  await assertFails(setDoc(doc(fasilitator, "program/bx/meet/A_pu_1"), { tautan, diperbarui: serverTimestamp(), diperbaruiOleh: "fasX" }));
});

test("bank_soal: isi soal divalidasi dan kunci mengikuti tipe", async () => {
  await semaiBimbel();
  const db = sebagai("tentorX");
  const buat = (id, data) => setDoc(doc(db, `bank_soal/${id}`), data);
  await assertSucceeds(buat("s1", soal("tentorX")));
  await assertFails(buat("s2", soal("tentorX", { kunci: ["A"] }))); // pg memakai kunci teks
  await assertFails(buat("s3", soal("tentorX", { tipe: "pgk", kunci: "A" }))); // pgk memakai larik
  await assertSucceeds(buat("s4", soal("tentorX", { tipe: "pgk", kunci: ["A", "B"] })));
  await assertFails(buat("s5", soal("tentorX", { tipe: "bs", kunci: ["A"] }))); // bs memakai peta
  await assertSucceeds(buat("s6", soal("tentorX", { tipe: "isian", kunci: { jawaban: ["12"], numerik: true } })));
  await assertFails(buat("s7", soal("tentorX", { tipe: "esai" })));
  await assertFails(buat("s8", soal("tentorX", { teks: "" })));
  await assertFails(buat("s9", soal("tentorX", { teks: "t".repeat(5001) })));
  await assertFails(buat("s10", soal("tentorX", { opsi: Array.from({ length: 21 }, (_, i) => ({ id: `o${i}`, teks: "x" })) })));
  await assertFails(buat("s11", soal("tentorX", { labelBs: ["Benar", "Salah", "Mungkin"] })));
  await assertFails(buat("s12", soal("tentorX", { penulisNama: "n".repeat(101) })));
  await assertFails(buat("s13", soal("tentorX", { stimulus: { judul: "J", teks: "T", rahasia: "x" } })));
  await assertSucceeds(buat("s14", soal("tentorX", { stimulus: { judul: "Bacaan", teks: "Isi bacaan." }, kelompok: "g1", tingkat: "sedang" })));
  await assertSucceeds(buat("s15", soal("tentorX", { stimulus: null })));
  // Mapel yang bukan milik tentor ditolak walau tipe dan isi sah.
  await assertFails(buat("s16", soal("tentorX", { mapel: "pk" })));
  // Tentor lain (mapel pk) tidak bisa membuat soal mapel pu.
  await assertFails(setDoc(doc(sebagai("tentorY"), "bank_soal/s17"), soal("tentorY")));
  await assertSucceeds(setDoc(doc(sebagai("tentorY"), "bank_soal/s18"), soal("tentorY", { mapel: "pk" })));
});

test("bank_soal: siklus draf, ajukan, revisi, setuju, dan pembekuan", async () => {
  await semaiBimbel();
  const tentor = sebagai("tentorX");
  const admin = sebagai("admin1");
  const ref = (db, id) => doc(db, `bank_soal/${id}`);
  await assertSucceeds(setDoc(ref(tentor, "siklus"), soal("tentorX")));
  await assertSucceeds(updateDoc(ref(tentor, "siklus"), { teks: "Soal diperbaiki?", diperbarui: serverTimestamp() }));
  await assertSucceeds(updateDoc(ref(tentor, "siklus"), { status: "diajukan", diperbarui: serverTimestamp() }));
  // Setelah diajukan, penulis tidak bisa mengubah, menarik kembali, atau menghapus.
  await assertFails(updateDoc(ref(tentor, "siklus"), { teks: "Diubah diam-diam?", diperbarui: serverTimestamp() }));
  await assertFails(updateDoc(ref(tentor, "siklus"), { status: "draf", diperbarui: serverTimestamp() }));
  await assertFails(deleteDoc(ref(tentor, "siklus")));
  // Admin meminta revisi; penulis memperbaiki dan mengajukan lagi.
  await assertSucceeds(updateDoc(ref(admin, "siklus"), { status: "perlu_revisi", catatanAdmin: "Perjelas opsi B.", ditinjauOleh: "admin1", diperbarui: serverTimestamp() }));
  await assertFails(updateDoc(ref(tentor, "siklus"), { catatanAdmin: "", diperbarui: serverTimestamp() }));
  await assertSucceeds(updateDoc(ref(tentor, "siklus"), { teks: "Soal direvisi?", status: "diajukan", diperbarui: serverTimestamp() }));
  // Setelah disetujui, soal terkunci untuk penulis; hanya admin yang boleh menghapus.
  await assertSucceeds(updateDoc(ref(admin, "siklus"), { status: "disetujui", ditinjauOleh: "admin1", diperbarui: serverTimestamp() }));
  await assertFails(updateDoc(ref(tentor, "siklus"), { teks: "Terlambat?", diperbarui: serverTimestamp() }));
  await assertFails(deleteDoc(ref(tentor, "siklus")));
  await assertSucceeds(deleteDoc(ref(admin, "siklus")));
  // Draf boleh dihapus penulisnya.
  await assertSucceeds(setDoc(ref(tentor, "draf-hapus"), soal("tentorX")));
  await assertSucceeds(deleteDoc(ref(tentor, "draf-hapus")));
});

test("bank_soal: tentor program yang masa berlakunya lewat dan akun belum terverifikasi tidak menulis atau membaca", async () => {
  await semaiBimbel();
  // `berakhir` sudah lewat walau status masih terbit: tentor dibekukan (buat, ubah, hapus), tetapi admin tidak.
  const beku = sebagai("tentorL");
  await assertFails(setDoc(doc(beku, "bank_soal/baru-l"), soal("tentorL", { programId: "bl" })));
  await assertFails(updateDoc(doc(beku, "bank_soal/bs-l"), { teks: "Diubah?", diperbarui: serverTimestamp() }));
  await assertFails(deleteDoc(doc(beku, "bank_soal/bs-l")));
  await assertSucceeds(updateDoc(doc(sebagai("admin1"), "bank_soal/bs-l"), { catatanAdmin: "Program sudah berakhir.", diperbarui: serverTimestamp() }));
  // Penulis hanya membaca soalnya sendiri, dan hanya sebagai akun sah.
  const tentor = sebagai("tentorX");
  await assertSucceeds(getDoc(doc(tentor, "bank_soal/bs-x")));
  await assertFails(getDoc(doc(tentor, "bank_soal/bs-y")));
  await assertFails(getDoc(doc(sebagai("tentorX", { terverifikasi: false }), "bank_soal/bs-x")));
  await assertFails(setDoc(doc(sebagai("tentorX", { terverifikasi: false }), "bank_soal/baru-x"), soal("tentorX")));
});
