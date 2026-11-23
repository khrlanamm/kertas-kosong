import { onCall } from "firebase-functions/v2/https";
import { pengirimTunggal } from "./kirim.js";
import { pengendali } from "./foto/pengendali.js";

/** Pemilik atau admin: ambil foto formal lewat server (kontrak bagian 8.9). */
export const ambilFoto = onCall(
  {
    timeoutSeconds: 60,
    memory: "512MiB",
    cpu: 1,
    concurrency: 20,
    maxInstances: 10,
    minInstances: 0,
  },
  pengirimTunggal(pengendali),
);
