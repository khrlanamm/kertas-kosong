import { initializeApp } from "firebase-admin/app";
import { setGlobalOptions } from "firebase-functions/v2";

initializeApp();

// Samakan dengan lokasi Firestore (Jakarta).
setGlobalOptions({ region: "asia-southeast2", maxInstances: 10 });

export { hapusAkunSaya } from "./akun.js";
export { batalDaftarProgram, daftarProgram } from "./program.js";
export { hapusPendaftarProgram } from "./bimbel/hapusPendaftar.js";
export { aturPengerjaan, hitungSkor, kumpulkanSubtes, mulaiSubtes, pembahasan } from "./ujian.js";
export * from "./bimbel/index.js";
