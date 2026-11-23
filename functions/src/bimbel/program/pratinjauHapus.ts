import { type CallableRequest } from "firebase-functions/v2/https";
import { belumDiimplementasikan } from "../kirim.js";

export async function pratinjauHapus(_req: CallableRequest): Promise<unknown> {
  return belumDiimplementasikan();
}
