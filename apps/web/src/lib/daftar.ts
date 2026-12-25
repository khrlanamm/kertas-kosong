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
  /** Khusus seminar: sampai kapan tombolnya dipakai untuk absen dan daftar di tempat, yaitu satu jam setelah acara selesai. */
  lokasiSampai?: string;
  /** true bila kuota di portal sudah terisi. Diisi dengan tangan, karena situs ini tidak membaca kuota dari portal. */
  penuh?: boolean;
}

export type StatusDaftar = "belum" | "dibuka" | "penuh" | "lokasi" | "ditutup";

export function statusDaftar({ buka, tutup, lokasiSampai, penuh }: JadwalDaftar, kini: number): StatusDaftar {
  if (kini < Date.parse(buka)) return "belum";
  if (kini < Date.parse(tutup)) return penuh ? "penuh" : "dibuka";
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

const tahun = new Intl.DateTimeFormat("id-ID", { timeZone: WIB, year: "numeric" });

/** Untuk kartu: "31 Des 2026 - 15 Jan 2027", atau "2 Jan - 15 Jan 2027" bila tahunnya sama. */
export const rentangPendek = ({ buka, tutup }: JadwalDaftar) => {
  const awal = new Date(buka);
  const akhir = hariTerakhir(tutup);
  const format = tahun.format(awal) === tahun.format(akhir) ? hariBulanPendek : lengkapPendek;
  return `${format.format(awal)} - ${lengkapPendek.format(akhir)}`;
};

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
  /** Isi baris "Pendaftaran" di kartu: rentang tanggal, atau syaratnya saat acara berlangsung. */
  masa: string;
  /** Tombol utama (terisi) atau tombol kedua (bergaris). */
  utama: boolean;
  /** Tujuan tombol: formulir pendaftaran atau halaman depan portal. */
  tujuan: "formulir" | "portal";
}

/** Teks tombol, label, dan catatan untuk tiap status. `ajakan` adalah teks tombol saat pendaftaran dibuka. */
export function tampilanDaftar(status: StatusDaftar, jadwal: JadwalDaftar, ajakan: string): TampilanDaftar {
  const masa = rentangPendek(jadwal);
  switch (status) {
    case "belum":
      return {
        lencana: `Dibuka ${hariBulanPendek.format(new Date(jadwal.buka))}`,
        tombol: "Buat akun dulu",
        catatan: `Pendaftaran dibuka ${lengkap.format(new Date(jadwal.buka))}. Sambil menunggu, kamu bisa membuat akun dan melengkapi profil di portal.`,
        masa,
        utama: false,
        tujuan: "formulir",
      };
    case "dibuka":
      return {
        lencana: "Sedang dibuka",
        tombol: ajakan,
        catatan: `Pendaftaran dibuka sampai ${lengkap.format(hariTerakhir(jadwal.tutup))}.`,
        masa,
        utama: true,
        tujuan: "formulir",
      };
    case "penuh":
      return {
        lencana: "Kuota penuh",
        tombol: "Cek status di portal",
        catatan: "Semua tempat sudah terisi. Yang sudah mendaftar bisa melihat statusnya di portal.",
        masa: "Semua tempat terisi",
        utama: false,
        tujuan: "portal",
      };
    case "lokasi":
      return {
        lencana: "Hari ini",
        tombol: "Absen atau daftar",
        catatan: `Hari ini, ${hariBulan.format(new Date(jadwal.tutup))}, absen dan pendaftaran di tempat lewat portal, setelah panitia membuka absen. Sudah mendaftar? Cukup absen, tidak perlu daftar lagi. Kalau portal masih menulis "Pendaftaran sudah ditutup", tunggu absen dibuka, lalu muat ulang.`,
        masa: "Khusus yang sudah di lokasi, setelah panitia membuka absen",
        utama: true,
        tujuan: "formulir",
      };
    case "ditutup":
      return {
        lencana: "Sudah ditutup",
        tombol: "Cek status di portal",
        catatan: "Pendaftaran sudah ditutup. Yang sudah mendaftar bisa melihat statusnya di portal. Pendaftaran berikutnya diumumkan di Instagram @komunitaskertaskosong.",
        masa,
        utama: false,
        tujuan: "portal",
      };
  }
}
