import type { Pengendali } from "../kirim.js";
import { AKSI } from "../skema.js";
import { putuskan } from "./putuskan.js";
import { bagiKelas } from "./bagiKelas.js";
import { hapus } from "./hapus.js";
import { aturSlot } from "./aturSlot.js";

/** Nama aksi kelolaPendaftar. Sumber tunggal: AKSI di skema.ts. */
export const AKSI_PENDAFTAR = AKSI.kelolaPendaftar;

export type AksiKelolaPendaftar = (typeof AKSI_PENDAFTAR)[number];

/** Satu aksi, satu pengendali. */
export const petaAksiKelolaPendaftar: Readonly<Record<AksiKelolaPendaftar, Pengendali>> = {
  putuskan,
  bagiKelas,
  hapus,
  aturSlot,
};
