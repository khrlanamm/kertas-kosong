import { onCall } from "firebase-functions/v2/https";
import { pengirimAksi } from "./kirim.js";
import { petaAksiKelolaKabar } from "./kabar/aksi.js";

/** Kabar, lonceng, dan formulir: admin untuk mengelola, anggota diterima untuk menjawab (kontrak bagian 8.13, A-130). */
export const kelolaKabar = onCall(
  {
    timeoutSeconds: 120,
    memory: "512MiB",
    cpu: 1,
    concurrency: 20,
    maxInstances: 10,
    minInstances: 0,
  },
  pengirimAksi(petaAksiKelolaKabar),
);
