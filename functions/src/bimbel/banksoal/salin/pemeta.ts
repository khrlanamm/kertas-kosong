// Pemeta butir bank soal ke dokumen soal dan stimulus tryout (kontrak bagian 4.14 dan 8.8). Modul MURNI: tanpa Firebase.
//
// Bentuk dokumen hasil sama persis dengan yang ditulis editor tryout (`Soal.keMap()` dan `Stimulus.keMap()` di
// apps/portal/lib/data/model.dart), dan kunci diperiksa menurut semantik `penilaian.ts` supaya soal salinan dinilai benar oleh
// `mulaiSubtes` dan `kumpulkanSubtes`.
import { createHash } from "node:crypto";
import { bacaAngka } from "../../../penilaian.js";
import { BATAS, ENUM } from "../../skema.js";

/** Alasan yang dilaporkan di keluaran `dilewati` (bahasa Indonesia pendek). */
export const ALASAN = {
  sudahDisalin: "Sudah disalin ke tryout ini.",
  idPanjang: "Id soal terlalu panjang.",
  bentuk: "Bentuk soal tidak sah.",
  tipe: "Tipe soal tidak dikenal.",
  teks: "Teks soal kosong.",
  opsi: "Pilihan jawaban belum lengkap.",
  pernyataan: "Pernyataan belum lengkap.",
  kunciPg: "Kunci harus salah satu pilihan jawaban.",
  kunciPgk: "Kunci harus berupa daftar pilihan jawaban tanpa duplikat.",
  kunciBs: "Kunci harus benar atau salah untuk setiap pernyataan.",
  kunciIsian: "Kunci isian belum lengkap.",
  kunciIsianAngka: "Kunci isian angka harus angka yang jelas, tanpa titik ribuan.",
  bacaan: "Bacaan pendukung tidak sah.",
} as const;

export type TipeButir = (typeof ENUM.tipeSoal)[number];

export interface OpsiButir {
  id: string;
  teks: string;
}
export interface KunciIsianButir {
  jawaban: string[];
  numerik: boolean;
  toleransi: number;
}
export type KunciButir = string | string[] | Record<string, boolean> | KunciIsianButir;
export interface BacaanButir {
  judul: string;
  teks: string;
}

/** Isi satu butir bank yang sudah diperiksa dan dinormalkan (teks dipangkas seperti editor tryout). */
export interface ButirBank {
  tipe: TipeButir;
  teks: string;
  /** Hanya `pg` dan `pgk`; selain itu kosong. */
  opsi: OpsiButir[];
  /** Hanya `bs`; selain itu kosong. */
  pernyataan: OpsiButir[];
  labelBs: [string, string];
  kunci: KunciButir;
  pembahasan: string;
  bacaan: BacaanButir | null;
  /** Kosong bila tidak berkelompok. */
  kelompok: string;
}

export type HasilValidasi = { ok: true; butir: ButirBank } | { ok: false; alasan: string };

/** Dokumen `ujian/{id}/soal/{soalId}` (urutan kolom sama dengan `Soal.keMap()`). Alias tipe, supaya cocok dengan `DocumentData`. */
export type DokSoalTryout = {
  subtesId: string;
  urutan: number;
  tipe: TipeButir;
  stimulusId: string | null;
  teks: string;
  opsi: OpsiButir[];
  pernyataan: OpsiButir[];
  labelBs: string[];
  kunci: KunciButir;
  pembahasan: string;
};

/** Dokumen `ujian/{id}/stimulus/{id}` (sama dengan `Stimulus.keMap()`). */
export type DokStimulusTryout = {
  subtesId: string;
  judul: string;
  teks: string;
};

const LABEL_BAWAAN: readonly [string, string] = ["Benar", "Salah"];

const adalahObjek = (v: unknown): v is Record<string, unknown> => typeof v === "object" && v !== null && !Array.isArray(v);
const sah = (butir: ButirBank): HasilValidasi => ({ ok: true, butir });
const tolak = (alasan: string): HasilValidasi => ({ ok: false, alasan });

function bacaDaftar(v: unknown): OpsiButir[] | null {
  if (!Array.isArray(v)) return null;
  const hasil: OpsiButir[] = [];
  const terlihat = new Set<string>();
  for (const x of v) {
    if (!adalahObjek(x) || typeof x.id !== "string" || x.id === "" || typeof x.teks !== "string" || terlihat.has(x.id)) return null;
    terlihat.add(x.id);
    hasil.push({ id: x.id, teks: x.teks.trim() });
  }
  return hasil;
}

/** Dua label kolom soal tabel; selain dua teks tak kosong, kembali ke Benar/Salah (seperti `Soal.dariDok`). */
function bacaLabel(v: unknown): [string, string] {
  if (Array.isArray(v) && v.length === 2 && v.every((x) => typeof x === "string" && x.trim() !== "")) {
    return [(v[0] as string).trim(), (v[1] as string).trim()];
  }
  return [LABEL_BAWAAN[0], LABEL_BAWAAN[1]];
}

/** `null` = tanpa bacaan (kosong atau tak ada); `"tidakSah"` = bentuk salah. */
function bacaBacaan(v: unknown): BacaanButir | null | "tidakSah" {
  if (v === undefined || v === null) return null;
  if (!adalahObjek(v) || typeof v.judul !== "string" || typeof v.teks !== "string") return "tidakSah";
  const judul = v.judul.trim();
  const teks = v.teks.trim();
  return judul === "" && teks === "" ? null : { judul, teks };
}

/**
 * Periksa satu dokumen `bank_soal` dan normalkan. Aturannya sama dengan `Soal.periksa()` di editor tryout dan dengan
 * `jawabanBenar` di `penilaian.ts`:
 * - `pg`: minimal dua pilihan berteks, kunci = id pilihan yang ada.
 * - `pgk`: pilihan sama, kunci = daftar id pilihan yang ada, tak kosong, tanpa duplikat.
 * - `bs`: minimal satu pernyataan berteks, kunci = peta tepat satu boolean untuk setiap pernyataan.
 * - `isian`: kunci `{jawaban[], numerik}`; minimal satu jawaban tak kosong (untuk `numerik`, semuanya angka dengan tepat satu
 *   bacaan).
 */
export function validasiButir(data: unknown): HasilValidasi {
  if (!adalahObjek(data)) return tolak(ALASAN.bentuk);
  const tipe = data.tipe;
  if (typeof tipe !== "string" || !(ENUM.tipeSoal as readonly string[]).includes(tipe)) return tolak(ALASAN.tipe);
  if (typeof data.teks !== "string" || data.teks.trim() === "") return tolak(ALASAN.teks);
  const pembahasan = data.pembahasan ?? "";
  const kelompok = data.kelompok ?? "";
  if (typeof pembahasan !== "string" || typeof kelompok !== "string") return tolak(ALASAN.bentuk);
  const bacaan = bacaBacaan(data.stimulus);
  if (bacaan === "tidakSah") return tolak(ALASAN.bacaan);
  const dasar = { teks: data.teks.trim(), pembahasan: pembahasan.trim(), bacaan, kelompok: kelompok.trim() };
  const kunciMentah = data.kunci;

  switch (tipe as TipeButir) {
    case "pg":
    case "pgk": {
      const opsi = bacaDaftar(data.opsi);
      if (opsi === null || opsi.length < 2 || opsi.some((o) => o.teks === "")) return tolak(ALASAN.opsi);
      const ids = new Set(opsi.map((o) => o.id));
      const umum = { ...dasar, opsi, pernyataan: [], labelBs: bacaLabel(undefined) };
      if (tipe === "pg") {
        if (typeof kunciMentah !== "string" || !ids.has(kunciMentah)) return tolak(ALASAN.kunciPg);
        return sah({ ...umum, tipe: "pg", kunci: kunciMentah });
      }
      if (
        !Array.isArray(kunciMentah) ||
        kunciMentah.length < 1 ||
        !kunciMentah.every((x) => typeof x === "string" && ids.has(x)) ||
        new Set(kunciMentah).size !== kunciMentah.length
      ) {
        return tolak(ALASAN.kunciPgk);
      }
      // Urutan kunci mengikuti urutan pilihan, seperti editor tryout.
      const dipilih = new Set<unknown>(kunciMentah);
      return sah({ ...umum, tipe: "pgk", kunci: opsi.map((o) => o.id).filter((id) => dipilih.has(id)) });
    }
    case "bs": {
      const pernyataan = bacaDaftar(data.pernyataan);
      if (pernyataan === null || pernyataan.length < 1 || pernyataan.some((p) => p.teks === "")) return tolak(ALASAN.pernyataan);
      if (!adalahObjek(kunciMentah)) return tolak(ALASAN.kunciBs);
      const peta = kunciMentah;
      const lengkap =
        Object.keys(peta).length === pernyataan.length &&
        pernyataan.every((p) => Object.hasOwn(peta, p.id) && typeof peta[p.id] === "boolean");
      if (!lengkap) return tolak(ALASAN.kunciBs);
      const kunci: Record<string, boolean> = Object.fromEntries(pernyataan.map((p) => [p.id, peta[p.id] as boolean]));
      return sah({ ...dasar, tipe: "bs", opsi: [], pernyataan, labelBs: bacaLabel(data.labelBs), kunci });
    }
    case "isian": {
      const k = kunciMentah;
      if (!adalahObjek(k) || !Array.isArray(k.jawaban) || !k.jawaban.every((x) => typeof x === "string") || typeof k.numerik !== "boolean") {
        return tolak(ALASAN.kunciIsian);
      }
      const jawaban = (k.jawaban as string[]).map((x) => x.trim()).filter((x) => x !== "");
      if (jawaban.length === 0) return tolak(ALASAN.kunciIsian);
      const t = k.toleransi;
      if (t !== undefined && t !== null && (typeof t !== "number" || !Number.isFinite(t))) return tolak(ALASAN.kunciIsian);
      if (k.numerik && !jawaban.every((x) => bacaAngka(x).length === 1)) return tolak(ALASAN.kunciIsianAngka);
      const toleransi = Math.abs(typeof t === "number" ? t : 0);
      return sah({
        ...dasar,
        tipe: "isian",
        opsi: [],
        pernyataan: [],
        labelBs: bacaLabel(undefined),
        kunci: { jawaban, numerik: k.numerik, toleransi },
      });
    }
    default:
      return tolak(ALASAN.tipe);
  }
}

/** Id soal tryout dari id butir bank: deterministik, jadi keadaan "sudah disalin" cukup dibaca dari dokumen ini. */
export function idSoalTarget(bankId: string): string {
  return `b-${bankId}`;
}

/** Id soal tryout sah sebagai id dokumen (`dipakaiDi.soalId` dibatasi `BATAS.idDokumenMaks`). */
export function idSoalTargetSah(bankId: string): boolean {
  return idSoalTarget(bankId).length <= BATAS.idDokumenMaks;
}

/**
 * Id stimulus tryout untuk satu butir, atau null bila tanpa bacaan. Butir yang berbagi kelompok DAN bacaan yang sama dalam
 * subtes yang sama memakai satu stimulus. Id berupa hash pendek, jadi aman sebagai id dokumen dan sama pada panggilan berikutnya
 * (anggota kelompok yang disalin kemudian memakai bacaan yang sudah ada). Butir tanpa kelompok berbagi menurut bacaannya saja.
 * Bacaan selalu ikut hash: dua penulis yang kebetulan memakai nama kelompok sama untuk bacaan berbeda tidak tertukar, dan bacaan
 * yang dibetulkan di bank soal ditulis sebagai dokumen baru saat soalnya disalin lagi.
 */
export function idStimulusTarget(subtesId: string, butir: Pick<ButirBank, "bacaan" | "kelompok">): string | null {
  if (butir.bacaan === null) return null;
  const { judul, teks } = butir.bacaan;
  const bahan = butir.kelompok !== "" ? ["k", subtesId, butir.kelompok, judul, teks] : ["b", subtesId, judul, teks];
  return `b-${createHash("sha256").update(JSON.stringify(bahan)).digest("hex").slice(0, 16)}`;
}

/** Terapkan `f` ke semua teks bergambar butir (soal, pilihan, pernyataan, pembahasan). Null bila `f` gagal untuk salah satunya. */
export function ubahTeksButir(butir: ButirBank, f: (teks: string) => string | null): ButirBank | null {
  const teks = f(butir.teks);
  if (teks === null) return null;
  const pembahasan = f(butir.pembahasan);
  if (pembahasan === null) return null;
  const daftar = (asal: readonly OpsiButir[]): OpsiButir[] | null => {
    const hasil: OpsiButir[] = [];
    for (const o of asal) {
      const t = f(o.teks);
      if (t === null) return null;
      hasil.push({ id: o.id, teks: t });
    }
    return hasil;
  };
  const opsi = daftar(butir.opsi);
  const pernyataan = daftar(butir.pernyataan);
  if (opsi === null || pernyataan === null) return null;
  return { ...butir, teks, pembahasan, opsi, pernyataan };
}

/** Dokumen soal tryout dari butir yang sudah diperiksa (dan sudah ditulis ulang URL gambarnya). */
export function petakanSoal(butir: ButirBank, o: { subtesId: string; urutan: number; stimulusId: string | null }): DokSoalTryout {
  return {
    subtesId: o.subtesId,
    urutan: o.urutan,
    tipe: butir.tipe,
    stimulusId: o.stimulusId,
    teks: butir.teks,
    opsi: butir.opsi.map((x) => ({ id: x.id, teks: x.teks })),
    pernyataan: butir.pernyataan.map((x) => ({ id: x.id, teks: x.teks })),
    labelBs: [...butir.labelBs],
    kunci: salinKunci(butir.kunci),
    pembahasan: butir.pembahasan,
  };
}

/** Dokumen stimulus tryout dari bacaan butir (judul dan teks sudah ditulis ulang URL gambarnya). */
export function petakanStimulus(subtesId: string, bacaan: BacaanButir): DokStimulusTryout {
  return { subtesId, judul: bacaan.judul, teks: bacaan.teks };
}

function salinKunci(k: KunciButir): KunciButir {
  if (typeof k === "string") return k;
  if (Array.isArray(k)) return [...k];
  if ("jawaban" in k && Array.isArray(k.jawaban)) {
    const isian = k as KunciIsianButir;
    return { jawaban: [...isian.jawaban], numerik: isian.numerik, toleransi: isian.toleransi };
  }
  return { ...(k as Record<string, boolean>) };
}

/**
 * Perlu menambah `{ujianId, soalId}` ke `dipakaiDi` butir bank? Tidak bila sudah ada atau daftarnya sudah penuh
 * (`BATAS.bankDipakaiDiMaks`; `dipakaiDi` hanya petunjuk tampilan).
 */
export function perluTandaiPakai(dipakaiDi: unknown, entri: { ujianId: string; soalId: string }): boolean {
  const daftar = Array.isArray(dipakaiDi) ? (dipakaiDi as unknown[]) : [];
  if (daftar.length >= BATAS.bankDipakaiDiMaks) return false;
  return !daftar.some((x) => adalahObjek(x) && x.ujianId === entri.ujianId && x.soalId === entri.soalId);
}
