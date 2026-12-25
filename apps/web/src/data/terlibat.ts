/** Isi halaman Ayo Terlibat. */

import { faqCaraDaftar, faqGratis, faqHapusData, faqRekaman, faqSatuPeran, faqSeleksi, faqSiapaBoleh } from "./bimbel";
import { kapanDaftar, kuotaPenuh, pengumumanBimbel } from "./pendaftaran";

export const tentor = {
  kutipan: "Satu Langkah Kecil untuk Pendidikan, Sejuta Harapan untuk Masa Depan.",
  ajakan:
    "Bantu adik-adik pejuang SNBT dari berbagai kota mendapatkan bimbingan belajar gratis yang layak dan berkualitas.",
  posisi: [
    "Tes Potensi Skolastik (PU, PPU, PBM, PK)",
    "Penalaran Matematika",
    "Literasi Ilmu Pengetahuan",
    "Literasi dalam Bahasa Inggris",
  ],
  kebutuhan: "Angkatan 2027 membutuhkan 14 tentor: dua orang untuk tiap mapel, satu di tiap kelas.",
  syarat: [
    "Mahasiswa atau lulusan perguruan tinggi (D3, D4, S1, atau S2) yang menguasai minimal satu mapel UTBK-SNBT. Di profil portal, D3 dan D4 memilih status S1.",
    "Saat mendaftar, kamu memilih satu sampai tiga mapel menurut prioritas, lalu panitia menempatkanmu di satu mapel.",
    "Memiliki semangat berbagi dan jiwa kerelawanan.",
    "Punya laptop atau komputer dan internet yang stabil.",
    "Bersedia mengikuti seluruh rangkaian program, dari technical meeting dan Pembukaan sampai Fase 3 selesai.",
    "Bersedia mengajar secara daring lewat Google Meet dan tampil di rekaman kelas.",
    "Melengkapi profil di portal: data diri, alamat, nomor HP, username Instagram, pendidikan, dan foto profil.",
  ],
  didapat:
    "Sertifikat relawan, kaus Ayo Kuliah 2027, merchandise, pengalaman mengajar, dan jejaring. Tentor didampingi fasilitator di setiap kelas dan bisa menulis soal ke bank soal. Panitia meninjau soal itu, lalu soal yang disetujui bisa dipakai di tryout.",
  alur: ["Daftar di portal", "Seleksi berkas dan wawancara", "Pengumuman", "Technical meeting"],
  jadwal: `Pendaftaran angkatan 2027: ${kapanDaftar("tentor")}. Wawancara dan seleksi berkas 24-31 Januari, pengumuman ${pengumumanBimbel}, technical meeting 7 Februari 2027.`,
};

export const fasilitator = {
  ajakan:
    "Fasilitator menjaga kelas daring berjalan lancar: memasang tautan Google Meet, menampilkan kode QR absen, dan mendampingi tentor. Posisi ini diisi anggota Divisi Acara dan Fasilitator K3. Dari luar divisi? Lihat peran tentor.",
  kebutuhan: `Angkatan 2027 membutuhkan 7 fasilitator, satu orang untuk tiap mapel di kedua kelas.${kuotaPenuh("fasilitator") ? " Semua tempat sudah terisi." : ""}`,
  tugas: [
    "Memasang tautan Google Meet dan tautan rekaman untuk setiap pertemuan.",
    "Membuka absen dan menampilkan kode QR di layar kelas, lengkap dengan kode 6 digit untuk peserta yang tidak bisa memindai.",
    "Menambah atau menghapus kehadiran secara manual bila perlu, dan memberi poin bonus.",
    "Meninjau abstrak peserta yang tidak hadir.",
    "Mendampingi tentor dan memastikan rekaman serta materi bisa dibuka peserta.",
  ],
  syarat: [
    "Bersedia mendampingi kelas secara daring lewat Google Meet dan tampil di rekaman kelas.",
    "Bersedia mengikuti seluruh rangkaian program, dari fase pertama sampai terakhir.",
    "Punya perangkat dan koneksi internet yang stabil untuk menampilkan kode QR saat kelas.",
    "Melengkapi profil di portal: data diri, alamat, nomor HP, username Instagram, pendidikan, dan foto profil, serta memilih mapel yang ingin didampingi.",
  ],
  didapat: "Sertifikat relawan, kaus Ayo Kuliah 2027, merchandise, pengalaman mengelola kelas daring, dan grup untuk saling membantu.",
  alur: ["Daftar di portal", "Seleksi panitia", "Pengumuman", "Technical meeting"],
  jadwal: `${kuotaPenuh("fasilitator") ? "Kuota fasilitator angkatan 2027 sudah penuh" : `Pendaftaran angkatan 2027: ${kapanDaftar("fasilitator")}`}. Pengumuman ${pengumumanBimbel}, technical meeting 7 Februari 2027.`,
};

export const donasi = {
  isi: "Dukung Gerakan 1000 Baju Lebaran dan program pendidikan K3. Donasi dibuka setiap Ramadan.",
  kutipan: "Satu baju layak, satu senyum, satu kebahagiaan di hari raya.",
};

export const kolaborasi =
  "Sekolah, kampus, komunitas, dan perusahaan bisa bekerja sama dalam seminar, bimbingan belajar, penyediaan bahan bacaan, dan program sosial.";

export const faqTerlibat = [
  faqGratis,
  faqSiapaBoleh,
  {
    q: "Apakah saya harus alumni K3 untuk jadi tentor?",
    a: "Tidak. Tentor berasal dari berbagai kampus, di Indonesia dan luar negeri. Yang khusus anggota Divisi Acara dan Fasilitator K3 hanya posisi fasilitator.",
  },
  {
    q: "Apakah tentor dan fasilitator dibayar?",
    a: "Tidak. Semua tentor, fasilitator, dan panitia adalah relawan. Tentor dan fasilitator yang menyelesaikan program mendapat sertifikat relawan. Ada juga kaus Ayo Kuliah 2027 dan merchandise.",
  },
  {
    q: "Berapa waktu yang dibutuhkan tentor?",
    a: "Untuk satu mapel di satu kelas, sekitar 15 jam dari Februari sampai April. Kamu mengajar tiga kali, masing-masing 90 menit, dan menyiapkan materi sekitar 2 jam untuk tiap pertemuan. Sisanya untuk technical meeting dan Pembukaan. Waktu menulis soal tidak termasuk hitungan ini.",
  },
  faqCaraDaftar,
  faqSeleksi,
  {
    q: "Bagaimana calon tentor dihubungi untuk wawancara?",
    a: `Panitia menghubungimu lewat nomor WhatsApp di profilmu, jadi pastikan nomornya aktif. Wawancara dan seleksi berkas berlangsung 24-31 Januari 2027. Hasilnya diumumkan di portal pada ${pengumumanBimbel}. Portal tidak mengirim email atau WhatsApp, jadi buka portal untuk melihat statusmu.`,
  },
  faqSatuPeran,
  {
    q: "Apakah tentor bisa menulis soal?",
    a: "Bisa. Tentor menulis soal untuk mapelnya di bank soal. Panitia meninjau soal itu, dan soal yang disetujui bisa dipakai di tryout.",
  },
  faqRekaman,
  {
    q: "Donasi dipakai untuk apa?",
    a: "Untuk baju Lebaran bagi anak yatim dan piatu lewat Gerakan 1000 Baju Lebaran, dan untuk program pendidikan K3. Donasi juga diarahkan kepada perempuan yang menjadi tulang punggung keluarga. Donasi yang terkumpul pada 2024 sampai 2026 tertulis di halaman Ayo Berbagi.",
    tautan: [{ href: "/program/ayo-berbagi#donasi", label: "Lihat donasi yang terkumpul" }],
  },
  faqHapusData,
];
