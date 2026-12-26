import { FieldValue, getFirestore, type DocumentData, type DocumentReference, type Transaction } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { idDokumen, wajibMasuk } from "../../akses.js";
import { putuskanSkorUid } from "../hitungUlangSkor/murni.js";
import { jalankanTransaksi } from "../kaskadeUid.js";
import { programAktif, type ProgramPeran } from "../peran.js";
import { adalahAdmin, fasilitatorDiSlot, idSlotDariPertemuan, uraiPertemuanAtauGalat } from "../peranSlot.js";
import { refProgram, wajibBimbel } from "../program/umum.js";
import { skorBerubah, terapkanSkor } from "../skor.js";
import { KOLEKSI, type KeluaranAbstrakTinjau, type MasukanAbstrakTinjau } from "../skema.js";
import {
  PESAN,
  galatMasukanTinjau,
  idAbsen,
  idAbstrak,
  periksaBolehTerima,
  poinAbstrakProgram,
  rencanaTinjau,
  skorBertahapSetelahTinjau,
  skorDariDokumen,
  susunSkorSetelahTinjau,
  ubahanTinjau,
  type SumberMentahSkor,
} from "./umum.js";

/** Sumber skor satu peserta (`absen`, `koreksi`, `abstrak`, `hadiah` where uid), dibaca di dalam transaksi SEBELUM tulisan pertama. */
export async function bacaSumberSkor(tx: Transaction, refProg: DocumentReference<DocumentData>, uid: string): Promise<SumberMentahSkor> {
  // BERURUTAN, bukan `Promise.all`: bila transaksi dibatalkan karena berebut dokumen, bacaan paralel yang masih berjalan
  // dijawab "Transaction is invalid or closed" (INVALID_ARGUMENT) dan bisa mengalahkan ABORTED yang sebenarnya.
  const absen = await tx.get(refProg.collection(KOLEKSI.absen).where("uid", "==", uid));
  const koreksi = await tx.get(refProg.collection(KOLEKSI.koreksi).where("uid", "==", uid));
  const abstrak = await tx.get(refProg.collection(KOLEKSI.abstrak).where("uid", "==", uid));
  const hadiah = await tx.get(refProg.collection(KOLEKSI.hadiah).where("uid", "==", uid));
  return {
    absen: absen.docs.map((d) => d.data()),
    koreksi: koreksi.docs.map((d) => d.data()),
    abstrak: abstrak.docs.map((d) => ({ id: d.id, data: d.data() })),
    hadiah: hadiah.docs.map((d) => d.data()),
  };
}

/**
 * kelolaAbstrak.tinjau `{programId, pertemuanId, uid, status, catatan?}` (fasilitator slot pertemuan itu atau admin;
 * kontrak bagian 8.7). `status` hanya `diterima` atau `ditolak`.
 *
 * Satu transaksi membaca abstrak, `keanggotaan` dan pendaftar target, program, slot, dan skor, lalu menulis abstrak dan skor:
 * - `diterima` memberi `poin.abstrak` (abstrak.poin dan skor.abstrak, lewat `ubahAbstrak`); dari `diterima` ke
 *   `diterima` tidak menambah dua kali (poin tersimpan dipertahankan); `ditolak` mengembalikan poin (poin menjadi 0);
 * - skor yang belum ada, rusak, atau yang hitungan bertahapnya tidak konsisten (`RangeError`, A-61) dibangun ulang dari
 *   sumbernya, dengan abstrak ini sudah dalam keadaan barunya;
 * - `diterima` hanya untuk peserta diterima program ini (yang ditolak atau keluar: "Peserta tidak ditemukan."), dengan patokan yang
 *   sama dengan `hitungUlangSkor`: yang sudah mendaftar di program berikutnya tetap peserta program ini (A-201);
 * - `ditolak` juga boleh untuk orang yang bukan peserta lagi, supaya abstraknya tidak menetap di antrean. Untuknya hanya abstrak
 *   yang ditulis: `putuskan` sudah menghapus skornya (A-215);
 * - hak pemanggil diperiksa sebelum keadaan program, abstrak, dan peserta, supaya orang luar tidak bisa menguji apa pun;
 * - fasilitator hanya selama program aktif; admin juga sesudah program selesai atau berakhir, seperti koreksi poin (A-80, A-210).
 * Keluaran `{poin}`: poin abstrak setelah tinjau.
 */
export async function tinjau(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  const galat = galatMasukanTinjau(req.data);
  if (galat !== null) throw new HttpsError("invalid-argument", galat);
  const masukan = req.data as MasukanAbstrakTinjau;
  const programId = idDokumen(masukan.programId, "programId");
  const pertemuanId = uraiPertemuanAtauGalat(masukan.pertemuanId).id;
  const targetUid = idDokumen(masukan.uid, "uid");
  const statusBaru = masukan.status;
  if (statusBaru !== "diterima" && statusBaru !== "ditolak") throw new HttpsError("invalid-argument", "Status tinjauan tidak sah.");
  const idSlotIni = idSlotDariPertemuan(pertemuanId);

  const db = getFirestore();
  const admin = await adalahAdmin(db, uid);

  const poin = await jalankanTransaksi(db, async (tx) => {
    const sekarangMs = Date.now();
    const refProg = refProgram(db, programId);
    const refAbstrak = refProg.collection(KOLEKSI.abstrak).doc(idAbstrak(pertemuanId, targetUid));
    const refSkor = refProg.collection(KOLEKSI.skor).doc(targetUid);
    const [sProgram, sAbstrak, sAnggota, sPendaftar, sSkor, sSlot, sAbsen] = await tx.getAll(
      refProg,
      refAbstrak,
      db.collection(KOLEKSI.keanggotaan).doc(targetUid),
      refProg.collection(KOLEKSI.pendaftar).doc(targetUid),
      refSkor,
      refProg.collection(KOLEKSI.slot).doc(idSlotIni),
      refProg.collection(KOLEKSI.absen).doc(idAbsen(pertemuanId, targetUid)),
    );

    // Hak pemanggil PALING DULU, dari dokumen yang sudah dibaca: orang luar mendapat jawaban yang sama apa pun keadaan
    // programnya (tidak ada, seminar, selesai, dihapus) dan tidak mendapat petunjuk tentang abstrak atau peserta.
    if (!admin && !fasilitatorDiSlot(sSlot.exists ? sSlot.data() : null, uid)) {
      throw new HttpsError("permission-denied", PESAN.bukanPeninjau);
    }
    if (!sProgram.exists) throw new HttpsError("not-found", "Program tidak ditemukan.");
    const program = sProgram.data() ?? {};
    wajibBimbel(program);
    const bolehTinjau = admin ? program.status !== "dihapus" : programAktif(program as ProgramPeran, sekarangMs);
    if (!bolehTinjau) throw new HttpsError("failed-precondition", PESAN.programTidakAktif);

    if (!sAbstrak.exists) throw new HttpsError("not-found", PESAN.abstrakTidakAda);
    const target = putuskanSkorUid({ programId, anggota: sAnggota.data(), pendaftar: sPendaftar.data() });
    if (target.aksi === "hapus" && statusBaru === "diterima") throw new HttpsError("not-found", PESAN.pesertaTidakAda);

    const lama = sAbstrak.data() ?? {};
    // Peserta yang sudah hadir tidak boleh mendapat poin abstrak untuk pertemuan yang sama (kirim dan absen bisa bersilang; A-80).
    const terhalang = periksaBolehTerima({ statusBaru, statusLama: lama.status, sudahHadir: sAbsen.exists });
    if (terhalang !== null) throw new HttpsError(terhalang.kode, terhalang.pesan);
    const rencana = rencanaTinjau({ status: lama.status, poin: lama.poin }, statusBaru, poinAbstrakProgram(program));
    const tulisan = ubahanTinjau({ rencana, catatan: masukan.catatan, peninjauUid: uid, ditinjauPada: FieldValue.serverTimestamp() });
    if (target.aksi === "hapus") {
      tx.update(refAbstrak, tulisan);
      return rencana.poin;
    }
    const skorLama = sSkor.exists ? (sSkor.data() ?? {}) : null;
    const awal = skorDariDokumen(skorLama);
    const bertahap = skorBertahapSetelahTinjau(skorLama, rencana);

    // --- bacaan tambahan (hanya bila skor harus dibangun ulang), semuanya sebelum tulisan pertama ---
    const hasilBangun =
      bertahap === null
        ? susunSkorSetelahTinjau({
            uid: targetUid,
            nama: target.nama,
            kelas: target.kelas,
            program,
            mentah: await bacaSumberSkor(tx, refProg, targetUid),
            idAbstrak: refAbstrak.id,
            rencana,
            skorLama,
          })
        : null;

    // --- tulisan ---
    tx.update(refAbstrak, tulisan);
    if (hasilBangun !== null) {
      terapkanSkor(tx, {
        ref: refSkor,
        skorLama,
        hasil: hasilBangun,
        berubah: hasilBangun.aksi === "tulis" && skorBerubah(hasilBangun.dokumen, skorLama),
      });
    } else if (bertahap !== null && awal !== null && (bertahap.abstrak !== awal.abstrak || bertahap.poin !== awal.poin)) {
      // Tidak ada perubahan poin (mis. `diterima` ke `diterima`): skor tidak ditulis. Selain itu hanya dua kolom ini yang berubah.
      tx.update(refSkor, { abstrak: bertahap.abstrak, poin: bertahap.poin, diperbarui: FieldValue.serverTimestamp() });
    }
    return rencana.poin;
  });

  const keluaran: KeluaranAbstrakTinjau = { poin };
  return keluaran;
}
