// Unduhan pertama portal (A-229): apps/portal/tool/ramping.mjs di build tiruan, urutannya di build-produksi.sh, logo layar muat yang
// diunduh satu kali saja, dan paket rumus serta Markdown yang tidak boleh kembali ke unduhan pertama.
import assert from "node:assert/strict";
import { spawn, spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { chmodSync, copyFileSync, existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { after, before, beforeEach, describe, test } from "node:test";
import { fileURLToPath } from "node:url";

const AKAR = resolve(dirname(fileURLToPath(import.meta.url)), "../../..");
const ALAT = join(AKAR, "apps/portal/tool/ramping.mjs");
const DITUNDA = [
  "packages/gpt_markdown/JetBrainsMono",
  "packages/val_latex_flutter/LatinModernRoman",
  "packages/val_latex_flutter/LatinModernSans",
  "packages/val_latex_flutter/LatinModernMono",
  "packages/val_latex_flutter/LatinModernRomanCaps",
];
const TETAP = ["MaterialIcons", "PlusJakartaSans", "packages/cupertino_icons/CupertinoIcons"];
const keluarga = (nama) => ({ family: nama, fonts: [{ asset: `fonts/${nama.split("/").at(-1)}.otf` }] });
const namaBagian = (n, isi) => `main.dart.js_${n}.${createHash("sha256").update(isi).digest("hex").slice(0, 16)}.part.js`;

describe("node tool/ramping.mjs", () => {
  const sementara = mkdtempSync(join(tmpdir(), "ramping-"));
  let nomor = 0;

  /** Berkas yang sedang tayang; alamat lain dijawab index.html seperti aturan `rewrites` di firebase.json. */
  let tayang, status, diminta;
  const server = createServer((permintaan, jawaban) => {
    const nama = permintaan.url.slice(1);
    diminta.push(nama);
    if (status !== 200) return jawaban.writeHead(status).end();
    const isi = tayang[nama];
    jawaban.writeHead(200, { "content-type": isi === undefined ? "text/html; charset=utf-8" : nama.endsWith(".json") ? "application/json" : "text/javascript" });
    jawaban.end(isi ?? "<!DOCTYPE html>");
  });
  let alamat;
  before(async () => {
    await new Promise((siap) => server.listen(0, "127.0.0.1", siap));
    alamat = `http://127.0.0.1:${server.address().port}`;
  });
  beforeEach(() => {
    [tayang, status, diminta] = [{}, 200, []];
  });
  after(() => {
    server.close();
    rmSync(sementara, { recursive: true, force: true });
  });

  /** Folder hasil `flutter build web` tiruan: bagian yang dimuat belakangan menurut nomornya, dan semua keluarga font. */
  function bangun({ font = [...TETAP, ...DITUNDA], js, bagian = { 1: "bagian 1", 2: "bagian 2" } } = {}) {
    const folder = join(sementara, `web-${++nomor}`);
    mkdirSync(join(folder, "assets"), { recursive: true });
    writeFileSync(join(folder, "assets/FontManifest.json"), JSON.stringify(font.map(keluarga)));
    writeFileSync(join(folder, "main.dart.js"), js ?? `x.deferredPartUris=${JSON.stringify(Object.keys(bagian).map((n) => `main.dart.js_${n}.part.js`))};`);
    for (const [n, isi] of Object.entries(bagian)) writeFileSync(join(folder, `main.dart.js_${n}.part.js`), isi);
    return folder;
  }
  /** Tidak memakai spawnSync: servernya berjalan di proses ini. */
  const jalankan = (...argumen) =>
    new Promise((selesai) => {
      const proses = spawn(process.execPath, [ALAT, ...argumen]);
      let stdout = "", stderr = "";
      proses.stdout.on("data", (d) => (stdout += d));
      proses.stderr.on("data", (d) => (stderr += d));
      proses.on("close", (kode) => selesai({ kode, stdout, stderr }));
    });
  const baca = (folder, nama) => readFileSync(join(folder, nama), "utf8");
  const isi = (folder) => Object.fromEntries(readdirSync(folder).filter((n) => n !== "assets").map((n) => [n, baca(folder, n)]));

  test("lima keluarga font keluar dari FontManifest.json, yang lain tetap apa adanya", async () => {
    const folder = bangun();
    const { kode, stderr } = await jalankan(folder, alamat);
    assert.deepEqual([kode, stderr], [0, ""]);
    assert.deepEqual(JSON.parse(baca(folder, "assets/FontManifest.json")), TETAP.map(keluarga));
  });

  test("bagian yang dimuat belakangan dinamai menurut isinya, juga di main.dart.js", async () => {
    const folder = bangun();
    assert.equal((await jalankan(folder, alamat)).kode, 0);
    const [satu, dua] = [namaBagian(1, "bagian 1"), namaBagian(2, "bagian 2")];
    assert.deepEqual(isi(folder), {
      "main.dart.js": `x.deferredPartUris=["${satu}","${dua}"];`,
      [satu]: "bagian 1",
      [dua]: "bagian 2",
      "bagian.json": JSON.stringify([[satu, dua]]),
    });
  });

  test("bagian dari rilis yang sedang tayang ikut dibawa, jadi tab yang masih terbuka tetap menemukannya", async () => {
    const [lama, lebihLama] = [namaBagian(1, "rilis lama"), namaBagian(1, "rilis lebih lama")];
    tayang = { "bagian.json": JSON.stringify([[lama], [lebihLama]]), [lama]: "rilis lama", [lebihLama]: "rilis lebih lama" };
    const folder = bangun({ bagian: { 1: "rilis baru" } });
    const { kode, stderr } = await jalankan(folder, alamat);
    assert.deepEqual([kode, stderr], [0, ""]);
    const baru = namaBagian(1, "rilis baru");
    assert.deepEqual(isi(folder), {
      "main.dart.js": `x.deferredPartUris=["${baru}"];`,
      [baru]: "rilis baru",
      [lama]: "rilis lama",
      [lebihLama]: "rilis lebih lama",
      "bagian.json": JSON.stringify([[baru], [lama], [lebihLama]]),
    });
  });

  test("bagian yang isinya tidak berubah tidak diunduh lagi, dan rilis yang sama tidak dicatat dua kali", async () => {
    const [satu, dua, lama] = [namaBagian(1, "bagian 1"), namaBagian(2, "bagian 2"), namaBagian(2, "bagian 2 lama")];
    tayang = { "bagian.json": JSON.stringify([[satu, dua], [satu, lama]]), [satu]: "bagian 1", [dua]: "bagian 2", [lama]: "bagian 2 lama" };
    const folder = bangun();
    assert.equal((await jalankan(folder, alamat)).kode, 0);
    assert.deepEqual(diminta, ["bagian.json", lama]);
    assert.equal(baca(folder, "bagian.json"), JSON.stringify([[satu, dua], [satu, lama]]));
  });

  test("paling banyak 10 rilis", async () => {
    const lama = Array.from({ length: 10 }, (_, i) => namaBagian(1, `rilis ${i}`));
    tayang = { "bagian.json": JSON.stringify(lama.map((n) => [n])), ...Object.fromEntries(lama.map((n, i) => [n, `rilis ${i}`])) };
    const folder = bangun({ bagian: { 1: "rilis baru" } });
    assert.equal((await jalankan(folder, alamat)).kode, 0);
    assert.deepEqual(JSON.parse(baca(folder, "bagian.json")), [namaBagian(1, "rilis baru"), ...lama.slice(0, 9)].map((n) => [n]));
    assert.ok(!existsSync(join(folder, lama[9])));
  });

  test("bagian lama yang di portal tayang pun sudah rusak dilewati dan disebut", async () => {
    const [hilang, rusak] = [namaBagian(1, "hilang"), namaBagian(2, "rusak")];
    tayang = { "bagian.json": JSON.stringify([[hilang, rusak]]), [rusak]: "isi lain" };
    const folder = bangun({ bagian: { 1: "rilis baru" } });
    const { kode, stderr } = await jalankan(folder, alamat);
    assert.equal(kode, 0);
    for (const nama of [hilang, rusak]) {
      assert.ok(stderr.includes(nama), stderr);
      assert.ok(!existsSync(join(folder, nama)));
    }
    assert.equal(baca(folder, "bagian.json"), JSON.stringify([[namaBagian(1, "rilis baru")]]));
  });

  for (const [nama, buat, pesan] of [
    ...DITUNDA.map((f) => [`tanpa font ${f}`, { font: [...TETAP, ...DITUNDA.filter((x) => x !== f)] }, f]),
    ["berkas bagiannya hilang", { bagian: { 1: "satu" }, js: '"main.dart.js_1.part.js","main.dart.js_2.part.js"' }, "main.dart.js_2.part.js"],
    ["berkas bagian yang tidak disebut main.dart.js", { js: '"main.dart.js_1.part.js"' }, "main.dart.js_2.part.js"],
    ["tanpa bagian yang dimuat belakangan", { js: "x", bagian: {} }, "tidak dipisah"],
  ]) {
    test(`gagal dan tidak mengubah apa pun: ${nama}`, async () => {
      const folder = bangun(buat), semula = isi(folder), font = baca(folder, "assets/FontManifest.json");
      const { kode, stderr } = await jalankan(folder, alamat);
      assert.equal(kode, 1);
      assert.ok(stderr.includes(pesan), stderr);
      assert.deepEqual(isi(folder), semula);
      assert.equal(baca(folder, "assets/FontManifest.json"), font);
      assert.deepEqual(diminta, [], "diperiksa sebelum menghubungi portal yang tayang");
    });
  }

  for (const [nama, atur, pesan] of [
    ["portal yang tayang tidak bisa dihubungi", () => (status = 503), "503"],
    ["daftarnya memuat nama yang bukan bagian portal", () => (tayang = { "bagian.json": '[["../../rahasia.js"]]' }), "../../rahasia.js"],
    ["daftarnya bukan daftar rilis", () => (tayang = { "bagian.json": '{"a":1}' }), "bagian.json"],
  ]) {
    test(`gagal dan tidak mengubah apa pun: ${nama}`, async () => {
      const folder = bangun(), semula = isi(folder), font = baca(folder, "assets/FontManifest.json");
      atur();
      const { kode, stderr } = await jalankan(folder, alamat);
      assert.equal(kode, 1);
      assert.ok(stderr.includes(pesan), stderr);
      assert.deepEqual(isi(folder), semula);
      assert.equal(baca(folder, "assets/FontManifest.json"), font);
    });
  }

  test("gagal tanpa folder atau tanpa alamat portal", async () => {
    for (const argumen of [[], [bangun()], [bangun(), "portal"]]) assert.equal((await jalankan(...argumen)).kode, 1, JSON.stringify(argumen));
  });
});

describe("build-produksi.sh dan index.html", () => {
  const alamatSkrip = join(AKAR, "apps/portal/tool/build-produksi.sh");
  const skrip = readFileSync(alamatSkrip, "utf8");

  test("dirampingkan sesudah build, lalu bagian yang disebut main.dart.js diperiksa", () => {
    const build = skrip.indexOf("flutter build web --release");
    // Pemeriksaannya sebelum bagian dari rilis lama ikut masuk ke foldernya.
    const periksa = skrip.search(/^node tool\/periksa-kompilasi\.mjs build\/web\/main\.dart\.js build\/web\/main\.dart\.js_\*\.part\.js$/m);
    const ramping = skrip.search(/^node tool\/ramping\.mjs build\/web https:\/\/portal\.kertaskosong\.id$/m);
    assert.ok(build > 0 && periksa > build && ramping > periksa, `urutan: ${build}, ${periksa}, ${ramping}`);
  });

  test("build yang gagal di tengah jalan tidak tertinggal di folder yang diunggah", () => {
    const portal = mkdtempSync(join(tmpdir(), "build-"));
    try {
      for (const folder of ["tool", "env", "bin"]) mkdirSync(join(portal, folder));
      copyFileSync(alamatSkrip, join(portal, "tool/build-produksi.sh"));
      writeFileSync(join(portal, "env/produksi.json"), "{}");
      const program = (nama, isi) => {
        writeFileSync(join(portal, "bin", nama), `#!/bin/sh\n${isi}\n`);
        chmodSync(join(portal, "bin", nama), 0o755);
      };
      program("flutter", "mkdir -p build/web && echo x > build/web/main.dart.js && touch dibangun");
      program("git", "echo abc1234");
      const jalankan = () => spawnSync("sh", [join(portal, "tool/build-produksi.sh")], { encoding: "utf8", env: { ...process.env, PATH: `${join(portal, "bin")}:${process.env.PATH}` } });

      program("node", 'case "$1" in *ramping*) exit 1;; esac');
      const gagal = jalankan();
      assert.equal(gagal.status, 1);
      assert.ok(existsSync(join(portal, "dibangun")));
      assert.doesNotMatch(gagal.stdout, /Portal produksi siap/);
      assert.ok(!existsSync(join(portal, "build/web")), "deploy yang melewati predeploy akan mengunggahnya");

      program("node", "exit 0");
      const berhasil = jalankan();
      assert.deepEqual([berhasil.status, berhasil.stderr], [0, ""]);
      assert.match(berhasil.stdout, /Portal produksi siap, VERSI_PORTAL=\d{4}-\d\d-\d\d-\d{4}-abc1234/);
      assert.ok(existsSync(join(portal, "build/web/versi.json")));
    } finally {
      rmSync(portal, { recursive: true, force: true });
    }
  });

  test("logo layar muat adalah berkas yang juga dipakai portal", () => {
    const html = readFileSync(join(AKAR, "apps/portal/web/index.html"), "utf8");
    const logo = [...html.matchAll(/(?:href|src)="([^"]*kertas\.png)"/g)].map(([, alamat]) => alamat);
    // Aset portal `assets/kertas.png` terpasang di folder assets/ milik Flutter.
    assert.deepEqual(logo, ["assets/assets/kertas.png", "assets/assets/kertas.png"]);
    assert.ok(existsSync(join(AKAR, "apps/portal/assets/kertas.png")));
    assert.ok(!existsSync(join(AKAR, "apps/portal/web/kertas.png")), "salinan kedua diunduh terpisah");
  });
});

describe("yang ikut diunduhan pertama portal", () => {
  const LIB = join(AKAR, "apps/portal/lib");

  /** Berkas Dart yang ikut main.dart.js, dengan berkas pengimpornya: semua impor dari main.dart kecuali `deferred as`. */
  function berkasUtama() {
    const asal = new Map([[join(LIB, "main.dart"), null]]);
    for (const berkas of asal.keys()) {
      for (const [, pernyataan] of readFileSync(berkas, "utf8").matchAll(/^(?:import|export)\s([^;]+);/gm)) {
        if (/\sdeferred\s+as\s/.test(pernyataan)) continue;
        for (const [, alamat] of pernyataan.matchAll(/'([^']+)'/g)) {
          const tujuan = alamat.startsWith("package:portal/") ? join(LIB, alamat.slice("package:portal/".length)) : /^(package|dart):/.test(alamat) ? alamat : resolve(dirname(berkas), alamat);
          if (tujuan.startsWith("/") && !asal.has(tujuan)) asal.set(tujuan, berkas);
        }
      }
    }
    return [...asal.keys()];
  }

  test("paket rumus dan Markdown hanya dimuat lewat widget/konten_tampil.dart, yang diunduh belakangan", () => {
    const utama = berkasUtama();
    assert.ok(utama.length > 200, `${utama.length} berkas`);
    assert.ok(utama.includes(join(LIB, "widget/konten.dart")));
    // Pemindai baris milik paket Markdown berdiri sendiri dan kecil; util/teks_markdown.dart memakainya.
    const berat = utama.filter((b) => /^(?:import|export)\s+'package:(?:gpt_markdown(?!\/plusparse\/scanner\.dart')|val_latex)/m.test(readFileSync(b, "utf8")));
    assert.deepEqual(berat.map((b) => b.slice(LIB.length + 1)), []);
    assert.ok(!utama.includes(join(LIB, "widget/konten_tampil.dart")));
  });
});
