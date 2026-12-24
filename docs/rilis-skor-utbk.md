# Rilis: skor estimasi UTBK dan pratinjau skor (24 Desember 2026)

- Isi: A-189 di [program-bimbel.md](program-bimbel.md). Cara hitungnya dijelaskan di [portal.md](portal.md), bagian Skor.
- Commit terakhir yang di-deploy: `0a13f36`. Tag: `rilis-skor-utbk-2026-12-24`.
- Deploy 24 Desember 2026 pukul 18.49 sampai 19.00 WIB, dengan urutan ini: `firestore:rules`, lalu fungsi `hitungSkor`, `kumpulkanSubtes`, `mulaiSubtes`, `aturPengerjaan`, `pembahasan`, `hapusAkunSaya`, `hapusPendaftarProgram`, dan `retensi`, lalu `hosting:kertas-kosong-portal` (`VERSI_PORTAL=2026-12-24-1859-0a13f36`). Tidak ada fungsi baru, indeks baru, atau perubahan website dan `storage.rules`. Fungsi di-deploy satu per satu karena kuota CPU. Sesudahnya `periksa-fungsi-publik.mjs` menyatakan 22 callable publik, dan versi portal terbaca di `main.dart.js` yang tayang.
- Tes: unit functions 2.920 lulus, emulator 5.221 lulus (termasuk alur penuh dengan 150 peserta tiruan dan 160 soal), portal 4.478 lulus, dan `flutter analyze` bersih. Belum dicoba di browser atau HP sungguhan.
- Susulan 24 Desember 2026 pukul 19.22 WIB (`8d1685e`, tag `rilis-skor-utbk-1000-2026-12-24`): batas atas skor estimasi naik dari 800 ke 1000, karena skor UTBK asli bisa melewati 800. Yang di-deploy hanya fungsi `hitungSkor` dan portal (`VERSI_PORTAL=2026-12-24-1922-8d1685e`). Pratinjau yang dihitung sebelum susulan ini perlu dihitung ulang supaya memakai batas baru.
- Panduan: [panduan admin](panduan-admin-bimbel.md), bagian 15.5.

## Yang berubah

1. Pengaturan tryout punya **Metode skor**: **Estimasi skala UTBK (IRT)** atau **Bobot kesulitan (cara lama)**. Tryout yang sudah ada tetap memakai cara lama sampai admin menggantinya.
2. Pada metode estimasi, **Hitung skor** hanya membuat pratinjau untuk admin: status, peringatan, sebaran skor, soal yang perlu diperiksa, dan peserta. Peserta melihat skor setelah admin menekan **Terbitkan skor**.
3. Admin bisa menekan **Tahan untuk developer** dengan catatan, **Tarik skor**, dan **Unduh data olahan** (jawaban tanpa nama).
4. Setelah mengumpulkan subtes, peserta melihat jumlah benar, salah, dan kosong. Sebelumnya hanya jumlah benar.
5. Templat UTBK 2027 memakai 30 soal LIP (total 160), metode estimasi, dan jumlah benar yang langsung tampil.
6. Perbaikan untuk kedua metode: menghitung skor tepat setelah tutup menunggu jawaban terakhir masuk, skor lama tidak lagi tampil saat tryout atau subtes dibuka ulang, dan dua admin tidak bisa mengolah skor tryout yang sama bersamaan.

## Batas yang diketahui

- Skor ini estimasi. SNPMB tidak memublikasikan model, parameter soal, dan rumus skalanya.
- Subtes butuh paling sedikit 50 peserta untuk skor skala. Bila satu subtes saja kurang dari itu, skor rata-rata tryout tidak dihitung untuk semua peserta.
- Satu pratinjau paling banyak memuat 1200 peserta.
- Peringatan kunci tidak menangkap semua kunci yang salah, terutama pada peserta sedikit. Tetap periksa kunci sebelum tryout dibuka.
- Portal yang masih terbuka dari sebelum rilis tidak mengenal pratinjau. Di tryout bermetode estimasi, halaman lama menyebut skor sudah dihitung padahal baru pratinjau. Muat ulang halamannya.

## Pemeriksaan manual sesudah deploy

- [ ] Halaman **Profil** menampilkan versi portal yang baru.
- [ ] Tryout 1 dan Tryout 2: **Metode skor** diganti ke estimasi, jumlah benar tampil segera, dan LIP berisi 30 soal.
- [ ] Tryout uji bermetode estimasi: kumpulkan satu subtes sebagai peserta, tutup tryout, hitung, dan pastikan halaman peserta belum menampilkan skor.
- [ ] Terbitkan, pastikan skor muncul dengan keterangan "Estimasi skala UTBK, bukan skor resmi SNPMB.", lalu tarik dan pastikan skornya hilang.
- [ ] Kartu pratinjau di HP sungguhan.

## Bila harus dibatalkan

Tarik dulu skor yang sudah terbit dengan metode estimasi, lalu deploy ulang fungsi dan portal dari tag `rilis-bank-soal-modul-2026-12-24`. Portal lama melabeli skor estimasi sebagai skor berbobot 200-1000. Aturan Firestore boleh dibiarkan. Dokumen `olahan` yang tertinggal hanya terbaca admin, tetapi memuat nama peserta, dan fungsi lama tidak membersihkannya saat akun dihapus; hapus dokumennya bila pembatalan menetap. Pembatalan belum diuji.
