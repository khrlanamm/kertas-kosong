import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { wajibMasuk, wajibTerverifikasi } from "../akses.js";

/** Pengendali satu aksi (atau satu fungsi tanpa aksi). */
export type Pengendali = (req: CallableRequest) => Promise<unknown>;

/** Peta nama aksi ke pengendalinya. */
export type PetaAksi = Readonly<Record<string, Pengendali>>;

/** Dilempar oleh pengendali yang belum ditulis. */
export function belumDiimplementasikan(): never {
  throw new HttpsError("unimplemented", "Belum diimplementasikan.");
}

/** Memilih pengendali dari `aksi`. Hanya kunci milik peta yang sah (bukan `constructor` dst). */
export function pilihPengendali(peta: PetaAksi, aksi: unknown): Pengendali {
  if (typeof aksi !== "string" || !Object.hasOwn(peta, aksi)) {
    throw new HttpsError("invalid-argument", "Aksi tidak dikenal.");
  }
  return peta[aksi]!;
}

/** Pengirim murni: membaca `req.data.aksi` lalu memanggil pengendalinya. */
export function kirimAksi(peta: PetaAksi, req: CallableRequest): Promise<unknown> {
  const data: unknown = req.data;
  const aksi = typeof data === "object" && data !== null ? (data as { aksi?: unknown }).aksi : undefined;
  return pilihPengendali(peta, aksi)(req);
}

/**
 * Pintu masuk callable ber-aksi: masuk, terverifikasi, lalu kirim.
 * Pemeriksaan peran (admin/fasilitator) dilakukan pengendali, karena beda per aksi.
 */
export function pengirimAksi(peta: PetaAksi): Pengendali {
  return async (req) => {
    wajibMasuk(req);
    wajibTerverifikasi(req);
    return kirimAksi(peta, req);
  };
}

/** Pintu masuk callable tanpa aksi: masuk, terverifikasi, lalu pengendalinya. */
export function pengirimTunggal(pengendali: Pengendali): Pengendali {
  return async (req) => {
    wajibMasuk(req);
    wajibTerverifikasi(req);
    return pengendali(req);
  };
}
