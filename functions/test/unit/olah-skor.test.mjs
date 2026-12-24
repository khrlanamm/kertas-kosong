// Tes pengolahan skor tryout (A-189): model, skala, peringatan, dan hasil olahan developer. Jalankan lewat `npm test`.
import assert from "node:assert/strict";
import { test } from "node:test";
import { hitungPola, olahSubtes, olahTryout, pakaiSkorLuar, ringkas } from "../../lib/olahSkor.js";
import { acak, matriks, polaDari } from "../bantu-irt.mjs";

const idSoal = (n, awal = "s") => Array.from({ length: n }, (_, i) => `${awal}${i + 1}`);
const data = (benih, peserta, soal, opsi = {}) => polaDari(matriks(acak(benih), { peserta, soal, c: 0.1, ...opsi }).x, soal);
const kode = (olah) => olah.peringatan.map((p) => p.kode);

/** Tryout dua subtes; peserta ke-i mengerjakan subtes yang `polaPu[i]`/`polaPm[i]`-nya ada. */
function tryout(polaPu, polaPm, soal = 20) {
  const jumlah = Math.max(polaPu.length, polaPm.length);
  const peserta = Array.from({ length: jumlah }, (_, i) => ({
    uid: `u${i}`,
    nama: `Peserta ${String(i).padStart(3, "0")}`,
    sekolah: "SMA",
    pola: { ...(polaPu[i] === undefined ? {} : { pu: polaPu[i] }), ...(polaPm[i] === undefined ? {} : { pm: polaPm[i] }) },
  }));
  return olahTryout([{ id: "pu", soal: idSoal(soal, "pu") }, { id: "pm", soal: idSoal(soal, "pm") }], peserta);
}

test("model mengikuti jumlah peserta: 2PL mulai 100, Rasch 50-99, di bawahnya tanpa skor skala", () => {
  const olah = (n) => olahSubtes({ id: "pu", soal: idSoal(20) }, data(1, n, 20));
  assert.equal(olah(100).ringkasan.model, "2pl");
  assert.equal(olah(99).ringkasan.model, "rasch");
  assert.ok(kode(olah(99)).includes("peserta-sedikit"));
  assert.equal(olah(50).ringkasan.model, "rasch");
  const kurang = olah(49);
  assert.equal(kurang.ringkasan.model, "mentah");
  assert.equal(kurang.ringkasan.skor, null);
  assert.ok(kurang.skor.every((s) => s === null));
  assert.ok(kode(kurang).includes("peserta-kurang"));
});

test("skor berskala rata-rata 500 dan simpangan baku 100, dalam batas 200-1000", () => {
  const { ringkasan, skor } = olahSubtes({ id: "pu", soal: idSoal(30) }, data(2, 200, 30));
  assert.ok(Math.abs(ringkasan.skor.rata - 500) < 1);
  assert.ok(Math.abs(ringkasan.skor.sd - 100) < 1);
  assert.ok(skor.every((s) => s >= 200 && s <= 1000));
  assert.equal(ringkasan.skor.histogram.length, 16);
  assert.equal(ringkasan.skor.histogram.reduce((a, b) => a + b), 200);
  assert.ok(ringkasan.konvergen);
  assert.ok(ringkasan.korelasiMentah > 0.98);
  assert.ok(ringkasan.galat > 20 && ringkasan.galat < 70);
});

test("histogram: tepi 200 dan 1000 masuk kotak pertama dan terakhir", () => {
  const r = ringkas([200, 249.99, 250, 799, 800, 999, 1000]);
  assert.deepEqual([r.histogram[0], r.histogram[1], r.histogram[11], r.histogram[12], r.histogram[15]], [2, 1, 1, 1, 2]);
  assert.deepEqual(ringkas([]), { peserta: 0, rata: 0, sd: 0, min: 0, maks: 0, histogram: new Array(16).fill(0) });
});

test("lembar tanpa jawaban bernilai 200 dan tidak menggeser skor peserta lain", () => {
  const pola = data(4, 150, 20);
  const biasa = olahSubtes({ id: "pu", soal: idSoal(20) }, pola);
  const dengan = olahSubtes({ id: "pu", soal: idSoal(20) }, [...pola, ...new Array(15).fill("k".repeat(20))]);
  assert.deepEqual(dengan.skor.slice(0, 150), biasa.skor);
  assert.ok(dengan.skor.slice(150).every((s) => s === 200));
  assert.equal(dengan.ringkasan.lembarKosong, 15);
  assert.equal(dengan.ringkasan.peserta, 150);
});

test("soal kosong dihitung salah untuk skor, tetapi dilaporkan terpisah", () => {
  assert.deepEqual(hitungPola("1k0-1"), { benar: 2, kosong: 1, jumlah: 4 });
  const pola = data(4, 120, 20);
  const kosong = pola.map((p) => p.replaceAll("0", "k"));
  // Baris yang salah semua menjadi lembar kosong, jadi disisihkan dari perbandingan.
  const pakai = pola.map((p, i) => i).filter((i) => pola[i].includes("1"));
  const a = olahSubtes({ id: "pu", soal: idSoal(20) }, pakai.map((i) => pola[i]));
  const b = olahSubtes({ id: "pu", soal: idSoal(20) }, pakai.map((i) => kosong[i]));
  assert.deepEqual(a.skor, b.skor);
});

test("kunci yang salah terdeteksi, soal sehat tidak menjadi merah", () => {
  const { x } = matriks(acak(21), { peserta: 300, soal: 20 });
  const pola = polaDari(x, 20).map((p) => p.slice(0, 6) + (p[6] === "1" ? "0" : "1") + p.slice(7));
  const { ringkasan, peringatan } = olahSubtes({ id: "pu", soal: idSoal(20) }, pola);
  assert.equal(ringkasan.soal[6].tanda, "merah");
  assert.ok(ringkasan.soal[6].dayaBeda < 0);
  assert.deepEqual(peringatan.filter((p) => p.tingkat === "merah").map((p) => p.soalId), ["s7"]);
});

test("soal tanpa jawaban benar, soal terlalu mudah, dan soal yang tidak merata ditandai", () => {
  const pola = data(9, 120, 20).map((p, i) => `01${i < 60 ? "-" : p[2]}${p.slice(3)}`);
  const { ringkasan, peringatan } = olahSubtes({ id: "pu", soal: idSoal(20) }, pola);
  assert.equal(ringkasan.soal[0].tanda, "merah");
  assert.equal(ringkasan.soal[0].a, null, "soal yang salah semua tidak ikut kalibrasi");
  assert.equal(ringkasan.soal[1].tanda, "kuning");
  assert.equal(ringkasan.soal[2].disajikan, 60);
  assert.deepEqual(peringatan.map((p) => [p.kode, p.soalId]), [["soal-tanpa-benar", "s1"], ["soal-tidak-merata", "s3"]]);
});

test("soal yang dianulir (tidak disajikan ke siapa pun) tidak merusak keandalan dan tidak diperingatkan", () => {
  const pola = data(9, 120, 20).map((p) => `-${p.slice(1)}`);
  const { ringkasan, peringatan } = olahSubtes({ id: "pu", soal: idSoal(20) }, pola);
  assert.ok(ringkasan.kr20 > 0.5);
  assert.equal(ringkasan.konvergen, true);
  assert.ok(!peringatan.some((p) => p.soalId === "s1"));
});

test("subtes yang tidak bisa membedakan peserta tidak diberi skor skala", () => {
  const { ringkasan, peringatan } = olahSubtes({ id: "pu", soal: idSoal(20) }, new Array(60).fill("1".repeat(20)));
  assert.equal(ringkasan.model, "mentah");
  assert.equal(ringkasan.kr20, null);
  assert.ok(peringatan.some((p) => p.kode === "soal-kurang"));
});

test("tryout: subtes yang tidak dimulai bernilai 200 di rata-rata, peringkat dan kode mengikuti rata-rata", () => {
  const o = tryout(data(31, 120, 20), data(32, 119, 20));
  assert.equal(o.peserta, 120);
  const sebagian = o.skor.find((p) => p.uid === "u119");
  assert.equal(sebagian.hasil.pm, undefined);
  assert.equal(sebagian.rata, Math.round(((sebagian.hasil.pu.skor + 200) / 2) * 100) / 100);
  assert.deepEqual(o.skor.map((p) => p.kode).slice(0, 2), ["P001", "P002"]);
  for (let i = 1; i < o.skor.length; i++) assert.ok(o.skor[i - 1].rata >= o.skor[i].rata);
  assert.equal(o.gabungan.peserta, 120);
  assert.equal(o.bisaTerbit, true);
});

test("tryout: satu subtes tanpa skor skala meniadakan rata-rata, statusnya merah tetapi tetap bisa terbit", () => {
  const o = tryout(data(31, 120, 20), data(32, 30, 20));
  assert.ok(o.skor.every((p) => p.rata === null));
  assert.equal(o.gabungan.peserta, 0);
  assert.equal(o.status, "merah");
  assert.equal(o.bisaTerbit, true);
  assert.ok(o.skor.every((p) => typeof p.hasil.pu.skor === "number"));
});

test("peserta tanpa subtes apa pun tidak ikut, dan peringatan merah tampil lebih dulu", () => {
  const o = olahTryout([{ id: "pu", soal: idSoal(20) }], [...data(6, 60, 20).map((p, i) => ({ uid: `u${i}`, nama: `N${i}`, sekolah: "", pola: { pu: `0${p.slice(1)}` } })), { uid: "x", nama: "X", sekolah: "", pola: {} }]);
  assert.equal(o.peserta, 60);
  const tingkat = o.peringatan.map((p) => p.tingkat);
  assert.deepEqual(tingkat, [...tingkat].sort((a, b) => (a === b ? 0 : a === "merah" ? -1 : 1)));
  assert.equal(tingkat[0], "merah");
});

test("hasil olahan developer: skor diganti, kode tetap, peringatan perhitungan hilang", () => {
  const o = tryout(data(31, 120, 20), data(32, 30, 20));
  const pm = Object.fromEntries(o.skor.filter((p) => p.hasil.pm).map((p, i) => [p.kode, 400 + i]));
  const baru = pakaiSkorLuar(o, { pm });
  assert.equal(baru.subtes[1].model, "luar");
  assert.equal(baru.subtes[0].model, "2pl", "subtes lain tidak berubah");
  assert.ok(baru.skor.every((p) => typeof p.rata === "number"));
  assert.ok(!baru.peringatan.some((p) => p.subtesId === "pm" && p.kode === "peserta-kurang"));
  for (const p of baru.skor) if (pm[p.kode]) assert.equal(p.hasil.pm.skor, pm[p.kode]);
  const kodeLama = new Map(o.skor.map((p) => [p.uid, p.kode]));
  assert.ok(baru.skor.every((p) => kodeLama.get(p.uid) === p.kode));
  assert.equal(o.subtes[1].model, "mentah", "olahan asal tidak ikut berubah");
});

test("hasil olahan developer yang tidak lengkap atau di luar skala ditolak", () => {
  assert.throws(() => pakaiSkorLuar(tryout(data(20, 60, 20), data(21, 60, 20)), {}), /tidak memuat skor/);
  const o = tryout(data(31, 60, 20), data(32, 60, 20));
  const lengkap = Object.fromEntries(o.skor.map((p) => [p.kode, 500]));
  assert.throws(() => pakaiSkorLuar(o, { xx: lengkap }), /xx tidak ada/);
  assert.throws(() => pakaiSkorLuar(o, { pm: { ...lengkap, P001: 1100 } }), /P001/);
  assert.throws(() => pakaiSkorLuar(o, { pm: { ...lengkap, P999: 500 } }), /P999/);
  const { P002: _, ...kurang } = lengkap;
  assert.throws(() => pakaiSkorLuar(o, { pm: kurang }), /P002/);
});
