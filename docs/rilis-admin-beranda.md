# Rilis beranda admin ke panel admin, 10 Desember 2026

Kontraknya ada di [program-bimbel.md](program-bimbel.md), amandemen A-174.

- Commit: `760d332` di `main`. Tag: `rilis-admin-beranda-2026-12-10`.
- Deploy (dijalankan agen atas izin pemilik): hanya `hosting:kertas-kosong-portal`, dengan `VERSI_PORTAL=2026-12-10-1325-760d332`. Fungsi, rules, indeks, dan website tidak berubah.
- Gate: `flutter analyze` bersih, semua 3922 tes portal yang masuk git lulus.
- Sesudah deploy, `main.dart.js` produksi memuat versi baru dan tidak lagi memuat teks "Tampilan anggota" atau "Kamu masuk sebagai admin".

## Yang berubah

1. Menu akun admin tidak lagi memuat **Tampilan anggota**. Admin tetap melihat **Panel admin**.
2. Admin yang membuka `/beranda` dialihkan ke `/admin/program`, juga bila akunnya terdaftar di sebuah program.
3. Kartu "Kamu masuk sebagai admin" di `/beranda` dihapus.
4. Rute anggota lain (`/jadwal`, `/perpustakaan`, `/peringkat`, `/pertemuan`, layar QR) tetap terbuka bagi admin.

## Belum diuji

- Di peramban atau HP asli dengan akun admin produksi: menu akun dan pengalihan `/beranda`.

## Bila harus dibatalkan

Kembalikan portal dari tag `rilis-fase-bank-soal-2026-12-09` dan deploy ulang `hosting:kertas-kosong-portal`. Tidak ada data yang perlu diubah. Pembatalan belum diuji.
