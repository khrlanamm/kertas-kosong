# Catatan rilis: geser jadwal, pendaftaran dengan bukti media sosial, kabar dan formulir

Catatan serah terima untuk Anam, ditulis 5 Desember 2026 dini hari. Branch `integrasi-lima-fitur` berisi M1, M2, dan M3. M4 (sertifikat) belum dikerjakan. `main` dan produksi belum berubah (`57975e0`, tag `rilis-konsultasi-hadiah-2026-12-04`).

## 1. Status: dirilis 5 Desember 2026

Dirilis pagi hari 5 Desember 2026, setelah Anam mengizinkan Dart di macOS dan semua gerbang lolos (bagian 3).

- `main` di-fast-forward ke `c0ad16e`, di-push, dan diberi tag `rilis-lima-fitur-2026-12-05`.
- Indeks naik, dan indeks `kabar(status, mulai desc)` serta override `jawaban.uid` sudah READY.
- Ke-23 fungsi naik satu per satu (06.58 sampai 07.22 WIB) tanpa galat kuota. `periksa-fungsi-publik`: 22 callable publik, termasuk `kelolaKabar`.
- Rules Firestore, rules Storage, dan portal naik dalam satu perintah. `VERSI_PORTAL` yang tayang: `2026-12-05-0723-c0ad16e`.
- Website `/privasi` belum dideploy. Anam menyetujui teksnya. "Terakhir diperbarui" diisi tanggal rilis yang sebenarnya. Versi persetujuan harus selalu naik, dan kenaikannya ikut rilis lanjutan karena server dan portal memakai konstanta yang sama.

### Rilis lanjutan, 5 Desember 2026 10.34 WIB

- Foto formal satu per akun, formulir daftar menampilkan data akun tanpa bisa diubah di sana, daftar di tempat wajib bukti follow, berkas jawaban kabar tidak lagi tertimpa, data profil disimpan sampai akun dihapus (A-148).
- `main` `5855880`, tag `rilis-lanjutan-2026-12-05-final`. Tag `rilis-lanjutan-2026-12-05` menunjuk `a1a5870`, yang tidak pernah dideploy.
- 23 fungsi, rules, portal (`2026-12-05-1034-5855880`), dan website `/privasi` ("Terakhir diperbarui 5 Desember 2026. Versi persetujuan: 2026-12-05.") naik.

### Rilis M4 sertifikat dan templat survei, 5 Desember 2026 14.15 WIB

- Sertifikat terverifikasi (A-149 sampai A-155): langkah admin **Sertifikat**, halaman `/sertifikat`, halaman verifikasi publik `/v/XXXX-XXXX-XXXX` tanpa login, unduh CSV dan QR (ZIP), tempel link berkas, cabut, dan gerbang survei sebelum sertifikat dibuka.
- Templat survei peserta bimbel, tim pengajar bimbel, dan seminar; pilihan Skala 1-5; ringkasan rata-rata di hasil kabar.
- Gerbang: `npm test` 2834, kontrak cocok, `flutter analyze` bersih, `flutter test` 3813, build portal dan website, `astro check` 0 galat, emulator 4920/4920, mutan rules 100/100 (rules sama dengan yang diuji agen server).
- `main` `4c9488c`, tag `rilis-sertifikat-2026-12-05`. 23 fungsi (14.14), rules Firestore dan Storage, portal (`2026-12-05-1414-4c9488c`), dan website naik. 22 callable publik. Tamu bisa membaca `verifikasi/{kode}`, tetapi tidak `sertifikat/{kode}`.
- Belum dicoba tangan di produksi. Skenario S15 di `docs/uji-coba-desember.md` (scan QR tanpa login) dan alur sertifikat di `docs/panduan-admin-bimbel.md` bagian 21.

### Rilis sertifikat tambahan, 5 Desember 2026 18.37 WIB

- Sertifikat tambahan (A-156 sampai A-159) untuk pemateri, narasumber, moderator, MC, panitia, juri, dan orang lain yang tidak mendaftar. Admin menekan **Tambah sertifikat tambahan** di langkah **Sertifikat**, wajib mencentang persetujuan nama tampil di halaman verifikasi, dan boleh menyambungkannya ke akun portal tanpa mendaftarkan orangnya. Tanpa survei wajib. Ikut CSV, QR (ZIP), **Tempel link**, **Ubah**, dan **Cabut**, dan bisa dihapus lewat **Hapus**.
- Disimpan sampai panitia menghapusnya. Ikut terhapus saat akun yang disambungkan dihapus, tetapi tidak saat pemiliknya keluar dari program. `/privasi` mendapat bagian dan baris masa simpan baru. Versi persetujuan tetap `2026-12-05`, karena rilisnya di hari yang sama.
- Gerbang: `npm test` 2871, kontrak cocok, `flutter analyze` bersih, `flutter test` 3838, build portal dan website, `astro check` 0 galat. Emulator penuh 4927/4928: satu-satunya yang gagal adalah asersi baru dari perbaikan tinjauan, yang saat itu berjalan pada `lib` lama. Setelah build ulang, emulator sertifikat dan kaskade lolos 86/86. Rules dan indeks tidak berubah.
- `main` `a92d6d1`, tag `rilis-sertifikat-tambahan-2026-12-05`. 23 fungsi (18.09 sampai 18.35), portal (`2026-12-05-1835-a92d6d1`), dan website naik. 22 callable publik. Tamu tetap bisa membaca `verifikasi/{kode}`, tetapi tidak `sertifikat/{kode}`.
- Belum dicoba tangan di produksi. Langkah 9 sampai 11 skenario S15 di `docs/uji-coba-desember.md`, dan subbagian "Sertifikat tambahan" di `docs/panduan-admin-bimbel.md` bagian 21.

Sebelum rilis, Dart sempat diblokir macOS sejak 4 Desember sekitar pukul 23.37. Anam menyetujui pesan izinnya pada 5 Desember pagi.

## 2. Isi branch

Worktree: `.claude/worktrees/integrasi`. Branch fitur yang sudah digabung:

- `fitur-geser-jadwal` (M1): `kelolaPresensi.geserJadwal`, amandemen A-122.
- `fitur-daftar-sosmed` (M2): ringkasan data akun di formulir daftar, bukti Instagram dan YouTube per program dan per peran, `fotoDari`, `ambilFoto.jenis`. Amandemen A-124 sampai A-129.
- `fitur-kabar-popup` (M3, server): fungsi baru `kelolaKabar`, rules `kabar`, `jawaban`, dan `bacaanKabar`, indeks, registri hapus. Amandemen A-130 sampai A-135.
- `fitur-kabar-portal` (M3, portal):
  - lonceng dan halaman `/kabar`, popup (`PenjagaKabar`), formulir anggota;
  - langkah editor **Kabar**, pembangun formulir, hasil dan CSV, halaman `/admin/kabar`;
  - Data saya memuat jawaban, status baca, dan bukti media sosial.

Commit di atas gabungan itu:

- `2a1e5fd`: geser jadwal menulis kabar otomatis untuk kelas pertemuan itu (A-136).
- `90f47b2`: perbaikan dari tinjauan server (A-137). `daftarProgram` memakai memori 1GiB. Alasan geser tampil sebagai teks biasa di kabar. Retensi jawaban formulir seminar ditulis apa adanya.
- `f671f9a` dan `1e664af`: perbaikan dari tinjauan statis kode Dart. Di antaranya satu galat kompilasi (`ref.listen` tanpa `fireImmediately`), rute yang di-push, dan judul kabar yang masih dimuat di Data saya.

## 3. Hasil tes

Semua angka di bawah diambil di `integrasi-lima-fitur`.

| Gerbang | Hasil |
| --- | --- |
| `npm test` (functions) | 2708 lolos, 0 gagal |
| `npm run kontrak:dart -- --cek` | cocok |
| `npm run test:emulator` | 4510 dari 4510 lolos, di `2a1e5fd` dan diulang setelah semua perbaikan server |
| `npm run uji:mutasi` | 89 mutan, 89 terbunuh |
| `apps/web`: `astro check` dan `astro build` | 0 galat, 24 halaman |
| `flutter analyze` | bersih |
| `flutter test` (berkas tes yang terlacak) | 3604 lolos |
| `flutter build web` (emulator) | lolos |

Kode portal M3 dan Data saya ditulis tanpa pernah dikompilasi. Peninjau statis sudah mencocokkan API Riverpod 3.4.3, go_router 18.1.2, dan file_picker dengan sumber paketnya, dan galat yang ditemukan sudah diperbaiki di `f671f9a`. Tetap anggap kemungkinan ada galat analyzer atau tes widget yang perlu dibetulkan saat Dart jalan lagi.

## 4. Langkah setelah Dart jalan

Jalankan dari `.claude/worktrees/integrasi`, semuanya lewat `berat`:

```sh
cd apps/portal
berat flutter pub get --offline
berat flutter analyze
berat sh -c 'flutter test $(git ls-files "test/*_test.dart")'
berat flutter build web --release --dart-define-from-file=env/emulator.json
```

Berkas yang paling mungkin perlu dibetulkan:

- `lib/halaman/kabar/penjaga_kabar.dart`, `formulir_kabar.dart`;
- `lib/halaman/bimbel/admin/kabar/*`;
- `lib/widget/lonceng_kabar.dart`;
- `lib/halaman/bimbel/privasi/kabar_saya.dart`;
- tes di `test/bimbel/kabar/` dan `test/bimbel/privasi/kabar_data_saya_test.dart`.

Satu risiko tes: `MenuAkun` sekarang selalu memuat lonceng. Tes lama yang menggambar bilah atas tanpa `overrideBimbel` bisa menyentuh Firestore asli. Bila tes itu gagal, tambahkan override bawaan untuk provider kabar di pembantu tesnya.

## 5. Urutan deploy (setelah semua gerbang hijau)

Ikuti `docs/rilis-bimbel.md` bagian 4, dengan catatan khusus rilis ini.

1. Merge `integrasi-lima-fitur` ke `main` (fast-forward atau merge biasa), push, lalu buat tag `rilis-lima-fitur-<tanggal>`.
2. Deploy indeks: `firebase deploy --only firestore:indexes`. Indeks `kabar(status, mulai desc)` dan override `jawaban.uid` harus selesai (bukan CREATING).
3. Deploy rules Firestore dan Storage. Rules hanya menambah blok baru; tidak ada bacaan lama yang tertutup.
4. Deploy fungsi satu per satu, ke-23 fungsinya. `skema.ts` dipakai semua fungsi, jadi semua bundel berubah. Kuota CPU 20 vCPU: bila kena, tunggu sekitar 15 menit lalu ulangi. Daftar fungsi:
   - `kelolaProgram`, `daftarProgram`, `batalDaftarProgram`, `ambilFoto`, `kelolaPresensi`, `kelolaKabar`;
   - `kelolaPendaftar`, `keluarProgram`, `hapusAkunSaya`, `hapusProgram`, `hapusPendaftarProgram`, `retensi`;
   - `absen`, `kodeAbsen`, `waktuServer`, `aturPengerjaan`, `mulaiSubtes`, `kumpulkanSubtes`, `hitungSkor`, `hitungUlangSkor`, `pembahasan`, `kelolaAbstrak`, `kelolaBankSoal`.
5. Jalankan `node functions/scripts/periksa-fungsi-publik.mjs --proyek=kertas-kosong`. Fungsi baru `kelolaKabar` harus ikut publik.
6. Deploy portal segera sesudah fungsi, lewat predeploy `apps/portal/tool/build-produksi.sh`. Cek `VERSI_PORTAL` di `main.dart.js` yang tayang.
7. Deploy website (`/privasi`) setelah Anam menyetujui teksnya.

Jeda antara langkah 4 dan langkah 6 perlu dijaga:

- Program baru atau salinan program sekarang otomatis mewajibkan bukti Instagram dan YouTube (`sosmed.wajib`). Portal lama belum bisa mengunggah bukti itu.
- Jangan ada yang membuat atau menyalin program, atau mendaftar ke program baru, sebelum portal baru tayang. Program lama tidak berubah, karena tidak punya kunci `sosmed`.
- Sebaliknya, portal baru tidak boleh tayang sebelum fungsinya: fungsi lama menolak kunci baru (`bukti`, `fotoDari`, `sosmed`).

Tidak ada langkah yang menghapus atau mengubah data produksi yang sudah ada. Tidak ada migrasi data.

## 6. Yang perlu dicek dan diputuskan Anam

Keputusan yang saya ambil malam ini; semuanya bisa dibatalkan:

- Retensi jawaban formulir seminar: ikut terhapus bersama pendaftaran seminar, seperti bukti media sosial. `retensi` harian hanya memproses bimbel.
- `jawab` memeriksa formulir di luar transaksi, supaya ratusan jawaban serentak tidak saling mengunci dokumen kabar. Akibatnya, bila admin mengubah formulir yang belum dijawab tepat saat seseorang mengirim, jawabannya tersimpan dengan bentuk lama. Risikonya kecil; admin hanya bisa mengubah struktur sebelum ada jawaban.
- Di ponsel (lebar di bawah 480 dp), bilah bawah admin hanya memuat lima menu pertama. Menu **Kabar** (kabar umum) tidak tampil di sana, tetapi tetap terbuka dari layar lebar atau lewat alamat `/admin/kabar`. Kabar program tetap ada di editor program.
- Kartu "Kabar terbaru" di Beranda belum dibuat. Cukup lonceng dan halaman `/kabar`.

Pertanyaan yang masih terbuka dari M2:

- Teks `/privasi`: kalimat baru tentang bukti media sosial, jawaban formulir, dan status baca kabar. Perlu ditinjau. Perlu juga diputuskan apakah `VERSI_KEBIJAKAN` dan tanggal "Terakhir diperbarui" dinaikkan.
- Bagian formulir yang sudah lengkap diringkas di kartu **Data dari akun**. Apakah tetap disembunyikan sampai pendaftar menekan **Ubah**?
- Daftar di tempat saat seminar melewati syarat tangkapan layar.
- **Pakai foto formal dari pendaftaran sebelumnya**: apakah pendaftar perlu bisa memilih dari beberapa program, bukan hanya yang terbaru?
- Program lama tidak otomatis mendapat syarat bukti. Admin menyalakannya per program bila perlu.

Pertanyaan yang masih terbuka dari M3:

- Saat jawaban dikirim ulang dengan berkas baru, berkas baru menimpa berkas lama sebelum transaksi. Bila transaksi gagal, berkas lama sudah hilang, padahal jawabannya masih menunjuk ke berkas itu.

Perilaku yang perlu diketahui admin:

- Semua anggota diterima di sebuah program bisa membaca semua kabar terbit di program itu. Sasaran peran dan kelas hanya menyaring tampilan, jadi jangan menaruh isi khusus staf di kabar program.

Belum dikerjakan:

- M4, sertifikat terverifikasi.
- Uji tangan di program `[UJI]` produksi setelah rilis. Skenarionya ada di `docs/uji-coba-desember.md`.

## 7. Menjalankan ulang tes emulator

Tes emulator terakhir lolos 4510 dari 4510 setelah semua perubahan server. Commit sesudahnya hanya mengubah kode Dart dan dokumen. Untuk mengulang:

```sh
cd functions
JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" \
  berat lockf -k -t 3600 ~/.cache/kertas-kosong-alat/locks/emulator.lock npm run test:emulator
```
