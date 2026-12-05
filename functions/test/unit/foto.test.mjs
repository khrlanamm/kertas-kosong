// Tes murni foto.ts (kontrak bagian 3, 4.15, 8.1, 8.9). Tanpa emulator. Berkas foto.ts juga memuat callable
// `ambilFoto`, jadi memuatnya menarik firebase-functions, tetapi tidak ada koneksi atau inisialisasi aplikasi.
import assert from "node:assert/strict";
import { describe, test } from "node:test";

const F = await import("../../lib/bimbel/berkasFoto.js");
const S = await import("../../lib/bimbel/skema.js");

const MAKS = 1572864;
const GALAT = "Foto formal tidak valid.";

/** Buat buffer berukuran `n` byte dengan awalan `awal` (sisanya nol). */
function buatBerkas(awal, n = awal.length) {
  const b = Buffer.alloc(n);
  Buffer.from(awal).copy(b);
  return b;
}

const JPEG = [0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46, 0x00, 0x01];
const PNG = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d];
const WEBP = [0x52, 0x49, 0x46, 0x46, 0x24, 0x00, 0x00, 0x00, 0x57, 0x45, 0x42, 0x50];
const teks = (s) => [...Buffer.from(s)];
const SVG = teks('<svg xmlns="http://www.w3.org/2000/svg"></svg>');
const GIF = teks("GIF89a\x01\x00\x01\x00\x00\x00\x00");
const HTML = teks("<!DOCTYPE html><script>alert(1)</script>");

const SAH = [
  ["image/jpeg", JPEG],
  ["image/png", PNG],
  ["image/webp", WEBP],
];

describe("konstanta", () => {
  test("batas ukuran berasal dari skema.ts", () => {
    assert.equal(S.BATAS.fotoMaksByte, MAKS);
    assert.equal(S.BATAS.ambilFotoMaksByte, 2 * 1024 * 1024);
  });
});

describe("deteksiTipeFoto", () => {
  test("tiga format sah dikenali", () => {
    for (const [tipe, awal] of SAH) assert.equal(F.deteksiTipeFoto(buatBerkas(awal)), tipe);
  });

  test("kurang dari 12 byte, null, dan bukan byte ditolak", () => {
    assert.equal(F.deteksiTipeFoto(buatBerkas(JPEG).subarray(0, 11)), null);
    assert.equal(F.deteksiTipeFoto(null), null);
    assert.equal(F.deteksiTipeFoto(undefined), null);
    assert.equal(F.deteksiTipeFoto("ÿØÿà"), null);
    assert.equal(F.deteksiTipeFoto([...JPEG]), null);
  });

  test("RIFF tanpa WEBP (mis. WAV atau AVI) bukan WebP", () => {
    const wav = [0x52, 0x49, 0x46, 0x46, 0x24, 0x00, 0x00, 0x00, 0x57, 0x41, 0x56, 0x45];
    assert.equal(F.deteksiTipeFoto(buatBerkas(wav)), null);
  });

  test("PNG dengan satu byte tanda tangan salah ditolak", () => {
    const rusak = [...PNG];
    rusak[7] = 0x0b;
    assert.equal(F.deteksiTipeFoto(buatBerkas(rusak)), null);
  });
});

describe("periksaFoto", () => {
  test("tiga format sah dengan tipe yang cocok lolos", () => {
    for (const [tipe, awal] of SAH) {
      assert.equal(F.periksaFoto({ ukuranByte: 5000, tipe, byteAwal: buatBerkas(awal) }), null, tipe);
    }
  });

  test("byteAwal lebih panjang dari 12 byte (Buffer penuh) tetap lolos", () => {
    const b = buatBerkas(JPEG, 4096);
    assert.equal(F.periksaFoto({ ukuranByte: b.length, tipe: "image/jpeg", byteAwal: b }), null);
  });

  test("SVG, GIF, dan HTML palsu dengan tipe benar ditolak", () => {
    for (const [nama, awal] of [["svg", SVG], ["gif", GIF], ["html", HTML]]) {
      for (const [tipe] of SAH) {
        assert.equal(F.periksaFoto({ ukuranByte: 5000, tipe, byteAwal: buatBerkas(awal, 64) }), GALAT, `${nama} sebagai ${tipe}`);
      }
    }
  });

  test("tipe yang dinyatakan tidak sama dengan isi ditolak", () => {
    assert.equal(F.periksaFoto({ ukuranByte: 5000, tipe: "image/png", byteAwal: buatBerkas(JPEG) }), GALAT);
    assert.equal(F.periksaFoto({ ukuranByte: 5000, tipe: "image/webp", byteAwal: buatBerkas(PNG) }), GALAT);
    assert.equal(F.periksaFoto({ ukuranByte: 5000, tipe: "image/jpeg", byteAwal: buatBerkas(WEBP) }), GALAT);
  });

  test("tipe di luar daftar ditolak walau isinya sah", () => {
    for (const tipe of ["image/svg+xml", "image/gif", "text/html", "IMAGE/JPEG", "image/jpg", "", null, undefined, 1]) {
      assert.equal(F.periksaFoto({ ukuranByte: 5000, tipe, byteAwal: buatBerkas(JPEG) }), GALAT, String(tipe));
    }
  });

  test("ukuran tepat 1.572.864 lolos, 1.572.865 ditolak", () => {
    const b = buatBerkas(JPEG);
    assert.equal(F.periksaFoto({ ukuranByte: MAKS, tipe: "image/jpeg", byteAwal: b }), null);
    assert.equal(F.periksaFoto({ ukuranByte: MAKS + 1, tipe: "image/jpeg", byteAwal: b }), GALAT);
  });

  test("ukuran nol, negatif, pecahan, NaN, Infinity, atau bukan angka ditolak", () => {
    const b = buatBerkas(JPEG);
    for (const ukuranByte of [0, -1, 11, 1.5, Number.NaN, Number.POSITIVE_INFINITY, "5000", null, undefined]) {
      assert.equal(F.periksaFoto({ ukuranByte, tipe: "image/jpeg", byteAwal: b }), GALAT, String(ukuranByte));
    }
  });

  test("byteAwal kurang dari 12 byte atau bukan byte ditolak", () => {
    assert.equal(F.periksaFoto({ ukuranByte: 5000, tipe: "image/jpeg", byteAwal: Buffer.from([0xff, 0xd8, 0xff]) }), GALAT);
    assert.equal(F.periksaFoto({ ukuranByte: 5000, tipe: "image/jpeg", byteAwal: null }), GALAT);
    assert.equal(F.periksaFoto({ ukuranByte: 5000, tipe: "image/jpeg", byteAwal: "ÿØÿà" }), GALAT);
  });
});

describe("dekodeFotoBase64", () => {
  const b64 = (b) => b.toString("base64");

  test("tiga format sah terdekode dengan tipe terdeteksi", () => {
    for (const [tipe, awal] of SAH) {
      const asli = buatBerkas(awal, 300);
      const h = F.dekodeFotoBase64(b64(asli));
      assert.equal(h.galat, null, tipe);
      assert.equal(h.tipe, tipe);
      assert.deepEqual(h.byte, asli);
    }
  });

  test("ukuran tepat 1.572.864 byte lolos, 1.572.865 ditolak", () => {
    const pas = F.dekodeFotoBase64(b64(buatBerkas(JPEG, MAKS)));
    assert.equal(pas.galat, null);
    assert.equal(pas.byte.length, MAKS);
    const lebih = F.dekodeFotoBase64(b64(buatBerkas(JPEG, MAKS + 1)));
    assert.equal(lebih.galat, GALAT);
    assert.equal(lebih.byte, null);
  });

  test("teks raksasa ditolak tanpa mendekode (cepat)", () => {
    const awal = process.hrtime.bigint();
    const h = F.dekodeFotoBase64("A".repeat(50 * 1024 * 1024));
    assert.equal(h.galat, GALAT);
    assert.ok(Number(process.hrtime.bigint() - awal) / 1e6 < 1000, "harus tolak cepat");
  });

  test("awalan data: URL ditolak (juga dengan spasi dan huruf besar di depan)", () => {
    const isi = b64(buatBerkas(JPEG, 100));
    for (const awalan of ["data:image/jpeg;base64,", "DATA:image/png;base64,", "  data:;base64,", "\ndata:image/webp;base64,"]) {
      assert.equal(F.dekodeFotoBase64(awalan + isi).galat, GALAT, awalan);
    }
  });

  test("base64 rusak: karakter asing, spasi, baris baru, base64url, padding salah", () => {
    const isi = b64(buatBerkas(JPEG, 99)); // 99 byte: panjang kelipatan 4 tanpa padding
    assert.equal(F.dekodeFotoBase64(isi).galat, null);
    const rusak = [
      isi.slice(0, 20) + "!" + isi.slice(21),
      isi.slice(0, 20) + " " + isi.slice(20),
      isi.slice(0, 20) + "\n" + isi.slice(20),
      isi + "\n",
      " " + isi,
      isi.replace(/\+/g, "-").replace(/\//g, "_") + "====",
      isi.slice(0, -1),
      isi + "=",
      isi + "A",
      "====",
      "@@@@",
    ];
    for (const r of rusak) assert.equal(F.dekodeFotoBase64(r).galat, GALAT, JSON.stringify(r.slice(-8)));
  });

  test("base64url (tanda minus dan garis bawah) ditolak", () => {
    const b = Buffer.from([0xff, 0xd8, 0xff, 0xfb, 0xff, 0xfe, 0xff, 0xfb, 0xef, 0xbf, 0xbe, 0x3f]);
    const baku = b.toString("base64");
    assert.match(baku, /[+/]/);
    assert.equal(F.dekodeFotoBase64(baku).galat, null);
    assert.equal(F.dekodeFotoBase64(baku.replace(/\+/g, "-").replace(/\//g, "_")).galat, GALAT);
  });

  test("bit sisa tidak kanonik ditolak", () => {
    // 13 byte: padding "="; ubah karakter terakhir sebelum "=" supaya ada bit sisa bukan nol.
    const asli = b64(buatBerkas(JPEG, 13));
    assert.match(asli, /=$/);
    const huruf = asli.at(-2);
    const lain = huruf === "B" ? "C" : "B";
    const ubah = asli.slice(0, -2) + lain + asli.slice(-1);
    assert.equal(F.dekodeFotoBase64(ubah).galat, GALAT);
  });

  test("kosong, bukan teks, atau isi bukan gambar ditolak", () => {
    for (const x of ["", null, undefined, 123, {}, [], Buffer.from("abcd")]) {
      assert.equal(F.dekodeFotoBase64(x).galat, GALAT, String(x));
    }
    for (const [nama, awal] of [["svg", SVG], ["gif", GIF], ["html", HTML]]) {
      assert.equal(F.dekodeFotoBase64(b64(buatBerkas(awal, 128))).galat, GALAT, nama);
    }
  });

  test("gambar lebih pendek dari 12 byte ditolak", () => {
    assert.equal(F.dekodeFotoBase64(b64(Buffer.from([0xff, 0xd8, 0xff, 0xe0]))).galat, GALAT);
  });
});

describe("jalurFoto", () => {
  test("bentuk foto/{pid}/{uid}/formal", () => {
    assert.equal(F.jalurFoto("prog-uji-2027", "uid-peserta-1"), "foto/prog-uji-2027/uid-peserta-1/formal");
    assert.equal(F.jalurFoto("AbC123", "uji-AbC123-7"), "foto/AbC123/uji-AbC123-7/formal");
  });

  test("id kosong, berisi garis miring, atau titik-titik ditolak", () => {
    const buruk = ["", "..", ".", "a/b", "../x", "a/../b", "/abc", "abc/", "a\\b", "a b", "__x__", "-awal", "a.b", " abc", "abc\n", "a%2Fb"];
    for (const x of buruk) {
      assert.throws(() => F.jalurFoto(x, "uid-1"), /tidak valid/, `pid ${JSON.stringify(x)}`);
      assert.throws(() => F.jalurFoto("prog-1", x), /tidak valid/, `uid ${JSON.stringify(x)}`);
    }
  });

  test("bukan teks ditolak", () => {
    for (const x of [null, undefined, 1, {}, ["a"]]) {
      assert.throws(() => F.jalurFoto(x, "uid-1"), /tidak valid/);
      assert.throws(() => F.jalurFoto("prog-1", x), /tidak valid/);
    }
  });

  test("id sepanjang 128 lolos, 129 ditolak", () => {
    assert.doesNotThrow(() => F.jalurFoto("a".repeat(128), "u"));
    assert.throws(() => F.jalurFoto("a".repeat(129), "u"), /tidak valid/);
  });

  test("jenis: formal bawaan, bukti media sosial di folder yang sama (A-125)", () => {
    assert.equal(F.jalurFoto("p1", "u1", "formal"), "foto/p1/u1/formal");
    assert.equal(F.jalurFoto("p1", "u1", "instagram"), "foto/p1/u1/bukti-instagram");
    assert.equal(F.jalurFoto("p1", "u1", "youtube"), "foto/p1/u1/bukti-youtube");
    assert.equal(F.jalurBukti("p1", "u1", "instagram"), "foto/p1/u1/bukti-instagram");
    for (const j of S.ENUM.jenisFoto) assert.ok(F.jalurFoto("p1", "u1", j).startsWith(F.awalanFotoPendaftar("p1", "u1")));
    assert.equal(F.awalanFotoPendaftar("p1", "u1"), "foto/p1/u1/");
  });

  test("jenis tidak dikenal ditolak, tidak menjadi segmen jalur", () => {
    for (const j of ["", "tiktok", "../formal", "bukti-instagram", "Formal"]) {
      assert.throws(() => F.jalurFoto("p1", "u1", j), /tidak valid/, j);
    }
    assert.throws(() => F.awalanFotoPendaftar("p1", "../u1"), /tidak valid/);
  });

  test("pola JALUR_STORAGE mencakup foto formal dan bukti", () => {
    const pola = S.JALUR_STORAGE.map((j) => j.pola);
    assert.ok(pola.includes("foto/{pid}/{uid}/formal"));
    assert.ok(pola.includes("foto/{pid}/{uid}/bukti-{platform}"));
    for (const p of S.ENUM.platformSosmed) assert.equal(F.namaBerkasFoto(p), `bukti-${p}`);
  });
});

describe("keluaranFoto", () => {
  test("foto sah kembali sebagai {tipe, base64}", () => {
    for (const [tipe, awal] of SAH) {
      const b = buatBerkas(awal, 500);
      const h = F.keluaranFoto(b);
      assert.equal(h.tipe, tipe);
      assert.equal(h.base64, b.toString("base64"));
    }
  });

  test("foto di batas unggah muat dalam batas keluaran 2 MiB; Uint8Array biasa juga dibaca", () => {
    const b = buatBerkas(JPEG, MAKS);
    const h = F.keluaranFoto(new Uint8Array(b));
    assert.equal(h.base64.length, 2 * 1024 * 1024);
    assert.ok(h.base64.length <= S.BATAS.ambilFotoMaksByte);
  });

  test("foto lebih besar dari batas keluaran atau bukan gambar menghasilkan null", () => {
    assert.equal(F.keluaranFoto(buatBerkas(JPEG, MAKS + 3)), null);
    assert.equal(F.keluaranFoto(buatBerkas(HTML, 64)), null);
    assert.equal(F.keluaranFoto(Buffer.alloc(0)), null);
  });
});

describe("foto formal akun (A-141 sampai A-143)", () => {
  test("jalur fotoAkun/{uid}/formal, terpisah dari foto/{pid}/", () => {
    assert.equal(F.awalanFotoAkun("u1"), "fotoAkun/u1/");
    assert.equal(F.jalurFotoAkun("u1"), "fotoAkun/u1/formal");
    assert.ok(!F.jalurFotoAkun("u1").startsWith("foto/"), "sapuan foto/ per program tidak menyentuh foto akun");
    assert.ok(!"fotoAkun/u10/formal".startsWith(F.awalanFotoAkun("u1")), "garis miring penutup: u1 bukan u10");
    for (const u of ["", "..", "a/b", "../u1", "__x__", 7, null]) assert.throws(() => F.jalurFotoAkun(u), /tidak valid/, String(u));
    assert.ok(S.JALUR_STORAGE.some((j) => j.pola === "fotoAkun/{uid}/formal" && j.tulis === "server" && j.baca === "server"));
  });

  const prog = (o = {}) => ({ jenis: "bimbel", status: "terbit", ...o });
  const p = (programId, dibuatMs, o = {}) => ({ programId, fotoPath: `foto/${programId}/u1/formal`, dibuatMs, program: prog(), ...o });

  test("calonAdopsiFoto: terbaru dulu, hanya yang punya foto, program ada dan datanya belum dihapus", () => {
    const daftar = [
      p("lama", 10),
      p("baru", 30),
      p("tengah", 20, { program: prog({ status: "selesai" }) }),
      p("tanpaFoto", 40, { fotoPath: undefined }),
      p("kosong", 41, { fotoPath: "" }),
      p("hilang", 50, { program: null }),
      p("dihapus", 60, { program: prog({ status: "dihapus" }) }),
      p("dataHapus", 70, { program: prog({ status: "selesai", dataDihapus: 123 }) }),
      p("../x", 80),
    ];
    assert.deepEqual(F.calonAdopsiFoto(daftar), ["baru", "tengah", "lama"]);
    assert.deepEqual(F.calonAdopsiFoto(daftar, 2), ["baru", "tengah"]);
    assert.deepEqual(F.calonAdopsiFoto([p("b", 5), p("a", 5)]), ["a", "b"], "seri: urut id program");
    assert.deepEqual(F.calonAdopsiFoto([]), []);
  });

  test("rencanaSinkronFoto: hanya pendaftaran bimbel yang masih berjalan, berbatas, kecuali program pemanggil", () => {
    const daftar = [
      p("aktif", 10),
      p("draf", 11, { program: prog({ status: "draf" }) }),
      p("selesai", 12, { program: prog({ status: "selesai" }) }),
      p("dihapus", 13, { program: prog({ status: "dihapus" }) }),
      p("dataHapus", 14, { program: prog({ dataDihapus: 1 }) }),
      p("seminar", 15, { program: prog({ jenis: "seminar" }), fotoPath: undefined }),
      p("seminarFoto", 16, { program: prog({ jenis: "seminar" }) }),
      p("hilang", 17, { program: null }),
      p("tanpaFoto", 18, { fotoPath: undefined }),
      p("sendiri", 19),
    ];
    assert.deepEqual(F.rencanaSinkronFoto(daftar, { kecuali: "sendiri" }), { programId: ["draf", "aktif"], dilewati: 0 });
    assert.deepEqual(F.rencanaSinkronFoto(daftar), { programId: ["sendiri", "draf", "aktif"], dilewati: 0 });
    assert.deepEqual(F.rencanaSinkronFoto(daftar, { maks: 1 }), { programId: ["sendiri"], dilewati: 2 });
    assert.equal(S.BATAS.fotoAkunPendaftarMaks, 20);
    const banyak = Array.from({ length: 25 }, (_, i) => p(`p${String(i).padStart(2, "0")}`, i));
    const r = F.rencanaSinkronFoto(banyak);
    assert.equal(r.programId.length, S.BATAS.fotoAkunPendaftarMaks);
    assert.equal(r.dilewati, 5);
    assert.equal(r.programId[0], "p24", "terbaru dulu");
  });
});
