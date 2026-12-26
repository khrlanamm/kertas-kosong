// Tes murni salinan bank soal ke tryout (kontrak bagian 4.14, 4.15, 8.8, A-25): validasi bentuk dan kunci, pemeta bank ke
// dokumen soal/stimulus, rencana salinan, penulis ulang URL gambar, dan penyalin gambar (bucket palsu). Tanpa emulator.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { describe, test } from "node:test";

const G = await import("../../lib/bimbel/banksoal/salin/gambar.js");
const P = await import("../../lib/bimbel/banksoal/salin/pemeta.js");
const R = await import("../../lib/bimbel/banksoal/salin/rencana.js");
const Y = await import("../../lib/bimbel/banksoal/salin/penyalinGambar.js");
const N = await import("../../lib/penilaian.js");
const S = await import("../../lib/bimbel/skema.js");

const fixture = JSON.parse(readFileSync(new URL("../fixtures/bimbel/bank-soal.json", import.meta.url), "utf8"));
const fixtureSah = (nama) => structuredClone(fixture.sah.find((x) => x.nama === nama).data);

const BUCKET = "demo-bucket.appspot.com";
const KONTEKS = G.buatKonteksGambar(BUCKET, {});
const KONTEKS_EMULATOR = G.buatKonteksGambar(BUCKET, { FIREBASE_STORAGE_EMULATOR_HOST: "127.0.0.1:9199" });
const unduhan = (path, { bucket = BUCKET, host = "firebasestorage.googleapis.com", skema = "https", token = "tok1" } = {}) =>
  `${skema}://${host}/v0/b/${bucket}/o/${encodeURIComponent(path)}?alt=media&token=${token}`;

const opsi = (n = 5) => ["A", "B", "C", "D", "E"].slice(0, n).map((id) => ({ id, teks: `Pilihan ${id}` }));
const pg = (o = {}) => ({ tipe: "pg", teks: "Soal pg", opsi: opsi(), pernyataan: [], labelBs: [], kunci: "B", pembahasan: "Bahas.", stimulus: null, kelompok: "", status: "disetujui", ...o });
const pgk = (o = {}) => ({ ...pg({ tipe: "pgk", teks: "Soal pgk", kunci: ["A", "C"] }), ...o });
const bs = (o = {}) => ({
  tipe: "bs",
  teks: "Soal bs",
  opsi: [],
  pernyataan: [{ id: "p1", teks: "Pernyataan satu" }, { id: "p2", teks: "Pernyataan dua" }],
  labelBs: ["Benar", "Salah"],
  kunci: { p1: true, p2: false },
  pembahasan: "",
  stimulus: null,
  kelompok: "",
  status: "disetujui",
  ...o,
});
const isian = (o = {}) => ({
  tipe: "isian",
  teks: "Soal isian",
  opsi: [],
  pernyataan: [],
  labelBs: [],
  kunci: { jawaban: ["4"], numerik: true, toleransi: 0 },
  pembahasan: "",
  stimulus: null,
  kelompok: "",
  status: "disetujui",
  ...o,
});
const bacaan = (judul = "Bacaan", teks = "Teks bacaan.") => ({ judul, teks });

// ------------------------------------------------------------------ gambar.ts

describe("buatKonteksGambar", () => {
  test("produksi: asal https dan tanpa host emulator", () => {
    assert.deepEqual(G.buatKonteksGambar(BUCKET, {}), { bucket: BUCKET, asal: "https://firebasestorage.googleapis.com", hostEmulator: [] });
  });

  test("emulator: asal http dari FIREBASE_STORAGE_EMULATOR_HOST dan alias loopback berport sama", () => {
    const k = G.buatKonteksGambar(BUCKET, { FIREBASE_STORAGE_EMULATOR_HOST: "127.0.0.1:9199" });
    assert.equal(k.asal, "http://127.0.0.1:9199");
    assert.deepEqual([...k.hostEmulator].sort(), ["127.0.0.1:9199", "[::1]:9199", "localhost:9199"]);
    const k6 = G.buatKonteksGambar(BUCKET, { FIREBASE_STORAGE_EMULATOR_HOST: "[::1]:9199" });
    assert.equal(k6.asal, "http://[::1]:9199");
    assert.ok(k6.hostEmulator.includes("localhost:9199"));
  });

  test("nama bucket kosong atau tak ada menjadi null", () => {
    assert.equal(G.buatKonteksGambar(undefined, {}).bucket, null);
    assert.equal(G.buatKonteksGambar("", {}).bucket, null);
    assert.equal(G.buatKonteksGambar(null, {}).bucket, null);
  });
});

describe("klasifikasiGambar", () => {
  test("berkas bank di bucket sendiri (URL unduhan editor) disalin", () => {
    assert.deepEqual(G.klasifikasiGambar(unduhan("bank/uidTentor1/1700000000-grafik.png"), KONTEKS), {
      jenis: "bank",
      path: "bank/uidTentor1/1700000000-grafik.png",
    });
  });

  test("URL tanpa token atau tanpa alt=media tetap dikenali", () => {
    const polos = `https://firebasestorage.googleapis.com/v0/b/${BUCKET}/o/bank%2Fuid1%2Fa.webp`;
    assert.equal(G.klasifikasiGambar(polos, KONTEKS).jenis, "bank");
  });

  test("host dengan titik di akhir tetap host Storage", () => {
    const u = unduhan("bank/uid1/a.png", { host: "firebasestorage.googleapis.com." });
    assert.equal(G.klasifikasiGambar(u, KONTEKS).jenis, "bank");
  });

  test("emulator: http ke host emulator dikenali, di produksi ditolak", () => {
    const u = unduhan("bank/uid1/a.png", { host: "127.0.0.1:9199", skema: "http" });
    assert.equal(G.klasifikasiGambar(u, KONTEKS_EMULATOR).jenis, "bank");
    assert.equal(G.klasifikasiGambar(u.replace("127.0.0.1", "localhost"), KONTEKS_EMULATOR).jenis, "bank");
    assert.deepEqual(G.klasifikasiGambar(u, KONTEKS), { jenis: "ditolak", alasan: "tautan" });
  });

  test("emulator: bucket lain pada host emulator ditolak, bukan dianggap luar", () => {
    const u = unduhan("bank/uid1/a.png", { host: "127.0.0.1:9199", skema: "http", bucket: "lain.appspot.com" });
    assert.deepEqual(G.klasifikasiGambar(u, KONTEKS_EMULATOR), { jenis: "ditolak", alasan: "jalur" });
  });

  test("situs sendiri dibiarkan; https dari host lain ditolak karena portal tidak menampilkannya (A-226)", () => {
    for (const u of ["https://kertaskosong.id/gambar/grafik.png", "https://KertasKosong.id/a.png", "https://kertas-kosong.web.app/a.png"]) {
      assert.deepEqual(G.klasifikasiGambar(u, KONTEKS), { jenis: "situs" }, u);
    }
    for (const u of [
      "https://contoh.id/gambar.png",
      "https://cdn.contoh.id/a/b.jpg?x=1",
      "https://firebasestorage.googleapis.com.evil.id/v0/b/x/o/y",
      "https://kertaskosong.id.evil.id/a.png",
      "https://portal.kertaskosong.id/a.png",
      "https://kertaskosong.id:8443/a.png",
      "https://kertaskosong.id./a.png",
    ]) {
      assert.deepEqual(G.klasifikasiGambar(u, KONTEKS), { jenis: "ditolak", alasan: "luar" }, u);
    }
  });

  test("bucket proyek lain di host Storage diperlakukan sebagai luar", () => {
    assert.deepEqual(G.klasifikasiGambar(unduhan("bank/uid1/a.png", { bucket: "proyek-lain.appspot.com" }), KONTEKS), { jenis: "ditolak", alasan: "luar" });
  });

  test("bukan https ditolak: http, javascript:, data:, relatif, kosong, gs:", () => {
    for (const u of [
      "http://contoh.id/a.png",
      "javascript:alert(1)",
      "data:image/svg+xml,<svg onload=alert(1)>",
      "gambar.png",
      "//contoh.id/a.png",
      "",
      "gs://demo-bucket.appspot.com/bank/uid1/a.png",
      "ftp://contoh.id/a.png",
      "http://firebasestorage.googleapis.com/v0/b/demo-bucket.appspot.com/o/bank%2Fuid1%2Fa.png",
    ]) {
      assert.deepEqual(G.klasifikasiGambar(u, KONTEKS), { jenis: "ditolak", alasan: "tautan" }, JSON.stringify(u));
    }
  });

  test("tautan berkredensial ditolak", () => {
    assert.deepEqual(G.klasifikasiGambar("https://admin:rahasia@contoh.id/a.png", KONTEKS), { jenis: "ditolak", alasan: "tautan" });
    assert.deepEqual(G.klasifikasiGambar("https://admin@contoh.id/a.png", KONTEKS), { jenis: "ditolak", alasan: "tautan" });
  });

  test("berkas bucket sendiri di luar bank/ ditolak (foto, materi, soal, jalur terlalu pendek atau dalam)", () => {
    for (const path of [
      "foto/prog1/uid1/formal",
      "materi/prog1/A_pu_1/A_pu_1_1.pdf",
      "soal/ujian1/a.png",
      "bank",
      "bank/uid1",
      "bank/uid1/sub/a.png",
      "Bank/uid1/a.png",
      "bank//a.png",
      "bank/uid1/",
    ]) {
      assert.deepEqual(G.klasifikasiGambar(unduhan(path), KONTEKS), { jenis: "ditolak", alasan: "jalur" }, path);
    }
  });

  test("path traversal ditolak, termasuk yang dikodekan", () => {
    const mentah = [
      "https://firebasestorage.googleapis.com/v0/b/demo-bucket.appspot.com/o/bank%2F..%2Ffoto%2Fprog1%2Fuid1%2Fformal",
      "https://firebasestorage.googleapis.com/v0/b/demo-bucket.appspot.com/o/bank%2Fuid1%2F..",
      "https://firebasestorage.googleapis.com/v0/b/demo-bucket.appspot.com/o/bank%2Fuid1%2F..%2F..%2Ffoto%2Fx",
      "https://firebasestorage.googleapis.com/v0/b/demo-bucket.appspot.com/o/bank%2Fuid1%2Fa..b.png",
      "https://firebasestorage.googleapis.com/v0/b/demo-bucket.appspot.com/o/bank%2F%2E%2E%2Ffoto%2Fx",
      "https://firebasestorage.googleapis.com/v0/b/demo-bucket.appspot.com/o/bank%252F..%252Ffoto",
      "https://firebasestorage.googleapis.com/v0/b/demo-bucket.appspot.com/o/bank%2Fuid1%2Fa%00.png",
      "https://firebasestorage.googleapis.com/v0/b/demo-bucket.appspot.com/o/bank%5Cuid1%5Ca.png",
      "https://firebasestorage.googleapis.com/v0/b/demo-bucket.appspot.com/o/bank%2Fuid1%2F%E0%A4%A.png",
    ];
    for (const u of mentah) assert.deepEqual(G.klasifikasiGambar(u, KONTEKS), { jenis: "ditolak", alasan: "jalur" }, u);
  });

  test("host Storage dengan bentuk jalur lain ditolak, dan bucket tak dikenal ditolak", () => {
    for (const u of [
      `https://firebasestorage.googleapis.com/v0/b/${BUCKET}/o`,
      `https://firebasestorage.googleapis.com/v0/b/${BUCKET}/o/`,
      `https://firebasestorage.googleapis.com/v0/b/${BUCKET}`,
      `https://firebasestorage.googleapis.com/download/storage/v1/b/${BUCKET}/o/bank%2Fuid1%2Fa.png`,
    ]) {
      assert.deepEqual(G.klasifikasiGambar(u, KONTEKS), { jenis: "ditolak", alasan: "jalur" }, u);
    }
    const tanpaBucket = G.buatKonteksGambar(null, {});
    assert.deepEqual(G.klasifikasiGambar(unduhan("bank/uid1/a.png"), tanpaBucket), { jenis: "ditolak", alasan: "jalur" });
    assert.deepEqual(G.klasifikasiGambar("https://kertaskosong.id/a.png", tanpaBucket), { jenis: "situs" });
  });

  test("alasanDitolak memakai pesan yang sesuai", () => {
    assert.equal(G.alasanDitolak("tautan"), "Gambar harus memakai tautan https.");
    assert.equal(G.alasanDitolak("jalur"), "Gambar di soal ini tidak bisa disalin. Buka soalnya di bank soal, hapus gambarnya, lalu unggah lagi.");
    assert.equal(G.alasanDitolak("luar"), "Gambar dari situs luar tidak tampil di portal. Unggah gambarnya.");
  });
});

describe("jalurBankAman", () => {
  test("hanya bank/{uid}/{berkas} dengan karakter aman", () => {
    assert.equal(G.jalurBankAman("bank/uid1/a.png"), "bank/uid1/a.png");
    assert.equal(G.jalurBankAman("bank/Uid-1_x/1700-gambar_1.JPG"), "bank/Uid-1_x/1700-gambar_1.JPG");
    for (const salah of ["bank/uid1/a b.png", "bank/uid1/é.png", "bank/-uid/a.png", "bank/uid1/.", "bank/uid1/..", "bank/uid1/a..png", "bank/u/id/a.png", "bank/" + "u".repeat(129) + "/a.png", "bank/uid1/" + "a".repeat(201)]) {
      assert.equal(G.jalurBankAman(salah), null, salah);
    }
  });
});

describe("gambar Markdown", () => {
  test("ubahGambarMarkdown mengunjungi semua URL gambar berurutan, bukan tautan biasa", () => {
    const dikunjungi = (teks) => {
      const daftar = [];
      G.ubahGambarMarkdown(teks, (u) => (daftar.push(u), u));
      return daftar;
    };
    const teks = "Awal ![gambar](https://a.id/1.png) tengah [tautan](https://b.id/x) ![](https://c.id/2.png \"judul\")\n![alt dua]( https://d.id/3.png )";
    assert.deepEqual(dikunjungi(teks), ["https://a.id/1.png", "https://c.id/2.png", "https://d.id/3.png"]);
    assert.deepEqual(dikunjungi("tanpa gambar"), []);
    assert.deepEqual(dikunjungi("![x](https://a.id/1.png) ![x](https://a.id/1.png)"), ["https://a.id/1.png", "https://a.id/1.png"]);
  });

  test("ubahGambarMarkdown mengganti URL dan mempertahankan alt, judul, dan teks di sekitarnya", () => {
    const teks = "A ![gambar](https://a.id/1.png) B ![x](https://c.id/2.png \"judul\") C [tautan](https://a.id/1.png)";
    const hasil = G.ubahGambarMarkdown(teks, (u) => u.replace("https://", "https://baru."));
    assert.equal(hasil, "A ![gambar](https://baru.a.id/1.png) B ![x](https://baru.c.id/2.png \"judul\") C [tautan](https://a.id/1.png)");
  });

  test("URL yang sama di beberapa tempat diganti semuanya; teks tanpa gambar tidak berubah", () => {
    const u = "https://a.id/1.png";
    const teks = `![a](${u})\n\n![b](${u})`;
    assert.equal(G.ubahGambarMarkdown(teks, () => "https://z.id/9.png"), "![a](https://z.id/9.png)\n\n![b](https://z.id/9.png)");
    assert.equal(G.ubahGambarMarkdown("Rumus $x^2$ dan (kurung) ![bukan gambar", () => "x"), "Rumus $x^2$ dan (kurung) ![bukan gambar");
    assert.equal(G.ubahGambarMarkdown("", () => null), "");
  });

  test("satu gambar yang gagal membuat hasil null", () => {
    const teks = "![a](https://a.id/1.png) ![b](https://b.id/2.png)";
    assert.equal(G.ubahGambarMarkdown(teks, (u) => (u.includes("b.id") ? null : u)), null);
  });

  test("urlUnduhan: bentuk sama dengan getDownloadURL, jalur dikodekan", () => {
    assert.equal(
      G.urlUnduhan({ asal: "https://firebasestorage.googleapis.com" }, BUCKET, "soal/u1/17-b-ab.png", "tok"),
      `https://firebasestorage.googleapis.com/v0/b/${BUCKET}/o/soal%2Fu1%2F17-b-ab.png?alt=media&token=tok`,
    );
  });

  test("URL hasil urlUnduhan dikenali kembali sebagai berkas bucket sendiri (bukan bank)", () => {
    const u = G.urlUnduhan(KONTEKS, BUCKET, "soal/u1/17-b-ab.png", "tok");
    assert.deepEqual(G.klasifikasiGambar(u, KONTEKS), { jenis: "ditolak", alasan: "jalur" });
  });
});

// ------------------------------------------------------------------ pemeta.ts: validasi

describe("validasiButir: bentuk sah", () => {
  test("pilihan ganda: kunci id pilihan, labelBs bawaan, opsi dipangkas", () => {
    const v = P.validasiButir(pg({ teks: "  Soal pg \n", opsi: [{ id: "A", teks: " Satu " }, { id: "B", teks: "Dua" }] }));
    assert.equal(v.ok, true);
    assert.equal(v.butir.teks, "Soal pg");
    assert.deepEqual(v.butir.opsi, [{ id: "A", teks: "Satu" }, { id: "B", teks: "Dua" }]);
    assert.deepEqual(v.butir.pernyataan, []);
    assert.deepEqual(v.butir.labelBs, ["Benar", "Salah"]);
    assert.equal(v.butir.kunci, "B");
  });

  test("pilihan ganda kompleks: kunci mengikuti urutan pilihan", () => {
    const v = P.validasiButir(pgk({ kunci: ["C", "A"] }));
    assert.equal(v.ok, true);
    assert.deepEqual(v.butir.kunci, ["A", "C"]);
  });

  test("benar-salah: pernyataan, kunci peta, dan label sendiri", () => {
    const v = P.validasiButir(bs({ labelBs: ["Ya", "Tidak"] }));
    assert.equal(v.ok, true);
    assert.deepEqual(v.butir.kunci, { p1: true, p2: false });
    assert.deepEqual(v.butir.labelBs, ["Ya", "Tidak"]);
    assert.deepEqual(v.butir.opsi, []);
    assert.equal(v.butir.pernyataan.length, 2);
  });

  test("benar-salah: label rusak (kosong, satu, tiga) kembali ke Benar/Salah", () => {
    for (const labelBs of [[], ["Ya"], ["a", "b", "c"], ["Ya", " "], "Ya,Tidak", null, undefined]) {
      const v = P.validasiButir(bs({ labelBs }));
      assert.equal(v.ok, true);
      assert.deepEqual(v.butir.labelBs, ["Benar", "Salah"], JSON.stringify(labelBs));
    }
  });

  test("isian: jawaban dipangkas, kosong dibuang, toleransi mutlak dan bawaan nol", () => {
    const v = P.validasiButir(isian({ kunci: { jawaban: [" 4 ", "", "4,0"], numerik: true, toleransi: -0.5 } }));
    assert.equal(v.ok, true);
    assert.deepEqual(v.butir.kunci, { jawaban: ["4", "4,0"], numerik: true, toleransi: 0.5 });
    const tanpa = P.validasiButir(isian({ kunci: { jawaban: ["Jakarta"], numerik: false } }));
    assert.equal(tanpa.ok, true);
    assert.deepEqual(tanpa.butir.kunci, { jawaban: ["Jakarta"], numerik: false, toleransi: 0 });
  });

  test("fixture sah bank-soal untuk keempat tipe lolos", () => {
    for (const nama of ["pilihan ganda draf", "pilihan ganda kompleks diajukan", "benar-salah", "isian numerik", "disetujui dengan stimulus dan jejak pemakaian"]) {
      const v = P.validasiButir(fixtureSah(nama));
      assert.equal(v.ok, true, nama);
    }
  });

  test("kolom yang tidak dikenal diabaikan dan pembahasan/kelompok/stimulus boleh tidak ada", () => {
    const { pembahasan, kelompok, stimulus, ...tanpa } = pg();
    void pembahasan; void kelompok; void stimulus;
    const v = P.validasiButir({ ...tanpa, tingkatKesulitan: 3 });
    assert.equal(v.ok, true);
    assert.equal(v.butir.pembahasan, "");
    assert.equal(v.butir.kelompok, "");
    assert.equal(v.butir.bacaan, null);
  });
});

describe("validasiButir: ditolak dengan alasan", () => {
  const alasan = (data) => {
    const v = P.validasiButir(data);
    assert.equal(v.ok, false, JSON.stringify(data));
    return v.alasan;
  };

  test("bukan objek, tipe tak dikenal, teks kosong", () => {
    assert.equal(alasan(null), P.ALASAN.bentuk);
    assert.equal(alasan([]), P.ALASAN.bentuk);
    assert.equal(alasan("soal"), P.ALASAN.bentuk);
    assert.equal(alasan(pg({ tipe: "esai" })), P.ALASAN.tipe);
    assert.equal(alasan(pg({ tipe: undefined })), P.ALASAN.tipe);
    assert.equal(alasan(pg({ teks: "" })), P.ALASAN.teks);
    assert.equal(alasan(pg({ teks: "  \n " })), P.ALASAN.teks);
    assert.equal(alasan(pg({ teks: 5 })), P.ALASAN.teks);
  });

  test("tipe kolom lain salah", () => {
    assert.equal(alasan(pg({ pembahasan: 5 })), P.ALASAN.bentuk);
    assert.equal(alasan(pg({ kelompok: ["g1"] })), P.ALASAN.bentuk);
  });

  test("pg: pilihan kurang dari dua, kosong, id ganda, bukan larik", () => {
    assert.equal(alasan(pg({ opsi: opsi(1), kunci: "A" })), P.ALASAN.opsi);
    assert.equal(alasan(pg({ opsi: [] })), P.ALASAN.opsi);
    assert.equal(alasan(pg({ opsi: [{ id: "A", teks: "Satu" }, { id: "B", teks: "  " }] })), P.ALASAN.opsi);
    assert.equal(alasan(pg({ opsi: [{ id: "A", teks: "Satu" }, { id: "A", teks: "Dua" }], kunci: "A" })), P.ALASAN.opsi);
    assert.equal(alasan(pg({ opsi: [{ id: "", teks: "Satu" }, { id: "B", teks: "Dua" }] })), P.ALASAN.opsi);
    assert.equal(alasan(pg({ opsi: "A,B" })), P.ALASAN.opsi);
    assert.equal(alasan(pg({ opsi: [{ id: "A", teks: "Satu" }, "B"] })), P.ALASAN.opsi);
  });

  test("pg: kunci bukan id pilihan, larik, kosong, atau hilang", () => {
    for (const kunci of ["Z", "a", ["B"], "", null, undefined, 1]) assert.equal(alasan(pg({ kunci })), P.ALASAN.kunciPg, JSON.stringify(kunci));
  });

  test("pgk: kunci teks, kosong, duplikat, id di luar pilihan, bukan teks", () => {
    for (const kunci of ["A", [], ["A", "A"], ["A", "Z"], [1], null, { A: true }]) {
      assert.equal(alasan(pgk({ kunci })), P.ALASAN.kunciPgk, JSON.stringify(kunci));
    }
  });

  test("bs: pernyataan kosong atau tanpa teks, kunci kurang, lebih, bukan boolean, atau bukan peta", () => {
    assert.equal(alasan(bs({ pernyataan: [] })), P.ALASAN.pernyataan);
    assert.equal(alasan(bs({ pernyataan: [{ id: "p1", teks: " " }], kunci: { p1: true } })), P.ALASAN.pernyataan);
    assert.equal(alasan(bs({ pernyataan: [{ id: "p1", teks: "a" }, { id: "p1", teks: "b" }], kunci: { p1: true } })), P.ALASAN.pernyataan);
    for (const kunci of [{ p1: true }, { p1: true, p2: false, p3: true }, { p1: true, pX: false }, { p1: "benar", p2: false }, { p1: 1, p2: 0 }, ["p1"], null, "p1"]) {
      assert.equal(alasan(bs({ kunci })), P.ALASAN.kunciBs, JSON.stringify(kunci));
    }
  });

  test("bs: id pernyataan seperti properti Object tidak lolos lewat prototipe", () => {
    const pernyataan = [{ id: "constructor", teks: "a" }];
    assert.equal(alasan(bs({ pernyataan, kunci: {} })), P.ALASAN.kunciBs);
  });

  test("isian: kunci tidak lengkap, jawaban kosong, numerik bukan boolean, toleransi bukan angka", () => {
    for (const kunci of [
      "4",
      null,
      { jawaban: ["4"] },
      { jawaban: "4", numerik: true },
      { jawaban: [4], numerik: true },
      { jawaban: [], numerik: true },
      { jawaban: ["", "  "], numerik: false },
      { jawaban: ["4"], numerik: "ya" },
      { jawaban: ["4"], numerik: true, toleransi: "0,5" },
    ]) {
      assert.equal(alasan(isian({ kunci })), P.ALASAN.kunciIsian, JSON.stringify(kunci));
    }
  });

  test("isian numerik: setiap kunci harus angka dengan tepat satu arti (A-221), isian teks boleh", () => {
    for (const jawaban of [["empat", "n/a"], ["empat", "1/2"], ["1.250"], ["1250", "1.250"], ["1,250.5"], ["12 50"]]) {
      assert.equal(alasan(isian({ kunci: { jawaban, numerik: true } })), P.ALASAN.kunciIsianAngka, jawaban.join(" | "));
    }
    assert.equal(P.validasiButir(isian({ kunci: { jawaban: ["empat"], numerik: false } })).ok, true);
    assert.equal(P.validasiButir(isian({ kunci: { jawaban: ["1.250"], numerik: false } })).ok, true);
    assert.equal(P.validasiButir(isian({ kunci: { jawaban: ["1250", "1.250,0", "3 1/2", "\u22123"], numerik: true } })).ok, true);
  });

  test("bacaan: bukan objek atau salah satu kolom bukan teks ditolak; kosong semua berarti tanpa bacaan", () => {
    assert.equal(alasan(pg({ stimulus: "teks" })), P.ALASAN.bacaan);
    assert.equal(alasan(pg({ stimulus: { judul: "J" } })), P.ALASAN.bacaan);
    assert.equal(alasan(pg({ stimulus: { judul: 1, teks: "T" } })), P.ALASAN.bacaan);
    assert.equal(P.validasiButir(pg({ stimulus: { judul: " ", teks: "" } })).butir.bacaan, null);
    assert.deepEqual(P.validasiButir(pg({ stimulus: { judul: " J ", teks: " T " } })).butir.bacaan, { judul: "J", teks: "T" });
  });

  test("fixture tidak sah dengan kunci atau bentuk salah ditolak", () => {
    for (const x of fixture.tidakSah.filter((t) => ["tipe", "kunci", "teks", "duplikat"].includes(t.galat))) {
      assert.equal(P.validasiButir(x.data).ok, false, x.nama);
    }
  });
});

// ------------------------------------------------------------------ pemeta.ts: pemetaan

const KUNCI_EDITOR = ["subtesId", "urutan", "tipe", "stimulusId", "teks", "opsi", "pernyataan", "labelBs", "kunci", "pembahasan"];
const petakan = (data, o = {}) => P.petakanSoal(P.validasiButir(data).butir, { subtesId: "pu", urutan: 1, stimulusId: null, ...o });

describe("petakanSoal: bentuk sama dengan Soal.keMap() editor tryout", () => {
  test("kolom dan urutannya sama untuk semua tipe", () => {
    for (const data of [pg(), pgk(), bs(), isian()]) assert.deepEqual(Object.keys(petakan(data)), KUNCI_EDITOR, data.tipe);
  });

  test("pg dan pgk: opsi terisi, pernyataan kosong, labelBs bawaan", () => {
    for (const data of [pg(), pgk()]) {
      const d = petakan(data);
      assert.equal(d.opsi.length, 5);
      assert.deepEqual(d.pernyataan, []);
      assert.deepEqual(d.labelBs, ["Benar", "Salah"]);
    }
  });

  test("bs: pernyataan terisi, opsi kosong; isian: opsi dan pernyataan kosong", () => {
    const b = petakan(bs());
    assert.deepEqual(b.opsi, []);
    assert.deepEqual(b.pernyataan, [{ id: "p1", teks: "Pernyataan satu" }, { id: "p2", teks: "Pernyataan dua" }]);
    const i = petakan(isian());
    assert.deepEqual([i.opsi, i.pernyataan], [[], []]);
    assert.deepEqual(i.kunci, { jawaban: ["4"], numerik: true, toleransi: 0 });
  });

  test("subtesId, urutan, dan stimulusId diisi dari argumen; tanpa stimulus stimulusId null", () => {
    const d = petakan(pg(), { subtesId: "pk", urutan: 12, stimulusId: "b-abc" });
    assert.deepEqual([d.subtesId, d.urutan, d.stimulusId], ["pk", 12, "b-abc"]);
    assert.equal(petakan(pg()).stimulusId, null);
  });

  test("dokumen tidak berbagi referensi dengan butir sumber", () => {
    const butir = P.validasiButir(pgk()).butir;
    const d = P.petakanSoal(butir, { subtesId: "pu", urutan: 1, stimulusId: null });
    d.kunci.push("Z");
    d.opsi[0].teks = "diubah";
    assert.deepEqual(butir.kunci, ["A", "C"]);
    assert.equal(butir.opsi[0].teks, "Pilihan A");
  });

  test("tidak membawa data penulis atau catatan admin", () => {
    const d = petakan({ ...pg(), penulisUid: "uidRahasia", penulisNama: "Nama", catatanAdmin: "internal", programId: "p1" });
    assert.ok(!JSON.stringify(d).includes("uidRahasia"));
    assert.ok(!JSON.stringify(d).includes("internal"));
  });

  test("petakanStimulus: subtesId, judul, teks", () => {
    assert.deepEqual(P.petakanStimulus("pu", { judul: "J", teks: "T" }), { subtesId: "pu", judul: "J", teks: "T" });
  });
});

describe("soal salinan dinilai benar oleh penilaian.ts", () => {
  const nilai = (data, jawaban) => N.jawabanBenar(petakan(data), jawaban, N.ATURAN_ISIAN);

  test("pg", () => {
    assert.equal(nilai(pg(), "B"), true);
    assert.equal(nilai(pg(), "A"), false);
    assert.equal(nilai(pg(), undefined), false);
  });

  test("pgk: himpunan sama berapa pun urutannya; kurang atau lebih salah", () => {
    assert.equal(nilai(pgk(), ["C", "A"]), true);
    assert.equal(nilai(pgk(), ["A"]), false);
    assert.equal(nilai(pgk(), ["A", "B", "C"]), false);
    assert.equal(nilai(pgk(), []), false);
  });

  test("bs: semua pernyataan harus cocok", () => {
    assert.equal(nilai(bs(), { p1: true, p2: false }), true);
    assert.equal(nilai(bs(), { p1: true, p2: true }), false);
    assert.equal(nilai(bs(), { p1: true }), false);
  });

  test("isian angka: koma desimal, pecahan, dan toleransi; isian teks: huruf besar tidak berpengaruh", () => {
    assert.equal(nilai(isian({ kunci: { jawaban: ["0,5"], numerik: true } }), "1/2"), true);
    assert.equal(nilai(isian({ kunci: { jawaban: ["0,5"], numerik: true } }), "0.6"), false);
    assert.equal(nilai(isian({ kunci: { jawaban: ["0,5"], numerik: true, toleransi: 0.2 } }), "0.6"), true);
    assert.equal(nilai(isian({ kunci: { jawaban: ["Jakarta"], numerik: false } }), " jakarta "), true);
    assert.equal(nilai(isian({ kunci: { jawaban: ["Jakarta"], numerik: false } }), "Bandung"), false);
  });
});

describe("id target dan kunci stimulus", () => {
  test("idSoalTarget deterministik b-{bankId}; panjang dibatasi 128", () => {
    assert.equal(P.idSoalTarget("abc123"), "b-abc123");
    assert.equal(P.idSoalTargetSah("a".repeat(126)), true);
    assert.equal(P.idSoalTargetSah("a".repeat(127)), false);
    assert.equal(P.idSoalTarget("a".repeat(126)).length, S.BATAS.idDokumenMaks);
  });

  const butir = (data) => P.validasiButir(data).butir;

  test("tanpa bacaan tidak ada stimulus", () => {
    assert.equal(P.idStimulusTarget("pu", butir(pg())), null);
  });

  test("id berupa hash pendek yang aman untuk id dokumen", () => {
    const id = P.idStimulusTarget("pu", butir(pg({ stimulus: bacaan(), kelompok: "g1" })));
    assert.match(id, /^b-[0-9a-f]{16}$/);
    assert.ok(S.idDokumenAman(id));
  });

  test("kelompok dan bacaan sama berbagi satu id, walau id butir berbeda", () => {
    const a = P.idStimulusTarget("pu", butir(pg({ stimulus: bacaan(), kelompok: "g1" })));
    const b = P.idStimulusTarget("pu", butir(pg({ stimulus: bacaan(), kelompok: "g1" })));
    assert.equal(a, b);
  });

  test("kelompok sama tetapi bacaan berbeda tidak digabung (hindari bacaan tertukar)", () => {
    const a = P.idStimulusTarget("pu", butir(pg({ stimulus: bacaan("A", "Satu"), kelompok: "g1" })));
    const b = P.idStimulusTarget("pu", butir(pg({ stimulus: bacaan("A", "Dua"), kelompok: "g1" })));
    assert.notEqual(a, b);
  });

  test("kelompok berbeda atau subtes berbeda menghasilkan id berbeda", () => {
    const dasar = pg({ stimulus: bacaan(), kelompok: "g1" });
    const a = P.idStimulusTarget("pu", butir(dasar));
    assert.notEqual(a, P.idStimulusTarget("pu", butir({ ...dasar, kelompok: "g2" })));
    assert.notEqual(a, P.idStimulusTarget("pk", butir(dasar)));
  });

  test("tanpa kelompok: bacaan yang sama berbagi satu id, bacaan yang diubah atau subtes lain mendapat id baru (A-228)", () => {
    const id = (b, subtes = "pu") => P.idStimulusTarget(subtes, butir(pg({ stimulus: b })));
    assert.equal(id(bacaan("A", "Satu")), id(bacaan("A", "Satu")));
    assert.notEqual(id(bacaan("A", "Satu")), id(bacaan("A", "Dua")));
    assert.notEqual(id(bacaan("A", "Satu")), id(bacaan("B", "Satu")));
    assert.notEqual(id(bacaan("A", "Satu")), id(bacaan("A", "Satu"), "pk"));
    assert.notEqual(id(bacaan("A", "Satu")), P.idStimulusTarget("pu", butir(pg({ stimulus: bacaan("A", "Satu"), kelompok: "g1" }))));
  });

  test("kelompok dipangkas sebelum dipakai", () => {
    const a = P.idStimulusTarget("pu", butir(pg({ stimulus: bacaan(), kelompok: " g1 " })));
    const b = P.idStimulusTarget("pu", butir(pg({ stimulus: bacaan(), kelompok: "g1" })));
    assert.equal(a, b);
  });
});

describe("ubahTeksButir dan perluTandaiPakai", () => {
  test("ubahTeksButir menerapkan fungsi ke teks, pilihan, pernyataan, dan pembahasan", () => {
    const b = P.validasiButir(bs({ teks: "T", pembahasan: "H" })).butir;
    const hasil = P.ubahTeksButir(b, (t) => `[${t}]`);
    assert.equal(hasil.teks, "[T]");
    assert.equal(hasil.pembahasan, "[H]");
    assert.deepEqual(hasil.pernyataan.map((p) => p.teks), ["[Pernyataan satu]", "[Pernyataan dua]"]);
    const p = P.validasiButir(pg()).butir;
    assert.deepEqual(P.ubahTeksButir(p, (t) => t + "!").opsi.map((o) => o.teks.slice(-1)), ["!", "!", "!", "!", "!"]);
  });

  test("ubahTeksButir mengembalikan null bila satu teks gagal, dan tidak mengubah asal", () => {
    const b = P.validasiButir(pg()).butir;
    assert.equal(P.ubahTeksButir(b, (t) => (t === "Pilihan C" ? null : t)), null);
    assert.equal(b.opsi[2].teks, "Pilihan C");
  });

  test("perluTandaiPakai: baru true; sudah ada false; daftar penuh false; bentuk aneh dianggap kosong", () => {
    const entri = { ujianId: "u1", soalId: "b-x" };
    assert.equal(P.perluTandaiPakai([], entri), true);
    assert.equal(P.perluTandaiPakai(undefined, entri), true);
    assert.equal(P.perluTandaiPakai("x", entri), true);
    assert.equal(P.perluTandaiPakai([{ ujianId: "u1", soalId: "b-x" }], entri), false);
    assert.equal(P.perluTandaiPakai([{ ujianId: "u1", soalId: "b-lain" }], entri), true);
    const penuh = Array.from({ length: S.BATAS.bankDipakaiDiMaks }, (_, i) => ({ ujianId: `u${i}`, soalId: "b-y" }));
    assert.equal(P.perluTandaiPakai(penuh, entri), false);
    assert.equal(P.perluTandaiPakai(penuh.slice(1), entri), true);
  });
});

// ------------------------------------------------------------------ rencana.ts

function masukan(butir, o = {}) {
  const bank = new Map(Object.entries(butir));
  return {
    subtesId: "pu",
    soalIds: Object.keys(butir),
    bank,
    soalTargetAda: new Set(),
    stimulusAda: new Set(),
    urutanTertinggi: 0,
    konteks: KONTEKS,
    gambarBaru: () => null,
    ...o,
  };
}

describe("susunRencana: soal dan urutan", () => {
  test("keempat tipe disalin dengan urutan 1..n menurut urutan masukan", () => {
    const r = R.susunRencana(masukan({ k1: isian(), k2: bs(), k3: pgk(), k4: pg() }));
    assert.deepEqual(r.soal.map((s) => [s.bankId, s.soalId, s.dok.urutan, s.dok.tipe]), [
      ["k1", "b-k1", 1, "isian"],
      ["k2", "b-k2", 2, "bs"],
      ["k3", "b-k3", 3, "pgk"],
      ["k4", "b-k4", 4, "pg"],
    ]);
    assert.deepEqual(r.dilewati, []);
    assert.deepEqual(r.stimulus, []);
  });

  test("urutan dimulai dari nilai tertinggi yang ada + 1", () => {
    const r = R.susunRencana(masukan({ a: pg(), b: pg() }, { urutanTertinggi: 7 }));
    assert.deepEqual(r.soal.map((s) => s.dok.urutan), [8, 9]);
  });

  test("butir yang dilewati tidak memakai nomor urut", () => {
    const r = R.susunRencana(masukan({ a: pg(), rusak: pg({ kunci: "Z" }), b: pg(), c: isian({ kunci: { jawaban: [], numerik: true } }), d: pg() }, { urutanTertinggi: 3 }));
    assert.deepEqual(r.soal.map((s) => [s.bankId, s.dok.urutan]), [["a", 4], ["b", 5], ["d", 6]]);
    assert.deepEqual(r.dilewati, [
      { id: "rusak", alasan: P.ALASAN.kunciPg },
      { id: "c", alasan: P.ALASAN.kunciIsian },
    ]);
  });

  test("setiap dokumen berbentuk soal editor dan memakai subtes tujuan", () => {
    const r = R.susunRencana(masukan({ a: pg(), b: bs() }, { subtesId: "pk" }));
    for (const s of r.soal) {
      assert.deepEqual(Object.keys(s.dok), KUNCI_EDITOR);
      assert.equal(s.dok.subtesId, "pk");
    }
  });

  test("keluaran dilewati lolos periksaKeluaran dan disalin sama dengan jumlah dokumen", () => {
    const r = R.susunRencana(masukan({ a: pg(), rusak: pg({ kunci: "Z" }) }));
    const keluaran = { disalin: r.soal.length, dilewati: r.dilewati };
    assert.deepEqual(S.periksaKeluaran("kelolaBankSoal", keluaran, "salinKeTryout"), []);
  });
});

describe("susunRencana: sudah disalin dan alasan lain", () => {
  test("dokumen target yang sudah ada dilewati dengan alasan kontrak dan tidak dihitung", () => {
    const r = R.susunRencana(masukan({ a: pg(), b: pg() }, { soalTargetAda: new Set(["b-a"]), urutanTertinggi: 2 }));
    assert.deepEqual(r.dilewati, [{ id: "a", alasan: "Sudah disalin ke tryout ini." }]);
    assert.deepEqual(r.soal.map((s) => [s.bankId, s.dok.urutan]), [["b", 3]]);
  });

  test("keadaan sudah disalin didahulukan atas validasi dan tidak memeriksa gambar lagi", () => {
    let dipanggil = 0;
    const rusak = pg({ kunci: "Z", teks: `![g](${unduhan("bank/uid1/a.png")})` });
    const r = R.susunRencana(masukan({ a: rusak }, { soalTargetAda: new Set(["b-a"]), gambarBaru: () => (dipanggil++, null) }));
    assert.deepEqual(r.dilewati, [{ id: "a", alasan: "Sudah disalin ke tryout ini." }]);
    assert.equal(dipanggil, 0);
  });

  test("semua sudah disalin: tidak ada dokumen dan semua dilewati dengan alasan sama", () => {
    const butir = { a: pg(), b: bs(), c: isian() };
    const r = R.susunRencana(masukan(butir, { soalTargetAda: new Set(["b-a", "b-b", "b-c"]) }));
    assert.equal(r.soal.length, 0);
    assert.deepEqual(r.dilewati.map((d) => d.alasan), Array(3).fill("Sudah disalin ke tryout ini."));
  });

  test("id butir yang membuat id soal lebih dari 128 karakter dilewati", () => {
    const panjang = "x".repeat(127);
    const r = R.susunRencana(masukan({ [panjang]: pg() }));
    assert.deepEqual(r.dilewati, [{ id: panjang, alasan: P.ALASAN.idPanjang }]);
  });

  test("butir yang hilang dari peta bank dilewati dengan alasan bentuk (pengendali sudah memastikan ada)", () => {
    const r = R.susunRencana({ ...masukan({ a: pg() }), soalIds: ["a", "tak-ada"] });
    assert.deepEqual(r.dilewati, [{ id: "tak-ada", alasan: P.ALASAN.bentuk }]);
  });
});

describe("susunRencana: stimulus per kelompok", () => {
  const id = (subtes, data) => P.idStimulusTarget(subtes, P.validasiButir(data).butir);

  test("anggota satu kelompok berbagi satu stimulus yang dibuat sekali", () => {
    const b = { a: pg({ stimulus: bacaan(), kelompok: "g1" }), b: pgk({ stimulus: bacaan(), kelompok: "g1" }), c: bs({ stimulus: bacaan(), kelompok: "g1" }) };
    const r = R.susunRencana(masukan(b));
    assert.equal(r.stimulus.length, 1);
    const sid = r.stimulus[0].id;
    assert.deepEqual(r.stimulus[0].dok, { subtesId: "pu", judul: "Bacaan", teks: "Teks bacaan." });
    assert.deepEqual(r.soal.map((s) => s.dok.stimulusId), [sid, sid, sid]);
  });

  test("dua kelompok menghasilkan dua stimulus", () => {
    const b = { a: pg({ stimulus: bacaan("A", "Satu"), kelompok: "g1" }), b: pg({ stimulus: bacaan("B", "Dua"), kelompok: "g2" }) };
    const r = R.susunRencana(masukan(b));
    assert.equal(r.stimulus.length, 2);
    assert.notEqual(r.soal[0].dok.stimulusId, r.soal[1].dok.stimulusId);
  });

  test("kelompok sama dengan bacaan berbeda tidak tertukar", () => {
    const b = { a: pg({ stimulus: bacaan("A", "Satu"), kelompok: "g1" }), b: pg({ stimulus: bacaan("A", "Dua"), kelompok: "g1" }) };
    const r = R.susunRencana(masukan(b));
    assert.equal(r.stimulus.length, 2);
    assert.deepEqual(r.stimulus.map((s) => s.dok.teks).sort(), ["Dua", "Satu"]);
    assert.notEqual(r.soal[0].dok.stimulusId, r.soal[1].dok.stimulusId);
  });

  test("stimulus yang sudah ada dipakai ulang tanpa dibuat lagi", () => {
    const d = pg({ stimulus: bacaan(), kelompok: "g1" });
    const r = R.susunRencana(masukan({ a: d }, { stimulusAda: new Set([id("pu", d)]) }));
    assert.deepEqual(r.stimulus, []);
    assert.equal(r.soal[0].dok.stimulusId, id("pu", d));
  });

  test("tanpa kelompok: bacaan yang sama dibuat sekali, yang lain sendiri; tanpa bacaan: stimulusId null (A-228)", () => {
    const r = R.susunRencana(masukan({ a: pg({ stimulus: bacaan() }), b: pg({ stimulus: bacaan() }), c: pg(), d: pg({ stimulus: bacaan("Lain", "Lain.") }) }));
    assert.equal(r.stimulus.length, 2);
    const [a, b, c, d] = r.soal.map((s) => s.dok.stimulusId);
    assert.equal(a, b);
    assert.equal(c, null);
    assert.notEqual(d, a);
  });

  test("tanpa kelompok: bacaan yang dibetulkan di bank dibuat baru, walau bacaan lamanya masih ada di tryout (A-228)", () => {
    const lama = pg({ stimulus: bacaan("A", "Salah ketik") });
    const baru = pg({ stimulus: bacaan("A", "Sudah betul") });
    const r = R.susunRencana(masukan({ a: baru }, { stimulusAda: new Set([id("pu", lama)]) }));
    assert.deepEqual(r.stimulus, [{ id: id("pu", baru), dok: { subtesId: "pu", judul: "A", teks: "Sudah betul" } }]);
    assert.equal(r.soal[0].dok.stimulusId, id("pu", baru));
  });

  test("anggota kelompok tanpa bacaan tidak ikut menunjuk stimulus", () => {
    const r = R.susunRencana(masukan({ a: pg({ stimulus: bacaan(), kelompok: "g1" }), b: pg({ kelompok: "g1" }) }));
    assert.equal(r.stimulus.length, 1);
    assert.equal(r.soal[1].dok.stimulusId, null);
  });

  test("butir pertama kelompok yang gagal tidak membuat stimulus; anggota berikutnya yang membuatnya", () => {
    const b = { a: pg({ stimulus: bacaan(), kelompok: "g1", kunci: "Z" }), b: pg({ stimulus: bacaan(), kelompok: "g1" }) };
    const r = R.susunRencana(masukan(b));
    assert.deepEqual(r.dilewati.map((d) => d.id), ["a"]);
    assert.equal(r.stimulus.length, 1);
    assert.equal(r.soal[0].bankId, "b");
    assert.equal(r.soal[0].dok.stimulusId, r.stimulus[0].id);
  });

  test("bacaan berada di subtes tujuan dan id stimulus mengikuti subtes", () => {
    const d = { a: pg({ stimulus: bacaan(), kelompok: "g1" }) };
    const pu = R.susunRencana(masukan(d, { subtesId: "pu" }));
    const pk = R.susunRencana(masukan(d, { subtesId: "pk" }));
    assert.equal(pk.stimulus[0].dok.subtesId, "pk");
    assert.notEqual(pu.stimulus[0].id, pk.stimulus[0].id);
  });

  test("idStimulusKandidat memuat id yang sama dengan rencana, tanpa duplikat dan tanpa butir rusak", () => {
    const b = {
      a: pg({ stimulus: bacaan(), kelompok: "g1" }),
      b: pg({ stimulus: bacaan(), kelompok: "g1" }),
      c: pg(),
      d: pg({ stimulus: bacaan(), kunci: "Z" }),
      e: pg({ stimulus: bacaan("X", "Y") }),
    };
    const m = masukan(b);
    const kandidat = R.idStimulusKandidat(m);
    assert.equal(kandidat.length, 2);
    const r = R.susunRencana(m);
    assert.deepEqual([...kandidat].sort(), r.stimulus.map((s) => s.id).sort());
  });
});

describe("susunRencana: gambar", () => {
  const url1 = unduhan("bank/uid1/1-a.png");
  const url2 = unduhan("bank/uid1/2-b.png");
  const url3 = unduhan("bank/uid1/3-c.png");
  const salinan = new Map([[url1, "https://baru.id/1.png"], [url2, "https://baru.id/2.png"], [url3, "https://baru.id/3.png"]]);
  const baru = (u) => salinan.get(u) ?? null;

  test("gambar bank pada teks, pilihan, pernyataan, pembahasan, dan bacaan ditulis ulang", () => {
    const d = pg({
      teks: `Lihat ![gambar](${url1})`,
      opsi: [{ id: "A", teks: `![a](${url2})` }, { id: "B", teks: "Dua" }],
      pembahasan: `Bahas ![b](${url3})`,
      stimulus: bacaan("Judul", `Bacaan ![c](${url1})`),
      kelompok: "g1",
    });
    const r = R.susunRencana(masukan({ a: d }, { gambarBaru: baru }));
    assert.deepEqual(r.dilewati, []);
    assert.equal(r.soal[0].dok.teks, "Lihat ![gambar](https://baru.id/1.png)");
    assert.equal(r.soal[0].dok.opsi[0].teks, "![a](https://baru.id/2.png)");
    assert.equal(r.soal[0].dok.pembahasan, "Bahas ![b](https://baru.id/3.png)");
    assert.equal(r.stimulus[0].dok.teks, "Bacaan ![c](https://baru.id/1.png)");
    assert.deepEqual([...r.gambarDipakai].sort(), [url1, url2, url3].sort());
  });

  test("pernyataan benar-salah juga ditulis ulang", () => {
    const d = bs({ pernyataan: [{ id: "p1", teks: `![x](${url1})` }, { id: "p2", teks: "Dua" }] });
    const r = R.susunRencana(masukan({ a: d }, { gambarBaru: baru }));
    assert.equal(r.soal[0].dok.pernyataan[0].teks, "![x](https://baru.id/1.png)");
  });

  test("gambar dari situs sendiri dibiarkan dan tidak dihitung sebagai salinan", () => {
    const situs = "https://kertaskosong.id/gambar/grafik.png";
    const r = R.susunRencana(masukan({ a: pg({ teks: `![g](${situs})` }) }, { gambarBaru: () => assert.fail("tidak boleh dipanggil") }));
    assert.equal(r.soal[0].dok.teks, `![g](${situs})`);
    assert.equal(r.gambarDipakai.size, 0);
  });

  test("gambar dari situs luar, di bagian mana pun, melewati butir; butir lain tetap disalin (A-226)", () => {
    const luar = "![grafik](https://i.imgur.com/contoh.png)";
    const r = R.susunRencana(
      masukan(
        {
          a: pg({ teks: `Lihat ${luar}` }),
          b: pg({ opsi: [{ id: "A", teks: luar }, { id: "B", teks: "Dua" }] }),
          c: pg({ pembahasan: luar }),
          d: pg({ stimulus: bacaan("J", luar), kelompok: "g1" }),
          e: pg(),
        },
        { gambarBaru: () => assert.fail("tidak boleh dipanggil") },
      ),
    );
    const alasan = "Gambar dari situs luar tidak tampil di portal. Unggah gambarnya.";
    assert.deepEqual(r.dilewati, ["a", "b", "c", "d"].map((id) => ({ id, alasan })));
    assert.deepEqual(r.soal.map((s) => [s.bankId, s.dok.urutan]), [["e", 1]]);
    assert.equal(r.stimulus.length, 0);
  });

  test("gambar bank tanpa salinan melewati butir dengan pesan kontrak; butir lain tetap disalin", () => {
    const r = R.susunRencana(masukan({ a: pg({ teks: `![g](${url1})` }), b: pg() }, { gambarBaru: () => null }));
    assert.deepEqual(r.dilewati, [{ id: "a", alasan: "Gambar di soal ini tidak bisa disalin. Buka soalnya di bank soal, hapus gambarnya, lalu unggah lagi." }]);
    assert.deepEqual(r.soal.map((s) => [s.bankId, s.dok.urutan]), [["b", 1]]);
  });

  test("gambar non-https melewati butir dengan pesan https", () => {
    for (const u of ["http://contoh.id/a.png", "javascript:alert(1)", "data:image/png;base64,AAAA", "a.png"]) {
      const r = R.susunRencana(masukan({ a: pg({ teks: `![g](${u})` }) }, { gambarBaru: baru }));
      assert.deepEqual(r.dilewati, [{ id: "a", alasan: "Gambar harus memakai tautan https." }], u);
      assert.equal(r.soal.length, 0);
    }
  });

  test("berkas bucket sendiri di luar bank/ dan path traversal melewati butir dengan pesan kontrak", () => {
    for (const path of ["foto/prog1/uid1/formal", "soal/ujian1/a.png", "bank/../foto/prog1/uid1/formal"]) {
      const u = `https://firebasestorage.googleapis.com/v0/b/${BUCKET}/o/${encodeURIComponent(path)}?alt=media`;
      const r = R.susunRencana(masukan({ a: pg({ teks: `![g](${u})` }) }, { gambarBaru: () => "https://baru.id/x.png" }));
      assert.deepEqual(r.dilewati, [{ id: "a", alasan: "Gambar di soal ini tidak bisa disalin. Buka soalnya di bank soal, hapus gambarnya, lalu unggah lagi." }], path);
    }
  });

  test("gambar gagal di pilihan, pembahasan, atau bacaan juga melewati butir", () => {
    for (const d of [
      pg({ opsi: [{ id: "A", teks: `![a](${url1})` }, { id: "B", teks: "Dua" }] }),
      pg({ pembahasan: `![a](${url1})` }),
      pg({ stimulus: bacaan("J", `![a](${url1})`), kelompok: "g1" }),
      pg({ stimulus: bacaan(`![a](${url1})`, "T"), kelompok: "g1" }),
    ]) {
      const r = R.susunRencana(masukan({ a: d }, { gambarBaru: () => null }));
      assert.equal(r.dilewati.length, 1);
      assert.equal(r.soal.length, 0);
      assert.equal(r.stimulus.length, 0);
    }
  });

  test("butir yang gagal tidak menandai gambarnya sebagai terpakai", () => {
    const d = pg({ teks: `![a](${url1}) ![b](${url2})` });
    const r = R.susunRencana(masukan({ a: d }, { gambarBaru: (u) => (u === url2 ? null : "https://baru.id/ok.png") }));
    assert.equal(r.soal.length, 0);
    assert.equal(r.gambarDipakai.size, 0);
  });

  test("gambar bacaan hanya diperiksa untuk butir yang membuat stimulus", () => {
    const b = {
      a: pg({ stimulus: bacaan("J", `![a](${url1})`), kelompok: "g1" }),
      b: pg({ stimulus: bacaan("J", `![a](${url1})`), kelompok: "g1" }),
    };
    let dipanggil = 0;
    const r = R.susunRencana(masukan(b, { gambarBaru: (u) => (dipanggil++, baru(u)) }));
    assert.equal(dipanggil, 1);
    assert.equal(r.soal.length, 2);
    assert.equal(r.stimulus.length, 1);
  });

  test("stimulus yang sudah ada: gambarnya tidak diperiksa dan butir tetap disalin", () => {
    const d = pg({ stimulus: bacaan("J", `![a](${url1})`), kelompok: "g1" });
    const sid = P.idStimulusTarget("pu", P.validasiButir(d).butir);
    const r = R.susunRencana(masukan({ a: d }, { stimulusAda: new Set([sid]), gambarBaru: () => null }));
    assert.equal(r.soal.length, 1);
    assert.deepEqual(r.dilewati, []);
  });

  test("percobaan kering: gambarBaru yang mengembalikan URL sendiri mengumpulkan semua gambar bank yang diperlukan", () => {
    const perlu = new Set();
    const b = { a: pg({ teks: `![a](${url1})` }), b: pg({ pembahasan: `![b](${url2})\n![c](https://contoh.id/x.png)` }), c: pg({ teks: `![d](${url3})`, kunci: "Z" }) };
    R.susunRencana(masukan(b, { gambarBaru: (u) => (perlu.add(u), u) }));
    assert.deepEqual([...perlu].sort(), [url1, url2].sort());
  });

  test("lebih dari batas gambar bank dalam satu butir melewati butir itu", () => {
    const banyak = Array.from({ length: G.GAMBAR_BANK_PER_BUTIR_MAKS + 1 }, (_, i) => `![g](${unduhan(`bank/uid1/${i}-g.png`)})`).join(" ");
    const r1 = R.susunRencana(masukan({ a: pg({ teks: banyak }) }, { gambarBaru: () => "https://baru.id/x.png" }));
    assert.equal(r1.dilewati.length, 1);
    const pas = Array.from({ length: G.GAMBAR_BANK_PER_BUTIR_MAKS }, (_, i) => `![g](${unduhan(`bank/uid1/${i}-g.png`)})`).join(" ");
    const r2 = R.susunRencana(masukan({ a: pg({ teks: pas }) }, { gambarBaru: () => "https://baru.id/x.png" }));
    assert.equal(r2.soal.length, 1);
  });
});

// ------------------------------------------------------------------ penyalinGambar.ts (bucket palsu)

const PNG = Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d]), Buffer.alloc(40, 1)]);
const JPEG = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46, 0x00, 0x01]), Buffer.alloc(40, 2)]);
const WEBP = Buffer.concat([Buffer.from([0x52, 0x49, 0x46, 0x46, 0x24, 0x00, 0x00, 0x00, 0x57, 0x45, 0x42, 0x50]), Buffer.alloc(40, 3)]);
const GIF = Buffer.concat([Buffer.from("GIF89a\x01\x00\x01\x00\x00\x00\x00"), Buffer.alloc(40, 4)]);
const SVG = Buffer.from('<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"></svg>');

/** Bucket palsu: `isi` = {path: {tipe, data, ukuran?}}. Mencatat panggilan dan unggahan. */
function bucketPalsu(isi) {
  const log = { file: [], download: [], simpan: new Map(), hapus: [], berjalan: 0, puncak: 0 };
  const bucket = {
    name: BUCKET,
    file(path) {
      log.file.push(path);
      return {
        async getMetadata() {
          const b = isi[path];
          if (!b) throw Object.assign(new Error("Not Found"), { code: 404 });
          return [{ contentType: b.tipe, size: String(b.ukuran ?? b.data.length) }, {}];
        },
        async download() {
          log.download.push(path);
          log.berjalan += 1;
          log.puncak = Math.max(log.puncak, log.berjalan);
          await new Promise((selesai) => setTimeout(selesai, 5));
          log.berjalan -= 1;
          const b = isi[path];
          if (!b) throw new Error("Not Found");
          return [b.data];
        },
        async save(data, opsi) {
          log.simpan.set(path, { data, opsi });
        },
        async delete(opsi) {
          log.hapus.push({ path, opsi });
          if (path.includes("gagalhapus")) throw new Error("gagal");
        },
      };
    },
  };
  return { bucket, log };
}

const dep = () => {
  let n = 0;
  return { sekarang: () => 1700000000000, acak: () => `r${++n}`, token: () => `token-${n}` };
};
const salin = (isi, daftarUrl, o = {}) => {
  const { bucket, log } = bucketPalsu(isi);
  const janji = Y.salinGambarBank({ bucket, konteks: KONTEKS, ujianId: "ujian1", daftarUrl, dep: dep(), ...o });
  return janji.then((h) => ({ ...h, log }));
};

describe("salinGambarBank", () => {
  test("PNG, JPEG, dan WebP disalin ke soal/{ujianId}/ dengan nama baru, tipe, dan token unduhan", async () => {
    const isi = {
      "bank/uid1/a.png": { tipe: "image/png", data: PNG },
      "bank/uid1/b.jpg": { tipe: "image/jpeg", data: JPEG },
      "bank/uid1/c.webp": { tipe: "image/webp", data: WEBP },
    };
    const urls = Object.keys(isi).map((p) => unduhan(p));
    const h = await salin(isi, urls);
    assert.equal(h.berhasil.size, 3);
    assert.equal(h.dibuat.length, 3);
    for (const u of urls) {
      const x = h.berhasil.get(u);
      assert.match(x.path, /^soal\/ujian1\/1700000000000-b-r\d+\.(png|jpg|webp)$/);
      const tulis = h.log.simpan.get(x.path);
      assert.equal(tulis.opsi.resumable, false);
      assert.match(tulis.opsi.metadata.metadata.firebaseStorageDownloadTokens, /^token-\d+$/);
      assert.equal(x.urlBaru, `https://firebasestorage.googleapis.com/v0/b/${BUCKET}/o/${encodeURIComponent(x.path)}?alt=media&token=${tulis.opsi.metadata.metadata.firebaseStorageDownloadTokens}`);
    }
    const png = h.berhasil.get(urls[0]);
    assert.equal(h.log.simpan.get(png.path).opsi.contentType, "image/png");
    assert.deepEqual(h.log.simpan.get(png.path).data, PNG);
    assert.ok(h.berhasil.get(urls[1]).path.endsWith(".jpg"));
    assert.ok(h.berhasil.get(urls[2]).path.endsWith(".webp"));
  });

  test("tipe sebenarnya dari byte yang dipakai: klaim png dengan isi JPEG disalin sebagai jpeg", async () => {
    const isi = { "bank/uid1/a.png": { tipe: "image/png", data: JPEG } };
    const h = await salin(isi, [unduhan("bank/uid1/a.png")]);
    const x = h.berhasil.get(unduhan("bank/uid1/a.png"));
    assert.ok(x.path.endsWith(".jpg"));
    assert.equal(h.log.simpan.get(x.path).opsi.contentType, "image/jpeg");
  });

  test("bukan gambar sah gagal: GIF, SVG, PDF, tipe diklaim bukan gambar, berkas hilang", async () => {
    const isi = {
      "bank/uid1/gif.png": { tipe: "image/png", data: GIF },
      "bank/uid1/svg.png": { tipe: "image/png", data: SVG },
      "bank/uid1/dokumen.png": { tipe: "application/pdf", data: PNG },
      "bank/uid1/gif2.gif": { tipe: "image/gif", data: GIF },
      "bank/uid1/svg2.svg": { tipe: "image/svg+xml", data: SVG },
      "bank/uid1/kosong.png": { tipe: undefined, data: PNG },
    };
    const urls = [...Object.keys(isi), "bank/uid1/hilang.png"].map((p) => unduhan(p));
    const h = await salin(isi, urls);
    assert.equal(h.berhasil.size, 0);
    assert.equal(h.log.simpan.size, 0);
  });

  test("ukuran: kurang dari 12 byte dan 2 MiB atau lebih gagal; sedikit di bawah 2 MiB berhasil", async () => {
    const MIB = 1024 * 1024;
    const besar = Buffer.concat([PNG, Buffer.alloc(2 * MIB - 1 - PNG.length)]);
    assert.equal(besar.length, 2 * MIB - 1);
    const tepat = Buffer.concat([PNG, Buffer.alloc(2 * MIB - PNG.length)]);
    const isi = {
      "bank/uid1/pendek.png": { tipe: "image/png", data: PNG.subarray(0, 11) },
      "bank/uid1/tepat.png": { tipe: "image/png", data: tepat },
      "bank/uid1/hampir.png": { tipe: "image/png", data: besar },
      // ukuran di metadata kecil tetapi isi sebenarnya besar: diperiksa lagi setelah diunduh
      "bank/uid1/bohong.png": { tipe: "image/png", data: tepat, ukuran: 100 },
    };
    const urls = Object.keys(isi).map((p) => unduhan(p));
    const h = await salin(isi, urls);
    assert.deepEqual([...h.berhasil.keys()], [unduhan("bank/uid1/hampir.png")]);
  });

  test("jalur di luar bank/ tidak pernah disentuh", async () => {
    const isi = { "foto/prog1/uid1/formal": { tipe: "image/jpeg", data: JPEG }, "soal/u9/a.png": { tipe: "image/png", data: PNG } };
    const urls = [
      unduhan("foto/prog1/uid1/formal"),
      unduhan("soal/u9/a.png"),
      unduhan("bank/../foto/prog1/uid1/formal"),
      "https://contoh.id/a.png",
      "http://127.0.0.1:9/a.png",
    ];
    const h = await salin(isi, urls);
    assert.equal(h.berhasil.size, 0);
    assert.deepEqual(h.log.file, []);
  });

  test("satu berkas sumber disalin sekali walau disebut oleh beberapa URL", async () => {
    const isi = { "bank/uid1/a.png": { tipe: "image/png", data: PNG } };
    const u1 = unduhan("bank/uid1/a.png", { token: "t1" });
    const u2 = unduhan("bank/uid1/a.png", { token: "t2" });
    const h = await salin(isi, [u1, u2, u1]);
    assert.equal(h.log.download.length, 1);
    assert.equal(h.dibuat.length, 1);
    assert.equal(h.berhasil.get(u1).urlBaru, h.berhasil.get(u2).urlBaru);
  });

  test("satu berkas gagal tidak membatalkan yang lain", async () => {
    const isi = { "bank/uid1/a.png": { tipe: "image/png", data: PNG }, "bank/uid1/b.png": { tipe: "image/png", data: SVG } };
    const h = await salin(isi, [unduhan("bank/uid1/a.png"), unduhan("bank/uid1/b.png"), unduhan("bank/uid1/c.png")]);
    assert.deepEqual([...h.berhasil.keys()], [unduhan("bank/uid1/a.png")]);
  });

  test("kegagalan menyimpan tercatat di dibuat supaya bisa dibersihkan, dan tidak melempar", async () => {
    const { bucket, log } = bucketPalsu({ "bank/uid1/a.png": { tipe: "image/png", data: PNG } });
    const asli = bucket.file.bind(bucket);
    bucket.file = (path) => {
      const f = asli(path);
      if (path.startsWith("soal/")) f.save = async () => Promise.reject(new Error("penuh"));
      return f;
    };
    const h = await Y.salinGambarBank({ bucket, konteks: KONTEKS, ujianId: "ujian1", daftarUrl: [unduhan("bank/uid1/a.png")], dep: dep() });
    assert.equal(h.berhasil.size, 0);
    assert.equal(h.dibuat.length, 1);
    assert.equal(log.simpan.size, 0);
  });

  test("konkurensi dibatasi", async () => {
    const isi = Object.fromEntries(Array.from({ length: 12 }, (_, i) => [`bank/uid1/${i}.png`, { tipe: "image/png", data: PNG }]));
    const h = await salin(isi, Object.keys(isi).map((p) => unduhan(p)), { konkurensi: 3 });
    assert.equal(h.berhasil.size, 12);
    assert.ok(h.log.puncak <= 3, `puncak ${h.log.puncak}`);
    assert.ok(h.log.puncak >= 2, "benar-benar paralel");
  });

  test("nama berkas unik per salinan dan memakai ujianId", async () => {
    const isi = { "bank/uid1/a.png": { tipe: "image/png", data: PNG }, "bank/uid1/b.png": { tipe: "image/png", data: PNG } };
    const h = await salin(isi, Object.keys(isi).map((p) => unduhan(p)), { ujianId: "ujianX" });
    const nama = [...h.berhasil.values()].map((x) => x.path);
    assert.equal(new Set(nama).size, 2);
    assert.ok(nama.every((n) => n.startsWith("soal/ujianX/")));
  });

  test("tanpa dependensi suntikan: nama dan token acak", async () => {
    const { bucket, log } = bucketPalsu({ "bank/uid1/a.png": { tipe: "image/png", data: PNG } });
    const h1 = await Y.salinGambarBank({ bucket, konteks: KONTEKS, ujianId: "u1", daftarUrl: [unduhan("bank/uid1/a.png")] });
    const h2 = await Y.salinGambarBank({ bucket, konteks: KONTEKS, ujianId: "u1", daftarUrl: [unduhan("bank/uid1/a.png")] });
    const [a] = h1.berhasil.values();
    const [b] = h2.berhasil.values();
    assert.notEqual(a.path, b.path);
    assert.notEqual(a.urlBaru, b.urlBaru);
    assert.match(a.path, /^soal\/u1\/\d+-b-[0-9a-f]{12}\.png$/);
    assert.match(a.urlBaru, /token=[0-9a-f-]{36}$/);
    assert.equal(log.simpan.size, 2);
  });

  test("konteks emulator: URL hasil memakai asal emulator", async () => {
    const { bucket } = bucketPalsu({ "bank/uid1/a.png": { tipe: "image/png", data: PNG } });
    const url = unduhan("bank/uid1/a.png", { host: "127.0.0.1:9199", skema: "http" });
    const h = await Y.salinGambarBank({ bucket, konteks: KONTEKS_EMULATOR, ujianId: "u1", daftarUrl: [url], dep: dep() });
    assert.ok(h.berhasil.get(url).urlBaru.startsWith(`http://127.0.0.1:9199/v0/b/${BUCKET}/o/soal%2Fu1%2F`));
  });

  test("daftar kosong tidak menyentuh bucket", async () => {
    const h = await salin({}, []);
    assert.equal(h.berhasil.size, 0);
    assert.deepEqual(h.log.file, []);
  });
});

describe("hapusSalinan", () => {
  test("menghapus semua jalur dengan ignoreNotFound dan menelan galat", async () => {
    const { bucket, log } = bucketPalsu({});
    await Y.hapusSalinan(bucket, ["soal/u1/a.png", "soal/u1/gagalhapus.png", "soal/u1/c.png"]);
    assert.deepEqual(log.hapus.map((h) => h.path), ["soal/u1/a.png", "soal/u1/gagalhapus.png", "soal/u1/c.png"]);
    assert.ok(log.hapus.every((h) => h.opsi.ignoreNotFound === true));
  });

  test("daftar kosong tidak melakukan apa pun", async () => {
    const { bucket, log } = bucketPalsu({});
    await Y.hapusSalinan(bucket, []);
    assert.deepEqual(log.hapus, []);
  });
});
