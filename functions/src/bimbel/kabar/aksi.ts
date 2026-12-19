import { tanpaGalatMentah } from "../absen/galat.js";
import type { Pengendali } from "../kirim.js";
import { AKSI } from "../skema.js";
import { ambilBerkasJawaban, hapus, hasil, penerimaanSimpan, simpan, tarik, terbit } from "./admin.js";
import { ambilBerkas, jawab } from "./anggota.js";
import {
  sertifikatCabut,
  sertifikatCalon,
  sertifikatDaftar,
  sertifikatHapus,
  sertifikatSambung,
  sertifikatSiapkan,
  sertifikatTambahan,
  sertifikatTautan,
  sertifikatUbah,
} from "../sertifikat/admin.js";
import { sertifikatBuka } from "../sertifikat/pemegang.js";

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
  // Pesan penerimaan (A-183), admin saja.
  penerimaanSimpan,
  // Anggota (kabar/anggota.ts).
  jawab,
  ambilBerkas,
  // Sertifikat, admin saja (sertifikat/admin.ts, A-151): masing-masing memanggil wajibAdmin lebih dulu.
  sertifikatCalon,
  sertifikatSiapkan,
  sertifikatUbah,
  sertifikatTautan,
  sertifikatCabut,
  sertifikatDaftar,
  // Sertifikat tambahan, admin saja (A-157).
  sertifikatTambahan,
  sertifikatSambung,
  sertifikatHapus,
  // Pemegang sertifikat (sertifikat/pemegang.ts): hanya pemiliknya.
  sertifikatBuka,
};

/**
 * Satu aksi, satu pengendali, dibungkus `tanpaGalatMentah` (galat bukan kontrak keluar sebagai `internal` tanpa pesan mentah
 * Firestore yang bisa memuat jalur berisi uid).
 */
export const petaAksiKelolaKabar: Readonly<Record<AksiKelolaKabar, Pengendali>> = Object.freeze(
  Object.fromEntries(Object.entries(pengendaliMentah).map(([aksi, f]) => [aksi, tanpaGalatMentah(`kelolaKabar.${aksi}`, f)])) as Record<AksiKelolaKabar, Pengendali>,
);
