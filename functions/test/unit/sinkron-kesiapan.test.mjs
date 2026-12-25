// Bagian murni pertemuan, jadwal, dan kesiapan program bimbel (kontrak 3, 4.5, 4.6, 8.3, A-28, A-32, A-64). Tanpa emulator.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { describe, test } from "node:test";

import { hitungKesiapan } from "../../lib/bimbel/kesiapan.js";
import {
  PERINGATAN_BENTROK_MAKS,
  PESAN_JADWAL_SEPARUH,
  bangunBentrok,
  orangPerSlot,
  periksaItemJadwal,
} from "../../lib/bimbel/program/jadwalPembantu.js";
import { bangunMasukanKesiapan, hitungKesiapanProgram } from "../../lib/bimbel/program/kumpulKesiapan.js";
import {
  batasiPeringatanTeks,
  dataPertemuanBaru,
  dataSlotBaru,
  judulPertemuan,
  peringatanTertahan,
  pertemuanKosong,
  rencanaDokumen,
  slotKosong,
  strukturProgram,
} from "../../lib/bimbel/program/sinkron.js";
import { BATAS, POIN_BAWAAN, awalHariWibMs, geserTanggal, periksaBentukDokumen, periksaKeluaran } from "../../lib/bimbel/skema.js";
import { periksaStruktur, perubahanStruktur, rencanaPertemuan } from "../../lib/bimbel/struktur.js";

// lib/ berformat CommonJS: pakai HttpsError dari require supaya instanceof cocok dengan kelas milik lib.
const { HttpsError } = createRequire(import.meta.url)("firebase-functions/v2/https");

const MENIT = 60_000;
const JAM = 3_600_000;

const kodeDan = (kode, pesan) => (e) => {
  assert.ok(e instanceof HttpsError, `bukan HttpsError: ${e}`);
  assert.equal(e.code, kode);
  if (pesan !== undefined) assert.equal(e.message, pesan);
  return true;
};

/** Timestamp tiruan: objek ber-`toMillis`, seperti Timestamp Firestore. */
const stempel = (iso) => ({ toMillis: () => Date.parse(iso) });

/** Ubah penanda `{"_t": "ISO"}` pada data fixture menjadi Timestamp tiruan (rekursif). */
function dariFixture(nilai) {
  if (Array.isArray(nilai)) return nilai.map(dariFixture);
  if (nilai !== null && typeof nilai === "object") {
    const kunci = Object.keys(nilai);
    if (kunci.length === 1 && kunci[0] === "_t") return stempel(nilai._t);
    return Object.fromEntries(kunci.map((k) => [k, dariFixture(nilai[k])]));
  }
  return nilai;
}

function fixtureProgram(nama) {
  const isi = JSON.parse(readFileSync(new URL("../fixtures/bimbel/program.json", import.meta.url), "utf8"));
  const butir = isi.sah.find((x) => x.nama === nama);
  assert.ok(butir, `fixture program ${nama} tidak ada`);
  return dariFixture(butir.data);
}

const PROGRAM_LENGKAP = "bimbel lengkap 7 mapel 2 kelas 3 fase";
const strukturDari = (p) => ({ kelas: p.kelas, mapel: p.mapel, fase: p.fase });
const fase1 = { nama: "Fase 1", mulai: "2027-03-01", selesai: "2027-03-14" };

describe("rencanaDokumen dan dokumen baru", () => {
  test("2 kelas x 7 mapel x 3 fase: 14 slot dan 42 pertemuan, terurut kelas x mapel x fase", () => {
    const struktur = strukturDari(fixtureProgram(PROGRAM_LENGKAP));
    const r = rencanaDokumen(struktur);
    assert.equal(r.slot.length, 14);
    assert.equal(r.pertemuan.length, 42);
    assert.deepEqual(r.slot[0], { id: "A_pu", kelas: "A", mapel: "pu" });
    assert.deepEqual(r.slot[13], { id: "B_pm", kelas: "B", mapel: "pm" });
    assert.deepEqual(
      r.pertemuan.slice(0, 4).map((p) => p.id),
      ["A_pu_1", "A_pu_2", "A_pu_3", "A_ppu_1"],
    );
    assert.equal(r.pertemuan[41].id, "B_pm_3");
    assert.equal(new Set(r.pertemuan.map((p) => p.id)).size, 42);
    assert.equal(new Set(r.slot.map((s) => s.id)).size, 14);
    // sama dengan rencanaPertemuan dari struktur.ts
    assert.deepEqual(
      r.pertemuan.map((p) => p.id),
      rencanaPertemuan(struktur).map((p) => p.id),
    );
  });

  test("judul bawaan: {singkatan mapel} {nama fase} Kelas {kelas}", () => {
    assert.equal(judulPertemuan("PU", "Fase 1", "A"), "PU Fase 1 Kelas A");
    const r = rencanaDokumen(strukturDari(fixtureProgram(PROGRAM_LENGKAP)));
    assert.equal(r.pertemuan.find((p) => p.id === "A_pu_1").judul, "PU Fase 1 Kelas A");
    assert.equal(r.pertemuan.find((p) => p.id === "B_pm_3").judul, "PM Fase 3 Kelas B");
    assert.equal(r.pertemuan.find((p) => p.id === "A_lbi_2").judul, "LBI Fase 2 Kelas A");
  });

  test("judul terpanjang tetap <= batas judul pertemuan", () => {
    const judul = judulPertemuan("x".repeat(BATAS.mapelSingkatanMaks), "y".repeat(BATAS.faseNamaMaks), "k".repeat(BATAS.idKelasMaks));
    assert.ok(judul.length <= BATAS.judulPertemuanMaks, `${judul.length}`);
  });

  test("struktur kosong tidak menghasilkan dokumen", () => {
    assert.deepEqual(rencanaDokumen({ kelas: [], mapel: [], fase: [] }), { slot: [], pertemuan: [] });
    assert.deepEqual(rencanaDokumen({ kelas: ["A"], mapel: [], fase: [{ no: 1, nama: "F", mulai: "2027-03-01", selesai: "2027-03-02" }] }).slot, []);
  });

  test("isi slot dan pertemuan baru lolos bentuk dokumen kontrak dan sesuai bagian 4.5 dan 4.6", () => {
    const r = rencanaDokumen(strukturDari(fixtureProgram(PROGRAM_LENGKAP)));
    const waktu = stempel("2026-11-23T00:00:00Z");
    for (const s of r.slot) {
      const d = dataSlotBaru(s, waktu);
      assert.deepEqual(periksaBentukDokumen("slot", d, s.id), [], s.id);
      assert.deepEqual([d.tentor, d.tentorUid, d.fasilitator, d.fasilitatorUid], [[], [], [], []]);
    }
    for (const p of r.pertemuan) {
      const d = dataPertemuanBaru(p, waktu);
      assert.deepEqual(periksaBentukDokumen("pertemuan", d, p.id), [], p.id);
    }
    const d = dataPertemuanBaru(r.pertemuan[0], waktu);
    assert.deepEqual(
      { ...d, dibuat: undefined, diperbarui: undefined },
      {
        kelas: "A",
        mapel: "pu",
        fase: 1,
        judul: "PU Fase 1 Kelas A",
        mulai: null,
        selesai: null,
        linkRekaman: "",
        catatan: "",
        absenDibuka: false,
        absenSampai: null,
        bukaKe: 0,
        dibuat: undefined,
        diperbarui: undefined,
        diperbaruiOleh: null,
      },
    );
    assert.equal(d.dibuat, waktu);
    assert.equal(d.diperbarui, waktu);
  });

  test("pertemuan baru adalah pertemuan kosong menurut bagian 4.6", () => {
    const r = rencanaDokumen(strukturDari(fixtureProgram(PROGRAM_LENGKAP)));
    assert.equal(pertemuanKosong(dataPertemuanBaru(r.pertemuan[0], stempel("2026-11-23T00:00:00Z"))), true);
    assert.equal(slotKosong(dataSlotBaru(r.slot[0], stempel("2026-11-23T00:00:00Z"))), true);
  });
});

describe("pertemuanKosong dan slotKosong (kontrak 4.6, A-32)", () => {
  const kosong = () => ({
    kelas: "B",
    mapel: "pu",
    fase: 1,
    judul: "PU Fase 1 Kelas B",
    mulai: null,
    selesai: null,
    linkRekaman: "",
    catatan: "",
    absenDibuka: false,
    absenSampai: null,
    bukaKe: 0,
    diperbaruiOleh: null,
  });

  test("pertemuan polos kosong; judul kustom tidak dihitung", () => {
    assert.equal(pertemuanKosong(kosong()), true);
    assert.equal(pertemuanKosong({ ...kosong(), judul: "Judul buatan admin" }), true);
  });

  test("setiap kolom isi membuat pertemuan tidak kosong", () => {
    const ubah = {
      mulai: stempel("2027-03-01T01:00:00Z"),
      selesai: stempel("2027-03-01T03:00:00Z"),
      linkRekaman: "https://youtu.be/abc",
      catatan: "Catatan tentor",
      absenDibuka: true,
      bukaKe: 1,
    };
    for (const [kolom, nilai] of Object.entries(ubah)) {
      assert.equal(pertemuanKosong({ ...kosong(), [kolom]: nilai }), false, kolom);
    }
    assert.equal(pertemuanKosong({ ...kosong(), bukaKe: 7 }), false);
  });

  test("kolom yang hilang dibaca kosong; dokumen tak terbaca tidak pernah kosong; nilai aneh dianggap berisi", () => {
    assert.equal(pertemuanKosong({}), true);
    assert.equal(pertemuanKosong(undefined), false);
    assert.equal(pertemuanKosong({ ...kosong(), bukaKe: "0" }), false);
    assert.equal(pertemuanKosong({ ...kosong(), absenDibuka: "ya" }), false);
    assert.equal(pertemuanKosong({ ...kosong(), catatan: 0 }), false);
  });

  test("slot kosong hanya bila tentor dan fasilitator kosong", () => {
    const polos = { kelas: "B", mapel: "pu", tentor: [], tentorUid: [], fasilitator: [], fasilitatorUid: [] };
    assert.equal(slotKosong(polos), true);
    assert.equal(slotKosong({}), true);
    assert.equal(slotKosong({ ...polos, tentorUid: ["u1"], tentor: [{ uid: "u1", nama: "Budi" }] }), false);
    assert.equal(slotKosong({ ...polos, fasilitatorUid: ["u2"], fasilitator: [{ uid: "u2", nama: "Dewi" }] }), false);
    assert.equal(slotKosong({ ...polos, tentor: [{ uid: "u1", nama: "Budi" }] }), false, "larik nama saja pun dianggap berisi");
    assert.equal(slotKosong({ ...polos, tentorUid: "u1" }), false, "bentuk aneh dianggap berisi");
    assert.equal(slotKosong(undefined), false);
  });
});

describe("peringatanTertahan dan batasiPeringatanTeks", () => {
  const struktur = {
    kelas: ["A"],
    mapel: [
      { id: "pu", nama: "PU", singkatan: "PU" },
      { id: "ppu", nama: "PPU", singkatan: "PPU" },
    ],
    fase: [{ no: 1, nama: "Fase 1", mulai: "2027-03-01", selesai: "2027-03-14" }],
  };

  test("kelas yang dihapus: pesan kontrak persis, satu kali per kelas", () => {
    assert.deepEqual(peringatanTertahan(struktur, ["B_pu_1", "B_ppu_1", "B_pu_2"]), [
      "Kelas B tidak bisa dihapus karena sudah punya data.",
      "Fase 2 tidak bisa dihapus karena sudah punya data.",
    ]);
    assert.deepEqual(peringatanTertahan(struktur, ["B_pu_1", "B_ppu_1"]), ["Kelas B tidak bisa dihapus karena sudah punya data."]);
  });

  test("mapel dan fase yang dihapus, terurut kelas, mapel, fase, pertemuan, slot", () => {
    const hasil = peringatanTertahan(struktur, ["A_pm_1", "A_pu_3", "C_pu_1", "A_pu_2", "foo", "A_pu_01"], ["C_pu", "B_pm"]);
    assert.deepEqual(hasil, [
      "Kelas C tidak bisa dihapus karena sudah punya data.",
      "Mapel pm tidak bisa dihapus karena sudah punya data.",
      "Fase 2 tidak bisa dihapus karena sudah punya data.",
      "Fase 3 tidak bisa dihapus karena sudah punya data.",
      "Pertemuan A_pu_01 tidak bisa dihapus karena sudah punya data.",
      "Pertemuan foo tidak bisa dihapus karena sudah punya data.",
      "Slot B_pm tidak bisa dihapus karena masih punya tentor atau fasilitator.",
      "Slot C_pu tidak bisa dihapus karena masih punya tentor atau fasilitator.",
    ]);
  });

  test("tanpa yang tertahan tidak ada pesan", () => {
    assert.deepEqual(peringatanTertahan(struktur, []), []);
    assert.deepEqual(peringatanTertahan(struktur, [], []), []);
  });

  test("pesan sama dengan galat perubahanStruktur untuk perubahan yang sama", () => {
    const semua = { ...struktur, kelas: ["A", "B"] };
    const lama = periksaStruktur({ kelas: semua.kelas, mapel: semua.mapel, fase: [...semua.fase, { no: 2, nama: "Fase 2", mulai: "2027-03-15", selesai: "2027-03-28" }] });
    const baru = periksaStruktur({ kelas: ["A"], mapel: [semua.mapel[0]], fase: semua.fase });
    assert.ok(lama.ok && baru.ok);
    const tertahan = ["B_pu_1", "A_ppu_1", "A_pu_2"];
    const hasil = perubahanStruktur(lama.data, baru.data, (id) => !tertahan.includes(id));
    assert.equal(hasil.ok, false);
    assert.deepEqual(new Set(peringatanTertahan(baru.data, hasil.tertahan.sort())), new Set(hasil.galat));
  });

  test("batasiPeringatanTeks: <= 200 butir dan <= 500 karakter", () => {
    assert.deepEqual(batasiPeringatanTeks([]), []);
    assert.deepEqual(batasiPeringatanTeks(["a", "b"]), ["a", "b"]);
    const panjang = batasiPeringatanTeks(["x".repeat(900)]);
    assert.equal(panjang[0].length, 500);
    assert.ok(panjang[0].endsWith("..."));
    const banyak = batasiPeringatanTeks(Array.from({ length: 250 }, (_, i) => `p${i}`));
    assert.equal(banyak.length, 200);
    assert.equal(banyak[198], "p198");
    assert.equal(banyak[199], "Dan 51 peringatan lainnya.");
    assert.equal(batasiPeringatanTeks(Array.from({ length: 200 }, (_, i) => `p${i}`)).length, 200);
    assert.deepEqual(periksaKeluaran("kelolaProgram", { dibuat: 0, ada: 0, dihapus: 0, peringatan: banyak }, "buatPertemuan"), []);
  });
});

describe("strukturProgram", () => {
  test("struktur sah dikembalikan sebagai salinan bersih", () => {
    const p = fixtureProgram(PROGRAM_LENGKAP);
    const s = strukturProgram(p, { tidakKosong: true });
    assert.deepEqual(s.kelas, ["A", "B"]);
    assert.equal(s.mapel.length, 7);
    assert.equal(s.fase.length, 3);
  });

  test("kolom yang hilang dibaca daftar kosong; dengan tidakKosong ditolak dengan pesan jelas", () => {
    assert.deepEqual(strukturProgram({ jenis: "bimbel" }), { kelas: [], mapel: [], fase: [] });
    const p = fixtureProgram(PROGRAM_LENGKAP);
    assert.throws(() => strukturProgram({}, { tidakKosong: true }), kodeDan("failed-precondition", "Belum ada kelas. Tambahkan minimal satu kelas."));
    assert.throws(() => strukturProgram({ ...p, kelas: [] }, { tidakKosong: true }), kodeDan("failed-precondition", "Belum ada kelas. Tambahkan minimal satu kelas."));
    assert.throws(() => strukturProgram({ ...p, mapel: [] }, { tidakKosong: true }), kodeDan("failed-precondition", "Belum ada mapel. Tambahkan minimal satu mapel."));
    assert.throws(() => strukturProgram({ ...p, fase: [] }, { tidakKosong: true }), kodeDan("failed-precondition", "Belum ada fase. Tambahkan minimal satu fase."));
  });

  test("struktur yang tersimpan tidak sah: failed-precondition dengan galat pertama", () => {
    const p = fixtureProgram(PROGRAM_LENGKAP);
    assert.throws(() => strukturProgram({ ...p, kelas: ["A", "B", "C", "D", "E"] }), (e) => {
      assert.ok(e instanceof HttpsError);
      assert.equal(e.code, "failed-precondition");
      assert.match(e.message, /Kelas maksimal 4/);
      return true;
    });
    assert.throws(() => strukturProgram({ ...p, kelas: "A" }), kodeDan("failed-precondition", "Daftar kelas harus berupa larik."));
  });
});

describe("periksaItemJadwal (A-28, bagian 3)", () => {
  const mulaiFase = awalHariWibMs(fase1.mulai);
  const sampaiFase = awalHariWibMs(geserTanggal(fase1.selesai, 1));

  test("keduanya null mengosongkan jadwal; salah satu null ditolak", () => {
    assert.equal(periksaItemJadwal(fase1, null, null), null);
    assert.equal(periksaItemJadwal(fase1, mulaiFase, null), PESAN_JADWAL_SEPARUH);
    assert.equal(periksaItemJadwal(fase1, null, mulaiFase + 2 * JAM), PESAN_JADWAL_SEPARUH);
  });

  test("tepat 00:00 WIB hari mulai fase sah, 1 ms sebelumnya di luar rentang", () => {
    assert.equal(periksaItemJadwal(fase1, mulaiFase, mulaiFase + 2 * JAM), null);
    assert.equal(periksaItemJadwal(fase1, mulaiFase - 1, mulaiFase + 2 * JAM), "Waktu di luar rentang Fase 1.");
    assert.equal(new Date(mulaiFase).toISOString(), "2027-02-28T17:00:00.000Z");
  });

  test("selesai sampai 00:00 WIB hari setelah selesai fase sah, 1 ms sesudahnya tidak", () => {
    assert.equal(periksaItemJadwal(fase1, sampaiFase - 2 * JAM, sampaiFase), null);
    assert.equal(periksaItemJadwal(fase1, sampaiFase - 2 * JAM, sampaiFase + 1), "Waktu di luar rentang Fase 1.");
    assert.equal(new Date(sampaiFase).toISOString(), "2027-03-14T17:00:00.000Z");
  });

  test("selesai harus setelah mulai (sama atau lebih awal ditolak)", () => {
    const t = mulaiFase + 5 * JAM;
    assert.equal(periksaItemJadwal(fase1, t, t), "Jam selesai harus setelah jam mulai.");
    assert.equal(periksaItemJadwal(fase1, t, t - MENIT), "Jam selesai harus setelah jam mulai.");
  });

  test("durasi 15 menit sampai 6 jam, pesan kontrak A-63", () => {
    const t = mulaiFase + 5 * JAM;
    const pesan = "Durasi pertemuan harus 15 menit sampai 6 jam.";
    assert.equal(periksaItemJadwal(fase1, t, t + 14 * MENIT), pesan);
    assert.equal(periksaItemJadwal(fase1, t, t + 15 * MENIT), null);
    assert.equal(periksaItemJadwal(fase1, t, t + 6 * JAM), null);
    assert.equal(periksaItemJadwal(fase1, t, t + 6 * JAM + 1), pesan);
  });

  test("waktu tidak sah (negatif, pecahan, di luar bilangan aman)", () => {
    assert.equal(periksaItemJadwal(fase1, -1, 5), "Waktu tidak sah.");
    assert.equal(periksaItemJadwal(fase1, 1.5, 2_000_000_000_000), "Waktu tidak sah.");
    assert.equal(periksaItemJadwal(fase1, 1, 2 ** 60), "Waktu tidak sah.");
  });
});

describe("orangPerSlot dan bangunBentrok (kontrak 8.3)", () => {
  const slot = (id, tentorUid, fasilitatorUid) => ({ id, data: { tentorUid, fasilitatorUid } });
  const pertemuan = (id, mulaiMs, selesaiMs, lebih = {}) => ({
    id,
    data: { mulai: mulaiMs === null ? null : stempel(new Date(mulaiMs).toISOString()), selesai: selesaiMs === null ? null : stempel(new Date(selesaiMs).toISOString()), ...lebih },
  });
  const T = Date.UTC(2027, 2, 1, 2, 0, 0);

  test("orangPerSlot menggabungkan tentor dan fasilitator; kolom hilang kosong", () => {
    assert.deepEqual(orangPerSlot([slot("A_pu", ["t1"], ["f1"]), slot("B_pu", [], ["f1"]), { id: "C_pu", data: {} }]), {
      A_pu: ["t1", "f1"],
      B_pu: ["f1"],
      C_pu: [],
    });
  });

  test("fasilitator yang sama di slot A dan B pada jam beririsan: peringatan orang", () => {
    const hasil = bangunBentrok(
      [pertemuan("A_pu_1", T, T + 2 * JAM), pertemuan("B_pu_1", T + JAM, T + 3 * JAM)],
      [slot("A_pu", ["t1"], ["f1"]), slot("B_pu", ["t2"], ["f1"])],
    );
    assert.deepEqual(hasil, [{ jenis: "orang", ids: ["A_pu_1", "B_pu_1"], uid: "f1" }]);
  });

  test("kelas yang sama beririsan: peringatan kelas, ids terurut", () => {
    const hasil = bangunBentrok([pertemuan("A_pu_1", T, T + 2 * JAM), pertemuan("A_ppu_1", T + 30 * MENIT, T + 3 * JAM)], []);
    assert.deepEqual(hasil, [{ jenis: "kelas", ids: ["A_ppu_1", "A_pu_1"] }]);
  });

  test("bersentuhan di ujung, beda hari, atau belum berjadwal tidak dihitung", () => {
    const slots = [slot("A_pu", [], ["f1"]), slot("B_pu", [], ["f1"])];
    assert.deepEqual(bangunBentrok([pertemuan("A_pu_1", T, T + 2 * JAM), pertemuan("B_pu_1", T + 2 * JAM, T + 4 * JAM)], slots), []);
    assert.deepEqual(bangunBentrok([pertemuan("A_pu_1", T, T + 2 * JAM), pertemuan("B_pu_1", T + 24 * JAM, T + 26 * JAM)], slots), []);
    assert.deepEqual(bangunBentrok([pertemuan("A_pu_1", T, T + 2 * JAM), pertemuan("B_pu_1", null, null)], slots), []);
  });

  test("uid yang sama di dua slot tetapi tidak beririsan, atau beririsan tanpa uid yang sama: kosong", () => {
    const ts = [pertemuan("A_pu_1", T, T + 2 * JAM), pertemuan("B_pu_1", T, T + 2 * JAM)];
    assert.deepEqual(bangunBentrok(ts, [slot("A_pu", [], ["f1"]), slot("B_pu", [], ["f2"])]), []);
    assert.deepEqual(bangunBentrok(ts, []), []);
  });

  test("kelas dan mapel dibaca dari id bila kolom hilang; dokumen tak dikenal dilewati", () => {
    const polos = (id, mulaiMs, selesaiMs) => ({ id, data: { mulai: stempel(new Date(mulaiMs).toISOString()), selesai: stempel(new Date(selesaiMs).toISOString()) } });
    const hasil = bangunBentrok([polos("A_pu_1", T, T + 2 * JAM), polos("A_ppu_1", T, T + 2 * JAM), polos("tidak-dikenal", T, T + 2 * JAM)], []);
    assert.deepEqual(hasil, [{ jenis: "kelas", ids: ["A_ppu_1", "A_pu_1"] }]);
  });

  test("semua pertemuan terjadwal ikut dihitung, bukan hanya yang diubah (dua pasang berbeda)", () => {
    const hasil = bangunBentrok(
      [
        pertemuan("A_pu_1", T, T + 2 * JAM),
        pertemuan("A_ppu_1", T, T + 2 * JAM),
        pertemuan("A_pu_2", T + 48 * JAM, T + 50 * JAM),
        pertemuan("A_ppu_2", T + 49 * JAM, T + 51 * JAM),
      ],
      [],
    );
    assert.deepEqual(hasil, [
      { jenis: "kelas", ids: ["A_ppu_1", "A_pu_1"] },
      { jenis: "kelas", ids: ["A_ppu_2", "A_pu_2"] },
    ]);
  });

  test("keluaran dipangkas sampai batas skema dan tetap lolos periksaKeluaran", () => {
    // 60 pertemuan kelas A pada jam yang sama: 1770 pasangan.
    const banyak = Array.from({ length: 60 }, (_, i) => pertemuan(`A_m${i}_1`, T, T + 2 * JAM, { kelas: "A", mapel: `m${i}` }));
    const hasil = bangunBentrok(banyak, []);
    assert.equal(hasil.length, PERINGATAN_BENTROK_MAKS);
    assert.equal(PERINGATAN_BENTROK_MAKS, 1000);
    assert.deepEqual(periksaKeluaran("kelolaProgram", { diterapkan: 1, peringatan: hasil }, "aturJadwal"), []);
    assert.notDeepEqual(periksaKeluaran("kelolaProgram", { diterapkan: 1, peringatan: [...hasil, hasil[0]] }, "aturJadwal"), []);
  });
});

/** Dokumen pendukung kesiapan dari struktur: slot dan pertemuan hasil rencana. Jadwalnya di dalam fase 1 dan tidak bertabrakan. */
function dokumenLengkap(program, { staf = true, jadwalFase1 = true, meet = true } = {}) {
  const rencana = rencanaDokumen(strukturDari(program));
  const slotDocs = rencana.slot.map((s) => ({
    id: s.id,
    data: { kelas: s.kelas, mapel: s.mapel, tentor: [], fasilitator: [], tentorUid: staf ? ["t"] : [], fasilitatorUid: staf ? ["f"] : [] },
  }));
  const pertemuanDocs = rencana.pertemuan.map((p, i) => {
    const mulai = Date.UTC(2027, 2, 1, 2, 0, 0) + i * 2 * JAM;
    const terjadwal = jadwalFase1 && p.fase === 1;
    return {
      id: p.id,
      data: {
        kelas: p.kelas,
        mapel: p.mapel,
        fase: p.fase,
        mulai: terjadwal ? stempel(new Date(mulai).toISOString()) : null,
        selesai: terjadwal ? stempel(new Date(mulai + 2 * JAM).toISOString()) : null,
      },
    };
  });
  const idMeet = meet ? rencana.pertemuan.map((p) => p.id) : [];
  return { slotDocs, pertemuanDocs, idMeet };
}

describe("bangunMasukanKesiapan: pemetaan program", () => {
  test("program lengkap: waktu Timestamp menjadi milidetik, kolom diteruskan", () => {
    const p = fixtureProgram(PROGRAM_LENGKAP);
    const { program } = bangunMasukanKesiapan(p, [], [], [], []);
    assert.equal(program.jenis, "bimbel");
    assert.deepEqual(program.kelas, ["A", "B"]);
    assert.equal(program.mapel.length, 7);
    assert.equal(program.fase.length, 3);
    assert.equal(program.berakhirMs, Date.parse("2027-04-26T00:00:00Z"));
    assert.equal(program.abstrakHari, 14);
    assert.equal(program.pertemuanDibuat, true);
    assert.deepEqual(program.peserta, { bukaMs: Date.parse("2027-01-05T01:00:00Z"), tutupMs: Date.parse("2027-02-20T16:59:00Z"), kuota: 200 });
    assert.deepEqual(program.tentor, { bukaMs: Date.parse("2027-01-05T01:00:00Z"), tutupMs: Date.parse("2027-02-20T16:59:00Z"), kuota: 14 });
    assert.deepEqual(program.fasilitator, { bukaMs: Date.parse("2027-01-05T01:00:00Z"), tutupMs: Date.parse("2027-02-20T16:59:00Z"), kuota: 14 });
    assert.deepEqual(program.panduan, { peserta: "Panduan peserta.", tentor: "Panduan tentor.", fasilitator: "Panduan fasilitator." });
  });

  test("waktu berupa angka (keadaan yang akan disimpan) juga dibaca; selain itu null", () => {
    const { program } = bangunMasukanKesiapan(
      { jenis: "bimbel", berakhir: 1_800_000_000_000, buka: 5, tutup: "kemarin", kuota: 10, pendaftaran: { tentor: { buka: null, tutup: 7, kuota: 3 } } },
      [],
      [],
      [],
      [],
    );
    assert.equal(program.berakhirMs, 1_800_000_000_000);
    assert.deepEqual(program.peserta, { bukaMs: 5, tutupMs: null, kuota: 10 });
    assert.deepEqual(program.tentor, { bukaMs: null, tutupMs: 7, kuota: 3 });
    assert.deepEqual(program.fasilitator, { bukaMs: null, tutupMs: null, kuota: null });
  });

  test("poin kosong: abstrakHari memakai nilai bawaan; poin terisi dipakai", () => {
    assert.equal(bangunMasukanKesiapan({ jenis: "bimbel" }, [], [], [], []).program.abstrakHari, POIN_BAWAAN.abstrakHari);
    assert.equal(bangunMasukanKesiapan({ jenis: "bimbel", poin: {} }, [], [], [], []).program.abstrakHari, POIN_BAWAAN.abstrakHari);
    assert.equal(bangunMasukanKesiapan({ jenis: "bimbel", poin: { abstrakHari: 30 } }, [], [], [], []).program.abstrakHari, 30);
    const p = fixtureProgram("abstrakHari 30 menggeser batas berakhir");
    assert.equal(bangunMasukanKesiapan(p, [], [], [], []).program.abstrakHari, 30);
  });

  test("dokumen draf kosong: semua kolom hilang dibaca kosong tanpa galat", () => {
    const { program, slot, pertemuan, jumlah } = bangunMasukanKesiapan(fixtureProgram("bimbel draf kosong"), [], [], [], []);
    assert.equal(program.jenis, "bimbel");
    assert.deepEqual([program.kelas, program.mapel, program.fase], [[], [], []]);
    assert.equal(program.berakhirMs, null);
    assert.equal(program.pertemuanDibuat, false);
    assert.deepEqual(program.peserta, { bukaMs: null, tutupMs: null, kuota: null });
    assert.deepEqual(program.panduan, { peserta: "", tentor: "", fasilitator: "" });
    assert.deepEqual([slot, pertemuan], [[], []]);
    assert.deepEqual(jumlah, { menunggu: 0, diterima: 0, ditolak: 0, pesertaDiterimaTanpaKelas: 0 });
  });

  test("bentuk salah dibaca kosong, tidak melempar galat dan tidak mengubah masukan", () => {
    const aneh = { jenis: "bimbel", kelas: "A", mapel: null, fase: {}, pendaftaran: "x", poin: [], panduan: 5, kuota: NaN, berakhir: "besok", pertemuanDibuat: "ya" };
    const salinan = structuredClone(aneh);
    const { program } = bangunMasukanKesiapan(aneh, [], [], [], []);
    assert.deepEqual([program.kelas, program.mapel, program.fase], [[], [], []]);
    assert.equal(program.berakhirMs, null);
    assert.equal(program.pertemuanDibuat, false);
    assert.equal(program.peserta.kuota, null);
    assert.equal(program.abstrakHari, POIN_BAWAAN.abstrakHari);
    assert.deepEqual(aneh, salinan);
  });

  test("jenis selain bimbel dibaca seminar: hasil kesiapan kosong", () => {
    for (const jenis of ["seminar", undefined, "lainnya"]) {
      const m = bangunMasukanKesiapan({ jenis, judul: "Seminar" }, [], [], [], []);
      assert.equal(m.program.jenis, "seminar");
      assert.deepEqual(hitungKesiapan(m), { tahap: "mulaiKelas", blokir: [], peringatan: [] });
    }
    assert.deepEqual(hitungKesiapan(bangunMasukanKesiapan(fixtureProgram("seminar lama dengan kuota besar"), [], [], [], [])), {
      tahap: "mulaiKelas",
      blokir: [],
      peringatan: [],
    });
  });
});

describe("bangunMasukanKesiapan: slot, pertemuan, pendaftar", () => {
  // Hanya dokumen yang ada di rencana struktur yang dihitung (A-206), jadi program contoh ini punya struktur.
  const BERSTRUKTUR = {
    jenis: "bimbel",
    kelas: ["A"],
    mapel: ["pu", "ppu", "pbm", "pk"].map((id) => ({ id, nama: `Mapel ${id}`, singkatan: id.toUpperCase() })),
    fase: [
      { no: 1, nama: "Fase 1", mulai: "2027-03-01", selesai: "2027-03-14" },
      { no: 2, nama: "Fase 2", mulai: "2027-03-15", selesai: "2027-03-28" },
      { no: 3, nama: "Fase 3", mulai: "2027-03-29", selesai: "2027-04-11" },
    ],
  };

  test("jumlah tentor dan fasilitator dari larik uid; larik nama sebagai cadangan; kosong nol", () => {
    const { slot } = bangunMasukanKesiapan(
      BERSTRUKTUR,
      [
        { id: "A_pu", data: { tentorUid: ["t1", "t2"], fasilitatorUid: ["f1"] } },
        { id: "A_ppu", data: { tentor: [{ uid: "t1", nama: "Budi" }], fasilitator: [] } },
        { id: "A_pbm", data: { tentorUid: [], fasilitatorUid: [] } },
        { id: "A_pk", data: {} },
      ],
      [],
      [],
      [],
    );
    assert.deepEqual(slot, [
      { id: "A_pu", jumlahTentor: 2, jumlahFasilitator: 1 },
      { id: "A_ppu", jumlahTentor: 1, jumlahFasilitator: 0 },
      { id: "A_pbm", jumlahTentor: 0, jumlahFasilitator: 0 },
      { id: "A_pk", jumlahTentor: 0, jumlahFasilitator: 0 },
    ]);
  });

  test("pertemuan: fase dari kolom atau id, jadwal ke milidetik, adaMeet hanya untuk id bertautan", () => {
    const mulai = stempel("2027-03-01T01:00:00Z");
    const selesai = stempel("2027-03-01T03:00:00Z");
    const { pertemuan } = bangunMasukanKesiapan(
      BERSTRUKTUR,
      [],
      [
        { id: "A_pu_1", data: { fase: 1, mulai, selesai } },
        { id: "A_pu_2", data: { mulai: null, selesai: null } },
        { id: "A_pu_3", data: { fase: 3, mulai, selesai: null } },
      ],
      ["A_pu_1", "Z_pu_1"],
      [],
    );
    assert.deepEqual(pertemuan, [
      { id: "A_pu_1", fase: 1, mulaiMs: Date.parse("2027-03-01T01:00:00Z"), selesaiMs: Date.parse("2027-03-01T03:00:00Z"), adaMeet: true },
      { id: "A_pu_2", fase: 2, mulaiMs: null, selesaiMs: null, adaMeet: false },
      { id: "A_pu_3", fase: 3, mulaiMs: Date.parse("2027-03-01T01:00:00Z"), selesaiMs: null, adaMeet: false },
    ]);
  });

  test("slot dan pertemuan di luar struktur sekarang tidak dihitung; struktur yang belum sah: semua dihitung apa adanya", () => {
    const slotDocs = ["A_pu", "B_pu", "A_lbe"].map((id) => ({ id, data: { tentorUid: [], fasilitatorUid: [] } }));
    const pertemuanDocs = [
      { id: "A_pu_1", data: { fase: 1 } },
      { id: "B_pu_1", data: { fase: 1 } },
      { id: "A_lbe_1", data: { fase: 1 } },
      { id: "A_pu_4", data: { fase: 4 } },
      { id: "aneh", data: {} },
    ];
    const sah = bangunMasukanKesiapan(BERSTRUKTUR, slotDocs, pertemuanDocs, [], []);
    assert.deepEqual(sah.slot.map((s) => s.id), ["A_pu"]);
    assert.deepEqual(sah.pertemuan.map((p) => p.id), ["A_pu_1"]);

    // Butir "belum punya tentor", "belum berjadwal", dan seterusnya mengikuti: kelas dan mapel yang sudah dihapus tidak disebut.
    const pesan = hitungKesiapan(sah).peringatan.map((b) => b.pesan).join(" ");
    assert.match(pesan, /1 slot belum punya tentor: A_pu\./);
    assert.match(pesan, /1 pertemuan fase 1 belum punya tautan Meet: A_pu_1\./);
    assert.doesNotMatch(pesan, /B_pu|A_lbe/);

    const rusak = bangunMasukanKesiapan({ ...BERSTRUKTUR, kelas: ["A", "A"] }, slotDocs, pertemuanDocs, [], []);
    assert.deepEqual(rusak.slot.map((s) => s.id), ["A_pu", "B_pu", "A_lbe"]);
    assert.deepEqual(rusak.pertemuan.map((p) => [p.id, p.fase]), [["A_pu_1", 1], ["B_pu_1", 1], ["A_lbe_1", 1], ["A_pu_4", 4], ["aneh", 0]]);
  });

  test("jumlah pendaftar: menunggu dari semua peran; tanpa kelas hanya peserta diterima", () => {
    const d = (id, status, peran, kelas) => ({ id, data: { status, peran, kelas } });
    const { jumlah } = bangunMasukanKesiapan(
      { jenis: "bimbel", kelas: ["A"] },
      [],
      [],
      [],
      [
        d("p1", "menunggu", "peserta", null),
        d("p2", "menunggu", "tentor", null),
        d("p3", "menunggu", "fasilitator", null),
        d("p4", "menunggu", undefined, null),
        d("p5", "diterima", "peserta", "A"),
        d("p6", "diterima", "peserta", null),
        d("p7", "diterima", "", undefined),
        d("p8", "diterima", undefined, ""),
        d("p9", "diterima", "tentor", null),
        d("p10", "diterima", "fasilitator", null),
        d("p11", "ditolak", "peserta", null),
        d("p12", "tidak-dikenal", "peserta", null),
      ],
    );
    assert.deepEqual(jumlah, { menunggu: 4, diterima: 6, ditolak: 1, pesertaDiterimaTanpaKelas: 3 });
  });

  test("peserta diterima yang kelasnya sudah tidak ada di program dihitung tanpa kelas (A-212)", () => {
    const d = (id, status, peran, kelas) => ({ id, data: { status, peran, kelas } });
    const { jumlah } = bangunMasukanKesiapan(
      { jenis: "bimbel", kelas: ["A"] },
      [],
      [],
      [],
      [d("p1", "diterima", "peserta", "A"), d("p2", "diterima", "peserta", "B"), d("p3", "diterima", undefined, "B"), d("p4", "menunggu", "peserta", "B"), d("p5", "diterima", "tentor", "B")],
    );
    assert.deepEqual(jumlah, { menunggu: 1, diterima: 4, ditolak: 0, pesertaDiterimaTanpaKelas: 2 });
  });
});

describe("bangunMasukanKesiapan dengan hitungKesiapan", () => {
  const lengkap = () => {
    const program = fixtureProgram(PROGRAM_LENGKAP);
    return { program, ...dokumenLengkap(program) };
  };
  const hitung = (program, d, pendaftar = []) => hitungKesiapan(bangunMasukanKesiapan(program, d.slotDocs, d.pertemuanDocs, d.idMeet, pendaftar));
  const kode = (daftar) => daftar.map((b) => b.kode);

  test("program lengkap 2 x 7 x 3 dengan staf, jadwal fase 1, dan Meet: tidak ada blokir dan peringatan", () => {
    const { program, ...d } = lengkap();
    assert.equal(d.slotDocs.length, 14);
    assert.equal(d.pertemuanDocs.length, 42);
    assert.deepEqual(hitung(program, d), { tahap: "mulaiKelas", blokir: [], peringatan: [] });
  });

  test("program draf kosong: blokir struktur, berakhir, pertemuan belum dibuat, dan kuota peserta; tahap terbit", () => {
    const h = hitungKesiapan(bangunMasukanKesiapan(fixtureProgram("bimbel draf kosong"), [], [], [], []));
    assert.equal(h.tahap, "terbit");
    assert.deepEqual(kode(h.blokir), ["kelasKosong", "mapelKosong", "faseKosong", "berakhirKosong", "pertemuanBelumDibuat", "kuotaPeserta"]);
    assert.deepEqual(periksaKeluaran("kelolaProgram", h, "kesiapan"), []);
  });

  test("struktur lengkap tetapi pertemuan belum dibuat: hanya blokir pertemuanBelumDibuat", () => {
    const { program, ...d } = lengkap();
    const h = hitung({ ...program, pertemuanDibuat: false }, { slotDocs: [], pertemuanDocs: [], idMeet: [] });
    assert.deepEqual(kode(h.blokir), ["pertemuanBelumDibuat"]);
    assert.equal(h.tahap, "terbit");
    assert.deepEqual(kode(hitung({ ...program, pertemuanDibuat: true }, d).blokir), []);
  });

  test("slot tanpa staf dan jadwal fase 1 kosong menjadi peringatan mulaiKelas, bukan blokir", () => {
    const program = fixtureProgram(PROGRAM_LENGKAP);
    const d = dokumenLengkap(program, { staf: false, jadwalFase1: false, meet: false });
    const h = hitung(program, d);
    assert.deepEqual(h.blokir, []);
    assert.equal(h.tahap, "mulaiKelas");
    assert.deepEqual(kode(h.peringatan), ["slotTanpaTentor", "slotTanpaFasilitator", "pertemuanBelumBerjadwal", "pertemuanTanpaMeet"]);
    assert.match(h.peringatan[0].pesan, /^14 slot belum punya tentor: A_pu, A_ppu, A_pbm, A_pk, A_lbi dan 9 lainnya\.$/);
    assert.match(h.peringatan[2].pesan, /^14 pertemuan fase 1 belum berjadwal/);
    assert.deepEqual(periksaKeluaran("kelolaProgram", h, "kesiapan"), []);
  });

  test("jadwal hanya terisi separuh (mulai saja) tetap dianggap belum berjadwal", () => {
    const program = fixtureProgram(PROGRAM_LENGKAP);
    const d = dokumenLengkap(program);
    d.pertemuanDocs.find((p) => p.id === "A_pu_1").data.selesai = null;
    const h = hitung(program, d);
    assert.deepEqual(kode(h.peringatan), ["pertemuanBelumBerjadwal"]);
    assert.match(h.peringatan[0].pesan, /^1 pertemuan fase 1 belum berjadwal: A_pu_1\.$/);
  });

  test("jadwal yang bertabrakan dihitung dari semua fase di struktur sekarang, kelas dan mapelnya dari id (A-207)", () => {
    const program = fixtureProgram(PROGRAM_LENGKAP);
    const d = dokumenLengkap(program);
    // `hitungKesiapanProgram` hanya membaca kolom ini dari pertemuan.
    d.pertemuanDocs = d.pertemuanDocs.map(({ id, data: { fase, mulai, selesai } }) => ({ id, data: { fase, mulai, selesai } }));
    const bersamaan = { mulai: stempel("2027-03-16T01:00:00Z"), selesai: stempel("2027-03-16T03:00:00Z") };
    for (const id of ["A_pu_2", "B_pu_2"]) Object.assign(d.pertemuanDocs.find((p) => p.id === id).data, bersamaan);
    const h = hitung(program, d);
    assert.deepEqual(h.blokir, []);
    assert.deepEqual(h.peringatan, [
      { kode: "jadwalBentrok", pesan: "2 jadwal bertabrakan. Periksa di langkah Jadwal.", langkah: "jadwal" },
    ], "tentor dan fasilitator kedua kelas orang yang sama");
    assert.deepEqual(periksaKeluaran("kelolaProgram", h, "kesiapan"), []);

    // Kelas C sudah dihapus dari struktur tetapi dokumennya belum diselaraskan: bentroknya tidak disebut.
    d.slotDocs.push({ id: "C_pu", data: { tentorUid: ["t"], fasilitatorUid: ["f"] } });
    d.pertemuanDocs.push({ id: "C_pu_2", data: { fase: 2, ...bersamaan } });
    assert.equal(hitung(program, d).peringatan[0].pesan, "2 jadwal bertabrakan. Periksa di langkah Jadwal.");
  });

  test("Meet hanya untuk sebagian pertemuan fase 1: sisanya dilaporkan", () => {
    const program = fixtureProgram(PROGRAM_LENGKAP);
    const d = dokumenLengkap(program);
    d.idMeet = d.pertemuanDocs.filter((p) => p.id !== "B_pm_1").map((p) => p.id);
    const h = hitung(program, d);
    assert.deepEqual(kode(h.peringatan), ["pertemuanTanpaMeet"]);
    assert.match(h.peringatan[0].pesan, /^1 pertemuan fase 1 belum punya tautan Meet: B_pm_1\. /);
  });

  test("hitungKesiapanProgram: tautan Meet yang hilang tidak disebut lagi sejak program berakhir (A-219)", async () => {
    const program = fixtureProgram(PROGRAM_LENGKAP);
    const d = dokumenLengkap(program);
    const isi = { slot: d.slotDocs, pertemuan: d.pertemuanDocs };
    // Firestore tiruan: hanya subkoleksi program yang dibaca; `meet` sudah kosong.
    const kueri = (nama) => ({ select: () => kueri(nama), get: async () => ({ docs: (isi[nama] ?? []).map((x) => ({ id: x.id, data: () => x.data })) }) });
    const db = { collection: () => ({ doc: () => ({ collection: kueri }) }) };
    const peringatan = async (isiProgram, sekarangMs) => kode((await hitungKesiapanProgram(db, "p1", isiProgram, sekarangMs)).peringatan);

    const akhir = program.berakhir.toMillis();
    assert.deepEqual(await peringatan(program, akhir - 1), ["pertemuanTanpaMeet"]);
    assert.deepEqual(await peringatan(program, akhir), []);
    assert.deepEqual(await peringatan({ ...program, berakhir: akhir }, akhir), [], "waktu milidetik (keadaan yang akan disimpan)");
    assert.deepEqual(await peringatan({ ...program, status: "selesai" }, akhir - 1), [], "ditandai selesai lebih awal");
  });

  test("peserta tanpa kelas dan pendaftar menunggu menumpuk (lebih dari 10) menjadi peringatan", () => {
    const { program, ...d } = lengkap();
    const menunggu = Array.from({ length: 11 }, (_, i) => ({ id: `m${i}`, data: { status: "menunggu", peran: i % 2 ? "tentor" : "peserta", kelas: null } }));
    const tanpaKelas = { id: "d1", data: { status: "diterima", peran: "peserta", kelas: null } };
    const h = hitung(program, d, [...menunggu, tanpaKelas]);
    assert.deepEqual(kode(h.peringatan), ["pesertaTanpaKelas", "pendaftarMenumpuk"]);
    assert.equal(kode(hitung(program, d, menunggu.slice(0, 10)).peringatan).includes("pendaftarMenumpuk"), false);
  });

  test("peringatan pendaftaran: tanpa tanggal, panduan kosong, kuota tidak sah (staf null)", () => {
    const { program, ...d } = lengkap();
    const polos = { ...program, panduan: { peserta: "", tentor: "Ada", fasilitator: "Ada" }, pendaftaran: { ...program.pendaftaran, tentor: { ...program.pendaftaran.tentor, kuota: null, buka: null } } };
    const h = hitung(polos, d);
    assert.equal(h.tahap, "bukaPendaftaran");
    assert.deepEqual(h.blokir, []);
    assert.deepEqual(new Set(kode(h.peringatan)), new Set(["panduanPeserta", "waktuDaftarTentor", "kuotaTentor"]));
    assert.equal(h.peringatan.length, 3);

    // Begitu tanggal buka dan tutup tentor terisi, kuota yang kosong menahan terbit (A-209).
    const terbuka = hitung({ ...polos, pendaftaran: { ...polos.pendaftaran, tentor: { ...program.pendaftaran.tentor, kuota: null } } }, d);
    assert.deepEqual([terbuka.tahap, kode(terbuka.blokir), kode(terbuka.peringatan)], ["terbit", ["kuotaTentor"], ["panduanPeserta"]]);
  });

  test("berakhir terlalu awal atau struktur melebihi batas: blokir, tahap terbit", () => {
    const { program, ...d } = lengkap();
    const awal = hitung({ ...program, berakhir: stempel("2027-04-12T00:00:00Z") }, d);
    assert.deepEqual(kode(awal.blokir), ["berakhirTerlaluAwal"]);
    assert.match(awal.blokir[0].pesan, /^Tanggal berakhir harus minimal 25 April 2027\.$/);
    assert.equal(awal.tahap, "terbit");
    const kelebihan = hitung({ ...program, kelas: ["A", "B", "C", "D", "E"] }, d);
    assert.ok(kode(kelebihan.blokir).includes("kelasTidakSah"));
  });
});

// ---------------------------------------------------------------------------------------------
// Perbaikan-B (tinjauan independen): gerbang terbit memeriksa kesesuaian dokumen, struktur yang hilang, pembacaan bentrok
// yang gagal tidak menggagalkan jadwal yang sudah tersimpan, dan pembersihan salinan setengah jadi dicatat.
// Fungsi baru diakses lewat namespace supaya satu fungsi yang belum ada hanya menggagalkan tesnya sendiri.
// ---------------------------------------------------------------------------------------------

const Sinkron = await import("../../lib/bimbel/program/sinkron.js");
const Jadwal = await import("../../lib/bimbel/program/jadwalPembantu.js");

describe("bangunMasukanKesiapan dengan hitungKesiapan: dokumen harus menutupi rencana struktur (pertemuanTidakSinkron)", () => {
  const kode = (daftar) => daftar.map((b) => b.kode);
  const hitung = (program, d) => hitungKesiapan(bangunMasukanKesiapan(program, d.slotDocs, d.pertemuanDocs, d.idMeet, []));

  test("kelas ditambah sesudah pertemuan dibuat: blokir sampai dokumen kelas baru ada", () => {
    const program = fixtureProgram(PROGRAM_LENGKAP);
    const d = dokumenLengkap(program);
    const dengan = { ...program, kelas: ["A", "B", "C"] };
    const h = hitung(dengan, d);
    assert.deepEqual(kode(h.blokir), ["pertemuanTidakSinkron"]);
    assert.equal(h.blokir[0].pesan, "Slot atau pertemuan belum sesuai struktur. Tekan Selaraskan pertemuan di langkah Struktur.");
    assert.equal(h.blokir[0].langkah, "struktur");
    assert.equal(h.tahap, "terbit");
    assert.deepEqual(periksaKeluaran("kelolaProgram", h, "kesiapan"), []);
    // sesudah sinkron (dokumen untuk kelas C dibuat dari rencana) bersih lagi
    assert.deepEqual(kode(hitung(dengan, dokumenLengkap(dengan)).blokir), []);
  });

  test("fase ditambah sesudah pertemuan dibuat: blokir; pertemuan fase lama tidak cukup", () => {
    const program = fixtureProgram(PROGRAM_LENGKAP);
    const d = dokumenLengkap(program);
    const fase4 = { no: 4, nama: "Fase 4", mulai: "2027-04-12", selesai: "2027-04-18" };
    const dengan = { ...program, fase: [...program.fase, fase4], berakhir: stempel("2027-05-30T00:00:00Z") };
    assert.deepEqual(kode(hitung(dengan, d).blokir), ["pertemuanTidakSinkron"]);
    assert.deepEqual(kode(hitung(dengan, dokumenLengkap(dengan)).blokir), []);
  });

  test("slot yang hilang walau semua pertemuan ada diblokir; slot berstaf yang yatim tidak", () => {
    const program = fixtureProgram(PROGRAM_LENGKAP);
    const d = dokumenLengkap(program);
    const tanpaSlot = { ...d, slotDocs: d.slotDocs.filter((s) => s.id !== "A_pk") };
    assert.deepEqual(kode(hitung(program, tanpaSlot).blokir), ["pertemuanTidakSinkron"]);
    const yatim = { ...d, slotDocs: [...d.slotDocs, { id: "C_pu", data: { tentorUid: ["t"], fasilitatorUid: [] } }] };
    assert.deepEqual(kode(hitung(program, yatim).blokir), []);
  });
});

describe("dimensiHilang (kelas dan mapel yang ada di struktur lama tetapi tidak di yang baru)", () => {
  const mapel = (...ids) => ids.map((id) => ({ id, nama: `Mapel ${id}`, singkatan: id.toUpperCase() }));

  test("yang hilang dilaporkan menurut urutan struktur lama; penambahan dan urutan baru tidak dihitung", () => {
    const lama = { kelas: ["A", "B", "C"], mapel: mapel("pu", "pk", "pm") };
    assert.deepEqual(Sinkron.dimensiHilang(lama, { kelas: ["C", "A"], mapel: mapel("pm", "pu", "lbi") }), { kelas: ["B"], mapel: ["pk"] });
    assert.deepEqual(Sinkron.dimensiHilang(lama, { kelas: ["A", "B", "C", "D"], mapel: mapel("pu", "pk", "pm", "bi") }), { kelas: [], mapel: [] });
    assert.deepEqual(Sinkron.dimensiHilang(lama, { kelas: [], mapel: [] }), { kelas: ["A", "B", "C"], mapel: ["pu", "pk", "pm"] });
  });

  test("kolom yang hilang atau rusak dibaca kosong, tidak melempar galat", () => {
    assert.deepEqual(Sinkron.dimensiHilang({}, { kelas: ["A"] }), { kelas: [], mapel: [] });
    assert.deepEqual(Sinkron.dimensiHilang({ kelas: "A", mapel: 5 }, {}), { kelas: [], mapel: [] });
    assert.deepEqual(Sinkron.dimensiHilang({ kelas: ["A", 7, null, "", "B"], mapel: [null, "pu", { id: 3 }, { id: "" }, { id: "pk" }] }, {}), { kelas: ["A", "B"], mapel: ["pk"] });
    // struktur baru yang rusak membuat semuanya tampak hilang (pemeriksa struktur sudah menolaknya lebih dulu)
    assert.deepEqual(Sinkron.dimensiHilang({ kelas: ["A"], mapel: mapel("pu") }, { kelas: "A", mapel: null }), { kelas: ["A"], mapel: ["pu"] });
  });

  test("tidak mengubah masukan", () => {
    const lama = Object.freeze({ kelas: Object.freeze(["A", "B"]), mapel: Object.freeze(mapel("pu")) });
    const baru = Object.freeze({ kelas: Object.freeze(["A"]), mapel: Object.freeze(mapel("pu")) });
    assert.deepEqual(Sinkron.dimensiHilang(lama, baru), { kelas: ["B"], mapel: [] });
  });
});

describe("peringatanBentrokAman: pembacaan peringatan yang gagal tidak menggagalkan jadwal yang sudah tersimpan", () => {
  const dbGagal = (galat) => ({
    collection: () => ({ doc: () => ({ collection: () => ({ get: () => Promise.reject(galat) }) }) }),
  });
  const dbSehat = (pertemuan, slot) => ({
    collection: () => ({
      doc: () => ({
        collection: (nama) => ({
          get: async () => ({ docs: (nama === "pertemuan" ? pertemuan : slot).map(({ id, data }) => ({ id, data: () => data })) }),
        }),
      }),
    }),
  });

  test("galat baca: daftar kosong, tidak melempar, dicatat tanpa data pribadi (hanya id program dan kode)", async () => {
    const catatan = [];
    const galat = Object.assign(new Error("Layanan tidak tersedia untuk program/prog-1/slot/uid-rahasia"), { code: 14 });
    const hasil = await Jadwal.peringatanBentrokAman(dbGagal(galat), "prog-1", (pesan, data) => catatan.push({ pesan, data }));
    assert.deepEqual(hasil, []);
    assert.equal(catatan.length, 1);
    assert.match(catatan[0].pesan, /peringatan bentrok/);
    assert.deepEqual(catatan[0].data, { programId: "prog-1", kode: "14" });
  });

  test("galat yang bukan Error (teks atau objek polos) tetap tidak melempar", async () => {
    const catatan = [];
    assert.deepEqual(await Jadwal.peringatanBentrokAman(dbGagal("mati"), "prog-1", (p, d) => catatan.push(d)), []);
    assert.deepEqual(await Jadwal.peringatanBentrokAman(dbGagal({ code: "unavailable" }), "prog-1", (p, d) => catatan.push(d)), []);
    assert.equal(catatan.length, 2);
    assert.deepEqual(catatan.map((d) => d.kode), ["tidak-dikenal", "unavailable"]);
  });

  test("baca berhasil: hasilnya sama dengan hitungPeringatanBentrok dan tidak ada catatan", async () => {
    const T = Date.UTC(2027, 2, 1, 2, 0, 0);
    const pertemuan = ["A_pu_1", "A_pk_1"].map((id) => ({
      id,
      data: { kelas: "A", mapel: id.split("_")[1], mulai: stempel(new Date(T).toISOString()), selesai: stempel(new Date(T + 2 * JAM).toISOString()) },
    }));
    const catatan = [];
    const db = dbSehat(pertemuan, []);
    const hasil = await Jadwal.peringatanBentrokAman(db, "prog-1", (p, d) => catatan.push(d));
    assert.deepEqual(hasil, await Jadwal.hitungPeringatanBentrok(db, "prog-1"));
    assert.deepEqual(hasil, [{ jenis: "kelas", ids: ["A_pk_1", "A_pu_1"] }]);
    assert.deepEqual(catatan, []);
  });
});

describe("bersihkanProgramSetengahJadi: kegagalan pembersihan tidak menutupi galat asli dan tidak diam", () => {
  const ref = { id: "prog-salin-1", path: "program/prog-salin-1" };

  test("pembersihan berhasil: pohon program dihapus dan tidak ada catatan", async () => {
    const dihapus = [];
    const catatan = [];
    await Sinkron.bersihkanProgramSetengahJadi({ recursiveDelete: async (r) => void dihapus.push(r) }, ref, (p, d) => catatan.push(d));
    assert.deepEqual(dihapus, [ref]);
    assert.deepEqual(catatan, []);
  });

  test("pembersihan gagal: tidak melempar, dicatat tanpa data pribadi", async () => {
    const catatan = [];
    const galat = Object.assign(new Error("Penghapusan ditolak: program/prog-salin-1/slot/A_pu"), { code: 7 });
    await Sinkron.bersihkanProgramSetengahJadi({ recursiveDelete: async () => Promise.reject(galat) }, ref, (pesan, data) => catatan.push({ pesan, data }));
    assert.equal(catatan.length, 1);
    assert.match(catatan[0].pesan, /setengah jadi/);
    assert.deepEqual(catatan[0].data, { programId: "prog-salin-1", kode: "7" });
  });

  test("galat sinkron dari recursiveDelete (bukan janji) juga tidak melempar", async () => {
    const catatan = [];
    await Sinkron.bersihkanProgramSetengahJadi(
      {
        recursiveDelete: () => {
          throw new Error("langsung gagal");
        },
      },
      ref,
      (p, d) => catatan.push(d),
    );
    assert.deepEqual(catatan, [{ programId: "prog-salin-1", kode: "Error" }]);
  });
});
