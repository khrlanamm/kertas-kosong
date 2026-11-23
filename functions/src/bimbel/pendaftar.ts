import { onCall } from "firebase-functions/v2/https";
import { pengirimAksi } from "./kirim.js";
import { petaAksiKelolaPendaftar } from "./pendaftar/aksi.js";

/** Admin: kelola pendaftar (kontrak bagian 8.5). */
export const kelolaPendaftar = onCall(
  {
    timeoutSeconds: 300,
    memory: "512MiB",
    cpu: 1,
    concurrency: 20,
    maxInstances: 10,
    minInstances: 0,
  },
  pengirimAksi(petaAksiKelolaPendaftar),
);
