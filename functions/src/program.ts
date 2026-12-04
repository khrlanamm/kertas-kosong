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
  GALAT_FOTO_BELUM,
  GALAT_PROFIL,
  GALAT_PROGRAM_TIDAK_ADA,
  GALAT_SEMINAR_FOTO,
  GALAT_SEMINAR_PERAN,
  idMapelProgram,
  siapkanFoto,
} from "./bimbel/daftar/aturan.js";
import { bersihkanSetelahBatal } from "./bimbel/daftar/bersihkan.js";
import { fotoAda, hapusFotoYatim, simpanFoto } from "./bimbel/daftar/foto.js";
import { batalkanPendaftaran, daftarBimbel, daftarSeminar } from "./bimbel/daftar/transaksi.js";
import type { TipeFoto } from "./bimbel/berkasFoto.js";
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
 * Daftar (atau perbarui data pendaftaran) ke program. Kontrak 8.1. Urutan galat: id, program, periode, persetujuan,
 * data, foto, kuota, kunci. Seminar: hanya peserta, tanpa foto, tanpa keanggotaan; pendaftar baru juga boleh di luar periode
 * selama absen seminar terbuka (daftar di tempat, A-113). Bimbel: tiga peran, foto formal
 * wajib saat pendaftaran pertama, kunci satu program lewat `keanggotaan`. Data yang bisa dipakai ulang disalin ke profil.
 * Jam hanya dari server.
 */
export const daftarProgram = onCall({ timeoutSeconds: 60, memory: "512MiB", cpu: 1, concurrency: 20, maxInstances: 10 }, async (req) => {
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

  if (program.jenis === "seminar") {
    if (peran !== "peserta") throw new HttpsError("invalid-argument", GALAT_SEMINAR_PERAN);
    // Daftar di tempat (A-113): lolos bila periode ATAU absen seminar terbuka. Di sini pendaftar belum dibaca, jadi dianggap
    // baru; transaksi memeriksa ulang (kirim ulang di luar periode tetap ditolak di sana).
    const galatWaktu = galatJendelaSeminar(jendelaDaftar(konfigPeran(program, "peserta"), sekarangMs), cerminSeminarTerbuka(program, sekarangMs), false);
    if (galatWaktu !== null) throw new HttpsError("failed-precondition", galatWaktu);
    await wajibProfil(db, uid);

    const hasil = periksaPendaftaran("seminar", masukan.data);
    if (hasil.galat !== null) throw new HttpsError("invalid-argument", hasil.galat);
    if (masukan.foto !== undefined) throw new HttpsError("invalid-argument", GALAT_SEMINAR_FOTO);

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

  const refPendaftar = db.collection(KOLEKSI.program).doc(programId).collection(KOLEKSI.pendaftar).doc(uid);
  const [sPengguna, sPendaftar] = await db.getAll(db.collection(KOLEKSI.pengguna).doc(uid), refPendaftar);
  if (!sPengguna.exists) throw new HttpsError("failed-precondition", GALAT_PROFIL);

  const hasil = periksaPendaftaranPeran(peran, masukan.data as Data, {
    mapelIds: idMapelProgram(program),
    pertanyaan: konfig.pertanyaan,
    versiKebijakan: VERSI_KEBIJAKAN,
    sekarang: new Date(sekarangMs),
  });
  if (hasil.galat !== null) throw new HttpsError("invalid-argument", hasil.galat);

  // Foto: wajib saat pendaftaran pertama; saat ubah opsional bila berkas sudah ada di Storage.
  const sudahAda = sPendaftar.exists;
  let foto: { byte: Buffer; tipe: TipeFoto } | null = null;
  if (masukan.foto !== undefined) {
    const siap = siapkanFoto(masukan.foto);
    if (siap.galat !== null) throw new HttpsError("invalid-argument", siap.galat);
    foto = { byte: siap.byte, tipe: siap.tipe };
  } else if (!sudahAda || !(await fotoAda(programId, uid))) {
    throw new HttpsError("invalid-argument", GALAT_FOTO_BELUM);
  }

  // Keputusan yang sudah pasti dari keadaan sekarang: jangan menimpa foto bila akan ditolak juga (transaksi memeriksa ulang).
  if (sudahAda) {
    const galatLama = galatPendaftarLama(sPendaftar.data() ?? {}, peran);
    if (galatLama !== null) throw new HttpsError("failed-precondition", galatLama);
  }

  let fotoDitulis = false;
  try {
    if (foto !== null) {
      // Foto ditulis SEBELUM transaksi (kontrak 8.1): pendaftar tidak pernah ada tanpa foto.
      try {
        await simpanFoto(programId, uid, foto.byte, foto.tipe);
      } catch (galat) {
        logger.error("Foto formal gagal disimpan.", { programId, galat: galat instanceof Error ? galat.message : String(galat) });
        throw new HttpsError("internal", "Foto formal gagal disimpan. Coba lagi.");
      }
      fotoDitulis = true;
    }
    const { status } = await daftarBimbel({ db, uid, email, programId, peran, data: hasil.data, fotoDikirim: foto !== null });
    return { status };
  } catch (galat) {
    // Foto tidak boleh tinggal tanpa pendaftar: hapus kembali bila ini pendaftaran pertama yang gagal.
    if (fotoDitulis && !sudahAda) await hapusFotoYatim(programId, uid);
    throw galat;
  }
});

/**
 * Batalkan pendaftaran sendiri. Kontrak 8.2. Bimbel: `menunggu` boleh batal kapan saja selama program aktif; peserta
 * yang diterima otomatis hanya selama periode buka. Seminar: semantik lama. Menghapus pendaftar, mengurangi penghitung,
 * menghapus keanggotaan (bila menunjuk program ini) dan foto, lalu membersihkan catatan internal dan salinan profil
 * (kaskade per-uid, hanya dua entri itu). Program draf atau dihapus dijawab "Program tidak ditemukan." seperti id yang tidak ada.
 */
export const batalDaftarProgram = onCall({ timeoutSeconds: 60, memory: "256MiB", cpu: 1, concurrency: 40, maxInstances: 10 }, async (req) => {
  const uid = wajibMasuk(req);
  wajibTerverifikasi(req);

  const programId = idDokumen(req.data?.programId, "programId");
  galatMasukan("batalDaftarProgram", req.data);

  const db = getFirestore();
  const { jenis } = await batalkanPendaftaran({ db, uid, programId });
  // Dibaca ulang dulu: pendaftaran ulang serentak (klik ganda) yang sudah menulis fotonya tidak boleh kehilangan foto itu.
  if (jenis === "bimbel") await hapusFotoYatim(programId, uid);
  // Sisa data pribadi yang tidak disentuh transaksi (catatan internal admin dan salinan profil), bimbel DAN seminar. Upaya
  // terbaik: galatnya dicatat tanpa data pribadi dan tidak menggagalkan pembatalan yang sudah berhasil.
  await bersihkanSetelahBatal(db, uid, programId);
  return { dibatalkan: true };
});
