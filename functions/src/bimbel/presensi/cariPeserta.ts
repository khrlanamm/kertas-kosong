import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { wajibMasuk } from "../../akses.js";
import { muatProgram } from "../program/umum.js";
import { BATAS, CALLABLE, KOLEKSI, periksaMasukan, type KeluaranPresensiCariPeserta, type MasukanPresensiCariPeserta } from "../skema.js";
import {
  GALAT_KUERI_PENDEK,
  LIMIT_KEANGGOTAAN,
  cariDiAnggota,
  gerbangPeranProgram,
  modeTampil,
  pesanGalatKueri,
  wajibProgramAktif,
} from "./umum.js";

/**
 * `kelolaPresensi.cariPeserta` (kontrak 8.6): cari peserta program untuk hadir manual. Pemanggil: fasilitator di slot mana pun
 * pada program itu, atau admin; program aktif.
 *
 * Sumber `keanggotaan where programId == pid` (limit 900) disaring server ke peserta `diterima` berkelas. Pencocokan memakai
 * AWALAN NAMA TAMPIL menurut `program.tampilNama` (bukan nama lengkap, supaya pencarian tidak membuka nama lengkap), tanpa
 * beda huruf besar-kecil dan tanpa aksen. Kueri minimal 2 karakter SETELAH dipangkas. Keluaran paling banyak 20 butir,
 * urut nama. Hanya peserta yang nama tampil dan kelasnya sama mendapat nama yang sedikit lebih panjang (`pembedaNama`, A-215), supaya
 * hadir dan bonus tidak dicatat untuk orang yang salah; papan peringkat dan `skor.nama` tidak berubah.
 */
export async function cariPeserta(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  const gerbang = await gerbangPeranProgram(req, uid);
  const data: unknown = req.data;
  const galat = periksaMasukan(CALLABLE.kelolaPresensi, data);
  if (galat.length > 0) {
    const kueriMentah = typeof data === "object" && data !== null ? (data as { kueri?: unknown }).kueri : undefined;
    throw new HttpsError("invalid-argument", pesanGalatKueri(galat[0], kueriMentah));
  }
  const masukan = data as MasukanPresensiCariPeserta;
  const kueri = masukan.kueri.trim();
  if (kueri.length < BATAS.cariPesertaKueriMin) throw new HttpsError("invalid-argument", GALAT_KUERI_PENDEK);

  const { db, programId } = gerbang;
  const { data: program } = await muatProgram(db, programId);
  wajibProgramAktif(program, Date.now());

  const snap = await db
    .collection(KOLEKSI.keanggotaan)
    .where("programId", "==", programId)
    .select("programId", "peran", "status", "kelas", "nama")
    .limit(LIMIT_KEANGGOTAAN)
    .get();
  const keluaran: KeluaranPresensiCariPeserta = {
    hasil: cariDiAnggota(
      snap.docs.map((d) => ({ uid: d.id, data: d.data() })),
      programId,
      modeTampil(program),
      kueri,
    ),
  };
  return keluaran;
}
