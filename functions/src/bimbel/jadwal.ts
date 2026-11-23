/**
 * Jadwal pertemuan: pemeriksaan waktu, bentrok, dan jendela waktu aksi presensi (kontrak bagian 3, 8.3, 8.5).
 *
 * Modul MURNI: jam disuntik lewat parameter `sekarangMs`. Angka diambil dari `BATAS` dan `POIN_*` di skema.ts.
 */

import {
  BATAS,
  POIN_BAWAAN,
  POIN_RENTANG,
  durasiPertemuanValid,
  idSlot,
  pertemuanDalamFase,
  type Fase,
  type PeringatanBentrok,
  type Stempel,
} from "./skema.js";

const MS_MENIT = 60_000;
const MS_HARI = 24 * 60 * MS_MENIT;

export interface WaktuPertemuan {
  mulaiMs: number | null;
  selesaiMs: number | null;
}

export interface PertemuanUntukBentrok extends WaktuPertemuan {
  id: string;
  kelas: string;
  mapel: string;
}

export interface KeadaanAbsen {
  absenDibuka: boolean;
  /** Milidetik, atau Timestamp (objek ber-`toMillis`), atau null bila belum pernah dibuka. */
  absenSampai: number | Stempel | null;
}

export interface KeputusanJendela {
  boleh: boolean;
  alasan?: string;
}

const waktuSah = (v: unknown): v is number => typeof v === "number" && Number.isSafeInteger(v) && v >= 0;

type Terjadwal<T extends WaktuPertemuan> = T & { mulaiMs: number; selesaiMs: number };

const terjadwal = <T extends WaktuPertemuan>(p: T): p is Terjadwal<T> => waktuSah(p.mulaiMs) && waktuSah(p.selesaiMs);

/**
 * Periksa jadwal satu pertemuan terhadap fasenya. Mengembalikan pesan galat atau null bila sah.
 * Urutan: waktu sah, selesai setelah mulai, di dalam rentang fase (WIB), durasi 15 menit sampai 6 jam.
 */
export function periksaWaktuPertemuan(
  fase: Pick<Fase, "nama" | "mulai" | "selesai">,
  mulaiMs: number,
  selesaiMs: number,
): string | null {
  if (!waktuSah(mulaiMs) || !waktuSah(selesaiMs)) return "Waktu tidak sah.";
  if (selesaiMs <= mulaiMs) return "Jam selesai harus setelah jam mulai.";
  if (!pertemuanDalamFase(fase, mulaiMs, selesaiMs)) return `Waktu di luar rentang ${fase.nama}.`;
  if (!durasiPertemuanValid(mulaiMs, selesaiMs)) {
    return `Durasi pertemuan harus ${BATAS.durasiPertemuanMinMenit} menit sampai ${BATAS.durasiPertemuanMaksMenit / 60} jam.`;
  }
  return null;
}

/**
 * Cari jadwal yang bertumpuk. Dua pertemuan bertumpuk bila `a.mulai < b.selesai` dan `b.mulai < a.selesai` (bersentuhan
 * di ujung tidak dihitung). Jenis `kelas`: kelas yang sama. Jenis `orang`: uid yang sama di slot berbeda (mis. fasilitator
 * satu mapel di kelas A dan B); satu entri per uid. Pertemuan tanpa jadwal diabaikan, begitu pula pasangan beride sama.
 * Tiap pasangan dilaporkan sekali dengan `ids` terurut. Hasil terurut: kelas dulu, lalu menurut ids dan uid.
 */
export function cariTumpangTindih(
  daftar: readonly PertemuanUntukBentrok[],
  orangPerSlot: Readonly<Record<string, readonly string[]>>,
): PeringatanBentrok[] {
  const berjadwal = daftar.filter((p): p is Terjadwal<PertemuanUntukBentrok> => terjadwal(p));
  const hasil: PeringatanBentrok[] = [];
  for (let i = 0; i < berjadwal.length; i++) {
    const a = berjadwal[i];
    for (let j = i + 1; j < berjadwal.length; j++) {
      const b = berjadwal[j];
      if (a.id === b.id) continue;
      if (!(a.mulaiMs < b.selesaiMs && b.mulaiMs < a.selesaiMs)) continue;
      const ids = a.id < b.id ? [a.id, b.id] : [b.id, a.id];
      if (a.kelas === b.kelas) hasil.push({ jenis: "kelas", ids });
      const slotA = idSlot(a.kelas, a.mapel);
      const slotB = idSlot(b.kelas, b.mapel);
      if (slotA === slotB) continue;
      const orangB = new Set(orangPerSlot[slotB] ?? []);
      const sama = [...new Set(orangPerSlot[slotA] ?? [])].filter((uid) => orangB.has(uid)).sort();
      for (const uid of sama) hasil.push({ jenis: "orang", ids, uid });
    }
  }
  return hasil.sort((x, y) => {
    if (x.jenis !== y.jenis) return x.jenis === "kelas" ? -1 : 1;
    const k = x.ids.join("|").localeCompare(y.ids.join("|"));
    return k !== 0 ? k : (x.uid ?? "").localeCompare(y.uid ?? "");
  });
}

/**
 * Jendela membuka absen. Pertemuan harus terjadwal (juga untuk admin). Fasilitator: dari `mulai - 60 menit` sampai
 * `selesai + 180 menit`, kedua ujung inklusif. Admin: kapan saja selama terjadwal.
 */
export function jendelaBukaAbsen(pertemuan: WaktuPertemuan, sekarangMs: number, admin: boolean): KeputusanJendela {
  if (!terjadwal(pertemuan)) return { boleh: false, alasan: "Jadwal pertemuan belum diatur admin." };
  if (admin) return { boleh: true };
  if (sekarangMs < pertemuan.mulaiMs - BATAS.bukaAbsenSebelumMenit * MS_MENIT) {
    return { boleh: false, alasan: `Absensi baru bisa dibuka ${BATAS.bukaAbsenSebelumMenit} menit sebelum kelas.` };
  }
  if (sekarangMs > pertemuan.selesaiMs + BATAS.bukaAbsenSesudahMenit * MS_MENIT) {
    return { boleh: false, alasan: "Waktu untuk membuka absensi sudah lewat." };
  }
  return { boleh: true };
}

/**
 * Jendela aksi manual (`manual`, `hapusHadir`, `bonus`). Fasilitator: tidak sebelum `mulai`, sampai
 * `selesai + abstrakHari` hari (inklusif). Admin: tanpa batas waktu. Pertemuan tanpa jadwal ditolak untuk semua.
 * `abstrakHari` di luar rentang `POIN_RENTANG.abstrakHari` (atau bukan bilangan bulat) diganti nilai bawaan.
 */
export function jendelaManual(
  pertemuan: WaktuPertemuan,
  sekarangMs: number,
  admin: boolean,
  abstrakHari: number = POIN_BAWAAN.abstrakHari,
): KeputusanJendela {
  if (!terjadwal(pertemuan)) return { boleh: false, alasan: "Jadwal pertemuan belum diatur admin." };
  if (admin) return { boleh: true };
  const [hariMin, hariMaks] = POIN_RENTANG.abstrakHari;
  const hari = Number.isInteger(abstrakHari) && abstrakHari >= hariMin && abstrakHari <= hariMaks ? abstrakHari : POIN_BAWAAN.abstrakHari;
  if (sekarangMs < pertemuan.mulaiMs) return { boleh: false, alasan: "Kehadiran baru bisa diubah setelah kelas dimulai." };
  if (sekarangMs > pertemuan.selesaiMs + hari * MS_HARI) return { boleh: false, alasan: "Batas waktu mengubah kehadiran sudah lewat." };
  return { boleh: true };
}

/** Absen sedang terbuka: `absenDibuka` dan `sekarang < absenSampai` (batas atas eksklusif). */
export function absenTerbuka(pertemuan: KeadaanAbsen, sekarangMs: number): boolean {
  if (pertemuan.absenDibuka !== true) return false;
  const sampai = pertemuan.absenSampai;
  const ms =
    typeof sampai === "number"
      ? sampai
      : typeof sampai === "object" && sampai !== null && typeof sampai.toMillis === "function"
        ? sampai.toMillis()
        : null;
  return ms !== null && sekarangMs < ms;
}
