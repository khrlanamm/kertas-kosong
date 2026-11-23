// Tes alur dasar fungsi bimbel: gerbang masuk, verifikasi, pengirim aksi, dan waktuServer. Jalankan lewat `npm run test:emulator`.
import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { galatDari, siapkanAlur } from "./bantu-alur-bimbel.mjs";

let alur, admin, biasa, belumVerifikasi;

before(async () => {
  alur = await siapkanAlur();
  admin = await alur.akun("dasar-admin", { admin: true });
  biasa = await alur.akun("dasar-biasa");
  belumVerifikasi = await alur.akun("dasar-belum", { terverifikasi: false });
});

after(async () => {
  await alur?.bersihkan();
});

test("waktuServer: akun terverifikasi mendapat jam server, payload jam klien diabaikan", async () => {
  const sebelum = Date.now();
  const r = await biasa.panggil("waktuServer", { sekarang: 1, waktuMs: 2, sekarangMs: 3 });
  assert.equal(typeof r.sekarangMs, "number");
  assert.ok(Math.abs(r.sekarangMs - sebelum) < 60_000, "jam server dekat jam nyata");
});

test("waktuServer: akun sandi belum verifikasi tetap boleh (hanya perlu masuk)", async () => {
  const r = await belumVerifikasi.panggil("waktuServer", {});
  assert.equal(typeof r.sekarangMs, "number");
});

test("callable ber-aksi: akun belum verifikasi ditolak, aksi tidak dikenal ditolak", async () => {
  for (const nama of ["kelolaProgram", "kelolaPendaftar", "kelolaPresensi", "kelolaAbstrak", "kelolaBankSoal"]) {
    const g1 = await galatDari(belumVerifikasi.panggil(nama, { aksi: "simpan" }));
    assert.equal(g1?.code, "failed-precondition", `${nama} belum verifikasi`);
    const g2 = await galatDari(admin.panggil(nama, { aksi: "constructor" }));
    assert.equal(g2?.code, "invalid-argument", `${nama} aksi constructor`);
    assert.match(g2.message, /Aksi tidak dikenal/);
    const g3 = await galatDari(admin.panggil(nama, {}));
    assert.equal(g3?.code, "invalid-argument", `${nama} tanpa aksi`);
  }
});
