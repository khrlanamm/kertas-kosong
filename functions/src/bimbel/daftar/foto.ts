import { getFirestore } from "firebase-admin/firestore";
import { getStorage } from "firebase-admin/storage";
import * as logger from "firebase-functions/logger";
import { jalurFoto, type TipeFoto } from "../berkasFoto.js";
import { KOLEKSI } from "../skema.js";

/**
 * Foto formal di Storage (kontrak 4.15 dan 8.1). Hanya server (Admin SDK) yang menulis dan membaca `foto/{pid}/{uid}/formal`;
 * rules Storage menolak semua akses klien. Fungsi di sini tidak memeriksa isi foto: itu tugas `siapkanFoto` (aturan.ts).
 */

function berkas(programId: string, uid: string) {
  return getStorage().bucket().file(jalurFoto(programId, uid));
}

/** Tulis foto (menimpa yang lama). Metadata kustom `pemilik` memuat uid pemilik. */
export async function simpanFoto(programId: string, uid: string, byte: Buffer, tipe: TipeFoto): Promise<void> {
  await berkas(programId, uid).save(byte, {
    contentType: tipe,
    metadata: { metadata: { pemilik: uid } },
    resumable: false,
  });
}

/** Apakah berkas foto ada di Storage. */
export async function fotoAda(programId: string, uid: string): Promise<boolean> {
  const [ada] = await berkas(programId, uid).exists();
  return ada;
}

/** Baca byte foto; null bila tidak ada. */
export async function bacaFoto(programId: string, uid: string): Promise<Buffer | null> {
  const f = berkas(programId, uid);
  const [ada] = await f.exists();
  if (!ada) return null;
  const [isi] = await f.download();
  return isi;
}

/** Hapus foto bila ada, upaya terbaik: galat dicatat (tanpa data pribadi) dan tidak dilempar ulang. */
export async function hapusFotoTerbaik(programId: string, uid: string): Promise<void> {
  try {
    await berkas(programId, uid).delete({ ignoreNotFound: true });
  } catch (galat) {
    logger.warn("Foto formal gagal dihapus.", { programId, galat: galat instanceof Error ? galat.message : String(galat) });
  }
}

/**
 * Pembersihan setelah pendaftaran gagal atau dibatalkan: foto dihapus HANYA bila pendaftar memang tidak ada
 * (invarian 14: foto tidak pernah ada tanpa pendaftar). Dibaca ulang dulu supaya pendaftaran serentak dari orang yang
 * sama (klik ganda) yang sudah berhasil tidak kehilangan fotonya. Upaya terbaik: galat apa pun tidak menutupi galat asli.
 */
export async function hapusFotoYatim(programId: string, uid: string): Promise<void> {
  try {
    const pendaftar = await getFirestore().collection(KOLEKSI.program).doc(programId).collection(KOLEKSI.pendaftar).doc(uid).get();
    if (pendaftar.exists) return;
  } catch (galat) {
    // Tidak bisa memastikan: lebih baik foto yatim (disapu retensi dan hapusProgram) daripada pendaftar tanpa foto.
    logger.warn("Pendaftar tidak bisa dibaca saat membersihkan foto.", {
      programId,
      galat: galat instanceof Error ? galat.message : String(galat),
    });
    return;
  }
  await hapusFotoTerbaik(programId, uid);
}
