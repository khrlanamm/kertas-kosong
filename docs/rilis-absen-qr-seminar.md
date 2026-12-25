# Rilis: absen seminar lewat QR (25 Desember 2026)

- Isi: perbaikan satu cacat berat. Memindai QR absen seminar di portal web selalu ditolak dengan "Kode di layar sudah berganti". Kode 6 digit dan absen kelas bimbel tidak terkena.
- Commit yang di-deploy: `34c7cb7`. Tag: `rilis-absen-qr-seminar-2026-12-25`.
- Deploy 25 Desember 2026 pukul 05.41 WIB: hanya `hosting:kertas-kosong-portal`, dengan `VERSI_PORTAL=2026-12-25-0540-34c7cb7`. Fungsi, rules, indeks, dan website tidak berubah.
- Tes: `flutter analyze` bersih, portal 4.478 lulus, unit functions 2.924 lulus. Di Chrome tanpa layar dengan emulator, absen lewat QR berhasil saat sudah masuk, saat belum masuk, dan lewat **Daftar di tempat**. Berkas `main.dart.js` yang tayang sama persis dengan hasil build dan lolos pemeriksaan di bawah. Belum dicoba dengan HP sungguhan.

## Sebabnya

dart2js 3.13.3 salah mengompilasi variabel lokal yang dipakai closure dan diisi di dalam `catch` sesudah `await`: sesudah blok `try` nilainya dibaca dari tempat yang salah. Di `halaman_absen.dart` akibatnya id program terbaca sebagai galat, jadi permintaan absen tidak pernah dikirim. `flutter test` berjalan di Dart VM dan tidak melihat cacat ini.

Pemeriksaan program seminar sekarang ada di fungsi tersendiri yang mengembalikan galatnya. `apps/portal/tool/periksa-kompilasi.mjs` memindai hasil build dan menggagalkan deploy bila bentuk yang salah itu muncul lagi. Belakangan ternyata cacatnya juga mengenai `try` tanpa `await` dan variabel yang hanya kadang diisi di dalam `try`; lihat [portal.md](portal.md) bagian 10.

## Pemeriksaan manual

- [ ] Halaman **Profil** menampilkan versi portal yang baru.
- [ ] Buka absen di program seminar uji, pindai QR dengan kamera HP memakai akun peserta yang sudah diterima, dan pastikan muncul tanda berhasil. Jangan memakai akun admin: di program sungguhan admin memang ditolak.

## Bila harus dibatalkan

Deploy ulang portal dari tag `rilis-skor-utbk-1000-2026-12-24`. QR seminar akan gagal lagi, jadi pakai kode 6 digit.
