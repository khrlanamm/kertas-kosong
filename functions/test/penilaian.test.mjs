import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { acakSoal, bacaAngka, jawabanBenar, keAngkaLama, nilaiSubtes, skorBerbobot, skorRataSesi } from "../lib/penilaian.js";

test("pilihan ganda: hanya kunci yang benar", () => {
  const soal = { tipe: "pg", kunci: "c" };
  assert.equal(jawabanBenar(soal, "c"), true);
  assert.equal(jawabanBenar(soal, "a"), false);
  assert.equal(jawabanBenar(soal, undefined), false);
  assert.equal(jawabanBenar(soal, ["c"]), false);
});

test("pilihan ganda kompleks: semua pilihan harus tepat", () => {
  const soal = { tipe: "pgk", kunci: ["a", "d"] };
  assert.equal(jawabanBenar(soal, ["d", "a"]), true);
  assert.equal(jawabanBenar(soal, ["a"]), false);
  assert.equal(jawabanBenar(soal, ["a", "d", "e"]), false);
  assert.equal(jawabanBenar(soal, []), false);
});

test("tabel benar-salah: setiap pernyataan harus tepat dan terisi", () => {
  const soal = {
    tipe: "bs",
    pernyataan: [{ id: "p1" }, { id: "p2" }, { id: "p3" }],
    kunci: { p1: true, p2: false, p3: true },
  };
  assert.equal(jawabanBenar(soal, { p1: true, p2: false, p3: true }), true);
  assert.equal(jawabanBenar(soal, { p1: true, p2: false }), false);
  assert.equal(jawabanBenar(soal, { p1: true, p2: true, p3: true }), false);
});

test("isian angka: koma desimal, pecahan, dan toleransi", () => {
  assert.equal(keAngkaLama("2,5"), 2.5);
  assert.equal(keAngkaLama("2.5"), 2.5);
  assert.equal(keAngkaLama("1.250,5"), 1250.5);
  assert.equal(keAngkaLama("3/4"), 0.75);
  assert.equal(keAngkaLama("abc"), null);
  assert.equal(keAngkaLama("1/0"), null);

  const soal = { tipe: "isian", kunci: { jawaban: ["0,75"], numerik: true } };
  assert.equal(jawabanBenar(soal, "3/4"), true);
  assert.equal(jawabanBenar(soal, " 0.75 "), true);
  assert.equal(jawabanBenar(soal, "0,7"), false);

  const toleran = { tipe: "isian", kunci: { jawaban: ["3,14"], numerik: true, toleransi: 0.01 } };
  assert.equal(jawabanBenar(toleran, "3,15"), true);
  assert.equal(jawabanBenar(toleran, "3,2"), false);
});

test("isian teks: tidak peka huruf besar dan spasi berlebih", () => {
  const soal = { tipe: "isian", kunci: { jawaban: ["fotosintesis", "foto sintesis"], numerik: false } };
  assert.equal(jawabanBenar(soal, "  Fotosintesis "), true);
  assert.equal(jawabanBenar(soal, "foto   sintesis"), true);
  assert.equal(jawabanBenar(soal, "respirasi"), false);
  assert.equal(jawabanBenar(soal, ""), false);
});

// Aturan isian 2 (A-221). Tes di atas memanggil tanpa aturan: begitulah pengerjaan lama dinilai, dan itu tidak boleh berubah.
const vektorIsian = JSON.parse(readFileSync(new URL("./fixtures/bimbel/vektor-isian.json", import.meta.url), "utf8"));
const isian = (numerik, ...jawaban) => ({ tipe: "isian", kunci: { jawaban, numerik } });

test("aturan isian 2: angka dibaca menurut vektor yang juga dipakai tes Dart", () => {
  for (const { teks, bacaan } of vektorIsian.angka) assert.deepEqual(bacaAngka(teks), bacaan, JSON.stringify(teks));
});

test("aturan isian 2: ribuan bertitik dan pecahan campuran dinilai menurut artinya", () => {
  for (const [kunci, benar, salah] of [
    ["1250", ["1.250", "1 250", "1250", "1.250,0", "2.500/2"], ["1251", "12 50", "1,250.5"]],
    ["1,25", ["1.250", "1,25"], ["125"]],
    ["1250000", ["1.250.000"], ["1.250"]],
    ["125", ["125"], ["1.250"]],
    ["3,5", ["3 1/2", "3,5"], ["31/2", "15,5"]],
    ["-3", ["\u22123", "\u20133", "-3"], ["3"]],
  ]) {
    for (const j of benar) assert.equal(jawabanBenar(isian(true, kunci), j, 2), true, `kunci ${kunci}, jawaban ${j}`);
    for (const j of salah) assert.equal(jawabanBenar(isian(true, kunci), j, 2), false, `kunci ${kunci}, jawaban ${j}`);
  }
  const toleran = { tipe: "isian", kunci: { jawaban: ["3,14"], numerik: true, toleransi: 0.01 } };
  assert.equal(jawabanBenar(toleran, "3 3/20", 2), true, "3,15 masih dalam toleransi");
  assert.equal(jawabanBenar(toleran, "3,2", 2), false);
});

test("aturan isian 2: kata yang tampak sama dinilai sama", () => {
  for (const { jawaban, kunci, sama } of vektorIsian.teks) assert.equal(jawabanBenar(isian(false, kunci), jawaban, 2), sama, JSON.stringify(jawaban));
});

test("pengerjaan tanpa aturan isian tetap dinilai dengan cara lama", () => {
  assert.equal(jawabanBenar(isian(true, "1250"), "1.250"), false);
  assert.equal(jawabanBenar(isian(true, "3,5"), "3 1/2"), false);
  assert.equal(jawabanBenar(isian(true, "15,5"), "3 1/2"), true);
  assert.equal(jawabanBenar(isian(false, "Jum'at"), "Jum\u2019at"), false);
  assert.equal(jawabanBenar(isian(false, "surabaya"), "surabaya."), false);
});

test("pengerjaan tanpa aturan isian: kunci yang hanya dikenal aturan 2 tetap bisa dijawab benar", () => {
  // Kunci diperbaiki admin sesudah tryoutnya dikerjakan. Editor menerimanya karena terbaca dengan aturan 2.
  for (const [kunci, benar, salah] of [
    ["\u22123", ["-3", "-3,0"], ["3", "\u22123"]],
    ["1.250.000", ["1250000", "1.250.000,0"], ["1250", "1.250.000"]],
    ["1/\u22124", ["-0,25", "1/-4"], ["0,25"]],
  ]) {
    for (const j of benar) assert.equal(jawabanBenar(isian(true, kunci), j), true, `kunci ${kunci}, jawaban ${j}`);
    for (const j of salah) assert.equal(jawabanBenar(isian(true, kunci), j), false, `kunci ${kunci}, jawaban ${j}`);
  }
  // Kunci yang dikenal aturan 1 tetap dibaca dengan aturan 1, supaya skor lama tidak berubah.
  assert.equal(jawabanBenar(isian(true, "3 1/2"), "3 1/2"), true);
  assert.equal(jawabanBenar(isian(true, "3 1/2"), "3,5"), false);
  assert.equal(jawabanBenar(isian(true, "1.250"), "1250"), false);
});

test("aturan isian 2: desimal yang ditulis dengan titik-titik dinilai seperti sebelumnya", () => {
  const sepertiga = { tipe: "isian", kunci: { jawaban: ["1/3"], numerik: true, toleransi: 0.01 } };
  for (const j of ["0,333...", "0,33..", "0,333\u2026"]) assert.equal(jawabanBenar(sepertiga, j, 2), true, j);
  assert.equal(jawabanBenar(sepertiga, "0,333..."), true, "aturan 1 juga membacanya");
});

test("nilai subtes memakai aturan isian pengerjaannya", () => {
  const soal = [{ id: "s1", ...isian(true, "1250") }, { id: "s2", tipe: "pg", kunci: "a" }];
  const jawaban = { s1: "1.250", s2: "a" };
  assert.equal(nilaiSubtes(soal, jawaban, undefined).benar, 1);
  assert.equal(nilaiSubtes(soal, jawaban, 2).benar, 2);
});

test("jawaban yang jauh lebih panjang dari kolomnya langsung salah, dengan aturan mana pun", () => {
  const raksasa = "a" + "\u0315\u0300\u05ae\u0300".repeat(50_000);
  const seratus = "ab".repeat(50);
  for (const aturan of [undefined, 2]) {
    const mulai = performance.now();
    assert.equal(jawabanBenar(isian(false, "a"), raksasa, aturan), false);
    assert.ok(performance.now() - mulai < 50, "tidak menahan penilaian peserta lain");
    assert.equal(jawabanBenar(isian(false, seratus), seratus, aturan), true);
    assert.equal(jawabanBenar({ tipe: "pgk", kunci: ["a"] }, Array(10_000).fill("a"), aturan), false);
  }
});

test("nilai subtes menghitung jumlah benar", () => {
  const soal = [
    { id: "s1", tipe: "pg", kunci: "a" },
    { id: "s2", tipe: "pg", kunci: "b" },
    { id: "s3", tipe: "isian", kunci: { jawaban: ["10"], numerik: true } },
  ];
  const hasil = nilaiSubtes(soal, { s1: "a", s2: "c", s3: "10,0" });
  assert.equal(hasil.benar, 2);
  assert.equal(hasil.jumlah, 3);
  assert.equal(hasil.kosong, 0);
  assert.deepEqual(hasil.rincian, { s1: true, s2: false, s3: true });
});

test("soal kosong: tidak ada jawaban, pilihan tidak dicentang, atau isian hanya spasi", () => {
  const soal = [
    { id: "s1", tipe: "pg", kunci: "a" },
    { id: "s2", tipe: "pgk", kunci: ["a"] },
    { id: "s3", tipe: "isian", kunci: { jawaban: ["10"], numerik: true } },
    { id: "s4", tipe: "bs", kunci: { p1: true, p2: false } },
    { id: "s5", tipe: "pg", kunci: "a" },
  ];
  const hasil = nilaiSubtes(soal, { s2: [], s3: "  ", s4: {}, s5: "b" });
  assert.equal(hasil.kosong, 4);
  assert.equal(hasil.benar, 0);
  assert.equal(nilaiSubtes(soal, { s4: { p1: true } }).kosong, 4, "tabel yang terisi sebagian bukan kosong");
});

test("skor berbobot: skala 200-1000 dan soal sulit lebih berharga", () => {
  const ids = ["mudah", "sulit"];
  const rincian = [
    { mudah: true, sulit: true },
    { mudah: true, sulit: false },
    { mudah: false, sulit: true },
    { mudah: true, sulit: false },
  ];
  const { skor, bobot } = skorBerbobot(rincian, ids);
  assert.equal(skor[0], 1000);
  assert.ok(bobot.sulit > bobot.mudah);
  assert.ok(skor[2] > skor[1], "menjawab soal sulit dinilai lebih tinggi daripada soal mudah");
  assert.equal(skorBerbobot([{ mudah: false, sulit: false }], ids).skor[0], 200);
});

test("skor rata-rata menghitung subtes yang tidak dikerjakan sebagai 200", () => {
  const ids = ["pu", "pk", "pm"];
  const sebagian = skorRataSesi(ids, { pu: { skor: 1000 } });
  const lengkap = skorRataSesi(ids, { pu: { skor: 700 }, pk: { skor: 700 }, pm: { skor: 700 } });
  assert.equal(sebagian, 466.67);
  assert.ok(lengkap > sebagian, "peserta lengkap mengungguli peserta satu subtes");
  assert.equal(skorRataSesi(ids, {}), null);
});

test("acak soal menjaga soal satu bacaan tetap berdampingan", () => {
  const soal = [
    { id: "1", stimulusId: "A" },
    { id: "2", stimulusId: "A" },
    { id: "3", stimulusId: null },
    { id: "4", stimulusId: "B" },
    { id: "5", stimulusId: "B" },
    { id: "6", stimulusId: null },
  ];
  for (let n = 0; n < 50; n++) {
    const hasil = acakSoal(soal).map((s) => s.id);
    assert.equal(hasil.length, 6);
    assert.equal(Math.abs(hasil.indexOf("1") - hasil.indexOf("2")), 1);
    assert.equal(Math.abs(hasil.indexOf("4") - hasil.indexOf("5")), 1);
  }
});
