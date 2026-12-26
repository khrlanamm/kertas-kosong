import { onCall } from "firebase-functions/v2/https";
import { pengirimAksi } from "./kirim.js";
import { petaAksiKelolaKabar } from "./kabar/aksi.js";

/**
 * Kabar, lonceng, dan formulir: admin untuk mengelola, anggota diterima untuk menjawab (kontrak bagian 8.13, A-130).
 * Paling banyak 10 permintaan bersamaan per instans, supaya kiriman formulir berisi beberapa berkas muat di memorinya (A-217).
 */
export const kelolaKabar = onCall(
  {
    timeoutSeconds: 120,
    memory: "512MiB",
    cpu: 1,
    concurrency: 10,
    maxInstances: 10,
    minInstances: 0,
  },
  pengirimAksi(petaAksiKelolaKabar),
);
