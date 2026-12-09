# Rilis batas tanggal fase dan soal bank oleh admin, 9 Desember 2026

Kontraknya ada di [program-bimbel.md](program-bimbel.md), amandemen A-172 dan A-173.

- Commit: `ff17126` dan `1b3d92e` di `main`. Tag: `rilis-fase-bank-soal-2026-12-09`.
- Deploy (dijalankan agen atas izin pemilik): 23 fungsi, `storage.rules`, lalu `hosting:kertas-kosong-portal` (`VERSI_PORTAL=2026-12-09-1212-1b3d92e`). `firestore.rules`, indeks, dan website tidak berubah. Kuota CPU Cloud Run menolak `mulaiSubtes`, `absen`, `ambilFoto`, dan `hitungUlangSkor` pada percobaan pertama; keempatnya berhasil setelah diulang satu per satu, `absen` paling akhir setelah menunggu 15 menit.
- Gate: `functions` `npm test` 2863 lulus, `test:emulator` 5010 lulus, uji mutasi rules 104 dari 104 mutan terbunuh, `flutter analyze` bersih, semua tes portal yang masuk git lulus.
- Sesudah deploy: `periksa-fungsi-publik.mjs` melaporkan 22 callable publik, `main.dart.js` produksi memuat versi baru.

## Yang berubah

1. Pemilih tanggal fase tidak menawarkan tanggal selesai sebelum tanggal mulai, dan sebaliknya. Fase satu hari tetap sah. Untuk memundurkan fase melewati tanggal selesainya, ubah tanggal selesai lebih dulu.
2. Admin bisa menulis soal bank lewat tombol **Soal baru** di bank soal admin: pilih mapel, lalu **Simpan draf** atau **Simpan dan setujui**. Soal admin tidak terikat program. Draf admin bisa diubah, disetujui, atau dihapus, dan hanya tampil di tab **Semua**.
3. Admin bisa mengunggah gambar ke semua soal bank, termasuk soal tentor, ke folder `bank/{uid}/` miliknya. Penghapusan akun tetap mempertahankan gambar yang masih dirujuk soal bank siapa pun.
4. **Data saya** menampilkan soal bank yang ditulis akun mana pun, termasuk admin.

## Belum diuji

- Di peramban atau HP asli dengan akun admin produksi: membuat soal, menyetujuinya, dan mengunggah gambar.

## Bila harus dibatalkan

Kembalikan portal, fungsi, dan `storage.rules` dari tag `rilis-beranda-instagram-2026-12-08`. Soal yang sudah ditulis admin tetap sah di Firestore dan tidak perlu dihapus. Pembatalan belum diuji.
