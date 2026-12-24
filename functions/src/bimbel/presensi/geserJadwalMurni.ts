/**
 * Bagian MURNI `kelolaPresensi.geserJadwal` (kontrak 3, 4.6, 8.6, A-122): pemeriksaan alasan, keputusan geser, dan susunan
 * riwayat. Tanpa Firestore dan tanpa jam global (jam disuntik lewat `sekarangMs`), supaya setiap cabang teruji unit.
 */
import { periksaWaktuPertemuan } from "../jadwal.js";
import { BATAS, bukanTautanRapat, type EntriRiwayatJadwal, type Fase, type OlehPeran, type PeringatanBentrok } from "../skema.js";

/** Pesan galat `geserJadwal` (kontrak 8.6). */
export const GALAT_GESER = {
  alasanPendek: `Alasan minimal ${BATAS.geserAlasanMin} karakter.`,
  alasanTautanRapat: "Alasan tidak boleh memuat tautan rapat.",
  belumTerjadwal: "Jadwal pertemuan belum diatur panitia.",
  sama: "Jadwal baru sama dengan jadwal sekarang.",
  sudahDibuka: "Absen pertemuan ini sudah pernah dibuka. Hubungi panitia.",
  sudahAdaAbsen: "Pertemuan ini sudah punya absen. Hubungi panitia.",
  lampau: "Jadwal baru harus setelah sekarang.",
  riwayatPenuh: `Jadwal pertemuan ini sudah digeser ${BATAS.riwayatJadwalMaks} kali. Hubungi panitia.`,
} as const;

/** Galat skema pada `alasan` (`masukan.alasan: panjang harus 5..200`), yang diganti pesan kontrak bila terlalu pendek. */
export const POLA_GALAT_ALASAN = /^masukan\.alasan: panjang harus/;

/**
 * Alasan dipangkas di tepi lalu diperiksa: minimal `geserAlasanMin` karakter dan tanpa tautan rapat (pertemuan terbaca semua
 * akun sah, jadi tautan Meet tidak boleh ikut tersimpan di sini; sama dengan `catatan`). Batas atas sudah diperiksa skema pada
 * teks mentah. Mengembalikan alasan yang sudah dipangkas, atau pesan galat.
 */
export function periksaAlasan(mentah: string): { alasan: string } | { galat: string } {
  const alasan = mentah.trim();
  if (alasan.length < BATAS.geserAlasanMin) return { galat: GALAT_GESER.alasanPendek };
  if (!bukanTautanRapat(alasan)) return { galat: GALAT_GESER.alasanTautanRapat };
  return { alasan };
}

/** Keadaan pertemuan yang relevan untuk geser, sudah dinormalkan dari dokumen. */
export interface PertemuanGeser {
  mulaiMs: number | null;
  selesaiMs: number | null;
  absenDibuka: boolean;
  bukaKe: number;
  /** Panjang `riwayatJadwal` sekarang (0 bila tidak ada). */
  jumlahRiwayat: number;
}

export interface MasukanPutuskanGeser {
  admin: boolean;
  fase: Pick<Fase, "nama" | "mulai" | "selesai">;
  pertemuan: PertemuanGeser;
  /** Ada dokumen `absen` untuk pertemuan ini (query `limit 1`). */
  adaAbsen: boolean;
  mulaiMs: number;
  selesaiMs: number;
  sekarangMs: number;
}

export type KeputusanGeser =
  | { jenis: "tolak"; kode: "invalid-argument" | "failed-precondition"; pesan: string }
  | {
      jenis: "geser";
      /** Entri riwayat tertua yang dibuang supaya panjangnya tetap <= `riwayatJadwalMaks` (hanya admin). */
      buang: number;
      /** Peringatan untuk admin: pertemuan sudah punya absen atau absennya pernah dibuka. Selalu false untuk fasilitator. */
      sudahAdaAbsen: boolean;
    };

const tolak = (kode: "invalid-argument" | "failed-precondition", pesan: string): KeputusanGeser => ({ jenis: "tolak", kode, pesan });

/**
 * Putuskan geser satu pertemuan. Urutan:
 * 1. Waktu baru sah terhadap fase (`periksaWaktuPertemuan`: selesai setelah mulai, di dalam rentang fase, 15 menit..6 jam).
 * 2. Pertemuan sudah terjadwal dan waktu baru berbeda dari waktu sekarang (semua pelaku: geser bukan mengisi jadwal kosong).
 * 3. Fasilitator saja: absen belum pernah dibuka (`bukaKe == 0` dan tidak terbuka), belum ada `absen`, mulai baru setelah
 *    sekarang, dan riwayat kurang dari `riwayatJadwalMaks`.
 * Admin tidak kena butir 3: absen yang sudah ada atau pernah dibuka menjadi peringatan `sudahAdaAbsen`, dan riwayat yang
 * penuh membuang entri tertua.
 */
export function putuskanGeser(m: MasukanPutuskanGeser): KeputusanGeser {
  const galatWaktu = periksaWaktuPertemuan(m.fase, m.mulaiMs, m.selesaiMs);
  if (galatWaktu !== null) return tolak("invalid-argument", galatWaktu);
  const p = m.pertemuan;
  if (p.mulaiMs === null || p.selesaiMs === null) return tolak("failed-precondition", GALAT_GESER.belumTerjadwal);
  if (p.mulaiMs === m.mulaiMs && p.selesaiMs === m.selesaiMs) return tolak("failed-precondition", GALAT_GESER.sama);
  const pernahDibuka = p.bukaKe > 0 || p.absenDibuka;
  const maks = BATAS.riwayatJadwalMaks;
  if (m.admin) {
    return { jenis: "geser", buang: Math.max(0, p.jumlahRiwayat - (maks - 1)), sudahAdaAbsen: pernahDibuka || m.adaAbsen };
  }
  if (pernahDibuka) return tolak("failed-precondition", GALAT_GESER.sudahDibuka);
  if (m.adaAbsen) return tolak("failed-precondition", GALAT_GESER.sudahAdaAbsen);
  if (m.mulaiMs <= m.sekarangMs) return tolak("failed-precondition", GALAT_GESER.lampau);
  if (p.jumlahRiwayat >= maks) return tolak("failed-precondition", GALAT_GESER.riwayatPenuh);
  return { jenis: "geser", buang: 0, sudahAdaAbsen: false };
}

/** Riwayat baru: `lama` (larik dari dokumen; selain larik dianggap kosong) tanpa `buang` entri tertua, ditambah `entri`. */
export function susunRiwayat<W>(lama: unknown, buang: number, entri: EntriRiwayatJadwal<W>): unknown[] {
  const daftar: unknown[] = Array.isArray(lama) ? lama : [];
  return [...daftar.slice(Math.max(0, buang)), entri];
}

/** Entri riwayat dengan pembuat waktu `w` (Timestamp di Firestore; angka di tes). */
export function entriRiwayat<W>(
  w: (ms: number) => W,
  m: { mulaiLamaMs: number; selesaiLamaMs: number; mulaiMs: number; selesaiMs: number; alasan: string; olehPeran: OlehPeran; sekarangMs: number },
): EntriRiwayatJadwal<W> {
  return {
    mulaiLama: w(m.mulaiLamaMs),
    selesaiLama: w(m.selesaiLamaMs),
    mulaiBaru: w(m.mulaiMs),
    selesaiBaru: w(m.selesaiMs),
    alasan: m.alasan,
    olehPeran: m.olehPeran,
    pada: w(m.sekarangMs),
  };
}

/** Bentrok yang melibatkan pertemuan [pertemuanId] saja (peringatan `geserJadwal` tidak memuat bentrok pertemuan lain). */
export function bentrokPertemuan(semua: readonly PeringatanBentrok[], pertemuanId: string): PeringatanBentrok[] {
  return semua.filter((b) => b.ids.includes(pertemuanId));
}

const HARI = ["Minggu", "Senin", "Selasa", "Rabu", "Kamis", "Jumat", "Sabtu"] as const;
const BULAN = ["Januari", "Februari", "Maret", "April", "Mei", "Juni", "Juli", "Agustus", "September", "Oktober", "November", "Desember"] as const;
const WIB_MS = 7 * 60 * 60 * 1000;
const dua = (n: number) => String(n).padStart(2, "0");

const jamWib = (d: Date): string => `${dua(d.getUTCHours())}.${dua(d.getUTCMinutes())}`;
/** "Senin, 1 Maret 2027, 19.00" dari tanggal yang komponen UTC-nya sudah jam WIB. */
const waktuWib = (d: Date): string => `${HARI[d.getUTCDay()]}, ${d.getUTCDate()} ${BULAN[d.getUTCMonth()]} ${d.getUTCFullYear()}, ${jamWib(d)}`;

/**
 * Rentang waktu dengan satu "WIB" di akhir, sama dengan `formatRentang` di portal (util/waktu.dart): "Senin, 1 Maret 2027, 19.00
 * sampai 21.00 WIB". Bila berakhir di hari lain, tanggal akhirnya ikut ditulis. WIB tetap UTC+7, tanpa zona waktu server.
 */
export function teksRentangWib(mulaiMs: number, selesaiMs: number): string {
  const a = new Date(mulaiMs + WIB_MS);
  const b = new Date(selesaiMs + WIB_MS);
  const sehari = a.toISOString().slice(0, 10) === b.toISOString().slice(0, 10);
  return `${waktuWib(a)} sampai ${sehari ? jamWib(b) : waktuWib(b)} WIB`;
}

/**
 * Alasan fasilitator ditampilkan sebagai teks biasa di dalam kabar Markdown: baris baru menjadi spasi dan karakter Markdown
 * (tautan, gambar, penekanan, judul, tabel, HTML, rumus) diberi garis miring terbalik supaya tidak menjadi tautan atau gambar.
 * ( ) dan [ tidak diberi garis miring terbalik: \( dan \[ berarti rumus di portal. Tautan tetap mati karena ] diberi.
 */
export function amankanMarkdown(teks: string): string {
  return teks.replace(/\s+/g, " ").replace(/[\\`*_\]!<>#|~{}$]/g, (c) => `\\${c}`);
}

/** Jam lama dan jam baru satu pertemuan. Null keduanya (lama atau baru) = tanpa jadwal. */
export interface PerubahanJam {
  mulaiLamaMs: number | null;
  selesaiLamaMs: number | null;
  mulaiMs: number | null;
  selesaiMs: number | null;
}

/**
 * Perlukah kelasnya dikabari (A-207): jamnya berubah, dan jam lama atau jam barunya belum selesai. Bila keduanya sudah lewat,
 * admin hanya membetulkan catatan.
 */
export function perluKabarJadwal(m: PerubahanJam & { sekarangMs: number }): boolean {
  if (m.mulaiMs === m.mulaiLamaMs && m.selesaiMs === m.selesaiLamaMs) return false;
  return [m.selesaiLamaMs, m.selesaiMs].some((selesai) => selesai !== null && selesai > m.sekarangMs);
}

/** Masukan [teksKabarGeser]; nama-nama pertemuan dari `namaPertemuan` (program/sinkron.ts). */
export interface MasukanTeksKabarGeser extends PerubahanJam {
  namaMapel: string;
  singkatanMapel: string;
  kelas: string;
  namaFase: string;
  judulPertemuan: string;
  /** Judul pertemuan bawaan; judul yang sama dengan ini tidak disebut lagi di isi. */
  judulBawaan: string;
  /** Null: jamnya diubah admin lewat Simpan biasa (`aturJadwal`), tanpa alasan. */
  alasan: string | null;
}

/** "Jadwal {singkatan} {nama fase} Kelas {k} {akhiran}". Bila lebih dari batas judul kabar, yang dipotong nama fasenya. */
function judulKabar(m: MasukanTeksKabarGeser, akhiran: string): string {
  const depan = `Jadwal ${m.singkatanMapel.trim() || "Pertemuan"} `;
  const belakang = ` Kelas ${m.kelas} ${akhiran}`;
  const fase = m.namaFase.trim();
  const ruang = BATAS.kabarJudulMaks - depan.length - belakang.length;
  return `${depan}${fase.length <= ruang ? fase : `${fase.slice(0, ruang - 3).trimEnd()}...`}${belakang}`;
}

/**
 * Judul dan isi kabar otomatis untuk pertemuan yang digeser (A-134, A-136, A-207). Judulnya menyebut pertemuan seperti di jadwal
 * dan waktu barunya, jadi fase dan tanggalnya sudah terbaca di lonceng. Isinya menyebut pertemuan, waktu lama, waktu baru, dan
 * alasan (alasan sudah terbaca semua akun sah di `riwayatJadwal`). Jadwal yang dikosongkan dikabarkan "menunggu waktu baru".
 */
export function teksKabarGeser(m: MasukanTeksKabarGeser): { judul: string; isi: string } {
  const fase = m.namaFase.trim();
  const semula = m.mulaiLamaMs === null || m.selesaiLamaMs === null ? null : teksRentangWib(m.mulaiLamaMs, m.selesaiLamaMs);
  if (m.mulaiMs === null || m.selesaiMs === null) {
    return {
      judul: judulKabar(m, "menunggu waktu baru"),
      isi: `Pertemuan ${m.namaMapel.trim()} kelas ${m.kelas}, ${fase} tidak jadi${semula === null ? "" : ` pada ${semula}`}. Waktu barunya belum ditentukan.`,
    };
  }
  const judul = m.judulPertemuan.trim();
  const khusus = judul === "" || judul === m.judulBawaan ? "" : ` Judul pertemuan: ${amankanMarkdown(judul)}.`;
  const isi = [
    `Jadwal ${m.namaMapel.trim() || "Pertemuan"} kelas ${m.kelas}, ${fase} dipindah.${khusus}`,
    "",
    ...(semula === null ? [] : [`- Semula: ${semula}`]),
    `- Menjadi: **${teksRentangWib(m.mulaiMs, m.selesaiMs)}**`,
    ...(m.alasan === null ? [] : ["", `Alasan: ${amankanMarkdown(m.alasan)}`]),
  ].join("\n");
  return { judul: judulKabar(m, `digeser ke ${waktuWib(new Date(m.mulaiMs + WIB_MS))} WIB`), isi };
}
