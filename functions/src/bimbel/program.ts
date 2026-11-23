import { onCall } from "firebase-functions/v2/https";
import { pengirimAksi } from "./kirim.js";
import { petaAksiKelolaProgram } from "./program/aksi.js";

/** Admin: kelola program (kontrak bagian 8.3). */
export const kelolaProgram = onCall(
  {
    timeoutSeconds: 300,
    memory: "512MiB",
    cpu: 1,
    concurrency: 20,
    maxInstances: 10,
    minInstances: 0,
  },
  pengirimAksi(petaAksiKelolaProgram),
);
