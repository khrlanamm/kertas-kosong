import type { Pengendali } from "../kirim.js";
import { AKSI } from "../skema.js";
import { salinKeTryout } from "./salinKeTryout.js";

/** Nama aksi kelolaBankSoal. Sumber tunggal: AKSI di skema.ts. */
export const AKSI_BANKSOAL = AKSI.kelolaBankSoal;

export type AksiKelolaBankSoal = (typeof AKSI_BANKSOAL)[number];

/** Satu aksi, satu pengendali. */
export const petaAksiKelolaBankSoal: Readonly<Record<AksiKelolaBankSoal, Pengendali>> = {
  salinKeTryout,
};
