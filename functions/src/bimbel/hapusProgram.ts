import { onCall } from "firebase-functions/v2/https";
import { pengirimTunggal } from "./kirim.js";
import { pengendali } from "./hapusProgram/pengendali.js";

/** Admin: hapus program beserta datanya (kontrak bagian 8.4). */
export const hapusProgram = onCall(
  {
    timeoutSeconds: 540,
    memory: "512MiB",
    concurrency: 1,
    maxInstances: 3,
    minInstances: 0,
  },
  pengirimTunggal(pengendali),
);
