import { getFirestore } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { wajibAdmin, wajibMasuk } from "../../akses.js";
import { periksaMasukan, type MasukanProgramPratinjauHapus } from "../skema.js";
import { muatProgram } from "./umum.js";

/**
 * Admin: pratinjau penghapusan program (kontrak bagian 8.3 dan 8.12). HANYA BACA: hitungan yang akan terhapus (pendaftar,
 * keanggotaan, foto di Storage, materi, absen), tryout yang merujuk program (`{ujianId, judul, jumlahSoal}`), dan jumlah butir
 * bank soal berkaitan. Berlaku untuk program berstatus apa pun, termasuk `dihapus` (sisa yang belum terhapus).
 */
export async function pratinjauHapus(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  await wajibAdmin(uid);
  const galat = periksaMasukan("kelolaProgram", req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0] as string);

  const masukan = req.data as MasukanProgramPratinjauHapus;
  const db = getFirestore();
  const { ref } = await muatProgram(db, masukan.programId);

  const { bucketBawaan, pratinjauKaskade } = await import("../kaskade.js");
  return pratinjauKaskade(db, bucketBawaan(), ref.id);
}
