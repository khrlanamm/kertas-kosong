# Audit menyeluruh portal, 24 sampai 27 Desember 2026

Uji ujung ke ujung semua fitur Portal Ayo Kuliah untuk semua peran, dari calon peserta sampai admin, lalu perbaikan semua temuan yang sah. Audit ini melanjutkan [audit E2E 22 Desember](audit-e2e-2026-12.md).

- Rilis: [absen seminar lewat QR](rilis-absen-qr-seminar.md) (25 Desember), [tahap 2](rilis-audit-menyeluruh-1.md) (26 Desember), dan [tahap 3](rilis-audit-menyeluruh-2.md) (27 Desember).
- Kontrak: amandemen A-190 sampai A-230 di [program-bimbel.md](program-bimbel.md).
- Produksi hanya dibaca. Semua uji yang menulis data memakai emulator lokal `demo-kertas-kosong` dengan akun, program, dan nama karangan.

## Cara uji

1. Bermain peran di Chrome tanpa layar dengan banyak akun sekaligus: calon peserta, peserta seminar, peserta bimbel, tentor, fasilitator, alumni, dan admin. Skenarionya hari pendaftaran, hari seminar, hari kelas, tryout dengan dua akun, penyusunan program dari kosong, dan penutupan program.
2. Lebar layar 320, 360, 390, 768, 1280, dan 1440 piksel, ponsel mendatar, teks sampai 200%, papan ketik saja, dan mode pembaca layar Flutter.
3. Keadaan sulit: koneksi lambat, putus tepat sesudah menekan simpan, jam perangkat yang salah, muat ulang di tengah isian, dua tab, dua admin di layar yang sama, dan ganti akun di tab yang sama.
4. Pemeriksa kode membaca server, rules, dan portal secara terpisah dari penguji.
5. Setiap temuan diperiksa ulang oleh orang kedua terhadap kode sebelum diterima. Perbaikannya diberi tes yang gagal di kode lama, ditinjau oleh peninjau yang tidak menulisnya, lalu dilihat lagi di browser.
6. Sebelum tiap rilis: tes penuh, uji mutasi rules bila rules berubah, uji silang portal lama dengan server baru, dan tinjauan akhir seluruh perubahan.

## Angka

| | Jumlah |
| --- | --- |
| Temuan mentah | 592 |
| Sah, seluruhnya atau sebagian | 512 |
| Duplikat atau bukan bug | 81 |
| Butir yang dikerjakan | 501: 11 tinggi, 127 sedang, 363 rendah |
| Tuntas | 498 |
| Sebagian | 2, lihat "Masih terbuka" |
| Tidak perlu diubah lagi | 1, kalimatnya sudah diganti di audit website |
| Catatan tinjauan dan uji ulang yang ikut dibereskan | 212 dari 213 |

Satu temuan kritis, absen seminar lewat QR yang selalu gagal, dikerjakan dan dirilis lebih dulu pada 25 Desember, jadi tidak ikut dihitung di 501 butir. Pemeriksa kedua memutus 593 baris karena satu temuan dipecah menjadi dua.

Jenis butirnya: 239 bug, 69 teks, 62 usul, 56 tampilan, 25 aksesibilitas, 21 dokumen, 20 keamanan, 8 kinerja, dan 1 tes.

## Yang diperbaiki

### Berat

| Temuan | Akibat sebelumnya | Rilis |
| --- | --- | --- |
| Absen seminar lewat QR | Setiap pindaian ditolak dengan "Kode di layar sudah berganti", karena cacat kompilasi dart2js | 25 Desember |
| Kuota penuh | Pendaftar yang sudah terdaftar kehilangan **Ubah data** dan **Batalkan pendaftaran** | Tahap 2 |
| Menghapus pilihan jurusan sesudah gagal menyimpan | Seluruh formulir profil menjadi kotak abu-abu | Tahap 2 |
| "Tinggalkan pengerjaan?" di tengah tryout | Dialog muncul sendiri setiap kali data program berubah | Tahap 2 |
| Tombol mundur di Kelola materi | Tulisan dibuang tanpa bertanya | Tahap 2 |
| Layar QR untuk admin | Tidak ada jalan ke layar QR bila absennya belum dibuka atau sudah ditutup | Tahap 2 |
| Jawaban "1.250" | Dinilai 1,25 | Tahap 2 |
| Gambar soal yang gagal dimuat | Tidak pernah dicoba lagi, padahal peserta dilarang memuat ulang | Tahap 2 |
| Program yang ditandai selesai | Survei dan pengumuman tidak bisa dibuat lagi | Tahap 2 |
| Rumus lebar di ponsel | Sebagian soal dan pilihan terpotong dan tidak bisa digeser | Tahap 3 |
| Tanda baca di soal | "> 5" dan "- 5" tampil sebagai "5", "2*3*4" tampil "234" | Tahap 3 |
| Tanda persen di rumus | Semua yang ditulis sesudahnya hilang | Tahap 3 |

### Kelompok lain

- **Simpanan yang hilang atau ganda.** Dua admin yang menyunting bersamaan, simpanan yang jawaban servernya hilang, dan tombol yang ditekan dua kali tidak lagi saling menimpa atau tersimpan dua kali. Isian yang belum disimpan tidak dibuang tanpa bertanya.
- **Sebab yang salah.** Pesan galat, keadaan kosong, dan layar tertolak sekarang menyebut sebab yang sebenarnya dan jalan keluarnya.
- **Tryout.** Waktu subtes mengikuti server dan baru berjalan saat soalnya bisa tampil. Jawaban saat luring terkirim sekali sesudah tersambung. Batas pelanggaran, bantuan waktu, skor, dan peringkat seri dibetulkan.
- **Data dan privasi.** Masa simpan, penghapusan akun, dan halaman `/privasi` sekarang cocok dengan kode. Hak akses server dan rules diperketat (A-219, A-222).
- **Tampilan dan aksesibilitas.** Ponsel kecil, ponsel mendatar, teks besar, papan ketik, dan pembaca layar.
- **Kecepatan.** Unduhan sebelum halaman pertama tampil berkurang sekitar 2,2 MB. Di jaringan 1,6 Mbps portal siap dalam 22 detik, sebelumnya 34 detik.

## Hasil pemeriksaan

Pada kandidat rilis tahap 3 (commit `4f98bdcd`):

| Pemeriksaan | Hasil |
| --- | --- |
| Unit functions | 3.231 lulus |
| Kontrak Dart dan `flutter analyze` | sama, bersih |
| Tes portal | 6.904 lulus |
| Tes rules | 4.557 lulus |
| Tes alur emulator | 1.003 lulus |
| Pemindai kompilasi dart2js | tidak menemukan pola cacat |
| Uji ulang di Chrome tanpa layar | enam penguji; temuannya dibereskan dan diulang di build akhir |

## Perlu keputusan pemilik

Untuk tiap butir, pilihan yang disarankan sudah dipasang. Tidak ada yang menahan pemakaian portal.

1. **Data tryout.** Jawaban dan hasil tryout tersimpan sampai akunnya dihapus, dan `/privasi` sudah menyebutnya. Menghapusnya bersama data program, 12 bulan sesudah program berakhir, adalah pilihan kebijakan.
2. **Alumni yang datanya diisi sebelum 18 Desember 2026.** Persetujuan mereka hanya menyebut anggota program, sedangkan peserta seminar sekarang ikut melihat kontaknya. Sarannya: beri tahu mereka lewat WhatsApp.
3. **Pengawasan tryout di ponsel.** Biarkan "Hanya dicatat", tanpa batas pelanggaran, sampai dicoba di ponsel sungguhan.
4. **Versi persetujuan** tetap `2026-12-08`. Isi kebijakan bertambah rinci, tetapi tidak meminta izin baru.
5. **Aturan baru jawaban isian angka** hanya berlaku untuk subtes yang dimulai atau dibuka ulang sesudah rilis tahap 2.
6. **Jadwal yang bentrok** diberi peringatan, tetapi tetap boleh disimpan.
7. **Instagram** tetap wajib di profil.
8. **Data seminar** ikut dihapus otomatis 24 bulan sesudah pendaftaran atau absennya ditutup.
9. **Konsultasi Jurusan** bisa dimatikan admin sesudah program selesai. Selama tidak dimatikan, peserta lamanya tetap melihat direktori alumni.
10. **Laporan ke tim Dart** tentang cacat kompilasi yang merusak absen QR. Portal sudah dijaga pemindai di setiap build.

## Masih terbuka

- Gambar soal yang soalnya dihapus atau diganti satu per satu masih tersimpan di Storage. Salinan soal bisa memakai alamat gambar yang sama, jadi pembersihannya perlu fungsi terjadwal baru. Menghapus tryoutnya tetap menghapus semua gambarnya.
- Dialog **Ambil dari tryout** di kampanye poin: dengan pembaca layar menyala, letak kolomnya bisa meleset sesudah tryout dipilih. Sebabnya di framework Flutter; periksa lagi sesudah Flutter diperbarui.
- Penegakan Content-Security-Policy menunggu SDK Firebase dimuat dari berkas sendiri.

## Uji manual

Yang berikut tidak bisa dipastikan dari emulator dan Chrome tanpa layar. Lakukan di ponsel sungguhan sebelum kegiatan pertama.

- [ ] Masuk dengan Google, lalu isi profil dengan foto dari kamera, di Android dan iPhone.
- [ ] Buka tautan pendaftaran dari WhatsApp dan Instagram (browser di dalam aplikasi).
- [ ] Terima email verifikasi dan email atur ulang kata sandi.
- [ ] Pindai QR absen seminar dengan kamera, dari jarak kursi belakang ke proyektor.
- [ ] Kerjakan satu tryout uji di Android dan iPhone: rumus, gambar, layar penuh, layar mati, dan koneksi putus.
- [ ] Buka PDF materi dan sertifikat di Safari.
- [ ] Buka CSV pendaftar, kehadiran, dan peringkat di Excel dan Google Sheets.
- [ ] TalkBack atau VoiceOver: masuk, isi profil, dan baca satu soal berumus.
