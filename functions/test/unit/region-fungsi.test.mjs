// Region dan cpu semua fungsi yang diekspor index utama. Berkas ini SENGAJA hanya mengimpor lib/index.js (node --test
// menjalankan tiap berkas di proses sendiri), supaya setGlobalOptions di index.ts berlaku sebelum fungsi didefinisikan.
import assert from "node:assert/strict";
import { test } from "node:test";

const akar = await import("../../lib/index.js");

test("semua fungsi yang diekspor berada di region Jakarta (asia-southeast2)", () => {
  const nama = Object.entries(akar).filter(([, fn]) => fn?.__endpoint !== undefined);
  assert.ok(nama.length >= 20, `terlalu sedikit fungsi terdeteksi: ${nama.length}`);
  for (const [n, fn] of nama) {
    assert.deepEqual(fn.__endpoint.region, ["asia-southeast2"], `${n} region`);
  }
});

test("fungsi ber-concurrency lebih dari 1 memakai cpu 1 (firebase-functions menolak cpu pecahan)", () => {
  for (const [n, fn] of Object.entries(akar)) {
    const ep = fn?.__endpoint;
    if (ep === undefined) continue;
    if (typeof ep.concurrency === "number" && ep.concurrency > 1) assert.equal(ep.cpu, 1, `${n}: concurrency ${ep.concurrency} tanpa cpu 1`);
  }
});
