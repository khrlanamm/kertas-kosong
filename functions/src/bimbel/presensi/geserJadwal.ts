import { FieldValue, Timestamp } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { wajibMasuk } from "../../akses.js";
import { bacaSlotPertemuan, fasilitatorDiSlot, uraiPertemuanAtauGalat } from "../peranSlot.js";
import { peringatanBentrokAman } from "../program/jadwalPembantu.js";
import { strukturProgram } from "../program/sinkron.js";
import { ms, muatProgram, wajibBimbel, wajibBisaDiubah } from "../program/umum.js";
import { rencanaPertemuan } from "../struktur.js";
import { BATAS, CALLABLE, KOLEKSI, periksaMasukan, type KeluaranPresensiGeserJadwal, type MasukanPresensiGeserJadwal } from "../skema.js";
import { tulisKabarJadwal } from "../kabar/jadwal.js";
import { GALAT_GESER, POLA_GALAT_ALASAN, bentrokPertemuan, entriRiwayat, periksaAlasan, putuskanGeser, susunRiwayat, teksKabarGeser } from "./geserJadwalMurni.js";
import { GALAT_BUKAN_FASILITATOR_GESER, gerbangPeranPertemuan, jalankanTransaksi, wajibProgramAktif } from "./umum.js";

/** Galat skema pertama; `alasan` yang terlalu pendek (mentah) diganti pesan kontrak. */
function galatMasukan(galat: string, data: unknown): string {
  const alasan: unknown = typeof data === "object" && data !== null ? (data as { alasan?: unknown }).alasan : undefined;
  if (POLA_GALAT_ALASAN.test(galat) && typeof alasan === "string" && alasan.trim().length < BATAS.geserAlasanMin) return GALAT_GESER.alasanPendek;
  return galat;
}

/**
 * `kelolaPresensi.geserJadwal` `{programId, pertemuanId, mulaiMs, selesaiMs, alasan}` (kontrak 4.6, 8.6, A-122): geser jadwal
 * SATU pertemuan dengan alasan. Pemanggil: fasilitator slot pertemuan itu atau admin (tentor, peserta, dan fasilitator slot
 * lain ditolak sebelum bentuk masukan diperiksa).
 *
 * Satu transaksi membaca program (bimbel, bukan `selesai`/`dihapus`; fasilitator juga program aktif), slot (fasilitator,
 * diperiksa ulang), pertemuan (harus ada di struktur sekarang), dan satu `absen` pertemuan itu, lalu memutuskan lewat
 * `putuskanGeser` (murni). Batas fasilitator: pertemuan terjadwal, absensi belum pernah dibuka, belum ada absen, mulai baru
 * setelah sekarang, berbeda dari jadwal sekarang, riwayat < 20. Admin hanya kena syarat waktu sah, terjadwal, dan berbeda;
 * absen yang sudah ada menjadi peringatan `sudahAdaAbsen`. Menulis `mulai`, `selesai`, `diperbarui`, `diperbaruiOleh`, dan satu
 * entri `riwayatJadwal` (peran pelaku, bukan uid; `pada` jam fungsi karena stempel server tidak boleh di dalam larik).
 *
 * Di transaksi yang sama ditulis kabar program otomatis untuk kelas pertemuan itu (`tulisKabarJadwal`, A-134, A-136).
 *
 * Sesudah tersimpan, bentrok yang melibatkan pertemuan ini dihitung seperti `aturJadwal`; galat bacaannya tidak menggagalkan
 * penggeseran (daftar kosong).
 */
export async function geserJadwal(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  const gerbang = await gerbangPeranPertemuan(req, uid, GALAT_BUKAN_FASILITATOR_GESER);
  const galat = periksaMasukan(CALLABLE.kelolaPresensi, req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galatMasukan(galat[0], req.data));
  const masukan = req.data as MasukanPresensiGeserJadwal;
  const alasanSah = periksaAlasan(masukan.alasan);
  if ("galat" in alasanSah) throw new HttpsError("invalid-argument", alasanSah.galat);
  const { db, admin, programId, pertemuanId } = gerbang;
  const nomorFase = uraiPertemuanAtauGalat(pertemuanId).fase;

  const { sudahAdaAbsen } = await jalankanTransaksi(db, async (tx) => {
    const sekarangMs = Date.now();
    const { ref: refProg, data: program } = await muatProgram(db, programId, tx);
    wajibBimbel(program);
    wajibBisaDiubah(program);
    if (!admin) {
      wajibProgramAktif(program, sekarangMs);
      // Diperiksa ulang di dalam transaksi: fasilitator yang baru dikeluarkan dari slot tidak bisa menggeser lagi.
      const slot = await bacaSlotPertemuan(db, programId, pertemuanId, tx);
      if (!fasilitatorDiSlot(slot, uid)) throw new HttpsError("permission-denied", GALAT_BUKAN_FASILITATOR_GESER);
    }
    // Berurutan, bukan `Promise.all` (lihat `bacaSumberMentah`).
    const refPert = refProg.collection(KOLEKSI.pertemuan).doc(pertemuanId);
    const snap = await tx.get(refPert);
    const struktur = strukturProgram(program);
    const fase = struktur.fase.find((f) => f.no === nomorFase);
    // Pertemuan di luar struktur sekarang (yatim) tidak bisa digeser: sama dengan tidak ada (seperti `aturJadwal`).
    if (!snap.exists || fase === undefined || !rencanaPertemuan(struktur).some((p) => p.id === pertemuanId)) {
      throw new HttpsError("not-found", "Pertemuan tidak ditemukan.");
    }
    const absen = await tx.get(refProg.collection(KOLEKSI.absen).where("pertemuanId", "==", pertemuanId).limit(1));
    const data = snap.data() ?? {};
    const riwayatLama: unknown = data.riwayatJadwal;
    const mulaiLamaMs = ms(data.mulai);
    const selesaiLamaMs = ms(data.selesai);
    const putusan = putuskanGeser({
      admin,
      fase,
      pertemuan: {
        mulaiMs: mulaiLamaMs,
        selesaiMs: selesaiLamaMs,
        absenDibuka: data.absenDibuka === true,
        bukaKe: typeof data.bukaKe === "number" && Number.isFinite(data.bukaKe) ? data.bukaKe : 0,
        jumlahRiwayat: Array.isArray(riwayatLama) ? riwayatLama.length : 0,
      },
      adaAbsen: !absen.empty,
      mulaiMs: masukan.mulaiMs,
      selesaiMs: masukan.selesaiMs,
      sekarangMs,
    });
    if (putusan.jenis === "tolak") throw new HttpsError(putusan.kode, putusan.pesan);
    // `putuskanGeser` menolak pertemuan tanpa jadwal, jadi kedua waktu lama pasti ada di sini.
    const entri = entriRiwayat(Timestamp.fromMillis, {
      mulaiLamaMs: mulaiLamaMs as number,
      selesaiLamaMs: selesaiLamaMs as number,
      mulaiMs: masukan.mulaiMs,
      selesaiMs: masukan.selesaiMs,
      alasan: alasanSah.alasan,
      olehPeran: admin ? "admin" : "fasilitator",
      sekarangMs,
    });
    tx.update(refPert, {
      mulai: Timestamp.fromMillis(masukan.mulaiMs),
      selesai: Timestamp.fromMillis(masukan.selesaiMs),
      diperbarui: FieldValue.serverTimestamp(),
      diperbaruiOleh: uid,
      riwayatJadwal: susunRiwayat(riwayatLama, putusan.buang, entri),
    });
    // Kabar otomatis untuk kelas pertemuan itu (A-134, A-136), di transaksi yang sama: jadwal dan kabarnya tersimpan bersama.
    const [kelas, idMapel] = pertemuanId.split("_");
    const mapelProgram: unknown = program.mapel;
    const namaMapel = Array.isArray(mapelProgram)
      ? String((mapelProgram.find((x) => typeof x === "object" && x !== null && (x as { id?: unknown }).id === idMapel) as { nama?: unknown } | undefined)?.nama ?? idMapel)
      : idMapel;
    const teks = teksKabarGeser({
      namaMapel,
      kelas,
      fase: nomorFase,
      judulPertemuan: typeof data.judul === "string" ? data.judul : "",
      mulaiLamaMs: mulaiLamaMs as number,
      selesaiLamaMs: selesaiLamaMs as number,
      mulaiMs: masukan.mulaiMs,
      selesaiMs: masukan.selesaiMs,
      alasan: alasanSah.alasan,
    });
    tulisKabarJadwal(tx, db, programId, { pertemuanId, judul: teks.judul, isi: teks.isi, sekarangMs });
    return { sudahAdaAbsen: putusan.sudahAdaAbsen };
  });

  const keluaran: KeluaranPresensiGeserJadwal = {
    mulaiMs: masukan.mulaiMs,
    selesaiMs: masukan.selesaiMs,
    peringatan: bentrokPertemuan(await peringatanBentrokAman(db, programId), pertemuanId),
    sudahAdaAbsen,
  };
  return keluaran;
}
