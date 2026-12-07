import { getFirestore, type Firestore } from "firebase-admin/firestore";
import * as logger from "firebase-functions/logger";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { idDokumen, wajibMasuk, wajibTerverifikasi } from "./akses.js";
import { cerminSeminarTerbuka } from "./bimbel/absen/seminar.js";
import {
  galatJendela,
  galatJendelaSeminar,
  galatPendaftarLama,
  galatProgramBerakhir,
  GALAT_FOTO_AKUN_BELUM,
  GALAT_PROFIL,
  GALAT_PROGRAM_TIDAK_ADA,
  GALAT_SEMINAR_PERAN,
  idMapelProgram,
} from "./bimbel/daftar/aturan.js";
import { bersihkanSetelahBatal } from "./bimbel/daftar/bersihkan.js";
import { hapusFotoYatim, simpanFoto } from "./bimbel/daftar/foto.js";
import { batalkanPendaftaran, daftarBimbel, daftarSeminar } from "./bimbel/daftar/transaksi.js";
import { bacaFotoAkun, type FotoSiap } from "./bimbel/foto/berkasAkun.js";
import { jendelaDaftar, konfigPeran, programAktif } from "./bimbel/peran.js";
import { muatProgram } from "./bimbel/program/umum.js";
import { KOLEKSI, periksaMasukan, VERSI_KEBIJAKAN, type MasukanDaftarProgram, type Peran } from "./bimbel/skema.js";
import { periksaPendaftaran, periksaPendaftaranPeran } from "./pendaftaran.js";

type Data = Record<string, unknown>;

function galatMasukan(callable: string, data: unknown): void {
  const galat = periksaMasukan(callable, data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0] ?? "Masukan tidak valid.");
}

async function wajibProfil(db: Firestore, uid: string): Promise<void> {
  if (!(await db.collection(KOLEKSI.pengguna).doc(uid).get()).exists) {
    throw new HttpsError("failed-precondition", GALAT_PROFIL);
  }
}

/**
 * Salin foto profil ke `foto/{pid}/{uid}/formal` SEBELUM transaksi (kontrak 8.1), lalu jalankan transaksinya. Berkas tidak boleh
 * tinggal tanpa pendaftar: bila ini pendaftaran pertama yang gagal, folder `foto/{pid}/{uid}/` dihapus kembali (dibaca ulang
 * dulu, `hapusFotoYatim`).
 */
async function denganFoto<T>(programId: string, uid: string, foto: FotoSiap, sudahAda: boolean, jalan: () => Promise<T>): Promise<T> {
  try {
    try {
      await simpanFoto(programId, uid, foto.byte, foto.tipe);
    } catch (galat) {
      logger.error("Foto pendaftar gagal disimpan.", { programId, galat: galat instanceof Error ? galat.message : String(galat) });
      throw new HttpsError("internal", "Foto formal gagal disimpan. Coba lagi.");
    }
    return await jalan();
  } catch (galat) {
    if (!sudahAda) await hapusFotoYatim(programId, uid);
    throw galat;
  }
}

/**
 * Daftar (atau perbarui data pendaftaran) ke program. Kontrak 8.1. Urutan galat: id dan bentuk masukan, program, periode,
 * persetujuan, data, foto, kuota, kunci. Seminar: hanya peserta, tanpa foto di pendaftaran, tanpa keanggotaan; pendaftar baru
 * juga boleh di luar periode selama absen seminar terbuka (daftar di tempat, A-113). Bimbel: tiga peran, foto profil disalin ke
 * pendaftaran (A-142), kunci satu program lewat `keanggotaan`. Jam hanya dari server.
 */
export const daftarProgram = onCall({ timeoutSeconds: 60, memory: "1GiB", cpu: 1, concurrency: 20, maxInstances: 10 }, async (req) => {
  const uid = wajibMasuk(req);
  wajibTerverifikasi(req);

  const programId = idDokumen(req.data?.programId, "programId");
  galatMasukan("daftarProgram", req.data);
  const masukan = req.data as MasukanDaftarProgram;
  const peran: Peran = masukan.peran ?? "peserta";

  const db = getFirestore();
  const { data: program } = await muatProgram(db, programId);
  if (program.status !== "terbit" || (program.jenis !== "seminar" && program.jenis !== "bimbel")) {
    throw new HttpsError("not-found", GALAT_PROGRAM_TIDAK_ADA);
  }
  const sekarangMs = Date.now();
  const email = req.auth?.token.email ?? "";
  const refPendaftar = db.collection(KOLEKSI.program).doc(programId).collection(KOLEKSI.pendaftar).doc(uid);

  if (program.jenis === "seminar") {
    if (peran !== "peserta") throw new HttpsError("invalid-argument", GALAT_SEMINAR_PERAN);
    // Daftar di tempat (A-113): lolos bila periode ATAU absen seminar terbuka. Di sini pendaftar belum dibaca, jadi dianggap
    // baru; transaksi memeriksa ulang (kirim ulang di luar periode tetap ditolak di sana).
    const absenTerbuka = cerminSeminarTerbuka(program, sekarangMs);
    const galatWaktu = galatJendelaSeminar(jendelaDaftar(konfigPeran(program, "peserta"), sekarangMs), absenTerbuka, false);
    if (galatWaktu !== null) throw new HttpsError("failed-precondition", galatWaktu);
    await wajibProfil(db, uid);

    const hasil = periksaPendaftaran("seminar", masukan.data);
    if (hasil.galat !== null) throw new HttpsError("invalid-argument", hasil.galat);
    const sLama = await refPendaftar.get();
    if (sLama.exists) {
      const galatLama = galatPendaftarLama(sLama.data() ?? {}, "peserta");
      if (galatLama !== null) throw new HttpsError("failed-precondition", galatLama);
    }

    const { status } = await daftarSeminar({ db, uid, email, programId, data: hasil.data });
    return { status };
  }

  // --- Bimbel ---
  idDokumen(uid, "uid"); // uid ikut menjadi segmen jalur foto
  const konfig = konfigPeran(program, peran);
  const galatWaktu = galatJendela(jendelaDaftar(konfig, sekarangMs), peran);
  if (galatWaktu !== null) throw new HttpsError("failed-precondition", galatWaktu);
  // Program yang sudah berakhir menutup pendaftaran walau jendela perannya masih terbuka (A-72). Diperiksa DI SINI, sebelum
  // foto ditulis: penolakan di dalam transaksi datang terlambat dan sudah menimpa foto pendaftar lama (transaksi memeriksa ulang).
  if (!programAktif(program, sekarangMs)) throw new HttpsError("failed-precondition", galatProgramBerakhir(peran));

  const [sPengguna, sPendaftar] = await db.getAll(db.collection(KOLEKSI.pengguna).doc(uid), refPendaftar);
  if (!sPengguna.exists) throw new HttpsError("failed-precondition", GALAT_PROFIL);

  const hasil = periksaPendaftaranPeran(peran, masukan.data as Data, {
    mapelIds: idMapelProgram(program),
    pertanyaan: konfig.pertanyaan,
    versiKebijakan: VERSI_KEBIJAKAN,
    sekarang: new Date(sekarangMs),
  });
  if (hasil.galat !== null) throw new HttpsError("invalid-argument", hasil.galat);

  // Foto profil (A-142): selalu disalin ulang, juga saat ubah, supaya pendaftaran memakai foto akun terbaru.
  const sudahAda = sPendaftar.exists;
  const foto = await bacaFotoAkun(uid);
  if (foto === null) throw new HttpsError("failed-precondition", GALAT_FOTO_AKUN_BELUM);

  // Keputusan yang sudah pasti dari keadaan sekarang: jangan menimpa foto bila akan ditolak juga (transaksi memeriksa ulang).
  if (sudahAda) {
    const galatLama = galatPendaftarLama(sPendaftar.data() ?? {}, peran);
    if (galatLama !== null) throw new HttpsError("failed-precondition", galatLama);
  }

  const { status } = await denganFoto(programId, uid, foto, sudahAda, () => daftarBimbel({ db, uid, email, programId, peran, data: hasil.data }));
  return { status };
});

/**
 * Batalkan pendaftaran sendiri. Kontrak 8.2. Bimbel: `menunggu` boleh batal kapan saja selama program aktif; peserta
 * yang diterima otomatis hanya selama periode buka. Seminar: semantik lama. Menghapus pendaftar, mengurangi penghitung,
 * menghapus keanggotaan (bila menunjuk program ini) dan berkas pendaftar (foto dan berkas jawaban, juga seminar),
 * lalu membersihkan catatan internal dan data kegiatan di program itu (kaskade per-uid, `ENTRI_SISA_BATAL`). Profil tidak disentuh
 * (A-148). Program draf atau dihapus dijawab "Program tidak ditemukan." seperti id yang tidak ada.
 */
export const batalDaftarProgram = onCall({ timeoutSeconds: 60, memory: "256MiB", cpu: 1, concurrency: 40, maxInstances: 10 }, async (req) => {
  const uid = wajibMasuk(req);
  wajibTerverifikasi(req);

  const programId = idDokumen(req.data?.programId, "programId");
  galatMasukan("batalDaftarProgram", req.data);

  const db = getFirestore();
  await batalkanPendaftaran({ db, uid, programId });
  // Berkas pendaftar (foto dan berkas jawaban, bimbel dan seminar; A-128). Dibaca ulang dulu: pendaftaran ulang
  // serentak (klik ganda) yang sudah menulis berkasnya tidak boleh kehilangan berkas itu.
  await hapusFotoYatim(programId, uid);
  // Sisa data pribadi yang tidak disentuh transaksi (catatan internal admin dan data kegiatan), bimbel DAN seminar. Upaya
  // terbaik: galatnya dicatat tanpa data pribadi dan tidak menggagalkan pembatalan yang sudah berhasil.
  await bersihkanSetelahBatal(db, uid, programId);
  return { dibatalkan: true };
});
