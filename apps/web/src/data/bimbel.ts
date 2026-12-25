/** Isi halaman Bimbel Ayo Kuliah. */

import { site } from "../config/site";
import { kapanDaftar, pengumumanBimbel } from "./pendaftaran";

export const materi = [
  "Penalaran Umum (PU)",
  "Pengetahuan dan Pemahaman Umum (PPU)",
  "Pemahaman Bacaan dan Menulis (PBM)",
  "Pengetahuan Kuantitatif (PK)",
  "Literasi Ilmu Pengetahuan (LIP)",
  "Literasi dalam Bahasa Inggris (LBE)",
  "Penalaran Matematika (PM)",
];

/** Data per angkatan. `kegiatan` = nama berkas di content/kegiatan. Isi `null` untuk angka yang belum terdata; baris itu tampil sebagai tanda pisah. */
export const angkatan = [
  {
    tahun: "2026",
    kegiatan: "bimbel-ayo-kuliah-2026",
    waktu: "2 Maret - 12 April",
    bentuk: "Daring lewat Zoom",
    kelas: "2 kelas",
    peserta: "171 siswa",
    tentor: "14 tentor",
    fasilitator: "14 fasilitator",
    durasi: "90 menit",
  },
  {
    tahun: "2025",
    kegiatan: "bimbel-ayo-kuliah-2025",
    waktu: "10 Maret - 20 April",
    bentuk: "Daring lewat Zoom",
    kelas: "3 kelas",
    peserta: "74 peserta",
    tentor: "21 tentor",
    fasilitator: "9 fasilitator",
    durasi: "75 menit",
  },
  {
    tahun: "2024",
    kegiatan: "bimbel-snbt-2024",
    waktu: "18 Maret - 27 April",
    bentuk: "Daring dan luring (Sabtu, di SMAN 1 Sukodadi)",
    kelas: "6 kelas",
    peserta: "68 peserta",
    tentor: "23 tentor",
    fasilitator: "9 pendamping",
    durasi: "60 menit",
  },
];

/** Cara kerja program, satu butir per baris. Alur tiga fase untuk stepper ada di `alurFase`. */
export const caraKerja = [
  "Ada dua kelas dan tujuh mapel UTBK. Setiap mapel di tiap kelas diampu tentor relawan dan didampingi fasilitator.",
  "Kelas berlangsung daring lewat Google Meet. Tautannya dipasang fasilitator dan hanya terlihat oleh peserta dan staf program yang sudah diterima.",
  "Peserta absen dengan memindai kode QR yang ditampilkan fasilitator, atau mengetik kode 6 digit di portal. Setiap kehadiran memberi poin untuk papan peringkat.",
  "Peserta boleh ikut kelas lain dan tetap mendapat poin. Rekaman dan materi semua kelas bisa dibuka oleh akun yang sudah masuk ke portal.",
  "Peserta yang berhalangan menonton rekaman lalu mengirim abstrak, yang bisa menambah poin.",
  "Tentor menulis soal ke bank soal. Panitia meninjaunya, lalu soal yang disetujui bisa dipakai di tryout.",
  "Tryout diadakan di awal dan menjelang akhir program untuk melihat perkembangan.",
  "Peserta menyepakati kontrak belajar, termasuk ketentuan kehadiran.",
];

/** Alur program untuk stepper: tiga fase bertanggal, lalu penutupan. Tanggalnya data per angkatan, jadi tidak ditulis di sini. */
export const alurFase = [
  {
    judul: "Fase 1",
    isi: "Pertemuan pertama untuk ketujuh mapel di kedua kelas. Tanggal setiap fase ditetapkan panitia, diumumkan untuk tiap angkatan, dan bisa dilihat di portal.",
    lebar: 1,
  },
  { judul: "Fase 2", isi: "Pertemuan kedua untuk ketujuh mapel di kedua kelas, di dalam rentang tanggal fase kedua.", lebar: 1 },
  { judul: "Fase 3", isi: "Pertemuan ketiga untuk ketujuh mapel di kedua kelas, di dalam rentang tanggal fase ketiga.", lebar: 1 },
  { judul: "Penutupan", isi: "Graduation & Gear Up, berisi apresiasi dan penguatan mental sebelum tes.", lebar: 1 },
];

export const hasil = [
  {
    tahun: "2026",
    isi: "Rerata skor tryout naik 6 persen, dari 486,46 pada Tryout 1 menjadi 514,81 pada Tryout 2. 15 peserta tercatat lolos SNBT, yaitu di UNESA (7), Universitas Negeri Malang (2), UTM (2), ITERA, Universitas Jember, UPN Veteran Jawa Timur, dan Universitas Brawijaya.",
  },
  {
    tahun: "2025",
    isi: "15 peserta tercatat lolos UTBK-SNBT, yaitu di UNESA (5), UTM (3), UNAIR (2), ITS, Polije, PPNS, UNNES, dan Polinema.",
  },
  {
    tahun: "2024",
    isi: "Dari 18 alumni yang mengisi pendataan, 11 diterima lewat SNBT, 5 lewat jalur mandiri, dan 2 lewat SNBP, antara lain di ITS, Universitas Airlangga, Universitas Brawijaya, Universitas Negeri Malang, Universitas Jember, Universitas Trunojoyo Madura, dan UPN Veteran Jawa Timur.",
  },
];

export const jangkauan2026 = {
  ringkas: [
    { angka: "171", label: "siswa" },
    { angka: "50", label: "sekolah" },
    { angka: "15", label: "kota" },
  ],
  sebaran:
    "Sebanyak 74,3 persen peserta dari Gresik, 13,5 persen dari Lamongan, dan 12,3 persen dari kota lain, antara lain Surabaya, Jombang, Tuban, Bojonegoro, Probolinggo, Ponorogo, Banyumas, Bekasi, Depok, Jakarta Selatan, Bandar Lampung, Medan, dan Binjai.",
};

/** Sebaran peserta 2026. Persentase hanya tersedia untuk tiga kelompok ini. */
export const sebaran2026 = [
  { nama: "Gresik", persen: 74.3 },
  { nama: "Lamongan", persen: 13.5 },
  { nama: "Kota lain", persen: 12.3 },
];

/** 15 kota asal peserta 2026, untuk peta jangkauan. */
export const kotaJangkauan = [
  { nama: "Lamongan", lintang: -7.12, bujur: 112.42, jatim: true },
  { nama: "Gresik", lintang: -7.16, bujur: 112.65, jatim: true },
  { nama: "Surabaya", lintang: -7.26, bujur: 112.75, jatim: true },
  { nama: "Jombang", lintang: -7.55, bujur: 112.23, jatim: true },
  { nama: "Tuban", lintang: -6.9, bujur: 112.05, jatim: true },
  { nama: "Bojonegoro", lintang: -7.15, bujur: 111.88, jatim: true },
  { nama: "Probolinggo", lintang: -7.75, bujur: 113.22, jatim: true },
  { nama: "Ponorogo", lintang: -7.87, bujur: 111.46, jatim: true },
  { nama: "Banyumas", lintang: -7.51, bujur: 109.29, jatim: false },
  { nama: "Bekasi", lintang: -6.24, bujur: 106.99, jatim: false },
  { nama: "Depok", lintang: -6.4, bujur: 106.82, jatim: false },
  { nama: "Jakarta Selatan", lintang: -6.26, bujur: 106.81, jatim: false },
  { nama: "Bandar Lampung", lintang: -5.43, bujur: 105.26, jatim: false },
  { nama: "Medan", lintang: 3.59, bujur: 98.67, jatim: false },
  { nama: "Binjai", lintang: 3.6, bujur: 98.49, jatim: false },
];

/** Rerata skor tryout 2026. */
export const tryout2026 = [
  { label: "Tryout 1", skor: 486.46 },
  { label: "Tryout 2", skor: 514.81 },
];

/** Kampus peserta yang tercatat lolos. Sama dengan isi `hasil`. */
export const kampusLolos = [
  { tahun: "2026", kampus: "UNESA", jumlah: 7 },
  { tahun: "2026", kampus: "Universitas Negeri Malang", jumlah: 2 },
  { tahun: "2026", kampus: "UTM", jumlah: 2 },
  { tahun: "2026", kampus: "ITERA", jumlah: 1 },
  { tahun: "2026", kampus: "Universitas Jember", jumlah: 1 },
  { tahun: "2026", kampus: "UPN Veteran Jawa Timur", jumlah: 1 },
  { tahun: "2026", kampus: "Universitas Brawijaya", jumlah: 1 },
  { tahun: "2025", kampus: "UNESA", jumlah: 5 },
  { tahun: "2025", kampus: "UTM", jumlah: 3 },
  { tahun: "2025", kampus: "UNAIR", jumlah: 2 },
  { tahun: "2025", kampus: "ITS", jumlah: 1 },
  { tahun: "2025", kampus: "Polije", jumlah: 1 },
  { tahun: "2025", kampus: "PPNS", jumlah: 1 },
  { tahun: "2025", kampus: "UNNES", jumlah: 1 },
  { tahun: "2025", kampus: "Polinema", jumlah: 1 },
];

export const pesertaBimbel = {
  sasaran: "Siswa kelas XII SMA, SMK, dan sederajat, serta lulusan (gap year) yang akan mengikuti UTBK-SNBT.",
  syarat: [
    `Punya akun Google atau email yang sudah diverifikasi untuk masuk ke ${site.portalNama}.`,
    "Melengkapi profil: data diri, alamat, pendidikan, nomor HP, username Instagram, pilihan kampus dan jurusan, dan foto profil. Peserta di bawah 18 tahun juga butuh izin orang tua atau wali.",
    "Menjawab pertanyaan pendaftaran, misalnya surat motivasi.",
    "Berkomitmen mengikuti rangkaian bimbingan sampai selesai dan menyepakati kontrak belajar.",
  ],
  didapat: [
    "Belajar intensif dalam tiga fase, untuk tujuh mapel UTBK.",
    "Tentor relawan dari berbagai kampus, diseleksi panitia lewat berkas dan wawancara.",
    "Rekaman kelas dan materi, termasuk dari kelas lain.",
    "Latihan soal.",
    "Tryout.",
    "Poin kehadiran dan papan peringkat.",
    "Jejaring.",
  ],
  seleksi:
    "Seleksi dilakukan panitia. Tergantung programnya, pendaftar peserta ditinjau panitia satu per satu atau diterima otomatis selama kuota masih ada.",
  jadwal: `Pendaftaran peserta angkatan 2027 dibuka ${kapanDaftar("peserta")}, dan pendaftaran tentor ${kapanDaftar("tentor")}. Posisi fasilitator khusus untuk anggota Divisi Acara dan Fasilitator K3. Peserta, tentor, dan fasilitator yang lolos diumumkan di portal pada ${pengumumanBimbel}.`,
};

/**
 * Pertanyaan umum. Dipecah per butir supaya halaman Ayo Terlibat memakai teks yang sama persis
 * untuk butir yang juga ditanyakan calon peserta.
 */
export const faqGratis = {
  q: "Apakah bimbel dan seminarnya gratis?",
  a: "Ya. Seminar dan bimbel diselenggarakan gratis, tanpa biaya apa pun.",
};

export const faqSiapaBoleh = {
  q: "Siapa yang boleh ikut bimbel?",
  a: "Siswa kelas XII SMA, SMK, dan sederajat, juga lulusan (gap year) yang akan mengikuti UTBK-SNBT, dari mana saja, karena kelasnya daring.",
};

export const faqKapanDibuka = {
  q: "Kapan pendaftaran dibuka?",
  a: `Untuk angkatan 2027, pendaftaran peserta dibuka ${kapanDaftar("peserta")}, dan pendaftaran tentor ${kapanDaftar("tentor")}. Posisi fasilitator khusus untuk anggota Divisi Acara dan Fasilitator K3. Hasil seleksi diumumkan di portal pada ${pengumumanBimbel}. Untuk angkatan berikutnya, tanggalnya diumumkan di Instagram @komunitaskertaskosong dan di portal.`,
};

export const faqCaraDaftar = {
  q: "Bagaimana cara mendaftar dan apa saja yang diisi?",
  a: `Semua pendaftaran, untuk peserta, tentor, dan fasilitator, lewat ${site.portalNama} dengan akun Google atau email yang sudah diverifikasi. Pertama lengkapi profil sekali: data diri, alamat, pendidikan, nomor HP, username Instagram, dan foto profil. Siswa dan gap year juga mengisi pilihan kampus dan jurusan. Lalu isi formulir program: pertanyaan dari panitia, misalnya surat motivasi atau unggahan berkas, dan persetujuan. Tentor dan fasilitator juga memilih mapel. Peserta di bawah 18 tahun butuh izin orang tua atau wali. Foto profil di pendaftaran dan berkas yang kamu unggah hanya bisa dilihat kamu dan panitia.`,
};

export const faqSeleksi = {
  q: "Bagaimana proses seleksinya?",
  a: "Seleksi dilakukan panitia. Tentor dan fasilitator selalu ditinjau panitia satu per satu, dan calon tentor juga diwawancarai. Untuk peserta, tergantung programnya: ada yang ditinjau panitia, ada yang diterima otomatis selama kuota masih ada. Jawabanmu bisa diubah selama pendaftaran masih dibuka. Setelah ditutup, hubungi panitia bila ada yang perlu diperbaiki. Pendaftar yang tidak diterima tidak bisa mendaftar ulang di angkatan yang sama. Statusmu bisa kamu lihat di portal.",
};

export const faqSatuPeran = {
  q: "Bisakah saya ikut lebih dari satu program atau peran?",
  a: "Seminar dan bimbel boleh diikuti keduanya dengan satu akun. Untuk bimbel, satu orang hanya bisa punya satu peran, misalnya peserta saja atau tentor saja. Kalau ingin berganti peran, keluar dulu dari program yang sedang diikuti atau hubungi panitia.",
};

export const faqRekaman = {
  q: "Siapa yang bisa melihat rekaman kelas?",
  a: "Semua akun yang sudah masuk ke portal dengan email terverifikasi, termasuk yang bukan peserta program. Dengan begitu peserta bisa belajar dari kelas lain. Rekaman memuat wajah dan suara pengajar dan peserta, jadi kami meminta persetujuan saat pendaftaran, dan persetujuan orang tua atau wali untuk peserta di bawah 18 tahun. Rekaman diturunkan paling lambat 12 bulan setelah program berakhir. Ingin rekaman diturunkan lebih awal? Hubungi panitia lewat email.",
};

export const faqHapusData = {
  q: "Bagaimana cara menghapus data saya?",
  a: "Buka halaman Profil di portal lalu hapus akunmu. Pendaftaran, absen, poin, abstrak, koreksi poin, jawaban beserta berkasnya, dan foto profilmu ikut terhapus. Kamu juga bisa keluar dari program tanpa menghapus akun. Rekaman kelas disimpan di Google Drive atau YouTube, jadi untuk menurunkannya hubungi panitia. Rinciannya ada di halaman Kebijakan Privasi.",
};

export const faqBimbel = [
  faqGratis,
  faqSiapaBoleh,
  faqKapanDibuka,
  faqCaraDaftar,
  faqSeleksi,
  faqSatuPeran,
  {
    q: "Kelasnya lewat apa dan bagaimana jadwalnya?",
    a: "Kelas berlangsung daring lewat Google Meet. Ada dua kelas dan tujuh mapel, dan setiap mapel punya tiga pertemuan, satu di tiap fase. Jadwal ada di portal, dan tautan Meet muncul setelah kamu diterima. Semua jam di portal ditulis dalam WIB.",
  },
  {
    q: "Bagaimana cara absen di kelas?",
    a: "Fasilitator menampilkan kode QR di layar kelas. Pindai dengan kamera ponselmu, masuk ke portal bila diminta, dan absenmu tercatat. Kalau tidak bisa memindai, misalnya karena kamu mengikuti kelas dari ponsel yang sama, ketik kode 6 digit yang tampil di sebelah QR di halaman absen portal. Kodenya berganti secara berkala, jadi absen selagi kode masih tampil.",
  },
  {
    q: "Untuk apa poin dan papan peringkat?",
    a: "Setiap kehadiran memberi poin. Fasilitator bisa menambah poin bonus, dan abstrak yang diterima juga menambah poin. Papan peringkat menampilkan poin semua peserta dengan nama depan dan inisial, misalnya \"Siti A.\", dan bisa dilihat akun yang sudah masuk ke portal.",
  },
  {
    q: "Boleh ikut kelas lain?",
    a: "Boleh. Kamu bisa hadir di kelas lain dan tetap mendapat poin kehadiran. Rekaman dan materi semua kelas juga bisa kamu buka, jadi kamu bisa belajar dari kelas lain kapan saja.",
  },
  {
    q: "Bagaimana kalau tidak bisa hadir di kelas?",
    a: "Sampaikan izin kepada fasilitator, lalu tonton rekaman dan kirim abstrak lewat portal sebelum batas waktunya. Abstrak yang diterima menambah poin. Peserta yang berkali-kali tidak hadir tanpa keterangan bisa dikeluarkan sesuai kontrak belajar.",
  },
  faqRekaman,
  faqHapusData,
];
