// Tes unit kode absen QR dan 6 digit (kontrak bagian 9). Tanpa emulator; jam disuntik.
import assert from "node:assert/strict";
import { createHmac, randomBytes } from "node:crypto";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { describe, test } from "node:test";

// lib/ berformat CommonJS dan memanggil `node_crypto.timingSafeEqual` lewat objek modulnya, jadi mata-mata harus dipasang pada
// objek modul yang sama (hasil require), bukan pada impor ESM.
const kripto = createRequire(import.meta.url)("node:crypto");

const K = await import("../../lib/bimbel/kodeJendela.js");

const RAHASIA = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef";
const RAHASIA_LAIN = "fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210";
const PERTEMUAN = "A_pu_1";
const P = 60;
const PMS = P * 1000;

function periksa(sisa) {
  return K.periksaKode({ rahasiaHex: RAHASIA, pertemuanId: PERTEMUAN, bukaKe: 1, periodeDetik: P, sekarangMs: 0, ...sisa });
}

describe("jendela", () => {
  test("nomorJendela memotong ke bawah pada batas milidetik", () => {
    assert.equal(K.nomorJendela(0, 60), 0);
    assert.equal(K.nomorJendela(59_999, 60), 0);
    assert.equal(K.nomorJendela(60_000, 60), 1);
    assert.equal(K.nomorJendela(119_999, 60), 1);
    assert.equal(K.nomorJendela(120_000, 60), 2);
    assert.equal(K.nomorJendela(20_000 * 7, 20), 7);
    assert.equal(K.nomorJendela(1_800_000_000_000, 300), 6_000_000);
  });

  test("awalJendelaMs kebalikan nomorJendela", () => {
    for (const periode of [20, 60, 61, 300]) {
      for (const w of [0, 1, 7, 123_456]) {
        const awal = K.awalJendelaMs(w, periode);
        assert.equal(awal, w * periode * 1000);
        assert.equal(K.nomorJendela(awal, periode), w);
        assert.equal(K.nomorJendela(awal + periode * 1000 - 1, periode), w);
        assert.equal(K.nomorJendela(awal + periode * 1000, periode), w + 1);
      }
    }
  });

  test("masukan jelek untuk jendela melempar RangeError", () => {
    for (const p of [0, 19, 301, 60.5, NaN, "60", null, undefined, -60]) {
      assert.throws(() => K.nomorJendela(1000, p), RangeError);
      assert.throws(() => K.awalJendelaMs(1, p), RangeError);
    }
    for (const t of [-1, 1.5, NaN, Infinity, "1", null, undefined]) {
      assert.throws(() => K.nomorJendela(t, 60), RangeError);
    }
    for (const w of [-1, 1.5, NaN, "1", null]) assert.throws(() => K.awalJendelaMs(w, 60), RangeError);
  });
});

describe("turunkanKode", () => {
  test("bentuk: token 16 karakter base64url, kode 6 digit", () => {
    const { token, kode } = K.turunkanKode(RAHASIA, PERTEMUAN, 1, 100);
    assert.match(token, /^[A-Za-z0-9_-]{16}$/);
    assert.match(kode, /^\d{6}$/);
  });

  test("sesuai rumus kontrak (dihitung ulang mandiri)", () => {
    const kunci = Buffer.from(RAHASIA, "hex");
    for (const w of [0, 1, 99, 29_999_999]) {
      const qr = createHmac("sha256", kunci).update(`qr|${PERTEMUAN}|3|${w}`).digest();
      const kd = createHmac("sha256", kunci).update(`kode|${PERTEMUAN}|3|${w}`).digest();
      const hasil = K.turunkanKode(RAHASIA, PERTEMUAN, 3, w);
      assert.equal(hasil.token, qr.subarray(0, 12).toString("base64url"));
      assert.equal(hasil.kode, String(kd.readUInt32BE(0) % 1_000_000).padStart(6, "0"));
    }
  });

  test("deterministik", () => {
    assert.deepEqual(K.turunkanKode(RAHASIA, PERTEMUAN, 1, 5), K.turunkanKode(RAHASIA, PERTEMUAN, 1, 5));
    assert.deepEqual(K.turunkanKode(RAHASIA.toUpperCase(), PERTEMUAN, 1, 5), K.turunkanKode(RAHASIA, PERTEMUAN, 1, 5));
  });

  test("berbeda per jendela, pertemuan, bukaKe, dan rahasia", () => {
    const dasar = K.turunkanKode(RAHASIA, PERTEMUAN, 1, 5);
    const lain = [
      K.turunkanKode(RAHASIA, PERTEMUAN, 1, 6),
      K.turunkanKode(RAHASIA, "A_pu_2", 1, 5),
      K.turunkanKode(RAHASIA, "B_pu_1", 1, 5),
      K.turunkanKode(RAHASIA, PERTEMUAN, 2, 5),
      K.turunkanKode(RAHASIA_LAIN, PERTEMUAN, 1, 5),
    ];
    for (const x of lain) assert.notEqual(x.token, dasar.token);
    // Kode hanya 6 digit: tabrakan satu-dua kali mungkin secara kebetulan, tetapi tidak untuk semua variasi sekaligus.
    assert.ok(lain.some((x) => x.kode !== dasar.kode));
  });

  test("token dan kode memakai pesan berbeda (qr| dan kode|)", () => {
    const kunci = Buffer.from(RAHASIA, "hex");
    const asing = createHmac("sha256", kunci).update(`x|${PERTEMUAN}|1|5`).digest();
    assert.notEqual(K.turunkanKode(RAHASIA, PERTEMUAN, 1, 5).token, asing.subarray(0, 12).toString("base64url"));
  });

  test("kode diisi nol di kiri (ada kode berawalan 0 dan panjang selalu 6)", () => {
    let berawalNol = 0;
    for (let w = 0; w < 3000; w++) {
      const { kode } = K.turunkanKode(RAHASIA, PERTEMUAN, 1, w);
      assert.equal(kode.length, 6);
      if (kode.startsWith("0")) berawalNol++;
    }
    assert.ok(berawalNol > 100, `kode berawalan nol terlalu jarang: ${berawalNol}`);
  });

  test("masukan jelek melempar RangeError", () => {
    assert.throws(() => K.turunkanKode("abc", PERTEMUAN, 1, 1), RangeError);
    assert.throws(() => K.turunkanKode("zz".repeat(32), PERTEMUAN, 1, 1), RangeError);
    assert.throws(() => K.turunkanKode(RAHASIA + "00", PERTEMUAN, 1, 1), RangeError);
    assert.throws(() => K.turunkanKode(RAHASIA, "A_pu|1", 1, 1), RangeError);
    assert.throws(() => K.turunkanKode(RAHASIA, "", 1, 1), RangeError);
    assert.throws(() => K.turunkanKode(RAHASIA, PERTEMUAN, 0, 1), RangeError);
    assert.throws(() => K.turunkanKode(RAHASIA, PERTEMUAN, 1.5, 1), RangeError);
    assert.throws(() => K.turunkanKode(RAHASIA, PERTEMUAN, 1, -1), RangeError);
    assert.throws(() => K.turunkanKode(RAHASIA, PERTEMUAN, 1, NaN), RangeError);
  });
});

describe("kodeBerjalan", () => {
  test("bawaan enam jendela: sekarang dan lima berikutnya", () => {
    const sekarang = 10 * PMS + 1234;
    const daftar = K.kodeBerjalan(RAHASIA, PERTEMUAN, 2, sekarang, P);
    assert.equal(daftar.length, 6);
    daftar.forEach((d, i) => {
      assert.equal(d.jendela, 10 + i);
      assert.equal(d.mulaiMs, (10 + i) * PMS);
      assert.equal(d.berlakuSampaiMs, (12 + i) * PMS);
      const t = K.turunkanKode(RAHASIA, PERTEMUAN, 2, 10 + i);
      assert.equal(d.token, t.token);
      assert.equal(d.kode, t.kode);
    });
  });

  test("jumlah dapat diatur dan dibatasi", () => {
    assert.equal(K.kodeBerjalan(RAHASIA, PERTEMUAN, 1, 0, P, 1).length, 1);
    assert.equal(K.kodeBerjalan(RAHASIA, PERTEMUAN, 1, 0, P, 3).length, 3);
    assert.throws(() => K.kodeBerjalan(RAHASIA, PERTEMUAN, 1, 0, P, 0), RangeError);
    assert.throws(() => K.kodeBerjalan(RAHASIA, PERTEMUAN, 1, 0, P, 1.5), RangeError);
  });

  test("setiap entri diterima periksaKode tepat sampai berlakuSampaiMs (eksklusif)", () => {
    const daftar = K.kodeBerjalan(RAHASIA, PERTEMUAN, 1, 5 * PMS, P);
    for (const d of daftar) {
      for (const jenis of ["token", "kode"]) {
        const sah = (ms) => periksa({ sekarangMs: ms, [jenis]: d[jenis] }).sah;
        assert.equal(sah(d.mulaiMs), true, "awal jendela diterima");
        assert.equal(sah(d.berlakuSampaiMs - 1), true, "milidetik terakhir diterima");
        assert.equal(sah(d.berlakuSampaiMs), false, "tepat batas ditolak");
      }
    }
  });
});

describe("periksaKode: batas jendela", () => {
  const w = 50;
  const { token, kode } = K.turunkanKode(RAHASIA, PERTEMUAN, 1, w);
  const awal = w * PMS;

  test("w diterima (awal dan akhir jendela)", () => {
    for (const ms of [awal, awal + 1, awal + PMS - 1]) {
      assert.deepEqual(periksa({ sekarangMs: ms, token }), { sah: true, jendela: w, jenis: "token" });
      assert.deepEqual(periksa({ sekarangMs: ms, kode }), { sah: true, jendela: w, jenis: "kode" });
    }
  });

  test("w-1 diterima (jendela sebelumnya)", () => {
    for (const ms of [awal + PMS, awal + PMS + 1, awal + 2 * PMS - 1]) {
      assert.deepEqual(periksa({ sekarangMs: ms, token }), { sah: true, jendela: w, jenis: "token" });
      assert.deepEqual(periksa({ sekarangMs: ms, kode }), { sah: true, jendela: w, jenis: "kode" });
    }
  });

  test("w-2 ditolak (dua jendela lalu), tepat pada milidetik batas", () => {
    for (const ms of [awal + 2 * PMS, awal + 2 * PMS + 1, awal + 10 * PMS]) {
      assert.deepEqual(periksa({ sekarangMs: ms, token }), { sah: false, jenis: "token" });
      assert.deepEqual(periksa({ sekarangMs: ms, kode }), { sah: false, jenis: "kode" });
    }
  });

  test("w+1 ditolak (jendela depan, belum terbit)", () => {
    for (const ms of [awal - 1, awal - PMS, 0]) {
      assert.deepEqual(periksa({ sekarangMs: ms, token }), { sah: false, jenis: "token" });
      assert.deepEqual(periksa({ sekarangMs: ms, kode }), { sah: false, jenis: "kode" });
    }
  });

  test("berlaku untuk semua periode sah", () => {
    for (const periode of [20, 45, 60, 300]) {
      const ms = periode * 1000;
      const t = K.turunkanKode(RAHASIA, PERTEMUAN, 1, 9);
      const awalP = 9 * ms;
      const cek = (sekarangMs) => periksa({ periodeDetik: periode, sekarangMs, token: t.token }).sah;
      assert.equal(cek(awalP - 1), false);
      assert.equal(cek(awalP), true);
      assert.equal(cek(awalP + 2 * ms - 1), true);
      assert.equal(cek(awalP + 2 * ms), false);
    }
  });

  test("jendela 0: tidak ada jendela sebelumnya yang dicoba", () => {
    const t = K.turunkanKode(RAHASIA, PERTEMUAN, 1, 0);
    assert.equal(periksa({ sekarangMs: 0, token: t.token }).sah, true);
    assert.equal(periksa({ sekarangMs: PMS - 1, kode: t.kode }).sah, true);
    assert.equal(periksa({ sekarangMs: PMS, kode: t.kode }).sah, true);
    assert.equal(periksa({ sekarangMs: 2 * PMS, kode: t.kode }).sah, false);
  });
});

describe("periksaKode: konteks berbeda ditolak", () => {
  const w = 70;
  const { token, kode } = K.turunkanKode(RAHASIA, PERTEMUAN, 1, w);
  const ms = w * PMS + 5;

  test("pertemuan berbeda", () => {
    assert.equal(periksa({ sekarangMs: ms, pertemuanId: "A_pk_1", token }).sah, false);
    assert.equal(periksa({ sekarangMs: ms, pertemuanId: "B_pu_1", kode }).sah, false);
  });

  test("bukaKe berbeda", () => {
    assert.equal(periksa({ sekarangMs: ms, bukaKe: 2, token }).sah, false);
    assert.equal(periksa({ sekarangMs: ms, bukaKe: 2, kode }).sah, false);
  });

  test("rahasia berbeda", () => {
    assert.equal(periksa({ sekarangMs: ms, rahasiaHex: RAHASIA_LAIN, token }).sah, false);
    assert.equal(periksa({ sekarangMs: ms, rahasiaHex: RAHASIA_LAIN, kode }).sah, false);
  });

  test("pembanding sendiri sah", () => {
    assert.equal(periksa({ sekarangMs: ms, token }).sah, true);
    assert.equal(periksa({ sekarangMs: ms, kode }).sah, true);
  });
});

describe("periksaKode: bentuk masukan", () => {
  const w = 80;
  const { token, kode } = K.turunkanKode(RAHASIA, PERTEMUAN, 1, w);
  const ms = w * PMS;

  test("token salah panjang atau karakter tidak sah ditolak tanpa melempar", () => {
    for (const t of [token.slice(0, 15), token + "A", "", " " + token, token + " ", token.slice(0, 15) + "!", token.slice(0, 15) + "=", "A".repeat(17)]) {
      assert.deepEqual(periksa({ sekarangMs: ms, token: t }), { sah: false, jenis: "token" });
    }
  });

  test("token salah satu karakter ditolak; huruf besar-kecil dibedakan", () => {
    const ubah = (s, i) => s.slice(0, i) + (s[i] === "A" ? "B" : "A") + s.slice(i + 1);
    for (let i = 0; i < 16; i++) assert.equal(periksa({ sekarangMs: ms, token: ubah(token, i) }).sah, false);
    const kapital = token === token.toLowerCase() ? token.toUpperCase() : token.toLowerCase();
    if (kapital !== token) assert.equal(periksa({ sekarangMs: ms, token: kapital }).sah, false);
  });

  test("kode salah panjang ditolak", () => {
    for (const k of [kode.slice(0, 5), kode + "0", "", "12345", "1234567", "abcdef", "12 34"]) {
      assert.deepEqual(periksa({ sekarangMs: ms, kode: k }), { sah: false, jenis: "kode" });
    }
  });

  test("kode berbeda satu digit ditolak", () => {
    for (let i = 0; i < 6; i++) {
      const d = (Number(kode[i]) + 1) % 10;
      assert.equal(periksa({ sekarangMs: ms, kode: kode.slice(0, i) + d + kode.slice(i + 1) }).sah, false);
    }
  });

  test("kode dengan spasi dan strip dinormalkan", () => {
    const dengan = `${kode.slice(0, 3)} ${kode.slice(3)}`;
    const strip = `${kode.slice(0, 3)}-${kode.slice(3)}`;
    assert.equal(periksa({ sekarangMs: ms, kode: dengan }).sah, true);
    assert.equal(periksa({ sekarangMs: ms, kode: strip }).sah, true);
    assert.equal(periksa({ sekarangMs: ms, kode: ` ${kode} ` }).sah, true);
  });

  test("nol di depan dipertahankan: kode angka tanpa nol di depan ditolak", () => {
    let w2 = 0;
    let t = K.turunkanKode(RAHASIA, PERTEMUAN, 1, w2);
    while (!t.kode.startsWith("0")) t = K.turunkanKode(RAHASIA, PERTEMUAN, 1, ++w2);
    const ms2 = w2 * PMS;
    assert.equal(periksa({ sekarangMs: ms2, kode: t.kode }).sah, true);
    assert.equal(periksa({ sekarangMs: ms2, kode: t.kode.replace(/^0+/, "") }).sah, false);
    assert.equal(periksa({ sekarangMs: ms2, kode: Number(t.kode) }).sah, false, "angka (bukan string) ditolak");
  });

  test("tepat satu dari token atau kode", () => {
    assert.deepEqual(periksa({ sekarangMs: ms, token, kode }), { sah: false, jenis: "token" });
    assert.equal(periksa({ sekarangMs: ms }).sah, false);
    assert.equal(periksa({ sekarangMs: ms, token: null, kode: null }).sah, false);
    assert.equal(periksa({ sekarangMs: ms, token: undefined, kode }).sah, true);
    assert.equal(periksa({ sekarangMs: ms, token: null, kode }).sah, true);
  });

  test("tipe aneh tidak melempar", () => {
    for (const v of [123456, {}, [], true, NaN, Symbol.iterator, () => 1]) {
      assert.equal(periksa({ sekarangMs: ms, token: v }).sah, false);
      assert.equal(periksa({ sekarangMs: ms, kode: v }).sah, false);
    }
  });

  test("konteks jelek tidak melempar dan ditolak", () => {
    assert.equal(periksa({ sekarangMs: ms, token, rahasiaHex: "nol" }).sah, false);
    assert.equal(periksa({ sekarangMs: ms, token, rahasiaHex: undefined }).sah, false);
    assert.equal(periksa({ sekarangMs: ms, token, pertemuanId: "x" }).sah, false);
    assert.equal(periksa({ sekarangMs: ms, token, pertemuanId: undefined }).sah, false);
    assert.equal(periksa({ sekarangMs: ms, token, bukaKe: 0 }).sah, false);
    assert.equal(periksa({ sekarangMs: ms, token, bukaKe: NaN }).sah, false);
    assert.equal(periksa({ sekarangMs: ms, token, periodeDetik: 0 }).sah, false);
    assert.equal(periksa({ sekarangMs: ms, token, periodeDetik: 1 }).sah, false);
    assert.equal(periksa({ sekarangMs: NaN, token }).sah, false);
    assert.equal(periksa({ sekarangMs: -1, token }).sah, false);
    assert.equal(periksa({ sekarangMs: ms, token, sekarangMs: "nanti" }).sah, false);
  });
});

describe("normalKode dan bentukMasukan", () => {
  test("normalKode membungkus normalKodeEnamDigit", () => {
    assert.equal(K.normalKode("123456"), "123456");
    assert.equal(K.normalKode(" 123 456 "), "123456");
    assert.equal(K.normalKode("123-456"), "123456");
    assert.equal(K.normalKode("000123"), "000123");
    for (const v of ["12345", "1234567", "12a456", "", null, undefined, 123456, {}]) assert.equal(K.normalKode(v), null);
  });

  test("bentukMasukan token", () => {
    assert.deepEqual(K.bentukMasukan("abcdEFGH12345_-x", undefined), { ok: true, jenis: "token", nilai: "abcdEFGH12345_-x" });
    assert.deepEqual(K.bentukMasukan("abcdEFGH12345_-x", null), { ok: true, jenis: "token", nilai: "abcdEFGH12345_-x" });
  });

  test("bentukMasukan kode (dinormalkan)", () => {
    assert.deepEqual(K.bentukMasukan(undefined, "123 456"), { ok: true, jenis: "kode", nilai: "123456" });
    assert.deepEqual(K.bentukMasukan(null, "004-567"), { ok: true, jenis: "kode", nilai: "004567" });
  });

  test("bentukMasukan galat", () => {
    const galat = [
      K.bentukMasukan(undefined, undefined),
      K.bentukMasukan(null, null),
      K.bentukMasukan("abcdEFGH12345_-x", "123456"),
      K.bentukMasukan("pendek", undefined),
      K.bentukMasukan(undefined, "12345"),
      K.bentukMasukan(12345678901234567, undefined),
      K.bentukMasukan("abcdEFGH12345_-!", undefined),
    ];
    for (const g of galat) {
      assert.equal(g.ok, false);
      assert.equal(g.galat, K.GALAT_BENTUK_KODE);
    }
  });
});

describe("tanpa tabrakan fatal", () => {
  test("10.000 kode acak: kode sah selalu diterima dan tidak ada kode pertemuan lain yang lolos dua jendela", () => {
    const rahasia = randomBytes(32).toString("hex");
    const sekarang = 123_456_789_000;
    const w = Math.floor(sekarang / PMS);
    const sah = K.turunkanKode(rahasia, PERTEMUAN, 4, w);
    const sahSebelum = K.turunkanKode(rahasia, PERTEMUAN, 4, w - 1);
    let lolosAcak = 0;
    let tabrakanToken = 0;
    const tokenSah = new Set([sah.token, sahSebelum.token]);
    for (let i = 0; i < 10_000; i++) {
      const acak = String(randomBytes(4).readUInt32BE(0) % 1_000_000).padStart(6, "0");
      const hasil = K.periksaKode({ rahasiaHex: rahasia, pertemuanId: PERTEMUAN, bukaKe: 4, sekarangMs: sekarang, periodeDetik: P, kode: acak });
      if (hasil.sah) {
        // satu-satunya cara lolos: kebetulan sama dengan salah satu dari dua kode sah
        assert.ok(acak === sah.kode || acak === sahSebelum.kode, `kode ${acak} lolos tanpa sama dengan kode sah`);
        lolosAcak++;
      }
      const tokenAcak = randomBytes(12).toString("base64url");
      if (tokenSah.has(tokenAcak)) tabrakanToken++;
      assert.equal(K.periksaKode({ rahasiaHex: rahasia, pertemuanId: PERTEMUAN, bukaKe: 4, sekarangMs: sekarang, periodeDetik: P, token: tokenAcak }).sah, false);
    }
    assert.equal(tabrakanToken, 0);
    // Peluang kebetulan ~ 2/1e6 per percobaan; 10.000 percobaan hampir pasti tidak ada atau sangat sedikit.
    assert.ok(lolosAcak <= 3, `terlalu banyak kode acak lolos: ${lolosAcak}`);
    assert.equal(K.periksaKode({ rahasiaHex: rahasia, pertemuanId: PERTEMUAN, bukaKe: 4, sekarangMs: sekarang, periodeDetik: P, kode: sah.kode }).sah, true);
  });

  test("10.000 token unik antar jendela (tanpa tabrakan token)", () => {
    const rahasia = randomBytes(32).toString("hex");
    const lihat = new Set();
    for (let w = 0; w < 10_000; w++) lihat.add(K.turunkanKode(rahasia, PERTEMUAN, 1, w).token);
    assert.equal(lihat.size, 10_000);
  });

  test("10.000 rahasia acak: kode jendela yang sama hampir selalu berbeda antar rahasia", () => {
    const lihat = new Map();
    let tabrakan = 0;
    for (let i = 0; i < 10_000; i++) {
      const { kode } = K.turunkanKode(randomBytes(32).toString("hex"), PERTEMUAN, 1, 1);
      if (lihat.has(kode)) tabrakan++;
      lihat.set(kode, true);
    }
    // 10.000 nilai dari 1.000.000: harapan tabrakan ~ 50 (ulang tahun); pastikan tersebar luas, bukan menumpuk.
    assert.ok(tabrakan < 200, `kode terlalu menumpuk: ${tabrakan} tabrakan`);
    assert.ok(lihat.size > 9_700);
  });
});

describe("periksaKode: pembandingan waktu-tetap", () => {
  const W = 5;
  const sekarangMs = W * PMS + 1000;
  const turunan = (w) => K.turunkanKode(RAHASIA, PERTEMUAN, 1, w);
  /** Jalankan `fn` dengan `timingSafeEqual` dimata-matai (tetap memanggil yang asli); kembalikan panggilannya. */
  function mataMatai(t, fn) {
    const mata = t.mock.method(kripto, "timingSafeEqual");
    const hasil = fn();
    const panggilan = mata.mock.calls.map((c) => c.arguments.map((b) => Buffer.from(b).toString("utf8")));
    mata.mock.restore();
    return { hasil, panggilan };
  }

  test("token: kedua jendela (w dan w-1) SELALU dibandingkan dengan timingSafeEqual, juga saat jendela pertama sudah cocok", (t) => {
    for (const [w, sah] of [[W, true], [W - 1, true], [W - 2, false], [W + 1, false]]) {
      const token = turunan(w).token;
      const { hasil, panggilan } = mataMatai(t, () => periksa({ sekarangMs, token }));
      assert.equal(hasil.sah, sah, `jendela ${w}`);
      assert.deepEqual(panggilan, [[token, turunan(W).token], [token, turunan(W - 1).token]], `jendela ${w}: dua pembandingan, tanpa hubung-singkat`);
    }
  });

  test("kode 6 digit: sama, dua pembandingan waktu-tetap terhadap kode w dan w-1", (t) => {
    for (const kode of [turunan(W).kode, turunan(W - 1).kode, "000000"]) {
      const { panggilan } = mataMatai(t, () => periksa({ sekarangMs, kode }));
      assert.deepEqual(panggilan, [[kode, turunan(W).kode], [kode, turunan(W - 1).kode]]);
    }
  });

  test("token salah sepanjang token sah tetap dibandingkan dua kali (bukan dengan ===)", (t) => {
    const { hasil, panggilan } = mataMatai(t, () => periksa({ sekarangMs, token: "x".repeat(turunan(W).token.length) }));
    assert.equal(hasil.sah, false);
    assert.equal(panggilan.length, 2);
  });

  test("panjang berbeda: ditolak tanpa melempar dan tanpa memanggil timingSafeEqual dengan panjang yang tak sama", (t) => {
    const mata = t.mock.method(kripto, "timingSafeEqual");
    const pendek = "x".repeat(8);
    const hasil = K.periksaKode({ rahasiaHex: RAHASIA, pertemuanId: PERTEMUAN, bukaKe: 1, periodeDetik: P, sekarangMs, token: pendek });
    assert.equal(hasil.sah, false);
    for (const c of mata.mock.calls) assert.equal(c.arguments[0].length, c.arguments[1].length, "timingSafeEqual hanya untuk panjang sama");
    assert.equal(mata.mock.calls.filter((c) => c.error !== undefined).length, 0);
  });

  test("jendela 0: hanya satu kandidat (w-1 negatif dilewati)", (t) => {
    const token = K.turunkanKode(RAHASIA, PERTEMUAN, 1, 0).token;
    const { hasil, panggilan } = mataMatai(t, () => periksa({ sekarangMs: 0, token }));
    assert.equal(hasil.sah, true);
    assert.equal(panggilan.length, 1);
  });

  test("sumber: pembandingan kode memakai timingSafeEqual dan tidak pernah === pada token atau kode turunan", () => {
    const sumber = readFileSync(new URL("../../src/bimbel/kodeJendela.ts", import.meta.url), "utf8").replace(/\/\*[\s\S]*?\*\//g, "").replace(/^\s*\/\/.*$/gm, "");
    assert.match(sumber, /return timingSafeEqual\(x, y\);/);
    assert.doesNotMatch(sumber, /turunan\.(token|kode)\s*[!=]==|[!=]==\s*turunan\.(token|kode)|bentuk\.nilai\s*[!=]==/);
  });
});

// ---------------------------------------------------------------------------------------------
// Label seminar (A-112): `LABEL_KODE_SEMINAR` menggantikan id pertemuan; label lain tetap ditolak
// ---------------------------------------------------------------------------------------------

const { LABEL_KODE_SEMINAR: LABEL } = await import("../../lib/bimbel/skema.js");

describe("label kode seminar", () => {
  test("label `acara` diterima turunkanKode, kodeBerjalan, dan periksaKode; rumus HMAC sama dengan pertemuan", () => {
    assert.equal(LABEL, "acara");
    assert.ok(K.labelKodeSah(LABEL));
    const kunci = Buffer.from(RAHASIA, "hex");
    const hasil = K.turunkanKode(RAHASIA, LABEL, 2, 77);
    assert.equal(hasil.token, createHmac("sha256", kunci).update(`qr|acara|2|77`).digest().subarray(0, 12).toString("base64url"));
    assert.equal(hasil.kode, String(createHmac("sha256", kunci).update(`kode|acara|2|77`).digest().readUInt32BE(0) % 1_000_000).padStart(6, "0"));
    const daftar = K.kodeBerjalan(RAHASIA, LABEL, 2, 77 * PMS + 5, P);
    assert.equal(daftar.length, 6);
    assert.deepEqual({ token: daftar[0].token, kode: daftar[0].kode }, hasil);
    for (const w of [77, 76]) {
      const k = K.turunkanKode(RAHASIA, LABEL, 2, w);
      const dasar = { rahasiaHex: RAHASIA, pertemuanId: LABEL, bukaKe: 2, periodeDetik: P, sekarangMs: 77 * PMS + 5 };
      assert.equal(K.periksaKode({ ...dasar, token: k.token }).sah, true, `token w=${w}`);
      assert.equal(K.periksaKode({ ...dasar, kode: k.kode }).sah, true, `kode w=${w}`);
    }
  });

  test("label lain yang bukan id pertemuan tetap melempar (periksaKode menelan galat, jadi label salah harus gagal di sini)", () => {
    for (const label of ["Acara", "ACARA", "acara1", "acara ", " acara", "acara|1", "seminar", "", "A_pu", null, undefined, 1]) {
      assert.throws(() => K.turunkanKode(RAHASIA, label, 1, 1), RangeError, String(label));
      assert.equal(K.labelKodeSah(label), false, String(label));
    }
    assert.throws(() => K.kodeBerjalan(RAHASIA, "Acara", 1, 1000, P), RangeError);
    // periksaKode tidak melempar, tetapi menolak semua kode untuk label yang salah (termasuk kode yang dibuat dengan label sah).
    const k = K.turunkanKode(RAHASIA, LABEL, 1, 3);
    assert.equal(K.periksaKode({ rahasiaHex: RAHASIA, pertemuanId: "Acara", bukaKe: 1, periodeDetik: P, sekarangMs: 3 * PMS, token: k.token }).sah, false);
  });

  test("kode seminar dan kode pertemuan berbeda dengan rahasia, bukaKe, dan jendela yang sama; tidak saling diterima", () => {
    const sekarangMs = 500 * PMS + 1;
    for (const pertemuan of [PERTEMUAN, "A_pu_2", "B_mat_12"]) {
      const sem = K.turunkanKode(RAHASIA, LABEL, 1, 500);
      const per = K.turunkanKode(RAHASIA, pertemuan, 1, 500);
      assert.notEqual(sem.token, per.token, pertemuan);
      const dasar = { rahasiaHex: RAHASIA, bukaKe: 1, periodeDetik: P, sekarangMs };
      assert.equal(K.periksaKode({ ...dasar, pertemuanId: LABEL, token: per.token }).sah, false, `token ${pertemuan} ditolak seminar`);
      assert.equal(K.periksaKode({ ...dasar, pertemuanId: pertemuan, token: sem.token }).sah, false, `token seminar ditolak ${pertemuan}`);
    }
    // Kode 6 digit: tabrakan kebetulan mungkin untuk satu jendela, tetapi tidak untuk banyak jendela sekaligus.
    let beda = 0;
    for (let w = 0; w < 50; w++) if (K.turunkanKode(RAHASIA, LABEL, 1, w).kode !== K.turunkanKode(RAHASIA, PERTEMUAN, 1, w).kode) beda++;
    assert.ok(beda >= 45, `kode seminar terlalu sering sama dengan kode pertemuan: ${50 - beda}`);
  });
});
