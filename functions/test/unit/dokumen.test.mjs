// Tes dokumen: memeriksa KLAIM dokumen terhadap kode, tanpa emulator dan tanpa jaringan.
//
// Dokumen yang diperiksa: README.md, docs/portal.md, docs/architecture.md, docs/panduan-admin-bimbel.md,
// docs/uji-coba-desember.md, dan docs/rilis-bimbel.md. Yang diperiksa:
//   (a) rute portal berawalan "/" dalam kode bertanda `...` ada di apps/portal/lib/rute.dart atau rute_path.dart
//       (pola :param dicocokkan; jalur website dicocokkan dengan halaman Astro dan redirect firebase.json);
//   (b) nama callable dalam kode bertanda ada di skema.CALLABLE atau diekspor index.ts, dan daftar fungsi lengkap
//       (yang dianggap menyebut callable: kolom pertama tabel berawalan "Fungsi", nama camelCase berawalan kata callable
//       seperti kelola, hapus, hitung, atur, `--only functions:nama`, dan `callable.aksi`);
//   (c) jalur berkas repo (apps/, functions/, docs/, firestore., storage., firebase.json) benar-benar ada;
//   (d) skrip npm yang disebut ada di package.json yang dimaksud;
//   (e) tidak ada rahasia atau data pribadi asli.
// Tambahan: tautan antardokumen, label tombol tebal terhadap sumber Dart, tabel konfigurasi fungsi, aksi, indeks, dan
// poin terhadap kode, angka batas, klaim status retensi, klaim tentang functions/scripts/periksa-produksi.mjs, istilah
// baku (docs/portal.md bagian 13) di teks layar portal, pesan server, dan dokumen, bentuk tabel Markdown, nomor amandemen
// terakhir di kontrak, dan status rilis yang sudah basi.
//
// Konvensi tulisan yang dipegang tes ini:
//   - Teks tebal (**...**) di docs/panduan-admin-bimbel.md, docs/uji-coba-desember.md, dan docs/portal.md hanya untuk
//     nama tombol, menu, dan langkah yang tampil di layar, dan harus ada di kode Dart.
//   - Jalur berkas yang sengaja belum ada ditandai "(akan dibuat)" pada baris yang sama; jalur dengan <placeholder>
//     tidak diperiksa; berkas hasil bangun atau berkas rahasia yang tidak masuk git ada di DIHASILKAN di bawah.
//   - Fungsi ditulis persis seperti namanya; tabel fungsi diawali kolom "Fungsi".
//
// Pemeriksa adalah fungsi murni yang menerima teks, dan tes meta di bagian akhir memastikan tiap pemeriksa benar-benar
// gagal pada klaim yang salah (jadi tes tidak lulus karena pemeriksanya tumpul).
import assert from "node:assert/strict";
import { existsSync, readdirSync, readFileSync, statSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { describe, test } from "node:test";
import { fileURLToPath } from "node:url";

const AKAR = resolve(dirname(fileURLToPath(import.meta.url)), "../../..");
const baca = (jalur) => readFileSync(join(AKAR, jalur), "utf8");

const DOKUMEN = {
  readme: "README.md",
  portal: "docs/portal.md",
  arsitektur: "docs/architecture.md",
  panduan: "docs/panduan-admin-bimbel.md",
  uji: "docs/uji-coba-desember.md",
  rilis: "docs/rilis-bimbel.md",
};
const SEMUA_DOKUMEN = Object.values(DOKUMEN);
const KONTRAK = "docs/program-bimbel.md";
const TEKS = Object.fromEntries(Object.entries(DOKUMEN).map(([kunci, jalur]) => [kunci, baca(jalur)]));

const skema = await import("../../lib/bimbel/skema.js");
const indeksFungsi = await import("../../lib/index.js");
const skrip = await import("../../scripts/periksa-produksi.mjs");

// ---------------------------------------------------------------------------------------------
// Penguraian markdown

/** Blok kode berpagar dan span kode satu baris. Baris bernomor mulai dari 1. */
function uraiMarkdown(teks) {
  const baris = teks.split("\n");
  const blok = [];
  const span = [];
  const tebal = [];
  let sedang = null;
  for (let i = 0; i < baris.length; i += 1) {
    const b = baris[i];
    if (/^\s*```/.test(b)) {
      if (sedang === null) sedang = { baris: i + 1, isi: [] };
      else {
        blok.push(sedang);
        sedang = null;
      }
      continue;
    }
    if (sedang !== null) {
      sedang.isi.push(b);
      continue;
    }
    for (const m of b.matchAll(/`([^`\n]+)`/g)) span.push({ baris: i + 1, isi: m[1], lengkap: b });
    const tanpaKode = b.replace(/`[^`\n]*`/g, "");
    for (const m of tanpaKode.matchAll(/\*\*([^*\n]+)\*\*/g)) tebal.push({ baris: i + 1, isi: m[1] });
  }
  if (sedang !== null) throw new Error("blok kode berpagar tidak ditutup");
  return { baris, blok, span, tebal };
}

/** Tabel pertama sesudah judul yang cocok dengan [polaJudul]. Sel dipangkas dan tanda kutip balik dibuang. */
function uraiTabel(teks, polaJudul) {
  const baris = teks.split("\n");
  const judul = baris.findIndex((b) => /^#{1,6}\s/.test(b) && polaJudul.test(b));
  if (judul === -1) throw new Error(`judul tidak ditemukan: ${polaJudul}`);
  let i = judul + 1;
  while (i < baris.length && !baris[i].startsWith("|")) i += 1;
  const sel = (b) =>
    b
      .trim()
      .replace(/^\|/, "")
      .replace(/\|$/, "")
      .split("|")
      .map((c) => c.trim().replaceAll("`", ""));
  const kepala = sel(baris[i]);
  const isi = [];
  for (let j = i + 2; j < baris.length && baris[j].startsWith("|"); j += 1) isi.push(sel(baris[j]));
  return { kepala, isi };
}

// ---------------------------------------------------------------------------------------------
// (a) Rute portal

/** Konstanta `static const String x = '/jalur'` dari rute_path.dart. */
function konstantaRute(teksDart) {
  const peta = {};
  for (const m of teksDart.matchAll(/static const String (\w+) = '([^']*)';/g)) peta[m[1]] = m[2];
  return peta;
}

/** Indeks kurung penutup yang cocok dengan kurung pembuka di [mulai]; isi string '...' dan komentar baris dilewati. */
function cocokkanKurung(teks, mulai) {
  let kedalaman = 0;
  for (let i = mulai; i < teks.length; i += 1) {
    const c = teks[i];
    if (c === "'") {
      i += 1;
      while (i < teks.length && teks[i] !== "'") {
        if (teks[i] === "\\") i += 1;
        i += 1;
      }
      continue;
    }
    if (c === "/" && teks[i + 1] === "/") {
      while (i < teks.length && teks[i] !== "\n") i += 1;
      continue;
    }
    if ("([{".includes(c)) kedalaman += 1;
    else if (")]}".includes(c)) {
      kedalaman -= 1;
      if (kedalaman === 0) return i;
    }
  }
  throw new Error("kurung tidak seimbang di rute.dart");
}

function ekspresiJalur(badan, konstanta) {
  const m = badan.match(/\bpath:\s*('(?:[^'\\]|\\.)*'|Rute\.\w+)/);
  if (m === null) return null;
  const e = m[1];
  if (e.startsWith("'")) return e.slice(1, -1).replace(/\$\{Rute\.(\w+)\}/g, (_, n) => konstanta[n] ?? `?${n}?`);
  return konstanta[e.slice("Rute.".length)] ?? null;
}

const gabungJalur = (awalan, jalur) => {
  if (jalur === null || jalur === "") return awalan;
  if (jalur.startsWith("/")) return jalur;
  return `${awalan}${awalan.endsWith("/") ? "" : "/"}${jalur}`;
};

function daftarNode(isi, awalan, konstanta) {
  const hasil = [];
  const re = /\b(GoRoute|ShellRoute)\(/g;
  let m;
  while ((m = re.exec(isi)) !== null) {
    const buka = m.index + m[0].length - 1;
    const tutup = cocokkanKurung(isi, buka);
    const badan = isi.slice(buka + 1, tutup);
    re.lastIndex = tutup + 1;
    const penuh = m[1] === "GoRoute" ? gabungJalur(awalan, ekspresiJalur(badan, konstanta)) : awalan;
    if (m[1] === "GoRoute") hasil.push(penuh);
    const anak = badan.search(/\broutes:\s*\[/);
    if (anak !== -1) {
      const kurung = badan.indexOf("[", anak);
      hasil.push(...daftarNode(badan.slice(kurung + 1, cocokkanKurung(badan, kurung)), penuh, konstanta));
    }
  }
  return hasil;
}

/** Pola rute lengkap (mis. `/admin/program/:id`) dari tabelRute() di rute.dart. */
function polaRutePortal(teksRute, teksRutePath) {
  const konstanta = konstantaRute(teksRutePath);
  const awal = teksRute.indexOf("List<RouteBase> tabelRute() => [");
  if (awal === -1) throw new Error("tabelRute() tidak ditemukan di rute.dart");
  const kurung = teksRute.indexOf("[", awal);
  const pola = daftarNode(teksRute.slice(kurung + 1, cocokkanKurung(teksRute, kurung)), "", konstanta);
  return [...new Set(pola.map((p) => (p === "" ? "/" : p)))];
}

const POLA_PORTAL = polaRutePortal(baca("apps/portal/lib/rute.dart"), baca("apps/portal/lib/rute_bimbel/rute_path.dart"));

/** Pola jalur website: halaman Astro dan sumber redirect firebase.json. */
function polaSitus() {
  const pola = [];
  const telusuri = (dir, awalan) => {
    for (const nama of readdirSync(dir)) {
      const jalur = join(dir, nama);
      if (statSync(jalur).isDirectory()) telusuri(jalur, `${awalan}/${nama}`);
      else if (nama.endsWith(".astro")) {
        const dasar = nama.replace(/\.astro$/, "");
        if (dasar === "index") pola.push(awalan === "" ? "/" : awalan);
        else if (/^\[.+\]$/.test(dasar)) pola.push(`${awalan}/:param`);
        else pola.push(`${awalan}/${dasar}`);
      }
    }
  };
  telusuri(join(AKAR, "apps/web/src/pages"), "");
  for (const r of JSON.parse(baca("firebase.json")).hosting[0].redirects ?? []) pola.push(r.source.replace(/\/\*\*$/, "/:param"));
  return pola;
}
const POLA_SITUS = polaSitus();

function cocokRute(sebutan, pola) {
  const jalur = sebutan.split(/[?#]/)[0].replace(/\/+$/, "") || "/";
  const a = jalur.split("/");
  const b = pola.split("/");
  return a.length === b.length && b.every((segmen, i) => (segmen.startsWith(":") ? a[i] !== "" : segmen === a[i]));
}

const POLA_SEBUTAN_RUTE = /^\/[A-Za-z0-9\-_.~:<>{}/?=&%,]*$/;

/** Galat untuk setiap span kode berawalan "/" yang bukan rute portal dan bukan jalur website. */
function periksaRute(teks, polaPortal = POLA_PORTAL, polaSitus_ = POLA_SITUS) {
  const galat = [];
  for (const s of uraiMarkdown(teks).span) {
    if (!POLA_SEBUTAN_RUTE.test(s.isi)) continue;
    if (polaPortal.some((p) => cocokRute(s.isi, p)) || polaSitus_.some((p) => cocokRute(s.isi, p))) continue;
    galat.push(`baris ${s.baris}: rute \`${s.isi}\` tidak ada di rute.dart, rute_path.dart, halaman website, maupun redirect firebase.json`);
  }
  return galat;
}

// ---------------------------------------------------------------------------------------------
// (b) Nama callable

const NAMA_DIEKSPOR = Object.entries(indeksFungsi)
  .filter(([, f]) => f?.__endpoint !== undefined)
  .map(([nama]) => nama);
const CALLABLE_DIKENAL = new Set([...Object.keys(skema.CALLABLE), ...Object.keys(skema.FUNGSI_TERJADWAL), ...NAMA_DIEKSPOR]);
const AKSI_DIKENAL = new Set(Object.values(skema.AKSI).flat());
/** Awalan kata pertama callable di repo ini; nama camelCase berawalan ini yang tidak dikenal dianggap salah ketik atau usang. */
const AWALAN_CALLABLE = ["kelola", "hapus", "hitung", "ambil", "keluar", "batal", "mulai", "kumpulkan", "atur"];
/** Nama camelCase berawalan di atas yang sah disebut tetapi bukan callable (kosong sekarang; tambahkan dengan alasan). */
const BUKAN_CALLABLE = new Set([]);

/** Galat untuk nama callable yang disebut dalam kode bertanda tetapi tidak dikenal. */
function periksaCallable(teks, dikenal = CALLABLE_DIKENAL, aksi = AKSI_DIKENAL, aksiPerCallable = skema.AKSI) {
  const galat = [];
  const { span, blok, baris } = uraiMarkdown(teks);
  const cek = (nama, sumber) => {
    if (!dikenal.has(nama) && !aksi.has(nama) && !BUKAN_CALLABLE.has(nama)) galat.push(`${sumber}: \`${nama}\` bukan callable dikenal`);
  };

  // 1. Kolom pertama tabel yang diawali kolom "Fungsi".
  for (let i = 0; i < baris.length; i += 1) {
    if (!/^\|\s*Fungsi\s*\|/.test(baris[i])) continue;
    for (let j = i + 2; j < baris.length && baris[j].startsWith("|"); j += 1) {
      const nama = baris[j].split("|")[1]?.trim().replaceAll("`", "") ?? "";
      if (nama !== "") cek(nama, `baris ${j + 1}`);
    }
  }
  for (const s of span) {
    // 2. callable.aksi untuk callable ber-aksi
    const beraksi = s.isi.match(/^([a-z][A-Za-z0-9]*)\.([a-z][A-Za-z0-9]*)$/);
    if (beraksi !== null && aksiPerCallable[beraksi[1]] !== undefined && !aksiPerCallable[beraksi[1]].includes(beraksi[2])) {
      galat.push(`baris ${s.baris}: \`${s.isi}\` bukan aksi ${beraksi[1]}`);
    }
    // 3. Nama camelCase (boleh diikuti tanda kurung kosong) berawalan kata callable.
    const telanjang = s.isi.match(/^(([a-z]+)[A-Z][A-Za-z0-9]*)(?:\(\))?$/);
    if (telanjang !== null && AWALAN_CALLABLE.includes(telanjang[2])) cek(telanjang[1], `baris ${s.baris}`);
  }
  // 4. --only functions:nama (di span dan blok perintah).
  const sumber = [...span.map((s) => ({ baris: s.baris, isi: s.isi })), ...blok.flatMap((b) => b.isi.map((isi, k) => ({ baris: b.baris + 1 + k, isi })))];
  for (const x of sumber) {
    for (const m of x.isi.matchAll(/(?:--only\s+|,)functions:([A-Za-z][A-Za-z0-9]*)/g)) cek(m[1], `baris ${x.baris}`);
  }
  return [...new Set(galat)];
}

// ---------------------------------------------------------------------------------------------
// (c) Jalur berkas

const AWALAN_JALUR = /^(apps\/|functions\/|docs\/|firestore\.|storage\.|firebase\.json)/;

/** Hasil bangun atau berkas rahasia yang memang tidak ada di git. Awalan yang dipakai `startsWith`. */
const DIHASILKAN = [
  "apps/portal/env/produksi.json",
  "apps/portal/build",
  "apps/web/dist",
  "apps/web/src/assets",
  "apps/web/public/og.jpg",
  "apps/web/node_modules",
  "functions/node_modules",
  "functions/lib",
];

function cocokkanGlob(dir, segmen) {
  if (segmen.length === 0) return true;
  const [s, ...sisa] = segmen;
  if (s === "") return cocokkanGlob(dir, sisa);
  if (s === "**") return existsSync(dir);
  if (!s.includes("*")) {
    const p = join(dir, s);
    return existsSync(p) && (sisa.length === 0 || (statSync(p).isDirectory() && cocokkanGlob(p, sisa)));
  }
  if (!existsSync(dir)) return false;
  const re = new RegExp(`^${s.replace(/[.+?^${}()|[\]\\]/g, "\\$&").replace(/\*/g, ".*")}$`);
  return readdirSync(dir).some((n) => re.test(n) && (sisa.length === 0 || (statSync(join(dir, n)).isDirectory() && cocokkanGlob(join(dir, n), sisa))));
}

function jalurAda(jalur) {
  if (/[<>]/.test(jalur)) return true;
  if (DIHASILKAN.some((d) => jalur === d || jalur.startsWith(`${d}/`))) return true;
  return cocokkanGlob(AKAR, jalur.split("/"));
}

/** Token berawalan jalur repo dalam satu potong teks (dipisah spasi, kutip, dan "="). */
function tokenJalur(teks) {
  const hasil = [];
  for (const mentah of teks.split(/[\s"']+/)) {
    for (const bagian of mentah.split("=")) {
      const t = bagian.replace(/^[(`]+/, "").replace(/[),;]+$/, "").replace(/:\d+$/, "");
      if (AWALAN_JALUR.test(t)) hasil.push(t);
    }
  }
  return hasil;
}

/** Galat untuk jalur berkas yang disebut dalam kode bertanda (span dan blok perintah) tetapi tidak ada. */
function periksaJalur(teks, ada = jalurAda) {
  const galat = [];
  const { span, blok } = uraiMarkdown(teks);
  const periksa = (potongan, baris, lengkap) => {
    if (lengkap.includes("(akan dibuat)")) return;
    for (const t of tokenJalur(potongan)) if (!ada(t)) galat.push(`baris ${baris}: jalur \`${t}\` tidak ada di repo`);
  };
  for (const s of span) periksa(s.isi, s.baris, s.lengkap);
  for (const b of blok) b.isi.forEach((isi, k) => periksa(isi, b.baris + 1 + k, isi));
  return galat;
}

// ---------------------------------------------------------------------------------------------
// (d) Skrip npm

const PAKET_NPM = {
  functions: JSON.parse(baca("functions/package.json")).scripts,
  "apps/web": JSON.parse(baca("apps/web/package.json")).scripts,
};
function bersihkanPrefiks(p) {
  return p.replace(/^["']|["']$/g, "").replace(/^\$PROJECT_DIR\//, "").replace(/\/+$/, "");
}

/** Galat untuk skrip npm yang disebut tetapi tidak ada di package.json yang dimaksud. */
function periksaNpm(teks, paket = PAKET_NPM) {
  const galat = [];
  const { span, blok } = uraiMarkdown(teks);
  const cek = (skripNama, dir, baris) => {
    const kandidat = dir === null ? Object.keys(paket) : [dir];
    const ada = kandidat.some((k) => paket[k] !== undefined && Object.hasOwn(paket[k], skripNama));
    if (!ada) galat.push(`baris ${baris}: skrip npm \`${skripNama}\` tidak ada di package.json${dir === null ? "" : ` (${dir})`}`);
  };
  const pindai = (isi, baris, dirKonteks) => {
    for (const m of isi.matchAll(/\bnpm\s+(?:--prefix\s+(\S+)\s+)?(?:run\s+(?:-s\s+)?([A-Za-z0-9:_.-]+)|(test|start)\b)/g)) {
      cek(m[2] ?? m[3], m[1] !== undefined ? bersihkanPrefiks(m[1]) : dirKonteks, baris);
    }
  };
  for (const s of span) pindai(s.isi, s.baris, null);
  for (const b of blok) {
    let dir = null;
    b.isi.forEach((isi, k) => {
      pindai(isi, b.baris + 1 + k, dir);
      if (/^\s*\(/.test(isi)) return;
      for (const m of isi.matchAll(/\bcd\s+([^\s&;)]+)/g)) dir = m[1] === ".." || m[1].startsWith("..") ? null : bersihkanPrefiks(m[1]);
    });
  }
  return galat;
}

// ---------------------------------------------------------------------------------------------
// (e) Rahasia dan data pribadi

const POLA_RAHASIA = [
  {
    nama: "alamat email",
    re: /[A-Za-z0-9._%+-]+@(?:[A-Za-z0-9-]+\.)+[A-Za-z]{2,}/g,
    // Domain contoh: ada label "contoh" atau "example", atau berakhir pada TLD cadangan (.example, .test, .invalid).
    boleh: (m) => {
      const label = m.split("@")[1].toLowerCase().split(".");
      return label.includes("contoh") || label.includes("example") || ["example", "test", "invalid"].includes(label.at(-1));
    },
  },
  { nama: "nomor telepon", re: /(?<![\w.])(?:\+62|62|0)8\d{8,12}(?!\d)/g },
  { nama: "kunci API Google", re: /AIza[0-9A-Za-z_-]{35}/g },
  { nama: "kunci privat", re: /-----BEGIN (?:RSA |EC |OPENSSH |ENCRYPTED )?PRIVATE KEY-----|"private_key"\s*:/g },
  { nama: "akun layanan", re: /[A-Za-z0-9-]+@[A-Za-z0-9-]+\.iam\.gserviceaccount\.com/g },
  { nama: "token JWT", re: /eyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\./g },
];

/** Galat untuk rahasia atau data pribadi yang tampak asli. Alamat email contoh (contoh.id dan sejenisnya) diizinkan. */
function periksaRahasia(teks) {
  const galat = [];
  teks.split("\n").forEach((baris, i) => {
    for (const { nama, re, boleh } of POLA_RAHASIA) {
      for (const m of baris.matchAll(re)) {
        if (boleh?.(m[0]) === true) continue;
        galat.push(`baris ${i + 1}: ${nama} yang tampak asli (${m[0].slice(0, 4)}...)`);
      }
    }
  });
  return galat;
}

// ---------------------------------------------------------------------------------------------
// Tambahan: tautan, label tebal, tabel, angka, status

const slug = (judul) =>
  judul
    .replaceAll("`", "")
    .toLowerCase()
    .replace(/[^\p{L}\p{N}\s_-]/gu, "")
    .trim()
    .replace(/\s+/g, "-");

function jangkarDi(teks) {
  const hasil = new Set();
  let berpagar = false;
  for (const b of teks.split("\n")) {
    if (/^\s*```/.test(b)) berpagar = !berpagar;
    const m = !berpagar && b.match(/^#{1,6}\s+(.+?)\s*$/);
    if (m) hasil.add(slug(m[1]));
  }
  return hasil;
}

/** Galat untuk tautan markdown relatif yang berkasnya atau jangkarnya tidak ada. */
function periksaTautan(teks, jalurDokumen) {
  const galat = [];
  const dir = dirname(join(AKAR, jalurDokumen));
  let berpagar = false;
  teks.split("\n").forEach((b, i) => {
    if (/^\s*```/.test(b)) berpagar = !berpagar;
    if (berpagar) return;
    for (const m of b.replace(/`[^`\n]*`/g, "").matchAll(/\]\(([^)\s]+)\)/g)) {
      const sasaran = m[1];
      if (/^(https?:|mailto:)/.test(sasaran)) continue;
      const [berkas, jangkar] = sasaran.split("#");
      const jalur = berkas === "" ? join(AKAR, jalurDokumen) : resolve(dir, berkas);
      if (!existsSync(jalur)) {
        galat.push(`baris ${i + 1}: tautan ke ${sasaran} tidak ada`);
        continue;
      }
      if (jangkar !== undefined && jalur.endsWith(".md") && !jangkarDi(readFileSync(jalur, "utf8")).has(jangkar)) {
        galat.push(`baris ${i + 1}: jangkar #${jangkar} tidak ada di ${berkas === "" ? jalurDokumen : berkas}`);
      }
    }
  });
  return galat;
}

/** Isi semua berkas berakhiran [akhiran] di bawah [dir]: pasangan jalur repo dan teksnya. */
function berkasSumber(dir, akhiran) {
  return readdirSync(join(AKAR, dir), { withFileTypes: true }).flatMap((e) => {
    const jalur = `${dir}/${e.name}`;
    if (e.isDirectory()) return berkasSumber(jalur, akhiran);
    return e.name.endsWith(akhiran) ? [{ jalur, teks: baca(jalur) }] : [];
  });
}

const sumberDart = () =>
  berkasSumber("apps/portal/lib", ".dart")
    .map((b) => b.teks)
    .join("\n");

/** Galat untuk teks tebal yang tidak ditemukan sebagai potongan teks di sumber Dart. */
function periksaLabelTebal(teks, sumber) {
  return uraiMarkdown(teks)
    .tebal.filter((t) => !sumber.includes(t.isi))
    .map((t) => `baris ${t.baris}: teks tebal "${t.isi}" tidak ada di kode Dart portal (nama tombol atau langkah berubah?)`);
}

/** Kata lama yang tidak boleh kembali ke teks layar; padanannya ada di docs/portal.md bagian 13. */
const ISTILAH_LAMA = /\b(absensi(nya)?|presensi|scan|peramban|log ?in|link|saringan)\b/i;
/** Ejaan dan nama lama di layar portal yang peka huruf besar: "foto profil" dan "Unduh CSV" adalah bentuk bakunya. */
const EJAAN_LAMA = /\bFoto Profil\b|\bEkspor (CSV|kehadiran)\b|\bMarkdown\b/;
/** Pesan server: teks inventaris privasi di skema.ts memang menulis "peramban" dan "login", jadi hanya satu kata ini. */
const ISTILAH_LAMA_SERVER = /\babsensi/i;
/** Dokumen aktif. Kata lain di atas boleh ada di sana karena dokumen juga membahas kode. */
const ISTILAH_LAMA_DOKUMEN = /\b(absensi(nya)?|saringan)\b/i;

/** Literal teks di satu baris kode. Interpolasi terdalam diambil lebih dulu: kutip di dalamnya bukan akhir literal di luarnya. */
function literalDi(baris) {
  const hasil = [];
  const ambil = (kode) => kode.match(/'(?:[^'\\]|\\.)*'|"(?:[^"\\]|\\.)*"|`(?:[^`\\]|\\.)*`/g) ?? [];
  let sisa = baris;
  for (let sebelum = null; sebelum !== sisa; ) {
    sebelum = sisa;
    sisa = sisa.replace(/\$\{((?:[^{}]|(?<!\$)\{[^{}]*\})*)\}/g, (_, isi) => {
      hasil.push(...ambil(isi));
      return " ";
    });
  }
  return [...hasil, ...ambil(sisa)];
}

/** Galat untuk literal teks satu baris yang memuat kata lama. Komentar, import, ekspor ulang, dan part bukan teks layar. */
function periksaIstilah(teks, pola = ISTILAH_LAMA) {
  const galat = [];
  teks.split("\n").forEach((baris, i) => {
    const b = baris.trim();
    if (/^(\/\/|\*|\/\*|import |part |export ['"{*])/.test(b)) return;
    for (const literal of literalDi(b.replace(/\s\/\/.*$/, ""))) if (pola.test(literal)) galat.push(`${i + 1}: ${literal}`);
  });
  return galat;
}

/** [teks] tanpa bagian `##` yang judulnya cocok dengan [polaJudul] (nomor baris tidak dipertahankan). */
function tanpaBagian(teks, polaJudul) {
  const bagian = teks.split(/^(?=## )/m);
  const sisa = bagian.filter((b) => !polaJudul.test(b.split("\n", 1)[0]));
  if (sisa.length !== bagian.length - 1) throw new Error(`bagian tidak ditemukan tepat sekali: ${polaJudul}`);
  return sisa.join("");
}

/** Galat untuk baris dokumen yang memuat [pola]. */
function periksaKata(teks, pola) {
  return teks.split("\n").flatMap((b) => (pola.test(b) ? [`${b.match(pola)[0]}: ${b.trim().slice(0, 80)}`] : []));
}

/** Sel satu baris tabel. `\\|` adalah isi sel, bukan pemisah, juga di dalam kode (aturan tabel GitHub). */
const selTabel = (baris) =>
  baris
    .trim()
    .replace(/^\|/, "")
    .replace(/(?<!\\)\|$/, "")
    .split(/(?<!\\)\|/)
    .map((s) => s.trim());

/**
 * Galat bentuk tabel Markdown. GitHub mengakhiri tabel di baris kosong atau baris biasa, dan memotong sel di setiap `|` yang tidak
 * ditulis `\\|`, jadi baris yang terpisah dari kepalanya dan baris yang selnya kebanyakan tampil rusak tanpa galat apa pun. Sel yang
 * kurang hanya tampil kosong. Di luar tabel sebaliknya: garis miringnya ikut tampil di dalam kode.
 */
function periksaTabel(teks) {
  const galat = [];
  let berpagar = false;
  let blok = [];
  const tutup = () => {
    const [kepala, pemisah, ...isi] = blok;
    blok = [];
    if (kepala === undefined) return;
    if (pemisah === undefined || !selTabel(pemisah.teks).every((s) => /^:?-+:?$/.test(s))) {
      galat.push(`baris ${kepala.baris}: baris tabel tanpa kepala dan garis pemisah: ${kepala.teks.slice(0, 60)}`);
      return;
    }
    const jumlah = selTabel(kepala.teks).length;
    for (const b of [pemisah, ...isi]) {
      const ada = selTabel(b.teks).length;
      if (ada > jumlah) galat.push(`baris ${b.baris}: ${ada} sel, kepalanya ${jumlah}: ${b.teks.slice(0, 60)}`);
    }
  };
  teks.split("\n").forEach((b, i) => {
    if (/^\s*```/.test(b)) berpagar = !berpagar;
    if (!berpagar && b.startsWith("|")) blok.push({ baris: i + 1, teks: b });
    else {
      tutup();
      const kabur = berpagar ? null : b.match(/.{0,20}\\\|/);
      if (kabur !== null) galat.push(`baris ${i + 1}: \\| di luar tabel: ${kabur[0]}`);
    }
  });
  tutup();
  return galat;
}

/** Galat bila nomor amandemen terakhir di baris Status kontrak berbeda dari nomor terbesar di tabel bagian 16. */
function periksaStatusKontrak(teks) {
  const status = teks.match(/^Status: .*amandemen A-01 sampai A-(\d+)/m);
  if (status === null) return ["baris Status tidak menyebut amandemen terakhir"];
  const nomor = [...teks.matchAll(/^\| A-(\d+) \|/gm)].map((m) => Number(m[1]));
  const terakhir = Math.max(...nomor);
  return Number(status[1]) === terakhir ? [] : [`Status menyebut A-${status[1]}, tabelnya sampai A-${terakhir}`];
}

/** Kalimat status dari masa sebelum rilis pertama (3 Desember 2026) yang tidak benar lagi. */
const STATUS_BASI = /belum (?:di)?rilis ke produksi|belum dideploy|belum pernah diverifikasi|belum bisa dipastikan dari kode/i;

const nilaiSel = (sel) => (sel.startsWith("bawaan") ? null : Number(sel.replace(/\D+$/, "")));
/** Nilai endpoint yang diatur sebagai angka; nilai tak diatur (undefined, null, atau ResetValue) dibaca null. */
const angkaEndpoint = (v) => (typeof v === "number" ? v : null);

/** Galat untuk selisih antara tabel konfigurasi runtime di dokumen dan metadata endpoint fungsi. */
function periksaTabelRuntime(teks, ekspor = indeksFungsi) {
  const galat = [];
  const { kepala, isi } = uraiTabel(teks, /konfigurasi runtime/i);
  const harapan = ["Fungsi", "Jenis", "Timeout", "Memori", "CPU", "Concurrency", "Maks instans", "Min instans", "Keterangan"];
  if (JSON.stringify(kepala) !== JSON.stringify(harapan)) return [`kepala tabel runtime ${JSON.stringify(kepala)} berbeda dari ${JSON.stringify(harapan)}`];
  const terdaftar = new Set();
  for (const [nama, jenis, timeout, memori, cpu, concurrency, maks, min] of isi) {
    terdaftar.add(nama);
    const ep = ekspor[nama]?.__endpoint;
    if (ep === undefined) {
      galat.push(`${nama}: tidak diekspor index.ts`);
      continue;
    }
    const bandingkan = (label, doc, kode) => {
      if (doc !== kode) galat.push(`${nama}: ${label} di dokumen ${doc} tetapi di kode ${kode}`);
    };
    bandingkan("jenis", jenis, ep.scheduleTrigger !== undefined ? "terjadwal" : "callable");
    bandingkan("timeout", nilaiSel(timeout), angkaEndpoint(ep.timeoutSeconds));
    bandingkan("memori", nilaiSel(memori), angkaEndpoint(ep.availableMemoryMb));
    bandingkan("cpu", nilaiSel(cpu), angkaEndpoint(ep.cpu));
    bandingkan("concurrency", nilaiSel(concurrency), angkaEndpoint(ep.concurrency));
    bandingkan("maks instans", nilaiSel(maks), angkaEndpoint(ep.maxInstances));
    const minKode = typeof ep.minInstances === "number" ? ep.minInstances : typeof ep.minInstances?.name === "string" ? ep.minInstances.name : null;
    bandingkan("min instans", min.startsWith("bawaan") ? null : /^\d+$/.test(min) ? Number(min) : min, minKode);
    bandingkan("region", JSON.stringify(ep.region), JSON.stringify(["asia-southeast2"]));
  }
  for (const nama of NAMA_DIEKSPOR) if (!terdaftar.has(nama)) galat.push(`${nama}: fungsi diekspor tetapi tidak ada di tabel runtime`);
  return galat;
}

/** Galat untuk selisih antara tabel aksi di dokumen dan skema.AKSI. */
function periksaTabelAksi(teks, aksi = skema.AKSI) {
  const galat = [];
  const { isi } = uraiTabel(teks, /callable berparameter aksi/i);
  const dokumen = Object.fromEntries(isi.map(([nama, daftar]) => [nama, daftar.split(",").map((a) => a.trim())]));
  for (const [nama, daftar] of Object.entries(aksi)) {
    if (JSON.stringify(dokumen[nama]) !== JSON.stringify([...daftar])) galat.push(`${nama}: aksi di dokumen ${JSON.stringify(dokumen[nama])} tetapi di kode ${JSON.stringify([...daftar])}`);
  }
  for (const nama of Object.keys(dokumen)) if (aksi[nama] === undefined) galat.push(`${nama}: ada di tabel aksi tetapi bukan callable ber-aksi`);
  return galat;
}

/** Galat untuk selisih antara tabel indeks di dokumen dan firestore.indexes.json. */
function periksaTabelIndeks(teks, indeks = JSON.parse(baca("firestore.indexes.json"))) {
  const galat = [];
  const { isi } = uraiTabel(teks, /^##\s+\d+\.\s+Indeks Firestore/i);
  const dokumen = new Set(isi.map(([jenis, koleksi, bidang]) => `${jenis.startsWith("override") ? "override" : "komposit"}|${koleksi}|${bidang}`));
  const harapan = new Set([
    ...indeks.fieldOverrides.map((o) => `override|${o.collectionGroup}|${o.fieldPath}`),
    ...indeks.indexes.map((x) => `komposit|${x.collectionGroup}|${x.fields.map((f) => `${f.fieldPath} ${f.order === "ASCENDING" ? "ASC" : "DESC"}`).join(", ")}`),
  ]);
  for (const x of harapan) if (!dokumen.has(x)) galat.push(`indeks ada di firestore.indexes.json tetapi tidak di dokumen: ${x}`);
  for (const x of dokumen) if (!harapan.has(x)) galat.push(`indeks ada di dokumen tetapi tidak di firestore.indexes.json: ${x}`);
  for (const o of indeks.fieldOverrides) {
    const lingkup = o.indexes.map((i) => i.queryScope).sort();
    if (JSON.stringify(lingkup) !== JSON.stringify(["COLLECTION", "COLLECTION_GROUP"])) galat.push(`override ${o.collectionGroup}.${o.fieldPath} tidak memuat dua lingkup`);
  }
  return galat;
}

// ---------------------------------------------------------------------------------------------
// Tes

describe("(a) rute portal", () => {
  test("pengurai rute.dart menemukan tabel rute yang utuh", () => {
    for (const p of ["/", "/beranda", "/absen", "/daftar/:peran", "/program/:id/daftar/:peran", "/pertemuan/:programId/:id/qr", "/ujian/:id/kerjakan/:subtes", "/admin/program/:id", "/admin/bank-soal/:soalId", "/admin/ujian/:id/soal/:soal", "/soal-saya/:soalId"]) {
      assert.ok(POLA_PORTAL.includes(p), `pola ${p} tidak terurai dari rute.dart (pengurai atau rute berubah)`);
    }
    assert.ok(POLA_PORTAL.length >= 28, `hanya ${POLA_PORTAL.length} pola rute terurai`);
  });

  for (const [nama, jalur] of Object.entries(DOKUMEN)) {
    test(`${jalur}: rute yang disebut ada`, () => {
      assert.deepEqual(periksaRute(TEKS[nama]), []);
    });
  }

  test("dokumen portal menyebut rute-rute utama", () => {
    const disebut = new Set(uraiMarkdown(TEKS.portal).span.map((s) => s.isi));
    for (const rute of ["/admin/program", "/beranda", "/absen", "/data-saya", "/peringkat"]) assert.ok(disebut.has(rute), `portal.md tidak menyebut ${rute}`);
  });
});

describe("(b) nama callable", () => {
  test("lib/index.js mengekspor semua callable dan fungsi terjadwal dari skema", () => {
    for (const nama of [...Object.keys(skema.CALLABLE), ...Object.keys(skema.FUNGSI_TERJADWAL)]) assert.ok(NAMA_DIEKSPOR.includes(nama), `${nama} ada di skema tetapi tidak diekspor index.ts`);
    assert.ok(NAMA_DIEKSPOR.length >= 22, `hanya ${NAMA_DIEKSPOR.length} fungsi terekspor`);
  });

  for (const nama of ["arsitektur", "rilis"]) {
    test(`${DOKUMEN[nama]}: nama callable yang disebut dikenal`, () => {
      assert.deepEqual(periksaCallable(TEKS[nama]), []);
    });
  }

  test("arsitektur dan rilis memuat semua fungsi yang diekspor", () => {
    for (const nama of ["arsitektur", "rilis"]) {
      const disebut = new Set(uraiMarkdown(TEKS[nama]).span.map((s) => s.isi));
      for (const fungsi of NAMA_DIEKSPOR) assert.ok(disebut.has(fungsi), `${DOKUMEN[nama]} tidak menyebut fungsi ${fungsi}`);
    }
  });
});

describe("(c) jalur berkas", () => {
  for (const [nama, jalur] of Object.entries(DOKUMEN)) {
    test(`${jalur}: jalur berkas yang disebut ada`, () => {
      assert.deepEqual(periksaJalur(TEKS[nama]), []);
    });
  }
});

describe("(d) skrip npm", () => {
  for (const [nama, jalur] of Object.entries(DOKUMEN)) {
    test(`${jalur}: skrip npm yang disebut ada`, () => {
      assert.deepEqual(periksaNpm(TEKS[nama]), []);
    });
  }

  test("skrip yang dipakai dokumen rilis dan portal memang ada di functions", () => {
    for (const s of ["build", "test", "test:emulator", "test:rules", "uji:mutasi", "kontrak:dart"]) assert.ok(Object.hasOwn(PAKET_NPM.functions, s), `functions/package.json tidak punya skrip ${s}`);
  });
});

describe("(e) rahasia dan data pribadi", () => {
  for (const [nama, jalur] of Object.entries(DOKUMEN)) {
    test(`${jalur}: tanpa rahasia atau data pribadi asli`, () => {
      assert.deepEqual(periksaRahasia(TEKS[nama]), []);
    });
  }

  test("skrip periksa-produksi tidak memuat rahasia atau alamat email", () => {
    assert.deepEqual(periksaRahasia(baca("functions/scripts/periksa-produksi.mjs")), []);
  });
});

describe("tautan antardokumen", () => {
  for (const [nama, jalur] of Object.entries(DOKUMEN)) {
    test(`${jalur}: tautan relatif dan jangkarnya ada`, () => {
      assert.deepEqual(periksaTautan(TEKS[nama], jalur), []);
    });
  }
});

describe("label tebal sama dengan tulisan di layar", () => {
  const sumber = sumberDart();
  for (const nama of ["panduan", "uji", "portal"]) {
    test(`${DOKUMEN[nama]}: teks tebal ada di kode Dart portal`, () => {
      assert.deepEqual(periksaLabelTebal(TEKS[nama], sumber), []);
    });
  }

  test("panduan dan rencana uji memakai teks tebal untuk nama tombol (bukan kosong)", () => {
    assert.ok(uraiMarkdown(TEKS.panduan).tebal.length >= 80);
    assert.ok(uraiMarkdown(TEKS.uji).tebal.length >= 40);
  });
});

describe("istilah baku", () => {
  test("teks layar portal tidak memakai kata lama", () => {
    const berkas = berkasSumber("apps/portal/lib", ".dart");
    assert.ok(berkas.length >= 150, `hanya ${berkas.length} berkas Dart terbaca`);
    assert.deepEqual(berkas.flatMap((b) => [...periksaIstilah(b.teks), ...periksaIstilah(b.teks, EJAAN_LAMA)].map((g) => `${b.jalur}:${g}`)), []);
  });

  test("pesan server tidak memakai kata lama", () => {
    const berkas = berkasSumber("functions/src", ".ts");
    assert.ok(berkas.length >= 50, `hanya ${berkas.length} berkas TypeScript terbaca`);
    assert.deepEqual(berkas.flatMap((b) => periksaIstilah(b.teks, ISTILAH_LAMA_SERVER).map((g) => `${b.jalur}:${g}`)), []);
  });

  test("pesan galat tryout memakai kata tryout, seperti di layar", () => {
    for (const jalur of ["functions/src/ujian.ts", "functions/src/skorTryout.ts"]) {
      const galat = baca(jalur).match(/HttpsError\([^)]*\)/g) ?? [];
      assert.ok(galat.length >= 5, `${jalur}: hanya ${galat.length} HttpsError terbaca`);
      assert.deepEqual(galat.filter((g) => /\bujian\b/i.test(g)), [], jalur);
    }
  });

  for (const jalur of [...SEMUA_DOKUMEN, KONTRAK]) {
    test(`${jalur}: tanpa kata lama`, () => {
      const teks = jalur === DOKUMEN.portal ? tanpaBagian(TEKS.portal, /istilah baku/i) : baca(jalur);
      assert.deepEqual(periksaKata(teks, ISTILAH_LAMA_DOKUMEN), []);
    });
  }

  test("panduan admin memakai satu sapaan (kamu)", () => {
    assert.deepEqual(periksaKata(TEKS.panduan, /\bAnda\b/), []);
  });

  test("panduan admin menulis masuk dan browser seperti di layar", () => {
    assert.deepEqual(periksaKata(TEKS.panduan, /\b(log ?in|peramban)\b/i), []);
  });

  test("portal.md bagian istilah baku menyebut semua kata lama yang ditolak di layar", () => {
    const { kepala, isi } = uraiTabel(TEKS.portal, /istilah baku/i);
    assert.deepEqual(kepala, ["Hal", "Pakai", "Jangan pakai"]);
    const jangan = isi.map((b) => b[2]).join(" ");
    for (const kata of ["absensi", "presensi", "scan", "peramban", "login", "link", "saringan", "Foto Profil", "Ekspor CSV", "Markdown"]) assert.ok(jangan.includes(`"${kata}"`), `tabel istilah tidak menyebut "${kata}"`);
  });
});

describe("tabel dokumen sama dengan kode", () => {
  test("architecture.md: konfigurasi runtime semua fungsi sama dengan metadata endpoint", () => {
    assert.deepEqual(periksaTabelRuntime(TEKS.arsitektur), []);
  });

  test("architecture.md: aksi tiap callable sama dengan skema.AKSI", () => {
    assert.deepEqual(periksaTabelAksi(TEKS.arsitektur), []);
  });

  test("architecture.md: indeks sama dengan firestore.indexes.json", () => {
    assert.deepEqual(periksaTabelIndeks(TEKS.arsitektur), []);
  });

  test("architecture.md: semua koleksi dan jalur Storage disebut", () => {
    const disebut = new Set(uraiMarkdown(TEKS.arsitektur).span.map((s) => s.isi));
    const gabungan = [...disebut].join("\n");
    for (const nama of [...Object.values(skema.KOLEKSI), "sesi", "pengerjaan", "soal", "stimulus"]) {
      assert.ok(new RegExp(`(^|[/{ ,])${nama}([/{ ,}]|$)`, "m").test(gabungan), `architecture.md tidak menyebut koleksi ${nama}`);
    }
    for (const koleksi of skema.KOLEKSI_LAMA) assert.ok(TEKS.arsitektur.includes(`\`${koleksi}\``), `architecture.md tidak menyebut koleksi lama ${koleksi}`);
    for (const j of skema.JALUR_STORAGE) assert.ok(TEKS.arsitektur.includes(j.pola), `architecture.md tidak menyebut jalur Storage ${j.pola}`);
  });

  test("panduan-admin-bimbel.md: tabel poin sama dengan POIN_BAWAAN dan POIN_RENTANG", () => {
    const peta = {
      "Poin hadir": "hadir",
      "Tambahan lintas kelas": "lintasKelas",
      "Bonus maksimal": "bonusMaks",
      "Pergantian kode QR (detik)": "kodeDetik",
      "Lama absen terbuka (menit)": "absenMenit",
      "Poin abstrak": "abstrak",
      "Masa abstrak (hari)": "abstrakHari",
    };
    const { kepala, isi } = uraiTabel(TEKS.panduan, /pengaturan poin/i);
    assert.deepEqual(kepala, ["Pengaturan", "Bawaan", "Rentang"]);
    assert.equal(isi.length, Object.keys(peta).length);
    for (const [label, bawaan, rentang] of isi) {
      const kunci = peta[label];
      assert.ok(kunci !== undefined, `label poin tidak dikenal: ${label}`);
      assert.equal(Number(bawaan), skema.POIN_BAWAAN[kunci], `${label}: bawaan`);
      const [min, maks] = rentang.match(/\d+/g).map(Number);
      assert.deepEqual([min, maks], [...skema.POIN_RENTANG[kunci]], `${label}: rentang`);
    }
  });
});

describe("angka batas di dokumen sama dengan kode", () => {
  const B = skema.BATAS;
  const periksaAngka = (nama, pola, harapan) => {
    const m = TEKS[nama].match(pola);
    assert.ok(m !== null, `kalimat acuan tidak ditemukan di ${DOKUMEN[nama]}: ${pola}`);
    assert.deepEqual(m.slice(1).map(Number), harapan, `${DOKUMEN[nama]}: ${pola}`);
  };

  test("struktur program dan pendaftaran", () => {
    periksaAngka("panduan", /Paling banyak (\d+) kelas/, [B.kelasMaks]);
    periksaAngka("panduan", /Paling banyak (\d+) mapel/, [B.mapelMaks]);
    periksaAngka("panduan", /Paling banyak (\d+) fase/, [B.faseMaks]);
    periksaAngka("panduan", /Batasnya (\d+) pertemuan/, [B.pertemuanProgramMaks]);
    periksaAngka("panduan", /Bilangan (\d+) sampai (\d+)\. Yang dihitung/, [B.kuotaMin, B.kuotaMaks]);
    periksaAngka("panduan", /Paling banyak (\d+) pendaftar sekali proses/, [B.putuskanMaks]);
    periksaAngka("panduan", /Paling banyak (\d+) per peran/, [B.pendaftaranPertanyaanMaks]);
    periksaAngka("panduan", /panjang jawaban \(paling banyak (\d+) karakter\)/, [B.pendaftaranTeksMaks]);
  });

  test("jadwal, absen, kode, dan abstrak", () => {
    periksaAngka("panduan", /lamanya (\d+) menit sampai (\d+) jam/, [B.durasiPertemuanMinMenit, B.durasiPertemuanMaksMenit / 60]);
    periksaAngka("panduan", /mulai (\d+) menit sebelum kelas dimulai sampai (\d+) jam setelah kelas selesai/, [B.bukaAbsenSebelumMenit, B.bukaAbsenSesudahMenit / 60]);
    periksaAngka("panduan", /setelah (\d+) kali salah kode 6 digit berturut-turut, peserta dikunci (\d+) menit, dan paling banyak (\d+) tebakan/, [B.kodeGagalBeruntunKunci, B.kodeKunciMenit, B.kodeTebakanMaks]);
    periksaAngka("panduan", /ringkasan (\d+) sampai (\d+) karakter/, [B.abstrakMin, B.abstrakMaks]);
    periksaAngka("panduan", /paling banyak (\d+)\) dan \*\*Alasan\*\* \(paling sedikit (\d+) karakter\)/, [B.koreksiDeltaMaks, B.koreksiAlasanMin]);
  });

  test("masa simpan, versi kebijakan, dan tanggal kebijakan", () => {
    assert.equal(skema.RETENSI.rekamanBulan, 12);
    assert.equal(skema.RETENSI.dataPesertaBulan, 24);
    for (const nama of ["panduan", "portal", "arsitektur"]) assert.ok(/12 bulan/.test(TEKS[nama]), `${DOKUMEN[nama]} tidak menyebut 12 bulan`);
    for (const nama of ["panduan", "portal", "arsitektur"]) assert.ok(/(2 tahun|24 bulan)/.test(TEKS[nama]), `${DOKUMEN[nama]} tidak menyebut 2 tahun`);
    const privasi = baca("apps/web/src/pages/privasi.astro");
    assert.ok(privasi.includes(`Versi persetujuan: ${skema.VERSI_KEBIJAKAN}`), "privasi.astro tidak menyebut versi persetujuan yang sama dengan VERSI_KEBIJAKAN");
    assert.ok(TEKS.rilis.includes(`\`${skema.VERSI_KEBIJAKAN}\``), "rilis-bimbel.md tidak menyebut VERSI_KEBIJAKAN yang berlaku");
    // Keputusan pemilik no. 4 mengutip tanggal terbit yang tertulis di halaman kebijakan.
    const tanggal = privasi.match(/Terakhir diperbarui (?:\d{1,2} )?\p{Lu}\p{Ll}+ \d{4}/u);
    assert.ok(tanggal, "privasi.astro tidak menulis tanggal pembaruan");
    assert.ok(TEKS.rilis.includes(`"${tanggal[0]}"`), `rilis-bimbel.md tidak mengutip tanggal kebijakan yang berlaku ("${tanggal[0]}")`);
  });

  test("kontak privasi adalah email umum yang diatur di site.ts", () => {
    assert.match(baca("apps/web/src/config/site.ts"), /email:\s*"[^"]+@[^"]+"/);
    assert.ok(TEKS.panduan.includes("apps/web/src/config/site.ts") && TEKS.rilis.includes("apps/web/src/config/site.ts"));
  });
});

describe("bentuk tabel Markdown", () => {
  for (const jalur of [...SEMUA_DOKUMEN, KONTRAK]) {
    test(`${jalur}: tabelnya utuh`, () => {
      assert.deepEqual(periksaTabel(baca(jalur)), []);
    });
  }
});

describe("dokumen mengikuti keadaan sekarang", () => {
  /** Isi satu bagian: dari sesudah baris judul yang cocok dengan [polaJudul] sampai judul berikutnya. */
  const isiBagian = (nama, polaJudul) => {
    const judul = TEKS[nama].match(polaJudul);
    assert.ok(judul !== null, `${DOKUMEN[nama]}: ${polaJudul} tidak ditemukan`);
    return TEKS[nama].slice(judul.index + judul[0].length).split(/^#{2,3} /m)[0];
  };

  test("program-bimbel.md: baris Status menyebut amandemen terakhir", () => {
    assert.deepEqual(periksaStatusKontrak(baca(KONTRAK)), []);
  });

  for (const jalur of [...SEMUA_DOKUMEN, KONTRAK]) {
    test(`${jalur}: tanpa status dari masa sebelum rilis`, () => {
      assert.deepEqual(periksaKata(baca(jalur), STATUS_BASI), []);
    });
  }

  test("rilis-bimbel.md: jumlah override dan indeks komposit sama dengan firestore.indexes.json", () => {
    const { fieldOverrides, indexes } = JSON.parse(baca("firestore.indexes.json"));
    const m = TEKS.rilis.match(/override collection-group dan indeks komposit \(sekarang (\d+) dan (\d+)\)/);
    assert.ok(m !== null, "kalimat jumlah indeks tidak ditemukan");
    assert.deepEqual(m.slice(1).map(Number), [fieldOverrides.length, indexes.length]);
  });

  test("rilis-bimbel.md: perintah pemeriksaan memakai alamat yang tayang sekarang", () => {
    const situs = baca("apps/web/src/config/site.ts").match(/\bconst\s+portal\b[^=\n]*=\s*"([^"]*)"/)[1];
    const perintah = isiBagian("rilis", /^### Website dan portal$/m);
    assert.ok(perintah.includes(`curl -sI ${situs}/`), `pemeriksaan header portal harus memakai ${situs}`);
    assert.deepEqual(perintah.match(/kertas-kosong(?:-portal)?\.web\.app/g) ?? [], []);
    // Semua situs membawa `no-cache`, jadi halaman lama tidak bisa disalahkan ke cache.
    assert.deepEqual(periksaKata(TEKS.rilis, /cache satu jam/), []);
    assert.deepEqual(periksaKata(TEKS.portal, /cache satu jam/), []);
  });

  test("portal.md: semua port emulator disebut di bagian satu emulator", () => {
    const port = Object.values(JSON.parse(baca("firebase.json")).emulators).flatMap((e) => (typeof e.port === "number" ? [e.port] : []));
    assert.ok(port.length >= 6, `hanya ${port.length} port terbaca`);
    const bagian = isiBagian("portal", /^### Satu emulator pada satu waktu$/m);
    // 5007: situs hosting kedua memakai port berikutnya yang kosong; portal selalu di sana (README).
    for (const p of [...port, 5007]) assert.match(bagian, new RegExp(`\\b${p}\\b`), `port ${p}`);
  });

  test("kata konfirmasi yang ditulis dokumen sama dengan yang diminta layar", () => {
    const dart = baca("apps/portal/lib/halaman/bimbel/privasi/aksi_akun.dart");
    const kata = (nama) => dart.match(new RegExp(`const String ${nama} = '([A-Z]+)';`))?.[1];
    const harapan = { "Keluar dari program": kata("kataKeluarProgram"), "Hapus akun saya": kata("kataHapusAkun") };
    for (const nama of ["panduan", "uji"]) {
      let jumlah = 0;
      for (const [, tombol, ketik] of TEKS[nama].matchAll(/\*\*(Keluar dari program|Hapus akun saya)\*\* \(ketik ([A-Z]+)\)/g)) {
        jumlah += 1;
        assert.equal(ketik, harapan[tombol], `${DOKUMEN[nama]}: ${tombol}`);
      }
      assert.ok(jumlah >= 2, `${DOKUMEN[nama]}: hanya ${jumlah} sebutan kata konfirmasi`);
    }
  });

  test("panduan admin: kabar Berakhir masih terbaca di halaman Kabar selama kabarTampil tidak memeriksa waktu selesainya", () => {
    const kabarTampil = baca("apps/portal/lib/util/bimbel/kabar.dart").match(/^bool kabarTampil\([\s\S]*?^}/m)?.[0];
    assert.ok(kabarTampil && !/sampai|dalamJendelaKabar/.test(kabarTampil), "kabarTampil berubah: betulkan juga panduan admin bagian 20");
    const kalimat = TEKS.panduan.split(/(?<=\.) /).filter((k) => k.includes("bertanda **Berakhir**"));
    assert.equal(kalimat.length, 1);
    assert.match(kalimat[0], /tetap bisa dibaca di halaman \*\*Kabar\*\*/);
  });

  test("halaman verifikasi kode yang tidak dikenal ditulis dengan judulnya di layar", () => {
    const judul = baca("apps/portal/lib/halaman/bimbel/sertifikat/halaman_verifikasi.dart");
    assert.ok(judul.includes("'Dokumen tidak ditemukan'"));
    for (const nama of ["panduan", "uji", "portal"]) {
      assert.deepEqual(periksaKata(TEKS[nama], /\*\*Sertifikat tidak ditemukan\*\*/), [], DOKUMEN[nama]);
      assert.ok(TEKS[nama].includes("**Dokumen tidak ditemukan**"), `${DOKUMEN[nama]} tidak menyebut judulnya`);
    }
  });
});

describe("status retensi: klaim dokumen sama dengan kode", () => {
  const kerangka = /belum diimplementasikan/.test(baca("functions/src/bimbel/retensi/pengendali.ts"));
  for (const nama of ["arsitektur", "panduan", "rilis", "portal"]) {
    test(`${DOKUMEN[nama]}: menyebut retensi masih kerangka bila dan hanya bila kodenya masih kerangka`, () => {
      const klaim = /masih (berupa )?kerangka/.test(TEKS[nama]);
      assert.equal(
        klaim,
        kerangka,
        kerangka
          ? `${DOKUMEN[nama]} tidak lagi menyebut bahwa fungsi retensi masih kerangka, padahal kodenya masih kerangka`
          : `${DOKUMEN[nama]} masih menyebut retensi sebagai kerangka, padahal functions/src/bimbel/retensi/pengendali.ts sudah diimplementasikan: perbarui bagian "Batasan saat ini", "Status retensi", dan keputusan pemilik di arsitektur, panduan, rilis, dan portal`,
      );
    });
  }
});

// ---------------------------------------------------------------------------------------------
// Klaim tentang functions/scripts/periksa-produksi.mjs (tanpa menjalankannya terhadap produksi)

/** Firestore tiruan yang HANYA punya metode baca: pemanggilan metode tulis akan gagal dengan TypeError. */
function dbPalsu({ akar = {}, grup = {}, pengguna = 1, admin = 1, program = [], ujian = [], galat = {} } = {}) {
  const hitungan = (jumlah, kodeGalat) => ({
    count: () => ({
      get: async () => {
        if (kodeGalat !== undefined) throw Object.assign(new Error("galat"), { code: kodeGalat });
        return { data: () => ({ count: jumlah }) };
      },
    }),
  });
  const dokumen = (isi) => ({ select: () => ({ limit: () => ({ get: async () => ({ docs: isi.map((d) => ({ get: (k) => d[k] })) }) }) }) });
  return {
    collection: (nama) => {
      if (nama === "pengguna") return { ...hitungan(pengguna, galat.pengguna), where: () => hitungan(admin, galat.admin) };
      if (nama === "program") return dokumen(program);
      if (nama === "ujian") return dokumen(ujian);
      return hitungan(akar[nama] ?? 0, galat[nama]);
    },
    collectionGroup: (nama) => hitungan(grup[nama] ?? 0, galat[`grup:${nama}`]),
  };
}

async function jalankanSkrip(argv, env, db) {
  const log = [];
  const err = [];
  let dibuka = false;
  const kode = await skrip.utama(argv, env, {
    buka: async () => {
      dibuka = true;
      return { db, tutup: async () => {} };
    },
    keluaran: { log: (b) => log.push(b), galat: (b) => err.push(b) },
  });
  return { kode, log: log.join("\n"), err: err.join("\n"), dibuka };
}

describe("klaim tentang functions/scripts/periksa-produksi.mjs", () => {
  test("skrip hanya membaca: tanpa metode tulis dan hanya memakai firebase-admin dan node", () => {
    const sumber = baca("functions/scripts/periksa-produksi.mjs");
    const kode = sumber.replace(/\/\*[\s\S]*?\*\//g, "").replace(/(^|\s)\/\/.*$/gm, "$1");
    const tulis = kode.match(/\.(set|update|delete|create|add|batch|bulkWriter|runTransaction|recursiveDelete|createUser|deleteUser|updateUser|setCustomUserClaims|save|upload)\s*\(/g);
    assert.equal(tulis, null, `skrip memanggil metode tulis: ${tulis}`);
    const impor = [...kode.matchAll(/^import .* from "([^"]+)";/gm)].map((m) => m[1]);
    assert.ok(impor.length > 0 && impor.every((i) => i.startsWith("node:") || i === "firebase-admin/app" || i === "firebase-admin/firestore"), `impor tak terduga: ${impor}`);
  });

  test("daftar koleksi di skrip sama dengan skema", () => {
    assert.deepEqual([...skrip.KOLEKSI_LAMA], [...skema.KOLEKSI_LAMA]);
    assert.deepEqual([...skrip.KOLEKSI_BARU_AKAR].sort(), [skema.KOLEKSI.keanggotaan, skema.KOLEKSI.bankSoal, skema.KOLEKSI.alumni, skema.KOLEKSI.kabar, skema.KOLEKSI.bacaanKabar, skema.KOLEKSI.konsultasiSeminar, skema.KOLEKSI.sertifikat, skema.KOLEKSI.berkasSertifikat, skema.KOLEKSI.verifikasi, skema.KOLEKSI.akunDihapus].sort());
    const subkoleksi = [...skema.KOLEKSI_ANAK_PROGRAM.filter((k) => k !== "pendaftar"), ...skema.KOLEKSI_ANAK_PERTEMUAN];
    assert.deepEqual([...skrip.SUBKOLEKSI_BARU].sort(), subkoleksi.sort());
  });

  test("tanpa --proyek skrip menolak dan tidak membuka koneksi", async () => {
    const hasil = await jalankanSkrip([], {}, dbPalsu());
    assert.equal(hasil.kode, 2);
    assert.equal(hasil.dibuka, false);
    assert.match(hasil.err, /--proyek/);
    assert.throws(() => skrip.uraiArgumen([]), /--proyek/);
    assert.throws(() => skrip.uraiArgumen(["--proyek=demo-kertas-kosong"]), /demo/i);
    assert.throws(() => skrip.uraiArgumen(["--tidak-dikenal"]), /Argumen/);
    assert.deepEqual(skrip.uraiArgumen(["--proyek=kertas-kosong"]), { bantuan: false, proyek: "kertas-kosong" });
  });

  test("skrip menolak berjalan bila variabel emulator aktif", async () => {
    const hasil = await jalankanSkrip(["--proyek=kertas-kosong"], { FIRESTORE_EMULATOR_HOST: "127.0.0.1:8080" }, dbPalsu());
    assert.equal(hasil.kode, 2);
    assert.equal(hasil.dibuka, false);
    assert.match(hasil.err, /emulator/i);
  });

  test("koleksi baru yang tidak kosong menghalangi rilis (kode keluar 1) dengan pesan yang dikutip dokumen", async () => {
    const pesan = "batalkan rilis: nama koleksi baru sudah terpakai";
    assert.ok(TEKS.rilis.includes(pesan), "rilis-bimbel.md tidak mengutip pesan batalkan rilis");
    for (const kasus of [{ akar: { keanggotaan: 3 } }, { akar: { bank_soal: 1 } }, { grup: { absen: 2 } }]) {
      const hasil = await jalankanSkrip(["--proyek=kertas-kosong"], {}, dbPalsu(kasus));
      assert.equal(hasil.kode, 1, JSON.stringify(kasus));
      assert.ok(hasil.log.includes(pesan), hasil.log);
      assert.match(hasil.log, /\[BLOKIR\]/);
    }
  });

  test("koleksi akar baru yang tidak terbaca menghalangi rilis, subkoleksi yang tidak terbaca hanya peringatan", async () => {
    const akar = await jalankanSkrip(["--proyek=kertas-kosong"], {}, dbPalsu({ galat: { keanggotaan: "permission-denied" } }));
    assert.equal(akar.kode, 1);
    assert.match(akar.log, /tidak bisa memastikan/);
    const grup = await jalankanSkrip(["--proyek=kertas-kosong"], {}, dbPalsu({ galat: { "grup:absen": "failed-precondition" } }));
    assert.equal(grup.kode, 0, grup.log);
    assert.match(grup.log, /\[PERINGATAN\] subkoleksi absen/);
  });

  test("produksi bersih lulus dengan kode 0, dan data program lama hanya peringatan", async () => {
    const bersih = await jalankanSkrip(["--proyek=kertas-kosong"], {}, dbPalsu());
    assert.equal(bersih.kode, 0, bersih.log);
    assert.match(bersih.log, /Temuan: tidak ada/);

    const lama = await jalankanSkrip(
      ["--proyek=kertas-kosong"],
      {},
      dbPalsu({ program: [{ jenis: "seminar", status: "terbit" }, { jenis: "bimbel", status: "draf", uji: true }], grup: { pendaftar: 4 } }),
    );
    assert.equal(lama.kode, 0, lama.log);
    assert.match(lama.log, /\[PERINGATAN\].*sebelum migrasi/);
    assert.match(lama.log, /seminar: terbit 1/);
    assert.match(lama.log, /bimbel: draf 1/);
    assert.match(lama.log, /pendaftar \(semua program, collectionGroup\): 4/);
  });

  test("laporan hanya memuat angka dan nama koleksi, tanpa isi dokumen", async () => {
    const hasil = await jalankanSkrip(
      ["--proyek=kertas-kosong"],
      {},
      dbPalsu({ program: [{ jenis: "bimbel", status: "terbit", judul: "RAHASIA-JUDUL", uid: "RAHASIA-UID", email: "x@y.id" }], ujian: [{ programId: "RAHASIA-PID", judul: "RAHASIA" }] }),
    );
    assert.ok(!/RAHASIA/.test(hasil.log), hasil.log);
    assert.match(hasil.log, /ujian: 1 dokumen, 1 ber-programId/);
  });

  test("produksi yang tidak bisa dibaca ditolak dengan kode 2", async () => {
    const hasil = await jalankanSkrip(["--proyek=kertas-kosong"], {}, dbPalsu({ galat: { pengguna: "permission-denied" } }));
    assert.equal(hasil.kode, 2);
    assert.match(hasil.err, /gcloud auth application-default login/);
  });

  test("dokumen rilis menyebut kode keluar 0, 1, dan 2 dan kewajiban --proyek", () => {
    const rilis = TEKS.rilis;
    assert.match(rilis, /Kode keluar 0/);
    assert.match(rilis, /Kode keluar 1/);
    assert.match(rilis, /Kode keluar 2/);
    assert.match(rilis, /Tanpa `--proyek` ia menolak berjalan/);
    assert.match(rilis, /node functions\/scripts\/periksa-produksi\.mjs --proyek=kertas-kosong/);
  });
});

// ---------------------------------------------------------------------------------------------
// Tes meta: tiap pemeriksa harus gagal pada klaim yang salah.

describe("tes meta: pemeriksa menolak klaim yang salah", () => {
  test("rute", () => {
    assert.equal(periksaRute("Buka `/admin/program` dan `/admin/program/<id>?tab=struktur`.").length, 0);
    assert.equal(periksaRute("Buka `/admin/progam`.").length, 1);
    assert.equal(periksaRute("Buka `/absen?p=<id>&s=<id>&k=<token>` dan `/ayo-terlibat` dan `/cbt`.").length, 0);
    assert.equal(periksaRute("Buka `/admin/program/<id>/tidak-ada`.").length, 1);
    assert.equal(periksaRute("Buka `/tidak-ada-di-mana-mana`.").length, 1);
  });

  test("callable", () => {
    assert.deepEqual(periksaCallable("Panggil `kelolaProgram` lalu `daftarProgram()`."), []);
    assert.equal(periksaCallable("Panggil `kelolaProgam`.").length, 1);
    assert.equal(periksaCallable("Panggil `hapusProgramLama()`.").length, 1);
    assert.equal(periksaCallable("| Fungsi | Jenis |\n|---|---|\n| `kelolaKehadiran` | callable |").length, 1);
    assert.equal(periksaCallable("Jalankan `firebase deploy --only functions:kelolaProgam`.").length, 1);
    assert.deepEqual(periksaCallable("Jalankan `firebase deploy --only functions:kelolaProgram,functions:absen`."), []);
    assert.equal(periksaCallable("Pakai `kelolaPresensi.buka` dan `kelolaPresensi.tutupSemua`.").length, 1);
    assert.deepEqual(periksaCallable("Nilai `kodeDetik` dan `tampilNama` bukan callable."), []);
  });

  test("jalur berkas", () => {
    assert.deepEqual(periksaJalur("Lihat `functions/src/index.ts` dan `firestore.rules`."), []);
    assert.equal(periksaJalur("Lihat `functions/src/tidak-ada.ts`.").length, 1);
    assert.equal(periksaJalur("```sh\nnode functions/scripts/tidak-ada.mjs --x\n```").length, 1);
    assert.deepEqual(periksaJalur("```sh\nnode functions/scripts/<nama>.mjs\n```"), []);
    assert.deepEqual(periksaJalur("Berkas `functions/.env.proyek-baru` (akan dibuat)."), []);
    assert.equal(periksaJalur("Berkas `functions/.env.proyek-baru`.").length, 1);
    assert.deepEqual(periksaJalur("Semua tes `functions/test/unit/*.test.mjs` dan `apps/portal/lib/halaman/bimbel/**`."), []);
    assert.equal(periksaJalur("Semua tes `functions/test/unit/*.tidak-ada`.").length, 1);
  });

  test("skrip npm", () => {
    assert.deepEqual(periksaNpm("Jalankan `npm run uji:mutasi` dan `npm test`."), []);
    assert.equal(periksaNpm("Jalankan `npm run uji:mutasi-salah`.").length, 1);
    assert.deepEqual(periksaNpm("Jalankan `npm --prefix apps/web run build`."), []);
    assert.equal(periksaNpm("Jalankan `npm --prefix functions run dev`.").length, 1);
    assert.deepEqual(periksaNpm("```sh\ncd apps/web\nnpm run dev\n```"), []);
    assert.equal(periksaNpm("```sh\ncd functions\nnpm run dev\n```").length, 1);
  });

  test("rahasia dan data pribadi", () => {
    assert.deepEqual(periksaRahasia("Pakai email@contoh.id atau a@contoh.com atau b@example.org."), []);
    assert.equal(periksaRahasia("Kontak nama.asli@gmail.com").length, 1);
    assert.deepEqual(periksaRahasia("Contoh serangan https://meet.google.com@evil.example/x"), []);
    assert.equal(periksaRahasia("Telepon 081234567890").length, 1);
    assert.equal(periksaRahasia("Telepon +6281234567890").length, 1);
    assert.deepEqual(periksaRahasia("Jam 08.00 dan 0812 xxxx"), []);
    assert.equal(periksaRahasia(`kunci AIza${"a".repeat(35)}`).length, 1);
    assert.equal(periksaRahasia("-----BEGIN PRIVATE KEY-----").length, 1);
    assert.equal(periksaRahasia('{"private_key": "x"}').length, 1);
    assert.equal(periksaRahasia("abc@proyek.iam.gserviceaccount.com").length >= 1, true);
  });

  test("tautan antardokumen", () => {
    assert.deepEqual(periksaTautan("Lihat [portal](portal.md) dan [bagian](portal.md#10-menayangkan).", "docs/rilis-bimbel.md"), []);
    assert.equal(periksaTautan("Lihat [x](tidak-ada.md).", "docs/rilis-bimbel.md").length, 1);
    assert.equal(periksaTautan("Lihat [x](portal.md#tidak-ada).", "docs/rilis-bimbel.md").length, 1);
    assert.deepEqual(periksaTautan("Lihat [x](https://contoh.id/x) dan [y](#2-pra-syarat).", "docs/rilis-bimbel.md"), []);
    assert.equal(periksaTautan("Lihat [y](#tidak-ada).", "docs/rilis-bimbel.md").length, 1);
  });

  test("label tebal", () => {
    assert.deepEqual(periksaLabelTebal("Tekan **Simpan** lalu **Buat pertemuan**.", sumberDart()), []);
    assert.equal(periksaLabelTebal("Tekan **Tombol Yang Tidak Ada**.", sumberDart()).length, 1);
    assert.deepEqual(periksaLabelTebal("Kode `**bukan label**` tidak dihitung.", sumberDart()), []);
  });

  test("istilah baku", () => {
    assert.deepEqual(periksaIstilah("Text('Buka absen')"), []);
    assert.deepEqual(periksaIstilah("Text('Buka absensi')"), ["1: 'Buka absensi'"]);
    assert.equal(periksaIstilah('pesan: "Coba lewat Peramban.",').length, 1);
    assert.equal(periksaIstilah("final a = 'Tempel link', b = 'tanpa login';").length, 2);
    assert.deepEqual(periksaIstilah("import '../util/peramban.dart';\n/// Tempel 'link' berkas\nfinal saringan = 'Kelas'; // 'absensi'"), []);
    assert.deepEqual(periksaIstilah("'linkRekaman'"), []);
    // Konstanta yang diekspor berisi pesan; ekspor ulang hanya berisi nama berkas.
    assert.equal(periksaIstilah('export const GALAT = "Absensi ditutup.";').length, 1);
    assert.deepEqual(periksaIstilah("export 'src/absensi.dart';\nexport { absensi } from \"./absensi.js\";\nexport * from './absensi.js';"), []);
    // Teks bercabang di dalam interpolasi, juga yang bersarang dan yang memakai switch.
    assert.deepEqual(periksaIstilah("Text('Tekan \"${pernah ? 'Buka absensi lagi' : 'Buka absen'}\" untuk mulai')"), ["1: 'Buka absensi lagi'"]);
    assert.equal(periksaIstilah("'a ${x ? 'b ${y ? 'tempel link' : ''}' : 'c'} absensi'").length, 2);
    assert.equal(periksaIstilah("'${switch (x) { 1 => 'scan', _ => 'pindai' }} kode'").length, 1);
    assert.deepEqual(periksaIstilah("'${absensi ? 'Buka' : 'Tutup'} absen ${saringan.length}'"), [], 'nama variabel di dalam interpolasi bukan teks layar');
    assert.equal(periksaIstilah('"Absensi ditutup."', ISTILAH_LAMA_SERVER).length, 1);
    assert.equal(periksaIstilah("[Text('Foto Profil'), Text('Ekspor CSV pertemuan'), Text('Mendukung Markdown')]", EJAAN_LAMA).length, 3);
    assert.deepEqual(periksaIstilah("[Text('Foto profil'), Text('Unduh CSV'), Text('Ekspor (12)')]", EJAAN_LAMA), []);
    assert.equal(periksaKata("Tekan Buka absen.\nDaftar absensinya.\nSaringan kelas.", ISTILAH_LAMA_DOKUMEN).length, 2);
    assert.equal(tanpaBagian("## 1. A\nx\n## 2. Istilah baku\ny\n## 3. C\nz", /istilah baku/i), "## 1. A\nx\n## 3. C\nz");
    assert.throws(() => tanpaBagian("## 1. A\nx", /istilah baku/i), /tidak ditemukan/);
  });

  test("tabel runtime, aksi, dan indeks", () => {
    const sah = TEKS.arsitektur;
    assert.deepEqual(periksaTabelRuntime(sah), []);
    assert.ok(periksaTabelRuntime(sah.replace("| `absen` | callable | 30 |", "| `absen` | callable | 31 |")).length >= 1);
    assert.ok(periksaTabelRuntime(sah.replace("| `waktuServer` | callable | 10 | 256MiB |", "| `waktuServer` | callable | 10 | 512MiB |")).length >= 1);
    assert.ok(periksaTabelRuntime(sah.replace("| MIN_ABSEN |", "| 0 |")).length >= 1);
    assert.ok(periksaTabelRuntime(sah.replace(/^\| `retensi` .*\n/m, "")).length >= 1);
    assert.ok(periksaTabelAksi(sah.replace("`putuskan`, `bagiKelas`", "`putuskan`")).length >= 1);
    assert.ok(periksaTabelIndeks(sah.replace("| komposit | `skor` | `kelas ASC, poin DESC` |\n", "")).length >= 1);
  });

  test("bentuk tabel", () => {
    assert.deepEqual(periksaTabel("| A | B |\n|---|---|\n| `x\\|y` | 2 |\n\nTeks.\n\n| C |\n|:-:|\n| 1 |"), []);
    assert.equal(periksaTabel("| A | B |\n|---|---|\n| 1 | 2 |\n\n| 3 | 4 |").length, 1, "baris kosong memutus tabel");
    assert.equal(periksaTabel("| A | B |\n|---|---|\nTeks di tengah.\n| 3 | 4 |").length, 1, "paragraf memutus tabel");
    assert.equal(periksaTabel("| A | B |\n|---|---|\n| `x|y` | 2 |").length, 1, "garis tegak di dalam kode");
    assert.deepEqual(periksaTabel("| A | B |\n|---|---|\n| 1 |"), [], "sel yang kurang tampil kosong");
    assert.deepEqual(periksaTabel("```\n| bukan | tabel |\n```"), []);
    assert.equal(periksaTabel("- Kelas: `X\\|XI`").length, 1, "garis miring terbalik di luar tabel");
    assert.deepEqual(periksaTabel("- Kelas: `X|XI`\n\n```\na\\|b\n```"), []);
  });

  test("status kontrak dan status rilis", () => {
    const kontrak = (sampai) => `Status: versi 1 (amandemen A-01 sampai A-${sampai} di bagian 16).\n\n| A-01 | x |\n| A-12 | y |`;
    assert.deepEqual(periksaStatusKontrak(kontrak(12)), []);
    assert.equal(periksaStatusKontrak(kontrak(11)).length, 1);
    assert.equal(periksaStatusKontrak("| A-12 | y |").length, 1);
    for (const basi of ["Fitur ini belum dirilis ke produksi.", "Fungsinya belum dideploy.", "Kombinasi itu belum pernah diverifikasi."]) assert.equal(periksaKata(basi, STATUS_BASI).length, 1, basi);
    assert.deepEqual(periksaKata("Fitur ini dirilis ke produksi 3 Desember 2026.", STATUS_BASI), []);
  });

  test("markdown berpagar yang tidak ditutup ditolak", () => {
    assert.throws(() => uraiMarkdown("```sh\nnpm test\n"), /tidak ditutup/);
  });
});
