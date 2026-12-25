import { FieldValue, getFirestore, type Firestore } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { bungkusTransaksi, wajibAdmin, wajibMasuk } from "../../akses.js";
import { muatProgram, ms, refProgram, wajibBimbel, wajibBisaDiubah } from "../program/umum.js";
import { CALLABLE, KOLEKSI, periksaMasukan, type KeluaranPendaftarBagiKelas, type MasukanPendaftarBagiKelas } from "../skema.js";
import {
  bagiSeimbang,
  belumBerkelas,
  jalankanBerbatas,
  kelasDari,
  kelasProgram,
  peranDari,
  petakanTransaksiTertutup,
  refKeanggotaan,
  refPendaftar,
  statusDari,
  urutkanCalon,
  type CalonKelas,
} from "./umum.js";

const KONKURENSI = 10;
const MAKS_PERCOBAAN = 8;

/**
 * Tulis kelas satu peserta. Transaksi membaca ulang program dan pendaftar, dan hanya menulis bila ia masih peserta `diterima` yang
 * belum berkelas (tidak menimpa keputusan yang berubah sejak daftar dibaca). Mengembalikan true bila menulis.
 *
 * Kelas tujuan yang baru dibuang admin lain ditolak (A-212). `simpan` hanya membuang kelas yang belum berisi orang, jadi dari dua
 * tindakan serentak itu salah satunya kalah. Dokumen program hanya dibaca, jadi transaksi serentak di sini tidak saling membatalkan.
 */
export function terapkanKelas(db: Firestore, programId: string, uid: string, kelas: string): Promise<boolean> {
  return bungkusTransaksi(() =>
    petakanTransaksiTertutup(() => db.runTransaction(async (tx) => {
      const refProg = refProgram(db, programId);
      const refPend = refPendaftar(db, programId, uid);
      const refAng = refKeanggotaan(db, uid);
      const refSkor = refProg.collection(KOLEKSI.skor).doc(uid);
      const [snapProgram, snapPend, snapAng, snapSkor] = await tx.getAll(refProg, refPend, refAng, refSkor);
      if (!snapProgram.exists) throw new HttpsError("not-found", "Program tidak ditemukan.");
      const program = snapProgram.data() ?? {};
      wajibBisaDiubah(program);
      const kelasKini = kelasProgram(program);
      if (!snapPend.exists) return false;
      const pend = snapPend.data() ?? {};
      if (peranDari(pend) !== "peserta" || statusDari(pend) !== "diterima" || !belumBerkelas(pend, kelasKini)) return false;
      if (!kelasKini.includes(kelas)) {
        throw new HttpsError("failed-precondition", "Daftar kelas baru diubah admin lain. Tekan Bagi kelas otomatis sekali lagi.");
      }

      tx.update(refPend, { kelas, diperbarui: FieldValue.serverTimestamp() });
      // Keanggotaan milik program lain (tidak seharusnya terjadi) tidak disentuh.
      if (snapAng.exists && snapAng.get("programId") === programId) {
        tx.update(refAng, { kelas, diperbarui: FieldValue.serverTimestamp() });
      }
      if (snapSkor.exists) tx.update(refSkor, { kelas, diperbarui: FieldValue.serverTimestamp() });
      return true;
    }, { maxAttempts: MAKS_PERCOBAAN })),
  );
}

/**
 * `bagiKelas` (admin, bimbel): peserta `diterima` yang belum berkelas, atau yang kelasnya sudah tidak ada di program (A-212),
 * dibagi seimbang ke `program.kelas` menurut urutan pendaftaran (kontrak bagian 8.5). Semua pendaftar dibaca lalu disaring di
 * memori (tanpa indeks komposit). Kelas dengan peserta paling sedikit lebih dulu, peserta yang sudah berkelas ikut dihitung.
 * Idempoten: panggilan kedua tidak menemukan calon dan mengembalikan `{dibagi: 0}`.
 */
export async function bagiKelas(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  await wajibAdmin(uid);
  const galat = periksaMasukan(CALLABLE.kelolaPendaftar, req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0]);
  const masukan = req.data as MasukanPendaftarBagiKelas;

  const db = getFirestore();
  const { ref, data: program } = await muatProgram(db, masukan.programId);
  wajibBimbel(program);
  wajibBisaDiubah(program);
  const kelas = kelasProgram(program);
  if (kelas.length === 0) throw new HttpsError("failed-precondition", "Program belum punya kelas.");

  const snap = await ref.collection(KOLEKSI.pendaftar).select("status", "peran", "kelas", "dibuat").get();
  const sudah: Record<string, number> = {};
  const calon: CalonKelas[] = [];
  for (const d of snap.docs) {
    const p = d.data();
    if (peranDari(p) !== "peserta" || statusDari(p) !== "diterima") continue;
    const k = kelasDari(p);
    if (k === null || belumBerkelas(p, kelas)) calon.push({ uid: d.id, dibuatMs: ms(p.dibuat) ?? 0 });
    else sudah[k] = (sudah[k] ?? 0) + 1;
  }

  const bagian = bagiSeimbang(
    kelas,
    sudah,
    urutkanCalon(calon).map((c) => c.uid),
  );
  const hasil = await jalankanBerbatas([...bagian], KONKURENSI, ([uidPeserta, kelasBaru]) =>
    terapkanKelas(db, masukan.programId, uidPeserta, kelasBaru),
  );

  let dibagi = 0;
  let gagal: unknown;
  let adaGagal = false;
  for (const h of hasil) {
    if (!h.ok) {
      if (!adaGagal) gagal = h.galat;
      adaGagal = true;
    } else if (h.nilai) dibagi += 1;
  }
  // Sebagian yang gagal tidak disembunyikan di balik angka: mengulang aman karena hanya menyentuh yang belum berkelas.
  if (adaGagal) {
    throw gagal instanceof HttpsError ? gagal : new HttpsError("internal", "Sebagian peserta belum terbagi. Coba lagi.");
  }
  const keluaran: KeluaranPendaftarBagiKelas = { dibagi };
  return keluaran;
}
