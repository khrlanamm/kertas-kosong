# Rilis kontak alumni, profil terbaru, menu Pengguna, dan pesan penerimaan, 19 Desember 2026

Kontraknya ada di [program-bimbel.md](program-bimbel.md), amandemen A-180 sampai A-183. Branch `fitur/penerimaan-kontak-pengguna`.

- Status: di-deploy 19 Desember 2026 atas izin pemilik: `firestore.rules`, fungsi `ambilFoto` lalu `kelolaKabar` (satu per satu, tanpa kendala kuota), portal (`VERSI_PORTAL=2026-12-19-1518-34a4b6f`), dan website (halaman privasi, teks disetujui pemilik). Tag `rilis-penerimaan-pengguna-2026-12-19`.
- Sesudah deploy: `main.dart.js` produksi memuat versi baru dan "Pesan penerimaan"; `/privasi` menyebut kontak TikTok; `periksa-fungsi-publik.mjs` melaporkan 22 callable publik.
- Commit: `22edeb8` (A-180), `ff5bf8b` dan `660606f` (A-181), `3cacf06` (A-182), `5820e0b` (A-183), ditambah commit dokumen ini.

## Urutan deploy

1. `firestore.rules`. Portal baru menulis `alumni` dengan kunci `email`, `instagram`, dan `tiktok`, dan rules lama menolaknya. Rules baru mewajibkan ketiga kunci itu, jadi jangan menyimpan alumni dari portal lama selama jeda antara langkah 1 dan 3. Membaca alumni tetap aman.
2. Fungsi `ambilFoto` (aksi baru `akunAdmin`, A-181) dan `kelolaKabar` (aksi baru `penerimaanSimpan`, A-183). Portal baru memanggil keduanya. Fungsi lain tidak berubah perilakunya.
3. `hosting:kertas-kosong-portal` lewat `apps/portal/tool/build-produksi.sh`.
4. `hosting:kertas-kosong` (halaman privasi: kontak alumni dan Foto Profil yang dilihat admin) setelah pemilik menyetujui teksnya.

Indeks dan `storage.rules` tidak berubah. Kueri `pendaftarSemuaAdmin` (collection group `pendaftar` tanpa saringan) memakai indeks bawaan.

## Yang berubah

1. **Kontak alumni (A-180).** WhatsApp, Email, Instagram, dan TikTok, semuanya tidak wajib. Kartu alumni menampilkan satu tombol per kontak yang terisi, atau "Kontak belum tersedia.". Alumni lama tanpa kunci baru tetap terbaca; kuncinya ditulis saat alumni itu disimpan lagi.
2. **Profil terbaru untuk admin (A-181).** Panel detail pendaftar menampilkan blok **Profil terbaru** dari akun, berisi kolom yang berbeda dari data saat mendaftar. Tombol foto membuka Foto Profil terbaru, dengan pilihan **Lihat foto saat mendaftar**. Data saat mendaftar tidak ditimpa.
3. **Menu Pengguna (A-182).** Foto Profil terbaru, pendaftaran di semua program, saringan lanjutan (program, jenis, peran, status, status pendidikan, jenis kelamin, foto), detail per akun, dan **Ekspor** ke ZIP berisi `data-pengguna.xlsx` dan folder `foto/`.
4. **Pesan penerimaan (A-183).** Kartu per peran di langkah Pendaftaran. Pilihannya pengumuman dengan tombol konfirmasi atau formulir. Popup tampil bagi yang diterima sampai mereka menanggapi. Tanggapan dilihat lewat **Lihat tanggapan**.

## Gate

- `functions` `npm test`: 2890 lulus, 0 gagal.
- `flutter analyze` bersih. Semua 4245 tes portal yang masuk git lulus. `test/_layar` adalah tes tangkapan layar lokal yang dikecualikan dari git; isinya dari 3 Desember dan sudah usang.
- `test:emulator`: 5153 lulus, 0 gagal. Uji mutasi rules: 119 dari 119 mutan terbunuh (baru: F100 email alumni bebas, F101 TikTok alumni bebas).

## Batas yang diketahui

- Menu Pengguna membaca paling banyak 5000 pendaftaran sekaligus dan memberi peringatan bila batas itu tercapai.
- Ekspor dibuat di peramban. Ratusan akun berfoto butuh beberapa menit dan memori peramban sebesar total fotonya.
- `salin` program tidak menyalin pesan penerimaan.
- Pendaftar yang diterima di lebih dari 10 program hanya melihat kabar dari 10 program terbaru (batas lama kabar).

## Belum diuji

- Di peramban atau HP asli dengan akun produksi: popup pesan penerimaan, ekspor ZIP dibuka di Excel dan Numbers, dan tautan foto dari Excel.

## Bila harus dibatalkan

Deploy ulang portal, rules, `ambilFoto`, dan `kelolaKabar` dari `main` sebelum merge. Matikan pesan penerimaan yang aktif lebih dulu, karena portal lama menampilkannya sebagai formulir biasa tanpa pertanyaan. Alumni yang sudah menyimpan kontak baru ditolak rules lama saat disunting, jadi kosongkan dulu kunci `email`, `instagram`, dan `tiktok` lewat konsol, atau biarkan alumni itu tidak disunting.
