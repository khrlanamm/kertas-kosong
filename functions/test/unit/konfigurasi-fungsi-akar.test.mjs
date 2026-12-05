// Fungsi di functions/src/program.ts menulis opsi onCall sendiri (bukan lewat KONFIGURASI_FUNGSI). Tes ini menjaga opsi itu
// sama dengan KONFIGURASI_FUNGSI (kontrak 8.0): pada 5 Desember 2026 A-137 menaikkan memori daftarProgram di skema dan
// kontrak, tetapi program.ts tetap 512MiB sampai rilis berikutnya.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

const S = await import("../../lib/bimbel/skema.js");
const sumber = readFileSync(new URL("../../src/program.ts", import.meta.url), "utf8");

for (const nama of ["daftarProgram", "batalDaftarProgram"]) {
  test(`opsi onCall ${nama} di program.ts sama dengan KONFIGURASI_FUNGSI`, () => {
    const m = new RegExp(`export const ${nama} = onCall\\(\\{([^}]*)\\}`).exec(sumber);
    assert.ok(m, `deklarasi ${nama} tidak ditemukan`);
    const opsi = Object.fromEntries(
      m[1].split(",").map((b) => b.split(":").map((x) => x.trim().replace(/^"|"$/g, ""))).filter((b) => b.length === 2),
    );
    const k = S.KONFIGURASI_FUNGSI[nama];
    assert.equal(opsi.memory, k.memori, "memori");
    assert.equal(Number(opsi.timeoutSeconds), k.timeoutSeconds, "timeoutSeconds");
    assert.equal(Number(opsi.cpu), k.cpu, "cpu");
    assert.equal(Number(opsi.concurrency), k.concurrency, "concurrency");
    assert.equal(Number(opsi.maxInstances), k.maxInstances, "maxInstances");
  });
}
