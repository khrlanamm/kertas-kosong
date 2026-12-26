/**
 * Aksi admin `kelolaKabar` (kontrak bagian 8.13, A-130): `simpan`, `terbit`, `tarik`, `hapus`, `hasil`,
 * `ambilBerkasJawaban`, dan `penerimaanSimpan` (pesan penerimaan, A-183). Setiap aksi memanggil `wajibAdmin` lebih dulu, lalu memeriksa masukan. `programId` null berarti
 * kabar umum `kabar/{id}` (hanya `simpan`, `terbit`, `tarik`, `hapus`).
 */
import {
  Timestamp,
  getFirestore,
  type DocumentData,
  type DocumentReference,
  type Firestore,
  type Query,
} from "firebase-admin/firestore";
import * as logger from "firebase-functions/logger";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { idDokumen, wajibAdmin, wajibMasuk } from "../../akses.js";
import { jalankanTransaksi } from "../kaskadeUid.js";
import { kelasDari, namaLengkap } from "../pendaftar/umum.js";
import { muatProgram, refProgram } from "../program/umum.js";
import {
  BATAS,
  CALLABLE,
  KOLEKSI,
  periksaMasukan,
  type KeluaranKabarBerkas,
  type KeluaranKabarHapus,
  type KeluaranKabarHasil,
  type KeluaranKabarPenerimaanSimpan,
  type KeluaranKabarSimpan,
  type KeluaranKabarStatus,
  type MasukanKabarAmbilBerkasJawaban,
  type MasukanKabarHasil,
  type MasukanKabarPenerimaanSimpan,
  type MasukanKabarRujuk,
  type MasukanKabarSimpan,
  type OrangHasilKabar,
  type StatusKabar,
} from "../skema.js";
import { bacaBerkasJawaban } from "./berkas.js";
import {
  GALAT_BELUM_TERBIT,
  GALAT_BERKAS_TIDAK_ADA,
  GALAT_BUKAN_FORMULIR,
  GALAT_HAPUS_DIJAWAB,
  GALAT_JAWABAN_TIDAK_ADA,
  GALAT_KABAR_TIDAK_ADA,
  GALAT_PENERIMAAN_LEWAT_PENDAFTARAN,
  GALAT_PROGRAM_DIHAPUS,
  anggotaDariPendaftar,
  idJawaban,
  idKabarPenerimaan,
  isianKeluaran,
  jalurBerkasSah,
  keluaranBerkas,
  msDari,
  peranPendaftar,
  rencanaPenerimaan,
  rencanaSimpan,
  sasaranCocok,
  simpanDitolakPenerimaan,
  sasaranDari,
  syaratBerlaku,
} from "./murni.js";

/** Admin dan masukan sah. */
export async function gerbangAdmin<T>(req: CallableRequest): Promise<{ db: Firestore; m: T }> {
  const uid = wajibMasuk(req);
  await wajibAdmin(uid);
  const galat = periksaMasukan(CALLABLE.kelolaKabar, req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0] as string);
  return { db: getFirestore(), m: req.data as T };
}

/** Program yang ada dan belum dihapus (`not-found` / `failed-precondition`). */
export async function muatProgramKabar(db: Firestore, programId: string): Promise<DocumentData> {
  const { data } = await muatProgram(db, programId);
  if (data.status === "dihapus") throw new HttpsError("failed-precondition", GALAT_PROGRAM_DIHAPUS);
  return data;
}

/** Kabar program `program/{pid}/kabar/{id}`, atau kabar umum `kabar/{id}` bila `programId` null. */
export function refKabar(db: Firestore, programId: string | null, id: string): DocumentReference<DocumentData> {
  const idSah = idDokumen(id, "id");
  return programId === null ? db.collection(KOLEKSI.kabar).doc(idSah) : refProgram(db, programId).collection(KOLEKSI.kabar).doc(idSah);
}

/** Jawaban satu kabar program (urutan bebas). */
export function kueriJawabanKabar(db: Firestore, programId: string, kabarId: string): Query<DocumentData> {
  return refProgram(db, programId).collection(KOLEKSI.jawaban).where("kabarId", "==", kabarId);
}

const stempel = (msWaktu: number) => Timestamp.fromMillis(msWaktu);

// ---------------------------------------------------------------------------------------------
// simpan
// ---------------------------------------------------------------------------------------------

/**
 * `simpan {programId|null, id, judul, isi, jenis, popup, mulaiMs, sampaiMs, sasaran, formulir}`: buat kabar baru berstatus
 * `draf` (id dari klien, kunci idempoten) atau ubah yang ada (status tidak berubah). Kunci perubahan setelah dijawab:
 * `rencanaSimpan`.
 */
export async function simpan(req: CallableRequest): Promise<unknown> {
  const { db, m } = await gerbangAdmin<MasukanKabarSimpan>(req);
  const program = m.programId === null ? null : await muatProgramKabar(db, m.programId);
  const ref = refKabar(db, m.programId, m.id);
  const dibuat = await jalankanTransaksi(db, async (tx): Promise<boolean> => {
    const snap = await tx.get(ref);
    const lama = snap.exists ? (snap.data() ?? {}) : null;
    // Pesan penerimaan (A-183) hanya lewat `penerimaanSimpan`, supaya bentuknya (popup, tanpa batas, satu peran) terjaga.
    if (simpanDitolakPenerimaan(m.id, lama)) throw new HttpsError("failed-precondition", GALAT_PENERIMAAN_LEWAT_PENDAFTARAN);
    const r = rencanaSimpan(m, program, lama);
    if (r.galat !== null) throw new HttpsError(r.galat.kode, r.galat.pesan);
    const sekarang = stempel(Date.now());
    const { mulaiMs, sampaiMs, ...isi } = r.isi;
    const data = { ...isi, mulai: stempel(mulaiMs), sampai: sampaiMs === null ? null : stempel(sampaiMs) };
    if (lama === null) {
      tx.create(ref, {
        ...data,
        status: "draf",
        sumber: "admin",
        rujukan: null,
        jumlahJawaban: 0,
        dibuat: sekarang,
        diperbarui: sekarang,
        terbitPada: null,
      });
      return true;
    }
    tx.update(ref, { ...data, diperbarui: sekarang });
    return false;
  });
  const keluaran: KeluaranKabarSimpan = { dibuat };
  return keluaran;
}

// ---------------------------------------------------------------------------------------------
// penerimaanSimpan (A-183)
// ---------------------------------------------------------------------------------------------

/**
 * `penerimaanSimpan {programId, peran, judul, isi, pertanyaan, labelKonfirmasi}`: buat (status `draf`) atau ubah pesan
 * penerimaan `program/{pid}/kabar/penerimaan-<peran>`. Selalu formulir berpopup tanpa batas selesai, bersasaran peran itu,
 * `sumber: "penerimaan"`. Terbit, tarik, hapus, dan hasil memakai aksi kabar biasa.
 */
export async function penerimaanSimpan(req: CallableRequest): Promise<unknown> {
  const { db, m } = await gerbangAdmin<MasukanKabarPenerimaanSimpan>(req);
  const program = await muatProgramKabar(db, m.programId);
  const id = idKabarPenerimaan(m.peran);
  const ref = refKabar(db, m.programId, id);
  const dibuat = await jalankanTransaksi(db, async (tx): Promise<boolean> => {
    const snap = await tx.get(ref);
    const lama = snap.exists ? (snap.data() ?? {}) : null;
    const nowMs = Date.now();
    const r = rencanaPenerimaan(m, program, lama, nowMs);
    if (r.galat !== null) throw new HttpsError(r.galat.kode, r.galat.pesan);
    const sekarang = stempel(nowMs);
    const { mulaiMs, sampaiMs, ...isi } = r.isi;
    const data = { ...isi, mulai: stempel(mulaiMs), sampai: sampaiMs === null ? null : stempel(sampaiMs) };
    if (lama === null) {
      tx.create(ref, { ...data, status: "draf", sumber: "penerimaan", rujukan: null, jumlahJawaban: 0, dibuat: sekarang, diperbarui: sekarang, terbitPada: null });
      return true;
    }
    tx.update(ref, { ...data, diperbarui: sekarang });
    return false;
  });
  const keluaran: KeluaranKabarPenerimaanSimpan = { id, dibuat };
  return keluaran;
}

// ---------------------------------------------------------------------------------------------
// terbit, tarik, hapus
// ---------------------------------------------------------------------------------------------

/** Kabar yang diubah status atau dihapus, dengan program (bila kabar program) yang belum dihapus. */
async function refKabarAdmin(db: Firestore, m: MasukanKabarRujuk): Promise<DocumentReference<DocumentData>> {
  if (m.programId !== null) await muatProgramKabar(db, m.programId);
  return refKabar(db, m.programId, m.id);
}

/**
 * `terbit {programId|null, id}`: draf atau ditarik menjadi terbit (terbit ulang boleh), `terbitPada` diisi waktu sekarang.
 * Kabar yang sudah terbit tidak berubah.
 */
export async function terbit(req: CallableRequest): Promise<unknown> {
  const { db, m } = await gerbangAdmin<MasukanKabarRujuk>(req);
  const ref = await refKabarAdmin(db, m);
  const status = await jalankanTransaksi(db, async (tx): Promise<StatusKabar> => {
    const snap = await tx.get(ref);
    if (!snap.exists) throw new HttpsError("not-found", GALAT_KABAR_TIDAK_ADA);
    if (snap.get("status") === "terbit") return "terbit";
    const sekarang = stempel(Date.now());
    tx.update(ref, { status: "terbit", terbitPada: sekarang, diperbarui: sekarang });
    return "terbit";
  });
  const keluaran: KeluaranKabarStatus = { status };
  return keluaran;
}

/** `tarik {programId|null, id}`: terbit menjadi ditarik (hilang dari anggota; jawaban tetap). Draf ditolak; ditarik tetap. */
export async function tarik(req: CallableRequest): Promise<unknown> {
  const { db, m } = await gerbangAdmin<MasukanKabarRujuk>(req);
  const ref = await refKabarAdmin(db, m);
  const status = await jalankanTransaksi(db, async (tx): Promise<StatusKabar> => {
    const snap = await tx.get(ref);
    if (!snap.exists) throw new HttpsError("not-found", GALAT_KABAR_TIDAK_ADA);
    const lama: unknown = snap.get("status");
    if (lama === "draf") throw new HttpsError("failed-precondition", GALAT_BELUM_TERBIT);
    if (lama === "ditarik") return "ditarik";
    tx.update(ref, { status: "ditarik", diperbarui: stempel(Date.now()) });
    return "ditarik";
  });
  const keluaran: KeluaranKabarStatus = { status };
  return keluaran;
}

/**
 * `hapus {programId|null, id}`: hapus kabar yang belum punya jawaban (draf, atau terbit/ditarik yang belum dijawab).
 * Keberadaan jawaban dibaca dari koleksi `jawaban` di dalam transaksi (bukan dari penghitung). Kabar yang tidak ada:
 * `{dihapus: false}`.
 */
export async function hapus(req: CallableRequest): Promise<unknown> {
  const { db, m } = await gerbangAdmin<MasukanKabarRujuk>(req);
  const ref = await refKabarAdmin(db, m);
  const dihapus = await jalankanTransaksi(db, async (tx): Promise<boolean> => {
    const snap = await tx.get(ref);
    if (!snap.exists) return false;
    if (m.programId !== null) {
      const ada = await tx.get(kueriJawabanKabar(db, m.programId, m.id).limit(1).select());
      if (!ada.empty) throw new HttpsError("failed-precondition", GALAT_HAPUS_DIJAWAB);
    }
    tx.delete(ref);
    return true;
  });
  const keluaran: KeluaranKabarHapus = { dihapus };
  return keluaran;
}

// ---------------------------------------------------------------------------------------------
// hasil
// ---------------------------------------------------------------------------------------------

function orang(uid: string, pendaftar: DocumentData | undefined): OrangHasilKabar {
  if (pendaftar === undefined) return { uid, nama: "", peran: null, kelas: null };
  const peran = peranPendaftar(pendaftar.peran);
  return { uid, nama: namaLengkap(pendaftar, ""), peran, kelas: peran === "peserta" ? kelasDari(pendaftar) : null };
}

const urutNama = (a: OrangHasilKabar, b: OrangHasilKabar) => a.nama.localeCompare(b.nama, "id") || (a.uid < b.uid ? -1 : a.uid > b.uid ? 1 : 0);

/**
 * `hasil {programId, id}`: jawaban satu formulir (paling banyak `BATAS.limitJawabanKabar`, urut waktu kirim) dengan nama
 * lengkap, peran, dan kelas dari data pendaftaran, serta anggota diterima yang menjadi sasaran tetapi belum menjawab (urut
 * nama; untuk survei sertifikat seminar hanya yang tercatat hadir, `syaratBerlaku`). `jumlahJawaban` = hitungan nyata; bila
 * penghitung di dokumen kabar berbeda (jawaban yang terhapus oleh kaskade tidak mengurangi penghitung), penghitung disamakan
 * di dalam transaksi.
 */
export async function hasil(req: CallableRequest): Promise<unknown> {
  const { db, m } = await gerbangAdmin<MasukanKabarHasil>(req);
  await muatProgramKabar(db, m.programId);
  const ref = refKabar(db, m.programId, m.id);
  const kabar = await ref.get();
  if (!kabar.exists) throw new HttpsError("not-found", GALAT_KABAR_TIDAK_ADA);
  if (kabar.get("jenis") !== "formulir") throw new HttpsError("failed-precondition", GALAT_BUKAN_FORMULIR);

  const batas = BATAS.limitJawabanKabar;
  const kueri = kueriJawabanKabar(db, m.programId, m.id);
  const koleksiPendaftar = refProgram(db, m.programId).collection(KOLEKSI.pendaftar);
  const [jawaban, hitungan, diterima] = await Promise.all([
    kueri.limit(batas + 1).get(),
    kueri.count().get(),
    koleksiPendaftar.where("status", "==", "diterima").limit(3 * BATAS.kuotaMaks + 1).get(),
  ]);
  const jumlah = hitungan.data().count;
  const terpotong = jawaban.size > batas || diterima.size > 3 * BATAS.kuotaMaks;

  const pendaftar = new Map<string, DocumentData>();
  for (const d of diterima.docs.slice(0, 3 * BATAS.kuotaMaks)) pendaftar.set(d.id, d.data());
  const dokJawaban = jawaban.docs.slice(0, batas);
  const tanpaNama = dokJawaban.map((d) => d.get("uid")).filter((u): u is string => typeof u === "string" && !pendaftar.has(u));
  for (let i = 0; i < tanpaNama.length; i += 100) {
    const potong = tanpaNama.slice(i, i + 100).map((u) => koleksiPendaftar.doc(idDokumen(u, "uid")));
    for (const s of await db.getAll(...potong)) if (s.exists) pendaftar.set(s.id, s.data() ?? {});
  }

  const sudah = new Set<string>();
  const daftarJawaban: KeluaranKabarHasil["jawaban"] = [];
  for (const d of dokJawaban) {
    const uid: unknown = d.get("uid");
    if (typeof uid !== "string" || sudah.has(uid)) continue;
    sudah.add(uid);
    daftarJawaban.push({
      ...orang(uid, pendaftar.get(uid)),
      isian: isianKeluaran(d.get("isian")),
      dikirimMs: msDari(d.get("dikirim")) ?? 0,
      diperbaruiMs: msDari(d.get("diperbarui")) ?? 0,
    });
  }
  daftarJawaban.sort((a, b) => a.dikirimMs - b.dikirimMs || (a.uid < b.uid ? -1 : a.uid > b.uid ? 1 : 0));

  const sasaran = sasaranDari(kabar.get("sasaran"));
  const belum: OrangHasilKabar[] = [];
  const isiKabar = kabar.data() ?? {};
  for (const d of diterima.docs.slice(0, 3 * BATAS.kuotaMaks)) {
    const anggota = anggotaDariPendaftar(d.data());
    if (anggota === null || sudah.has(d.id) || !sasaranCocok(sasaran, anggota) || !syaratBerlaku(isiKabar, d.data())) continue;
    belum.push(orang(d.id, d.data()));
  }
  belum.sort(urutNama);

  if (jumlah !== kabar.get("jumlahJawaban")) await samakanPenghitung(db, ref, kueri);

  const keluaran: KeluaranKabarHasil = { jumlahJawaban: jumlah, terpotong, jawaban: daftarJawaban, belum };
  return keluaran;
}

/** Samakan `jumlahJawaban` dengan hitungan nyata (dibaca ulang di dalam transaksi yang sama). */
async function samakanPenghitung(db: Firestore, ref: DocumentReference<DocumentData>, kueri: Query<DocumentData>): Promise<void> {
  await jalankanTransaksi(db, async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) return;
    const nyata = (await tx.get(kueri.count())).data().count;
    if (snap.get("jumlahJawaban") !== nyata) tx.update(ref, { jumlahJawaban: nyata });
  });
}

// ---------------------------------------------------------------------------------------------
// ambilBerkasJawaban
// ---------------------------------------------------------------------------------------------

/**
 * Berkas satu jawaban (`isian[qid].berkas`). Jalur dibaca dari dokumen (`berkas.path`: nama unik sejak A-138, atau nama tetap
 * lama) dan harus lolos `jalurBerkasSah` untuk program, uid, kabar, dan pertanyaan yang diminta; jalur lain dianggap berkas
 * tidak ada. Dipakai `ambilBerkasJawaban` (admin) dan `ambilBerkas` (pemilik).
 */
export async function bacaBerkasIsian(db: Firestore, programId: string, kabarId: string, uid: string, qid: string): Promise<KeluaranKabarBerkas> {
  const snap = await refProgram(db, programId).collection(KOLEKSI.jawaban).doc(idJawaban(kabarId, idDokumen(uid, "uid"))).get();
  if (!snap.exists) throw new HttpsError("not-found", GALAT_JAWABAN_TIDAK_ADA);
  const isian: unknown = snap.get("isian");
  const butir = typeof isian === "object" && isian !== null ? (isian as Record<string, unknown>)[qid] : undefined;
  const meta = typeof butir === "object" && butir !== null ? (butir as { berkas?: unknown }).berkas : undefined;
  if (typeof meta !== "object" || meta === null) throw new HttpsError("not-found", GALAT_BERKAS_TIDAK_ADA);
  const path: unknown = (meta as { path?: unknown }).path;
  if (!jalurBerkasSah(path, programId, uid, kabarId, qid)) {
    logger.warn("Jalur berkas jawaban tidak sah.", { programId, kabarId, qid });
    throw new HttpsError("not-found", GALAT_BERKAS_TIDAK_ADA);
  }
  const byte = await bacaBerkasJawaban(path);
  const nama: unknown = (meta as { nama?: unknown }).nama;
  const keluaran = byte === null ? null : keluaranBerkas(byte, typeof nama === "string" ? nama : "");
  if (keluaran === null) throw new HttpsError("not-found", GALAT_BERKAS_TIDAK_ADA);
  return keluaran;
}

/** `ambilBerkasJawaban {programId, id, uid, qid}`: admin mengambil berkas jawaban siapa pun (`{tipe, base64, nama}`). */
export async function ambilBerkasJawaban(req: CallableRequest): Promise<unknown> {
  const { db, m } = await gerbangAdmin<MasukanKabarAmbilBerkasJawaban>(req);
  await muatProgram(db, m.programId);
  return bacaBerkasIsian(db, m.programId, m.id, m.uid, m.qid);
}
