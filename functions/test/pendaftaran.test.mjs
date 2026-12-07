import assert from "node:assert/strict";
import { test } from "node:test";
import { dibawahUmur, tanggalLahirValid, usiaPada } from "../lib/profil.js";

test("tanggal lahir harus ada di kalender dan usianya masuk akal", () => {
  const sekarang = new Date("2027-02-01T00:00:00Z");
  assert.equal(tanggalLahirValid("2009-05-17", sekarang), true);
  assert.equal(tanggalLahirValid("2009-02-30", sekarang), false);
  assert.equal(tanggalLahirValid("17-05-2009", sekarang), false);
  assert.equal(tanggalLahirValid("2024-01-01", sekarang), false);
  assert.equal(tanggalLahirValid("1947-01-01", sekarang), true);
  assert.equal(tanggalLahirValid("1946-12-31", sekarang), false);
});

test("usia dihitung sampai tanggal, bukan selisih tahun", () => {
  const sekarang = new Date("2027-02-01T00:00:00Z");
  assert.equal(usiaPada("2009-02-01", sekarang), 18);
  assert.equal(usiaPada("2009-02-02", sekarang), 17);
  assert.equal(usiaPada("2009-01-31", sekarang), 18);
  assert.equal(usiaPada("2009-03-01", sekarang), 17);
});

test("usia mengikuti tanggal WIB", () => {
  assert.equal(usiaPada("2009-02-02", new Date("2027-02-01T16:59:59Z")), 17);
  assert.equal(usiaPada("2009-02-02", new Date("2027-02-01T17:00:00Z")), 18);
});

test("di bawah umur hanya bila tanggal lahirnya sah dan belum 18", () => {
  const sekarang = new Date("2027-02-01T00:00:00Z");
  assert.equal(dibawahUmur({ tanggalLahir: "2009-05-17" }, sekarang), true);
  assert.equal(dibawahUmur({ tanggalLahir: "2008-05-17" }, sekarang), false);
  assert.equal(dibawahUmur({ tanggalLahir: "salah" }, sekarang), false);
  assert.equal(dibawahUmur(undefined, sekarang), false);
});
