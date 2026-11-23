import { HttpsError, type FunctionsErrorCode } from "firebase-functions/v2/https";
import type { AlasanAbsen } from "../skema.js";

/** Galat keputusan murni (absen atau staf) sebelum menjadi `HttpsError`. */
export interface GalatKeputusan {
  kode: FunctionsErrorCode;
  pesan: string;
  alasan?: AlasanAbsen;
  sisaDetik?: number;
}

/**
 * `HttpsError(kode, pesan, details)`. `details` = `{alasan}` (dan `sisaDetik` untuk `terkunci`) bila ada alasan absen;
 * selain itu tanpa `details`, supaya klien tidak mendapat petunjuk di luar kontrak.
 */
export function keHttpsError(g: GalatKeputusan): HttpsError {
  if (g.alasan === undefined) return new HttpsError(g.kode, g.pesan);
  const details: { alasan: AlasanAbsen; sisaDetik?: number } = { alasan: g.alasan };
  if (g.sisaDetik !== undefined) details.sisaDetik = g.sisaDetik;
  return new HttpsError(g.kode, g.pesan, details);
}
