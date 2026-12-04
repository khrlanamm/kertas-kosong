import { getFirestore } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { idDokumen, wajibMasuk } from "../../akses.js";
import { GALAT_BENTUK_KODE, bentukMasukan } from "../kodeJendela.js";
import { uraiPertemuanAtauGalat } from "../peranSlot.js";
import { berurutan } from "./antrian.js";
import { keHttpsError, tanpaGalatMentah } from "./galat.js";
import { jalankanAbsen } from "./transaksi.js";
import { jalankanAbsenSeminar } from "./transaksiSeminar.js";

/**
 * `absen` `{programId, pertemuanId, token? | kode?}` (kontrak 8.6 dan 9; A-02, A-62, A-69): peserta mencatat hadir; admin
 * hanya di program uji. Urutan pemeriksaan persis kontrak:
 * (1) login terverifikasi (pengirim tunggal); (2) id dan bentuk kode di sini (bentuk salah `invalid-argument`, TIDAK dihitung);
 * (3) program aktif, (4) pemanggil, (5) absen terbuka, lalu satu transaksi, di `jalankanAbsen`.
 * Galat absen membawa `details.alasan` (dan `sisaDetik` untuk `terkunci`). Jam hanya dari server: kunci lain di payload
 * (mis. `sekarang`) diabaikan. Permintaan serentak dari akun yang sama diurutkan (antrean di dalam proses) supaya tidak
 * saling mengunci dokumen miliknya sendiri; kebenaran tetap dijaga transaksi (`create` untuk dokumen absen). Galat yang bukan galat
 * kontrak keluar sebagai `internal` tanpa pesan mentah di log (`tanpaGalatMentah`).
 *
 * Tanpa `pertemuanId` (kunci tidak dikirim sama sekali; `null` tetap ditolak sebagai id tidak sah): absen SEMINAR (A-112), dengan
 * antrean yang sama per akun. Keputusan dan transaksinya di `transaksiSeminar.ts`; keluarannya tanpa poin dan peringkat.
 */
export const pengendali = tanpaGalatMentah("absen", pengendaliAbsen);

async function pengendaliAbsen(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  const data: Record<string, unknown> = typeof req.data === "object" && req.data !== null ? (req.data as Record<string, unknown>) : {};
  const programId = idDokumen(data.programId, "programId");
  if (data.pertemuanId === undefined) return absenSeminar(uid, programId, data);
  const pertemuan = uraiPertemuanAtauGalat(idDokumen(data.pertemuanId, "pertemuanId"));
  const bentuk = bentukMasukan(data.token, data.kode);
  if (!bentuk.ok) throw new HttpsError("invalid-argument", GALAT_BENTUK_KODE);

  const hasil = await berurutan(`absen|${uid}`, () =>
    jalankanAbsen(getFirestore(), {
      uid,
      programId,
      pertemuanId: pertemuan.id,
      kelas: pertemuan.kelas,
      mapel: pertemuan.mapel,
      fase: pertemuan.fase,
      bentuk: { jenis: bentuk.jenis, nilai: bentuk.nilai },
    }),
  );
  if (hasil.jenis === "galat") throw keHttpsError(hasil.galat);
  return hasil.keluaran;
}

/** Absen seminar: bentuk kode (salah `invalid-argument`, tidak dihitung), lalu `jalankanAbsenSeminar` di antrean akun. */
async function absenSeminar(uid: string, programId: string, data: Record<string, unknown>): Promise<unknown> {
  const bentuk = bentukMasukan(data.token, data.kode);
  if (!bentuk.ok) throw new HttpsError("invalid-argument", GALAT_BENTUK_KODE);
  const hasil = await berurutan(`absen|${uid}`, () =>
    jalankanAbsenSeminar(getFirestore(), { uid, programId, bentuk: { jenis: bentuk.jenis, nilai: bentuk.nilai } }),
  );
  if (hasil.jenis === "galat") throw keHttpsError(hasil.galat);
  return hasil.keluaran;
}
