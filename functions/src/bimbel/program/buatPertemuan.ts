import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { bungkusTransaksi, wajibAdmin, wajibMasuk } from "../../akses.js";
import { periksaMasukan, type KeluaranProgramBuatPertemuan, type MasukanProgramBuatPertemuan } from "../skema.js";
import { sinkronkanPertemuan, strukturProgram } from "./sinkron.js";
import { muatProgram, wajibBimbel, wajibBisaDiubah } from "./umum.js";

/**
 * `kelolaProgram.buatPertemuan` (kontrak 8.3, admin): samakan slot dan pertemuan dengan struktur program, lalu tandai
 * `pertemuanDibuat`. Idempoten; pertemuan yatim yang kosong dihapus, yang berisi dilaporkan di `peringatan`.
 */
export async function buatPertemuan(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  await wajibAdmin(uid);
  const galat = periksaMasukan("kelolaProgram", req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0]);
  const { programId } = req.data as MasukanProgramBuatPertemuan;

  const db = getFirestore();
  const { data: program } = await muatProgram(db, programId);
  wajibBimbel(program);
  wajibBisaDiubah(program);
  const struktur = strukturProgram(program, { tidakKosong: true });

  const hasil = await sinkronkanPertemuan(db, programId, struktur);

  // Tandai di akhir. Bila sudah ditandai, dokumen program tidak disentuh supaya token `diperbarui` milik `simpan` tetap berlaku.
  await bungkusTransaksi(() =>
    db.runTransaction(async (tx) => {
      const { ref, data } = await muatProgram(db, programId, tx);
      wajibBisaDiubah(data);
      if (data.pertemuanDibuat === true) return;
      tx.update(ref, { pertemuanDibuat: true, diperbarui: FieldValue.serverTimestamp(), diperbaruiOleh: uid });
    }),
  );

  const keluaran: KeluaranProgramBuatPertemuan = { dibuat: hasil.dibuat, ada: hasil.ada, peringatan: hasil.peringatan };
  return keluaran;
}
