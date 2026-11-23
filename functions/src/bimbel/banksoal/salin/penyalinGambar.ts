// Salin gambar soal bank (bucket sendiri, jalur `bank/{uid}/{berkas}`) ke `soal/{ujianId}/{berkas baru}` dengan Admin SDK
// (kontrak bagian 4.15 dan 8.8). Dijalankan SEBELUM transaksi Firestore. Bucket disuntik lewat antarmuka kecil, jadi modul ini
// tidak mengimpor Storage sendiri (pengendali memuatnya malas) dan bisa diuji dengan bucket palsu.
//
// Pemeriksaan tiap berkas: jalur harus `bank/{uid}/{berkas}` (lewat `klasifikasiGambar`), tipe terklaim dan tanda tangan byte
// hanya jpeg/png/webp, ukuran 12 byte sampai di bawah 2 MiB (sama dengan rules `soal`). Berkas hasil salinan diberi nama baru
// yang acak dan token unduhan baru; URL hasilnya sama bentuknya dengan `getDownloadURL` di klien.
import { randomBytes, randomUUID } from "node:crypto";
import { deteksiTipeFoto } from "../../berkasFoto.js";
import { klasifikasiGambar, urlUnduhan, type KonteksGambar } from "./gambar.js";

const MiB = 1024 * 1024;
const UKURAN_MIN = 12;
const UKURAN_DI_BAWAH = 2 * MiB;
const EKSTENSI = { "image/jpeg": "jpg", "image/png": "png", "image/webp": "webp" } as const;
const KONKURENSI_BAWAAN = 5;

/** Bagian `File` Storage yang dipakai (dipenuhi oleh `@google-cloud/storage`). */
export interface BerkasStorage {
  getMetadata(): Promise<[{ contentType?: string; size?: string | number }, ...unknown[]]>;
  download(): Promise<[Buffer, ...unknown[]]>;
  save(
    data: Buffer,
    opsi: { resumable?: boolean; contentType?: string; metadata?: { metadata?: Record<string, string> } },
  ): Promise<unknown>;
  delete(opsi?: { ignoreNotFound?: boolean }): Promise<unknown>;
}
/** Bagian `Bucket` Storage yang dipakai. */
export interface BucketStorage {
  readonly name: string;
  file(path: string): BerkasStorage;
}

export interface HasilSalinan {
  urlBaru: string;
  path: string;
}

export interface DependensiSalin {
  sekarang?: () => number;
  acak?: () => string;
  token?: () => string;
}

/** Jalankan `fn` untuk semua unsur dengan paling banyak `batas` yang berjalan bersamaan. */
async function petakanBerbatas<T>(daftar: readonly T[], batas: number, fn: (x: T) => Promise<void>): Promise<void> {
  let berikut = 0;
  const pekerja = Array.from({ length: Math.min(Math.max(1, batas), daftar.length) }, async () => {
    while (berikut < daftar.length) {
      const i = berikut;
      berikut += 1;
      await fn(daftar[i] as T);
    }
  });
  await Promise.all(pekerja);
}

async function salinSatu(
  bucket: BucketStorage,
  konteks: KonteksGambar,
  ujianId: string,
  pathSumber: string,
  dep: Required<DependensiSalin>,
  dibuat: string[],
): Promise<HasilSalinan | null> {
  try {
    const sumber = bucket.file(pathSumber);
    const [meta] = await sumber.getMetadata();
    const tipeTerklaim = String(meta.contentType ?? "").toLowerCase();
    const ukuran = Number(meta.size);
    if (!Object.hasOwn(EKSTENSI, tipeTerklaim)) return null;
    if (!Number.isFinite(ukuran) || ukuran < UKURAN_MIN || ukuran >= UKURAN_DI_BAWAH) return null;
    const [isi] = await sumber.download();
    if (isi.length < UKURAN_MIN || isi.length >= UKURAN_DI_BAWAH) return null;
    // Tipe sebenarnya dari byte awal (rules Storage hanya melihat tipe yang diklaim klien).
    const tipe = deteksiTipeFoto(isi.subarray(0, UKURAN_MIN));
    if (tipe === null) return null;
    const path = `soal/${ujianId}/${dep.sekarang()}-b-${dep.acak()}.${EKSTENSI[tipe]}`;
    const token = dep.token();
    dibuat.push(path);
    await bucket.file(path).save(isi, { resumable: false, contentType: tipe, metadata: { metadata: { firebaseStorageDownloadTokens: token } } });
    return { path, urlBaru: urlUnduhan(konteks, bucket.name, path, token) };
  } catch {
    return null;
  }
}

/**
 * Salin semua gambar bank yang disebut `daftarUrl`. Mengembalikan peta URL asli -> hasil salinan untuk yang berhasil; URL
 * yang tidak ada di peta gagal (berkas hilang, bukan gambar sah, terlalu besar, atau jalur di luar `bank/`). `dibuat` memuat
 * semua jalur berkas baru, supaya pemanggil bisa membuang yang akhirnya tidak terpakai. Satu berkas sumber disalin sekali
 * walau disebut oleh beberapa URL.
 */
export async function salinGambarBank(a: {
  bucket: BucketStorage;
  konteks: KonteksGambar;
  ujianId: string;
  daftarUrl: Iterable<string>;
  dep?: DependensiSalin;
  konkurensi?: number;
}): Promise<{ berhasil: Map<string, HasilSalinan>; dibuat: string[] }> {
  const dep: Required<DependensiSalin> = {
    sekarang: () => Date.now(),
    acak: () => randomBytes(6).toString("hex"),
    token: () => randomUUID(),
    ...a.dep,
  };
  const perJalur = new Map<string, string[]>();
  for (const url of new Set(a.daftarUrl)) {
    const k = klasifikasiGambar(url, a.konteks);
    if (k.jenis === "bank") perJalur.set(k.path, [...(perJalur.get(k.path) ?? []), url]);
  }
  const dibuat: string[] = [];
  const berhasil = new Map<string, HasilSalinan>();
  await petakanBerbatas([...perJalur.keys()], a.konkurensi ?? KONKURENSI_BAWAAN, async (path) => {
    const hasil = await salinSatu(a.bucket, a.konteks, a.ujianId, path, dep, dibuat);
    if (hasil !== null) for (const url of perJalur.get(path) ?? []) berhasil.set(url, hasil);
  });
  return { berhasil, dibuat };
}

/** Buang berkas hasil salinan yang tidak terpakai. Hanya merapikan: galat diabaikan. */
export async function hapusSalinan(bucket: BucketStorage, daftarPath: readonly string[]): Promise<void> {
  await Promise.allSettled(daftarPath.map((path) => bucket.file(path).delete({ ignoreNotFound: true })));
}
