import { tanpaGalatMentah } from "../absen/galat.js";
import type { Pengendali } from "../kirim.js";
import { AKSI } from "../skema.js";
import { ambilBerkasJawaban, hapus, hasil, simpan, tarik, terbit } from "./admin.js";
import { ambilBerkas, jawab } from "./anggota.js";

/** Nama aksi kelolaKabar. Sumber tunggal: AKSI di skema.ts. */
export const AKSI_KABAR = AKSI.kelolaKabar;

export type AksiKelolaKabar = (typeof AKSI_KABAR)[number];

const pengendaliMentah: Readonly<Record<AksiKelolaKabar, Pengendali>> = {
  // Admin saja (kabar/admin.ts): masing-masing memanggil wajibAdmin lebih dulu.
  simpan,
  terbit,
  tarik,
  hapus,
  hasil,
  ambilBerkasJawaban,
  // Anggota (kabar/anggota.ts).
  jawab,
  ambilBerkas,
};

/**
 * Satu aksi, satu pengendali, dibungkus `tanpaGalatMentah` (galat bukan kontrak keluar sebagai `internal` tanpa pesan mentah
 * Firestore yang bisa memuat jalur berisi uid).
 */
export const petaAksiKelolaKabar: Readonly<Record<AksiKelolaKabar, Pengendali>> = Object.freeze(
  Object.fromEntries(Object.entries(pengendaliMentah).map(([aksi, f]) => [aksi, tanpaGalatMentah(`kelolaKabar.${aksi}`, f)])) as Record<AksiKelolaKabar, Pengendali>,
);
