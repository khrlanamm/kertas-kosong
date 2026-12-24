// Tes jadwal pertemuan bimbel (kontrak bagian 3, 8.3, 8.5). Modul murni, tanpa emulator, jam disuntik.
import assert from "node:assert/strict";
import { describe, test } from "node:test";

import { absenTerbuka, cariTumpangTindih, jendelaBukaAbsen, jendelaManual, periksaWaktuPertemuan } from "../../lib/bimbel/jadwal.js";
import { BATAS, POIN_BAWAAN } from "../../lib/bimbel/skema.js";

const MENIT = 60_000;
const JAM = 60 * MENIT;
const HARI = 24 * JAM;
const wib = (t) => Date.parse(`${t}+07:00`);

const FASE = { nama: "Fase 1", mulai: "2027-03-01", selesai: "2027-03-14" };
const AWAL = wib("2027-03-01T00:00:00");
const AKHIR = wib("2027-03-15T00:00:00"); // 00:00 WIB sehari setelah selesai

describe("periksaWaktuPertemuan", () => {
  test("jadwal sah di tengah fase", () => {
    assert.equal(periksaWaktuPertemuan(FASE, wib("2027-03-05T19:00:00"), wib("2027-03-05T21:00:00")), null);
  });

  test("hari pertama 00:00 WIB tepat sah, 1 ms sebelumnya tidak", () => {
    assert.equal(periksaWaktuPertemuan(FASE, AWAL, AWAL + 2 * JAM), null);
    assert.equal(periksaWaktuPertemuan(FASE, AWAL - 1, AWAL + 2 * JAM), "Waktu di luar rentang Fase 1.");
  });

  test("batas akhir: selesai tepat 00:00 WIB sehari setelah fase sah, 1 ms lewat tidak", () => {
    assert.equal(periksaWaktuPertemuan(FASE, AKHIR - 2 * JAM, AKHIR), null);
    assert.equal(periksaWaktuPertemuan(FASE, AKHIR - 2 * JAM, AKHIR + 1), "Waktu di luar rentang Fase 1.");
    assert.equal(periksaWaktuPertemuan(FASE, AKHIR, AKHIR + 2 * JAM), "Waktu di luar rentang Fase 1.");
  });

  test("jam 23:59 WIB hari terakhir masih di dalam fase", () => {
    assert.equal(periksaWaktuPertemuan(FASE, wib("2027-03-14T22:00:00"), wib("2027-03-14T23:59:00")), null);
  });

  test("batas WIB bukan UTC: 06:59 WIB hari pertama sah, 23:59 WIB sebelum hari pertama tidak", () => {
    assert.equal(periksaWaktuPertemuan(FASE, wib("2027-03-01T06:59:00"), wib("2027-03-01T08:00:00")), null);
    assert.equal(periksaWaktuPertemuan(FASE, wib("2027-02-28T23:59:00"), wib("2027-03-01T01:00:00")), "Waktu di luar rentang Fase 1.");
  });

  test("selesai harus setelah mulai", () => {
    const t = wib("2027-03-05T19:00:00");
    assert.equal(periksaWaktuPertemuan(FASE, t, t), "Jam selesai harus setelah jam mulai.");
    assert.equal(periksaWaktuPertemuan(FASE, t, t - 1), "Jam selesai harus setelah jam mulai.");
  });

  test("durasi: 15 menit sah, 14 menit 59 detik tidak; 6 jam sah, 6 jam 1 ms tidak", () => {
    const t = wib("2027-03-05T10:00:00");
    assert.equal(periksaWaktuPertemuan(FASE, t, t + 15 * MENIT), null);
    assert.match(periksaWaktuPertemuan(FASE, t, t + 15 * MENIT - 1_000), /^Durasi pertemuan harus 15 menit sampai 6 jam\.$/);
    assert.equal(periksaWaktuPertemuan(FASE, t, t + 6 * JAM), null);
    assert.match(periksaWaktuPertemuan(FASE, t, t + 6 * JAM + 1), /^Durasi pertemuan/);
    assert.match(periksaWaktuPertemuan(FASE, t, t + 1), /^Durasi pertemuan/);
  });

  test("konstanta durasi sesuai BATAS", () => {
    assert.equal(BATAS.durasiPertemuanMinMenit, 15);
    assert.equal(BATAS.durasiPertemuanMaksMenit, 360);
  });

  test("urutan galat: selesai <= mulai lebih dulu daripada rentang", () => {
    assert.equal(periksaWaktuPertemuan(FASE, AWAL - JAM, AWAL - 2 * JAM), "Jam selesai harus setelah jam mulai.");
  });

  test("waktu bukan bilangan bulat tidak negatif ditolak", () => {
    for (const buruk of [NaN, Infinity, -1, 1.5, "1", null, undefined]) {
      assert.equal(periksaWaktuPertemuan(FASE, buruk, AWAL + JAM), "Waktu tidak sah.");
      assert.equal(periksaWaktuPertemuan(FASE, AWAL, buruk), "Waktu tidak sah.");
    }
  });

  test("fase satu hari dan fase di akhir tahun kabisat", () => {
    const satuHari = { nama: "Hari H", mulai: "2028-02-29", selesai: "2028-02-29" };
    assert.equal(periksaWaktuPertemuan(satuHari, wib("2028-02-29T00:00:00"), wib("2028-03-01T00:00:00") - 18 * JAM), null);
    assert.equal(periksaWaktuPertemuan(satuHari, wib("2028-02-29T20:00:00"), wib("2028-03-01T00:00:00")), null);
    assert.equal(periksaWaktuPertemuan(satuHari, wib("2028-02-29T20:00:00"), wib("2028-03-01T00:01:00")), "Waktu di luar rentang Hari H.");
    assert.equal(periksaWaktuPertemuan(satuHari, wib("2028-02-28T22:00:00"), wib("2028-02-29T01:00:00")), "Waktu di luar rentang Hari H.");
  });
});

describe("cariTumpangTindih", () => {
  const p = (id, kelas, mapel, mulai, selesai) => ({ id, kelas, mapel, mulaiMs: mulai, selesaiMs: selesai });
  const t = (jam, menit = 0) => wib(`2027-03-05T${String(jam).padStart(2, "0")}:${String(menit).padStart(2, "0")}:00`);

  test("tidak ada bentrok bila terpisah", () => {
    const daftar = [p("A_pu_1", "A", "pu", t(8), t(10)), p("A_ppu_1", "A", "ppu", t(10, 30), t(12))];
    assert.deepEqual(cariTumpangTindih(daftar, {}), []);
  });

  test("bersentuhan di ujung (selesai sama dengan mulai) bukan bentrok; 1 ms tumpang adalah bentrok", () => {
    const orang = { A_pu: ["u1"], B_ppu: ["u1"] };
    const sentuh = [p("A_pu_1", "A", "pu", t(8), t(10)), p("B_ppu_1", "B", "ppu", t(10), t(12))];
    assert.deepEqual(cariTumpangTindih(sentuh, orang), []);
    const tumpang = [p("A_pu_1", "A", "pu", t(8), t(10) + 1), p("B_ppu_1", "B", "ppu", t(10), t(12))];
    assert.deepEqual(cariTumpangTindih(tumpang, orang), [{ jenis: "orang", ids: ["A_pu_1", "B_ppu_1"], uid: "u1" }]);
  });

  test("kelas yang sama bertumpuk", () => {
    const daftar = [p("A_pu_1", "A", "pu", t(8), t(10)), p("A_ppu_1", "A", "ppu", t(9), t(11))];
    assert.deepEqual(cariTumpangTindih(daftar, {}), [{ jenis: "kelas", ids: ["A_ppu_1", "A_pu_1"] }]);
  });

  test("kelas berbeda pada jam sama bukan bentrok bila tidak ada orang yang sama", () => {
    const daftar = [p("A_pu_1", "A", "pu", t(8), t(10)), p("B_pu_1", "B", "pu", t(8), t(10))];
    assert.deepEqual(cariTumpangTindih(daftar, { A_pu: ["f1"], B_pu: ["f2"] }), []);
  });

  test("fasilitator satu mapel di kelas A dan B pada jam sama: bentrok orang", () => {
    const daftar = [p("A_pu_1", "A", "pu", t(8), t(10)), p("B_pu_1", "B", "pu", t(9), t(11))];
    const hasil = cariTumpangTindih(daftar, { A_pu: ["fas1", "tentorA"], B_pu: ["fas1", "tentorB"] });
    assert.deepEqual(hasil, [{ jenis: "orang", ids: ["A_pu_1", "B_pu_1"], uid: "fas1" }]);
  });

  test("beberapa orang sama: satu entri per uid, terurut", () => {
    const daftar = [p("A_pu_1", "A", "pu", t(8), t(10)), p("B_pu_1", "B", "pu", t(8), t(10))];
    const hasil = cariTumpangTindih(daftar, { A_pu: ["zz", "aa", "x"], B_pu: ["aa", "zz"] });
    assert.deepEqual(hasil, [
      { jenis: "orang", ids: ["A_pu_1", "B_pu_1"], uid: "aa" },
      { jenis: "orang", ids: ["A_pu_1", "B_pu_1"], uid: "zz" },
    ]);
  });

  test("kelas sama dan orang sama di slot berbeda: dua entri berjenis berbeda, masing-masing sekali", () => {
    const daftar = [p("A_pu_1", "A", "pu", t(8), t(10)), p("A_pk_1", "A", "pk", t(9), t(11))];
    const hasil = cariTumpangTindih(daftar, { A_pu: ["u1"], A_pk: ["u1"] });
    assert.deepEqual(hasil, [
      { jenis: "kelas", ids: ["A_pk_1", "A_pu_1"] },
      { jenis: "orang", ids: ["A_pk_1", "A_pu_1"], uid: "u1" },
    ]);
  });

  test("slot yang sama (fase berbeda bertumpuk) hanya bentrok kelas, bukan orang", () => {
    const daftar = [p("A_pu_1", "A", "pu", t(8), t(10)), p("A_pu_2", "A", "pu", t(9), t(11))];
    assert.deepEqual(cariTumpangTindih(daftar, { A_pu: ["u1"] }), [{ jenis: "kelas", ids: ["A_pu_1", "A_pu_2"] }]);
  });

  test("pertemuan tanpa jadwal diabaikan", () => {
    const daftar = [
      p("A_pu_1", "A", "pu", t(8), t(10)),
      p("A_ppu_1", "A", "ppu", null, null),
      p("A_pk_1", "A", "pk", t(9), null),
      p("A_pm_1", "A", "pm", null, t(9)),
    ];
    assert.deepEqual(cariTumpangTindih(daftar, {}), []);
  });

  test("tiga pertemuan saling bertumpuk: tiga pasangan, masing-masing sekali", () => {
    const daftar = [p("A_pu_1", "A", "pu", t(8), t(11)), p("A_ppu_1", "A", "ppu", t(9), t(12)), p("A_pk_1", "A", "pk", t(10), t(13))];
    const hasil = cariTumpangTindih(daftar, {});
    assert.equal(hasil.length, 3);
    assert.deepEqual(
      hasil.map((h) => h.ids.join("+")),
      ["A_ppu_1+A_pu_1", "A_pk_1+A_ppu_1", "A_pk_1+A_pu_1"].sort(),
    );
  });

  test("hasil tidak bergantung urutan masukan", () => {
    const a = p("A_pu_1", "A", "pu", t(8), t(10));
    const b = p("B_pu_1", "B", "pu", t(9), t(11));
    const c = p("A_ppu_1", "A", "ppu", t(9), t(10));
    const orang = { A_pu: ["f"], B_pu: ["f"] };
    assert.deepEqual(cariTumpangTindih([a, b, c], orang), cariTumpangTindih([c, b, a], orang));
  });

  test("id ganda tidak dilaporkan bentrok dengan dirinya", () => {
    const a = p("A_pu_1", "A", "pu", t(8), t(10));
    assert.deepEqual(cariTumpangTindih([a, { ...a }], { A_pu: ["u"] }), []);
  });

  test("orangPerSlot tidak memuat slot: tidak ada bentrok orang dan tidak error", () => {
    const daftar = [p("A_pu_1", "A", "pu", t(8), t(10)), p("B_pu_1", "B", "pu", t(8), t(10))];
    assert.deepEqual(cariTumpangTindih(daftar, {}), []);
    assert.deepEqual(cariTumpangTindih(daftar, { A_pu: ["u"] }), []);
  });

  test("daftar kosong", () => assert.deepEqual(cariTumpangTindih([], {}), []));

  test("rencana lengkap 42 pertemuan tanpa tumpang tindih tidak menghasilkan peringatan", () => {
    const daftar = [];
    const orang = {};
    for (const [ik, kelas] of ["A", "B"].entries()) {
      for (const [im, mapel] of ["pu", "ppu", "pbm", "pk", "lbi", "lbe", "pm"].entries()) {
        orang[`${kelas}_${mapel}`] = [`tentor-${kelas}-${mapel}`, `fas-${kelas}-${mapel}`];
        for (const fase of [1, 2, 3]) {
          // tiap pertemuan punya jam sendiri (kelas dan mapel menggeser jam), fase menggeser hari
          const mulai = wib("2027-03-01T08:00:00") + (fase - 1) * 14 * HARI + im * 2 * JAM + ik * 20 * JAM;
          daftar.push(p(`${kelas}_${mapel}_${fase}`, kelas, mapel, mulai, mulai + 90 * MENIT));
        }
      }
    }
    assert.equal(daftar.length, 42);
    assert.deepEqual(cariTumpangTindih(daftar, orang), []);
  });
});

describe("jendelaBukaAbsen", () => {
  const mulai = wib("2027-03-05T19:00:00");
  const selesai = wib("2027-03-05T21:00:00");
  const pt = { mulaiMs: mulai, selesaiMs: selesai };
  const sebelum = BATAS.bukaAbsenSebelumMenit * MENIT;
  const sesudah = BATAS.bukaAbsenSesudahMenit * MENIT;

  test("konstanta jendela: 60 menit sebelum, 180 menit sesudah", () => {
    assert.equal(BATAS.bukaAbsenSebelumMenit, 60);
    assert.equal(BATAS.bukaAbsenSesudahMenit, 180);
  });

  test("fasilitator: tepat mulai - 60 menit boleh, 1 ms sebelumnya tidak", () => {
    assert.deepEqual(jendelaBukaAbsen(pt, mulai - sebelum, false), { boleh: true });
    const h = jendelaBukaAbsen(pt, mulai - sebelum - 1, false);
    assert.equal(h.boleh, false);
    assert.equal(h.alasan, "Absen baru bisa dibuka 60 menit sebelum kelas.");
  });

  test("fasilitator: di tengah kelas boleh; tepat selesai + 180 menit boleh, 1 ms sesudahnya tidak", () => {
    assert.equal(jendelaBukaAbsen(pt, mulai + 30 * MENIT, false).boleh, true);
    assert.equal(jendelaBukaAbsen(pt, selesai, false).boleh, true);
    assert.equal(jendelaBukaAbsen(pt, selesai + sesudah, false).boleh, true);
    const h = jendelaBukaAbsen(pt, selesai + sesudah + 1, false);
    assert.equal(h.boleh, false);
    assert.ok(h.alasan);
  });

  test("admin boleh kapan saja bila terjadwal", () => {
    assert.deepEqual(jendelaBukaAbsen(pt, mulai - 10 * HARI, true), { boleh: true });
    assert.deepEqual(jendelaBukaAbsen(pt, selesai + 10 * HARI, true), { boleh: true });
  });

  test("tanpa jadwal ditolak untuk fasilitator dan admin", () => {
    for (const admin of [true, false]) {
      for (const tanpa of [
        { mulaiMs: null, selesaiMs: null },
        { mulaiMs: mulai, selesaiMs: null },
        { mulaiMs: null, selesaiMs: selesai },
      ]) {
        const h = jendelaBukaAbsen(tanpa, mulai, admin);
        assert.equal(h.boleh, false);
        assert.equal(h.alasan, "Jadwal pertemuan belum diatur panitia.");
      }
    }
  });

  test("tengah malam WIB: jendela dihitung dari milidetik, bukan tanggal", () => {
    const malam = { mulaiMs: wib("2027-03-06T00:30:00"), selesaiMs: wib("2027-03-06T02:00:00") };
    assert.equal(jendelaBukaAbsen(malam, wib("2027-03-05T23:30:00"), false).boleh, true);
    assert.equal(jendelaBukaAbsen(malam, wib("2027-03-05T23:29:59"), false).boleh, false);
  });
});

describe("jendelaManual", () => {
  const mulai = wib("2027-03-05T19:00:00");
  const selesai = wib("2027-03-05T21:00:00");
  const pt = { mulaiMs: mulai, selesaiMs: selesai };
  const hari = POIN_BAWAAN.abstrakHari;

  test("fasilitator: tidak sebelum mulai, tepat mulai boleh", () => {
    const h = jendelaManual(pt, mulai - 1, false, hari);
    assert.equal(h.boleh, false);
    assert.ok(h.alasan);
    assert.deepEqual(jendelaManual(pt, mulai, false, hari), { boleh: true });
  });

  test("fasilitator: sampai selesai + abstrakHari hari (inklusif), lewat 1 ms ditolak", () => {
    assert.deepEqual(jendelaManual(pt, selesai + hari * HARI, false, hari), { boleh: true });
    const h = jendelaManual(pt, selesai + hari * HARI + 1, false, hari);
    assert.equal(h.boleh, false);
    assert.ok(h.alasan);
  });

  test("abstrakHari mengikuti pengaturan program", () => {
    assert.equal(jendelaManual(pt, selesai + 3 * HARI, false, 3).boleh, true);
    assert.equal(jendelaManual(pt, selesai + 3 * HARI + 1, false, 3).boleh, false);
    assert.equal(jendelaManual(pt, selesai + 60 * HARI, false, 60).boleh, true);
    assert.equal(jendelaManual(pt, selesai + 60 * HARI + 1, false, 60).boleh, false);
  });

  test("tanpa argumen abstrakHari memakai nilai bawaan 14 hari", () => {
    assert.equal(jendelaManual(pt, selesai + 14 * HARI, false).boleh, true);
    assert.equal(jendelaManual(pt, selesai + 14 * HARI + 1, false).boleh, false);
  });

  test("abstrakHari di luar rentang atau bukan bulat diganti nilai bawaan (jendela tidak bisa diperlebar)", () => {
    for (const buruk of [0, -5, 61, 1000, 1.5, NaN, Infinity, "30", null]) {
      assert.equal(jendelaManual(pt, selesai + 14 * HARI, false, buruk).boleh, true, `buruk=${buruk}`);
      assert.equal(jendelaManual(pt, selesai + 14 * HARI + 1, false, buruk).boleh, false, `buruk=${buruk}`);
    }
  });

  test("admin bebas waktu bila terjadwal, termasuk sebelum mulai", () => {
    assert.deepEqual(jendelaManual(pt, mulai - 100 * HARI, true, hari), { boleh: true });
    assert.deepEqual(jendelaManual(pt, selesai + 1000 * HARI, true, hari), { boleh: true });
  });

  test("tanpa jadwal ditolak untuk semua", () => {
    for (const admin of [true, false]) {
      const h = jendelaManual({ mulaiMs: null, selesaiMs: null }, mulai, admin, hari);
      assert.equal(h.boleh, false);
      assert.equal(h.alasan, "Jadwal pertemuan belum diatur panitia.");
    }
  });
});

describe("absenTerbuka", () => {
  const sampai = wib("2027-03-05T21:00:00");

  test("terbuka bila absenDibuka dan sekarang < absenSampai (eksklusif)", () => {
    assert.equal(absenTerbuka({ absenDibuka: true, absenSampai: sampai }, sampai - 1), true);
    assert.equal(absenTerbuka({ absenDibuka: true, absenSampai: sampai }, sampai), false);
    assert.equal(absenTerbuka({ absenDibuka: true, absenSampai: sampai }, sampai + 1), false);
  });

  test("tidak terbuka bila absenDibuka false walau batas belum lewat", () => {
    assert.equal(absenTerbuka({ absenDibuka: false, absenSampai: sampai }, sampai - 1), false);
  });

  test("absenSampai null tidak terbuka", () => {
    assert.equal(absenTerbuka({ absenDibuka: true, absenSampai: null }, 0), false);
  });

  test("menerima objek ber-toMillis (Timestamp)", () => {
    const stempel = { toMillis: () => sampai };
    assert.equal(absenTerbuka({ absenDibuka: true, absenSampai: stempel }, sampai - 1), true);
    assert.equal(absenTerbuka({ absenDibuka: true, absenSampai: stempel }, sampai), false);
  });

  test("absenDibuka bukan boolean true tidak dianggap terbuka", () => {
    assert.equal(absenTerbuka({ absenDibuka: "true", absenSampai: sampai }, sampai - 1), false);
    assert.equal(absenTerbuka({ absenDibuka: 1, absenSampai: sampai }, sampai - 1), false);
  });
});
