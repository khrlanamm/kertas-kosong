import type { Firestore } from "firebase-admin/firestore";
import * as logger from "firebase-functions/logger";
import type { OpsiHapusDataUid } from "../kaskadeUid.js";

/**
 * Pembersihan sisa data setelah pendaftaran dibatalkan sendiri (kontrak 8.2 dan 8.10). Transaksi batal sudah menghapus
 * `pendaftar`, `keanggotaan`, dan mengurangi penghitung, dan pengendali menghapus foto. Yang masih tertinggal tanpa langkah
 * ini: catatan internal admin tentang orang itu (`catatanInternal/{uid}`); bagi peserta bimbel yang diterima otomatis lalu
 * membatalkan, data kegiatannya (`skor`, `absen`, `abstrak`, `koreksi`, `hadiah`, jawaban formulir kabar beserta berkasnya, kunci
 * percobaan `coba`), yang membuatnya tetap tampil di papan peringkat; dan bagi peserta seminar, penunjuk Konsultasi Jurusan
 * `konsultasiSeminar/{uid}` bila menunjuk seminar itu (A-219). Semuanya dibersihkan lewat kaskade per-uid bersama (satu
 * sumber: registri `KOLEKSI_DATA_PER_UID`). `pendaftar`, `keanggotaan`, `foto`, dan penghitung sudah ditangani dan tidak boleh
 * dihapus atau dikurangi dua kali (pendaftaran ulang serentak bisa sudah menulisnya lagi). Data di profil (`pengguna/{uid}`:
 * noHp, alamat, tanggalLahir, dan seterusnya) diisi dan diubah di Profil dan tetap sampai akun dihapus (A-148).
 */

/**
 * Entri registri yang dijalankan setelah transaksi batal (nama persis `KOLEKSI_DATA_PER_UID[].nama`): `ENTRI_DATA_PESERTA`
 * dikurangi `pendaftar`, `keanggotaan`, dan `foto`, ditambah `konsultasiSeminar` (dihapus hanya bila menunjuk program yang
 * dibatalkan). Urutan mengikuti registri.
 */
export const ENTRI_SISA_BATAL = [
  "catatanInternal",
  "skor",
  "absen",
  "abstrak",
  "koreksi",
  "hadiah",
  "jawaban",
  "jawabanBerkas",
  "coba",
  "konsultasiSeminar",
] as const;

/** Bentuk pelaksana kaskade yang dipakai; tes menyuntik pengganti tanpa Firestore. */
export type PelaksanaBersih = (db: Firestore, uid: string, opsi: OpsiHapusDataUid) => Promise<unknown>;

export interface DependensiBersih {
  /** Pelaksana kaskade; bawaan `hapusDataUid` (dimuat malas: modulnya berat dan fungsi batal sering dipanggil). */
  hapus?: PelaksanaBersih;
  /** Pencatat peringatan; bawaan `logger.warn`. */
  catat?: (pesan: string, data: Record<string, unknown>) => void;
}

/**
 * Kode galat saja, tanpa pesan. Pesan galat Firestore bisa memuat jalur dokumen (berisi uid) dan nilai dokumen, jadi
 * tidak boleh masuk log: kode angka gRPC atau kode teks `HttpsError`; selain itu nama tipenya.
 */
export function kodeGalat(galat: unknown): string {
  if (typeof galat === "object" && galat !== null) {
    const kode = (galat as { code?: unknown }).code;
    if (typeof kode === "number" || (typeof kode === "string" && /^[A-Za-z0-9_./-]{1,64}$/.test(kode))) return String(kode);
    const nama = (galat as { name?: unknown }).name;
    if (typeof nama === "string" && /^[A-Za-z0-9_]{1,64}$/.test(nama)) return nama;
  }
  return "tidak-dikenal";
}

/**
 * Bersihkan catatan internal dan data kegiatan (skor, absen, abstrak, koreksi, hadiah, jawaban formulir, kunci percobaan) orang
 * itu di program yang baru dibatalkan (seminar tidak punya data kegiatan, jadi di sana hanya catatan internal, jawaban
 * formulir, dan penunjuk Konsultasi Jurusan). Profil tidak disentuh (A-148). Upaya terbaik: galat apa pun dicatat tanpa
 * data pribadi (hanya id program dan kode galat) dan TIDAK dilempar, karena pembatalannya sendiri sudah berhasil dan
 * pengguna tidak boleh melihat pembatalan gagal hanya karena pembersihan sisa. Mengembalikan true bila pembersihan selesai.
 */
export async function bersihkanSetelahBatal(db: Firestore, uid: string, programId: string, dep: DependensiBersih = {}): Promise<boolean> {
  try {
    const hapus: PelaksanaBersih = dep.hapus ?? (await import("../kaskadeUid.js")).hapusDataUid;
    await hapus(db, uid, { programId, hanya: ENTRI_SISA_BATAL, penghitung: false });
    return true;
  } catch (galat) {
    const catat = dep.catat ?? ((pesan, data) => logger.warn(pesan, data));
    catat("Pembersihan data setelah batal daftar gagal.", { programId, kode: kodeGalat(galat) });
    return false;
  }
}
