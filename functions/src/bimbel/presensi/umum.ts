/**
 * Pembantu bersama `kelolaPresensi` (bonus, manual, hapusHadir, cariPeserta, koreksi, resetCoba) dan `hitungUlangSkor`
 * (kontrak bagian 3, 4.9 sampai 4.12, 8.6, A-20, A-21, A-30, A-61, A-63).
 *
 * Hampir semuanya MURNI (tanpa Firestore dan tanpa jam global; waktu disuntik lewat parameter) supaya cabangnya bisa diuji
 * unit tanpa emulator. Yang menyentuh Firestore: referensi dokumen, `bacaSumberMentah`, gerbang peran, dan `jalankanTransaksi`.
 *
 * Skor diperbarui BERTAHAP (lewat `poin.ts`) bila dokumen skor ada dan masuk akal. Bila skor hilang, rusak, atau hitungan
 * bertahap tidak konsisten (`RangeError`, A-61), skor DIBANGUN ULANG dari sumbernya di dalam transaksi yang sama. Pembangunan
 * ulang memakai bagian murni `skor.ts` (`sumberDariDokumen`, `susunDokumenSkor`, `terapkanSkor`) dan bukan `bangunSkorUntuk`,
 * karena `bangunSkorUntuk` membaca `absen` SEBELUM perubahan transaksi ini ditulis, sedangkan di sini perubahan itu harus ikut
 * dihitung (transaksi Firestore: semua bacaan lebih dulu, tulisan sesudahnya).
 */
import {
  getFirestore,
  type CollectionReference,
  type DocumentData,
  type DocumentReference,
  type Firestore,
  type QueryDocumentSnapshot,
  type Transaction,
} from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { bungkusTransaksi, idDokumen } from "../../akses.js";
import { jendelaManual } from "../jadwal.js";
import { programAktif, type ProgramPeran } from "../peran.js";
import { adalahAdmin, bacaSlotPertemuan, fasilitatorDiSlot, muatPertemuanProgram, uraiPertemuanAtauGalat } from "../peranSlot.js";
import { bonusValid, poinAbsen, type AbsenPoin, type Skor } from "../poin.js";
import { muatProgram, ms, refProgram, wajibBimbel } from "../program/umum.js";
import { skorBerubah, sumberDariDokumen, susunDokumenSkor, type HasilSusunSkor, type RencanaSkor } from "../skor.js";
import {
  BATAS,
  KOLEKSI,
  KONFIGURASI_FUNGSI,
  POIN_BAWAAN,
  POIN_RENTANG,
  idKelasValid,
  namaTampil,
  type PengaturanPoin,
  type TampilNama,
} from "../skema.js";

// ---------------------------------------------------------------------------------------------
// Pesan galat (kontrak bagian 8.6; yang tidak disebut kontrak ditandai di `contractQuestions`)
// ---------------------------------------------------------------------------------------------

export const GALAT_BUKAN_FASILITATOR = "Hanya fasilitator kelas ini yang bisa mengubah kehadiran.";
export const GALAT_BUKAN_FASILITATOR_CARI = "Hanya fasilitator program ini yang bisa mencari peserta.";
export const GALAT_BUKAN_FASILITATOR_GESER = "Hanya fasilitator kelas ini yang bisa menggeser jadwal.";
export const GALAT_BELUM_ABSEN = "Peserta ini belum absen di pertemuan ini.";
export const GALAT_BUKAN_PESERTA = "Orang ini bukan peserta yang diterima di program ini.";
export const GALAT_BELUM_BERKELAS = "Peserta ini belum dibagi ke kelas.";
export const GALAT_KOREKSI_NEGATIF = "Koreksi ini membuat poin peserta menjadi negatif.";
export const GALAT_ID_KOREKSI = "Id koreksi sudah dipakai untuk koreksi lain.";
export const GALAT_KUERI_PENDEK = `Kata kunci pencarian minimal ${BATAS.cariPesertaKueriMin} karakter.`;
/** Kueri lebih panjang dari batas skema (`BATAS.namaMaks`): pesan Indonesia, bukan galat skema mentah. */
export const GALAT_KUERI_PANJANG = `Kata kunci pencarian maksimal ${BATAS.namaMaks} karakter.`;
export const GALAT_ALASAN_PENDEK = `Alasan koreksi minimal ${BATAS.koreksiAlasanMin} karakter.`;
/** A-108: satu pertemuan, satu jenis poin. `manual` menolak peserta yang abstraknya untuk pertemuan itu sudah diterima. */
export const GALAT_ABSTRAK_DITERIMA = "Abstrak peserta ini sudah diterima untuk pertemuan ini. Tolak abstraknya dulu bila peserta ternyata hadir.";
/** `bonus` berhenti sebelum memulai potongan baru yang tidak akan sempat selesai (lihat `TENGGAT_ULANG_MS`). */
export const GALAT_BONUS_TENGGAT = "Sebagian bonus belum tersimpan. Kirim ulang.";

/**
 * Opsi transaksi Firestore (bawaan SDK: 5 percobaan). Jeda backoff SDK 1 detik, lalu x1,5 tiap percobaan: lima percobaan makan
 * sekitar 8 detik (12 detik terburuk dengan jitter +50%). Delapan percobaan makan sekitar 32 detik (48 detik terburuk) PER
 * transaksi, melampaui timeout 60 detik `kelolaPresensi` begitu `bonus` mengerjakan beberapa potongan berurutan.
 */
export const OPSI_TRANSAKSI = { maxAttempts: 5 } as const;

/**
 * Setengah timeout `kelolaPresensi`: setelah titik ini TIDAK ada potongan `bonus` baru dan tidak ada putaran ulang transaksi
 * yang dimulai. Satu putaran terakhir masih bisa makan sekitar 12 detik (`OPSI_TRANSAKSI`), jadi tetap selesai sebelum fungsi
 * dihentikan, dan klien menerima galat yang jelas yang aman diulang (nilai bonus mutlak).
 */
export const TENGGAT_ULANG_MS = (KONFIGURASI_FUNGSI.kelolaPresensi.timeoutSeconds * 1000) / 2;

/** Batas bacaan `keanggotaan where programId`: tiga peran kali kuota maksimum (kontrak bagian 11). */
export const LIMIT_KEANGGOTAAN = 3 * BATAS.kuotaMaks;

// ---------------------------------------------------------------------------------------------
// Angka dan konfigurasi poin
// ---------------------------------------------------------------------------------------------

/** Angka terhingga, selain itu null. */
export const angkaTerhingga = (v: unknown): number | null => (typeof v === "number" && Number.isFinite(v) ? v : null);

const bulatAman = (v: unknown): v is number => typeof v === "number" && Number.isSafeInteger(v);
const bulatTakNegatif = (v: unknown): v is number => bulatAman(v) && v >= 0;

/** Bilangan bulat tak negatif untuk keluaran (kolom `poin` keluaran skema harus bulat >= 0), selain itu 0. */
export const poinKeluaran = (v: unknown): number => (bulatTakNegatif(v) ? v : 0);

/**
 * Pengaturan poin program dengan nilai bawaan untuk kolom yang hilang, bukan bilangan bulat, atau di luar rentang
 * kontrak (bagian 3). Dokumen lama atau data seed tidak membuat fungsi gagal.
 */
export function konfigPoin(program: DocumentData): PengaturanPoin {
  const mentah: unknown = program.poin;
  const sumber = typeof mentah === "object" && mentah !== null ? (mentah as Record<string, unknown>) : {};
  const ambil = (kunci: keyof PengaturanPoin): number => {
    const v = sumber[kunci];
    const [min, maks] = POIN_RENTANG[kunci];
    return typeof v === "number" && Number.isInteger(v) && v >= min && v <= maks ? v : POIN_BAWAAN[kunci];
  };
  return {
    hadir: ambil("hadir"),
    lintasKelas: ambil("lintasKelas"),
    bonusMaks: ambil("bonusMaks"),
    kodeDetik: ambil("kodeDetik"),
    absenMenit: ambil("absenMenit"),
    abstrak: ambil("abstrak"),
    abstrakHari: ambil("abstrakHari"),
  };
}

/** Mode nama tampil program: `lengkap` bila diminta, selain itu `singkat` (bawaan kontrak). */
export const modeTampil = (program: DocumentData): TampilNama => (program.tampilNama === "lengkap" ? "lengkap" : "singkat");

// ---------------------------------------------------------------------------------------------
// Keadaan program dan jendela waktu
// ---------------------------------------------------------------------------------------------

/**
 * Program harus bimbel dan aktif (bagian 1: bukan berakhir, bukan `dihapus`). Pesan mengikuti `wajibBisaDiubah`: program
 * yang berakhir (status `selesai` atau `berakhir` terlewat) dibaca sebagai "selesai".
 */
export function wajibProgramAktif(program: DocumentData, sekarangMs: number): void {
  wajibBimbel(program);
  if (program.status === "dihapus") throw new HttpsError("failed-precondition", "Program sedang dihapus.");
  if (!programAktif(program as ProgramPeran, sekarangMs)) {
    throw new HttpsError("failed-precondition", "Program yang sudah selesai tidak bisa diubah.");
  }
}

/**
 * Operasi poin khusus admin (`koreksi`, `resetCoba`, `hitungUlangSkor`): program harus bimbel dan belum dihapus, tetapi
 * BOLEH sudah selesai atau berakhir (memperbaiki papan akhir; A-80). Konfigurasi program tetap beku di `simpan`.
 */
export function wajibProgramBimbelBelumDihapus(program: DocumentData): void {
  wajibBimbel(program);
  if (program.status === "dihapus") throw new HttpsError("failed-precondition", "Program sedang dihapus.");
}

/**
 * Jendela `manual`/`hapusHadir`/`bonus` (bagian 3, A-20, A-63): fasilitator tidak sebelum `mulai` dan sampai
 * `selesai + abstrakHari` hari (inklusif); admin tanpa batas; pertemuan tanpa jadwal ditolak untuk semua.
 */
export function wajibJendelaManual(pertemuan: DocumentData, program: DocumentData, sekarangMs: number, admin: boolean): void {
  const putusan = jendelaManual(
    { mulaiMs: ms(pertemuan.mulai), selesaiMs: ms(pertemuan.selesai) },
    sekarangMs,
    admin,
    konfigPoin(program).abstrakHari,
  );
  if (!putusan.boleh) throw new HttpsError("failed-precondition", putusan.alasan ?? "Kehadiran tidak bisa diubah sekarang.");
}

// ---------------------------------------------------------------------------------------------
// Referensi dokumen
// ---------------------------------------------------------------------------------------------

/** `absen/{pertemuanId}_{uid}`. `pertemuanId` harus sudah lolos `uraiPertemuanAtauGalat`. */
export function refAbsen(db: Firestore, programId: string, pertemuanId: string, uid: string): DocumentReference<DocumentData> {
  return refProgram(db, programId).collection(KOLEKSI.absen).doc(`${pertemuanId}_${idDokumen(uid, "uid")}`);
}

/** `abstrak/{pertemuanId}_{uid}` (hanya dibaca di sini, A-108). `pertemuanId` harus sudah lolos `uraiPertemuanAtauGalat`. */
export function refAbstrak(db: Firestore, programId: string, pertemuanId: string, uid: string): DocumentReference<DocumentData> {
  return refProgram(db, programId).collection(KOLEKSI.abstrak).doc(`${pertemuanId}_${idDokumen(uid, "uid")}`);
}

export function refSkor(db: Firestore, programId: string, uid: string): DocumentReference<DocumentData> {
  return refProgram(db, programId).collection(KOLEKSI.skor).doc(idDokumen(uid, "uid"));
}

export function refKeanggotaan(db: Firestore, uid: string): DocumentReference<DocumentData> {
  return db.collection(KOLEKSI.keanggotaan).doc(idDokumen(uid, "uid"));
}

export function refKoreksi(db: Firestore, programId: string, idKoreksi: string): DocumentReference<DocumentData> {
  return refProgram(db, programId).collection(KOLEKSI.koreksi).doc(idDokumen(idKoreksi, "idKoreksi"));
}

/** `pertemuan/{pertemuanId}/coba`. `pertemuanId` harus sudah lolos `uraiPertemuanAtauGalat`. */
export function koleksiCoba(db: Firestore, programId: string, pertemuanId: string): CollectionReference<DocumentData> {
  return refProgram(db, programId).collection(KOLEKSI.pertemuan).doc(pertemuanId).collection(KOLEKSI.coba);
}

// ---------------------------------------------------------------------------------------------
// Gerbang peran
// ---------------------------------------------------------------------------------------------

export interface GerbangPeran {
  db: Firestore;
  /** Uid pemanggil. */
  uid: string;
  admin: boolean;
  programId: string;
  /** Id pertemuan kanonik; kosong untuk aksi tanpa pertemuan (`cariPeserta`). */
  pertemuanId: string;
}

function mentahMasukan(req: CallableRequest): { programId?: unknown; pertemuanId?: unknown } {
  const data: unknown = req.data;
  return typeof data === "object" && data !== null ? (data as { programId?: unknown; pertemuanId?: unknown }) : {};
}

/**
 * Gerbang peran untuk aksi yang menyentuh satu pertemuan (`bonus`, `manual`, `hapusHadir`): admin, atau fasilitator slot
 * pertemuan itu (tentor dan fasilitator slot lain ditolak). Hanya `programId` dan `pertemuanId` yang diurai lebih dulu (peran
 * bergantung padanya); bentuk masukan selebihnya diperiksa SESUDAH peran supaya orang luar tidak mendapat petunjuk bentuk.
 * Program yang tidak ada memberi slot yang tidak ada, jadi non-admin tetap mendapat `permission-denied` (tanpa petunjuk
 * keberadaan program). `pesan` = pesan penolakan (bawaan: pesan aksi kehadiran).
 */
export async function gerbangPeranPertemuan(req: CallableRequest, uid: string, pesan: string = GALAT_BUKAN_FASILITATOR): Promise<GerbangPeran> {
  const mentah = mentahMasukan(req);
  const programId = idDokumen(mentah.programId, "programId");
  const pertemuanId = idDokumen(uraiPertemuanAtauGalat(mentah.pertemuanId).id, "pertemuanId");
  const db = getFirestore();
  const admin = await adalahAdmin(db, uid);
  if (!admin) {
    const slot = await bacaSlotPertemuan(db, programId, pertemuanId);
    if (!fasilitatorDiSlot(slot, uid)) throw new HttpsError("permission-denied", pesan);
  }
  return { db, uid, admin, programId, pertemuanId };
}

/**
 * Gerbang peran untuk `cariPeserta`, yang tidak punya pertemuan: admin, atau fasilitator di slot MANA PUN pada program
 * itu. Tentor ditolak (kontrak bagian 8.6: "fasilitator slot atau admin").
 */
export async function gerbangPeranProgram(req: CallableRequest, uid: string): Promise<GerbangPeran> {
  const programId = idDokumen(mentahMasukan(req).programId, "programId");
  const db = getFirestore();
  const admin = await adalahAdmin(db, uid);
  if (!admin) {
    const slot = await refProgram(db, programId).collection(KOLEKSI.slot).limit(BATAS.limitSlot).get();
    if (!slot.docs.some((d) => fasilitatorDiSlot(d.data(), uid))) {
      throw new HttpsError("permission-denied", GALAT_BUKAN_FASILITATOR_CARI);
    }
  }
  return { db, uid, admin, programId, pertemuanId: "" };
}

export interface KonteksPresensi {
  program: DocumentData;
  pertemuan: DocumentData;
  /** Jam server saat konteks dimuat. */
  sekarangMs: number;
}

/**
 * Muat dan periksa keadaan sebelum menulis: program ada, bimbel, aktif; pertemuan ada, terjadwal, dan di dalam jendela
 * manual (admin bebas). Dibaca SEKALI di luar transaksi: transaksi per peserta hanya membaca dokumen milik peserta itu
 * (menjaga transaksi kecil dan menghindari kontensi dengan dokumen `program` yang ramai).
 */
export async function muatKonteksPresensi(g: GerbangPeran): Promise<KonteksPresensi> {
  const sekarangMs = Date.now();
  const { data: program } = await muatProgram(g.db, g.programId);
  wajibProgramAktif(program, sekarangMs);
  const { data: pertemuan } = await muatPertemuanProgram(g.db, g.programId, g.pertemuanId);
  wajibJendelaManual(pertemuan, program, sekarangMs, g.admin);
  return { program, pertemuan, sekarangMs };
}

// ---------------------------------------------------------------------------------------------
// Keanggotaan sasaran
// ---------------------------------------------------------------------------------------------

export interface AnggotaPeserta {
  /** Nama lengkap (`keanggotaan.nama`). */
  nama: string;
  /** Kelas sah, atau null bila belum berkelas. */
  kelas: string | null;
}

/**
 * `keanggotaan/{uid}` yang menunjuk program ini sebagai peserta `diterima`; selain itu null. Kelas yang bukan id kelas
 * sah dibaca null (belum berkelas).
 */
export function pesertaDiterima(data: DocumentData | undefined, programId: string): AnggotaPeserta | null {
  if (data === undefined) return null;
  if (data.programId !== programId || data.peran !== "peserta" || data.status !== "diterima") return null;
  return {
    nama: typeof data.nama === "string" ? data.nama : "",
    kelas: idKelasValid(data.kelas) ? data.kelas : null,
  };
}

/**
 * Untuk aksi yang mengubah `absen` (A-21): peserta `diterima` DAN berkelas, selain itu galat `failed-precondition`.
 * Dipanggil dengan data yang dibaca DI DALAM transaksi.
 */
export function wajibPesertaBerkelas(data: DocumentData | undefined, programId: string): { nama: string; kelas: string } {
  const anggota = pesertaDiterima(data, programId);
  if (anggota === null) throw new HttpsError("failed-precondition", GALAT_BUKAN_PESERTA);
  if (anggota.kelas === null) throw new HttpsError("failed-precondition", GALAT_BELUM_BERKELAS);
  return { nama: anggota.nama, kelas: anggota.kelas };
}

// ---------------------------------------------------------------------------------------------
// Bonus
// ---------------------------------------------------------------------------------------------

/** Galat bentuk skema pada nilai bonus (`masukan.daftar[i].bonus: ...`), yang diganti pesan kontrak. */
export const POLA_GALAT_BONUS = /^masukan\.daftar\[\d+\]\.bonus:/;

/** Nilai bonus mutlak 0..`bonusMaks`; selain itu `invalid-argument` dengan pesan kontrak ("Bonus harus bilangan bulat 0 sampai {maks}."). */
export function periksaBonus(nilai: unknown, bonusMaks: number): number {
  try {
    return bonusValid(nilai, { bonusMaks });
  } catch (galat) {
    if (galat instanceof RangeError) throw new HttpsError("invalid-argument", galat.message);
    throw galat;
  }
}

/** Bagi daftar menjadi potongan berukuran paling banyak `ukuran` (urutan tetap). */
export function potong<T>(daftar: readonly T[], ukuran: number): T[][] {
  const panjang = Math.max(1, Math.floor(ukuran));
  const hasil: T[][] = [];
  for (let i = 0; i < daftar.length; i += panjang) hasil.push(daftar.slice(i, i + panjang));
  return hasil;
}

// ---------------------------------------------------------------------------------------------
// Skor: pembacaan, pembaruan bertahap, pembangunan ulang
// ---------------------------------------------------------------------------------------------

/**
 * Skor dari dokumen bila SEMUA kolom hitungan masuk akal (hadir, lintas, bonus, abstrak, hadiah bilangan bulat tak negatif;
 * koreksi dan poin bilangan bulat), selain itu null (hilang atau rusak: pemanggil membangun ulang). `hadiah` yang tidak ada
 * (skor yang ditulis sebelum kampanye poin) dibaca 0, bukan rusak.
 */
export function skorDariDokumen(data: DocumentData | null | undefined): Skor | null {
  if (data === null || data === undefined) return null;
  const { hadir, lintas, bonus, abstrak, koreksi, poin } = data;
  const hadiah: unknown = data.hadiah === undefined ? 0 : data.hadiah;
  if (!bulatTakNegatif(hadir) || !bulatTakNegatif(lintas) || !bulatTakNegatif(bonus) || !bulatTakNegatif(abstrak)) return null;
  if (!bulatTakNegatif(hadiah)) return null;
  if (!bulatAman(koreksi) || !bulatAman(poin)) return null;
  return { hadir, lintas, bonus, abstrak, hadiah, koreksi, poin };
}

/** `poin` dokumen skor bila bilangan bulat, selain itu 0 (untuk keluaran jawaban idempoten). */
export function poinDariDokumen(data: DocumentData | null | undefined): number {
  const poin: unknown = data?.poin;
  return bulatAman(poin) ? poin : 0;
}

/** Kolom hitungan skor yang ditulis pada pembaruan bertahap (nama, kelas, dan `uji` tidak disentuh). */
export function kolomSkor(skor: Skor): Skor {
  return {
    hadir: skor.hadir,
    lintas: skor.lintas,
    bonus: skor.bonus,
    abstrak: skor.abstrak,
    hadiah: skor.hadiah,
    koreksi: skor.koreksi,
    poin: skor.poin,
  };
}

/** Bagian poin sebuah dokumen `absen` setelah dinormalkan (kolom hilang atau rusak mengikuti aturan `sumberDariDokumen`). */
export function absenPoinDari(data: DocumentData, program: DocumentData): AbsenPoin {
  const poin: unknown = program.poin;
  return sumberDariDokumen(
    { absen: [data], koreksi: [], abstrak: [] },
    typeof poin === "object" && poin !== null ? (poin as Partial<PengaturanPoin>) : null,
  ).absen[0];
}

/**
 * Dokumen sumber skor satu uid, mentah. `absen` dan `hadiah` menyimpan id dokumen supaya satu dokumen bisa diganti atau
 * dibuang. `hadiah` tidak ada = kosong.
 */
export interface SumberMentah {
  absen: { id: string; data: DocumentData }[];
  koreksi: DocumentData[];
  abstrak: DocumentData[];
  hadiah?: { id: string; data: DocumentData }[];
}

/**
 * Fase baca pembangunan ulang: `absen`, `koreksi`, `abstrak`, dan `hadiah` milik `uid` (query satu bidang, tanpa indeks komposit).
 * Hanya membaca, jadi aman sebelum tulisan pertama dalam transaksi yang sama.
 */
export async function bacaSumberMentah(tx: Transaction, db: Firestore, programId: string, uid: string): Promise<SumberMentah> {
  const refProg = refProgram(db, programId);
  const idUid = idDokumen(uid, "uid");
  // BERURUTAN, bukan `Promise.all`: bila transaksi dibatalkan karena berebut dokumen, bacaan paralel yang masih berjalan
  // dijawab "Transaction is invalid or closed" (INVALID_ARGUMENT) dan bisa mengalahkan ABORTED yang sebenarnya.
  const absen = await tx.get(refProg.collection(KOLEKSI.absen).where("uid", "==", idUid));
  const koreksi = await tx.get(refProg.collection(KOLEKSI.koreksi).where("uid", "==", idUid));
  const abstrak = await tx.get(refProg.collection(KOLEKSI.abstrak).where("uid", "==", idUid));
  const hadiah = await tx.get(refProg.collection(KOLEKSI.hadiah).where("uid", "==", idUid));
  return {
    absen: absen.docs.map((d: QueryDocumentSnapshot) => ({ id: d.id, data: d.data() })),
    koreksi: koreksi.docs.map((d) => d.data()),
    abstrak: abstrak.docs.map((d) => d.data()),
    hadiah: hadiah.docs.map((d: QueryDocumentSnapshot) => ({ id: d.id, data: d.data() })),
  };
}

export interface MasukanSusunUlang {
  uid: string;
  /** Nama lengkap dan kelas peserta (dari `keanggotaan`). */
  anggota: { nama: string; kelas: string | null };
  program: DocumentData;
  skorLama: DocumentData | null;
  sumber: SumberMentah;
  /** Perubahan atas satu `absen` yang belum atau tidak ditulis: `data` null = dibuang, selain itu diganti atau ditambahkan. */
  ubahAbsen?: { id: string; data: DocumentData | null };
  /** `delta` koreksi yang akan dibuat bersama (belum ada di `sumber.koreksi`). */
  koreksiBaru?: number;
  /** Perubahan atas satu `hadiah` yang belum ditulis: `data` null = dibuang, selain itu diganti atau ditambahkan. */
  ubahHadiah?: { id: string; data: DocumentData | null };
}

/**
 * Susun skor dari sumber mentah dengan perubahan transaksi ini ikut dihitung. Aturan `susunDokumenSkor`: tanpa sumber sama
 * sekali dan tanpa skor lama tidak menulis apa pun; skor lama bertanda `uji: true` tanpa sumber, atau milik peserta data contoh,
 * tidak ditimpa.
 */
export function susunUlangSkor(m: MasukanSusunUlang): HasilSusunSkor {
  let absen = m.sumber.absen;
  if (m.ubahAbsen !== undefined) {
    const { id, data } = m.ubahAbsen;
    absen = absen.filter((a) => a.id !== id);
    if (data !== null) absen = [...absen, { id, data }];
  }
  let hadiah = m.sumber.hadiah ?? [];
  if (m.ubahHadiah !== undefined) {
    const { id, data } = m.ubahHadiah;
    hadiah = hadiah.filter((h) => h.id !== id);
    if (data !== null) hadiah = [...hadiah, { id, data }];
  }
  const poin: unknown = m.program.poin;
  const sumber = sumberDariDokumen(
    {
      absen: absen.map((a) => a.data),
      koreksi: m.koreksiBaru === undefined ? m.sumber.koreksi : [...m.sumber.koreksi, { delta: m.koreksiBaru }],
      abstrak: m.sumber.abstrak,
      hadiah: hadiah.map((h) => h.data),
    },
    typeof poin === "object" && poin !== null ? (poin as Partial<PengaturanPoin>) : null,
  );
  return susunDokumenSkor({
    uid: m.uid,
    nama: m.anggota.nama,
    kelas: m.anggota.kelas,
    tampilNama: modeTampil(m.program),
    sumber,
    skorLama: m.skorLama,
  });
}

/** Bungkus hasil `susunUlangSkor` menjadi rencana yang bisa ditulis `terapkanSkor`. */
export function rencanaDariHasil(ref: DocumentReference<DocumentData>, skorLama: DocumentData | null, hasil: HasilSusunSkor): RencanaSkor {
  return { ref, skorLama, hasil, berubah: hasil.aksi === "tulis" && skorBerubah(hasil.dokumen, skorLama) };
}

// ---------------------------------------------------------------------------------------------
// Absen manual
// ---------------------------------------------------------------------------------------------

export interface MasukanAbsenManual {
  uid: string;
  programId: string;
  pertemuanId: string;
  /** Kelas peserta (dari `keanggotaan` yang dibaca di dalam transaksi). */
  kelasAsal: string;
  /** Uid fasilitator atau admin yang mencatat. */
  pelaku: string;
  poin: Pick<PengaturanPoin, "hadir" | "lintasKelas">;
  /** Nilai waktu untuk `waktu` dan `manualPada` (Timestamp di Firestore; angka di tes). */
  waktu: unknown;
}

/**
 * Dokumen `absen` untuk hadir manual: sama dengan `absen` (poin dasar `hadir` ditambah `lintasKelas` bila kelas peserta
 * berbeda dari kelas pertemuan), ditambah `manual: true`, `manualOlehUid`, `manualPada`. Tanpa nama dan tanpa catatan bebas.
 */
export function susunAbsenManual(m: MasukanAbsenManual): { dokumen: DocumentData; poinDasar: number; lintas: boolean } {
  const u = uraiPertemuanAtauGalat(m.pertemuanId);
  const lintas = m.kelasAsal !== u.kelas;
  const poinDasar = poinAbsen(lintas, m.poin);
  return {
    poinDasar,
    lintas,
    dokumen: {
      uid: m.uid,
      programId: m.programId,
      pertemuanId: m.pertemuanId,
      mapel: u.mapel,
      fase: u.fase,
      kelasAsal: m.kelasAsal,
      kelasPertemuan: u.kelas,
      lintasKelas: lintas,
      waktu: m.waktu,
      poinDasar,
      poinBonus: 0,
      manual: true,
      manualOlehUid: m.pelaku,
      manualPada: m.waktu,
    },
  };
}

// ---------------------------------------------------------------------------------------------
// cariPeserta
// ---------------------------------------------------------------------------------------------

/** Kunci pencarian: tanpa aksen, huruf kecil, spasi beruntun jadi satu, tepi dipangkas. */
export function normalCari(teks: string): string {
  return teks
    .normalize("NFD")
    .replace(/\p{M}+/gu, "")
    .toLowerCase()
    .replace(/\s+/g, " ")
    .trim();
}

/** Awalan NAMA TAMPIL (bukan nama lengkap): "siti a" cocok dengan "Siti A.", "siti am" tidak. Kueri kosong tidak cocok. */
export function cocokAwalan(namaTampilTeks: string, kueri: string): boolean {
  const k = normalCari(kueri);
  return k.length > 0 && normalCari(namaTampilTeks).startsWith(k);
}

/** Huruf paling sedikit dari kata yang inisialnya sama di `pembedaNama`: satu huruf tambahan saja masih mudah tertukar. */
const HURUF_PEMBEDA_MIN = 3;

/**
 * Nama tampil singkat yang bisa dibedakan, untuk orang-orang yang nama tampil dan kelasnya sama. Kata kedua dipanjangkan sampai
 * berbeda ("Alya Rah." dan "Alya Ram."); kata yang sama persis ditulis utuh dan pembedanya diambil dari kata sesudahnya ("Alya
 * Rahma P." dan "Alya Rahma S."). Kata yang sudah utuh tidak bertitik. Huruf besar-kecil dan aksen tidak dianggap pembeda, jadi
 * orang yang nama lengkapnya sama tetap bernama sama. Tidak pernah lebih panjang dari yang diperlukan (A-215).
 */
export function pembedaNama(namaLengkap: readonly string[]): string[] {
  const semua = namaLengkap.map((nama) => ({
    kata: nama.normalize("NFC").trim().split(/\s+/).map((k) => Array.from(k)),
    kunci: normalCari(nama),
  }));
  const awalan = (kata: string[] | undefined, panjang: number) => normalCari((kata ?? []).slice(0, panjang).join(""));
  return semua.map((saya, i) => {
    let lain = semua.filter((o) => o.kunci !== saya.kunci).map((o) => o.kata);
    if (lain.length === 0) return namaTampil(namaLengkap[i], "singkat");
    const hasil = [saya.kata[0].join("")];
    for (const [w, kata] of saya.kata.entries()) {
      if (w === 0) continue;
      const utuh = awalan(kata, kata.length);
      const senama = lain.filter((o) => awalan(o[w], o[w]?.length ?? 0) === utuh);
      let panjang = kata.length;
      if (senama.length === 0) {
        const berbeda = (n: number) => lain.every((o) => awalan(o[w], n) !== awalan(kata, n));
        panjang = berbeda(1) ? 1 : HURUF_PEMBEDA_MIN;
        while (panjang < kata.length && !berbeda(panjang)) panjang++;
      }
      const [pertama, ...sisa] = kata.slice(0, panjang);
      hasil.push(`${pertama.toLocaleUpperCase("id-ID")}${sisa.join("")}${panjang < kata.length ? "." : ""}`);
      if (senama.length === 0) break;
      lain = senama;
    }
    return hasil.join(" ");
  });
}

export interface HasilCari {
  uid: string;
  nama: string;
  kelas: string;
}

/**
 * Saring anggota program ke peserta `diterima` berkelas, cocokkan awalan nama tampil, urutkan menurut nama (lalu uid) dan
 * ambil paling banyak 20. `anggota` = dokumen `keanggotaan where programId == pid`; keanggotaan program lain ikut disaring
 * lewat `programId`. Yang nama tampil dan kelasnya sama mendapat `pembedaNama`, juga bila kembarannya di luar 20 itu.
 */
export function cariDiAnggota(
  anggota: readonly { uid: string; data: DocumentData }[],
  programId: string,
  mode: TampilNama,
  kueri: string,
): HasilCari[] {
  const kandidat: HasilCari[] = [];
  const senama = new Map<string, { hasil: HasilCari; lengkap: string }[]>();
  for (const a of anggota) {
    const peserta = pesertaDiterima(a.data, programId);
    if (peserta === null || peserta.kelas === null) continue;
    const nama = namaTampil(peserta.nama, mode).slice(0, BATAS.namaMaks);
    if (!cocokAwalan(nama, kueri)) continue;
    const hasil = { uid: a.uid, nama, kelas: peserta.kelas };
    kandidat.push(hasil);
    const kunci = `${peserta.kelas} ${normalCari(nama)}`;
    senama.set(kunci, [...(senama.get(kunci) ?? []), { hasil, lengkap: peserta.nama }]);
  }
  if (mode !== "lengkap") {
    for (const kembar of senama.values()) {
      if (kembar.length < 2) continue;
      const nama = pembedaNama(kembar.map((k) => k.lengkap));
      kembar.forEach((k, i) => (k.hasil.nama = nama[i].slice(0, BATAS.namaMaks)));
    }
  }
  kandidat.sort((x, y) => {
    const a = normalCari(x.nama);
    const b = normalCari(y.nama);
    if (a !== b) return a < b ? -1 : 1;
    if (x.nama !== y.nama) return x.nama < y.nama ? -1 : 1;
    return x.uid < y.uid ? -1 : x.uid > y.uid ? 1 : 0;
  });
  return kandidat.slice(0, BATAS.cariPesertaHasilMaks);
}

/**
 * Galat skema pada panjang `kueri` diganti pesan Indonesia yang jelas: terlalu pendek (minimal 2 karakter) atau terlalu panjang
 * (maksimal `BATAS.namaMaks`). Panjang dihitung mentah, persis seperti skema; galat lain apa adanya.
 */
export function pesanGalatKueri(pesanSkema: string, kueri: unknown): string {
  if (typeof kueri !== "string" || !/^masukan\.kueri: panjang harus/.test(pesanSkema)) return pesanSkema;
  if (kueri.length < BATAS.cariPesertaKueriMin) return GALAT_KUERI_PENDEK;
  if (kueri.length > BATAS.namaMaks) return GALAT_KUERI_PANJANG;
  return pesanSkema;
}

// ---------------------------------------------------------------------------------------------
// koreksi
// ---------------------------------------------------------------------------------------------

/** Isi koreksi yang sudah ada sama dengan permintaan (uid, delta, alasan). Pelaku dan waktu tidak dibandingkan. */
export function koreksiSama(ada: DocumentData, m: { uid: string; delta: number; alasan: string }): boolean {
  return ada.uid === m.uid && ada.delta === m.delta && ada.alasan === m.alasan;
}

// ---------------------------------------------------------------------------------------------
// hitungUlangSkor
// ---------------------------------------------------------------------------------------------

/**
 * Satu halaman uid: gabungan `semua` (tanpa duplikat, urut uid) setelah `setelah` (eksklusif), paling banyak `ukuran`.
 * `lanjut` = uid terakhir halaman bila masih ada sisa, selain itu null (halaman penuh yang tepat habis memberi null).
 */
export function halamanUid(
  semua: readonly string[],
  setelah: string | undefined,
  ukuran: number,
): { halaman: string[]; lanjut: string | null } {
  const urut = [...new Set(semua)].sort();
  const sisa = setelah === undefined ? urut : urut.filter((u) => u > setelah);
  const halaman = sisa.slice(0, ukuran);
  return { halaman, lanjut: sisa.length > ukuran ? (halaman[halaman.length - 1] ?? null) : null };
}

// ---------------------------------------------------------------------------------------------
// Transaksi
// ---------------------------------------------------------------------------------------------

/** Percobaan ulang tambahan untuk transaksi yang tertutup di tengah jalan (di luar percobaan ulang Firestore sendiri). */
const MAKS_ULANG_TERTUTUP = 3;

/**
 * Galat gRPC `3 INVALID_ARGUMENT: Transaction is invalid or closed.`: transaksi sudah dibatalkan server (biasanya karena berebut
 * dokumen dengan transaksi lain) ketika sebuah bacaan paralel masih berjalan. SDK tidak mengulangnya (bukan ABORTED), padahal
 * mengulang transaksi dari awal selalu aman: semua keputusan dibuat ulang dari bacaan yang baru.
 */
export function transaksiTertutup(galat: unknown): boolean {
  if (typeof galat !== "object" || galat === null) return false;
  const { code, message } = galat as { code?: unknown; message?: unknown };
  return code === 3 && typeof message === "string" && /transaction is invalid or closed/i.test(message);
}

const jeda = (ms: number): Promise<void> => new Promise((selesai) => setTimeout(selesai, ms));

/**
 * Jalankan transaksi dengan pemetaan galat kontrak (`bungkusTransaksi`), `OPSI_TRANSAKSI.maxAttempts` percobaan SDK per putaran.
 * Dua keadaan diulang dari awal:
 * - dokumen yang dibuat pihak lain di antara bacaan dan commit (`already-exists`): SEKALI, supaya bacaan ulang melihat dokumen
 *   itu dan memberi jawaban idempoten;
 * - transaksi tertutup di tengah jalan (`transaksiTertutup`): sampai tiga kali dengan jeda acak, dan hanya sebelum `tenggatMs`
 *   (bawaan: `TENGGAT_ULANG_MS` sejak dipanggil); bila tetap gagal atau tenggat lewat menjadi `aborted` ("Server sedang sibuk.
 *   Coba lagi."). `bonus` memberi tenggat bersama untuk semua potongannya, supaya jumlah potongan tidak melampaui timeout.
 * Galat lain diteruskan apa adanya.
 */
export async function jalankanTransaksi<T>(
  db: Firestore,
  kerja: (tx: Transaction) => Promise<T>,
  tenggatMs: number = Date.now() + TENGGAT_ULANG_MS,
): Promise<T> {
  let sudahAda = 0;
  for (let tertutup = 0; ; ) {
    try {
      return await bungkusTransaksi(() => db.runTransaction(kerja, OPSI_TRANSAKSI));
    } catch (galat) {
      if (galat instanceof HttpsError && galat.code === "already-exists" && galat.message === "Data sudah ada." && sudahAda === 0) {
        sudahAda += 1;
        continue;
      }
      if (!transaksiTertutup(galat)) throw galat;
      if (tertutup >= MAKS_ULANG_TERTUTUP || Date.now() >= tenggatMs) throw new HttpsError("aborted", "Server sedang sibuk. Coba lagi.");
      tertutup += 1;
      await jeda(20 + Math.floor(Math.random() * 100) * tertutup);
    }
  }
}
