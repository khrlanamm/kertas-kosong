import { FieldValue } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { idDokumen, wajibMasuk } from "../../akses.js";
import { hapusAbsen, type Skor } from "../poin.js";
import { terapkanSkor, type RencanaSkor } from "../skor.js";
import { CALLABLE, periksaMasukan, type KeluaranPresensiHapusHadir, type MasukanPresensiManual } from "../skema.js";
import {
  absenPoinDari,
  bacaSumberMentah,
  gerbangPeranPertemuan,
  jalankanTransaksi,
  kolomSkor,
  muatKonteksPresensi,
  pesertaDiterima,
  refAbsen,
  refKeanggotaan,
  refSkor,
  rencanaDariHasil,
  skorDariDokumen,
  susunUlangSkor,
  wajibPesertaBerkelas,
} from "./umum.js";

/**
 * `kelolaPresensi.hapusHadir` (kontrak 8.6, A-20, A-21, A-61): hapus `absen` seorang peserta dan kembalikan poin dasar dan
 * bonusnya ke `skor`. Pemanggil dan jendela sama dengan `manual`.
 *
 * Idempoten: absen yang tidak ada memberi `{dihapus: false}` tanpa tulis (dan tanpa memeriksa keanggotaan, karena tidak ada
 * yang diubah). Bila absen ada, `keanggotaan/{uid}` sasaran dibaca di dalam transaksi. Peserta diterima harus sudah berkelas;
 * hitungan skornya yang tidak konsisten (`RangeError` dari `hapusAbsen`) dan skor yang hilang atau rusak DIPULIHKAN dengan
 * membangun ulang skor dari sisa absen, koreksi, dan abstrak diterima (bukan gagal).
 *
 * Orang yang bukan peserta diterima (sudah tidak diterima, pindah program, atau admin yang mencoba absen di program uji):
 * absennya selalu bisa dihapus (A-215). Bila `skor`-nya masih ada, misalnya milik admin tadi, hitungannya ikut berkurang supaya
 * absen berikutnya tidak dihitung dua kali (A-217). Skor yang tidak ada tidak dibuat dan tidak dibangun ulang: `putuskan`
 * membangunnya dari sumber yang tersisa bila orang itu diterima lagi.
 */
export async function hapusHadir(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  const gerbang = await gerbangPeranPertemuan(req, uid);
  const galat = periksaMasukan(CALLABLE.kelolaPresensi, req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0]);
  const masukan = req.data as MasukanPresensiManual;
  const sasaran = idDokumen(masukan.uid, "uid");
  const { db, programId, pertemuanId } = gerbang;
  const { program } = await muatKonteksPresensi(gerbang);

  const keluaran = await jalankanTransaksi(db, async (tx): Promise<KeluaranPresensiHapusHadir> => {
    const refAng = refKeanggotaan(db, sasaran);
    const refAbs = refAbsen(db, programId, pertemuanId, sasaran);
    const refSkorDok = refSkor(db, programId, sasaran);
    const [snapAng, snapAbs, snapSkor] = await tx.getAll(refAng, refAbs, refSkorDok);
    if (!snapAbs.exists) return { dihapus: false };

    const dataAnggota = snapAng.exists ? snapAng.data() : undefined;
    const anggota = pesertaDiterima(dataAnggota, programId) === null ? null : wajibPesertaBerkelas(dataAnggota, programId);
    const absenPoin = absenPoinDari(snapAbs.data() ?? {}, program);
    const skorLama = snapSkor.exists ? (snapSkor.data() ?? {}) : null;
    let skorBaru: Skor | null = null;
    const skorAda = skorDariDokumen(skorLama);
    if (skorAda !== null) {
      try {
        skorBaru = hapusAbsen(skorAda, absenPoin);
      } catch (g) {
        if (!(g instanceof RangeError)) throw g;
      }
    }
    let pulih: RencanaSkor | null = null;
    if (skorBaru === null && anggota !== null) {
      const sumber = await bacaSumberMentah(tx, db, programId, sasaran);
      pulih = rencanaDariHasil(
        refSkorDok,
        skorLama,
        susunUlangSkor({ uid: sasaran, anggota, program, skorLama, sumber, ubahAbsen: { id: refAbs.id, data: null } }),
      );
    }

    tx.delete(refAbs);
    if (skorBaru !== null) tx.update(refSkorDok, { ...kolomSkor(skorBaru), diperbarui: FieldValue.serverTimestamp() });
    else if (pulih !== null) terapkanSkor(tx, pulih);
    return { dihapus: true };
  });
  return keluaran;
}
