// Tes mesin IRT: data publik LSAT6, pemulihan parameter, dan kasus tepi. Jalankan lewat `npm test`.
import assert from "node:assert/strict";
import { test } from "node:test";
import { kalibrasi, TIDAK_DISAJIKAN } from "../../lib/irt.js";
import { acak, korelasi, matriks } from "../bantu-irt.mjs";

const dekat = (nilai, harapan, selisih, pesan = "") => assert.ok(Math.abs(nilai - harapan) <= selisih, `${pesan}: ${nilai}, seharusnya ${harapan} ± ${selisih}`);

/** Data LSAT6 (Bock & Lieberman 1970; 1000 peserta, 5 soal): jumlah peserta tiap pola jawaban 00000 sampai 11111. */
const LSAT6 = [3, 6, 2, 11, 1, 1, 3, 4, 1, 8, 0, 16, 0, 3, 2, 15, 10, 29, 14, 81, 3, 28, 15, 80, 16, 56, 21, 173, 11, 61, 28, 298];
function lsat6() {
  const x = [];
  LSAT6.forEach((jumlah, pola) => {
    for (let k = 0; k < jumlah; k++) for (let j = 0; j < 5; j++) x.push((pola >> (4 - j)) & 1);
  });
  return Int8Array.from(x);
}
const TANPA_PRIOR = { sdLogA: 100, sdB: 1000, toleransi: 1e-6, maksIterasi: 5000 };

test("Rasch pada LSAT6 sama dengan R mirt: daya beda bersama 0,755, intersep, dan log-likelihood", () => {
  const h = kalibrasi(lsat6(), 1000, 5, { model: "rasch", ...TANPA_PRIOR });
  assert.ok(h.konvergen);
  dekat(h.logLik, -2466.938, 0.005, "log-likelihood");
  dekat(h.a[0], 0.755, 0.002, "a");
  // Intersep d = -a b menurut mirt.
  [2.73, 0.999, 0.24, 1.306, 2.099].forEach((d, j) => dekat(-h.a[j] * h.b[j], d, 0.005, `d${j + 1}`));
});

test("2PL pada LSAT6 sama dengan R ltm dan mirt", () => {
  const h = kalibrasi(lsat6(), 1000, 5, { model: "2pl", ...TANPA_PRIOR });
  assert.ok(h.konvergen);
  dekat(h.logLik, -2466.653, 0.005, "log-likelihood");
  [0.825, 0.723, 0.89, 0.689, 0.658].forEach((a, j) => dekat(h.a[j], a, 0.01, `a${j + 1}`));
});

test("parameter dan kemampuan yang diketahui bisa dipulihkan", () => {
  const data = matriks(acak(11), { peserta: 3000, soal: 25 });
  const h = kalibrasi(data.x, 3000, 25, { model: "2pl", sdLogA: 0.5 });
  assert.ok(h.konvergen);
  assert.ok(korelasi(h.b, data.b) > 0.99, "kesulitan");
  assert.ok(korelasi(h.a.map(Math.log), data.a.map(Math.log)) > 0.95, "daya beda");
  // Rata-rata galat baku harus sesuai dengan kesalahan sebenarnya.
  const rms = Math.sqrt(h.theta.reduce((s, t, i) => s + (t - data.theta[i]) ** 2, 0) / 3000);
  const galat = Math.sqrt(h.galat.reduce((s, g) => s + g * g, 0) / 3000);
  dekat(galat, rms, 0.03, "galat baku");
  // Batas tertinggi yang mungkin untuk soal ini adalah √(1 - galat²).
  dekat(korelasi(h.theta, data.theta), Math.sqrt(1 - galat * galat), 0.01, "kemampuan");
});

test("Rasch: jumlah benar yang sama selalu mendapat kemampuan yang sama; 2PL bisa membedakannya", () => {
  const data = matriks(acak(5), { peserta: 200, soal: 20 });
  const benar = Array.from({ length: 200 }, (_, i) => data.x.slice(i * 20, i * 20 + 20).reduce((s, v) => s + v, 0));
  const rasch = kalibrasi(data.x, 200, 20, { model: "rasch" });
  const perJumlah = new Map();
  rasch.theta.forEach((t, i) => perJumlah.set(benar[i], [...(perJumlah.get(benar[i]) ?? []), t]));
  for (const daftar of perJumlah.values()) assert.ok(Math.max(...daftar) - Math.min(...daftar) < 1e-9);
  const dua = kalibrasi(data.x, 200, 20, { model: "2pl", sdLogA: 0.25 });
  const sama = [...perJumlah.keys()].find((k) => perJumlah.get(k).length > 3);
  const theta = dua.theta.filter((_, i) => benar[i] === sama);
  assert.ok(Math.max(...theta) - Math.min(...theta) > 0.01);
});

test("benar semua, salah semua, dan soal yang tidak disajikan tetap menghasilkan angka terhingga", () => {
  const data = matriks(acak(3), { peserta: 60, soal: 15 });
  data.x.fill(1, 0, 15);
  data.x.fill(0, 15, 30);
  data.x.fill(TIDAK_DISAJIKAN, 30, 35);
  for (const model of ["rasch", "2pl"]) {
    const h = kalibrasi(data.x, 60, 15, { model });
    assert.ok(h.konvergen, model);
    assert.ok([...h.a, ...h.b, ...h.theta, ...h.galat].every(Number.isFinite), model);
    assert.equal(Math.max(...h.theta), h.theta[0]);
    assert.equal(Math.min(...h.theta), h.theta[1]);
  }
});

test("soal yang tidak disajikan tidak dihitung salah", () => {
  const data = matriks(acak(8), { peserta: 400, soal: 20 });
  const penuh = kalibrasi(data.x, 400, 20, { model: "rasch" });
  const bolong = Int8Array.from(data.x);
  for (let i = 0; i < 200; i++) bolong[i * 20] = TIDAK_DISAJIKAN;
  const h = kalibrasi(bolong, 400, 20, { model: "rasch" });
  dekat(h.b[0], penuh.b[0], 0.35, "kesulitan soal yang disajikan ke separuh peserta");
  assert.ok(korelasi(h.theta, penuh.theta) > 0.98);
});

test("ukuran matriks yang salah ditolak", () => {
  assert.throws(() => kalibrasi(new Int8Array(5), 2, 3, { model: "rasch" }), RangeError);
});
