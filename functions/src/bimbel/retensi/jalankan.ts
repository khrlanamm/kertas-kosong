/**
 * Pelaksana retensi (kontrak bagian 8.9, 12; amandemen A-08, A-77, A-219): menghapus tautan Meet begitu program berakhir,
 * menurunkan rekaman 12 bulan, dan menghapus data peserta 24 bulan setelah program berakhir (seminar: hanya data pendaftarnya).
 * Keputusan ada di `jadwalRetensi.ts` (murni); berkas ini membaca program, menjalankan tindakan, dan mengumpulkan hasil. Jam dan
 * `Firestore` disuntik, jadi tes bisa memajukan waktu tanpa menunggu.
 *
 * - Program bimbel dan seminar dibaca 200 per halaman (berhalaman supaya program ke-201 dan seterusnya tidak terlewat
 *   diam-diam), hanya kolom yang dibutuhkan keputusan; semuanya dibaca SEBELUM ada yang ditulis.
 * - Tautan Meet tidak punya penanda: tiap program yang sudah berakhir dibaca lagi setiap hari (satu pembacaan bila kosong).
 * - Tiap program yang jatuh tempo diproses BERURUTAN. Butir (a) memakai `turunkanRekamanProgram` (kosongkan semua `linkRekaman`,
 *   isi `rekamanDiturunkan`); butir (b) memakai `hapusDataPendaftarProgram`, isi yang sama dengan `hapusPendaftarProgram`
 *   (bimbel: semua entri per-uid `ENTRI_DATA_PESERTA`; seminar: `ENTRI_PII_PENDAFTAR`; foto program, nama di `slot`, penghitung 0;
 *   TIDAK `materi`, `bank_soal`) lalu mengisi `dataDihapus` HANYA setelah semuanya selesai.
 * - Draf yang masih kosong tidak diproses butir (a) dan (b) dan tidak ditandai (A-210).
 * - Idempoten: penanda `rekamanDiturunkan` dan `dataDihapus` membuat panggilan berikutnya tidak melakukan apa pun. Galat di
 *   tengah jalan membiarkan penanda kosong, jadi panggilan berikutnya (besok) melanjutkan.
 * - Kegagalan satu program tidak menghentikan program lain: galat dikumpulkan di `galat` dengan pesan TANPA data pribadi
 *   (langkah dan kode galat saja; pesan asli Firestore dan Storage bisa memuat jalur berisi uid, jadi tidak dipakai).
 *   Program yang hilang atau sedang dihapus di tengah proses dilewati, bukan galat.
 */
import type { DocumentData, DocumentReference, Firestore, QueryDocumentSnapshot } from "firebase-admin/firestore";
import { hapusDataPendaftarProgram } from "../hapusPendaftar.js";
import { bacaIsiProgram, layakDihapus, perluBacaIsi } from "../kaskade.js";
import { PenulisMassal, type Bucket } from "../kaskadeUid.js";
import { turunkanRekamanProgram } from "../program/turunkanRekaman.js";
import { ENUM, KOLEKSI } from "../skema.js";
import { KOLOM_RETENSI, meetJatuhTempo, tentukanTindakanRetensi, type TindakanRetensi } from "./jadwalRetensi.js";

/** Paling banyak program per halaman query. */
export const HALAMAN_PROGRAM = 200;

export interface OpsiRetensi {
  /** Bucket Storage; bawaan bucket proyek. Untuk tes. */
  bucket?: Bucket;
  /** Program per halaman query (1..`HALAMAN_PROGRAM`); bawaan 200. Untuk tes halaman. */
  ukuranHalaman?: number;
}

export interface GalatRetensi {
  programId: string;
  /** Pesan pendek tanpa data pribadi: langkah yang gagal dan, bila ada, kode galat. */
  pesan: string;
}

export interface HasilRetensi {
  /** Jumlah program bimbel dan seminar yang dibaca dan dinilai (termasuk yang tidak jatuh tempo). */
  diperiksa: number;
  /** Id program yang tautan Meet-nya dihapus pada panggilan ini, urut id. Program tanpa tautan tidak ikut. */
  meetDihapus: string[];
  /** Id program yang rekamannya diturunkan pada panggilan ini, urut id. */
  rekamanDiturunkan: string[];
  /** Id program yang data pesertanya dihapus pada panggilan ini, urut id. */
  dataDihapus: string[];
  galat: GalatRetensi[];
}

interface Calon {
  ref: DocumentReference<DocumentData>;
  program: DocumentData;
  tindakan: TindakanRetensi;
  hapusMeet: boolean;
}

const POLA_KODE = /^[A-Za-z0-9_.-]{1,40}$/;

/**
 * Pesan galat yang aman dicatat: "Gagal {langkah}." ditambah kode galat bila berupa bilangan bulat atau kata pendek (kode gRPC
 * atau `HttpsError`). Teks pesan asli tidak pernah dipakai: pesan Firestore dan Storage bisa memuat jalur dokumen berisi uid.
 */
export function pesanGalat(langkah: string, galat: unknown): string {
  const kode = typeof galat === "object" && galat !== null ? (galat as { code?: unknown }).code : undefined;
  const sah = (typeof kode === "number" && Number.isInteger(kode)) || (typeof kode === "string" && POLA_KODE.test(kode));
  return sah ? `Gagal ${langkah} (kode ${String(kode)}).` : `Gagal ${langkah}.`;
}

/** Program sudah hilang atau sedang dihapus (kaskade `hapusProgram` yang mengurus isinya)? Gagal membaca dianggap belum. */
async function programHilang(ref: DocumentReference<DocumentData>): Promise<boolean> {
  try {
    const snap = await ref.get();
    return !snap.exists || snap.get("status") === "dihapus";
  } catch {
    return false;
  }
}

/**
 * Draf yang masih kosong (kontrak 8.4: penghitung 0, tanpa dokumen pendaftar dan keanggotaan)? Tidak ada data peserta yang perlu
 * dihapus, sedangkan penandanya merugikan draf yang tanggalnya salah tahun: `dataDihapus` mengunci programnya (A-209), dan
 * `rekamanDiturunkan` membuat rekamannya kelak tidak ikut diturunkan.
 */
async function drafKosong(c: Calon): Promise<boolean> {
  return perluBacaIsi(c.program) && layakDihapus(c.program, await bacaIsiProgram(c.ref));
}

/** Baca semua program bimbel dan seminar (berhalaman) dan simpan yang jatuh tempo. Tidak menulis apa pun. */
async function kumpulkanCalon(db: Firestore, sekarangMs: number, ukuran: number, hasil: HasilRetensi): Promise<Calon[]> {
  const calon: Calon[] = [];
  let kursor: QueryDocumentSnapshot<DocumentData> | undefined;
  for (;;) {
    let kueri = db.collection(KOLEKSI.program).where("jenis", "in", [...ENUM.jenisProgram]).select(...KOLOM_RETENSI).limit(ukuran);
    if (kursor !== undefined) kueri = kueri.startAfter(kursor);
    const halaman = await kueri.get();
    for (const d of halaman.docs) {
      hasil.diperiksa += 1;
      const program = d.data();
      const tindakan = tentukanTindakanRetensi({ program, sekarangMs });
      const hapusMeet = meetJatuhTempo({ program, sekarangMs });
      if (hapusMeet || tindakan.turunkanRekaman || tindakan.hapusDataPeserta) calon.push({ ref: d.ref, program, tindakan, hapusMeet });
    }
    if (halaman.size < ukuran) return calon;
    kursor = halaman.docs[halaman.docs.length - 1];
  }
}

/** Hapus semua tautan Meet satu program. Mengembalikan jumlah dokumen yang dihapus. */
async function hapusMeetProgram(db: Firestore, ref: DocumentReference<DocumentData>): Promise<number> {
  const snap = await ref.collection(KOLEKSI.meet).select().get();
  if (snap.empty) return 0;
  const penulis = new PenulisMassal(db);
  for (const d of snap.docs) penulis.hapus(d.ref);
  await penulis.tutup();
  return snap.size;
}

/** Jalankan tindakan satu program; tautan Meet, butir (a), dan butir (b) masing-masing dicoba walau yang lain gagal. */
async function prosesProgram(db: Firestore, c: Calon, opsi: OpsiRetensi, hasil: HasilRetensi): Promise<void> {
  const id = c.ref.id;
  if (c.hapusMeet) {
    try {
      if ((await hapusMeetProgram(db, c.ref)) > 0) hasil.meetDihapus.push(id);
    } catch (galat) {
      if (await programHilang(c.ref)) return;
      hasil.galat.push({ programId: id, pesan: pesanGalat("menghapus tautan Meet", galat) });
    }
  }
  if (!c.tindakan.turunkanRekaman && !c.tindakan.hapusDataPeserta) return;
  try {
    if (await drafKosong(c)) return;
  } catch (galat) {
    hasil.galat.push({ programId: id, pesan: pesanGalat("memeriksa isi draf", galat) });
    return;
  }
  if (c.tindakan.turunkanRekaman) {
    try {
      await turunkanRekamanProgram(db, c.ref, null);
      hasil.rekamanDiturunkan.push(id);
    } catch (galat) {
      if (await programHilang(c.ref)) return;
      hasil.galat.push({ programId: id, pesan: pesanGalat("menurunkan rekaman", galat) });
    }
  }
  if (c.tindakan.hapusDataPeserta) {
    try {
      await hapusDataPendaftarProgram(db, c.ref, c.program, opsi.bucket === undefined ? {} : { bucket: opsi.bucket });
      hasil.dataDihapus.push(id);
    } catch (galat) {
      if (await programHilang(c.ref)) return;
      hasil.galat.push({ programId: id, pesan: pesanGalat("menghapus data peserta", galat) });
    }
  }
}

/**
 * Jalankan retensi pada `sekarangMs` (kontrak bagian 8.9). Mengembalikan ringkasan; galat per program dikumpulkan di
 * `galat` (pemanggil, yaitu pengendali terjadwal, yang memutuskan melempar). Galat membaca daftar program dilempar.
 */
export async function jalankanRetensi(db: Firestore, sekarangMs: number, opsi: OpsiRetensi = {}): Promise<HasilRetensi> {
  const hasil: HasilRetensi = { diperiksa: 0, meetDihapus: [], rekamanDiturunkan: [], dataDihapus: [], galat: [] };
  const diminta = opsi.ukuranHalaman;
  const ukuran = diminta !== undefined && Number.isInteger(diminta) && diminta >= 1 ? Math.min(diminta, HALAMAN_PROGRAM) : HALAMAN_PROGRAM;
  const calon = await kumpulkanCalon(db, sekarangMs, ukuran, hasil);
  for (const c of calon) await prosesProgram(db, c, opsi, hasil);
  return hasil;
}
