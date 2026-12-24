/**
 * Keputusan absen SEMINAR (kontrak 8.6 bagian seminar dan 9; A-112 sampai A-116). Modul MURNI: tanpa I/O dan tanpa jam global
 * (waktu disuntik lewat `sekarangMs`), jadi urutan keputusan diuji tanpa emulator. Lapisan Firestore (`transaksiSeminar.ts`,
 * `presensi/seminar.ts`, `kodeAbsen/pengendali.ts`) hanya membaca dokumen, memanggil fungsi di sini, lalu menulis apa yang
 * diputuskan.
 *
 * Seminar punya SATU absen per program: tanpa pertemuan, poin, skor, atau peringkat. Sumber kebenaran adalah rahasia
 * `program/{pid}/rahasia/kunci` (`DokRahasiaSeminar`: kunci, `bukaKe`, periode, `dibuka`, `absenSampai`); cermin di dokumen
 * program (`absenDibuka`, `absenSampai`, `bukaKe`) hanya untuk tampilan dan pemeriksaan awal tanpa kunci. Hadir dan penghitung
 * percobaan kode disimpan di `program/{pid}/pendaftar/{uid}` (`hadir`, `coba`). Kode diturunkan dengan label HMAC
 * `LABEL_KODE_SEMINAR` sebagai pengganti id pertemuan, jadi tidak bisa bertabrakan dengan kode pertemuan bimbel.
 */
import { catatKodeSalah, putuskan as putuskanCoba, type KeadaanCoba } from "../batasCoba.js";
import { absenTerbuka } from "../jadwal.js";
import { kodeBerjalan, periksaKode, type JenisKode } from "../kodeJendela.js";
import { ms } from "../program/umum.js";
import { BATAS, LABEL_KODE_SEMINAR, POIN_BAWAAN, POIN_RENTANG, POLA, type CaraHadir, type KeluaranKodeAbsen } from "../skema.js";
import { galatAbsen, galatTerkunci, keadaanDariDok, PESAN_ABSEN, type Dok, type GalatAbsen } from "./murni.js";
import { PESAN_PROGRAM_TIDAK_ADA, type GalatStaf } from "./pembukaan.js";

const RE_KUNCI = new RegExp(POLA.kunciHex);

const bulat = (v: unknown): v is number => typeof v === "number" && Number.isSafeInteger(v);
const bulatTakNegatif = (v: unknown): number => (bulat(v) && v >= 0 ? v : 0);
const adalahObjek = (v: unknown): v is Dok => typeof v === "object" && v !== null && !Array.isArray(v);
const terisi = (v: unknown): boolean => v !== undefined && v !== null;

// ---------------------------------------------------------------------------------------------
// Pesan (persis kontrak absen seminar; yang tidak disebut kontrak dipilih sendiri dan ditandai)
// ---------------------------------------------------------------------------------------------

export const PESAN_HANYA_SEMINAR = "Fitur ini hanya untuk program seminar.";
/** Sama dengan pesan `wajibAdmin` (`akses.ts`). Dipakai `kodeAbsen` seminar, yang membaca profil sendiri. */
export const PESAN_BUKAN_ADMIN = "Hanya admin yang boleh melakukan ini.";
export const PESAN_PROGRAM_DIHAPUS = "Program sedang dihapus.";
/** Tidak disebut kontrak: data pendaftar seminar sudah dihapus (`hapusPendaftarProgram` atau retensi). */
export const PESAN_DATA_SEMINAR_DIHAPUS = "Data pendaftar seminar ini sudah dihapus.";
export const PESAN_BUKA_BELUM_TERBIT = "Absen seminar hanya bisa dibuka saat program sudah terbit.";
/** Tidak disebut kontrak: `tutupSeminar`, `hadirSeminar`, dan `hapusHadirSeminar` di luar status `terbit`/`selesai`. */
export const PESAN_STATUS_SEMINAR = "Absen seminar hanya bisa diubah saat program terbit atau selesai.";
export const PESAN_PENDAFTAR_TIDAK_ADA = "Pendaftar tidak ditemukan.";
export const PESAN_TERIMA_DULU = "Terima pendaftar ini dulu sebelum menandai hadir.";

const gagal = (pesan: string): GalatStaf => ({ kode: "failed-precondition", pesan });

// ---------------------------------------------------------------------------------------------
// Pembantu data
// ---------------------------------------------------------------------------------------------

/** `pendaftar.hadir` terisi: objek. Null atau tidak ada berarti belum hadir. */
export function sudahHadirSeminar(hadir: unknown): boolean {
  return adalahObjek(hadir);
}

export interface RahasiaSeminarSah {
  kunci: string;
  bukaKe: number;
  periodeDetik: number;
  dibuka: boolean;
  absenSampaiMs: number;
}

/**
 * Rahasia seminar yang bisa dipakai: `kunci` 64 heksadesimal, `bukaKe` bilangan bulat >= 1, `periodeDetik` dalam rentang, dan
 * `absenSampai` berupa waktu. Selain itu null (dokumen hilang atau rusak), dan rusak dibaca tertutup.
 */
export function rahasiaSeminarSah(rahasia: Dok | null): RahasiaSeminarSah | null {
  if (rahasia === null) return null;
  const { kunci, bukaKe, periodeDetik } = rahasia;
  if (typeof kunci !== "string" || !RE_KUNCI.test(kunci)) return null;
  if (!bulat(bukaKe) || bukaKe < 1) return null;
  const [min, maks] = POIN_RENTANG.kodeDetik;
  if (!bulat(periodeDetik) || periodeDetik < min || periodeDetik > maks) return null;
  const absenSampaiMs = ms(rahasia.absenSampai);
  if (absenSampaiMs === null) return null;
  return { kunci, bukaKe, periodeDetik, dibuka: rahasia.dibuka === true, absenSampaiMs };
}

/** Rahasia sah DAN terbuka sekarang (`dibuka` dan sekarang < `absenSampai`); selain itu null. */
export function rahasiaSeminarTerbuka(rahasia: Dok | null, sekarangMs: number): RahasiaSeminarSah | null {
  const r = rahasiaSeminarSah(rahasia);
  if (r === null || !absenTerbuka({ absenDibuka: r.dibuka, absenSampai: r.absenSampaiMs }, sekarangMs)) return null;
  return r;
}

/** Cermin di dokumen program: `absenDibuka` dan sekarang < `absenSampai`. */
export function cerminSeminarTerbuka(program: Dok, sekarangMs: number): boolean {
  return absenTerbuka({ absenDibuka: program.absenDibuka === true, absenSampai: ms(program.absenSampai) }, sekarangMs);
}

/**
 * Ada kode salah yang tercatat pada pembukaan absen yang sedang berjalan (A-219). Hitungannya disimpan di dokumen pendaftar, jadi
 * selama itu dokumennya tidak bisa dihapus pemiliknya lewat `batalDaftarProgram` atau `keluarProgram`; ia menunggu absen ditutup.
 */
export function adaTebakanBerjalan(program: Dok, pendaftar: Dok, sekarangMs: number): boolean {
  const { coba } = pendaftar;
  return cerminSeminarTerbuka(program, sekarangMs) && adalahObjek(coba) && coba.bukaKe === program.bukaKe && bulatTakNegatif(coba.totalTebakan) > 0;
}

/** Program seminar yang menerima absen peserta: seminar, `terbit`, dan data pendaftarnya belum dihapus. */
export function programSeminarAktif(program: Dok | null): program is Dok {
  return program !== null && program.jenis === "seminar" && program.status === "terbit" && !terisi(program.dataDihapus);
}

// ---------------------------------------------------------------------------------------------
// Aksi admin: program yang layak
// ---------------------------------------------------------------------------------------------

export type AksiSeminar = "bukaSeminar" | "tutupSeminar" | "hadirSeminar" | "hapusHadirSeminar";

/**
 * Program untuk aksi admin `kelolaPresensi` seminar; null bila layak. Urutan: ada (`not-found`), seminar, tidak `dihapus`, data
 * pendaftar belum dihapus (`dataDihapus`), lalu status: `bukaSeminar` hanya `terbit`; tiga aksi lain `terbit` atau `selesai`
 * (hadir manual dan menutup tetap boleh setelah acara selesai).
 */
export function periksaProgramSeminar(program: Dok | null, aksi: AksiSeminar): GalatStaf | null {
  if (program === null) return { kode: "not-found", pesan: PESAN_PROGRAM_TIDAK_ADA };
  if (program.jenis !== "seminar") return gagal(PESAN_HANYA_SEMINAR);
  if (program.status === "dihapus") return gagal(PESAN_PROGRAM_DIHAPUS);
  if (terisi(program.dataDihapus)) return gagal(PESAN_DATA_SEMINAR_DIHAPUS);
  if (aksi === "bukaSeminar") return program.status === "terbit" ? null : gagal(PESAN_BUKA_BELUM_TERBIT);
  return program.status === "terbit" || program.status === "selesai" ? null : gagal(PESAN_STATUS_SEMINAR);
}

// ---------------------------------------------------------------------------------------------
// bukaSeminar
// ---------------------------------------------------------------------------------------------

export interface MasukanBukaSeminar {
  program: Dok | null;
  rahasia: Dok | null;
  rotasi: boolean;
  sekarangMs: number;
}

export type KeputusanBukaSeminar =
  | { jenis: "tolak"; galat: GalatStaf }
  /** Sudah terbuka (rahasia dan cermin sejalan) dan bukan rotasi: kembalikan keadaan sekarang tanpa menulis (aman klik ganda). */
  | { jenis: "kembalikan"; absenSampaiMs: number; bukaKe: number }
  /** Rahasia baru: `bukaKe` naik, `absenSampai = sekarang + BATAS.absenSeminarMenit`, periode `POIN_BAWAAN.kodeDetik`. */
  | { jenis: "buka"; bukaKe: number; absenSampaiMs: number; periodeDetik: number };

/** Cermin program sama dengan rahasia yang terbuka (ditulis bersama oleh `bukaSeminar`). */
function cerminSejalan(program: Dok, r: RahasiaSeminarSah): boolean {
  return program.absenDibuka === true && ms(program.absenSampai) === r.absenSampaiMs && program.bukaKe === r.bukaKe;
}

/**
 * `bukaSeminar` (admin; pemanggil sudah diperiksa pengendali): program layak (`periksaProgramSeminar`), lalu terbuka-atau-baru.
 * "Sudah terbuka" berarti rahasia sah, `dibuka`, sekarang < `absenSampai`, DAN cermin program sejalan; bila tidak sejalan (keadaan
 * rusak), dibuka ulang dengan rahasia baru supaya keduanya pulih. `bukaKe` baru selalu lebih besar dari yang pernah dipakai
 * (program maupun rahasia), jadi penghitung `coba` lama otomatis tidak berlaku dan `hadir` tetap.
 */
export function putuskanBukaSeminar(m: MasukanBukaSeminar): KeputusanBukaSeminar {
  const galat = periksaProgramSeminar(m.program, "bukaSeminar");
  if (galat !== null) return { jenis: "tolak", galat };
  const program = m.program as Dok;
  const r = rahasiaSeminarTerbuka(m.rahasia, m.sekarangMs);
  if (!m.rotasi && r !== null && cerminSejalan(program, r)) return { jenis: "kembalikan", absenSampaiMs: r.absenSampaiMs, bukaKe: r.bukaKe };
  const bukaKe = Math.max(bulatTakNegatif(program.bukaKe), bulatTakNegatif(m.rahasia?.bukaKe)) + 1;
  return {
    jenis: "buka",
    bukaKe,
    absenSampaiMs: m.sekarangMs + BATAS.absenSeminarMenit * 60_000,
    periodeDetik: POIN_BAWAAN.kodeDetik,
  };
}

// ---------------------------------------------------------------------------------------------
// tutupSeminar
// ---------------------------------------------------------------------------------------------

export interface MasukanTutupSeminar {
  program: Dok | null;
  rahasia: Dok | null;
  sekarangMs: number;
}

export type KeputusanTutupSeminar =
  | { jenis: "tolak"; galat: GalatStaf }
  /** Rahasia dan cermin sudah tertutup (atau belum pernah dibuka): idempoten, tanpa tulisan. */
  | { jenis: "sudahTutup" }
  /**
   * `dibuka = false` dan `absenSampai = min(sekarang, lama)` di rahasia (bila ada) dan cermin. `absenSampai` yang sudah lewat
   * tidak pernah dimajukan. `lama` diambil dari rahasia (sumber kebenaran), cadangannya cermin.
   */
  | { jenis: "tutup"; absenSampaiMs: number; tulisRahasia: boolean };

/** `tutupSeminar` (admin): program layak, lalu tutup rahasia dan cermin. Tidak menghapus rahasia, `hadir`, atau `coba`. */
export function putuskanTutupSeminar(m: MasukanTutupSeminar): KeputusanTutupSeminar {
  const galat = periksaProgramSeminar(m.program, "tutupSeminar");
  if (galat !== null) return { jenis: "tolak", galat };
  const program = m.program as Dok;
  const rahasiaBuka = m.rahasia !== null && m.rahasia.dibuka === true;
  if (!rahasiaBuka && program.absenDibuka !== true) return { jenis: "sudahTutup" };
  const lama = ms(m.rahasia?.absenSampai) ?? ms(program.absenSampai);
  return { jenis: "tutup", absenSampaiMs: lama === null ? m.sekarangMs : Math.min(m.sekarangMs, lama), tulisRahasia: m.rahasia !== null };
}

// ---------------------------------------------------------------------------------------------
// kodeAbsen seminar
// ---------------------------------------------------------------------------------------------

export interface MasukanKodeAbsenSeminar {
  admin: boolean;
  program: Dok | null;
  rahasia: Dok | null;
  sekarangMs: number;
}

export type HasilKodeAbsenSeminar = { jenis: "tolak"; galat: GalatStaf } | { jenis: "ok"; keluaran: KeluaranKodeAbsen };

/**
 * `kodeAbsen` tanpa `pertemuanId` (admin saja): pemanggil, program (ada, seminar, `terbit` tanpa `dataDihapus`, selain itu
 * `programTidakAktif`), lalu absen terbuka menurut rahasia (selain itu `absenTutup`). Keluaran sama bentuknya dengan bimbel:
 * jendela sekarang dan 5 berikutnya. Rahasia tidak pernah ikut keluar.
 */
export function siapkanKodeAbsenSeminar(m: MasukanKodeAbsenSeminar): HasilKodeAbsenSeminar {
  if (!m.admin) return { jenis: "tolak", galat: { kode: "permission-denied", pesan: PESAN_BUKAN_ADMIN } };
  if (m.program === null) return { jenis: "tolak", galat: { kode: "not-found", pesan: PESAN_PROGRAM_TIDAK_ADA } };
  if (m.program.jenis !== "seminar") return { jenis: "tolak", galat: gagal(PESAN_HANYA_SEMINAR) };
  if (!programSeminarAktif(m.program)) {
    return { jenis: "tolak", galat: { kode: "failed-precondition", pesan: PESAN_ABSEN.programTidakAktif, alasan: "programTidakAktif" } };
  }
  const r = rahasiaSeminarTerbuka(m.rahasia, m.sekarangMs);
  if (r === null) return { jenis: "tolak", galat: { kode: "failed-precondition", pesan: PESAN_ABSEN.absenTutup, alasan: "absenTutup" } };
  const daftar = kodeBerjalan(r.kunci, LABEL_KODE_SEMINAR, r.bukaKe, m.sekarangMs, r.periodeDetik, BATAS.kodeBerlakuDepan + 1).map(
    ({ mulaiMs, berlakuSampaiMs, token, kode }) => ({ mulaiMs, berlakuSampaiMs, token, kode }),
  );
  return {
    jenis: "ok",
    keluaran: { sekarangMs: m.sekarangMs, periodeDetik: r.periodeDetik, bukaKe: r.bukaKe, absenSampaiMs: r.absenSampaiMs, daftar },
  };
}

// ---------------------------------------------------------------------------------------------
// absen peserta: pemeriksaan awal (langkah 3 sampai 6) dan keputusan di dalam transaksi (langkah 7)
// ---------------------------------------------------------------------------------------------

/** Pendaftar yang boleh absen: ada (`belumDaftar`), `diterima` (`menunggu` -> `belumDiterima`, selain itu `bukanAnggota`). */
export function periksaPendaftarSeminar(pendaftar: Dok | null): GalatAbsen | null {
  if (pendaftar === null) return galatAbsen("belumDaftar");
  if (pendaftar.status === "menunggu") return galatAbsen("belumDiterima");
  if (pendaftar.status !== "diterima") return galatAbsen("bukanAnggota");
  return null;
}

export interface MasukanPrasyaratSeminar {
  sekarangMs: number;
  program: Dok | null;
  /** `program/{pid}/pendaftar/{uid}` pemanggil, atau null. */
  pendaftar: Dok | null;
  /** Profil pemanggil (`pengguna/{uid}`): admin hanya boleh absen di program `uji`. */
  profil: Dok | null;
}

/**
 * Langkah 3 sampai 6 kontrak, persis berurutan, dengan pembacaan biasa (tanpa kunci):
 * (3) program ada, seminar, `terbit`, tanpa `dataDihapus`, dan pemanggil admin hanya bila `program.uji` (`programTidakAktif`);
 * (4) cermin program terbuka (`absenTutup`); (5) pendaftar ada (`belumDaftar`); (6) `diterima` (`belumDiterima`/`bukanAnggota`).
 * Null bila lolos.
 */
export function periksaPrasyaratSeminar(m: MasukanPrasyaratSeminar): GalatAbsen | null {
  if (!programSeminarAktif(m.program)) return galatAbsen("programTidakAktif");
  if (m.profil !== null && m.profil.peran === "admin" && m.program.uji !== true) return galatAbsen("programTidakAktif");
  if (!cerminSeminarTerbuka(m.program, m.sekarangMs)) return galatAbsen("absenTutup");
  return periksaPendaftarSeminar(m.pendaftar);
}

export interface MasukanAbsenSeminar {
  sekarangMs: number;
  /** Hasil `bentukMasukan`: token apa adanya atau kode yang sudah dinormalkan. */
  bentuk: { jenis: JenisKode; nilai: string };
  rahasia: Dok | null;
  pendaftar: Dok | null;
}

export type KeputusanAbsenSeminar =
  | { jenis: "tolak"; galat: GalatAbsen }
  /** Kode 6 digit salah: tulis `pendaftar.coba = coba`, lalu lempar `galat` SETELAH commit. */
  | { jenis: "catatSalah"; galat: GalatAbsen; coba: KeadaanCoba }
  /** Sudah hadir: tanpa tulisan. `waktuMs` dari `hadir.waktu` (null bila rusak). */
  | { jenis: "sudahAbsen"; waktuMs: number | null }
  /** Tulis `hadir {waktu, cara, olehUid: null}` dan hapus `coba`. */
  | { jenis: "berhasil"; cara: Exclude<CaraHadir, "manual"> };

/**
 * Langkah 7, pada keadaan yang dibaca di dalam transaksi (rahasia dan pendaftar saja): absen terbuka menurut rahasia
 * (`absenTutup`), pendaftar diperiksa ulang, kunci percobaan dari `pendaftar.coba` (reset implisit bila `coba.bukaKe` berbeda dari
 * `rahasia.bukaKe`; `terlaluBanyak` didahulukan atas `terkunci`), lalu kode berlabel `LABEL_KODE_SEMINAR`. Token salah ditolak
 * tanpa dihitung; kode 6 digit salah dicatat. Kode benar: `sudahAbsen` bila `hadir` terisi, selain itu `berhasil`.
 */
export function putuskanAbsenSeminar(m: MasukanAbsenSeminar): KeputusanAbsenSeminar {
  const r = rahasiaSeminarTerbuka(m.rahasia, m.sekarangMs);
  if (r === null) return { jenis: "tolak", galat: galatAbsen("absenTutup") };
  const galatPendaftar = periksaPendaftarSeminar(m.pendaftar);
  if (galatPendaftar !== null) return { jenis: "tolak", galat: galatPendaftar };
  const pendaftar = m.pendaftar as Dok;

  const cobaLama = keadaanDariDok(adalahObjek(pendaftar.coba) ? pendaftar.coba : null);
  const izin = putuskanCoba(cobaLama, r.bukaKe, m.sekarangMs);
  if (!izin.izin) {
    return { jenis: "tolak", galat: izin.alasan === "terkunci" ? galatTerkunci(izin.sisaDetik ?? 1) : galatAbsen("terlaluBanyak") };
  }

  const cek = periksaKode({
    rahasiaHex: r.kunci,
    pertemuanId: LABEL_KODE_SEMINAR,
    bukaKe: r.bukaKe,
    sekarangMs: m.sekarangMs,
    periodeDetik: r.periodeDetik,
    token: m.bentuk.jenis === "token" ? m.bentuk.nilai : undefined,
    kode: m.bentuk.jenis === "kode" ? m.bentuk.nilai : undefined,
  });
  if (!cek.sah) {
    if (m.bentuk.jenis === "token") return { jenis: "tolak", galat: galatAbsen("kodeTidakValid") };
    return { jenis: "catatSalah", galat: galatAbsen("kodeTidakValid"), coba: catatKodeSalah(cobaLama, r.bukaKe, m.sekarangMs) };
  }

  if (sudahHadirSeminar(pendaftar.hadir)) return { jenis: "sudahAbsen", waktuMs: ms((pendaftar.hadir as Dok).waktu) };
  return { jenis: "berhasil", cara: m.bentuk.jenis === "token" ? "qr" : "kode" };
}

// ---------------------------------------------------------------------------------------------
// Hadir manual (admin)
// ---------------------------------------------------------------------------------------------

export type KeputusanHadirSeminar = { jenis: "tolak"; galat: GalatStaf } | { jenis: "sudahAbsen" } | { jenis: "berhasil" };

/**
 * `hadirSeminar` pada pendaftar sasaran (dibaca di dalam transaksi): harus ada (`not-found`) dan `diterima`
 * (`failed-precondition`); yang sudah hadir (cara apa pun) tidak ditimpa (`sudahAbsen`, idempoten).
 */
export function putuskanHadirSeminar(pendaftar: Dok | null): KeputusanHadirSeminar {
  if (pendaftar === null) return { jenis: "tolak", galat: { kode: "not-found", pesan: PESAN_PENDAFTAR_TIDAK_ADA } };
  if (pendaftar.status !== "diterima") return { jenis: "tolak", galat: gagal(PESAN_TERIMA_DULU) };
  return sudahHadirSeminar(pendaftar.hadir) ? { jenis: "sudahAbsen" } : { jenis: "berhasil" };
}

/** `hapusHadirSeminar`: true bila ada `hadir` yang dihapus; pendaftar yang tidak ada atau belum hadir: false (idempoten). */
export function putuskanHapusHadirSeminar(pendaftar: Dok | null): boolean {
  return pendaftar !== null && sudahHadirSeminar(pendaftar.hadir);
}
