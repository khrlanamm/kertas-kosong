// Target uji beban: emulator lokal atau proyek produksi, dengan pengaman supaya tidak salah proyek.
import { readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { cert, initializeApp } from "firebase-admin/app";

export const PROYEK_EMULATOR = "demo-kertas-kosong";
export const WILAYAH = "asia-southeast2";

/** Akar repo (dua tingkat di atas `functions/scripts/uji-beban`). */
export const AKAR = resolve(dirname(fileURLToPath(import.meta.url)), "../../..");

/** Variabel yang menandakan emulator aktif. Target produksi menolak berjalan bila salah satunya ada. */
const VARIABEL_EMULATOR = ["FIRESTORE_EMULATOR_HOST", "FIREBASE_AUTH_EMULATOR_HOST", "FIREBASE_STORAGE_EMULATOR_HOST", "FUNCTIONS_EMULATOR_HOST"];

/** Galat pemakaian atau lingkungan: CLI keluar dengan kode 2, tanpa menyentuh data. */
export class GalatPakai extends Error {}

/**
 * Siapkan aplikasi Admin dan konfigurasi klien untuk target.
 * - emulator: butuh emulator Auth dan Firestore aktif, proyek berawalan `demo-`.
 * - produksi: butuh `proyek` eksplisit, `sayaPaham`, tanpa variabel emulator, dan kredensial service account
 *   `secrets/firebase-adminsdk.json` yang proyeknya sama.
 */
export function siapkanLingkungan({ target, proyek, sayaPaham = false }) {
  const namaApp = `uji-beban-admin-${process.pid}-${Date.now()}`;
  if (target === "emulator") {
    if (!process.env.FIRESTORE_EMULATOR_HOST || !process.env.FIREBASE_AUTH_EMULATOR_HOST) {
      throw new GalatPakai("Target emulator butuh emulator Auth dan Firestore yang aktif.");
    }
    const p = proyek ?? PROYEK_EMULATOR;
    if (!p.startsWith("demo-")) throw new GalatPakai(`Target emulator hanya untuk proyek demo-*, bukan ${p}.`);
    const [hostFungsi, portFungsi] = (process.env.UJI_BEBAN_FUNGSI_HOST ?? "127.0.0.1:5001").split(":");
    return {
      target,
      proyek: p,
      appAdmin: initializeApp({ projectId: p }, namaApp),
      configKlien: { apiKey: "demo", projectId: p, authDomain: `${p}.firebaseapp.com` },
      emulator: {
        auth: `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}`,
        firestore: process.env.FIRESTORE_EMULATOR_HOST.split(":"),
        fungsi: [hostFungsi, Number(portFungsi)],
      },
      // Emulator fungsi satu proses dan lambat saat serentak; latensinya tidak diukur, jadi batas waktunya longgar.
      batasAbsenMs: 120_000,
      batasTryoutMs: 120_000,
    };
  }

  if (target !== "produksi") throw new GalatPakai(`Target tidak dikenal: ${target}. Pakai emulator atau produksi.`);
  const aktif = VARIABEL_EMULATOR.filter((v) => process.env[v]);
  if (aktif.length > 0) throw new GalatPakai(`Target produksi menolak berjalan saat variabel emulator aktif: ${aktif.join(", ")}.`);
  if (!proyek) throw new GalatPakai("Target produksi wajib --proyek=<id-proyek>.");
  if (proyek.startsWith("demo-")) throw new GalatPakai("Proyek demo-* hanya untuk emulator.");
  if (!sayaPaham) {
    throw new GalatPakai("Target produksi wajib --saya-paham: alat ini membuat akun dan data uji sungguhan di produksi, lalu menghapusnya.");
  }

  let sa;
  try {
    sa = JSON.parse(readFileSync(join(AKAR, "secrets/firebase-adminsdk.json"), "utf8"));
  } catch {
    throw new GalatPakai("Kredensial secrets/firebase-adminsdk.json tidak bisa dibaca.");
  }
  if (sa.project_id !== proyek) throw new GalatPakai(`Kredensial untuk proyek ${sa.project_id}, bukan ${proyek}.`);

  let env;
  try {
    env = JSON.parse(readFileSync(join(AKAR, "apps/portal/env/produksi.json"), "utf8"));
  } catch {
    throw new GalatPakai("Konfigurasi klien apps/portal/env/produksi.json tidak bisa dibaca.");
  }
  if (env.FIREBASE_PROJECT_ID !== proyek) throw new GalatPakai(`apps/portal/env/produksi.json untuk proyek ${env.FIREBASE_PROJECT_ID}, bukan ${proyek}.`);

  return {
    target,
    proyek,
    appAdmin: initializeApp({ credential: cert(sa), projectId: proyek }, namaApp),
    configKlien: {
      apiKey: env.FIREBASE_API_KEY,
      authDomain: env.FIREBASE_AUTH_DOMAIN,
      projectId: env.FIREBASE_PROJECT_ID,
      appId: env.FIREBASE_APP_ID,
      storageBucket: env.FIREBASE_STORAGE_BUCKET,
      messagingSenderId: env.FIREBASE_MESSAGING_SENDER_ID,
    },
    emulator: null,
    // Sama dengan batas klien portal: absen 20 detik (fungsi_bimbel.dart), tryout 120 detik (fungsi.dart).
    batasAbsenMs: 20_000,
    batasTryoutMs: 120_000,
  };
}
