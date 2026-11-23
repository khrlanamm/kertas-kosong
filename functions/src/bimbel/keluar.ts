import { onCall } from "firebase-functions/v2/https";
import { pengirimTunggal } from "./kirim.js";
import { pengendali } from "./keluar/pengendali.js";

/** Pemilik: keluar dari program dan hapus jejaknya (kontrak bagian 8.2). */
export const keluarProgram = onCall(
  {
    timeoutSeconds: 120,
    memory: "512MiB",
    cpu: 1,
    concurrency: 10,
    maxInstances: 5,
    minInstances: 0,
  },
  pengirimTunggal(pengendali),
);
