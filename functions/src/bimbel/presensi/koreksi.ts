import { FieldValue, Timestamp, getFirestore } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { idDokumen, wajibAdmin, wajibMasuk } from "../../akses.js";
import { tambahKoreksi, type Skor } from "../poin.js";
import { muatProgram } from "../program/umum.js";
import { terapkanSkor, type RencanaSkor } from "../skor.js";
import { BATAS, CALLABLE, periksaMasukan, type KeluaranPresensiKoreksi, type MasukanPresensiKoreksi } from "../skema.js";
import {
  GALAT_ALASAN_PENDEK,
  GALAT_BUKAN_PESERTA,
  GALAT_ID_KOREKSI,
  GALAT_KOREKSI_NEGATIF,
  bacaSumberMentah,
  jalankanTransaksi,
  kolomSkor,
  koreksiSama,
  pesertaDiterima,
  poinDariDokumen,
  refKeanggotaan,
  refKoreksi,
  refSkor,
  rencanaDariHasil,
  skorDariDokumen,
  susunUlangSkor,
  wajibProgramBimbelBelumDihapus,
} from "./umum.js";

/**
 * `kelolaPresensi.koreksi` (admin; kontrak 8.6, A-30, A-61): tambah atau kurangi poin seorang peserta dengan alasan tertulis.
 * `delta` bilangan bulat tak nol |delta| <= 1000, `alasan` 3..200 karakter (dihitung SETELAH dipangkas), `idKoreksi` kunci
 * idempoten.
 *
 * Satu transaksi: `tx.create(koreksi/{idKoreksi})` lalu ubah `skor` (bertahap lewat `tambahKoreksi`; skor yang hilang atau
 * rusak dibangun ulang dari sumbernya, koreksi baru ikut dihitung). Koreksi NEGATIF yang membuat poin < 0 ditolak
 * ("Koreksi ini membuat poin peserta menjadi negatif."); koreksi positif selalu boleh, juga pada poin negatif.
 * Id yang sudah ada dengan isi sama (uid, delta, alasan) menjawab `{poin, sudah: true}` tanpa menulis; dengan isi beda
 * `already-exists` ("Id koreksi sudah dipakai untuk koreksi lain."). Sasaran harus peserta `diterima` program ini atau sudah
 * punya skor.
 */
export async function koreksi(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  await wajibAdmin(uid);
  const galat = periksaMasukan(CALLABLE.kelolaPresensi, req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0]);
  const masukan = req.data as MasukanPresensiKoreksi;
  const alasan = masukan.alasan.trim();
  if (alasan.length < BATAS.koreksiAlasanMin) throw new HttpsError("invalid-argument", GALAT_ALASAN_PENDEK);
  const programId = idDokumen(masukan.programId, "programId");
  const sasaran = idDokumen(masukan.uid, "uid");

  const db = getFirestore();
  const refKor = refKoreksi(db, programId, masukan.idKoreksi);
  const { data: program } = await muatProgram(db, programId);
  wajibProgramBimbelBelumDihapus(program);
  const isi = { uid: sasaran, delta: masukan.delta, alasan };

  const keluaran = await jalankanTransaksi(db, async (tx): Promise<KeluaranPresensiKoreksi> => {
    const refAng = refKeanggotaan(db, sasaran);
    const refSkorDok = refSkor(db, programId, sasaran);
    const [snapKor, snapAng, snapSkor] = await tx.getAll(refKor, refAng, refSkorDok);
    const skorLama = snapSkor.exists ? (snapSkor.data() ?? {}) : null;

    if (snapKor.exists) {
      if (!koreksiSama(snapKor.data() ?? {}, isi)) throw new HttpsError("already-exists", GALAT_ID_KOREKSI);
      return { poin: poinDariDokumen(skorLama), sudah: true };
    }

    const anggota = pesertaDiterima(snapAng.exists ? snapAng.data() : undefined, programId);
    const skorAda = skorDariDokumen(skorLama);
    if (skorAda === null && anggota === null) throw new HttpsError("failed-precondition", GALAT_BUKAN_PESERTA);

    let skorBaru: Skor | null = null;
    if (skorAda !== null) {
      try {
        skorBaru = tambahKoreksi(skorAda, isi.delta);
      } catch (g) {
        if (!(g instanceof RangeError)) throw g;
        throw new HttpsError(g.message === GALAT_KOREKSI_NEGATIF ? "failed-precondition" : "invalid-argument", g.message);
      }
    }

    // Skor hilang atau rusak: bangun ulang dari sumbernya dengan koreksi baru ikut dihitung (bacaan sebelum tulisan).
    let pulih: RencanaSkor | null = null;
    if (skorBaru === null) {
      if (anggota === null) throw new HttpsError("failed-precondition", GALAT_BUKAN_PESERTA);
      const sumber = await bacaSumberMentah(tx, db, programId, sasaran);
      const hasil = susunUlangSkor({ uid: sasaran, anggota, program, skorLama, sumber, koreksiBaru: isi.delta });
      if (hasil.aksi === "tulis" && isi.delta < 0 && hasil.dokumen.poin < 0) throw new HttpsError("failed-precondition", GALAT_KOREKSI_NEGATIF);
      pulih = rencanaDariHasil(refSkorDok, skorLama, hasil);
    }

    tx.create(refKor, { uid: sasaran, delta: isi.delta, alasan, olehUid: uid, waktu: Timestamp.fromMillis(Date.now()) });
    if (skorBaru !== null) {
      tx.update(refSkorDok, { ...kolomSkor(skorBaru), diperbarui: FieldValue.serverTimestamp() });
      return { poin: skorBaru.poin };
    }
    if (pulih === null) throw new HttpsError("internal", "Skor tidak bisa dihitung. Coba lagi.");
    terapkanSkor(tx, pulih);
    return { poin: pulih.hasil.aksi === "tulis" ? pulih.hasil.dokumen.poin : 0 };
  });
  return keluaran;
}
