/**
 * Pendaftaran Ayo Kuliah 2027: satu kartu per peran. Tampil di beranda dan di halaman /daftar.
 *
 * `href` adalah alamat pendek di website (`/daftar/<id>`). Alamat ini juga dicetak di poster dan kode QR.
 * Firebase Hosting mengalihkannya ke formulir di portal (lihat `redirects` di firebase.json).
 * Untuk angkatan berikutnya, ubah tujuan pengalihan di firebase.json dan isi di sini; poster dan QR lama tetap berlaku.
 */
export const pendaftaran = [
  {
    id: "seminar",
    peran: "Seminar Ayo Kuliah",
    judul: "Peserta seminar",
    untuk: "Siswa SMA, SMK, dan sederajat",
    ringkas: "Sabtu, 16 Januari 2027 di SMAN 1 Kembangbahu, Lamongan. Gratis, dapat sertifikat, materi, dan konsumsi.",
    tanggalDaftar: "31 Des 2026 - 15 Jan 2027",
    ikon: "Mic",
    href: "/daftar/seminar",
  },
  {
    id: "peserta",
    peran: "Bimbel Ayo Kuliah",
    judul: "Peserta bimbel",
    untuk: "Siswa kelas XII dan alumni pejuang UTBK-SNBT",
    ringkas: "Bimbel daring gratis untuk tujuh mapel UTBK, tiga fase kelas dan dua tryout.",
    tanggalDaftar: "31 Des 2026 - 31 Jan 2027",
    ikon: "GraduationCap",
    href: "/daftar/peserta",
  },
  {
    id: "tentor",
    peran: "Bimbel Ayo Kuliah",
    judul: "Tentor relawan",
    untuk: "Mahasiswa dan alumni yang menguasai mapel UTBK",
    ringkas: "Mengajar satu sampai tiga mapel UTBK-SNBT secara daring untuk adik-adik pejuang kuliah.",
    tanggalDaftar: "23 Des 2026 - 23 Jan 2027",
    ikon: "BookOpen",
    href: "/daftar/tentor",
    panduan: "/panduan-relawan",
  },
  {
    id: "fasilitator",
    peran: "Bimbel Ayo Kuliah",
    judul: "Fasilitator kelas",
    untuk: "Alumni dan relawan yang siap mendampingi kelas",
    ringkas: "Menjaga kelas daring berjalan lancar: tautan Meet, absen QR, dan mendampingi tentor.",
    tanggalDaftar: "31 Des 2026 - 31 Jan 2027",
    ikon: "Users",
    href: "/daftar/fasilitator",
    panduan: "/panduan-relawan",
  },
] as const;

/** Pengumuman peserta, tentor, dan fasilitator bimbel yang lolos. */
export const pengumumanBimbel = "1 Februari 2027";
