/**
 * Profil akun `pengguna/{uid}` (kontrak 4.23, A-160, A-161): kelengkapan, nomor WhatsApp, usia, asal instansi, dan salinannya
 * ke pendaftaran. Modul MURNI: tanpa Firebase dan tanpa jam global (`sekarang` disuntik).
 *
 * `periksaProfil`, `normalNoHpProfil`, `normalInstagramProfil`, `usiaPada`, dan `instansi` punya cermin Dart di
 * `apps/portal/lib/util/`; keduanya diuji dengan vektor yang sama di `test/fixtures/bimbel/vektor-validasi.json` (kunci
 * `profil`, `noHpProfil`, `instagramProfil`, `instansi`).
 */

import { BATAS, ENUM, POLA, RE_PEMISAH_HP, type DataProfilSalin, type JenisKelamin, type Jenjang, type Kuliah, type Minat } from "./bimbel/skema.js";

type Rekam = Record<string, unknown>;

const rekam = (v: unknown): Rekam => (v !== null && typeof v === "object" && !Array.isArray(v) ? (v as Rekam) : {});

/** Teks pendek: pangkas tepi dan gabungkan spasi. Bukan teks dibaca kosong. Panjang tidak dipotong. */
const rapi = (v: unknown): string => (typeof v === "string" ? v.trim().replace(/\s+/g, " ") : "");

const terisi = (v: unknown, maks: number, min = 1): boolean => {
  const t = rapi(v);
  return t.length >= min && t.length <= maks;
};

const RE_HP_PROFIL = new RegExp(POLA.noHpProfil);
const RE_KODE_POS = new RegExp(POLA.kodePos);
const RE_INSTAGRAM = new RegExp(POLA.instagramProfil);
/** Tautan halaman profil Instagram (bukan tautan kiriman); grup 1 username. Masukan sudah huruf kecil. */
const RE_TAUTAN_INSTAGRAM = /^(?:https?:\/\/)?(?:www\.|m\.)?instagram\.com\/([^/?#]+)\/?(?:[?#].*)?$/;
const RE_TAHUN = new RegExp(POLA.angkatan);
const RE_TANGGAL = /^\d{4}-\d{2}-\d{2}$/;
const OFFSET_WIB_MS = 7 * 3_600_000;

/**
 * Nomor WhatsApp profil: `08...` untuk Indonesia (`+62` dan `62` diubah ke `0`), atau `+<kode negara>...` untuk luar negeri.
 * Pemisahnya (`RE_PEMISAH_HP`) dibuang. Null bila tidak sah.
 */
export function normalNoHpProfil(v: unknown): string | null {
  if (typeof v !== "string") return null;
  let n = v.replace(RE_PEMISAH_HP, "");
  if (n.startsWith("+62")) n = "0" + n.slice(3);
  else if (n.startsWith("62")) n = "0" + n.slice(2);
  return RE_HP_PROFIL.test(n) ? n : null;
}

/**
 * Username Instagram profil: huruf kecil tanpa `@`. Menerima `@nama` atau tautan halaman profil yang ditempel. Null bila
 * tidak sah.
 */
export function normalInstagramProfil(v: unknown): string | null {
  if (typeof v !== "string") return null;
  let n = v.trim().toLowerCase();
  n = RE_TAUTAN_INSTAGRAM.exec(n)?.[1] ?? n;
  if (n.startsWith("@")) n = n.slice(1);
  return RE_INSTAGRAM.test(n) ? n : null;
}

/** Tanggal kalender WIB pada `sekarang`: [tahun, bulan 1..12, hari]. */
function hariWib(sekarang: Date): [number, number, number] {
  const d = new Date(sekarang.getTime() + OFFSET_WIB_MS);
  return [d.getUTCFullYear(), d.getUTCMonth() + 1, d.getUTCDate()];
}

/** Tahun berjalan menurut WIB. */
export const tahunWib = (sekarang: Date): number => hariWib(sekarang)[0];

/** `YYYY-MM-DD` yang benar-benar ada, dengan selisih tahun terhadap tahun WIB di `usiaPesertaMin..usiaPesertaMaks`. */
export function tanggalLahirValid(v: unknown, sekarang: Date): boolean {
  if (typeof v !== "string" || !RE_TANGGAL.test(v)) return false;
  const [y, m, d] = v.split("-").map(Number) as [number, number, number];
  const t = new Date(Date.UTC(y, m - 1, d));
  if (t.getUTCFullYear() !== y || t.getUTCMonth() !== m - 1 || t.getUTCDate() !== d) return false;
  const selisih = tahunWib(sekarang) - y;
  return selisih >= BATAS.usiaPesertaMin && selisih <= BATAS.usiaPesertaMaks;
}

/** Usia dalam tahun penuh menurut tanggal WIB. `tanggalLahir` berformat YYYY-MM-DD. */
export function usiaPada(tanggalLahir: string, sekarang: Date): number {
  const [y, m, d] = tanggalLahir.split("-").map(Number) as [number, number, number];
  const [tahun, bulan, hari] = hariWib(sekarang);
  const belumUlangTahun = bulan < m || (bulan === m && hari < d);
  return tahun - y - (belumUlangTahun ? 1 : 0);
}

/** Pemilik profil berusia di bawah 18 tahun (hanya bila tanggal lahirnya sah). */
export function dibawahUmur(profil: unknown, sekarang: Date): boolean {
  const tl = rekam(profil).tanggalLahir;
  return tanggalLahirValid(tl, sekarang) && usiaPada(tl as string, sekarang) < BATAS.usiaDewasa;
}

/** Tahun empat digit antara `angkatanMin` dan tahun WIB berjalan, disimpan sebagai teks. */
function tahunSah(v: unknown, sekarang: Date): boolean {
  const t = rapi(v);
  if (!RE_TAHUN.test(t)) return false;
  const n = Number(t);
  return n >= BATAS.angkatanMin && n <= tahunWib(sekarang);
}

/** 1 sampai 3 pilihan, masing-masing berisi kampus dan jurusan. */
function minatSah(v: unknown): boolean {
  if (!Array.isArray(v) || v.length < BATAS.minatMin || v.length > BATAS.minatMaks) return false;
  return v.every((x) => terisi(rekam(x).kampus, BATAS.minatTeksMaks) && terisi(rekam(x).jurusan, BATAS.minatTeksMaks));
}

/** Data satu jenjang kuliah: kampus, fakultas, program studi, dan tahun masuk. */
function kuliahSah(v: unknown, sekarang: Date): boolean {
  const k = rekam(v);
  return (
    terisi(k.kampus, BATAS.kampusMaks) &&
    terisi(k.fakultas, BATAS.fakultasMaks) &&
    terisi(k.prodi, BATAS.prodiMaks) &&
    tahunSah(k.tahunMasuk, sekarang)
  );
}

const jenjangDari = (v: unknown): Jenjang | null => ((ENUM.jenjang as readonly unknown[]).includes(v) ? (v as Jenjang) : null);

const jenisKelaminDari = (v: unknown): JenisKelamin | null =>
  (ENUM.jenisKelamin as readonly unknown[]).includes(v) ? (v as JenisKelamin) : null;

/** Tinggal di luar negeri: `negara` terisi (Indonesia disimpan kosong atau tidak ada). */
const luarNegeri = (p: Rekam): boolean => rapi(p.negara) !== "";

/**
 * Kolom profil yang belum terisi atau tidak sah, dalam urutan tetap; daftar kosong berarti profil lengkap. Kunci yang mungkin:
 * `nama, noHp, instagram, tanggalLahir, negara, kotaLuar, provinsi, kota, alamat, kodePos, jenjang, sekolah, kelas, tahunLulus, minat,
 * s1, s2, setujuData, setujuWali, adaFoto`. Kolom per jenjang hanya diperiksa bila `jenjang` sah. `adaFoto` hanya ditulis
 * server; formulir profil boleh mengabaikannya sebelum foto diunggah.
 *
 * `jenisKelamin` sengaja tidak diperiksa (A-176): wajib di formulir Profil, tetapi akun lama yang belum mengisinya tetap
 * dianggap lengkap.
 */
export function periksaProfil(profil: unknown, sekarang: Date): string[] {
  const p = rekam(profil);
  const kurang: string[] = [];
  const wajib = (kolom: string, sah: boolean) => {
    if (!sah) kurang.push(kolom);
  };

  wajib("nama", terisi(p.nama, BATAS.namaMaks));
  wajib("noHp", normalNoHpProfil(p.noHp) !== null);
  wajib("instagram", normalInstagramProfil(p.instagram) !== null);
  wajib("tanggalLahir", tanggalLahirValid(p.tanggalLahir, sekarang));
  wajib("negara", (p.negara === undefined || p.negara === null || typeof p.negara === "string") && rapi(p.negara).length <= BATAS.negaraMaks);
  if (luarNegeri(p)) wajib("kotaLuar", terisi(p.kotaLuar, BATAS.kotaMaks));
  wajib("provinsi", terisi(p.provinsi, BATAS.provinsiMaks));
  wajib("kota", terisi(p.kota, BATAS.kotaMaks));
  wajib("alamat", terisi(p.alamat, BATAS.alamatMaks, BATAS.alamatMin));
  wajib("kodePos", RE_KODE_POS.test(rapi(p.kodePos)));

  const jenjang = jenjangDari(p.jenjang);
  wajib("jenjang", jenjang !== null);
  if (jenjang === "sma") {
    wajib("sekolah", terisi(p.sekolah, BATAS.sekolahMaks));
    wajib("kelas", (ENUM.kelasSma as readonly unknown[]).includes(p.kelas));
    wajib("minat", minatSah(p.minat));
  } else if (jenjang === "gapYear") {
    wajib("sekolah", terisi(p.sekolah, BATAS.sekolahMaks));
    wajib("tahunLulus", tahunSah(p.tahunLulus, sekarang));
    wajib("minat", minatSah(p.minat));
  } else if (jenjang === "s1") {
    wajib("s1", kuliahSah(p.s1, sekarang));
  } else if (jenjang === "s2") {
    wajib("s1", kuliahSah(p.s1, sekarang));
    wajib("s2", kuliahSah(p.s2, sekarang));
  }

  wajib("setujuData", p.setujuData === true);
  if (dibawahUmur(p, sekarang)) wajib("setujuWali", p.setujuWali === true);
  wajib("adaFoto", p.adaFoto === true);
  return kurang;
}

/** Asal instansi untuk tampilan ringkas: kampus (jenjang S1 atau S2 yang sedang ditempuh) atau sekolah. Kosong bila tidak ada. */
export function instansi(profil: unknown): string {
  const p = rekam(profil);
  if (p.jenjang === "s2") return rapi(rekam(p.s2).kampus);
  if (p.jenjang === "s1") return rapi(rekam(p.s1).kampus);
  return rapi(p.sekolah);
}

function kuliahRapi(v: unknown): Kuliah {
  const k = rekam(v);
  return { kampus: rapi(k.kampus), fakultas: rapi(k.fakultas), prodi: rapi(k.prodi), tahunMasuk: rapi(k.tahunMasuk) };
}

const minatRapi = (v: unknown): Minat[] =>
  (Array.isArray(v) ? v : []).map((x) => ({ kampus: rapi(rekam(x).kampus), jurusan: rapi(rekam(x).jurusan) }));

/**
 * Salinan profil ke `pendaftar.data` (A-163), nama kolomnya datar seperti sebelumnya. Hanya dipanggil untuk profil yang lolos
 * `periksaProfil`. Jenjang S1 dan S2 menulis `kampus`, `fakultas`, `jurusan` (program studi), dan `angkatan` (tahun masuk) dari
 * jenjang yang sedang ditempuh; S2 juga menyimpan `s1` sebelumnya. `jenisKelamin` hanya disalin bila terisi dan sah (A-176).
 */
export function salinProfil(profil: unknown): DataProfilSalin {
  const p = rekam(profil);
  const jenjang = jenjangDari(p.jenjang) ?? "sma";
  const jenisKelamin = jenisKelaminDari(p.jenisKelamin);
  const dasar: DataProfilSalin = {
    nama: rapi(p.nama),
    noHp: normalNoHpProfil(p.noHp) ?? "",
    instagram: normalInstagramProfil(p.instagram) ?? "",
    ...(jenisKelamin ? { jenisKelamin } : {}),
    tanggalLahir: rapi(p.tanggalLahir),
    ...(luarNegeri(p) ? { negara: rapi(p.negara), kotaLuar: rapi(p.kotaLuar) } : {}),
    provinsi: rapi(p.provinsi),
    kota: rapi(p.kota),
    alamat: rapi(p.alamat),
    kodePos: rapi(p.kodePos),
    jenjang,
  };
  if (jenjang === "sma") return { ...dasar, sekolah: rapi(p.sekolah), kelas: rapi(p.kelas), minat: minatRapi(p.minat) };
  if (jenjang === "gapYear") return { ...dasar, sekolah: rapi(p.sekolah), tahunLulus: rapi(p.tahunLulus), minat: minatRapi(p.minat) };
  const kini = kuliahRapi(jenjang === "s2" ? p.s2 : p.s1);
  return {
    ...dasar,
    kampus: kini.kampus,
    fakultas: kini.fakultas,
    jurusan: kini.prodi,
    angkatan: kini.tahunMasuk,
    ...(jenjang === "s2" ? { s1: kuliahRapi(p.s1) } : {}),
  };
}
