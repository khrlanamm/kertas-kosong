import { type DocumentData, type DocumentReference, type Firestore, type Transaction } from "firebase-admin/firestore";
import { HttpsError } from "firebase-functions/v2/https";
import { idDokumen } from "../akses.js";
import { KOLEKSI, idSlot, uraiIdPertemuan } from "./skema.js";

/** Pembantu bersama pengendali presensi, absen, dan abstrak: peran seseorang di slot sebuah pertemuan. */

/** `{kelas, mapel, fase}` dari id pertemuan, atau galat `invalid-argument` bila bentuknya salah. */
export function uraiPertemuanAtauGalat(pertemuanId: unknown): { id: string; kelas: string; mapel: string; fase: number } {
  const u = uraiIdPertemuan(pertemuanId);
  if (u === null) throw new HttpsError("invalid-argument", "Pertemuan tidak valid.");
  return { id: pertemuanId as string, ...u };
}

/** Id slot (`{kelas}_{mapel}`) dari id pertemuan. */
export function idSlotDariPertemuan(pertemuanId: unknown): string {
  const u = uraiPertemuanAtauGalat(pertemuanId);
  return idSlot(u.kelas, u.mapel);
}

function uidDiLarik(slot: DocumentData | null | undefined, kolom: "tentorUid" | "fasilitatorUid", uid: string): boolean {
  const larik: unknown = slot?.[kolom];
  return Array.isArray(larik) && larik.includes(uid);
}

/** uid tercantum sebagai fasilitator di dokumen slot. */
export const fasilitatorDiSlot = (slot: DocumentData | null | undefined, uid: string): boolean => uidDiLarik(slot, "fasilitatorUid", uid);

/** uid tercantum sebagai tentor di dokumen slot. */
export const tentorDiSlot = (slot: DocumentData | null | undefined, uid: string): boolean => uidDiLarik(slot, "tentorUid", uid);

/** uid tercantum sebagai tentor atau fasilitator di dokumen slot. */
export const stafDiSlot = (slot: DocumentData | null | undefined, uid: string): boolean => tentorDiSlot(slot, uid) || fasilitatorDiSlot(slot, uid);

/** Baca dokumen slot milik pertemuan (di dalam transaksi bila `tx` diberikan). Null bila tidak ada. */
export async function bacaSlotPertemuan(db: Firestore, programId: string, pertemuanId: string, tx?: Transaction): Promise<DocumentData | null> {
  const ref = db.collection(KOLEKSI.program).doc(idDokumen(programId, "programId")).collection(KOLEKSI.slot).doc(idSlotDariPertemuan(pertemuanId));
  const snap = tx ? await tx.get(ref) : await ref.get();
  return snap.exists ? (snap.data() ?? null) : null;
}

/** Baca dokumen pertemuan. Galat `not-found` ("Pertemuan tidak ditemukan.") bila tidak ada. */
export async function muatPertemuanProgram(
  db: Firestore,
  programId: string,
  pertemuanId: string,
  tx?: Transaction,
): Promise<{ ref: DocumentReference<DocumentData>; data: DocumentData }> {
  uraiPertemuanAtauGalat(pertemuanId);
  const ref = db.collection(KOLEKSI.program).doc(idDokumen(programId, "programId")).collection(KOLEKSI.pertemuan).doc(pertemuanId);
  const snap = tx ? await tx.get(ref) : await ref.get();
  if (!snap.exists) throw new HttpsError("not-found", "Pertemuan tidak ditemukan.");
  return { ref, data: snap.data() ?? {} };
}

/** Pemanggil adalah admin (`pengguna/{uid}.peran == 'admin'`). Tidak melempar bila bukan. */
export async function adalahAdmin(db: Firestore, uid: string): Promise<boolean> {
  const snap = await db.collection(KOLEKSI.pengguna).doc(uid).get();
  return snap.exists && snap.get("peran") === "admin";
}
