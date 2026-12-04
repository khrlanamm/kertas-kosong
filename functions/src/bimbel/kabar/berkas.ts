import { getStorage } from "firebase-admin/storage";
import * as logger from "firebase-functions/logger";
import type { TipeBerkasJawaban } from "../skema.js";

/**
 * Berkas jawaban formulir di Storage `jawaban/{pid}/{uid}/{kabarId}_{qid}` (kontrak 4.15, 4.18). Hanya server (Admin SDK)
 * yang menulis dan membaca; tidak ada rule Storage yang cocok, jadi semua akses klien ditolak. Jalur selalu dibangun ulang
 * dari id yang sudah diperiksa (`jalurBerkasJawaban`), tidak pernah dibaca dari dokumen.
 */

function berkas(path: string) {
  return getStorage().bucket().file(path);
}

/** Tulis berkas (menimpa yang lama). Metadata kustom `pemilik` memuat uid pemilik, sama dengan foto formal. */
export async function simpanBerkasJawaban(path: string, byte: Buffer, tipe: TipeBerkasJawaban, uid: string): Promise<void> {
  await berkas(path).save(byte, { contentType: tipe, metadata: { metadata: { pemilik: uid } }, resumable: false });
}

/** Byte berkas; null bila tidak ada. */
export async function bacaBerkasJawaban(path: string): Promise<Buffer | null> {
  const f = berkas(path);
  const [ada] = await f.exists();
  if (!ada) return null;
  const [isi] = await f.download();
  return isi;
}

/** Hapus berkas bila ada, upaya terbaik: galat dicatat tanpa jalur (jalur memuat uid) dan tidak dilempar ulang. */
export async function hapusBerkasJawabanTerbaik(paths: readonly string[]): Promise<void> {
  await Promise.all(
    paths.map(async (path) => {
      try {
        await berkas(path).delete({ ignoreNotFound: true });
      } catch (galat) {
        logger.warn("Berkas jawaban gagal dihapus.", { galat: galat instanceof Error ? galat.name : "tak dikenal" });
      }
    }),
  );
}
