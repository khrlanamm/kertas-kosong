import type { Rentang } from "../lib/waktu";
import { daftarPeran, pendaftaranSelesai } from "./pendaftaran";

/**
 * Daftar twibbon. Satu twibbon = satu entri di sini + satu berkas bingkai di public/twibbon/.
 * Halamannya otomatis ada di /twibbon/<slug>. Cara menambah: lihat docs/twibbon.md.
 *
 * Bingkai berupa WebP lossless atau PNG dengan area foto transparan. Halaman mencari kotak area transparan itu
 * sendiri (alpha < 128), jadi letak lubang tidak perlu ditulis di sini.
 */
export interface Twibbon {
  slug: string;
  /** Judul halaman, mis. "Twibbon Gerakan Ayo Kuliah 2027". */
  judul: string;
  deskripsi: string;
  /** Siapa yang memakai bingkai ini, satu kalimat di bawah judul. */
  untuk?: string;
  /** Path bingkai di public/. */
  bingkai: string;
  /** Ukuran asli bingkai dalam piksel; hasil unduhan memakai ukuran ini. */
  lebar: number;
  tinggi: number;
  /** Gambar pratinjau link (og:image) 1200 x 630, path di public/. */
  pratinjau: string;
  /** Langkah-langkah. Boleh memuat tautan HTML sederhana. */
  instruksi: string[];
  /** Paragraf caption. Yang punya rentang waktu hanya tampil dan ikut disalin pada rentang itu. */
  caption: (string | (Rentang & { teks: string }))[];
  /** Tautan di bawah caption untuk yang belum mendaftar. Hilang setelah `sampai`. */
  daftar?: { teks: string; href: string; sampai: string };
  /** Nama file hasil unduhan tanpa ekstensi. */
  namaFile: string;
}

export const daftarTwibbon: Twibbon[] = [
  {
    slug: "ayo-kuliah-2027",
    judul: "Twibbon Gerakan Ayo Kuliah 2027",
    deskripsi:
      "Pasang twibbon Gerakan Ayo Kuliah 2027 dari Komunitas Kertas Kosong. Unggah fotomu, atur posisinya, unduh, lalu bagikan di Instagram.",
    untuk: "Untuk peserta Seminar dan Bimbel Ayo Kuliah 2027.",
    bingkai: "/twibbon/ayo-kuliah-2027.webp",
    lebar: 1080,
    tinggi: 1440,
    pratinjau: "/twibbon/ayo-kuliah-2027-bagikan.jpg",
    instruksi: [
      "Tekan <strong>Unggah foto</strong> dan pilih foto terbaikmu.",
      "Geser foto untuk mengatur posisi. Cubit dengan dua jari atau pakai penggeser untuk memperbesar.",
      "Tekan <strong>Unduh</strong> untuk menyimpan hasilnya.",
      "Salin caption di bawah, lalu unggah fotomu di feed atau story Instagram.",
      'Tag dan mention <a href="https://www.instagram.com/komunitaskertaskosong" target="_blank" rel="noopener">@komunitaskertaskosong</a> di foto dan caption.',
      "Pastikan akun Instagram-mu tidak dikunci supaya postinganmu bisa kami lihat.",
    ],
    caption: [
      "Aku siap kuliah 2027! 🎓",
      "Aku resmi jadi bagian dari Gerakan Ayo Kuliah 2027 bersama Komunitas Kertas Kosong. Saatnya mengubah mimpi jadi rencana, dan rencana jadi nyata.",
      '"Dari Mimpi, Menjadi Nyata. Dari Perjuangan, Menjadi Cerita."',
      {
        teks: "Yuk ikut juga! Seminar dan Bimbel Ayo Kuliah 2027 gratis. Info dan pendaftaran: kertaskosong.id/daftar",
        sampai: daftarPeran("seminar").tutup,
      },
      {
        teks: "Yuk ikut juga! Bimbel Ayo Kuliah 2027 gratis. Info dan pendaftaran: kertaskosong.id/daftar",
        mulai: daftarPeran("seminar").tutup,
        sampai: daftarPeran("peserta").tutup,
      },
      { teks: "Kenali gerakannya di kertaskosong.id", mulai: daftarPeran("peserta").tutup },
      "#AyoKuliah2027 #4AYO #KomunitasKertasKosong #GerakanAyoKuliah #SNBT2027",
      "@komunitaskertaskosong",
    ],
    daftar: { teks: "Belum daftar? Lihat pendaftaran Ayo Kuliah 2027", href: "/daftar", sampai: pendaftaranSelesai },
    namaFile: "twibbon-ayo-kuliah-2027",
  },
];
