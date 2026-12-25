// Tes alur ujung-ke-ujung: SATU program bimbel dari dibuat sampai dihapus (kontrak docs/program-bimbel.md v1.2, amandemen
// sampai A-107). Tiap fase satu test() yang berurutan dan berbagi keadaan; tidak ada data yang disemai untuk program utama:
// semuanya lewat callable asli atau klien beraturan (rules terpasang). Yang ditegaskan adalah bahwa bagian-bagian itu bekerja
// BERSAMA pada keadaan yang sungguh dihasilkan bagian sebelumnya; cabang tiap fungsi diuji rinci di alur-bimbel-*.test.mjs.
//
// Jam fungsi di emulator adalah jam NYATA. Karena itu jadwal dibuat relatif `Date.now()` (A_pu_1 dan B_pu_1 baru saja selesai),
// dan tiga hal yang butuh "waktu berlalu" ditulis langsung lewat Admin SDK dengan komentar di tempatnya: tanggal fase digeser ke
// masa lalu sebelum program diselesaikan, dan `berakhir` digeser 13 lalu 25 bulan ke belakang sebelum retensi dijalankan.
//
// Jalankan lewat pembungkus emulator (auth, firestore, functions, storage):
//   npm run build && firebase emulators:exec --project demo-kertas-kosong --only auth,firestore,functions,storage \
//     "node --test --test-concurrency=1 test/alur-bimbel-siklus-penuh.test.mjs"
// Semua data palsu (@contoh.id); id yang dipilih tes berawalan `sp-`.
import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { deleteApp as tutupAplikasiAdmin, initializeApp as mulaiAplikasiAdmin } from "firebase-admin/app";
import { getAuth as authAdmin } from "firebase-admin/auth";
import { getFirestore as firestoreAdmin, Timestamp as StempelAdmin } from "firebase-admin/firestore";
import { getStorage as storageAdmin } from "firebase-admin/storage";
import { doc, getDoc, serverTimestamp, setDoc, Timestamp, updateDoc } from "firebase/firestore";
import { fixtureSah, PROYEK, siapkanAlur } from "./bantu-alur-bimbel.mjs";
import {
  berkasDi,
  dataPeserta,
  dataPesertaAnak,
  dataStaf,
  diizinkan,
  fotoJpeg,
  galat,
  HARI,
  hitungAkar,
  JAM,
  jalurDiBawah,
  MENIT,
  pindaiFirestore,
  pindaiStorage,
  potretFirestore,
} from "./bantu-siklus-penuh.mjs";
import { lahirUsia } from "./bantu-profil.mjs";

const S = await import("../lib/bimbel/skema.js");
const KJ = await import("../lib/bimbel/kodeJendela.js");
const R = await import("../lib/bimbel/retensi/jalankan.js");
const { tanggalWibDariMs } = await import("../lib/bimbel/program/periksaProgram.js");

const STEMPEL = Date.now();
const BUCKET = `${PROYEK}.appspot.com`;
const JUDUL = `Bimbel Siklus Penuh sp-${STEMPEL}`;
const JUDUL_LAIN = `Program Lain sp-${STEMPEL}`;
const PID_LAIN = `sp-lain-${STEMPEL}`;
const BANK_SETUJU = `sp-bank-${STEMPEL}-1`;
const BANK_DRAF = `sp-bank-${STEMPEL}-2`;
const UJIAN_HAPUS = `sp-to-${STEMPEL}-hapus`;
const UJIAN_LEPAS = `sp-to-${STEMPEL}-lepas`;
const ID_KOREKSI = `sp-kor-${STEMPEL}-1`;
const ID_KOREKSI_AKHIR = `sp-kor-${STEMPEL}-2`;

const MAPEL = ["pu", "ppu", "pbm", "pk", "lbi", "lbe", "pm"];
const KELAS = ["A", "B"];
/** Periode kode terpanjang yang sah (300 detik) supaya batas jendela jarang terlewati di tengah tes; lintas kelas diberi poin. */
const POIN = { ...S.POIN_BAWAAN, lintasKelas: 2, kodeDetik: 300 };
const HARI_INI = tanggalWibDariMs(STEMPEL);
const tgl = (selisihHari) => S.geserTanggal(HARI_INI, selisihHari);
/** Fase 1 memuat hari ini (dan kemarin, bila "satu jam lalu" jatuh sebelum tengah malam WIB); fase 2 dan 3 di masa depan. */
const FASE = [
  { no: 1, nama: "Fase 1", mulai: tgl(-2), selesai: tgl(10) },
  { no: 2, nama: "Fase 2", mulai: tgl(11), selesai: tgl(24) },
  { no: 3, nama: "Fase 3", mulai: tgl(25), selesai: tgl(38) },
];
const AWAL_FASE = { 1: 0, 2: 11, 3: 25 };
/** Geseran hari yang membuat fase terakhir berakhir kemarin (dipakai fase 9). */
const GESER_FASE_LALU = -39;
const MULAI_HARI_INI = STEMPEL - 60 * MENIT;
const SELESAI_HARI_INI = STEMPEL - 5 * MENIT;

const TEKS_ABSTRAK = "Ringkasan pertemuan dengan kata-kata sendiri, ditulis setelah menonton rekaman. ".repeat(2).trim();
const REKAMAN = { A_pu_1: "https://youtu.be/sp-rekaman-a", B_pu_1: "https://youtu.be/sp-rekaman-b" };
const NAMA_PESERTA = ["Rani Contoh", "Bima Contoh", "Cici Contoh", "Dedi Contoh", "Eka Contoh", "Fajar Contoh", "Gita Contoh"];
/** Peserta ke-3 (indeks 2) berusia 16 tahun: wajib izin orang tua atau wali. */
const INDEKS_ANAK = 2;

let alur, appAdmin, dbA, authA, bucket;
let admin, belum, balap, tanpaFoto;
/** Tujuh pendaftar peserta: p[0..5] diterima, p[6] ditolak. */
const p = [];
let tentorA, tentorB, fasilA, fasilB;
/** Peran di skenario, diisi setelah kelas dibagi: a1, a2, a3 kelas A; b1, b2, b3 kelas B. */
let a1, a2, a3, b1, b2, b3;
let pid;
let akarAwal, berkasAwal;
const semuaAkun = [];

// ---------------------------------------------------------------------------------------------
// Pembantu
// ---------------------------------------------------------------------------------------------

const ms = (v) => (v !== null && typeof v === "object" && typeof v.toMillis === "function" ? v.toMillis() : v);
const baca = (jalur) => alur.baca(jalur);
const koleksi = (jalur) => alur.bacaKoleksi(jalur);
const idUrut = (daftar) => daftar.map((d) => d.id).sort();
const P = (anak) => `program/${pid}/${anak}`;

const kelolaProgram = (akun, aksi, data = {}) => akun.panggil("kelolaProgram", { aksi, programId: pid, ...data });
const kelolaPendaftar = (akun, aksi, data = {}) => akun.panggil("kelolaPendaftar", { aksi, programId: pid, ...data });
const presensi = (akun, aksi, pertemuanId, data = {}) =>
  akun.panggil("kelolaPresensi", { aksi, programId: pid, ...(pertemuanId === null ? {} : { pertemuanId }), ...data });
const kodeAbsen = (akun, pertemuanId) => akun.panggil("kodeAbsen", { programId: pid, pertemuanId });
const absen = (akun, pertemuanId, data) => akun.panggil("absen", { programId: pid, pertemuanId, ...data });
const abstrak = (akun, aksi, pertemuanId, data = {}) => akun.panggil("kelolaAbstrak", { aksi, programId: pid, pertemuanId, ...data });
// Jawaban formulir program utama (A-165): surat motivasi bawaan untuk peserta, dan satu pertanyaan unggahan gambar untuk semua
// peran, sehingga setiap pendaftar punya salinan foto dan satu berkas jawaban. Program lain di skenario tanpa pertanyaan.
const PERTANYAAN_BUKTI = { id: "bukti", label: "Bukti mengikuti akun komunitas", jenis: "gambar", wajib: true };
const MOTIVASI = "Saya ingin belajar bersama dan bertumbuh di program ini.";
const jawaban = (peran = "peserta") => ({
  ...(peran === "peserta" ? { isian: { motivasi: { teks: MOTIVASI } } } : {}),
  berkas: { bukti: { nama: "bukti.jpg", ...fotoJpeg(7) } },
});
const daftar = (akun, programId, data, lebih = {}) =>
  akun.panggil("daftarProgram", { programId, data, ...(programId === pid ? jawaban(lebih.peran) : {}), ...lebih });
const salinKe = (akun, ujianId, soalIds) => akun.panggil("kelolaBankSoal", { aksi: "salinKeTryout", ujianId, subtesId: "pu", soalIds });

const keluaranSah = (callable, r, aksi) => assert.deepEqual(S.periksaKeluaran(callable, r, aksi), [], `keluaran ${callable}${aksi ? "." + aksi : ""}: ${JSON.stringify(r)}`);

/** Janji harus gagal dengan kode ini (dan pesan persis atau berpola, dan `details.alasan` bila diberikan). */
async function harusGagal(janji, kode, pesan, ket = "", alasan) {
  const g = await galat(janji);
  assert.notEqual(g, null, `${ket}: seharusnya ditolak (${kode})`);
  assert.equal(g.code, kode, `${ket}: ${JSON.stringify(g)}`);
  if (pesan instanceof RegExp) assert.match(g.message, pesan, ket);
  else if (pesan !== undefined) assert.equal(g.message, pesan, ket);
  if (alasan !== undefined) assert.equal(g.details?.alasan, alasan, `${ket}: alasan ${JSON.stringify(g.details)}`);
  return g;
}
/** Tulisan atau bacaan klien beraturan harus ditolak rules. */
const harusDitolakRules = (janji, ket) => harusGagal(janji, "permission-denied", undefined, ket);

const jalurFoto = (programId, uid) => `foto/${programId}/${uid}/formal`;
const adaFoto = async (programId, uid) => (await bucket.file(jalurFoto(programId, uid)).exists())[0];
const unduhFoto = async (programId, uid) => (await bucket.file(jalurFoto(programId, uid)).download())[0];
const akunAda = (uid) =>
  authA.getUser(uid).then(
    () => true,
    () => false,
  );

/** Butir kesiapan sebagai daftar kode terurut. */
const kode = (butir) => butir.map((b) => b.kode).sort();

/** Bagian skor yang berarti (tanpa `diperbarui`). */
const ringkasSkor = (s) => (s === undefined ? undefined : { nama: s.nama, kelas: s.kelas, poin: s.poin, hadir: s.hadir, lintas: s.lintas, bonus: s.bonus, abstrak: s.abstrak, koreksi: s.koreksi });
const skorSemua = async () => Object.fromEntries((await koleksi(P("skor"))).map((s) => [s.uid, ringkasSkor(s)]));
const skorHarap = (akun, kelas, [poin, hadir, lintas, bonus, abstrakPoin, koreksi]) => ({
  nama: S.namaTampil(akun.namaLengkap, "singkat"),
  kelas,
  poin,
  hadir,
  lintas,
  bonus,
  abstrak: abstrakPoin,
  koreksi,
});

/** Jalankan `hitungUlangSkor` sampai habis (berhalaman); kembalikan jumlah gabungan. */
async function hitungUlangSemua() {
  let diperiksa = 0;
  let diperbaiki = 0;
  let setelahUid;
  for (let i = 0; i < 20; i++) {
    const r = await admin.panggil("hitungUlangSkor", { programId: pid, ...(setelahUid === undefined ? {} : { setelahUid }) });
    keluaranSah("hitungUlangSkor", r);
    diperiksa += r.diperiksa;
    diperbaiki += r.diperbaiki;
    if (r.lanjut === null) return { diperiksa, diperbaiki };
    setelahUid = r.lanjut;
  }
  assert.fail("hitungUlangSkor tidak pernah selesai");
}

/** Rahasia pertemuan (hanya terbaca server; di sini dibaca dengan rules mati) untuk menurunkan token jendela lain. */
const bacaRahasia = (pertemuanId) => baca(P(`pertemuan/${pertemuanId}/rahasia/kunci`));
/** Token dan kode jendela sekarang, diambil seperti layar QR fasilitator. */
const kodeKini = async (fasil, pertemuanId) => (await kodeAbsen(fasil, pertemuanId)).daftar[0];
/** Kode 6 digit yang pasti salah untuk jendela sekitar sekarang. */
async function kodeSalah(pertemuanId) {
  const r = await bacaRahasia(pertemuanId);
  const w = KJ.nomorJendela(Date.now(), r.periodeDetik);
  const sah = new Set([-2, -1, 0, 1, 2].map((d) => KJ.turunkanKode(r.kunci, pertemuanId, r.bukaKe, w + d).kode));
  for (let n = 123456; ; n++) {
    const k = String(n % 1_000_000).padStart(6, "0");
    if (!sah.has(k)) return k;
  }
}

/** Jadwal 42 pertemuan: A_pu_1 dan B_pu_1 baru saja selesai; sisanya di masa depan di dalam rentang fasenya, tanpa bentrok kelas. */
function jadwalLengkap() {
  const hasil = [];
  for (const [nomorKelas, kelas] of KELAS.entries()) {
    for (const [i, mapel] of MAPEL.entries()) {
      for (const fase of [1, 2, 3]) {
        const id = S.idPertemuan(kelas, mapel, fase);
        if (fase === 1 && mapel === "pu") {
          hasil.push({ id, mulaiMs: MULAI_HARI_INI, selesaiMs: SELESAI_HARI_INI });
          continue;
        }
        // Kelas A pukul 08.00 sampai 10.00 WIB, kelas B pukul 13.00 sampai 15.00 WIB; tiap mapel di hari yang berbeda.
        const awal = S.awalHariWibMs(tgl(AWAL_FASE[fase] + i)) + (nomorKelas === 0 ? 8 : 13) * JAM;
        hasil.push({ id, mulaiMs: awal, selesaiMs: awal + 2 * JAM });
      }
    }
  }
  return hasil;
}

/** Tanggal `n` bulan kalender (UTC) dan satu hari sebelum sekarang, untuk menggeser `berakhir`. */
function bulanLalu(n) {
  const d = new Date(Date.now() - HARI);
  d.setUTCMonth(d.getUTCMonth() - n);
  return d.getTime();
}

const soalBank = (uid, lebih = {}) => ({
  mapel: "pu",
  programId: pid,
  penulisUid: uid,
  penulisNama: "Tono Pengajar",
  tipe: "pg",
  teks: "Berapakah 2 + 2? (contoh siklus penuh)",
  opsi: [
    { id: "A", teks: "3" },
    { id: "B", teks: "4" },
    { id: "C", teks: "5" },
  ],
  pernyataan: [],
  labelBs: [],
  kunci: "B",
  pembahasan: "Dua ditambah dua sama dengan empat.",
  status: "draf",
  dibuat: serverTimestamp(),
  diperbarui: serverTimestamp(),
  ...lebih,
});

const dokUjian = (judul) => ({
  judul,
  status: "draf",
  programId: pid,
  buka: Timestamp.fromMillis(Date.now() - JAM),
  tutup: Timestamp.fromMillis(Date.now() + JAM),
  subtes: [{ id: "pu", nama: "Penalaran Umum", durasiDetik: 1800 }],
  pengaturan: { acakSoal: false, acakOpsi: false, tampilkanHasil: "segera", tampilkanPembahasan: true },
  jumlahSoal: { pu: 0 },
});

// ---------------------------------------------------------------------------------------------
// Persiapan dan pembersihan
// ---------------------------------------------------------------------------------------------

before(async () => {
  assert.ok(process.env.FIREBASE_STORAGE_EMULATOR_HOST, "FIREBASE_STORAGE_EMULATOR_HOST tidak ada: jalankan dengan emulator storage");
  alur = await siapkanAlur();
  if (!process.env.STORAGE_EMULATOR_HOST) process.env.STORAGE_EMULATOR_HOST = `http://${process.env.FIREBASE_STORAGE_EMULATOR_HOST}`;
  appAdmin = mulaiAplikasiAdmin({ projectId: PROYEK, storageBucket: BUCKET }, `uji-siklus-penuh-${STEMPEL}`);
  dbA = firestoreAdmin(appAdmin);
  authA = authAdmin(appAdmin);
  bucket = storageAdmin(appAdmin).bucket();

  const akun = async (nama, namaLengkap, { profil, ...opsi } = {}) => {
    const a = { ...(await alur.akun(`sp-${nama}`, { ...opsi, profil: { nama: namaLengkap, ...profil } })), namaLengkap };
    semuaAkun.push(a);
    return a;
  };
  admin = await akun("admin", "Admin Contoh", { admin: true });
  const anak = { tanggalLahir: lahirUsia(16), kelas: "X", setujuWali: true };
  for (const [i, nama] of NAMA_PESERTA.entries()) {
    p.push(await akun(`peserta-${i + 1}`, nama, { profil: i === INDEKS_ANAK ? anak : {}, foto: fotoJpeg(i + 1) }));
  }
  tentorA = await akun("tentor-a", "Tono Pengajar", { jenjang: "s1" });
  tentorB = await akun("tentor-b", "Tina Pengajar", { jenjang: "s1" });
  fasilA = await akun("fasil-a", "Fafa Pendamping", { jenjang: "s1" });
  fasilB = await akun("fasil-b", "Fifi Pendamping", { jenjang: "s2" });
  belum = await akun("belum-verifikasi", "Belum Verifikasi", { terverifikasi: false });
  balap = await akun("balapan", "Balapan Contoh");
  tanpaFoto = await akun("tanpa-foto", "Tanpa Foto", { foto: false });

  // Keadaan awal untuk fase 12: Firestore baru dikosongkan `siapkanAlur`, jadi isinya hanya profil akun di atas.
  akarAwal = await hitungAkar(dbA);
  berkasAwal = await berkasDi(bucket);
});

after(async () => {
  // Pembersihan lewat Admin SDK, juga bila ada fase yang gagal di tengah jalan.
  const diam = (janji) => Promise.resolve(janji).catch(() => undefined);
  if (dbA) {
    for (const id of [pid, PID_LAIN]) {
      if (!id) continue;
      await diam(dbA.recursiveDelete(dbA.doc(`program/${id}`)));
      await diam(bucket.deleteFiles({ prefix: `foto/${id}/` }));
      await diam(bucket.deleteFiles({ prefix: `materi/${id}/` }));
    }
    for (const id of [UJIAN_HAPUS, UJIAN_LEPAS]) await diam(dbA.recursiveDelete(dbA.doc(`ujian/${id}`)));
    for (const id of [BANK_SETUJU, BANK_DRAF]) await diam(dbA.doc(`bank_soal/${id}`).delete());
    for (const a of semuaAkun) {
      await diam(dbA.doc(`keanggotaan/${a.uid}`).delete());
      await diam(dbA.doc(`pengguna/${a.uid}`).delete());
    }
    await diam(authA.deleteUsers(semuaAkun.map((a) => a.uid)));
  }
  await alur?.bersihkan();
  if (appAdmin) await tutupAplikasiAdmin(appAdmin);
});

// ---------------------------------------------------------------------------------------------
// 1. Admin menyiapkan dan menerbitkan program
// ---------------------------------------------------------------------------------------------

test("1. admin: simpan (struktur bawaan), buatPertemuan (42), aturJadwal, kesiapan, lalu terbit dengan tiga peran dibuka", async () => {
  const dibuat = await admin.panggil("kelolaProgram", {
    aksi: "simpan",
    jenis: "bimbel",
    perubahan: {
      judul: JUDUL,
      deskripsi: "Program contoh untuk tes siklus penuh.",
      fase: FASE,
      poin: POIN,
      panduan: { peserta: "Panduan peserta.", tentor: "Panduan tentor.", fasilitator: "Panduan fasilitator." },
    },
  });
  keluaranSah("kelolaProgram", dibuat, "simpan");
  pid = dibuat.programId;
  assert.ok(S.idDokumenAman(pid), "id program dibuat server");

  const draf = await baca(`program/${pid}`);
  assert.deepEqual(S.periksaBentukDokumen("program", draf, pid), []);
  assert.equal(draf.status, "draf");
  assert.equal(draf.jenis, "bimbel");
  assert.deepEqual(draf.kelas, KELAS, "struktur bawaan: dua kelas");
  assert.deepEqual(draf.mapel.map((m) => m.id), MAPEL, "struktur bawaan: tujuh mapel UTBK");
  assert.deepEqual(draf.fase, FASE);
  assert.equal(ms(draf.berakhir), S.batasBerakhirMinimalMs(FASE[2].selesai, POIN.abstrakHari), "berakhir bawaan = batas minimal dari fase terakhir");
  assert.equal(draf.pertemuanDibuat, false);
  assert.deepEqual([draf.jumlahPendaftar, draf.jumlahTentor, draf.jumlahFasilitator], [0, 0, 0]);
  assert.equal(draf.dibuatOleh, admin.uid);

  // Belum ada pertemuan: gerbang terbit memblokir, dan simpan menolak menerbitkan.
  const k0 = await kelolaProgram(admin, "kesiapan");
  keluaranSah("kelolaProgram", k0, "kesiapan");
  assert.equal(k0.tahap, "terbit");
  assert.deepEqual(kode(k0.blokir), ["kuotaPeserta", "pertemuanBelumDibuat"]);
  const tanpaJenjang = { status: "terbit", kuota: 50 };
  await harusGagal(kelolaProgram(admin, "simpan", { perubahan: tanpaJenjang }), "invalid-argument", "Centang status yang boleh mendaftar sebagai peserta sebelum program diterbitkan. Isi dulu di langkah Pendaftaran.", "terbit tanpa jenjang");
  const berjenjang = { ...tanpaJenjang, pendaftaran: { ...draf.pendaftaran, peserta: { ...draf.pendaftaran.peserta, jenjang: ["sma"] } } };
  await harusGagal(kelolaProgram(admin, "simpan", { perubahan: berjenjang }), "failed-precondition", /^Program belum siap diterbitkan: /, "terbit sebelum pertemuan dibuat");
  await harusGagal(kelolaProgram(p[0], "buatPertemuan"), "permission-denied", "Hanya admin yang boleh melakukan ini.", "buatPertemuan oleh bukan admin");

  const bp = await kelolaProgram(admin, "buatPertemuan");
  assert.deepEqual(bp, { dibuat: 42, ada: 0, dihapus: 0, peringatan: [] });
  assert.equal((await koleksi(P("slot"))).length, 14);
  assert.equal((await koleksi(P("pertemuan"))).length, 42);
  assert.equal((await baca(`program/${pid}`)).pertemuanDibuat, true);

  const jadwal = jadwalLengkap();
  assert.equal(jadwal.length, 42);
  const aj = await kelolaProgram(admin, "aturJadwal", { pertemuan: jadwal });
  keluaranSah("kelolaProgram", aj, "aturJadwal");
  assert.deepEqual(aj, { diterapkan: 42, peringatan: [] }, "tidak ada bentrok kelas; belum ada orang di slot");
  for (const id of ["A_pu_1", "B_pu_1"]) {
    const t = await baca(P(`pertemuan/${id}`));
    assert.deepEqual([ms(t.mulai), ms(t.selesai)], [MULAI_HARI_INI, SELESAI_HARI_INI], id);
    assert.deepEqual([t.absenDibuka, t.bukaKe, t.linkRekaman], [false, 0, ""], id);
  }
  const semuaPertemuan = await koleksi(P("pertemuan"));
  assert.ok(semuaPertemuan.every((t) => t.mulai !== null && t.selesai !== null), "semua pertemuan berjadwal");
  assert.equal(semuaPertemuan.filter((t) => ms(t.mulai) > Date.now()).length, 40, "40 pertemuan di masa depan");

  // Struktur siap; yang tersisa hanya pengaturan pendaftaran. Dari itu hanya kuota peserta yang menahan terbit.
  const k1 = await kelolaProgram(admin, "kesiapan");
  assert.equal(k1.tahap, "terbit");
  assert.deepEqual(kode(k1.blokir), ["kuotaPeserta"]);
  for (const butir of ["waktuDaftarTentor", "kuotaTentor", "waktuDaftarFasilitator", "kuotaFasilitator"]) {
    assert.ok(kode(k1.peringatan).includes(butir), `peringatan ${butir}`);
  }

  assert.deepEqual(draf.pendaftaran.peserta.pertanyaan.map((q) => [q.id, q.jenis, q.wajib]), [["motivasi", "teks", true]], "pertanyaan bawaan (A-165)");
  const peserta = { info: "", jenjang: ["sma", "gapYear"], pertanyaan: [...draf.pendaftaran.peserta.pertanyaan, PERTANYAAN_BUKTI] };
  const staf = { buka: STEMPEL - JAM, tutup: STEMPEL + 7 * HARI, kuota: 5, info: "", jenjang: ["s1", "s2"], pertanyaan: [PERTANYAAN_BUKTI] };
  const terbit = {
    status: "terbit",
    kuota: 50,
    buka: STEMPEL - JAM,
    tutup: STEMPEL + 7 * HARI,
    pendaftaran: { peserta, tentor: staf, fasilitator: staf },
  };
  // Token konkurensi dibaca dengan Admin SDK: `toMillis()` Admin membulatkan ke bawah seperti server, SDK web tidak.
  const token = (await dbA.doc(`program/${pid}`).get()).get("diperbarui").toMillis();
  await harusGagal(kelolaProgram(admin, "simpan", { perubahan: terbit, diperbaruiMs: token - 1 }), "failed-precondition", "Data sudah diubah orang lain. Muat ulang.", "token konkurensi basi");
  const r = await kelolaProgram(admin, "simpan", { perubahan: terbit, diperbaruiMs: token });
  assert.equal(r.programId, pid);

  const program = await baca(`program/${pid}`);
  assert.deepEqual(S.periksaBentukDokumen("program", program, pid), []);
  assert.equal(program.status, "terbit");
  assert.equal(program.kuota, 50);
  assert.equal(ms(program.pendaftaran.tentor.buka), STEMPEL - JAM);
  assert.equal(program.pendaftaran.fasilitator.kuota, 5);
  assert.equal(program.pertemuanDibuat, true, "penanda server tidak tertimpa simpan");

  const k2 = await kelolaProgram(admin, "kesiapan");
  assert.equal(k2.tahap, "mulaiKelas");
  assert.deepEqual(k2.blokir, []);
  assert.deepEqual(kode(k2.peringatan), ["pertemuanTanpaMeet", "slotTanpaFasilitator", "slotTanpaTentor"]);

  // Program terbit terbaca akun portal sah lewat rules.
  assert.equal((await getDoc(doc(p[0].db, `program/${pid}`))).data().judul, JUDUL);
});

// ---------------------------------------------------------------------------------------------
// 2. Pendaftaran
// ---------------------------------------------------------------------------------------------

test("2. pendaftaran: 7 peserta (satu di bawah 18 dengan izin orang tua), 2 tentor, 2 fasilitator dengan foto; penolakan dan balapan", async () => {
  // Ditolak lebih dulu: email belum terverifikasi, anak tanpa izin orang tua, tanpa foto profil, dan jenjang yang tidak diterima.
  await harusGagal(daftar(belum, pid, dataPeserta()), "failed-precondition", "Verifikasi email kamu terlebih dahulu.", "email belum terverifikasi");
  const anak = p[INDEKS_ANAK];
  await harusGagal(daftar(anak, pid, dataPeserta()), "invalid-argument", "Persetujuan orang tua atau wali wajib untuk pendaftar di bawah 18 tahun.", "tanpa izin");
  await harusGagal(daftar(tanpaFoto, pid, dataPeserta()), "failed-precondition", "Foto profil belum ada. Unggah di halaman Profil lebih dulu.", "tanpa foto");
  await harusGagal(daftar(tentorA, pid, dataPeserta()), "failed-precondition", "Status pendidikan di profilmu tidak diterima untuk pendaftaran ini.", "jenjang tidak diterima");
  for (const akun of [belum, anak, tanpaFoto, tentorA]) {
    assert.equal(await baca(P(`pendaftar/${akun.uid}`)), undefined);
    assert.equal(await baca(`keanggotaan/${akun.uid}`), undefined);
    assert.deepEqual(await berkasDi(bucket, `foto/${pid}/${akun.uid}/`), [], "foto dan berkas jawaban tidak tertinggal setelah ditolak");
  }

  // Pendaftaran berurutan (urutan `dibuat` dipakai bagiKelas).
  for (const [i, akun] of p.entries()) {
    const data = i === INDEKS_ANAK ? dataPesertaAnak() : dataPeserta();
    const r = await daftar(akun, pid, data);
    keluaranSah("daftarProgram", r);
    assert.deepEqual(r, { status: "menunggu" }, `peserta ${i + 1}: seleksi manual`);
  }
  for (const [akun, peran] of [[tentorA, "tentor"], [tentorB, "tentor"], [fasilA, "fasilitator"], [fasilB, "fasilitator"]]) {
    assert.deepEqual(await daftar(akun, pid, dataStaf(), { peran }), { status: "menunggu" }, akun.namaLengkap);
  }

  const program = await baca(`program/${pid}`);
  assert.deepEqual([program.jumlahPendaftar, program.jumlahTentor, program.jumlahFasilitator], [7, 2, 2]);
  const pendaftar = await koleksi(P("pendaftar"));
  assert.equal(pendaftar.length, 11);
  for (const d of pendaftar) {
    assert.deepEqual(S.periksaBentukDokumen("pendaftar", (({ id: _id, ...isi }) => isi)(d), d.id), [], d.id);
    assert.equal(d.status, "menunggu");
    assert.equal(d.fotoPath, jalurFoto(pid, d.id));
    assert.equal(await adaFoto(pid, d.id), true, `foto ${d.id}`);
    const unggahan = d.data.isian.bukti.berkas;
    assert.match(unggahan.path, new RegExp(`^foto/${pid}/${d.id}/tanya_bukti_[0-9a-f]{20}$`), d.id);
    assert.deepEqual(await berkasDi(bucket, `foto/${pid}/${d.id}/`), [jalurFoto(pid, d.id), unggahan.path].sort(), d.id);
    const anggota = await baca(`keanggotaan/${d.id}`);
    assert.deepEqual([anggota.programId, anggota.peran, anggota.status, anggota.kelas], [pid, d.peran, "menunggu", null]);
  }
  const dokAnak = await baca(P(`pendaftar/${anak.uid}`));
  assert.deepEqual([dokAnak.data.setuju.izinOrangTua, dokAnak.data.setuju.versi], [true, S.VERSI_KEBIJAKAN]);
  // Salinan profil dan jawaban (A-163, A-165).
  assert.deepEqual([dokAnak.data.nama, dokAnak.data.jenjang, dokAnak.data.sekolah, dokAnak.data.kelas], [anak.namaLengkap, "sma", "SMAN 1 Dukun", "X"]);
  assert.deepEqual(dokAnak.data.isian.motivasi, { teks: MOTIVASI });
  const dokTentor = await baca(P(`pendaftar/${tentorA.uid}`));
  assert.deepEqual([dokTentor.data.kampus, dokTentor.data.jurusan, dokTentor.data.angkatan], ["Universitas Contoh", "Teknik Sipil", "2022"]);
  assert.ok(ms(dokAnak.data.setuju.pada) > STEMPEL - MENIT, "setuju.pada ditulis server");
  assert.equal((await baca(P(`pendaftar/${tentorA.uid}`))).peran, "tentor");

  // Foto hanya lewat server: pemilik mengambil fotonya sendiri, orang lain tidak.
  const foto = await p[0].panggil("ambilFoto", { programId: pid });
  assert.deepEqual(foto, fotoJpeg(1));
  await harusGagal(p[1].panggil("ambilFoto", { programId: pid, uid: p[0].uid }), "permission-denied", "Hanya admin atau pemilik yang boleh melihat foto.", "foto orang lain");

  // Peran kedua di program yang sama ditolak, tanpa menimpa foto dan data yang ada.
  await harusGagal(
    daftar(p[0], pid, dataStaf(), { peran: "tentor" }),
    "failed-precondition",
    "Kamu sudah mendaftar sebagai peserta di program ini.",
    "peran kedua",
  );
  assert.equal((await baca(P(`pendaftar/${p[0].uid}`))).peran, "peserta");
  assert.deepEqual(await unduhFoto(pid, p[0].uid), Buffer.from(fotoJpeg(1).base64, "base64"), "foto lama tidak tertimpa panggilan yang ditolak");
  assert.equal((await berkasDi(bucket, `foto/${pid}/${p[0].uid}/`)).length, 2, "panggilan yang ditolak tidak meninggalkan berkas");

  // Program bimbel LAIN yang terbit (program uji yang disemai; hanya dipakai untuk kunci satu-program dan balapan).
  const dasar = fixtureSah("program", "bimbel lengkap 7 mapel 2 kelas 3 fase").data;
  const jendela = { buka: Timestamp.fromMillis(Date.now() - JAM), tutup: Timestamp.fromMillis(Date.now() + HARI) };
  await alur.seed((db) =>
    setDoc(doc(db, `program/${PID_LAIN}`), {
      ...dasar,
      judul: JUDUL_LAIN,
      uji: true,
      status: "terbit",
      ...jendela,
      kuota: 50,
      seleksi: "manual",
      jumlahPendaftar: 0,
      jumlahTentor: 0,
      jumlahFasilitator: 0,
      berakhir: Timestamp.fromMillis(Date.now() + 90 * HARI),
      pendaftaran: {
        peserta: { info: "", pertanyaan: [], jenjang: ["sma"] },
        tentor: { ...dasar.pendaftaran.tentor, ...jendela, kuota: 5 },
        fasilitator: { ...dasar.pendaftaran.fasilitator, ...jendela, kuota: 5 },
      },
    }),
  );
  await harusGagal(daftar(p[0], PID_LAIN, dataPeserta()), "failed-precondition", `Kamu masih terdaftar di program lain: ${JUDUL}.`, "program lain");
  assert.equal(await baca(`program/${PID_LAIN}/pendaftar/${p[0].uid}`), undefined);
  assert.equal(await adaFoto(PID_LAIN, p[0].uid), false);
  assert.equal((await baca(`keanggotaan/${p[0].uid}`)).programId, pid);

  // Satu akun mendaftar ke dua program SERENTAK: keadaan akhir tepat satu pendaftaran (siapa yang menang tidak ditegaskan).
  const tujuan = [pid, PID_LAIN];
  const coba = (programId) => galat(daftar(balap, programId, dataPeserta()));
  let akhir = await Promise.all(tujuan.map(coba));
  for (let i = 0; i < 6 && akhir.some((g) => g !== null && ["aborted", "already-exists"].includes(g.code)); i++) {
    // Galat balapan sementara ("Server sedang sibuk.") diulang seperti klien sungguhan.
    akhir = await Promise.all(akhir.map((g, n) => (g !== null && ["aborted", "already-exists"].includes(g.code) ? coba(tujuan[n]) : g)));
  }
  assert.equal(akhir.filter((g) => g === null).length, 1, `tepat satu menang: ${JSON.stringify(akhir)}`);
  const menang = tujuan[akhir.indexOf(null)];
  const kalah = tujuan[1 - akhir.indexOf(null)];
  assert.equal(akhir[tujuan.indexOf(kalah)].code, "failed-precondition", JSON.stringify(akhir));
  assert.match(akhir[tujuan.indexOf(kalah)].message, /^Kamu masih terdaftar di program lain: /);
  assert.equal((await baca(`keanggotaan/${balap.uid}`)).programId, menang);
  assert.notEqual(await baca(`program/${menang}/pendaftar/${balap.uid}`), undefined);
  assert.equal(await baca(`program/${kalah}/pendaftar/${balap.uid}`), undefined);
  assert.deepEqual([await adaFoto(menang, balap.uid), await adaFoto(kalah, balap.uid)], [true, false]);
  assert.equal((await baca(`program/${pid}`)).jumlahPendaftar + (await baca(`program/${PID_LAIN}`)).jumlahPendaftar, 8, "penghitung naik tepat satu");

  // Pemenang membatalkan (masih menunggu): pendaftar, keanggotaan, foto, dan penghitung kembali.
  assert.deepEqual(await balap.panggil("batalDaftarProgram", { programId: menang }), { dibatalkan: true });
  assert.equal(await baca(`program/${menang}/pendaftar/${balap.uid}`), undefined);
  assert.equal(await baca(`keanggotaan/${balap.uid}`), undefined);
  assert.equal(await adaFoto(menang, balap.uid), false);
  assert.equal((await baca(`program/${PID_LAIN}`)).jumlahPendaftar, 0);

  // Program lain (uji, tanpa pendaftar) dibuang supaya sisa skenario hanya memuat satu program.
  const hapus = await admin.panggil("hapusProgram", { programId: PID_LAIN, konfirmasi: JUDUL_LAIN });
  assert.equal(hapus.dihapus, true);
  assert.equal(await baca(`program/${PID_LAIN}`), undefined);

  const sesudah = await baca(`program/${pid}`);
  assert.deepEqual([sesudah.jumlahPendaftar, sesudah.jumlahTentor, sesudah.jumlahFasilitator], [7, 2, 2]);
  assert.equal((await koleksi(P("pendaftar"))).length, 11);
});

// ---------------------------------------------------------------------------------------------
// 3. Seleksi, kelas, dan penempatan
// ---------------------------------------------------------------------------------------------

test("3. kelolaPendaftar: putuskan (terima, tolak satu), bagiKelas, aturSlot; keanggotaan, penghitung, kesiapan", async () => {
  const staf = [tentorA, tentorB, fasilA, fasilB];
  const keputusan = [
    { uid: p[0].uid, status: "diterima", kelas: "A" },
    { uid: p[1].uid, status: "diterima", kelas: "A" },
    { uid: p[2].uid, status: "diterima" },
    { uid: p[3].uid, status: "diterima", kelas: "B" },
    { uid: p[4].uid, status: "diterima", kelas: "B" },
    { uid: p[5].uid, status: "diterima" },
    { uid: p[6].uid, status: "ditolak" },
    ...staf.map((s) => ({ uid: s.uid, status: "diterima" })),
  ];
  await harusGagal(kelolaPendaftar(tentorA, "putuskan", { keputusan }), "permission-denied", "Hanya admin yang boleh melakukan ini.", "putuskan oleh bukan admin");
  const r = await kelolaPendaftar(admin, "putuskan", { keputusan });
  keluaranSah("kelolaPendaftar", r, "putuskan");
  assert.deepEqual(
    r.hasil.map((h) => [h.uid, h.ok]).sort(),
    keputusan.map((k) => [k.uid, true]).sort(),
    JSON.stringify(r.hasil),
  );

  let program = await baca(`program/${pid}`);
  assert.deepEqual([program.jumlahPendaftar, program.jumlahTentor, program.jumlahFasilitator], [6, 2, 2], "yang ditolak keluar dari penghitung");
  const tolak = await baca(P(`pendaftar/${p[6].uid}`));
  assert.deepEqual([tolak.status, tolak.kelas, tolak.diputuskanOleh], ["ditolak", null, admin.uid]);
  assert.equal(await baca(`keanggotaan/${p[6].uid}`), undefined, "ditolak: tanpa keanggotaan");
  await harusGagal(daftar(p[6], pid, dataPeserta()), "failed-precondition", "Pendaftaranmu di program ini tidak diterima.", "ditolak lengket");
  for (const i of [0, 1, 3, 4]) {
    const anggota = await baca(`keanggotaan/${p[i].uid}`);
    assert.deepEqual([anggota.status, anggota.kelas, anggota.nama], ["diterima", i < 2 ? "A" : "B", p[i].namaLengkap]);
  }

  const k0 = await kelolaProgram(admin, "kesiapan");
  assert.ok(kode(k0.peringatan).includes("pesertaTanpaKelas"));
  assert.match(k0.peringatan.find((b) => b.kode === "pesertaTanpaKelas").pesan, /^2 peserta diterima/);

  assert.deepEqual(await kelolaPendaftar(admin, "bagiKelas"), { dibagi: 2 });
  assert.deepEqual(await kelolaPendaftar(admin, "bagiKelas"), { dibagi: 0 }, "idempoten");
  const kelasDari = {};
  for (const i of [0, 1, 2, 3, 4, 5]) {
    const anggota = await baca(`keanggotaan/${p[i].uid}`);
    const dokPendaftar = await baca(P(`pendaftar/${p[i].uid}`));
    assert.equal(anggota.kelas, dokPendaftar.kelas, "kelas di keanggotaan dan pendaftar sama");
    kelasDari[i] = anggota.kelas;
  }
  assert.deepEqual([kelasDari[2], kelasDari[5]].sort(), ["A", "B"], "dua peserta tanpa kelas dibagi seimbang: 3 dan 3");
  a1 = p[0];
  a2 = p[1];
  a3 = kelasDari[2] === "A" ? p[2] : p[5];
  b1 = p[3];
  b2 = p[4];
  b3 = kelasDari[2] === "A" ? p[5] : p[2];

  // Penempatan: semua-atau-tidak. Peserta tidak bisa dijadikan tentor, dan panggilan yang ditolak tidak mengubah slot mana pun.
  await harusGagal(
    kelolaPendaftar(admin, "aturSlot", { slot: [{ slotId: "A_pu", tentor: [tentorA.uid], fasilitator: [] }, { slotId: "A_pk", tentor: [a1.uid], fasilitator: [] }] }),
    "failed-precondition",
    `${a1.namaLengkap} belum diterima sebagai tentor.`,
    "peserta di slot tentor",
  );
  assert.deepEqual((await baca(P("slot/A_pu"))).tentorUid, []);

  const slot = KELAS.flatMap((kelas) =>
    MAPEL.map((mapel) => ({
      slotId: S.idSlot(kelas, mapel),
      tentor: [kelas === "A" ? tentorA.uid : tentorB.uid],
      fasilitator: [kelas === "A" ? fasilA.uid : fasilB.uid],
    })),
  );
  const as = await kelolaPendaftar(admin, "aturSlot", { slot });
  keluaranSah("kelolaPendaftar", as, "aturSlot");
  assert.equal(as.diperbarui, 14);
  const slotApu = await baca(P("slot/A_pu"));
  assert.deepEqual(S.periksaBentukDokumen("slot", slotApu, "A_pu"), []);
  assert.deepEqual(slotApu.tentor, [{ uid: tentorA.uid, nama: "Tono Pengajar" }], "nama lengkap tampil (setuju.tampilTim)");
  assert.deepEqual([slotApu.tentorUid, slotApu.fasilitatorUid], [[tentorA.uid], [fasilA.uid]]);
  assert.deepEqual((await baca(P("slot/B_pm"))).fasilitatorUid, [fasilB.uid]);
  for (const s of staf) {
    const anggota = await baca(`keanggotaan/${s.uid}`);
    assert.deepEqual([anggota.status, anggota.kelas], ["diterima", null]);
    assert.deepEqual([...anggota.mapel].sort(), [...MAPEL].sort(), "keanggotaan.mapel diturunkan dari slot");
  }

  program = await baca(`program/${pid}`);
  assert.deepEqual([program.jumlahPendaftar, program.jumlahTentor, program.jumlahFasilitator], [6, 2, 2]);
  const k1 = await kelolaProgram(admin, "kesiapan");
  assert.equal(k1.tahap, "mulaiKelas");
  assert.deepEqual(kode(k1.peringatan), ["pertemuanTanpaMeet"], "tinggal tautan Meet (dipasang fasilitator; A-107)");
});

// ---------------------------------------------------------------------------------------------
// 4. Meet dan rekaman (klien beraturan)
// ---------------------------------------------------------------------------------------------

test("4. fasilitator memasang Meet dan linkRekaman lewat klien beraturan; hak baca dan tulis mengikuti keanggotaan dan slot", async () => {
  // Tulisan ini lewat SDK web dengan rules terpasang, jadi yang diuji adalah rules terhadap slot dan keanggotaan yang
  // DIHASILKAN callable di fase 3 (matriks lengkap dan vektor tautan ada di rules-bimbel-matriks.test.mjs).
  const meet = (akun, id, tautan = `https://meet.google.com/sp-${id.toLowerCase().replaceAll("_", "-")}`) =>
    setDoc(doc(akun.db, P(`meet/${id}`)), { tautan, diperbarui: serverTimestamp(), diperbaruiOleh: akun.uid });
  for (const mapel of MAPEL) {
    await meet(fasilA, S.idPertemuan("A", mapel, 1));
    await meet(fasilB, S.idPertemuan("B", mapel, 1));
  }
  await harusDitolakRules(meet(fasilA, "B_pu_1"), "fasilitator kelas A menulis Meet kelas B");
  await harusDitolakRules(meet(tentorA, "A_pu_2"), "tentor menulis Meet");
  await harusDitolakRules(meet(a1, "A_pu_2"), "peserta menulis Meet");
  await harusDitolakRules(meet(fasilA, "A_pu_2", "https://contoh.id/bukan-meet"), "tautan bukan host Meet");

  assert.equal((await getDoc(doc(a1.db, P("meet/A_pu_1")))).data().tautan, "https://meet.google.com/sp-a-pu-1", "peserta diterima membaca Meet");
  assert.equal((await getDoc(doc(tentorB.db, P("meet/B_pu_1")))).exists(), true, "tentor diterima membaca Meet");
  await harusDitolakRules(getDoc(doc(p[6].db, P("meet/A_pu_1"))), "pendaftar ditolak membaca Meet");
  await harusDitolakRules(getDoc(doc(balap.db, P("meet/A_pu_1"))), "bukan anggota membaca Meet");

  const rekaman = (akun, id, linkRekaman) =>
    updateDoc(doc(akun.db, P(`pertemuan/${id}`)), { linkRekaman, diperbarui: serverTimestamp(), diperbaruiOleh: akun.uid });
  await rekaman(fasilA, "A_pu_1", REKAMAN.A_pu_1);
  await rekaman(fasilB, "B_pu_1", REKAMAN.B_pu_1);
  await harusDitolakRules(rekaman(fasilA, "B_pu_1", "https://youtu.be/sp-salah-kelas"), "rekaman kelas lain");
  await harusDitolakRules(rekaman(fasilA, "A_ppu_1", "https://meet.google.com/abc-defg-hij"), "tautan Meet di linkRekaman");
  await harusDitolakRules(updateDoc(doc(fasilA.db, P("pertemuan/A_pu_1")), { bukaKe: 5, diperbarui: serverTimestamp(), diperbaruiOleh: fasilA.uid }), "kolom server");

  const t = await baca(P("pertemuan/A_pu_1"));
  assert.deepEqual([t.linkRekaman, t.diperbaruiOleh, ms(t.mulai), t.bukaKe], [REKAMAN.A_pu_1, fasilA.uid, MULAI_HARI_INI, 0]);
  assert.equal((await baca(P("pertemuan/B_pu_1"))).linkRekaman, REKAMAN.B_pu_1);
  assert.equal((await koleksi(P("meet"))).length, 14);

  const k = await kelolaProgram(admin, "kesiapan");
  assert.deepEqual([k.tahap, k.blokir, k.peringatan], ["mulaiKelas", [], []], "program siap berjalan");
});

// ---------------------------------------------------------------------------------------------
// 5. Hari kelas A_pu_1
// ---------------------------------------------------------------------------------------------

test("5. hari kelas A_pu_1: buka, kodeAbsen, absen, kunci percobaan, tutup dan buka ulang, bonus, manual, hapusHadir, skor, hitungUlangSkor", async () => {
  const T = "A_pu_1";
  const TIDAK_SAH = "Kode tidak valid atau sudah kedaluwarsa.";
  const TUTUP = "Absen belum dibuka atau sudah ditutup.";

  // Sebelum dibuka.
  await harusGagal(absen(a1, T, { token: "A".repeat(16) }), "failed-precondition", TUTUP, "sebelum dibuka", "absenTutup");
  await harusGagal(presensi(tentorA, "buka", T), "permission-denied", "Hanya fasilitator kelas ini yang bisa membuka absen.", "tentor membuka");
  await harusGagal(presensi(fasilB, "buka", T), "permission-denied", "Hanya fasilitator kelas ini yang bisa membuka absen.", "fasilitator kelas lain membuka");

  // Buka (kelas baru selesai 5 menit lalu: masih di dalam jendela selesai + 180 menit) dan klik ganda.
  const buka = await presensi(fasilA, "buka", T);
  keluaranSah("kelolaPresensi", buka, "buka");
  assert.deepEqual([buka.absenDibuka, buka.bukaKe], [true, 1]);
  assert.ok(Math.abs(buka.absenSampaiMs - (Date.now() + POIN.absenMenit * MENIT)) < 2 * MENIT, "absenSampai = sekarang + absenMenit");
  assert.deepEqual(await presensi(fasilA, "buka", T), buka, "klik ganda tidak memutar rahasia");
  const rahasia1 = await bacaRahasia(T);
  assert.deepEqual([rahasia1.bukaKe, rahasia1.periodeDetik], [1, POIN.kodeDetik], "periode di-snapshot dari poin.kodeDetik");
  await harusDitolakRules(getDoc(doc(fasilA.db, P(`pertemuan/${T}/rahasia/kunci`))), "rahasia tidak terbaca klien");

  const ka = await kodeAbsen(fasilA, T);
  keluaranSah("kodeAbsen", ka);
  assert.deepEqual([ka.periodeDetik, ka.bukaKe, ka.absenSampaiMs, ka.daftar.length], [POIN.kodeDetik, 1, buka.absenSampaiMs, 6]);
  const w0 = KJ.nomorJendela(ka.daftar[0].mulaiMs, ka.periodeDetik);
  assert.deepEqual(KJ.turunkanKode(rahasia1.kunci, T, 1, w0), { token: ka.daftar[0].token, kode: ka.daftar[0].kode }, "kode layar = turunan rahasia (protokol bagian 9)");
  await harusGagal(kodeAbsen(a1, T), "permission-denied", "Hanya fasilitator kelas ini yang bisa menampilkan kode absen.", "peserta meminta kode");

  // Absen dengan token: poin hadir.
  const h1 = await absen(a1, T, { token: (await kodeKini(fasilA, T)).token });
  keluaranSah("absen", h1);
  assert.deepEqual([h1.status, h1.poin, h1.lintas, h1.totalPoin, h1.peringkat], ["berhasil", 10, false, 10, 1]);
  const dokAbsen = await baca(P(`absen/${T}_${a1.uid}`));
  assert.deepEqual(S.periksaBentukDokumen("absen", dokAbsen, `${T}_${a1.uid}`), []);
  assert.deepEqual(
    [dokAbsen.uid, dokAbsen.pertemuanId, dokAbsen.mapel, dokAbsen.fase, dokAbsen.kelasAsal, dokAbsen.kelasPertemuan, dokAbsen.lintasKelas, dokAbsen.poinDasar, dokAbsen.poinBonus],
    [a1.uid, T, "pu", 1, "A", "A", false, 10, 0],
  );
  assert.equal("nama" in dokAbsen, false, "absen tanpa nama (invarian 12)");
  assert.deepEqual(ringkasSkor(await baca(P(`skor/${a1.uid}`))), skorHarap(a1, "A", [10, 1, 0, 0, 0, 0]));

  // Lintas kelas: peserta kelas B hadir di kelas A dan mendapat tambahan lintasKelas.
  const h2 = await absen(b1, T, { token: (await kodeKini(fasilA, T)).token });
  assert.deepEqual([h2.status, h2.poin, h2.lintas, h2.totalPoin, h2.peringkat], ["berhasil", 12, true, 12, 1]);
  const lintas = await baca(P(`absen/${T}_${b1.uid}`));
  assert.deepEqual([lintas.kelasAsal, lintas.kelasPertemuan, lintas.lintasKelas, lintas.poinDasar], ["B", "A", true, 12]);

  // Scan ganda idempoten.
  const skorSebelum = await baca(P(`skor/${a1.uid}`));
  const h3 = await absen(a1, T, { token: (await kodeKini(fasilA, T)).token });
  assert.deepEqual([h3.status, h3.poin, h3.totalPoin], ["sudahAbsen", 10, 10]);
  assert.deepEqual(await baca(P(`skor/${a1.uid}`)), skorSebelum, "scan kedua tidak menulis skor");
  assert.equal((await koleksi(P("absen"))).length, 2);

  // Bukan peserta: staf dan pendaftar yang ditolak.
  const token = (await kodeKini(fasilA, T)).token;
  await harusGagal(absen(tentorA, T, { token }), "permission-denied", "Hanya peserta program ini yang bisa absen.", "tentor absen", "bukanPeserta");
  await harusGagal(absen(p[6], T, { token }), "permission-denied", "Hanya peserta program ini yang bisa absen.", "ditolak absen", "bukanAnggota");

  // Kode 6 digit salah berulang: lima kali lalu terkunci, juga untuk token yang benar.
  const salah = await kodeSalah(T);
  for (let i = 1; i <= 5; i++) {
    await harusGagal(absen(a2, T, { kode: salah }), "failed-precondition", TIDAK_SAH, `kode salah ke-${i}`, "kodeTidakValid");
  }
  const kunci = await baca(P(`pertemuan/${T}/coba/${a2.uid}`));
  assert.deepEqual([kunci.totalTebakan, kunci.jumlahKunci, kunci.bukaKe], [5, 1, 1]);
  assert.ok(ms(kunci.sampai) > Date.now() + 4 * MENIT, "terkunci 5 menit");
  const gKunci = await harusGagal(absen(a2, T, { token: (await kodeKini(fasilA, T)).token }), "resource-exhausted", "Terlalu banyak percobaan. Coba lagi dalam 5 menit.", "token benar saat terkunci", "terkunci");
  assert.ok(gKunci.details.sisaDetik > 240 && gKunci.details.sisaDetik <= 300, `sisaDetik ${gKunci.details.sisaDetik}`);
  assert.equal(await baca(P(`absen/${T}_${a2.uid}`)), undefined);
  await harusDitolakRules(getDoc(doc(a2.db, P(`pertemuan/${T}/coba/${a2.uid}`))), "penghitung percobaan tidak terbaca klien");
  // Admin mereset kunci (fasilitator tidak boleh), lalu kode 6 digit yang benar diterima.
  await harusGagal(presensi(fasilA, "resetCoba", T, { uid: a2.uid }), "permission-denied", "Hanya admin yang boleh melakukan ini.", "resetCoba oleh fasilitator");
  assert.deepEqual(await presensi(admin, "resetCoba", T, { uid: a2.uid }), { direset: 1 });
  const h4 = await absen(a2, T, { kode: (await kodeKini(fasilA, T)).kode });
  assert.deepEqual([h4.status, h4.poin, h4.lintas, h4.totalPoin], ["berhasil", 10, false, 10]);

  // Satu tebakan salah dicatat; token dua jendela lalu ditolak TANPA dihitung.
  await harusGagal(absen(a3, T, { kode: salah }), "failed-precondition", TIDAK_SAH, "satu kode salah", "kodeTidakValid");
  const tokenLampau = KJ.turunkanKode(rahasia1.kunci, T, 1, KJ.nomorJendela(Date.now(), POIN.kodeDetik) - 2).token;
  await harusGagal(absen(a3, T, { token: tokenLampau }), "failed-precondition", TIDAK_SAH, "token dua jendela lalu", "kodeTidakValid");
  const cobaA3 = await baca(P(`pertemuan/${T}/coba/${a3.uid}`));
  assert.deepEqual([cobaA3.totalTebakan, cobaA3.gagalBeruntun], [1, 1], "token salah tidak dihitung");

  // Tutup: token yang masih sah ditolak absenTutup.
  const tokenBuka1 = (await kodeKini(fasilA, T)).token;
  await harusGagal(presensi(tentorA, "tutup", T), "permission-denied", "Hanya fasilitator kelas ini yang bisa menutup absen.", "tentor menutup");
  assert.deepEqual(await presensi(fasilA, "tutup", T), { ditutup: true });
  assert.equal((await baca(P(`pertemuan/${T}`))).absenDibuka, false);
  await harusGagal(absen(a3, T, { token: tokenBuka1 }), "failed-precondition", TUTUP, "setelah ditutup", "absenTutup");
  assert.notEqual(await galat(kodeAbsen(fasilA, T)), null, "kodeAbsen ditolak saat absen tertutup");

  // Buka ulang: bukaKe naik, rahasia baru, token pembukaan lama ditolak, token baru diterima.
  const buka2 = await presensi(fasilA, "buka", T);
  assert.deepEqual([buka2.absenDibuka, buka2.bukaKe], [true, 2]);
  const rahasia2 = await bacaRahasia(T);
  assert.equal(rahasia2.bukaKe, 2);
  assert.notEqual(rahasia2.kunci, rahasia1.kunci, "rahasia diputar");
  assert.equal((await baca(P(`pertemuan/${T}`))).bukaKe, 2);
  await harusGagal(absen(a3, T, { token: tokenBuka1 }), "failed-precondition", TIDAK_SAH, "token pembukaan lama", "kodeTidakValid");
  const baru = await kodeAbsen(fasilA, T);
  assert.equal(baru.bukaKe, 2);
  const h5 = await absen(a3, T, { token: baru.daftar[0].token });
  assert.deepEqual([h5.status, h5.poin, h5.lintas], ["berhasil", 10, false]);
  assert.notEqual(await baca(P(`pertemuan/${T}/coba/${a3.uid}`)), undefined, "dokumen coba tetap ada (dipakai fase 8)");
  // Satu tebakan salah dari b2 pada pembukaan kedua: penghitungnya dibiarkan sampai retensi (fase 10).
  await harusGagal(absen(b2, T, { kode: await kodeSalah(T) }), "failed-precondition", TIDAK_SAH, "kode salah b2", "kodeTidakValid");
  assert.deepEqual([(await baca(P(`pertemuan/${T}/coba/${b2.uid}`))).totalTebakan, (await baca(P(`pertemuan/${T}/coba/${b2.uid}`))).bukaKe], [1, 2]);

  // Bonus: nilai mutlak, idempoten, dibatasi bonusMaks, hanya untuk yang sudah absen.
  assert.deepEqual(await presensi(fasilA, "bonus", T, { daftar: [{ uid: a1.uid, bonus: 3 }] }), { diperbarui: 1 });
  await presensi(fasilA, "bonus", T, { daftar: [{ uid: a1.uid, bonus: 3 }] });
  const berbonus = await baca(P(`absen/${T}_${a1.uid}`));
  assert.deepEqual([berbonus.poinDasar, berbonus.poinBonus, berbonus.bonusOlehUid], [10, 3, fasilA.uid]);
  await harusGagal(presensi(fasilA, "bonus", T, { daftar: [{ uid: a1.uid, bonus: 6 }] }), "invalid-argument", "Bonus harus bilangan bulat 0 sampai 5.", "bonus di atas maksimum");
  await harusGagal(presensi(fasilA, "bonus", T, { daftar: [{ uid: b3.uid, bonus: 1 }] }), "failed-precondition", "Peserta ini belum absen di pertemuan ini.", "bonus tanpa absen");
  await harusGagal(presensi(fasilB, "bonus", T, { daftar: [{ uid: a1.uid, bonus: 1 }] }), "permission-denied", "Hanya fasilitator kelas ini yang bisa mengubah kehadiran.", "bonus oleh fasilitator kelas lain");

  // Hadir manual (lintas kelas) lalu hapusHadir: poin masuk dan kembali utuh.
  const cari = await presensi(fasilA, "cariPeserta", null, { kueri: b2.namaLengkap.slice(0, 3) });
  assert.deepEqual(cari.hasil, [{ uid: b2.uid, nama: S.namaTampil(b2.namaLengkap, "singkat"), kelas: "B" }]);
  const m1 = await presensi(fasilA, "manual", T, { uid: b2.uid });
  keluaranSah("kelolaPresensi", m1, "manual");
  assert.deepEqual(m1, { status: "berhasil", poin: 12 });
  const manual = await baca(P(`absen/${T}_${b2.uid}`));
  assert.deepEqual([manual.manual, manual.manualOlehUid, manual.lintasKelas, manual.poinDasar], [true, fasilA.uid, true, 12]);
  assert.deepEqual(ringkasSkor(await baca(P(`skor/${b2.uid}`))), skorHarap(b2, "B", [12, 1, 1, 0, 0, 0]));
  assert.deepEqual(await presensi(fasilA, "manual", T, { uid: b2.uid }), { status: "sudahAbsen", poin: 12 });
  assert.deepEqual(await presensi(fasilA, "hapusHadir", T, { uid: b2.uid }), { dihapus: true });
  assert.deepEqual(await presensi(fasilA, "hapusHadir", T, { uid: b2.uid }), { dihapus: false }, "idempoten");
  assert.equal(await baca(P(`absen/${T}_${b2.uid}`)), undefined);
  assert.deepEqual(ringkasSkor(await baca(P(`skor/${b2.uid}`))), skorHarap(b2, "B", [0, 0, 0, 0, 0, 0]));
  // Hadir manual di kelas sendiri (B_pu_1, fasilitator kelas B); dipakai fase 6.
  await harusGagal(presensi(fasilA, "manual", "B_pu_1", { uid: b3.uid }), "permission-denied", "Hanya fasilitator kelas ini yang bisa mengubah kehadiran.", "manual di kelas lain");
  assert.deepEqual(await presensi(fasilB, "manual", "B_pu_1", { uid: b3.uid }), { status: "berhasil", poin: 10 });

  // Koreksi admin (kunci idempoten).
  await harusGagal(presensi(fasilA, "koreksi", null, { uid: b1.uid, delta: 2, alasan: "Juara kuis kelas", idKoreksi: ID_KOREKSI }), "permission-denied", "Hanya admin yang boleh melakukan ini.", "koreksi oleh fasilitator");
  assert.deepEqual(await presensi(admin, "koreksi", null, { uid: b1.uid, delta: 2, alasan: "Juara kuis kelas", idKoreksi: ID_KOREKSI }), { poin: 14 });
  assert.deepEqual(await presensi(admin, "koreksi", null, { uid: b1.uid, delta: 2, alasan: "Juara kuis kelas", idKoreksi: ID_KOREKSI }), { poin: 14, sudah: true });

  // Skor semua peserta, hasil BERTAHAP.
  const harap = {
    [a1.uid]: skorHarap(a1, "A", [13, 1, 0, 3, 0, 0]),
    [a2.uid]: skorHarap(a2, "A", [10, 1, 0, 0, 0, 0]),
    [a3.uid]: skorHarap(a3, "A", [10, 1, 0, 0, 0, 0]),
    [b1.uid]: skorHarap(b1, "B", [14, 1, 1, 0, 0, 2]),
    [b2.uid]: skorHarap(b2, "B", [0, 0, 0, 0, 0, 0]),
    [b3.uid]: skorHarap(b3, "B", [10, 1, 0, 0, 0, 0]),
  };
  const bertahap = await skorSemua();
  assert.deepEqual(bertahap, harap);
  assert.deepEqual(idUrut(await koleksi(P("absen"))), [`${T}_${a1.uid}`, `${T}_${a2.uid}`, `${T}_${a3.uid}`, `${T}_${b1.uid}`, `B_pu_1_${b3.uid}`].sort());
  // Invarian 11: poin = jumlah (poinDasar + poinBonus) semua absen + abstrak + koreksi.
  const semuaAbsen = await koleksi(P("absen"));
  for (const [uid, s] of Object.entries(bertahap)) {
    const dariAbsen = semuaAbsen.filter((x) => x.uid === uid).reduce((n, x) => n + x.poinDasar + x.poinBonus, 0);
    assert.equal(s.poin, dariAbsen + s.abstrak + s.koreksi, `invarian 11 untuk ${uid}`);
  }
  // Papan peringkat terbaca peserta lewat rules.
  assert.equal((await getDoc(doc(a2.db, P(`skor/${a1.uid}`)))).data().poin, 13);

  // hitungUlangSkor membangun ulang dari sumber dan harus menghasilkan skor yang SAMA dengan hasil bertahap.
  await harusGagal(fasilA.panggil("hitungUlangSkor", { programId: pid }), "permission-denied", "Hanya admin yang boleh melakukan ini.", "hitungUlangSkor oleh fasilitator");
  const hu = await hitungUlangSemua();
  assert.deepEqual(hu, { diperiksa: 6, diperbaiki: 0 }, "tidak ada skor yang perlu diperbaiki");
  assert.deepEqual(await skorSemua(), bertahap, "hitungUlangSkor = hasil bertahap");
});

// ---------------------------------------------------------------------------------------------
// 6. Abstrak di B_pu_1
// ---------------------------------------------------------------------------------------------

test("6. abstrak B_pu_1: yang tidak hadir mengirim, fasilitator menerima (poin masuk) lalu menolak (poin kembali); yang hadir ditolak mengirim", async () => {
  const T = "B_pu_1";
  const idAbstrak = `${T}_${b2.uid}`;

  // b3 sudah hadir (manual di fase 5): tidak boleh mengirim. a1 bukan kelas B.
  await harusGagal(abstrak(b3, "kirim", T, { teks: TEKS_ABSTRAK }), "failed-precondition", "Kamu sudah hadir di pertemuan ini.", "peserta yang hadir");
  assert.equal((await galat(abstrak(a1, "kirim", T, { teks: TEKS_ABSTRAK })))?.code, "permission-denied", "kelas lain");
  assert.equal((await galat(abstrak(tentorB, "kirim", T, { teks: TEKS_ABSTRAK })))?.code, "permission-denied", "staf");
  assert.deepEqual(await koleksi(P("abstrak")), []);

  // b2 tidak hadir di B_pu_1: mengirim (pertemuan selesai 5 menit lalu, rekaman terpasang di fase 4).
  const kirim = await abstrak(b2, "kirim", T, { teks: TEKS_ABSTRAK, tautan: "https://contoh.id/catatan-sp" });
  keluaranSah("kelolaAbstrak", kirim, "kirim");
  assert.deepEqual(kirim, { status: "diajukan" });
  let dok = await baca(P(`abstrak/${idAbstrak}`));
  assert.deepEqual(S.periksaBentukDokumen("abstrak", dok, idAbstrak), []);
  assert.deepEqual([dok.uid, dok.pertemuanId, dok.teks, dok.tautan, dok.status, dok.poin], [b2.uid, T, TEKS_ABSTRAK, "https://contoh.id/catatan-sp", "diajukan", 0]);
  assert.equal("nama" in dok, false, "abstrak tanpa nama (invarian 12)");
  assert.deepEqual(ringkasSkor(await baca(P(`skor/${b2.uid}`))), skorHarap(b2, "B", [0, 0, 0, 0, 0, 0]), "mengirim belum memberi poin");

  // Hak baca lewat rules: pemilik dan staf slot; peserta lain tidak.
  assert.equal((await getDoc(doc(b2.db, P(`abstrak/${idAbstrak}`)))).data().status, "diajukan");
  assert.equal((await getDoc(doc(fasilB.db, P(`abstrak/${idAbstrak}`)))).exists(), true);
  await harusDitolakRules(getDoc(doc(b3.db, P(`abstrak/${idAbstrak}`))), "peserta lain membaca abstrak");
  await harusDitolakRules(getDoc(doc(fasilA.db, P(`abstrak/${idAbstrak}`))), "fasilitator slot lain membaca abstrak");

  // Terima: poin abstrak masuk skor.
  await harusGagal(abstrak(fasilA, "tinjau", T, { uid: b2.uid, status: "diterima" }), "permission-denied", "Hanya fasilitator kelas ini yang bisa meninjau abstrak.", "fasilitator kelas lain");
  await harusGagal(abstrak(tentorB, "tinjau", T, { uid: b2.uid, status: "diterima" }), "permission-denied", "Hanya fasilitator kelas ini yang bisa meninjau abstrak.", "tentor");
  const terima = await abstrak(fasilB, "tinjau", T, { uid: b2.uid, status: "diterima" });
  keluaranSah("kelolaAbstrak", terima, "tinjau");
  assert.deepEqual(terima, { poin: 5 });
  dok = await baca(P(`abstrak/${idAbstrak}`));
  assert.deepEqual([dok.status, dok.poin, dok.ditinjauOlehUid], ["diterima", 5, fasilB.uid]);
  assert.deepEqual(ringkasSkor(await baca(P(`skor/${b2.uid}`))), skorHarap(b2, "B", [5, 0, 0, 0, 5, 0]));
  assert.deepEqual(await abstrak(fasilB, "tinjau", T, { uid: b2.uid, status: "diterima" }), { poin: 5 }, "menerima dua kali tidak menggandakan poin");
  assert.equal((await baca(P(`skor/${b2.uid}`))).poin, 5);
  await harusGagal(abstrak(b2, "kirim", T, { teks: TEKS_ABSTRAK }), "failed-precondition", "Abstrak yang sudah diterima tidak bisa diubah.", "ubah setelah diterima");
  // Sumber abstrak ikut dihitung ulang: hasilnya sama.
  const sebelum = await skorSemua();
  assert.deepEqual(await hitungUlangSemua(), { diperiksa: 6, diperbaiki: 0 });
  assert.deepEqual(await skorSemua(), sebelum);

  // Ubah ke ditolak: poin kembali.
  const tolak = await abstrak(fasilB, "tinjau", T, { uid: b2.uid, status: "ditolak", catatan: "Masih terlalu umum." });
  assert.deepEqual(tolak, { poin: 0 });
  dok = await baca(P(`abstrak/${idAbstrak}`));
  assert.deepEqual([dok.status, dok.poin, dok.catatan], ["ditolak", 0, "Masih terlalu umum."]);
  assert.deepEqual(ringkasSkor(await baca(P(`skor/${b2.uid}`))), skorHarap(b2, "B", [0, 0, 0, 0, 0, 0]));

  // b1 (hadir lintas kelas di A_pu_1, tidak di B_pu_1) juga mengirim; dibiarkan diajukan untuk fase 8.
  assert.deepEqual(await abstrak(b1, "kirim", T, { teks: TEKS_ABSTRAK }), { status: "diajukan" });
  assert.deepEqual(idUrut(await koleksi(P("abstrak"))), [`${T}_${b1.uid}`, idAbstrak].sort());
});

// ---------------------------------------------------------------------------------------------
// 7. Tentor: materi dan bank soal
// ---------------------------------------------------------------------------------------------

test("7. tentor: materi; bank soal draf, diajukan, perlu revisi, disetujui; admin menyalin ke tryout", async () => {
  // Materi lewat klien beraturan: tentor slot A menulis untuk A_pu_1.
  const catatan = (akun, id) => ({
    pertemuanId: id.split("_").slice(0, 3).join("_"),
    jenis: "catatan",
    judul: "Ringkasan pertemuan",
    teks: "## Ringkasan\n\nPoin penting pertemuan ini.",
    penulisUid: akun.uid,
    dibuat: serverTimestamp(),
    diperbarui: serverTimestamp(),
  });
  await setDoc(doc(tentorA.db, P("materi/A_pu_1_1")), catatan(tentorA, "A_pu_1_1"));
  await harusDitolakRules(setDoc(doc(tentorB.db, P("materi/A_pu_1_3")), catatan(tentorB, "A_pu_1_3")), "tentor kelas lain menulis materi");
  await harusDitolakRules(setDoc(doc(fasilA.db, P("materi/A_pu_1_3")), catatan(fasilA, "A_pu_1_3")), "fasilitator menulis materi");
  await harusDitolakRules(setDoc(doc(a1.db, P("materi/A_pu_1_3")), catatan(a1, "A_pu_1_3")), "peserta menulis materi");
  // Materi berkas: dokumennya lewat klien beraturan; BERKAS-nya ditaruh dengan Admin SDK karena pembantu alur tidak punya
  // klien Storage (unggahan tentor lewat rules Storage dicakup rules-storage.test.mjs).
  const jalurBerkas = `materi/${pid}/A_pu_1/A_pu_1_2.pdf`;
  await bucket.file(jalurBerkas).save(Buffer.from("%PDF-1.4 contoh siklus penuh"), { contentType: "application/pdf", resumable: false, metadata: { metadata: { pemilik: tentorA.uid } } });
  await setDoc(doc(tentorA.db, P("materi/A_pu_1_2")), {
    pertemuanId: "A_pu_1",
    jenis: "berkas",
    judul: "Modul PDF",
    path: jalurBerkas,
    nama: "modul.pdf",
    tipe: "application/pdf",
    ukuran: 28,
    penulisUid: tentorA.uid,
    dibuat: serverTimestamp(),
    diperbarui: serverTimestamp(),
  });
  const materi = await koleksi(P("materi"));
  assert.deepEqual(idUrut(materi), ["A_pu_1_1", "A_pu_1_2"]);
  for (const m of materi) assert.deepEqual(S.periksaBentukDokumen("materi", (({ id: _id, ...isi }) => isi)(m), m.id), [], m.id);
  assert.equal((await getDoc(doc(a1.db, P("materi/A_pu_1_1")))).data().judul, "Ringkasan pertemuan", "peserta membaca materi");

  // Bank soal lewat klien beraturan: tentor menulis untuk mapel dan program keanggotaannya (hasil aturSlot di fase 3).
  const refSetuju = (akun) => doc(akun.db, `bank_soal/${BANK_SETUJU}`);
  await harusDitolakRules(setDoc(refSetuju(fasilA), soalBank(fasilA.uid)), "fasilitator membuat soal");
  await harusDitolakRules(setDoc(refSetuju(tentorA), soalBank(tentorA.uid, { programId: "sp-program-lain" })), "soal untuk program lain");
  await harusDitolakRules(setDoc(refSetuju(tentorA), soalBank(tentorA.uid, { status: "disetujui" })), "tentor menyetujui sendiri saat membuat");
  await setDoc(refSetuju(tentorA), soalBank(tentorA.uid));
  await setDoc(doc(tentorA.db, `bank_soal/${BANK_DRAF}`), soalBank(tentorA.uid, { teks: "Soal kedua yang tetap draf." }));
  assert.equal((await baca(`bank_soal/${BANK_SETUJU}`)).status, "draf");
  await harusDitolakRules(getDoc(refSetuju(tentorB)), "tentor lain membaca soal");

  // draf -> diajukan (tentor); saat diajukan tentor tidak bisa mengubah.
  await updateDoc(refSetuju(tentorA), { status: "diajukan", diperbarui: serverTimestamp() });
  await harusDitolakRules(updateDoc(refSetuju(tentorA), { teks: "Diubah saat diajukan.", diperbarui: serverTimestamp() }), "ubah saat diajukan");
  // diajukan -> perlu_revisi (admin, dengan catatan).
  await updateDoc(refSetuju(admin), { status: "perlu_revisi", catatanAdmin: "Perjelas pembahasan.", ditinjauOleh: admin.uid, ditinjauPada: serverTimestamp(), diperbarui: serverTimestamp() });
  assert.equal((await getDoc(refSetuju(tentorA))).data().catatanAdmin, "Perjelas pembahasan.", "tentor membaca catatan admin");
  await harusDitolakRules(updateDoc(refSetuju(tentorA), { status: "disetujui", diperbarui: serverTimestamp() }), "tentor menyetujui sendiri");
  await harusDitolakRules(updateDoc(refSetuju(tentorA), { catatanAdmin: "", status: "diajukan", diperbarui: serverTimestamp() }), "tentor menghapus catatan admin");
  // perlu_revisi -> diajukan (tentor merevisi) -> disetujui (admin).
  await updateDoc(refSetuju(tentorA), { pembahasan: "2 + 2 = 4 karena dua ditambah dua adalah empat.", status: "diajukan", diperbarui: serverTimestamp() });
  await updateDoc(refSetuju(admin), { status: "disetujui", catatanAdmin: "", ditinjauOleh: admin.uid, ditinjauPada: serverTimestamp(), diperbarui: serverTimestamp() });
  const setuju = await baca(`bank_soal/${BANK_SETUJU}`);
  assert.deepEqual([setuju.status, setuju.penulisUid, setuju.programId, setuju.mapel, setuju.ditinjauOleh], ["disetujui", tentorA.uid, pid, "pu", admin.uid]);
  await harusDitolakRules(updateDoc(refSetuju(tentorA), { teks: "Diubah setelah disetujui.", diperbarui: serverTimestamp() }), "ubah setelah disetujui");

  // Dua tryout yang merujuk program ini (dibuat admin lewat klien beraturan), lalu salinKeTryout.
  await setDoc(doc(admin.db, `ujian/${UJIAN_HAPUS}`), dokUjian("Tryout Siklus Penuh (ikut dihapus)"));
  await setDoc(doc(admin.db, `ujian/${UJIAN_LEPAS}`), dokUjian("Tryout Siklus Penuh (dilepas)"));
  await harusGagal(salinKe(tentorA, UJIAN_HAPUS, [BANK_SETUJU]), "permission-denied", "Hanya admin yang boleh melakukan ini.", "salinKeTryout oleh tentor");
  await harusGagal(salinKe(admin, UJIAN_HAPUS, [BANK_SETUJU, BANK_DRAF]), "failed-precondition", `Soal ${BANK_DRAF} belum disetujui.`, "menyalin draf");
  assert.deepEqual(await koleksi(`ujian/${UJIAN_HAPUS}/soal`), [], "panggilan yang ditolak tidak menyalin sebagian");

  const salin = await salinKe(admin, UJIAN_HAPUS, [BANK_SETUJU]);
  keluaranSah("kelolaBankSoal", salin, "salinKeTryout");
  assert.deepEqual(salin, { disalin: 1, dilewati: [] });
  const soal = await baca(`ujian/${UJIAN_HAPUS}/soal/b-${BANK_SETUJU}`);
  assert.deepEqual([soal.subtesId, soal.tipe, soal.teks, soal.kunci, soal.pembahasan], ["pu", "pg", setuju.teks, "B", setuju.pembahasan]);
  assert.deepEqual((await baca(`ujian/${UJIAN_HAPUS}`)).jumlahSoal, { pu: 1 });
  assert.deepEqual(await salinKe(admin, UJIAN_HAPUS, [BANK_SETUJU]), { disalin: 0, dilewati: [{ id: BANK_SETUJU, alasan: "Sudah disalin ke tryout ini." }] }, "idempoten");
  assert.deepEqual((await baca(`ujian/${UJIAN_HAPUS}`)).jumlahSoal, { pu: 1 });
  assert.deepEqual(await salinKe(admin, UJIAN_LEPAS, [BANK_SETUJU]), { disalin: 1, dilewati: [] });
  assert.deepEqual(
    (await baca(`bank_soal/${BANK_SETUJU}`)).dipakaiDi,
    [UJIAN_HAPUS, UJIAN_LEPAS].map((ujianId) => ({ ujianId, soalId: `b-${BANK_SETUJU}` })),
    "jejak pemakaian",
  );
});

// ---------------------------------------------------------------------------------------------
// 8. Data pribadi: keluar program dan hapus akun
// ---------------------------------------------------------------------------------------------

test("8. data pribadi: satu peserta keluarProgram, satu peserta hapusAkunSaya; pemindaian seluruh emulator tidak menemukan sisa", async () => {
  // Catatan admin tentang kedua orang itu (klien beraturan), supaya kaskade juga menjangkaunya.
  for (const akun of [a3, b1]) {
    await setDoc(doc(admin.db, P(`catatanInternal/${akun.uid}`)), { uid: akun.uid, teks: "Catatan seleksi contoh.", diperbarui: serverTimestamp() });
  }
  await updateDoc(doc(admin.db, P(`pendaftar/${b1.uid}`)), { catatanAdmin: "Selamat bergabung.", diperbarui: serverTimestamp() });

  const pindai = async (uid) => [...(await pindaiFirestore(dbA, uid)), ...(await pindaiStorage(bucket, uid))];
  const tempat = (hasil) => hasil.map((h) => h.jalur.replace(pid, "{pid}"));
  // Pemindai memang menemukan jejak sebelum dihapus (bukan lolos kosong).
  const sebelumA3 = tempat(await pindai(a3.uid));
  for (const jalur of ["pendaftar", "catatanInternal", "skor", `absen/A_pu_1_${a3.uid}`, `pertemuan/A_pu_1/coba`].map((x) => `program/{pid}/${x}`)) {
    assert.ok(sebelumA3.some((j) => j.startsWith(jalur)), `prasyarat a3: jejak di ${jalur}`);
  }
  assert.ok(sebelumA3.includes(`keanggotaan/${a3.uid}`) && sebelumA3.includes(`foto/{pid}/${a3.uid}/formal`));
  const sebelumB1 = tempat(await pindai(b1.uid));
  for (const jalur of ["pendaftar", "catatanInternal", "skor", `absen/A_pu_1_${b1.uid}`, `abstrak/B_pu_1_${b1.uid}`, `koreksi/${ID_KOREKSI}`].map((x) => `program/{pid}/${x}`)) {
    assert.ok(sebelumB1.some((j) => j.startsWith(jalur)), `prasyarat b1: jejak di ${jalur}`);
  }
  assert.ok(sebelumB1.includes(`keanggotaan/${b1.uid}`) && sebelumB1.includes(`foto/{pid}/${b1.uid}/formal`) && sebelumB1.includes(`pengguna/${b1.uid}`));
  const skorLain = await skorSemua();

  // a3 keluar dari program: akun tetap, semua datanya di program hilang.
  const profilA3Sebelum = await baca(`pengguna/${a3.uid}`);
  for (const kolom of ["noHp", "alamat", "tanggalLahir", "jenjang", "minat", "adaFoto"]) assert.ok(kolom in profilA3Sebelum, `prasyarat: data profil ${kolom} ada`);
  const keluar = await a3.panggil("keluarProgram", { programId: pid });
  keluaranSah("keluarProgram", keluar);
  assert.deepEqual(keluar, { keluar: true });
  assert.deepEqual(await a3.panggil("keluarProgram", { programId: pid }), { keluar: true }, "idempoten");
  // Akun tetap ada, jadi dokumen profilnya (termasuk data pendaftaran di profil, A-148) dan foto formal akunnya (A-144, milik
  // akun, bukan program) tetap.
  const milikAkunA3 = [
    { pola: new RegExp(`^pengguna/${a3.uid}$`), kolom: "(id)" },
    { pola: new RegExp(`^fotoAkun/${a3.uid}/formal$`), kolom: "(nama berkas)" },
  ];
  const sisaA3 = (await pindai(a3.uid)).filter((h) => !diizinkan(h, milikAkunA3));
  assert.deepEqual(sisaA3, [], `uid a3 masih tersisa setelah keluar program: ${JSON.stringify(sisaA3)}`);
  assert.equal(await akunAda(a3.uid), true);
  assert.deepEqual(await baca(`pengguna/${a3.uid}`), profilA3Sebelum, "A-148: profil a3, termasuk data pendaftaran di profil, tetap persis");
  assert.equal((await baca(`program/${pid}`)).jumlahPendaftar, 5);

  // b1 menghapus akunnya: tidak ada satu pun jejak uid itu di Firestore dan Storage selain penanda akun terhapus (A-219), dan akun
  // Auth hilang.
  const hapus = await b1.panggil("hapusAkunSaya", {});
  assert.deepEqual(hapus, { dihapus: true });
  const sisaB1 = (await pindai(b1.uid)).filter((h) => h.jalur !== `akunDihapus/${b1.uid}`);
  assert.deepEqual(sisaB1, [], `uid b1 masih tersisa setelah hapus akun: ${JSON.stringify(sisaB1)}`);
  assert.equal(await akunAda(b1.uid), false);

  // Keadaan program setelah keduanya pergi: penghitung, dan data orang lain utuh.
  const program = await baca(`program/${pid}`);
  assert.deepEqual([program.jumlahPendaftar, program.jumlahTentor, program.jumlahFasilitator], [4, 2, 2]);
  assert.equal((await koleksi(P("pendaftar"))).length, 9, "4 peserta diterima, 1 ditolak, 4 staf");
  assert.deepEqual(idUrut(await koleksi(P("absen"))), [`A_pu_1_${a1.uid}`, `A_pu_1_${a2.uid}`, `B_pu_1_${b3.uid}`].sort());
  assert.deepEqual(idUrut(await koleksi(P("abstrak"))), [`B_pu_1_${b2.uid}`]);
  assert.deepEqual(await koleksi(P("koreksi")), []);
  assert.deepEqual(await koleksi(P("catatanInternal")), []);
  const { [a3.uid]: _a3, [b1.uid]: _b1, ...harap } = skorLain;
  assert.deepEqual(await skorSemua(), harap, "skor orang lain tidak berubah");
  // 9 pendaftar, masing-masing salinan foto profil dan satu berkas jawaban.
  assert.equal((await berkasDi(bucket, `foto/${pid}/`)).length, 18);
});

// ---------------------------------------------------------------------------------------------
// 9. Program selesai
// ---------------------------------------------------------------------------------------------

test("9. program selesai (simpan dengan konfirmasi): aksi staf ditolak, koreksi admin tetap boleh (A-80), turunkanRekaman", async () => {
  const selesai = (konfirmasi) => kelolaProgram(admin, "simpan", { perubahan: { status: "selesai" }, ...(konfirmasi === undefined ? {} : { konfirmasi }) });
  // Fase 3 masih di masa depan: program bukan uji belum boleh diselesaikan.
  await harusGagal(selesai(JUDUL), "failed-precondition", "Program belum melewati fase terakhir. Bila ingin menutup lebih awal, ubah dulu tanggal selesai fase terakhir di langkah Struktur menjadi sebelum hari ini.", "sebelum fase terakhir lewat");
  assert.equal((await baca(`program/${pid}`)).status, "terbit");

  // WAKTU BERLALU (Admin SDK): jam fungsi adalah jam nyata, jadi "fase terakhir sudah lewat" ditiru dengan menggeser tanggal
  // ketiga fase 39 hari ke belakang (fase 3 berakhir kemarin). `berakhir` dibiarkan di masa depan supaya program masih aktif
  // sampai admin sendiri yang menyelesaikannya.
  await dbA.doc(`program/${pid}`).update({ fase: FASE.map((f) => ({ ...f, mulai: S.geserTanggal(f.mulai, GESER_FASE_LALU), selesai: S.geserTanggal(f.selesai, GESER_FASE_LALU) })) });

  await harusGagal(selesai("judul yang salah"), "invalid-argument", "Konfirmasi harus sama dengan judul program.", "konfirmasi salah");
  await harusGagal(selesai(undefined), "invalid-argument", "Konfirmasi harus sama dengan judul program.", "tanpa konfirmasi");
  // Sebelum selesai, staf masih bisa bekerja (pembanding untuk penolakan di bawah).
  assert.deepEqual(await presensi(fasilA, "bonus", "A_pu_1", { daftar: [{ uid: a2.uid, bonus: 1 }] }), { diperbarui: 1 });
  await presensi(fasilA, "bonus", "A_pu_1", { daftar: [{ uid: a2.uid, bonus: 0 }] });

  const r = await selesai(JUDUL);
  assert.equal(r.programId, pid);
  const program = await baca(`program/${pid}`);
  assert.equal(program.status, "selesai");
  assert.equal((await baca(`keanggotaan/${a1.uid}`)).programId, pid, "keanggotaan TIDAK dihapus saat selesai (invarian 2)");
  assert.equal((await getDoc(doc(a1.db, `program/${pid}`))).data().status, "selesai", "program selesai tetap terbaca peserta");

  // Selesai itu final dan beku.
  const beku = "Program yang sudah selesai tidak bisa diubah.";
  await harusGagal(kelolaProgram(admin, "simpan", { perubahan: { judul: "Judul baru" } }), "failed-precondition", beku, "simpan setelah selesai");
  await harusGagal(kelolaProgram(admin, "simpan", { perubahan: { status: "terbit" } }), "failed-precondition", beku, "membuka lagi");
  await harusGagal(kelolaProgram(admin, "aturJadwal", { pertemuan: [{ id: "A_pu_2", mulaiMs: null, selesaiMs: null }] }), "failed-precondition", beku, "aturJadwal setelah selesai");
  // `putuskan` melaporkan galat per orang (atau menolak seluruh panggilan): yang ditegaskan adalah tidak ada yang berubah.
  const putus = await kelolaPendaftar(admin, "putuskan", { keputusan: [{ uid: p[6].uid, status: "diterima" }] }).catch(() => null);
  assert.ok(putus === null || putus.hasil.every((h) => h.ok === false), `putuskan setelah selesai: ${JSON.stringify(putus)}`);
  assert.equal((await baca(P(`pendaftar/${p[6].uid}`))).status, "ditolak");
  assert.equal((await baca(`program/${pid}`)).jumlahPendaftar, 4);

  // Aksi staf dan peserta ditolak (callable).
  await harusGagal(presensi(fasilA, "buka", "A_pu_1"), "failed-precondition", undefined, "buka setelah selesai");
  await harusGagal(presensi(fasilA, "manual", "A_pu_1", { uid: b2.uid }), "failed-precondition", beku, "manual setelah selesai");
  await harusGagal(presensi(fasilA, "bonus", "A_pu_1", { daftar: [{ uid: a1.uid, bonus: 5 }] }), "failed-precondition", beku, "bonus setelah selesai");
  await harusGagal(presensi(fasilA, "hapusHadir", "A_pu_1", { uid: a1.uid }), "failed-precondition", beku, "hapusHadir setelah selesai");
  await harusGagal(absen(a1, "A_pu_1", { token: "A".repeat(16) }), "failed-precondition", "Program ini sudah tidak aktif.", "absen setelah selesai", "programTidakAktif");
  assert.equal((await galat(abstrak(fasilB, "tinjau", "B_pu_1", { uid: b2.uid, status: "diterima" })))?.code, "failed-precondition", "tinjau abstrak setelah selesai");
  // Aksi staf ditolak (klien beraturan: programBerjalan dan tentorAktif di rules).
  await harusDitolakRules(setDoc(doc(fasilA.db, P("meet/A_pu_2")), { tautan: "https://meet.google.com/sp-a-pu-2", diperbarui: serverTimestamp(), diperbaruiOleh: fasilA.uid }), "Meet setelah selesai");
  await harusDitolakRules(updateDoc(doc(fasilB.db, P("pertemuan/B_pu_1")), { linkRekaman: "", diperbarui: serverTimestamp(), diperbaruiOleh: fasilB.uid }), "rekaman setelah selesai");
  await harusDitolakRules(updateDoc(doc(tentorA.db, P("materi/A_pu_1_1")), { judul: "Diubah setelah selesai", diperbarui: serverTimestamp() }), "materi setelah selesai");
  await harusDitolakRules(updateDoc(doc(tentorA.db, `bank_soal/${BANK_DRAF}`), { teks: "Diubah setelah selesai.", diperbarui: serverTimestamp() }), "bank soal setelah selesai (A-45)");
  assert.equal((await baca(P("materi/A_pu_1_1"))).judul, "Ringkasan pertemuan");
  assert.deepEqual(ringkasSkor(await baca(P(`skor/${a1.uid}`))), skorHarap(a1, "A", [13, 1, 0, 3, 0, 0]), "skor tidak berubah oleh aksi yang ditolak");

  // Operasi poin khusus admin tetap boleh untuk memperbaiki papan akhir (A-80).
  assert.deepEqual(await presensi(admin, "koreksi", null, { uid: a2.uid, delta: 1, alasan: "Koreksi papan akhir", idKoreksi: ID_KOREKSI_AKHIR }), { poin: 11 });
  const dokKoreksi = await baca(P(`koreksi/${ID_KOREKSI_AKHIR}`));
  assert.deepEqual([dokKoreksi.uid, dokKoreksi.delta, dokKoreksi.alasan, dokKoreksi.olehUid], [a2.uid, 1, "Koreksi papan akhir", admin.uid]);
  assert.deepEqual(await presensi(admin, "resetCoba", "B_pu_1"), { direset: 0 });
  await hitungUlangSemua();
  assert.deepEqual(ringkasSkor(await baca(P(`skor/${a2.uid}`))), skorHarap(a2, "A", [11, 1, 0, 0, 0, 1]));
  assert.equal((await getDoc(doc(a2.db, P(`koreksi/${ID_KOREKSI_AKHIR}`)))).data().delta, 1, "pemilik membaca koreksinya");

  // Admin menurunkan SATU rekaman (yang lain dibiarkan untuk retensi di fase 10).
  await harusGagal(kelolaProgram(fasilA, "turunkanRekaman", { pertemuanId: "A_pu_1" }), "permission-denied", "Hanya admin yang boleh melakukan ini.", "turunkanRekaman oleh fasilitator");
  assert.deepEqual(await kelolaProgram(admin, "turunkanRekaman", { pertemuanId: "A_pu_1" }), { diturunkan: 1 });
  assert.deepEqual(await kelolaProgram(admin, "turunkanRekaman", { pertemuanId: "A_pu_1" }), { diturunkan: 0 }, "idempoten");
  assert.equal((await baca(P("pertemuan/A_pu_1"))).linkRekaman, "");
  assert.equal((await baca(P("pertemuan/B_pu_1"))).linkRekaman, REKAMAN.B_pu_1);
});

// ---------------------------------------------------------------------------------------------
// 10. Retensi
// ---------------------------------------------------------------------------------------------

test("10. retensi: tautan Meet lenyap setelah selesai; 13 bulan setelah berakhir rekaman; 25 bulan data peserta lenyap dan dataDihapus terisi; panggilan kedua tidak mengubah apa pun", async () => {
  const refProgram = dbA.doc(`program/${pid}`);
  const jalankan = () => R.jalankanRetensi(dbA, Date.now(), { bucket });
  const sisaPeserta = [a1, a2, b2, b3];
  const staf = [tentorA, tentorB, fasilA, fasilB];
  const hitung = async () => ({
    pendaftar: (await koleksi(P("pendaftar"))).length,
    absen: (await koleksi(P("absen"))).length,
    skor: (await koleksi(P("skor"))).length,
    abstrak: (await koleksi(P("abstrak"))).length,
    koreksi: (await koleksi(P("koreksi"))).length,
    foto: (await berkasDi(bucket, `foto/${pid}/`)).length,
    slot: (await koleksi(P("slot"))).length,
    materi: (await koleksi(P("materi"))).length,
    meet: (await koleksi(P("meet"))).length,
    pertemuan: (await koleksi(P("pertemuan"))).length,
  });
  const sebelum = await hitung();
  assert.deepEqual(sebelum, { pendaftar: 9, absen: 3, skor: 4, abstrak: 1, koreksi: 1, foto: 18, slot: 14, materi: 2, meet: 14, pertemuan: 42 });

  // Berakhir masih di masa depan, tetapi program sudah ditandai selesai (fase 9): hanya tautan Meet yang dihapus (A-219).
  assert.deepEqual(await jalankan(), { diperiksa: 1, meetDihapus: [pid], rekamanDiturunkan: [], dataDihapus: [], galat: [] });
  const tanpaMeet = { ...sebelum, meet: 0 };
  assert.deepEqual(await hitung(), tanpaMeet, "selain Meet belum ada yang disentuh");

  // WAKTU BERLALU (Admin SDK): program berakhir 13 bulan lalu. Hanya rekaman yang diturunkan.
  await refProgram.update({ berakhir: StempelAdmin.fromMillis(bulanLalu(13)) });
  assert.deepEqual(await jalankan(), { diperiksa: 1, meetDihapus: [], rekamanDiturunkan: [pid], dataDihapus: [], galat: [] });
  const tanpaRekaman = await koleksi(P("pertemuan"));
  assert.ok(tanpaRekaman.every((t) => t.linkRekaman === ""), "semua linkRekaman kosong");
  assert.equal(tanpaRekaman.find((t) => t.id === "B_pu_1").diperbaruiOleh, null, "penurunan oleh sistem tidak mencatat uid (A-104)");
  let program = await baca(`program/${pid}`);
  assert.ok(ms(program.rekamanDiturunkan) > STEMPEL);
  assert.equal(program.dataDihapus, undefined);
  assert.deepEqual(await hitung(), tanpaMeet, "data peserta belum disentuh pada 13 bulan");
  assert.equal((await baca(`keanggotaan/${a1.uid}`)).programId, pid);
  assert.equal((await baca(P(`pertemuan/A_pu_1/coba/${b2.uid}`))).uid, b2.uid, "penghitung percobaan masih ada pada 13 bulan");

  // WAKTU BERLALU (Admin SDK): program berakhir 25 bulan lalu. Data peserta lenyap; materi, bank soal, dan profil tetap.
  const profilA1Sebelum = await baca(`pengguna/${a1.uid}`);
  for (const kolom of ["noHp", "alamat", "tanggalLahir", "minat"]) assert.ok(kolom in profilA1Sebelum, `prasyarat: data profil ${kolom} ada`);
  await refProgram.update({ berakhir: StempelAdmin.fromMillis(bulanLalu(25)) });
  assert.deepEqual(await jalankan(), { diperiksa: 1, meetDihapus: [], rekamanDiturunkan: [], dataDihapus: [pid], galat: [] });
  assert.deepEqual(await hitung(), { pendaftar: 0, absen: 0, skor: 0, abstrak: 0, koreksi: 0, foto: 0, slot: 14, materi: 2, meet: 0, pertemuan: 42 });
  for (const akun of [...sisaPeserta, p[6], ...staf]) {
    assert.equal(await baca(`keanggotaan/${akun.uid}`), undefined, `keanggotaan ${akun.namaLengkap}`);
    assert.equal(await akunAda(akun.uid), true, "akun Auth tidak dihapus retensi");
  }
  assert.equal((await dbA.collectionGroup("coba").get()).size, 0, "penghitung percobaan ikut terhapus");
  assert.notEqual(await baca(P("pertemuan/A_pu_1/rahasia/kunci")), undefined, "rahasia bukan data per orang");
  assert.deepEqual(await baca(`pengguna/${a1.uid}`), profilA1Sebelum, "A-148: profil, termasuk data pendaftaran di profil, tetap persis setelah retensi");
  program = await baca(`program/${pid}`);
  assert.ok(ms(program.dataDihapus) > STEMPEL, "dataDihapus terisi");
  assert.deepEqual([program.jumlahPendaftar, program.jumlahTentor, program.jumlahFasilitator, program.status], [0, 0, 0, "selesai"]);
  // Nama tim pengajar di semua slot dikosongkan (A-219); slotnya tetap ada.
  for (const s of await koleksi(P("slot"))) assert.deepEqual([s.tentor, s.tentorUid, s.fasilitator, s.fasilitatorUid], [[], [], [], []], s.id);
  // Yang TIDAK disentuh retensi (A-104): materi beserta berkasnya dan bank soal.
  assert.equal((await baca(P("materi/A_pu_1_1"))).penulisUid, tentorA.uid);
  assert.deepEqual(await berkasDi(bucket, `materi/${pid}/`), [`materi/${pid}/A_pu_1/A_pu_1_2.pdf`]);
  assert.deepEqual([(await baca(`bank_soal/${BANK_SETUJU}`)).penulisUid, (await baca(`bank_soal/${BANK_DRAF}`)).status], [tentorA.uid, "draf"]);

  // Panggilan kedua: tidak ada yang berubah di seluruh Firestore dan Storage.
  const potret = await potretFirestore(dbA);
  const berkas = await berkasDi(bucket);
  assert.deepEqual(await jalankan(), { diperiksa: 1, meetDihapus: [], rekamanDiturunkan: [], dataDihapus: [], galat: [] });
  assert.deepEqual(await potretFirestore(dbA), potret, "panggilan kedua tidak menulis apa pun");
  assert.deepEqual(await berkasDi(bucket), berkas);
});

// ---------------------------------------------------------------------------------------------
// 11. Hapus program
// ---------------------------------------------------------------------------------------------

test("11. hapusProgram: seluruh pohon program, Storage, dan keanggotaan hilang; tryout dan bank soal mengikuti kontrak 8.4", async () => {
  const pratinjau = await kelolaProgram(admin, "pratinjauHapus");
  keluaranSah("kelolaProgram", pratinjau, "pratinjauHapus");
  assert.deepEqual(
    [...pratinjau.tryout].sort((x, y) => x.ujianId.localeCompare(y.ujianId)),
    [
      { ujianId: UJIAN_HAPUS, judul: "Tryout Siklus Penuh (ikut dihapus)", jumlahSoal: 1 },
      { ujianId: UJIAN_LEPAS, judul: "Tryout Siklus Penuh (dilepas)", jumlahSoal: 1 },
    ],
  );
  assert.equal(pratinjau.jumlahBankSoal, 2);
  assert.deepEqual([pratinjau.hitungan.pendaftar, pratinjau.hitungan.keanggotaan, pratinjau.hitungan.foto, pratinjau.hitungan.absen], [0, 0, 0, 0]);

  const masukan = { programId: pid, konfirmasi: JUDUL, hapusUjianIds: [UJIAN_HAPUS] };
  await harusGagal(tentorA.panggil("hapusProgram", masukan), "permission-denied", "Hanya admin yang boleh melakukan ini.", "hapusProgram oleh bukan admin");
  assert.notEqual(await galat(admin.panggil("hapusProgram", { ...masukan, konfirmasi: "judul yang salah" })), null, "konfirmasi salah");
  assert.equal((await baca(`program/${pid}`)).status, "selesai", "panggilan yang ditolak tidak menandai dihapus");

  const hasil = await admin.panggil("hapusProgram", masukan);
  keluaranSah("hapusProgram", hasil);
  assert.deepEqual(hasil, { dihapus: true, dilepas: [UJIAN_LEPAS], anggota: [] });

  // Seluruh pohon program dan Storage-nya hilang.
  assert.equal(await baca(`program/${pid}`), undefined);
  assert.deepEqual(await jalurDiBawah(dbA.doc(`program/${pid}`)), [], "tidak ada subdokumen yatim");
  assert.deepEqual(await berkasDi(bucket, `materi/${pid}/`), []);
  assert.deepEqual(await berkasDi(bucket, `foto/${pid}/`), []);
  assert.equal((await dbA.collection("keanggotaan").where("programId", "==", pid).get()).size, 0);

  // Tryout: yang disebut di hapusUjianIds dihapus beserta soalnya; yang lain dilepas (programId dikosongkan) dan isinya utuh.
  assert.equal(await baca(`ujian/${UJIAN_HAPUS}`), undefined);
  assert.deepEqual(await jalurDiBawah(dbA.doc(`ujian/${UJIAN_HAPUS}`)), []);
  const lepas = await baca(`ujian/${UJIAN_LEPAS}`);
  assert.deepEqual([lepas.programId, lepas.judul, lepas.jumlahSoal], [null, "Tryout Siklus Penuh (dilepas)", { pu: 1 }]);
  assert.deepEqual(idUrut(await koleksi(`ujian/${UJIAN_LEPAS}/soal`)), [`b-${BANK_SETUJU}`]);

  // Bank soal: draf dihapus; yang disetujui dipertahankan dengan programId dikosongkan.
  assert.equal(await baca(`bank_soal/${BANK_DRAF}`), undefined);
  const setuju = await baca(`bank_soal/${BANK_SETUJU}`);
  assert.deepEqual([setuju.status, setuju.programId, setuju.penulisUid], ["disetujui", null, tentorA.uid]);

  // Akun Auth tidak dihapus; memanggil lagi pada program yang sudah hilang = not-found.
  assert.equal(await akunAda(tentorA.uid), true);
  await harusGagal(admin.panggil("hapusProgram", masukan), "not-found", "Program tidak ditemukan.", "program sudah hilang");
});

// ---------------------------------------------------------------------------------------------
// 12. Kebersihan akhir
// ---------------------------------------------------------------------------------------------

test("12. kebersihan akhir: koleksi akar kembali seperti awal, kecuali yang menurut kontrak memang tetap", async () => {
  // Awal: hanya profil `pengguna` ke-15 akun tes (Firestore dikosongkan `siapkanAlur`).
  assert.deepEqual(akarAwal, { pengguna: semuaAkun.length });
  // Akhir, yang menurut kontrak TETAP:
  // - `pengguna`: berkurang tepat satu, yaitu akun yang memanggil hapusAkunSaya (fase 8). keluarProgram, retensi, dan hapusProgram
  //   tidak menghapus profil atau akun (kontrak 8.2, 8.4, 8.9).
  // - `akunDihapus`: penanda akun yang dihapus di fase 8, disapu pengendali `retensi` setelah 1 hari (A-219).
  // - `bank_soal`: satu butir `disetujui` dipertahankan dengan programId kosong (8.4); butir draf ikut terhapus.
  // - `ujian`: satu tryout yang tidak disebut di hapusUjianIds dilepas dari program, tidak dihapus (8.4).
  // Yang harus HILANG: `program` (kedua program), `keanggotaan` (retensi dan hapusProgram), dan tidak ada `sesi` yang pernah dibuat.
  assert.deepEqual(await hitungAkar(dbA), { pengguna: semuaAkun.length - 1, akunDihapus: 1, bank_soal: 1, ujian: 1 });
  assert.equal(await baca(`pengguna/${b1.uid}`), undefined);
  // Storage: tidak ada berkas baru yang tersisa (foto dan materi program terhapus; tidak ada gambar bank atau soal). Foto formal
  // akun (`fotoAkun/{uid}/formal`, A-144) milik akun yang masih ada, jadi tetap; milik akun yang dihapus (b1) sudah hilang.
  const akhir = await berkasDi(bucket);
  const tanpaFotoAkun = (daftarBerkas) => daftarBerkas.filter((n) => !n.startsWith("fotoAkun/"));
  assert.deepEqual(tanpaFotoAkun(akhir), tanpaFotoAkun(berkasAwal));
  const fotoAkun = akhir.filter((n) => n.startsWith("fotoAkun/"));
  assert.ok(fotoAkun.length > 0, "pendaftar yang akunnya masih ada tetap punya foto akun");
  for (const n of fotoAkun) assert.match(n, /^fotoAkun\/[^/]+\/formal$/);
  assert.ok(!fotoAkun.includes(`fotoAkun/${b1.uid}/formal`), "foto akun yang dihapus tidak tersisa");
  // Tidak ada jejak id program di mana pun, termasuk di dokumen yang dipertahankan.
  assert.deepEqual([...(await pindaiFirestore(dbA, pid)), ...(await pindaiStorage(bucket, pid))], []);
});
