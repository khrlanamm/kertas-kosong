/** Garis waktu halaman Perjalanan. `foto` adalah path di src/assets/foto/. */

export interface Peristiwa {
  tahun: string;
  isi: string;
  foto?: string;
  /** Isi foto untuk pembaca layar. Jangan mengulang `isi`. */
  alt?: string;
  /** Tujuan bila fotonya bisa dibuka, mis. foto yang sama di Galeri. */
  tautan?: string;
  /** Jangkar untuk tautan langsung ke peristiwa ini (dipakai halaman Tentang). */
  id?: string;
}

export const perjalanan: Peristiwa[] = [
  {
    tahun: "2016",
    isi: "K3 dibentuk pada 8 Juli, sebagai reaksi atas ketimpangan pendidikan dan literasi di Lamongan.",
  },
  {
    tahun: "2017",
    isi: "Diluncurkan pada 19 Januari di SMAN 1 Sukodadi dengan tema \"Bergerak Bersama Membangun Bangsa\", bersama Relawan Literasi, MASIS, dan ekstrakurikuler Jurnalistik. Rangkaiannya berupa talkshow inspiratif untuk siswa.",
    foto: "sejarah/launching-2017-poster.jpg",
    alt: "Poster peluncuran Komunitas Kertas Kosong",
  },
  {
    tahun: "2017",
    isi: "Research Journalist Camp, 23-25 Desember di Jegulo, Tuban, bersama ekstrakurikuler KIR, Jurnalistik, dan Teater SMAN 1 Sukodadi.",
    foto: "sejarah/research-journalist-camp-sesi-danau.jpg",
    alt: "Peserta mengikuti sesi di tepi danau",
  },
  {
    tahun: "2018",
    isi: "Seminar Ayo Kuliah 28 Januari, tema \"Kuliah, Siapa Takut?\", diikuti siswa dari berbagai sekolah di Lamongan.",
    foto: "seminar/seminar-2018-foto-panitia.jpg",
    alt: "Panitia dan relawan seminar berfoto bersama",
  },
  {
    tahun: "2018",
    isi: "Radar Lamongan (Jawa Pos), 1 Maret 2018, halaman 23, menulis \"Dana Patungan, Wujudkan Mimpi Anak Sekolah\".",
    foto: "liputan/radar-lamongan-dana-patungan.jpg",
    alt: "Halaman koran Radar Lamongan dengan foto bersama anggota K3",
    tautan: "/galeri#foto-radar-lamongan-dana-patungan",
    id: "liputan-radar-lamongan",
  },
  {
    tahun: "2018",
    isi: "Bimbingan belajar daring dan luring persiapan SBMPTN. Daring Senin sampai Sabtu, luring setiap Minggu.",
    foto: "bimbel/bimbel-2018-kelas-offline.jpg",
    alt: "Suasana kelas luring",
  },
  {
    tahun: "2018",
    isi: "Gerakan 1000 Baju Lebaran menyalurkan baju untuk 70 anak yatim piatu di Lamongan.",
  },
  {
    tahun: "Sampai 2019",
    isi: "Lebih dari 50 siswa di Lamongan mendapat pendampingan intensif pada masa awal K3 (2017-2019). K3 tampil di talkshow Cakrawala BBS TV Surabaya dan menerbitkan buku Para Perebut Mimpi.",
    foto: "liputan/bbs-tv-cakrawala-judul.jpg",
    alt: "Cuplikan talkshow dengan judul Mengenal Komunitas Kertas Kosong",
    id: "liputan-bbs-tv",
  },
  {
    tahun: "2020",
    isi: "Ayo Berbagi tetap berjalan di masa pandemi, tersalurkan ke 69 anak yatim.",
    foto: "berbagi/belanja-baju-2020.jpg",
    alt: "Relawan bermasker memilih baju di toko",
  },
  {
    tahun: "2021",
    isi: "Pelatihan Menulis Puisi secara daring, 8 Agustus.",
  },
  {
    tahun: "2022",
    isi: "Gerakan 1000 Baju Lebaran melalui Celengan Akhirat, bersama MASIS dan KIR SMAN 1 Sukodadi.",
    foto: "berbagi/label-celengan-akhirat-2022.jpg",
    alt: "Label celengan bertuliskan Gerakan 1000 Baju Lebaran untuk Anak Yatim Piatu",
  },
  {
    tahun: "2024",
    isi: "Seminar Ayo Kuliah 7 Januari. Bimbel SNBT 18 Maret sampai 27 April. Ayo Berbagi menyalurkan 123 baju untuk 104 anak. Webinar \"Kiat Mudah Tembus SKD CPNS\" 13 Oktober.",
    foto: "seminar/seminar-2024-foto-bersama.jpg",
    alt: "Foto bersama Seminar Ayo Kuliah 2024 di SMAN 1 Sukodadi",
  },
  {
    tahun: "2025",
    isi: "Seminar Ayo Kuliah 25 Januari. Bimbel UTBK-SNBT 10 Maret sampai 20 April untuk 74 peserta. Graduation & Gear Up 21 April. 137 baju Lebaran tersalurkan. Aplikasi Mandu dirilis.",
    foto: "seminar/seminar-2025-panitia-di-depan-panggung.jpg",
    alt: "Panitia dan pemateri Seminar Ayo Kuliah 2025 di depan panggung",
  },
  {
    tahun: "2026",
    isi: "Seminar Ayo Kuliah 24 Januari di SMAN 1 Dukun, Gresik. Bimbel Ayo Kuliah 2 Maret sampai 12 April menjangkau 171 siswa dari 50 sekolah dan 15 kota. Baju Lebaran tersalurkan ke 150 anak yatim dan piatu di Lamongan. Portal Ayo Kuliah dan tryout daring digunakan.",
    foto: "seminar/seminar-2026-foto-bersama-aula.jpg",
    alt: "Foto bersama peserta dan panitia Seminar Ayo Kuliah 2026 di aula",
  },
];
