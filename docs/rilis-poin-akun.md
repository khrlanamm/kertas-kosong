# Rilis hapus akun satu jalur dan kartu poin ringkas, 10 Desember 2026

Lanjutan rilis rapikan tampilan (`docs/rilis-rapikan-tampilan.md`). Pemilik memilih dua sisa audit: hapus akun hanya di satu tempat, dan kartu Poin, Lencana, dan Riwayat di beranda peserta digabung.

- Commit: `8de37e7` dan `14603e2` di `main`. Tag: `rilis-poin-akun-2026-12-10`.
- Deploy: hanya `hosting:kertas-kosong-portal`, dengan `VERSI_PORTAL=2026-12-10-1639-14603e2`. Fungsi, rules, dan situs tidak berubah.
- Gate: `flutter analyze` bersih dan 4180 tes portal lulus.
- Deploy berjalan saat Mac memakai baterai (78%), dengan izin eksplisit pemilik.

## Keputusan pemilik

- Kartu poin: satu kartu ringkas. Rinciannya tetap di halaman Peringkat dan Riwayat poin.
- Label "Alumni" dan bilah logo admin di ponsel tidak dikerjakan.

## Yang berubah

1. Hapus akun hanya ada di Data saya. Tombol **Hapus akun dan data saya** di Profil membuka `/data-saya?bagian=hapus-akun`, yang langsung menggulir ke blok **Hapus akun saya**.
   - Jalur lama di Profil memperingatkan terlalu sedikit dan tidak menghapus draf formulir di peramban.
   - Kebijakan privasi dan FAQ situs tetap benar, karena keduanya menyuruh mulai dari halaman Profil.
2. Beranda peserta punya satu kartu **Poin dan peringkat**, berisi:
   - poin dan hadir;
   - posisi dan urutan kelas sendiri;
   - tujuh ikon lencana dengan jumlah yang diraih dan lencana yang paling dekat;
   - tiga **Poin terbaru**.

   Klasemen kelas, deskripsi lencana, dan ringkasan per sumber ada di `/peringkat` dan `/peringkat/riwayat`.

## Catatan

- **Lihat semua lencana** membuka `/peringkat` dari atas. Panel Lencanamu ada di bagian bawah halaman itu.
- Data saya baru menggulir ke blok hapus akun sesudah semua bagian selesai dimuat.
- Belum dicek di peramban dengan akun produksi.
