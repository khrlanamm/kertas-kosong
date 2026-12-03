// Klien Firebase Web SDK per akun uji, seperti satu ponsel peserta: Auth, Firestore, dan callable.
import { deleteApp, initializeApp } from "firebase/app";
import { connectAuthEmulator, getAuth, signInWithEmailAndPassword } from "firebase/auth";
import { connectFirestoreEmulator, deleteField, doc, FieldPath, getFirestore, updateDoc } from "firebase/firestore";
import { connectFunctionsEmulator, getFunctions, httpsCallable } from "firebase/functions";
import { kodeGalat } from "./ukur.mjs";
import { WILAYAH } from "./lingkungan.mjs";

const tidur = (ms) => new Promise((r) => setTimeout(r, ms));

/** Masuk dengan sandi; ulangi dengan jeda bila Auth membatasi laju atau jaringan terganggu. */
async function masuk(auth, email, sandi) {
  for (let coba = 0; ; coba++) {
    try {
      return await signInWithEmailAndPassword(auth, email, sandi);
    } catch (e) {
      const kode = kodeGalat(e);
      if (coba >= 5 || !["too-many-requests", "network-request-failed", "internal-error"].includes(kode)) throw e;
      await tidur(1000 * 2 ** coba + Math.random() * 500);
    }
  }
}

/** Tutup semua aplikasi klien (menghentikan koneksi Firestore). */
export const tutupKlien = (apps) => Promise.allSettled(apps.map((app) => deleteApp(app)));

/**
 * Buat klien untuk tiap akun lalu masuk, 10 akun sekaligus. Aplikasi yang dibuat masuk ke `apps` milik pemanggil,
 * supaya tetap bisa ditutup walau proses masuk gagal di tengah. Tiap klien:
 * - `panggil(nama, data, batasMs)`: callable di wilayah fungsi.
 * - `tulisJawaban(jalur, soalId, nilai)` dan `tulisRagu(jalur, soalId)`: `update` satu kolom seperti portal (repo.dart).
 */
export async function masukSemua(ling, akun, apps, { log = () => {} } = {}) {
  const semua = [];
  for (let awal = 0; awal < akun.length; awal += 10) {
    const kelompok = await Promise.all(
      akun.slice(awal, awal + 10).map(async (a) => {
        const app = initializeApp(ling.configKlien, `uji-beban-${a.uid}`);
        const auth = getAuth(app);
        const db = getFirestore(app);
        const fungsi = getFunctions(app, WILAYAH);
        if (ling.emulator) {
          connectAuthEmulator(auth, ling.emulator.auth, { disableWarnings: true });
          connectFirestoreEmulator(db, ling.emulator.firestore[0], Number(ling.emulator.firestore[1]));
          connectFunctionsEmulator(fungsi, ling.emulator.fungsi[0], ling.emulator.fungsi[1]);
        }
        apps.push(app);
        const { user } = await masuk(auth, a.email, a.sandi);
        const token = await user.getIdTokenResult();
        if (token.claims.email_verified !== true) throw new Error(`Token ${a.email} tanpa email_verified`);
        return {
          ...a,
          app,
          panggil: (nama, data, batasMs) => httpsCallable(fungsi, nama, { timeout: batasMs })(data).then((r) => r.data),
          tulisJawaban: (jalur, soalId, nilai) => updateDoc(doc(db, jalur), new FieldPath("jawaban", soalId), nilai ?? deleteField()),
          tulisRagu: (jalur, soalId) => updateDoc(doc(db, jalur), new FieldPath("ragu", soalId), true),
        };
      }),
    );
    log(`akun masuk: ${Math.min(awal + 10, akun.length)}/${akun.length}`);
    semua.push(...kelompok);
  }
  return semua;
}
