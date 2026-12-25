/**
 * Penilaian soal. Modul ini murni (tanpa Firebase) supaya mudah diuji.
 *
 * Tipe soal mengikuti bentuk soal UTBK-SNBT:
 * - `pg`     pilihan ganda, satu jawaban (A-E)
 * - `pgk`    pilihan ganda kompleks, bisa lebih dari satu jawaban
 * - `bs`     pilihan majemuk kompleks berbentuk tabel, tiap pernyataan punya dua pilihan
 *            (Benar/Salah, Ya/Tidak, Sesuai/Tidak Sesuai, ...)
 * - `isian`  isian singkat berupa angka, kata, atau frasa
 *
 * Seperti UTBK, setiap soal bernilai 1 jika benar dan 0 jika salah atau kosong, tanpa nilai minus.
 * Soal `pgk` dan `bs` dianggap benar hanya jika seluruh bagiannya benar.
 */

export type TipeSoal = "pg" | "pgk" | "bs" | "isian";

export interface Opsi {
  id: string;
  teks: string;
}

export interface KunciIsian {
  jawaban: string[];
  numerik: boolean;
  toleransi?: number;
}

export type Kunci = string | string[] | Record<string, boolean> | KunciIsian;
export type Jawaban = string | string[] | Record<string, boolean>;

export interface Soal {
  id: string;
  subtesId: string;
  urutan: number;
  tipe: TipeSoal;
  stimulusId?: string | null;
  teks: string;
  opsi?: Opsi[];
  pernyataan?: Opsi[];
  labelBs?: string[];
  kunci: Kunci;
  pembahasan?: string;
}

/**
 * Aturan membaca isian yang dicatat di `pengerjaan.aturanIsian` saat subtes dimulai atau dibuka ulang (A-221). Pengerjaan tanpa
 * kolom itu dinilai dengan aturan 1 (`keAngkaLama`, `normalTeksLama`) selamanya, supaya skor yang sudah keluar tidak berubah
 * saat dihitung ulang. Hanya kunci angka yang tidak dikenal aturan 1 dibaca dengan aturan 2, karena dengan aturan 1 kunci itu tidak
 * pernah bisa dijawab benar.
 */
export const ATURAN_ISIAN = 2;

/** Kolom isian di layar paling banyak 100 karakter. Yang jauh lebih panjang langsung salah, tanpa dibaca. */
const ISIAN_MAKS = 200;
/** Soal paling banyak punya 20 pilihan. */
const PILIHAN_MAKS = 20;

const TAK_TERLIHAT = /[\u00AD\u200B-\u200D\u2060\uFEFF]/g;
/** Semua bentuk tanda hubung, tanda pisah, dan minus. */
const HUBUNG = /[\u2010-\u2015\u2212\uFE58\uFE63\uFF0D]/g;
const PETIK = /[\u0060\u00B4\u02BB\u02BC\u2018-\u201B\u2032\uFF07]/g;
const PETIK_GANDA = /[\u201C-\u201F\u2033\uFF02]/g;

/** Satu bilangan tanpa garis miring. */
function bacaBilangan(s: string): number[] {
  const m = /^([+-]?) ?(.+)$/.exec(s);
  if (m === null) return [];
  const tanda = m[1] === "-" ? -1 : 1;
  const t = m[2];
  const nilai = (x: string) => [tanda * Number(x)];
  if (/^\d+$/.test(t)) return nilai(t);
  // Titik dengan tepat tiga angka di belakangnya bisa berarti ribuan atau desimal.
  if (/^[1-9]\d{0,2}\.\d{3}$/.test(t)) return [...nilai(t.replace(".", "")), ...nilai(t)];
  if (/^[1-9]\d{0,2}((\.\d{3})+|( \d{3})+)(,\d+)?$/.test(t)) return nilai(t.replace(/[ .]/g, "").replace(",", "."));
  if (/^\d*[.,]\d+$/.test(t)) return nilai(t.replace(",", "."));
  return [];
}

/**
 * Semua angka yang mungkin dimaksud `s` (aturan isian 2): tidak ada bila tidak terbaca, dua untuk "1.250" (1250 atau 1,25), satu
 * untuk selebihnya. Menerima ribuan bertitik atau berspasi, desimal berkoma atau bertitik, pecahan ("3/4"), dan pecahan
 * campuran ("3 1/2"). Kembarannya `bacaAngkaIsian` di apps/portal/lib/util/angka_isian.dart; vektor ujinya satu berkas.
 */
export function bacaAngka(s: string): number[] {
  if (s.length > ISIAN_MAKS) return [];
  const t = s
    .replace(TAK_TERLIHAT, "")
    .replace(HUBUNG, "-")
    // Papan ketik ponsel mengganti tiga titik dengan satu tanda.
    .replace(/\u2026/g, "...")
    .trim()
    .replace(/\s+/g, " ")
    .replace(/ ?([/.,]) ?/g, "$1")
    // Desimal yang tidak berhenti biasa ditulis "0,333...".
    .replace(/([.,]\d+)\.{2,}$/, "$1")
    .replace(/[.,]$/, "");
  const campuran = /^([+-]?) ?(\d+) (\d+)\/(\d+)$/.exec(t);
  if (campuran !== null) {
    const [bulat, atas, bawah] = campuran.slice(2).map(Number);
    return bawah > 0 && atas < bawah ? [(campuran[1] === "-" ? -1 : 1) * (bulat + atas / bawah)] : [];
  }
  const bagian = t.split("/");
  if (bagian.length > 2) return [];
  const atas = bacaBilangan(bagian[0]);
  if (bagian.length === 1) return atas;
  const bawah = bacaBilangan(bagian[1]);
  if (atas.length === 0 || bawah.length === 0) return [];
  // "2.500/1.250" ditulis dengan satu cara: kedua sisinya ribuan, atau kedua sisinya desimal. Hasil baginya sama, jadi cukup dihitung
  // sekali; pembulatan membuat hasil keduanya bisa berbeda di angka terakhir.
  const cara = atas.length === bawah.length ? 1 : 2;
  const hasil = new Set<number>();
  for (let i = 0; i < cara; i++) {
    const b = bawah[i] ?? bawah[0];
    if (b !== 0) hasil.add((atas[i] ?? atas[0]) / b);
  }
  return [...hasil];
}

/**
 * Isian kata yang siap dibandingkan (aturan isian 2). Papan ketik ponsel mengganti petik dan tanda hubung lalu menambah titik
 * sendiri, jadi bentuk tanda itu, spasi berlebih, huruf besar, tanda baca di tepi, dan petik yang membungkus seluruh jawaban
 * tidak dibedakan. "!" dan "?" dibiarkan, karena "5!" bukan 5.
 */
export function normalTeks(s: string): string {
  const t = s
    .replace(TAK_TERLIHAT, "")
    // Sebelum NFKC, yang mengubah aksen lepas menjadi spasi.
    .replace(PETIK, "'")
    .replace(PETIK_GANDA, '"')
    .normalize("NFKC")
    .replace(HUBUNG, "-")
    .toLowerCase()
    .replace(/\s+/g, " ")
    .trim();
  const tanpaTepi = (x: string) => x.replace(/^[\s.,;:]+/, "").replace(/[\s.,;:]+$/, "");
  return tanpaTepi(tanpaTepi(t).replace(/^(["'])(.+)\1$/, "$2")) || t;
}

/** Aturan isian 1, dibekukan. */
export function normalTeksLama(s: string): string {
  return s.normalize("NFKC").trim().toLowerCase().replace(/\s+/g, " ");
}

/**
 * Aturan isian 1, dibekukan. Ubah isian menjadi angka. Menerima koma desimal ("2,5"), titik desimal ("2.5"),
 * titik ribuan bersama koma desimal ("1.250,5"), dan pecahan ("3/4").
 */
export function keAngkaLama(s: string): number | null {
  const t = s.trim().replace(/\s+/g, "");
  if (t === "") return null;

  const pecahan = /^([+-]?[\d.,]+)\/([+-]?[\d.,]+)$/.exec(t);
  if (pecahan) {
    const a = keAngkaLama(pecahan[1]);
    const b = keAngkaLama(pecahan[2]);
    if (a === null || b === null || b === 0) return null;
    return a / b;
  }

  let angka = t;
  if (angka.includes(".") && angka.includes(",")) {
    angka = angka.replace(/\./g, "").replace(",", ".");
  } else if (angka.includes(",")) {
    angka = angka.replace(",", ".");
  }
  if (!/^[+-]?(\d+(\.\d*)?|\.\d+)$/.test(angka)) return null;
  const hasil = Number(angka);
  return Number.isFinite(hasil) ? hasil : null;
}

function samaHimpunan(a: string[], b: string[]): boolean {
  const x = new Set(a);
  const y = new Set(b);
  if (x.size !== y.size) return false;
  for (const v of x) if (!y.has(v)) return false;
  return true;
}

/** Isian cocok dengan salah satu kunci. Untuk angka, cukup satu bacaan jawaban yang sama dengan satu bacaan kunci. */
function isianCocok(kunci: KunciIsian, jawaban: string, lama: boolean): boolean {
  if (kunci.numerik) {
    const bacaLama = (s: string) => [keAngkaLama(s)].filter((x) => x !== null);
    const bacaKunci = (s: string) => {
      // Editor menerima kunci yang terbaca dengan aturan 2. Kunci tryout lama yang diperbaiki menjadi "1.250.000" atau minus dari Word
      // tidak dikenal aturan 1, dan tanpa ini semua jawabannya dinilai salah.
      const angka = lama ? bacaLama(s) : [];
      return angka.length > 0 ? angka : bacaAngka(s);
    };
    const selisih = Math.abs(kunci.toleransi ?? 0) + 1e-9;
    const x = lama ? bacaLama(jawaban) : bacaAngka(jawaban);
    return x.length > 0 && kunci.jawaban.some((k) => bacaKunci(k).some((y) => x.some((v) => Math.abs(v - y) <= selisih)));
  }
  const normal = lama ? normalTeksLama : normalTeks;
  const teks = normal(jawaban);
  return kunci.jawaban.some((k) => normal(k) === teks);
}

/**
 * Apakah jawaban untuk satu soal benar. Jawaban kosong atau formatnya tidak cocok dianggap salah. `aturan` adalah
 * `aturanIsian` milik pengerjaannya (lihat `ATURAN_ISIAN`).
 */
export function jawabanBenar(soal: Pick<Soal, "tipe" | "kunci" | "pernyataan">, jawaban: unknown, aturan: number | undefined): boolean {
  if (jawaban === undefined || jawaban === null) return false;

  switch (soal.tipe) {
    case "pg":
      return typeof jawaban === "string" && jawaban === soal.kunci;

    case "pgk": {
      if (!Array.isArray(jawaban) || jawaban.length > PILIHAN_MAKS || !Array.isArray(soal.kunci)) return false;
      if (!jawaban.every((v) => typeof v === "string")) return false;
      return jawaban.length > 0 && samaHimpunan(jawaban as string[], soal.kunci as string[]);
    }

    case "bs": {
      if (typeof jawaban !== "object" || Array.isArray(jawaban)) return false;
      const kunci = soal.kunci as Record<string, boolean>;
      const isi = jawaban as Record<string, unknown>;
      const ids = soal.pernyataan?.map((p) => p.id) ?? Object.keys(kunci);
      return ids.length > 0 && ids.every((id) => typeof isi[id] === "boolean" && isi[id] === kunci[id]);
    }

    case "isian": {
      if (typeof jawaban !== "string" || jawaban.length > ISIAN_MAKS || jawaban.trim() === "") return false;
      const kunci = soal.kunci as KunciIsian;
      if (!kunci || !Array.isArray(kunci.jawaban)) return false;
      return isianCocok(kunci, jawaban, (aturan ?? 1) < 2);
    }

    default:
      return false;
  }
}

/** Apakah peserta tidak mengisi apa pun. Tabel yang baru terisi sebagian bukan kosong, tetapi salah. */
export function jawabanKosong(jawaban: unknown): boolean {
  if (jawaban === undefined || jawaban === null) return true;
  if (typeof jawaban === "string") return jawaban.trim() === "";
  return typeof jawaban === "object" && Object.keys(jawaban).length === 0;
}

export interface HasilSubtes {
  benar: number;
  jumlah: number;
  /** Tidak dijawab. Salah = jumlah - benar - kosong. */
  kosong: number;
  /** soalId -> benar/salah */
  rincian: Record<string, boolean>;
}

export function nilaiSubtes(soal: Soal[], jawaban: Record<string, unknown>, aturan: number | undefined): HasilSubtes {
  const rincian: Record<string, boolean> = {};
  let benar = 0;
  let kosong = 0;
  for (const s of soal) {
    const ok = jawabanBenar(s, jawaban[s.id], aturan);
    rincian[s.id] = ok;
    if (ok) benar++;
    else if (jawabanKosong(jawaban[s.id])) kosong++;
  }
  return { benar, jumlah: soal.length, kosong, rincian };
}

/** Skor terendah pada skala UTBK, sama dengan lembar kosong. */
const SKOR_MIN = 200;

/**
 * Skor berbobot tingkat kesulitan, skala 200-1000 seperti laporan UTBK.
 *
 * Ini bukan IRT resmi. Bobot soal dihitung dari proporsi peserta yang menjawab benar (p):
 * bobot = 0,1 + 0,9 x (1 - p). Soal yang jarang dijawab benar berbobot lebih besar.
 *
 * @param rincianPeserta daftar rincian benar/salah per peserta untuk satu subtes
 * @param soalIds soal pada subtes itu
 * @returns skor per peserta (urutan sama dengan input) dan bobot per soal
 */
export function skorBerbobot(
  rincianPeserta: Record<string, boolean>[],
  soalIds: string[],
): { skor: number[]; bobot: Record<string, number>; proporsi: Record<string, number> } {
  const n = rincianPeserta.length;
  const bobot: Record<string, number> = {};
  const proporsi: Record<string, number> = {};
  for (const id of soalIds) {
    const benar = rincianPeserta.filter((r) => r[id] === true).length;
    const p = n === 0 ? 0 : benar / n;
    proporsi[id] = p;
    bobot[id] = 0.1 + 0.9 * (1 - p);
  }
  const total = soalIds.reduce((s, id) => s + bobot[id], 0);
  const skor = rincianPeserta.map((r) => {
    if (total === 0) return SKOR_MIN;
    const nilai = soalIds.reduce((s, id) => s + (r[id] ? bobot[id] : 0), 0);
    return Math.round((SKOR_MIN + (800 * nilai) / total) * 100) / 100;
  });
  return { skor, bobot, proporsi };
}

/**
 * Rata-rata skor seluruh subtes tryout. Subtes yang tidak dikerjakan bernilai 200, supaya peserta
 * yang hanya mengerjakan sebagian tidak mengungguli peserta yang mengerjakan semuanya.
 *
 * @returns null jika peserta belum menyelesaikan satu subtes pun
 */
export function skorRataSesi(subtesIds: string[], hasil: Record<string, { skor?: number }>): number | null {
  if (subtesIds.length === 0 || Object.keys(hasil).length === 0) return null;
  const total = subtesIds.reduce((s, id) => s + (hasil[id]?.skor ?? SKOR_MIN), 0);
  return Math.round((total / subtesIds.length) * 100) / 100;
}

/**
 * Acak urutan soal, tetapi soal yang memakai stimulus (bacaan) yang sama tetap berdampingan,
 * seperti soal berbasis teks di UTBK.
 */
export function acakSoal<T extends Pick<Soal, "id" | "stimulusId">>(soal: T[], acak: () => number = Math.random): T[] {
  const kelompok: T[][] = [];
  const indeks = new Map<string, number>();
  for (const s of soal) {
    const kunci = s.stimulusId ? `stimulus:${s.stimulusId}` : `soal:${s.id}`;
    const i = indeks.get(kunci);
    if (i === undefined) {
      indeks.set(kunci, kelompok.length);
      kelompok.push([s]);
    } else {
      kelompok[i].push(s);
    }
  }
  for (let i = kelompok.length - 1; i > 0; i--) {
    const j = Math.floor(acak() * (i + 1));
    [kelompok[i], kelompok[j]] = [kelompok[j], kelompok[i]];
  }
  return kelompok.flat();
}

export function acakDaftar<T>(daftar: T[], acak: () => number = Math.random): T[] {
  const hasil = [...daftar];
  for (let i = hasil.length - 1; i > 0; i--) {
    const j = Math.floor(acak() * (i + 1));
    [hasil[i], hasil[j]] = [hasil[j], hasil[i]];
  }
  return hasil;
}
