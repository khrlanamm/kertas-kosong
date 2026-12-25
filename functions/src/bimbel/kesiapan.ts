/**
 * Kesiapan program bimbel (kontrak bagian 8.3, aksi `kesiapan`).
 *
 * Modul MURNI: pengendali mengisi `MasukanKesiapan` dari Firestore (Timestamp diubah ke milidetik), modul ini hanya
 * menghitung. Tiga gerbang:
 * - `terbit` (blokir): program belum boleh diterbitkan. Kuotanya memakai aturan yang sama dengan `periksaProgram` (A-209).
 * - `bukaPendaftaran` (peringatan): pendaftaran belum siap dibuka.
 * - `mulaiKelas` (peringatan): kelas belum siap berjalan.
 * Butir `peringatan` berisi gabungan gerbang `bukaPendaftaran` dan `mulaiKelas`, tidak pernah memblokir.
 */

import { kuotaSah, pesanKuota } from "./program/periksaProgram.js";
import { tanggalPanjang } from "./sertifikat/murni.js";
import { periksaStrukturPerBagian, rencanaPertemuan, type Struktur } from "./struktur.js";
import {
  BATAS,
  POIN_BAWAAN,
  POIN_RENTANG,
  batasBerakhirMinimalMs,
  geserTanggal,
  pertemuanDalamFase,
  type Fase,
  type JenisProgram,
  type Mapel,
  type TahapKesiapan,
} from "./skema.js";

export type LangkahKesiapan = "info" | "struktur" | "pendaftaran" | "pendaftar" | "penempatan" | "jadwal" | "poin";

export interface ButirKesiapan {
  kode: string;
  pesan: string;
  langkah: LangkahKesiapan;
}

export interface HasilKesiapan {
  /** Gerbang pertama yang masih punya butir terbuka; `mulaiKelas` bila semuanya bersih. */
  tahap: TahapKesiapan;
  blokir: ButirKesiapan[];
  peringatan: ButirKesiapan[];
}

export interface KesiapanPendaftaran {
  bukaMs: number | null;
  tutupMs: number | null;
  kuota: number | null;
}

/** Bagian program yang dibutuhkan. Pengendali memetakan dari `DokProgram`. */
export interface KesiapanProgram {
  jenis: JenisProgram;
  kelas: string[];
  mapel: Mapel[];
  fase: Fase[];
  berakhirMs: number | null;
  /** `poin.abstrakHari`; isi `POIN_BAWAAN.abstrakHari` bila program belum punya `poin`. */
  abstrakHari: number;
  pertemuanDibuat: boolean;
  peserta: KesiapanPendaftaran;
  tentor: KesiapanPendaftaran;
  fasilitator: KesiapanPendaftaran;
  panduan: { peserta: string; tentor: string; fasilitator: string };
}

export interface KesiapanSlot {
  id: string;
  /** Jumlah tentor dan fasilitator yang sudah ditempatkan di slot. */
  jumlahTentor: number;
  jumlahFasilitator: number;
}

export interface KesiapanPertemuan {
  id: string;
  fase: number;
  mulaiMs: number | null;
  selesaiMs: number | null;
  /** Ada dokumen `meet/{id}` dengan tautan terisi. */
  adaMeet: boolean;
}

export interface KesiapanJumlah {
  /** Pendaftar `menunggu` dari semua peran. */
  menunggu: number;
  diterima: number;
  ditolak: number;
  /** Peserta berstatus diterima yang `kelas`-nya masih null. */
  pesertaDiterimaTanpaKelas: number;
}

export interface MasukanKesiapan {
  program: KesiapanProgram;
  slot: KesiapanSlot[];
  pertemuan: KesiapanPertemuan[];
  jumlah: KesiapanJumlah;
  /** Jumlah jadwal yang bertabrakan (`bangunBentrok`). Tidak diisi = tidak diperiksa. */
  jumlahBentrok?: number;
  /** Program sudah berakhir (kontrak bagian 1): tautan Meet dihapus otomatis (A-219), jadi tidak dinilai. Tidak diisi = belum. */
  berakhir?: boolean;
}

/** Pendaftar `menunggu` di atas ambang ini dianggap menumpuk (kontrak tidak menyebut angka; A-12). */
export const AMBANG_PENDAFTAR_MENUNGGU = 10;

const PESAN_MAKS = 300;
const ID_DITAMPILKAN = 5;

const potong = (t: string): string => (t.length <= PESAN_MAKS ? t : `${t.slice(0, PESAN_MAKS - 3)}...`);

function butir(kode: string, pesan: string, langkah: LangkahKesiapan): ButirKesiapan {
  return { kode, pesan: potong(pesan), langkah };
}

/** "A_pu, A_ppu, B_pu dan 4 lainnya". */
function ringkasId(ids: readonly string[]): string {
  const awal = ids.slice(0, ID_DITAMPILKAN).join(", ");
  return ids.length > ID_DITAMPILKAN ? `${awal} dan ${ids.length - ID_DITAMPILKAN} lainnya` : awal;
}

const kosong = (x: unknown): boolean => !Array.isArray(x) || x.length === 0;

const terjadwal = (p: KesiapanPertemuan): boolean => p.mulaiMs !== null && p.selesaiMs !== null;

const PERAN = ["peserta", "tentor", "fasilitator"] as const;

const berhurufBesar = (t: string): string => t.charAt(0).toUpperCase() + t.slice(1);

/** Butir untuk kuota `peran` yang belum sah; null bila sah. */
const butirKuota = (p: KesiapanProgram, peran: (typeof PERAN)[number]): ButirKesiapan | null =>
  kuotaSah(p[peran].kuota) ? null : butir(`kuota${berhurufBesar(peran)}`, pesanKuota(peran), "pendaftaran");

/** Kuota yang wajib sah sebelum terbit: peserta selalu, staf bila `buka` dan `tutup`-nya terisi (sama dengan `periksaProgram`). */
const kuotaWajib = (p: KesiapanProgram, peran: (typeof PERAN)[number]): boolean =>
  peran === "peserta" || (p[peran].bukaMs !== null && p[peran].tutupMs !== null);

/** Gerbang `terbit`: butir yang memblokir penerbitan. Program non-bimbel tidak punya gerbang ini. */
export function gerbangTerbit(m: MasukanKesiapan): ButirKesiapan[] {
  const p = m.program;
  if (p.jenis !== "bimbel") return [];
  const hasil: ButirKesiapan[] = [];

  if (kosong(p.kelas)) hasil.push(butir("kelasKosong", "Belum ada kelas. Tambahkan minimal satu kelas.", "struktur"));
  if (kosong(p.mapel)) hasil.push(butir("mapelKosong", "Belum ada mapel. Tambahkan minimal satu mapel.", "struktur"));
  if (kosong(p.fase)) hasil.push(butir("faseKosong", "Belum ada fase. Tambahkan minimal satu fase.", "struktur"));

  const { galat, data } = periksaStrukturPerBagian({ kelas: p.kelas, mapel: p.mapel, fase: p.fase });
  const tambahGalat = (kode: string, daftar: string[]) => {
    if (daftar.length === 0) return;
    const sisa = daftar.length > 1 ? ` (dan ${daftar.length - 1} masalah lain)` : "";
    hasil.push(butir(kode, `${daftar[0]}${sisa}`, "struktur"));
  };
  tambahGalat("kelasTidakSah", galat.kelas);
  tambahGalat("mapelTidakSah", galat.mapel);
  tambahGalat("faseTidakSah", galat.fase);
  tambahGalat("strukturMelebihiBatas", galat.batas);

  if (p.berakhirMs === null) {
    hasil.push(butir("berakhirKosong", "Tanggal berakhir belum diisi.", "info"));
  } else if (!Number.isSafeInteger(p.berakhirMs) || p.berakhirMs < 0) {
    hasil.push(butir("berakhirTidakSah", "Tanggal berakhir tidak sah.", "info"));
  } else if (data !== null && data.fase.length > 0) {
    const terakhir = data.fase[data.fase.length - 1].selesai;
    const [hariMin, hariMaks] = POIN_RENTANG.abstrakHari;
    const abstrakHari =
      Number.isInteger(p.abstrakHari) && p.abstrakHari >= hariMin && p.abstrakHari <= hariMaks ? p.abstrakHari : POIN_BAWAAN.abstrakHari;
    if (p.berakhirMs < batasBerakhirMinimalMs(terakhir, abstrakHari)) {
      const hari = Math.max(BATAS.berakhirMinHari, abstrakHari);
      hasil.push(butir("berakhirTerlaluAwal", `Tanggal berakhir harus minimal ${tanggalPanjang(geserTanggal(terakhir, hari))}.`, "info"));
    }
  }

  if (!p.pertemuanDibuat) {
    hasil.push(butir("pertemuanBelumDibuat", "Pertemuan belum dibuat dari struktur program.", "struktur"));
  } else if (data !== null && !dokumenMenutupiRencana(data, m)) {
    // Penanda `pertemuanDibuat` hanya berarti "pernah dibuat": struktur yang bertambah sesudahnya (atau dokumen yang hilang) tidak
    // mengubahnya, jadi kesesuaian slot dan pertemuan dengan struktur sekarang dinilai di sini.
    hasil.push(butir("pertemuanTidakSinkron", "Slot atau pertemuan belum sesuai struktur. Tekan Selaraskan pertemuan di langkah Struktur.", "struktur"));
  }

  for (const peran of PERAN) {
    const kuota = kuotaWajib(p, peran) ? butirKuota(p, peran) : null;
    if (kuota !== null) hasil.push(kuota);
  }
  return hasil;
}

/**
 * Setiap pertemuan dalam rencana struktur punya dokumen pertemuan, dan slot-nya punya dokumen slot. Dokumen yang berlebih
 * (yatim, mis. kelas yang dibuang tetapi sudah berdata) tidak dihitung.
 */
function dokumenMenutupiRencana(struktur: Struktur, m: MasukanKesiapan): boolean {
  const pertemuanAda = new Set(m.pertemuan.map((x) => x.id));
  const slotAda = new Set(m.slot.map((x) => x.id));
  return rencanaPertemuan(struktur).every((r) => pertemuanAda.has(r.id) && slotAda.has(r.slotId));
}

/** Gerbang `bukaPendaftaran`: peringatan sebelum pendaftaran dibuka. Kuota yang wajib sebelum terbit ada di `gerbangTerbit`. */
export function gerbangBukaPendaftaran(m: MasukanKesiapan): ButirKesiapan[] {
  const p = m.program;
  if (p.jenis !== "bimbel") return [];
  const hasil: ButirKesiapan[] = [];
  for (const peran of PERAN) {
    const d = p[peran];
    if (d.bukaMs === null || d.tutupMs === null) {
      hasil.push(butir(`waktuDaftar${berhurufBesar(peran)}`, `Pendaftaran ${peran} belum punya tanggal buka dan tutup.`, "pendaftaran"));
    }
    if (p.panduan[peran].trim() === "") {
      hasil.push(butir(`panduan${berhurufBesar(peran)}`, `Panduan untuk ${peran} belum diisi.`, "pendaftaran"));
    }
    const kuota = kuotaWajib(p, peran) ? null : butirKuota(p, peran);
    if (kuota !== null) hasil.push(kuota);
  }
  return hasil;
}

/**
 * Id pertemuan terjadwal yang jatuh di luar tanggal fasenya, untuk semua fase (A-207): mengubah tanggal fase tidak mengubah
 * jadwal, dan `simpan` hanya memberi tahu sekali. Pertemuan yang fasenya sudah tidak ada dilewati. Struktur yang belum sah sudah
 * menjadi blokir, dan tanggalnya belum tentu bisa dihitung.
 */
function idLuarFase(m: MasukanKesiapan): string[] {
  const { data } = periksaStrukturPerBagian({ kelas: m.program.kelas, mapel: m.program.mapel, fase: m.program.fase });
  if (data === null) return [];
  const fase = new Map(data.fase.map((f) => [f.no, f]));
  return m.pertemuan
    .filter((x) => {
      const f = fase.get(x.fase);
      return f !== undefined && x.mulaiMs !== null && x.selesaiMs !== null && !pertemuanDalamFase(f, x.mulaiMs, x.selesaiMs);
    })
    .map((x) => x.id);
}

/** Gerbang `mulaiKelas`: peringatan sebelum kelas berjalan. */
export function gerbangMulaiKelas(m: MasukanKesiapan): ButirKesiapan[] {
  if (m.program.jenis !== "bimbel") return [];
  const hasil: ButirKesiapan[] = [];

  const tanpaTentor = m.slot.filter((s) => s.jumlahTentor <= 0).map((s) => s.id);
  if (tanpaTentor.length > 0) {
    hasil.push(butir("slotTanpaTentor", `${tanpaTentor.length} slot belum punya tentor: ${ringkasId(tanpaTentor)}.`, "penempatan"));
  }
  const tanpaFasilitator = m.slot.filter((s) => s.jumlahFasilitator <= 0).map((s) => s.id);
  if (tanpaFasilitator.length > 0) {
    hasil.push(
      butir("slotTanpaFasilitator", `${tanpaFasilitator.length} slot belum punya fasilitator: ${ringkasId(tanpaFasilitator)}.`, "penempatan"),
    );
  }

  const faseSatu = m.pertemuan.filter((x) => x.fase === 1);
  const belumJadwal = faseSatu.filter((x) => !terjadwal(x)).map((x) => x.id);
  if (belumJadwal.length > 0) {
    hasil.push(
      butir("pertemuanBelumBerjadwal", `${belumJadwal.length} pertemuan fase 1 belum berjadwal: ${ringkasId(belumJadwal)}.`, "jadwal"),
    );
  }
  const luarFase = idLuarFase(m);
  if (luarFase.length > 0) {
    hasil.push(
      butir(
        "pertemuanLuarFase",
        `${luarFase.length} pertemuan terjadwal di luar tanggal fasenya: ${ringkasId(luarFase)}. Atur ulang di langkah Jadwal.`,
        "jadwal",
      ),
    );
  }
  const bentrok = m.jumlahBentrok ?? 0;
  if (bentrok > 0) hasil.push(butir("jadwalBentrok", `${bentrok} jadwal bertabrakan. Periksa di langkah Jadwal.`, "jadwal"));
  const tanpaMeet = m.berakhir === true ? [] : faseSatu.filter((x) => !x.adaMeet).map((x) => x.id);
  if (tanpaMeet.length > 0) {
    hasil.push(
      butir(
        "pertemuanTanpaMeet",
        `${tanpaMeet.length} pertemuan fase 1 belum punya tautan Meet: ${ringkasId(tanpaMeet)}. Fasilitatornya memasang lewat tombol Pasang Meet di berandanya.`,
        "jadwal",
      ),
    );
  }

  if (m.jumlah.pesertaDiterimaTanpaKelas > 0) {
    hasil.push(
      butir(
        "pesertaTanpaKelas",
        `${m.jumlah.pesertaDiterimaTanpaKelas} peserta diterima belum mendapat kelas. Tekan Bagi kelas otomatis di langkah Pendaftar.`,
        "pendaftar",
      ),
    );
  }
  if (m.jumlah.menunggu > AMBANG_PENDAFTAR_MENUNGGU) {
    hasil.push(butir("pendaftarMenumpuk", `${m.jumlah.menunggu} pendaftar masih menunggu keputusan.`, "pendaftar"));
  }
  return hasil;
}

/** Hitung kesiapan program dari masukan ringkas. */
export function hitungKesiapan(m: MasukanKesiapan): HasilKesiapan {
  const blokir = gerbangTerbit(m);
  const pendaftaran = gerbangBukaPendaftaran(m);
  const kelas = gerbangMulaiKelas(m);
  const tahap: TahapKesiapan = blokir.length > 0 ? "terbit" : pendaftaran.length > 0 ? "bukaPendaftaran" : "mulaiKelas";
  return { tahap, blokir, peringatan: [...pendaftaran, ...kelas] };
}
