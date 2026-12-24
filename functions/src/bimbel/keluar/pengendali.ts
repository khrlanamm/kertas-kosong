import { getFirestore } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { idDokumen, wajibMasuk } from "../../akses.js";
import { adaTebakanBerjalan } from "../absen/seminar.js";
import { GALAT_KELUAR_ABSEN_DIBUKA } from "../daftar/aturan.js";
import { KOLEKSI, periksaMasukan } from "../skema.js";

/**
 * keluarProgram `{programId}` (kontrak bagian 8.2): pemilik semua peran keluar dari satu program dan menghapus
 * jejaknya di sana, walau pendaftarannya sudah `diterima`. Tidak menghapus akun.
 *
 * Menjalankan kaskade per-uid (registri 8.10) untuk uid pemanggil sendiri: pendaftar, keanggotaan (bila menunjuk program
 * ini), skor, absen, abstrak, koreksi, catatan internal, coba, foto, keluar dari slot, kolom pelaku, butir bank soal
 * program ini, dan penghitung. Gambar soal bank (`bank/{uid}/`), foto akun, dan profil (A-148) milik akun, bukan program,
 * jadi tidak disentuh di sini; hanya `hapusAkunSaya` yang menghapusnya.
 *
 * Seminar (A-219): status apa pun boleh keluar, juga setelah hadir. Selama absennya dibuka, orang yang sudah salah memasukkan
 * kode menunggu absen ditutup, sama dengan `batalDaftarProgram`; menghapus akun tidak dibatasi.
 *
 * Idempoten: tidak terdaftar, atau program yang tidak ada, tetap berhasil (`{keluar: true}`) tanpa mengubah apa pun.
 * Pengirim tunggal (kirim.ts) sudah menjalankan `wajibMasuk` dan `wajibTerverifikasi`.
 */
export async function pengendali(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  const galat = periksaMasukan("keluarProgram", req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0] as string);
  const programId = idDokumen((req.data as { programId: unknown }).programId, "programId");

  const db = getFirestore();
  const refProgram = db.collection(KOLEKSI.program).doc(programId);
  const [program, pendaftar] = (await db.getAll(refProgram, refProgram.collection(KOLEKSI.pendaftar).doc(uid))).map((s) => s.data());
  if (program?.jenis === "seminar" && pendaftar !== undefined && adaTebakanBerjalan(program, pendaftar, Date.now())) {
    throw new HttpsError("failed-precondition", GALAT_KELUAR_ABSEN_DIBUKA);
  }

  const { hapusDataUid } = await import("../kaskadeUid.js");
  await hapusDataUid(db, uid, { programId });
  return { keluar: true };
}
