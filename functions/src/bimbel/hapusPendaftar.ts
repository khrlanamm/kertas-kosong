import { FieldValue, getFirestore, Timestamp } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";

const db = () => getFirestore();

function idValid(v: unknown): string {
  if (typeof v !== "string" || v.length === 0 || v.length > 200 || v.includes("/")) {
    throw new HttpsError("invalid-argument", "Program tidak valid.");
  }
  return v;
}

/**
 * Admin: hapus data pendaftar program yang pendaftarannya sudah ditutup, sesuai masa simpan di
 * kebijakan privasi. Data yang disalin `daftarProgram` ke profil ikut dikosongkan.
 */
export const hapusPendaftarProgram = onCall({ timeoutSeconds: 300 }, async (req) => {
  if (!req.auth) throw new HttpsError("unauthenticated", "Silakan masuk terlebih dahulu.");
  const admin = await db().doc(`pengguna/${req.auth.uid}`).get();
  if (admin.get("peran") !== "admin") throw new HttpsError("permission-denied", "Hanya admin yang boleh melakukan ini.");

  const refProgram = db().doc(`program/${idValid(req.data?.programId)}`);
  const program = await refProgram.get();
  if (!program.exists) throw new HttpsError("not-found", "Program tidak ditemukan.");
  if (Date.now() < (program.get("tutup") as Timestamp).toMillis()) {
    throw new HttpsError("failed-precondition", "Data pendaftar bisa dihapus setelah pendaftaran ditutup.");
  }

  const pendaftar = await refProgram.collection("pendaftar").get();
  const kosong = FieldValue.delete();
  const penulis = db().bulkWriter();
  const tulisan: Promise<unknown>[] = [];
  for (const d of pendaftar.docs) {
    tulisan.push(
      penulis.delete(d.ref),
      penulis.update(db().doc(`pengguna/${d.id}`), {
        noHp: kosong,
        alamat: kosong,
        tanggalLahir: kosong,
        eligibleSnbp: kosong,
        nomorSnbp: kosong,
        minat: kosong,
        wali: kosong,
      }),
    );
  }
  tulisan.push(penulis.update(refProgram, { jumlahPendaftar: 0, dataDihapus: FieldValue.serverTimestamp() }));
  await Promise.all([...tulisan, penulis.close()]);
  return { dihapus: pendaftar.size };
});
