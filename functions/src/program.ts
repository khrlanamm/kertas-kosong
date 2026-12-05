import { getFirestore, type Firestore } from "firebase-admin/firestore";
import * as logger from "firebase-functions/logger";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { idDokumen, wajibMasuk, wajibTerverifikasi } from "./akses.js";
import { cerminSeminarTerbuka } from "./bimbel/absen/seminar.js";
import {
  galatBuktiKurang,
  galatJendela,
  galatJendelaSeminar,
  galatPendaftarLama,
  galatProgramBerakhir,
  GALAT_FOTO_AKUN_BELUM,
  GALAT_FOTO_GANDA,
  GALAT_FOTO_LAMA,
  GALAT_PROFIL,
  GALAT_PROGRAM_TIDAK_ADA,
  GALAT_SEMINAR_FOTO,
  GALAT_SEMINAR_PERAN,
  idMapelProgram,
  periksaFotoLama,
  siapkanBukti,
  siapkanFoto,
  sosmedWajib,
} from "./bimbel/daftar/aturan.js";
import { bersihkanSetelahBatal } from "./bimbel/daftar/bersihkan.js";
import { bacaFoto, fotoAda, hapusFotoYatim, simpanFoto } from "./bimbel/daftar/foto.js";
import { batalkanPendaftaran, buktiTersedia, daftarBimbel, daftarSeminar } from "./bimbel/daftar/transaksi.js";
import type { TipeFoto } from "./bimbel/berkasFoto.js";
import { bacaFotoAkun, cariFotoAdopsi, jadikanFotoAkun } from "./bimbel/foto/berkasAkun.js";
import { jendelaDaftar, konfigPeran, programAktif } from "./bimbel/peran.js";
import { muatProgram } from "./bimbel/program/umum.js";
import {
  ENUM,
  idDokumenAman,
  KOLEKSI,
  periksaMasukan,
  VERSI_KEBIJAKAN,
  type JenisFoto,
  type MasukanDaftarProgram,
  type Peran,
  type PlatformSosmed,
} from "./bimbel/skema.js";
import { periksaPendaftaran, periksaPendaftaranPeran } from "./pendaftaran.js";

type Data = Record<string, unknown>;

/** Satu berkas yang akan ditulis ke `foto/{pid}/{uid}/` sebelum transaksi. */
interface BerkasTulis {
  jenis: JenisFoto;
  byte: Buffer;
  tipe: TipeFoto;
}

function galatMasukan(callable: string, data: unknown): void {
  const galat = periksaMasukan(callable, data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0] ?? "Masukan tidak valid.");
}

async function wajibProfil(db: Firestore, uid: string): Promise<void> {
  if (!(await db.collection(KOLEKSI.pengguna).doc(uid).get()).exists) {
    throw new HttpsError("failed-precondition", GALAT_PROFIL);
  }
}

/** Dekode dan periksa semua bukti yang dikirim, urut `ENUM.platformSosmed`; galat platform pertama yang tidak sah (A-125). */
function siapkanSemuaBukti(bukti: MasukanDaftarProgram["bukti"]): BerkasTulis[] {
  const hasil: BerkasTulis[] = [];
  for (const platform of ENUM.platformSosmed) {
    const b = bukti?.[platform];
    if (b === undefined) continue;
    const siap = siapkanBukti(platform, b);
    if (siap.galat !== null) throw new HttpsError("invalid-argument", siap.galat);
    hasil.push({ jenis: platform, byte: siap.byte, tipe: siap.tipe });
  }
  return hasil;
}

/** Platform yang berkas buktinya sudah ada di Storage, selain yang dikirim panggilan ini. Hanya untuk pendaftar lama. */
async function buktiTersimpan(programId: string, uid: string, dikirim: readonly BerkasTulis[]): Promise<PlatformSosmed[]> {
  const sisa = ENUM.platformSosmed.filter((p) => !dikirim.some((b) => b.jenis === p));
  const ada = await Promise.all(sisa.map((p) => fotoAda(programId, uid, p)));
  return sisa.filter((_, i) => ada[i]);
}

/** Jenis berkas sebagai platform bukti (bukan foto formal). */
const platformDari = (berkas: readonly BerkasTulis[]): PlatformSosmed[] =>
  berkas.flatMap((b) => (b.jenis === "formal" ? [] : [b.jenis]));

/**
 * Foto formal lama milik pemanggil (`fotoDari`, A-127): pendaftarnya di program itu harus ada dan berkas
 * `foto/{prev}/{uid}/formal` harus ada ("Foto lama tidak ditemukan."); bytenya diperiksa ulang ("Foto formal tidak valid.").
 */
async function muatFotoLama(db: Firestore, uid: string, prev: string): Promise<BerkasTulis> {
  const pendaftar = await db.collection(KOLEKSI.program).doc(prev).collection(KOLEKSI.pendaftar).doc(uid).get();
  const byte = pendaftar.exists ? await bacaFoto(prev, uid, "formal") : null;
  if (byte === null) throw new HttpsError("not-found", GALAT_FOTO_LAMA);
  const siap = periksaFotoLama(byte);
  if (siap.galat !== null) throw new HttpsError("invalid-argument", siap.galat);
  return { jenis: "formal", byte: siap.byte, tipe: siap.tipe };
}

/** Tulis berkas pendaftar ke Storage SEBELUM transaksi (kontrak 8.1). Galat Storage menjadi `internal` dengan pesan pendek. */
async function tulisBerkas(programId: string, uid: string, berkas: readonly BerkasTulis[]): Promise<void> {
  for (const b of berkas) {
    try {
      await simpanFoto(programId, uid, b.byte, b.tipe, b.jenis);
    } catch (galat) {
      logger.error("Berkas pendaftar gagal disimpan.", { programId, jenis: b.jenis, galat: galat instanceof Error ? galat.message : String(galat) });
      throw new HttpsError("internal", b.jenis === "formal" ? "Foto formal gagal disimpan. Coba lagi." : "Bukti media sosial gagal disimpan. Coba lagi.");
    }
  }
}

/**
 * Jalankan transaksi pendaftaran setelah berkas ditulis. Berkas tidak boleh tinggal tanpa pendaftar: bila ini pendaftaran
 * pertama yang gagal, seluruh folder `foto/{pid}/{uid}/` dihapus kembali (dibaca ulang dulu, `hapusFotoYatim`).
 */
async function denganBerkas<T>(programId: string, uid: string, berkas: readonly BerkasTulis[], sudahAda: boolean, jalan: () => Promise<T>): Promise<T> {
  let ditulis = false;
  try {
    if (berkas.length > 0) {
      ditulis = true; // sebelum menulis: penulisan yang gagal di tengah juga bisa meninggalkan berkas pertama
      await tulisBerkas(programId, uid, berkas);
    }
    return await jalan();
  } catch (galat) {
    if (ditulis && !sudahAda) await hapusFotoYatim(programId, uid);
    throw galat;
  }
}

/**
 * Foto formal pendaftaran bimbel (A-142): satu foto per akun, disalin ke `foto/{pid}/{uid}/formal` setiap kirim (baru dan ubah).
 * Sumber, urut: bentuk lama `foto` atau `fotoDari` (satu rilis; menjadi foto akun baru), foto akun `fotoAkun/{uid}/formal`, lalu
 * adopsi foto pendaftaran terbaru milik sendiri (otomatis, tanpa migrasi; menjadi foto akun). Tidak ada sama sekali:
 * "Foto formal belum ada di profil. ...". `jadiFotoAkun` true bila foto ini harus disimpan sebagai foto akun setelah berhasil.
 */
async function sumberFotoBimbel(db: Firestore, uid: string, masukan: MasukanDaftarProgram): Promise<{ foto: BerkasTulis; jadiFotoAkun: boolean }> {
  if (masukan.foto !== undefined) {
    const siap = siapkanFoto(masukan.foto);
    if (siap.galat !== null) throw new HttpsError("invalid-argument", siap.galat);
    return { foto: { jenis: "formal", byte: siap.byte, tipe: siap.tipe }, jadiFotoAkun: true };
  }
  if (masukan.fotoDari !== undefined) return { foto: await muatFotoLama(db, uid, masukan.fotoDari), jadiFotoAkun: true };
  const akun = await bacaFotoAkun(uid);
  if (akun !== null) return { foto: { jenis: "formal", byte: akun.byte, tipe: akun.tipe }, jadiFotoAkun: false };
  const adopsi = await cariFotoAdopsi(db, uid);
  if (adopsi === null) throw new HttpsError("failed-precondition", GALAT_FOTO_AKUN_BELUM);
  return { foto: { jenis: "formal", byte: adopsi.byte, tipe: adopsi.tipe }, jadiFotoAkun: true };
}

/**
 * Daftar (atau perbarui data pendaftaran) ke program. Kontrak 8.1. Urutan galat: id dan bentuk masukan (termasuk `foto` bersama
 * `fotoDari`), program, periode, persetujuan, data, foto, bukti media sosial, kuota, kunci. Seminar: hanya peserta, tanpa foto
 * formal, tanpa keanggotaan; pendaftar baru juga boleh di luar periode selama absen seminar terbuka (daftar di tempat, A-113),
 * dengan syarat bukti media sosial yang sama seperti pendaftar biasa (A-146). Bimbel: tiga peran, foto formal akun disalin ke
 * pendaftaran (A-142, `sumberFotoBimbel`), kunci satu program lewat `keanggotaan`.
 * Bukti wajib menurut `program.sosmed.wajib[peran]` (A-124): saat ubah boleh tidak dikirim bila berkasnya sudah ada. Data yang
 * bisa dipakai ulang disalin ke profil. Jam hanya dari server.
 */
export const daftarProgram = onCall({ timeoutSeconds: 60, memory: "1GiB", cpu: 1, concurrency: 20, maxInstances: 10 }, async (req) => {
  const uid = wajibMasuk(req);
  wajibTerverifikasi(req);

  const programId = idDokumen(req.data?.programId, "programId");
  galatMasukan("daftarProgram", req.data);
  const masukan = req.data as MasukanDaftarProgram;
  if (masukan.foto !== undefined && masukan.fotoDari !== undefined) throw new HttpsError("invalid-argument", GALAT_FOTO_GANDA);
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
    if (masukan.foto !== undefined || masukan.fotoDari !== undefined) throw new HttpsError("invalid-argument", GALAT_SEMINAR_FOTO);

    const bukti = siapkanSemuaBukti(masukan.bukti);
    if (bukti.length > 0) idDokumen(uid, "uid"); // uid ikut menjadi segmen jalur berkas
    const sLama = await refPendaftar.get();
    const sudahAda = sLama.exists;
    const tersimpan = sudahAda && idDokumenAman(uid) ? await buktiTersimpan(programId, uid, bukti) : [];
    const lengkap = { buktiDikirim: platformDari(bukti), buktiTersimpan: tersimpan };
    // Daftar di tempat juga wajib bukti (A-146): tidak ada pengecualian saat absen seminar terbuka.
    const galatBukti = galatBuktiKurang(sosmedWajib(program, "peserta"), buktiTersedia(lengkap, sudahAda));
    if (galatBukti !== null) throw new HttpsError("invalid-argument", galatBukti);
    if (sudahAda) {
      const galatLama = galatPendaftarLama(sLama.data() ?? {}, "peserta");
      if (galatLama !== null) throw new HttpsError("failed-precondition", galatLama);
    }

    const { status } = await denganBerkas(programId, uid, bukti, sudahAda, () =>
      daftarSeminar({ db, uid, email, programId, data: hasil.data, ...lengkap }),
    );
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

  // Foto formal akun (A-142): selalu disalin ulang, juga saat ubah, supaya pendaftaran memakai foto akun terbaru.
  const sudahAda = sPendaftar.exists;
  const { foto, jadiFotoAkun } = await sumberFotoBimbel(db, uid, masukan);

  // Bukti media sosial (A-125): setelah foto. Saat ubah, berkas yang sudah ada memenuhi syarat.
  const bukti = siapkanSemuaBukti(masukan.bukti);
  const lengkap = { buktiDikirim: platformDari(bukti), buktiTersimpan: sudahAda ? await buktiTersimpan(programId, uid, bukti) : [] };
  const galatBukti = galatBuktiKurang(sosmedWajib(program, peran), buktiTersedia(lengkap, sudahAda));
  if (galatBukti !== null) throw new HttpsError("invalid-argument", galatBukti);

  // Keputusan yang sudah pasti dari keadaan sekarang: jangan menimpa foto bila akan ditolak juga (transaksi memeriksa ulang).
  if (sudahAda) {
    const galatLama = galatPendaftarLama(sPendaftar.data() ?? {}, peran);
    if (galatLama !== null) throw new HttpsError("failed-precondition", galatLama);
  }

  const { status } = await denganBerkas(programId, uid, [foto, ...bukti], sudahAda, () =>
    daftarBimbel({ db, uid, email, programId, peran, data: hasil.data, fotoDikirim: true, ...lengkap }),
  );
  // Foto dari bentuk lama atau adopsi menjadi foto akun, lalu disalin ke pendaftaran lain yang masih berjalan (A-142, A-143).
  // Upaya terbaik SETELAH berhasil: pendaftaran ini sudah memegang salinannya.
  if (jadiFotoAkun) await jadikanFotoAkun(db, uid, { byte: foto.byte, tipe: foto.tipe }, programId);
  return { status };
});

/**
 * Batalkan pendaftaran sendiri. Kontrak 8.2. Bimbel: `menunggu` boleh batal kapan saja selama program aktif; peserta
 * yang diterima otomatis hanya selama periode buka. Seminar: semantik lama. Menghapus pendaftar, mengurangi penghitung,
 * menghapus keanggotaan (bila menunjuk program ini) dan berkas pendaftar (foto formal dan bukti media sosial, juga seminar),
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
  // Berkas pendaftar (foto formal bimbel, bukti media sosial bimbel dan seminar; A-128). Dibaca ulang dulu: pendaftaran ulang
  // serentak (klik ganda) yang sudah menulis berkasnya tidak boleh kehilangan berkas itu.
  await hapusFotoYatim(programId, uid);
  // Sisa data pribadi yang tidak disentuh transaksi (catatan internal admin dan data kegiatan), bimbel DAN seminar. Upaya
  // terbaik: galatnya dicatat tanpa data pribadi dan tidak menggagalkan pembatalan yang sudah berhasil.
  await bersihkanSetelahBatal(db, uid, programId);
  return { dibatalkan: true };
});
