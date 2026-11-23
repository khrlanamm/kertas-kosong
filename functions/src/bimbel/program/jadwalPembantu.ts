import type { DocumentData, Firestore } from "firebase-admin/firestore";
import * as logger from "firebase-functions/logger";
import { cariTumpangTindih, periksaWaktuPertemuan, type PertemuanUntukBentrok } from "../jadwal.js";
import { KOLEKSI, uraiIdPertemuan, type Fase, type PeringatanBentrok } from "../skema.js";
import { ms, refProgram } from "./umum.js";

/**
 * Pembantu jadwal pertemuan untuk `aturJadwal` (kontrak 8.3, A-28) dan pembentuk masukan kesiapan.
 * Fungsi murni (tanpa Firestore) menerima dokumen polos `{id, data}`; hanya `hitungPeringatanBentrok` membaca database.
 */

/** Dokumen Firestore yang sudah dibaca: id dan isinya (Timestamp boleh berupa objek ber-`toMillis`). */
export interface DokumenPlain {
  id: string;
  data: DocumentData;
}

/** Batas jumlah peringatan bentrok pada keluaran (sama dengan batas larik di skema keluaran `aturJadwal`). */
export const PERINGATAN_BENTROK_MAKS = 1000;

/** Pesan bila hanya salah satu dari jam mulai dan jam selesai yang diisi. */
export const PESAN_JADWAL_SEPARUH = "Isi jam mulai dan jam selesai, atau kosongkan keduanya.";

/**
 * Periksa satu item jadwal terhadap fasenya. Mengembalikan pesan galat, atau null bila sah.
 * Keduanya null = mengosongkan jadwal (sah); salah satu null = galat; selain itu `periksaWaktuPertemuan`.
 */
export function periksaItemJadwal(fase: Pick<Fase, "nama" | "mulai" | "selesai">, mulaiMs: number | null, selesaiMs: number | null): string | null {
  if (mulaiMs === null && selesaiMs === null) return null;
  if (mulaiMs === null || selesaiMs === null) return PESAN_JADWAL_SEPARUH;
  return periksaWaktuPertemuan(fase, mulaiMs, selesaiMs);
}

const daftarTeks = (v: unknown): string[] => (Array.isArray(v) ? v.filter((x): x is string => typeof x === "string") : []);

/** Peta id slot ke uid orang di dalamnya (tentor dan fasilitator), untuk `cariTumpangTindih`. */
export function orangPerSlot(slotDocs: readonly DokumenPlain[]): Record<string, string[]> {
  return Object.fromEntries(slotDocs.map((d) => [d.id, [...daftarTeks(d.data.tentorUid), ...daftarTeks(d.data.fasilitatorUid)]]));
}

/**
 * Peringatan bentrok atas SEMUA pertemuan program yang sudah terjadwal (bukan hanya yang baru diubah). Kelas dan mapel
 * dibaca dari dokumen, atau dari id bila kolomnya hilang; dokumen yang tidak bisa dikenali dilewati. Dipangkas sampai
 * `PERINGATAN_BENTROK_MAKS` supaya keluaran tetap lolos skema. Peringatan tidak pernah memblokir.
 */
export function bangunBentrok(pertemuanDocs: readonly DokumenPlain[], slotDocs: readonly DokumenPlain[]): PeringatanBentrok[] {
  const daftar: PertemuanUntukBentrok[] = [];
  for (const d of pertemuanDocs) {
    const urai = uraiIdPertemuan(d.id);
    const kelas = typeof d.data.kelas === "string" ? d.data.kelas : urai?.kelas;
    const mapel = typeof d.data.mapel === "string" ? d.data.mapel : urai?.mapel;
    if (kelas === undefined || mapel === undefined) continue;
    daftar.push({ id: d.id, kelas, mapel, mulaiMs: ms(d.data.mulai), selesaiMs: ms(d.data.selesai) });
  }
  const hasil = cariTumpangTindih(daftar, orangPerSlot(slotDocs));
  return hasil.length <= PERINGATAN_BENTROK_MAKS ? hasil : hasil.slice(0, PERINGATAN_BENTROK_MAKS);
}

/** Baca semua pertemuan dan slot program lalu hitung peringatan bentrok. */
export async function hitungPeringatanBentrok(db: Firestore, programId: string): Promise<PeringatanBentrok[]> {
  const ref = refProgram(db, programId);
  const [pertemuan, slot] = await Promise.all([ref.collection(KOLEKSI.pertemuan).get(), ref.collection(KOLEKSI.slot).get()]);
  return bangunBentrok(
    pertemuan.docs.map((d) => ({ id: d.id, data: d.data() })),
    slot.docs.map((d) => ({ id: d.id, data: d.data() })),
  );
}

/**
 * Seperti `hitungPeringatanBentrok`, untuk dipanggil SESUDAH jadwal tersimpan: peringatan hanya saran, jadi galat baca tidak boleh
 * membuat `aturJadwal` melaporkan kegagalan padahal jadwalnya sudah tersimpan. Galat dicatat tanpa data pribadi (id program, kode,
 * pesan) dan hasilnya daftar kosong. `catat` disuntik supaya bisa diuji (bawaan: `logger.warn`).
 */
export async function peringatanBentrokAman(
  db: Firestore,
  programId: string,
  catat: (pesan: string, data: Record<string, unknown>) => void = logger.warn,
): Promise<PeringatanBentrok[]> {
  try {
    return await hitungPeringatanBentrok(db, programId);
  } catch (galat) {
    const kode: unknown = typeof galat === "object" && galat !== null ? (galat as { code?: unknown }).code : undefined;
    catat("aturJadwal: peringatan bentrok tidak terbaca; jadwal sudah tersimpan.", {
      programId,
      kode: typeof kode === "string" || typeof kode === "number" ? kode : null,
      pesan: galat instanceof Error ? galat.message : String(galat),
    });
    return [];
  }
}
