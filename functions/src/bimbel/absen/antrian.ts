/**
 * Antrean per kunci di dalam satu proses: pekerjaan berkunci sama berjalan satu per satu, berurutan menurut kedatangan.
 *
 * Dipakai supaya permintaan serentak dari akun yang sama (klik ganda, percobaan ulang klien, banyak tab) tidak saling
 * berebut dokumen miliknya sendiri di Firestore. Transaksi baca-lalu-tulis pada dokumen yang sama dari banyak penunggu
 * saling mengunci (semua memegang kunci baca lalu menunggu kunci tulis) dan baru lepas lewat batas waktu kunci; dengan
 * antrean, yang kedua dan seterusnya membaca keadaan setelah yang pertama selesai (mis. `sudahAbsen`) tanpa berebut.
 *
 * Antrean ini hanya pengurang rebutan, bukan jaminan: instance lain tidak melihatnya. Kebenaran tetap dijaga transaksi
 * Firestore (atomik, `create` untuk dokumen absen).
 */
const ekorPerKunci = new Map<string, Promise<void>>();

/** Jalankan `kerja` setelah semua pekerjaan berkunci sama yang datang lebih dulu selesai (berhasil maupun gagal). */
export async function berurutan<T>(kunci: string, kerja: () => Promise<T>): Promise<T> {
  const giliran = ekorPerKunci.get(kunci) ?? Promise.resolve();
  // `giliran` tidak pernah ditolak (ekor menelan galat), jadi `kerja` selalu mendapat gilirannya.
  const hasil = giliran.then(() => kerja());
  const ekor = hasil.then(
    () => undefined,
    () => undefined,
  );
  ekorPerKunci.set(kunci, ekor);
  try {
    return await hasil;
  } finally {
    if (ekorPerKunci.get(kunci) === ekor) ekorPerKunci.delete(kunci);
  }
}

/** Jumlah kunci yang masih punya pekerjaan tertunda (untuk tes: harus kembali nol). */
export function jumlahAntrean(): number {
  return ekorPerKunci.size;
}
