# Portal Ayo Kuliah

Aplikasi Flutter di `apps/portal`, versi web dulu, lalu Android dari kode yang sama. Backend-nya Firebase: Authentication, Firestore, Cloud Functions (`functions/`), dan Storage.

Portal punya dua bagian besar: program bimbel multi-fase (pendaftaran tiga peran, kelas, absen QR, poin, rekaman, materi, bank soal) dan tryout UTBK. Satu akun dipakai untuk semuanya. Dokumen terkait: [architecture.md](architecture.md) (data, rules, fungsi), [program-bimbel.md](program-bimbel.md) (kontrak aturan), [panduan-admin-bimbel.md](panduan-admin-bimbel.md) (cara memakai untuk panitia), [rilis-bimbel.md](rilis-bimbel.md) (rilis), dan [uji-coba-desember.md](uji-coba-desember.md) (rencana uji).

## 1. Akun, profil, dan peran

- Masuk dengan Google atau email dan kata sandi, termasuk daftar akun dan lupa kata sandi. Satu akun berlaku untuk seminar, bimbel, dan tryout. Halaman masuk terbuka di mode Daftar bila dibuka lewat tautan pendaftaran, dan di mode Masuk lewat tautan absen atau alamat lain. Browser bisa menyimpan dan mengisi email beserta kata sandinya.
- Akun email dan kata sandi wajib memverifikasi email sebelum melanjutkan, dengan tombol kirim ulang. Halamannya memberi tahu bila emailnya belum terkirim, dan memeriksa ulang saat tabnya aktif lagi. Akun Google tidak perlu. Server juga memeriksanya pada fungsi pendaftaran, tryout (termasuk yang khusus admin), dan program bimbel (kecuali jam server dan penghapusan akun sendiri).
- Setiap akun (kecuali admin) wajib melengkapi profil dan Foto Profil sebelum membuka halaman lain; hanya **Data saya** dan verifikasi sertifikat yang tetap terbuka, juga sebelum profil pernah diisi. Akun yang tidak jadi dipakai bisa langsung dihapus lewat **Tidak jadi memakai portal? Hapus akun ini** di bawah formulirnya. Isi profil: nama lengkap, jenis kelamin (Laki-laki atau Perempuan), nomor WhatsApp, username Instagram, tanggal lahir, domisili (Indonesia atau luar negeri) dengan alamat lengkap, status pendidikan (**Siswa SMA**, **Gap Year**, **Mahasiswa/Lulusan S1**, atau **Mahasiswa/Lulusan S2**) beserta sekolah atau kampusnya, minat jurusan dan kampus (SMA dan gap year), persetujuan penggunaan data, dan bagi yang di bawah 18 tahun persetujuan bahwa orang tua atau wali sudah mengizinkan. Kelengkapannya diperiksa dengan aturan yang sama di portal dan server (`functions/src/profil.ts`). Jenis kelamin wajib dipilih saat menyimpan Profil, tetapi tidak ikut pemeriksaan kelengkapan, jadi akun lama yang belum mengisinya tidak tertahan (A-176).
- Mengisi formulir profil (A-196): **Tanggal lahir** diketik sebagai angka saja (15082008), dengan pemisah apa pun, atau dipilih dari kalender. Nomor WhatsApp yang disalin dari kartu kontak diterima. Pencarian negara mengenal ejaan yang lazim, misalnya Cina, Singapore, dan Hongkong. Nama lengkap memuat paling sedikit dua huruf, karena tercetak di sertifikat; pilihan minat tidak boleh kembar; dan teks yang melebihi batas ditandai, bukan dipotong. Yang ditulis hanya bagian yang berubah, jadi isian yang baru diganti di perangkat lain tidak kembali ke isi lama. Isian yang belum disimpan bertahan bila tabnya dimuat ulang (bagian 15).
- Halaman masuk dan halaman absen memberi peringatan di browser bawaan aplikasi seperti Instagram dan TikTok, karena Google menolak login dari sana.
- Tautan pendaftaran dengan alamat tetap (`/program/seminar-ayo-kuliah-2027`) menampilkan nama programnya di layar buat akun, sebelum orangnya masuk.
- Di bawah formulir masuk ada nama pengelola dan tautan ke Kebijakan Privasi, Bantuan (`/kontak` di website), dan website.
- Dua peran akun, yaitu anggota (nilai tersimpannya `siswa`) dan admin, disimpan di `pengguna/{uid}.peran`. Semua akun baru otomatis anggota, termasuk akun tentor dan fasilitator. Hak admin baru berlaku setelah emailnya terverifikasi. Peran di dalam program (peserta, tentor, fasilitator) terpisah dari peran akun dan berasal dari keanggotaan program (lihat [architecture.md](architecture.md)).
- Halaman **Profil** (`/profil`) berisi nama, email, dan status; formulir profil yang sama dengan saat pertama melengkapi (**Foto profil**, data diri, domisili, pendidikan) dengan tombol **Simpan perubahan**; tautan **Data saya**; tombol **Keluar**; spanduk **Hapus akun** dengan tombol **Hapus akun dan data saya** yang membuka blok **Hapus akun saya** di Data saya (`/data-saya?bagian=hapus-akun`), satu-satunya tempat penghapusan akun; dan baris **Versi portal**. Dibuka dari formulir pendaftaran (`/profil?ke=<alamat formulir>`), halaman ini menampilkan **Kembali ke formulir** dan kembali ke formulir setelah data tersimpan. Meninggalkan halaman dengan perubahan yang belum disimpan (tombol kembali, Back peramban, atau menu) meminta konfirmasi **Buang perubahan?**, dan menekan **Keluar** meminta konfirmasi **Keluar tanpa menyimpan?** (bagian 15). Foto Profil satu per akun, disimpan server di `fotoAkun/{uid}/formal` lewat `ambilFoto` (`akun`, `akunSimpan`); menggantinya ikut mengganti salinan foto di pendaftaran bimbel yang masih berjalan. Foto yang dipilih dipotong persegi di dialog **Potong foto** dan diperkecil ke paling besar 1080 x 1080 JPEG (A-177). Fotonya digeser dengan menyeret atau tombol panah keyboard, dan diperbesar dengan cubit, gulir, penggeser, atau tombol **Perkecil** dan **Perbesar** (A-197); panduan di atas tombol unggah dan **Lihat contoh foto** menunjukkan foto yang pas dan yang kurang pas. Di koneksi lambat, data dan foto terkirim sendiri begitu tersambung, selama tabnya tidak ditutup (bagian 14).
- Halaman **Data saya** (`/data-saya`) dibuka dengan deretan tombol **Lompat ke bagian** (mis. **Keluar atau hapus akun**) dan menampilkan semua data tentang pemilik akun yang tersimpan di portal: profil beserta waktu persetujuannya (**Disetujui pada**, A-196), keanggotaan, pendaftaran beserta jawaban dan berkas unggahannya, Foto Profil, foto di pendaftaran, poin dan peringkat, riwayat hadir, koreksi poin, hadiah poin, abstrak, soal bank yang ditulisnya, sertifikat, pendaftaran di program lain, hasil tryout, jawaban formulir kabar (dengan tombol unduh berkas jawaban lewat `kelolaKabar.ambilBerkas`), dan catatan baca kabar (`bacaanKabar`). Foto dan berkas jawaban diambil dari server lewat `ambilFoto` saat tombol ditekan. Bagian yang gagal dimuat punya **Coba lagi**, yang memuat ulang tanpa meninggalkan halaman. Dari sana pengguna bisa **Unduh data saya** (berkas JSON, tanpa foto dan isi berkas jawaban; yang ikut hanya keterangannya), **Keluar dari program** (menghapus datanya di program itu tanpa menghapus akun; profil, Foto Profil, dan hasil tryout tetap sampai akun dihapus), **Hapus pendaftaran ini** pada tiap pendaftaran di program lain, termasuk seminar dengan status apa pun (sama dengan keluar dari program itu), di sebelah **Buka halaman program**, **Hapus akun saya**, dan **Minta rekaman diturunkan** (membuka halaman kontak website). Dialog penghapusannya menyebut data yang ikut terhapus dan yang tetap ada; bagi penulis soal, juga jumlah soal bank yang masih draf atau perlu revisi. Selama akunnya dihapus, halaman itu tetap terbuka sampai server menjawab. Poin, riwayat hadir, koreksi, hadiah, dan abstrak dari program bimbel lain belum tampil; yang pernah menjadi peserta di sana melihat keterangannya, juga di berkas unduhan (A-197). Portal di perangkat lain yang masih masuk dengan akun yang baru dihapus keluar sendiri dengan pesan "Akun ini sudah dihapus." (`PenjagaAkun`, A-219). Akun admin tidak bisa dihapus dari portal; admin diturunkan perannya dulu.

## 2. Peta rute

Pengalihan awal: `/` membuka `/admin/program` untuk admin, `/beranda` untuk anggota program, dan `/daftar` untuk yang lain. Admin yang membuka `/beranda` juga dialihkan ke `/admin/program`, walau akunnya terdaftar di sebuah program. Pengguna yang belum masuk dialihkan ke `/masuk`, yang belum memverifikasi email ke `/verifikasi-email`, dan yang belum punya profil atau profilnya belum lengkap ke `/lengkapi-profil` (kecuali dari `/data-saya`); tujuan asli dibawa lewat parameter `ke` dan dipulihkan setelahnya, termasuk untuk `/absen`. Halaman gerbang tidak tertinggal di riwayat browser (bagian 15). Non-admin tidak bisa membuka rute di bawah `/admin`. Rute khusus anggota dialihkan ke `/daftar` bagi yang bukan anggota. Alamat yang diminta ikut dibawa di parameter `ke`, kecuali `/beranda`: halaman daftar lalu menjelaskan sebabnya dan menyebut email akun yang dipakai, dan **Ganti akun** mengantar akun yang benar langsung ke alamat tadi (A-199). Alamat lama `/cbt` dialihkan ke `/` (dan website mengalihkan `/cbt` ke portal). Halaman verifikasi sertifikat `/v` dan `/v/<kode>` tidak pernah dialihkan: siapa pun yang memindai QR sertifikat bisa membukanya tanpa akun.

| Rute | Untuk | Isi |
|---|---|---|
| `/masuk`, `/verifikasi-email`, `/lengkapi-profil`, `/memuat` | semua | gerbang login, verifikasi email, profil, dan layar muat |
| `/profil`, `/data-saya` | akun masuk | profil dan data saya |
| `/v`, `/v/<kode>` | semua, tanpa login | verifikasi sertifikat dari QR: **Sertifikat sah** (nomor, nama, peran, program, periode, keterangan, tanggal terbit), **Sertifikat dicabut**, atau **Dokumen tidak ditemukan**; `/v` meminta kode. Tanpa menu akun dan tanpa popup kabar |
| `/sertifikat` | akun berprofil | sertifikat milik sendiri: **Buka sertifikat**, **Isi survei dulu**, salin tautan verifikasi; juga di menu akun (**Sertifikat saya**) |
| `/kabar` | akun berprofil | kabar umum dan kabar program (sesuai sasaran), formulir: isi dan ubah jawaban; membuka halaman ini menandai semua kabar sudah dilihat, termasuk yang datang selagi halaman terbuka |
| `/daftar` | akun masuk | beranda akun yang belum menjadi anggota: absen seminar yang sedang dibuka, program bimbel yang didaftar sendiri beserta hasilnya, seminar (yang didaftar, yang dibuka, dan yang sudah selesai bagi yang hadir), program bimbel lain yang pendaftarannya dibuka, dan **Program yang pernah kamu ikuti** |
| `/daftar/<peran>` | akun masuk | tautan umum satu peran: satu program terbuka langsung membuka formulirnya, beberapa program menampilkan pilihan (tombol daftar di website memakai alamat tetap program, lihat di bawah tabel); bila tidak ada, halamannya menyebut tanggal buka berikutnya atau bahwa pendaftarannya sudah ditutup |
| `/program/<id>` | akun masuk | halaman program: struktur, tiga kartu peran, panduan, daftar, ubah data, batalkan. Program draf hanya terbuka bagi admin, sebagai pratinjau dengan tombol daftar yang mati |
| `/program/<id>/peringkat`, `/program/<id>/perpustakaan` | admin dan yang pendaftarannya di program itu diterima | peringkat akhir dan perpustakaan program lama, yang tetap bisa dibuka sesudah pemiliknya mendaftar di program lain (A-199) |
| `/program/<id>/daftar/<peran>` | akun masuk | formulir pendaftaran satu peran; parameter `ke` (jalur dalam portal) adalah tujuan setelah terkirim |
| `/absen` | peserta | absen dengan parameter `p`, `s`, dan `k` dari kode QR; tanpa `k` meminta kode 6 digit; tanpa `s` untuk absen seminar |
| `/beranda` | anggota | beranda sesuai peran |
| `/jadwal`, `/perpustakaan`, `/peringkat` | anggota | jadwal semua kelas per fase (peserta mulai dari kelasnya sendiri), rekaman dan materi, peringkat dan klasemen |
| `/peringkat/riwayat` | peserta | riwayat poin sendiri: ringkasan per sumber dan per mapel, semua catatan poin |
| `/soal-saya`, `/soal-saya/<soalId>` | tentor | daftar dan editor soal bank |
| `/konsultasi` | anggota diterima program bimbel yang mencentang Konsultasi Jurusan, dan pendaftar diterima seminar yang mencentangnya (A-179) | konselor jurusan dan alumni: cari, filter kampus dan jurusan, tombol kontak (WhatsApp, Email, Instagram, TikTok) |
| `/pertemuan/<programId>/<id>` | anggota | detail pertemuan: jadwal, Meet, rekaman, materi, kehadiran, abstrak. Admin juga mengaturnya di sini: **Pasang Meet** (selama program berjalan), **Pasang rekaman dan catatan**, dan **Kelola materi** |
| `/pertemuan/<programId>/<id>/qr` | fasilitator slot itu, admin | layar QR absen |
| `/pertemuan/<programId>/<id>/materi` | tentor slot itu, admin | **Kelola materi** satu pertemuan: tambah, ubah, dan hapus tautan, catatan, atau berkas; akun lain diarahkan ke halaman pertemuan |
| `/ujian`, `/ujian/<id>` | akun masuk | daftar tryout (di dalam kerangka anggota, dengan menu bawah atau samping) dan detail tryout |
| `/ujian/<id>/kerjakan/<subtes>`, `/ujian/<id>/pembahasan` | peserta tryout | pengerjaan (hanya melanjutkan subtes yang sedang berjalan; memulai lewat tombol **Mulai** di detail tryout) dan pembahasan |
| `/admin/program`, `/admin/program/<id>` | admin | daftar program dan editor program (parameter `tab` memilih langkah) |
| `/admin/program/<id>/qr` | admin | layar QR absen seminar, layar penuh di luar menu admin (untuk proyektor) |
| `/admin/ujian`, `/admin/ujian/<id>`, `/admin/ujian/<id>/soal/<soal>` | admin | tryout, editor tryout, dan editor soal |
| `/admin/bank-soal`, `/admin/bank-soal/<soalId>` | admin | antrean dan peninjauan soal bank; `<soalId>` `baru` untuk menulis soal |
| `/admin/pengguna` | admin | semua akun dengan Foto Profil terbaru dan pendaftaran di semua program; cari, filter, detail, ekspor ZIP (xlsx + folder foto, A-182), dan peran |
| `/admin/alumni` | admin | direktori Konsultasi Jurusan: tambah, ubah, hapus alumni dan konselor jurusan |
| `/admin/kabar` | admin | kabar umum untuk semua akun berprofil (info saja); kabar program ada di langkah **Kabar** editor program |

Di `/program/<id>`, `<id>` boleh berupa alamat tetap program (slug) dari `apps/portal/lib/rute_bimbel/alamat_program.dart`: `seminar-ayo-kuliah-2027` dan `bimbel-ayo-kuliah-2027`. Portal menukarnya ke id dokumen sebelum memuat data, dan tautan buatan portal (termasuk **Salin tautan** admin) memakai slug itu. Alamat dengan id dokumen tetap berlaku (A-184). Tombol daftar di website memakai alamat ini: kertaskosong.id/daftar/<peran> dialihkan `firebase.json` langsung ke formulir bimbel 2027, dan kertaskosong.id/daftar/seminar ke halaman kegiatan seminar di website yang tombolnya menuju portal. Untuk angkatan berikutnya, alamat tetapnya, redirect itu, dan tautan di `apps/web/src/config/site.ts` harus diganti bersama, lalu website ditayangkan ulang.

Anggota memakai kerangka navigasi bawah (layar sempit) atau samping (layar lebar) dengan menu menurut peran: **Beranda**, **Jadwal**, **Perpustakaan**, **Peringkat**, **Tryout**, dan **Soal saya** untuk tentor. `/ujian` ada di dalam kerangka ini, jadi menu tetap terlihat di daftar tryout; akun yang belum menjadi anggota melihat menu **Beranda** (ke `/daftar`) dan **Tryout** saja. Bilah atas kerangka anggota selebar layar seperti di website: di kiri merek Komunitas Kertas Kosong yang bisa diketuk (ke `/beranda`, atau ke `/daftar` bagi yang belum menjadi anggota), di sebelahnya judul program bila masih muat (di ponsel judul program disembunyikan bila tidak muat; namanya tetap ada di kepala beranda), di kanan lonceng dan menu akun. Pada teks besar atau layar sangat sempit merek tampil sebagai tanda kertas saja, dan di ponsel judul program boleh dua baris. Label menu bawah tidak pernah lebih lebar dari menunya, jadi pada teks besar hurufnya hanya membesar sejauh masih satu baris; menu bawah admin memakai aturan yang sama (`gayaLabelBilah`). Bilah atas admin di layar lebar memuat merek yang sama (ke `/admin/program`) dengan label **Admin**. Di halaman verifikasi sertifikat merek membuka website komunitas. Menu akun memuat **Beranda** dan **Tryout** sebelum **Profil**, supaya halaman di luar kerangka (profil, data saya, kabar, sertifikat) tetap punya jalan pulang; halaman tanpa riwayat seperti `/daftar` bagi anggota juga menampilkan ikon **Ke beranda**. Di layar lebar, anggota diterima program yang mencentang Konsultasi Jurusan, juga pendaftar diterima seminar yang mencentangnya, mendapat menu **Konsultasi**; di ponsel pintu masuknya kartu di beranda (peserta seminar: tombol **Konsultasi Jurusan** di kartu **Seminar**). Admin memakai menu **Program**, **Tryout**, **Bank soal**, **Pengguna**, **Alumni**, dan **Kabar**; di layar di bawah 480 dp navigasi bawah admin memuat empat menu pertama dan **Lainnya**, yang membuka lembar berisi **Alumni** dan **Kabar** (item **Lainnya** tersorot selama salah satu halaman itu terbuka). Semua akun berprofil melihat lonceng kabar di bilah atas (jumlah kabar baru sejak `/kabar` terakhir dibuka) dan popup kabar di halaman anggota (bagian 4, Kabar).

## 3. Admin

### Program

Menu **Program** menampilkan semua program, tombol **Program baru** (pilih **Bimbel** atau **Seminar**, judul, dan pilihan program uji coba), dan menu per kartu (**Buka**, **Salin**). Daftar bisa dicari menurut judul, tempat, atau waktu acara, dan difilter menurut status (**Draf**, **Terbit**, **Selesai**) dan jenis (**Bimbel**, **Seminar**). Angka di tiap pilihan menunjukkan jumlah program yang cocok, dan di atas daftar tertulis "Menampilkan X dari Y program". Daftar memuat paling banyak 200 program; bila batas itu tercapai, muncul peringatan karena program di atas batas tidak tampil dan tidak ikut dicari. Editor program bimbel punya tiga belas langkah, seminar tujuh (**Info**, **Pendaftaran**, **Pendaftar**, **Absen**, **Kabar**, **Sertifikat**, **Lanjutan**):

| Langkah | Isi |
|---|---|
| **Info** | judul, deskripsi Markdown, nama di papan peringkat (singkat atau lengkap), tanggal berakhir, pilihan Konsultasi Jurusan (juga untuk program selesai); seminar: waktu dan tempat acara |
| **Struktur** | kelas, mapel (preset 7 mapel UTBK), fase bertanggal, dan pembuatan pertemuan; di layar lebar satu mapel dan satu fase per baris |
| **Pendaftaran** | satu tab per peran (**Peserta**, **Tentor**, **Fasilitator**, dengan lencana bila ada galat atau butir kesiapan): buka, tutup, kuota, seleksi, status yang boleh mendaftar, info, panduan, pertanyaan (teks, pilihan, unggah gambar, unggah PDF), tautan pendaftaran yang bisa disalin, dan kartu **Pesan penerimaan** per peran (pengumuman dengan tombol konfirmasi atau formulir; popup bagi yang diterima sampai ditanggapi, A-183) |
| **Pendaftar** | daftar per peran, Foto Profil terbaru (dengan pilihan foto saat mendaftar), profil saat mendaftar beserta kolom yang diubah sesudahnya (**Profil terbaru**, A-181), jawaban berikut berkasnya, terima, tolak, bagi kelas, catatan, CSV berisi data lengkap, hapus pendaftar; aksi untuk baris terpilih ada di bilah bawah |
| **Absen** | hanya seminar: buka, tutup, dan putar ulang absen, buka layar QR, daftar hadir langsung, tandai atau hapus hadir, CSV daftar hadir |
| **Penempatan** | menempatkan tentor dan fasilitator di slot kelas dan mapel, filter mapel (**Belum lengkap**, **Diubah**), peringatan ringan yang dilipat |
| **Jadwal** | jadwal tiap pertemuan, isian cepat, peringatan bentrok (tiga dulu, sisanya lewat **Lihat semua**), tanda **Bentrok** dan **Di luar fase** di selnya, dan **Geser dengan alasan** untuk satu pertemuan berjadwal (selnya bertanda **Digeser**, riwayatnya ada di dialog sel) |
| **Poin** | poin hadir, lintas kelas, bonus, kode QR, lama absen, abstrak |
| **Pemantauan** | hitungan kesiapan, kehadiran per pertemuan (mulai di fase hari ini, yang berlangsung dan hari ini di atas, filter **Belum lengkap**), jalan ke layar QR dan halaman pertemuannya, reset kunci percobaan |
| **Peringkat** | papan peringkat (dengan kolom Hadiah) berisi nama lengkap dan email peserta, peserta yang belum punya poin, **Riwayat poin** dan **Koreksi poin** per peserta, hitung ulang, **Unduh CSV** (A-216) |
| **Hadiah** | kampanye poin: penerima dan poinnya, isi dari peringkat tryout, ubah, batalkan, **Unduh daftar penerima** |
| **Kabar** | kabar program dan formulir (juga untuk program selesai), difilter menurut status dan jenis: info atau formulir, popup, waktu tayang, sasaran peran dan kelas, penyusun pertanyaan yang bisa diciutkan (termasuk skala 1-5), templat survei menurut jenis program, syarat sertifikat (`formulir.syaratSertifikat`), sisipkan peringkat tryout, terbitkan, tarik, hapus, tab **Hasil** dengan ringkasan pilihan dan rata-rata skala, berkas jawaban, CSV jawaban dan yang belum mengisi |
| **Sertifikat** | tab **Pengaturan**, **Siapkan**, **Tambahan**, dan **Daftar**: templat nomor dan sakelar **Sertifikat bisa dibuka** (juga untuk program selesai), pilih penerima dengan **Minimal hadir**, cari nama atau sekolah, dan filter peran, **Periksa nomor**, **Siapkan**, **Unduh CSV**, **Unduh QR (ZIP)**, **Tempel tautan**, cari dan filter daftar (tanpa berkas, berisi berkas, tambahan, dicabut), ubah, cabut |
| **Lanjutan** | terbitkan, kembalikan ke draf (selama belum ada pendaftar), tandai selesai, salin, isi data contoh, turunkan rekaman, hapus |

Di atas editor ada panel **Kesiapan program** yang menunjukkan apa yang masih kurang sebelum terbit, dan ikon untuk melihat halaman program seperti yang dilihat siswa. Panel bisa dilipat; butirnya dikelompokkan per langkah dan punya tombol yang membuka langkah itu, atau langsung tab perannya di langkah Pendaftaran. Isinya diperiksa ulang sendiri sesudah admin mengubah program, jadwal, penempatan, atau pendaftar, juga bila jawaban servernya hilang (A-203), dan mengingatkan draf yang tanggalnya sudah lewat (A-209). Tombol **Simpan** langkah ada di bilah yang menempel di bawah editor. Di ponsel yang sedang dipakai mengetik atau diputar mendatar, tombol itu ada di baris status di atas isian, dan panel kesiapan disembunyikan; selama diputar mendatar panelnya dibuka dari ikon **Kesiapan program** di bilah atas. Menu bawah admin tidak tampil di dalam editor program di ponsel (A-211). Perubahan yang belum disimpan memunculkan peringatan saat pindah langkah atau keluar, juga di Jadwal, Penempatan, Hadiah, dan Kabar, dan browser bertanya sebelum tabnya ditutup atau dimuat ulang (bagian 15). Editor satu kabar dan satu kampanye hadiah punya bilah aksi sendiri di atas (kembali, **Simpan**, terbitkan atau batalkan). Penjelasan langkah demi langkah ada di [panduan-admin-bimbel.md](panduan-admin-bimbel.md).

### Tryout

- Membuat tryout dari templat UTBK-SNBT 2027 (tombol **Templat UTBK-SNBT**) atau dari nol.
- Daftar tryout bisa dicari menurut judul dan difilter menurut status: **Draf**, **Belum dibuka**, **Berlangsung**, atau **Ditutup**, dengan jumlah di tiap pilihan.
- Mengatur status draf atau terbit, jadwal buka dan tutup dalam WIB, dan aturan pengerjaan:
  - acak urutan soal;
  - acak urutan pilihan jawaban;
  - urutan subtes tetap atau bebas;
  - hasil langsung tampil, atau baru ada setelah tryout ditutup dan skor dihitung;
  - kunci dan pembahasan tidak pernah terbuka sendiri: admin merilisnya dengan tombol **Rilis pembahasan** di tab Hasil setelah tryout ditutup, dan bisa menariknya lagi.
- Membatasi siapa yang boleh mengerjakan: semua siswa yang punya akun, atau hanya peserta yang diterima di satu program bimbel (diperiksa di server; tentor dan fasilitator tidak ikut sebagai siswa). Program seminar tidak ditawarkan: untuk peserta seminar, buka tryoutnya untuk semua siswa.
- Tab **Pengaturan** punya tombol **Simpan perubahan** yang menempel di bawah layar, dengan keterangan "Ada perubahan yang belum disimpan." atau "Semua perubahan tersimpan.". Perubahan yang belum disimpan tetap ada saat pindah tab atau membuka editor soal. Meninggalkan editor tryout atau editor soal lewat menu atau tombol kembali saat masih ada perubahan memunculkan dialog **Buang perubahan?**. Alamat yang diketik, muat ulang, dan tab yang ditutup ditanyakan browser sendiri (bagian 15). Yang disimpan hanya isian yang kamu ubah; isian lain mengikuti tryout di server, jadi dua admin yang membuka tryout yang sama tidak saling mengembalikan perubahan. Bila koneksi putus saat menyimpan, keterangannya menjadi "Menunggu koneksi. Perubahan terkirim sendiri." sampai server menjawab; halamannya boleh ditinggalkan, asal tab browser tidak ditutup. Yang kamu ubah sesudah menekan **Simpan perubahan** tidak ikut terkirim: keterangannya menyebutnya, meninggalkan halaman tetap bertanya dulu, dan sesudah tersambung perlu disimpan lagi.
- **Terbitkan** menolak tryout tanpa subtes, dengan subtes yang belum memiliki soal atau durasinya di luar 1 sampai 240 menit, yang waktu tutupnya sudah lewat sebelum ada yang mengerjakan, yang dibatasi ke program seminar, atau yang perubahannya belum disimpan. Tryout yang sudah ditutup dan pernah dikerjakan bisa diterbitkan lagi, misalnya sesudah **Jadikan draf** yang hanya sementara: pesertanya melihat lagi hasil dan pembahasan yang sudah dirilis. Bagian Jadwal membandingkan jendela tryout dengan total durasi subtes dan memperingatkan bila subtes terakhir akan terpotong.
- Mengubah waktu tutup tryout yang sudah terbit:
  - menutup tryout yang sedang buka meminta konfirmasi yang menyebut jumlah peserta yang tercatat sedang mengerjakan, termasuk yang menutup tabnya di tengah subtes. Subtes yang sudah berjalan tidak terpotong: pesertanya tetap mendapat sisa waktunya, juga setelah memuat ulang halaman;
  - memperpanjang waktu tutup tidak menambah waktu subtes yang sedang berjalan. Tambah waktunya lewat bantuan (bagian 7);
  - membuka lagi tryout yang sudah ditutup menarik pembahasannya dan menyembunyikan skor yang sudah dihitung. Sesudah ditutup, tekan **Hitung ulang skor**.
- Mengelola subtes: nama, durasi (1 sampai 240 menit, boleh desimal, misalnya 42,5 menit), target jumlah soal (0 sampai 200; 0 berarti tanpa target), dan urutan. Di ponsel, subtes tampil sebagai deretan chip di atas daftar soal (misalnya "PU 20/20", dengan ikon peringatan bila jumlah soal belum sesuai target); tombol **Kelola subtes** membuka daftar subtes lengkap untuk menambah, mengubah, mengurutkan, atau menghapus. Sesudah tryout yang terbit dibuka, menambah subtes meminta konfirmasi yang menyebut akibatnya bagi peserta; selama tryout berjalan, begitu juga memindah subtes dan mengubah durasinya. Menghapus subtes ikut menghapus bacaan di dalamnya, dan konfirmasinya menyebut jumlah bacaan itu.
- Menyusun soal dalam empat tipe (lihat bagian 6) dan bacaan atau stimulus yang dipakai beberapa soal.
- Tiap subtes menampilkan kotak nomor soalnya, dengan tanda untuk soal tanpa pembahasan dan soal dari bank soal. **Ambil dari bank soal** menyalin soal yang sudah disetujui langsung ke subtes yang sedang dibuka. Mapelnya terpilih sendiri hanya bila namanya sama dengan subtes itu.
- Pada tryout yang sudah terbit, tab **Subtes & soal** memperingatkan akibatnya: soal tambahan tidak muncul bagi peserta yang sudah memulai subtesnya (pada metode bobot kesulitan soal itu tetap dihitung di nilainya, pada metode IRT tidak), soal yang dihapus tidak ikut dinilai, dan skor yang sudah dihitung harus dihitung ulang. Menghapus soal dari bank soal di sebuah tryout juga mencabut catatan pemakaiannya di bank soal.
- Editor soal mendukung tebal, miring, daftar, tabel, rumus LaTeX, dan unggah gambar; tanda lain tampil apa adanya, misalnya `2*3*4` dan `- 5`. Pratinjaunya langsung, beserta kuncinya, dan selebar ponsel supaya lipatan rumus dan tabelnya sama dengan yang dilihat peserta. Tabel yang kata atau angkanya tidak muat berjajar mengecil seluruhnya (`tabel_muat.dart`), supaya angka ribuan tidak terbelah. Gambar dari situs lain ditolak saat disimpan, karena tidak tampil bagi peserta. Gambar yang diunggah harus JPEG, PNG, atau WebP; foto yang besar diperkecil otomatis, dan soalnya baru bisa disimpan sesudah unggahannya selesai. Di atas formulirnya tertulis akibat menyunting tryout yang sudah terbit, dan bahwa soalnya salinan bila berasal dari bank soal. **Simpan & tambah lagi** membuka soal baru dengan bacaan dan tipe yang sama. Dua admin yang membuka soal yang sama tidak saling mengembalikan urutannya, dan soal yang sudah dihapus tidak hidup lagi karena disimpan. **Sebelumnya**, **Berikutnya**, daftar nomor, dan **Simpan & berikutnya** membuka soal lain di subtes yang sama tanpa kembali ke daftar.
- Tab Hasil: jumlah benar per subtes, subtes yang sedang dikerjakan tiap peserta, **Hitung skor** atau **Hitung ulang skor** (setelah kunci diperbaiki), **Unduh CSV**, dan bantuan untuk peserta yang mengalami kendala (bagian 7). Tabel bisa dicari menurut nama atau sekolah, difilter dengan **Belum selesai** atau **Ada pelanggaran**, dan diurutkan dengan mengetuk judul kolom **#**, **Nama**, **Skor**, **Benar**, atau **Pelanggaran**. Kelima kolom itu ada di depan, jadi di laptop terlihat tanpa menggeser tabel; sesudahnya sekolah atau kampus dan tiap subtes. Tombol bantuan ada di awal sel nama. Kolom **#** selalu menunjukkan peringkat, apa pun urutan tabel: peserta yang skor dan jumlah benarnya sama berbagi nomor (1, 2, 2, 4), dan peserta tanpa hasil bertanda "-". Peserta dihitung selesai bila sudah mengerjakan semua subtes yang ada di tryout sekarang, jadi subtes yang ditambahkan belakangan membuatnya belum selesai lagi. Penjelasan cara skor dihitung ada di balik ikon info **Cara skor dihitung**.
- **Coba sebagai peserta** kapan saja. Percobaan admin tidak ikut dinilai. Sesudah memperbaiki soal, **Ulangi percobaan** di halaman tryout menghapus jawaban percobaanmu supaya kamu bisa mencoba lagi dari awal, juga setelah tryout ditutup.
- **Hapus tryout** di tab Pengaturan menghapus tryout beserta soal, bacaan, gambar, dan percobaan admin. Server memeriksanya dulu: tryout yang sudah dikerjakan peserta tidak bisa dihapus.

### Bank soal

Tentor menulis soal untuk mapel slotnya; admin meninjau, meminta revisi, menyetujui, dan menyalin soal yang disetujui ke tryout (gambar ikut disalin otomatis). Admin juga bisa menulis soal sendiri (**Soal baru**).

- Halaman utama berisi satu kartu per mapel dengan kotak bernomor untuk setiap soal, termasuk draf. Warna dan ikon kotak menunjukkan status, dan titik berarti soal sudah dipakai di tryout. Nomor dihitung menurut waktu soal dibuat dan tidak disimpan, jadi bergeser bila soal sebelumnya dihapus.
- Filter status dan pemakaian memudarkan nomor yang tidak cocok. Kolom cari mencocokkan teks soal dan nama penulis, dan menampilkan hasilnya sebagai daftar dari semua mapel.
- Judul kartu membuka daftar soal satu mapel (`/admin/bank-soal` dengan query `mapel`), tempat mencentang soal yang disetujui untuk **Salin ke tryout**. Centang tetap ada saat berpindah mapel. Subtes tujuan dipilih otomatis menurut mapel.
- Halaman **Tinjau soal** punya panel nomor, **Sebelumnya**, **Berikutnya**, dan tombol panah keyboard. **Setujui & berikutnya** membuka soal berikutnya yang masih menunggu keputusan admin dan cocok dengan filter. Bagian "Dipakai di" menyebut tryout, subtes, dan nomor yang memakai soal itu, dan membukanya di editor tryout. Soal yang belum dipakai bisa dihapus, kecuali draf tentor.
- Soal di tryout adalah salinan. Mengubah soal di bank soal tidak mengubah salinannya, dan **Ubah isi** mengingatkan itu bila soalnya sudah dipakai.
- Semua nomor, jumlah, dan filter dihitung di peramban dari satu kueri yang memuat paling banyak 1000 soal (A-188).

Detailnya ada di panduan admin bagian 15.

### Pengguna

Menu **Pengguna** mencari pengguna menurut nama, sekolah, kampus dan prodi, kota, negara, email, nomor WhatsApp, dan Instagram (status pendidikan hanya bila seluruh kata carinya cocok di sana), memfilter menurut peran akun (**Anggota**, **Admin**), profil, dan pendaftarannya, dan mengubah peran akun itu. Akun yang belum melengkapi profil tidak ada di sini, karena dokumen `pengguna/{uid}` baru dibuat saat itu. Program di filter berurutan dari yang terbaru, dan yang tidak sedang terbit diberi keterangan statusnya. Di bawah lebar 600 px filternya dilipat di balik tombol **Filter**. Pencarian dan filter diingat di `filterPenggunaProvider` sampai keluar, berganti akun, atau tabnya dimuat ulang; sengaja tidak ditulis di alamat halaman, karena nama dan email yang dicari akan tersimpan di riwayat browser. Satu pendaftaran dibuka lewat `?tab=pendaftar&bagian=<peran>/<uid>` di editor program. Tiap baris menampilkan kontak dan baris kedua berisi status, sekolah atau kampus, kelas, dan kota, supaya nama yang mirip mudah dibedakan. Dari sinilah admin tambahan diangkat; satu-satunya admin tidak bisa diturunkan dari sini. **Ekspor** membuat berkas Excel, dengan atau tanpa foto (panduan admin bagian 22).

### Alumni (Konsultasi Jurusan)

Menu **Alumni** mengelola satu direktori global berisi alumni dan konselor jurusan: foto, nama, kampus, fakultas, jurusan, program studi, kontak opsional (nomor WhatsApp, email, username Instagram, username TikTok; boleh kosong semua, A-180), dan label. Menambah orang wajib mencentang persetujuan, dan tanggalnya dicatat. Kampus ditulis dengan nama lengkapnya; singkatan yang lazim (ITB, UNAIR, UPN) tetap menemukannya di pencarian, lewat daftar di `lib/util/bimbel/saring_alumni.dart` (A-204). Kampus yang belum ada di daftar itu hanya ditemukan lewat nama yang tertulis. Direktori tampil di program bimbel dan seminar yang mencentang **Aktifkan Konsultasi Jurusan** (saat membuat program atau di langkah **Info**). Data ditulis langsung lewat rules (hanya admin); foto disimpan di Storage `alumni/{id}/`. Di emulator, menyimpan orang dengan foto ditolak karena URL unduhan emulator berawalan `http://` sedangkan rules dan kontrak mewajibkan `https://`; uji foto di program uji produksi. Detailnya ada di panduan admin bagian 19.

## 4. Anggota program

### Pendaftaran

- Halaman program (`/program/<id>`) menampilkan struktur program dan tiga kartu peran dengan aturan, kuota, dan panduannya. Tombolnya berbunyi "Daftar sebagai Peserta", "Daftar sebagai Tentor", atau "Daftar sebagai Fasilitator" (untuk seminar "Daftar seminar"); sesudah mendaftar tersedia **Ubah data** dan **Batalkan pendaftaran**. Yang masih menunggu bisa membatalkan kapan saja selama program terbit; yang langsung diterima hanya selama pendaftaran dibuka. Kuota hanya membatasi pendaftar baru, jadi kedua tombol itu tetap ada saat kuota penuh (A-198). Sebelum membatalkan, dialognya menyebut bahwa jawaban dan berkasnya ikut terhapus dan apakah orangnya masih bisa mendaftar lagi: sampai tanggal berapa, atau tidak karena pendaftarannya ditutup atau kuotanya penuh (`teksDaftarLagi`, A-199).
- Satu akun hanya bisa terdaftar di satu program bimbel yang masih berjalan, dan dengan satu peran. Seminar tidak ikut aturan ini. Yang membuka formulir selagi masih terdaftar di bimbel lain diberi tahu sebelum mengisi apa pun, dengan tombol **Ke beranda** dan **Buka Data saya**. Yang mendaftar di program berikutnya membaca di atas tombol kirim bahwa beranda, jadwal, peringkat, dan perpustakaannya berpindah ke program baru. Peringkat akhir dan perpustakaan program lamanya tetap terbuka dari halaman program itu (**Peringkat akhir**, **Perpustakaan**).
- Pendaftar yang membuka formulir peran lain melihat cara menggantinya: selama menunggu **Buka pendaftaranku** (lalu **Batalkan pendaftaran**), sesudah diterima **Buka Data saya** (lalu **Keluar dari program**, yang menghapus semua datanya di program itu). Bila peran yang dituju sedang tidak dibuka, kuotanya penuh, atau tidak menerima statusnya, formulir hanya menjelaskan sebabnya.
- Data diri tidak diisi ulang: server menyalin profil ke pendaftaran. Formulir menampilkannya terkunci di bagian **Data dari profil** (kotak **Data profil** dan **Data status**) dengan tombol **Ubah di profil**; profil yang belum lengkap atau Foto Profil yang belum ada memblokir kirim dengan tombol **Lengkapi di profil**. Foto Profil disalin server ke pendaftaran bimbel dan hanya terlihat oleh pemilik dan admin. Semua peran menyetujui kebijakan privasi versi terbaru di formulir.
- Admin menentukan status pendidikan yang diterima per peran. Pendaftar baru dengan status di luar daftar ditolak; daftar kosong berarti pendaftaran belum dibuka. Halaman program menampilkan "Untuk: ..." beserta status yang diterima.
- Isian yang belum lengkap baru ditandai merah sesudah kiriman pertama ditolak. Halaman lalu menggulir ke isian pertama yang salah, dan tiap baris daftar di atas tombol kirim membawa ke isiannya. Kalimat di bawah isian pendek, misalnya "Wajib diisi."; nama pertanyaannya disebut di daftar itu (A-198).
- Peserta bimbel menyetujui rekaman kelas dan kontrak belajar. Pendaftar di bawah 18 tahun mencentang satu persetujuan bahwa orang tua atau wali sudah mengizinkan.
- Tentor dan fasilitator mengisi pilihan mapel (1 sampai 3, urutan centang menjadi Pilihan 1, 2, dan 3; Pilihan 1 adalah pilihan utama dan diutamakan panitia), pengalaman (opsional), kesanggupan mengikuti seluruh rangkaian, dan persetujuan tampil di tim pengajar dan rekaman. Izin tampil di tim pengajar tidak wajib: tanpa izin, yang terlihat akun lain hanya nama depan dan inisialnya, dan izin yang diubah lewat **Ubah data** langsung berlaku di kelas yang ia pegang (A-219). Semua centang di **Ubah data** mulai kosong; bila izin itu pernah diberikan, keterangannya tertulis di bawah pilihannya, dan layar sesudah menyimpan menyebut bila izinnya berubah. Kampus, program studi, dan tahun masuk diambil dari profil. Mapel yang sudah dihapus panitia dilepas dari pilihannya, dan formulirnya memberi tahu.
- **Pertanyaan dari panitia**: sampai 15 per peran, paling banyak 5 di antaranya unggahan. Jenisnya teks (sampai 3000 karakter), pilihan (2 sampai 20 opsi), unggah gambar (JPG, PNG, atau WebP), dan unggah PDF; 2 MB per berkas dan 8 MB sekali kirim. Tiap pertanyaan boleh punya keterangan dengan alamat web yang bisa diketuk dan gambar penjelas. Syarat seperti bukti mengikuti akun media sosial dibuat lewat pertanyaan unggahan. Program bimbel baru berisi pertanyaan "Surat motivasi" yang bisa diubah atau dihapus.
- Draf formulir (jawaban khusus program saja, bukan data akun, berkas, atau centang persetujuan) dipulihkan di browser yang sama, dan keterangan di atas formulir menyebut apa yang perlu diisi lagi. Umurnya paling lama 7 hari; yang lebih tua dibuang saat portal dibuka, juga bila formulirnya tidak pernah dibuka lagi. Di **Ubah data**, draf yang lebih lama dari kiriman terakhir, misalnya kiriman dari ponsel lain, tidak dipakai, dan **Hapus draf** mengembalikan isian ke data yang tersimpan (A-198).
- Pendaftaran diproses fungsi `daftarProgram`, yang menjaga periode, kuota, kunci satu program, kelengkapan profil, status yang diterima, dan validasi jawaban. Peserta bisa mengubah data atau membatalkan selama panitia belum memutuskan.
- Seminar: pendaftaran untuk peserta saja dengan syarat profil, status, dan pertanyaan yang sama; foto tidak disalin ke pendaftaran seminar; seleksi otomatis atau manual sesuai pengaturan admin. Selama absen seminar dibuka, orang yang belum terdaftar bisa daftar di tempat walau periode pendaftaran sudah lewat (kuota dan semua syarat tetap berlaku), lalu kembali ke halaman absen. Bila pendaftarannya tersimpan tetapi jawaban servernya hilang, layarnya menulis "Kamu sudah terdaftar di seminar ini." dengan tombol **Absen sekarang** (A-198). Halaman seminar menampilkan kartu absen (tombol **Absen**, atau jam hadir bila sudah tercatat). `/daftar` dan beranda anggota menampilkan spanduk untuk seminar yang absennya sedang dibuka, serta kartu **Seminar** berisi seminar yang didaftar (dengan statusnya) dan yang pendaftarannya dibuka atau akan dibuka. Sesudah panitia menandainya selesai, seminar tetap ada di kartu itu bagi yang tercatat hadir, sebagai jalan ke sertifikatnya, dan hilang bagi yang lain. Halaman program dan `/absen` lalu menulis bahwa seminarnya sudah selesai (A-199).

### Beranda sesuai peran

Beranda anggota (`/beranda`) bergantung pada keadaan akun: belum terdaftar, menunggu keputusan, diterima tetapi belum berkelas atau belum ditempatkan, program selesai, atau beranda lengkap.

- Absen seminar yang sedang dibuka tampil sebagai spanduk tepat di bawah kepala setiap beranda (peserta, tentor, fasilitator, dan `/beranda` tanpa keanggotaan lengkap). Bila beberapa seminar dibuka bersamaan, spanduknya digabung dengan satu tombol **Absen** per seminar.
- Menunggu keputusan, atau diterima tetapi belum berkelas atau belum ditempatkan: kartunya menyebut program, peran, dan catatan panitia. Selama menunggu, catatan itu menjadikan **Ubah data** tombol utama bila pendaftarannya masih dibuka. Yang baru diterima membaca "Kamu diterima!" (staf: "Kamu diterima sebagai tentor" atau "fasilitator"), dengan tombol pesan penerimaan dan jalan ke halaman program beserta panduannya.
- Program selesai: peringkat akhir, perpustakaan, sertifikat, dan **Daftar program baru**. Pendaftar yang tidak sempat diputuskan sampai programnya berakhir hanya melihat penjelasannya dan **Daftar program baru**.
- Peserta: kartu utama berisi satu pertemuan kelasnya (hitung mundur dan tombol **Buka Google Meet**, atau **Buka Zoom** menurut tautannya, yang aktif 15 menit sebelum mulai), kartu **Konsultasi Jurusan** bila ada, panduan program sampai pertemuan pertamanya selesai, kartu **Kelas yang bisa kamu kejar** bila ada, baris **Kelas lain sedang berlangsung** yang terlipat (boleh ikut dan absen, ditandai lintas kelas; ringkasannya menyebut bila absen terbuka), satu kartu **Poin dan peringkat** (ubin poin dan hadir, posisi dan urutan kelas sendiri, tujuh ikon **Lencana** dengan jumlah yang diraih dan lencana yang paling dekat, lalu tiga **Poin terbaru**; klasemen kelas, deskripsi lencana, dan ringkasan per sumber ada di `/peringkat` dan `/peringkat/riwayat`), jadwal terdekat, tim pengajar menurut urutan mapel, rekaman terbaru, cara absen, dan sesudah pertemuan pertama panduan program.
  - Kartu utamanya memilih kelas yang sedang berlangsung, lalu yang tautan Meet-nya sudah bisa dibuka, lalu yang absennya masih dibuka, lalu yang terdekat. Judulnya mengikuti: "Pertemuan sekarang", "Absen masih dibuka", atau "Pertemuan berikutnya". Kelas yang sudah selesai dan sudah diabsen tidak ditampilkan lagi (`rencanaKelasSendiri`).
  - Pertemuan yang sudah diabsen menulis "Kamu sudah absen" beserta waktunya di tempat tombol **Absen**, di beranda dan di halaman pertemuan. Yang abstraknya sudah diterima menulis "Poin sudah didapat dari abstrak" (`aksiAbsen`).
  - **Kelas yang bisa kamu kejar** menyebut abstrak yang ditolak dan kelas terlewat yang rekamannya sudah ada, dengan batas kirimnya: tiga teratas, dan sisanya lewat **Tampilkan semua** di kartu yang sama. Mengetuk satu baris membuka halaman pertemuan, tempat abstrak dikirim. Hasil tinjauan abstrak tidak dikirim lewat kabar, jadi kartu ini satu-satunya tandanya di beranda. Kelas terlewat tidak disebut bila abstrak tidak bernilai poin, atau bila pesertanya sudah hadir di kelas lain untuk mapel dan fase yang sama. Selama absen sebuah kelas masih terbuka, kelas itu belum masuk kartu ini: tombol **Absen**-nya ada di kartu utama atau di **Jadwal terdekat** (`kelasBisaDikejar`).
- Tentor: slot mengajar dengan pertemuan per fase (jadwal, status, materi, rekaman, jumlah hadir), tombol Meet mulai 24 jam sebelum kelasnya sampai kelasnya selesai, **Lihat detail** ke halaman pertemuan, **Kelola materi** (tautan, catatan Markdown, atau berkas; tautan Meet atau Zoom rapat ditolak; materi tentor lain hanya bisa diubah dan dihapus panitia), ringkasan soal, dan panduan tentor (terlipat, dibuka dengan ketukan). Bila tautan Meet-nya belum dipasang, kartunya menulis "Tautan Meet belum diisi" dan meminta tentor menghubungi fasilitator kelas itu.
- Fasilitator: kepala beranda berjudul nama program, daftar periksa per pertemuan (jadwal, tautan Meet, rekaman, absen, bonus, abstrak menunggu), tombol **Buka layar QR** (sesudah program berakhir **Lihat daftar hadir**), tombol **Geser jadwal** (selama absen pertemuan itu belum pernah dibuka dan belum ada absen), dan panduan fasilitator. Kartunya urut: yang absennya terbuka atau yang hari ini dan belum selesai, yang selesai hari ini, yang akan datang, lalu hari-hari sebelumnya (`urutPertemuanBeranda`). Abstrak peserta yang sudah tercatat hadir tidak dihitung menunggu.

Bila program mencentang Konsultasi Jurusan, ketiga beranda menampilkan kartu **Konsultasi Jurusan** yang membuka `/konsultasi`: konselor jurusan di atas, alumni di bawah, dengan pencarian dan filter kampus serta jurusan. Hanya kartu di dekat layar yang dibangun, jadi fotonya dimuat sambil digulir (A-204). Tiap kontak yang diisi admin menjadi tombol: **Chat WhatsApp** membuka `wa.me` dengan pesan pembuka yang masih bisa diubah, **Email** membuka aplikasi email dengan pesan yang sama, **Instagram** dan **TikTok** membuka halaman profilnya. Tanpa kontak, kartu menulis "Kontak belum tersedia." (A-180).

Peserta seminar yang diterima di seminar yang mencentang Konsultasi Jurusan (A-179) membuka halaman yang sama lewat tombol **Konsultasi Jurusan** di kartu **Seminar** (beranda dan `/daftar`). Peserta seminar tidak punya keanggotaan, jadi sebelum membaca direktori portal menulis penunjuk `konsultasiSeminar/{uid}` ke seminar itu; rules memeriksa ulang pendaftaran `diterima` dan centang seminarnya. Bila ada beberapa seminar seperti itu, yang dibuat paling akhir yang dipakai. Selama pendaftarannya masih menunggu, halaman itu menyebut seminarnya dan bahwa panitia masih meninjau (A-200). Pesan pembuka WhatsApp menyebut peran **peserta** dan judul seminarnya.

Pertemuan yang digeser lewat `kelolaPresensi.geserJadwal` (fasilitator slot atau admin, dengan alasan 5 sampai 200 karakter) bertanda **Jadwal digeser** dengan jadwal semula dan alasannya di kartu beranda, di `/jadwal`, dan di halaman pertemuannya, selama jadwalnya belum diubah lagi. Admin melihatnya di langkah **Jadwal** (tanda **Digeser** dan riwayat di dialog sel) dan di rincian baris langkah **Pemantauan**. Alasan terbaca semua akun yang sudah terverifikasi. Langkah-langkahnya ada di [panduan admin bagian 8.1](panduan-admin-bimbel.md#81-geser-jadwal-dengan-alasan).

`/jadwal` mengelompokkan pertemuan per fase lalu per mapel. Mapel urut menurut pertemuan paling awal yang lolos filter, jadi peserta yang melihat kelasnya sendiri membaca jadwalnya urut tanggal; yang belum dijadwalkan di akhir. Dengan filter satu kelas barisnya ringkas: tanpa nama kelas dan tanda "Kelasmu", dengan panah ke halaman pertemuan di ujungnya. Baris itu sendiri tidak berperan tombol bagi pembaca layar, karena memuat tombol Meet. Sesudah program berakhir halaman ini menulis "Program ini sudah selesai.", label "Lintas kelas, boleh ikut" hilang, dan tombol layar QR di halaman pertemuan menjadi **Lihat daftar hadir** (admin: **Lihat daftar hadir dan abstrak**).

Kartu abstrak di halaman pertemuan tampil bagi peserta kelas itu yang tidak hadir, sejak kelasnya selesai. Selama rekamannya belum dipasang, kartu itu menyebut poin dan batas kirimnya tanpa kolom isian (tidak tampil bila abstrak tidak bernilai poin atau absennya masih terbuka). Batasnya masa abstrak sesudah kelas selesai atau akhir program, mana yang lebih dulu (`batasKirimAbstrak`), dan abstrak yang tidak bisa diubah lagi selalu disertai alasannya (`alasanTidakBisaKirim`). Abstrak yang sudah dikirim tetap tampil di sana sesudah pesertanya dipindah ke kelas lain, beserta catatan peninjaunya, tetapi tidak bisa diubah lagi.

Di ponsel, halaman program (`/program/<id>`) menaruh aksi utamanya (**Pilih peran**, **Daftar sekarang**, atau **Absen sekarang**) di bilah bawah yang menempel, dan deskripsi panjang dilipat beberapa baris dengan tombol **Selengkapnya**.

Semua anggota memakai `/jadwal` (jadwal kedua kelas dengan kelas sendiri disorot; peserta mulai dari kelasnya sendiri dan fase yang sedang berjalan, dengan pilihan **Semua kelas** dan chip **Semua fase**), `/perpustakaan` (rekaman, materi, dan daftar hadir, dikelompokkan menurut mapel, kelas, atau fase), `/peringkat` (**Semua** atau per kelas, baris "Kamu", dan klasemen kelas), dan halaman pertemuan (peserta mendapat tombol **Absen** di sana selama absen terbuka).

### Kabar

Lonceng di bilah atas menghitung kabar terbit yang masih tayang dan dimulai sesudah `bacaanKabar.terakhirDilihat`; membuka `/kabar` menandai semuanya sudah dilihat, termasuk kabar yang datang selagi halamannya terbuka, kecuali bila halamannya masih kosong. Kabar program yang terbit sebelum orangnya diterima dihitung sejak ia diterima (A-217). Halaman itu memuat kabar umum dan kabar program dari keanggotaan diterima, difilter menurut sasaran peran dan kelas, terbaru di atas. Survei sertifikat seminar baru terlihat sesudah hadirnya tercatat. Kabar `popup` tampil sebagai dialog satu per satu (yang mulai paling awal dulu) hanya di halaman anggota (`/beranda`, `/jadwal`, `/perpustakaan`, `/peringkat`, `/konsultasi`, `/daftar`, `/program/<id>`, `/kabar`, `/sertifikat`), tidak saat mengerjakan tryout, mengisi formulir pendaftaran, absen, atau di halaman admin; popup yang tertunda muncul di halaman berikutnya. Popup info hilang setelah **Mengerti** (tercatat di `bacaanKabar.dikonfirmasi` beserta waktu terbitnya, jadi kabar yang ditarik lalu diterbitkan lagi tampil sekali lagi); popup formulir kembali setiap sesi sampai diisi, dan **Nanti** hanya menundanya di sesi itu. Bila beberapa popup mengantre, **Lewati semua** menutup yang sedang tampil dan menahan yang sedang antre selama sesi itu tanpa mencatat apa pun; popup yang terbit sesudahnya tetap muncul. Pesan penerimaan program yang sudah selesai tidak muncul lagi dan tidak dihitung lonceng, tetapi tetap bisa dibaca di `/kabar` (A-199). Formulir yang isiannya sudah diubah meminta konfirmasi sebelum ditutup (ketuk di luar, Esc, **Tutup**, **Nanti**, atau Kembali di browser). Formulir dikirim lewat `kelolaKabar.jawab`: pertanyaan bersyarat yang tersembunyi tidak dikirim, dan berkas (PDF paling besar 2 MB, atau JPG, PNG, dan WebP yang diperkecil dulu di browser) dikirim sebagai base64. Pilihan berkas yang ditolak selagi berkas sebelumnya masih ada hanya menjadi catatan dan tidak menahan kiriman. Dialognya mengikuti `keadaanKabarProvider`: formulir yang diubah panitia selagi terbuka memuat pertanyaan terbaru dengan isian yang masih cocok, dan kabar yang ditarik menutup formulirnya tanpa membuang isian (A-218). **Ubah jawaban** tersedia selama formulir dibuka. Beranda peserta, tentor, dan fasilitator, juga kartu penjelasan di `/beranda` (mis. pendaftaran yang sedang ditinjau atau program selesai), memuat kartu **Kabar terbaru**: paling banyak tiga kabar terbaru dengan penanda **Baru** menurut aturan lonceng; mengetuk kabar atau **Lihat semua kabar** membuka `/kabar`, dan kartu ini tidak menandai kabar sudah dilihat. Kartu tidak tampil selama kabar dimuat, saat gagal dimuat, atau bila belum ada kabar. Cara admin menyusun kabar ada di [panduan admin bagian 20](panduan-admin-bimbel.md#20-kabar-dan-formulir).

### Sertifikat

Sertifikat dibuat panitia di luar portal (Canva) dari data yang disiapkan di langkah **Sertifikat** editor program ([panduan admin bagian 21](panduan-admin-bimbel.md#21-sertifikat)). Setiap sertifikat punya kode 12 karakter yang dicetak sebagai QR berisi `https://kertas-kosong-portal.web.app/v/XXXX-XXXX-XXXX`. Kode yang diketik boleh huruf kecil, berspasi, atau berstrip; huruf O dibaca angka 0, I dan L dibaca 1.

- `/v/<kode>` membaca `verifikasi/{kode}` tanpa login dan menampilkan **Sertifikat sah**, **Sertifikat dicabut** (dengan tanggal dicabut, tanpa alasan), atau **Dokumen tidak ditemukan**. `/v` meminta kode lalu **Periksa**.
- `/sertifikat` (menu akun **Sertifikat saya**) memuat sertifikat milik sendiri, terbaru dulu (kueri `sertifikatSaya`). Kartu yang sama tampil di `/program/<id>` dan di kartu program selesai di `/beranda`; peserta seminar sampai ke sana lewat kartu **Seminar** di berandanya. **Buka sertifikat** meminta tautan berkas lewat `kelolaKabar.sertifikatBuka` lalu membukanya di tab baru; bila peramban menahan tab baru, **Buka lagi** di pesan bawah membukanya dengan ketukan baru.
- Sertifikat terkunci bila dicabut, bila panitia belum menyalakan **Sertifikat bisa dibuka**, bila tautan berkas belum ditempel, atau bila formulir kabar program yang ditandai **Wajib diisi sebelum sertifikat dibuka** belum diisi. Untuk yang terakhir tombolnya menjadi **Isi survei dulu**, yang membuka formulir itu; setelah sekali lolos, sertifikat tidak menunggu survei lagi. Bila surveinya sudah ditutup sebelum diisi, kartunya menyebut judulnya dan meminta pemegang menghubungi panitia. Orang yang pendaftarannya tidak lagi diterima tidak diminta mengisi survei (A-203). Server memeriksa ulang semua syarat ini.
- Tautan berkas tidak pernah dibaca langsung dari Firestore dan tidak ikut di **Data saya**. **Keluar dari program** dan **Hapus akun saya** ikut menghapus sertifikat orang itu, sehingga kodenya tampil tidak ditemukan.

### Absen

Peserta absen dengan memindai QR di layar fasilitator memakai kamera ponsel (tautan `/absen` terbuka dan langsung mengirim), atau dengan tombol **Absen** di beranda dan mengetik kode 6 digit. Membuka halaman absen untuk pertemuan yang sudah diabsen menampilkan waktunya, bukan kolom kode. Tentor, fasilitator, dan pendaftar yang masih menunggu langsung membaca kenapa mereka belum bisa absen (A-200). Tidak ada pemindai kamera di dalam portal: header `Permissions-Policy` memblokir kamera, jadi pindai dengan aplikasi kamera ponsel. Aturan kode dan batasnya ada di bagian 11 dan di [architecture.md](architecture.md).

Absen seminar memakai halaman yang sama tanpa parameter `s`: QR di layar panitia membuka `/absen?p=<id>&k=<token>`, dan `/absen?p=<id>` meminta kode 6 digit. Hasilnya hanya waktu hadir, tanpa poin dan peringkat. Akun yang belum terdaftar melihat tombol **Daftar di tempat** selama absen dibuka; setelah formulir terkirim, kode QR tadi dicoba sekali lagi, dan bila kodenya sudah berganti peserta diminta mengetik kode 6 digit yang sedang tampil. Pendaftar yang belum diterima diminta meminta bantuan panitia. Yang sudah tercatat hadir melihat tanggal dan jam hadirnya. `/absen` tanpa `p` juga menampilkan seminar yang absennya sedang dibuka; seminar uji coba hanya bagi admin dan yang mendaftar di sana. Akun admin tidak bisa absen di seminar asli: ia diarahkan ke langkah **Absen** di editornya, dan spanduk seminarnya bertombol **Buka layar QR** (A-200). Kehadiran seminar tampil di **Data saya** dan ikut di berkas unduhannya.

### Soal saya

Tentor memakai `/soal-saya` untuk menulis soal (**Soal baru**, **Simpan draf**, **Ajukan**), membaca catatan revisi dari admin, dan mengajukan ulang. **Soal lain dengan bacaan ini** di soal yang sudah tersimpan membuka soal baru dengan mapel, bacaan, dan kelompok yang sama.

## 5. Pendaftaran seminar dan bimbel: keputusan yang diambil

Pendaftaran pindah dari Google Form ke portal. Keputusan pengurus:

- Seminar dan bimbel didaftarkan lewat portal. Seminar secara bawaan langsung diterima; bimbel diseleksi panitia, dan tentor dan fasilitator selalu diseleksi manual.
- Data diri berasal dari profil akun, sama untuk seminar dan bimbel; bimbel juga menyalin Foto Profil. Syarat khusus program (surat motivasi, bukti mengikuti akun media sosial, twibbon) dibuat sebagai pertanyaan pendaftaran.
- Pembagian kelas (biasanya A dan B) dilakukan admin di portal, jadwal diatur admin, dan siswa melihatnya di portal.
- Sesuai UU Pelindungan Data Pribadi, portal tidak meminta unggahan berkas identitas. Data pendaftar hanya bisa dibaca admin dan pemiliknya.

Masa simpan menurut kebijakan privasi: data pendaftar dan data peserta (termasuk foto, jawaban dan berkas unggahan, absen, poin, dan abstrak) 2 tahun setelah program berakhir (untuk seminar: setelah pendaftaran atau absennya ditutup, mana yang lebih akhir), dan tautan rekaman di portal 12 bulan setelah program berakhir. Nama tentor dan fasilitator di daftar tim pengajar dihapus bersama data peserta itu, dan tautan Meet dihapus begitu program bimbel berakhir. Pemilik data bisa menghapus datanya kapan saja lewat **Data saya**, dan admin menghapus data satu orang lewat **Hapus pendaftar** di langkah **Pendaftar**. Penegakan otomatis dikerjakan fungsi terjadwal `retensi` (harian 03:00 WIB); lihat [rilis-bimbel.md](rilis-bimbel.md).

Data Firestore portal lama (`rekaman`, `kehadiran`, `jadwal_tryout`, `tautan_penting`, `tryout`) masih tersimpan, tetapi terkunci oleh rules dan tidak dipakai portal baru.

## 6. Tipe soal

Format UTBK-SNBT 2026 memakai tiga bentuk soal: pilihan ganda lima opsi, pilihan majemuk kompleks dalam bentuk tabel dua pilihan, dan isian singkat. Portal mendukung ketiganya, ditambah pilihan ganda kompleks berbentuk centang yang banyak dipakai di latihan soal.

| Tipe | Cara menjawab | Dinilai benar jika |
|---|---|---|
| Pilihan ganda | Pilih satu dari A-E | Sama dengan kunci |
| Pilihan ganda kompleks | Centang semua yang benar | Semua pilihan tepat, tidak kurang dan tidak lebih |
| Tabel benar/salah | Setiap pernyataan dijawab dengan salah satu dari dua kolom. Label kolom bisa Benar/Salah, Ya/Tidak, Sesuai/Tidak Sesuai, Mendukung/Tidak Mendukung, atau Fakta/Opini | Semua baris tepat |
| Isian singkat | Ketik angka, kata, atau frasa | Cocok dengan salah satu jawaban yang diterima |

Untuk isian angka, yang dibandingkan adalah nilainya, bukan tulisannya:

| Ditulis | Dibaca |
|---|---|
| "2,5", "2.5", "5/2" | 2,5 |
| "3 1/2" | 3,5 |
| "1.250.000", "1 250 000" | 1250000 |
| "1.250" | 1250 atau 1,25; benar bila salah satunya sama dengan kunci |
| "0,333..." | 0,333 |
| "12 50", "3 5/2", "1,250.5", "5 cm", "25%" | tidak terbaca, dinilai salah |

- Semua bentuk tanda minus dari papan ketik ponsel, Word, atau PDF dibaca sebagai minus.
- Selama mengetik, peserta melihat arti jawabannya di bawah kolom, misalnya "Terbaca sebagai 3,5." Jawaban yang tidak terbaca diberi keterangan merah, dan konfirmasi **Kumpulkan subtes** menyebut nomor soalnya. Peserta tetap bisa mengumpulkan.
- Admin bisa memberi toleransi, misalnya 0,01, dan memasukkan beberapa jawaban yang diterima, satu per baris.
- Setiap kunci harus punya tepat satu arti. Kunci "1.250" ditolak; tulis 1250 atau 1,25. Di bawah kolom kunci tertulis bagaimana tiap baris terbaca.

Isian kata tidak membedakan huruf besar atau kecil, spasi berlebih, bentuk petik, dan titik di akhir. Jadi "Jum’at" sama dengan "Jum'at", dan "surabaya." sama dengan "Surabaya". Bentuk tanda hubung juga tidak dibedakan, tetapi "anak anak" dan "anak-anak" berbeda. Tambahkan variasi seperti itu di baris kunci sendiri.

Cara membaca isian dicatat server di tiap pengerjaan (`pengerjaan.aturanIsian`). Subtes yang dimulai sebelum A-221 tetap dinilai dengan cara lama, juga saat **Hitung ulang skor** ditekan, jadi skor tryout lama tidak berubah. Subtes lama yang dibuka ulang admin memakai cara baru.

Untuk subtes lama itu, kunci angka juga dibaca dengan cara lama. Kunci yang tidak dikenal cara lama, misalnya 1.250.000 atau minus dari Word, dibaca dengan cara baru, supaya kunci yang baru diperbaiki tidak membuat semua jawaban salah. Satu bentuk perlu hati-hati: kunci "3 1/2" di sana tetap berarti 15,5 walau di bawah kolomnya tertulis 3,5. Tulis 3,5 atau 7/2.

Seperti UTBK, setiap soal bernilai 1 atau 0 tanpa nilai minus.

Template UTBK-SNBT 2027 (160 soal, 195 menit, tanpa jeda), mengikuti [paparan resmi SNPMB 2027](https://files.snpmb.id/web2027/Informasi%20SNPMB%202027.pdf). Literasi Ilmu Pengetahuan menggantikan Literasi dalam Bahasa Indonesia (id subtes tetap `lbi`). SNPMB belum mengumumkan waktu per subtes, jadi pembagian waktu 2026 masih dipakai:

| Subtes | Soal | Waktu |
|---|---|---|
| Penalaran Umum (PU) | 30 | 30 menit |
| Pengetahuan dan Pemahaman Umum (PPU) | 20 | 15 menit |
| Pemahaman Bacaan dan Menulis (PBM) | 20 | 25 menit |
| Pengetahuan Kuantitatif (PK) | 20 | 20 menit |
| Literasi Ilmu Pengetahuan (LIP) | 30 | 42,5 menit |
| Literasi dalam Bahasa Inggris | 20 | 20 menit |
| Penalaran Matematika | 20 | 42,5 menit |

Pada 2026, PU dibagi lagi menjadi penalaran induktif, deduktif, dan kuantitatif (masing-masing 10 soal, 10 menit). Pembagian ini bisa dibuat sebagai tiga subtes terpisah jika diperlukan.

### Skor

Jika hasil diatur tampil segera, jumlah benar, salah, dan kosong dihitung saat subtes dikumpulkan. Jika tidak, jumlah itu tidak ditulis sama sekali sampai tryout ditutup dan skor dihitung, karena peserta bisa membaca dokumen sesinya sendiri. Admin pun belum melihatnya selama tryout berjalan, tetapi tetap melihat progres dan pelanggaran. Halaman tryout dan pesan sesudah mengumpulkan memberi tahu peserta bahwa hasilnya diproses setelah tryout ditutup.

Pada kedua metode, **Hitung skor** baru bisa ditekan setelah tryout ditutup. Bila masih ada peserta yang mengerjakan, misalnya karena waktu tutupnya dimajukan, server menolak dan menyebut perkiraan berapa menit lagi.

Setiap tryout memakai satu dari dua metode, dipilih di tab **Pengaturan**. Tryout dari templat UTBK memakai estimasi skala UTBK. Tryout kosong dan tryout sebelum A-189 memakai bobot kesulitan.

#### Estimasi skala UTBK (IRT)

Panitia SBMPTN 2018 menjelaskan penilaian UTBK dalam tiga tahap: jawaban dinilai 1 atau 0, karakteristik soal dianalisis dengan Item Response Theory (IRT) dari jawaban semua peserta, lalu skor dihitung dari karakteristik itu ([pernyataan panitia](https://www.suarasurabaya.net/kelanakota/2018/Sistem-Penilaian-Ujian-Tertulis-SBMPTN-2018-Berbeda/)). Model, parameter soal, dan rumus skalanya tidak dipublikasikan, jadi portal hanya bisa meniru caranya. Skor portal adalah estimasi, bukan skor resmi SNPMB.

Cara portal menghitung satu subtes (`functions/src/irt.ts` dan `olahSkor.ts`):

1. Jawaban semua peserta yang memulai subtes disusun menjadi tabel benar dan salah. Jawaban kosong dihitung salah. Lembar yang kosong seluruhnya tidak ikut kalibrasi dan bernilai 200.
2. Tingkat kesulitan dan daya beda tiap soal diestimasi bersama-sama (MMLE dengan algoritma EM dan prior Bayesian), lalu kemampuan tiap peserta (EAP).
3. Kemampuan diskalakan ke rata-rata 500 dan simpangan baku 100, dibatasi 200 sampai 1000. Angka-angka ini konvensi, bukan ketentuan resmi.

| Peserta subtes | Model | Akibatnya |
|---|---|---|
| 100 atau lebih | IRT dua parameter | jumlah benar yang sama bisa mendapat skor sedikit berbeda |
| 50 sampai 99 | Rasch (satu parameter) | jumlah benar yang sama mendapat skor yang sama |
| kurang dari 50 | tanpa skor skala | hanya jumlah benar, dan skor rata-rata tryout tidak dihitung |

Skor rata-rata adalah rata-rata semua subtes; subtes yang tidak dimulai bernilai 200.

Cara membacanya:

- Skor relatif terhadap peserta tryout itu. Skor dua tryout tidak bisa dibandingkan langsung, dan 500 berarti rata-rata peserta tryout itu, bukan rata-rata nasional.
- Skor tertinggi di tryout biasanya jauh di bawah 1000. Pada simulasi dengan 150 peserta, benar semua di satu subtes biasanya bernilai 740 sampai 790, karena soal dan pesertanya terlalu sedikit untuk membuktikan kemampuan yang lebih tinggi. Di UTBK 2025, skor tertinggi jenjang S1 adalah [819,85](https://momsmoney.kontan.co.id/news/skor-utbk-2025-tertinggi-81985-harapan-dan-peluang-masih-terbuka-lebar).
- Galat satu skor subtes biasanya 40 sampai 70 poin, paling besar pada subtes 20 soal. Selisih kecil antarpeserta tidak bermakna.

**Hitung skor** pada metode ini hanya membuat pratinjau yang dibaca admin (`ujian/{id}/olahan/skor`). Peserta belum melihat apa pun sampai admin menekan **Terbitkan skor**. Pratinjau berstatus:

| Status | Arti |
|---|---|
| Hijau | tidak ada peringatan |
| Kuning | bisa diterbitkan, tetapi baca peringatannya dulu |
| Merah | ada soal yang kuncinya diduga salah, peserta terlalu sedikit, atau perhitungan bermasalah; menerbitkannya butuh konfirmasi ketik |

Skor tidak bisa diterbitkan bila perhitungannya tidak stabil, atau bila kunci dan jawaban berubah sejak pratinjau dibuat. Skor yang sudah terbit tidak berubah saat admin menghitung ulang; yang berubah hanya pratinjaunya. **Tarik skor** menghapus skor dari peserta dan menyisakan jumlah benar. Poin hadiah dan kabar yang sudah dikirim tidak ikut berubah.

Bila hasilnya meragukan, admin menekan **Tahan untuk developer** dan menulis catatan. Developer mengolahnya di komputer:

```sh
# Simpan matriks jawaban tanpa nama beserta catatan admin
node functions/scripts/olah-skor.mjs --ujian=<id> --target=produksi --proyek=<id-proyek> --ambil=matriks.json
# Anulir soal dan hitung ulang, atau pakai skor hasil olahan sendiri; tambahkan --tulis untuk menulis
node functions/scripts/olah-skor.mjs --ujian=<id> --target=produksi --proyek=<id-proyek> --tanpa-soal=<id,id> --catatan="..."
node functions/scripts/olah-skor.mjs --ujian=<id> --target=produksi --proyek=<id-proyek> --masuk=hasil.json --catatan="..."
```

Jalankan `npm --prefix functions run build` dulu, karena skrip memakai hasil kompilasinya. `--tanpa-soal` selalu menghitung dari jawaban asli, jadi sebutkan semua soal yang dianulir, termasuk yang dianulir sebelumnya. Skrip hanya menulis pratinjau baru. Admin tetap yang memeriksa dan menerbitkan.

Menghitung, menerbitkan, menahan, dan menarik skor satu tryout tidak bisa berjalan bersamaan: selagi satu berjalan, yang lain ditolak lewat kunci `ujian/{id}/olahan/kunci`. Kunci dari proses yang mati lepas sendiri sesudah sekitar lima menit.

#### Bobot kesulitan (cara lama)

**Hitung skor** langsung menulis skor pada skala 200-1000 yang terlihat peserta, tanpa pratinjau; dialognya menyebut berapa peserta yang langsung melihatnya. Skor yang sudah tampil bisa ditarik dengan tombol **Tarik skor** di tab Hasil. Bobot setiap soal: `bobot = 0,1 + 0,9 × (1 - p)`, dengan `p` adalah proporsi peserta yang menjawab benar. Ini bukan IRT. Pada simulasi, cara ini lebih jauh dari kemampuan peserta yang sebenarnya daripada estimasi IRT.

Skor rata-rata peserta dihitung dari seluruh subtes tryout. Subtes yang tidak dikerjakan bernilai 200, sama dengan lembar kosong, supaya peserta yang hanya mengerjakan sebagian tidak mengungguli peserta yang mengerjakan semuanya. Bila admin membuka ulang subtes seorang peserta, atau peserta memulai subtes lain di tryout yang dibuka lagi, skor rata-ratanya dihapus sampai skor dihitung ulang. Halaman tryout menjelaskan kenapa skor rata-ratanya tidak ada. Ini berlaku juga pada estimasi skala UTBK.

## 7. Tryout untuk siswa, bantuan, dan pengawasan

### Siswa

- Daftar tryout dengan statusnya: akan dibuka, bisa dikerjakan, sedang dikerjakan, selesai, atau ditutup. Yang sedang dibuka ada di atas (paling cepat ditutup dulu), lalu yang akan dibuka, lalu yang sudah ditutup. Yang ditutup selagi subtesnya masih berjalan naik ke paling atas dengan label "Ditutup, ada subtes yang belum dikumpulkan". Tryout milik program tampil bagi anggotanya yang sudah diterima dan bagi yang pernah mengerjakannya, jadi nilai dan pembahasan angkatan lama tetap bisa dibuka.
- Tentor dan fasilitator membaca "Sedang berlangsung" pada tryout programnya, bukan "Bisa dikerjakan sekarang". Bagi mereka, peserta program lain, dan akun yang belum diterima, halaman tryoutnya menyebut kenapa tidak bisa dikerjakan dan tidak menampilkan tombol **Mulai**.
- Dialog **Mulai** menyebut waktu yang benar-benar didapat. Bila tryout ditutup sebelum durasi subtesnya habis, dialog menyebut sisanya dan waktu tutupnya, supaya peserta bisa menghubungi panitia dulu.
- Kartu subtes yang sedang berjalan menyebut jam berakhirnya. Sesudah waktunya habis tombolnya menjadi **Kumpulkan**. Subtes itu tetap bisa dilanjutkan sampai batasnya sendiri walau tryout sudah ditutup; subtes lain tidak bisa dimulai lagi.
- Sesudah tryout ditutup, subtes yang tidak dikerjakan berlabel "Tidak dikerjakan". Begitu skornya tampil, kartu subtes dan skor rata-ratanya menyebut bahwa subtes itu dihitung 200.
- Halaman pengerjaan bergaya CBT UTBK:
  - hitung mundur berdasarkan jam server; bila jam perangkat berubah selagi mengerjakan, selisihnya diukur ulang;
  - bacaan di samping soal (di HP bisa dilipat);
  - daftar nomor soal, dengan tombol **Kumpulkan subtes** (konfirmasi yang sama dengan tombol di bilah bawah);
  - subtes yang dilanjutkan terbuka di soal sesudah jawaban terakhir;
  - gambar semua soal dimuat lebih dulu, paling banyak 40, supaya tetap tampil bila koneksi putus;
  - tombol Tab melewati jawaban, bilah bawah, lalu daftar soal, dan berpindah soal memindahkan fokus ke judulnya;
  - tanda ragu-ragu;
  - isian angka menampilkan artinya di bawah kolom (bagian 6), dan papan ketik tidak mengoreksi isian sendiri;
  - jawaban tersimpan otomatis; bila gagal, di ponsel tampil ikon awan bertooltip **Gagal menyimpan. Coba lagi** yang mencoba ulang saat diketuk, dan bila koneksi putus, spanduk menyebut banyaknya jawaban yang belum terkirim. Tiap jawaban dikirim sekali, dan dikirim lagi hanya bila diubah atau ditolak;
  - layarnya dijaga tetap menyala, bila browser mengizinkan;
  - pengumpulan otomatis saat waktu habis. Bila panitia menambah waktu selagi jawabannya dikumpulkan, peserta kembali ke soalnya.
- Waktu subtes mulai berjalan hanya lewat tombol **Mulai** di halaman tryout. Alamat pengerjaan yang dibuka dari tautan, atau lewat tombol Kembali, hanya melanjutkan subtes yang sedang berjalan; selain itu yang terbuka halaman tryoutnya.
- Bila jawaban server atas **Mulai** tidak tiba, halaman memintanya lagi sendiri sesudah 15 lalu 30 detik, dan menyebut bahwa waktu subtes mungkin sudah berjalan.
- Subtes yang dikumpulkan dari tab atau perangkat lain, atau diulang panitia, menutup halaman soalnya sendiri. Peserta kembali ke halaman tryout dengan pesan sebabnya.
- Galat memuat daftar atau detail tryout tampil sebagai pesan Indonesia dengan **Coba lagi**; subtes tanpa soal punya tombol kembali ke detail tryout.
- Bila server menolak **Mulai** atau pembahasan (belum dibuka, sudah ditutup, belum dirilis, atau tidak ada), tombolnya **Ke halaman tryout**, tempat keadaannya dijelaskan. **Coba lagi** hanya untuk gangguan jaringan atau server.
- Subtes dikerjakan berurutan. Jika koneksi putus, peserta bisa melanjutkan dengan sisa waktu yang tetap berjalan. Jawaban yang belum terkirim saat waktu habis tidak dinilai.
- Hasil per subtes, dan halaman pembahasan (jawaban peserta, kunci, dan penjelasan) setelah dirilis admin. Sebelum itu halaman tryout menulis "Kunci dan pembahasan belum dirilis panitia." Halaman pembahasan menampilkan kotak nomor per subtes bertanda benar, salah, atau tidak dijawab; mengetuk nomor menggulir ke pembahasannya, dan **Hanya yang salah** menyembunyikan soal yang benar.

### Bantuan saat tryout berjalan

Tombol bantuan di awal sel nama di tab Hasil menjalankan Cloud Function `aturPengerjaan`, hanya untuk admin:

| Tindakan | Untuk | Efek |
|---|---|---|
| Tambah waktu | Subtes yang sedang berjalan | Hitung mundur peserta langsung berubah |
| Buka ulang | Subtes yang selesai atau habis waktunya | Jawaban tetap ada, peserta menekan Lanjutkan. Hitungan pelanggaran menuju batas dimulai lagi dari nol. Subtes lain yang waktunya habis tetapi belum dikumpulkan ikut dikumpulkan |
| Ulang dari awal | Subtes mana pun yang sudah dimulai | Jawaban dihapus, peserta mengulang dengan waktu penuh |

Waktu tidak bisa melewati waktu tutup tryout. Bila tambahannya terpotong karena itu, pesan dan riwayatnya menyebut menit yang benar-benar didapat peserta. Jika tryout sudah tutup, dialog hanya menampilkan riwayat; perpanjang waktu tutupnya dulu di tab Pengaturan. Setiap tindakan dicatat di `sesi.riwayatAdmin` dan terlihat di dialog bantuan. Yang tersimpan kode akun admin, bukan namanya, karena peserta bisa membaca dokumen sesinya sendiri. Setelah membuka ulang subtes pada tryout yang skornya sudah dihitung, tekan **Hitung ulang skor**.

### Pengawasan saat mengerjakan tryout (bisa diatur per tryout)

- Tanda air berisi nama, email, dan waktu peserta di seluruh area soal, sehingga foto atau screenshot yang tersebar bisa dilacak.
- Soal tidak bisa disalin:
  - teks tidak bisa diblok;
  - salin (Ctrl+C) dan klik kanan diblokir;
  - cetak (Ctrl+P) diblokir, dan halaman tetap kosong jika dicetak lewat menu browser.
- Soal ditutup saat peserta pindah tab, pindah aplikasi, atau meninggalkan jendela. Untuk melanjutkan, peserta harus menekan tombol, dan kejadiannya tercatat.
- Dicatat sebagai pelanggaran:
  - pindah tab atau jendela, juga layar ponsel yang mati sendiri: browser melaporkan keduanya sama, jadi di tab Hasil tertulis "Pindah tab atau aplikasi";
  - mencoba menyalin;
  - menekan tombol Print Screen (clipboard juga dikosongkan, jika browser mengizinkan);
  - membuka alat pengembang;
  - keluar dari layar penuh (jika layar penuh diwajibkan).
- Satu perbuatan dicatat sekali: tombol yang ditahan tidak dihitung berulang, dan pindah tab yang sekaligus menutup layar penuh dihitung satu.
- Opsi wajib layar penuh, dan kumpulkan otomatis setelah 3, 5, atau 10 pelanggaran. Subtesnya baru dikumpulkan sesudah jawaban dan catatan yang masih di jalan sampai, atau waktunya habis; selama itu soalnya tertutup. Bila kiriman browser peserta tidak sampai, server mengumpulkannya saat subtes itu dibuka lagi. Subtes yang dibuka ulang admin menghitung dari nol lagi, sedangkan jumlah di tab Hasil tetap lengkap.
- Menyalakan atau menurunkan batas itu selama tryout berjalan meminta konfirmasi: subtes peserta yang catatannya sudah mencapai batas baru langsung dikumpulkan saat dilanjutkan, sedangkan halaman soal yang sedang terbuka tetap memakai batas lama.
- Admin melihat jumlah pelanggaran setiap peserta di tab Hasil (juga di CSV), beserta rincian jenis dan waktu tiap kejadian menurut jam server. Jumlahnya baru bertambah setelah subtes dikumpulkan. Selama peserta masih mengerjakan, ketuk angkanya, juga bila masih 0, untuk melihat catatannya. Yang disimpan 300 kejadian pertama tiap subtes; sesudah itu hanya jumlahnya yang bertambah, dan rinciannya menyebut itu.
- Catatan tidak bisa dihapus peserta: rules hanya mengizinkan jumlahnya bertambah.
- Aturan yang menyala di tryout itu tertulis di Petunjuk dan di dialog **Mulai**, jadi peserta membacanya sebelum waktunya berjalan. Sesudahnya kartu subtes menyebut jumlah pelanggaran yang tercatat di subtes itu; bila batasnya tercapai, ditambah saran menghubungi panitia kalau menurut peserta keliru.

Batasannya: di browser, tangkapan layar tidak bisa diblokir sepenuhnya, karena itu fitur sistem operasi. Begitu juga foto dari HP lain. Pengawasan web menyulitkan, mendeteksi, dan membuat bocoran bisa dilacak. Aplikasi Android yang direncanakan bisa memblokir sepenuhnya lewat `FLAG_SECURE`.

## 8. Keamanan

Gambaran lengkap ada di [architecture.md](architecture.md), bagian Keputusan keamanan. Ringkasnya:

- Soal, kunci, dan bacaan tryout hanya bisa dibaca admin (`firestore.rules`). Peserta menerima soal tanpa kunci lewat Cloud Function `mulaiSubtes`, dan hanya saat subtesnya berjalan.
- Waktu mulai dan batas waktu ditentukan server. Rules menolak jawaban setelah batas waktu (dengan tenggang 5 detik) dan menolak jawaban untuk soal di luar sesinya.
- Jawaban dinilai di server (`kumpulkanSubtes`, `hitungSkor`). Kunci baru dikirim ke peserta lewat `pembahasan` setelah tryout ditutup dan dirilis admin, dan tidak selama subtes peserta itu sendiri masih berjalan. Rincian benar/salah per soal tidak disimpan di dokumen yang bisa dibaca peserta.
- Data program (program, pendaftar, slot, pertemuan, absen, skor, keanggotaan) hanya ditulis lewat Cloud Function. Admin hanya menulis langsung catatan, tautan Meet, rekaman, dan konten sejenis.
- Foto dan berkas jawaban pendaftaran (`foto/{pid}/{uid}/`) dan Foto Profil (`fotoAkun/{uid}/formal`) hanya ditulis dan dibaca server; tidak ada akses langsung dari klien. Gambar penjelas pertanyaan (`pertanyaan/{pid}/`) ditulis admin dan dibaca akun yang sudah masuk.
- Admin ditentukan oleh dokumen `pengguna/{uid}.peran`, bukan custom claim.

Tes otomatisnya ada di `functions/test` dan `apps/portal/test`:

| Tes | Isi | Perintah |
|---|---|---|
| Unit, paritas kontrak, dan dokumen | logika murni, paritas konstanta TypeScript dan Dart, dan klaim dokumen terhadap kode (tanpa emulator) | `npm test` di `functions` |
| Rules dan alur | rules Firestore dan Storage, matriks akses, serta alur fungsi di emulator | `npm run test:emulator` di `functions` |
| Rules saja | matriks akses rules tanpa alur fungsi | `npm run test:rules` di `functions` |
| Uji mutasi rules | melonggarkan rules satu per satu dan memastikan tes gagal | `npm run uji:mutasi` di `functions` |
| Kontrak Dart | membangkitkan `apps/portal/lib/data/bimbel/kontrak.dart` dari `skema.ts` (tambah `-- --cek` untuk memeriksa saja) | `npm run kontrak:dart` di `functions` |
| Portal | analisis statis dan tes widget | `flutter analyze` dan `flutter test` di `apps/portal` |

## 9. Menjalankan di komputer

Kebutuhan:
- Node.js 22;
- Flutter 3.47 atau lebih baru;
- Java 21 (untuk emulator Firestore dan Storage);
- Firebase CLI.

```sh
cd functions && npm install && cd ..
firebase emulators:start --project demo-kertas-kosong
```

Fungsi yang memakai parameter butuh berkas `functions/.env.demo-kertas-kosong` (berisi `MIN_ABSEN=0`), yang sudah masuk git; tanpa itu emulator menunggu input. Di terminal lain:

```sh
cd apps/portal
flutter run -d chrome --dart-define-from-file=env/emulator.json
```

Alamat emulator:

| Layanan | Alamat |
|---|---|
| Emulator UI (data, akun) | http://127.0.0.1:4000 |
| Website | http://127.0.0.1:5002 |
| Portal hasil `flutter build web` | http://127.0.0.1:5007 |

Untuk mencoba sebagai admin:
1. Daftar akun di portal dan verifikasi emailnya.
2. Buka Emulator UI → Firestore → `pengguna/<uid>`.
3. Ubah `peran` menjadi `admin`.

### Satu emulator pada satu waktu

Emulator memakai port tetap (Auth 9099, Firestore 8080, Functions 5001, Storage 9199, Hosting 5002 untuk website dan 5007 untuk portal, UI 4000), jadi hanya satu emulator boleh hidup pada satu waktu, termasuk saat `npm run test:emulator`, `npm run test:rules`, dan `npm run uji:mutasi`. Emulator Firestore dan Storage membutuhkan Java; di Mac dengan Homebrew, atur `JAVA_HOME` ke JDK 21 dan tambahkan `bin`-nya ke `PATH`, lalu kunci pemakaiannya dengan `lockf` (di Linux padanannya `flock`):

```sh
export JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
export PATH="$JAVA_HOME/bin:$PATH"

cd functions
mkdir -p "$HOME/.cache/kertas-kosong-alat/locks"
lsof -nP -iTCP:8080 -iTCP:9099 -iTCP:5001 -iTCP:9199 -iTCP:4000 -iTCP:5002 -iTCP:5007 -sTCP:LISTEN   # harus tidak mencetak apa pun
lockf -k -t 2400 "$HOME/.cache/kertas-kosong-alat/locks/emulator.lock" npm run test:emulator
```

`lockf` membuat proses berikutnya menunggu sampai yang sedang berjalan selesai (batas tunggu 2400 detik pada contoh di atas). Berkas kunci ada di luar folder repo supaya semua worktree memakai kunci yang sama. Pakai `-k`: tanpanya `lockf` menghapus berkas kunci saat selesai, sehingga proses yang sedang menunggu dan proses baru bisa memegang dua berkas berbeda dan berjalan bersamaan. Untuk menjaga agar proses tidak menggantung, bungkus juga dengan `timeout` bila tersedia. `npm test` tidak memerlukan emulator maupun Java.

## 10. Menayangkan

Portal tayang di [portal.kertaskosong.id](https://portal.kertaskosong.id). Alamat lama [kertas-kosong-portal.web.app](https://kertas-kosong-portal.web.app) tetap melayani isi yang sama. Konfigurasi Firebase yang sudah diterapkan:

| Layanan | Pengaturan |
|---|---|
| Paket | Blaze |
| Authentication | Google dan Email/Password, domain portal sudah diizinkan |
| Firestore | `asia-southeast2` |
| Storage | `kertas-kosong.firebasestorage.app`, `asia-southeast2` |
| Hosting | situs `kertas-kosong` (website) dan `kertas-kosong-portal` (portal) |
| Functions | `asia-southeast2`, Node.js 22 |
| App Check | Opsional. Isi `FIREBASE_APP_CHECK_KEY` di `env/produksi.json` untuk mengaktifkan. Portal belum menegakkannya |

Untuk menyiapkan komputer baru:

1. Masuk dengan akun pemilik project: `firebase login`.
2. Salin `apps/portal/env/produksi.contoh.json` menjadi `apps/portal/env/produksi.json`, lalu isi dari Project settings → Your apps → Web app. Berkas ini tidak masuk git dan isinya tidak boleh ditampilkan atau dibagikan.
3. Taruh `secrets/firebase-adminsdk.json` untuk media website.
4. Pasang dependensi: `npm --prefix functions install` dan `npm --prefix apps/web install`.
5. Bangun portal sekali, karena Firebase memeriksa foldernya sebelum deploy:
   ```sh
   cd apps/portal && flutter build web --release --dart-define-from-file=env/produksi.json && cd ../..
   ```

Urutan deploy untuk rilis program bimbel (indeks lebih dulu, lalu fungsi, lalu rules, Storage, dan portal bersamaan, website terakhir), pemeriksaan sebelum dan sesudahnya, dan pembatalannya ada di [rilis-bimbel.md](rilis-bimbel.md). Jangan memakai `firebase deploy --only functions,firestore,storage,hosting` sekaligus untuk rilis itu: rules baru memblokir tulis admin dari portal lama, jadi portal baru harus naik bersamaan dengan rules, dan website baru naik paling akhir.

Admin pertama: masuk ke portal, verifikasi email, lengkapi profil, lalu jalankan:

```sh
node functions/scripts/jadikan-admin.mjs email@contoh.id
```

Setelah itu admin lain bisa diatur dari menu **Pengguna** di portal.

`storage.rules` membaca peran admin dan keanggotaan dari Firestore, jadi service agent Storage butuh peran `roles/firebaserules.firestoreServiceAgent`. Tanpa peran itu, unggah gambar soal dan berkas materi gagal.

Memasukkan banyak soal sekaligus ke bank soal dilakukan dengan `functions/scripts/impor-bank-soal.mjs`. Repo ini publik, jadi naskah soal, kunci, dan gambarnya disimpan di luar repo dan diberikan lewat opsi. Tanpa `--tulis` skrip hanya memeriksa. Skrip aman diulang dan tidak menimpa soal yang sudah disunting di portal:

```sh
node functions/scripts/impor-bank-soal.mjs --naskah=<bank.json> --gambar=<folder> --penulis=<email admin> --target=produksi --proyek=kertas-kosong
```

Jika gambar soal tidak tampil, portal memuatnya lewat elemen `<img>` sebagai cadangan. Untuk performa terbaik, atur CORS bucket Storage seperti dijelaskan di [dokumentasi Firebase](https://firebase.google.com/docs/storage/web/download-files#cors_configuration).

### Versi portal

Halaman **Profil** menampilkan **Versi portal**, nilai `VERSI_PORTAL` yang dibaca saat build (`--dart-define=VERSI_PORTAL=<tanggal-atau-sha>`). Bila tertulis "dev", build tidak membawa versi. Penguji memakainya untuk memastikan build yang tayang. Build produksi dibuat `apps/portal/tool/build-produksi.sh` (hook `predeploy` situs portal), yang mengisi versinya dengan tanggal dan sha pendek (lihat [rilis-bimbel.md](rilis-bimbel.md)).

Skrip yang sama menulis nilai itu ke `versi.json`. Tab yang masih terbuka sesudah rilis membacanya saat aktif lagi (paling sering sekali per 15 menit) dan tiap 30 menit selama terlihat (`PenjagaVersi`, `apps/portal/lib/widget/penjaga_versi.dart`). Bila berbeda, di bawah bilah atas tampil spanduk "Versi baru portal tersedia. Simpan dulu isianmu, lalu muat ulang.":

- **Nanti** menyembunyikannya 3 jam di tab itu. **Muat ulang** bertanya dulu bila ada perubahan yang belum disimpan atau belum terkirim, dan di formulir pendaftaran karena berkas yang baru dipilih perlu dipilih lagi. Portal tidak pernah memuat ulang sendiri.
- Spanduknya tidak tampil di pengerjaan subtes, `/absen`, `/v`, dan layar QR; ia muncul sesudah halaman itu ditinggalkan.
- Build pengembangan ("dev") tidak memeriksa apa pun. Tab yang dibuka sebelum rilis pertama yang memuat fitur ini juga tidak, jadi perlu dimuat ulang sekali dengan tangan.

### Layar muat

Sebelum portal siap, `apps/portal/web/index.html` menampilkan empat tahap yang dijalankan `web/muat.js`: mengunduh portal, menyiapkan tampilan, membuka portal, dan memeriksa akun.

| Keadaan | Yang tampil |
|---|---|
| Sesudah 12 detik | "Koneksimu agak lambat. Tunggu sebentar." |
| Tahap 1 tidak berganti selama 90 detik, atau tahap 2 dan 3 selama 40 detik | Tombol **Muat ulang**, sementara pemuatannya tetap berjalan. Keterangannya hilang lagi bila tahap berikutnya datang |
| Unduhan ditolak, skrip portal galat, atau aplikasinya gagal dijalankan | Pesan gagal dan tombol **Muat ulang** |
| JavaScript dimatikan | Penjelasan di `<noscript>` saja |

Waktu saja tidak pernah berarti gagal: unduhan pertama di jaringan lambat bisa lebih dari satu menit.

### Yang diunduh belakangan

Pembaca Markdown dan rumus kira-kira separuh dari seluruh kode portal, padahal halaman masuk, pendaftaran akun, dan absen tidak memakainya. Karena itu `apps/portal/lib/widget/konten.dart` mengimpor `konten_tampil.dart` dengan `deferred as`, dan hasil kompilasinya menjadi dua berkas (A-229):

| Berkas | Ukuran terkompresi (26 Desember 2026) | Diunduh |
|---|---|---|
| `main.dart.js` | 1,5 MB (sebelumnya 3,0 MB) | sebelum halaman pertama tampil |
| `main.dart.js_1.<sidik>.part.js` | 1,6 MB | dua detik sesudah halaman pertama tampil, atau saat pertama kali ada isi yang memerlukannya |
| Empat font Latin Modern untuk `\text{...}` di rumus | 0,2 MB | bersama bagian di atas |

- `Konten.siapkan()` mengunduhnya satu kali untuk semua; yang gagal bisa diulang. Selama belum siap, `Konten` menampilkan garis abu-abu. Bila gagal, yang tampil kalimatnya dengan **Coba lagi** dan **Muat ulang**.
- Halaman pertama `/absen` dan `/v` tidak memicu unduhan ini, karena sering dibuka banyak orang sekaligus di jaringan yang padat. Begitu juga halaman gerbang yang membawa absen sebagai tujuan (`/masuk?ke=/absen...`): itu yang terbuka bila QR dipindai sebelum masuk.
- Halaman pengerjaan menunggu `Konten.siapkan()` sebelum memanggil `mulaiSubtes`, jadi waktu subtes tidak berjalan selagi soalnya belum bisa tampil. Waktu subtes yang dilanjutkan sudah berjalan: unduhan yang gagal diulang sendiri sampai tiga percobaan, lalu pesannya menyebut waktu itu. Bila unduhannya lama, keterangannya meminta peserta tidak memuat ulang halaman, karena itu mengulang unduhannya dari awal.
- Font rumus yang gagal diunduh tidak menahan isinya; rumusnya memakai huruf cadangan. `Konten.siapkan()` berikutnya meminta lagi font yang gagal, selama bagiannya sendiri juga belum siap.
- Untuk pengembang: tampilkan Markdown dan rumus hanya lewat `Konten`. Satu impor biasa ke `konten_tampil.dart`, `package:gpt_markdown`, atau `package:val_latex_flutter` di tempat lain mengembalikan semuanya ke unduhan pertama; `functions/test/unit/ramping.test.mjs` menolaknya. Di `flutter test` bagian itu sudah tersedia sejak awal (`test/flutter_test_config.dart`); `Konten.aturPemuat` mengujinya selagi diunduh atau gagal.

`apps/portal/tool/ramping.mjs`, yang dipanggil `build-produksi.sh`, mengerjakan sisanya di hasil build:

1. Mengeluarkan font rumus dan font kode dari `assets/FontManifest.json`, karena Flutter mengunduh semua yang tercatat di sana sebelum halaman pertama. Kode di dalam Markdown memakai font portal.
2. Menamai bagiannya menurut isinya. Nama bawaan dart2js selalu sama, jadi tab lama bisa menerima bagian dari rilis yang lain.
3. Mengunduh bagian dari 9 rilis sebelumnya dari portal yang sedang tayang, menurut `bagian.json` di sana, dan membawanya ke build yang baru. Deploy mengganti semua berkas di hosting; tanpa langkah ini, tab yang dibuka sebelum rilis tidak bisa lagi menampilkan isi Markdown. Tab yang lebih tua dari itu menampilkan kalimat gagal dengan **Muat ulang**.

Build gagal, dan deploy batal, bila font atau bagiannya tidak ditemukan, atau bila portal yang tayang tidak bisa dihubungi. Skripnya juga menghapus `build/web` yang belum selesai, jadi build setengah jadi tidak pernah bisa terunggah.

### Pemeriksaan hasil kompilasi

`flutter test` berjalan di Dart VM, jadi tidak melihat cacat yang baru muncul saat Dart dikompilasi menjadi JavaScript. Satu cacat dart2js (Dart 3.13.3) pernah membuat pindai QR absen seminar selalu ditolak: variabel lokal yang dipakai closure, diisi di dalam `try`, `catch`, atau `finally`, lalu dibaca sesudahnya, bisa terbaca dengan isi yang salah. Dua pemeriksaan menjaganya:

- `apps/portal/tool/build-produksi.sh` memindai `main.dart.js` dan bagian yang diunduh belakangan dengan `apps/portal/tool/periksa-kompilasi.mjs`. Bila polanya ditemukan, atau bentuk keluaran dart2js tidak dikenali lagi, build gagal dan deploy batal. Pemindai memakai paket `typescript` milik `functions`, jadi dependensi `functions` harus terpasang, juga di worktree yang dipakai untuk deploy.
- `npm test` di `functions` menolak pola itu di kode Dart portal (`functions/test/unit/periksa-kompilasi.test.mjs`).

Untuk pengembang: kembalikan hasilnya dari fungsi pembantu, atau tangani galat di dalam `catch` lalu `return`. Temuan pemindai yang sudah dicoba di browser dan ternyata tidak salah didaftarkan di `PENGECUALIAN` di berkasnya, dengan alasannya.

### Header hosting

`firebase.json` memberi semua rute portal `Cache-Control: no-cache` dan header keamanan, termasuk `Permissions-Policy` yang menolak kamera, mikrofon, dan lokasi di dalam portal. CSP masih `Content-Security-Policy-Report-Only`, jadi pelanggaran hanya tercatat di konsol browser. Website juga memakai `no-cache` untuk halamannya; hanya berkas ber-hash yang disimpan setahun.

Skrip inline yang tercatat sebagai pelanggaran berasal dari pustaka FlutterFire: `injectSrcScript` di firebase_core_web menambah satu `<script>` berisi `window.ff_trigger_*` untuk setiap layanan Firebase. JANGAN mengganti nama header menjadi `Content-Security-Policy` sebelum SDK Firebase dimuat dari berkas sendiri, karena semua skrip itu akan diblokir dan portal tidak bisa dibuka. Jangan mengizinkannya lewat hash: isinya berubah per layanan, per versi, dan per browser.

Urutan menegakkannya, sesudah peluncuran Januari 2027:

1. Buat berkas modul di `apps/portal/web` yang mengimpor SDK Firebase dengan versi yang sama persis dengan `supportedFirebaseJsSdkVersion` di pustaka, lalu mengisi `window.firebase_core`, `window.firebase_auth`, dan seterusnya. FlutterFire melewati injeksinya bila objek itu sudah ada.
2. `flutter_bootstrap.js` menunggu berkas itu sebelum menjalankan aplikasi.
3. `apps/portal/tool/build-produksi.sh` menolak build bila versinya berbeda dari versi pustaka.
4. Uji masuk Google, tryout, unggah gambar, dan absen di emulator dengan header penegakan.
5. Baru ganti nama headernya di `firebase.json`.

### Backup

Firestore memakai delete protection, Point-in-Time Recovery (7 hari), backup harian (simpan 7 hari), dan backup mingguan (simpan 14 minggu). Akun Auth dan berkas Storage tidak ikut backup Firestore.

Cara memasangnya:

```sh
gcloud firestore databases update --database='(default)' --delete-protection --project kertas-kosong
gcloud firestore databases update --database='(default)' --enable-pitr --project kertas-kosong
gcloud firestore backups schedules create --database='(default)' --recurrence=daily --retention=7d --project kertas-kosong
gcloud firestore backups schedules create --database='(default)' --recurrence=weekly --day-of-week=SUN --retention=14w --project kertas-kosong
```

Pulihkan backup ke database baru, lalu periksa isinya sebelum dipakai:

```sh
gcloud firestore backups list --project kertas-kosong
gcloud firestore databases restore --source-backup=<nama-backup> --destination-database=pemulihan --project kertas-kosong
```

## 11. Absen QR, ringkas

Di layar QR, daftar hadir bisa dicari menurut nama. Peserta sekelas yang nama tampilnya sama ditulis dengan nama yang sedikit lebih panjang dari server (`namaPembedaProvider`, A-215). Bonus yang diubah memunculkan bilah bawah **Simpan bonus** dengan jumlah bonus yang diubah, misalnya "Simpan bonus (3)", dan meninggalkan layar sebelum menyimpan meminta konfirmasi. Angka yang salah menggulir ke barisnya dan menyebut nama pesertanya; belum ada bonus yang terkirim.

Fasilitator membuka absen di layar QR; QR berganti tiap 60 detik (bawaan, diatur di langkah Poin) dan kode 6 digit di bawahnya berganti bersamaan. Server menerima kode jendela sekarang dan sebelumnya, jadi sebuah kode berlaku sekitar 1 sampai 2 menit. Lima kode 6 digit salah berturut-turut mengunci peserta lima menit, dengan paling banyak 15 tebakan per pembukaan; salah memindai QR tidak dihitung. Peserta yang hadir tetap bisa meneruskan tangkapan layar atau membacakan kode selama masih berlaku; ini tidak bisa dicegah sepenuhnya, dan pengendalinya (putar ulang kode, tutup absen, hadir manual, waktu absen di ekspor) dijelaskan di [panduan-admin-bimbel.md](panduan-admin-bimbel.md).

Layar QR kelas dan seminar memakai kendali yang sama, `KendaliQrAbsen` (`apps/portal/lib/halaman/bimbel/fasilitator/kendali_qr_absen.dart`). Daftar kodenya memuat enam jendela dan diambil ulang tiap 3 menit, jadi QR tetap berganti beberapa menit sesudah sambungan putus. Bila pengambilannya gagal, layar memperingatkan sampai pukul berapa kodenya berlaku dan mencoba lagi tiap 8 detik; sesudah kode terakhirnya habis, QR diganti pesan galat dengan **Coba lagi** (A-214). Tampilan yang bergantung pada jam (tombol yang baru boleh ditekan mulai pukul tertentu, program yang berakhir) masuk ke `penandaLayar`: nilainya dibandingkan tiap detik, dan layar dibangun ulang hanya bila nilainya berganti. Ukuran QR di **Mode layar bersama** dihitung di `panel_kode.dart`.

## 12. Rencana berikutnya

1. Impor soal massal dari spreadsheet lewat layar admin (sekarang lewat skrip `functions/scripts/impor-bank-soal.mjs`).
2. Notifikasi email atau WhatsApp saat pendaftaran diterima.
3. Versi Android, notifikasi FCM (pengingat tryout), dan `FLAG_SECURE` di layar tryout.
4. Tegakkan App Check dan CSP. Syarat dan urutan untuk CSP ada di bagian [Header hosting](#header-hosting).

## 13. Istilah baku di layar

Satu hal punya satu nama di semua teks yang dibaca pengguna: layar portal, pesan server, panduan, dan website. Kata di kolom terakhir tidak dipakai untuk hal itu. Tes `functions/test/unit/dokumen.test.mjs` menolak kata lama yang paling sering kembali di teks layar portal, pesan server, dan dokumen.

| Hal | Pakai | Jangan pakai |
|---|---|---|
| Kehadiran yang dicatat lewat QR, kode, atau manual | "absen" | "absensi", "presensi" |
| Status kelas, seminar, atau tryout yang jamnya sedang jalan | "Sedang berlangsung" | "berlangsung" saja, "sedang berjalan" |
| Membaca kode QR dengan kamera | "pindai" | "scan" |
| Masuk ke akun | "masuk" | "login" |
| Aplikasi untuk membuka portal | "browser" | "peramban" |
| Alamat yang bisa dibuka | "tautan" | "link" |
| Pengurus, di teks untuk peserta, tentor, dan fasilitator | "panitia" | "admin" |
| Pilihan untuk menampilkan sebagian daftar | "filter" | "saringan" |
| Latihan UTBK di portal | "tryout" | "ujian" |
| Kunci dan pembahasan yang sudah boleh dilihat peserta | "dirilis" | "dibuka", "tersedia" |
| Siswa SMA, Gap Year, S1, atau S2 di profil | "status pendidikan" | "jenjang" |
| Foto akun yang dipakai di semua pendaftaran | "foto profil", dengan huruf besar hanya di awal kalimat | "Foto Profil" |
| Tombol yang mengunduh tabel | "Unduh CSV", ditambah isinya bila ada dua tombol | "Ekspor CSV" |
| Cara menulis teks tebal, daftar, dan tautan | kalimat `bantuanMarkdown` (`apps/portal/lib/widget/konten.dart`) di bawah kolomnya | "Markdown" |

Pengecualian:

- "Sedang berjalan" tetap dipakai untuk fase dan program menurut rentang tanggalnya. Pilihan filter tryout di panel admin memakai bentuk pendek **Berlangsung**.
- "Admin" tetap dipakai untuk panel admin, peran akun, dan teks yang hanya dibaca admin.
- Tombol **Ekspor** di menu Pengguna tetap, karena berkasnya Excel, atau ZIP berisi Excel dan foto.
- Isian profil berlabel "Nomor WhatsApp", sedangkan teks persetujuan dan kebijakan privasi menyebutnya "nomor HP".
- Nama di kode (koleksi, kolom, rute, callable) tidak ikut berganti, misalnya `/ujian`, `kelolaPresensi`, dan `jenjang`.
- Dokumen untuk pengembang dan penguji, termasuk dokumen ini, boleh memakai "login", "peramban", dan "Markdown". Dokumen juga boleh menulis Foto Profil dengan huruf besar sebagai nama fitur.
- Dua teks website memakai kata lama: kebijakan privasi ("peramban", "tanpa login") mengikuti inventaris data di `functions/src/bimbel/skema.ts`, dan keterangan sumber angka dampak menyebut catatan kehadiran tahun-tahun lalu sebagai "absensi".

## 14. Pesan, keadaan memuat, dan dialog

Semua layar memakai pembantu yang sama, sebagian besar di `apps/portal/lib/widget/umum.dart`. Layar baru memakainya juga, tidak membuat versi sendiri.

| Keadaan | Yang dilihat pengguna | Pembantu |
|---|---|---|
| Tombol selesai bekerja atau gagal | Pesan di bawah layar: 4 detik, atau 6 sampai 15 detik dengan tombol tutup untuk galat. Di halaman dengan bilah tombol sendiri di bawah, pesannya tampil di atas bilah itu, misalnya bilah **Simpan** di editor program dan di tab **Pengaturan** tryout | `tampilkanPesan` (`diAtas`), `PijakanPesan` |
| Halaman atau bagian masih memuat | Kalimat tentang apa yang dimuat. Sesudah 10 detik ditambah "Belum tersambung ke server. Periksa koneksi internetmu. Halaman ini lanjut sendiri setelah tersambung." Isi yang dimuat lewat panggilan fungsi tidak lanjut sendiri, jadi keterangannya cukup bilah di baris berikut | `Memuat`; `lambat: false` untuk panggilan fungsi, kecuali halaman pengerjaan tryout, yang mengulang panggilannya sendiri |
| Gambar di soal, pembahasan, materi, atau pertanyaan formulir belum atau gagal dimuat | "Memuat gambar...", atau "Gambar belum termuat." dengan tombol **Coba lagi**. Dicoba lagi sendiri sesudah 2, 5, dan 15 detik, lalu tiap 30 detik | `GambarJaringan` (`apps/portal/lib/widget/gambar_jaringan.dart`) |
| Panggilan fungsi belum dijawab dalam 15 detik | Bilah di atas layar: "Server belum menjawab. Masih menunggu..." | `pantauPanggilan`, `PenandaLambat` |
| Simpanan langsung ke Firestore belum dijawab dalam 12 detik | "Koneksi terputus. Perubahan ini terkirim sendiri setelah tersambung lagi." Pesannya tidak menyebut simpanan itu gagal. Hasilnya dikabarkan di halaman mana pun begitu server menjawab | `batasiTulis`, `PenjagaTulis`; `pesanGagal` untuk "Gagal menyimpan: ..." |
| Sama, di formulir Profil dan tab **Pengaturan** tryout | Formulirnya menunggu sampai server menjawab, lalu menyelesaikan sisanya sendiri (di Profil: mengirim foto). Di Profil keterangannya menetap di atas tombol simpan: "Koneksi lambat atau terputus. Profilmu tersimpan sendiri begitu tersambung. Jangan tutup tab ini." Halaman Profil boleh ditinggalkan selagi menunggu: isian dan fotonya tetap terkirim, drafnya baru dibuang begitu server menerimanya, dan penolakannya menetap di layar sampai ditutup | `tungguTulis` |
| Sama, di formulir soal, bacaan, materi, dan alumni | Formulirnya terkunci dengan spanduk yang menetap: "Koneksi terputus. Soal ini terkirim sendiri begitu tersambung lagi. Jangan tutup tab ini." Halamannya boleh ditinggalkan, juga dengan membuka Profil atau Kabar di atasnya. Begitu tersimpan formulirnya tertutup sendiri, tetapi halaman di atasnya tetap terbuka. Bila ditolak kuncinya lepas, dan pesannya menetap di layar sampai ditutup | `tungguTulis`, `tungguTeratas`, `HalamanTertunda`, `SpandukTertunda`, `IsianTerkunci` |
| Sama, di dialog tautan Meet dan dialog rekaman | Isian dan tombolnya diganti spanduk yang sama dan **Tutup**. Dialognya boleh ditutup; hasilnya dikabarkan di halaman mana pun begitu server menjawab. Hanya kolom yang diubah yang ditulis | `tungguTulis`, `SpandukTertunda` |
| Berkas materi yang diunggah tidak maju selama 15 detik | "Unggahan belum bergerak. Periksa koneksimu. ..." di bawah batang kemajuan. Unggahannya lanjut sendiri setelah tersambung, dan **Batalkan unggahan** selalu langsung berlaku | `TokenBatal` |
| Materi atau orang di Konsultasi Jurusan dihapus | Berkasnya dihapus lebih dulu, lalu datanya. Bila penghapusan berkasnya gagal atau belum dijawab dalam 12 detik, datanya tetap ada dan **Hapus** bisa ditekan lagi: "Penghapusan berkas belum selesai. ..." Berkasnya masih bisa terhapus sesudah pesan itu, jadi pesannya tidak menyebut berkasnya masih ada | `TulisMateriNyata.hapus`, `hapusAlumni` |
| Berkas dibuka di tab baru sesudah alamatnya diminta ke server | "Berkas dibuka di tab baru. Bila tidak terbuka, tekan Buka lagi." Safari di iPhone bisa menahan tab seperti itu tanpa memberi tahu | `bukaDenganCadangan` |
| Jawaban tryout masih di jalan saat halaman pengerjaannya ditinggalkan | Tab, **Keluar**, dan **Muat ulang** bertanya dulu sampai server menjawab; hanya penolakannya yang dikabarkan, dengan kalimat sendiri karena jawaban tryout tidak bisa disimpan ulang. Subtes yang dilanjutkan menunggunya paling lama 5 detik | `titipTulisan`, `tungguTertunda` |
| Isian panjang yang bisa digulir | Isian yang digulir keluar layar tetap ada, juga selama pembaca layar menyala; `ListView` membuangnya | `GulirIsian` |
| Pindah ke soal, isian, atau bagian lain di halaman yang sama | Halaman menggulir ke sana; tanpa animasi bila gerak dikurangi atau pembaca layar menyala | `tunjukkanDiLayar` |
| Pembaca Markdown dan rumus gagal diunduh | "Bagian ini belum bisa dimuat. Periksa koneksi, lalu coba lagi. Kalau tetap gagal, muat ulang halaman ini." dengan **Coba lagi** dan **Muat ulang**, di tempat isinya. Halaman lain tetap bisa dipakai (bagian 10) | `Konten` |
| Versi portal yang lebih baru terpasang selagi tab terbuka | Spanduk di bawah bilah atas dengan **Nanti** dan **Muat ulang** (bagian 10) | `PenjagaVersi` |
| Mencari di sebuah daftar | Tiap kata harus muncul di kolom yang dicari. Huruf besar, aksen, dan tanda petik diabaikan. Angka satu sampai tiga digit harus berdiri sendiri: "SMA 2" bukan "SMA 12" atau "2027". Email, nomor, dan Instagram hanya dicocokkan untuk kueri satu kata, atau untuk kata yang jelas kontak (berisi "@", titik, garis bawah, atau empat angka berurutan), karena potongannya kebetulan memuat kata dari nama sekolah. Direktori alumni memakai aturan yang sama dan juga mengenali singkatan kampus. Peringkat dan pemilih orang di dialog masih punya pencarian sendiri | `cocokCari` dengan `kontak:`, `normalCari`, dan `bandingNama` untuk urutan nama (`apps/portal/lib/util/saring.dart`) |
| Dialog | Lebar paling besar 560, bernama untuk pembaca layar, dan isinya bisa digulir di layar pendek. Dialog konfirmasi mulai di tombol **Batal** | `konfirmasi`, `NamaDialog`, `batasDialog`, `IsiDialogBergulir` |
| Tabel yang lebih lebar daripada layar | Batang gulirnya selalu tampil di bawah tabel, dan tabelnya bisa ditarik dengan mouse atau jari | `GulirMendatar` |
| Skor tryout | Koma desimal, tanpa titik ribuan: skor rata-rata dua angka desimal ("612,50"), skor subtes dibulatkan ("613") | `formatSkor` (`apps/portal/lib/util/waktu.dart`) |
| Pemilih tanggal dan jam | Angkanya diperbesar paling banyak 1,3 kali, supaya tanggal dua angka tidak terpotong dan angka di muka jam tidak bertumpuk | `pembungkusTanggal`, `pembungkusJam` |
| Halaman dengan beberapa bagian yang lebar isinya berbeda, seperti langkah editor program | Semua bagian dan bilah tombolnya mulai di tepi kiri yang sama. Tanpa `KolomHalaman`, isinya di tengah | `KolomHalaman`, `Lebar`, `BilahAksi` (`maks`) |
| Berpindah dengan papan ketik | Tombol, tombol mengambang, dan chip yang sedang mendapat fokus bergaris tepi tegas; pilihan bersambung (Info dan Formulir) berganti latar gelap. Kecuali butir menu, yang fokusnya mengikuti tetikus (cukup latarnya), dan **Buka lagi** di pesan bawah, yang garisnya tidak bisa diatur | tema; tombol di latar gelap memakai `sisiFokus(Colors.white)` (`apps/portal/lib/tema.dart`) |

Formulir memakai `tunjukkanDiLayar` untuk isian pertama yang salah, `periksaUlangIsian` sesudah kiriman pertama ditolak, dan parameter `salah` di `BlokPertanyaan` untuk menandai pertanyaannya.

Untuk pembaca layar dan layar sempit:

- Kolom isian yang berdiri sendiri di samping teks lain dibungkus `Semantics(container: true)` (`KolomCari` sudah begitu). Tanpa itu nama kolomnya menyatu dengan teks di sekitarnya.
- `Semantics(button: true)` buatan sendiri selalu dengan `container: true` (atau di dalam `MergeSemantics`). Tanpa itu tombol yang menjadi satu-satunya aksi di kartunya mendapat sasaran sebesar kartu.
- Nama khusus sebuah tombol dipasang lewat `Text(..., semanticsLabel: ...)` di dalam tombolnya. Untuk kotak atau baris `InkWell`, namanya di `Semantics(container: true, button: true, label: ...)` di luar, dan `ExcludeSemantics` hanya membungkus isi `InkWell`. `excludeSemantics: true` tidak dipakai pada tombol atau tautan: tanda fokusnya ikut terbuang, sehingga pembaca layar tertinggal di tombol sebelumnya saat Tab ditekan. Tes: `test/bimbel/admin/semantik_tombol_test.dart`.
- Tombol yang berulang di tiap baris daftar menyebut sasarannya, didahului tulisannya: `Text('Hapus', semanticsLabel: 'Hapus $nama')`. Tes yang sama memindai kelas `Baris...`, `Kartu...`, dan `Item...` dan memuat daftar pengecualiannya (A-205).
- Baris yang seluruhnya satu tujuan dibungkus `MergeSemantics(child: Semantics(container: true, button: true, child: InkWell(...)))`, supaya tanda di dalamnya ikut dibacakan. Baris yang memuat tombol atau kotak centang lain tidak berperan tombol, karena di web isi sebuah tombol tidak bisa dicapai pembaca layar: kendali lainnya dipasang di sampingnya, atau `InkWell`-nya memakai `excludeFromSemantics: true` dan `canRequestFocus: false` dan tujuannya punya tombol bernama di dalam kartu.
- Kartu yang isinya lebih dari satu hal memakai `KartuBagian` atau `Card(semanticContainer: false)`. Bawaan `Card` menjadikan semua teksnya satu kalimat, dan satu-satunya baris yang bisa ditekan mendapat sasaran sebesar kartu, termasuk judul dan tombol lain di dalamnya. Bawaan itu hanya cocok untuk kartu yang seluruhnya satu tombol.
- Keterangan memakai `Label` dan tindakan memakai tombol. `Chip`, `ActionChip`, dan `InputChip` tidak dipakai, karena di web pembaca layar menyebutnya kotak centang; `ChoiceChip` dan `FilterChip` hanya untuk pilihan.
- Teks bantuan kolom boleh tiga baris (bawaan tema), tidak dikurangi.
- Di web, Flutter membuang kotak isian yang keluar layar selama mode pembaca layar menyala, dan kotak yang masih terfokus kembali dalam keadaan kosong. `PenjagaKeyboard` di pembungkus aplikasi karena itu melepas fokus begitu kolomnya tergulir keluar layar (A-200). Perilaku ini hanya terjadi di browser, jadi perubahan di area gulir formulir perlu dicoba dengan VoiceOver atau TalkBack.

## 15. Berpindah halaman dan perubahan yang belum disimpan

Aturan yang sama berlaku di semua halaman (A-193, A-194). Halaman baru memakai pembantu yang ada, tidak membuat versi sendiri.

| Kejadian | Yang terjadi | Pembantu |
|---|---|---|
| Akun, profil, keanggotaan, atau program berubah selagi halaman terbuka | Halaman tetap, kecuali gerbang memang melarangnya | `tentukanRedirect`, `periksaGerbang` di `rute.dart` |
| Gerbang memindahkan halaman | Alamat di riwayat browser diganti, jadi Kembali tidak singgah di `/memuat` atau `/masuk`. Alamat lama yang dibuka Kembali tetapi sekarang ditolak gerbang ikut diganti, jadi Kembali tidak terkunci di satu halaman | `periksaGerbang`, `gantiEntriRiwayat` |
| Menu halaman yang sedang terbuka ditekan, atau menu yang pertanyaannya dijawab **Batal** | Riwayat browser tetap, tanpa entri kembar yang membuat Kembali tidak berbuat apa-apa | `jagaRiwayat` |
| Halaman dengan perubahan yang belum disimpan ditinggalkan lewat menu atau tombol Kembali | Dialog **Buang perubahan?** | `suntinganBelumDisimpanProvider`, `onExit: tanyaBuangSuntingan` |
| Dialog atau kotak isian yang memuat tulisan ditutup, atau halaman di belakangnya ditinggalkan | Dialog **Buang perubahan?**. Menutup formulir kabar bertanya **Tutup formulir?**, dan menutup detail pendaftar **Buang catatan?** | `LaporIsianDialog` di `suntingan_belum_disimpan.dart` |
| Kembali ditekan di Mode layar bersama, atau di detail pendaftar dan detail pengguna yang memenuhi layar ponsel | Hanya mode atau detail itu yang tertutup; Kembali berikutnya baru meninggalkan halamannya | `LapisanTerbuka`, `LapisanDialog`, `onExit: tutupLapisanAtauTanya` |
| Kembali ditekan di editor program ke langkah sebelumnya, yang alamatnya hanya berbeda di `?tab=` | Sama seperti dua baris di atas: detail ditutup lebih dulu, tulisan yang belum disimpan ditanyakan (**Pindah langkah?**), dan dialog lain ikut tertutup | `didUpdateWidget` di `editor_program.dart` |
| Kembali atau Maju di browser membuka halaman yang tampil di atas halaman sekarang, misalnya halaman yang tadi dibuka dari sini | Detail yang memenuhi layar ditutup lebih dulu, dan dialog berisi tulisan bertanya **Buang perubahan?**. Tulisan di halamannya sendiri tidak ditanyakan, karena halaman itu tetap terbuka di bawahnya (A-198) | `jagaPopup` di `tutup_popup.dart` |
| Soal bank yang sedang diubah disimpan orang lain, atau dari tab lain | Tanpa isian yang belum disimpan, formulirnya memuat isi terbaru. Bila ada, tombol simpannya mati sampai dipilih **Muat versi terbaru** atau **Tetap pakai isianku**. Bila soalnya dihapus, isiannya tetap terbaca dan tidak bisa disimpan (A-228) | `KontrolBank.usang`, `SpandukSoalUsang` |
| Tab ditutup, dimuat ulang, atau alamat lain diketik | Browser bertanya dengan kalimatnya sendiri, selama ada perubahan yang belum disimpan, simpanan yang masih tertunda karena koneksi (bagian 14), atau jawaban tryout yang belum tersimpan di server | `tahanTutup`; dipasang otomatis oleh `suntinganBelumDisimpanProvider` dan `PenjagaTulis`, dan oleh `HalamanPengerjaan` selama ada jawaban di antrean |
| Tab dimuat ulang, juga oleh browser ponsel yang membuang tab di belakang, selagi formulir pendaftaran atau profil terisi | Isiannya dipulihkan dari draf di browser itu. Berkas, foto, dan centang persetujuan tidak ikut; keterangan di atas formulirnya menyebut yang perlu diisi lagi. Draf profil hanya ada di tab itu, dengan keterangan "Isianmu yang belum disimpan dipulihkan.", ditambah "Foto perlu dipilih lagi." sampai fotonya dipilih | `kunciDrafForm`, `kunciDrafProfil` di `draf_form.dart` |
| **Muat ulang** ditekan di spanduk versi baru selagi ada perubahan yang belum disimpan | Dialog **Muat ulang sekarang?**; browser tidak bertanya sekali lagi | `PenjagaVersi`, `lepasSemuaTahan` |
| **Keluar** ditekan selagi ada perubahan yang belum disimpan | Dialog **Keluar tanpa menyimpan?** | `keluarAkun` |
| **Keluar** ditekan selagi browser menyimpan jawaban pendaftaran yang belum dikirim | Dialog **Keluar sekarang?**, karena drafnya dihapus saat keluar. Formulirnya sengaja tidak melapor ke `suntinganBelumDisimpanProvider`: memuat ulang halaman tidak menghapus draf, jadi browser tidak perlu bertanya (A-200) | `keluarAkun` |
| **Keluar** ditekan selagi ada simpanan yang belum sampai di server | Dialog **Keluar sekarang?**. Simpanan itu milik akun yang keluar, jadi sesudahnya tidak dikirim lagi dan akun berikutnya di tab itu tidak ikut ditanya (A-198) | `keluarAkun`, `lupakanTertunda` |
| Subtes tryout yang sedang dikerjakan ditinggalkan | Dialog **Tinggalkan pengerjaan?**. Jawabannya tersimpan sendiri dan waktu tetap berjalan, jadi tab yang ditutup hanya ditanyakan selama masih ada jawaban yang belum tersimpan | `pengerjaanBerjalanProvider`, `onExit: tanyaTinggalkanPengerjaan` |
| Subtes tryout berakhir: dikumpulkan, waktunya habis, atau diulang panitia | Entri pengerjaannya di riwayat browser diganti halaman tryout, jadi Kembali tidak membuka subtes yang sudah ditutup. Berapa pun subtesnya, di riwayat paling banyak ada dua halaman tryout berturut-turut | `_keHalamanTryout` di `pengerjaan.dart`, `_mulai` di `detail_ujian.dart` |
| Halaman berganti | Judul tab menyebut halamannya di depan nama portal, misalnya "Jadwal", "QR seminar", atau "Admin: Pendaftar". Begitu Kembali ditekan, browser memakai judul halaman yang dituju; bila halamannya tetap, judulnya dipasang lagi | `judulTab`, `ikutiJudulTab`, `ulangJudulTab` |

Untuk pengembang:

- Editor baru melapor ke `suntinganBelumDisimpanProvider` (`atur` saat isiannya berubah, `lepas` di `dispose`) dan rutenya diberi `onExit: tanyaBuangSuntingan`. Pertanyaan browser dan pertanyaan **Keluar** ikut berlaku tanpa kode tambahan.
- Dialog baru yang memuat tulisan memakai mixin `LaporIsianDialog`: `laporIsian` dari pendengar kolomnya (bukan dari `build`), `tanyaBuangIsian` di tombol Batal, dan `tutupIsian` untuk menutupnya. `Navigator.pop` sesudah menunggu server bisa menutup pertanyaan yang sedang terbuka di atas dialog, bukan dialognya. Dialog dengan satu atau dua isian pendek tidak perlu.
- `onExit` yang bisa menahan halaman memakai `tanyaBuangSuntingan`, `tanyaTinggalkanPengerjaan`, atau `tutupLapisanAtauTanya`, bukan fungsi sendiri: ketiganya juga memasang lagi judul tab.
- `PopScope` hanya menangkap tombol kembali di dalam portal, Esc, dan ketukan di luar dialog. Kembali di browser atau ponsel hanya bisa ditahan `onExit` di `rute.dart`. go_router memanggilnya hanya untuk halaman yang ditinggalkan; halaman yang tertutup halaman lain di atasnya dijaga `jagaPopup`, yang terpasang lewat `konfigurasiRuteProvider`. `app.dart` dan tes yang memasang router memakai provider itu, bukan `ruteProvider` langsung.
- Detail yang memenuhi layar ponsel (`Dialog.fullscreen`) dibungkus `LapisanDialog`, dan rute halamannya memakai `tutupLapisanAtauTanya`.
- `onExit` dan `tutupPopupSaatPindah` tidak dipanggil bila hanya query alamatnya yang berganti. Halaman yang isinya mengikuti query, seperti editor program, menjaga tulisan dan dialognya sendiri.
- Chrome bisa melompati semua halaman portal saat Kembali ditekan dua kali berturut-turut tanpa menyentuh layar di antaranya: Kembali yang ditahan (lapisan ditutup) menulis entri riwayat baru, dan Chrome menganggap entri yang dibuat tanpa sentuhan sebagai manipulasi riwayat. Ini dibaca dari dokumen Chromium dan belum dicoba di ponsel; langkah ujinya ada di [uji-coba-desember.md](uji-coba-desember.md) bagian 3.
- Halaman tempat popup kabar boleh muncul (`rutePopupKabar`) wajib punya `onExit`, karena formulirnya bisa sedang diisi di sana; tesnya menolak yang belum.
- Router sengaja tidak memakai `refreshListenable`. Setiap penyegaran membuat go_router memanggil `onExit` semua halaman yang dibuka dengan `push`, seolah halaman itu ditinggalkan.
- `extra: true` di sebuah entri riwayat berarti entri tepat di belakangnya halaman tryout yang sama, jadi entri itu diganti (`Router.neglect`), bukan ditambahi. `extra` tidak membawa izin memulai subtes: izin itu hanya di memori (`IzinMulai`), supaya tautan, muat ulang, dan tombol Kembali tidak pernah memulai waktunya.
- Pendaftaran dan sesi tryout milik akun yang masuk (`pendaftarSayaProvider`, `pendaftaranKabarSayaProvider`, `sesiSayaProvider`, `bankSoalSayaProvider`) dibaca lewat `.akunIni` (`data/providers.dart`), bukan langsung `.value`; provider baru yang isinya mengikuti akun tanpa uid di kuncinya juga. Saat akun berganti di tab yang sama, provider yang dibangun ulang masih membawa isi akun sebelumnya selama memuat dan sesudah bacaan pertamanya gagal, dan `akunIni` membuang isi itu. Karena Riverpod tidak menyebut isi di sebuah galat berasal dari bacaan yang mana, aliran sumbernya harus lewat `alirAkun` atau `tandaiGalatPertama`, yang menandai tiap isi dengan uid pemiliknya dan galat sebelum ada isi dengan uid pembacanya. Isi milik akun yang sama tetap tampil bila pendengarnya putus, juga selama **Coba lagi** memuat dan bila **Coba lagi** gagal (A-201).
- Rute baru mendapat nama di `apps/portal/lib/util/judul_tab.dart`; tesnya menolak rute tanpa nama. Judul tidak memuat nama program, tryout, atau orang, dan tidak memuat kode sertifikat, karena browser menyimpannya di riwayat.
- Safari di iPhone tidak bertanya saat tab ditutup atau dibuang. Sesudah **Keluar**, Kembali ke halaman anggota yang lama membuka `/masuk` lagi, satu kali untuk setiap halaman lama; sesudah itu Kembali meninggalkan portal.
