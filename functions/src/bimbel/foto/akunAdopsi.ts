import { getFirestore } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { GALAT_FOTO_AKUN_ADA, GALAT_FOTO_LAMA } from "../daftar/aturan.js";
import type { KeluaranFotoAkunSimpan } from "../skema.js";
import { gantiFotoAkun, pemilikFotoAkun, wajibProfilFoto } from "./akunUmum.js";
import { cariFotoAdopsi, fotoAkunAda } from "./berkasAkun.js";

/**
 * `ambilFoto {aksi: 'akunAdopsi'}` (A-143): akun tanpa foto akun memakai foto formal pendaftaran TERBARU miliknya sendiri
 * (disalin server, diperiksa ulang) sebagai foto akun, lalu menyalinnya ke pendaftaran lain yang masih berjalan. Tanpa migrasi
 * data produksi: akun lama mengadopsi saat diminta dari Profil atau otomatis saat `daftarProgram` (A-142). Urutan galat:
 * masukan, profil, foto akun sudah ada ("Foto formal di profil sudah ada."), tidak ada foto lama ("Foto lama tidak ditemukan.").
 */
export async function akunAdopsi(req: CallableRequest): Promise<KeluaranFotoAkunSimpan> {
  const uid = pemilikFotoAkun(req);
  const db = getFirestore();
  await wajibProfilFoto(db, uid);
  if (await fotoAkunAda(uid)) throw new HttpsError("failed-precondition", GALAT_FOTO_AKUN_ADA);
  const calon = await cariFotoAdopsi(db, uid);
  if (calon === null) throw new HttpsError("not-found", GALAT_FOTO_LAMA);
  return { disinkron: await gantiFotoAkun(db, uid, { byte: calon.byte, tipe: calon.tipe }, calon.programId) };
}
