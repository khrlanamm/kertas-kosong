#!/usr/bin/env node
/**
 * Data uji end-to-end untuk dicoba manusia di portal: program bimbel "[UJI]" dua fase, akun tentor, fasilitator,
 * peserta, dan pendaftar yang menunggu, plus contoh Meet, materi, bank soal, dan tryout program.
 *
 *   node scripts/data-uji-e2e.mjs --target=emulator                                  coba di emulator dulu
 *   node scripts/data-uji-e2e.mjs --target=produksi --proyek=kertas-kosong --saya-paham [--mulai=2026-12-07]
 *   node scripts/data-uji-e2e.mjs --target=produksi --proyek=kertas-kosong --saya-paham --bersihkan=<runId>
 *
 * Program, pertemuan, jadwal, foto profil, pendaftaran (dengan jawaban dan satu unggahan gambar), seleksi, dan penempatan dibuat lewat callable asli, sama
 * seperti di portal. Callable admin dipanggil oleh akun admin penyemai sementara yang dihapus begitu selesai.
 * Akun dan profil dibuat dengan Admin SDK (email terverifikasi, satu sandi bersama). Meet, materi, bank soal, dan
 * tryout tidak punya callable, jadi ditulis Admin SDK sesudah dicek dengan skema kontrak.
 *
 * Manifest `functions/.uji-e2e/<runId>.json` (tidak masuk git) memuat id, email, dan SANDI akun dummy. Pembersihan
 * (`--bersihkan`) menghapus program, tryout, bank soal program, keanggotaan, foto (termasuk foto profil akun) dan materi di Storage, profil, dan akun.
 *
 * Kode keluar: 0 berhasil, 1 gagal (sisa dibersihkan otomatis), 2 opsi atau lingkungan salah.
 */
import { spawnSync } from "node:child_process";
import { randomBytes, randomInt } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, renameSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";
import { deflateSync, crc32 } from "node:zlib";

const FOLDER_FUNGSI = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const FOLDER_DATA = join(FOLDER_FUNGSI, ".uji-e2e");

const { values: o } = parseArgs({
  options: {
    target: { type: "string" },
    proyek: { type: "string" },
    "saya-paham": { type: "boolean", default: false },
    mulai: { type: "string" },
    bersihkan: { type: "string" },
  },
  strict: true,
});

function gagalPakai(pesan) {
  console.error(`data-uji-e2e: ${pesan}`);
  process.exit(2);
}

if (!["emulator", "produksi"].includes(o.target)) gagalPakai("--target wajib emulator atau produksi.");
if (o.target === "emulator" && !process.env.FIRESTORE_EMULATOR_HOST) {
  const argumen = process.argv.slice(2).map((a) => `'${a.replaceAll("'", "'\\''")}'`).join(" ");
  const r = spawnSync(
    "firebase",
    ["emulators:exec", "--project", "demo-kertas-kosong", "--only", "auth,firestore,functions,storage", `node scripts/data-uji-e2e.mjs ${argumen}`],
    { cwd: FOLDER_FUNGSI, stdio: "inherit" },
  );
  process.exit(r.status ?? 2);
}

const { getAuth } = await import("firebase-admin/auth");
const { getFirestore, Timestamp } = await import("firebase-admin/firestore");
const { getStorage } = await import("firebase-admin/storage");
const { deleteApp } = await import("firebase-admin/app");
const { GalatPakai, siapkanLingkungan, AKAR } = await import("./uji-beban/lingkungan.mjs");
const { masukSemua, tutupKlien } = await import("./uji-beban/klien.mjs");
const S = await import("../lib/bimbel/skema.js");

const MENIT = 60_000;
const JAM = 60 * MENIT;
const HARI = 24 * JAM;
const log = (pesan) => console.log(`[${new Date().toISOString().slice(11, 19)}] ${pesan}`);
const ts = (ms) => Timestamp.fromMillis(ms);

// ---------------------------------------------------------------------------------------------
// Data dummy
// ---------------------------------------------------------------------------------------------

const MAPEL = [
  { id: "pu", nama: "Penalaran Umum", singkatan: "PU" },
  { id: "ppu", nama: "Pengetahuan dan Pemahaman Umum", singkatan: "PPU" },
  { id: "pbm", nama: "Pemahaman Bacaan dan Menulis", singkatan: "PBM" },
  { id: "pk", nama: "Pengetahuan Kuantitatif", singkatan: "PK" },
  { id: "lbi", nama: "Literasi dalam Bahasa Indonesia", singkatan: "LBI" },
  { id: "lbe", nama: "Literasi dalam Bahasa Inggris", singkatan: "LBE" },
  { id: "pm", nama: "Penalaran Matematika", singkatan: "PM" },
];

const TENTOR = {
  pu: ["Rangga Saputra", "Universitas Gadjah Mada", "Filsafat"],
  ppu: ["Nadia Putri", "Universitas Indonesia", "Ilmu Komunikasi"],
  pbm: ["Fikri Ramadhan", "Universitas Negeri Malang", "Sastra Indonesia"],
  pk: ["Laras Wulandari", "Institut Teknologi Sepuluh Nopember", "Matematika"],
  lbi: ["Yoga Pratama", "Universitas Airlangga", "Bahasa dan Sastra Indonesia"],
  lbe: ["Citra Maharani", "Universitas Brawijaya", "Sastra Inggris"],
  pm: ["Bima Nugroho", "Institut Teknologi Bandung", "Statistika"],
};
const FASILITATOR = { A: "Dewi Anggraini", B: "Hendra Wijaya" };
const PESERTA = {
  A: ["Alya Rahmawati", "Bagas Prasetyo", "Citra Lestari", "Dimas Kurniawan"],
  B: ["Eka Safitri", "Farhan Hidayat", "Gita Permata", "Hafiz Maulana"],
};
const MENUNGGU = ["Indah Sari", "Joko Santoso", "Kirana Ayu"];
const SEKOLAH = ["SMAN 1 Contoh", "SMAN 2 Contoh", "MAN 1 Contoh", "SMK Contoh Mandiri"];
const KOTA = ["Kabupaten Gresik", "Kabupaten Lamongan", "Kota Surabaya", "Kabupaten Sidoarjo"];
const MINAT = [
  { kampus: "Universitas Indonesia", jurusan: "Kedokteran" },
  { kampus: "Institut Teknologi Bandung", jurusan: "Teknik Informatika" },
  { kampus: "Universitas Gadjah Mada", jurusan: "Psikologi" },
  { kampus: "Universitas Airlangga", jurusan: "Farmasi" },
  { kampus: "Universitas Brawijaya", jurusan: "Akuntansi" },
];
const MOTIVASI =
  "Saya ingin masuk perguruan tinggi negeri impian saya. Di sekolah saya belum ada bimbingan UTBK yang terjangkau, jadi program ini sangat membantu. Saya berjanji hadir di setiap pertemuan dan mengerjakan semua tryout.";

/** Daftar akun dummy: `{kunci, peran, label, nama, email, kelas?, mapel?, menunggu?}`. */
function rencanaAkun() {
  const akun = [];
  for (const m of MAPEL) akun.push({ kunci: `tentor-${m.id}`, peran: "tentor", label: `Tentor ${m.singkatan}`, nama: TENTOR[m.id][0], email: `uji.tentor.${m.id}@example.com`, mapel: m.id });
  for (const k of ["A", "B"]) akun.push({ kunci: `fasil-${k}`, peran: "fasilitator", label: `Fasilitator kelas ${k}`, nama: FASILITATOR[k], email: `uji.fasil.${k.toLowerCase()}@example.com`, kelas: k });
  for (const k of ["A", "B"]) {
    PESERTA[k].forEach((nama, i) => akun.push({ kunci: `peserta-${k}${i + 1}`, peran: "peserta", label: `Peserta kelas ${k}`, nama, email: `uji.peserta.${k.toLowerCase()}${i + 1}@example.com`, kelas: k }));
  }
  MENUNGGU.forEach((nama, i) => akun.push({ kunci: `pendaftar-${i + 1}`, peran: "peserta", label: "Pendaftar menunggu seleksi", nama, email: `uji.pendaftar${i + 1}@example.com`, menunggu: true }));
  return akun;
}

/** Sandi bersama yang mudah diketik di ponsel: `Uji-Kertas-` + 4 huruf/angka acak. */
function sandiBersama() {
  const abjad = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  return `Uji-Kertas-${Array.from({ length: 4 }, () => abjad[randomInt(abjad.length)]).join("")}`;
}

// ---------------------------------------------------------------------------------------------
// Foto profil netral (PNG siluet, bukan foto orang)
// ---------------------------------------------------------------------------------------------

const WARNA = [
  [214, 228, 240],
  [232, 222, 210],
  [220, 236, 220],
  [238, 224, 232],
  [226, 226, 240],
];

function fotoPng(i) {
  const [w, h] = [300, 400];
  const latar = WARNA[i % WARNA.length];
  const siluet = latar.map((c) => Math.round(c * 0.55));
  const baris = Buffer.alloc((w * 3 + 1) * h);
  for (let y = 0; y < h; y++) {
    const awal = y * (w * 3 + 1);
    baris[awal] = 0;
    for (let x = 0; x < w; x++) {
      const kepala = (x - 150) ** 2 + (y - 150) ** 2 < 62 ** 2;
      const bahu = y > 240 && ((x - 150) / 125) ** 2 + ((y - 400) / 150) ** 2 < 1;
      const c = kepala || bahu ? siluet : latar;
      baris.set(c, awal + 1 + x * 3);
    }
  }
  const potong = (jenis, isi) => {
    const panjang = Buffer.alloc(4);
    panjang.writeUInt32BE(isi.length);
    const jenisIsi = Buffer.concat([Buffer.from(jenis, "ascii"), isi]);
    const crc = Buffer.alloc(4);
    crc.writeUInt32BE(crc32(jenisIsi));
    return Buffer.concat([panjang, jenisIsi, crc]);
  };
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0);
  ihdr.writeUInt32BE(h, 4);
  ihdr.set([8, 2, 0, 0, 0], 8);
  const png = Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    potong("IHDR", ihdr),
    potong("IDAT", deflateSync(baris)),
    potong("IEND", Buffer.alloc(0)),
  ]);
  return { tipe: "image/png", base64: png.toString("base64") };
}

// ---------------------------------------------------------------------------------------------
// Waktu dan jadwal (WIB)
// ---------------------------------------------------------------------------------------------

/** Milidetik untuk tanggal `YYYY-MM-DD` jam `jam:menit` WIB. */
function msWib(tanggal, jam = 0, menit = 0) {
  const [y, m, d] = tanggal.split("-").map(Number);
  return Date.UTC(y, m - 1, d, jam - 7, menit);
}
const tambahHari = (tanggal, n) => new Date(msWib(tanggal) + 7 * JAM + n * HARI).toISOString().slice(0, 10);

/** Senin terdekat sesudah hari ini (WIB). */
function seninBerikut() {
  const hariIni = new Date(Date.now() + 7 * JAM).toISOString().slice(0, 10);
  for (let n = 1; n <= 7; n++) {
    const t = tambahHari(hariIni, n);
    if (new Date(`${t}T00:00:00Z`).getUTCDay() === 1) return t;
  }
  throw new Error("tidak ada Senin");
}

/** Hari pertemuan dalam satu fase (Senin sampai Kamis minggu pertama, Senin sampai Rabu minggu kedua). */
const HARI_FASE = [0, 1, 2, 3, 7, 8, 9];

/**
 * Jadwal 28 pertemuan 19.00 sampai 21.00 WIB. Pada hari ke-i, kelas A belajar mapel ke-i dan kelas B mapel ke-(i+1),
 * jadi tentor yang mengajar kelas A dan B untuk satu mapel tidak pernah bentrok.
 */
function rencanaJadwal(fase) {
  const jadwal = [];
  for (const f of fase) {
    HARI_FASE.forEach((selisih, i) => {
      const tanggal = tambahHari(f.mulai, selisih);
      for (const [kelas, geser] of [["A", 0], ["B", 1]]) {
        const m = MAPEL[(i + geser) % MAPEL.length];
        jadwal.push({ id: `${kelas}_${m.id}_${f.no}`, tanggal, mulaiMs: msWib(tanggal, 19), selesaiMs: msWib(tanggal, 21), kelas, mapel: m.id, fase: f.no });
      }
    });
  }
  return jadwal;
}

// ---------------------------------------------------------------------------------------------
// Profil akun dan isi formulir pendaftaran
// ---------------------------------------------------------------------------------------------

const tahunIni = new Date().getUTCFullYear();

/** Profil lengkap (A-160): peserta SMA kelas XII atau gap year, staf mahasiswa S1. `adaFoto` ditulis server saat foto diunggah. */
function profilDummy(r, i) {
  const staf = r.peran === "tentor" || r.peran === "fasilitator";
  const kota = staf ? "Kota Surabaya" : KOTA[i % KOTA.length];
  const pendidikan = staf
    ? {
        jenjang: "s1",
        s1: {
          kampus: r.mapel ? TENTOR[r.mapel][1] : "Universitas Negeri Surabaya",
          fakultas: "Fakultas Contoh",
          prodi: r.mapel ? TENTOR[r.mapel][2] : "Pendidikan Sosiologi",
          tahunMasuk: String(tahunIni - 3 - (i % 3)),
        },
      }
    : {
        sekolah: SEKOLAH[i % SEKOLAH.length],
        minat: [MINAT[i % MINAT.length], MINAT[(i + 2) % MINAT.length]],
        ...(i % 3 === 2 ? { jenjang: "gapYear", tahunLulus: String(tahunIni - 1) } : { jenjang: "sma", kelas: "XII" }),
      };
  return {
    nama: r.nama,
    noHp: `0812${String(30000000 + i * 1111).padStart(8, "0")}`,
    instagram: `uji.e2e${i + 1}`,
    jenisKelamin: i % 2 === 0 ? "perempuan" : "lakiLaki",
    tanggalLahir: `${tahunIni - (staf ? 22 : 19) - (i % 2)}-0${(i % 9) + 1}-15`,
    provinsi: "Jawa Timur",
    kota,
    alamat: `Jalan Uji Coba Nomor ${i + 1}`,
    kodePos: "61100",
    ...pendidikan,
    setujuData: true,
    versiPersetujuan: S.VERSI_KEBIJAKAN,
  };
}

const PERTANYAAN_PESERTA = [
  { id: "motivasi", label: "Surat motivasi", keterangan: "Ceritakan alasanmu ikut program ini.", jenis: "teks", wajib: true, maks: 3000 },
  { id: "asal", label: "Dari mana kamu tahu program ini?", jenis: "pilihan", wajib: false, opsi: [{ id: "ig", label: "Instagram" }, { id: "teman", label: "Teman sekolah" }, { id: "guru", label: "Guru BK" }] },
  { id: "bukti", label: "Tangkapan layar mengikuti Instagram komunitas", jenis: "gambar", wajib: true },
];

/** Isian `daftarProgram` di luar data profil. */
function kirimanDaftar(r, i) {
  if (r.peran === "peserta") {
    return {
      data: { setuju: { data: true, rekaman: true, kontrak: true, versi: S.VERSI_KEBIJAKAN } },
      isian: { motivasi: { teks: MOTIVASI }, asal: { pilihan: [["ig", "teman", "guru"][i % 3]] } },
      berkas: { bukti: { nama: "tangkapan-layar.png", ...fotoPng(i + 1) } },
    };
  }
  return {
    data: {
      pilihanMapel: r.mapel ? [r.mapel] : ["pu", "pbm"],
      pengalaman: r.peran === "tentor" ? "Pernah menjadi tentor sebaya selama dua tahun." : "Pernah menjadi panitia kegiatan belajar di kampus.",
      kesanggupan: true,
      setuju: { data: true, rekaman: true, tampilTim: true, versi: S.VERSI_KEBIJAKAN },
    },
  };
}

// ---------------------------------------------------------------------------------------------
// Manifest
// ---------------------------------------------------------------------------------------------

class Manifest {
  constructor(berkas, isi) {
    this.berkas = berkas;
    this.isi = isi;
  }
  simpan() {
    mkdirSync(dirname(this.berkas), { recursive: true });
    writeFileSync(`${this.berkas}.tmp`, `${JSON.stringify(this.isi, null, 2)}\n`, { mode: 0o600 });
    renameSync(`${this.berkas}.tmp`, this.berkas);
  }
}

// ---------------------------------------------------------------------------------------------
// Pembersihan
// ---------------------------------------------------------------------------------------------

const EMAIL_UJI = /^uji\.[a-z0-9.-]+@example\.com$/;

async function bersihkan(ling, m, namaBucket) {
  const db = getFirestore(ling.appAdmin);
  const auth = getAuth(ling.appAdmin);
  const bucket = getStorage(ling.appAdmin).bucket(namaBucket);
  const { programId: P, ujianId: U } = m.isi;
  const uidUji = m.isi.akun.filter((a) => a.uid && EMAIL_UJI.test(a.email));

  if (U) {
    const sesi = await db.collection("sesi").where("ujianId", "==", U).get();
    for (const d of sesi.docs) await db.recursiveDelete(d.ref);
    await db.recursiveDelete(db.doc(`ujian/${U}`));
    log(`tryout ${U} dan ${sesi.size} sesi dihapus`);
  }
  if (P) {
    const dok = await db.doc(`program/${P}`).get();
    if (dok.exists && dok.get("uji") !== true) throw new Error(`program/${P} bukan program uji; tidak dihapus.`);
    const bank = await db.collection("bank_soal").where("programId", "==", P).get();
    const bankPenulis = uidUji.length ? await db.collection("bank_soal").where("penulisUid", "in", uidUji.slice(0, 30).map((a) => a.uid)).get() : { docs: [] };
    const idBank = new Set([...bank.docs, ...bankPenulis.docs].map((d) => d.ref.path));
    for (const j of idBank) await db.doc(j).delete();
    await db.recursiveDelete(db.doc(`program/${P}`));
    const anggota = await db.collection("keanggotaan").where("programId", "==", P).get();
    for (const d of anggota.docs) await d.ref.delete();
    for (const awalan of [`foto/${P}/`, `materi/${P}/`]) await bucket.deleteFiles({ prefix: awalan }).catch(() => {});
    log(`program ${P}, ${idBank.size} bank soal, ${anggota.size} keanggotaan, dan berkas Storage dihapus`);
  }
  for (const a of m.isi.akun.filter((x) => EMAIL_UJI.test(x.email))) {
    const u = a.uid ? await auth.getUser(a.uid).catch(() => null) : await auth.getUserByEmail(a.email).catch(() => null);
    if (!u || u.email !== a.email) continue;
    const profil = await db.doc(`pengguna/${u.uid}`).get();
    if (profil.exists && profil.get("email") === a.email) await profil.ref.delete();
    await bucket.file(`fotoAkun/${u.uid}/formal`).delete().catch(() => {});
    await auth.deleteUser(u.uid);
  }
  log("akun dan profil dummy dihapus");
  m.isi.dibersihkan = new Date().toISOString();
  m.simpan();
}

// ---------------------------------------------------------------------------------------------
// Utama
// ---------------------------------------------------------------------------------------------

let ling;
try {
  ling = siapkanLingkungan({ target: o.target, proyek: o.proyek, sayaPaham: o["saya-paham"] });
} catch (e) {
  if (e instanceof GalatPakai) gagalPakai(e.message);
  throw e;
}
const namaBucket =
  ling.target === "produksi" ? JSON.parse(readFileSync(join(AKAR, "apps/portal/env/produksi.json"), "utf8")).FIREBASE_STORAGE_BUCKET : `${ling.proyek}.appspot.com`;

if (o.bersihkan) {
  const berkas = join(FOLDER_DATA, `${o.bersihkan}.json`);
  if (!/^e2e-\d{8}-\d{6}$/.test(o.bersihkan) || !existsSync(berkas)) gagalPakai(`manifest ${berkas} tidak ada.`);
  const m = new Manifest(berkas, JSON.parse(readFileSync(berkas, "utf8")));
  if (m.isi.target !== ling.target || m.isi.proyek !== ling.proyek) gagalPakai(`manifest untuk ${m.isi.target}/${m.isi.proyek}.`);
  await bersihkan(ling, m, namaBucket);
  await deleteApp(ling.appAdmin);
  process.exit(0);
}

const mulai = o.mulai ?? seninBerikut();
if (!/^\d{4}-\d{2}-\d{2}$/.test(mulai) || new Date(`${mulai}T00:00:00Z`).getUTCDay() !== 1) gagalPakai("--mulai harus tanggal Senin YYYY-MM-DD.");
const fase = [
  { no: 1, nama: "Fase 1", mulai, selesai: tambahHari(mulai, 13) },
  { no: 2, nama: "Fase 2", mulai: tambahHari(mulai, 14), selesai: tambahHari(mulai, 27) },
];
const jadwal = rencanaJadwal(fase);

const sekarang = new Date();
const d2 = (n) => String(n).padStart(2, "0");
const runId = `e2e-${sekarang.getFullYear()}${d2(sekarang.getMonth() + 1)}${d2(sekarang.getDate())}-${d2(sekarang.getHours())}${d2(sekarang.getMinutes())}${d2(sekarang.getSeconds())}`;
const sandi = sandiBersama();
const rencana = rencanaAkun();
const judul = `[UJI] Bimbel Desember ${mulai.slice(0, 4)}`;
const m = new Manifest(join(FOLDER_DATA, `${runId}.json`), {
  runId,
  target: ling.target,
  proyek: ling.proyek,
  dibuat: sekarang.toISOString(),
  judul,
  sandi,
  fase,
  jadwal: jadwal.map(({ id, tanggal, kelas, mapel, fase: f }) => ({ id, tanggal, kelas, mapel, fase: f, jam: "19.00-21.00 WIB" })),
  programId: null,
  ujianId: null,
  bankSoal: [],
  akun: [],
  kesiapan: null,
  dibersihkan: null,
});
m.simpan();
log(`jalan ${runId} di ${ling.target} (${ling.proyek}); fase 1 mulai ${mulai}; manifest ${m.berkas}`);

const db = getFirestore(ling.appAdmin);
const auth = getAuth(ling.appAdmin);
const apps = [];
let penyemai = null;

try {
  // 1. Akun dan profil
  for (const r of rencana) {
    if (await auth.getUserByEmail(r.email).catch(() => null)) throw new Error(`${r.email} sudah ada. Bersihkan jalan sebelumnya dulu.`);
  }
  const emailPenyemai = `uji.penyemai-${runId.slice(4)}@example.com`;
  const semua = [...rencana, { kunci: "penyemai", peran: "admin", label: "Admin penyemai sementara", nama: "Penyemai Data Uji", email: emailPenyemai }];
  for (const r of semua) {
    const catatan = { kunci: r.kunci, peran: r.peran, label: r.label, nama: r.nama, email: r.email, kelas: r.kelas ?? null, mapel: r.mapel ?? null, menunggu: r.menunggu === true };
    m.isi.akun.push(catatan);
    m.simpan();
    const kataSandi = r.kunci === "penyemai" ? randomBytes(24).toString("base64url") : sandi;
    const u = await auth.createUser({ email: r.email, password: kataSandi, emailVerified: true, displayName: r.nama });
    catatan.uid = u.uid;
    r.uid = u.uid;
    r.sandi = kataSandi;
    m.simpan();
    const isiProfil = r.peran === "admin" ? { nama: r.nama, setujuData: true } : profilDummy(r, rencana.indexOf(r));
    await db.doc(`pengguna/${u.uid}`).set({
      ...isiProfil,
      email: r.email,
      peran: r.peran === "admin" ? "admin" : "siswa",
      dibuat: ts(Date.now()),
      diperbarui: ts(Date.now()),
    });
  }
  log(`${semua.length} akun dibuat (termasuk admin penyemai sementara)`);

  const klien = await masukSemua(ling, semua, apps, { log: () => {} });
  const k = Object.fromEntries(klien.map((x) => [x.kunci, x]));
  penyemai = k.penyemai;
  const panggil = (akun, nama, data) => akun.panggil(nama, data, 120_000);
  const admin = (aksi, data = {}) => panggil(penyemai, "kelolaProgram", { aksi, ...data });
  log("semua akun masuk");
  for (const [i, r] of rencana.entries()) await panggil(k[r.kunci], "ambilFoto", { aksi: "akunSimpan", foto: fotoPng(i) });
  log(`${rencana.length} foto profil diunggah`);

  // 2. Program: buat (uji), pertemuan, jadwal, terbit dengan pendaftaran dibuka sampai Minggu sebelum fase 1
  const panduan = {
    peserta: "Hadir tepat waktu, pindai QR absen yang dibagikan fasilitator, dan kerjakan tryout program. Program ini data uji.",
    tentor: "Siapkan materi tiap pertemuan di menu Materi dan tulis soal latihan di Bank soal. Program ini data uji.",
    fasilitator: "Pasang tautan Meet, buka absen saat pertemuan, dan isi tautan rekaman sesudahnya. Program ini data uji.",
  };
  const dibuat = await admin("simpan", {
    jenis: "bimbel",
    perubahan: {
      judul,
      uji: true,
      deskripsi: "Program uji coba end-to-end Desember 2026. Semua orang, nilai, dan tautan di sini adalah data dummy.",
      fase,
      panduan,
      tampilNama: "singkat",
    },
  });
  const P = dibuat.programId;
  m.isi.programId = P;
  m.simpan();
  const bp = await admin("buatPertemuan", { programId: P });
  log(`program ${P} dibuat; ${bp.dibuat} pertemuan`);
  const aj = await admin("aturJadwal", { programId: P, pertemuan: jadwal.map(({ id, mulaiMs, selesaiMs }) => ({ id, mulaiMs, selesaiMs })) });
  log(`jadwal diterapkan: ${aj.diterapkan}; peringatan: ${aj.peringatan.length ? aj.peringatan.join(" | ") : "-"}`);

  const tutupDaftar = msWib(mulai) - MENIT;
  const bukaDaftar = Date.now() - JAM;
  const staf = (kuota, info) => ({ buka: bukaDaftar, tutup: tutupDaftar, kuota, info, pertanyaan: [], jenjang: ["s1", "s2"] });
  await admin("simpan", {
    programId: P,
    perubahan: {
      status: "terbit",
      buka: bukaDaftar,
      tutup: tutupDaftar,
      kuota: 30,
      seleksi: "manual",
      pendaftaran: {
        peserta: { info: "Terbuka untuk siswa kelas 12 dan gap year. Data uji.", jenjang: ["sma", "gapYear"], pertanyaan: PERTANYAAN_PESERTA },
        tentor: staf(14, "Untuk mahasiswa dan alumni. Data uji."),
        fasilitator: staf(7, "Untuk mahasiswa dan alumni. Data uji."),
      },
    },
  });
  log("program terbit; pendaftaran dibuka sampai Minggu 23.59 WIB");

  // 3. Pendaftaran, berurutan. Data akun diambil server dari profil; formulir hanya mengirim persetujuan, isian staf, dan jawaban.
  for (const [i, r] of rencana.entries()) await panggil(k[r.kunci], "daftarProgram", { programId: P, peran: r.peran, ...kirimanDaftar(r, i) });
  log(`${rencana.length} pendaftaran terkirim`);

  // 4. Seleksi: staf dan 8 peserta diterima; 3 pendaftar tetap menunggu
  const keputusan = rencana.filter((r) => !r.menunggu).map((r) => (r.peran === "peserta" ? { uid: r.uid, status: "diterima", kelas: r.kelas } : { uid: r.uid, status: "diterima" }));
  await panggil(penyemai, "kelolaPendaftar", { aksi: "putuskan", programId: P, keputusan });
  log(`${keputusan.length} pendaftar diterima`);

  // 5. Penempatan: tentor per mapel di kelas A dan B, fasilitator per kelas
  const uidDari = (kunci) => k[kunci].uid;
  const slot = [];
  for (const kelas of ["A", "B"]) for (const mp of MAPEL) slot.push({ slotId: `${kelas}_${mp.id}`, tentor: [uidDari(`tentor-${mp.id}`)], fasilitator: [uidDari(`fasil-${kelas}`)] });
  const as = await panggil(penyemai, "kelolaPendaftar", { aksi: "aturSlot", programId: P, slot });
  log(`penempatan: ${as.diperbarui} slot; peringatan: ${as.peringatan.length}`);

  // 6. Meet fase 1 (fase 2 sengaja kosong untuk dicoba fasilitator)
  const huruf = "abcdefghijkmnopqrstuvwxyz";
  const acak = (n) => Array.from({ length: n }, () => huruf[randomInt(huruf.length)]).join("");
  const tulis = [];
  for (const j of jadwal.filter((x) => x.fase === 1)) {
    const meet = { tautan: `https://meet.google.com/${acak(3)}-${acak(4)}-${acak(3)}`, diperbarui: ts(Date.now()), diperbaruiOleh: uidDari(`fasil-${j.kelas}`) };
    const g = S.periksaBentukDokumen("meet", meet, j.id);
    if (g.length) throw new Error(`meet ${j.id}: ${g.join("; ")}`);
    tulis.push([`program/${P}/meet/${j.id}`, meet]);
  }

  // 7. Materi contoh untuk dua pertemuan hari Senin
  const seninA = jadwal.find((x) => x.fase === 1 && x.kelas === "A" && x.tanggal === mulai);
  const seninB = jadwal.find((x) => x.fase === 1 && x.kelas === "B" && x.tanggal === mulai);
  for (const [j, n, isi] of [
    [seninA, 1, { jenis: "tautan", judul: "Slide pengantar", url: "https://docs.google.com/presentation/d/contoh-data-uji" }],
    [seninA, 2, { jenis: "catatan", judul: "Ringkasan pertemuan", teks: "## Pokok bahasan\n\n- Pola bilangan\n- Silogisme sederhana\n\nKerjakan latihan di tryout program." }],
    [seninB, 1, { jenis: "tautan", judul: "Bahan bacaan", url: "https://docs.google.com/document/d/contoh-data-uji" }],
  ]) {
    const id = `${j.id}_${n}`;
    const materi = { pertemuanId: j.id, ...isi, penulisUid: uidDari(`tentor-${j.mapel}`), dibuat: ts(Date.now()), diperbarui: ts(Date.now()) };
    const g = S.periksaBentukDokumen("materi", materi, id);
    if (g.length) throw new Error(`materi ${id}: ${g.join("; ")}`);
    tulis.push([`program/${P}/materi/${id}`, materi]);
  }
  const batch = db.batch();
  for (const [jalur, data] of tulis) batch.set(db.doc(jalur), data);
  await batch.commit();
  log(`${tulis.length} dokumen Meet dan materi ditulis`);

  // 8. Bank soal: dua butir diajukan untuk ditinjau admin
  const opsi = (daftar) => daftar.map((teks, i) => ({ id: "ABCDE"[i], teks }));
  for (const [mapel, teks, pilihan, kunci, bahas] of [
    ["pu", "Semua siswa kelas uji rajin belajar. Sebagian yang rajin belajar ikut olimpiade. Simpulan yang pasti benar adalah ...", ["Semua siswa kelas uji ikut olimpiade", "Sebagian siswa kelas uji mungkin ikut olimpiade", "Tidak ada siswa kelas uji yang ikut olimpiade", "Semua peserta olimpiade adalah siswa kelas uji", "Siswa yang tidak rajin ikut olimpiade"], "B", "Premis kedua hanya menyebut sebagian, jadi yang pasti hanya kemungkinan."],
    ["pk", "Jika 3x + 5 = 20, berapakah nilai x?", ["3", "4", "5", "6", "7"], "C", "3x = 15, jadi x = 5."],
  ]) {
    const ref = db.collection("bank_soal").doc();
    const dok = {
      mapel,
      tipe: "pg",
      teks,
      opsi: opsi(pilihan),
      pernyataan: [],
      labelBs: [],
      kunci,
      pembahasan: bahas,
      status: "diajukan",
      penulisUid: uidDari(`tentor-${mapel}`),
      penulisNama: TENTOR[mapel][0],
      programId: P,
      catatanAdmin: "",
      ditinjauOleh: null,
      ditinjauPada: null,
      dipakaiDi: [],
      dibuat: ts(Date.now()),
      diperbarui: ts(Date.now()),
    };
    const g = S.periksaBentukDokumen("bankSoal", dok, ref.id);
    if (g.length) throw new Error(`bank soal: ${g.join("; ")}`);
    await ref.set(dok);
    m.isi.bankSoal.push(ref.id);
    m.simpan();
  }
  log("2 butir bank soal diajukan");

  // 9. Tryout program: dua subtes x 10 soal, buka Senin 00.00 sampai Minggu 23.59 WIB
  const U = `uji-e2e-${runId.slice(4)}`;
  m.isi.ujianId = U;
  m.simpan();
  const soalPu = Array.from({ length: 10 }, (_, i) => {
    const a = 2 + i;
    const deret = [a, a * 2, a * 4, a * 8];
    const benar = a * 16;
    return { teks: `Lanjutkan deret berikut: ${deret.join(", ")}, ...`, benar: String(benar), salah: [benar - a, benar + a, benar * 2, a * 12].map(String), bahas: `Tiap suku dikali 2, jadi suku berikutnya ${a * 8} x 2 = ${benar}.` };
  });
  const soalPk = Array.from({ length: 10 }, (_, i) => {
    const a = 11 + i * 3;
    const b = 4 + (i % 5);
    const benar = a * b;
    return { teks: `Berapakah ${a} x ${b}?`, benar: String(benar), salah: [benar + b, benar - b, benar + 10, benar - 1].map(String), bahas: `${a} x ${b} = ${benar}.` };
  });
  const n = Date.now();
  const tulisUjian = db.batch();
  tulisUjian.set(db.doc(`ujian/${U}`), {
    judul: "[UJI] Tryout Program Desember",
    deskripsi: "Tryout data uji untuk peserta program. Dua subtes, masing-masing 10 soal.",
    status: "terbit",
    buka: ts(msWib(mulai)),
    tutup: ts(msWib(tambahHari(mulai, 6), 23, 59)),
    subtes: [
      { id: "pu", nama: "Penalaran Umum", singkatan: "PU", durasiDetik: 15 * 60 },
      { id: "pk", nama: "Pengetahuan Kuantitatif", singkatan: "PK", durasiDetik: 15 * 60 },
    ],
    programId: P,
    pengaturan: {
      acakSoal: true,
      acakOpsi: true,
      urutanBebas: false,
      tampilkanHasil: "segera",
      tampilkanPembahasan: true,
      pengawasan: { aktif: true, batasPelanggaran: 0, layarPenuh: false },
    },
    jumlahSoal: { pu: 10, pk: 10 },
    dibuatOleh: penyemai.uid,
    dibuat: ts(n),
    diperbarui: ts(n),
  });
  for (const [subtesId, daftar] of [["pu", soalPu], ["pk", soalPk]]) {
    daftar.forEach((s, i) => {
      const pilihan = [s.benar, ...s.salah];
      const urutan = [0, 1, 2, 3, 4].sort(() => Math.random() - 0.5);
      const ops = urutan.map((j, posisi) => ({ id: "abcde"[posisi], teks: pilihan[j] }));
      const kunci = ops[urutan.indexOf(0)].id;
      tulisUjian.set(db.doc(`ujian/${U}/soal/${subtesId}-${String(i + 1).padStart(2, "0")}`), {
        subtesId,
        urutan: i + 1,
        tipe: "pg",
        teks: s.teks,
        opsi: ops,
        kunci,
        pembahasan: s.bahas,
      });
    });
  }
  await tulisUjian.commit();
  log(`tryout ${U} dibuat`);

  // 10. Kesiapan
  const kes = await admin("kesiapan", { programId: P });
  m.isi.kesiapan = { tahap: kes.tahap, blokir: kes.blokir.map((b) => b.kode), peringatan: kes.peringatan.map((b) => `${b.kode}: ${b.pesan}`) };
  m.simpan();
  log(`kesiapan: tahap ${kes.tahap}; blokir ${m.isi.kesiapan.blokir.length}; peringatan ${m.isi.kesiapan.peringatan.join(" | ") || "-"}`);
} catch (e) {
  console.error(e);
  log("GAGAL; membersihkan sisa...");
  await tutupKlien(apps);
  await bersihkan(ling, m, namaBucket).catch((g) => console.error(g));
  await deleteApp(ling.appAdmin);
  process.exit(1);
}

// Admin penyemai dihapus; akun dummy lain tetap ada untuk dicoba.
await tutupKlien(apps);
const catatanPenyemai = m.isi.akun.find((a) => a.kunci === "penyemai");
await db.doc(`pengguna/${catatanPenyemai.uid}`).delete();
await auth.deleteUser(catatanPenyemai.uid);
catatanPenyemai.dihapus = new Date().toISOString();
m.simpan();
log("admin penyemai dihapus");
await deleteApp(ling.appAdmin);
log(`selesai. Sandi semua akun dummy: ${sandi}. Rincian di ${m.berkas}`);
process.exit(0);
