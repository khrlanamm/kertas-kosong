import { getStorage } from "firebase-admin/storage";
import * as logger from "firebase-functions/logger";
import type { Bucket } from "../kaskadeUid.js";
import type { TipeBerkasJawaban } from "../skema.js";

/**
 * Berkas jawaban formulir di Storage `jawaban/{pid}/{uid}/{kabarId}_{qid}_{acak}` (kontrak 4.15, 4.18; A-138). Hanya server
 * (Admin SDK) yang menulis dan membaca; tidak ada rule Storage yang cocok, jadi semua akses klien ditolak. Setiap unggahan
 * mendapat nama unik dan tidak pernah menimpa berkas lain; berkas lama dihapus setelah jawaban yang melepasnya tersimpan.
 * Jalur dibaca dari dokumen jawaban dan selalu diperiksa `jalurBerkasSah` (nama tetap lama `{kabarId}_{qid}` masih sah)
 * sebelum dipakai di sini. Kaskade per uid dan `hapusProgram` menyapu prefix, bukan nama.
 */

function berkas(path: string, bucket?: Bucket) {
  return (bucket ?? getStorage().bucket()).file(path);
}

/** Tulis berkas baru. Metadata kustom `pemilik` memuat uid pemilik, sama dengan foto formal. */
export async function simpanBerkasJawaban(path: string, byte: Buffer, tipe: TipeBerkasJawaban, uid: string, bucket?: Bucket): Promise<void> {
  await berkas(path, bucket).save(byte, { contentType: tipe, metadata: { metadata: { pemilik: uid } }, resumable: false });
}

/** Byte berkas; null bila tidak ada. */
export async function bacaBerkasJawaban(path: string, bucket?: Bucket): Promise<Buffer | null> {
  const f = berkas(path, bucket);
  const [ada] = await f.exists();
  if (!ada) return null;
  const [isi] = await f.download();
  return isi;
}

/** Hapus berkas bila ada, upaya terbaik: galat dicatat tanpa jalur (jalur memuat uid) dan tidak dilempar ulang. */
export async function hapusBerkasJawabanTerbaik(paths: readonly string[], bucket?: Bucket): Promise<void> {
  await Promise.all(
    paths.map(async (path) => {
      try {
        await berkas(path, bucket).delete({ ignoreNotFound: true });
      } catch (galat) {
        logger.warn("Berkas jawaban gagal dihapus.", { galat: galat instanceof Error ? galat.name : "tak dikenal" });
      }
    }),
  );
}
