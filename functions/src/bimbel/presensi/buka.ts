import { randomBytes } from "node:crypto";
import { FieldValue, Timestamp, getFirestore, type Firestore } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { idDokumen, wajibMasuk } from "../../akses.js";
import { berurutan } from "../absen/antrian.js";
import { keHttpsError } from "../absen/galat.js";
import { kunciRahasiaBaru, putuskanBuka, type KeputusanBuka, type PembangkitAcak } from "../absen/pembukaan.js";
import { bacaKonteksStaf } from "../absen/staf.js";
import { jalankanTransaksi } from "../absen/transaksi.js";
import { uraiPertemuanAtauGalat } from "../peranSlot.js";
import { CALLABLE, periksaMasukan, type KeluaranPresensiBuka, type MasukanPresensiBuka } from "../skema.js";

/** Masukan transaksi `buka`: pemanggil, program, pertemuan hasil `uraiPertemuanAtauGalat`, dan apakah rahasia harus diputar. */
export interface MasukanJalankanBuka {
  uid: string;
  programId: string;
  pertemuan: { id: string; kelas: string; mapel: string };
  rotasi: boolean;
}

/**
 * Transaksi `buka` TANPA antrean per-proses dan tanpa pemetaan ke galat klien: membaca slot, program, pertemuan, dan rahasia, lalu
 * memutuskan (`putuskanBuka`) dan menulis rahasia baru bersama `bukaKe` dan pertemuan yang dibuka. Dipisah dari `buka` supaya tes
 * bisa memanggilnya langsung dengan Admin SDK dan membuktikan atomisitas transaksinya (antrean di `buka` hanya pengurang
 * rebutan di satu proses). `acak` menyuntik pembangkit rahasia (bawaan `crypto.randomBytes`).
 */
export function jalankanBuka(db: Firestore, m: MasukanJalankanBuka, acak: PembangkitAcak = randomBytes): Promise<KeputusanBuka> {
  return jalankanTransaksi(db, async (tx) => {
    const sekarangMs = Date.now();
    const k = await bacaKonteksStaf(db, { uid: m.uid, programId: m.programId, pertemuanId: m.pertemuan.id, kelas: m.pertemuan.kelas, mapel: m.pertemuan.mapel }, tx);
    const hasil = putuskanBuka({
      admin: k.admin,
      fasilitator: k.fasilitator,
      program: k.program,
      pertemuan: k.pertemuan,
      rahasia: k.rahasia,
      rotasi: m.rotasi,
      sekarangMs,
    });
    if (hasil.jenis === "buka") {
      tx.set(k.ref.rahasia, {
        kunci: kunciRahasiaBaru(acak),
        bukaKe: hasil.bukaKe,
        periodeDetik: hasil.periodeDetik,
        dibuat: FieldValue.serverTimestamp(),
      });
      tx.update(k.ref.pertemuan, {
        absenDibuka: true,
        absenSampai: Timestamp.fromMillis(hasil.absenSampaiMs),
        bukaKe: hasil.bukaKe,
        diperbarui: FieldValue.serverTimestamp(),
        diperbaruiOleh: m.uid,
      });
    }
    return hasil;
  });
}

/**
 * `kelolaPresensi.buka` `{programId, pertemuanId, rotasi?}` (kontrak 8.6, 9; A-63): fasilitator slot atau admin membuka absen.
 * Keputusan ada di `putuskanBuka` (murni), pelaksanaannya di `jalankanBuka`. Satu transaksi membaca slot, program, pertemuan, dan
 * rahasia; bila sudah terbuka dan bukan `rotasi`, keadaan sekarang dikembalikan TANPA memutar rahasia (aman klik ganda). Selain
 * itu rahasia baru (32 byte acak, `kunciRahasiaBaru`) ditulis di `pertemuan/{id}/rahasia/kunci` bersama `bukaKe` baru, periode
 * snapshot, dan pertemuan dibuka. Jam hanya dari server. Permintaan serentak untuk pertemuan yang sama diurutkan (antrean di
 * dalam proses).
 */
export async function buka(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  const galat = periksaMasukan(CALLABLE.kelolaPresensi, req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0] as string);
  const masukan = req.data as MasukanPresensiBuka;
  const programId = idDokumen(masukan.programId, "programId");
  const pertemuan = uraiPertemuanAtauGalat(idDokumen(masukan.pertemuanId, "pertemuanId"));
  const rotasi = masukan.rotasi === true;

  const db = getFirestore();
  const putusan = await berurutan(`pertemuan|${programId}|${pertemuan.id}`, () => jalankanBuka(db, { uid, programId, pertemuan, rotasi }));

  if (putusan.jenis === "tolak") throw keHttpsError(putusan.galat);
  const keluaran: KeluaranPresensiBuka = { absenDibuka: true, absenSampaiMs: putusan.absenSampaiMs, bukaKe: putusan.bukaKe };
  return keluaran;
}
