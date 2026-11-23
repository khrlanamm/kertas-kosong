import { onCall } from "firebase-functions/v2/https";
import { defineInt } from "firebase-functions/params";
import { pengirimTunggal } from "./kirim.js";
import { pengendali } from "./absen/pengendali.js";

/**
 * `minInstances` bersifat waktu-deploy: panduan rilis menyetel `MIN_ABSEN=1` sebelum program
 * berjalan dan 0 setelah selesai (kontrak bagian 8.0).
 */
const minAbsen = defineInt("MIN_ABSEN", { default: 0 });

/** Peserta mencatat hadir lewat token QR atau kode 6 digit (kontrak bagian 8.6 dan 9). */
export const absen = onCall(
  {
    timeoutSeconds: 30,
    memory: "512MiB",
    cpu: 1,
    concurrency: 40,
    maxInstances: 30,
    minInstances: minAbsen,
  },
  pengirimTunggal(pengendali),
);
