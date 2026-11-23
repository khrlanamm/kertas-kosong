import { onCall } from "firebase-functions/v2/https";
import { pengirimAksi } from "./kirim.js";
import { petaAksiKelolaPresensi } from "./presensi/aksi.js";

/** Presensi: fasilitator slot atau admin (kontrak bagian 8.6). */
export const kelolaPresensi = onCall(
  {
    timeoutSeconds: 60,
    memory: "256MiB",
    cpu: 1,
    concurrency: 20,
    maxInstances: 20,
    minInstances: 0,
  },
  pengirimAksi(petaAksiKelolaPresensi),
);
