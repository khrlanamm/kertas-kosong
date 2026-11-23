import { onCall } from "firebase-functions/v2/https";
import { pengendali } from "./waktu/pengendali.js";

/**
 * Jam server untuk menghitung selisih jam klien (kontrak bagian 8.9). Hanya perlu masuk: tanpa
 * `wajibTerverifikasi`, supaya layar verifikasi email pun bisa menyelaraskan jam.
 */
export const waktuServer = onCall(
  {
    timeoutSeconds: 10,
    memory: "256MiB",
    cpu: 1,
    concurrency: 80,
    maxInstances: 10,
    minInstances: 0,
  },
  pengendali,
);
