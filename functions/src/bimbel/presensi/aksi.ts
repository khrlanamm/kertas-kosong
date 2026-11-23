import type { Pengendali } from "../kirim.js";
import { AKSI } from "../skema.js";
import { buka } from "./buka.js";
import { tutup } from "./tutup.js";
import { bonus } from "./bonus.js";
import { manual } from "./manual.js";
import { hapusHadir } from "./hapusHadir.js";
import { cariPeserta } from "./cariPeserta.js";
import { koreksi } from "./koreksi.js";
import { resetCoba } from "./resetCoba.js";

/** Nama aksi kelolaPresensi. Sumber tunggal: AKSI di skema.ts. */
export const AKSI_PRESENSI = AKSI.kelolaPresensi;

export type AksiKelolaPresensi = (typeof AKSI_PRESENSI)[number];

/** Satu aksi, satu pengendali. */
export const petaAksiKelolaPresensi: Readonly<Record<AksiKelolaPresensi, Pengendali>> = {
  buka,
  tutup,
  bonus,
  manual,
  hapusHadir,
  cariPeserta,
  koreksi,
  resetCoba,
};
