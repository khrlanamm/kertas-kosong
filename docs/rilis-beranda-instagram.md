# Rilis seminar di beranda dan username Instagram, 8 Desember 2026

Kontraknya ada di [program-bimbel.md](program-bimbel.md), amandemen A-170 dan A-171.

- Commit: `80d6c7d..3b1642a` di `main`. Tag: `rilis-beranda-instagram-2026-12-08`.
- Deploy (dijalankan agen atas izin pemilik): `firestore.rules`, `hosting:kertas-kosong-portal` (`VERSI_PORTAL=2026-12-08-2255-3b1642a`), `hosting:kertas-kosong`, lalu 23 fungsi (`daftarProgram` dan `kelolaProgram` lebih dulu). Satu kelompok fungsi sempat ditolak kuota CPU dan berhasil diulang 15 menit kemudian. Indeks dan Storage rules tidak berubah.
- Gate: `functions` `npm test` 2863 lulus, `test:emulator` 5006 lulus, `uji:e2e:emulator` lulus, `flutter analyze` bersih, `flutter test` 3901 lulus, build web portal dan website (24 halaman) berhasil. Tampilan beranda diperiksa lewat tangkapan layar dari tes widget, bukan di browser.
- Sesudah deploy: 22 callable publik lolos `periksa-fungsi-publik.mjs`, `/privasi` menyebut username Instagram.

## Yang berubah

1. Seminar tampil di beranda: yang sudah didaftar (dengan statusnya) dan yang pendaftarannya dibuka atau akan dibuka. Berlaku juga di beranda anggota bimbel. Sebelumnya siswa tidak melihat seminar di mana pun.
2. "Pantau Instagram kami" menjadi tautan ke Instagram komunitas.
3. Username Instagram wajib di profil. Akun lama diminta mengisinya saat membuka portal. Pendaftaran yang sudah masuk tidak diisi surut.
4. Teks persetujuan dan kebijakan privasi menyebut username Instagram. Versi kebijakan tetap `2026-12-08` tanpa persetujuan ulang (keputusan pemilik).

## Belum diuji

- Di HP asli dan di portal produksi dengan akun siswa.

## Bila harus dibatalkan

Kembalikan portal, website, dan fungsi dari tag `rilis-profil-pendaftaran-2026-12-08`, tetapi pertahankan `firestore.rules` yang baru: rules lama menolak profil yang sudah berisi `instagram`. Pembatalan belum diuji.
