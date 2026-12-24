/**
 * Status pendaftaran menurut tanggal.
 *
 * Situs ini statis. Halaman dibuat dengan keadaan saat build, lalu `scripts/waktu.ts` menghitung ulang di browser
 * memakai fungsi yang sama. Jadi tombol daftar tetap benar walau website belum di-build ulang.
 */

export interface JadwalDaftar {
  /** Pendaftaran dibuka. ISO dengan zona waktu, misalnya "2026-12-31T00:00:00+07:00". */
  buka: string;
  /** Akhir pendaftaran, yaitu pukul 24.00 WIB di hari terakhir (pukul 00.00 keesokan harinya). */
  tutup: string;
  /** Khusus seminar: sampai kapan peserta yang sudah di lokasi masih bisa mendaftar. */
  lokasiSampai?: string;
}

export type StatusDaftar = "belum" | "dibuka" | "lokasi" | "ditutup";

export function statusDaftar({ buka, tutup, lokasiSampai }: JadwalDaftar, kini: number): StatusDaftar {
  if (kini < Date.parse(buka)) return "belum";
  if (kini < Date.parse(tutup)) return "dibuka";
  if (lokasiSampai && kini < Date.parse(lokasiSampai)) return "lokasi";
  return "ditutup";
}

const WIB = "Asia/Jakarta";
const hariBulan = new Intl.DateTimeFormat("id-ID", { timeZone: WIB, day: "numeric", month: "long" });
const hariBulanPendek = new Intl.DateTimeFormat("id-ID", { timeZone: WIB, day: "numeric", month: "short" });
const lengkap = new Intl.DateTimeFormat("id-ID", { timeZone: WIB, day: "numeric", month: "long", year: "numeric" });
const lengkapPendek = new Intl.DateTimeFormat("id-ID", { timeZone: WIB, day: "numeric", month: "short", year: "numeric" });

/** Hari terakhir pendaftaran. `tutup` sudah jatuh di hari berikutnya, jadi mundur satu milidetik. */
const hariTerakhir = (tutup: string) => new Date(Date.parse(tutup) - 1);

/** Untuk kartu: "31 Des - 15 Jan 2027". */
export const rentangPendek = ({ buka, tutup }: JadwalDaftar) =>
  `${hariBulanPendek.format(new Date(buka))} - ${lengkapPendek.format(hariTerakhir(tutup))}`;

/** Untuk kalimat: "31 Desember 2026 sampai 15 Januari 2027". */
export const rentangPanjang = ({ buka, tutup }: JadwalDaftar) =>
  `${lengkap.format(new Date(buka))} sampai ${lengkap.format(hariTerakhir(tutup))}`;

export interface TampilanDaftar {
  /** Label kecil di kartu. */
  lencana: string;
  /** Teks tombol. */
  tombol: string;
  /** Kalimat di bawah tombol. */
  catatan: string;
  /** Tombol utama (terisi) atau tombol kedua (bergaris). */
  utama: boolean;
  /** Tujuan tombol: formulir pendaftaran atau halaman depan portal. */
  tujuan: "formulir" | "portal";
}

/** Teks tombol, label, dan catatan untuk tiap status. `ajakan` adalah teks tombol saat pendaftaran dibuka. */
export function tampilanDaftar(status: StatusDaftar, jadwal: JadwalDaftar, ajakan: string): TampilanDaftar {
  switch (status) {
    case "belum":
      return {
        lencana: `Dibuka ${hariBulanPendek.format(new Date(jadwal.buka))}`,
        tombol: "Siapkan akun dulu",
        catatan: `Pendaftaran dibuka ${lengkap.format(new Date(jadwal.buka))}. Sambil menunggu, kamu bisa membuat akun di portal.`,
        utama: false,
        tujuan: "formulir",
      };
    case "dibuka":
      return {
        lencana: "Sedang dibuka",
        tombol: ajakan,
        catatan: `Pendaftaran dibuka sampai ${lengkap.format(hariTerakhir(jadwal.tutup))}.`,
        utama: true,
        tujuan: "formulir",
      };
    case "lokasi":
      return {
        lencana: "Hari ini",
        tombol: "Daftar di lokasi",
        catatan: `Hari ini, ${hariBulan.format(new Date(jadwal.tutup))}, pendaftaran khusus untuk yang sudah di lokasi, selama panitia membuka absen.`,
        utama: true,
        tujuan: "formulir",
      };
    case "ditutup":
      return {
        lencana: "Sudah ditutup",
        tombol: "Cek status di portal",
        catatan: "Pendaftaran sudah ditutup. Yang sudah mendaftar bisa melihat statusnya di portal.",
        utama: false,
        tujuan: "portal",
      };
  }
}
