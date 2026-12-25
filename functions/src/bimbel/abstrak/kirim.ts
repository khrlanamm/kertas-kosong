import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { idDokumen, wajibMasuk } from "../../akses.js";
import { jalankanTransaksi } from "../kaskadeUid.js";
import { programAktif, type ProgramPeran } from "../peran.js";
import { uraiPertemuanAtauGalat } from "../peranSlot.js";
import { kelasDari } from "../pendaftar/umum.js";
import { ms, refProgram, wajibBimbel } from "../program/umum.js";
import { siapkanSkor, terapkanSkor } from "../skor.js";
import { KOLEKSI, type KeluaranAbstrakKirim, type MasukanAbstrakKirim } from "../skema.js";
import {
  PESAN,
  abstrakHariProgram,
  dokumenAbstrakBaru,
  galatMasukanKirim,
  idAbsen,
  idAbstrak,
  periksaBolehUbah,
  periksaSyaratKirim,
  pesertaDiterima,
  ubahanKirimUlang,
} from "./umum.js";

/**
 * kelolaAbstrak.kirim `{programId, pertemuanId, teks, tautan?}` (peserta diterima berkelas; kontrak bagian 8.7).
 *
 * Syarat, dalam urutan: masukan sah (teks 100..1500 karakter, tautan https opsional); pemanggil peserta diterima program
 * ini; program bimbel aktif; pemanggil berkelas; pertemuan ada dan kelas sendiri, sudah selesai, rekaman terisi, pemanggil belum
 * absen, dan masih dalam `poin.abstrakHari` hari sejak selesai. Satu dokumen per (pertemuan, uid) dengan id
 * `{pertemuanId}_{uid}`: dibuat bila belum ada, diubah selama belum `diterima` (yang `ditolak` kembali `diajukan`).
 *
 * Peserta yang belum punya `skor` mendapatkannya di transaksi yang sama: peninjau membaca nama tampil dari sana (invarian 12), dan
 * pengirim abstrak yang paling lazim justru belum pernah hadir (A-215). Isinya dibangun dari sumbernya, jadi nol bila memang belum ada.
 *
 * Semua pembacaan dan keputusan ada di satu transaksi, jadi peninjauan yang serentak (`tinjau`) tidak bisa
 * terlewat: abstrak yang sudah `diterima` selalu terkunci. Jam hanya dari server. Keluaran `{status}`.
 */
export async function kirim(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  const galat = galatMasukanKirim(req.data);
  if (galat !== null) throw new HttpsError("invalid-argument", galat);
  const masukan = req.data as MasukanAbstrakKirim;
  const programId = idDokumen(masukan.programId, "programId");
  const pertemuan = uraiPertemuanAtauGalat(masukan.pertemuanId);
  const pertemuanId = pertemuan.id;
  idDokumen(uid, "uid"); // uid ikut menjadi bagian id dokumen
  const isi = { teks: masukan.teks, tautan: masukan.tautan };

  const db = getFirestore();
  const status = await jalankanTransaksi(db, async (tx) => {
    const sekarangMs = Date.now();
    const refProg = refProgram(db, programId);
    const refPertemuan = refProg.collection(KOLEKSI.pertemuan).doc(pertemuanId);
    const refAbstrak = refProg.collection(KOLEKSI.abstrak).doc(idAbstrak(pertemuanId, uid));
    const [sProgram, sAnggota, sPertemuan, sAbsen, sAbstrak, sSkor] = await tx.getAll(
      refProg,
      db.collection(KOLEKSI.keanggotaan).doc(uid),
      refPertemuan,
      refProg.collection(KOLEKSI.absen).doc(idAbsen(pertemuanId, uid)),
      refAbstrak,
      refProg.collection(KOLEKSI.skor).doc(uid),
    );

    // Pemanggil diperiksa PALING DULU, dari dokumen yang sudah dibaca: orang luar mendapat jawaban yang sama apa pun keadaan
    // programnya (tidak ada, seminar, draf, selesai, dihapus), dan tidak mendapat petunjuk tentang isi program.
    const peserta = pesertaDiterima(sAnggota.exists ? sAnggota.data() : null, programId);
    if (peserta === null) throw new HttpsError("permission-denied", PESAN.bukanPeserta);

    if (!sProgram.exists) throw new HttpsError("not-found", "Program tidak ditemukan.");
    const program = sProgram.data() ?? {};
    wajibBimbel(program);
    if (!programAktif(program as ProgramPeran, sekarangMs)) throw new HttpsError("failed-precondition", PESAN.programTidakAktif);
    if (peserta.kelas === null) throw new HttpsError("failed-precondition", PESAN.belumBerkelas);

    if (!sPertemuan.exists) throw new HttpsError("not-found", "Pertemuan tidak ditemukan.");
    const dataPertemuan = sPertemuan.data() ?? {};
    const pelanggaran = periksaSyaratKirim({
      kelasPeserta: peserta.kelas,
      kelasPertemuan: kelasDari(dataPertemuan) ?? pertemuan.kelas,
      selesaiMs: ms(dataPertemuan.selesai),
      linkRekaman: dataPertemuan.linkRekaman,
      sudahAbsen: sAbsen.exists,
      abstrakHari: abstrakHariProgram(program),
      sekarangMs,
    });
    if (pelanggaran !== null) throw new HttpsError(pelanggaran.kode, pelanggaran.pesan);

    const terkunci = sAbstrak.exists ? periksaBolehUbah(sAbstrak.get("status")) : null;
    if (terkunci !== null) throw new HttpsError(terkunci.kode, terkunci.pesan);
    // Bacaan terakhir: sesudah tulisan pertama, transaksi tidak boleh membaca lagi.
    const rencanaSkor = sSkor.exists ? null : await siapkanSkor(tx, db, programId, uid, { program, anggota: peserta, buatBilaKosong: true });

    if (sAbstrak.exists) tx.update(refAbstrak, ubahanKirimUlang(isi));
    else tx.create(refAbstrak, dokumenAbstrakBaru({ uid, pertemuanId, ...isi, dibuat: FieldValue.serverTimestamp() }));
    if (rencanaSkor !== null) terapkanSkor(tx, rencanaSkor);
    return "diajukan" as const;
  });

  const keluaran: KeluaranAbstrakKirim = { status };
  return keluaran;
}
