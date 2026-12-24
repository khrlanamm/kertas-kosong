// `resetCoba`: kegagalan sebagian tidak ditelan dan lognya tanpa pesan mentah Firestore; ditambah penjaga sumber supaya log
// semua fungsi tidak pernah memuat pesan galat (pesan Firestore dan Storage memuat jalur yang berisi uid). Tanpa emulator.
import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import { createRequire } from "node:module";
import { describe, test } from "node:test";

const butuh = createRequire(import.meta.url);
// lib/ berformat CommonJS: logger dan HttpsError diambil lewat require supaya objeknya sama dengan yang dipakai lib.
const logger = butuh("firebase-functions/logger");
const { HttpsError } = butuh("firebase-functions/v2/https");

const R = await import("../../lib/bimbel/presensi/resetCoba.js");
const G = await import("../../lib/bimbel/absen/galat.js");
const PA = await import("../../lib/bimbel/presensi/aksi.js");

const KONTEKS = { programId: "prog1", pertemuanId: "A_pu_1" };
const JALUR = "projects/demo/databases/(default)/documents/program/prog1/pertemuan/A_pu_1/coba/uid-rahasia-123";

/**
 * Koleksi `coba` palsu berisi `jumlah` dokumen. `gagalDiBatch` (mulai 1): batch ke-n melempar `galat` saat commit; batch
 * sebelumnya benar-benar menghapus. `hapusSatu(uid)` menentukan perilaku `doc(uid).delete()`.
 */
function koleksiPalsu({ jumlah = 0, gagalDiBatch = null, galat, hapusSatu } = {}) {
  const isi = new Set(Array.from({ length: jumlah }, (_, i) => `u${i + 1}`));
  const catatan = { commit: 0, ukuranBatch: [], prasyarat: [] };
  const koleksi = {
    doc: (id) => ({
      id,
      delete: async (prasyarat) => {
        catatan.prasyarat.push(prasyarat);
        return hapusSatu(id);
      },
    }),
    select: () => ({ get: async () => ({ docs: [...isi].map((id) => ({ id, ref: { id } })) }) }),
  };
  const db = {
    batch: () => {
      const hapus = [];
      return {
        delete: (ref) => hapus.push(ref.id),
        commit: async () => {
          catatan.commit += 1;
          catatan.ukuranBatch.push(hapus.length);
          if (catatan.commit === gagalDiBatch) throw galat;
          for (const id of hapus) isi.delete(id);
        },
      };
    },
  };
  return { db, koleksi, isi, catatan };
}

describe("hapusCoba: semua peserta", () => {
  test("semua batch berhasil: jumlah yang dikembalikan = dokumen yang terhapus, tanpa log galat", async (t) => {
    const catat = t.mock.method(logger, "error", () => undefined);
    const { db, koleksi, isi, catatan } = koleksiPalsu({ jumlah: 950 });
    assert.equal(await R.hapusCoba(db, koleksi, undefined, KONTEKS), 950);
    assert.equal(isi.size, 0);
    assert.deepEqual(catatan.ukuranBatch, [400, 400, 150], "batch di bawah batas 500 tulisan Firestore");
    assert.equal(catat.mock.callCount(), 0);
    assert.equal(await R.hapusCoba(db, koleksi, undefined, KONTEKS), 0, "mengulang aman: tidak ada yang tersisa");
  });

  test("batch kedua gagal: TIDAK ditelan (internal, pesan kontrak), batch pertama tetap terhapus, batch ketiga tidak dicoba", async (t) => {
    const catat = t.mock.method(logger, "error", () => undefined);
    const galat = Object.assign(new Error(`14 UNAVAILABLE: ${JALUR}`), { code: 14 });
    const { db, koleksi, isi, catatan } = koleksiPalsu({ jumlah: 950, gagalDiBatch: 2, galat });
    await assert.rejects(
      R.hapusCoba(db, koleksi, undefined, KONTEKS),
      (e) => e instanceof HttpsError && e.code === "internal" && e.message === "Sebagian percobaan belum direset. Coba lagi." && e.message === R.GALAT_RESET_SEBAGIAN,
    );
    assert.equal(catatan.commit, 2, "berhenti di batch yang gagal");
    assert.equal(isi.size, 550, "400 dokumen batch pertama sudah terhapus; sisanya utuh");
    assert.equal(catat.mock.callCount(), 1);
    assert.deepEqual(catat.mock.calls[0].arguments, [
      "resetCoba: penghapusan percobaan terhenti",
      { programId: "prog1", pertemuanId: "A_pu_1", direset: 400, kode: "14" },
    ]);
    assert.doesNotMatch(JSON.stringify(catat.mock.calls[0].arguments), /uid-rahasia|documents|UNAVAILABLE/, "tanpa pesan mentah Firestore");
  });

  test("setelah gagal sebagian, mengulang hanya menghapus yang tersisa", async (t) => {
    t.mock.method(logger, "error", () => undefined);
    const p = koleksiPalsu({ jumlah: 500, gagalDiBatch: 2, galat: Object.assign(new Error("4 DEADLINE_EXCEEDED"), { code: 4 }) });
    await assert.rejects(R.hapusCoba(p.db, p.koleksi, undefined, KONTEKS), (e) => e.code === "internal");
    assert.equal(p.isi.size, 100);
    assert.equal(await R.hapusCoba(p.db, p.koleksi, undefined, KONTEKS), 100);
    assert.equal(p.isi.size, 0);
  });

  test("pembacaan daftar gagal: internal dengan direset 0 di log", async (t) => {
    const catat = t.mock.method(logger, "error", () => undefined);
    const koleksi = {
      select: () => ({
        get: async () => {
          throw Object.assign(new Error(`7 PERMISSION_DENIED: ${JALUR}`), { code: 7 });
        },
      }),
    };
    await assert.rejects(R.hapusCoba({}, koleksi, undefined, KONTEKS), (e) => e.code === "internal" && e.message === R.GALAT_RESET_SEBAGIAN);
    assert.deepEqual(catat.mock.calls[0].arguments[1], { programId: "prog1", pertemuanId: "A_pu_1", direset: 0, kode: "7" });
  });
});

describe("hapusCoba: satu peserta", () => {
  test("ada: 1 dengan prasyarat exists; tidak ada (NOT_FOUND): 0 tanpa galat dan tanpa log", async (t) => {
    const catat = t.mock.method(logger, "error", () => undefined);
    const ada = koleksiPalsu({ hapusSatu: async () => undefined });
    assert.equal(await R.hapusCoba(ada.db, ada.koleksi, "u1", KONTEKS), 1);
    assert.deepEqual(ada.catatan.prasyarat, [{ exists: true }]);
    for (const kode of [5, "not-found", "NOT_FOUND"]) {
      const hilang = koleksiPalsu({
        hapusSatu: async () => {
          throw Object.assign(new Error("5 NOT_FOUND"), { code: kode });
        },
      });
      assert.equal(await R.hapusCoba(hilang.db, hilang.koleksi, "u1", KONTEKS), 0, String(kode));
    }
    assert.equal(catat.mock.callCount(), 0);
  });

  test("galat lain: internal, log hanya kode; uid sasaran tidak masuk log", async (t) => {
    const catat = t.mock.method(logger, "error", () => undefined);
    const p = koleksiPalsu({
      hapusSatu: async () => {
        throw Object.assign(new Error(`13 INTERNAL: ${JALUR}`), { code: 13 });
      },
    });
    await assert.rejects(R.hapusCoba(p.db, p.koleksi, "uid-rahasia-123", KONTEKS), (e) => e.code === "internal" && e.message === R.GALAT_RESET_SEBAGIAN);
    assert.deepEqual(catat.mock.calls[0].arguments[1], { programId: "prog1", pertemuanId: "A_pu_1", direset: 0, kode: "13" });
    assert.doesNotMatch(JSON.stringify(catat.mock.calls[0].arguments), /uid-rahasia/);
  });

  test("uid yang bukan id dokumen aman: HttpsError invalid-argument diteruskan apa adanya, tanpa log", async (t) => {
    const catat = t.mock.method(logger, "error", () => undefined);
    const p = koleksiPalsu({ hapusSatu: async () => assert.fail("tidak boleh sampai ke Firestore") });
    await assert.rejects(R.hapusCoba(p.db, p.koleksi, "a/b", KONTEKS), (e) => e instanceof HttpsError && e.code === "invalid-argument");
    assert.equal(catat.mock.callCount(), 0);
  });
});

describe("tanpaGalatMentah: galat di luar kontrak tidak sampai ke log kerangka dengan pesannya", () => {
  test("galat Firestore mentah: log hanya nama fungsi dan kode, klien menerima internal berpesan Indonesia", async (t) => {
    const catat = t.mock.method(logger, "error", () => undefined);
    const mentah = Object.assign(new Error(`14 UNAVAILABLE: ${JALUR}`), { code: 14 });
    const f = G.tanpaGalatMentah("absen", async () => {
      throw mentah;
    });
    await assert.rejects(f({ data: {} }), (e) => e instanceof HttpsError && e.code === "internal" && e.message === "Terjadi kesalahan. Coba lagi." && e.message === G.GALAT_TAK_TERDUGA);
    assert.deepEqual(catat.mock.calls.map((c) => c.arguments), [["absen: galat tak terduga", { kode: "14" }]]);
    assert.doesNotMatch(JSON.stringify(catat.mock.calls), /uid-rahasia|documents|UNAVAILABLE/);
  });

  test("HttpsError (galat kontrak) diteruskan apa adanya tanpa log; hasil sukses diteruskan", async (t) => {
    const catat = t.mock.method(logger, "error", () => undefined);
    const kontrak = new HttpsError("failed-precondition", "Absen belum dibuka atau sudah ditutup.", { alasan: "absenTutup" });
    await assert.rejects(
      G.tanpaGalatMentah("absen", async () => {
        throw kontrak;
      })({ data: {} }),
      (e) => e === kontrak,
    );
    assert.equal(await G.tanpaGalatMentah("absen", async (req) => req.data.x)({ data: { x: 7 } }), 7);
    assert.equal(catat.mock.callCount(), 0);
  });

  test("setiap aksi kelolaPresensi terbungkus: galat mentah dari dalam aksi tidak lolos dengan pesannya", async (t) => {
    const catat = t.mock.method(logger, "error", () => undefined);
    // Permintaan tanpa auth: wajibMasuk melempar HttpsError lebih dulu, jadi tidak ada I/O; yang diuji hanya bahwa bungkusnya ada
    // (HttpsError lewat apa adanya) dan pengendali tetap fungsi.
    for (const [aksi, f] of Object.entries(PA.petaAksiKelolaPresensi)) {
      await assert.rejects(f({ data: {} }), (e) => e instanceof HttpsError && e.code === "unauthenticated", aksi);
    }
    assert.equal(catat.mock.callCount(), 0);
    const sumber = readFileSync(new URL("../../src/bimbel/presensi/aksi.ts", import.meta.url), "utf8");
    assert.match(sumber, /tanpaGalatMentah\(`kelolaPresensi\.\$\{aksi\}`, f\)/);
    for (const [berkas, nama] of [["absen/pengendali", "absen"], ["kodeAbsen/pengendali", "kodeAbsen"]]) {
      const teks = readFileSync(new URL(`../../src/bimbel/${berkas}.ts`, import.meta.url), "utf8");
      assert.match(teks, new RegExp(`export const pengendali = tanpaGalatMentah\\("${nama}", `), berkas);
    }
  });
});

describe("penjaga sumber: log server tanpa pesan galat mentah", () => {
  const akar = new URL("../../src/", import.meta.url);
  const berkas = readdirSync(akar, { recursive: true }).filter((n) => n.endsWith(".ts"));
  /** Berkas alur absen: lognya juga tidak boleh memuat uid atau nama. */
  const BERKAS_ABSEN = /^bimbel\/(?:(?:absen|presensi|kodeAbsen)[/.]|kodeJendela\.|batasCoba\.)/;
  const sumber = (jalur) => readFileSync(new URL(jalur, akar), "utf8").replace(/\/\*[\s\S]*?\*\//g, "").replace(/^\s*\/\/.*$/gm, "");

  /** Teks tiap pemanggilan pencatat log (dari nama pencatat sampai kurung tutup yang seimbang). */
  function panggilanLog(teks) {
    const hasil = [];
    const pola = /\b(?:(?:logger|pencatat)\.(?:debug|info|log|warn|error|write)|catatGalat|catat|console\.(?:log|info|warn|error|debug))\s*\(/g;
    for (let m = pola.exec(teks); m !== null; m = pola.exec(teks)) {
      let dalam = 1;
      let i = pola.lastIndex;
      for (; i < teks.length && dalam > 0; i++) {
        if (teks[i] === "(") dalam += 1;
        else if (teks[i] === ")") dalam -= 1;
      }
      hasil.push(teks.slice(m.index, i));
    }
    return hasil;
  }

  test("pemindai mengenali pelanggaran (kalau tidak, penjaga di bawah tidak berarti)", () => {
    const buruk = [
      'logger.warn("x", { programId, galat: galat instanceof Error ? galat.message : String(galat) });',
      'catatGalat("x", { direset, galat: String(g) });',
      'logger.error("x", g);',
      'console.error("x", { tumpukan: e.stack });',
      'catat("x", { programId, pesan: galat instanceof Error ? galat.message : String(galat) });',
      'pencatat.error("x", { galat });',
    ];
    for (const b of buruk) {
      const p = panggilanLog(b);
      assert.equal(p.length, 1, b);
      assert.match(p[0], POLA_PESAN_MENTAH, b);
    }
    const baik = 'logger.warn("absen: peringkat gagal dihitung", { programId, kode: kodeGalat(galat) });';
    assert.doesNotMatch(panggilanLog(baik)[0], POLA_PESAN_MENTAH);
  });

  /** Pesan, tumpukan, atau objek galat utuh di argumen log. `kodeGalat(x)` satu-satunya cara galat boleh masuk log. */
  const POLA_PESAN_MENTAH = /\.message\b|\.stack\b|\.details\b|\bString\(|JSON\.stringify\(|,\s*(?:galat|g|e|err|error)\s*\)|[{,]\s*(?:galat|g|e|err|error)\s*[,}]/;

  test("tidak ada pemanggilan log yang memuat pesan, tumpukan, atau objek galat; log alur absen juga tanpa uid dan nama (A-219)", () => {
    const pelanggar = [];
    const jumlah = { semua: 0, absen: 0 };
    for (const b of berkas) {
      for (const p of panggilanLog(sumber(b))) {
        jumlah.semua += 1;
        if (POLA_PESAN_MENTAH.test(p.replace(/kodeGalat\([^)]*\)/g, "KODE"))) pelanggar.push(`${b}: ${p}`);
        if (!BERKAS_ABSEN.test(b)) continue;
        jumlah.absen += 1;
        assert.doesNotMatch(p, /\buid\b|sasaran|nama\b/, `${b}: log tidak memuat uid atau nama: ${p}`);
      }
    }
    assert.deepEqual(pelanggar, []);
    assert.ok(jumlah.absen >= 3 && jumlah.semua >= 20, `pemindai menemukan ${JSON.stringify(jumlah)} pemanggilan log; terlalu sedikit berarti polanya rusak`);
  });
});
