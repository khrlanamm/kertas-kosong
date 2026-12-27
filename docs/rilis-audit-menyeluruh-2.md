# Rilis: perbaikan audit menyeluruh portal, tahap 3 (27 Desember 2026)

- Isi: amandemen A-199 sampai A-205, A-216 sampai A-218, dan A-226 sampai A-230 di [program-bimbel.md](program-bimbel.md). Ini tahap terakhir. Tahap sebelumnya: [absen seminar lewat QR](rilis-absen-qr-seminar.md) dan [tahap 2](rilis-audit-menyeluruh-1.md).
- Status: **tayang sejak 27 Desember 2026 pukul 15.00 WIB** dengan izin pemilik, dari commit `35b37b2a`, tag `rilis-audit-menyeluruh-2-2026-12-27`.
- Deploy: 23 fungsi satu per satu pukul 14.34 sampai 14.58 tanpa kuota yang tertolak, lalu portal pukul 14.59 (`VERSI_PORTAL=2026-12-27-1458-35b37b2a`), lalu website pukul 15.00.
- Yang ikut naik: fungsi, portal, dan website (halaman `/privasi` dan PDF panduan relawan revisi 27 Desember). Rules, indeks, dan migrasi data tidak ada.
- Urutan yang harus dijaga: fungsi satu per satu karena kuota CPU, lalu portal, lalu website. Perintahnya ada di [rilis-bimbel.md](rilis-bimbel.md) bagian 4. Kerjakan saat tidak ada tryout yang sedang berlangsung.
- Tenggat: rilis dan pemeriksaannya selesai sebelum pendaftaran peserta dibuka, 31 Desember 2026 pukul 00.00 WIB.
- Hasil tes (commit `4f98bdcd`, 27 Desember 2026): unit functions 3.231 lulus, kontrak Dart sama, `flutter analyze` bersih, tes portal 6.904 lulus, tes rules 4.557 lulus, dan 1.003 tes alur emulator lulus. Hasil build lolos pemindai kompilasi. Enam penguji mengulang alur semua peran di Chrome tanpa layar terhadap emulator: akun baru, pendaftaran, hari seminar, hari kelas, tryout, dan layar admin. Yang mereka temukan sudah dibereskan dan diulang di build akhir. Tidak ada masalah yang menahan rilis.
- Panduan: [panduan admin](panduan-admin-bimbel.md), [portal.md](portal.md), dan [rencana uji Desember](uji-coba-desember.md) sudah mengikuti rilis ini.

## Yang berubah

Bagian ini hanya memuat perubahan yang paling terasa. Rincian dan alasannya ada di amandemen yang disebut di tiap butir.

### Semua orang

- Portal lebih cepat terbuka: unduhan sebelum halaman pertama tampil berkurang sekitar 2,2 MB. Pembaca rumus dan format teks menyusul di belakang, dan waktu subtes tryout baru berjalan sesudah pembaca itu siap (A-229).
- Berganti akun di tab yang sama tidak lagi menampilkan data akun sebelumnya. Memuat ulang halaman di antaranya tidak perlu lagi (A-201).
- **Keluar** bertanya dulu bila browser menyimpan draf pendaftaran akun itu (A-200).
- Alamat `www.` dan `http://` di kabar, panduan, dan materi dibuka sebagai https (A-226).

### Peserta dan pendaftar

- Beranda pendaftar menampilkan catatan panitia, ucapan diterima, dan jalan ke halaman program. Peserta melihat kelas yang sedang berlangsung lebih dulu, dan kartu **Kelas yang bisa kamu kejar** menyebut abstrak yang ditolak dan kelas terlewat yang rekamannya sudah ada (A-199).
- Peringkat dan Perpustakaan program lama tetap bisa dibuka dari `/daftar` dan Data saya sesudah mendaftar di program baru (A-199).
- `/absen` menyebut sebab yang benar bila seseorang tidak bisa absen. **Kirim** tetap bisa ditekan sesudah panitia membuka kunci percobaan, dan yang sudah hadir di seminar melihat tanggal dan jam hadirnya (A-200).
- `/jadwal` lebih ringkas dan memuat nama hari. Kartu abstrak menulis batas kirimnya dan alasan bila abstrak tidak bisa diubah lagi (A-201).
- Tombol masuk kelas mengikuti layanannya: **Buka Google Meet** atau **Buka Zoom** (A-202).
- Kabar yang diperbaiki lalu diterbitkan lagi muncul sekali lagi bagi yang sudah membacanya. Foto di formulir kabar diperkecil sendiri, dan pesan galatnya selalu terlihat di atas tombol (A-217, A-218).
- Isi soal: pilihan seperti "> 5" dan "- 5" tampil utuh, tanda persen di rumus tampil, dan rumus serta tabel tidak lagi terpotong di ponsel (A-226).
- Tryout: layar dijaga tetap menyala, browser bertanya sebelum tab ditutup selama ada jawaban yang belum tersimpan, dan tautan di soal hanya berupa teks. Subtes yang ditinggalkan saat koneksi putus menunggu jawaban lamanya sampai sebelum dilanjutkan, dan **Kumpulkan** ditahan selama masih ada yang belum terkirim (A-226, A-227).

### Tentor dan fasilitator

- Tautan Meet dan rekaman bisa ditempel apa adanya, termasuk seluruh teks undangan Google Kalender atau Zoom. **Hapus tautan** ada di dialog **Ubah Meet** (A-202).
- Beranda tentor memuat tombol Meet mulai 24 jam sebelum kelas. Beranda fasilitator menaruh kelas yang berjalan paling atas (A-201).
- **Soal saya**: soal yang diubah di tempat lain diberi tahu, dan catatan revisi tetap terbaca sampai soalnya diajukan lagi. **Soal lain dengan bacaan ini** membuka soal baru dengan mapel, bacaan, dan kelompok yang sama (A-227, A-228).
- Unggahan materi yang tidak maju memberi tahu sebabnya dan bisa dibatalkan seketika (A-202).

### Admin

- **Peringkat**: baris menampilkan nama lengkap, kelas, dan email. **Riwayat poin** menampilkan semua catatan beserta pemberinya, dan peserta yang belum punya poin tampil di bawah papan. CSV memuat poin per sumber (A-216).
- **Kabar**: kabar yang waktunya lewat bertanda **Berakhir**. Dua admin di kabar yang sama saling diberi tahu. Hasil formulir menampilkan jawaban utuh, dan CSV-nya memuat yang belum mengisi (A-217, A-218).
- Survei syarat sertifikat seminar hanya untuk peserta yang tercatat hadir (A-217).
- **Sertifikat**: nomor unik tanpa membedakan huruf besar kecil dan spasi. Tab **Daftar** bisa dicari, orang yang sertifikatnya pernah dicabut ditandai, dan dialog yang ditolak server terbuka lagi dengan isiannya (A-203).
- **Pemantauan**: admin membuka halaman pertemuan untuk memasang Meet dan rekaman, dan mengelola materi siapa pun (A-202).
- **Bank soal**: admin bisa menghapus soal dengan status apa pun kecuali draf tentor, selama soalnya tidak ada di tryout. Jendela salin menyebut berapa soal yang disalin dan dilewati (A-228).
- Editor soal dan materi: selama server belum menjawab, formulirnya terkunci dan tersimpan satu kali saja begitu tersambung. Di editor soal tryout, **Simpan & tambah lagi** membawa bacaan dan tipe soalnya (A-227).
- **Konsultasi Jurusan**: pencarian mengenal singkatan kampus, dan direktori besar tidak lagi berat di ponsel (A-204).
- **Pengguna** menulis pukul berapa pendaftaran dibaca, dengan tombol **Muat ulang** (A-203).

### Data dan privasi

- `/privasi` memuat rincian yang lebih lengkap: poin yang terbaca akun lain, masa simpan tiap jenis data, dan apa yang tetap ada sesudah akun dihapus (A-230). Versi persetujuan tetap `2026-12-08`, jadi tidak ada yang perlu menyetujui ulang.
- Data tryout tersimpan sampai akunnya dihapus. Menghapusnya bersama data program menunggu keputusan pemilik (A-230).

## Yang perlu dilakukan panitia

- Muat ulang tab portal yang masih terbuka saat spanduk "Versi baru portal tersedia." tampil.
- Terbitkan survei syarat sertifikat sebelum **Sertifikat bisa dibuka** dinyalakan. Orang yang sudah membuka sertifikatnya lebih dulu tidak wajib mengisinya lagi.
- Pada malam 31 Desember, tekan **Muat ulang** di menu **Pengguna** sebelum mengekspor.
- Beri tahu alumni yang datanya diisi sebelum 18 Desember 2026 bahwa peserta seminar juga melihat kontaknya. Persetujuan mereka waktu itu hanya menyebut anggota program.
- Tanda persen di rumus soal tampil benar, juga di soal lama. Soalnya tidak perlu ditulis ulang.
- Gambar soal harus diunggah ke portal. Gambar dari situs lain tidak tampil, dan editor menolaknya.

## Pemeriksaan sesudah deploy

- [x] `versi.json` di portal menyebut commit rilis ini, dan `bagian.json` memuat satu bagian.
- [x] `node functions/scripts/periksa-fungsi-publik.mjs --proyek=kertas-kosong`: 22 callable terbuka untuk umum.
- [ ] Halaman publik (`/masuk`, `/daftar`, tautan pendaftaran, `/absen`, `/v`) terbuka tanpa galat. Sudah dilihat di Chrome lebar 390 dan 1366 piksel; ponsel asli belum.
- [x] Admin: daftar program, Peringkat, dan Bank soal tampil; satu soal berumus tampil utuh.
- [x] Log fungsi tanpa galat baru sampai 15.05 WIB.
- [ ] Log `retensi` sesudah pukul 03.00 WIB: `galat` 0, dan tidak ada data program yang terhapus.

## Bila harus dibatalkan

1. Portal dulu, dan biasanya cukup itu saja: di Firebase Console, Hosting situs `kertas-kosong-portal`, kembalikan ke rilis 26 Desember 2026 pukul 18.20 WIB (`VERSI_PORTAL=2026-12-26-1819-50bbbe2c`), atau deploy ulang dari tag `rilis-audit-menyeluruh-1-2026-12-26`. Jangan mundur sampai rilis 25 Desember: perbaikan tahap 2 ikut hilang.
2. Fungsi baru boleh tetap terpasang. Bentuk masukannya tidak berubah, jadi portal tahap 2 bisa memakainya. Bila fungsinya sendiri yang bermasalah, deploy ulang fungsi itu dari tag yang sama.
3. Rules, indeks, dan storage tidak berubah di rilis ini, jadi tidak perlu disentuh.
4. Yang terlihat sesudah portal mundur: popup kabar yang sudah ditutup bisa tampil sekali lagi, dan tab yang masih memakai portal tahap 3 meminta dimuat ulang saat membuka halaman berumus.

## Batas yang diketahui

- Selama tab portal lama masih terbuka, popup kabar yang sudah ditutup di portal baru bisa tampil sekali lagi. Muat ulang tab lama itu.
- Menghapus materi saat penyimpanan berkas tidak terjangkau: berkasnya masih bisa terhapus sesudah pesan "belum selesai". Ulangi penghapusannya.
- Gambar soal yang soalnya dihapus atau diganti satu per satu masih tersimpan di Storage.
- Tab yang tertinggal lebih dari 9 rilis dan belum pernah memuat pembaca rumus harus dimuat ulang.
- Belum diuji di perangkat asli: masuk dengan Google, Safari di iPhone, kamera untuk QR dan foto, pembaca layar TalkBack dan VoiceOver, serta membuka CSV di Excel dan Google Sheets.
