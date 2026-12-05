/**
 * Aturan MURNI pendaftaran dan pembatalan program (kontrak bagian 8.1 dan 8.2). Tanpa Firebase dan tanpa jam global:
 * waktu dan keadaan dokumen disuntik pemanggil. Semua pesan galat kontrak ada di sini supaya pengendali, transaksi,
 * dan tes memakai satu sumber.
 */
import { dekodeFotoBase64, deteksiTipeFoto, GALAT_FOTO, periksaFoto, type TipeFoto } from "../berkasFoto.js";
import { peranValid, type JendelaDaftar } from "../peran.js";
import { BATAS, ENUM, type JenisProgram, type Peran, type PlatformSosmed, type Seleksi } from "../skema.js";

// ---------------------------------------------------------------------------------------------
// Pesan galat (persis kontrak 8.1 dan 8.2)
// ---------------------------------------------------------------------------------------------

export const GALAT_PROGRAM_TIDAK_ADA = "Program tidak ditemukan.";
export const GALAT_PROFIL = "Lengkapi profil terlebih dahulu.";
export const GALAT_FOTO_BELUM = "Foto formal belum diunggah.";
export const GALAT_DITOLAK = "Pendaftaranmu di program ini tidak diterima.";
export const GALAT_KUOTA = "Kuota pendaftaran sudah penuh.";
export const GALAT_BELUM_TERDAFTAR = "Kamu belum terdaftar di program ini.";
export const GALAT_DIPUTUSKAN = "Pendaftaran ini sudah diputuskan panitia. Hubungi panitia untuk membatalkan.";
/** Kontrak 8.1: "Seminar hanya peserta dan tanpa foto". */
export const GALAT_SEMINAR_FOTO = "Seminar tidak memakai foto.";
export const GALAT_SEMINAR_PERAN = "Seminar hanya untuk peserta.";
/** Kontrak 8.2 tidak menyebut pesan untuk program yang sudah tidak aktif; kalimat ini dipilih sendiri. */
export const GALAT_PROGRAM_TIDAK_AKTIF = "Program sudah tidak aktif. Pendaftaran tidak bisa dibatalkan.";
/** Kontrak 8.2 (A-114): pendaftar seminar yang sudah tercatat hadir tidak bisa membatalkan sendiri. */
export const GALAT_BATAL_SUDAH_HADIR = "Kamu sudah tercatat hadir di seminar ini. Pendaftaran tidak bisa dibatalkan.";

/** Kontrak 8.1 (A-125): bukti media sosial yang wajib tetapi belum ada, per platform. */
export const GALAT_BUKTI_BELUM: Readonly<Record<PlatformSosmed, string>> = {
  instagram: "Bukti mengikuti Instagram belum diunggah.",
  youtube: "Bukti subscribe YouTube belum diunggah.",
};
/** Kontrak 8.1 (A-125): berkas bukti yang dikirim bukan gambar sah (tipe, ukuran, tanda tangan). */
export const GALAT_BUKTI_TIDAK_VALID: Readonly<Record<PlatformSosmed, string>> = {
  instagram: "Bukti mengikuti Instagram tidak valid.",
  youtube: "Bukti subscribe YouTube tidak valid.",
};
/** Kontrak 8.1 (A-127): `fotoDari` menunjuk pendaftaran atau berkas foto formal milik sendiri yang tidak ada. */
export const GALAT_FOTO_LAMA = "Foto lama tidak ditemukan.";
/** Kontrak 8.1 (A-127): `foto` dan `fotoDari` tidak boleh dikirim bersamaan. */
export const GALAT_FOTO_GANDA = "Pilih satu: unggah foto formal baru atau pakai foto lama.";
/**
 * Kontrak 8.1 (A-142): pendaftaran bimbel tanpa foto formal akun dan tanpa foto pendaftaran lama yang bisa diadopsi. Foto
 * hanya bisa ditambahkan dari halaman Profil.
 */
export const GALAT_FOTO_AKUN_BELUM = "Foto formal belum ada di profil. Unggah foto formal di halaman Profil lebih dulu.";
/** Kontrak 8.9 (A-141): `ambilFoto.akunAdopsi` saat foto akun sudah ada. */
export const GALAT_FOTO_AKUN_ADA = "Foto formal di profil sudah ada.";
/** Kontrak 8.9 (A-141): penyimpanan foto akun ke Storage gagal. */
export const GALAT_FOTO_SIMPAN = "Foto formal gagal disimpan. Coba lagi.";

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
 * Pesan untuk program bimbel yang sudah berakhir (A-72): pendaftaran ditutup walau jendela perannya masih terbuka.
 * Dipakai pengendali (sebelum foto ditulis) dan transaksi (pemeriksaan ulang), jadi keduanya selalu sama.
 */
export function galatProgramBerakhir(peran: Peran): string {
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
 * Selain itu (diterima oleh panitia, atau otomatis di luar periode, atau status lain) sudah diputuskan. Untuk seminar
 * pemanggil sudah menolak jendela yang tidak buka sebelum sampai sini (semantik lama).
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
// Salinan aman ke profil pengguna (whitelist `profilValid` di firestore.rules; tidak boleh menambah kunci baru)
// ---------------------------------------------------------------------------------------------

export interface SalinanProfil {
  /** Bidang yang digabungkan ke `pengguna/{uid}`. */
  isi: Record<string, unknown>;
  /** Bidang yang dihapus dari profil (pemanggil memakai `FieldValue.delete()`). */
  hapus: string[];
}

/**
 * Subset aman data pendaftaran untuk profil: nama, noHp, alamat, kota untuk semua; bidang lama peserta (sekolah, kelas,
 * minat) untuk seminar dan peserta bimbel; tanggal lahir, SNBP, dan wali hanya untuk peserta bimbel. Staf tidak
 * menyentuh bidang sekolah. Semua kunci ada di whitelist `profilValid`.
 */
export function salinanProfil(jenis: JenisProgram, peran: Peran, data: Readonly<Record<string, unknown>>): SalinanProfil {
  const isi: Record<string, unknown> = { nama: data.nama, noHp: data.noHp, alamat: data.alamat };
  const hapus: string[] = [];
  // Seminar lama: kota hanya disalin bila terisi (kolom itu opsional di formulir lama).
  if (data.kota) isi.kota = data.kota;
  if (jenis === "seminar" || peran === "peserta") {
    isi.sekolah = data.sekolah;
    isi.kelas = data.kelas;
    isi.minat = data.minat;
  }
  if (jenis === "bimbel" && peran === "peserta") {
    isi.tanggalLahir = data.tanggalLahir;
    isi.eligibleSnbp = data.eligibleSnbp;
    isi.nomorSnbp = data.nomorSnbp ?? "";
    if (data.wali) isi.wali = data.wali;
    else hapus.push("wali");
  }
  return { isi, hapus };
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
 * 12 byte pertama. Galat selalu "Foto formal tidak valid.".
 */
export function siapkanFoto(foto: { tipe: unknown; base64: unknown }): HasilSiapFoto {
  const d = dekodeFotoBase64(foto.base64);
  if (d.galat !== null) return { galat: d.galat, byte: null, tipe: null };
  const galat = periksaFoto({ ukuranByte: d.byte.length, tipe: foto.tipe, byteAwal: d.byte.subarray(0, BYTE_AWAL) });
  if (galat !== null) return { galat, byte: null, tipe: null };
  return { galat: null, byte: d.byte, tipe: d.tipe };
}

/**
 * Periksa ulang byte foto formal lama (`fotoDari`, A-127) sebelum disalin: ukuran 12..`BATAS.fotoMaksByte` dan tanda tangan
 * JPEG/PNG/WebP. Tipe diambil dari tanda tangan. Galat "Foto formal tidak valid.".
 */
export function periksaFotoLama(byte: Uint8Array): HasilSiapFoto {
  const tipe = deteksiTipeFoto(byte);
  if (tipe === null || byte.length > BATAS.fotoMaksByte) return { galat: GALAT_FOTO, byte: null, tipe: null };
  return { galat: null, byte: Buffer.from(byte.buffer, byte.byteOffset, byte.byteLength), tipe };
}

// ---------------------------------------------------------------------------------------------
// Bukti media sosial (A-124, A-125)
// ---------------------------------------------------------------------------------------------

/**
 * Platform yang wajib dibuktikan `peran` menurut `program.sosmed.wajib`, urut `ENUM.platformSosmed`. Program tanpa kunci
 * `sosmed` (program lama) atau dengan bentuk rusak tidak mewajibkan apa pun. Seminar hanya membaca `peserta` (pemanggil
 * selalu mengirim `peserta` untuk seminar).
 */
export function sosmedWajib(program: { sosmed?: unknown }, peran: Peran): PlatformSosmed[] {
  const sosmed = program.sosmed;
  if (typeof sosmed !== "object" || sosmed === null) return [];
  const wajib = (sosmed as { wajib?: unknown }).wajib;
  if (typeof wajib !== "object" || wajib === null) return [];
  const daftar = (wajib as Record<string, unknown>)[peran];
  if (!Array.isArray(daftar)) return [];
  return ENUM.platformSosmed.filter((p) => daftar.includes(p));
}

/**
 * Pesan untuk platform wajib PERTAMA (urut `wajib`) yang tidak ada di `tersedia` (bukti yang dikirim panggilan ini, ditambah
 * berkas yang sudah tersimpan untuk pendaftar lama); null bila semuanya ada.
 */
export function galatBuktiKurang(wajib: readonly PlatformSosmed[], tersedia: Iterable<PlatformSosmed>): string | null {
  const ada = new Set(tersedia);
  const kurang = wajib.find((p) => !ada.has(p));
  return kurang === undefined ? null : GALAT_BUKTI_BELUM[kurang];
}

/** Dekode dan periksa satu bukti (aturan sama dengan foto formal); galat memakai pesan platformnya. */
export function siapkanBukti(platform: PlatformSosmed, bukti: { tipe: unknown; base64: unknown }): HasilSiapFoto {
  const hasil = siapkanFoto(bukti);
  return hasil.galat === null ? hasil : { galat: GALAT_BUKTI_TIDAK_VALID[platform], byte: null, tipe: null };
}
