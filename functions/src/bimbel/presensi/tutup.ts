import { FieldValue, Timestamp, getFirestore } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { idDokumen, wajibMasuk } from "../../akses.js";
import { berurutan } from "../absen/antrian.js";
import { keHttpsError } from "../absen/galat.js";
import { putuskanTutup } from "../absen/pembukaan.js";
import { bacaKonteksStaf } from "../absen/staf.js";
import { jalankanTransaksi } from "../absen/transaksi.js";
import { uraiPertemuanAtauGalat } from "../peranSlot.js";
import { CALLABLE, periksaMasukan, type KeluaranPresensiTutup, type MasukanPresensiTutup } from "../skema.js";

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
  const putusan = await berurutan(`pertemuan|${programId}|${pertemuan.id}`, () =>
    jalankanTransaksi(db, async (tx) => {
      const sekarangMs = Date.now();
      const k = await bacaKonteksStaf(db, { uid, programId, pertemuanId: pertemuan.id, kelas: pertemuan.kelas, mapel: pertemuan.mapel }, tx);
      const hasil = putuskanTutup({ admin: k.admin, fasilitator: k.fasilitator, program: k.program, pertemuan: k.pertemuan, sekarangMs });
      if (hasil.jenis === "tutup") {
        tx.update(k.ref.pertemuan, {
          absenDibuka: false,
          absenSampai: Timestamp.fromMillis(hasil.absenSampaiMs),
          diperbarui: FieldValue.serverTimestamp(),
          diperbaruiOleh: uid,
        });
      }
      return hasil;
    }),
  );

  if (putusan.jenis === "tolak") throw keHttpsError(putusan.galat);
  const keluaran: KeluaranPresensiTutup = { ditutup: true };
  return keluaran;
}
