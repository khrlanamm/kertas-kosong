// Percobaan ulang transaksi pendaftaran dan pembatalan harus bisa dicapai di dalam timeout fungsi. Admin SDK menunggu
// (backoff eksponensial) sebelum tiap percobaan ulang; dengan 10 percobaan jeda kumulatifnya sekitar 75 detik, melampaui
// timeout 60 detik `daftarProgram` dan `batalDaftarProgram`, jadi percobaan terakhir tidak pernah tercapai. Tanpa emulator.
//
// Berkas ini SENGAJA mengimpor lib/index.js (node --test menjalankan tiap berkas di proses sendiri) supaya timeout yang
// diperiksa adalah timeout fungsi yang benar-benar diekspor (`__endpoint`), bukan salinan angka di tes.
import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { describe, test } from "node:test";

const akar = await import("../../lib/index.js");
const T = await import("../../lib/bimbel/daftar/transaksi.js");

/** Jeda awal dan faktor pengali backoff Admin SDK Firestore (`ExponentialBackoff`): 1 detik, lalu x1,5 tiap percobaan. */
const JEDA_AWAL_MS = 1000;
const FAKTOR = 1.5;
/** Jitter bawaan SDK: jeda sebenarnya acak antara -50% dan +50% dari dasarnya. */
const JITTER_MAKS = 0.5;

/** Jeda (ms) sebelum percobaan ke-`i` (mulai 0): tidak ada sebelum percobaan pertama, lalu 1000 x 1,5^(i-1). */
function jedaSebelum(i, jitter = 0) {
  return i === 0 ? 0 : JEDA_AWAL_MS * FAKTOR ** (i - 1) * (1 + jitter);
}

/** Jumlah jeda kumulatif untuk `percobaan` kali percobaan. `jitter` +0,5 memberi kasus terburuk. */
function jumlahJeda(percobaan, jitter = 0) {
  let total = 0;
  for (let i = 0; i < percobaan; i++) total += jedaSebelum(i, jitter);
  return total;
}

const timeoutMs = (fungsi) => {
  const detik = fungsi.__endpoint.timeoutSeconds;
  assert.equal(typeof detik, "number", "timeoutSeconds fungsi harus angka");
  return detik * 1000;
};

describe("jeda percobaan ulang transaksi", () => {
  test("model: 10 percobaan butuh sekitar 75 detik (melampaui 60 detik), 6 percobaan sekitar 13 detik", () => {
    assert.ok(Math.abs(jumlahJeda(10) - 74_887.5) < 1, `10 percobaan: ${jumlahJeda(10)} ms`);
    assert.ok(jumlahJeda(10) > 60_000, "nilai lama tidak mungkin tercapai dalam timeout 60 detik");
    assert.ok(Math.abs(jumlahJeda(6) - 13_187.5) < 1, `6 percobaan: ${jumlahJeda(6)} ms`);
    assert.equal(jumlahJeda(1), 0, "percobaan pertama tanpa jeda");
  });

  test("model sama dengan ExponentialBackoff Admin SDK (jitter dimatikan)", (t) => {
    const require = createRequire(import.meta.url);
    let modul;
    try {
      modul = require(join(dirname(require.resolve("@google-cloud/firestore")), "backoff.js"));
    } catch (galat) {
      t.skip(`backoff.js SDK tidak bisa dimuat (${galat.code ?? galat.message}); periksa ulang model jeda secara manual`);
      return;
    }
    // Konstanta SDK yang dipakai model.
    assert.equal(modul.DEFAULT_BACKOFF_INITIAL_DELAY_MS, JEDA_AWAL_MS);
    assert.equal(modul.DEFAULT_BACKOFF_FACTOR, FAKTOR);
    assert.ok(modul.DEFAULT_BACKOFF_MAX_DELAY_MS >= jedaSebelum(9), "batas jeda per percobaan tidak ikut membatasi 10 percobaan pertama");

    // Dijalankan seperti Transaction.runTransaction: satu backoffAndWait sebelum SETIAP percobaan, termasuk yang pertama.
    const asli = modul.delayExecution;
    const diminta = [];
    modul.delayExecution = (fn, ms) => {
      diminta.push(ms);
      fn();
      return undefined;
    };
    return (async () => {
      try {
        const backoff = new modul.ExponentialBackoff({ jitterFactor: 0 });
        for (let i = 0; i < 10; i++) await backoff.backoffAndWait();
      } finally {
        modul.delayExecution = asli;
      }
      assert.equal(diminta.length, 10);
      diminta.forEach((ms, i) => assert.ok(Math.abs(ms - jedaSebelum(i)) < 1e-6, `percobaan ke-${i}: SDK ${ms} ms, model ${jedaSebelum(i)} ms`));
      assert.ok(Math.abs(diminta.reduce((a, b) => a + b, 0) - jumlahJeda(10)) < 1e-6);
    })();
  });
});

describe("OPSI_TRANSAKSI.maxAttempts", () => {
  const { maxAttempts } = T.OPSI_TRANSAKSI;

  test("bilangan bulat dan tidak di bawah bawaan SDK (5): rebutan penghitung perlu percobaan ulang", () => {
    assert.ok(Number.isInteger(maxAttempts), String(maxAttempts));
    assert.ok(maxAttempts >= 5, `maxAttempts ${maxAttempts}`);
  });

  for (const nama of ["daftarProgram", "batalDaftarProgram"]) {
    test(`${nama}: jumlah jeda < 0,6 x timeout fungsi (kasus rata-rata), dan kasus terburuk dengan jitter +50% < timeout`, () => {
      const batas = timeoutMs(akar[nama]);
      assert.ok(jumlahJeda(maxAttempts) < 0.6 * batas, `jeda ${jumlahJeda(maxAttempts)} ms vs 0,6 x ${batas} ms`);
      assert.ok(jumlahJeda(maxAttempts, JITTER_MAKS) < batas, `kasus terburuk ${jumlahJeda(maxAttempts, JITTER_MAKS)} ms vs ${batas} ms`);
    });
  }

  test("nilai lama (10) melanggar aturan yang sama, jadi tes ini memang menangkapnya", () => {
    for (const nama of ["daftarProgram", "batalDaftarProgram"]) assert.ok(!(jumlahJeda(10) < 0.6 * timeoutMs(akar[nama])), nama);
  });
});

describe("bukti media sosial di transaksi (A-125)", () => {
  test("buktiTersedia: berkas tersimpan hanya dihitung untuk pendaftar lama", () => {
    const m = { buktiDikirim: ["youtube"], buktiTersimpan: ["instagram"] };
    assert.deepEqual(T.buktiTersedia(m, true), ["instagram", "youtube"]);
    assert.deepEqual(T.buktiTersedia(m, false), ["youtube"]);
    assert.deepEqual(T.buktiTersedia({ buktiDikirim: [], buktiTersimpan: [] }, true), []);
    // Pemanggil langsung transaksi (uji lama) tanpa kedua kolom: tidak ada bukti.
    assert.deepEqual(T.buktiTersedia({}, true), []);
  });

  test("petaBuktiPath: jalur dihitung server; kosong menjadi null", () => {
    assert.equal(T.petaBuktiPath("p1", "u1", []), null);
    assert.deepEqual(T.petaBuktiPath("p1", "u1", ["instagram", "youtube"]), {
      instagram: "foto/p1/u1/bukti-instagram",
      youtube: "foto/p1/u1/bukti-youtube",
    });
  });
});
