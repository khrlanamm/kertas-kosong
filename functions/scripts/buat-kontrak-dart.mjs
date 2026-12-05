// Menghasilkan apps/portal/lib/data/bimbel/kontrak.dart dari functions/lib/bimbel/skema.js (hasil build skema.ts).
//
//   npm run kontrak:dart            membangun lalu MENULIS berkas Dart
//   npm run kontrak:dart -- --cek   hanya membandingkan; keluar non-nol bila berkas berbeda
//
// Berkas Dart adalah HASIL GENERASI: jangan diedit tangan. Ubah skema.ts, lalu jalankan ulang skrip ini.
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const folderSkrip = dirname(fileURLToPath(import.meta.url));
const akarRepo = resolve(folderSkrip, "../..");
const berkasSkema = resolve(folderSkrip, "../lib/bimbel/skema.js");
const berkasDart = resolve(akarRepo, "apps/portal/lib/data/bimbel/kontrak.dart");

const cek = process.argv.includes("--cek");

if (!existsSync(berkasSkema)) {
  console.error(`Tidak ada ${berkasSkema}. Jalankan "npm run build" di folder functions lebih dulu.`);
  process.exit(2);
}
const s = await import(pathToFileURL(berkasSkema).href);

/** snake_case, camelCase, atau "a.b" menjadi PascalCase. */
function pascal(teks) {
  return String(teks)
    .split(/[_\-.\s]+/)
    .filter(Boolean)
    .map((k) => k[0].toUpperCase() + k.slice(1))
    .join("");
}

function dartTeks(t) {
  if (!/['\n\r]/.test(t)) return `r'${t}'`;
  return `'${t.replace(/\\/g, "\\\\").replace(/'/g, "\\'").replace(/\$/g, "\\$").replace(/\n/g, "\\n").replace(/\r/g, "\\r")}'`;
}

function dartDaftarTeks(daftar) {
  return `[${daftar.map(dartTeks).join(", ")}]`;
}

const baris = [];
const tambah = (...b) => baris.push(...b);
const seksi = (judul) => tambah("", `  // ${"-".repeat(90)}`, `  // ${judul}`, `  // ${"-".repeat(90)}`);
const konstanta = (tipe, nama, nilai) => tambah(`  static const ${tipe} ${nama} = ${nilai};`);

const namaDipakai = new Set();
function unik(nama) {
  if (namaDipakai.has(nama)) throw new Error(`Nama Dart ganda: ${nama}`);
  namaDipakai.add(nama);
  return nama;
}
const teksK = (nama, nilai) => konstanta("String", unik(nama), dartTeks(nilai));
const angkaK = (nama, nilai) => konstanta(Number.isInteger(nilai) ? "int" : "double", unik(nama), String(nilai));
const daftarK = (nama, daftar) => konstanta("List<String>", unik(nama), dartDaftarTeks(daftar));

// --- isi class ---
seksi("Versi");
teksK("versi", s.VERSI_KONTRAK);
teksK("versiKebijakan", s.VERSI_KEBIJAKAN);

seksi("Nama koleksi");
for (const [k, v] of Object.entries(s.KOLEKSI)) teksK(`koleksi${pascal(k)}`, v);
teksK("dokumenKunci", s.DOKUMEN_KUNCI);
daftarK("daftarKoleksiAnakProgram", s.KOLEKSI_ANAK_PROGRAM);
daftarK("daftarKoleksiAnakPertemuan", s.KOLEKSI_ANAK_PERTEMUAN);
daftarK("daftarKoleksiLama", s.KOLEKSI_LAMA);

seksi("Nama callable dan aksi");
for (const [k, v] of Object.entries(s.CALLABLE)) teksK(`callable${pascal(k)}`, v);
for (const [callable, daftar] of Object.entries(s.AKSI)) {
  for (const a of daftar) teksK(`aksi${pascal(callable)}${pascal(a)}`, a);
  daftarK(`daftarAksi${pascal(callable)}`, daftar);
}

seksi("Enum (nilai teks yang disimpan)");
for (const [grup, daftar] of Object.entries(s.ENUM)) {
  for (const v of daftar) teksK(`${grup}${pascal(v)}`, v);
  daftarK(`daftar${pascal(grup)}`, daftar);
}

seksi("Batas dan angka");
for (const [k, v] of Object.entries(s.BATAS)) angkaK(`batas${pascal(k)}`, v);
for (const [k, v] of Object.entries(s.POIN_BAWAAN)) angkaK(`poinBawaan${pascal(k)}`, v);
for (const [k, [a, b]] of Object.entries(s.POIN_RENTANG)) {
  angkaK(`poinRentang${pascal(k)}Min`, a);
  angkaK(`poinRentang${pascal(k)}Maks`, b);
}
angkaK("retensiRekamanBulan", s.RETENSI.rekamanBulan);
angkaK("retensiDataPesertaBulan", s.RETENSI.dataPesertaBulan);

seksi("Tipe berkas jawaban formulir kabar (dideteksi server dari tanda tangan byte)");
daftarK("daftarTipeBerkasJawaban", s.TIPE_BERKAS_JAWABAN);

seksi("Pola (regex sebagai teks; kunci berakhiran AbaikanKapital dipakai dengan caseSensitive: false)");
for (const [k, v] of Object.entries(s.POLA)) teksK(`pola${pascal(k)}`, v);

seksi("Host tautan");
daftarK("hostMeetTepat", s.HOST_MEET.tepat);
daftarK("hostMeetAkhiran", s.HOST_MEET.akhiran);
daftarK("hostRekamanTepat", s.HOST_REKAMAN.tepat);
teksK("hostRekamanZoom", s.HOST_REKAMAN.zoomHost);
teksK("hostRekamanZoomAwalanJalur", s.HOST_REKAMAN.zoomAwalanJalur);
for (const [platform, daftar] of Object.entries(s.HOST_SOSMED)) daftarK(`host${pascal(platform)}`, daftar);

seksi("Akun media sosial komunitas (bawaan program baru)");
for (const [platform, url] of Object.entries(s.AKUN_SOSMED_BAWAAN)) teksK(`akunSosmedBawaan${pascal(platform)}`, url);

seksi("Sertifikat: awalan URL verifikasi publik (URL = awalan + kode XXXX-XXXX-XXXX) dan alfabet kode");
teksK("urlVerifikasiSertifikat", s.URL_VERIFIKASI_SERTIFIKAT);
teksK("alfabetKodeSertifikat", s.ALFABET_KODE_SERTIFIKAT);

seksi("Perubahan program yang boleh dikirim ke kelolaProgram.simpan");
daftarK("daftarKunciPerubahanProgram", s.KUNCI_PERUBAHAN_PROGRAM);

seksi("Mapel bawaan");
unik("mapelBawaan");
tambah("  static const List<MapelBawaan> mapelBawaan = [");
for (const m of s.MAPEL_BAWAAN) {
  tambah(`    (id: ${dartTeks(m.id)}, nama: ${dartTeks(m.nama)}, singkatan: ${dartTeks(m.singkatan)}),`);
}
tambah("  ];");

seksi("Registri query klien (satu-satunya tempat .where( dan .orderBy( Firestore boleh muncul)");
const kueri = (k) =>
  `(id: ${dartTeks(k.id)}, jalur: ${dartTeks(k.jalur)}, filter: ${dartDaftarTeks(k.filter)}, urutan: ${dartDaftarTeks(k.urutan)}, ` +
  `limit: ${k.limit}, indeks: ${dartTeks(k.indeks)})`;
for (const k of s.KUERI_KLIEN) {
  konstanta("KueriKlien", unik(`kueri${pascal(k.id)}`), kueri(k));
}
unik("daftarKueriKlien");
tambah("  static const List<KueriKlien> daftarKueriKlien = [");
for (const k of s.KUERI_KLIEN) tambah(`    kueri${pascal(k.id)},`);
tambah("  ];");

const keluaran =
  [
    "// BERKAS HASIL GENERASI. JANGAN DIEDIT TANGAN.",
    "// Sumber: functions/src/bimbel/skema.ts (kontrak program bimbel versi " + s.VERSI_KONTRAK + ", docs/program-bimbel.md).",
    "// Perbarui dengan: cd functions && npm run kontrak:dart",
    "// Tes paritas functions/test/unit/kontrak.test.mjs memastikan berkas ini sama dengan hasil generator.",
    "",
    "/// Satu query klien yang diizinkan. `filter` berbentuk `kolom op`, `urutan` berbentuk `kolom asc|desc`,",
    "/// `indeks` berisi komposit yang dibutuhkan (`kolom:ASC|DESC` dipisah koma) atau kosong.",
    "typedef KueriKlien = ({String id, String jalur, List<String> filter, List<String> urutan, int limit, String indeks});",
    "",
    "typedef MapelBawaan = ({String id, String nama, String singkatan});",
    "",
    "abstract final class Kontrak {",
    ...baris.slice(1),
    "}",
    "",
  ].join("\n");

if (cek) {
  const ada = existsSync(berkasDart) ? readFileSync(berkasDart, "utf8") : null;
  if (ada === keluaran) {
    console.log("kontrak.dart sama dengan hasil generator.");
    process.exit(0);
  }
  console.error(
    ada === null
      ? "kontrak.dart belum ada. Jalankan: cd functions && npm run kontrak:dart"
      : "kontrak.dart berbeda dari hasil generator. Jalankan: cd functions && npm run kontrak:dart",
  );
  process.exit(1);
}

mkdirSync(dirname(berkasDart), { recursive: true });
writeFileSync(berkasDart, keluaran);
console.log(`Menulis ${berkasDart} (${keluaran.split("\n").length} baris).`);
