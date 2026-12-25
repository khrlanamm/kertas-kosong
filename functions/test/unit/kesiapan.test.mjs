// Tes kesiapan program bimbel (kontrak bagian 8.3, aksi `kesiapan`). Modul murni, tanpa emulator.
import assert from "node:assert/strict";
import { describe, test } from "node:test";

import {
  AMBANG_PENDAFTAR_MENUNGGU,
  gerbangBukaPendaftaran,
  gerbangMulaiKelas,
  gerbangTerbit,
  hitungKesiapan,
} from "../../lib/bimbel/kesiapan.js";
import { ENUM, awalHariWibMs, batasBerakhirMinimalMs, geserTanggal } from "../../lib/bimbel/skema.js";
import { rencanaPertemuan } from "../../lib/bimbel/struktur.js";

const JAM = 3600_000;
const LANGKAH = ["info", "struktur", "pendaftaran", "pendaftar", "penempatan", "jadwal", "poin"];

const MAPEL_7 = ["pu", "ppu", "pbm", "pk", "lbi", "lbe", "pm"].map((id) => ({ id, nama: `Mapel ${id}`, singkatan: id.toUpperCase() }));
const FASE_3 = [
  { no: 1, nama: "Fase 1", mulai: "2027-03-01", selesai: "2027-03-07" },
  { no: 2, nama: "Fase 2", mulai: "2027-03-08", selesai: "2027-03-14" },
  { no: 3, nama: "Fase 3", mulai: "2027-03-15", selesai: "2027-03-21" },
];
const BERAKHIR_MIN = batasBerakhirMinimalMs("2027-03-21", 14);

const staf = (o = {}) => ({ bukaMs: 1, tutupMs: 2, kuota: 14, ...o });

/** Masukan yang sepenuhnya siap: tidak ada blokir dan tidak ada peringatan. */
function siap() {
  const program = {
    jenis: "bimbel",
    kelas: ["A", "B"],
    mapel: structuredClone(MAPEL_7),
    fase: structuredClone(FASE_3),
    berakhirMs: BERAKHIR_MIN,
    abstrakHari: 14,
    pertemuanDibuat: true,
    peserta: staf({ kuota: 200 }),
    tentor: staf(),
    fasilitator: staf(),
    panduan: { peserta: "Panduan peserta", tentor: "Panduan tentor", fasilitator: "Panduan fasilitator" },
  };
  const rencana = rencanaPertemuan({ kelas: program.kelas, mapel: program.mapel, fase: program.fase });
  const slot = [...new Set(rencana.map((p) => p.slotId))].map((id) => ({ id, jumlahTentor: 1, jumlahFasilitator: 1 }));
  // Setiap pertemuan di dalam fasenya sendiri, satu jam berurutan sejak hari pertama fase itu.
  const pertemuan = rencana.map((p, i) => {
    const mulaiMs = awalHariWibMs(program.fase[p.fase - 1].mulai) + i * JAM;
    return { id: p.id, fase: p.fase, mulaiMs, selesaiMs: mulaiMs + JAM, adaMeet: true };
  });
  return { program, slot, pertemuan, jumlah: { menunggu: 0, diterima: 20, ditolak: 1, pesertaDiterimaTanpaKelas: 0 } };
}
const ubah = (f) => {
  const m = siap();
  f(m);
  return m;
};
const kode = (daftar) => daftar.map((b) => b.kode);
const cari = (daftar, k) => daftar.find((b) => b.kode === k);

describe("hitungKesiapan: program siap", () => {
  test("rencana 2 x 7 x 3 lengkap: tidak ada blokir dan peringatan, tahap mulaiKelas", () => {
    const m = siap();
    assert.equal(m.slot.length, 14);
    assert.equal(m.pertemuan.length, 42);
    assert.deepEqual(hitungKesiapan(m), { tahap: "mulaiKelas", blokir: [], peringatan: [] });
  });

  test("bentuk butir: kode, pesan tidak kosong, langkah dari daftar sah", () => {
    const m = ubah((x) => {
      x.program.kelas = [];
      x.program.pertemuanDibuat = false;
      x.program.panduan.peserta = "";
      x.slot[0].jumlahTentor = 0;
      x.jumlah.menunggu = 99;
    });
    const h = hitungKesiapan(m);
    for (const b of [...h.blokir, ...h.peringatan]) {
      assert.equal(typeof b.kode, "string");
      assert.ok(b.kode.length > 0 && b.kode.length <= 60);
      assert.ok(b.pesan.length > 0 && b.pesan.length <= 300);
      assert.ok(LANGKAH.includes(b.langkah), `langkah ${b.langkah}`);
      assert.deepEqual(Object.keys(b).sort(), ["kode", "langkah", "pesan"]);
    }
  });

  test("tahap sah menurut enum kontrak", () => {
    for (const m of [siap(), ubah((x) => (x.program.kelas = [])), ubah((x) => (x.program.panduan.peserta = ""))]) {
      assert.ok(ENUM.tahapKesiapan.includes(hitungKesiapan(m).tahap));
    }
  });
});

describe("gerbang terbit (blokir)", () => {
  test("kelasKosong", () => {
    const b = gerbangTerbit(ubah((m) => (m.program.kelas = [])));
    assert.deepEqual(kode(b), ["kelasKosong"]);
    assert.equal(b[0].langkah, "struktur");
  });

  test("mapelKosong", () => {
    const b = gerbangTerbit(ubah((m) => (m.program.mapel = [])));
    assert.deepEqual(kode(b), ["mapelKosong"]);
    assert.equal(b[0].langkah, "struktur");
  });

  test("faseKosong", () => {
    const b = gerbangTerbit(ubah((m) => (m.program.fase = [])));
    assert.deepEqual(kode(b), ["faseKosong"]);
    assert.equal(b[0].langkah, "struktur");
  });

  test("struktur kosong seluruhnya: semua butir kosong plus berakhir tidak dinilai terhadap fase", () => {
    const b = gerbangTerbit(
      ubah((m) => {
        m.program.kelas = [];
        m.program.mapel = [];
        m.program.fase = [];
      }),
    );
    assert.deepEqual(kode(b), ["kelasKosong", "mapelKosong", "faseKosong"]);
  });

  test("kelasTidakSah: dobel, id buruk", () => {
    assert.deepEqual(kode(gerbangTerbit(ubah((m) => (m.program.kelas = ["A", "A"])))), ["kelasTidakSah"]);
    assert.deepEqual(kode(gerbangTerbit(ubah((m) => (m.program.kelas = ["A_1"])))), ["kelasTidakSah"]);
  });

  test("mapelTidakSah: id dobel", () => {
    const b = gerbangTerbit(ubah((m) => m.program.mapel.push({ ...m.program.mapel[0] })));
    assert.deepEqual(kode(b), ["mapelTidakSah"]);
    assert.match(b[0].pesan, /Mapel pu muncul lebih dari sekali/);
  });

  test("faseTidakSah: tanggal tidak ada, bertumpuk, terbalik, nomor loncat", () => {
    for (const f of [
      (m) => (m.program.fase[0].mulai = "2027-02-30"),
      (m) => (m.program.fase[1].mulai = m.program.fase[0].selesai),
      (m) => (m.program.fase = [m.program.fase[1], m.program.fase[0]].map((x, i) => ({ ...x, no: i + 1 }))),
      (m) => (m.program.fase[2].no = 4),
    ]) {
      const b = gerbangTerbit(ubah(f));
      assert.ok(kode(b).includes("faseTidakSah"), JSON.stringify(b));
      assert.equal(cari(b, "faseTidakSah").langkah, "struktur");
    }
  });

  test("faseTidakSah merangkum banyak masalah dengan pesan <= 300 karakter", () => {
    const b = gerbangTerbit(
      ubah((m) => {
        m.program.fase = Array.from({ length: 12 }, (_, i) => ({ no: 99, nama: "", mulai: "x", selesai: "y" }));
      }),
    );
    const f = cari(b, "faseTidakSah");
    assert.ok(f);
    assert.ok(f.pesan.length <= 300);
    assert.match(f.pesan, /masalah lain/);
  });

  test("strukturMelebihiBatas: lebih dari 100 pertemuan", () => {
    const b = gerbangTerbit(
      ubah((m) => {
        m.program.kelas = ["A", "B", "C", "D"];
        m.program.mapel = Array.from({ length: 10 }, (_, i) => ({ id: `m${i}`, nama: `M${i}`, singkatan: `M${i}` }));
      }),
    );
    assert.ok(kode(b).includes("strukturMelebihiBatas"));
  });

  test("berakhirKosong", () => {
    const b = gerbangTerbit(ubah((m) => (m.program.berakhirMs = null)));
    assert.deepEqual(kode(b), ["berakhirKosong"]);
    assert.equal(b[0].langkah, "info");
  });

  test("berakhirTidakSah: bukan bilangan bulat tidak negatif", () => {
    for (const buruk of [-1, 1.5, NaN, Infinity]) {
      assert.deepEqual(kode(gerbangTerbit(ubah((m) => (m.program.berakhirMs = buruk)))), ["berakhirTidakSah"]);
    }
  });

  test("berakhirTerlaluAwal: tepat batas sah, 1 ms lebih awal tidak", () => {
    assert.deepEqual(gerbangTerbit(ubah((m) => (m.program.berakhirMs = BERAKHIR_MIN))), []);
    const b = gerbangTerbit(ubah((m) => (m.program.berakhirMs = BERAKHIR_MIN - 1)));
    assert.deepEqual(kode(b), ["berakhirTerlaluAwal"]);
    assert.equal(b[0].pesan, `Tanggal berakhir harus minimal ${geserTanggal("2027-03-21", 14)}.`);
    assert.equal(b[0].pesan, "Tanggal berakhir harus minimal 2027-04-04.");
  });

  test("berakhirTerlaluAwal: masa abstrak kurang dari 7 hari memakai minimal 7 hari", () => {
    const min7 = batasBerakhirMinimalMs("2027-03-21", 3);
    assert.equal(min7, batasBerakhirMinimalMs("2027-03-21", 7));
    assert.deepEqual(gerbangTerbit(ubah((m) => ((m.program.abstrakHari = 3), (m.program.berakhirMs = min7)))), []);
    const b = gerbangTerbit(ubah((m) => ((m.program.abstrakHari = 3), (m.program.berakhirMs = min7 - 1))));
    assert.equal(b[0].pesan, "Tanggal berakhir harus minimal 2027-03-28.");
  });

  test("berakhirTerlaluAwal: abstrakHari tidak sah diganti bawaan 14 hari", () => {
    const b = gerbangTerbit(ubah((m) => ((m.program.abstrakHari = Number.NaN), (m.program.berakhirMs = BERAKHIR_MIN - 1))));
    assert.deepEqual(kode(b), ["berakhirTerlaluAwal"]);
  });

  test("berakhir tidak dinilai terhadap fase bila fase tidak sah (sudah ada butir fase)", () => {
    const b = gerbangTerbit(ubah((m) => ((m.program.fase[0].mulai = "2027-02-30"), (m.program.berakhirMs = 1))));
    assert.deepEqual(kode(b), ["faseTidakSah"]);
  });

  test("pertemuanBelumDibuat", () => {
    const b = gerbangTerbit(ubah((m) => (m.program.pertemuanDibuat = false)));
    assert.deepEqual(kode(b), ["pertemuanBelumDibuat"]);
    assert.equal(b[0].langkah, "struktur");
  });

  test("seminar tidak punya gerbang terbit, pendaftaran, atau kelas", () => {
    const m = ubah((x) => {
      x.program.jenis = "seminar";
      x.program.kelas = [];
      x.program.pertemuanDibuat = false;
    });
    assert.deepEqual(hitungKesiapan(m), { tahap: "mulaiKelas", blokir: [], peringatan: [] });
  });

  test("beberapa blokir sekaligus, urut: struktur, berakhir, pertemuan", () => {
    const b = gerbangTerbit(
      ubah((m) => {
        m.program.kelas = [];
        m.program.berakhirMs = null;
        m.program.pertemuanDibuat = false;
      }),
    );
    assert.deepEqual(kode(b), ["kelasKosong", "berakhirKosong", "pertemuanBelumDibuat"]);
  });
});

describe("gerbang terbit: slot dan pertemuan sesuai struktur (pertemuanTidakSinkron)", () => {
  const PESAN = "Slot atau pertemuan belum sesuai struktur. Tekan Selaraskan pertemuan di langkah Struktur.";
  const FASE_4 = { no: 4, nama: "Fase 4", mulai: "2027-03-22", selesai: "2027-03-28" };
  const BERAKHIR_FASE_4 = batasBerakhirMinimalMs("2027-03-28", 14);

  test("dokumen sesuai rencana: tidak ada butir", () => {
    assert.deepEqual(gerbangTerbit(siap()), []);
  });

  test("kelas ditambah sesudah pertemuan dibuat: blokir dengan pesan persis, langkah struktur, tahap terbit", () => {
    const m = ubah((x) => (x.program.kelas = ["A", "B", "C"]));
    const b = gerbangTerbit(m);
    assert.deepEqual(kode(b), ["pertemuanTidakSinkron"]);
    assert.equal(b[0].pesan, PESAN);
    assert.equal(b[0].langkah, "struktur");
    const h = hitungKesiapan(m);
    assert.equal(h.tahap, "terbit");
    assert.deepEqual(kode(h.blokir), ["pertemuanTidakSinkron"]);
  });

  test("fase ditambah dan mapel ditambah sesudah pertemuan dibuat juga memblokir", () => {
    const fase = gerbangTerbit(
      ubah((x) => {
        x.program.fase.push({ ...FASE_4 });
        x.program.berakhirMs = BERAKHIR_FASE_4;
      }),
    );
    assert.deepEqual(kode(fase), ["pertemuanTidakSinkron"]);
    const mapel = gerbangTerbit(ubah((x) => x.program.mapel.push({ id: "bi", nama: "Mapel bi", singkatan: "BI" })));
    assert.deepEqual(kode(mapel), ["pertemuanTidakSinkron"]);
  });

  test("satu slot hilang walau semua pertemuan ada, atau satu pertemuan hilang walau semua slot ada", () => {
    const tanpaSlot = gerbangTerbit(ubah((x) => (x.slot = x.slot.filter((s) => s.id !== "B_pm"))));
    assert.deepEqual(kode(tanpaSlot), ["pertemuanTidakSinkron"]);
    const tanpaPertemuan = gerbangTerbit(ubah((x) => (x.pertemuan = x.pertemuan.filter((p) => p.id !== "B_pm_3"))));
    assert.deepEqual(kode(tanpaPertemuan), ["pertemuanTidakSinkron"]);
  });

  test("ditandai dibuat tetapi tanpa satu pun dokumen: tetap blokir", () => {
    const b = gerbangTerbit(
      ubah((x) => {
        x.slot = [];
        x.pertemuan = [];
      }),
    );
    assert.deepEqual(kode(b), ["pertemuanTidakSinkron"]);
  });

  test("dokumen yatim (lebih banyak dari rencana) bukan blokir; hanya yang kurang yang dihitung", () => {
    const b = gerbangTerbit(
      ubah((x) => {
        x.slot.push({ id: "C_pu", jumlahTentor: 1, jumlahFasilitator: 0 });
        x.pertemuan.push({ id: "C_pu_1", fase: 1, mulaiMs: null, selesaiMs: null, adaMeet: false });
        x.pertemuan.push({ id: "bukan-id-pertemuan", fase: 0, mulaiMs: null, selesaiMs: null, adaMeet: false });
      }),
    );
    assert.deepEqual(b, []);
  });

  test("belum ditandai dibuat: hanya pertemuanBelumDibuat (tidak ganda walau dokumen kurang)", () => {
    const b = gerbangTerbit(
      ubah((x) => {
        x.program.pertemuanDibuat = false;
        x.program.kelas = ["A", "B", "C"];
        x.slot = [];
        x.pertemuan = [];
      }),
    );
    assert.deepEqual(kode(b), ["pertemuanBelumDibuat"]);
  });

  test("struktur kosong atau tidak sah: butir struktur biasa saja, tanpa butir sinkron", () => {
    assert.deepEqual(kode(gerbangTerbit(ubah((x) => (x.program.kelas = [])))), ["kelasKosong"]);
    assert.deepEqual(kode(gerbangTerbit(ubah((x) => (x.program.kelas = ["A", "A"])))), ["kelasTidakSah"]);
  });

  test("urutan: sesudah butir struktur dan berakhir, paling akhir", () => {
    const b = gerbangTerbit(
      ubah((x) => {
        x.program.kelas = ["A", "B", "C"];
        x.program.berakhirMs = null;
      }),
    );
    assert.deepEqual(kode(b), ["berakhirKosong", "pertemuanTidakSinkron"]);
  });

  test("seminar tidak punya gerbang ini", () => {
    const seminar = ubah((x) => {
      x.program.jenis = "seminar";
      x.program.kelas = ["A", "B", "C"];
    });
    assert.deepEqual(hitungKesiapan(seminar), { tahap: "mulaiKelas", blokir: [], peringatan: [] });
  });

  test("butir ini hanya memblokir: peringatan gerbang lain tidak berubah", () => {
    const sebelum = hitungKesiapan(siap());
    const sesudah = hitungKesiapan(ubah((x) => (x.program.kelas = ["A", "B", "C"])));
    assert.deepEqual(sesudah.peringatan.map((p) => p.kode).filter((k) => !kode(sebelum.peringatan).includes(k)), []);
  });
});

describe("gerbang bukaPendaftaran (peringatan)", () => {
  for (const [peran, Peran] of [
    ["peserta", "Peserta"],
    ["tentor", "Tentor"],
    ["fasilitator", "Fasilitator"],
  ]) {
    test(`${peran}: buka kosong, tutup kosong`, () => {
      for (const kolom of ["bukaMs", "tutupMs"]) {
        const b = gerbangBukaPendaftaran(ubah((m) => (m.program[peran][kolom] = null)));
        assert.deepEqual(kode(b), [`waktuDaftar${Peran}`]);
        assert.equal(b[0].langkah, "pendaftaran");
      }
    });

    test(`${peran}: panduan kosong atau hanya spasi`, () => {
      for (const kosong of ["", "   \n\t"]) {
        const b = gerbangBukaPendaftaran(ubah((m) => (m.program.panduan[peran] = kosong)));
        assert.deepEqual(kode(b), [`panduan${Peran}`]);
      }
    });

  }

  for (const [peran, Peran] of [
    ["tentor", "Tentor"],
    ["fasilitator", "Fasilitator"],
  ]) {
    test(`${peran}: kuota hanya diperingatkan selama tanggalnya belum lengkap`, () => {
      for (const kolom of ["bukaMs", "tutupMs"]) {
        const tanpaTanggal = (kuota) => ubah((m) => ((m.program[peran][kolom] = null), (m.program[peran].kuota = kuota)));
        const b = gerbangBukaPendaftaran(tanpaTanggal(null));
        assert.deepEqual(b.at(-1), { kode: `kuota${Peran}`, pesan: `Kuota ${peran} harus bilangan bulat 1 sampai 300.`, langkah: "pendaftaran" });
        assert.deepEqual(kode(b), [`waktuDaftar${Peran}`, `kuota${Peran}`]);
        assert.deepEqual(kode(gerbangBukaPendaftaran(tanpaTanggal(14))), [`waktuDaftar${Peran}`]);
        assert.deepEqual(gerbangTerbit(tanpaTanggal(null)), []);
      }
    });
  }

  test("semua peran bermasalah: kuota peserta di gerbang terbit, delapan butir lain di sini, tidak ada yang ganda", () => {
    const h = hitungKesiapan(
      ubah((m) => {
        for (const peran of ["peserta", "tentor", "fasilitator"]) {
          m.program[peran] = { bukaMs: null, tutupMs: null, kuota: null };
          m.program.panduan[peran] = "";
        }
      }),
    );
    assert.deepEqual(kode(h.blokir), ["kuotaPeserta"]);
    assert.equal(h.peringatan.length, 8);
    assert.equal(new Set(kode([...h.blokir, ...h.peringatan])).size, 9);
  });
});

describe("gerbang terbit: kuota (A-209)", () => {
  for (const [peran, Peran] of [
    ["peserta", "Peserta"],
    ["tentor", "Tentor"],
    ["fasilitator", "Fasilitator"],
  ]) {
    test(`${peran}: kuota di luar 1..300 atau bukan bilangan bulat memblokir terbit, dan hanya disebut sekali`, () => {
      for (const sah of [1, 300, 150]) {
        const h = hitungKesiapan(ubah((m) => (m.program[peran].kuota = sah)));
        assert.deepEqual([h.blokir, h.peringatan], [[], []]);
      }
      for (const buruk of [null, 0, 301, -1, 1.5, NaN]) {
        const h = hitungKesiapan(ubah((m) => (m.program[peran].kuota = buruk)));
        assert.deepEqual(h, {
          tahap: "terbit",
          blokir: [{ kode: `kuota${Peran}`, pesan: `Kuota ${peran} harus bilangan bulat 1 sampai 300.`, langkah: "pendaftaran" }],
          peringatan: [],
        }, `kuota=${buruk}`);
      }
    });
  }

  test("peserta: tetap memblokir walau tanggal pendaftarannya kosong", () => {
    const h = hitungKesiapan(ubah((m) => (m.program.peserta = { bukaMs: null, tutupMs: null, kuota: null })));
    assert.deepEqual([kode(h.blokir), kode(h.peringatan)], [["kuotaPeserta"], ["waktuDaftarPeserta"]]);
  });

  test("urutan: sesudah struktur, berakhir, dan pertemuan", () => {
    const b = gerbangTerbit(
      ubah((m) => {
        m.program.fase = [];
        m.program.berakhirMs = null;
        m.program.pertemuanDibuat = false;
        for (const peran of ["peserta", "tentor", "fasilitator"]) m.program[peran].kuota = null;
      }),
    );
    assert.deepEqual(kode(b), ["faseKosong", "berakhirKosong", "pertemuanBelumDibuat", "kuotaPeserta", "kuotaTentor", "kuotaFasilitator"]);
  });
});

describe("gerbang mulaiKelas (peringatan)", () => {
  test("slotTanpaTentor dan slotTanpaFasilitator disebut idnya", () => {
    const b = gerbangMulaiKelas(
      ubah((m) => {
        m.slot.find((s) => s.id === "A_pu").jumlahTentor = 0;
        m.slot.find((s) => s.id === "B_pm").jumlahFasilitator = 0;
      }),
    );
    assert.deepEqual(kode(b), ["slotTanpaTentor", "slotTanpaFasilitator"]);
    assert.match(b[0].pesan, /1 slot belum punya tentor: A_pu\./);
    assert.match(b[1].pesan, /1 slot belum punya fasilitator: B_pm\./);
    assert.equal(b[0].langkah, "penempatan");
    assert.equal(b[1].langkah, "penempatan");
  });

  test("banyak slot tanpa staf diringkas dan pesan <= 300 karakter", () => {
    const b = gerbangMulaiKelas(ubah((m) => m.slot.forEach((s) => (s.jumlahTentor = 0))));
    assert.equal(b.length, 1);
    assert.match(b[0].pesan, /^14 slot belum punya tentor: .* dan 9 lainnya\.$/);
    assert.ok(b[0].pesan.length <= 300);
  });

  test("pertemuanBelumBerjadwal hanya menilai fase 1; sebagian jadwal (mulai saja) juga belum berjadwal", () => {
    const b = gerbangMulaiKelas(
      ubah((m) => {
        m.pertemuan.find((p) => p.id === "A_pu_1").mulaiMs = null;
        m.pertemuan.find((p) => p.id === "A_ppu_1").selesaiMs = null;
        m.pertemuan.find((p) => p.id === "A_pu_2").mulaiMs = null; // fase 2: tidak dinilai
        m.pertemuan.find((p) => p.id === "A_pu_2").selesaiMs = null;
      }),
    );
    assert.deepEqual(kode(b), ["pertemuanBelumBerjadwal"]);
    assert.match(b[0].pesan, /^2 pertemuan fase 1 belum berjadwal: A_pu_1, A_ppu_1\.$/);
    assert.equal(b[0].langkah, "jadwal");
  });

  test("pertemuanTanpaMeet hanya menilai fase 1", () => {
    const b = gerbangMulaiKelas(
      ubah((m) => {
        m.pertemuan.find((p) => p.id === "B_pk_1").adaMeet = false;
        m.pertemuan.find((p) => p.id === "B_pk_3").adaMeet = false; // fase 3: tidak dinilai
      }),
    );
    assert.deepEqual(kode(b), ["pertemuanTanpaMeet"]);
    assert.equal(b[0].pesan, "1 pertemuan fase 1 belum punya tautan Meet: B_pk_1. Fasilitatornya memasang lewat tombol Pasang Meet di berandanya.");
    assert.equal(b[0].langkah, "jadwal");
  });

  test("pertemuanTanpaMeet tidak dinilai sesudah program berakhir: tautannya dihapus otomatis (A-219); butir lain tetap", () => {
    const tanpaMeet = (m) => {
      m.pertemuan.forEach((p) => (p.adaMeet = false));
      m.jumlah.pesertaDiterimaTanpaKelas = 1;
    };
    assert.deepEqual(kode(gerbangMulaiKelas(ubah((m) => (tanpaMeet(m), (m.berakhir = true))))), ["pesertaTanpaKelas"]);
    for (const berakhir of [false, undefined]) {
      const b = gerbangMulaiKelas(ubah((m) => (tanpaMeet(m), (m.berakhir = berakhir))));
      assert.deepEqual(kode(b), ["pertemuanTanpaMeet", "pesertaTanpaKelas"], String(berakhir));
    }
  });

  test("pertemuan fase 2 dan 3 yang belum berjadwal tidak memicu peringatan", () => {
    const b = gerbangMulaiKelas(
      ubah((m) => {
        for (const p of m.pertemuan.filter((x) => x.fase > 1)) {
          p.mulaiMs = null;
          p.selesaiMs = null;
          p.adaMeet = false;
        }
      }),
    );
    assert.deepEqual(b, []);
  });

  describe("jadwal di luar fase dan jadwal yang bertabrakan (A-207)", () => {
    const awal = (no) => awalHariWibMs(FASE_3[no - 1].mulai);
    const akhir = (no) => awalHariWibMs(geserTanggal(FASE_3[no - 1].selesai, 1));
    const atur = (m, id, mulaiMs, selesaiMs) => Object.assign(m.pertemuan.find((p) => p.id === id), { mulaiMs, selesaiMs });

    test("pertemuanLuarFase menilai semua fase: 1 ms di luar disebut, tepat di kedua batas tidak", () => {
      const b = gerbangMulaiKelas(
        ubah((m) => {
          atur(m, "A_pu_2", awal(2), awal(2) + JAM);
          atur(m, "A_ppu_2", akhir(2) - JAM, akhir(2));
          atur(m, "A_pbm_2", awal(2) - 1, awal(2) + JAM);
          atur(m, "B_pm_3", akhir(3) - JAM, akhir(3) + 1);
        }),
      );
      assert.deepEqual(kode(b), ["pertemuanLuarFase"]);
      assert.equal(b[0].pesan, "2 pertemuan terjadwal di luar tanggal fasenya: A_pbm_2, B_pm_3. Atur ulang di langkah Jadwal.");
      assert.equal(b[0].langkah, "jadwal");
    });

    test("pertemuanLuarFase melewati yang belum berjadwal, yang fasenya sudah tidak ada, dan struktur yang belum sah", () => {
      const lewat = gerbangMulaiKelas(
        ubah((m) => {
          atur(m, "A_pu_2", null, null);
          atur(m, "A_ppu_2", awal(1), null);
          m.pertemuan.push({ id: "A_pu_4", fase: 4, mulaiMs: awal(1), selesaiMs: awal(1) + JAM, adaMeet: true });
        }),
      );
      assert.deepEqual(lewat, []);
      // Tanggal fase yang tidak ada di kalender sudah menjadi blokir `faseTidakSah`; menilainya di sini tidak boleh melempar galat.
      for (const mulai of ["2027-02-30", "", undefined]) {
        const h = hitungKesiapan(ubah((m) => ((m.program.fase[1].mulai = mulai), atur(m, "A_pu_2", awal(1), awal(1) + JAM))));
        assert.deepEqual([kode(h.blokir), h.peringatan], [["faseTidakSah"], []], String(mulai));
      }
    });

    test("jadwalBentrok menyebut jumlahnya; 0 atau tidak dihitung berarti tanpa butir", () => {
      const b = gerbangMulaiKelas(ubah((m) => (m.jumlahBentrok = 2)));
      assert.deepEqual(b, [{ kode: "jadwalBentrok", pesan: "2 jadwal bertabrakan. Periksa di langkah Jadwal.", langkah: "jadwal" }]);
      assert.deepEqual(gerbangMulaiKelas(ubah((m) => (m.jumlahBentrok = 0))), []);
      assert.deepEqual(gerbangMulaiKelas(ubah((m) => (m.jumlahBentrok = undefined))), []);
    });

    test("keduanya hanya peringatan: tahap tetap mulaiKelas dan tidak memblokir terbit", () => {
      const h = hitungKesiapan(ubah((m) => ((m.jumlahBentrok = 1), atur(m, "A_pu_3", awal(1), awal(1) + JAM))));
      assert.deepEqual([h.tahap, h.blokir, kode(h.peringatan)], ["mulaiKelas", [], ["pertemuanLuarFase", "jadwalBentrok"]]);
    });
  });

  test("pesertaTanpaKelas", () => {
    const b = gerbangMulaiKelas(ubah((m) => (m.jumlah.pesertaDiterimaTanpaKelas = 3)));
    assert.deepEqual(kode(b), ["pesertaTanpaKelas"]);
    assert.equal(b[0].pesan, "3 peserta diterima belum mendapat kelas. Tekan Bagi kelas otomatis di langkah Pendaftar.");
    assert.equal(b[0].langkah, "pendaftar", "langkah Penempatan hanya untuk tentor dan fasilitator");
  });

  test("pendaftarMenumpuk: tepat ambang tidak, di atas ambang ya", () => {
    assert.equal(AMBANG_PENDAFTAR_MENUNGGU, 10);
    assert.deepEqual(gerbangMulaiKelas(ubah((m) => (m.jumlah.menunggu = AMBANG_PENDAFTAR_MENUNGGU))), []);
    const b = gerbangMulaiKelas(ubah((m) => (m.jumlah.menunggu = AMBANG_PENDAFTAR_MENUNGGU + 1)));
    assert.deepEqual(kode(b), ["pendaftarMenumpuk"]);
    assert.equal(b[0].langkah, "pendaftar");
  });

  test("tanpa slot dan tanpa pertemuan (sebelum pertemuan dibuat): tidak ada peringatan kelas", () => {
    assert.deepEqual(gerbangMulaiKelas(ubah((m) => ((m.slot = []), (m.pertemuan = [])))), []);
  });
});

describe("hitungKesiapan: tahap dan gabungan", () => {
  test("blokir ada: tahap terbit, peringatan tetap dihitung dan tidak memblokir", () => {
    const h = hitungKesiapan(
      ubah((m) => {
        m.program.pertemuanDibuat = false;
        m.program.panduan.tentor = "";
        m.jumlah.pesertaDiterimaTanpaKelas = 1;
      }),
    );
    assert.equal(h.tahap, "terbit");
    assert.deepEqual(kode(h.blokir), ["pertemuanBelumDibuat"]);
    assert.deepEqual(kode(h.peringatan), ["panduanTentor", "pesertaTanpaKelas"]);
  });

  test("tanpa blokir tetapi pendaftaran belum siap: tahap bukaPendaftaran", () => {
    const h = hitungKesiapan(ubah((m) => (m.program.peserta.bukaMs = null)));
    assert.equal(h.tahap, "bukaPendaftaran");
    assert.deepEqual(h.blokir, []);
    assert.deepEqual(kode(h.peringatan), ["waktuDaftarPeserta"]);
  });

  test("hanya peringatan kelas: tahap mulaiKelas", () => {
    const h = hitungKesiapan(ubah((m) => (m.slot[0].jumlahFasilitator = 0)));
    assert.equal(h.tahap, "mulaiKelas");
    assert.deepEqual(h.blokir, []);
    assert.deepEqual(kode(h.peringatan), ["slotTanpaFasilitator"]);
  });

  test("peringatan gabungan berurut: pendaftaran dulu, baru kelas", () => {
    const h = hitungKesiapan(
      ubah((m) => {
        m.program.fasilitator = { bukaMs: null, tutupMs: null, kuota: null };
        m.jumlah.menunggu = 50;
      }),
    );
    assert.deepEqual(kode(h.peringatan), ["waktuDaftarFasilitator", "kuotaFasilitator", "pendaftarMenumpuk"]);
  });

  test("kode butir unik dalam satu hasil, dan hasil tidak mengubah masukan", () => {
    const m = ubah((x) => {
      x.program.kelas = [];
      x.program.mapel = [];
      x.program.fase = [];
      x.program.berakhirMs = null;
      x.program.pertemuanDibuat = false;
      x.jumlah.menunggu = 99;
    });
    const salinan = structuredClone(m);
    const h = hitungKesiapan(m);
    const semua = kode([...h.blokir, ...h.peringatan]);
    assert.equal(new Set(semua).size, semua.length);
    assert.deepEqual(m, salinan);
  });

  test("jumlah butir tidak melebihi batas 100 pada kasus terburuk", () => {
    const h = hitungKesiapan(
      ubah((m) => {
        m.program.kelas = ["A", "A", "bad_"];
        m.program.mapel = [{ id: "A", nama: "", singkatan: "" }, 1];
        m.program.fase = Array.from({ length: 13 }, () => ({ no: 0 }));
        m.program.berakhirMs = -1;
        m.program.pertemuanDibuat = false;
        for (const p of ["peserta", "tentor", "fasilitator"]) {
          m.program[p] = { bukaMs: null, tutupMs: null, kuota: 0 };
          m.program.panduan[p] = "";
        }
        m.jumlah = { menunggu: 500, diterima: 0, ditolak: 0, pesertaDiterimaTanpaKelas: 20 };
      }),
    );
    assert.ok(h.blokir.length + h.peringatan.length <= 100);
    for (const b of [...h.blokir, ...h.peringatan]) assert.ok(b.pesan.length <= 300);
  });
});
