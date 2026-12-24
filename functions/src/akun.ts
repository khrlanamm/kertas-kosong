import { getAuth } from "firebase-admin/auth";
import { FieldValue, getFirestore, type DocumentReference } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { wajibMasuk } from "./akses.js";
import { KOLEKSI } from "./bimbel/skema.js";
import { hapusDariOlahan } from "./skorTryout.js";

const db = () => getFirestore();

/** Galat Auth karena akunnya memang sudah tidak ada (penghapusan sebelumnya sudah sampai ke akun). */
function akunSudahHilang(galat: unknown): boolean {
  return typeof galat === "object" && galat !== null && (galat as { code?: unknown }).code === "auth/user-not-found";
}

/**
 * Hapus akun Auth lewat `hapus`, sesudah profilnya dihapus. Akun yang memang sudah tidak ada dianggap berhasil. Bila gagal,
 * `penanda` (`akunDihapus/{uid}`) dicabut lagi sebelum galatnya dilempar: akunnya masih ada, jadi orangnya harus tetap bisa
 * mengisi profil atau mengulang penghapusan.
 */
export async function hapusAkunAuth(hapus: () => Promise<void>, penanda: Pick<DocumentReference, "delete">): Promise<void> {
  try {
    await hapus();
  } catch (galat) {
    if (akunSudahHilang(galat)) return;
    await penanda.delete().catch(() => undefined);
    throw galat;
  }
}

/**
 * Hapus akun pengguna beserta profil, pendaftaran, dan hasil tryout-nya (kontrak bagian 8.11).
 *
 * Urutan: (1) tolak admin; (2) kaskade per-uid untuk SEMUA program dan bagian global (registri 8.10: pendaftar dengan
 * penghitung, keanggotaan, skor, absen, abstrak, koreksi, catatan internal, coba, keluar dari slot, kolom pelaku,
 * bank soal, gambar soal bank `bank/{uid}/` yang tidak lagi dirujuk butir yang dipertahankan, foto pendaftar, foto formal akun
 * `fotoAkun/{uid}/`); (3) baris pratinjau skor (`ujian/{id}/olahan/skor`) dan `sesi` tryout; (4) penanda `akunDihapus/{uid}`
 * (A-219), lalu profil `pengguna`; (5) akun Auth; (6) sapuan akhir: sisa pendaftar, profil yang hidup lagi, status baca kabar,
 * `foto/*`, dan `fotoAkun/{uid}/` (A-144). Akun Auth dihapus paling akhir, supaya pengguna masih bisa mengulang bila ada langkah
 * yang gagal.
 *
 * Aman diulang: langkah yang sudah selesai tidak mengubah apa pun, program yang sudah hilang tidak membuat gagal, dan
 * akun yang sudah terhapus dianggap berhasil. Tidak butuh email terverifikasi: akun yang belum diverifikasi pun boleh
 * menghapus dirinya.
 */
export const hapusAkunSaya = onCall({ timeoutSeconds: 300 }, async (req) => {
  const uid = wajibMasuk(req);

  const refPengguna = db().doc(`pengguna/${uid}`);
  if ((await refPengguna.get()).get("peran") === "admin") {
    throw new HttpsError("failed-precondition", "Akun admin tidak bisa dihapus. Minta admin lain menurunkan peranmu terlebih dahulu.");
  }

  // Profil `pengguna` bukan entri registri (A-148): dokumennya dihapus utuh di bawah.
  const { hapusDataUid, sapuFotoAkunUid, sapuFotoUid } = await import("./bimbel/kaskadeUid.js");
  await hapusDataUid(db(), uid, { programId: null });

  const sesi = await db().collection("sesi").where("uid", "==", uid).get();
  // Pratinjau skor memuat nama peserta. Dibersihkan sebelum sesinya, supaya panggilan ulang masih tahu tryout mana saja.
  await Promise.all(sesi.docs.map((d) => hapusDariOlahan(db(), d.get("ujianId"), uid)));
  await Promise.all(sesi.docs.map((d) => db().recursiveDelete(d.ref)));
  // Sekali lagi: pratinjau yang ditulis di antara dua langkah di atas masih memuat peserta ini.
  await Promise.all(sesi.docs.map((d) => hapusDariOlahan(db(), d.get("ujianId"), uid)));

  // Penanda lebih dulu: token di perangkat lain masih berlaku sampai sekitar satu jam, dan rules menolak membuat lagi profil akun
  // yang penandanya ada. Callable lain menolak akun tanpa profil, jadi foto dan pendaftarannya ikut tertutup.
  const penanda = db().collection(KOLEKSI.akunDihapus).doc(uid);
  await penanda.set({ pada: FieldValue.serverTimestamp() });
  await refPengguna.delete();
  await hapusAkunAuth(() => getAuth().deleteUser(uid), penanda);
  // Token penyegar akun yang terhapus sudah ditolak Auth; pencabutan eksplisit hanya jaring pengaman (galat diabaikan).
  await getAuth()
    .revokeRefreshTokens(uid)
    .catch(() => undefined);

  // Sapuan akhir untuk pendaftaran yang baru selesai serentak selama penghapusan berlangsung (yang baru dimulai setelah
  // ini ditolak: profil dan akunnya sudah hilang): sisa pendaftar beserta turunannya, profil yang hidup lagi, dan foto.
  const sisa = await db().collectionGroup("pendaftar").where("uid", "==", uid).select().get();
  if (!sisa.empty) await hapusDataUid(db(), uid, { programId: null });
  await refPengguna.delete();
  // Status baca kabar ditulis klien sendiri; tulisan serentak selama penghapusan bisa membuatnya hidup lagi (rules menolak
  // tulisan baru begitu profil hilang).
  await db().collection("bacaanKabar").doc(uid).delete();
  // Penunjuk seminar Konsultasi Jurusan (A-179) juga ditulis klien sendiri, dengan alasan yang sama.
  await db().collection("konsultasiSeminar").doc(uid).delete();
  await sapuFotoUid(uid);
  await sapuFotoAkunUid(uid);
  return { dihapus: true };
});
