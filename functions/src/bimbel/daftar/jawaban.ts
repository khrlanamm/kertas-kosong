/**
 * Jawaban pertanyaan pendaftaran (kontrak 8.1, A-165, A-166). Modul MURNI: tanpa Firebase dan tanpa jam; token acak jalur
 * disuntik pemanggil. Keputusan isian memakai ulang formulir kabar (`putuskanIsian`); di sini yang khas pendaftaran: jenis
 * berkas per pertanyaan, batas total sekali kirim, dan jalur `foto/{pid}/{uid}/tanya_{qid}_{acak}`.
 */
import { awalanFotoPendaftar } from "../berkasFoto.js";
import {
  berkasLepas,
  dekodeBerkasJawaban,
  GALAT_ISIAN_SALAH_JENIS,
  GALAT_NAMA_BERKAS,
  GALAT_PERTANYAAN_TIDAK_DIKENAL,
  normalNamaBerkas,
  putuskanIsian,
  RE_ACAK_BERKAS,
  type BerkasSiap,
} from "../kabar/murni.js";
import {
  BATAS,
  normalPertanyaanPendaftaran,
  periksaPertanyaanPendaftaran,
  pertanyaanTersimpan,
  type BerkasMasukan,
  type IsianJawaban,
  type IsianMasukan,
  type MasukanPertanyaanPendaftaran,
  type PertanyaanPendaftaran,
} from "../skema.js";

const MB = 1024 * 1024;

export const GALAT_BERKAS_PDF = `Berkas harus PDF dengan ukuran paling besar ${BATAS.jawabanBerkasMaksByte / MB} MB.`;
export const GALAT_BERKAS_GAMBAR = `Gambar harus JPG, PNG, atau WebP dengan ukuran paling besar ${BATAS.jawabanBerkasMaksByte / MB} MB.`;
export const GALAT_BERKAS_TOTAL = `Total berkas paling besar ${BATAS.pendaftaranBerkasTotalByte / MB} MB sekali kirim.`;

type Rekam = Record<string, unknown>;
const rekam = (v: unknown): Rekam => (v !== null && typeof v === "object" && !Array.isArray(v) ? (v as Rekam) : {});

export const unggahan = (jenis: string): boolean => jenis === "berkas" || jenis === "gambar";

const tipeCocok = (jenis: string, tipe: string): boolean => (jenis === "gambar" ? tipe.startsWith("image/") : tipe === "application/pdf");

/** Pertanyaan tersimpan di dokumen program dalam bentuk lengkap; butir yang rusak dilewati supaya tidak mengunci pendaftaran. */
export function pertanyaanProgram(daftar: readonly unknown[]): PertanyaanPendaftaran[] {
  return daftar
    .map(pertanyaanTersimpan)
    .filter((q) => {
      const r = rekam(q);
      return typeof r.id === "string" && typeof r.label === "string";
    })
    .map((q) => normalPertanyaanPendaftaran(q as MasukanPertanyaanPendaftaran))
    .filter((q) => periksaPertanyaanPendaftaran([q]).length === 0);
}

/** Jalur berkas jawaban pendaftaran: di folder pendaftar, jadi batal, hapus pendaftar, hapus akun, dan retensi menyapunya. */
export function jalurJawabanDaftar(programId: string, uid: string, qid: string, acak: string): string {
  if (!RE_ACAK_BERKAS.test(acak)) throw new Error("Token acak berkas jawaban tidak valid");
  return `${awalanFotoPendaftar(programId, uid)}tanya_${qid}_${acak}`;
}

/** `path` dari dokumen pendaftar boleh dipakai untuk (program, uid, pertanyaan) itu. */
export function jalurJawabanDaftarSah(path: unknown, programId: string, uid: string, qid: string): path is string {
  if (typeof path !== "string") return false;
  const dasar = `${awalanFotoPendaftar(programId, uid)}tanya_${qid}_`;
  return path.startsWith(dasar) && RE_ACAK_BERKAS.test(path.slice(dasar.length));
}

/** Berkas baru yang sudah didekode dan diperiksa. */
export interface BerkasDaftar extends BerkasSiap {
  byte: Buffer;
}

export type HasilBerkas = { galat: null; berkas: Record<string, BerkasDaftar> } | { galat: string; berkas: null };

/**
 * Dekode berkas masukan menurut jenis pertanyaannya: `berkas` hanya PDF, `gambar` hanya JPEG, PNG, atau WebP (tipe dibaca dari
 * tanda tangan byte), paling besar `jawabanBerkasMaksByte` per berkas dan `pendaftaranBerkasTotalByte` sekali kirim.
 */
export function periksaBerkasDaftar(
  pertanyaan: readonly PertanyaanPendaftaran[],
  masukan: Readonly<Record<string, BerkasMasukan>>,
): HasilBerkas {
  const gagal = (galat: string): HasilBerkas => ({ galat, berkas: null });
  const menurutId = new Map(pertanyaan.map((q) => [q.id, q]));
  const berkas: Record<string, BerkasDaftar> = {};
  let total = 0;
  for (const [qid, b] of Object.entries(masukan)) {
    const q = menurutId.get(qid);
    if (q === undefined) return gagal(GALAT_PERTANYAAN_TIDAK_DIKENAL);
    if (!unggahan(q.jenis)) return gagal(GALAT_ISIAN_SALAH_JENIS);
    const nama = normalNamaBerkas(b.nama);
    if (nama === null) return gagal(GALAT_NAMA_BERKAS);
    const d = dekodeBerkasJawaban(b.base64, b.tipe);
    if (d.galat !== null || !tipeCocok(q.jenis, d.tipe)) return gagal(q.jenis === "gambar" ? GALAT_BERKAS_GAMBAR : GALAT_BERKAS_PDF);
    total += d.byte.length;
    berkas[qid] = { tipe: d.tipe, nama, ukuran: d.byte.length, byte: d.byte };
  }
  if (total > BATAS.pendaftaranBerkasTotalByte) return gagal(GALAT_BERKAS_TOTAL);
  return { galat: null, berkas };
}

export type HasilIsianDaftar =
  | { galat: string }
  | {
      galat: null;
      isian: Record<string, IsianJawaban>;
      /** Pertanyaan yang berkas barunya harus ditulis ke Storage. */
      tulis: string[];
      /** Berkas lama yang tidak dirujuk lagi; dihapus SETELAH transaksi tersimpan. */
      lepas: string[];
    };

/**
 * Isian akhir satu pendaftaran. `lama` = `data.isian` tersimpan (null bila belum ada). Pertanyaan unggahan tanpa berkas baru
 * mempertahankan berkas tersimpan, asalkan jalurnya sah, tipenya masih cocok dengan jenis pertanyaan sekarang, dan idnya tidak
 * ada di `hapusBerkas` (A-169). `hapusBerkas` hanya boleh menyebut pertanyaan unggahan formulir ini.
 */
export function susunIsianDaftar(o: {
  programId: string;
  uid: string;
  pertanyaan: readonly PertanyaanPendaftaran[];
  isian: Readonly<Record<string, IsianMasukan>>;
  berkas: Readonly<Record<string, BerkasDaftar>>;
  lama: unknown;
  jalur: (qid: string) => string;
  hapusBerkas?: readonly string[];
}): HasilIsianDaftar {
  const buang = new Set(o.hapusBerkas ?? []);
  for (const qid of buang) {
    const q = o.pertanyaan.find((x) => x.id === qid);
    if (q === undefined) return { galat: GALAT_PERTANYAAN_TIDAK_DIKENAL };
    if (!unggahan(q.jenis)) return { galat: GALAT_ISIAN_SALAH_JENIS };
  }
  const sah = (qid: string, path: string) => jalurJawabanDaftarSah(path, o.programId, o.uid, qid);
  const lama = o.lama === undefined || o.lama === null ? null : rekam(o.lama);
  const dipertahankan: Rekam = {};
  for (const q of o.pertanyaan) {
    if (!unggahan(q.jenis) || buang.has(q.id)) continue;
    const b = rekam(rekam(lama?.[q.id]).berkas);
    if (sah(q.id, b.path as string) && typeof b.tipe === "string" && tipeCocok(q.jenis, b.tipe)) dipertahankan[q.id] = lama?.[q.id];
  }
  const r = putuskanIsian({ pertanyaan: o.pertanyaan }, o.isian, o.berkas, dipertahankan, o.jalur);
  if (r.galat !== null) return { galat: r.galat.pesan };
  return { galat: null, isian: r.isian, tulis: r.tulis, lepas: berkasLepas(lama, r.isian, sah) };
}
