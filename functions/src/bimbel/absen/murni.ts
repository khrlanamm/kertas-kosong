/**
 * Keputusan `absen` peserta (kontrak bagian 8.6 dan 9; A-02, A-61, A-62, A-63, A-69). Modul MURNI: tanpa I/O dan tanpa jam
 * global (waktu disuntik lewat `sekarangMs`), jadi urutan keputusan diuji tanpa emulator. Lapisan transaksi (`transaksi.ts`)
 * hanya membaca dokumen, memanggil fungsi di sini, lalu menulis apa yang diputuskan.
 *
 * Urutan pemeriksaan (kontrak 8.6): (3) program aktif, (4) pemanggil, (5) absen terbuka, lalu abstrak yang sudah diterima
 * (A-108), lalu kunci percobaan, lalu kode. Semua pemeriksaan pemanggil mendahului pemeriksaan kode, jadi orang luar tidak
 * mendapat petunjuk tentang kode.
 */
import { catatBerhasil, catatKodeSalah, putuskan as putuskanCoba, type KeadaanCoba } from "../batasCoba.js";
import { absenTerbuka } from "../jadwal.js";
import { periksaKode, type JenisKode } from "../kodeJendela.js";
import { programAktif, type ProgramPeran } from "../peran.js";
import { SKOR_KOSONG, poinAbsen, tambahAbsen, type Skor } from "../poin.js";
import { ms } from "../program/umum.js";
import { POIN_BAWAAN, POIN_RENTANG, POLA, namaTampil, type AlasanAbsen, type PengaturanPoin, type Stempel, type TampilNama } from "../skema.js";

/** Isi dokumen Firestore apa adanya (Timestamp boleh berupa objek ber-`toMillis`). */
export type Dok = Readonly<Record<string, unknown>>;

const RE_KUNCI = new RegExp(POLA.kunciHex);

const bulat = (v: unknown): v is number => typeof v === "number" && Number.isSafeInteger(v);
const angka = (v: unknown): number => (typeof v === "number" && Number.isFinite(v) ? v : 0);

// ---------------------------------------------------------------------------------------------
// Galat absen (kontrak 8.6): kode, pesan persis kontrak, dan `details.alasan`
// ---------------------------------------------------------------------------------------------

export type KodeGalatAbsen = "failed-precondition" | "permission-denied" | "resource-exhausted";

export interface GalatAbsen {
  kode: KodeGalatAbsen;
  pesan: string;
  /** Nilai `details.alasan` (salah satu `ENUM.alasanAbsen`). */
  alasan: AlasanAbsen;
  /** Hanya `terkunci`: sisa kunci sementara dalam detik, dibulatkan ke atas. */
  sisaDetik?: number;
}

type AlasanTetap = Exclude<AlasanAbsen, "terkunci">;

/** Pesan per alasan. `terkunci` memuat lama tunggu, jadi dibuat oleh `pesanTerkunci`. */
export const PESAN_ABSEN: Readonly<Record<AlasanTetap, string>> = {
  programTidakAktif: "Program ini sudah tidak aktif.",
  bukanAnggota: "Hanya peserta program ini yang bisa absen.",
  bukanPeserta: "Hanya peserta program ini yang bisa absen.",
  belumDapatKelas: "Kelasmu belum ditentukan panitia.",
  absenTutup: "Absensi belum dibuka atau sudah ditutup.",
  terlaluBanyak: "Terlalu banyak percobaan. Minta fasilitator membuka ulang absensi.",
  kodeTidakValid: "Kode tidak valid atau sudah kedaluwarsa.",
  abstrakDiterima: "Abstrakmu untuk pertemuan ini sudah diterima, jadi kamu tidak perlu absen.",
  // Absen seminar: belum ada pendaftar, atau pendaftarnya masih `menunggu` (`ditolak` memakai `bukanAnggota`).
  belumDaftar: "Kamu belum terdaftar di seminar ini.",
  belumDiterima: "Pendaftaranmu belum diterima panitia. Minta bantuan panitia di lokasi.",
};

/** Kode `HttpsError` per alasan. Klien memetakan menurut `details.alasan`; kode ini untuk log dan tes. */
export const KODE_GALAT_ABSEN: Readonly<Record<AlasanAbsen, KodeGalatAbsen>> = {
  programTidakAktif: "failed-precondition",
  bukanAnggota: "permission-denied",
  bukanPeserta: "permission-denied",
  belumDapatKelas: "failed-precondition",
  absenTutup: "failed-precondition",
  terlaluBanyak: "resource-exhausted",
  terkunci: "resource-exhausted",
  kodeTidakValid: "failed-precondition",
  abstrakDiterima: "failed-precondition",
  belumDaftar: "failed-precondition",
  belumDiterima: "failed-precondition",
};

/** "Terlalu banyak percobaan. Coba lagi dalam {n} menit." dengan n = sisa detik dibulatkan ke atas ke menit (minimal 1). */
export function pesanTerkunci(sisaDetik: number): string {
  const menit = Math.max(1, Math.ceil(sisaDetik / 60));
  return `Terlalu banyak percobaan. Coba lagi dalam ${menit} menit.`;
}

export function galatAbsen(alasan: AlasanTetap): GalatAbsen {
  return { kode: KODE_GALAT_ABSEN[alasan], pesan: PESAN_ABSEN[alasan], alasan };
}

export function galatTerkunci(sisaDetik: number): GalatAbsen {
  return { kode: KODE_GALAT_ABSEN.terkunci, pesan: pesanTerkunci(sisaDetik), alasan: "terkunci", sisaDetik };
}

// ---------------------------------------------------------------------------------------------
// Pembantu data
// ---------------------------------------------------------------------------------------------

/** Pengaturan poin program dengan kolom yang hilang atau di luar rentang diganti nilai bawaan. */
export function poinProgram(program: Dok): PengaturanPoin {
  const mentah = typeof program.poin === "object" && program.poin !== null ? (program.poin as Record<string, unknown>) : {};
  const hasil: Record<string, number> = {};
  for (const kunci of Object.keys(POIN_BAWAAN) as (keyof typeof POIN_BAWAAN)[]) {
    const [min, maks] = POIN_RENTANG[kunci];
    const v = mentah[kunci];
    hasil[kunci] = bulat(v) && v >= min && v <= maks ? v : POIN_BAWAAN[kunci];
  }
  return hasil as unknown as PengaturanPoin;
}

/** `tampilNama` program: `lengkap`, selain itu `singkat`. */
export function modeNama(program: Dok): TampilNama {
  return program.tampilNama === "lengkap" ? "lengkap" : "singkat";
}

export interface RahasiaSah {
  kunci: string;
  bukaKe: number;
  periodeDetik: number;
}

/**
 * Rahasia yang bisa dipakai memeriksa kode: `kunci` 64 heksadesimal, `periodeDetik` dalam rentang, dan `bukaKe` sama dengan
 * `pertemuan.bukaKe` (bilangan bulat >= 1). Selain itu null (dokumen hilang atau tidak sinkron dengan pertemuan).
 */
export function rahasiaSah(rahasia: Dok | null, pertemuan: Dok): RahasiaSah | null {
  if (rahasia === null) return null;
  const { kunci, bukaKe, periodeDetik } = rahasia;
  if (typeof kunci !== "string" || !RE_KUNCI.test(kunci)) return null;
  if (!bulat(bukaKe) || bukaKe < 1 || bukaKe !== pertemuan.bukaKe) return null;
  const [min, maks] = POIN_RENTANG.kodeDetik;
  if (!bulat(periodeDetik) || periodeDetik < min || periodeDetik > maks) return null;
  return { kunci, bukaKe, periodeDetik };
}

/** Keadaan coba dari dokumen `coba/{uid}`; null bila dokumen belum ada. Nilai rusak dinormalkan oleh `batasCoba`. */
export function keadaanDariDok(dok: Dok | null): KeadaanCoba | null {
  if (dok === null) return null;
  return {
    bukaKe: dok.bukaKe as number,
    gagalBeruntun: dok.gagalBeruntun as number,
    totalTebakan: dok.totalTebakan as number,
    jumlahKunci: dok.jumlahKunci as number,
    sampaiMs: ms(dok.sampai),
  };
}

/** Skor dari dokumen `skor/{uid}`; angka yang hilang atau rusak dibaca nol. */
export function skorDariDok(dok: Dok | null): Skor {
  if (dok === null) return { ...SKOR_KOSONG };
  return {
    hadir: angka(dok.hadir),
    lintas: angka(dok.lintas),
    bonus: angka(dok.bonus),
    abstrak: angka(dok.abstrak),
    hadiah: angka(dok.hadiah),
    koreksi: angka(dok.koreksi),
    poin: angka(dok.poin),
  };
}

// ---------------------------------------------------------------------------------------------
// Langkah 3 sampai 5: program, pemanggil, absen terbuka
// ---------------------------------------------------------------------------------------------

export interface PemanggilAbsen {
  jenis: "peserta" | "admin";
  /** Kelas asal absen: kelas keanggotaan (peserta) atau kelas pertemuan (admin di program uji). */
  kelas: string;
  /** Sumber nama tampil: `keanggotaan.nama`; untuk admin tanpa keanggotaan, nama profil. */
  namaLengkap: string;
}

export interface MasukanPrasyarat {
  programId: string;
  /** Kelas pertemuan (dari id pertemuan). */
  kelasPertemuan: string;
  sekarangMs: number;
  program: Dok | null;
  pertemuan: Dok | null;
  anggota: Dok | null;
  /** Profil pemanggil (`pengguna/{uid}`); hanya perlu dibaca bila `program.uji`. */
  profil: Dok | null;
}

export type HasilPrasyarat = { ok: true; pemanggil: PemanggilAbsen } | { ok: false; galat: GalatAbsen };

const tolak = (alasan: AlasanTetap): HasilPrasyarat => ({ ok: false, galat: galatAbsen(alasan) });

const teksAtau = (v: unknown, cadangan: string): string => (typeof v === "string" && v.trim() !== "" ? v : cadangan);

/**
 * Langkah 3 sampai 5 kontrak 8.6, persis berurutan:
 * (3) program ada dan aktif; (4) pemanggil (admin hanya di program uji, selain itu anggota diterima peserta berkelas);
 * (5) absen terbuka dan sekarang < `absenSampai`.
 * Program yang hilang dibaca tidak aktif; pertemuan yang hilang dibaca tertutup (tidak membocorkan keberadaannya).
 */
export function periksaPrasyarat(m: MasukanPrasyarat): HasilPrasyarat {
  if (m.program === null || !programAktif(m.program as unknown as ProgramPeran, m.sekarangMs)) return tolak("programTidakAktif");

  let pemanggil: PemanggilAbsen;
  if (m.program.uji === true && m.profil !== null && m.profil.peran === "admin") {
    pemanggil = {
      jenis: "admin",
      kelas: m.kelasPertemuan,
      namaLengkap: teksAtau(m.anggota?.nama, teksAtau(m.profil.nama, "")),
    };
  } else {
    const a = m.anggota;
    if (a === null || a.programId !== m.programId || a.status !== "diterima") return tolak("bukanAnggota");
    if (a.peran !== "peserta") return tolak("bukanPeserta");
    if (typeof a.kelas !== "string" || a.kelas === "") return tolak("belumDapatKelas");
    pemanggil = { jenis: "peserta", kelas: a.kelas, namaLengkap: typeof a.nama === "string" ? a.nama : "" };
  }

  const p = m.pertemuan;
  if (p === null || !absenTerbuka({ absenDibuka: p.absenDibuka === true, absenSampai: p.absenSampai as number | Stempel | null }, m.sekarangMs)) {
    return tolak("absenTutup");
  }
  return { ok: true, pemanggil };
}

// ---------------------------------------------------------------------------------------------
// Keputusan penuh di dalam transaksi
// ---------------------------------------------------------------------------------------------

export interface MasukanKeputusanAbsen extends MasukanPrasyarat {
  uid: string;
  pertemuanId: string;
  mapel: string;
  fase: number;
  /** Hasil `bentukMasukan`: token apa adanya atau kode yang sudah dinormalkan. */
  bentuk: { jenis: JenisKode; nilai: string };
  rahasia: Dok | null;
  coba: Dok | null;
  /** Dokumen `absen/{pertemuanId}_{uid}` yang sudah ada, atau null. */
  absen: Dok | null;
  skor: Dok | null;
  /** Dokumen `abstrak/{pertemuanId}_{uid}` bila ada (A-108); hilang atau null berarti tanpa abstrak. */
  abstrak?: Dok | null;
}

export interface HasilAbsenAda {
  poin: number;
  lintas: boolean;
  totalPoin: number;
  waktuMs: number;
}

export interface RencanaTulis {
  /** Dokumen `absen` baru TANPA `waktu` (diisi stempel server oleh lapisan transaksi). */
  absen: Record<string, unknown>;
  poinDasar: number;
  lintas: boolean;
  skor: {
    /** true: `skor/{uid}` sudah ada, cukup perbarui poin, hadir, lintas, kelas; false: tulis dokumen lengkap. */
    ada: boolean;
    baru: Skor;
    nama: string;
    kelas: string;
    /** Skor admin di program uji ditandai `uji: true` (bukan peserta sungguhan). */
    uji: boolean;
  };
  /** Keadaan coba yang direset (semua nol) bila masih ada yang berisi untuk pembukaan ini; null bila tak perlu menulis. */
  resetCoba: KeadaanCoba | null;
}

export type KeputusanAbsen =
  | { jenis: "tolak"; galat: GalatAbsen }
  | { jenis: "catatSalah"; galat: GalatAbsen; coba: KeadaanCoba }
  | { jenis: "sudahAbsen"; hasil: HasilAbsenAda }
  | { jenis: "berhasil"; tulis: RencanaTulis };

/** Hasil `sudahAbsen` dari dokumen yang ada (tanpa menulis apa pun). `totalPoin` dari skor; tanpa skor, poin absen ini. */
export function hasilSudahAbsen(absen: Dok, skor: Dok | null, sekarangMs: number): HasilAbsenAda {
  const poin = angka(absen.poinDasar) + angka(absen.poinBonus);
  return {
    poin,
    lintas: absen.lintasKelas === true,
    totalPoin: skor !== null && typeof skor.poin === "number" && Number.isFinite(skor.poin) ? skor.poin : poin,
    waktuMs: ms(absen.waktu) ?? sekarangMs,
  };
}

/** Dokumen `absen` baru tanpa `waktu`. `uji` hanya ditulis (true) untuk admin di program uji. */
export function susunAbsen(m: {
  uid: string;
  programId: string;
  pertemuanId: string;
  mapel: string;
  fase: number;
  kelasAsal: string;
  kelasPertemuan: string;
  poinDasar: number;
  uji: boolean;
}): Record<string, unknown> {
  const dokumen: Record<string, unknown> = {
    uid: m.uid,
    programId: m.programId,
    pertemuanId: m.pertemuanId,
    mapel: m.mapel,
    fase: m.fase,
    kelasAsal: m.kelasAsal,
    kelasPertemuan: m.kelasPertemuan,
    lintasKelas: m.kelasAsal !== m.kelasPertemuan,
    poinDasar: m.poinDasar,
    poinBonus: 0,
  };
  if (m.uji) dokumen.uji = true;
  return dokumen;
}

/**
 * Seluruh keputusan `absen` pada keadaan yang dibaca di dalam transaksi (kontrak 8.6):
 * langkah 3 sampai 5, abstrak yang sudah diterima (A-108), rahasia sah, kunci percobaan (`terlaluBanyak` didahulukan atas
 * `terkunci`), lalu kode. Token salah ditolak tanpa menghitung; kode 6 digit salah dicatat (`catatSalah`) dan galatnya dilempar
 * setelah commit. Kode benar: `sudahAbsen` bila dokumen absen sudah ada (tanpa tulis), selain itu `berhasil` dengan rencana tulis.
 */
export function putuskanAbsen(m: MasukanKeputusanAbsen): KeputusanAbsen {
  const pra = periksaPrasyarat(m);
  if (!pra.ok) return { jenis: "tolak", galat: pra.galat };
  const { pemanggil } = pra;
  const program = m.program as Dok;
  const pertemuan = m.pertemuan as Dok;

  // A-108: satu pertemuan, satu jenis poin. Abstrak yang sudah diterima menggantikan hadir, jadi absen BARU ditolak sebelum kunci
  // dan kode (sehingga tebakan tidak dihitung). Peserta yang sudah punya absen (data lama sebelum A-108) tidak disentuh: jawabannya
  // tetap `sudahAbsen`, dan tebakannya dihitung seperti biasa. Abstrak `diajukan` atau `ditolak` tidak menghalangi hadir.
  if (m.absen === null && m.abstrak?.status === "diterima") return { jenis: "tolak", galat: galatAbsen("abstrakDiterima") };

  const rahasia = rahasiaSah(m.rahasia, pertemuan);
  if (rahasia === null) return { jenis: "tolak", galat: galatAbsen("absenTutup") };

  const cobaLama = keadaanDariDok(m.coba);
  const izin = putuskanCoba(cobaLama, rahasia.bukaKe, m.sekarangMs);
  if (!izin.izin) {
    return { jenis: "tolak", galat: izin.alasan === "terkunci" ? galatTerkunci(izin.sisaDetik ?? 1) : galatAbsen("terlaluBanyak") };
  }

  const cek = periksaKode({
    rahasiaHex: rahasia.kunci,
    pertemuanId: m.pertemuanId,
    bukaKe: rahasia.bukaKe,
    sekarangMs: m.sekarangMs,
    periodeDetik: rahasia.periodeDetik,
    token: m.bentuk.jenis === "token" ? m.bentuk.nilai : undefined,
    kode: m.bentuk.jenis === "kode" ? m.bentuk.nilai : undefined,
  });
  if (!cek.sah) {
    if (m.bentuk.jenis === "token") return { jenis: "tolak", galat: galatAbsen("kodeTidakValid") };
    return { jenis: "catatSalah", galat: galatAbsen("kodeTidakValid"), coba: catatKodeSalah(cobaLama, rahasia.bukaKe, m.sekarangMs) };
  }

  if (m.absen !== null) return { jenis: "sudahAbsen", hasil: hasilSudahAbsen(m.absen, m.skor, m.sekarangMs) };

  const lintas = pemanggil.kelas !== m.kelasPertemuan;
  const poinDasar = poinAbsen(lintas, poinProgram(program));
  const uji = pemanggil.jenis === "admin";
  const keadaan = izin.keadaan;
  // `izin.keadaan` sudah dinormalkan untuk pembukaan ini: coba milik pembukaan lain terbaca nol, jadi tak perlu ditulis ulang.
  const perluReset =
    m.coba !== null && (keadaan.gagalBeruntun > 0 || keadaan.totalTebakan > 0 || keadaan.jumlahKunci > 0 || keadaan.sampaiMs !== null);
  return {
    jenis: "berhasil",
    tulis: {
      absen: susunAbsen({
        uid: m.uid,
        programId: m.programId,
        pertemuanId: m.pertemuanId,
        mapel: m.mapel,
        fase: m.fase,
        kelasAsal: pemanggil.kelas,
        kelasPertemuan: m.kelasPertemuan,
        poinDasar,
        uji,
      }),
      poinDasar,
      lintas,
      skor: {
        ada: m.skor !== null,
        baru: tambahAbsen(skorDariDok(m.skor), { poinDasar, lintas }),
        nama: namaTampil(pemanggil.namaLengkap, modeNama(program)),
        kelas: pemanggil.kelas,
        uji,
      },
      resetCoba: perluReset ? catatBerhasil(keadaan) : null,
    },
  };
}
