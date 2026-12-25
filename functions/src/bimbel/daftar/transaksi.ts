import { FieldValue, Timestamp, type DocumentData, type DocumentSnapshot, type Firestore } from "firebase-admin/firestore";
import { HttpsError } from "firebase-functions/v2/https";
import { bungkusTransaksi } from "../../akses.js";
import { adaTebakanBerjalan, cerminSeminarTerbuka, sudahHadirSeminar } from "../absen/seminar.js";
import { jalurFoto } from "../berkasFoto.js";
import { gantiNamaSlot, koleksiSlot, namaDiSlot } from "../pendaftar/umum.js";
import { jendelaDaftar, konfigPeran, programAktif, programArsip, putusanKunci, type KeanggotaanLama } from "../peran.js";
import { idDokumenAman, KOLEKSI, type JenisProgram, type Peran } from "../skema.js";
import {
  galatJendela,
  galatJendelaSeminar,
  galatPendaftarLama,
  galatProgramBerakhir,
  galatProgramLain,
  GALAT_BATAL_ABSEN_DIBUKA,
  GALAT_BATAL_SUDAH_HADIR,
  GALAT_BELUM_TERDAFTAR,
  GALAT_DIPUTUSKAN,
  GALAT_KUOTA,
  GALAT_PROGRAM_TIDAK_ADA,
  GALAT_PROGRAM_TIDAK_AKTIF,
  jumlahDari,
  kuotaPenuhBimbel,
  kuotaPenuhSeminar,
  peranPendaftar,
  programTersembunyi,
  putusanBatal,
  statusAwal,
} from "./aturan.js";
import type { HasilSusun, KeadaanDaftar } from "./susun.js";

/**
 * Transaksi pendaftaran dan pembatalan (kontrak 8.1 dan 8.2). Semua keadaan yang menentukan keputusan dibaca di DALAM
 * transaksi (program, pendaftar, keanggotaan, profil), jadi periode, kuota, kunci satu-program, kelengkapan profil, jenjang,
 * dan pertanyaan diperiksa pada keadaan terbaru. Tidak ada efek samping di luar Firestore di dalam transaksi: foto dan berkas
 * jawaban ditangani pemanggil.
 */

/**
 * Pendaftaran serentak ke satu program berebut penghitung, jadi percobaan ulang bawaan Admin SDK (5) dinaikkan sedikit.
 * Jangan lebih tinggi tanpa menghitung jeda: SDK menunggu 1 detik x 1,5^k (jitter +-50%) sebelum percobaan ke-(k+2), jadi
 * 10 percobaan butuh sekitar 75 detik, terlalu lama untuk orang yang menunggu di formulir (timeout fungsi 120 detik), jadi percobaan terakhirnya praktis tak pernah
 * tercapai (hanya menyesatkan). 6 percobaan butuh sekitar 13 detik. `test/unit/transaksi-percobaan.test.mjs` menjaga batas ini.
 */
export const OPSI_TRANSAKSI = { maxAttempts: 6 } as const;

export interface HasilDaftar {
  status: "menunggu" | "diterima";
  /** True bila dokumen pendaftar baru dibuat (bukan kirim ulang). */
  baru: boolean;
  /** Berkas jawaban lama yang tidak dirujuk lagi; pemanggil menghapusnya. */
  lepas: string[];
}

/** `susunPendaftaran` yang sudah terikat pada kiriman: dijalankan transaksi pada keadaan terbaru. */
export type Susun = (keadaan: KeadaanDaftar) => HasilSusun;

function programTerbit(snap: DocumentSnapshot): DocumentData {
  const data = snap.data();
  if (!snap.exists || data === undefined || data.status !== "terbit") {
    throw new HttpsError("not-found", GALAT_PROGRAM_TIDAK_ADA);
  }
  return data;
}

const stempelServer = () => FieldValue.serverTimestamp();

// ---------------------------------------------------------------------------------------------
// Pendaftaran bimbel
// ---------------------------------------------------------------------------------------------

export interface MasukanDaftarBimbel {
  db: Firestore;
  uid: string;
  email: string;
  programId: string;
  peran: Peran;
  /** `setuju.pada` belum ada di hasilnya, diisi di sini. Foto dan berkas baru sudah ditulis pemanggil ke Storage. */
  susun: Susun;
}

/**
 * Daftar atau ubah pendaftaran bimbel. Urutan galat: program, periode, isi pendaftaran (`susunPendaftaran`), pendaftar lama
 * (ditolak, peran lain), kuota, kunci. Mengembalikan status pendaftar (kirim ulang tidak mengubah status dan tidak menaikkan penghitung).
 *
 * Staf yang sudah diterima: namanya di `slot` yang ia pegang ikut disesuaikan dengan izin `tampilTim` dan nama terbarunya (A-219).
 */
export async function daftarBimbel(m: MasukanDaftarBimbel): Promise<HasilDaftar> {
  const { db, uid, email, programId, peran, susun } = m;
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
      // Program yang sudah berakhir (A-72) atau yang data pesertanya sudah dihapus (A-209) menutup pendaftaran walau jendela
      // peran masih terbuka. Pengendali memeriksanya lebih dulu, sebelum foto ditulis; ini pemeriksaan ulang pada keadaan terbaru.
      if (programArsip(program) || !programAktif(program, sekarangMs)) throw new HttpsError("failed-precondition", galatProgramBerakhir(peran));
      const lama = sPendaftar.exists ? (sPendaftar.data() ?? {}) : null;
      const siap = susun({ program, konfig, profil: sPengguna.data(), lama, sekarang: new Date(sekarangMs) });
      const { data } = siap;
      if (lama) {
        const galatLama = galatPendaftarLama(lama, peran);
        if (galatLama !== null) throw new HttpsError("failed-precondition", galatLama);
      }
      if (!lama && kuotaPenuhBimbel(konfig.kuota, program[konfig.penghitung])) throw new HttpsError("resource-exhausted", GALAT_KUOTA);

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

      // Nama staf di slot terbaca semua akun portal, jadi izin yang dicabut berlaku saat itu juga, tidak menunggu admin menyimpan
      // penempatan lagi (A-219). Dibaca sebelum tulisan pertama, di transaksi yang sama, supaya tidak berebut dengan `aturSlot`.
      const namaStaf = lama?.status === "diterima" && peran !== "peserta" ? namaDiSlot({ data }, uid) : null;
      const sSlot = namaStaf === null ? null : await tx.get(koleksiSlot(db, programId));

      // Semua pemeriksaan lolos: tulis.
      const statusAkhir = lama ? (lama.status === "diterima" ? "diterima" : "menunggu") : statusAwal(peran, konfig.seleksi);
      const dataTulis = { ...data, setuju: { ...data.setuju, pada: Timestamp.fromMillis(sekarangMs) } };

      if (lama) {
        tx.update(refPendaftar, {
          data: dataTulis,
          peran,
          fotoPath,
          diperbarui: stempelServer(),
        });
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

      if (namaStaf !== null) {
        for (const d of sSlot?.docs ?? []) {
          const bidang = gantiNamaSlot(d.data(), uid, namaStaf);
          if (bidang !== null) tx.update(d.ref, { ...bidang, diperbarui: stempelServer() });
        }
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

      return { status: statusAkhir, baru: lama === null, lepas: siap.lepas } satisfies HasilDaftar;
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
  susun: Susun;
}

/**
 * Daftar atau ubah pendaftaran seminar. Seminar tidak menyentuh `keanggotaan`: kuota kosong atau 0 berarti tanpa
 * batas; status awal `diterima` bila seleksi otomatis. Periode dan kuota diperiksa pada keadaan transaksi. Daftar di tempat
 * (A-113): pendaftar BARU juga boleh di luar periode selama absen seminar terbuka menurut cermin di dokumen program yang sudah
 * dibaca transaksi ini (`galatJendelaSeminar`); kirim ulang tetap mengikuti periode. Status dan kuota tidak berubah.
 */
export async function daftarSeminar(m: MasukanDaftarSeminar): Promise<HasilDaftar> {
  const { db, uid, email, programId, susun } = m;
  const refProg = db.collection(KOLEKSI.program).doc(programId);
  const refPendaftar = refProg.collection(KOLEKSI.pendaftar).doc(uid);
  const refPengguna = db.collection(KOLEKSI.pengguna).doc(uid);

  return bungkusTransaksi(() =>
    db.runTransaction(async (tx) => {
      const sekarangMs = Date.now();
      const [sProgram, sPendaftar, sPengguna] = await tx.getAll(refProg, refPendaftar, refPengguna);

      const program = programTerbit(sProgram);
      const lama = sPendaftar.exists ? (sPendaftar.data() ?? {}) : null;
      const absenTerbuka = cerminSeminarTerbuka(program, sekarangMs);
      const konfig = konfigPeran(program, "peserta");
      const galatWaktu = galatJendelaSeminar(jendelaDaftar(konfig, sekarangMs), absenTerbuka, lama !== null);
      if (galatWaktu !== null) throw new HttpsError("failed-precondition", galatWaktu);
      if (programArsip(program)) throw new HttpsError("failed-precondition", galatProgramBerakhir(null));
      const siap = susun({ program, konfig, profil: sPengguna.data(), lama, sekarang: new Date(sekarangMs) });
      const data = { ...siap.data, setuju: { ...siap.data.setuju, pada: Timestamp.fromMillis(sekarangMs) } };
      if (lama) {
        const galatLama = galatPendaftarLama(lama, "peserta");
        if (galatLama !== null) throw new HttpsError("failed-precondition", galatLama);
      }

      let status: HasilDaftar["status"];
      if (lama) {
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

      return { status, baru: lama === null, lepas: siap.lepas } satisfies HasilDaftar;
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
 * program. Seminar: `menunggu` boleh batal kapan saja selama program terbit; yang diterima otomatis hanya selama periode buka
 * (A-219). Pendaftar yang sudah tercatat `hadir` ditolak (A-114), dan selama absen dibuka begitu juga yang sudah salah memasukkan
 * kode (A-219). Bimbel: `menunggu` boleh batal kapan saja selama program aktif; peserta otomatis hanya selama periode buka.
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
      } else {
        // Draf dan dihapus tidak terlihat oleh peserta: tak bisa dibedakan dari id yang tidak ada (tidak membocorkan keberadaannya).
        if (programTersembunyi(program.status)) throw new HttpsError("not-found", GALAT_PROGRAM_TIDAK_ADA);
        if (!programAktif(program, sekarangMs)) throw new HttpsError("failed-precondition", GALAT_PROGRAM_TIDAK_AKTIF);
      }

      if (!sPendaftar.exists) throw new HttpsError("not-found", GALAT_BELUM_TERDAFTAR);
      const lama = sPendaftar.data() ?? {};
      // Seminar (A-114): kehadiran yang sudah tercatat mengunci pendaftaran, apa pun statusnya (diperiksa sebelum `putusanBatal`).
      if (seminar && sudahHadirSeminar(lama.hadir)) throw new HttpsError("failed-precondition", GALAT_BATAL_SUDAH_HADIR);
      if (seminar && adaTebakanBerjalan(program, lama, sekarangMs)) throw new HttpsError("failed-precondition", GALAT_BATAL_ABSEN_DIBUKA);
      const peran = peranPendaftar(lama);
      const konfig = konfigPeran(program, peran);
      const jendela = jendelaDaftar(konfig, sekarangMs);
      const galatWaktu = seminar && lama.status !== "menunggu" ? galatJendela(jendela, null) : null;
      if (galatWaktu !== null) throw new HttpsError("failed-precondition", galatWaktu);
      const putusan = putusanBatal({ status: lama.status, peran, seleksi: konfig.seleksi, jendela });
      if (putusan !== "boleh") throw new HttpsError("failed-precondition", GALAT_DIPUTUSKAN);

      tx.delete(refPendaftar);
      tx.update(refProg, { [konfig.penghitung]: Math.max(0, jumlahDari(program[konfig.penghitung]) - 1) });
      if (!seminar && sAnggota.exists && sAnggota.get("programId") === programId) tx.delete(refAnggota);
      return { jenis: seminar ? ("seminar" as const) : ("bimbel" as const) };
    }, OPSI_TRANSAKSI),
  );
}
