# Kertas Kosong

Monorepo untuk website Komunitas Kertas Kosong dan Portal Ayo Kuliah. Semuanya memakai satu project Firebase: `kertas-kosong`.

- Website: [kertaskosong.id](https://kertaskosong.id)
- Portal Ayo Kuliah: [portal.kertaskosong.id](https://portal.kertaskosong.id)

Portal lama, yang hanya berisi tautan, diarsipkan di branch [`arsip/portal-lama`](https://github.com/khrlanamm/kertas-kosong/tree/arsip/portal-lama).

## Program bimbel

Portal Ayo Kuliah mengelola program bimbel multi-fase. Admin menyusun kelas, mapel, dan fase bertanggal (rencana awal: 2 kelas x 7 mapel x 3 fase = 42 pertemuan) dan mengatur pendaftaran tiga peran (peserta, tentor, fasilitator) dengan Foto Profil. Satu akun hanya bisa berada di satu program bimbel dan satu peran pada satu waktu. Fasilitator memasang tautan Meet dan rekaman dan membuka absen QR yang berganti tiap 60 detik; peserta absen dari ponsel dan mengumpulkan poin, peringkat, klasemen kelas, dan lencana, dan yang tidak hadir bisa mengirim abstrak; tentor mengunggah materi dan menulis soal ke bank soal yang disalin admin ke tryout. Tahun berikutnya program disalin dengan tanggal bergeser, dan data pribadi bisa dihapus per orang atau lewat penghapusan akun.

Fitur ini tayang di produksi sejak 3 Desember 2026. Cara deploy dan verifikasinya ada di [docs/rilis-bimbel.md](docs/rilis-bimbel.md); catatan tiap rilis sesudahnya ada di `docs/rilis-*.md`.

## Struktur

```
apps/
  web/                  website komunitas (Astro + Tailwind CSS, statis)
  portal/               Portal Ayo Kuliah (Flutter; web dulu, Android menyusul)
functions/              Cloud Functions untuk tryout, pendaftaran, dan program bimbel (TypeScript, region asia-southeast2)
functions/scripts/      skrip: sinkron media, penetapan admin, pembangkit kontrak Dart, uji mutasi rules, pemeriksaan produksi baca-saja
secrets/                kredensial lokal, tidak masuk git
firebase.json           dua situs hosting, functions, rules, dan emulator
firestore.rules         aturan akses Firestore (peran, program bimbel, keanggotaan, bank soal, tryout)
firestore.indexes.json  indeks dan override collection-group
storage.rules           aturan akses Cloud Storage (foto profil, materi, gambar soal)
docs/architecture.md    arsitektur: peran, koleksi, Storage, fungsi, rules, indeks, biaya, keamanan
docs/portal.md          fitur portal, rute, tryout, cara menjalankan, dan menayangkan
docs/program-bimbel.md  kontrak data, aturan akses, dan fungsi program bimbel (sumber kebenaran)
docs/panduan-admin-bimbel.md  panduan panitia untuk menjalankan program bimbel
docs/uji-coba-desember.md     skenario uji dengan data dummy
docs/rilis-bimbel.md    urutan deploy, verifikasi, dan pembatalan untuk pemilik
docs/domain.md          alamat, DNS, email, tautan pendek, dan mesin pencari untuk kertaskosong.id
docs/twibbon.md         halaman twibbon di website dan cara menambah bingkai
```

Alasan memakai satu repo dan gambaran sistemnya ada di [docs/architecture.md](docs/architecture.md). Detail Portal Ayo Kuliah ada di [docs/portal.md](docs/portal.md), cara memakainya untuk panitia di [docs/panduan-admin-bimbel.md](docs/panduan-admin-bimbel.md).

## Website (`apps/web`)

Butuh Node.js 22.23.4 atau lebih baru.

```sh
cd apps/web
npm install
npm run dev        # http://localhost:4321
npm run build      # cek tipe, lalu build ke apps/web/dist
```

Website tidak membaca Firestore dan tidak butuh file `.env`.

### Media

Repo ini publik, jadi foto dan gambar website tidak disimpan di git. Semuanya ada di Firebase Storage (`website/`, tertutup untuk klien). `npm run dev` dan `npm run build` mengunduhnya otomatis ke `apps/web/src/assets/` dan `apps/web/public/og.jpg`, dan Astro menyajikannya lewat Firebase Hosting.

Syaratnya:

1. `secrets/firebase-adminsdk.json` ada. Unduh dari Firebase Console → Project settings → Service accounts. Folder `secrets/` tidak masuk git.
2. Dependensi Functions terpasang: `npm --prefix functions install`.

Setelah menambah atau mengganti foto, unggah dengan `npm run media:dorong` di `apps/web`, lalu commit `apps/web/media.txt` yang ikut diperbarui. Berkas itu daftar media yang dipakai website. Build hanya mengunduh berkas di daftar ini, jadi foto yang sudah dikeluarkan tidak ikut tayang walaupun masih ada di Storage. Untuk menghapusnya sekaligus dari Storage, jalankan `npm run media:dorong -- --hapus`.

### Mengubah isi

| Yang diubah | Tempatnya |
|---|---|
| Nama, slogan, angkatan bimbel, tautan pendaftaran, tautan portal, media sosial, email, menu, dan footer | `apps/web/src/config/site.ts` |
| Tanggal buka dan tutup pendaftaran tiap peran, isi kartu daftar, tanda kuota penuh (`penuh: true`, situs ini tidak membaca kuota dari portal) | `apps/web/src/data/pendaftaran.ts` |
| Tentang Kami: visi, misi, nilai, hambatan, sapaan | `apps/web/src/data/tentang.ts` |
| Garis waktu Perjalanan | `apps/web/src/data/perjalanan.ts` |
| Program #4AYO, Seminar Ayo Kuliah, Ayo Berbagi, grid 1000 baju, alur lima langkah | `apps/web/src/data/program.ts` |
| Bimbel: materi, data per angkatan, peta jangkauan, grafik tryout, daftar kampus, hasil, syarat, FAQ | `apps/web/src/data/bimbel.ts` |
| Angka di Beranda dan halaman Dampak | `apps/web/src/data/dampak.ts` |
| Foto galeri, album, tahun, dan liputan media | `apps/web/src/data/galeri.ts` |
| Tumpukan foto di Beranda | `momen` di `apps/web/src/pages/index.astro` |
| Ayo Terlibat: tentor, fasilitator, donasi, FAQ | `apps/web/src/data/terlibat.ts` |
| Kegiatan (seminar, bimbel, dan lain-lain) | satu file Markdown per kegiatan di `apps/web/src/content/kegiatan/` |

Tautan di `site.ts` yang dibiarkan kosong tidak ditampilkan, misalnya WhatsApp, YouTube, dan formulir pendaftaran.

**Yang berubah menurut tanggal:** tombol daftar, label kegiatan ("Akan datang", "Hari ini", "Selesai"), urutan kartu kegiatan, dan blok pendaftaran di Beranda dihitung ulang di browser oleh `apps/web/src/scripts/waktu.ts`. Tanggalnya cukup ditulis sekali di `data/pendaftaran.ts` atau di frontmatter kegiatan, dan website tidak perlu di-deploy ulang saat pendaftaran dibuka atau ditutup. Pakai komponen `TombolDaftar` untuk tombol daftar baru, dan `saat({ mulai, sampai })` dari `lib/waktu.ts` untuk blok yang hanya tampil pada rentang waktu tertentu.

**Gambar pratinjau link:** halaman tanpa gambar sendiri memakai `public/og.jpg`. Untuk memakai foto dari `assets`, pakai `pratinjauFoto` dari `lib/pratinjau.ts`. Gambar yang berisi tulisan (halaman Daftar dan twibbon) dibuat dari berkas HTML di `apps/web/pratinjau/`; cara membuatnya tertulis di dalam berkas itu.

**Kegiatan baru:** salin `contoh-seminar.md`, ganti isinya, lalu hapus `draft: true`. Nama file menjadi alamat halaman, misalnya `seminar-ayo-kuliah-2027.md` menjadi `/kegiatan/seminar-ayo-kuliah-2027`. Kegiatan dengan `draft: true` hanya muncul saat `npm run dev`.

**Gerak dan interaksi:** efek umum ada di `apps/web/src/scripts/gerak.ts`. Tambahkan `data-muncul` supaya elemen masuk saat terlihat, `data-urut` supaya anak-anaknya masuk bergantian, dan `data-hitung="171"` supaya angka menghitung naik. Tab memakai `apps/web/src/scripts/tab.ts`. Semua efek otomatis mati kalau pengunjung meminta gerak dikurangi, dan seluruh isi tetap tampil tanpa JavaScript.

**Foto:** simpan di `apps/web/src/assets/foto/<album>/`, kecilkan dulu ke sisi terpanjang sekitar 1600 px, lalu sebutkan path-nya di file data, misalnya `"seminar/nama-foto.jpg"`. Unggah dengan `npm run media:dorong`. Website membuat ukuran kecil dan format WebP secara otomatis. Build gagal kalau path-nya salah, jadi gambar rusak tidak akan sampai tayang. Jangan memasang foto wajah anak penerima bantuan atau peserta kelas daring tanpa izin wali atau peserta.

### Halaman

| URL | Isi |
|---|---|
| `/` | Beranda: slogan, pendaftaran, angka singkat, mengapa kami ada, #4AYO, bimbel, kegiatan terdekat |
| `/daftar` | Empat kartu pendaftaran Ayo Kuliah 2027 dan cara mendaftar |
| `/tentang` | Tentang Kami: makna nama, hambatan, visi, misi, nilai, siklus alumni |
| `/perjalanan` | Garis waktu sejak 2016 |
| `/program` | Gerakan #4AYO |
| `/program/ayo-membaca`, `/program/ayo-menulis`, `/program/ayo-kuliah`, `/program/ayo-berbagi` | Detail tiap gerakan |
| `/bimbel` | Bimbel Ayo Kuliah: jangkauan, materi, cara kerja, data per angkatan, hasil, pendaftaran, FAQ |
| `/dampak` | Capaian per tahun |
| `/karya-digital` | Portal Ayo Kuliah, Mandu, Sabu Saku |
| `/galeri` | Foto pilihan dengan filter album dan tahun, lightbox, dan liputan media |
| `/kegiatan`, `/kegiatan/<nama>` | Daftar dan detail kegiatan |
| `/ayo-terlibat` | Pilihan peran: siswa, tentor dan fasilitator, donatur, mitra |
| `/panduan-relawan` | Panduan Relawan 2027 untuk tentor dan fasilitator, beserta PDF-nya |
| `/twibbon/ayo-kuliah-2027` | Pembuat twibbon Ayo Kuliah 2027, seluruhnya di browser |
| `/kontak` | Email, Instagram, LinkedIn, lokasi |
| `/privasi` | Kebijakan privasi website dan Portal Ayo Kuliah, serta cara meminta foto diturunkan |

Alamat portal lama `/portal-bimbel` dan `/tryout` dialihkan (301) ke `/bimbel`, dan `/cbt` (juga `/cbt/**`) dialihkan (302) ke Portal Ayo Kuliah.

## Firebase

Pasang Firebase CLI sekali: `npm install -g firebase-tools`.

### Emulator lokal

Emulator berjalan tanpa login dan tanpa menyentuh data asli:

```sh
npm --prefix apps/web run build
firebase emulators:start --project demo-kertas-kosong
```

Website tersedia di http://127.0.0.1:5002 dengan aturan hosting yang sama seperti produksi (URL bersih, redirect, dan cache). Portal (hasil `flutter build web --dart-define-from-file=env/emulator.json` di `apps/portal`) ada di http://127.0.0.1:5007, dan Emulator UI di http://127.0.0.1:4000. Sebelum menjalankan emulator, pasang dependensi Functions sekali: `npm --prefix functions install`. Emulator Firestore dan Storage butuh Java 21, dan hanya satu emulator boleh hidup pada satu waktu (port tetap); caranya (JAVA_HOME dan `lockf`) ada di [docs/portal.md](docs/portal.md#satu-emulator-pada-satu-waktu). Fungsi yang memakai parameter membaca `functions/.env.demo-kertas-kosong`.

### Tes

```sh
npm --prefix functions test                 # unit, paritas kontrak, dan tes dokumen (tanpa emulator)
npm --prefix functions run test:emulator    # rules dan alur di emulator (lewat lockf, lihat docs/portal.md)
npm --prefix functions run uji:mutasi       # uji mutasi rules (lebih dari satu jam)
npm --prefix functions run uji:beban:emulator -- --akun=150   # uji beban absen QR dan tryout serentak (docs/uji-coba-desember.md bagian 4)
npm --prefix functions run uji:e2e:emulator                  # data uji end-to-end siap pakai (docs/uji-coba-desember.md bagian 1)
(cd apps/portal && flutter analyze && flutter test)
```

`npm --prefix functions test` ikut memeriksa dokumen: rute, nama fungsi, jalur berkas, skrip npm, dan konfigurasi runtime yang disebut di `README.md` dan `docs/` harus cocok dengan kode.

### Deploy

```sh
firebase login
firebase deploy --only hosting:kertas-kosong           # website
firebase deploy --only hosting:kertas-kosong-portal    # portal (butuh apps/portal/env/produksi.json)
firebase deploy --only functions                       # fungsi
firebase deploy --only firestore:indexes               # indeks
firebase deploy --only firestore:rules,storage         # rules
```

Rilis yang menyentuh lebih dari satu bagian punya urutan: indeks lebih dulu, lalu fungsi, lalu rules, Storage, dan portal bersamaan, dan website paling akhir. Langkah, verifikasi, dan pembatalannya ada di [docs/rilis-bimbel.md](docs/rilis-bimbel.md).

Deploy memakai `firebase login` dengan akun pemilik project. Service account di `secrets/` hanya untuk media dan data, karena perannya tidak mencakup deploy.

Deploy website menjalankan `npm run build` di `apps/web` secara otomatis, dan deploy portal menjalankan `flutter build web`. Langkah persiapan portal (Blaze, Authentication, Storage, situs hosting kedua, admin pertama) ada di [docs/portal.md](docs/portal.md#10-menayangkan).

Domain utama kertaskosong.id sudah aktif ([docs/domain.md](docs/domain.md)). Untuk memakai domain lain, build dengan alamatnya supaya canonical URL, sitemap, dan pratinjau link memakai domain itu:

```sh
SITE_URL=https://domain-baru.id firebase deploy --only hosting:kertas-kosong
```

## Lisensi

Hak cipta dilindungi. Kode sumber dipublikasikan hanya untuk referensi. Lihat [LICENSE](LICENSE).
