// Pembersihan uji beban: hanya menghapus yang tercatat di manifest, lalu memastikan tidak ada sisa.
import { getAuth } from "firebase-admin/auth";
import { getFirestore } from "firebase-admin/firestore";
import { PENANDA } from "./semai.mjs";

/** Pola email akun uji beban. Akun lain tidak pernah dihapus, walau uid-nya ada di manifest. */
const EMAIL_UJI = /^beban-\d{8}-\d{6}-\d{3}@example\.com$/;

/**
 * Hapus semua yang dibuat satu jalan: sesi dan tryout, program (beserta pertemuan, absen, skor, pendaftar), keanggotaan,
 * profil, dan akun Auth. Aman diulang. Mengembalikan hasil `periksaBersih`.
 */
export async function bersihkan(ling, manifest, { log = () => {} } = {}) {
  const db = getFirestore(ling.appAdmin);
  const auth = getAuth(ling.appAdmin);
  const { programId, ujian, akun } = manifest.isi;

  // Lengkapi uid akun yang dibuat tetapi belum sempat dicatat (proses berhenti tepat sesudah createUser).
  for (const a of akun) {
    if (a.uid || !EMAIL_UJI.test(a.email)) continue;
    const u = await auth.getUserByEmail(a.email).catch(() => null);
    if (u) {
      a.uid = u.uid;
      manifest.simpan();
    }
  }
  const uidUji = akun.filter((a) => a.uid && EMAIL_UJI.test(a.email));

  const penulis = db.bulkWriter();
  penulis.onWriteError((e) => e.failedAttempts < 5);
  for (const U of ujian) {
    const sesi = await db.collection("sesi").where("ujianId", "==", U).get();
    const jalur = new Set(sesi.docs.map((d) => d.ref.path));
    for (const a of uidUji) jalur.add(`sesi/${U}_${a.uid}`);
    await Promise.all([...jalur].map((j) => db.recursiveDelete(db.doc(j), penulis)));
    const dok = await db.doc(`ujian/${U}`).get();
    if (dok.exists && dok.get("dibuatOleh") !== PENANDA) throw new Error(`ujian/${U} bukan buatan uji beban; tidak dihapus.`);
    await db.recursiveDelete(db.doc(`ujian/${U}`), penulis);
    log(`tryout ${U} dan ${jalur.size} sesi dihapus`);
  }
  if (programId) {
    const dok = await db.doc(`program/${programId}`).get();
    if (dok.exists && (dok.get("uji") !== true || dok.get("dibuatOleh") !== PENANDA)) throw new Error(`program/${programId} bukan buatan uji beban; tidak dihapus.`);
    await db.recursiveDelete(db.doc(`program/${programId}`), penulis);
    log(`program ${programId} dihapus`);
  }

  for (const a of uidUji) {
    const anggota = await db.doc(`keanggotaan/${a.uid}`).get();
    if (anggota.exists && anggota.get("programId") === programId) penulis.delete(anggota.ref);
    const profil = await db.doc(`pengguna/${a.uid}`).get();
    if (profil.exists && profil.get("email") === a.email) penulis.delete(profil.ref);
  }
  await penulis.close();

  // Akun Auth: hanya yang emailnya persis email uji di manifest.
  const hapus = [];
  for (let i = 0; i < uidUji.length; i += 100) {
    const { users } = await auth.getUsers(uidUji.slice(i, i + 100).map((a) => ({ uid: a.uid })));
    for (const u of users) if (uidUji.some((a) => a.uid === u.uid && a.email === u.email)) hapus.push(u.uid);
  }
  for (let i = 0; i < hapus.length; i += 1000) {
    const r = await auth.deleteUsers(hapus.slice(i, i + 1000));
    if (r.failureCount > 0) throw new Error(`${r.failureCount} akun Auth gagal dihapus`);
  }
  log(`${hapus.length} akun dan profil dihapus`);

  const bersih = await periksaBersih(ling, manifest);
  if (bersih.lulus) {
    manifest.isi.dibersihkan = new Date().toISOString();
    manifest.simpan();
  }
  return bersih;
}

/** Pastikan tidak ada sisa: program, tryout, sesi, keanggotaan, profil, dan akun Auth milik jalan ini. */
export async function periksaBersih(ling, manifest) {
  const db = getFirestore(ling.appAdmin);
  const auth = getAuth(ling.appAdmin);
  const { programId, ujian, akun } = manifest.isi;
  const sisa = [];
  if (programId) {
    if ((await db.doc(`program/${programId}`).get()).exists) sisa.push(`program/${programId}`);
    const n = (await db.collection("keanggotaan").where("programId", "==", programId).count().get()).data().count;
    if (n > 0) sisa.push(`${n} keanggotaan`);
    for (const sub of ["pertemuan", "absen", "skor", "pendaftar"]) {
      const m = (await db.collection(`program/${programId}/${sub}`).count().get()).data().count;
      if (m > 0) sisa.push(`${m} program/${programId}/${sub}`);
    }
  }
  for (const U of ujian) {
    if ((await db.doc(`ujian/${U}`).get()).exists) sisa.push(`ujian/${U}`);
    const n = (await db.collection("sesi").where("ujianId", "==", U).count().get()).data().count;
    if (n > 0) sisa.push(`${n} sesi ${U}`);
  }
  const uid = akun.filter((a) => a.uid).map((a) => a.uid);
  let profil = 0;
  let akunAuth = 0;
  for (let i = 0; i < uid.length; i += 100) {
    const bagian = uid.slice(i, i + 100);
    profil += (await db.getAll(...bagian.map((u) => db.doc(`pengguna/${u}`)))).filter((d) => d.exists).length;
    akunAuth += (await auth.getUsers(bagian.map((u) => ({ uid: u })))).users.length;
  }
  for (const a of akun.filter((x) => !x.uid)) if (await auth.getUserByEmail(a.email).catch(() => null)) akunAuth += 1;
  if (profil > 0) sisa.push(`${profil} profil pengguna`);
  if (akunAuth > 0) sisa.push(`${akunAuth} akun Auth`);
  return { lulus: sisa.length === 0, sisa };
}
