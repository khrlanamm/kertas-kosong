# Rilis urutan pilihan mapel staf, 10 Desember 2026

Kontraknya ada di [program-bimbel.md](program-bimbel.md), amandemen A-175.

- Commit: `e3910fa` di `main`. Tag: `rilis-urutan-mapel-2026-12-10`.
- Deploy (dijalankan agen atas izin pemilik): hanya `hosting:kertas-kosong-portal`, dengan `VERSI_PORTAL=2026-12-10-1333-e3910fa`. Fungsi, rules, indeks, dan website tidak berubah.
- Gate: `flutter analyze` bersih, semua 3927 tes portal yang masuk git lulus.
- Sesudah deploy, `main.dart.js` produksi memuat versi baru dan teks "Urutan pilihan menentukan prioritas", dan tidak lagi memuat "Cocok preferensi".

## Yang berubah

1. Formulir tentor dan fasilitator, bagian **Mapel dan pengalaman**, memuat spanduk **Urutan pilihan menentukan prioritas**: urutan centang menjadi Pilihan 1, 2, dan 3; Pilihan 1 adalah pilihan utama; panitia mengutamakan urutan ini; urutan diubah dengan melepas lalu mencentang lagi.
2. Tiap mapel yang dicentang diberi label "Pilihan 1" sampai "Pilihan 3". Urutan yang dikirim sama dengan urutan label.
3. Detail pendaftar admin, CSV pendaftar, dan **Data saya** menampilkan pilihan mapel bernomor, misalnya "1. Pengetahuan Kuantitatif, 2. Penalaran Matematika".
4. Langkah **Penempatan**: tanda "Cocok preferensi" diganti "Pilihan 1", "Pilihan 2", atau "Pilihan 3". Pemilih orang mengurutkan kandidat menurut nomor pilihan mapel sel itu. **Saran penempatan** mendahulukan nomor pilihan terkecil.

Server dan bentuk data tidak berubah: `pilihanMapel` sejak awal tersimpan menurut urutan centang, jadi pendaftaran lama langsung tampil bernomor.

## Belum diuji

- Di peramban atau HP asli dengan akun produksi: formulir tentor atau fasilitator, detail pendaftar, dan langkah Penempatan.

## Bila harus dibatalkan

Kembalikan portal dari tag `rilis-admin-beranda-2026-12-10` dan deploy ulang `hosting:kertas-kosong-portal`. Tidak ada data yang perlu diubah. Pembatalan belum diuji.
