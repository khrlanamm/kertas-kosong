# Rilis: perbaikan website tahap 1 (25 Desember 2026)

Tahap pertama dari audit website. Semua temuan dan statusnya ada di [audit-web-2026-12.md](audit-web-2026-12.md).

- Status: **tayang sejak 25 Desember 2026 pukul 13.57 WIB** dengan izin pemilik, dari commit `fe1af41`, tag `rilis-audit-web-1-2026-12-25`.
- Yang di-deploy hanya `hosting:kertas-kosong` (website). Portal, fungsi, rules, dan indeks tidak berubah.

## Yang berubah

1. **Menu.** Ada **Beranda** dan **Kontak**. Menu HP menutupi halaman, bisa digulir saat layar mendatar, dan tertutup dengan Escape atau ketukan di luar menu. Ketukan itu tidak mengenai tautan di bawahnya.
2. **Tombol daftar ikut tanggal** (WIB), tanpa perlu build ulang. Sebelum dibuka: **Buat akun dulu**. Saat dibuka: **Daftar**. Pada 16 Januari 2027 sampai pukul 13.00 untuk seminar: **Absen atau daftar**. Sesudah ditutup: **Cek status di portal**. Kartu fasilitator menulis **Kuota penuh**, sama dengan portal (7 dari 7 pada 25 Desember 2026). Tanggal dan tanda kuota penuh ditulis satu kali di `apps/web/src/data/pendaftaran.ts`.
3. **Halaman Seminar Ayo Kuliah 2027** memuat jam, alamat, peta, cara mendaftar, persiapan akun, sertifikat, akses Konsultasi Jurusan, petunjuk untuk guru yang membawa rombongan, tombol simpan ke Google Kalender, dan tombol bagikan ke WhatsApp.
4. **QR dan alamat `/daftar/seminar`** membuka halaman info seminar lebih dulu. Alamat pendek baru, misalnya `/donasi`, `/masuk`, dan `/pengumuman`, ada di [domain.md](domain.md).
5. **Beranda.** Tautan masuk portal terlihat di layar pertama. Kartu Ayo Kuliah dan urutan kegiatan berganti sendiri setelah pendaftaran dan program selesai.
6. **Kontak** memuat nomor WhatsApp sekretariat, email untuk kemitraan dan media, dan tautan pemeriksa keaslian sertifikat. Halaman `/daftar` memberi petunjuk bila dibuka dari browser di dalam aplikasi seperti Instagram, karena login Google sering ditolak di sana.
7. **Ayo Berbagi** memuat hasil donasi Ramadan 2024, 2025, dan 2026 dari poster resmi, dan tombol cara berdonasi.
8. **Mesin pencari.** Judul, deskripsi, dan gambar pratinjau diperbarui per halaman. Data terstruktur menyebut nama lain komunitas, lokasi, dan akun resmi.
9. **Nama dan angka** disamakan di semua halaman. Portal selalu disebut **Portal Ayo Kuliah**. Tanggal buka, tanggal tutup, dan syarat tiap peran dicocokkan dengan halaman admin portal pada 25 Desember 2026.
10. **Hosting.** Halaman HTML selalu dicek ulang oleh browser (dulu disimpan satu jam), jadi perubahan langsung terlihat. Header keamanan ditambah.

## Tes

- Unit: `situs`, `situs-waktu`, `dokumen`, dan `privasi-konsisten`, 179 lulus. `astro check` tanpa error dan tanpa peringatan.
- Chrome tanpa layar pada build yang sama, lewat `firebase serve`:
  - 28 halaman di 360, 390, 820, 1366, dan 1920 piksel: tidak ada halaman yang meluap ke samping, gambar rusak, atau error di konsol.
  - Status tombol pada 11 waktu, dari 25 Desember 2026 sampai sesudah program selesai.
  - 156 ketukan di luar menu HP: tidak ada yang mengenai tautan lain.
  - 467 tautan dicapai dengan tombol Tab: semuanya terlihat dan tidak tertutup bilah atas.
  - Menu laptop dengan teks diperbesar sampai 200%: semua tombol tetap di dalam layar.
- Tujuh pemeriksa menelusuri ulang perubahan ini, lalu pemeriksa lain mencoba membantah setiap temuannya. Semua yang terbukti sudah diperbaiki.

## Sesudah deploy

- [x] `https://kertaskosong.id/daftar` menjawab 200 dan tidak berputar. Pengalihan `/Daftar` membedakan huruf besar di hosting sungguhan.
- [x] `/daftar/seminar` membuka halaman info seminar. `/daftar/peserta`, `/daftar/tentor`, dan `/daftar/fasilitator` membuka formulir di portal.
- [x] `/donasi` membuka tab donasi.
- [x] `/`, `/og.jpg`, dan satu berkas `/_astro/` menjawab 200 dengan `Cache-Control` yang benar.
- [x] 29 halaman di produksi sama persis dengan hasil build.
- [x] Pengindeksan diminta di Search Console pada 25 Desember 2026 untuk `/galeri`, `/karya-digital`, `/kegiatan`, `/kegiatan/bimbel-ayo-kuliah-2027`, `/privasi`, `/tentang`, dan `/twibbon/ayo-kuliah-2027`. Halaman twibbon ternyata sudah terindeks; enam lainnya belum. Cek lagi sekitar 8 Januari 2027.
- [ ] Buka menu, `/daftar`, dan halaman seminar di iPhone dan Android sungguhan.

## Belum diuji

- HP sungguhan dan browser di dalam aplikasi Instagram atau WhatsApp. Yang diuji hanya tiruannya di Chrome.

## Bila harus dibatalkan

Di Firebase console, buka Hosting situs `kertas-kosong` dan kembalikan ke rilis 24 Desember 2026 pukul 16.11 WIB. Pilihan lain: deploy ulang `hosting:kertas-kosong` dari commit `62409d8`.
