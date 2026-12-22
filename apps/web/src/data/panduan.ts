/**
 * Buku Panduan Tentor dan Fasilitator Bimbel Ayo Kuliah, dibaca di /panduan-relawan.
 *
 * Sumber buku (HTML dan skrip render) ada di luar repo, di folder "Ayo Kuliah 2027/Panduan Relawan" milik panitia.
 * Untuk angkatan berikutnya: render ulang buku, taruh PDF baru di public/panduan/, lalu ubah isi di sini.
 * Alamat /panduan-relawan tetap sama, jadi QR dan tautan yang sudah dibagikan tetap berlaku.
 *
 * Saat mendesain ulang buku: jangan pakai gradien CSS untuk latar halaman. Chromium mencetaknya sebagai tiling pattern,
 * dan pdf.js di Safari iOS menggambar pola itu hitam. Garis kertas edisi 2027 memakai satu SVG seukuran halaman.
 */
export const panduanRelawan = {
  alamat: "/panduan-relawan",
  /** `?v=` dinaikkan tiap PDF diganti: browser menyimpan PDF selama 1 jam, jadi tanpa itu pembaca baru masih mendapat berkas lama. */
  berkas: "/panduan/panduan-relawan-bimbel-ayo-kuliah-2027.pdf?v=2026-12-22b",
  namaUnduhan: "Panduan Relawan Bimbel Ayo Kuliah 2027.pdf",
  judul: "Panduan Tentor dan Fasilitator Bimbel Ayo Kuliah 2027",
  ringkas:
    "Buku panduan untuk calon tentor dan relawan yang bertugas: tugas pokok, timeline, beban mengajar, cara mendaftar, akses portal, absen QR, etika, dan kontak.",
  halaman: 30,
  ukuran: "4 MB",
  edisi: "Desember 2026, revisi 22 Desember",
} as const;
