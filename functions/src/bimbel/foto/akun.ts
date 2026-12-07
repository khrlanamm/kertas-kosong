import type { CallableRequest } from "firebase-functions/v2/https";
import { keluaranFoto } from "../berkasFoto.js";
import type { KeluaranFotoAkun } from "../skema.js";
import { pemilikFotoAkun } from "./akunUmum.js";
import { bacaFotoAkun } from "./berkasAkun.js";

/**
 * `ambilFoto {aksi: 'akun'}` (A-141): foto profil milik pemanggil. Ada: `{ada: true, tipe, base64}`. Tidak ada (atau isinya
 * bukan foto sah): `{ada: false}`. Hanya pemilik; tidak ada `uid` dan tidak ada akses admin (admin melihat salinan per program).
 */
export async function akun(req: CallableRequest): Promise<KeluaranFotoAkun> {
  const uid = pemilikFotoAkun(req);
  const foto = await bacaFotoAkun(uid);
  const keluaran = foto === null ? null : keluaranFoto(foto.byte);
  if (keluaran !== null) return { ada: true, ...keluaran };
  return { ada: false };
}
