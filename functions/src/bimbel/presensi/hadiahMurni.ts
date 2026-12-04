/**
 * Kampanye poin (hadiah): keputusan MURNI tanpa Firestore, dipakai `presensi/hadiah.ts` dan diuji unit.
 *
 * Satu kampanye memberi poin hadiah (1..`BATAS.hadiahPoinMaks`) kepada beberapa peserta, satu dokumen
 * `hadiah/{idKampanye}_{uid}` per peserta. Nilai yang dikirim admin MUTLAK: `poin` 0 berarti peserta dikeluarkan dari
 * kampanye. Selisih terhadap nilai tersimpan masuk ke `skor.hadiah` dan `skor.poin`.
 */
import type { DocumentData } from "firebase-admin/firestore";
import { BATAS } from "../skema.js";

export const GALAT_KAMPANYE_TIDAK_ADA = "Kampanye tidak ditemukan.";
export const GALAT_KAMPANYE_DIBATALKAN = "Kampanye ini sudah dibatalkan.";
export const GALAT_JUDUL_KAMPANYE_PENDEK = `Judul kampanye minimal ${BATAS.kampanyeJudulMin} karakter.`;
export const GALAT_HADIAH_TENGGAT = "Sebagian hadiah belum tersimpan. Kirim ulang.";
/** Alasan `dilewati` untuk orang yang bukan peserta diterima program ini. */
export const ALASAN_BUKAN_PESERTA = "Bukan peserta yang diterima di program ini.";

/** Id dokumen hadiah satu peserta dalam satu kampanye. */
export function idHadiah(idKampanye: string, uid: string): string {
  return `${idKampanye}_${uid}`;
}

/** Poin hadiah tersimpan bila sah (bilangan bulat 1..maks), selain itu 0 (dokumen rusak dianggap tanpa poin). */
export function poinHadiahTersimpan(data: DocumentData | null | undefined): number {
  const v: unknown = data?.poin;
  return typeof v === "number" && Number.isSafeInteger(v) && v >= 1 && v <= BATAS.hadiahPoinMaks ? v : 0;
}

/** Status kampanye dari dokumen: `aktif`, `dibatalkan`, atau null bila dokumen tidak ada. */
export function statusKampanye(data: DocumentData | null | undefined): "aktif" | "dibatalkan" | null {
  if (data === null || data === undefined) return null;
  return data.status === "dibatalkan" ? "dibatalkan" : "aktif";
}

/** Keputusan untuk satu butir `hadiahAtur`. */
export type RencanaHadiah =
  /** Tidak ada yang berubah (nilai dan catatan sama, atau `poin` 0 untuk peserta yang memang tidak menerima). */
  | { jenis: "tetap" }
  /** Tidak diproses; `alasan` dikembalikan ke admin. */
  | { jenis: "lewati"; alasan: string }
  /** Hadiah baru. */
  | { jenis: "buat"; poinBaru: number; catatan: string }
  /** Nilai atau catatan berubah. */
  | { jenis: "ubah"; poinLama: number; poinBaru: number; catatan: string }
  /** Peserta dikeluarkan dari kampanye (`poin` 0). */
  | { jenis: "hapus"; poinLama: number };

/**
 * Putuskan satu butir. `lama` = dokumen `hadiah` yang ada (null bila belum), `peserta` = apakah sasaran peserta diterima
 * program ini (dibaca di dalam transaksi). Mengeluarkan dan membiarkan nilai yang sama selalu boleh; memberi atau mengubah
 * nilai hanya untuk peserta diterima.
 */
export function rencanaHadiah(
  lama: DocumentData | null,
  item: { poin: number; catatan: string },
  peserta: boolean,
): RencanaHadiah {
  const catatan = item.catatan.trim();
  if (lama === null) {
    if (item.poin === 0) return { jenis: "tetap" };
    if (!peserta) return { jenis: "lewati", alasan: ALASAN_BUKAN_PESERTA };
    return { jenis: "buat", poinBaru: item.poin, catatan };
  }
  const poinLama = poinHadiahTersimpan(lama);
  if (item.poin === 0) return { jenis: "hapus", poinLama };
  const catatanLama = typeof lama.catatan === "string" ? lama.catatan : "";
  if (item.poin === poinLama && catatan === catatanLama) return { jenis: "tetap" };
  if (!peserta) return { jenis: "lewati", alasan: ALASAN_BUKAN_PESERTA };
  return { jenis: "ubah", poinLama, poinBaru: item.poin, catatan };
}

/** Selisih poin dan jumlah penerima kampanye akibat satu rencana. */
export function selisihKampanye(r: RencanaHadiah): { poin: number; penerima: number } {
  switch (r.jenis) {
    case "buat":
      return { poin: r.poinBaru, penerima: 1 };
    case "ubah":
      return { poin: r.poinBaru - r.poinLama, penerima: 0 };
    case "hapus":
      return { poin: -r.poinLama, penerima: -1 };
    default:
      return { poin: 0, penerima: 0 };
  }
}

/**
 * Isi kampanye yang ditulis `kampanyeSimpan` untuk kampanye yang sudah ada: hanya kolom yang berubah. `sumber` yang tidak
 * dikirim (undefined) dibiarkan. Objek kosong = tidak ada yang berubah.
 */
export function ubahanKampanye(
  lama: DocumentData,
  baru: { judul: string; keterangan: string; sumber?: { ujianId: string; judulUjian: string } | null },
): Record<string, unknown> {
  const ubah: Record<string, unknown> = {};
  if (lama.judul !== baru.judul) ubah.judul = baru.judul;
  if (lama.keterangan !== baru.keterangan) ubah.keterangan = baru.keterangan;
  if (baru.sumber !== undefined) {
    const s = baru.sumber;
    const l: unknown = lama.sumber;
    const sama =
      s === null
        ? l === null
        : typeof l === "object" && l !== null && (l as DocumentData).ujianId === s.ujianId && (l as DocumentData).judulUjian === s.judulUjian;
    if (!sama) ubah.sumber = s === null ? null : { ujianId: s.ujianId, judulUjian: s.judulUjian };
  }
  return ubah;
}
