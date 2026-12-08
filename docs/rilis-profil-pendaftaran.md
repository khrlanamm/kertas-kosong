# Rilis profil akun dan pendaftaran, 8 Desember 2026

Rombakan profil akun dan formulir pendaftaran, berlaku untuk peserta, tentor, dan fasilitator. Kontraknya ada di [program-bimbel.md](program-bimbel.md), amandemen A-160 sampai A-169.

- Commit: `5479eeb..374d3d8` di `main`. Tag: `rilis-profil-pendaftaran-2026-12-08`.
- Deploy (dijalankan agen atas izin eksplisit pemilik): 23 fungsi satu per satu, `firestore.rules`, `storage.rules`, `hosting:kertas-kosong-portal` (`VERSI_PORTAL=2026-12-08-1150-374d3d8`), dan `hosting:kertas-kosong`. Indeks tidak berubah.
- Gate: `functions` `npm test` 2859 lulus, `test:emulator` 5003 lulus, `uji:e2e:emulator` lulus, `flutter analyze` bersih, `flutter test` 3881 lulus, build web portal dan website (24 halaman) berhasil. Alur HP dicoba di browser terhadap emulator.
- Sesudah deploy: 22 callable publik lolos `periksa-fungsi-publik.mjs`. Halaman masuk, layar buat akun, dan pengalihan tautan pendaftaran dicek di portal produksi pada ukuran HP tanpa login. `/privasi` menampilkan 8 Desember 2026.

## Yang berubah

1. Setiap akun wajib melengkapi profil: foto, nama, nomor WhatsApp, tanggal lahir, alamat di Indonesia (provinsi, kabupaten atau kota, alamat lengkap, kode pos), dan status (siswa SMA, gap year, S1, atau S2) beserta datanya. Yang tinggal di luar negeri juga mengisi negara dan kotanya.
2. Pendaftaran program mensyaratkan profil lengkap. Orang yang membuka tautan pendaftaran tanpa akun membuat akun, melengkapi profil, lalu kembali ke formulir.
3. Admin memilih status yang boleh mendaftar untuk tiap program dan tiap peran.
4. Pertanyaan tambahan mendukung keterangan dan gambar, teks dengan batas karakter, pilihan (tombol radio, atau dropdown mulai 5 pilihan), unggah gambar, dan unggah PDF.
5. Bukti follow Instagram dan YouTube dihapus.
6. Kartu data otomatis di editor program dan di formulir menunjukkan data profil dan data status yang sudah terkumpul.
7. Berkas jawaban opsional bisa dihapus (A-169).
8. Negara domisili dipilih lewat dialog dengan pencarian.
9. Kebijakan privasi diperbarui; versi persetujuan `2026-12-08`.

## Tambahan teks privasi, 8 Desember 2026

Atas permintaan pemilik, "Hak kamu" di `/privasi` kini menyebut bahwa berkas jawaban pendaftaran bisa diganti, dan yang tidak wajib bisa dihapus. Hanya `hosting:kertas-kosong` yang di-deploy ulang. Versi persetujuan tetap `2026-12-08`: saat perubahan ini dibuat, produksi tidak punya program atau pendaftar, dan tidak ada akun yang menyetujui versi tersebut.

## Data produksi yang dihapus sebelum deploy

- 20 akun uji `uji.*@example.com`, profilnya, dan 2 butir bank soal buatan mereka (`data-uji-e2e.mjs --bersihkan=e2e-20261203-144658`).
- Satu akun Google (login dan profil) dan program "Seminar Ayo Kuliah 2027", sesuai keputusan pemilik.
- Tidak disentuh: akun admin, koleksi portal lama, dan berkas website.

Sesudahnya tidak ada program di produksi. Program baru harus diberi pilihan status yang boleh mendaftar.

## Belum diuji

- Masuk dengan Google, keyboard dan kamera di HP asli, dan URL gambar soal di produksi.

## Batasan yang diketahui

- Pendaftaran seminar tidak menyalin foto profil.
- Pada ukuran HP di browser komputer, roda mouse tidak menggulir editor program selama panel "Kesiapan program" terbuka. Melipat panel mengatasinya. Penyebabnya belum diselidiki.

## Bila harus dibatalkan

Server membandingkan versi persetujuan persis, jadi fungsi, rules, portal, dan website harus dikembalikan bersama, dari tag `rilis-tampilan-mobile-2026-12-05`. Pembatalan belum diuji. Rules lama menolak kunci profil yang tidak dikenalnya, sehingga akun yang sudah mengisi profil baru bisa gagal menyimpan profil sesudah pembatalan.
