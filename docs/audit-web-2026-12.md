# Audit website kertaskosong.id, Desember 2026

Pemeriksaan seluruh website (`apps/web`) pada 24 dan 25 Desember 2026, lalu perbaikannya. Dokumen ini mencatat setiap temuan dan statusnya.

- Tayang 25 Desember 2026: [rilis 1](rilis-audit-web-1.md) pukul 13.57, [rilis 2](rilis-audit-web-2.md) pukul 14.43, dan [portal](rilis-portal-nama.md) pukul 14.50 WIB.
- Selesai: 183 dari 222 temuan di dokumen ini. 6 temuan lain menyangkut data orang, uang, atau keamanan email. Repo ini publik, jadi keenamnya hanya diserahkan ke pemilik.

## Cara memeriksa

1. Sepuluh pengunjung tiruan membuka website dari kebutuhan masing-masing: siswa, orang tua, guru BK, calon tentor, pengguna pembaca layar, perusahaan calon mitra, alumni donatur, wartawan, pengunjung baru, dan admin media sosial.
2. Sembilan pemeriksa teknis: kode dan interaksi, tampilan HP, tampilan laptop (dua bagian), kecepatan, SEO, bahasa, kecocokan fakta, dan perilaku pada tanggal yang dimajukan. Lalu dua pengkritik mencari hal yang terlewat.
3. Pemeriksa lain menguji ulang setiap temuan di kode dan di browser. Temuan yang dinilai berat diuji dua kali.
4. Layar uji: 360, 390, 820, 1366, dan 1920 piksel. Tanggal uji: 25 Desember 2026 sampai Juli 2027.

Yang sudah baik sejak awal: tidak ada error di konsol, tidak ada tautan rusak, tidak ada halaman yang meluap ke samping, dan peta situs terbaca.

## Arti tanda

- `[x]` sudah dikerjakan. `[ ]` belum. Bagian 1 sampai 8 tayang di rilis 1, bagian 9 sampai 15 di rilis 2, dan bagian 16 di rilis portal.
- Tingkat: berat, sedang, kecil, poles.
- Kode seperti `hadi-1` menunjuk pemeriksa yang menemukannya.

## 1. Menu

5 dari 5 selesai.

- [x] `yoga-2` (sedang, semua) Menu tanpa Beranda dan Kontak: susunan baru yang muat di 1024px. Galeri tetap di menu karena muat di 1024 px.
- [x] `nisa-1` (sedang, semua) Menu HP tidak bisa digulir saat layar mendatar, tombol Daftar tidak terjangkau.
- [x] `kode-7` (kecil, semua) Menu HP tetap terbuka setelah tombol Kembali, dan tidak bisa ditutup dengan Escape atau ketuk di luar. Menu sekarang menutupi halaman, jadi ketukan di luar menu tidak mengenai tautan yang salah.
- [x] `yoga-12` (kecil, /perjalanan) Penanda halaman aktif hilang di halaman tanpa induk menu.
- [x] `kritikus-cakupan-1` (sedang, semua, terutama /daftar) Orang yang sudah mendaftar tidak punya jalan "Masuk" atau "Cek status" di menu dan di /daftar. Tautan masuk ada di beranda, menu HP, footer, dan /daftar. Alamat /portal, /masuk, dan /pengumuman menuju portal.

## 2. Tombol daftar ikut tanggal

9 dari 11 selesai.

- [x] `waktu-1` (berat, /daftar dan /) Kartu daftar tidak punya status: tombol "Daftar" sama dari sebelum buka sampai sesudah tutup.
- [x] `kritikus-cakupan-2` (sedang, /kegiatan/bimbel-ayo-kuliah-2027, /kegiatan/seminar-ayo-kuliah-2027) Tombol "Daftar sekarang" bimbel tampil sejak sebelum buka sampai 17 April, padahal pendaftaran tutup 31 Januari.
- [x] `waktu-9` (sedang, /daftar) Eyebrow /daftar "dibuka mulai 23 Desember 2026" salah untuk tiga dari empat peran.
- [x] `waktu-10` (sedang, /) Beranda tetap mengajak daftar 2027 setelah semua pendaftaran dan bimbel selesai.
- [x] `waktu-5` (kecil, /kegiatan/seminar-ayo-kuliah-2027 dan /daftar) Hari seminar 16 Januari butuh keadaan khusus: daftar di tempat. Tombol hari itu "Absen atau daftar", sampai pukul 13.00 WIB.
- [ ] `waktu-6` (kecil, /daftar/seminar, /daftar/peserta, /daftar/tentor, /daftar/fasilitator) QR dan alamat pendek tetap mengarah ke formulir setelah pendaftaran tutup. _(menunggu)_ Satu deploy pada 1 Februari 2027, dicatat di docs/domain.md. Alamat seminar sudah menuju halaman info.
- [x] `waktu-8` (kecil, semua) Saklar tutup pendaftaran di site.ts tidak menutup semua tombol, dan membuat /bimbel menulis "belum dibuka".
- [x] `waktu-11` (kecil, /, /bimbel, /ayo-terlibat, /kegiatan/bimbel-ayo-kuliah-2027) Tanggal pendaftaran fasilitator hilang di hampir semua halaman. Fasilitator khusus anggota divisi, jadi tanggalnya cukup di kartu dan di Ayo Terlibat.
- [ ] `kritikus-cakupan-8` (kecil, /daftar, /bimbel, /ayo-terlibat, /kegiatan/*-2027) Tidak ada jam tutup dan zona waktu untuk satu pun tanggal pendaftaran. _(sebagian)_ Zona waktu ditulis. Jam tutup menunggu pemilik memastikan nilainya di portal.
- [x] `waktu-13` (kecil, / dan /kegiatan) Urutan kegiatan menaruh Bimbel (14 Februari) di atas Seminar (16 Januari) yang lebih dekat.
- [x] `waktu-16` (poles, /, /kegiatan, /kegiatan/seminar-ayo-kuliah-2027) Label "Berlangsung" tampil 24 jam penuh untuk acara satu hari.

## 3. Halaman seminar 2027

6 dari 9 selesai.

- [ ] `hadi-1` (berat, /kegiatan/seminar-ayo-kuliah-2027) Info seminar tidak memuat jam, kelas yang boleh ikut, kuota, dan pemateri. _(sebagian)_ Jam, tempat, dan peta sudah ada. Kelas yang boleh ikut, kuota, dan pemateri menunggu pemilik.
- [ ] `dinda-5` (sedang, /kegiatan/seminar-ayo-kuliah-2027) Tidak ada petunjuk tempat dan persiapan untuk hari seminar. _(sebagian)_ Alamat, peta, cara mendaftar, dan persiapan akun sudah ada. Pakaian, barang bawaan, dan boleh tidaknya siswa sekolah lain menunggu pemilik.
- [x] `visual-laptop-b-2` (sedang, /kegiatan, /kegiatan/seminar-ayo-kuliah-2027, /kegiatan/bimbel-ayo-kuliah-2027) Seminar 2027 memakai foto Seminar 2026, dan layar di foto itu bertuliskan "SEMINAR AYO KULIAH 2026". Memakai foto tanpa tulisan tahun, dengan keterangan foto. Poster resmi 2027 bisa menggantikannya.
- [x] `kritikus-cakupan-9` (kecil, /kegiatan/seminar-ayo-kuliah-2027, /daftar) Cara mengambil sertifikat dan materi seminar tidak dijelaskan. Cara membagikan materi seminar belum ditulis karena belum ada keputusan.
- [x] `hadi-6` (sedang, /daftar) Tidak ada penjelasan untuk guru yang membawa rombongan siswa.
- [x] `waktu-15` (kecil, /kegiatan/seminar-ayo-kuliah-2027) Setelah acara lewat, halaman seminar masih berbicara seolah belum terjadi.
- [x] `visual-laptop-b-9` (kecil, /kegiatan/* (terparah bimbel-ayo-kuliah-2027)) Kolom kiri halaman detail kegiatan kosong panjang di bawah foto.
- [x] `kritikus-peningkatan-1` (kecil, /daftar, /kegiatan/seminar-ayo-kuliah-2027, /kegiatan/bimbel-ayo-kuliah-2027) Belum ada cara menyimpan tanggal penting ke kalender HP. Memakai tautan Google Kalender. Berkas .ics tidak dibuat.
- [ ] `hadi-3` (sedang, semua) Tidak ada poster, surat edaran, atau teks siap kirim untuk grup WhatsApp kelas. _(sebagian)_ Tombol bagikan ke WhatsApp sudah ada. Poster dan surat untuk diunduh menunggu berkas final.

## 4. QR seminar

1 dari 2 selesai.

- [x] `dinda-1` (berat, /daftar/seminar) QR poster seminar membuka portal 5,6 MB yang butuh sekitar 2 menit di sinyal lemah.
- [ ] `rizky-1` (sedang, /daftar/seminar, /daftar/peserta, /daftar/tentor, /daftar/fasilitator) Tautan pendek /daftar/seminar dan peran lain memakai pratinjau umum portal bimbel. _(sebagian)_ Alamat seminar memakai pratinjau sendiri. Tiga alamat lain tetap memakai pratinjau portal.

## 5. Samakan fakta

10 dari 10 selesai.

- [x] `fakta-1` (berat, /daftar) Situs membuka pendaftaran fasilitator untuk umum, buku panduan menyebut fasilitator dari divisi internal.
- [x] `raka-1` (sedang, /daftar dan beranda) Kartu tentor menulis "mengajar satu sampai tiga mapel", padahal tugasnya satu mapel di satu kelas.
- [x] `fakta-4` (sedang, /ayo-terlibat) Jadwal relawan di Ayo Terlibat sudah basi: tanggal disebut belum ditetapkan, padahal pendaftaran sedang buka.
- [x] `andi-4` (sedang, /dampak) "36 kampus" dihitung berbeda: di 3 negara atau hanya di Indonesia.
- [x] `fakta-12` (sedang, semua) Satu portal punya tiga nama. Website dan portal memakai "Portal Ayo Kuliah", dan tes menolak nama lama.
- [x] `visual-hp-3` (kecil, /daftar) Spasi hilang di antara tautan pada kalimat penutup.
- [x] `fakta-5` (sedang, /ayo-terlibat) Syarat tentor di situs tidak menyebut harus mahasiswa atau lulusan.
- [x] `fakta-8` (sedang, /bimbel) Janji "seluruh Indonesia" dan "berpengalaman" tidak didukung data.
- [x] `andi-18` (kecil, /kegiatan/bimbel-ayo-kuliah-2027) Lokasi Bimbel 2027 ditulis "Portal Ayo Kuliah", padahal kelasnya di Google Meet.
- [x] `bahasa-7` (kecil, /daftar) "Alumni" dipakai untuk dua kelompok berbeda.

## 6. Kontak

7 dari 7 selesai.

- [x] `visual-hp-1` (berat, /kontak) Semua kartu kontak terpotong di tepi kanan layar HP.
- [x] `hadi-13` (sedang, /kontak) Kontak WhatsApp tanpa nomor, di urutan keempat, dan halaman Kontak tidak ada di menu atas. Waktu balas tidak dijanjikan.
- [x] `yoga-18` (sedang, /kontak) Judul utama halaman Kontak adalah semboyan, bukan ajakan menghubungi.
- [x] `ratna-12` (sedang, /kontak) Halaman Kontak tidak memberi jalur jelas untuk mitra. Waktu balas tidak dijanjikan.
- [x] `rizky-17` (kecil, /kontak, /ayo-terlibat) Deskripsi Kontak dan ajakan donasi/mitra tidak menyebut WhatsApp sekretariat.
- [x] `kritikus-cakupan-12` (kecil, /daftar, /kontak, /ayo-terlibat, footer) Tautan WhatsApp membuka obrolan kosong tanpa konteks.
- [x] `kritikus-peningkatan-6` (kecil, semua, terutama /kontak, /daftar, /ayo-terlibat) Tautan WhatsApp selalu membuka chat kosong untuk semua keperluan.

## 7. Layar pertama beranda

2 dari 2 selesai.

- [x] `yoga-3` (sedang, /) Layar pertama beranda tidak menyebut bimbel, seminar gratis, atau pendaftaran 2027.
- [x] `performa-1` (sedang, /) Judul dan isi beranda tidak terlihat sampai tab.js selesai diunduh.

## 8. Google di dalam web

15 dari 16 selesai.

- [x] `seo-2` (sedang, /bimbel) Title dan H1 /bimbel tidak memuat "gratis" dan "UTBK-SNBT".
- [x] `seo-3` (kecil, /) H1 beranda tidak menyebut nama komunitas.
- [x] `seo-4` (sedang, /program/ayo-kuliah, /bimbel, /dampak) Halaman kegiatan lama nyaris yatim, hanya ditautkan dari satu halaman.
- [x] `seo-5` (sedang, /kegiatan/seminar-ayo-kuliah-2024, -2025, -2026, /kegiatan/webinar-skd-cpns-2024) Halaman kegiatan seminar lama sangat tipis, 43 sampai 71 kata. Memakai data yang sudah ada. Catatan pemateri atau testimoni bisa ditambah bila pemilik punya.
- [x] `seo-6` (sedang, /program/ayo-kuliah, /kegiatan/*, /dampak, /kegiatan) Judul halaman lain terlalu umum, sebagian terlalu panjang.
- [x] `seo-8` (kecil, semua) Data terstruktur belum memuat WebSite dan Breadcrumb; FAQ dan Course tidak perlu.
- [ ] `seo-13` (poles, /sitemap-0.xml) Sitemap tanpa lastmod. _(tidak dikerjakan)_ Opsional. Tanggal di peta situs hanya berguna bila selalu diperbarui dengan benar.
- [x] `seo-16` (poles, /) Teks tautan "Selengkapnya" berulang empat kali di beranda.
- [x] `rizky-5` (kecil, /daftar, /bimbel, /ayo-terlibat, /panduan-relawan, /dampak, /galeri, /program/*, dan lainnya) Gambar umum yang sama dipakai 19 dari 28 halaman, termasuk halaman daftar.
- [x] `rizky-7` (kecil, /twibbon/ayo-kuliah-2027, /kegiatan/bimbel-ayo-kuliah-2025) Gambar og tegak terpotong: nama twibbon dan judul acara 2025 hilang.
- [x] `rizky-8` (kecil, semua) Meta gambar tidak memuat ukuran dan teks alternatif.
- [x] `rizky-9` (kecil, /dampak, /galeri, /kontak, /kegiatan, /perjalanan, /ayo-terlibat) Judul pratinjau terlalu umum: "Dampak", "Galeri", "Kontak", "Kegiatan", "Perjalanan".
- [x] `rizky-10` (sedang, /program, /kegiatan/seminar-ayo-kuliah-2027, /kegiatan/bimbel-ayo-kuliah-2027) Deskripsi panjang menaruh info penting di ujung, dan /program sampai 231 huruf.
- [x] `fakta-17` (kecil, /kegiatan) Halaman Kegiatan menjanjikan tryout, tetapi tidak ada satu pun kegiatan tryout.
- [x] `yoga-13` (kecil, /program/ayo-kuliah) Tidak ada breadcrumb di halaman lapis kedua.
- [x] `yoga-6` (sedang, /program/ayo-kuliah) Halaman Ayo Kuliah tidak menautkan pendaftaran atau seminar 2027.

## 9. Bimbel

19 dari 21 selesai.

- [x] `siti-13` (sedang, /bimbel, beranda) Istilah UTBK-SNBT, abstrak, dan tryout tidak dijelaskan.
- [x] `siti-4` (sedang, /bimbel, /daftar) Tidak ada satu tempat yang menjawab kekhawatiran orang tua.
- [x] `siti-8` (kecil, /bimbel, /ayo-terlibat) FAQ menyuruh menghubungi panitia atau membaca privasi, tetapi tidak ada tautannya.
- [x] `siti-9` (sedang, /daftar) Langkah daftar tidak menyebut alamat, tanggal lahir, dan izin orang tua.
- [x] `siti-12` (kecil, /bimbel) Jawaban soal gratis terlalu pendek untuk orang yang takut ditipu.
- [x] `hadi-9` (sedang, /bimbel) Halaman Bimbel tidak memuat jadwal 2027 dan tidak menautkan halaman yang memuatnya.
- [ ] `hadi-10` (sedang, /bimbel, /ayo-terlibat) Cara seleksi peserta bimbel 2027 masih ditulis bercabang. _(menunggu)_ Teks seleksi tidak diubah sampai pemilik memastikan cara seleksi peserta 2027.
- [x] `hadi-2` (berat, /dampak, /bimbel, /ayo-terlibat, /privasi) Penjelasan siapa yang bisa melihat rekaman kelas belum sama di Dampak, FAQ, dan Privasi. Ditulis apa adanya: sebagian rekaman 2026 terbuka di YouTube, rekaman 2027 hanya lewat portal.
- [x] `nisa-11` (sedang, /bimbel) Teks /bimbel terpotong di kanan saat ukuran huruf diperbesar.
- [x] `yoga-7` (kecil, /bimbel) Lima halaman menjelaskan bimbel tanpa pembagian tugas yang jelas.
- [x] `bahasa-11` (kecil, /bimbel) "Tujuh materi" dan "tujuh mapel" dipakai untuk hal yang sama.
- [x] `bahasa-15` (kecil, /bimbel) Nama kampus campur singkatan dan nama lengkap, dan pita hasilnya terbaca seperti tanggal.
- [x] `kritikus-cakupan-5` (sedang, /daftar) Pengunjung dari Instagram baru diberi tahu harus pindah browser setelah portal selesai diunduh.
- [x] `kritikus-cakupan-6` (sedang, /bimbel) Kontrak belajar bisa membuat peserta dikeluarkan, tetapi isinya tidak ada di situs. FAQ meringkas isi kontrak yang ada di portal, tanpa menambah aturan baru.
- [x] `kritikus-cakupan-7` (sedang, /bimbel, /daftar) Calon peserta tidak diberi tahu perangkat apa yang dibutuhkan, dan apakah HP saja cukup.
- [x] `kritikus-cakupan-14` (poles, /bimbel, /program/ayo-berbagi) Pilihan fase dan tahun terpotong di layar lipat 280px.
- [x] `kritikus-peningkatan-4` (kecil, /bimbel, /daftar) Beban belajar dan perangkat yang dibutuhkan peserta bimbel tidak diringkas.
- [ ] `kritikus-peningkatan-8` (kecil, /daftar, /ayo-terlibat) Tidak ada perbandingan seminar dan bimbel, dan kelas X dan XI tidak mendapat arahan. _(sebagian)_ Kartu dan catatan menjelaskan siapa yang bisa ikut seminar dan bimbel. Arahan untuk kelas X dan XI menunggu pemilik.
- [x] `visual-laptop-a-16` (poles, /bimbel) Bagian Jangkauan di Bimbel mengulang daftar kota dan persentase.
- [x] `andi-16` (poles, /bimbel) "15 kota" mencampur kota dan kabupaten, dan "antara lain" padahal daftarnya lengkap.
- [x] `dinda-11` (sedang, /bimbel, /ayo-terlibat) Tidak jelas apakah boleh ikut seminar dan bimbel sekaligus.

## 10. Relawan

15 dari 18 selesai.

- [x] `raka-3` (sedang, /ayo-terlibat dan /daftar) Wawancara tidak disebut di halaman daftar maupun alur relawan.
- [ ] `raka-4` (kecil, /panduan-relawan) Cara calon tentor dipanggil wawancara tidak dijelaskan, dan isi buku terasa berlawanan. _(sebagian)_ FAQ menjelaskan bahwa panitia menghubungi lewat WhatsApp. Cara dan lama wawancara menunggu pemilik.
- [x] `raka-5` (sedang, /ayo-terlibat dan /daftar) Honor dan beban waktu tentor hanya ada di dalam buku PDF.
- [x] `raka-7` (sedang, /panduan-relawan) Teks buku panduan di HP hanya sekitar 5,5 px. Belum diuji di iPhone asli.
- [x] `raka-8` (sedang, /panduan-relawan) Tautan daftar isi di penampil terlalu tipis untuk jari.
- [x] `raka-15` (kecil, /ayo-terlibat) Kontak sekretariat tidak ada di dekat tombol daftar tentor.
- [x] `raka-17` (kecil, /daftar dan /ayo-terlibat) Aturan "tidak bisa daftar ulang setelah ditolak" tidak ada di situs. Jawaban bisa diubah selama pendaftaran dibuka, sesuai aturan di server.
- [ ] `raka-18` (poles, /panduan-relawan) Alamat portal, panduan, dan Instagram di halaman Kontak buku tidak bisa diketuk. _(menunggu)_ Dikerjakan saat buku panduan dirender ulang.
- [x] `kode-12` (kecil, /panduan-relawan) Tautan ke halaman tertentu di buku panduan tidak bekerja.
- [x] `performa-4` (sedang, /panduan-relawan) Halaman pertama buku panduan baru terlihat setelah 14,7 detik di Slow 4G.
- [ ] `nisa-4` (sedang, /panduan-relawan) Isi 30 halaman panduan relawan tidak terbaca pembaca layar. _(sebagian)_ Pembaca layar diarahkan ke PDF. Teks per halaman menyusul saat buku dirender ulang.
- [x] `nisa-20` (poles, /panduan-relawan) Teks abu-abu kecil di bawah panduan sedikit kurang kontras.
- [x] `visual-laptop-b-5` (sedang, /panduan-relawan) Panduan untuk tentor dan fasilitator hanya punya tombol daftar tentor.
- [x] `visual-laptop-b-12` (kecil, /panduan-relawan) Klik "Baca sekarang" sempat memperlihatkan footer karena tempat buku belum dipesan.
- [x] `budi-11` (sedang, /ayo-terlibat) Fasilitator tersembunyi di bawah tab "Aku ingin mengajar".
- [x] `bahasa-13` (poles, /panduan-relawan) Istilah Inggris dan istilah kantor yang punya padanan mudah. "Technical meeting" dan "merchandise" dipertahankan karena dipakai di buku panduan.
- [x] `visual-hp-8` (kecil, /daftar dan /) Tautan "Baca panduan" mengambang di antara kartu.
- [x] `visual-laptop-a-7` (kecil, / dan /daftar) Tombol "Baca panduan" tenggelam di panel gelap, dan ajakan panduan muncul tiga kali.

## 11. Donatur, mitra, sekolah, alumni

24 dari 27 selesai.

- [ ] `ratna-2` (sedang, /ayo-terlibat#kolaborasi) Tab mitra tidak menyebut proposal, paket, anggaran, atau langkah kerja sama. _(sebagian)_ Langkah pertama sudah ada: email dengan subjek "Kemitraan - nama instansi", atau WhatsApp sekretariat. Proposal dan paket di website menunggu pemilik.
- [x] `ratna-6` (sedang, semua) Proposal menjanjikan halaman mitra dan logo di footer yang belum ada tempatnya. Baris "Didukung oleh" di footer tampil sendiri begitu data/mitra.ts terisi. Halaman mitra dibuat saat mitra pertama resmi.
- [x] `ratna-10` (sedang, /dampak) Angka kelulusan tidak punya pembanding dan hasil 2024 hilang dari halaman Dampak. Jumlah pengisi pendataan 2025 dan 2026 belum ada datanya.
- [x] `ratna-11` (kecil, /dampak) Survei seminar 95% dan 4,7/5 tampil tanpa tahun, jumlah responden, dan definisi. Jumlah responden survei belum ditulis karena belum dipastikan.
- [x] `ratna-14` (kecil, /perjalanan) Liputan media tidak bisa dipakai sebagai bukti rekam jejak.
- [x] `ratna-16` (kecil, /dampak) Dampak untuk Gresik tersembunyi di halaman Bimbel.
- [x] `andi-2` (kecil, /kontak) Tidak ada jalur untuk media: narasumber, kutipan, logo, dan siaran pers. Alamat email untuk media ditulis. Logo untuk diunduh dan juru bicara menunggu pemilik.
- [x] `andi-6` (kecil, /dampak) "43 rekaman kelas" ikut menghitung Technical Meeting dan semuanya dari 2026. Angka menjadi 42 rekaman kelas Bimbel 2026. Harus dihapus paling lambat 12 April 2027, saat rekamannya diturunkan.
- [x] `andi-9` (kecil, /dampak) 58 tentor dan 32 fasilitator tampak sebagai jumlah per tahun, bukan orang berbeda.
- [x] `andi-14` (kecil, /perjalanan) Baris "2017-2019" di Dampak berbeda dengan "dua tahun pertama" di Perjalanan. Tahun talkshow dan buku menunggu pemilik.
- [x] `budi-1` (sedang, /ayo-terlibat#donasi) Donatur tidak menemukan cara menyalurkan donasi di seluruh jalur donasi.
- [ ] `budi-3` (sedang, /ayo-terlibat#donasi) "Donasi dibuka setiap Ramadan" tanpa tanggal dan tanpa status sekarang. _(menunggu)_ Halaman mengarahkan pertanyaan ke sekretariat. Tanggal Ramadan 2027 menunggu pemilik.
- [x] `budi-5` (sedang, /program/ayo-berbagi) Hasil Ayo Berbagi 2026 tidak ada, padahal foto penyalurannya tampil. Angka dari poster hasil Ramadan 2024, 2025, dan 2026.
- [x] `budi-6` (sedang, /ayo-terlibat) Alumni sering disebut tetapi tidak punya tempat atau ajakan sendiri.
- [x] `budi-7` (kecil, /privasi) Alumni tidak diberi tahu cara menjadi teman Konsultasi Jurusan.
- [x] `budi-8` (sedang, /) Beranda tidak menyebut donasi sama sekali. Donasi ada di footer, di /donasi, dan di halaman Ayo Berbagi. Kartu di beranda dipasang saat Ramadan.
- [x] `budi-9` (sedang, /program/ayo-berbagi) Halaman Ayo Berbagi tidak punya tombol donasi, hanya ajakan umum.
- [x] `budi-13` (kecil, /program/ayo-berbagi) Satuan penghitung baju tercampur antara anak dan baju.
- [x] `budi-14` (kecil, /ayo-terlibat#faq) FAQ Ayo Terlibat tidak menjawab satu pun pertanyaan donatur. Bukti pemakaian dana menunggu pemilik.
- [ ] `hadi-5` (sedang, /ayo-terlibat) Sekolah yang ingin mengundang K3 tidak mendapat langkah apa pun. _(sebagian)_ Tombol email dan WhatsApp sudah ada. Langkah untuk mengundang K3 menunggu pemilik.
- [x] `hadi-14` (kecil, /program/ayo-kuliah) Home visit dan konsultasi ditawarkan tanpa cara memintanya.
- [x] `kritikus-cakupan-3` (sedang, /kontak, /tentang, footer) Halaman pemeriksa keaslian surat dan sertifikat tidak ditautkan dari website.
- [x] `dinda-8` (sedang, /ayo-terlibat) Tab "Aku siswa" hanya menawarkan bimbel, seminar tidak disebut.
- [x] `siti-5` (sedang, /tentang) Kalimat "Nama tidak dicantumkan" menimbulkan curiga tanpa memberi cara memeriksa. Kalimat baru mengajak bertanya ke sekretariat, tanpa nama orang.
- [x] `siti-15` (kecil, /tentang, /galeri, /perjalanan) Bukti liputan media tersembunyi di Galeri dan Perjalanan.
- [x] `visual-laptop-a-12` (kecil, /dampak) Halaman Dampak menampilkan angka per tahun dua kali dengan urutan terbalik.
- [x] `visual-laptop-a-13` (kecil, /dampak) Isi kartu angka Dampak berupa kalimat tebal, sehingga angkanya tidak menonjol.

## 12. Privasi

3 dari 3 selesai.

- [x] `siti-6` (sedang, /privasi) Bagian anak di bawah 18 tahun terkubur di halaman privasi yang sangat panjang.
- [x] `siti-11` (sedang, /privasi) Kolom "Lama disimpan" tidak terlihat di HP.
- [x] `fakta-6` (sedang, /privasi) Tanggal "Terakhir diperbarui" kebijakan privasi tidak berubah walau isinya sudah berubah. Tanggal pembaruan dipisah dari versi persetujuan, yang tetap 2026-12-08.

## 13. Foto dan twibbon

19 dari 21 selesai.

- [x] `kode-2` (sedang, /) Menggulir halaman di atas tumpukan foto malah melempar fotonya.
- [x] `kode-3` (sedang, /galeri) Lightbox tertutup saat foto diklik atau diseret dengan mouse.
- [x] `kode-4` (sedang, /galeri) Usapan vertikal di lightbox mengganti foto.
- [x] `kode-5` (sedang, /twibbon/ayo-kuliah-2027) Twibbon terunduh tanpa bingkai bila foto dipilih sebelum bingkai selesai dimuat.
- [x] `kode-10` (kecil, /galeri) Saat jaringan lambat, keterangan foto baru tampil di bawah foto lama.
- [x] `kode-11` (kecil, /galeri) Tombol Kembali keluar dari galeri, bukan menutup foto, dan hash filter hilang.
- [x] `kode-20` (poles, /galeri, /) Detail kecil: salin gagal tetap dianggap berhasil, filter cepat memunculkan galat, animasi kartu hilang.
- [x] `kritikus-cakupan-10` (kecil, /galeri) Foto galeri malah mengecil saat HP diputar mendatar.
- [x] `nisa-6` (sedang, /, /galeri) Pergantian foto di beranda dan lightbox tidak diumumkan.
- [x] `nisa-7` (sedang, /galeri) Lightbox di HP tidak punya tombol sebelumnya dan berikutnya.
- [x] `nisa-17` (kecil, /twibbon/ayo-kuliah-2027) Twibbon: fokus hilang setelah memilih foto dan cara papan ketik tidak disebut.
- [x] `visual-hp-11` (sedang, /galeri) Filter galeri terpotong di HP dan jumlah foto tersembunyi.
- [x] `visual-hp-16` (kecil, /) Petunjuk "geser fotonya" tertutup foto.
- [x] `visual-laptop-b-18` (poles, /galeri) Teks Galeri masih memakai kata "Saring", padahal istilah yang dipilih "filter".
- [x] `performa-6` (sedang, /galeri) Galeri mengirim foto dua kali lebih lebar dari yang ditampilkan.
- [x] `performa-7` (sedang, /) Enam foto tumpukan beranda diunduh sekaligus, padahal satu yang dilihat.
- [x] `performa-11` (poles, /twibbon/ayo-kuliah-2027) Bingkai twibbon berupa PNG 185 KB, padahal WebP lossless 103 KB. Bingkai WebP lossless, piksel dan transparansinya sama persis dengan PNG.
- [ ] `rizky-13` (poles, /twibbon/ayo-kuliah-2027) Twibbon hanya untuk peserta, tidak bisa dipakai tentor dan fasilitator. _(sebagian)_ Halaman menyebut twibbon ini untuk peserta. Bingkai untuk relawan menunggu pemilik.
- [x] `rizky-14` (kecil, /twibbon/ayo-kuliah-2027) Caption twibbon mengarah ke beranda, bukan ke halaman daftar.
- [ ] `rizky-15` (kecil, /twibbon/ayo-kuliah-2027) Pesan "Twibbon diunduh" selalu muncul, belum teruji di browser dalam Instagram. _(sebagian)_ Pesan sesudah unduh memberi jalan keluar bila foto tidak tersimpan. Uji di aplikasi Instagram pada HP asli belum dilakukan.
- [x] `rizky-16` (poles, /twibbon/ayo-kuliah-2027) Editor twibbon di HP menyebut "roda mouse" dan memberi tiga baris tombol.

## 14. Akses dan kecepatan

19 dari 22 selesai.

- [x] `nisa-5` (sedang, /, /bimbel) Foto beranda, pita tagar, dan video bergerak terus tanpa tombol jeda. Tumpukan foto, pita, dan video punya tombol jeda.
- [x] `nisa-8` (sedang, /, /galeri, /bimbel, /ayo-terlibat) Garis fokus hampir tidak terlihat di latar gelap.
- [x] `nisa-9` (sedang, semua) Elemen berfokus tertutup header saat memakai Shift+Tab.
- [x] `nisa-10` (sedang, /galeri, /perjalanan, /panduan-relawan) Bilah lengket memakan 62 persen layar pada zoom 400%.
- [x] `nisa-12` (kecil, /perjalanan) Semua 11 foto di garis waktu tidak punya teks alternatif.
- [x] `nisa-14` (sedang, /daftar, /, /kegiatan) Kartu pendaftaran tanpa judul dan nama tautannya sangat panjang.
- [x] `nisa-15` (kecil, /galeri, /bimbel, /) Pilihan aktif hilang di mode kontras tinggi.
- [x] `nisa-16` (kecil, /, /bimbel) Tombol kota di peta tidak memberi hasil bagi pembaca layar, dan daftar kota dibaca berulang.
- [x] `nisa-18` (kecil, /program/ayo-berbagi) Angka baju berubah 58 kali di area aria-live dalam satu tekan. Belum dicoba dengan pembaca layar sungguhan.
- [x] `kode-8` (kecil, /perjalanan) Baris tahun di Perjalanan tidak ikut bergeser di HP, dan aria-current kosong.
- [x] `kode-9` (kecil, /daftar, /bimbel, /tentang) Halaman tercetak sebagian kosong.
- [x] `kode-15` (poles, semua) Tanpa JavaScript, menu HP mati dan banyak tombol tidak berfungsi.
- [x] `kode-17` (kecil, semua) HTML disimpan 1 jam, dan 404 di /_astro disimpan setahun.
- [x] `kode-18` (poles, semua) Situs belum punya Content-Security-Policy dan Permissions-Policy.
- [x] `kritikus-cakupan-11` (kecil, /bimbel, /ayo-terlibat) Cetakan /bimbel dan /ayo-terlibat menghilangkan semua jawaban FAQ dan isi tab lain.
- [x] `performa-2` (kecil, semua) Isi halaman tetap tersembunyi selamanya bila skrip gerak gagal berjalan.
- [ ] `performa-9` (poles, semua) Font utama tidak di-preload dan baru ditemukan setelah CSS selesai. _(tidak dikerjakan)_ Opsional. Font sudah dimuat cepat dan teks tampil sejak awal dengan font pengganti.
- [ ] `performa-10` (poles, /, /bimbel, /perjalanan) Font tulisan tangan 75 KB dimuat untuk 61 huruf dan satu ketebalan. _(tidak dikerjakan)_ Opsional. Berkasnya disimpan browser setelah kunjungan pertama.
- [x] `performa-12` (kecil, /bimbel) Poster video diunduh di awal walau videonya jauh di bawah. Belum dicoba di iPhone asli.
- [ ] `performa-14` (poles, /daftar, /perjalanan) Teks bergeser sedikit saat font pengganti ditukar. _(tidak dikerjakan)_ Opsional. Pergeserannya kecil.
- [x] `visual-laptop-a-3` (sedang, /) Pita tagar beranda kehabisan isi lalu melompat di layar lebar.
- [x] `visual-laptop-a-4` (sedang, /bimbel) Pita kampus terpotong permanen bagi pengguna yang mengurangi gerak.

## 15. Sisa detail kecil

24 dari 25 selesai.

- [x] `bahasa-14` (poles, semua) Kalimat janggal di teks yang berulang.
- [x] `bahasa-16` (poles, semua) Ejaan yang belum sesuai KBBI dan EYD.
- [x] `bahasa-18` (poles, semua) Rentang tanggal ditulis dengan tiga cara.
- [x] `kode-14` (kecil, /ayo-terlibat, /bimbel, /karya-digital, /) Tab yang dipilih tidak tersimpan di alamat, dan hash rusak mematikan semua tab.
- [x] `rizky-11` (kecil, /twibbon, /Daftar, /daftar/Seminar, /Panduan-relawan, /seminar) Tautan yang mudah ditebak berakhir di 404, termasuk huruf besar otomatis dari HP.
- [x] `yoga-15` (kecil, /tidak-ada-halaman) Halaman 404 hanya memberi satu jalan keluar.
- [x] `waktu-17` (poles, semua) Tahun hak cipta di footer tetap 2026 setelah tahun berganti.
- [x] `seo-14` (poles, semua) Salinan penuh situs terbuka di web.app dan firebaseapp.com. Pengunjung kertas-kosong.web.app dipindahkan ke kertaskosong.id.
- [x] `visual-hp-2` (sedang, /program/ayo-kuliah) Tabel seminar terpotong di HP tanpa petunjuk bisa digeser.
- [x] `visual-hp-4` (sedang, / dan /kegiatan) Poster kegiatan terpotong tepat di tengah tulisan dan wajah.
- [x] `visual-hp-5` (sedang, / dan /bimbel) Tombol peta menutupi titik Medan dan Binjai di HP.
- [x] `visual-hp-6` (poles, semua) Garis buku melintasi teks paragraf di bagian atas halaman.
- [x] `visual-hp-7` (kecil, / dan /dampak) Angka statistik dalam satu baris tidak sejajar.
- [x] `visual-hp-10` (kecil, /bimbel, /program/ayo-berbagi, /kegiatan) Foto yang sama muncul dua kali di satu halaman.
- [x] `visual-hp-14` (poles, /kontak dan /daftar) Ikon kontak berbeda dari ikon di footer.
- [x] `visual-hp-15` (kecil, semua) Footer HP sangat panjang dan email tampil dua kali.
- [x] `visual-hp-17` (kecil, /) Kisi tiga foto di beranda tidak rata bawah.
- [x] `visual-hp-18` (poles, /bimbel, /dampak, /perjalanan, /program) Detail kecil: ikon menyusut, pil terlipat, dan kata terputus.
- [x] `visual-laptop-a-14` (kecil, /tentang) Foto tim di Tentang didominasi atap, dan foto hero memotong orang di tepi kiri.
- [x] `visual-laptop-a-18` (poles, / dan /bimbel) Detail kecil yang belum rapi di beranda dan Bimbel.
- [x] `visual-laptop-b-6` (sedang, /program/ayo-berbagi) Alur Ayo Berbagi menyisakan ruang kosong besar untuk lima kartu pendek.
- [x] `visual-laptop-b-7` (poles, /program/ayo-berbagi) Foto langkah "Buka celengan" gelap dan pecah, langkah "Data penerima" memakai gambar pensil Ayo Menulis.
- [x] `visual-laptop-b-8` (kecil, /program/ayo-menulis) Foto juara lomba esai ditempel di bagian buku tanpa keterangan. Nama lomba dan peringkat menunggu pemilik.
- [x] `visual-laptop-b-13` (kecil, /karya-digital) Aplikasi Mandu disebut ada di Google Play, tetapi tautannya tidak ada.
- [ ] `visual-laptop-b-14` (kecil, /karya-digital) Karya Digital menjelaskan Portal Bimbel dua kali, tetapi tidak menampilkan satu pun layarnya. _(sebagian)_ Penjelasan ganda dihapus. Tangkapan layar portal menyusul.

## 16. Portal (rilis terpisah)

3 dari 5 selesai.

- [x] `dinda-2` (sedang, /daftar/seminar (layar portal)) Layar pertama setelah memindai QR seminar tidak menyebut seminar sama sekali. Layar buat akun menulis "Daftar sebagai peserta Seminar Ayo Kuliah 2027".
- [x] `siti-16` (sedang, portal: /program/bimbel-ayo-kuliah-2027/daftar/peserta) Layar daftar portal tidak punya tautan privasi, bantuan, atau jalan kembali ke website. Di bawah formulir ada tautan Kebijakan Privasi, Bantuan, dan kertaskosong.id.
- [ ] `nisa-3` (sedang, /daftar/tentor) Portal pendaftaran kosong bagi pembaca layar sampai tombol berbahasa Inggris ditekan. _(sebagian)_ Tombolnya sekarang berbahasa Indonesia. Isi portal tetap baru terbaca sesudah tombol itu ditekan, bawaan Flutter.
- [x] `seo-15` (kecil, https://portal.kertaskosong.id/sitemap.xml) Sitemap portal mendaftarkan URL yang kanoniknya menunjuk ke beranda portal.
- [ ] `kritikus-cakupan-4` (kecil, portal: /v) Memeriksa surat lewat QR harus mengunduh portal 5,8 MB, dan layar muatnya bertuliskan "Bimbel Ayo Kuliah". _(sebagian)_ Layar muatnya sekarang menulis "Verifikasi dokumen". Unduhannya berkurang sekitar 2,2 MB (A-229).

## 17. Google di luar web

1 dari 5 selesai.

- [ ] `seo-1` (sedang, semua) Aset milik sendiri belum menautkan situs (blog lama dan video YouTube). _(menunggu)_ Baris tautan di blog lama dan deskripsi video diisi pemilik.
- [ ] `seo-9` (sedang, semua) Belum ada tautan dari sekolah mitra dan media lokal. _(menunggu)_ Pemilik meminta SMAN 1 Kembangbahu lebih dulu.
- [ ] `seo-10` (kecil, semua) Profil resmi perlu nama, situs, dan kota yang sama. _(sebagian)_ Google Play, LinkedIn, dan YouTube sudah menautkan kertaskosong.id, dan website menautkan balik Google Play. Bio Instagram diubah pemilik.
- [ ] `seo-11` (kecil, /kontak) Google Business Profile kemungkinan tidak memenuhi syarat, Wikidata perlu sumber dulu. _(tidak dikerjakan)_ Google Business Profile butuh alamat yang menerima tamu, dan Wikidata butuh sumber lebih dulu.
- [x] `seo-17` (sedang, /kegiatan/seminar-ayo-kuliah-2027, /bimbel, /daftar) Minta pengindeksan halaman 2027 sebelum pendaftaran dibuka. Diminta 25 Desember 2026; cek lagi sekitar 8 Januari 2027.

## 18. Butuh bahan atau keputusan pemilik

1 dari 9 selesai.

- [ ] `andi-8` (kecil, /dampak) Kenaikan tryout 6 persen tidak menyebut jumlah peserta yang mengerjakan. _(menunggu)_
- [ ] `andi-12` (kecil, /galeri) Galeri tidak menyebut izin pakai, kredit, atau cara meminta foto asli. _(menunggu)_
- [ ] `ratna-15` (poles, /perjalanan) Linimasa melompati 2023 tanpa penjelasan di bawah judul "terus-menerus". _(menunggu)_
- [ ] `raka-13` (sedang, /panduan-relawan) Hari dan jam kelas tidak disebut di mana pun, dan bentrok kuliah baru dibahas setelah diterima. _(menunggu)_
- [ ] `kritikus-peningkatan-2` (kecil, /bimbel, /dampak, beranda) Tidak ada satu pun cerita atau kutipan alumni dan peserta. _(menunggu)_
- [ ] `kritikus-peningkatan-3` (kecil, /program/ayo-kuliah (halaman baru /panduan-kuliah)) Info jalur masuk kuliah dan KIP Kuliah belum ada, padahal disebut sebagai hambatan utama siswa. _(sebagian)_ Tautan resmi SNPMB dan KIP Kuliah sudah ada. Halaman panduan lengkap belum direncanakan.
- [x] `kritikus-peningkatan-5` (kecil, /ayo-terlibat, /daftar) Calon tentor tidak tahu berapa orang yang dibutuhkan dan mapel mana yang masih kosong.
- [ ] `kritikus-peningkatan-10` (poles, /dampak, /bimbel) 50 sekolah asal peserta dan 36 kampus tentor hanya disebut jumlahnya. _(menunggu)_
- [ ] `kritikus-peningkatan-11` (poles, /daftar, /daftar/seminar, /daftar/peserta, /daftar/tentor, /daftar/fasilitator) Panitia tidak bisa tahu poster atau kanal mana yang membawa pendaftar. _(menunggu)_

## 19. Tidak dikerjakan

0 dari 4 selesai.

- [ ] `performa-5` (poles, /panduan-relawan) Sepertiga berkas PDF panduan adalah data dobel. _(tidak dikerjakan)_ Diperbaiki bila buku dirender ulang.
- [ ] `visual-laptop-b-16` (poles, /perjalanan, /privasi, /kegiatan/*) Tepi kiri isi berubah-ubah antarhalaman dan tidak lurus dengan judulnya. _(tidak dikerjakan)_ Soal selera.
- [ ] `kritikus-peningkatan-7` (kecil, semua) Situs tidak punya tempat untuk kabar terbaru, semua diarahkan ke Instagram. _(tidak dikerjakan)_ Kabar tetap lewat Instagram supaya tidak ada halaman yang basi.
- [ ] `kritikus-peningkatan-9` (poles, /bimbel) Belum ada contoh soal yang bisa dicoba sebelum mendaftar bimbel. _(tidak dikerjakan)_ Soal tidak boleh masuk repo publik. Latihan tersedia di portal.
