// Tes `hapusAkunAuth` (akun.ts): nasib penanda `akunDihapus/{uid}` saat akun Auth berhasil atau gagal dihapus (A-219).
import assert from "node:assert/strict";
import { describe, test } from "node:test";
import { hapusAkunAuth } from "../../lib/akun.js";

/** Penanda tiruan yang menghitung pencabutannya. */
function penandaTiruan(galat) {
  const penanda = {
    dicabut: 0,
    delete: async () => {
      penanda.dicabut += 1;
      if (galat) throw galat;
    },
  };
  return penanda;
}

const galatAuth = (code) => Object.assign(new Error(code), { code });

describe("hapusAkunAuth", () => {
  test("akun terhapus: penanda tetap, supaya profilnya tidak dibuat lagi dari perangkat lain", async () => {
    const penanda = penandaTiruan();
    let dipanggil = 0;
    await hapusAkunAuth(async () => void (dipanggil += 1), penanda);
    assert.deepEqual([dipanggil, penanda.dicabut], [1, 0]);
  });

  test("akun memang sudah tidak ada: dianggap berhasil, penanda tetap", async () => {
    const penanda = penandaTiruan();
    await hapusAkunAuth(() => Promise.reject(galatAuth("auth/user-not-found")), penanda);
    assert.equal(penanda.dicabut, 0);
  });

  test("akun gagal dihapus: penanda dicabut supaya orangnya tetap bisa mengisi profil, dan galatnya diteruskan", async () => {
    const penanda = penandaTiruan();
    const galat = galatAuth("auth/internal-error");
    await assert.rejects(
      hapusAkunAuth(() => Promise.reject(galat), penanda),
      (g) => g === galat,
    );
    assert.equal(penanda.dicabut, 1);
  });

  test("penanda gagal dicabut: yang diteruskan tetap galat menghapus akun", async () => {
    const galat = galatAuth("auth/internal-error");
    await assert.rejects(
      hapusAkunAuth(() => Promise.reject(galat), penandaTiruan(new Error("firestore"))),
      (g) => g === galat,
    );
  });
});
