import { getFirestore } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";

/** Akun email dan kata sandi harus terverifikasi. Akun Google sudah diverifikasi Google. */
export function wajibTerverifikasi(req: CallableRequest) {
  const token = req.auth?.token;
  if (token?.firebase?.sign_in_provider === "password" && token.email_verified !== true) {
    throw new HttpsError("failed-precondition", "Verifikasi email kamu terlebih dahulu.");
  }
}

/** Pemanggil harus sudah masuk. Mengembalikan uid-nya. */
export function wajibMasuk(req: CallableRequest): string {
  const uid = req.auth?.uid;
  if (typeof uid !== "string" || uid === "") {
    throw new HttpsError("unauthenticated", "Silakan masuk terlebih dahulu.");
  }
  return uid;
}

/** Pemanggil harus admin (`pengguna/{uid}.peran == 'admin'`). Profil yang belum ada ditolak. */
export async function wajibAdmin(uid: string): Promise<void> {
  const snap = await getFirestore().doc(`pengguna/${uid}`).get();
  if (!snap.exists) throw new HttpsError("failed-precondition", "Lengkapi profil terlebih dahulu.");
  if (snap.get("peran") !== "admin") {
    throw new HttpsError("permission-denied", "Hanya admin yang boleh melakukan ini.");
  }
}

const POLA_ID_DOKUMEN = /^[A-Za-z0-9][A-Za-z0-9_-]{0,127}$/;

/**
 * Id dokumen yang aman dipakai sebagai segmen jalur Firestore/Storage. Ketat: menolak `.`, `..`,
 * `__x__`, `/`, spasi, dan nilai bukan string.
 */
export function idDokumen(nilai: unknown, nama: string): string {
  if (typeof nilai !== "string" || !POLA_ID_DOKUMEN.test(nilai)) {
    throw new HttpsError("invalid-argument", `Parameter ${nama} tidak valid.`);
  }
  return nilai;
}

/**
 * Daftar masukan harus bebas duplikat pada kunci identitasnya (mis. `uid`, `slotId`). Tanpa `kunci`,
 * unsur daftar sendiri yang dibandingkan (mis. larik id). Unsur yang tidak punya kunci dihitung
 * sama satu dengan yang lain, jadi ikut ditolak.
 */
export function bebasDuplikat(daftar: readonly unknown[], kunci?: string): void {
  const terlihat = new Set<unknown>();
  for (const unsur of daftar) {
    const identitas =
      kunci === undefined
        ? unsur
        : typeof unsur === "object" && unsur !== null
          ? (unsur as Record<string, unknown>)[kunci]
          : undefined;
    if (terlihat.has(identitas)) throw new HttpsError("invalid-argument", "Daftar memuat duplikat.");
    terlihat.add(identitas);
  }
}

/** Kode galat Firestore/gRPC: angka (10 ABORTED, 6 ALREADY_EXISTS) atau teksnya. */
function kodeGalat(galat: unknown): string | number | undefined {
  if (typeof galat !== "object" || galat === null) return undefined;
  const kode = (galat as { code?: unknown }).code;
  return typeof kode === "string" || typeof kode === "number" ? kode : undefined;
}

/**
 * Membungkus pemanggilan transaksi Firestore: transaksi yang dibatalkan (ABORTED, gRPC 10) menjadi
 * `aborted` dan dokumen yang sudah ada (ALREADY_EXISTS, gRPC 6) menjadi `already-exists`. HttpsError
 * dan galat lain diteruskan apa adanya.
 */
export async function bungkusTransaksi<T>(fn: () => Promise<T>): Promise<T> {
  try {
    return await fn();
  } catch (galat) {
    if (galat instanceof HttpsError) throw galat;
    const kode = kodeGalat(galat);
    if (kode === 10 || kode === "aborted" || kode === "ABORTED") {
      throw new HttpsError("aborted", "Server sedang sibuk. Coba lagi.");
    }
    if (kode === 6 || kode === "already-exists" || kode === "ALREADY_EXISTS") {
      throw new HttpsError("already-exists", "Data sudah ada.");
    }
    throw galat;
  }
}
