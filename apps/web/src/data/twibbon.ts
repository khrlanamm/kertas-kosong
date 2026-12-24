/**
 * Daftar twibbon. Satu twibbon = satu entri di sini + satu PNG bingkai di public/twibbon/.
 * Halamannya otomatis ada di /twibbon/<slug>. Cara menambah: lihat docs/twibbon.md.
 *
 * Bingkai harus PNG dengan area foto transparan. Halaman mencari kotak area transparan itu
 * sendiri (alpha < 128), jadi letak lubang tidak perlu ditulis di sini.
 */
export interface Twibbon {
  slug: string;
  /** Judul halaman, mis. "Twibbon Gerakan Ayo Kuliah 2027". */
  judul: string;
  deskripsi: string;
  /** Path PNG bingkai di public/. */
  bingkai: string;
  /** Ukuran asli bingkai dalam piksel; hasil unduhan memakai ukuran ini. */
  lebar: number;
  tinggi: number;
  /** Gambar pratinjau link (og:image) 1200 x 630, path di public/. */
  pratinjau: string;
  /** Langkah-langkah. Boleh memuat tautan HTML sederhana. */
  instruksi: string[];
  caption: string;
  /** Nama file hasil unduhan tanpa ekstensi. */
  namaFile: string;
}

export const daftarTwibbon: Twibbon[] = [
  {
    slug: "ayo-kuliah-2027",
    judul: "Twibbon Gerakan Ayo Kuliah 2027",
    deskripsi:
      "Pasang twibbon Gerakan Ayo Kuliah 2027 dari Komunitas Kertas Kosong. Unggah fotomu, atur posisinya, unduh, lalu bagikan di Instagram.",
    bingkai: "/twibbon/ayo-kuliah-2027.png",
    lebar: 1080,
    tinggi: 1440,
    pratinjau: "/twibbon/ayo-kuliah-2027-bagikan.jpg",
    instruksi: [
      "Tekan <strong>Unggah foto</strong> dan pilih foto terbaikmu.",
      "Geser foto supaya pas di bingkai. Perbesar dengan dua jari, roda mouse, atau penggeser ukuran.",
      "Tekan <strong>Unduh</strong> untuk menyimpan hasilnya.",
      "Salin caption di bawah, lalu unggah fotomu di feed atau story Instagram.",
      'Tag dan mention <a href="https://www.instagram.com/komunitaskertaskosong" target="_blank" rel="noopener">@komunitaskertaskosong</a> di foto dan caption.',
      "Pastikan akun Instagram-mu tidak dikunci supaya postinganmu bisa kami lihat.",
    ],
    caption: `Aku siap kuliah 2027! 🎓

Aku resmi jadi bagian dari Gerakan Ayo Kuliah 2027 bersama Komunitas Kertas Kosong. Saatnya mengubah mimpi jadi rencana, dan rencana jadi nyata.

"Dari Mimpi, Menjadi Nyata. Dari Perjuangan, Menjadi Cerita."

Yuk ikut juga! Seminar dan Bimbel Ayo Kuliah 2027 gratis. Info lengkap: kertaskosong.id

#AyoKuliah2027 #4AYO #KomunitasKertasKosong #GerakanAyoKuliah #SNBT2027

@komunitaskertaskosong`,
    namaFile: "twibbon-ayo-kuliah-2027",
  },
];
