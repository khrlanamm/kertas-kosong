/**
 * Keputusan staf atas absen sebuah pertemuan: `buka`, `tutup`, dan `kodeAbsen` (kontrak bagian 3, 8.6, 9; A-35, A-63).
 * Modul MURNI: tanpa I/O dan tanpa jam global (waktu disuntik lewat `sekarangMs`; pembangkit acak lewat `acak`, bawaannya
 * `crypto.randomBytes`). Lapisan Firestore (`staf.ts` dan pengendali) membaca dokumen, memanggil fungsi di sini, lalu menulis
 * apa yang diputuskan.
 *
 * Urutan pemeriksaan sama untuk ketiganya: pemanggil (fasilitator slot atau admin) lebih dulu, lalu program (ada, bimbel,
 * aktif), lalu pertemuan (ada). Orang yang bukan staf selalu mendapat `permission-denied`, apa pun keadaan programnya.
 */
import { randomBytes } from "node:crypto";
import { absenTerbuka, jendelaBukaAbsen } from "../jadwal.js";
import { kodeBerjalan } from "../kodeJendela.js";
import { programAktif, type ProgramPeran } from "../peran.js";
import { ms } from "../program/umum.js";
import { BATAS, type AlasanAbsen, type KeluaranKodeAbsen } from "../skema.js";
import { PESAN_ABSEN, poinProgram, rahasiaSah, type Dok } from "./murni.js";

export type AksiStaf = "buka" | "tutup" | "kodeAbsen";

/** Pembangkit byte acak: bawaan `crypto.randomBytes`; tes menyuntik pembangkit palsu. */
export type PembangkitAcak = (jumlah: number) => Buffer;

/** Panjang rahasia per pembukaan: 32 byte (kontrak bagian 9). */
export const BYTE_RAHASIA = 32;

/**
 * Rahasia baru untuk satu pembukaan absen: 32 byte acak dalam heksadesimal (64 karakter, kontrak bagian 9). Sengaja TIDAK
 * diturunkan dari id program, id pertemuan, atau `bukaKe`: id itu mudah ditebak (`A_pu_1`), dan rahasia turunan membuat siapa
 * pun yang mengenalnya bisa menghitung token QR dan kode 6 digit tanpa hadir.
 */
export function kunciRahasiaBaru(acak: PembangkitAcak = randomBytes): string {
  const byte = acak(BYTE_RAHASIA);
  if (byte.length !== BYTE_RAHASIA) throw new RangeError(`Pembangkit acak harus mengembalikan ${BYTE_RAHASIA} byte.`);
  return byte.toString("hex");
}

/** Pesan untuk yang bukan fasilitator slot dan bukan admin. `buka` persis kontrak 8.6; dua lainnya mengikuti. */
export const PESAN_BUKAN_STAF: Readonly<Record<AksiStaf, string>> = {
  buka: "Hanya fasilitator kelas ini yang bisa membuka absensi.",
  tutup: "Hanya fasilitator kelas ini yang bisa menutup absensi.",
  kodeAbsen: "Hanya fasilitator kelas ini yang bisa menampilkan kode absensi.",
};

/** Sama dengan pesan `wajibBimbel` di program/umum.ts (diuji sama). */
export const PESAN_HANYA_BIMBEL = "Fitur ini hanya untuk program bimbel.";
export const PESAN_PROGRAM_TIDAK_ADA = "Program tidak ditemukan.";
export const PESAN_PERTEMUAN_TIDAK_ADA = "Pertemuan tidak ditemukan.";
export const PESAN_PERTEMUAN_BELUM_BERJADWAL = "Jadwal pertemuan belum diatur admin.";

export interface GalatStaf {
  kode: "permission-denied" | "not-found" | "failed-precondition";
  pesan: string;
  /** `details.alasan` bila galat ini termasuk alasan absen (`programTidakAktif`, `absenTutup`). */
  alasan?: AlasanAbsen;
}

export interface MasukanKonteksStaf {
  aksi: AksiStaf;
  admin: boolean;
  /** Uid pemanggil tercantum di `fasilitatorUid` slot pertemuan. */
  fasilitator: boolean;
  program: Dok | null;
  pertemuan: Dok | null;
  sekarangMs: number;
}

/** Pemanggil, program, dan pertemuan; null bila semuanya layak. */
export function periksaKonteksStaf(m: MasukanKonteksStaf): GalatStaf | null {
  if (!m.admin && !m.fasilitator) return { kode: "permission-denied", pesan: PESAN_BUKAN_STAF[m.aksi] };
  if (m.program === null) return { kode: "not-found", pesan: PESAN_PROGRAM_TIDAK_ADA };
  if (m.program.jenis !== "bimbel") return { kode: "failed-precondition", pesan: PESAN_HANYA_BIMBEL };
  if (!programAktif(m.program as unknown as ProgramPeran, m.sekarangMs)) {
    return { kode: "failed-precondition", pesan: PESAN_ABSEN.programTidakAktif, alasan: "programTidakAktif" };
  }
  if (m.pertemuan === null) return { kode: "not-found", pesan: PESAN_PERTEMUAN_TIDAK_ADA };
  return null;
}

const galatAbsenTutup: GalatStaf = { kode: "failed-precondition", pesan: PESAN_ABSEN.absenTutup, alasan: "absenTutup" };

// ---------------------------------------------------------------------------------------------
// buka
// ---------------------------------------------------------------------------------------------

export interface MasukanBuka {
  admin: boolean;
  fasilitator: boolean;
  program: Dok | null;
  pertemuan: Dok | null;
  rahasia: Dok | null;
  rotasi: boolean;
  sekarangMs: number;
}

export type KeputusanBuka =
  | { jenis: "tolak"; galat: GalatStaf }
  /** Sudah terbuka dan bukan rotasi: kembalikan keadaan sekarang tanpa memutar rahasia (aman klik ganda). */
  | { jenis: "kembalikan"; absenSampaiMs: number; bukaKe: number }
  /** Buat rahasia baru: `bukaKe` naik, `absenSampai = sekarang + poin.absenMenit`, periode di-snapshot dari `poin.kodeDetik`. */
  | { jenis: "buka"; bukaKe: number; absenSampaiMs: number; periodeDetik: number };

const bulatTakNegatif = (v: unknown): number => (typeof v === "number" && Number.isSafeInteger(v) && v >= 0 ? v : 0);

/**
 * `buka` (kontrak 8.6): pemanggil dan konteks, jadwal ada, jendela waktu (fasilitator [mulai-60 mnt, selesai+180 mnt],
 * kedua ujung inklusif; admin bebas jendela tetapi pertemuan tetap harus terjadwal), lalu terbuka-atau-baru.
 * "Sudah terbuka" berarti `absenDibuka`, sekarang < `absenSampai`, DAN rahasia sah untuk `bukaKe` pertemuan; bila rahasia
 * hilang atau tidak sinkron, dibuka ulang dengan rahasia baru (memulihkan keadaan rusak).
 */
export function putuskanBuka(m: MasukanBuka): KeputusanBuka {
  const galat = periksaKonteksStaf({ aksi: "buka", admin: m.admin, fasilitator: m.fasilitator, program: m.program, pertemuan: m.pertemuan, sekarangMs: m.sekarangMs });
  if (galat !== null) return { jenis: "tolak", galat };
  const program = m.program as Dok;
  const pertemuan = m.pertemuan as Dok;

  const jendela = jendelaBukaAbsen({ mulaiMs: ms(pertemuan.mulai), selesaiMs: ms(pertemuan.selesai) }, m.sekarangMs, m.admin);
  if (!jendela.boleh) {
    return { jenis: "tolak", galat: { kode: "failed-precondition", pesan: jendela.alasan ?? PESAN_PERTEMUAN_BELUM_BERJADWAL } };
  }

  const rahasia = rahasiaSah(m.rahasia, pertemuan);
  const sampai = ms(pertemuan.absenSampai);
  if (!m.rotasi && rahasia !== null && sampai !== null && absenTerbuka({ absenDibuka: pertemuan.absenDibuka === true, absenSampai: sampai }, m.sekarangMs)) {
    return { jenis: "kembalikan", absenSampaiMs: sampai, bukaKe: rahasia.bukaKe };
  }

  const poin = poinProgram(program);
  // Nomor baru selalu lebih besar dari yang pernah dipakai (pertemuan maupun rahasia), supaya `coba` lama tak terbawa.
  const bukaKe = Math.max(bulatTakNegatif(pertemuan.bukaKe), bulatTakNegatif(m.rahasia?.bukaKe)) + 1;
  return { jenis: "buka", bukaKe, absenSampaiMs: m.sekarangMs + poin.absenMenit * 60_000, periodeDetik: poin.kodeDetik };
}

// ---------------------------------------------------------------------------------------------
// tutup
// ---------------------------------------------------------------------------------------------

export interface MasukanTutup {
  admin: boolean;
  fasilitator: boolean;
  program: Dok | null;
  pertemuan: Dok | null;
  sekarangMs: number;
}

export type KeputusanTutup =
  | { jenis: "tolak"; galat: GalatStaf }
  /** Sudah tertutup (`absenDibuka` false): idempoten, tidak ada tulisan. */
  | { jenis: "sudahTutup" }
  /** `absenDibuka = false`, `absenSampai = sekarang` (tidak pernah memajukan `absenSampai` yang sudah lewat). */
  | { jenis: "tutup"; absenSampaiMs: number };

/**
 * `tutup` (kontrak 8.6): hanya fasilitator slot atau admin pada program bimbel aktif. Tidak mensyaratkan jadwal atau
 * jendela, supaya absen yang terlanjur terbuka selalu bisa ditutup. Menutup yang sudah tertutup idempoten.
 */
export function putuskanTutup(m: MasukanTutup): KeputusanTutup {
  const galat = periksaKonteksStaf({ aksi: "tutup", admin: m.admin, fasilitator: m.fasilitator, program: m.program, pertemuan: m.pertemuan, sekarangMs: m.sekarangMs });
  if (galat !== null) return { jenis: "tolak", galat };
  const pertemuan = m.pertemuan as Dok;
  if (pertemuan.absenDibuka !== true) return { jenis: "sudahTutup" };
  const lama = ms(pertemuan.absenSampai);
  return { jenis: "tutup", absenSampaiMs: lama === null ? m.sekarangMs : Math.min(m.sekarangMs, lama) };
}

// ---------------------------------------------------------------------------------------------
// kodeAbsen
// ---------------------------------------------------------------------------------------------

export interface MasukanKodeAbsen {
  admin: boolean;
  fasilitator: boolean;
  program: Dok | null;
  pertemuan: Dok | null;
  rahasia: Dok | null;
  sekarangMs: number;
}

export type HasilKodeAbsen = { jenis: "tolak"; galat: GalatStaf } | { jenis: "ok"; keluaran: KeluaranKodeAbsen };

/**
 * `kodeAbsen` (kontrak 8.6, A-35): absen harus terbuka sekarang (selain itu `absenTutup`) dan rahasia sah untuk `bukaKe`
 * pertemuan. Keluaran: jendela sekarang dan 5 berikutnya dengan periode snapshot. Rahasia tidak pernah ikut keluar.
 */
export function siapkanKodeAbsen(m: MasukanKodeAbsen, pertemuanId: string): HasilKodeAbsen {
  const galat = periksaKonteksStaf({ aksi: "kodeAbsen", admin: m.admin, fasilitator: m.fasilitator, program: m.program, pertemuan: m.pertemuan, sekarangMs: m.sekarangMs });
  if (galat !== null) return { jenis: "tolak", galat };
  const pertemuan = m.pertemuan as Dok;
  const sampai = ms(pertemuan.absenSampai);
  if (sampai === null || !absenTerbuka({ absenDibuka: pertemuan.absenDibuka === true, absenSampai: sampai }, m.sekarangMs)) {
    return { jenis: "tolak", galat: galatAbsenTutup };
  }
  const rahasia = rahasiaSah(m.rahasia, pertemuan);
  if (rahasia === null) return { jenis: "tolak", galat: galatAbsenTutup };
  const daftar = kodeBerjalan(rahasia.kunci, pertemuanId, rahasia.bukaKe, m.sekarangMs, rahasia.periodeDetik, BATAS.kodeBerlakuDepan + 1).map(
    ({ mulaiMs, berlakuSampaiMs, token, kode }) => ({ mulaiMs, berlakuSampaiMs, token, kode }),
  );
  return {
    jenis: "ok",
    keluaran: { sekarangMs: m.sekarangMs, periodeDetik: rahasia.periodeDetik, bukaKe: rahasia.bukaKe, absenSampaiMs: sampai, daftar },
  };
}
