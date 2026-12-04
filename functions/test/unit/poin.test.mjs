// Tes unit poin, skor, dan peringkat (kontrak bagian 4.10, 5, A-30, A-51). Tanpa emulator.
import assert from "node:assert/strict";
import { describe, test } from "node:test";

const P = await import("../../lib/bimbel/poin.js");

const KONFIG = { hadir: 10, lintasKelas: 3, bonusMaks: 5 };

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

describe("poinAbsen", () => {
  test("hadir saja bila tidak lintas; ditambah lintasKelas bila lintas", () => {
    assert.equal(P.poinAbsen(false, KONFIG), 10);
    assert.equal(P.poinAbsen(true, KONFIG), 13);
    assert.equal(P.poinAbsen(true, { hadir: 10, lintasKelas: 0 }), 10);
    assert.equal(P.poinAbsen(false, { hadir: 0, lintasKelas: 100 }), 0);
    assert.equal(P.poinAbsen(true, { hadir: 100, lintasKelas: 100 }), 200);
  });
});

describe("bonusValid", () => {
  test("bilangan bulat 0..bonusMaks diterima", () => {
    for (let n = 0; n <= 5; n++) assert.equal(P.bonusValid(n, KONFIG), n);
    assert.equal(P.bonusValid(50, { bonusMaks: 50 }), 50);
    assert.equal(P.bonusValid(0, { bonusMaks: 0 }), 0);
  });

  test("-0 menjadi 0", () => {
    assert.ok(Object.is(P.bonusValid(-0, KONFIG), 0));
  });

  test("negatif, pecahan, NaN, tak hingga, string, null, tipe lain, dan terlalu besar melempar RangeError", () => {
    for (const v of [-1, -0.5, 0.5, 1.5, 5.0001, NaN, Infinity, -Infinity, "3", "", null, undefined, true, [], {}, 6, 100, 1e9, 2 ** 53]) {
      assert.throws(() => P.bonusValid(v, KONFIG), RangeError, `harus menolak ${String(v)}`);
    }
    assert.throws(() => P.bonusValid(1, { bonusMaks: 0 }), RangeError);
  });

  test("pesan galat memuat batas", () => {
    assert.throws(() => P.bonusValid(9, KONFIG), { message: "Bonus harus bilangan bulat 0 sampai 5." });
  });
});

describe("SKOR_KOSONG", () => {
  test("nol semua dan beku", () => {
    assert.deepEqual(P.SKOR_KOSONG, { hadir: 0, lintas: 0, bonus: 0, abstrak: 0, hadiah: 0, koreksi: 0, poin: 0 });
    assert.ok(Object.isFrozen(P.SKOR_KOSONG));
  });
});

describe("tambahAbsen", () => {
  test("absen biasa", () => {
    assert.deepEqual(P.tambahAbsen(P.SKOR_KOSONG, { poinDasar: 10, lintas: false }), {
      hadir: 1, lintas: 0, bonus: 0, abstrak: 0, hadiah: 0, koreksi: 0, poin: 10,
    });
  });

  test("absen lintas kelas menambah hitung lintas dan poin dasar sudah memuat lintasKelas", () => {
    const s = P.tambahAbsen(P.SKOR_KOSONG, { poinDasar: P.poinAbsen(true, KONFIG), lintas: true });
    assert.deepEqual(s, { hadir: 1, lintas: 1, bonus: 0, abstrak: 0, hadiah: 0, koreksi: 0, poin: 13 });
  });

  test("tidak mengubah masukan dan mempertahankan kolom lain", () => {
    const awal = Object.freeze({ hadir: 2, lintas: 1, bonus: 4, abstrak: 5, hadiah: 0, koreksi: -3, poin: 36 });
    const s = P.tambahAbsen(awal, { poinDasar: 10, lintas: false });
    assert.deepEqual(awal, { hadir: 2, lintas: 1, bonus: 4, abstrak: 5, hadiah: 0, koreksi: -3, poin: 36 });
    assert.deepEqual(s, { hadir: 3, lintas: 1, bonus: 4, abstrak: 5, hadiah: 0, koreksi: -3, poin: 46 });
  });

  test("poinDasar nol sah (hadir bernilai 0); tidak sah melempar", () => {
    assert.equal(P.tambahAbsen(P.SKOR_KOSONG, { poinDasar: 0, lintas: false }).hadir, 1);
    for (const v of [-1, 1.5, NaN, "10", null, undefined]) {
      assert.throws(() => P.tambahAbsen(P.SKOR_KOSONG, { poinDasar: v, lintas: false }), RangeError);
    }
  });
});

describe("ubahBonus", () => {
  const dasar = P.tambahAbsen(P.SKOR_KOSONG, { poinDasar: 10, lintas: false });

  test("naik, turun, sama, dan kembali ke nol", () => {
    const naik = P.ubahBonus(dasar, 0, 4);
    assert.deepEqual(naik, { ...dasar, bonus: 4, poin: 14 });
    const turun = P.ubahBonus(naik, 4, 1);
    assert.deepEqual(turun, { ...dasar, bonus: 1, poin: 11 });
    assert.deepEqual(P.ubahBonus(turun, 1, 1), turun);
    assert.deepEqual(P.ubahBonus(turun, 1, 0), dasar);
  });

  test("idempoten dari selisih: set mutlak dua kali sama dengan sekali", () => {
    const sekali = P.ubahBonus(dasar, 0, 3);
    const lagi = P.ubahBonus(sekali, 3, 3);
    assert.deepEqual(lagi, sekali);
  });

  test("masukan tidak sah melempar; bonus tidak boleh menjadi negatif", () => {
    for (const [l, b] of [[-1, 0], [0, -1], [0.5, 1], [0, 1.5], [NaN, 0], [0, "2"], [null, 0]]) {
      assert.throws(() => P.ubahBonus(dasar, l, b), RangeError);
    }
    assert.throws(() => P.ubahBonus(dasar, 3, 0), RangeError, "lama lebih besar daripada bonus tersimpan");
  });
});

describe("hapusAbsen", () => {
  test("mengembalikan poin dasar dan bonus; hadir dan lintas turun", () => {
    let s = P.SKOR_KOSONG;
    s = P.tambahAbsen(s, { poinDasar: 13, lintas: true });
    s = P.ubahBonus(P.tambahAbsen(s, { poinDasar: 10, lintas: false }), 0, 5);
    assert.deepEqual(s, { hadir: 2, lintas: 1, bonus: 5, abstrak: 0, hadiah: 0, koreksi: 0, poin: 28 });
    s = P.hapusAbsen(s, { poinDasar: 10, poinBonus: 5, lintas: false });
    assert.deepEqual(s, { hadir: 1, lintas: 1, bonus: 0, abstrak: 0, hadiah: 0, koreksi: 0, poin: 13 });
    s = P.hapusAbsen(s, { poinDasar: 13, poinBonus: 0, lintas: true });
    assert.deepEqual(s, P.SKOR_KOSONG);
  });

  test("tambah lalu hapus kembali ke skor semula, termasuk kolom lain", () => {
    const awal = { hadir: 3, lintas: 1, bonus: 2, abstrak: 5, hadiah: 0, koreksi: 7, poin: 44 };
    const s = P.hapusAbsen(
      P.ubahBonus(P.tambahAbsen(awal, { poinDasar: 13, lintas: true }), 0, 4),
      { poinDasar: 13, poinBonus: 4, lintas: true },
    );
    assert.deepEqual(s, awal);
  });

  test("poin boleh menjadi negatif bila koreksi sudah negatif (tanpa klem)", () => {
    let s = P.tambahAbsen(P.SKOR_KOSONG, { poinDasar: 10, lintas: false });
    s = P.tambahKoreksi(s, -10);
    s = P.hapusAbsen(s, { poinDasar: 10, poinBonus: 0, lintas: false });
    assert.deepEqual(s, { hadir: 0, lintas: 0, bonus: 0, abstrak: 0, hadiah: 0, koreksi: -10, poin: -10 });
  });

  test("hasil tidak konsisten (hadir, lintas, atau bonus negatif) melempar RangeError", () => {
    assert.throws(() => P.hapusAbsen(P.SKOR_KOSONG, { poinDasar: 10, poinBonus: 0, lintas: false }), /hadir/);
    const satu = P.tambahAbsen(P.SKOR_KOSONG, { poinDasar: 10, lintas: false });
    assert.throws(() => P.hapusAbsen(satu, { poinDasar: 10, poinBonus: 0, lintas: true }), /lintas/);
    assert.throws(() => P.hapusAbsen(satu, { poinDasar: 10, poinBonus: 2, lintas: false }), /bonus/);
    assert.throws(() => P.hapusAbsen(satu, { poinDasar: -1, poinBonus: 0, lintas: false }), RangeError);
    assert.throws(() => P.hapusAbsen(satu, { poinDasar: 10, poinBonus: NaN, lintas: false }), RangeError);
  });
});

describe("tambahKoreksi", () => {
  const dasar = P.tambahAbsen(P.SKOR_KOSONG, { poinDasar: 10, lintas: false });

  test("positif dan negatif", () => {
    assert.deepEqual(P.tambahKoreksi(dasar, 5), { ...dasar, koreksi: 5, poin: 15 });
    assert.deepEqual(P.tambahKoreksi(dasar, -4), { ...dasar, koreksi: -4, poin: 6 });
  });

  test("hasil tepat nol sah; di bawah nol melempar RangeError dengan pesan jelas", () => {
    assert.deepEqual(P.tambahKoreksi(dasar, -10), { ...dasar, koreksi: -10, poin: 0 });
    assert.throws(() => P.tambahKoreksi(dasar, -11), { name: "RangeError", message: "Koreksi ini membuat poin peserta menjadi negatif." });
    assert.throws(() => P.tambahKoreksi(P.SKOR_KOSONG, -1), RangeError);
  });

  test("koreksi positif selalu boleh, walau skor sudah negatif (hanya koreksi negatif yang dijaga)", () => {
    const negatif = { ...P.SKOR_KOSONG, koreksi: -5, poin: -5 };
    assert.deepEqual(P.tambahKoreksi(negatif, 3), { ...P.SKOR_KOSONG, koreksi: -2, poin: -2 });
    assert.deepEqual(P.tambahKoreksi(negatif, 5), { ...P.SKOR_KOSONG, koreksi: 0, poin: 0 });
    assert.throws(() => P.tambahKoreksi(negatif, -1), RangeError);
  });

  test("delta bukan bilangan bulat melempar", () => {
    for (const v of [0.5, NaN, Infinity, "3", null, undefined]) assert.throws(() => P.tambahKoreksi(dasar, v), RangeError);
  });

  test("tidak mengubah masukan", () => {
    const awal = Object.freeze({ ...dasar });
    P.tambahKoreksi(awal, 3);
    assert.deepEqual(awal, dasar);
  });
});

describe("ubahAbstrak", () => {
  test("diterima, diganti, dan dibatalkan", () => {
    let s = P.tambahAbsen(P.SKOR_KOSONG, { poinDasar: 10, lintas: false });
    s = P.ubahAbstrak(s, 0, 5);
    assert.deepEqual(s, { hadir: 1, lintas: 0, bonus: 0, abstrak: 5, hadiah: 0, koreksi: 0, poin: 15 });
    s = P.ubahAbstrak(s, 5, 8);
    assert.equal(s.abstrak, 8);
    assert.equal(s.poin, 18);
    s = P.ubahAbstrak(s, 8, 0);
    assert.deepEqual(s, { hadir: 1, lintas: 0, bonus: 0, abstrak: 0, hadiah: 0, koreksi: 0, poin: 10 });
  });

  test("masukan tidak sah dan abstrak negatif melempar", () => {
    for (const [l, b] of [[-1, 0], [0, -1], [0.5, 1], [0, NaN], [0, "5"]]) {
      assert.throws(() => P.ubahAbstrak(P.SKOR_KOSONG, l, b), RangeError);
    }
    assert.throws(() => P.ubahAbstrak(P.SKOR_KOSONG, 5, 0), RangeError);
  });
});

describe("ubahHadiah", () => {
  test("diberi, diubah, dan ditarik; kolom lain tetap", () => {
    let s = P.tambahKoreksi(P.tambahAbsen(P.SKOR_KOSONG, { poinDasar: 10, lintas: false }), -3);
    s = P.ubahHadiah(s, 0, 50);
    assert.deepEqual(s, { hadir: 1, lintas: 0, bonus: 0, abstrak: 0, hadiah: 50, koreksi: -3, poin: 57 });
    s = P.ubahHadiah(s, 50, 20);
    assert.deepEqual(s, { hadir: 1, lintas: 0, bonus: 0, abstrak: 0, hadiah: 20, koreksi: -3, poin: 27 });
    assert.deepEqual(P.ubahHadiah(s, 20, 20), s, "nilai sama tidak mengubah apa pun");
    s = P.ubahHadiah(s, 20, 0);
    assert.deepEqual(s, { hadir: 1, lintas: 0, bonus: 0, abstrak: 0, hadiah: 0, koreksi: -3, poin: 7 });
  });

  test("dua kampanye dijumlah", () => {
    const s = P.ubahHadiah(P.ubahHadiah(P.SKOR_KOSONG, 0, 30), 0, 15);
    assert.equal(s.hadiah, 45);
    assert.equal(s.poin, 45);
  });

  test("masukan tidak sah dan hadiah negatif melempar", () => {
    for (const [l, b] of [[-1, 0], [0, -1], [0.5, 1], [0, NaN], [0, "5"], [null, 1]]) {
      assert.throws(() => P.ubahHadiah(P.SKOR_KOSONG, l, b), RangeError);
    }
    assert.throws(() => P.ubahHadiah(P.SKOR_KOSONG, 5, 0), RangeError, "menarik lebih dari yang tersimpan");
  });
});

describe("bangunSkor", () => {
  test("kosong", () => {
    assert.deepEqual(P.bangunSkor({ absen: [], koreksi: [], abstrakDiterima: [] }), P.SKOR_KOSONG);
    assert.deepEqual(P.bangunSkor({ absen: [], koreksi: [], abstrakDiterima: [], hadiah: [] }), P.SKOR_KOSONG);
  });

  test("hadiah ikut dijumlah ke poin", () => {
    const s = P.bangunSkor({ absen: [{ poinDasar: 10, poinBonus: 1, lintas: false }], koreksi: [-4], abstrakDiterima: [5], hadiah: [50, 30] });
    assert.deepEqual(s, { hadir: 1, lintas: 0, bonus: 1, abstrak: 5, hadiah: 80, koreksi: -4, poin: 10 + 1 + 5 + 80 - 4 });
  });

  test("contoh tangan: Σ poinDasar + bonus + abstrak + koreksi", () => {
    const s = P.bangunSkor({
      absen: [
        { poinDasar: 10, poinBonus: 2, lintas: false },
        { poinDasar: 13, poinBonus: 0, lintas: true },
        { poinDasar: 10, poinBonus: 5, lintas: false },
      ],
      koreksi: [20, -7],
      abstrakDiterima: [5, 5],
    });
    assert.deepEqual(s, { hadir: 3, lintas: 1, bonus: 7, abstrak: 10, hadiah: 0, koreksi: 13, poin: 33 + 7 + 10 + 13 });
    assert.equal(s.poin - s.bonus - s.abstrak - s.koreksi, 33, "Σ poinDasar dapat dipulihkan");
  });

  test("jumlah mentah tanpa klem: bisa negatif", () => {
    const s = P.bangunSkor({ absen: [], koreksi: [-5], abstrakDiterima: [] });
    assert.deepEqual(s, { hadir: 0, lintas: 0, bonus: 0, abstrak: 0, hadiah: 0, koreksi: -5, poin: -5 });
  });

  test("tidak mengubah masukan", () => {
    const sumber = Object.freeze({
      absen: Object.freeze([Object.freeze({ poinDasar: 10, poinBonus: 1, lintas: false })]),
      koreksi: Object.freeze([1]),
      abstrakDiterima: Object.freeze([2]),
    });
    assert.deepEqual(P.bangunSkor(sumber), { hadir: 1, lintas: 0, bonus: 1, abstrak: 2, hadiah: 0, koreksi: 1, poin: 14 });
  });
});

describe("invarian: bangunSkor sama dengan hasil bertahap", () => {
  /**
   * Menjalankan urutan acak operasi pada model "database" (daftar absen, koreksi, abstrak) sambil memperbarui skor
   * secara bertahap; di setiap langkah, skor bertahap harus sama dengan bangunSkor(model).
   */
  function jalankan(benih, langkah) {
    const rnd = acak(benih);
    const pilih = (n) => Math.floor(rnd() * n);
    const model = { absen: [], koreksi: [], abstrak: [] };
    let skor = P.SKOR_KOSONG;
    let log = [];
    const bangun = () =>
      P.bangunSkor({ absen: model.absen, koreksi: model.koreksi, abstrakDiterima: model.abstrak });

    for (let i = 0; i < langkah; i++) {
      const aksi = pilih(6);
      if (aksi === 0 || (aksi === 3 && model.absen.length === 0)) {
        const lintas = rnd() < 0.3;
        const konfig = { hadir: pilih(101), lintasKelas: pilih(101) };
        const poinDasar = P.poinAbsen(lintas, konfig);
        model.absen.push({ poinDasar, poinBonus: 0, lintas });
        skor = P.tambahAbsen(skor, { poinDasar, lintas });
        log.push(`absen ${poinDasar} ${lintas}`);
      } else if (aksi === 1 && model.absen.length > 0) {
        const a = model.absen[pilih(model.absen.length)];
        const baru = P.bonusValid(pilih(51), { bonusMaks: 50 });
        skor = P.ubahBonus(skor, a.poinBonus, baru);
        a.poinBonus = baru;
        log.push(`bonus ${baru}`);
      } else if (aksi === 2) {
        const delta = (pilih(2001) - 1000) || 1;
        try {
          skor = P.tambahKoreksi(skor, delta);
          model.koreksi.push(delta);
          log.push(`koreksi ${delta}`);
        } catch (e) {
          assert.ok(e instanceof RangeError);
          assert.ok(delta < 0 && skor.poin + delta < 0, "hanya koreksi negatif yang membuat hasil negatif ditolak");
          log.push(`koreksi-ditolak ${delta}`);
        }
      } else if (aksi === 3) {
        const idx = pilih(model.absen.length);
        const [a] = model.absen.splice(idx, 1);
        skor = P.hapusAbsen(skor, a);
        log.push(`hapus ${a.poinDasar}+${a.poinBonus}`);
      } else if (aksi === 4) {
        const poin = pilih(101);
        model.abstrak.push(poin);
        skor = P.ubahAbstrak(skor, 0, poin);
        log.push(`abstrak+ ${poin}`);
      } else if (aksi === 5 && model.abstrak.length > 0) {
        const idx = pilih(model.abstrak.length);
        const [poin] = model.abstrak.splice(idx, 1);
        skor = P.ubahAbstrak(skor, poin, 0);
        log.push(`abstrak- ${poin}`);
      }
      assert.deepEqual(skor, bangun(), `benih ${benih} langkah ${i}: ${log.slice(-3).join(" | ")}`);
    }
    return { skor, model };
  }

  test("500 urutan acak, 60 langkah masing-masing", () => {
    for (let benih = 1; benih <= 500; benih++) jalankan(benih, 60);
  });

  test("urutan panjang tunggal", () => {
    const { skor, model } = jalankan(987654, 3000);
    assert.equal(skor.hadir, model.absen.length);
    assert.equal(skor.lintas, model.absen.filter((a) => a.lintas).length);
    assert.equal(skor.poin, model.absen.reduce((s, a) => s + a.poinDasar + a.poinBonus, 0) + skor.abstrak + skor.koreksi);
  });

  test("bangunSkor tidak bergantung pada urutan absen", () => {
    const rnd = acak(42);
    const absen = Array.from({ length: 40 }, () => ({ poinDasar: Math.floor(rnd() * 100), poinBonus: Math.floor(rnd() * 50), lintas: rnd() < 0.5 }));
    const koreksi = Array.from({ length: 10 }, () => Math.floor(rnd() * 200) - 100);
    const abstrakDiterima = [5, 5, 7];
    const asli = P.bangunSkor({ absen, koreksi, abstrakDiterima });
    const terbalik = P.bangunSkor({ absen: [...absen].reverse(), koreksi: [...koreksi].reverse(), abstrakDiterima: [...abstrakDiterima].reverse() });
    assert.deepEqual(terbalik, asli);
  });
});

const baris = (nama, poin, hadir, uid = nama.toLowerCase()) => ({ uid, nama, poin, hadir });

describe("urutkanPapan", () => {
  test("poin menurun, hadir menurun, nama menaik", () => {
    const daftar = [
      baris("Budi", 20, 2),
      baris("Citra", 30, 3),
      baris("Andi", 20, 2),
      baris("Dewi", 20, 3),
      baris("Eko", 30, 1),
    ];
    assert.deepEqual(P.urutkanPapan(daftar).map((b) => b.nama), ["Citra", "Eko", "Dewi", "Andi", "Budi"]);
  });

  test("nama tanpa beda huruf besar-kecil, dan deterministik bila identik", () => {
    const daftar = [baris("budi", 1, 1, "u2"), baris("Andi", 1, 1, "u1"), baris("citra", 1, 1, "u3"), baris("Budi", 1, 1, "u4")];
    assert.deepEqual(P.urutkanPapan(daftar).map((b) => b.nama), ["Andi", "Budi", "budi", "citra"]);
  });

  test("tidak mengubah masukan; mempertahankan kolom tambahan", () => {
    const daftar = Object.freeze([Object.freeze(baris("B", 1, 1)), Object.freeze(baris("A", 2, 1))]);
    const hasil = P.urutkanPapan(daftar);
    assert.deepEqual(hasil.map((b) => b.uid), ["a", "b"]);
    assert.deepEqual(daftar.map((b) => b.uid), ["b", "a"]);
  });

  test("poin negatif dan daftar kosong", () => {
    assert.deepEqual(P.urutkanPapan([]), []);
    assert.deepEqual(P.urutkanPapan([baris("A", -5, 0), baris("B", 0, 0), baris("C", -10, 1)]).map((b) => b.nama), ["B", "A", "C"]);
  });
});

describe("hitungPeringkat", () => {
  test("peringkat kompetisi standar 1, 2, 2, 4", () => {
    const hasil = P.hitungPeringkat([
      baris("D", 5, 1),
      baris("A", 30, 3),
      baris("B", 20, 2),
      baris("C", 20, 2),
    ]);
    assert.deepEqual(hasil.map((b) => [b.nama, b.peringkat]), [["A", 1], ["B", 2], ["C", 2], ["D", 4]]);
  });

  test("poin sama tetapi hadir berbeda tetap seri; hadir hanya mengatur urutan tampil (A-61)", () => {
    const hasil = P.hitungPeringkat([baris("A", 20, 1), baris("B", 20, 2)]);
    assert.deepEqual(hasil.map((b) => [b.nama, b.peringkat]), [["B", 1], ["A", 1]]);
  });

  test("seri banyak: 1, 1, 1, 4, 4, 6", () => {
    const hasil = P.hitungPeringkat([
      baris("A", 9, 1), baris("B", 9, 1), baris("C", 9, 1),
      baris("D", 5, 1), baris("E", 5, 1), baris("F", 1, 1),
    ]);
    assert.deepEqual(hasil.map((b) => b.peringkat), [1, 1, 1, 4, 4, 6]);
  });

  test("semua seri, satu orang, dan kosong", () => {
    assert.deepEqual(P.hitungPeringkat([baris("A", 1, 1), baris("B", 1, 1)]).map((b) => b.peringkat), [1, 1]);
    assert.deepEqual(P.hitungPeringkat([baris("A", 1, 1)]).map((b) => b.peringkat), [1]);
    assert.deepEqual(P.hitungPeringkat([]), []);
  });

  test("urutan hasil mengikuti urutkanPapan dan masukan tidak berubah", () => {
    const daftar = Object.freeze([baris("B", 1, 1), baris("A", 2, 1), baris("C", 1, 1)]);
    const hasil = P.hitungPeringkat(daftar);
    assert.deepEqual(hasil.map((b) => b.nama), P.urutkanPapan(daftar).map((b) => b.nama));
    assert.equal("peringkat" in daftar[0], false);
  });

  test("sifat acak: peringkat = 1 + jumlah baris ber-poin lebih besar (sama dengan peringkat server)", () => {
    const rnd = acak(7);
    for (let uji = 0; uji < 100; uji++) {
      const n = 1 + Math.floor(rnd() * 40);
      const daftar = Array.from({ length: n }, (_, i) => baris(`N${i}`, Math.floor(rnd() * 5) * 5 - 5, Math.floor(rnd() * 3)));
      for (const b of P.hitungPeringkat(daftar)) {
        const lebihTinggi = daftar.filter((x) => x.poin > b.poin).length;
        assert.equal(b.peringkat, lebihTinggi + 1);
      }
    }
  });
});

describe("peringkatSendiri", () => {
  test("peringkat uid, termasuk seri", () => {
    const daftar = [baris("A", 30, 3), baris("B", 20, 2), baris("C", 20, 2), baris("D", 5, 1)];
    assert.equal(P.peringkatSendiri(daftar, "a"), 1);
    assert.equal(P.peringkatSendiri(daftar, "b"), 2);
    assert.equal(P.peringkatSendiri(daftar, "c"), 2);
    assert.equal(P.peringkatSendiri(daftar, "d"), 4);
  });

  test("uid tidak ada di daftar belum penuh: null", () => {
    assert.equal(P.peringkatSendiri([baris("A", 1, 1)], "x"), null);
    assert.equal(P.peringkatSendiri([], "x"), null);
  });

  function daftarBesar(n) {
    // peringkat i+1 untuk uid "u{i}" (poin menurun tanpa seri)
    return Array.from({ length: n }, (_, i) => baris(`N${String(i).padStart(4, "0")}`, 10_000 - i, 1, `u${i}`));
  }

  test("batas 300: peringkat 300 masih angka, 301 menjadi '300+'", () => {
    const daftar = daftarBesar(400);
    assert.equal(P.peringkatSendiri(daftar, "u0"), 1);
    assert.equal(P.peringkatSendiri(daftar, "u299"), 300);
    assert.equal(P.peringkatSendiri(daftar, "u300"), "300+");
    assert.equal(P.peringkatSendiri(daftar, "u399"), "300+");
  });

  test("daftar terpotong 300 dan uid tidak ada: '300+'; tepat 299 dan tidak ada: null", () => {
    assert.equal(P.peringkatSendiri(daftarBesar(300), "tidak-ada"), "300+");
    assert.equal(P.peringkatSendiri(daftarBesar(299), "tidak-ada"), null);
    assert.equal(P.peringkatSendiri(daftarBesar(300), "u299"), 300);
  });

  test("seri di perbatasan: semua yang seri di peringkat 300 tetap 300", () => {
    const daftar = [...daftarBesar(299), baris("Z1", 1, 1, "z1"), baris("Z2", 1, 1, "z2")];
    assert.equal(P.peringkatSendiri(daftar, "z1"), 300);
    assert.equal(P.peringkatSendiri(daftar, "z2"), 300);
  });
});
