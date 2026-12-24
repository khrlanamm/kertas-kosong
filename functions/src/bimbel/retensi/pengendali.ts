import { getFirestore, type Firestore } from "firebase-admin/firestore";
import { logger } from "firebase-functions/v2";
import type { Bucket } from "../kaskadeUid.js";
import type { HasilRetensi } from "./jalankan.js";

/** Pencatat log (bentuk `logger` firebase-functions); tes menyuntikkan perekam. */
export interface PencatatRetensi {
  info(pesan: string, data?: Record<string, unknown>): void;
  error(pesan: string, data?: Record<string, unknown>): void;
}

/** Semua opsional: pengendali terjadwal memanggilnya tanpa argumen; tes menyuntikkan jam, Firestore, Storage, dan pencatat. */
export interface OpsiPengendaliRetensi {
  db?: Firestore;
  sekarangMs?: number;
  bucket?: Bucket;
  ukuranHalaman?: number;
  log?: PencatatRetensi;
}

/**
 * Pengendali `retensi` (kontrak bagian 8.9): jalankan `jalankanRetensi` pada jam sekarang, catat ringkasan, dan LEMPAR galat
 * bila ada program yang gagal supaya muncul di pemantauan (program lain sudah diproses; yang gagal dicoba lagi besok).
 *
 * Log hanya memuat jumlah dan id program (bukan data pribadi); tidak pernah mencatat uid, nama, isi dokumen, atau pesan galat
 * asli (bisa memuat jalur berisi uid). Pelaksana diimpor malas: modul berat tidak dimuat saat fungsi lain dingin-mulai.
 */
export async function pengendali(opsi: OpsiPengendaliRetensi = {}): Promise<HasilRetensi> {
  const { db, sekarangMs, log, ...opsiJalankan } = opsi;
  const { jalankanRetensi } = await import("./jalankan.js");
  const pencatat: PencatatRetensi = log ?? logger;

  const hasil = await jalankanRetensi(db ?? getFirestore(), sekarangMs ?? Date.now(), opsiJalankan);
  pencatat.info("retensi: selesai", {
    diperiksa: hasil.diperiksa,
    meetDihapus: hasil.meetDihapus,
    rekamanDiturunkan: hasil.rekamanDiturunkan,
    dataDihapus: hasil.dataDihapus,
    galat: hasil.galat.length,
  });
  if (hasil.galat.length === 0) return hasil;

  const id = [...new Set(hasil.galat.map((g) => g.programId))];
  pencatat.error("retensi: sebagian program gagal diproses", { galat: hasil.galat });
  throw new Error(`Retensi gagal untuk ${id.length} program: ${id.join(", ")}.`);
}
