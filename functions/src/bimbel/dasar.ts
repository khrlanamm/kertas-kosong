import { HttpsError } from "firebase-functions/v2/https";

/**
 * Pola `dasar` untuk isian yang bisa disunting dua admin sekaligus (kontrak 8.3, A-207). Klien hanya mengirim kolom yang diubah,
 * disertai `dasar`: nilai lama kolom itu, seperti yang dilihat admin saat mulai mengubahnya. Pemanggil membandingkannya di
 * dalam transaksi. `cocok` benar bila nilai tersimpan masih sama dengan `dasar`, ATAU sudah sama dengan nilai yang dikirim
 * (kirim ulang sesudah koneksi putus tidak ditolak). Masukan tanpa `dasar` (portal yang terbuka sejak rilis lama) diterima.
 *
 * `sebutan` menyebut yang diubah, mis. "Jadwal PPU kelas A Fase 2".
 */
export function wajibDasarCocok(cocok: boolean, sebutan: string): void {
  if (!cocok) throw new HttpsError("failed-precondition", `${sebutan} baru diubah orang lain. Periksa lagi, lalu simpan ulang.`, { alasan: "berubah" });
}
