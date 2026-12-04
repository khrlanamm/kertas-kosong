import type { DocumentData, DocumentReference, DocumentSnapshot, Firestore, Transaction } from "firebase-admin/firestore";
import { idDokumen } from "../../akses.js";
import { fasilitatorDiSlot } from "../peranSlot.js";
import { refProgram } from "../program/umum.js";
import { DOKUMEN_KUNCI, KOLEKSI, idSlot } from "../skema.js";

/**
 * Pembacaan konteks untuk aksi staf atas absen (`buka`, `tutup`, `kodeAbsen`): siapa pemanggil (admin atau fasilitator
 * slot pertemuan itu), program, pertemuan, dan rahasia. Satu putaran jaringan (`getAll`); di dalam transaksi bila `tx` ada.
 */

export interface MasukanKonteks {
  uid: string;
  programId: string;
  pertemuanId: string;
  /** Kelas dan mapel dari id pertemuan (menentukan slot). */
  kelas: string;
  mapel: string;
}

export interface KonteksStaf {
  admin: boolean;
  fasilitator: boolean;
  program: DocumentData | null;
  pertemuan: DocumentData | null;
  rahasia: DocumentData | null;
  ref: { pertemuan: DocumentReference; rahasia: DocumentReference };
}

const dok = (s: DocumentSnapshot): DocumentData | null => (s.exists ? (s.data() ?? null) : null);

export async function bacaKonteksStaf(db: Firestore, m: MasukanKonteks, tx?: Transaction): Promise<KonteksStaf> {
  const program = refProgram(db, m.programId);
  const pertemuan = program.collection(KOLEKSI.pertemuan).doc(m.pertemuanId);
  const rahasia = pertemuan.collection(KOLEKSI.rahasia).doc(DOKUMEN_KUNCI);
  const slot = program.collection(KOLEKSI.slot).doc(idSlot(m.kelas, m.mapel));
  const pengguna = db.collection(KOLEKSI.pengguna).doc(idDokumen(m.uid, "uid"));
  const refs = [pengguna, slot, program, pertemuan, rahasia];
  const [sPengguna, sSlot, sProgram, sPertemuan, sRahasia] = tx ? await tx.getAll(...refs) : await db.getAll(...refs);
  return {
    admin: sPengguna.exists && sPengguna.get("peran") === "admin",
    fasilitator: fasilitatorDiSlot(dok(sSlot), m.uid),
    program: dok(sProgram),
    pertemuan: dok(sPertemuan),
    rahasia: dok(sRahasia),
    ref: { pertemuan, rahasia },
  };
}

/** Konteks `kodeAbsen` seminar: pemanggil admin atau bukan, program, dan rahasia seminar `program/{pid}/rahasia/kunci`. */
export interface KonteksSeminar {
  admin: boolean;
  program: DocumentData | null;
  rahasia: DocumentData | null;
}

/** Satu `getAll` (satu pembacaan konsisten): profil pemanggil, program, dan rahasia seminar. Tanpa penulisan. */
export async function bacaKonteksSeminar(db: Firestore, m: { uid: string; programId: string }): Promise<KonteksSeminar> {
  const program = refProgram(db, m.programId);
  const rahasia = program.collection(KOLEKSI.rahasia).doc(DOKUMEN_KUNCI);
  const pengguna = db.collection(KOLEKSI.pengguna).doc(idDokumen(m.uid, "uid"));
  const [sPengguna, sProgram, sRahasia] = await db.getAll(pengguna, program, rahasia);
  return { admin: sPengguna.exists && sPengguna.get("peran") === "admin", program: dok(sProgram), rahasia: dok(sRahasia) };
}
