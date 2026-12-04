import { getFirestore } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { idDokumen, wajibMasuk } from "../../akses.js";
import { keHttpsError, tanpaGalatMentah } from "../absen/galat.js";
import { siapkanKodeAbsen } from "../absen/pembukaan.js";
import { siapkanKodeAbsenSeminar } from "../absen/seminar.js";
import { bacaKonteksSeminar, bacaKonteksStaf } from "../absen/staf.js";
import { uraiPertemuanAtauGalat } from "../peranSlot.js";
import { CALLABLE, periksaMasukan, type MasukanKodeAbsen } from "../skema.js";

/**
 * `kodeAbsen` `{programId, pertemuanId}` (kontrak 8.6 dan 9; A-35): fasilitator slot atau admin mengambil token QR dan kode
 * 6 digit untuk jendela sekarang dan 5 berikutnya, dengan periode snapshot dari saat `buka`. Absen harus terbuka sekarang
 * (selain itu `failed-precondition` dengan `details.alasan` `absenTutup`). TANPA penulisan; rahasia tidak pernah ikut keluar.
 * Semua dokumen dibaca dalam satu `getAll` (satu pembacaan konsisten), jadi `bukaKe` rahasia dan pertemuan tidak bisa
 * terbaca dari dua pembukaan berbeda. Jam hanya dari server. Galat yang bukan galat kontrak keluar sebagai `internal` tanpa pesan
 * mentah di log (`tanpaGalatMentah`).
 *
 * Tanpa `pertemuanId`: kode absen SEMINAR (A-112), admin saja, dari rahasia `program/{pid}/rahasia/kunci` (label HMAC
 * `LABEL_KODE_SEMINAR`). Absen harus terbuka menurut rahasia; bentuk keluaran sama.
 */
export const pengendali = tanpaGalatMentah("kodeAbsen", pengendaliKodeAbsen);

async function pengendaliKodeAbsen(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  const galat = periksaMasukan(CALLABLE.kodeAbsen, req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0] as string);
  const masukan = req.data as MasukanKodeAbsen;
  const programId = idDokumen(masukan.programId, "programId");
  if (masukan.pertemuanId === undefined) {
    const k = await bacaKonteksSeminar(getFirestore(), { uid, programId });
    const hasil = siapkanKodeAbsenSeminar({ admin: k.admin, program: k.program, rahasia: k.rahasia, sekarangMs: Date.now() });
    if (hasil.jenis === "tolak") throw keHttpsError(hasil.galat);
    return hasil.keluaran;
  }
  const pertemuan = uraiPertemuanAtauGalat(idDokumen(masukan.pertemuanId, "pertemuanId"));

  const k = await bacaKonteksStaf(getFirestore(), { uid, programId, pertemuanId: pertemuan.id, kelas: pertemuan.kelas, mapel: pertemuan.mapel });
  const hasil = siapkanKodeAbsen(
    { admin: k.admin, fasilitator: k.fasilitator, program: k.program, pertemuan: k.pertemuan, rahasia: k.rahasia, sekarangMs: Date.now() },
    pertemuan.id,
  );
  if (hasil.jenis === "tolak") throw keHttpsError(hasil.galat);
  return hasil.keluaran;
}
