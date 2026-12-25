/**
 * Angka dampak. Angka 2024-2026 dihitung dari jadwal, absensi, dan formulir pendaftaran
 * Bimbel dan Seminar Ayo Kuliah (dicek Desember 2026). Angka lain mencantumkan tahunnya.
 */

export const angkaBeranda = [
  { angka: "2016", label: "mulai bergerak dari Lamongan" },
  { angka: "313", label: "peserta Bimbel Ayo Kuliah 2024-2026" },
  { angka: "58", label: "tentor relawan dari 36 kampus di 3 negara" },
  { angka: "32", label: "fasilitator relawan 2024-2026" },
  { angka: "290", label: "sesi kelas daring, sekitar 350 jam" },
  { angka: "140", label: "siswa hadir di Seminar Ayo Kuliah 2025-2026" },
];

/** Ringkasan Bimbel Ayo Kuliah 2024-2026 untuk halaman Dampak. */
export const dampakBimbel = {
  angka: [
    { angka: "313", label: "peserta bimbel" },
    { angka: "58", label: "tentor relawan dari 36 kampus" },
    { angka: "32", label: "fasilitator relawan" },
    { angka: "290", label: "sesi kelas daring, sekitar 350 jam" },
    // Hapus baris ini saat rekaman 2026 diturunkan, paling lambat 12 April 2027 (12 bulan setelah program berakhir). Hapus juga
    // kalimat rekaman 2026 di pages/dampak.astro (beserta tautannya), faqRekaman di data/bimbel.ts, dan butir Rekaman kelas di
    // pages/privasi.astro.
    { angka: "42", label: "rekaman kelas Bimbel 2026 di YouTube, sekitar 60 jam" },
    { angka: "140", label: "siswa hadir di Seminar Ayo Kuliah 2025-2026" },
  ],
  negara: [
    { negara: "Indonesia", isi: "Tentor dari 34 kampus di Sumatra, Jawa, Bali, Kalimantan, dan Sulawesi" },
    { negara: "Kanada", isi: "Tentor S1 University of British Columbia, 2024" },
    { negara: "Turki", isi: "Tentor S2 Pamukkale University, 2026" },
  ],
  seminar: {
    survei: [
      { angka: "4,7/5", label: "rata-rata keinginan kuliah pendaftar seminar" },
      { angka: "95%", label: "pendaftar memberi skor minat 4 atau 5 untuk lanjut ikut bimbel" },
    ],
    sumber: "Dari formulir pendaftaran Seminar Ayo Kuliah 2025 dan 2026, skala 1 sampai 5.",
  },
};

export interface Capaian {
  tahun: string;
  capaian: string;
  /** Angka beserta satuannya, ditulis pendek karena tampil besar. */
  angka: string;
  /** Penjelas kecil di bawah angka. */
  rincian?: string;
}

/** Capaian per tahun untuk halaman Dampak, tahun terbaru paling atas. */
export const capaian: readonly Capaian[] = [
  { tahun: "2026", capaian: "Siswa mengikuti bimbel", angka: "171 siswa", rincian: "dari 50 sekolah dan 15 kota" },
  { tahun: "2026", capaian: "Asal peserta bimbel", angka: "74,3% Gresik", rincian: "13,5% Lamongan dan 12,3% kota lain" },
  { tahun: "2026", capaian: "Peserta tercatat lolos SNBT", angka: "15 peserta", rincian: "di 7 kampus" },
  { tahun: "2026", capaian: "Kenaikan rerata tryout", angka: "6 persen", rincian: "dari 486,46 menjadi 514,81" },
  { tahun: "2026", capaian: "Tentor dan fasilitator", angka: "28 relawan", rincian: "14 tentor dan 14 fasilitator" },
  { tahun: "2026", capaian: "Kelas daring", angka: "70 sesi", rincian: "105 jam" },
  { tahun: "2026", capaian: "Hadir di Seminar Ayo Kuliah", angka: "68 siswa", rincian: "dari 100 pendaftar, di SMAN 1 Dukun" },
  { tahun: "2026", capaian: "Penerima baju Lebaran", angka: "150 anak", rincian: "yatim dan piatu" },
  { tahun: "2025", capaian: "Siswa mengikuti bimbel", angka: "74 peserta", rincian: "dari 8 sekolah di 3 provinsi" },
  { tahun: "2025", capaian: "Peserta tercatat lolos UTBK-SNBT", angka: "15 peserta", rincian: "di 8 kampus" },
  { tahun: "2025", capaian: "Tentor dan fasilitator", angka: "30 relawan", rincian: "21 tentor dan 9 fasilitator" },
  { tahun: "2025", capaian: "Kelas daring", angka: "105 sesi", rincian: "131 jam" },
  { tahun: "2025", capaian: "Hadir di Seminar Ayo Kuliah", angka: "72 siswa", rincian: "dari 112 pendaftar, di SMAN 1 Sukodadi" },
  { tahun: "2025", capaian: "Baju Lebaran tersalurkan", angka: "137 baju", rincian: "untuk anak yatim" },
  { tahun: "2024", capaian: "Siswa mengikuti bimbel", angka: "68 peserta", rincian: "dari 6 sekolah di 2 kabupaten" },
  {
    tahun: "2024",
    capaian: "Alumni bimbel diterima kuliah",
    angka: "18 alumni",
    rincian: "yang mengisi pendataan: 11 lewat SNBT, 5 jalur mandiri, dan 2 SNBP",
  },
  { tahun: "2024", capaian: "Tentor dan pendamping", angka: "32 relawan", rincian: "23 tentor dan 9 pendamping" },
  { tahun: "2024", capaian: "Kelas daring", angka: "115 sesi", rincian: "115 jam" },
  { tahun: "2024", capaian: "Baju Lebaran tersalurkan", angka: "123 baju", rincian: "untuk 104 anak" },
  { tahun: "2017-2019", capaian: "Siswa didampingi intensif", angka: "Lebih dari 50", rincian: "di Lamongan" },
];
