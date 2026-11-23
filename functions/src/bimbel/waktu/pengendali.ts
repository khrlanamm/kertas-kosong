import { type CallableRequest } from "firebase-functions/v2/https";
import { wajibMasuk } from "../../akses.js";

/** Jam server dalam milidetik. Payload klien diabaikan sepenuhnya. */
export async function pengendali(req: CallableRequest): Promise<{ sekarangMs: number }> {
  wajibMasuk(req);
  return { sekarangMs: Date.now() };
}
