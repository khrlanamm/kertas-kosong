import { FieldValue, getFirestore, type DocumentReference, type DocumentData, type Firestore } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { bungkusTransaksi, idDokumen, wajibAdmin, wajibMasuk } from "../../akses.js";
import { KOLEKSI, periksaMasukan, uraiIdPertemuan, type KeluaranProgramTurunkanRekaman, type MasukanProgramTurunkanRekaman } from "../skema.js";
import { muatProgram, wajibBimbel } from "./umum.js";

/** Ukuran potongan pertemuan per transaksi (jauh di bawah batas 500 penulisan). */
const POTONGAN_PERTEMUAN = 200;

/** `linkRekaman` perlu dikosongkan bila ada isinya (bukan undefined, null, atau teks kosong). */
function adaRekaman(v: unknown): boolean {
  return v !== undefined && v !== null && v !== "";
}

/**
 * Kosongkan `linkRekaman` pertemuan yang masih berisi; mengembalikan jumlah yang diubah. Satu transaksi per potongan.
 * `uid` adalah pelaku yang dicatat di `diperbaruiOleh`; null untuk pekerjaan terjadwal (`retensi`), supaya tidak ada uid
 * orang yang tercatat untuk tindakan sistem.
 */
async function kosongkanPertemuan(db: Firestore, refs: DocumentReference<DocumentData>[], uid: string | null): Promise<number> {
  return bungkusTransaksi(() =>
    db.runTransaction(async (tx) => {
      const snaps = await tx.getAll(...refs);
      let diubah = 0;
      for (const s of snaps) {
        if (!s.exists || !adaRekaman(s.get("linkRekaman"))) continue;
        tx.update(s.ref, { linkRekaman: "", diperbarui: FieldValue.serverTimestamp(), diperbaruiOleh: uid });
        diubah += 1;
      }
      return diubah;
    }),
  );
}

/**
 * Turunkan rekaman SELURUH program: kosongkan `linkRekaman` semua pertemuannya (potongan 200 per transaksi), lalu periksa
 * bahwa program masih ada dan bukan `dihapus` (galat `not-found` atau `failed-precondition`). Dipakai oleh aksi
 * `turunkanRekaman` (admin, `oleh` = uid admin) dan oleh `retensi` (terjadwal, `oleh` = null). Mengembalikan jumlah pertemuan
 * yang tautannya benar-benar dikosongkan; panggilan ulang menghasilkan 0 (idempoten).
 *
 * `program.rekamanDiturunkan` (jam server) hanya diisi untuk `retensi`: artinya jadwal 12 bulan sudah dilaksanakan (A-219).
 * Penurunan manual tidak mengisinya, supaya rekaman yang ditempel sesudahnya tetap diturunkan pada waktunya.
 */
export async function turunkanRekamanProgram(db: Firestore, ref: DocumentReference<DocumentData>, oleh: string | null): Promise<number> {
  const semua = await ref.collection(KOLEKSI.pertemuan).select().get();
  let diturunkan = 0;
  for (let i = 0; i < semua.docs.length; i += POTONGAN_PERTEMUAN) {
    diturunkan += await kosongkanPertemuan(
      db,
      semua.docs.slice(i, i + POTONGAN_PERTEMUAN).map((d) => d.ref),
      oleh,
    );
  }
  await bungkusTransaksi(() =>
    db.runTransaction(async (tx) => {
      const snap = await tx.get(ref);
      if (!snap.exists) throw new HttpsError("not-found", "Program tidak ditemukan.");
      if (snap.get("status") === "dihapus") throw new HttpsError("failed-precondition", "Program sedang dihapus.");
      if (oleh === null) tx.update(ref, { rekamanDiturunkan: FieldValue.serverTimestamp() });
    }),
  );
  return diturunkan;
}

/**
 * Admin: turunkan rekaman dari portal (kontrak bagian 8.3). Mengosongkan `linkRekaman` satu pertemuan (`pertemuanId`) atau
 * semua pertemuan program. Jadwal 12 bulan `retensi` tetap berjalan sesudahnya (A-219). Keluaran `{diturunkan}` = jumlah
 * pertemuan yang tautannya benar-benar dikosongkan, jadi panggilan ulang menghasilkan 0 (idempoten).
 * Boleh pada program `selesai` (kasus pemakaiannya); program `dihapus` ditolak.
 */
export async function turunkanRekaman(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  await wajibAdmin(uid);
  const galat = periksaMasukan("kelolaProgram", req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0] as string);

  const masukan = req.data as MasukanProgramTurunkanRekaman;
  const db = getFirestore();
  const { ref, data: program } = await muatProgram(db, masukan.programId);
  wajibBimbel(program);
  if (program.status === "dihapus") throw new HttpsError("failed-precondition", "Program sedang dihapus.");

  if (masukan.pertemuanId !== undefined) {
    const pertemuanId = idDokumen(masukan.pertemuanId, "pertemuanId");
    if (uraiIdPertemuan(pertemuanId) === null) throw new HttpsError("invalid-argument", "Parameter pertemuanId tidak valid.");
    const refPertemuan = ref.collection(KOLEKSI.pertemuan).doc(pertemuanId);
    if (!(await refPertemuan.get()).exists) throw new HttpsError("not-found", "Pertemuan tidak ditemukan.");
    const hasil: KeluaranProgramTurunkanRekaman = { diturunkan: await kosongkanPertemuan(db, [refPertemuan], uid) };
    return hasil;
  }

  const hasil: KeluaranProgramTurunkanRekaman = { diturunkan: await turunkanRekamanProgram(db, ref, uid) };
  return hasil;
}
