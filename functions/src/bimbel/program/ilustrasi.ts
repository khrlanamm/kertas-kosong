/**
 * Gambar ilustrasi pertanyaan pendaftaran (A-166). Modul MURNI: tanpa Firebase dan tanpa jam.
 *
 * URL-nya harus URL unduhan Storage milik proyek sendiri dengan objek `pertanyaan/{pid}/{berkas}`: pendaftar memuat gambar itu,
 * jadi alamat luar (pelacak) tidak diterima. `{pid}` boleh milik program lain, karena program salinan merujuk gambar sumbernya.
 */
import { HOST_UNDUHAN, type KonteksGambar } from "../banksoal/salin/gambar.js";

export const GALAT_ILUSTRASI = "Gambar pertanyaan harus diunggah lewat editor program.";

const POLA_JALUR_UNDUHAN = /^\/v0\/b\/([^/]+)\/o\/([^/]+)$/;
const POLA_OBJEK = /^pertanyaan\/[A-Za-z0-9_-]{1,128}\/(?!\.)[A-Za-z0-9._-]{1,200}$/;

/** `url` menunjuk berkas `pertanyaan/{pid}/{berkas}` di bucket sendiri (produksi atau emulator). */
export function ilustrasiSendiri(url: string, k: KonteksGambar): boolean {
  let u: URL;
  let bucket: string;
  let objek: string;
  try {
    u = new URL(url);
    const m = POLA_JALUR_UNDUHAN.exec(u.pathname);
    if (m === null) return false;
    bucket = decodeURIComponent(m[1] as string);
    objek = decodeURIComponent(m[2] as string);
  } catch {
    return false;
  }
  if (u.username !== "" || u.password !== "") return false;
  const produksi = u.protocol === "https:" && u.host === HOST_UNDUHAN;
  const emulator = u.protocol === "http:" && k.hostEmulator.includes(u.host);
  return (produksi || emulator) && k.bucket !== null && bucket === k.bucket && POLA_OBJEK.test(objek) && !objek.includes("..");
}

/** Apakah semua `ilustrasi` di `pendaftaran` (sudah lolos spek masukan) milik sendiri. */
export function ilustrasiPendaftaranSah(pendaftaran: unknown, k: KonteksGambar): boolean {
  if (typeof pendaftaran !== "object" || pendaftaran === null) return true;
  return Object.values(pendaftaran as Record<string, { pertanyaan?: { ilustrasi?: unknown }[] }>).every((peran) =>
    (Array.isArray(peran?.pertanyaan) ? peran.pertanyaan : []).every(
      (q) => typeof q?.ilustrasi !== "string" || ilustrasiSendiri(q.ilustrasi, k),
    ),
  );
}
