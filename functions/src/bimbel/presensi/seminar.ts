/**
 * Aksi absen SEMINAR di `kelolaPresensi` (admin saja; kontrak 8.6 bagian seminar, A-112 sampai A-116): `bukaSeminar`,
 * `tutupSeminar`, `hadirSeminar`, dan `hapusHadirSeminar`. Keputusan ada di `absen/seminar.ts` (murni).
 *
 * Sengaja TIDAK memakai `wajibProgramAktif`/`wajibBimbel` (menolak seminar) maupun `programAktif` (menerima `draf`): status program
 * diperiksa `periksaProgramSeminar`. `bukaSeminar` dan `tutupSeminar` menulis rahasia dan cermin program dalam SATU transaksi yang
 * hanya membaca program dan rahasia, dan TIDAK menulis `diperbarui`/`diperbaruiOleh` program: penanda itu dipakai `simpan` untuk
 * menolak suntingan basi (`PESAN_BASI`), dan membuka absen bukan suntingan program.
 */
import { randomBytes } from "node:crypto";
import { FieldValue, Timestamp, getFirestore, type DocumentData, type DocumentSnapshot, type Firestore } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { idDokumen, wajibAdmin, wajibMasuk } from "../../akses.js";
import { berurutan } from "../absen/antrian.js";
import { keHttpsError } from "../absen/galat.js";
import { kunciRahasiaBaru, type PembangkitAcak } from "../absen/pembukaan.js";
import {
  periksaProgramSeminar,
  putuskanBukaSeminar,
  putuskanHadirSeminar,
  putuskanHapusHadirSeminar,
  putuskanTutupSeminar,
  type AksiSeminar,
  type KeputusanBukaSeminar,
  type KeputusanTutupSeminar,
} from "../absen/seminar.js";
import { jalankanTransaksi } from "../absen/transaksi.js";
import { refPendaftarSeminar, refRahasiaSeminar } from "../absen/transaksiSeminar.js";
import { refProgram } from "../program/umum.js";
import {
  CALLABLE,
  periksaMasukan,
  type KeluaranPresensiBukaSeminar,
  type KeluaranPresensiHadirSeminar,
  type KeluaranPresensiHapusHadirSeminar,
  type KeluaranPresensiTutupSeminar,
  type MasukanPresensiBukaSeminar,
  type MasukanPresensiHadirSeminar,
  type MasukanPresensiTutupSeminar,
} from "../skema.js";

const dok = (s: DocumentSnapshot): DocumentData | null => (s.exists ? (s.data() ?? null) : null);

/** Masuk, admin, lalu bentuk masukan (sesudah peran, supaya orang luar tidak mendapat petunjuk bentuk). */
async function gerbangAdmin(req: CallableRequest): Promise<string> {
  const uid = wajibMasuk(req);
  await wajibAdmin(uid);
  const galat = periksaMasukan(CALLABLE.kelolaPresensi, req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0]);
  return uid;
}

// ---------------------------------------------------------------------------------------------
// bukaSeminar dan tutupSeminar
// ---------------------------------------------------------------------------------------------

/**
 * Transaksi `bukaSeminar` TANPA antrean per proses dan tanpa pemetaan ke galat klien (tes memanggilnya langsung): baca program
 * dan rahasia, putuskan (`putuskanBukaSeminar`), lalu tulis rahasia baru dan cermin program. `acak` menyuntik pembangkit rahasia.
 */
export function jalankanBukaSeminar(
  db: Firestore,
  m: { programId: string; rotasi: boolean },
  acak: PembangkitAcak = randomBytes,
): Promise<KeputusanBukaSeminar> {
  return jalankanTransaksi(db, async (tx) => {
    const sekarangMs = Date.now();
    const refProg = refProgram(db, m.programId);
    const refRahasia = refRahasiaSeminar(db, m.programId);
    const [sProgram, sRahasia] = await tx.getAll(refProg, refRahasia);
    const hasil = putuskanBukaSeminar({ program: dok(sProgram), rahasia: dok(sRahasia), rotasi: m.rotasi, sekarangMs });
    if (hasil.jenis === "buka") {
      const absenSampai = Timestamp.fromMillis(hasil.absenSampaiMs);
      tx.set(refRahasia, {
        kunci: kunciRahasiaBaru(acak),
        bukaKe: hasil.bukaKe,
        periodeDetik: hasil.periodeDetik,
        dibuka: true,
        absenSampai,
        dibuat: FieldValue.serverTimestamp(),
      });
      tx.update(refProg, { absenDibuka: true, absenSampai, bukaKe: hasil.bukaKe });
    }
    return hasil;
  });
}

/** Transaksi `tutupSeminar` (lihat `jalankanBukaSeminar`): `dibuka = false` dan `absenSampai = min(sekarang, lama)` di keduanya. */
export function jalankanTutupSeminar(db: Firestore, m: { programId: string }): Promise<KeputusanTutupSeminar> {
  return jalankanTransaksi(db, async (tx) => {
    const sekarangMs = Date.now();
    const refProg = refProgram(db, m.programId);
    const refRahasia = refRahasiaSeminar(db, m.programId);
    const [sProgram, sRahasia] = await tx.getAll(refProg, refRahasia);
    const hasil = putuskanTutupSeminar({ program: dok(sProgram), rahasia: dok(sRahasia), sekarangMs });
    if (hasil.jenis === "tutup") {
      const absenSampai = Timestamp.fromMillis(hasil.absenSampaiMs);
      if (hasil.tulisRahasia) tx.update(refRahasia, { dibuka: false, absenSampai });
      tx.update(refProg, { absenDibuka: false, absenSampai });
    }
    return hasil;
  });
}

/**
 * `kelolaPresensi.bukaSeminar` `{programId, rotasi?}`: admin membuka absen seminar (program `terbit`). Sudah terbuka dan bukan
 * `rotasi`: keadaan sekarang dikembalikan tanpa memutar rahasia (aman klik ganda). Selain itu rahasia baru 32 byte, `bukaKe + 1`,
 * periode `POIN_BAWAAN.kodeDetik`, dan `absenSampai = sekarang + BATAS.absenSeminarMenit`. `hadir` yang sudah ada tetap.
 */
export async function bukaSeminar(req: CallableRequest): Promise<unknown> {
  await gerbangAdmin(req);
  const masukan = req.data as MasukanPresensiBukaSeminar;
  const programId = idDokumen(masukan.programId, "programId");
  const rotasi = masukan.rotasi === true;
  const db = getFirestore();
  const putusan = await berurutan(`seminar|${programId}`, () => jalankanBukaSeminar(db, { programId, rotasi }));
  if (putusan.jenis === "tolak") throw keHttpsError(putusan.galat);
  const keluaran: KeluaranPresensiBukaSeminar = { absenDibuka: true, absenSampaiMs: putusan.absenSampaiMs, bukaKe: putusan.bukaKe };
  return keluaran;
}

/**
 * `kelolaPresensi.tutupSeminar` `{programId}`: admin menutup absen seminar (program `terbit` atau `selesai`). Idempoten: yang
 * sudah tertutup tidak ditulis ulang. Rahasia tidak dihapus; kode lama berhenti berlaku karena absen tertutup.
 */
export async function tutupSeminar(req: CallableRequest): Promise<unknown> {
  await gerbangAdmin(req);
  const masukan = req.data as MasukanPresensiTutupSeminar;
  const programId = idDokumen(masukan.programId, "programId");
  const db = getFirestore();
  const putusan = await berurutan(`seminar|${programId}`, () => jalankanTutupSeminar(db, { programId }));
  if (putusan.jenis === "tolak") throw keHttpsError(putusan.galat);
  const keluaran: KeluaranPresensiTutupSeminar = { ditutup: true };
  return keluaran;
}

// ---------------------------------------------------------------------------------------------
// hadirSeminar dan hapusHadirSeminar
// ---------------------------------------------------------------------------------------------

/**
 * Program dibaca SEKALI di luar transaksi (seperti `muatKonteksPresensi`): transaksi hanya membaca pendaftar sasaran, jadi tidak
 * berebut dokumen program dengan pendaftar di tempat.
 */
async function wajibProgramSeminar(db: Firestore, programId: string, aksi: AksiSeminar): Promise<void> {
  const galat = periksaProgramSeminar(dok(await refProgram(db, programId).get()), aksi);
  if (galat !== null) throw keHttpsError(galat);
}

/**
 * `kelolaPresensi.hadirSeminar` `{programId, uid}`: admin mencatat hadir manual (program `terbit` atau `selesai`). Sasaran harus
 * pendaftar `diterima`. Menulis `hadir {waktu: stempel server, cara: 'manual', olehUid: admin}` dan menghapus `coba`. Yang sudah
 * hadir (cara apa pun) tidak ditimpa: `sudahAbsen` (idempoten).
 */
export async function hadirSeminar(req: CallableRequest): Promise<unknown> {
  const adminUid = await gerbangAdmin(req);
  const masukan = req.data as MasukanPresensiHadirSeminar;
  const programId = idDokumen(masukan.programId, "programId");
  const sasaran = idDokumen(masukan.uid, "uid");
  const db = getFirestore();
  await wajibProgramSeminar(db, programId, "hadirSeminar");

  const ref = refPendaftarSeminar(db, programId, sasaran);
  const keluaran = await berurutan(`seminar|${programId}|${sasaran}`, () =>
    jalankanTransaksi(db, async (tx): Promise<KeluaranPresensiHadirSeminar> => {
      const putusan = putuskanHadirSeminar(dok(await tx.get(ref)));
      if (putusan.jenis === "tolak") throw keHttpsError(putusan.galat);
      if (putusan.jenis === "sudahAbsen") return { status: "sudahAbsen" };
      tx.update(ref, { hadir: { waktu: FieldValue.serverTimestamp(), cara: "manual", olehUid: adminUid }, coba: FieldValue.delete() });
      return { status: "berhasil" };
    }),
  );
  return keluaran;
}

/**
 * `kelolaPresensi.hapusHadirSeminar` `{programId, uid}`: admin menghapus `hadir` pendaftar (program `terbit` atau `selesai`).
 * Kolom `hadir` dihapus (bukan diisi null). Idempoten: pendaftar yang tidak ada atau belum hadir memberi `{dihapus: false}` tanpa
 * tulisan. Status pendaftar tidak diperiksa, supaya `hadir` milik orang yang sudah dikembalikan ke `menunggu` tetap bisa dibersihkan.
 */
export async function hapusHadirSeminar(req: CallableRequest): Promise<unknown> {
  await gerbangAdmin(req);
  const masukan = req.data as MasukanPresensiHadirSeminar;
  const programId = idDokumen(masukan.programId, "programId");
  const sasaran = idDokumen(masukan.uid, "uid");
  const db = getFirestore();
  await wajibProgramSeminar(db, programId, "hapusHadirSeminar");

  const ref = refPendaftarSeminar(db, programId, sasaran);
  const keluaran = await berurutan(`seminar|${programId}|${sasaran}`, () =>
    jalankanTransaksi(db, async (tx): Promise<KeluaranPresensiHapusHadirSeminar> => {
      if (!putuskanHapusHadirSeminar(dok(await tx.get(ref)))) return { dihapus: false };
      tx.update(ref, { hadir: FieldValue.delete() });
      return { dihapus: true };
    }),
  );
  return keluaran;
}
