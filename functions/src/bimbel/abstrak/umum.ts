/**
 * Pembantu bersama `kirim` dan `tinjau` (kontrak bagian 3, 4.12, 5, 8.7, 8.12; amandemen A-30, A-58, A-61).
 *
 * Seluruhnya MURNI (tidak membaca atau menulis Firestore, tanpa jam global; waktu disuntik lewat `sekarangMs`) supaya
 * semua cabangnya bisa diuji unit tanpa emulator: pemeriksaan masukan dengan pesan kontrak, penilaian syarat kirim,
 * rencana perubahan poin saat tinjau, penyusunan dokumen abstrak, dan penyusunan ulang skor. Nilai `FieldValue` (waktu
 * server) diberikan pemanggil lewat parameter.
 */
import { type DocumentData } from "firebase-admin/firestore";
import { kelasDari } from "../pendaftar/umum.js";
import { ubahAbstrak, type Skor } from "../poin.js";
import { sumberDariDokumen, susunDokumenSkor, type HasilSusunSkor } from "../skor.js";
import {
  BATAS,
  CALLABLE,
  POIN_BAWAAN,
  POIN_RENTANG,
  hitungKarakter,
  normalTeksPanjang,
  periksaMasukan,
  type PengaturanPoin,
} from "../skema.js";

const MS_HARI = 24 * 60 * 60 * 1000;

/** Kode galat yang dihasilkan penilaian murni; sisanya (`not-found`, `invalid-argument`) dilempar pengendali sendiri. */
export type KodeGalatAbstrak = "permission-denied" | "failed-precondition";

/** Satu pelanggaran aturan: pengendali melemparnya sebagai `HttpsError(kode, pesan)`. */
export interface Pelanggaran {
  kode: KodeGalatAbstrak;
  pesan: string;
}

/** Semua pesan galat abstrak. Pesan yang tidak disebut kontrak mengikuti pola pesan presensi (bagian 8.6). */
export const PESAN = {
  /** Kalimat yang sama dengan absen, kodeAbsen, buka, dan tutup (A-81). */
  programTidakAktif: "Program ini sudah tidak aktif.",
  bukanPeserta: "Hanya peserta program ini yang bisa mengirim abstrak.",
  belumBerkelas: "Kelasmu belum ditentukan panitia.",
  bukanKelasSendiri: "Abstrak hanya untuk pertemuan kelasmu.",
  belumSelesai: "Pertemuan ini belum selesai.",
  rekamanBelumAda: "Rekaman belum tersedia.",
  sudahHadir: "Kamu sudah hadir di pertemuan ini.",
  batasLewat: "Batas waktu mengirim abstrak sudah lewat.",
  terlaluPendek: `Abstrak minimal ${BATAS.abstrakMin} karakter.`,
  terlaluPanjang: `Abstrak maksimal ${BATAS.abstrakMaks} karakter.`,
  tautanTidakValid: "Tautan tidak valid.",
  sudahDiterima: "Abstrak yang sudah diterima tidak bisa diubah.",
  bukanPeninjau: "Hanya fasilitator kelas ini yang bisa meninjau abstrak.",
  abstrakTidakAda: "Abstrak tidak ditemukan.",
  pesertaTidakAda: "Peserta tidak ditemukan.",
  sudahHadirTinjau: "Peserta ini sudah hadir di pertemuan ini, jadi abstraknya tidak perlu diterima.",
} as const;

/** Status hasil tinjau: `diajukan` tidak boleh dikirim penulis tinjau (A-58). */
export type StatusTinjau = "diterima" | "ditolak";

// ---------------------------------------------------------------------------------------------
// Id dan pembacaan longgar dokumen
// ---------------------------------------------------------------------------------------------

/** Id dokumen abstrak: `{pertemuanId}_{uid}` (kontrak bagian 4.12). Satu dokumen per pertemuan dan peserta. */
export function idAbstrak(pertemuanId: string, uid: string): string {
  return `${pertemuanId}_${uid}`;
}

/** Id dokumen absen milik peserta di pertemuan yang sama: `{pertemuanId}_{uid}` (kontrak bagian 4.9). */
export function idAbsen(pertemuanId: string, uid: string): string {
  return `${pertemuanId}_${uid}`;
}

/** Peserta yang diterima di program ini, dengan kelas (null bila belum ditentukan) dan nama lengkapnya. */
export interface AnggotaPeserta {
  kelas: string | null;
  nama: string;
}

/**
 * Baca `keanggotaan/{uid}` sebagai peserta diterima program `programId`. Null bila dokumen tidak ada, menunjuk program
 * lain, bukan `peserta`, atau belum `diterima` (kontrak bagian 8.6 butir 4: diperiksa ketat, `peran == 'peserta'`).
 */
export function pesertaDiterima(anggota: DocumentData | null | undefined, programId: string): AnggotaPeserta | null {
  if (anggota === null || anggota === undefined) return null;
  if (anggota.programId !== programId || anggota.peran !== "peserta" || anggota.status !== "diterima") return null;
  return { kelas: kelasDari(anggota), nama: typeof anggota.nama === "string" ? anggota.nama : "" };
}

function bulatDalam(v: unknown, [min, maks]: readonly [number, number], bawaan: number): number {
  return typeof v === "number" && Number.isInteger(v) && v >= min && v <= maks ? v : bawaan;
}

function poinProgram(program: DocumentData | undefined): Partial<PengaturanPoin> | null {
  const p: unknown = program?.poin;
  return typeof p === "object" && p !== null ? (p as Partial<PengaturanPoin>) : null;
}

/** `poin.abstrakHari` program: bilangan bulat 1..60, selain itu nilai bawaan (dokumen lama atau rusak). */
export function abstrakHariProgram(program: DocumentData | undefined): number {
  return bulatDalam(poinProgram(program)?.abstrakHari, POIN_RENTANG.abstrakHari, POIN_BAWAAN.abstrakHari);
}

/** `poin.abstrak` program: bilangan bulat 0..100, selain itu nilai bawaan (dokumen lama atau rusak). */
export function poinAbstrakProgram(program: DocumentData | undefined): number {
  return bulatDalam(poinProgram(program)?.abstrak, POIN_RENTANG.abstrak, POIN_BAWAAN.abstrak);
}

// ---------------------------------------------------------------------------------------------
// Pemeriksaan masukan (pesan kontrak)
// ---------------------------------------------------------------------------------------------

const GALAT_AKSI = "Aksi tidak dikenal.";

function aksiDari(data: unknown): unknown {
  return typeof data === "object" && data !== null ? (data as { aksi?: unknown }).aksi : undefined;
}

/**
 * Galat masukan `kirim`, atau null bila sah. Memakai skema bersama (`periksaMasukan`); galat panjang teks dan tautan
 * diganti pesan kontrak ("Abstrak minimal 100 karakter.", "Abstrak maksimal 1500 karakter.", "Tautan tidak valid."),
 * galat lain apa adanya. Urutan galat mengikuti urutan kunci skema: id, teks, tautan, lalu kunci tak dikenal.
 * Teks bukan string (hilang atau tipe lain) tetap memakai galat skema. `aksi` harus `kirim` (pengirim aksi sudah
 * memastikannya; pemeriksaan ini menjaga agar pengendali tidak bisa salah dipasang).
 */
export function galatMasukanKirim(data: unknown): string | null {
  if (aksiDari(data) !== "kirim") return GALAT_AKSI;
  const pertama = periksaMasukan(CALLABLE.kelolaAbstrak, data)[0];
  if (pertama === undefined) return null;
  const d = data as Record<string, unknown>;
  if (pertama.startsWith("masukan.teks:") && typeof d.teks === "string") {
    return hitungKarakter(d.teks) < BATAS.abstrakMin ? PESAN.terlaluPendek : PESAN.terlaluPanjang;
  }
  if (pertama.startsWith("masukan.tautan:")) return PESAN.tautanTidakValid;
  return pertama;
}

/** Galat masukan `tinjau`, atau null bila sah (status hanya `diterima` atau `ditolak`, catatan <= 1000). `aksi` harus `tinjau`. */
export function galatMasukanTinjau(data: unknown): string | null {
  if (aksiDari(data) !== "tinjau") return GALAT_AKSI;
  return periksaMasukan(CALLABLE.kelolaAbstrak, data)[0] ?? null;
}

// ---------------------------------------------------------------------------------------------
// Syarat kirim
// ---------------------------------------------------------------------------------------------

export interface MasukanSyaratKirim {
  /** `keanggotaan.kelas` pengirim (null bila belum berkelas). */
  kelasPeserta: string | null;
  /** `pertemuan.kelas`. */
  kelasPertemuan: string | null;
  /** `pertemuan.selesai` dalam milidetik; null bila belum dijadwalkan. */
  selesaiMs: number | null;
  /** `pertemuan.linkRekaman` apa adanya. */
  linkRekaman: unknown;
  /** Sudah ada dokumen `absen` milik pengirim di pertemuan ini. */
  sudahAbsen: boolean;
  /** `poin.abstrakHari` yang sudah dibersihkan (`abstrakHariProgram`). */
  abstrakHari: number;
  sekarangMs: number;
}

/**
 * Syarat kirim abstrak terhadap sebuah pertemuan, dalam urutan ini (kontrak bagian 8.7): kelas sendiri, sudah selesai
 * (`selesai` terisi dan sekarang >= selesai), rekaman terisi, belum absen, dan masih dalam `abstrakHari` hari sejak
 * `selesai` (kedua ujung inklusif, seperti jendela manual A-63). Mengembalikan pelanggaran pertama atau null.
 */
export function periksaSyaratKirim(m: MasukanSyaratKirim): Pelanggaran | null {
  if (m.kelasPeserta === null || m.kelasPertemuan === null || m.kelasPeserta !== m.kelasPertemuan) {
    return { kode: "permission-denied", pesan: PESAN.bukanKelasSendiri };
  }
  if (m.selesaiMs === null || m.sekarangMs < m.selesaiMs) {
    return { kode: "failed-precondition", pesan: PESAN.belumSelesai };
  }
  if (typeof m.linkRekaman !== "string" || m.linkRekaman.trim() === "") {
    return { kode: "failed-precondition", pesan: PESAN.rekamanBelumAda };
  }
  if (m.sudahAbsen) return { kode: "failed-precondition", pesan: PESAN.sudahHadir };
  if (m.sekarangMs > m.selesaiMs + m.abstrakHari * MS_HARI) {
    return { kode: "failed-precondition", pesan: PESAN.batasLewat };
  }
  return null;
}

/** Abstrak yang sudah `diterima` terkunci: tidak bisa diubah penulisnya. Null bila boleh diubah atau belum ada. */
export function periksaBolehUbah(statusLama: unknown): Pelanggaran | null {
  return statusLama === "diterima" ? { kode: "failed-precondition", pesan: PESAN.sudahDiterima } : null;
}

/**
 * Tinjau: penerimaan BARU (status lama bukan `diterima`) ditolak bila peserta sudah hadir di pertemuan itu, supaya satu
 * pertemuan tidak memberi poin hadir dan poin abstrak sekaligus (kirim dan absen bisa bersilang; A-80). `diterima` ke
 * `diterima` tetap idempoten (data lama) dan `ditolak` selalu boleh.
 */
export function periksaBolehTerima(m: { statusBaru: StatusTinjau; statusLama: unknown; sudahHadir: boolean }): Pelanggaran | null {
  if (m.statusBaru !== "diterima" || m.statusLama === "diterima" || !m.sudahHadir) return null;
  return { kode: "failed-precondition", pesan: PESAN.sudahHadirTinjau };
}

// ---------------------------------------------------------------------------------------------
// Dokumen abstrak
// ---------------------------------------------------------------------------------------------

export interface IsiKirim {
  teks: string;
  tautan?: string;
}

/**
 * Dokumen abstrak baru (kontrak bagian 4.12): TANPA nama, status `diajukan`, poin 0. `teks` disimpan ternormalisasi
 * (`\r\n` menjadi `\n`, tepi dipangkas) seperti surat motivasi, sehingga ukuran dokumen tetap terbatas. `dibuat` diberikan
 * pemanggil (`FieldValue.serverTimestamp()`).
 */
export function dokumenAbstrakBaru(m: IsiKirim & { uid: string; pertemuanId: string; dibuat: unknown }): Record<string, unknown> {
  return {
    uid: m.uid,
    pertemuanId: m.pertemuanId,
    teks: normalTeksPanjang(m.teks),
    tautan: m.tautan ?? "",
    status: "diajukan",
    catatan: "",
    poin: 0,
    dibuat: m.dibuat,
    ditinjauOlehUid: null,
    ditinjauPada: null,
  };
}

/**
 * Perubahan saat penulis mengirim ulang (status `diajukan` atau `ditolak`): teks dan tautan diganti seluruhnya (tautan
 * yang tidak dikirim berarti dikosongkan), status kembali `diajukan`, dan jejak tinjauan lama dibersihkan supaya
 * dokumen sama dengan abstrak baru yang belum ditinjau. `dibuat` tidak berubah.
 */
export function ubahanKirimUlang(m: IsiKirim): Record<string, unknown> {
  return {
    teks: normalTeksPanjang(m.teks),
    tautan: m.tautan ?? "",
    status: "diajukan",
    catatan: "",
    poin: 0,
    ditinjauOlehUid: null,
    ditinjauPada: null,
  };
}

// ---------------------------------------------------------------------------------------------
// Tinjau
// ---------------------------------------------------------------------------------------------

/** Hasil rencana satu tinjauan. */
export interface RencanaTinjau {
  status: StatusTinjau;
  /**
   * Poin abstrak setelah tinjau: poin yang tersimpan bila tetap `diterima`, `poin.abstrak` program bila baru diterima,
   * 0 bila ditolak.
   */
  poin: number;
  /**
   * Sumbangan abstrak ini ke `skor.abstrak` SEBELUM tinjau (poin tersimpan bila sebelumnya `diterima`, selain itu 0).
   * Null bila poin tersimpan rusak, sehingga skor tidak bisa dihitung bertahap dan harus dibangun ulang.
   */
  poinLama: number | null;
}

const poinAbstrakSah = (v: unknown): v is number =>
  typeof v === "number" && Number.isInteger(v) && v >= POIN_RENTANG.abstrak[0] && v <= POIN_RENTANG.abstrak[1];

/**
 * Rencana tinjau (kontrak bagian 5 dan 8.7). `diterima` memberi `poinProgram` (nilai `poin.abstrak` sekarang); dari
 * `diterima` ke `diterima` poin tersimpan TIDAK dihitung ulang (idempoten, tidak menambah dua kali, juga bila
 * pengaturan poin sudah berubah); `ditolak` mengembalikan poin (poin menjadi 0). Hanya status `diterima` yang
 * punya sumbangan ke skor, sama dengan `sumberDariDokumen`.
 */
export function rencanaTinjau(
  lama: { status: unknown; poin: unknown },
  statusBaru: StatusTinjau,
  poinProgramSekarang: number,
): RencanaTinjau {
  const diterimaLama = lama.status === "diterima";
  const tersimpan = poinAbstrakSah(lama.poin) ? lama.poin : null;
  const poinLama = diterimaLama ? tersimpan : 0;
  const poin = statusBaru === "diterima" ? (diterimaLama && tersimpan !== null ? tersimpan : poinProgramSekarang) : 0;
  return { status: statusBaru, poin, poinLama };
}

/**
 * Perubahan pada dokumen abstrak saat ditinjau. `catatan` yang tidak dikirim berarti kosong (keputusan baru
 * menggantikan catatan lama). `ditinjauPada` diberikan pemanggil (`FieldValue.serverTimestamp()`).
 */
export function ubahanTinjau(m: {
  rencana: RencanaTinjau;
  catatan?: string;
  peninjauUid: string;
  ditinjauPada: unknown;
}): Record<string, unknown> {
  return {
    status: m.rencana.status,
    poin: m.rencana.poin,
    catatan: m.catatan ?? "",
    ditinjauOlehUid: m.peninjauUid,
    ditinjauPada: m.ditinjauPada,
  };
}

/**
 * Kolom skor yang tidak pernah negatif (jumlah kejadian dan poin bonus/abstrak/hadiah); `koreksi` dan `poin` boleh negatif
 * (A-30, A-61). `hadiah` yang tidak ada (skor sebelum kampanye poin) dibaca 0.
 */
const KOLOM_SKOR_TAK_NEGATIF = ["hadir", "lintas", "bonus", "abstrak", "hadiah"] as const;
const KOLOM_SKOR_BEBAS = ["koreksi", "poin"] as const;

/**
 * Skor dari dokumen `skor/{uid}`; null bila tidak ada atau salah satu angkanya rusak (bukan bilangan bulat aman, atau
 * negatif pada kolom yang tidak boleh negatif). Skor rusak tidak dihitung bertahap, melainkan dibangun ulang.
 */
export function skorDariDokumen(data: DocumentData | null | undefined): Skor | null {
  if (data === null || data === undefined) return null;
  const hasil: Record<string, number> = {};
  for (const k of [...KOLOM_SKOR_TAK_NEGATIF, ...KOLOM_SKOR_BEBAS]) {
    const v: unknown = k === "hadiah" && data[k] === undefined ? 0 : data[k];
    if (typeof v !== "number" || !Number.isSafeInteger(v)) return null;
    if (v < 0 && (KOLOM_SKOR_TAK_NEGATIF as readonly string[]).includes(k)) return null;
    hasil[k] = v === 0 ? 0 : v; // buang -0
  }
  return hasil as unknown as Skor;
}

/**
 * Skor setelah tinjau, dihitung bertahap dengan `ubahAbstrak` dari skor yang ada. Null bila skor tidak ada atau rusak,
 * sumbangan lama tidak bisa dipercaya, atau hitungan menjadi tidak konsisten (`RangeError`, A-61): pemanggil lalu
 * membangun ulang skor dari sumbernya (`susunSkorSetelahTinjau`).
 */
export function skorBertahapSetelahTinjau(skorLama: DocumentData | null | undefined, rencana: RencanaTinjau): Skor | null {
  const skor = skorDariDokumen(skorLama);
  if (skor === null || rencana.poinLama === null) return null;
  try {
    return ubahAbstrak(skor, rencana.poinLama, rencana.poin);
  } catch (galat) {
    if (galat instanceof RangeError) return null;
    throw galat;
  }
}

/** Sumber mentah skor satu peserta, dibaca dari `absen`, `koreksi`, `abstrak`, dan `hadiah` (masing-masing `where uid`). */
export interface SumberMentahSkor {
  absen: readonly DocumentData[];
  koreksi: readonly DocumentData[];
  abstrak: readonly { id: string; data: DocumentData }[];
  /** Tidak ada = kosong. */
  hadiah?: readonly DocumentData[];
}

/**
 * Bangun ulang skor SETELAH tinjau dari sumbernya (gaya `bangunSkorUntuk`): abstrak yang sedang ditinjau diganti
 * dengan keadaan barunya (status dan poin), sebab dokumennya baru ditulis sesudah semua bacaan transaksi. Dipakai bila
 * skor belum ada atau hitungan bertahap tidak konsisten. Skor dibuat bila ada sumber (absen, koreksi, atau abstrak
 * diterima, termasuk yang sedang ditinjau); peserta tanpa skor dan tanpa sumber (abstrak ditolak) tetap tanpa skor,
 * sama dengan skor yang dibuat saat absen atau koreksi pertama (bagian 4.10). Skor lama yang tidak lagi punya sumber
 * ditulis ulang sebagai nol, kecuali skor contoh (`uji: true`), yang milik peserta data contoh tidak pernah dibangun ulang.
 */
export function susunSkorSetelahTinjau(m: {
  uid: string;
  nama: string;
  kelas: string | null;
  program: DocumentData | undefined;
  mentah: SumberMentahSkor;
  idAbstrak: string;
  rencana: RencanaTinjau;
  skorLama: DocumentData | null;
}): HasilSusunSkor {
  const keadaanBaru = { status: m.rencana.status, poin: m.rencana.poin };
  const abstrak: DocumentData[] = m.mentah.abstrak.map((d) => (d.id === m.idAbstrak ? { ...d.data, ...keadaanBaru } : d.data));
  if (!m.mentah.abstrak.some((d) => d.id === m.idAbstrak)) abstrak.push(keadaanBaru);
  const sumber = sumberDariDokumen(
    { absen: m.mentah.absen, koreksi: m.mentah.koreksi, abstrak, hadiah: m.mentah.hadiah ?? [] },
    poinProgram(m.program),
  );
  return susunDokumenSkor({
    uid: m.uid,
    nama: m.nama,
    kelas: m.kelas,
    tampilNama: typeof m.program?.tampilNama === "string" ? m.program.tampilNama : null,
    sumber,
    skorLama: m.skorLama,
  });
}
