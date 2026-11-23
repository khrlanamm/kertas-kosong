import { getFirestore } from "firebase-admin/firestore";
import { error as catatGalat } from "firebase-functions/logger";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { idDokumen, wajibAdmin, wajibMasuk } from "../../akses.js";
import { muatPertemuanProgram, uraiPertemuanAtauGalat } from "../peranSlot.js";
import { muatProgram } from "../program/umum.js";
import { CALLABLE, periksaMasukan, type KeluaranPresensiResetCoba, type MasukanPresensiResetCoba } from "../skema.js";
import { koleksiCoba, potong, wajibProgramBimbelBelumDihapus } from "./umum.js";

/** Dokumen per batch hapus (batas Firestore 500 tulisan per batch). */
const UKURAN_BATCH = 400;

/** Galat NOT_FOUND Firestore (gRPC 5 atau teksnya), mis. menghapus dokumen yang tidak ada dengan prasyarat `exists`. */
function tidakAda(galat: unknown): boolean {
  const kode = typeof galat === "object" && galat !== null ? (galat as { code?: unknown }).code : undefined;
  return kode === 5 || kode === "not-found" || kode === "NOT_FOUND";
}

/**
 * `kelolaPresensi.resetCoba` (admin; kontrak 8.6, bagian 4.13): hapus penghitung percobaan kode 6 digit satu peserta
 * (`uid`) atau semua peserta di pertemuan itu, supaya yang terkunci bisa mencoba lagi. Keluaran `{direset: n}` = dokumen
 * `coba` yang benar-benar dihapus; mengulang aman (jawabannya 0). Program harus aktif dan pertemuan harus ada; jadwal dan
 * jendela waktu tidak dipersyaratkan.
 */
export async function resetCoba(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  await wajibAdmin(uid);
  const galat = periksaMasukan(CALLABLE.kelolaPresensi, req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0]);
  const masukan = req.data as MasukanPresensiResetCoba;
  const programId = idDokumen(masukan.programId, "programId");

  const db = getFirestore();
  const { data: program } = await muatProgram(db, programId);
  wajibProgramBimbelBelumDihapus(program);
  const pertemuanId = idDokumen(uraiPertemuanAtauGalat(masukan.pertemuanId).id, "pertemuanId");
  await muatPertemuanProgram(db, programId, pertemuanId);
  const koleksi = koleksiCoba(db, programId, pertemuanId);

  let direset = 0;
  try {
    if (masukan.uid !== undefined) {
      try {
        await koleksi.doc(idDokumen(masukan.uid, "uid")).delete({ exists: true });
        direset = 1;
      } catch (g) {
        if (!tidakAda(g)) throw g;
      }
    } else {
      const snap = await koleksi.select().get();
      for (const bagian of potong(snap.docs, UKURAN_BATCH)) {
        const batch = db.batch();
        for (const d of bagian) batch.delete(d.ref);
        await batch.commit();
        direset += bagian.length;
      }
    }
  } catch (g) {
    if (g instanceof HttpsError) throw g;
    // Penghapusan terhenti di tengah: yang sudah terhapus tetap terhapus dan mengulang aman (hanya menghapus yang tersisa).
    catatGalat("resetCoba: penghapusan percobaan terhenti", { programId, pertemuanId, direset, galat: g instanceof Error ? g.message : String(g) });
    throw new HttpsError("internal", "Sebagian percobaan belum direset. Coba lagi.");
  }
  const keluaran: KeluaranPresensiResetCoba = { direset };
  return keluaran;
}
