import { getFirestore } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { idDokumen, wajibAdmin, wajibMasuk } from "../../akses.js";
import { jalurJawabanDaftarSah } from "../daftar/jawaban.js";
import { bacaBerkasJawaban } from "../kabar/berkas.js";
import { GALAT_BERKAS_TIDAK_ADA, keluaranBerkas } from "../kabar/murni.js";
import { KOLEKSI, periksaMasukan, type MasukanAmbilFotoJawaban } from "../skema.js";

/**
 * `ambilFoto {aksi: 'jawaban', programId, uid?, qid}` (kontrak 8.9, A-166): satu berkas jawaban pendaftaran sebagai
 * `{tipe, base64, nama}`, untuk pemiliknya (`uid` kosong atau sama) atau admin. Jalurnya dibaca dari dokumen pendaftar, bukan
 * dari klien, dan harus sah untuk program, orang, dan pertanyaan itu. Urutan galat: masukan, hak, lalu keberadaan berkas.
 */
export async function jawaban(req: CallableRequest): Promise<unknown> {
  const pemanggil = wajibMasuk(req);
  const galat = periksaMasukan("ambilFoto", req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0] ?? "Masukan tidak valid.");
  const m = req.data as MasukanAmbilFotoJawaban;
  const programId = idDokumen(m.programId, "programId");
  const pemilik = idDokumen(m.uid ?? pemanggil, "uid");
  if (pemilik !== pemanggil) await wajibAdmin(pemanggil);

  const snap = await getFirestore().collection(KOLEKSI.program).doc(programId).collection(KOLEKSI.pendaftar).doc(pemilik).get();
  const isian = snap.get("data.isian") as Record<string, { berkas?: { path?: unknown; nama?: unknown } }> | undefined;
  const berkas = isian !== undefined && Object.hasOwn(isian, m.qid) ? isian[m.qid]?.berkas : undefined;
  const path = berkas?.path;
  const byte = jalurJawabanDaftarSah(path, programId, pemilik, m.qid) ? await bacaBerkasJawaban(path) : null;
  const keluaran = byte === null ? null : keluaranBerkas(byte, typeof berkas?.nama === "string" ? berkas.nama : "");
  if (keluaran === null) throw new HttpsError("not-found", GALAT_BERKAS_TIDAK_ADA);
  return keluaran;
}
