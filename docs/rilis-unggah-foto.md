# Rilis: unggah Foto Profil tahan koneksi putus (24 Desember 2026)

- Isi: A-187 di [program-bimbel.md](program-bimbel.md). Foto dikirim ulang otomatis sampai 3 kali, kegagalan menetap di kolom foto dengan tombol **Kirim ulang foto**, dan kegagalan dicatat lewat `ambilFoto.laporGagal`.
- Commit: `d8dffa2` (fitur) dan `62409d8` (halaman privasi). Tag: `rilis-unggah-foto-2026-12-24`.
- Deploy (dijalankan agen atas izin pemilik): fungsi `ambilFoto` dan `hosting:kertas-kosong`, lalu `hosting:kertas-kosong-portal` (`VERSI_PORTAL=2026-12-24-1611-62409d8`). Fungsi lain, rules, dan indeks tidak berubah. `VERSI_KEBIJAKAN` tidak dinaikkan.
- Tes: unit functions 2.895, portal 4.330, emulator pendaftaran dan akun 129, dan uji Chromium ukuran HP dengan koneksi diputus saat foto dikirim.
- Terbuka: uji di iPhone sungguhan.
- Membaca log kegagalan: [panduan admin](panduan-admin-bimbel.md), bagian 17, "Foto Profil gagal diunggah".
