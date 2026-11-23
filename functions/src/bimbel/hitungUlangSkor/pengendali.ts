import { getFirestore, type DocumentData, type Firestore } from "firebase-admin/firestore";
import { error as catatGalat } from "firebase-functions/logger";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { idDokumen, wajibAdmin, wajibMasuk } from "../../akses.js";
import { jalankanBerbatas } from "../pendaftar/umum.js";
import { LIMIT_KEANGGOTAAN, halamanUid, jalankanTransaksi, pesertaDiterima, refKeanggotaan, refSkor, wajibProgramBimbelBelumDihapus } from "../presensi/umum.js";
import { muatProgram, refProgram } from "../program/umum.js";
import { siapkanSkor, terapkanSkor } from "../skor.js";
import {
  BATAS,
  CALLABLE,
  KOLEKSI,
  idDokumenAman,
  periksaMasukan,
  type KeluaranHitungUlangSkor,
  type MasukanHitungUlangSkor,
} from "../skema.js";

/** Transaksi per uid yang berjalan serentak dalam satu halaman. */
const KONKURENSI = 10;

/**
 * Semua uid yang perlu diperiksa: gabungan peserta `diterima` program ini (`keanggotaan where programId`, limit 900) dan
 * dokumen `skor` yang ada (hanya id dibaca). Uid yang bukan id dokumen aman tidak mungkin ditulis fungsi mana pun dan tidak
 * bisa dilewatkan lewat `setelahUid`, jadi dilewati.
 */
async function kumpulkanUid(db: Firestore, programId: string): Promise<string[]> {
  const [anggota, skor] = await Promise.all([
    db
      .collection(KOLEKSI.keanggotaan)
      .where("programId", "==", programId)
      .select("programId", "peran", "status")
      .limit(LIMIT_KEANGGOTAAN)
      .get(),
    refProgram(db, programId).collection(KOLEKSI.skor).select().get(),
  ]);
  const uid = new Set<string>();
  for (const d of anggota.docs) if (pesertaDiterima(d.data(), programId) !== null) uid.add(d.id);
  for (const d of skor.docs) uid.add(d.id);
  return [...uid].filter((u) => idDokumenAman(u));
}

/**
 * Satu uid, satu transaksi. Peserta `diterima` program ini: skor dibangun ulang dari sumbernya (`siapkanSkor`, lalu
 * `terapkanSkor` hanya bila hasilnya berbeda dari dokumen yang ada, jadi dokumen yang sudah benar tidak ditulis ulang);
 * skor `uji: true` tanpa sumber tidak ditimpa. Selain itu (bukan peserta diterima program ini): `skor` yang ada dihapus, kecuali skor `uji: true` (data uji).
 * Mengembalikan true bila ada yang diperbaiki (dokumen berbeda dibangun ulang atau skor liar dihapus).
 */
function hitungSatu(db: Firestore, programId: string, program: DocumentData, uid: string): Promise<boolean> {
  return jalankanTransaksi(db, async (tx) => {
    const snapAnggota = await tx.get(refKeanggotaan(db, uid));
    const anggota = pesertaDiterima(snapAnggota.exists ? snapAnggota.data() : undefined, programId);
    if (anggota === null) {
      const refSkorDok = refSkor(db, programId, uid);
      const snapSkor = await tx.get(refSkorDok);
      if (!snapSkor.exists) return false;
      // Skor data uji (uji: true, mis. admin yang mencoba absen di program uji) bukan milik peserta mana pun: dibiarkan.
      if (snapSkor.get("uji") === true) return false;
      tx.delete(refSkorDok);
      return true;
    }
    const rencana = await siapkanSkor(tx, db, programId, uid, { program, anggota: { nama: anggota.nama, kelas: anggota.kelas } });
    if (rencana.berubah) terapkanSkor(tx, rencana);
    return rencana.berubah;
  });
}

/**
 * `hitungUlangSkor` (admin; kontrak 8.6, invarian 11, A-30, A-51): bangun ulang `skor` dan segarkan nama tampil, 40 uid per
 * panggilan (urut uid; `setelahUid` eksklusif). Keluaran `{diperiksa, diperbaiki, lanjut}`; UI mengulang dengan
 * `setelahUid = lanjut` sampai `lanjut` null.
 *
 * Satu transaksi per uid (sepuluh serentak). Kegagalan satu uid TIDAK ditelan: halaman diselesaikan lalu galat pertama
 * dilempar, sehingga UI tidak maju melewati uid yang belum terhitung; mengulang halaman yang sama aman (hasilnya hanya
 * bergantung pada keadaan sumber).
 */
export async function pengendali(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  await wajibAdmin(uid);
  const galat = periksaMasukan(CALLABLE.hitungUlangSkor, req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0]);
  const masukan = req.data as MasukanHitungUlangSkor;
  const programId = idDokumen(masukan.programId, "programId");

  const db = getFirestore();
  const { data: program } = await muatProgram(db, programId);
  wajibProgramBimbelBelumDihapus(program);

  const setelah = masukan.setelahUid === undefined ? undefined : idDokumen(masukan.setelahUid, "setelahUid");
  const { halaman, lanjut } = halamanUid(await kumpulkanUid(db, programId), setelah, BATAS.hitungUlangHalaman);
  const hasil = await jalankanBerbatas(halaman, KONKURENSI, (u) => hitungSatu(db, programId, program, u));

  let diperbaiki = 0;
  let gagal = 0;
  let galatPertama: unknown;
  for (const h of hasil) {
    if (h.ok) {
      if (h.nilai) diperbaiki += 1;
    } else {
      if (gagal === 0) galatPertama = h.galat;
      gagal += 1;
    }
  }
  if (gagal > 0) {
    catatGalat("hitungUlangSkor: sebagian uid gagal dihitung", { programId, gagal, diperiksa: halaman.length });
    throw galatPertama instanceof HttpsError ? galatPertama : new HttpsError("internal", "Sebagian skor belum terhitung. Coba lagi.");
  }
  const keluaran: KeluaranHitungUlangSkor = { diperiksa: halaman.length, diperbaiki, lanjut };
  return keluaran;
}
