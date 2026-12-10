# Rilis jenis kelamin di profil, 10 Desember 2026

Kontraknya ada di [program-bimbel.md](program-bimbel.md), amandemen A-176.

- Commit: `7dfc855`, `e1941f0`, `887a8c9`, dan `538da21` di `main`, ditambah `63f3906` (perbaikan dua label tebal di panduan dan portal.md dari rilis sebelumnya, supaya `npm test` hijau). Tag: `rilis-jenis-kelamin-2026-12-10`.
- Deploy (dijalankan agen atas izin pemilik): `firestore.rules`, fungsi, lalu `hosting:kertas-kosong-portal` (`VERSI_PORTAL=2026-12-10-1555-63f3906`) dan `hosting:kertas-kosong` (halaman privasi). Indeks dan `storage.rules` tidak berubah. Kuota CPU Cloud Run menolak enam fungsi pada deploy penuh (`aturPengerjaan`, `batalDaftarProgram`, `kelolaPresensi`, `hitungUlangSkor`, `kelolaPendaftar`, `retensi`); semuanya berhasil setelah diulang satu per satu. `daftarProgram`, yang menyalin profil, berhasil sejak deploy penuh.
- Gate: `functions` `npm test` 2864 lulus, `test:emulator` 5020 lulus, uji mutasi rules 104 dari 104 mutan terbunuh ditambah mutan baru F87, `flutter analyze` bersih, semua 4144 tes portal yang masuk git lulus.
- Sesudah deploy: `main.dart.js` produksi memuat versi baru dan teks "Pilih jenis kelamin"; halaman privasi produksi menyebut jenis kelamin. `periksa-fungsi-publik.mjs` melaporkan 22 callable publik.

## Yang berubah

1. Formulir Profil punya kolom **Jenis kelamin** tepat di bawah Nama lengkap, dengan dua pilihan: Laki-laki dan Perempuan. Kolom ini wajib setiap kali profil disimpan, juga saat akun lama menyunting profilnya. Mengganti pilihan dihitung sebagai perubahan yang belum disimpan.
2. Akun yang sudah ada dibiarkan: pemeriksaan kelengkapan profil tidak memintanya, jadi akun lama tidak tertahan gerbang profil dan tetap bisa mendaftar program dan seminar.
3. Tersimpan sebagai `jenisKelamin` (`lakiLaki` atau `perempuan`). Rules menolak nilai lain dan menerima dokumen tanpa kolom ini.
4. Pendaftaran baru menyalin jenis kelamin bila profilnya sudah mengisi. Tampil di ringkasan profil, **Data saya**, detail pendaftar admin, kotak **Data otomatis** di editor, dan kolom CSV pendaftar **Jenis kelamin**. Pendaftaran lama tidak diisi surut; akun lama yang belum mengisi tampil "Belum diisi".
5. Teks persetujuan pendaftaran dan kebijakan privasi menyebut jenis kelamin. Versi kebijakan tetap `2026-12-08` tanpa persetujuan ulang, seperti saat username Instagram ditambahkan (A-170).

## Belum diuji

- Di peramban atau HP asli dengan akun produksi: mengisi jenis kelamin di Profil, akun lama yang menyunting profil, dan CSV pendaftar.

## Bila harus dibatalkan

Bangun ulang dan deploy portal dari `eb7236a` (rilis tampilan admin dan anggota, tepat sebelum rilis ini). Rules lama menolak dokumen profil yang sudah berisi `jenisKelamin`, jadi `firestore.rules` hanya boleh dikembalikan setelah kolom itu dihapus dari semua profil. Pembatalan belum diuji.
