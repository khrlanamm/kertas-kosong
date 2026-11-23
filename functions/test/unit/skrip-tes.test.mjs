// Pastikan skrip tes memakai pola glob, supaya berkas tes baru tidak terlewat diam-diam.
import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import { test } from "node:test";

const paket = JSON.parse(readFileSync(new URL("../../package.json", import.meta.url), "utf8"));

test("npm test menjalankan semua berkas di test/unit lewat pola glob", () => {
  assert.match(paket.scripts.test, /test\/unit\/\*\.test\.mjs/);
});

test("tes emulator dan tes rules memakai pola, bukan daftar nama berkas", () => {
  assert.match(paket.scripts["test:emulator"], /test\/rules\*\.test\.mjs/);
  assert.match(paket.scripts["test:emulator"], /test\/alur\*\.test\.mjs/);
  assert.match(paket.scripts["test:rules"], /test\/rules\*\.test\.mjs/);
});

test("setiap berkas tes alur dan rules tercakup pola", () => {
  const berkas = readdirSync(new URL("../", import.meta.url)).filter((n) => n.endsWith(".test.mjs"));
  const tercakup = (n) => /^(rules|alur)/.test(n) || ["penilaian.test.mjs", "pendaftaran.test.mjs"].includes(n);
  assert.deepEqual(berkas.filter((n) => !tercakup(n)), [], "berkas tes tidak tercakup skrip mana pun");
});
