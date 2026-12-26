# Rencana uji coba Desember

Rencana uji dengan data dummy untuk Portal Ayo Kuliah sebelum pendaftaran asli dibuka. Semua skenario dijalankan di produksi, di dalam satu program uji yang ditandai "[UJI]", dengan akun uji milik panitia. Hasilnya menentukan apakah rilis boleh dilanjutkan. Cara memakai fitur dijelaskan di [panduan-admin-bimbel.md](panduan-admin-bimbel.md); urutan rilis dan pembersihan akhir ada di [rilis-bimbel.md](rilis-bimbel.md).

Nama tombol ditulis tebal persis seperti di layar. Setiap skenario punya langkah, hasil yang diharapkan, dan kotak centang untuk dicatat penguji.

## 1. Persiapan

### Akun

Empat akun cukup: satu admin dan satu akun untuk tiap peran (peserta, tentor, fasilitator).

- Semua akun harus bisa masuk dengan Google, atau email dan sandi yang sudah diverifikasi lewat tautan di email, dan sudah melengkapi profil. Pakai kotak surat milik panitia (misalnya alias plus dari email pengurus). Jangan menulis alamat email sungguhan di lembar hasil.
- Akun admin adalah akun pemilik yang sudah dijadikan admin. Cara menjadikan admin ada di [portal.md](portal.md).
- Satu akun bisa berputar memerankan tiga peran. Aturannya satu program satu peran pada satu waktu, jadi agar akun yang sama bisa mendaftar lagi sebagai peran lain, pendaftaran lamanya harus dilepas dulu: **Batalkan pendaftaran** selama menunggu, **Keluar dari program** di **Data saya** sesudah diterima, atau admin menekan **Hapus pendaftar**. Cara terakhir juga dipakai di S3 dan S11.
- Pakai gambar netral (bukan foto orang sungguhan) untuk Foto Profil uji.
- Siapkan satu ponsel Android (Chrome) dan satu iPhone (Safari) untuk S6 dan daftar periksa ponsel.

### Data uji siap pakai (alternatif)

`functions/scripts/data-uji-e2e.mjs` menyiapkan program uji lengkap di produksi dalam sekitar satu menit, supaya skenario peran bisa langsung dicoba tanpa mengisi semuanya dengan tangan. Isinya:

- program "[UJI] Bimbel Desember" dengan 2 kelas, 7 mapel, dan 2 fase dua minggu yang dimulai Senin berikutnya (atau `--mulai=YYYY-MM-DD`), sehingga ada 28 pertemuan pukul 19.00 sampai 21.00 WIB;
- 20 akun `uji.*@example.com` yang sudah terverifikasi dan memakai satu sandi bersama: 7 tentor (satu per mapel, di kelas A dan B), 2 fasilitator (satu per kelas), 8 peserta diterima, dan 3 pendaftar menunggu;
- contoh Meet fase 1, materi, dua soal bank soal yang diajukan, dan satu tryout program.

Program, jadwal, foto profil (gambar siluet, bukan foto orang), pendaftaran dengan jawaban dan satu unggahan gambar, seleksi, dan penempatan dibuat lewat callable asli oleh admin penyemai sementara. Akun penyemai itu dihapus begitu selesai, dan admin penguji tetap akun pemilik.

```bash
cd functions
node scripts/data-uji-e2e.mjs --target=emulator                                             # coba di emulator dulu
node scripts/data-uji-e2e.mjs --target=produksi --proyek=kertas-kosong --saya-paham             # buat di produksi
node scripts/data-uji-e2e.mjs --target=produksi --proyek=kertas-kosong --saya-paham --bersihkan=<runId>
```

Manifest `functions/.uji-e2e/<runId>.json` tidak masuk git karena memuat sandi. Pembersihan menghapus program, tryout, bank soal milik tentor uji, keanggotaan, foto, materi, profil, dan akun yang tercatat di manifest. Akun yang dibuat sendiri oleh penguji tidak ikut terhapus.

Batasan: fasilitator baru bisa membuka absen 60 menit sebelum pertemuan pertama. Sebelum itu, absen hanya bisa dicoba oleh admin. Abstrak baru bisa dicoba setelah pertemuan pertama selesai.

### Program uji

1. Admin membuat program dari menu **Program**: pilih **Bimbel**, judul "[UJI] Bimbel Desember", centang **Program uji coba (bisa dihapus bersih)**, tekan **Buat**.
2. Program uji yang sudah diterbitkan tidak tampil di daftar program bagi akun peserta, tetapi siapa pun yang memegang tautannya bisa membukanya dan mendaftar. Bagikan tautannya hanya kepada penguji dan jangan mengundang peserta asli. Hapus programnya (S12) sebelum pendaftaran asli dibuka. Tombol daftar di website tidak pernah menuju program uji: alamatnya sudah tetap ke program Ayo Kuliah 2027.
3. Fase 1 sebaiknya sudah dimulai beberapa hari sebelum hari uji dan masih berlangsung pada hari uji, supaya ada pertemuan yang sudah selesai (untuk S10) dan yang berlangsung sekarang (untuk S6 dan S7).

### Sebelum mulai

- [ ] Jalankan pemeriksaan baca-saja produksi dan simpan hasilnya (lihat [rilis-bimbel.md](rilis-bimbel.md)): `node functions/scripts/periksa-produksi.mjs --proyek=<id-proyek>`.
- [ ] Pastikan Firestore punya Point-in-Time Recovery dan backup (perintahnya ada di [portal.md](portal.md)).
- [ ] Catat versi portal yang diuji: **Profil**, bagian "Versi portal". Bila tertulis "dev", build produksi belum membawa versi.
- [ ] Siapkan lembar hasil (bagian 6) dan folder tangkapan layar yang aman (tanpa data pribadi).
- [ ] Untuk uji beban (bagian 4): putuskan nilai `MIN_ABSEN` dan terapkan fungsinya lebih dulu bila diubah.

## 2. Skenario

### S1. Membuat program

Langkah:

1. Admin membuka `/admin/program` dan membuat program uji seperti di atas.
2. Langkah **Struktur**: tekan **Pakai 7 mapel UTBK**, isi tiga fase bertanggal, tekan **Simpan**, lalu **Buat pertemuan**.
3. Langkah **Pendaftaran**: isi **Buka** dan **Tutup** untuk tiga peran, kuota, **Seleksi manual**, info, dan panduan. Di **Status yang boleh mendaftar**, centang **Siswa SMA** dan **Gap Year** untuk peserta, serta **Mahasiswa/Lulusan S1** dan **Mahasiswa/Lulusan S2** untuk tentor dan fasilitator. Untuk peserta, tekan **Tambah pertanyaan** dan buat satu pertanyaan tiap jenis (**Teks**, **Pilihan**, **Unggah gambar**, **Unggah PDF**), salah satunya dengan alamat web di keterangan dan **Tambah gambar**. Tekan **Simpan**.
4. Langkah **Info**: pastikan tanggal berakhir terisi (**Pakai bawaan**). Langkah **Poin**: biarkan bawaan.
5. Baca panel **Kesiapan program**, lalu di langkah **Lanjutan** tekan **Terbitkan**.

Hasil yang diharapkan:

- Ringkasan struktur tertulis "2 kelas x 7 mapel x 3 fase = 42 pertemuan" dan tombol berubah menjadi **Selaraskan pertemuan** setelah pertemuan dibuat.
- Sebelum terbit, akun peserta melihat "Program tidak ditemukan." untuk tautan program. Sesudah terbit, tautan program terbuka. Di `/daftar`, program uji hanya tampil bagi admin.
- Negatif: selama centang status yang wajib masih kosong, panel kesiapan menandainya dan terbit ditolak; menerbitkan tanpa kuota peserta, atau tanpa kuota tentor atau fasilitator yang **Buka** dan **Tutup**-nya terisi, ditolak dengan pesan kuota 1 sampai 300, dan panel sudah menandainya "Harus diperbaiki"; menerbitkan sebelum **Buat pertemuan** ditolak dan jendela "Program belum bisa diterbitkan" menyebut alasannya. Tombol jendela itu membuka langkah yang harus dibereskan, dan **Mengerti** kembali ke langkah **Lanjutan** di editor yang sama.
- Setelah ada pendaftar (S2), **Kembalikan ke draf** tidak bisa dipakai.

Centang:

- [ ] Program uji dibuat dan ditandai "Uji"
- [ ] 42 pertemuan dan 14 slot terbentuk
- [ ] Panel kesiapan sesuai kenyataan
- [ ] Terbit berhasil dan program terlihat oleh peserta
- [ ] Penolakan terbit tanpa status, kuota, atau pertemuan benar
- [ ] Empat jenis pertanyaan, keterangan, dan gambar penjelas tersimpan

### S2. Mendaftar tiga peran dengan foto

Langkah:

1. Dengan akun yang belum ada, buka tautan pendaftaran peserta dari langkah **Pendaftaran** (`/program/<id>/daftar/peserta`). Halaman masuk terbuka di mode membuat akun; sesudah memverifikasi email, lengkapi profil sebagai siswa SMA termasuk Foto Profil. Portal kembali ke formulir.
2. Isi pertanyaan (termasuk unggahan gambar dan PDF), ketuk alamat web di keterangan, centang semua persetujuan, dan kirim.
3. Ulangi untuk tentor dengan akun berstatus S1 (`/daftar/tentor`) dan fasilitator (`/daftar/fasilitator`).
4. Uji sekali dengan tanggal lahir di bawah 18 tahun (diisi di Profil): formulir meminta satu persetujuan tambahan bahwa orang tua atau wali sudah mengizinkan.
5. Admin memeriksa langkah **Pendaftar**: tiga pendaftar berstatus Menunggu, foto tampil lewat **Tampilkan foto**, jawaban terbaca, berkas terbuka lewat **Lihat berkas**, dan pemakaian kuota benar.

Hasil yang diharapkan: pendaftaran berhasil dan peserta melihat statusnya di halaman program. Pendaftaran tidak mengirim email.

Negatif:

- Akun berstatus S1 membuka pendaftaran peserta yang hanya menerima SMA dan gap year: ditolak dengan alasan dan tombol ke Profil.
- Akun peserta mencoba mendaftar sebagai tentor di program yang sama: ditolak dengan pesan "Kamu sudah mendaftar sebagai peserta di program ini."
- Dua tab dengan akun yang sama menekan kirim hampir bersamaan (misalnya sebagai peserta dan sebagai tentor): tepat satu pendaftaran tersimpan, yang lain ditolak (dengan pesan peran lain atau "Server sedang sibuk. Coba lagi."). Periksa di **Pendaftar** bahwa hanya ada satu dokumen dan kuota hanya bertambah satu.
- Berkas PDF dipilih sebagai Foto Profil, atau gambar dipilih untuk pertanyaan **Unggah PDF**: ditolak saat dipilih.
- Berkas PDF lebih dari 2 MB ditolak saat dipilih, dengan pesan yang menyebut ukurannya.
- Mendaftar sebelum **Buka** atau sesudah **Tutup**: "Pendaftaran peserta belum dibuka." dan "Pendaftaran peserta sudah ditutup."
- Mengirim tanpa mencentang persetujuan atau tanpa jawaban wajib: formulir menolak, menggulir ke isian pertama yang salah, dan menulis daftarnya di atas tombol kirim. Mengetuk satu baris daftar itu membawa ke isiannya. Sebelum tombol kirim ditekan, isian yang masih kosong tidak ditandai merah.
- Peserta menekan **Batalkan pendaftaran** saat masih Menunggu: dialognya menyebut bahwa jawaban dan berkasnya ikut terhapus, dan sampai kapan ia bisa mendaftar lagi. Setelah **Ya, batalkan**: berhasil, dan bisa mendaftar lagi.

Centang:

- [ ] Tautan pendaftaran tanpa akun sampai ke formulir sesudah membuat akun dan melengkapi profil
- [ ] Tiga peran mendaftar
- [ ] Peserta di bawah 18 tahun diminta persetujuan izin orang tua
- [ ] Status yang tidak diterima ditolak dengan alasan
- [ ] Peran kedua di program yang sama ditolak
- [ ] Dua tab serentak menghasilkan satu pendaftaran
- [ ] Berkas yang salah jenis atau terlalu besar ditolak
- [ ] Jendela buka dan tutup ditegakkan
- [ ] Pembatalan pendaftaran berfungsi

### S2a. Data dari profil, pertanyaan, dan CSV

Langkah:

1. Akun dengan profil lengkap membuka formulir pendaftaran peserta. Data diri dan Foto Profil tampil terkunci di bagian **Data dari profil**. Tekan **Ubah di profil**, ubah alamat, tekan **Simpan perubahan**: portal kembali ke formulir dan alamat baru tampil.
2. Setelah terkirim, buka **Ubah data**: berkas tersimpan bisa dilihat, dan menyimpan tanpa memilih berkas baru berhasil.
3. Admin membuka panel detail pendaftar di langkah **Pendaftar**: profil sesuai statusnya, dan tiap unggahan terbuka lewat **Lihat berkas**.
4. Admin menekan **Unduh CSV** dan membuka berkasnya di Google Sheets: ada nomor WhatsApp saat mendaftar dan jawaban angka panjang seperti NISN (nol di depan tidak hilang), alamat, tanggal lahir, dan satu kolom per pertanyaan; isian yang diawali `=` tampil sebagai teks.
5. Ganti Foto Profil di halaman **Profil**: pilih foto ponsel tegak, geser dan perbesar di dialog **Potong foto**, tekan **Pakai foto**, lalu simpan. Ulangi di ponsel kecil dengan ukuran huruf terbesar: **Batal** dan **Pakai foto** tetap terlihat, dan menyeret fotonya tidak menggulir dialog. Admin membuka **Tampilkan foto** di pendaftar program yang masih berjalan, melihat foto baru yang persegi dan tidak miring, lalu menekan **Unduh foto**: berkasnya JPEG 1080 x 1080.
6. Admin mengubah centang status peserta menjadi hanya **Gap Year**: pendaftar lama tetap terdaftar, akun SMA baru ditolak.
7. Admin menyalin program (S12): salinan membawa centang status, pertanyaan, dan gambar penjelasnya.
8. Seminar uji dengan absen dibuka: orang baru daftar di tempat dan diminta profil lengkap serta jawaban wajib.
9. Admin membuka menu **Pengguna**, memilih program uji di filter **Program**, lalu menekan **Ekspor** dan **Data dan foto (ZIP)**. Ekstrak ZIP-nya, lalu buka `data-pengguna.xlsx` di Excel dan di Google Sheets: nomor WhatsApp utuh, No dan Tahun lulus bisa diurutkan sebagai angka, tiap pendaftaran tampil di barisnya sendiri di dalam sel, dan di Excel tautan di kolom **File foto** membuka fotonya. Ulangi dengan **Data saja (Excel)**.

Centang:

- [ ] Data profil terkunci di formulir dan diubah lewat Profil, lalu kembali ke formulir
- [ ] Ubah pendaftaran tanpa berkas baru berhasil
- [ ] Admin melihat profil dan membuka berkas jawaban
- [ ] CSV lengkap dan terbuka rapi
- [ ] Ekspor Pengguna terbuka rapi di Excel dan Google Sheets, dengan dan tanpa foto
- [ ] Ganti foto di Profil sampai ke pendaftaran yang berjalan
- [ ] Perubahan status hanya berlaku bagi pendaftar baru
- [ ] Daftar di tempat seminar menegakkan profil dan pertanyaan wajib

### S3. Seleksi dan penempatan

Langkah:

1. Admin menerima peserta dan memilih **Kelas bimbel**, atau menekan **Bagi kelas otomatis**. Terima tentor dan fasilitator.
2. Langkah **Penempatan**: tekan **Saran penempatan** atau pilih manual (tentor di kelas A mapel PU, fasilitator mapel PU), lalu **Simpan penempatan**.
3. Masuk sebagai tiap peran dan buka `/beranda`: peserta melihat kelasnya, tentor melihat "Slot mengajarmu", fasilitator melihat "Beranda fasilitator".
4. Admin menekan **Tolak** pada fasilitator yang sudah ditempatkan, lalu cek langkah **Penempatan**: slotnya kosong lagi. Terima kembali dan tempatkan lagi.
5. Uji catatan: sebelum memutuskan satu pendaftar peserta, admin mengisi **Catatan untuk pendaftar** dan menyimpannya. Lalu terima pendaftar itu tanpa kelas, buka berandanya, dan baru tempatkan di kelas.
6. Uji kuota: turunkan kuota peserta sama dengan jumlah pendaftar, lalu minta akun lain mendaftar dan satu pendaftar lama menekan **Ubah data**.
7. Uji "ditolak lengket": **Tolak** satu peserta, biarkan akun itu mendaftar ulang. Lalu admin menekan **Hapus pendaftar** (ketik HAPUS) dan akun itu mendaftar ulang.

Hasil yang diharapkan:

- Peserta berkelas melihat kelasnya; tentor dan fasilitator melihat slotnya.
- Menolak orang yang sudah ditempatkan mengeluarkannya dari slot dan dari akses kelas.
- Catatan panitia tampil di beranda pendaftar tanpa memuat ulang, dan **Ubah data** ada di bawahnya. Sesudah diterima tanpa kelas, berandanya menulis "Kamu diterima!" dengan catatan yang sama; begitu kelasnya terisi, beranda lengkap tampil.
- Kuota penuh menolak pendaftar baru dengan "Kuota pendaftaran sudah penuh." Pendaftar lama tetap bisa menyimpan perubahannya.
- Peserta yang ditolak mendapat "Pendaftaranmu di program ini tidak diterima." saat mendaftar ulang; setelah **Hapus pendaftar** ia bisa mendaftar lagi.
- Bagian "Kesiapan program" mengurangi peringatan seiring penempatan selesai.

Centang:

- [ ] Terima, tolak, dan bagi kelas berfungsi
- [ ] Penempatan tersimpan dan terlihat di beranda tentor dan fasilitator
- [ ] Penolakan mengeluarkan dari slot
- [ ] Kuota penuh ditegakkan
- [ ] "Ditolak lengket" dan pembebasannya benar

### S4. Jadwal 42 pertemuan dan peringatan bentrok

Langkah:

1. Langkah **Jadwal**: tekan **Isian cepat**, pilih **Berurutan** untuk fase 1 (tanggal awal, jam mulai, durasi), **Lihat pratinjau**, **Terapkan**, lalu **Simpan**.
2. Isi fase 2 dan 3 dengan **Salin dari fase lain**, dan coba **Samakan kelas**: selisih bawaannya selama satu pertemuan. Ganti menjadi 0, tekan **Lihat pratinjau**, lalu tekan **Batal**.
3. Pastikan ringkasan menunjukkan "42 dari 42 pertemuan sudah berjadwal".
4. Buat bentrok sengaja: jadwalkan mapel yang sama di kelas A dan kelas B pada jam yang sama, lalu dua mapel di kelas yang sama bersamaan. Tekan **Simpan**.
5. Atur satu pertemuan fase 1 pada waktu sekarang (mulai sedikit lebih awal dari sekarang dan selesai beberapa jam lagi) untuk S5 sampai S7.

Hasil yang diharapkan:

- Pratinjau dengan selisih 0 menulis "Ada N jadwal yang bertabrakan bila diterapkan." bila fasilitator mapelnya sama, dan **Terapkan** tetap bisa ditekan.
- Muncul "Ada N jadwal yang bertabrakan" dengan dua jenis kalimat: kelas yang sama punya dua pertemuan bersamaan, dan seorang pengajar mengajar dua pertemuan pada waktu yang sama. Selnya bertanda **Bentrok** dan tombol fase menyebut jumlahnya. Penyimpanan tetap berhasil dan mengetuk barisnya menyorot sel terkait.
- Negatif: tanggal di luar rentang fase ditolak dengan "Waktu di luar rentang <nama fase>."; jam selesai sebelum jam mulai ditolak dengan "Jam selesai harus setelah jam mulai."; durasi di bawah 15 menit atau di atas 6 jam ditolak dengan "Durasi pertemuan harus 15 menit sampai 6 jam."
- Mengubah tanggal fase sehingga pertemuan terjadwal keluar rentang menghasilkan catatan "Tersimpan, dengan catatan" dan jadwal tidak berubah otomatis. Selnya di langkah **Jadwal** bertanda **Di luar fase**, dan panel **Kesiapan program** menyebut pertemuannya sekitar satu detik kemudian, tanpa menekan **Segarkan**.

Centang:

- [ ] Isian cepat (tiga alat) menghasilkan jadwal benar
- [ ] 42 pertemuan berjadwal
- [ ] Peringatan bentrok kelas dan orang muncul dan tidak memblokir
- [ ] Penolakan jadwal tidak sah benar

### S5. Meet dan rekaman

Langkah:

1. Fasilitator membuka kartu pertemuan di `/beranda` dan menekan **Pasang Meet**. Tempel tautan berbentuk `https://meet.google.com/abc-defg-hij` (bentuknya saja yang diperiksa; tidak perlu rapat sungguhan). Ulangi lewat **Ubah Meet** dengan menempel `meet.google.com/abc-defg-hij` tanpa `https://`, lalu seluruh teks undangan dari Google Kalender. Bila ada, tempel juga undangan rapat Zoom berulang, yang memuat tautan kalender (berakhir dengan "ics") sebelum tautan rapatnya.
2. Peserta memeriksa tombol **Buka Google Meet** pada tiga keadaan: sebelum 15 menit sebelum mulai, selama jendela aktif, dan setelah pertemuan selesai.
3. Fasilitator menekan **Pasang rekaman** dan menempel tautan Google Drive, YouTube, atau rekaman Zoom, serta catatan pertemuan.
4. Akun yang terdaftar di program bimbel lain (boleh masih menunggu keputusan) membuka halaman pertemuan lewat alamatnya. Lalu akun yang belum mendaftar ke program apa pun membuka alamat yang sama.
5. Fasilitator membuka **Ubah Meet** pada pertemuan yang belum dimulai, menekan **Hapus tautan**, lalu **Hapus**.
6. Admin membuka langkah **Pemantauan**, mengetuk pertemuan itu, menekan **Lihat pertemuan**, lalu memasang lagi tautannya lewat **Pasang Meet**, dengan tautan Zoom seperti `https://us05web.zoom.us/j/123456789`. Di halaman yang sama, buka **Ubah rekaman dan catatan** pada pertemuan yang sudah punya rekaman, ubah catatannya saja, lalu simpan.
7. Di ponsel, putuskan internet, tekan **Simpan** di dialog **Ubah Meet**, tunggu 15 detik, lalu sambungkan lagi.

Hasil yang diharapkan:

- Tombol Meet aktif mulai 15 menit sebelum mulai sampai selesai, dengan keterangan "Tombol aktif 15 menit sebelum kelas dimulai." dan "Kelas ini sudah selesai." di luar jendela itu.
- Rekaman terlihat oleh anggota program lain; tautan Meet tidak. Akun tanpa program dialihkan ke Daftar program.
- Tempelan di langkah 1 tersimpan sebagai `https://meet.google.com/abc-defg-hij`. Dari undangan Zoom berulang yang tersimpan adalah tautan rapatnya, bukan tautan kalendernya.
- Sesudah langkah 5, kartu fasilitator menulis "Belum dipasang" dan peserta membaca "Tautan belum dipasang fasilitator."
- Sesudah langkah 6, tombol peserta bernama **Buka Zoom**, dan rekaman pertemuan yang catatannya diubah tetap ada.
- Pada langkah 7 dialog menulis "Koneksi terputus. Perubahan ini terkirim sendiri begitu tersambung lagi. Jangan tutup tab ini." dengan tombol **Tutup**; sesudah tersambung perubahannya tersimpan.
- Negatif, tautan Meet yang ditolak: `https://meet.google.com` dan `https://zoom.us` tanpa ruang, tautan kalender dari undangan Zoom, `https://meet.google.com.evil.example/x`, `https://evilzoom.us/j/1`, dan `https://meet.google.com@evil.example`. Tautan yang berawalan `http://` tidak ditolak, tetapi disimpan sebagai `https://`.
- Negatif, tautan rekaman yang ditolak: tautan Meet atau Zoom rapat (bukan rekaman), host `docs.google.com`, dan halaman depan seperti `https://drive.google.com`. Yang diterima: `drive.google.com`, `youtube.com`, `youtu.be`, dan `us02web.zoom.us` dengan jalur rekaman.
- Tempelan Zoom yang menyebut "Passcode" atau "Kode sandi" di luar tautannya ditolak dengan pesan yang menyebut kode sandi, di dialog Meet dan rekaman. Sesudah yang tersisa hanya tautannya, simpanannya diterima.
- Catatan pertemuan yang memuat tautan Meet atau Zoom ditolak.

Centang:

- [ ] Tautan Meet dipasang dan jendela 15 menit benar
- [ ] Rekaman dipasang dan terlihat oleh anggota program lain
- [ ] Tautan Meet tidak terlihat oleh anggota program lain
- [ ] Akun tanpa program dialihkan ke Daftar program
- [ ] Semua tautan tidak sah ditolak
- [ ] Tautan yang ditempel tanpa `https://` dirapikan, dan tautan bisa dihapus
- [ ] Admin memasang tautan dan mengubah catatan dari halaman pertemuan
- [ ] Catatan dengan tautan rapat ditolak

### S6. Absen QR

Pertemuan yang dipakai adalah yang berlangsung sekarang (S4 langkah 5). Fasilitator membuka `/pertemuan/<id-program>/<id-pertemuan>/qr` lewat **Buka layar QR** lalu menekan **Buka absen**, dan layarnya dibagikan ke laptop atau proyektor.

Langkah dan hasil:

| Uji | Langkah | Hasil yang diharapkan |
|---|---|---|
| Kamera ponsel, sudah login | Peserta memindai QR dengan kamera bawaan ponsel | Halaman absen terbuka dan langsung mengirim: "Absen berhasil", poin bertambah sebanyak poin hadir, dan peringkat tampil. Memindai lagi menghasilkan "Kamu sudah absen". |
| Belum login | Buka tautan QR di peramban baru tanpa sesi login | Diarahkan ke halaman masuk dengan kalimat "Masuk untuk absen.", bukan di mode membuat akun. Setelah masuk, kembali ke halaman absen dan absen terkirim otomatis. |
| Browser dalam aplikasi | Kirim tautan absen ke diri sendiri lewat Instagram atau WhatsApp, lalu buka di dalam aplikasi | Muncul peringatan "Buka di Chrome atau Safari bila gagal masuk". Setelah tautan disalin dan dibuka di Chrome atau Safari, absen berhasil. |
| Kode 6 digit | Peserta membuka tombol **Absen** di berandanya (atau `/absen`), memilih pertemuan, dan mengetik kode dengan spasi atau strip | Absen berhasil. Di berandanya tombol **Absen** pertemuan itu berganti menjadi "Kamu sudah absen" beserta waktunya. |
| Kode kedaluwarsa | Simpan tangkapan layar kode, tunggu lebih dari 2 menit, lalu pindai atau ketik | "Kode tidak valid atau sudah kedaluwarsa." |
| Absen ditutup | Fasilitator menekan **Tutup absen**; peserta lain mencoba | "Absen belum dibuka atau sudah ditutup." Setelah **Buka absen lagi**, peserta lain bisa absen. |
| Lintas kelas | Peserta kelas A memindai pertemuan kelas B | Berhasil, ditandai "lintas kelas", poin sebesar poin hadir ditambah tambahan lintas kelas, dan lencana Lintas kelas terbuka. |
| Kunci percobaan | Ketik 5 kode 6 digit yang salah berturut-turut | "Terlalu banyak percobaan. Coba lagi dalam 5 menit." Kode yang benar pun ditolak selama kunci. Admin menekan **Reset kunci percobaan** di langkah **Pemantauan**, dan peserta bisa langsung menekan **Kirim** lagi tanpa menunggu hitung mundurnya. |
| Fasilitator berhalangan | Tutup absennya. Admin membuka baris pertemuan itu di langkah **Pemantauan**, menekan **Buka layar QR**, lalu **Buka absen lagi** | Absen terbuka dari akun admin dan peserta bisa memindai. Sepulang dari layar QR, hitungan hadir di barisnya terbaru. |
| Kunci menetap | Ulangi 5 tebakan salah sebanyak tiga kali pada satu pembukaan, menunggu tiap jeda kunci 5 menit (sekitar 10 menit) | "Terlalu banyak percobaan. Minta fasilitator membuka ulang absen." Fasilitator menekan **Putar ulang kode**, dan peserta bisa absen lagi. |
| Bukan peserta | Akun tentor atau fasilitator membuka `/absen`; akun peserta tanpa kelas mengirim kode | Tentor dan fasilitator langsung membaca "Absen hanya untuk peserta", tanpa kolom kode. Peserta tanpa kelas membaca "Kelasmu belum ditentukan panitia." |
| Disiapkan lebih awal | Fasilitator membuka layar QR pertemuan yang mulai sekitar 65 menit lagi, lalu membiarkannya terbuka tanpa disentuh | **Buka absen** dan **Tambah hadir manual** mati, dengan kalimat mulai kapan bisa dipakai. **Buka absen** menyala sendiri 60 menit sebelum kelas, dan **Tambah hadir manual** saat kelas dimulai. |
| Mode layar bersama | Fasilitator menekan **Mode layar bersama** dan berbagi layar di Meet. Ulangi di laptop yang tersambung ke proyektor, tekan F11 (di Mac: Control + Command + F), lalu minta seorang peserta memindai dari kursi paling belakang | Layar hanya menampilkan QR dan kode, tanpa daftar hadir dan tombol. Di laptop kodenya ada di samping QR, keduanya terlihat tanpa menggulir, dan QR membesar sesudah F11. Kembali di browser atau ponsel hanya menutup mode ini; layar QR tetap terbuka. |
| Sambungan putus | Selama absen dibuka, matikan Wi-Fi laptop fasilitator, biarkan sekitar 8 menit, lalu nyalakan lagi | Paling lama sekitar 3 menit kemudian tampil "Kode baru belum bisa diambil." dengan jam berlakunya, dan peserta masih bisa absen dengan kode yang tampil. Sesudah jam itu QR diganti "Kode belum bisa dimuat." dan **Coba lagi**. Begitu tersambung, QR dan daftar hadir kembali sendiri. |

Catatan: salah memindai QR (token) tidak dihitung sebagai tebakan; hanya kode 6 digit yang dihitung. Kode berlaku sekitar 1 sampai 2 menit sejak tampil (kode berganti tiap 60 detik).

Centang:

- [ ] Pindai kamera, sudah login
- [ ] Pindai kamera, belum login
- [ ] Browser dalam aplikasi: peringatan dan jalan keluar
- [ ] Kode 6 digit
- [ ] Kode kedaluwarsa ditolak
- [ ] Absen ditutup ditolak, dibuka lagi diterima
- [ ] Lintas kelas
- [ ] Kunci percobaan dan reset
- [ ] Kunci menetap dan putar ulang kode
- [ ] Akun bukan peserta ditolak
- [ ] Layar QR disiapkan lebih awal: tombolnya menyala sendiri
- [ ] Mode layar bersama, dipindai dari kursi paling belakang
- [ ] Sambungan putus: peringatan, lalu QR kembali sendiri

### S7. Bonus, peringkat, klasemen, lencana

Langkah:

1. Di layar QR, fasilitator mengisi **Bonus** 3 untuk satu peserta dan menekan **Simpan bonus**. Coba nilai di atas bonus maksimal pada baris yang sudah tergulir keluar layar.
2. Fasilitator menambah peserta lain lewat **Tambah hadir manual** dengan mengetik nama lengkapnya, lalu menekan **Hapus hadir** pada satu catatan.
3. Peserta membuka `/peringkat`: tab **Semua**, kelas A, kelas B, baris "Kamu", dan **Klasemen kelas**. Peserta membuka `/beranda` untuk melihat poin dan **Lencana**.
4. Admin memberi **Koreksi poin** positif lalu mencoba koreksi yang membuat poin negatif. Lalu membuka **Riwayat poin** peserta itu, menekan **Hitung ulang peringkat**, dan menekan **Unduh CSV**.
5. Admin mengganti **Nama di papan peringkat** menjadi **Lengkap**, menyimpan, menunggu hitung ulang selesai, lalu mengembalikannya.
6. Opsional: tekan **Isi data contoh** untuk mengisi peringkat dengan peserta palsu.

Hasil yang diharapkan:

- Bonus tersimpan dan poin peserta bertambah; nilai di atas maksimal ditolak dengan "Bonus Siti A. harus bilangan bulat 0 sampai 5. Belum ada bonus yang disimpan." (dengan nama pesertanya), dan layar menggulir ke barisnya. Menyimpan angka yang sama dua kali tidak menambah poin dua kali.
- Nama lengkap menemukan orangnya, dengan keterangan bahwa portal memakai nama singkat. Hadir manual ditandai "Dicatat manual"; **Hapus hadir** mengembalikan poin.
- Peringkat dan klasemen kelas sesuai penjumlahan poin; poin yang sama berarti peringkat yang sama.
- Lencana yang relevan terbuka: Hadir perdana, Dapat bonus, dan Lintas kelas.
- Koreksi positif tampil di riwayat peserta beserta alasannya; koreksi yang membuat poin negatif ditolak. Di layar admin, catatan koreksi itu bertanda "Oleh kamu". **Hitung ulang peringkat** melaporkan peserta yang diperiksa dan diperbaiki.
- CSV peringkat memuat nama lengkap dan email. Lima kolom poin per sumbernya berjumlah sama dengan Total poin, dan peserta yang belum pernah hadir ada di baris paling bawah.
- Mengganti pengaturan nama mengubah nama di peringkat menjadi lengkap setelah hitung ulang.

Centang:

- [ ] Bonus mutlak dan batas maksimal
- [ ] Hadir manual dan hapus hadir
- [ ] Peringkat, baris "Kamu", dan klasemen kelas
- [ ] Lencana terbuka sesuai kejadian
- [ ] Koreksi poin, riwayat poin di layar admin, dan hitung ulang
- [ ] CSV peringkat
- [ ] Pengaturan nama tampil

### S8. Materi tentor

Langkah:

1. Tentor membuka kartu slotnya di `/beranda`, menekan **Kelola materi**, lalu menambahkan satu **Tambah tautan** (https), satu **Tambah catatan** (Markdown), dan satu **Unggah berkas** (PDF).
2. Peserta membuka `/perpustakaan` dan halaman pertemuan: materi tampil dan berkas bisa diunduh.
3. Tentor lain (atau akun lain) mencoba mengubah materi itu.
4. Di iPhone dengan Safari, peserta menekan **Buka berkas** pada PDF itu. Bila tab baru tidak muncul, tekan **Buka lagi**.
5. Tentor mengunggah berkas yang agak besar, memutus internet di tengahnya, menunggu 15 detik, lalu menekan **Batalkan unggahan**.
6. Admin membuka langkah **Pemantauan**, mengetuk pertemuan itu, menekan **Kelola materi**, lalu mengubah judul satu materi tentor dan menghapus materi berkasnya.

Hasil yang diharapkan:

- Materi tampil di perpustakaan dan halaman pertemuan semua akun yang sudah masuk, dengan nama tentor penulisnya.
- Tentor hanya bisa mengubah dan menghapus materinya sendiri, dan hanya pada slotnya. Admin bisa mengubah dan menghapus semua materi.
- Urutan materi di halaman pertemuan sama dengan di **Kelola materi**: yang ditambahkan lebih dulu di atas.
- Pada langkah 4 berkasnya terbuka, paling lambat sesudah **Buka lagi**.
- Pada langkah 5 formulir menulis "Unggahan belum bergerak. Periksa koneksimu." dan pembatalannya langsung berlaku tanpa menunggu tersambung.
- Kembali di browser atau ponsel selagi menulis catatan memunculkan "Buang perubahan?"; **Batal** mempertahankan tulisannya. Tanpa tulisan, Kembali dari **Kelola materi** membuka `/beranda` lagi.
- Negatif: catatan yang memuat tautan Meet atau Zoom ditolak ("Catatan tidak boleh memuat tautan rapat"); tautan materi ke Meet atau Zoom rapat ditolak ("Tautan rapat (Meet atau Zoom) tidak bisa dijadikan materi."); tautan `http://` ditolak; pertemuan yang sudah punya 20 materi menolak yang ke-21; berkas di atas 20 MB atau berjenis HTML atau SVG ditolak.

Centang:

- [ ] Tautan, catatan, dan berkas ditambahkan
- [ ] Materi terlihat dan berkas terunduh oleh peserta
- [ ] Tentor lain tidak bisa mengubah
- [ ] Berkas terbuka di Safari iPhone
- [ ] Unggahan yang terputus bisa dibatalkan
- [ ] Admin mengubah dan menghapus materi tentor
- [ ] Semua penolakan di atas benar

### S9. Bank soal

Langkah:

1. Tentor membuka **Soal saya**, menekan **Soal baru**, menulis satu soal pilihan ganda (dengan satu gambar), menekan **Simpan draf**, lalu **Ajukan**.
2. Admin membuka menu **Bank soal**, memilih filter **Diajukan**, mengetuk nomor soalnya untuk membuka **Tinjau soal**, lalu menekan **Minta revisi** dengan catatan.
3. Tentor membaca catatannya, memperbaiki, menekan **Simpan draf** (catatannya tetap terbaca), lalu **Ajukan** lagi. Admin menekan **Setujui**.
4. Admin membuat tryout di menu **Tryout** (dengan satu subtes) dan memilih program uji di tab Pengaturan, **Siapa yang boleh mengerjakan**, supaya tryout ini bisa ikut dihapus di S12. Lalu di **Bank soal** membuka **Daftar** mapel soal itu, menekan **Pilih yang disetujui** dan **Salin ke tryout**. Pilih **Tryout tujuan** dan periksa **Subtes tujuan**.
5. Buka tryout itu: soalnya ada, bergambar, dan kuncinya benar saat dikerjakan sebagai peserta.
6. Admin menekan **Soal baru** di **Bank soal**, memilih **Mapel soal**, menulis soal bergambar, lalu **Simpan dan setujui**. Di tryout tadi, tab **Subtes & soal**, menekan **Ambil dari bank soal**, memilih soal itu, **Lanjut**, **Kembali**, lalu **Lanjut** dan **Salin ke tryout**.
7. Buka soal yang sama di dua jendela, admin dengan **Ubah isi** di keduanya. Tulis perubahan di jendela pertama tanpa menyimpan, lalu ubah dan simpan di jendela kedua.

Hasil yang diharapkan:

- Soal yang diajukan tidak bisa diubah tentor sampai ditinjau; catatan revisi terbaca penulis.
- Salin ke tryout menghasilkan "1 soal disalin". Menyalin lagi ke tryout yang sama menampilkan "Tidak ada soal yang akan disalin: semuanya sudah ada di tryout ini." dan tombolnya mati. Gambar muncul di tryout.
- **Kembali** di langkah 6 membuka jendela pilihan dengan soal yang masih terpilih.
- Di langkah 7 jendela pertama memberi tahu bahwa soalnya diubah di tempat lain, dan tombol simpannya mati sampai dipilih **Muat versi terbaru** atau **Tetap pakai isianku**.
- Tentor tidak melihat soal tentor lain maupun kunci tryout. Soal buatan admin langsung berstatus Disetujui dan gambarnya ikut tersalin.
- Soal yang sudah diajukan atau disetujui tidak ikut terhapus saat program uji dihapus (S12); catat soal uji ini untuk dibersihkan.

Centang:

- [ ] Draf, ajukan, revisi, dan setujui
- [ ] Soal tersalin ke tryout dengan gambar
- [ ] Soal bank bekerja saat tryout dikerjakan
- [ ] Batas akses tentor benar

### S10. Abstrak

Langkah:

1. Pilih pertemuan yang sudah selesai (sebelum hari ini) dan pasang rekamannya lewat **Pasang rekaman**.
2. Peserta yang tidak hadir di pertemuan itu membuka halamannya: bagian "Tidak sempat hadir? Kirim abstrak". Isi ringkasan (paling sedikit 100 karakter) dan tekan **Kirim abstrak**.
3. Fasilitator membuka layar QR pertemuan itu, bagian **Abstrak menunggu tinjauan**, lalu menekan **Terima**.
4. Uji **Tolak** dengan catatan pada abstrak lain. Peserta membuka berandanya, mengetuk pertemuan itu di kartu **Kelas yang bisa kamu kejar**, lalu menekan **Perbaiki dan kirim ulang**.

Hasil yang diharapkan:

- Setelah diterima, status peserta menjadi "Diterima, +5 poin" dan total poin bertambah 5. Abstrak yang ditolak bisa diperbaiki dan dikirim ulang, dan pertemuannya hilang dari kartu di beranda selama menunggu tinjauan lagi.
- Negatif: ringkasan di bawah 100 karakter ditolak; peserta yang hadir di pertemuan itu tidak ditawari abstrak; sesudah masa abstrak lewat atau program berakhir tombol kirim hilang ("Batas waktu mengubah abstrak sudah lewat." atau "Program sudah berakhir, jadi abstrak tidak bisa diubah lagi."). Untuk menguji batas waktu, ubah **Masa abstrak (hari)** menjadi 1 pada program uji dan pakai pertemuan yang selesai lebih dari sehari lalu.

Centang:

- [ ] Kirim abstrak dan terima
- [ ] Poin abstrak masuk skor
- [ ] Tolak, perbaiki, dan kirim ulang
- [ ] Batas waktu dan batas karakter benar

### S11. Hapus data dan akun, lalu cek foto hilang

Langkah:

1. Admin menekan **Hapus pendaftar** pada akun tentor (ketik HAPUS, tekan **Hapus data**).
2. Peserta membuka `/data-saya`: tekan **Unduh data saya**, lalu **Keluar dari program** (ketik KELUAR). Isi dialognya menyebut jawaban formulir kabar ikut terhapus dan hasil tryout tetap ada.
3. Akun lain (peserta kedua atau fasilitator) menekan **Hapus akun saya** (ketik HAPUS). Sebelumnya buka portal dengan akun yang sama di perangkat kedua.
4. Di Firebase Console, buka Storage dan telusuri folder `foto/<id program>/`: folder milik ketiga akun tadi (foto pendaftaran dan berkas jawaban) harus hilang. Cek juga di Firestore bahwa `keanggotaan` dan `skor` milik mereka hilang.
5. Admin mencoba menghapus akunnya sendiri.
6. Buat akun baru, verifikasi emailnya, dan jangan isi profil. Tekan **Tidak jadi memakai portal? Hapus akun ini** di bawah formulir profil, lalu hapus akunnya.

Hasil yang diharapkan:

- Akun yang datanya dihapus kehilangan akses program dan keluar dari peringkat; slotnya kosong; hitungan program berkurang.
- Perangkat kedua keluar sendiri dalam beberapa detik dan menampilkan "Akun ini sudah dihapus."
- Foto pendaftaran dan berkas jawaban tidak ada lagi di Storage untuk akun yang dihapus (satu per satu).
- Yang tetap ada, sesuai kebijakan privasi: rekaman, materi tentor tanpa nama, dan soal bank yang sudah diajukan atau disetujui tanpa nama.
- Akun admin tidak bisa dihapus dari portal: "Akun admin tidak bisa dihapus. Minta admin lain menurunkan peranmu terlebih dahulu."

Centang:

- [ ] Hapus pendaftar membersihkan data dan slot
- [ ] Keluar dari program membersihkan data peserta
- [ ] Hapus akun menghapus akun dan data
- [ ] Foto dan berkas jawaban hilang dari Storage
- [ ] Admin tidak bisa menghapus dirinya
- [ ] Akun tanpa profil bisa menghapus dirinya tanpa mengisi data diri

### S12. Menyalin program lalu menghapus program uji

Langkah:

1. Di menu **Program**, buka menu titik tiga pada program uji lalu pilih **Salin**. Beri judul "[UJI] Salinan", pilih **Mulai fase 1 baru** beberapa pekan setelah fase 1 sumber, dan biarkan **Program uji coba (bisa dihapus bersih)** tercentang.
2. Buka salinannya: periksa fase, tanggal buka dan tutup, tanggal berakhir, dan jadwal yang bergeser; pertemuan 42 dan slot ada; tidak ada pendaftar, penempatan, materi, tautan Meet, absen, kabar, pesan penerimaan, atau templat nomor sertifikat.
3. Hapus kedua program uji: di langkah **Lanjutan** tekan **Hapus program**, baca "Yang ikut terhapus", centang tryout uji bila ada, ketik judul, dan tekan **Hapus program**.
4. Periksa Storage: folder `foto/<id program>/` dan `materi/<id program>/` hilang.
5. Bersihkan sisa yang tidak ikut terhapus: tryout uji dari S9 bila tidak dicentang di langkah 3, yang kembali menjadi draf bila masih terbit dan belum ditutup (menu **Tryout**, tab Pengaturan, **Hapus tryout**; tryout yang sudah dikerjakan peserta baru bisa dihapus di sana setelah akun pesertanya dihapus lewat **Hapus akun saya**), dan butir bank soal uji yang sudah diajukan atau disetujui (penghapusan program hanya melepaskannya dari program; hapus lewat Firebase Console, koleksi `bank_soal`).
6. Hapus akun uji yang tersisa lewat **Hapus akun saya** atau lewat Firebase Console (Authentication).
7. Jalankan lagi `node functions/scripts/periksa-produksi.mjs --proyek=<id-proyek>` dan bandingkan dengan hasil awal. `akunDihapus` (penanda akun yang baru dihapus) baru kembali 0 paling lama 2 hari kemudian.

Hasil yang diharapkan:

- Salinan berstatus Draf dan bertanda "Uji", dengan semua tanggal bergeser sebanyak selisih hari yang dipilih (jam pertemuan tetap), tanpa data orang.
- Penghapusan program uji menghapus semua datanya; butir bank soal yang masih draf atau perlu revisi ikut terhapus, yang sudah disetujui dipertahankan tanpa program.
- Hasil pemeriksaan produksi sesudah pembersihan kembali sama dengan sebelum uji: semua koleksi baru bernilai 0 dan tidak ada ujian uji yang tersisa. Selama butir bank soal uji masih ada, pemeriksaan melaporkan `bank_soal` tidak kosong; itu bukan kegagalan penghapusan program, melainkan sisa yang harus dihapus manual (langkah 5).
- Program asli (bukan uji) tidak menawarkan **Hapus program** sebelum datanya dibersihkan.

Centang:

- [ ] Salinan benar (tanggal bergeser, tanpa orang)
- [ ] Program uji dan salinannya terhapus bersih
- [ ] Storage bersih dari foto dan materi program
- [ ] Sisa tryout dan bank soal uji dibersihkan
- [ ] Hasil periksa-produksi kembali ke awal

### S13. Geser jadwal dengan alasan

Jalankan sesudah S6 dan sebelum S12, selagi program uji masih ada. Cara pakainya ada di [panduan admin bagian 8.1](panduan-admin-bimbel.md#81-geser-jadwal-dengan-alasan).

Langkah:

1. Fasilitator membuka `/beranda`, memilih pertemuan berjadwal yang absennya belum pernah dibuka, lalu menekan **Geser jadwal**. Periksa bahwa dialog menampilkan jadwal sekarang, rentang fase, dan catatan bahwa alasan bisa dibaca semua akun yang sudah terverifikasi.
2. Pilih **Tanggal baru** besok (masih di fase yang sama), **Jam mulai (WIB)**, dan **Jam selesai (WIB)**, isi **Alasan (wajib)** "Bentrok dengan ujian sekolah.", lalu tekan **Geser jadwal**.
3. Peserta kelas itu dan tentornya membuka `/beranda` dan `/jadwal`.
4. Fasilitator mencoba kasus negatif di dialog yang sama: alasan "Izin", alasan berisi `meet.google.com/abc-defg-hij`, jam mulai sebelum sekarang, tanggal di fase lain, dan jadwal yang sama dengan jadwal sekarang.
5. Fasilitator menggeser pertemuan lain ke jam yang sama dengan pertemuan di kelas yang sama.
6. Admin membuka langkah **Jadwal**, mengetuk sel pertemuan dari S6 (sudah punya absen), menekan **Geser dengan alasan**, lalu memindahkannya ke jam sebelumnya di hari yang sama dengan alasan "Mencatat jam kelas yang sebenarnya.".
7. Admin mengubah jam pertemuan dari langkah 2 lewat sel biasa lalu menekan **Simpan**.

Hasil yang diharapkan:

- Langkah 2: muncul "Jadwal digeser." dan kartu pertemuan menampilkan jadwal baru dengan tanda **Jadwal digeser**, jadwal semula, dan alasannya.
- Langkah 3: peserta dan tentor melihat tanda yang sama di beranda, di `/jadwal`, dan di halaman pertemuannya. Tombol Meet mengikuti jadwal baru.
- Langkah 4: berturut-turut "Alasan minimal 5 karakter.", "Alasan tidak boleh memuat tautan rapat.", "Jadwal baru harus setelah sekarang.", "Waktu di luar rentang <nama fase>.", dan tombol simpan tetap mati untuk jadwal yang sama.
- Kartu pertemuan dari S6 (absen pernah dibuka) tidak menampilkan **Geser jadwal**.
- Langkah 5: sebelum disimpan, dialog menampilkan "Jam ini bertabrakan" dengan kalimat bentrok dan tombolnya menjadi **Tetap geser**. Sesudah ditekan, jadwal tetap tersimpan dan "Jadwal baru bertabrakan" tampil; **Geser lagi** bisa mengembalikannya ke jam semula.
- Langkah 6: admin boleh memilih waktu yang sudah lewat; dialog hasil mengingatkan bahwa pertemuan sudah punya absen, dan absen peserta tidak berubah di **Pemantauan**. Bila jam lama dan jam barunya sudah lewat, lonceng kelas itu tidak mendapat kabar baru.
- Langkah 7: tanda **Jadwal digeser** pada pertemuan itu hilang karena jadwalnya diubah tanpa geser, dan lonceng kelas itu mendapat kabar dengan jam yang baru.

Centang:

- [ ] Fasilitator menggeser dengan alasan, tanda tampil untuk peserta dan tentor
- [ ] Penolakan alasan dan waktu benar
- [ ] Tombol tidak ada untuk pertemuan yang absennya pernah dibuka
- [ ] Peringatan bentrok tampil sebelum disimpan dan tidak memblokir
- [ ] Admin menggeser pertemuan berabsen dengan peringatan
- [ ] Tanda hilang setelah jadwal diubah lewat **Simpan**, dan kabarnya menyebut jam yang baru

### S14. Kabar, lonceng, dan popup formulir

Jalankan sesudah S3 dan sebelum S12, selagi program uji punya peserta diterima di kelas A dan B serta tentor. Siapkan satu berkas PDF kecil dan satu berkas teks (`.txt`). Cara pakainya ada di [panduan admin bagian 20](panduan-admin-bimbel.md#20-kabar-dan-formulir).

Langkah:

1. Admin membuka langkah **Kabar** program uji, menekan **Buat kabar**, mengisi judul "Libur akhir pekan", memilih **Info**, menyalakan **Tampilkan sebagai popup**, lalu menekan **Simpan** dan **Terbitkan**.
2. Peserta kelas A membuka `/beranda`, lalu menekan **Mengerti**, pindah ke `/jadwal`, dan memuat ulang halaman.
3. Admin membuat kabar **Formulir** "Pendataan SNBP" untuk peran peserta dan kelas A saja, dengan popup. Pertanyaan: pilihan "Status SNBP" (**Pakai Ya/Tidak**, **Wajib diisi**), teks "Kampus" (wajib, tampil hanya bila "Status SNBP" dijawab Ya), dan unggah berkas "Bukti" (tampil hanya bila Ya). Tekan **Sisipkan peringkat tryout** untuk tryout program uji (bila ada skornya), lalu **Terbitkan**.
4. Peserta kelas A membuka portal: tekan **Nanti**, pindah ke `/jadwal`, lalu buka halaman tryout. Muat ulang portal sesudahnya.
5. Peserta kelas A menekan **Kirim jawaban** tanpa mengisi, memilih Ya, mencoba berkas `.txt`, memilih foto dari kamera ponsel, menggantinya dengan PDF, mengisi kampus, dan mengirim.
6. Peserta kelas B, tentor, dan akun berprofil yang bukan anggota program membuka portal dan lonceng.
7. Admin membuka kabar "Pendataan SNBP": mencoba menghapus pertanyaan lama, menambah pertanyaan teks baru, lalu tab **Hasil**, **Lihat berkas**, dan **Unduh CSV**.
8. Peserta kelas A membuka `/kabar` dan menekan **Ubah jawaban**, mengganti kampus tanpa mengganti berkas, lalu mengirim.
9. Admin menekan **Tarik** pada formulir, lalu membuat kabar umum di menu **Kabar** dan menerbitkannya.
10. Admin membuka "Libur akhir pekan", menekan **Tarik**, mengubah satu kalimat di isinya, lalu menekan **Terbitkan**. Peserta kelas A membuka portal lagi.

Hasil yang diharapkan:

- Langkah 2: popup "Libur akhir pekan" muncul sekali di beranda dan tidak muncul lagi setelah **Mengerti**, juga setelah dimuat ulang dan di ponsel lain dengan akun yang sama.
- Langkah 4: popup formulir hilang setelah **Nanti** selama sesi itu, tidak muncul di halaman tryout, dan muncul lagi setelah portal dimuat ulang.
- Langkah 5: muncul "Wajib diisi." di bawah "Status SNBP"; "Kampus" dan "Bukti" baru tampil setelah memilih Ya; berkas `.txt` tidak bisa dipilih atau ditolak dengan pesan jenis berkas; foto lebih dari 2 MB diterima karena diperkecil dulu; kiriman berhasil dan popup formulir tidak muncul lagi.
- Langkah 6: peserta kelas B, tentor, dan akun bukan anggota tidak melihat formulir itu di `/kabar`, di hitungan lonceng, maupun sebagai popup. Lonceng menghitung kabar baru dan kembali nol setelah `/kabar` dibuka.
- Langkah 7: tombol hapus pertanyaan lama mati, **Hapus** kabar mati, dan pertanyaan baru tidak bisa wajib. Hasil memuat jawaban peserta kelas A, berkas PDF terbuka, CSV berisi satu baris per jawaban dan satu baris per peserta yang belum mengisi beserta nomor WhatsApp-nya, dan daftar **Belum mengisi** memuat peserta kelas A lain.
- Langkah 8: jawaban lama terisi, berkas lama tetap tersimpan, dan hasil admin menampilkan kampus baru.
- Langkah 9: formulir hilang dari `/kabar` anggota tetapi jawaban tetap ada di hasil admin. Kabar umum tampil untuk semua akun berprofil, termasuk yang bukan anggota program.
- Langkah 10: popup "Libur akhir pekan" muncul sekali lagi dengan isi yang baru, walau peserta itu sudah pernah menekan **Mengerti**, dan lonceng menghitungnya lagi.

Centang:

- [ ] Popup info sekali sampai **Mengerti**, tersimpan lintas perangkat
- [ ] **Nanti** menunda selama sesi; popup tidak muncul di tryout
- [ ] Wajib, pertanyaan bersyarat, dan penolakan berkas benar
- [ ] Sasaran peran dan kelas benar di lonceng dan popup
- [ ] Kunci perubahan formulir yang sudah dijawab
- [ ] Hasil, berkas, dan CSV benar
- [ ] Ubah jawaban mempertahankan berkas lama
- [ ] Tarik dan kabar umum
- [ ] Kabar yang diterbitkan lagi sampai ke yang sudah membacanya

### S15. Sertifikat dan verifikasi QR tanpa login

Jalankan sesudah S6 (ada peserta yang hadir) dan sebelum S12. Siapkan satu ponsel yang belum login ke portal, dan satu PDF contoh di Google Drive yang bisa dibuka siapa saja yang memiliki link. Cara pakainya ada di [panduan admin bagian 21](panduan-admin-bimbel.md#21-sertifikat).

Langkah:

1. Admin membuat formulir kabar survei untuk peserta dengan **Wajib diisi sebelum sertifikat dibuka**, lalu menerbitkannya.
2. Admin membuka langkah **Sertifikat**, mengisi **Templat nomor** `{n}/UJI/2026`, menekan **Simpan**, mengisi **Minimal hadir** 1, menekan **Periksa nomor**, mengubah satu baris lewat **Ubah baris**, lalu menekan **Siapkan**.
3. Admin menekan **Unduh CSV** dan **Unduh QR (ZIP)**, lalu menekan **Tempel tautan** dan menempel nomor peserta pertama dengan tautan PDF contoh.
4. Peserta pertama membuka menu akun **Sertifikat saya** sebelum **Sertifikat bisa dibuka** dinyalakan.
5. Admin menyalakan **Sertifikat bisa dibuka** dan menekan **Simpan**. Peserta pertama menekan **Isi survei dulu**, mengirim survei, lalu menekan **Buka sertifikat**.
6. Di ponsel yang belum login, pindai salah satu gambar QR dari berkas ZIP dengan kamera.
7. Di ponsel itu, buka `/v`, ketik kode sertifikat dengan huruf kecil dan spasi, lalu tekan **Periksa**. Ulangi dengan kode yang diubah satu hurufnya.
8. Admin mencari peserta kedua di tab **Daftar**, menekan **Cabut** pada sertifikatnya dengan alasan, lalu memindai QR peserta kedua lagi. Sesudah itu admin membuka tab **Siapkan**.
9. Admin menekan **Tambah sertifikat tambahan**, mengisi nama pemateri contoh, memilih **Pemateri**, menekan **Simpan** tanpa mencentang persetujuan, lalu mencentang **Orang ini setuju namanya tampil di halaman verifikasi** dan menekan **Simpan dan tambah lagi**. Di dialog berikutnya, admin mengisi nama MC contoh, menekan **Sambungkan ke akun**, memilih akun uji yang tidak terdaftar di program, mencentang persetujuan, lalu menekan **Simpan**.
10. Admin menempel tautan PDF contoh untuk nomor MC lewat **Tempel tautan**. Akun uji itu membuka **Sertifikat saya**, lalu menekan **Buka sertifikat**.
11. Di ponsel yang belum login, buka `/v/<kode>` sertifikat pemateri. Admin lalu menekan **Hapus** pada sertifikat pemateri, dan halaman yang sama dimuat ulang.

Hasil yang diharapkan:

- Langkah 2: nomor mulai 001/UJI/2026 dan tidak ada nomor ganda. Peserta yang hadir kurang dari satu kali tidak tercentang.
- Langkah 3: CSV berpemisah koma dan terbuka rapi di Google Sheets. ZIP berisi satu PNG per sertifikat yang terbaca kamera ponsel. Pratinjau tempel menyebut satu baris cocok.
- Langkah 4: kartu sertifikat tampil, tetapi menjelaskan bahwa sertifikat belum bisa dibuka.
- Langkah 5: formulir survei terbuka dari tombol itu. Setelah terkirim, PDF terbuka di tab baru (atau lewat **Buka lagi** bila tab baru ditahan). Di tab **Daftar**, sertifikatnya lalu berlabel **Sudah dibuka**.
- Langkah 6: halaman verifikasi terbuka tanpa diminta login, menampilkan **Sertifikat sah** dengan nomor, nama, peran, program, dan tanggal terbit, tanpa menu akun dan tanpa popup kabar.
- Langkah 7: kode yang benar membuka hasil yang sama. Kode yang diubah menampilkan **Dokumen tidak ditemukan**.
- Langkah 8: halaman menampilkan **Sertifikat dicabut** dengan tanggal, tanpa alasan. Peserta kedua tidak bisa membuka berkasnya. Di tab **Siapkan** barisnya menulis bahwa sertifikatnya pernah dicabut, dan ia tidak tercentang sendiri.
- Langkah 9: **Simpan** tanpa centang ditolak dengan pesan persetujuan. Nomor terisi otomatis melanjutkan nomor peserta. Kedua sertifikat tampil berlabel **Tambahan**; yang kedua menyebut akun tersambung.
- Langkah 10: kartu sertifikat MC tampil di akun uji tanpa survei, dan PDF terbuka. Akun uji tidak muncul di daftar pendaftar program.
- Langkah 11: sebelum dihapus, halaman menampilkan **Sertifikat sah** dengan peran **Pemateri**. Setelah dihapus, halaman menampilkan **Dokumen tidak ditemukan**.

Centang:

- [ ] Nomor dari templat, **Minimal hadir**, dan ubah baris benar
- [ ] CSV dan QR (ZIP) siap dipakai di Canva
- [ ] Tempel tautan mencocokkan nomor
- [ ] Survei wajib sebelum **Buka sertifikat**
- [ ] QR terbuka tanpa login di ponsel lain
- [ ] Kode salah dan sertifikat dicabut tampil benar
- [ ] Sertifikat tambahan: persetujuan wajib, sambung ke akun tanpa mendaftar, dan **Hapus** berjalan

## 3. Daftar periksa ponsel

Lakukan di perangkat sungguhan dengan akun peserta dan fasilitator:

- [ ] Chrome Android: masuk dengan Google, memindai QR dengan kamera dan Google Lens, memilih foto dari galeri dan kamera, mengunduh materi
- [ ] Safari iOS: masuk dengan Google, memindai QR dari aplikasi Kamera, memilih foto dari pustaka foto (termasuk foto HEIC), absen
- [ ] Layar kecil (sekitar 360 x 640): semua tombol terjangkau, tidak ada teks terpotong, QR tetap terpindai
- [ ] Teks sistem diperbesar (200 persen): formulir pendaftaran dan layar absen tetap bisa dipakai, label menu bawah satu baris, dan nama program di bilah atas terbaca sampai tahunnya
- [ ] Ponsel besar yang diputar mendatar: menu di sisi kiri bisa digulir sampai butir terakhir
- [ ] Mode hemat data (Data Saver di Chrome atau Low Data Mode di iOS): halaman dan foto tetap termuat
- [ ] Peramban dalam aplikasi (Instagram, TikTok, WhatsApp): peringatan tampil dan jalan keluarnya jelas
- [ ] Jaringan putus saat absen: layar mencoba kirim ulang sampai 3 kali dengan pesan "Koneksi terganggu. Mencoba lagi (1 dari 3)."
- [ ] Masuk dengan email di Chrome Android dan Safari iOS: browser menawarkan menyimpan kata sandi, lalu mengisi email dan kata sandinya sekaligus pada masuk berikutnya
- [ ] Daftar akun baru dengan email, buka tautan verifikasinya, lalu kembali ke tab portal: halamannya lanjut sendiri
- [ ] Buka portal pertama kali di jaringan lambat, lalu putuskan jaringan saat "Mengunduh portal": dalam beberapa menit tampil tombol **Muat ulang**, dan menekannya sesudah tersambung membuka portal
- [ ] Mode pesawat, lalu buka halaman yang belum pernah dibuka: sesudah 10 detik tampil "Belum tersambung ke server."; sesudah mode pesawat dimatikan, halaman lanjut sendiri
- [ ] Buka tautan program dari WhatsApp, lalu tekan Kembali sekali: portal tertutup, tidak singgah di halaman memuat atau halaman masuk
- [ ] Buka dua atau tiga menu, tekan **Keluar**, lalu tekan Kembali berulang kali: halaman masuk tetap tampil, dan akhirnya portal tertutup
- [ ] Chrome Android: dari Beranda buka layar QR, buka **Mode layar bersama**, lalu tekan Kembali dua kali tanpa menyentuh layar di antaranya. Kembali kedua seharusnya membuka Beranda. Bila tabnya tertutup, catat: Chrome melompati halaman portal
- [ ] Laptop: ubah satu isian di editor program tanpa menyimpan, lalu muat ulang tab: browser bertanya dulu. Sesudah **Simpan**, muat ulang tidak bertanya
- [ ] Laptop, akun admin: di langkah **Poin** tekan **Simpan** dua kali berturut-turut dengan angka yang berbeda: keduanya tersimpan, tanpa pesan bahwa program diubah orang lain
- [ ] Ponsel, akun admin: buka satu program, lalu putar ponsel mendatar di langkah **Info** dan **Poin**. Isiannya terlihat, kolom yang diketik tidak tertutup keyboard, dan **Simpan** di kanan atas bisa ditekan. Menu bawah tidak tampil di dalam program dan muncul lagi di daftar program
- [ ] Ponsel, akun baru di Lengkapi profil: **Tanggal lahir** membuka papan ketik angka dengan kolom kosong, dan mengetik 15082008 menjadi 15/08/2008
- [ ] Ponsel: salin nomor dari kartu kontak WhatsApp, lalu tempel di **Nomor WhatsApp** pada Profil: diterima
- [ ] Ponsel, akun admin: salin nomor seorang peserta dari WhatsApp, lalu tempel di kolom cari menu **Pengguna**: akunnya tampil. Buka pendaftarannya, tutup detailnya, lalu tekan Kembali: kata carinya masih ada
- [ ] Ponsel: ubah alamat di Profil tanpa menyimpan, lalu muat ulang tabnya: alamat itu kembali dengan tulisan "Isianmu yang belum disimpan dipulihkan." Sesudah tabnya ditutup dan Profil dibuka di tab baru, yang tampil alamat yang tersimpan
- [ ] Ponsel: pilih foto baru di Profil, nyalakan mode pesawat, tekan **Simpan perubahan**, dan tunggu sampai muncul "Koneksi lambat atau terputus." Matikan mode pesawat: data dan fotonya tersimpan sendiri tanpa menekan tombol lagi
- [ ] Ponsel: isi sebagian formulir pendaftaran termasuk satu berkas, lalu muat ulang tabnya: jawaban teks dan pilihannya kembali, dan keterangan di atas formulir menyebut berkas dan centang persetujuan yang perlu diisi lagi
- [ ] Ubah pendaftaran di laptop dan simpan, lalu buka **Ubah data** di ponsel yang masih menyimpan draf yang lebih lama: yang tampil isian dari laptop
- [ ] Ponsel, seminar uji dengan absen dibuka dan pendaftaran sudah ditutup: tekan **Daftar seminar** lalu segera nyalakan mode pesawat. Sesudah tersambung lagi, layarnya menawarkan **Absen sekarang** bila pendaftarannya tersimpan, atau formulirnya masih terisi dan bisa dikirim lagi
- [ ] Buka Profil di dua perangkat dengan akun yang sama. Ganti nomor WhatsApp di perangkat pertama dan simpan, lalu ganti alamat di perangkat kedua dan simpan: nomor yang baru tetap tersimpan
- [ ] TalkBack atau VoiceOver menyala: nama dan isi dialog terbaca, dan satu ketukan pada nomor di halaman pembahasan menggulir ke soalnya
- [ ] Ponsel, tryout uji: buat soal dengan pecahan yang panjang, tabel berisi kalimat, dan pilihan `- 5`, `> 5`, serta `$\frac{1}{4}$`. Rumusnya terlipat atau mengecil di dalam layar, semua kolom tabel terlihat, tanda pada pilihan tampil apa adanya, dan pembaca layar membaca pecahannya "1 per 4"
- [ ] Laptop, tryout uji sedang dikerjakan: matikan jaringan, pilih satu jawaban, lalu muat ulang tabnya: browser bertanya dulu. Sesudah tersambung lagi dan jawabannya tersimpan, muat ulang tidak bertanya
- [ ] Ponsel, tryout uji dengan pengawasan: buka satu soal dan biarkan 2 menit tanpa menyentuh layar. Layarnya tetap menyala, dan tidak ada catatan baru di tab Hasil. Ulangi dengan mode hemat baterai, lalu catat bila layarnya mati
- [ ] Laptop, akun admin: di editor soal tryout matikan jaringan, tekan **Simpan**, dan tunggu sampai formulirnya terkunci dengan tulisan "Koneksi terputus. Soal ini terkirim sendiri begitu tersambung lagi." Sesudah tersambung, soalnya tersimpan satu kali dan jumlah soal subtesnya benar
- [ ] TalkBack atau VoiceOver menyala, di **Soal baru**: isi pilihan A, gulir sampai pratinjau, lalu kembali. Isinya masih ada
- [ ] Biarkan tab portal terbuka saat rilis berikutnya dipasang, lalu buka lagi tabnya: tampil "Versi baru portal tersedia." Tekan **Nanti**, lalu di tab lain tekan **Muat ulang**: versinya di Profil berganti
- [ ] Biarkan satu tab yang dibuka di `/absen` terbuka saat rilis berikutnya dipasang, lalu dari sana buka halaman program tanpa memuat ulang: deskripsinya tetap tampil
- [ ] Di jaringan lambat, buka tryout uji langsung dari tautannya dan tekan **Mulai**: selama "Menyiapkan soal..." waktunya belum berjalan, dan rumusnya tampil lengkap begitu soalnya terbuka
- [ ] Ponsel yang pernah membuka portal lama: setelah rilis, buka portal dan periksa **Versi portal** di Profil sudah versi baru (muat ulang paksa bila masih lama)

## 4. Uji beban

Kriteria lulus:

- Absen QR (kontrak bagian 8.0): 150 peserta memindai dalam 60 detik, p95 waktu respons absen di bawah 5 detik, dan tanpa respons 429.
- Tryout (ditetapkan Desember 2026): 150 siswa menekan Mulai dalam 5 detik dan dikumpulkan serentak saat waktu habis. p95 `mulaiSubtes` dan `kumpulkanSubtes` di bawah 5 detik, tanpa 429 dan tanpa galat server (5xx), semua subtes terkumpul dalam 30 detik sesudah batas, dan tidak ada jawaban yang hilang.

Prasyarat:

1. Pilih waktu di luar jam pakai peserta, dan beri tahu pengurus.
2. `MIN_ABSEN`: dengan nilai 0, lonjakan pertama menanggung cold start (kasus terburuk). Untuk mengukur kondisi saat program berjalan, atur `MIN_ABSEN=1` lebih dulu. Caranya ada di [rilis-bimbel.md](rilis-bimbel.md): tulis di `functions/.env.<project>` lalu `firebase deploy --only functions:absen`. Kembalikan ke 0 sesudah uji.
3. Untuk produksi: kredensial `secrets/firebase-adminsdk.json` dan konfigurasi klien `apps/portal/env/produksi.json`, keduanya untuk proyek yang sama.

### Alat uji beban

`functions/scripts/uji-beban.mjs` mensimulasikan 150 ponsel peserta dari satu komputer. Alat ini:

- membuat 150 akun Auth `beban-<runId>-NNN@example.com` dengan email terverifikasi; sandinya acak dan hanya ada di memori;
- membuat satu program uji (`uji: true`, berstatus draf, pendaftaran sudah tutup), menerima semua akun sebagai peserta kelas A dan B, dan membuka absen di pertemuan `A_pu_1`, `B_pu_1`, `A_pk_1`, dan `B_pk_1`;
- membuat tryout khusus program itu dengan dua subtes, sehingga tryout tidak tampil di akun lain;
- menjalankan skenario, memeriksa keadaan akhir Firestore, lalu menghapus semua yang dibuatnya. Pembersihan juga berjalan saat Ctrl-C.

Semua yang dibuat dicatat lebih dulu di manifest `functions/.uji-beban/<runId>.json`. Laporan lengkapnya ada di `functions/.uji-beban/<runId>-hasil.json`. Folder ini tidak masuk git.

Skenario:

- **absen**: 150 akun memindai QR dalam rentang 10 detik. Sekitar 3% memakai kode 6 digit dan 10% memindai dua kali bersamaan. Klien mengulang seperti portal: 3 kali dengan jeda 1, 2, dan 3 detik untuk `aborted`, `unavailable`, dan `deadline-exceeded`.
- **tryout**: 150 akun menekan Mulai subtes 1 dalam 5 detik. Tiap akun menjawab 20 soal dengan jeda acak; sebagian mengganti, menghapus, atau menandai ragu jawabannya. Semua mengumpulkan tepat saat batas, dan klien mengulang tiap 3 detik seperti portal. Lalu subtes 2 dimulai. Batasnya terpotong `tutup`, jadi semua dikumpulkan pada detik yang sama. Sekitar 3% akun tidak mengumpulkan subtes 1. Akun ini mencoba menyimpan jawaban 8 detik sesudah batas (rules harus menolak), lalu memulai subtes 2, yang menutup subtes 1 otomatis.
- **gabungan**: skenario tryout dengan lonjakan absen di pertemuan lain pada detik yang sama dengan lonjakan Mulai. Skenario ini memperlihatkan perebutan kuota CPU Cloud Run (20 vCPU).

Pemeriksaan kebenaran sesudah tiap skenario:

- absen: tepat satu dokumen absen per akun, tiap akun tepat satu "berhasil" (pindai ganda menjadi "sudahAbsen"), skor sama dengan jumlah absen, dan tanpa dokumen tebakan salah;
- tryout: satu sesi per akun, semua sesi selesai, jawaban tersimpan sama dengan jawaban terakhir yang ditulis, tanda ragu tersimpan, nilai benar sesuai kunci, batas subtes 2 sama dengan `tutup`, dan jawaban sesudah batas ditolak.

Cara menjalankan, dari folder `functions`:

```
npm run uji:beban:emulator -- --akun=150                       # kebenaran data di emulator (butuh JDK 21)
npm run uji:beban -- --proyek=kertas-kosong --saya-paham       # produksi, sekitar 15 menit
node scripts/uji-beban.mjs --target=produksi --proyek=kertas-kosong --saya-paham --bersihkan=<runId>
```

Perintah ketiga hanya untuk menghapus sisa bila proses terputus sebelum pembersihan. Opsi lain: `--skenario=absen,tryout,gabungan`, `--sebaran=10` (detik), `--durasi-subtes=180` (detik), `--soal=20`, dan `--simpan` (jangan hapus data, untuk diperiksa). Target produksi menolak berjalan tanpa `--proyek` dan `--saya-paham`, saat variabel emulator aktif, dan bila kredensial atau konfigurasi klien untuk proyek lain. `functions/test/alur-uji-beban.test.mjs` menjalankan alat ini dengan 20 akun di `npm run test:emulator`.

Yang perlu dibaca dari hasil:

- Ringkasan di terminal: latensi p50, p95, p99, dan maksimum per panggilan, kode galat, pemeriksaan kebenaran, dan kriteria. Latensi diukur dari komputer penguji, jadi termasuk jaringan ke asia-southeast2.
- Jeda event loop generator. Bila p99 di atas 200 ms, komputer penguji sendiri yang lambat dan angka latensi tidak bisa dipercaya.
- Konsol Google Cloud, Cloud Run, layanan `absen`, `mulaisubtes`, dan `kumpulkansubtes` (wilayah asia-southeast2), tab Metrics: jumlah instans, Request count menurut kelas kode respons, dan Request latencies.
- Di emulator, angka latensi hanya informasi. Emulator Firestore mengunci transaksi secara pesimistis, jadi 150 `kumpulkanSubtes` serentak bisa mendapat `internal` ("Transaction lock timeout" di `firestore-debug.log`). Klien mengulang dan datanya tetap benar.

### Hasil 3 Desember 2026

Jalan `beban-20261203-135649` di produksi: 150 akun, ketiga skenario, sebaran 10 detik, subtes 180 detik dengan 20 soal, `MIN_ABSEN=1`, dari satu Mac di Indonesia. Semua pemeriksaan kebenaran dan semua kriteria lulus, dan pembersihan tidak meninggalkan sisa.

| Panggilan | p50 | p95 | Galat |
|---|---|---|---|
| `absen` (skenario absen) | 170 ms | 1,2 dtk | 0 |
| `absen` (bersamaan dengan Mulai tryout) | 160 ms | 0,3 dtk | 0 |
| `mulaiSubtes` (tryout, instans dingin) | 2,9 dtk | 4,2 dtk | 0 |
| `kumpulkanSubtes` saat batas (tryout, instans dingin) | 4,0 dtk | 4,7 dtk | 0 |
| `mulaiSubtes` (gabungan, instans hangat) | 1,9 dtk | 3,0 dtk | 0 |
| `kumpulkanSubtes` saat batas (gabungan, instans hangat) | 0,5 sampai 1,8 dtk | 0,7 sampai 2,6 dtk | 0 |
| Simpan jawaban (sekitar 3.700 per subtes) | 46 ms | 136 ms | 0 |

- Semua 150 absen tercatat dalam 10 detik, sama dengan rentang pindai. Semua subtes terkumpul paling lama 5 detik sesudah batas.
- Puncak instans Cloud Run: 8 (`absen` 1, `mulaiSubtes` 2, `kumpulkanSubtes` 4, `waktuServer` 1), jadi 8 dari kuota 20 vCPU.
- Batas paling tipis ada di tryout saat instans masih dingin: p95 `kumpulkanSubtes` 4,7 detik, dekat batas 5 detik. Untuk tryout yang jauh lebih besar dari 150 peserta, panaskan fungsi tryout lebih dulu atau beri instans minimum pada hari tryout.
- Dua masalah produksi ditemukan dan diperbaiki hari itu juga. Pertama, layanan `absen` dan `waktuServer` tidak mengizinkan panggilan publik, jadi semua pindai QR ditolak sebelum sampai ke kode (lihat [rilis-bimbel.md](rilis-bimbel.md) bagian 4). Kedua, memanggil 21 callable dalam satu menit menghabiskan kuota 20 vCPU sekitar 15 menit, dan `pembahasan` gagal dengan 503 "Rate exceeded" (lihat [rilis-bimbel.md](rilis-bimbel.md) bagian 7).

### Gladi resik dengan orang sungguhan

Alat di atas tidak mewakili ponsel dan jaringan peserta yang beragam. Untuk itu kumpulkan sebanyak mungkin relawan (paling sedikit 30), minta masuk lebih dulu, dan terima mereka sebagai peserta uji berkelas di program "[UJI]". Fasilitator membuka absen dan membagikan QR lewat **Mode layar bersama**; semua memindai bersamaan setelah hitungan mundur. Dari layar peserta, catat berapa yang melihat "Server sedang sibuk. Coba lagi." atau percobaan ulang. Dari berkas **Unduh CSV kehadiran**, catat selisih waktu hadir pertama dan terakhir dan jumlah yang tercatat.

Catat hasil dan kondisinya (jumlah perangkat atau akun, jaringan, nilai `MIN_ABSEN`) di lembar hasil.

## 5. Format laporan bug

Salin templat ini ke pesan atau isu:

```
Judul: ringkas, memuat layar dan gejalanya
Skenario: S6 (atau "di luar skenario")
Langkah:
  1. ...
  2. ...
Harapan: ...
Kenyataan: ... (salin pesan galat persis)
Perangkat: model, sistem operasi, peramban dan versinya, ukuran layar
Jam kejadian: tanggal dan jam (WIB), sampai detik bila bisa
Versi portal: dari Profil, bagian "Versi portal"
Akun: peran uji (admin, peserta, tentor, atau fasilitator), bukan alamat email
Program dan pertemuan: judul program uji dan id pertemuan (mis. A_pu_1)
Tangkapan layar: terlampir, tanpa data pribadi
Tingkat: menghalangi rilis / mengganggu / kosmetik
```

Aturan tangkapan layar: tutup nama, email, nomor telepon, dan wajah. Jangan menempel isi berkas konfigurasi atau kredensial.

## 6. Lembar hasil

| Skenario | Penguji | Tanggal | Lulus | Catatan atau nomor laporan |
|---|---|---|---|---|
| S1 Membuat program | | | | |
| S2 Mendaftar tiga peran dengan foto | | | | |
| S3 Seleksi dan penempatan | | | | |
| S4 Jadwal dan peringatan bentrok | | | | |
| S5 Meet dan rekaman | | | | |
| S6 Absen QR | | | | |
| S7 Bonus, peringkat, klasemen, lencana | | | | |
| S8 Materi tentor | | | | |
| S9 Bank soal | | | | |
| S10 Abstrak | | | | |
| S11 Hapus data dan akun | | | | |
| S12 Salin dan hapus program uji | | | | |
| S13 Geser jadwal dengan alasan | | | | |
| S14 Kabar, lonceng, dan popup formulir | | | | |
| S15 Sertifikat dan verifikasi QR tanpa login | | | | |
| Daftar periksa ponsel | | | | |
| Uji beban | Alat uji beban | 3 Des 2026 | Ya | 150 akun, `MIN_ABSEN=1`, jalan `beban-20261203-135649`; rincian di bagian 4 |
