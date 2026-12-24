import type { Pengendali } from "../kirim.js";
import { AKSI } from "../skema.js";
import { akun } from "./akun.js";
import { akunAdmin } from "./akunAdmin.js";
import { akunSimpan } from "./akunSimpan.js";
import { jawaban } from "./jawaban.js";
import { laporGagal } from "./laporGagal.js";

/** Nama aksi ambilFoto (foto profil akun, A-141, dan berkas jawaban pendaftaran, A-166). Sumber tunggal: AKSI di skema.ts. Tanpa aksi = bentuk lama (pengendali.ts). */
export const AKSI_FOTO = AKSI.ambilFoto;

export type AksiAmbilFoto = (typeof AKSI_FOTO)[number];

/** Satu aksi, satu pengendali. `akun`, `akunSimpan`, dan `laporGagal` (A-187) hanya untuk pemilik; `jawaban` juga untuk admin; `akunAdmin` hanya admin (A-181). */
export const petaAksiAmbilFoto: Readonly<Record<AksiAmbilFoto, Pengendali>> = {
  akun,
  akunSimpan,
  jawaban,
  akunAdmin,
  laporGagal,
};
