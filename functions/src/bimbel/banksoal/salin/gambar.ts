// Gambar pada teks soal bank (kontrak bagian 4.15 dan 8.8, A-25). Modul MURNI: tanpa Firebase dan tanpa jam.
//
// Editor menanam gambar sebagai Markdown `![gambar](URL unduhan)`. URL unduhan Firebase Storage berbentuk
// `https://firebasestorage.googleapis.com/v0/b/{bucket}/o/{jalur-terenkode}?alt=media&token={token}`; di emulator
// hostnya `http://{FIREBASE_STORAGE_EMULATOR_HOST}`. Tiga jenis URL gambar:
//  - `bank`    berkas di bucket sendiri pada jalur `bank/{uid}/{berkas}`: disalin server ke `soal/{ujianId}/`.
//  - `situs`   https dari situs sendiri: dibiarkan apa adanya.
//  - `ditolak` https dari host lain (atau bucket lain) yang tidak ditampilkan portal, bukan https (atau berkredensial), atau berkas
//              bucket sendiri di luar `bank/` (termasuk `..`): butir dilewati.

export const GALAT_GAMBAR_SALIN = "Gambar di soal ini tidak bisa disalin. Buka soalnya di bank soal, hapus gambarnya, lalu unggah lagi.";
export const GALAT_GAMBAR_HTTPS = "Gambar harus memakai tautan https.";
export const GALAT_GAMBAR_LUAR = "Gambar dari situs luar tidak tampil di portal. Unggah gambarnya.";

/** Host unduhan Firebase Storage di produksi. */
export const HOST_UNDUHAN = "firebasestorage.googleapis.com";

/** Alamat website, sekarang dan yang lama. Sama dengan yang dipercaya portal (`KebijakanKonten` di apps/portal/lib/widget/konten.dart). */
const HOST_SITUS: readonly string[] = ["kertaskosong.id", "kertas-kosong.web.app"];

/** Paling banyak berkas bank berbeda dalam satu butir (pagar terhadap butir yang sengaja dibuat berat). */
export const GAMBAR_BANK_PER_BUTIR_MAKS = 20;

export interface KonteksGambar {
  /** Nama bucket sendiri; null bila tidak diketahui (semua URL Storage ditolak karena tidak bisa diperiksa). */
  bucket: string | null;
  /** Asal (origin) untuk URL hasil salinan: produksi atau emulator. */
  asal: string;
  /** Host (dengan port) emulator Storage yang dianggap milik sendiri lewat http. Kosong di produksi. */
  hostEmulator: readonly string[];
}

/**
 * Konteks dari lingkungan proses. `FIREBASE_STORAGE_EMULATOR_HOST` hanya ada di emulator; di produksi konteksnya
 * selalu https ke `firebasestorage.googleapis.com`.
 */
export function buatKonteksGambar(bucket: string | null | undefined, env: Readonly<Record<string, string | undefined>>): KonteksGambar {
  const nama = typeof bucket === "string" && bucket !== "" ? bucket : null;
  const emulator = (env.FIREBASE_STORAGE_EMULATOR_HOST ?? "").trim();
  if (emulator === "") return { bucket: nama, asal: `https://${HOST_UNDUHAN}`, hostEmulator: [] };
  const port = emulator.slice(emulator.lastIndexOf(":") + 1);
  const host = new Set([emulator]);
  if (/^\d{1,5}$/.test(port)) for (const alias of ["localhost", "127.0.0.1", "[::1]"]) host.add(`${alias}:${port}`);
  return { bucket: nama, asal: `http://${emulator}`, hostEmulator: [...host] };
}

const PESAN_DITOLAK = { luar: GALAT_GAMBAR_LUAR, tautan: GALAT_GAMBAR_HTTPS, jalur: GALAT_GAMBAR_SALIN } as const;

export type KlasifikasiGambar =
  | { jenis: "situs" }
  | { jenis: "bank"; path: string }
  | { jenis: "ditolak"; alasan: keyof typeof PESAN_DITOLAK };

/** Alasan yang dilaporkan ke admin untuk URL gambar yang ditolak. */
export function alasanDitolak(alasan: keyof typeof PESAN_DITOLAK): string {
  return PESAN_DITOLAK[alasan];
}

const POLA_OBJEK_BANK = /^bank\/([A-Za-z0-9][A-Za-z0-9_-]{0,127})\/([A-Za-z0-9._-]{1,200})$/;
const POLA_JALUR_UNDUHAN = /^\/v0\/b\/([^/]+)\/o\/([^/]+)$/;

/** Jalur objek `bank/{uid}/{berkas}` yang aman (tiga segmen, tanpa `.`, `..`, atau `//`); selain itu null. */
export function jalurBankAman(jalur: string): string | null {
  const m = POLA_OBJEK_BANK.exec(jalur);
  if (m === null) return null;
  const berkas = m[2] as string;
  if (berkas === "." || berkas === ".." || berkas.includes("..")) return null;
  return jalur;
}

/** Tentukan jenis satu URL gambar. */
export function klasifikasiGambar(url: string, k: KonteksGambar): KlasifikasiGambar {
  let u: URL;
  try {
    u = new URL(url);
  } catch {
    return { jenis: "ditolak", alasan: "tautan" };
  }
  if (u.username !== "" || u.password !== "") return { jenis: "ditolak", alasan: "tautan" };
  const host = u.host.replace(/\.$/, ""); // titik di akhir nama host tetap host yang sama
  const penyimpananProduksi = u.protocol === "https:" && host === HOST_UNDUHAN;
  const penyimpananEmulator = u.protocol === "http:" && k.hostEmulator.includes(host);
  if (!penyimpananProduksi && !penyimpananEmulator) {
    if (u.protocol !== "https:") return { jenis: "ditolak", alasan: "tautan" };
    return HOST_SITUS.includes(u.host) ? { jenis: "situs" } : { jenis: "ditolak", alasan: "luar" };
  }
  // Host Storage: harus berbentuk /v0/b/{bucket}/o/{objek}. Selain itu tidak bisa diperiksa, jadi ditolak.
  const m = POLA_JALUR_UNDUHAN.exec(u.pathname);
  if (m === null) return { jenis: "ditolak", alasan: "jalur" };
  let bucket: string;
  let objek: string;
  try {
    bucket = decodeURIComponent(m[1] as string);
    objek = decodeURIComponent(m[2] as string);
  } catch {
    return { jenis: "ditolak", alasan: "jalur" };
  }
  if (k.bucket === null) return { jenis: "ditolak", alasan: "jalur" };
  if (bucket !== k.bucket) return { jenis: "ditolak", alasan: penyimpananProduksi ? "luar" : "jalur" };
  const path = jalurBankAman(objek);
  return path === null ? { jenis: "ditolak", alasan: "jalur" } : { jenis: "bank", path };
}

// `![alt](url)` dengan judul opsional `"..."`. URL berhenti di spasi atau `)`; URL unduhan Firebase tidak memuat keduanya.
const POLA_GAMBAR_MARKDOWN = /(!\[[^\]\n]*\]\(\s*)([^)\s]+)(\s+(?:"[^"\n]*"|'[^'\n]*'))?(\s*\))/g;

/**
 * Ganti URL setiap gambar Markdown lewat `ubah`. Bila `ubah` mengembalikan null untuk satu gambar, hasilnya null dan teks
 * asli tidak dipakai (butir dilewati). Teks tanpa gambar dikembalikan apa adanya.
 */
export function ubahGambarMarkdown(teks: string, ubah: (url: string) => string | null): string | null {
  let gagal = false;
  const hasil = teks.replace(POLA_GAMBAR_MARKDOWN, (utuh: string, awal: string, url: string, judul: string | undefined, akhir: string) => {
    if (gagal) return utuh;
    const baru = ubah(url);
    if (baru === null) {
      gagal = true;
      return utuh;
    }
    return `${awal}${baru}${judul ?? ""}${akhir}`;
  });
  return gagal ? null : hasil;
}

/** URL unduhan bertoken untuk objek bucket sendiri (bentuk yang sama dengan `getDownloadURL` di klien). */
export function urlUnduhan(k: Pick<KonteksGambar, "asal">, bucket: string, path: string, token: string): string {
  return `${k.asal}/v0/b/${bucket}/o/${encodeURIComponent(path)}?alt=media&token=${token}`;
}
