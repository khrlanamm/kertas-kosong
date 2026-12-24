// Tes struktur program bimbel (kontrak bagian 3, 4.6, 8.3). Modul murni, tanpa emulator.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { describe, test } from "node:test";
import { fileURLToPath } from "node:url";

import {
  periksaStruktur,
  periksaStrukturPerBagian,
  perubahanStruktur,
  rencanaPertemuan,
  rentangFaseMs,
} from "../../lib/bimbel/struktur.js";
import { awalHariWibMs, pertemuanDalamFase, periksaBentukDokumen } from "../../lib/bimbel/skema.js";

const here = dirname(fileURLToPath(import.meta.url));
const fixture = JSON.parse(readFileSync(join(resolve(here, "../.."), "test/fixtures/bimbel/program.json"), "utf8"));

const MAPEL_7 = [
  { id: "pu", nama: "Penalaran Umum", singkatan: "PU" },
  { id: "ppu", nama: "Pengetahuan dan Pemahaman Umum", singkatan: "PPU" },
  { id: "pbm", nama: "Pemahaman Bacaan dan Menulis", singkatan: "PBM" },
  { id: "pk", nama: "Pengetahuan Kuantitatif", singkatan: "PK" },
  { id: "lbi", nama: "Literasi dalam Bahasa Indonesia", singkatan: "LBI" },
  { id: "lbe", nama: "Literasi dalam Bahasa Inggris", singkatan: "LBE" },
  { id: "pm", nama: "Penalaran Matematika", singkatan: "PM" },
];

const mapelN = (n) => Array.from({ length: n }, (_, i) => ({ id: `m${i + 1}`, nama: `Mapel ${i + 1}`, singkatan: `M${i + 1}` }));
const kelasN = (n) => Array.from({ length: n }, (_, i) => String.fromCharCode(65 + i));
/** Fase berurutan, tiap fase 7 hari, mulai 2027-03-01. */
const faseN = (n) =>
  Array.from({ length: n }, (_, i) => {
    const mulai = new Date(Date.UTC(2027, 2, 1 + i * 7));
    const selesai = new Date(Date.UTC(2027, 2, 7 + i * 7));
    return { no: i + 1, nama: `Fase ${i + 1}`, mulai: mulai.toISOString().slice(0, 10), selesai: selesai.toISOString().slice(0, 10) };
  });

const dasar = () => ({ kelas: ["A", "B"], mapel: structuredClone(MAPEL_7), fase: faseN(3) });
const ubah = (f) => {
  const s = dasar();
  f(s);
  return s;
};
const galatDari = (s) => {
  const h = periksaStruktur(s);
  assert.equal(h.ok, false, "seharusnya ditolak");
  return h.galat;
};
const adaPesan = (galat, potongan) =>
  assert.ok(galat.some((g) => g.includes(potongan)), `tidak ada "${potongan}" di ${JSON.stringify(galat)}`);

describe("periksaStruktur: bentuk sah", () => {
  test("struktur rencana 2 x 7 x 3 sah dan hasilnya salinan bersih", () => {
    const masukan = dasar();
    const h = periksaStruktur(masukan);
    assert.equal(h.ok, true);
    assert.deepEqual(h.data, masukan);
    assert.notEqual(h.data.kelas, masukan.kelas);
    assert.notEqual(h.data.mapel[0], masukan.mapel[0]);
  });

  test("struktur dari fixture program sah", () => {
    const { kelas, mapel, fase } = fixture.sah[0].data;
    assert.equal(periksaStruktur({ kelas, mapel, fase }).ok, true);
  });

  test("daftar kosong dibolehkan (draf); kesiapan yang menolaknya", () => {
    assert.equal(periksaStruktur({ kelas: [], mapel: [], fase: [] }).ok, true);
  });

  test("batas persis: 4 kelas, 10 mapel, 12 fase, 100 pertemuan, 40 slot", () => {
    assert.equal(periksaStruktur({ kelas: kelasN(4), mapel: mapelN(10), fase: faseN(2) }).ok, true); // 80, slot 40
    assert.equal(periksaStruktur({ kelas: kelasN(4), mapel: mapelN(5), fase: faseN(5) }).ok, true); // tepat 100
    assert.equal(periksaStruktur({ kelas: kelasN(1), mapel: mapelN(1), fase: faseN(12) }).ok, true);
    assert.equal(periksaStruktur({ kelas: kelasN(1), mapel: mapelN(10), fase: faseN(10) }).ok, true); // tepat 100
  });
});

describe("periksaStruktur: kelas", () => {
  test("bukan larik", () => adaPesan(galatDari({ ...dasar(), kelas: "A" }), "Daftar kelas harus berupa larik"));

  test("kelas dobel", () => adaPesan(galatDari(ubah((s) => (s.kelas = ["A", "B", "A"]))), "Kelas A muncul lebih dari sekali"));

  test("kelas berbeda huruf besar-kecil dianggap berbeda (id dokumen peka huruf)", () => {
    assert.equal(periksaStruktur({ ...dasar(), kelas: ["A", "a"] }).ok, true);
  });

  test("id kelas tidak sah", () => {
    for (const buruk of ["", "A_1", "A B", "ABCDEFGHIJK", "A-1", "Á", 7, null, undefined, {}]) {
      adaPesan(galatDari(ubah((s) => (s.kelas = ["A", buruk]))), "Kelas ke-2 tidak sah");
    }
    assert.equal(periksaStruktur({ ...dasar(), kelas: ["ABCDEFGHIJ"] }).ok, true); // 10 karakter sah
  });

  test("lebih dari 4 kelas", () => adaPesan(galatDari({ kelas: kelasN(5), mapel: mapelN(1), fase: faseN(1) }), "Kelas maksimal 4"));
});

describe("periksaStruktur: mapel", () => {
  test("bukan larik dan bukan objek", () => {
    adaPesan(galatDari({ ...dasar(), mapel: {} }), "Daftar mapel harus berupa larik");
    adaPesan(galatDari(ubah((s) => (s.mapel = ["pu"]))), "Mapel ke-1 harus berupa objek");
  });

  test("mapel dobel", () => {
    adaPesan(galatDari(ubah((s) => s.mapel.push({ id: "pu", nama: "Lagi", singkatan: "L" }))), "Mapel pu muncul lebih dari sekali");
  });

  test("id mapel tidak sah", () => {
    for (const buruk of ["PU", "p_u", "", "a".repeat(13), "p u", 1]) {
      adaPesan(galatDari(ubah((s) => (s.mapel[0].id = buruk))), "Mapel ke-1: id tidak sah");
    }
    assert.equal(periksaStruktur(ubah((s) => (s.mapel[0].id = "a".repeat(12)))).ok, true);
  });

  test("batas panjang nama (100) dan singkatan (12)", () => {
    assert.equal(periksaStruktur(ubah((s) => (s.mapel[0].nama = "x".repeat(100)))).ok, true);
    adaPesan(galatDari(ubah((s) => (s.mapel[0].nama = "x".repeat(101)))), "nama harus 1 sampai 100");
    adaPesan(galatDari(ubah((s) => (s.mapel[0].nama = ""))), "nama harus");
    adaPesan(galatDari(ubah((s) => (s.mapel[0].nama = 5))), "nama harus");
    assert.equal(periksaStruktur(ubah((s) => (s.mapel[0].singkatan = "x".repeat(12)))).ok, true);
    adaPesan(galatDari(ubah((s) => (s.mapel[0].singkatan = "x".repeat(13)))), "singkatan harus 1 sampai 12");
    adaPesan(galatDari(ubah((s) => (s.mapel[0].singkatan = ""))), "singkatan harus");
  });

  test("kolom tak dikenal ditolak", () => {
    adaPesan(galatDari(ubah((s) => (s.mapel[0].warna = "merah"))), "kolom warna tidak dikenal");
  });

  test("lebih dari 10 mapel", () => adaPesan(galatDari({ kelas: ["A"], mapel: mapelN(11), fase: faseN(1) }), "Mapel maksimal 10"));
});

describe("periksaStruktur: fase", () => {
  test("bukan larik dan bukan objek", () => {
    adaPesan(galatDari({ ...dasar(), fase: null }), "Daftar fase harus berupa larik");
    adaPesan(galatDari(ubah((s) => (s.fase = [1]))), "Fase ke-1 harus berupa objek");
  });

  test("nomor harus berurutan dari 1", () => {
    adaPesan(galatDari(ubah((s) => (s.fase[0].no = 2))), "nomor harus 1");
    adaPesan(galatDari(ubah((s) => (s.fase[2].no = 4))), "nomor harus 3");
    adaPesan(galatDari(ubah((s) => (s.fase[1].no = 1))), "nomor harus 2");
    adaPesan(galatDari(ubah((s) => (s.fase[1].no = 2.5))), "nomor harus 2");
    adaPesan(galatDari(ubah((s) => (s.fase[1].no = "2"))), "nomor harus 2");
  });

  test("maksimal 12 fase", () => {
    adaPesan(galatDari({ kelas: ["A"], mapel: mapelN(1), fase: faseN(13) }), "Fase maksimal 12");
  });

  test("tanggal harus benar-benar ada", () => {
    const buruk = ["2027-02-30", "2027-02-29", "2027-13-01", "2027-00-10", "2027-04-31", "2027-3-1", "27-03-01", "2027/03/01", "", null, 20270301, "0000-01-01"];
    for (const b of buruk) {
      adaPesan(galatDari(ubah((s) => (s.fase[0].mulai = b))), "Fase ke-1: tanggal mulai tidak sah");
      adaPesan(galatDari(ubah((s) => (s.fase[2].selesai = b))), "Fase ke-3: tanggal selesai tidak sah");
    }
  });

  test("tahun kabisat: 29 Februari hanya di tahun kabisat", () => {
    const fase = (mulai, selesai) => ({ kelas: ["A"], mapel: mapelN(1), fase: [{ no: 1, nama: "F", mulai, selesai }] });
    assert.equal(periksaStruktur(fase("2028-02-29", "2028-02-29")).ok, true); // kabisat
    assert.equal(periksaStruktur(fase("2000-02-29", "2000-03-01")).ok, true); // kelipatan 400
    assert.equal(periksaStruktur(fase("2027-02-29", "2027-03-01")).ok, false);
    assert.equal(periksaStruktur(fase("2100-02-29", "2100-03-01")).ok, false); // kelipatan 100 bukan 400
    assert.equal(periksaStruktur(fase("2028-02-30", "2028-03-01")).ok, false);
  });

  test("mulai harus sebelum atau sama dengan selesai", () => {
    adaPesan(
      galatDari(ubah((s) => ((s.fase[0].mulai = "2027-03-10"), (s.fase[0].selesai = "2027-03-09")))),
      "tanggal mulai tidak boleh setelah tanggal selesai",
    );
    const sehari = ubah((s) => (s.fase = [{ no: 1, nama: "Satu hari", mulai: "2027-03-01", selesai: "2027-03-01" }]));
    assert.equal(periksaStruktur(sehari).ok, true);
  });

  test("fase bertumpuk ditolak, bersebelahan sah", () => {
    // fase 2 mulai di hari selesai fase 1
    adaPesan(galatDari(ubah((s) => (s.fase[1].mulai = s.fase[0].selesai))), "Fase ke-2 tumpang tindih dengan fase ke-1");
    // fase 2 mulai sebelum fase 1 selesai
    adaPesan(galatDari(ubah((s) => (s.fase[1].mulai = "2027-03-03"))), "tumpang tindih");
    // fase 2 mulai sehari setelah fase 1 selesai: sah
    assert.equal(periksaStruktur(ubah((s) => (s.fase[1].mulai = "2027-03-08"))).ok, true);
  });

  test("fase terbalik (urutan tanggal mundur) ditolak", () => {
    const terbalik = ubah((s) => (s.fase = [s.fase[2], s.fase[1], s.fase[0]].map((f, i) => ({ ...f, no: i + 1 }))));
    adaPesan(galatDari(terbalik), "tumpang tindih");
  });

  test("fase yang melompat jauh tetapi urut sah", () => {
    const loncat = ubah((s) => (s.fase[2] = { no: 3, nama: "Fase 3", mulai: "2028-01-01", selesai: "2028-01-07" }));
    assert.equal(periksaStruktur(loncat).ok, true);
  });

  test("nama fase 1..60", () => {
    assert.equal(periksaStruktur(ubah((s) => (s.fase[0].nama = "x".repeat(60)))).ok, true);
    adaPesan(galatDari(ubah((s) => (s.fase[0].nama = "x".repeat(61)))), "nama harus 1 sampai 60");
    adaPesan(galatDari(ubah((s) => (s.fase[0].nama = ""))), "nama harus");
  });

  test("kolom tak dikenal ditolak", () => {
    adaPesan(galatDari(ubah((s) => (s.fase[0].libur = true))), "kolom libur tidak dikenal");
  });
});

describe("periksaStruktur: batas gabungan", () => {
  test("kelas x mapel x fase maksimal 100", () => {
    adaPesan(galatDari({ kelas: kelasN(4), mapel: mapelN(10), fase: faseN(3) }), "menghasilkan 120 pertemuan; maksimal 100");
    adaPesan(galatDari({ kelas: kelasN(4), mapel: mapelN(5), fase: faseN(6) }), "menghasilkan 120 pertemuan");
    assert.equal(periksaStruktur({ kelas: kelasN(4), mapel: mapelN(5), fase: faseN(5) }).ok, true);
  });

  test("kelas x mapel maksimal 40 slot (selalu terjaga oleh batas 4 x 10)", () => {
    assert.equal(periksaStruktur({ kelas: kelasN(4), mapel: mapelN(10), fase: faseN(1) }).ok, true);
  });

  test("galat dikelompokkan per bagian", () => {
    const { galat, data } = periksaStrukturPerBagian({ kelas: ["A", "A"], mapel: [], fase: faseN(1) });
    assert.equal(data, null);
    assert.equal(galat.kelas.length, 1);
    assert.equal(galat.mapel.length, 0);
    assert.equal(galat.fase.length, 0);
    assert.equal(galat.batas.length, 0);
  });
});

describe("periksaStruktur selaras dengan periksaBentukDokumen('program')", () => {
  function hidrasi(x) {
    if (Array.isArray(x)) return x.map(hidrasi);
    if (x && typeof x === "object") {
      const kunci = Object.keys(x);
      if (kunci.length === 1 && kunci[0] === "_t") {
        const ms = Date.parse(x._t);
        return { toMillis: () => ms };
      }
      return Object.fromEntries(kunci.map((k) => [k, hidrasi(x[k])]));
    }
    return x;
  }
  const programDasar = hidrasi(fixture.sah[0].data);

  function lewatSkema(struktur) {
    const program = { ...programDasar, ...structuredClone(struktur), berakhir: 4_000_000_000_000 };
    return periksaBentukDokumen("program", program, "prog-uji");
  }

  const kasus = {
    "rencana 2x7x3": dasar(),
    kosong: { kelas: [], mapel: [], fase: [] },
    "4x10x2": { kelas: kelasN(4), mapel: mapelN(10), fase: faseN(2) },
    "4x5x5 (100)": { kelas: kelasN(4), mapel: mapelN(5), fase: faseN(5) },
    "4x5x6 (120)": { kelas: kelasN(4), mapel: mapelN(5), fase: faseN(6) },
    "4x10x3 (120)": { kelas: kelasN(4), mapel: mapelN(10), fase: faseN(3) },
    "1x10x10 (100)": { kelas: kelasN(1), mapel: mapelN(10), fase: faseN(10) },
    "1x10x11 (110)": { kelas: kelasN(1), mapel: mapelN(10), fase: faseN(11) },
    "5 kelas": { kelas: kelasN(5), mapel: mapelN(1), fase: faseN(1) },
    "11 mapel": { kelas: kelasN(1), mapel: mapelN(11), fase: faseN(1) },
    "12 fase": { kelas: kelasN(1), mapel: mapelN(1), fase: faseN(12) },
    "13 fase": { kelas: kelasN(1), mapel: mapelN(1), fase: faseN(13) },
    "kelas dobel": ubah((s) => (s.kelas = ["A", "A"])),
    "kelas underscore": ubah((s) => (s.kelas = ["A_1"])),
    "kelas 11 karakter": ubah((s) => (s.kelas = ["ABCDEFGHIJK"])),
    "mapel dobel": ubah((s) => s.mapel.push({ ...s.mapel[0] })),
    "mapel id kapital": ubah((s) => (s.mapel[0].id = "PU")),
    "mapel nama 100": ubah((s) => (s.mapel[0].nama = "x".repeat(100))),
    "mapel nama 101": ubah((s) => (s.mapel[0].nama = "x".repeat(101))),
    "mapel nama kosong": ubah((s) => (s.mapel[0].nama = "")),
    "mapel singkatan 12": ubah((s) => (s.mapel[0].singkatan = "x".repeat(12))),
    "mapel singkatan 13": ubah((s) => (s.mapel[0].singkatan = "x".repeat(13))),
    "mapel kolom asing": ubah((s) => (s.mapel[0].x = 1)),
    "fase nomor loncat": ubah((s) => (s.fase[2].no = 4)),
    "fase nomor desimal": ubah((s) => (s.fase[1].no = 2.5)),
    "fase 30 Februari": ubah((s) => (s.fase[0].mulai = "2027-02-30")),
    "fase 29 Februari kabisat": ubah((s) => (s.fase = [{ no: 1, nama: "K", mulai: "2028-02-29", selesai: "2028-03-02" }])),
    "fase 29 Februari bukan kabisat": ubah((s) => (s.fase = [{ no: 1, nama: "K", mulai: "2027-02-29", selesai: "2027-03-02" }])),
    "fase mulai > selesai": ubah((s) => (s.fase[1].mulai = "2027-03-30")),
    "fase bertumpuk sehari": ubah((s) => (s.fase[1].mulai = s.fase[0].selesai)),
    "fase bertumpuk": ubah((s) => (s.fase[1].mulai = "2027-03-03")),
    "fase bersebelahan": ubah((s) => (s.fase[1].mulai = "2027-03-08")),
    "fase terbalik": ubah((s) => (s.fase = [s.fase[1], s.fase[0]].map((f, i) => ({ ...f, no: i + 1 })))),
    "fase nama 60": ubah((s) => (s.fase[0].nama = "x".repeat(60))),
    "fase nama 61": ubah((s) => (s.fase[0].nama = "x".repeat(61))),
    "fase kolom asing": ubah((s) => (s.fase[0].libur = true)),
    "fase satu hari": ubah((s) => (s.fase = [{ no: 1, nama: "S", mulai: "2027-03-01", selesai: "2027-03-01" }])),
  };

  for (const [nama, struktur] of Object.entries(kasus)) {
    test(nama, () => {
      const galatSkema = lewatSkema(struktur);
      const h = periksaStruktur(struktur);
      assert.equal(h.ok, galatSkema.length === 0, `skema: ${JSON.stringify(galatSkema)}; struktur: ${JSON.stringify(h.galat ?? [])}`);
    });
  }

  test("program fixture utuh sah di kedua pemeriksa", () => {
    assert.deepEqual(periksaBentukDokumen("program", programDasar, "prog-uji"), []);
    const { kelas, mapel, fase } = programDasar;
    assert.equal(periksaStruktur({ kelas, mapel, fase }).ok, true);
  });
});

describe("rencanaPertemuan", () => {
  test("2 kelas x 7 mapel x 3 fase = 42 pertemuan dan 14 slot, terurut", () => {
    const h = periksaStruktur(dasar());
    const rencana = rencanaPertemuan(h.data);
    assert.equal(rencana.length, 42);
    assert.equal(new Set(rencana.map((p) => p.id)).size, 42);
    assert.equal(new Set(rencana.map((p) => p.slotId)).size, 14);
    assert.deepEqual(rencana[0], { id: "A_pu_1", slotId: "A_pu", kelas: "A", mapel: "pu", fase: 1 });
    assert.deepEqual(rencana[1], { id: "A_pu_2", slotId: "A_pu", kelas: "A", mapel: "pu", fase: 2 });
    assert.deepEqual(rencana[3], { id: "A_ppu_1", slotId: "A_ppu", kelas: "A", mapel: "ppu", fase: 1 });
    assert.deepEqual(rencana[21], { id: "B_pu_1", slotId: "B_pu", kelas: "B", mapel: "pu", fase: 1 });
    assert.deepEqual(rencana[41], { id: "B_pm_3", slotId: "B_pm", kelas: "B", mapel: "pm", fase: 3 });
  });

  test("struktur kosong tidak menghasilkan pertemuan", () => {
    assert.deepEqual(rencanaPertemuan({ kelas: [], mapel: MAPEL_7, fase: faseN(3) }), []);
    assert.deepEqual(rencanaPertemuan({ kelas: ["A"], mapel: MAPEL_7, fase: [] }), []);
  });

  test("sesuai fixture program: id dan jumlah", () => {
    const { kelas, mapel, fase } = fixture.sah[0].data;
    assert.equal(rencanaPertemuan({ kelas, mapel, fase }).length, 42);
  });
});

describe("rentangFaseMs", () => {
  const fase = { mulai: "2027-03-01", selesai: "2027-03-14" };

  test("dari 00:00 WIB hari mulai sampai 00:00 WIB sehari setelah selesai", () => {
    const { dariMs, sampaiMs } = rentangFaseMs(fase);
    assert.equal(dariMs, Date.parse("2027-02-28T17:00:00Z"));
    assert.equal(sampaiMs, Date.parse("2027-03-14T17:00:00Z"));
    assert.equal(dariMs, awalHariWibMs("2027-03-01"));
  });

  test("hari pertama 00:00 WIB tepat sah, 1 ms sebelumnya tidak", () => {
    const { dariMs, sampaiMs } = rentangFaseMs(fase);
    const jam = 3600_000;
    assert.equal(pertemuanDalamFase(fase, dariMs, dariMs + jam), true);
    assert.equal(pertemuanDalamFase(fase, dariMs - 1, dariMs + jam), false);
    assert.equal(pertemuanDalamFase(fase, sampaiMs - jam, sampaiMs), true);
    assert.equal(pertemuanDalamFase(fase, sampaiMs - jam, sampaiMs + 1), false);
  });

  test("bergeser benar melewati akhir bulan, tahun, dan 29 Februari", () => {
    assert.equal(rentangFaseMs({ mulai: "2027-12-31", selesai: "2027-12-31" }).sampaiMs, Date.parse("2027-12-31T17:00:00Z"));
    assert.equal(rentangFaseMs({ mulai: "2028-02-28", selesai: "2028-02-28" }).sampaiMs, Date.parse("2028-02-28T17:00:00Z"));
    assert.equal(rentangFaseMs({ mulai: "2028-02-29", selesai: "2028-02-29" }).sampaiMs, Date.parse("2028-02-29T17:00:00Z"));
    assert.equal(rentangFaseMs({ mulai: "2028-02-28", selesai: "2028-02-29" }).sampaiMs, Date.parse("2028-02-29T17:00:00Z"));
    assert.equal(rentangFaseMs({ mulai: "2027-02-28", selesai: "2027-02-28" }).sampaiMs, Date.parse("2027-02-28T17:00:00Z"));
    // sehari penuh: dari ke sampai tepat 24 jam
    const satuHari = rentangFaseMs({ mulai: "2028-02-29", selesai: "2028-02-29" });
    assert.equal(satuHari.sampaiMs - satuHari.dariMs, 24 * 3600_000);
  });

  test("selalu sama dengan pertemuanDalamFase di sekitar kedua batas", () => {
    const { dariMs, sampaiMs } = rentangFaseMs(fase);
    for (const d of [-60_000, -1, 0, 1, 60_000]) {
      for (const e of [-60_000, -1, 0, 1, 60_000]) {
        const mulai = dariMs + d;
        const selesai = sampaiMs + e;
        assert.equal(pertemuanDalamFase(fase, mulai, selesai), mulai >= dariMs && selesai <= sampaiMs);
      }
    }
  });
});

describe("perubahanStruktur", () => {
  const lama = () => periksaStruktur(dasar()).data;
  const baruDari = (f) => {
    const h = periksaStruktur(ubah(f));
    assert.equal(h.ok, true, JSON.stringify(h.galat));
    return h.data;
  };
  const semuaKosong = () => true;
  const tidakAdaKosong = () => false;

  test("tanpa perubahan: tidak ada tambah, hapus, tertahan", () => {
    const h = perubahanStruktur(lama(), lama(), tidakAdaKosong);
    assert.deepEqual(h, { ok: true, tambah: [], hapus: [], tertahan: [] });
  });

  test("penambahan selalu boleh walau semua pertemuan lama berisi", () => {
    const baru = baruDari((s) => {
      s.kelas.push("C");
      s.mapel.push({ id: "ing", nama: "Inggris", singkatan: "ING" });
      s.fase.push({ no: 4, nama: "Fase 4", mulai: "2027-04-01", selesai: "2027-04-07" });
    });
    const h = perubahanStruktur(lama(), baru, tidakAdaKosong);
    assert.equal(h.ok, true);
    assert.deepEqual(h.hapus, []);
    assert.deepEqual(h.tertahan, []);
    // 3 x 8 x 4 = 96 total, 42 lama
    assert.equal(h.tambah.length, 96 - 42);
    assert.ok(h.tambah.includes("C_pu_1"));
    assert.ok(h.tambah.includes("A_ing_1"));
    assert.ok(h.tambah.includes("A_pu_4"));
    assert.ok(!h.tambah.includes("A_pu_1"));
  });

  test("menambah satu fase menambah 14 pertemuan, urut sesuai rencana", () => {
    const baru = baruDari((s) => s.fase.push({ no: 4, nama: "Fase 4", mulai: "2027-04-01", selesai: "2027-04-07" }));
    const h = perubahanStruktur(lama(), baru, tidakAdaKosong);
    assert.equal(h.tambah.length, 14);
    assert.equal(h.tambah[0], "A_pu_4");
    assert.equal(h.tambah[13], "B_pm_4");
  });

  test("hapus kelas yang semua pertemuannya kosong", () => {
    const baru = baruDari((s) => (s.kelas = ["A"]));
    const diminta = [];
    const h = perubahanStruktur(lama(), baru, (id) => (diminta.push(id), true));
    assert.equal(h.ok, true);
    assert.equal(h.hapus.length, 21);
    assert.ok(h.hapus.every((id) => id.startsWith("B_")));
    assert.deepEqual(h.tambah, []);
    assert.deepEqual(h.tertahan, []);
    assert.equal(diminta.length, 21, "hanya pertemuan yang hilang yang ditanyakan");
  });

  test("hapus kelas yang punya satu pertemuan berisi ditolak dan tidak ada yang diterapkan", () => {
    const baru = baruDari((s) => (s.kelas = ["A"]));
    const h = perubahanStruktur(lama(), baru, (id) => id !== "B_pk_2");
    assert.equal(h.ok, false);
    assert.deepEqual(h.galat, ["Kelas B tidak bisa dihapus karena sudah punya data."]);
    assert.deepEqual(h.tertahan, ["B_pk_2"]);
    assert.deepEqual(h.hapus, []);
    assert.deepEqual(h.tambah, []);
  });

  test("hapus mapel kosong sah, mapel berisi ditolak", () => {
    const baru = baruDari((s) => (s.mapel = s.mapel.filter((m) => m.id !== "pm")));
    const ok = perubahanStruktur(lama(), baru, semuaKosong);
    assert.equal(ok.ok, true);
    assert.deepEqual(ok.hapus, ["A_pm_1", "A_pm_2", "A_pm_3", "B_pm_1", "B_pm_2", "B_pm_3"]);
    const ditolak = perubahanStruktur(lama(), baru, (id) => id !== "A_pm_3");
    assert.equal(ditolak.ok, false);
    assert.deepEqual(ditolak.galat, ["Mapel pm tidak bisa dihapus karena sudah punya data."]);
    assert.deepEqual(ditolak.tertahan, ["A_pm_3"]);
  });

  test("hapus fase terakhir kosong sah, berisi ditolak", () => {
    const baru = baruDari((s) => s.fase.pop());
    const ok = perubahanStruktur(lama(), baru, semuaKosong);
    assert.equal(ok.ok, true);
    assert.equal(ok.hapus.length, 14);
    assert.ok(ok.hapus.every((id) => id.endsWith("_3")));
    const ditolak = perubahanStruktur(lama(), baru, tidakAdaKosong);
    assert.equal(ditolak.ok, false);
    assert.deepEqual(ditolak.galat, ["Fase 3 tidak bisa dihapus karena sudah punya data."]);
    assert.equal(ditolak.tertahan.length, 14);
  });

  test("beberapa penghapusan terblokir dilaporkan semua", () => {
    const baru = baruDari((s) => {
      s.kelas = ["A"];
      s.mapel = s.mapel.filter((m) => m.id !== "pm");
      s.fase.pop();
    });
    const h = perubahanStruktur(lama(), baru, tidakAdaKosong);
    assert.equal(h.ok, false);
    assert.deepEqual(h.galat, [
      "Kelas B tidak bisa dihapus karena sudah punya data.",
      "Mapel pm tidak bisa dihapus karena sudah punya data.",
      "Fase 3 tidak bisa dihapus karena sudah punya data.",
    ]);
  });

  test("mengubah nama atau tanggal tanpa mengubah id tidak menyentuh pertemuan", () => {
    const baru = baruDari((s) => {
      s.mapel[0].nama = "Nama baru";
      s.fase[0].mulai = "2027-03-02";
    });
    const h = perubahanStruktur(lama(), baru, tidakAdaKosong);
    assert.deepEqual(h, { ok: true, tambah: [], hapus: [], tertahan: [] });
  });

  test("menambah dan menghapus sekaligus: tambah tetap tercatat saat hapus kosong", () => {
    const baru = baruDari((s) => (s.kelas = ["A", "C"]));
    const h = perubahanStruktur(lama(), baru, semuaKosong);
    assert.equal(h.ok, true);
    assert.equal(h.tambah.length, 21);
    assert.equal(h.hapus.length, 21);
  });

  test("pemeriksa kosong tidak dipanggil bila tidak ada yang hilang", () => {
    const baru = baruDari((s) => s.fase.push({ no: 4, nama: "Fase 4", mulai: "2027-04-01", selesai: "2027-04-07" }));
    let dipanggil = 0;
    perubahanStruktur(lama(), baru, () => (dipanggil++, false));
    assert.equal(dipanggil, 0);
  });

  test("nilai selain true dari pemeriksa kosong dianggap berisi", () => {
    const baru = baruDari((s) => (s.kelas = ["A"]));
    const h = perubahanStruktur(lama(), baru, () => undefined);
    assert.equal(h.ok, false);
  });
});

// Fungsi baru diakses lewat namespace supaya fungsi yang belum ada hanya menggagalkan tesnya sendiri.
const StrukturModul = await import("../../lib/bimbel/struktur.js");

describe("faseBergeserDari (A-206: isi pertemuan menempel pada nomor fase)", () => {
  const f = (nama, mulai, selesai) => ({ nama, mulai, selesai });
  const nomori = (...fase) => fase.map((x, i) => ({ no: i + 1, ...x }));
  const KENAL = f("Pengenalan", "2027-03-01", "2027-03-07");
  const DALAM = f("Pendalaman", "2027-03-08", "2027-03-14");
  const MANTAP = f("Pemantapan", "2027-03-22", "2027-03-28");
  const lama = nomori(KENAL, DALAM, MANTAP);
  const dari = (...baru) => StrukturModul.faseBergeserDari(lama, nomori(...baru));

  test("fase di tengah atau di depan dihapus: nomor fase yang dihapus", () => {
    assert.equal(dari(KENAL, MANTAP), 2);
    assert.equal(dari(DALAM, MANTAP), 1);
    assert.equal(dari(MANTAP), 1);
  });

  test("fase di tengah dihapus lalu fase baru ditambah: jumlah fase tetap, tetap dikenali", () => {
    assert.equal(dari(KENAL, MANTAP, f("Simulasi", "2027-03-29", "2027-04-04")), 2);
  });

  test("fase disisipkan di tengah: nomor fase lama yang terdorong", () => {
    assert.equal(dari(KENAL, DALAM, f("Sisipan", "2027-03-15", "2027-03-21"), MANTAP), 3);
    assert.equal(dari(f("Pembuka", "2027-02-22", "2027-02-28"), KENAL, DALAM, MANTAP), 1);
  });

  test("tidak ada yang berpindah: tanpa perubahan, fase terakhir dihapus, fase ditambah di belakang", () => {
    assert.equal(dari(KENAL, DALAM, MANTAP), null);
    assert.equal(dari(KENAL, DALAM), null);
    assert.equal(dari(KENAL, DALAM, MANTAP, f("Simulasi", "2027-03-29", "2027-04-04")), null);
    assert.equal(dari(), null);
  });

  test("semua fase digeser sepekan atau diganti nama di tempatnya: bukan pindah nomor", () => {
    const pekanan = faseN(3);
    const mundur = faseN(4)
      .slice(1)
      .map((x, i) => ({ ...x, no: i + 1, nama: `Fase ${i + 1}` }));
    assert.equal(mundur[0].mulai, pekanan[1].mulai, "tanggal fase 1 yang baru sama dengan fase 2 yang lama");
    assert.equal(StrukturModul.faseBergeserDari(pekanan, mundur), null);
    assert.equal(dari({ ...KENAL, nama: "Pendalaman" }, { ...DALAM, nama: "Pemantapan" }, { ...MANTAP, nama: "Simulasi" }), null);
  });
});
