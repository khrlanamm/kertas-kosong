#!/usr/bin/env node
/**
 * Uji beban absen QR dan tryout serentak (docs/uji-coba-desember.md, bagian 4).
 *
 *   npm run uji:beban:emulator -- [opsi]                                   emulator lokal (kebenaran data)
 *   npm run uji:beban -- --proyek=kertas-kosong --saya-paham [opsi]        produksi (latensi, 429, kuota)
 *   node scripts/uji-beban.mjs --target=produksi --proyek=kertas-kosong --bersihkan=<runId>
 *
 * Opsi:
 *   --akun=150                jumlah akun uji (1 sampai 300)
 *   --skenario=semua          absen, tryout, gabungan, atau daftar dipisah koma; semua = ketiganya
 *   --sebaran=10              rentang detik waktu pindai (absen) dan tekan Mulai (tryout, paling lama 5)
 *   --durasi-subtes=180       durasi subtes 1 dan sisa waktu subtes 2, dalam detik
 *   --soal=20                 jumlah soal per subtes
 *   --simpan                  jangan bersihkan data uji (untuk diperiksa); bersihkan nanti dengan --bersihkan
 *   --bersihkan=<runId>       hanya bersihkan sisa jalan sebelumnya dari manifestnya
 *
 * Alat ini membuat akun Auth `beban-<runId>-NNN@example.com`, satu program uji (draf, `uji: true`), dan tryout khusus
 * program itu, lalu menghapus semuanya di akhir (juga saat Ctrl-C). Semua yang dibuat dicatat di manifest
 * `functions/.uji-beban/<runId>.json`; laporan di `functions/.uji-beban/<runId>-hasil.json`.
 *
 * Kode keluar: 0 lulus, 1 ada pemeriksaan atau kriteria yang gagal, 2 alat tidak dijalankan (opsi atau lingkungan salah).
 */
import { spawnSync } from "node:child_process";
import { existsSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";

const FOLDER_FUNGSI = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const FOLDER_HASIL = join(FOLDER_FUNGSI, ".uji-beban");

const { values: o } = parseArgs({
  options: {
    target: { type: "string" },
    proyek: { type: "string" },
    "saya-paham": { type: "boolean", default: false },
    akun: { type: "string", default: "150" },
    skenario: { type: "string", default: "semua" },
    sebaran: { type: "string", default: "10" },
    "durasi-subtes": { type: "string", default: "180" },
    soal: { type: "string", default: "20" },
    simpan: { type: "boolean", default: false },
    bersihkan: { type: "string" },
  },
  strict: true,
});

function gagalPakai(pesan) {
  console.error(`uji-beban: ${pesan}`);
  process.exit(2);
}

function angka(nama, min, maks) {
  const n = Number(o[nama]);
  if (!Number.isInteger(n) || n < min || n > maks) gagalPakai(`--${nama} harus bilangan bulat ${min} sampai ${maks}.`);
  return n;
}

if (!["emulator", "produksi"].includes(o.target)) gagalPakai("--target wajib emulator atau produksi.");

// Target emulator tanpa emulator aktif: jalankan diri sendiri di dalam `firebase emulators:exec`.
if (o.target === "emulator" && !process.env.FIRESTORE_EMULATOR_HOST) {
  const argumen = process.argv.slice(2).map((a) => `'${a.replaceAll("'", "'\\''")}'`).join(" ");
  const r = spawnSync(
    "firebase",
    ["emulators:exec", "--project", "demo-kertas-kosong", "--only", "auth,firestore,functions", `node scripts/uji-beban.mjs ${argumen}`],
    { cwd: FOLDER_FUNGSI, stdio: "inherit" },
  );
  process.exit(r.status ?? 2);
}

const { GalatPakai, siapkanLingkungan } = await import("./uji-beban/lingkungan.mjs");
const { SKENARIO, jalankan } = await import("./uji-beban/jalan.mjs");
const { bersihkan } = await import("./uji-beban/bersihkan.mjs");
const { Manifest } = await import("./uji-beban/semai.mjs");
const { deleteApp } = await import("firebase-admin/app");

const log = (pesan) => console.log(`[${new Date().toISOString().slice(11, 19)}] ${pesan}`);

try {
  if (o.bersihkan) {
    const berkas = join(FOLDER_HASIL, `${o.bersihkan}.json`);
    if (!/^beban-\d{8}-\d{6}$/.test(o.bersihkan) || !existsSync(berkas)) gagalPakai(`manifest ${berkas} tidak ada.`);
    const manifest = Manifest.muat(berkas);
    const ling = siapkanLingkungan({ target: o.target, proyek: o.proyek, sayaPaham: o["saya-paham"] });
    if (manifest.isi.target !== ling.target || manifest.isi.proyek !== ling.proyek) {
      gagalPakai(`manifest untuk ${manifest.isi.target}/${manifest.isi.proyek}, bukan ${ling.target}/${ling.proyek}.`);
    }
    const b = await bersihkan(ling, manifest, { log });
    await deleteApp(ling.appAdmin);
    log(b.lulus ? "bersih: tidak ada sisa." : `masih ada sisa: ${b.sisa.join(", ")}`);
    process.exit(b.lulus ? 0 : 1);
  }

  const skenario = o.skenario === "semua" ? SKENARIO : o.skenario.split(",").map((s) => s.trim());
  for (const s of skenario) if (!SKENARIO.includes(s)) gagalPakai(`skenario tidak dikenal: ${s}.`);

  const laporan = await jalankan({
    target: o.target,
    proyek: o.proyek,
    sayaPaham: o["saya-paham"],
    akun: angka("akun", 1, 300),
    skenario,
    sebaranDetik: angka("sebaran", 0, 60),
    durasiSubtesDetik: angka("durasi-subtes", 15, 1800),
    jumlahSoal: angka("soal", 1, 60),
    folder: FOLDER_HASIL,
    simpan: o.simpan,
    tanganiSinyal: true,
    log,
  });

  console.log("\n== Ringkasan panggilan (latensi ms dari klien, semua percobaan) ==");
  for (const [kunci, r] of Object.entries(laporan.ringkasanPanggilan)) {
    const galat = Object.entries(r.galat).map(([k, n]) => `${k}=${n}`).join(" ") || "-";
    console.log(`${kunci.padEnd(34)} n=${String(r.jumlah).padStart(5)}  ok=${String(r.berhasil).padStart(5)}  p50=${r.latensi.p50}  p95=${r.latensi.p95}  p99=${r.latensi.p99}  maks=${r.latensi.maks}  galat: ${galat}`);
  }
  console.log("\n== Pemeriksaan kebenaran ==");
  for (const p of laporan.pemeriksaan) console.log(`${p.lulus ? "LULUS" : "GAGAL"}  ${p.nama}${p.rincian ? ` (${p.rincian})` : ""}`);
  console.log("\n== Kriteria kinerja ==");
  if (laporan.target === "emulator") console.log("(emulator: angka latensi hanya informasi, bukan ukuran produksi)");
  for (const k of laporan.kriteria) console.log(`${k.lulus ? "LULUS" : "GAGAL"}  ${k.nama}: ${JSON.stringify(k.nilai)}`);
  console.log(`\nPembersihan: ${laporan.bersih === null ? "dilewati (--simpan)" : laporan.bersih.lulus ? "bersih" : `SISA ${laporan.bersih.sisa.join(", ")}`}`);
  console.log(`Laporan: ${laporan.berkas}`);

  const lulus = laporan.lulusKebenaran && (laporan.target === "emulator" || laporan.lulusKinerja);
  console.log(lulus ? "\nHASIL: LULUS" : "\nHASIL: GAGAL");
  process.exit(lulus ? 0 : 1);
} catch (e) {
  if (e instanceof GalatPakai) gagalPakai(e.message);
  console.error(e);
  process.exit(1);
}
