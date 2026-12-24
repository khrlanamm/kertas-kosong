import { FieldValue, Timestamp, type DocumentData, type DocumentReference, type Firestore } from "firebase-admin/firestore";
import * as logger from "firebase-functions/logger";
import { HttpsError } from "firebase-functions/v2/https";
import { bungkusTransaksi } from "../../akses.js";
import { KOLEKSI, idSlot, uraiIdPertemuan } from "../skema.js";
import { periksaStruktur, rencanaPertemuan, type Struktur } from "../struktur.js";
import { refProgram } from "./umum.js";

/**
 * Sinkronisasi dokumen `slot` dan `pertemuan` dengan struktur program (kontrak 4.5, 4.6, 8.3 `buatPertemuan`).
 * Dipakai `buatPertemuan` dan (nantinya) `salin`. Idempoten: dipanggil berulang tidak mengubah hasil akhir.
 */

export interface HasilSinkron {
  /** Dokumen pertemuan yang baru dibuat. */
  dibuat: number;
  /** Pertemuan dalam rencana yang sudah ada sebelumnya. `dibuat + ada` = jumlah pertemuan rencana. */
  ada: number;
  /** Dokumen pertemuan yatim yang kosong lalu dihapus (slot yatim yang terhapus tidak dihitung). */
  dihapus: number;
  /** Id pertemuan dan slot yatim yang TIDAK dihapus karena sudah punya data atau staf (pertemuan dulu, lalu slot). */
  tertahan: string[];
  /** Pesan untuk admin tentang yang tertahan (Indonesia). */
  peringatan: string[];
}

export interface RencanaSlot {
  id: string;
  kelas: string;
  mapel: string;
}

export interface RencanaPertemuanDok {
  id: string;
  slotId: string;
  kelas: string;
  mapel: string;
  fase: number;
  judul: string;
}

export interface RencanaDokumen {
  slot: RencanaSlot[];
  pertemuan: RencanaPertemuanDok[];
}

const PERINGATAN_TEKS_MAKS = 200;
const PANJANG_PERINGATAN_MAKS = 500;
const KELOMPOK_TRANSAKSI = 10;
const KODE_SUDAH_ADA = 6;

/** Judul bawaan pertemuan: "{singkatan mapel} {nama fase} Kelas {kelas}", mis. "PU Fase 1 Kelas A". */
export function judulPertemuan(singkatanMapel: string, namaFase: string, kelas: string): string {
  return `${singkatanMapel} ${namaFase} Kelas ${kelas}`;
}

/** Nama-nama satu pertemuan, untuk kabar otomatis dan pesan galat. */
export interface NamaPertemuan {
  kelas: string;
  namaMapel: string;
  singkatanMapel: string;
  namaFase: string;
  judulBawaan: string;
}

/** Nama-nama pertemuan [pertemuanId] dari struktur program. Mapel atau fase di luar struktur memakai id dan nomornya. */
export function namaPertemuan(struktur: Struktur, pertemuanId: string): NamaPertemuan {
  const [kelas, idMapel, nomor] = pertemuanId.split("_");
  const mapel = struktur.mapel.find((m) => m.id === idMapel);
  const singkatanMapel = mapel?.singkatan ?? idMapel;
  const namaFase = struktur.fase.find((f) => f.no === Number(nomor))?.nama ?? `Fase ${nomor}`;
  return { kelas, namaMapel: mapel?.nama ?? idMapel, singkatanMapel, namaFase, judulBawaan: judulPertemuan(singkatanMapel, namaFase, kelas) };
}

/** Slot dan pertemuan yang harus ada untuk struktur ini, terurut kelas x mapel x fase. Slot unik per kelas x mapel. */
export function rencanaDokumen(struktur: Struktur): RencanaDokumen {
  const mapel = new Map(struktur.mapel.map((m) => [m.id, m]));
  const fase = new Map(struktur.fase.map((f) => [f.no, f]));
  const slot = new Map<string, RencanaSlot>();
  const pertemuan = rencanaPertemuan(struktur).map((p) => {
    if (!slot.has(p.slotId)) slot.set(p.slotId, { id: p.slotId, kelas: p.kelas, mapel: p.mapel });
    return { ...p, judul: judulPertemuan(mapel.get(p.mapel)?.singkatan ?? p.mapel, fase.get(p.fase)?.nama ?? `Fase ${p.fase}`, p.kelas) };
  });
  return { slot: [...slot.values()], pertemuan };
}

/**
 * Pertemuan yang ada di struktur lama dan baru tetapi judul bawaannya berganti, karena nama fase atau singkatan mapelnya
 * diubah. Kosong bila tidak ada nama yang berubah.
 */
export function judulBawaanBerubah(lama: Struktur, baru: Struktur): { id: string; lama: string; baru: string }[] {
  const judulLama = new Map(rencanaDokumen(lama).pertemuan.map((p) => [p.id, p.judul]));
  return rencanaDokumen(baru).pertemuan.flatMap((p) => {
    const semula = judulLama.get(p.id);
    return semula === undefined || semula === p.judul ? [] : [{ id: p.id, lama: semula, baru: p.judul }];
  });
}

const tiada = (v: unknown): boolean => v === undefined || v === null;
const teksKosong = (v: unknown): boolean => tiada(v) || v === "";
const daftarKosong = (v: unknown): boolean => tiada(v) || (Array.isArray(v) && v.length === 0);

/**
 * Pertemuan "kosong" menurut kontrak 4.6: belum dijadwalkan, tanpa rekaman dan catatan, absen belum pernah dibuka.
 * (`selesai` ikut diperiksa supaya jadwal separuh tidak dianggap kosong; judul tidak dihitung.) Ini baru separuh
 * definisi: dokumen `meet`, `materi`, `absen`, `abstrak` miliknya juga harus tidak ada (diperiksa terhadap database).
 * Dokumen yang tidak terbaca (`undefined`) tidak pernah dianggap kosong.
 */
export function pertemuanKosong(data: DocumentData | undefined): boolean {
  if (data === undefined) return false;
  return (
    tiada(data.mulai) &&
    tiada(data.selesai) &&
    teksKosong(data.linkRekaman) &&
    teksKosong(data.catatan) &&
    (data.absenDibuka === false || tiada(data.absenDibuka)) &&
    (data.bukaKe === 0 || tiada(data.bukaKe))
  );
}

/** Slot tanpa tentor dan fasilitator. Isi yang bentuknya tidak dikenal dianggap berisi. */
export function slotKosong(data: DocumentData | undefined): boolean {
  if (data === undefined) return false;
  return daftarKosong(data.tentorUid) && daftarKosong(data.fasilitatorUid) && daftarKosong(data.tentor) && daftarKosong(data.fasilitator);
}

/**
 * Pesan untuk yang tertahan. Dimensi yang hilang dari struktur disebut sekali per nilai (pesan sama dengan
 * `perubahanStruktur`): "Kelas B tidak bisa dihapus karena sudah punya data." Pertemuan yang id-nya tidak bisa
 * diuraikan disebut per id; slot berstaf disebut per slot. Urutan: kelas, mapel, fase, pertemuan, slot.
 */
export function peringatanTertahan(struktur: Struktur, idPertemuan: readonly string[], idSlotBerstaf: readonly string[] = []): string[] {
  const kelasAda = new Set(struktur.kelas);
  const mapelAda = new Set(struktur.mapel.map((m) => m.id));
  const faseAda = new Set(struktur.fase.map((f) => f.no));
  const kelas = new Set<string>();
  const mapel = new Set<string>();
  const fase = new Set<number>();
  const lain = new Set<string>();
  for (const id of idPertemuan) {
    const urai = uraiIdPertemuan(id);
    let dijelaskan = false;
    if (urai !== null) {
      if (!kelasAda.has(urai.kelas)) {
        kelas.add(urai.kelas);
        dijelaskan = true;
      }
      if (!mapelAda.has(urai.mapel)) {
        mapel.add(urai.mapel);
        dijelaskan = true;
      }
      if (!faseAda.has(urai.fase)) {
        fase.add(urai.fase);
        dijelaskan = true;
      }
    }
    if (!dijelaskan) lain.add(id);
  }
  const urut = (s: Iterable<string>) => [...s].sort();
  return [
    ...urut(kelas).map((k) => `Kelas ${k} tidak bisa dihapus karena sudah punya data.`),
    ...urut(mapel).map((m) => `Mapel ${m} tidak bisa dihapus karena sudah punya data.`),
    ...[...fase].sort((a, b) => a - b).map((n) => `Fase ${n} tidak bisa dihapus karena sudah punya data.`),
    ...urut(lain).map((id) => `Pertemuan ${id} tidak bisa dihapus karena sudah punya data.`),
    ...urut(idSlotBerstaf).map((id) => `Slot ${id} tidak bisa dihapus karena masih punya tentor atau fasilitator.`),
  ];
}

/** Batasi peringatan teks sesuai skema keluaran (<= 200 butir, tiap butir <= 500 karakter). */
export function batasiPeringatanTeks(daftar: readonly string[]): string[] {
  const potong = (t: string) => (t.length <= PANJANG_PERINGATAN_MAKS ? t : `${t.slice(0, PANJANG_PERINGATAN_MAKS - 3)}...`);
  if (daftar.length <= PERINGATAN_TEKS_MAKS) return daftar.map(potong);
  return [...daftar.slice(0, PERINGATAN_TEKS_MAKS - 1).map(potong), `Dan ${daftar.length - (PERINGATAN_TEKS_MAKS - 1)} peringatan lainnya.`];
}

/**
 * Struktur (kelas, mapel, fase) dari dokumen program lewat `periksaStruktur`. Galat dari dokumen yang tersimpan adalah
 * `failed-precondition` (masukan klien tidak salah). Dengan `tidakKosong`, kelas, mapel, dan fase masing-masing minimal 1.
 */
export function strukturProgram(program: DocumentData, opsi: { tidakKosong?: boolean } = {}): Struktur {
  const hasil = periksaStruktur({ kelas: program.kelas ?? [], mapel: program.mapel ?? [], fase: program.fase ?? [] });
  if (!hasil.ok) throw new HttpsError("failed-precondition", hasil.galat[0] ?? "Struktur program tidak sah.");
  const struktur = hasil.data;
  if (opsi.tidakKosong === true) {
    if (struktur.kelas.length === 0) throw new HttpsError("failed-precondition", "Belum ada kelas. Tambahkan minimal satu kelas.");
    if (struktur.mapel.length === 0) throw new HttpsError("failed-precondition", "Belum ada mapel. Tambahkan minimal satu mapel.");
    if (struktur.fase.length === 0) throw new HttpsError("failed-precondition", "Belum ada fase. Tambahkan minimal satu fase.");
  }
  return struktur;
}

const teksTakKosong = (v: unknown): string[] => (Array.isArray(v) ? v.filter((x): x is string => typeof x === "string" && x !== "") : []);

/** Id mapel dari larik `[{id, nama, singkatan}]`; unsur tanpa id teks dibuang. */
function idMapelDari(v: unknown): string[] {
  if (!Array.isArray(v)) return [];
  const hasil: string[] = [];
  for (const m of v) {
    const id: unknown = typeof m === "object" && m !== null ? (m as { id?: unknown }).id : undefined;
    if (typeof id === "string" && id !== "") hasil.push(id);
  }
  return hasil;
}

/**
 * Kelas dan mapel yang ada di struktur `lama` tetapi tidak di struktur `baru` (dibaca longgar dari dokumen program: kolom yang
 * hilang atau rusak dibaca kosong). Urutan mengikuti struktur lama. Penambahan dan perubahan urutan tidak dihitung.
 */
export function dimensiHilang(lama: DocumentData, baru: DocumentData): { kelas: string[]; mapel: string[] } {
  const kelasBaru = new Set(teksTakKosong(baru.kelas));
  const mapelBaru = new Set(idMapelDari(baru.mapel));
  return {
    kelas: teksTakKosong(lama.kelas).filter((k) => !kelasBaru.has(k)),
    mapel: idMapelDari(lama.mapel).filter((m) => !mapelBaru.has(m)),
  };
}

/** Penulis catatan peringatan (bawaan: `logger.warn`); disuntik supaya bisa diuji. */
export type CatatPeringatan = (pesan: string, data: Record<string, unknown>) => void;

/**
 * Hapus program setengah jadi (hasil `salin` yang gagal di tengah jalan) beserta seluruh isinya. Kegagalan pembersihan tidak
 * boleh menutupi galat asli pemanggil, jadi tidak dilempar; tetapi tidak boleh diam: dicatat tanpa data pribadi (hanya id
 * program, kode, dan pesan galat) supaya program sisa bisa dicari dan dihapus admin.
 */
export async function bersihkanProgramSetengahJadi(
  db: Pick<Firestore, "recursiveDelete">,
  ref: Pick<DocumentReference, "id">,
  catat: CatatPeringatan = logger.warn,
): Promise<void> {
  try {
    await db.recursiveDelete(ref as DocumentReference);
  } catch (galat) {
    const kode: unknown = typeof galat === "object" && galat !== null ? (galat as { code?: unknown }).code : undefined;
    catat("salin: program setengah jadi gagal dibersihkan; hapus lewat hapusProgram.", {
      programId: ref.id,
      kode: typeof kode === "string" || typeof kode === "number" ? kode : null,
      pesan: galat instanceof Error ? galat.message : String(galat),
    });
  }
}

/** Nilai waktu dokumen baru: `serverTimestamp()` atau `Timestamp` bila jam disuntik. */
export type WaktuDokumen = FieldValue | Timestamp;

/** Isi dokumen slot baru (kontrak 4.5): tanpa tentor dan fasilitator. */
export function dataSlotBaru(s: RencanaSlot, waktu: WaktuDokumen): DocumentData {
  return { kelas: s.kelas, mapel: s.mapel, tentor: [], tentorUid: [], fasilitator: [], fasilitatorUid: [], diperbarui: waktu };
}

/** Isi dokumen pertemuan baru (kontrak 4.6): belum dijadwalkan, absen belum pernah dibuka. */
export function dataPertemuanBaru(p: RencanaPertemuanDok, waktu: WaktuDokumen): DocumentData {
  return {
    kelas: p.kelas,
    mapel: p.mapel,
    fase: p.fase,
    judul: p.judul,
    mulai: null,
    selesai: null,
    linkRekaman: "",
    catatan: "",
    absenDibuka: false,
    absenSampai: null,
    bukaKe: 0,
    dibuat: waktu,
    diperbarui: waktu,
    diperbaruiOleh: null,
  };
}

function sudahAda(galat: unknown): boolean {
  const kode = typeof galat === "object" && galat !== null ? (galat as { code?: unknown }).code : undefined;
  return kode === KODE_SUDAH_ADA || kode === "already-exists" || kode === "ALREADY_EXISTS";
}

type HasilBuat = { status: "dibuat" } | { status: "sudahAda" } | { status: "gagal"; galat: unknown };

/**
 * Buat dokumen baru lewat BulkWriter dengan `create`. Dokumen yang ternyata sudah ada (dibuat permintaan lain di antara
 * pembacaan dan penulisan) dihitung sudah ada, bukan galat, supaya panggilan serentak aman. Galat lain dilempar setelah
 * semua operasi selesai. Hasilnya sejajar dengan `daftar`.
 */
async function buatBanyak(db: Firestore, daftar: readonly { ref: DocumentReference; data: DocumentData }[]): Promise<("dibuat" | "sudahAda")[]> {
  if (daftar.length === 0) return [];
  const penulis = db.bulkWriter();
  const janji = daftar.map(
    ({ ref, data }): Promise<HasilBuat> =>
      penulis.create(ref, data).then(
        (): HasilBuat => ({ status: "dibuat" }),
        (galat: unknown): HasilBuat => (sudahAda(galat) ? { status: "sudahAda" } : { status: "gagal", galat }),
      ),
  );
  await penulis.close();
  const hasil = await Promise.all(janji);
  const gagal = hasil.find((h) => h.status === "gagal");
  if (gagal?.status === "gagal") throw gagal.galat;
  return hasil.map((h) => (h.status === "dibuat" ? "dibuat" : "sudahAda"));
}

async function dalamKelompok<T, R>(daftar: readonly T[], ukuran: number, kerja: (x: T) => Promise<R>): Promise<R[]> {
  const hasil: R[] = [];
  for (let i = 0; i < daftar.length; i += ukuran) {
    hasil.push(...(await Promise.all(daftar.slice(i, i + ukuran).map(kerja))));
  }
  return hasil;
}

type KeputusanHapus = "dihapus" | "tertahan" | "hilang";

/**
 * Hapus satu pertemuan yatim bila kosong (kontrak 4.6): isinya kosong DAN tidak ada `meet/{id}` serta `materi`,
 * `absen`, `abstrak` dengan `pertemuanId` itu (query `limit(1)`). Pemeriksaan dan penghapusan satu transaksi supaya
 * jadwal atau data yang masuk di sela-selanya tidak ikut terhapus.
 */
async function hapusPertemuanYatim(db: Firestore, program: DocumentReference, id: string): Promise<KeputusanHapus> {
  const ref = program.collection(KOLEKSI.pertemuan).doc(id);
  return bungkusTransaksi(() =>
    db.runTransaction(async (tx): Promise<KeputusanHapus> => {
      const snap = await tx.get(ref);
      if (!snap.exists) return "hilang";
      if (!pertemuanKosong(snap.data())) return "tertahan";
      const terkait = (koleksi: string) => tx.get(program.collection(koleksi).where("pertemuanId", "==", id).limit(1));
      const [meet, materi, absen, abstrak] = await Promise.all([
        tx.get(program.collection(KOLEKSI.meet).doc(id)),
        terkait(KOLEKSI.materi),
        terkait(KOLEKSI.absen),
        terkait(KOLEKSI.abstrak),
      ]);
      if (meet.exists || !materi.empty || !absen.empty || !abstrak.empty) return "tertahan";
      tx.delete(ref);
      return "dihapus";
    }),
  );
}

/** Hapus satu slot yatim bila tidak punya tentor dan fasilitator (dinilai di dalam transaksi, berdampingan dengan `aturSlot`). */
async function hapusSlotYatim(db: Firestore, program: DocumentReference, id: string): Promise<KeputusanHapus> {
  const ref = program.collection(KOLEKSI.slot).doc(id);
  return bungkusTransaksi(() =>
    db.runTransaction(async (tx): Promise<KeputusanHapus> => {
      const snap = await tx.get(ref);
      if (!snap.exists) return "hilang";
      if (!slotKosong(snap.data())) return "tertahan";
      tx.delete(ref);
      return "dihapus";
    }),
  );
}

/** Id slot milik dokumen pertemuan: dari kolom `kelas` dan `mapel`, atau dari id bila kolom hilang. Null bila tak dikenali. */
function slotDariPertemuan(id: string, data: DocumentData): string | null {
  const urai = uraiIdPertemuan(id);
  const kelas = typeof data.kelas === "string" ? data.kelas : urai?.kelas;
  const mapel = typeof data.mapel === "string" ? data.mapel : urai?.mapel;
  return kelas !== undefined && mapel !== undefined ? idSlot(kelas, mapel) : null;
}

/**
 * Samakan dokumen `slot` dan `pertemuan` dengan `struktur` (sudah lolos `periksaStruktur`).
 * - Yang belum ada dibuat (`create`, kolom awal menurut kontrak 4.5 dan 4.6).
 * - Yang yatim (tidak ada di struktur) dihapus HANYA bila kosong; selebihnya dilaporkan di `tertahan` dan `peringatan`.
 *   Slot yatim terhapus hanya bila semua pertemuannya ikut terhapus dan tentor serta fasilitatornya kosong.
 * Tanpa `sekarangMs`, waktu dokumen baru memakai `FieldValue.serverTimestamp()`.
 */
export async function sinkronkanPertemuan(db: Firestore, programId: string, struktur: Struktur, sekarangMs?: number): Promise<HasilSinkron> {
  const program = refProgram(db, programId);
  const koleksiSlot = program.collection(KOLEKSI.slot);
  const koleksiPertemuan = program.collection(KOLEKSI.pertemuan);
  const [snapSlot, snapPertemuan] = await Promise.all([koleksiSlot.get(), koleksiPertemuan.get()]);

  const rencana = rencanaDokumen(struktur);
  const slotAda = new Set(snapSlot.docs.map((d) => d.id));
  const pertemuanAda = new Set(snapPertemuan.docs.map((d) => d.id));
  const slotRencana = new Set(rencana.slot.map((s) => s.id));
  const pertemuanRencana = new Set(rencana.pertemuan.map((p) => p.id));

  const waktu: WaktuDokumen = sekarangMs === undefined ? FieldValue.serverTimestamp() : Timestamp.fromMillis(sekarangMs);
  const slotBaru = rencana.slot.filter((s) => !slotAda.has(s.id));
  const pertemuanBaru = rencana.pertemuan.filter((p) => !pertemuanAda.has(p.id));
  const hasilBuat = await buatBanyak(db, [
    ...slotBaru.map((s) => ({ ref: koleksiSlot.doc(s.id), data: dataSlotBaru(s, waktu) })),
    ...pertemuanBaru.map((p) => ({ ref: koleksiPertemuan.doc(p.id), data: dataPertemuanBaru(p, waktu) })),
  ]);
  const dibuat = hasilBuat.slice(slotBaru.length).filter((h) => h === "dibuat").length;

  // Pertemuan yatim dulu, supaya slotnya baru dinilai setelah isinya diketahui.
  const pertemuanYatim = snapPertemuan.docs.filter((d) => !pertemuanRencana.has(d.id));
  const keputusanPertemuan = await dalamKelompok(pertemuanYatim, KELOMPOK_TRANSAKSI, (d) => hapusPertemuanYatim(db, program, d.id));
  const tertahanPertemuan = pertemuanYatim.filter((_, i) => keputusanPertemuan[i] === "tertahan");
  const dihapus = keputusanPertemuan.filter((k) => k === "dihapus").length;

  const slotDitahanPertemuan = new Set<string>();
  for (const d of tertahanPertemuan) {
    const id = slotDariPertemuan(d.id, d.data());
    if (id !== null) slotDitahanPertemuan.add(id);
  }
  const slotYatim = snapSlot.docs.filter((d) => !slotRencana.has(d.id));
  const slotKandidat = slotYatim.filter((d) => !slotDitahanPertemuan.has(d.id));
  const keputusanSlot = await dalamKelompok(slotKandidat, KELOMPOK_TRANSAKSI, (d) => hapusSlotYatim(db, program, d.id));
  const slotBerstaf = slotKandidat.filter((_, i) => keputusanSlot[i] === "tertahan").map((d) => d.id);
  const slotTertahan = [...slotYatim.filter((d) => slotDitahanPertemuan.has(d.id)).map((d) => d.id), ...slotBerstaf];

  const idTertahanPertemuan = tertahanPertemuan.map((d) => d.id).sort();
  return {
    dibuat,
    ada: rencana.pertemuan.length - dibuat,
    dihapus,
    tertahan: [...idTertahanPertemuan, ...slotTertahan.sort()],
    peringatan: batasiPeringatanTeks(peringatanTertahan(struktur, idTertahanPertemuan, slotBerstaf)),
  };
}
