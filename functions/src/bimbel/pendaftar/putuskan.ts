import {
  FieldValue,
  getFirestore,
  type DocumentData,
  type DocumentSnapshot,
  type Firestore,
  type Transaction,
} from "firebase-admin/firestore";
import { error as catatGalat } from "firebase-functions/logger";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { bungkusTransaksi, wajibAdmin, wajibMasuk } from "../../akses.js";
import { sudahHadirSeminar } from "../absen/seminar.js";
import { kuotaPenuhBimbel } from "../daftar/aturan.js";
import { kodeGalat } from "../daftar/bersihkan.js";
import { muatProgram, refProgram, wajibBisaDiubah } from "../program/umum.js";
import { konfigPeran, putusanKunci, type KeanggotaanLama, type Putusan, type ProgramPeran } from "../peran.js";
import { siapkanSkor, terapkanSkor } from "../skor.js";
import {
  CALLABLE,
  KOLEKSI,
  idDokumenAman,
  periksaMasukan,
  type KeluaranPendaftarPutuskan,
  type KeputusanPendaftar,
  type MasukanPendaftarPutuskan,
  type StatusPendaftar,
} from "../skema.js";
import {
  adaDiSlot,
  angkaAman,
  bebasDuplikatBila,
  jalankanBerbatas,
  type HasilKerja,
  kelasDari,
  kelasProgram,
  keluarkanDariSlot,
  koleksiSlot,
  namaLengkap,
  peranDari,
  petakanTransaksiTertutup,
  potongTeks,
  refKeanggotaan,
  refPendaftar,
  rencanaPutusan,
  statusDari,
} from "./umum.js";

/**
 * Peringatan lunak untuk orang yang punya kehadiran tetapi tidak lagi `diterima`: absen bimbel (dokumen `absen` tetap) atau `hadir`
 * seminar (tetap di dokumen pendaftar). Kehadirannya tidak dihapus; admin memutuskan sendiri lewat aksi hapus hadir.
 */
export const PERINGATAN_PUNYA_ABSEN = "Orang ini punya absen.";

/** Status pendaftar seperti yang tertulis di layar admin. */
const SEBUTAN_STATUS: Record<StatusPendaftar, string> = { menunggu: "menunggu", diterima: "diterima", ditolak: "tidak diterima" };

/** Transaksi per uid yang berjalan serentak (kontrak bagian 8.5). */
const KONKURENSI = 10;

/** Percobaan ulang transaksi per uid saat berebut dokumen (bawaan Firestore: 5). */
const MAKS_PERCOBAAN = 8;

type HasilUid = KeluaranPendaftarPutuskan["hasil"][number];

/** Pesan untuk admin: galat kontrak apa adanya, galat tak terduga dicatat dan diganti pesan umum. */
function pesanGalat(galat: unknown): string {
  if (galat instanceof HttpsError) return potongTeks(galat.message);
  catatGalat("kelolaPendaftar.putuskan: galat tak terduga", { kode: kodeGalat(galat) });
  return "Terjadi kesalahan. Coba lagi.";
}

/**
 * Satu transaksi untuk satu uid. Semua bacaan dulu, baru tulisan (syarat transaksi Firestore). Mengembalikan
 * peringatan lunak (atau undefined).
 *
 * `program` adalah bacaan LUAR transaksi dan bisa basi (program baru dihapus, atau kelasnya baru dibuang). Karena itu keputusan
 * bimbel yang menulis atau memperbarui keanggotaan dan skor (semua status selain `ditolak`) membaca dokumen program SEGAR di dalam
 * transaksi ini: status harus masih bisa diubah (`wajibBisaDiubah`) dan kelas divalidasi terhadap `program.kelas` terbaru.
 * Penolakan (`ditolak`) hanya menghapus, jadi tidak membaca dokumen program: penolakan massal menulis penghitung dengan
 * `increment` tanpa membacanya, dan membacanya akan membuat belasan transaksi serentak saling membatalkan. Seminar tidak
 * menulis keanggotaan atau skor; dokumen programnya hanya dibaca saat kuota diperiksa (keluar dari `ditolak`; jalur itu
 * berjalan satu per satu, lihat `keluarDariDitolak`). `hadir` dan `coba` seminar tidak disentuh (`update` hanya status dan jejak).
 */
export async function proses(
  tx: Transaction,
  db: Firestore,
  adminUid: string,
  programId: string,
  program: DocumentData,
  k: KeputusanPendaftar,
): Promise<string | undefined> {
  const bimbel = program.jenis === "bimbel";
  const refPend = refPendaftar(db, programId, k.uid);
  const refAng = refKeanggotaan(db, k.uid);
  const refProg = refProgram(db, programId);
  const bacaProgramSegar = bimbel && k.status !== "ditolak";

  // --- bacaan ---
  let snapPend: DocumentSnapshot;
  let snapAng: DocumentSnapshot | null = null;
  let snapProgramSegar: DocumentSnapshot | null = null;
  if (bimbel) {
    const baca = await tx.getAll(refPend, refAng, ...(bacaProgramSegar ? [refProg] : []));
    snapPend = baca[0];
    snapAng = baca[1];
    snapProgramSegar = bacaProgramSegar ? baca[2] : null;
  } else {
    snapPend = await tx.get(refPend);
  }

  let programKini = program;
  if (snapProgramSegar !== null) {
    if (!snapProgramSegar.exists) throw new HttpsError("not-found", "Program tidak ditemukan.");
    programKini = snapProgramSegar.data() ?? {};
    wajibBisaDiubah(programKini);
  }
  if (!snapPend.exists) throw new HttpsError("not-found", "Pendaftar tidak ditemukan.");

  const pend = snapPend.data() ?? {};
  const peran = bimbel ? peranDari(pend) : "peserta";
  const statusLama = statusDari(pend);
  // Keputusan yang dibuat dari status yang sudah berubah tidak membatalkan keputusan admin lain (A-212). Yang tersimpannya sudah
  // sama dengan yang diminta diteruskan: dua admin memutuskan hal yang sama, atau kirim ulang sesudah koneksi putus.
  if (k.dasar !== undefined && k.dasar.status !== statusLama && k.status !== statusLama) {
    throw new HttpsError(
      "failed-precondition",
      `Status orang ini baru diubah admin lain menjadi ${SEBUTAN_STATUS[statusLama]}. Periksa lagi, lalu ulangi.`,
    );
  }
  const hasilRencana = rencanaPutusan({
    jenis: bimbel ? "bimbel" : "seminar",
    peran,
    statusLama,
    kelasLama: kelasDari(pend),
    statusBaru: k.status,
    kelasMasukan: k.kelas,
    kelasProgram: kelasProgram(programKini),
  });
  if ("galat" in hasilRencana) throw new HttpsError("invalid-argument", hasilRencana.galat);
  const rencana = hasilRencana.rencana;

  const lama = snapAng !== null && snapAng.exists ? (snapAng.data() ?? {}) : null;
  const idProgramLama = typeof lama?.programId === "string" ? lama.programId : null;
  const bacaProgramLama = rencana.perluKunci && idProgramLama !== null && idProgramLama !== programId && idDokumenAman(idProgramLama);
  const nama = namaLengkap(pend, typeof lama?.nama === "string" && lama.nama !== "" ? lama.nama : "Tanpa nama");

  const [snapProgramKuota, snapProgramLama, snapSlot, rencanaSkor, snapAbsen] = await Promise.all([
    rencana.periksaKuota && snapProgramSegar === null ? tx.get(refProg) : null,
    bacaProgramLama ? tx.get(refProgram(db, idProgramLama)) : null,
    rencana.keluarkanDariSlot ? tx.get(koleksiSlot(db, programId)) : null,
    rencana.bangunSkor ? siapkanSkor(tx, db, programId, k.uid, { program: programKini, anggota: { nama, kelas: rencana.kelasAkhir } }) : null,
    rencana.cekAbsen ? tx.get(refProg.collection(KOLEKSI.absen).where("uid", "==", k.uid).limit(1)) : null,
  ]);

  // --- keputusan (kuota dulu, lalu kunci: urutan yang sama dengan daftarProgram) ---
  const konfig = konfigPeran(programKini as ProgramPeran, peran);
  if (rencana.periksaKuota) {
    let kini: DocumentData = programKini; // bimbel: sudah segar
    if (snapProgramSegar === null) {
      // seminar: dokumen program dibaca khusus untuk kuota
      if (snapProgramKuota === null || !snapProgramKuota.exists) throw new HttpsError("not-found", "Program tidak ditemukan.");
      kini = snapProgramKuota.data() ?? {};
      wajibBisaDiubah(kini);
    }
    const { kuota } = konfigPeran(kini as ProgramPeran, peran);
    const terpakai = kini[konfig.penghitung];
    // Bimbel memakai aturan yang sama dengan `daftarProgram` (kuota kosong atau 0 = penuh); seminar: kosong atau 0 = tanpa batas.
    const penuh = bimbel ? kuotaPenuhBimbel(kuota, terpakai) : kuota !== null && kuota > 0 && angkaAman(terpakai) >= kuota;
    if (penuh) throw new HttpsError("resource-exhausted", "Kuota penuh; naikkan kuota dulu.");
  }

  let aksiKunci: Putusan | null = null;
  if (rencana.perluKunci) {
    const keanggotaanLama: KeanggotaanLama | null =
      lama === null
        ? null
        : {
            programId: idProgramLama ?? "",
            program: snapProgramLama !== null && snapProgramLama.exists ? (snapProgramLama.data() as ProgramPeran) : null,
          };
    const putusan = putusanKunci({ programBaru: programId, lama: keanggotaanLama, sekarangMs: Date.now() });
    if (putusan.aksi === "tolak") throw new HttpsError("failed-precondition", "Orang ini sudah terdaftar di program lain.");
    aksiKunci = putusan.aksi;
  }

  // --- tulisan ---
  const ubahPendaftar: DocumentData = { status: k.status, diperbarui: FieldValue.serverTimestamp() };
  if (bimbel) ubahPendaftar.kelas = rencana.kelasAkhir;
  if (k.status === "menunggu") {
    ubahPendaftar.diputuskanOleh = null;
    ubahPendaftar.diputuskanPada = null;
  } else if (statusLama !== k.status) {
    // Status tetap (mis. hanya kelasnya yang ditentukan): keputusannya tidak berubah. Yang diterima otomatis tetap tanpa keduanya.
    ubahPendaftar.diputuskanOleh = adminUid;
    ubahPendaftar.diputuskanPada = FieldValue.serverTimestamp();
  }
  tx.update(refPend, ubahPendaftar);

  if (rencana.deltaPenghitung !== 0) {
    tx.update(refProg, { [konfig.penghitung]: FieldValue.increment(rencana.deltaPenghitung) });
  }

  if (rencana.hapusKeanggotaan) {
    // Hanya keanggotaan milik program ini (invarian 3).
    if (lama !== null && idProgramLama === programId) tx.delete(refAng);
  } else if (aksiKunci === "sama") {
    tx.update(refAng, {
      peran,
      status: k.status,
      kelas: rencana.kelasAkhir,
      nama,
      // Staf yang kembali ke `menunggu` sudah keluar dari semua slot, jadi tanpa mapel.
      ...(peran !== "peserta" && k.status === "menunggu" ? { mapel: [] } : {}),
      diperbarui: FieldValue.serverTimestamp(),
    });
  } else if (aksiKunci === "buat" || aksiKunci === "timpa") {
    const dokumen = {
      uid: k.uid,
      programId,
      peran,
      status: k.status,
      kelas: rencana.kelasAkhir,
      mapel: [] as string[],
      nama,
      dibuat: FieldValue.serverTimestamp(),
      diperbarui: FieldValue.serverTimestamp(),
    };
    if (aksiKunci === "buat") tx.create(refAng, dokumen);
    else tx.set(refAng, dokumen);
  }

  const keluar: string[] = [];
  if (snapSlot !== null) {
    for (const d of snapSlot.docs) {
      const data = d.data();
      if (!adaDiSlot(data, k.uid)) continue;
      tx.update(d.ref, { ...keluarkanDariSlot(data, k.uid), diperbarui: FieldValue.serverTimestamp() });
      keluar.push(d.id);
    }
  }

  if (rencana.hapusSkor) tx.delete(refProg.collection(KOLEKSI.skor).doc(k.uid));
  if (rencanaSkor !== null) {
    // Skor yang hasil bangun ulangnya sama dengan yang tersimpan tidak ditulis ulang (keputusan yang diulang tidak membayar tulisan).
    const hasil = terapkanSkor(tx, rencanaSkor, { lewatiBilaSama: true });
    // Skor data contoh (`uji: true`) tidak dibangun ulang, tetapi kelasnya tetap mengikuti keanggotaan.
    if (hasil.alasan === "skorUji" && rencanaSkor.skorLama !== null && rencanaSkor.skorLama.kelas !== rencana.kelasAkhir) {
      tx.update(rencanaSkor.ref, { kelas: rencana.kelasAkhir, diperbarui: FieldValue.serverTimestamp() });
    }
  }

  if (keluar.length > 0) return potongTeks(`Dikeluarkan dari slot ${keluar.join(", ")}.`);
  if (snapAbsen !== null && !snapAbsen.empty) return PERINGATAN_PUNYA_ABSEN;
  // Seminar (A-115): `hadir` tetap disimpan saat pendaftar keluar dari `diterima`; admin diberi peringatan yang sama dengan bimbel.
  if (!bimbel && k.status !== "diterima" && sudahHadirSeminar(pend.hadir)) return PERINGATAN_PUNYA_ABSEN;
  return undefined;
}

async function putuskanSatu(
  db: Firestore,
  adminUid: string,
  programId: string,
  program: DocumentData,
  k: KeputusanPendaftar,
): Promise<HasilUid> {
  try {
    const peringatan = await bungkusTransaksi(() =>
      petakanTransaksiTertutup(() => db.runTransaction((tx) => proses(tx, db, adminUid, programId, program, k), { maxAttempts: MAKS_PERCOBAAN })),
    );
    return peringatan === undefined ? { uid: k.uid, ok: true } : { uid: k.uid, ok: true, peringatan };
  } catch (galat) {
    return { uid: k.uid, ok: false, galat: pesanGalat(galat) };
  }
}

/**
 * Penjadwalan saja: uid mana yang saat ini `ditolak` dan akan dikeluarkan dari sana. Transaksi mereka membaca dokumen
 * program (kuota) lalu menaikkan penghitungnya; belasan transaksi seperti itu serentak saling membatalkan (baca lalu
 * tulis pada dokumen yang sama) dan sebagian kehabisan percobaan. Karena itu mereka dijalankan satu per satu, SESUDAH
 * keputusan lain, sehingga penolakan dalam permintaan yang sama membebaskan kuota lebih dulu dan yang masuk lebih dulu
 * di daftar mendapat kuota lebih dulu. Pembacaan ini bukan syarat kebenaran: transaksi tiap uid membaca ulang statusnya.
 */
async function keluarDariDitolak(db: Firestore, programId: string, keputusan: readonly KeputusanPendaftar[]): Promise<boolean[]> {
  const snap = await db.getAll(...keputusan.map((k) => refPendaftar(db, programId, k.uid)));
  return keputusan.map((k, i) => k.status !== "ditolak" && snap[i].exists && statusDari(snap[i].data()) === "ditolak");
}

/**
 * `putuskan` (admin): terima, tolak, atau kembalikan ke menunggu, satu transaksi per uid (maksimal 10 serentak).
 * Kegagalan satu uid tidak membatalkan yang lain. Keadaan akhir mutlak, jadi mengulang permintaan aman
 * (kontrak bagian 8.5).
 */
export async function putuskan(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  await wajibAdmin(uid);
  const data: unknown = req.data;
  // Duplikat ditolak dengan pesan kontrak sebelum pemeriksaan bentuk (yang juga menolaknya, dengan awalan jalur).
  bebasDuplikatBila(typeof data === "object" && data !== null ? (data as { keputusan?: unknown }).keputusan : undefined, "uid");
  const galat = periksaMasukan(CALLABLE.kelolaPendaftar, data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0]);
  const masukan = data as MasukanPendaftarPutuskan;

  const db = getFirestore();
  const { data: program } = await muatProgram(db, masukan.programId);
  wajibBisaDiubah(program);

  // Dua jalur: yang biasa berjalan serentak (maksimal 10); yang keluar dari `ditolak` satu per satu sesudahnya.
  const { keputusan } = masukan;
  const lewatKuota = await keluarDariDitolak(db, masukan.programId, keputusan);
  const hasil = new Array<HasilKerja<HasilUid>>(keputusan.length);
  const kerjakan = async (indeks: number[], batas: number): Promise<void> => {
    const selesai = await jalankanBerbatas(indeks, batas, (i) => putuskanSatu(db, uid, masukan.programId, program, keputusan[i]));
    indeks.forEach((nomor, j) => {
      hasil[nomor] = selesai[j];
    });
  };
  const semua = keputusan.map((_, i) => i);
  await kerjakan(semua.filter((i) => !lewatKuota[i]), KONKURENSI);
  await kerjakan(semua.filter((i) => lewatKuota[i]), 1);

  const keluaran: KeluaranPendaftarPutuskan = {
    hasil: hasil.map((h, i): HasilUid => (h.ok ? h.nilai : { uid: keputusan[i].uid, ok: false, galat: pesanGalat(h.galat) })),
  };
  return keluaran;
}
