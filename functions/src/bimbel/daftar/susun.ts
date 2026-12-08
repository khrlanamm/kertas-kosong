/**
 * Susun `pendaftar.data` dari keadaan dokumen dan masukan `daftarProgram` (kontrak 8.1, A-163 sampai A-166). Satu fungsi untuk
 * pemeriksaan awal (sebelum berkas ditulis) dan pemeriksaan ulang di dalam transaksi, sehingga keduanya selalu sama. Tanpa
 * akses database; melempar `HttpsError`.
 *
 * Urutan galat: profil lengkap, foto profil, jenjang (pendaftar baru saja), persetujuan, data staf, jawaban dan berkas.
 */
import { HttpsError } from "firebase-functions/v2/https";
import { periksaIsianPendaftaran, type IsianFormulir } from "../../pendaftaran.js";
import { dibawahUmur, salinProfil } from "../../profil.js";
import type { KonfigPeran } from "../peran.js";
import {
  VERSI_KEBIJAKAN,
  type DataProfilSalin,
  type IsianJawaban,
  type IsianMasukan,
  type JenisProgram,
  type Peran,
} from "../skema.js";
import { galatJenjang, galatKelengkapanProfil, idMapelProgram } from "./aturan.js";
import { periksaBerkasDaftar, pertanyaanProgram, susunIsianDaftar, type BerkasDaftar } from "./jawaban.js";

/** Bagian masukan yang sama sepanjang satu panggilan. */
export interface KirimanDaftar {
  programId: string;
  uid: string;
  jenis: JenisProgram;
  peran: Peran;
  data: unknown;
  isian: Readonly<Record<string, IsianMasukan>>;
  berkas: Readonly<Record<string, { tipe: string; base64: string; nama: string }>>;
  /** Jalur Storage berkas BARU per pertanyaan (nama unik). */
  jalur: (qid: string) => string;
  /** Pertanyaan unggahan yang berkas tersimpannya dilepas (A-169). */
  hapusBerkas?: readonly string[];
}

/** Keadaan dokumen yang menentukan isi pendaftaran. */
export interface KeadaanDaftar {
  program: Record<string, unknown>;
  konfig: KonfigPeran;
  profil: Record<string, unknown> | undefined;
  /** Dokumen pendaftar yang sudah ada, atau null. */
  lama: Record<string, unknown> | null;
  sekarang: Date;
}

export type DataSiap = DataProfilSalin & IsianFormulir & { isian?: Record<string, IsianJawaban> };

export interface HasilSusun {
  /** `pendaftar.data` tanpa `setuju.pada`. */
  data: DataSiap;
  /** Berkas baru yang harus ada di Storage sebelum dokumen ditulis. */
  tulis: { path: string; berkas: BerkasDaftar }[];
  /** Berkas lama yang dilepas; dihapus setelah transaksi tersimpan. */
  lepas: string[];
}

export function susunPendaftaran(m: KirimanDaftar, k: KeadaanDaftar): HasilSusun {
  const galatProfil = galatKelengkapanProfil(k.profil, k.sekarang);
  if (galatProfil !== null) throw new HttpsError("failed-precondition", galatProfil);
  const profil = k.profil as Record<string, unknown>;

  if (k.lama === null) {
    const galat = galatJenjang(k.konfig.jenjang, profil.jenjang, m.jenis === "seminar" ? null : m.peran);
    if (galat !== null) throw new HttpsError("failed-precondition", galat);
  }

  const formulir = periksaIsianPendaftaran(m.jenis, m.peran, m.data, {
    versiKebijakan: VERSI_KEBIJAKAN,
    mapelIds: idMapelProgram(k.program),
    anak: dibawahUmur(profil, k.sekarang),
  });
  if (formulir.galat !== null) throw new HttpsError("invalid-argument", formulir.galat);

  const pertanyaan = pertanyaanProgram(k.konfig.pertanyaan);
  const dekode = periksaBerkasDaftar(pertanyaan, m.berkas as Parameters<typeof periksaBerkasDaftar>[1]);
  if (dekode.galat !== null) throw new HttpsError("invalid-argument", dekode.galat);
  const lamaData = k.lama?.data as { isian?: unknown } | undefined;
  const isian = susunIsianDaftar({
    programId: m.programId,
    uid: m.uid,
    pertanyaan,
    isian: m.isian,
    berkas: dekode.berkas,
    lama: lamaData?.isian,
    jalur: m.jalur,
    hapusBerkas: m.hapusBerkas,
  });
  if (isian.galat !== null) throw new HttpsError("invalid-argument", isian.galat);

  return {
    data: { ...salinProfil(profil), ...formulir.data, ...(Object.keys(isian.isian).length > 0 ? { isian: isian.isian } : {}) },
    tulis: isian.tulis.map((qid) => ({ path: m.jalur(qid), berkas: dekode.berkas[qid] as BerkasDaftar })),
    lepas: isian.lepas,
  };
}
