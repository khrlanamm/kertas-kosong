import { Timestamp, type DocumentData, type DocumentReference, type Firestore } from "firebase-admin/firestore";
import { refProgram } from "../program/umum.js";
import { KOLEKSI } from "../skema.js";
import { rencanaKabarJadwal, type MasukanKabarJadwal } from "./murni.js";

/** Penulis yang cukup untuk kabar otomatis: `Transaction`, `WriteBatch`, atau `BulkWriter`. */
export interface PenulisKabar {
  set(ref: DocumentReference<DocumentData>, data: DocumentData): unknown;
}

/**
 * Tulis kabar program otomatis untuk jadwal yang digeser (kontrak bagian 4.17, A-130), dipakai `geserJadwal` (M1) di
 * dalam transaksinya: info terbit tanpa popup untuk kelas pertemuan itu, `sumber: 'jadwal'`, `rujukan: pertemuanId`.
 * Mengembalikan id kabar. Melempar `Error` bila judul atau isi tidak lolos skema (judul 3..120 setelah dipangkas).
 */
export function tulisKabarJadwal(penulis: PenulisKabar, db: Firestore, programId: string, m: MasukanKabarJadwal): string {
  const { id, data } = rencanaKabarJadwal(m);
  const t = (ms: number) => Timestamp.fromMillis(ms);
  penulis.set(refProgram(db, programId).collection(KOLEKSI.kabar).doc(id), {
    ...data,
    mulai: t(data.mulai),
    sampai: data.sampai === null ? null : t(data.sampai),
    dibuat: t(data.dibuat),
    diperbarui: t(data.diperbarui),
    terbitPada: t(data.terbitPada),
  });
  return id;
}
