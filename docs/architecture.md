# Arsitektur

Gambaran arsitektur website Komunitas Kertas Kosong dan Portal Ayo Kuliah, termasuk fitur program bimbel multi-fase. Dokumen ini meringkas keputusan dan isi sistem. Aturan rinci (kolom tiap dokumen, matriks akses, galat, batas angka) ada di kontrak [program-bimbel.md](program-bimbel.md), yang menjadi sumber kebenaran bila ada perbedaan. Fitur portal dijelaskan di [portal.md](portal.md), cara memakainya di [panduan-admin-bimbel.md](panduan-admin-bimbel.md), dan urutan rilis di [rilis-bimbel.md](rilis-bimbel.md).

Beberapa tabel di dokumen ini dicocokkan dengan kode oleh tes `functions/test/unit/dokumen.test.mjs` (konfigurasi fungsi, daftar aksi, indeks), jadi perubahan kode yang tidak diikuti dokumen akan menggagalkan `npm test`.

## 1. Kebutuhan dan skala

- Website komunitas yang menjelaskan komunitas dan programnya.
- Portal Ayo Kuliah (web dulu, Android menyusul) dengan:
  - tryout UTBK (fitur lama dan tetap utama);
  - pendaftaran seminar dan bimbel, termasuk absen seminar dengan QR yang dibuka admin dan pendaftaran di lokasi;
  - program bimbel multi-fase: kelas, mapel, fase bertanggal, pertemuan, tentor dan fasilitator, absen QR, poin dan peringkat, abstrak, rekaman dan materi, bank soal.
- Peserta bimbel sekitar 100 sampai 200 orang per angkatan, dengan sekitar 21 tentor dan fasilitator, 42 pertemuan, dan 14 slot (kelas dikali mapel).
- Tryout biasanya dua kali setahun, di bulan Maret dan Mei.
- Semua program gratis, jadi tidak ada payment gateway.
- Beban puncak: sekitar 150 peserta memindai kode absen dalam satu menit di awal kelas.

Dengan skala ini, prioritasnya adalah kesederhanaan dan keamanan data pribadi (termasuk anak di bawah 18 tahun), bukan optimasi skala.

## 2. Keputusan dasar

### Firebase sebagai backend

Satu project Firebase (`kertas-kosong`) dengan paket Blaze, region `asia-southeast2` (Jakarta) untuk Firestore, Storage, dan Functions.

| Kebutuhan | Layanan |
|---|---|
| Hosting website dan portal web | Firebase Hosting, dua situs dalam satu project (`kertas-kosong` dan `kertas-kosong-portal`) |
| Login | Firebase Authentication: Google serta email dan kata sandi |
| Data | Cloud Firestore |
| Logika yang tidak boleh di klien | Cloud Functions generasi 2 (TypeScript, Node 22) |
| Foto profil, berkas jawaban pendaftaran, materi, gambar soal, media website | Cloud Storage |
| Jam resmi, penjadwalan harian | Fungsi `waktuServer` dan fungsi terjadwal `retensi` |

Notifikasi di luar portal (FCM, email, WhatsApp) belum ada. Pemberitahuan di dalam portal memakai Kabar dan lonceng.

### Satu repo (monorepo)

Website, portal, Functions, dan rules memakai project yang sama dan sering berubah bersamaan. Dalam satu repo, perubahan lintas bagian cukup satu PR, dan `firebase.json` mengatur semuanya dari satu tempat.

```
apps/web/        website komunitas (Astro, statis)                 → situs hosting "kertas-kosong"
apps/portal/     Portal Ayo Kuliah (Flutter web, Android menyusul)     → situs hosting "kertas-kosong-portal"
functions/       Cloud Functions (TypeScript) dan skrip admin
firestore.rules, storage.rules, firestore.indexes.json, firebase.json
docs/            dokumentasi (kontrak, arsitektur, portal, panduan, rilis, uji coba)
```

### Website: Astro, statis

Website perlu tampil baik di mesin pencari dan saat tautan dibagikan di WhatsApp atau Instagram. Astro menghasilkan HTML statis, jadi tiap halaman membawa judul, deskripsi, dan gambar pratinjau tanpa JavaScript. Website tidak membaca Firestore. Media (foto) disimpan di Storage folder `website/`, bukan di git, dan ditarik saat build lewat `functions/scripts/media.mjs`.

### Portal: Flutter, web dulu

Satu kode Flutter (Riverpod dan go_router) untuk web, lalu Android dari kode yang sama. Layar admin (program, tryout, bank soal, pengguna, alumni, kabar) ada di portal yang sama dan dibatasi oleh peran admin (bagian 3), bukan oleh aplikasi terpisah.

## 3. Peran

### Peran akun: siswa dan admin

Peran akun disimpan di dokumen `pengguna/{uid}`, kolom `peran`, bernilai `siswa` atau `admin`. Nilai `siswa` berarti akun yang bukan admin, termasuk tentor dan fasilitator, jadi di layar namanya **Anggota** (`Peran.label`, A-197). Akun baru otomatis `siswa`. Admin pertama ditetapkan dengan `functions/scripts/jadikan-admin.mjs`; setelah itu admin lain diatur dari menu Pengguna di portal. Hak admin baru berlaku setelah email akunnya terverifikasi (A-222).

Admin ditentukan oleh dokumen itu, bukan oleh custom claim. Rules Firestore dan Storage (fungsi `admin()`) dan fungsi di server (`wajibAdmin` di `functions/src/akses.ts`) membaca dokumen `pengguna/{uid}` pada setiap pemeriksaan. `admin()` juga menuntut email terverifikasi, seperti `wajibTerverifikasi` yang dijalankan fungsi sebelum `wajibAdmin`. Akibatnya perubahan peran berlaku langsung tanpa keluar-masuk, dan pemeriksaan admin memakai satu atau dua pembacaan dokumen. Hanya ada satu tingkat admin (superadmin).

Dokumen `pengguna` memakai daftar kunci tertutup di rules (kontrak 4.23). Profilnya per jenjang pendidikan (`sma`, `gapYear`, `s1`, `s2`) dan menjadi satu-satunya sumber data akun saat mendaftar program. Kelengkapannya diputuskan `periksaProfil` (`functions/src/profil.ts`, dicerminkan di portal); rules hanya memeriksa bentuk dan ukuran. Kolom `adaFoto` hanya ditulis server, dan `setujuPada` hanya bisa berisi waktu server saat persetujuannya diberikan (A-196). Formulir Profil menulis hanya kolom yang berubah, supaya dua perangkat tidak saling menimpa.

### Peran dalam program: peserta, tentor, fasilitator

Peran ini hanya berlaku di dalam satu program bimbel. Ia disimpan di `program/{pid}/pendaftar/{uid}` (kolom `peran`) dan di kunci unik `keanggotaan/{uid}`, dan tidak pernah di `pengguna.peran`. Satu akun hanya bisa terdaftar di satu program bimbel yang masih berjalan, dan dengan satu peran; seminar tidak ikut aturan ini. Tentor dan fasilitator disebut staf.

### Akun portal sah

Hampir semua baca konten program memakai `portalSah()` di rules dan `wajibTerverifikasi` di fungsi: akun yang masuk dengan email yang sudah diverifikasi (Google, atau email dan sandi yang sudah diverifikasi). Akun anonim dan akun sandi yang belum diverifikasi tidak lolos.

### Ringkasan akses

Matriks lengkap (delapan aktor dikali semua jalur) ada di bagian 6 kontrak dan dijaga tes rules. Ringkasannya:

| Data | Tamu | Akun sah bukan anggota | Peserta | Tentor | Fasilitator | Admin |
|---|---|---|---|---|---|---|
| Program terbit atau selesai | tidak | baca | baca | baca | baca | baca semua |
| Tautan Meet (`meet`), untuk anggota hanya selama program berjalan | tidak | tidak | baca (diterima) | baca (diterima) | baca dan tulis slot sendiri | baca dan tulis |
| Pertemuan, slot, materi, absen, skor | tidak | baca | baca | baca; tulis materi slot sendiri | baca; tulis rekaman dan catatan slot sendiri | baca; tulis rekaman, catatan, dan semua materi |
| Foto profil dan berkas jawaban pendaftaran | tidak | pemilik lewat fungsi | pemilik lewat fungsi | pemilik lewat fungsi | pemilik lewat fungsi | lewat fungsi |
| Soal bank | tidak | tidak | tidak | milik sendiri | tidak | semua |
| Soal dan kunci tryout | tidak | tidak | tidak, hanya lewat fungsi saat sesi berjalan | tidak | tidak | semua |

## 4. Koleksi dan subkoleksi

Semua tulis ke data dengan invarian lintas-dokumen lewat fungsi. Klien menulis langsung hanya untuk konten satu pemilik (ditandai di kolom Tulis).

| Jalur | Isi | Baca | Tulis |
|---|---|---|---|
| `pengguna/{uid}` | profil: nama, kontak, tanggal lahir, alamat, jenjang pendidikan dan rinciannya, persetujuan beserta waktunya, `adaFoto`, `peran` | pemilik, admin | pemilik (bukan `peran`, `email`, `adaFoto`); admin hanya `peran`; `adaFoto` fungsi |
| `ujian/{ujianId}` | tryout: subtes, jadwal, aturan, `programId` opsional | admin; akun masuk bila terbit | admin |
| `ujian/{ujianId}/soal/{soalId}` dan `stimulus/{stimulusId}` | soal, kunci, bacaan | admin | admin |
| `ujian/{ujianId}/olahan/skor` | pratinjau skor tryout yang belum terbit, memuat nama dan skor semua peserta (A-189) | admin | fungsi |
| `ujian/{ujianId}/olahan/kunci` | kunci sementara selama skor tryout diproses | admin | fungsi |
| `sesi/{sesiId}` dan `sesi/{sesiId}/pengerjaan/{subtesId}` | sesi tryout dan jawaban | pemilik, admin | fungsi; pemilik hanya jawaban, tanda ragu, dan catatan pengawasan |
| `keanggotaan/{uid}` | kunci unik satu orang di satu program: `programId`, `peran`, `status`, `kelas`, `mapel`, `nama` | pemilik, admin | fungsi |
| `program/{pid}` | satu angkatan: jenis, judul, status, buka dan tutup, kuota, seleksi, struktur (`kelas`, `mapel`, `fase`), `poin`, `tampilNama`, `konsultasi`, `pendaftaran` (jenjang yang diterima dan pertanyaan per peran), `berakhir`, panduan, penghitung; seminar: cermin keadaan absen (`absenDibuka`, `absenSampai`, `bukaKe`) | akun sah bila terbit atau selesai; admin semua | fungsi |
| `program/{pid}/pendaftar/{uid}` | salinan profil, persetujuan, jawaban pendaftaran (`data`), `fotoPath`, status, kelas, `catatanAdmin`; seminar: `hadir` dan penghitung percobaan kode `coba` | pemilik, admin | fungsi; admin hanya `catatanAdmin` |
| `program/{pid}/catatanInternal/{uid}` | catatan seleksi untuk admin | admin | admin |
| `program/{pid}/slot/{kelas_mapel}` | tentor dan fasilitator satu kelas dan mapel | akun sah | fungsi |
| `program/{pid}/pertemuan/{kelas_mapel_fase}` | jadwal dan riwayat geser (`riwayatJadwal`), `linkRekaman`, `catatan`, keadaan absen | akun sah | fungsi; admin judul, catatan, rekaman; fasilitator slot catatan dan rekaman |
| `program/{pid}/meet/{pertemuanId}` | tautan Meet, terpisah dari `pertemuan` | admin, anggota diterima selama program berjalan | admin, fasilitator slot |
| `program/{pid}/materi/{pertemuanId_n}` | tautan, catatan, atau berkas materi | akun sah | admin, tentor slot (milik sendiri) |
| `program/{pid}/absen/{pertemuanId_uid}` | satu catatan hadir | akun sah (dengan `limit`) | fungsi |
| `program/{pid}/skor/{uid}` | poin, hadir, bonus, abstrak, hadiah, koreksi, nama tampil | akun sah (dengan `limit`) | fungsi |
| `program/{pid}/koreksi/{id}` | koreksi poin beralasan | pemilik, admin | fungsi |
| `program/{pid}/kampanye/{id}` | kampanye poin: judul, keterangan internal, status, tryout asal, jumlah penerima dan total poin | admin | fungsi |
| `program/{pid}/hadiah/{idKampanye}_{uid}` | hadiah poin satu peserta dari satu kampanye (salinan judul, catatan, nilai) | pemilik, admin | fungsi |
| `program/{pid}/abstrak/{pertemuanId_uid}` | ringkasan pertemuan dari peserta | pemilik, staf slot, admin | fungsi |
| `program/{pid}/kabar/{id}` | kabar program: judul, isi Markdown, jenis `info` atau `formulir`, `popup`, waktu `mulai` dan `sampai`, status, sasaran peran dan kelas, formulir, `jumlahJawaban`; termasuk kabar otomatis jadwal (`sumber: jadwal`) | pendaftar diterima bila terbit (dengan `limit`), admin | fungsi |
| `program/{pid}/jawaban/{kabarId}_{uid}` | jawaban formulir satu anggota: isian teks, pilihan, dan rujukan berkas | pemilik, admin | fungsi |
| `program/{pid}/pertemuan/{id}/rahasia/kunci` | rahasia HMAC kode QR per pembukaan | tidak ada | fungsi |
| `program/{pid}/pertemuan/{id}/coba/{uid}` | penghitung percobaan kode 6 digit | tidak ada | fungsi |
| `program/{pid}/rahasia/kunci` | rahasia HMAC kode QR absen seminar per pembukaan (sumber kebenaran; program menyimpan cerminnya) | tidak ada | fungsi |
| `bank_soal/{id}` | soal buatan tentor atau admin, status tinjauan | penulis, admin | penulis (draf dan revisi), admin |
| `kabar/{id}` | kabar umum untuk semua akun (info saja, tanpa formulir dan sasaran) | akun sah bila terbit (dengan `limit`), admin | fungsi |
| `bacaanKabar/{uid}` | status baca kabar: `terakhirDilihat` dan daftar kabar popup yang sudah dikonfirmasi | pemilik | pemilik (kunci tertutup) |
| `konsultasiSeminar/{uid}` | penunjuk seminar Konsultasi Jurusan: `programId` seminar yang membuka direktori alumni bagi pendaftar diterima (A-179) | pemilik | pemilik (kunci tertutup) |
| `akunDihapus/{uid}` | penanda akun yang baru dihapus (`pada`): selama ada, profilnya tidak bisa dibuat lagi dari perangkat lain yang masih masuk; dihapus `retensi` setelah 1 hari (A-219) | tidak ada | fungsi |
| `sertifikat/{kode}` | sertifikat satu orang di satu program: nomor, nama, peran, keterangan, tanggal terbit, status (aktif atau dicabut), `adaBerkas`, `syaratTerpenuhi`; salinan judul dan periode program | pemilik (dengan `limit`), admin | fungsi |
| `berkasSertifikat/{kode}` | tautan berkas sertifikat (dibuat di luar portal) | tidak ada (lewat `kelolaKabar`) | fungsi |
| `verifikasi/{kode}` | data publik halaman verifikasi (`URL_VERIFIKASI_SERTIFIKAT` + kode berstrip): nomor, nama, peran, judul program, periode, keterangan, tanggal terbit, status; tanpa uid | siapa pun lewat `get` (tanpa login, tanpa list) | fungsi |
| `alumni/{id}` | direktori Konsultasi Jurusan (global): nama, kampus, fakultas, jurusan, prodi, kontak opsional (WhatsApp, email, Instagram, TikTok), label, `konselor`, foto, catatan persetujuan | anggota diterima program bimbel yang mencentang `konsultasi`, atau pendaftar diterima seminar yang mencentangnya lewat penunjuk `konsultasiSeminar/{uid}` (dengan `limit`), admin | admin |

Koleksi lama portal sebelumnya (`rekaman`, `kehadiran`, `jadwal_tryout`, `tautan_penting`, `tryout`) masih berisi data tetapi terkunci oleh rules dan tidak dipakai portal baru; namanya tidak boleh dipakai ulang. Subkoleksi lama `program/{pid}/jadwal` dipensiunkan dan rule-nya dihapus. Nama subkoleksi `pendaftar` hanya dipakai di bawah `program`, karena satu-satunya rule collection-group di Firestore menyasar nama itu.

Semua waktu adalah `Timestamp` dari jam server, kecuali tanggal fase yang berupa teks tanggal WIB (`YYYY-MM-DD`). Id pertemuan berbentuk `{kelas}_{mapel}_{fase}` (misalnya `A_pu_1`) dan id slot `{kelas}_{mapel}`.

## 5. Cloud Storage

| Jalur | Tulis | Baca | Catatan |
|---|---|---|---|
| `foto/{pid}/{uid}/formal` | server saja | server saja, lewat fungsi `ambilFoto` | tidak ada rule yang cocok, jadi klien ditolak; paling besar 1,5 MB; tipe diperiksa dari tanda tangan berkas |
| `fotoAkun/{uid}/formal` | server saja, lewat `ambilFoto` (`akunSimpan`) | server saja, lewat `ambilFoto` (`akun` untuk pemilik, `akunAdmin` untuk admin, A-181) | satu foto profil per akun; disalin ke `foto/{pid}/{uid}/formal` setiap pendaftaran bimbel dan ke pendaftaran yang masih berjalan setiap kali diganti; dihapus hanya saat akun dihapus |
| `foto/{pid}/{uid}/tanya_{qid}_{acak}` | server saja, di dalam `daftarProgram` | server saja, lewat `ambilFoto` (`jawaban`, pemilik atau admin) | berkas jawaban pendaftaran (bimbel dan seminar): PDF, atau gambar JPEG, PNG, WebP, paling besar 2 MiB menurut tanda tangan berkas; nama baru tiap unggahan; ikut terhapus bersama folder `foto/{pid}/{uid}/` |
| `pertanyaan/{pid}/{berkas}` | admin | akun masuk; daftar hanya admin | gambar ilustrasi pertanyaan pendaftaran: JPEG, PNG, atau WebP di bawah 2 MiB; URL bertokennya disimpan di `program.pendaftaran`; tidak ikut terhapus bersama program karena program salinan merujuknya |
| `materi/{pid}/{pertemuanId}/{berkas}` | tentor slot itu atau admin | akun sah | paling besar 20 MiB; PDF, gambar, teks polos, dan dokumen Office; HTML, SVG, dan JavaScript ditolak; tentor menimpa atau menghapus hanya berkasnya sendiri, selama ia masih tentor slot itu |
| `bank/{uid}/{berkas}` | pemilik folder yang admin atau tentor diterima, hanya nama baru | pemilik, admin | gambar JPEG, PNG, atau WebP di bawah 2 MiB; klien tidak bisa menimpa atau menghapusnya, karena soal yang sudah diajukan memakainya |
| `soal/{ujianId}/{berkas}` | admin | akun masuk; daftar hanya admin | gambar JPEG, PNG, atau WebP di bawah 2 MiB |
| `alumni/{id}/{berkas}` | admin | admin; anggota lewat URL bertoken di dokumen `alumni` | foto direktori Konsultasi Jurusan; gambar JPEG, PNG, atau WebP di bawah 1 MiB |
| `jawaban/{pid}/{uid}/{kabarId}_{qid}_{acak}` | server saja | server saja, lewat `kelolaKabar` (`ambilBerkas` pemilik, `ambilBerkasJawaban` admin) | berkas jawaban formulir kabar; tidak ada rule yang cocok, jadi klien ditolak; PDF, JPEG, PNG, atau WebP paling besar 2 MiB, tipe diperiksa dari tanda tangan berkas; `{acak}` = 20 digit heksadesimal, nama baru tiap unggahan (berkas sebelum A-138 bernama `{kabarId}_{qid}` tanpa akhiran dan tetap dibaca); jalur dibaca dari `jawaban.isian[qid].berkas.path` dan diperiksa sebelum dipakai |
| `website/` | skrip media (Admin SDK) | tidak ada akses klien | media website, ditarik saat build lewat `functions/scripts/media.mjs` |

Tidak ada URL unduhan bertoken yang disimpan di Firestore, kecuali gambar soal tryout yang memang tertanam di teks soal, gambar ilustrasi pertanyaan pendaftaran, dan foto direktori Konsultasi Jurusan (`alumni.fotoUrl`), yang dimuat per kartu tanpa pemeriksaan rules Storage. Data `alumni` bersifat global, jadi tidak ikut kaskade hapus program dan retensi; admin menghapus berkas fotonya saat mengganti foto atau menghapus orangnya. Rules Storage dibatasi paling banyak dua pencarian dokumen per permintaan, jadi pemeriksaan program berjalan tidak dilakukan di Storage; dokumen `materi` di Firestore tetap yang membeku. Berkas yatim dibersihkan oleh penghapusan program.

## 6. Fungsi

### 6.1 Daftar fungsi dan konfigurasi runtime

Semua fungsi memakai region `asia-southeast2` dan bergenerasi 2. Selain `retensi` (terjadwal), semuanya `onCall`. Kolom bernilai "bawaan" berarti tidak diatur di kode. `maxInstances` bawaan global adalah 10 (`setGlobalOptions` di `functions/src/index.ts`). `cpu: 1` wajib bila concurrency lebih dari 1 (firebase-functions menolak cpu pecahan dengan concurrency lebih dari 1).

| Fungsi | Jenis | Timeout | Memori | CPU | Concurrency | Maks instans | Min instans | Keterangan |
|---|---|---|---|---|---|---|---|---|
| `absen` | callable | 30 | 512MiB | 1 | 40 | 20 | MIN_ABSEN | peserta mencatat hadir (pertemuan bimbel, atau seminar tanpa `pertemuanId`) dengan token QR atau kode 6 digit |
| `ambilFoto` | callable | 60 | 512MiB | 1 | 20 | 10 | 0 | mengembalikan salinan foto pendaftar kepada pemilik atau admin; dengan `aksi`: foto profil milik pemanggil (lihat, unggah), berkas jawaban pendaftaran, atau Foto Profil terbaru untuk admin |
| `aturPengerjaan` | callable | 300 | bawaan | bawaan | bawaan | 10 | bawaan | admin membantu peserta tryout (tambah waktu, buka ulang, ulang dari awal), mengulang percobaannya sendiri, dan menghapus tryout yang belum dikerjakan peserta |
| `batalDaftarProgram` | callable | 60 | 256MiB | 1 | 40 | 10 | bawaan | pemilik membatalkan pendaftaran |
| `daftarProgram` | callable | 120 | 1024MiB | 1 | 10 | 10 | bawaan | mendaftar: syarat profil dan jenjang, jawaban dan berkas, kunci satu program, kuota |
| `hapusAkunSaya` | callable | 300 | bawaan | bawaan | bawaan | 10 | bawaan | pemilik menghapus akun dan seluruh datanya |
| `hapusPendaftarProgram` | callable | 300 | bawaan | bawaan | bawaan | 10 | bawaan | admin menghapus data pendaftar satu program |
| `hapusProgram` | callable | 540 | 512MiB | bawaan | 1 | 3 | 0 | admin menghapus program beserta datanya |
| `hitungSkor` | callable | 300 | 512MiB | bawaan | bawaan | 10 | bawaan | admin menghitung skor tryout; pada metode estimasi UTBK juga menerbitkan, menahan, dan menarik skor, serta mengunduh matriks jawaban tanpa nama |
| `hitungUlangSkor` | callable | 300 | 512MiB | bawaan | 1 | 3 | 0 | admin membangun ulang skor peringkat program (berhalaman) |
| `kelolaAbstrak` | callable | 60 | 256MiB | 1 | 40 | 10 | 0 | peserta mengirim abstrak, peninjau menilai |
| `kelolaBankSoal` | callable | 300 | 512MiB | 1 | 10 | 5 | 0 | admin menyalin soal bank yang disetujui ke tryout |
| `kelolaKabar` | callable | 120 | 512MiB | 1 | 10 | 10 | 0 | admin mengelola kabar, formulir, dan sertifikat; anggota menjawab formulir dan mengambil berkas jawabannya; pemegang membuka sertifikatnya |
| `kelolaPendaftar` | callable | 300 | 512MiB | 1 | 20 | 10 | 0 | admin memutuskan pendaftar, membagi kelas, dan mengatur slot |
| `kelolaPresensi` | callable | 60 | 256MiB | 1 | 20 | 20 | 0 | buka dan tutup absen, bonus, hadir manual, koreksi poin, kampanye poin; absen seminar (admin) |
| `kelolaProgram` | callable | 300 | 512MiB | 1 | 20 | 10 | 0 | admin membuat, mengubah, menyalin, dan menjadwalkan program |
| `keluarProgram` | callable | 120 | 512MiB | 1 | 10 | 5 | 0 | pemilik keluar dari program tanpa menghapus akun |
| `kodeAbsen` | callable | 30 | 256MiB | 1 | 40 | 10 | 0 | fasilitator atau admin mengambil kode QR dan kode 6 digit (seminar: admin saja) |
| `kumpulkanSubtes` | callable | bawaan | bawaan | bawaan | bawaan | 10 | bawaan | peserta mengumpulkan subtes tryout |
| `mulaiSubtes` | callable | bawaan | bawaan | bawaan | bawaan | 10 | bawaan | peserta memulai atau melanjutkan subtes tryout |
| `pembahasan` | callable | bawaan | bawaan | bawaan | bawaan | 10 | bawaan | soal lengkap dengan kunci setelah tryout ditutup |
| `retensi` | terjadwal | 540 | 512MiB | bawaan | bawaan | 1 | bawaan | harian 03:00 WIB; masa simpan rekaman dan data peserta |
| `waktuServer` | callable | 10 | 256MiB | 1 | 80 | 10 | 0 | jam server dalam milidetik untuk selisih jam klien |

Catatan konfigurasi:

- `MIN_ABSEN` adalah parameter deploy (`defineInt`) dengan bawaan 0. Nilai 1 membuat satu instans `absen` selalu hangat dan dipakai selama program berjalan dan saat uji beban; kembalikan ke 0 sesudahnya. Emulator menunggu input interaktif bila parameter tanpa nilai, jadi `functions/.env.demo-kertas-kosong` (berisi `MIN_ABSEN=0`) ikut dilacak git.
- `hapusProgram` dan `hitungUlangSkor` fungsi tersendiri dengan concurrency 1 supaya pemindaian dan penghapusan besar tidak mengganggu jalur absen yang panas.
- Kombinasi `cpu: 1` dengan concurrency lebih dari 1 sudah diterima deploy 3 Desember 2026; bila suatu saat CLI menolak, turunkan concurrency fungsi itu ke 1 (lihat [rilis-bimbel.md](rilis-bimbel.md)).
- Batas waktu klien untuk callable bimbel (`BatasWaktu`) sama dengan batas fungsi atau lebih pendek (kontrak 8.0): aksi admin yang singkat berhenti ditunggu sesudah 60 detik, supaya jawaban yang hilang di jalan tidak mengunci layar bermenit-menit. Server tetap menyelesaikan panggilan yang sudah diterimanya.
- Callable tryout dan akun memakai batas di `LayananFungsi`. `kumpulkanSubtes` ditunggu 30 detik, lebih pendek daripada servernya, karena aman dikirim ulang. `hapusAkunSaya` 300 detik, sama dengan servernya. `hitungSkor` sengaja 310 detik, 10 detik lebih panjang daripada servernya, supaya galat dari server yang tampil dan bukan "server tidak dapat dihubungi". `mulaiSubtes` ditunggu 15 detik lalu diulang portal sendiri dengan 30 dan 60 detik, karena waktu subtes mungkin sudah berjalan dan mengulangnya aman. `pembahasan` memakai bawaan 120 detik, walau servernya berhenti sesudah 60 detik. `aturPengerjaan` juga ditunggu 120 detik, kecuali saat menghapus tryout: 310 detik, dengan alasan yang sama seperti `hitungSkor`.
- Modul berat (tryout, kaskade hapus, bank soal) diimpor malas di dalam pengendali yang membutuhkannya, supaya cold start tetap ringan.
- `retensi` (terjadwal harian 03:00 WIB, `Asia/Jakarta`): menghapus semua tautan Meet program bimbel yang sudah berakhir (A-219); 12 bulan setelah `berakhir` mengosongkan semua `linkRekaman` program bimbel dan mengisi `rekamanDiturunkan`; 24 bulan setelah `berakhir` menghapus data peserta lewat registri per-uid (pendaftar, catatan internal, keanggotaan, skor, absen, abstrak, koreksi, hadiah, jawaban formulir kabar beserta berkasnya, kunci percobaan, foto) dan nama tim pengajar di semua slot, lalu mengisi `dataDihapus`. Data pendaftar seminar (pendaftar beserta catatan hadir, catatan internal, jawaban formulir dan berkasnya, penunjuk Konsultasi Jurusan) dihapus 24 bulan setelah pendaftaran atau absennya ditutup, mana yang lebih akhir (A-219). Materi, bank soal, sertifikat, dan profil `pengguna` (data pendaftaran di profil tetap sampai akun dihapus) tidak disentuh. Penanda `akunDihapus` yang berumur 1 hari atau lebih ikut dihapus (A-219). Program uji dilewati, draf yang masih kosong tidak ditandai (A-210), dan fungsi ini idempoten. Galat satu program tidak menghentikan program lain: galat dikumpulkan lalu dilempar di akhir supaya muncul di pemantauan, tanpa data pribadi di log.

### 6.2 Callable berparameter aksi

Tujuh callable menerima kolom `aksi` dan mengirimkannya ke pengendali masing-masing (preseden `aturPengerjaan`). Pada `ambilFoto` kolom `aksi` opsional: tanpa `aksi` fungsi itu tetap membaca berkas pendaftar per program seperti sebelumnya, dengan `aksi` ia mengurus foto profil milik pemanggil, mengambil satu berkas jawaban pendaftaran, atau (admin) membaca Foto Profil terbaru beberapa akun. Pengirim aksi hanya menjalankan pemeriksaan masuk dan terverifikasi; tiap pengendali khusus admin atau staf wajib memanggil pemeriksaan perannya sendiri, dan tiap aksi punya tes bahwa non-admin ditolak.

| Callable | Aksi |
|---|---|
| `kelolaProgram` | `simpan`, `salin`, `pratinjauHapus`, `buatPertemuan`, `aturJadwal`, `kesiapan`, `isiDataUji`, `turunkanRekaman` |
| `kelolaPendaftar` | `putuskan`, `bagiKelas`, `hapus`, `aturSlot` |
| `kelolaPresensi` | `buka`, `tutup`, `bonus`, `manual`, `hapusHadir`, `cariPeserta`, `koreksi`, `resetCoba`, `bukaSeminar`, `tutupSeminar`, `hadirSeminar`, `hapusHadirSeminar`, `kampanyeSimpan`, `hadiahAtur`, `kampanyeBatal`, `geserJadwal` |
| `kelolaAbstrak` | `kirim`, `tinjau` |
| `kelolaBankSoal` | `salinKeTryout` |
| `kelolaKabar` | `simpan`, `terbit`, `tarik`, `hapus`, `hasil`, `ambilBerkasJawaban`, `penerimaanSimpan`, `jawab`, `ambilBerkas`, `sertifikatCalon`, `sertifikatSiapkan`, `sertifikatUbah`, `sertifikatTautan`, `sertifikatCabut`, `sertifikatDaftar`, `sertifikatTambahan`, `sertifikatSambung`, `sertifikatHapus`, `sertifikatBuka` |
| `ambilFoto` | `akun`, `akunSimpan`, `jawaban`, `akunAdmin`, `laporGagal` |

### 6.3 Ketentuan umum

- Galat berupa `HttpsError` dengan pesan Indonesia pendek; pesan ikut kontrak karena tes mencocokkannya. Galat absen membawa `details.alasan`.
- Jam hanya dari server: kunci `sekarang` atau `waktuMs` pada payload diabaikan. Modul murni menerima jam lewat parameter supaya teruji tanpa menunggu waktu.
- Transaksi yang dibatalkan Firestore menjadi galat `aborted` ("Server sedang sibuk. Coba lagi."), dan dokumen yang sudah ada menjadi `already-exists`.
- Daftar masukan bebas duplikat pada kunci identitasnya; duplikat ditolak sebelum menulis apa pun.
- Semua penghapusan data pribadi memakai satu registri (`KOLEKSI_DATA_PER_UID` di `functions/src/bimbel/skema.ts`) yang dipakai `hapusAkunSaya`, `keluarProgram`, `batalDaftarProgram`, `hapusPendaftarProgram`, `hapusProgram`, `retensi`, dan aksi `hapus` pada `kelolaPendaftar`.

## 7. Rules

`firestore.rules` dan `storage.rules` menolak semuanya secara bawaan dan hanya membuka yang tercantum. Prinsipnya:

- Pemeriksaan murah (tanpa pencarian dokumen) lebih dulu. Satu permintaan memakai paling banyak lima pencarian dokumen (`get()` atau `exists()`) menurut perancangan, kecuali baca direktori alumni (terburuk tujuh; kontrak bagian 7 butir 19); batas Firestore adalah 10 (20 untuk batch dan transaksi), dan Storage hanya 2.
- Pembantu utama: `masuk()` (sudah login), `portalSah()` (email terverifikasi, tanpa pencarian), `admin()` (email terverifikasi, lalu membaca `pengguna`), `anggotaDiterima(pid)`, `programBerjalan(pid)` (program aktif menurut kontrak), `tentorSlot`, `fasilitatorSlot`, dan `stafSlot` (uid ada di larik `tentorUid` atau `fasilitatorUid` slot, karena rules tidak bisa mencocokkan uid di dalam larik peta), serta pemeriksa tautan (`hostMeet`, `hostRekaman`, `tautanHttps`, `bukanTautanRapat`).
- `keanggotaan/{uid}` dibaca dengan variabel jalur, bukan `resource.data.uid`: pendengar yang ditolak karena dokumen belum ada tidak pulih saat server membuatnya.
- Semua tulis klien wajib memakai `request.time` untuk `diperbarui` dan `dibuat`.
- Rules tidak punya perulangan, dan satu permintaan hanya boleh menghitung 1.000 ekspresi. Karena itu isi larik (pilihan soal bank, minat di profil) diperiksa sekaligus dan dibatasi untuk seluruh isinya, bukan per butir (kontrak 7.12, A-222). Aturan baru di jalur itu perlu diukur dengan soal terbesar yang masih sah.
- Daftar `absen`, `skor`, `koreksi`, `hadiah`, `abstrak`, `jawaban` untuk non-admin wajib memakai `limit()` (paling banyak 300), daftar `materi`, `meet`, dan `kabar` paling banyak 100, dan daftar `sertifikat` milik sendiri paling banyak 50. Tanpa `limit` ditolak. `verifikasi` hanya bisa dibaca per dokumen (`get`, juga tanpa login); list ditolak untuk semua.
- Tidak ada rule collection-group selain `pendaftar` (milik sendiri dan admin).
- Pembatasan tautan ada di tiga tempat (rules, `skema.ts`, dan Dart) dan harus lolos vektor yang sama. Bila berbeda, rules yang menang.
- Gerbang rules: `npm run test:rules` (matriks akses dan id) dan `npm run uji:mutasi` (melonggarkan rules satu per satu; tes harus gagal untuk tiap pelonggaran).
- Yang tidak bisa dipaksa rules: tipe berkas sebenarnya, dimensi dan EXIF gambar, jumlah berkas, kebenaran metadata `pemilik`, dan pencabutan URL bertoken yang sudah terbit.

## 8. Indeks Firestore

Indeks dideklarasikan di `firestore.indexes.json`. Override collection-group dipakai query Admin SDK lintas program (kaskade hapus, hapus akun) dan memuat dua entri per kolom (lingkup koleksi dan collection-group), persis pola `pendaftar.uid` yang sudah ada, supaya indeks koleksi untuk query klien tidak terhapus. Query klien terdaftar di registri `KUERI_KLIEN` (`functions/src/bimbel/skema.ts` dan `apps/portal/lib/data/bimbel/kontrak.dart`), dan emulator tidak menegakkan indeks, jadi tiap query baru dicatat di kontrak dan diperiksa manual.

| Jenis | Koleksi | Bidang |
|---|---|---|
| override collection-group | `pendaftar` | `uid` |
| override collection-group | `absen` | `uid` |
| override collection-group | `skor` | `uid` |
| override collection-group | `abstrak` | `uid` |
| override collection-group | `koreksi` | `uid` |
| override collection-group | `hadiah` | `uid` |
| override collection-group | `jawaban` | `uid` |
| override collection-group | `materi` | `penulisUid` |
| komposit | `skor` | `kelas ASC, poin DESC` |
| komposit | `bank_soal` | `penulisUid ASC, diperbarui DESC` |
| komposit | `bank_soal` | `status ASC, diperbarui DESC` |
| komposit | `bank_soal` | `mapel ASC, status ASC, diperbarui DESC` |
| komposit | `kabar` | `status ASC, mulai DESC` |

Query Admin SDK di fungsi membaca koleksi program (paling banyak 300 dokumen) lalu menyaring dan mengurutkan di memori, tanpa indeks komposit.

## 9. Biaya dan skala

Paket Blaze tetap memakai kuota gratis harian dan bulanan:

| Kuota gratis | Batas |
|---|---|
| Firestore | 50 ribu baca dan 20 ribu tulis per hari |
| Functions | 2 juta panggilan per bulan |

Perkiraan perancang untuk satu program (200 peserta, 21 staf, 42 pertemuan), belum diukur di produksi:

- Satu absen memakai sekitar 8 sampai 10 pembacaan dokumen dan 2 sampai 3 penulisan (catatan hadir, skor, dan penghitung percobaan), ditambah satu hitungan peringkat. Dengan paling banyak sekitar 8.400 absen per program, absen saja sekitar 80 ribu baca dan 20 sampai 25 ribu tulis.
- Sebagian besar baca berasal dari layar: tiap sesi membaca daftar pertemuan (paling banyak 100 dokumen), slot, tautan Meet, keanggotaan, dan skor. Total seluruh program sekitar 2 sampai 3,5 juta baca dan 25 sampai 30 ribu tulis, yang berarti biaya hanya beberapa dolar.
- Satu tryout dengan 200 peserta dan sekitar 160 soal, jika jawaban disimpan otomatis per soal, menghasilkan sekitar 32 ribu tulis yang tersebar selama periode tryout.

Cara menjaga biaya dan kecepatan: daftar selalu memakai `limit()`, peringkat dibaca sekali (bukan stream) dan dihitung di klien (klien tidak memakai agregasi `count()` atau `sum()`), tanpa penghitung panas di jalur absen (absen hanya menulis dokumen milik pemanggil), dan penghitung percobaan serta hitungan peringkat dikerjakan di server. Untuk lonjakan 150 pemindai dalam semenit, `absen` boleh sampai 20 instans dengan concurrency 40 (800 panggilan serentak; batas 20 berasal dari kuota CPU Cloud Run proyek di asia-southeast2, A-111) dan `MIN_ABSEN=1` menghilangkan cold start pertama. Kriteria uji: 150 peserta memindai dalam 60 detik, p95 di bawah 5 detik, dan tanpa respons 429 (lihat [uji-coba-desember.md](uji-coba-desember.md)).

Tetap pasang peringatan anggaran di Google Cloud Billing, karena Blaze tidak punya batas biaya otomatis.

## 10. Alur data

### Pendaftaran

1. Pengguna melengkapi profil dan foto profil sekali, lalu memilih program (`/daftar`, `/daftar/<peran>`, atau `/program/<id>`).
2. Formulir berisi pertanyaan program (pilihan, teks, unggahan PDF atau gambar), pilihan mapel untuk staf, dan persetujuan (termasuk izin orang tua untuk yang di bawah 18). Data akun tidak diisi atau dikirim dari formulir.
3. Fungsi `daftarProgram` memeriksa program terbit, jendela pendaftaran peran, kelengkapan profil dan foto, jenjang yang diterima (pendaftar baru), persetujuan (versi harus sama persis dengan `VERSI_KEBIJAKAN`), jawaban, dan kuota (pendaftar baru). Salinan foto (bimbel) dan berkas jawaban ditulis ke `foto/{pid}/{uid}/` oleh server sebelum transaksi; bila gagal, hanya berkas yang ditulis panggilan itu yang dihapus, dan berkas lama yang diganti baru dihapus setelah transaksi berhasil.
4. Satu transaksi membaca ulang profil dan program, lalu menulis `pendaftar` (salinan profil dan jawaban), kunci `keanggotaan` (keputusan buat, timpa, sama, atau tolak), dan penghitung.
5. Admin memutuskan lewat `kelolaPendaftar` (`putuskan`, `bagiKelas`), lalu menempatkan staf (`aturSlot`). Beranda anggota membaca `keanggotaan`.

### Hari kelas

1. Admin mengisi jadwal (`aturJadwal`). Fasilitator slot (sebelum absen pernah dibuka) atau admin menggeser satu pertemuan dengan alasan (`kelolaPresensi.geserJadwal`); riwayatnya tersimpan di pertemuan. Fasilitator memasang tautan Meet (`meet`) dan, sesudah kelas, rekaman (`pertemuan.linkRekaman`).
2. Fasilitator memanggil `kelolaPresensi` dengan aksi `buka`: server membuat rahasia acak baru di `rahasia/kunci`.
3. Layar QR memanggil `kodeAbsen` dan memutar kode secara lokal menurut jam server.
4. Peserta memindai QR atau mengetik kode 6 digit; `absen` memeriksa pemanggil, jendela waktu, dan kode, lalu satu transaksi membuat catatan hadir dan menambah skor.
5. Fasilitator memberi bonus, menambah atau menghapus hadir manual, lalu menutup absen.

### Hari seminar

1. Admin memanggil `kelolaPresensi` dengan aksi `bukaSeminar`: satu transaksi membuat rahasia baru di `program/{pid}/rahasia/kunci` (absen terbuka 240 menit) dan menulis cerminnya di dokumen program, tanpa mengubah `diperbarui` program.
2. Layar QR admin memanggil `kodeAbsen` tanpa `pertemuanId` dan memutar kode secara lokal; kode seminar memakai label HMAC `acara`.
3. Peserta memindai QR atau mengetik kode; `absen` tanpa `pertemuanId` memeriksa program, cermin, dan pendaftar, lalu satu transaksi yang hanya membaca rahasia dan pendaftar pemanggil menulis `pendaftar.hadir`. Seminar tidak memberi poin atau peringkat.
4. Orang yang belum terdaftar mengisi formulir pendaftaran di lokasi selama absen terbuka (walau periode pendaftaran sudah tutup), lalu absen. Seleksi manual tetap menunggu keputusan admin.
5. Admin menandai atau menghapus hadir manual (`hadirSeminar`, `hapusHadirSeminar`), lalu menutup absen (`tutupSeminar`).

### Penutupan dan masa simpan

1. Admin menandai program selesai lewat `kelolaProgram` (aksi `simpan`, dengan konfirmasi judul): program menjadi beku, keanggotaan tetap, dan peserta masih melihat peringkat akhir. Absen seminar yang masih terbuka ditutup di transaksi yang sama. Sesudahnya admin masih bisa mengatur kabar, sertifikat, dan Konsultasi Jurusan, meninjau abstrak, dan mengoreksi poin (A-210).
2. Rekaman diturunkan lewat aksi `turunkanRekaman`; berkas di Drive atau YouTube dihapus manual.
3. Data pendaftar dan data peserta dibersihkan sesuai masa simpan: 2 tahun setelah program berakhir (seminar: setelah pendaftaran atau absennya ditutup, mana yang lebih akhir), dan rekaman di portal 12 bulan. Penegakan otomatisnya adalah tugas `retensi` (harian); penghapusan manual per orang (`kelolaPendaftar` aksi `hapus`) atau oleh pemilik data (`keluarProgram`, `hapusAkunSaya`) tetap tersedia kapan saja.

### Tahun berikutnya

`kelolaProgram` aksi `salin` membuat program draf baru dari program lama dengan semua tanggal digeser (bawaan 364 hari), tanpa orang, materi, tautan, absen, kabar, pesan penerimaan, atau templat nomor sertifikat.

### Kabar dan formulir

1. Admin menulis kabar lewat `kelolaKabar` aksi `simpan` (draf), lalu `terbit`. Kabar program bisa berupa info atau formulir, dengan sasaran peran dan kelas; kabar umum (`kabar/{id}`) hanya info untuk semua akun.
2. Portal membaca kabar terbit (`limit` 100), menyaring sasaran dan waktu tayang di layar, menampilkan lonceng dengan jumlah kabar sejak `bacaanKabar.terakhirDilihat` (kabar yang terbit sebelum orangnya diterima dihitung sejak ia diterima), dan menampilkan kabar `popup` sekali per terbitan sampai dikonfirmasi (`bacaanKabar.dikonfirmasi`).
3. Anggota diterima mengisi formulir lewat aksi `jawab` selama terbuka. Berkas (PDF atau gambar yang diperkecil dulu di browser, paling besar 2 MB) dikirim sebagai base64 dan ditulis server ke berkas baru `jawaban/{pid}/{uid}/{kabarId}_{qid}_{acak}` sebelum transaksi. Transaksi membaca ulang kabarnya dan menolak kiriman bila formulir baru saja diubah. Berkas lama yang diganti baru dihapus setelah jawaban tersimpan, dan transaksi yang gagal hanya membuang berkas baru, jadi berkas yang dirujuk jawaban tidak pernah hilang. Jawaban boleh diubah sampai formulir ditutup.
4. Admin melihat rekap (`hasil`: jawaban beserta daftar yang belum menjawab) dan mengambil berkas lewat `ambilBerkasJawaban`, lalu menarik kabar (`tarik`) bila perlu.

### Sertifikat terverifikasi

1. Admin mengisi templat nomor program (`program.sertifikat.templatNomor`, mis. `{n}/KK/AK/2027`) lewat `kelolaProgram.simpan`, juga setelah program selesai.
2. `kelolaKabar` aksi `sertifikatCalon` memberi pendaftar diterima beserta jumlah hadirnya (seminar: yang sudah hadir); portal mengisi nomor dari templat, lalu `sertifikatSiapkan` membuat `sertifikat/{kode}` dan `verifikasi/{kode}` dengan kode acak 12 karakter.
3. Admin membuat berkasnya di luar portal (mis. Canva ke PDF di Google Drive) dengan QR `https://kertas-kosong-portal.web.app/v/XXXX-XXXX-XXXX`, lalu menempelkan tautannya lewat `sertifikatTautan` (`berkasSertifikat/{kode}`, hanya server).
4. Admin menyalakan sakelar `program.sertifikat.terbuka`. Pemegang melihat sertifikatnya (kueri `sertifikatSaya`) dan membukanya lewat `sertifikatBuka`, yang mewajibkan formulir kabar ber-`syaratSertifikat` yang menyasarnya sudah dijawab (seminar: hanya untuk yang tercatat hadir; siapa pun yang pendaftarannya tidak lagi diterima dilewati). Siapa pun yang memindai QR membaca `verifikasi/{kode}` tanpa login.
5. Sertifikat tetap sampai akun dihapus, keluar dari program, atau dihapus dari program (tidak ikut retensi 2 tahun); `hapusProgram` hanya menghapus sertifikat program `uji`. `sertifikatCabut` membuat halaman verifikasi menampilkan "Dicabut".
6. Sertifikat tambahan (A-156, A-157) untuk orang yang tidak terdaftar (pemateri, MC, panitia): `sertifikatTambahan` membuat satu sertifikat bertanda `tambahan`, tanpa peran pendaftaran dan tanpa gerbang survei, setelah admin mencentang persetujuan nama tampil. `uid` boleh null atau akun portal yang disambungkan (`sertifikatSambung`); sambungan tidak mendaftarkan orangnya ke program. `sertifikatHapus` menghapus sertifikat tambahan beserta verifikasi dan tautannya. Keluar atau dihapus dari program tidak menyentuhnya; hapus akun yang disambungkan ikut menghapusnya (A-158).

### Bank soal ke tryout

Tentor menulis soal (`bank_soal`), mengajukannya, dan admin menyetujui atau meminta revisi; admin juga bisa menulis soal yang langsung disetujui. `kelolaBankSoal` aksi `salinKeTryout` menyalin butir yang disetujui ke `ujian/{ujianId}/soal` (idempoten), menyalin gambar `bank/{uid}/` ke `soal/{ujianId}/`, menambah jumlah soal subtes, dan mencatat tryout pemakainya di `dipakaiDi`. Klien admin mencabut catatan itu saat soalnya dihapus dari tryout.

## 11. Keputusan keamanan

- Admin ditentukan oleh `pengguna/{uid}.peran`, bukan custom claim (bagian 3). Semua cek admin di fungsi lewat `wajibAdmin`, sesudah `wajibTerverifikasi`.
- Admin tidak menulis `program`, `slot`, atau data pendaftar langsung dari klien; semuanya lewat fungsi yang menjaga kuota, kunci satu program, dan penghitung. Admin hanya menulis `catatanAdmin`, `catatanInternal`, dan beberapa kolom konten lewat rules.
- `keanggotaan/{uid}` adalah kunci unik satu program, dibuat dan diperiksa di dalam transaksi pendaftaran, dan hanya dihapus bila menunjuk program yang sedang diproses.
- Foto profil dan berkas jawaban tidak pernah menyentuh rules: ditulis dan dibaca server saja, dikembalikan sebagai byte lewat `ambilFoto`, tanpa URL bertoken. Berkas di `foto/{pid}/{uid}/` tidak pernah ada tanpa pendaftar.
- Kode QR memakai HMAC dengan rahasia acak per pembukaan yang tidak pernah terbaca klien, termasuk admin. Kode berganti tiap 60 detik (bawaan), dan server menerima jendela sekarang dan sebelumnya. Percobaan kode 6 digit dibatasi secara atomik di dalam transaksi `absen` (5 gagal berturut-turut mengunci 5 menit, paling banyak 15 tebakan per pembukaan). Absen seminar memakai rahasia per program dan label HMAC `acara`, jadi kodenya tidak pernah sah untuk pertemuan, dan penghitung percobaannya ada di dokumen pendaftar. Pengiriman ulang tangkapan layar oleh peserta yang hadir tidak bisa dicegah penuh; kontrol yang ada: pergantian kode, batas percobaan, fasilitator bisa memutar ulang kode dan menutup absen, hadir manual, dan jejak waktu absen.
- Anggota dicek sebelum kode, supaya orang luar tidak mendapat petunjuk apakah kodenya benar.
- Tautan dibatasi ketat: Meet hanya `meet.google.com` dan Zoom, rekaman hanya Drive, YouTube, dan rekaman Zoom, selalu `https` tanpa kredensial, port, atau alamat angka. Tautan materi dan abstrak boleh `https` apa saja, ditampilkan dengan nama host dan dibuka di tab baru. Catatan pertemuan serta judul, tautan, dan teks materi menolak tautan rapat, karena terbaca semua akun sah.
- Konten Markdown diperlakukan seperti masukan tak tepercaya: gambar hanya dimuat dari bucket Storage sendiri, situs portal sendiri, dan aset bawaan (mencegah gambar pelacak), tautan hanya dibuka sebagai `https`, dan HTML mentah tidak ditafsirkan. Selama tryout dikerjakan, tautan hanya teks.
- Berkas materi dibatasi jenis dan ukurannya, dan HTML, SVG, serta JavaScript ditolak, supaya berkas aktif tidak disajikan dari domain sendiri.
- Jam resmi hanya jam server. Klien menyelaraskan jam lewat `waktuServer` dan semua logika waktu di layar memakai selisih itu.
- Minimisasi data: nama tampil singkat secara bawaan ("Siti A."), dan `absen` serta `abstrak` tidak menyimpan nama (nama diambil dari `skor`).
- Hak peserta: unduh data, keluar dari program, dan hapus akun lewat halaman Data saya, yang terbuka juga sebelum profil diisi (A-193). Registri `KOLEKSI_DATA_PER_UID` dan inventaris `INVENTARIS_DATA` memetakan semua tempat data pribadi dan diuji agar sesuai dengan halaman kebijakan privasi di website.
- Tryout: soal, kunci, dan bacaan hanya terbaca admin. Peserta menerima soal tanpa kunci lewat `mulaiSubtes`, hanya saat subtesnya berjalan; penilaian dan kunci ada di server; waktu mulai dan batas waktu dari server; rules menolak jawaban setelah batas (tenggang 5 detik). Tentor dan fasilitator tidak boleh mengerjakan tryout program sebagai siswa. Tryout dihapus lewat server (`aturPengerjaan`), yang menolak bila sudah ada peserta yang mengerjakan, supaya soal dan kunci tryout yang sudah dikerjakan tidak hilang.
- Belum ditegakkan: App Check (opsional, bisa diaktifkan lewat konfigurasi build), Content-Security-Policy (masih mode lapor; syarat menegakkannya ada di [portal.md](portal.md#header-hosting)), pembatasan IP atau perangkat untuk absen, dan `FLAG_SECURE` di Android (aplikasi Android belum ada).

## 12. Tahapan

1. Website komunitas: selesai (Astro, hosting baru).
2. Portal: akun dan tryout: selesai (versi web).
3. Portal: pendaftaran, jadwal, dan pengawasan tryout: selesai (versi web).
4. Program bimbel multi-fase: selesai (tayang sejak 3 Desember 2026, lihat [rilis-bimbel.md](rilis-bimbel.md)).
5. Android: rilis ke Play Store, notifikasi FCM, dan `FLAG_SECURE` di layar tryout.
6. Setelahnya: impor soal massal lewat layar admin (sekarang lewat skrip `functions/scripts/impor-bank-soal.mjs`), notifikasi email atau WhatsApp, dan penegakan App Check dan CSP.

## 13. Firebase Console

Blaze, Authentication, Firestore, Storage, dan kedua situs hosting sudah aktif. Detailnya ada di [portal.md](portal.md).

Yang sudah beres (dicentang) dan yang masih perlu disiapkan:

- [x] Peringatan anggaran di Google Cloud Billing.
- [x] Peran `roles/firebaserules.firestoreServiceAgent` untuk akun layanan Storage (rules Storage membaca Firestore).
- [x] Cloud Scheduler dan API pendukungnya aktif untuk fungsi `retensi` (deploy 3 Desember 2026 mengaktifkannya sendiri).
- [ ] Jalankan `flutterfire configure` untuk mendaftarkan app Android.
- [ ] Tambahkan SHA-1 dan SHA-256 kunci signing Android di Project settings (wajib untuk login Google di Android).
- [ ] Cloud Messaging: buat Web Push certificate (VAPID key) untuk notifikasi di web.
- [ ] App Check untuk melindungi tryout dari akses di luar aplikasi.
- [x] Domain sendiri di Hosting dan di Authentication, Settings, Authorized domains ([domain.md](domain.md)).
