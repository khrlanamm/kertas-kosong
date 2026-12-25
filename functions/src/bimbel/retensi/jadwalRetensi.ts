/**
 * Keputusan retensi program (kontrak bagian 3, 8.9, 12; amandemen A-08, A-77, A-219). Modul MURNI: tanpa Firebase dan
 * tanpa jam global; waktu sekarang selalu disuntik lewat `sekarangMs`.
 *
 * Aturan (bagian 8.9): untuk program BUKAN uji dengan tanggal akhir terisi dan status bukan `dihapus`,
 * (a) rekaman diturunkan bila sekarang >= akhir + 12 bulan dan `rekamanDiturunkan` kosong (bimbel saja);
 * (b) data peserta dihapus bila sekarang >= akhir + 24 bulan dan `dataDihapus` kosong (bimbel dan seminar).
 * Tautan Meet program bimbel dihapus begitu programnya berakhir (`meetJatuhTempo`).
 * Tanggal akhir bimbel adalah `berakhir`. Seminar tidak punya kolom itu: akhirnya yang paling akhir dari `tutup` (pendaftaran)
 * dan `absenSampai` (absen). Status `draf`, `terbit`, dan `selesai` sama-sama diproses: yang menentukan hanya tanggalnya. Draf yang
 * masih kosong dilewati pelaksananya (`jalankan.ts`, A-210), karena butuh bacaan database.
 * Angka bulan dari `RETENSI` di `skema.ts`.
 *
 * Bulan dihitung menurut kalender UTC (bukan WIB; selisihnya paling banyak 7 jam di batas hari). Hari yang tidak ada di
 * bulan tujuan dipangkas ke hari terakhir bulan itu (29 Feb + 12 bulan = 28 Feb), tidak melimpah ke bulan berikutnya;
 * jam dalam hari dipertahankan.
 */
import { programBerakhir, type ProgramPeran } from "../peran.js";
import { RETENSI } from "../skema.js";

/** Kolom dokumen program untuk `select()` pada query pelaksana: yang dibaca keputusan ini, dan penghitung untuk mengenali draf kosong. */
export const KOLOM_RETENSI = [
  "jenis",
  "uji",
  "status",
  "berakhir",
  "tutup",
  "absenSampai",
  "rekamanDiturunkan",
  "dataDihapus",
  "jumlahPendaftar",
  "jumlahTentor",
  "jumlahFasilitator",
] as const;

export interface MasukanRetensi {
  /** Isi dokumen program (boleh longgar atau rusak; tidak pernah melempar galat). */
  program: Readonly<Record<string, unknown>> | null | undefined;
  /** Jam sekarang dalam milidetik (disuntik; modul ini tidak membaca jam). */
  sekarangMs: number;
}

export interface TindakanRetensi {
  /** Butir (a): kosongkan semua `linkRekaman` dan isi `rekamanDiturunkan`. */
  turunkanRekaman: boolean;
  /** Butir (b): hapus data peserta menurut registri (kontrak 8.10) dan isi `dataDihapus`. */
  hapusDataPeserta: boolean;
  /** Hanya ada bila tidak ada tindakan sama sekali: alasan singkat (untuk log dan tes). */
  alasan?: string;
}

/** Milidetik dari Timestamp (objek ber-`toMillis`) atau angka terhingga; selain itu null. */
function waktuMs(v: unknown): number | null {
  try {
    if (typeof v === "number") return Number.isFinite(v) ? v : null;
    if (typeof v === "object" && v !== null && typeof (v as { toMillis?: unknown }).toMillis === "function") {
      const n: unknown = (v as { toMillis: () => unknown }).toMillis();
      return typeof n === "number" && Number.isFinite(n) ? n : null;
    }
  } catch {
    // dokumen rusak: dianggap tidak terisi
  }
  return null;
}

/** Penanda "terisi": bukan undefined dan bukan null (Timestamp yang ditulis server). */
function terisi(v: unknown): boolean {
  return v !== undefined && v !== null;
}

/**
 * Tambahkan `bulan` bulan kalender UTC ke `ms`. Hari dalam bulan dipangkas ke hari terakhir bulan tujuan (31 Jan + 1 bulan =
 * 28 atau 29 Feb; 29 Feb 2028 + 12 bulan = 28 Feb 2029), jam dalam hari tetap. `bulan` boleh negatif. NaN bila `ms` bukan
 * angka terhingga, `bulan` bukan bilangan bulat, atau hasilnya di luar jangkauan `Date`.
 */
export function tambahMsBulan(ms: number, bulan: number): number {
  if (!Number.isFinite(ms) || !Number.isInteger(bulan)) return Number.NaN;
  const hasil = new Date(ms);
  const hari = hasil.getUTCDate();
  // Hari ke-1 dulu: pindah bulan tidak boleh melimpah (31 Jan + 1 bulan bukan 3 Mar).
  hasil.setUTCDate(1);
  hasil.setUTCMonth(hasil.getUTCMonth() + bulan);
  const akhirBulan = new Date(hasil.getTime());
  akhirBulan.setUTCMonth(akhirBulan.getUTCMonth() + 1, 0);
  hasil.setUTCDate(Math.min(hari, akhirBulan.getUTCDate()));
  return hasil.getTime();
}

function tidakAda(alasan: string): TindakanRetensi {
  return { turunkanRekaman: false, hapusDataPeserta: false, alasan };
}

/** Akhir seminar: yang paling akhir dari `tutup` dan `absenSampai`; null bila keduanya kosong atau tidak sah. */
function akhirSeminar(program: Readonly<Record<string, unknown>>): number | null {
  const waktu = [waktuMs(program.tutup), waktuMs(program.absenSampai)].filter((w): w is number => w !== null);
  return waktu.length === 0 ? null : Math.max(...waktu);
}

/**
 * Apakah tautan Meet program ini sudah waktunya dihapus (kontrak bagian 8.9, A-219)? Ya begitu program bimbel berakhir menurut
 * bagian 1: status `selesai`, atau `berakhir` sudah lewat. Program uji dan program yang sedang dihapus tidak. Seminar tidak
 * punya tautan Meet. Tidak pernah melempar galat, juga untuk dokumen rusak.
 */
export function meetJatuhTempo({ program, sekarangMs }: MasukanRetensi): boolean {
  if (program?.jenis !== "bimbel" || program.uji === true || program.status === "dihapus") return false;
  return programBerakhir({ status: program.status, berakhir: waktuMs(program.berakhir) } as ProgramPeran, sekarangMs);
}

/**
 * Tindakan retensi untuk satu program pada waktu `sekarangMs` (kontrak bagian 8.9). Tidak membaca jam global dan tidak pernah
 * melempar galat, juga untuk dokumen rusak (yang rusak dianggap tidak memenuhi syarat dan mendapat `alasan`).
 */
export function tentukanTindakanRetensi({ program, sekarangMs }: MasukanRetensi): TindakanRetensi {
  const bimbel = program?.jenis === "bimbel";
  if (program === null || program === undefined || (!bimbel && program.jenis !== "seminar")) return tidakAda("bukan program bimbel atau seminar");
  if (program.uji === true) return tidakAda("program uji");
  if (program.status === "dihapus") return tidakAda("program sedang dihapus");
  const akhir = bimbel ? waktuMs(program.berakhir) : akhirSeminar(program);
  const tanpaAkhir = bimbel ? "berakhir kosong atau tidak sah" : "tanpa tanggal akhir";
  if (akhir === null) return tidakAda(tanpaAkhir);
  if (!Number.isFinite(sekarangMs)) return tidakAda("waktu sekarang tidak sah");

  const batasRekaman = tambahMsBulan(akhir, RETENSI.rekamanBulan);
  const batasData = tambahMsBulan(akhir, RETENSI.dataPesertaBulan);
  if (!Number.isFinite(batasRekaman) || !Number.isFinite(batasData)) return tidakAda(tanpaAkhir);

  const turunkanRekaman = bimbel && sekarangMs >= batasRekaman && !terisi(program.rekamanDiturunkan);
  const hapusDataPeserta = sekarangMs >= batasData && !terisi(program.dataDihapus);
  if (turunkanRekaman || hapusDataPeserta) return { turunkanRekaman, hapusDataPeserta };
  // Tidak ada yang jatuh tempo: yang tersisa belum waktunya, atau semuanya sudah dilaksanakan.
  return tidakAda(sekarangMs < batasData ? "belum waktunya" : "sudah dilaksanakan");
}
