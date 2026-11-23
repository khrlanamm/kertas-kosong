import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { wajibAdmin, wajibMasuk, wajibTerverifikasi } from "../akses.js";
import { programBerakhir, type ProgramPeran } from "./peran.js";
import { muatProgram, ms } from "./program/umum.js";
import { periksaMasukan } from "./skema.js";

/** Penghapusan data pendaftar ditolak: kode HttpsError dan pesan kontrak. */
export interface GalatHapusPendaftar {
  kode: "failed-precondition";
  pesan: string;
}

/** Paling banyak pendaftar yang diproses serentak. */
const PENDAFTAR_SERENTAK = 8;

/**
 * Apakah data pendaftar program ini boleh dihapus sekarang? Null bila boleh. Murni: jam disuntik.
 *
 * - program yang sedang dihapus ditolak (kaskade `hapusProgram` yang mengurusnya);
 * - bimbel: hanya setelah program berakhir (bagian 1) dan `berakhir` harus terisi (galat jelas, bukan crash);
 * - seminar dan program lama: semantik lama, hanya setelah pendaftaran ditutup, dan `tutup` harus terisi.
 */
export function periksaBolehHapusPendaftar(program: Record<string, unknown>, sekarangMs: number): GalatHapusPendaftar | null {
  if (program.status === "dihapus") return { kode: "failed-precondition", pesan: "Program sedang dihapus." };
  if (program.jenis === "bimbel") {
    if (ms(program.berakhir) === null) return { kode: "failed-precondition", pesan: "Tanggal berakhir program belum diisi." };
    if (!programBerakhir(program as ProgramPeran, sekarangMs)) {
      return { kode: "failed-precondition", pesan: "Data pendaftar bisa dihapus setelah program berakhir." };
    }
    return null;
  }
  const tutup = ms(program.tutup);
  if (tutup === null) return { kode: "failed-precondition", pesan: "Tanggal tutup pendaftaran belum diisi." };
  if (sekarangMs < tutup) return { kode: "failed-precondition", pesan: "Data pendaftar bisa dihapus setelah pendaftaran ditutup." };
  return null;
}

/**
 * Admin: hapus data pendaftar program, sesuai masa simpan di kebijakan privasi (kontrak bagian 8.11).
 *
 * Hanya PII pendaftar: `pendaftar`, `catatanInternal`, foto, `keanggotaan` (bila menunjuk program ini), dan salinan di
 * profil (hanya untuk orang yang tidak terdaftar di program lain yang masih ada). Absen, skor, abstrak, dan koreksi
 * tetap sampai `retensi` atau `hapusProgram`. Tiga penghitung program diatur ulang ke 0 dan `dataDihapus` diisi (nilai
 * pertama dipertahankan bila panggilan diulang). Pengguna yang sudah hilang tidak membuat gagal. Aman diulang.
 */
export const hapusPendaftarProgram = onCall({ timeoutSeconds: 300 }, async (req) => {
  const adminUid = wajibMasuk(req);
  wajibTerverifikasi(req);
  await wajibAdmin(adminUid);
  const galatMasukan = periksaMasukan("hapusPendaftarProgram", req.data);
  if (galatMasukan.length > 0) throw new HttpsError("invalid-argument", galatMasukan[0] as string);

  const db = getFirestore();
  const { ref, data: program } = await muatProgram(db, (req.data as { programId: unknown }).programId);
  const galat = periksaBolehHapusPendaftar(program, Date.now());
  if (galat !== null) throw new HttpsError(galat.kode, galat.pesan);
  const bimbel = program.jenis === "bimbel";

  const { hapusDataUid, hapusFotoProgram, jalankanBerbatas, uidDataPendaftar, ENTRI_PII_PENDAFTAR } = await import("./kaskadeUid.js");
  const { uid: uids, pendaftar } = await uidDataPendaftar(db, ref.id, { keanggotaan: bimbel });

  // Penghitung diatur ulang sekali di akhir (bukan dikurangi per orang: ratusan penulisan ke satu dokumen).
  // `pendaftar` dihapus paling akhir per orang: proses yang terputus tetap menemukan sisanya pada panggilan ulang.
  // Foto dihapus per program di akhir, supaya foto yatim tanpa pendaftar ikut terhapus.
  await jalankanBerbatas(uids, PENDAFTAR_SERENTAK, async (uid) => {
    await hapusDataUid(db, uid, { programId: ref.id, hanya: ENTRI_PII_PENDAFTAR, kecuali: ["foto"], penghitung: false, pendaftarTerakhir: true });
  });

  if (bimbel) await hapusFotoProgram(ref.id);

  const penghitung: Record<string, number> = bimbel ? { jumlahPendaftar: 0, jumlahTentor: 0, jumlahFasilitator: 0 } : { jumlahPendaftar: 0 };
  await ref.update({ ...penghitung, ...(program.dataDihapus ? {} : { dataDihapus: FieldValue.serverTimestamp() }) });
  return { dihapus: pendaftar };
});
