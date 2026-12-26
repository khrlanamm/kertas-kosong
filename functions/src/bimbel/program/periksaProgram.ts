import {
  BATAS,
  KUNCI_PERUBAHAN_PROGRAM,
  POIN_BAWAAN,
  POIN_RENTANG,
  akhirFaseMs,
  batasBerakhirMinimalMs,
  geserTanggal,
  normalPertanyaanPendaftaran,
  pendaftaranTersimpan,
  pertemuanDalamFase,
  periksaBentukDokumen,
  tanggalWibValid,
  templatNomorValid,
  uraiIdPertemuan,
  type Fase,
  type JenisProgram,
  type MasukanPertanyaanPendaftaran,
} from "../skema.js";
import { konfigPeran, programArsip, type ProgramPeran } from "../peran.js";
import { tanggalPanjang } from "../sertifikat/murni.js";
import { periksaStruktur } from "../struktur.js";
import { WAKTU_MAKS_MS, nilaiAwalProgram, type DokumenProgram } from "./bawaan.js";

/**
 * Pemeriksa MURNI lintas-kolom untuk `kelolaProgram.simpan` dan `salin` (kontrak 3, 4.1, 5, 8.3; A-04, A-10, A-11, A-29,
 * A-58, A-64). Tanpa Firebase dan tanpa jam global: jam disuntik lewat `sekarangMs`. Waktu masukan berupa milidetik bulat
 * atau null; waktu di dokumen `lama` boleh Timestamp (objek ber-`toMillis`) atau milidetik. Hasil `dokumenBaru` memakai
 * milidetik di semua kolom waktu; pengendali mengubahnya ke Timestamp lewat `petakanWaktuProgram`.
 *
 * Bagian yang butuh database (gerbang kesiapan saat terbit, penghapusan struktur yang sudah berdata, peringatan jadwal)
 * ada di pengendali `simpan`.
 */

export { WAKTU_MAKS_MS, type DokumenProgram } from "./bawaan.js";

export type KodeGalatProgram = "invalid-argument" | "failed-precondition";

export interface MasukanPeriksaProgram {
  /** Dokumen program sekarang; null bila program baru. */
  lama: Readonly<DokumenProgram> | null;
  /** Peta kunci tingkat atas: kunci yang ada menggantikan nilainya SELURUHNYA, kunci absen tidak diubah. */
  perubahan: Readonly<Record<string, unknown>>;
  /** Jenis program baru (wajib bila `lama` null). Bila `lama` ada, harus sama dengan jenisnya. */
  jenis?: JenisProgram | undefined;
  sekarangMs: number;
  /** Nilai `uji` program baru bila `perubahan.uji` tidak ada. Diabaikan untuk program yang sudah ada. */
  uji?: boolean | undefined;
  /** Konfirmasi judul untuk transisi ke `selesai`. */
  konfirmasi?: string | undefined;
}

export type HasilPeriksaProgram =
  | {
      ok: true;
      /** Gabungan lengkap `lama` (atau nilai awal) dan `perubahan`; semua waktu dalam milidetik. */
      dokumenBaru: DokumenProgram;
      /** Kunci yang harus ditulis (waktu dalam milidetik): `perubahan` yang berlaku ditambah nilai turunan (mis. `berakhir`). */
      tulis: DokumenProgram;
      peringatan: string[];
      /** `tampilNama` berubah: skor perlu `hitungUlangSkor`. */
      perluHitungUlang: boolean;
    }
  | { ok: false; galat: string; kode: KodeGalatProgram };

export const PESAN_TUTUP_SETELAH_BUKA = "Tutup harus setelah buka.";
export const PESAN_BELUM_LEWAT_FASE =
  "Program belum melewati fase terakhir. Bila ingin menutup lebih awal, ubah dulu tanggal selesai fase terakhir di langkah Struktur menjadi sebelum hari ini.";
export const PESAN_ARSIP_BIMBEL = "Data peserta program ini sudah dihapus. Salin program untuk angkatan baru.";
export const PESAN_ARSIP_SEMINAR = "Data pendaftar seminar ini sudah dihapus. Buat program baru untuk acara berikutnya.";
export const PESAN_KONSULTASI_BOOL = "Pilihan Konsultasi Jurusan harus true atau false.";
export const pesanKuota = (peran: string): string => `Kuota ${peran} harus bilangan bulat ${BATAS.kuotaMin} sampai ${BATAS.kuotaMaks}.`;
export const PESAN_KUOTA = pesanKuota("peserta");
/** A-164: pendaftaran peran tanpa jenjang selalu tertutup, jadi program tidak boleh terbit seperti itu. */
export const pesanJenjangKosong = (peran: string): string =>
  `Centang status yang boleh mendaftar sebagai ${peran} sebelum program diterbitkan.`;
export const PESAN_SERTIFIKAT_BENTUK = "Pengaturan sertifikat tidak sah.";
export const PESAN_SERTIFIKAT_TEMPLAT = `Templat nomor sertifikat harus memuat tepat satu {n} (nomor urut), paling panjang ${BATAS.sertifikatTemplatMaks} karakter, dan hanya huruf, angka, spasi, atau . / _ ( ) -. Awali dengan huruf, angka, atau {n}, dan jangan akhiri dengan / _ ( atau -.`;

const OFFSET_WIB_MS = 7 * 3_600_000;
const ID_DITAMPILKAN = 5;
const PERAN_STAF = ["tentor", "fasilitator"] as const;
const WAKTU_ATAS = ["buka", "tutup", "berakhir", "rekamanDiturunkan", "dataDihapus", "dibuat", "diperbarui"] as const;
const PENGHITUNG = ["jumlahPendaftar", "jumlahTentor", "jumlahFasilitator"] as const;

/** Semua kolom dokumen program (kontrak 4.1). Kolom lain pada dokumen lama dibiarkan dan tidak ikut diperiksa. */
const KUNCI_DOKUMEN: readonly string[] = [
  ...KUNCI_PERUBAHAN_PROGRAM,
  "jenis",
  "jumlahPendaftar",
  "jumlahTentor",
  "jumlahFasilitator",
  "pertemuanDibuat",
  "rekamanDiturunkan",
  "dataDihapus",
  "dibuatOleh",
  "dibuat",
  "diperbarui",
  "diperbaruiOleh",
];

const adalahObjek = (v: unknown): v is Record<string, unknown> => typeof v === "object" && v !== null && !Array.isArray(v);

/** Kuota satu peran bimbel: bilangan bulat 1 sampai 300, tidak ada "tanpa batas" (A-04). */
export const kuotaSah = (k: unknown): k is number => typeof k === "number" && Number.isInteger(k) && k >= BATAS.kuotaMin && k <= BATAS.kuotaMaks;

const gagal = (galat: string, kode: KodeGalatProgram = "invalid-argument"): HasilPeriksaProgram => ({ ok: false, galat, kode });

/** Milidetik dari angka terhingga atau objek ber-`toMillis` (Timestamp); null bila bukan waktu. */
function milidetik(v: unknown): number | null {
  if (typeof v === "number") return Number.isFinite(v) ? v : null;
  if (adalahObjek(v) && typeof (v as { toMillis?: unknown }).toMillis === "function") {
    const n = (v as unknown as { toMillis: () => number }).toMillis();
    return Number.isFinite(n) ? n : null;
  }
  return null;
}

/** Waktu ke milidetik; null tetap null; nilai yang bukan waktu dibiarkan supaya pemeriksa bentuk melaporkannya. */
const keMs = (v: unknown): unknown => (v === null ? null : (milidetik(v) ?? v));

/** Tanggal kalender WIB (`YYYY-MM-DD`) dari milidetik. */
export function tanggalWibDariMs(ms: number): string {
  return new Date(ms + OFFSET_WIB_MS).toISOString().slice(0, 10);
}

/**
 * Salinan dokumen program dengan `ubah` diterapkan pada setiap kolom waktu yang ada: kolom tingkat atas (`buka`, `tutup`,
 * `berakhir`, `rekamanDiturunkan`, `dataDihapus`, `dibuat`, `diperbarui`) dan `buka`/`tutup` di `pendaftaran.tentor` dan
 * `pendaftaran.fasilitator`. Tidak mengubah masukan. Dipakai untuk membaca Timestamp ke milidetik dan menulis milidetik
 * ke Timestamp.
 */
export function petakanWaktuProgram(dokumen: Readonly<DokumenProgram>, ubah: (v: unknown) => unknown): DokumenProgram {
  const hasil: DokumenProgram = { ...dokumen };
  for (const k of WAKTU_ATAS) if (hasil[k] !== undefined) hasil[k] = ubah(hasil[k]);
  const pendaftaran = hasil.pendaftaran;
  if (adalahObjek(pendaftaran)) {
    const salinan: DokumenProgram = { ...pendaftaran };
    for (const peran of PERAN_STAF) {
      const staf = salinan[peran];
      if (!adalahObjek(staf)) continue;
      const baru: DokumenProgram = { ...staf };
      for (const k of ["buka", "tutup"] as const) if (baru[k] !== undefined) baru[k] = ubah(baru[k]);
      salinan[peran] = baru;
    }
    hasil.pendaftaran = salinan;
  }
  return hasil;
}

function abstrakHariDari(poin: unknown): number {
  const [min, maks] = POIN_RENTANG.abstrakHari;
  const v = adalahObjek(poin) ? poin.abstrakHari : undefined;
  return typeof v === "number" && Number.isInteger(v) && v >= min && v <= maks ? v : POIN_BAWAAN.abstrakHari;
}

/** Tanggal `selesai` fase terakhir, atau null bila belum ada fase atau tanggalnya tidak sah. */
function selesaiFaseTerakhir(fase: unknown): string | null {
  if (!Array.isArray(fase) || fase.length === 0) return null;
  const f: unknown = fase[fase.length - 1];
  return adalahObjek(f) && tanggalWibValid(f.selesai) ? f.selesai : null;
}

/** Nilai bawaan `berakhir` (batas minimalnya) untuk fase dan poin ini; null bila belum ada fase yang sah. */
export function berakhirBawaanMs(fase: unknown, poin: unknown): number | null {
  const akhir = selesaiFaseTerakhir(fase);
  return akhir === null ? null : batasBerakhirMinimalMs(akhir, abstrakHariDari(poin));
}

/** Waktu masukan harus null atau milidetik bilangan bulat dalam jangkauan `Timestamp` (0 sampai `WAKTU_MAKS_MS`). Mengembalikan pesan galat atau null. */
function periksaWaktuMasukan(p: DokumenProgram): string | null {
  const sah = (v: unknown) => v === null || (typeof v === "number" && Number.isSafeInteger(v) && v >= 0 && v <= WAKTU_MAKS_MS);
  for (const k of ["buka", "tutup", "berakhir"] as const) {
    if (p[k] !== undefined && !sah(p[k])) return `Waktu ${k} harus berupa milidetik bilangan bulat atau kosong.`;
  }
  if (adalahObjek(p.pendaftaran)) {
    for (const peran of PERAN_STAF) {
      const staf = p.pendaftaran[peran];
      if (!adalahObjek(staf)) continue;
      for (const k of ["buka", "tutup"] as const) {
        if (k in staf && !sah(staf[k])) return `Waktu pendaftaran ${peran} (${k}) harus berupa milidetik bilangan bulat atau kosong.`;
      }
    }
  }
  return null;
}

/** Pemeriksaan ramah `sertifikat` (A-150): bentuk `{templatNomor, terbuka}` dan templat nomor yang sah. */
export function periksaPengaturanSertifikat(v: unknown): string | null {
  if (!adalahObjek(v) || typeof v.terbuka !== "boolean") return PESAN_SERTIFIKAT_BENTUK;
  if (Object.keys(v).some((k) => k !== "templatNomor" && k !== "terbuka")) return PESAN_SERTIFIKAT_BENTUK;
  return templatNomorValid(v.templatNomor) ? null : PESAN_SERTIFIKAT_TEMPLAT;
}

const KUNCI_SETELAH_SELESAI = ["sertifikat", "konsultasi"] as const;

/** Perubahan hanya berisi pengaturan yang tetap dibutuhkan sesudah acara: sertifikat (A-150) dan akses Konsultasi Jurusan (A-210). */
export function hanyaSetelahSelesai(perubahan: Readonly<Record<string, unknown>>): boolean {
  const kunci = Object.keys(perubahan).filter((k) => perubahan[k] !== undefined);
  return kunci.length > 0 && kunci.every((k) => (KUNCI_SETELAH_SELESAI as readonly string[]).includes(k));
}

/**
 * `pendaftaran` dengan pertanyaan yang sudah berbentuk tersimpan (A-165). Bentuk yang salah dibiarkan apa adanya supaya
 * pemeriksa bentuk dokumen yang melaporkannya.
 */
function rapikanPertanyaan(pendaftaran: unknown): unknown {
  if (!adalahObjek(pendaftaran)) return pendaftaran;
  const hasil: DokumenProgram = {};
  for (const [peran, konfigurasi] of Object.entries(pendaftaran)) {
    if (!adalahObjek(konfigurasi) || !Array.isArray(konfigurasi.pertanyaan)) {
      hasil[peran] = konfigurasi;
      continue;
    }
    const sah = konfigurasi.pertanyaan.every(
      (q) => adalahObjek(q) && typeof q.label === "string" && (q.opsi === undefined || (Array.isArray(q.opsi) && q.opsi.every((o) => adalahObjek(o) && typeof o.label === "string"))) && (q.keterangan === undefined || typeof q.keterangan === "string"),
    );
    hasil[peran] = sah
      ? { ...konfigurasi, pertanyaan: (konfigurasi.pertanyaan as MasukanPertanyaanPendaftaran[]).map(normalPertanyaanPendaftaran) }
      : konfigurasi;
  }
  return hasil;
}

/**
 * Peran yang pendaftarannya akan dibuka tetapi belum memilih jenjang: peserta selalu (seminar juga), staf bimbel bila
 * `buka` dan `tutup` terisi.
 */
function peranTanpaJenjang(jenis: JenisProgram, pendaftaran: unknown): string | null {
  const p = adalahObjek(pendaftaran) ? pendaftaran : {};
  const kosong = (peran: string): boolean => {
    const k = p[peran];
    return !adalahObjek(k) || !Array.isArray(k.jenjang) || k.jenjang.length === 0;
  };
  if (kosong("peserta")) return "peserta";
  if (jenis !== "bimbel") return null;
  for (const peran of PERAN_STAF) {
    const k = p[peran];
    if (adalahObjek(k) && k.buka !== null && k.buka !== undefined && k.tutup !== null && k.tutup !== undefined && kosong(peran)) return peran;
  }
  return null;
}

/** Salah satu penghitung (pendaftar, tentor, fasilitator) lebih dari 0. Penghitung yang hilang dibaca 0. */
const punyaPendaftar = (d: Readonly<DokumenProgram>): boolean =>
  PENGHITUNG.some((k) => {
    const n = d[k];
    return typeof n === "number" && n > 0;
  });

/**
 * Periksa dan gabungkan perubahan program. Urutan: kunci boleh dikirim, keadaan lama (selesai dan dihapus beku), jenis,
 * status, `uji` (hanya saat dibuat), waktu masukan, gabungan, lalu pemeriksaan lintas-kolom (tutup setelah buka,
 * struktur lewat `periksaStruktur`, rentang poin, kuota, batas `berakhir`, bentuk dokumen), terakhir transisi status yang
 * tidak butuh database (selesai, kembali ke draf). Gerbang kesiapan saat terbit dijalankan pengendali.
 *
 * Perubahan `fase` atau masa abstrak (`poin`) tanpa `berakhir` baru: `berakhir` dihitung ulang bila belum diatur atau masih sama
 * dengan nilai bawaan lama, dan tanggal barunya masuk peringatan (A-209); selain itu `berakhir` dibiarkan, dengan peringatan bila
 * fasenya berubah. Kuota 0 pada bimbel disimpan sebagai null.
 */
export function periksaProgram(m: MasukanPeriksaProgram): HasilPeriksaProgram {
  const { lama, sekarangMs } = m;
  if (!adalahObjek(m.perubahan)) return gagal("Perubahan harus berupa objek.");
  const perubahan: DokumenProgram = {};
  for (const [k, v] of Object.entries(m.perubahan)) if (v !== undefined) perubahan[k] = v;

  // 1. kunci yang boleh dikirim (kolom server-only dan `jenis` tidak termasuk)
  for (const k of Object.keys(perubahan)) {
    if (k === "jenis") return gagal(lama === null ? "Jenis program dikirim di luar perubahan." : "Jenis program tidak bisa diubah.");
    if (!(KUNCI_PERUBAHAN_PROGRAM as readonly string[]).includes(k)) return gagal(`Kolom ${k} tidak bisa dikirim.`);
  }

  // 2. keadaan lama: selesai final (kecuali sertifikat dan konsultasi, A-150 dan A-210), dihapus sementara. Program yang data
  // pesertanya sudah dihapus tinggal arsip (A-209): selain kedua pengaturan itu, hanya boleh ditandai selesai, yang menjadi syarat
  // menghapusnya.
  if (lama !== null) {
    if (lama.status === "dihapus") return gagal("Program sedang dihapus.", "failed-precondition");
    const arsip = programArsip(lama);
    if ((lama.status === "selesai" || arsip) && hanyaSetelahSelesai(perubahan)) {
      const galatSertifikat = perubahan.sertifikat === undefined ? null : periksaPengaturanSertifikat(perubahan.sertifikat);
      if (galatSertifikat !== null) return gagal(galatSertifikat);
      if (perubahan.konsultasi !== undefined && typeof perubahan.konsultasi !== "boolean") return gagal(PESAN_KONSULTASI_BOOL);
      return { ok: true, dokumenBaru: { ...petakanWaktuProgram(lama, keMs), ...perubahan, diperbarui: sekarangMs }, tulis: perubahan, peringatan: [], perluHitungUlang: false };
    }
    if (lama.status === "selesai") return gagal("Program yang sudah selesai tidak bisa diubah.", "failed-precondition");
    if (arsip && (perubahan.status !== "selesai" || Object.keys(perubahan).length > 1)) {
      return gagal(lama.jenis === "seminar" ? PESAN_ARSIP_SEMINAR : PESAN_ARSIP_BIMBEL, "failed-precondition");
    }
  }

  // 3. jenis
  const jenis = lama === null ? m.jenis : lama.jenis;
  if (jenis !== "bimbel" && jenis !== "seminar") {
    if (lama !== null) return gagal("Jenis program tersimpan tidak dikenal.", "failed-precondition");
    return gagal(m.jenis === undefined ? "Jenis program wajib diisi." : "Jenis program tidak dikenal.");
  }
  if (lama !== null && m.jenis !== undefined && m.jenis !== lama.jenis) return gagal("Jenis program tidak bisa diubah.");

  // 4. status yang boleh dikirim
  if (perubahan.status !== undefined) {
    const status = perubahan.status;
    if (status === "dihapus") return gagal("Status dihapus tidak bisa dipilih.");
    if (status !== "draf" && status !== "terbit" && status !== "selesai") return gagal("Status program tidak dikenal.");
    if (lama === null && status !== "draf") return gagal("Program baru harus dimulai sebagai draf.");
  }

  // 5. uji: hanya saat dibuat
  if (perubahan.uji !== undefined && typeof perubahan.uji !== "boolean") return gagal("Status uji coba harus true atau false.");
  const terapan: DokumenProgram = { ...perubahan };
  if (lama !== null && terapan.uji !== undefined) {
    if (terapan.uji !== (lama.uji === true)) return gagal("Status uji coba hanya bisa ditentukan saat program dibuat.");
    delete terapan.uji; // nilai yang sama: tidak ada yang berubah
  }

  // 5b. konsultasi (A-117): boolean; bimbel dan seminar sama-sama boleh menyalakannya (A-179)
  if (perubahan.konsultasi !== undefined && typeof perubahan.konsultasi !== "boolean") return gagal(PESAN_KONSULTASI_BOOL);

  // 5c. sertifikat (A-150): templat nomor dan sakelar terbuka
  if (perubahan.sertifikat !== undefined) {
    const galatSertifikat = periksaPengaturanSertifikat(perubahan.sertifikat);
    if (galatSertifikat !== null) return gagal(galatSertifikat);
  }

  // 6. waktu masukan
  const galatWaktu = periksaWaktuMasukan(perubahan);
  if (galatWaktu !== null) return gagal(galatWaktu);

  // 7. gabungan
  const dasar: DokumenProgram = lama === null ? nilaiAwalProgram(jenis, sekarangMs) : petakanWaktuProgram(lama, keMs);
  if (lama === null) {
    dasar.uji = typeof perubahan.uji === "boolean" ? perubahan.uji : m.uji === true;
    delete terapan.uji;
  }
  // Pertanyaan lama di dokumen tersimpan tidak boleh mengunci penyimpanan kolom lain atau penyelesaian program.
  if (dasar.pendaftaran !== undefined) dasar.pendaftaran = pendaftaranTersimpan(dasar.pendaftaran);
  if (terapan.pendaftaran !== undefined) terapan.pendaftaran = rapikanPertanyaan(terapan.pendaftaran);
  const gabung: DokumenProgram = { ...dasar, ...terapan };
  if (gabung.dibuat === undefined) gabung.dibuat = sekarangMs;
  gabung.diperbarui = sekarangMs;

  if (typeof gabung.judul !== "string" || gabung.judul.trim() === "") {
    return gagal(lama === null || terapan.judul !== undefined ? "Judul program wajib diisi." : "Judul program tersimpan tidak sah.");
  }
  if (jenis === "bimbel" && gabung.kuota === 0) {
    gabung.kuota = null; // 0 sah untuk draf tetapi dokumen bimbel menyimpan null
    if (terapan.kuota !== undefined) terapan.kuota = null;
  }

  // 8. `berakhir` mengikuti fase dan masa abstrak
  const peringatan: string[] = [];
  if ((terapan.fase !== undefined || terapan.poin !== undefined) && terapan.berakhir === undefined) {
    const bawaanLama = berakhirBawaanMs(dasar.fase, dasar.poin);
    const bawaanBaru = berakhirBawaanMs(gabung.fase, gabung.poin);
    if (bawaanBaru !== bawaanLama) {
      const berakhirLama = typeof dasar.berakhir === "number" ? dasar.berakhir : null;
      if (berakhirLama === null || berakhirLama === bawaanLama) {
        gabung.berakhir = bawaanBaru;
        terapan.berakhir = bawaanBaru;
        if (berakhirLama !== null && bawaanBaru !== null) {
          peringatan.push(`Tanggal berakhir ikut berubah menjadi ${tanggalPanjang(tanggalWibDariMs(bawaanBaru))}.`);
        }
      } else if (terapan.fase !== undefined) {
        peringatan.push(`Tanggal fase berubah, tetapi tanggal berakhir tetap ${tanggalPanjang(tanggalWibDariMs(berakhirLama))}. Periksa kembali.`);
      }
    }
  }

  // `berakhir` hasil hitungan dari fase yang sangat jauh tidak boleh melewati jangkauan Timestamp
  if (typeof gabung.berakhir === "number" && gabung.berakhir > WAKTU_MAKS_MS) return gagal("Tanggal berakhir terlalu jauh di masa depan.");

  // 9. tutup harus setelah buka: peserta (tingkat atas), tentor, fasilitator
  const pasangan: [unknown, unknown][] = [[gabung.buka, gabung.tutup]];
  if (adalahObjek(gabung.pendaftaran)) {
    for (const peran of PERAN_STAF) {
      const staf = gabung.pendaftaran[peran];
      if (adalahObjek(staf)) pasangan.push([staf.buka, staf.tutup]);
    }
  }
  for (const [buka, tutup] of pasangan) {
    if (typeof buka === "number" && typeof tutup === "number" && tutup <= buka) return gagal(PESAN_TUTUP_SETELAH_BUKA);
  }

  // 10. struktur (kelas, mapel, fase)
  const struktur = periksaStruktur({ kelas: gabung.kelas ?? [], mapel: gabung.mapel ?? [], fase: gabung.fase ?? [] });
  if (!struktur.ok) return gagal(struktur.galat[0] ?? "Struktur program tidak sah.");

  // 11. rentang poin
  if (gabung.poin !== undefined) {
    const poin = gabung.poin;
    if (!adalahObjek(poin)) return gagal("Pengaturan poin tidak sah.");
    for (const [k, [min, maks]] of Object.entries(POIN_RENTANG)) {
      const v = poin[k];
      if (typeof v !== "number" || !Number.isInteger(v) || v < min || v > maks) {
        return gagal(`Poin ${k} harus bilangan bulat ${min} sampai ${maks}.`);
      }
    }
  }

  // Butir 12 sampai 12c diperiksa pada setiap simpanan, juga dari langkah yang tidak memuat isiannya (A-216): pesannya lalu
  // menyebut langkah tempat isian itu. `kesiapan.ts` memakai kalimat tanpa tambahan ini, karena butirnya sudah menunjuk langkah.
  const diPendaftaran = (kolom: "kuota" | "pendaftaran"): string =>
    perubahan[kolom] === undefined ? " Isi dulu di langkah Pendaftaran." : "";

  // 12. kuota bimbel: 1..300 bila terisi; wajib terisi saat terbit
  if (jenis === "bimbel") {
    const k = gabung.kuota;
    if (k === null || k === undefined) {
      if (gabung.status === "terbit") return gagal(PESAN_KUOTA + diPendaftaran("kuota"));
    } else if (!kuotaSah(k)) {
      return gagal(PESAN_KUOTA + diPendaftaran("kuota"));
    }
  }

  // 12b. jenjang per peran wajib dipilih saat terbit (A-164)
  if (gabung.status === "terbit") {
    const peran = peranTanpaJenjang(jenis, gabung.pendaftaran);
    if (peran !== null) return gagal(pesanJenjangKosong(peran) + diPendaftaran("pendaftaran"));
  }

  // 12c. kuota staf wajib terisi saat terbit bila `buka` dan `tutup`-nya terisi (A-209): `daftarProgram` membaca kuota kosong
  // sebagai penuh, jadi tanpa ini semua pendaftar peran itu ditolak
  if (jenis === "bimbel" && gabung.status === "terbit") {
    const peran = PERAN_STAF.find((r) => {
      const k = konfigPeran(gabung as ProgramPeran, r);
      return k.bukaMs !== null && k.tutupMs !== null && !kuotaSah(k.kuota);
    });
    if (peran !== undefined) return gagal(pesanKuota(peran) + diPendaftaran("pendaftaran"));
  }

  // 12d. kuota baru di bawah jumlah yang sudah mendaftar: boleh (menutup lebih awal), tetapi diberi tahu (A-209). Hanya saat
  // kuotanya berganti, supaya simpanan berikutnya tidak mengulangnya. Kuota seminar 0 berarti tanpa batas.
  if (lama !== null) {
    for (const peran of jenis === "bimbel" ? (["peserta", ...PERAN_STAF] as const) : (["peserta"] as const)) {
      const { kuota, penghitung } = konfigPeran(gabung as ProgramPeran, peran);
      if (kuota === null || kuota < 1 || kuota === konfigPeran(lama as ProgramPeran, peran).kuota) continue;
      const terisi = Number(lama[penghitung] ?? 0);
      if (terisi > kuota) {
        peringatan.push(`Kuota ${peran} ${kuota}, padahal sudah ada ${terisi} pendaftar. Pendaftaran ${peran} tertutup sampai kuotanya dinaikkan.`);
      }
    }
  }

  // 13. batas `berakhir`: akhir fase terakhir + max(7, abstrakHari) hari
  const akhirFase = selesaiFaseTerakhir(gabung.fase);
  if (typeof gabung.berakhir === "number" && akhirFase !== null) {
    const abstrakHari = abstrakHariDari(gabung.poin);
    if (gabung.berakhir < batasBerakhirMinimalMs(akhirFase, abstrakHari)) {
      const minimal = tanggalPanjang(geserTanggal(akhirFase, Math.max(BATAS.berakhirMinHari, abstrakHari)));
      // Tidak ikut dikirim: yang disimpan fase atau masa abstrak, dan layarnya tidak punya kolom tanggal berakhir.
      return gagal(`Tanggal berakhir harus minimal ${minimal}.${perubahan.berakhir === undefined ? " Ubah dulu di langkah Info." : ""}`);
    }
  }

  // 14. bentuk dokumen hasil gabungan (kolom dikenal saja)
  const untukPeriksa: DokumenProgram = {};
  for (const k of KUNCI_DOKUMEN) if (gabung[k] !== undefined) untukPeriksa[k] = gabung[k];
  const galatBentuk = periksaBentukDokumen("program", untukPeriksa);
  if (galatBentuk.length > 0) return gagal(galatBentuk[0]);

  // 15. transisi status yang tidak butuh database
  if (lama !== null && lama.status !== gabung.status) {
    if (gabung.status === "selesai") {
      if (lama.status !== "terbit") return gagal("Program harus diterbitkan dulu sebelum diselesaikan.", "failed-precondition");
      if (m.konfirmasi !== gabung.judul) return gagal("Konfirmasi harus sama dengan judul program.");
      // Syarat fase terakhir menilai fase yang TERSIMPAN: fase di panggilan yang sama (gabungan) tidak boleh melewatinya.
      const akhirFaseTersimpan = selesaiFaseTerakhir(lama.fase);
      if (lama.uji !== true && akhirFaseTersimpan !== null && sekarangMs < akhirFaseMs(akhirFaseTersimpan)) {
        return gagal(PESAN_BELUM_LEWAT_FASE, "failed-precondition");
      }
    } else if (gabung.status === "draf" && punyaPendaftar(lama)) {
      return gagal("Program yang sudah punya pendaftar tidak bisa dikembalikan ke draf.", "failed-precondition");
    }
  }

  const perluHitungUlang = lama !== null && terapan.tampilNama !== undefined && terapan.tampilNama !== (lama.tampilNama ?? "singkat");
  return { ok: true, dokumenBaru: gabung, tulis: terapan, peringatan, perluHitungUlang };
}

/** "A_pu_1, A_ppu_1, B_pu_1 dan 4 lainnya". */
function ringkasId(ids: readonly string[]): string {
  const awal = ids.slice(0, ID_DITAMPILKAN).join(", ");
  return ids.length > ID_DITAMPILKAN ? `${awal} dan ${ids.length - ID_DITAMPILKAN} lainnya` : awal;
}

export interface PertemuanJadwal {
  id: string;
  /** Nomor fase; dibaca dari id bila tidak diberikan. */
  fase?: number | undefined;
  mulaiMs: number | null;
  selesaiMs: number | null;
}

type RentangFase = Pick<Fase, "no" | "mulai" | "selesai">;

/**
 * Peringatan untuk perubahan fase (kontrak 8.3, A-64): pertemuan terjadwal yang tadinya di dalam rentang fasenya tetapi
 * kini di luar rentang fase yang baru. Jadwal tidak diubah otomatis. Pertemuan yang sudah di luar rentang sebelum
 * perubahan, yang fasenya tidak ada lagi, atau yang belum berjadwal tidak dilaporkan. Mengembalikan nol atau satu pesan.
 */
export function peringatanJadwalLuarFase(
  faseLama: readonly RentangFase[],
  faseBaru: readonly RentangFase[],
  pertemuan: readonly PertemuanJadwal[],
): string[] {
  const lama = new Map(faseLama.map((f) => [f.no, f]));
  const baru = new Map(faseBaru.map((f) => [f.no, f]));
  const luar: string[] = [];
  for (const p of pertemuan) {
    if (p.mulaiMs === null || p.selesaiMs === null) continue;
    const no = p.fase ?? uraiIdPertemuan(p.id)?.fase;
    if (no === undefined) continue;
    const sesudah = baru.get(no);
    if (sesudah === undefined || pertemuanDalamFase(sesudah, p.mulaiMs, p.selesaiMs)) continue;
    const sebelum = lama.get(no);
    if (sebelum !== undefined && !pertemuanDalamFase(sebelum, p.mulaiMs, p.selesaiMs)) continue;
    luar.push(p.id);
  }
  if (luar.length === 0) return [];
  luar.sort();
  return [`${luar.length} pertemuan terjadwal di luar rentang fase yang baru: ${ringkasId(luar)}. Jadwal tidak diubah otomatis.`];
}
