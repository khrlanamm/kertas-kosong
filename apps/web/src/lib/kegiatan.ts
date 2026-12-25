import { getCollection, type CollectionEntry } from "astro:content";
import { bandingkanKegiatan } from "./waktu";

export type Kegiatan = CollectionEntry<"kegiatan">;

export const labelJenis: Record<Kegiatan["data"]["jenis"], string> = {
  seminar: "Seminar",
  tryout: "Tryout",
  bimbel: "Bimbel",
  berbagi: "Ayo Berbagi",
  lainnya: "Kegiatan",
};

/**
 * Semua kegiatan yang boleh tampil. Yang belum selesai lebih dulu, dari yang paling dekat, lalu yang sudah selesai, dari yang
 * terbaru. Urutan ini dihitung ulang di browser oleh scripts/waktu.ts. Draft hanya muncul saat `npm run dev`.
 */
export async function getKegiatan(): Promise<Kegiatan[]> {
  const semua = await getCollection("kegiatan", ({ data }) => import.meta.env.DEV || !data.draft);
  const kini = Date.now();
  const waktu = (k: Kegiatan) => {
    const { mulai, akhir } = rentangKegiatan(k);
    return { mulai: mulai.getTime(), akhir: akhir.getTime() };
  };
  return semua.sort((a, b) => bandingkanKegiatan(waktu(a), waktu(b), kini));
}

const HARI = 24 * 60 * 60 * 1000;
const WIB = 7 * 60 * 60 * 1000;

/**
 * Tanggal di frontmatter (YYYY-MM-DD) terbaca sebagai pukul 00.00 UTC.
 * Mulai = pukul 00.00 WIB di tanggal mulai; akhir = pukul 24.00 WIB di tanggal selesai.
 */
export function rentangKegiatan({ data }: Kegiatan): { mulai: Date; akhir: Date } {
  const mulai = new Date(data.tanggal.getTime() - WIB);
  const akhir = new Date((data.tanggalSelesai ?? data.tanggal).getTime() + HARI - WIB);
  return { mulai, akhir };
}

const formatPanjang = new Intl.DateTimeFormat("id-ID", { timeZone: "UTC", dateStyle: "full" });
const formatSedang = new Intl.DateTimeFormat("id-ID", { timeZone: "UTC", dateStyle: "long" });
const formatTanpaTahun = new Intl.DateTimeFormat("id-ID", { timeZone: "UTC", day: "numeric", month: "long" });

/** Contoh: "24 Januari 2026" atau "2 Maret - 12 April 2026". */
export function formatTanggal({ data }: Kegiatan): string {
  const { tanggal, tanggalSelesai } = data;
  if (!tanggalSelesai) return formatSedang.format(tanggal);
  const awal =
    tanggal.getUTCFullYear() === tanggalSelesai.getUTCFullYear()
      ? formatTanpaTahun.format(tanggal)
      : formatSedang.format(tanggal);
  return `${awal} - ${formatSedang.format(tanggalSelesai)}`;
}

/** Contoh: "Sabtu, 24 Januari 2026, 08.00-12.00 WIB". */
export function formatWaktuLengkap(kegiatan: Kegiatan): string {
  const { tanggal, tanggalSelesai, waktu } = kegiatan.data;
  const hari = tanggalSelesai ? formatTanggal(kegiatan) : formatPanjang.format(tanggal);
  return waktu ? `${hari}, ${waktu}` : hari;
}

/** Tautan "Simpan ke Google Kalender" untuk kegiatan satu hari. Memakai jam dari `waktu` ("08.00-12.00 WIB"), atau sehari penuh. */
export function tautanKalender({ data }: Kegiatan, alamat: string): string {
  const { judul, tanggal, waktu, lokasi, ringkasan } = data;
  const hari = tanggal.toISOString().slice(0, 10).replaceAll("-", "");
  const jam = waktu?.match(/^(\d{2})\.(\d{2})-(\d{2})\.(\d{2}) WIB$/);
  const besok = new Date(tanggal.getTime() + HARI).toISOString().slice(0, 10).replaceAll("-", "");
  const dates = jam ? `${hari}T${jam[1]}${jam[2]}00/${hari}T${jam[3]}${jam[4]}00` : `${hari}/${besok}`;
  const isi = new URLSearchParams({ action: "TEMPLATE", text: judul, dates, ctz: "Asia/Jakarta", location: lokasi, details: `${ringkasan}\n\n${alamat}` });
  return `https://calendar.google.com/calendar/render?${isi}`;
}
