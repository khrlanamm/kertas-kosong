// Anggaran waktu dan opsi runtime callable M5 (absen, kodeAbsen, kelolaPresensi, kelolaAbstrak, hitungUlangSkor). Tanpa emulator.
//
// 1. Percobaan ulang transaksi presensi dan absen harus selesai di dalam timeout fungsinya: Admin SDK menunggu (backoff
//    eksponensial 1 detik x 1,5) sebelum tiap percobaan ulang, dan lapisan kami menambah putaran ulang untuk transaksi yang
//    tertutup. Putaran baru tidak dimulai lagi setelah setengah timeout, jadi putaran terakhir pun selesai sebelum fungsi mati.
// 2. `bonus` memproses potongan berurutan dengan SATU tenggat bersama: potongan baru tidak dimulai setelah setengah timeout.
// 3. Opsi runtime yang benar-benar diekspor (`__endpoint`) sama dengan `KONFIGURASI_FUNGSI` di skema (dua salinan angka).
//
// Berkas ini SENGAJA mengimpor lib/index.js (node --test menjalankan tiap berkas di proses sendiri) supaya yang diperiksa adalah
// fungsi yang benar-benar diekspor, bukan salinan angka di tes. Pola yang sama dengan transaksi-percobaan.test.mjs.
import assert from "node:assert/strict";
import { describe, test } from "node:test";

const akar = await import("../../lib/index.js");
const S = await import("../../lib/bimbel/skema.js");
const U = await import("../../lib/bimbel/presensi/umum.js");
const BN = await import("../../lib/bimbel/presensi/bonus.js");
const T = await import("../../lib/bimbel/absen/transaksi.js");

/** Jeda awal, faktor pengali, dan jitter backoff Admin SDK Firestore (diverifikasi terhadap SDK di transaksi-percobaan.test.mjs). */
const JEDA_AWAL_MS = 1000;
const FAKTOR = 1.5;
const JITTER_MAKS = 0.5;

/** Jumlah jeda kumulatif (ms) untuk `percobaan` kali percobaan; tidak ada jeda sebelum percobaan pertama. */
function jumlahJeda(percobaan, jitter = 0) {
  let total = 0;
  for (let i = 1; i < percobaan; i++) total += JEDA_AWAL_MS * FAKTOR ** (i - 1) * (1 + jitter);
  return total;
}

const timeoutMs = (nama) => {
  const detik = akar[nama].__endpoint.timeoutSeconds;
  assert.equal(typeof detik, "number", `${nama}: timeoutSeconds harus angka`);
  return detik * 1000;
};

const tertutup = () => Object.assign(new Error("3 INVALID_ARGUMENT: Transaction is invalid or closed."), { code: 3 });

describe("anggaran percobaan ulang kelolaPresensi", () => {
  const { maxAttempts } = U.OPSI_TRANSAKSI;
  const batas = timeoutMs("kelolaPresensi");

  test("model jeda: 5 percobaan sekitar 8 detik (12 detik terburuk); 8 percobaan sekitar 32 detik (48 detik terburuk)", () => {
    assert.ok(Math.abs(jumlahJeda(5) - 8125) < 1, String(jumlahJeda(5)));
    assert.ok(Math.abs(jumlahJeda(5, JITTER_MAKS) - 12_187.5) < 1);
    assert.ok(Math.abs(jumlahJeda(8) - 32_171.875) < 1, String(jumlahJeda(8)));
    assert.ok(jumlahJeda(8, JITTER_MAKS) > 48_000);
  });

  test("maxAttempts bilangan bulat dan tidak di bawah bawaan SDK (5)", () => {
    assert.ok(Number.isInteger(maxAttempts) && maxAttempts >= 5, String(maxAttempts));
  });

  test("tenggat putaran ulang = setengah timeout fungsi yang diekspor, dari satu sumber", () => {
    assert.equal(U.TENGGAT_ULANG_MS, batas / 2);
    assert.equal(U.TENGGAT_ULANG_MS, 30_000);
  });

  test("putaran yang dimulai tepat sebelum tenggat tetap selesai sebelum timeout, juga pada jitter terburuk", () => {
    const terburuk = U.TENGGAT_ULANG_MS + jumlahJeda(maxAttempts, JITTER_MAKS);
    assert.ok(terburuk < batas, `tenggat + satu putaran terburuk = ${terburuk} ms vs timeout ${batas} ms`);
    assert.ok(jumlahJeda(maxAttempts) < 0.25 * batas, `satu putaran rata-rata ${jumlahJeda(maxAttempts)} ms vs 0,25 x ${batas} ms`);
  });

  test("bonus: semua potongan daftar terpanjang, masing-masing satu putaran rata-rata penuh, masih di dalam timeout", () => {
    const potongan = Math.ceil(S.BATAS.bonusDaftarMaks / S.BATAS.bonusPotonganTransaksi);
    assert.equal(potongan, 5);
    assert.ok(potongan * jumlahJeda(maxAttempts) < batas, `${potongan} x ${jumlahJeda(maxAttempts)} ms vs ${batas} ms`);
  });

  test("nilai lama (8 percobaan) melanggar aturan yang sama, jadi tes ini memang menangkapnya", () => {
    assert.ok(!(U.TENGGAT_ULANG_MS + jumlahJeda(8, JITTER_MAKS) < batas));
    assert.ok(!(5 * jumlahJeda(8) < batas));
  });
});

describe("anggaran percobaan ulang absen", () => {
  const { maxAttempts } = T.OPSI_TRANSAKSI_ABSEN;
  const batas = timeoutMs("absen");

  test("tenggat putaran ulang = setengah timeout fungsi absen yang diekspor", () => {
    assert.ok(Number.isInteger(maxAttempts) && maxAttempts >= 5, String(maxAttempts));
    assert.equal(T.TENGGAT_ULANG_MS, batas / 2);
  });

  test("tenggat + satu putaran terburuk + batas waktu peringkat masih di dalam timeout", () => {
    const terburuk = T.TENGGAT_ULANG_MS + jumlahJeda(maxAttempts, JITTER_MAKS) + T.BATAS_WAKTU_PERINGKAT_MS;
    assert.ok(terburuk < batas, `${terburuk} ms vs timeout ${batas} ms`);
  });

  test("tanpa tenggat, empat putaran penuh melampaui timeout (alasan tenggat itu ada)", () => {
    assert.ok(4 * jumlahJeda(maxAttempts, JITTER_MAKS) > batas);
  });
});

describe("jalankanTransaksi presensi: putaran ulang berhenti di tenggat", () => {
  const dbPalsu = (perilaku) => {
    const panggilan = [];
    return {
      panggilan,
      runTransaction: async (kerja, opsi) => {
        panggilan.push(opsi);
        if (panggilan.length > 8) assert.fail(`transaksi diulang tanpa batas (${panggilan.length} panggilan)`);
        return perilaku(panggilan.length, kerja);
      },
    };
  };

  test("tenggat bawaan (setengah timeout sejak dipanggil): putaran yang lambat tidak diulang sesudahnya", async (t) => {
    let jam = 1_800_000_000_000;
    t.mock.method(Date, "now", () => jam);
    const db = dbPalsu(async () => {
      jam += 16_000; // satu putaran (percobaan ulang SDK dengan jeda) memakan 16 detik
      throw tertutup();
    });
    await assert.rejects(U.jalankanTransaksi(db, async () => 1), (e) => e.code === "aborted" && e.message === "Server sedang sibuk. Coba lagi.");
    assert.equal(db.panggilan.length, 2, "putaran kedua berakhir di detik ke-32 (lewat tenggat 30 detik): tidak ada putaran ketiga");
    assert.deepEqual(db.panggilan, Array(2).fill({ maxAttempts: 5 }));
  });

  test("tenggat yang diberikan pemanggil (bonus) dipakai apa adanya: sudah lewat berarti tidak ada putaran ulang sama sekali", async (t) => {
    const jam = 1_800_000_000_000;
    t.mock.method(Date, "now", () => jam);
    const db = dbPalsu(async () => {
      throw tertutup();
    });
    await assert.rejects(U.jalankanTransaksi(db, async () => 1, jam), (e) => e.code === "aborted");
    assert.equal(db.panggilan.length, 1);
  });

  test("putaran ulang yang cepat tidak terpengaruh tenggat: tetap tiga ulangan lalu aborted", async (t) => {
    const jam = 1_800_000_000_000;
    t.mock.method(Date, "now", () => jam);
    const db = dbPalsu(async () => {
      throw tertutup();
    });
    await assert.rejects(U.jalankanTransaksi(db, async () => 1), (e) => e.code === "aborted");
    assert.equal(db.panggilan.length, 4);
  });

  test("percobaan pertama selalu dijalankan walau tenggat sudah lewat, dan hasilnya diteruskan", async (t) => {
    const jam = 1_800_000_000_000;
    t.mock.method(Date, "now", () => jam);
    const db = dbPalsu(async (_n, kerja) => kerja({}));
    assert.equal(await U.jalankanTransaksi(db, async () => 42, jam - 1), 42);
  });
});

describe("bonus: potongan berurutan dengan satu tenggat", () => {
  const daftar = (n) => Array.from({ length: n }, (_, i) => ({ uid: `u${i + 1}`, bonus: 1 }));

  test("di dalam tenggat: semua potongan 20 peserta diterapkan berurutan dan jumlahnya dijumlahkan", async (t) => {
    const jam = 1_800_000_000_000;
    t.mock.method(Date, "now", () => jam);
    const ukuran = [];
    let berjalan = 0;
    const hasil = await BN.terapkanBerurutan(daftar(45), jam + 1, async (potongan) => {
      assert.equal(berjalan, 0, "potongan tidak boleh tumpang tindih");
      berjalan += 1;
      await new Promise((r) => setImmediate(r));
      berjalan -= 1;
      ukuran.push(potongan.length);
      return potongan.length - 1;
    });
    assert.deepEqual(ukuran, [20, 20, 5]);
    assert.equal(hasil, 19 + 19 + 4);
  });

  test("tenggat lewat di tengah daftar: potongan yang sudah jalan tetap, potongan baru TIDAK dimulai, galat deadline-exceeded yang jelas", async (t) => {
    let jam = 1_800_000_000_000;
    t.mock.method(Date, "now", () => jam);
    const tenggat = jam + U.TENGGAT_ULANG_MS;
    const dimulai = [];
    await assert.rejects(
      BN.terapkanBerurutan(daftar(100), tenggat, async (potongan) => {
        dimulai.push(potongan[0].uid);
        jam += 12_000; // tiap potongan memakan 12 detik (rebutan)
        return potongan.length;
      }),
      (e) => e.code === "deadline-exceeded" && e.message === "Sebagian bonus belum tersimpan. Kirim ulang." && e.message === U.GALAT_BONUS_TENGGAT,
    );
    assert.deepEqual(dimulai, ["u1", "u21", "u41"], "potongan ke-4 akan mulai di detik ke-36: ditolak sebelum dimulai");
    assert.ok(jam - (tenggat - U.TENGGAT_ULANG_MS) < timeoutMs("kelolaPresensi"), "berhenti jauh sebelum timeout fungsi");
  });

  test("tenggat tepat tercapai dihitung lewat; daftar kosong tidak pernah melempar", async (t) => {
    const jam = 1_800_000_000_000;
    t.mock.method(Date, "now", () => jam);
    let dipanggil = 0;
    await assert.rejects(BN.terapkanBerurutan(daftar(1), jam, async () => ++dipanggil), (e) => e.code === "deadline-exceeded");
    assert.equal(dipanggil, 0);
    assert.equal(await BN.terapkanBerurutan([], jam - 1, async () => ++dipanggil), 0);
  });

  test("galat potongan diteruskan apa adanya dan menghentikan potongan sesudahnya", async (t) => {
    const jam = 1_800_000_000_000;
    t.mock.method(Date, "now", () => jam);
    const galat = new Error("potongan kedua gagal");
    let ke = 0;
    await assert.rejects(
      BN.terapkanBerurutan(daftar(60), jam + 1, async () => {
        ke += 1;
        if (ke === 2) throw galat;
        return 1;
      }),
      (e) => e === galat,
    );
    assert.equal(ke, 2);
  });
});

describe("opsi runtime callable M5 sama dengan KONFIGURASI_FUNGSI", () => {
  const M5 = ["absen", "kodeAbsen", "kelolaPresensi", "kelolaAbstrak", "hitungUlangSkor"];
  const memoriMb = (teks) => {
    const cocok = /^(\d+)MiB$/.exec(teks);
    assert.ok(cocok, `memori tidak dikenal: ${teks}`);
    return Number(cocok[1]);
  };

  for (const nama of M5) {
    test(`${nama}: timeout, memori, cpu, concurrency, maxInstances, minInstances`, () => {
      const k = S.KONFIGURASI_FUNGSI[nama];
      assert.ok(k, `KONFIGURASI_FUNGSI.${nama} tidak ada`);
      assert.ok(S.CALLABLE[nama], `${nama} bukan callable yang dikenal`);
      const ep = akar[nama].__endpoint;
      assert.ok(ep.callableTrigger, `${nama} harus callable`);
      assert.equal(ep.timeoutSeconds, k.timeoutSeconds, "timeoutSeconds");
      assert.equal(ep.availableMemoryMb, memoriMb(k.memori), "memori");
      assert.equal(ep.concurrency, k.concurrency, "concurrency");
      assert.equal(ep.maxInstances, k.maxInstances, "maxInstances");
      if (k.cpu === null) assert.equal(Object.hasOwn(ep, "cpu"), false, "cpu bawaan: tidak disetel di fungsi");
      else assert.equal(ep.cpu, k.cpu, "cpu");
      if (k.minInstances === null) {
        // Hanya `absen`: diisi saat deploy lewat parameter MIN_ABSEN (kontrak 8.0), bukan angka tetap.
        assert.equal(nama, "absen");
        assert.notEqual(typeof ep.minInstances, "number");
        assert.equal(ep.minInstances.name, "MIN_ABSEN");
        assert.equal(String(ep.minInstances), "params.MIN_ABSEN");
      } else {
        assert.equal(ep.minInstances, k.minInstances, "minInstances");
      }
    });
  }

  test("pembanding ini memang menangkap selisih: konfigurasi fungsi lain tidak lolos untuk absen", () => {
    const ep = akar.absen.__endpoint;
    const lain = S.KONFIGURASI_FUNGSI.kodeAbsen;
    assert.notEqual(ep.availableMemoryMb, memoriMb(lain.memori));
    assert.notEqual(ep.maxInstances, lain.maxInstances);
  });
});
