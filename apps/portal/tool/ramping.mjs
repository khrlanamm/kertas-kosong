#!/usr/bin/env node
// Mengecilkan unduhan pertama hasil `flutter build web` (A-229), dan menjaga tab lama tetap bisa mengunduh bagiannya. Dipanggil
// tool/build-produksi.sh.
//
// 1. Font. Mesin Flutter mengunduh semua font di assets/FontManifest.json sebelum halaman pertama tampil. Font rumus dan font kode
//    keluar dari daftar itu; berkasnya tetap ada di build. Font rumus didaftarkan Konten.siapkan (lib/widget/konten.dart) saat
//    tampilan rumusnya dimuat, dan kode memakai font portal.
// 2. Bagian yang dimuat belakangan (`deferred as`). dart2js selalu menamainya main.dart.js_1.part.js, juga bila isinya berubah, jadi tab
//    yang dibuka sebelum rilis akan menerima bagian dari rilis yang lain. Namanya diganti menurut isinya.
// 3. Tab lama. Deploy mengganti semua berkas di hosting, sedangkan tab yang dibuka sebelum rilis bisa baru membutuhkan bagiannya
//    sesudahnya. Bagian dari beberapa rilis terakhir karena itu diunduh dari portal yang sedang tayang dan ikut dibawa.
//    bagian.json mencatatnya per rilis, yang terbaru di depan.
//
// Semuanya diperiksa dan diunduh dulu, baru ditulis: build yang gagal di sini tidak berubah sebagian.
//
// Pakai: node tool/ramping.mjs <folder build web> <alamat portal yang tayang>
import { createHash } from "node:crypto";
import fs from "node:fs";
import path from "node:path";

const FONT_DITUNDA = [
  "packages/gpt_markdown/JetBrainsMono",
  "packages/val_latex_flutter/LatinModernRoman",
  "packages/val_latex_flutter/LatinModernSans",
  "packages/val_latex_flutter/LatinModernMono",
  "packages/val_latex_flutter/LatinModernRomanCaps",
];
const BAGIAN = /main\.dart\.js_(\d+)\.part\.js/g;
const BAGIAN_TERPASANG = /^main\.dart\.js_\d+\.([0-9a-f]{16})\.part\.js$/;
const JUMLAH_RILIS = 10;

const sidik = (isi) => createHash("sha256").update(isi).digest("hex").slice(0, 16);

/** Isi FontManifest.json tanpa [FONT_DITUNDA]. */
function tanpaFontDitunda(daftar) {
  const hilang = FONT_DITUNDA.filter((nama) => !daftar.some((k) => k.family === nama));
  if (hilang.length > 0) {
    throw new Error(`FontManifest.json tidak memuat ${hilang.join(", ")}. Paketnya berganti nama font: samakan FONT_DITUNDA dan lib/widget/konten.dart.`);
  }
  return daftar.filter((k) => !FONT_DITUNDA.includes(k.family));
}

/** Nama bagian yang disebut [js], sesudah dipastikan sama dengan yang ada di [berkas]. */
function bagianDipakai(js, berkas) {
  const disebut = new Set([...js.matchAll(BAGIAN)].map(([nama]) => nama));
  const ada = new Set(berkas.filter((nama) => nama.replace(BAGIAN, "") === ""));
  if (disebut.size === 0) throw new Error("Tampilan rumus dan Markdown tidak dipisah dari main.dart.js. Hanya lib/widget/konten.dart yang boleh mengimpor konten_tampil.dart.");
  const beda = [...disebut.symmetricDifference(ada)];
  if (beda.length > 0) throw new Error(`Bagian yang disebut main.dart.js dan berkasnya tidak sama: ${beda.join(", ")}`);
  return [...disebut];
}

async function ambil(alamat) {
  for (let ke = 1; ; ke++) {
    try {
      const jawaban = await fetch(alamat, { signal: AbortSignal.timeout(60_000) });
      if (!jawaban.ok) throw new Error(`HTTP ${jawaban.status}`);
      return { jenis: jawaban.headers.get("content-type") ?? "", isi: Buffer.from(await jawaban.arrayBuffer()) };
    } catch (galat) {
      if (ke === 3) throw new Error(`${alamat} tidak bisa diambil: ${galat.cause?.message ?? galat.message}. Tanpa berkas ini tab yang masih terbuka bisa rusak sesudah deploy. Periksa koneksi, lalu ulangi.`);
    }
  }
}

/** Daftar bagian per rilis yang sedang tayang; kosong bila rilis itu belum mencatatnya. */
async function rilisTayang(alamat) {
  const { jenis, isi } = await ambil(`${alamat}/bagian.json`);
  // Berkas yang tidak ada dijawab index.html (aturan `rewrites` di firebase.json).
  if (jenis.startsWith("text/html")) return [];
  const rilis = JSON.parse(isi);
  if (!Array.isArray(rilis) || !rilis.every(Array.isArray)) throw new Error(`Isi ${alamat}/bagian.json bukan daftar rilis.`);
  const asing = rilis.flat().filter((nama) => !BAGIAN_TERPASANG.test(nama));
  if (asing.length > 0) throw new Error(`${alamat}/bagian.json memuat nama yang tidak dikenal: ${asing.join(", ")}`);
  return rilis;
}

async function utama([folder, alamat]) {
  if (!folder || !/^https?:\/\/[^/]+$/.test(alamat ?? "")) throw new Error("Pakai: node tool/ramping.mjs <folder build web> <alamat portal yang tayang>");
  const berkasFont = path.join(folder, "assets/FontManifest.json"), berkasUtama = path.join(folder, "main.dart.js");
  const font = tanpaFontDitunda(JSON.parse(fs.readFileSync(berkasFont, "utf8")));
  const js = fs.readFileSync(berkasUtama, "utf8");
  const namaBaru = new Map(
    bagianDipakai(js, fs.readdirSync(folder)).map((nama) => [nama, nama.replace(".part.js", `.${sidik(fs.readFileSync(path.join(folder, nama)))}.part.js`)]),
  );
  const rilisIni = [...namaBaru.values()];

  const bagianLama = new Map(), rilis = [rilisIni];
  for (const lama of await rilisTayang(alamat)) {
    if (rilis.length === JUMLAH_RILIS) break;
    if (lama.join() === rilisIni.join()) continue;
    const utuh = [];
    for (const nama of lama) {
      if (!rilisIni.includes(nama) && !bagianLama.has(nama)) {
        const { isi } = await ambil(`${alamat}/${nama}`);
        if (sidik(isi) !== nama.match(BAGIAN_TERPASANG)[1]) {
          console.error(`${nama} dilewati: di portal yang tayang pun isinya sudah tidak cocok.`);
          continue;
        }
        bagianLama.set(nama, isi);
      }
      utuh.push(nama);
    }
    if (utuh.length > 0) rilis.push(utuh);
  }

  fs.writeFileSync(berkasFont, JSON.stringify(font));
  for (const [nama, baru] of namaBaru) fs.renameSync(path.join(folder, nama), path.join(folder, baru));
  for (const [nama, isi] of bagianLama) fs.writeFileSync(path.join(folder, nama), isi);
  fs.writeFileSync(path.join(folder, "bagian.json"), JSON.stringify(rilis));
  fs.writeFileSync(berkasUtama, js.replace(BAGIAN, (nama) => namaBaru.get(nama)));
  console.log(`${FONT_DITUNDA.length} keluarga font dan ${rilisIni.length} bagian main.dart.js dimuat belakangan; ${bagianLama.size} bagian dari ${rilis.length - 1} rilis sebelumnya ikut dibawa.`);
}

utama(process.argv.slice(2)).catch((galat) => {
  console.error(galat.message);
  process.exitCode = 1;
});
