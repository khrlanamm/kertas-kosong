#!/usr/bin/env node
// Memeriksa hasil kompilasi web (main.dart.js) dari satu cacat dart2js yang tidak terlihat di `flutter test`, karena tes
// berjalan di Dart VM. Dipanggil tool/build-produksi.sh; build gagal bila polanya ditemukan.
//
// Cacatnya (Dart 3.13.3, juga pada -O4 yang dipakai build rilis): variabel lokal yang ditangkap closure disimpan di kotak
// (`g.a`). Bila variabel itu diisi di `catch` sesudah `await` lalu dibaca sesudah blok try, dart2js membaca register sisa
// catch (`j=g.a=k` ... `if(j!=null`), bukan isi kotaknya. Di jalur sukses register itu masih berisi nilai lain, jadi
// `galat != null` selalu benar. Akibat nyatanya: pindai QR absen seminar selalu ditolak "Kode di layar sudah berganti".
//
//   Object? galat;                                       // salah kompilasi bila galat dipakai di dalam closure
//   try { x = await muat(); } catch (e) { galat = e; }
//   if (galat != null) setState(() => _galat = '$galat');
//
// Jalan keluarnya: jangan mengisi variabel yang ditangkap closure dari dalam catch. Kembalikan hasilnya dari fungsi pembantu,
// atau tangani galat di dalam catch lalu `return`.
//
// Pakai: node tool/periksa-kompilasi.mjs [build/web/main.dart.js]
import fs from "node:fs";
import { pathToFileURL } from "node:url";

const NAMA = "[A-Za-z_$][\\w$]*";
const lolos = (s) => s.replace(/[$]/g, "\\$");

/** Posisi sesudah kurung kurawal penutup blok yang isinya mulai di `i`; string dilewati. */
function akhirBlok(js, i) {
  let dalam = 1;
  while (i < js.length && dalam > 0) {
    const c = js[i++];
    if (c === '"' || c === "'" || c === "`") {
      while (i < js.length && js[i] !== c) i += js[i] === "\\" ? 2 : 1;
      i++;
    } else if (c === "/" && js[i] === "/") {
      while (i < js.length && js[i] !== "\n") i++;
    } else if (c === "{") dalam++;
    else if (c === "}") dalam--;
  }
  return i;
}

/**
 * Fungsi async yang kena: `[{ letak, register, kotak, cuplikan }]`. Mesin keadaan async dikenali dari kepalanya,
 * `function(a, b){ if (a === 1) ...`, supaya tidak bergantung pada nama hasil perpendekan.
 */
export function cariSalahKompilasi(js) {
  const temuan = [];
  let jumlahAsync = 0;
  const kepala = new RegExp(`function\\((${NAMA}),\\s*(${NAMA})\\)\\s*\\{\\s*if\\s*\\(\\1\\s*===\\s*1\\)`, "g");
  for (let m; (m = kepala.exec(js)); ) {
    const badan = js.slice(m.index, akhirBlok(js, js.indexOf("{", m.index) + 1));
    const pecahan = badan.split(/\bcase (\d+):/);
    if (pecahan.length < 3) continue;
    jumlahAsync++;
    const tujuan = new RegExp(`switch\\s*\\(\\s*(${NAMA})\\s*\\)`).exec(badan)?.[1];
    if (!tujuan) continue;
    const kasus = new Map();
    for (let k = 1; k < pecahan.length; k += 2) kasus.set(pecahan[k], pecahan[k + 1]);
    for (const isi of kasus.values()) {
      if (!/\.pop\(\)/.test(isi)) continue; // hanya blok catch
      const penugasan = new RegExp(`(?<![\\w$.])(${NAMA})\\s*=\\s*(${NAMA})\\.(${NAMA})\\s*=(?!=)`, "g");
      for (const a of isi.matchAll(penugasan)) {
        const [, register, kotak, kolom] = a;
        const lanjut = new RegExp(`(?<![\\w$.])${lolos(tujuan)}\\s*=\\s*(\\d+)`).exec(isi.slice(a.index))?.[1];
        const blok = lanjut === undefined ? undefined : kasus.get(lanjut);
        const baca = blok && new RegExp(`(?<![\\w$.])${lolos(register)}(?![\\w$])`).exec(blok);
        if (!baca) continue;
        // Ditulis lagi sebelum dibaca: aman.
        if (/^\s*=(?!=)/.test(blok.slice(baca.index + register.length))) continue;
        temuan.push({
          letak: m.index,
          register,
          kotak: `${kotak}.${kolom}`,
          cuplikan: blok.slice(Math.max(0, baca.index - 80), baca.index + 80).replace(/\s+/g, " ").trim(),
        });
      }
    }
  }
  return { jumlahAsync, temuan };
}

function utama() {
  const berkas = process.argv[2] ?? "build/web/main.dart.js";
  const { jumlahAsync, temuan } = cariSalahKompilasi(fs.readFileSync(berkas, "utf8"));
  if (jumlahAsync === 0) {
    console.error(`${berkas}: tidak ada fungsi async yang dikenali. Bentuk keluaran dart2js berubah; perbarui tool/periksa-kompilasi.mjs.`);
    process.exit(1);
  }
  for (const t of temuan) console.error(`${berkas}: ${t.kotak} salah dibaca lewat ${t.register} sesudah catch: ${t.cuplikan}`);
  if (temuan.length > 0) {
    console.error("Cacat dart2js: lihat penjelasan di tool/periksa-kompilasi.mjs, lalu ubah kode Dart-nya.");
    process.exit(1);
  }
  console.log(`Hasil kompilasi aman (${jumlahAsync} fungsi async diperiksa).`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(fs.realpathSync(process.argv[1])).href) utama();
