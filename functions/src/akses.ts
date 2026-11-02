import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";

/** Akun email dan kata sandi harus terverifikasi. Akun Google sudah diverifikasi Google. */
export function wajibTerverifikasi(req: CallableRequest) {
  const token = req.auth?.token;
  if (token?.firebase?.sign_in_provider === "password" && token.email_verified !== true) {
    throw new HttpsError("failed-precondition", "Verifikasi email kamu terlebih dahulu.");
  }
}
