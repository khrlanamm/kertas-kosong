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
    // Sejak A-145 versi berbentuk tanggal terbit YYYY-MM-DD.
    assert.match(S.VERSI_KEBIJAKAN, /^\d{4}-\d{2}-\d{2}$/);
    assert.ok(teks.includes(`Versi persetujuan: ${S.VERSI_KEBIJAKAN}.`), `halaman tidak mencantumkan "Versi persetujuan: ${S.VERSI_KEBIJAKAN}."`);
  });

  test("versi kebijakan selalu naik dan versi lama tetap sah sebagai data", () => {
    const riwayat = S.RIWAYAT_VERSI_KEBIJAKAN;
    assert.equal(riwayat.at(-1), S.VERSI_KEBIJAKAN, "versi terakhir di riwayat adalah VERSI_KEBIJAKAN");
    for (let i = 1; i < riwayat.length; i++) assert.ok(riwayat[i] > riwayat[i - 1], `${riwayat[i]} harus lebih besar dari ${riwayat[i - 1]}`);
    const pola = new RegExp(S.POLA.versiKebijakan);
    for (const v of riwayat) assert.match(v, pola, `versi tersimpan ${v} tetap lolos pola`);
    for (const v of ["2026-1", "26-12", "2026-12-5", "2026-12-05x", "2026/12/05"]) assert.doesNotMatch(v, pola, v);
  });

  test("tanggal pembaruan adalah tanggal yang sah dan tidak lebih tua dari versi kebijakan", () => {
    // Tanggal berubah setiap kali isi berubah; versi hanya naik bila perubahannya memerlukan persetujuan baru.
    const m = teks.match(/Terakhir diperbarui (\d{1,2}) (\p{L}+) (\d{4})/u);
    assert.ok(m, 'halaman harus berbunyi "Terakhir diperbarui <tanggal> <bulan> <tahun>"');
    const bulan = NAMA_BULAN.indexOf(m[2]) + 1;
    assert.ok(bulan > 0, `nama bulan "${m[2]}" tidak dikenal`);
    const iso = `${m[3]}-${String(bulan).padStart(2, "0")}-${m[1].padStart(2, "0")}`;
    assert.ok(iso >= S.VERSI_KEBIJAKAN, `tanggal pembaruan ${iso} lebih tua dari versi ${S.VERSI_KEBIJAKAN}`);
  });

  test("setiap tautan daftar isi menuju judul yang ada, dan setiap judul ada di daftar isi", () => {
    const daftarIsi = [...sumber.matchAll(/\{ id: "([a-z0-9-]+)", judul:/g)].map((m) => m[1]);
    const judul = [...sumber.matchAll(/<h2 id="([a-z0-9-]+)">/g)].map((m) => m[1]);
    assert.ok(judul.length > 10, "judul bagian tidak terbaca");
    assert.deepEqual(daftarIsi, judul);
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

  test("data pendaftaran di profil tetap sampai akun dihapus, juga setelah keluar dari program (A-148)", () => {
    const baris = S.INVENTARIS_DATA.find((b) => b.kataKunci.includes("pengguna"));
    assert.match(baris.retensi, /^sampai akun dihapus/);
    assert.ok(setelah("data pendaftaran di profil (nomor HP", "Sampai akunmu dihapus.", 200), "baris masa simpan data pendaftaran di profil");
    assert.ok(!adaKata("data pendaftaranmu dihapus"), "masa simpan profil tidak lagi bergantung pada data pendaftaran");
    assert.ok(!adaKata("salinan di profil") && !adaKata("salinan data pendaftaran"), "data di profil diisi di Profil, bukan salinan dari pendaftaran");
    assert.ok(setelah("Keluar dari program kapan saja", "data pendaftaran di profil tetap tersimpan sampai akun dihapus", 450));
    assert.ok(kalimatMemuat(kalimatHapus("(?<!tanpa )menghapus akun"), ["data pendaftaran di profil"]), "hapus akun menghapus data di profil");
    assert.ok(berdekatan("data pendaftaran di profil", "halaman Profil", 300), "halaman menyebut tempat mengubahnya");
  });

  test("rincian poin yang terbaca akun lain disebut, dan alasannya tetap hanya untuk pemilik dan panitia (A-230)", () => {
    // Rules membuka seluruh dokumen skor untuk semua akun portal sah, termasuk jumlah tiap sumber poin.
    assert.equal(S.MATRIKS_AKSES["program/{pid}/skor/{uid}"].sahBukanAnggota.baca, "semua");
    assert.equal(S.MATRIKS_AKSES["program/{pid}/koreksi/{id}"].tentor.baca, "sendiri");
    const kalimat = teks.match(/Rincian jumlah poinmu \(([^)]*)\)[^.]*\./);
    assert.ok(kalimat, 'halaman harus punya kalimat "Rincian jumlah poinmu (...)"');
    for (const sumberPoin of ["hadir", "bonus", "abstrak", "hadiah", "koreksi"]) assert.ok(kalimat[1].includes(sumberPoin), sumberPoin);
    assert.match(kalimat[0], /akun lain/);
    assert.match(kalimat[0], /alasannya tidak/);
    assert.ok(teks.indexOf(kalimat[0]) > teks.indexOf("Semua akun yang sudah masuk ke portal"), "kalimatnya di bawah judul semua akun");
    assert.ok(adaKata("alasan setiap koreksi poin"));
    assert.ok(adaKata("judul dan catatan hadiah poin"));
    for (const kunci of ["koreksi", "hadiah"]) {
      const baris = S.INVENTARIS_DATA.find((b) => b.kataKunci.includes(kunci));
      assert.match(baris.siapaMelihat, /jumlahnya ikut di skor/, kunci);
    }
  });

  test("data tryout tetap sampai akun dihapus dan tidak ikut terhapus saat keluar dari program (A-230)", () => {
    const baris = S.INVENTARIS_DATA.find((b) => b.kataKunci.includes("sesi"));
    assert.ok(baris, "inventaris tidak punya baris tryout");
    assert.match(baris.retensi, /^sampai akun dihapus/);
    assert.equal(baris.dihapusSaatAkunDihapus, "ya");
    assert.ok(setelah("Jawaban, hasil, skor, dan catatan pengawasan tryout", "Sampai akun dihapus.", 80), "baris masa simpan tryout");
    assert.ok(setelah("Keluar dari program kapan saja", "Data tryoutmu tetap tersimpan", 500), "keluar dari program tidak menghapus data tryout");
    assert.ok(kalimatMemuat(kalimatHapus("(?<!tanpa )menghapus akun"), ["data tryout (jawaban, hasil, dan catatan pengawasan)"]));
  });

  test("peringkat teratas tryout yang diumumkan di kabar dibaca semua anggota diterima, jadi skor bukan hanya untuk pemilik dan panitia (A-230)", () => {
    // Tombolnya ada selama portal bisa menyisipkan nama dan skor ke isi kabar.
    assert.match(sumberDart("halaman/bimbel/admin/kabar/editor_kabar.dart"), /'Sisipkan peringkat tryout'/);
    const sendiri = teks.indexOf("Hanya kamu dan panitia (admin portal)");
    const terbatas = teks.indexOf("Terbatas pada pihak yang terkait");
    const semua = teks.indexOf("Semua akun yang sudah masuk ke portal");
    assert.match(teks.slice(sendiri, terbatas), /pengawasan tryoutmu, kecuali bila kamu masuk peringkat teratas/);
    assert.match(teks.slice(terbatas, semua), /Peringkat teratas tryout: [^.]*nama singkat dan skor[^.]*\. Kabar itu bisa dibaca semua anggota program/);
    assert.ok(setelah("Peringkat teratas tryout di kabar program", "Sampai panitia menghapus kabarnya.", 90), "baris masa simpan");
  });

  test("setiap data yang tidak ikut terhapus bersama akun disebut di daftar yang tetap ada (A-230)", () => {
    const awal = teks.indexOf("Yang tetap ada setelah akunmu dihapus:");
    const daftar = teks.slice(awal, teks.indexOf("Jejak tindakan pengurus Admin,", awal)).toLowerCase();
    assert.ok(awal > 0 && daftar.length > 300 && daftar.length < 2000, "daftarnya tidak terbaca");
    const tetap = S.INVENTARIS_DATA.filter((b) => b.dihapusSaatAkunDihapus === "tidak");
    assert.ok(tetap.length >= 4);
    for (const b of tetap) assert.ok(b.kataKunci.some((k) => daftar.includes(k.toLowerCase())), `daftar tidak menyebut "${b.data}"`);
  });

  test("lokasi data: Jakarta untuk data program, dan data masuk akun bisa diproses di luar Indonesia (A-230)", () => {
    assert.ok(berdekatan("pusat data Jakarta", "di luar Indonesia", 250));
    const kalimat = teks.match(/[^.]*di luar Indonesia[^.]*\./)?.[0] ?? "";
    for (const frasa of ["nama", "email", "catatan teknis server"]) assert.ok(kalimat.includes(frasa), `${frasa}: ${kalimat}`);
    assert.doesNotMatch(teks, /Data, berkas, dan fungsi server berada di pusat data Jakarta/, "kalimat lama memasukkan akun ke Jakarta");
  });

  test("tautan Google Meet, nama tim pengajar, dan materi punya masa simpannya sendiri (A-219, A-230)", () => {
    assert.ok(setelah("Tautan Google Meet Selama program", "dihapus otomatis", 60));
    assert.ok(setelah("Nama tim pengajar Selama program", "2 tahun setelah program berakhir", 200));
    assert.ok(setelah("Materi dan catatan tentor Selama arsip program", "tanpa nama penulis", 160));
    assert.ok(adaKata("saat pendaftaran atau absennya ditutup, mana yang lebih akhir"), "arti program berakhir untuk seminar");
  });

  test("staf yang tidak mengizinkan nama lengkap tetap tampil dengan nama depan dan inisial", () => {
    const awal = teks.indexOf("Tim pengajar:");
    assert.match(teks.slice(awal, awal + 250), /bila tidak, hanya nama depan dan inisial/);
    assert.match(teksPersetujuan("stafTampilTim"), /hanya nama depan dan inisialmu/);
  });

  test("setiap baris inventaris ada di tabel bagian 12 kontrak dan sebaliknya, dengan pemirsa dan jenis retensi yang sama", () => {
    const kontrak = readFileSync(join(akar, "docs/program-bimbel.md"), "utf8");
    const isi = kontrak.slice(kontrak.indexOf("\n## 12. "), kontrak.indexOf("\n## 13. "));
    const tabel = isi
      .split("\n")
      .filter((b) => b.startsWith("| ") && !b.startsWith("| Data |"))
      .map((b) => b.split("|").slice(1, -1).map((s) => s.trim()));
    // Kata pembuka baris: cukup untuk memetakan satu baris ke satu baris, tanpa memaksa keterangan kontrak yang lebih rinci.
    const pembuka = (s) => s.replace(/`[^`]*`/g, "").split(/[(,:;]/)[0].trim().toLowerCase();
    const diKode = S.INVENTARIS_DATA.map((b) => pembuka(b.data)).sort();
    assert.deepEqual(tabel.map(([data]) => pembuka(data)).sort(), diKode);
    for (const [data, , siapa, retensi] of tabel) {
      const baris = S.INVENTARIS_DATA.find((b) => pembuka(b.data) === pembuka(data));
      assert.equal(/\badmin\b/.test(siapa), /\badmin\b/.test(baris.siapaMelihat), `${data}: admin melihat`);
      assert.equal(/\bpemilik\b/.test(siapa), /\bpemilik\b/.test(baris.siapaMelihat), `${data}: pemilik melihat`);
      assert.equal(/2 tahun setelah/.test(retensi), /2 tahun setelah/.test(baris.retensi), `${data}: retensi 2 tahun`);
    }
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

// ------------------------------------------------------------------ pemirsa di teks persetujuan Dart
// Persetujuan hanya sah bila orang tahu siapa yang bisa melihat datanya. Teks persetujuan di aplikasi
// (apps/portal/lib/data/bimbel/teks_persetujuan.dart) harus menyebut pemirsa yang sama dengan inventaris dan halaman ini.

const sumberDart = (berkas) => readFileSync(join(akar, "apps/portal/lib", berkas), "utf8");

/** Isi konstanta `static const String nama = '...' '...';` di teks_persetujuan.dart: literal berurutan digabung. */
function teksPersetujuan(nama) {
  const m = sumberDart("data/bimbel/teks_persetujuan.dart").match(
    new RegExp(`static const String ${nama} =\\s*((?:'(?:[^'\\\\]|\\\\.)*'\\s*)+);`),
  );
  assert.ok(m, `konstanta ${nama} tidak ditemukan di teks_persetujuan.dart`);
  return [...m[1].matchAll(/'((?:[^'\\]|\\.)*)'/g)].map((x) => x[1]).join("");
}

describe("teks persetujuan Dart: pemirsa sama dengan inventaris dan halaman privasi", () => {
  test("pembaca konstanta Dart bekerja (uji diri)", () => {
    const t = teksPersetujuan("stafTampilTimJudul");
    assert.match(t, /^Namaku boleh tampil di tim pengajar/);
  });

  test("persetujuan tampil di tim pengajar: semua akun yang masuk ke portal, bukan hanya peserta program", () => {
    const baris = S.INVENTARIS_DATA.find((b) => b.kataKunci.includes("tim pengajar"));
    assert.ok(baris, "inventaris tidak punya baris tim pengajar");
    assert.match(baris.siapaMelihat, /semua akun portal/);
    const t = teksPersetujuan("stafTampilTim");
    assert.match(t, /semua akun yang masuk ke portal ini/);
    assert.match(t, /bukan hanya peserta program/);
    assert.doesNotMatch(t, /semua peserta program/);
  });

  test("persetujuan rekaman: pemirsa sama dengan inventaris rekaman", () => {
    const baris = S.INVENTARIS_DATA.find((b) => b.kataKunci.includes("rekaman"));
    assert.match(baris.siapaMelihat, /semua akun portal/);
    for (const nama of ["pesertaRekaman", "stafRekaman", "izinOrangTua"]) {
      assert.match(teksPersetujuan(nama), /semua akun yang masuk ke portal ini/, nama);
    }
  });

  test("tidak ada persetujuan yang menyebut pemirsa 'semua peserta' padahal rules membuka untuk semua akun portal", () => {
    for (const nama of [
      "pesertaData",
      "pesertaRekaman",
      "pesertaKontrak",
      "izinOrangTua",
      "seminarData",
      "stafData",
      "stafRekaman",
      "stafTampilTim",
      "stafKesanggupan",
    ]) {
      assert.doesNotMatch(teksPersetujuan(nama), /semua peserta/i, nama);
    }
  });

  test("halaman privasi menaruh tim pengajar di bagian 'semua akun yang sudah masuk ke portal'", () => {
    const awal = teks.indexOf("Semua akun yang sudah masuk ke portal");
    const tim = teks.indexOf("Tim pengajar:");
    const akhir = teks.indexOf("Layanan yang kami pakai");
    assert.ok(awal >= 0 && tim > awal && tim < akhir, '"Tim pengajar:" harus berada di bawah judul "Semua akun yang sudah masuk ke portal"');
  });
});

// ------------------------------------------------------------------ draf formulir di peramban

describe("privasi.astro: draf formulir pendaftaran di peramban perangkat", () => {
  const baris = S.INVENTARIS_DATA.find((b) => b.kataKunci.includes("draf formulir"));

  test("inventaris punya baris untuk draf di peramban, dan halaman menyebutnya", () => {
    assert.ok(baris, "inventaris tidak punya baris draf formulir");
    assert.equal(baris.dihapusSaatAkunDihapus, "ya");
    assert.ok(adaKata("draf formulir pendaftaran"), 'halaman harus menyebut "draf formulir pendaftaran"');
    assert.ok(adaKata("peramban perangkat"), 'halaman harus menyebut "peramban perangkat"');
  });

  test("halaman bilang draf bukan di server dan dihapus saat keluar, hapus akun, atau keluar program", () => {
    const kalimat = [...teks.matchAll(/Draf formulir pendaftaran[^.]*\./gi)].map((m) => m[0]);
    assert.ok(kalimat.length > 0, 'halaman harus punya kalimat "Draf formulir pendaftaran ..."');
    const k = kalimat.join(" ").toLowerCase();
    for (const frasa of ["bukan di server", "keluar", "menghapus akun", "keluar dari program"]) {
      assert.ok(k.includes(frasa), `kalimat draf harus menyebut "${frasa}": ${k}`);
    }
  });

  test("umur draf di aplikasi (umurDrafMaks) sama dengan yang tertulis di halaman dan inventaris", () => {
    const m = sumberDart("util/bimbel/draf_form.dart").match(/const Duration umurDrafMaks = Duration\(days: (\d+)\);/);
    assert.ok(m, "umurDrafMaks tidak ditemukan di draf_form.dart");
    const hari = m[1];
    assert.ok(adaKata(`${hari} hari`), `halaman harus menyebut "${hari} hari" untuk umur draf`);
    assert.match(baris.retensi, new RegExp(`${hari} hari`));
    assert.ok(berdekatan("draf formulir pendaftaran", `${hari} hari`, 300), `"${hari} hari" harus berdekatan dengan kalimat draf`);
  });

  test("awalan kunci draf di aplikasi sesuai yang dihapus saat keluar", () => {
    const dart = sumberDart("util/bimbel/draf_form.dart");
    assert.match(dart, /const String awalanKunciDraf = 'draf-daftar\/';/);
    assert.match(dart, /String kunciDrafForm\([^)]*\) => '\$awalanKunciDraf\$uid\/\$programId\/\$peran';/);
  });

  test("isian profil yang belum disimpan hanya di tab yang dipakai, dan halaman menyebut kapan hilangnya", () => {
    const profil = S.INVENTARIS_DATA.find((b) => b.kataKunci.includes("draf profil"));
    assert.ok(profil, "inventaris tidak punya baris draf profil");
    assert.match(profil.pemroses, /sessionStorage/);
    assert.equal(profil.dihapusSaatAkunDihapus, "ya");
    const kalimat = (teks.match(/Isian profil yang belum disimpan[^.]*\./i)?.[0] ?? "").toLowerCase();
    for (const frasa of ["tidak dikirim ke server", "di tab yang sedang kamu pakai", "tersimpan", "kamu buang", "tab itu ditutup", "keluar"]) {
      assert.ok(kalimat.includes(frasa), `kalimat isian profil harus menyebut "${frasa}": ${kalimat}`);
    }
    assert.match(sumberDart("util/bimbel/draf_form.dart"), /const String awalanKunciDrafProfil = 'draf-profil\/';/);
    assert.match(
      sumberDart("util/bimbel/draf_form_web.dart"),
      /_tempat\(String kunci\) => kunci\.startsWith\(awalanKunciDrafProfil\) \? web\.window\.sessionStorage : web\.window\.localStorage;/,
    );
  });
});
