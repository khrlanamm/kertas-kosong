import { FieldValue, Timestamp, getFirestore, type DocumentData, type DocumentReference } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { bebasDuplikat, bungkusTransaksi, idDokumen, wajibAdmin, wajibMasuk } from "../../akses.js";
import { wajibDasarCocok } from "../dasar.js";
import { absenTerbuka } from "../jadwal.js";
import { tulisKabarJadwal } from "../kabar/jadwal.js";
import type { MasukanKabarJadwal } from "../kabar/murni.js";
import { perluKabarJadwal, teksKabarGeser } from "../presensi/geserJadwalMurni.js";
import {
  KOLEKSI,
  periksaMasukan,
  uraiIdPertemuan,
  type ItemJadwal,
  type KeluaranProgramAturJadwal,
  type KolomItemJadwal,
  type MasukanProgramAturJadwal,
} from "../skema.js";
import { rencanaPertemuan } from "../struktur.js";
import { peringatanBentrokAman, periksaItemJadwal } from "./jadwalPembantu.js";
import { namaPertemuan, strukturProgram } from "./sinkron.js";
import { ms, muatProgram, wajibBimbel, wajibBisaDiubah } from "./umum.js";

/**
 * Id pada daftar mentah diperiksa duplikatnya sebelum validasi bentuk, supaya pesannya persis kontrak
 * ("Daftar memuat duplikat."). Daftar yang bentuknya salah dibiarkan untuk `periksaMasukan`.
 */
function periksaDuplikat(data: unknown): void {
  if (typeof data !== "object" || data === null) return;
  const daftar = (data as { pertemuan?: unknown }).pertemuan;
  if (!Array.isArray(daftar)) return;
  if (daftar.every((x) => typeof x === "object" && x !== null && typeof (x as { id?: unknown }).id === "string")) {
    bebasDuplikat(daftar, "id");
  }
}

/** Tiap item mengirim jam, judul, atau dua-duanya; jam mulai dan jam selesai (juga di `dasar`) selalu berdua. */
function periksaKolom(daftar: readonly ItemJadwal[]): void {
  const separuh = (k: KolomItemJadwal) => (k.mulaiMs === undefined) !== (k.selesaiMs === undefined);
  for (const item of daftar) {
    if (separuh(item) || separuh(item.dasar ?? {})) throw new HttpsError("invalid-argument", "Jam mulai dan jam selesai harus dikirim bersama.");
    if (item.mulaiMs === undefined && item.judul === undefined) throw new HttpsError("invalid-argument", "Tidak ada yang diubah.");
  }
}

/** Kolom yang dikirim masih bernilai `dasar`-nya di `lama`, atau sudah bernilai yang dikirim. Kolom tanpa `dasar` selalu cocok. */
function dasarCocok(item: ItemJadwal, lama: DocumentData): boolean {
  const { dasar } = item;
  if (dasar === undefined) return true;
  const [mulai, selesai, judul] = [ms(lama.mulai), ms(lama.selesai), lama.judul ?? ""];
  const waktuSama = (k: KolomItemJadwal) => k.mulaiMs === mulai && k.selesaiMs === selesai;
  const waktuCocok = item.mulaiMs === undefined || dasar.mulaiMs === undefined || waktuSama(dasar) || waktuSama(item);
  const judulCocok = item.judul === undefined || dasar.judul === undefined || dasar.judul === judul || item.judul === judul;
  return waktuCocok && judulCocok;
}

/**
 * `kelolaProgram.aturJadwal` (kontrak 8.3, A-28, admin): isi atau kosongkan jam pertemuan, atau ubah judulnya. Yang tidak
 * dikirim tidak diubah, dan kolom yang sudah diubah orang lain sejak admin mulai mengisinya ditolak (`dasar`, A-207).
 * Semua item diperiksa dulu; satu galat menghentikan seluruhnya (tanpa penerapan sebagian). Pertemuan yang pernah digeser
 * mendapat kabar otomatis lagi bila jamnya berubah, di transaksi yang sama (A-136). Sesudah menulis, peringatan
 * bentrok dihitung atas semua pertemuan terjadwal program dan tidak pernah memblokir: bila pembacaannya gagal, jadwal yang
 * sudah tersimpan tetap dilaporkan berhasil dengan daftar peringatan kosong (galatnya dicatat tanpa data pribadi).
 */
export async function aturJadwal(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  await wajibAdmin(uid);
  periksaDuplikat(req.data);
  const galat = periksaMasukan("kelolaProgram", req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0]);
  const { programId, pertemuan: daftar } = req.data as MasukanProgramAturJadwal;
  periksaKolom(daftar);

  const db = getFirestore();
  await bungkusTransaksi(() =>
    db.runTransaction(async (tx) => {
      const sekarangMs = Date.now();
      const { ref, data: program } = await muatProgram(db, programId, tx);
      wajibBimbel(program);
      wajibBisaDiubah(program);
      const struktur = strukturProgram(program);
      const rencana = new Set(rencanaPertemuan(struktur).map((p) => p.id));
      const koleksi = ref.collection(KOLEKSI.pertemuan);
      const refs = daftar.map((item) => koleksi.doc(idDokumen(item.id, "id")));
      const snaps = await tx.getAll(...refs);

      const pembaruan: { ref: DocumentReference; data: DocumentData }[] = [];
      const kabar: MasukanKabarJadwal[] = [];
      daftar.forEach((item, i) => {
        const urai = uraiIdPertemuan(item.id);
        const fase = urai === null ? undefined : struktur.fase.find((f) => f.no === urai.fase);
        // Pertemuan di luar struktur sekarang (yatim) tidak bisa dijadwalkan: sama dengan tidak ada.
        if (!snaps[i].exists || !rencana.has(item.id) || fase === undefined) throw new HttpsError("not-found", "Pertemuan tidak ditemukan.");
        const lama = snaps[i].data() ?? {};
        const nama = namaPertemuan(struktur, item.id);
        const data: DocumentData = { diperbarui: FieldValue.serverTimestamp(), diperbaruiOleh: uid };
        if (item.mulaiMs !== undefined && item.selesaiMs !== undefined) {
          const galatWaktu = periksaItemJadwal(fase, item.mulaiMs, item.selesaiMs);
          if (galatWaktu !== null) throw new HttpsError("invalid-argument", galatWaktu);
          // Tanpa jadwal, absen yang terbuka tidak bisa ditutup dan kehadirannya tidak bisa diperbaiki, sedangkan peserta masih bisa absen.
          if (item.mulaiMs === null && absenTerbuka({ absenDibuka: lama.absenDibuka === true, absenSampai: ms(lama.absenSampai) }, sekarangMs)) {
            throw new HttpsError(
              "failed-precondition",
              `Absen ${nama.namaMapel} kelas ${nama.kelas} ${nama.namaFase} sedang dibuka. Tutup absennya dulu sebelum mengosongkan jadwalnya.`,
            );
          }
          data.mulai = item.mulaiMs === null ? null : Timestamp.fromMillis(item.mulaiMs);
          data.selesai = item.selesaiMs === null ? null : Timestamp.fromMillis(item.selesaiMs);
          // Pertemuan yang pernah digeser sudah punya kabar yang menyebut jamnya (A-136), jadi tiap perubahan jamnya dikabarkan lagi.
          const jam = { mulaiLamaMs: ms(lama.mulai), selesaiLamaMs: ms(lama.selesai), mulaiMs: item.mulaiMs, selesaiMs: item.selesaiMs };
          if (Array.isArray(lama.riwayatJadwal) && lama.riwayatJadwal.length > 0 && perluKabarJadwal({ ...jam, sekarangMs })) {
            const judulPertemuan = item.judul ?? (typeof lama.judul === "string" ? lama.judul : "");
            kabar.push({ pertemuanId: item.id, ...teksKabarGeser({ ...nama, ...jam, judulPertemuan, alasan: null }), sekarangMs });
          }
        }
        if (item.judul !== undefined) data.judul = item.judul;
        wajibDasarCocok(dasarCocok(item, lama), `Jadwal ${nama.singkatanMapel} kelas ${nama.kelas} ${nama.namaFase}`);
        pembaruan.push({ ref: refs[i], data });
      });
      for (const p of pembaruan) tx.update(p.ref, p.data);
      for (const k of kabar) tulisKabarJadwal(tx, db, programId, k);
    }),
  );

  const keluaran: KeluaranProgramAturJadwal = { diterapkan: daftar.length, peringatan: await peringatanBentrokAman(db, programId) };
  return keluaran;
}
