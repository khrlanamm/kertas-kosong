import { randomBytes } from "node:crypto";
import { getFirestore, type DocumentReference } from "firebase-admin/firestore";
import * as logger from "firebase-functions/logger";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { idDokumen, wajibMasuk, wajibTerverifikasi } from "./akses.js";
import { cerminSeminarTerbuka } from "./bimbel/absen/seminar.js";
import { jalurFoto } from "./bimbel/berkasFoto.js";
import {
  galatJendela,
  galatJendelaSeminar,
  galatPendaftarLama,
  galatProgramBerakhir,
  GALAT_FOTO_AKUN_BELUM,
  GALAT_FOTO_SIMPAN,
  GALAT_PROGRAM_TIDAK_ADA,
  GALAT_SEMINAR_PERAN,
} from "./bimbel/daftar/aturan.js";
import { bersihkanSetelahBatal, kodeGalat } from "./bimbel/daftar/bersihkan.js";
import { hapusFotoYatim, simpanFoto } from "./bimbel/daftar/foto.js";
import { jalurJawabanDaftar } from "./bimbel/daftar/jawaban.js";
import { susunPendaftaran, type HasilSusun, type KeadaanDaftar, type KirimanDaftar } from "./bimbel/daftar/susun.js";
import { batalkanPendaftaran, daftarBimbel, daftarSeminar, type HasilDaftar } from "./bimbel/daftar/transaksi.js";
import { bacaFotoAkun, type FotoSiap } from "./bimbel/foto/berkasAkun.js";
import { hapusBerkasJawabanTerbaik, simpanBerkasJawaban } from "./bimbel/kabar/berkas.js";
import { jendelaDaftar, konfigPeran, programAktif, programArsip } from "./bimbel/peran.js";
import { muatProgram } from "./bimbel/program/umum.js";
import { KOLEKSI, periksaMasukan, type MasukanDaftarProgram, type Peran } from "./bimbel/skema.js";

const GALAT_BERKAS_SIMPAN = "Berkas gagal disimpan. Coba lagi.";

function galatMasukan(callable: string, data: unknown): void {
  const galat = periksaMasukan(callable, data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0] ?? "Masukan tidak valid.");
}

/**
 * Tulis berkas SEBELUM transaksi (kontrak 8.1): berkas jawaban baru bernama unik, dan untuk bimbel salinan foto profil ke
 * `foto/{pid}/{uid}/formal`. Lalu jalankan transaksinya. Berkas lama tidak tersentuh sampai transaksi tersimpan, jadi kiriman
 * ulang yang gagal tidak merusak pendaftaran yang ada (A-166).
 */
async function denganBerkas(
  o: { refPendaftar: DocumentReference; programId: string; uid: string; foto: FotoSiap | null; tulis: HasilSusun["tulis"] },
  jalan: () => Promise<HasilDaftar>,
): Promise<HasilDaftar> {
  const ditulis: string[] = [];
  try {
    try {
      if (o.foto !== null) await simpanFoto(o.programId, o.uid, o.foto.byte, o.foto.tipe);
      for (const { path, berkas } of o.tulis) {
        ditulis.push(path);
        await simpanBerkasJawaban(path, berkas.byte, berkas.tipe, o.uid);
      }
    } catch (galat) {
      logger.error("Berkas pendaftar gagal disimpan.", { programId: o.programId, kode: kodeGalat(galat) });
      throw new HttpsError("internal", o.tulis.length > 0 ? GALAT_BERKAS_SIMPAN : GALAT_FOTO_SIMPAN);
    }
    const hasil = await jalan();
    await hapusBerkasJawabanTerbaik(hasil.lepas);
    return hasil;
  } catch (galat) {
    await bersihkanGagal(o.refPendaftar, ditulis, o.foto === null ? null : jalurFoto(o.programId, o.uid));
    throw galat;
  }
}

/**
 * Setelah penulisan berkas atau transaksi gagal: hapus HANYA berkas kiriman ini. Berkas jawaban baru dihapus bila tidak dirujuk
 * dokumen pendaftar (transaksi bisa tersimpan walau galat diterima); salinan foto dihapus bila pendaftarnya memang tidak ada
 * (invarian 14). Upaya terbaik: galat asli lebih penting.
 */
async function bersihkanGagal(refPendaftar: DocumentReference, baru: readonly string[], foto: string | null): Promise<void> {
  try {
    const snap = await refPendaftar.get();
    const isian: unknown = snap.exists ? snap.get("data.isian") : null;
    const dirujuk = new Set<string>();
    if (typeof isian === "object" && isian !== null) {
      for (const x of Object.values(isian as Record<string, { berkas?: { path?: unknown } }>)) {
        if (typeof x?.berkas?.path === "string") dirujuk.add(x.berkas.path);
      }
    }
    const hapus = baru.filter((p) => !dirujuk.has(p));
    if (!snap.exists && foto !== null) hapus.push(foto);
    await hapusBerkasJawabanTerbaik(hapus);
  } catch (galat) {
    logger.warn("Pembersihan berkas pendaftar gagal.", { kode: kodeGalat(galat) });
  }
}

/**
 * Daftar (atau perbarui pendaftaran) ke program. Kontrak 8.1, A-163 sampai A-166. Data akun tidak dikirim klien: disalin dari
 * profil. Urutan galat: id dan bentuk masukan, program, periode, program berakhir, profil, foto profil, jenjang (pendaftar baru),
 * persetujuan, data, jawaban dan berkas, pendaftar lama (ditolak, peran lain), kuota, kunci. Seminar: hanya peserta, tanpa
 * salinan foto dan tanpa keanggotaan; pendaftar baru juga boleh di luar periode selama absen seminar terbuka (daftar di tempat,
 * A-113). Bimbel: tiga peran, foto profil disalin ke pendaftaran (A-142), kunci satu program lewat `keanggotaan`. Jam hanya
 * dari server.
 */
export const daftarProgram = onCall({ timeoutSeconds: 120, memory: "1GiB", cpu: 1, concurrency: 10, maxInstances: 10 }, async (req) => {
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
  const seminar = program.jenis === "seminar";
  if (seminar && peran !== "peserta") throw new HttpsError("invalid-argument", GALAT_SEMINAR_PERAN);
  idDokumen(uid, "uid"); // uid ikut menjadi segmen jalur berkas

  const refPendaftar = db.collection(KOLEKSI.program).doc(programId).collection(KOLEKSI.pendaftar).doc(uid);
  const [sPengguna, sPendaftar] = await db.getAll(db.collection(KOLEKSI.pengguna).doc(uid), refPendaftar);
  const lama = sPendaftar.exists ? (sPendaftar.data() ?? {}) : null;

  const sekarangMs = Date.now();
  const konfig = konfigPeran(program, peran);
  const jendela = jendelaDaftar(konfig, sekarangMs);
  // Daftar di tempat (A-113): pendaftar seminar baru lolos bila periode ATAU absen seminar terbuka.
  const galatWaktu = seminar
    ? galatJendelaSeminar(jendela, cerminSeminarTerbuka(program, sekarangMs), lama !== null)
    : galatJendela(jendela, peran);
  if (galatWaktu !== null) throw new HttpsError("failed-precondition", galatWaktu);
  // Program yang sudah berakhir (A-72) atau yang data pesertanya sudah dihapus (A-209) menutup pendaftaran walau jendela perannya
  // masih terbuka. Diperiksa DI SINI, sebelum berkas ditulis; transaksi memeriksa ulang.
  if (programArsip(program) || (!seminar && !programAktif(program, sekarangMs))) {
    throw new HttpsError("failed-precondition", galatProgramBerakhir(seminar ? null : peran));
  }

  const jalur = new Map<string, string>();
  for (const qid of Object.keys(masukan.berkas ?? {})) {
    jalur.set(qid, jalurJawabanDaftar(programId, uid, qid, randomBytes(10).toString("hex")));
  }
  const kiriman: KirimanDaftar = {
    programId,
    uid,
    jenis: program.jenis,
    peran,
    data: masukan.data,
    isian: masukan.isian ?? {},
    berkas: masukan.berkas ?? {},
    jalur: (qid) => jalur.get(qid) as string,
    hapusBerkas: masukan.hapusBerkas ?? [],
  };
  const susun = (keadaan: KeadaanDaftar) => susunPendaftaran(kiriman, keadaan);

  // Pemeriksaan awal pada keadaan sekarang, supaya tidak ada berkas yang ditulis untuk kiriman yang pasti ditolak.
  const awal = susun({ program, konfig, profil: sPengguna.data(), lama, sekarang: new Date(sekarangMs) });
  if (lama !== null) {
    const galatLama = galatPendaftarLama(lama, peran);
    if (galatLama !== null) throw new HttpsError("failed-precondition", galatLama);
  }
  // Foto profil (A-142): bimbel selalu menyalinnya ulang, juga saat ubah, supaya pendaftaran memakai foto akun terbaru.
  const foto = seminar ? null : await bacaFotoAkun(uid);
  if (!seminar && foto === null) throw new HttpsError("failed-precondition", GALAT_FOTO_AKUN_BELUM);

  const email = req.auth?.token.email ?? "";
  const { status } = await denganBerkas({ refPendaftar, programId, uid, foto, tulis: awal.tulis }, () =>
    seminar
      ? daftarSeminar({ db, uid, email, programId, susun })
      : daftarBimbel({ db, uid, email, programId, peran, susun }),
  );
  return { status };
});

/**
 * Batalkan pendaftaran sendiri. Kontrak 8.2. `menunggu` boleh batal kapan saja selama program aktif (seminar: selama terbit);
 * peserta yang diterima otomatis hanya selama periode buka. Menghapus pendaftar, mengurangi penghitung,
 * menghapus keanggotaan (bila menunjuk program ini) dan berkas pendaftar (foto dan berkas jawaban, juga seminar),
 * lalu membersihkan catatan internal, data kegiatan, dan penunjuk Konsultasi Jurusan di program itu (kaskade per-uid,
 * `ENTRI_SISA_BATAL`). Profil tidak disentuh (A-148). Program draf atau dihapus dijawab "Program tidak ditemukan." seperti id
 * yang tidak ada.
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
