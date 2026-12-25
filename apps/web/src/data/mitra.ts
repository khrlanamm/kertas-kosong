/**
 * Mitra resmi yang logonya tampil di footer, di bawah "Didukung oleh". Selama daftar ini kosong, barisnya tidak tampil.
 * Pasang hanya setelah kerja sama resmi dan mitra mengizinkan logonya dipakai.
 */
export interface Mitra {
  nama: string;
  /** Berkas di src/assets/foto/, mis. "mitra/nama-mitra.png". */
  logo: string;
  tautan?: string;
}

export const mitra: readonly Mitra[] = [];
