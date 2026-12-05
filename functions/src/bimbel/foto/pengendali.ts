import { getFirestore } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { idDokumen, wajibMasuk } from "../../akses.js";
import { keluaranFoto } from "../berkasFoto.js";
import { bacaFoto } from "../daftar/foto.js";
import { kirimAksi } from "../kirim.js";
import { KOLEKSI, periksaMasukan, type MasukanAmbilFoto } from "../skema.js";
import { petaAksiAmbilFoto } from "./aksi.js";

const GALAT_BUKAN_PEMILIK = "Hanya admin atau pemilik yang boleh melihat foto.";
const GALAT_TIDAK_ADA = "Foto tidak ditemukan.";

async function adalahAdmin(uid: string): Promise<boolean> {
  const profil = await getFirestore().collection(KOLEKSI.pengguna).doc(uid).get();
  return profil.exists && profil.get("peran") === "admin";
}

/**
 * `ambilFoto` `{programId, uid?, jenis?}` (kontrak 8.9, A-126): pemilik untuk dirinya (`uid` kosong atau sama), admin untuk
 * siapa pun. Membaca `foto/{pid}/{uid}/formal` (bawaan) atau `foto/{pid}/{uid}/bukti-{jenis}` dengan Admin SDK dan
 * mengembalikan `{tipe, base64}`; tidak ada URL bertoken.
 * Urutan galat: masukan, peran, lalu keberadaan foto (orang lain tidak bisa menebak siapa yang punya foto).
 */
async function fotoPendaftar(req: CallableRequest): Promise<unknown> {
  const pemanggil = wajibMasuk(req);
  const programId = idDokumen(req.data?.programId, "programId");
  const galat = periksaMasukan("ambilFoto", req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0] ?? "Masukan tidak valid.");

  const { uid, jenis } = req.data as MasukanAmbilFoto;
  const pemilik = idDokumen(uid ?? pemanggil, "uid");
  if (pemilik !== pemanggil && !(await adalahAdmin(pemanggil))) {
    throw new HttpsError("permission-denied", GALAT_BUKAN_PEMILIK);
  }

  const byte = await bacaFoto(programId, pemilik, jenis ?? "formal");
  const keluaran = byte === null ? null : keluaranFoto(byte);
  if (keluaran === null) throw new HttpsError("not-found", GALAT_TIDAK_ADA);
  return keluaran;
}

/**
 * Pintu `ambilFoto`: tanpa `aksi` = berkas pendaftar per program (bentuk lama di atas, A-126); dengan `aksi` = foto formal akun
 * (`akun`, `akunSimpan`, `akunAdopsi`, A-141). Aksi yang tidak dikenal ditolak "Aksi tidak dikenal.".
 */
export async function pengendali(req: CallableRequest): Promise<unknown> {
  const data: unknown = req.data;
  const adaAksi = typeof data === "object" && data !== null && (data as { aksi?: unknown }).aksi !== undefined;
  return adaAksi ? kirimAksi(petaAksiAmbilFoto, req) : fotoPendaftar(req);
}
