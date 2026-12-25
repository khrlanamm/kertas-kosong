/**
 * Sertifikat terverifikasi: bagian murni (kontrak bagian 4.20 sampai 4.22 dan 8.13, A-149 sampai A-155). Tanpa Firebase, tanpa
 * jam, tanpa keacakan sendiri: byte acak dan waktu disuntikkan pemanggil, supaya semuanya bisa diuji di
 * test/unit/sertifikat-murni.test.mjs.
 */
import { anggotaDariPendaftar, msDari, peranPendaftar, sasaranCocok, sasaranDari, type Anggota } from "../kabar/murni.js";
import {
  ALFABET_KODE_SERTIFIKAT,
  BATAS,
  kodeSertifikatValid,
  tanggalWibValid,
  URL_VERIFIKASI_SERTIFIKAT,
  type AlasanLewatSertifikat,
  type AlasanSertifikat,
  type CalonSertifikat,
  type JenisProgram,
  type Peran,
} from "../skema.js";

// ---------------------------------------------------------------------------------------------
// Pesan galat (dikutip kontrak bagian 8.13; portal menampilkannya apa adanya)
// ---------------------------------------------------------------------------------------------

export const GALAT_SERTIFIKAT_TIDAK_ADA = "Sertifikat tidak ditemukan.";
export const GALAT_DICABUT = "Sertifikat ini sudah dicabut.";
export const GALAT_BELUM_TERBUKA = "Sertifikat belum bisa dibuka. Tunggu kabar dari panitia.";
export const GALAT_BELUM_ADA_BERKAS = "Berkas sertifikat belum tersedia. Tunggu kabar dari panitia.";
export const GALAT_SURVEI = "Isi survei dulu untuk membuka sertifikat.";
export const GALAT_UBAH_DICABUT = "Sertifikat yang sudah dicabut tidak bisa diubah.";
export const GALAT_NOMOR_DIPAKAI = "Nomor sudah dipakai sertifikat lain di program ini.";
export const GALAT_PROGRAM_DRAF = "Sertifikat hanya untuk program yang sudah terbit.";
export const GALAT_PROGRAM_DIHAPUS = "Program sedang dihapus.";
// Sertifikat tambahan (A-157).
export const GALAT_AKUN_TIDAK_ADA = "Akun portal tidak ditemukan.";
export const GALAT_HAPUS_BUKAN_TAMBAHAN = "Hanya sertifikat tambahan yang bisa dihapus. Sertifikat anggota dicabut.";
export const GALAT_SAMBUNG_BUKAN_TAMBAHAN = "Hanya sertifikat tambahan yang bisa disambungkan ke akun.";

/** Galat keputusan `sertifikatBuka` sebelum menjadi `HttpsError` (`details.alasan`, plus `kabar` untuk `survei`). */
export interface GalatBuka {
  kode: "permission-denied" | "failed-precondition";
  pesan: string;
  alasan?: AlasanSertifikat;
}

// ---------------------------------------------------------------------------------------------
// Kode
// ---------------------------------------------------------------------------------------------

/** Byte acak minimal untuk satu kode (12 x 5 bit = 60 bit dari 64 bit). */
export const BYTE_KODE = 8;

/** Kode 12 karakter Crockford base32 dari `BYTE_KODE` byte acak (bit teratas lebih dulu; 4 bit terakhir dibuang). */
export function buatKode(byte: Uint8Array): string {
  if (byte.length < BYTE_KODE) throw new Error(`buatKode butuh ${BYTE_KODE} byte`);
  const panjang = BATAS.sertifikatKodePanjang;
  let simpan = 0;
  let jumlahBit = 0;
  let hasil = "";
  for (const b of byte.subarray(0, BYTE_KODE)) {
    simpan = ((simpan << 8) | b) & 0xffff;
    jumlahBit += 8;
    while (jumlahBit >= 5 && hasil.length < panjang) {
      jumlahBit -= 5;
      hasil += ALFABET_KODE_SERTIFIKAT[(simpan >> jumlahBit) & 31];
    }
  }
  return hasil;
}

/**
 * Normalkan kode yang diketik atau dipindai: huruf besar, tanpa spasi dan strip, O menjadi 0, I dan L menjadi 1. Null bila
 * hasilnya bukan kode sah (U dan karakter lain tidak dipetakan).
 */
export function normalkanKode(v: unknown): string | null {
  if (typeof v !== "string" || v.length > 64) return null;
  const k = v
    .toUpperCase()
    .replace(/[\s-]/g, "")
    .replace(/O/g, "0")
    .replace(/[IL]/g, "1");
  return kodeSertifikatValid(k) ? k : null;
}

/** Kode tampil `XXXX-XXXX-XXXX`. */
export function formatKode(kode: string): string {
  return `${kode.slice(0, 4)}-${kode.slice(4, 8)}-${kode.slice(8, 12)}`;
}

/** URL verifikasi publik untuk QR sertifikat. */
export function urlVerifikasi(kode: string): string {
  return `${URL_VERIFIKASI_SERTIFIKAT}${formatKode(kode)}`;
}

// ---------------------------------------------------------------------------------------------
// Periode program
// ---------------------------------------------------------------------------------------------

const NAMA_BULAN = ["Januari", "Februari", "Maret", "April", "Mei", "Juni", "Juli", "Agustus", "September", "Oktober", "November", "Desember"];

/** `2027-02-01` -> `1 Februari 2027`. */
export function tanggalPanjang(tanggal: string): string {
  const [t, b, h] = tanggal.split("-").map(Number) as [number, number, number];
  return `${h} ${NAMA_BULAN[b - 1]} ${t}`;
}

/**
 * Periode yang dicetak di sertifikat dan halaman verifikasi. Bimbel: `mulai` fase pertama sampai `selesai` fase terakhir
 * (`1 Februari 2027 sampai 30 April 2027`; satu tanggal bila sama). Seminar: `waktuAcara` (dipangkas). Kosong bila tidak ada.
 */
export function periodeProgram(program: Record<string, unknown>): string {
  if (program.jenis === "seminar") {
    const w = typeof program.waktuAcara === "string" ? program.waktuAcara.trim() : "";
    return w.slice(0, BATAS.sertifikatPeriodeMaks);
  }
  const fase = Array.isArray(program.fase) ? program.fase : [];
  const awal = (fase[0] as Record<string, unknown> | undefined)?.mulai;
  const akhir = (fase[fase.length - 1] as Record<string, unknown> | undefined)?.selesai;
  if (!tanggalWibValid(awal) || !tanggalWibValid(akhir)) return "";
  return awal === akhir ? tanggalPanjang(awal) : `${tanggalPanjang(awal)} sampai ${tanggalPanjang(akhir)}`;
}

// ---------------------------------------------------------------------------------------------
// Calon dan rencana siapkan
// ---------------------------------------------------------------------------------------------

/** Sertifikat yang sudah ada di satu program (bacaan ringkas). */
export interface SertifikatAda {
  kode: string;
  uid: string;
  nomor: string;
  status: string;
  /** Sertifikat tambahan (A-156): tidak dihitung sebagai sertifikat anggota uid-nya. */
  tambahan?: boolean;
}

/** Pendaftar seminar sudah hadir (`pendaftar.hadir` berupa objek). */
export function sudahHadirSeminar(pendaftar: Record<string, unknown> | undefined): boolean {
  return typeof pendaftar?.hadir === "object" && pendaftar.hadir !== null;
}

/**
 * Kode sertifikat anggota AKTIF per uid. Sertifikat tambahan dilewati (A-156): akun yang disambungkan ke sertifikat tambahan
 * tetap bisa menerima sertifikat anggota di program yang sama.
 */
export function aktifPerUid(ada: readonly SertifikatAda[]): Map<string, string> {
  const peta = new Map<string, string>();
  for (const s of ada) if (s.status === "aktif" && s.tambahan !== true && s.uid !== "" && !peta.has(s.uid)) peta.set(s.uid, s.kode);
  return peta;
}

const URUT_PERAN: Record<Peran, number> = { peserta: 0, tentor: 1, fasilitator: 2 };

/**
 * Daftar calon penerima dari pendaftar diterima. Bimbel: semua peran layak; `hadir` peserta dari `skor.hadir` (0 bila belum
 * ada skor), tentor dan fasilitator null. Seminar: layak bila sudah hadir; `hadir` 1 atau 0. Urut peran, kelas, nama.
 */
export function daftarCalon(
  jenis: JenisProgram,
  pendaftar: readonly { uid: string; data: Record<string, unknown>; nama: string }[],
  hadirSkor: ReadonlyMap<string, number>,
  ada: readonly SertifikatAda[],
): CalonSertifikat[] {
  const aktif = aktifPerUid(ada);
  const hasil: CalonSertifikat[] = [];
  for (const p of pendaftar) {
    const anggota = anggotaDariPendaftar(p.data);
    if (anggota === null) continue;
    const seminar = jenis === "seminar";
    const hadirSeminar = sudahHadirSeminar(p.data);
    hasil.push({
      uid: p.uid,
      nama: p.nama,
      peran: anggota.peran,
      kelas: anggota.kelas,
      hadir: seminar ? (hadirSeminar ? 1 : 0) : anggota.peran === "peserta" ? (hadirSkor.get(p.uid) ?? 0) : null,
      layak: seminar ? hadirSeminar : true,
      sertifikatKode: aktif.get(p.uid) ?? null,
    });
  }
  hasil.sort(
    (a, b) =>
      URUT_PERAN[a.peran] - URUT_PERAN[b.peran] ||
      (a.kelas ?? "").localeCompare(b.kelas ?? "") ||
      a.nama.localeCompare(b.nama, "id") ||
      (a.uid < b.uid ? -1 : a.uid > b.uid ? 1 : 0),
  );
  return hasil;
}

export interface ButirSiapkan {
  uid: string;
  nomor: string;
  nama: string;
  peranLabel: string;
  keterangan: string;
}

export interface RencanaSiapkan {
  /** Butir yang dibuat, dengan peran dan kelas dari pendaftaran. */
  buat: (ButirSiapkan & { peran: Peran; kelas: string | null })[];
  dilewati: { uid: string; alasan: AlasanLewatSertifikat }[];
}

/**
 * Putuskan per butir: pendaftar harus diterima (`bukanAnggota`), seminar harus sudah hadir (`belumHadir`), belum punya
 * sertifikat aktif di program ini (`sudahAda`), dan nomornya belum dipakai sertifikat mana pun di program ini, termasuk yang
 * dicabut (`nomorDipakai`). Butir dinilai berurutan; nomor ganda di dalam satu daftar ditolak skema masukan.
 */
export function rencanaSiapkan(
  jenis: JenisProgram,
  daftar: readonly ButirSiapkan[],
  pendaftar: ReadonlyMap<string, Record<string, unknown> | undefined>,
  ada: readonly SertifikatAda[],
): RencanaSiapkan {
  const aktif = aktifPerUid(ada);
  const nomorDipakai = new Set(ada.map((s) => s.nomor));
  const hasil: RencanaSiapkan = { buat: [], dilewati: [] };
  for (const b of daftar) {
    const data = pendaftar.get(b.uid);
    const anggota = anggotaDariPendaftar(data);
    let alasan: AlasanLewatSertifikat | null = null;
    if (anggota === null) alasan = "bukanAnggota";
    else if (jenis === "seminar" && !sudahHadirSeminar(data)) alasan = "belumHadir";
    else if (aktif.has(b.uid)) alasan = "sudahAda";
    else if (nomorDipakai.has(b.nomor)) alasan = "nomorDipakai";
    if (alasan !== null || anggota === null) {
      hasil.dilewati.push({ uid: b.uid, alasan: alasan ?? "bukanAnggota" });
      continue;
    }
    nomorDipakai.add(b.nomor);
    hasil.buat.push({ ...b, peran: anggota.peran, kelas: anggota.kelas });
  }
  return hasil;
}

// ---------------------------------------------------------------------------------------------
// Dokumen
// ---------------------------------------------------------------------------------------------

/** Kolom `verifikasi/{kode}` dari data sertifikat (tanpa uid dan tanpa alasan pencabutan). */
export function dataVerifikasi(s: Record<string, unknown>): Record<string, unknown> {
  return {
    nomor: s.nomor,
    nama: s.nama,
    peranLabel: s.peranLabel,
    judulProgram: s.judulProgram,
    periode: s.periode,
    keterangan: s.keterangan,
    terbit: s.terbit,
    status: s.status,
    dicabutPada: s.dicabutPada ?? null,
  };
}

/**
 * Keadaan program untuk membuat sertifikat (siapkan dan tambahan): galat bila sedang dihapus atau masih draf; program
 * `selesai` boleh.
 */
export function galatProgramSertifikat(program: Record<string, unknown>): string | null {
  if (program.status === "dihapus") return GALAT_PROGRAM_DIHAPUS;
  if (program.status === "draf") return GALAT_PROGRAM_DRAF;
  return null;
}

/**
 * Rencana `sertifikatTambahan` (A-157): nomor belum dipakai sertifikat mana pun di program ini (termasuk yang dicabut dan
 * sertifikat anggota). Null bila boleh dibuat.
 */
export function galatNomorTambahan(nomor: string, ada: readonly SertifikatAda[]): string | null {
  return ada.some((s) => s.nomor === nomor) ? GALAT_NOMOR_DIPAKAI : null;
}

/** Isi dokumen `sertifikat` tambahan (tanpa stempel waktu; pemanggil menambah `dibuat`, `diperbarui`, `persetujuanTampil`). */
export function isiSertifikatTambahan(
  m: { programId: string; terbit: string; nomor: string; nama: string; peranLabel: string; keterangan: string; uid: string | null },
  program: Record<string, unknown>,
): Record<string, unknown> {
  return {
    uid: m.uid,
    programId: m.programId,
    judulProgram: judulUntukSertifikat(program.judul),
    periode: periodeProgram(program),
    terbit: m.terbit,
    peran: null,
    kelas: null,
    nama: m.nama,
    nomor: m.nomor,
    peranLabel: m.peranLabel,
    keterangan: m.keterangan,
    status: "aktif",
    alasanCabut: null,
    dicabutPada: null,
    adaBerkas: false,
    syaratTerpenuhi: null,
    tambahan: true,
  };
}

/** Judul program untuk sertifikat: dipangkas ke batas; cadangan bila kosong. */
export function judulUntukSertifikat(judul: unknown): string {
  const j = typeof judul === "string" ? judul.trim().slice(0, BATAS.judulProgramMaks) : "";
  return j === "" ? "Program" : j;
}

// ---------------------------------------------------------------------------------------------
// Gerbang buka
// ---------------------------------------------------------------------------------------------

/**
 * Pemeriksaan `sertifikatBuka` sebelum gerbang survei, berurutan: pemilik (selain pemilik dan kode yang tidak ada
 * mendapat galat yang SAMA, supaya keberadaan kode orang lain tidak bocor), dicabut, sakelar program, tautan berkas.
 * `program` null = program sudah dihapus atau sedang dihapus: dianggap terbuka (sertifikat program asli tetap ada).
 */
export function periksaBuka(
  uid: string,
  sertifikat: Record<string, unknown> | null,
  program: Record<string, unknown> | null,
  adaBerkas: boolean,
): GalatBuka | null {
  if (sertifikat === null || sertifikat.uid !== uid) return { kode: "permission-denied", pesan: GALAT_SERTIFIKAT_TIDAK_ADA };
  if (sertifikat.status !== "aktif") return { kode: "failed-precondition", pesan: GALAT_DICABUT, alasan: "dicabut" };
  if (!programTerbuka(program)) return { kode: "failed-precondition", pesan: GALAT_BELUM_TERBUKA, alasan: "belumTerbuka" };
  if (!adaBerkas) return { kode: "failed-precondition", pesan: GALAT_BELUM_ADA_BERKAS, alasan: "belumAdaBerkas" };
  return null;
}

/** Program yang tidak ada atau sedang dihapus dianggap terbuka; selain itu `program.sertifikat.terbuka === true`. */
export function programTerbuka(program: Record<string, unknown> | null): boolean {
  if (program === null || program.status === "dihapus") return true;
  const p = program.sertifikat;
  return typeof p === "object" && p !== null && (p as Record<string, unknown>).terbuka === true;
}

/**
 * Gerbang survei dilewati: sertifikat tambahan (A-156; survei hanya untuk anggota), sudah pernah lolos (lengket), program
 * tidak ada atau sedang dihapus, atau data peserta sudah dihapus.
 */
export function surveiDilewati(sertifikat: Record<string, unknown>, program: Record<string, unknown> | null): boolean {
  if (sertifikat.tambahan === true) return true;
  if (msDari(sertifikat.syaratTerpenuhi) !== null) return true;
  if (program === null || program.status === "dihapus") return true;
  return msDari(program.dataDihapus) !== null;
}

/** Anggota untuk sasaran survei: pendaftaran yang sekarang, atau peran dan kelas yang disalin ke sertifikat. */
export function anggotaSertifikat(pendaftar: Record<string, unknown> | undefined, sertifikat: Record<string, unknown>): Anggota {
  const sekarang = anggotaDariPendaftar(pendaftar);
  if (sekarang !== null) return sekarang;
  const peran = peranPendaftar(sertifikat.peran) ?? "peserta";
  return { peran, kelas: peran === "peserta" && typeof sertifikat.kelas === "string" ? sertifikat.kelas : null };
}

/**
 * Id kabar formulir yang menjadi syarat sertifikat orang ini: terbit, berjenis formulir dengan `syaratSertifikat`, sudah
 * mulai, dan sasarannya mencakup anggota. Formulir yang sudah ditutup tetap dihitung (admin membukanya lagi bila perlu).
 */
export function kabarSyarat(
  kabar: readonly { id: string; data: Record<string, unknown> }[],
  anggota: Anggota,
  sekarangMs: number,
): string[] {
  const hasil: string[] = [];
  for (const { id, data } of kabar) {
    if (data.status !== "terbit" || data.jenis !== "formulir") continue;
    const f = data.formulir;
    if (typeof f !== "object" || f === null || (f as Record<string, unknown>).syaratSertifikat !== true) continue;
    const mulai = msDari(data.mulai);
    if (mulai === null || mulai > sekarangMs) continue;
    if (!sasaranCocok(sasaranDari(data.sasaran), anggota)) continue;
    hasil.push(id);
  }
  return hasil.sort();
}
