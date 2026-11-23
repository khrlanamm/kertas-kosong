// Batas percobaan kode 6 digit (kontrak bagian 3 dan 4.13). Modul MURNI: jam disuntik lewat `sekarangMs`.
//
// Hanya kegagalan KODE 6 digit yang dihitung (`catatKodeSalah`); token QR salah atau kedaluwarsa tidak dicatat.
// Penghitung milik satu pembukaan absen: bila `bukaKe` berbeda dari yang tersimpan, semua dianggap nol (reset implisit).
import { BATAS } from "./skema.js";

export interface KeadaanCoba {
  bukaKe: number;
  gagalBeruntun: number;
  totalTebakan: number;
  jumlahKunci: number;
  /** Akhir kunci sementara (ms epoch, eksklusif), atau null. */
  sampaiMs: number | null;
}

export type AlasanTolak = "terkunci" | "terlaluBanyak";

export interface KeputusanCoba {
  izin: boolean;
  alasan?: AlasanTolak;
  /** Hanya untuk `terkunci`: sisa kunci sementara dibulatkan ke atas. Kosong untuk `terlaluBanyak` (tak ada batas waktu). */
  sisaDetik?: number;
  /** Keadaan yang sudah dinormalkan untuk `bukaKe` sekarang. */
  keadaan: KeadaanCoba;
}

export function keadaanNol(bukaKe: number): KeadaanCoba {
  return { bukaKe, gagalBeruntun: 0, totalTebakan: 0, jumlahKunci: 0, sampaiMs: null };
}

/** Bilangan bulat tak negatif; nilai rusak (NaN, negatif, pecahan, bukan angka) dianggap nol. */
function cacah(v: unknown): number {
  return typeof v === "number" && Number.isSafeInteger(v) && v > 0 ? v : 0;
}

/** Keadaan untuk `bukaKeSekarang`: nol bila belum ada atau milik pembukaan lain. */
function normalkan(keadaan: KeadaanCoba | null | undefined, bukaKeSekarang: number): KeadaanCoba {
  if (!keadaan || keadaan.bukaKe !== bukaKeSekarang) return keadaanNol(bukaKeSekarang);
  const sampai = keadaan.sampaiMs;
  return {
    bukaKe: bukaKeSekarang,
    gagalBeruntun: cacah(keadaan.gagalBeruntun),
    totalTebakan: cacah(keadaan.totalTebakan),
    jumlahKunci: cacah(keadaan.jumlahKunci),
    sampaiMs: typeof sampai === "number" && Number.isFinite(sampai) ? sampai : null,
  };
}

/**
 * Apakah percobaan kode boleh diperiksa sekarang. `terlaluBanyak` (menetap sampai absen dibuka ulang atau admin
 * mereset) didahulukan daripada `terkunci` (sementara).
 */
export function putuskan(
  keadaan: KeadaanCoba | null | undefined,
  bukaKeSekarang: number,
  sekarangMs: number,
): KeputusanCoba {
  const k = normalkan(keadaan, bukaKeSekarang);
  if (k.totalTebakan >= BATAS.kodeTebakanMaks || k.jumlahKunci >= BATAS.kodeJumlahKunciMenetap) {
    return { izin: false, alasan: "terlaluBanyak", keadaan: k };
  }
  if (k.sampaiMs !== null && k.sampaiMs > sekarangMs) {
    return { izin: false, alasan: "terkunci", sisaDetik: Math.ceil((k.sampaiMs - sekarangMs) / 1000), keadaan: k };
  }
  return { izin: true, keadaan: k };
}

/** Catat satu kode 6 digit yang salah. Pemanggil sudah memastikan `putuskan(...).izin`. */
export function catatKodeSalah(
  keadaan: KeadaanCoba | null | undefined,
  bukaKeSekarang: number,
  sekarangMs: number,
): KeadaanCoba {
  const k = normalkan(keadaan, bukaKeSekarang);
  const baru: KeadaanCoba = {
    ...k,
    gagalBeruntun: k.gagalBeruntun + 1,
    totalTebakan: k.totalTebakan + 1,
  };
  if (baru.gagalBeruntun >= BATAS.kodeGagalBeruntunKunci) {
    baru.gagalBeruntun = 0;
    baru.jumlahKunci = k.jumlahKunci + 1;
    baru.sampaiMs = sekarangMs + BATAS.kodeKunciMenit * 60_000;
  }
  return baru;
}

/** Kode benar: semua penghitung kembali nol untuk pembukaan ini. */
export function catatBerhasil(keadaan: Pick<KeadaanCoba, "bukaKe">): KeadaanCoba {
  return keadaanNol(keadaan.bukaKe);
}
