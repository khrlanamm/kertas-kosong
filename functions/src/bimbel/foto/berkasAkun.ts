import { type Firestore } from "firebase-admin/firestore";
import { getStorage } from "firebase-admin/storage";
import * as logger from "firebase-functions/logger";
import { jalurFotoAkun, rencanaSinkronFoto, type PendaftaranFoto, type TipeFoto } from "../berkasFoto.js";
import { periksaFotoLama } from "../daftar/aturan.js";
import { kodeGalat } from "../daftar/bersihkan.js";
import { hapusFotoTerbaik, simpanFoto } from "../daftar/foto.js";
import { BATAS, KOLEKSI } from "../skema.js";

/**
 * Foto formal AKUN (kontrak 4.15, 8.1, 8.9; A-141 sampai A-143). Satu foto per akun di `fotoAkun/{uid}/formal`, hanya ditulis
 * dan dibaca server (Admin SDK; rules Storage menolak semua klien). Setiap pendaftaran bimbel memakai SALINANNYA di
 * `foto/{pid}/{uid}/formal` (tampilan admin, kaskade, dan retensi 2 tahun tetap per program). Foto akun hanya diganti dari
 * halaman Profil (`ambilFoto.akunSimpan`).
 */

/** Foto yang sudah lolos pemeriksaan isi (tanda tangan dan ukuran). */
export interface FotoSiap {
  byte: Buffer;
  tipe: TipeFoto;
}

/** Jumlah pendaftaran yang dibaca untuk sinkron (jauh di atas `BATAS.fotoAkunPendaftarMaks`). */
const BACA_PENDAFTARAN_MAKS = 100;

function berkasAkun(uid: string) {
  return getStorage().bucket().file(jalurFotoAkun(uid));
}

function tidakAda(galat: unknown): boolean {
  return typeof galat === "object" && galat !== null && (galat as { code?: unknown }).code === 404;
}

/** Foto akun yang sah, atau null bila tidak ada (atau isinya bukan foto sah: dianggap tidak ada). */
export async function bacaFotoAkun(uid: string): Promise<FotoSiap | null> {
  let isi: Buffer;
  try {
    [isi] = await berkasAkun(uid).download();
  } catch (galat) {
    if (tidakAda(galat)) return null;
    throw galat;
  }
  const siap = periksaFotoLama(isi);
  return siap.galat === null ? { byte: siap.byte, tipe: siap.tipe } : null;
}

/** Tulis (timpa) foto akun. Metadata kustom `pemilik` memuat uid pemilik, sama dengan berkas pendaftar. */
export async function simpanFotoAkun(uid: string, foto: FotoSiap): Promise<void> {
  await berkasAkun(uid).save(foto.byte, {
    contentType: foto.tipe,
    metadata: { metadata: { pemilik: uid } },
    resumable: false,
  });
}

/** Hapus foto akun, upaya terbaik (galat dicatat tanpa data pribadi). */
export async function hapusFotoAkunTerbaik(uid: string): Promise<void> {
  try {
    await berkasAkun(uid).delete({ ignoreNotFound: true });
  } catch (galat) {
    logger.warn("Foto akun gagal dihapus.", { kode: kodeGalat(galat) });
  }
}

const milidetik = (v: unknown): number =>
  typeof v === "object" && v !== null && typeof (v as { toMillis?: unknown }).toMillis === "function" ? (v as { toMillis: () => number }).toMillis() : 0;

/**
 * Pendaftaran milik uid beserta dokumen programnya, lewat kueri collection-group `pendaftar.uid` (override indeks yang sudah ada,
 * bagian 11). Pendaftar yang bukan di bawah `program/{pid}` dilewati.
 */
export async function pendaftaranFoto(db: Firestore, uid: string): Promise<PendaftaranFoto[]> {
  const snap = await db.collectionGroup(KOLEKSI.pendaftar).where("uid", "==", uid).select("fotoPath", "dibuat").limit(BACA_PENDAFTARAN_MAKS).get();
  const dok = snap.docs.filter((d) => d.ref.parent.parent?.parent.id === KOLEKSI.program);
  if (dok.length === 0) return [];
  const program = await db.getAll(...dok.map((d) => d.ref.parent.parent!));
  return dok.map((d, i) => {
    const p = program[i];
    return {
      programId: d.ref.parent.parent!.id,
      fotoPath: d.get("fotoPath"),
      dibuatMs: milidetik(d.get("dibuat")),
      program: p?.exists ? { jenis: p.get("jenis"), status: p.get("status"), dataDihapus: p.get("dataDihapus") } : null,
    };
  });
}

/**
 * Salin foto akun ke setiap pendaftaran uid yang masih berjalan (A-143, `rencanaSinkronFoto`): program bimbel bukan
 * `selesai`/`dihapus`, data belum dihapus, pendaftar punya `fotoPath`; `kecuali` dilewati. Upaya terbaik dan berbatas
 * (`BATAS.fotoAkunPendaftarMaks`; sisanya hanya dicatat): galat per pendaftaran dicatat tanpa data pribadi dan tidak dilempar.
 * Pendaftar yang hilang serentak (batal, keluar) membuat salinannya dihapus lagi (invarian 14). Mengembalikan jumlah salinan
 * yang diperbarui.
 */
export async function sinkronFotoAkun(db: Firestore, uid: string, foto: FotoSiap, opsi: { kecuali?: string } = {}): Promise<number> {
  let daftar: PendaftaranFoto[];
  try {
    daftar = await pendaftaranFoto(db, uid);
  } catch (galat) {
    logger.warn("Pendaftaran untuk sinkron foto akun tidak terbaca.", { kode: kodeGalat(galat) });
    return 0;
  }
  const rencana = rencanaSinkronFoto(daftar, { kecuali: opsi.kecuali });
  if (rencana.dilewati > 0) {
    logger.warn("Sinkron foto akun melewati pendaftaran di atas batas.", { dilewati: rencana.dilewati, batas: BATAS.fotoAkunPendaftarMaks });
  }
  let n = 0;
  for (const programId of rencana.programId) {
    try {
      await simpanFoto(programId, uid, foto.byte, foto.tipe);
      const pendaftar = await db.collection(KOLEKSI.program).doc(programId).collection(KOLEKSI.pendaftar).doc(uid).get();
      if (!pendaftar.exists) {
        await hapusFotoTerbaik(programId, uid);
        continue;
      }
      n += 1;
    } catch (galat) {
      logger.warn("Salinan foto akun di pendaftaran gagal diperbarui.", { programId, kode: kodeGalat(galat) });
    }
  }
  return n;
}
