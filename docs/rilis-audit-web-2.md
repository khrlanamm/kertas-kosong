# Rilis: perbaikan website tahap 2 (25 Desember 2026)

Tahap kedua dari audit website, lanjutan dari [tahap 1](rilis-audit-web-1.md). Semua temuan dan statusnya ada di [audit-web-2026-12.md](audit-web-2026-12.md).

- Status: **tayang sejak 25 Desember 2026 pukul 14.43 WIB** dengan izin pemilik, dari commit `9f36f5a`, tag `rilis-audit-web-2-2026-12-25`.
- Yang di-deploy hanya `hosting:kertas-kosong` (website). Portal, fungsi, rules, dan indeks tidak berubah.
- Daftar foto (`apps/web/media.txt`) tidak berubah. Satu gambar baru, `apps/web/public/twibbon/ayo-kuliah-2027.webp`, ada di git karena hanya berisi bingkai.

## Yang berubah

1. **Bimbel.** Jadwal 2027, arti UTBK-SNBT, abstrak, dan tryout, perangkat dan beban belajar, isi kontrak belajar, dan bagian khusus orang tua dengan tombol WhatsApp. Jawaban FAQ punya tautan, dan peringatan bahwa K3 tidak meminta uang pendaftaran.
2. **Ayo Terlibat dan buku panduan.** Tentor melihat beban waktu, honor, dan wawancara sebelum mendaftar. Tab bisa dituju lewat alamat, misalnya `/ayo-terlibat#donasi`. Penampil buku panduan lebih cepat, teksnya bisa diperbesar, dan halaman tertentu bisa ditautkan.
3. **Dampak, Program, Perjalanan, Tentang.** Angka punya tahun, sumber, dan satuan yang sama di semua halaman. Liputan media terlihat di Tentang dan bisa ditautkan. Ajakan untuk alumni, sekolah, mitra, dan media sudah ada.
4. **Rekaman kelas** ditulis apa adanya: sebagian rekaman 2026 terbuka di YouTube, rekaman 2027 hanya lewat portal.
5. **Privasi.** Ringkasan, daftar isi, dan bagian untuk orang tua ada di atas. Tanggal "Terakhir diperbarui" sekarang dipisah dari versi persetujuan. Versi persetujuan tetap `2026-12-08`, jadi tidak ada yang perlu menyetujui ulang.
6. **Galeri dan foto.** Foto dibuka dengan tombol sebelumnya dan berikutnya, Kembali menutup foto dan bukan meninggalkan galeri, dan berkas fotonya lebih kecil.
7. **Twibbon** tidak bisa lagi terunduh tanpa bingkai, dan caption mengarah ke halaman daftar.
8. **Akses dan kecepatan.** Fokus papan ketik terlihat di semua latar, pita berjalan bisa dijeda, halaman tetap terbaca dengan teks 200%, menu dan pesan tetap berguna tanpa JavaScript, dan cetakan memuat semua tab, jawaban, grafik, dan peta.

## Tinjauan sebelum tayang

Tujuh peninjau memeriksa seluruh perubahan rilis ini: kode, kecocokan fakta, akses, bahasa, tampilan HP, tampilan laptop, dan kebutuhan pengunjung. Pemeriksa lain mencoba membantah setiap temuan. Dari 39 temuan, 34 terbukti dan tidak ada yang berat.

- 32 temuan yang terbukti dibetulkan. Contohnya: tombol Perbesar di buku panduan melempar pembaca ke halaman lain bila HP memakai pengaturan "kurangi gerak", grafik tryout dan peta kosong saat dicetak, garis fokus kuning di kartu putih, dan ajakan mendaftar di caption twibbon yang tetap muncul setelah pendaftaran ditutup.
- 2 temuan tentang hal yang sama sengaja tidak diubah: ringkasan privasi menjanjikan data pendaftar dihapus 2 tahun setelah program berakhir, padahal server baru melakukannya untuk bimbel, belum untuk seminar. Jatuh tempo pertamanya 2029. Pilihannya ada di pemilik ([audit-e2e-2026-12.md](audit-e2e-2026-12.md), "Perlu keputusan pemilik").

## Tes

- Unit: `situs`, `situs-waktu`, `dokumen`, dan `privasi-konsisten`, 180 lulus. `astro check` tanpa error dan tanpa peringatan.
- Chrome tanpa layar pada build yang sama, lewat `firebase serve`:
  - 28 halaman di 360, 390, 820, 1366, dan 1920 piksel: tidak ada halaman yang meluap ke samping, gambar rusak, atau error di konsol.
  - Status tombol dan teks bertanggal, dari 25 Desember 2026 sampai sesudah program selesai.
  - 503 tautan dicapai dengan tombol Tab: semuanya terlihat dan tidak tertutup bilah atas.
  - 2.723 garis fokus di semua halaman: kontrasnya paling rendah 3 banding 1.
  - Tulisan browser 150% dan 200% di layar 360 piksel, dan ukuran biasa di layar 320 piksel: tidak ada tulisan yang terpotong.
  - 129 pemeriksaan untuk temuan peninjau: semua lulus. Pada build sebelum perbaikan, 66 di antaranya gagal, jadi tesnya memang menangkap cacatnya.
- Hasil cetak beranda, Dampak, Bimbel, dan Karya Digital dilihat langsung.
- Belum dicoba: iPhone sungguhan dan browser di dalam aplikasi Instagram.

## Sesudah deploy

- [x] Semua halaman di produksi sama persis dengan hasil build (29 dari 29), dan 16 pengalihan menuju tempat yang benar.
- [x] `/privasi` menulis tanggal rilis yang sebenarnya dan versi persetujuan `2026-12-08`.
- [x] Halaman yang tayang dibuka di WebKit (mesin Safari), 18 halaman pada ukuran HP dan 8 pada ukuran laptop: tanpa error JavaScript, gambar rusak, atau tulisan yang keluar layar.
- [ ] `/ayo-terlibat#donasi`, `/panduan-relawan`, `/galeri`, dan `/twibbon/ayo-kuliah-2027` dicoba di HP sungguhan.

## Yang harus diingat

- **12 April 2027:** rekaman 2026 diturunkan. Hapus juga kalimat dan angkanya di website. Daftar tempatnya ada di komentar `apps/web/src/data/dampak.ts`.
- **1 Februari 2027:** semua pendaftaran sudah ditutup. Arahkan empat alamat `/daftar/<peran>` ke `/daftar` ([domain.md](domain.md)). Alamatnya sendiri tetap, karena sudah tercetak.
- **Kuota fasilitator:** bila dibuka lagi, hapus `penuh: true` di `apps/web/src/data/pendaftaran.ts`.
- **Fasilitator:** rekaman di YouTube memakai visibilitas **Tidak publik** ([panduan admin](panduan-admin-bimbel.md), bagian 9.2). Sampaikan di technical meeting 7 Februari 2027.

## Bila harus dibatalkan

Di Firebase console, buka Hosting situs `kertas-kosong` dan kembalikan ke rilis 25 Desember 2026 pukul 13.57 WIB. Pilihan lain: deploy ulang `hosting:kertas-kosong` dari tag `rilis-audit-web-1-2026-12-25`.
