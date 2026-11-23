import { type DocumentData, type DocumentReference, type Firestore, type Transaction } from "firebase-admin/firestore";
import { HttpsError } from "firebase-functions/v2/https";
import { idDokumen } from "../../akses.js";
import { KOLEKSI } from "../skema.js";

/** Pembantu bersama pengendali `kelolaProgram`, `hapusProgram`, dan turunannya. */

/** Referensi dokumen program. `programId` harus lolos `idDokumen`. */
export function refProgram(db: Firestore, programId: unknown): DocumentReference<DocumentData> {
  return db.collection(KOLEKSI.program).doc(idDokumen(programId, "programId"));
}

/** Baca dokumen program (di dalam transaksi bila `tx` diberikan). Galat `not-found` bila tidak ada. */
export async function muatProgram(
  db: Firestore,
  programId: unknown,
  tx?: Transaction,
): Promise<{ ref: DocumentReference<DocumentData>; data: DocumentData }> {
  const ref = refProgram(db, programId);
  const snap = tx ? await tx.get(ref) : await ref.get();
  if (!snap.exists) throw new HttpsError("not-found", "Program tidak ditemukan.");
  return { ref, data: snap.data() ?? {} };
}

/** Program yang sedang dihapus atau sudah selesai tidak bisa diubah (kontrak bagian 5). */
export function wajibBisaDiubah(data: DocumentData): void {
  if (data.status === "dihapus") throw new HttpsError("failed-precondition", "Program sedang dihapus.");
  if (data.status === "selesai") throw new HttpsError("failed-precondition", "Program yang sudah selesai tidak bisa diubah.");
}

/** Aksi khusus bimbel ditolak untuk seminar. */
export function wajibBimbel(data: DocumentData): void {
  if (data.jenis !== "bimbel") throw new HttpsError("failed-precondition", "Fitur ini hanya untuk program bimbel.");
}

/** Milidetik dari Timestamp Firestore (atau objek ber-`toMillis`), angka terhingga, atau null. */
export function ms(v: unknown): number | null {
  if (typeof v === "number") return Number.isFinite(v) ? v : null;
  if (typeof v === "object" && v !== null && typeof (v as { toMillis?: unknown }).toMillis === "function") {
    const n = (v as { toMillis: () => number }).toMillis();
    return Number.isFinite(n) ? n : null;
  }
  return null;
}
