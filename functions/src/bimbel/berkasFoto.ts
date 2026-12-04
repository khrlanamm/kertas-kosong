import { BATAS, ENUM, idDokumenAman, type JenisFoto, type PlatformSosmed } from "./skema.js";

// ---------------------------------------------------------------------------------------------
// Pembantu MURNI foto formal (kontrak bagian 3, 4.15, 8.1, 8.9): tanpa Firebase dan tanpa jam.
// Hanya memakai Buffer/Uint8Array dan konstanta `skema.ts`. Callable `ambilFoto` ada di `foto.ts`
// (nama berkas dipisah supaya modul murni ini tidak menarik firebase-functions dan tidak ada siklus impor).
// ---------------------------------------------------------------------------------------------

export const TIPE_FOTO = ["image/jpeg", "image/png", "image/webp"] as const;
export type TipeFoto = (typeof TIPE_FOTO)[number];

export const GALAT_FOTO = "Foto formal tidak valid.";

const PANJANG_TANDA_TANGAN = 12;

/** Tipe foto menurut 12 byte pertama; null bila bukan JPEG, PNG, atau WebP (SVG, GIF, HTML, dst. ditolak). */
export function deteksiTipeFoto(byteAwal: Uint8Array | null | undefined): TipeFoto | null {
  if (!(byteAwal instanceof Uint8Array) || byteAwal.length < PANJANG_TANDA_TANGAN) return null;
  const b = byteAwal;
  if (b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff) return "image/jpeg";
  const png = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
  if (png.every((x, i) => b[i] === x)) return "image/png";
  // WebP: "RIFF" + 4 byte ukuran + "WEBP"
  if (
    b[0] === 0x52 && b[1] === 0x49 && b[2] === 0x46 && b[3] === 0x46 &&
    b[8] === 0x57 && b[9] === 0x45 && b[10] === 0x42 && b[11] === 0x50
  ) {
    return "image/webp";
  }
  return null;
}

/**
 * Periksa foto yang akan disimpan: ukuran 12..`BATAS.fotoMaksByte` (setelah decode), tipe dalam daftar, dan 12 byte
 * pertama cocok dengan tanda tangan tipe yang dinyatakan. Mengembalikan pesan galat, atau null bila sah.
 */
export function periksaFoto(f: { ukuranByte: unknown; tipe: unknown; byteAwal: unknown }): string | null {
  const { ukuranByte, tipe, byteAwal } = f;
  if (typeof ukuranByte !== "number" || !Number.isInteger(ukuranByte)) return GALAT_FOTO;
  if (ukuranByte < PANJANG_TANDA_TANGAN || ukuranByte > BATAS.fotoMaksByte) return GALAT_FOTO;
  if (typeof tipe !== "string" || !(TIPE_FOTO as readonly string[]).includes(tipe)) return GALAT_FOTO;
  if (!(byteAwal instanceof Uint8Array)) return GALAT_FOTO;
  return deteksiTipeFoto(byteAwal.subarray(0, PANJANG_TANDA_TANGAN)) === tipe ? null : GALAT_FOTO;
}

/** Panjang teks base64 terbesar yang mungkin untuk `maksByte` byte (dengan padding). */
function panjangBase64Maks(maksByte: number): number {
  return Math.ceil(maksByte / 3) * 4;
}

export type HasilDekodeFoto = { galat: null; byte: Buffer; tipe: TipeFoto } | { galat: string; byte: null; tipe: null };

const gagalFoto: HasilDekodeFoto = { galat: GALAT_FOTO, byte: null, tipe: null };

/**
 * Dekode base64 foto dari klien. Menolak: bukan teks, kosong, awalan `data:` (URL data), teks lebih panjang dari batas
 * (diperiksa SEBELUM decode), karakter di luar abjad base64 baku (spasi, baris baru, base64url), padding salah,
 * bit sisa yang tidak kanonik, hasil lebih besar dari `BATAS.fotoMaksByte`, dan byte yang bukan JPEG/PNG/WebP.
 * `tipe` adalah tipe hasil deteksi tanda tangan.
 */
export function dekodeFotoBase64(str: unknown): HasilDekodeFoto {
  if (typeof str !== "string" || str.length === 0) return gagalFoto;
  if (str.length > panjangBase64Maks(BATAS.fotoMaksByte)) return gagalFoto;
  if (/^\s*data:/i.test(str)) return gagalFoto;
  if (str.length % 4 !== 0 || !/^[A-Za-z0-9+/]+={0,2}$/.test(str)) return gagalFoto;
  const byte = Buffer.from(str, "base64");
  if (byte.toString("base64") !== str) return gagalFoto;
  if (byte.length > BATAS.fotoMaksByte) return gagalFoto;
  const tipe = deteksiTipeFoto(byte);
  if (tipe === null) return gagalFoto;
  return { galat: null, byte, tipe };
}

/** Nama berkas per jenis di folder pendaftar: `formal`, `bukti-instagram`, `bukti-youtube` (A-125). */
export function namaBerkasFoto(jenis: JenisFoto): string {
  if (!(ENUM.jenisFoto as readonly string[]).includes(jenis)) throw new Error("Jenis foto tidak valid.");
  return jenis === "formal" ? "formal" : `bukti-${jenis}`;
}

/**
 * Jalur Storage berkas pendaftar: `foto/{pid}/{uid}/formal` (bawaan) atau `foto/{pid}/{uid}/bukti-{platform}`. Melempar
 * `Error` bila id kosong, berisi `/`, atau `..`, atau jenis tidak dikenal.
 */
export function jalurFoto(pid: unknown, uid: unknown, jenis: JenisFoto = "formal"): string {
  return `${awalanFotoPendaftar(pid, uid)}${namaBerkasFoto(jenis)}`;
}

/** Jalur bukti media sosial `foto/{pid}/{uid}/bukti-{platform}` (A-125). */
export function jalurBukti(pid: unknown, uid: unknown, platform: PlatformSosmed): string {
  return jalurFoto(pid, uid, platform);
}

/** Folder semua berkas satu pendaftar di satu program, `foto/{pid}/{uid}/` (garis miring penutup: u1 bukan u10). */
export function awalanFotoPendaftar(pid: unknown, uid: unknown): string {
  if (!idDokumenAman(pid) || !idDokumenAman(uid)) throw new Error("Id foto tidak valid.");
  return `foto/${pid}/${uid}/`;
}

/** Keluaran `ambilFoto`: `{tipe, base64}` dengan teks base64 paling banyak `BATAS.ambilFotoMaksByte`. Null bila bukan foto sah. */
export function keluaranFoto(byte: Uint8Array): { tipe: TipeFoto; base64: string } | null {
  const tipe = deteksiTipeFoto(byte);
  if (tipe === null) return null;
  const base64 = Buffer.from(byte.buffer, byte.byteOffset, byte.byteLength).toString("base64");
  return base64.length <= BATAS.ambilFotoMaksByte ? { tipe, base64 } : null;
}
