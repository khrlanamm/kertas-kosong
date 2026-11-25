import { error as catatGalat } from "firebase-functions/logger";
import { HttpsError, type CallableRequest, type FunctionsErrorCode } from "firebase-functions/v2/https";
import { kodeGalat } from "../daftar/bersihkan.js";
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

/** Pesan untuk galat yang bukan galat kontrak (mis. Firestore tidak tersedia). Klien boleh mengulang. */
export const GALAT_TAK_TERDUGA = "Terjadi kesalahan. Coba lagi.";

/**
 * Bungkus pengendali callable: `HttpsError` diteruskan apa adanya; galat lain (mentah dari Firestore atau runtime) dicatat dengan
 * HANYA nama fungsi dan kodenya, lalu diganti `internal` ("Terjadi kesalahan. Coba lagi."). Tanpa bungkus ini kerangka
 * `onCall` mencatat galat mentah sebagai "Unhandled error" lengkap dengan pesannya, dan pesan galat Firestore bisa memuat jalur
 * dokumen yang berisi uid (mis. `absen/{pertemuanId}_{uid}`).
 */
export function tanpaGalatMentah(fungsi: string, pengendali: (req: CallableRequest) => Promise<unknown>): (req: CallableRequest) => Promise<unknown> {
  return async (req) => {
    try {
      return await pengendali(req);
    } catch (g) {
      if (g instanceof HttpsError) throw g;
      catatGalat(`${fungsi}: galat tak terduga`, { kode: kodeGalat(g) });
      throw new HttpsError("internal", GALAT_TAK_TERDUGA);
    }
  };
}
