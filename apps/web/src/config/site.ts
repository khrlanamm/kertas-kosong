/**
 * Pengaturan umum website. Ubah di sini, bukan di tiap halaman.
 *
 * Tautan yang dibiarkan kosong ("") tidak ditampilkan di website,
 * jadi aman diisi bertahap.
 */

/** Alamat Portal Bimbel. Kosong = tombol menuju portal dan semua tombol daftar tidak tampil. */
const portal: string = "https://portal.kertaskosong.id";

export const site = {
  name: "Komunitas Kertas Kosong",
  shortName: "Kertas Kosong",
  singkatan: "K3",
  tagline: "Membangun Asa, Menggapai Cita",
  description:
    "Komunitas Kertas Kosong adalah gerakan sosial pendidikan yang lahir sejak 2016 untuk memutus rantai kemiskinan melalui akses pendidikan tinggi.",
  locale: "id_ID",
  lokasi: "Sukodadi, Kabupaten Lamongan, Jawa Timur",

  bimbel: {
    name: "Bimbel Ayo Kuliah",
    /** Angkatan berikutnya. */
    angkatan: "2027",
  },

  links: {
    /** Portal Bimbel (Flutter, web dulu, Android menyusul). */
    portal,
    /**
     * Formulir daftar di portal, satu per peran, memakai alamat tetap program angkatan ini (portal A-184). Masing-masing kosong = tombol daftar peran itu tidak tampil,
     * jadi isi "" untuk menutup pendaftaran satu peran tanpa mengubah halaman lain.
     */
    pendaftaranPeserta: portal && `${portal}/program/bimbel-ayo-kuliah-2027/daftar/peserta`,
    pendaftaranTentor: portal && `${portal}/program/bimbel-ayo-kuliah-2027/daftar/tentor`,
    pendaftaranFasilitator: portal && `${portal}/program/bimbel-ayo-kuliah-2027/daftar/fasilitator`,
    /** Halaman Seminar Ayo Kuliah di portal (tombol daftar seminar ada di halaman itu). */
    pendaftaranSeminar: portal && `${portal}/program/seminar-ayo-kuliah-2027`,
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

export const nav = [
  { href: "/tentang", label: "Tentang" },
  { href: "/program", label: "Program" },
  { href: "/bimbel", label: "Bimbel" },
  { href: "/dampak", label: "Dampak" },
  { href: "/galeri", label: "Galeri" },
  { href: "/kegiatan", label: "Kegiatan" },
  { href: "/ayo-terlibat", label: "Ayo Terlibat" },
] as const;

/** Tautan lengkap untuk footer. */
export const peta = [
  {
    judul: "Tentang",
    tautan: [
      { href: "/tentang", label: "Tentang Kami" },
      { href: "/perjalanan", label: "Perjalanan" },
      { href: "/dampak", label: "Dampak" },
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
      { href: "/kegiatan", label: "Kegiatan" },
      { href: "/galeri", label: "Galeri" },
      { href: "/ayo-terlibat", label: "Ayo Terlibat" },
      { href: "/kontak", label: "Kontak" },
      { href: "/privasi", label: "Kebijakan Privasi" },
    ],
  },
] as const;
