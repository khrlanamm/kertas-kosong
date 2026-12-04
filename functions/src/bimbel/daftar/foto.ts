import { getFirestore } from "firebase-admin/firestore";
import { getStorage } from "firebase-admin/storage";
import * as logger from "firebase-functions/logger";
import { awalanFotoPendaftar, jalurFoto, type TipeFoto } from "../berkasFoto.js";
import { KOLEKSI, type JenisFoto } from "../skema.js";

/**
 * Berkas pendaftar di Storage (kontrak 4.15 dan 8.1): foto formal `foto/{pid}/{uid}/formal` dan bukti media sosial
 * `foto/{pid}/{uid}/bukti-{platform}` (A-125). Hanya server (Admin SDK) yang menulis dan membaca; rules Storage menolak semua
 * akses klien. Fungsi di sini tidak memeriksa isi berkas: itu tugas `siapkanFoto`/`siapkanBukti` (aturan.ts).
 */

function berkas(programId: string, uid: string, jenis: JenisFoto) {
  return getStorage().bucket().file(jalurFoto(programId, uid, jenis));
}

/** Tulis berkas (menimpa yang lama). Metadata kustom `pemilik` memuat uid pemilik. Bawaan foto formal. */
export async function simpanFoto(programId: string, uid: string, byte: Buffer, tipe: TipeFoto, jenis: JenisFoto = "formal"): Promise<void> {
  await berkas(programId, uid, jenis).save(byte, {
    contentType: tipe,
    metadata: { metadata: { pemilik: uid } },
    resumable: false,
  });
}

/** Apakah berkas ada di Storage. Bawaan foto formal. */
export async function fotoAda(programId: string, uid: string, jenis: JenisFoto = "formal"): Promise<boolean> {
  const [ada] = await berkas(programId, uid, jenis).exists();
  return ada;
}

/** Baca byte berkas; null bila tidak ada. Bawaan foto formal. */
export async function bacaFoto(programId: string, uid: string, jenis: JenisFoto = "formal"): Promise<Buffer | null> {
  const f = berkas(programId, uid, jenis);
  const [ada] = await f.exists();
  if (!ada) return null;
  const [isi] = await f.download();
  return isi;
}

/**
 * Hapus SEMUA berkas pendaftar di program itu (`foto/{pid}/{uid}/`: foto formal dan bukti media sosial), upaya terbaik:
 * galat dicatat (tanpa data pribadi) dan tidak dilempar ulang.
 */
export async function hapusFotoTerbaik(programId: string, uid: string): Promise<void> {
  try {
    const [daftar] = await getStorage().bucket().getFiles({ prefix: awalanFotoPendaftar(programId, uid) });
    await Promise.all(daftar.map((f) => f.delete({ ignoreNotFound: true })));
  } catch (galat) {
    logger.warn("Berkas pendaftar gagal dihapus.", { programId, galat: galat instanceof Error ? galat.message : String(galat) });
  }
}

/**
 * Pembersihan setelah pendaftaran gagal atau dibatalkan: berkas pendaftar (foto formal dan bukti) dihapus HANYA bila
 * pendaftar memang tidak ada (invarian 14: berkas tidak pernah ada tanpa pendaftar). Dibaca ulang dulu supaya pendaftaran
 * serentak dari orang yang sama (klik ganda) yang sudah berhasil tidak kehilangan berkasnya. Upaya terbaik: galat apa pun
 * tidak menutupi galat asli.
 */
export async function hapusFotoYatim(programId: string, uid: string): Promise<void> {
  try {
    const pendaftar = await getFirestore().collection(KOLEKSI.program).doc(programId).collection(KOLEKSI.pendaftar).doc(uid).get();
    if (pendaftar.exists) return;
  } catch (galat) {
    // Tidak bisa memastikan: lebih baik berkas yatim (disapu retensi dan hapusProgram) daripada pendaftar tanpa berkas.
    logger.warn("Pendaftar tidak bisa dibaca saat membersihkan foto.", {
      programId,
      galat: galat instanceof Error ? galat.message : String(galat),
    });
    return;
  }
  await hapusFotoTerbaik(programId, uid);
}
