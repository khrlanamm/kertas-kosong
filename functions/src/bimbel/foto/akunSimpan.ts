import { getFirestore } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { siapkanFoto } from "../daftar/aturan.js";
import type { KeluaranFotoAkunSimpan, MasukanFotoAkunSimpan } from "../skema.js";
import { gantiFotoAkun, pemilikFotoAkun, wajibProfilFoto } from "./akunUmum.js";

/**
 * `ambilFoto {aksi: 'akunSimpan', foto: {tipe, base64}}` (A-141): unggah atau ganti foto formal akun dari halaman Profil. Isi
 * diperiksa seperti foto formal pendaftaran (`siapkanFoto`: base64 baku, <= 1,5 MiB, tanda tangan JPEG/PNG/WebP; "Foto formal
 * tidak valid."). Profil wajib ada. Setelah tersimpan, salinannya di pendaftaran yang masih berjalan ikut diganti (A-143).
 * Urutan galat: masukan, isi foto, profil.
 */
export async function akunSimpan(req: CallableRequest): Promise<KeluaranFotoAkunSimpan> {
  const uid = pemilikFotoAkun(req);
  const { foto } = req.data as MasukanFotoAkunSimpan;
  const siap = siapkanFoto(foto);
  if (siap.galat !== null) throw new HttpsError("invalid-argument", siap.galat);
  const db = getFirestore();
  await wajibProfilFoto(db, uid);
  return { disinkron: await gantiFotoAkun(db, uid, { byte: siap.byte, tipe: siap.tipe }) };
}
