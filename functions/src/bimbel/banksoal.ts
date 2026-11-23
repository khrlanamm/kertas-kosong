import { onCall } from "firebase-functions/v2/https";
import { pengirimAksi } from "./kirim.js";
import { petaAksiKelolaBankSoal } from "./banksoal/aksi.js";

/** Admin: bank soal (kontrak bagian 8.8). */
export const kelolaBankSoal = onCall(
  {
    timeoutSeconds: 300,
    memory: "512MiB",
    cpu: 1,
    concurrency: 10,
    maxInstances: 5,
    minInstances: 0,
  },
  pengirimAksi(petaAksiKelolaBankSoal),
);
