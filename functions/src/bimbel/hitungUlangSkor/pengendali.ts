import { FieldPath, FieldValue, getFirestore, type DocumentData, type Firestore, type Query } from "firebase-admin/firestore";
import { error as catatGalat } from "firebase-functions/logger";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { idDokumen, wajibAdmin, wajibMasuk } from "../../akses.js";
import { refPendaftar } from "../pendaftar/umum.js";
import { jalankanTransaksi, pesertaDiterima, refKeanggotaan, refSkor, wajibProgramBimbelBelumDihapus } from "../presensi/umum.js";
import { muatProgram, refProgram } from "../program/umum.js";
import { siapkanSkor, terapkanSkor } from "../skor.js";
import { BATAS, CALLABLE, KOLEKSI, periksaMasukan, type MasukanHitungUlangSkor } from "../skema.js";
import { jalankanHalaman, putuskanSkorUid, susunHalaman, type SumberHalaman } from "./murni.js";

/** Transaksi per uid yang berjalan serentak dalam satu halaman. */
const KONKURENSI = 10;

/**
 * Satu sumber berkursor: dokumen urut id setelah `setelah` (eksklusif), diambil `ukuran + 1` per kueri sampai calon yang
 * terkumpul melebihi `ukuran` atau sumbernya habis. Dengan begitu sumber yang `penuh` selalu membawa cukup calon untuk satu
 * halaman utuh, walau sebagian dokumennya bukan calon (keanggotaan tim pengajar atau yang belum diterima).
 */
async function bacaSumber(kueri: Query<DocumentData>, setelah: string | undefined, ukuran: number, calon: (data: DocumentData) => boolean): Promise<SumberHalaman> {
  const entri: { id: string; calon: boolean }[] = [];
  let jumlahCalon = 0;
  let kursor = setelah;
  for (;;) {
    const urut = kueri.orderBy(FieldPath.documentId());
    const snap = await (kursor === undefined ? urut : urut.startAfter(kursor)).limit(ukuran + 1).get();
    for (const d of snap.docs) {
      const c = calon(d.data());
      if (c) jumlahCalon += 1;
      entri.push({ id: d.id, calon: c });
    }
    const penuh = snap.size > ukuran;
    if (!penuh || jumlahCalon > ukuran) return { entri, penuh };
    kursor = snap.docs[snap.docs.length - 1].id;
  }
}

/**
 * Satu halaman uid yang perlu diperiksa: gabungan peserta `diterima` program ini (`keanggotaan where programId`) dan dokumen
 * `skor` yang ada (hanya id dibaca), keduanya berkursor urut id dokumen setelah `setelah`. Yang dibaca hanya sekitar satu
 * halaman per sumber, bukan seluruh program pada setiap panggilan. Kueri satu kesetaraan berurut id dokumen dilayani indeks
 * bidang tunggal otomatis (tanpa indeks komposit).
 */
async function halamanBerikut(db: Firestore, programId: string, setelah: string | undefined, ukuran: number): Promise<{ halaman: string[]; lanjut: string | null }> {
  const [anggota, skor] = await Promise.all([
    bacaSumber(
      db.collection(KOLEKSI.keanggotaan).where("programId", "==", programId).select("programId", "peran", "status"),
      setelah,
      ukuran,
      (data) => pesertaDiterima(data, programId) !== null,
    ),
    bacaSumber(refProgram(db, programId).collection(KOLEKSI.skor).select(), setelah, ukuran, () => true),
  ]);
  return susunHalaman([anggota, skor], ukuran);
}

/**
 * Satu uid, satu transaksi; semua bacaan sebelum tulisan pertama. `keanggotaan/{uid}` dan `program/{pid}/pendaftar/{uid}`
 * dibaca bersama, lalu `putuskanSkorUid` memutuskan:
 * - peserta `diterima` program ini (menurut keanggotaan, atau menurut pendaftar bila keanggotaannya sudah ditimpa program lain
 *   setelah program ini berakhir): skor dibangun ulang dari sumbernya (`siapkanSkor`, lalu `terapkanSkor` hanya bila hasilnya
 *   berbeda dari dokumen yang ada); skor `uji: true` tanpa sumber, atau milik peserta data contoh, tidak ditimpa (A-216). Bila
 *   keanggotaan menunjuk program ini dan nama lengkap di pendaftar berbeda, `keanggotaan.nama` ikut disegarkan (A-73);
 * - selain itu: `skor` yang ada dihapus, kecuali skor `uji: true` (data uji).
 * Mengembalikan true bila ada yang diperbaiki (skor dibangun ulang, nama keanggotaan disegarkan, atau skor liar dihapus).
 */
function hitungSatu(db: Firestore, programId: string, program: DocumentData, uid: string): Promise<boolean> {
  return jalankanTransaksi(db, async (tx) => {
    const refAnggota = refKeanggotaan(db, uid);
    const [snapAnggota, snapPendaftar] = await tx.getAll(refAnggota, refPendaftar(db, programId, uid));
    const keputusan = putuskanSkorUid({
      programId,
      anggota: snapAnggota.exists ? snapAnggota.data() : undefined,
      pendaftar: snapPendaftar.exists ? snapPendaftar.data() : undefined,
    });
    if (keputusan.aksi === "hapus") {
      const refSkorDok = refSkor(db, programId, uid);
      const snapSkor = await tx.get(refSkorDok);
      if (!snapSkor.exists) return false;
      // Skor data uji (uji: true, mis. admin yang mencoba absen di program uji) bukan milik peserta mana pun: dibiarkan.
      if (snapSkor.get("uji") === true) return false;
      tx.delete(refSkorDok);
      return true;
    }
    const rencana = await siapkanSkor(tx, db, programId, uid, { program, anggota: { nama: keputusan.nama, kelas: keputusan.kelas } });
    if (keputusan.namaAnggotaBaru !== null) tx.update(refAnggota, { nama: keputusan.namaAnggotaBaru, diperbarui: FieldValue.serverTimestamp() });
    if (rencana.berubah) terapkanSkor(tx, rencana);
    return rencana.berubah || keputusan.namaAnggotaBaru !== null;
  });
}

/**
 * `hitungUlangSkor` (admin; kontrak 8.6, invarian 11, A-30, A-51): bangun ulang `skor` dan segarkan nama tampil, 40 uid per
 * panggilan (urut uid; `setelahUid` eksklusif). Keluaran `{diperiksa, diperbaiki, lanjut}`; UI mengulang dengan
 * `setelahUid = lanjut` sampai `lanjut` null.
 *
 * Satu transaksi per uid (sepuluh serentak). Kegagalan satu uid TIDAK ditelan: halaman diselesaikan lalu galat pertama
 * dilempar (`jalankanHalaman`), sehingga UI tidak maju melewati uid yang belum terhitung; mengulang halaman yang sama aman
 * (hasilnya hanya bergantung pada keadaan sumber).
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
  const { halaman, lanjut } = await halamanBerikut(db, programId, setelah, BATAS.hitungUlangHalaman);
  return jalankanHalaman(
    halaman,
    lanjut,
    KONKURENSI,
    (u) => hitungSatu(db, programId, program, u),
    (info) => catatGalat("hitungUlangSkor: sebagian uid gagal dihitung", { programId, ...info }),
  );
}
