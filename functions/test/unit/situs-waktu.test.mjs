// Tes perhitungan tanggal di website: status pendaftaran, blok berjadwal, status kegiatan, dan urutan kartu.
// Modulnya TypeScript biasa tanpa impor lain, jadi Node bisa langsung membacanya (Node 22.18 ke atas).
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { describe, test } from "node:test";
import { rentangPanjang, rentangPendek, statusDaftar, tampilanDaftar } from "../../../apps/web/src/lib/daftar.ts";
import { bandingkanKegiatan, sedangTampil, statusKegiatan } from "../../../apps/web/src/lib/waktu.ts";

const pada = (iso) => Date.parse(iso);
const seminar = {
  buka: "2026-12-31T00:00:00+07:00",
  tutup: "2027-01-16T00:00:00+07:00",
  lokasiSampai: "2027-01-16T13:00:00+07:00",
};
const peserta = { buka: "2026-12-31T00:00:00+07:00", tutup: "2027-02-01T00:00:00+07:00" };

describe("statusDaftar", () => {
  for (const [waktu, harap] of [
    ["2026-12-30T23:59:59+07:00", "belum"],
    ["2026-12-31T00:00:00+07:00", "dibuka"],
    ["2027-01-15T23:59:59+07:00", "dibuka"],
    ["2027-01-16T00:00:00+07:00", "lokasi"],
    ["2027-01-16T12:59:59+07:00", "lokasi"],
    ["2027-01-16T13:00:00+07:00", "ditutup"],
  ]) {
    test(`seminar pada ${waktu}: ${harap}`, () => assert.equal(statusDaftar(seminar, pada(waktu)), harap));
  }

  test("peserta bimbel tidak punya status lokasi", () => {
    assert.equal(statusDaftar(peserta, pada("2027-01-31T23:59:59+07:00")), "dibuka");
    assert.equal(statusDaftar(peserta, pada("2027-02-01T00:00:00+07:00")), "ditutup");
  });

  test("kuota penuh hanya menggantikan status dibuka", () => {
    const penuh = { ...seminar, penuh: true };
    assert.equal(statusDaftar(penuh, pada("2026-12-30T23:59:59+07:00")), "belum");
    assert.equal(statusDaftar(penuh, pada("2026-12-31T00:00:00+07:00")), "penuh");
    assert.equal(statusDaftar(penuh, pada("2027-01-15T23:59:59+07:00")), "penuh");
    assert.equal(statusDaftar(penuh, pada("2027-01-16T00:00:00+07:00")), "lokasi");
    assert.equal(statusDaftar(penuh, pada("2027-01-16T13:00:00+07:00")), "ditutup");
    assert.equal(statusDaftar({ ...seminar, penuh: false }, pada("2026-12-31T00:00:00+07:00")), "dibuka");
  });
});

describe("teks pendaftaran", () => {
  test("rentang memakai hari terakhir, bukan hari berikutnya", () => {
    assert.equal(rentangPendek(seminar), "31 Des 2026 - 15 Jan 2027");
    assert.equal(rentangPendek({ buka: "2027-01-02T00:00:00+07:00", tutup: "2027-01-16T00:00:00+07:00" }), "2 Jan - 15 Jan 2027");
    assert.equal(rentangPanjang(seminar), "31 Desember 2026 sampai 15 Januari 2027");
    assert.equal(rentangPanjang(peserta), "31 Desember 2026 sampai 31 Januari 2027");
  });

  test("tombol mengikuti status", () => {
    const t = (status) => tampilanDaftar(status, seminar, "Daftar jadi peserta");
    assert.deepEqual([t("belum").tombol, t("belum").lencana, t("belum").utama], ["Buat akun dulu", "Dibuka 31 Des", false]);
    assert.deepEqual([t("dibuka").tombol, t("dibuka").utama, t("dibuka").tujuan], ["Daftar jadi peserta", true, "formulir"]);
    assert.match(t("lokasi").catatan, /^Hari ini, 16 Januari,/);
    assert.doesNotMatch(t("lokasi").masa, /15 Jan/, "masa pendaftaran yang sudah lewat tidak tampil di sebelah tombol yang aktif");
    assert.equal(t("dibuka").masa, "31 Des 2026 - 15 Jan 2027");
    assert.deepEqual([t("ditutup").tombol, t("ditutup").utama, t("ditutup").tujuan], ["Cek status di portal", false, "portal"]);
    assert.deepEqual([t("penuh").lencana, t("penuh").tombol, t("penuh").utama, t("penuh").tujuan], ["Kuota penuh", "Cek status di portal", false, "portal"]);
    assert.doesNotMatch(t("penuh").masa + t("penuh").catatan, /2027/, "tanggal pendaftaran tidak tampil selama kuotanya penuh");
  });
});

describe("blok dan kegiatan menurut tanggal", () => {
  test("sedangTampil: batas awal ikut, batas akhir tidak", () => {
    const r = { mulai: "2027-02-01T00:00:00+07:00", sampai: "2027-04-18T00:00:00+07:00" };
    assert.equal(sedangTampil(r, pada("2027-01-31T23:59:59+07:00")), false);
    assert.equal(sedangTampil(r, pada("2027-02-01T00:00:00+07:00")), true);
    assert.equal(sedangTampil(r, pada("2027-04-18T00:00:00+07:00")), false);
    assert.equal(sedangTampil({}, 0), true);
  });

  const hari = (mulai, akhir = mulai) => ({ mulai: pada(`${mulai}T00:00:00+07:00`), akhir: pada(`${akhir}T00:00:00+07:00`) + 864e5 });
  const s27 = hari("2027-01-16");
  const b27 = hari("2027-02-14", "2027-04-17");
  const b26 = hari("2026-03-02", "2026-04-12");
  const s26 = hari("2026-01-24");

  test("statusKegiatan: satu hari disebut hari ini, lebih dari sehari disebut berlangsung", () => {
    assert.equal(statusKegiatan(s27.mulai, s27.akhir, s27.mulai - 1), "akan");
    assert.equal(statusKegiatan(s27.mulai, s27.akhir, s27.mulai), "hariIni");
    assert.equal(statusKegiatan(b27.mulai, b27.akhir, b27.mulai), "berlangsung");
    assert.equal(statusKegiatan(b27.mulai, b27.akhir, b27.akhir), "selesai");
  });

  test("urutan: yang terdekat dulu, lalu yang selesai dari yang terbaru", () => {
    const nama = new Map([[s27, "s27"], [b27, "b27"], [b26, "b26"], [s26, "s26"]]);
    const urut = (kini) => [s26, b26, b27, s27].sort((a, b) => bandingkanKegiatan(a, b, pada(kini))).map((x) => nama.get(x));
    assert.deepEqual(urut("2026-12-25T10:00:00+07:00"), ["s27", "b27", "b26", "s26"]);
    assert.deepEqual(urut("2027-01-20T10:00:00+07:00"), ["b27", "s27", "b26", "s26"]);
    assert.deepEqual(urut("2027-05-01T10:00:00+07:00"), ["b27", "s27", "b26", "s26"]);
  });
});

test("skrip di browser membaca kuota penuh dari atribut yang ditulis saat build", () => {
  const data = readFileSync(new URL("../../../apps/web/src/data/pendaftaran.ts", import.meta.url), "utf8");
  const skrip = readFileSync(new URL("../../../apps/web/src/scripts/waktu.ts", import.meta.url), "utf8");
  assert.match(data, /"data-penuh": "penuh" in p \? "" : undefined/);
  assert.match(skrip, /penuh: "penuh" in el\.dataset/);
});

test("tanggal di data/pendaftaran.ts berzona WIB dan berurutan", () => {
  const teks = readFileSync(new URL("../../../apps/web/src/data/pendaftaran.ts", import.meta.url), "utf8");
  const nilai = (kunci) => [...teks.matchAll(new RegExp(`^    ${kunci}: "([^"]+)"`, "gm"))].map(([, v]) => v);
  const buka = nilai("buka");
  const tutup = nilai("tutup");
  assert.equal(buka.length, 4);
  assert.equal(tutup.length, 4);
  for (const v of [...buka, ...tutup]) assert.match(v, /^\d{4}-\d{2}-\d{2}T00:00:00\+07:00$/);
  for (const v of nilai("lokasiSampai")) assert.match(v, /^\d{4}-\d{2}-\d{2}T\d{2}:00:00\+07:00$/);
  buka.forEach((b, i) => assert.ok(pada(b) < pada(tutup[i]), `peran ke-${i + 1}: buka harus sebelum tutup`));
});
