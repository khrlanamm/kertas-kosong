import { onCall } from "firebase-functions/v2/https";
import { pengirimTunggal } from "./kirim.js";
import { pengendali } from "./kodeAbsen/pengendali.js";

/** Fasilitator slot atau admin: kode QR dan kode 6 digit (kontrak bagian 8.6 dan 9). */
export const kodeAbsen = onCall(
  {
    timeoutSeconds: 30,
    memory: "256MiB",
    cpu: 1,
    concurrency: 40,
    maxInstances: 10,
    minInstances: 0,
  },
  pengirimTunggal(pengendali),
);
