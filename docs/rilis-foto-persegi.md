# Rilis potong foto persegi dan panduan foto, 10 Desember 2026

Pemilik menyebut banyak Foto Profil yang masuk kurang sesuai. Foto itu juga dipakai untuk postingan Instagram, dengan izin terpisah. Kontraknya ada di [program-bimbel.md](program-bimbel.md), amandemen A-177.

- Commit: `fbecd43` (fitur) dan `e728c28` (dokumen) di `main`. Tag: `rilis-foto-persegi-2026-12-10`.
- Deploy (dijalankan agen atas izin pemilik): hanya `hosting:kertas-kosong-portal`, dengan `VERSI_PORTAL=2026-12-10-1623-e728c28`. Fungsi, rules, Storage, indeks, dan situs tidak berubah. `BATAS.alumniFotoSisiMaks` naik dari 480 ke 1080, tetapi server tidak memakai nilai itu.
- Gate: `functions` `npm test` 2864 lulus, `flutter analyze` bersih, dan 4178 tes portal lulus.
- Sesudah deploy: `main.dart.js` produksi memuat versi baru dan teks "Potong foto", "Lihat contoh foto", dan "Unduh foto", dan tidak lagi memuat "Pakai foto formal". Foto contoh di `assets/assets/contoh-foto/` terbuka (200).

## Keputusan pemilik

- Hasil foto persegi 1080 x 1080, JPEG mutu 0,9. Foto kecil tidak diperbesar.
- Admin mendapat tombol **Unduh foto** di panel pendaftar.
- Foto alumni dan konselor diolah sama dengan Foto Profil.

## Yang berubah

1. **Foto profil**: setelah foto dipilih, dialog **Potong foto** terbuka. Foto bisa digeser dan diperbesar sampai 4 kali, dengan jari, roda mouse, atau slider. Garis bulat menunjukkan letak wajah. Dialog menampilkan ukuran hasil dan memberi peringatan bila hasilnya di bawah 600 piksel. **Pakai foto** memotong dari berkas asli, lalu memperkecilnya ke paling besar 1080 x 1080. **Batal** tidak mengubah apa pun.
2. Panduan di atas tombol unggah tidak lagi meminta foto formal atau latar polos. Isinya: wajah jelas; gaya bebas; jangan terlalu dekat, supaya ada ruang untuk diedit; foto sendiri, bukan foto bersama. **Lihat contoh foto** menampilkan 4 contoh yang pas dan 4 yang kurang pas.
3. Foto contoh berlisensi CC0 dan CC BY-SA 4.0 dari Wikimedia Commons. Nama fotografer tertulis di dialog. Sumber lengkap ada di `apps/portal/assets/contoh-foto/SUMBER.txt`.
4. Formulir alumni (menu **Alumni**) memakai dialog potong dan panduan yang sama. Batas Storage tetap di bawah 1 MiB; bila lewat, mutu diturunkan bertahap.
5. Panel pendaftar bimbel: setelah **Tampilkan foto**, tombol **Unduh foto** menyimpan berkas dengan nama `foto-<nama>.jpg`.

Diperiksa di Safari iOS Simulator dengan halaman uji sementara (tidak masuk git):
- Foto potret dengan tag EXIF putar tetap tegak.
- PNG transparan berlatar putih.
- Foto 6000 x 4000 menjadi JPEG 1080 x 1080 sekitar 420 KB dalam sekitar 0,4 detik.
- Dialog potong muat di layar iPhone tanpa gulir.

## Tidak berubah

- Foto lama yang tidak persegi tetap dipakai apa adanya. Tampilan bulat atau persegi memotongnya di layar.
- Pendaftar seminar tidak menyimpan foto per program, jadi **Unduh foto** hanya ada di panel pendaftar bimbel.
- Halaman `/privasi` masih memakai label "Foto formal di profil". Mengubahnya berarti versi kebijakan baru, jadi menunggu keputusan pemilik.

## Belum diuji

- Di HP asli dengan akun produksi: memilih foto dari galeri, mencubit untuk memperbesar, menyimpan Foto Profil, menyimpan foto alumni, dan **Unduh foto** di panel pendaftar.

## Bila harus dibatalkan

Bangun ulang dan deploy portal dari `63f3906` (rilis jenis kelamin, tepat sebelum rilis ini). Tidak ada data yang perlu diubah: foto yang sudah tersimpan tetap sah untuk portal lama. Pembatalan belum diuji.
