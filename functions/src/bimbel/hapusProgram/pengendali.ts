import { getFirestore } from "firebase-admin/firestore";
import * as logger from "firebase-functions/logger";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { bebasDuplikat, idDokumen, wajibAdmin, wajibMasuk } from "../../akses.js";
import { kodeGalat } from "../daftar/bersihkan.js";
import { periksaMasukan, type MasukanHapusProgram } from "../skema.js";

/**
 * Admin: hapus program beserta isinya (kontrak bagian 8.4, amandemen A-09 dan A-31).
 *
 * Layak bila program `uji`, atau (`dataDihapus` terisi dan status `selesai`/`dihapus`), atau program draf yang masih KOSONG (mis.
 * hasil salin yang keliru: ketiga penghitung 0 dan tanpa dokumen pendaftar maupun keanggotaan). Program ditandai `dihapus` lebih
 * dulu; memanggil ulang pada program yang sudah `dihapus` MELANJUTKAN kaskade yang terputus. Program yang sudah hilang sama
 * sekali menghasilkan `not-found` ("Program tidak ditemukan."), bukan sukses: dokumen program dihapus paling akhir, jadi bila
 * sudah tidak ada maka seluruh isinya sudah terhapus. Logika ada di `kaskade.ts` (diimpor malas karena berat).
 */
export async function pengendali(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  await wajibAdmin(uid);
  const galat = periksaMasukan("hapusProgram", req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0] as string);

  const masukan = req.data as MasukanHapusProgram;
  const programId = idDokumen(masukan.programId, "programId");
  const hapusUjianIds = (masukan.hapusUjianIds ?? []).map((id) => idDokumen(id, "hapusUjianIds"));
  bebasDuplikat(hapusUjianIds);

  const { bucketBawaan, hapusProgramLengkap, GALAT_HAPUS_TERHENTI } = await import("../kaskade.js");
  try {
    const hasil = await hapusProgramLengkap(getFirestore(), bucketBawaan(), {
      programId,
      konfirmasi: masukan.konfirmasi,
      hapusUjianIds,
      olehUid: uid,
    });
    logger.info("hapusProgram selesai", { programId, dilepas: hasil.dilepas.length, anggota: hasil.anggota.length });
    return hasil;
  } catch (galatKaskade) {
    if (galatKaskade instanceof HttpsError) throw galatKaskade;
    logger.error("hapusProgram terhenti", { programId, kode: kodeGalat(galatKaskade) });
    throw new HttpsError("internal", GALAT_HAPUS_TERHENTI);
  }
}
