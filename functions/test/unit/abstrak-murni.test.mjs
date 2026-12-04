// Tes unit bagian murni abstrak: masukan, syarat kirim, dokumen, rencana tinjau, dan skor (kontrak bagian 3, 4.12, 5, 8.7,
// 8.12; amandemen A-30, A-58, A-61). Tanpa emulator; jam disuntik lewat `sekarangMs`.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { describe, test } from "node:test";
import { createRequire } from "node:module";

const U = await import("../../lib/bimbel/abstrak/umum.js");
const S = await import("../../lib/bimbel/skema.js");
const P = await import("../../lib/bimbel/poin.js");
const { PESAN_ABSEN } = await import("../../lib/bimbel/absen/murni.js");
const { kirim } = await import("../../lib/bimbel/abstrak/kirim.js");
const { tinjau } = await import("../../lib/bimbel/abstrak/tinjau.js");
const { petaAksiKelolaAbstrak } = await import("../../lib/bimbel/abstrak/aksi.js");
const { HttpsError } = createRequire(import.meta.url)("firebase-functions/v2/https");

const MENIT = 60_000;
const HARI = 24 * 60 * MENIT;
const SEKARANG = Date.parse("2026-11-23T10:00:00Z");

const TEKS_SAH = "Ringkasan pertemuan dengan kata-kata sendiri. ".repeat(3).trim();
const dasarKirim = (ubah = {}) => ({ aksi: "kirim", programId: "prog-1", pertemuanId: "A_pu_1", teks: TEKS_SAH, ...ubah });
const dasarTinjau = (ubah = {}) => ({ aksi: "tinjau", programId: "prog-1", pertemuanId: "A_pu_1", uid: "uid-peserta-1", status: "diterima", ...ubah });
const tautanSepanjang = (n) => `https://contoh.id/${"a".repeat(n - "https://contoh.id/".length)}`;

describe("kontrak dasar", () => {
  test("pesan galat sama dengan kontrak dan memuat angka dari BATAS", () => {
    assert.equal(U.PESAN.terlaluPendek, "Abstrak minimal 100 karakter.");
    assert.equal(U.PESAN.terlaluPanjang, "Abstrak maksimal 1500 karakter.");
    assert.equal(U.PESAN.tautanTidakValid, "Tautan tidak valid.");
    assert.equal(U.PESAN.bukanKelasSendiri, "Abstrak hanya untuk pertemuan kelasmu.");
    assert.equal(U.PESAN.belumSelesai, "Pertemuan ini belum selesai.");
    assert.equal(U.PESAN.rekamanBelumAda, "Rekaman belum tersedia.");
    assert.equal(U.PESAN.sudahHadir, "Kamu sudah hadir di pertemuan ini.");
    assert.equal(U.PESAN.batasLewat, "Batas waktu mengirim abstrak sudah lewat.");
    assert.equal(U.PESAN.sudahDiterima, "Abstrak yang sudah diterima tidak bisa diubah.");
    assert.equal(U.PESAN.abstrakTidakAda, "Abstrak tidak ditemukan.");
    assert.equal(U.PESAN.pesertaTidakAda, "Peserta tidak ditemukan.");
    assert.equal(U.PESAN.bukanPeserta, "Hanya peserta program ini yang bisa mengirim abstrak.");
    assert.equal(U.PESAN.bukanPeninjau, "Hanya fasilitator kelas ini yang bisa meninjau abstrak.");
    assert.equal(U.PESAN.sudahHadirTinjau, "Peserta ini sudah hadir di pertemuan ini, jadi abstraknya tidak perlu diterima.");
    assert.equal(S.BATAS.abstrakMin, 100);
    assert.equal(S.BATAS.abstrakMaks, 1500);
  });

  test("R12: keadaan program tidak aktif memakai kalimat yang sama dengan absen, kodeAbsen, buka, dan tutup (A-81)", () => {
    assert.equal(U.PESAN.programTidakAktif, "Program ini sudah tidak aktif.");
    assert.equal(U.PESAN.programTidakAktif, PESAN_ABSEN.programTidakAktif);
  });

  test("id abstrak dan id absen berbentuk {pertemuanId}_{uid}", () => {
    assert.equal(U.idAbstrak("A_pu_1", "uid-1"), "A_pu_1_uid-1");
    assert.equal(U.idAbsen("B_lbe_12", "uid-2"), "B_lbe_12_uid-2");
  });

  test("daftar aksi kelolaAbstrak = kirim dan tinjau, keduanya bukan stub lagi", async () => {
    assert.deepEqual(Object.keys(petaAksiKelolaAbstrak).sort(), [...S.AKSI.kelolaAbstrak].sort());
    assert.equal(petaAksiKelolaAbstrak.kirim, kirim);
    assert.equal(petaAksiKelolaAbstrak.tinjau, tinjau);
    for (const pengendali of [kirim, tinjau]) {
      // Masukan tidak sah ditolak sebelum menyentuh Firestore, dengan `invalid-argument` (stub melempar `unimplemented`).
      await assert.rejects(
        pengendali({ auth: { uid: "u1" }, data: {} }),
        (e) => e instanceof HttpsError && e.code === "invalid-argument",
      );
    }
  });

  test("pengendali menolak aksi yang bukan miliknya walau bentuk masukannya sah untuk aksi lain", async () => {
    await assert.rejects(kirim({ auth: { uid: "u1" }, data: dasarTinjau() }), (e) => e instanceof HttpsError && e.code === "invalid-argument");
    await assert.rejects(tinjau({ auth: { uid: "u1" }, data: dasarKirim() }), (e) => e instanceof HttpsError && e.code === "invalid-argument");
    assert.equal(U.galatMasukanKirim(dasarTinjau()), "Aksi tidak dikenal.");
    assert.equal(U.galatMasukanTinjau(dasarKirim()), "Aksi tidak dikenal.");
  });
});

describe("pesertaDiterima", () => {
  const anggota = (ubah = {}) => ({ uid: "u1", programId: "prog-1", peran: "peserta", status: "diterima", kelas: "A", mapel: [], nama: "Siti Aminah", ...ubah });

  test("peserta diterima program ini: kelas dan nama lengkap dikembalikan", () => {
    assert.deepEqual(U.pesertaDiterima(anggota(), "prog-1"), { kelas: "A", nama: "Siti Aminah" });
  });

  test("kelas kosong atau hilang dibaca null; nama bukan teks dibaca kosong", () => {
    assert.deepEqual(U.pesertaDiterima(anggota({ kelas: null }), "prog-1"), { kelas: null, nama: "Siti Aminah" });
    assert.deepEqual(U.pesertaDiterima(anggota({ kelas: "" }), "prog-1"), { kelas: null, nama: "Siti Aminah" });
    assert.deepEqual(U.pesertaDiterima(anggota({ kelas: undefined }), "prog-1"), { kelas: null, nama: "Siti Aminah" });
    assert.deepEqual(U.pesertaDiterima(anggota({ nama: 5 }), "prog-1"), { kelas: "A", nama: "" });
  });

  test("bukan anggota, program lain, bukan peserta, belum diterima: null", () => {
    assert.equal(U.pesertaDiterima(null, "prog-1"), null);
    assert.equal(U.pesertaDiterima(undefined, "prog-1"), null);
    assert.equal(U.pesertaDiterima(anggota({ programId: "prog-2" }), "prog-1"), null);
    assert.equal(U.pesertaDiterima(anggota({ peran: "tentor" }), "prog-1"), null);
    assert.equal(U.pesertaDiterima(anggota({ peran: "fasilitator" }), "prog-1"), null);
    assert.equal(U.pesertaDiterima(anggota({ peran: undefined }), "prog-1"), null);
    assert.equal(U.pesertaDiterima(anggota({ status: "menunggu" }), "prog-1"), null);
    assert.equal(U.pesertaDiterima(anggota({ status: "ditolak" }), "prog-1"), null);
    assert.equal(U.pesertaDiterima(anggota({ status: undefined }), "prog-1"), null);
  });
});

describe("pengaturan poin program", () => {
  test("abstrakHariProgram: bilangan bulat 1..60, selain itu bawaan 14", () => {
    assert.equal(U.abstrakHariProgram({ poin: { abstrakHari: 1 } }), 1);
    assert.equal(U.abstrakHariProgram({ poin: { abstrakHari: 14 } }), 14);
    assert.equal(U.abstrakHariProgram({ poin: { abstrakHari: 60 } }), 60);
    for (const buruk of [0, 61, -1, 7.5, NaN, Infinity, "14", null, undefined, true, [], {}]) {
      assert.equal(U.abstrakHariProgram({ poin: { abstrakHari: buruk } }), S.POIN_BAWAAN.abstrakHari, String(buruk));
    }
    for (const rusak of [undefined, {}, { poin: null }, { poin: "x" }, { poin: 5 }]) {
      assert.equal(U.abstrakHariProgram(rusak), 14, JSON.stringify(rusak));
    }
  });

  test("poinAbstrakProgram: bilangan bulat 0..100 (nol sah), selain itu bawaan 5", () => {
    assert.equal(U.poinAbstrakProgram({ poin: { abstrak: 0 } }), 0);
    assert.equal(U.poinAbstrakProgram({ poin: { abstrak: 7 } }), 7);
    assert.equal(U.poinAbstrakProgram({ poin: { abstrak: 100 } }), 100);
    for (const buruk of [101, -1, 2.5, NaN, Infinity, "5", null, undefined, false]) {
      assert.equal(U.poinAbstrakProgram({ poin: { abstrak: buruk } }), S.POIN_BAWAAN.abstrak, String(buruk));
    }
    for (const rusak of [undefined, {}, { poin: null }, { poin: [] }]) {
      assert.equal(U.poinAbstrakProgram(rusak), 5, JSON.stringify(rusak));
    }
  });
});

describe("galatMasukanKirim", () => {
  test("masukan sah: minimal, dengan tautan, dengan tautan kosong", () => {
    assert.equal(U.galatMasukanKirim(dasarKirim()), null);
    assert.equal(U.galatMasukanKirim(dasarKirim({ tautan: "https://contoh.id/catatan" })), null);
    assert.equal(U.galatMasukanKirim(dasarKirim({ tautan: "" })), null);
  });

  test("panjang teks: 99 terlalu pendek, 100 dan 1500 sah, 1501 terlalu panjang (pesan kontrak)", () => {
    assert.equal(U.galatMasukanKirim(dasarKirim({ teks: "x".repeat(99) })), "Abstrak minimal 100 karakter.");
    assert.equal(U.galatMasukanKirim(dasarKirim({ teks: "x".repeat(100) })), null);
    assert.equal(U.galatMasukanKirim(dasarKirim({ teks: "x".repeat(1500) })), null);
    assert.equal(U.galatMasukanKirim(dasarKirim({ teks: "x".repeat(1501) })), "Abstrak maksimal 1500 karakter.");
    assert.equal(U.galatMasukanKirim(dasarKirim({ teks: "" })), "Abstrak minimal 100 karakter.");
    assert.equal(U.galatMasukanKirim(dasarKirim({ teks: "x".repeat(100_000) })), "Abstrak maksimal 1500 karakter.");
  });

  test("hitung karakter: tepi dipangkas, CRLF dihitung satu, emoji dua unit UTF-16", () => {
    assert.equal(U.galatMasukanKirim(dasarKirim({ teks: `   ${"x".repeat(100)}   \n\n` })), null, "spasi tepi tidak dihitung");
    assert.equal(U.galatMasukanKirim(dasarKirim({ teks: `   ${"x".repeat(99)}   ` })), "Abstrak minimal 100 karakter.");
    assert.equal(U.galatMasukanKirim(dasarKirim({ teks: `${"x".repeat(1500)}\n\n\n` })), null, "baris kosong di ujung tidak dihitung");
    assert.equal(U.galatMasukanKirim(dasarKirim({ teks: `a${"\r\n".repeat(98)}a` })), null, "98 CRLF + 2 huruf = 100");
    assert.equal(U.galatMasukanKirim(dasarKirim({ teks: `a${"\r\n".repeat(97)}a` })), "Abstrak minimal 100 karakter.", "97 CRLF + 2 huruf = 99");
    assert.equal(U.galatMasukanKirim(dasarKirim({ teks: "😀".repeat(50) })), null, "50 emoji = 100 unit");
    assert.equal(U.galatMasukanKirim(dasarKirim({ teks: "😀".repeat(49) })), "Abstrak minimal 100 karakter.", "49 emoji = 98 unit");
    assert.equal(U.galatMasukanKirim(dasarKirim({ teks: "😀".repeat(750) })), null, "750 emoji = 1500 unit");
    assert.equal(U.galatMasukanKirim(dasarKirim({ teks: "😀".repeat(751) })), "Abstrak maksimal 1500 karakter.", "751 emoji = 1502 unit");
  });

  test("tautan tidak sah: http, javascript, data, host angka, tanpa titik, 501 karakter, null, bukan teks", () => {
    for (const buruk of [
      "http://contoh.id/x",
      "javascript:alert(1)",
      "data:text/html,x",
      "https://127.0.0.1/x",
      "https://localhost/x",
      "https://contoh.id:8080/x",
      "https://pengguna@contoh.id/x",
      "https://contoh.id/a b",
      "https://CONTOH.id/x",
      tautanSepanjang(501),
      "contoh.id",
      "   ",
      null,
      5,
      {},
      [],
    ]) {
      assert.equal(U.galatMasukanKirim(dasarKirim({ tautan: buruk })), "Tautan tidak valid.", JSON.stringify(buruk));
    }
    assert.equal(U.galatMasukanKirim(dasarKirim({ tautan: tautanSepanjang(500) })), null, "500 karakter sah");
  });

  test("galat selain teks dan tautan memakai pesan skema; kunci tak dikenal (termasuk `nama`) ditolak", () => {
    assert.match(U.galatMasukanKirim(dasarKirim({ programId: "../x" })), /^masukan\.programId:/);
    assert.match(U.galatMasukanKirim(dasarKirim({ pertemuanId: "A_pu" })), /^masukan\.pertemuanId:/);
    assert.match(U.galatMasukanKirim(dasarKirim({ programId: undefined })), /^masukan\.programId: wajib/);
    assert.match(U.galatMasukanKirim(dasarKirim({ nama: "Siti" })), /^masukan\.nama: kunci tidak dikenal/);
    assert.match(U.galatMasukanKirim(dasarKirim({ uid: "orang-lain" })), /^masukan\.uid: kunci tidak dikenal/);
    assert.match(U.galatMasukanKirim(dasarKirim({ status: "diterima" })), /^masukan\.status: kunci tidak dikenal/);
  });

  test("bukan objek atau tanpa aksi `kirim`: Aksi tidak dikenal.", () => {
    for (const buruk of [null, undefined, [], "kirim", 5, {}, { aksi: "tinjau" }, { ...dasarKirim(), aksi: "constructor" }]) {
      assert.equal(U.galatMasukanKirim(buruk), "Aksi tidak dikenal.", JSON.stringify(buruk));
    }
  });

  test("teks bukan string (hilang, angka, null, larik) memakai galat skema, bukan pesan panjang", () => {
    for (const buruk of [undefined, 5, null, [], {}, true]) {
      assert.match(U.galatMasukanKirim(dasarKirim({ teks: buruk })), /^masukan\.teks:/, JSON.stringify(buruk));
    }
  });

  test("urutan galat: id lebih dulu dari teks, teks lebih dulu dari tautan, tautan lebih dulu dari kunci tak dikenal", () => {
    assert.match(U.galatMasukanKirim(dasarKirim({ programId: "../x", teks: "x" })), /^masukan\.programId:/);
    assert.match(U.galatMasukanKirim(dasarKirim({ pertemuanId: "x", teks: "x", tautan: "http://x" })), /^masukan\.pertemuanId:/);
    assert.equal(U.galatMasukanKirim(dasarKirim({ teks: "x", tautan: "http://x" })), "Abstrak minimal 100 karakter.");
    assert.equal(U.galatMasukanKirim(dasarKirim({ tautan: "http://x", nama: "Siti" })), "Tautan tidak valid.");
  });
});

describe("galatMasukanTinjau", () => {
  test("masukan sah: diterima atau ditolak, dengan atau tanpa catatan", () => {
    assert.equal(U.galatMasukanTinjau(dasarTinjau()), null);
    assert.equal(U.galatMasukanTinjau(dasarTinjau({ status: "ditolak" })), null);
    assert.equal(U.galatMasukanTinjau(dasarTinjau({ status: "ditolak", catatan: "Terlalu singkat." })), null);
    assert.equal(U.galatMasukanTinjau(dasarTinjau({ catatan: "" })), null);
    assert.equal(U.galatMasukanTinjau(dasarTinjau({ catatan: "c".repeat(1000) })), null);
  });

  test("status `diajukan`, tak dikenal, atau bukan teks ditolak (A-58)", () => {
    for (const buruk of ["diajukan", "DITERIMA", "", "selesai", null, undefined, 1, true]) {
      assert.match(U.galatMasukanTinjau(dasarTinjau({ status: buruk })), /^masukan\.status:/, JSON.stringify(buruk));
    }
  });

  test("catatan lebih dari 1000, null, atau bukan teks ditolak", () => {
    assert.match(U.galatMasukanTinjau(dasarTinjau({ catatan: "c".repeat(1001) })), /^masukan\.catatan:/);
    for (const buruk of [null, 5, [], {}]) assert.match(U.galatMasukanTinjau(dasarTinjau({ catatan: buruk })), /^masukan\.catatan:/, JSON.stringify(buruk));
  });

  test("id tidak sah, uid hilang, dan kunci tak dikenal ditolak", () => {
    assert.match(U.galatMasukanTinjau(dasarTinjau({ uid: undefined })), /^masukan\.uid: wajib/);
    assert.match(U.galatMasukanTinjau(dasarTinjau({ uid: "../x" })), /^masukan\.uid:/);
    assert.match(U.galatMasukanTinjau(dasarTinjau({ uid: "" })), /^masukan\.uid:/);
    assert.match(U.galatMasukanTinjau(dasarTinjau({ programId: "a/b" })), /^masukan\.programId:/);
    assert.match(U.galatMasukanTinjau(dasarTinjau({ pertemuanId: "x" })), /^masukan\.pertemuanId:/);
    assert.match(U.galatMasukanTinjau(dasarTinjau({ poin: 99 })), /^masukan\.poin: kunci tidak dikenal/);
  });

  test("bukan objek atau tanpa aksi `tinjau`: Aksi tidak dikenal.", () => {
    for (const buruk of [null, undefined, [], 5, {}, { aksi: "kirim" }]) {
      assert.equal(U.galatMasukanTinjau(buruk), "Aksi tidak dikenal.", JSON.stringify(buruk));
    }
  });
});

describe("periksaSyaratKirim", () => {
  const SELESAI = SEKARANG - 2 * 60 * MENIT; // selesai dua jam lalu
  const dasar = (ubah = {}) => ({
    kelasPeserta: "A",
    kelasPertemuan: "A",
    selesaiMs: SELESAI,
    linkRekaman: "https://youtu.be/abc123",
    sudahAbsen: false,
    abstrakHari: 14,
    sekarangMs: SEKARANG,
    ...ubah,
  });
  const pelanggaran = (ubah) => U.periksaSyaratKirim(dasar(ubah));

  test("semua syarat terpenuhi: tidak ada pelanggaran", () => {
    assert.equal(pelanggaran(), null);
  });

  test("kelas: kelas lain, peserta tanpa kelas, atau pertemuan tanpa kelas ditolak (permission-denied)", () => {
    const hasil = { kode: "permission-denied", pesan: "Abstrak hanya untuk pertemuan kelasmu." };
    assert.deepEqual(pelanggaran({ kelasPertemuan: "B" }), hasil);
    assert.deepEqual(pelanggaran({ kelasPeserta: null }), hasil);
    assert.deepEqual(pelanggaran({ kelasPertemuan: null }), hasil);
    assert.deepEqual(pelanggaran({ kelasPeserta: null, kelasPertemuan: null }), hasil, "null dan null bukan kelas yang sama");
    assert.deepEqual(pelanggaran({ kelasPeserta: "a" }), hasil, "kelas membedakan huruf besar dan kecil");
  });

  test("selesai: belum dijadwalkan, atau sekarang sebelum selesai; tepat saat selesai sah", () => {
    const hasil = { kode: "failed-precondition", pesan: "Pertemuan ini belum selesai." };
    assert.deepEqual(pelanggaran({ selesaiMs: null }), hasil);
    assert.deepEqual(pelanggaran({ selesaiMs: SEKARANG + 1 }), hasil);
    assert.deepEqual(pelanggaran({ selesaiMs: SEKARANG + 10 * MENIT }), hasil);
    assert.equal(pelanggaran({ selesaiMs: SEKARANG }), null, "sekarang == selesai: sudah selesai (>=)");
    assert.equal(pelanggaran({ selesaiMs: SEKARANG - 1 }), null);
  });

  test("rekaman: kosong, spasi saja, atau bukan teks berarti belum tersedia", () => {
    const hasil = { kode: "failed-precondition", pesan: "Rekaman belum tersedia." };
    for (const kosong of ["", "   ", "\n", undefined, null, 5, {}]) assert.deepEqual(pelanggaran({ linkRekaman: kosong }), hasil, JSON.stringify(kosong));
    assert.equal(pelanggaran({ linkRekaman: "https://drive.google.com/file/d/x" }), null);
  });

  test("absen: peserta yang sudah hadir tidak boleh mengirim abstrak", () => {
    assert.deepEqual(pelanggaran({ sudahAbsen: true }), { kode: "failed-precondition", pesan: "Kamu sudah hadir di pertemuan ini." });
  });

  test("batas hari: tepat selesai + abstrakHari hari sah, satu milidetik lewat ditolak", () => {
    const hasil = { kode: "failed-precondition", pesan: "Batas waktu mengirim abstrak sudah lewat." };
    for (const hari of [1, 7, 14, 60]) {
      const selesai = SEKARANG - hari * HARI;
      assert.equal(pelanggaran({ selesaiMs: selesai, abstrakHari: hari }), null, `${hari} hari: tepat di batas`);
      assert.equal(pelanggaran({ selesaiMs: selesai + 1, abstrakHari: hari }), null, `${hari} hari: sebelum batas`);
      assert.deepEqual(pelanggaran({ selesaiMs: selesai - 1, abstrakHari: hari }), hasil, `${hari} hari: lewat 1 ms`);
      assert.deepEqual(pelanggaran({ selesaiMs: selesai - 5 * MENIT, abstrakHari: hari }), hasil, `${hari} hari: lewat 5 menit`);
    }
    assert.equal(pelanggaran({ selesaiMs: SEKARANG - 14 * HARI + 5 * MENIT, abstrakHari: 14 }), null, "5 menit di dalam");
  });

  test("urutan pemeriksaan: kelas, selesai, rekaman, absen, batas hari", () => {
    const semua = { kelasPertemuan: "B", selesaiMs: null, linkRekaman: "", sudahAbsen: true };
    assert.equal(pelanggaran(semua).pesan, "Abstrak hanya untuk pertemuan kelasmu.");
    assert.equal(pelanggaran({ ...semua, kelasPertemuan: "A" }).pesan, "Pertemuan ini belum selesai.");
    assert.equal(pelanggaran({ ...semua, kelasPertemuan: "A", selesaiMs: SELESAI }).pesan, "Rekaman belum tersedia.");
    assert.equal(pelanggaran({ ...semua, kelasPertemuan: "A", selesaiMs: SELESAI, linkRekaman: "https://youtu.be/a" }).pesan, "Kamu sudah hadir di pertemuan ini.");
    const lewat = { ...semua, kelasPertemuan: "A", selesaiMs: SEKARANG - 30 * HARI, linkRekaman: "https://youtu.be/a" };
    assert.equal(pelanggaran(lewat).pesan, "Kamu sudah hadir di pertemuan ini.", "absen didahulukan atas batas hari");
    assert.equal(pelanggaran({ ...lewat, sudahAbsen: false }).pesan, "Batas waktu mengirim abstrak sudah lewat.");
  });

  test("tidak mengubah masukan", () => {
    const m = Object.freeze(dasar());
    assert.equal(U.periksaSyaratKirim(m), null);
  });
});

describe("periksaBolehUbah", () => {
  test("hanya status `diterima` yang terkunci", () => {
    assert.deepEqual(U.periksaBolehUbah("diterima"), { kode: "failed-precondition", pesan: "Abstrak yang sudah diterima tidak bisa diubah." });
    for (const ok of ["diajukan", "ditolak", undefined, null, "", "lain"]) assert.equal(U.periksaBolehUbah(ok), null, String(ok));
  });
});

describe("periksaBolehTerima (A-80: tinjau menolak menerima abstrak peserta yang sudah hadir di pertemuan itu)", () => {
  const SUDAH_HADIR = { kode: "failed-precondition", pesan: "Peserta ini sudah hadir di pertemuan ini, jadi abstraknya tidak perlu diterima." };

  test("penerimaan BARU (diajukan atau ditolak menjadi diterima) pada peserta yang sudah hadir ditolak dengan pesan kontrak", () => {
    for (const statusLama of ["diajukan", "ditolak"]) {
      assert.deepEqual(U.periksaBolehTerima({ statusBaru: "diterima", statusLama, sudahHadir: true }), SUDAH_HADIR, statusLama);
    }
  });

  test("status lama yang hilang atau tidak dikenal dihitung penerimaan baru (keputusan hati-hati: tidak memberi poin)", () => {
    for (const statusLama of [undefined, null, "", "lain", 5]) {
      assert.deepEqual(U.periksaBolehTerima({ statusBaru: "diterima", statusLama, sudahHadir: true }), SUDAH_HADIR, String(statusLama));
    }
  });

  test("belum hadir: boleh diterima dari status apa pun", () => {
    for (const statusLama of ["diajukan", "ditolak", "diterima", undefined]) {
      assert.equal(U.periksaBolehTerima({ statusBaru: "diterima", statusLama, sudahHadir: false }), null, String(statusLama));
    }
  });

  test("diterima ke diterima tetap idempoten walau sudah hadir (data lama yang memuat absen dan abstrak diterima)", () => {
    assert.equal(U.periksaBolehTerima({ statusBaru: "diterima", statusLama: "diterima", sudahHadir: true }), null);
  });

  test("ditolak selalu boleh, juga bagi yang sudah hadir (mengembalikan poin)", () => {
    for (const statusLama of ["diajukan", "ditolak", "diterima"]) {
      for (const sudahHadir of [true, false]) assert.equal(U.periksaBolehTerima({ statusBaru: "ditolak", statusLama, sudahHadir }), null, `${statusLama} ${sudahHadir}`);
    }
  });

  test("tidak mengubah masukan dan galatnya termasuk kode yang dilempar pengendali", () => {
    const m = Object.freeze({ statusBaru: "diterima", statusLama: "diajukan", sudahHadir: true });
    const g = U.periksaBolehTerima(m);
    assert.equal(g.kode, "failed-precondition");
    assert.equal(g.pesan, U.PESAN.sudahHadirTinjau);
  });
});

describe("urutan pemeriksaan kirim dan tinjau: pemanggil lebih dulu dari program (R0, A-90)", () => {
  // Penjaga kerangka: orang luar tidak boleh mendapat jawaban yang berbeda menurut keberadaan, jenis, atau status program.
  const sumber = (jalur) =>
    readFileSync(new URL(`../../src/bimbel/abstrak/${jalur}.ts`, import.meta.url), "utf8").replace(/\/\*[\s\S]*?\*\//g, "").replace(/^\s*\/\/.*$/gm, "");

  test("kirim: peserta diterima diperiksa sebelum program dicari, jenisnya diperiksa, atau statusnya diperiksa", () => {
    const src = sumber("kirim");
    const iPemanggil = src.indexOf("PESAN.bukanPeserta");
    for (const nanti of ['"Program tidak ditemukan."', "wajibBimbel(program)", "PESAN.programTidakAktif"]) {
      const i = src.indexOf(nanti);
      assert.ok(i >= 0, `${nanti} ada`);
      assert.ok(iPemanggil >= 0 && iPemanggil < i, `bukanPeserta harus sebelum ${nanti}`);
    }
  });

  test("tinjau: hak peninjau diperiksa sebelum program dicari, jenisnya diperiksa, atau statusnya diperiksa", () => {
    const src = sumber("tinjau");
    const iPemanggil = src.indexOf("PESAN.bukanPeninjau");
    for (const nanti of ['"Program tidak ditemukan."', "wajibBimbel(program)", "PESAN.programTidakAktif", "PESAN.abstrakTidakAda", "PESAN.pesertaTidakAda"]) {
      const i = src.indexOf(nanti);
      assert.ok(i >= 0, `${nanti} ada`);
      assert.ok(iPemanggil >= 0 && iPemanggil < i, `bukanPeninjau harus sebelum ${nanti}`);
    }
  });
});

describe("dokumen abstrak", () => {
  const ID = "A_pu_1_uid-peserta-1";
  const bentuk = (dokumen, id = ID) => S.periksaBentukDokumen("abstrak", dokumen, id);

  test("dokumen baru: sah menurut skema, tanpa nama, diajukan, poin 0, tautan kosong bawaan", () => {
    const d = U.dokumenAbstrakBaru({ uid: "uid-peserta-1", pertemuanId: "A_pu_1", teks: TEKS_SAH, dibuat: 1_700_000_000_000 });
    assert.deepEqual(bentuk(d), []);
    assert.deepEqual(Object.keys(d).sort(), ["catatan", "dibuat", "ditinjauOlehUid", "ditinjauPada", "pertemuanId", "poin", "status", "tautan", "teks", "uid"]);
    assert.equal(d.status, "diajukan");
    assert.equal(d.poin, 0);
    assert.equal(d.catatan, "");
    assert.equal(d.tautan, "");
    assert.equal(d.ditinjauOlehUid, null);
    assert.equal(d.ditinjauPada, null);
    assert.equal(d.nama, undefined, "abstrak tidak menyimpan nama (invarian 12)");
  });

  test("dokumen baru memakai tautan yang diberikan dan meneruskan nilai `dibuat` apa adanya", () => {
    const tanda = { penanda: "waktu server" };
    const d = U.dokumenAbstrakBaru({ uid: "uid-peserta-1", pertemuanId: "A_pu_1", teks: TEKS_SAH, tautan: "https://contoh.id/catatan", dibuat: tanda });
    assert.equal(d.tautan, "https://contoh.id/catatan");
    assert.equal(d.dibuat, tanda);
    assert.deepEqual(bentuk({ ...d, dibuat: 1 }), []);
  });

  test("teks disimpan ternormalisasi: CRLF jadi LF dan tepi dipangkas; ukuran terbatas walau masukan penuh spasi", () => {
    const mentah = `   \r\n${TEKS_SAH}\r\nbaris dua\r\n   ${" ".repeat(50_000)}`;
    const d = U.dokumenAbstrakBaru({ uid: "u", pertemuanId: "A_pu_1", teks: mentah, dibuat: 1 });
    assert.equal(d.teks, `${TEKS_SAH}\nbaris dua`);
    assert.ok(d.teks.length <= S.BATAS.abstrakMaks);
    assert.deepEqual(bentuk({ ...d, uid: "u" }, "A_pu_1_u"), []);
    assert.equal(U.ubahanKirimUlang({ teks: mentah }).teks, `${TEKS_SAH}\nbaris dua`);
  });

  test("kirim ulang: teks dan tautan diganti, tautan yang tidak dikirim dikosongkan, jejak tinjauan dibersihkan", () => {
    const awal = {
      uid: "uid-peserta-1",
      pertemuanId: "A_pu_1",
      teks: "lama ".repeat(30),
      tautan: "https://contoh.id/lama",
      status: "ditolak",
      catatan: "Terlalu singkat.",
      poin: 0,
      dibuat: 1,
      ditinjauOlehUid: "uid-fasil-1",
      ditinjauPada: 2,
    };
    const baru = { ...awal, ...U.ubahanKirimUlang({ teks: TEKS_SAH }) };
    assert.deepEqual(bentuk(baru), []);
    assert.equal(baru.status, "diajukan");
    assert.equal(baru.teks, TEKS_SAH);
    assert.equal(baru.tautan, "");
    assert.equal(baru.catatan, "");
    assert.equal(baru.poin, 0);
    assert.equal(baru.ditinjauOlehUid, null);
    assert.equal(baru.ditinjauPada, null);
    assert.equal(baru.dibuat, 1, "`dibuat` tidak ikut berubah");
    assert.equal(baru.uid, awal.uid);
    assert.deepEqual(Object.keys(U.ubahanKirimUlang({ teks: TEKS_SAH })).sort(), ["catatan", "ditinjauOlehUid", "ditinjauPada", "poin", "status", "tautan", "teks"]);
    assert.equal(U.ubahanKirimUlang({ teks: TEKS_SAH, tautan: "https://contoh.id/baru" }).tautan, "https://contoh.id/baru");
  });
});

describe("rencanaTinjau", () => {
  const rencana = (status, poin, baru, poinProgram = 5) => U.rencanaTinjau({ status, poin }, baru, poinProgram);

  test("diajukan -> diterima memberi poin program; sumbangan lama 0", () => {
    assert.deepEqual(rencana("diajukan", 0, "diterima"), { status: "diterima", poin: 5, poinLama: 0 });
    assert.deepEqual(rencana("diajukan", 0, "diterima", 8), { status: "diterima", poin: 8, poinLama: 0 });
  });

  test("ditolak -> diterima memberi poin program", () => {
    assert.deepEqual(rencana("ditolak", 0, "diterima"), { status: "diterima", poin: 5, poinLama: 0 });
  });

  test("diterima -> diterima idempoten: poin tersimpan dipertahankan, juga bila pengaturan poin berubah", () => {
    assert.deepEqual(rencana("diterima", 5, "diterima"), { status: "diterima", poin: 5, poinLama: 5 });
    assert.deepEqual(rencana("diterima", 5, "diterima", 9), { status: "diterima", poin: 5, poinLama: 5 }, "pengaturan naik: tidak dihitung ulang");
    assert.deepEqual(rencana("diterima", 5, "diterima", 0), { status: "diterima", poin: 5, poinLama: 5 }, "pengaturan nol: tidak dihitung ulang");
    assert.deepEqual(rencana("diterima", 0, "diterima", 5), { status: "diterima", poin: 0, poinLama: 0 }, "diterima saat poin program 0 tetap 0");
  });

  test("diterima -> ditolak mengembalikan poin tersimpan (poin menjadi 0)", () => {
    assert.deepEqual(rencana("diterima", 5, "ditolak"), { status: "ditolak", poin: 0, poinLama: 5 });
    assert.deepEqual(rencana("diterima", 7, "ditolak", 5), { status: "ditolak", poin: 0, poinLama: 7 }, "yang dikembalikan poin tersimpan, bukan pengaturan sekarang");
    assert.deepEqual(rencana("diterima", 0, "ditolak"), { status: "ditolak", poin: 0, poinLama: 0 });
  });

  test("diajukan atau ditolak -> ditolak: tidak ada sumbangan untuk dikembalikan, walau dokumen menyimpan poin sisa", () => {
    assert.deepEqual(rencana("diajukan", 0, "ditolak"), { status: "ditolak", poin: 0, poinLama: 0 });
    assert.deepEqual(rencana("ditolak", 0, "ditolak"), { status: "ditolak", poin: 0, poinLama: 0 });
    assert.deepEqual(rencana("ditolak", 5, "ditolak"), { status: "ditolak", poin: 0, poinLama: 0 }, "hanya `diterima` yang menyumbang (seperti sumberDariDokumen)");
    assert.deepEqual(rencana("diajukan", 5, "diterima"), { status: "diterima", poin: 5, poinLama: 0 });
  });

  test("status lama tak dikenal atau hilang dibaca bukan diterima", () => {
    assert.deepEqual(rencana(undefined, undefined, "diterima"), { status: "diterima", poin: 5, poinLama: 0 });
    assert.deepEqual(rencana("lain", 3, "ditolak"), { status: "ditolak", poin: 0, poinLama: 0 });
  });

  test("poin tersimpan rusak pada abstrak `diterima`: sumbangan lama tidak diketahui (null), diterima diperbaiki ke poin program", () => {
    for (const rusak of [undefined, null, -1, 2.5, NaN, "5", 101]) {
      assert.deepEqual(rencana("diterima", rusak, "diterima"), { status: "diterima", poin: 5, poinLama: null }, String(rusak));
      assert.deepEqual(rencana("diterima", rusak, "ditolak"), { status: "ditolak", poin: 0, poinLama: null }, String(rusak));
    }
  });

  test("ubahanTinjau: catatan kosong bila tidak dikirim, jejak peninjau terisi, nilai waktu diteruskan", () => {
    const tanda = { penanda: "waktu server" };
    const r = rencana("diajukan", 0, "diterima");
    assert.deepEqual(U.ubahanTinjau({ rencana: r, peninjauUid: "uid-fasil-1", ditinjauPada: tanda }), {
      status: "diterima",
      poin: 5,
      catatan: "",
      ditinjauOlehUid: "uid-fasil-1",
      ditinjauPada: tanda,
    });
    const u = U.ubahanTinjau({ rencana: rencana("diajukan", 0, "ditolak"), catatan: "Terlalu singkat.", peninjauUid: "uid-admin-1", ditinjauPada: 9 });
    assert.deepEqual(u, { status: "ditolak", poin: 0, catatan: "Terlalu singkat.", ditinjauOlehUid: "uid-admin-1", ditinjauPada: 9 });
  });

  test("dokumen hasil tinjau tetap sah menurut skema", () => {
    const awal = {
      uid: "uid-peserta-1",
      pertemuanId: "A_pu_1",
      teks: TEKS_SAH,
      tautan: "",
      status: "diajukan",
      catatan: "",
      poin: 0,
      dibuat: 1,
      ditinjauOlehUid: null,
      ditinjauPada: null,
    };
    for (const status of ["diterima", "ditolak"]) {
      const r = rencana("diajukan", 0, status);
      const baru = { ...awal, ...U.ubahanTinjau({ rencana: r, catatan: "ok", peninjauUid: "uid-fasil-1", ditinjauPada: 5 }) };
      assert.deepEqual(S.periksaBentukDokumen("abstrak", baru, "A_pu_1_uid-peserta-1"), [], status);
    }
  });
});

describe("skorDariDokumen", () => {
  const skor = (ubah = {}) => ({ uid: "u", nama: "Siti A.", kelas: "A", hadir: 1, lintas: 0, bonus: 2, abstrak: 5, hadiah: 0, koreksi: -3, poin: 14, diperbarui: 1, ...ubah });

  test("skor utuh dibaca menjadi enam angka", () => {
    assert.deepEqual(U.skorDariDokumen(skor()), { hadir: 1, lintas: 0, bonus: 2, abstrak: 5, hadiah: 0, koreksi: -3, poin: 14 });
  });

  test("koreksi dan poin boleh negatif (A-30, A-61)", () => {
    assert.deepEqual(U.skorDariDokumen(skor({ koreksi: -20, poin: -5 })), { hadir: 1, lintas: 0, bonus: 2, abstrak: 5, hadiah: 0, koreksi: -20, poin: -5 });
  });

  test("tidak ada, atau kolom hilang, bukan bilangan bulat aman, atau negatif pada kolom tak negatif: null", () => {
    assert.equal(U.skorDariDokumen(null), null);
    assert.equal(U.skorDariDokumen(undefined), null);
    assert.equal(U.skorDariDokumen({}), null);
    for (const kolom of ["hadir", "lintas", "bonus", "abstrak", "koreksi", "poin"]) {
      assert.equal(U.skorDariDokumen(skor({ [kolom]: undefined })), null, `${kolom} hilang`);
      assert.equal(U.skorDariDokumen(skor({ [kolom]: "1" })), null, `${kolom} teks`);
      assert.equal(U.skorDariDokumen(skor({ [kolom]: 1.5 })), null, `${kolom} pecahan`);
      assert.equal(U.skorDariDokumen(skor({ [kolom]: NaN })), null, `${kolom} NaN`);
      assert.equal(U.skorDariDokumen(skor({ [kolom]: 2 ** 60 })), null, `${kolom} di luar bilangan bulat aman`);
    }
    for (const kolom of ["hadir", "lintas", "bonus", "abstrak"]) assert.equal(U.skorDariDokumen(skor({ [kolom]: -1 })), null, `${kolom} negatif`);
  });
});

describe("skorBertahapSetelahTinjau", () => {
  const skor = (ubah = {}) => ({ uid: "u", nama: "Siti A.", kelas: "A", hadir: 2, lintas: 1, bonus: 3, abstrak: 0, hadiah: 0, koreksi: 4, poin: 27, diperbarui: 1, ...ubah });
  const r = (status, poin, baru, poinProgram = 5) => U.rencanaTinjau({ status, poin }, baru, poinProgram);

  test("diterima menambah poin abstrak ke skor.abstrak dan skor.poin; kolom lain tidak berubah", () => {
    assert.deepEqual(U.skorBertahapSetelahTinjau(skor(), r("diajukan", 0, "diterima")), { hadir: 2, lintas: 1, bonus: 3, abstrak: 5, hadiah: 0, koreksi: 4, poin: 32 });
  });

  test("ditolak setelah diterima mengembalikan tepat poin yang tersimpan", () => {
    const akhir = skor({ abstrak: 5, poin: 32 });
    assert.deepEqual(U.skorBertahapSetelahTinjau(akhir, r("diterima", 5, "ditolak")), { hadir: 2, lintas: 1, bonus: 3, abstrak: 0, hadiah: 0, koreksi: 4, poin: 27 });
  });

  test("diterima -> diterima: skor tidak berubah", () => {
    const akhir = skor({ abstrak: 5, poin: 32 });
    assert.deepEqual(U.skorBertahapSetelahTinjau(akhir, r("diterima", 5, "diterima", 9)), { hadir: 2, lintas: 1, bonus: 3, abstrak: 5, hadiah: 0, koreksi: 4, poin: 32 });
  });

  test("skor tidak ada, rusak, atau sumbangan lama tidak diketahui: null (bangun ulang)", () => {
    assert.equal(U.skorBertahapSetelahTinjau(null, r("diajukan", 0, "diterima")), null);
    assert.equal(U.skorBertahapSetelahTinjau(undefined, r("diajukan", 0, "diterima")), null);
    assert.equal(U.skorBertahapSetelahTinjau(skor({ poin: "x" }), r("diajukan", 0, "diterima")), null);
    assert.equal(U.skorBertahapSetelahTinjau(skor(), r("diterima", undefined, "ditolak")), null);
  });

  test("hitungan tidak konsisten (RangeError, A-61): skor.abstrak lebih kecil dari poin yang dikembalikan, null (bangun ulang)", () => {
    // skor.abstrak 0 padahal abstrak ini tercatat diterima 5: mengembalikannya membuat skor.abstrak -5.
    assert.equal(U.skorBertahapSetelahTinjau(skor({ abstrak: 0, poin: 27 }), r("diterima", 5, "ditolak")), null);
    assert.equal(U.skorBertahapSetelahTinjau(skor({ abstrak: 3, poin: 30 }), r("diterima", 5, "ditolak")), null);
  });

  test("tidak mengubah dokumen masukan", () => {
    const awal = Object.freeze(skor());
    U.skorBertahapSetelahTinjau(awal, r("diajukan", 0, "diterima"));
    assert.equal(awal.abstrak, 0);
    assert.equal(awal.poin, 27);
  });
});

describe("susunSkorSetelahTinjau", () => {
  const program = (ubah = {}) => ({ poin: { hadir: 10, lintasKelas: 0, abstrak: 5 }, tampilNama: "singkat", ...ubah });
  const absen = (pertemuanId, o = {}) => ({ uid: "u", pertemuanId, lintasKelas: false, poinDasar: 10, poinBonus: 0, ...o });
  const dokAbstrak = (id, status, poin) => ({ id, data: { uid: "u", pertemuanId: id.replace("_u", ""), status, poin } });
  const dasar = (ubah = {}) => ({
    uid: "u",
    nama: "Siti Aminah",
    kelas: "A",
    program: program(),
    mentah: { absen: [], koreksi: [], abstrak: [dokAbstrak("A_pu_1_u", "diajukan", 0)] },
    idAbstrak: "A_pu_1_u",
    rencana: U.rencanaTinjau({ status: "diajukan", poin: 0 }, "diterima", 5),
    skorLama: null,
    ...ubah,
  });
  const tulis = (hasil) => {
    assert.equal(hasil.aksi, "tulis");
    return hasil.dokumen;
  };

  test("skor belum ada, tanpa sumber lain: dibuat dari abstrak yang baru diterima, nama tampil singkat", () => {
    assert.deepEqual(tulis(U.susunSkorSetelahTinjau(dasar())), {
      uid: "u",
      nama: "Siti A.",
      kelas: "A",
      hadir: 0,
      lintas: 0,
      bonus: 0,
      abstrak: 5,
      hadiah: 0,
      koreksi: 0,
      poin: 5,
    });
  });

  test("hadiah di sumber ikut dihitung saat skor dibangun ulang", () => {
    const d = dasar();
    const hasil = tulis(U.susunSkorSetelahTinjau({ ...d, mentah: { ...d.mentah, hadiah: [{ uid: "u", poin: 50 }, { uid: "u", poin: 20 }] } }));
    assert.equal(hasil.hadiah, 70);
    assert.equal(hasil.poin, 75);
  });

  test("nama tampil mengikuti program.tampilNama", () => {
    assert.equal(tulis(U.susunSkorSetelahTinjau(dasar({ program: program({ tampilNama: "lengkap" }) }))).nama, "Siti Aminah");
    assert.equal(tulis(U.susunSkorSetelahTinjau(dasar({ program: program({ tampilNama: "aneh" }) }))).nama, "Siti A.", "mode tak dikenal dibaca singkat");
    assert.equal(tulis(U.susunSkorSetelahTinjau(dasar({ program: undefined }))).nama, "Siti A.");
  });

  test("dengan absen dan koreksi dari sumber lain: poin = Σ(dasar+bonus) + abstrak + koreksi", () => {
    const mentah = {
      absen: [absen("A_pu_2", { poinBonus: 3 }), absen("A_ppu_2", { lintasKelas: true, poinDasar: 12 })],
      koreksi: [{ delta: -4 }, { delta: 10 }],
      abstrak: [dokAbstrak("A_pu_1_u", "diajukan", 0), dokAbstrak("A_pu_3_u", "diterima", 5)],
    };
    const d = tulis(U.susunSkorSetelahTinjau(dasar({ mentah })));
    assert.deepEqual(d, { uid: "u", nama: "Siti A.", kelas: "A", hadir: 2, lintas: 1, bonus: 3, abstrak: 10, hadiah: 0, koreksi: 6, poin: 10 + 3 + 12 + 10 + 6 });
    assert.deepEqual(
      { hadir: d.hadir, lintas: d.lintas, bonus: d.bonus, abstrak: d.abstrak, hadiah: 0, koreksi: d.koreksi, poin: d.poin },
      P.bangunSkor({ absen: [{ poinDasar: 10, poinBonus: 3, lintas: false }, { poinDasar: 12, poinBonus: 0, lintas: true }], koreksi: [-4, 10], abstrakDiterima: [5, 5] }),
    );
  });

  test("abstrak yang ditinjau memakai keadaan BARU, bukan keadaan di dokumen yang terbaca", () => {
    // Dokumen terbaca masih `diterima` poin 5; tinjau menolaknya, jadi sumbangannya hilang.
    const mentah = { absen: [absen("A_pu_2")], koreksi: [], abstrak: [dokAbstrak("A_pu_1_u", "diterima", 5)] };
    const rencana = U.rencanaTinjau({ status: "diterima", poin: 5 }, "ditolak", 5);
    const d = tulis(U.susunSkorSetelahTinjau(dasar({ mentah, rencana })));
    assert.equal(d.abstrak, 0);
    assert.equal(d.poin, 10);
    // Dokumen terbaca masih `ditolak`; tinjau menerimanya.
    const mentah2 = { absen: [], koreksi: [], abstrak: [dokAbstrak("A_pu_1_u", "ditolak", 0)] };
    assert.equal(tulis(U.susunSkorSetelahTinjau(dasar({ mentah: mentah2 }))).abstrak, 5);
  });

  test("abstrak lain yang `diterima` memakai poin tersimpan di dokumennya, bukan poin program sekarang", () => {
    const mentah = { absen: [], koreksi: [], abstrak: [dokAbstrak("A_pu_1_u", "diajukan", 0), dokAbstrak("A_pu_2_u", "diterima", 3)] };
    const d = tulis(U.susunSkorSetelahTinjau(dasar({ mentah, program: program({ poin: { hadir: 10, lintasKelas: 0, abstrak: 50 } }) })));
    assert.equal(d.abstrak, 3 + 5, "poin tersimpan 3 + poin baru dari rencana (5)");
  });

  test("abstrak yang ditinjau tidak ada di hasil query: ditambahkan sebagai keadaan barunya", () => {
    const d = tulis(U.susunSkorSetelahTinjau(dasar({ mentah: { absen: [], koreksi: [], abstrak: [] } })));
    assert.equal(d.abstrak, 5);
  });

  test("ditolak tanpa sumber lain dan skor belum ada: tidak ada skor yang dibuat (seperti sebelum ada abstrak)", () => {
    const rencana = U.rencanaTinjau({ status: "diajukan", poin: 0 }, "ditolak", 5);
    assert.deepEqual(U.susunSkorSetelahTinjau(dasar({ rencana })), { aksi: "lewati", alasan: "kosong" });
  });

  test("ditolak dengan sumber lain dan skor belum ada: skor dibuat dari sumber lain tanpa sumbangan abstrak", () => {
    const rencana = U.rencanaTinjau({ status: "diajukan", poin: 0 }, "ditolak", 5);
    const mentah = { absen: [absen("A_pu_2")], koreksi: [], abstrak: [dokAbstrak("A_pu_1_u", "diajukan", 0)] };
    const d = tulis(U.susunSkorSetelahTinjau(dasar({ rencana, mentah })));
    assert.deepEqual({ hadir: d.hadir, abstrak: d.abstrak, poin: d.poin }, { hadir: 1, abstrak: 0, poin: 10 });
  });

  test("diterima dengan poin program 0: skor dibuat (abstrak diterima adalah sumber) dengan semua angka nol", () => {
    const rencana = U.rencanaTinjau({ status: "diajukan", poin: 0 }, "diterima", 0);
    const d = tulis(U.susunSkorSetelahTinjau(dasar({ rencana })));
    assert.deepEqual({ hadir: d.hadir, abstrak: d.abstrak, poin: d.poin }, { hadir: 0, abstrak: 0, poin: 0 });
  });

  test("skor lama non-uji yang tidak punya sumber lagi ditulis ulang sebagai nol (skor salah dipulihkan)", () => {
    const rencana = U.rencanaTinjau({ status: "diterima", poin: 5 }, "ditolak", 5);
    const mentah = { absen: [], koreksi: [], abstrak: [dokAbstrak("A_pu_1_u", "diterima", 5)] };
    const lama = { uid: "u", nama: "Siti A.", kelas: "A", poin: 99, hadir: 0, lintas: 0, bonus: 0, abstrak: 99, hadiah: 0, koreksi: 0 };
    const d = tulis(U.susunSkorSetelahTinjau(dasar({ rencana, mentah, skorLama: lama })));
    assert.deepEqual({ hadir: d.hadir, abstrak: d.abstrak, poin: d.poin }, { hadir: 0, abstrak: 0, poin: 0 });
  });

  test("skor contoh (`uji: true`) tanpa sumber sama sekali tidak ditimpa", () => {
    const rencana = U.rencanaTinjau({ status: "diajukan", poin: 0 }, "ditolak", 5);
    const lama = { uid: "u", nama: "Rani C.", kelas: null, poin: 120, hadir: 8, lintas: 0, bonus: 0, abstrak: 0, hadiah: 0, koreksi: 0, uji: true };
    assert.deepEqual(U.susunSkorSetelahTinjau(dasar({ rencana, skorLama: lama })), { aksi: "lewati", alasan: "skorUji" });
  });

  test("hasil sah menurut skema skor", () => {
    const d = tulis(U.susunSkorSetelahTinjau(dasar()));
    assert.deepEqual(S.periksaBentukDokumen("skor", { ...d, diperbarui: 1 }, "u"), []);
  });

  test("tidak mengubah sumber masukan", () => {
    const mentah = Object.freeze({
      absen: Object.freeze([Object.freeze(absen("A_pu_2"))]),
      koreksi: Object.freeze([]),
      abstrak: Object.freeze([Object.freeze(dokAbstrak("A_pu_1_u", "diterima", 5))]),
    });
    const rencana = U.rencanaTinjau({ status: "diterima", poin: 5 }, "ditolak", 5);
    U.susunSkorSetelahTinjau(dasar({ mentah, rencana }));
    assert.equal(mentah.abstrak[0].data.status, "diterima");
  });
});

// ---------------------------------------------------------------------------------------------
// Uji acak: perhitungan bertahap dan bangun ulang selalu sama dengan skor yang dibangun dari sumber
// ---------------------------------------------------------------------------------------------

/** Pembangkit acak deterministik (mulberry32) supaya kegagalan bisa diulang. */
function acak(benih) {
  let a = benih >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

describe("uji acak urutan tinjau", () => {
  /** Skor yang seharusnya, dibangun dari model sumber (absen, koreksi, abstrak). */
  const diharapkan = (model) =>
    P.bangunSkor({
      absen: model.absen,
      koreksi: model.koreksi,
      abstrakDiterima: model.abstrak.filter((a) => a.status === "diterima").map((a) => a.poin),
    });

  for (const benih of [1, 2, 3, 42, 2026, 777]) {
    test(`benih ${benih}: 200 tinjau acak (poin program berubah-ubah, skor kadang hilang)`, () => {
      const rnd = acak(benih);
      const pilih = (n) => Math.floor(rnd() * n);
      const model = {
        absen: [
          { poinDasar: 10, poinBonus: 2, lintas: false },
          { poinDasar: 10, poinBonus: 0, lintas: true },
        ],
        koreksi: [-3, 8],
        abstrak: Array.from({ length: 5 }, (_, i) => ({ id: `A_pu_${i + 1}_u`, status: "diajukan", poin: 0 })),
      };
      let skorDoc = { uid: "u", nama: "Siti A.", kelas: "A", ...diharapkan(model) };
      let poinProgram = 5;
      let bertahap = 0;
      let bangunUlang = 0;
      for (let langkah = 0; langkah < 200; langkah++) {
        if (rnd() < 0.25) poinProgram = pilih(11); // pengaturan poin berubah di antara tinjauan
        if (rnd() < 0.1) skorDoc = null; // skor hilang: harus dibangun ulang
        const a = model.abstrak[pilih(model.abstrak.length)];
        const baru = rnd() < 0.55 ? "diterima" : "ditolak";
        const rencana = U.rencanaTinjau({ status: a.status, poin: a.poin }, baru, poinProgram);
        // Sumber seperti terbaca di dalam transaksi: SEBELUM perubahan diterapkan.
        const terbaca = model.abstrak.map((x) => ({ id: x.id, data: { status: x.status, poin: x.poin } }));
        a.status = baru;
        a.poin = rencana.poin;
        const benar = diharapkan(model);

        const hitung = U.skorBertahapSetelahTinjau(skorDoc, rencana);
        if (hitung !== null) {
          bertahap += 1;
          assert.deepEqual(hitung, benar, `langkah ${langkah}: hitungan bertahap`);
          skorDoc = { ...skorDoc, ...hitung };
        } else {
          assert.equal(skorDoc, null, `langkah ${langkah}: bangun ulang hanya bila skor tidak ada`);
          const hasil = U.susunSkorSetelahTinjau({
            uid: "u",
            nama: "Siti Aminah",
            kelas: "A",
            program: { poin: { hadir: 10, lintasKelas: 0, abstrak: poinProgram }, tampilNama: "singkat" },
            mentah: {
              absen: model.absen.map((x) => ({ poinDasar: x.poinDasar, poinBonus: x.poinBonus, lintasKelas: x.lintas })),
              koreksi: model.koreksi.map((delta) => ({ delta })),
              abstrak: terbaca,
            },
            idAbstrak: a.id,
            rencana,
            skorLama: null,
          });
          assert.equal(hasil.aksi, "tulis");
          const { uid, nama, kelas, ...angka } = hasil.dokumen;
          assert.deepEqual(angka, benar, `langkah ${langkah}: bangun ulang`);
          bangunUlang += 1;
          skorDoc = { uid, nama, kelas, ...angka };
        }

        const dasarModel = model.absen.reduce((s, x) => s + x.poinDasar + x.poinBonus, 0);
        const koreksi = model.koreksi.reduce((s, x) => s + x, 0);
        assert.equal(skorDoc.poin, dasarModel + skorDoc.abstrak + koreksi, `langkah ${langkah}: poin = Σ(dasar+bonus) + abstrak + koreksi`);
        assert.ok(skorDoc.abstrak >= 0, `langkah ${langkah}: skor.abstrak tidak negatif`);
        assert.ok(model.abstrak.every((x) => (x.status === "diterima" ? x.poin >= 0 : x.poin === 0)), `langkah ${langkah}: abstrak tidak diterima berpoin 0`);
      }
      assert.ok(bertahap > 0 && bangunUlang > 0, `kedua jalur terpakai (bertahap ${bertahap}, bangun ulang ${bangunUlang})`);
    });
  }

  test("tinjau berulang yang sama (idempoten): skor dan poin tidak berubah setelah pemanggilan pertama", () => {
    const model = { absen: [], koreksi: [], abstrak: [{ id: "A_pu_1_u", status: "diajukan", poin: 0 }] };
    let skorDoc = { uid: "u", nama: "Siti A.", kelas: "A", ...diharapkan(model) };
    const a = model.abstrak[0];
    let poinProgram = 5;
    const terapkan = (baru) => {
      const rencana = U.rencanaTinjau({ status: a.status, poin: a.poin }, baru, poinProgram);
      const hitung = U.skorBertahapSetelahTinjau(skorDoc, rencana);
      assert.notEqual(hitung, null);
      a.status = baru;
      a.poin = rencana.poin;
      skorDoc = { ...skorDoc, ...hitung };
      return rencana.poin;
    };
    assert.equal(terapkan("diterima"), 5);
    poinProgram = 9; // pengaturan berubah di antara dua tinjauan yang sama
    for (let i = 0; i < 5; i++) assert.equal(terapkan("diterima"), 5, "diterima berulang tidak menambah");
    assert.equal(skorDoc.abstrak, 5);
    assert.equal(skorDoc.poin, 5);
    assert.equal(terapkan("ditolak"), 0);
    for (let i = 0; i < 5; i++) assert.equal(terapkan("ditolak"), 0, "ditolak berulang tidak mengurangi lagi");
    assert.equal(skorDoc.abstrak, 0);
    assert.equal(skorDoc.poin, 0);
    assert.equal(terapkan("diterima"), 9, "diterima lagi memakai pengaturan poin sekarang");
    assert.equal(skorDoc.abstrak, 9);
  });
});
