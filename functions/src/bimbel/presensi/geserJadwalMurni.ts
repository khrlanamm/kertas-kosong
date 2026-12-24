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

/** "Senin, 1 Maret 2027 pukul 19.00 WIB" (WIB tetap UTC+7, tanpa zona waktu peramban atau server). */
export function teksWaktuWib(ms: number): string {
  const d = new Date(ms + WIB_MS);
  return `${HARI[d.getUTCDay()]}, ${d.getUTCDate()} ${BULAN[d.getUTCMonth()]} ${d.getUTCFullYear()} pukul ${dua(d.getUTCHours())}.${dua(d.getUTCMinutes())} WIB`;
}

/** "19.00" WIB. */
export function teksJamWib(ms: number): string {
  const d = new Date(ms + WIB_MS);
  return `${dua(d.getUTCHours())}.${dua(d.getUTCMinutes())}`;
}

/**
 * Alasan fasilitator ditampilkan sebagai teks biasa di dalam kabar Markdown: baris baru menjadi spasi dan karakter Markdown
 * (tautan, gambar, penekanan, judul, tabel, HTML) diberi garis miring terbalik supaya tidak menjadi tautan atau gambar.
 */
export function amankanMarkdown(teks: string): string {
  return teks.replace(/\s+/g, " ").replace(/[\\`*_[\]()!<>#|~{}]/g, (c) => `\\${c}`);
}

/**
 * Judul dan isi kabar otomatis untuk pertemuan yang digeser (A-134, A-136): judul "Jadwal {mapel} kelas {kelas} digeser",
 * isi menyebut pertemuan, waktu lama, waktu baru, dan alasan (alasan sudah terbaca semua akun sah di `riwayatJadwal`).
 */
export function teksKabarGeser(m: {
  namaMapel: string;
  kelas: string;
  fase: number;
  judulPertemuan: string;
  mulaiLamaMs: number;
  selesaiLamaMs: number;
  mulaiMs: number;
  selesaiMs: number;
  alasan: string;
}): { judul: string; isi: string } {
  const mapel = m.namaMapel.trim() || "Pertemuan";
  const judul = `Jadwal ${mapel} kelas ${m.kelas} digeser`.slice(0, 120);
  const nama = m.judulPertemuan.trim();
  const pertemuan = `${mapel} kelas ${m.kelas}, sesi ${m.fase}${nama ? ` (${nama})` : ""}`;
  const isi = [
    `Jadwal pertemuan ${pertemuan} dipindah.`,
    "",
    `- Semula: ${teksWaktuWib(m.mulaiLamaMs)} sampai ${teksJamWib(m.selesaiLamaMs)}`,
    `- Menjadi: **${teksWaktuWib(m.mulaiMs)} sampai ${teksJamWib(m.selesaiMs)}**`,
    "",
    `Alasan: ${amankanMarkdown(m.alasan)}`,
  ].join("\n");
  return { judul, isi };
}
