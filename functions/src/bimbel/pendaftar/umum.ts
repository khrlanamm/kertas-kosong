/**
 * Pembantu bersama `putuskan`, `bagiKelas`, dan `aturSlot` (kontrak bagian 8.5).
 *
 * Hampir semuanya MURNI (tanpa Firestore, tanpa jam) supaya cabang-cabangnya bisa diuji unit tanpa emulator:
 * rencana satu keputusan, pembagian kelas seimbang, susunan dan pembersihan slot, himpunan mapel staf, peringatan
 * penempatan, dan kolam kerja berbatas. Hanya `refPendaftar`, `refKeanggotaan`, dan `koleksiSlot` yang menyentuh Firestore
 * (cuma menyusun referensi). `petakanTransaksiTertutup` juga dipakai `simpan` dan `buatPertemuan`.
 */
import { type CollectionReference, type DocumentData, type DocumentReference, type Firestore } from "firebase-admin/firestore";
import { HttpsError } from "firebase-functions/v2/https";
import { bebasDuplikat, idDokumen } from "../../akses.js";
import { refProgram } from "../program/umum.js";
import { peranValid } from "../peran.js";
import { BATAS, KOLEKSI, ENUM, namaTampil, type Peran, type StatusPendaftar } from "../skema.js";

// ---------------------------------------------------------------------------------------------
// Referensi dokumen
// ---------------------------------------------------------------------------------------------

export function refPendaftar(db: Firestore, programId: string, uid: string): DocumentReference<DocumentData> {
  return refProgram(db, programId).collection(KOLEKSI.pendaftar).doc(idDokumen(uid, "uid"));
}

export function refKeanggotaan(db: Firestore, uid: string): DocumentReference<DocumentData> {
  return db.collection(KOLEKSI.keanggotaan).doc(idDokumen(uid, "uid"));
}

export function koleksiSlot(db: Firestore, programId: string): CollectionReference<DocumentData> {
  return refProgram(db, programId).collection(KOLEKSI.slot);
}

// ---------------------------------------------------------------------------------------------
// Pembacaan data pendaftar yang longgar (dokumen lama atau seed bisa tidak lengkap)
// ---------------------------------------------------------------------------------------------

/** Peran pendaftar: kosong atau tidak dikenal dibaca `peserta` (kontrak bagian 4.2). */
export function peranDari(pendaftar: DocumentData | undefined): Peran {
  const p = pendaftar?.peran;
  return peranValid(p) ? p : "peserta";
}

/** Status pendaftar; nilai tak dikenal dibaca `menunggu` (paling hati-hati: tidak memberi akses). */
export function statusDari(pendaftar: DocumentData | undefined): StatusPendaftar {
  const s = pendaftar?.status;
  return (ENUM.statusPendaftar as readonly unknown[]).includes(s) ? (s as StatusPendaftar) : "menunggu";
}

/** Kelas pendaftar atau keanggotaan: teks tak kosong, selain itu null. */
export function kelasDari(dokumen: DocumentData | undefined): string | null {
  const k = dokumen?.kelas;
  return typeof k === "string" && k !== "" ? k : null;
}

/** Nama lengkap dari `pendaftar.data.nama` (dipotong ke batas), atau `cadangan` bila kosong. */
export function namaLengkap(pendaftar: DocumentData | undefined, cadangan: string): string {
  const n = pendaftar?.data?.nama;
  const teks = typeof n === "string" ? n.trim() : "";
  return teks === "" ? cadangan : teks.slice(0, BATAS.namaMaks);
}

/** Daftar id kelas program yang sah (teks), tanpa unsur aneh. */
export function kelasProgram(program: DocumentData): string[] {
  return Array.isArray(program.kelas) ? program.kelas.filter((k): k is string => typeof k === "string" && k !== "") : [];
}

/** Pendaftar ini belum punya kelas yang masih ada di program: kelasnya kosong, atau sudah dibuang dari struktur (A-212). */
export function belumBerkelas(pendaftar: DocumentData | undefined, kelas: readonly string[]): boolean {
  const k = kelasDari(pendaftar);
  return k === null || !kelas.includes(k);
}

/** Angka terhingga dari kolom penghitung, selain itu 0. */
export function angkaAman(v: unknown): number {
  return typeof v === "number" && Number.isFinite(v) ? v : 0;
}

// ---------------------------------------------------------------------------------------------
// Rencana satu keputusan `putuskan`
// ---------------------------------------------------------------------------------------------

export interface MasukanRencanaPutusan {
  /** Jenis program. Seminar: hanya status dan penghitung; tanpa keanggotaan, slot, kelas, dan skor. */
  jenis: "bimbel" | "seminar";
  peran: Peran;
  statusLama: StatusPendaftar;
  kelasLama: string | null;
  statusBaru: StatusPendaftar;
  /** Kelas dari masukan: `undefined` = tidak dikirim, `null` = tanpa kelas. */
  kelasMasukan: string | null | undefined;
  /** `program.kelas`. */
  kelasProgram: readonly string[];
}

export interface RencanaPutusan {
  /** Kelas akhir pendaftar, keanggotaan, dan skor. Selalu null kecuali peserta bimbel `diterima`. */
  kelasAkhir: string | null;
  /** Perubahan penghitung peran: -1 bila baru `ditolak`, +1 bila keluar dari `ditolak`, selain itu 0. */
  deltaPenghitung: -1 | 0 | 1;
  /** Keluar dari `ditolak`: kuota diperiksa lagi. */
  periksaKuota: boolean;
  /** Keanggotaan harus ada dan menunjuk program ini (kunci diambil lewat `putusanKunci`). */
  perluKunci: boolean;
  hapusKeanggotaan: boolean;
  /** Staf yang tidak `diterima` keluar dari semua slot (invarian 13). */
  keluarkanDariSlot: boolean;
  hapusSkor: boolean;
  bangunSkor: boolean;
  /** Peserta yang tidak `diterima`: periksa apakah punya absen (hanya untuk peringatan). */
  cekAbsen: boolean;
}

export type HasilRencanaPutusan = { galat: string } | { rencana: RencanaPutusan };

/**
 * Putuskan akibat satu keputusan dari keadaan sekarang. Murni. Keadaan akhir bersifat mutlak: hasilnya hanya bergantung
 * pada status baru (dan kelas), bukan pada berapa kali diminta; penghitung hanya berubah saat masuk atau keluar `ditolak`.
 */
export function rencanaPutusan(m: MasukanRencanaPutusan): HasilRencanaPutusan {
  const bimbel = m.jenis === "bimbel";
  const peserta = m.peran === "peserta";
  const diterima = m.statusBaru === "diterima";

  let kelasAkhir: string | null = null;
  if (bimbel && peserta && diterima) {
    if (m.kelasMasukan === undefined) {
      // Tidak dikirim: kelas yang ada dipertahankan selama masih dikenal.
      kelasAkhir = m.kelasLama !== null && m.kelasProgram.includes(m.kelasLama) ? m.kelasLama : null;
    } else if (m.kelasMasukan !== null) {
      if (!m.kelasProgram.includes(m.kelasMasukan)) return { galat: "Kelas tidak dikenal." };
      kelasAkhir = m.kelasMasukan;
    }
  }

  const masukDitolak = m.statusBaru === "ditolak" && m.statusLama !== "ditolak";
  const keluarDitolak = m.statusLama === "ditolak" && m.statusBaru !== "ditolak";
  return {
    rencana: {
      kelasAkhir,
      deltaPenghitung: masukDitolak ? -1 : keluarDitolak ? 1 : 0,
      periksaKuota: keluarDitolak,
      perluKunci: bimbel && m.statusBaru !== "ditolak",
      hapusKeanggotaan: bimbel && m.statusBaru === "ditolak",
      keluarkanDariSlot: bimbel && !peserta && !diterima,
      hapusSkor: bimbel && peserta && !diterima,
      bangunSkor: bimbel && peserta && diterima,
      cekAbsen: bimbel && peserta && !diterima,
    },
  };
}

// ---------------------------------------------------------------------------------------------
// Transaksi yang ditutup backend saat berebut kunci
// ---------------------------------------------------------------------------------------------

/** Pesan galat transaksi yang dibatalkan karena berebut dokumen (sama dengan yang dipetakan `bungkusTransaksi`). */
export const PESAN_SIBUK = "Server sedang sibuk. Coba lagi.";

/**
 * Transaksi yang ditutup backend di tengah jalan saat berebut kunci: emulator Firestore membalas INVALID_ARGUMENT "Transaction
 * is invalid or closed" pada pembacaan berikutnya, dan SDK tidak mengulangnya (hanya ABORTED yang diulang). Itu kegagalan
 * berebut dokumen yang sama dengan transaksi yang dibatalkan, bukan galat tak terduga.
 */
export function transaksiTertutup(galat: unknown): boolean {
  if (typeof galat !== "object" || galat === null) return false;
  const { code, message } = galat as { code?: unknown; message?: unknown };
  return (code === 3 || code === "invalid-argument") && typeof message === "string" && /transaction is invalid or closed/i.test(message);
}

/**
 * Jalankan `kerja` (satu `runTransaction`); transaksi yang ditutup backend dilaporkan sebagai `aborted`
 * ("Server sedang sibuk. Coba lagi.") seperti transaksi yang dibatalkan. Galat lain dan hasilnya diteruskan apa adanya.
 */
export async function petakanTransaksiTertutup<T>(kerja: () => Promise<T>): Promise<T> {
  try {
    return await kerja();
  } catch (galat) {
    if (transaksiTertutup(galat)) throw new HttpsError("aborted", PESAN_SIBUK);
    throw galat;
  }
}

// ---------------------------------------------------------------------------------------------
// Kolam kerja berbatas
// ---------------------------------------------------------------------------------------------

export type HasilKerja<R> = { ok: true; nilai: R } | { ok: false; galat: unknown };

/**
 * Jalankan `kerja` untuk setiap butir dengan paling banyak `batas` yang berjalan serentak. Hasil berurutan seperti
 * `daftar`. Galat satu butir dicatat di hasilnya dan TIDAK menghentikan butir lain (tidak ada pekerjaan yatim).
 */
export async function jalankanBerbatas<T, R>(
  daftar: readonly T[],
  batas: number,
  kerja: (butir: T, indeks: number) => Promise<R>,
): Promise<HasilKerja<R>[]> {
  const hasil = new Array<HasilKerja<R>>(daftar.length);
  let berikut = 0;
  const pekerja = async (): Promise<void> => {
    for (;;) {
      const i = berikut++;
      if (i >= daftar.length) return;
      try {
        hasil[i] = { ok: true, nilai: await kerja(daftar[i], i) };
      } catch (galat) {
        hasil[i] = { ok: false, galat };
      }
    }
  };
  const jumlah = Math.min(Math.max(1, Math.floor(batas)), daftar.length);
  await Promise.all(Array.from({ length: jumlah }, pekerja));
  return hasil;
}

// ---------------------------------------------------------------------------------------------
// bagiKelas
// ---------------------------------------------------------------------------------------------

/** Calon peserta yang belum berkelas: urutan pendaftaran. */
export interface CalonKelas {
  uid: string;
  /** Milidetik `pendaftar.dibuat`; 0 bila hilang. */
  dibuatMs: number;
}

/** Urutkan menurut waktu pendaftaran lalu uid. Tidak mengubah masukan. */
export function urutkanCalon<T extends CalonKelas>(calon: readonly T[]): T[] {
  return [...calon].sort((a, b) => a.dibuatMs - b.dibuatMs || (a.uid < b.uid ? -1 : a.uid > b.uid ? 1 : 0));
}

/**
 * Bagi `calon` (sudah berurutan) ke `kelas` secara seimbang: tiap calon masuk ke kelas yang saat itu paling sedikit
 * pesertanya (hitungan awal `sudah` ikut dihitung); seri dimenangkan kelas yang lebih dulu di `kelas`. Mengembalikan
 * `uid -> kelas`. Kelas kosong menghasilkan peta kosong.
 */
export function bagiSeimbang(
  kelas: readonly string[],
  sudah: Readonly<Record<string, number>>,
  calon: readonly string[],
): Map<string, string> {
  const hasil = new Map<string, string>();
  if (kelas.length === 0) return hasil;
  const hitung = kelas.map((k) => Math.max(0, sudah[k] ?? 0));
  for (const uid of calon) {
    let pilih = 0;
    for (let i = 1; i < kelas.length; i++) if (hitung[i] < hitung[pilih]) pilih = i;
    hasil.set(uid, kelas[pilih]);
    hitung[pilih] += 1;
  }
  return hasil;
}

// ---------------------------------------------------------------------------------------------
// Slot: anggota, pembersihan, himpunan mapel, penempatan
// ---------------------------------------------------------------------------------------------

export type PeranStaf = "tentor" | "fasilitator";

export interface AnggotaSlotData {
  uid: string;
  nama: string;
}

/** Satu dokumen slot beserta id-nya. */
export interface BerkasSlot {
  id: string;
  data: DocumentData;
}

/** Larik peta anggota (`tentor` atau `fasilitator`) yang sah: hanya unsur ber-`uid` teks. */
function petaAnggota(slot: DocumentData, peran: PeranStaf): AnggotaSlotData[] {
  const mentah: unknown = slot[peran];
  if (!Array.isArray(mentah)) return [];
  const hasil: AnggotaSlotData[] = [];
  for (const x of mentah) {
    if (typeof x !== "object" || x === null) continue;
    const { uid, nama } = x as { uid?: unknown; nama?: unknown };
    if (typeof uid !== "string" || uid === "") continue;
    hasil.push({ uid, nama: typeof nama === "string" && nama !== "" ? nama : uid });
  }
  return hasil;
}

/**
 * Anggota slot untuk satu peran, tanpa duplikat. Urutan mengikuti `{peran}Uid`, lalu uid yang hanya ada di larik peta.
 * Nama diambil dari larik peta (cadangan: uid). Dokumen yang `*Uid`-nya tidak sama dengan larik petanya (rusak)
 * tetap terbaca utuh dan menjadi konsisten saat ditulis ulang.
 */
export function anggotaSlot(slot: DocumentData, peran: PeranStaf): AnggotaSlotData[] {
  const peta = petaAnggota(slot, peran);
  const nama = new Map(peta.map((a) => [a.uid, a.nama]));
  const mentahUid: unknown = slot[`${peran}Uid`];
  const urut = Array.isArray(mentahUid) ? mentahUid.filter((u): u is string => typeof u === "string" && u !== "") : [];
  const hasil: AnggotaSlotData[] = [];
  const lihat = new Set<string>();
  for (const uid of [...urut, ...peta.map((a) => a.uid)]) {
    if (lihat.has(uid)) continue;
    lihat.add(uid);
    hasil.push({ uid, nama: nama.get(uid) ?? uid });
  }
  return hasil;
}

/** Uid anggota slot untuk satu peran (urutan seperti `anggotaSlot`). */
export function uidDiSlot(slot: DocumentData, peran: PeranStaf): string[] {
  return anggotaSlot(slot, peran).map((a) => a.uid);
}

/** Bidang slot yang ditulis: larik peta dan larik `*Uid` selalu berasal dari daftar yang sama. */
export interface BidangAnggotaSlot {
  tentor: AnggotaSlotData[];
  tentorUid: string[];
  fasilitator: AnggotaSlotData[];
  fasilitatorUid: string[];
}

/** Susun bidang slot dari dua daftar anggota. Larik `*Uid` persis sama dengan uid larik petanya. */
export function bidangSlot(tentor: readonly AnggotaSlotData[], fasilitator: readonly AnggotaSlotData[]): BidangAnggotaSlot {
  return {
    tentor: tentor.map((a) => ({ uid: a.uid, nama: a.nama })),
    tentorUid: tentor.map((a) => a.uid),
    fasilitator: fasilitator.map((a) => ({ uid: a.uid, nama: a.nama })),
    fasilitatorUid: fasilitator.map((a) => a.uid),
  };
}

/** Apakah `uid` tercantum sebagai tentor atau fasilitator di slot ini. */
export function adaDiSlot(slot: DocumentData, uid: string): boolean {
  return uidDiSlot(slot, "tentor").includes(uid) || uidDiSlot(slot, "fasilitator").includes(uid);
}

/** Bidang slot setelah `uid` dikeluarkan dari kedua peran. Urutan anggota lain tetap. */
export function keluarkanDariSlot(slot: DocumentData, uid: string): BidangAnggotaSlot {
  return bidangSlot(
    anggotaSlot(slot, "tentor").filter((a) => a.uid !== uid),
    anggotaSlot(slot, "fasilitator").filter((a) => a.uid !== uid),
  );
}

/**
 * Bidang slot setelah nama `uid` diganti `nama`, atau null bila `uid` tidak ada di slot ini atau namanya sudah sama. Urutan,
 * `*Uid`, dan anggota lain tetap.
 */
export function gantiNamaSlot(slot: DocumentData, uid: string, nama: string): BidangAnggotaSlot | null {
  const tentor = anggotaSlot(slot, "tentor");
  const fasilitator = anggotaSlot(slot, "fasilitator");
  if (![...tentor, ...fasilitator].some((a) => a.uid === uid && a.nama !== nama)) return null;
  const ganti = (a: AnggotaSlotData): AnggotaSlotData => (a.uid === uid ? { uid, nama } : a);
  return bidangSlot(tentor.map(ganti), fasilitator.map(ganti));
}

/** Kelas sebuah slot: kolom `kelas`, cadangan bagian pertama id `{kelas}_{mapel}`. */
export function kelasSlot(slot: BerkasSlot): string {
  if (typeof slot.data.kelas === "string" && slot.data.kelas !== "") return slot.data.kelas;
  return slot.id.split("_")[0] ?? "";
}

/** Id mapel sebuah slot: kolom `mapel`, cadangan bagian kedua id `{kelas}_{mapel}`. Kosong bila tidak terbaca. */
export function mapelSlot(slot: BerkasSlot): string {
  if (typeof slot.data.mapel === "string" && slot.data.mapel !== "") return slot.data.mapel;
  return slot.id.split("_")[1] ?? "";
}

/**
 * Himpunan id mapel `uid` dari seluruh slot yang memuatnya (sebagai tentor atau fasilitator), terurut abjad supaya
 * hasilnya tidak bergantung urutan slot. `keanggotaan.mapel` selalu dihitung dari gabungan slot hasil akhir.
 */
export function mapelStaf(slot: readonly BerkasSlot[], uid: string): string[] {
  const hasil = new Set<string>();
  for (const s of slot) {
    if (!adaDiSlot(s.data, uid)) continue;
    const mapel = mapelSlot(s);
    if (mapel !== "") hasil.add(mapel);
  }
  return [...hasil].sort();
}

/** Dua larik teks sama persis (urutan ikut dihitung). */
export function samaLarik(a: unknown, b: readonly string[]): boolean {
  return Array.isArray(a) && a.length === b.length && a.every((x, i) => x === b[i]);
}

/** Nama staf di slot: nama lengkap bila menyetujui tampil di tim (`setuju.tampilTim`), selain itu nama singkat. */
export function namaDiSlot(pendaftar: DocumentData | undefined, cadangan: string): string {
  const lengkap = namaLengkap(pendaftar, cadangan);
  return pendaftar?.data?.setuju?.tampilTim === true ? lengkap : namaTampil(lengkap, "singkat");
}

export interface MasukanPenempatan {
  slotId: string;
  tentor: readonly string[];
  fasilitator: readonly string[];
}

/** Unsur unik dengan urutan kemunculan pertama. */
export const unik = <T>(daftar: readonly T[]): T[] => [...new Set(daftar)];

/**
 * Peringatan lunak penempatan (tidak memblokir; teks sama dengan `periksaPenempatan` di Dart):
 * slot dalam permintaan tanpa tentor; tentor yang ditempatkan di lebih dari satu slot; fasilitator yang memegang lebih
 * dari satu MAPEL (dua kelas satu mapel wajar). Dua yang terakhir dihitung dari gabungan seluruh slot hasil akhir
 * `slotAkhir` untuk orang yang disebut di permintaan. `nama`: uid ke nama untuk kalimat.
 */
export function peringatanPenempatan(m: {
  masukan: readonly MasukanPenempatan[];
  slotAkhir: readonly BerkasSlot[];
  nama: ReadonlyMap<string, string>;
}): string[] {
  const sebut = (uid: string) => m.nama.get(uid) ?? uid;
  const hasil: string[] = [];
  for (const s of m.masukan) {
    if (s.tentor.length === 0) hasil.push(`Slot ${s.slotId} belum punya tentor.`);
  }
  for (const uid of unik(m.masukan.flatMap((s) => [...s.tentor]))) {
    const ids = m.slotAkhir.filter((s) => uidDiSlot(s.data, "tentor").includes(uid)).map((s) => s.id);
    if (ids.length > 1) hasil.push(`${sebut(uid)} ditempatkan di ${ids.length} slot (${ids.join(", ")}).`);
  }
  for (const uid of unik(m.masukan.flatMap((s) => [...s.fasilitator]))) {
    const mapel = unik(m.slotAkhir.filter((s) => uidDiSlot(s.data, "fasilitator").includes(uid)).map(mapelSlot)).filter((x) => x !== "");
    if (mapel.length > 1) {
      hasil.push(`${sebut(uid)} memegang ${mapel.length} mapel (${mapel.join(", ")}); biasanya satu fasilitator untuk satu mapel.`);
    }
  }
  return hasil;
}

/**
 * Tolak duplikat dengan pesan kontrak ("Daftar memuat duplikat.") SEBELUM pemeriksaan bentuk masukan, tetapi hanya bila
 * daftar cukup berbentuk untuk dibandingkan (unsur teks, atau objek yang punya `kunci` teks). Daftar yang bentuknya
 * salah dibiarkan: `periksaMasukan` yang melaporkannya.
 */
export function bebasDuplikatBila(daftar: unknown, kunci?: string): void {
  if (!Array.isArray(daftar)) return;
  const bisaDibandingkan =
    kunci === undefined
      ? daftar.every((x) => typeof x === "string")
      : daftar.every((x) => typeof x === "object" && x !== null && typeof (x as Record<string, unknown>)[kunci] === "string");
  if (bisaDibandingkan) bebasDuplikat(daftar, kunci);
}

/** Potong teks panjang supaya muat di kolom keluaran (500 karakter). */
export function potongTeks(teks: string, maks = 500): string {
  return teks.length <= maks ? teks : `${teks.slice(0, maks - 1)}…`;
}
