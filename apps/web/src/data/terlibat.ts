/** Isi halaman Ayo Terlibat. */

import { faqCaraDaftar, faqGratis, faqHapusData, faqRekaman, faqSatuPeran, faqSeleksi, faqSiapaBoleh } from "./bimbel";

/** Alur yang sama untuk tentor dan fasilitator. Seleksi staf selalu dilakukan panitia. */
const alurRelawan = ["Daftar di portal", "Seleksi panitia", "Pengumuman", "Technical meeting"];

/** Jadwal rekrutmen ditetapkan per angkatan, jadi tidak ada tanggal atau tahun di sini. */
const jadwalRelawan =
  "Tanggal buka dan tutup pendaftaran ditetapkan panitia untuk tiap angkatan dan diumumkan lewat Instagram @komunitaskertaskosong dan di portal.";

export const tentor = {
  kutipan: "Satu Langkah Kecil untuk Pendidikan, Sejuta Harapan untuk Masa Depan.",
  ajakan:
    "Bantu adik-adik pejuang SNBT dari seluruh Indonesia mendapatkan akses bimbingan belajar yang layak dan berkualitas.",
  posisi: [
    "Tes Potensi Skolastik (PU, PPU, PBM, PK)",
    "Penalaran Matematika",
    "Literasi dalam Bahasa Indonesia",
    "Literasi dalam Bahasa Inggris",
  ],
  syarat: [
    "Menguasai minimal satu mapel UTBK-SNBT. Saat mendaftar, kamu memilih satu sampai tiga mapel.",
    "Memiliki semangat berbagi dan jiwa kerelawanan.",
    "Bersedia mengikuti seluruh rangkaian program, dari fase pertama sampai terakhir.",
    "Bersedia mengajar secara daring lewat Google Meet dan tampil di rekaman kelas.",
    "Melengkapi data di portal: alamat, nomor HP, foto formal, kampus, jurusan, dan angkatan.",
  ],
  didapat:
    "Sertifikat relawan, pengalaman mengajar, jejaring, dan merchandise. Tentor didampingi fasilitator di setiap kelas dan bisa menulis soal ke bank soal. Panitia meninjau soal itu, lalu soal yang disetujui bisa dipakai di tryout.",
  alur: alurRelawan,
  jadwal: jadwalRelawan,
};

export const fasilitator = {
  ajakan:
    "Fasilitator menjaga kelas daring berjalan lancar: memasang tautan Google Meet, menampilkan kode QR absen, dan mendampingi tentor. Posisi ini banyak diisi alumni.",
  tugas: [
    "Memasang tautan Google Meet dan tautan rekaman untuk setiap pertemuan.",
    "Membuka absensi dan menampilkan kode QR di layar kelas, lengkap dengan kode 6 digit untuk peserta yang tidak bisa memindai.",
    "Menambah atau menghapus kehadiran secara manual bila perlu, dan memberi poin bonus.",
    "Meninjau abstrak peserta yang tidak hadir.",
    "Mendampingi tentor dan memastikan rekaman serta materi bisa dibuka peserta.",
  ],
  syarat: [
    "Bersedia mendampingi kelas secara daring lewat Google Meet dan tampil di rekaman kelas.",
    "Bersedia mengikuti seluruh rangkaian program, dari fase pertama sampai terakhir.",
    "Punya perangkat dan koneksi internet yang stabil untuk menampilkan kode QR saat kelas.",
    "Melengkapi data di portal: alamat, nomor HP, foto formal, kampus, jurusan, dan angkatan, serta memilih mapel yang ingin didampingi.",
  ],
  didapat: "Sertifikat relawan, pengalaman mengelola kelas daring, dan grup untuk saling membantu.",
  alur: alurRelawan,
  jadwal: jadwalRelawan,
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
    q: "Apakah saya harus alumni untuk jadi relawan?",
    a: "Tidak. Tentor berasal dari berbagai kampus dan daerah di Indonesia.",
  },
  faqCaraDaftar,
  faqSeleksi,
  faqSatuPeran,
  {
    q: "Apakah tentor bisa menulis soal?",
    a: "Bisa. Tentor menulis soal untuk mapelnya di bank soal. Panitia meninjau soal itu, dan soal yang disetujui bisa dipakai di tryout.",
  },
  faqRekaman,
  faqHapusData,
];
