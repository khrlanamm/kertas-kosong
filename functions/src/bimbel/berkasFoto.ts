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

// ---------------------------------------------------------------------------------------------
// Foto formal akun (A-141 sampai A-143): satu foto per akun di `fotoAkun/{uid}/formal`, disalin ke `foto/{pid}/{uid}/formal`
// setiap pendaftaran bimbel. Folder akar `fotoAkun/` sengaja berbeda dari `foto/` supaya tidak pernah bertabrakan dengan id
// program (`foto/{pid}/...`) dan supaya sapuan `foto/` per program tidak menyentuhnya.
// ---------------------------------------------------------------------------------------------

/** Folder foto akun `fotoAkun/{uid}/` (garis miring penutup: u1 bukan u10). Melempar `Error` bila uid tidak aman. */
export function awalanFotoAkun(uid: unknown): string {
  if (!idDokumenAman(uid)) throw new Error("Id foto tidak valid.");
  return `fotoAkun/${uid}/`;
}

/** Jalur foto formal akun `fotoAkun/{uid}/formal`. */
export function jalurFotoAkun(uid: unknown): string {
  return `${awalanFotoAkun(uid)}formal`;
}

/** Ringkasan satu pendaftaran milik sendiri untuk adopsi dan sinkron foto akun. */
export interface PendaftaranFoto {
  programId: string;
  /** `pendaftar.fotoPath` (bimbel); kosong atau tidak ada berarti pendaftaran ini tidak punya salinan foto. */
  fotoPath?: unknown;
  /** `pendaftar.dibuat` dalam milidetik; 0 bila tidak ada. */
  dibuatMs: number;
  /** Dokumen program (`jenis`, `status`, `dataDihapus`); null bila program sudah tidak ada. */
  program: { jenis?: unknown; status?: unknown; dataDihapus?: unknown } | null;
}

const punyaFoto = (p: PendaftaranFoto): boolean => typeof p.fotoPath === "string" && p.fotoPath.length > 0;

/**
 * Calon adopsi foto akun (A-143), urut dari pendaftaran terbaru: pendaftaran milik sendiri yang punya `fotoPath` (bimbel), di
 * program yang masih ada dan tidak sedang dihapus (`dihapus`), termasuk yang sudah selesai, selama datanya belum dihapus.
 * Paling banyak `maks` id; pemanggil mencoba berkasnya satu per satu sampai ada yang sah. Urutan seri: id program.
 */
export function calonAdopsiFoto(daftar: readonly PendaftaranFoto[], maks: number = BATAS.fotoAkunPendaftarMaks): string[] {
  const sah = (p: PendaftaranFoto): boolean => {
    const prog = p.program;
    if (!punyaFoto(p) || !idDokumenAman(p.programId) || prog === null || prog.status === "dihapus") return false;
    return prog.dataDihapus === undefined || prog.dataDihapus === null;
  };
  return daftar
    .filter(sah)
    .sort((a, b) => b.dibuatMs - a.dibuatMs || (a.programId < b.programId ? -1 : a.programId > b.programId ? 1 : 0))
    .slice(0, Math.max(0, maks))
    .map((p) => p.programId);
}

/**
 * Pendaftaran yang salinan fotonya diperbarui saat foto akun berganti (A-143): program bimbel yang masih ada, statusnya bukan
 * `selesai`/`dihapus`, dan datanya belum dihapus (`dataDihapus` kosong), dengan pendaftar yang punya `fotoPath`. `kecuali`
 * (program yang baru saja ditulis pemanggil) dilewati. Paling banyak `maks` (urut terbaru dulu); `dilewati` = sisa yang
 * memenuhi syarat tetapi melebihi batas (dicatat pemanggil).
 */
export function rencanaSinkronFoto(
  daftar: readonly PendaftaranFoto[],
  opsi: { kecuali?: string; maks?: number } = {},
): { programId: string[]; dilewati: number } {
  const maks = Math.max(0, opsi.maks ?? BATAS.fotoAkunPendaftarMaks);
  const sah = daftar
    .filter((p) => {
      if (!punyaFoto(p) || p.programId === opsi.kecuali || !idDokumenAman(p.programId)) return false;
      const prog = p.program;
      if (prog === null || prog.jenis !== "bimbel") return false;
      if (prog.status === "selesai" || prog.status === "dihapus") return false;
      return prog.dataDihapus === undefined || prog.dataDihapus === null;
    })
    .sort((a, b) => b.dibuatMs - a.dibuatMs || (a.programId < b.programId ? -1 : a.programId > b.programId ? 1 : 0));
  return { programId: sah.slice(0, maks).map((p) => p.programId), dilewati: Math.max(0, sah.length - maks) };
}
