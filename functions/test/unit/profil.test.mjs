// Tes profil akun (kontrak 4.19, A-160 sampai A-163): functions/src/profil.ts. Tanpa emulator.
//
// Vektor `profil`, `noHpProfil`, `instagramProfil`, dan `instansi` di test/fixtures/bimbel/vektor-validasi.json juga dipakai cermin Dart di
// apps/portal, jadi keduanya harus memberi hasil yang persis sama (termasuk urutan kunci).
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { describe, test } from "node:test";

const P = await import("../../lib/profil.js");

const v = JSON.parse(readFileSync(new URL("../fixtures/bimbel/vektor-validasi.json", import.meta.url), "utf8"));

describe("vektor bersama", () => {
  test("ada kasus untuk empat jenjang, luar negeri, dan di bawah 18", () => {
    assert.ok(v.profil.length >= 40, `hanya ${v.profil.length} kasus`);
    for (const j of ["sma", "gapYear", "s1", "s2"]) assert.ok(v.profil.some((x) => x.profil.jenjang === j && x.hasil.length === 0), j);
    assert.ok(v.profil.some((x) => x.profil.negara && x.hasil.includes("kotaLuar")));
    assert.ok(v.profil.some((x) => x.hasil.includes("setujuWali")));
  });

  for (const x of v.profil) {
    test(`periksaProfil: ${x.nama}`, () => {
      assert.deepEqual(P.periksaProfil(x.profil, new Date(x.sekarang)), x.hasil);
    });
  }

  test("normalNoHpProfil", () => {
    for (const x of v.noHpProfil) assert.equal(P.normalNoHpProfil(x.masukan), x.hasil, String(x.masukan));
  });

  test("normalInstagramProfil", () => {
    for (const x of v.instagramProfil) assert.equal(P.normalInstagramProfil(x.masukan), x.hasil, String(x.masukan));
  });

  test("instansi", () => {
    for (const x of v.instansi) assert.equal(P.instansi(x.profil), x.hasil, x.nama);
  });
});

describe("periksaProfil: masukan rusak", () => {
  test("bukan objek dibaca sebagai profil kosong", () => {
    const kosong = P.periksaProfil({}, new Date());
    for (const x of [null, undefined, 5, "teks", []]) assert.deepEqual(P.periksaProfil(x, new Date()), kosong);
  });
});

describe("salinProfil (nama kolom datar di pendaftar.data)", () => {
  const sekarang = new Date("2026-12-07T03:00:00Z");
  const lengkap = (nama) => v.profil.find((x) => x.nama === nama).profil;

  test("SMA: sekolah, kelas, minat; tanpa kolom kuliah, wali, atau server", () => {
    const s = P.salinProfil({ ...lengkap("sma lengkap"), noHp: "+62 812-3456-7890", nama: "  Siti   Aminah " });
    assert.deepEqual(s, {
      nama: "Siti Aminah",
      noHp: "081234567890",
      instagram: "siti.aminah",
      tanggalLahir: "2004-05-17",
      provinsi: "Jawa Timur",
      kota: "Kabupaten Gresik",
      alamat: "Jalan Contoh Nomor 1",
      kodePos: "61161",
      jenjang: "sma",
      sekolah: "SMA Contoh 1",
      kelas: "XII",
      minat: [{ kampus: "Universitas Contoh", jurusan: "Teknik Informatika" }],
    });
  });

  test("jenis kelamin disalin hanya bila sah; profil tanpa jenis kelamin tetap lengkap (A-176)", () => {
    const dasar = lengkap("sma lengkap");
    assert.equal(P.salinProfil({ ...dasar, jenisKelamin: "lakiLaki" }).jenisKelamin, "lakiLaki");
    assert.equal(P.salinProfil({ ...dasar, jenisKelamin: "perempuan" }).jenisKelamin, "perempuan");
    for (const x of [undefined, "", "L", "Laki-laki", 1]) {
      assert.equal("jenisKelamin" in P.salinProfil({ ...dasar, jenisKelamin: x }), false, String(x));
    }
    const { jenisKelamin: _, ...tanpa } = dasar;
    assert.deepEqual(P.periksaProfil({ ...tanpa, adaFoto: true }, sekarang), []);
    assert.deepEqual(P.periksaProfil({ ...tanpa, jenisKelamin: "lainnya", adaFoto: true }, sekarang), []);
  });

  test("Gap Year: tahun lulus, bukan kelas", () => {
    const s = P.salinProfil({ ...lengkap("gapYear lengkap"), kelas: "XII" });
    assert.equal(s.tahunLulus, "2025");
    assert.equal("kelas" in s, false);
  });

  test("S1: kampus, fakultas, jurusan, angkatan", () => {
    const s = P.salinProfil({ ...lengkap("s1 lengkap"), sekolah: "SMA Lama" });
    assert.deepEqual(
      [s.kampus, s.fakultas, s.jurusan, s.angkatan],
      ["Universitas Contoh", "Fakultas Teknik", "Teknik Sipil", "2022"],
    );
    for (const k of ["sekolah", "kelas", "minat", "s1"]) assert.equal(k in s, false, k);
  });

  test("S2: kolom datar dari S2, S1 disimpan; luar negeri menambah negara dan kota", () => {
    const s = P.salinProfil(lengkap("luar negeri lengkap"));
    assert.deepEqual([s.kampus, s.jurusan, s.angkatan], ["Institut Contoh", "Manajemen", "2026"]);
    assert.equal(s.s1.kampus, "Universitas Contoh");
    assert.deepEqual([s.negara, s.kotaLuar], ["Malaysia", "Kuala Lumpur"]);
  });

  test("hasil salinan profil lengkap tetap lengkap sebagai profil", () => {
    for (const j of ["sma lengkap", "gapYear lengkap"]) {
      const s = P.salinProfil(lengkap(j));
      assert.deepEqual(P.periksaProfil({ ...s, setujuData: true, adaFoto: true }, sekarang), [], j);
    }
  });
});
