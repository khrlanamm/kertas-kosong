// Bantuan bersama untuk tes alur di emulator.
import { deleteApp, initializeApp } from "firebase/app";
import { connectAuthEmulator, createUserWithEmailAndPassword, getAuth } from "firebase/auth";
import { connectFirestoreEmulator, doc, getFirestore, setDoc } from "firebase/firestore";
import { connectFunctionsEmulator, getFunctions, httpsCallable } from "firebase/functions";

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

/** Daftarkan akun dengan profil lengkap. Email langsung terverifikasi, kecuali diminta lain. */
export async function daftarAkun(project, klien, email, { terverifikasi = true } = {}) {
  const { user } = await createUserWithEmailAndPassword(klien.auth, email, "rahasia123");
  if (terverifikasi) await tandaiTerverifikasi(project, user);
  await setDoc(doc(klien.db, `pengguna/${user.uid}`), {
    nama: "Adik Pejuang",
    email,
    peran: "siswa",
    sekolah: "SMAN 1 Dukun",
    kelas: "Kelas XII",
    kota: "Gresik",
    setujuData: true,
  });
  return user.uid;
}
