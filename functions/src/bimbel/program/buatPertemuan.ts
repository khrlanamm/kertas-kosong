import { FieldValue, getFirestore, type Firestore } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { bungkusTransaksi, wajibAdmin, wajibMasuk } from "../../akses.js";
import { petakanTransaksiTertutup } from "../pendaftar/umum.js";
import { periksaMasukan, type KeluaranProgramBuatPertemuan, type MasukanProgramBuatPertemuan } from "../skema.js";
import { rencanaPertemuan } from "../struktur.js";
import { sinkronkanPertemuan, strukturProgram } from "./sinkron.js";
import { muatProgram, wajibBimbel, wajibBisaDiubah } from "./umum.js";

export const PESAN_STRUKTUR_BERUBAH = "Struktur berubah saat pertemuan disiapkan. Tekan tombolnya sekali lagi.";

/**
 * Pasang penanda `pertemuanDibuat` HANYA bila struktur program saat ini (dibaca di dalam transaksi) masih menghasilkan himpunan
 * id pertemuan yang sama dengan yang baru disinkronkan. `simpan` yang mengubah struktur di sela sinkronisasi dan penanda
 * dulu bisa meninggalkan program bertanda dibuat dengan slot dan pertemuan yang tidak sesuai; sekarang transaksi ini
 * menolak dengan `aborted` tanpa menulis apa pun, dan panggilan ulang menyinkronkan struktur terbaru.
 *
 * Bila program sudah bertanda, dokumen program tidak disentuh (token `diperbarui` milik `simpan` tetap berlaku), tetapi
 * perbandingan struktur tetap dijalankan supaya admin tahu sinkronisasinya sudah usang.
 */
export async function tandaiPertemuanDibuat(db: Firestore, programId: string, uid: string, idDisinkronkan: ReadonlySet<string>): Promise<void> {
  await bungkusTransaksi(() =>
    petakanTransaksiTertutup(() =>
      db.runTransaction(async (tx) => {
        const { ref, data } = await muatProgram(db, programId, tx);
        wajibBisaDiubah(data);
        const idKini = rencanaPertemuan(strukturProgram(data, { tidakKosong: true })).map((p) => p.id);
        if (idKini.length !== idDisinkronkan.size || idKini.some((id) => !idDisinkronkan.has(id))) {
          throw new HttpsError("aborted", PESAN_STRUKTUR_BERUBAH);
        }
        if (data.pertemuanDibuat === true) return;
        tx.update(ref, { pertemuanDibuat: true, diperbarui: FieldValue.serverTimestamp(), diperbaruiOleh: uid });
      }),
    ),
  );
}

/**
 * `kelolaProgram.buatPertemuan` (kontrak 8.3, admin): samakan slot dan pertemuan dengan struktur program, lalu tandai
 * `pertemuanDibuat` (hanya bila struktur belum berubah sejak disinkronkan, lihat `tandaiPertemuanDibuat`). Idempoten;
 * pertemuan yatim yang kosong dihapus, yang berisi dilaporkan di `peringatan`.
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

  // Tandai di akhir, hanya bila struktur belum berubah sejak disinkronkan.
  await tandaiPertemuanDibuat(db, programId, uid, new Set(rencanaPertemuan(struktur).map((p) => p.id)));

  const keluaran: KeluaranProgramBuatPertemuan = { dibuat: hasil.dibuat, ada: hasil.ada, dihapus: hasil.dihapus, peringatan: hasil.peringatan };
  return keluaran;
}
