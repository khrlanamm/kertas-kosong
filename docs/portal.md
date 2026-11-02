# Portal Bimbel

Aplikasi Flutter di `apps/portal`, versi web dulu, lalu Android dari kode yang sama. Backend-nya Firebase: Authentication, Firestore, Cloud Functions (`functions/`), dan Storage.

## Fitur tahap ini

**Akun**
- Masuk dengan Google atau email dan kata sandi, termasuk daftar akun dan lupa kata sandi.
- Akun email dan kata sandi wajib memverifikasi email sebelum melanjutkan, dengan tombol kirim ulang. Akun Google tidak perlu. Server juga memeriksanya di `daftarProgram` dan `mulaiSubtes`.
- Pengguna baru wajib melengkapi profil: nama, asal sekolah, kelas atau status, kota, nomor WhatsApp (opsional), persetujuan penggunaan data, dan pernyataan 18 tahun ke atas atau sudah diizinkan orang tua/wali.
- Peserta bisa menghapus akun beserta profil, pendaftaran, dan hasil tryout-nya dari halaman Profil. Akun admin harus diturunkan perannya dulu.
- Halaman masuk memberi peringatan di browser bawaan aplikasi seperti Instagram dan TikTok, karena Google menolak login dari sana.
- Dua peran, yaitu **siswa** dan **admin**, disimpan di `pengguna/{uid}.peran`. Semua akun baru otomatis menjadi siswa.

**Admin**
- Membuat tryout dari template UTBK-SNBT 2026 atau dari nol.
- Mengatur status draf/terbit, jadwal buka dan tutup dalam WIB, serta aturan pengerjaan:
  - acak urutan soal;
  - acak urutan pilihan jawaban;
  - urutan subtes tetap atau bebas;
  - hasil langsung tampil, atau baru ada setelah tryout ditutup dan skor dihitung;
  - pembahasan dibuka setelah tryout ditutup.
- Mengelola subtes: nama, durasi (boleh desimal, misalnya 42,5 menit), target jumlah soal, dan urutan.
- Menyusun soal dalam empat tipe (lihat di bawah).
- Membuat bacaan atau stimulus yang dipakai beberapa soal sekaligus.
- Editor soal mendukung Markdown, tabel, rumus LaTeX, dan unggah gambar, dengan pratinjau langsung beserta kuncinya.
- Tab Hasil:
  - jumlah benar per subtes;
  - subtes yang sedang dikerjakan tiap peserta;
  - hitung skor berbobot;
  - hitung ulang setelah kunci diperbaiki;
  - unduh CSV;
  - bantu peserta yang mengalami kendala (lihat di bawah).
- Mengatur peran pengguna.
- Mencoba tryout sebagai peserta kapan saja. Percobaan admin tidak ikut dinilai.

**Program, pendaftaran, dan jadwal**
- Admin membuat program **Seminar** atau **Bimbel** dengan pengaturan berikut:
  - periode pendaftaran (WIB) dan kuota;
  - verifikasi panitia, atau langsung diterima;
  - waktu dan tempat acara (seminar);
  - daftar kelas (bimbel, bawaan A dan B).
- Data pendaftaran sesuai permintaan:

  | Program | Data |
  |---|---|
  | Seminar | nama, kelas, sekolah, email, nomor HP, alamat, kota, serta 1-3 pilihan jurusan dan kampus |
  | Bimbel | semua data seminar, ditambah tanggal lahir dan pertanyaan apakah siswa eligible SNBP. Nomor pendaftaran SNBP wajib diisi jika jawabannya "ya". Peserta di bawah 18 tahun wajib mengisi nama dan nomor HP orang tua atau wali |

- Data yang sudah pernah diisi dipakai ulang. Siswa yang sudah mendaftar seminar mendapati formulir bimbelnya sudah terisi, dan cukup menambah data pelengkap.
- Pendaftaran diproses Cloud Function `daftarProgram`, yang menjaga periode, kuota, dan validasi data. Siswa bisa mengubah data atau membatalkan pendaftaran selama periode masih dibuka dan panitia belum memutuskan.
- Admin mengelola pendaftar di satu tabel:
  - terima atau tolak, satu per satu atau "Terima semua yang menunggu";
  - pilih kelas per siswa, atau tekan **Bagi kelas otomatis** untuk membagi rata ke kelas A/B sesuai urutan mendaftar;
  - beri catatan panitia yang terlihat oleh siswa;
  - unduh CSV;
  - hapus data pendaftar setelah pendaftaran ditutup.
- Admin mengatur jadwal bimbel per pertemuan: materi, tanggal, jam (WIB), kelas (semua, A, atau B), tautan Zoom, dan catatan.
- Siswa yang diterima melihat jadwal kelasnya di beranda (pertemuan terdekat) dan di halaman **Jadwal bimbel**, lengkap dengan tombol masuk kelas daring. Siswa yang belum diterima tidak bisa membaca jadwal, karena isinya tautan kelas.
- Tryout bisa dibatasi untuk peserta yang diterima di program tertentu, dan dicek di server.

**Bantuan saat tryout berjalan**

Tombol bantuan di tab Hasil menjalankan Cloud Function `aturPengerjaan`, hanya untuk admin:

| Tindakan | Untuk | Efek |
|---|---|---|
| Tambah waktu | Subtes yang sedang berjalan | Hitung mundur peserta langsung berubah |
| Buka ulang | Subtes yang selesai atau habis waktunya | Jawaban tetap ada, peserta menekan Lanjutkan |
| Ulang dari awal | Subtes mana pun yang sudah dimulai | Jawaban dihapus, peserta mengulang dengan waktu penuh |

Waktu tidak bisa melewati waktu tutup tryout. Jika tryout sudah tutup, perpanjang waktu tutupnya dulu di tab Pengaturan. Setiap tindakan dicatat di `sesi.riwayatAdmin` dan terlihat di dialog bantuan. Setelah membuka ulang subtes pada tryout yang skornya sudah dihitung, tekan **Hitung ulang skor**.

**Pengawasan saat mengerjakan tryout** (bisa diatur per tryout)
- **Tanda air** berisi nama, email, dan waktu peserta di seluruh area soal, sehingga foto atau screenshot yang tersebar bisa dilacak.
- **Soal tidak bisa disalin:**
  - teks tidak bisa diblok;
  - salin (Ctrl+C) dan klik kanan diblokir;
  - cetak (Ctrl+P) diblokir, dan halaman tetap kosong jika dicetak lewat menu browser.
- **Soal ditutup** saat peserta pindah tab, pindah aplikasi, atau meninggalkan jendela. Untuk melanjutkan, peserta harus menekan tombol, dan kejadiannya tercatat.
- **Dicatat sebagai pelanggaran:**
  - pindah tab atau jendela;
  - mencoba menyalin;
  - menekan tombol Print Screen (clipboard juga dikosongkan, jika browser mengizinkan);
  - membuka alat pengembang;
  - keluar dari layar penuh (jika layar penuh diwajibkan).
- **Opsi wajib layar penuh**, dan **kumpulkan otomatis** setelah 3, 5, atau 10 pelanggaran.
- **Admin melihat jumlah pelanggaran** setiap peserta di tab Hasil (juga di CSV), beserta rincian jenis dan waktu tiap kejadian.
- **Catatan tidak bisa dihapus** peserta: rules hanya mengizinkan jumlahnya bertambah.

Batasannya: di browser, tangkapan layar tidak bisa diblokir sepenuhnya, karena itu fitur sistem operasi. Begitu juga foto dari HP lain. Pengawasan web menyulitkan, mendeteksi, dan membuat bocoran bisa dilacak. Aplikasi Android yang direncanakan bisa memblokir sepenuhnya lewat `FLAG_SECURE`.

**Siswa**
- Daftar tryout dengan statusnya: akan dibuka, bisa dikerjakan, sedang dikerjakan, selesai, atau ditutup.
- Halaman pengerjaan bergaya CBT UTBK:
  - hitung mundur berdasarkan jam server;
  - bacaan di samping soal (di HP bisa dilipat);
  - daftar nomor soal;
  - tanda ragu-ragu;
  - jawaban tersimpan otomatis;
  - pengumpulan otomatis saat waktu habis.
- Subtes dikerjakan berurutan. Jika koneksi putus, peserta bisa melanjutkan dengan sisa waktu yang tetap berjalan.
- Hasil per subtes dan halaman pembahasan: jawaban peserta, kunci, dan penjelasan.

## Tipe soal

Format UTBK-SNBT 2026 memakai tiga bentuk soal: pilihan ganda lima opsi, pilihan majemuk kompleks dalam bentuk tabel dua pilihan, dan isian singkat. Portal mendukung ketiganya, ditambah pilihan ganda kompleks berbentuk centang yang banyak dipakai di latihan soal.

| Tipe | Cara menjawab | Dinilai benar jika |
|---|---|---|
| Pilihan ganda | Pilih satu dari A-E | Sama dengan kunci |
| Pilihan ganda kompleks | Centang semua yang benar | Semua pilihan tepat, tidak kurang dan tidak lebih |
| Tabel benar/salah | Setiap pernyataan dijawab dengan salah satu dari dua kolom. Label kolom bisa Benar/Salah, Ya/Tidak, Sesuai/Tidak Sesuai, Mendukung/Tidak Mendukung, atau Fakta/Opini | Semua baris tepat |
| Isian singkat | Ketik angka, kata, atau frasa | Cocok dengan salah satu jawaban yang diterima |

Untuk isian angka:
- "2,5", "2.5", dan "5/2" dianggap sama;
- admin bisa memberi toleransi, misalnya ±0,01;
- admin bisa memasukkan beberapa jawaban yang diterima.

Untuk isian teks, huruf besar/kecil dan spasi berlebih diabaikan.

Seperti UTBK, setiap soal bernilai 1 atau 0 tanpa nilai minus.

Template UTBK-SNBT 2026 (160 soal, 195 menit, tanpa jeda):

| Subtes | Soal | Waktu |
|---|---|---|
| Penalaran Umum (PU) | 30 | 30 menit |
| Pengetahuan dan Pemahaman Umum (PPU) | 20 | 15 menit |
| Pemahaman Bacaan dan Menulis (PBM) | 20 | 25 menit |
| Pengetahuan Kuantitatif (PK) | 20 | 20 menit |
| Literasi dalam Bahasa Indonesia | 30 | 42,5 menit |
| Literasi dalam Bahasa Inggris | 20 | 20 menit |
| Penalaran Matematika | 20 | 42,5 menit |

Pada 2026, PU dibagi lagi menjadi penalaran induktif, deduktif, dan kuantitatif (masing-masing 10 soal, 10 menit). Pembagian ini bisa dibuat sebagai tiga subtes terpisah jika diperlukan.

### Skor

Jika hasil diatur tampil segera, jumlah benar dihitung saat subtes dikumpulkan. Jika tidak, jumlah benar tidak ditulis sama sekali sampai tryout ditutup dan admin menekan **Hitung skor**, karena peserta bisa membaca dokumen sesinya sendiri. Admin pun belum melihat jumlah benar selama tryout berjalan, tetapi tetap melihat progres dan pelanggaran.

**Hitung skor** menghasilkan skor berbobot pada skala 200-1000.

Cara menghitung bobot setiap soal: `bobot = 0,1 + 0,9 × (1 - p)`, dengan `p` adalah proporsi peserta yang menjawab benar. Soal yang jarang dijawab benar bernilai lebih tinggi. Ini perkiraan bergaya IRT, bukan IRT resmi SNPMB.

Skor rata-rata peserta dihitung dari seluruh subtes tryout. Subtes yang tidak dikerjakan bernilai 200, sama dengan lembar kosong, supaya peserta yang hanya mengerjakan sebagian tidak mengungguli peserta yang mengerjakan semuanya.

## Keamanan

- Soal, kunci, dan bacaan hanya bisa dibaca admin (`firestore.rules`).
- Peserta menerima soal tanpa kunci lewat Cloud Function `mulaiSubtes`, dan hanya saat subtesnya berjalan.
- Waktu mulai dan batas waktu ditentukan server. Rules menolak jawaban setelah batas waktu (dengan tenggang 5 detik) dan menolak jawaban untuk soal di luar sesinya.
- Jawaban dinilai di server (`kumpulkanSubtes`, `hitungSkor`). Kunci baru dikirim ke peserta lewat `pembahasan` setelah tryout ditutup, dan hanya jika admin mengizinkan.
- Rincian benar/salah per soal tidak disimpan di dokumen yang bisa dibaca peserta.

- Data pendaftar hanya bisa dibaca pemiliknya dan admin. Pendaftar hanya bisa ditulis lewat Cloud Function, dan admin hanya bisa mengubah status, kelas, dan catatan.

Tes otomatisnya ada di `functions/test`:

| Tes | Isi | Perintah |
|---|---|---|
| Penilaian dan validasi | Logika penilaian dan validasi data pendaftaran (unit test) | `npm test` |
| Rules dan alur | Rules Firestore, alur ujian, pendaftaran, akses jadwal, catatan pelanggaran, bantuan tryout, verifikasi email, dan penghapusan data di emulator | `npm run test:emulator` |

## Menjalankan di komputer

Kebutuhan:
- Node.js 22;
- Flutter 3.47 atau lebih baru;
- Java (untuk emulator Firestore);
- Firebase CLI.

```sh
cd functions && npm install && cd ..
firebase emulators:start --project demo-kertas-kosong
```

Di terminal lain:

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
1. Daftar akun di portal.
2. Buka Emulator UI → Firestore → `pengguna/<uid>`.
3. Ubah `peran` menjadi `admin`.

## Menayangkan

Portal sudah tayang di [kertas-kosong-portal.web.app](https://kertas-kosong-portal.web.app). Konfigurasi Firebase yang sudah diterapkan:

| Layanan | Pengaturan |
|---|---|
| Paket | Blaze |
| Authentication | Google dan Email/Password, domain portal sudah diizinkan |
| Firestore | `asia-southeast2` |
| Storage | `kertas-kosong.firebasestorage.app`, `asia-southeast2` |
| Hosting | situs `kertas-kosong` (website) dan `kertas-kosong-portal` (portal) |
| Functions | `asia-southeast2`, Node.js 22 |
| App Check | Opsional. Isi `FIREBASE_APP_CHECK_KEY` di `env/produksi.json` untuk mengaktifkan. Portal belum menegakkannya |

Untuk deploy dari komputer baru:

1. Masuk dengan akun pemilik project: `firebase login`.
2. Salin `apps/portal/env/produksi.contoh.json` menjadi `apps/portal/env/produksi.json`, lalu isi dari Project settings → Your apps → Web app. Berkas ini tidak masuk git.
3. Taruh `secrets/firebase-adminsdk.json` untuk media website.
4. Pasang dependensi: `npm --prefix functions install` dan `npm --prefix apps/web install`.
5. Bangun portal sekali, karena Firebase memeriksa foldernya sebelum deploy:
   ```sh
   cd apps/portal && flutter build web --release --dart-define-from-file=env/produksi.json && cd ../..
   ```
6. Deploy:
   ```sh
   firebase deploy --only functions,firestore,storage,hosting
   ```

Admin pertama: masuk ke portal, lengkapi profil, lalu jalankan:

```sh
node functions/scripts/jadikan-admin.mjs email@contoh.id
```

Setelah itu admin lain bisa diatur dari menu Pengguna di portal.

`storage.rules` membaca peran admin dari Firestore, jadi service agent Storage butuh peran `roles/firebaserules.firestoreServiceAgent`. Tanpa peran itu, unggah gambar soal gagal.

Jika gambar soal tidak tampil, portal memuatnya lewat elemen `<img>` sebagai cadangan. Untuk performa terbaik, atur CORS bucket Storage seperti dijelaskan di [dokumentasi Firebase](https://firebase.google.com/docs/storage/web/download-files#cors_configuration).

### Header hosting

`firebase.json` memberi semua rute portal `Cache-Control: no-cache` dan header keamanan. CSP masih `Content-Security-Policy-Report-Only`, jadi pelanggaran hanya tercatat di konsol browser. Uji di emulator mencatat satu skrip inline yang belum dikenali sumbernya. Temukan sumbernya, izinkan lewat hash jika memang diperlukan, dan periksa alur masuk Google, tryout, dan unggah gambar di produksi sebelum mengganti nama header menjadi `Content-Security-Policy`.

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

## Pendaftaran: keputusan yang diambil

Pendaftaran pindah dari Google Form ke portal. Keputusan pengurus:

- **Seminar dan bimbel didaftarkan lewat portal.** Seminar langsung diterima, bimbel diverifikasi panitia.
- **Data seminar:** nama, kelas, sekolah, email, nomor HP, alamat, serta minat jurusan dan kampus.
- **Data bimbel:** data seminar, ditambah tanggal lahir dan status eligible SNBP. Nomor SNBP diisi jika eligible.
- **Pembagian kelas** (biasanya A dan B) dilakukan admin di portal.
- **Jadwal bimbel** diatur admin dan dilihat siswa di portal.

Sesuai UU Pelindungan Data Pribadi, portal tidak meminta unggahan berkas identitas. Data pendaftar hanya bisa dibaca admin dan pemiliknya.

**Masa simpan:** data pendaftar disimpan paling lama 2 tahun setelah program selesai, sesuai `/privasi`. Daftar program memberi label **Tinjau data pendaftar** 2 tahun setelah pendaftaran ditutup. Admin menghapusnya dengan tombol **Hapus data pendaftar** di tab Pendaftar, yang juga mengosongkan salinannya di profil. Setelah itu program bisa dihapus jika sudah tidak diperlukan.

Data Firestore portal lama (`rekaman`, `kehadiran`, `jadwal_tryout`, `tautan_penting`, `tryout`) masih tersimpan, tetapi terkunci oleh rules dan tidak dipakai portal baru.

## Rencana berikutnya

1. Impor soal massal dari spreadsheet, supaya 160 soal tidak diketik satu per satu.
2. Notifikasi email atau WhatsApp saat pendaftaran diterima.
3. Rekaman kelas dan presensi, menggantikan tautan di portal lama.
4. Versi Android, notifikasi FCM (pengingat tryout), dan `FLAG_SECURE` di layar tryout.
5. Tegakkan App Check dan CSP setelah tryout uji.
