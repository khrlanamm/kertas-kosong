// Bantuan bersama untuk tes alur di emulator.
import { deleteApp, initializeApp } from "firebase/app";
import { connectAuthEmulator, createUserWithEmailAndPassword, getAuth } from "firebase/auth";
import { connectFirestoreEmulator, doc, getFirestore, serverTimestamp, setDoc } from "firebase/firestore";
import { connectFunctionsEmulator, getFunctions, httpsCallable } from "firebase/functions";
import { profilLengkap } from "./bantu-profil.mjs";

/** Tandai email akun terverifikasi di emulator Auth, lalu perbarui token pengguna. */
export async function tandaiTerverifikasi(project, user) {
  const alamat = `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/projects/${project}/accounts:update`;
  const hasil = await fetch(alamat, {
    method: "POST",
    headers: { "Content-Type": "application/json", Authorization: "Bearer owner" },
    body: JSON.stringify({ localId: user.uid, emailVerified: true }),
  });
  if (!hasil.ok) throw new Error(`Gagal menandai email terverifikasi: ${hasil.status}`);
  await user.reload();
  await user.getIdToken(true);
}

/** Buat klien Firebase terhubung ke emulator. Tutup semuanya dengan `tutupKlien`. */
export function buatKlien(project, nama, daftar) {
  const app = initializeApp({ apiKey: "demo", projectId: project, authDomain: `${project}.firebaseapp.com` }, nama);
  daftar.push(app);
  const auth = getAuth(app);
  connectAuthEmulator(auth, `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}`, { disableWarnings: true });
  const db = getFirestore(app);
  const [host, port] = process.env.FIRESTORE_EMULATOR_HOST.split(":");
  connectFirestoreEmulator(db, host, Number(port));
  const fungsi = getFunctions(app, "asia-southeast2");
  connectFunctionsEmulator(fungsi, "127.0.0.1", 5001);
  return { auth, db, panggil: (n, d) => httpsCallable(fungsi, n)(d).then((r) => r.data) };
}

export const tutupKlien = (daftar) => Promise.all(daftar.map((a) => deleteApp(a)));

/** Pas foto JPEG kecil (tanda tangan JPEG + isi) dalam bentuk kiriman `ambilFoto.akunSimpan`. */
export const BYTE_FOTO = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46, 0x00, 0x01]), Buffer.alloc(1024, 7)]);
export const FOTO = { tipe: "image/jpeg", base64: BYTE_FOTO.toString("base64") };

/**
 * Daftarkan akun dengan profil lengkap dan foto profil, siap mendaftar program (A-160, A-162).
 * Email langsung terverifikasi, kecuali diminta lain. `foto`: true (foto bawaan), false (tanpa foto), atau `{tipe, base64}`.
 * Foto diunggah lewat fungsi, jadi akun yang belum terverifikasi tidak punya foto; panggil `unggahFoto` setelah memverifikasinya.
 */
export async function daftarAkun(project, klien, email, { terverifikasi = true, jenjang = "sma", profil = {}, foto = true } = {}) {
  const { user } = await createUserWithEmailAndPassword(klien.auth, email, "rahasia123");
  if (terverifikasi) await tandaiTerverifikasi(project, user);
  await setDoc(doc(klien.db, `pengguna/${user.uid}`), { ...profilLengkap(jenjang, profil), email: user.email, peran: "siswa", dibuat: serverTimestamp(), diperbarui: serverTimestamp() });
  if (foto && terverifikasi) await unggahFoto(klien, foto === true ? FOTO : foto);
  return user.uid;
}

export const unggahFoto = (klien, foto = FOTO) => klien.panggil("ambilFoto", { aksi: "akunSimpan", foto });
