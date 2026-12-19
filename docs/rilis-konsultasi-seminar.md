# Rilis Konsultasi Jurusan untuk peserta seminar, 19 Desember 2026

Kontraknya ada di [program-bimbel.md](program-bimbel.md), amandemen A-179.

- Status: rules, enam fungsi, dan portal (`VERSI_PORTAL=2026-12-19-1146-219b4d1`) di-deploy 19 Desember 2026 atas izin pemilik. Halaman privasi (`hosting:kertas-kosong`) di-deploy hari yang sama setelah pemilik menyetujui teksnya. Setelah itu `konsultasi` di Seminar Ayo Kuliah 2027 (`Zb028h0RMUeRy92mMq61`) dinyalakan langsung di Firestore atas permintaan pemilik. Commit `85142e3` dan `219b4d1` di `main`, tag `rilis-konsultasi-seminar-2026-12-19`.
- Sesudah deploy: `main.dart.js` produksi memuat versi baru dan `konsultasiSeminar`; `periksa-fungsi-publik.mjs` melaporkan 22 callable publik.
- Gate: `functions` `npm test` 2868 lulus, `test:emulator` 5124 dari 5126 lulus (dua tes kaskade dengan ekspektasi salah, diperbaiki; `alur-bimbel-kaskade` diulang 57 dari 57 lulus), uji mutasi rules 117 dari 117 mutan terbunuh (baru: F88-F99), `flutter analyze` bersih, semua 4202 tes portal yang masuk git lulus, `flutter build web` berhasil, `kontrak:dart -- --cek` sama.
- Urutan deploy: `firestore.rules`, lalu enam fungsi (`kelolaProgram`, `hapusAkunSaya`, `keluarProgram`, `kelolaPendaftar`, `hapusPendaftarProgram`, `retensi`), lalu `hosting:kertas-kosong-portal` lewat `apps/portal/tool/build-produksi.sh`, lalu `hosting:kertas-kosong` (halaman privasi) setelah pemilik menyetujui teksnya. Indeks dan `storage.rules` tidak berubah.
  - Rules lebih dulu: portal baru menulis `konsultasiSeminar/{uid}` dan membaca `alumni` lewat seminar, dan rules lama menolak keduanya.
  - `kelolaProgram` sebelum portal: editor baru mengirim `konsultasi` untuk seminar juga, dan fungsi lama menolak `true` untuk seminar ("Konsultasi Jurusan hanya untuk program bimbel.").
  - Lima fungsi selain `kelolaProgram` memakai registri hapus `KOLEKSI_DATA_PER_UID`, jadi perlu versi baru supaya penunjuk `konsultasiSeminar` ikut terhapus. Fungsi lain tidak berubah perilakunya.
- Sesudah deploy: centang **Aktifkan Konsultasi Jurusan** di langkah **Info** seminar yang ingin dibuka (mis. Seminar Ayo Kuliah 2027). Tanpa centang ini peserta seminar tetap tidak melihat apa pun.

## Yang berubah

1. Seminar boleh mencentang **Aktifkan Konsultasi Jurusan**, saat dibuat dan di langkah **Info**. Keterangannya menyebut peserta seminar.
2. Peserta seminar yang pendaftarannya **Diterima** di seminar yang mencentangnya melihat tombol **Konsultasi Jurusan** di kartu **Seminar** (beranda dan `/daftar`), dan menu **Konsultasi** di rel layar lebar. Bilah bawah ponsel tidak berubah.
3. `/konsultasi` terbuka untuk akun tanpa keanggotaan bimbel; halamannya menjaga sendiri. Akun tanpa hak tetap melihat "Belum terdaftar".
4. Peserta seminar tidak punya `keanggotaan`, jadi sebelum membaca direktori portal menulis penunjuk `konsultasiSeminar/{uid}` (`programId`, `diperbarui`). Rules `alumni` memeriksa ulang bahwa program yang ditunjuk adalah seminar yang mencentang `konsultasi` dan pendaftaran pemanggil di sana `diterima`. Penunjuk ke program lain tidak membuka apa pun, jadi klien tidak perlu dipercaya.
5. Penunjuk ikut terhapus saat akun dihapus, dan saat orang itu keluar atau dihapus panitia dari seminar yang ditunjuknya. Halaman privasi menyebut peserta seminar dan catatan seminar Konsultasi Jurusan; versi kebijakan tetap `2026-12-08` tanpa persetujuan ulang (preseden A-170).
6. Pesan pembuka WhatsApp peserta seminar menyebut peran "peserta" dan judul seminarnya.

## Batas yang diketahui

- `get` atau `list` `alumni` memakai paling banyak 7 pencarian dokumen di rules (bimbel 2, seminar 3, `admin()` 2). Batas Firestore 10, tetapi aturan kerja proyek 5; tercatat sebagai pengecualian di butir 19.
- Bila seseorang diterima di beberapa seminar yang membuka Konsultasi Jurusan, yang dibuat paling akhir yang dipakai. Seminar yang sudah selesai tetap membuka direktori selama centangnya menyala.

## Belum diuji

- Di peramban atau HP asli dengan akun produksi.

## Bila harus dibatalkan

Deploy ulang portal dan rules dari `f6fbc88`. Matikan dulu centang Konsultasi Jurusan di semua seminar, karena `kelolaProgram` lama menolak menyimpan seminar yang masih mencentangnya. Dokumen `konsultasiSeminar` yang tersisa tidak berbahaya dan bisa dibiarkan.
