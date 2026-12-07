import { type Firestore } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { idDokumen, wajibMasuk } from "../../akses.js";
import { GALAT_FOTO_SIMPAN, GALAT_PROFIL } from "../daftar/aturan.js";
import { kodeGalat } from "../daftar/bersihkan.js";
import { KOLEKSI, periksaMasukan } from "../skema.js";
import { hapusFotoAkunTerbaik, simpanFotoAkun, sinkronFotoAkun, type FotoSiap } from "./berkasAkun.js";
import * as logger from "firebase-functions/logger";

/** Pemanggil (uid aman sebagai segmen jalur) dan masukan yang lolos skema aksi `ambilFoto` (A-141). */
export function pemilikFotoAkun(req: CallableRequest): string {
  const uid = wajibMasuk(req);
  const galat = periksaMasukan("ambilFoto", req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0] ?? "Masukan tidak valid.");
  return idDokumen(uid, "uid");
}

async function profilAda(db: Firestore, uid: string): Promise<boolean> {
  return (await db.collection(KOLEKSI.pengguna).doc(uid).get()).exists;
}

/** Profil wajib ada sebelum foto akun ditulis ("Lengkapi profil terlebih dahulu."). */
export async function wajibProfilFoto(db: Firestore, uid: string): Promise<void> {
  if (!(await profilAda(db, uid))) throw new HttpsError("failed-precondition", GALAT_PROFIL);
}

/**
 * Tulis foto akun, tandai `pengguna/{uid}.adaFoto` (A-162; `update` menolak profil yang hilang karena hapus akun serentak, lalu
 * fotonya dihapus lagi), kemudian salin ke pendaftaran yang masih berjalan (A-143). Mengembalikan jumlah salinan yang
 * diperbarui.
 */
export async function gantiFotoAkun(db: Firestore, uid: string, foto: FotoSiap): Promise<number> {
  try {
    await simpanFotoAkun(uid, foto);
  } catch (galat) {
    logger.error("Foto akun gagal disimpan.", { kode: kodeGalat(galat) });
    throw new HttpsError("internal", GALAT_FOTO_SIMPAN);
  }
  try {
    await db.collection(KOLEKSI.pengguna).doc(uid).update({ adaFoto: true });
  } catch (galat) {
    if (await profilAda(db, uid)) {
      // Profilnya ada tetapi penandaannya gagal: kirim ulang foto yang sama memperbaikinya.
      logger.error("Penanda foto akun gagal disimpan.", { kode: kodeGalat(galat) });
      throw new HttpsError("internal", GALAT_FOTO_SIMPAN);
    }
    await hapusFotoAkunTerbaik(uid);
    throw new HttpsError("failed-precondition", GALAT_PROFIL);
  }
  return sinkronFotoAkun(db, uid, foto);
}
