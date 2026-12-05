import { getFirestore } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { idDokumen, wajibAdmin, wajibMasuk } from "../../akses.js";
import { periksaMasukan } from "../skema.js";

/**
 * kelolaPendaftar.hapus `{programId, uid}` (admin; kontrak bagian 8.5): melepas satu orang dari satu program dengan
 * menjalankan kaskade per-uid (registri 8.10): pendaftar, keanggotaan (bila menunjuk program ini), skor, absen,
 * abstrak, koreksi, catatan internal, coba, foto, keluar dari slot, kolom pelaku, butir bank soal program ini, dan
 * penghitung. Profil orang itu tidak disentuh (A-148). Setelah ini orang itu bebas mendaftar lagi (termasuk bila sebelumnya
 * ditolak).
 *
 * Idempoten: orang atau program yang tidak ada tetap berhasil (`{dihapus: true}`) tanpa mengubah apa pun.
 */
export async function hapus(req: CallableRequest): Promise<unknown> {
  const adminUid = wajibMasuk(req);
  await wajibAdmin(adminUid);
  const galat = periksaMasukan("kelolaPendaftar", req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0] as string);
  const data = req.data as { programId: unknown; uid: unknown };
  const programId = idDokumen(data.programId, "programId");
  const uid = idDokumen(data.uid, "uid");

  const { hapusDataUid } = await import("../kaskadeUid.js");
  await hapusDataUid(getFirestore(), uid, { programId });
  return { dihapus: true };
}
