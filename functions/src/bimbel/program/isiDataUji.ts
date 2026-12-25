import { FieldValue, Timestamp, getFirestore, type DocumentData } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { bungkusTransaksi, wajibAdmin, wajibMasuk } from "../../akses.js";
import { bangunSkor, poinAbsen, type AbsenPoin } from "../poin.js";
import {
  KOLEKSI,
  MAPEL_BAWAAN,
  POIN_BAWAAN,
  VERSI_KEBIJAKAN,
  namaTampil,
  periksaMasukan,
  type KeluaranProgramIsiDataUji,
  type MasukanProgramIsiDataUji,
  type PengaturanPoin,
  type Peran,
  type TampilNama,
} from "../skema.js";
import { AWALAN_UID_UJI } from "../skor.js";
import { muatProgram, wajibBimbel, wajibBisaDiubah } from "./umum.js";

// ---------------------------------------------------------------------------------------------
// Data contoh untuk program uji (kontrak bagian 8.3 `isiDataUji`).
//
// Semua data PALSU: nama rekaan, email `@contoh.id`, nomor HP `0811xxxxxxxx`. Akun Auth TIDAK dibuat dan foto TIDAK dibuat
// (`fotoPath` hanya mengikuti pola). Id dokumen deterministik (`uji-{pid}-{n}`) dan semua nilai acak berbenih dari uid, jadi
// pemanggilan ulang tidak menggandakan dan hasilnya bisa diulang.
//
// CATATAN skor uji: skor palsu ditulis LANGSUNG dengan `uji: true` dan TIDAK punya dokumen `absen` pendukung (`hadir`,
// `lintas`, `bonus`, `abstrak` hanyalah angka yang konsisten dengan rumus `poin`). `hitungUlangSkor` membangun skor dari `absen`,
// jadi ia MELEWATI skor ber-`uji: true` milik uid di sini, juga sesudah admin mencoba koreksi, hadir manual, abstrak, atau hadiah
// pada peserta contoh (`susunDokumenSkor`, A-216).
// ---------------------------------------------------------------------------------------------

/** Jumlah bawaan bila `jumlah` tidak dikirim. */
export const JUMLAH_BAWAAN_UJI = 40;

/** Banyaknya pendaftar per transaksi: 3 dokumen per orang, jauh di bawah batas 500 penulisan. */
export const POTONGAN_UJI = 100;

/**
 * Pola peran berulang tiap 10 nomor: 7 peserta, 2 tentor, 1 fasilitator (70% peserta). Peran hanya bergantung pada nomor,
 * bukan pada `jumlah`, jadi memperbesar `jumlah` pada panggilan berikutnya hanya menambah nomor di belakang.
 */
export const POLA_PERAN_UJI: readonly Peran[] = [
  "peserta",
  "peserta",
  "tentor",
  "peserta",
  "fasilitator",
  "peserta",
  "peserta",
  "tentor",
  "peserta",
  "peserta",
];

export interface BatasStafUji {
  tentorMaks: number;
  fasilitatorMaks: number;
}

export interface ItemUji {
  /** Nomor 1..jumlah. */
  n: number;
  uid: string;
  peran: Peran;
  /** Nomor urut dalam perannya (1, 2, 3, ...). */
  urut: number;
}

/** Uid data contoh. Akun Auth dengan uid ini tidak ada. */
export function uidUji(programId: string, n: number): string {
  return `${AWALAN_UID_UJI}${programId}-${n}`;
}

function bilanganPositif(v: unknown): number {
  return typeof v === "number" && Number.isInteger(v) && v > 0 ? v : Number.POSITIVE_INFINITY;
}

/**
 * Batas staf menurut struktur program: satu tentor per slot (kelas x mapel) dan satu fasilitator per mapel (rencana awal
 * 14 tentor dan 7 fasilitator), tidak melebihi kuota staf bila ada. Struktur kosong berarti tanpa staf.
 */
export function batasStafUji(program: DocumentData): BatasStafUji {
  const kelas = Array.isArray(program.kelas) ? program.kelas.length : 0;
  const mapel = Array.isArray(program.mapel) ? program.mapel.length : 0;
  const pendaftaran = (program.pendaftaran ?? {}) as { tentor?: { kuota?: unknown }; fasilitator?: { kuota?: unknown } };
  return {
    tentorMaks: Math.min(kelas * mapel, bilanganPositif(pendaftaran.tentor?.kuota)),
    fasilitatorMaks: Math.min(mapel, bilanganPositif(pendaftaran.fasilitator?.kuota)),
  };
}

/**
 * Rencana peran untuk nomor 1..`jumlah`. Kandidat tentor atau fasilitator di luar batas struktur menjadi peserta ("sisanya
 * peserta"). Hasil `rencanaPeranUji(p, m)` selalu awalan dari `rencanaPeranUji(p, n)` untuk m < n.
 */
export function rencanaPeranUji(programId: string, jumlah: number, batas: BatasStafUji): ItemUji[] {
  const hasil: ItemUji[] = [];
  const urut: Record<Peran, number> = { peserta: 0, tentor: 0, fasilitator: 0 };
  for (let n = 1; n <= jumlah; n++) {
    const kandidat = POLA_PERAN_UJI[(n - 1) % POLA_PERAN_UJI.length] as Peran;
    let peran: Peran = "peserta";
    if (kandidat === "tentor" && urut.tentor < batas.tentorMaks) peran = "tentor";
    if (kandidat === "fasilitator" && urut.fasilitator < batas.fasilitatorMaks) peran = "fasilitator";
    urut[peran] += 1;
    hasil.push({ n, uid: uidUji(programId, n), peran, urut: urut[peran] });
  }
  return hasil;
}

// --- pembangkit acak berbenih ---

/** Hash FNV-1a 32-bit dari teks (benih dari uid). */
export function hashBenih(teks: string): number {
  let h = 0x811c9dc5;
  for (let i = 0; i < teks.length; i++) {
    h ^= teks.charCodeAt(i);
    h = Math.imul(h, 0x01000193) >>> 0;
  }
  return h >>> 0;
}

/** Pembangkit acak deterministik (mulberry32): mengembalikan fungsi yang menghasilkan bilangan di [0, 1). */
export function acakBerbenih(benih: number): () => number {
  let a = benih >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/** Bilangan bulat acak di [min, maks] (inklusif). */
export function bulatAcak(acak: () => number, min: number, maks: number): number {
  return min + Math.floor(acak() * (maks - min + 1));
}

// --- bahan data palsu ---

const NAMA_DEPAN = [
  "Adi", "Bima", "Citra", "Dewi", "Eka", "Fajar", "Gita", "Hana", "Indra", "Joko",
  "Kirana", "Lintang", "Maya", "Naufal", "Octa", "Putri", "Raka", "Sari", "Tegar", "Wulan",
];
const NAMA_BELAKANG = [
  "Pratama", "Santoso", "Lestari", "Wijaya", "Kusuma", "Permata", "Saputra", "Hidayat", "Maharani", "Nugroho",
  "Purnama", "Rahayu", "Setiawan", "Utami", "Wibowo", "Anggraini", "Firmansyah", "Gunawan", "Handayani", "Kurniawan",
];
const SEKOLAH = ["SMAN 1 Contoh", "SMAN 2 Contoh", "SMA Harapan Contoh", "SMAS Nusantara Contoh", "MAN 1 Contoh"];
const KOTA = ["Gresik", "Surabaya", "Lamongan", "Sidoarjo", "Malang"];
const KAMPUS = ["Universitas Contoh", "Institut Teknologi Contoh", "Universitas Negeri Contoh"];
const JURUSAN = ["Teknik Informatika", "Pendidikan Matematika", "Kedokteran", "Akuntansi", "Sastra Inggris"];
const KELAS_SMA = ["X", "XI", "XII"] as const;
const MOTIVASI =
  "Saya ingin belajar lebih terarah untuk menghadapi UTBK dan masuk ke program studi impian. " +
  "Saya siap mengikuti seluruh sesi dengan disiplin dan aktif bertanya kepada tentor.";
const PENGALAMAN = "Pernah mengajar privat dan membimbing kelompok belajar teman sekelas.";

const pilih = <T>(daftar: readonly T[], i: number): T => daftar[((i % daftar.length) + daftar.length) % daftar.length] as T;

/** Nama lengkap palsu untuk nomor `n`. */
export function namaUji(n: number): string {
  return `${pilih(NAMA_DEPAN, n * 7)} ${pilih(NAMA_BELAKANG, n * 11 + Math.floor(n / 20))}`;
}

/** Nomor HP palsu `0811` + 8 digit (lolos pola `^08\d{7,12}$`). */
export function noHpUji(n: number): string {
  return `0811${String(n).padStart(8, "0")}`;
}

// --- konteks dan pembangun dokumen ---

/** Semua yang dibutuhkan pembangun dokumen. `waktuServer` dan `waktu` disuntik supaya modul ini bisa diuji tanpa Firestore. */
export interface KonteksUji {
  programId: string;
  kelas: string[];
  mapelId: string[];
  tampilNama: TampilNama;
  poin: PengaturanPoin;
  /** Jumlah pertemuan yang bisa dihadiri satu peserta (mapel x fase). */
  hadirMaks: number;
  /** Uid admin pemanggil (pemutus pendaftar). */
  olehUid: string;
  /** Nilai untuk `dibuat`/`diperbarui` (di produksi `FieldValue.serverTimestamp()`). */
  waktuServer: unknown;
  /** Nilai untuk waktu tertentu seperti `setuju.pada` (di produksi `Timestamp` dari jam server). */
  waktu: unknown;
}

/** Bangun konteks dari dokumen program. */
export function konteksUji(program: DocumentData, programId: string, olehUid: string, waktuServer: unknown, waktu: unknown): KonteksUji {
  const kelas = Array.isArray(program.kelas) ? program.kelas.filter((k): k is string => typeof k === "string") : [];
  const mapelId = Array.isArray(program.mapel)
    ? program.mapel.map((m: { id?: unknown }) => m?.id).filter((id: unknown): id is string => typeof id === "string")
    : [];
  const fase = Array.isArray(program.fase) ? program.fase.length : 0;
  const poin: PengaturanPoin = { ...POIN_BAWAAN };
  if (typeof program.poin === "object" && program.poin !== null) {
    for (const k of Object.keys(POIN_BAWAAN) as (keyof PengaturanPoin)[]) {
      const v = (program.poin as Record<string, unknown>)[k];
      if (typeof v === "number" && Number.isFinite(v)) poin[k] = v;
    }
  }
  return {
    programId,
    kelas,
    mapelId,
    tampilNama: program.tampilNama === "lengkap" ? "lengkap" : "singkat",
    poin,
    hadirMaks: mapelId.length * fase,
    olehUid,
    waktuServer,
    waktu,
  };
}

/** Kelas peserta bergantian menurut nomor urut pesertanya; null bila program belum punya kelas atau bukan peserta. */
function kelasUji(k: KonteksUji, item: ItemUji): string | null {
  if (item.peran !== "peserta" || k.kelas.length === 0) return null;
  return k.kelas[(item.urut - 1) % k.kelas.length] as string;
}

function tanggalLahirUji(n: number): string {
  const tahun = 2006 + (n % 2);
  const bulan = 1 + ((n * 5) % 12);
  const hari = 1 + ((n * 7) % 28);
  return `${tahun}-${String(bulan).padStart(2, "0")}-${String(hari).padStart(2, "0")}`;
}

/** Salinan profil palsu yang sama untuk semua peran (bentuk `salinProfil`, A-163). */
function dasarUji(n: number): DocumentData {
  return {
    nama: namaUji(n),
    noHp: noHpUji(n),
    instagram: `contoh.uji${n}`,
    jenisKelamin: n % 2 === 0 ? "perempuan" : "lakiLaki",
    tanggalLahir: tanggalLahirUji(n),
    provinsi: "Jawa Timur",
    kota: pilih(KOTA, n),
    alamat: `Jalan Contoh No. ${n}, Kecamatan Contoh`,
    kodePos: "61161",
  };
}

function dataPesertaUji(k: KonteksUji, item: ItemUji): DocumentData {
  const { n } = item;
  return {
    ...dasarUji(n),
    jenjang: "sma",
    sekolah: pilih(SEKOLAH, n),
    kelas: pilih(KELAS_SMA, n),
    minat: [{ kampus: pilih(KAMPUS, n), jurusan: pilih(JURUSAN, n * 3) }],
    isian: { motivasi: { teks: MOTIVASI } },
    setuju: { data: true, rekaman: true, kontrak: true, versi: VERSI_KEBIJAKAN, pada: k.waktu },
  };
}

function dataStafUji(k: KonteksUji, item: ItemUji): DocumentData {
  const { n } = item;
  const mapel = k.mapelId.length > 0 ? k.mapelId : [(MAPEL_BAWAAN[0] as { id: string }).id];
  const pilihanMapel = [pilih(mapel, item.urut - 1)];
  if (mapel.length > 1 && item.urut % 2 === 0) pilihanMapel.push(pilih(mapel, item.urut));
  return {
    ...dasarUji(n),
    jenjang: "s1",
    kampus: pilih(KAMPUS, n),
    fakultas: "Fakultas Contoh",
    jurusan: pilih(JURUSAN, n * 3),
    angkatan: String(2021 + (n % 5)),
    pilihanMapel,
    pengalaman: PENGALAMAN,
    kesanggupan: true,
    setuju: { data: true, rekaman: true, tampilTim: n % 4 !== 0, versi: VERSI_KEBIJAKAN, pada: k.waktu },
  };
}

/** Dokumen `program/{pid}/pendaftar/{uid}`: diterima, lengkap menurut `periksaBentukDokumen('pendaftar')`, tanpa foto sungguhan. */
export function bangunPendaftarUji(k: KonteksUji, item: ItemUji): DocumentData {
  return {
    uid: item.uid,
    email: `${item.uid}@contoh.id`,
    programId: k.programId,
    jenis: "bimbel",
    peran: item.peran,
    data: item.peran === "peserta" ? dataPesertaUji(k, item) : dataStafUji(k, item),
    fotoPath: `foto/${k.programId}/${item.uid}/formal`,
    status: "diterima",
    kelas: kelasUji(k, item),
    dibuat: k.waktuServer,
    diperbarui: k.waktuServer,
    diputuskanOleh: k.olehUid,
    diputuskanPada: k.waktu,
  };
}

/** Dokumen `keanggotaan/{uid}`: diterima; staf tanpa kelas dan tanpa `mapel` (mapel diturunkan dari slot lewat `aturSlot`). */
export function bangunKeanggotaanUji(k: KonteksUji, item: ItemUji): DocumentData {
  return {
    uid: item.uid,
    programId: k.programId,
    peran: item.peran,
    status: "diterima",
    kelas: kelasUji(k, item),
    mapel: [],
    nama: namaUji(item.n),
    dibuat: k.waktuServer,
    diperbarui: k.waktuServer,
  };
}

/**
 * Dokumen `program/{pid}/skor/{uid}` untuk peserta (null untuk staf). Angka konsisten menurut kontrak 4.10: dibangun dari
 * absen rekaan lewat `bangunSkor` (poin = Σ poinDasar + bonus + abstrak + hadiah + koreksi; `hadir` dan `lintas` menghitung kejadian).
 * Tidak ada dokumen `absen` yang dibuat. Bertanda `uji: true`.
 */
export function bangunSkorUji(k: KonteksUji, item: ItemUji): DocumentData | null {
  if (item.peran !== "peserta") return null;
  const acak = acakBerbenih(hashBenih(item.uid));
  const hadir = bulatAcak(acak, 0, k.hadirMaks);
  const absen: AbsenPoin[] = [];
  for (let i = 0; i < hadir; i++) {
    // Lintas kelas hanya bermakna bila ada kelas lain; `acak()` tetap dipanggil agar deret acak peserta tidak bergeser.
    const lintas = acak() < 0.15 && k.kelas.length > 1;
    absen.push({ lintas, poinDasar: poinAbsen(lintas, k.poin), poinBonus: bulatAcak(acak, 0, k.poin.bonusMaks) });
  }
  // Abstrak menggantikan kehadiran di pertemuan yang tidak dihadiri (kontrak 8.7), jadi jumlahnya dibatasi oleh sisa pertemuan.
  const abstrakDiterima = Array.from({ length: bulatAcak(acak, 0, Math.min(3, k.hadirMaks - hadir)) }, () => k.poin.abstrak);
  const skor = bangunSkor({ absen, koreksi: [], abstrakDiterima });
  return {
    uid: item.uid,
    nama: namaTampil(namaUji(item.n), k.tampilNama),
    kelas: kelasUji(k, item),
    poin: skor.poin,
    hadir: skor.hadir,
    lintas: skor.lintas,
    bonus: skor.bonus,
    abstrak: skor.abstrak,
    hadiah: skor.hadiah,
    koreksi: skor.koreksi,
    uji: true,
    diperbarui: k.waktuServer,
  };
}

/** Program harus `uji`, bimbel, dan masih bisa diubah. Urutan galat mengikuti kontrak. */
export function periksaProgramUji(program: DocumentData): void {
  if (program.uji !== true) throw new HttpsError("failed-precondition", "Hanya program uji yang boleh diisi data contoh.");
  wajibBimbel(program);
  wajibBisaDiubah(program);
}

/**
 * Admin: isi program uji dengan data contoh (kontrak bagian 8.3): pendaftar palsu campuran peran (kira-kira 70% peserta),
 * keanggotaan, dan skor palsu peserta, lalu menaikkan penghitung `jumlahPendaftar`, `jumlahTentor`, `jumlahFasilitator`.
 * Idempoten: nomor yang sudah ada dilewati. Keluaran `{dibuat}` = jumlah pendaftar yang baru dibuat pada panggilan ini.
 * Tiap potongan 100 orang satu transaksi, jadi dokumen dan penghitung selalu serasi walau panggilan terputus.
 */
export async function isiDataUji(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  await wajibAdmin(uid);
  const galat = periksaMasukan("kelolaProgram", req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0] as string);

  const masukan = req.data as MasukanProgramIsiDataUji;
  const db = getFirestore();
  const { ref, data: program } = await muatProgram(db, masukan.programId);
  periksaProgramUji(program);

  const jumlah = masukan.jumlah ?? JUMLAH_BAWAAN_UJI;
  const konteks = konteksUji(program, ref.id, uid, FieldValue.serverTimestamp(), Timestamp.fromMillis(Date.now()));
  const rencana = rencanaPeranUji(ref.id, jumlah, batasStafUji(program));

  let dibuat = 0;
  for (let i = 0; i < rencana.length; i += POTONGAN_UJI) {
    const potongan = rencana.slice(i, i + POTONGAN_UJI);
    const baru = await bungkusTransaksi(() =>
      db.runTransaction(async (tx) => {
        const snapProgram = await tx.get(ref);
        if (!snapProgram.exists) throw new HttpsError("not-found", "Program tidak ditemukan.");
        periksaProgramUji(snapProgram.data() ?? {});

        const refPendaftar = potongan.map((item) => ref.collection(KOLEKSI.pendaftar).doc(item.uid));
        const sudahAda = await tx.getAll(...refPendaftar);
        const hitung: Record<Peran, number> = { peserta: 0, tentor: 0, fasilitator: 0 };
        potongan.forEach((item, j) => {
          if (sudahAda[j]?.exists) return;
          tx.create(refPendaftar[j]!, bangunPendaftarUji(konteks, item));
          tx.set(db.collection(KOLEKSI.keanggotaan).doc(item.uid), bangunKeanggotaanUji(konteks, item));
          const skor = bangunSkorUji(konteks, item);
          if (skor !== null) tx.set(ref.collection(KOLEKSI.skor).doc(item.uid), skor);
          hitung[item.peran] += 1;
        });

        const naik: Record<string, FieldValue> = {};
        if (hitung.peserta > 0) naik.jumlahPendaftar = FieldValue.increment(hitung.peserta);
        if (hitung.tentor > 0) naik.jumlahTentor = FieldValue.increment(hitung.tentor);
        if (hitung.fasilitator > 0) naik.jumlahFasilitator = FieldValue.increment(hitung.fasilitator);
        if (Object.keys(naik).length > 0) tx.update(ref, naik);
        return hitung.peserta + hitung.tentor + hitung.fasilitator;
      }),
    );
    dibuat += baru;
  }

  const hasil: KeluaranProgramIsiDataUji = { dibuat };
  return hasil;
}
