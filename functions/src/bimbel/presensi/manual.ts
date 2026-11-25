import { FieldValue, Timestamp } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { idDokumen, wajibMasuk } from "../../akses.js";
import { tambahAbsen, type Skor } from "../poin.js";
import { terapkanSkor, type RencanaSkor } from "../skor.js";
import { CALLABLE, periksaMasukan, type KeluaranPresensiManual, type MasukanPresensiManual } from "../skema.js";
import {
  GALAT_ABSTRAK_DITERIMA,
  absenPoinDari,
  bacaSumberMentah,
  gerbangPeranPertemuan,
  jalankanTransaksi,
  kolomSkor,
  konfigPoin,
  muatKonteksPresensi,
  poinKeluaran,
  refAbsen,
  refAbstrak,
  refKeanggotaan,
  refSkor,
  rencanaDariHasil,
  skorDariDokumen,
  susunAbsenManual,
  susunUlangSkor,
  wajibPesertaBerkelas,
} from "./umum.js";

/**
 * `kelolaPresensi.manual` (kontrak 8.6, A-20, A-21): catat hadir untuk satu peserta program. Pemanggil: fasilitator slot
 * pertemuan itu atau admin; program aktif; pertemuan terjadwal; fasilitator di dalam jendela manual (admin bebas).
 *
 * Satu transaksi membaca `keanggotaan/{uid}` sasaran (harus peserta `diterima` DAN berkelas), `absen/{pertemuanId}_{uid}`,
 * `skor/{uid}`, dan `abstrak/{pertemuanId}_{uid}`. Absen yang sudah ada tidak ditulis ulang (`sudahAbsen`, idempoten, juga bila
 * dibuat lewat `absen`). Satu pertemuan, satu jenis poin (A-108): abstrak yang sudah `diterima` untuk pertemuan itu menolak hadir
 * baru (`failed-precondition`); abstrak `diajukan` atau `ditolak` tidak menghalangi. Kelas peserta yang berbeda dari kelas
 * pertemuan dihitung lintas kelas. Skor dinaikkan bertahap (`tambahAbsen`), atau dibangun ulang dari sumbernya bila hilang atau
 * rusak. `poin` keluaran = poin dasar absen itu.
 */
export async function manual(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  const gerbang = await gerbangPeranPertemuan(req, uid);
  const galat = periksaMasukan(CALLABLE.kelolaPresensi, req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0]);
  const masukan = req.data as MasukanPresensiManual;
  const sasaran = idDokumen(masukan.uid, "uid");
  const { db, programId, pertemuanId } = gerbang;
  const { program } = await muatKonteksPresensi(gerbang);
  const konfig = konfigPoin(program);

  const keluaran = await jalankanTransaksi(db, async (tx): Promise<KeluaranPresensiManual> => {
    const refAng = refKeanggotaan(db, sasaran);
    const refAbs = refAbsen(db, programId, pertemuanId, sasaran);
    const refSkorDok = refSkor(db, programId, sasaran);
    const [snapAng, snapAbs, snapSkor, snapAbstrak] = await tx.getAll(refAng, refAbs, refSkorDok, refAbstrak(db, programId, pertemuanId, sasaran));

    const anggota = wajibPesertaBerkelas(snapAng.exists ? snapAng.data() : undefined, programId);
    if (snapAbs.exists) return { status: "sudahAbsen", poin: poinKeluaran(absenPoinDari(snapAbs.data() ?? {}, program).poinDasar) };
    if (snapAbstrak.exists && snapAbstrak.data()?.status === "diterima") throw new HttpsError("failed-precondition", GALAT_ABSTRAK_DITERIMA);

    const waktu = Timestamp.fromMillis(Date.now());
    const { dokumen, poinDasar, lintas } = susunAbsenManual({
      uid: sasaran,
      programId,
      pertemuanId,
      kelasAsal: anggota.kelas,
      pelaku: uid,
      poin: konfig,
      waktu,
    });

    const skorLama = snapSkor.exists ? (snapSkor.data() ?? {}) : null;
    let skorBaru: Skor | null = null;
    const skorAda = skorDariDokumen(skorLama);
    if (skorAda !== null) {
      try {
        skorBaru = tambahAbsen(skorAda, { poinDasar, lintas });
      } catch (g) {
        if (!(g instanceof RangeError)) throw g;
      }
    }
    // Skor hilang, rusak, atau tidak konsisten: bangun ulang dari sumbernya (semua bacaan sebelum tulisan pertama).
    let pulih: RencanaSkor | null = null;
    if (skorBaru === null) {
      const sumber = await bacaSumberMentah(tx, db, programId, sasaran);
      pulih = rencanaDariHasil(
        refSkorDok,
        skorLama,
        susunUlangSkor({ uid: sasaran, anggota, program, skorLama, sumber, ubahAbsen: { id: refAbs.id, data: dokumen } }),
      );
    }

    tx.create(refAbs, dokumen);
    if (skorBaru !== null) tx.update(refSkorDok, { ...kolomSkor(skorBaru), diperbarui: FieldValue.serverTimestamp() });
    else if (pulih !== null) terapkanSkor(tx, pulih);
    return { status: "berhasil", poin: poinDasar };
  });
  return keluaran;
}
