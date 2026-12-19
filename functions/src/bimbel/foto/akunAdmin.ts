import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { wajibAdmin, wajibMasuk } from "../../akses.js";
import { keluaranFoto } from "../berkasFoto.js";
import { BATAS, periksaMasukan, type ButirFotoAkunAdmin, type KeluaranFotoAkunAdmin, type MasukanFotoAkunAdmin } from "../skema.js";
import { bacaFotoAkun } from "./berkasAkun.js";

/**
 * `ambilFoto {aksi: 'akunAdmin', uids}` (A-181): Foto Profil terbaru (`fotoAkun/{uid}/formal`) beberapa akun untuk admin,
 * dipakai panel pendaftar, daftar Pengguna, dan ekspor. Urutan keluaran sama dengan masukan. Foto yang membuat total base64
 * melewati `BATAS.fotoAkunAdminTotalMaksByte` dijawab `tunda` (kecuali foto pertama, supaya selalu ada kemajuan); klien
 * memintanya lagi. Urutan galat: masukan, lalu peran.
 */
export async function akunAdmin(req: CallableRequest): Promise<KeluaranFotoAkunAdmin> {
  const pemanggil = wajibMasuk(req);
  const galat = periksaMasukan("ambilFoto", req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0] ?? "Masukan tidak valid.");
  await wajibAdmin(pemanggil);
  const { uids } = req.data as MasukanFotoAkunAdmin;

  const isi = await Promise.all(
    uids.map(async (uid) => {
      const foto = await bacaFotoAkun(uid);
      return { uid, keluaran: foto === null ? null : keluaranFoto(foto.byte) };
    }),
  );
  let total = 0;
  const hasil: ButirFotoAkunAdmin[] = isi.map(({ uid, keluaran }) => {
    if (keluaran === null) return { uid, status: "kosong" };
    const ukuran = keluaran.base64.length;
    if (total > 0 && total + ukuran > BATAS.fotoAkunAdminTotalMaksByte) return { uid, status: "tunda" };
    total += ukuran;
    return { uid, status: "ada", tipe: keluaran.tipe, base64: keluaran.base64 };
  });
  return { foto: hasil };
}
