# Rilis program bimbel

Urutan deploy, pemeriksaan, dan pembatalan untuk fitur program bimbel multi-fase. Dokumen ini untuk PEMILIK project Firebase. Semua perintah di bawah dijalankan pemilik sendiri di terminalnya (di sesi Claude Code dengan awalan `!`). Agen tidak men-deploy dan tidak menjalankan skrip pemeriksaan produksi.

Yang dipakai lagi untuk setiap deploy: bagian 2, 4, 5, dan cara mundur per bagian di bagian 6. Pemeriksaan produksi di bagian 3 hanya untuk rilis pertama. Catatan bertanggal 3 Desember 2026 adalah riwayat rilis pertama.

Sumber kebenaran perilaku ada di [program-bimbel.md](program-bimbel.md). Arsitektur ada di [architecture.md](architecture.md), cara memakai fitur di [panduan-admin-bimbel.md](panduan-admin-bimbel.md), dan rencana uji sesudah rilis di [uji-coba-desember.md](uji-coba-desember.md).

## 1. Keputusan pemilik sebelum rilis

Butir 1 sampai 9 bukan soal kode: jawabannya menentukan teks dan kebijakan yang akan dibaca peserta. Pemilik memutuskannya pada 3 Desember 2026, dan teksnya sudah disesuaikan di `/privasi` (`apps/web/src/pages/privasi.astro`), teks persetujuan (`apps/portal/lib/data/bimbel/teks_persetujuan.dart`), pesan status pendaftaran, dan [panduan-admin-bimbel.md](panduan-admin-bimbel.md). Butir 4 dan 7 selesai pada hari yang sama. Butir 1 menyisakan pembacaan oleh pengurus, yang harus selesai sebelum pendaftaran asli dibuka (bagian 7).

1. Tinjauan teks kebijakan privasi oleh pengurus. Isi halaman `/privasi` dan teks persetujuan di formulir ditulis oleh pengembang, bukan nasihat hukum. Keputusan: untuk peserta di bawah 18 tahun, pernyataan wali di formulir dianggap cukup; panitia tidak mengonfirmasi langsung ke wali, kecuali untuk izin foto di luar portal (butir 2). Sistem hanya menyimpan pernyataan wali dan menghitung usia dari tanggal lahir; sistem tidak memverifikasi bahwa wali benar-benar setuju. Pemilik menyetujui (3 Desember 2026) bahwa pengurus membaca frasa hukum, dasar pemrosesan (persetujuan yang dicatat bersama waktunya dan versinya), dan tenggat 3 × 24 jam terhadap naskah resmi UU 27/2022. Selama belum ada yang menyetujui versi `2026-12` di program asli, teks masih boleh diperbaiki tanpa menaikkan versi.
2. Tujuan foto formal. Keputusan: foto dipakai panitia untuk mengenali pendaftar dan staf, dan boleh dipakai di luar portal (sertifikat, media sosial komunitas) hanya dengan izin terpisah yang diminta panitia lewat WhatsApp atau email setiap kali akan dipakai. Untuk peserta di bawah 18 tahun, izin diminta kepada orang tua atau wali. Izin tidak dikumpulkan lewat portal, jadi kode dan kontrak tidak berubah. Website tidak memakai foto formal, sehingga janji "tidak menampilkan foto anak penerima bantuan" di bagian Foto kegiatan tetap berlaku. Di portal foto tetap hanya terlihat oleh pemilik dan admin, dan disimpan sampai 2 tahun setelah program berakhir.
3. Kontak privasi dan batas waktu respons. Keputusan: tetap memakai email umum komunitas (diatur di `apps/web/src/config/site.ts`), dengan satu pengurus yang ditunjuk mengeceknya setiap hari. Kebijakan kini menjanjikan tindak lanjut paling lambat 3 × 24 jam setelah email diterima untuk permintaan salinan data, keberatan, penarikan persetujuan, penurunan rekaman, penarikan izin foto, dan permintaan orang tua atau wali.
4. Tanggal pasti kebijakan dan versinya. Keputusan: tanggal terbit adalah tanggal rilis yang sebenarnya. Teks `/privasi` untuk rombak profil dan pendaftaran (A-160) disetujui pemilik pada 8 Desember 2026, hari rilisnya. Sejak perbaikan website Desember 2026, tanggal pembaruan dan versi persetujuan dipisah: halaman menulis "Terakhir diperbarui 27 Desember 2026", dan versi persetujuannya tetap `2026-12-08` (`VERSI_KEBIJAKAN` di `functions/src/bimbel/skema.ts`, A-145); versi lama `2026-12` dan `2026-12-05` yang sudah tersimpan tetap sah sebagai data. Setiap kali isi kebijakan berubah, ganti tanggal di halaman dan di kutipan ini dengan hari rilisnya; `functions/test/unit/dokumen.test.mjs` membandingkan keduanya, dan `functions/test/unit/privasi-konsisten.test.mjs` memeriksa bahwa tanggal halaman tidak lebih tua dari versi dan versi selalu naik (`RIWAYAT_VERSI_KEBIJAKAN`). Naikkan versinya hanya bila perubahannya memerlukan persetujuan baru, misalnya data atau pemirsa baru, lalu jalankan `npm run kontrak:dart`: server membandingkan versi persis, sehingga peserta wajib menyetujui ulang.
5. Komitmen penghapusan manual rekaman di Google Drive dan YouTube. Keputusan: semua rekaman diunggah ke Google Drive atau channel YouTube milik komunitas, bukan akun pribadi fasilitator. Admin yang mencabut tautan di portal juga menghapus berkasnya, paling lambat 3 × 24 jam setelah permintaan diterima. Portal hanya menurunkan tautan.
6. Pemberitahuan perubahan nama tampil. Keputusan: admin menetapkan **Nama di papan peringkat** sebelum pendaftaran dibuka dan tidak menggantinya sesudah itu, karena formulir menunjukkan cara nama akan tampil saat pendaftar menyetujui. Bila terpaksa diganti, panitia mengumumkannya dulu di grup WhatsApp program. Portal tetap tidak punya pemberitahuan otomatis.
7. Gambar pada konten admin lama dari host luar. Penampil konten hanya memuat gambar dari bucket Storage sendiri, situs portal, dan aset bawaan. Gambar dari host lain tidak tampil (pembaca hanya melihat pemberitahuan dan tombol untuk membukanya). Selesai: pemeriksaan bagian 3 pada 3 Desember 2026 menemukan 0 dokumen `program` dan 0 dokumen `ujian`, jadi tidak ada konten lama yang perlu diperiksa. Koleksi lama (`tryout` dan lainnya) tidak dibaca portal baru.
8. Email umum panitia di portal. Halaman Data saya menuju halaman Kontak website, yang menampilkan email umum komunitas. Keputusan: email umum cukup, dengan syarat butir 3 (dicek setiap hari, tenggat 3 × 24 jam).
9. Kebijakan "ditolak lengket". Pendaftar yang ditolak di sebuah program tidak bisa mendaftar ulang di program yang sama; pembebasannya hanya lewat admin menekan **Hapus pendaftar** atau lewat orangnya menarik datanya sendiri (keluar dari program atau menghapus akun). Keputusan: aturan dipertahankan dan diumumkan. Pesan status pendaftar yang ditolak kini menyebut bahwa ia tidak bisa mendaftar lagi di program itu dan boleh menghubungi panitia bila merasa ada kekeliruan. Panitia juga menyebut aturan ini di pengumuman pendaftaran.

Status kode yang memengaruhi rilis (hasil pemeriksaan dokumen ini terhadap kode, perlu keputusan atau pekerjaan sebelum janji kebijakan bisa ditepati):

- Fungsi terjadwal `retensi` (harian 03:00 WIB) menegakkan masa simpan: ia menghapus tautan Meet begitu program bimbel berakhir, 12 bulan setelah program berakhir menurunkan tautan rekaman, dan 24 bulan setelah program berakhir menghapus data peserta serta nama tim pengajar (materi dan bank soal tetap). Data pendaftar seminar dihapus 24 bulan setelah pendaftaran atau absennya ditutup, mana yang lebih akhir. Batas bulan dihitung dari tanggal itu dalam kalender UTC, jadi selisihnya dengan jam WIB paling banyak 7 jam di batas hari. Pemilik perlu memastikan angka 12 dan 24 bulan sesuai teks kebijakan, dan bahwa deploy pertama fungsi terjadwal ini diizinkan mengaktifkan Cloud Scheduler.
- Penghapusan data seluruh program sekaligus ada di server (`hapusPendaftarProgram`) tetapi tidak punya tombol di editor program. Karena program asli baru boleh dihapus setelah datanya dibersihkan, tombol **Hapus program** untuk program asli belum bisa dipakai. Program uji tidak terpengaruh.
- Uji beban 150 akun (absen QR dan tryout serentak) memakai `functions/scripts/uji-beban.mjs`; cara dan kriterianya di [uji-coba-desember.md](uji-coba-desember.md), bagian 4.

## 2. Pra-syarat

### Kode dan tes

Jalankan dari akar repo, di cabang yang akan dirilis dan dalam keadaan bersih (`git status`):

```sh
npm --prefix functions run build
npm --prefix functions test
(cd apps/portal && flutter analyze && flutter test)
(cd apps/web && npx --no-install astro check && npx --no-install astro build)
```

`npm --prefix functions test` memeriksa juga dokumen ini (tes `functions/test/unit/dokumen.test.mjs`). Tes emulator dan uji mutasi rules dijalankan satu per satu lewat pembungkus pada [portal.md](portal.md) (bagian "Satu emulator pada satu waktu"):

```sh
npm --prefix functions run test:emulator
npm --prefix functions run uji:mutasi
```

`npm run uji:mutasi` memakan lebih dari satu jam (sekitar 80 menit untuk 120 mutan, dan jumlah mutannya terus bertambah) dan wajib hijau bila `firestore.rules` atau `storage.rules` berubah. Jangan memakai `npm --prefix apps/web run build` untuk pemeriksaan ini: skrip `prebuild`-nya menarik media dari Storage produksi (butuh `secrets/firebase-adminsdk.json`). Perintah `astro build` di atas memakai media lokal yang sudah ada.

Beri tag rilis sebelum deploy supaya rilis berikutnya punya titik kembali (bagian 6):

```sh
git tag rilis-<nama>-<tanggal>
```

### Lingkungan

- Node: functions memakai Node 22 (`engines` di `functions/package.json` dan runtime `nodejs22` di `firebase.json`). Periksa dengan `node --version`; versi lain hanya memunculkan peringatan, tetapi pakai 22 untuk build rilis bila tersedia.
- Firebase CLI dan proyek: `firebase --version`, lalu `firebase use`. Hasilnya harus `kertas-kosong` (dari `.firebaserc`). Masuk dengan akun pemilik: `firebase login`.
- gcloud: terpasang dan masuk (`gcloud auth login`), dan untuk skrip pemeriksaan: `gcloud auth application-default login`.
- Backup Firestore: Point-in-Time Recovery, jadwal harian, dan jadwal mingguan harus aktif. Perintah memasangnya ada di [portal.md](portal.md) bagian "Backup". Periksa keadaannya:

  ```sh
  gcloud firestore databases describe --database='(default)' --project=kertas-kosong
  gcloud firestore backups schedules list --database='(default)' --project=kertas-kosong
  ```

- Anggaran billing: pastikan ada peringatan anggaran (Google Cloud Console, Billing, Budgets and alerts). Paket Blaze tidak punya batas biaya otomatis.
- Peran Storage: akun layanan Storage butuh `roles/firebaserules.firestoreServiceAgent` supaya rules Storage bisa membaca Firestore (lihat [portal.md](portal.md)); sudah diberikan sebelumnya, cek bila deploy rules Storage gagal.
- Konfigurasi portal produksi: berkas `apps/portal/env/produksi.json` harus ada di komputer pemilik (dibuat dari `apps/portal/env/produksi.contoh.json`, tidak masuk git). Periksa hanya keberadaannya dan bahwa ia tidak terlacak: `ls apps/portal/env` dan `git check-ignore -v apps/portal/env/produksi.json`. Jangan menampilkan, menempel, atau memotret isi berkas ini.
- Versi portal: skrip build portal (`apps/portal/tool/build-produksi.sh`, bagian 4 langkah 3) mengisi `VERSI_PORTAL` sendiri dengan tanggal dan sha pendek. Jangan menaruh kunci itu di `apps/portal/env/produksi.json`.
- Parameter `MIN_ABSEN`: bawaannya 0. Bagian 4 langkah 2 menjelaskan kapan diubah.

## 3. Pemeriksaan baca-saja produksi

Pemeriksaan ini dibuat untuk rilis pertama, saat produksi masih kosong (selesai 3 Desember 2026). Sejak produksi berisi program, anggota, soal, dan kabar sungguhan, skripnya selalu keluar dengan kode 1 dan pesan "batalkan rilis". Itu wajar dan bukan lagi gerbang rilis; hitungannya hanya berguna sebagai gambaran isi produksi. Yang tetap dijalankan sebelum setiap deploy rules atau indeks adalah uji pembangunan aturan di akhir bagian ini.

Skrip `functions/scripts/periksa-produksi.mjs` hanya membaca: ia menghitung dokumen dan tidak mencetak isi, uid, atau data pribadi. Tanpa `--proyek` ia menolak berjalan, dan ia juga menolak bila variabel emulator aktif.

```sh
gcloud auth application-default login
node functions/scripts/periksa-produksi.mjs --proyek=kertas-kosong
```

Yang dicetak: jumlah dokumen `program` (dengan rincian per jenis dan status), `pengguna` (dan jumlah admin), `ujian` (dan yang punya `programId`), dokumen pendaftar semua program, koleksi baru (`keanggotaan`, `bank_soal`, dan subkoleksi program) yang harus 0, dan koleksi lama (hanya info).

Cara membaca hasilnya:

- Kode keluar 0: tidak ada temuan yang menghalangi rilis. Peringatan tetap harus dibaca.
- Kode keluar 1 (BLOKIR): ada koleksi baru yang tidak kosong, dengan pesan "batalkan rilis: nama koleksi baru sudah terpakai", atau koleksi akar baru (`keanggotaan`, `bank_soal`) tidak bisa dibaca sehingga kosongnya tidak terbukti. Jangan lanjut deploy sebelum penyebabnya jelas. Subkoleksi program yang tidak bisa dihitung hanya menjadi PERINGATAN: periksa manual di Firebase Console.
- Kode keluar 2: skrip tidak dijalankan (argumen salah, emulator aktif, atau produksi tidak bisa dibaca).
- PERINGATAN tentang data program lama: sebelum rilis pertama produksi seharusnya tidak punya dokumen `program` atau pendaftar. Bila ada, putuskan dulu: bersihkan, migrasi manual, atau tunda. Rules baru memblokir tulis program dari klien, dan pendaftar lama tidak punya keanggotaan.
- PERINGATAN tidak ada admin: jalankan `node functions/scripts/jadikan-admin.mjs <email>` setelah akun itu masuk, memverifikasi email, dan melengkapi profil.

Selama belum ada program asli, skrip yang sama dijalankan lagi sesudah uji Desember dan pembersihannya: semua koleksi baru harus kembali 0. Kecuali `akunDihapus`: penanda akun yang baru dihapus baru hilang setelah `retensi` berjalan, paling lama 2 hari kemudian (A-219).

Lalu uji pembangunan aturan tanpa menerapkannya:

```sh
firebase deploy --only firestore:rules,firestore:indexes,storage --dry-run
```

## 4. Urutan deploy

Lima langkah ini berurutan. Jangan pakai `--force`. Bila CLI bertanya apakah fungsi atau indeks yang ada di proyek tetapi tidak ada di repo boleh dihapus, jawab No.

### Langkah 1: indeks

```sh
firebase deploy --only firestore:indexes
```

Tunggu sampai indeks siap sebelum lanjut (fungsi penghapusan memakai query lintas-program yang butuh override ini):

```sh
gcloud firestore indexes fields list --project=kertas-kosong
gcloud firestore indexes composite list --project=kertas-kosong
```

Ulangi sampai tidak ada lagi baris berstatus CREATING. Semua override collection-group dan indeks komposit (sekarang 8 dan 5) di `firestore.indexes.json` tercantum di [architecture.md](architecture.md), bagian Indeks.

### Langkah 2: fungsi

```sh
firebase deploy --only functions
```

Catatan:

- Bila deploy berhenti karena kuota tulis (terlalu banyak fungsi sekaligus), terapkan per kelompok, misalnya `firebase deploy --only functions:kelolaProgram,functions:kelolaPendaftar,functions:kelolaPresensi`, lalu kelompok berikutnya, sampai semua fungsi di tabel bagian 5 terpasang.
- Kuota CPU Cloud Run proyek di asia-southeast2 adalah 20 vCPU. Deploy pertama (3 Desember 2026) menolak `absen` dengan 30 instans, sehingga batasnya diturunkan ke 20 (A-111). Tiap fungsi yang baru naik juga menahan satu instans health-check (1 vCPU) sampai sekitar 15 menit menganggur. Karena itu deploy semua fungsi sekaligus bisa gagal di fungsi terakhir dengan "Quota exceeded for total allowable CPU per project per region"; tunggu 15 menit, lalu deploy ulang fungsi yang gagal satu per satu (`firebase deploy --only functions:<nama>`). Kenaikan kuota belum bisa diajukan (bagian 7). Selama itu, deploy semua fungsi juga memicu alert galat fungsi; email alert saat deploy itu wajar.
- Deploy yang berhenti di tengah bisa meninggalkan layanan Cloud Run tanpa izin panggil publik (`allUsers` sebagai `roles/run.invoker`), dan deploy ulang tidak memasangnya. Pada 3 Desember 2026 ini terjadi pada `absen` dan `waktuServer`: semua pindai QR ditolak Google sebelum sampai ke kode fungsi. Masalah ini baru ketahuan saat uji beban dan diperbaiki hari itu juga. Sesudah setiap deploy fungsi, jalankan `node functions/scripts/periksa-fungsi-publik.mjs --proyek=kertas-kosong` (baca-saja, butuh `gcloud auth login` dan `npm --prefix functions run build`). Untuk layanan yang gagal, jalankan perintah perbaikan yang dicetak skrip itu.
- Fungsi baru memakai `cpu: 1` dengan concurrency lebih dari 1. Deploy 3 Desember 2026 menerima kombinasi ini. Bila CLI menolaknya, turunkan concurrency fungsi yang ditolak menjadi 1 di berkas fungsinya (`functions/src/bimbel/<nama-fungsi>.ts`), jalankan lagi `npm --prefix functions test`, perbarui tabel konfigurasi di architecture.md, dan catat di bagian 8.0 kontrak ([program-bimbel.md](program-bimbel.md)).
- Parameter `MIN_ABSEN` mengatur jumlah instans minimum fungsi `absen`. Bawaannya 0. Atur ke 1 sebelum program berjalan (dan sebelum uji beban) dengan menulisnya di `functions/.env.kertas-kosong` (akan dibuat). Berkas ini tidak masuk git; buat dengan `printf 'MIN_ABSEN=1\n' > functions/.env.kertas-kosong`, lalu jalankan `firebase deploy --only functions:absen`. Kembalikan ke 0 setelah program selesai. Bila CLI menanyakan nilai parameter saat deploy interaktif, isi sesuai tahap.
- Fungsi terjadwal `retensi` memakai Cloud Scheduler. Pada deploy pertama CLI bisa meminta mengaktifkan API yang dibutuhkan; setujui bila diminta. Deploy 3 Desember 2026 mengaktifkannya sendiri (bagian 8 butir 3).

### Langkah 3: rules, Storage, dan portal bersamaan

Rules baru memblokir tulis langsung admin dari klien ke `program`, `pendaftar` (selain catatan admin), `slot`, dan jadwal lama. Portal lama memakai tulis langsung itu, jadi UI admin portal lama rusak bila rules naik sendirian. Karena itu rules, Storage, dan portal baru harus naik dalam satu perintah:

```sh
firebase deploy --only firestore:rules,storage,hosting:kertas-kosong-portal
```

`firebase deploy` menjalankan `predeploy` situs portal, yaitu `apps/portal/tool/build-produksi.sh`. Skrip itu menolak `produksi.json` yang menyalakan `PAKAI_EMULATOR`, menghapus `apps/portal/build/web`, membangun portal dengan `VERSI_PORTAL` berisi tanggal dan sha pendek, menulis nilai yang sama ke `versi.json` supaya tab yang masih terbuka tahu ada versi baru, memindai hasilnya (butuh `npm install` di `functions`), lalu memisahkan yang diunduh belakangan dan membawa berkasnya dari rilis sebelumnya ([portal.md](portal.md) bagian 10; butuh koneksi ke portal yang sedang tayang). Bila satu langkah gagal, `build/web` dihapus dan deploy batal. Pastikan log deploy memuat keluaran `flutter build` dan baris "Portal produksi siap"; bila tidak ada, portal yang terunggah bukan build baru. Jangan menulis perintah predeploy yang memuat `=` langsung di `firebase.json`: Firebase CLI melewatinya tanpa galat, dan pada 3 Desember 2026 build emulator lama dari `build/web` ikut terunggah sehingga portal produksi tersambung ke emulator.

Deploy satu situs hosting menjalankan `predeploy` kedua situs, apa pun yang ditulis di `--only`. Yang diunggah tetap hanya situs yang dipilih. Jadi folder kerja (worktree) yang dipakai untuk deploy hosting harus punya semua ini: `node_modules` di `apps/web` dan `functions`, foto website di `apps/web/src/assets` dan `apps/web/public/og.jpg` (foto tidak ada di git), dan `apps/portal/env/produksi.json`. Bila fotonya tidak ada, deploy portal berhenti dengan pesan "media: butuh secrets/firebase-adminsdk.json" dan tidak ada yang terunggah.

### Langkah 4: verifikasi

Lakukan semua pemeriksaan di bagian 5 sebelum mengumumkan apa pun.

### Langkah 5: website terakhir

```sh
firebase deploy --only hosting:kertas-kosong
```

Website berisi pengumuman dan tombol daftar yang menuju portal baru, jadi ia naik paling akhir. Perintah ini membangun website lewat `npm --prefix "$PROJECT_DIR/apps/web" run build`, yang menarik media dari Storage dan butuh `secrets/firebase-adminsdk.json` (lihat [README](../README.md)).

## 5. Verifikasi produksi

### Fungsi

```sh
firebase functions:list --project kertas-kosong
```

Semua fungsi berikut harus tampil dengan region asia-southeast2:

| Fungsi | Jenis |
|---|---|
| `absen` | callable |
| `ambilFoto` | callable |
| `aturPengerjaan` | callable |
| `batalDaftarProgram` | callable |
| `daftarProgram` | callable |
| `hapusAkunSaya` | callable |
| `hapusPendaftarProgram` | callable |
| `hapusProgram` | callable |
| `hitungSkor` | callable |
| `hitungUlangSkor` | callable |
| `kelolaAbstrak` | callable |
| `kelolaBankSoal` | callable |
| `kelolaKabar` | callable |
| `kelolaPendaftar` | callable |
| `kelolaPresensi` | callable |
| `kelolaProgram` | callable |
| `keluarProgram` | callable |
| `kodeAbsen` | callable |
| `kumpulkanSubtes` | callable |
| `mulaiSubtes` | callable |
| `pembahasan` | callable |
| `retensi` | terjadwal |
| `waktuServer` | callable |

Lalu lihat log:

```sh
firebase functions:log --project kertas-kosong --lines 100
```

Tidak boleh ada galat tak terduga. Fungsi `retensi` mencatat tiap hari pukul 03:00 WIB hanya jumlah dan id program yang diproses; galat muncul bila satu program gagal diproses dan dicoba lagi keesokan harinya.

### Website dan portal

```sh
curl -sI https://kertaskosong.id/cbt
curl -sI https://kertaskosong.id/daftar/peserta
curl -sI https://portal.kertaskosong.id/
curl -s https://portal.kertaskosong.id/versi.json
curl -s https://kertaskosong.id/ayo-terlibat | grep -o 'https://portal.kertaskosong.id/program/bimbel-ayo-kuliah-2027/daftar/[a-z]*' | sort -u
curl -s https://kertaskosong.id/privasi | grep -c -i rekaman
```

- `/cbt` harus menjawab 302 dengan `location` ke `https://portal.kertaskosong.id`, dan `/daftar/peserta` ke formulir peserta Bimbel Ayo Kuliah 2027 di alamat itu.
- Header portal harus memuat `cache-control: no-cache`, `x-frame-options: DENY`, `permissions-policy`, dan `content-security-policy-report-only` (CSP masih mode lapor).
- `versi.json` harus memuat versi dari baris "Portal produksi siap" di log deploy. Bila jawabannya HTML, berkasnya tidak ikut terunggah.
- Halaman `/ayo-terlibat` harus memuat satu alamat formulir untuk tiap peran (peserta, tentor, fasilitator). Yang boleh tidak ada: peran yang pendaftarannya sudah ditutup atau ditandai `penuh` di `apps/web/src/data/pendaftaran.ts`, karena tombolnya menuju halaman depan portal.
- Halaman `/privasi` harus memuat kata "rekaman" (hitungannya lebih dari 0).
- Website dan portal menyajikan HTML dengan `no-cache`, jadi halaman yang dimuat ulang langsung memakai versi baru. Bila yang tampil masih versi lama, periksa dengan `curl` sebelum menyimpulkan bahwa deploy gagal.

### Di peramban dan ponsel

- Buka portal di jendela penyamaran (incognito) dan muat ulang paksa dua kali. Masuk sebagai admin dan buka `/admin/program`.
- Ponsel yang pernah membuka portal lama: buka portal, lalu periksa **Versi portal** di halaman Profil (`/profil`). Bila masih versi lama atau "dev", tutup semua tab portal lalu buka lagi, atau hapus data situs di pengaturan peramban. Tab yang masih terbuka sejak sebelum rilis menampilkan "Versi baru portal tersedia." begitu aktif lagi; kecuali pada rilis pertama yang memuat fitur itu (A-195), jadi minta relawan memuat ulang tab portalnya sekali.
- Storage: di Firebase Console, buka Storage dan pastikan folder `foto/` tidak menyisakan berkas sesudah uji dan pembersihan (hanya berkas milik program asli yang boleh ada).
- Rilis pertama saja: jalankan lagi pemeriksaan di bagian 3 sesudah uji Desember dan pembersihannya.

## 6. Pembatalan (rollback)

Buka catatan rilis yang sedang dibatalkan (`docs/rilis-*.md`) dan ikuti bagian **Bila harus dibatalkan** di sana. Titik kembalinya adalah tag rilis yang tayang tepat sebelumnya; cari dengan `git tag -l 'rilis-*' --sort=-creatordate`.

Tag dari masa sebelum rilis pertama, hanya sebagai riwayat:

| Tag | Isi |
|---|---|
| `portal-lama-v1` | keadaan repo pada 25 Oktober 2026 (portal tahap awal) |
| `pra-rilis-baseline` | titik potong fitur bimbel: cabang perbaikan pra-rilis, sebelum fitur program bimbel |
| `kontrak-v1` | kontrak data program bimbel dibekukan |
| `m1-selesai` | fondasi (kontrak, rules, indeks, kerangka fungsi) |

Jangan mundur ke tag di tabel ini. Portal dan rules-nya belum mengenal program bimbel, sedangkan data peserta sungguhan sudah ada di produksi.

Cara mundur per bagian:

- Portal: Firebase Console, Hosting, situs `kertas-kosong-portal`, riwayat rilis, pilih rilis sebelumnya, lalu rollback.
- Rules Firestore dan Storage: riwayat rules di Console (terbitkan ulang versi sebelumnya), atau deploy ulang dari tag lama dengan `firebase deploy --only firestore:rules,storage`. Ingat bahwa rules lama membuat UI admin portal lama berfungsi lagi, jadi mundurkan portal dan rules bersamaan.
- Fungsi: periksa tag lama di worktree bersih, lalu `firebase deploy --only functions`. Jawab No bila diminta menghapus fungsi baru; fungsi baru yang tidak dipakai tidak berbahaya.
- Data: Point-in-Time Recovery (7 hari) atau backup ke database baru, lalu periksa isinya sebelum dipakai. Perintah memulihkan backup ada di [portal.md](portal.md) bagian "Backup". Akun Auth dan berkas Storage tidak ikut backup Firestore.

## 7. Sesudah rilis

1. Bila belum ada admin: login ke portal, verifikasi email, lengkapi profil, lalu `node functions/scripts/jadikan-admin.mjs <email>`.
2. Jalankan uji Desember di [uji-coba-desember.md](uji-coba-desember.md), lalu bersihkan program uji dan jalankan lagi pemeriksaan bagian 3.
3. Sebelum pendaftaran asli dibuka: pastikan program uji sudah dihapus, kebijakan sudah ditinjau (bagian 1), dan `MIN_ABSEN=1` bila program berjalan (kembalikan ke 0 setelah selesai).
4. Sampaikan [panduan-admin-bimbel.md](panduan-admin-bimbel.md) kepada panitia.
5. Kuota CPU Cloud Run di asia-southeast2 (Google Cloud Console, IAM & Admin, Quotas, layanan Cloud Run Admin API, kuota alokasi CPU per region) tetap 20 vCPU. Pada 3 Desember 2026 konsol menolak kenaikan ke 100 vCPU ("you are not eligible for a quota increase at this time", berdasarkan riwayat pemakaian). Ajukan lagi sesudah uji Desember, sebelum program Februari 2027 berjalan. Uji beban 3 Desember 2026 memakai paling banyak 8 instans untuk 150 peserta yang absen dan mengerjakan tryout bersamaan ([uji-coba-desember.md](uji-coba-desember.md) bagian 4). Tetapi tiap fungsi yang dipakai menahan satu instans menganggur (1 vCPU) sampai sekitar 15 menit, dan proyek punya 22 fungsi. Pada hari yang sama, memanggil 21 callable dalam satu menit membuat `pembahasan` gagal dengan 503 "Rate exceeded" (log Cloud Run: "exceeded its quota limit for run.googleapis.com/cpu_allocation"). Kuota 20 vCPU cukup untuk lalu lintas program biasa, tetapi tidak untuk deploy semua fungsi sekaligus (bagian 4, langkah 2), dan bisa habis bila banyak fungsi berbeda dipakai dalam 15 menit yang sama.
6. Pemantauan yang terpasang sejak 3 Desember 2026, semuanya mengirim ke kanal email komunitas: uptime check portal dan website tiap 5 menit; alert log galat fungsi (`resource.type="cloud_run_revision"` dan `severity>=ERROR`) dan galat job `retensi` (`resource.type="cloud_scheduler_job"`), masing-masing paling banyak satu notifikasi per jam; baca Firestore lebih dari 100.000 per jam; dan respons 5xx Cloud Run lebih dari 10 dalam 5 menit. Anggaran proyek Rp200.000 per bulan dengan ambang 50%, 90%, 100% aktual, dan 100% prakiraan; emailnya dikirim ke admin dan pengguna billing. Alert metrik gratis sampai September 2027, lalu sekitar US$0,35 sampai 0,39 per kondisi per bulan.

## 8. Pertanyaan terbuka

Hal yang tidak bisa dipastikan dari kode atau butuh keputusan kontrak:

1. Penghapusan data seluruh program sekaligus (`hapusPendaftarProgram`) belum punya tombol di editor; `retensi` menjalankannya sendiri 24 bulan setelah program berakhir (bagian 1), juga untuk seminar. Tombol **Hapus program** untuk program asli baru muncul sesudah datanya dibersihkan; untuk draf non-uji tanpa pendaftar dan keanggotaan tombolnya sudah ada (A-78, A-106).
2. Uji beban 150 akun sudah punya alat (`functions/scripts/uji-beban.mjs`, [uji-coba-desember.md](uji-coba-desember.md) bagian 4). Alat itu tidak mewakili ponsel dan jaringan peserta yang beragam, jadi gladi resik dengan orang sungguhan tetap disarankan.
3. Langkah memulihkan data dari Point-in-Time Recovery belum pernah dicoba; periksa dokumentasi Google Cloud saat dibutuhkan. Cloud Scheduler sudah terverifikasi: deploy 3 Desember 2026 mengaktifkan API-nya sendiri dan membuat job `firebase-schedule-retensi-asia-southeast2` (03:00 Asia/Jakarta).
4. Kuota CPU Cloud Run 20 vCPU di asia-southeast2 (bagian 4, langkah 2) cukup untuk lalu lintas program, tetapi membatasi deploy semua fungsi sekaligus dan lonjakan `absen` bersamaan dengan fungsi lain. Kombinasi `cpu: 1` dengan concurrency lebih dari 1 sudah diterima deploy sungguhan.
