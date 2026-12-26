/**
 * Kabar dan formulir (kontrak bagian 4.17, 4.18, 8.13; A-130): keputusan MURNI tanpa Firestore dan tanpa jam global, dipakai
 * pengendali `kelolaKabar` dan diuji di `test/unit/kabar-murni.test.mjs`.
 *
 * - `rencanaSimpan`: bentuk tersimpan dari masukan `simpan`, termasuk kunci perubahan setelah formulir dijawab.
 * - `periksaTerbuka`, `anggotaDariPendaftar`, `sasaranCocok`, `syaratBerlaku`: urutan pemeriksaan `jawab`.
 * - `putuskanIsian`: isian akhir dari masukan `jawab` (pertanyaan bersyarat, wajib, opsi, panjang teks, berkas).
 * - `jalurBerkasJawaban`, `jalurBerkasSah`, `berkasLepas`: nama unik berkas jawaban dan jalur dari dokumen yang boleh dipakai (A-138).
 * - `kabarBerubah`: kabar berubah di antara pembacaan awal `jawab` dan transaksinya (A-139).
 * - `dekodeBerkasJawaban`: berkas base64 (PDF, JPEG, PNG, WebP menurut tanda tangan byte, paling besar 2 MiB).
 * - `rencanaKabarJadwal`: kabar otomatis `sumber: 'jadwal'` untuk geser jadwal (M1).
 */
import { deteksiTipeFoto } from "../berkasFoto.js";
import {
  BATAS,
  ENUM,
  normalFormulirKabar,
  normalTeksPanjang,
  panjangBase64Maks,
  periksaBentukDokumen,
  POLA,
  type FormulirKabar,
  type IsianJawaban,
  type IsianKeluaran,
  type IsianMasukan,
  type JenisPertanyaanPendaftaran,
  type MasukanKabarPenerimaanSimpan,
  type MasukanKabarSimpan,
  type Peran,
  type PertanyaanKabar,
  type SasaranKabar,
  type TipeBerkasJawaban,
} from "../skema.js";

// ---------------------------------------------------------------------------------------------
// Pesan galat (bahasa Indonesia, kontrak bagian 8.13)
// ---------------------------------------------------------------------------------------------

export const GALAT_KABAR_TIDAK_ADA = "Kabar tidak ditemukan.";
export const GALAT_PROGRAM_DIHAPUS = "Program sedang dihapus.";
export const GALAT_JUDUL_PENDEK = `Judul kabar minimal ${BATAS.kabarJudulMin} karakter.`;
export const GALAT_KELAS_SEMINAR = "Program seminar tidak punya kelas; kosongkan filter kelas.";
export const GALAT_KELAS_TIDAK_ADA = "Kelas sasaran tidak ada di program ini.";
export const GALAT_TERKUNCI_PERTANYAAN = "Formulir sudah dijawab; pertanyaan tidak bisa dihapus atau diubah jenisnya.";
export const GALAT_TERKUNCI_WAJIB = "Formulir sudah dijawab; pertanyaan baru tidak boleh wajib.";
export const GALAT_TERKUNCI_KABAR = "Kabar ini sudah dijawab; jenis, waktu mulai, dan syarat sertifikat tidak bisa diubah.";
export const GALAT_SASARAN_SEMPIT = "Kabar ini sudah dijawab; sasarannya hanya bisa diperluas.";
export const GALAT_BELUM_TERBIT = "Kabar ini belum terbit.";
export const GALAT_HAPUS_DIJAWAB = "Kabar yang sudah dijawab tidak bisa dihapus. Tarik kabarnya saja.";
export const GALAT_BUKAN_FORMULIR = "Kabar ini bukan formulir.";
export const GALAT_BUKAN_ANGGOTA = "Formulir ini hanya untuk anggota program yang sudah diterima.";
export const GALAT_DITARIK = "Kabar ini sudah ditarik.";
export const GALAT_BELUM_DIBUKA = "Formulir ini belum dibuka.";
export const GALAT_DITUTUP = "Formulir ini sudah ditutup.";
export const GALAT_BUKAN_SASARAN = "Formulir ini bukan untuk kamu.";
export const GALAT_BELUM_HADIR = "Survei ini hanya untuk peserta yang sudah tercatat hadir.";
export const GALAT_PERTANYAAN_TIDAK_DIKENAL = "Jawaban memuat pertanyaan yang tidak ada di formulir ini.";
export const GALAT_ISIAN_SALAH_JENIS = "Bentuk jawaban tidak sesuai jenis pertanyaannya.";
export const GALAT_OPSI_TIDAK_DIKENAL = "Pilihan jawaban tidak dikenal.";
export const GALAT_SATU_PILIHAN = "Pertanyaan ini hanya boleh dijawab satu pilihan.";
export const GALAT_BERKAS = `Berkas harus PDF, JPG, PNG, atau WebP dengan ukuran paling besar ${BATAS.jawabanBerkasMaksByte / (1024 * 1024)} MB.`;
export const GALAT_NAMA_BERKAS = "Nama berkas tidak valid.";
export const GALAT_BERKAS_TIDAK_ADA = "Berkas tidak ditemukan.";
export const GALAT_PENERIMAAN_SEMINAR = "Program seminar hanya punya pesan penerimaan untuk peserta.";
export const GALAT_PENERIMAAN_LEWAT_PENDAFTARAN = "Pesan penerimaan diubah dari langkah Pendaftaran.";
export const GALAT_PENERIMAAN_KOSONG = "Tulis isi pesannya, misalnya tautan grup WhatsApp.";
export const GALAT_JAWABAN_TIDAK_ADA = "Jawaban tidak ditemukan.";

export const galatWajib = (label: string): string => `Pertanyaan "${label}" wajib diisi.`;
export const galatTeksPanjang = (label: string, maks: number): string => `Jawaban "${label}" maksimal ${maks} karakter.`;

/** Galat keputusan murni sebelum menjadi `HttpsError`. */
export interface GalatKabar {
  kode: "not-found" | "failed-precondition" | "permission-denied" | "invalid-argument";
  pesan: string;
}

// ---------------------------------------------------------------------------------------------
// Id dan jalur
// ---------------------------------------------------------------------------------------------

const RE_ID_KABAR = new RegExp(POLA.idKabar);

/** Id dokumen jawaban satu orang untuk satu kabar. */
export function idJawaban(kabarId: string, uid: string): string {
  return `${kabarId}_${uid}`;
}

/** Token acak di akhir nama berkas jawaban: 20 digit heksadesimal kecil (80 bit, A-138). */
export const RE_ACAK_BERKAS = /^[0-9a-f]{20}$/;

/**
 * Jalur Storage berkas jawaban (hanya server). Dengan `acak` (lolos `RE_ACAK_BERKAS`): `jawaban/{pid}/{uid}/{kabarId}_{qid}_{acak}`,
 * nama unik tiap unggahan sehingga unggahan baru tidak pernah menimpa berkas yang masih dirujuk jawaban (A-138). Tanpa `acak`:
 * nama tetap `jawaban/{pid}/{uid}/{kabarId}_{qid}` dari sebelum A-138, yang tetap dibaca dan dihapus.
 */
export function jalurBerkasJawaban(programId: string, uid: string, kabarId: string, qid: string, acak?: string): string {
  const dasar = `jawaban/${programId}/${uid}/${kabarId}_${qid}`;
  if (acak === undefined) return dasar;
  if (!RE_ACAK_BERKAS.test(acak)) throw new Error("Token acak berkas jawaban tidak valid");
  return `${dasar}_${acak}`;
}

/**
 * `path` dari dokumen jawaban boleh dipakai untuk (program, uid, kabar, pertanyaan) itu: tepat nama tetap lama
 * `jawaban/{pid}/{uid}/{kabarId}_{qid}` atau nama unik `..._{acak}` (A-138). Id sudah diperiksa pemanggil (pola tanpa `/`),
 * dan akhiran hanya heksadesimal, jadi dokumen rusak tidak bisa menunjuk berkas pertanyaan lain, orang lain, atau di luar
 * `jawaban/` (tanpa `..`, tanpa segmen tambahan).
 */
export function jalurBerkasSah(path: unknown, programId: string, uid: string, kabarId: string, qid: string): path is string {
  if (typeof path !== "string") return false;
  const dasar = jalurBerkasJawaban(programId, uid, kabarId, qid);
  if (path === dasar) return true;
  return path.startsWith(`${dasar}_`) && RE_ACAK_BERKAS.test(path.slice(dasar.length + 1));
}

// ---------------------------------------------------------------------------------------------
// Pembantu nilai
// ---------------------------------------------------------------------------------------------

const adalahObjek = (v: unknown): v is Record<string, unknown> => typeof v === "object" && v !== null && !Array.isArray(v);

/** Milidetik dari angka atau objek ber-`toMillis`; null bila bukan waktu. */
export function msDari(v: unknown): number | null {
  if (typeof v === "number") return Number.isFinite(v) ? v : null;
  if (adalahObjek(v) && typeof (v as { toMillis?: unknown }).toMillis === "function") {
    const n = (v as { toMillis: () => number }).toMillis();
    return Number.isFinite(n) ? n : null;
  }
  return null;
}

/** Peran efektif pendaftar: kosong atau hilang dibaca peserta; nilai tak dikenal null (kontrak bagian 4.2). */
export function peranPendaftar(peran: unknown): Peran | null {
  if (peran === undefined || peran === null || peran === "") return "peserta";
  return typeof peran === "string" && (ENUM.peran as readonly string[]).includes(peran) ? (peran as Peran) : null;
}

/** Sasaran tersimpan dari dokumen; bentuk rusak dibaca sebagai "semua". */
export function sasaranDari(v: unknown): SasaranKabar {
  const s = adalahObjek(v) ? v : {};
  const daftar = (x: unknown): string[] => (Array.isArray(x) ? x.filter((y): y is string => typeof y === "string") : []);
  return { peran: daftar(s.peran) as Peran[], kelas: daftar(s.kelas) };
}

// ---------------------------------------------------------------------------------------------
// Sasaran
// ---------------------------------------------------------------------------------------------

export interface Anggota {
  peran: Peran;
  kelas: string | null;
}

/** Anggota diterima dari dokumen pendaftar (bimbel dan seminar); null bila bukan pendaftar diterima atau perannya rusak. */
export function anggotaDariPendaftar(data: Record<string, unknown> | null | undefined): Anggota | null {
  if (!data || data.status !== "diterima") return null;
  const peran = peranPendaftar(data.peran);
  if (peran === null) return null;
  const kelas = peran === "peserta" && typeof data.kelas === "string" ? data.kelas : null;
  return { peran, kelas };
}

/**
 * Apakah anggota termasuk sasaran. Larik kosong = semua. Saringan kelas hanya berlaku untuk peserta (staf tidak punya
 * kelas, jadi tetap termasuk bila perannya cocok); peserta tanpa kelas tidak termasuk sasaran berkelas.
 */
export function sasaranCocok(sasaran: SasaranKabar, anggota: Anggota): boolean {
  if (sasaran.peran.length > 0 && !sasaran.peran.includes(anggota.peran)) return false;
  if (sasaran.kelas.length === 0 || anggota.peran !== "peserta") return true;
  return anggota.kelas !== null && sasaran.kelas.includes(anggota.kelas);
}

/**
 * Survei sertifikat (`formulir.syaratSertifikat`) di seminar hanya untuk peserta yang tercatat hadir (`pendaftar.hadir` berupa
 * objek), karena hanya mereka yang bisa mendapat sertifikat (A-217). Dipakai `jawab`, `hasil` (Belum mengisi), dan gerbang
 * survei `sertifikatBuka`. Kabar lain, bimbel, dan pendaftaran yang tidak ada selalu berlaku.
 */
export function syaratBerlaku(kabar: Record<string, unknown>, pendaftar: Record<string, unknown> | null | undefined): boolean {
  if (!adalahObjek(kabar.formulir) || kabar.formulir.syaratSertifikat !== true) return true;
  return pendaftar?.jenis !== "seminar" || adalahObjek(pendaftar.hadir);
}

/** `baru` tidak mengecualikan siapa pun yang termasuk `lama` (tiap saringan kosong, atau memuat saringan lama yang tidak kosong). */
export function sasaranMeluas(lama: SasaranKabar, baru: SasaranKabar): boolean {
  const lebar = (l: readonly string[], b: readonly string[]) => b.length === 0 || (l.length > 0 && l.every((x) => b.includes(x)));
  return lebar(lama.peran, baru.peran) && lebar(lama.kelas, baru.kelas);
}

// ---------------------------------------------------------------------------------------------
// simpan
// ---------------------------------------------------------------------------------------------

/** Isi kabar dari `simpan` (waktu dalam milidetik; pengendali mengubahnya menjadi Timestamp). */
export interface IsiKabar {
  judul: string;
  isi: string;
  jenis: MasukanKabarSimpan["jenis"];
  popup: boolean;
  mulaiMs: number;
  sampaiMs: number | null;
  sasaran: SasaranKabar;
  formulir: FormulirKabar | null;
}

export type HasilRencanaSimpan = { galat: GalatKabar; isi: null } | { galat: null; isi: IsiKabar };

const salah = (pesan: string, kode: GalatKabar["kode"] = "invalid-argument"): HasilRencanaSimpan => ({ galat: { kode, pesan }, isi: null });

const sama = (a: unknown, b: unknown): boolean => JSON.stringify(a) === JSON.stringify(b);

/** Bagian pertanyaan yang terkunci setelah formulir dijawab (label, keterangan, dan label opsi boleh berubah). */
function intiTerkunci(p: PertanyaanKabar): unknown {
  return [p.id, p.jenis, p.wajib, p.banyak, p.maks, p.tampilJika, p.opsi.map((o) => o.id)];
}

/**
 * Bentuk tersimpan dari masukan `simpan` (sudah lolos `periksaMasukan`). `program` = data program (null untuk kabar umum),
 * `lama` = dokumen kabar yang ada (null bila baru).
 *
 * Judul dan isi dinormalkan (isi: `\r\n` menjadi `\n`, tepi dipangkas). Sasaran diurutkan menurut enum peran dan urutan kelas
 * program; kelas harus ada di program bimbel, dan seminar tidak boleh bersaringan kelas.
 *
 * Bila kabar sudah dijawab (`jumlahJawaban > 0`): jenis, waktu mulai, dan `syaratSertifikat` tetap; pertanyaan lama tetap
 * (urutan, id, jenis, wajib, banyak, maks, tampilJika, id opsi) kecuali label, keterangan, dan label opsinya; pertanyaan
 * baru hanya boleh ditambahkan di akhir dan tidak wajib; sasaran hanya boleh diperluas. Judul, isi, `sampai`, dan `popup`
 * bebas.
 */
export function rencanaSimpan(
  m: MasukanKabarSimpan,
  program: { jenis?: unknown; kelas?: unknown } | null,
  lama: Record<string, unknown> | null,
): HasilRencanaSimpan {
  const judul = m.judul.trim();
  if (judul.length < BATAS.kabarJudulMin) return salah(GALAT_JUDUL_PENDEK);
  const isi = normalTeksPanjang(m.isi);

  const kelasProgram = program !== null && Array.isArray(program.kelas) ? program.kelas.filter((k): k is string => typeof k === "string") : [];
  if (m.sasaran.kelas.length > 0) {
    if (program !== null && program.jenis !== "bimbel") return salah(GALAT_KELAS_SEMINAR);
    if (!m.sasaran.kelas.every((k) => kelasProgram.includes(k))) return salah(GALAT_KELAS_TIDAK_ADA);
  }
  const sasaran: SasaranKabar = {
    peran: ENUM.peran.filter((p) => m.sasaran.peran.includes(p)),
    kelas: kelasProgram.filter((k) => m.sasaran.kelas.includes(k)),
  };
  const formulir = m.formulir === null ? null : normalFormulirKabar(m.formulir);
  const isiBaru: IsiKabar = { judul, isi, jenis: m.jenis, popup: m.popup, mulaiMs: m.mulaiMs, sampaiMs: m.sampaiMs, sasaran, formulir };

  const dijawab = lama !== null && typeof lama.jumlahJawaban === "number" && lama.jumlahJawaban > 0;
  if (!dijawab) return { galat: null, isi: isiBaru };

  const formulirLama = adalahObjek(lama.formulir) ? (lama.formulir as unknown as FormulirKabar) : null;
  if (
    lama.jenis !== m.jenis ||
    msDari(lama.mulai) !== m.mulaiMs ||
    formulirLama === null ||
    formulir === null ||
    formulirLama.syaratSertifikat !== formulir.syaratSertifikat
  ) {
    return salah(GALAT_TERKUNCI_KABAR, "failed-precondition");
  }
  const pLama = Array.isArray(formulirLama.pertanyaan) ? formulirLama.pertanyaan : [];
  const pBaru = formulir.pertanyaan;
  if (pBaru.length < pLama.length) return salah(GALAT_TERKUNCI_PERTANYAAN, "failed-precondition");
  for (let i = 0; i < pLama.length; i++) {
    if (!sama(intiTerkunci(pLama[i] as PertanyaanKabar), intiTerkunci(pBaru[i] as PertanyaanKabar))) {
      return salah(GALAT_TERKUNCI_PERTANYAAN, "failed-precondition");
    }
  }
  for (let i = pLama.length; i < pBaru.length; i++) {
    if ((pBaru[i] as PertanyaanKabar).wajib) return salah(GALAT_TERKUNCI_WAJIB, "failed-precondition");
  }
  if (!sasaranMeluas(sasaranDari(lama.sasaran), sasaran)) return salah(GALAT_SASARAN_SEMPIT, "failed-precondition");
  return { galat: null, isi: isiBaru };
}

// ---------------------------------------------------------------------------------------------
// pesan penerimaan (A-183)
// ---------------------------------------------------------------------------------------------

const AWALAN_PENERIMAAN = "penerimaan-";

/** Id kabar pesan penerimaan satu peran: `penerimaan-<peran>` (tetap, jadi satu per peran per program). */
export function idKabarPenerimaan(peran: Peran): string {
  return `${AWALAN_PENERIMAAN}${peran}`;
}

/** Id ini milik pesan penerimaan (dicadangkan; `simpan` menolaknya). */
export function idPenerimaan(id: string): boolean {
  return id.startsWith(AWALAN_PENERIMAAN);
}

/** Kabar ini tidak boleh dibuat atau diubah lewat `simpan` biasa: id dicadangkan, atau dokumen lama bersumber penerimaan. */
export function simpanDitolakPenerimaan(id: string, lama: Record<string, unknown> | null): boolean {
  return idPenerimaan(id) || lama?.sumber === "penerimaan";
}

/** Isi tersimpan pesan penerimaan: isi kabar biasa ditambah `labelKonfirmasi` di formulir (pengumuman). */
export type HasilRencanaPenerimaan = { galat: GalatKabar; isi: null } | { galat: null; isi: IsiKabar & { formulir: FormulirKabar } };

/**
 * Bentuk tersimpan pesan penerimaan (A-183) dari masukan yang sudah lolos skema: formulir berpopup, tanpa batas selesai,
 * bersasaran satu peran, mulai = waktu dibuat (tetap setelahnya). Kunci setelah dijawab sama dengan `rencanaSimpan`
 * (pertanyaan lama tetap, pertanyaan baru di akhir dan tidak wajib), jadi pengumuman yang sudah dikonfirmasi boleh
 * ditambah pertanyaan tidak wajib, tetapi formulir yang sudah dijawab tidak bisa kembali menjadi pengumuman. Pengumuman
 * (tanpa pertanyaan) wajib berisi, karena popupnya hanya memuat judul, isi, dan tombol konfirmasi (A-217).
 */
export function rencanaPenerimaan(
  m: MasukanKabarPenerimaanSimpan,
  program: { jenis?: unknown; kelas?: unknown },
  lama: Record<string, unknown> | null,
  sekarangMs: number,
): HasilRencanaPenerimaan {
  if (program.jenis !== "bimbel" && m.peran !== "peserta") return { galat: { kode: "invalid-argument", pesan: GALAT_PENERIMAAN_SEMINAR }, isi: null };
  if (lama !== null && lama.sumber !== "penerimaan") return { galat: { kode: "failed-precondition", pesan: GALAT_PENERIMAAN_LEWAT_PENDAFTARAN }, isi: null };
  const mulaiLama = lama === null ? null : msDari(lama.mulai);
  const r = rencanaSimpan(
    {
      aksi: "simpan",
      programId: m.programId,
      id: idKabarPenerimaan(m.peran),
      judul: m.judul,
      isi: m.isi,
      jenis: "formulir",
      popup: true,
      mulaiMs: mulaiLama ?? sekarangMs,
      sampaiMs: null,
      sasaran: { peran: [m.peran], kelas: [] },
      formulir: { pertanyaan: m.pertanyaan, syaratSertifikat: false },
    },
    program,
    lama,
  );
  if (r.galat !== null) return r;
  if (m.pertanyaan.length === 0 && r.isi.isi === "") return { galat: { kode: "invalid-argument", pesan: GALAT_PENERIMAAN_KOSONG }, isi: null };
  const formulir: FormulirKabar = { ...(r.isi.formulir as FormulirKabar) };
  if (m.pertanyaan.length === 0 && m.labelKonfirmasi !== null) formulir.labelKonfirmasi = m.labelKonfirmasi.trim();
  return { galat: null, isi: { ...r.isi, formulir } };
}

// ---------------------------------------------------------------------------------------------
// jawab
// ---------------------------------------------------------------------------------------------

/**
 * Kabar terbuka untuk dijawab: ada dan bukan draf (`not-found`), tidak ditarik, berjenis formulir, dan `mulai <= sekarang <
 * sampai` (`failed-precondition`). Null bila terbuka.
 */
export function periksaTerbuka(kabar: Record<string, unknown> | null, sekarangMs: number): GalatKabar | null {
  if (kabar === null || kabar.status === "draf" || kabar.status === undefined) return { kode: "not-found", pesan: GALAT_KABAR_TIDAK_ADA };
  if (kabar.status === "ditarik") return { kode: "failed-precondition", pesan: GALAT_DITARIK };
  if (kabar.status !== "terbit") return { kode: "not-found", pesan: GALAT_KABAR_TIDAK_ADA };
  if (kabar.jenis !== "formulir" || !adalahObjek(kabar.formulir)) return { kode: "failed-precondition", pesan: GALAT_BUKAN_FORMULIR };
  const mulai = msDari(kabar.mulai);
  if (mulai === null || sekarangMs < mulai) return { kode: "failed-precondition", pesan: GALAT_BELUM_DIBUKA };
  const sampai = msDari(kabar.sampai);
  if (sampai !== null && sekarangMs >= sampai) return { kode: "failed-precondition", pesan: GALAT_DITUTUP };
  return null;
}

/**
 * Bagian formulir yang dibaca pengisian. Dipakai formulir kabar dan pertanyaan pendaftaran (A-165); `gambar` hanya ada di
 * pendaftaran.
 */
export interface FormulirIsian {
  pertanyaan: readonly (Pick<PertanyaanKabar, "id" | "label" | "wajib" | "banyak" | "opsi" | "maks" | "tampilJika"> & {
    jenis: JenisPertanyaanPendaftaran;
  })[];
}

const unggahan = (jenis: string): boolean => jenis === "berkas" || jenis === "gambar";

/**
 * Id pertanyaan yang tampil untuk jawaban pilihan `pilihan`. Pertanyaan tanpa `tampilJika` selalu tampil; pertanyaan bersyarat
 * tampil bila jawaban pertanyaan rujukannya (selalu tidak bersyarat, `galatFormulirKabar`) memuat opsi `nilai`.
 */
export function pertanyaanTampil(formulir: FormulirIsian, pilihan: Readonly<Record<string, readonly string[]>>): Set<string> {
  const tampil = new Set<string>();
  for (const p of formulir.pertanyaan) {
    if (p.tampilJika === null || (pilihan[p.tampilJika.id] ?? []).includes(p.tampilJika.nilai)) tampil.add(p.id);
  }
  return tampil;
}

/** Berkas baru yang sudah didekode dan diperiksa. */
export interface BerkasSiap {
  tipe: TipeBerkasJawaban;
  nama: string;
  ukuran: number;
}

export type HasilIsian =
  | { galat: GalatKabar; isian: null; tulis: null; buang: null }
  | {
      galat: null;
      isian: Record<string, IsianJawaban>;
      /** Pertanyaan berkas yang berkas barunya ditulis ke Storage. */
      tulis: string[];
      /** Pertanyaan berkas yang berkas lamanya dibuang (pertanyaannya kini tersembunyi). */
      buang: string[];
    };

const tolakIsian = (pesan: string): HasilIsian => ({ galat: { kode: "invalid-argument", pesan }, isian: null, tulis: null, buang: null });

/** Berkas tersimpan dari isian lama, bila bentuknya sah. */
function berkasLama(lama: Record<string, unknown> | null, qid: string): IsianJawaban | null {
  const x = lama?.[qid];
  if (!adalahObjek(x) || !adalahObjek(x.berkas)) return null;
  const b = x.berkas;
  if (typeof b.path !== "string" || typeof b.nama !== "string" || typeof b.tipe !== "string" || typeof b.ukuran !== "number") return null;
  return { berkas: { path: b.path, nama: b.nama, tipe: b.tipe as TipeBerkasJawaban, ukuran: b.ukuran } };
}

/**
 * Isian akhir `jawab`. `masukan` = isian teks dan pilihan, `berkasBaru` = berkas baru per pertanyaan berkas (sudah lolos
 * `dekodeBerkasJawaban`), `lama` = isian tersimpan (null bila belum pernah menjawab), `jalur(qid)` = jalur Storage berkas BARU
 * pertanyaan itu (nama unik, A-138); berkas lama yang dipertahankan memakai `path` tersimpannya.
 *
 * Urutan: kunci masukan harus pertanyaan formulir dengan jenis yang cocok (teks lewat `teks`, pilihan lewat `pilihan`, berkas
 * lewat `berkasBaru`); lalu per pertanyaan menurut urutan formulir: yang tersembunyi dibuang (berkas lamanya ikut dibuang),
 * teks dinormalkan dan dibatasi `maks`, pilihan harus opsi pertanyaan itu (satu saja bila tidak `banyak`, disimpan menurut
 * urutan opsi), berkas baru menggantikan yang lama dan tanpa berkas baru yang lama dipertahankan; teks kosong dan pilihan
 * kosong berarti tidak dijawab; pertanyaan wajib yang tampil harus dijawab.
 */
export function putuskanIsian(
  formulir: FormulirIsian,
  masukan: Readonly<Record<string, IsianMasukan>>,
  berkasBaru: Readonly<Record<string, BerkasSiap>>,
  lama: Record<string, unknown> | null,
  jalur: (qid: string) => string,
): HasilIsian {
  const menurutId = new Map(formulir.pertanyaan.map((p) => [p.id, p]));
  for (const [qid, x] of Object.entries(masukan)) {
    const p = menurutId.get(qid);
    if (p === undefined) return tolakIsian(GALAT_PERTANYAAN_TIDAK_DIKENAL);
    const bentuk = Object.hasOwn(x, "pilihan") ? "pilihan" : "teks";
    if (p.jenis !== bentuk) return tolakIsian(GALAT_ISIAN_SALAH_JENIS);
  }
  for (const qid of Object.keys(berkasBaru)) {
    const p = menurutId.get(qid);
    if (p === undefined) return tolakIsian(GALAT_PERTANYAAN_TIDAK_DIKENAL);
    if (!unggahan(p.jenis)) return tolakIsian(GALAT_ISIAN_SALAH_JENIS);
  }

  const pilihanMasuk: Record<string, string[]> = {};
  for (const [qid, x] of Object.entries(masukan)) if ("pilihan" in x) pilihanMasuk[qid] = [...x.pilihan];
  const tampil = pertanyaanTampil(formulir, pilihanMasuk);

  const isian: Record<string, IsianJawaban> = {};
  const tulis: string[] = [];
  const buang: string[] = [];
  for (const p of formulir.pertanyaan) {
    if (!tampil.has(p.id)) {
      if (unggahan(p.jenis) && berkasLama(lama, p.id) !== null) buang.push(p.id);
      continue;
    }
    let dijawab = false;
    if (p.jenis === "teks") {
      const x = masukan[p.id];
      const teks = x !== undefined && "teks" in x ? normalTeksPanjang(x.teks) : "";
      const maks = p.maks ?? BATAS.kabarTeksBawaan;
      if (teks.length > maks) return tolakIsian(galatTeksPanjang(p.label, maks));
      if (teks.length > 0) {
        isian[p.id] = { teks };
        dijawab = true;
      }
    } else if (p.jenis === "pilihan") {
      const dipilih = pilihanMasuk[p.id] ?? [];
      const idOpsi = p.opsi.map((o) => o.id);
      if (!dipilih.every((o) => idOpsi.includes(o))) return tolakIsian(GALAT_OPSI_TIDAK_DIKENAL);
      if (!p.banyak && dipilih.length > 1) return tolakIsian(GALAT_SATU_PILIHAN);
      if (dipilih.length > 0) {
        isian[p.id] = { pilihan: idOpsi.filter((o) => dipilih.includes(o)) };
        dijawab = true;
      }
    } else {
      const baru = berkasBaru[p.id];
      if (baru !== undefined) {
        isian[p.id] = { berkas: { path: jalur(p.id), nama: baru.nama, tipe: baru.tipe, ukuran: baru.ukuran } };
        tulis.push(p.id);
        dijawab = true;
      } else {
        const tersimpan = berkasLama(lama, p.id);
        if (tersimpan !== null) {
          isian[p.id] = tersimpan;
          dijawab = true;
        }
      }
    }
    if (p.wajib && !dijawab) return tolakIsian(galatWajib(p.label));
  }
  return { galat: null, isian, tulis, buang };
}

/**
 * Berkas lama yang dilepas jawaban baru: jalur `berkas.path` di isian `lama` yang tidak dirujuk lagi oleh isian `baru` (berkasnya
 * diganti unggahan baru, atau pertanyaannya kini tersembunyi). Hanya jalur yang lolos `sah(qid, path)` (`jalurBerkasSah`); jalur
 * rusak dilewati dan tersapu kaskade per uid. `jawab` menghapusnya SETELAH transaksi tersimpan (A-138).
 */
export function berkasLepas(
  lama: Record<string, unknown> | null,
  baru: Readonly<Record<string, IsianJawaban>>,
  sah: (qid: string, path: string) => boolean,
): string[] {
  const dirujuk = new Set<string>();
  for (const x of Object.values(baru)) if ("berkas" in x) dirujuk.add(x.berkas.path);
  const lepas: string[] = [];
  for (const qid of Object.keys(lama ?? {})) {
    const b = berkasLama(lama, qid);
    if (b === null || !("berkas" in b)) continue;
    const path = b.berkas.path;
    if (!dirujuk.has(path) && !lepas.includes(path) && sah(qid, path)) lepas.push(path);
  }
  return lepas;
}

/**
 * Kabar berubah di antara pembacaan awal `jawab` dan transaksinya (A-139): status, `diperbarui` (setiap `simpan`, `terbit`, dan
 * `tarik` mengisinya), atau formulir berbeda. `jumlahJawaban` sengaja tidak dibandingkan: kiriman pertama anggota lain
 * menaikkannya tanpa mengubah formulir.
 */
export function kabarBerubah(awal: Record<string, unknown>, kini: Record<string, unknown>): boolean {
  return awal.status !== kini.status || msDari(awal.diperbarui) !== msDari(kini.diperbarui) || !sama(awal.formulir ?? null, kini.formulir ?? null);
}

// ---------------------------------------------------------------------------------------------
// Berkas jawaban
// ---------------------------------------------------------------------------------------------

const TANDA_PDF = [0x25, 0x50, 0x44, 0x46, 0x2d]; // "%PDF-"

/** Tipe berkas menurut tanda tangan byte: PDF (`%PDF-`), atau JPEG, PNG, WebP (`deteksiTipeFoto`); null bila lain. */
export function deteksiTipeBerkas(byte: Uint8Array | null | undefined): TipeBerkasJawaban | null {
  if (!(byte instanceof Uint8Array)) return null;
  if (byte.length >= TANDA_PDF.length && TANDA_PDF.every((x, i) => byte[i] === x)) return "application/pdf";
  return deteksiTipeFoto(byte);
}

/** Nama berkas tampilan: dipangkas, 1..200 karakter, tanpa karakter kendali. Null bila tidak sah. */
export function normalNamaBerkas(nama: unknown): string | null {
  if (typeof nama !== "string") return null;
  const n = nama.normalize("NFC").trim();
  if (n.length === 0 || n.length > BATAS.jawabanBerkasNamaMaks) return null;
  // eslint-disable-next-line no-control-regex
  if (/[\u0000-\u001f\u007f]/.test(n)) return null;
  return n;
}

export type HasilDekodeBerkas = { galat: null; byte: Buffer; tipe: TipeBerkasJawaban } | { galat: string; byte: null; tipe: null };

const gagalBerkas: HasilDekodeBerkas = { galat: GALAT_BERKAS, byte: null, tipe: null };

/**
 * Dekode berkas base64 dari klien (aturan sama dengan foto formal, `dekodeFotoBase64`): teks base64 baku kanonik tanpa
 * awalan `data:`, panjangnya diperiksa SEBELUM decode, hasil 1..`BATAS.jawabanBerkasMaksByte` byte, dan tanda tangan byte
 * harus sama dengan `tipe` yang dinyatakan.
 */
export function dekodeBerkasJawaban(str: unknown, tipe: unknown): HasilDekodeBerkas {
  if (typeof str !== "string" || str.length === 0) return gagalBerkas;
  if (str.length > panjangBase64Maks(BATAS.jawabanBerkasMaksByte)) return gagalBerkas;
  if (/^\s*data:/i.test(str)) return gagalBerkas;
  if (str.length % 4 !== 0 || !/^[A-Za-z0-9+/]+={0,2}$/.test(str)) return gagalBerkas;
  const byte = Buffer.from(str, "base64");
  if (byte.toString("base64") !== str) return gagalBerkas;
  if (byte.length === 0 || byte.length > BATAS.jawabanBerkasMaksByte) return gagalBerkas;
  const terdeteksi = deteksiTipeBerkas(byte);
  if (terdeteksi === null || terdeteksi !== tipe) return gagalBerkas;
  return { galat: null, byte, tipe: terdeteksi };
}

/** Keluaran `ambilBerkas`/`ambilBerkasJawaban`; null bila byte bukan berkas sah (tipe dibaca ulang dari tanda tangan byte). */
export function keluaranBerkas(byte: Uint8Array, nama: string): { tipe: TipeBerkasJawaban; base64: string; nama: string } | null {
  const tipe = deteksiTipeBerkas(byte);
  if (tipe === null || byte.length > BATAS.jawabanBerkasMaksByte) return null;
  const namaSah = normalNamaBerkas(nama) ?? "berkas";
  return { tipe, base64: Buffer.from(byte.buffer, byte.byteOffset, byte.byteLength).toString("base64"), nama: namaSah };
}

// ---------------------------------------------------------------------------------------------
// hasil
// ---------------------------------------------------------------------------------------------

/** Isian tersimpan untuk keluaran `hasil`: berkas tanpa `path`; butir yang bentuknya rusak dilewati. */
export function isianKeluaran(isian: unknown): Record<string, IsianKeluaran> {
  const hasil: Record<string, IsianKeluaran> = {};
  if (!adalahObjek(isian)) return hasil;
  for (const [qid, x] of Object.entries(isian)) {
    if (!/^[a-z0-9]{1,12}$/.test(qid) || !adalahObjek(x)) continue;
    if (typeof x.teks === "string" && x.teks.length > 0 && x.teks.length <= BATAS.kabarTeksMaks) hasil[qid] = { teks: x.teks };
    else if (Array.isArray(x.pilihan) && x.pilihan.length > 0 && x.pilihan.every((o) => typeof o === "string")) {
      hasil[qid] = { pilihan: [...new Set(x.pilihan as string[])].slice(0, BATAS.kabarOpsiMaks) };
    } else {
      const b = berkasLama({ [qid]: x }, qid);
      if (b !== null && "berkas" in b) hasil[qid] = { berkas: { nama: b.berkas.nama, tipe: b.berkas.tipe, ukuran: b.berkas.ukuran } };
    }
  }
  return hasil;
}

// ---------------------------------------------------------------------------------------------
// Kabar otomatis dari jadwal (dipakai geserJadwal, M1)
// ---------------------------------------------------------------------------------------------

export interface MasukanKabarJadwal {
  /** Pertemuan yang digeser: `{kelas}_{mapel}_{fase}`. */
  pertemuanId: string;
  judul: string;
  isi: string;
  sekarangMs: number;
  /** Kabar tidak lagi tampil sebagai baru setelah waktu ini (mis. selesai pertemuan); null = tanpa batas. */
  sampaiMs?: number | null;
}

/** Dokumen kabar otomatis dengan waktu dalam milidetik (`mulaiMs` dan seterusnya); penulis mengubahnya menjadi Timestamp. */
export interface RencanaKabarJadwal {
  id: string;
  data: {
    judul: string;
    isi: string;
    jenis: "info";
    popup: false;
    mulai: number;
    sampai: number | null;
    status: "terbit";
    sasaran: SasaranKabar;
    formulir: null;
    sumber: "jadwal";
    rujukan: string;
    jumlahJawaban: 0;
    dibuat: number;
    diperbarui: number;
    terbitPada: number;
  };
}

/**
 * Kabar program otomatis untuk jadwal yang digeser: info terbit tanpa popup, sasaran kelas pertemuan itu (peran kosong: tim
 * pengajar ikut menerima), `sumber: 'jadwal'`, `rujukan: pertemuanId`. Id `jadwal-{pertemuanId dengan - }-{sekarangMs}`:
 * satu kabar per pergeseran. Melempar `Error` bila hasilnya tidak lolos skema (judul 3..120 setelah dipangkas, isi <= 5000).
 */
export function rencanaKabarJadwal(m: MasukanKabarJadwal): RencanaKabarJadwal {
  const bagian = /^([A-Za-z0-9]{1,10})_([a-z0-9]{1,12})_([0-9]{1,2})$/.exec(m.pertemuanId);
  if (!bagian) throw new Error("pertemuanId tidak valid");
  const id = `jadwal-${m.pertemuanId.replace(/_/g, "-")}-${m.sekarangMs}`;
  if (!RE_ID_KABAR.test(id)) throw new Error("Id kabar jadwal tidak valid");
  const data: RencanaKabarJadwal["data"] = {
    judul: m.judul.trim(),
    isi: normalTeksPanjang(m.isi),
    jenis: "info",
    popup: false,
    mulai: m.sekarangMs,
    sampai: m.sampaiMs ?? null,
    status: "terbit",
    sasaran: { peran: [], kelas: [bagian[1] as string] },
    formulir: null,
    sumber: "jadwal",
    rujukan: m.pertemuanId,
    jumlahJawaban: 0,
    dibuat: m.sekarangMs,
    diperbarui: m.sekarangMs,
    terbitPada: m.sekarangMs,
  };
  const galat = periksaBentukDokumen("kabar", data, id);
  if (galat.length > 0) throw new Error(`Kabar jadwal tidak sah: ${galat[0]}`);
  return { id, data };
}
