// Bentuk pesan pemeriksa masukan callable (skema.ts): `<jalur>: <aturan>`. Teks itu untuk log dan tes; pemakai melihat kalimat dengan
// label isiannya, hasil terjemahan apps/portal/lib/layanan/bimbel/pesan_skema.dart (A-210). Portal mengenalinya dari `pola` di
// test/fixtures/bimbel/vektor-pesan-skema.json, dan tes Dart (galat_bimbel_test.dart) memakai vektor yang sama. Tes ini menjaga sisi
// server: bila bentuk pesannya berubah, yang gagal tes ini, bukan layar pemakai.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { describe, test } from "node:test";

const S = await import("../../lib/bimbel/skema.js");

const baca = (nama) => JSON.parse(readFileSync(new URL(`../fixtures/bimbel/${nama}`, import.meta.url), "utf8"));
const vektor = baca("vektor-pesan-skema.json");
const pola = new RegExp(vektor.pola);

/** `{"_panjang": N}` menjadi teks N huruf. */
function isi(x) {
  if (Array.isArray(x)) return x.map(isi);
  if (x === null || typeof x !== "object") return x;
  if ("_panjang" in x) return "x".repeat(x._panjang);
  return Object.fromEntries(Object.entries(x).map(([k, v]) => [k, isi(v)]));
}

/** Semua tempat nilai di dalam `x`: `[wadah, kunci]`. */
function* tempat(x) {
  if (x === null || typeof x !== "object") return;
  for (const k of Array.isArray(x) ? x.keys() : Object.keys(x)) {
    yield [x, k];
    yield* tempat(x[k]);
  }
}

describe("pesan pemeriksa bentuk masukan (A-210)", () => {
  for (const k of vektor.kasus) {
    test(`${k.callable}: ${k.nama}`, () => {
      assert.equal(S.periksaMasukan(k.callable, isi(k.masukan))[0], k.pesan);
      assert.match(k.pesan, pola);
    });
  }

  test("setiap callable: contoh sah yang dirusak satu per satu hanya menghasilkan pesan yang dikenali portal", () => {
    const rusak = [undefined, null, "", "x".repeat(6000), " ", -1, 1.5, 99999999, true, [], {}, { asing: 1 }, "2027-02-30", "http://a"];
    const contoh = baca("callable.json").sah.filter((k) => k.arah === "masukan");
    const diuji = new Set();
    let jumlah = 0;
    for (const c of contoh) {
      const total = [...tempat(c.data)].length;
      for (let i = 0; i <= total; i++) {
        for (const nilai of rusak) {
          const data = structuredClone(c.data);
          if (i === total) data.asing = nilai ?? 1;
          else {
            const [wadah, kunci] = [...tempat(data)][i];
            if (nilai === undefined && !Array.isArray(wadah)) delete wadah[kunci];
            else wadah[kunci] = nilai;
          }
          for (const pesan of S.periksaMasukan(c.callable, data)) {
            jumlah++;
            assert.match(pesan, pola, `${c.callable}: ${c.nama}`);
          }
        }
      }
      diuji.add(typeof c.data.aksi === "string" ? `${c.callable}.${c.data.aksi}` : c.callable);
    }
    assert.deepEqual(Object.keys(S.SKEMA_CALLABLE).filter((k) => !diuji.has(k)), [], "callable tanpa contoh masukan di callable.json");
    assert.ok(jumlah > 1000, `hanya ${jumlah} pesan yang diperiksa`);
  });
});
