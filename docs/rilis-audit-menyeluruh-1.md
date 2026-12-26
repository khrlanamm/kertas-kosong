# Rilis: perbaikan audit menyeluruh portal, tahap 2 (26 Desember 2026)

- Isi: amandemen A-190 sampai A-198, A-206 sampai A-215, dan A-219 sampai A-225 di [program-bimbel.md](program-bimbel.md). Tahap pertama audit ini adalah [perbaikan absen seminar lewat QR](rilis-absen-qr-seminar.md), yang tayang 25 Desember 2026.
- Status: **tayang sejak 26 Desember 2026 pukul 18.20 WIB** dengan izin pemilik, dari commit `50bbbe2c`, tag `rilis-audit-menyeluruh-1-2026-12-26`.
- Deploy: 23 fungsi satu per satu pukul 17.49 sampai 18.16 tanpa kuota yang tertolak, lalu rules Firestore, rules Storage, dan portal dalam satu perintah pukul 18.20 (`VERSI_PORTAL=2026-12-26-1819-50bbbe2c`), lalu website pukul 18.24.
- Yang ikut naik: semua fungsi, `firestore.rules`, `storage.rules`, portal, dan beberapa kalimat di halaman `/privasi` website. Tidak ada fungsi baru, indeks baru, atau migrasi data.
- Urutan yang harus dijaga: fungsi lebih dulu, satu per satu karena kuota CPU. Sesudah itu rules Firestore, rules Storage, dan portal dalam satu perintah. Website paling akhir. Perintahnya ada di [rilis-bimbel.md](rilis-bimbel.md) bagian 4. Kerjakan saat tidak ada tryout yang sedang berlangsung.
- Tenggat: rilis dan pemeriksaannya selesai sebelum pendaftaran peserta dibuka, 31 Desember 2026 pukul 00.00 WIB.
- Hasil tes (commit `d60de9a`, 26 Desember 2026): unit functions 3.158 lulus, kontrak Dart sama, `flutter analyze` bersih, tes portal 5.893 lulus, tes rules 4.544 lulus, dan semua tes alur emulator lulus. Uji mutasi rules lulus seluruhnya. Hasil build lolos pemindai kompilasi. Tujuh penguji memainkan pendaftaran, akun, hari kelas, hari seminar, editor program, Pendaftar, Pengguna, kabar, sertifikat, hadiah poin, dan tryout di Chrome tanpa layar terhadap emulator, tanpa masalah yang menahan rilis.
- Panduan: [panduan admin](panduan-admin-bimbel.md), [portal.md](portal.md), dan [rencana uji Desember](uji-coba-desember.md) sudah mengikuti rilis ini.

## Yang berubah

Bagian ini hanya memuat perubahan yang paling terasa. Rincian dan alasannya ada di amandemen yang disebut di tiap butir.

### Calon peserta dan peserta

- Masuk dan daftar akun: pesan galat sesuai dengan langkah yang sedang dikerjakan, dan tanda salah di kolom hilang begitu isinya dibetulkan. Halaman verifikasi memberi tahu bila emailnya belum terkirim. Browser bisa menyimpan email dan kata sandi (A-195).
- Memuat portal: layar muat menampilkan **Muat ulang** bila unduhannya gagal atau terlalu lama. Mulai versi ini, tab yang masih terbuka saat portal diperbarui menampilkan "Versi baru portal tersedia." dan tidak pernah memuat ulang sendiri (A-195).
- Profil: tanggal lahir bisa diketik angkanya saja, dan pemilih tanggalnya kosong sampai diisi. Nomor WhatsApp yang disalin dari kontak diterima. Teks yang terlalu panjang ditolak dengan pesan, bukan dipotong (A-196).
- Profil saat koneksi lambat: simpanan beserta fotonya selesai sendiri begitu tersambung, selama tabnya tidak ditutup. Isian yang belum disimpan kembali sesudah tab dimuat ulang, kecuali foto dan centang persetujuan (A-196).
- Dialog Potong foto: **Batal** dan **Pakai foto** tetap terlihat di ponsel kecil. Foto bisa diatur dengan **Perkecil**, **Perbesar**, dan tombol panah di papan ketik (A-197).
- Formulir pendaftaran: isian yang belum lengkap baru ditandai sesudah kiriman pertama ditolak, lalu halaman menggulir ke isian pertama yang salah. Popup kabar tidak lagi muncul di atasnya. Yang langsung diterima melihat tombol **Tanggapi pesan penerimaan** bila programnya punya pesan penerimaan (A-194, A-198). Halaman formulir yang dibuka sebelum pendaftaran mulai akan terbuka sendiri begitu jamnya tiba.
- Kuota penuh hanya menutup pendaftar baru. Yang sudah terdaftar tidak lagi terhalang kuota saat memakai **Ubah data** atau **Batalkan pendaftaran** (A-198).
- **Daftar di tempat**: formulirnya tetap tampil selama dikirim. Bila pendaftaran sudah tersimpan tetapi jawaban server hilang, layar memberi tahu, lalu menampilkan **Absen sekarang** bagi yang sudah diterima, atau petunjuk ke panitia bagi yang masih menunggu (A-198).
- Membatalkan dan berganti peran: pendaftar seminar yang masih menunggu bisa membatalkan selama programnya terbit, juga sesudah pendaftaran ditutup. Halaman Data saya punya **Hapus pendaftaran ini** untuk seminar dengan status apa pun (A-219). Formulir peran lain menjelaskan cara berganti peran (A-190).
- Tulisan yang belum disimpan: halaman dan dialog dengan isian panjang bertanya dulu saat tombol Kembali ditekan, saat pindah menu, saat **Keluar**, dan saat tab ditutup. Formulir pendaftaran tidak bertanya, karena isiannya disimpan sebagai draf di browser. Pertanyaan "Tinggalkan pengerjaan?" tidak lagi muncul sendiri di tengah tryout (A-193, A-194).
- Waktu tryout: waktu subtes hanya mulai lewat tombol **Mulai** dan mengikuti jam server. Sebelum itu peserta membaca aturan pengawasan dan waktu yang benar-benar didapat. Subtes yang sedang dikerjakan tidak terpotong bila waktu tutup dimajukan (A-220, A-223, A-224).
- Koneksi putus saat tryout: layar menyebut jumlah jawaban yang belum terkirim. Gambar yang gagal dimuat dicoba lagi sendiri dan punya **Coba lagi**. Subtes yang dilanjutkan terbuka di soal sesudah jawaban terakhir (A-223).
- Jawaban isian angka: tulisan seperti "1.250", "3 1/2", dan tanda minus dari ponsel dikenali. Artinya tampil di bawah kolom, dan konfirmasi **Kumpulkan** menyebut nomor yang isiannya tidak terbaca (A-221).
- Daftar dan hasil tryout: tryout yang sedang dibuka ada di atas. Subtes yang terlewat berlabel "Tidak dikerjakan" dan dihitung 200. Skor memakai koma desimal, tanpa titik ribuan (A-224).
- Pesan dan akses: pesan galat tampil lebih lama dan bisa ditutup. Layar menyebut apa yang sedang dimuat dan memberi tahu bila server belum menjawab. Pembaca layar, papan ketik, dan teks besar lebih didukung. Istilah yang dulu berbeda antar layar disamakan (A-190, A-191, A-192).

### Tentor

- **Kelola materi** punya alamat sendiri, bisa dimuat ulang, dan bertanya sebelum tulisan dibuang (A-194).
- Tautan rapat Google Meet dan Zoom tidak diterima sebagai materi. Pesannya menjelaskan bahwa tautan rapat dibagikan fasilitator (A-222).
- Pemeriksaan soal menyebut pilihan atau pernyataan yang kosong atau kembar, dan pernyataan yang belum berkunci. Kunci angka harus punya satu arti, dan editor menulis bagaimana kunci itu terbaca (A-221).
- Izin tampil nama di tim pengajar berlaku begitu pendaftaran dikirim ulang, tanpa menunggu admin (A-219).
- Dialog **Keluar dari program** dan **Hapus akun saya** menyebut apa yang ikut terhapus, termasuk draf soal bank dan jawaban formulir, dan apa yang tetap ada (A-197).

### Fasilitator

- **Buka absen**, **Tambah hadir manual**, dan **Hapus hadir** menyala dan mati sendiri mengikuti jam server. Layar menyebut mulai kapan atau sampai kapan tombolnya bisa dipakai (A-214).
- Sambungan putus: layar QR menyebut sampai pukul berapa kodenya berlaku dan menampilkan **Coba lagi**. QR kembali sendiri sesudah tersambung (A-214).
- **Mode layar bersama**: di laptop, QR-nya sekitar dua kali lebih besar dan kodenya ada di samping. Tombol Kembali hanya menutup mode ini, bukan layar QR (A-194, A-214).
- **Tambah hadir manual** juga menerima nama lengkap. Peserta sekelas yang nama singkatnya sama tampil dengan beberapa huruf tambahan dari nama berikutnya, disetujui pemilik pada 26 Desember 2026 (A-214, A-215).
- **Simpan bonus** menggulir ke angka yang salah dan menyebut nama pesertanya. Orang yang pendaftarannya tidak lagi diterima bertanda "Bukan peserta lagi" dan tidak menahan bonus orang lain (A-214, A-215).
- **Geser jadwal** menyebut jadwal yang bertabrakan sebelum disimpan, dan tombolnya menjadi **Tetap geser**. Kabar otomatisnya menyebut fase dan waktu baru (A-207).

### Admin

- Dua admin bekerja bersamaan: di **Jadwal**, **Penempatan**, dan catatan pendaftar, isian yang juga diubah orang lain diberi tanda. Admin memilih **Pakai yang terbaru** atau **Tetap pakai isianku**. Pengaturan tryout dan editor kampanye hanya mengirim yang diubah (A-207, A-208, A-212, A-220, A-225).
- Editor program: simpanan yang jawaban servernya hilang dikenali sendiri. Bila server tidak menjawab, **Program baru** dan **Salin** meminta admin memeriksa daftar program sebelum mengulang. Editor bisa dipakai di ponsel yang mendatar (A-211).
- **Struktur**: fase dihapus mulai dari yang terakhir. Kelas yang masih punya tentor atau fasilitator tidak bisa dihapus. Judul bawaan pertemuan mengikuti nama fase dan singkatan mapel yang diganti (A-206).
- **Jadwal**: pertemuan diberi tanda "Digeser", "Bentrok", atau "Di luar fase". Jadwal tidak bisa dikosongkan selama absennya terbuka (A-207).
- **Penempatan**: **Saran penempatan** mengisi sel kosong sebanyak mungkin, lalu mendahulukan Pilihan 1. Orang yang sudah ditempatkan bisa diberi tugas tambahan (A-208).
- **Kesiapan program** memeriksa ulang sendiri dan menyebut penghalang yang sama dengan **Terbitkan**. Bimbel yang terbit wajib berkuota untuk peserta, dan untuk tentor atau fasilitator yang tanggal buka dan tutupnya terisi (A-209).
- Menutup program: seminar yang sudah punya pendaftar tidak bisa kembali ke draf. Menandai seminar selesai ikut menutup absennya. Sesudah selesai, admin tetap bisa mengurus kabar, sertifikat, Konsultasi Jurusan, dan abstrak yang belum ditinjau (A-210).
- Menyalin dan arsip: dialog **Salin program** menyebut apa yang tidak ikut disalin. Program yang data pesertanya sudah dihapus menjadi arsip: tidak menerima pendaftar baru, dan pengaturannya tidak bisa diubah lagi selain sertifikat dan Konsultasi Jurusan (A-209, A-210).
- **Pendaftar**: daftarnya memuat sampai 3.000 pendaftar yang menunggu atau diterima, dan hitungannya sama di semua filter. Mengganti filter Status atau Kelas mengosongkan pilihan. Saat beberapa orang dipilih, dialog **Terima** dan **Tolak** menyebut berapa orang yang dilewati. Dialog **Tolak** juga menyebut nama yang sebelumnya sudah diterima, paling banyak lima. Nomor panjang di CSV utuh di Excel (A-212).
- **Pengguna**: pencarian mengenal Instagram, kampus, kota, dan nomor yang disalin dari WhatsApp. Filter Status pendidikan dan Jenis kelamin punya pilihan **Belum diisi**. **Ekspor** menawarkan **Data saja (Excel)** atau **Data dan foto (ZIP)**, dan tetap jadi bila ada foto yang gagal. Akun selain admin sekarang disebut Anggota (A-197, A-213).
- **Pemantauan**: yang sedang berlangsung ada di atas, dan filter **Belum lengkap** menampilkan yang masih kurang. **Buka layar QR** ada di setiap pertemuan yang sudah dijadwalkan (A-215). Absen seminar dan daftar sertifikat menyebut sekolah atau kampus, supaya orang bernama sama tidak tertukar (A-214).
- Pengaturan tryout: **Terbitkan** menolak durasi subtes di luar 1 sampai 240 menit, dan waktu tutup yang sudah lewat bila belum ada yang mengerjakan. **Hitung skor** menunggu semua pengerjaan berakhir. Menambah, memindah, atau mengubah durasi subtes tryout yang sedang berlangsung meminta konfirmasi (A-220, A-224).
- Tab **Hasil** tryout: nama, skor, dan **Bantu peserta** ada di depan. Bantuan melaporkan menit yang benar-benar diberikan. **Tarik skor** ada untuk kedua metode (A-220, A-224).
- Peringkat tryout dan **Hadiah**: peserta yang seri berbagi nomor (1, 2, 2, 4). Jumlah penerima dan poin kampanye berkurang saat penerimanya keluar. Ada tombol **Unduh daftar penerima** (A-225).

### Data dan privasi

- Tautan Meet hanya terbaca anggota selama program berjalan, dan dihapus otomatis pada pukul 03.00 WIB berikutnya sesudah program bimbel berakhir (A-219, A-222).
- Data pendaftar seminar dihapus otomatis 24 bulan sesudah pendaftaran atau absennya ditutup, mana yang lebih akhir. Nama di tim pengajar dihapus bersama data peserta bimbel (A-219). Foto profil dan data di profil tetap ada sampai akunnya dihapus.
- Akun yang dihapus juga keluar dari perangkat lain, dengan pesan "Akun ini sudah dihapus." Akun yang belum mengisi profil bisa menghapus akunnya lewat Data saya (A-193, A-219).
- Waktu persetujuan di profil dicatat dengan jam server dan tampil sebagai **Disetujui pada** di Data saya (A-196). Draf pendaftaran yang lebih tua dari 7 hari dibuang setiap kali portal dibuka (A-198). Versi persetujuan tetap `2026-12-08`, jadi tidak ada yang perlu menyetujui ulang.
- Hak admin memerlukan email yang sudah diverifikasi (A-222). Riwayat bantuan tryout menyimpan kode akun admin, bukan namanya (A-220). Log yang ditulis fungsi saat gagal memuat kode galat, bukan pesan mentahnya (A-219).

## Yang perlu dilakukan panitia

- Semua orang memuat ulang tab portal yang terbuka sejak sebelum rilis, satu kali. Tab itu belum mengenal pemberitahuan versi baru. Umumkan di grup panitia, tentor, dan fasilitator, juga untuk laptop yang menampilkan QR.
- Tentor tidak lagi menaruh tautan Meet atau Zoom di materi. Tautan kelas dipasang fasilitator lewat **Pasang Meet**, dan rekaman lewat **Pasang rekaman**. Tautan Google Drive, YouTube, dan rekaman Zoom, serta berkas, tetap diterima sebagai materi.
- Fasilitator memakai tombol **Buka absen** dan **Tutup absen**. Buku Panduan Relawan di website masih memakai nama lamanya dan perlu diperbarui.
- Fasilitator meninjau semua abstrak sebelum program berakhir. Sesudah itu hanya admin yang bisa meninjaunya, dari layar QR pertemuannya.
- Admin memeriksa langkah **Hadiah**. Bila kampanye yang sudah dibatalkan bertuliskan "Pembatalan belum selesai", buka kampanyenya dan tekan **Lanjutkan pembatalan** satu kali, walau daftar penerimanya kosong. Sebelum membatalkan kampanye, tekan **Unduh daftar penerima**, karena pembatalan menghapus daftarnya.
- Admin mengisi kuota tentor dan fasilitator di langkah **Pendaftaran** bila tanggal buka dan tutupnya terisi. Selama kuotanya kosong, pengaturan bimbel yang sudah terbit, misalnya di langkah **Info**, **Struktur**, atau **Poin**, tidak bisa disimpan.
- Admin memeriksa isi seminar sebelum menekan **Terbitkan**. Sesudah ada pendaftar, **Kembalikan ke draf** tidak bisa dipakai lagi.
- Untuk angkatan berikutnya pakai **Salin**, lalu isi lagi pesan penerimaan, kabar, dan templat nomor sertifikat.
- Calon admin memverifikasi emailnya lebih dulu. Satu-satunya admin tidak bisa mengubah dirinya menjadi Anggota, jadi angkat admin lain dulu.
- Penulis soal menulis kunci angka dengan satu arti, misalnya 1250 atau 1,25. Kunci "1.250" ditolak karena bisa dibaca dua cara. Tanda persen di dalam rumus ditulis `\%`. Tanpa garis miring itu, tulisan sesudahnya di rumus yang sama tidak tampil; perbaikannya belum ada di rilis ini.
- Menutup tryout lebih awal tidak menghentikan subtes yang sedang dikerjakan. Tunggu semuanya selesai sebelum **Hitung skor** dan **Rilis pembahasan**.
- Bila satu ponsel atau laptop dipakai bergantian, tekan **Keluar**, lalu muat ulang halaman sebelum orang berikutnya masuk.

## Batas yang diketahui

- Rilis ini belum memuat semua butir audit.
- Tab portal lama tetap bisa dipakai sampai dimuat ulang. Uji silang 25 Desember 2026 menjalankan portal lama di atas fungsi dan rules baru untuk semua peran, dan tidak menemukan data yang hilang atau layar yang macet. Uji itu berjalan di emulator, sebelum beberapa perbaikan terakhir. Masuk dengan Google, Safari di iPhone, data lama dari produksi, dan keadaan di tengah deploy tidak ikut diuji. Perbedaan kecil di tab lama:
  - Tautan Meet atau Zoom di materi hanya dijawab "Kamu tidak punya izin untuk melakukan ini." Isiannya tidak hilang.
  - Program yang sudah berakhir menulis "Tautan Meet belum bisa dimuat."
  - Subtes yang ditutup karena batas pelanggaran disebut habis waktunya.
  - Tulisan "Terbaca sebagai ..." di bawah jawaban angka bisa berbeda dari penilaian server.
  - Nama admin kosong di riwayat **Bantu peserta**, dan akun yang sudah dihapus hanya mendapat pesan umum saat menyimpan profil dari perangkat lain.
- Data dari sebelum rilis tidak dibetulkan otomatis:
  - Subtes yang sudah dimulai tetap dinilai dengan aturan isian lama, kecuali bila admin membukanya ulang. Skor tryout lama tidak berubah.
  - Soal bank yang sudah disetujui baru diperiksa dengan aturan baru saat disimpan ulang. Saat disalin ke tryout, soal yang kunci angkanya bisa dibaca dua cara dilewati, tetapi pilihan yang kembar tidak dikenali.
  - Judul pertemuan yang sudah berbeda dari nama fasenya perlu diubah admin di langkah **Jadwal**.
  - Izin tampil nama yang sudah dicabut baru berlaku sesudah pendaftarannya dikirim ulang, atau sesudah admin mengubah sel orang itu di langkah **Penempatan**.
  - **Disetujui pada** di bagian profil hanya tampil untuk persetujuan yang diberikan sesudah rilis ini.
- Layar ponsel yang mati sendiri selama tryout bisa ikut dicatat sebagai pindah tab. Karena itu, biarkan **Kumpulkan otomatis setelah** di pengaturan tryout pada **Hanya dicatat**, dan minta peserta mengatur layar ponselnya supaya tidak cepat mati.
- Bila koneksi putus lama tepat saat waktu subtes habis, jawaban subtes berikutnya bisa terlambat terkirim.
- Peserta yang keluar dari pengerjaan lewat **Tinggalkan** belum melihat jam berakhirnya di kartu subtes sampai halamannya dimuat ulang. **Lanjutkan**, jawaban, dan batas waktunya tetap benar.
- Anggota program yang sudah selesai masih membaca "Tunggu fasilitator membukanya" di halaman Absen.
- Bila jawaban server hilang saat menyimpan **Penempatan**, geser jadwal, atau koreksi poin, simpanannya mungkin sudah masuk. Muat ulang halaman dan periksa hasilnya sebelum mengulang. Lakukan hal yang sama bila editor program menulis "ternyata sudah tersimpan".
- Dua admin yang menyimpan catatan pendaftar pada detik yang sama masih bisa saling menimpa. Bila dua admin mengubah hadiah orang yang sama, yang berlaku simpanan terakhir.
- Menu **Pengguna** membaca pendaftaran satu kali saat dibuka. Buka menu lain lalu kembali supaya pendaftaran terbaru ikut tampil dan ikut diekspor.
- Bila jam laptop mundur selagi layar QR terbuka, misalnya karena disamakan otomatis, QR bisa berganti menjadi "Menyiapkan kode..." selama beberapa menit. Muat ulang halamannya.
- Bila kelas seorang peserta dikosongkan sesudah ia hadir, **Simpan bonus** yang memuat bonusnya gagal dengan "Peserta ini belum dibagi ke kelas." tanpa menyebut namanya. Minta admin mengisi kelasnya lagi.
- Kolom Cara hadir di CSV kehadiran kelas menulis "Kode" juga untuk yang memindai QR.
- Draf formulir pendaftaran terhapus saat **Keluar** ditekan, tanpa pertanyaan lebih dulu. Safari di iPhone tidak bertanya sebelum tab ditutup.
- Belum dicoba di ponsel dan proyektor sungguhan, mode layar penuh, dan pembaca layar.

## Pemeriksaan sesudah deploy

Selain butir yang bertanda selesai, daftar program, langkah **Info** editor bimbel, daftar tryout, bank soal (331 soal), daftar pengguna, dan Profil dibuka dengan akun admin di Chrome tanpa menyimpan apa pun. Log produksi tidak memuat galat sampai pukul 22.41 WIB. Butir yang butuh akun uji atau perangkat sungguhan belum dikerjakan.

Langsung sesudah deploy:

- [x] `node functions/scripts/periksa-fungsi-publik.mjs --proyek=kertas-kosong` menyatakan 22 callable publik.
- [x] `curl -s https://kertas-kosong-portal.web.app/versi.json` sama dengan baris "Portal produksi siap" di log deploy dan dengan versi portal di halaman Profil.
- [x] `main.dart.js` yang tayang diunduh dan lolos `node apps/portal/tool/periksa-kompilasi.mjs <berkas>`.
- [x] Halaman masuk terbuka tanpa galat di konsol browser.
- [ ] Akun uji baru bisa menyimpan profil dan foto. Data saya menampilkan **Disetujui pada**.
- [ ] Setiap program yang terbit dibuka di editor, dan satu langkahnya bisa disimpan. Langkah **Hadiah** tidak memuat "Pembatalan belum selesai".
- [ ] Di tryout uji, alamat pengerjaan subtes yang belum dimulai dibuka dengan akun uji. Yang tampil halaman tryoutnya, dan waktunya tidak berjalan.
- [ ] Satu soal bank dari tiap tipe bisa disimpan. Soal bank yang rumusnya memuat tanda persen dibuka di pratinjau, dan rumus yang terpotong ditulis ulang dengan `\%`.
- [ ] **Ekspor** di menu Pengguna dan CSV pendaftar terbuka utuh di Excel dan Google Sheets.
- [x] Halaman `/privasi` memuat kalimat baru tentang isian profil yang belum disimpan, pendaftaran seminar yang bisa dihapus sendiri, dan nama peserta sekelas yang tampil sama.
- [ ] Sesudah pukul 03.00 WIB, log `retensi` tanpa galat dan tidak ada data yang terhapus di luar jadwalnya.

Dengan perangkat sungguhan:

- [ ] Sebelum 31 Desember 2026, di Android dan iPhone: daftar akun, isi profil, potong foto, lalu kirim formulir pendaftaran di program uji.
- [ ] Sebelum seminar 16 Januari 2027: Wi-Fi laptop dimatikan 8 menit selama absen dibuka. Layar menyebut batas waktunya, dan QR kembali sendiri. **Mode layar bersama** di proyektor dengan layar penuh (F11) bisa dipindai dari kursi paling belakang.
- [ ] Sebelum Tryout 1, 20 atau 21 Februari 2027: kerjakan dua subtes, lalu tekan Kembali sampai daftar tryout. Di iPhone, gambar soal yang gagal termuat lagi. Jam ponsel yang diubah 10 menit tidak mengubah sisa waktu.

## Bila harus dibatalkan

Pembatalan belum diuji. Yang sudah diuji hanya portal lama di atas fungsi dan rules baru. Sisanya disimpulkan dari kode.

1. Portal lebih dulu, dan biasanya cukup. Di Firebase console, buka Hosting situs `kertas-kosong-portal` dan kembalikan ke rilis 25 Desember 2026 pukul 14.50 WIB (`VERSI_PORTAL=2026-12-25-1449-d03e52a`). Pilihan lain: deploy ulang `hosting:kertas-kosong-portal` dari tag `rilis-portal-nama-2026-12-25`. Fungsi dan rules tetap yang baru. Perbedaannya sama dengan tab lama di bagian "Batas yang diketahui". Tab yang sudah memakai portal baru tidak diberi tahu, tetapi tetap berjalan.
2. Fungsi hanya sesudah portal mundur, dari tag yang sama, satu per satu. Bila dibalik, portal baru ditolak fungsi lama saat menyimpan **Jadwal** dan **Penempatan**, memutuskan pendaftar, dan menghapus tryout. Jangan memundurkan fungsi sesudah ada tryout yang dikerjakan di versi baru, karena fungsi lama menilai isian dengan aturan lama.
3. `firestore.rules` jangan dimundurkan. Ini berbeda dari saran umum di [rilis-bimbel.md](rilis-bimbel.md) bagian 6. Rules lama tidak mengenal kolom `setujuPada`, jadi profil yang sudah memuatnya tidak bisa disimpan lagi oleh pemiliknya. Bila terpaksa, tambahkan dulu kolom itu beserta pemeriksaannya ke rules lama. `storage.rules` boleh dibiarkan.
4. Data baru yang tidak dikenal kode lama boleh tetap ada: `setujuPada` di `pengguna`, `aturanIsian` dan `pelanggaranAwal` di pengerjaan tryout, serta `olehUid` di riwayat bantuan (nama adminnya tampil kosong). Penanda `akunDihapus/{uid}` tidak dibersihkan `retensi` lama. Bila fungsi mundur untuk seterusnya, hapus penanda itu dengan tangan.
5. Masa simpan: `retensi` lama tidak memproses data pendaftar seminar dan tautan Meet program yang sudah berakhir. Jatuh tempo data seminar yang pertama Januari 2029. Data yang sudah dihapus `retensi` tidak kembali dengan pembatalan; pemulihannya hanya dari backup.
6. Website boleh dibiarkan.
