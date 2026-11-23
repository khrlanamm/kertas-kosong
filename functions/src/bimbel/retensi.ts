import { onSchedule } from "firebase-functions/v2/scheduler";
import { pengendali } from "./retensi/pengendali.js";

/**
 * Harian 03:00 WIB: turunkan rekaman 12 bulan dan hapus data peserta 24 bulan setelah program bimbel berakhir (kontrak bagian
 * 8.9 dan 12; A-08, A-77). Keputusan murni di `retensi/jadwalRetensi.ts`, pelaksana di `retensi/jalankan.ts`. Melempar galat bila
 * ada program yang gagal diproses, supaya muncul di pemantauan.
 */
export const retensi = onSchedule(
  {
    schedule: "0 3 * * *",
    timeZone: "Asia/Jakarta",
    region: "asia-southeast2",
    timeoutSeconds: 540,
    memory: "512MiB",
    maxInstances: 1,
  },
  async () => {
    await pengendali();
  },
);
