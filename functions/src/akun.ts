import { getAuth } from "firebase-admin/auth";
import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";

const db = () => getFirestore();

/**
 * Hapus akun pengguna beserta profil, pendaftaran, dan hasil tryout-nya. Akun Auth dihapus paling
 * akhir, supaya pengguna masih bisa mengulang jika ada langkah yang gagal.
 */
export const hapusAkunSaya = onCall({ timeoutSeconds: 120 }, async (req) => {
  if (!req.auth) throw new HttpsError("unauthenticated", "Silakan masuk terlebih dahulu.");
  const uid = req.auth.uid;

  const refPengguna = db().doc(`pengguna/${uid}`);
  if ((await refPengguna.get()).get("peran") === "admin") {
    throw new HttpsError("failed-precondition", "Akun admin tidak bisa dihapus. Minta admin lain menurunkan peranmu terlebih dahulu.");
  }

  const [pendaftaran, sesi] = await Promise.all([
    db().collectionGroup("pendaftar").where("uid", "==", uid).get(),
    db().collection("sesi").where("uid", "==", uid).get(),
  ]);

  const batch = db().batch();
  for (const d of pendaftaran.docs) {
    batch.delete(d.ref);
    const program = d.ref.parent.parent;
    if (program) batch.update(program, { jumlahPendaftar: FieldValue.increment(-1) });
  }
  await batch.commit();

  await Promise.all(sesi.docs.map((d) => db().recursiveDelete(d.ref)));
  await refPengguna.delete();
  await getAuth().deleteUser(uid);
  return { dihapus: true };
});
