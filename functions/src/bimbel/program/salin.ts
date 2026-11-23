import { FieldValue, Timestamp, getFirestore, type DocumentData, type DocumentReference, type Firestore } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { bungkusTransaksi, wajibAdmin, wajibMasuk } from "../../akses.js";
import { KOLEKSI, periksaMasukan, uraiIdPertemuan, type KeluaranProgramSalin, type MasukanProgramSalin } from "../skema.js";
import { rencanaPertemuan, type Struktur } from "../struktur.js";
import { MS_HARI, susunPerubahanSalinan } from "./bawaan.js";
import { periksaItemJadwal } from "./jadwalPembantu.js";
import { periksaProgram, petakanWaktuProgram } from "./periksaProgram.js";
import { bersihkanProgramSetengahJadi, sinkronkanPertemuan, strukturProgram } from "./sinkron.js";
import { muatProgram, ms } from "./umum.js";

/**
 * `kelolaProgram.salin` (kontrak 8.3, A-33, admin): program baru berstatus `draf` dari program yang ada (juga program uji
 * dan program selesai). Id dibuat server. Menyalin jenis, deskripsi, struktur, konfigurasi pendaftaran semua peran, poin,
 * tampilNama, dan panduan; semua tanggal digeser sebesar selisih hari antara `fase[0].mulai` sumber dan `mulaiFase1Baru`.
 * Penghitung 0; tanpa orang, materi, tautan, dan absen. Slot dan pertemuan dibuat lewat `sinkronkanPertemuan`, lalu jadwal
 * (bila `salinJadwal`) disalin dengan jam yang tetap. Gagal di tengah jalan: program baru dihapus kembali.
 */

const BATCH_MAKS = 400;

/** Waktu masukan (milidetik) ke Timestamp; nilai lain (null, teks) dibiarkan. */
const keStempel = (v: unknown): unknown => (typeof v === "number" ? Timestamp.fromMillis(v) : v);

/**
 * Salin `mulai` dan `selesai` pertemuan sumber ke pertemuan baru yang id-nya sama, digeser `selisihMs`. Hanya yang
 * berjadwal penuh dan tetap sah terhadap fase baru (rentang fase dan durasi) yang disalin; sisanya dibiarkan belum berjadwal.
 */
async function salinJadwal(db: Firestore, sumber: DocumentReference, baru: DocumentReference, struktur: Struktur, selisihMs: number, uid: string): Promise<void> {
  const rencana = new Set(rencanaPertemuan(struktur).map((p) => p.id));
  const fasePerNomor = new Map(struktur.fase.map((f) => [f.no, f]));
  const snap = await sumber.collection(KOLEKSI.pertemuan).select("fase", "mulai", "selesai").get();

  const pembaruan: { ref: DocumentReference; data: DocumentData }[] = [];
  for (const d of snap.docs) {
    if (!rencana.has(d.id)) continue;
    const mulai = ms(d.get("mulai"));
    const selesai = ms(d.get("selesai"));
    if (mulai === null || selesai === null) continue;
    const nomor = uraiIdPertemuan(d.id)?.fase;
    const fase = nomor === undefined ? undefined : fasePerNomor.get(nomor);
    if (fase === undefined) continue;
    const mulaiBaru = mulai + selisihMs;
    const selesaiBaru = selesai + selisihMs;
    if (periksaItemJadwal(fase, mulaiBaru, selesaiBaru) !== null) continue;
    pembaruan.push({
      ref: baru.collection(KOLEKSI.pertemuan).doc(d.id),
      data: {
        mulai: Timestamp.fromMillis(mulaiBaru),
        selesai: Timestamp.fromMillis(selesaiBaru),
        diperbarui: FieldValue.serverTimestamp(),
        diperbaruiOleh: uid,
      },
    });
  }
  for (let i = 0; i < pembaruan.length; i += BATCH_MAKS) {
    const batch = db.batch();
    for (const p of pembaruan.slice(i, i + BATCH_MAKS)) batch.update(p.ref, p.data);
    await batch.commit();
  }
}

export async function salin(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  await wajibAdmin(uid);
  const galat = periksaMasukan("kelolaProgram", req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0]);
  const masukan = req.data as MasukanProgramSalin;

  const db = getFirestore();
  const { ref: refSumber, data: sumber } = await muatProgram(db, masukan.sumberId);
  if (sumber.status === "dihapus") throw new HttpsError("failed-precondition", "Program sedang dihapus.");

  const susun = susunPerubahanSalinan(sumber, masukan.judul, masukan.mulaiFase1Baru);
  if (!susun.ok) throw new HttpsError(susun.kode ?? "failed-precondition", susun.galat);
  const hasil = periksaProgram({ lama: null, perubahan: susun.perubahan, jenis: sumber.jenis, sekarangMs: Date.now(), uji: masukan.uji === true });
  if (!hasil.ok) throw new HttpsError(hasil.kode, hasil.galat);

  const struktur = strukturProgram(hasil.dokumenBaru);
  const lengkap = hasil.dokumenBaru.jenis === "bimbel" && struktur.kelas.length > 0 && struktur.mapel.length > 0 && struktur.fase.length > 0;

  const ref = db.collection(KOLEKSI.program).doc();
  await bungkusTransaksi(() =>
    ref.create({
      ...petakanWaktuProgram(hasil.dokumenBaru, keStempel),
      dibuatOleh: uid,
      diperbaruiOleh: uid,
      dibuat: FieldValue.serverTimestamp(),
      diperbarui: FieldValue.serverTimestamp(),
    }),
  );

  if (lengkap) {
    try {
      await sinkronkanPertemuan(db, ref.id, struktur);
      if (masukan.salinJadwal !== false) await salinJadwal(db, refSumber, ref, struktur, susun.selisihHari * MS_HARI, uid);
      // penanda dipasang terakhir supaya program setengah jadi tidak pernah tampak lengkap
      await ref.update({ pertemuanDibuat: true, diperbarui: FieldValue.serverTimestamp(), diperbaruiOleh: uid });
    } catch (galatSalin) {
      // Kegagalan membersihkan tidak menutupi galat asli, tetapi dicatat (tanpa data pribadi) supaya sisanya bisa dihapus.
      await bersihkanProgramSetengahJadi(db, ref);
      throw galatSalin;
    }
  }

  const keluaran: KeluaranProgramSalin = { programId: ref.id };
  return keluaran;
}
