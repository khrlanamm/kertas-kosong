import { FieldValue, Timestamp, getFirestore, type DocumentData, type DocumentReference } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { bebasDuplikat, bungkusTransaksi, idDokumen, wajibAdmin, wajibMasuk } from "../../akses.js";
import { KOLEKSI, periksaMasukan, uraiIdPertemuan, type KeluaranProgramAturJadwal, type MasukanProgramAturJadwal } from "../skema.js";
import { rencanaPertemuan } from "../struktur.js";
import { peringatanBentrokAman, periksaItemJadwal } from "./jadwalPembantu.js";
import { strukturProgram } from "./sinkron.js";
import { muatProgram, wajibBimbel, wajibBisaDiubah } from "./umum.js";

/**
 * Id pada daftar mentah diperiksa duplikatnya sebelum validasi bentuk, supaya pesannya persis kontrak
 * ("Daftar memuat duplikat."). Daftar yang bentuknya salah dibiarkan untuk `periksaMasukan`.
 */
function periksaDuplikat(data: unknown): void {
  if (typeof data !== "object" || data === null) return;
  const daftar = (data as { pertemuan?: unknown }).pertemuan;
  if (!Array.isArray(daftar)) return;
  if (daftar.every((x) => typeof x === "object" && x !== null && typeof (x as { id?: unknown }).id === "string")) {
    bebasDuplikat(daftar, "id");
  }
}

/**
 * `kelolaProgram.aturJadwal` (kontrak 8.3, A-28, admin): isi atau kosongkan jam pertemuan. Semua item diperiksa dulu;
 * satu galat menghentikan seluruhnya (tanpa penerapan sebagian). Sesudah menulis, peringatan bentrok dihitung atas semua
 * pertemuan terjadwal program dan tidak pernah memblokir: bila pembacaannya gagal, jadwal yang sudah tersimpan tetap
 * dilaporkan berhasil dengan daftar peringatan kosong (galatnya dicatat tanpa data pribadi).
 */
export async function aturJadwal(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  await wajibAdmin(uid);
  periksaDuplikat(req.data);
  const galat = periksaMasukan("kelolaProgram", req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0]);
  const { programId, pertemuan: daftar } = req.data as MasukanProgramAturJadwal;

  const db = getFirestore();
  await bungkusTransaksi(() =>
    db.runTransaction(async (tx) => {
      const { ref, data: program } = await muatProgram(db, programId, tx);
      wajibBimbel(program);
      wajibBisaDiubah(program);
      const struktur = strukturProgram(program);
      const rencana = new Set(rencanaPertemuan(struktur).map((p) => p.id));
      const koleksi = ref.collection(KOLEKSI.pertemuan);
      const refs = daftar.map((item) => koleksi.doc(idDokumen(item.id, "id")));
      const snaps = await tx.getAll(...refs);

      const pembaruan: { ref: DocumentReference; data: DocumentData }[] = [];
      daftar.forEach((item, i) => {
        const urai = uraiIdPertemuan(item.id);
        const fase = urai === null ? undefined : struktur.fase.find((f) => f.no === urai.fase);
        // Pertemuan di luar struktur sekarang (yatim) tidak bisa dijadwalkan: sama dengan tidak ada.
        if (!snaps[i].exists || !rencana.has(item.id) || fase === undefined) throw new HttpsError("not-found", "Pertemuan tidak ditemukan.");
        const galatWaktu = periksaItemJadwal(fase, item.mulaiMs, item.selesaiMs);
        if (galatWaktu !== null) throw new HttpsError("invalid-argument", galatWaktu);
        const data: DocumentData = {
          mulai: item.mulaiMs === null ? null : Timestamp.fromMillis(item.mulaiMs),
          selesai: item.selesaiMs === null ? null : Timestamp.fromMillis(item.selesaiMs),
          diperbarui: FieldValue.serverTimestamp(),
          diperbaruiOleh: uid,
        };
        if (item.judul !== undefined) data.judul = item.judul;
        pembaruan.push({ ref: refs[i], data });
      });
      for (const p of pembaruan) tx.update(p.ref, p.data);
    }),
  );

  const keluaran: KeluaranProgramAturJadwal = { diterapkan: daftar.length, peringatan: await peringatanBentrokAman(db, programId) };
  return keluaran;
}
