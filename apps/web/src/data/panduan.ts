/**
 * Buku Panduan Tentor dan Fasilitator Bimbel Ayo Kuliah, dibaca di /panduan-relawan.
 *
 * Sumber buku (HTML dan skrip render) ada di luar repo, di folder "Ayo Kuliah 2027/Panduan Relawan" milik panitia.
 * Untuk angkatan berikutnya: render ulang buku, taruh PDF baru di public/panduan/, lalu ubah isi di sini.
 * Alamat /panduan-relawan tetap sama, jadi QR dan tautan yang sudah dibagikan tetap berlaku.
 */
export const panduanRelawan = {
  alamat: "/panduan-relawan",
  berkas: "/panduan/panduan-relawan-bimbel-ayo-kuliah-2027.pdf",
  namaUnduhan: "Panduan Relawan Bimbel Ayo Kuliah 2027.pdf",
  judul: "Panduan Tentor dan Fasilitator Bimbel Ayo Kuliah 2027",
  ringkas:
    "Buku panduan untuk calon tentor dan relawan yang bertugas: tugas pokok, timeline, beban mengajar, cara mendaftar, akses portal, absen QR, etika, dan kontak.",
  halaman: 30,
  ukuran: "4 MB",
  edisi: "Desember 2026",
} as const;
