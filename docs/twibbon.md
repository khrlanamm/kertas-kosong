# Twibbon

Halaman twibbon ada di website (`apps/web`), di alamat `kertaskosong.id/twibbon/<slug>`. Pengunjung mengunggah foto, menggeser dan memperbesarnya di dalam bingkai, lalu mengunduh hasilnya sebagai JPG. Saat diunduh, caption ikut disalin. Di HP, tombol **Bagikan** membuka menu bagikan bawaan sehingga hasilnya bisa langsung dikirim ke Instagram. Halaman juga memuat instruksi dan caption dengan tombol salin.

Semua pengolahan foto berjalan di browser. Foto tidak dikirim ke server dan tidak disimpan. Halaman privasi menyebutkan hal ini.

Twibbon pertama: `/twibbon/ayo-kuliah-2027` (opsi 1 "Buku Catatan" versi 3:4, 1080 × 1440), dibuat 15 Desember 2026.

## Menambah twibbon (saat ini lewat Claude atau developer)

1. Siapkan bingkai PNG atau WebP lossless. Area foto harus transparan (alpha di bawah 128). Halaman mencari kotak terkecil yang memuat semua piksel transparan, lalu menutup kotak itu dengan foto. Jangan ada piksel transparan lain di luar area foto, misalnya di pinggir bingkai.
2. Simpan bingkai ke `apps/web/public/twibbon/<slug>.webp` atau `<slug>.png`. WebP lossless lebih ringan dan pikselnya tetap sama: `cwebp -lossless -exact -z 9 bingkai.png -o <slug>.webp`. Pakai nama berkas baru saat mengganti bingkai yang sudah tayang, karena gambar tersimpan di browser selama satu hari. Simpan juga gambar contoh terisi, misalnya `<slug>-contoh.jpg`.
3. Buat gambar pratinjau link 1200 × 630. Salin `apps/web/pratinjau/twibbon-ayo-kuliah-2027.html`, ganti judul dan gambar contohnya, buka di Chrome, ambil gambar layar 1200 × 630, lalu simpan ke `apps/web/public/twibbon/<slug>-bagikan.jpg`. Contoh diletakkan di tengah karena sebagian aplikasi memotong gambar menjadi persegi.
4. Tambahkan satu entri di `apps/web/src/data/twibbon.ts`: judul, deskripsi, untuk siapa bingkai ini, alamat dan ukuran bingkai, gambar pratinjau, instruksi, caption, tautan daftar (opsional), dan nama file unduhan. Caption ditulis per paragraf. Ajakan mendaftar diberi `mulai` dan `sampai` supaya berganti sendiri setelah pendaftaran ditutup; yang disalin hanya paragraf yang sedang tampil.
5. Build dan deploy website seperti biasa. Halaman baru otomatis masuk sitemap. Halaman tidak muncul di menu.

Kode: halaman `apps/web/src/pages/twibbon/[slug].astro`, editor `apps/web/src/scripts/twibbon.ts`.

## Batasan

- Instagram tidak menerima unggahan langsung dari halaman web. Tombol **Bagikan** memakai menu bagikan perangkat (Web Share API dengan berkas), dan pengguna memilih Instagram di menu itu. Instagram mengabaikan teks dari menu bagikan, jadi caption disalin ke clipboard lebih dulu. Tombol ini hanya tampil bila browser bisa membagikan berkas (HP, dan sebagian browser Mac atau Windows).
- Foto HEIC hanya terbuka di browser yang bisa menampilkannya (Safari). iPhone biasanya mengubahnya ke JPG saat memilih foto.
- Foto diperkecil sampai sisi terpanjang 3000 px sebelum diolah, supaya HP tidak kehabisan memori.

## Backlog

- **Buat twibbon sendiri.** Admin mengunggah bingkai PNG, menulis instruksi dan caption, lalu mendapat URL twibbon tanpa bantuan developer. Rencana kasar: menu admin di portal, bingkai di Cloud Storage, data di Firestore, dan halaman twibbon membaca data itu. Belum dijadwalkan.
