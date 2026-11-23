import { onSchedule } from "firebase-functions/v2/scheduler";
import { pengendali } from "./retensi/pengendali.js";

/** Harian 03:00 WIB: turunkan rekaman dan hapus data peserta menurut masa simpan (kontrak bagian 8.9). */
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
