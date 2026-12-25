// Kerangka fungsi bimbel: pembantu akses, pengirim aksi, dan waktuServer. Tanpa emulator.
import assert from "node:assert/strict";
import { test } from "node:test";
import { createRequire } from "node:module";
import { bebasDuplikat, bungkusTransaksi, idDokumen, wajibMasuk, wajibTerverifikasi } from "../../lib/akses.js";
import { kirimAksi, pilihPengendali } from "../../lib/bimbel/kirim.js";
import { petaAksiKelolaProgram, AKSI_PROGRAM } from "../../lib/bimbel/program/aksi.js";
import { petaAksiKelolaPendaftar, AKSI_PENDAFTAR } from "../../lib/bimbel/pendaftar/aksi.js";
import { petaAksiKelolaPresensi, AKSI_PRESENSI } from "../../lib/bimbel/presensi/aksi.js";
import { petaAksiKelolaAbstrak, AKSI_ABSTRAK } from "../../lib/bimbel/abstrak/aksi.js";
import { petaAksiKelolaBankSoal, AKSI_BANKSOAL } from "../../lib/bimbel/banksoal/aksi.js";
import { petaAksiKelolaKabar, AKSI_KABAR } from "../../lib/bimbel/kabar/aksi.js";
import { petaAksiAmbilFoto, AKSI_FOTO } from "../../lib/bimbel/foto/aksi.js";
import * as barrel from "../../lib/bimbel/index.js";
import * as akar from "../../lib/index.js";

// lib/ berformat CommonJS: pakai HttpsError dari require supaya instanceof cocok dengan kelas milik lib.
const { HttpsError } = createRequire(import.meta.url)("firebase-functions/v2/https");

const kodeDan = (kode, pesan) => (e) => {
  assert.ok(e instanceof HttpsError, `bukan HttpsError: ${e}`);
  assert.equal(e.code, kode);
  if (pesan !== undefined) assert.equal(e.message, pesan);
  return true;
};

const reqMasuk = (data, token = { firebase: { sign_in_provider: "google.com" }, email_verified: true }) => ({
  auth: { uid: "uid-contoh", token },
  data,
});

test("idDokumen: menerima id aman", () => {
  for (const v of ["a", "A1", "program-1", "A_pu_1", "x".repeat(128), "uji-p1-3", "0abc"]) {
    assert.equal(idDokumen(v, "programId"), v);
  }
});

test("idDokumen: menolak id berbahaya dengan pesan kontrak", () => {
  const buruk = [".", "..", "__x__", "_a", "-a", "a/b", "/", "", " ", "a b", "a.b", "a\n", "x".repeat(129), "é", "a%2fb"];
  for (const v of buruk) {
    assert.throws(() => idDokumen(v, "programId"), kodeDan("invalid-argument", "Parameter programId tidak valid."), JSON.stringify(v));
  }
  for (const v of [undefined, null, 1, true, {}, [], ["a"], Symbol.iterator]) {
    assert.throws(() => idDokumen(v, "uid"), kodeDan("invalid-argument", "Parameter uid tidak valid."));
  }
});

test("bebasDuplikat: daftar unik lolos, duplikat ditolak", () => {
  assert.doesNotThrow(() => bebasDuplikat([], "uid"));
  assert.doesNotThrow(() => bebasDuplikat([{ uid: "a" }, { uid: "b" }], "uid"));
  assert.doesNotThrow(() => bebasDuplikat(["a", "b"]));
  assert.throws(() => bebasDuplikat([{ uid: "a" }, { uid: "b" }, { uid: "a" }], "uid"), kodeDan("invalid-argument", "Daftar memuat duplikat."));
  assert.throws(() => bebasDuplikat(["a", "a"]), kodeDan("invalid-argument", "Daftar memuat duplikat."));
  // Unsur tanpa kunci dihitung sama, jadi ditolak.
  assert.throws(() => bebasDuplikat([{}, {}], "uid"), kodeDan("invalid-argument", "Daftar memuat duplikat."));
  assert.throws(() => bebasDuplikat([1, 2], "uid"), kodeDan("invalid-argument", "Daftar memuat duplikat."));
  // Id peka huruf besar-kecil, seperti Firestore.
  assert.doesNotThrow(() => bebasDuplikat([{ id: "A" }, { id: "a" }], "id"));
});

test("bungkusTransaksi: hasil dan galat", async () => {
  assert.equal(await bungkusTransaksi(async () => 42), 42);

  await assert.rejects(
    bungkusTransaksi(async () => { throw Object.assign(new Error("10 ABORTED: kontensi"), { code: 10 }); }),
    kodeDan("aborted", "Server sedang sibuk. Coba lagi."),
  );
  await assert.rejects(
    bungkusTransaksi(async () => { throw Object.assign(new Error("aborted"), { code: "aborted" }); }),
    kodeDan("aborted", "Server sedang sibuk. Coba lagi."),
  );
  await assert.rejects(
    bungkusTransaksi(async () => { throw Object.assign(new Error("6 ALREADY_EXISTS"), { code: 6 }); }),
    kodeDan("already-exists"),
  );

  const asli = new HttpsError("permission-denied", "Tidak boleh.");
  await assert.rejects(bungkusTransaksi(async () => { throw asli; }), (e) => e === asli);

  const lain = Object.assign(new Error("lain"), { code: 14 });
  await assert.rejects(bungkusTransaksi(async () => { throw lain; }), (e) => e === lain);
  await assert.rejects(bungkusTransaksi(async () => { throw "teks"; }), (e) => e === "teks");
});

test("wajibMasuk: tanpa auth ditolak, dengan auth mengembalikan uid", () => {
  assert.throws(() => wajibMasuk({ data: {} }), kodeDan("unauthenticated", "Silakan masuk terlebih dahulu."));
  assert.equal(wajibMasuk(reqMasuk({})), "uid-contoh");
});

test("pengirim aksi: aksi tidak dikenal", async () => {
  const peta = { halo: async () => "ok" };
  const tidakDikenal = kodeDan("invalid-argument", "Aksi tidak dikenal.");
  for (const data of [{}, { aksi: "nama-lain" }, { aksi: 1 }, { aksi: null }, { aksi: ["halo"] }, { aksi: "constructor" }, { aksi: "__proto__" }, { aksi: "toString" }, null, undefined, "halo"]) {
    assert.throws(() => kirimAksi(peta, { data }), tidakDikenal, JSON.stringify(data));
  }
  assert.throws(() => pilihPengendali(peta, "hasOwnProperty"), tidakDikenal);
  assert.equal(await kirimAksi(peta, { data: { aksi: "halo" } }), "ok");
});

const semuaPeta = [
  ["kelolaProgram", AKSI_PROGRAM, petaAksiKelolaProgram, ["simpan", "salin", "pratinjauHapus", "buatPertemuan", "aturJadwal", "kesiapan", "isiDataUji", "turunkanRekaman"]],
  ["kelolaPendaftar", AKSI_PENDAFTAR, petaAksiKelolaPendaftar, ["putuskan", "bagiKelas", "hapus", "aturSlot"]],
  [
    "kelolaPresensi",
    AKSI_PRESENSI,
    petaAksiKelolaPresensi,
    [
      "buka",
      "tutup",
      "bonus",
      "manual",
      "hapusHadir",
      "cariPeserta",
      "koreksi",
      "resetCoba",
      "bukaSeminar",
      "tutupSeminar",
      "hadirSeminar",
      "hapusHadirSeminar",
      "kampanyeSimpan",
      "hadiahAtur",
      "kampanyeBatal",
      "geserJadwal",
    ],
  ],
  ["kelolaAbstrak", AKSI_ABSTRAK, petaAksiKelolaAbstrak, ["kirim", "tinjau"]],
  ["kelolaBankSoal", AKSI_BANKSOAL, petaAksiKelolaBankSoal, ["salinKeTryout"]],
  [
    "kelolaKabar",
    AKSI_KABAR,
    petaAksiKelolaKabar,
    [
      "simpan",
      "terbit",
      "tarik",
      "hapus",
      "hasil",
      "ambilBerkasJawaban",
      "penerimaanSimpan",
      "jawab",
      "ambilBerkas",
      "sertifikatCalon",
      "sertifikatSiapkan",
      "sertifikatUbah",
      "sertifikatTautan",
      "sertifikatCabut",
      "sertifikatDaftar",
      "sertifikatTambahan",
      "sertifikatSambung",
      "sertifikatHapus",
      "sertifikatBuka",
    ],
  ],
  ["ambilFoto", AKSI_FOTO, petaAksiAmbilFoto, ["akun", "akunSimpan", "jawaban", "akunAdmin", "laporGagal"]],
];

for (const [nama, daftar, peta, kontrak] of semuaPeta) {
  // Tes unit TIDAK boleh memanggil pengendali nyata: wajibAdmin membaca Firestore sungguhan. Perilaku tiap aksi diuji di
  // tes alur emulator (test/alur-bimbel-*.test.mjs); di sini hanya kecocokan daftar aksi dengan kontrak.
  test(`${nama}: aksi sesuai kontrak dan setiap aksi punya pengendali`, () => {
    assert.deepEqual([...daftar], kontrak);
    assert.deepEqual(Object.keys(peta).sort(), [...kontrak].sort());
    for (const aksi of kontrak) assert.equal(typeof peta[aksi], "function", `${nama}.${aksi}`);
  });
}

test("wajibTerverifikasi: hanya email terverifikasi yang lolos (anonim dan tanpa email_verified ditolak)", () => {
  const ditolak = kodeDan("failed-precondition", "Verifikasi email kamu terlebih dahulu.");
  assert.doesNotThrow(() => wajibTerverifikasi(reqMasuk({})));
  assert.doesNotThrow(() => wajibTerverifikasi(reqMasuk({}, { firebase: { sign_in_provider: "password" }, email_verified: true })));
  for (const token of [
    { firebase: { sign_in_provider: "password" }, email_verified: false },
    { firebase: { sign_in_provider: "password" } },
    { firebase: { sign_in_provider: "anonymous" } },
    { firebase: { sign_in_provider: "google.com" } },
    { firebase: { sign_in_provider: "google.com" }, email_verified: "true" },
    {},
  ]) {
    assert.throws(() => wajibTerverifikasi(reqMasuk({}, token)), ditolak, JSON.stringify(token));
  }
  assert.throws(() => wajibTerverifikasi({ data: {} }), ditolak);
});

test("callable ber-aksi: harus masuk, terverifikasi, lalu aksi dicek", async () => {
  const fn = barrel.kelolaProgram;
  await assert.rejects(fn.run({ data: { aksi: "simpan" } }), kodeDan("unauthenticated"));
  await assert.rejects(
    fn.run(reqMasuk({ aksi: "simpan" }, { firebase: { sign_in_provider: "password" }, email_verified: false })),
    kodeDan("failed-precondition", "Verifikasi email kamu terlebih dahulu."),
  );
  await assert.rejects(fn.run(reqMasuk({ aksi: "tidakAda" })), kodeDan("invalid-argument", "Aksi tidak dikenal."));
});

test("callable tanpa aksi: harus masuk dan terverifikasi sebelum pengendali berjalan", async () => {
  for (const nama of ["hapusProgram", "hitungUlangSkor", "kodeAbsen", "absen", "ambilFoto", "keluarProgram"]) {
    await assert.rejects(barrel[nama].run({ data: {} }), kodeDan("unauthenticated"), nama);
    await assert.rejects(
      barrel[nama].run(reqMasuk({}, { firebase: { sign_in_provider: "password" }, email_verified: false })),
      kodeDan("failed-precondition", "Verifikasi email kamu terlebih dahulu."),
      nama,
    );
  }
});

test("callable admin tryout: harus masuk dan terverifikasi sebelum Firestore dibaca (A-222)", async () => {
  const masukan = {
    aturPengerjaan: [{}, { aksi: "tambahWaktu", ujianId: "u1", uid: "s1", subtesId: "pu", menit: 5 }, { aksi: "hapusTryout", ujianId: "u1" }],
    hitungSkor: [{}, { ujianId: "u1" }, { ujianId: "u1", aksi: "tarik" }],
  };
  for (const [nama, daftar] of Object.entries(masukan)) {
    for (const data of daftar) {
      const ket = `${nama} ${JSON.stringify(data)}`;
      await assert.rejects(akar[nama].run({ data }), kodeDan("unauthenticated", "Silakan masuk terlebih dahulu."), ket);
      await assert.rejects(
        akar[nama].run(reqMasuk(data, { firebase: { sign_in_provider: "password" }, email_verified: false })),
        kodeDan("failed-precondition", "Verifikasi email kamu terlebih dahulu."),
        ket,
      );
    }
  }
});

test("ambilFoto: aksi opsional (A-141); aksi yang tidak dikenal ditolak sebelum Firestore dibaca", async () => {
  for (const aksi of ["tidakAda", "constructor", 1, null]) {
    await assert.rejects(barrel.ambilFoto.run(reqMasuk({ aksi })), kodeDan("invalid-argument", "Aksi tidak dikenal."), String(aksi));
  }
  // Masukan aksi yang tidak sah ditolak oleh skema, juga sebelum Storage atau Firestore disentuh.
  await assert.rejects(barrel.ambilFoto.run(reqMasuk({ aksi: "akun", programId: "p1" })), kodeDan("invalid-argument"));
  await assert.rejects(barrel.ambilFoto.run(reqMasuk({ aksi: "akunSimpan" })), kodeDan("invalid-argument"));
  // akunAdmin (A-181): uids wajib, 1 sampai 10, unik, berbentuk id.
  for (const uids of [undefined, [], Array.from({ length: 11 }, (_, i) => `u${i}`), ["a", "a"], ["a/b"]]) {
    await assert.rejects(barrel.ambilFoto.run(reqMasuk({ aksi: "akunAdmin", uids })), kodeDan("invalid-argument"), JSON.stringify(uids));
  }
});

test("ambilFoto.laporGagal (A-187): dicatat tanpa menyentuh Firestore; teks bebas dan uid kiriman ditolak", async () => {
  const laporan = { aksi: "laporGagal", tahap: "kirim", kode: "unavailable", ukuran: 360000, percobaan: 3, lamaMs: 42000, tundaMs: 0 };
  // Tes unit berjalan tanpa Firestore, jadi keberhasilan ini juga membuktikan tidak ada pembacaan atau penulisan.
  assert.deepEqual(await barrel.ambilFoto.run(reqMasuk(laporan)), { dicatat: true });
  for (const salah of [
    { kode: "Nama Berkas.jpg" },
    { kode: "a".repeat(41) },
    { tahap: "lain" },
    { ukuran: -1 },
    { percobaan: 0 },
    { lamaMs: 1.5 },
    { uid: "orang-lain" },
    { pesan: "teks" },
  ]) {
    await assert.rejects(barrel.ambilFoto.run(reqMasuk({ ...laporan, ...salah })), kodeDan("invalid-argument"), JSON.stringify(salah));
  }
});

test("waktuServer: hanya perlu masuk, mengembalikan jam server dan mengabaikan payload", async () => {
  await assert.rejects(barrel.waktuServer.run({ data: {} }), kodeDan("unauthenticated"));
  const sebelum = Date.now();
  // Akun sandi yang belum terverifikasi tetap boleh.
  const hasil = await barrel.waktuServer.run(
    reqMasuk({ sekarang: 1, waktuMs: 2, sekarangMs: 3 }, { firebase: { sign_in_provider: "password" }, email_verified: false }),
  );
  const sesudah = Date.now();
  assert.deepEqual(Object.keys(hasil), ["sekarangMs"]);
  assert.ok(Number.isInteger(hasil.sekarangMs));
  assert.ok(hasil.sekarangMs >= sebelum && hasil.sekarangMs <= sesudah);
});

test("barrel: semua fungsi bagian 8 diekspor, termasuk lewat index utama", () => {
  const nama = ["absen", "ambilFoto", "hapusProgram", "hitungUlangSkor", "kelolaAbstrak", "kelolaBankSoal", "kelolaKabar", "kelolaPendaftar", "kelolaPresensi", "kelolaProgram", "keluarProgram", "kodeAbsen", "retensi", "waktuServer"];
  const kunciBarrel = Object.keys(barrel).filter((k) => !["__esModule", "default", "module.exports"].includes(k));
  assert.deepEqual(kunciBarrel.sort(), [...nama].sort());
  for (const n of nama) assert.ok(akar[n], `index.ts tidak mengekspor ${n}`);
});

test("retensi: terjadwal harian 03:00 WIB", () => {
  const ep = barrel.retensi.__endpoint;
  assert.equal(ep.scheduleTrigger.schedule, "0 3 * * *");
  assert.equal(ep.scheduleTrigger.timeZone, "Asia/Jakarta");
});

test("opsi runtime sesuai tabel kontrak bagian 8.0", () => {
  const tabel = {
    kelolaProgram: [300, 512, 20, 10],
    hapusProgram: [540, 512, 1, 3],
    kelolaPendaftar: [300, 512, 20, 10],
    kelolaPresensi: [60, 256, 20, 20],
    hitungUlangSkor: [300, 512, 1, 3],
    kodeAbsen: [30, 256, 40, 10],
    absen: [30, 512, 40, 20],
    kelolaAbstrak: [60, 256, 40, 10],
    kelolaBankSoal: [300, 512, 10, 5],
    ambilFoto: [60, 512, 20, 10],
    keluarProgram: [120, 512, 10, 5],
    waktuServer: [10, 256, 80, 10],
    kelolaKabar: [120, 512, 20, 10],
  };
  for (const [nama, [timeout, memori, konkurensi, maks]] of Object.entries(tabel)) {
    const ep = barrel[nama].__endpoint;
    assert.equal(ep.timeoutSeconds, timeout, `${nama} timeout`);
    assert.equal(ep.availableMemoryMb, memori, `${nama} memori`);
    assert.equal(ep.concurrency, konkurensi, `${nama} concurrency`);
    assert.equal(ep.maxInstances, maks, `${nama} maxInstances`);
    // A-111: Cloud Run menolak fungsi cpu 1 yang maxInstances-nya melebihi kuota CPU proyek di asia-southeast2 (20).
    assert.ok(maks <= 20, `${nama} maxInstances ${maks} melebihi kuota CPU region (20)`);
  }
  // cpu 1 wajib untuk concurrency > 1 (firebase-functions menolak cpu pecahan dengan concurrency lebih dari 1).
  for (const [nama, [, , konkurensi]] of Object.entries(tabel)) {
    if (konkurensi > 1) assert.equal(barrel[nama].__endpoint.cpu, 1, `${nama} cpu`);
  }
  assert.equal(barrel.absen.__endpoint.cpu, 1);

  // Fungsi lama yang berubah (diekspor lewat index akar): daftarProgram dan batalDaftarProgram ada di tabel 8.0.
  const tabelAkar = { daftarProgram: [120, 1024, 10, 10], batalDaftarProgram: [60, 256, 40, 10] };
  for (const [nama, [timeout, memori, konkurensi, maks]] of Object.entries(tabelAkar)) {
    const ep = akar[nama].__endpoint;
    assert.equal(ep.timeoutSeconds, timeout, `${nama} timeout`);
    assert.equal(ep.availableMemoryMb, memori, `${nama} memori`);
    assert.equal(ep.concurrency, konkurensi, `${nama} concurrency`);
    assert.equal(ep.maxInstances, maks, `${nama} maxInstances`);
    assert.equal(ep.cpu, 1, `${nama} cpu`);
  }

  const rt = barrel.retensi.__endpoint;
  assert.equal(rt.timeoutSeconds, 540);
  assert.equal(rt.availableMemoryMb, 512);
  assert.equal(rt.maxInstances, 1);
});
