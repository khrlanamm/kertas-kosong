import * as logger from "firebase-functions/logger";
import type { CallableRequest } from "firebase-functions/v2/https";
import type { KeluaranLaporFoto, MasukanLaporFoto } from "../skema.js";
import { pemilikFotoAkun } from "./akunUmum.js";

/** Pesan log; dipakai sebagai kata kunci pencarian di panduan admin. */
export const PESAN_LAPOR_FOTO = "Unggah foto profil gagal di browser.";

/**
 * `ambilFoto {aksi: 'laporGagal'}` (A-187): catat ke Cloud Logging bahwa unggah Foto Profil pemanggil gagal di browser. Kiriman
 * yang putus di jaringan tidak meninggalkan jejak lain di server. Hanya uid, tahap, kode, dan angka; tidak ada tulisan ke
 * Firestore atau Storage. Profil tidak diperiksa: foto bisa gagal dipilih sebelum profil pertama kali disimpan.
 */
export async function laporGagal(req: CallableRequest): Promise<KeluaranLaporFoto> {
  const uid = pemilikFotoAkun(req);
  const { tahap, kode, ukuran, percobaan, lamaMs, tundaMs } = req.data as MasukanLaporFoto;
  logger.warn(PESAN_LAPOR_FOTO, { uid, tahap, kode, ukuran, percobaan, lamaMs, tundaMs });
  return { dicatat: true };
}
