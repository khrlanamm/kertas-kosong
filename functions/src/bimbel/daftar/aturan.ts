/**
 * Aturan MURNI pendaftaran dan pembatalan program (kontrak bagian 8.1 dan 8.2). Tanpa Firebase dan tanpa jam global:
 * waktu dan keadaan dokumen disuntik pemanggil. Semua pesan galat kontrak ada di sini supaya pengendali, transaksi,
 * dan tes memakai satu sumber.
 */
import { periksaProfil } from "../../profil.js";
import { dekodeFotoBase64, deteksiTipeFoto, GALAT_FOTO, periksaFoto, type TipeFoto } from "../berkasFoto.js";
import { peranValid, type JendelaDaftar } from "../peran.js";
import { BATAS, type Peran, type Seleksi } from "../skema.js";

// ---------------------------------------------------------------------------------------------
// Pesan galat (persis kontrak 8.1 dan 8.2)
// ---------------------------------------------------------------------------------------------

export const GALAT_PROGRAM_TIDAK_ADA = "Program tidak ditemukan.";
export const GALAT_PROFIL = "Lengkapi profil terlebih dahulu.";
export const GALAT_DITOLAK = "Pendaftaranmu di program ini tidak diterima.";
export const GALAT_KUOTA = "Kuota pendaftaran sudah penuh.";
export const GALAT_BELUM_TERDAFTAR = "Kamu belum terdaftar di program ini.";
export const GALAT_DIPUTUSKAN = "Pendaftaran ini sudah diputuskan panitia. Untuk mundur, buka halaman Data saya.";
export const GALAT_SEMINAR_PERAN = "Seminar hanya untuk peserta.";
/** Kontrak 8.2 tidak menyebut pesan untuk program yang sudah tidak aktif; kalimat ini dipilih sendiri. */
export const GALAT_PROGRAM_TIDAK_AKTIF = "Program sudah tidak aktif. Pendaftaran tidak bisa dibatalkan.";
/** Kontrak 8.2 (A-114): pendaftar seminar yang sudah tercatat hadir tidak bisa membatalkan sendiri. */
export const GALAT_BATAL_SUDAH_HADIR = "Kamu sudah tercatat hadir di seminar ini. Pendaftaran tidak bisa dibatalkan.";
/** Kontrak 8.2 (A-219): `batalDaftarProgram` dan `keluarProgram` seminar selama absen dibuka, bila sudah ada kode salah. */
export const GALAT_BATAL_ABSEN_DIBUKA = "Absen sedang dibuka. Batalkan pendaftaran setelah absen ditutup.";
export const GALAT_KELUAR_ABSEN_DIBUKA = "Absen sedang dibuka. Hapus pendaftaran ini setelah absen ditutup.";

/** Kontrak 8.1 (A-142): akun belum punya foto profil. Foto hanya bisa ditambahkan dari halaman Profil. */
export const GALAT_FOTO_AKUN_BELUM = "Foto profil belum ada. Unggah di halaman Profil lebih dulu.";
/** Kontrak 8.9 (A-141): penyimpanan foto ke Storage gagal. */
export const GALAT_FOTO_SIMPAN = "Foto profil gagal disimpan. Coba lagi.";
/** Kontrak 8.1 (A-164): jenjang di profil tidak ada di daftar jenjang peran itu. */
export const GALAT_JENJANG = "Status pendidikan di profilmu tidak diterima untuk pendaftaran ini.";

export const galatPeranLain = (peranLama: Peran): string => `Kamu sudah mendaftar sebagai ${peranLama} di program ini.`;
export const galatProgramLain = (judul: string): string => `Kamu masih terdaftar di program lain: ${judul}.`;

/**
 * Pesan untuk jendela pendaftaran yang belum atau sudah tidak terbuka; null bila terbuka. Bimbel menyebut perannya
 * ("Pendaftaran tentor belum dibuka."); seminar memakai kalimat lama tanpa peran (`peran` null).
 */
export function galatJendela(jendela: JendelaDaftar, peran: Peran | null): string | null {
  if (jendela === "buka") return null;
  const sebut = peran === null ? "" : ` ${peran}`;
  return jendela === "belum" ? `Pendaftaran${sebut} belum dibuka.` : `Pendaftaran${sebut} sudah ditutup.`;
}

/**
 * Jendela pendaftaran SEMINAR dengan pengecualian daftar di tempat (kontrak 8.1, A-113): pendaftar BARU juga boleh di luar
 * periode `buka`/`tutup` selama absen seminar terbuka (cermin program, `absenTerbuka`). Kirim ulang (pendaftar sudah ada) tetap
 * mengikuti periode biasa. Null bila boleh; selain itu pesan jendela lama (tanpa peran).
 *
 * `adaPendaftarLama`: false untuk pendaftar baru. Pemeriksaan awal `daftarProgram` belum membaca pendaftar, jadi memanggil dengan
 * false (lolos bila periode ATAU absen terbuka); transaksi memeriksa ulang dengan keadaan sebenarnya.
 */
export function galatJendelaSeminar(jendela: JendelaDaftar, absenTerbuka: boolean, adaPendaftarLama: boolean): string | null {
  if (jendela === "buka") return null;
  if (absenTerbuka && !adaPendaftarLama) return null;
  return galatJendela(jendela, null);
}

/**
 * Pesan untuk program bimbel yang sudah berakhir (A-72) dan program yang data pesertanya sudah dihapus (A-209, seminar juga:
 * `peran` null): pendaftaran ditutup walau jendelanya masih terbuka. Dipakai pengendali (sebelum foto ditulis) dan transaksi
 * (pemeriksaan ulang), jadi keduanya selalu sama.
 */
export function galatProgramBerakhir(peran: Peran | null): string {
  return galatJendela("tutup", peran) ?? GALAT_PROGRAM_TIDAK_AKTIF;
}

// ---------------------------------------------------------------------------------------------
// Status dan kuota
// ---------------------------------------------------------------------------------------------

/** Status awal: `diterima` hanya untuk peserta dengan seleksi otomatis; selain itu `menunggu` (seleksi staf selalu manual). */
export function statusAwal(peran: Peran, seleksi: Seleksi): "menunggu" | "diterima" {
  return peran === "peserta" && seleksi === "otomatis" ? "diterima" : "menunggu";
}

/** Angka penghitung dari dokumen program; apa pun selain bilangan terhingga bukan negatif dihitung 0. */
export function jumlahDari(nilai: unknown): number {
  return typeof nilai === "number" && Number.isFinite(nilai) && nilai > 0 ? nilai : 0;
}

/**
 * Kuota bimbel (1..300, tidak ada "tanpa batas"): penuh bila penghitung sudah mencapai kuota. Kuota hilang, nol, atau
 * bukan angka dianggap penuh (condong menutup) supaya pendaftaran tidak terbuka tanpa batas karena data kosong.
 */
export function kuotaPenuhBimbel(kuota: number | null, penghitung: unknown): boolean {
  if (kuota === null || !Number.isFinite(kuota) || kuota < 1) return true;
  return jumlahDari(penghitung) >= kuota;
}

/** Semantik lama seminar: kuota kosong atau 0 berarti tanpa batas; kuota > 0 menjaga penghitung. */
export function kuotaPenuhSeminar(kuota: unknown, penghitung: unknown): boolean {
  return typeof kuota === "number" && kuota > 0 && jumlahDari(penghitung) >= kuota;
}

/** Peran yang tersimpan di dokumen pendaftar; kosong atau tak dikenal dibaca `peserta` (dokumen lama). */
export function peranPendaftar(dok: { peran?: unknown } | null | undefined): Peran {
  const p = dok?.peran;
  return peranValid(p) ? p : "peserta";
}

/**
 * Galat bila pendaftar yang sudah ada tidak boleh diubah lewat `daftarProgram`: `ditolak` bersifat lengket per program,
 * dan satu orang hanya punya satu peran per program. Null bila boleh (kirim ulang = ubah data).
 */
export function galatPendaftarLama(lama: { status?: unknown; peran?: unknown }, peran: Peran): string | null {
  if (lama.status === "ditolak") return GALAT_DITOLAK;
  const peranLama = peranPendaftar(lama);
  return peranLama === peran ? null : galatPeranLain(peranLama);
}

/** Id mapel program (`program.mapel[].id`) untuk validasi pilihan mapel staf; entri yang rusak dilewati. */
export function idMapelProgram(program: { mapel?: unknown }): string[] {
  if (!Array.isArray(program.mapel)) return [];
  const hasil: string[] = [];
  for (const m of program.mapel) {
    const id = typeof m === "object" && m !== null ? (m as { id?: unknown }).id : undefined;
    if (typeof id === "string") hasil.push(id);
  }
  return hasil;
}

// ---------------------------------------------------------------------------------------------
// Pembatalan
// ---------------------------------------------------------------------------------------------

/**
 * Status program bimbel yang tidak terlihat oleh peserta (`draf`, `dihapus`): pembatalan memperlakukannya persis seperti id
 * yang tidak ada ("Program tidak ditemukan."), supaya keberadaan program yang belum terbit atau sedang dihapus tidak bocor
 * lewat selisih pesan galat. Program `selesai` atau yang sudah berakhir pernah terbit, jadi tetap mendapat pesan "tidak aktif".
 */
export function programTersembunyi(status: unknown): boolean {
  return status === "draf" || status === "dihapus";
}

export type PutusanBatal = "boleh" | "diputuskan";

/**
 * Boleh batal sendiri bila `menunggu`, atau peserta yang diterima otomatis selama periode pendaftaran masih buka.
 * Selain itu (diterima oleh panitia, atau otomatis di luar periode, atau status lain) sudah diputuskan. Seminar: `menunggu`
 * boleh batal kapan saja selama program terbit; untuk status lain pemanggil sudah menolak jendela yang tidak buka lebih dulu.
 */
export function putusanBatal(p: {
  status: unknown;
  peran: Peran;
  seleksi: Seleksi;
  jendela: JendelaDaftar;
}): PutusanBatal {
  if (p.status === "menunggu") return "boleh";
  if (p.status === "diterima" && p.peran === "peserta" && p.seleksi === "otomatis" && p.jendela === "buka") return "boleh";
  return "diputuskan";
}

// ---------------------------------------------------------------------------------------------
// Syarat profil dan jenjang (A-163, A-164)
// ---------------------------------------------------------------------------------------------

/**
 * Profil harus ada dan lengkap (`periksaProfil`) sebelum mendaftar, juga saat kirim ulang. Foto profil dilaporkan terpisah,
 * hanya bila sisanya sudah lengkap. Null bila boleh.
 */
export function galatKelengkapanProfil(profil: unknown, sekarang: Date): string | null {
  if (profil === undefined || profil === null) return GALAT_PROFIL;
  const kurang = periksaProfil(profil, sekarang);
  if (kurang.some((k) => k !== "adaFoto")) return GALAT_PROFIL;
  return kurang.length > 0 ? GALAT_FOTO_AKUN_BELUM : null;
}

/**
 * Syarat jenjang peran itu, HANYA untuk pendaftar baru. Daftar kosong berarti pendaftaran peran itu belum dibuka (`peran` null
 * untuk seminar). Null bila boleh.
 */
export function galatJenjang(diterima: readonly string[], jenjang: unknown, peran: Peran | null): string | null {
  if (diterima.length === 0) return galatJendela("belum", peran);
  return typeof jenjang === "string" && diterima.includes(jenjang) ? null : GALAT_JENJANG;
}

// ---------------------------------------------------------------------------------------------
// Foto
// ---------------------------------------------------------------------------------------------

/** Jumlah byte awal berkas yang diperiksa tanda tangannya (kontrak bagian 3). */
const BYTE_AWAL = 12;

export type HasilSiapFoto =
  | { galat: null; byte: Buffer; tipe: TipeFoto }
  | { galat: string; byte: null; tipe: null };

/**
 * Dekode dan periksa foto dari klien: base64 baku, ukuran <= 1,5 MiB setelah decode, tipe yang dinyatakan cocok dengan
 * 12 byte pertama. Galat selalu "Foto profil tidak valid.".
 */
export function siapkanFoto(foto: { tipe: unknown; base64: unknown }): HasilSiapFoto {
  const d = dekodeFotoBase64(foto.base64);
  if (d.galat !== null) return { galat: d.galat, byte: null, tipe: null };
  const galat = periksaFoto({ ukuranByte: d.byte.length, tipe: foto.tipe, byteAwal: d.byte.subarray(0, BYTE_AWAL) });
  if (galat !== null) return { galat, byte: null, tipe: null };
  return { galat: null, byte: d.byte, tipe: d.tipe };
}

/**
 * Periksa ulang byte foto yang sudah tersimpan sebelum disalin: ukuran 12..`BATAS.fotoMaksByte` dan tanda tangan
 * JPEG/PNG/WebP. Tipe diambil dari tanda tangan. Galat "Foto profil tidak valid.".
 */
export function periksaFotoLama(byte: Uint8Array): HasilSiapFoto {
  const tipe = deteksiTipeFoto(byte);
  if (tipe === null || byte.length > BATAS.fotoMaksByte) return { galat: GALAT_FOTO, byte: null, tipe: null };
  return { galat: null, byte: Buffer.from(byte.buffer, byte.byteOffset, byte.byteLength), tipe };
}
