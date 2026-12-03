# Program Bimbel: kontrak data, aturan akses, dan fungsi

Dokumen ini adalah sumber kebenaran fitur program bimbel multi-fase di Portal Bimbel: data apa yang disimpan, siapa boleh membaca dan menulis, fungsi apa yang ada, dan batas-batasnya. Kode, rules, dan tes harus sesuai dengan dokumen ini. Kalau kode dan dokumen berbeda, perbaiki salah satunya lewat amandemen (bagian 16), jangan diam-diam.

Pendamping mesin: `functions/src/bimbel/skema.ts` (nama, batas, validator murni, registri), `apps/portal/lib/data/bimbel/kontrak.dart` (konstanta kembar yang DIHASILKAN dari `skema.ts` oleh `npm run kontrak:dart`), `functions/test/fixtures/bimbel/` (contoh dokumen, vektor tautan, vektor validasi), dan tes paritas `functions/test/unit/kontrak.test.mjs`.

Status: versi 1.2 (setelah tinjauan independen M1 dan penyelesaian pertanyaan implementasi M1; amandemen A-01 sampai A-111 di bagian 16). Dibekukan sebagai tag `kontrak-v1`.

## 1. Istilah

| Istilah | Arti |
|---|---|
| Program | Satu angkatan kegiatan (`program/{pid}`). Jenis `bimbel` atau `seminar`. |
| Kelas | Rombongan belajar program bimbel, id seperti `A`, `B`. Bukan jenjang sekolah (`pengguna.kelas`). |
| Mapel | Mata ujian, id seperti `pu`, `pk`. Bukan `Subtes` tryout, tetapi memakai id yang sama (`pu, ppu, pbm, pk, lbi, lbe, pm`). |
| Fase | Rentang tanggal tempat sesi ke-n semua mapel dijadwalkan. Sesi ke-n = fase ke-n. |
| Pertemuan | Satu sesi: satu kelas, satu mapel, satu fase. Id `{kelas}_{mapel}_{fase}`, mis. `A_pu_1`. Rencana: 7 mapel × 2 kelas × 3 fase = 42. |
| Slot | Pasangan kelas dan mapel (`A_pu`) yang punya tentor dan fasilitator. Rencana: 14. |
| Peran | `peserta`, `tentor`, `fasilitator`. Hanya berlaku di dalam satu program; bukan `pengguna.peran` (yang tetap `siswa` atau `admin`). Tentor dan fasilitator disebut staf. |
| Keanggotaan | Kunci unik satu orang di satu program bimbel (`keanggotaan/{uid}`). |
| Admin | `pengguna.peran == 'admin'`. Admin = superadmin, tidak ada tingkat lain. |
| Program berakhir | `status == 'selesai'` ATAU (`berakhir` terisi dan sekarang ≥ `berakhir`). Dipakai persis begini di semua bagian. |
| Program aktif | Kebalikan "berakhir" dan status bukan `dihapus`. |
| Akun portal sah | Akun login dengan email terverifikasi (Google, atau sandi yang sudah diverifikasi). Di rules: `portalSah()`. |
| Absen / presensi | Catatan hadir satu peserta di satu pertemuan. |
| Skor | Total poin satu peserta di satu program. |

Bahasa UI: "Materi" boleh dipakai untuk mapel di layar siswa; di kode selalu `mapel`.

## 2. Invarian

1. Satu `keanggotaan/{uid}` per uid (id dokumen = uid). Program bimbel saja; seminar tidak menyentuhnya.
2. Seseorang hanya punya satu pendaftaran berstatus `menunggu`/`diterima` di program bimbel yang aktif. `draf` tetap aktif. `selesai` final: tidak bisa dibuka lagi. `keanggotaan` TIDAK dihapus saat program selesai (supaya dashboard "selesai", perpustakaan, dan peringkat akhir tetap punya sumber); pendaftaran baru boleh menimpa keanggotaan program yang sudah berakhir.
3. `keanggotaan` hanya dihapus jika `programId`-nya sama dengan program yang sedang diproses.
4. Jam yang berlaku hanya jam server. Semua tanggal fase adalah tanggal WIB. Dokumen yang ditulis klien lewat rules wajib memakai `request.time` untuk `diperbarui`/`dibuat`.
5. Tidak ada kunci baru di `pengguna` (whitelist `profilValid` akan memblokir edit profil). Data pendaftaran tinggal di `program/{pid}/pendaftar/{uid}`.
6. Tidak ada penghitung panas di jalur absen: absen menulis hanya dokumen per pengguna (`absen/{pertemuanId}_{uid}`, `skor/{uid}`, `coba/{uid}`).
7. Semua penulisan oleh non-admin ke data yang punya invarian lintas-dokumen lewat fungsi (callable). Admin tidak menulis `program`, `pendaftar` (kecuali `catatanAdmin`), `slot`, `pertemuan` (kecuali kolom yang diizinkan) langsung.
8. Rahasia kode QR dan penghitung percobaan tidak pernah terbaca klien, termasuk admin.
9. Tidak ada rule collection-group baru untuk `pertemuan`, `materi`, `meet`, `absen`. Nama subcollection `pendaftar` tidak dipakai di tempat lain.
10. Nama koleksi lama (`rekaman`, `kehadiran`, `jadwal_tryout`, `tautan_penting`, `tryout`) tidak dipakai ulang. Subkoleksi lama `program/{pid}/jadwal` dipensiunkan: rule-nya dihapus (produksi tidak punya datanya).
11. `skor.poin = Σ(absen.poinDasar + absen.poinBonus) + skor.abstrak + skor.koreksi`, disimpan tanpa klem (tampilan memakai `max(0, poin)`). `hitungUlangSkor` dan `putuskan` (terima) membangun ulang angka ini dengan fungsi bersama `bangunSkorUntuk(uid)`.
12. Nama tampil publik hanya tersimpan di `skor/{uid}.nama` (dan nama tim pengajar di `slot`). `absen` dan `abstrak` tidak menyimpan nama; layar menggabungkannya dari `skor`. Mengubah `tampilNama` memaksa `hitungUlangSkor`.
13. Seorang uid hanya ada di larik `slot` jika `pendaftar.status == 'diterima'` dengan peran yang cocok. Transisi staf dari `diterima` ke `menunggu` atau `ditolak` mengeluarkan uid dari slot dalam transaksi yang sama.
14. Foto formal hanya ditulis dan dibaca oleh server (Admin SDK). Klien tidak punya akses Storage ke `foto/`. Foto tidak pernah ada tanpa pendaftar (diunggah di dalam `daftarProgram`, dihapus kembali bila pendaftaran gagal).
15. Setiap daftar masukan fungsi bebas duplikat pada kunci identitasnya (`uid`, `slotId`, `id`, `soalId`); duplikat ditolak sebelum menulis apa pun.

## 3. Konstanta dan batas

Semua ada di `skema.ts`; angka di sini adalah nilai awal. Satuan: "MB" di seluruh dokumen berarti MiB (1024 × 1024 byte).

| Nama | Nilai |
|---|---|
| id kelas | `^[A-Za-z0-9]{1,10}$` (tanpa `_`) |
| id mapel | `^[a-z0-9]{1,12}$` (tanpa `_`); mapel bawaan: `pu ppu pbm pk lbi lbe pm` |
| nomor fase | bilangan bulat 1..12, berurutan dari 1; tanggal `YYYY-MM-DD` WIB; `mulai <= selesai`; tidak tumpang tindih |
| struktur program | kelas ≤ 4, mapel ≤ 10, fase ≤ 12, dan kelas × mapel × fase ≤ 100 pertemuan (kelas × mapel ≤ 40 slot). Batas ini menjamin daftar klien `pertemuan` (limit 100), `slot` (40), dan `meet` (100) tidak terpotong diam-diam. Rencana awal 2 × 7 × 3 = 42 pertemuan dan 14 slot |
| id dokumen aman | `^[A-Za-z0-9][A-Za-z0-9_-]{0,127}$` (menolak `.`, `..`, `__x__`) |
| judul program | 1..120 karakter; deskripsi ≤ 5000 |
| `tampilNama` | `'singkat'` (bawaan) atau `'lengkap'`; "Siti Aminah" menjadi "Siti A."; nama tiga kata atau lebih: kata pertama + inisial kata kedua ("Muhammad Rizky Pratama" menjadi "Muhammad R.") |
| `kuota` (peserta, tentor, fasilitator di bimbel) | bilangan bulat 1..300 (tidak ada "tanpa batas"); menghitung pendaftar `menunggu` + `diterima` |
| `poin.hadir` | 0..100, bawaan 10 |
| `poin.lintasKelas` | 0..100, tambahan untuk absen di kelas lain, bawaan 0 |
| `poin.bonusMaks` | 0..50, bawaan 5 |
| `poin.kodeDetik` | 20..300, bawaan 60; nilainya di-snapshot ke `rahasia/kunci` saat `buka` |
| `poin.absenMenit` | 15..480, bawaan 120 |
| `poin.abstrak` | 0..100, bawaan 5 |
| `poin.abstrakHari` | 1..60, bawaan 14 |
| `berakhir` | wajib ≥ akhir fase terakhir + `max(7, poin.abstrakHari)` hari; bawaan = batas itu. Akhir fase = 23:59:00.000 WIB pada tanggal `selesai` (`akhirFaseMs`); hanya dipakai untuk batas ini. Pertemuan boleh berakhir sampai 00:00 WIB hari berikutnya (baris "durasi pertemuan") |
| jendela buka absen fasilitator | `mulai − 60` menit sampai `selesai + 180` menit; admin tanpa batas |
| jendela `manual`/`hapusHadir`/`bonus` fasilitator | dari `mulai` sampai `selesai + poin.abstrakHari` hari; admin tanpa batas; sebelum `mulai` ditolak |
| durasi pertemuan | 15 menit..6 jam; sah bila `mulaiMs >= WIB(fase.mulai 00:00)` dan `selesaiMs <= WIB(fase.selesai + 1 hari 00:00)` |
| kunci percobaan kode 6 digit | 5 gagal berturut-turut → kunci 5 menit (`jumlahKunci`+1); `jumlahKunci >= 3` menetap sampai absen dibuka ulang atau admin mereset; maksimal 15 tebakan per pembukaan. Hanya kegagalan KODE 6 digit yang dihitung; token QR salah/kedaluwarsa tidak dihitung |
| bentuk masukan kode | tepat satu dari `token` (`^[A-Za-z0-9_-]{16}$`) atau `kode` (`^\d{6}$` setelah buang spasi/strip); bentuk salah → `invalid-argument` tanpa dihitung |
| versi kebijakan | `VERSI_KEBIJAKAN = '2026-12'` (format `^\d{4}-\d{2}$`); `data.setuju.versi` harus SAMA PERSIS |
| alamat | 10..300 karakter (seminar lama tetap ≥ 5); nomor HP `^08\d{7,12}$` setelah normalisasi |
| surat motivasi | 100..3000 karakter. Hitung karakter (juga untuk abstrak): panjang UTF-16 (`String.length` Dart sama dengan `.length` JS; emoji dihitung 2) setelah `\r\n` jadi `\n` dan trim tepi; spasi di tengah tidak digabung. Rules tidak memeriksanya (hanya server dan Dart) |
| abstrak | 100..1500 karakter; `tautan` opsional, `tautanHttps` ≤ 500 |
| catatan pertemuan | ≤ 1000; judul pertemuan ≤ 120 |
| materi | id `{pertemuanId}_{n}` dengan n 1..20 (maks. 20 per pertemuan); judul 1..120; `teks` ≤ 5000; `url` ≤ 500; `nama` ≤ 200; `tipe` ≤ 100; `ukuran` bilangan bulat ≤ 20 MB; kunci tak dikenal ditolak |
| foto formal | ≤ 1,5 MB (setelah decode base64); `image/jpeg`, `image/png`, `image/webp`; tanda tangan berkas diperiksa server |
| bentuk dasar semua tautan | `https://` huruf kecil; host nama DNS huruf kecil dengan minimal satu titik; tanpa `@`, port, `%`, titik di akhir, alamat angka, label `xn--`; hanya ASCII tercetak (0x21..0x7e) tanpa backslash, tanda kutip ganda, `<`, `>`, tanda petik balik. Berlaku untuk Meet, rekaman, materi, dan abstrak. Acuan: `vektor-tautan.json` |
| tautan Meet (`meet.tautan`) | `https://` + host: `meet.google.com`, `zoom.us`, `*.zoom.us`; tanpa `@`, spasi, karakter kontrol, `xn--`; ≤ 500 |
| tautan rekaman (`linkRekaman`) | `https://` + host: `drive.google.com`, `youtube.com`, `www.youtube.com`, `youtu.be`, atau `zoom.us` dan `*.zoom.us` dengan jalur `/rec/...` (tautan Zoom asli memakai subdomain regional, mis. `us02web.zoom.us`); `docs.google.com` tidak termasuk; MENOLAK host Meet; kosong boleh; ≤ 500 |
| tautan materi dan abstrak | `https://` apa saja, tanpa kredensial, ≤ 500; layar menampilkan nama host dan membuka di tab baru dengan peringatan |
| catatan pertemuan / teks materi | ditolak bila memuat tautan rapat (`meet.google.com`, `zoom.us/(j|wc|my)/`) (pengurangan risiko, bukan jaminan) |
| list klien | `absen`, `skor`, `koreksi`, `abstrak`: `limit()` ≤ 300; `materi`, `meet`: ≤ 100. Tanpa `limit` ditolak. `pertemuan` ≤ 100 dan `slot` ≤ 40 mengikuti batas struktur (rules tidak mewajibkan `limit` di sana). Agregasi klien (`count()`/`sum()`) tidak dipakai |
| batas panjang kolom lain | `nama` 100, `sekolah` 150, kelas sekolah 50, `kota` 100, `kampus` dan `jurusan` 100, `angkatan` teks 4 digit, `wali.hubungan` 40, `pengalaman` 1000, catatan tinjau abstrak 1000, `waktuAcara` dan `tempat` 500; batas soal bank di bagian 7 butir 12 |
| retensi pendaftar | 2 tahun setelah program berakhir (dihapus otomatis oleh `retensi`) |
| retensi rekaman di portal | 12 bulan setelah program berakhir (diturunkan otomatis oleh `retensi`) |

## 4. Model data

Semua waktu `Timestamp` kecuali `fase.mulai/selesai` (teks tanggal WIB). Fungsi mengembalikan milidetik. Server menulis `diperbarui` dengan `FieldValue.serverTimestamp()`; klien yang menulis lewat rules memakai `request.time` (rules memeriksa).

### 4.1 `program/{pid}`

| Kolom | Tipe | Catatan |
|---|---|---|
| `jenis` | `'seminar'\|'bimbel'` | tidak bisa diubah |
| `judul`, `deskripsi` | teks | deskripsi Markdown |
| `status` | `'draf'\|'terbit'\|'selesai'` | `dihapus` sementara saat kaskade hapus; `selesai` final |
| `uji` | bool | hanya saat dibuat; program uji coba |
| `buka`, `tutup`, `kuota`, `seleksi`, `jumlahPendaftar` | | pendaftaran PESERTA (dan seminar). `seleksi` `'manual'\|'otomatis'`. `jumlahPendaftar` hanya server (menghitung `menunggu`+`diterima` untuk bimbel) |
| `waktuAcara`, `tempat` | teks | seminar |
| `pendaftaran` | map | `{peserta:{info,pertanyaan[]}, tentor:{buka,tutup,kuota,info,pertanyaan[]}, fasilitator:{...}}`. `pertanyaan` ≤ 5 butir `{id ^[a-z0-9]{1,12}$, label 1..120, wajib, maks 20..1000 (bawaan 300)}`; seleksi staf selalu manual |
| `jumlahTentor`, `jumlahFasilitator` | int | hanya server |
| `kelas` | `string[]` | id kelas; ≤ 4 |
| `mapel` | `[{id,nama,singkatan}]` | bawaan 7 mapel UTBK; ≤ 10 |
| `fase` | `[{no,nama,mulai,selesai}]` | tanggal WIB |
| `berakhir` | Timestamp | lihat bagian 3 |
| `panduan` | `{peserta,tentor,fasilitator}` | Markdown ≤ 5000 per peran |
| `poin` | `{hadir,lintasKelas,bonusMaks,kodeDetik,absenMenit,abstrak,abstrakHari}` | bagian 3 |
| `tampilNama` | `'singkat'\|'lengkap'` | bawaan `singkat` |
| `pertemuanDibuat` | bool | hanya server |
| `rekamanDiturunkan`, `dataDihapus` | Timestamp | ditulis `retensi`/penghapusan |
| `dibuatOleh`, `dibuat`, `diperbarui`, `diperbaruiOleh` | | metadata; `diperbarui` dipakai sebagai token konkurensi `simpan` |

Aturan pendaftaran per peran dibaca lewat `konfigPeran(program, peran)`: peserta dari kolom tingkat atas, staf dari `pendaftaran.{peran}`.

### 4.2 `program/{pid}/pendaftar/{uid}`

`uid, email, programId, jenis, peran` (kosong = `peserta`), `data{}`, `fotoPath` (selalu `foto/{pid}/{uid}/formal`, dihitung server), `status` (`menunggu|diterima|ditolak`), `kelas` (peserta, atau null), `catatanAdmin` (terlihat pendaftar), `dibuat, diperbarui, diputuskanOleh, diputuskanPada`.

`data` peserta: data bimbel yang ada (`nama, sekolah, kelas, kota, noHp, alamat, minat[], tanggalLahir, eligibleSnbp, nomorSnbp, wali?`) + `motivasi` + `setuju{data, rekaman, kontrak, versi, waliRekaman?, waliFoto?, pada}`. Untuk peserta berusia < 18 pada tanggal daftar (dihitung server dari `tanggalLahir`): `wali{nama, noHp, hubungan}` wajib, `setuju.waliRekaman` dan `setuju.waliFoto` wajib true. `data` staf: `nama, noHp, alamat, kota, kampus, jurusan, angkatan, pilihanMapel[1..3], pengalaman?, kesanggupan: true, setuju{data, rekaman, tampilTim, versi, pada}`. Pertanyaan tambahan di `data.tambahan{id: teks}`. `setuju.pada` dan `setuju.versi` ditulis/diverifikasi server.

### 4.3 `program/{pid}/catatanInternal/{uid}`

`uid, teks (≤ 2000), diperbarui`. Hanya admin. Terpisah dari `catatanAdmin` supaya tidak terlihat pendaftar.

### 4.4 `keanggotaan/{uid}`

`uid, programId, peran, status` (`menunggu|diterima`), `kelas` (peserta), `mapel[]` (staf; diturunkan dari slot), `nama` (nama lengkap; hanya pemilik dan admin yang membaca), `dibuat, diperbarui`. Ada hanya untuk program bimbel. Tidak ada `slot[]`.

### 4.5 `program/{pid}/slot/{kelas_mapel}`

`kelas, mapel, tentor[{uid,nama}], tentorUid[], fasilitator[{uid,nama}], fasilitatorUid[], diperbarui`. `nama` staf = nama lengkap, dengan persetujuan `setuju.tampilTim`. Larik `*Uid` ada karena rules tidak bisa mencocokkan uid di dalam larik map.

### 4.6 `program/{pid}/pertemuan/{kelas_mapel_fase}`

`kelas, mapel, fase (int), judul, mulai|null, selesai|null, linkRekaman (''), catatan (''), absenDibuka (bool), absenSampai|null, bukaKe (int), dibuat, diperbarui, diperbaruiOleh`. Tidak ada kolom jumlah hadir: jumlah dihitung dari dokumen `absen`.

Pertemuan "kosong" (boleh dihapus saat struktur berubah): `mulai == null && linkRekaman == '' && catatan == '' && absenDibuka == false && bukaKe == 0` DAN tidak ada dokumen `meet`, `materi`, `absen`, `abstrak` miliknya (diperiksa lewat query `limit(1)`).

### 4.7 `program/{pid}/meet/{pertemuanId}`

`tautan` (host Meet), `diperbarui`, `diperbaruiOleh`. Terpisah dari `pertemuan` karena `pertemuan` terbaca semua akun portal sah. Dibuat hanya bila `pertemuan/{pertemuanId}` ada dan id cocok `^[A-Za-z0-9]{1,10}_[a-z0-9]{1,12}_([1-9]|1[0-2])$` (fase kanonik 1..12, tanpa nol di depan).

### 4.8 `program/{pid}/materi/{pertemuanId}_{n}`

`pertemuanId, jenis ('tautan'|'berkas'|'catatan'), judul, url, path, nama, tipe, ukuran, teks, penulisUid, dibuat, diperbarui`. Tidak menyimpan nama penulis: layar mengambilnya dari `slot`. Berkas di Storage bernama `materi/{pid}/{pertemuanId}/{pertemuanId}_{n}.{ekstensi}`.

### 4.9 `program/{pid}/absen/{pertemuanId}_{uid}`

`uid, programId, pertemuanId, mapel, fase, kelasAsal, kelasPertemuan, lintasKelas, waktu, poinDasar, poinBonus (0), bonusOlehUid, bonusPada, manual?, manualOlehUid?, manualPada?, uji?`. TANPA nama (nama dari `skor`) dan TANPA catatan bebas. `poinDasar` tidak pernah ditulis ulang saat konfigurasi poin berubah.

### 4.10 `program/{pid}/skor/{uid}`

`uid, nama (tampil menurut tampilNama), kelas, poin, hadir, lintas, bonus, abstrak, koreksi, uji?, diperbarui`. `hadir` dan `lintas` = jumlah kejadian (jumlah dokumen `absen`; `lintas` = yang lintas kelas); `bonus`, `abstrak`, `koreksi` = jumlah poin; `poin = Σ poinDasar + bonus + abstrak + koreksi` (Σ poinDasar tidak disimpan terpisah, sama dengan `poin − bonus − abstrak − koreksi`; `poinDasar` tiap absen sudah memuat tambahan `lintasKelas`). Peringkat = 1 + jumlah peserta ber-`poin` lebih besar (kompetisi standar 1, 2, 2, 4; sama dengan peringkat server yang memakai `count()`): `poin` sama berarti seri; `hadir` lalu nama hanya mengatur urutan tampil di antara yang seri (A-61). `hadir` juga dipakai lencana. Dibuat saat absen atau koreksi pertama; dihapus saat peserta ditolak/dikeluarkan dan dibangun ulang saat diterima kembali.

### 4.11 `program/{pid}/koreksi/{idKoreksi}`

`uid, delta, alasan, olehUid, waktu`. Id disuplai klien (kunci idempoten).

### 4.12 `program/{pid}/abstrak/{pertemuanId}_{uid}`

`uid, pertemuanId, teks, tautan, status ('diajukan'|'diterima'|'ditolak'), catatan, poin, dibuat, ditinjauOlehUid, ditinjauPada`. TANPA nama (nama dari `skor`).

### 4.13 `program/{pid}/pertemuan/{id}/rahasia/kunci` dan `.../coba/{uid}`

`rahasia/kunci`: `{kunci: hex 32 byte, bukaKe, periodeDetik, dibuat}` (snapshot periode saat `buka`). `coba/{uid}`: `{uid, bukaKe, gagalBeruntun, totalTebakan, jumlahKunci, sampai, terakhir}`; bila `coba.bukaKe != pertemuan.bukaKe` semua penghitung dianggap nol (reset implisit tanpa menghapus dokumen). Tidak ada rule yang cocok, jadi ditolak untuk semua klien.

### 4.14 `bank_soal/{id}`

`mapel, tipe, teks, opsi[], pernyataan[], labelBs[], kunci, pembahasan, stimulus?{judul,teks}, kelompok?, tingkat?, status ('draf'|'diajukan'|'perlu_revisi'|'disetujui'), penulisUid, penulisNama, programId, catatanAdmin, ditinjauOleh, ditinjauPada, dipakaiDi[{ujianId,soalId}], dibuat, diperbarui`. Bentuk soal sama dengan `ujian/{id}/soal` (lihat `penilaian.ts`). Kolom isi: `tipe, teks, opsi, pernyataan, labelBs, kunci, pembahasan, stimulus, kelompok, tingkat, status, diperbarui`.

### 4.15 Storage

| Jalur | Tulis | Baca |
|---|---|---|
| `foto/{pid}/{uid}/formal` | HANYA server (Admin SDK) di dalam `daftarProgram` | HANYA server lewat `ambilFoto` (admin atau pemilik); klien tidak punya akses |
| `materi/{pid}/{pertemuanId}/{berkas}` | tentor slot itu atau admin (status program TIDAK diperiksa di Storage karena butuh pencarian ketiga; dokumen `materi` di Firestore tetap beku); ≤ 20 MiB; `contentType` salah satu `application/pdf`, `image/jpeg`, `image/png`, `image/webp`, `text/plain`, `application/vnd.openxmlformats-officedocument.*` (docx, pptx, xlsx); DITOLAK `text/html`, `image/svg+xml`, `application/javascript`; metadata `pemilik == uid`; nama berkas diawali `{pertemuanId}_` dengan karakter `[A-Za-z0-9._-]` (pola ketat `{id materi}.{ekstensi}` hanya ditegakkan di Firestore `materi.path`); menimpa: tentor hanya bila metadata pemilik berkas lama == uid dan masih tentor slot, admin bebas; hapus: pemilik (metadata) atau admin | akun portal sah (`get`) |
| `bank/{uid}/{berkas}` | pemilik folder yang keanggotaannya tentor `diterima` (program berjalan tidak diperiksa); `< 2 MiB` (tepat 2 MiB ditolak, sama dengan `soal`); jpeg/png/webp; hapus: pemilik; admin tidak menulis atau menghapus | pemilik, admin |
| `soal/{ujianId}/{berkas}` | admin ≤ 2 MiB (`< 2 * 1024 * 1024`), jpeg/png/webp | `masuk()` (`get`; akun sandi belum verifikasi pun); `list` hanya admin |

URL unduhan bertoken tidak pernah disimpan di Firestore (kecuali gambar soal tryout, yang memang tertanam di teks soal seperti sekarang). Rules Storage memakai maksimal 2 pencarian `firestore.get` per evaluasi. Berkas Storage yatim (terunggah tetapi dokumennya ditolak, atau diunggah setelah program selesai) ikut terhapus oleh `hapusProgram` (prefix `materi/{pid}/`); `retensi` tidak menghapus materi (A-104).

## 5. Mesin status

- Program: `draf → terbit → selesai`. `terbit → draf` hanya bila semua penghitung 0 (bimbel); seminar boleh `draf` kapan saja (perilaku lama). `selesai` final dan beku (rules dan `simpan` menolak ubah status atau `berakhir`); `selesai` memerlukan `konfirmasi == judul` dan, untuk program bukan `uji`, sekarang ≥ akhir fase terakhir (WIB). `dihapus` sementara selama kaskade; `simpan` pada program `dihapus` ditolak ("Program sedang dihapus."), `hapusProgram` pada `dihapus` melanjutkan.
- Pendaftar: `menunggu → diterima | ditolak`; admin boleh membalik; `ditolak` lengket per program (orangnya bebas di program lain) terhadap pembatalan dan pendaftaran ulang biasa; `hapus` (admin) melepas semuanya, dan pemilik yang menarik datanya sendiri lewat `keluarProgram` atau `hapusAkunSaya` juga melepasnya (hak penghapusan data didahulukan; A-76).
- Keanggotaan: mengikuti pendaftar: `menunggu`, `diterima`; tidak ada saat `ditolak` atau tanpa pendaftar. Tidak dihapus saat program selesai.
- Pertemuan: `belum dijadwalkan` (`mulai` null) → `terjadwal` → `absen terbuka` (`absenDibuka` dan sekarang < `absenSampai`) → `selesai`. Pertemuan dengan `absenSampai` lewat dianggap tertutup walau `absenDibuka` masih true.
- Abstrak: `diajukan → diterima | ditolak`; peserta boleh mengubah selama belum `diterima`.
- Bank soal: `draf → diajukan → disetujui | perlu_revisi → diajukan`.
- Kesiapan program (hanya baca, dihitung `kesiapan`): tahap `terbit` (blokir), `bukaPendaftaran` (peringatan), `mulaiKelas` (peringatan).

## 6. Matriks akses

Singkatan: R = baca (get dan list), r = get saja, W = tulis langsung, F = hanya lewat fungsi, `-` = ditolak. "Anggota" = anggota diterima program itu. "Sah" = akun portal sah. Kolom "Sandi belum verifikasi" = akun email/sandi yang belum diverifikasi.

| Jalur | Tamu | Sandi belum verifikasi | Sah bukan anggota | Peserta | Menunggu | Tentor | Fasilitator | Admin |
|---|---|---|---|---|---|---|---|---|
| `keanggotaan/{uid}` | - | milik sendiri | milik sendiri | milik sendiri | milik sendiri | milik sendiri | milik sendiri | R |
| `program` | - | - | R (terbit/selesai) | sama | sama | sama | sama | R semua; tulis F |
| `pendaftar` | - | - | milik sendiri | milik sendiri | milik sendiri | milik sendiri | milik sendiri | R; W `catatanAdmin` |
| `catatanInternal` | - | - | - | - | - | - | - | R, W |
| `slot` | - | - | R | R | R | R | R | R |
| `pertemuan` | - | - | R | R | R | R | R; W `linkRekaman`/`catatan` slot sendiri | R; W `judul`/`catatan`/`linkRekaman` |
| `meet` | - | - | - | R | - | R | R; W slot sendiri | R, W |
| `materi` | - | - | R | R | R | R; W slot sendiri | R | R, W |
| `absen`, `skor` | - | - | R (limit ≤ 300) | R | R | R | R | R; tulis F |
| `koreksi` | - | - | milik sendiri | milik sendiri | milik sendiri | milik sendiri | milik sendiri | R |
| `abstrak` | - | - | - | milik sendiri | - | slot sendiri | slot sendiri | R |
| `rahasia`, `coba` | - | - | - | - | - | - | - | - |
| `bank_soal` | - | - | - | - | - | milik sendiri (buat/ubah) | - | R, W |
| `ujian/*/soal`, `stimulus` | - | - | - | - | - | - | - | R, W (tidak berubah) |
| Storage `foto/**` | - | - | - | - | - | - | - | - (hanya server) |

Matriks ini menghasilkan tes rules (`functions/test/rules-bimbel-matriks.test.mjs`). Perubahan matriks = amandemen.

## 7. Rules

Rules ditulis di `firestore.rules` dan `storage.rules`; bagian ini menetapkan perilaku wajibnya.

1. `portalSah()` = `request.auth != null && request.auth.token.email_verified == true` (tanpa pencarian dokumen; Google dan sandi terverifikasi lolos, anonim dan sandi belum terverifikasi tidak). Semua BACA konten program (pertemuan, slot, materi, absen, skor, abstrak, koreksi, meet) dan Storage `materi` memakai `portalSah()`. `masuk()` lama tetap untuk profil, `keanggotaan` sendiri, dan rules lama. `pendaftar` sendiri dan `koreksi` sendiri memakai `portalSah()` (mengikuti matriks bagian 6, A-41). Cabang tulis staf (fasilitator di `pertemuan`/`meet`, tentor di `materi`/`bank_soal` dan Storage `materi`/`bank`) dan baca `meet` juga wajib `portalSah()`; cabang admin hanya `admin()` (perilaku lama; admin dipercaya).
2. `keanggotaan/{uid}`: baca `masuk() && (request.auth.uid == uid || admin())`. Wajib memakai variabel path, bukan `resource.data.uid`: listener yang ditolak karena dokumen belum ada tidak pulih saat server membuatnya. Tulis `false`.
3. `program/{pid}`: baca `admin() || (portalSah() && resource.data.status in ['terbit','selesai'])`; tulis `false` (semua lewat `kelolaProgram`, `daftarProgram`, `kelolaPendaftar`). Aturan `jadwal` lama DIHAPUS.
4. `pendaftar/{uid}`: baca pemilik atau admin; admin hanya boleh mengubah `catatanAdmin` dan `diperbarui` (`catatanAdmin` ≤ 500).
5. Pembantu: `dokKeanggotaan()`, `dokProgram(pid)`, `dokSlot(pid, pertemuanId)` (id slot dari `pertemuanId.split('_')`), `anggotaDiterima(pid)`, `programBerjalan(pid)` (program aktif menurut bagian 1), `tentorSlot`, `fasilitatorSlot` (uid ada di `tentorUid`/`fasilitatorUid`), `hostMeet(v)`, `hostRekaman(v)`, `tautanHttps(v, maks)`, `bukanTautanRapat(v)`.
6. `pertemuan/{id}`: baca `portalSah()`. `create` dan `delete` `false`. `update`: admin untuk `judul, catatan, linkRekaman, diperbarui, diperbaruiOleh`; fasilitator slot (program berjalan) untuk `catatan, linkRekaman, diperbarui, diperbaruiOleh` dengan `diperbaruiOleh == uid`; `diperbarui == request.time`; `linkRekaman` kosong atau `hostRekaman`; `catatan` ≤ 1000 dan `bukanTautanRapat`. `mulai`, `selesai`, `absen*`, `bukaKe` tidak bisa diubah klien. `diperbarui == request.time` dan `diperbaruiOleh == uid` wajib untuk SEMUA penulis klien, termasuk admin; validator isi (`linkRekaman`, `catatan`, `judul` ≤ 120) berlaku juga untuk admin (A-42).
7. `meet/{pertemuanId}`: baca admin atau `anggotaDiterima(pid)` (`list` dengan `limit ≤ 100`); tulis oleh admin atau fasilitator slot (program berjalan), kolom hanya `tautan, diperbarui, diperbaruiOleh`, `hostMeet`, `exists(pertemuan)` dan id berpola (juga untuk admin). `delete` mengikuti hak tulis (admin, atau fasilitator slot saat program berjalan).
8. `materi/{materiId}`: baca `portalSah()` (`list` `limit ≤ 100`, query wajib `where pertemuanId ==`); buat oleh admin atau tentor slot dari `request.resource.data.pertemuanId` (program berjalan, `penulisUid == uid`, id cocok `{pertemuanId}_{n}` n 1..20); `materiValid`: kolom diizinkan, panjang sesuai bagian 3, `jenis` sah, `tautan` https tanpa kredensial, `berkas` dengan `path` `materi/{pid}/{pertemuanId}/{id}.{ekstensi}`, `catatan` ≤ 5000 dan `bukanTautanRapat`, pertemuan ada. Ubah/hapus oleh admin atau (penulis DAN `tentorSlot` DAN `programBerjalan`), hanya kolom isi. Tambahan (A-43): `penulisUid == uid`, id berpola, `exists(pertemuan)`, `dibuat`/`diperbarui == request.time` berlaku juga untuk admin (admin tidak diwajibkan `programBerjalan`); kolom wajib per jenis (`tautan`: `url` https tak kosong; `catatan`: `teks` tak kosong; `berkas`: `path`, `nama`, `ukuran` bilangan bulat 0..20 MiB); `path` pada jenis apa pun berpola `materi/{pid}/{pertemuanId}/{id}.{ekstensi}` dengan ekstensi `[a-z0-9]{1,8}`; `list` wajib `limit ≤ 100` dan `where pertemuanId ==` untuk SEMUA akun termasuk admin.
9. `absen/{id}`, `skor/{uid}`: `get` untuk `portalSah()`; `list` untuk admin atau `portalSah()` dengan `request.query.limit <= 300`; tulis `false`. Uji: list tanpa `limit` ditolak.
10. `koreksi/{id}`: baca admin atau `resource.data.uid == uid` (`limit ≤ 300`); tulis `false`.
11. `abstrak/{id}`: baca pemilik (`resource.data.uid == uid`), admin, atau staf slot dari `resource.data.pertemuanId`; tulis `false`.
12. `bank_soal/{id}`: baca admin atau `penulisUid == uid`. `create`: admin, atau tentor aktif (`keanggotaan.peran == 'tentor'`, `diterima`, program berjalan) dengan `penulisUid == uid`, `programId == keanggotaan.programId`, `mapel in keanggotaan.mapel`, status `draf|diajukan`, kolom diizinkan, isi valid. `update`: penulis saat status `draf|perlu_revisi` menjadi `draf|diajukan` DAN keanggotaan tentor `diterima` DAN `mapel`/`programId` tidak berubah, hanya kolom isi; admin bebas. `delete`: penulis saat `draf|perlu_revisi`, atau admin. Tambahan (A-45): `update` dan `delete` oleh penulis mewajibkan `tentorAktif()` (keanggotaan tentor `diterima` DAN program berjalan; program selesai membekukan tentor); baca soal sendiri memakai `portalSah()`. `create` tentor hanya boleh kunci `mapel, programId, penulisUid, penulisNama, tipe, teks, opsi, pernyataan, labelBs, kunci, pembahasan, stimulus, kelompok, tingkat, status, dibuat, diperbarui` (wajib: `mapel, programId, penulisUid, tipe, teks, kunci, status, dibuat, diperbarui`); `catatanAdmin`, `ditinjauOleh`, `ditinjauPada`, `dipakaiDi` TIDAK boleh dikirim tentor (klien membuangnya). `update` tentor hanya kunci isi. Batas isi mengikuti `skema.ts`: `teks` 1..5000, `opsi` dan `pernyataan` ≤ 20 butir, `labelBs` ≤ 2, `pembahasan` ≤ 5000, `stimulus` `{judul ≤ 200, teks ≤ 5000}` atau null, `kelompok` ≤ 100, `tingkat` ≤ 50, `penulisNama` ≤ 100, kunci menurut tipe (`pg` teks, `pgk` larik, `bs` dan `isian` peta). Admin bebas (tanpa validasi isi).
13. `slot/{id}`: baca `portalSah()`, tulis `false`. `catatanInternal/{uid}`: baca/tulis admin, kolom `uid, teks, diperbarui` saja, `teks` ≤ 2000. `koreksi`, `abstrak`, `absen`, `skor`: lihat di atas.
14. Rule collection-group `pendaftar` dipertahankan (milik sendiri, `portalSah()`) dan ditambah izin admin. Tidak ada rule collection-group lain.
15. Subcollection tidak memeriksa status program induk (id program otomatis dan tidak bisa ditebak; `salin` tidak menerima id dari klien); disengaja.
16. Urutkan cek murah dulu; semua rule baru ≤ 5 pencarian dokumen per permintaan.
18. Query non-admin pada `program` wajib `where status in ['terbit','selesai']` (atau `==`). `keanggotaan` hanya `get` (list hanya admin). `abstrak`: staf slot memfilter satu `pertemuanId ==`, pemilik memfilter `uid ==`; nilai `in` yang memuat id di luar hak ditolak.
17. Pembatasan tautan ada di TIGA tempat (rules, TS, Dart) dan harus lolos vektor yang sama (bagian 13). Bila berbeda, rules yang menang; TS dan Dart harus sama atau lebih ketat. Rules meniru semantik `skema.ts` persis; bila `skema.ts` berubah, rules diubah serentak.

Storage: bagian 4.15. Yang tidak bisa dipaksa rules: tipe berkas sebenarnya, dimensi gambar, EXIF, jumlah berkas, kebenaran metadata `pemilik`, pencabutan URL bertoken yang sudah terbit. Foto tidak lewat rules sama sekali: tidak ada aturan yang cocok `foto/**`, jadi ditolak.

## 8. Fungsi

Semua `onCall`, region `asia-southeast2`, `wajibMasuk`, `wajibTerverifikasi` (kecuali `waktuServer`). Galat `HttpsError(kode, pesan)` berbahasa Indonesia pendek; pesan ikut kontrak (tes mencocokkannya). Fungsi dengan banyak tindakan menerima `aksi` (preseden `aturPengerjaan`). Waktu dalam milidetik. Transaksi yang dibatalkan Firestore dipetakan ke `aborted` ("Server sedang sibuk. Coba lagi."). Daftar masukan bebas duplikat ("Daftar memuat duplikat."). Jam hanya dari server: payload `sekarang`/`waktuMs` diabaikan. Pengirim aksi (`kirim.ts`) hanya menjalankan `wajibMasuk` dan `wajibTerverifikasi`; SETIAP pengendali khusus admin atau staf WAJIB memanggil `wajibAdmin`/pemeriksaan perannya sendiri, dan tiap aksi punya tes bahwa non-admin ditolak (A-54). Daftar aksi: sumber tunggal `AKSI` di `skema.ts`. `ALREADY_EXISTS` Firestore dipetakan ke `already-exists` ("Data sudah ada."); transaksi `absen` memetakannya ke `sudahAbsen` sendiri.

Bersama (`functions/src/akses.ts`): `wajibMasuk`, `wajibAdmin(uid)`, `idDokumen(v, nama)` ketat, pembungkus transaksi. Modul murni (jam disuntik lewat parameter `sekarang`) di `functions/src/bimbel/`: `skema` (juga memuat pembantu tautan, tanggal WIB, hitung karakter, dan `namaTampil`), `peran`, `struktur`, `jadwal`, `kesiapan`, `kodeJendela` (kode QR; bukan `kodeabsen`, karena sistem berkas tanpa beda huruf besar-kecil membenturkannya dengan callable `kodeAbsen.ts`), `batasCoba`, `poin`, `berkasFoto` (pembantu foto murni; callable `ambilFoto` ada di `foto.ts`), `kaskade` (registri), dan perluasan `pendaftaran.ts`.

### 8.0 Konfigurasi runtime per fungsi

| Fungsi | timeout | memori | cpu | concurrency | maxInstances | minInstances |
|---|---|---|---|---|---|---|
| `kelolaProgram` | 300 | 512MiB | 1 | 20 | 10 | 0 |
| `hapusProgram` | 540 | 512MiB | bawaan | 1 | 3 | 0 |
| `kelolaPendaftar` | 300 | 512MiB | 1 | 20 | 10 | 0 |
| `kelolaPresensi` | 60 | 256MiB | 1 | 20 | 20 | 0 |
| `hitungUlangSkor` | 300 | 512MiB | bawaan | 1 | 3 | 0 |
| `kodeAbsen` | 30 | 256MiB | 1 | 40 | 10 | 0 |
| `absen` | 30 | 512MiB | 1 | 40 | 20 | `defineInt('MIN_ABSEN')` bawaan 0 |
| `kelolaAbstrak` | 60 | 256MiB | 1 | 40 | 10 | 0 |
| `kelolaBankSoal` | 300 | 512MiB | 1 | 10 | 5 | 0 |
| `ambilFoto` | 60 | 512MiB | 1 | 20 | 10 | 0 |
| `keluarProgram` | 120 | 512MiB | 1 | 10 | 5 | 0 |
| `waktuServer` | 10 | 256MiB | 1 | 80 | 10 | 0 |
| `daftarProgram` | 60 | 512MiB | 1 | 20 | 10 | 0 |
| `batalDaftarProgram` | 60 | 256MiB | 1 | 40 | 10 | 0 |
| `retensi` (terjadwal) | 540 | 512MiB | bawaan | - | 1 | - |

`cpu: 1` wajib bila concurrency > 1 (firebase-functions menolak cpu pecahan dengan concurrency lebih dari 1; A-53). Belum diverifikasi lewat deploy: bila CLI menolak, turunkan concurrency fungsi itu ke 1 dan catat. `MIN_ABSEN` adalah `defineInt('MIN_ABSEN', {default: 0})`; emulator berhenti menunggu input tanpa nilai, jadi `functions/.env.demo-kertas-kosong` (`MIN_ABSEN=0`) ikut dilacak; deploy produksi memakai bawaan 0 kecuali `functions/.env.<project>` menimpa.

`minInstances` bersifat waktu-deploy: panduan rilis menyetel `MIN_ABSEN=1` sebelum program berjalan dan 0 setelah selesai. Modul berat (`ujian`, `kaskade`, `banksoal`) diimpor malas di dalam pengendali yang butuh. Kriteria uji Desember: 150 peserta memindai dalam 60 detik, p95 < 5 detik, tanpa 429.

### 8.1 `daftarProgram` (berubah)

Masukan `{programId, peran?='peserta', data, foto?: {tipe, base64}}`. Seminar hanya peserta dan tanpa foto. Program harus `terbit` ("Program tidak ditemukan."). Syarat: profil ada; `data.setuju.versi == VERSI_KEBIJAKAN` ("Setujui kebijakan privasi terbaru lebih dulu."); peserta < 18 tahun (dihitung server dari `tanggalLahir` pada hari panggilan) wajib `wali{nama,noHp,hubungan}` dan `setuju.waliRekaman`/`waliFoto` true ("Persetujuan orang tua atau wali wajib untuk peserta di bawah 18 tahun."); jawaban `tambahan` divalidasi terhadap `pendaftaran.{peran}.pertanyaan` (id tak dikenal ditolak). Periode dibaca lewat `konfigPeran` dan diperiksa ulang di dalam transaksi.

Foto (bimbel): wajib saat pendaftaran pertama (opsional saat ubah bila foto sudah ada). Server memeriksa ukuran decode ≤ 1,5 MB, tipe, dan 12 byte pertama cocok tanda tangan JPEG/PNG/WebP; bila tidak, ditolak ("Foto formal tidak valid."). Server menulis ke `foto/{pid}/{uid}/formal` dengan Admin SDK SEBELUM transaksi; bila transaksi gagal dan belum ada `pendaftar`, foto dihapus kembali.

Transaksi membaca program, `pendaftar/{uid}`, `keanggotaan/{uid}` dan, bila kunci menunjuk program lain, program itu; keputusan kunci lewat `putusanKunci` (`buat`/`timpa`/`sama`/`tolak`). Kuota diperiksa terhadap penghitung peran (menghitung `menunggu`+`diterima`). Status awal: `diterima` hanya untuk peserta dengan `seleksi` otomatis, selain itu `menunggu`. Menulis `pendaftar`, `keanggotaan` (`tx.create` untuk `buat`, `tx.set` untuk `timpa`, tanpa tulis untuk `sama`), penghitung, dan menggabungkan subset aman ke profil (`nama, noHp, alamat, kota` dan bidang lama peserta). Idempoten: kirim ulang = ubah data (selama bukan `ditolak`). Urutan pemeriksaan galat: id, program, periode, persetujuan, data, foto, kuota, kunci.
Keluaran `{status}`. Galat: "Program tidak ditemukan.", "Pendaftaran {peran} belum dibuka.", "Pendaftaran {peran} sudah ditutup.", "Kuota pendaftaran sudah penuh.", "Kamu masih terdaftar di program lain: {judul}.", "Pendaftaranmu di program ini tidak diterima.", "Kamu sudah mendaftar sebagai {peran} di program ini.", "Foto formal belum diunggah.", "Foto formal tidak valid.", "Surat motivasi minimal 100 karakter.", "Setujui kebijakan privasi terbaru lebih dulu.", "Persetujuan orang tua atau wali wajib untuk peserta di bawah 18 tahun.". Tanda tangan `periksaPendaftaran(jenis, masukan, sekarang)` yang lama dipertahankan untuk seminar dan jalur peserta; validasi peran baru ada di `periksaPendaftaranPeran`.

### 8.2 `batalDaftarProgram` dan `keluarProgram`

`batalDaftarProgram` (pemilik, `wajibTerverifikasi`): bimbel: status `menunggu` boleh batal kapan saja selama program aktif; peserta `otomatis` hanya selama periode buka. Seminar: semantik lama. Menghapus `pendaftar`, menyesuaikan penghitung, menghapus `keanggotaan` (bila menunjuk program ini) dan foto. Galat: "Kamu belum terdaftar di program ini.", "Pendaftaran ini sudah diputuskan panitia. Hubungi panitia untuk membatalkan."

`keluarProgram` `{programId}` (pemilik semua peran; boleh walau `diterima`; tidak menghapus akun): menjalankan kaskade per-uid (registri 8.10) untuk dirinya: `pendaftar`, `keanggotaan`, `skor`, `absen`, `abstrak`, `koreksi`, `catatanInternal`, `coba`, foto, keluar dari `slot`, penghitung. Idempoten. Keluaran `{keluar: true}`.

### 8.3 `kelolaProgram` (baru, admin)

- `simpan` `{programId?, jenis?, perubahan, diperbaruiMs?}`: buat (tanpa `programId`; id otomatis) atau ubah. `perubahan` = peta kunci tingkat atas; kunci yang ada menggantikan nilainya SELURUHNYA (larik diganti utuh), kunci absen tidak diubah; waktu = milidetik int atau null; tanggal fase teks. `diperbaruiMs` (token konkurensi): bila tidak sama dengan `program.diperbarui` sekarang → "Data sudah diubah orang lain. Muat ulang." Divalidasi `periksaProgram`: judul; setiap `tutup > buka`; struktur lewat `periksaStruktur`; rentang `poin`; kuota 1..300; `uji` hanya saat dibuat; `berakhir` ≥ batas bagian 3 ("Tanggal berakhir harus minimal {tanggal}."). Perubahan `fase` tanpa `berakhir` baru menghitung ulang `berakhir` bila masih sama dengan bawaan lama, atau mengembalikan peringatan. Transisi: `draf→terbit` butuh `kesiapan.blokir` kosong (bimbel); `terbit→draf` hanya bila semua penghitung 0 (bimbel); `selesai` final dan butuh `konfirmasi == judul` dan (bukan `uji`) sekarang ≥ akhir fase terakhir ("Program belum melewati fase terakhir. Ubah tanggal berakhir bila ingin menutup lebih awal."); `selesai` TIDAK menghapus `keanggotaan`. Setelah `pertemuanDibuat`, struktur hanya boleh bertambah, kecuali kelas/mapel/fase yang semua pertemuannya "kosong" (bagian 4.6). Perubahan `tampilNama` mengembalikan `perluHitungUlang: true`. Menulis dengan `tx.update` eksplisit supaya penghitung tidak tertimpa. Nilai awal per jenis meniru `buatProgram` ditambah 7 mapel UTBK. Keluaran `{programId, peringatan[], perluHitungUlang?}`. Galat: "Tutup harus setelah buka.", "Program yang sudah selesai tidak bisa diubah.", "Program sedang dihapus.", "Kelas {k} tidak bisa dihapus karena sudah punya data."
- `salin` `{sumberId, judul, mulaiFase1Baru: 'YYYY-MM-DD', salinJadwal?=true, uji?=false}`: id baru dibuat server. Menyalin jenis, deskripsi, kelas, mapel, fase, konfigurasi pendaftaran SEMUA peran (termasuk bidang peserta tingkat atas), `poin`, `tampilNama`, `panduan`; semua tanggal (`fase`, `buka/tutup` semua peran, `berakhir`, jadwal) digeser sebesar selisih hari antara `fase[0].mulai` sumber dan `mulaiFase1Baru` (jam tetap, hari ikut bergeser); status `draf`; penghitung 0; tanpa orang, materi, tautan, absen; membuat ulang slot dan pertemuan. Boleh dari program `uji`. Keluaran `{programId}`.
- `pratinjauHapus` `{programId}`: hanya baca. Mengembalikan hitungan yang akan terhapus (pendaftar, keanggotaan, foto, materi, absen) dan daftar tryout yang merujuk program (`{ujianId, judul, jumlahSoal}`) serta jumlah butir bank soal berkaitan.
- `buatPertemuan` `{programId}`: sinkronisasi idempoten slot dan pertemuan dari `rencanaPertemuan`; menghapus yatim yang "kosong", melaporkan yang tidak; mengisi `pertemuanDibuat`. Keluaran `{dibuat, ada, peringatan[]}`.
- `aturJadwal` `{programId, pertemuan:[{id, mulaiMs|null, selesaiMs|null, judul?}]}` (≤ 100): tiap item di dalam rentang fase (bagian 3), `selesai > mulai`, durasi 15 menit..6 jam; `null` pada keduanya mengosongkan jadwal. Lalu `cariTumpangTindih` (kelas yang sama, atau orang yang sama termasuk fasilitator satu mapel di dua kelas). Peringatan TIDAK pernah memblokir. Keluaran `{diterapkan, peringatan:[{jenis:'kelas'|'orang', ids:[a,b], uid?}]}`. Galat: "Waktu di luar rentang {nama fase}.", "Jam selesai harus setelah jam mulai."
- `kesiapan` `{programId}`: hanya baca, mengembalikan `{tahap, blokir[], peringatan[]}`; tiap butir `{kode, pesan, langkah}` (langkah = nama langkah editor untuk tombol "perbaiki"). Gerbang `terbit` (blokir): ≥ 1 kelas, ≥ 1 mapel, fase sah dan berurutan, `berakhir` sah, `pertemuanDibuat`. Gerbang `bukaPendaftaran` (peringatan): tiap peran punya `buka`/`tutup`, `panduan` terisi, kuota. Gerbang `mulaiKelas` (peringatan): slot tanpa tentor atau fasilitator, pertemuan fase 1 belum berjadwal (`mulai` dan `selesai` keduanya terisi) atau tanpa Meet, peserta diterima tanpa kelas, pendaftar `menunggu` menumpuk (lebih dari 10 untuk semua peran). `tahap` = gerbang pertama yang masih punya butir (`terbit`, lalu `bukaPendaftaran`, selain itu `mulaiKelas`); `peringatan` = gabungan `bukaPendaftaran` lalu `mulaiKelas`. Kuota staf null dihitung tidak sah di gerbang `bukaPendaftaran`. Program seminar mengembalikan hasil kosong. Perubahan tanggal fase yang membuat pertemuan terjadwal jatuh di luar rentang baru menghasilkan `peringatan` pada `simpan` (jadwal tidak diubah otomatis).
- `isiDataUji` `{programId, jumlah?}`: hanya program `uji`; membuat pendaftar, keanggotaan (uid `uji-{pid}-{n}`; akun Auth TIDAK dibuat), dan skor palsu. Keluaran `{dibuat}`.
- `turunkanRekaman` `{programId, pertemuanId?}`: mengosongkan `linkRekaman` (satu pertemuan atau seluruh program). Keluaran `{diturunkan}`.

### 8.4 `hapusProgram` (baru, admin)

`{programId, konfirmasi, hapusUjianIds?: string[]}`: `konfirmasi` harus sama dengan judul. Layak bila `uji == true` ATAU (`dataDihapus` terisi DAN status `selesai` atau `dihapus`) ATAU (status `draf` tanpa pendaftar: ketiga penghitung 0 dan tidak ada dokumen pendaftar atau keanggotaan; A-78). Menandai `dihapus` dulu (pemulihan bila timeout; memanggil ulang melanjutkan), lalu menghapus Storage (`foto/{pid}/`, `materi/{pid}/`), `keanggotaan` ber-`programId` ini, lalu `recursiveDelete`. Tryout yang merujuk program: HANYA yang id-nya ada di `hapusUjianIds` dihapus (beserta soal, stimulus, `sesi`, `pengerjaan`, `soal/{ujianId}/`); sisanya `ujian.programId` dikosongkan. Butir `bank_soal` ber-`programId` ini: yang berstatus `draf`/`perlu_revisi` dihapus; `diajukan`/`disetujui`/`dipakaiDi` dipertahankan dengan `programId` dikosongkan. Tidak menghapus akun Auth. Keluaran `{dihapus: true, dilepas:[ujianId], anggota:[uid]}`.

### 8.5 `kelolaPendaftar` (baru, admin)

- `putuskan` `{programId, keputusan:[{uid, status, kelas?}]}` (≤ 300; satu transaksi per uid, ±10 serentak). Terima: set status dan kelas (harus ada di `program.kelas` atau null); dari `ditolak` mengulang pengambilan kunci dan memeriksa kuota ("Kuota penuh; naikkan kuota dulu."); membangun ulang `skor` dengan `bangunSkorUntuk(uid)` bila ada `absen`. Tolak: hapus `keanggotaan` (bila menunjuk program ini), keluarkan dari larik slot (staf) dan hitung ulang `keanggotaan.mapel` semua yang terkena, hapus `skor` peserta; `absen`, materi, rekaman tetap. `diterima → menunggu` untuk staf juga mengeluarkan dari slot (invarian 13). Penghitung kuota: ke `ditolak` −1, kembali dari `ditolak` +1. Mengubah kelas juga mengubah `skor.kelas`. Idempoten (keadaan mutlak). Keluaran `{hasil:[{uid, ok, galat?, peringatan?}]}`. Galat: "Pendaftar tidak ditemukan.", "Orang ini sudah terdaftar di program lain.", "Kelas tidak dikenal."
- `bagiKelas` `{programId}`: membaca semua pendaftar program dan menyaring di memori (tanpa indeks komposit): peserta diterima tanpa kelas dibagi seimbang menurut urutan pendaftaran. Keluaran `{dibagi}`.
- `hapus` `{programId, uid}`: menjalankan kaskade per-uid (registri 8.10) untuk orang itu. Idempoten.
- `aturSlot` `{programId, slot:[{slotId, tentor:[uid], fasilitator:[uid]}]}` (1..40, semua-atau-tidak; uid tidak boleh duplikat di satu slot): setiap uid harus punya `pendaftar` dengan peran cocok dan status `diterima`. Satu transaksi: menulis slot (larik dan `*Uid`) dan menghitung ulang `keanggotaan.mapel`. Peringatan lunak: tentor memegang lebih dari satu slot, fasilitator memegang lebih dari satu mapel, slot tanpa tentor. Keluaran `{diperbarui, peringatan[]}`.

### 8.6 Presensi

`kelolaPresensi`, pemanggil fasilitator slot atau admin kecuali dinyatakan lain; program aktif; pertemuan terjadwal. Aksi yang memodifikasi absen (`manual`, `bonus`, `hapusHadir`) membaca `keanggotaan/{uid}` target DI DALAM transaksi dan memeriksa ulang `status`, `peran`, `kelas`.

- `buka` `{programId, pertemuanId, rotasi?}`: jendela fasilitator [`mulai−60 mnt`, `selesai+180 mnt`], admin bebas. Satu transaksi yang membaca `pertemuan` dan `rahasia/kunci`: bila sudah terbuka dan belum kedaluwarsa dan bukan `rotasi`, mengembalikan keadaan sekarang tanpa memutar rahasia (aman klik ganda); selain itu membuat rahasia `crypto.randomBytes(32)` baru, `bukaKe += 1`, snapshot `periodeDetik = poin.kodeDetik`, `absenDibuka=true`, `absenSampai = sekarang + poin.absenMenit`. Keluaran `{absenDibuka, absenSampaiMs, bukaKe}`. Galat: "Hanya fasilitator kelas ini yang bisa membuka absensi.", "Jadwal pertemuan belum diatur admin.", "Absensi baru bisa dibuka 60 menit sebelum kelas."
- `tutup` `{programId, pertemuanId}`: `absenDibuka=false`, `absenSampai=sekarang`. Keluaran `{ditutup: true}`.
- `bonus` `{programId, pertemuanId, daftar:[{uid, bonus}]}` (≤ 100, potongan 20 per transaksi; jendela manual): `bonus` bilangan bulat 0..`bonusMaks`, nilai MUTLAK; peserta harus sudah punya `absen` pertemuan itu; selisih dihitung dari `poinBonus` sekarang sehingga idempoten; memperbarui `absen` dan `skor`. Tanpa catatan teks. Galat: "Bonus harus bilangan bulat 0 sampai {maks}.", "Peserta ini belum absen di pertemuan ini."
- `manual` `{programId, pertemuanId, uid}`: mencatat hadir untuk peserta program (diterima dan berkelas; jendela manual: tidak sebelum `mulai`); sama dengan `absen` tetapi `manual: true`, `manualOlehUid`, `manualPada`; idempoten. Keluaran `{status, poin}`.
- `hapusHadir` `{programId, pertemuanId, uid}` (jendela manual): menghapus `absen` dan mengembalikan poin dasar dan bonus ke `skor`. Idempoten.
- `cariPeserta` `{programId, kueri}` (≥ 2 karakter): sumber `keanggotaan where programId == pid` disaring server ke peserta diterima berkelas; pencocokan awalan pada NAMA TAMPIL (bukan nama lengkap); mengembalikan ≤ 20 `{uid, nama (tampil), kelas}`.
- `koreksi` (admin) `{programId, uid, delta, alasan, idKoreksi}`: `delta` bilangan bulat tak nol ±1000, `alasan` 3..200 karakter, hasil ≥ 0 saat koreksi; `tx.create` `koreksi/{idKoreksi}` lalu ubah `skor`; kunci sama = `{sudah:true}`.
- `resetCoba` (admin) `{programId, pertemuanId, uid?}`: menghapus kunci percobaan.

`hitungUlangSkor` (admin) `{programId, setelahUid?}`: berhalaman 40 uid per panggilan; per peserta diterima, satu transaksi memanggil `bangunSkorUntuk(uid)` (baca `absen where uid`, koreksi, abstrak diterima, `keanggotaan`; tulis total dan nama tampil); menghapus `skor` yang uid-nya bukan peserta diterima. Keluaran `{diperiksa, diperbaiki, lanjut: uid|null}`; UI mengulang sampai `lanjut` null.

`kodeAbsen` `{programId, pertemuanId}` (fasilitator slot atau admin; absen harus terbuka): mengembalikan `{sekarangMs, periodeDetik, bukaKe, absenSampaiMs, daftar:[{mulaiMs, berlakuSampaiMs, token, kode}]}` untuk jendela sekarang dan 5 berikutnya, memakai `periodeDetik` snapshot. Tanpa penulisan. Layar QR membandingkan `bukaKe` dengan `pertemuan.bukaKe` dan memuat ulang bila beda; berhenti menampilkan QR bila `absenSampaiMs` lewat.

`absen` `{programId, pertemuanId, token? | kode?}` (peserta; admin hanya di program `uji`): urutan pemeriksaan (1) login terverifikasi, (2) id dan bentuk kode (bagian 3), (3) program aktif, (4) pemanggil: admin hanya bila `program.uji` (kelasAsal = kelas pertemuan, tidak lintas, tetap mendapat poin), selain itu `keanggotaan.programId == pid`, `peran == 'peserta'`, `status == 'diterima'`, `kelas != null`; semua DIPERIKSA SEBELUM kode sehingga orang luar tidak mendapat petunjuk, (5) absen terbuka dan sekarang < `absenSampai`. Lalu SATU transaksi: baca `pertemuan` (periksa ulang buka dan `bukaKe`), `rahasia/kunci`, `coba/{uid}`, `keanggotaan/{uid}` (periksa ulang status/peran/kelas; `kelas` untuk `kelasAsal` dan `skor.kelas` diambil dari bacaan ini), `absen/{pertemuanId}_{uid}`, `skor/{uid}`. Bila `coba` terkunci atau `totalTebakan >= 15` → ditolak (`terlaluBanyak`). Periksa kode (jendela sekarang dan sebelumnya, `timingSafeEqual`, murni di dalam transaksi). Token salah → tolak `kodeTidakValid` tanpa menghitung. Kode 6 digit salah → TULIS `coba` (`gagalBeruntun`+1, `totalTebakan`+1, kunci bila 5, `jumlahKunci`) lalu transaksi selesai dan galat dilempar SETELAH commit. Benar: bila `absen` sudah ada kembalikan `sudahAbsen` tanpa tulis; selain itu `tx.create(absen)` (`poinDasar = hadir + (lintas ? lintasKelas : 0)`, `lintas = kelasPeserta != kelasPertemuan`), perbarui `skor` (buat bila belum ada, `nama` tampil), reset `coba`. Keluaran `{status:'berhasil'|'sudahAbsen', poin, lintas, totalPoin, peringkat, waktuMs, sekarangMs}`; `peringkat` dihitung server dengan `count()` Admin SDK atas `skor` dengan `poin` lebih besar. Galat memakai `details.alasan`: `programTidakAktif`, `bukanAnggota`, `bukanPeserta`, `belumDapatKelas`, `absenTutup`, `terlaluBanyak`, `terkunci`, `kodeTidakValid`. Pesan: "Hanya peserta program ini yang bisa absen.", "Kelasmu belum ditentukan panitia.", "Absensi belum dibuka atau sudah ditutup.", "Kode tidak valid atau sudah kedaluwarsa.", "Terlalu banyak percobaan. Coba lagi dalam {n} menit." (kunci sementara, `alasan: terkunci` dengan `sisaDetik`) atau "Terlalu banyak percobaan. Minta fasilitator membuka ulang absensi." (menetap, `alasan: terlaluBanyak`; `terlaluBanyak` didahulukan atas `terkunci`). Absen yang berhasil mereset semua penghitung `coba`. Tidak ada penulisan ke dokumen bersama (hanya `absen`, `skor`, `coba` milik pengguna itu).

### 8.7 `kelolaAbstrak`

- `kirim` (peserta) `{programId, pertemuanId, teks, tautan?}`: pertemuan kelas sendiri, sudah selesai, `linkRekaman` terisi, belum ada `absen`, dalam `poin.abstrakHari` hari sejak `selesai`; `teks` 100..1500; `tautan` lolos `tautanHttps`; satu dokumen per (pertemuan, uid), boleh diubah selama belum `diterima`. Keluaran `{status}`.
- `tinjau` (fasilitator slot atau admin) `{programId, pertemuanId, uid, status, catatan?}`: membaca `keanggotaan` target di dalam transaksi; `diterima` memberi `poin.abstrak` lewat transaksi `skor` (`skor.abstrak`); mengubah dari `diterima` ke `ditolak` mengembalikan poin. Keluaran `{poin}`.

### 8.8 `kelolaBankSoal` (admin)

`salinKeTryout` `{ujianId, subtesId, soalIds[≤100]}`: semua butir harus `disetujui`; validasi bentuk dan kunci mengikuti semantik `penilaian.ts`; satu transaksi membuat `ujian/{ujianId}/soal/b-{bankId}` dengan `tx.create` (butir yang sudah ada dilewati; keadaan "sudah disalin" ditentukan dari dokumen target, bukan dari `dipakaiDi`), stimulus dari `stimulus` (digabung per `kelompok`), menambah `dipakaiDi` (petunjuk tampilan), dan menaikkan `ujian.jumlahSoal.{subtesId}` dengan `FieldValue.increment(n)` (jalur bertitik). Gambar `bank/{uid}/` pada teks soal disalin server (Admin SDK) ke `soal/{ujianId}/` dan URL ditulis ulang; butir yang gambarnya gagal disalin dilewati dengan pesan "Gambar harus diunggah ulang di editor tryout." Keluaran `{disalin, dilewati:[{id, alasan}]}`. Rincian pelaksanaan (A-71): kunci stimulus = `b-` + hash dari (subtesId, kelompok, judul, teks) sehingga bacaan berbeda tidak tertukar walau nama kelompok sama; butir tanpa kelompok mendapat stimulus sendiri bila punya bacaan; validasi butir mengikuti `Soal.periksa()` editor tryout (pg/pgk minimal 2 pilihan berteks, bs minimal 1 pernyataan dengan kunci boolean per pernyataan, isian numerik minimal satu angka sah); butir tak sah dilewati dengan alasan Indonesia pendek; hanya gambar Markdown `![](url)` dari bucket sendiri jalur `bank/` yang disalin (host https lain dibiarkan, tautan bukan https membuat butir dilewati, berkas bucket sendiri di luar `bank/` tidak pernah disentuh, tipe dari byte awal, < 2 MiB, maksimal 20 gambar per butir); mapel butir tidak dicocokkan dengan subtes tujuan; `dipakaiDi` tidak ditambah bila sudah 500 entri.

### 8.9 Fungsi kecil dan terjadwal

- `ambilFoto` `{programId, uid?}` (pemilik untuk dirinya, admin untuk siapa pun): membaca `foto/{pid}/{uid}/formal` dengan Admin SDK dan mengembalikan `{tipe, base64}` (≤ 2 MB). Tidak ada URL bertoken. Galat: "Foto tidak ditemukan.", "Hanya admin atau pemilik yang boleh melihat foto."
- `waktuServer` `{}` → `{sekarangMs}`. Tidak butuh verifikasi email. Klien menghitung selisih jam dan semua logika UI waktu memakai `DateTime.now() + selisih`.
- `retensi` (`onSchedule` harian 03:00 WIB, region `asia-southeast2`): untuk setiap program bimbel bukan `uji` dengan `berakhir` terisi: (a) sekarang ≥ `berakhir` + 12 bulan dan `rekamanDiturunkan` kosong → kosongkan semua `linkRekaman`, set `rekamanDiturunkan`; (b) sekarang ≥ `berakhir` + 24 bulan dan `dataDihapus` kosong → hapus data peserta menurut registri 8.10 (pendaftar, catatanInternal, foto prefix program, keanggotaan, absen, skor, abstrak, koreksi, coba) dan set `dataDihapus`. Idempoten, jam disuntik di modul murni. Seminar tetap manual lewat `hapusPendaftarProgram`.

### 8.10 Registri penghapusan (satu sumber)

`KOLEKSI_DATA_PER_UID` di `skema.ts` memuat tiap tempat yang menyimpan data pribadi, dengan cara menjangkaunya: `pendaftar` (per program), `catatanInternal` (per program, dokumen berid uid), `keanggotaan`, `skor`, `absen` (`where uid`), `abstrak` (`where uid`), `koreksi` (`where uid`), `coba` (per pertemuan program, dokumen berid uid), `slot` (hapus uid dari larik), `materi.penulisUid` (diisi null; isi materi tetap), `pertemuan/meet.diperbaruiOleh` dan `koreksi.olehUid` (diisi null), `bank_soal` (draf/revisi dihapus; `diajukan`/`disetujui` dianonimkan: `penulisUid: null`, `penulisNama: ''`, `catatanAdmin` dikosongkan), foto (`foto/{pid}/{uid}/formal`), profil (`pengguna` salinan data pendaftaran). Registri yang sama dipakai oleh `kelolaPendaftar.hapus`, `keluarProgram`, `hapusPendaftarProgram`, `hapusAkunSaya`, `hapusProgram`, dan `retensi`. Tes generik `redteam: tidak ada jejak setelah hapus` mengisi data yang menyentuh SETIAP entri registri lalu menjalankan penghapusan dan memindai seluruh emulator mencari uid itu.

### 8.11 Perubahan fungsi lama

- `hapusPendaftarProgram` (admin): bimbel hanya bila program berakhir (bagian 1) dan `berakhir` terisi (galat jelas, bukan crash); menjalankan registri 8.10 untuk semua uid program seperti `retensi` butir (b): `pendaftar`, `catatanInternal`, foto, `keanggotaan` (bila menunjuk program ini), `skor`, `absen`, `abstrak`, `koreksi`, `coba`, dan salinan profil hanya untuk yang tidak terdaftar di program lain; TIDAK menyentuh `slot`, `materi`, `bank_soal`, dan kolom pertemuan; toleran `pengguna` hilang; mengatur ulang tiga penghitung; `dataDihapus` diisi setelah semuanya selesai (A-77). Seminar: semantik lama (hanya PII pendaftar, setelah `tutup`).
- `hapusAkunSaya`: urut mengikuti registri 8.10 (pendaftar dan keanggotaan lebih dulu supaya `aturSlot` tidak bisa memasukkan uid itu lagi; slot dikeluarkan per program dalam transaksi; program yang sudah hilang dilewati; seluruh program ditelusuri), lalu `sesi`, `pengguna`, akun Auth; setelah `deleteUser` memanggil `revokeRefreshTokens` bila perlu dan menyapu `foto/*` sekali lagi. Timeout 300 detik, aman diulang.
- `ujian.ts` (`mulaiSubtes` ~baris 207): pendaftar harus `diterima` dan `(peran ?? 'peserta') == 'peserta'`. Tetap membaca `pendaftar`, bukan `keanggotaan`.
- `wajibTerverifikasi` ditambahkan ke `batalDaftarProgram`, `kumpulkanSubtes`, `pembahasan`; `idValid`/`teksWajib` memakai `idDokumen`; `hitungSkor` menunggu semua janji BulkWriter.

### 8.12 Bentuk keluaran dan masukan tambahan (A-55, A-58)

`kelolaPresensi`: `bonus` → `{diperbarui: n}`; `hapusHadir` → `{dihapus: bool}`; `resetCoba` → `{direset: n}`; `koreksi` → `{poin, sudah?: true}`; `cariPeserta` → `{hasil:[{uid, nama, kelas}]}`. `kelolaPendaftar.hapus` → `{dihapus: true}`. `kelolaProgram.pratinjauHapus` → `{hitungan:{pendaftar, keanggotaan, foto, materi, absen}, tryout:[{ujianId, judul, jumlahSoal}], jumlahBankSoal}`. `kelolaProgram.kesiapan.tahap` salah satu `terbit`, `bukaPendaftaran`, `mulaiKelas`. `kelolaAbstrak.tinjau` hanya menerima `status` `diterima` atau `ditolak` (bukan `diajukan`). `kelolaProgram.simpan` menerima `kuota` null atau 0 (draf dan seminar lama); aturan 1..300 untuk bimbel ditegakkan pada dokumen program dan diulang oleh `periksaProgram` saat terbit.

## 9. Protokol kode QR

- Rahasia: 32 byte acak (hex) per pembukaan di `rahasia/kunci`, dengan `bukaKe` dan `periodeDetik`.
- Periode `P = periodeDetik` (snapshot saat `buka`, bawaan 60). Jendela `w = floor(nowMs / (P·1000))`.
- Kunci HMAC = 32 byte hasil decode hex `rahasia` (bukan teks hex). Token QR = `base64url(HMAC-SHA256(rahasia, "qr|pertemuanId|bukaKe|w")[0..12])` (16 karakter). Kode manual = `uint32BE(HMAC(rahasia, "kode|pertemuanId|bukaKe|w")[0..4]) mod 1.000.000`, diisi nol di kiri menjadi 6 digit.
- Server menerima `w` dan `w−1`: kode berlaku antara P dan 2P detik setelah terbit. Hanya jam server dipakai.
- URL QR: `{origin}/absen?p={programId}&s={pertemuanId}&k={token}`; tanpa `k` halaman meminta kode 6 digit.
- Batas percobaan: bagian 3 dan 8.6. Peluang menebak: dua kode sah dari sejuta, 15 tebakan per pembukaan ≈ 3×10⁻⁵ per peserta per pertemuan; penghitung dicadangkan atomik dalam transaksi `absen` sehingga tebakan paralel tidak melewati batas.
- Yang bisa dilakukan penyerang: meneruskan tangkapan layar atau membacakan kode secara langsung selama jendela masih sah (peserta yang hadir selalu bisa; diterima). Yang tidak bisa: meneruskan tangkapan layar setelah lebih dari 2P detik, memakai ulang token untuk pertemuan atau pembukaan lain, memalsukan token tanpa rahasia, menebak dalam praktik, absen dari luar program atau sebagai tentor/fasilitator.

## 10. Alur penting

- Pendaftaran: (1) pengguna melengkapi profil; (2) mengisi formulir dan menyetujui kebijakan terbaru (foto diperkecil di browser); (3) memanggil `daftarProgram` (foto ikut dalam panggilan); (4) admin meninjau (`putuskan`) dan, untuk staf, menempatkan (`aturSlot`); (5) dashboard membaca `keanggotaan`.
- Hari kelas: fasilitator `buka` → layar QR memanggil `kodeAbsen` dan memutar kode lokal → peserta `absen` → fasilitator memberi `bonus`, menambah/menghapus hadir → `tutup`.
- Penutupan: admin `simpan` status `selesai` (dengan konfirmasi) → program berakhir, keanggotaan tetap; rekaman diturunkan dan data pendaftar dihapus otomatis oleh `retensi`.

## 11. Indeks dan query

- Override collection-group (hanya Admin SDK; HARUS memuat dua entri per kolom: `{ASCENDING, COLLECTION}` dan `{ASCENDING, COLLECTION_GROUP}`, persis pola `pendaftar.uid` yang ada, supaya indeks koleksi untuk query klien tidak terhapus): `pendaftar.uid` (ada), `absen.uid`, `skor.uid`, `abstrak.uid`, `koreksi.uid`, `materi.penulisUid`.
- Komposit: `skor(kelas ASC, poin DESC)`; `bank_soal(penulisUid, diperbarui DESC)`, `(status, diperbarui DESC)`, `(mapel, status, diperbarui DESC)`.
- Registri query klien `KUERI_KLIEN` di `skema.ts` dan `kontrak.dart` (koleksi, filter, urutan, limit, indeks yang dibutuhkan); tes paritas memeriksa tiap entri terhadap `firestore.indexes.json` dan memindai kode Dart agar semua `.where(`/`.orderBy(` baru hanya lewat registri. Tidak ada `orderBy` bersama `where` selain yang bertanda komposit; urut di klien. Query Admin SDK di fungsi membaca koleksi program (≤ 300) lalu menyaring/mengurutkan di memori.
- Klien: `pertemuan` (list ≤ 100), `slot` (≤ 40), `meet` (≤ 100, anggota, limit ≤ 100), `materi where pertemuanId == X` (limit ≤ 100), `absen where uid == saya` (limit 100), `absen where pertemuanId == X` limit 300 (layar fasilitator: langsung), peringkat: SEKALI `skor orderBy poin desc limit 300` (Semua) dan `where kelas == X orderBy poin desc limit 300` (per kelas); peringkat sendiri, baris "kamu", dan klasemen kelas (jumlah, total poin) dihitung di klien; di atas 300 tampil "300+". Kuota peserta bimbel ≤ 300 menjamin semua daftar tidak terpotong. Query tambahan di registri (A-57): `programTerbit` (`status in`, limit 100), `programAdmin` (limit 200), `pendaftarAktif` (`status in menunggu, diterima`, limit 900 = 3 × kuota maksimum) dan `pendaftarDitolak` (`status == ditolak`, limit 300, dimuat hanya saat saringan "Tidak diterima" dibuka; A-84), keduanya tanpa `orderBy`, `koreksiSaya`, `abstrakSaya`, `abstrakPertemuan` (limit 300), dan empat query `bank_soal` (limit 300; tiga komposit di atas ditambah daftar admin tanpa filter). Emulator tidak menegakkan indeks, jadi setiap query baru dicatat di sini dan diperiksa manual.

## 12. Inventaris data dan retensi (sumber untuk kebijakan privasi)

| Data | Pemroses | Siapa melihat | Retensi | Dihapus saat akun dihapus |
|---|---|---|---|---|
| Foto formal | Firebase Storage (server) | pemilik, admin | 2 tahun setelah program berakhir | ya |
| Alamat, nomor HP, tanggal lahir, wali, surat motivasi, data staf | Firestore | pemilik, admin | 2 tahun setelah program berakhir | ya |
| Catatan internal seleksi | Firestore | admin | 2 tahun setelah program berakhir | ya |
| Nama tampil, kelas, poin (leaderboard) | Firestore | semua akun portal sah | selama program; dihapus 2 tahun setelah berakhir | ya |
| Waktu hadir, hadir manual, bonus | Firestore | semua akun portal sah (tanpa nama; nama dari skor) | selama program; dihapus 2 tahun setelah berakhir | ya |
| Koreksi poin (alasan) | Firestore | pemilik, admin | 2 tahun setelah program berakhir | ya |
| Nama tim pengajar (tentor, fasilitator) | Firestore (`slot`) | semua akun portal sah | selama program | ya |
| Rekaman (tautan; berisi wajah dan suara) | Google Drive / YouTube | semua akun portal sah | diturunkan 12 bulan setelah program berakhir | tidak (berkas di sumber; admin menghapus di sana) |
| Tautan Meet | Firestore | admin dan anggota program | selama program | tidak berlaku |
| Materi, catatan tentor | Firestore, Storage | semua akun portal sah | selama program | `penulisUid` dikosongkan; isi tetap |
| Abstrak | Firestore | pemilik, admin, staf slot | 2 tahun setelah program berakhir | ya |
| Soal bank | Firestore | penulis, admin | sampai dihapus | draf dihapus; sisanya dianonimkan |
| Kunci keanggotaan (program, peran, status, kelas, nama) | Firestore (`keanggotaan`) | pemilik, admin | 2 tahun setelah program berakhir | ya |
| Penghitung percobaan kode (`coba`) | Firestore (hanya server) | tidak ada | 2 tahun setelah program berakhir | ya |
| Salinan profil dari pendaftaran (`pengguna`: nomor HP, alamat, tanggal lahir, data wali, minat, nomor SNBP; nama, sekolah, kelas, dan kota adalah isian profil milik pengguna) | Firestore | pemilik, admin | sampai akun atau data pendaftar dihapus | ya |
| Jejak pelaku tindakan (uid pengurus di `absen.bonusOlehUid`, `absen.manualOlehUid`, `abstrak.ditinjauOlehUid`, `pendaftar.diputuskanOleh`, `program.dibuatOleh`, `program.diperbaruiOleh`) | Firestore | sesuai dokumen induknya | selama dokumen induk ada | tidak dibersihkan satu per satu; uid yatim tidak bisa ditautkan ke orang setelah akun, profil, pendaftar, dan keanggotaan dihapus (dianggap anonim; A-56) |

Konstanta retensi dan kata kunci inventaris ada di `skema.ts` (`INVENTARIS_DATA`, `RETENSI`). Tes `privasi-konsisten` memastikan setiap entri `KOLEKSI_DATA_PER_UID` dan setiap jalur Storage punya satu baris inventaris, dan setiap baris punya kalimat yang cocok di `privasi.astro` serta konstanta persetujuan di Dart. Tiap baris punya `kataKunci` (memetakan entri registri) dan `istilahTeks` (frasa yang wajib tampil di `privasi.astro`; semuanya diperiksa).

## 13. Pemetaan serangan ke tes

Setiap butir punya tes bernama (awalan `redteam:` di `functions/test/alur-bimbel-redteam-*.test.mjs` atau `rules-*`): relay/replay QR; tebak kode 6 digit (satu akun, banyak akun, 40 tebakan paralel dari satu akun → paling banyak 15 dievaluasi: akun segar hanya 5 (lalu terkunci 5 menit), `totalTebakan` tepat 15 bila kunci sementara sudah lewat); kebocoran lintas program; akun sandi belum verifikasi membaca konten program; tentor membaca kunci tryout atau memanggil `pembahasan/hitungSkor/aturPengerjaan/mulaiSubtes`; bypass rules foto/alamat/telepon; eskalasi lewat `keanggotaan` atau kunci baru di `pengguna`; balapan satu-program; kuota terlampaui; bonus negatif/besar/NaN/string; URL berbahaya (`javascript:`, `data:`, `http:`, `meet.google.com.evil.com`, `https://meet.google.com@evil.com`, `evilzoom.us`, `x.zoom.us.evil.com`, punycode, karakter kontrol, huruf besar pada host, port, titik di akhir host, `%2e`, panjang 500/501); Meet di `linkRekaman`/`catatan`; Markdown/XSS dan gambar pelacak di catatan; path traversal Storage; pemalsuan tipe berkas (SVG, HTML); menghapus materi orang lain; staf yang dikembalikan ke `menunggu` kehilangan akses tulis; fungsi lama dipakai pada program baru; dokumen server-only terbaca siapa pun; jam klien tidak berpengaruh (payload `sekarang` diabaikan; `diperbarui` bukan `request.time` ditolak); klien menulis absen/skor; tidak ada jejak setelah hapus.

Vektor tautan (`fixtures/bimbel/vektor-tautan.json`, ≥ 60 butir `{url, jenis: meet|rekaman|materi, valid}`) dijalankan TIGA kali: unit TS, tes rules (tulis `meet.tautan` dan `pertemuan.linkRekaman` lewat klien non-admin), dan `flutter test`. Vektor validasi lain (`fixtures/bimbel/vektor-validasi.json`): hitung karakter (surat, abstrak), batas tanggal WIB, normalisasi nomor HP, nama tampil.

## 14. Peta berkas dan kepemilikan

Kode baru masuk lewat berkas baru; berkas bersama hanya disentuh oleh pemilik yang ditunjuk per milestone.

Backend (`functions/`): `src/bimbel/{skema,peran,struktur,jadwal,kesiapan,kodeJendela,batasCoba,poin,berkasFoto,kaskade}.ts` (validator tautan ada di `skema.ts`, tidak ada `tautan.ts`); callable `src/bimbel/{program,pendaftar,presensi,abstrak,banksoal,foto,keluar,waktu,retensi,hapusProgram,hitungUlangSkor,kodeAbsen,absen}.ts` dengan pengendali per aksi di `src/bimbel/<callable>/<aksi>.ts` (callable tunggal: `src/bimbel/<callable>/pengendali.ts`) dan pengirim aksi `src/bimbel/kirim.ts`; barrel `src/bimbel/index.ts` (satu baris `export *` di `src/index.ts`); bersama `src/akses.ts`; perubahan lama di `src/{program,ujian,akun,pendaftaran}.ts`. Skrip: `scripts/buat-kontrak-dart.mjs` (`npm run kontrak:dart`, `--cek`), `scripts/uji-mutasi-aturan.mjs` (`npm run uji:mutasi`, gerbang sebelum rilis rules). Param emulator: `functions/.env.demo-kertas-kosong` (tanpa rahasia, dilacak). Tes: `test/unit/*.test.mjs` (murni), `test/rules-*.test.mjs`, `test/alur-bimbel-*.test.mjs`, `test/fixtures/bimbel/*.json`, `test/bantu-bimbel.mjs` (pembantu: `buatPeserta(n)` dengan Auth nyata terverifikasi, `semai(programUji)`, klien per peran, unggah foto uji).

Portal (`apps/portal/lib/`): `data/bimbel/*`, `layanan/bimbel/*`, `util/bimbel/*`, `halaman/bimbel/{admin,daftar,peserta,tentor,fasilitator,bersama,banksoal}/*`, `widget/bimbel/*`, `rute_bimbel/*`; tes `test/bimbel/*`. Nama tipe Dart yang mengikat: `PeranProgram` (bukan `Peran`), `PendaftarProgram` (bukan `Pendaftar`; `Pendaftar` lama dipensiunkan setelah M3), `StatusProgram {draf, terbit, selesai, dihapus}`, `Mapel`, `Fase`, `Slot`, `Pertemuan`, `Keanggotaan`, `Absen`, `Skor`, `SoalBank`, `DataPendaftar` (sealed: `DataPeserta`, `DataStaf`), `KodeAbsen`, `HasilAbsen`, `AlasanAbsen`. Berkas bersama: `rute.dart`, `data/model.dart`, `data/providers.dart`, `layanan/repo.dart`, `layanan/fungsi.dart`, `widget/bilah_atas.dart`, `halaman/admin/admin_shell.dart`, `main.dart`, `pubspec.yaml`.

Berkas lama yang diganti, dihapus, atau dimigrasi (dengan milestone pemilik):

| Berkas | Nasib | Milestone |
|---|---|---|
| `functions/test/rules-program.test.mjs` | dimigrasi ke perilaku baru (tulis klien/admin langsung ditolak; `catatanAdmin` boleh), tidak dihapus | M1 (bersama rules) |
| `functions/test/alur-program.test.mjs`, `alur-akun.test.mjs` | disesuaikan (foto, persetujuan, peran) | M3 |
| `layanan/repo.dart`: `perbaruiProgram`, `hapusProgram`, `aturPendaftar`, `aturBanyakPendaftar`, `buatProgram`, `simpanJadwal`, `hapusJadwal`, `pantauJadwal`, `pantauPendaftaranSaya` | diganti callable | M2/M3 |
| `halaman/admin/editor_program.dart`, `tab_pendaftar.dart`, `tab_jadwal.dart`, `daftar_program.dart` | diganti editor langkah | M2/M3 |
| `halaman/program/detail_program.dart`, `widget/form_pendaftaran.dart`, `halaman/program/jadwal.dart`, `Jadwal`, `jadwalProvider`, `jadwalSayaProvider`, `pendaftaranSayaProvider` | diganti/dipensiunkan | M3/M4 |
| `halaman/siswa/beranda.dart` | diganti nama `daftar_tryout.dart`, bagian program dihapus | M3 |
| rules `program/{pid}/jadwal` | dihapus | M1 |

Perilaku seminar yang berubah: seminar boleh `draf` walau berpendaftar (perilaku lama dipertahankan; penghitung nol hanya untuk bimbel); program seminar berpendaftar dihapus lewat `hapusPendaftarProgram` (setelah `tutup`) lalu `hapusProgram` (setelah `selesai`); `program` tidak bisa ditulis klien lagi sehingga UI seminar memakai `kelolaProgram`.

## 15. Rencana jaminan mutu

Perilaku wajib yang diuji (ringkas; daftar lengkap ada di rencana induk dan bagian 13): matriks rules per aktor; uji mutasi rules (15-20 pelonggaran harus terbunuh); alur emulator (siklus penuh, absen paralel 30-50, kunci percobaan atomik, konkurensi satu-program, kuota, hapus bersih); tes balapan menegaskan KEADAAN AKHIR dan himpunan galat sah (`berhasil`, `sudahAbsen`, `aborted`; `ALREADY_EXISTS` di dalam transaksi `absen` dipetakan ke `sudahAbsen`), bukan siapa yang menang; widget test per layar pada empat ukuran dan dua skala teks.

## 16. Log amandemen

Amandemen dari tinjauan independen M1 (`wue7067hy`): 34 temuan bertahan dari 36 yang diperiksa skeptis; temuan menengah di luar batas pemeriksaan dilipat bila konsisten.

| Nomor | Perubahan | Alasan |
|---|---|---|
| A-01 | `portalSah()` (email terverifikasi) untuk semua baca konten program dan Storage `materi`; kolom "Sandi belum verifikasi" di matriks; `salin` tidak menerima id dari klien | rules lebih longgar daripada fungsi; id bisa ditebak |
| A-02 | Penghitung percobaan kode atomik di dalam transaksi `absen` (`coba` memuat `bukaKe`, `gagalBeruntun`, `totalTebakan`, `jumlahKunci`); hanya kode 6 digit yang dihitung; bentuk masukan divalidasi; reset implisit lewat `bukaKe` | tebakan paralel melewati batas 15 |
| A-03 | `keanggotaan` tidak dihapus saat program selesai; rute arsip; program `selesai` terbaca | dashboard selesai, perpustakaan, peringkat akhir butuh sumber |
| A-04 | Peringkat: baca sekali `limit 300` dan hitung di klien; tanpa `count()/sum()` klien; kuota bimbel 1..300 | agregasi tanpa limit ditolak rules; kuota 0 memotong diam-diam |
| A-05 | Persetujuan orang tua (rekaman, foto) untuk peserta < 18 dihitung server; kontrak belajar | persetujuan anak |
| A-06 | Registri tunggal `KOLEKSI_DATA_PER_UID` dan kaskade lengkap (`catatanInternal`, `koreksi`, `coba`, penulis materi, bank soal); override `koreksi.uid`, `materi.penulisUid` | kaskade melewatkan data |
| A-07 | Foto hanya lewat server: `daftarProgram` menerima base64 dan menulis `foto/{pid}/{uid}/formal`; Storage menolak semua akses klien; `ambilFoto` mengembalikan byte; tanpa URL bertoken | foto yatim, TOCTOU, token permanen, hapus per prefix program |
| A-08 | Fungsi terjadwal `retensi` (rekaman 12 bulan, data peserta 24 bulan); `hapusPendaftarProgram` hanya PII pendaftar | janji retensi tanpa penegak |
| A-09 | `hapusProgram` terpisah dengan `pratinjauHapus` dan `hapusUjianIds` eksplisit; bank soal disetujui dilepas bukan dihapus | hapus program uji menghapus tryout nyata |
| A-10 | `selesai` butuh konfirmasi judul dan, bukan `uji`, sudah lewat fase terakhir | satu salah klik mematikan program |
| A-11 | `berakhir` ≥ akhir fase terakhir + max(7, abstrakHari) hari; bawaan dihitung; `salin` menggeser | program berhenti diam-diam |
| A-12 | `kesiapan` (blokir/peringatan) dan modul `kesiapan.ts` | kontrak kesiapan tidak ada |
| A-13 | Konfigurasi runtime per fungsi (concurrency, maxInstances, `MIN_ABSEN`); `hapusProgram` dan `hitungUlangSkor` fungsi sendiri; `hitungUlangSkor` berhalaman | lonjakan scan, timeout per aksi |
| A-14 | Vektor tautan bersama dijalankan tiga kali; host Meet dan rekaman dipisah; catatan/materi menolak tautan rapat | tiga implementasi validator; Meet bocor lewat rekaman/catatan |
| A-15 | Staf `diterima → menunggu` keluar dari slot; invarian 13 | hak tulis tersisa |
| A-16 | Daftar berkas dan tes lama yang diganti (bagian 14) | rules baru mematahkan tes dan UI lama |
| A-17 | `abstrak.tautan` divalidasi; `contentType` materi diizinkan eksplisit (tanpa HTML/SVG/JS); `bank`/`soal` jpeg/png/webp | phishing dan berkas aktif di domain kita |
| A-18 | `catatanBonus` dihapus; nama hanya di `skor` dan `slot`; `absen`/`abstrak` tanpa nama; `tampilNama` berubah memaksa `hitungUlangSkor` | data publik di luar inventaris, nama basi |
| A-19 | `jumlahHadir/jumlahLintas` dihapus dari `pertemuan`; jumlah dari dokumen `absen` | angka basi/null |
| A-20 | Jendela `manual`/`hapusHadir`/`bonus` dan jejak pelaku (`manualOlehUid`, `manualPada`) | hadir manual tanpa batas |
| A-21 | `absen`, `manual`, `bonus`, `hapusHadir`, `tinjau` membaca `keanggotaan` di dalam transaksi; `bangunSkorUntuk` bersama | balapan dengan putuskan |
| A-22 | Id materi `{pertemuanId}_{n}` (≤ 20), `meet` hanya untuk pertemuan yang ada; batas panjang kolom | spam dokumen/berkas |
| A-23 | Daftar masukan bebas duplikat | selisih dihitung dari keadaan basi |
| A-24 | Persetujuan: server membandingkan `data.setuju.versi == VERSI_KEBIJAKAN` dan menulis `setuju.pada`; bukan `pengguna.versiPersetujuan` | bidang profil bisa ditulis klien |
| A-25 | `salinKeTryout`: id target deterministik, `jumlahSoal.{subtes}` dengan increment, gambar bank disalin server | idempotensi dan URL gambar |
| A-26 | Kuota menghitung `menunggu`+`diterima`; `putuskan` menyesuaikan penghitung | seleksi staf bisa macet |
| A-27 | `pendaftaran.{peran}.pertanyaan` (≤ 5) dan validasi jawaban | form reuse tahunan |
| A-28 | `aturJadwal`: batas fase didefinisikan, peringatan tidak memblokir, jadwal bisa dikosongkan | ambigu |
| A-29 | `simpan`: bentuk masukan, token konkurensi `diperbaruiMs` | editor 10 langkah |
| A-30 | `skor.poin` tanpa klem; `koreksi` menolak hasil < 0 saat koreksi | invarian tidak terjaga |
| A-31 | `hapusProgram` layak bila `uji` atau (`dataDihapus` dan `selesai`/`dihapus`); `dihapus` bisa dilanjutkan | percobaan ulang gagal |
| A-32 | Definisi mekanis pertemuan "kosong" | struktur setelah buat ambigu |
| A-33 | `salin` memakai `mulaiFase1Baru`, menyalin konfigurasi semua peran dan `berakhir` | pergeseran 364 hari salah dari program uji |
| A-34 | `keluarProgram` dan `ambilFoto` | jalan keluar mandiri, foto aman |
| A-35 | `kodeAbsen` mengembalikan `bukaKe`/`absenSampaiMs`; periode di-snapshot | QR basi, `kodeDetik` berubah saat buka |
| A-36 | Inventaris diperluas (pemroses, dihapus saat akun dihapus); tes memetakan registri ke baris inventaris | inventaris bolong |
| A-37 | `waktuServer` dan aturan jam klien; rules memakai `request.time` | UI peserta bergantung jam perangkat |
| A-38 | Registri indeks `KUERI_KLIEN`, override memuat dua lingkup, query server tanpa komposit | emulator buta indeks |
| A-39 | Tes balapan menegaskan keadaan akhir; uid uji `uji-{pid}-{n}`; `kontrak.dart` dihasilkan dari `skema.ts` | tes bergantung perilaku emulator, bentrok uid |
| A-40 | Perilaku seminar dan `jadwal` lama dicatat; `jadwal` lama dipensiunkan | perubahan tidak tercatat |
| A-41 | `pendaftar` sendiri dan `koreksi` sendiri memakai `portalSah()` (rule path dan collection-group); cabang tulis staf dan baca `meet` wajib `portalSah()`; cabang admin tetap `admin()` | mengikuti matriks bagian 6 (lebih ketat); ditemukan R1/R2 |
| A-42 | `diperbarui == request.time` dan `diperbaruiOleh == uid` wajib pada setiap tulis klien (juga admin); validator isi `pertemuan` berlaku juga untuk admin | konvensi klien menjadi eksplisit |
| A-43 | `materi`: kolom wajib per jenis, regex `path`, `penulisUid == uid`, `exists(pertemuan)`, `list` wajib limit dan `where pertemuanId` untuk semua akun | ambigu di 7.8 |
| A-44 | `meet`: `delete` mengikuti hak tulis; id berpola dan `exists(pertemuan)` juga untuk admin | ambigu di 7.7 |
| A-45 | `bank_soal`: `update`/`delete` penulis butuh `tentorAktif()`; daftar kunci dan batas isi | program selesai membekukan tentor; kolom server tidak boleh dikirim tentor |
| A-46 | Storage: nama berkas materi diawali `{pertemuanId}_`; semantik timpa/hapus; program tidak dibekukan di Storage; `bank` tanpa pemeriksaan program, `< 2 MiB`, admin tidak menulis; `soal` get untuk `masuk()` | batas 2 pencarian; ambigu di 4.15 |
| A-47 | Bentuk dasar tautan yang sama ketat untuk semua jenis; rekaman Zoom boleh `zoom.us` dan `*.zoom.us` dengan `/rec/`; `docs.google.com` tidak termasuk host rekaman | tautan Zoom asli memakai subdomain regional |
| A-48 | Struktur program dibatasi (kelas ≤ 4, mapel ≤ 10, kelas × mapel × fase ≤ 100, slot ≤ 40); limit klien `pertemuan` 100, `slot` 40, `meet` 100; `aturJadwal` ≤ 100, `aturSlot` ≤ 40 | daftar terpotong diam-diam bila struktur lebih besar dari rencana awal |
| A-49 | Satuan "MB" = MiB; hitung karakter = UTF-16 setelah normalisasi CRLF dan trim tepi; `namaTampil` tiga kata atau lebih | ambigu |
| A-50 | Akhir fase = 23:59:00.000 WIB hanya untuk batas `berakhir`; pertemuan boleh selesai sampai 00:00 WIB hari berikutnya | dua definisi "akhir" |
| A-51 | `skor.hadir`/`lintas` = jumlah kejadian; `bonus`/`abstrak`/`koreksi` = poin; rumus `poin` | makna kolom tidak jelas |
| A-52 | Id pertemuan di rules memakai fase `([1-9]\|1[0-2])` | rules lebih longgar daripada `uraiIdPertemuan` |
| A-53 | `cpu: 1` untuk fungsi ber-concurrency > 1; `waktuServer` 256MiB; `MIN_ABSEN` lewat berkas env emulator | firebase-functions menolak cpu pecahan dengan concurrency > 1; emulator menunggu input |
| A-54 | Pengendali admin wajib memanggil `wajibAdmin`; pengirim aksi hanya login dan verifikasi; daftar aksi sumber tunggal `AKSI`; pesan `already-exists` | kerangka K2 |
| A-55 | Bentuk keluaran aksi dan batas panjang kolom lain ditetapkan (bagian 3 dan 8.12) | kontrak diam |
| A-56 | Jejak pelaku (uid pengurus) di dokumen milik orang lain diterima sebagai data operasional yang menjadi anonim setelah akun dihapus; inventaris +4 baris | biaya pemindaian tanpa indeks; uid yatim tidak bisa ditautkan |
| A-57 | Query klien tambahan terdaftar di `KUERI_KLIEN` (bagian 11) | kode Dart butuh jalur sah |
| A-58 | `tinjau` abstrak hanya `diterima`/`ditolak`; `kuota` null atau 0 sah di `simpan` untuk draf dan seminar | ambigu |
| A-59 | Efek samping M1 yang disengaja: rules baru memblokir tulis klien admin ke `program`, `pendaftar` (selain `catatanAdmin`), `slot`, `jadwal`; UI admin lama rusak sampai M2 dan M3; tidak ada deploy di antaranya | tulis non-admin dan admin lewat fungsi (invarian 7) |
| A-60 | `functions/.env.demo-kertas-kosong` dilacak; `npm run uji:mutasi` (46 mutan) menjadi gerbang rules | emulator menunggu input; kualitas tes rules |
| A-61 | Peringkat seri bila `poin` sama (hadir lalu nama hanya urutan tampil), sama dengan peringkat server; koreksi positif selalu boleh, hanya koreksi negatif yang tidak boleh membuat poin < 0; `hapusAbsen`/`ubahBonus`/`ubahAbstrak` yang menghasilkan hitungan negatif melempar `RangeError` dan pengendali memulihkan lewat `bangunSkorUntuk` | server tidak bisa memutus seri dengan `hadir`; admin tidak boleh terkunci pada skor negatif |
| A-62 | Modul `kodeJendela.ts` (bukan `kodeabsen.ts`) dan `berkasFoto.ts`; kunci HMAC = byte hasil decode hex; pesan kunci menetap; absen berhasil mereset `coba`; `terlaluBanyak` didahulukan atas `terkunci` | benturan huruf besar-kecil di sistem berkas; ambigu |
| A-63 | Jendela buka absen dan manual inklusif di kedua ujung, `absenTerbuka` batas atas eksklusif; pertemuan tanpa jadwal ditolak juga untuk admin ("Jadwal pertemuan belum diatur admin."); pesan jendela: "Waktu untuk membuka absensi sudah lewat.", "Kehadiran baru bisa diubah setelah kelas dimulai.", "Batas waktu mengubah kehadiran sudah lewat.", durasi: "Durasi pertemuan harus 15 menit sampai 6 jam." | ambigu |
| A-64 | Semantik `kesiapan` (tahap, ambang pendaftar menunggu 10, kuota staf null tidak sah, seminar kosong) dan peringatan jadwal di luar rentang fase baru | ambigu |
| A-65 | Fasilitator yang memegang lebih dari satu mapel adalah peringatan lunak (server dan UI) | satu fasilitator bisa saja mengampu dua mapel bila panitia memutuskannya |
| A-66 | `periksaPendaftaranPeran`: bidang teks pendek melebihi batas ditolak (tidak dipotong), kota wajib untuk peserta, angkatan disimpan sebagai teks, urutan galat (versi kebijakan, persetujuan, wali, data), pesan baru ("Peran tidak dikenal.", "Kota wajib diisi.", "Semua persetujuan wajib dicentang.", "Kesanggupan mengikuti program wajib dicentang.", dst.); usia dihitung dari tanggal UTC jam server (selalu sama atau lebih ketat daripada tanggal WIB) | ambigu |
| A-67 | `periksaStruktur` dan `perubahanStruktur` mengembalikan galat sebagai `string[]` (pengendali memakai galat pertama sebagai pesan); `ok: false` tidak mengubah apa pun; konstanta panjang nama mapel, singkatan, nama fase, dan hubungan wali menjadi `BATAS.mapelNamaMaks`, `mapelSingkatanMaks`, `faseNamaMaks`, `waliHubunganMaks` | satu sumber angka |
| A-68 | Dart: `PendaftarProgram`; `seleksi` yang hilang dibaca `manual`; `ProgramBimbel` berdiri sendiri (tanggal hilang = null); `VERSI_KONTRAK` 1.2 | bentrok nama; keamanan bawaan |
| A-69 | `alasan` galat `absen` memuat `terkunci` (kunci sementara, dengan `details.sisaDetik`) di samping `terlaluBanyak` (menetap) | enum dan perilaku server tidak sinkron |
| A-70 | `INVENTARIS_DATA` punya 16 baris (baris jejak pelaku tindakan ditambah) dan kolom `istilahTeks`; kata kunci generik tidak lagi dipakai untuk mencocokkan halaman privasi | tes privasi bisa lolos kebetulan |
| A-71 | `salinKeTryout`: kunci stimulus berhash, alasan dilewati, validasi sama dengan editor tryout, aturan penyalinan gambar (lihat 8.8) | kontrak diam; mencegah pertukaran bacaan dan penyalinan berkas liar |
| A-72 | `daftarProgram` menolak program bimbel yang sudah berakhir walau jendela peran masih terbuka ("Pendaftaran {peran} sudah ditutup."); `wajibTerverifikasi` mensyaratkan `email_verified === true` untuk semua penyedia (anonim ditolak); opsi runtime `daftarProgram` 512MiB, concurrency 20 dan `batalDaftarProgram` 256MiB, concurrency 40 (tabel 8.0) | lonjakan pendaftaran dengan foto; pendaftaran di program usai |
| A-73 | Pendaftaran: seminar dengan peran selain peserta ditolak ("Seminar hanya untuk peserta."); batal pada program tidak aktif ("Program sudah tidak aktif. Pendaftaran tidak bisa dibatalkan."); kode galat: foto belum/tidak valid `invalid-argument`, jendela/ditolak/peran lain/kunci `failed-precondition`, kuota `resource-exhausted`; kuota bimbel 0 berarti penuh; kirim ulang tidak memperbarui `keanggotaan.nama` (disegarkan saat `putuskan` atau `hitungUlangSkor`); foto baru saat ubah menggantikan foto lama; klien TIDAK boleh mengirim kunci opsional bernilai null (SDK mengubah undefined menjadi null dan skema menolaknya) | kontrak diam |
| A-74 | `putuskan`: `kelas` yang tidak dikirim mempertahankan kelas lama, `null` mengosongkan; `menunggu`/`ditolak` mengosongkan kelas; kunci diambil untuk semua target bukan-ditolak; keluar dari `ditolak` dijalankan satu per satu setelah keputusan lain (kuota deterministik); seminar ikut aturan penghitung; program selesai/dihapus ditolak; `aturSlot`: 'Slot tidak ditemukan.' (`not-found`), '{nama} belum diterima sebagai {peran}.' (`failed-precondition`); `bangunSkorUntuk` menulis skor nol untuk non-uji tanpa sumber, tidak menimpa skor `uji: true` (kelasnya mengikuti keanggotaan; dihapus bila ditolak); dua `bagiKelas` serentak boleh berselisih sampai 2 antar kelas | kontrak diam |
| A-75 | Kaskade per-uid: urutan registri; peran kosong dibaca peserta; `keluarProgram` dan `hapus` idempoten (sukses untuk yang tidak ada); penghitung tidak dikurangi untuk pendaftar `ditolak`; `hapusAkunSaya` tanpa `wajibTerverifikasi` (akun belum verifikasi boleh menarik datanya) dan menelusuri semua program; salinan profil yang dibersihkan: noHp, alamat, tanggalLahir, eligibleSnbp, nomorSnbp, minat, wali; `hapusPendaftarProgram` memakai `wajibTerverifikasi` dan tidak menyentuh slot | kontrak diam; selisih urutan 8.11 |
| A-76 | `ditolak` lengket terhadap pembatalan dan pendaftaran ulang biasa; pemilik yang menarik datanya lewat `keluarProgram` atau `hapusAkunSaya` melepasnya (kontrak 8.2 menghapus `pendaftar` tanpa pengecualian status) | hak penghapusan data didahulukan; kunci per uid lemah (akun lain) |
| A-77 | `hapusPendaftarProgram` (bimbel) menjalankan registri seperti `retensi` (b) dan baru lalu mengisi `dataDihapus`; sebelumnya `dataDihapus` terisi dan `retensi` melewatinya selamanya | janji retensi tidak tertegakkan |
| A-78 | `hapusProgram` layak juga untuk program `draf` tanpa pendaftar | draf salinan yang keliru tidak bisa dibuang |
| A-79 | `simpan` menolak menghapus kelas yang masih punya pendaftar, keanggotaan, atau skor dan mapel yang slotnya masih berstaf (juga saat `pertemuanDibuat` false); penanda `pertemuanDibuat` hanya ditulis bila struktur tidak berubah saat sinkronisasi; gerbang terbit memblokir bila slot atau pertemuan belum sesuai struktur (`pertemuanTidakSinkron`); `putuskan` membaca program di dalam transaksi; `batalDaftarProgram` membersihkan `catatanInternal` dan salinan profil; `hapusAkunSaya` menghapus gambar `bank/{uid}/` yang tidak dirujuk butir bank yang dipertahankan | temuan tinjauan M2/M3 |
| A-80 | Operasi poin khusus admin (`koreksi`, `resetCoba`, `hitungUlangSkor`) boleh pada program `selesai`/berakhir (bukan `dihapus`); `hitungUlangSkor` tidak menghapus skor `uji: true`; `tinjau` menolak menerima abstrak peserta yang sudah hadir di pertemuan itu ("Peserta ini sudah hadir di pertemuan ini, jadi abstraknya tidak perlu diterima.") | memperbaiki papan akhir; kirim dan absen bisa bersilang |
| A-81 | `absen`/`kodeAbsen`/`buka`/`tutup`: kode galat `failed-precondition` (programTidakAktif, belumDapatKelas, absenTutup, kodeTidakValid), `permission-denied` (bukanAnggota, bukanPeserta), `resource-exhausted` (terlaluBanyak, terkunci); program atau pertemuan yang tidak ada dibaca programTidakAktif atau absenTutup (tanpa bocor); pesan "Program ini sudah tidak aktif.", "Hanya fasilitator kelas ini yang bisa menutup absensi.", "Hanya fasilitator kelas ini yang bisa menampilkan kode absensi."; `tutup` tidak mensyaratkan jadwal atau jendela dan tidak memajukan `absenSampai` yang sudah lewat; `buka` memeriksa jendela fasilitator SEBELUM cabang idempoten, dan `bukaKe` baru = max(pertemuan.bukaKe, rahasia.bukaKe) + 1; peringkat cadangan 1 bila `count()` gagal; admin di program uji memakai jalur admin dan menandai absen/skor `uji: true` | kontrak diam |
| A-82 | Presensi: `cariPeserta` hanya admin atau fasilitator slot mana pun di program itu; sasaran bukan peserta diterima = failed-precondition "Orang ini bukan peserta yang diterima di program ini."; belum berkelas "Peserta ini belum dibagi ke kelas."; bonus tanpa absen "Peserta ini belum absen di pertemuan ini."; `bonus` memproses potongan 20 berurutan dan berhenti di galat pertama (semua nilai diperiksa lebih dulu); `manual.poin` = poin dasar absen itu; `hapusHadir` memeriksa sasaran hanya bila absen ada; `koreksi` hanya untuk peserta diterima program atau uid yang sudah punya skor, alasan disimpan terpangkas; nilai bonus tak sah diganti pesan kontrak | kontrak diam |
| A-83 | Abstrak: kode `permission-denied` untuk bukan peserta/bukan peninjau/kelas lain, `failed-precondition` untuk kelas belum ditentukan dan program tidak aktif, `not-found` untuk pertemuan; hanya fasilitator slot atau admin yang meninjau; admin bukan peserta tidak bisa mengirim; `kirim` dan `tinjau` mensyaratkan program aktif; batas hari inklusif; kirim ulang menggantikan seluruh isi (tautan yang tidak dikirim dikosongkan, status kembali `diajukan`, catatan dan jejak tinjau dibersihkan); `tinjau.catatan` yang tidak dikirim berarti kosong; `{poin}` = poin abstrak, bukan total skor | kontrak diam |
| A-84 | Kueri klien `pendaftarProgram` (limit 900, tanpa filter) dipecah menjadi `pendaftarAktif` (`status in ['menunggu','diterima']`, limit 900 = 3 × kuota maksimum 300 per peran) dan `pendaftarDitolak` (`status == 'ditolak'`, limit 300, dibaca hanya saat saringan "Tidak diterima" di langkah Pendaftar dibuka). Keduanya tanpa `orderBy` dan memakai indeks otomatis satu bidang (tidak ada indeks komposit baru); klien mengurutkan hasil menurut waktu daftar. Hasil sebanyak limit berarti sisanya tidak terbaca dan layar menampilkan "Hanya N pendaftar pertama yang dibaca" ("pertama" menurut id dokumen). `ditolak` tidak dihitung kuota dan menetap sampai retensi (A-76), jadi jumlahnya tidak dibatasi 900. | satu kueri tanpa filter memotong 900 dokumen pertama menurut id (acak) dan ikut menghitung `ditolak`, sehingga pendaftar `menunggu` bisa hilang tanpa kabar |
| A-85 | Jendela tombol Meet: aktif dari `mulai − 15 menit` (termasuk) sampai `selesai` (tidak termasuk), ditentukan jadwal saja. Pertemuan yang absennya dibuka ulang sesudah `selesai` (jendela buka fasilitator sampai `selesai + 180` menit) TIDAK membuka Meet lagi. Satu fungsi (`jendelaMeet`) dipakai beranda peserta, jadwal, dan halaman pertemuan; jadwal tidak lengkap (`mulai` atau `selesai` kosong) tidak punya jendela. | dua implementasi menyimpang: Jadwal dan Pertemuan tetap aktif sampai absen tutup, Beranda mati di `selesai`; kontrak tidak mendefinisikan akhir jendela |
| A-86 | Klien: provider data per-akun bergantung pada uid akun yang masuk dan tidak membuka pendengar Firestore tanpa akun; yang terikat layar dilepas begitu layar ditutup. Pembacaan stream yang gagal tidak diulang otomatis dan tidak tampil sebagai kosong: layar menampilkan galat dengan "Coba lagi" yang membuka langganan baru ke sumber. | pendengar yang ditolak rules berakhir selamanya, sehingga galat izin menempel antar sesi dan "tidak ada Meet/slot" tampil permanen |
| A-87 | Jam klien (melengkapi A-37 dan 8.9): penyelarasan `waktuServer` yang gagal diulang dengan jeda 5, 15, lalu 30 detik (seterusnya 30 detik) sampai berhasil, sesudah itu tiap 10 menit; diselaraskan ulang saat tab kembali aktif; satu penyelarasan pada satu waktu. Jawaban callable yang membawa `sekarangMs` (mis. `kodeAbsen`) boleh dipakai mengkalibrasi jam dengan rumus titik tengah yang sama, dan jam server <= 0 diabaikan. Pembaca yang memakai `ref.watch` pada jam server dibangun ulang setiap penyelarasan berhasil. | Satu kegagalan awal membuat jam perangkat yang meleset dipakai 10 menit (QR menampilkan jendela kode yang salah atau mengambil `kodeAbsen` tiap 3 detik), dan pembaca watch membeku di jam perangkat |
| A-88 | Protokol QR bagian 9 dan 8.6 (halaman absen): setelah token QR terbaca ke memori, alamat halaman absen diganti (replace, bukan push: entri riwayat peramban ikut diganti) menjadi `/absen?p&s` tanpa `k`; token hanya di memori (dititipkan sekali pakai ke halaman pengganti) dan dipakai untuk kirim ulang. Pengiriman otomatis lewat token mengulang galat sementara `unavailable`, `deadline-exceeded`, dan `aborted` paling banyak 3 kali (kode 6 digit tidak diulang otomatis), dan berhenti bila halaman ditinggalkan. Pengecualian yang diterima: selama gerbang masuk token terbawa di `ke` karena harus bertahan sampai login selesai (berlaku paling lama 2P). | Klaim `Token tidak pernah ditampilkan, dicatat, atau disimpan` dilanggar oleh alamat dan riwayat; `aborted` adalah hasil sah di bawah beban; kiriman ulang sesudah halaman ditinggalkan bisa menguras percobaan salah |
| A-89 | Layar QR fasilitator (8.6): `Coba lagi` pada galat akses membuka ulang sumber aslinya (keanggotaan, program, slot), bukan provider turunan. Hasil `buka` atau `tutup` lokal hanya menimpa dokumen pertemuan selama dokumen belum menyusul (buka: `bukaKe` dokumen lebih kecil; tutup: `bukaKe` lebih kecil, atau sama dan dokumen masih terbuka) dan dibuang begitu dokumen menyusul, sehingga penutupan dari perangkat lain langsung tampil. Rute `qr` tetap bersarang di bawah `/pertemuan/:programId/:id` supaya tombol kembali selalu membawa ke halaman pertemuan (yang punya jalan ke beranda). | Stream Firestore yang berakhir dengan galat tidak menyala lagi tanpa invalidate; override lokal yang tidak pernah dibuang membuat QR terus berputar sesudah absen ditutup dari luar |
| A-90 | Daftar hadir langsung (8.6): terbaru di atas, kecuali saat ada kolom bonus yang berfokus atau belum disimpan; selama itu baris yang sudah tampil tidak berpindah dan yang baru hadir ditaruh di baris paling bawah (hitungan tetap langsung), lalu urutan terbaru dipakai lagi sesudah selesai mengisi. | Baris yang sedang diketik dan tombol Hapus hadir bergeser ke bawah jari saat peserta memindai |
| A-91 | Abstrak (8.7) di layar fasilitator: abstrak yang sudah `diterima` atau `ditolak` tampil di seksi Sudah ditinjau dengan tombol Ubah keputusan (konfirmasi dulu) yang memanggil `tinjau` dengan status berlawanan dan membawa catatan peninjau yang ada; pesan galat server (mis. peserta sudah hadir, A-80) ditampilkan apa adanya; saat program berakhir seksi itu hanya baca. | Salah tekan Terima tidak bisa dibatalkan lewat UI padahal server mengembalikan atau memberikan poin |
| A-92 | Wake lock layar QR: permintaan kunci diserialkan (paling banyak satu permintaan berjalan, pemulihan saat tab tampil lagi berbagi permintaan itu), dan kunci yang baru tiba sesudah layar ditutup langsung dilepas; kunci tetap dipegang selama layar QR terbuka (juga saat absen ditutup) dan dilepas saat halamannya ditutup. Logikanya berada di kelas murni yang diuji di VM; berkas `*_web.dart` hanya penyambung dan dikompilasi lewat `flutter build web --release` yang wajib dijalankan sebelum deploy. | Dua permintaan berlomba meninggalkan kunci yatim, dan `flutter test` tidak mengompilasi berkas web |
| A-93 | Draf formulir pendaftaran di peramban (`localStorage`, kunci `draf-daftar/{uid}/{pid}/{peran}`) adalah tempat data pribadi dan wajib terjangkau penghapusan: klien menghapus SEMUA draf saat keluar akun dan saat aliran status masuk menjadi kosong (token dicabut, akun dihapus di perangkat lain, keluar di tab lain); menghapus semua draf sebelum keluar saat hapus akun; dan menghapus draf semua peran program itu saat keluar program atau hapus pendaftaran. Draf diberi stempel jam server; draf yang lebih tua dari 7 hari (`umurDrafMaks`) atau berstempel rusak diabaikan dan dihapus saat dibaca. `INVENTARIS_DATA` mendapat baris ke-17 "Draf formulir pendaftaran yang belum dikirim" (pemroses: peramban perangkat; retensi: sampai keluar akun, hapus akun, atau keluar program, paling lama 7 hari; hapus akun: ya) dan `privasi.astro` satu kalimat tentangnya; tes `privasi-konsisten` menjaga umur 7 hari sama di Dart, halaman, dan inventaris | Bagian 12 dan 13 menuntut tiap tempat data pribadi terjangkau penghapusan; draf teks polos tanpa batas waktu bertahan di komputer bersama |
| A-94 | Konfirmasi "ketik kata" untuk tindakan privasi peserta memakai kata pendek tetap (`KELUAR` untuk keluar program; `HAPUS` untuk hapus akun, hapus pendaftaran, dan hapus data pendaftar oleh admin; judul program tetap tampil di isi dialog), tidak peka huruf besar-kecil, mengabaikan spasi di tepi, dan menampilkan petunjuk serta pesan galat bila ketikan menyimpang. Dialog admin yang meminta judul program (tandai selesai, hapus program) juga tidak peka huruf, tetapi klien tetap mengirim judul asli sebagai `konfirmasi`, jadi pemeriksaan server `konfirmasi == judul` persis tidak berubah | Mengetik judul panjang persis dan huruf besar wajib membuat hak penghapusan (A-76) sulit dipakai siswa di ponsel |
| A-95 | Data saya menawarkan "Hapus pendaftaran ini" (konfirmasi ketik `HAPUS`) untuk tiap pendaftaran di "Pendaftaran di program lain": bimbel (peran dan status apa pun, termasuk `ditolak` dan tanpa keanggotaan) memanggil `keluarProgram`; seminar memanggil `batalDaftarProgram` hanya saat `menunggu` (seminar yang sudah diputuskan tidak ditawarkan; pemilik memakai `hapusAkunSaya`). Pendaftaran di program tempat pemilik punya keanggotaan tetap lewat "Keluar dari program" | A-75 dan A-76 memberi hak itu di server, tetapi pendaftar ditolak tidak punya keanggotaan sehingga tombol "Keluar dari program" tidak ada baginya |
| A-96 | `hapusAkunSaya`: batas waktu klien 300 detik, sama dengan server. `deadline-exceeded` atau `unauthenticated` SESUDAH panggilan terkirim dibaca klien sebagai penghapusan yang kemungkinan berhasil: draf dihapus, pengguna dikeluarkan dan diarahkan ke halaman masuk dengan pesan "Penghapusan sedang diproses..." (pesan juga mencakup sesi basi yang belum menghapus apa pun: "ulangi penghapusannya"). Galat lain tetap galat dan tidak mengeluarkan pengguna | Klien 120 detik menyerah saat server (300 detik) masih menghapus; panggilan ulang lalu ditolak `unauthenticated` karena akun Auth sudah hilang |
| A-97 | Data saya memuat bagian staf: "Nama di tim pengajar" (slot yang memuat uid; tentor dan fasilitator) dan "Soal bank yang kamu tulis" (tentor, status apa pun): ringkasan di layar, isi lengkap di unduhan JSON (`namaDiTimPengajar`, `soalBank`, tanpa uid dan nama penulis). Materi per penulis belum dicakup karena `materi` hanya bisa dibaca per `pertemuanId` (A-43) dan kalimat pembuka layar menyebutnya terus terang; untuk mencakupnya perlu kueri terdaftar `materi where penulisUid == uid` (collection group, indeks, rules) atau callable pengumpul. Provider data per program dan `dataSayaProvider` bersifat `autoDispose`; peringkat bisa diperbarui dari layar | Layar menjanjikan semua data, padahal bagian 12 mencantumkan nama di slot, soal bank, dan `materi.penulisUid` sebagai data pemilik; listener berisi data pribadi tidak boleh hidup selamanya |
| A-98 | Host tautan yang label terakhirnya angka atau berawalan `0x` ditolak karena peramban (aturan WHATWG) membacanya sebagai IPv4 (`0x7f.0.0.1`, `127.1`, `0177.0.0.1`). Pola usulan untuk `uraiTautanHttps` di `skema.ts` dan `firestore.rules`: `(^|\.)(0x[0-9a-f]*|[0-9]+)$` (tanpa peka huruf) pada host, ditambah vektor `https://0x7f.0.0.1/`, `https://0xc0.0xa8.0.1/`, `https://127.1/`, `https://0177.0.0.1/` (valid: false) di `vektor-tautan.json` supaya tiga penguji tetap sama (bagian 13). Klien sudah menolaknya (`hostBerbentukAngka`), dan `Konten.tautanAman` juga menolak label `xn--` seperti `uraiTautanHttps` | Tautan materi atau abstrak bisa membuka layanan lokal pembaca; kebijakan klien dan server tidak seragam sampai server menyusul |
| A-99 | Teks persetujuan `stafTampilTim` menyebut pemirsa "semua akun yang masuk ke portal ini, bukan hanya peserta program", sama dengan teks rekaman dan baris inventaris "semua akun portal sah"; tes `privasi-konsisten` mengikat konstanta Dart `teks_persetujuan.dart` ke inventaris dan `privasi.astro` | `firestore.rules` membuka `slot` untuk `portalSah()`; teks lama menyempitkan pemirsa menjadi peserta program sehingga persetujuan tidak sah |
| A-100 | Unggah materi berkas: klien membaca metadata `materi/{pid}/{pertemuanId}/{id}.{ekstensi}` (`get`, akun portal sah) sebelum mengunggah dan melewati nomor yang jalurnya sudah berisi berkas (tidak pernah menimpa berkas yang ada, termasuk milik sendiri di tab lain, dan tidak menghabiskan percobaan); unggahan yang ditolak `unauthorized` (pemilik metadata lain) dianggap balapan nomor: nomor ditandai terpakai dan nomor berikutnya dicoba, paling banyak 3 percobaan tulis, lalu galat percobaan terakhir dilaporkan; berkas orang lain tidak pernah dihapus oleh klien; berkas sisa yang gagal dihapus tidak lagi memblokir tentor lain di slot yang sama | nomor dipilih dari daftar basi dan berkas diunggah sebelum dokumen diklaim: menimpa berkas sendiri atau pesan izin yang menyesatkan (R4, R17, R21 tinjauan U2) |
| A-101 | Foto formal, batas masukan di klien: berkas > 20 MiB ditolak sebelum dibaca ke memori ("Berkas terlalu besar. Pilih foto yang ukurannya di bawah 20 MB."); gambar dengan lebar x tinggi dari header PNG/JPEG/WebP > 50.000.000 piksel ditolak sebelum didekode ("Resolusi foto terlalu tinggi. Pilih foto lain atau kecilkan ukurannya dulu."); header yang tidak terbaca tidak menolak foto; server tidak berubah (hasil akhir tetap <= 1,5 MB, bagian 3) | berkas besar atau PNG satu warna 30000 x 30000 (puluhan KB) menjatuhkan tab sebelum foto sempat diperkecil (R2 tinjauan U2) |
| A-102 | Perbaikan pendaftaran dan penghapusan: `daftarProgram` menolak program yang sudah berakhir (A-72) SEBELUM foto ditulis, sehingga panggilan yang ditolak tidak menimpa foto pendaftar lama (transaksi tetap memeriksa sendiri); `batalDaftarProgram` (bimbel dan seminar) menjalankan sesudah transaksinya kaskade per-uid untuk catatan internal dan salinan profil, upaya terbaik tanpa uid atau pesan mentah di log, dan menjawab program `draf` atau `dihapus` dengan `not-found` "Program tidak ditemukan." persis seperti id yang tidak ada; `hapusPendaftarProgram` untuk bimbel menjalankan SEMUA entri per-uid retensi butir (b) (pendaftar, catatan internal, keanggotaan, skor, absen, abstrak, koreksi, kunci percobaan, foto, salinan profil) dan menemukan uid dari koleksi-koleksi itu; seminar tetap hanya data pendaftar; `hapusAkunSaya` juga menghapus `bank/{uid}/` yang tidak dirujuk butir bank yang dipertahankan (keluar program tidak menyentuhnya); transaksi pendaftaran dan pembatalan mencoba paling banyak 6 kali supaya jeda kumulatif muat dalam timeout 60 detik | temuan tinjauan M2/M3: foto tertimpa, sisa data setelah batal, retensi (b) tidak mencakup skor dan absen, gambar bank tertinggal setelah hapus akun |
| A-103 | Perbaikan program dan seleksi: `hapusProgram` layak juga untuk draf yang KOSONG (ketiga penghitung 0 dan tidak ada dokumen pendaftar atau keanggotaan ber-program ini; syarat sama berlaku bagi status `dihapus` supaya penghapusan yang terputus bisa dilanjutkan); pesan "Program ini belum bisa dihapus. Yang bisa dihapus: program uji, draf tanpa pendaftar, atau program selesai yang datanya sudah dihapus."; `hapusProgramLengkap` menyapu keanggotaan sekali lagi sebelum `hapusPohon`; `simpan` menolak menghapus kelas yang masih punya pendaftar, keanggotaan, atau skor dan mapel yang slotnya berstaf (pesan kontrak), juga bila `pertemuanDibuat` masih false; `buatPertemuan` menghitung ulang struktur di dalam transaksi penanda dan menjawab `aborted` bila berbeda; gerbang terbit memuat butir `pertemuanTidakSinkron`; `putuskan` membaca program segar di dalam transaksi untuk keputusan bimbel selain `ditolak`, memakai kuota null atau 0 sebagai penuh untuk bimbel (seminar tetap tanpa batas); `periksaProgram` menilai `selesai` dari fase TERSIMPAN; transaksi yang ditutup backend saat berebut kunci dipetakan ke `aborted` "Server sedang sibuk. Coba lagi."; skor yang tidak berubah tidak ditulis ulang saat seleksi | temuan tinjauan M2/M3 (struktur, balapan, draf salinan yang keliru tidak bisa dibuang) |
| A-104 | `retensi` (8.9) dilaksanakan: bulan kalender dihitung dari `berakhir` dalam UTC (selisih paling banyak 7 jam dari hari WIB, akhir bulan dipangkas ke hari terakhir); program dibaca berhalaman 200 per halaman; butir (a) dan (b) dicoba terpisah per program; `dataDihapus` hanya diisi setelah foto program juga terhapus (bila Storage gagal penanda tetap kosong dan program dicoba lagi keesokan harinya); `uji` hanya dianggap uji bila persis `true`; program `draf` atau `terbit` yang `berakhir`-nya lewat 24 bulan diproses sama; seminar tidak diproses; penurunan rekaman oleh `retensi` mengisi `pertemuan.diperbaruiOleh` dengan null; satu program gagal tidak menghentikan yang lain: galat dikumpulkan dengan pesan tanpa data pribadi ("Gagal {langkah} (kode N)") dan dilempar di akhir supaya muncul di pemantauan; log hanya jumlah dan id program; `slot`, `materi` (termasuk berkas `materi/{pid}/`), Meet, dan `bank_soal` tidak disentuh sampai `hapusProgram` atau hapus akun | spesifikasi 8.9 diam tentang paginasi, sumber waktu, dan kegagalan sebagian |
| A-105 | Program uji yang diterbitkan tetap terbaca semua akun (rules), tetapi layar `/daftar` dan `/daftar/:peran` menyembunyikannya dari akun non-admin (admin tetap melihatnya) supaya pendaftar asli tidak tersasar; penguji membukanya lewat tautan pendaftaran langsung `/program/{id}/daftar/{peran}` yang disalin admin dari langkah Pendaftaran. Dialog Terima dan Tolak tidak lagi menjanjikan pemberitahuan: portal tidak mengirim email atau WhatsApp, pendaftar melihat statusnya saat membuka portal | rencana induk menyebut program uji disembunyikan dari daftar non-admin, kode belum melakukannya; dialog menjanjikan pemberitahuan yang tidak ada |
| A-106 | Layar Lanjutan menawarkan tombol Hapus program juga untuk draf non-uji yang ketiga penghitungnya 0 (A-78); server tetap memeriksa isinya (dokumen pendaftar dan keanggotaan) sebelum menghapus. Draf yang sudah punya pendaftar diberi alasan "hapus dulu pendaftarnya di langkah Pendaftar" | A-78 hanya ada di server; UI masih memakai aturan lama |
| A-107 | Ketentuan kecil yang disamakan dengan kode: `koreksi` dengan `idKoreksi` yang sama tetapi isi berbeda ditolak `already-exists` (isi sama: `{sudah: true}`); untuk `kodeAbsen`, `buka`, dan `tutup` (pemanggil staf) program atau pertemuan yang tidak ada dijawab `not-found` "Program tidak ditemukan." atau "Pertemuan tidak ditemukan." (hanya `absen` peserta memakai alasan `programTidakAktif` atau `absenTutup` tanpa bocor); butir kesiapan "pertemuan fase 1 belum punya tautan Meet" hanya peringatan dan tautan Meet dipasang fasilitator dari berandanya | teks A-81 dan 8.6 lebih longgar daripada kode dan tes |
| A-108 | `kirimAbstrak` dan `tinjauAbstrak` memeriksa pemanggil lebih dulu: yang bukan peserta atau peninjau program itu mendapat `permission-denied` yang sama untuk program yang tidak ada, seminar, draf, selesai, atau terhapus (tanpa bocor keberadaan). Aturan A-80 (tanpa poin abstrak untuk pertemuan yang sudah dihadiri) dipusatkan di satu fungsi murni. Alasan poin `abstrakDiterima` ditambahkan ke daftar alasan supaya poin abstrak dan kehadiran tidak ganda | teks A-80 tersebar di dua pengendali; pesan galat berbeda membocorkan keberadaan program |
| A-109 | `hitungUlangSkor` membaca peserta diterima dan dokumen skor per halaman (kursor menurut id dokumen) dan menjalankan satu transaksi per uid, 10 sekaligus, bukan membaca seluruh program dalam satu panggilan; panggilan dilanjutkan sampai kursor habis | program besar melewati batas baca satu panggilan |
| A-110 | Galat Firestore mentah tidak pernah sampai ke log "Unhandled error" kerangka: `absen`, `kodeAbsen`, dan tiap aksi `kelolaPresensi` membungkusnya sebagai `internal` ("Terjadi kesalahan. Coba lagi.") dengan log hanya nama fungsi dan kode galat (path dokumen memuat uid). Transaksi yang ditutup Firestore karena rebutan ("Transaction is invalid or closed") diulang dari awal dengan jeda acak, lalu `aborted` bila tetap gagal; ini berlaku juga untuk `salinKeTryout` | log memuat path berisi uid; emulator menjawab rebutan dengan INVALID_ARGUMENT yang tidak diulang SDK |
| A-111 | `absen` `maxInstances` turun dari 30 ke 20 (tabel 8.0). Kapasitas tetap 20 x concurrency 40 = 800 panggilan serentak, jauh di atas lonjakan 150 pemindai per menit | deploy produksi pertama (3 Desember 2026) ditolak Cloud Run: "Max instances must be set to 20 or fewer to set the requested total CPU", karena kuota CPU proyek di asia-southeast2 |
