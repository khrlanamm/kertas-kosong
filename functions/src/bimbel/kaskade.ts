// Kaskade tingkat PROGRAM: pratinjau dan penghapusan program beserta isinya (kontrak bagian 4.15, 8.3 `pratinjauHapus`,
// 8.4 `hapusProgram`, 8.10, 12; amandemen A-09, A-31, A-56, A-154: sertifikat program `uji` ikut terhapus, sertifikat program
// asli tetap). Kaskade per-uid (registri `KOLEKSI_DATA_PER_UID`) ada di berkas
// lain; berkas ini tidak menyentuhnya.
//
// Modul BERAT (Storage, penghapusan massal): diimpor malas di dalam pengendali (`await import("../kaskade.js")`), bukan
// di tingkat atas, supaya fungsi panas seperti `kelolaProgram` tidak membayar biayanya saat cold start.
//
// Prinsip:
// - Semua langkah IDEMPOTEN dan boleh diulang dari awal: panggilan ulang `hapusProgram` melanjutkan pekerjaan yang terputus.
// - Dokumen induk dihapus PALING AKHIR (setelah seluruh subpohonnya), jadi "dokumen hilang" berarti "isinya sudah hilang".
//   `recursiveDelete(dokumen)` bawaan SDK menghapus akar walau ada anak yang gagal, jadi pohon dihapus per subkoleksi lalu
//   dokumennya sendiri (`hapusPohon`).
// - Penulisan massal berhalaman (<= 400 per transaksi atau batch; batas Firestore 500) dan memakai query satu kolom yang
//   terindeks otomatis (tanpa indeks komposit dan tanpa collection-group).
import { FieldValue, type DocumentData, type DocumentReference, type Firestore, type Transaction } from "firebase-admin/firestore";
import { getStorage } from "firebase-admin/storage";
import { HttpsError } from "firebase-functions/v2/https";
import { bungkusTransaksi } from "../akses.js";
import { muatProgram, ms } from "./program/umum.js";
import {
  idDokumenAman,
  KOLEKSI,
  type KeluaranHapusProgram,
  type KeluaranProgramPratinjauHapus,
} from "./skema.js";

// ---------------------------------------------------------------------------------------------
// Pesan dan konstanta
// ---------------------------------------------------------------------------------------------

export const GALAT_KONFIRMASI = "Ketik judul program dengan benar untuk menghapus.";
export const GALAT_BELUM_LAYAK =
  "Program ini belum bisa dihapus. Yang bisa dihapus: program uji, draf tanpa pendaftar, atau program selesai yang datanya sudah dihapus.";
export const GALAT_TRYOUT_ASING = "Tryout tidak terkait program ini.";
export const GALAT_HAPUS_TERHENTI = "Penghapusan program belum selesai. Jalankan lagi untuk melanjutkan.";

/** Ukuran halaman penulisan massal. Di bawah batas 500 penulisan per transaksi atau batch. */
const HALAMAN_TULIS = 400;
/** Pengaman putaran halaman: 1000 halaman jauh melampaui program mana pun (kuota <= 300 per peran). */
const HALAMAN_MAKS = 1000;
const HALAMAN_STORAGE = 500;
const HALAMAN_HITUNG_STORAGE = 1000;
/** Jumlah hapus berkas atau dokumen yang berjalan serentak. */
const PARALEL = 10;
/** Batas daftar tryout pada pratinjau (sama dengan batas larik keluaran di `skema.ts`). */
const TRYOUT_PRATINJAU_MAKS = 1000;

// ---------------------------------------------------------------------------------------------
// Pembantu murni
// ---------------------------------------------------------------------------------------------

/** Awalan Storage yang boleh dihapus: kategori, id dokumen aman, dan garis miring penutup (bukan `foto/` atau `foto//`). */
const POLA_AWALAN_STORAGE = /^(foto|materi|soal|jawaban)\/[A-Za-z0-9][A-Za-z0-9_-]{0,127}\/$/;

export function awalanStorageSah(awalan: unknown): awalan is string {
  return typeof awalan === "string" && POLA_AWALAN_STORAGE.test(awalan);
}

function wajibAwalanSah(awalan: string): void {
  if (!awalanStorageSah(awalan)) throw new Error(`Awalan Storage tidak sah: ${JSON.stringify(awalan)}.`);
}

/**
 * Awalan Storage milik program: [foto formal, materi, berkas jawaban formulir kabar (A-130)]. Garis miring penutup mencegah
 * `prog1` ikut menghapus `prog10`.
 */
export function awalanStorageProgram(programId: string): [foto: string, materi: string, jawaban: string] {
  if (!idDokumenAman(programId)) throw new Error("Id program tidak valid.");
  return [`foto/${programId}/`, `materi/${programId}/`, `jawaban/${programId}/`];
}

/** Awalan Storage gambar soal satu tryout. */
export function awalanStorageUjian(ujianId: string): string {
  if (!idDokumenAman(ujianId)) throw new Error("Id tryout tidak valid.");
  return `soal/${ujianId}/`;
}

/** Bagian dokumen program yang menentukan kelayakan hapus. */
export interface BerkasProgramHapus {
  uji?: unknown;
  dataDihapus?: unknown;
  status?: unknown;
  jumlahPendaftar?: unknown;
  jumlahTentor?: unknown;
  jumlahFasilitator?: unknown;
}

/** Isi program yang butuh bacaan database: ada dokumen pendaftar, ada dokumen keanggotaan ber-`programId` program ini. */
export interface IsiProgramHapus {
  adaPendaftar: boolean;
  adaKeanggotaan: boolean;
}

/** Penghitung yang hilang atau null dibaca 0; apa pun selain 0 (angka lain, teks, NaN) dianggap berisi. */
const penghitungNol = (v: unknown): boolean => v === undefined || v === null || v === 0;

const semuaPenghitungNol = (p: BerkasProgramHapus): boolean =>
  penghitungNol(p.jumlahPendaftar) && penghitungNol(p.jumlahTentor) && penghitungNol(p.jumlahFasilitator);

/**
 * Kelayakan hapus (kontrak 8.4, A-31 dan amandemen draf kosong): program `uji`; ATAU `dataDihapus` terisi dan status `selesai`
 * atau `dihapus`; ATAU program yang masih KOSONG (status `draf`, mis. hasil salin yang keliru): ketiga penghitung 0 dan tidak ada
 * dokumen pendaftar maupun keanggotaan ber-program ini. Status `dihapus` tetap layak supaya panggilan ulang bisa melanjutkan
 * kaskade yang terputus: untuk penghapusan draf kosong, syarat "kosong" yang sama berlaku bagi status `dihapus`.
 *
 * `isi` hanya bisa diketahui dari database. Tanpa keterangan, program dianggap berisi (condong menolak).
 */
export function layakDihapus(program: BerkasProgramHapus, isi: IsiProgramHapus = { adaPendaftar: true, adaKeanggotaan: true }): boolean {
  if (program.uji === true) return true;
  const dataDihapusTerisi = program.dataDihapus !== undefined && program.dataDihapus !== null;
  if (dataDihapusTerisi && (program.status === "selesai" || program.status === "dihapus")) return true;
  const drafAtauMelanjutkan = program.status === "draf" || program.status === "dihapus";
  return drafAtauMelanjutkan && semuaPenghitungNol(program) && !isi.adaPendaftar && !isi.adaKeanggotaan;
}

/**
 * Kelayakan program ini masih bergantung pada isi database: belum layak menurut dokumennya sendiri, berstatus `draf` atau
 * `dihapus`, dan penghitungnya nol. Selain itu pembacaan isi tidak mengubah jawaban, jadi tidak perlu dilakukan.
 */
export function perluBacaIsi(program: BerkasProgramHapus): boolean {
  return !layakDihapus(program) && (program.status === "draf" || program.status === "dihapus") && semuaPenghitungNol(program);
}

/**
 * Baca isi program (paling banyak satu dokumen pendaftar dan satu dokumen keanggotaan, `limit(1)`): di dalam transaksi bila
 * `tx` diberikan, selain itu bacaan biasa.
 */
export async function bacaIsiProgram(ref: DocumentReference<DocumentData>, tx?: Transaction): Promise<IsiProgramHapus> {
  const pendaftar = ref.collection(KOLEKSI.pendaftar).limit(1);
  const keanggotaan = ref.firestore.collection(KOLEKSI.keanggotaan).where("programId", "==", ref.id).limit(1);
  const [p, a] = tx === undefined ? await Promise.all([pendaftar.get(), keanggotaan.get()]) : await Promise.all([tx.get(pendaftar), tx.get(keanggotaan)]);
  return { adaPendaftar: !p.empty, adaKeanggotaan: !a.empty };
}

/** Konfirmasi harus SAMA PERSIS dengan judul program (tanpa pangkas spasi dan tanpa beda huruf besar-kecil). */
export function konfirmasiCocok(konfirmasi: unknown, judul: unknown): boolean {
  return typeof konfirmasi === "string" && typeof judul === "string" && judul.length > 0 && konfirmasi === judul;
}

/** Periksa program terhadap konfirmasi dan kelayakan. Konfirmasi lebih dulu, lalu kelayakan (urutan kontrak). */
export function periksaProgramHapus(program: DocumentData, konfirmasi: unknown, isi?: IsiProgramHapus): void {
  if (!konfirmasiCocok(konfirmasi, program.judul)) throw new HttpsError("invalid-argument", GALAT_KONFIRMASI);
  if (!layakDihapus(program, isi)) throw new HttpsError("failed-precondition", GALAT_BELUM_LAYAK);
}

export type NasibButirBank = "hapus" | "lepas";

/**
 * Nasib satu butir `bank_soal` milik program yang dihapus (kontrak 8.4): `draf` dan `perlu_revisi` dihapus; `diajukan` dan
 * `disetujui` dipertahankan dengan `programId` dikosongkan. Butir yang tercatat `dipakaiDi` (dipakai tryout) dan status yang
 * tidak dikenal juga dipertahankan: yang tidak jelas tidak dihapus.
 */
export function nasibButirBank(butir: { status?: unknown; dipakaiDi?: unknown }): NasibButirBank {
  if (Array.isArray(butir.dipakaiDi) && butir.dipakaiDi.length > 0) return "lepas";
  return butir.status === "draf" || butir.status === "perlu_revisi" ? "hapus" : "lepas";
}

export interface RencanaUjian {
  /** Tryout yang merujuk program DAN ada di `hapusUjianIds`: dihapus beserta isinya. */
  hapus: string[];
  /** Tryout yang merujuk program tetapi tidak diminta dihapus: `programId` dikosongkan. */
  lepas: string[];
  /** Id yang diminta dihapus tetapi tidak merujuk program ini (tidak boleh disentuh). */
  asing: string[];
}

/** Bagi tryout yang merujuk program menjadi yang dihapus dan yang dilepas. Hasil terurut supaya keluaran deterministik. */
export function rencanakanUjian(merujuk: readonly string[], hapusUjianIds: readonly string[]): RencanaUjian {
  const diminta = new Set(hapusUjianIds);
  const ada = new Set(merujuk);
  return {
    hapus: merujuk.filter((id) => diminta.has(id)).sort(),
    lepas: merujuk.filter((id) => !diminta.has(id)).sort(),
    asing: hapusUjianIds.filter((id) => !ada.has(id)),
  };
}

/**
 * Kolom yang ditulis ke tryout yang dilepas dari programnya (A-210). Tryout terbit tanpa program terbuka untuk semua akun, jadi
 * yang belum ditutup kembali menjadi draf; admin menerbitkannya lagi sesudah memilih program lain. Waktu tutup yang tidak
 * terbaca dianggap belum lewat.
 */
export function perubahanLepasUjian(ujian: DocumentData | undefined, sekarangMs: number): { programId: null; status?: "draf" } {
  const tutup = ms(ujian?.tutup);
  const masihTerbuka = ujian?.status === "terbit" && (tutup === null || tutup > sekarangMs);
  return masihTerbuka ? { programId: null, status: "draf" } : { programId: null };
}

/** Jumlah soal dari `ujian.jumlahSoal` (peta subtes ke bilangan): jumlah nilainya; null bila bukan peta. */
export function jumlahSoalDariPeta(peta: unknown): number | null {
  if (typeof peta !== "object" || peta === null || Array.isArray(peta)) return null;
  let total = 0;
  for (const nilai of Object.values(peta)) {
    if (typeof nilai === "number" && Number.isFinite(nilai) && nilai > 0) total += Math.trunc(nilai);
  }
  return total;
}

/** Potong daftar menjadi kelompok berukuran paling banyak `ukuran`. */
export function potong<T>(daftar: readonly T[], ukuran: number): T[][] {
  if (!Number.isInteger(ukuran) || ukuran < 1) throw new RangeError("Ukuran potongan harus bilangan bulat positif.");
  const hasil: T[][] = [];
  for (let i = 0; i < daftar.length; i += ukuran) hasil.push(daftar.slice(i, i + ukuran));
  return hasil;
}

/** Jalankan `kerja` untuk tiap unsur dengan paling banyak `batas` yang berjalan serentak. Galat pertama dilempar. */
export async function jalankanParalel<T>(
  daftar: readonly T[],
  batas: number,
  kerja: (unsur: T) => Promise<unknown>,
): Promise<void> {
  let berikut = 0;
  let gagal = false;
  let sebab: unknown;
  const pekerja = Array.from({ length: Math.min(Math.max(1, batas), daftar.length) }, async () => {
    while (!gagal) {
      const i = berikut++;
      if (i >= daftar.length) return;
      try {
        await kerja(daftar[i] as T);
      } catch (e) {
        if (!gagal) {
          gagal = true;
          sebab = e;
        }
        return;
      }
    }
  });
  await Promise.all(pekerja);
  if (gagal) throw sebab;
}

// ---------------------------------------------------------------------------------------------
// Storage
// ---------------------------------------------------------------------------------------------

/** Bagian berkas Cloud Storage yang dipakai (supaya bisa diuji dengan bucket palsu). */
export interface BerkasStorage {
  readonly name: string;
  delete(opsi?: { ignoreNotFound?: boolean }): Promise<unknown>;
}

export interface OpsiDaftarBerkas {
  prefix: string;
  maxResults: number;
  autoPaginate: false;
  pageToken?: string;
}

/** Bagian `Bucket` Cloud Storage yang dipakai kaskade. `Bucket` Admin SDK memenuhinya apa adanya. */
export interface BucketStorage {
  getFiles(opsi: OpsiDaftarBerkas): Promise<readonly [BerkasStorage[], { pageToken?: string } | null | undefined, unknown?]>;
}

/** Bucket bawaan proyek (nama dari konfigurasi aplikasi; di emulator `{proyek}.appspot.com`). */
export function bucketBawaan(): BucketStorage {
  return getStorage().bucket();
}

/**
 * Hapus SEMUA berkas berawalan `awalan` (harus berbentuk `foto|materi|soal/{id}/`). Daftar-hapus-ulang sampai kosong, jadi
 * tidak bergantung pada token halaman; berkas yang sudah hilang dilewati. Mengembalikan jumlah berkas yang dihapus.
 */
export async function hapusStoragePrefix(bucket: BucketStorage, awalan: string): Promise<number> {
  wajibAwalanSah(awalan);
  let terhapus = 0;
  for (let putaran = 0; putaran < HALAMAN_MAKS; putaran++) {
    const [berkas] = await bucket.getFiles({ prefix: awalan, maxResults: HALAMAN_STORAGE, autoPaginate: false });
    if (berkas.length === 0) return terhapus;
    await jalankanParalel(berkas, PARALEL, (b) => b.delete({ ignoreNotFound: true }));
    terhapus += berkas.length;
  }
  throw new Error(`Penghapusan berkas ${awalan} tidak selesai.`);
}

/** Hitung berkas berawalan `awalan` (berhalaman). */
export async function hitungBerkasStorage(bucket: BucketStorage, awalan: string): Promise<number> {
  wajibAwalanSah(awalan);
  let jumlah = 0;
  let token: string | undefined;
  for (let putaran = 0; putaran < HALAMAN_MAKS; putaran++) {
    const opsi: OpsiDaftarBerkas = { prefix: awalan, maxResults: HALAMAN_HITUNG_STORAGE, autoPaginate: false };
    if (token !== undefined) opsi.pageToken = token;
    const [berkas, berikut] = await bucket.getFiles(opsi);
    jumlah += berkas.length;
    token = berikut?.pageToken;
    if (token === undefined || token === "") return jumlah;
  }
  throw new Error(`Penghitungan berkas ${awalan} tidak selesai.`);
}

// ---------------------------------------------------------------------------------------------
// Firestore
// ---------------------------------------------------------------------------------------------

/**
 * Hapus seluruh subpohon dokumen (subkoleksi bertingkat, termasuk dokumen yang induknya sudah tidak ada) lalu dokumen itu
 * sendiri, DENGAN URUTAN ITU. Bila ada anak yang gagal, galat dilempar dan dokumen tetap ada sehingga bisa dilanjutkan.
 */
export async function hapusPohon(db: Firestore, ref: DocumentReference<DocumentData>): Promise<void> {
  for (const koleksi of await ref.listCollections()) {
    await db.recursiveDelete(koleksi);
  }
  await ref.delete();
}

/**
 * Hapus dokumen `keanggotaan` ber-`programId` ini (invarian 2.3: hanya yang menunjuk program ini). Tiap halaman satu
 * transaksi yang membaca query-nya sekaligus, jadi dokumen yang dalam sela itu dialihkan ke program lain tidak terhapus.
 * Mengembalikan uid yang dihapus.
 */
export async function hapusKeanggotaanProgram(db: Firestore, programId: string): Promise<string[]> {
  const uid: string[] = [];
  for (let halaman = 0; halaman < HALAMAN_MAKS; halaman++) {
    const terhapus = await bungkusTransaksi(() =>
      db.runTransaction(async (tx) => {
        const snap = await tx.get(db.collection(KOLEKSI.keanggotaan).where("programId", "==", programId).limit(HALAMAN_TULIS));
        for (const d of snap.docs) tx.delete(d.ref);
        return snap.docs.map((d) => d.id);
      }),
    );
    if (terhapus.length === 0) return uid;
    uid.push(...terhapus);
  }
  throw new Error("Penghapusan keanggotaan program tidak selesai.");
}

/**
 * Periksa `hapusUjianIds` TANPA mengubah apa pun: tiap id harus tryout yang merujuk program ini (`ujian.programId`).
 * Id yang tidak ada ditolak, kecuali `izinkanHilang` (melanjutkan kaskade yang terputus: tryout yang sudah terhapus pada
 * putaran sebelumnya tidak boleh menggagalkan putaran berikutnya).
 */
export async function periksaUjianTerkait(
  db: Firestore,
  programId: string,
  hapusUjianIds: readonly string[],
  opsi: { izinkanHilang: boolean },
): Promise<void> {
  if (hapusUjianIds.length === 0) return;
  for (const id of hapusUjianIds) {
    if (!idDokumenAman(id)) throw new HttpsError("invalid-argument", "Parameter hapusUjianIds tidak valid.");
  }
  const snaps = await db.getAll(...hapusUjianIds.map((id) => db.collection(KOLEKSI.ujian).doc(id)));
  for (const s of snaps) {
    const terkait = s.exists && s.get("programId") === programId;
    const sudahHilang = !s.exists && opsi.izinkanHilang;
    if (!terkait && !sudahHilang) throw new HttpsError("invalid-argument", GALAT_TRYOUT_ASING);
  }
}

/**
 * Hapus satu tryout beserta isinya: `sesi` dan `pengerjaan` peserta, gambar `soal/{ujianId}/`, lalu `soal`, `stimulus`, dan
 * dokumen `ujian` sendiri (paling akhir).
 */
export async function hapusUjianLengkap(db: Firestore, bucket: BucketStorage, ujianId: string): Promise<void> {
  const sesi = await db.collection("sesi").where("ujianId", "==", ujianId).get();
  await jalankanParalel(sesi.docs, PARALEL, (d) => hapusPohon(db, d.ref));
  await hapusStoragePrefix(bucket, awalanStorageUjian(ujianId));
  await hapusPohon(db, db.collection(KOLEKSI.ujian).doc(ujianId));
}

export interface HasilUjian {
  dilepas: string[];
  dihapus: string[];
}

/**
 * Tryout yang merujuk program (kontrak 8.4): yang id-nya ada di `hapusUjianIds` dihapus beserta isinya, sisanya dilepas
 * (`ujian.programId` menjadi null, sama dengan bentuk yang ditulis layar pengaturan tryout; lihat `perubahanLepasUjian`). Ulangi
 * sampai tidak ada lagi tryout yang merujuk program. Id yang tidak merujuk program ini dilewati (pemeriksaan ada di
 * `periksaUjianTerkait`).
 */
export async function lepasAtauHapusUjian(
  db: Firestore,
  bucket: BucketStorage,
  programId: string,
  hapusUjianIds: readonly string[],
): Promise<HasilUjian> {
  const dilepas: string[] = [];
  const dihapus: string[] = [];
  for (let halaman = 0; halaman < HALAMAN_MAKS; halaman++) {
    const snap = await db.collection(KOLEKSI.ujian).where("programId", "==", programId).limit(HALAMAN_TULIS).get();
    if (snap.empty) break;
    const sekarangMs = Date.now();
    const isi = new Map(snap.docs.map((d) => [d.id, d.data()]));
    const rencana = rencanakanUjian(
      snap.docs.map((d) => d.id),
      hapusUjianIds,
    );
    for (const kelompok of potong(rencana.lepas, HALAMAN_TULIS)) {
      const batch = db.batch();
      for (const id of kelompok) {
        batch.update(db.collection(KOLEKSI.ujian).doc(id), { ...perubahanLepasUjian(isi.get(id), sekarangMs), diperbarui: FieldValue.serverTimestamp() });
      }
      await batch.commit();
    }
    for (const id of rencana.hapus) await hapusUjianLengkap(db, bucket, id);
    dilepas.push(...rencana.lepas);
    dihapus.push(...rencana.hapus);
  }
  return { dilepas: dilepas.sort(), dihapus: dihapus.sort() };
}

export interface HasilBankSoal {
  dihapus: number;
  dilepas: number;
}

/**
 * Butir `bank_soal` ber-`programId` ini (kontrak 8.4): hapus yang `draf` atau `perlu_revisi`, lepaskan sisanya
 * (`programId` null). Tiap halaman satu transaksi; butir yang diproses tidak lagi cocok dengan query sehingga putaran berhenti.
 * Entri `dipakaiDi` pada butir yang dipertahankan dibiarkan apa adanya, juga bila tryout-nya ikut dihapus (hanya petunjuk
 * tampilan; keadaan "sudah disalin" ditentukan dari dokumen target, kontrak 8.8).
 */
export async function urusBankSoalProgram(db: Firestore, programId: string): Promise<HasilBankSoal> {
  let dihapus = 0;
  let dilepas = 0;
  for (let halaman = 0; halaman < HALAMAN_MAKS; halaman++) {
    const hasil = await bungkusTransaksi(() =>
      db.runTransaction(async (tx) => {
        const snap = await tx.get(db.collection(KOLEKSI.bankSoal).where("programId", "==", programId).limit(HALAMAN_TULIS));
        let hapus = 0;
        let lepas = 0;
        for (const d of snap.docs) {
          if (nasibButirBank(d.data()) === "hapus") {
            tx.delete(d.ref);
            hapus += 1;
          } else {
            tx.update(d.ref, { programId: null, diperbarui: FieldValue.serverTimestamp() });
            lepas += 1;
          }
        }
        return { jumlah: snap.size, hapus, lepas };
      }),
    );
    if (hasil.jumlah === 0) return { dihapus, dilepas };
    dihapus += hasil.hapus;
    dilepas += hasil.lepas;
  }
  throw new Error("Pengurusan bank soal program tidak selesai.");
}

// ---------------------------------------------------------------------------------------------
// Pratinjau
// ---------------------------------------------------------------------------------------------

async function jumlahSoalUjian(db: Firestore, ujianId: string, data: DocumentData): Promise<number> {
  const dariPeta = jumlahSoalDariPeta(data.jumlahSoal);
  if (dariPeta !== null) return dariPeta;
  const hitung = await db.collection(KOLEKSI.ujian).doc(ujianId).collection("soal").count().get();
  return hitung.data().count;
}

/**
 * Pratinjau penghapusan (hanya baca, kontrak 8.3 dan 8.12): hitungan yang akan terhapus, tryout yang merujuk program, dan
 * jumlah butir bank soal berkaitan. `foto` = jumlah berkas Storage `foto/{pid}/`.
 */
export async function pratinjauKaskade(
  db: Firestore,
  bucket: BucketStorage,
  programId: string,
): Promise<KeluaranProgramPratinjauHapus> {
  const ref = db.collection(KOLEKSI.program).doc(programId);
  const [pendaftar, keanggotaan, materi, absen, bank, ujian, foto, sertifikat, program] = await Promise.all([
    ref.collection(KOLEKSI.pendaftar).count().get(),
    db.collection(KOLEKSI.keanggotaan).where("programId", "==", programId).count().get(),
    ref.collection(KOLEKSI.materi).count().get(),
    ref.collection(KOLEKSI.absen).count().get(),
    db.collection(KOLEKSI.bankSoal).where("programId", "==", programId).count().get(),
    db.collection(KOLEKSI.ujian).where("programId", "==", programId).limit(TRYOUT_PRATINJAU_MAKS).get(),
    hitungBerkasStorage(bucket, awalanStorageProgram(programId)[0]),
    db.collection(KOLEKSI.sertifikat).where("programId", "==", programId).count().get(),
    ref.get(),
  ]);
  const tryout = await Promise.all(
    ujian.docs.map(async (d) => ({
      ujianId: d.id,
      judul: typeof d.get("judul") === "string" ? (d.get("judul") as string).slice(0, 200) : "",
      jumlahSoal: await jumlahSoalUjian(db, d.id, d.data()),
    })),
  );
  tryout.sort((a, b) => a.judul.localeCompare(b.judul, "id") || (a.ujianId < b.ujianId ? -1 : a.ujianId > b.ujianId ? 1 : 0));
  return {
    hitungan: {
      pendaftar: pendaftar.data().count,
      keanggotaan: keanggotaan.data().count,
      foto,
      materi: materi.data().count,
      absen: absen.data().count,
    },
    tryout,
    jumlahBankSoal: bank.data().count,
    sertifikat: { jumlah: sertifikat.data().count, ikutDihapus: program.get("uji") === true },
  };
}

/**
 * Hapus semua sertifikat satu program beserta `verifikasi` dan `berkasSertifikat`-nya (A-154; hanya untuk program `uji`).
 * Per batch 130 sertifikat (tiga dokumen per sertifikat, terkomit bersama). Berhalaman dan idempoten.
 */
export async function hapusSertifikatProgram(db: Firestore, programId: string): Promise<number> {
  let jumlah = 0;
  for (;;) {
    const snap = await db.collection(KOLEKSI.sertifikat).where("programId", "==", programId).select().limit(130).get();
    if (snap.empty) return jumlah;
    const batch = db.batch();
    for (const d of snap.docs) {
      batch.delete(db.collection(KOLEKSI.verifikasi).doc(d.id));
      batch.delete(db.collection(KOLEKSI.berkasSertifikat).doc(d.id));
      batch.delete(d.ref);
    }
    await batch.commit();
    jumlah += snap.size;
  }
}

// ---------------------------------------------------------------------------------------------
// Penghapusan program
// ---------------------------------------------------------------------------------------------

export interface MasukanHapusLengkap {
  programId: string;
  konfirmasi: string;
  hapusUjianIds: readonly string[];
  /** Uid admin pemanggil (dicatat di `diperbaruiOleh` saat program ditandai `dihapus`). */
  olehUid: string;
}

/**
 * Tandai program `dihapus` (idempoten) di dalam transaksi yang memeriksa ulang konfirmasi dan kelayakan terhadap keadaan
 * terbaru, termasuk isi program bagi draf yang "kosong" (pendaftar dan keanggotaan dibaca di dalam transaksi ini, jadi yang
 * masuk sesudah pemeriksaan awal tetap menggagalkan penghapusan). Program yang sudah `dihapus` tidak ditulis ulang.
 */
async function tandaiDihapus(db: Firestore, ref: DocumentReference<DocumentData>, m: MasukanHapusLengkap): Promise<void> {
  await bungkusTransaksi(() =>
    db.runTransaction(async (tx) => {
      const snap = await tx.get(ref);
      if (!snap.exists) throw new HttpsError("not-found", "Program tidak ditemukan.");
      const data = snap.data() ?? {};
      const isi = konfirmasiCocok(m.konfirmasi, data.judul) && perluBacaIsi(data) ? await bacaIsiProgram(ref, tx) : undefined;
      periksaProgramHapus(data, m.konfirmasi, isi);
      if (data.status !== "dihapus") {
        tx.update(ref, { status: "dihapus", diperbarui: FieldValue.serverTimestamp(), diperbaruiOleh: m.olehUid });
      }
    }),
  );
}

/**
 * Hapus program beserta isinya (kontrak 8.4), berurutan:
 * (0) periksa konfirmasi, kelayakan (termasuk isi bagi draf kosong), dan `hapusUjianIds` TANPA mengubah apa pun;
 * (1) tandai `dihapus`; (2) Storage `foto/{pid}/` dan `materi/{pid}/`; (3) `keanggotaan` ber-`programId` ini;
 * (4) tryout: yang di `hapusUjianIds` dihapus, sisanya dilepas; (5) `bank_soal`: draf dan perlu_revisi dihapus, sisanya dilepas;
 * (5b) program `uji` saja: sertifikat beserta verifikasi dan tautan berkasnya (sertifikat program asli tetap, A-154);
 * (6) SATU sapuan `keanggotaan` lagi untuk penulis yang terlambat (keanggotaan ada di luar subpohon program, jadi tidak ikut
 * terhapus oleh langkah berikutnya); (7) seluruh subpohon dokumen program, lalu dokumen program (rahasia dan coba di bawah
 * pertemuan ikut).
 * Program yang tidak ada: `not-found` ("Program tidak ditemukan."): dokumen program dihapus paling akhir, jadi bila sudah tidak
 * ada maka seluruh isinya sudah terhapus. Tidak menghapus akun Auth.
 */
export async function hapusProgramLengkap(
  db: Firestore,
  bucket: BucketStorage,
  m: MasukanHapusLengkap,
): Promise<KeluaranHapusProgram> {
  const { ref, data } = await muatProgram(db, m.programId);
  const isi = konfirmasiCocok(m.konfirmasi, data.judul) && perluBacaIsi(data) ? await bacaIsiProgram(ref) : undefined;
  periksaProgramHapus(data, m.konfirmasi, isi);
  await periksaUjianTerkait(db, m.programId, m.hapusUjianIds, { izinkanHilang: data.status === "dihapus" });

  await tandaiDihapus(db, ref, m);

  for (const awalan of awalanStorageProgram(m.programId)) await hapusStoragePrefix(bucket, awalan);
  const anggota = await hapusKeanggotaanProgram(db, m.programId);
  const { dilepas } = await lepasAtauHapusUjian(db, bucket, m.programId, m.hapusUjianIds);
  await urusBankSoalProgram(db, m.programId);
  if (data.uji === true) await hapusSertifikatProgram(db, m.programId);
  // Penulis yang terlambat (mis. `putuskan` yang sudah membaca program sebelum ditandai `dihapus`) bisa menulis keanggotaan
  // sesudah sapuan pertama; sapuan terakhir tepat sebelum pohon dihapus menutup celahnya.
  const terlambat = await hapusKeanggotaanProgram(db, m.programId);
  await hapusPohon(db, ref);

  return { dihapus: true, dilepas, anggota: [...new Set([...anggota, ...terlambat])].sort() };
}
