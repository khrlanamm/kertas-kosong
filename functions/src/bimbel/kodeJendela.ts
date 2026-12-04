// Kode absen QR dan 6 digit (kontrak bagian 9). Modul MURNI: tanpa firestore, jam disuntik lewat `sekarangMs`.
//
// Nama berkas `kodeJendela.ts`, bukan `kodeabsen.ts` seperti di peta berkas kontrak: di sistem berkas tanpa
// beda huruf besar-kecil (macOS, Windows) `kodeabsen.ts` bertabrakan dengan callable `kodeAbsen.ts`.
import { createHmac, timingSafeEqual } from "node:crypto";
import {
  BATAS,
  LABEL_KODE_SEMINAR,
  POIN_RENTANG,
  bentukMasukanKodeValid,
  normalKodeEnamDigit,
  uraiIdPertemuan,
} from "./skema.js";

const RE_RAHASIA_HEX = /^[0-9a-fA-F]{64}$/;
const [PERIODE_MIN, PERIODE_MAKS] = POIN_RENTANG.kodeDetik;

export interface KodeJendela {
  /** 16 karakter base64url (12 byte pertama HMAC). */
  token: string;
  /** 6 digit, diisi nol di kiri. */
  kode: string;
}

export interface KodeBerjalan extends KodeJendela {
  jendela: number;
  /** Awal jendela (inklusif). */
  mulaiMs: number;
  /** Akhir masa berlaku (eksklusif): awal jendela ke-(w+2), karena server menerima jendela w dan w+1. */
  berlakuSampaiMs: number;
}

export type JenisKode = "token" | "kode";

export type HasilPeriksaKode = { sah: true; jendela: number; jenis: JenisKode } | { sah: false; jenis: JenisKode };

export type HasilBentukMasukan = { ok: true; jenis: JenisKode; nilai: string } | { ok: false; galat: string };

export const GALAT_BENTUK_KODE = "Kirim tepat satu token (16 karakter) atau kode (6 digit).";

function periodeValid(p: unknown): p is number {
  return typeof p === "number" && Number.isInteger(p) && p >= PERIODE_MIN && p <= PERIODE_MAKS;
}

function waktuValid(ms: unknown): ms is number {
  return typeof ms === "number" && Number.isSafeInteger(ms) && ms >= 0;
}

function jendelaValid(w: unknown): w is number {
  return typeof w === "number" && Number.isSafeInteger(w) && w >= 0;
}

function bukaKeValid(b: unknown): b is number {
  return typeof b === "number" && Number.isSafeInteger(b) && b >= 1;
}

function periksaPeriode(periodeDetik: number): void {
  if (!periodeValid(periodeDetik)) {
    throw new RangeError(`Periode kode harus bilangan bulat ${PERIODE_MIN} sampai ${PERIODE_MAKS} detik.`);
  }
}

/** Nomor jendela `floor(sekarangMs / (periodeDetik * 1000))`. */
export function nomorJendela(sekarangMs: number, periodeDetik: number): number {
  periksaPeriode(periodeDetik);
  if (!waktuValid(sekarangMs)) throw new RangeError("Waktu harus bilangan bulat milidetik tak negatif.");
  return Math.floor(sekarangMs / (periodeDetik * 1000));
}

/** Milidetik awal jendela `jendela`. */
export function awalJendelaMs(jendela: number, periodeDetik: number): number {
  periksaPeriode(periodeDetik);
  if (!jendelaValid(jendela)) throw new RangeError("Nomor jendela harus bilangan bulat tak negatif.");
  return jendela * periodeDetik * 1000;
}

/**
 * Label HMAC yang sah: id pertemuan bimbel kanonik, atau `LABEL_KODE_SEMINAR` (absen seminar, satu per program, tanpa
 * pertemuan). Label lain ditolak: `periksaKode` menelan galat, jadi label salah harus gagal keras di `turunkanKode` dan tes.
 */
export function labelKodeSah(label: unknown): label is string {
  return label === LABEL_KODE_SEMINAR || (typeof label === "string" && uraiIdPertemuan(label) !== null);
}

/**
 * Token QR dan kode 6 digit untuk satu jendela. Rahasia: 32 byte dalam heksadesimal (64 karakter). `pertemuanId` adalah label
 * HMAC: id pertemuan bimbel, atau `LABEL_KODE_SEMINAR` untuk absen seminar.
 */
export function turunkanKode(rahasiaHex: string, pertemuanId: string, bukaKe: number, jendela: number): KodeJendela {
  if (typeof rahasiaHex !== "string" || !RE_RAHASIA_HEX.test(rahasiaHex)) {
    throw new RangeError("Rahasia harus 64 karakter heksadesimal.");
  }
  if (!labelKodeSah(pertemuanId)) throw new RangeError("Id pertemuan tidak sah.");
  if (!bukaKeValid(bukaKe)) throw new RangeError("bukaKe harus bilangan bulat positif.");
  if (!jendelaValid(jendela)) throw new RangeError("Nomor jendela harus bilangan bulat tak negatif.");
  const kunci = Buffer.from(rahasiaHex, "hex");
  const hmac = (jenis: string) =>
    createHmac("sha256", kunci).update(`${jenis}|${pertemuanId}|${bukaKe}|${jendela}`).digest();
  const token = hmac("qr").subarray(0, 12).toString("base64url");
  const kode = String(hmac("kode").readUInt32BE(0) % 1_000_000).padStart(BATAS.kodeDigit, "0");
  return { token, kode };
}

/** Jendela sekarang dan `jumlah - 1` berikutnya (bawaan 6 = sekarang + `BATAS.kodeBerlakuDepan`). */
export function kodeBerjalan(
  rahasiaHex: string,
  pertemuanId: string,
  bukaKe: number,
  sekarangMs: number,
  periodeDetik: number,
  jumlah: number = BATAS.kodeBerlakuDepan + 1,
): KodeBerjalan[] {
  if (!Number.isInteger(jumlah) || jumlah < 1 || jumlah > 100) throw new RangeError("Jumlah kode harus 1 sampai 100.");
  const awal = nomorJendela(sekarangMs, periodeDetik);
  const hasil: KodeBerjalan[] = [];
  for (let i = 0; i < jumlah; i++) {
    const jendela = awal + i;
    hasil.push({
      jendela,
      mulaiMs: awalJendelaMs(jendela, periodeDetik),
      berlakuSampaiMs: awalJendelaMs(jendela + 2, periodeDetik),
      ...turunkanKode(rahasiaHex, pertemuanId, bukaKe, jendela),
    });
  }
  return hasil;
}

/** Kode 6 digit setelah membuang spasi dan strip; null bila bentuk salah. */
export function normalKode(v: unknown): string | null {
  return normalKodeEnamDigit(v);
}

/** Bentuk masukan `absen`: tepat satu dari `token` atau `kode`. `nilai` = token apa adanya atau kode ternormalisasi. */
export function bentukMasukan(token: unknown, kode: unknown): HasilBentukMasukan {
  if (!bentukMasukanKodeValid({ token, kode })) return { ok: false, galat: GALAT_BENTUK_KODE };
  const adaToken = token !== undefined && token !== null;
  if (adaToken) return { ok: true, jenis: "token", nilai: token as string };
  return { ok: true, jenis: "kode", nilai: normalKodeEnamDigit(kode) as string };
}

function samaAman(a: string, b: string): boolean {
  const x = Buffer.from(a, "utf8");
  const y = Buffer.from(b, "utf8");
  if (x.length !== y.length) return false;
  return timingSafeEqual(x, y);
}

export interface MasukanPeriksaKode {
  rahasiaHex: string;
  pertemuanId: string;
  bukaKe: number;
  sekarangMs: number;
  periodeDetik: number;
  token?: unknown;
  kode?: unknown;
}

/**
 * Menerima jendela sekarang (w) dan sebelumnya (w-1); menolak w-2 dan w+1. Tidak melempar untuk masukan jelek
 * (kembali `{sah:false}`). Kedua kandidat selalu dibandingkan supaya waktu proses tidak membocorkan jendela mana yang cocok.
 */
export function periksaKode(m: MasukanPeriksaKode): HasilPeriksaKode {
  const jenisDugaan: JenisKode = m.token !== undefined && m.token !== null ? "token" : "kode";
  try {
    const bentuk = bentukMasukan(m.token, m.kode);
    if (!bentuk.ok) return { sah: false, jenis: jenisDugaan };
    const sekarang = nomorJendela(m.sekarangMs, m.periodeDetik);
    let cocok: number | null = null;
    for (const w of [sekarang, sekarang - 1]) {
      if (w < 0) continue;
      const turunan = turunkanKode(m.rahasiaHex, m.pertemuanId, m.bukaKe, w);
      const sama = samaAman(bentuk.nilai, bentuk.jenis === "token" ? turunan.token : turunan.kode);
      if (sama && cocok === null) cocok = w;
    }
    if (cocok === null) return { sah: false, jenis: bentuk.jenis };
    return { sah: true, jendela: cocok, jenis: bentuk.jenis };
  } catch {
    return { sah: false, jenis: jenisDugaan };
  }
}
