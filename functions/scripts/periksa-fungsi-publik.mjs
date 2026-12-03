#!/usr/bin/env node
/**
 * Periksa bahwa setiap callable produksi boleh dipanggil dari peramban (docs/rilis-bimbel.md, bagian 4).
 *
 *   npm --prefix functions run build && node functions/scripts/periksa-fungsi-publik.mjs --proyek=<id-proyek>
 *
 * Callable harus mengizinkan `allUsers` sebagai `roles/run.invoker` di layanan Cloud Run-nya; pemeriksaan login
 * dilakukan kode fungsi. Deploy yang berhenti di tengah (misalnya karena kuota CPU) bisa meninggalkan layanan tanpa izin
 * itu, dan deploy ulang hanya memperbarui layanan tanpa memasang izinnya. Gejalanya: semua panggilan ditolak Google
 * dengan 403 (tanpa token) atau 401 "The access token could not be verified" (dengan token Firebase).
 *
 * Skrip ini BACA-SAJA dan tidak memanggil fungsi, jadi tidak menyalakan instans (memanggil 21 callable sekaligus bisa
 * menghabiskan kuota CPU 20 vCPU selama sekitar 15 menit). Ia membaca kebijakan IAM tiap layanan lewat `gcloud`
 * (harus sudah `gcloud auth login`). Daftar callable diambil dari `lib/index.js`.
 *
 * Kode keluar: 0 semua publik, 1 ada yang tidak publik atau tidak terbaca, 2 argumen salah.
 */
import { execFileSync } from "node:child_process";
import { parseArgs } from "node:util";

const { values: o } = parseArgs({ options: { proyek: { type: "string" } }, strict: true });
if (!o.proyek || o.proyek.startsWith("demo-")) {
  console.error("Pakai: periksa-fungsi-publik.mjs --proyek=<id-proyek produksi>");
  process.exit(2);
}

const modul = await import("../lib/index.js");
const callable = Object.entries(modul)
  .filter(([, f]) => f?.__endpoint?.callableTrigger)
  .map(([nama, f]) => ({ nama, wilayah: f.__endpoint.region?.[0] ?? "us-central1" }))
  .sort((a, b) => a.nama.localeCompare(b.nama));

let gagal = 0;
for (const { nama, wilayah } of callable) {
  const layanan = nama.toLowerCase();
  let hasil;
  try {
    const keluaran = execFileSync(
      "gcloud",
      ["run", "services", "get-iam-policy", layanan, `--region=${wilayah}`, `--project=${o.proyek}`, "--format=json"],
      { encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] },
    );
    const kebijakan = JSON.parse(keluaran || "{}");
    const publik = (kebijakan.bindings ?? []).some((b) => b.role === "roles/run.invoker" && b.members?.includes("allUsers"));
    hasil = publik ? "ok" : "tanpa allUsers sebagai roles/run.invoker";
  } catch (e) {
    hasil = `tidak terbaca: ${String(e.stderr ?? e.message).trim().split("\n")[0]}`;
  }
  if (hasil !== "ok") gagal += 1;
  console.log(`${hasil === "ok" ? "ok   " : "GAGAL"} ${nama.padEnd(24)} ${hasil === "ok" ? "" : hasil}`);
}
console.log(gagal === 0 ? `\nSemua ${callable.length} callable publik.` : `\n${gagal} dari ${callable.length} callable bermasalah.`);
if (gagal > 0) {
  console.log(
    `Perbaiki tiap layanan: gcloud run services add-iam-policy-binding <nama-huruf-kecil> --region=asia-southeast2 --project=${o.proyek} --member=allUsers --role=roles/run.invoker`,
  );
}
process.exit(gagal === 0 ? 0 : 1);
