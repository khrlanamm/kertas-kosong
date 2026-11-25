// `kelolaBankSoal.salinKeTryout` (kontrak bagian 8.8, A-25): admin menyalin butir bank soal yang disetujui ke satu subtes tryout.
//
// Urutan kerja:
//  1. Admin, masukan sah (id aman, tanpa duplikat), tryout dan subtes ada, SEMUA butir ada dan `disetujui`; satu yang tidak
//     sah menolak seluruh permintaan sebelum apa pun ditulis.
//  2. Gambar bank (`bank/{uid}/...` pada teks soal, pilihan, pembahasan, bacaan) disalin dengan Admin SDK ke
//     `soal/{ujianId}/` SEBELUM transaksi; URL di teks hasil ditulis ulang. Butir yang gambarnya gagal dilewati.
//  3. Satu transaksi membuat `ujian/{ujianId}/soal/b-{bankId}` (`tx.create`; keadaan "sudah disalin" dibaca dari dokumen
//     ini, bukan dari `dipakaiDi`), stimulus per kelompok, menambah `dipakaiDi`, dan menaikkan
//     `ujian.jumlahSoal.{subtesId}` dengan `FieldValue.increment` (jalur bertitik, peta lain tidak tertimpa).
//  4. Salinan gambar yang akhirnya tidak terpakai (transaksi gagal, atau butir dilewati karena balapan) dibuang.
// Aturan murni (validasi kunci, pemeta, rencana, URL gambar) ada di `salin/`.
import { getApp } from "firebase-admin/app";
import {
  FieldValue,
  getFirestore,
  type DocumentData,
  type DocumentReference,
  type DocumentSnapshot,
  type Firestore,
  type Query,
  type QuerySnapshot,
  type Transaction,
} from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { bebasDuplikat, bungkusTransaksi, idDokumen, wajibAdmin, wajibMasuk } from "../../akses.js";
import { transaksiTertutup } from "../kaskadeUid.js";
import { KOLEKSI, periksaMasukan, type KeluaranBankSalinKeTryout, type MasukanBankSalinKeTryout, type StatusBank } from "../skema.js";
import { buatKonteksGambar, type KonteksGambar } from "./salin/gambar.js";
import { idSoalTarget, perluTandaiPakai } from "./salin/pemeta.js";
import type { BucketStorage, HasilSalinan } from "./salin/penyalinGambar.js";
import { idStimulusKandidat, susunRencana, type HasilRencana } from "./salin/rencana.js";

const SUB_SOAL = "soal";
const SUB_STIMULUS = "stimulus";
const DISETUJUI: StatusBank = "disetujui";

/** Percobaan ulang bila dua panggilan serentak berebut membuat dokumen yang sama (`already-exists` saat commit). */
const PERCOBAAN_MAKS = 3;
/** Paling banyak percobaan bila transaksi ditutup Firestore karena rebutan. */
const PERCOBAAN_TUTUP = 5;

interface Masukan {
  ujianId: string;
  subtesId: string;
  soalIds: string[];
}

/** Pesan galat masukan: duplikat memakai pesan kontrak, selain itu menyebut kolom pertama yang salah. */
function pesanMasukan(galat: readonly string[]): string {
  if (galat.some((g) => g.includes("Daftar memuat duplikat."))) return "Daftar memuat duplikat.";
  const kolom = /^masukan\.(\w+)/.exec(galat[0] ?? "");
  return kolom ? `Parameter ${kolom[1]} tidak valid.` : "Masukan tidak valid.";
}

function bacaMasukan(data: unknown): Masukan {
  const galat = periksaMasukan("kelolaBankSoal", data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", pesanMasukan(galat));
  const d = data as MasukanBankSalinKeTryout;
  const ujianId = idDokumen(d.ujianId, "ujianId");
  const subtesId = idDokumen(d.subtesId, "subtesId");
  const soalIds = d.soalIds.map((id) => idDokumen(id, "soalIds"));
  bebasDuplikat(soalIds);
  return { ujianId, subtesId, soalIds };
}

/** Nama bucket bawaan dari konfigurasi aplikasi (`FIREBASE_CONFIG`), tanpa memuat klien Storage. */
function namaBucket(): string | null {
  try {
    const nama = getApp().options.storageBucket;
    return typeof nama === "string" && nama !== "" ? nama : null;
  } catch {
    return null;
  }
}

// --- pembacaan keadaan (dipakai di luar dan di dalam transaksi) ---

interface Pembaca {
  ambil(...refs: DocumentReference[]): Promise<DocumentSnapshot[]>;
  kueri(q: Query): Promise<QuerySnapshot>;
}
const pembacaDb = (db: Firestore): Pembaca => ({ ambil: (...refs) => db.getAll(...refs), kueri: (q) => q.get() });
const pembacaTx = (tx: Transaction): Pembaca => ({ ambil: (...refs) => tx.getAll(...refs), kueri: (q) => tx.get(q) });

interface Keadaan {
  bank: Map<string, DocumentData>;
  soalTargetAda: Set<string>;
  stimulusAda: Set<string>;
  urutanTertinggi: number;
}

/** Baca tryout, butir bank, dokumen target, dan urutan tertinggi; lempar galat kontrak bila ada yang tidak sah. */
async function muatKeadaan(db: Firestore, baca: Pembaca, m: Masukan): Promise<Keadaan> {
  const refUjian = db.collection(KOLEKSI.ujian).doc(m.ujianId);
  const n = m.soalIds.length;
  const snaps = await baca.ambil(
    refUjian,
    ...m.soalIds.map((id) => db.collection(KOLEKSI.bankSoal).doc(id)),
    ...m.soalIds.map((id) => refUjian.collection(SUB_SOAL).doc(idSoalTarget(id))),
  );
  const snapUjian = snaps[0] as DocumentSnapshot;
  if (!snapUjian.exists) throw new HttpsError("not-found", "Tryout tidak ditemukan.");
  const subtes: unknown = snapUjian.get("subtes");
  const adaSubtes =
    Array.isArray(subtes) && subtes.some((s) => typeof s === "object" && s !== null && (s as { id?: unknown }).id === m.subtesId);
  if (!adaSubtes) throw new HttpsError("not-found", "Subtes tidak ditemukan.");

  const bank = new Map<string, DocumentData>();
  m.soalIds.forEach((id, i) => {
    const butir = snaps[1 + i] as DocumentSnapshot;
    if (!butir.exists) throw new HttpsError("not-found", `Soal ${id} tidak ditemukan.`);
    if (butir.get("status") !== DISETUJUI) throw new HttpsError("failed-precondition", `Soal ${id} belum disetujui.`);
    bank.set(id, butir.data() ?? {});
  });
  const soalTargetAda = new Set(snaps.slice(1 + n).filter((d) => d.exists).map((d) => d.id));

  const kandidat = idStimulusKandidat({ subtesId: m.subtesId, soalIds: m.soalIds, bank });
  const stimulusAda = new Set<string>();
  if (kandidat.length > 0) {
    const ada = await baca.ambil(...kandidat.map((id) => refUjian.collection(SUB_STIMULUS).doc(id)));
    for (const d of ada) if (d.exists) stimulusAda.add(d.id);
  }

  // Tanpa orderBy: satu filter kesamaan tidak butuh indeks komposit (bagian 11).
  const soalSubtes = await baca.kueri(refUjian.collection(SUB_SOAL).where("subtesId", "==", m.subtesId));
  let urutanTertinggi = 0;
  for (const d of soalSubtes.docs) {
    const u: unknown = d.get("urutan");
    if (typeof u === "number" && Number.isFinite(u) && u > urutanTertinggi) urutanTertinggi = u;
  }
  return { bank, soalTargetAda, stimulusAda, urutanTertinggi };
}

// --- transaksi ---

async function transaksiSalin(
  db: Firestore,
  m: Masukan,
  konteks: KonteksGambar,
  gambarBaru: (url: string) => string | null,
): Promise<HasilRencana> {
  const refUjian = db.collection(KOLEKSI.ujian).doc(m.ujianId);
  for (let percobaan = 1; ; percobaan += 1) {
    try {
      return await bungkusTransaksi(() =>
        db.runTransaction(async (tx) => {
          const keadaan = await muatKeadaan(db, pembacaTx(tx), m);
          const rencana = susunRencana({ subtesId: m.subtesId, soalIds: m.soalIds, ...keadaan, konteks, gambarBaru });
          // Semua pembacaan selesai; mulai menulis.
          for (const s of rencana.stimulus) tx.create(refUjian.collection(SUB_STIMULUS).doc(s.id), s.dok);
          for (const s of rencana.soal) {
            tx.create(refUjian.collection(SUB_SOAL).doc(s.soalId), s.dok);
            const entri = { ujianId: m.ujianId, soalId: s.soalId };
            if (perluTandaiPakai(keadaan.bank.get(s.bankId)?.dipakaiDi, entri)) {
              tx.update(db.collection(KOLEKSI.bankSoal).doc(s.bankId), { dipakaiDi: FieldValue.arrayUnion(entri) });
            }
          }
          if (rencana.soal.length > 0) {
            tx.update(refUjian, { [`jumlahSoal.${m.subtesId}`]: FieldValue.increment(rencana.soal.length) });
          }
          return rencana;
        }, { maxAttempts: 10 }),
      );
    } catch (galat) {
      // Panggilan serentak yang kalah balapan: ulang supaya membaca dokumen pemenang dan melewatinya.
      if (galat instanceof HttpsError && galat.code === "already-exists" && percobaan < PERCOBAAN_MAKS) continue;
      // Transaksi ditutup Firestore karena rebutan (emulator: INVALID_ARGUMENT "Transaction is invalid or closed"): ulang
      // dari awal dengan jeda acak; isi transaksi hanya membaca dan menulis lewat `tx`, jadi aman diulang.
      if (transaksiTertutup(galat)) {
        if (percobaan >= PERCOBAAN_TUTUP) throw new HttpsError("aborted", "Server sedang sibuk. Coba lagi.");
        await new Promise<void>((selesai) => setTimeout(selesai, 30 * percobaan + Math.floor(Math.random() * 30)));
        continue;
      }
      throw galat;
    }
  }
}

// --- pengendali ---

export async function salinKeTryout(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  await wajibAdmin(uid);
  const m = bacaMasukan(req.data);

  const db = getFirestore();
  const konteks = buatKonteksGambar(namaBucket(), process.env);

  // 1. Periksa semua butir lebih dulu dan kumpulkan gambar bank yang perlu disalin (rencana percobaan).
  const awal = await muatKeadaan(db, pembacaDb(db), m);
  const perlu = new Set<string>();
  susunRencana({
    subtesId: m.subtesId,
    soalIds: m.soalIds,
    ...awal,
    konteks,
    gambarBaru: (url) => {
      perlu.add(url);
      return url;
    },
  });

  // 2. Salin gambar sebelum transaksi (Storage dimuat hanya bila ada gambar).
  let bucket: BucketStorage | null = null;
  const berhasil = new Map<string, HasilSalinan>();
  const dibuat: string[] = [];
  if (perlu.size > 0 && konteks.bucket !== null) {
    const { getStorage } = await import("firebase-admin/storage");
    const { salinGambarBank } = await import("./salin/penyalinGambar.js");
    bucket = getStorage().bucket(konteks.bucket) as unknown as BucketStorage;
    const hasil = await salinGambarBank({ bucket, konteks, ujianId: m.ujianId, daftarUrl: perlu });
    for (const [url, salinan] of hasil.berhasil) berhasil.set(url, salinan);
    dibuat.push(...hasil.dibuat);
  }
  const buangSalinan = async (paths: readonly string[]) => {
    if (bucket === null || paths.length === 0) return;
    const { hapusSalinan } = await import("./salin/penyalinGambar.js");
    await hapusSalinan(bucket, paths);
  };

  // 3. Satu transaksi dengan keadaan terbaru.
  let rencana: HasilRencana;
  try {
    rencana = await transaksiSalin(db, m, konteks, (url) => berhasil.get(url)?.urlBaru ?? null);
  } catch (galat) {
    await buangSalinan(dibuat);
    throw galat;
  }

  // 4. Buang salinan gambar yang tidak dipakai dokumen mana pun (butir dilewati atau kalah balapan).
  const terpakai = new Set<string>();
  for (const url of rencana.gambarDipakai) {
    const salinan = berhasil.get(url);
    if (salinan !== undefined) terpakai.add(salinan.path);
  }
  await buangSalinan(dibuat.filter((path) => !terpakai.has(path)));

  const keluaran: KeluaranBankSalinKeTryout = { disalin: rencana.soal.length, dilewati: rencana.dilewati };
  return keluaran;
}
