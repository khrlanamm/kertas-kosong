import { getFirestore } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { idDokumen, wajibMasuk } from "../../akses.js";
import { periksaMasukan } from "../skema.js";

/**
 * keluarProgram `{programId}` (kontrak bagian 8.2): pemilik semua peran keluar dari satu program dan menghapus
 * jejaknya di sana, walau pendaftarannya sudah `diterima`. Tidak menghapus akun.
 *
 * Menjalankan kaskade per-uid (registri 8.10) untuk uid pemanggil sendiri: pendaftar, keanggotaan (bila menunjuk program
 * ini), skor, absen, abstrak, koreksi, catatan internal, coba, foto, keluar dari slot, kolom pelaku, butir bank soal
 * program ini, dan penghitung. Gambar soal bank (`bank/{uid}/`), foto akun, dan profil (A-148) milik akun, bukan program,
 * jadi tidak disentuh di sini; hanya `hapusAkunSaya` yang menghapusnya.
 *
 * Idempoten: tidak terdaftar, atau program yang tidak ada, tetap berhasil (`{keluar: true}`) tanpa mengubah apa pun.
 * Pengirim tunggal (kirim.ts) sudah menjalankan `wajibMasuk` dan `wajibTerverifikasi`.
 */
export async function pengendali(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  const galat = periksaMasukan("keluarProgram", req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0] as string);
  const programId = idDokumen((req.data as { programId: unknown }).programId, "programId");

  const { hapusDataUid } = await import("../kaskadeUid.js");
  await hapusDataUid(getFirestore(), uid, { programId });
  return { keluar: true };
}
