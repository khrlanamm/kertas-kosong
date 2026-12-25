// Tes unit kaskade tingkat program dan data uji (kontrak bagian 4.15, 8.3, 8.4, 8.10, 12; amandemen A-09, A-31, A-56).
// Bagian murni: tanpa emulator. Firestore dan Storage diganti pengganti kecil di memori supaya halaman, urutan, dan keputusan
// bisa diuji sebelum tes alur emulator (`alur-bimbel-program-hapus.test.mjs`).
import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { describe, test } from "node:test";

const K = await import("../../lib/bimbel/kaskade.js");
const U = await import("../../lib/bimbel/program/isiDataUji.js");
const S = await import("../../lib/bimbel/skema.js");
const P = await import("../../lib/pendaftaran.js");

// lib/ berformat CommonJS: pakai HttpsError dari require supaya instanceof cocok dengan kelas milik lib.
const { HttpsError } = createRequire(import.meta.url)("firebase-functions/v2/https");

const galatHttps = (kode, pesan) => (e) => {
  assert.ok(e instanceof HttpsError, `bukan HttpsError: ${e}`);
  assert.equal(e.code, kode);
  if (pesan !== undefined) assert.equal(e.message, pesan);
  return true;
};

// ---------------------------------------------------------------------------------------------
// Pengganti Firestore dan Storage di memori

/** Firestore palsu: koleksi datar, query `where == ... limit`, transaksi yang baru menulis saat selesai. */
function buatDbPalsu(awal) {
  const koleksi = Object.fromEntries(Object.entries(awal).map(([nama, isi]) => [nama, new Map(Object.entries(isi))]));
  const log = { transaksi: 0, tulis: [] };
  const refDari = (nama, id) => ({ nama, id });
  const snapDari = (nama, id) => ({ id, ref: refDari(nama, id), data: () => structuredClone(koleksi[nama].get(id)) });
  const db = {
    koleksi,
    log,
    collection(nama) {
      return {
        where(kolom, op, nilai) {
          assert.equal(op, "==");
          return {
            limit(n) {
              return { nama, kolom, nilai, n };
            },
          };
        },
      };
    },
    async runTransaction(fn) {
      log.transaksi += 1;
      const antrean = [];
      const tx = {
        async get(q) {
          const docs = [...koleksi[q.nama].entries()]
            .filter(([, d]) => d[q.kolom] === q.nilai)
            .slice(0, q.n)
            .map(([id]) => snapDari(q.nama, id));
          return { docs, size: docs.length, empty: docs.length === 0 };
        },
        delete(ref) {
          antrean.push({ jenis: "hapus", ref });
        },
        update(ref, data) {
          antrean.push({ jenis: "ubah", ref, data });
        },
      };
      const hasil = await fn(tx);
      for (const t of antrean) {
        log.tulis.push(t);
        if (t.jenis === "hapus") koleksi[t.ref.nama].delete(t.ref.id);
        else koleksi[t.ref.nama].set(t.ref.id, { ...koleksi[t.ref.nama].get(t.ref.id), ...t.data });
      }
      return hasil;
    },
  };
  return db;
}

/** Bucket palsu: daftar nama berkas, `getFiles` berhalaman dengan token. */
function buatBucketPalsu(nama) {
  const berkas = new Set(nama);
  const log = { panggilanDaftar: 0, hapus: 0, opsiHapus: [] };
  const bucket = {
    berkas,
    log,
    async getFiles(opsi) {
      log.panggilanDaftar += 1;
      assert.equal(opsi.autoPaginate, false);
      const urut = [...berkas].filter((n) => n.startsWith(opsi.prefix)).sort();
      const mulai = opsi.pageToken === undefined ? 0 : urut.indexOf(opsi.pageToken);
      const halaman = urut.slice(mulai, mulai + opsi.maxResults);
      const berikut = urut[mulai + opsi.maxResults];
      const files = halaman.map((n) => ({
        name: n,
        async delete(o) {
          log.hapus += 1;
          log.opsiHapus.push(o);
          berkas.delete(n);
        },
      }));
      return [files, berikut === undefined ? null : { pageToken: berikut }, {}];
    },
  };
  return bucket;
}

// ---------------------------------------------------------------------------------------------
// Awalan Storage

describe("awalan Storage", () => {
  test("awalanStorageProgram: foto, materi, dan berkas jawaban formulir dengan garis miring penutup", () => {
    assert.deepEqual(K.awalanStorageProgram("p1"), ["foto/p1/", "materi/p1/", "jawaban/p1/"]);
    assert.deepEqual(K.awalanStorageProgram("Ab-9_x"), ["foto/Ab-9_x/", "materi/Ab-9_x/", "jawaban/Ab-9_x/"]);
  });

  test("awalanStorageProgram dan awalanStorageUjian menolak id yang bukan id dokumen aman", () => {
    for (const id of ["", ".", "..", "a/b", "a b", "_a", "x".repeat(129), 5, null, undefined]) {
      assert.throws(() => K.awalanStorageProgram(id), Error, JSON.stringify(id));
      assert.throws(() => K.awalanStorageUjian(id), Error, JSON.stringify(id));
    }
    assert.equal(K.awalanStorageUjian("u1"), "soal/u1/");
  });

  test("awalanStorageSah: hanya kategori foto, materi, soal, jawaban dengan id aman dan garis miring penutup", () => {
    for (const ok of ["foto/p1/", "materi/p1/", "soal/ujian-1/", "foto/A_b-1/", "jawaban/p1/"]) assert.equal(K.awalanStorageSah(ok), true, ok);
    for (const salah of [
      "",
      "foto/",
      "foto//",
      "foto",
      "foto/p1",
      "foto/p1/x/",
      "foto/../",
      "foto/./",
      "bank/u1/",
      "FOTO/p1/",
      "/foto/p1/",
      "foto/p 1/",
      "materi/p1//",
      5,
      null,
      undefined,
    ]) {
      assert.equal(K.awalanStorageSah(salah), false, JSON.stringify(salah));
    }
  });

  test("awalan `prog1/` tidak cocok dengan berkas program `prog10`", () => {
    const [foto] = K.awalanStorageProgram("prog1");
    assert.ok("foto/prog1/u/formal".startsWith(foto));
    assert.ok(!"foto/prog10/u/formal".startsWith(foto));
  });
});

// ---------------------------------------------------------------------------------------------
// Kelayakan, konfirmasi, nasib bank, rencana tryout

describe("layakDihapus", () => {
  test("program uji selalu layak, apa pun statusnya", () => {
    for (const status of ["draf", "terbit", "selesai", "dihapus"]) {
      assert.equal(K.layakDihapus({ uji: true, status }), true, status);
    }
  });

  test("bukan uji: butuh dataDihapus terisi DAN status selesai atau dihapus", () => {
    const stempel = { toMillis: () => 1 };
    assert.equal(K.layakDihapus({ status: "selesai", dataDihapus: stempel }), true);
    assert.equal(K.layakDihapus({ status: "dihapus", dataDihapus: stempel }), true);
    assert.equal(K.layakDihapus({ uji: false, status: "selesai", dataDihapus: stempel }), true);
    assert.equal(K.layakDihapus({ status: "terbit", dataDihapus: stempel }), false);
    assert.equal(K.layakDihapus({ status: "draf", dataDihapus: stempel }), false);
    assert.equal(K.layakDihapus({ status: "selesai" }), false);
    assert.equal(K.layakDihapus({ status: "selesai", dataDihapus: null }), false);
    assert.equal(K.layakDihapus({ status: "dihapus", dataDihapus: undefined }), false);
    assert.equal(K.layakDihapus({}), false);
  });

  test("uji harus tepat true (bukan teks atau angka)", () => {
    for (const uji of ["true", 1, "ya", {}, [], null, undefined, false]) {
      assert.equal(K.layakDihapus({ uji, status: "terbit" }), false, JSON.stringify(uji));
    }
  });
});

// Amandemen (tinjauan independen): draf non-uji yang masih kosong (mis. hasil salin yang keliru) boleh dihapus. "Kosong" =
// ketiga penghitung 0 DAN tidak ada dokumen pendaftar maupun keanggotaan; dua yang terakhir butuh bacaan database, jadi
// diberikan pemanggil lewat argumen kedua (tanpa keterangan, isi dianggap ada: condong menolak).
describe("layakDihapus: draf yang masih kosong", () => {
  const kosong = { adaPendaftar: false, adaKeanggotaan: false };
  const stempel = { toMillis: () => 1 };

  test("draf tanpa penghitung, pendaftar, dan keanggotaan layak (penghitung 0, hilang, atau null)", () => {
    assert.equal(K.layakDihapus({ status: "draf" }, kosong), true);
    assert.equal(K.layakDihapus({ status: "draf", uji: false, jumlahPendaftar: 0, jumlahTentor: 0, jumlahFasilitator: 0 }, kosong), true);
    assert.equal(K.layakDihapus({ status: "draf", jumlahPendaftar: null, jumlahTentor: undefined }, kosong), true);
  });

  test("satu penghitung saja yang bukan nol, atau penghitung yang bukan angka, membuat draf tidak layak", () => {
    for (const k of ["jumlahPendaftar", "jumlahTentor", "jumlahFasilitator"]) {
      for (const nilai of [1, 7, -1, "0", "1", NaN, {}, []]) {
        assert.equal(K.layakDihapus({ status: "draf", [k]: nilai }, kosong), false, `${k}=${JSON.stringify(nilai)}`);
      }
    }
  });

  test("ada dokumen pendaftar (walau penghitung 0) atau keanggotaan ber-program ini: tidak layak", () => {
    assert.equal(K.layakDihapus({ status: "draf" }, { adaPendaftar: true, adaKeanggotaan: false }), false);
    assert.equal(K.layakDihapus({ status: "draf" }, { adaPendaftar: false, adaKeanggotaan: true }), false);
    assert.equal(K.layakDihapus({ status: "draf" }, { adaPendaftar: true, adaKeanggotaan: true }), false);
  });

  test("tanpa keterangan isi: dianggap berisi, jadi draf tidak layak (condong menolak)", () => {
    assert.equal(K.layakDihapus({ status: "draf" }), false);
    assert.equal(K.layakDihapus({ status: "draf", jumlahPendaftar: 0, jumlahTentor: 0, jumlahFasilitator: 0 }), false);
  });

  test("status lain tidak ikut: terbit dan selesai (tanpa dataDihapus) tetap tidak layak walau kosong; uji dan dataDihapus tetap layak", () => {
    assert.equal(K.layakDihapus({ status: "terbit" }, kosong), false);
    assert.equal(K.layakDihapus({ status: "selesai" }, kosong), false);
    assert.equal(K.layakDihapus({}, kosong), false);
    assert.equal(K.layakDihapus({ status: "terbit", uji: true, jumlahPendaftar: 9 }, { adaPendaftar: true, adaKeanggotaan: true }), true);
    assert.equal(K.layakDihapus({ status: "selesai", dataDihapus: stempel, jumlahPendaftar: 9 }, { adaPendaftar: true, adaKeanggotaan: true }), true);
  });

  test("status dihapus (melanjutkan penghapusan yang terputus) layak bila program masih kosong; tidak bila berisi atau tanpa keterangan", () => {
    assert.equal(K.layakDihapus({ status: "dihapus" }, kosong), true);
    assert.equal(K.layakDihapus({ status: "dihapus", jumlahTentor: 2 }, kosong), false);
    assert.equal(K.layakDihapus({ status: "dihapus" }, { adaPendaftar: true, adaKeanggotaan: false }), false);
    assert.equal(K.layakDihapus({ status: "dihapus" }), false, "keadaan rusak tanpa keterangan tidak dilanjutkan");
  });
});

describe("perluBacaIsi: bacaan isi program hanya bila menentukan kelayakan", () => {
  test("hanya draf atau dihapus yang belum layak dan penghitungnya nol", () => {
    assert.equal(K.perluBacaIsi({ status: "draf" }), true);
    assert.equal(K.perluBacaIsi({ status: "draf", jumlahPendaftar: 0, jumlahTentor: 0, jumlahFasilitator: 0 }), true);
    assert.equal(K.perluBacaIsi({ status: "dihapus" }), true);
    assert.equal(K.perluBacaIsi({ status: "draf", jumlahTentor: 1 }), false, "penghitung sudah menolak");
    assert.equal(K.perluBacaIsi({ status: "terbit" }), false);
    assert.equal(K.perluBacaIsi({ status: "selesai" }), false);
    assert.equal(K.perluBacaIsi({}), false);
  });

  test("yang sudah layak tanpa bacaan (uji, atau dataDihapus pada selesai atau dihapus) tidak membaca apa pun", () => {
    assert.equal(K.perluBacaIsi({ status: "draf", uji: true }), false);
    assert.equal(K.perluBacaIsi({ status: "dihapus", dataDihapus: { toMillis: () => 1 } }), false);
    assert.equal(K.perluBacaIsi({ status: "selesai", dataDihapus: { toMillis: () => 1 } }), false);
  });
});

describe("konfirmasi dan periksaProgramHapus", () => {
  test("konfirmasiCocok: harus sama persis dengan judul", () => {
    assert.equal(K.konfirmasiCocok("Bimbel A", "Bimbel A"), true);
    assert.equal(K.konfirmasiCocok("bimbel a", "Bimbel A"), false);
    assert.equal(K.konfirmasiCocok("Bimbel A ", "Bimbel A"), false);
    assert.equal(K.konfirmasiCocok(" Bimbel A", "Bimbel A"), false);
    assert.equal(K.konfirmasiCocok("", ""), false, "judul kosong tidak pernah cocok");
    assert.equal(K.konfirmasiCocok(undefined, "Bimbel A"), false);
    assert.equal(K.konfirmasiCocok("Bimbel A", undefined), false);
    assert.equal(K.konfirmasiCocok(1, 1), false);
  });

  test("periksaProgramHapus: konfirmasi salah ditolak lebih dulu dengan pesan kontrak", () => {
    assert.throws(
      () => K.periksaProgramHapus({ judul: "Bimbel A", status: "terbit" }, "salah"),
      galatHttps("invalid-argument", "Ketik judul program dengan benar untuk menghapus."),
    );
    assert.equal(K.GALAT_KONFIRMASI, "Ketik judul program dengan benar untuk menghapus.");
  });

  // Pesan diperluas (amandemen): menyebut tiga jalur yang layak supaya admin tahu apa yang harus dilakukan.
  const PESAN_BELUM_LAYAK = "Program ini belum bisa dihapus. Yang bisa dihapus: program uji, draf tanpa pendaftar, atau program selesai yang datanya sudah dihapus.";

  test("periksaProgramHapus: konfirmasi benar tetapi belum layak ditolak dengan pesan kontrak", () => {
    assert.throws(
      () => K.periksaProgramHapus({ judul: "Bimbel A", status: "terbit" }, "Bimbel A"),
      galatHttps("failed-precondition", PESAN_BELUM_LAYAK),
    );
    assert.equal(K.GALAT_BELUM_LAYAK, PESAN_BELUM_LAYAK);
    assert.ok(K.GALAT_BELUM_LAYAK.startsWith("Program ini belum bisa dihapus."));
  });

  test("periksaProgramHapus: layak dan cocok lolos", () => {
    K.periksaProgramHapus({ judul: "Bimbel A", status: "terbit", uji: true }, "Bimbel A");
    K.periksaProgramHapus({ judul: "Bimbel A", status: "dihapus", dataDihapus: { toMillis: () => 1 } }, "Bimbel A");
  });

  test("periksaProgramHapus: draf kosong lolos hanya dengan keterangan isi yang kosong; berisi atau tanpa keterangan ditolak", () => {
    const draf = { judul: "Bimbel A", status: "draf", uji: false, jumlahPendaftar: 0, jumlahTentor: 0, jumlahFasilitator: 0 };
    K.periksaProgramHapus(draf, "Bimbel A", { adaPendaftar: false, adaKeanggotaan: false });
    for (const isi of [{ adaPendaftar: true, adaKeanggotaan: false }, { adaPendaftar: false, adaKeanggotaan: true }, undefined]) {
      assert.throws(() => K.periksaProgramHapus(draf, "Bimbel A", isi), galatHttps("failed-precondition", PESAN_BELUM_LAYAK), JSON.stringify(isi));
    }
    assert.throws(
      () => K.periksaProgramHapus({ ...draf, jumlahPendaftar: 1 }, "Bimbel A", { adaPendaftar: false, adaKeanggotaan: false }),
      galatHttps("failed-precondition", PESAN_BELUM_LAYAK),
    );
  });

  test("periksaProgramHapus: konfirmasi tetap diperiksa lebih dulu daripada kelayakan, juga untuk draf kosong", () => {
    assert.throws(
      () => K.periksaProgramHapus({ judul: "Bimbel A", status: "draf" }, "salah", { adaPendaftar: false, adaKeanggotaan: false }),
      galatHttps("invalid-argument", "Ketik judul program dengan benar untuk menghapus."),
    );
  });
});

describe("nasibButirBank", () => {
  test("draf dan perlu_revisi dihapus; diajukan dan disetujui dilepas", () => {
    assert.equal(K.nasibButirBank({ status: "draf" }), "hapus");
    assert.equal(K.nasibButirBank({ status: "perlu_revisi" }), "hapus");
    assert.equal(K.nasibButirBank({ status: "diajukan" }), "lepas");
    assert.equal(K.nasibButirBank({ status: "disetujui" }), "lepas");
  });

  test("butir yang tercatat dipakai tryout dan status tak dikenal dilepas, bukan dihapus", () => {
    assert.equal(K.nasibButirBank({ status: "draf", dipakaiDi: [{ ujianId: "u", soalId: "s" }] }), "lepas");
    assert.equal(K.nasibButirBank({ status: "perlu_revisi", dipakaiDi: [{ ujianId: "u", soalId: "s" }] }), "lepas");
    assert.equal(K.nasibButirBank({ status: "draf", dipakaiDi: [] }), "hapus");
    assert.equal(K.nasibButirBank({ status: "aneh" }), "lepas");
    assert.equal(K.nasibButirBank({}), "lepas");
  });
});

describe("rencanakanUjian", () => {
  test("membagi tryout yang merujuk program menjadi hapus dan lepas, terurut", () => {
    const r = K.rencanakanUjian(["u3", "u1", "u2"], ["u2", "u3"]);
    assert.deepEqual(r.hapus, ["u2", "u3"]);
    assert.deepEqual(r.lepas, ["u1"]);
    assert.deepEqual(r.asing, []);
  });

  test("id yang diminta tetapi tidak merujuk program menjadi asing dan tidak dihapus", () => {
    const r = K.rencanakanUjian(["u1"], ["u1", "lain"]);
    assert.deepEqual(r.hapus, ["u1"]);
    assert.deepEqual(r.lepas, []);
    assert.deepEqual(r.asing, ["lain"]);
  });

  test("tanpa permintaan semua dilepas; tanpa tryout semuanya kosong", () => {
    assert.deepEqual(K.rencanakanUjian(["b", "a"], []), { hapus: [], lepas: ["a", "b"], asing: [] });
    assert.deepEqual(K.rencanakanUjian([], []), { hapus: [], lepas: [], asing: [] });
    assert.deepEqual(K.rencanakanUjian([], ["x"]), { hapus: [], lepas: [], asing: ["x"] });
  });
});

describe("perubahanLepasUjian (A-210)", () => {
  const SEKARANG = Date.parse("2027-04-10T03:00:00Z");
  const waktu = (ms) => ({ toMillis: () => ms });

  test("tryout terbit yang belum ditutup kembali menjadi draf; tutup yang tidak terbaca dianggap belum lewat", () => {
    for (const tutup of [waktu(SEKARANG + 1), SEKARANG + 1, null, undefined, "2020-01-01"]) {
      assert.deepEqual(K.perubahanLepasUjian({ status: "terbit", tutup }, SEKARANG), { programId: null, status: "draf" }, String(tutup));
    }
  });

  test("tryout yang sudah ditutup, masih draf, atau tanpa status hanya dilepas", () => {
    for (const data of [
      { status: "terbit", tutup: waktu(SEKARANG) },
      { status: "terbit", tutup: SEKARANG - 1 },
      { status: "draf", tutup: waktu(SEKARANG + 1) },
      {},
      undefined,
    ]) {
      assert.deepEqual(K.perubahanLepasUjian(data, SEKARANG), { programId: null }, JSON.stringify(data));
    }
  });
});

describe("jumlahSoalDariPeta, potong, jalankanParalel", () => {
  test("jumlahSoalDariPeta menjumlah nilai peta dan mengabaikan nilai tak sah", () => {
    assert.equal(K.jumlahSoalDariPeta({ pu: 30, pk: 20 }), 50);
    assert.equal(K.jumlahSoalDariPeta({}), 0);
    assert.equal(K.jumlahSoalDariPeta({ pu: 2.9, pk: -5, lbi: "7", lbe: NaN, pm: Infinity }), 2);
  });

  test("jumlahSoalDariPeta mengembalikan null bila bukan peta", () => {
    for (const v of [undefined, null, 5, "x", [1, 2]]) assert.equal(K.jumlahSoalDariPeta(v), null, JSON.stringify(v));
  });

  test("potong membagi daftar dan menolak ukuran tak sah", () => {
    assert.deepEqual(K.potong([1, 2, 3, 4, 5], 2), [[1, 2], [3, 4], [5]]);
    assert.deepEqual(K.potong([], 3), []);
    assert.deepEqual(K.potong([1, 2], 5), [[1, 2]]);
    for (const n of [0, -1, 1.5, NaN]) assert.throws(() => K.potong([1], n), RangeError);
  });

  test("jalankanParalel menjalankan semuanya dengan paling banyak `batas` serentak", async () => {
    let aktif = 0;
    let puncak = 0;
    const selesai = [];
    await K.jalankanParalel([...Array(25).keys()], 4, async (n) => {
      aktif += 1;
      puncak = Math.max(puncak, aktif);
      await new Promise((r) => setTimeout(r, 2));
      aktif -= 1;
      selesai.push(n);
    });
    assert.equal(selesai.length, 25);
    assert.ok(puncak <= 4 && puncak >= 2, `puncak serentak ${puncak}`);
  });

  test("jalankanParalel melempar galat pertama dan berhenti memulai pekerjaan baru", async () => {
    const dimulai = [];
    await assert.rejects(
      K.jalankanParalel([...Array(50).keys()], 2, async (n) => {
        dimulai.push(n);
        await new Promise((r) => setTimeout(r, 1));
        if (n === 3) throw new Error("gagal tiga");
      }),
      /gagal tiga/,
    );
    assert.ok(dimulai.length < 50, "pekerjaan baru berhenti setelah galat");
    await K.jalankanParalel([], 3, async () => assert.fail("tidak boleh dipanggil"));
  });
});

// ---------------------------------------------------------------------------------------------
// Storage dengan bucket palsu

describe("hapusStoragePrefix dan hitungBerkasStorage", () => {
  test("hapusStoragePrefix menghapus semua berkas berawalan (lintas halaman) dan menyisakan berkas lain", async () => {
    const nama = [
      ...Array.from({ length: 1234 }, (_, i) => `foto/p1/uid${String(i).padStart(4, "0")}/formal`),
      "foto/p10/uid/formal",
      "foto/p2/uid/formal",
      "materi/p1/A_pu_1/A_pu_1_1.pdf",
      "soal/u1/g.png",
    ];
    const bucket = buatBucketPalsu(nama);
    const terhapus = await K.hapusStoragePrefix(bucket, "foto/p1/");
    assert.equal(terhapus, 1234);
    assert.deepEqual([...bucket.berkas].sort(), ["foto/p10/uid/formal", "foto/p2/uid/formal", "materi/p1/A_pu_1/A_pu_1_1.pdf", "soal/u1/g.png"]);
    assert.ok(bucket.log.opsiHapus.every((o) => o?.ignoreNotFound === true), "berkas yang sudah hilang dilewati");
  });

  test("hapusStoragePrefix pada awalan kosong tidak menghapus apa pun dan mengembalikan 0", async () => {
    const bucket = buatBucketPalsu(["foto/p2/u/formal"]);
    assert.equal(await K.hapusStoragePrefix(bucket, "foto/p1/"), 0);
    assert.equal(bucket.berkas.size, 1);
  });

  test("hapusStoragePrefix menolak awalan tak sah SEBELUM menyentuh bucket", async () => {
    const bucket = buatBucketPalsu(["foto/p1/u/formal"]);
    for (const awalan of ["", "foto/", "foto//", "foto/p1", "bank/u1/", "../", "foto/../"]) {
      await assert.rejects(K.hapusStoragePrefix(bucket, awalan), /Awalan Storage tidak sah/, JSON.stringify(awalan));
    }
    assert.equal(bucket.log.panggilanDaftar, 0);
    assert.equal(bucket.berkas.size, 1);
  });

  test("hapusStoragePrefix meneruskan galat penghapusan", async () => {
    const bucket = buatBucketPalsu(["foto/p1/a/formal", "foto/p1/b/formal"]);
    const asli = bucket.getFiles.bind(bucket);
    bucket.getFiles = async (o) => {
      const [files, ...sisa] = await asli(o);
      return [files.map((f) => ({ ...f, delete: async () => Promise.reject(new Error("izin ditolak")) })), ...sisa];
    };
    await assert.rejects(K.hapusStoragePrefix(bucket, "foto/p1/"), /izin ditolak/);
  });

  test("hitungBerkasStorage menghitung lintas halaman dan hanya awalan itu", async () => {
    const nama = [
      ...Array.from({ length: 2500 }, (_, i) => `foto/p1/uid${String(i).padStart(4, "0")}/formal`),
      "foto/p10/uid/formal",
      "materi/p1/A_pu_1/A_pu_1_1.pdf",
    ];
    const bucket = buatBucketPalsu(nama);
    assert.equal(await K.hitungBerkasStorage(bucket, "foto/p1/"), 2500);
    assert.equal(bucket.log.panggilanDaftar, 3, "tiga halaman 1000, 1000, 500");
    assert.equal(await K.hitungBerkasStorage(bucket, "materi/p1/"), 1);
    assert.equal(await K.hitungBerkasStorage(bucket, "soal/x/"), 0);
    assert.equal(bucket.berkas.size, 2502, "menghitung tidak menghapus");
  });

  test("hitungBerkasStorage menolak awalan tak sah", async () => {
    await assert.rejects(K.hitungBerkasStorage(buatBucketPalsu([]), "foto/"), /Awalan Storage tidak sah/);
  });
});

// ---------------------------------------------------------------------------------------------
// hapusPohon

describe("hapusPohon", () => {
  const buatRef = (log, koleksi, gagalDi) => ({
    async listCollections() {
      return koleksi;
    },
    async delete() {
      log.push("dokumen");
    },
    gagalDi,
  });

  test("menghapus tiap subkoleksi lebih dulu, dokumen sendiri PALING AKHIR", async () => {
    const log = [];
    const db = {
      async recursiveDelete(k) {
        log.push(`koleksi:${k}`);
      },
    };
    await K.hapusPohon(db, buatRef(log, ["pendaftar", "pertemuan", "absen"]));
    assert.deepEqual(log, ["koleksi:pendaftar", "koleksi:pertemuan", "koleksi:absen", "dokumen"]);
  });

  test("bila satu subkoleksi gagal, dokumen TIDAK dihapus (bisa dilanjutkan)", async () => {
    const log = [];
    const db = {
      async recursiveDelete(k) {
        if (k === "pertemuan") throw new Error("gagal hapus anak");
        log.push(`koleksi:${k}`);
      },
    };
    await assert.rejects(K.hapusPohon(db, buatRef(log, ["pendaftar", "pertemuan", "absen"])), /gagal hapus anak/);
    assert.deepEqual(log, ["koleksi:pendaftar"]);
  });

  test("dokumen tanpa subkoleksi langsung dihapus", async () => {
    const log = [];
    await K.hapusPohon({ recursiveDelete: async () => assert.fail("tidak boleh") }, buatRef(log, []));
    assert.deepEqual(log, ["dokumen"]);
  });
});

// ---------------------------------------------------------------------------------------------
// hapusKeanggotaanProgram dan urusBankSoalProgram (Firestore palsu)

describe("hapusKeanggotaanProgram", () => {
  test("menghapus hanya keanggotaan ber-programId ini, berhalaman 400, dan mengembalikan semua uid", async () => {
    const isi = {};
    for (let i = 0; i < 1000; i++) isi[`u${String(i).padStart(4, "0")}`] = { programId: "p1", peran: "peserta" };
    isi.lain1 = { programId: "p2", peran: "peserta" };
    isi.lain2 = { programId: "p10", peran: "tentor" };
    const db = buatDbPalsu({ keanggotaan: isi });
    const uid = await K.hapusKeanggotaanProgram(db, "p1");
    assert.equal(uid.length, 1000);
    assert.equal(new Set(uid).size, 1000, "tanpa duplikat");
    assert.deepEqual([...db.koleksi.keanggotaan.keys()].sort(), ["lain1", "lain2"], "program lain utuh (invarian 2.3)");
    assert.equal(db.log.transaksi, 4, "400 + 400 + 200 + satu putaran kosong penutup");
    assert.ok(db.log.tulis.every((t) => t.jenis === "hapus"));
  });

  test("tanpa keanggotaan mengembalikan daftar kosong tanpa menulis", async () => {
    const db = buatDbPalsu({ keanggotaan: { x: { programId: "p2" } } });
    assert.deepEqual(await K.hapusKeanggotaanProgram(db, "p1"), []);
    assert.equal(db.log.tulis.length, 0);
    assert.equal(db.koleksi.keanggotaan.size, 1);
  });

  test("dipanggil ulang (idempoten) tidak menghapus apa pun lagi", async () => {
    const db = buatDbPalsu({ keanggotaan: { a: { programId: "p1" }, b: { programId: "p1" } } });
    assert.deepEqual((await K.hapusKeanggotaanProgram(db, "p1")).sort(), ["a", "b"]);
    assert.deepEqual(await K.hapusKeanggotaanProgram(db, "p1"), []);
  });
});

describe("urusBankSoalProgram", () => {
  test("draf dan perlu_revisi dihapus; diajukan, disetujui, dipakai, dan status aneh dilepas (programId null)", async () => {
    const db = buatDbPalsu({
      bank_soal: {
        draf: { programId: "p1", status: "draf" },
        revisi: { programId: "p1", status: "perlu_revisi" },
        ajuan: { programId: "p1", status: "diajukan" },
        setuju: { programId: "p1", status: "disetujui", dipakaiDi: [{ ujianId: "u", soalId: "s" }] },
        drafPakai: { programId: "p1", status: "draf", dipakaiDi: [{ ujianId: "u", soalId: "s2" }] },
        aneh: { programId: "p1", status: "tidak-dikenal" },
        lain: { programId: "p2", status: "draf" },
        bebas: { programId: null, status: "draf" },
      },
    });
    const hasil = await K.urusBankSoalProgram(db, "p1");
    assert.deepEqual(hasil, { dihapus: 2, dilepas: 4 });
    const sisa = db.koleksi.bank_soal;
    assert.deepEqual([...sisa.keys()].sort(), ["aneh", "ajuan", "bebas", "drafPakai", "lain", "setuju"].sort());
    for (const id of ["ajuan", "setuju", "drafPakai", "aneh"]) assert.equal(sisa.get(id).programId, null, id);
    assert.equal(sisa.get("lain").programId, "p2");
    assert.equal(sisa.get("ajuan").status, "diajukan", "isi butir tidak berubah");
    assert.ok(sisa.get("setuju").diperbarui, "diperbarui ikut ditulis");
  });

  test("berhalaman: 450 draf dan 430 diajukan semuanya diurus", async () => {
    const isi = {};
    for (let i = 0; i < 450; i++) isi[`d${i}`] = { programId: "p1", status: "draf" };
    for (let i = 0; i < 430; i++) isi[`a${i}`] = { programId: "p1", status: "diajukan" };
    const db = buatDbPalsu({ bank_soal: isi });
    assert.deepEqual(await K.urusBankSoalProgram(db, "p1"), { dihapus: 450, dilepas: 430 });
    assert.equal(db.koleksi.bank_soal.size, 430);
    assert.ok([...db.koleksi.bank_soal.values()].every((d) => d.programId === null));
  });

  test("tanpa butir mengembalikan nol dan tidak menulis", async () => {
    const db = buatDbPalsu({ bank_soal: { x: { programId: "p2", status: "draf" } } });
    assert.deepEqual(await K.urusBankSoalProgram(db, "p1"), { dihapus: 0, dilepas: 0 });
    assert.equal(db.log.tulis.length, 0);
  });
});

// ---------------------------------------------------------------------------------------------
// Data uji: rencana peran

const BATAS_STANDAR = { tentorMaks: 14, fasilitatorMaks: 7 };

const hitungPeran = (rencana) => {
  const h = { peserta: 0, tentor: 0, fasilitator: 0 };
  for (const r of rencana) h[r.peran] += 1;
  return h;
};

/** Program bimbel 2 kelas x 7 mapel x 3 fase (bentuk fixture), tanpa mengandalkan berkas fixture. */
const PROGRAM_LENGKAP = {
  jenis: "bimbel",
  judul: "Bimbel UTBK Angkatan Contoh",
  status: "draf",
  uji: true,
  kuota: 200,
  pendaftaran: {
    peserta: { info: "", pertanyaan: [] },
    tentor: { buka: null, tutup: null, kuota: 14, info: "", pertanyaan: [] },
    fasilitator: { buka: null, tutup: null, kuota: 14, info: "", pertanyaan: [] },
  },
  kelas: ["A", "B"],
  mapel: S.MAPEL_BAWAAN.map((m) => ({ ...m })),
  fase: [
    { no: 1, nama: "Fase 1", mulai: "2027-03-01", selesai: "2027-03-14" },
    { no: 2, nama: "Fase 2", mulai: "2027-03-15", selesai: "2027-03-28" },
    { no: 3, nama: "Fase 3", mulai: "2027-03-29", selesai: "2027-04-11" },
  ],
  poin: { hadir: 10, lintasKelas: 3, bonusMaks: 5, kodeDetik: 60, absenMenit: 120, abstrak: 5, abstrakHari: 14 },
  tampilNama: "singkat",
};

describe("rencanaPeranUji", () => {
  test("40 orang: 28 peserta, 8 tentor, 4 fasilitator (70% peserta), uid uji-{pid}-{n}", () => {
    const r = U.rencanaPeranUji("p1", 40, BATAS_STANDAR);
    assert.equal(r.length, 40);
    assert.deepEqual(hitungPeran(r), { peserta: 28, tentor: 8, fasilitator: 4 });
    r.forEach((item, i) => {
      assert.equal(item.n, i + 1);
      assert.equal(item.uid, `uji-p1-${i + 1}`);
    });
  });

  test("10 orang pertama sudah campuran; 5 orang pertama sudah memuat staf", () => {
    assert.deepEqual(hitungPeran(U.rencanaPeranUji("p", 10, BATAS_STANDAR)), { peserta: 7, tentor: 2, fasilitator: 1 });
    const lima = hitungPeran(U.rencanaPeranUji("p", 5, BATAS_STANDAR));
    assert.ok(lima.tentor >= 1 && lima.fasilitator >= 1 && lima.peserta >= 1, JSON.stringify(lima));
  });

  test("batas struktur: paling banyak 14 tentor dan 7 fasilitator, sisanya peserta", () => {
    assert.deepEqual(hitungPeran(U.rencanaPeranUji("p", 70, BATAS_STANDAR)), { peserta: 49, tentor: 14, fasilitator: 7 });
    assert.deepEqual(hitungPeran(U.rencanaPeranUji("p", 71, BATAS_STANDAR)), { peserta: 50, tentor: 14, fasilitator: 7 });
    assert.deepEqual(hitungPeran(U.rencanaPeranUji("p", 300, BATAS_STANDAR)), { peserta: 279, tentor: 14, fasilitator: 7 });
  });

  test("tanpa kapasitas staf semuanya peserta", () => {
    assert.deepEqual(hitungPeran(U.rencanaPeranUji("p", 25, { tentorMaks: 0, fasilitatorMaks: 0 })), { peserta: 25, tentor: 0, fasilitator: 0 });
    assert.deepEqual(hitungPeran(U.rencanaPeranUji("p", 40, { tentorMaks: 3, fasilitatorMaks: 1 })), { peserta: 36, tentor: 3, fasilitator: 1 });
  });

  test("rencana jumlah kecil adalah awalan rencana jumlah besar (memperbesar jumlah hanya menambah di belakang)", () => {
    const besar = U.rencanaPeranUji("p1", 300, BATAS_STANDAR);
    for (const m of [1, 7, 10, 33, 40, 70, 99, 150]) {
      assert.deepEqual(U.rencanaPeranUji("p1", m, BATAS_STANDAR), besar.slice(0, m), `awalan ${m}`);
    }
  });

  test("nomor urut per peran berurutan dari 1 tanpa lubang", () => {
    const r = U.rencanaPeranUji("p", 300, BATAS_STANDAR);
    for (const peran of ["peserta", "tentor", "fasilitator"]) {
      const urut = r.filter((x) => x.peran === peran).map((x) => x.urut);
      assert.deepEqual(urut, urut.map((_, i) => i + 1), peran);
    }
  });

  test("uidUji", () => {
    assert.equal(U.uidUji("abc", 7), "uji-abc-7");
  });
});

describe("batasStafUji", () => {
  test("struktur lengkap: 14 tentor (slot) dan 7 fasilitator (mapel)", () => {
    assert.deepEqual(U.batasStafUji(PROGRAM_LENGKAP), BATAS_STANDAR);
  });

  test("kuota staf yang lebih kecil membatasi, kuota null atau tak sah diabaikan", () => {
    const p = (tentor, fasilitator) => ({
      ...PROGRAM_LENGKAP,
      pendaftaran: { ...PROGRAM_LENGKAP.pendaftaran, tentor: { kuota: tentor }, fasilitator: { kuota: fasilitator } },
    });
    assert.deepEqual(U.batasStafUji(p(5, 2)), { tentorMaks: 5, fasilitatorMaks: 2 });
    assert.deepEqual(U.batasStafUji(p(null, null)), BATAS_STANDAR);
    assert.deepEqual(U.batasStafUji(p(0, -3)), BATAS_STANDAR);
    assert.deepEqual(U.batasStafUji(p(500, 500)), BATAS_STANDAR);
  });

  test("struktur lain dan struktur kosong", () => {
    assert.deepEqual(U.batasStafUji({ kelas: ["A"], mapel: [{ id: "pu" }, { id: "pk" }, { id: "pm" }] }), { tentorMaks: 3, fasilitatorMaks: 3 });
    assert.deepEqual(U.batasStafUji({}), { tentorMaks: 0, fasilitatorMaks: 0 });
    assert.deepEqual(U.batasStafUji({ kelas: [], mapel: [{ id: "pu" }] }), { tentorMaks: 0, fasilitatorMaks: 1 });
  });
});

describe("pembangkit acak berbenih", () => {
  test("deterministik untuk benih sama, berbeda untuk benih lain, dan selalu di [0, 1)", () => {
    const a = U.acakBerbenih(U.hashBenih("uji-p1-3"));
    const b = U.acakBerbenih(U.hashBenih("uji-p1-3"));
    const c = U.acakBerbenih(U.hashBenih("uji-p1-4"));
    const deret = (f) => Array.from({ length: 50 }, f);
    const sa = deret(a);
    assert.deepEqual(sa, deret(b));
    assert.notDeepEqual(sa, deret(c));
    assert.ok(sa.every((x) => x >= 0 && x < 1));
  });

  test("hashBenih stabil dan bilangan bulat tak negatif 32-bit", () => {
    assert.equal(U.hashBenih("uji-p1-3"), U.hashBenih("uji-p1-3"));
    assert.notEqual(U.hashBenih("a"), U.hashBenih("b"));
    for (const t of ["", "a", "uji-p1-3", "é", "x".repeat(500)]) {
      const h = U.hashBenih(t);
      assert.ok(Number.isInteger(h) && h >= 0 && h <= 0xffffffff, t);
    }
  });

  test("bulatAcak mencakup kedua ujung dan tidak keluar rentang", () => {
    const acak = U.acakBerbenih(42);
    const nilai = Array.from({ length: 2000 }, () => U.bulatAcak(acak, 3, 6));
    assert.ok(nilai.every((n) => Number.isInteger(n) && n >= 3 && n <= 6));
    for (const n of [3, 4, 5, 6]) assert.ok(nilai.includes(n), `muncul ${n}`);
    assert.equal(U.bulatAcak(acak, 0, 0), 0);
  });
});

// ---------------------------------------------------------------------------------------------
// Data uji: dokumen

const WAKTU = 1_800_000_000_000;
const buatKonteks = (program = PROGRAM_LENGKAP) => U.konteksUji(program, "p1", "admin-1", WAKTU, WAKTU + 1000);

describe("dokumen data uji lolos periksaBentukDokumen", () => {
  test("pendaftar, keanggotaan, dan skor untuk nomor 1..300 semuanya sah", () => {
    const k = buatKonteks();
    for (const item of U.rencanaPeranUji("p1", 300, BATAS_STANDAR)) {
      const pendaftar = U.bangunPendaftarUji(k, item);
      assert.deepEqual(S.periksaBentukDokumen("pendaftar", pendaftar, item.uid), [], `pendaftar ${item.uid}`);
      const anggota = U.bangunKeanggotaanUji(k, item);
      assert.deepEqual(S.periksaBentukDokumen("keanggotaan", anggota, item.uid), [], `keanggotaan ${item.uid}`);
      const skor = U.bangunSkorUji(k, item);
      if (item.peran === "peserta") assert.deepEqual(S.periksaBentukDokumen("skor", skor, item.uid), [], `skor ${item.uid}`);
      else assert.equal(skor, null, `staf tidak punya skor ${item.uid}`);
    }
  });

  test("program tanpa struktur (draf kosong) tetap menghasilkan dokumen sah", () => {
    const k = U.konteksUji({ jenis: "bimbel", judul: "Draf", status: "draf", uji: true }, "p1", "admin-1", WAKTU, WAKTU);
    for (const item of U.rencanaPeranUji("p1", 30, U.batasStafUji({}))) {
      assert.deepEqual(S.periksaBentukDokumen("pendaftar", U.bangunPendaftarUji(k, item), item.uid), []);
      assert.deepEqual(S.periksaBentukDokumen("keanggotaan", U.bangunKeanggotaanUji(k, item), item.uid), []);
      const skor = U.bangunSkorUji(k, item);
      assert.deepEqual(S.periksaBentukDokumen("skor", skor, item.uid), []);
      assert.equal(skor.kelas, null);
      assert.equal(skor.poin, 0, "tanpa struktur tidak ada pertemuan");
    }
  });

  test("tampilNama lengkap dibaca dari program", () => {
    const k = buatKonteks({ ...PROGRAM_LENGKAP, tampilNama: "lengkap" });
    const item = U.rencanaPeranUji("p1", 1, BATAS_STANDAR)[0];
    const skor = U.bangunSkorUji(k, item);
    assert.equal(skor.nama, U.namaUji(1));
    const singkat = U.bangunSkorUji(buatKonteks(), item);
    assert.equal(singkat.nama, S.namaTampil(U.namaUji(1), "singkat"));
  });
});

describe("isi dokumen data uji", () => {
  const rencana = U.rencanaPeranUji("p1", 40, BATAS_STANDAR);

  test("data palsu: email @contoh.id, nomor HP 0811xxxxxxxx, foto tidak dibuat tetapi fotoPath sesuai pola", () => {
    const k = buatKonteks();
    for (const item of rencana) {
      const d = U.bangunPendaftarUji(k, item);
      assert.equal(d.uid, item.uid);
      assert.equal(d.email, `${item.uid}@contoh.id`);
      assert.equal(d.programId, "p1");
      assert.equal(d.jenis, "bimbel");
      assert.equal(d.peran, item.peran);
      assert.equal(d.status, "diterima");
      assert.equal(d.fotoPath, `foto/p1/${item.uid}/formal`);
      assert.match(d.data.noHp, /^08\d{7,12}$/);
      assert.match(d.data.noHp, /^0811\d{8}$/);
      assert.equal(d.diputuskanOleh, "admin-1");
      assert.equal(d.data.setuju.versi, S.VERSI_KEBIJAKAN);
      assert.equal(d.data.setuju.data, true);
    }
  });

  test("bagian formulir di data pendaftar lolos periksaIsianPendaftaran dan sudah ternormalisasi", () => {
    const k = buatKonteks();
    const mapelIds = PROGRAM_LENGKAP.mapel.map((m) => m.id);
    for (const item of U.rencanaPeranUji("p1", 300, BATAS_STANDAR)) {
      const { data } = U.bangunPendaftarUji(k, item);
      const { pada: _pada, ...setuju } = data.setuju;
      const formulir = {
        setuju,
        ...(item.peran === "peserta"
          ? {}
          : { pilihanMapel: data.pilihanMapel, pengalaman: data.pengalaman, kesanggupan: data.kesanggupan }),
      };
      const ctx = { mapelIds, versiKebijakan: S.VERSI_KEBIJAKAN, anak: false };
      const hasil = P.periksaIsianPendaftaran("bimbel", item.peran, formulir, ctx);
      assert.equal(hasil.galat, null, `${item.uid}: ${hasil.galat}`);
      assert.deepEqual(JSON.parse(JSON.stringify(hasil.data)), JSON.parse(JSON.stringify(formulir)), `${item.uid} sudah ternormalisasi`);
    }
  });

  test("peserta dewasa tanpa izin orang tua, dengan jawaban surat motivasi", () => {
    const k = buatKonteks();
    for (const item of rencana.filter((r) => r.peran === "peserta")) {
      const { data } = U.bangunPendaftarUji(k, item);
      assert.equal(data.wali, undefined);
      assert.equal(data.setuju.izinOrangTua, undefined);
      assert.ok(Number(data.tanggalLahir.slice(0, 4)) <= 2007, `usia >= 18: ${data.tanggalLahir}`);
      assert.ok(data.isian.motivasi.teks.length > 0);
    }
  });

  test("peserta dibagi kelas bergantian menurut program.kelas; staf tanpa kelas", () => {
    const k = buatKonteks();
    const peserta = rencana.filter((r) => r.peran === "peserta");
    peserta.forEach((item, i) => {
      const harap = ["A", "B"][i % 2];
      assert.equal(U.bangunPendaftarUji(k, item).kelas, harap, `pendaftar ${item.uid}`);
      assert.equal(U.bangunKeanggotaanUji(k, item).kelas, harap, `keanggotaan ${item.uid}`);
      assert.equal(U.bangunSkorUji(k, item).kelas, harap, `skor ${item.uid}`);
    });
    const kelasA = peserta.filter((_, i) => i % 2 === 0).length;
    assert.ok(Math.abs(kelasA - (peserta.length - kelasA)) <= 1, "seimbang");
    for (const item of rencana.filter((r) => r.peran !== "peserta")) {
      assert.equal(U.bangunPendaftarUji(k, item).kelas, null);
      assert.equal(U.bangunKeanggotaanUji(k, item).kelas, null);
      assert.deepEqual(U.bangunKeanggotaanUji(k, item).mapel, [], "mapel diturunkan dari slot, belum ada slot");
    }
  });

  test("keanggotaan: diterima dengan peran dan nama lengkap", () => {
    const k = buatKonteks();
    for (const item of rencana) {
      const d = U.bangunKeanggotaanUji(k, item);
      assert.equal(d.uid, item.uid);
      assert.equal(d.programId, "p1");
      assert.equal(d.peran, item.peran);
      assert.equal(d.status, "diterima");
      assert.equal(d.nama, U.namaUji(item.n));
    }
  });

  test("staf: pilihan mapel sah dari mapel program, kesanggupan true", () => {
    const k = buatKonteks();
    const idMapel = PROGRAM_LENGKAP.mapel.map((m) => m.id);
    for (const item of rencana.filter((r) => r.peran !== "peserta")) {
      const { data } = U.bangunPendaftarUji(k, item);
      assert.equal(data.kesanggupan, true);
      assert.ok(data.pilihanMapel.length >= 1 && data.pilihanMapel.length <= 3);
      assert.equal(new Set(data.pilihanMapel).size, data.pilihanMapel.length);
      for (const m of data.pilihanMapel) assert.ok(idMapel.includes(m), m);
      assert.match(data.angkatan, /^\d{4}$/);
    }
  });

  test("waktu server dan waktu jam server disuntik apa adanya", () => {
    const k = U.konteksUji(PROGRAM_LENGKAP, "p1", "admin-1", "SENTINEL-SERVER", "WAKTU-JAM");
    const item = rencana[0];
    const d = U.bangunPendaftarUji(k, item);
    assert.equal(d.dibuat, "SENTINEL-SERVER");
    assert.equal(d.diperbarui, "SENTINEL-SERVER");
    assert.equal(d.diputuskanPada, "WAKTU-JAM");
    assert.equal(d.data.setuju?.pada ?? "WAKTU-JAM", "WAKTU-JAM");
    assert.equal(U.bangunKeanggotaanUji(k, item).dibuat, "SENTINEL-SERVER");
    const skor = U.bangunSkorUji(k, rencana.find((r) => r.peran === "peserta"));
    assert.equal(skor.diperbarui, "SENTINEL-SERVER");
  });

  test("dokumen deterministik: dua kali bangun menghasilkan isi yang sama", () => {
    const k = buatKonteks();
    for (const item of rencana) {
      assert.deepEqual(U.bangunPendaftarUji(k, item), U.bangunPendaftarUji(k, item));
      assert.deepEqual(U.bangunSkorUji(k, item), U.bangunSkorUji(k, item));
    }
  });

  test("nama: tidak kosong, memuat dua kata, dan bervariasi", () => {
    const nama = Array.from({ length: 100 }, (_, i) => U.namaUji(i + 1));
    assert.ok(nama.every((n) => n.split(" ").length === 2 && n.length <= 100));
    assert.ok(new Set(nama).size >= 60, `cukup bervariasi: ${new Set(nama).size}`);
  });

  test("noHpUji lolos normalisasi nomor HP skema", () => {
    for (const n of [1, 9, 40, 300]) assert.equal(S.normalNoHpSkema(U.noHpUji(n)), U.noHpUji(n));
  });
});

describe("skor palsu konsisten (kontrak 4.10, A-51)", () => {
  const rencana = U.rencanaPeranUji("p1", 300, BATAS_STANDAR).filter((r) => r.peran === "peserta");

  test("poin = hadir x poin.hadir + lintas x poin.lintasKelas + bonus + abstrak + koreksi", () => {
    const k = buatKonteks();
    const { hadir: poinHadir, lintasKelas, bonusMaks, abstrak: poinAbstrak } = PROGRAM_LENGKAP.poin;
    for (const item of rencana) {
      const s = U.bangunSkorUji(k, item);
      assert.equal(s.poin, s.hadir * poinHadir + s.lintas * lintasKelas + s.bonus + s.abstrak + s.koreksi, item.uid);
      assert.equal(s.uji, true);
      assert.equal(s.koreksi, 0);
      assert.ok(s.abstrak % poinAbstrak === 0 && s.abstrak <= 3 * poinAbstrak, `abstrak ${s.abstrak}`);
      assert.ok(s.hadir + s.abstrak / poinAbstrak <= 7 * 3, "abstrak hanya untuk pertemuan yang tidak dihadiri");
      assert.ok(s.lintas <= s.hadir, "lintas menghitung kejadian dan tidak melebihi hadir");
      assert.ok(s.bonus <= s.hadir * bonusMaks, "bonus paling banyak bonusMaks per hadir");
      assert.ok(s.hadir <= 7 * 3, "hadir paling banyak mapel x fase");
      assert.ok(s.poin >= 0);
    }
  });

  test("angka bervariasi di antara peserta (tidak semuanya sama)", () => {
    const k = buatKonteks();
    const poin = new Set(rencana.map((item) => U.bangunSkorUji(k, item).poin));
    const hadir = new Set(rencana.map((item) => U.bangunSkorUji(k, item).hadir));
    assert.ok(poin.size > 20, `variasi poin ${poin.size}`);
    assert.ok(hadir.size > 10, `variasi hadir ${hadir.size}`);
    assert.ok(rencana.some((item) => U.bangunSkorUji(k, item).lintas > 0), "ada yang lintas kelas");
  });

  test("mengikuti konfigurasi poin program (hadir 7, lintasKelas 0, bonusMaks 0, abstrak 0)", () => {
    const k = buatKonteks({ ...PROGRAM_LENGKAP, poin: { hadir: 7, lintasKelas: 0, bonusMaks: 0, kodeDetik: 60, absenMenit: 120, abstrak: 0, abstrakHari: 14 } });
    for (const item of rencana.slice(0, 60)) {
      const s = U.bangunSkorUji(k, item);
      assert.equal(s.poin, s.hadir * 7);
      assert.equal(s.bonus, 0);
      assert.equal(s.abstrak, 0);
    }
  });

  test("program satu kelas atau tanpa kelas tidak pernah punya kehadiran lintas kelas", () => {
    for (const kelas of [["A"], []]) {
      const k = buatKonteks({ ...PROGRAM_LENGKAP, kelas, poin: { ...PROGRAM_LENGKAP.poin, lintasKelas: 3 } });
      for (const item of rencana) {
        const s = U.bangunSkorUji(k, item);
        assert.equal(s.lintas, 0, `${item.uid} kelas=${JSON.stringify(kelas)}`);
        assert.equal(s.poin, s.hadir * 10 + s.bonus + s.abstrak, item.uid);
        assert.deepEqual(S.periksaBentukDokumen("skor", s, item.uid), []);
      }
    }
  });

  test("konfigurasi poin yang hilang atau rusak memakai nilai bawaan", () => {
    const bawaan = buatKonteks({ ...PROGRAM_LENGKAP, poin: undefined });
    assert.deepEqual(bawaan.poin, S.POIN_BAWAAN);
    const rusak = buatKonteks({ ...PROGRAM_LENGKAP, poin: { hadir: "x", bonusMaks: NaN, lintasKelas: 4 } });
    assert.equal(rusak.poin.hadir, S.POIN_BAWAAN.hadir);
    assert.equal(rusak.poin.bonusMaks, S.POIN_BAWAAN.bonusMaks);
    assert.equal(rusak.poin.lintasKelas, 4);
  });

  test("staf tidak punya skor", () => {
    const k = buatKonteks();
    for (const item of U.rencanaPeranUji("p1", 40, BATAS_STANDAR).filter((r) => r.peran !== "peserta")) {
      assert.equal(U.bangunSkorUji(k, item), null);
    }
  });
});

describe("periksaProgramUji", () => {
  test("bukan uji ditolak dengan pesan kontrak", () => {
    for (const uji of [false, undefined, null]) {
      assert.throws(
        () => U.periksaProgramUji({ jenis: "bimbel", status: "draf", uji }),
        galatHttps("failed-precondition", "Hanya program uji yang boleh diisi data contoh."),
      );
    }
  });

  test("uji tetapi seminar ditolak, dan program selesai atau dihapus ditolak", () => {
    assert.throws(() => U.periksaProgramUji({ jenis: "seminar", status: "draf", uji: true }), galatHttps("failed-precondition", "Fitur ini hanya untuk program bimbel."));
    assert.throws(() => U.periksaProgramUji({ jenis: "bimbel", status: "selesai", uji: true }), galatHttps("failed-precondition", "Program yang sudah selesai tidak bisa diubah."));
    assert.throws(() => U.periksaProgramUji({ jenis: "bimbel", status: "dihapus", uji: true }), galatHttps("failed-precondition", "Program sedang dihapus."));
  });

  test("uji bimbel draf atau terbit lolos", () => {
    U.periksaProgramUji({ jenis: "bimbel", status: "draf", uji: true });
    U.periksaProgramUji({ jenis: "bimbel", status: "terbit", uji: true });
  });

  test("bukan uji diperiksa lebih dulu daripada bukan bimbel", () => {
    assert.throws(() => U.periksaProgramUji({ jenis: "seminar", status: "draf" }), galatHttps("failed-precondition", "Hanya program uji yang boleh diisi data contoh."));
  });
});

describe("konstanta data uji", () => {
  test("jumlah bawaan 40 dan batas masukan 300 sesuai kontrak", () => {
    assert.equal(U.JUMLAH_BAWAAN_UJI, 40);
    assert.equal(S.BATAS.isiDataUjiMaks, 300);
  });

  test("satu potongan transaksi (3 dokumen per orang + penghitung) jauh di bawah 500 penulisan", () => {
    assert.ok(U.POTONGAN_UJI * 3 + 1 <= 500);
  });

  test("pola peran: 7 peserta, 2 tentor, 1 fasilitator per 10 nomor", () => {
    assert.equal(U.POLA_PERAN_UJI.length, 10);
    assert.deepEqual(hitungPeran(U.POLA_PERAN_UJI.map((peran) => ({ peran }))), { peserta: 7, tentor: 2, fasilitator: 1 });
  });
});
