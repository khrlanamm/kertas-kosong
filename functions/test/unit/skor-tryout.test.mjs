// Tes bagian murni dari skorTryout.ts (A-189): pembanding matriks, penganuliran soal, dan matriks tanpa nama. Jalankan lewat
// `npm test`; alur dengan Firestore ada di alur-skor-irt.test.mjs.
import assert from "node:assert/strict";
import { test } from "node:test";
import { bacaMatriks, batalkanSoal, matriksBerubah, matriksTanpaNama, olahMatriks, susunOlahan } from "../../lib/skorTryout.js";

const peserta = (uid, pola, sidik = `s-${uid}`) => ({ sesi: { uid, nama: `Nama ${uid}`, sekolah: "SMA" }, kerja: new Map(), pola, sidik });
const matriks = (...orang) => ({
  subtes: [
    { id: "pu", soal: ["pu1", "pu2", "pu3"] },
    { id: "pm", soal: ["pm1", "pm2"] },
  ],
  sidik: "soal",
  peserta: orang,
  soal: [],
  berjalanSampai: null,
});
const susun = (m, asal = m) => susunOlahan(olahMatriks(m), asal, { oleh: "Admin", sumber: "portal", terbit: null });

test("matriks dianggap berubah bila soal, jawaban, atau pesertanya berubah", () => {
  const a = peserta("a", { pu: "110", pm: "10" });
  const b = peserta("b", { pu: "0k1" });
  const kosong = peserta("c", {});
  const o = susun(matriks(a, b, kosong));
  assert.equal(o.skor.length, 2, "peserta tanpa pengerjaan tidak punya baris");
  assert.equal(matriksBerubah(matriks(a, b, kosong), o), false);
  assert.equal(matriksBerubah(matriks(a), o), false, "akun yang dihapus bukan perubahan");
  assert.equal(matriksBerubah({ ...matriks(a, b), sidik: "lain" }, o), true, "susunan soal berubah");
  assert.equal(matriksBerubah(matriks(a, { ...b, sidik: "lain" }), o), true, "jawaban berubah");
  assert.equal(matriksBerubah(matriks(a, b, peserta("d", { pu: "111" })), o), true, "peserta baru");
  assert.equal(matriksBerubah(matriks(a, peserta("b", {}, "kosong")), o), true, "pengerjaan satu-satunya diulang dari awal");
});

test("soal yang dianulir hilang dari hitungan, tetapi pratinjaunya tetap cocok dengan jawaban asli", () => {
  const m = matriks(peserta("a", { pu: "110", pm: "10" }), peserta("b", { pu: "0k1" }));
  const tanpa = batalkanSoal(m, ["pu2", "pm1"]);
  assert.deepEqual(tanpa.peserta.map((p) => p.pola), [{ pu: "1-0", pm: "-0" }, { pu: "0-1" }]);
  assert.deepEqual(m.peserta[0].pola, { pu: "110", pm: "10" }, "matriks asal tidak berubah");
  const o = susun(tanpa, m);
  assert.equal(o.skor.find((s) => s.uid === "a").hasil.pu.jumlah, 2);
  assert.equal(matriksBerubah(m, o), false);
  assert.throws(() => batalkanSoal(m, ["tidakAda"]), RangeError);
});

test("matriks tanpa nama: kode dari pratinjau, subtes yang tidak dimulai dan soal dianulir ditandai", () => {
  const m = matriks(peserta("a", { pu: "110", pm: "10" }), peserta("b", { pu: "0k1" }));
  const o = susun(batalkanSoal(m, ["pu3"]), m);
  const hasil = matriksTanpaNama(m, o);
  assert.equal(hasil.versi, o.versi);
  assert.deepEqual(hasil.soal[3], { id: "pm1", subtesId: "pm", nomor: 1 });
  const nilai = Object.fromEntries(hasil.baris.map((b) => [b.kode, b.nilai]));
  const kode = (uid) => o.skor.find((s) => s.uid === uid).kode;
  assert.equal(nilai[kode("a")], "11-10");
  assert.equal(nilai[kode("b")], "0k---");
  assert.ok(!/Nama|SMA|"a"|"b"/.test(JSON.stringify(hasil)));
});

test("jawaban tiap subtes dinilai dengan aturan isian pengerjaannya (A-221)", async () => {
  const dok = (id, data, koleksi) => ({ id, ref: { id, collection: () => kueri(koleksi) }, data: () => data, get: (k) => data[k] });
  const kueri = (docs) => ({ where: () => kueri(docs), get: async () => ({ docs }) });
  const kerja = (aturan) => ({ batas: { toMillis: () => 0 }, selesai: true, soalIds: ["puI", "pmI"], jawaban: { puI: "3 1/2", pmI: "3 1/2" }, ...aturan });
  const soal = ["pu", "pm"].map((subtesId) => dok(`${subtesId}I`, { subtesId, tipe: "isian", kunci: { jawaban: ["3,5"], numerik: true } }));
  const sesi = [dok("to_a", { uid: "a" }, [dok("pu", kerja({})), dok("pm", kerja({ aturanIsian: 2 }))])];
  const db = { collection: (jalur) => kueri(jalur === "sesi" ? sesi : soal) };
  const m = await bacaMatriks(db, "to", { subtes: [{ id: "pu" }, { id: "pm" }] }, 1_000_000);
  assert.deepEqual(m.peserta[0].pola, { pu: "0", pm: "1" });
});
