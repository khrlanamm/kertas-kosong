import type { Pengendali } from "../kirim.js";
import { AKSI } from "../skema.js";
import { kirim } from "./kirim.js";
import { tinjau } from "./tinjau.js";

/** Nama aksi kelolaAbstrak. Sumber tunggal: AKSI di skema.ts. */
export const AKSI_ABSTRAK = AKSI.kelolaAbstrak;

export type AksiKelolaAbstrak = (typeof AKSI_ABSTRAK)[number];

/** Satu aksi, satu pengendali. */
export const petaAksiKelolaAbstrak: Readonly<Record<AksiKelolaAbstrak, Pengendali>> = {
  kirim,
  tinjau,
};
