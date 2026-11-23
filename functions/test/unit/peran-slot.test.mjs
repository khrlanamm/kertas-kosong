// Pembantu peran di slot: bagian murni (tanpa Firestore).
import assert from "node:assert/strict";
import { test } from "node:test";
import { createRequire } from "node:module";
import { fasilitatorDiSlot, idSlotDariPertemuan, stafDiSlot, tentorDiSlot, uraiPertemuanAtauGalat } from "../../lib/bimbel/peranSlot.js";

const { HttpsError } = createRequire(import.meta.url)("firebase-functions/v2/https");

test("uraiPertemuanAtauGalat: id sah diurai, id buruk ditolak dengan pesan tetap", () => {
  assert.deepEqual(uraiPertemuanAtauGalat("A_pu_1"), { id: "A_pu_1", kelas: "A", mapel: "pu", fase: 1 });
  assert.equal(idSlotDariPertemuan("B_lbe_12"), "B_lbe");
  for (const buruk of ["A_pu_0", "A_pu_13", "A_pu_01", "A_pu", "a/b_pu_1", "", null, undefined, 5, "A__1"]) {
    assert.throws(() => uraiPertemuanAtauGalat(buruk), (e) => e instanceof HttpsError && e.code === "invalid-argument" && e.message === "Pertemuan tidak valid.", String(buruk));
  }
});

test("peran di slot: tentor, fasilitator, staf; slot kosong atau rusak tidak memberi peran", () => {
  const slot = { tentorUid: ["t1", "t2"], fasilitatorUid: ["f1"] };
  assert.equal(tentorDiSlot(slot, "t1"), true);
  assert.equal(tentorDiSlot(slot, "f1"), false);
  assert.equal(fasilitatorDiSlot(slot, "f1"), true);
  assert.equal(fasilitatorDiSlot(slot, "t1"), false);
  assert.equal(stafDiSlot(slot, "t2"), true);
  assert.equal(stafDiSlot(slot, "f1"), true);
  assert.equal(stafDiSlot(slot, "x"), false);
  for (const rusak of [null, undefined, {}, { tentorUid: "t1" }, { fasilitatorUid: { 0: "f1" } }, { tentorUid: null }]) {
    assert.equal(stafDiSlot(rusak, "t1"), false, JSON.stringify(rusak));
    assert.equal(stafDiSlot(rusak, "f1"), false, JSON.stringify(rusak));
  }
});
