/**
 * Aksi anggota `kelolaKabar` (kontrak bagian 8.13, A-130): `jawab` dan `ambilBerkas`.
 *
 * Urutan pemeriksaan `jawab`: masukan; program ada dan belum dihapus; (1) pemanggil pendaftar diterima program ini; (2) kabar
 * terbit, berjenis formulir, dan `mulai <= sekarang < sampai`; (3) pemanggil termasuk sasaran (peran dan kelas dari
 * pendaftaran); (4) isian sah terhadap pertanyaan yang tampil (`putuskanIsian`) dan berkas sah (`dekodeBerkasJawaban`).
 * Berkas baru ditulis ke Storage SEBELUM transaksi; transaksi membaca ulang program, pendaftaran, dan jawaban, lalu menulis jawaban
 * (dan menaikkan `jumlahJawaban` hanya pada kiriman pertama). Bila transaksi gagal, berkas yang belum dirujuk jawaban apa
 * pun dihapus lagi.
 */
import { FieldValue, Timestamp, getFirestore, type DocumentData, type Firestore } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { idDokumen, wajibMasuk } from "../../akses.js";
import { jalankanTransaksi } from "../kaskadeUid.js";
import { refPendaftar } from "../pendaftar/umum.js";
import { muatProgram, refProgram } from "../program/umum.js";
import {
  CALLABLE,
  KOLEKSI,
  periksaMasukan,
  type FormulirKabar,
  type KeluaranKabarJawab,
  type MasukanKabarAmbilBerkas,
  type MasukanKabarJawab,
} from "../skema.js";
import { muatProgramKabar, bacaBerkasIsian, refKabar } from "./admin.js";
import { hapusBerkasJawabanTerbaik, simpanBerkasJawaban } from "./berkas.js";
import {
  GALAT_BERKAS,
  GALAT_BUKAN_ANGGOTA,
  GALAT_BUKAN_SASARAN,
  GALAT_NAMA_BERKAS,
  GALAT_PROGRAM_DIHAPUS,
  anggotaDariPendaftar,
  dekodeBerkasJawaban,
  idJawaban,
  jalurBerkasJawaban,
  normalNamaBerkas,
  periksaTerbuka,
  putuskanIsian,
  sasaranCocok,
  sasaranDari,
  type BerkasSiap,
  type HasilIsian,
} from "./murni.js";

/** Formulir berubah di antara pembacaan awal dan transaksi (mis. admin baru saja menyunting). Aman diulang. */
const GALAT_FORMULIR_BERUBAH = "Formulir baru saja diubah. Kirim ulang jawabanmu.";

function masukanSah<T>(req: CallableRequest): T {
  const galat = periksaMasukan(CALLABLE.kelolaKabar, req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0] as string);
  return req.data as T;
}

/** Pendaftar diterima program ini (langkah 1), dari data pendaftar yang sudah dibaca. */
function wajibAnggota(pendaftar: DocumentData | undefined) {
  const anggota = anggotaDariPendaftar(pendaftar ?? null);
  if (anggota === null) throw new HttpsError("permission-denied", GALAT_BUKAN_ANGGOTA);
  return anggota;
}

/**
 * `jawab {programId, id, isian, berkas?}`: kirim atau ubah jawaban formulir selama masih terbuka. Kirim ulang tanpa berkas
 * mempertahankan berkas yang tersimpan. Keluaran `{dikirim, diperbaruiMs}`: `dikirim` true pada kiriman pertama.
 */
export async function jawab(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  const m = masukanSah<MasukanKabarJawab>(req);
  const db = getFirestore();
  await muatProgramKabar(db, m.programId);

  const refP = refProgram(db, m.programId);
  const refDaftar = refPendaftar(db, m.programId, uid);
  const refK = refKabar(db, m.programId, m.id);
  const refJ = refProgram(db, m.programId).collection(KOLEKSI.jawaban).doc(idJawaban(m.id, idDokumen(uid, "uid")));
  const [daftar, kabarSnap, jawabanSnap] = await Promise.all([refDaftar.get(), refK.get(), refJ.get()]);

  // (1) anggota, (2) kabar terbuka, (3) sasaran
  const anggota = wajibAnggota(daftar.data());
  const kabar = kabarSnap.exists ? (kabarSnap.data() ?? {}) : null;
  const tutup = periksaTerbuka(kabar, Date.now());
  if (tutup !== null) throw new HttpsError(tutup.kode, tutup.pesan);
  if (!sasaranCocok(sasaranDari(kabar?.sasaran), anggota)) throw new HttpsError("permission-denied", GALAT_BUKAN_SASARAN);
  const formulir = kabar?.formulir as FormulirKabar;

  // (4) berkas dan isian
  const byte = new Map<string, Buffer>();
  const siap: Record<string, BerkasSiap> = {};
  for (const [qid, b] of Object.entries(m.berkas ?? {})) {
    const nama = normalNamaBerkas(b.nama);
    if (nama === null) throw new HttpsError("invalid-argument", GALAT_NAMA_BERKAS);
    const d = dekodeBerkasJawaban(b.base64, b.tipe);
    if (d.galat !== null) throw new HttpsError("invalid-argument", GALAT_BERKAS);
    byte.set(qid, d.byte);
    siap[qid] = { tipe: d.tipe, nama, ukuran: d.byte.length };
  }
  const jalur = (qid: string) => jalurBerkasJawaban(m.programId, uid, m.id, qid);
  const isianLama = (snap: { exists: boolean; get(k: string): unknown }) =>
    snap.exists && typeof snap.get("isian") === "object" && snap.get("isian") !== null ? (snap.get("isian") as Record<string, unknown>) : null;
  const rencana = putuskanIsian(formulir, m.isian, siap, isianLama(jawabanSnap), jalur);
  if (rencana.galat !== null) throw new HttpsError(rencana.galat.kode, rencana.galat.pesan);

  for (const qid of rencana.tulis) {
    const s = siap[qid] as BerkasSiap;
    await simpanBerkasJawaban(jalur(qid), byte.get(qid) as Buffer, s.tipe, uid);
  }

  let hasil: { dikirim: boolean; diperbaruiMs: number; buang: string[] };
  try {
    hasil = await jalankanTransaksi(db, async (tx) => {
      const [p, d, j] = await Promise.all([tx.get(refP), tx.get(refDaftar), tx.get(refJ)]);
      // Program dibaca ulang: hapusProgram menandai `dihapus` SEBELUM menyapu prefix Storage, jadi kiriman yang lolos
      // sesudahnya ditolak di sini dan berkasnya dibuang (tidak ada berkas yatim setelah program hilang).
      if (!p.exists) throw new HttpsError("not-found", "Program tidak ditemukan.");
      if (p.get("status") === "dihapus") throw new HttpsError("failed-precondition", GALAT_PROGRAM_DIHAPUS);
      wajibAnggota(d.data());
      const r: HasilIsian = putuskanIsian(formulir, m.isian, siap, isianLama(j), jalur);
      if (r.galat !== null) throw new HttpsError(r.galat.kode, r.galat.pesan);
      if (JSON.stringify(r.tulis) !== JSON.stringify(rencana.tulis)) throw new HttpsError("aborted", GALAT_FORMULIR_BERUBAH);
      const sekarang = Timestamp.fromMillis(Date.now());
      if (!j.exists) {
        tx.create(refJ, { uid, kabarId: m.id, isian: r.isian, dikirim: sekarang, diperbarui: sekarang });
        // Penulisan buta (tanpa membaca kabar di dalam transaksi): banyak anggota bisa menjawab serentak tanpa saling
        // mengunci dokumen kabar. Kabar yang terhapus di sela-selanya membuat transaksi gagal (NOT_FOUND).
        tx.update(refK, { jumlahJawaban: FieldValue.increment(1) });
      } else {
        tx.update(refJ, { isian: r.isian, diperbarui: sekarang });
      }
      return { dikirim: !j.exists, diperbaruiMs: sekarang.toMillis(), buang: r.buang };
    });
  } catch (galat) {
    await bersihkanBerkasGagal(db, refJ.path, rencana.tulis, jalur);
    if (galat instanceof HttpsError) throw galat;
    if (bukanDitemukan(galat)) throw new HttpsError("not-found", "Kabar tidak ditemukan.");
    throw galat;
  }

  await hapusBerkasJawabanTerbaik(hasil.buang.map(jalur));
  const keluaran: KeluaranKabarJawab = { dikirim: hasil.dikirim, diperbaruiMs: hasil.diperbaruiMs };
  return keluaran;
}

/** NOT_FOUND gRPC (5): `update` pada dokumen kabar yang sudah dihapus. */
function bukanDitemukan(galat: unknown): boolean {
  const kode = typeof galat === "object" && galat !== null ? (galat as { code?: unknown }).code : undefined;
  return kode === 5 || kode === "not-found" || kode === "NOT_FOUND";
}

/**
 * Setelah transaksi gagal: hapus berkas yang baru ditulis bila jawaban tersimpan tidak merujuknya (kiriman pertama yang
 * gagal). Berkas yang dirujuk jawaban tersimpan dibiarkan (mis. kiriman ganda serentak yang lain sudah berhasil).
 */
async function bersihkanBerkasGagal(db: Firestore, jalurJawaban: string, tulis: readonly string[], jalur: (qid: string) => string): Promise<void> {
  if (tulis.length === 0) return;
  try {
    const snap = await db.doc(jalurJawaban).get();
    const isian = (snap.exists ? snap.get("isian") : null) as Record<string, { berkas?: unknown }> | null;
    const yatim = tulis.filter((qid) => !(isian && typeof isian[qid]?.berkas === "object" && isian[qid]?.berkas !== null));
    await hapusBerkasJawabanTerbaik(yatim.map(jalur));
  } catch {
    // Upaya terbaik: galat asli lebih penting; berkas yatim disapu kaskade per uid dan hapusProgram.
  }
}

/** `ambilBerkas {programId, id, qid}`: pemilik mengambil berkas jawabannya sendiri (`{tipe, base64, nama}`). */
export async function ambilBerkas(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  const m = masukanSah<MasukanKabarAmbilBerkas>(req);
  const db = getFirestore();
  await muatProgram(db, m.programId);
  return bacaBerkasIsian(db, m.programId, m.id, uid, m.qid);
}
