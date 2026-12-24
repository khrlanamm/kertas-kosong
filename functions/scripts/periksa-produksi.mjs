#!/usr/bin/env node
/**
 * Pemeriksaan produksi BACA-SAJA sebelum rilis program bimbel (docs/rilis-bimbel.md, bagian "Pemeriksaan baca-saja
 * produksi"). Hanya membaca: hitungan dokumen (`count()`), daftar kolom `jenis`, `status`, `uji`, dan `programId`
 * dengan `select()`. Tidak ada penulisan, tidak ada penghapusan, dan tidak ada isi dokumen, uid, atau data pribadi
 * yang dicetak: hasilnya hanya angka dan nama koleksi.
 *
 *   node functions/scripts/periksa-produksi.mjs --proyek=<id-proyek>
 *
 * `--proyek` WAJIB, supaya skrip tidak pernah menyentuh proyek yang salah. Tanpa itu skrip menolak berjalan. Skrip
 * juga menolak berjalan bila variabel emulator Firebase aktif, karena hitungan dari emulator tidak mencerminkan
 * produksi, dan menolak id proyek berawalan `demo-`.
 *
 * Kredensial: kredensial default aplikasi milik pengguna yang menjalankan (`gcloud auth application-default login`),
 * bukan berkas service account di `secrets/`. Paket: `firebase-admin` yang sudah ada di `functions/node_modules`.
 *
 * Kode keluar:
 *   0  tidak ada temuan yang menghalangi rilis (peringatan boleh ada; baca dan putuskan sendiri)
 *   1  ada temuan yang menghalangi rilis (mis. nama koleksi baru sudah terpakai)
 *   2  skrip tidak dijalankan: argumen salah, tanpa --proyek, emulator aktif, atau produksi tidak bisa dibaca
 *
 * Skrip ini dipakai dua kali: sebelum rilis (semua koleksi baru harus kosong) dan sesudah uji coba Desember, setelah
 * program uji dihapus (semuanya harus kembali ke nol). Sesudah program asli berjalan, temuan "nama koleksi baru
 * sudah terpakai" memang wajar dan bukan lagi gerbang rilis.
 */
import { pathToFileURL } from "node:url";
import { parseArgs } from "node:util";
import { applicationDefault, deleteApp, initializeApp } from "firebase-admin/app";
import { getFirestore } from "firebase-admin/firestore";

/** Koleksi akar baru program bimbel: harus kosong sebelum rilis (nama tidak boleh sudah terpakai). */
export const KOLEKSI_BARU_AKAR = ["keanggotaan", "bank_soal", "alumni", "kabar", "bacaanKabar", "konsultasiSeminar", "sertifikat", "berkasSertifikat", "verifikasi", "akunDihapus"];

/** Subkoleksi baru di bawah `program` (dan `pertemuan`): dihitung lewat collectionGroup, juga harus kosong sebelum rilis. */
export const SUBKOLEKSI_BARU = [
  "catatanInternal",
  "slot",
  "pertemuan",
  "meet",
  "materi",
  "absen",
  "skor",
  "koreksi",
  "abstrak",
  "kampanye",
  "hadiah",
  "kabar",
  "jawaban",
  "rahasia",
  "coba",
];

/** Koleksi lama portal sebelumnya: datanya masih ada, terkunci rules, dan namanya tidak boleh dipakai ulang. Hanya info. */
export const KOLEKSI_LAMA = ["rekaman", "kehadiran", "jadwal_tryout", "tautan_penting", "tryout"];

/** Paling banyak dokumen `program` dan `ujian` yang dibaca untuk rincian (tanpa isi; hanya kolom yang dipilih). */
export const BATAS_BACA = 5000;

const POLA_PROYEK = /^[a-z][a-z0-9-]{4,28}[a-z0-9]$/;
const VARIABEL_EMULATOR = ["FIRESTORE_EMULATOR_HOST", "FIREBASE_AUTH_EMULATOR_HOST", "FIREBASE_STORAGE_EMULATOR_HOST", "FUNCTIONS_EMULATOR"];

const BANTUAN = `Pemakaian: node functions/scripts/periksa-produksi.mjs --proyek=<id-proyek>

Pemeriksaan BACA-SAJA produksi sebelum rilis program bimbel. --proyek wajib.
Kode keluar: 0 aman, 1 ada temuan yang menghalangi rilis, 2 skrip tidak dijalankan.`;

/** Uraikan argumen. Melempar Error berpesan Indonesia bila salah. `{ bantuan: true }` bila diminta bantuan. */
export function uraiArgumen(argv) {
  let nilai;
  try {
    nilai = parseArgs({
      args: argv,
      options: { proyek: { type: "string" }, bantuan: { type: "boolean", short: "h" } },
      allowPositionals: false,
      strict: true,
    }).values;
  } catch {
    throw new Error("Argumen salah atau tidak dikenal. Pakai --proyek=<id-proyek>.");
  }
  if (nilai.bantuan === true) return { bantuan: true };
  const proyek = nilai.proyek;
  if (proyek === undefined || proyek === "") {
    throw new Error("--proyek=<id-proyek> wajib diisi, supaya skrip tidak menyentuh proyek yang salah.");
  }
  if (!POLA_PROYEK.test(proyek)) throw new Error("Id proyek tidak sah (huruf kecil, angka, dan tanda hubung; 6 sampai 30 karakter).");
  if (proyek.startsWith("demo-")) throw new Error("Proyek demo hanya untuk emulator, bukan produksi.");
  return { bantuan: false, proyek };
}

/** Tolak bila variabel emulator aktif. Melempar Error berpesan Indonesia. */
export function periksaLingkungan(env) {
  const aktif = VARIABEL_EMULATOR.filter((nama) => typeof env[nama] === "string" && env[nama] !== "");
  if (aktif.length > 0) {
    throw new Error(`Variabel emulator aktif (${aktif.join(", ")}). Hitungan dari emulator bukan produksi: hapus variabelnya dulu.`);
  }
}

/** Kode galat saja (tanpa pesan, yang bisa memuat nama dokumen atau proyek). */
function kodeGalat(galat) {
  const kode = galat !== null && typeof galat === "object" ? galat.code : undefined;
  return typeof kode === "string" || typeof kode === "number" ? String(kode) : "tidak-diketahui";
}

/** Nama pendek aman cetak (jenis, status); selain itu "tidak-dikenal". */
function namaAman(v) {
  return typeof v === "string" && /^[a-z]{1,20}$/.test(v) ? v : "tidak-dikenal";
}

/** Hitung dokumen sebuah kueri dengan `count()`. Hasil `{ jumlah }` atau `{ galat: kode }`. */
async function hitung(kueri) {
  try {
    const snap = await kueri.count().get();
    return { jumlah: snap.data().count };
  } catch (galat) {
    return { galat: kodeGalat(galat) };
  }
}

async function bacaProgram(db) {
  try {
    const snap = await db.collection("program").select("jenis", "status", "uji").limit(BATAS_BACA + 1).get();
    const dokumen = snap.docs.slice(0, BATAS_BACA);
    const perJenis = {};
    let uji = 0;
    for (const d of dokumen) {
      const jenis = namaAman(d.get("jenis"));
      const status = namaAman(d.get("status"));
      if (perJenis[jenis] === undefined) perJenis[jenis] = {};
      perJenis[jenis][status] = (perJenis[jenis][status] ?? 0) + 1;
      if (d.get("uji") === true) uji += 1;
    }
    return { jumlah: dokumen.length, terpotong: snap.docs.length > BATAS_BACA, perJenis, uji };
  } catch (galat) {
    return { galat: kodeGalat(galat) };
  }
}

async function bacaUjian(db) {
  try {
    const snap = await db.collection("ujian").select("programId").limit(BATAS_BACA + 1).get();
    const dokumen = snap.docs.slice(0, BATAS_BACA);
    let berProgramId = 0;
    for (const d of dokumen) {
      const id = d.get("programId");
      if (typeof id === "string" && id !== "") berProgramId += 1;
    }
    return { jumlah: dokumen.length, terpotong: snap.docs.length > BATAS_BACA, berProgramId };
  } catch (galat) {
    return { galat: kodeGalat(galat) };
  }
}

/**
 * Kumpulkan hitungan dari [db] (Firestore Admin SDK atau tiruannya). Hanya memakai `collection`, `collectionGroup`,
 * `where`, `select`, `limit`, `count`, dan `get`. Tidak mencetak apa pun.
 */
export async function kumpulkan(db) {
  const pengguna = await hitung(db.collection("pengguna"));
  const admin = await hitung(db.collection("pengguna").where("peran", "==", "admin"));
  const koleksiBaru = [];
  for (const nama of KOLEKSI_BARU_AKAR) koleksiBaru.push({ nama, lingkup: "akar", ...(await hitung(db.collection(nama))) });
  for (const nama of SUBKOLEKSI_BARU) koleksiBaru.push({ nama, lingkup: "grup", ...(await hitung(db.collectionGroup(nama))) });
  const lama = [];
  for (const nama of KOLEKSI_LAMA) lama.push({ nama, ...(await hitung(db.collection(nama))) });
  return {
    program: await bacaProgram(db),
    pengguna: { total: pengguna, admin },
    ujian: await bacaUjian(db),
    pendaftar: await hitung(db.collectionGroup("pendaftar")),
    koleksiBaru,
    lama,
  };
}

/** Nilai hasil [kumpulkan]: daftar temuan `{ tingkat: "BLOKIR" | "PERINGATAN", kode, pesan }` dan kode keluar 0 atau 1. */
export function nilai(hasil) {
  const temuan = [];
  const blokir = (kode, pesan) => temuan.push({ tingkat: "BLOKIR", kode, pesan });
  const peringatan = (kode, pesan) => temuan.push({ tingkat: "PERINGATAN", kode, pesan });

  for (const k of hasil.koleksiBaru) {
    const nama = k.lingkup === "grup" ? `${k.nama} (di dalam program)` : k.nama;
    if (k.galat !== undefined) {
      // Koleksi akar adalah pemeriksaan utama: tak terbaca berarti tak terbukti kosong. Subkoleksi hanya ada di bawah dokumen
      // program, jadi tak terbaca cukup jadi peringatan (periksa manual di Console).
      if (k.lingkup === "akar") {
        blokir(`tidakBisaDiperiksa:${k.nama}`, `tidak bisa memastikan koleksi baru ${nama} kosong (galat ${k.galat}); jangan rilis sebelum ini jelas`);
      } else {
        peringatan(`tidakBisaDiperiksa:${k.nama}`, `subkoleksi ${nama} tidak bisa dihitung (galat ${k.galat}); periksa manual di Firebase Console`);
      }
    } else if (k.jumlah > 0) {
      blokir(`koleksiBaruTerpakai:${k.nama}`, `batalkan rilis: nama koleksi baru sudah terpakai (${nama}: ${k.jumlah} dokumen)`);
    }
  }

  const p = hasil.program;
  if (p.galat !== undefined) {
    peringatan("programTidakTerbaca", `daftar program tidak bisa dibaca (galat ${p.galat}); periksa koleksi program secara manual`);
  } else if (p.jumlah > 0) {
    peringatan(
      "dataProgramLama",
      `ada ${p.jumlah} dokumen program sebelum migrasi${p.terpotong ? " atau lebih" : ""}. Rules baru memblokir tulis program dari klien dan pendaftar lama tidak punya keanggotaan. Putuskan dulu: bersihkan, migrasi manual, atau tunda rilis`,
    );
  }
  if (hasil.pendaftar.galat !== undefined) {
    peringatan("pendaftarTidakTerbaca", `dokumen pendaftar tidak bisa dihitung (galat ${hasil.pendaftar.galat}); periksa manual`);
  } else if (hasil.pendaftar.jumlah > 0) {
    peringatan("dataPendaftarLama", `ada ${hasil.pendaftar.jumlah} dokumen pendaftar (semua program) yang dibuat sebelum migrasi`);
  }
  if (hasil.ujian.galat !== undefined) {
    peringatan("ujianTidakTerbaca", `daftar ujian tidak bisa dibaca (galat ${hasil.ujian.galat}); periksa manual`);
  } else if (hasil.ujian.berProgramId > 0) {
    peringatan("ujianBerProgram", `ada ${hasil.ujian.berProgramId} ujian yang terhubung ke program; periksa bahwa programnya memang ada`);
  }
  if (hasil.pengguna.admin.galat === undefined && hasil.pengguna.admin.jumlah === 0) {
    peringatan("tanpaAdmin", "belum ada admin: jalankan functions/scripts/jadikan-admin.mjs setelah akun pertama masuk dan melengkapi profil");
  }
  return { temuan, kodeKeluar: temuan.some((t) => t.tingkat === "BLOKIR") ? 1 : 0 };
}

const angka = (h) => (h.galat !== undefined ? `tidak terbaca (galat ${h.galat})` : `${h.jumlah}`);

/** Laporan teks (daftar baris). Hanya angka dan nama koleksi. */
export function formatLaporan(hasil, penilaian, proyek, waktu) {
  const baris = [`Pemeriksaan produksi (baca-saja) untuk proyek ${proyek}`, `Waktu: ${waktu}`, ""];
  const p = hasil.program;
  if (p.galat !== undefined) {
    baris.push(`program: tidak terbaca (galat ${p.galat})`);
  } else {
    baris.push(`program: ${p.jumlah} dokumen${p.terpotong ? " (dibaca sebagian)" : ""}, ${p.uji} bertanda uji`);
    for (const jenis of Object.keys(p.perJenis).sort()) {
      const rincian = Object.keys(p.perJenis[jenis])
        .sort()
        .map((status) => `${status} ${p.perJenis[jenis][status]}`)
        .join(", ");
      baris.push(`  ${jenis}: ${rincian}`);
    }
  }
  baris.push(`pengguna: ${angka(hasil.pengguna.total)} dokumen, ${angka(hasil.pengguna.admin)} admin`);
  const u = hasil.ujian;
  baris.push(u.galat !== undefined ? `ujian: tidak terbaca (galat ${u.galat})` : `ujian: ${u.jumlah} dokumen, ${u.berProgramId} ber-programId`);
  baris.push(`pendaftar (semua program, collectionGroup): ${angka(hasil.pendaftar)} dokumen`);
  baris.push("");
  baris.push("koleksi baru (semuanya harus 0 sebelum rilis):");
  for (const k of hasil.koleksiBaru) baris.push(`  ${k.nama}${k.lingkup === "grup" ? " (di dalam program)" : ""}: ${angka(k)}`);
  baris.push("koleksi lama (hanya info; terkunci rules dan tidak dipakai portal baru):");
  for (const k of hasil.lama) baris.push(`  ${k.nama}: ${angka(k)}`);
  baris.push("");
  if (penilaian.temuan.length === 0) {
    baris.push("Temuan: tidak ada.");
  } else {
    baris.push("Temuan:");
    for (const t of penilaian.temuan) baris.push(`  [${t.tingkat}] ${t.pesan}`);
  }
  baris.push("");
  baris.push(
    penilaian.kodeKeluar === 0
      ? "Hasil: tidak ada temuan yang menghalangi rilis. Peringatan (bila ada) tetap perlu dibaca dan diputuskan."
      : "Hasil: ADA temuan yang menghalangi rilis. Jangan lanjut deploy sebelum dibereskan.",
  );
  return baris;
}

/** Buka Firestore produksi dengan kredensial default aplikasi pengguna. */
async function bukaProduksi(proyek) {
  const app = initializeApp({ projectId: proyek, credential: applicationDefault() }, `periksa-produksi-${proyek}`);
  return { db: getFirestore(app), tutup: () => deleteApp(app) };
}

/**
 * Jalankan seluruh pemeriksaan dan kembalikan kode keluar (tidak memanggil process.exit). [buka] dan [keluaran] bisa
 * diganti untuk uji tanpa jaringan.
 */
export async function utama(argv, env, { buka = bukaProduksi, keluaran = { log: console.log, galat: console.error } } = {}) {
  let opsi;
  try {
    opsi = uraiArgumen(argv);
    if (opsi.bantuan) {
      keluaran.log(BANTUAN);
      return 0;
    }
    periksaLingkungan(env);
  } catch (galat) {
    keluaran.galat(`Ditolak: ${galat.message}`);
    keluaran.galat(BANTUAN);
    return 2;
  }

  let sambungan;
  try {
    sambungan = await buka(opsi.proyek);
  } catch (galat) {
    keluaran.galat(`Ditolak: koneksi ke produksi tidak bisa dibuka (galat ${kodeGalat(galat)}).`);
    return 2;
  }
  try {
    // Uji baca kecil dulu: kredensial atau izin yang salah dilaporkan sebagai satu pesan, bukan puluhan "tidak terbaca".
    const percobaan = await hitung(sambungan.db.collection("pengguna"));
    if (percobaan.galat !== undefined) {
      keluaran.galat(`Ditolak: produksi tidak bisa dibaca (galat ${percobaan.galat}). Masuk dulu dengan: gcloud auth application-default login`);
      return 2;
    }
    const hasil = await kumpulkan(sambungan.db);
    const penilaian = nilai(hasil);
    for (const baris of formatLaporan(hasil, penilaian, opsi.proyek, new Date().toISOString())) keluaran.log(baris);
    return penilaian.kodeKeluar;
  } finally {
    await sambungan.tutup();
  }
}

// Jalankan hanya bila dipanggil langsung (`node periksa-produksi.mjs`), bukan saat diimpor oleh tes.
if (process.argv[1] !== undefined && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exitCode = await utama(process.argv.slice(2), process.env);
}
