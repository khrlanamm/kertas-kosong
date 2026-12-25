# Rilis: satu nama portal (25 Desember 2026)

Bagian portal dari audit website ([audit-web-2026-12.md](audit-web-2026-12.md)). Rilis ini terpisah dari dua rilis website.

- Status: **tayang sejak 25 Desember 2026 pukul 14.50 WIB** dengan izin pemilik, dari commit `d03e52a`, `VERSI_PORTAL=2026-12-25-1449-d03e52a`, tag `rilis-portal-nama-2026-12-25`.
- Yang di-deploy hanya `hosting:kertas-kosong-portal`. Website, fungsi, rules, dan indeks tidak berubah.

## Yang berubah

1. **Nama.** Portal sekarang selalu disebut Portal Ayo Kuliah, sama dengan di website: di layar masuk, layar muat, tab browser, pratinjau tautan di WhatsApp, dan ikon di layar utama HP. Dulu sebagian tempat menulis "Portal Bimbel Ayo Kuliah", padahal seminar juga mendaftar di sini. Namanya ditulis satu kali di `Konfigurasi.namaPortal`, dan tes `situs.test.mjs` membandingkannya dengan website.
2. **Sebelum masuk.** Orang yang membuka tautan pendaftaran melihat nama programnya, misalnya "Daftar sebagai peserta Seminar Ayo Kuliah 2027", sebelum membuat akun.
3. **Bantuan.** Di bawah formulir masuk ada tulisan bahwa portal ini gratis dan dikelola Komunitas Kertas Kosong, serta tautan ke Kebijakan Privasi, Bantuan, dan website.
4. **Layar muat halaman verifikasi.** Orang yang memindai QR sertifikat atau surat membaca "Verifikasi dokumen", bukan pesan tentang akun.
5. **Pembaca layar.** Tombol pertama yang dibacakan sekarang berbahasa Indonesia: "Aktifkan dukungan pembaca layar".
6. **Mesin pencari.** Peta situs portal hanya memuat halaman utamanya, karena semua alamat portal memakai satu halaman yang sama.

Ikon portal yang sudah dipasang di HP bisa tetap memakai nama lama sampai browser memperbaruinya. Data dan akun tidak berubah.

## Tes

- `flutter analyze` bersih, `flutter test` 4.480 lulus. Unit website dan dokumen 182 lulus, termasuk tes baru yang gagal bila "Portal Bimbel" muncul lagi di kode.
- Build produksi dibuka di Chrome tanpa layar dan di WebKit (mesin Safari) pada ukuran HP: halaman masuk, `/v`, `/v` dengan kode yang salah, dan tautan pendaftaran seminar. Nama, tulisan layar muat, label pembaca layar, dan tautan di bawah formulir sesuai, tanpa error JavaScript.
- Belum dicoba: masuk dengan Google di HP sungguhan. Bagian itu tidak diubah.

## Sesudah deploy

- [x] Halaman masuk, `/v`, dan `/program/seminar-ayo-kuliah-2027/daftar/peserta` terbuka dan memakai nama baru.
- [x] Berkas `main.dart.js` yang tayang sama persis dengan hasil build.
- [x] Admin yang sudah masuk tetap masuk, dan halaman Profil menulis versi yang baru.
- [ ] Masuk dengan Google dicoba di HP sungguhan.

## Bila harus dibatalkan

Di Firebase console, buka Hosting situs `kertas-kosong-portal` dan kembalikan rilis sebelumnya. Pilihan lain: deploy ulang `hosting:kertas-kosong-portal` dari tag `rilis-absen-qr-seminar-2026-12-25`, dari folder kerja yang lengkap ([rilis-bimbel.md](rilis-bimbel.md), langkah 3).
