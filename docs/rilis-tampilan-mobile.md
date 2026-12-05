# Rilis tampilan mobile (Safari iOS), 5 Desember 2026

Audit portal yang dibuka lewat Safari di ponsel, bukan build aplikasi. Audit memakai iOS Simulator (iPhone 17e, 390 pt) dengan data emulator lokal dan mencakup semua peran: belum masuk, siswa tanpa program, pendaftar, peserta, tentor, fasilitator, dan admin. Produksi tidak disentuh selama audit.

- Commit: `4656aaf`, `bcd6f65`, `b035c8b`, dan `494090d` di `main`. Tag: `rilis-tampilan-mobile-2026-12-05`.
- Deploy: hanya `hosting:kertas-kosong-portal`, dengan `VERSI_PORTAL=2026-12-05-2005-494090d`. Fungsi dan rules tidak berubah.
- Gate: `flutter analyze` bersih, `flutter test` 3863 lulus, dan build web release berhasil.
- Sesudah deploy, `/masuk` dan `/v` produksi dicek di iPhone 17 Pro Max tanpa login.

## Yang diperbaiki

1. Sesudah tombol Keluar, akun berikutnya di ponsel yang sama tidak lagi dibawa ke halaman terakhir akun sebelumnya. Sesi yang berakhir sendiri tetap mengingat halamannya.
2. Editor program di ponsel:
   - Header menciut ke baris status saat keyboard terbuka. Sebelumnya `AdminShell` membuang ukuran keyboard, jadi header tetap tinggi.
   - Saat isi digulir turun, panel kesiapan disembunyikan. Spanduk seperti catatan server sesudah Simpan tetap terlihat.
3. Kolom yang difokus di dialog tidak lagi tertutup keyboard Safari (contohnya dialog "Program baru"). Kolom kode absen memberi ruang untuk tombol Kirim di atas keypad angka.
4. Dropdown dengan teks panjang tidak lagi meluap keluar layar:
   - di pengaturan tryout, pilihan "Siapa yang boleh mengerjakan" (meluap 119 px) dan batas pelanggaran;
   - pilihan bacaan di editor soal;
   - pilihan subtes di dialog darurat.
5. Beranda fasilitator mengurutkan pertemuan menurut tanggal, bukan menurut mapel.
6. Label fase tampil "Fase 1", bukan "Fase 1: Fase 1".
7. Filter Jadwal dan Perpustakaan tampil dua kolom di ponsel.
8. Ubin poin dan hadir di beranda peserta mengisi baris.
9. Font tidak lagi menggambar "3x" sebagai "3×". Fitur `calt` Plus Jakarta Sans dimatikan.
10. Dialog di ponsel berjarak 16 dp dari tepi layar, bukan 40 dp.

## Catatan

- Seed data uji dibuat dengan `functions/scripts/data-uji-e2e.mjs --target=emulator`.
- Hook `predeploy` hosting portal sudah menjalankan `build-produksi.sh`, jadi `VERSI_PORTAL` yang live adalah hasil build saat deploy.
- Di emulator, `/v/<kode>` menampilkan "Server tidak dapat dihubungi" sesudah halaman dimuat ulang. Di produksi halaman itu benar.
- Layar QR seminar belum dicek di ponsel, karena absen seminar hanya terbuka untuk program yang sudah terbit.
