# Rilis: bank soal bernomor dan rilis pembahasan (24 Desember 2026)

- Isi: A-188 (bank soal sebagai modul bernomor) dan A-186 (admin merilis kunci dan pembahasan) di [program-bimbel.md](program-bimbel.md). A-186 belum punya catatan rilis sendiri dan ikut tayang di sini.
- Commit: `f6991bd` (A-186), lalu `8efa290`, `c49f04e`, `cc482e0`, `06b65d3`, `b236002`, `9f8d0b4`, dan perbaikan Back peramban sesudahnya (A-188). Commit terakhir yang di-deploy: `4130624`. Tag: `rilis-bank-soal-modul-2026-12-24`.
- Deploy (dijalankan agen atas izin pemilik): hanya `hosting:kertas-kosong-portal` (`VERSI_PORTAL=2026-12-24-1759-4130624`). `firestore.rules`, `storage.rules`, indeks, fungsi, dan website tidak berubah. `functions/src/bimbel/skema.ts` hanya mendapat `BATAS.limitBankSoal` untuk registri kueri klien; tidak ada fungsi yang memakainya.
- Tes: unit functions 2.895 lulus, portal 4.404 lulus, `flutter analyze` bersih, dan `kontrak:dart -- --cek` sama. Alur admin dan peserta dicoba di Chrome layar lebar, dan alur admin juga di Chrome ukuran ponsel (390 px, sentuh), dengan emulator dan 320 soal contoh.
- Panduan: [panduan admin](panduan-admin-bimbel.md), bagian 15.

## Yang berubah

1. Menu **Bank soal** menampilkan satu kartu per mapel dengan kotak nomor semua soal, termasuk draf. Tab status diganti filter status dan pemakaian. Semua soal dimuat sekaligus, paling banyak 1000 (sebelumnya 300).
2. Halaman **Tinjau soal** punya panel nomor, **Sebelumnya**, **Berikutnya**, dan tombol panah keyboard. **Setujui & berikutnya** berlaku juga untuk draf buatan admin.
3. Tiap soal menunjukkan tryout, subtes, dan nomor yang memakainya. Menghapus soal dari tryout mencabut catatan itu di bank soal.
4. **Salin ke tryout** memilih subtes menurut mapel, menerima soal dari beberapa mapel sekaligus, dan tidak lagi dibatasi 100 soal per pilihan.
5. Tab **Subtes & soal** punya kotak nomor, **Ambil dari bank soal**, dan peringatan untuk tryout yang sudah terbit. Editor soal bisa berpindah soal tanpa kembali ke daftar.
6. Kunci dan pembahasan tidak lagi terbuka sendiri saat tryout ditutup. Admin menekan **Rilis pembahasan** di tab **Hasil**, dan bisa menariknya lagi. Menyimpan Pengaturan dengan waktu tutup yang belum lewat menarik rilis itu (A-186).
7. Halaman pembahasan peserta punya kotak nomor bertanda benar, salah, atau tidak dijawab.
8. Di seluruh portal, dialog dan menu yang terbuka ikut tertutup saat Back peramban ditekan di halaman yang dibuka dari halaman lain. Sebelumnya dialognya bisa tertinggal di atas halaman yang salah.

## Batas yang diketahui

- Nomor soal dihitung dari urutan waktu dibuat, jadi bergeser bila soal sebelumnya dihapus.
- Soal yang dihapus dari tryout sebelum rilis ini, dan soal yang catatannya gagal dicabut, tetap bertitik di kartu mapel dan terhitung sudah dipakai. Halaman soalnya, **Ambil dari bank soal**, dan jendela salin membaca isi tryout langsung, jadi soal itu tetap bisa disalin lagi. Saat rilis, produksi belum punya catatan pemakaian sama sekali, jadi hal ini belum terjadi.
- Tryout lama yang belum ditutup dan `pengaturan.tampilkanPembahasan`-nya sudah `true` tetap terbuka sendiri saat ditutup. Tab **Hasil** menandainya "Terbuka otomatis"; tekan **Tarik pembahasan** bila tidak diinginkan.

## Pemeriksaan manual sesudah deploy

- [ ] Halaman **Profil** menampilkan versi portal yang baru.
- [x] **Bank soal** dengan data asli: 331 soal (154 draf, 177 disetujui, belum ada yang dipakai) dan pindah soal dengan tombol panah.
- [ ] **Bank soal**: filter **Draf** memudarkan nomor lain, dan pencarian menemukan soal.
- [ ] Buka satu draf, berpindah dengan tombol dan tombol panah, lalu setujui satu draf yang memang sudah layak dengan **Setujui & berikutnya**.
- [ ] Salin satu soal ke tryout draf, periksa "Dipakai di", lalu hapus soal itu dari tryout. Soalnya kembali tertulis belum dipakai.
- [ ] Tab **Hasil** tiap tryout yang belum ditutup: status **Kunci dan pembahasan** sesuai keinginan panitia.
- [ ] Di HP sungguhan: panel nomor, menu **Tindakan lain**, dan halaman pembahasan. Sebelum rilis, ukuran ponsel hanya dicoba di Chrome komputer; Safari iPhone belum.

## Bila harus dibatalkan

Deploy ulang portal dari tag `rilis-unggah-foto-2026-12-24`. Tidak ada data yang perlu dikembalikan: soal yang disetujui atau disalin tetap sah, dan catatan pemakaian yang dicabut memang sudah tidak berlaku. Dua hal perlu diingat: portal lama hanya memuat 300 soal terbaru di bank soal, dan tidak punya tombol **Rilis pembahasan**, sehingga pembahasan diatur lagi lewat tab Pengaturan. Pembatalan belum diuji.
