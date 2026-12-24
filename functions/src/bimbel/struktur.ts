/**
 * Struktur program bimbel: kelas, mapel, dan fase (kontrak bagian 3, 4.6, 8.3).
 *
 * Modul MURNI: tanpa Firebase dan tanpa jam global. Angka dan pembantu diimpor dari `skema.ts`; hasil
 * `periksaStruktur` harus selaras dengan `periksaBentukDokumen('program', ...)` untuk kolom `kelas`, `mapel`, dan `fase`.
 */

import {
  BATAS,
  awalHariWibMs,
  geserTanggal,
  idKelasValid,
  idMapelValid,
  idPertemuan,
  idSlot,
  tanggalWibValid,
  type Fase,
  type Mapel,
} from "./skema.js";

const NAMA_MAPEL_MAKS = BATAS.mapelNamaMaks;
const SINGKATAN_MAPEL_MAKS = BATAS.mapelSingkatanMaks;
const NAMA_FASE_MAKS = BATAS.faseNamaMaks;

export interface Struktur {
  kelas: string[];
  mapel: Mapel[];
  fase: Fase[];
}

/** Masukan mentah (mis. dari klien): bentuknya diperiksa, bukan dipercaya. */
export interface MasukanStruktur {
  kelas: unknown;
  mapel: unknown;
  fase: unknown;
}

export type HasilPeriksaStruktur = { ok: true; data: Struktur } | { ok: false; galat: string[] };

/** Galat dikelompokkan per bagian supaya kesiapan bisa menunjuk langkah yang tepat. */
export interface GalatStrukturPerBagian {
  kelas: string[];
  mapel: string[];
  fase: string[];
  batas: string[];
}

export interface RencanaPertemuan {
  id: string;
  slotId: string;
  kelas: string;
  mapel: string;
  fase: number;
}

export interface HasilPerubahanStruktur {
  ok: boolean;
  /** Pesan galat; hanya ada bila `ok` false. Pesan pertama cocok dipakai langsung sebagai pesan HttpsError. */
  galat?: string[];
  /** Id pertemuan yang harus dibuat. Kosong bila `ok` false. */
  tambah: string[];
  /** Id pertemuan kosong yang aman dihapus. Kosong bila `ok` false. */
  hapus: string[];
  /** Id pertemuan yang ingin dihapus tetapi sudah punya data. Tidak kosong hanya bila `ok` false. */
  tertahan: string[];
}

const adalahObjek = (v: unknown): v is Record<string, unknown> => typeof v === "object" && v !== null && !Array.isArray(v);

function periksaKunci(obj: Record<string, unknown>, dikenal: readonly string[], awalan: string, g: string[]) {
  for (const k of Object.keys(obj)) {
    if (!dikenal.includes(k)) g.push(`${awalan}: kolom ${k} tidak dikenal.`);
  }
}

function urai(masukan: MasukanStruktur): { galat: GalatStrukturPerBagian; data: Struktur | null } {
  const galat: GalatStrukturPerBagian = { kelas: [], mapel: [], fase: [], batas: [] };
  const kelas: string[] = [];
  const mapel: Mapel[] = [];
  const fase: Fase[] = [];

  // --- kelas ---
  if (!Array.isArray(masukan.kelas)) {
    galat.kelas.push("Daftar kelas harus berupa larik.");
  } else {
    if (masukan.kelas.length > BATAS.kelasMaks) {
      galat.kelas.push(`Kelas maksimal ${BATAS.kelasMaks}, sekarang ${masukan.kelas.length}.`);
    }
    const terlihat = new Set<string>();
    const dobel = new Set<string>();
    masukan.kelas.forEach((k, i) => {
      if (!idKelasValid(k)) {
        galat.kelas.push(
          `Kelas ke-${i + 1} tidak sah: id kelas terdiri dari 1 sampai ${BATAS.idKelasMaks} huruf atau angka, tanpa spasi dan tanpa garis bawah.`,
        );
        return;
      }
      if (terlihat.has(k)) dobel.add(k);
      terlihat.add(k);
      kelas.push(k);
    });
    for (const k of dobel) galat.kelas.push(`Kelas ${k} muncul lebih dari sekali.`);
  }

  // --- mapel ---
  if (!Array.isArray(masukan.mapel)) {
    galat.mapel.push("Daftar mapel harus berupa larik.");
  } else {
    if (masukan.mapel.length > BATAS.mapelMaks) {
      galat.mapel.push(`Mapel maksimal ${BATAS.mapelMaks}, sekarang ${masukan.mapel.length}.`);
    }
    const terlihat = new Set<string>();
    const dobel = new Set<string>();
    masukan.mapel.forEach((m, i) => {
      const n = i + 1;
      if (!adalahObjek(m)) {
        galat.mapel.push(`Mapel ke-${n} harus berupa objek.`);
        return;
      }
      const sebelum = galat.mapel.length;
      periksaKunci(m, ["id", "nama", "singkatan"], `Mapel ke-${n}`, galat.mapel);
      if (!idMapelValid(m.id)) {
        galat.mapel.push(
          `Mapel ke-${n}: id tidak sah, harus 1 sampai ${BATAS.idMapelMaks} huruf kecil atau angka, tanpa spasi dan tanpa garis bawah.`,
        );
      } else if (terlihat.has(m.id)) dobel.add(m.id);
      else terlihat.add(m.id);
      if (typeof m.nama !== "string" || m.nama.length < 1 || m.nama.length > NAMA_MAPEL_MAKS) {
        galat.mapel.push(`Mapel ke-${n}: nama harus 1 sampai ${NAMA_MAPEL_MAKS} karakter.`);
      }
      if (typeof m.singkatan !== "string" || m.singkatan.length < 1 || m.singkatan.length > SINGKATAN_MAPEL_MAKS) {
        galat.mapel.push(`Mapel ke-${n}: singkatan harus 1 sampai ${SINGKATAN_MAPEL_MAKS} karakter.`);
      }
      if (galat.mapel.length === sebelum) {
        mapel.push({ id: m.id as string, nama: m.nama as string, singkatan: m.singkatan as string });
      }
    });
    for (const id of dobel) galat.mapel.push(`Mapel ${id} muncul lebih dari sekali.`);
  }

  // --- fase ---
  if (!Array.isArray(masukan.fase)) {
    galat.fase.push("Daftar fase harus berupa larik.");
  } else {
    if (masukan.fase.length > BATAS.faseMaks) {
      galat.fase.push(`Fase maksimal ${BATAS.faseMaks}, sekarang ${masukan.fase.length}.`);
    }
    let selesaiSebelumnya: string | null = null;
    masukan.fase.forEach((f, i) => {
      const n = i + 1;
      if (!adalahObjek(f)) {
        galat.fase.push(`Fase ke-${n} harus berupa objek.`);
        selesaiSebelumnya = null;
        return;
      }
      const sebelum = galat.fase.length;
      periksaKunci(f, ["no", "nama", "mulai", "selesai"], `Fase ke-${n}`, galat.fase);
      if (f.no !== n) galat.fase.push(`Fase ke-${n}: nomor harus ${n} (nomor fase berurutan dari 1).`);
      if (typeof f.nama !== "string" || f.nama.length < 1 || f.nama.length > NAMA_FASE_MAKS) {
        galat.fase.push(`Fase ke-${n}: nama harus 1 sampai ${NAMA_FASE_MAKS} karakter.`);
      }
      const mulaiSah = tanggalWibValid(f.mulai);
      const selesaiSah = tanggalWibValid(f.selesai);
      if (!mulaiSah) galat.fase.push(`Fase ke-${n}: tanggal mulai tidak sah (format YYYY-MM-DD dan harus ada di kalender).`);
      if (!selesaiSah) galat.fase.push(`Fase ke-${n}: tanggal selesai tidak sah (format YYYY-MM-DD dan harus ada di kalender).`);
      if (mulaiSah && selesaiSah) {
        if ((f.mulai as string) > (f.selesai as string)) {
          galat.fase.push(`Fase ke-${n}: tanggal mulai tidak boleh setelah tanggal selesai.`);
        }
        if (selesaiSebelumnya !== null && (f.mulai as string) <= selesaiSebelumnya) {
          galat.fase.push(
            `Fase ke-${n} tumpang tindih dengan fase ke-${n - 1}: tanggal mulai harus setelah ${selesaiSebelumnya}.`,
          );
        }
      }
      selesaiSebelumnya = selesaiSah ? (f.selesai as string) : null;
      if (galat.fase.length === sebelum) {
        fase.push({ no: f.no as number, nama: f.nama as string, mulai: f.mulai as string, selesai: f.selesai as string });
      }
    });
  }

  // --- batas gabungan ---
  if (Array.isArray(masukan.kelas) && Array.isArray(masukan.mapel) && Array.isArray(masukan.fase)) {
    const k = masukan.kelas.length;
    const m = masukan.mapel.length;
    const f = masukan.fase.length;
    if (k * m * f > BATAS.pertemuanProgramMaks) {
      galat.batas.push(
        `Kelas x mapel x fase menghasilkan ${k * m * f} pertemuan; maksimal ${BATAS.pertemuanProgramMaks}. Kurangi kelas, mapel, atau fase.`,
      );
    }
    if (k * m > BATAS.slotProgramMaks) {
      galat.batas.push(`Kelas x mapel menghasilkan ${k * m} slot; maksimal ${BATAS.slotProgramMaks}.`);
    }
  }

  const semua = galat.kelas.length + galat.mapel.length + galat.fase.length + galat.batas.length;
  return { galat, data: semua === 0 ? { kelas, mapel, fase } : null };
}

/** Sama dengan `periksaStruktur` tetapi galat dikelompokkan per bagian. `data` null bila ada galat. */
export function periksaStrukturPerBagian(masukan: MasukanStruktur): { galat: GalatStrukturPerBagian; data: Struktur | null } {
  return urai(masukan);
}

/**
 * Periksa struktur program: kelas unik dan sah, mapel unik, fase berurutan dari 1 tanpa tumpang tindih, serta batas
 * jumlah (kontrak 1.2: kelas <= 4, mapel <= 10, fase <= 12, pertemuan <= 100, slot <= 40). Daftar kosong dibolehkan
 * (draf); `kesiapan` yang menolaknya sebelum terbit. `data` adalah salinan bersih yang hanya memuat kolom dikenal.
 */
export function periksaStruktur(masukan: MasukanStruktur): HasilPeriksaStruktur {
  const { galat, data } = urai(masukan);
  if (data !== null) return { ok: true, data };
  return { ok: false, galat: [...galat.kelas, ...galat.mapel, ...galat.fase, ...galat.batas] };
}

/** Rencana pertemuan terurut kelas x mapel x fase (urutan larik masukan). 2 kelas x 7 mapel x 3 fase = 42. */
export function rencanaPertemuan(struktur: Struktur): RencanaPertemuan[] {
  const hasil: RencanaPertemuan[] = [];
  for (const kelas of struktur.kelas) {
    for (const mapel of struktur.mapel) {
      for (const fase of struktur.fase) {
        hasil.push({
          id: idPertemuan(kelas, mapel.id, fase.no),
          slotId: idSlot(kelas, mapel.id),
          kelas,
          mapel: mapel.id,
          fase: fase.no,
        });
      }
    }
  }
  return hasil;
}

/**
 * Rentang waktu sah sebuah fase dalam WIB. Pertemuan sah bila `mulaiMs >= dariMs` dan `selesaiMs <= sampaiMs`
 * (persis `pertemuanDalamFase` di skema.ts): `sampaiMs` = 00:00 WIB sehari setelah tanggal selesai, inklusif.
 */
export function rentangFaseMs(fase: Pick<Fase, "mulai" | "selesai">): { dariMs: number; sampaiMs: number } {
  return { dariMs: awalHariWibMs(fase.mulai), sampaiMs: awalHariWibMs(geserTanggal(fase.selesai, 1)) };
}

/**
 * Nomor terkecil yang terlibat bila ada fase yang pindah nomor antara struktur lama dan baru, atau null. Fase dikenali dari
 * nama dan kedua tanggalnya (memundurkan semua fase sepekan bukan pindah nomor karena namanya tetap di tempat). Dokumen
 * pertemuan, materi, dan absen menempel pada NOMOR fase, jadi menghapus atau menyisipkan fase sebelum fase terakhir membuat isi
 * fase sesudahnya menjadi milik fase lain. Jumlah fase tidak dijadikan syarat: hapus lalu tambah menjaga jumlahnya.
 */
export function faseBergeserDari(lama: readonly Fase[], baru: readonly Fase[]): number | null {
  let dari: number | null = null;
  for (const l of lama) {
    for (const b of baru) {
      if (l.no === b.no || l.nama !== b.nama || l.mulai !== b.mulai || l.selesai !== b.selesai) continue;
      dari = Math.min(dari ?? l.no, l.no, b.no);
    }
  }
  return dari;
}

/**
 * Bandingkan struktur lama dan baru (keduanya sudah lolos `periksaStruktur`). Penambahan selalu boleh. Penghapusan
 * kelas, mapel, atau fase hanya bila SEMUA pertemuan yang ikut hilang "kosong" (kontrak 4.6, dinilai oleh
 * `pertemuanKosong`); selain itu `ok` false dan tidak ada yang boleh diterapkan (`tambah` dan `hapus` dikosongkan).
 */
export function perubahanStruktur(
  lama: Struktur,
  baru: Struktur,
  pertemuanKosong: (id: string) => boolean,
): HasilPerubahanStruktur {
  const rencanaLama = rencanaPertemuan(lama);
  const rencanaBaru = rencanaPertemuan(baru);
  const idLama = new Set(rencanaLama.map((p) => p.id));
  const idBaru = new Set(rencanaBaru.map((p) => p.id));

  const tambah = rencanaBaru.filter((p) => !idLama.has(p.id)).map((p) => p.id);
  const hilang = rencanaLama.filter((p) => !idBaru.has(p.id));
  const kosong = new Map<string, boolean>();
  for (const p of hilang) kosong.set(p.id, pertemuanKosong(p.id) === true);

  const hapus = hilang.filter((p) => kosong.get(p.id)).map((p) => p.id);
  const terpakai = hilang.filter((p) => !kosong.get(p.id));
  const tertahan = terpakai.map((p) => p.id);

  const galat: string[] = [];
  const kelasBaru = new Set(baru.kelas);
  for (const k of lama.kelas) {
    if (!kelasBaru.has(k) && terpakai.some((p) => p.kelas === k)) {
      galat.push(`Kelas ${k} tidak bisa dihapus karena sudah punya data.`);
    }
  }
  const mapelBaru = new Set(baru.mapel.map((m) => m.id));
  for (const m of lama.mapel) {
    if (!mapelBaru.has(m.id) && terpakai.some((p) => p.mapel === m.id)) {
      galat.push(`Mapel ${m.id} tidak bisa dihapus karena sudah punya data.`);
    }
  }
  const faseBaru = new Set(baru.fase.map((f) => f.no));
  for (const f of lama.fase) {
    if (!faseBaru.has(f.no) && terpakai.some((p) => p.fase === f.no)) {
      galat.push(`Fase ${f.no} tidak bisa dihapus karena sudah punya data.`);
    }
  }

  if (galat.length > 0 || tertahan.length > 0) {
    return { ok: false, galat, tambah: [], hapus: [], tertahan };
  }
  return { ok: true, tambah, hapus, tertahan: [] };
}
