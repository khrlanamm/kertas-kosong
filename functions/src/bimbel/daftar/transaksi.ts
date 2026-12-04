import { FieldValue, Timestamp, type DocumentData, type DocumentSnapshot, type Firestore } from "firebase-admin/firestore";
import { HttpsError } from "firebase-functions/v2/https";
import { bungkusTransaksi } from "../../akses.js";
import type { DataPendaftaran, DataPendaftaranPeran } from "../../pendaftaran.js";
import { cerminSeminarTerbuka, sudahHadirSeminar } from "../absen/seminar.js";
import { jalurFoto } from "../berkasFoto.js";
import { jendelaDaftar, konfigPeran, programAktif, putusanKunci, type KeanggotaanLama } from "../peran.js";
import { idDokumenAman, KOLEKSI, type JenisProgram, type Peran } from "../skema.js";
import {
  galatJendela,
  galatJendelaSeminar,
  galatPendaftarLama,
  galatProgramBerakhir,
  galatProgramLain,
  GALAT_BATAL_SUDAH_HADIR,
  GALAT_BELUM_TERDAFTAR,
  GALAT_DIPUTUSKAN,
  GALAT_FOTO_BELUM,
  GALAT_KUOTA,
  GALAT_PROFIL,
  GALAT_PROGRAM_TIDAK_ADA,
  GALAT_PROGRAM_TIDAK_AKTIF,
  jumlahDari,
  kuotaPenuhBimbel,
  kuotaPenuhSeminar,
  peranPendaftar,
  programTersembunyi,
  putusanBatal,
  salinanProfil,
  statusAwal,
} from "./aturan.js";

/**
 * Transaksi pendaftaran dan pembatalan (kontrak 8.1 dan 8.2). Semua keadaan yang menentukan keputusan dibaca di DALAM
 * transaksi (program, pendaftar, keanggotaan, profil), jadi periode, kuota, dan kunci satu-program diperiksa pada
 * keadaan terbaru. Tidak ada efek samping di luar Firestore di dalam transaksi: foto ditangani pemanggil.
 */

/**
 * Pendaftaran serentak ke satu program berebut penghitung, jadi percobaan ulang bawaan Admin SDK (5) dinaikkan sedikit.
 * Jangan lebih tinggi tanpa menghitung jeda: SDK menunggu 1 detik x 1,5^k (jitter +-50%) sebelum percobaan ke-(k+2), jadi
 * 10 percobaan butuh sekitar 75 detik, melampaui timeout 60 detik fungsi, jadi percobaan terakhirnya praktis tak pernah
 * tercapai (hanya menyesatkan). 6 percobaan butuh sekitar 13 detik. `test/unit/transaksi-percobaan.test.mjs` menjaga batas ini.
 */
export const OPSI_TRANSAKSI = { maxAttempts: 6 } as const;

export interface HasilDaftar {
  status: "menunggu" | "diterima";
  /** True bila dokumen pendaftar baru dibuat (bukan kirim ulang). */
  baru: boolean;
}

function programTerbit(snap: DocumentSnapshot): DocumentData {
  const data = snap.data();
  if (!snap.exists || data === undefined || data.status !== "terbit") {
    throw new HttpsError("not-found", GALAT_PROGRAM_TIDAK_ADA);
  }
  return data;
}

const stempelServer = () => FieldValue.serverTimestamp();

/** Gabungkan salinan aman ke profil. Profil harus sudah ada (diperiksa pemanggil): `update` menolak dokumen yang hilang. */
function profilUbah(salinan: ReturnType<typeof salinanProfil>): Record<string, unknown> {
  const ubah: Record<string, unknown> = { ...salinan.isi, diperbarui: stempelServer() };
  for (const kolom of salinan.hapus) ubah[kolom] = FieldValue.delete();
  return ubah;
}

// ---------------------------------------------------------------------------------------------
// Pendaftaran bimbel
// ---------------------------------------------------------------------------------------------

export interface MasukanDaftarBimbel {
  db: Firestore;
  uid: string;
  email: string;
  programId: string;
  peran: Peran;
  /** Hasil `periksaPendaftaranPeran`; `setuju.pada` belum ada, diisi di sini. */
  data: DataPendaftaranPeran;
  /**
   * True bila panggilan ini sudah menulis foto ke Storage. Pendaftar BARU tanpa foto ditolak di dalam transaksi juga:
   * pemanggil memeriksanya lebih dulu, tetapi pembatalan serentak bisa menghapus pendaftar (dan fotonya) di antara
   * pemeriksaan itu dan transaksi.
   */
  fotoDikirim: boolean;
}

/**
 * Daftar atau ubah pendaftaran bimbel. Urutan galat: program, periode, profil, pendaftar lama (ditolak, peran lain)
 * atau foto (pendaftar baru), kuota, kunci. Mengembalikan status pendaftar (kirim ulang tidak mengubah status dan
 * tidak menaikkan penghitung).
 */
export async function daftarBimbel(m: MasukanDaftarBimbel): Promise<HasilDaftar> {
  const { db, uid, email, programId, peran, data, fotoDikirim } = m;
  const refProg = db.collection(KOLEKSI.program).doc(programId);
  const refPendaftar = refProg.collection(KOLEKSI.pendaftar).doc(uid);
  const refAnggota = db.collection(KOLEKSI.keanggotaan).doc(uid);
  const refPengguna = db.collection(KOLEKSI.pengguna).doc(uid);
  const fotoPath = jalurFoto(programId, uid);

  return bungkusTransaksi(() =>
    db.runTransaction(async (tx) => {
      const sekarangMs = Date.now();
      const [sProgram, sPendaftar, sAnggota, sPengguna] = await tx.getAll(refProg, refPendaftar, refAnggota, refPengguna);

      const program = programTerbit(sProgram);
      const konfig = konfigPeran(program, peran);
      const galatWaktu = galatJendela(jendelaDaftar(konfig, sekarangMs), peran);
      if (galatWaktu !== null) throw new HttpsError("failed-precondition", galatWaktu);
      // Program yang sudah berakhir menutup pendaftaran walau jendela peran masih terbuka (A-72). Pengendali memeriksanya
      // lebih dulu, sebelum foto ditulis; ini pemeriksaan ulang pada keadaan terbaru.
      if (!programAktif(program, sekarangMs)) throw new HttpsError("failed-precondition", galatProgramBerakhir(peran));
      if (!sPengguna.exists) throw new HttpsError("failed-precondition", GALAT_PROFIL);

      const lama = sPendaftar.exists ? (sPendaftar.data() ?? {}) : null;
      if (lama) {
        const galatLama = galatPendaftarLama(lama, peran);
        if (galatLama !== null) throw new HttpsError("failed-precondition", galatLama);
      } else {
        if (!fotoDikirim) throw new HttpsError("invalid-argument", GALAT_FOTO_BELUM);
        if (kuotaPenuhBimbel(konfig.kuota, program[konfig.penghitung])) throw new HttpsError("resource-exhausted", GALAT_KUOTA);
      }

      // Kunci satu orang satu program (invarian 1 sampai 3): keputusan murni `putusanKunci`.
      const anggota = sAnggota.exists ? (sAnggota.data() ?? {}) : null;
      let lamaAnggota: KeanggotaanLama | null = null;
      let programLama: DocumentData | null = null;
      if (anggota) {
        const idLama = typeof anggota.programId === "string" ? anggota.programId : "";
        if (idLama === programId) {
          programLama = program;
        } else if (idDokumenAman(idLama)) {
          const sLama = await tx.get(db.collection(KOLEKSI.program).doc(idLama));
          programLama = sLama.exists ? (sLama.data() ?? null) : null;
        }
        lamaAnggota = { programId: idLama, program: programLama };
      }
      const kunci = putusanKunci({ programBaru: programId, lama: lamaAnggota, sekarangMs });
      if (kunci.aksi === "tolak") {
        const judul = typeof programLama?.judul === "string" ? programLama.judul : (kunci.programTerkunci ?? "");
        throw new HttpsError("failed-precondition", galatProgramLain(judul));
      }

      // Semua pemeriksaan lolos: tulis.
      const statusAkhir = lama ? (lama.status === "diterima" ? "diterima" : "menunggu") : statusAwal(peran, konfig.seleksi);
      const dataTulis = { ...data, setuju: { ...data.setuju, pada: Timestamp.fromMillis(sekarangMs) } };

      if (lama) {
        tx.update(refPendaftar, { data: dataTulis, peran, fotoPath, diperbarui: stempelServer() });
      } else {
        tx.create(refPendaftar, {
          uid,
          email,
          programId,
          jenis: "bimbel",
          peran,
          data: dataTulis,
          fotoPath,
          status: statusAkhir,
          kelas: null,
          catatanAdmin: "",
          dibuat: stempelServer(),
          diperbarui: stempelServer(),
        });
        tx.update(refProg, { [konfig.penghitung]: FieldValue.increment(1) });
      }

      // `sama` tidak menulis keanggotaan. Pengecualian: keanggotaan menunjuk program ini tetapi pendaftarnya belum ada
      // (keadaan janggal), ditulis ulang supaya mengikuti pendaftar yang baru dibuat.
      if (kunci.aksi !== "sama" || !lama) {
        const dokAnggota = {
          uid,
          programId,
          peran,
          status: statusAkhir,
          kelas: peran === "peserta" && typeof lama?.kelas === "string" ? lama.kelas : null,
          mapel: [] as string[],
          nama: data.nama,
          dibuat: stempelServer(),
          diperbarui: stempelServer(),
        };
        if (kunci.aksi === "buat") tx.create(refAnggota, dokAnggota);
        else tx.set(refAnggota, dokAnggota);
      }

      tx.update(refPengguna, profilUbah(salinanProfil("bimbel", peran, data as unknown as Record<string, unknown>)));
      return { status: statusAkhir, baru: lama === null } satisfies HasilDaftar;
    }, OPSI_TRANSAKSI),
  );
}

// ---------------------------------------------------------------------------------------------
// Pendaftaran seminar (semantik lama, tanpa peran, foto, dan keanggotaan)
// ---------------------------------------------------------------------------------------------

export interface MasukanDaftarSeminar {
  db: Firestore;
  uid: string;
  email: string;
  programId: string;
  /** Hasil `periksaPendaftaran('seminar', ...)`. */
  data: DataPendaftaran;
}

/**
 * Daftar atau ubah pendaftaran seminar. Seminar tidak menyentuh `keanggotaan`: kuota kosong atau 0 berarti tanpa
 * batas; status awal `diterima` bila seleksi otomatis. Periode dan kuota diperiksa pada keadaan transaksi. Daftar di tempat
 * (A-113): pendaftar BARU juga boleh di luar periode selama absen seminar terbuka menurut cermin di dokumen program yang sudah
 * dibaca transaksi ini (`galatJendelaSeminar`); kirim ulang tetap mengikuti periode. Status dan kuota tidak berubah.
 */
export async function daftarSeminar(m: MasukanDaftarSeminar): Promise<HasilDaftar> {
  const { db, uid, email, programId, data } = m;
  const refProg = db.collection(KOLEKSI.program).doc(programId);
  const refPendaftar = refProg.collection(KOLEKSI.pendaftar).doc(uid);
  const refPengguna = db.collection(KOLEKSI.pengguna).doc(uid);

  return bungkusTransaksi(() =>
    db.runTransaction(async (tx) => {
      const sekarangMs = Date.now();
      const [sProgram, sPendaftar, sPengguna] = await tx.getAll(refProg, refPendaftar, refPengguna);

      const program = programTerbit(sProgram);
      const lama = sPendaftar.exists ? (sPendaftar.data() ?? {}) : null;
      const galatWaktu = galatJendelaSeminar(
        jendelaDaftar(konfigPeran(program, "peserta"), sekarangMs),
        cerminSeminarTerbuka(program, sekarangMs),
        lama !== null,
      );
      if (galatWaktu !== null) throw new HttpsError("failed-precondition", galatWaktu);
      if (!sPengguna.exists) throw new HttpsError("failed-precondition", GALAT_PROFIL);

      let status: HasilDaftar["status"];
      if (lama) {
        const galatLama = galatPendaftarLama(lama, "peserta");
        if (galatLama !== null) throw new HttpsError("failed-precondition", galatLama);
        status = lama.status === "diterima" ? "diterima" : "menunggu";
        tx.update(refPendaftar, { data, diperbarui: stempelServer() });
      } else {
        if (kuotaPenuhSeminar(program.kuota, program.jumlahPendaftar)) {
          throw new HttpsError("resource-exhausted", GALAT_KUOTA);
        }
        status = program.seleksi === "otomatis" ? "diterima" : "menunggu";
        tx.create(refPendaftar, {
          uid,
          email,
          programId,
          jenis: "seminar",
          data,
          status,
          kelas: null,
          dibuat: stempelServer(),
          diperbarui: stempelServer(),
        });
        tx.update(refProg, { jumlahPendaftar: FieldValue.increment(1) });
      }

      tx.update(refPengguna, profilUbah(salinanProfil("seminar", "peserta", data as unknown as Record<string, unknown>)));
      return { status, baru: lama === null } satisfies HasilDaftar;
    }, OPSI_TRANSAKSI),
  );
}

// ---------------------------------------------------------------------------------------------
// Pembatalan
// ---------------------------------------------------------------------------------------------

export interface MasukanBatal {
  db: Firestore;
  uid: string;
  programId: string;
}

/**
 * Batalkan pendaftaran sendiri: hapus pendaftar, kurangi penghitung peran (tidak di bawah 0), dan untuk bimbel hapus
 * keanggotaan bila menunjuk program ini. Foto Storage dihapus pemanggil setelah transaksi selesai. Mengembalikan jenis
 * program. Seminar: semantik lama (program terbit dan periode masih buka), dan pendaftar yang sudah tercatat `hadir` ditolak
 * (A-114). Bimbel: `menunggu` boleh batal kapan saja selama program aktif; peserta otomatis hanya selama periode buka.
 */
export async function batalkanPendaftaran(m: MasukanBatal): Promise<{ jenis: JenisProgram }> {
  const { db, uid, programId } = m;
  const refProg = db.collection(KOLEKSI.program).doc(programId);
  const refPendaftar = refProg.collection(KOLEKSI.pendaftar).doc(uid);
  const refAnggota = db.collection(KOLEKSI.keanggotaan).doc(uid);

  return bungkusTransaksi(() =>
    db.runTransaction(async (tx) => {
      const sekarangMs = Date.now();
      const [sProgram, sPendaftar, sAnggota] = await tx.getAll(refProg, refPendaftar, refAnggota);

      const program = sProgram.data();
      if (!sProgram.exists || program === undefined) throw new HttpsError("not-found", GALAT_PROGRAM_TIDAK_ADA);
      const seminar = program.jenis === "seminar";
      if (seminar) {
        if (program.status !== "terbit") throw new HttpsError("not-found", GALAT_PROGRAM_TIDAK_ADA);
        const galatWaktu = galatJendela(jendelaDaftar(konfigPeran(program, "peserta"), sekarangMs), null);
        if (galatWaktu !== null) throw new HttpsError("failed-precondition", galatWaktu);
      } else {
        // Draf dan dihapus tidak terlihat oleh peserta: tak bisa dibedakan dari id yang tidak ada (tidak membocorkan keberadaannya).
        if (programTersembunyi(program.status)) throw new HttpsError("not-found", GALAT_PROGRAM_TIDAK_ADA);
        if (!programAktif(program, sekarangMs)) throw new HttpsError("failed-precondition", GALAT_PROGRAM_TIDAK_AKTIF);
      }

      if (!sPendaftar.exists) throw new HttpsError("not-found", GALAT_BELUM_TERDAFTAR);
      const lama = sPendaftar.data() ?? {};
      // Seminar (A-114): kehadiran yang sudah tercatat mengunci pendaftaran, apa pun statusnya (diperiksa sebelum `putusanBatal`).
      if (seminar && sudahHadirSeminar(lama.hadir)) throw new HttpsError("failed-precondition", GALAT_BATAL_SUDAH_HADIR);
      const peran = peranPendaftar(lama);
      const konfig = konfigPeran(program, peran);
      const putusan = putusanBatal({
        status: lama.status,
        peran,
        seleksi: konfig.seleksi,
        jendela: jendelaDaftar(konfig, sekarangMs),
      });
      if (putusan !== "boleh") throw new HttpsError("failed-precondition", GALAT_DIPUTUSKAN);

      tx.delete(refPendaftar);
      tx.update(refProg, { [konfig.penghitung]: Math.max(0, jumlahDari(program[konfig.penghitung]) - 1) });
      if (!seminar && sAnggota.exists && sAnggota.get("programId") === programId) tx.delete(refAnggota);
      return { jenis: seminar ? ("seminar" as const) : ("bimbel" as const) };
    }, OPSI_TRANSAKSI),
  );
}
