import { FieldValue, getFirestore, type DocumentData, type DocumentReference, type Firestore } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { wajibAdmin, wajibMasuk, wajibTerverifikasi } from "../akses.js";
import type { Bucket } from "./kaskadeUid.js";
import { programBerakhir, type ProgramPeran } from "./peran.js";
import { muatProgram, ms } from "./program/umum.js";
import { periksaMasukan } from "./skema.js";
import { hapusOlahanProgram } from "../skorTryout.js";

/** Penghapusan data pendaftar ditolak: kode HttpsError dan pesan kontrak. */
export interface GalatHapusPendaftar {
  kode: "failed-precondition";
  pesan: string;
}

/** Paling banyak pendaftar yang diproses serentak. */
const PENDAFTAR_SERENTAK = 8;

/**
 * Apakah data pendaftar program ini boleh dihapus sekarang? Null bila boleh. Murni: jam disuntik.
 *
 * - program yang sedang dihapus ditolak (kaskade `hapusProgram` yang mengurusnya);
 * - bimbel: hanya setelah program berakhir (bagian 1) dan `berakhir` harus terisi (galat jelas, bukan crash);
 * - seminar dan program lama: semantik lama, hanya setelah pendaftaran ditutup, dan `tutup` harus terisi.
 */
export function periksaBolehHapusPendaftar(program: Record<string, unknown>, sekarangMs: number): GalatHapusPendaftar | null {
  if (program.status === "dihapus") return { kode: "failed-precondition", pesan: "Program sedang dihapus." };
  if (program.jenis === "bimbel") {
    if (ms(program.berakhir) === null) return { kode: "failed-precondition", pesan: "Tanggal berakhir program belum diisi." };
    if (!programBerakhir(program as ProgramPeran, sekarangMs)) {
      return { kode: "failed-precondition", pesan: "Data pendaftar bisa dihapus setelah program berakhir." };
    }
    return null;
  }
  const tutup = ms(program.tutup);
  if (tutup === null) return { kode: "failed-precondition", pesan: "Tanggal tutup pendaftaran belum diisi." };
  if (sekarangMs < tutup) return { kode: "failed-precondition", pesan: "Data pendaftar bisa dihapus setelah pendaftaran ditutup." };
  return null;
}

export interface OpsiHapusDataPendaftar {
  /** Bucket Storage; bawaan bucket proyek. Untuk tes dan pelaksana terjadwal yang diuji di emulator. */
  bucket?: Bucket;
}

/**
 * Isi `hapusPendaftarProgram` setelah pemeriksaan kelayakan (kontrak bagian 8.11, A-77), dipakai juga oleh `retensi` butir (b)
 * (`retensi/jalankan.ts`). Pemanggil WAJIB memeriksa dulu bahwa penghapusan layak (`periksaBolehHapusPendaftar` untuk admin,
 * jadwal `retensi` untuk pekerjaan terjadwal); fungsi ini tidak memeriksa jam atau status.
 *
 * Bimbel: SEMUA data peserta per uid (`ENTRI_DATA_PESERTA`), foto seluruh program (termasuk foto yatim), pratinjau skor tryout
 * program (`hapusOlahanProgram`), nama tim pengajar di semua slot (A-219), tiga penghitung diatur ulang ke 0, lalu `dataDihapus`
 * diisi (nilai pertama dipertahankan bila `program.dataDihapus` sudah terisi). Seminar: hanya
 * PII pendaftar (`ENTRI_PII_PENDAFTAR`, termasuk jawaban formulir kabar dan penunjuk Konsultasi Jurusan), berkas `foto/{pid}/`
 * (berkas jawaban pendaftaran, A-128), dan penghitung pendaftar. Keduanya menyapu seluruh berkas jawaban program
 * (`jawaban/{pid}/`). `program` adalah isi dokumen program yang dibaca pemanggil;
 * hanya `jenis` dan `dataDihapus` yang dipakai. Galat di tengah jalan dilempar tanpa mengisi `dataDihapus`, jadi panggilan
 * ulang melanjutkan. Aman diulang. Mengembalikan jumlah dokumen `pendaftar` (nilai `dihapus` keluaran callable).
 */
export async function hapusDataPendaftarProgram(
  db: Firestore,
  ref: DocumentReference<DocumentData>,
  program: DocumentData,
  opsi: OpsiHapusDataPendaftar = {},
): Promise<{ dihapus: number }> {
  const bimbel = program.jenis === "bimbel";
  const {
    hapusBerkasJawabanProgram,
    hapusDataUid,
    hapusFotoProgram,
    jalankanBerbatas,
    kosongkanSlotProgram,
    uidDataPendaftar,
    ENTRI_DATA_PESERTA,
    ENTRI_PII_PENDAFTAR,
  } = await import("./kaskadeUid.js");
  const { uid: uids, pendaftar } = await uidDataPendaftar(db, ref.id, { keanggotaan: bimbel, kegiatan: bimbel, jawaban: true, penunjuk: !bimbel });
  const entri = bimbel ? ENTRI_DATA_PESERTA : ENTRI_PII_PENDAFTAR;
  const bucket = opsi.bucket === undefined ? {} : { bucket: opsi.bucket };

  // Penghitung diatur ulang sekali di akhir (bukan dikurangi per orang: ratusan penulisan ke satu dokumen).
  // `pendaftar` dihapus paling akhir per orang: proses yang terputus tetap menemukan sisanya pada panggilan ulang.
  // Foto dihapus per program di akhir, supaya foto yatim tanpa pendaftar ikut terhapus.
  await jalankanBerbatas(uids, PENDAFTAR_SERENTAK, async (uid) => {
    await hapusDataUid(db, uid, { programId: ref.id, hanya: entri, kecuali: ["foto"], penghitung: false, pendaftarTerakhir: true, ...bucket });
  });

  // Bimbel dan seminar (A-128): seminar menyimpan berkas jawaban pendaftaran di `foto/{pid}/{uid}/` juga.
  await hapusFotoProgram(ref.id, opsi.bucket);
  // Berkas jawaban formulir yang yatim (mis. unggahan yang transaksinya gagal) ikut tersapu, bimbel maupun seminar.
  await hapusBerkasJawabanProgram(ref.id, opsi.bucket);

  // Pratinjau skor tryout menyalin nama dan sekolah peserta (A-189). Tryout juga bisa dikaitkan ke seminar.
  await hapusOlahanProgram(db, ref.id);

  // Nama tentor dan fasilitator di slot disimpan selama data pendaftarnya (A-219).
  if (bimbel) await kosongkanSlotProgram(db, ref.id);

  const penghitung: Record<string, number> = bimbel ? { jumlahPendaftar: 0, jumlahTentor: 0, jumlahFasilitator: 0 } : { jumlahPendaftar: 0 };
  await ref.update({ ...penghitung, ...(program.dataDihapus ? {} : { dataDihapus: FieldValue.serverTimestamp() }) });
  return { dihapus: pendaftar };
}

/**
 * Admin: hapus data pendaftar program, sesuai masa simpan di kebijakan privasi (kontrak bagian 8.11).
 *
 * Bimbel: SEMUA data peserta per uid, sama dengan butir (b) `retensi`: `pendaftar`, `catatanInternal`, `keanggotaan` (bila
 * menunjuk program ini), `skor`, `absen`, `abstrak`, `koreksi`, `hadiah`, jawaban formulir, `coba`, dan foto, ditambah nama tim
 * pengajar di semua `slot` (A-219). Materi, bank soal, kolom pelaku, dan dokumen pertemuan tidak disentuh. Alasannya:
 * `dataDihapus` yang terisi membuat `retensi` melewati program ini, jadi data yang tidak dihapus di sini tidak akan pernah
 * dibersihkan otomatis. Seminar: hanya
 * PII pendaftar (`pendaftar`, `catatanInternal`, foto, `keanggotaan`, jawaban formulir, penunjuk Konsultasi Jurusan), sama dengan
 * `retensi` (A-219). Profil `pengguna/{uid}` milik akun dan tidak disentuh (A-148).
 *
 * Penghitung program diatur ulang ke 0 dan `dataDihapus` diisi HANYA setelah semua uid selesai (nilai pertama dipertahankan
 * bila panggilan diulang); galat di tengah jalan melempar dan panggilan ulang melanjutkan. Pengguna yang sudah hilang tidak
 * membuat gagal. Aman diulang.
 */
export const hapusPendaftarProgram = onCall({ timeoutSeconds: 300 }, async (req) => {
  const adminUid = wajibMasuk(req);
  wajibTerverifikasi(req);
  await wajibAdmin(adminUid);
  const galatMasukan = periksaMasukan("hapusPendaftarProgram", req.data);
  if (galatMasukan.length > 0) throw new HttpsError("invalid-argument", galatMasukan[0] as string);

  const db = getFirestore();
  const { ref, data: program } = await muatProgram(db, (req.data as { programId: unknown }).programId);
  const galat = periksaBolehHapusPendaftar(program, Date.now());
  if (galat !== null) throw new HttpsError(galat.kode, galat.pesan);
  return hapusDataPendaftarProgram(db, ref, program);
});
