# Panduan admin: program bimbel

Panduan untuk panitia yang menyiapkan, menjalankan, dan menutup program bimbel (dan seminar) di Portal Ayo Kuliah. Tidak perlu paham teknis. Nama tombol, menu, dan langkah ditulis tebal persis seperti di layar; tulisan tebal hanya dipakai untuk itu.

Aturan lengkap sistem ada di [program-bimbel.md](program-bimbel.md), gambaran teknisnya di [architecture.md](architecture.md), urutan rilis untuk pemilik di [rilis-bimbel.md](rilis-bimbel.md), dan rencana uji Desember di [uji-coba-desember.md](uji-coba-desember.md). Panduan ini mengikuti portal yang sedang tayang. Hal yang belum bisa dilakukan portal ditulis sebagai "Batasan saat ini".

## 1. Gambaran singkat

Alur satu angkatan:

1. Buat program, atur Struktur (kelas, mapel, fase), lalu buat pertemuan.
2. Atur Pendaftaran untuk tiga peran dan terbitkan program.
3. Seleksi pendaftar, bagi kelas peserta, dan tempatkan tentor dan fasilitator.
4. Isi jadwal tiap pertemuan.
5. Kelas berjalan: fasilitator memasang tautan Meet, membuka absen QR, memberi bonus, dan memasang rekaman. Tentor mengunggah materi.
6. Pantau kehadiran dan peringkat, koreksi bila perlu, dan beri hadiah poin lewat kampanye.
   Umumkan hal penting dan kumpulkan data peserta lewat kabar dan formulir.
7. Tutup program, turunkan rekaman, dan hapus data sesuai masa simpan.
8. Tahun berikutnya, salin program.

Istilah yang dipakai:

| Istilah | Arti |
|---|---|
| Program | Satu angkatan kegiatan. Jenisnya Bimbel atau Seminar. |
| Kelas | Rombongan belajar di dalam program bimbel, misalnya A dan B. Bukan kelas di sekolah. |
| Mapel | Mata pelajaran. Bawaannya tujuh mapel UTBK: PU, PPU, PBM, PK, LIP, LBE, dan PM. |
| Fase | Rentang tanggal tempat satu sesi untuk semua mapel dijadwalkan. Fase ke-n berisi pertemuan ke-n semua mapel. |
| Pertemuan | Satu sesi untuk satu kelas, satu mapel, dan satu fase. Rencana awal: 2 kelas x 7 mapel x 3 fase = 42 pertemuan. |
| Slot | Pasangan kelas dan mapel yang punya tentor dan fasilitator. Rencana awal: 14 slot. |
| Peran | Peserta, tentor, atau fasilitator, hanya berlaku di dalam satu program. Admin adalah peran akun, bukan peran program. |

Aturan peran: satu akun hanya bisa terdaftar di satu program bimbel yang masih berjalan, dan dengan satu peran. Seminar tidak ikut aturan ini. Admin tidak punya tingkat: semua admin bisa melakukan semuanya. Admin lain ditambah dari menu **Pengguna**: ubah pilihan peran akun menjadi **Admin**, lalu tekan **Ubah peran**. Admin bisa membaca dan mengunduh data pribadi dan foto semua akun, jadi jadikan admin hanya panitia yang memerlukannya. Hak admin baru berlaku setelah email akun itu terverifikasi. Beranda admin adalah panel admin, jadi tentor atau fasilitator yang dijadikan admin mengatur tautan Meet, rekaman, dan materi kelasnya dari halaman pertemuan (bagian 9). Admin yang tinggal satu-satunya tidak bisa diubah menjadi **Anggota**; jadikan orang lain admin dulu.

Menu admin di portal: **Program**, **Tryout**, **Bank soal**, **Pengguna**, **Alumni**, dan **Kabar**. Di ponsel, bilah bawah memuat empat menu pertama dan **Lainnya**; **Alumni** dan **Kabar** ada di dalam **Lainnya**. Di dalam sebuah program, bilah itu tidak tampil di ponsel; tekan tanda panah kembali untuk membuka menu lagi. Panduan ini membahas Program, Bank soal, Alumni (bagian 19), dan Kabar (bagian 20).

## 2. Membuat program (bimbel dan seminar)

1. Buka menu **Program**, lalu tekan **Program baru**.
2. Pilih **Bimbel** (beberapa kelas, mapel, dan fase dengan absen QR) atau **Seminar** (satu acara dengan pendaftaran sederhana).
3. Isi **Judul**, misalnya "Bimbel Ayo Kuliah 2027".
4. Centang **Program uji coba (bisa dihapus bersih)** hanya untuk latihan atau uji coba. Pilihan ini tidak bisa diubah setelah program dibuat. Lihat bagian 14.
5. Centang **Aktifkan Konsultasi Jurusan** bila anggota program (bimbel) atau peserta seminar yang diterima boleh melihat daftar konselor jurusan dan alumni. Pilihan ini bisa diubah kapan saja di langkah **Info**, juga setelah program selesai. Lihat bagian 19.
6. Tekan **Buat**. Editor program terbuka. Bila muncul pesan bahwa server tidak menjawab, programnya mungkin sudah dibuat: tekan **Batal**, lalu periksa daftar program sebelum membuatnya lagi.

Program baru berstatus Draf dan belum terlihat oleh peserta. Untuk seminar, isi **Waktu acara** dan **Tempat** di langkah **Info**. Program bimbel baru langsung berisi kelas A dan B, tujuh mapel UTBK, dan pengaturan poin bawaan. Tanggal buka pendaftaran peserta diisi saat program dibuat dan tanggal tutupnya 14 hari kemudian; ubah di langkah **Pendaftaran** bila tidak cocok.

Cara memakai editor:

- Program bimbel punya tiga belas langkah: **Info**, **Struktur**, **Pendaftaran**, **Pendaftar**, **Penempatan**, **Jadwal**, **Poin**, **Pemantauan**, **Peringkat**, **Hadiah**, **Kabar**, **Sertifikat**, dan **Lanjutan**. Seminar punya tujuh langkah: **Info**, **Pendaftaran**, **Pendaftar**, **Absen**, **Kabar**, **Sertifikat**, dan **Lanjutan**. Langkah **Kabar** dibahas di bagian 20, langkah **Sertifikat** di bagian 21. Langkah **Absen** dipakai di hari acara (bagian 9.6). Di layar lebar langkah ada di sebelah kiri, di ponsel berupa deretan tombol di atas.
- Langkah yang berisi isian punya tombol **Simpan** sendiri, di bawah isiannya. Di ponsel, tombol itu pindah ke atas selagi kamu mengetik dan selama ponsel diputar mendatar. Tulisan "Belum disimpan" muncul selama ada perubahan yang belum disimpan. Berpindah langkah saat masih ada perubahan akan meminta konfirmasi **Buang dan pindah**. Menekan **Keluar**, memuat ulang halaman, atau menutup tab juga ditanyakan dulu. Pertanyaan saat menutup tab berasal dari browser dan tidak muncul di Safari iPhone, jadi di sana simpan dulu.
- Judul tab browser menyebut halaman dan langkahnya, misalnya "Admin: Pendaftar" atau "QR seminar", jadi beberapa tab mudah dibedakan di hari acara.
- Di bagian atas ada panel **Kesiapan program** (bagian 5) dan ikon mata untuk melihat halaman program seperti yang dilihat siswa. Selama program masih draf, halamannya ditandai "Draf. Siswa belum bisa melihat halaman ini.": kartu perannya sudah mengikuti tanggal dan kuota yang tersimpan, dan tombol daftarnya mati. Di ponsel, panel itu tidak tampil selagi kamu mengetik dan sesudah isi digulir turun. Selama ponsel diputar mendatar, buka panelnya dengan ikon **Kesiapan program** di sebelah ikon mata.
- Bila dua admin mengedit program yang sama, muncul pesan bahwa program baru saja diubah orang lain. Tekan **Muat ulang** untuk melihat versi terbaru. Perubahan yang belum disimpan akan hilang. Di langkah **Jadwal** yang diperiksa tiap selnya (bagian 8), jadi isianmu di sel lain tetap aman.
- Bila sambungan putus saat menyimpan, tunggu sebentar. Bila simpanannya ternyata sampai ke server, muncul pesan yang menyebut langkahnya, misalnya "Perubahan di langkah Info ternyata sudah tersimpan." Bila tidak muncul, tekan **Simpan** lagi. Bila langkah itu sudah kamu tinggalkan lalu kamu buka lagi sebelum pesannya muncul, isiannya diperbarui sendiri. Kalau isian itu sudah kamu ubah, muncul tombol **Muat ulang**: salin dulu tulisan barumu, lalu muat ulang.

## 3. Mengisi Struktur (bimbel)

Buka langkah **Info** dulu:

- **Judul** dan **Deskripsi dan syarat**. Deskripsi boleh memakai teks tebal, daftar, dan tautan; cara menulisnya ada di bawah kolom. Tekan **Pratinjau** untuk melihat hasilnya dan **Tulis** untuk kembali.
- **Nama di papan peringkat**: **Singkat (Siti A.)** atau **Lengkap**. Mengganti pilihan ini setelah ada skor memerlukan **Hitung ulang peringkat** (bagian 10.2). Tetapkan pilihan ini sebelum pendaftaran dibuka, karena formulir menunjukkan cara nama akan tampil saat pendaftar menyetujui kebijakan. Jangan ganti sesudah pendaftaran dibuka. Bila terpaksa, umumkan dulu di grup WhatsApp program, karena portal tidak mengirim pemberitahuan.
- **Program berakhir**: tanggal program tidak lagi aktif. Paling cepat sama dengan akhir fase terakhir ditambah masa abstrak (paling sedikit 7 hari). Tekan **Pakai bawaan** untuk tanggal paling cepat itu. Selama kamu memakai tanggal bawaan, tanggalnya ikut berubah saat fase atau **Masa abstrak (hari)** diganti, dan tanggal barunya disebut sesudah **Simpan**. Tanggal yang kamu pilih sendiri tidak ikut berubah; periksa lagi bila fasenya berganti. Setelah tanggal ini peserta tidak bisa lagi absen atau mendaftar.

Lalu buka langkah **Struktur**:

1. Kelas: tampil sebagai "Kelas A" dan "Kelas B". Ketik **Id kelas baru** (huruf atau angka, tanpa spasi) lalu tekan **Tambah kelas**. Paling banyak 4 kelas.
2. Mata pelajaran: tekan **Pakai 7 mapel UTBK** untuk mengisi tujuh mapel bawaan, atau **Tambah mapel** untuk mapel sendiri (isi **Nama mapel**, **Singkatan**, dan **Id** huruf kecil). Paling banyak 10 mapel. Id yang sudah disimpan tidak bisa diubah lagi. Bila Id salah ketik, hapus mapelnya lalu tambah lagi sebelum pendaftaran dibuka. Tentor atau fasilitator yang pernah memilih mapel yang dihapus melihat pemberitahuan di formulirnya saat menekan **Ubah data**, dan pilihan itu sudah dilepas.
3. Fase: tekan **Tambah fase**, beri nama, lalu pilih tanggal **Mulai** dan **Selesai**. Pemilih tanggal tidak membolehkan **Selesai** sebelum **Mulai**; untuk memundurkan fase melewati tanggal selesainya, ubah **Selesai** dulu. Fase harus berurutan dan tidak boleh tumpang tindih. Fase baru otomatis diisi untuk sepekan, mulai sehari setelah fase sebelumnya selesai. Paling banyak 12 fase.
4. Periksa ringkasan di bawahnya, misalnya "2 kelas x 7 mapel x 3 fase = 42 pertemuan". Batasnya 100 pertemuan.
5. Tekan **Simpan**. Bila ada isian yang salah, kolomnya ditandai merah dan layar digulir ke kolom pertama yang salah.
6. Pada kartu Pertemuan, tekan **Buat pertemuan**. Sistem membuat satu pertemuan untuk setiap kombinasi kelas, mapel, dan fase, juga 14 slot untuk penempatan. Tombol harus ditekan setelah struktur disimpan; sebelum itu tombolnya mati.

Bila struktur diubah setelah pertemuan dibuat, tombolnya berubah menjadi **Selaraskan pertemuan**. Setelah pertemuan dibuat, struktur hanya boleh bertambah. Kelas, mapel, atau fase yang sudah punya data (jadwal, tautan Meet, rekaman, materi, absen, abstrak, pendaftar, atau orang yang ditempatkan) tidak bisa dihapus. Fase dihapus mulai dari yang terakhir dan benar-benar hilang saat kamu menekan **Simpan**. Sebelum itu, atau bila **Simpan** ditolak, tombol **Kembalikan fase** mengembalikan fase itu beserta isinya; **Tambah fase** menunggu salah satunya. Mengganti nama fase atau singkatan mapel ikut mengganti judul pertemuannya, kecuali judul yang sudah kamu ubah di langkah **Jadwal**.

## 4. Pendaftaran: tiga peran

Buka langkah **Pendaftaran**. Tiap peran punya tab sendiri: **Peserta**, **Tentor**, dan **Fasilitator**. Isi tab berupa kartu berjudul "Pendaftaran Peserta", "Pendaftaran Tentor", atau "Pendaftaran Fasilitator". Seminar hanya punya tab peserta.

Tab yang isiannya masih salah diberi lencana merah berisi jumlah galatnya. Tab yang punya butir di panel **Kesiapan program** diberi ikon peringatan. Bila **Simpan** ditolak karena isian salah, tab peran pertama yang salah terbuka sendiri dan galatnya digulir ke tengah layar. Tanggal dan kuota yang salah juga ditandai merah di kolomnya.

| Isian | Keterangan |
|---|---|
| **Buka** dan **Tutup** | Waktu dalam WIB. Isi keduanya atau kosongkan keduanya. Tutup harus setelah buka. Pendaftaran tentor dan fasilitator tertutup selama kedua waktunya kosong. Pendaftaran selesai tepat pada waktu Tutup. |
| Kuota | Bilangan 1 sampai 300. Yang dihitung adalah pendaftar yang menunggu ditambah yang diterima; jumlahnya tertulis di bawah kolom, misalnya "Sudah terpakai 5." Di bimbel, kuota peserta wajib terisi sebelum program diterbitkan, begitu juga kuota tentor dan fasilitator yang **Buka** dan **Tutup**-nya sudah diisi. Kuota boleh diturunkan di bawah jumlah yang sudah mendaftar: pendaftarannya tertutup sampai kuota dinaikkan, dan catatan sesudah **Simpan** mengingatkannya. Seminar: kosong atau 0 berarti tanpa batas. |
| **Seleksi manual** atau **Otomatis** | Hanya untuk peserta. Manual: panitia menerima atau menolak satu per satu. Otomatis: langsung diterima selama kuota masih ada. Mengganti ke Otomatis tidak menerima yang sudah menunggu: jumlahnya tampil di bawah pilihan ini, dan kamu menerimanya di langkah **Pendaftar**. Tentor dan fasilitator selalu diseleksi manual. |
| Info untuk pendaftar | Teks Markdown yang tampil di halaman program untuk peran itu. |
| Panduan | Teks Markdown untuk peran itu (khusus bimbel). Tampil di halaman program sebagai bagian yang bisa dibuka, dan di beranda sesudah orangnya mendapat kelas atau penempatan. Letaknya berbeda tiap peran dan ditulis di bawah editornya: peserta di atas sampai pertemuan pertama kelasnya selesai, lalu di bawah; tentor di bawah; fasilitator di atas. |
| **Status yang boleh mendaftar** | Centang satu atau lebih: **Siswa SMA**, **Gap Year**, **Mahasiswa/Lulusan S1**, **Mahasiswa/Lulusan S2**. Lihat bagian 4.1. |
| Pertanyaan tambahan | Pertanyaan sendiri per peran, termasuk unggahan gambar dan PDF. Lihat bagian 4.2. |

### 4.1 Siapa yang boleh mendaftar

Setiap tab peran punya bagian **Status yang boleh mendaftar**. Contoh: bimbel yang pesertanya hanya anak SMA dan gap year mencentang **Siswa SMA** dan **Gap Year** di tab **Peserta**. Status diambil dari profil pendaftar; D3 dan D4 masuk pilihan S1.

- Peran tanpa satu pun centang berarti pendaftarannya tertutup bagi pendaftar baru.
- Peserta wajib punya centang sebelum program diterbitkan, juga di seminar. Tentor dan fasilitator wajib bila **Buka** dan **Tutup** perannya sudah diisi.
- Program yang sudah terbit tidak bisa disimpan dari langkah mana pun selama centang yang wajib masih kosong. Pesannya "Centang status yang boleh mendaftar sebagai peserta sebelum program diterbitkan." (dengan nama peran yang sesuai). Bila kamu sedang menyimpan langkah lain, pesannya ditambah "Isi dulu di langkah Pendaftaran."; begitu juga untuk kuota yang wajib. Di bimbel butir ini tampil di panel **Kesiapan program**; di seminar tampil sebagai peringatan di atas editor.
- Syarat hanya diperiksa untuk pendaftar baru. Mengubah centang tidak membatalkan pendaftaran yang sudah masuk.

### 4.2 Pertanyaan pendaftaran

Di atas daftar pertanyaan tiap tab peran ada kotak **Data otomatis**, tertutup di awal; ketuk untuk membukanya. Isinya nama data yang sudah terkumpul tanpa ditanyakan: **Data profil** (foto, nama, jenis kelamin, email, nomor WhatsApp, username Instagram, tanggal lahir, dan domisili), **Data status** untuk status yang sedang dicentang (daftarnya berubah begitu centang diubah), dan **Isian bawaan formulir** (persetujuan, izin orang tua untuk yang di bawah 18 tahun, serta mapel, pengalaman, dan kesanggupan untuk tentor dan fasilitator). Buat pertanyaan hanya untuk yang belum ada di situ. Di seminar, foto wajib ada di profil pendaftar tetapi tidak tersalin ke pendaftaran.

Tekan **Tambah pertanyaan** di tab peran. Paling banyak 15 per peran, dan paling banyak 5 di antaranya berupa unggahan.

Untuk tiap pertanyaan:

- **Jenis jawaban**:
  - **Teks**: atur panjang jawaban (paling banyak 3000 karakter); bawaannya 300.
  - **Pilihan**: pendaftar memilih satu dari 2 sampai 20 opsi. Tambah dengan **Tambah opsi**.
  - **Unggah gambar**: satu gambar JPG, PNG, atau WebP. Gambar diperkecil di perangkat pendaftar sebelum dikirim.
  - **Unggah PDF**: satu berkas PDF, paling besar 2 MB.
- Tulis pertanyaannya, dan bila perlu keterangannya (boleh beberapa baris). Alamat web yang diawali `https://`, `http://`, atau `www.` bisa diketuk pendaftar; yang dibuka selalu versi `https://`.
- **Tambah gambar** untuk memasang gambar penjelas (poster, contoh twibbon, tangkapan layar). Gantinya **Ganti gambar** dan **Hapus gambar**. Jangan pasang gambar yang memuat data pribadi.
- Nyalakan **Wajib dijawab** bila perlu.
- Ubah urutan dengan tombol panah, atau hapus dengan ikon tempat sampah.

Semua berkas dalam satu kiriman paling besar 8 MB. Tekan **Simpan** supaya perubahan, termasuk gambar yang baru diunggah, berlaku. Minta unggahan hanya bila perlu, dan jangan minta KTP, kartu keluarga, atau dokumen identitas lain.

Selama formulirnya masih bisa diubah, pendaftar bisa mengganti berkas yang sudah dikirim. Berkas yang tidak wajib juga bisa dibuang dengan **Hapus berkas**, dan tandanya bisa ditarik lagi dengan **Batalkan** sebelum disimpan. Sesudah tersimpan, berkas itu terhapus dari server dan tidak bisa dikembalikan.

Contoh syarat mengikuti akun media sosial (pengganti bukti Instagram dan YouTube yang lama): tulis pertanyaan "Ikuti Instagram komunitas lalu unggah tangkapan layarnya", taruh alamat akunnya di keterangan, pilih **Unggah gambar**, dan nyalakan **Wajib dijawab**.

Program bimbel baru sudah berisi satu pertanyaan peserta, "Surat motivasi", yang boleh diubah atau dihapus. Mengubah pertanyaan sesudah ada pendaftar tidak mengubah jawaban yang sudah masuk: jawaban untuk pertanyaan yang dihapus tetap tampil di panel detail dan CSV dengan kode pertanyaannya. Pendaftar yang mengirim ulang formulir harus mengisi pertanyaan wajib yang baru.

Tekan **Simpan** di bilah bawah editor setelah mengisi semua tab. Satu **Simpan** menyimpan ketiga peran sekaligus.

### Pesan penerimaan (A-183)

Di bawah tombol **Simpan** tiap tab ada kartu **Pesan penerimaan** untuk peran itu (seminar: peserta saja). Pesan ini muncul sebagai popup bagi pendaftar yang sudah diterima: begitu mereka meninggalkan formulir pendaftaran bila seleksinya otomatis, atau setelah kamu menerimanya di langkah Pendaftar. Popup terus muncul setiap pendaftar membuka portal sampai mereka menanggapinya. Lonceng juga terus menghitungnya. Sesudah program selesai keduanya berhenti sendiri, dan pesannya tetap bisa dibaca di halaman **Kabar**. Tombol **Tanggapi pesan penerimaan** ada di kartu status pendaftaran, dan di layar sesudah mendaftar bila pendaftarannya langsung diterima.

1. Tekan **Buat pesan penerimaan**. Isi judul dan isi pesan, misalnya tautan grup WhatsApp peserta. Isi pesan wajib untuk pengumuman.
2. Pilih cara menanggapi:
   - **Pengumuman**: penerima cukup menekan satu tombol, misalnya "Sudah bergabung grup". Tulis labelnya di **Label tombol**.
   - **Formulir**: penerima menjawab pertanyaan, misalnya konfirmasi kehadiran atau ukuran kaos. Pertanyaannya disusun seperti formulir kabar.
3. Tekan **Simpan**, periksa cuplikan isinya di kartu, lalu tekan **Aktifkan**. Pesan yang belum diaktifkan tidak tampil ke siapa pun. Begitu diaktifkan, pesannya langsung tampil untuk semua yang sudah diterima, bukan hanya untuk yang diterima sesudahnya.

Kartu menunjukkan status (**Belum aktif**, **Aktif**, **Dinonaktifkan**) dan jumlah yang sudah menanggapi. **Lihat tanggapan** membuka daftar yang sudah dan yang belum menanggapi. **Unduh CSV** di sana memuat keduanya, dengan nomor WhatsApp orang yang belum menanggapi supaya bisa diingatkan (lihat bagian 20). **Nonaktifkan** menghentikan popup tanpa menghapus tanggapan, dan masih bisa dipakai sesudah program selesai, misalnya bila tautan grup di pesannya sudah tidak berlaku. **Hapus** hanya tersedia selama belum ada tanggapan. Setelah ada tanggapan, pertanyaan lama terkunci (sama dengan formulir kabar) dan formulir tidak bisa kembali menjadi pengumuman; pengumuman masih boleh ditambah pertanyaan yang tidak wajib. Pertanyaan yang ditambahkan sesudah ada yang menanggapi tidak memunculkan popup lagi untuk mereka, dan dialognya memperingatkan hal itu. Bila semua orang harus menjawab, buat kabar formulir di langkah **Kabar**. Bila admin lain mengubah pesan yang sama selagi dialognya terbuka, dialognya memberi tahu, dan **Simpan** bertanya sebelum menimpa. Pesan penerimaan juga tampil di langkah **Kabar** dengan tanda "Pesan penerimaan", tetapi hanya bisa diubah dari sini. **Salin** program tidak ikut menyalin pesan penerimaan, karena tautan grup biasanya berbeda tiap tahun.

Tautan pendaftaran untuk dibagikan ada di bawah isi tiap tab, lengkap dengan tombol **Salin tautan** untuk peran itu ("Salin tautan peserta", "Salin tautan tentor", dan "Salin tautan fasilitator"). Bentuknya `/program/<id-program>/daftar/<peran>` di alamat portal. Program Ayo Kuliah 2027 punya alamat tetap yang lebih mudah dibaca: `/program/seminar-ayo-kuliah-2027` untuk seminar dan `/program/bimbel-ayo-kuliah-2027/daftar/<peran>` untuk bimbel; tombol **Salin tautan** sudah memakai alamat ini. Alamat tetap dipasang lewat kode, jadi program tahun berikutnya perlu bantuan teknis untuk mendapatkannya. Tautan lama dengan id program tetap bisa dipakai. Tautan baru bisa dipakai setelah program diterbitkan. Tombol daftar di website (kertaskosong.id/daftar) selalu menuju Bimbel Ayo Kuliah 2027 dan Seminar Ayo Kuliah 2027, tidak berpindah sendiri ke program baru. Untuk angkatan berikutnya, minta bantuan teknis mengganti tujuannya di `firebase.json` dan `apps/web/src/config/site.ts`, lalu menayangkan ulang website.

Pendaftar tidak mengetik ulang data diri. Sebelum bisa membuka halaman lain, setiap akun melengkapi **Profil**: data diri (termasuk jenis kelamin), nomor WhatsApp, username Instagram, alamat, status pendidikan dengan sekolah atau kampusnya, dan Foto Profil. Nama lengkapnya memuat paling sedikit dua huruf, karena nama itu yang tercetak di sertifikat; akun lama baru diminta memperbaikinya saat menyimpan Profil lagi. Akun yang dibuat sebelum jenis kelamin ditambahkan tidak diminta mengisinya sampai pemiliknya menyimpan Profil lagi, jadi pendaftarannya bisa tertulis "Belum diisi" di jenis kelamin. Formulir pendaftaran menampilkan semuanya, terkunci, di bagian **Data dari profil**, dalam dua kotak **Data profil** dan **Data status** yang terbuka di awal dan bisa ditutup. Untuk menggantinya, pendaftar menekan **Ubah di profil**, menyimpan di halaman Profil, lalu kembali ke formulir. Profil yang belum lengkap memblokir pengiriman dengan tombol **Lengkapi di profil**.

Data di pendaftaran adalah salinan saat formulir dikirim; perubahan profil sesudahnya baru masuk bila pendaftar mengirim ulang. Pengecualian: Foto Profil. Satu akun punya satu foto, disalin ke setiap pendaftaran bimbel, dan bila diganti di Profil, salinan di pendaftaran yang masih berjalan ikut diganti.

Selain data profil, formulir berisi pilihan mapel dan pengalaman (tentor dan fasilitator), **Pertanyaan dari panitia**, dan persetujuan. Pendaftar di bawah 18 tahun mencentang satu persetujuan tambahan bahwa orang tua atau wali sudah mengizinkan.

## 5. Kesiapan dan menerbitkan program

Panel **Kesiapan program** di atas editor memeriksa program bimbel dan menunjukkan apa yang masih kurang. Kepalanya selalu terlihat: status, jumlah butir, dan ringkasan per langkah. Ketuk kepala untuk membuka atau melipat panel. Panel terlipat di awal, kecuali ada yang menghalangi terbit; pilihan buka atau lipat diingat selama sesi.

Statusnya salah satu dari **Siap terbit**, **Ada yang perlu diperbaiki**, dan **Siap terbit, ada peringatan**. Untuk program yang sudah terbit, statusnya **Tidak ada masalah**, **Ada peringatan**, atau **Ada yang perlu diperbaiki**. Butir dikelompokkan per langkah; kelompok yang menghalangi terbit ada di atas, dan kelompok langkah yang sedang dibuka diberi label "Sedang dibuka". Tiap kelompok punya tombol **Buka** dengan nama langkahnya, misalnya "Buka Struktur". Tiap butir diawali "Harus diperbaiki" (menghalangi terbit) atau "Sebaiknya diperbaiki" (hanya saran). Butir yang menyangkut satu peran punya tombol seperti **Buka tab Tentor**, yang membuka langkah Pendaftaran langsung di tab peran itu. Di bawah daftar tertulis tahap berikutnya. Panel memeriksa ulang sendiri setiap kali program, jadwal, penempatan, atau pendaftar kamu ubah, dan saat panel dibuka. Tekan **Segarkan** bila yang berubah dikerjakan orang lain, misalnya fasilitator baru memasang tautan Meet. Bila pemeriksaan ulangnya gagal, misalnya karena sinyal lemah, panel tetap menampilkan hasil sebelumnya dengan tanda "Pemeriksaan ulang gagal"; tekan **Segarkan** setelah tersambung lagi.

Yang menghalangi terbit (tampil sebagai "Harus diperbaiki"): belum ada kelas, mapel, atau fase; fase tidak sah; tanggal berakhir kosong, tidak sah, atau terlalu awal; pertemuan belum dibuat; status yang boleh mendaftar belum dicentang (bagian 4.1); kuota peserta belum diisi, atau kuota tentor atau fasilitator belum diisi padahal **Buka** dan **Tutup**-nya sudah.

Yang hanya peringatan: tanggal buka atau tutup sebuah peran belum diisi (kuota tentor atau fasilitator yang kosong ikut disebut); panduan sebuah peran belum diisi; slot tanpa tentor atau fasilitator; pertemuan fase 1 belum berjadwal atau belum punya tautan Meet; pertemuan yang jadwalnya di luar tanggal fasenya; jadwal yang bertabrakan; peserta diterima tanpa kelas; lebih dari 10 pendaftar masih menunggu keputusan. Untuk draf, panel juga mengingatkan bila tanggal berakhir, semua fase, atau tanggal tutup pendaftaran sebuah peran sudah lewat. Biasanya itu salah pilih tahun.

Untuk menerbitkan:

1. Buka langkah **Lanjutan**.
2. Pada kartu Status program, tekan **Terbitkan** lalu **Terbitkan** lagi di jendela konfirmasi. Bila ada tanggal yang sudah lewat, jendela itu menyebutnya, juga untuk seminar.
3. Bila ditolak, jendela "Program belum bisa diterbitkan" memuat semua yang harus dibereskan. Tombolnya, misalnya "Buka Pendaftaran", membuka langkah yang perlu dibereskan lebih dulu; **Mengerti** hanya menutup jendela.

Program terbit tampil di portal bagi semua akun yang sudah memverifikasi email, dan pendaftaran mengikuti tanggal buka dan tutup tiap peran. **Kembalikan ke draf** hanya bisa selama belum ada pendaftar.

## 6. Menyeleksi pendaftar

Buka langkah **Pendaftar**.

1. Pilih peran: **Peserta**, **Tentor**, atau **Fasilitator**. Angka di sebelahnya adalah jumlah pendaftar peran itu yang menunggu atau diterima.
2. Baca hitungan di atas daftar: jumlah pendaftar, menunggu, diterima, dan pemakaian kuota. Angkanya sama di semua filter dan tidak menghitung yang ditolak. Gunakan pencarian dan filter **Status**, **Kelas**, dan **Urutan**.
   - Yang ditolak tidak ada di daftar utama. Untuk melihat jumlah dan orangnya, pilih filter Status "Tidak diterima".
   - Pencarian mencocokkan tiap kata pada nama dan sekolah atau kampus, jadi "dodi sma contoh" menemukan Dodi dari SMA Contoh. Angka satu sampai tiga digit harus sama persis: "SMA 2" tidak menampilkan SMA 12. Untuk mencari lewat email, ketik emailnya saja, tanpa kata lain. Yang dipakai adalah nama saat mendaftar; yang sudah ganti nama bisa dicari di menu **Pengguna**.
3. Ketuk satu baris untuk membuka panel detail. Isinya:
   - Foto (bimbel dan seminar). Tidak langsung dimuat; tekan **Tampilkan foto**. Yang tampil adalah Foto Profil terbaru pendaftar, jadi foto yang diganti setelah mendaftar langsung terlihat. Pendaftaran bimbel juga menyimpan foto saat mendaftar; tekan **Lihat foto saat mendaftar** untuk membandingkannya. Setelah tampil, **Unduh foto** menyimpan berkasnya (persegi 1080 x 1080 untuk foto yang diunggah sejak 10 Desember 2026).
   - Foto hanya terlihat oleh admin dan pemiliknya. Jangan pakai foto ini di luar portal (sertifikat, media sosial komunitas) tanpa izin terpisah: minta lewat WhatsApp atau email setiap kali, sebutkan di mana foto akan tampil, dan catat jawabannya di **Catatan internal**. Untuk peserta di bawah 18 tahun, minta juga izin orang tua atau walinya. Menolak tidak boleh memengaruhi seleksi. Website tidak memakai foto pendaftar.
   - **Profil terbaru**: kolom profil yang diubah pendaftar setelah mendaftar (misalnya nomor WhatsApp atau sekolah baru), dengan nilai terbarunya. Bila tidak ada perubahan, tertulis "Sama dengan profil saat mendaftar." Data saat mendaftar tidak ikut berubah.
   - Profil saat mendaftar sesuai statusnya (kontak, alamat, sekolah atau kampus, minat atau riwayat kuliah), pilihan mapel (tentor dan fasilitator), jawaban pertanyaan, dan persetujuan.
   - Pilihan mapel bernomor menurut prioritas pendaftar, misalnya "1. Penalaran Umum, 2. Literasi dalam Bahasa Inggris". Nomor 1 adalah pilihan utamanya. Formulir memberi tahu pendaftar bahwa panitia mengutamakan urutan ini.
   - Jawaban unggahan menampilkan nama berkas; tekan **Lihat berkas** untuk membukanya. Gambar dipratinjau, PDF diunduh dulu.
4. Putuskan dengan tombol di panel:
   - **Terima**, atau **Terima & berikutnya** untuk menerima lalu pindah ke pendaftar yang masih menunggu berikutnya.
   - **Tolak**. Pendaftar yang sudah diterima akan keluar dari kelas, peringkat, atau slot; peserta seminar tidak bisa lagi absen. Keputusannya masih bisa diubah: pilih filter Status "Tidak diterima", lalu buka orangnya.
   - **Kembalikan ke menunggu**.
   - Untuk peserta, pilih **Kelas bimbel** lalu tekan **Simpan kelas** bila kelas diubah pada peserta yang sudah diterima. Tombol itu aktif sesudah kelasnya diganti.
   - Untuk seminar, panel ini menampilkan jam hadir peserta yang sudah absen. Menolak atau mengembalikannya ke menunggu tidak menghapus catatan hadirnya; bila ingin dihapus, lakukan dulu di langkah **Absen**.
   - Bila admin lain baru mengubah status orang itu, keputusanmu tidak dijalankan dan pesannya menyebut status barunya. Periksa lagi, lalu ulangi.
5. Isi catatan bila perlu:
   - **Catatan untuk pendaftar** terlihat oleh pendaftar di halaman programnya. Di bimbel, catatannya juga tampil di berandanya sampai ia mendapat kelas atau penempatan, dan selama ia masih menunggu dan pendaftarannya dibuka, tombol **Ubah data** ada tepat di bawahnya. Jadi permintaan seperti "foto kartu pelajarmu belum terbaca" bisa ditulis di sini. Portal tidak mengirim pemberitahuan, jadi kabari juga lewat WhatsApp.
   - **Catatan internal** hanya terlihat oleh admin (untuk hasil wawancara atau penilaian).
   - Bila admin lain menyimpan catatan yang sama selagi kamu mengetik, isi barunya tampil di atas kotak. Pilih **Pakai yang terbaru**, **Tetap pakai isianku**, atau **Gabungkan**; sebelum dipilih, catatan dan keputusanmu belum bisa dikirim.

Untuk banyak pendaftar sekaligus: centang baris atau **Pilih semua yang tampil**, lalu tekan **Terima**, **Tolak**, atau **Tentukan kelas**. Paling banyak 300 pendaftar sekali proses. Mengganti filter **Status** atau **Kelas** mengosongkan pilihan. Mencari tidak: cari dan centang orang satu per satu, lalu proses semuanya sekaligus. Yang dipilih tetapi sedang tidak tampil disebut di bilahnya, misalnya "3 dipilih, 2 tidak tampil", dan di dialognya. Dialognya menyebut berapa yang dilewati dan, untuk **Tolak**, siapa yang sudah diterima dan akan dikeluarkan. Hasilnya dirinci per orang, dan yang gagal tetap terpilih supaya bisa dicoba lagi.

**Tentukan kelas** menampilkan jumlah peserta tiap kelas. Peserta yang sudah punya kelas lain akan pindah, dan portal menanyakannya dulu karena pembagian lamanya tidak bisa dikembalikan otomatis. Untuk mengisi yang belum punya kelas saja, pilih dulu filter **Kelas**: Belum dibagi. **Bagi kelas otomatis** membagi peserta diterima yang belum berkelas, atau yang kelasnya sudah dihapus dari program, secara seimbang menurut urutan mendaftar; kelas tiap peserta tetap bisa diubah sesudahnya.

**Unduh CSV** mengunduh daftar yang sedang tampil, dengan data saat mendaftar. Untuk nama dan nomor WhatsApp terbaru, buka menu **Pengguna**, filter **Program** dan **Peran di program**, lalu tekan **Ekspor**. Isi berkas CSV pendaftar: semua data profil (termasuk nomor WhatsApp, alamat, dan tanggal lahir), persetujuan, catatan untuk pendaftar, dan satu kolom per pertanyaan. Foto dan isi berkas tidak ikut; untuk unggahan hanya nama berkasnya. Berkas ini memuat data pribadi: simpan di tempat yang hanya bisa dibuka panitia, jangan kirim ke grup, dan hapus bila sudah tidak dipakai. Nomor WhatsApp, dan jawaban teks yang seluruhnya angka (misalnya NISN atau nomor orang tua), ditulis berkelompok empat angka supaya nol di depan tidak hilang di Excel atau Sheets. Isian yang diawali `=`, `+`, `-`, atau `@` diberi tanda petik di depan supaya tidak dijalankan sebagai rumus.

Aturan yang perlu diingat:

- Kuota menghitung pendaftar yang menunggu dan yang diterima. Bila kuota penuh, pendaftar baru ditolak sistem dengan pesan "Kuota pendaftaran sudah penuh." dan menerima kembali pendaftar yang pernah ditolak meminta kuota dinaikkan dulu. Yang sudah terdaftar tetap bisa mengubah atau membatalkan pendaftarannya.
- Pendaftar yang ditolak tidak bisa mendaftar ulang di program yang sama. Pesan statusnya menyebut aturan ini dan memintanya menghubungi panitia bila merasa ada kekeliruan. Untuk membukanya, tekan **Hapus pendaftar** di panel detail (ketik HAPUS untuk konfirmasi), atau orangnya sendiri keluar dari program atau menghapus akunnya. Penghapusan ini membersihkan seluruh data orang itu di program tersebut dan tidak bisa dibatalkan. Untuk tentor, soal bank yang masih draf atau perlu revisi ikut terhapus.
- Pendaftar yang salah memilih peran memperbaikinya sendiri; panitia tidak punya tombol ganti peran. Selama menunggu ia menekan **Batalkan pendaftaran** di halaman program; sesudah diterima ia memakai **Keluar dari program** di **Data saya**, yang menghapus semua datanya di program itu. Setelah itu ia mendaftar lagi dengan peran yang benar, selama pendaftaran peran itu masih dibuka.
- Portal tidak mengirim email atau WhatsApp. Pendaftar melihat status dan catatan di halaman program atau berandanya, jadi kabari mereka lewat kanal lain bila perlu.

## 7. Menempatkan tentor dan fasilitator

Buka langkah **Penempatan**. Langkah ini baru terisi setelah pertemuan dibuat.

- Tabelnya berisi satu kartu per mapel dengan sel "Tentor kelas A", "Tentor kelas B", dan **Fasilitator**. Fasilitator berlaku untuk semua kelas pada mapel itu. Hitungan di atas menunjukkan berapa sel yang sudah terisi, misalnya "Tentor 14/14" dan "Fasilitator 7/7".
- Tekan **Pilih** (atau **Ganti**, **Tambah**) pada satu sel, lalu pilih orangnya dari daftar. Daftar memuat tentor atau fasilitator yang sudah diterima: yang belum ditempatkan lebih dulu, lalu bagian **Sudah ditempatkan** berisi orang yang sudah memegang sel lain beserta tugasnya. Memilih orang dari bagian itu menambah tugasnya, bukan memindahkannya, jadi satu orang bisa memegang beberapa sel bila relawannya kurang. Tiap nama diberi tanda "Pilihan 1", "Pilihan 2", atau "Pilihan 3" bila mapel itu termasuk pilihan mapelnya (nomor menurut prioritas pendaftar), atau "Bukan pilihan mapel ini". Di tiap bagian, yang menaruh mapel itu sebagai pilihan 1 tampil paling atas.
- **Saran penempatan** mengisi sel kosong dengan orang yang memilih mapelnya: sebanyak mungkin sel terisi, lalu sebanyak mungkin orang mendapat nomor pilihan terkecil. Periksa hasilnya; **Batalkan saran** mengosongkan lagi sel yang diisinya.
- Tekan **Simpan penempatan**. Semua perubahan disimpan sekaligus: bila ada yang gagal, tidak ada yang tersimpan. Sel yang kamu ubah bertanda "Belum disimpan" sampai tersimpan, dan jumlahnya tampil di dekat tombol. **Buang perubahan** bertanya dulu, lalu mengembalikan ke yang tersimpan. Bila sambungan putus saat menyimpan dan penempatannya ternyata sampai, pesan galatnya hilang sendiri dan muncul "Penempatan yang tadi dikirim ternyata sudah tersimpan." Bila sesudah itu kamu mengubah penempatan lagi, pesannya juga menyebut bahwa perubahan itu belum tersimpan: tekan **Simpan penempatan** lagi.
- Dua admin bisa menempatkan orang bersamaan, misalnya satu mengisi tentor dan satu mengisi fasilitator. Yang disimpan admin lain langsung tampil di layarmu. Bila sel yang juga sedang kamu ubah diubah orang lain, selnya bertanda "Diubah orang lain menjadi ..." dan **Simpan penempatan** menunggu. Pilih **Pakai yang terbaru** untuk membuang isianmu, atau **Tetap pakai isianku** untuk mempertahankannya.
- Peringatan keras (misalnya orang yang belum diterima, atau nama ganda di satu slot) harus dibereskan sebelum menyimpan. Bila orang yang baru kamu pilih ditolak admin lain sebelum disimpan, peringatannya menyebut nama dan selnya: hapus orang itu dengan tanda X di selnya. Peringatan lunak hanya saran: tentor di lebih dari satu slot, fasilitator memegang lebih dari satu mapel, slot tanpa tentor, atau mapel yang bukan pilihan orangnya.
- Nama mereka terlihat semua akun portal: nama lengkap bila mengizinkan tampil di tim pengajar, selain itu nama depan dan inisial. Izin itu bisa mereka ubah lewat **Ubah data** selama pendaftaran perannya masih dibuka, dan namanya langsung menyesuaikan tanpa menyimpan penempatan lagi. Bila pendaftarannya sudah ditutup, buka lagi sebentar supaya orangnya bisa mengubahnya.
- Kelas atau mapel yang sudah dihapus dari **Struktur** tidak ada di tabel. Bila masih berisi orang, kartunya tampil di atas tabel dengan catatan "Tidak ada lagi di struktur, keluarkan orangnya." Hapus orangnya, tekan **Simpan penempatan**, lalu tekan **Selaraskan pertemuan** di langkah **Struktur**.

Menolak atau mengembalikan ke menunggu tentor atau fasilitator yang sudah ditempatkan otomatis mengeluarkannya dari slot.

## 8. Mengatur jadwal 42 pertemuan

Buka langkah **Jadwal**. Admin yang mengisi tanggal dan jam semua pertemuan. Fasilitator hanya bisa menggeser satu pertemuan slotnya dengan alasan (bagian 8.1); ia tidak bisa mengisi jadwal yang masih kosong.

1. Ringkasan di atas menunjukkan berapa pertemuan yang sudah berjadwal, misalnya "30 dari 42 pertemuan sudah berjadwal". Pilih fase dengan tombol di bawahnya.
2. Satu fase tampil sebagai tabel mapel kali kelas. Ketuk satu sel untuk mengisi **Tanggal**, **Jam mulai (WIB)**, **Jam selesai (WIB)**, dan **Judul pertemuan (opsional)**. Bila sel itu sudah berjadwal, jam selesai ikut bergeser saat jam mulainya diganti, sampai kamu memilihnya sendiri. Tekan **Terapkan**; **Kosongkan** menghapus jadwal sel itu. Bila absen pertemuan itu pernah dibuka, layar bertanya dulu, karena selama jadwalnya kosong daftar hadir, bonus, dan abstraknya tidak bisa diubah. Selama absennya masih terbuka, jadwalnya tidak bisa dikosongkan; tutup absennya dulu.
3. Aturannya: pertemuan harus berada di dalam rentang tanggal fasenya dan lamanya 15 menit sampai 6 jam.
4. **Isian cepat** mengisi banyak sel sekaligus, dengan tiga alat:
   - **Berurutan**: satu mapel per hari mulai tanggal awal, kelas berurutan tanpa jeda. Isi **Tanggal awal**, **Jam mulai (WIB)**, **Durasi per pertemuan (menit)**, dan hari libur yang dilewati. Semua kelas harus selesai paling lambat pukul 24.00 di hari yang sama.
   - **Salin dari fase lain**: menyalin jadwal fase lain dengan jam tetap dan tanggal bergeser (bawaannya selisih tanggal mulai kedua fase).
   - **Samakan kelas**: menyalin jadwal satu kelas ke kelas lain dengan selisih beberapa menit. Bawaannya selama satu pertemuan, supaya fasilitator yang memegang kedua kelas tidak bentrok.

   Tekan **Lihat pratinjau**, periksa hasilnya yang diurutkan menurut tanggal dan jam, lalu **Terapkan**. Yang jatuh di luar rentang fase tidak diisi dan dilaporkan. Bila hasilnya bertabrakan dengan jadwal lain, pratinjau menulis "Ada N jadwal yang bertabrakan bila diterapkan."; kamu tetap bisa menerapkannya.
5. Tekan **Simpan** di bilah bawah editor. Perubahan baru tersimpan setelah tombol ini ditekan, dan hanya yang kamu ubah yang disimpan. **Buang perubahan** di atas tabel membatalkan semua yang belum disimpan.

Bila admin lain atau fasilitator mengubah jam yang juga sedang kamu ubah, selnya bertanda "Diubah orang lain menjadi ..." dan **Simpan** menunggu. Buka sel itu, lalu pilih **Pakai yang terbaru** untuk membuang isianmu, atau **Tetap pakai isianku** untuk mempertahankannya. Isi kolom di dialog itu boleh kamu ubah dulu: yang dipakai adalah isi terakhirnya, dan **Pakai yang terbaru** hanya mengganti kolom yang diubah orang lain. Judul diperiksa dengan cara yang sama. Perubahan mereka pada hal yang tidak kamu ubah langsung tampil di layarmu.

Sistem memberi peringatan "Ada N jadwal yang bertabrakan" bila satu kelas punya dua pertemuan bersamaan atau satu pengajar mengajar dua pertemuan pada waktu yang sama. Perhatikan bahwa fasilitator satu mapel memegang kedua kelas, jadi mapel yang sama di kelas A dan B tidak boleh bersamaan; alat **Berurutan** dan selisih bawaan **Samakan kelas** sudah menghindarinya. Peringatan tidak menghalangi penyimpanan. Sel yang bertabrakan bertanda **Bentrok**, dan tombol fase menyebut jumlahnya, misalnya "Fase 2 (14/14, 3 bentrok)". Ketuk satu baris peringatan untuk menyorot dan membuka selnya.

Perubahan tanggal fase yang membuat pertemuan terjadwal keluar dari rentang barunya menghasilkan catatan "Tersimpan, dengan catatan". Jadwal tidak diubah otomatis. Sampai kamu atur ulang, selnya bertanda **Di luar fase**, tombol fase menyebut jumlahnya, dan panel **Kesiapan program** mengingatkannya.

### 8.1 Geser jadwal dengan alasan

Geser jadwal memindahkan satu pertemuan yang sudah berjadwal sambil mencatat alasannya. Peserta, tentor, dan fasilitator lalu melihat tanda **Jadwal digeser** di beranda, di **Jadwal**, dan di halaman pertemuan itu, lengkap dengan jadwal semula dan alasannya. Tanda hilang sendiri bila jadwalnya diubah lagi tanpa geser, misalnya lewat **Simpan** di langkah **Jadwal**.

Tiap geser mengirim kabar ke lonceng kelas itu. Karena kabarnya menyebut jam yang baru, pertemuan yang pernah digeser mendapat kabar lagi tiap kali jamnya berubah, juga lewat **Simpan** biasa (tanpa alasan) dan saat jadwalnya dikosongkan. Mengubah pertemuan yang belum pernah digeser tidak mengirim kabar, jadi menyusun jadwal awal tidak memenuhi lonceng siapa pun.

Alasan dan jadwal semula bisa dibaca semua akun portal yang sudah terverifikasi, termasuk peserta. Jangan menulis data pribadi atau tautan rapat; tautan Meet atau Zoom ditolak.

Fasilitator menggeser dari **Beranda fasilitator**:

1. Di kartu pertemuan tekan **Geser jadwal**. Tombol ini hanya ada selama pertemuan sudah berjadwal, absennya belum pernah dibuka, belum ada absen, fasenya belum lewat, dan program belum berakhir.
2. Pilih **Tanggal baru**, **Jam mulai (WIB)**, dan **Jam selesai (WIB)**. Jam selesai ikut bergeser dengan lama yang sama sampai kamu memilihnya sendiri. Jadwal baru harus di dalam rentang fase pertemuan itu, lamanya 15 menit sampai 6 jam, mulai setelah sekarang, dan berbeda dari jadwal sekarang.
3. Isi **Alasan (wajib)**, minimal 5 karakter.
4. Tekan **Geser jadwal**. Jadwalnya langsung tersimpan dan kabarnya langsung sampai ke kelas itu.

Bila jam yang dipilih bertabrakan dengan pertemuan lain di kelas yang sama atau dengan jadwal mengajar orang yang sama, layar menampilkan "Jam ini bertabrakan" sebelum disimpan. Pilih jam lain, atau tekan **Tetap geser** bila memang disengaja. Sesudah tersimpan peringatannya tampil sekali lagi; **Geser lagi** memindahkan pertemuan itu sekali lagi, juga kembali ke jam semulanya. Menutup dialog selagi ada isian yang belum disimpan akan ditanyakan dulu. Bila koneksi terputus saat menyimpan, dialog menulis bahwa jadwal baru mungkin sudah tersimpan, lalu tertutup sendiri begitu jadwalnya terbaca. Bila tidak tertutup, periksa jadwalnya di kartu pertemuan sebelum menggeser lagi.

Riwayat geser satu pertemuan menyimpan paling banyak 20 geser (dari fasilitator dan admin). Bila riwayatnya sudah 20, atau absennya sudah pernah dibuka, fasilitator diminta menghubungi panitia.

Admin menggeser dari langkah **Jadwal**: ketuk sel yang sudah berjadwal dan belum diubah di layar, lalu tekan **Geser dengan alasan**. Isiannya sama, tetapi admin boleh memilih waktu yang sudah lewat (misalnya untuk mencatat jam kelas yang sebenarnya; bila jam lama dan jam barunya sudah lewat, kelasnya tidak mendapat kabar) dan boleh menggeser pertemuan yang sudah punya absen. Untuk pertemuan seperti itu layar mengingatkan bahwa absennya sudah ada; absen yang sudah masuk tidak berubah. Bila riwayatnya sudah 20, geser admin membuang geser yang paling lama.

Di tabel langkah **Jadwal**, sel yang jamnya hasil geser bertanda **Digeser**. Buka selnya untuk melihat riwayat dan alasannya; riwayat itu tetap ada walau jamnya sudah diubah lagi. Di langkah **Pemantauan**, jadwal semula dan alasannya tampil saat baris pertemuan itu dibuka.

Geser langsung tersimpan; tidak perlu menekan **Simpan**. Program yang sudah selesai tidak bisa digeser. Salinan program (bagian 13) membawa jadwal pertemuan tetapi tidak membawa riwayat geser.

## 9. Hari kelas

Fasilitator mengerjakan sebagian besar langkah ini dari **Beranda fasilitator**. Bila ia berhalangan, admin bisa menggantikannya: di langkah **Pemantauan** ketuk baris pertemuannya, tekan **Lihat pertemuan**, lalu pakai **Pasang Meet**, **Pasang rekaman dan catatan**, atau **Kelola materi** di halaman itu. Untuk absennya pakai **Buka layar QR** (bagian 9.3). Bila ia berhalangan lama, tempatkan fasilitator pengganti di langkah **Penempatan**.

### 9.1 Sebelum kelas: tautan Meet

Di kartu pertemuan, fasilitator menekan **Pasang Meet** (atau **Ubah Meet**) dan menempelkan tautan Google Meet atau Zoom. Tautan tanpa `https://` atau seluruh teks undangannya boleh ditempel; portal mengambil tautan yang masuk ke ruangnya. Tautan ke halaman depan Google Meet atau Zoom, dan tautan kalender dari undangan Zoom berulang, ditolak karena tidak menuju satu ruang. Bila undangan Zoom memuat kode sandi yang tidak ikut di tautannya, portal menolaknya supaya kodenya tidak hilang diam-diam: aktifkan kode sandi di tautan undangan Zoom lalu salin lagi, atau sisakan tautannya saja bila peserta sudah tahu kodenya. Bila kelasnya batal, tekan **Ubah Meet** lalu **Hapus tautan**. Tautan hanya terlihat oleh admin, serta peserta, tentor, dan fasilitator yang sudah diterima di program itu selama programnya berjalan. Peserta melihat tombol **Buka Google Meet**, atau **Buka Zoom** bila tautannya Zoom, yang aktif mulai 15 menit sebelum kelas dimulai sampai kelas selesai. Tentor melihat tombol yang sama di berandanya sejak 24 jam sebelum kelas; bila tautannya belum ada, berandanya menyuruh menghubungi fasilitator kelas itu.

### 9.2 Setelah kelas: rekaman dan catatan

Fasilitator menekan **Pasang rekaman** (atau **Ubah rekaman**), menempelkan tautan rekaman, dan boleh menulis catatan pertemuan. Unggah rekaman ke Google Drive atau channel YouTube milik komunitas, bukan ke akun pribadi, supaya admin bisa menghapus berkasnya bila diminta. Di YouTube pilih visibilitas "Tidak publik", jangan "Publik": website menjanjikan rekaman angkatan 2027 hanya dibagikan lewat portal. Admin memberi fasilitator akses unggah ke folder Drive atau channel itu. Rekaman Google Meet masuk ke Drive akun yang membuat rapat. Bila rapat dibuat dengan akun pribadi, pindahkan berkasnya ke folder komunitas sebelum memasang tautan. Tautan Meet tidak diterima di kolom rekaman maupun catatan, dan tautan rekaman harus menuju satu berkas atau video. Bila teks rekaman Zoom yang ditempel memuat kode sandi terpisah, tulis kodenya di kolom catatan, lalu sisakan tautannya saja di kolom rekaman; portal hanya menyimpan tautannya. Rekaman terlihat oleh semua akun portal yang sudah masuk (di layar, lewat halaman pertemuan yang terbuka untuk siapa pun yang sudah mendaftar ke sebuah program), jadi pastikan peserta di rekaman sudah menyetujui perekaman. Bagian 11 membahas cara menurunkan rekaman.

### 9.3 Absen QR

1. Di kartu pertemuan tekan **Buka layar QR**. Admin membukanya dari langkah **Pemantauan**, di baris pertemuannya, misalnya saat fasilitatornya berhalangan.
2. Tekan **Buka absen** (setelah ditutup: **Buka absen lagi**). Fasilitator bisa membukanya mulai 60 menit sebelum kelas dimulai sampai 3 jam setelah kelas selesai; admin tanpa batas waktu. Layarnya boleh disiapkan lebih awal: tombolnya menyala sendiri begitu waktunya tiba, tanpa memuat ulang halaman. Pertemuan yang belum berjadwal tidak bisa dibuka.
3. Layar menampilkan kode QR besar, kode 6 digit di bawahnya ("Atau ketik kode ini"), dan hitung mundur pergantian kode. Kode berganti tiap 60 detik (bawaan, bisa diubah di langkah **Poin**). Absen tetap terbuka 120 menit sejak dibuka (bawaan).
4. Peserta memindai QR dengan kamera ponsel, atau membuka halaman absen lalu mengetik kode 6 digit.
5. **Mode layar bersama** hanya menampilkan QR dan kode, tanpa daftar hadir dan tombol, jadi aman dibagikan lewat layar Meet. Di laptop dan proyektor QR-nya setinggi layar dan kodenya ada di sampingnya. Tekan F11 (di Mac: Control + Command + F) supaya browser memenuhi layar; QR ikut membesar. Keluar dengan ikon di pojok kanan atas ("Keluar dari mode layar bersama") atau tombol Kembali; layar QR tetap terbuka, dan bonus atau catatan yang belum disimpan tetap ada.
6. **Putar ulang kode** mematikan kode yang sedang tampil. Pakai bila kode bocor atau peserta terkunci karena terlalu banyak percobaan. Peserta yang terkunci bisa langsung mengirim kode yang baru, tanpa menunggu hitung mundurnya. Yang sudah absen tidak terpengaruh.
7. **Tutup absen** menghentikan absen. Yang sudah absen tetap tercatat.

Bila sambungan laptop putus selama absen dibuka, layar QR memperingatkan dan menyebut sampai pukul berapa QR dan kodenya masih bisa dipakai. Artinya ada di bagian 17, "Koneksi lambat atau putus".

### 9.4 Daftar hadir, bonus, dan hadir manual

Di bawah QR ada **Daftar hadir** yang terisi langsung:

- Tiap baris menunjukkan nama, kelas asal, waktu absen, dan poin dasar, dengan label "Lintas kelas" bila peserta absen di kelas lain dan "Dicatat manual" bila ditambahkan panitia. Dua peserta sekelas yang nama singkatnya sama ditulis dengan beberapa huruf tambahan, misalnya "Alya Rah." dan "Alya Ram.", supaya bonusnya tidak tertukar. Di papan peringkat namanya tetap singkat.
- Isi kolom **Bonus** (0 sampai bonus maksimal, bawaan 5), lalu tekan **Simpan bonus**. Nilai bonus bersifat mutlak: mengisi 3 berarti bonusnya 3, bukan ditambah 3. Bila ada angka yang salah, layar menggulir ke barisnya dan menyebut nama pesertanya. Belum ada bonus yang disimpan sampai angka itu dibetulkan dan **Simpan bonus** ditekan lagi.
- **Tambah hadir manual**: ketik nama depan peserta (paling sedikit 2 huruf), tekan **Cari**, lalu **Catat hadir** pada nama yang tepat. Bila banyak yang bernama depan sama, tambahkan huruf pertama nama keduanya, misalnya "Siti A". Paling banyak 20 nama yang tampil. Nama lengkap juga boleh diketik: portal mencarinya sebagai nama singkat dan menyebut nama yang dipakai. Yang tampil bisa orang lain dengan nama singkat yang sama, jadi cocokkan kelasnya. Peserta yang belum diterima atau belum berkelas tidak muncul di sini. Pakai hanya untuk peserta yang tidak bisa memindai.
- **Hapus hadir** menghapus catatan hadir yang salah dan mengembalikan poinnya.
- Orang yang pendaftarannya diubah menjadi tidak diterima bertanda **Bukan peserta lagi**. Bonusnya tidak bisa diisi, tetapi hadirnya bisa dihapus supaya tidak ikut terhitung. Admin melihat nama lengkapnya; fasilitator melihat "(tanpa nama)". Tandanya hilang sendiri begitu ia diterima lagi.
- Peserta yang kelasnya dikosongkan sesudah ia hadir juga tidak punya kolom **Bonus**, dengan keterangan "Belum dibagi ke kelas". Kolomnya kembali begitu ia dibagi ke kelas lagi.

Fasilitator bisa menambah hadir manual, memberi bonus, dan menghapus hadir dari saat kelas dimulai sampai 14 hari setelah kelas selesai (sama dengan masa abstrak). Di luar waktu itu tombolnya mati, dan layarnya menyebut kapan bisa dipakai. Admin tanpa batas waktu. Sesudah program selesai atau berakhir daftarnya hanya bisa dibaca, juga oleh admin.

### 9.5 Abstrak

Peserta yang tidak sempat hadir boleh mengirim abstrak (ringkasan 100 sampai 1500 karakter, dan tautan pendukung bila perlu) setelah kelasnya selesai dan rekamannya terpasang, dalam masa abstrak (bawaan 14 hari) dan sebelum program berakhir. Selama rekamannya belum dipasang, halaman pertemuannya sudah menyebut poin dan batas kirimnya. Di layar QR, bagian **Abstrak menunggu tinjauan** menampilkannya. Tekan **Terima** (bernilai poin abstrak, bawaan 5) atau **Tolak**, dan tulis catatan untuk peserta bila perlu. Abstrak peserta yang ternyata sudah hadir di pertemuan itu tidak perlu ditinjau: ia bertanda "Sudah tercatat hadir" di luar antrean. Abstrak orang yang pendaftarannya tidak lagi diterima tidak bisa diterima; cukup ditolak supaya tidak menunggu terus. Peserta yang sudah mendaftar di program berikutnya tetap bisa mendapat poin abstrak program ini. Bila batas kirimnya sudah lewat, layar mengingatkan bahwa abstrak yang ditolak tidak bisa diperbaiki lagi. Mengubah keputusan dari **Terima** menjadi **Tolak** mengurangi poin peserta sebesar poin abstrak yang pernah diberikan. Hasil tinjauan tidak dikirim lewat kabar: abstrak yang ditolak, dan kelas terlewat yang rekamannya sudah ada, tampil di beranda peserta di kartu **Kelas yang bisa kamu kejar** sampai batas kirimnya lewat. Sesudah program selesai atau berakhir hanya admin yang bisa meninjaunya, dari layar QR yang sama (bagian 11.1).

### 9.6 Absen seminar

Seminar punya absen QR sendiri, tanpa poin dan peringkat: yang dicatat hanya siapa yang hadir dan jam berapa. Semua langkahnya dikerjakan admin dari langkah **Absen** di editor seminar.

Sebelum hari acara:

1. Pastikan seminar sudah terbit (langkah **Lanjutan**). Absen tidak bisa dibuka selama program masih Draf.
2. Terima pendaftar yang masih menunggu di langkah **Pendaftar**. Hanya pendaftar yang diterima yang bisa absen.
3. Siapkan dua perangkat: laptop yang tersambung ke proyektor, dan laptop atau ponsel kedua untuk memantau siapa yang belum hadir.

Di hari acara:

1. Buka langkah **Absen**, lalu tekan **Buka absen**. Absen terbuka 4 jam sejak dibuka. Baris keadaan di atas tombol menunjukkan sampai jam berapa.
2. Tekan **Buka layar QR**. Di laptop proyektor, tekan **Mode layar bersama**: layar hanya menampilkan judul seminar, QR besar, kode 6 digit, dan jumlah yang sudah hadir ("X dari Y hadir"), tanpa nama peserta. Tekan F11 (di Mac: Control + Command + F) supaya browser memenuhi layar; QR ikut membesar. Ikon info di samping tombol itu menjelaskan mode ini. Keluar dengan ikon di pojok kanan atas atau tombol Kembali; layar QR tetap terbuka. Di ponsel, tombol **Buka absen** dan **Tutup absen** ada di atas QR, jadi bisa ditekan tanpa menggulir.
3. Di perangkat kedua, buka langkah **Absen** (atau **Buka layar QR** tanpa mode layar bersama). Angka "X dari Y peserta sudah hadir", rincian cara hadir (QR, kode, dicatat panitia), dan daftar **Belum hadir** berubah sendiri setiap ada yang absen.
4. Peserta memindai QR dengan kamera ponsel, atau membuka halaman absen di portal dan mengetik kode 6 digit dari layar.
5. Peserta yang tidak bisa memindai: cari namanya di kolom pencarian, lalu tekan **Tandai hadir**. Pendaftar yang masih menunggu tampil dengan petunjuk "Terima dulu di langkah Pendaftar" dan belum bisa ditandai.
6. Hadir yang salah: buka filter **Sudah hadir**, lalu tekan **Hapus hadir** pada nama itu dan konfirmasi. Baris dan jendela konfirmasinya menyebut sekolah atau kampusnya, supaya dua orang bernama sama tidak tertukar. Sertifikat yang sudah disiapkan untuk orang itu tidak ikut dicabut; cabut di langkah **Sertifikat** bila ia memang tidak hadir (bagian 21).
7. Bila kode bocor ke luar ruangan, tekan **Putar ulang kode**. Kode lama langsung mati; yang sudah hadir tidak terpengaruh.
8. Setelah sesi absen selesai, tekan **Tutup absen** dan konfirmasi. Yang sudah hadir tetap tercatat.
9. Tekan **Unduh CSV** untuk menyimpan daftar hadir (nama, email, sekolah atau kampus, status pendaftaran, hadir atau tidak, jam hadir, dan caranya). Berkas ini tidak memuat nomor WhatsApp, username Instagram, alamat, atau tanggal lahir; data lengkap ada di CSV langkah **Pendaftar**.

Daftar di tempat: selama absen dibuka, orang yang belum terdaftar tetap bisa mendaftar walau periode pendaftaran sudah lewat. Syaratnya sama dengan pendaftaran biasa: profil lengkap termasuk Foto Profil, status yang diterima, dan semua pertanyaan wajib. Orang yang belum punya akun perlu membuat akun, memverifikasi email, dan melengkapi profil dulu, jadi minta peserta melakukannya sebelum datang. Saat memindai QR, mereka melihat "Kamu belum terdaftar di seminar ini" dan tombol **Daftar di tempat**. Setelah formulir terkirim, mereka kembali ke halaman absen dan absennya dicoba lagi. Bila kode QR sudah berganti selama mengisi formulir, mereka diminta mengetik kode 6 digit yang sedang tampil. Bila koneksinya putus saat mengirim dan layarnya menulis "Kamu sudah terdaftar di seminar ini.", pendaftarannya sudah tersimpan: mereka tinggal menekan **Absen sekarang**. Kuota tetap berlaku. Bila seleksi seminar manual, pendaftar baru berstatus menunggu: terima di langkah **Pendaftar**, lalu minta mereka absen lagi atau tandai hadir.

Akun admin tidak bisa absen di seminar asli, jadi mencoba kodenya dengan ponsel panitia dijawab "Akun admin tidak bisa absen" dengan tombol **Buka langkah Absen**. Untuk mencoba alurnya, pakai seminar uji (bagian 14).

Selama absen dibuka, peserta yang sudah salah memasukkan kode belum bisa membatalkan atau menghapus pendaftarannya. Tombolnya bekerja lagi setelah absen ditutup atau kodenya diputar ulang.

Menandai seminar selesai ikut menutup absen yang masih terbuka, jadi lakukan setelah acaranya selesai. Sesudah itu absen tidak bisa dibuka lagi, tetapi daftar hadir masih bisa diperbaiki (**Tandai hadir**, **Hapus hadir**) dan diunduh. Peserta melihat jam hadirnya di halaman seminar dan di **Data saya**.

Di beranda siswa, seminar tampil di kartu **Seminar** selama pendaftarannya dibuka atau akan dibuka, dan tetap tampil bagi yang sudah mendaftar sampai program ditandai selesai. Sesudah itu seminar hanya tampil bagi yang tercatat hadir, dengan jalan ke halamannya untuk mengambil sertifikat. Jadi lengkapi daftar hadir sebelum sertifikatnya dibuka: yang belum tercatat hadir tidak melihat seminarnya lagi di beranda. Seminar uji coba hanya terlihat oleh admin dan oleh yang sudah mendaftar di sana, juga di halaman absen.

Batasan saat ini: tidak ada pengingat otomatis untuk menutup absen; absen tertutup sendiri setelah 4 jam.

## 10. Memantau program

### 10.1 Pemantauan

Langkah **Pemantauan** menampilkan hitungan: pertemuan terjadwal, sudah ada tautan Meet (hanya sampai program berakhir), sudah ada rekaman, absen pernah dibuka, dan absen terbuka sekarang. Di bawahnya tabel **Kehadiran per pertemuan**:

- Yang paling atas adalah pertemuan yang sedang berlangsung atau absennya terbuka, lalu yang lain hari ini, yang akan datang, yang sudah lewat, dan terakhir yang belum dijadwalkan.
- Filter dengan **Fase**, **Kelas**, dan **Mapel**. **Belum lengkap** hanya menampilkan pertemuan yang masih kurang sesuatu, supaya kamu tahu siapa yang perlu diingatkan: "Meet belum ada" sebelum kelasnya selesai, "Rekaman belum ada" dan "Absen belum pernah dibuka" sesudahnya.
- Tekan **Muat hitungan** untuk membaca jumlah hadir semua pertemuan yang tampil, atau ketuk satu baris untuk memuat satu pertemuan. Hitungan membaca paling banyak 300 absen per pertemuan.
- **Unduh CSV pertemuan** dan **Unduh CSV kehadiran** mengunduh berkas CSV yang urut menurut waktu kelasnya. Tanggal dan jamnya dalam WIB dan bisa diurutkan di Google Sheets. Berkas kehadiran berisi satu baris per kehadiran, dengan nama lengkap, email, sekolah atau kampus, kelas, waktu hadir, dan poinnya. Peserta yang belum pernah hadir tidak ada di berkas itu; mereka terlihat di langkah **Peringkat** dan di **Unduh CSV**-nya, dengan jumlah hadir 0 dan email untuk menghubungi. Yang pernah hadir lalu ditolak atau dikembalikan ke **Menunggu** tetap tercantum, dengan "Bukan peserta lagi" di kolom Nama di papan.
- Di tiap baris: **Buka layar QR** (pertemuan yang sudah dijadwalkan), **Lihat pertemuan**, **Kelola materi**, **Muat ulang hitungan**, dan **Reset kunci percobaan**. Tautan Meet, rekaman, dan catatannya diatur di **Lihat pertemuan** (bagian 9). Bila fasilitatornya berhalangan, di layar QR kamu bisa membuka absen, mencatat hadir manual, memberi bonus, dan meninjau abstrak (bagian 9.3 sampai 9.5). Reset menghapus kunci semua peserta di pertemuan itu yang terkunci karena terlalu banyak salah kode.

### 10.2 Peringkat dan koreksi poin

Langkah **Peringkat** menampilkan papan peringkat dengan filter **Semua kelas**, **Kelas A**, dan seterusnya. Tiap baris menulis nama lengkap, kelas, nama di papan bila berbeda, dan email, jadi dua peserta yang nama papannya sama bisa dibedakan. Pencariannya menerima nama lengkap, nama di papan, dan email.

- **Riwayat poin** pada satu peserta menampilkan semua catatan poinnya beserta siapa yang memberi koreksi atau hadiah. Alasan koreksi dibaca peserta itu. Buka riwayat ini bila peserta bertanya mengapa poinnya berubah.
- **Koreksi poin** pada satu peserta: isi **Perubahan poin** (bilangan bulat selain 0, misalnya 5 atau -3, paling banyak 1000) dan **Alasan** (paling sedikit 3 karakter), lalu **Simpan koreksi**. Peserta membaca alasan itu di **Riwayat poin**, tanpa nama pemberinya, jadi jangan menulis catatan internal di sana. Koreksi tidak boleh membuat poin menjadi negatif. Bila sambungan putus saat menyimpan, tekan **Simpan koreksi** lagi: koreksi yang sudah sampai tidak dicatat dua kali. Bila muncul pesan bahwa koreksi yang tadi ternyata sudah tersimpan, tekan **Batal** untuk melihat poin terbarunya.
- Di bawah papan, bagian "Belum punya poin" memuat peserta diterima yang belum pernah absen dan belum mendapat poin lain. **Koreksi poin** di sana memberi poin pertamanya. Bagian ini tidak tampil bila sudah 300 peserta yang punya poin.
- **Hitung ulang peringkat** memeriksa ulang poin semua peserta dari catatan absen, koreksi, abstrak, dan hadiah, memperbaiki yang tidak cocok, dan menyegarkan nama tampil. Pakai setelah mengganti **Nama di papan peringkat** atau bila angka terlihat janggal. Prosesnya bisa memakan beberapa menit; jangan tutup halaman.
- **Unduh CSV** dan **Segarkan** ada di atas daftar. Berkasnya memuat nama lengkap, email, nama di papan, kelas, total poin, jumlah hadir dan lintas kelas, lalu poin kehadiran, bonus, abstrak, hadiah, dan koreksi, yang bila dijumlahkan sama dengan total poinnya. Peserta yang belum punya poin ada di baris paling bawah, tanpa nomor peringkat.
- Poin yang sama berarti peringkat yang sama. Kolom **Hadiah** berisi poin dari kampanye poin (bagian 10.4).
- Total yang turun di bawah 0, misalnya karena hadiah dibatalkan, tampil sebagai 0; layar admin dan CSV menulis angka aslinya. Peringkatnya tetap dihitung dari angka asli.

### 10.3 Pengaturan poin

Langkah **Poin** mengatur angka berikut. Tekan **Kembalikan bawaan** untuk mengisi semuanya dengan nilai bawaan lalu **Simpan**.

| Pengaturan | Bawaan | Rentang |
|---|---|---|
| Poin hadir | 10 | 0 sampai 100 |
| Tambahan lintas kelas | 0 | 0 sampai 100 |
| Bonus maksimal | 5 | 0 sampai 50 |
| Pergantian kode QR (detik) | 60 | 20 sampai 300 |
| Lama absen terbuka (menit) | 120 | 15 sampai 480 |
| Poin abstrak | 5 | 0 sampai 100 |
| Masa abstrak (hari) | 14 | 1 sampai 60 |

Bila pengaturan diubah setelah program terbit, yang berubah hanya kehadiran dan abstrak berikutnya; poin yang sudah tercatat tetap. Pergantian kode dan lama absen dipakai saat absen dibuka berikutnya, sedangkan masa abstrak langsung berlaku untuk semua pertemuan. Isi semuanya dengan bilangan bulat: koma, titik, dan minus ditolak.

### 10.4 Kampanye poin (hadiah)

Langkah **Hadiah** memberi poin ke beberapa peserta sekaligus dengan satu nama, misalnya "Juara Tryout Akbar 1". Poinnya masuk kolom **Hadiah** di peringkat, terpisah dari koreksi. Peserta penerima melihat judul kampanye, catatannya, dan poinnya di **Riwayat poin**. Peserta lain hanya melihat total poin penerima di papan peringkat, tanpa nama kampanyenya.

1. Tekan **Buat kampanye** dan isi **Judul kampanye** (3 sampai 100 karakter). **Keterangan untuk panitia** boleh dikosongkan dan tidak terlihat oleh peserta.
2. Tambah penerima dengan salah satu cara:
   - **Tambah peserta**: cari nama dan centang peserta yang sudah diterima.
   - **Ambil dari tryout**: pilih tryout yang terhubung ke program ini. Daftar diurut menurut skor tryout. Centang N teratas lalu isi poin untuk tiap yang dipilih. Peserta yang skor dan jumlah benarnya sama persis berbagi nomor peringkat, dan yang seri di batas N ikut tercentang; hapus centangnya bila hadiahnya memang terbatas. Catatan "Peringkat n {judul tryout}" terisi otomatis. Akun yang bukan peserta program tampil tetapi tidak bisa dicentang. Bila skor tryout belum dihitung, hitung dulu di halaman **Hasil** tryout.
3. Isi **Poin** tiap penerima (bilangan bulat 1 sampai 1000) dan **Catatan** bila perlu (paling banyak 100 karakter). **Isi poin sama** mengisi angka yang sama untuk semua penerima.
4. Tekan **Simpan kampanye** di bilah atas editor. Bilah itu tetap terlihat saat daftar penerima digulir. Angka yang diisi adalah poin akhir orang itu di kampanye ini, bukan tambahan. Menyimpan lagi tanpa perubahan tidak menambah poin. Bila poin atau catatan seorang penerima belum benar, pesannya menyebut namanya dan daftarnya digulir ke baris itu.

Sesudah disimpan, kampanye masih bisa diubah: tambah penerima, ganti poin atau catatan, atau keluarkan penerima dengan tombol silang lalu **Simpan kampanye**. Peringkat ikut berubah. Mengganti judul juga mengganti judul yang tampil di riwayat penerima. Orang yang ternyata bukan peserta diterima dilewati dan disebut namanya di atas judul kampanye (lima nama dulu, sisanya lewat **Lihat semua**); penerima lain tetap tersimpan. Kampanye yang sama boleh terbuka di beberapa perangkat: yang disimpan panitia lain langsung muncul di layarmu, kecuali di kolom yang sedang kamu ubah, dan yang terkirim hanya yang kamu ubah.

**Unduh daftar penerima** mengunduh tabel penerima yang sudah tersimpan beserta poin dan catatannya.

**Batalkan kampanye** menarik semua poin kampanye itu dari penerimanya. Tekan **Unduh daftar penerima** dulu bila daftarnya mungkin masih diperlukan, karena pembatalan menghapusnya. Penerima tidak mendapat pemberitahuan; baris hadiahnya hilang dari **Riwayat poin**. Beri tahu mereka lewat Kabar bila poinnya sudah sempat terlihat. Kampanye yang dibatalkan tetap tampil di daftar sebagai **Dibatalkan** dan tidak bisa diaktifkan lagi. Bila pembatalan berhenti di tengah jalan (koneksi putus atau penerima sangat banyak), daftar menulis "Pembatalan belum selesai" dan poin yang tersisa masih dihitung di peringkat. Buka kampanye itu dan tekan **Lanjutkan pembatalan**.

Poin hadiah hanya bisa positif. Untuk memotong poin, pakai **Koreksi poin** (bagian 10.2). Kampanye tetap bisa diubah dan dibatalkan setelah program selesai.

## 11. Menutup program dan menurunkan rekaman

### 11.1 Menutup program

1. Buka langkah **Lanjutan**. Pada kartu Status program tekan **Tandai selesai**.
2. Ketik judul program persis untuk konfirmasi, lalu tekan **Tandai selesai**.

Syaratnya: program berstatus Terbit dan sudah melewati akhir fase terakhir. Program uji coba boleh ditutup kapan saja. Bila terlalu awal, tombolnya mati dan alasannya ditulis di bawahnya. Bila memang ingin menutup lebih awal, ubah dulu tanggal selesai fase terakhir di langkah **Struktur** menjadi sebelum hari ini. Mengubah tanggal berakhir saja tidak cukup.

Jendela konfirmasinya menyebut jumlah pendaftar yang masih menunggu keputusan. Putuskan dulu, karena sesudah program selesai mereka tidak bisa diterima lagi. Abstrak yang belum ditinjau sebaiknya juga diselesaikan fasilitator lebih dulu; sesudah program selesai atau berakhir hanya admin yang bisa meninjaunya, dari layar QR pertemuannya. Untuk seminar, absen yang masih terbuka ikut ditutup.

Program selesai tidak bisa dibuka lagi, dan isian programnya menjadi hanya-baca. Peserta tetap bisa melihat peringkat akhir dan perpustakaan. Yang sudah mendaftar di program berikutnya membukanya dari halaman program lama lewat **Peringkat akhir** dan **Perpustakaan**. Jalan ke halaman itu ada di **Data saya** (**Buka halaman program**) dan, bagi akun yang sedang tidak punya program, di berandanya (**Program yang pernah kamu ikuti**). Yang masih bisa dilakukan admin sesudah selesai: menonaktifkan pesan penerimaan (bagian 4), kabar dan formulir, misalnya survei penutup (bagian 20), sertifikat (bagian 21), menutup atau membuka Konsultasi Jurusan (bagian 19), meninjau abstrak, koreksi poin, kampanye poin, hitung ulang peringkat, reset kunci percobaan, daftar hadir seminar (bagian 9.6), menghapus pendaftar (bagian 12), mengunduh CSV, dan menurunkan rekaman.

### 11.2 Menurunkan rekaman

Rekaman kelas memuat wajah dan suara. Portal hanya menyimpan tautannya; berkasnya ada di Google Drive atau YouTube milik komunitas.

- Untuk satu rekaman: di langkah **Pemantauan** ketuk baris pertemuannya, tekan **Lihat pertemuan**, lalu **Ubah rekaman dan catatan**. Kosongkan kolom tautannya dan tekan **Simpan**. Cara ini tetap bisa dipakai sesudah program berakhir. Selama program berjalan, fasilitatornya juga bisa lewat **Ubah rekaman** di berandanya.
- Untuk semua rekaman satu program: di langkah **Lanjutan** tekan **Turunkan rekaman** dan konfirmasi **Turunkan rekaman**. Semua tautan rekaman program itu dikosongkan dan tidak bisa dikembalikan otomatis. Selama program berjalan, peserta juga tidak bisa lagi mengirim abstrak untuk pertemuan itu.
- Peserta bisa meminta rekaman diturunkan lewat halaman **Data saya** (tombol **Buka halaman kontak**) atau langsung lewat email panitia. Kebijakan privasi menjanjikan tindak lanjut paling lambat 3 × 24 jam setelah email diterima: admin yang menurunkan tautan dengan cara di atas juga menghapus berkasnya di sumbernya.

Mengosongkan tautan di portal tidak menghapus berkas di sumbernya. Siapa pun yang sudah menyimpan tautan, atau bila berkasnya dibagikan ke "siapa saja yang memiliki tautan", masih bisa membukanya. Karena itu, sesudah menurunkan rekaman, buka Google Drive atau YouTube komunitas dan hapus berkasnya, secara manual. Sistem tidak bisa melakukannya.

Masa simpan rekaman di portal yang dijanjikan kebijakan privasi: 12 bulan setelah program berakhir.

> Penurunan otomatis: fungsi terjadwal `retensi` mengosongkan tautan rekaman setiap hari pukul 03:00 WIB, 12 bulan setelah program berakhir. Tombol **Turunkan rekaman** tetap berguna bila rekaman perlu diturunkan lebih awal; rekaman yang ditempel sesudahnya tetap ikut penurunan otomatis. Berkas di Drive atau YouTube tetap harus dihapus sendiri.

## 12. Menghapus data peserta setelah masa simpan

Masa simpan data peserta (foto, data pendaftaran dan jawaban berikut berkasnya, catatan internal, kunci keanggotaan, skor, absen, abstrak, koreksi poin, dan hadiah poin) adalah 2 tahun setelah program berakhir. Tentor dan fasilitator ikut aturan yang sama untuk data pendaftarannya dan namanya di daftar tim pengajar. Untuk seminar, 2 tahun dihitung sejak pendaftaran atau absennya ditutup, mana yang lebih akhir.

Cara yang tersedia di portal sekarang:

- Per orang: buka panel detail di langkah **Pendaftar**, tekan **Hapus pendaftar**, ketik HAPUS, lalu tekan **Hapus data**. Seluruh data orang itu di program tersebut terhapus, termasuk foto, absen, dan poin. Untuk tentor, soal bank yang masih draf atau perlu revisi ikut terhapus.
- Peserta bisa sendiri membersihkan datanya lewat **Data saya**: **Unduh data saya**, **Keluar dari program** (ketik KELUAR), **Hapus pendaftaran ini** untuk seminar dan pendaftaran lain dengan status apa pun (ketik HAPUS), atau **Hapus akun saya** (ketik HAPUS). Yang menghapus pendaftaran seminarnya ikut kehilangan catatan hadir dan sertifikatnya.
- Yang tetap ada setelah itu: profil akun orang itu beserta data yang diisinya di Profil (nomor WhatsApp, username Instagram, jenis kelamin, alamat, tanggal lahir, pendidikan, minat) dan Foto Profil, sampai akunnya dihapus; rekaman kelas (lihat bagian 11.2), materi dan catatan tentor tanpa nama penulis, soal bank soal yang sudah diajukan atau disetujui tanpa nama penulis, dan jejak tindakan pengurus berupa kode akun (bukan nama) yang tidak bisa lagi ditautkan ke orangnya.

> Penghapusan otomatis: fungsi `retensi` menghapus data peserta bimbel dan data pendaftar seminar setiap hari pukul 03:00 WIB, 24 bulan setelah program berakhir (materi dan bank soal tetap; nama tentor dan fasilitator di penempatan ikut dihapus). Fungsi yang sama menghapus tautan Meet begitu program bimbel berakhir. Bila kamu memperpanjang program sesudah tanggal berakhirnya lewat, minta fasilitator memasang lagi tautan Meet untuk pertemuan berikutnya. Penghapusan data seluruh program sekaligus ada di server sebagai fungsi `hapusPendaftarProgram`, tetapi belum punya tombol di editor. Karena program asli (bukan uji coba) baru bisa dihapus setelah datanya dibersihkan, tombol **Hapus program** untuk program asli baru bisa dipakai setelah `retensi` atau penghapusan manual membersihkannya.

Program yang data pesertanya sudah dihapus menjadi arsip: tidak menerima pendaftar lagi, dan yang masih bisa diubah hanya statusnya menjadi selesai (syarat untuk **Hapus program**), pengaturan sertifikatnya, dan, sesudah ditandai selesai, pilihan Konsultasi Jurusan. Untuk angkatan berikutnya pakai **Salin** (bagian 13); untuk seminar, buat program baru.

## 13. Menyalin program ke tahun berikutnya

1. Di menu **Program**, buka menu titik tiga pada kartu program lalu pilih **Salin**; atau di langkah **Lanjutan** tekan **Salin program**.
2. Ubah **Judul program baru** (bawaannya judul lama diberi "(salinan)").
3. Pilih **Mulai fase 1 baru**. Bawaannya tepat 364 hari setelah fase 1 program sumber, supaya hari dalam pekan sama. Semua tanggal bergeser sebanyak selisih itu: fase, tanggal buka dan tutup semua peran, tanggal berakhir, dan jadwal pertemuan (jamnya tetap). Tanggal yang sudah lewat diberi peringatan; biasanya itu salah pilih tahun.
4. Centang **Program uji coba (bisa dihapus bersih)** mengikuti program sumbernya: salinan program uji tetap program uji. Lepas centangnya hanya bila salinannya memang untuk angkatan sungguhan; pilihan ini tidak bisa diubah setelah program dibuat.
5. Tekan **Salin**, lalu tunggu sampai selesai. Program baru berstatus Draf dan langsung terbuka di editor. Bila muncul pesan bahwa server tidak menjawab, periksa daftar program sebelum menyalin lagi: salinannya mungkin sudah dibuat.

Yang ikut disalin: jenis, deskripsi, kelas, mapel, fase, aturan pendaftaran semua peran (termasuk status yang boleh mendaftar dan pertanyaan tambahan beserta gambarnya), pengaturan poin, nama tampil, pilihan Konsultasi Jurusan, panduan, dan jadwal pertemuan. Struktur dan pertemuan dibuat otomatis. Yang tidak disalin: orang (pendaftar, anggota, penempatan), materi, tautan Meet, rekaman, absen, pesan penerimaan, kabar, dan templat nomor sertifikat. Hanya program bimbel yang bisa disalin; program yang sudah selesai atau program uji boleh disalin.

Sesudah menyalin: periksa tanggal buka dan tutup pendaftaran, tanggal berakhir, dan jadwal; ganti tahun dan tautan grup di deskripsi, info pendaftar, dan panduan, karena teksnya disalin apa adanya; isi pesan penerimaan, templat nomor sertifikat, dan kabar untuk angkatan ini; isi ulang penempatan dan tautan Meet; lalu lewati lagi bagian 5 sampai program siap diterbitkan.

## 14. Program uji: membuat, mengisi, dan menghapus

Program uji coba dibuat dengan mencentang **Program uji coba (bisa dihapus bersih)** saat **Program baru**. Beri judul berawalan "[UJI]" supaya tidak tertukar. Salinan program uji ikut menjadi program uji, kecuali centangnya dilepas saat menyalin (bagian 13). Program uji ditandai "Uji" di daftar dan editor, dan tidak tampil di daftar program siapa pun selain admin; yang sudah mendaftar di sana tetap melihatnya di berandanya. Siapa pun yang memegang tautannya bisa membukanya dan mendaftar, jadi jangan bagikan tautannya, dan hapus programnya sebelum pendaftaran asli dibuka.

- **Isi data contoh** (langkah **Lanjutan**): menambah pendaftar, anggota, dan skor palsu tanpa akun, 1 sampai 300 sekaligus, supaya layar admin bisa dicoba. Data contoh tidak bisa dipakai untuk absen karena tidak punya akun. Koreksi, hadir manual, dan hadiah boleh dicoba pada data contoh; **Hitung ulang peringkat** tidak menghapus poin contohnya. Abstrak hanya bisa dikirim dari akun peserta sungguhan.
- Admin yang sedang masuk boleh absen sendiri di program uji (tanpa kelas) lewat tautan di kode QR, untuk mencoba alurnya. Tombol **Absen** di beranda tidak tersedia bagi admin karena admin tidak punya keanggotaan program. Seminar uji berbeda: semua orang harus terdaftar, juga admin. Daftarkan akunmu dulu seperti peserta (profil lengkap dan Foto Profil), terima pendaftarannya bila seleksinya manual, lalu pindai QR-nya dengan ponsel.
- **Hapus program** (langkah **Lanjutan**) menghapus program uji beserta semua datanya. Sebelum dihapus, jendela "Yang ikut terhapus" menampilkan hitungan pendaftar, keanggotaan, foto, materi, dan absen; untuk seminar hanya pendaftar beserta catatan hadirnya. Bila ada tryout yang terhubung, centang tryout yang ikut dihapus. Yang tidak dicentang dilepas dari program, dan kembali menjadi draf bila masih terbit dan belum ditutup, karena tryout tanpa program terbuka untuk semua akun. Pilih programnya lagi di tab Pengaturan sebelum menerbitkannya. Butir bank soal yang masih draf atau perlu revisi ikut terhapus, yang sudah diajukan atau disetujui dipertahankan. Ketik judul program untuk konfirmasi. Bila sambungan terputus sesudahnya, penghapusan mungkin tetap berjalan: tunggu sebentar, lalu lihat lagi di daftar program. Akun portal peserta uji tidak ikut terhapus.

## 15. Bank soal

Tentor menulis soal di menu **Soal saya** (**Soal baru**), menyimpannya sebagai **Simpan draf**, lalu **Ajukan**. Soal yang sudah diajukan tidak bisa diubah sampai admin selesai memeriksanya. Tentor hanya menulis untuk mapel slotnya dan hanya melihat soal buatannya sendiri.

Admin juga bisa menyumbang soal. Di menu **Bank soal**, tekan **Soal baru**, pilih **Mapel soal** (tidak bisa diubah setelah disimpan; sudah terisi bila tombolnya ditekan dari daftar satu mapel), isi soalnya, lalu tekan **Simpan draf** atau **Simpan dan setujui**. Soal buatan admin tidak terikat program dan tidak perlu diajukan. Draf boleh setengah jadi; buka draf itu untuk **Ubah isi**, **Setujui**, atau **Hapus soal**. Soal yang disetujui harus lengkap.

Isi soal ditulis dengan cara yang sama di bank soal dan di editor tryout. Tombol **Bantuan** di atas kolomnya menyebut semua format yang berlaku: tebal, miring, daftar, tabel, gambar, dan rumus. Tanda lain tampil apa adanya, jadi `2*3*4`, `> 5`, `- 5`, dan `(1)____` bisa ditulis langsung. Pratinjau di editor selebar ponsel: rumus yang panjang dan kalimat di dalam tabel terlipat sama seperti di ponsel peserta. Tabel yang kolomnya terlalu banyak mengecil supaya angkanya tidak terbelah, jadi pakai paling banyak lima kolom bila isinya angka ribuan.

Soal diperiksa dengan cara yang sama saat diajukan, disetujui, dan disimpan di editor tryout:

- Pilihan atau pernyataan yang kosong ditolak, dan pesannya menyebut letaknya, misalnya "Pilihan E masih kosong. Isi, atau hapus pilihan itu." Soal baru selalu punya lima pilihan, jadi hapus yang tidak dipakai.
- Dua pilihan yang isinya sama ditolak, misalnya "Pilihan A dan C isinya sama. Ubah salah satunya." Peserta yang memilih kembaran kunci akan dinilai salah. Huruf besar dibedakan, jadi soal ejaan tetap bisa dibuat.
- Kunci isian angka harus jelas artinya. "1.250" ditolak karena bisa berarti 1250 atau 1,25: tulis ribuan tanpa titik, atau desimal dengan koma. Di bawah kolom kunci tertulis bagaimana tiap baris terbaca. Cara portal membaca jawaban peserta ada di [portal.md](portal.md) bagian 6.
- **Toleransi** harus berupa angka 0 atau lebih, juga di draf. Isi 0 atau kosongkan bila jawabannya harus persis.
- Gambar dari situs lain ditolak, juga di draf dan di bacaan, dengan pesan "Ada gambar dari situs luar yang tidak akan tampil. Unggah gambarnya lewat tombol gambar." Simpan dulu gambarnya di perangkatmu, lalu tekan **Gambar**.
- Gambarnya harus JPEG, PNG, atau WebP. Foto dari kamera ponsel diperkecil otomatis. Bila gambarnya ditolak atau gagal diunggah, sebabnya tertulis di bawah tombol **Gambar**. Selama gambar masih diunggah, tombol simpannya menunggu, supaya soalnya tidak tersimpan tanpa gambar.
- Bacaan harus punya judul dan isi sebelum soalnya diajukan atau disetujui. Draf boleh belum lengkap.

Beberapa soal untuk satu bacaan tidak perlu mengulang bacaannya. Di **Soal saya**, buka soal yang sudah tersimpan lalu tekan **Soal lain dengan bacaan ini**: mapel, bacaan, dan kelompoknya terisi. Di editor tryout, **Simpan & tambah lagi** membuka soal baru dengan bacaan dan tipe yang sama; ganti bila perlu.

### 15.1 Melihat semua soal

Menu **Bank soal** menampilkan satu kartu per mapel, juga untuk mapel yang belum punya soal. Tiap kartu berisi jumlah soal per status, garis kemajuan soal yang sudah disetujui, dan kotak bernomor untuk setiap soal, termasuk draf. Ketuk satu nomor untuk membuka soalnya.

- Warna dan ikon kotak menunjukkan status: biru dengan pensil untuk draf, kuning dengan jam pasir untuk diajukan, merah untuk perlu revisi, dan hijau dengan centang untuk disetujui. Draf tentor yang belum diajukan memakai ikon orang; admin belum bisa menyetujuinya.
- Titik di dalam kotak berarti soal itu sudah dipakai di tryout. Tryout yang sudah dihapus tidak dihitung.
- Filter ada di atas kartu: status (**Semua status**, **Diajukan**, **Draf**, **Perlu revisi**, **Disetujui**) dan pemakaian (**Semua pemakaian**, **Belum dipakai**, **Sudah dipakai**), masing-masing dengan jumlah soalnya. Pilihan **Draf tentor** hanya muncul bila ada soalnya. Nomor yang tidak cocok dengan filter menjadi pudar, tetapi tetap bisa dibuka.
- Kolom **Cari teks soal atau penulis** mengganti kartu dengan daftar hasil dari semua mapel. Pencarian mengikuti filter yang sedang dipakai.

Nomor diurutkan menurut waktu soal dibuat dan tidak disimpan di soalnya. Bila sebuah soal dihapus, nomor soal sesudahnya di mapel itu maju satu. Jadi jangan memakai nomor sebagai rujukan tetap di catatan panitia.

Soal yang belum dipakai di tryout bisa dihapus dengan ikon **Hapus soal** di halaman tinjau, kecuali draf milik tentor. Soal yang ditulis tentor juga hilang dari **Soal saya** miliknya.

Bank soal memuat paling banyak 1000 soal yang terakhir diubah. Bila batas itu tercapai, halaman menampilkan peringatan karena nomor dan jumlahnya belum tentu lengkap.

### 15.2 Memeriksa soal

Halaman **Tinjau soal** menunjukkan soal seperti yang dilihat peserta, ditambah kunci dan pembahasannya. Di atasnya ada status, mapel, penulis, asal soal bila soal itu diimpor dari tryout tahun lalu (misalnya "Tryout 1 tahun lalu, nomor 5"), dan pemakaiannya.

Bagian "Dipakai di" menyebut setiap tryout yang memakai soal ini, beserta subtes, nomor, dan status tryoutnya. Ketuk satu baris untuk membuka soal itu di editor tryout. Bila belum ada, tertulis "Belum dipakai di tryout mana pun." Soal yang dikeluarkan dari tryout sebelum fitur ini ada bisa tetap bertitik; halamannya menulis "Pernah dipakai, tetapi sudah dikeluarkan dari tryoutnya." Bila daftar tryout gagal dimuat, halamannya mengatakan pemakaiannya belum diketahui; tekan **Coba lagi**.

Soal yang belum punya pembahasan diberi peringatan di bawahnya, tetapi tetap bisa disetujui.

Berpindah soal:

- Di layar lebar, semua nomor mapel itu ada di panel kiri, lengkap dengan pilihan **Mapel**, **Status**, dan **Pemakaian**. Di ponsel, ketuk letak soal di atas (misalnya "PU 5 dari 60") untuk membuka panel yang sama.
- Tombol **Sebelumnya** dan **Berikutnya** (di ponsel berupa panah), atau tombol panah kiri dan kanan di keyboard, membuka soal terdekat yang cocok dengan filter. Setelah soal terakhir satu mapel, soal berikutnya diambil dari mapel sesudahnya.
- Bila ada perubahan yang belum disimpan, halaman bertanya dulu sebelum berpindah. Tombol panah keyboard tidak berlaku selama mengubah isi.

Memutuskan:

- **Setujui**. Soal yang belum lolos pemeriksaan di atas tidak bisa disetujui.
- **Setujui & berikutnya**, untuk soal yang diajukan dan draf buatan admin: menyetujui soal ini lalu langsung membuka soal berikutnya yang masih menunggu keputusan dan cocok dengan filter, juga di mapel lain. Dari soal terakhir, urutannya kembali ke soal pertama yang masih menunggu. Bila tidak ada lagi, halaman kembali ke bank soal dengan pesan yang menyebut soalnya, misalnya "PU 13 disetujui. Tidak ada lagi soal yang menunggu." Sesaat setelah soal berganti, tombol ini belum menanggapi ketukan, supaya klik ganda tidak menyetujui soal yang belum dibaca.
- **Minta revisi**, untuk soal tentor yang diajukan atau sudah disetujui: tulis **Catatan revisi** (wajib) lalu **Kirim revisi**. Penulis membaca catatannya, juga setelah menyimpan perbaikannya sebagai draf, dan bisa mengajukan lagi. Soal buatan admin dan soal impor diperbaiki lewat **Ubah isi**.
- **Ubah isi**: admin bebas mengubah isi, termasuk menambah atau mengganti gambar, lalu menekan **Simpan perubahan**. Untuk draf buatan admin tombolnya **Simpan draf** dan **Simpan dan setujui**. Di layar lebar, formulir dan pratinjau tampil berdampingan. Bila soalnya sudah dipakai di tryout, salinannya tidak ikut berubah: buka tiap tryout di bagian "Dipakai di" dan betulkan juga di sana. Bila admin lain atau penulisnya menyimpan soal yang sama selagi kamu mengubahnya, tombol simpannya mati sampai kamu memilih **Muat versi terbaru** atau **Tetap pakai isianku**. Pilihan kedua mengganti simpanan mereka begitu kamu menyimpan. Tentor melihat pilihan yang sama di **Soal saya**. Bila soalnya dihapus selagi kamu mengubahnya, isianmu tetap terbaca supaya bisa disalin, tetapi tidak bisa disimpan.
- **Kembalikan ke diajukan** untuk soal yang sudah diputuskan.

Di ponsel hanya tombol utama dan ikon **Ubah isi** yang tampil; sisanya ada di menu **Tindakan lain**.

### 15.3 Menyalin soal ke tryout

Tryout harus sudah dibuat di menu **Tryout**.

1. Di **Bank soal**, ketuk nama mapel atau **Daftar** pada kartunya. Daftar soal mapel itu tampil urut nomor.
2. Centang soal yang sudah disetujui, atau tekan **Pilih yang disetujui** untuk mencentang semua yang sedang tampil sesudah filter dan pencarian. Filter **Belum dipakai** membantu menghindari soal yang pernah keluar. Centang tetap ada saat membuka mapel lain, jadi soal dari beberapa mapel bisa disalin sekaligus. **Kosongkan** menghapus semua centang.
3. Tekan **Salin ke tryout**, lalu pilih **Tryout tujuan**. Setiap pilihan menyebut status dan tanggal mulainya, supaya tryout berjudul sama bisa dibedakan; yang sudah ditutup ada paling bawah. **Subtes tujuan** tiap mapel terisi sendiri bila tryout punya subtes yang sama; ganti bila perlu, atau pilih **Jangan salin mapel ini**. Jendela itu menunjukkan isi subtes sebelum dan sesudah disalin terhadap targetnya, dan memperingatkan bila soal pernah dipakai di tryout lain atau tryoutnya sudah terbit. Di atas tombolnya tertulis berapa soal yang akan disalin dan berapa yang dilewati. Bila tidak ada yang akan disalin, tombolnya tidak bisa ditekan.
4. Tekan **Salin ke tryout** lagi. Hasilnya menyebut yang disalin dan yang dilewati beserta alasannya. Gambar disalin otomatis. Soal yang gambarnya gagal disalin dilewati dengan pesan "Gambar di soal ini tidak bisa disalin. Buka soalnya di bank soal, hapus gambarnya, lalu unggah lagi."; begitu juga soal lama yang gambarnya masih dari situs lain ("Gambar dari situs luar tidak tampil di portal. Unggah gambarnya."). Soal yang sudah ada di tryout itu juga dilewati, begitu pula soal isian angka lama yang kuncinya tidak terbaca atau bisa berarti dua angka, misalnya "1.250"; perbaiki kuncinya di bank soal, lalu salin lagi. Bila koneksi putus di tengah, pesan di atas tombol menyebut berapa yang sudah tersalin; tekan **Salin ke tryout** lagi, dan hanya sisanya yang dikirim.

Soal di tryout adalah salinan: mengubah soal di bank soal sesudahnya tidak mengubah salinan di tryout, dan sebaliknya.

### 15.4 Soal di dalam tryout

Buka tryout di menu **Tryout**, tab **Subtes & soal**, lalu pilih subtesnya. Di atas daftar soal ada kotak nomor semua soal subtes itu: tanda peringatan berarti soal belum punya pembahasan, dan titik berarti soal berasal dari bank soal. Ketuk nomor untuk membuka soalnya di editor.

- **Ambil dari bank soal** membuka nomor-nomor soal yang sudah disetujui dari mapel yang sama dengan subtes itu. Bawaannya hanya menampilkan soal yang belum pernah dipakai; matikan **Belum dipakai** untuk melihat semuanya. Ketuk nomor untuk memilih sekaligus melihat cuplikannya, termasuk nomor lain yang memakai bacaan yang sama. Tekan **Lihat soal lengkap** untuk membaca bacaan, pilihan jawaban, dan pembahasannya. Di atas tombol tertulis isi subtes sesudah pilihanmu disalin, termasuk bila melebihi target. Tekan **Lanjut**, lalu **Salin ke tryout**; **Kembali** di jendela itu membuka pilihanmu lagi. Soal yang sudah ada di tryout itu tidak ditawarkan lagi.
- Bila bank soal belum punya soal yang disetujui untuk subtes itu, atau nama subtesnya tidak sama dengan mapel mana pun, jendela itu tidak menampilkan nomor. Pilih sendiri **Mapel di bank soal** hanya bila soalnya memang untuk subtes ini; sebelum menyalin, portal mengingatkan bila mapelnya berbeda dari subtesnya.
- Di editor soal, **Sebelumnya**, **Berikutnya**, dan letak soal di atas (misalnya "Penalaran Umum, nomor 3 dari 35") membuka soal lain di subtes yang sama. **Simpan & berikutnya** menyimpan lalu membuka soal sesudahnya; di ponsel tombol itu ada di akhir formulir.
- Menghapus soal yang berasal dari bank soal juga menghapus catatan pemakaiannya, sehingga soal itu kembali terhitung belum dipakai bila tidak ada di tryout lain.

Mengubah soal di tryout yang sudah terbit berakibat ke peserta. Tab ini, editor soal, konfirmasi hapus, dan jendela salin mengingatkannya. Editor soal juga menyebut bila soalnya salinan dari bank soal; **Buka soal di bank** membuka aslinya.

- Soal tambahan tidak muncul bagi peserta yang sudah memulai subtesnya. Pada metode **Bobot kesulitan (cara lama)**, soal itu tetap dihitung di nilainya sebagai soal yang tidak dijawab benar. Pada metode **Estimasi skala UTBK (IRT)**, soal itu tidak dihitung untuk mereka, tetapi pratinjaunya menampilkan peringatan. Lengkapi soal sebelum tryout dibuka. Pada **Bobot kesulitan (cara lama)**, soal yang ditambahkan sesudah tryout ditutup dihitung tidak dijawab bagi semua peserta, sehingga nilainya bisa turun.
- Soal yang diubah baru terlihat oleh peserta yang sedang mengerjakan setelah halamannya dimuat ulang. Pilihan yang kamu tambahkan tampil paling akhir bagi mereka. Bila pilihan yang mereka jawab kamu hapus, soalnya kembali belum dijawab. Kunci baru dipakai untuk semua jawaban saat skor dihitung.
- Soal yang dihapus tidak ikut dinilai saat skor dihitung, termasuk bagi yang sudah menjawabnya. Peserta yang sedang mengerjakan masih melihatnya sampai halamannya dimuat ulang.
- Bila skor sudah dihitung, tekan **Hitung ulang skor** di tab **Hasil** supaya perubahan itu masuk ke nilai.
- Menambah subtes sesudah tryout dibuka, atau memindah subtes dan mengubah durasinya selama tryout berjalan, meminta konfirmasi yang menyebut akibatnya. Peserta yang sudah selesai harus membuka tryout lagi untuk mengerjakan subtes baru; yang tidak mengerjakannya dihitung 200 untuk subtes itu. Pada **Estimasi skala UTBK (IRT)**, bila yang mengerjakan subtes baru itu kurang dari 50 orang, skor rata-rata tidak tersedia untuk semua peserta. Durasi baru hanya berlaku bagi yang belum memulai subtesnya.
- Subtes hanya bisa dihapus setelah semua soalnya dihapus. Bacaan di dalamnya ikut dihapus, dan konfirmasinya menyebut jumlahnya.

Setelah tryout ditutup, **Rilis pembahasan** di tab **Hasil** membuka kunci dan pembahasan untuk peserta. Di halaman itu peserta melihat kotak nomor bertanda benar, salah, atau tidak dijawab, dan mengetuk nomor untuk langsung menuju pembahasannya. Bila waktu tutup dimajukan selagi ada yang mengerjakan, tunggu mereka selesai sebelum merilis, supaya kuncinya tidak beredar lebih dulu. Konfirmasi rilis menyebut jumlah mereka, dan mereka sendiri baru bisa membuka pembahasan setelah subtesnya selesai.

### 15.5 Menghitung dan menerbitkan skor tryout

Pilih metodenya di tab **Pengaturan** tryout, bagian **Metode skor**, sebelum tryout dibuka:

- **Estimasi skala UTBK (IRT)**: skor meniru cara penilaian UTBK, dengan rata-rata 500 dan rentang 200 sampai 1000. Skor tertinggi biasanya jauh di bawah 1000, juga untuk peserta yang benar semua. Ini bawaan untuk tryout dari templat UTBK. Skor diperiksa admin dulu sebelum terlihat peserta.
- **Bobot kesulitan (cara lama)**: skor 200 sampai 1000 yang langsung terlihat peserta begitu dihitung, tanpa pratinjau. Dialog **Hitung skor** menyebut berapa peserta yang langsung melihatnya.

Pada metode estimasi, urutannya seperti ini:

1. Peserta mengumpulkan subtes dan langsung melihat jumlah benar, salah, dan kosong bila **Tampilkan jumlah benar segera** menyala. Skornya belum ada.
2. Setelah tryout ditutup, buka tab **Hasil** dan tekan **Hitung skor**. Bila masih ada peserta yang mengerjakan, portal meminta menunggu.
3. Periksa pratinjau. Baca peringatannya lebih dulu, terutama yang merah. Peringatan pada sebuah soal berarti kuncinya perlu diperiksa, belum tentu salah.
4. Bila ada kunci yang salah, perbaiki soalnya di tab **Subtes & soal**, lalu tekan **Hitung ulang skor**.
5. Bila hasilnya masuk akal, tekan **Terbitkan skor**. Peserta baru melihat skor setelah langkah ini. Status merah meminta konfirmasi ketik.
6. Bila hasilnya meragukan, tekan **Tahan untuk developer** dan tulis apa yang terlihat aneh. Peserta tetap melihat bahwa skor sedang diproses. Setelah developer mengolahnya, pratinjau baru muncul di tab yang sama dan kamu yang menerbitkannya.

Yang perlu diketahui:

- Skor subtes butuh paling sedikit 50 peserta. Di bawah itu hanya ada jumlah benar, dan skor rata-rata tryout tidak dihitung. Dengan 100 peserta atau lebih, hasilnya lebih baik.
- Skor bergantung pada peserta tryout itu. Jangan membandingkan skor Tryout 1 dengan Tryout 2, dan jangan menyebutnya skor resmi SNPMB.
- **Tarik skor** menghapus skor dari halaman peserta, pada kedua metode; jumlah benar tetap ada. Poin hadiah dan kabar yang sudah dikirim tidak ikut berubah, jadi bagikan hadiah setelah skornya pasti.
- **Rilis pembahasan** terpisah dari skor. Keduanya boleh dilakukan pada waktu berbeda.
- Pada kedua metode, skor baru bisa dihitung setelah semua peserta selesai mengerjakan. Memajukan waktu tutup tidak memotong subtes yang sudah berjalan.
- Bila waktu tutup diperpanjang sesudah skor dihitung, skor tidak tampil selama tryout dibuka lagi. Setelah tryout ditutup, tekan **Hitung ulang skor**. Peserta yang memulai subtes lain kehilangan skor rata-ratanya sampai langkah itu.

## 16. Batas dan peringatan absen QR

Absen QR dirancang supaya sulit disalahgunakan, tetapi tidak bisa menutup semua celah. Sampaikan hal berikut kepada panitia dan fasilitator:

- Peserta yang sedang hadir selalu bisa meneruskan tangkapan layar atau membacakan kode kepada temannya selama kodenya masih berlaku. Ini tidak bisa dicegah sepenuhnya.
- Yang dilakukan sistem: kode berganti tiap 60 detik (bawaan) dan hanya berlaku sekitar 1 sampai 2 menit sejak tampil; kode tiap pembukaan berbeda dan tidak bisa dipakai di pertemuan lain; setelah 5 kali salah kode 6 digit berturut-turut, peserta dikunci 5 menit, dan paling banyak 15 tebakan per pembukaan; hanya peserta diterima berkelas yang bisa absen. Salah memindai QR (token) tidak dihitung sebagai tebakan.
- Yang bisa dilakukan panitia: **Putar ulang kode**, **Tutup absen**, **Tambah hadir manual**, **Hapus hadir**, dan memeriksa waktu absen di berkas **Unduh CSV kehadiran** untuk mencari yang janggal.
- Peserta yang belum masuk diminta masuk dulu, lalu otomatis kembali ke halaman absen. Minta peserta membuka portal dan masuk sebelum kelas dimulai.
- Browser di dalam aplikasi lain (misalnya Instagram, TikTok, atau WhatsApp) sering menolak masuk dengan Google. Bila itu terjadi, salin tautan halaman lalu buka di Chrome atau Safari. Portal tidak punya pemindai kamera di dalam aplikasi: pakai kamera ponsel bawaan.
- Peserta yang mengikuti Meet dari ponsel yang sama tidak bisa memindai layar yang sama. Mereka memakai tombol **Absen** di berandanya dan mengetik kode 6 digit yang dibacakan atau ditampilkan di Meet.

## 17. Pemecahan masalah umum

### Peserta tidak bisa absen

Lihat pesan yang tampil di layar peserta:

| Pesan | Penyebab dan tindakan |
|---|---|
| Absen belum dibuka atau sudah ditutup. | Fasilitator belum membuka, sudah menutup, atau waktu absen sudah habis. Buka lewat **Buka absen** atau **Buka absen lagi**. |
| Kode tidak valid atau sudah kedaluwarsa. | Kode sudah berganti, tangkapan layar lama (lebih dari 2 menit), atau salah ketik. Pindai atau ketik kode yang sedang tampil. |
| Terlalu banyak percobaan. Coba lagi dalam N menit. | Kunci sementara 5 menit setelah 5 kali salah. Tunggu, atau reset lewat **Reset kunci percobaan** di langkah **Pemantauan**. Sesudah direset atau kodenya diputar ulang, peserta bisa langsung mengirim lagi. |
| Terlalu banyak percobaan. Minta fasilitator membuka ulang absen. | Kunci menetap. Fasilitator menekan **Putar ulang kode**, atau admin reset di langkah **Pemantauan**. |
| Hanya peserta program ini yang bisa absen. | Akun bukan peserta yang diterima di program ini: belum mendaftar, ditolak, terdaftar di program lain, atau tentor atau fasilitator. Yang masih menunggu membaca "Pendaftaranmu belum diterima". |
| Kelasmu belum ditentukan panitia. | Peserta sudah diterima tetapi belum punya kelas. Atur kelas di langkah **Pendaftar** (**Bagi kelas otomatis** atau **Simpan kelas**). |
| Program ini sudah tidak aktif. | Program sudah selesai atau melewati tanggal berakhir. |
| Verifikasi email kamu terlebih dahulu. | Email akun belum diverifikasi. Peserta membuka tautan di email verifikasi. |
| Kamu belum terdaftar di seminar ini. | Absen seminar: akun belum mendaftar. Selama absen dibuka, peserta menekan **Daftar di tempat** (bagian 9.6). |
| Pendaftaranmu belum diterima | Pendaftar masih menunggu. Terima di langkah **Pendaftar** (bimbel: atur juga kelasnya), lalu minta peserta absen lagi. Untuk seminar bisa juga lewat **Tandai hadir** di langkah **Absen**. |
| Akun admin tidak bisa absen | Absen seminar: panitia memindai kodenya dengan akun admin. Tidak ada yang salah dengan seminarnya; peserta tetap bisa absen. |

Bila peserta tidak bisa masuk: periksa apakah ia membuka dari browser di dalam aplikasi lain (bagian 16), belum melengkapi profil, atau memakai cara masuk yang lain dari saat mendaftar (Google atau email dan kata sandi). Layar absen mencoba kirim ulang sampai 3 kali bila jaringan terganggu.

### Tombol Meet tidak aktif

Tombol **Buka Google Meet** (atau **Buka Zoom**) punya keterangan di bawahnya:

- "Tombol aktif 15 menit sebelum kelas dimulai." Belum waktunya.
- "Kelas ini sudah selesai." Jadwalnya sudah lewat.
- "Tautan belum dipasang fasilitator." Minta fasilitator menekan **Pasang Meet**, atau pasang sendiri dari halaman pertemuannya (bagian 9).
- "Tautan Meet tidak valid. Hubungi fasilitator." Tautan bukan dari meet.google.com atau zoom.us. Fasilitator memasang ulang.
- Tombol tidak muncul sama sekali: akun bukan anggota yang diterima di program itu, atau pertemuannya belum berjadwal.

### Berkas materi atau sertifikat tidak terbuka

Berkas dibuka di tab baru, dan browser bisa menahannya, terutama Safari di iPhone. Minta orangnya menekan **Buka lagi** di pesan "Berkas dibuka di tab baru. Bila tidak terbuka, tekan Buka lagi." Bila tetap tidak terbuka, izinkan pop-up untuk alamat portal di pengaturan browsernya.

### Pendaftaran tidak terbuka

- Program masih Draf: peserta melihat "Program tidak ditemukan." Terbitkan di langkah **Lanjutan**.
- Periksa **Buka** dan **Tutup** untuk perannya di langkah **Pendaftaran** (waktu WIB). Pendaftaran tentor dan fasilitator tertutup selama kedua waktunya kosong. Pesannya "Pendaftaran peserta belum dibuka." atau "Pendaftaran peserta sudah ditutup.", dengan nama peran yang sesuai.
- Program sudah melewati tanggal berakhir: pendaftaran ditutup walau jendela peran masih terbuka.
- Pendaftar masih terdaftar di bimbel lain yang berjalan: formulirnya diganti pesan "Kamu masih terdaftar di <judul>" dengan tombol **Buka Data saya**. Mereka perlu keluar dari program itu dulu, atau admin menghapus pendaftarannya. Pendaftaran seminar tidak dihitung.
- Pendaftar sudah pernah ditolak di program ini: "Pendaftaranmu di program ini tidak diterima." Lihat bagian 6.
- Status di profil pendaftar tidak termasuk yang diterima ("Status pendidikan di profilmu tidak diterima untuk pendaftaran ini."), atau belum ada status yang dicentang di tab perannya (pendaftar melihat "belum dibuka"). Periksa **Status yang boleh mendaftar** (bagian 4.1), atau minta pendaftar memperbaiki statusnya di **Profil**.
- Profil belum lengkap ("Lengkapi profil terlebih dahulu."), Foto Profil belum ada ("Foto profil belum ada. Unggah di halaman Profil lebih dulu."), atau persetujuan kebijakan privasi terbaru belum dicentang. Minta pendaftar membuka **Profil**, melengkapinya, lalu mengirim ulang.

### Kuota penuh

Pendaftar baru melihat "Kuota pendaftaran sudah penuh." Yang sudah terdaftar tetap bisa memakai **Ubah data** dan **Batalkan pendaftaran**. Kuota menghitung yang menunggu dan yang diterima. Naikkan kuota di langkah **Pendaftaran** lalu **Simpan**, atau tolak pendaftar yang tidak jadi. Program dengan seleksi **Otomatis** berhenti menerima otomatis saat kuota habis. Saat menerima kembali pendaftar yang pernah ditolak, sistem menolak dengan "Kuota penuh; naikkan kuota dulu." bila kuota habis.

### Foto Profil gagal diunggah

Data profil dan foto dikirim terpisah. Bila koneksi putus di tengah, portal mengirim ulang foto sampai 3 kali. Bila tetap gagal, di bawah foto muncul pesan "Data profil sudah tersimpan, tetapi foto belum terkirim." dan tombol **Kirim ulang foto**. Minta pendaftar ganti jaringan (Wi-Fi atau data seluler) lalu menekan tombol itu. Tidak perlu membuat akun dengan email lain.

Bila koneksinya sangat lambat, di atas tombol simpan tampil "Koneksi lambat atau terputus. Profilmu tersimpan sendiri begitu tersambung. Jangan tutup tab ini." Minta pendaftar membiarkan tab itu terbuka: data dan fotonya terkirim sendiri. Bila tabnya sempat dimuat ulang sebelum tersimpan, isiannya kembali, tetapi fotonya perlu dipilih lagi.

Untuk melacak kasusnya, pengelola proyek Google Cloud bisa membuka catatan 30 hari terakhir:

```sh
gcloud logging read 'resource.labels.service_name="ambilfoto" AND jsonPayload.message="Unggah foto profil gagal di browser."' \
  --project=kertas-kosong --freshness=30d \
  --format='table(timestamp,jsonPayload.uid,jsonPayload.tahap,jsonPayload.kode,jsonPayload.ukuran,jsonPayload.percobaan,jsonPayload.lamaMs,jsonPayload.tundaMs)'
```

- `uid`: cocokkan dengan akunnya di Firebase Console, menu Authentication.
- `tahap`: `pilih` (berkas tidak bisa dipakai), `potong` (foto gagal diolah browser), atau `kirim` (tidak sampai atau ditolak server).
- `kode` pada tahap `kirim`: `unavailable` atau `deadline-exceeded` berarti koneksi. Pada tahap `pilih`: `format` berarti bukan JPEG, PNG, atau WebP; `terlalu-besar` berarti di atas 20 MB.
- `tundaMs`: jeda dari kegagalan sampai laporannya terkirim, dalam milidetik. Kurangkan dari `timestamp` untuk waktu kejadiannya.

### Koneksi lambat atau putus

| Pesan | Arti dan tindakan |
|---|---|
| Belum tersambung ke server. Periksa koneksi internetmu. Halaman ini lanjut sendiri setelah tersambung. | Halaman belum termuat sesudah 10 detik. Periksa Wi-Fi atau data seluler. Halaman tidak perlu dimuat ulang. |
| Server belum menjawab. Masih menunggu... | Jawaban server lebih lama dari 15 detik. Tunggu sampai pesan itu hilang; jangan menutup tab. |
| Server tidak dapat dihubungi. Periksa koneksi lalu coba lagi. | Portal berhenti menunggu. Server mungkin sudah mengerjakannya, jadi lihat dulu hasilnya di layar sebelum mengulang. |
| Kode baru belum bisa diambil. (di layar QR) | QR dan kode di layar tetap berganti dan bisa dipakai sampai pukul yang disebut, jadi peserta masih bisa absen. Kode 6 digit yang dicatat atau ditempel di chat tetap hanya berlaku 1 sampai 2 menit. Periksa Wi-Fi laptopnya; portal mencoba lagi sendiri. Selama itu daftar hadirnya mungkin belum terbaru. |
| Kode belum bisa dimuat. (di layar QR) | Tidak ada kode yang masih berlaku: yang tadi tampil sudah habis, atau kode pertamanya belum sempat diambil. Sambungkan lagi internetnya, lalu tekan **Coba lagi**. Bila Wi-Fi-nya belum pulih, buka layar QR yang sama di perangkat lain, misalnya ponsel dengan data seluler: kodenya sama. |
| Koneksi terputus. Perubahan ini terkirim sendiri setelah tersambung lagi. Jangan simpan ulang dan jangan tutup tab ini. | Biarkan tab terbuka sampai muncul "Perubahan yang tadi tertunda sudah tersimpan." Browser bertanya dulu bila tabnya ditutup sebelum itu. Bila yang muncul "Perubahan yang tadi tertunda ditolak server.", buka lagi layarnya, periksa isinya, lalu simpan ulang. |
| Koneksi terputus. Soal ini terkirim sendiri begitu tersambung lagi. Jangan tutup tab ini. (di formulir soal, bacaan, materi, dan alumni) | Formulirnya terkunci supaya tidak tersimpan dua kali. Biarkan tab terbuka; membuka halaman lain di portal boleh. Kuncinya lepas sendiri begitu server menjawab. |
| Koneksi terputus. Perubahan ini terkirim sendiri begitu tersambung lagi. Jangan tutup tab ini. (di dialog tautan Meet; di dialog rekaman: "Rekaman dan catatan ini") | Dialognya boleh ditutup dengan **Tutup**; perubahannya tetap terkirim selama tabnya terbuka. Hasilnya dikabarkan begitu server menjawab. |
| Unggahan belum bergerak. Periksa koneksimu. (saat mengunggah materi) | Berkasnya tidak maju selama 15 detik. Sambungkan lagi internetnya dan unggahan lanjut sendiri, atau tekan **Batalkan unggahan**. |
| Penghapusan berkas belum selesai. Periksa koneksi, lalu tekan Hapus lagi. (materi; di menu Alumni: "Penghapusan foto belum selesai.") | Barisnya masih ada, tetapi berkasnya bisa saja tetap terhapus begitu tersambung lagi. Tekan **Hapus** lagi sesudah tersambung untuk menyelesaikannya. Bila batal menghapus, periksa dulu berkas atau fotonya; bila sudah tidak bisa dibuka, unggah lagi. |

### Lain-lain

- "Data sudah diubah orang lain. Muat ulang.": tekan **Muat ulang** di editor.
- Tombol **Simpan penempatan** mati: masih ada peringatan keras di langkah **Penempatan**, atau ada sel yang juga diubah orang lain dan belum kamu pilih isinya.
- Tombol **Buat pertemuan** mati: simpan struktur dulu dan pastikan kelas, mapel, dan fase terisi.
- Tombol **Tandai selesai** mati: program belum melewati fase terakhir. Cara menutup lebih awal ada di bagian 11.1.
- "... paling banyak N karakter (satu emoji bisa dihitung dua atau lebih).": teksnya melewati batas server walau penghitung di bawah isiannya belum penuh. Persingkat teksnya atau kurangi emojinya.
- "Data yang dikirim tidak dikenali server. Muat ulang halaman, lalu coba lagi.": tabnya masih memakai portal versi lama. Salin dulu isian yang panjang, lalu muat ulang.
- "Versi baru portal tersedia. Simpan dulu isianmu, lalu muat ulang.": portal baru saja diperbarui selagi tabnya terbuka. Simpan yang sedang diisi, lalu tekan **Muat ulang**. **Nanti** menundanya 3 jam. Peserta tidak melihatnya selagi mengerjakan subtes atau absen.
- "Bagian ini belum bisa dimuat. Periksa koneksi, lalu coba lagi. Kalau tetap gagal, muat ulang halaman ini.": pembaca teks berformat dan rumus belum terunduh. Isinya tidak hilang. Tekan **Coba lagi** sesudah tersambung, atau **Muat ulang** bila tabnya sudah terbuka sejak lama.
- Nama di peringkat belum sesuai pengaturan: tekan **Hitung ulang peringkat**.
- Akun yang dicari tidak ada di menu **Pengguna**: orangnya belum memverifikasi email atau belum melengkapi profil (bagian 22).

## 18. Kontak dan eskalasi

1. Masalah operasional harian (pendaftar, jadwal, tautan, absen): panitia program lebih dulu, memakai panduan ini.
2. Masalah yang tidak terpecahkan: kirim laporan ke pemilik portal atau pengembang dengan format di bagian akhir [uji-coba-desember.md](uji-coba-desember.md) (judul, langkah, harapan, kenyataan, perangkat, jam, tangkapan layar tanpa data pribadi). Sebutkan program, pertemuan, jam kejadian (WIB), dan pesan galat yang tampil.
3. Permintaan peserta atau wali (salinan data, koreksi, penghapusan, penurunan rekaman, atau penarikan izin foto), atau alumni dan konselor jurusan yang ingin datanya di Konsultasi Jurusan diubah atau dihapus: terima lewat email komunitas yang tercantum di halaman Kontak website (diatur di `apps/web/src/config/site.ts`), catat program dan pertemuannya, lalu tindak lanjuti dengan bagian 11 dan 12. Satu pengurus yang ditunjuk mengecek email ini setiap hari, karena kebijakan privasi di halaman `/privasi` menjanjikan tindak lanjut paling lambat 3 × 24 jam setelah email diterima. Bila izin foto ditarik, turunkan unggahan di media sosial komunitas dalam batas waktu yang sama.
4. Dugaan kebocoran data atau penyalahgunaan akun: hentikan dulu aksesnya (**Tutup absen**, **Turunkan rekaman**, atau kembalikan pendaftar ke menunggu), lalu segera hubungi pemilik portal.

## 19. Konsultasi Jurusan

Konsultasi Jurusan adalah daftar alumni dan konselor jurusan yang bisa dihubungi peserta lewat WhatsApp, email, Instagram, atau TikTok. Daftarnya satu untuk semua program: isi sekali di menu **Alumni**, lalu nyalakan per program bimbel atau seminar.

Sebelum mengisi, minta izin orangnya lebih dulu. Foto, nama, kampus, fakultas, jurusan, program studi, label, dan kontak yang diisi (WhatsApp, email, Instagram, TikTok) akan dilihat anggota bimbel dan peserta seminar yang programnya menyalakan Konsultasi Jurusan, sebagian di bawah 18 tahun. Portal mewajibkan centang persetujuan saat menambah orang dan mencatat tanggalnya.

Menambah atau mengubah:

1. Buka menu **Alumni**, lalu tekan **Tambah alumni**.
2. Isi **Nama**, **Kampus**, dan **Jurusan** (wajib), serta **Fakultas**, **Program studi**, dan **Label** bila ada. Di bagian **Kontak (tidak wajib)** isi kontak yang boleh dibagikan: **Nomor WhatsApp**, **Email**, **Username Instagram**, dan **Username TikTok** (boleh ditulis dengan `@` atau ditempel tautan profilnya). Semua kontak boleh kosong; tiap kontak yang terisi menjadi tombol di kartu peserta. Label misalnya "Alumni Bimbel Ayo Kuliah 2024". Tulis nama kampus lengkap, misalnya Institut Teknologi Bandung; peserta tetap menemukannya dengan mengetik ITB. Saat mengetik kampus atau jurusan, pilih ejaan yang sudah muncul di saran supaya filter di halaman peserta tetap rapi.
3. Pilih foto bila ada, lalu atur potongannya di dialog **Potong foto** (seret fotonya; perbesar dengan penggeser atau tombol **Perkecil** dan **Perbesar**) dan tekan **Pakai foto**. Foto disimpan persegi, paling besar 1080 x 1080. **Lihat contoh foto** menunjukkan foto yang pas: wajah jelas, gaya bebas, tidak terlalu dekat.
4. Nyalakan **Konselor jurusan** untuk orang yang tampil di bagian atas. Konselor tidak diulang di daftar alumni di bawahnya.
5. Centang persetujuan, lalu simpan. Bila ada yang belum benar, formulirnya menggulir ke isian pertama yang perlu diperbaiki.

Menyalakan untuk program: centang **Aktifkan Konsultasi Jurusan** saat membuat program bimbel, atau di langkah **Info**, bagian **Fitur tambahan**, lalu **Simpan**. Peserta, tentor, dan fasilitator yang sudah diterima lalu melihat kartu **Konsultasi Jurusan** di beranda (dan menu **Konsultasi** di layar lebar). Untuk seminar, centang yang sama di langkah **Info** seminar: peserta seminar yang pendaftarannya **Diterima** melihat tombol **Konsultasi Jurusan** di kartu **Seminar** di berandanya. Pendaftar yang masih menunggu atau ditolak tidak bisa membukanya; yang menunggu membaca bahwa pendaftarannya di seminar itu masih ditinjau panitia. Mematikan centangnya langsung menutup halaman itu.

Halaman itu tetap terbuka setelah program selesai selama centangnya menyala. Centangnya tetap bisa diubah di langkah **Info** program yang sudah selesai; perubahannya langsung tersimpan.

Di halaman peserta, tombol **Chat WhatsApp** membuka WhatsApp dengan pesan pembuka yang menyebut nama (tanpa gelar di depannya), program, jurusan, dan kampus; peserta bisa mengubahnya sebelum mengirim. Nomor tidak ditampilkan sebagai teks.

Menghapus: tekan **Hapus** di baris orangnya. Lakukan paling lambat 3 × 24 jam setelah orang itu meminta datanya dihapus (bagian 18). Daftar memuat paling banyak 300 orang.

## 20. Kabar dan formulir

Kabar adalah pengumuman di portal. Anggota melihatnya di ikon lonceng di bilah atas (dengan jumlah kabar baru), di kartu **Kabar terbaru** di beranda (paling banyak tiga kabar terbaru, dengan tombol **Lihat semua kabar**), dan di halaman **Kabar**. Kabar bisa muncul sebagai popup dan bisa berisi formulir, misalnya pendataan status SNBP beserta buktinya. Portal tetap tidak mengirim email atau WhatsApp; kabar hanya terlihat saat anggota membuka portal.

Ada dua macam kabar:

- Kabar program dibuat di langkah **Kabar** editor program (bimbel dan seminar), juga setelah program ditandai selesai: kabar dan formulir tetap bisa dibuat, diterbitkan, dan ditarik. Kabar ini untuk anggota diterima program itu, bisa difilter per peran dan kelas, dan bisa berupa **Info** atau **Formulir**.
- Kabar umum dibuat di menu **Kabar** admin (di ponsel: **Lainnya**, lalu **Kabar**). Kabar ini tampil untuk semua akun portal yang sudah berprofil, misalnya jadwal libur atau pemeliharaan. Kabar umum hanya berupa info, tanpa sasaran dan tanpa formulir.

Membuat kabar:

1. Tekan **Buat kabar**.
2. Isi **Judul** (3 sampai 120 karakter) dan **Isi kabar** (Markdown, paling banyak 5000 karakter). Di kabar program bimbel, **Sisipkan peringkat tryout** menyisipkan tabel nilai tertinggi sebuah tryout program ini: pilih **Tryout** dan **Jumlah teratas**, lalu tekan **Sisipkan**. Tabelnya diawali baris judul tryoutnya. Nama di tabel ditulis singkat, dan hanya sesi yang sudah berskor yang masuk. Peserta yang skornya sama persis berbagi nomor peringkat, dan yang seri di batas jumlahnya ikut masuk. Semua anggota program yang diterima bisa membaca tabel itu, dan isinya tidak ikut hilang saat akun peserta dihapus. Bila peserta meminta namanya dihapus, ubah isi kabarnya. Hitung dan terbitkan skor tryout dulu di halaman **Hasil** tryout.
3. Di bagian **Tampil**, pilih **Info** atau **Formulir**, nyalakan **Tampilkan sebagai popup** bila perlu, lalu atur **Mulai** dan **Selesai** (WIB). Kabar baru mulai saat dibuat. Tanpa waktu selesai, kabar tampil terus dan formulir tetap dibuka. Kabar yang waktu selesainya sudah lewat bertanda **Berakhir** di daftar: popup dan formulirnya berhenti dan lonceng tidak menghitungnya lagi, tetapi kabarnya tetap bisa dibaca di halaman **Kabar**. Untuk menyembunyikannya, tekan **Tarik**. Ubah atau hapus waktu selesai itu dulu sebelum menerbitkannya lagi.
4. Di bagian **Sasaran**, centang peran dan kelas. Tanpa centang, kabar berlaku untuk semua anggota diterima. Filter kelas hanya berlaku untuk peserta. Kelas yang sudah dihapus dari program bertanda "(sudah dihapus)"; lepas centangnya dan pilih sasaran lagi sebelum menyimpan. Program seminar tidak punya pilihan ini: kabarnya selalu untuk semua peserta yang diterima. Sasaran mengatur siapa yang melihat kabar di halaman **Kabar**, lonceng, popup, dan formulir. Namun semua anggota diterima program secara teknis tetap bisa membaca setiap kabar yang sudah terbit, jadi jangan menulis hal rahasia untuk sebagian orang saja.
5. Untuk formulir, susun pertanyaannya di bagian **Formulir** (lihat di bawah).
6. Tekan **Simpan**. Kabar tersimpan sebagai draf dan belum terlihat anggota.
7. Tekan **Terbitkan**. Bila ada perubahan yang belum disimpan, perubahan disimpan dulu.

Popup info muncul sekali sampai anggota menekan **Mengerti**, dan muncul sekali lagi bila kabarnya ditarik lalu diterbitkan lagi. Popup formulir muncul setiap anggota membuka portal sampai formulirnya diisi; anggota bisa menekan **Nanti** untuk menundanya selama sesi itu. Popup hanya muncul di halaman anggota seperti beranda, jadwal, perpustakaan, peringkat, daftar program, dan halaman **Kabar**. Popup tidak muncul saat anggota mengerjakan tryout, mengisi formulir pendaftaran, atau absen, di halaman admin, dan di layar QR. Bila ada beberapa popup, popup tampil satu per satu, yang mulai paling awal lebih dulu. **Lewati semua** menunda yang sedang antre selama sesi itu; popup yang kamu terbitkan sesudahnya tetap muncul.

Menyusun formulir:

- **Tambah pilihan** membuat pertanyaan pilihan dengan opsi Ya dan Tidak. Ubah label opsinya, **Tambah opsi** (2 sampai 10 opsi), atau kembalikan ke **Pakai Ya/Tidak**. Nyalakan **Boleh pilih lebih dari satu** untuk pilihan ganda.
- **Tambah skala 1-5** membuat pertanyaan penilaian pilihan tunggal dengan lima opsi, dari "1 - Sangat kurang" sampai "5 - Sangat baik". Pertanyaan pilihan yang sudah ada bisa diubah menjadi skala dengan **Pakai skala 1-5** (pilihan ganda ikut dimatikan). Label opsinya boleh diubah; rata-rata di hasil tetap dihitung menurut urutan opsi 1 sampai 5. Bila opsi skala ditambah atau dihapus, pertanyaan itu dianggap pilihan biasa dan hasilnya tanpa rata-rata. Di layar anggota skala tampil sebagai satu baris angka 1 sampai 5 dengan label opsi pertama dan terakhir di ujungnya; label yang dipilih muncul di bawahnya.
- **Tambah teks** membuat isian teks. **Batas karakter jawaban** bawaannya 300, paling banyak 2000.
- **Tambah unggah berkas** meminta PDF atau gambar (JPG, PNG, atau WebP). PDF paling besar 2 MB; foto diperkecil sendiri di perangkat anggota sebelum dikirim, jadi foto langsung dari kamera ponsel bisa dipakai.
- Paling banyak 20 pertanyaan dan 2 unggah berkas per formulir. Nyalakan **Wajib diisi** untuk pertanyaan yang harus dijawab.
- Pertanyaan bisa diciutkan menjadi satu baris (nomor, jenis, dan teks pertanyaan) dengan tombol panah di kiri judulnya. **Ciutkan semua** dan **Buka semua** berlaku untuk semua pertanyaan. Isian yang diciutkan tidak hilang.
- **Tampilkan pertanyaan ini** membuat pertanyaan hanya muncul bila pertanyaan pilihan sebelumnya dijawab dengan opsi tertentu, misalnya bukti kelulusan hanya bila status SNBP dijawab "Ya". Bila pertanyaan yang dirujuk dihapus, dipindah ke bawah, atau diganti jenisnya, syaratnya ditandai merah dengan tulisan "Syarat lama tidak berlaku lagi", dan kabar baru bisa disimpan setelah syarat itu dibetulkan.
- Bila **Simpan** ditolak, isian yang salah ditandai dan layar bergulir ke sana. Pertanyaan yang diciutkan dibuka sendiri.

Survei dengan templat: di kabar baru, atau kabar yang belum dijawab, tekan **Pakai templat survei** lalu pilih templatnya. Templat mengisi judul, isi, jenis **Formulir**, popup, sasaran, dan pertanyaan, lalu menyalakan **Wajib diisi sebelum sertifikat dibuka**. Judul, isi, sasaran, dan pertanyaan yang sudah ditulis diganti. Semuanya masih bisa diubah sebelum menekan **Simpan**, dan kabar tetap draf sampai diterbitkan. Templat yang tersedia mengikuti jenis program:

- **Survei peserta bimbel** (program bimbel, sasaran peserta): penilaian skala 1-5 untuk pengalaman keseluruhan, kejelasan materi, cara tentor menjelaskan, bantuan fasilitator, jadwal dan durasi kelas, manfaat tryout, dan kemudahan portal; kesediaan merekomendasikan ke teman (Ya, Mungkin, Tidak); lalu hal yang paling membantu dan saran perbaikan (teks, tidak wajib).
- **Survei tim pengajar bimbel** (program bimbel, sasaran tentor dan fasilitator): penilaian skala 1-5 untuk pengalaman keseluruhan, koordinasi dengan panitia, kejelasan jadwal dan pembagian tugas, dukungan materi dan fasilitas, dan beban kerja; kesediaan bergabung lagi (Ya, Mungkin, Tidak); lalu saran untuk panitia.
- **Survei seminar** (program seminar, sasaran peserta): penilaian skala 1-5 untuk pengalaman keseluruhan, relevansi materi, cara pembicara menyampaikan, durasi dan waktu acara, dan kelancaran teknis; kesediaan merekomendasikan; lalu saran atau topik untuk seminar berikutnya.

Semua penilaian dan pertanyaan Ya/Mungkin/Tidak di templat wajib diisi; isian teks tidak wajib. Kalimat penutup isi templat menyebut bahwa sertifikat bisa dibuka setelah survei diisi; hapus kalimat itu bila syarat sertifikat dimatikan. Teks templat ada di `apps/portal/lib/halaman/bimbel/admin/kabar/templat_survei.dart` supaya mudah direvisi.

Syarat sertifikat: untuk kabar formulir program, bagian **Formulir** punya pilihan **Wajib diisi sebelum sertifikat dibuka**. Bila dinyalakan, anggota sasaran baru bisa membuka sertifikat program setelah mengisi formulir ini, selama kabarnya terbit. Bawaannya mati untuk kabar baru dan menyala untuk templat survei. Di program seminar, formulir ini hanya untuk peserta yang sudah tercatat hadir, karena hanya mereka yang bisa menerima sertifikat: peserta lain tidak melihatnya dan tidak masuk daftar **Belum mengisi**. Jadi catat dulu kehadirannya; surveinya muncul sendiri begitu hadirnya tercatat. Kosongkan **Selesai** untuk formulir ini, karena orang yang belum mengisinya sampai waktu itu tidak bisa membuka sertifikatnya sampai waktunya diperpanjang. Terbitkan surveinya sebelum sertifikat bisa dibuka: orang yang sudah membuka sertifikatnya tidak diminta mengisi. Daftar kabar menandai formulir seperti ini dengan "Syarat sertifikat", dan di seminar menulis penerimanya "Peserta yang hadir". Pengaturan ini terkunci setelah formulir dijawab, sama seperti jenis dan waktu mulai.

Anggota mengisi formulir dari popup atau dari tombol **Isi formulir** di halaman **Kabar**, lalu menekan **Kirim jawaban**. Selama formulir dibuka, anggota bisa menekan **Ubah jawaban**; berkas yang sudah diunggah tetap tersimpan bila tidak diganti. Berkas pengganti disimpan sebagai berkas baru, dan berkas lama baru dihapus setelah jawaban baru tersimpan, jadi berkas tidak hilang walau pengiriman gagal di tengah jalan. Bila admin menyimpan, menarik, atau menerbitkan ulang kabar tepat saat anggota mengirim, anggota mendapat pesan "Formulir baru saja diubah. Kirim ulang jawabanmu." Pertanyaan di layarnya ikut diperbarui dan isian yang masih cocok tetap ada; anggota cukup memeriksa lalu mengirim lagi. Kabar yang ditarik selagi formulirnya terbuka di layar anggota tertulis "Formulir ini sudah ditutup." dan tidak bisa dikirim. Bila anggota mengisi formulir yang sama di dua perangkat, yang belum disentuh menampilkan jawaban yang tersimpan, dan yang sudah ditulisi memberi tahu bahwa kirimannya akan menggantikan jawaban itu.

Sesudah formulir dijawab, jenis kabar, waktu mulai, syarat sertifikat, dan pertanyaan lama terkunci. Teks pertanyaan, keterangan, dan label opsi masih bisa diubah. Pertanyaan baru hanya bisa ditambahkan di akhir dan tidak boleh wajib. Sasaran hanya bisa diperluas. Mengubah kabar yang sudah terbit meminta konfirmasi karena perubahannya langsung terlihat anggota, tetapi yang sudah membacanya tidak diberi tahu lagi.

Bila admin lain mengubah kabar yang sama selagi editornya terbuka, isian yang belum kamu sentuh diganti sendiri dengan versi terbarunya. Bila sudah kamu ubah, isianmu tetap dan muncul tombol **Muat versi terbaru**; menekan **Simpan** bertanya dulu sebelum menimpa perubahannya. Bila kabarnya dihapus admin lain, layar mengatakannya, dan **Simpan** membuatnya lagi sebagai draf.

Melihat hasil: buka kabarnya lalu pilih tab **Hasil** (berisi jumlah jawaban). Tab **Isian** kembali ke formulir tanpa membuang perubahan yang belum disimpan. **Ringkasan pilihan** di atas tabel menghitung jawaban per opsi (jumlah dan persen) untuk setiap pertanyaan pilihan, dan untuk pertanyaan skala 1-5 juga rata-ratanya, misalnya "Rata-rata 4,3 dari 5 (27 jawaban)". Untuk pertanyaan yang boleh dijawab lebih dari satu, persennya dihitung dari jumlah orang yang menjawab, jadi totalnya bisa lebih dari 100%. Teks dan berkas hanya tampil di tabel. Tabel menampilkan jawaban per anggota beserta peran, kelas (bila ada), dan waktu kirim; jawaban yang sangat panjang dibuka dengan **Baca lengkap**. **Lihat berkas** membuka berkas jawaban, dan unduhannya bernama pengirimnya. **Belum mengisi** mendaftar anggota sasaran yang belum menjawab. Orang yang menanggapi tanpa menjawab satu pertanyaan pun disebut terpisah di atasnya. Bila ada jawaban yang masuk selagi tab ini terbuka, muncul "Ada jawaban baru." dengan tombol **Muat ulang**.

**Unduh CSV** selalu mengambil jawaban terbaru dari server lebih dulu. Berkasnya memuat satu baris per jawaban, lalu satu baris per orang yang belum mengisi; kolom Status menulis "Sudah" atau "Belum". Nomor WhatsApp hanya ditulis untuk yang belum, yaitu nomor saat mendaftar, supaya bisa diingatkan. Perlakukan berkas ini seperti CSV pendaftar di bagian 6: jangan dibagikan ke grup, dan hapus bila sudah tidak dipakai. Berkas jawaban tidak ikut di CSV, beberapa pilihan dalam satu jawaban dipisah titik koma, dan jawaban yang seluruhnya angka ditulis berkelompok empat supaya utuh di Excel. Bila jawaban sangat banyak, layar memberi tahu bahwa hanya sebagian yang dimuat, dan ringkasan juga hanya menghitung jawaban yang dimuat.

Menarik dan menghapus: **Tarik** menyembunyikan kabar dari anggota dan menutup formulirnya. Jawaban yang sudah masuk tetap tersimpan, dan kabar bisa diterbitkan lagi. Untuk koreksi penting, tekan **Tarik**, perbaiki isinya, lalu **Terbitkan**: popup dan lonceng muncul lagi, juga untuk yang sudah membacanya. **Hapus** hanya bisa dipakai untuk kabar yang belum punya jawaban; kabar yang sudah dijawab cukup ditarik.

Kabar otomatis: menggeser jadwal (bagian 8.1) menerbitkan kabar info untuk kelas pertemuan itu, tanpa popup. Begitu juga mengubah jam pertemuan yang pernah digeser lewat **Simpan** di langkah **Jadwal**. Kabar ini bertanda "Otomatis dari jadwal" di daftar kabar.

Batasan saat ini: anggota hanya melihat 100 kabar terbit terbaru per program dan 100 kabar umum terbaru. Hasil formulir dan unduhan berkas hanya untuk admin. Anggota melihat jawaban formulirnya sendiri, beserta tombol unduh berkasnya, di **Data saya**.

## 21. Sertifikat

Sertifikat dibuat di Canva dari data portal, disimpan di Google Drive, lalu tautannya ditempel kembali ke portal. Setiap sertifikat punya kode unik 12 karakter. QR di sertifikat membuka halaman verifikasi `/v/<kode>` yang bisa dibuka siapa pun tanpa masuk ke akun. Pemegang membuka berkasnya dari menu akun **Sertifikat saya**, dari halaman program, atau dari kartu program selesai di beranda. Peserta seminar yang tercatat hadir sampai ke halaman programnya lewat kartu **Seminar** di berandanya.

Siapa yang bisa menerima:

- Bimbel: anggota diterima semua peran (peserta, tentor, fasilitator). Isi **Minimal hadir** untuk mencentang otomatis peserta yang hadir sebanyak itu atau lebih; tentor dan fasilitator ikut tercentang. Centangan bisa diubah satu per satu.
- Seminar: peserta diterima yang tercatat hadir. Yang hadir langsung tercentang; yang belum hadir tidak bisa dipilih.
- Orang yang sudah punya sertifikat di program itu tidak bisa dipilih lagi.
- Orang yang sertifikatnya pernah dicabut tidak tercentang sendiri. Barisnya menulis tanggal dan alasan pencabutannya; centang bila ia memang perlu sertifikat baru.
- Pemateri, narasumber, moderator, MC, panitia, juri, dan orang lain yang tidak mendaftar menerima **sertifikat tambahan** (lihat di bawah).

Langkah kerja:

1. Buka langkah **Sertifikat** di editor program. Isi **Templat nomor**, misalnya `{n}/KK/UTBK/2027`. Portal mengganti `{n}` dengan nomor urut tiga digit (001, 002, dan seterusnya). Biarkan **Sertifikat bisa dibuka** mati dulu, lalu tekan **Simpan**. Pengaturan ini tetap bisa diubah setelah program ditandai selesai.
2. Bila peserta wajib mengisi survei dulu, buat formulir di langkah **Kabar** (bagian 20) dan nyalakan **Wajib diisi sebelum sertifikat dibuka**. Pemeriksaan ini dilakukan server, jadi tidak bisa dilewati. Survei seminar hanya sampai ke peserta yang sudah tercatat hadir, jadi catat kehadirannya dulu. Terbitkan surveinya sebelum menyalakan **Sertifikat bisa dibuka**, dan jangan isi waktu **Selesai**: orang yang belum mengisinya sampai waktu itu tidak bisa membuka sertifikat sampai waktunya diperpanjang.
3. Di **Siapkan sertifikat**, isi **Minimal hadir** (bimbel), periksa centangan, dan pilih **Tanggal terbit**. **Pilih semua** dan **Kosongkan** membantu memilih cepat. Sekolah atau kampus tampil di tiap baris, juga saat memeriksa nomor, dan bisa dicari, supaya dua orang bernama sama tidak tertukar.
4. Tekan **Periksa nomor**. Portal mengisi nomor dari templat dan melewati nomor yang sudah dipakai, termasuk nomor sertifikat yang dicabut. Tekan ikon **Ubah baris** untuk mengganti nomor, nama, peran, atau keterangan satu orang, misalnya "Tentor Penalaran Umum". Nomor yang dipakai dua kali ditolak, dan pesannya menyebut siapa pemakainya. Huruf besar kecil dan spasi tidak membedakan nomor: "001/kk/2027" sama dengan "001/KK/2027".
5. Tekan **Siapkan**. Portal mengirim paling banyak 100 orang sekali kirim dan mengulang sampai selesai. Program draf belum bisa menyiapkan sertifikat. Orang yang dilewati, misalnya karena pendaftarannya baru saja dibatalkan, disebut satu per satu beserta sebabnya.
6. Di **Sertifikat yang sudah disiapkan**, tekan **Unduh CSV**. Berkasnya berpemisah koma dengan kolom `nomor`, `nama`, `peran`, `keterangan`, `periode`, `tanggal_terbit`, `url_verifikasi`, `kode`, dan `url_berkas`. Sertifikat yang dicabut tidak ikut.
7. Tekan **Unduh QR (ZIP)**. Isinya satu gambar QR per sertifikat (PNG, paling kecil 600 piksel, dengan tepi putih), dinamai dari nomor sertifikatnya.
8. Di Canva, buat desain sertifikat lalu pakai fitur "Bulk create" dengan berkas CSV tadi: hubungkan kolom nama, nomor, peran, keterangan, periode, dan tanggal ke teks di desain, dan pasang gambar QR yang namanya sama dengan nomornya. Unduh hasilnya sebagai PDF per orang.
9. Unggah PDF ke satu folder Google Drive. Atur aksesnya "Siapa saja yang memiliki link" sebagai Pelihat, supaya pemegang bisa membukanya tanpa meminta akses.
10. Tekan **Tempel tautan**. Tempel satu baris per sertifikat: nomor atau kode, lalu tautan berkasnya, dipisah koma, titik koma, atau tab (dua kolom yang disalin dari Google Sheets bisa langsung ditempel). Baris judul kolom dilewati. Portal menampilkan berapa baris yang cocok dan alasan baris yang tidak cocok sebelum disimpan. Sesudah disimpan, baris yang belum masuk tetap ada di kotaknya: betulkan, lalu simpan lagi. Bila dua baris menyebut sertifikat yang sama, hanya baris pertamanya yang disimpan; baris keduanya tetap ditolak sampai nomor atau tautannya kamu betulkan. Tautan harus diawali `https://`.
11. Setelah semua tautan ditempel, dan surveinya terbit bila ada, nyalakan **Sertifikat bisa dibuka** lalu tekan **Simpan**.

Di tab **Daftar**, cari sertifikat menurut nama, nomor, atau kode. Label **Sudah dibuka** berarti pemiliknya sudah pernah membuka berkasnya, jadi ia tidak lagi menunggu survei. Sertifikat tambahan tidak diberi label ini.

Memperbaiki dan mencabut:

- **Ubah** pada satu sertifikat mengganti nomor, nama, peran, keterangan, tanggal terbit, atau tautan berkasnya. Halaman verifikasi langsung ikut berubah. Bila isi tercetak berubah, buat ulang berkasnya di Canva lalu tempel tautan baru.
- **Cabut** meminta alasan 5 sampai 200 karakter, lalu tekan **Cabut sertifikat**. Baris dan jendela konfirmasinya menyebut sekolah atau kampusnya, supaya dua orang bernama sama tidak tertukar. Halaman verifikasi menampilkan **Sertifikat dicabut** beserta tanggalnya, tanpa alasan. Pemegang tidak bisa membuka berkasnya lagi. Pencabutan tidak bisa dibatalkan; siapkan sertifikat baru bila perlu.
- Mengubah status pendaftaran menjadi **Menunggu** atau **Ditolak** tidak mencabut sertifikat yang sudah disiapkan. Bila orang itu memang tidak berhak, pakai **Cabut**.
- Nomor sertifikat yang dicabut tetap terpakai dan tidak dipakai ulang oleh **Periksa nomor**.

Sertifikat tambahan (untuk orang yang tidak mendaftar):

1. Di langkah **Sertifikat**, tekan **Tambah sertifikat tambahan**. Program draf belum bisa membuatnya.
2. Isi **Nama di sertifikat**, pilih peran (Pemateri, Narasumber, Moderator, MC, Panitia, Juri) atau ketik peran lain, lalu isi keterangan bila perlu, misalnya judul materi. **Nomor** sudah terisi nomor berikutnya dari templat dan boleh diganti. Nomor yang sudah dipakai sertifikat lain ditolak. Bila sambungan putus saat menyimpan, periksa tab **Daftar** dulu: sertifikatnya mungkin sudah dibuat.
3. Bila orang itu punya akun portal, tekan **Sambungkan ke akun** lalu cari nama atau emailnya. Sertifikatnya lalu tampil di **Sertifikat saya** orang itu, tanpa mendaftarkannya ke program. Tanpa akun, berkasnya dikirim sendiri, misalnya lewat WhatsApp.
4. Tanyakan dulu kepada orang itu, lalu centang **Orang ini setuju namanya tampil di halaman verifikasi**. Tanpa centang, sertifikat tidak bisa disimpan.
5. Tekan **Simpan**, atau **Simpan dan tambah lagi** untuk langsung mengisi orang berikutnya.

Sertifikat tambahan tampil di **Sertifikat yang sudah disiapkan** dengan label **Tambahan**, dan ikut CSV, QR (ZIP), **Tempel tautan**, **Ubah**, dan **Cabut** seperti sertifikat lain. Yang berbeda:

- Tidak ada survei wajib. **Sertifikat bisa dibuka** dan tautan berkas tetap berlaku untuk yang tersambung ke akun.
- Ikon akun di barisnya menyambungkan ke akun lain atau memutuskan sambungan.
- **Hapus** menghapus sertifikat tambahan beserta halaman verifikasinya, misalnya bila orang itu meminta namanya dihapus. Kodenya lalu tampil **Dokumen tidak ditemukan** dan nomornya bisa dipakai lagi. Sertifikat anggota tidak bisa dihapus, hanya dicabut.
- Sertifikat tambahan disimpan sampai panitia menghapusnya. Bila tersambung ke akun, sertifikat itu ikut terhapus saat akun itu dihapus. Sertifikat itu tidak terhapus saat pemiliknya keluar dari program atau dikeluarkan admin.

Yang dilihat pemegang:

- **Buka sertifikat** membuka berkas di tab baru. Bila browser menahan tab baru, pesan di bawah layar punya tombol **Buka lagi**.
- Bila survei wajib belum diisi, tombolnya menjadi **Isi survei dulu** dan membuka formulir itu. Setelah terkirim, pemegang menekan **Buka sertifikat** lagi. Setelah sekali lolos, survei tidak diminta lagi. Bila surveinya sudah ditutup sebelum ia mengisinya, kartunya menyebut judul survei itu dan meminta ia menghubungi panitia. Perpanjang waktu **Selesai** surveinya di langkah **Kabar**, dan tombolnya kembali sendiri.
- Selama **Sertifikat bisa dibuka** mati atau tautan berkas belum ada, kartu sertifikat menjelaskan bahwa berkasnya belum bisa dibuka. Halaman verifikasi tetap bisa dibuka.
- **Salin tautan verifikasi** menyalin alamat `/v/<kode>` untuk dibagikan, misalnya ke panitia beasiswa.

Data pribadi: tautan berkas hanya dibaca server dan tidak ikut di unduhan **Data saya**. Anggota yang memakai **Keluar dari program** atau **Hapus akun saya** ikut kehilangan sertifikatnya; kodenya lalu tampil **Dokumen tidak ditemukan**. Menghapus program uji ikut menghapus sertifikatnya, sedangkan sertifikat program sungguhan tetap ada.

## 22. Menu Pengguna: data lengkap dan ekspor

Menu **Pengguna** (`/admin/pengguna`) memuat semua akun yang sudah melengkapi profil beserta pendaftarannya di semua program (A-182). Akun yang belum memverifikasi email atau belum mengisi profil tidak ada di sini; minta orangnya masuk ke portal dan menyelesaikan langkah yang tampil.

- Setiap kartu menampilkan Foto Profil terbaru (atau inisial bila belum ada), kontak, profil singkat, dan pendaftaran akun itu, misalnya "Bimbel UTBK 2027 · Fasilitator · Diterima". Pendaftaran lebih dari tiga diringkas menjadi "+n lagi". Foto dimuat hanya untuk kartu yang tampil, sepuluh akun per panggilan. Inisial dengan tanda peringatan merah berarti fotonya ada tetapi gagal dimuat: buka detailnya, lalu tekan **Coba lagi**.
- Cari menurut nama, sekolah, kampus atau prodi (S1 dan S2), kota, atau negara. Tiap kata harus cocok, tetapi boleh di kolom yang berbeda, jadi "siti gresik" menemukan Siti dari Gresik, dan "sma negeri 1 gresik" juga menemukan siswa SMA Negeri 1 lain yang tinggal di Gresik. Periksa daftarnya dulu sebelum mengekspor hasil pencarian. Status pendidikan juga bisa dicari ("siswa sma"), tetapi tidak digabung dengan kata lain; pakai filter **Status pendidikan** untuk itu. Angka satu sampai tiga digit harus sama persis: "SMA 2" tidak menampilkan SMA 12. Huruf beraksen dan tanda petik tidak berpengaruh.
- Kontak juga bisa dicari: email, Instagram dengan atau tanpa "@", dan nomor WhatsApp dalam bentuk apa pun, misalnya "+62 812-3456-7890" yang disalin dari WhatsApp. Ketik kontaknya saja, tanpa kata lain.
- Di bawah kolom cari ada satu baris filter: **Peran akun**, **Program**, **Peran di program**, **Status pendaftaran**, **Status pendidikan**, **Jenis kelamin**, dan **Foto profil**. **Peran akun** hanya membedakan **Admin** dan **Anggota**; akun tentor dan fasilitator termasuk **Anggota**. Ketuk satu filter untuk memilih; tiap pilihan menunjukkan jumlah akun yang cocok dengan filter lain yang sedang dipakai. Filter yang dipakai berubah warna dan menampilkan pilihannya, mis. "Program: Bimbel Ayo Kuliah 2027"; tekan tanda silang untuk menghapusnya, atau **Hapus semua filter**. Di ponsel tombol-tombol itu ada di balik **Filter**, dan yang sedang dipakai tetap tampil.
- Pilih **Belum diisi** di filter **Status pendidikan** atau **Jenis kelamin** untuk mencari akun yang datanya masih kosong.
- Pencarian dan filter tidak berubah bila kamu membuka satu pendaftaran atau menu lain lalu kembali. Keduanya kosong lagi setelah kamu keluar dari akun atau memuat ulang halaman.
- Jenis program dipilih lewat filter **Program**: **Semua program**, **Belum mendaftar program**, **Semua bimbel**, satu program bimbel, **Semua seminar**, atau satu seminar. Jadi program dan jenisnya tidak bisa bertentangan. Program terbaru ada di atas; yang tidak sedang terbit diberi keterangan, mis. "Bimbel UTBK 2027 (draf)". Seminar hanya punya peserta, jadi **Peran di program** tidak tampil untuk seminar; memilih peran saat **Semua program** mengubah Program menjadi **Semua bimbel**. **Status pendaftaran** tidak tampil untuk **Belum mendaftar program**.
- Filter program, peran, dan status berlaku bersama pada SATU pendaftaran. Contoh: Program = Bimbel UTBK 2027 dan Peran = Fasilitator menampilkan fasilitator program itu saja, bukan peserta program itu yang pernah menjadi fasilitator di program lain. Label pendaftaran di kartu juga hanya menampilkan pendaftaran yang cocok.
- Ketuk kartu untuk detail: foto besar, semua isi profil, dan daftar pendaftaran. Ketuk satu pendaftaran untuk membuka detail orang itu di langkah **Pendaftar** program itu, juga bila ia tentor, fasilitator, atau sudah ditolak.
- **Ekspor** (dengan jumlah, mis. "Ekspor (12)") mengunduh tepat sejumlah akun yang sedang tampil. Bila di antaranya ada yang berfoto, pilih **Data dan foto (ZIP)** untuk `data-pengguna-<tanggal>.zip`, atau **Data saja (Excel)** untuk berkas Excel saja, yang langsung jadi. Isinya:
  - `data-pengguna.xlsx` dengan lembar **Pengguna** (satu baris per akun, profil terbaru, kolom **File foto**) dan lembar **Pendaftaran** (satu baris per pendaftaran yang cocok filter). Bila filter Program dipilih, lembar Pendaftaran menambah satu kolom per pertanyaan pendaftaran program itu (hanya peran yang dipilih, bila Peran dipilih). Bila lebih dari satu peran punya pertanyaan, kepala kolomnya menyebut perannya, mis. "Tentor: Pengalaman mengajar". Jawaban berupa berkas hanya memuat nama berkasnya. Buka berkasnya dari langkah **Pendaftar** di programnya.
  - Tanggal lahir ditulis seperti 2008-08-15 dan waktu mendaftar seperti 2026-12-24 20:07 (WIB), supaya bisa diurutkan.
  - Folder `foto/` berisi Foto Profil terbaru, bernama `<No>_<nama>.jpg` (No = nomor baris di lembar Pengguna). Kolom **File foto** berisi jalur itu sebagai tautan. Ekstrak ZIP dulu, lalu buka xlsx dari folder hasil ekstrak, supaya tautan foto terbuka.
  - Foto yang gagal diambil dicoba lagi dua kali. Yang tetap gagal ditulis "gagal diambil" di kolom **File foto**, dan pesan di akhir menyebut jumlahnya. Untuk melengkapinya, ulangi ekspornya.
  - Pengambilan foto bisa dibatalkan. Ekspor ratusan akun berfoto butuh beberapa menit. Tanpa foto, kolom **File foto** menulis "ada" bagi akun yang berfoto.
- Pendaftaran dibaca saat halaman dibuka, dan waktunya tertulis di atas daftar, misalnya "Pendaftaran dibaca pukul 20.07 WIB." Yang mendaftar sesudahnya belum terhitung di filter dan ekspor. Tekan **Muat ulang** di sebelahnya sebelum mengekspor, terutama selama pendaftaran sedang ramai.
- Bila pendaftaran yang dimuat mencapai 5.000, halaman memberi peringatan bahwa sebagian pendaftaran mungkin tidak tampil.

Data pribadi: berkas ekspor memuat data pribadi lengkap dan foto. Simpan hanya selama diperlukan, jangan dibagikan di grup umum, dan hapus setelah selesai dipakai.

