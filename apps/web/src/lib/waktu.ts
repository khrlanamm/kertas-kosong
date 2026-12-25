/**
 * Blok yang hanya tampil pada rentang waktu tertentu.
 *
 * Pakai di komponen: `<div {...saat({ mulai, sampai })}>`. Keadaan awal dihitung saat build, lalu `scripts/waktu.ts`
 * menghitung ulang di browser. Di berkas Markdown, tulis atributnya langsung: `<div data-tampil-sampai="2027-01-16T00:00:00+07:00">`.
 */
export interface Rentang {
  /** Tampil sejak waktu ini (ISO dengan zona waktu). */
  mulai?: string;
  /** Tampil sampai sebelum waktu ini. */
  sampai?: string;
}

export function sedangTampil({ mulai, sampai }: Rentang, kini: number): boolean {
  return (!mulai || kini >= Date.parse(mulai)) && (!sampai || kini < Date.parse(sampai));
}

export const saat = (rentang: Rentang) => ({
  "data-tampil-mulai": rentang.mulai,
  "data-tampil-sampai": rentang.sampai,
  hidden: !sedangTampil(rentang, Date.now()),
});

const SEHARI = 24 * 60 * 60 * 1000;

export type StatusKegiatan = "akan" | "hariIni" | "berlangsung" | "selesai";

export function statusKegiatan(mulai: number, akhir: number, kini: number): StatusKegiatan {
  if (kini < mulai) return "akan";
  if (kini >= akhir) return "selesai";
  return akhir - mulai <= SEHARI ? "hariIni" : "berlangsung";
}

/** Label dan warna tiap status. */
export const labelStatus: Record<StatusKegiatan, readonly [label: string, kelas: string]> = {
  akan: ["Akan datang", "bg-stabilo/70 text-amber-950"],
  hariIni: ["Hari ini", "bg-emerald-100 text-emerald-800"],
  berlangsung: ["Berlangsung", "bg-emerald-100 text-emerald-800"],
  selesai: ["Selesai", "bg-slate-100 text-slate-600"],
};

export interface WaktuKegiatan {
  mulai: number;
  akhir: number;
}

/** Yang belum selesai lebih dulu, dari yang paling dekat. Sesudahnya yang sudah selesai, dari yang terbaru. */
export function bandingkanKegiatan(a: WaktuKegiatan, b: WaktuKegiatan, kini: number): number {
  const aSelesai = kini >= a.akhir;
  const bSelesai = kini >= b.akhir;
  if (aSelesai !== bSelesai) return aSelesai ? 1 : -1;
  return aSelesai ? b.mulai - a.mulai : a.mulai - b.mulai;
}
