// Tes konsistensi kebijakan privasi: apa yang dikatakan apps/web/src/pages/privasi.astro harus sejalan dengan kontrak
// (docs/program-bimbel.md bagian 12; functions/src/bimbel/skema.ts: INVENTARIS_DATA, RETENSI, VERSI_KEBIJAKAN).
// Tanpa emulator.
//
// Skema dimuat dari hasil build (`npm test` menjalankan `npm run build` lebih dulu). Halaman dibaca sebagai teks dan
// diubah menjadi teks yang tampil (tanpa frontmatter dan tag). Pencocokan memakai kata utuh tanpa beda huruf besar-kecil,
// jadi kata kunci pendek seperti "coba" tidak cocok secara kebetulan dengan "mencoba".
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { describe, test } from "node:test";
import { fileURLToPath } from "node:url";

const S = await import("../../lib/bimbel/skema.js");

const here = dirname(fileURLToPath(import.meta.url));
const akar = resolve(here, "../../..");
const sumber = readFileSync(join(akar, "apps/web/src/pages/privasi.astro"), "utf8");

const NAMA_BULAN = [
  "Januari",
  "Februari",
  "Maret",
  "April",
  "Mei",
  "Juni",
  "Juli",
  "Agustus",
  "September",
  "Oktober",
  "November",
  "Desember",
];

/** Teks yang tampil di halaman: tanpa frontmatter, komentar, style, script, dan tag; entitas dasar didekode. */
const teks = sumber
  .replace(/^---\r?\n[\s\S]*?\r?\n---\r?\n/, "")
  .replace(/<!--[\s\S]*?-->/g, " ")
  .replace(/<(style|script)\b[\s\S]*?<\/\1>/gi, " ")
  .replace(/<[^>]+>/g, " ")
  .replace(/&nbsp;/g, " ")
  .replace(/&quot;/g, '"')
  .replace(/&#39;|&apos;/g, "'")
  .replace(/&lt;/g, "<")
  .replace(/&gt;/g, ">")
  .replace(/&amp;/g, "&")
  .replace(/\s+/g, " ")
  .trim();

const keRegExp = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
const HURUF_ANGKA = "[\\p{L}\\p{N}_]";

/** Kata atau frasa utuh, tanpa beda huruf besar-kecil. */
function adaKata(kata) {
  return new RegExp(`(?<!${HURUF_ANGKA})${keRegExp(kata)}(?!${HURUF_ANGKA})`, "iu").test(teks);
}

function posisi(kata) {
  return [...teks.matchAll(new RegExp(keRegExp(kata), "giu"))].map((m) => m.index);
}

/** Ada satu kemunculan `a` dan satu kemunculan `b` yang berjarak paling jauh `jarak` karakter. */
function berdekatan(a, b, jarak) {
  const pb = posisi(b);
  return posisi(a).some((ia) => pb.some((ib) => Math.abs(ia - ib) <= jarak));
}

/**
 * Ada kemunculan `b` yang muncul SETELAH sebuah kemunculan `a`, paling jauh `jarak` karakter dari awal `a`.
 * Lebih ketat daripada `berdekatan`: butir daftar atau baris tabel yang bersebelahan tidak bisa "meminjamkan" kata.
 */
function setelah(a, b, jarak) {
  const pb = posisi(b);
  return posisi(a).some((ia) => pb.some((ib) => ib >= ia && ib - ia <= jarak));
}

/** Kalimat-kalimat yang diawali `awal` dan berakhir di "ikut terhapus", paling panjang 400 karakter. */
function kalimatHapus(awal) {
  return [...teks.matchAll(new RegExp(`${awal}[\\s\\S]{0,400}?ikut terhapus`, "giu"))].map((m) => m[0]);
}

/** Setiap kata di `data` tertulis di salah satu kalimat. */
function kalimatMemuat(kalimat, data) {
  return kalimat.some((k) => data.every((d) => k.toLowerCase().includes(d)));
}

describe("privasi.astro: pembacaan halaman", () => {
  test("halaman terbaca dan tidak kosong", () => {
    assert.ok(teks.length > 2000, `teks halaman hanya ${teks.length} karakter; apakah berkasnya terpotong?`);
    assert.ok(!teks.includes("---\nimport"), "frontmatter belum terbuang dari teks");
  });
});

describe("privasi.astro: inventaris data (docs/program-bimbel.md bagian 12)", () => {
  test("INVENTARIS_DATA terbaca dan setiap baris punya kata kunci", () => {
    assert.ok(S.INVENTARIS_DATA.length > 0);
    for (const baris of S.INVENTARIS_DATA) {
      assert.ok(baris.kataKunci.length > 0, `baris "${baris.data}" tanpa kata kunci`);
      assert.ok(baris.istilahTeks.length > 0, `baris "${baris.data}" tanpa istilah teks`);
    }
  });

  for (const baris of S.INVENTARIS_DATA) {
    test(`"${baris.data}" punya kalimat di halaman`, () => {
      // Semua frasa baris harus tampil (kataKunci hanya untuk memetakan registri, bukan untuk halaman).
      const hilang = baris.istilahTeks.filter((x) => !adaKata(x));
      assert.deepEqual(hilang, [], `halaman tidak menyebut frasa ini untuk data "${baris.data}"`);
    });
  }

  test("setiap pemroses di inventaris disebut di halaman", () => {
    const pemroses = new Set(
      S.INVENTARIS_DATA.flatMap((b) =>
        b.pemroses
          .replace(/\([^)]*\)/g, "")
          .split(/[/,]/)
          .map((s) => s.trim())
          .filter(Boolean),
      ),
    );
    assert.ok(pemroses.size > 0);
    for (const nama of pemroses) {
      // "Firebase Storage" boleh ditulis "Storage" di halaman.
      const kataTerakhir = nama.split(/\s+/).at(-1);
      assert.ok(adaKata(nama) || adaKata(kataTerakhir), `pemroses "${nama}" tidak disebut di halaman`);
    }
  });

  test("layanan yang dipakai disebut dan lokasi data ditulis", () => {
    for (const nama of [
      "Firebase",
      "Firestore",
      "Storage",
      "Authentication",
      "Cloud Functions",
      "Google Drive",
      "YouTube",
      "Google Meet",
      "Jakarta",
    ]) {
      assert.ok(adaKata(nama), `halaman tidak menyebut ${nama}`);
    }
  });
});

describe("privasi.astro: masa simpan (RETENSI)", () => {
  const labelData =
    S.RETENSI.dataPesertaBulan % 12 === 0 ? `${S.RETENSI.dataPesertaBulan / 12} tahun` : `${S.RETENSI.dataPesertaBulan} bulan`;
  const labelRekaman = `${S.RETENSI.rekamanBulan} bulan`;

  test(`angka retensi data pendaftar (${labelData}) dan rekaman (${labelRekaman}) muncul`, () => {
    assert.ok(adaKata(labelData), `halaman tidak menyebut "${labelData}"`);
    assert.ok(adaKata(labelRekaman), `halaman tidak menyebut "${labelRekaman}"`);
  });

  test("angka melekat pada datanya: rekaman dengan masa rekaman, foto dan nama tampil dengan masa data", () => {
    assert.ok(setelah("rekaman", labelRekaman, 250), `"${labelRekaman}" harus tertulis tepat setelah kata rekaman`);
    assert.ok(setelah("foto", labelData, 250), `"${labelData}" harus tertulis tepat setelah foto formal`);
    assert.ok(setelah("nama tampil", labelData, 350), `"${labelData}" harus tertulis tepat setelah nama tampil`);
  });

  test("tidak ada angka masa simpan lain yang bertentangan dengan RETENSI", () => {
    const bulan = [...teks.matchAll(/(\d+)\s+(tahun|bulan)\s+setelah\s+program\s+berakhir/gi)].map(
      ([, n, satuan]) => Number(n) * (satuan.toLowerCase() === "tahun" ? 12 : 1),
    );
    assert.ok(bulan.length > 0, 'halaman tidak memuat kalimat "N tahun/bulan setelah program berakhir"');
    const sah = [S.RETENSI.rekamanBulan, S.RETENSI.dataPesertaBulan];
    for (const b of bulan) assert.ok(sah.includes(b), `masa simpan ${b} bulan tidak sama dengan RETENSI ${JSON.stringify(S.RETENSI)}`);
    for (const b of sah) assert.ok(bulan.includes(b), `masa simpan ${b} bulan tidak tertulis "setelah program berakhir"`);
  });
});

describe("privasi.astro: alat kelas dan versi kebijakan", () => {
  test("Zoom tidak muncul sebagai alat kelas; kelas memakai Google Meet", () => {
    assert.doesNotMatch(teks, /\bzoom\b/i, "kebijakan privasi masih menyebut Zoom; kelas berjalan di Google Meet");
    assert.ok(adaKata("Google Meet"), "halaman tidak menyebut Google Meet");
  });

  test(`versi kebijakan ${S.VERSI_KEBIJAKAN} tercantum`, () => {
    assert.match(S.VERSI_KEBIJAKAN, /^\d{4}-\d{2}$/);
    assert.ok(teks.includes(S.VERSI_KEBIJAKAN), `halaman tidak mencantumkan versi persetujuan ${S.VERSI_KEBIJAKAN}`);
  });

  test("tanggal pembaruan sesuai versi kebijakan", () => {
    const [tahun, bulan] = S.VERSI_KEBIJAKAN.split("-");
    const label = `${NAMA_BULAN[Number(bulan) - 1]} ${tahun}`;
    assert.ok(adaKata(`Terakhir diperbarui ${label}`), `halaman harus berbunyi "Terakhir diperbarui ${label}"`);
  });
});

describe("privasi.astro: klaim yang wajib ada", () => {
  test("rekaman (wajah dan suara) bisa dilihat semua akun yang masuk, termasuk yang bukan peserta", () => {
    assert.ok(berdekatan("rekaman", "semua akun", 200), 'kata "rekaman" harus berdekatan dengan "semua akun"');
    assert.ok(adaKata("bukan peserta"), 'halaman harus menyebut akun yang "bukan peserta"');
    assert.ok(adaKata("wajah dan suara"), 'halaman harus menyebut "wajah dan suara"');
  });

  test("daftar hadir dan papan peringkat memakai nama depan dan inisial, tim pengajar memakai nama lengkap", () => {
    for (const frasa of ["daftar hadir", "waktu hadir", "papan peringkat", "nama tampil"]) {
      assert.ok(adaKata(frasa), `halaman harus menyebut "${frasa}"`);
    }
    assert.ok(berdekatan("daftar hadir", "papan peringkat", 200), '"daftar hadir" dan "papan peringkat" harus disebut bersama');
    assert.ok(adaKata("nama depan dan inisial"));
    assert.ok(berdekatan("tim pengajar", "nama lengkap", 150), '"tim pengajar" harus berdekatan dengan "nama lengkap"');
  });

  test("peserta di bawah 18 tahun: data dan persetujuan orang tua atau wali", () => {
    assert.ok(berdekatan("18 tahun", "orang tua atau wali", 300));
    assert.ok(adaKata("tanggal lahir"));
  });

  test("hapus akun dan keluar dari program menghapus data program", () => {
    // "Menghapus akun ... ikut terhapus." dan "Keluar dari program ... ikut terhapus." harus menyebut semua data yang hilang.
    // "tanpa menghapus akun" (kalimat keluar dari program) sengaja tidak dihitung sebagai awal kalimat hapus akun.
    const hapusAkun = kalimatHapus("(?<!tanpa )menghapus akun");
    const keluarProgram = kalimatHapus("keluar dari program");
    assert.ok(hapusAkun.length > 0, 'halaman harus punya kalimat "Menghapus akun ... ikut terhapus"');
    assert.ok(keluarProgram.length > 0, 'halaman harus punya kalimat "Keluar dari program ... ikut terhapus"');
    const data = ["pendaftaran", "absen", "poin", "abstrak", "koreksi", "foto"];
    assert.ok(kalimatMemuat(hapusAkun, data), `kalimat hapus akun harus menyebut semua ini: ${data.join(", ")}`);
    assert.ok(kalimatMemuat(keluarProgram, [...data, "keanggotaan"]), `kalimat keluar dari program harus menyebut semua ini: ${[...data, "keanggotaan"].join(", ")}`);
  });

  test("cara meminta rekaman diturunkan lewat panitia", () => {
    assert.ok(berdekatan("rekaman", "diturunkan", 100), '"rekaman" harus berdekatan dengan "diturunkan"');
    assert.ok(adaKata("panitia"));
  });

  test("jejak pelaku tindakan (uid pengurus) tetap ada dan tidak bisa ditautkan setelah akun dihapus", () => {
    assert.ok(adaKata("jejak"), 'halaman harus menjelaskan "jejak" tindakan pengurus');
    // Bukan kata utuh: halaman boleh menulis "kode akunnya".
    assert.ok(teks.toLowerCase().includes("kode akun"), 'halaman harus menyebut "kode akun" pengurus');
    assert.ok(berdekatan("tidak bisa lagi ditautkan", "dihapus", 400), "halaman harus bilang jejak tidak bisa ditautkan lagi setelah akun dihapus");
  });

  test("pernyataan lama yang tidak benar lagi sudah hilang", () => {
    assert.doesNotMatch(teks, /hanya bisa dilihat oleh kamu dan pengurus/i, "data kini juga terlihat akun lain (rekaman, papan peringkat)");
    assert.doesNotMatch(teks, /2 November 2026/, "tanggal pembaruan lama masih ada");
  });
});
