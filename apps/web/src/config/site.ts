/**
 * Pengaturan umum website. Ubah di sini, bukan di tiap halaman.
 *
 * Tautan yang dibiarkan kosong ("") tidak ditampilkan di website,
 * jadi aman diisi bertahap.
 */

/** Alamat portal. Kosong = tombol menuju portal dan semua tombol daftar tidak tampil. */
const portal: string = "https://portal.kertaskosong.id";

export const site = {
  name: "Komunitas Kertas Kosong",
  shortName: "Kertas Kosong",
  singkatan: "K3",
  tagline: "Membangun Asa, Menggapai Cita",
  description:
    "Komunitas Kertas Kosong adalah gerakan sosial pendidikan dari Lamongan yang berdiri sejak 2016 untuk memutus rantai kemiskinan melalui akses pendidikan tinggi.",
  locale: "id_ID",
  lokasi: "Sukodadi, Kabupaten Lamongan, Jawa Timur",
  /** Satu nama portal untuk semua halaman, sama dengan buku panduan dan proposal. */
  portalNama: "Portal Ayo Kuliah",

  bimbel: {
    name: "Bimbel Ayo Kuliah",
    /** Angkatan berikutnya. */
    angkatan: "2027",
  },

  links: {
    /** Portal (Flutter, web dulu, Android menyusul). */
    portal,
    /**
     * Formulir daftar di portal, satu per peran, memakai alamat tetap program angkatan ini (portal A-184).
     * Dibaca `data/pendaftaran.ts`. Tanggal buka dan tutup juga diatur di sana, dan tombol berubah sendiri menurut tanggal itu.
     * Isi "" untuk menyembunyikan kartu dan tombol daftar satu peran di semua halaman.
     */
    pendaftaranPeserta: portal && `${portal}/program/bimbel-ayo-kuliah-2027/daftar/peserta`,
    pendaftaranTentor: portal && `${portal}/program/bimbel-ayo-kuliah-2027/daftar/tentor`,
    pendaftaranFasilitator: portal && `${portal}/program/bimbel-ayo-kuliah-2027/daftar/fasilitator`,
    /** Halaman Seminar Ayo Kuliah di portal (tombol daftar seminar ada di halaman itu). */
    pendaftaranSeminar: portal && `${portal}/program/seminar-ayo-kuliah-2027`,
    /** Pemeriksa keaslian sertifikat dan surat memakai kode di dokumen. */
    verifikasi: portal && `${portal}/v`,
    /** Aplikasi K3 di Google Play, dan halaman pengembangnya. */
    playPengembang: "https://play.google.com/store/apps/dev?id=8448452347956018679",
    playMandu: "https://play.google.com/store/apps/details?id=com.khrlanamm.mandu",
    playSabuSaku: "https://play.google.com/store/apps/details?id=com.sabu.saku",
  },

  /** Media sosial dan kontak. Yang kosong tidak ditampilkan. */
  social: {
    instagram: "https://www.instagram.com/komunitaskertaskosong",
    linkedin: "https://www.linkedin.com/company/komunitaskertaskosong",
    youtube: "https://www.youtube.com/@komunitaskertaskosong",
    tiktok: "",
    /** Nomor WhatsApp resmi komunitas, format https://wa.me/62xxxxxxxxxx */
    whatsapp: "https://wa.me/6282301164329",
    email: "halo@kertaskosong.id",
  },
} as const;

/** Nomor WhatsApp sekretariat untuk dibaca orang, diturunkan dari tautannya: "0823-0116-4329". */
export const nomorWhatsapp = site.social.whatsapp
  .replace(/^https:\/\/wa\.me\/62/, "0")
  .replace(/^(\d{4})(\d{4})(\d+)$/, "$1-$2-$3");

/** Tautan WhatsApp sekretariat dengan pesan awal, supaya obrolan tidak dimulai kosong. Kosong bila nomornya kosong. */
export const waDengan = (pesan: string): string =>
  site.social.whatsapp && `${site.social.whatsapp}?text=${encodeURIComponent(pesan)}`;

/** Tautan email kemitraan dengan subjek yang diminta di halaman Kontak. */
export const emailKemitraan = `mailto:${site.social.email}?subject=${encodeURIComponent("Kemitraan - [nama instansi]")}`;

export interface MenuUtama {
  href: string;
  label: string;
  /** Halaman lain yang menandai menu ini aktif, walau alamatnya bukan di bawah `href`. */
  anak?: readonly string[];
}

export const nav: readonly MenuUtama[] = [
  { href: "/", label: "Beranda" },
  { href: "/tentang", label: "Tentang", anak: ["/perjalanan", "/karya-digital"] },
  { href: "/program", label: "Program" },
  { href: "/bimbel", label: "Bimbel" },
  { href: "/dampak", label: "Dampak" },
  { href: "/galeri", label: "Galeri" },
  { href: "/kegiatan", label: "Kegiatan" },
  { href: "/ayo-terlibat", label: "Ayo Terlibat", anak: ["/panduan-relawan"] },
  { href: "/kontak", label: "Kontak" },
];

/** Tautan lengkap untuk footer. Tautan yang kosong tidak ditampilkan. */
export const peta: readonly { judul: string; tautan: readonly { href: string; label: string }[] }[] = [
  {
    judul: "Tentang",
    tautan: [
      { href: "/tentang", label: "Tentang Kami" },
      { href: "/perjalanan", label: "Perjalanan" },
      { href: "/dampak", label: "Dampak" },
      { href: "/kegiatan", label: "Kegiatan" },
      { href: "/galeri", label: "Galeri" },
      { href: "/karya-digital", label: "Karya Digital" },
    ],
  },
  {
    judul: "Program #4AYO",
    tautan: [
      { href: "/program/ayo-membaca", label: "Ayo Membaca" },
      { href: "/program/ayo-menulis", label: "Ayo Menulis" },
      { href: "/program/ayo-kuliah", label: "Ayo Kuliah" },
      { href: "/program/ayo-berbagi", label: "Ayo Berbagi" },
      { href: "/bimbel", label: "Bimbel Ayo Kuliah" },
    ],
  },
  {
    judul: "Lainnya",
    tautan: [
      { href: "/daftar", label: "Daftar Ayo Kuliah 2027" },
      { href: site.links.portal, label: "Masuk Portal" },
      { href: "/ayo-terlibat", label: "Ayo Terlibat" },
      { href: "/ayo-terlibat#donasi", label: "Donasi" },
      { href: "/kontak", label: "Kontak" },
      { href: site.links.verifikasi, label: "Periksa sertifikat atau surat" },
      { href: "/privasi", label: "Kebijakan Privasi" },
    ],
  },
];
