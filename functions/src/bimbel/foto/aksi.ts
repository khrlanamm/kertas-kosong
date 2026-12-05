import type { Pengendali } from "../kirim.js";
import { AKSI } from "../skema.js";
import { akun } from "./akun.js";
import { akunAdopsi } from "./akunAdopsi.js";
import { akunSimpan } from "./akunSimpan.js";

/** Nama aksi ambilFoto (foto formal akun, A-141). Sumber tunggal: AKSI di skema.ts. Tanpa aksi = bentuk lama (pengendali.ts). */
export const AKSI_FOTO = AKSI.ambilFoto;

export type AksiAmbilFoto = (typeof AKSI_FOTO)[number];

/** Satu aksi, satu pengendali. Semuanya hanya untuk pemilik akun. */
export const petaAksiAmbilFoto: Readonly<Record<AksiAmbilFoto, Pengendali>> = {
  akun,
  akunSimpan,
  akunAdopsi,
};
