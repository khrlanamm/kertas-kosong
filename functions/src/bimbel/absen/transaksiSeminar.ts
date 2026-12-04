/**
 * Lapisan Firestore untuk `absen` SEMINAR (tanpa `pertemuanId`; kontrak 8.6 bagian seminar, A-112 sampai A-116). Keputusan ada
 * di `seminar.ts`; di sini hanya membaca dokumen, memanggil keputusan, dan menulis hasilnya.
 *
 * Alur `jalankanAbsenSeminar`:
 * 1. Pemeriksaan awal (langkah 3 sampai 6) dengan SATU pembacaan biasa (program, pendaftar, profil pemanggil): orang luar, absen
 *    tertutup, belum daftar, atau belum diterima ditolak tanpa transaksi dan tanpa menyentuh rahasia atau `coba`.
 * 2. SATU transaksi yang HANYA membaca `program/{pid}/rahasia/kunci` dan `program/{pid}/pendaftar/{uid}`. Dokumen program sengaja
 *    tidak dibaca: pendaftar di tempat menaikkan `jumlahPendaftar` di dokumen itu, dan transaksi absen tidak boleh berebut
 *    kuncinya. Yang ditulis hanya pendaftar milik pemanggil (`hadir`, `coba`); `diperbarui` pendaftar tidak disentuh (data
 *    pendaftaran tidak berubah).
 * 3. Kode 6 digit salah: `coba` ditulis dan transaksi commit; galatnya dikembalikan sebagai nilai dan dilempar pemanggil SETELAH
 *    commit (lemparan di dalam transaksi membatalkan penulisan `coba`). Pola yang sama dengan `transaksi.ts`.
 */
import { FieldValue, Timestamp, type DocumentData, type DocumentReference, type DocumentSnapshot, type Firestore, type Transaction } from "firebase-admin/firestore";
import { bungkusTransaksi, idDokumen } from "../../akses.js";
import type { KeadaanCoba } from "../batasCoba.js";
import type { JenisKode } from "../kodeJendela.js";
import { refProgram } from "../program/umum.js";
import { DOKUMEN_KUNCI, KOLEKSI, type KeluaranAbsenSeminar, type StatusAbsen } from "../skema.js";
import type { GalatAbsen } from "./murni.js";
import { periksaPrasyaratSeminar, putuskanAbsenSeminar } from "./seminar.js";
import { jalankanMentah } from "./transaksi.js";

const dok = (s: DocumentSnapshot): DocumentData | null => (s.exists ? (s.data() ?? null) : null);

/** `program/{pid}/rahasia/kunci`: rahasia absen seminar (server saja; tidak ada rule yang cocok). */
export function refRahasiaSeminar(db: Firestore, programId: string): DocumentReference<DocumentData> {
  return refProgram(db, programId).collection(KOLEKSI.rahasia).doc(DOKUMEN_KUNCI);
}

/** `program/{pid}/pendaftar/{uid}`. */
export function refPendaftarSeminar(db: Firestore, programId: string, uid: string): DocumentReference<DocumentData> {
  return refProgram(db, programId).collection(KOLEKSI.pendaftar).doc(idDokumen(uid, "uid"));
}

/** Isi `pendaftar.coba` (bentuk `CobaSeminar`: `DokCoba` tanpa `uid`). */
export function dokCobaSeminar(k: KeadaanCoba, sekarangMs: number): DocumentData {
  return {
    bukaKe: k.bukaKe,
    gagalBeruntun: k.gagalBeruntun,
    totalTebakan: k.totalTebakan,
    jumlahKunci: k.jumlahKunci,
    sampai: k.sampaiMs === null ? null : Timestamp.fromMillis(k.sampaiMs),
    terakhir: Timestamp.fromMillis(sekarangMs),
  };
}

export interface MasukanAbsenSeminar {
  uid: string;
  programId: string;
  /** Hasil `bentukMasukan`: token apa adanya atau kode yang sudah dinormalkan. */
  bentuk: { jenis: JenisKode; nilai: string };
}

export type HasilJalankanAbsenSeminar = { jenis: "galat"; galat: GalatAbsen } | { jenis: "selesai"; keluaran: KeluaranAbsenSeminar };

type HasilTransaksi = { jenis: "galat"; galat: GalatAbsen } | { jenis: "selesai"; status: StatusAbsen; waktuMs: number; sekarangMs: number };

async function isiTransaksi(tx: Transaction, db: Firestore, m: MasukanAbsenSeminar): Promise<HasilTransaksi> {
  const sekarang = Date.now();
  const rahasia = refRahasiaSeminar(db, m.programId);
  const pendaftar = refPendaftarSeminar(db, m.programId, m.uid);
  const [sRahasia, sPendaftar] = await tx.getAll(rahasia, pendaftar);
  const keputusan = putuskanAbsenSeminar({ sekarangMs: sekarang, bentuk: m.bentuk, rahasia: dok(sRahasia), pendaftar: dok(sPendaftar) });

  switch (keputusan.jenis) {
    case "tolak":
      return { jenis: "galat", galat: keputusan.galat };
    case "catatSalah":
      tx.update(pendaftar, { coba: dokCobaSeminar(keputusan.coba, sekarang) });
      return { jenis: "galat", galat: keputusan.galat };
    case "sudahAbsen":
      return { jenis: "selesai", status: "sudahAbsen", waktuMs: keputusan.waktuMs ?? sekarang, sekarangMs: sekarang };
    case "berhasil":
      tx.update(pendaftar, {
        hadir: { waktu: FieldValue.serverTimestamp(), cara: keputusan.cara, olehUid: null },
        coba: FieldValue.delete(),
      });
      return { jenis: "selesai", status: "berhasil", waktuMs: sekarang, sekarangMs: sekarang };
  }
}

/**
 * Jalankan `absen` seminar untuk satu pemanggil (langkah 3 sampai akhir). Langkah 1 (login terverifikasi) dan 2 (id dan bentuk
 * kode) dikerjakan pengendali. Mengembalikan galat sebagai nilai (`jenis: "galat"`); pemanggil melemparnya.
 */
export async function jalankanAbsenSeminar(db: Firestore, m: MasukanAbsenSeminar): Promise<HasilJalankanAbsenSeminar> {
  const [sProgram, sPendaftar, sProfil] = await db.getAll(
    refProgram(db, m.programId),
    refPendaftarSeminar(db, m.programId, m.uid),
    db.collection(KOLEKSI.pengguna).doc(idDokumen(m.uid, "uid")),
  );
  const galat = periksaPrasyaratSeminar({ sekarangMs: Date.now(), program: dok(sProgram), pendaftar: dok(sPendaftar), profil: dok(sProfil) });
  if (galat !== null) return { jenis: "galat", galat };

  const hasil = await bungkusTransaksi(() => jalankanMentah(db, (tx) => isiTransaksi(tx, db, m)));
  if (hasil.jenis === "galat") return hasil;
  return { jenis: "selesai", keluaran: { status: hasil.status, waktuMs: hasil.waktuMs, sekarangMs: hasil.sekarangMs } };
}
