import { getFirestore } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { wajibAdmin, wajibMasuk } from "../../akses.js";
import { periksaMasukan, type KeluaranProgramKesiapan, type MasukanProgramKesiapan } from "../skema.js";
import { hitungKesiapanProgram } from "./kumpulKesiapan.js";
import { muatProgram } from "./umum.js";

/**
 * `kelolaProgram.kesiapan` (kontrak 8.3, A-12, A-64, admin): hanya baca. Mengembalikan `{tahap, blokir[], peringatan[]}`
 * untuk program bimbel; program seminar mengembalikan hasil kosong. Boleh dipanggil pada program berstatus apa pun.
 */
export async function kesiapan(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  await wajibAdmin(uid);
  const galat = periksaMasukan("kelolaProgram", req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0]);
  const { programId } = req.data as MasukanProgramKesiapan;

  const db = getFirestore();
  const { data: program } = await muatProgram(db, programId);
  const hasil: KeluaranProgramKesiapan = await hitungKesiapanProgram(db, programId, program, Date.now());
  return hasil;
}
