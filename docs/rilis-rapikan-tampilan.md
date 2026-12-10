# Rilis rapikan tampilan admin dan anggota, 10 Desember 2026

Pemilik mengeluh tentang langkah Pendaftaran di editor program: peringatan kesiapan bertumpuk dan tidak bisa dilipat, dan kartu Peserta, Tentor, dan Fasilitator ada dalam satu gulir panjang. Pemilik lalu meminta audit seluruh panel admin dan halaman anggota. Contoh dari pemilik: logo di kiri atas tidak bisa diklik dan hanya berupa gambar kertas.

- Commit: `f7fb90d` sampai `f05bb53` di `main`. Tag: `rilis-rapikan-tampilan-2026-12-10`.
- Deploy: hanya `hosting:kertas-kosong-portal`, dengan `VERSI_PORTAL=2026-12-10-1548-f05bb53`. Fungsi, rules, dan situs tidak berubah.
- Gate: `flutter analyze` bersih dan 4138 tes portal lulus.

## Keputusan pemilik

- Panel kesiapan terlipat. Panel terbuka sendiri hanya bila ada penghalang terbit. Pilihan buka atau lipat diingat per program selama sesi.
- Logo memakai bilah atas seperti situs: gambar kertas dan tulisan "KOMUNITAS Kertas Kosong". Logo membuka beranda. Untuk admin, beranda adalah halaman Program.
- Cakupan mencakup editor program, halaman admin lain, dan halaman anggota.

## Editor program

1. Panel kesiapan menjadi satu baris: status, jumlah penghalang dan peringatan, dan ringkasan per langkah, misalnya "Penempatan 2 · Jadwal 2". Saat dibuka, butir dikelompokkan per langkah dengan tombol "Buka <langkah>". Butir Pendaftaran milik satu peran punya tautan "Buka tab Tentor" atau "Buka tab Fasilitator". Tombol lipat tidak lagi ikut tergulir hilang.
2. Langkah Pendaftaran punya tab Peserta, Tentor, dan Fasilitator. Tab diberi tanda bila ada isian yang salah atau peringatan kesiapan. Simpan tetap menyimpan ketiga peran.
3. Tombol Simpan menempel di bawah layar pada langkah berisian (Info, Struktur, Pendaftaran, Poin, Sertifikat).
4. Suntingan Jadwal, Penempatan, Hadiah, dan Kabar kini dijaga: pindah langkah, tombol Back peramban, atau menu lain bertanya dulu. Sebelumnya suntingan itu hilang tanpa peringatan. Tombol "Ke langkah Struktur" di Jadwal kini berfungsi.
5. Sertifikat punya tab Pengaturan, Siapkan, Tambahan, dan Daftar, dengan saringan peran, pencarian nama, dan daftar bertahap 50 baris.
6. Struktur memakai baris rapat di layar lebar. Daftar galat Struktur dan daftar bentrok Jadwal dipangkas dengan "Lihat semua".
7. Peringatan lunak Penempatan terlipat dan bisa disaring. Catatan server bisa ditutup.
8. Editor Kabar dan Hadiah punya bilah aksi tetap di atas. Kabar berformulir punya tab Isian dan Hasil, dan pertanyaannya bisa diciutkan.
9. Aksi massal Pendaftar menempel di bawah. Daftar Kabar bisa disaring per status dan jenis. Pemantauan mulai dari fase yang sedang berjalan.

## Halaman admin lain

1. Pengaturan tryout tidak hilang saat pindah tab dan saat membuka soal. Tombol Simpan menempel di bawah. Keluar dengan perubahan yang belum disimpan bertanya dulu, begitu juga di editor soal tryout dan editor Kabar umum.
2. Daftar Program, Tryout, dan Pengguna punya pencarian, saringan berhitungan, dan "Menampilkan X dari Y".
3. Bank soal punya tab Draf, hitungan di tab Diajukan, Perlu revisi, dan Draf, serta pencarian teks dan penulis. Tinjau soal punya "Setujui & berikutnya".
4. Hasil tryout bisa dicari, disaring, dan diurutkan. Peringkat tetap peringkat asli.
5. Di ponsel, tab Subtes & soal memakai deret chip, dan layar QR seminar menaruh tombol buka atau tutup absen di atas QR.

## Halaman anggota

1. Bilah atas bermerek: logo bertulisan membuka beranda. Di layar sempit dengan teks besar hanya gambar kertas yang tampil, tetap bisa diklik.
2. Daftar tryout ada di dalam kerangka anggota, jadi menu bawah atau rel tidak hilang. Menu akun punya Beranda dan Tryout.
3. Beranda: absen seminar yang terbuka selalu paling atas. Kartu Konsultasi naik. "Kelas lain" dan penjelasan tentor terlipat.
4. Halaman program: deskripsi panjang dipendekkan dengan "Selengkapnya", dan tombol utama menempel di bawah di ponsel.
5. Tryout siswa: pesan galat yang ramah dengan "Coba lagi", "Kumpulkan subtes" di daftar soal, dan subtes kosong punya tombol kembali.
6. Jadwal mulai dari kelas sendiri dan fase berjalan. Halaman pertemuan menampilkan tombol Absen untuk peserta. Data saya punya chip lompat ke bagian.
7. Formulir Kabar, Profil, dan bonus di layar QR fasilitator bertanya sebelum perubahan dibuang. Pop-up kabar punya "Lewati semua".

## Belum dikerjakan (menunggu keputusan pemilik)

- Label menu "Alumni" dibanding judul halaman "Konsultasi Jurusan".
- Menggabung kartu Poin, Lencana, dan Riwayat di beranda peserta.
- Hapus akun hanya di satu tempat (Profil atau Data saya).
- Bilah merek di tata letak admin ponsel.

## Catatan

- Pesan singkat (snackbar) masih menutupi bilah aksi bawah sekitar 4 detik. Mencoba memindahkan pesan ke kiri bawah malah menutupi tombol lain, jadi perilaku lama dipertahankan.
- Perubahan diuji dengan tes widget dan tangkapan layar uji. Belum dicek di peramban dengan akun produksi atau di ponsel sungguhan.
