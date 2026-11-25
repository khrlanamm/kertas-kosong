import { FieldValue, Timestamp, getFirestore, type Firestore } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { idDokumen, wajibMasuk } from "../../akses.js";
import { berurutan } from "../absen/antrian.js";
import { keHttpsError } from "../absen/galat.js";
import { putuskanTutup, type KeputusanTutup } from "../absen/pembukaan.js";
import { bacaKonteksStaf } from "../absen/staf.js";
import { jalankanTransaksi } from "../absen/transaksi.js";
import { uraiPertemuanAtauGalat } from "../peranSlot.js";
import { CALLABLE, periksaMasukan, type KeluaranPresensiTutup, type MasukanPresensiTutup } from "../skema.js";

/** Masukan transaksi `tutup`: pemanggil, program, dan pertemuan hasil `uraiPertemuanAtauGalat`. */
export interface MasukanJalankanTutup {
  uid: string;
  programId: string;
  pertemuan: { id: string; kelas: string; mapel: string };
}

/**
 * Transaksi `tutup` TANPA antrean per-proses dan tanpa pemetaan ke galat klien (lihat `jalankanBuka`): membaca konteks staf,
 * memutuskan (`putuskanTutup`), dan menulis `absenDibuka = false` serta `absenSampai`. Dipisah supaya tes bisa membalapnya langsung
 * melawan `jalankanBuka` lewat Admin SDK.
 */
export function jalankanTutup(db: Firestore, m: MasukanJalankanTutup): Promise<KeputusanTutup> {
  return jalankanTransaksi(db, async (tx) => {
    const sekarangMs = Date.now();
    const k = await bacaKonteksStaf(db, { uid: m.uid, programId: m.programId, pertemuanId: m.pertemuan.id, kelas: m.pertemuan.kelas, mapel: m.pertemuan.mapel }, tx);
    const hasil = putuskanTutup({ admin: k.admin, fasilitator: k.fasilitator, program: k.program, pertemuan: k.pertemuan, sekarangMs });
    if (hasil.jenis === "tutup") {
      tx.update(k.ref.pertemuan, {
        absenDibuka: false,
        absenSampai: Timestamp.fromMillis(hasil.absenSampaiMs),
        diperbarui: FieldValue.serverTimestamp(),
        diperbaruiOleh: m.uid,
      });
    }
    return hasil;
  });
}

/**
 * `kelolaPresensi.tutup` `{programId, pertemuanId}` (kontrak 8.6): fasilitator slot atau admin menutup absen
 * (`absenDibuka = false`, `absenSampai = sekarang`). Menutup yang sudah tertutup idempoten: tidak ada tulisan dan hasilnya
 * tetap `{ditutup: true}`. Rahasia tidak dihapus; kode lama berhenti berlaku karena absen tertutup.
 */
export async function tutup(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  const galat = periksaMasukan(CALLABLE.kelolaPresensi, req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0] as string);
  const masukan = req.data as MasukanPresensiTutup;
  const programId = idDokumen(masukan.programId, "programId");
  const pertemuan = uraiPertemuanAtauGalat(idDokumen(masukan.pertemuanId, "pertemuanId"));

  const db = getFirestore();
  const putusan = await berurutan(`pertemuan|${programId}|${pertemuan.id}`, () => jalankanTutup(db, { uid, programId, pertemuan }));

  if (putusan.jenis === "tolak") throw keHttpsError(putusan.galat);
  const keluaran: KeluaranPresensiTutup = { ditutup: true };
  return keluaran;
}
