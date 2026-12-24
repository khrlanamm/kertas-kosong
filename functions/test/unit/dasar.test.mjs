// Tes unit pola `dasar` (kontrak 8.3, A-207): simpanan di atas nilai yang sudah diubah orang lain ditolak. Tanpa emulator.
import assert from "node:assert/strict";
import { describe, test } from "node:test";

const { wajibDasarCocok } = await import("../../lib/bimbel/dasar.js");

describe("wajibDasarCocok (A-207)", () => {
  test("cocok: tanpa galat", () => {
    assert.equal(wajibDasarCocok(true, "Jadwal PPU kelas A Fase 2"), undefined);
  });
  test("tidak cocok: failed-precondition yang menyebut apa yang berubah, dengan details.alasan berubah", () => {
    assert.throws(
      () => wajibDasarCocok(false, "Jadwal PPU kelas A Fase 2"),
      (e) => {
        assert.equal(e.code, "failed-precondition");
        assert.equal(e.message, "Jadwal PPU kelas A Fase 2 baru diubah orang lain. Periksa lagi, lalu simpan ulang.");
        assert.deepEqual(e.details, { alasan: "berubah" });
        return true;
      },
    );
  });
});
