/**
 * Sapuan penanda akun terhapus `akunDihapus/{uid}` (kontrak bagian 4.23a dan 8.9; A-219). Penanda ditulis `hapusAkunSaya` supaya
 * token yang masih berlaku di perangkat lain tidak bisa membuat lagi profil akun itu. Token hidup paling lama 1 jam, jadi
 * penanda yang berumur 1 hari atau lebih tidak berguna lagi.
 */
import { Timestamp, type Firestore } from "firebase-admin/firestore";
import { PenulisMassal } from "../kaskadeUid.js";
import { KOLEKSI } from "../skema.js";

const UMUR_PENANDA_MS = 24 * 60 * 60 * 1000;

/** Hapus penanda yang berumur 1 hari atau lebih pada `sekarangMs`. Mengembalikan jumlahnya. */
export async function sapuPenandaAkun(db: Firestore, sekarangMs: number): Promise<number> {
  const batas = Timestamp.fromMillis(sekarangMs - UMUR_PENANDA_MS);
  const lama = await db.collection(KOLEKSI.akunDihapus).where("pada", "<=", batas).select().get();
  if (lama.empty) return 0;
  const penulis = new PenulisMassal(db);
  for (const d of lama.docs) penulis.hapus(d.ref);
  await penulis.tutup();
  return lama.size;
}
