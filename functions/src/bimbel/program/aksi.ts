import type { Pengendali } from "../kirim.js";
import { AKSI } from "../skema.js";
import { simpan } from "./simpan.js";
import { salin } from "./salin.js";
import { pratinjauHapus } from "./pratinjauHapus.js";
import { buatPertemuan } from "./buatPertemuan.js";
import { aturJadwal } from "./aturJadwal.js";
import { kesiapan } from "./kesiapan.js";
import { isiDataUji } from "./isiDataUji.js";
import { turunkanRekaman } from "./turunkanRekaman.js";

/** Nama aksi kelolaProgram. Sumber tunggal: AKSI di skema.ts. */
export const AKSI_PROGRAM = AKSI.kelolaProgram;

export type AksiKelolaProgram = (typeof AKSI_PROGRAM)[number];

/** Satu aksi, satu pengendali. */
export const petaAksiKelolaProgram: Readonly<Record<AksiKelolaProgram, Pengendali>> = {
  simpan,
  salin,
  pratinjauHapus,
  buatPertemuan,
  aturJadwal,
  kesiapan,
  isiDataUji,
  turunkanRekaman,
};
