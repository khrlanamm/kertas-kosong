import { onCall } from "firebase-functions/v2/https";
import { pengirimTunggal } from "./kirim.js";
import { pengendali } from "./hitungUlangSkor/pengendali.js";

/** Admin: bangun ulang skor, berhalaman 40 uid (kontrak bagian 8.6). */
export const hitungUlangSkor = onCall(
  {
    timeoutSeconds: 300,
    memory: "512MiB",
    concurrency: 1,
    maxInstances: 3,
    minInstances: 0,
  },
  pengirimTunggal(pengendali),
);
