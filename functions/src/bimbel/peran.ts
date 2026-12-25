/**
 * Peran dalam satu program bimbel (kontrak bagian 1, 4.1, 8.1). Modul MURNI: tanpa Firebase dan tanpa jam global;
 * waktu selalu disuntik lewat parameter `sekarangMs`.
 *
 * - `programAktif` / `programBerakhir`: definisi persis bagian 1.
 * - `konfigPeran`: aturan pendaftaran per peran (peserta dari kolom tingkat atas, staf dari `pendaftaran.{peran}`).
 * - `jendelaDaftar`: sebelum buka, buka, atau tutup.
 * - `putusanKunci`: keputusan atas kunci unik `keanggotaan/{uid}` saat mendaftar.
 */
import { ENUM, type Jenjang, type PertanyaanPendaftaran, type Peran, type Seleksi, type Stempel } from "./skema.js";

/** Nama penghitung di dokumen program untuk tiap peran. */
export type Penghitung = "jumlahPendaftar" | "jumlahTentor" | "jumlahFasilitator";

/** Bentuk longgar waktu di dokumen program: Timestamp (`toMillis`) atau milidetik. */
type WaktuLonggar = Stempel | number | null | undefined;

/** Bagian dokumen program yang dibaca modul ini. Semua kolom boleh hilang (dokumen lama). */
export interface ProgramPeran {
  status?: string;
  berakhir?: WaktuLonggar;
  buka?: WaktuLonggar;
  tutup?: WaktuLonggar;
  kuota?: number | null;
  seleksi?: string;
  pendaftaran?: {
    peserta?: { pertanyaan?: readonly PertanyaanPendaftaran[]; jenjang?: readonly Jenjang[] } | null;
    tentor?: KonfigStafLonggar | null;
    fasilitator?: KonfigStafLonggar | null;
  } | null;
}

interface KonfigStafLonggar {
  buka?: WaktuLonggar;
  tutup?: WaktuLonggar;
  kuota?: number | null;
  pertanyaan?: readonly PertanyaanPendaftaran[];
  jenjang?: readonly Jenjang[];
}

export interface KonfigPeran {
  /** Milidetik buka pendaftaran; null bila belum diatur atau peran ditutup. */
  bukaMs: number | null;
  /** Milidetik tutup pendaftaran; null bila belum diatur atau peran ditutup. */
  tutupMs: number | null;
  /** Kuota apa adanya dari dokumen (bilangan terhingga atau null). Pemanggil yang menegakkan 1..300. */
  kuota: number | null;
  seleksi: Seleksi;
  penghitung: Penghitung;
  pertanyaan: PertanyaanPendaftaran[];
  /** Jenjang yang boleh mendaftar (A-164). Kosong berarti tertutup. */
  jenjang: Jenjang[];
}

export type JendelaDaftar = "belum" | "buka" | "tutup";

/** Keanggotaan lama yang dibaca transaksi; `program` null bila dokumen programnya sudah hilang. */
export interface KeanggotaanLama {
  programId: string;
  program: ProgramPeran | null | undefined;
}

export type Putusan = "buat" | "timpa" | "sama" | "tolak";

export interface HasilPutusanKunci {
  aksi: Putusan;
  /** Hanya untuk `tolak`: id program lain yang masih mengunci orang itu. */
  programTerkunci?: string;
}

const PENGHITUNG: Readonly<Record<Peran, Penghitung>> = {
  peserta: "jumlahPendaftar",
  tentor: "jumlahTentor",
  fasilitator: "jumlahFasilitator",
};

function ms(v: WaktuLonggar): number | null {
  if (typeof v === "number") return Number.isFinite(v) ? v : null;
  if (v !== null && typeof v === "object" && typeof v.toMillis === "function") {
    const n = v.toMillis();
    return Number.isFinite(n) ? n : null;
  }
  return null;
}

function kuotaAman(v: unknown): number | null {
  return typeof v === "number" && Number.isFinite(v) ? v : null;
}

function pertanyaanAman(v: unknown): PertanyaanPendaftaran[] {
  return Array.isArray(v) ? (v as PertanyaanPendaftaran[]) : [];
}

function jenjangAman(v: unknown): Jenjang[] {
  return Array.isArray(v) ? (v.filter((x) => (ENUM.jenjang as readonly unknown[]).includes(x)) as Jenjang[]) : [];
}

/** Peran sah: tepat salah satu dari `peserta`, `tentor`, `fasilitator`. */
export function peranValid(v: unknown): v is Peran {
  return typeof v === "string" && (ENUM.peran as readonly string[]).includes(v);
}

/** Program berakhir: `status == 'selesai'` ATAU (`berakhir` terisi dan sekarang >= `berakhir`). Program kosong dianggap belum berakhir. */
export function programBerakhir(p: ProgramPeran | null | undefined, sekarangMs: number): boolean {
  if (!p) return false;
  if (p.status === "selesai") return true;
  const akhir = ms(p.berakhir);
  return akhir !== null && sekarangMs >= akhir;
}

/** Program aktif: bukan berakhir dan status bukan `dihapus`. Program kosong (hilang) tidak aktif. */
export function programAktif(p: ProgramPeran | null | undefined, sekarangMs: number): boolean {
  if (!p) return false;
  if (p.status === "dihapus") return false;
  return !programBerakhir(p, sekarangMs);
}

/**
 * Data pesertanya sudah dihapus (`dataDihapus` terisi): program tinggal arsip, tidak bisa dibuka lagi dan tidak menerima
 * pendaftar (A-209). Retensi tidak kembali ke program ini, jadi data pendaftar baru tidak akan pernah terhapus otomatis.
 */
export function programArsip(p: { dataDihapus?: unknown }): boolean {
  return p.dataDihapus !== undefined && p.dataDihapus !== null;
}

/**
 * Aturan pendaftaran satu peran. Peserta membaca kolom tingkat atas; staf membaca `pendaftaran.{peran}`.
 * Dokumen lama tanpa `pendaftaran`: peserta saja, staf tertutup (buka, tutup, kuota null).
 */
export function konfigPeran(program: ProgramPeran | null | undefined, peran: Peran): KonfigPeran {
  const penghitung = PENGHITUNG[peran];
  const p = program ?? {};
  if (peran === "peserta") {
    return {
      bukaMs: ms(p.buka),
      tutupMs: ms(p.tutup),
      kuota: kuotaAman(p.kuota),
      seleksi: p.seleksi === "otomatis" ? "otomatis" : "manual",
      penghitung,
      pertanyaan: pertanyaanAman(p.pendaftaran?.peserta?.pertanyaan),
      jenjang: jenjangAman(p.pendaftaran?.peserta?.jenjang),
    };
  }
  // Staf: seleksi selalu manual. Tanpa konfigurasi (dokumen lama) pendaftaran staf tertutup.
  const k = p.pendaftaran?.[peran];
  if (!k || typeof k !== "object") {
    return { bukaMs: null, tutupMs: null, kuota: null, seleksi: "manual", penghitung, pertanyaan: [], jenjang: [] };
  }
  return {
    bukaMs: ms(k.buka),
    tutupMs: ms(k.tutup),
    kuota: kuotaAman(k.kuota),
    seleksi: "manual",
    penghitung,
    pertanyaan: pertanyaanAman(k.pertanyaan),
    jenjang: jenjangAman(k.jenjang),
  };
}

/**
 * Posisi `sekarangMs` terhadap jendela [buka, tutup). Null-aman dan condong menutup: konfigurasi kosong,
 * `buka` atau `tutup` null, atau waktu tak terhingga memberi `tutup`.
 */
export function jendelaDaftar(konfig: Pick<KonfigPeran, "bukaMs" | "tutupMs"> | null | undefined, sekarangMs: number): JendelaDaftar {
  if (!konfig || !Number.isFinite(sekarangMs)) return "tutup";
  const { bukaMs, tutupMs } = konfig;
  if (typeof bukaMs !== "number" || typeof tutupMs !== "number") return "tutup";
  if (!Number.isFinite(bukaMs) || !Number.isFinite(tutupMs)) return "tutup";
  if (sekarangMs < bukaMs) return "belum";
  if (sekarangMs >= tutupMs) return "tutup";
  return "buka";
}

/**
 * Keputusan kunci `keanggotaan/{uid}` untuk pendaftaran ke `programBaru`:
 * - tanpa keanggotaan lama: `buat`;
 * - keanggotaan lama menunjuk program yang sama: `sama`;
 * - program lama hilang, berakhir, atau dihapus: `timpa`;
 * - program lama LAIN yang masih aktif (termasuk `draf`): `tolak` (dengan `programTerkunci`).
 * `programBaru` boleh berupa id atau objek ber-`programId`.
 */
export function putusanKunci(p: {
  programBaru: string | { programId: string };
  lama: KeanggotaanLama | null | undefined;
  sekarangMs: number;
}): HasilPutusanKunci {
  const { lama, sekarangMs } = p;
  if (!lama) return { aksi: "buat" };
  const idBaru = typeof p.programBaru === "string" ? p.programBaru : p.programBaru.programId;
  if (lama.programId === idBaru) return { aksi: "sama" };
  if (!lama.program) return { aksi: "timpa" };
  if (programAktif(lama.program, sekarangMs)) return { aksi: "tolak", programTerkunci: lama.programId };
  return { aksi: "timpa" };
}
