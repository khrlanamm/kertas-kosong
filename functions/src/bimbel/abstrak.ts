import { onCall } from "firebase-functions/v2/https";
import { pengirimAksi } from "./kirim.js";
import { petaAksiKelolaAbstrak } from "./abstrak/aksi.js";

/** Abstrak: peserta mengirim, staf atau admin meninjau (kontrak bagian 8.7). */
export const kelolaAbstrak = onCall(
  {
    timeoutSeconds: 60,
    memory: "256MiB",
    cpu: 1,
    concurrency: 40,
    maxInstances: 10,
    minInstances: 0,
  },
  pengirimAksi(petaAksiKelolaAbstrak),
);
