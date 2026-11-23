import { type CallableRequest } from "firebase-functions/v2/https";
import { belumDiimplementasikan } from "../kirim.js";

export async function putuskan(_req: CallableRequest): Promise<unknown> {
  return belumDiimplementasikan();
}
