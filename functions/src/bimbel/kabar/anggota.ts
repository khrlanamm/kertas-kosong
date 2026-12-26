/**
 * Aksi anggota `kelolaKabar` (kontrak bagian 8.13, A-130): `jawab` dan `ambilBerkas`.
 *
 * Urutan pemeriksaan `jawab`: masukan; program ada dan belum dihapus; (1) pemanggil pendaftar diterima program ini; (2) kabar
 * terbit, berjenis formulir, dan `mulai <= sekarang < sampai`; (3) pemanggil termasuk sasaran (peran dan kelas dari
 * pendaftaran), dan untuk survei sertifikat seminar sudah tercatat hadir (`syaratBerlaku`, A-217); (4) isian sah terhadap
 * pertanyaan yang tampil (`putuskanIsian`) dan berkas sah (`dekodeBerkasJawaban`).
 * Berkas baru ditulis ke Storage SEBELUM transaksi dengan nama unik `{kabarId}_{qid}_{acak}` (A-138), jadi tidak pernah
 * menimpa berkas yang masih dirujuk. Transaksi membaca ulang program, pendaftaran, kabar (ditolak "Formulir baru saja diubah"
 * bila status, `diperbarui`, atau formulirnya berubah sejak pembacaan awal; A-139), dan jawaban, lalu menulis jawaban (dan
 * menaikkan `jumlahJawaban` hanya pada kiriman pertama). Berkas lama yang dilepas jawaban baru dihapus SETELAH transaksi
 * tersimpan; bila transaksi gagal, hanya berkas baru kiriman itu yang dihapus.
 */
import { randomBytes } from "node:crypto";
import { FieldValue, Timestamp, getFirestore, type DocumentData, type DocumentReference, type Firestore } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { idDokumen, wajibMasuk } from "../../akses.js";
import { jalankanTransaksi, type Bucket } from "../kaskadeUid.js";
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
  GALAT_BELUM_HADIR,
  GALAT_BERKAS,
  GALAT_BUKAN_ANGGOTA,
  GALAT_KABAR_TIDAK_ADA,
  GALAT_BUKAN_SASARAN,
  GALAT_NAMA_BERKAS,
  GALAT_PROGRAM_DIHAPUS,
  anggotaDariPendaftar,
  berkasLepas,
  dekodeBerkasJawaban,
  idJawaban,
  jalurBerkasJawaban,
  jalurBerkasSah,
  kabarBerubah,
  normalNamaBerkas,
  periksaTerbuka,
  putuskanIsian,
  sasaranCocok,
  sasaranDari,
  syaratBerlaku,
  type BerkasSiap,
  type HasilIsian,
} from "./murni.js";

/** Kabar berubah di antara pembacaan awal dan transaksi (mis. admin baru saja menyunting atau menarik). Aman diulang. */
export const GALAT_FORMULIR_BERUBAH = "Formulir baru saja diubah. Kirim ulang jawabanmu.";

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
  return jawabSebagai(getFirestore(), uid, m);
}

/** Pilihan `jawabSebagai` untuk tes emulator yang memanggilnya langsung; pengendali callable tidak memakainya. */
export interface OpsiJawab {
  /** Bucket Storage (bawaan: bucket aplikasi bawaan). */
  bucket?: Bucket;
  /** Dipanggil setelah berkas baru tertulis dan sebelum transaksi, mis. untuk mengubah kabar atau program di sela-selanya. */
  sebelumTransaksi?: () => Promise<void>;
}

/** Token acak nama berkas baru (`RE_ACAK_BERKAS`). */
const tokenAcak = (): string => randomBytes(10).toString("hex");

/** Inti `jawab` untuk pemanggil `uid` dengan masukan yang sudah lolos skema. */
export async function jawabSebagai(db: Firestore, uid: string, m: MasukanKabarJawab, opsi: OpsiJawab = {}): Promise<KeluaranKabarJawab> {
  await muatProgramKabar(db, m.programId);

  const refP = refProgram(db, m.programId);
  const refDaftar = refPendaftar(db, m.programId, uid);
  const refK = refKabar(db, m.programId, m.id);
  const refJ = refProgram(db, m.programId).collection(KOLEKSI.jawaban).doc(idJawaban(m.id, idDokumen(uid, "uid")));
  const [daftar, kabarSnap, jawabanSnap] = await Promise.all([refDaftar.get(), refK.get(), refJ.get()]);

  // (1) anggota, (2) kabar terbuka, (3) sasaran, termasuk catatan hadir untuk survei sertifikat seminar
  const anggota = wajibAnggota(daftar.data());
  const kabar = kabarSnap.exists ? (kabarSnap.data() ?? {}) : null;
  const tutup = periksaTerbuka(kabar, Date.now());
  if (tutup !== null) throw new HttpsError(tutup.kode, tutup.pesan);
  if (!sasaranCocok(sasaranDari(kabar?.sasaran), anggota)) throw new HttpsError("permission-denied", GALAT_BUKAN_SASARAN);
  const kabarAwal = kabar as Record<string, unknown>;
  if (!syaratBerlaku(kabarAwal, daftar.data())) throw new HttpsError("permission-denied", GALAT_BELUM_HADIR);
  const formulir = kabarAwal.formulir as FormulirKabar;

  // (4) berkas dan isian. Tiap berkas baru mendapat nama unik (A-138), jadi unggahan tidak pernah menimpa berkas yang masih
  // dirujuk jawaban tersimpan.
  const byte = new Map<string, Buffer>();
  const siap: Record<string, BerkasSiap> = {};
  const jalurBaru = new Map<string, string>();
  for (const [qid, b] of Object.entries(m.berkas ?? {})) {
    const nama = normalNamaBerkas(b.nama);
    if (nama === null) throw new HttpsError("invalid-argument", GALAT_NAMA_BERKAS);
    const d = dekodeBerkasJawaban(b.base64, b.tipe);
    if (d.galat !== null) throw new HttpsError("invalid-argument", GALAT_BERKAS);
    byte.set(qid, d.byte);
    siap[qid] = { tipe: d.tipe, nama, ukuran: d.byte.length };
    jalurBaru.set(qid, jalurBerkasJawaban(m.programId, uid, m.id, qid, tokenAcak()));
  }
  const jalur = (qid: string) => jalurBaru.get(qid) as string;
  const sah = (qid: string, path: string) => jalurBerkasSah(path, m.programId, uid, m.id, qid);
  const isianLama = (snap: { exists: boolean; get(k: string): unknown }) =>
    snap.exists && typeof snap.get("isian") === "object" && snap.get("isian") !== null ? (snap.get("isian") as Record<string, unknown>) : null;
  const rencana = putuskanIsian(formulir, m.isian, siap, isianLama(jawabanSnap), jalur);
  if (rencana.galat !== null) throw new HttpsError(rencana.galat.kode, rencana.galat.pesan);

  const ditulis: string[] = [];
  let hasil: { dikirim: boolean; diperbaruiMs: number; lepas: string[] };
  try {
    for (const qid of rencana.tulis) {
      const s = siap[qid] as BerkasSiap;
      ditulis.push(jalur(qid));
      await simpanBerkasJawaban(jalur(qid), byte.get(qid) as Buffer, s.tipe, uid, opsi.bucket);
    }
    await opsi.sebelumTransaksi?.();
    hasil = await jalankanTransaksi(db, async (tx) => {
      const [p, d, k, j] = await Promise.all([tx.get(refP), tx.get(refDaftar), tx.get(refK), tx.get(refJ)]);
      // Program dibaca ulang: hapusProgram menandai `dihapus` SEBELUM menyapu prefix Storage, jadi kiriman yang lolos
      // sesudahnya ditolak di sini dan berkasnya dibuang (tidak ada berkas yatim setelah program hilang).
      if (!p.exists) throw new HttpsError("not-found", "Program tidak ditemukan.");
      if (p.get("status") === "dihapus") throw new HttpsError("failed-precondition", GALAT_PROGRAM_DIHAPUS);
      wajibAnggota(d.data());
      // Kabar dibaca ulang (A-139): formulir yang dipakai memeriksa isian harus formulir yang berlaku saat jawaban tersimpan.
      // Dokumen kabar sudah ditulis transaksi ini pada kiriman pertama (penghitung), jadi pembacaan ini tidak menambah titik
      // panas baru.
      if (!k.exists) throw new HttpsError("not-found", GALAT_KABAR_TIDAK_ADA);
      const kini = k.data() ?? {};
      if (kabarBerubah(kabarAwal, kini)) throw new HttpsError("aborted", GALAT_FORMULIR_BERUBAH);
      const tutupKini = periksaTerbuka(kini, Date.now());
      if (tutupKini !== null) throw new HttpsError(tutupKini.kode, tutupKini.pesan);
      const lama = isianLama(j);
      const r: HasilIsian = putuskanIsian(formulir, m.isian, siap, lama, jalur);
      if (r.galat !== null) throw new HttpsError(r.galat.kode, r.galat.pesan);
      const sekarang = Timestamp.fromMillis(Date.now());
      if (!j.exists) {
        tx.create(refJ, { uid, kabarId: m.id, isian: r.isian, dikirim: sekarang, diperbarui: sekarang });
        tx.update(refK, { jumlahJawaban: FieldValue.increment(1) });
      } else {
        tx.update(refJ, { isian: r.isian, diperbarui: sekarang });
      }
      return { dikirim: !j.exists, diperbaruiMs: sekarang.toMillis(), lepas: berkasLepas(lama, r.isian, sah) };
    });
  } catch (galat) {
    await bersihkanBerkasGagal(refJ, ditulis, opsi.bucket);
    if (galat instanceof HttpsError) throw galat;
    if (bukanDitemukan(galat)) throw new HttpsError("not-found", GALAT_KABAR_TIDAK_ADA);
    throw galat;
  }

  // Berkas lama (diganti atau pertanyaannya kini tersembunyi) baru dihapus setelah jawaban yang melepasnya tersimpan.
  await hapusBerkasJawabanTerbaik(hasil.lepas, opsi.bucket);
  const keluaran: KeluaranKabarJawab = { dikirim: hasil.dikirim, diperbaruiMs: hasil.diperbaruiMs };
  return keluaran;
}

/** NOT_FOUND gRPC (5): `update` pada dokumen kabar yang sudah dihapus. */
function bukanDitemukan(galat: unknown): boolean {
  const kode = typeof galat === "object" && galat !== null ? (galat as { code?: unknown }).code : undefined;
  return kode === 5 || kode === "not-found" || kode === "NOT_FOUND";
}

/**
 * Setelah unggahan atau transaksi gagal: hapus HANYA berkas baru kiriman ini (nama unik) yang tidak dirujuk jawaban tersimpan.
 * Berkas lama tidak pernah tersentuh, jadi jawaban yang tersimpan tetap menunjuk berkas yang ada. Berkas baru yang ternyata
 * dirujuk (transaksi tersimpan walau klien menerima galat) dibiarkan.
 */
async function bersihkanBerkasGagal(refJ: DocumentReference, baru: readonly string[], bucket?: Bucket): Promise<void> {
  if (baru.length === 0) return;
  try {
    const snap = await refJ.get();
    const isian: unknown = snap.exists ? snap.get("isian") : null;
    const dirujuk = new Set<string>();
    if (typeof isian === "object" && isian !== null) {
      for (const x of Object.values(isian as Record<string, { berkas?: { path?: unknown } }>)) {
        if (typeof x?.berkas?.path === "string") dirujuk.add(x.berkas.path);
      }
    }
    await hapusBerkasJawabanTerbaik(
      baru.filter((p) => !dirujuk.has(p)),
      bucket,
    );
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
