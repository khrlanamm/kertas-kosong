/**
 * Validasi data pendaftaran seminar dan bimbel. Modul murni supaya mudah diuji.
 *
 * Seminar: nama, kelas, sekolah, nomor HP, alamat, serta minat jurusan dan kampus.
 * Bimbel: semua data seminar, ditambah tanggal lahir (untuk membantu akses hasil UTBK)
 * dan status eligible SNBP sekolah beserta nomor pendaftaran SNBP jika eligible. Peserta di bawah
 * 18 tahun juga mengisi nama dan nomor HP orang tua atau wali.
 */

import {
  BATAS,
  POLA,
  hitungKarakter,
  idMapelValid,
  normalTeksPanjang,
  type DataPeserta,
  type DataStaf,
  type Peran,
  type PertanyaanTambahan,
  type SetujuPeserta,
  type SetujuStaf,
} from "./bimbel/skema.js";
import { peranValid } from "./bimbel/peran.js";

export type JenisProgram = "seminar" | "bimbel";
export type EligibleSnbp = "ya" | "tidak" | "belumTahu";

export interface Minat {
  kampus: string;
  jurusan: string;
}

export interface DataWali {
  nama: string;
  noHp: string;
}

export interface DataPendaftaran {
  nama: string;
  sekolah: string;
  kelas: string;
  kota: string;
  noHp: string;
  alamat: string;
  minat: Minat[];
  tanggalLahir?: string;
  eligibleSnbp?: EligibleSnbp;
  nomorSnbp?: string;
  wali?: DataWali;
}

function teks(v: unknown, maks: number): string {
  return typeof v === "string" ? v.trim().replace(/\s+/g, " ").slice(0, maks) : "";
}

/** Normalkan nomor HP Indonesia ke format 08xxxxxxxxxx. Null jika tidak valid. */
export function normalNoHp(v: unknown): string | null {
  if (typeof v !== "string") return null;
  let n = v.replace(/[\s().-]/g, "");
  if (n.startsWith("+62")) n = "0" + n.slice(3);
  else if (n.startsWith("62")) n = "0" + n.slice(2);
  return /^08\d{7,12}$/.test(n) ? n : null;
}

/** Tanggal format YYYY-MM-DD yang benar-benar ada, dan usia masuk akal untuk peserta bimbel. */
export function tanggalLahirValid(v: unknown, sekarang = new Date()): boolean {
  if (typeof v !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(v)) return false;
  const [y, m, d] = v.split("-").map(Number);
  const t = new Date(Date.UTC(y, m - 1, d));
  if (t.getUTCFullYear() !== y || t.getUTCMonth() !== m - 1 || t.getUTCDate() !== d) return false;
  const usia = sekarang.getUTCFullYear() - y;
  return usia >= 12 && usia <= 30;
}

/** Usia dalam tahun penuh pada waktu `sekarang`. `tanggalLahir` berformat YYYY-MM-DD. */
export function usiaPada(tanggalLahir: string, sekarang = new Date()): number {
  const [y, m, d] = tanggalLahir.split("-").map(Number);
  const bulan = sekarang.getUTCMonth() + 1;
  const belumUlangTahun = bulan < m || (bulan === m && sekarang.getUTCDate() < d);
  return sekarang.getUTCFullYear() - y - (belumUlangTahun ? 1 : 0);
}

export function periksaPendaftaran(
  jenis: JenisProgram,
  masukan: unknown,
  sekarang = new Date(),
): { data: DataPendaftaran; galat: null } | { data: null; galat: string } {
  const m = (masukan && typeof masukan === "object" ? masukan : {}) as Record<string, unknown>;
  const gagal = (galat: string) => ({ data: null, galat }) as const;

  const nama = teks(m.nama, 100);
  const sekolah = teks(m.sekolah, 150);
  const kelas = teks(m.kelas, 50);
  const kota = teks(m.kota, 100);
  const alamat = teks(m.alamat, 300);
  const noHp = normalNoHp(m.noHp);

  if (!nama) return gagal("Nama wajib diisi.");
  if (!sekolah) return gagal("Asal sekolah wajib diisi.");
  if (!kelas) return gagal("Kelas wajib diisi.");
  if (!noHp) return gagal("Nomor HP tidak valid. Gunakan format 08xxxxxxxxxx.");
  if (alamat.length < 5) return gagal("Alamat wajib diisi.");

  const daftarMinat = Array.isArray(m.minat) ? m.minat : [];
  const minat = daftarMinat
    .map((x) => (x && typeof x === "object" ? (x as Record<string, unknown>) : {}))
    .map((x) => ({ kampus: teks(x.kampus, 100), jurusan: teks(x.jurusan, 100) }))
    .filter((x) => x.kampus || x.jurusan);
  if (minat.length === 0) return gagal("Isi minimal satu pilihan jurusan dan kampus.");
  if (minat.length > 3) return gagal("Pilihan jurusan dan kampus maksimal tiga.");
  if (minat.some((x) => !x.kampus || !x.jurusan)) return gagal("Setiap pilihan harus berisi jurusan dan kampus.");

  const data: DataPendaftaran = { nama, sekolah, kelas, kota, noHp, alamat, minat };
  if (jenis === "seminar") return { data, galat: null };

  if (!tanggalLahirValid(m.tanggalLahir, sekarang)) return gagal("Tanggal lahir tidak valid.");
  const eligible = m.eligibleSnbp;
  if (eligible !== "ya" && eligible !== "tidak" && eligible !== "belumTahu") {
    return gagal("Pilih status eligible SNBP sekolahmu.");
  }
  const nomorSnbp = teks(m.nomorSnbp, 30).replace(/\s/g, "");
  if (eligible === "ya" && !/^[0-9A-Za-z-]{5,30}$/.test(nomorSnbp)) {
    return gagal("Isi nomor pendaftaran SNBP (5-30 karakter angka/huruf).");
  }
  const tanggalLahir = m.tanggalLahir as string;
  let wali: DataWali | undefined;
  if (usiaPada(tanggalLahir, sekarang) < 18) {
    const w = (m.wali && typeof m.wali === "object" ? m.wali : {}) as Record<string, unknown>;
    const namaWali = teks(w.nama, 100);
    const noHpWali = normalNoHp(w.noHp);
    if (!namaWali) return gagal("Nama orang tua atau wali wajib diisi untuk peserta di bawah 18 tahun.");
    if (!noHpWali) return gagal("Nomor HP orang tua atau wali tidak valid. Gunakan format 08xxxxxxxxxx.");
    wali = { nama: namaWali, noHp: noHpWali };
  }
  return {
    data: {
      ...data,
      tanggalLahir,
      eligibleSnbp: eligible,
      nomorSnbp: eligible === "ya" ? nomorSnbp : "",
      ...(wali ? { wali } : {}),
    },
    galat: null,
  };
}

// ---------------------------------------------------------------------------------------------
// Pendaftaran per peran (kontrak bagian 4.2 dan 8.1)
// ---------------------------------------------------------------------------------------------

/** Konteks yang disuntik pemanggil: daftar mapel program, pertanyaan tambahan peran itu, versi kebijakan, jam. */
export interface KonteksPeran {
  mapelIds: readonly string[];
  pertanyaan?: readonly PertanyaanTambahan[];
  versiKebijakan: string;
  sekarang?: Date;
}

/** `setuju.pada` TIDAK ada di keluaran: diisi server saat menulis. */
export type DataPesertaBaru = Omit<DataPeserta, "setuju"> & { setuju: Omit<SetujuPeserta, "pada"> };
export type DataStafBaru = Omit<DataStaf, "setuju"> & { setuju: Omit<SetujuStaf, "pada"> };
export type DataPendaftaranPeran = DataPesertaBaru | DataStafBaru;
export type HasilPeriksaPeran =
  | { data: DataPendaftaranPeran; galat: null }
  | { data: null; galat: string };

const GALAT_VERSI = "Setujui kebijakan privasi terbaru lebih dulu.";
const GALAT_SETUJU = "Semua persetujuan wajib dicentang.";
const GALAT_WALI_SETUJU = "Persetujuan orang tua atau wali wajib untuk peserta di bawah 18 tahun.";
const GALAT_MAPEL_TIDAK_ADA = "Mapel tidak tersedia di program ini.";
/** Batas `wali.hubungan` di kontrak bagian 3 ("wali.hubungan 40"); `skema.ts` memakai angka 40 itu langsung. */
const HUBUNGAN_MAKS = 40;
/** Tahun angkatan masuk akal: dari sini sampai tahun `sekarang`. */
const ANGKATAN_MIN = 2000;

type Rekam = Record<string, unknown>;

function rekam(v: unknown): Rekam {
  return v !== null && typeof v === "object" && !Array.isArray(v) ? (v as Rekam) : {};
}

/** Teks pendek: pangkas tepi, gabung spasi (seperti `teks`), TANPA memotong panjangnya. */
function teksRapi(v: unknown): string {
  return typeof v === "string" ? v.trim().replace(/\s+/g, " ") : "";
}

function terlaluPanjang(label: string, maks: number): string {
  return `${label} terlalu panjang (maksimal ${maks} karakter).`;
}

/** Galat pertama bila ada bidang pendek yang melebihi batas; mencegah `teks` memotong diam-diam. */
function periksaBatasPanjang(daftar: ReadonlyArray<readonly [unknown, string, number]>): string | null {
  for (const [nilai, label, maks] of daftar) {
    if (typeof nilai === "string" && hitungKarakter(teksRapi(nilai)) > maks) return terlaluPanjang(label, maks);
  }
  return null;
}

function jawabanTambahan(
  masukan: Rekam,
  pertanyaan: readonly PertanyaanTambahan[],
): { tambahan: Record<string, string> | undefined; galat: null } | { tambahan: null; galat: string } {
  const mentah = masukan.tambahan;
  if (mentah !== undefined && mentah !== null && (typeof mentah !== "object" || Array.isArray(mentah))) {
    return { tambahan: null, galat: "Jawaban tambahan tidak valid." };
  }
  const jawab = rekam(mentah);
  const dikenal = new Set(pertanyaan.map((q) => q.id));
  if (Object.keys(jawab).some((k) => !dikenal.has(k))) return { tambahan: null, galat: "Pertanyaan tidak dikenal." };
  const hasil: Array<[string, string]> = [];
  for (const q of pertanyaan) {
    const v = Object.hasOwn(jawab, q.id) ? jawab[q.id] : undefined;
    if (v !== undefined && v !== null && typeof v !== "string") return { tambahan: null, galat: "Jawaban tambahan tidak valid." };
    const teks = normalTeksPanjang(typeof v === "string" ? v : "");
    if (teks === "") {
      if (q.wajib) return { tambahan: null, galat: `Pertanyaan "${q.label}" wajib dijawab.` };
      continue;
    }
    const maks = q.maks ?? BATAS.pertanyaanJawabanBawaan;
    if (hitungKarakter(teks) > maks) return { tambahan: null, galat: terlaluPanjang(`Jawaban "${q.label}"`, maks) };
    hasil.push([q.id, teks]);
  }
  return { tambahan: hasil.length > 0 ? Object.fromEntries(hasil) : undefined, galat: null };
}

function periksaPeserta(m: Rekam, ctx: KonteksPeran, sekarang: Date): HasilPeriksaPeran {
  const gagal = (galat: string) => ({ data: null, galat }) as const;
  const s = rekam(m.setuju);

  // Urutan kontrak 8.1: persetujuan dulu, lalu data.
  if (s.versi !== ctx.versiKebijakan) return gagal(GALAT_VERSI);
  if (s.data !== true || s.rekaman !== true || s.kontrak !== true) return gagal(GALAT_SETUJU);
  const tl = m.tanggalLahir;
  const anak = tanggalLahirValid(tl, sekarang) && usiaPada(tl as string, sekarang) < BATAS.usiaDewasa;
  if (anak && (s.waliRekaman !== true || s.waliFoto !== true)) return gagal(GALAT_WALI_SETUJU);

  const mw = rekam(m.wali);
  const minat = Array.isArray(m.minat) ? m.minat.map(rekam) : [];
  const batasMinat: Array<readonly [unknown, string, number]> = minat.flatMap((x) => [
    [x.kampus, "Kampus", 100] as const,
    [x.jurusan, "Jurusan", 100] as const,
  ]);
  const batasWali: Array<readonly [unknown, string, number]> = anak
    ? [
        [mw.nama, "Nama orang tua atau wali", BATAS.namaMaks],
        [mw.hubungan, "Hubungan wali", HUBUNGAN_MAKS],
      ]
    : [];
  const panjang = periksaBatasPanjang([
    [m.nama, "Nama", BATAS.namaMaks],
    [m.sekolah, "Asal sekolah", BATAS.sekolahMaks],
    [m.kelas, "Kelas", BATAS.kelasSekolahMaks],
    [m.kota, "Kota", BATAS.kotaMaks],
    [m.alamat, "Alamat", BATAS.alamatMaks],
    ...batasMinat,
    [m.nomorSnbp, "Nomor pendaftaran SNBP", BATAS.nomorSnbpMaks],
    ...batasWali,
  ]);
  if (panjang) return gagal(panjang);

  const dasar = periksaPendaftaran("bimbel", m, sekarang);
  if (dasar.galat !== null) return gagal(dasar.galat);
  const d = dasar.data;
  if (!d.kota) return gagal("Kota wajib diisi.");
  if (hitungKarakter(d.alamat) < BATAS.alamatMin) return gagal(`Alamat minimal ${BATAS.alamatMin} karakter.`);

  const motivasi = normalTeksPanjang(typeof m.motivasi === "string" ? m.motivasi : "");
  const nMotivasi = hitungKarakter(motivasi);
  if (nMotivasi < BATAS.suratMotivasiMin) return gagal(`Surat motivasi minimal ${BATAS.suratMotivasiMin} karakter.`);
  if (nMotivasi > BATAS.suratMotivasiMaks) return gagal(`Surat motivasi maksimal ${BATAS.suratMotivasiMaks} karakter.`);

  let wali: DataPesertaBaru["wali"];
  if (anak) {
    if (!d.wali) return gagal("Nama orang tua atau wali wajib diisi untuk peserta di bawah 18 tahun.");
    const hubungan = teksRapi(mw.hubungan);
    if (!hubungan) return gagal("Hubungan dengan peserta wajib diisi.");
    wali = { nama: d.wali.nama, noHp: d.wali.noHp, hubungan };
  }

  const t = jawabanTambahan(m, ctx.pertanyaan ?? []);
  if (t.galat !== null) return gagal(t.galat);

  const data: DataPesertaBaru = {
    nama: d.nama,
    sekolah: d.sekolah,
    kelas: d.kelas,
    kota: d.kota,
    noHp: d.noHp,
    alamat: d.alamat,
    minat: d.minat,
    tanggalLahir: d.tanggalLahir as string,
    eligibleSnbp: d.eligibleSnbp as DataPesertaBaru["eligibleSnbp"],
    nomorSnbp: d.nomorSnbp ?? "",
    ...(wali ? { wali } : {}),
    motivasi,
    ...(t.tambahan ? { tambahan: t.tambahan } : {}),
    setuju: {
      data: true,
      rekaman: true,
      kontrak: true,
      versi: ctx.versiKebijakan,
      ...(anak ? { waliRekaman: true, waliFoto: true } : {}),
    },
  };
  return { data, galat: null };
}

function periksaStaf(m: Rekam, ctx: KonteksPeran, sekarang: Date): HasilPeriksaPeran {
  const gagal = (galat: string) => ({ data: null, galat }) as const;
  const s = rekam(m.setuju);

  if (s.versi !== ctx.versiKebijakan) return gagal(GALAT_VERSI);
  if (s.data !== true || s.rekaman !== true || typeof s.tampilTim !== "boolean") return gagal(GALAT_SETUJU);

  const panjang = periksaBatasPanjang([
    [m.nama, "Nama", BATAS.namaMaks],
    [m.alamat, "Alamat", BATAS.alamatMaks],
    [m.kota, "Kota", BATAS.kotaMaks],
    [m.kampus, "Kampus", 100],
    [m.jurusan, "Jurusan", 100],
  ]);
  if (panjang) return gagal(panjang);

  const nama = teksRapi(m.nama);
  if (!nama) return gagal("Nama wajib diisi.");
  const noHp = normalNoHp(m.noHp);
  if (!noHp) return gagal("Nomor HP tidak valid. Gunakan format 08xxxxxxxxxx.");
  const alamat = teksRapi(m.alamat);
  if (!alamat) return gagal("Alamat wajib diisi.");
  if (hitungKarakter(alamat) < BATAS.alamatMin) return gagal(`Alamat minimal ${BATAS.alamatMin} karakter.`);
  const kota = teksRapi(m.kota);
  if (!kota) return gagal("Kota wajib diisi.");
  const kampus = teksRapi(m.kampus);
  if (!kampus) return gagal("Kampus wajib diisi.");
  const jurusan = teksRapi(m.jurusan);
  if (!jurusan) return gagal("Jurusan wajib diisi.");

  const mentahAngkatan = typeof m.angkatan === "number" && Number.isInteger(m.angkatan) ? String(m.angkatan) : m.angkatan;
  const angkatan = typeof mentahAngkatan === "string" ? mentahAngkatan.trim() : "";
  if (!new RegExp(POLA.angkatan).test(angkatan)) return gagal("Angkatan tidak valid. Isi tahun empat digit.");
  const tahun = Number(angkatan);
  if (tahun < ANGKATAN_MIN || tahun > sekarang.getUTCFullYear()) return gagal("Angkatan tidak valid. Isi tahun empat digit.");

  const mapel = m.pilihanMapel;
  if (!Array.isArray(mapel) || mapel.length < BATAS.pilihanMapelMin || mapel.length > BATAS.pilihanMapelMaks) {
    return gagal(`Pilih ${BATAS.pilihanMapelMin} sampai ${BATAS.pilihanMapelMaks} mapel.`);
  }
  const tersedia = new Set(ctx.mapelIds);
  for (const x of mapel) {
    if (!idMapelValid(x) || !tersedia.has(x)) return gagal(GALAT_MAPEL_TIDAK_ADA);
  }
  if (new Set(mapel).size !== mapel.length) return gagal("Daftar memuat duplikat.");

  let pengalaman = "";
  if (m.pengalaman !== undefined && m.pengalaman !== null) {
    if (typeof m.pengalaman !== "string") return gagal("Pengalaman tidak valid.");
    pengalaman = normalTeksPanjang(m.pengalaman);
    if (hitungKarakter(pengalaman) > BATAS.pengalamanMaks) return gagal(terlaluPanjang("Pengalaman", BATAS.pengalamanMaks));
  }

  if (m.kesanggupan !== true) return gagal("Kesanggupan mengikuti program wajib dicentang.");

  const t = jawabanTambahan(m, ctx.pertanyaan ?? []);
  if (t.galat !== null) return gagal(t.galat);

  const data: DataStafBaru = {
    nama,
    noHp,
    alamat,
    kota,
    kampus,
    jurusan,
    angkatan,
    pilihanMapel: [...(mapel as string[])],
    ...(pengalaman ? { pengalaman } : {}),
    kesanggupan: true,
    ...(t.tambahan ? { tambahan: t.tambahan } : {}),
    setuju: { data: true, rekaman: true, tampilTim: s.tampilTim, versi: ctx.versiKebijakan },
  };
  return { data, galat: null };
}

/**
 * Validasi pendaftaran bimbel per peran. Keluaran sudah dinormalkan dan TIDAK memuat `setuju.pada` (diisi server).
 * Peserta membungkus `periksaPendaftaran('bimbel', ...)`; staf punya aturan sendiri. Urutan galat mengikuti
 * kontrak 8.1: persetujuan (versi kebijakan) lebih dulu, lalu data.
 */
export function periksaPendaftaranPeran(peran: Peran | string, masukan: unknown, ctx: KonteksPeran): HasilPeriksaPeran {
  if (!peranValid(peran)) return { data: null, galat: "Peran tidak dikenal." };
  const m = rekam(masukan);
  const sekarang = ctx.sekarang ?? new Date();
  return peran === "peserta" ? periksaPeserta(m, ctx, sekarang) : periksaStaf(m, ctx, sekarang);
}
