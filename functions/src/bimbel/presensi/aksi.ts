import { wajibMasuk } from "../../akses.js";
import { tanpaGalatMentah } from "../absen/galat.js";
import { belumDiimplementasikan, type Pengendali } from "../kirim.js";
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

/** Rintisan aksi absen seminar (kontrak sudah ada, pengendalinya belum): masuk dulu, lalu `unimplemented`. */
const rintisanSeminar: Pengendali = async (req) => {
  wajibMasuk(req);
  return belumDiimplementasikan();
};

const pengendaliMentah: Readonly<Record<AksiKelolaPresensi, Pengendali>> = {
  buka,
  tutup,
  bonus,
  manual,
  hapusHadir,
  cariPeserta,
  koreksi,
  resetCoba,
  bukaSeminar: rintisanSeminar,
  tutupSeminar: rintisanSeminar,
  hadirSeminar: rintisanSeminar,
  hapusHadirSeminar: rintisanSeminar,
};

/**
 * Satu aksi, satu pengendali. Tiap pengendali dibungkus `tanpaGalatMentah`: galat yang bukan galat kontrak keluar sebagai `internal`
 * dan lognya hanya memuat nama aksi dan kode galat, bukan pesan mentah Firestore (yang bisa memuat jalur dokumen berisi uid).
 */
export const petaAksiKelolaPresensi: Readonly<Record<AksiKelolaPresensi, Pengendali>> = Object.freeze(
  Object.fromEntries(Object.entries(pengendaliMentah).map(([aksi, f]) => [aksi, tanpaGalatMentah(`kelolaPresensi.${aksi}`, f)])) as Record<AksiKelolaPresensi, Pengendali>,
);
