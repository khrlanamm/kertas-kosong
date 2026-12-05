/**
 * Aksi admin sertifikat di `kelolaKabar` (kontrak bagian 8.13, A-149 sampai A-155): `sertifikatCalon`, `sertifikatSiapkan`,
 * `sertifikatUbah`, `sertifikatTautan`, `sertifikatCabut`, dan `sertifikatDaftar`. Setiap aksi memanggil `wajibAdmin` lebih
 * dulu (lewat `gerbangAdmin`), lalu memeriksa masukan.
 *
 * Data: `sertifikat/{kode}` (pribadi), `verifikasi/{kode}` (publik, tanpa uid), `berkasSertifikat/{kode}` (tautan berkas,
 * hanya server). Ketiganya ditulis bersama di dalam transaksi; `verifikasi` selalu ditulis ulang utuh dari data sertifikat.
 */
import { randomBytes } from "node:crypto";
import { FieldValue, type DocumentData, type DocumentReference, type Firestore, type Transaction } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { gerbangAdmin, muatProgramKabar } from "../kabar/admin.js";
import { msDari } from "../kabar/murni.js";
import { jalankanTransaksi } from "../kaskadeUid.js";
import { namaLengkap } from "../pendaftar/umum.js";
import { refProgram } from "../program/umum.js";
import {
  BATAS,
  ENUM,
  KOLEKSI,
  type AlasanLewatSertifikat,
  type JenisProgram,
  type KeluaranSertifikatCabut,
  type KeluaranSertifikatCalon,
  type KeluaranSertifikatDaftar,
  type KeluaranSertifikatSiapkan,
  type KeluaranSertifikatTautan,
  type KeluaranSertifikatUbah,
  type MasukanSertifikatCabut,
  type MasukanSertifikatProgram,
  type MasukanSertifikatSiapkan,
  type MasukanSertifikatTautan,
  type MasukanSertifikatUbah,
  type Peran,
  type SertifikatAdmin,
  type StatusSertifikat,
} from "../skema.js";
import {
  BYTE_KODE,
  GALAT_NOMOR_DIPAKAI,
  GALAT_PROGRAM_DRAF,
  GALAT_SERTIFIKAT_TIDAK_ADA,
  GALAT_UBAH_DICABUT,
  buatKode,
  daftarCalon,
  dataVerifikasi,
  judulUntukSertifikat,
  periodeProgram,
  rencanaSiapkan,
  type SertifikatAda,
} from "./murni.js";

/** Butir per transaksi `sertifikatTautan` (dua tulisan per butir). */
const TAUTAN_PER_TRANSAKSI = 100;
/** Percobaan membuat kode baru bila bertabrakan dengan kode yang ada (praktis tidak pernah terjadi: 60 bit). */
const PERCOBAAN_KODE = 5;

export const refSertifikat = (db: Firestore, kode: string) => db.collection(KOLEKSI.sertifikat).doc(kode);
export const refVerifikasi = (db: Firestore, kode: string) => db.collection(KOLEKSI.verifikasi).doc(kode);
export const refBerkasSertifikat = (db: Firestore, kode: string) => db.collection(KOLEKSI.berkasSertifikat).doc(kode);

/** Sertifikat satu program (ringkas; urutan bebas). */
function kueriSertifikatProgram(db: Firestore, programId: string) {
  return db.collection(KOLEKSI.sertifikat).where("programId", "==", programId);
}

function ringkas(d: { id: string; get(k: string): unknown }): SertifikatAda {
  return { kode: d.id, uid: String(d.get("uid") ?? ""), nomor: String(d.get("nomor") ?? ""), status: String(d.get("status") ?? "") };
}

const jenisDari = (program: DocumentData): JenisProgram => (program.jenis === "seminar" ? "seminar" : "bimbel");

// ---------------------------------------------------------------------------------------------
// sertifikatCalon
// ---------------------------------------------------------------------------------------------

/**
 * `sertifikatCalon {programId}`: pendaftar diterima (semua peran) dengan jumlah hadir dan kode sertifikat aktifnya.
 * Bimbel: `hadir` peserta dari `skor.hadir`. Seminar: layak hanya yang sudah hadir.
 */
export async function sertifikatCalon(req: CallableRequest): Promise<unknown> {
  const { db, m } = await gerbangAdmin<MasukanSertifikatProgram>(req);
  const program = await muatProgramKabar(db, m.programId);
  const jenis = jenisDari(program);
  const maks = 3 * BATAS.kuotaMaks;
  const ref = refProgram(db, m.programId);
  const [diterima, skor, ada] = await Promise.all([
    ref.collection(KOLEKSI.pendaftar).where("status", "==", "diterima").limit(maks + 1).get(),
    jenis === "bimbel" ? ref.collection(KOLEKSI.skor).select("hadir").limit(maks).get() : null,
    kueriSertifikatProgram(db, m.programId).select("uid", "nomor", "status").get(),
  ]);
  const hadir = new Map<string, number>();
  for (const d of skor?.docs ?? []) {
    const n: unknown = d.get("hadir");
    hadir.set(d.id, typeof n === "number" && Number.isInteger(n) && n >= 0 ? n : 0);
  }
  const pendaftar = diterima.docs.slice(0, maks).map((d) => ({ uid: d.id, data: d.data(), nama: namaLengkap(d.data(), "") }));
  const keluaran: KeluaranSertifikatCalon = {
    jenis,
    terpotong: diterima.size > maks,
    calon: daftarCalon(jenis, pendaftar, hadir, ada.docs.map(ringkas)),
  };
  return keluaran;
}

// ---------------------------------------------------------------------------------------------
// sertifikatSiapkan
// ---------------------------------------------------------------------------------------------

/** Kode baru yang belum dipakai (dibaca di dalam transaksi; diulang untuk yang bertabrakan). */
async function kodeBaru(db: Firestore, tx: Transaction, jumlah: number): Promise<string[]> {
  const kode = Array.from({ length: jumlah }, () => buatKode(randomBytes(BYTE_KODE)));
  for (let percobaan = 0; percobaan < PERCOBAAN_KODE; percobaan += 1) {
    const tabrakan = new Set<number>();
    const terlihat = new Set<string>();
    kode.forEach((k, i) => {
      if (terlihat.has(k)) tabrakan.add(i);
      terlihat.add(k);
    });
    const unik = [...terlihat];
    if (unik.length > 0) {
      const snap = await tx.getAll(...unik.map((k) => refSertifikat(db, k)));
      const ada = new Set(snap.filter((s) => s.exists).map((s) => s.id));
      kode.forEach((k, i) => {
        if (ada.has(k)) tabrakan.add(i);
      });
    }
    if (tabrakan.size === 0) return kode;
    for (const i of tabrakan) kode[i] = buatKode(randomBytes(BYTE_KODE));
  }
  throw new HttpsError("aborted", "Server sedang sibuk. Coba lagi.");
}

/**
 * `sertifikatSiapkan {programId, terbit, daftar[]}`: buat sertifikat untuk tiap butir yang memenuhi syarat dalam SATU
 * transaksi (program, pendaftaran, dan sertifikat program dibaca ulang di dalamnya). Butir yang tidak memenuhi syarat
 * dilewati dengan alasannya. Program draf ditolak; program selesai boleh.
 */
export async function sertifikatSiapkan(req: CallableRequest): Promise<unknown> {
  const { db, m } = await gerbangAdmin<MasukanSertifikatSiapkan>(req);
  await muatProgramKabar(db, m.programId);
  const refProg = refProgram(db, m.programId);

  const keluaran = await jalankanTransaksi(db, async (tx): Promise<KeluaranSertifikatSiapkan> => {
    const snapProgram = await tx.get(refProg);
    if (!snapProgram.exists) throw new HttpsError("not-found", "Program tidak ditemukan.");
    const program = snapProgram.data() ?? {};
    if (program.status === "dihapus") throw new HttpsError("failed-precondition", "Program sedang dihapus.");
    if (program.status === "draf") throw new HttpsError("failed-precondition", GALAT_PROGRAM_DRAF);
    const jenis = jenisDari(program);

    const snapPendaftar = await tx.getAll(...m.daftar.map((b) => refProg.collection(KOLEKSI.pendaftar).doc(b.uid)));
    const pendaftar = new Map<string, Record<string, unknown> | undefined>(snapPendaftar.map((s) => [s.id, s.exists ? s.data() : undefined]));
    const ada = (await tx.get(kueriSertifikatProgram(db, m.programId))).docs.map(ringkas);

    const rencana = rencanaSiapkan(jenis, m.daftar, pendaftar, ada);
    const kode = await kodeBaru(db, tx, rencana.buat.length);
    const dasar = { programId: m.programId, judulProgram: judulUntukSertifikat(program.judul), periode: periodeProgram(program), terbit: m.terbit };
    const dibuat: KeluaranSertifikatSiapkan["sertifikat"] = [];
    rencana.buat.forEach((b, i) => {
      const k = kode[i] as string;
      const data = {
        uid: b.uid,
        ...dasar,
        peran: b.peran,
        kelas: b.kelas,
        nama: b.nama,
        nomor: b.nomor,
        peranLabel: b.peranLabel,
        keterangan: b.keterangan,
        status: "aktif" as StatusSertifikat,
        alasanCabut: null,
        dicabutPada: null,
        adaBerkas: false,
        syaratTerpenuhi: null,
      };
      tx.create(refSertifikat(db, k), { ...data, dibuat: FieldValue.serverTimestamp(), diperbarui: FieldValue.serverTimestamp() });
      tx.create(refVerifikasi(db, k), dataVerifikasi(data));
      dibuat.push({ uid: b.uid, kode: k, nomor: b.nomor });
    });
    return { dibuat: dibuat.length, sertifikat: dibuat, dilewati: rencana.dilewati };
  });
  return keluaran;
}

// ---------------------------------------------------------------------------------------------
// sertifikatUbah, sertifikatCabut
// ---------------------------------------------------------------------------------------------

async function bacaSertifikat(tx: Transaction, ref: DocumentReference): Promise<DocumentData> {
  const snap = await tx.get(ref);
  if (!snap.exists) throw new HttpsError("not-found", GALAT_SERTIFIKAT_TIDAK_ADA);
  return snap.data() ?? {};
}

/**
 * `sertifikatUbah {kode, nomor, nama, peranLabel, keterangan, terbit}`: ubah isian sertifikat aktif (nomor tetap unik di
 * programnya) dan tulis ulang `verifikasi`. Sertifikat yang dicabut tidak bisa diubah. Tanpa perubahan: `{diubah: false}`.
 */
export async function sertifikatUbah(req: CallableRequest): Promise<unknown> {
  const { db, m } = await gerbangAdmin<MasukanSertifikatUbah>(req);
  const ref = refSertifikat(db, m.kode);
  return jalankanTransaksi(db, async (tx): Promise<KeluaranSertifikatUbah> => {
    const lama = await bacaSertifikat(tx, ref);
    if (lama.status !== "aktif") throw new HttpsError("failed-precondition", GALAT_UBAH_DICABUT);
    const isi = { nomor: m.nomor, nama: m.nama, peranLabel: m.peranLabel, keterangan: m.keterangan, terbit: m.terbit };
    if (Object.entries(isi).every(([k, v]) => lama[k] === v)) return { diubah: false };
    if (m.nomor !== lama.nomor && typeof lama.programId === "string") {
      const lain = await tx.get(kueriSertifikatProgram(db, lama.programId).select("nomor"));
      if (lain.docs.some((d) => d.id !== m.kode && d.get("nomor") === m.nomor)) throw new HttpsError("already-exists", GALAT_NOMOR_DIPAKAI);
    }
    tx.update(ref, { ...isi, diperbarui: FieldValue.serverTimestamp() });
    tx.set(refVerifikasi(db, m.kode), dataVerifikasi({ ...lama, ...isi }));
    return { diubah: true };
  });
}

/**
 * `sertifikatCabut {kode, alasan}`: status `dicabut` dengan alasan (hanya di sertifikat; halaman verifikasi hanya
 * menampilkan "Dicabut" dan tanggalnya). Idempoten: sertifikat yang sudah dicabut tidak ditulis ulang.
 */
export async function sertifikatCabut(req: CallableRequest): Promise<unknown> {
  const { db, m } = await gerbangAdmin<MasukanSertifikatCabut>(req);
  const ref = refSertifikat(db, m.kode);
  return jalankanTransaksi(db, async (tx): Promise<KeluaranSertifikatCabut> => {
    const lama = await bacaSertifikat(tx, ref);
    if (lama.status === "dicabut") return { status: "dicabut" };
    const ubah = { status: "dicabut" as StatusSertifikat, alasanCabut: m.alasan, dicabutPada: FieldValue.serverTimestamp() };
    tx.update(ref, { ...ubah, diperbarui: FieldValue.serverTimestamp() });
    tx.set(refVerifikasi(db, m.kode), dataVerifikasi({ ...lama, ...ubah }));
    return { status: "dicabut" };
  });
}

// ---------------------------------------------------------------------------------------------
// sertifikatTautan
// ---------------------------------------------------------------------------------------------

/**
 * `sertifikatTautan {daftar[{kode, url}]}`: simpan (atau hapus, bila `url` null) tautan berkas sertifikat di
 * `berkasSertifikat/{kode}` dan cerminnya `adaBerkas`. Per transaksi paling banyak 100 butir; butir yang kodenya tidak ada
 * (`tidakAda`) atau sertifikatnya dicabut (`dicabut`) dilewati. Bila galat di tengah, butir sebelumnya sudah tersimpan dan
 * panggilan ulang aman (idempoten).
 */
export async function sertifikatTautan(req: CallableRequest): Promise<unknown> {
  const { db, m } = await gerbangAdmin<MasukanSertifikatTautan>(req);
  const keluaran: KeluaranSertifikatTautan = { disimpan: 0, dilewati: [] };
  for (let i = 0; i < m.daftar.length; i += TAUTAN_PER_TRANSAKSI) {
    const potong = m.daftar.slice(i, i + TAUTAN_PER_TRANSAKSI);
    const hasil = await jalankanTransaksi(db, async (tx) => {
      const snap = await tx.getAll(...potong.map((b) => refSertifikat(db, b.kode)));
      let disimpan = 0;
      const dilewati: { kode: string; alasan: AlasanLewatSertifikat }[] = [];
      potong.forEach((b, j) => {
        const s = snap[j];
        if (s === undefined || !s.exists) return void dilewati.push({ kode: b.kode, alasan: "tidakAda" });
        if (s.get("status") !== "aktif") return void dilewati.push({ kode: b.kode, alasan: "dicabut" });
        const berkas = refBerkasSertifikat(db, b.kode);
        if (b.url === null) tx.delete(berkas);
        else tx.set(berkas, { url: b.url, diperbarui: FieldValue.serverTimestamp() });
        tx.update(s.ref, { adaBerkas: b.url !== null, diperbarui: FieldValue.serverTimestamp() });
        disimpan += 1;
      });
      return { disimpan, dilewati };
    });
    keluaran.disimpan += hasil.disimpan;
    keluaran.dilewati.push(...hasil.dilewati);
  }
  return keluaran;
}

// ---------------------------------------------------------------------------------------------
// sertifikatDaftar
// ---------------------------------------------------------------------------------------------

const peranAtau = (v: unknown): Peran => ((ENUM.peran as readonly string[]).includes(v as string) ? (v as Peran) : "peserta");
const teksAtau = (v: unknown): string => (typeof v === "string" ? v : "");

/** `sertifikatDaftar {programId}`: semua sertifikat program (paling banyak 1000), termasuk tautan berkasnya, urut nomor. */
export async function sertifikatDaftar(req: CallableRequest): Promise<unknown> {
  const { db, m } = await gerbangAdmin<MasukanSertifikatProgram>(req);
  const batas = BATAS.limitSertifikatProgram;
  const snap = await kueriSertifikatProgram(db, m.programId).limit(batas + 1).get();
  const dok = snap.docs.slice(0, batas);
  const url = new Map<string, string>();
  const berBerkas = dok.filter((d) => d.get("adaBerkas") === true).map((d) => refBerkasSertifikat(db, d.id));
  for (let i = 0; i < berBerkas.length; i += 100) {
    for (const s of await db.getAll(...berBerkas.slice(i, i + 100))) {
      const u: unknown = s.get("url");
      if (s.exists && typeof u === "string") url.set(s.id, u);
    }
  }
  const sertifikat: SertifikatAdmin[] = dok.map((d) => {
    const x = d.data();
    const peran = peranAtau(x.peran);
    return {
      kode: d.id,
      uid: teksAtau(x.uid),
      nama: teksAtau(x.nama),
      nomor: teksAtau(x.nomor),
      peran,
      kelas: peran === "peserta" && typeof x.kelas === "string" ? x.kelas : null,
      peranLabel: teksAtau(x.peranLabel),
      keterangan: teksAtau(x.keterangan),
      periode: teksAtau(x.periode),
      terbit: teksAtau(x.terbit),
      status: x.status === "dicabut" ? "dicabut" : "aktif",
      alasanCabut: typeof x.alasanCabut === "string" ? x.alasanCabut : null,
      dicabutMs: msDari(x.dicabutPada),
      url: url.get(d.id) ?? null,
      syaratTerpenuhi: msDari(x.syaratTerpenuhi) !== null,
      dibuatMs: msDari(x.dibuat) ?? 0,
    };
  });
  sertifikat.sort((a, b) => a.nomor.localeCompare(b.nomor, "id", { numeric: true }) || (a.kode < b.kode ? -1 : 1));
  const keluaran: KeluaranSertifikatDaftar = { terpotong: snap.size > batas, sertifikat };
  return keluaran;
}
