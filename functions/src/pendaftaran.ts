/**
 * Isian formulir pendaftaran di luar data profil (kontrak 8.1, A-163, A-165): persetujuan, dan untuk staf pilihan mapel,
 * pengalaman, serta kesanggupan. Modul murni supaya mudah diuji.
 *
 * Data akun (nama, alamat, nomor HP, pendidikan) tidak dikirim formulir: server menyalinnya dari profil (`profil.ts`). Jawaban
 * pertanyaan pendaftaran diperiksa `bimbel/daftar/jawaban.ts`.
 */

import {
  BATAS,
  hitungKarakter,
  idMapelValid,
  normalTeksPanjang,
  type JenisProgram,
  type Peran,
  type SetujuPeserta,
  type SetujuSeminar,
  type SetujuStaf,
} from "./bimbel/skema.js";

export const GALAT_VERSI = "Setujui kebijakan privasi terbaru lebih dulu.";
export const GALAT_SETUJU = "Semua persetujuan wajib dicentang.";
export const GALAT_IZIN_ORANG_TUA = "Persetujuan orang tua atau wali wajib untuk pendaftar di bawah 18 tahun.";
export const GALAT_MAPEL_TIDAK_ADA = "Mapel tidak tersedia di program ini.";

/** Konteks yang disuntik pemanggil. */
export interface KonteksIsian {
  versiKebijakan: string;
  /** Mapel program, untuk pilihan staf. */
  mapelIds: readonly string[];
  /** Usia di bawah 18 tahun menurut tanggal lahir di profil. */
  anak: boolean;
}

/** `setuju.pada` TIDAK ada di keluaran: diisi server saat menulis. */
export type SetujuBaru = Omit<SetujuSeminar, "pada"> | Omit<SetujuPeserta, "pada"> | Omit<SetujuStaf, "pada">;

export interface IsianFormulir {
  setuju: SetujuBaru;
  pilihanMapel?: string[];
  pengalaman?: string;
  kesanggupan?: true;
}

export type HasilIsianFormulir = { data: IsianFormulir; galat: null } | { data: null; galat: string };

type Rekam = Record<string, unknown>;

function rekam(v: unknown): Rekam {
  return v !== null && typeof v === "object" && !Array.isArray(v) ? (v as Rekam) : {};
}

/**
 * Periksa `data` dari klien. Urutan galat: versi kebijakan, centang wajib, izin orang tua (bila di bawah 18), lalu data staf.
 * Kunci lain di `data` diabaikan.
 */
export function periksaIsianPendaftaran(jenis: JenisProgram, peran: Peran, masukan: unknown, ctx: KonteksIsian): HasilIsianFormulir {
  const gagal = (galat: string) => ({ data: null, galat }) as const;
  const m = rekam(masukan);
  const s = rekam(m.setuju);
  const staf = jenis === "bimbel" && peran !== "peserta";

  if (s.versi !== ctx.versiKebijakan) return gagal(GALAT_VERSI);
  const centang = jenis === "seminar" ? ["data"] : staf ? ["data", "rekaman"] : ["data", "rekaman", "kontrak"];
  if (centang.some((k) => s[k] !== true) || (staf && typeof s.tampilTim !== "boolean")) return gagal(GALAT_SETUJU);
  if (ctx.anak && s.izinOrangTua !== true) return gagal(GALAT_IZIN_ORANG_TUA);

  const dasar = { data: true, versi: ctx.versiKebijakan, ...(ctx.anak ? { izinOrangTua: true as const } : {}) };
  if (jenis === "seminar") return { data: { setuju: dasar }, galat: null };
  if (!staf) return { data: { setuju: { ...dasar, rekaman: true, kontrak: true } }, galat: null };

  const mapel = m.pilihanMapel;
  if (!Array.isArray(mapel) || mapel.length < BATAS.pilihanMapelMin || mapel.length > BATAS.pilihanMapelMaks) {
    return gagal(`Pilih ${BATAS.pilihanMapelMin} sampai ${BATAS.pilihanMapelMaks} mapel.`);
  }
  const tersedia = new Set(ctx.mapelIds);
  for (const x of mapel) {
    if (!idMapelValid(x) || !tersedia.has(x)) return gagal(GALAT_MAPEL_TIDAK_ADA);
  }
  if (new Set(mapel).size !== mapel.length) return gagal("Daftar memuat duplikat.");

  let pengalaman = "";
  if (m.pengalaman !== undefined && m.pengalaman !== null) {
    if (typeof m.pengalaman !== "string") return gagal("Pengalaman tidak valid.");
    pengalaman = normalTeksPanjang(m.pengalaman);
    if (hitungKarakter(pengalaman) > BATAS.pengalamanMaks) {
      return gagal(`Pengalaman terlalu panjang (maksimal ${BATAS.pengalamanMaks} karakter).`);
    }
  }
  if (m.kesanggupan !== true) return gagal("Kesanggupan mengikuti program wajib dicentang.");

  return {
    data: {
      pilihanMapel: [...(mapel as string[])],
      ...(pengalaman ? { pengalaman } : {}),
      kesanggupan: true,
      setuju: { ...dasar, rekaman: true, tampilTim: s.tampilTim as boolean },
    },
    galat: null,
  };
}
