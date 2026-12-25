/**
 * Pendaftaran Ayo Kuliah 2027: satu entri per peran. Dipakai kartu daftar (beranda dan /daftar) serta semua tombol daftar.
 *
 * Tanggal hanya ditulis di sini. Status tombol ("Dibuka 31 Des", "Daftar", "Sudah ditutup") dihitung dari `buka` dan `tutup`
 * (lihat `lib/daftar.ts`). Samakan dengan waktu buka dan tutup tiap peran di portal. Bila kuota satu peran di portal sudah
 * terisi, tambahkan `penuh: true` di sini, karena situs ini tidak membaca kuota dari portal.
 *
 * Alamat pendek kertaskosong.id/daftar/<id> dicetak di poster dan kode QR. Firebase Hosting mengalihkannya (lihat `redirects`
 * di firebase.json): seminar ke halaman info seminar di website, tiga peran lain ke formulir di portal. Karena itu `href` di sini
 * langsung ke portal, bukan ke alamat pendek. Kalau tidak, tombol di halaman info seminar akan kembali ke halaman yang sama.
 * Untuk angkatan berikutnya, ubah tujuan pengalihan dan isi di sini; poster dan QR lama tetap berlaku.
 */
import { site } from "../config/site";
import { rentangPanjang, type JadwalDaftar, type StatusDaftar } from "../lib/daftar";

export const pendaftaran = [
  {
    id: "seminar",
    peran: "Seminar Ayo Kuliah",
    judul: "Peserta seminar",
    untuk: "Siswa SMA, SMK, dan sederajat, serta lulusan (gap year)",
    ringkas: "Sabtu, 16 Januari 2027, 08.00-12.00 WIB di SMAN 1 Kembangbahu, Lamongan. Gratis, dapat sertifikat, materi, dan konsumsi.",
    buka: "2026-12-31T00:00:00+07:00",
    tutup: "2027-01-16T00:00:00+07:00",
    lokasiSampai: "2027-01-16T13:00:00+07:00",
    ikon: "Mic",
    href: site.links.pendaftaranSeminar,
    ajakan: "Daftar",
    info: { href: "/kegiatan/seminar-ayo-kuliah-2027", label: "Info seminar" },
  },
  {
    id: "peserta",
    peran: "Bimbel Ayo Kuliah",
    judul: "Peserta bimbel",
    untuk: "Siswa kelas XII dan lulusan SMA/sederajat (gap year)",
    ringkas: "Bimbel daring gratis untuk tujuh mapel UTBK, tiga fase kelas dan dua tryout.",
    buka: "2026-12-31T00:00:00+07:00",
    tutup: "2027-02-01T00:00:00+07:00",
    ikon: "GraduationCap",
    href: site.links.pendaftaranPeserta,
    ajakan: "Daftar",
    info: { href: "/bimbel", label: "Info bimbel" },
  },
  {
    id: "tentor",
    peran: "Bimbel Ayo Kuliah",
    judul: "Tentor relawan",
    untuk: "Mahasiswa dan lulusan perguruan tinggi yang menguasai mapel UTBK",
    ringkas: "Mengajar satu mapel UTBK-SNBT secara daring, tiga pertemuan masing-masing 90 menit. Dapat sertifikat dan kaus relawan.",
    buka: "2026-12-23T00:00:00+07:00",
    tutup: "2027-01-24T00:00:00+07:00",
    ikon: "BookOpen",
    href: site.links.pendaftaranTentor,
    ajakan: "Daftar",
    info: { href: "/panduan-relawan", label: "Baca panduan tentor" },
  },
  {
    id: "fasilitator",
    peran: "Bimbel Ayo Kuliah",
    judul: "Fasilitator kelas",
    untuk: "Khusus anggota Divisi Acara dan Fasilitator K3",
    ringkas: "Menjaga kelas daring berjalan lancar: tautan Meet, absen QR, dan mendampingi tentor.",
    buka: "2026-12-10T00:00:00+07:00",
    tutup: "2027-01-19T00:00:00+07:00",
    // Portal menulis "Kuota sudah penuh" (7 dari 7, 25 Desember 2026). Hapus baris ini bila kuotanya dibuka lagi.
    penuh: true,
    ikon: "Users",
    href: site.links.pendaftaranFasilitator,
    ajakan: "Isi data fasilitator",
    info: { href: "/panduan-relawan", label: "Baca panduan fasilitator" },
  },
] as const satisfies readonly (JadwalDaftar & Record<string, unknown>)[];

export type PeranDaftar = (typeof pendaftaran)[number]["id"];

export const daftarPeran = (id: PeranDaftar) => pendaftaran.find((p) => p.id === id)!;

/** true bila peran itu ditandai `penuh`. Dipakai teks dan tombol lain yang mengajak mendaftar sebagai peran itu. */
export const kuotaPenuh = (id: PeranDaftar) => "penuh" in daftarPeran(id);

/** Rentang pendaftaran satu peran untuk dipakai di dalam kalimat: "31 Desember 2026 sampai 31 Januari 2027". */
export const kapanDaftar = (id: PeranDaftar) => rentangPanjang(daftarPeran(id));

/** Atribut yang dibaca scripts/waktu.ts untuk memperbarui kartu dan tombol daftar di browser. */
export const atributDaftar = (p: (typeof pendaftaran)[number], status: StatusDaftar, ajakan: string = p.ajakan) => ({
  "data-daftar": p.id,
  "data-status": status,
  "data-buka": p.buka,
  "data-tutup": p.tutup,
  "data-lokasi-sampai": "lokasiSampai" in p ? p.lokasiSampai : undefined,
  "data-penuh": "penuh" in p ? "" : undefined,
  "data-ajakan": ajakan,
  "data-formulir": p.href,
  "data-portal": site.links.portal,
});

/** Pengumuman peserta, tentor, dan fasilitator bimbel yang lolos. */
export const pengumumanBimbel = "1 Februari 2027";

/**
 * Batas waktu untuk blok yang berganti sendiri di beranda (lihat `data-tampil-*` di scripts/waktu.ts):
 * semua pendaftaran selesai, lalu seluruh rangkaian Ayo Kuliah 2027 selesai.
 */
export const pendaftaranSelesai = "2027-02-01T00:00:00+07:00";
export const programSelesai = "2027-04-18T00:00:00+07:00";

const seminar = daftarPeran("seminar");
/** Acara seminar selesai. Pendaftaran di lokasi berakhir pada waktu yang sama. */
export const seminarSelesai = "lokasiSampai" in seminar ? seminar.lokasiSampai : seminar.tutup;
