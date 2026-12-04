/**
 * Lapisan Firestore untuk `absen` (kontrak bagian 8.6, 9, 13). Keputusan ada di `murni.ts`; di sini hanya membaca dokumen,
 * memanggil `putuskanAbsen`, menulis hasilnya, dan menghitung peringkat.
 *
 * Alur `jalankanAbsen`:
 * 1. Pra-periksa (langkah 3 sampai 5 kontrak) dengan pembacaan biasa: orang luar atau absen tertutup ditolak tanpa
 *    transaksi, tanpa membaca rahasia atau `coba`.
 * 2. SATU transaksi: baca semua dokumen (pertemuan, program, rahasia, coba, keanggotaan, absen, skor, abstrak), putuskan
 *    ulang dengan keadaan itu, lalu tulis. Hanya dokumen milik pengguna yang ditulis (`absen`, `skor`, `coba`); `abstrak`
 *    hanya dibaca (A-108).
 * 3. Kode 6 digit salah: `coba` ditulis dan transaksi commit; galatnya dilempar pemanggil SETELAH commit (hasil
 *    transaksi berupa nilai `galat`, bukan lemparan, karena lemparan membatalkan penulisan `coba`).
 * 4. Peringkat dihitung setelah commit dengan `count()` paling lama `BATAS_WAKTU_PERINGKAT_MS`; kegagalannya atau
 *    keterlambatannya tidak menggagalkan absen.
 */
import {
  FieldValue,
  Timestamp,
  type DocumentData,
  type DocumentReference,
  type DocumentSnapshot,
  type Firestore,
  type Transaction,
} from "firebase-admin/firestore";
import * as logger from "firebase-functions/logger";
import { HttpsError } from "firebase-functions/v2/https";
import { bungkusTransaksi, idDokumen } from "../../akses.js";
import type { KeadaanCoba } from "../batasCoba.js";
import type { JenisKode } from "../kodeJendela.js";
import { kodeGalat } from "../daftar/bersihkan.js";
import { refProgram } from "../program/umum.js";
import { DOKUMEN_KUNCI, KONFIGURASI_FUNGSI, KOLEKSI, type KeluaranAbsen, type StatusAbsen } from "../skema.js";
import { hasilSudahAbsen, periksaPrasyarat, putuskanAbsen, type GalatAbsen } from "./murni.js";

// ---------------------------------------------------------------------------------------------
// Penjalan transaksi
// ---------------------------------------------------------------------------------------------

/**
 * Percobaan ulang SDK untuk satu putaran transaksi (ABORTED). Sama dengan bawaan SDK (5), dibuat eksplisit supaya anggaran
 * waktunya bisa diuji: jeda backoff kumulatif sekitar 8 detik (12 detik terburuk dengan jitter).
 */
export const OPSI_TRANSAKSI_ABSEN = { maxAttempts: 5 } as const;

/** Paling banyak putaran satu transaksi yang ditutup Firestore karena rebutan (di luar percobaan ulang bawaan SDK). */
const PERCOBAAN_TERTUTUP = 4;

/**
 * Putaran ulang baru TIDAK dimulai lagi setelah setengah timeout fungsi `absen` (15 detik): satu putaran penuh masih bisa makan
 * sekitar 12 detik, jadi putaran terakhir pun selesai sebelum fungsi dihentikan dan klien menerima `aborted` yang bisa
 * diulang, bukan `deadline-exceeded`.
 */
export const TENGGAT_ULANG_MS = (KONFIGURASI_FUNGSI.absen.timeoutSeconds * 1000) / 2;

const jeda = (ms: number) => new Promise<void>((selesai) => setTimeout(selesai, ms));

/**
 * Transaksi ditutup karena rebutan: INVALID_ARGUMENT "Transaction is invalid or closed". SDK tidak mengulang galat ini
 * sendiri, padahal emulator melaporkan rebutan dokumen begini; isi transaksi di sini aman diulang dari awal.
 */
export function transaksiTertutup(galat: unknown): boolean {
  if (typeof galat !== "object" || galat === null) return false;
  const { code, message } = galat as { code?: unknown; message?: unknown };
  return (code === 3 || code === "invalid-argument") && typeof message === "string" && /transaction is invalid or closed/i.test(message);
}

/** ALREADY_EXISTS Firestore (gRPC 6) dari `tx.create` yang bentrok. */
export function galatSudahAda(galat: unknown): boolean {
  if (typeof galat !== "object" || galat === null) return false;
  const kode = (galat as { code?: unknown }).code;
  return kode === 6 || kode === "already-exists" || kode === "ALREADY_EXISTS";
}

/**
 * Jalankan transaksi (SDK mengulang ABORTED sampai `OPSI_TRANSAKSI_ABSEN.maxAttempts` kali) dan ulangi yang ditutup karena
 * rebutan, selama belum lewat `PERCOBAAN_TERTUTUP` putaran dan `TENGGAT_ULANG_MS`. Tanpa pemetaan galat kontrak: pemanggil
 * membungkusnya dengan `bungkusTransaksi` (atau memakai `jalankanTransaksi`).
 */
export async function jalankanMentah<T>(db: Firestore, fn: (tx: Transaction) => Promise<T>): Promise<T> {
  const mulai = Date.now();
  for (let percobaan = 1; ; percobaan += 1) {
    try {
      return await db.runTransaction(fn, OPSI_TRANSAKSI_ABSEN);
    } catch (galat) {
      if (!transaksiTertutup(galat)) throw galat;
      if (percobaan >= PERCOBAAN_TERTUTUP || Date.now() - mulai >= TENGGAT_ULANG_MS) {
        throw new HttpsError("aborted", "Server sedang sibuk. Coba lagi.");
      }
      await jeda(30 * percobaan + Math.floor(Math.random() * 30));
    }
  }
}

/** `jalankanMentah` dengan pemetaan galat kontrak: ABORTED menjadi `aborted` ("Server sedang sibuk. Coba lagi."). */
export function jalankanTransaksi<T>(db: Firestore, fn: (tx: Transaction) => Promise<T>): Promise<T> {
  return bungkusTransaksi(() => jalankanMentah(db, fn));
}

// ---------------------------------------------------------------------------------------------
// absen
// ---------------------------------------------------------------------------------------------

export interface MasukanAbsen {
  uid: string;
  programId: string;
  pertemuanId: string;
  /** Kelas, mapel, dan fase dari id pertemuan. */
  kelas: string;
  mapel: string;
  fase: number;
  /** Hasil `bentukMasukan`: token apa adanya atau kode yang sudah dinormalkan. */
  bentuk: { jenis: JenisKode; nilai: string };
}

export type HasilJalankanAbsen = { jenis: "galat"; galat: GalatAbsen } | { jenis: "selesai"; keluaran: KeluaranAbsen };

type HasilTransaksi =
  | { jenis: "galat"; galat: GalatAbsen }
  | { jenis: "selesai"; status: StatusAbsen; poin: number; lintas: boolean; totalPoin: number; waktuMs: number; sekarangMs: number };

function rujukan(db: Firestore, programId: string, pertemuanId: string, uidMentah: string) {
  const uid = idDokumen(uidMentah, "uid");
  const program = refProgram(db, programId);
  const pertemuan = program.collection(KOLEKSI.pertemuan).doc(pertemuanId);
  return {
    program,
    pertemuan,
    rahasia: pertemuan.collection(KOLEKSI.rahasia).doc(DOKUMEN_KUNCI),
    coba: pertemuan.collection(KOLEKSI.coba).doc(uid),
    anggota: db.collection(KOLEKSI.keanggotaan).doc(uid),
    absen: program.collection(KOLEKSI.absen).doc(`${pertemuanId}_${uid}`),
    skor: program.collection(KOLEKSI.skor).doc(uid),
    /** `abstrak/{pertemuanId}_{uid}`: hanya dibaca (A-108), tidak pernah ditulis di sini. */
    abstrak: program.collection(KOLEKSI.abstrak).doc(`${pertemuanId}_${uid}`),
    pengguna: db.collection(KOLEKSI.pengguna).doc(uid),
  };
}

const dok = (s: DocumentSnapshot): DocumentData | null => (s.exists ? (s.data() ?? null) : null);

function dokCoba(uid: string, k: KeadaanCoba, sekarangMs: number): DocumentData {
  return {
    uid,
    bukaKe: k.bukaKe,
    gagalBeruntun: k.gagalBeruntun,
    totalTebakan: k.totalTebakan,
    jumlahKunci: k.jumlahKunci,
    sampai: k.sampaiMs === null ? null : Timestamp.fromMillis(k.sampaiMs),
    terakhir: Timestamp.fromMillis(sekarangMs),
  };
}

/** Langkah 3 sampai 5 dengan pembacaan biasa (tanpa kunci). `uji` dipakai transaksi untuk ikut membaca profil admin. */
async function praPeriksa(db: Firestore, m: MasukanAbsen): Promise<{ galat: GalatAbsen | null; uji: boolean }> {
  const r = rujukan(db, m.programId, m.pertemuanId, m.uid);
  const sekarangMs = Date.now();
  const [program, anggota, pertemuan] = await db.getAll(r.program, r.anggota, r.pertemuan);
  const uji = program.exists && program.get("uji") === true;
  const profil = uji ? await r.pengguna.get() : null;
  const hasil = periksaPrasyarat({
    programId: m.programId,
    kelasPertemuan: m.kelas,
    sekarangMs,
    program: dok(program),
    pertemuan: dok(pertemuan),
    anggota: dok(anggota),
    profil: profil === null ? null : dok(profil),
  });
  return { galat: hasil.ok ? null : hasil.galat, uji };
}

async function isiTransaksi(tx: Transaction, db: Firestore, m: MasukanAbsen, uji: boolean): Promise<HasilTransaksi> {
  const sekarang = Date.now();
  const r = rujukan(db, m.programId, m.pertemuanId, m.uid);
  // Semua bacaan dulu (syarat transaksi Firestore), satu putaran jaringan. `abstrak` dibaca di transaksi yang sama supaya
  // penerimaan abstrak yang bersamaan dengan absen tidak bisa sama-sama lolos (A-108).
  const daftar: DocumentReference[] = [r.program, r.pertemuan, r.rahasia, r.coba, r.anggota, r.absen, r.skor, r.abstrak];
  if (uji) daftar.push(r.pengguna);
  const s = await tx.getAll(...daftar);

  const keputusan = putuskanAbsen({
    uid: m.uid,
    programId: m.programId,
    pertemuanId: m.pertemuanId,
    mapel: m.mapel,
    fase: m.fase,
    kelasPertemuan: m.kelas,
    sekarangMs: sekarang,
    bentuk: m.bentuk,
    program: dok(s[0]),
    pertemuan: dok(s[1]),
    rahasia: dok(s[2]),
    coba: dok(s[3]),
    anggota: dok(s[4]),
    absen: dok(s[5]),
    skor: dok(s[6]),
    abstrak: dok(s[7]),
    profil: uji ? dok(s[8]) : null,
  });

  switch (keputusan.jenis) {
    case "tolak":
      return { jenis: "galat", galat: keputusan.galat };
    case "catatSalah":
      tx.set(r.coba, dokCoba(m.uid, keputusan.coba, sekarang));
      return { jenis: "galat", galat: keputusan.galat };
    case "sudahAbsen":
      return { jenis: "selesai", status: "sudahAbsen", ...keputusan.hasil, sekarangMs: sekarang };
    case "berhasil": {
      const t = keputusan.tulis;
      tx.create(r.absen, { ...t.absen, waktu: FieldValue.serverTimestamp() });
      if (t.skor.ada) {
        tx.update(r.skor, {
          poin: t.skor.baru.poin,
          hadir: t.skor.baru.hadir,
          lintas: t.skor.baru.lintas,
          kelas: t.skor.kelas,
          diperbarui: FieldValue.serverTimestamp(),
        });
      } else {
        tx.set(r.skor, {
          uid: m.uid,
          nama: t.skor.nama,
          kelas: t.skor.kelas,
          poin: t.skor.baru.poin,
          hadir: t.skor.baru.hadir,
          lintas: t.skor.baru.lintas,
          bonus: 0,
          abstrak: 0,
          hadiah: 0,
          koreksi: 0,
          ...(t.skor.uji ? { uji: true } : {}),
          diperbarui: FieldValue.serverTimestamp(),
        });
      }
      if (t.resetCoba !== null) tx.set(r.coba, dokCoba(m.uid, t.resetCoba, sekarang));
      return { jenis: "selesai", status: "berhasil", poin: t.poinDasar, lintas: t.lintas, totalPoin: t.skor.baru.poin, waktuMs: sekarang, sekarangMs: sekarang };
    }
  }
}

/** Dokumen absen sudah ada (dibuat transaksi lain): baca ulang dan kembalikan `sudahAbsen`; null bila ternyata hilang. */
async function bacaSudahAbsen(db: Firestore, m: MasukanAbsen): Promise<HasilTransaksi | null> {
  const r = rujukan(db, m.programId, m.pertemuanId, m.uid);
  const [absen, skor] = await db.getAll(r.absen, r.skor);
  const dokAbsen = dok(absen);
  if (dokAbsen === null) return null;
  const sekarang = Date.now();
  return { jenis: "selesai", status: "sudahAbsen", ...hasilSudahAbsen(dokAbsen, dok(skor), sekarang), sekarangMs: sekarang };
}

async function transaksiAbsen(db: Firestore, m: MasukanAbsen, uji: boolean): Promise<HasilTransaksi> {
  for (let kali = 1; ; kali += 1) {
    try {
      return await jalankanMentah(db, (tx) => isiTransaksi(tx, db, m, uji));
    } catch (galat) {
      // `ALREADY_EXISTS` dari `tx.create(absen)`: klik ganda serentak. Bukan galat bagi peserta: kembalikan sudahAbsen.
      if (!galatSudahAda(galat)) throw galat;
      const ada = await bacaSudahAbsen(db, m);
      if (ada !== null) return ada;
      if (kali >= 3) throw galat;
    }
  }
}

/** Paling lama menunggu `count()` peringkat; lewat dari ini absen tetap berhasil dengan peringkat cadangan 1 (A-81). */
export const BATAS_WAKTU_PERINGKAT_MS = 2000;

/**
 * Peringkat = 1 + jumlah skor program dengan `poin` lebih besar (`count()` Admin SDK; seri berarti peringkat sama, A-61).
 * Dihitung setelah commit; bila gagal atau lebih lama dari `BATAS_WAKTU_PERINGKAT_MS`, absen tetap berhasil dan dipakai nilai
 * terbaik (1). Log hanya memuat id program dan kode galat: pesan galat Firestore bisa memuat jalur dokumen yang berisi uid.
 */
export async function hitungPeringkat(db: Firestore, programId: string, totalPoin: number): Promise<number> {
  let pewaktu: ReturnType<typeof setTimeout> | undefined;
  try {
    const hitung = refProgram(db, programId).collection(KOLEKSI.skor).where("poin", ">", totalPoin).count().get();
    // Bila kalah balapan lalu menolak belakangan, penolakannya tidak boleh menjadi galat tanpa penangkap.
    hitung.catch(() => undefined);
    const batas = new Promise<never>((_, tolak) => {
      pewaktu = setTimeout(() => tolak(Object.assign(new Error("peringkat lewat batas waktu"), { code: "batas-waktu" })), BATAS_WAKTU_PERINGKAT_MS);
    });
    const hasil = await Promise.race([hitung, batas]);
    const lebih = hasil.data().count;
    if (typeof lebih === "number" && Number.isSafeInteger(lebih) && lebih >= 0) return lebih + 1;
    logger.warn("absen: hitungan peringkat tidak berbentuk bilangan, dipakai peringkat 1", { programId });
  } catch (galat) {
    logger.warn("absen: peringkat gagal dihitung, dipakai peringkat 1", { programId, kode: kodeGalat(galat) });
  } finally {
    clearTimeout(pewaktu);
  }
  return 1;
}

/**
 * Jalankan `absen` untuk satu pemanggil (kontrak 8.6 langkah 3 sampai akhir). Langkah 1 (login terverifikasi) dan 2 (id dan
 * bentuk kode) dikerjakan pengendali. Mengembalikan galat sebagai nilai (`jenis: "galat"`); pemanggil melemparnya.
 */
export async function jalankanAbsen(db: Firestore, m: MasukanAbsen): Promise<HasilJalankanAbsen> {
  const pra = await praPeriksa(db, m);
  if (pra.galat !== null) return { jenis: "galat", galat: pra.galat };

  const hasil = await bungkusTransaksi(() => transaksiAbsen(db, m, pra.uji));
  if (hasil.jenis === "galat") return hasil;

  const peringkat = await hitungPeringkat(db, m.programId, hasil.totalPoin);
  return {
    jenis: "selesai",
    keluaran: {
      status: hasil.status,
      poin: hasil.poin,
      lintas: hasil.lintas,
      totalPoin: hasil.totalPoin,
      peringkat,
      waktuMs: hasil.waktuMs,
      sekarangMs: hasil.sekarangMs,
    },
  };
}

