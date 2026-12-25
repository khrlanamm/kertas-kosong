/** Isi halaman Program #4AYO. Sumber: Community Profile K3 2026 dan dokumentasi kegiatan. */

export const pengantar4ayo =
  "Kami menjalankan model pemberdayaan empat pilar yang dikenal dengan #4AYO. Dimulai dari menumbuhkan minat baca, melatih kepenulisan kritis, mendampingi pendaftaran kuliah, hingga menciptakan siklus alumni yang saling memberdayakan.";

export const gerakan = [
  {
    slug: "ayo-membaca",
    nama: "Ayo Membaca",
    ringkas: "Menumbuhkan budaya baca yang sistematis lewat Sabu Saku: Satu Bulan Satu Buku.",
    ilustrasi: "baca",
  },
  {
    slug: "ayo-menulis",
    nama: "Ayo Menulis",
    ringkas: "Melatih berpikir kritis lewat Sabu Saka: Satu Bulan Satu Karya.",
    ilustrasi: "tulis",
  },
  {
    slug: "ayo-kuliah",
    nama: "Ayo Kuliah",
    ringkas: "Seminar, bimbel gratis, tryout, konsultasi, sampai pendampingan hari tes.",
    ilustrasi: "kuliah",
  },
  {
    slug: "ayo-berbagi",
    nama: "Ayo Berbagi",
    ringkas: "Gerakan 1000 Baju Lebaran untuk anak yatim dan sinergi alumni.",
    ilustrasi: "berbagi",
  },
] as const;

export const kegiatanAyoKuliah = [
  { nama: "Seminar Ayo Kuliah", isi: "Seminar gratis tentang alasan kuliah, pemilihan jurusan, jalur masuk, dan beasiswa, dibawakan alumni dan mahasiswa." },
  { nama: "Bimbel gratis", isi: "Bimbingan belajar intensif persiapan UTBK-SNBT oleh tentor relawan." },
  { nama: "Tryout", isi: "Tryout untuk mengukur kesiapan dan memantau kemajuan peserta." },
  { nama: "Layanan konsultasi", isi: "Konsultasi jurusan, jalur masuk PTN dan PTS, serta informasi beasiswa." },
  { nama: "Kunjungan rumah", isi: "Datang ke rumah untuk membantu siswa yang terkendala restu orang tua atau masalah keluarga." },
  { nama: "Pendampingan tes", isi: "Bantuan informasi tempat tes dan penginapan selama tes masuk perguruan tinggi." },
];

/** `kegiatan` = nama berkas di content/kegiatan, untuk menautkan tema ke halaman rinciannya. Kosong berarti belum ada halamannya. */
export const seminar: { tahun: string; waktu: string; tema: string; materi: string; kegiatan?: string }[] = [
  {
    tahun: "2018",
    waktu: "28 Januari",
    tema: "Kuliah, Siapa Takut?",
    materi: "Alasan harus kuliah, persiapan menuju kuliah, pemilihan jurusan, tips dan trik SBMPTN",
  },
  {
    tahun: "2024",
    kegiatan: "seminar-ayo-kuliah-2024",
    waktu: "7 Januari, SMAN 1 Sukodadi",
    tema: "Inklusifitas Pendidikan Tinggi: Siapa Saja Bisa Berkuliah!",
    materi: "Tips dan trik lolos PTN, jalur masuk, dan beasiswa",
  },
  {
    tahun: "2025",
    kegiatan: "seminar-ayo-kuliah-2025",
    waktu: "25 Januari, SMAN 1 Sukodadi",
    tema: "Membangun Asa, Menggapai Cita",
    materi: "Kenapa harus kuliah, menggali potensi diri dan jurusan, jalur kuliah dan beasiswa",
  },
  {
    tahun: "2026",
    kegiatan: "seminar-ayo-kuliah-2026",
    waktu: "24 Januari, SMAN 1 Dukun, Gresik",
    tema: "Bersama Menata Diri untuk Mengejar Mimpi",
    materi: "Kenapa kita harus kuliah, kuliah dengan beasiswa, strategi memilih jurusan disertai tes minat bakat",
  },
  {
    tahun: "2027",
    kegiatan: "seminar-ayo-kuliah-2027",
    waktu: "16 Januari, SMAN 1 Kembangbahu, Lamongan",
    tema: "Dari Mimpi, Menjadi Nyata. Dari Perjuangan, Menjadi Cerita.",
    materi: "Kenapa harus kuliah, beasiswa kuliah, mengenal dan mempersiapkan dunia perkuliahan",
  },
];

interface LangkahBerbagi {
  judul: string;
  isi: string;
  /** Kosong berarti langkah itu memakai ilustrasi, karena belum ada dokumentasinya. */
  foto?: string;
  alt?: string;
  /** Kelas posisi potongan foto, ditulis utuh supaya terbaca Tailwind. */
  posisi?: string;
}

export const alurBerbagi: readonly LangkahBerbagi[] = [
  { judul: "Celengan Akhirat", isi: "Celengan dibagikan kepada para donatur, dan donasi juga bisa disalurkan secara digital.", foto: "berbagi/celengan-akhirat-2026.jpg", alt: "Deretan Celengan Akhirat yang siap dibagikan" },
  { judul: "Data penerima", isi: "Data penerima dikumpulkan dari relawan di berbagai daerah." },
  { judul: "Buka celengan", isi: "Celengan biasanya dibuka bersama-sama, diiringi buka puasa bersama.", foto: "berbagi/buka-bersama-2026.jpg", alt: "Relawan duduk melingkar di tikar saat buka puasa bersama", posisi: "object-left" },
  { judul: "Belanja dan pengemasan", isi: "Baju dibeli dan dikemas sesuai ukuran tiap anak.", foto: "berbagi/belanja-baju-2020.jpg", alt: "Relawan memilih baju Lebaran di toko" },
  { judul: "Penyaluran langsung", isi: "Paket diantar ke rumah penerima menjelang Lebaran.", foto: "berbagi/penyaluran-tangan-2026.jpg", alt: "Tangan relawan menyerahkan tas berisi baju Lebaran" },
];

interface CapaianBerbagi {
  tahun: string;
  isi: string;
  jumlah: number;
  satuan: "anak" | "baju";
  /** Donasi terkumpul dalam rupiah, seperti yang diumumkan kepada para donatur. */
  donasi?: number;
}

/** Hasil Gerakan 1000 Baju Lebaran. Angka tahun lain belum terdata, jadi tidak ditampilkan. Tahun terbaru paling bawah. */
export const capaianBerbagi: readonly CapaianBerbagi[] = [
  { tahun: "2018", isi: "Baju untuk 70 anak yatim piatu", jumlah: 70, satuan: "anak" },
  { tahun: "2020", isi: "69 anak yatim", jumlah: 69, satuan: "anak" },
  { tahun: "2024", isi: "123 baju untuk 104 anak", jumlah: 123, satuan: "baju", donasi: 10_009_000 },
  { tahun: "2025", isi: "137 baju untuk anak yatim", jumlah: 137, satuan: "baju", donasi: 10_105_000 },
  { tahun: "2026", isi: "Baju untuk 150 anak yatim dan piatu", jumlah: 150, satuan: "anak", donasi: 11_872_500 },
];
