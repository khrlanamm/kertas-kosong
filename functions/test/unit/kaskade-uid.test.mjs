// Tes unit murni kaskade per-uid (kontrak bagian 8.10, 8.11, 12): pembantu murni kaskadeUid.ts, aturan hapusPendaftarProgram,
// dan gating tryout program. Tanpa emulator; alur penuh ada di test/alur-bimbel-kaskade.test.mjs.
import assert from "node:assert/strict";
import { describe, test } from "node:test";
import { periksaBolehHapusPendaftar } from "../../lib/bimbel/hapusPendaftar.js";
import { pesertaTryoutProgram } from "../../lib/ujian.js";

const K = await import("../../lib/bimbel/kaskadeUid.js");
const S = await import("../../lib/bimbel/skema.js");

const HARI = 86_400_000;
const ts = (ms) => ({ toMillis: () => ms });

describe("registri dibaca dari skema.ts", () => {
  test("rencanaEntri tanpa opsi memuat SEMUA entri registri, urut seperti registri", () => {
    const rencana = K.rencanaEntri({});
    assert.equal(rencana.length, S.KOLEKSI_DATA_PER_UID.length);
    rencana.forEach((e, i) => assert.equal(e, S.KOLEKSI_DATA_PER_UID[i], `entri ke-${i}`));
  });

  test("setiap entri registri punya pasangan jangkau/tindakan yang dipahami pelaksana (tidak ada yang dilewatkan diam-diam)", () => {
    for (const e of S.KOLEKSI_DATA_PER_UID) {
      assert.equal(K.TINDAKAN_JANGKAU[e.jangkau], e.tindakan, `${e.nama}: ${e.jangkau}/${e.tindakan}`);
    }
    const dipakai = new Set(S.KOLEKSI_DATA_PER_UID.map((e) => e.jangkau));
    assert.deepEqual([...dipakai].sort(), Object.keys(K.TINDAKAN_JANGKAU).sort(), "tiap cara jangkau di registri ada penanganannya, dan sebaliknya");
  });

  test("pasangan yang belum didukung membuat rencana MELEMPAR galat", () => {
    const registri = [{ nama: "baru", jangkau: "dokumenUid", jalur: "program/{pid}/baru/{uid}", tindakan: "anonimkan" }];
    assert.throws(() => K.rencanaEntri({}, registri), /belum didukung/);
    assert.throws(() => K.rencanaEntri({}, [{ nama: "x", jangkau: "belumAda", jalur: "x", tindakan: "hapus" }]), /belum didukung/);
    // Entri yang dikecualikan tidak diperiksa.
    assert.equal(K.rencanaEntri({ kecuali: ["baru"] }, registri).length, 0);
  });

  test("hanya dan kecuali memilih menurut nama; nama tidak dikenal ditolak", () => {
    assert.deepEqual(K.rencanaEntri({ hanya: ["foto", "pendaftar"] }).map((e) => e.nama), ["pendaftar", "foto"]);
    const tanpaProfil = K.rencanaEntri({ kecuali: ["profil"] }).map((e) => e.nama);
    assert.ok(!tanpaProfil.includes("profil"));
    assert.equal(tanpaProfil.length, S.KOLEKSI_DATA_PER_UID.length - 1);
    assert.deepEqual(K.rencanaEntri({ hanya: ["pendaftar", "foto"], kecuali: ["foto"] }).map((e) => e.nama), ["pendaftar"]);
    assert.throws(() => K.rencanaEntri({ hanya: ["tidakAda"] }), /tidak dikenal: tidakAda/);
    assert.throws(() => K.rencanaEntri({ kecuali: ["tidakAda"] }), /tidak dikenal/);
  });

  test("urutan registri menaruh pendaftar dan keanggotaan sebelum slot, dan salinan profil paling akhir", () => {
    const nama = S.KOLEKSI_DATA_PER_UID.map((e) => e.nama);
    assert.ok(nama.indexOf("pendaftar") < nama.indexOf("slot"));
    assert.ok(nama.indexOf("keanggotaan") < nama.indexOf("slot"));
    assert.ok(nama.indexOf("keanggotaan") < nama.indexOf("skor"));
    assert.ok(nama.indexOf("keanggotaan") < nama.indexOf("absen"));
    assert.equal(nama.at(-1), "profil");
  });

  test("urutkanEntri: urutan registri, atau pendaftar dipindah ke paling akhir (penghapusan massal yang bisa dilanjutkan)", () => {
    const semua = K.rencanaEntri({});
    const nama = semua.map((e) => e.nama);
    assert.deepEqual(K.urutkanEntri(semua, false).map((e) => e.nama), nama);
    const akhir = K.urutkanEntri(semua, true).map((e) => e.nama);
    assert.equal(akhir.at(-1), "pendaftar");
    assert.deepEqual(akhir.slice(0, -1), nama.filter((n) => n !== "pendaftar"), "sisanya tetap berurutan seperti registri");
    // Entri PII pendaftar: salinan profil dibersihkan SEBELUM pendaftar hilang, supaya proses yang terputus tetap ditemukan lagi.
    const pii = K.urutkanEntri(K.rencanaEntri({ hanya: K.ENTRI_PII_PENDAFTAR, kecuali: ["foto"] }), true).map((e) => e.nama);
    assert.deepEqual(pii, ["catatanInternal", "keanggotaan", "profil", "pendaftar"]);
    // Tidak mengubah masukan, dan tanpa entri pendaftar tidak ada yang berubah.
    assert.deepEqual(semua.map((e) => e.nama), nama);
    const tanpa = K.rencanaEntri({ kecuali: ["pendaftar"] });
    assert.deepEqual(K.urutkanEntri(tanpa, true).map((e) => e.nama), tanpa.map((e) => e.nama));
  });

  test("ENTRI_PII_PENDAFTAR hanya memuat entri yang ada di registri", () => {
    const nama = new Set(S.KOLEKSI_DATA_PER_UID.map((e) => e.nama));
    for (const n of K.ENTRI_PII_PENDAFTAR) assert.ok(nama.has(n), n);
    // PII pendaftar saja: absen, skor, abstrak, koreksi, dan slot TIDAK ikut (bagian 8.11).
    for (const n of ["absen", "skor", "abstrak", "koreksi", "coba", "slot"]) assert.ok(!K.ENTRI_PII_PENDAFTAR.includes(n), n);
  });

  test("hanya entri dengan indeks collection-group yang dipakai untuk menemukan program", () => {
    const ditemukan = Object.fromEntries(S.KOLEKSI_DATA_PER_UID.map((e) => [e.nama, K.penemuProgram(e)]));
    for (const n of ["pendaftar", "skor", "absen", "abstrak", "koreksi", "materi.penulisUid"]) assert.ok(ditemukan[n], `${n} punya penemu`);
    for (const n of ["catatanInternal", "coba", "slot", "pertemuan.diperbaruiOleh", "meet.diperbaruiOleh", "koreksi.olehUid", "keanggotaan", "bank_soal", "foto", "profil"]) {
      assert.equal(ditemukan[n], null, `${n} tidak punya indeks collection-group`);
    }
    for (const p of Object.values(ditemukan)) {
      if (p) assert.ok(S.INDEKS_FIRESTORE.overrideCollectionGroup.some((o) => o.koleksi === p.koleksi && o.bidang === p.bidang), `${p.koleksi}.${p.bidang} tanpa override indeks`);
    }
    assert.deepEqual(ditemukan.pendaftar, { koleksi: "pendaftar", bidang: "uid" });
    assert.deepEqual(ditemukan["materi.penulisUid"], { koleksi: "materi", bidang: "penulisUid" });
  });
});

describe("peran dan penghitung", () => {
  test("peranEfektif: kosong atau hilang dibaca peserta; peran sah apa adanya; nilai lain null", () => {
    for (const v of [undefined, null, "", "peserta"]) assert.equal(K.peranEfektif(v), "peserta", String(v));
    assert.equal(K.peranEfektif("tentor"), "tentor");
    assert.equal(K.peranEfektif("fasilitator"), "fasilitator");
    for (const v of ["admin", "Tentor", " peserta", 1, {}, [], true]) assert.equal(K.peranEfektif(v), null, String(v));
  });

  test("rencanaPenghitung: kurangi penghitung perannya saja", () => {
    const program = { jumlahPendaftar: 5, jumlahTentor: 3, jumlahFasilitator: 2 };
    assert.deepEqual(K.rencanaPenghitung(program, "peserta", "diterima"), { jumlahPendaftar: 4 });
    assert.deepEqual(K.rencanaPenghitung(program, "tentor", "menunggu"), { jumlahTentor: 2 });
    assert.deepEqual(K.rencanaPenghitung(program, "fasilitator", "diterima"), { jumlahFasilitator: 1 });
    // Pendaftar lama tanpa peran, atau peran kosong: peserta.
    assert.deepEqual(K.rencanaPenghitung(program, undefined, "diterima"), { jumlahPendaftar: 4 });
    assert.deepEqual(K.rencanaPenghitung(program, "", "menunggu"), { jumlahPendaftar: 4 });
  });

  test("rencanaPenghitung: peran tidak dikenal tidak mengubah penghitung mana pun (tidak pernah dihitung saat mendaftar)", () => {
    const program = { jumlahPendaftar: 5, jumlahTentor: 3, jumlahFasilitator: 2 };
    for (const peran of ["admin", "Tentor", 1, {}]) assert.equal(K.rencanaPenghitung(program, peran, "diterima"), null, String(peran));
  });

  test("rencanaPenghitung: status ditolak tidak mengurangi penghitung", () => {
    const program = { jumlahPendaftar: 5, jumlahTentor: 3, jumlahFasilitator: 2 };
    for (const peran of ["peserta", "tentor", "fasilitator", undefined]) assert.equal(K.rencanaPenghitung(program, peran, "ditolak"), null);
  });

  test("rencanaPenghitung: tidak pernah di bawah 0 dan tahan nilai aneh", () => {
    for (const nilai of [0, -1, 2.5, NaN, Infinity, "3", null, undefined, {}]) {
      assert.equal(K.rencanaPenghitung({ jumlahPendaftar: nilai }, "peserta", "diterima"), null, String(nilai));
    }
    assert.equal(K.rencanaPenghitung({}, "peserta", "diterima"), null, "penghitung belum ada");
    assert.deepEqual(K.rencanaPenghitung({ jumlahPendaftar: 1 }, "peserta", "diterima"), { jumlahPendaftar: 0 });
    // Penghitung peran lain yang kosong tidak mengganggu.
    assert.equal(K.rencanaPenghitung({ jumlahPendaftar: 4 }, "tentor", "diterima"), null);
  });
});

describe("keluarkanUidDariSlot", () => {
  const slot = {
    kelas: "A",
    mapel: "pk",
    tentor: [
      { uid: "t1", nama: "Budi Contoh" },
      { uid: "t2", nama: "Sari Contoh" },
    ],
    tentorUid: ["t1", "t2"],
    fasilitator: [{ uid: "f1", nama: "Dewi Contoh" }],
    fasilitatorUid: ["f1"],
  };
  const kolom = ["tentorUid", "fasilitatorUid"];

  test("mengeluarkan tentor dari larik uid dan larik petanya, tamu lain tetap", () => {
    assert.deepEqual(K.keluarkanUidDariSlot(slot, "t1", kolom), { tentorUid: ["t2"], tentor: [{ uid: "t2", nama: "Sari Contoh" }] });
  });

  test("mengeluarkan fasilitator; hanya kolom yang berubah ikut dalam hasil", () => {
    assert.deepEqual(K.keluarkanUidDariSlot(slot, "f1", kolom), { fasilitatorUid: [], fasilitator: [] });
  });

  test("uid yang tidak ada: null (tidak menulis apa pun)", () => {
    assert.equal(K.keluarkanUidDariSlot(slot, "z9", kolom), null);
    assert.equal(K.keluarkanUidDariSlot({}, "t1", kolom), null);
    assert.equal(K.keluarkanUidDariSlot({ tentorUid: "bukanLarik", tentor: null }, "t1", kolom), null);
  });

  test("uid yang hanya ada di salah satu larik (data tidak konsisten) tetap dikeluarkan", () => {
    assert.deepEqual(K.keluarkanUidDariSlot({ tentorUid: ["t1"], tentor: [] }, "t1", kolom), { tentorUid: [] });
    assert.deepEqual(K.keluarkanUidDariSlot({ tentorUid: [], tentor: [{ uid: "t1", nama: "X" }] }, "t1", kolom), { tentor: [] });
  });

  test("uid ganda dan unsur aneh: hanya uid itu yang hilang", () => {
    const aneh = { tentorUid: ["t1", "t1", "t2"], tentor: [{ uid: "t1" }, "teks", null, { uid: "t2" }, { nama: "tanpa uid" }] };
    assert.deepEqual(K.keluarkanUidDariSlot(aneh, "t1", ["tentorUid"]), { tentorUid: ["t2"], tentor: ["teks", null, { uid: "t2" }, { nama: "tanpa uid" }] });
  });

  test("tidak mengubah masukan", () => {
    const salinan = structuredClone(slot);
    K.keluarkanUidDariSlot(slot, "t1", kolom);
    assert.deepEqual(slot, salinan);
  });

  test("kolom registri slot (tentorUid|fasilitatorUid) dikenali", () => {
    const e = S.KOLEKSI_DATA_PER_UID.find((x) => x.nama === "slot");
    assert.deepEqual(e.kolom.split("|"), kolom);
    for (const k of kolom) assert.ok(k.endsWith("Uid"));
  });
});

describe("bank soal", () => {
  test("draf dan perlu_revisi dihapus; selain itu dianonimkan", () => {
    assert.equal(K.rencanaBankSoal("draf"), "hapus");
    assert.equal(K.rencanaBankSoal("perlu_revisi"), "hapus");
    for (const status of ["diajukan", "disetujui", "tidakDikenal", undefined, null, 1]) assert.equal(K.rencanaBankSoal(status), "anonimkan", String(status));
    assert.deepEqual(
      [...S.ENUM.statusBank].map((s) => [s, K.rencanaBankSoal(s)]),
      [["draf", "hapus"], ["diajukan", "anonimkan"], ["perlu_revisi", "hapus"], ["disetujui", "anonimkan"]],
      "setiap status bank soal di skema punya nasib",
    );
  });

  test("isi anonim: penulisUid null, nama dan catatan admin kosong", () => {
    assert.deepEqual({ ...K.ANONIM_BANK_SOAL }, { penulisUid: null, penulisNama: "", catatanAdmin: "" });
  });
});

describe("jalur registri", () => {
  test("isiJalur mengisi placeholder dan menolak yang tidak punya nilai", () => {
    assert.equal(K.isiJalur("program/{pid}/pendaftar/{uid}", { pid: "p1", uid: "u1" }), "program/p1/pendaftar/u1");
    assert.equal(K.isiJalur("bank_soal", {}), "bank_soal");
    assert.throws(() => K.isiJalur("program/{pid}/x/{uid}", { pid: "p1" }), /nilai \{uid\} tidak tersedia/);
  });

  test("jalurMemuat dan koleksiDariJalur", () => {
    assert.ok(K.jalurMemuat("program/{pid}/skor/{uid}", "pid"));
    assert.ok(!K.jalurMemuat("keanggotaan/{uid}", "pid"));
    const harap = {
      pendaftar: "pendaftar",
      catatanInternal: "catatanInternal",
      keanggotaan: "keanggotaan",
      skor: "skor",
      absen: "absen",
      abstrak: "abstrak",
      koreksi: "koreksi",
      coba: "coba",
      slot: "slot",
      "materi.penulisUid": "materi",
      "pertemuan.diperbaruiOleh": "pertemuan",
      "meet.diperbaruiOleh": "meet",
      "koreksi.olehUid": "koreksi",
      bank_soal: "bank_soal",
      foto: "formal",
      profil: "pengguna",
    };
    for (const e of S.KOLEKSI_DATA_PER_UID) assert.equal(K.koleksiDariJalur(e.jalur), harap[e.nama], e.nama);
    assert.equal(Object.keys(harap).length, S.KOLEKSI_DATA_PER_UID.length, "tabel harapan mencakup seluruh registri");
  });

  test("awalanProgram dan awalanTetap untuk foto", () => {
    const foto = S.KOLEKSI_DATA_PER_UID.find((e) => e.nama === "foto");
    assert.equal(K.awalanProgram(foto.jalur, "prog-1"), "foto/prog-1/");
    assert.equal(K.awalanTetap(foto.jalur), "foto/");
    assert.equal(K.isiJalur(foto.jalur, { pid: "prog-1", uid: "u1" }), "foto/prog-1/u1/formal");
    assert.equal(K.awalanTetap("bank_soal"), "bank_soal");
  });

  test("idProgramDariJalur hanya untuk dokumen di bawah program", () => {
    assert.equal(K.idProgramDariJalur("program/p1/pendaftar/u1"), "p1");
    assert.equal(K.idProgramDariJalur("program/p1/pertemuan/A_pu_1/coba/u1"), "p1");
    assert.equal(K.idProgramDariJalur("program/p1"), null);
    assert.equal(K.idProgramDariJalur("keanggotaan/u1"), null);
    assert.equal(K.idProgramDariJalur("sesi/x/pendaftar/y"), null);
    assert.equal(K.idProgramDariJalur(""), null);
  });

  test("fotoMilikUid mencocokkan segmen uid persis", () => {
    assert.ok(K.fotoMilikUid("foto/p1/u1/formal", "u1"));
    assert.ok(!K.fotoMilikUid("foto/p1/u10/formal", "u1"));
    assert.ok(!K.fotoMilikUid("foto/u1/p1/formal", "u1"), "uid di segmen program bukan milik uid");
    assert.ok(!K.fotoMilikUid("materi/p1/u1/formal", "u1"));
    assert.ok(!K.fotoMilikUid("foto/p1/u1", "u1"), "tanpa nama berkas");
    assert.ok(!K.fotoMilikUid("", "u1"));
  });

  test("segmenAman menolak segmen yang berbahaya sebagai id jalur", () => {
    for (const v of ["u1", "A_pu_1", "x".repeat(128), "uji-p-3"]) assert.ok(K.segmenAman(v), v);
    for (const v of ["", ".", "..", "__x__", "a/b", "/", undefined, null, 1, {}, "x".repeat(1501)]) assert.ok(!K.segmenAman(v), String(v));
  });
});

describe("jalankanBerbatas", () => {
  test("memproses semua unsur dengan serentak paling banyak `batas`", async () => {
    let jalan = 0;
    let puncak = 0;
    const selesai = [];
    await K.jalankanBerbatas([1, 2, 3, 4, 5, 6, 7, 8, 9], 3, async (n) => {
      jalan += 1;
      puncak = Math.max(puncak, jalan);
      await new Promise((r) => setTimeout(r, 5));
      selesai.push(n);
      jalan -= 1;
    });
    assert.deepEqual(selesai.sort((a, b) => a - b), [1, 2, 3, 4, 5, 6, 7, 8, 9]);
    assert.ok(puncak <= 3 && puncak >= 2, `puncak serentak ${puncak}`);
  });

  test("daftar kosong dan batas lebih besar dari daftar", async () => {
    await K.jalankanBerbatas([], 4, async () => assert.fail("tidak boleh dipanggil"));
    const dilihat = [];
    await K.jalankanBerbatas(["a"], 10, async (x) => void dilihat.push(x));
    assert.deepEqual(dilihat, ["a"]);
  });

  test("galat pertama dilempar setelah pekerja berhenti; unsur baru tidak diambil lagi", async () => {
    const dipanggil = [];
    const galat = new Error("gagal di 2");
    await assert.rejects(
      K.jalankanBerbatas([1, 2, 3, 4, 5, 6], 1, async (n) => {
        dipanggil.push(n);
        if (n === 2) throw galat;
      }),
      (e) => e === galat,
    );
    assert.deepEqual(dipanggil, [1, 2], "tidak ada unsur baru setelah gagal");
  });

  test("tidak ada pekerjaan latar tersisa setelah janji selesai", async () => {
    let selesai = 0;
    await assert.rejects(
      K.jalankanBerbatas([1, 2, 3, 4], 4, async (n) => {
        await new Promise((r) => setTimeout(r, n * 5));
        if (n === 1) throw new Error("x");
        selesai += 1;
      }),
      /x/,
    );
    const saatKembali = selesai;
    await new Promise((r) => setTimeout(r, 40));
    assert.equal(selesai, saatKembali, "semua pekerja sudah selesai ketika janji kembali");
  });
});

describe("PenulisMassal menunggu SEMUA janji", () => {
  /** BulkWriter palsu: `tunda` ms sebelum menyelesaikan; galat menurut `gagal(ref)`. */
  function dbPalsu({ gagal = () => null, tunda = 1 } = {}) {
    const dicatat = { hapus: [], perbarui: [], flush: 0, tutup: 0 };
    const tulis = (jenis, ref, data) =>
      new Promise((selesai, tolak) => {
        setTimeout(() => {
          dicatat[jenis].push({ ref, data });
          const g = gagal(ref);
          if (g) tolak(g);
          else selesai({});
        }, tunda);
      });
    const penulis = {
      delete: (ref) => tulis("hapus", ref),
      update: (ref, data) => tulis("perbarui", ref, data),
      flush: async () => {
        dicatat.flush += 1;
        await new Promise((r) => setTimeout(r, tunda * 3));
      },
      close: async () => {
        dicatat.tutup += 1;
        await new Promise((r) => setTimeout(r, tunda * 3));
      },
    };
    return { db: { bulkWriter: () => penulis }, dicatat };
  }

  test("tunggu menunggu semua penulisan, termasuk yang lambat", async () => {
    const { db, dicatat } = dbPalsu({ tunda: 5 });
    const p = new K.PenulisMassal(db);
    for (let i = 0; i < 20; i++) p.hapus(`d${i}`);
    p.perbarui("u1", { a: 1 });
    await p.tunggu();
    assert.equal(dicatat.hapus.length, 20);
    assert.equal(dicatat.perbarui.length, 1);
    await p.tutup();
    assert.equal(dicatat.tutup, 1);
  });

  test("galat penulisan dilempar sebagai galat biasa (bukan penolakan janji tak tertangani)", async () => {
    const taktertangani = [];
    const dengar = (e) => taktertangani.push(e);
    process.on("unhandledRejection", dengar);
    try {
      const galat = Object.assign(new Error("izin ditolak"), { code: 7 });
      const { db } = dbPalsu({ gagal: (ref) => (ref === "buruk" ? galat : null) });
      const p = new K.PenulisMassal(db);
      p.hapus("bagus1");
      p.hapus("buruk");
      p.hapus("bagus2");
      await assert.rejects(p.tunggu(), (e) => e === galat);
      await new Promise((r) => setTimeout(r, 20));
      assert.deepEqual(taktertangani, [], "tidak ada unhandledRejection");
      // Setelah dilempar sekali, antrean bersih: tunggu berikutnya tidak melempar lagi.
      await p.tunggu();
      await p.tutup();
    } finally {
      process.off("unhandledRejection", dengar);
    }
  });

  test("memperbarui dokumen yang sudah hilang (NOT_FOUND) dianggap berhasil, hapus tidak pernah dianggap galat NOT_FOUND palsu", async () => {
    const hilang = Object.assign(new Error("tidak ada"), { code: 5 });
    const { db } = dbPalsu({ gagal: (ref) => (ref === "hilang" ? hilang : null) });
    const p = new K.PenulisMassal(db);
    p.perbarui("hilang", { a: 1 });
    p.perbarui("ada", { a: 1 });
    await p.tunggu();
    await p.tutup();
    // Galat lain pada pembaruan tetap dilempar.
    const { db: db2 } = dbPalsu({ gagal: () => Object.assign(new Error("habis"), { code: 8 }) });
    const p2 = new K.PenulisMassal(db2);
    p2.perbarui("x", {});
    await assert.rejects(p2.tutup(), /habis/);
  });

  test("tutup aman dipanggil berulang dan melempar galat yang tertunda", async () => {
    const { db, dicatat } = dbPalsu({ gagal: () => new Error("gagal tulis") });
    const p = new K.PenulisMassal(db);
    p.hapus("a");
    await assert.rejects(p.tutup(), /gagal tulis/);
    await p.tutup();
    assert.equal(dicatat.tutup, 1);
  });
});

describe("jalankanTransaksi: transaksi yang ditutup karena rebutan diulang", () => {
  const tertutup = () => Object.assign(new Error("3 INVALID_ARGUMENT: Transaction is invalid or closed."), { code: 3 });

  test("transaksiTertutup mengenali INVALID_ARGUMENT 'Transaction is invalid or closed' saja", () => {
    assert.ok(K.transaksiTertutup(tertutup()));
    assert.ok(K.transaksiTertutup({ code: "invalid-argument", message: "transaction is INVALID or closed" }));
    for (const galat of [
      new Error("Transaction is invalid or closed"), // tanpa kode
      Object.assign(new Error("Transaction is invalid or closed"), { code: 10 }),
      Object.assign(new Error("Nilai tidak sah"), { code: 3 }),
      null,
      undefined,
      "Transaction is invalid or closed",
      5,
    ]) {
      assert.ok(!K.transaksiTertutup(galat), String(galat));
    }
  });

  test("diulang dari awal sampai berhasil", async () => {
    let percobaan = 0;
    const db = {
      runTransaction: async (fn) => {
        percobaan += 1;
        if (percobaan < 3) throw tertutup();
        return fn({});
      },
    };
    assert.equal(await K.jalankanTransaksi(db, async () => "selesai"), "selesai");
    assert.equal(percobaan, 3);
  });

  test("habis percobaan: galat aborted kontrak, bukan galat internal", async () => {
    let percobaan = 0;
    const db = {
      runTransaction: async () => {
        percobaan += 1;
        throw tertutup();
      },
    };
    await assert.rejects(K.jalankanTransaksi(db, async () => "x"), (e) => e.code === "aborted" && e.message === "Server sedang sibuk. Coba lagi.");
    assert.equal(percobaan, 4);
  });

  test("galat lain tidak diulang dan diteruskan apa adanya; ABORTED dipetakan ke aborted", async () => {
    let percobaan = 0;
    const galat = new Error("izin ditolak");
    await assert.rejects(
      K.jalankanTransaksi(
        {
          runTransaction: async () => {
            percobaan += 1;
            throw galat;
          },
        },
        async () => "x",
      ),
      (e) => e === galat,
    );
    assert.equal(percobaan, 1);

    percobaan = 0;
    await assert.rejects(
      K.jalankanTransaksi(
        {
          runTransaction: async () => {
            percobaan += 1;
            throw Object.assign(new Error("terlalu banyak rebutan"), { code: 10 });
          },
        },
        async () => "x",
      ),
      (e) => e.code === "aborted" && e.message === "Server sedang sibuk. Coba lagi.",
    );
    assert.equal(percobaan, 1, "ABORTED sudah diulang oleh SDK; pembungkus tidak mengulang lagi");
  });
});

describe("uidDataPendaftar: sumber uid penghapusan massal", () => {
  /** Firestore palsu: `program/{pid}/pendaftar|catatanInternal` dan `keanggotaan where programId`. */
  function dbPalsu({ pendaftar = [], catatan = [], anggota = [] }) {
    const hasil = (ids) => ({ docs: ids.map((id) => ({ id })), size: ids.length });
    const kueri = (ids) => ({ select: () => ({ get: async () => hasil(ids) }), where: () => kueri(ids) });
    return {
      collection: (nama) =>
        nama === "program"
          ? { doc: () => ({ collection: (n) => kueri(n === "pendaftar" ? pendaftar : catatan) }) }
          : nama === "keanggotaan"
            ? kueri(anggota)
            : assert.fail(`koleksi tak terduga: ${nama}`),
    };
  }

  test("gabungan pendaftar, catatan internal, dan keanggotaan program tanpa duplikat; dihapus = jumlah pendaftar", async () => {
    const db = dbPalsu({ pendaftar: ["a", "b"], catatan: ["b", "c"], anggota: ["a", "d"] });
    const hasil = await K.uidDataPendaftar(db, "p1", { keanggotaan: true });
    assert.deepEqual([...hasil.uid].sort(), ["a", "b", "c", "d"]);
    assert.equal(hasil.pendaftar, 2);
  });

  test("tanpa keanggotaan (seminar): keanggotaan tidak dibaca", async () => {
    const db = dbPalsu({ pendaftar: ["a"], catatan: [], anggota: ["z"] });
    const hasil = await K.uidDataPendaftar(db, "p1", { keanggotaan: false });
    assert.deepEqual(hasil, { uid: ["a"], pendaftar: 1 });
  });

  test("program kosong; id program tidak aman ditolak", async () => {
    assert.deepEqual(await K.uidDataPendaftar(dbPalsu({}), "p1", { keanggotaan: true }), { uid: [], pendaftar: 0 });
    for (const pid of ["", "..", "a/b", "__p__"]) await assert.rejects(K.uidDataPendaftar(dbPalsu({}), pid, { keanggotaan: true }), /programId tidak valid/, pid);
  });
});

describe("hapusDataUid: masukan tidak sah ditolak sebelum menyentuh Firestore", () => {
  const dbMeledak = new Proxy({}, { get: () => assert.fail("Firestore tidak boleh disentuh") });

  test("uid dan programId harus segmen jalur yang aman", async () => {
    for (const uid of ["", ".", "..", "__x__", "a/b", undefined, null, 5]) {
      await assert.rejects(K.hapusDataUid(dbMeledak, uid, { programId: "p1" }), /uid tidak valid/, String(uid));
    }
    for (const programId of ["", "..", "a/b", "__p__", 5, undefined]) {
      await assert.rejects(K.hapusDataUid(dbMeledak, "u1", { programId }), /programId tidak valid/, String(programId));
    }
  });

  test("nama entri tidak dikenal pada hanya atau kecuali ditolak", async () => {
    await assert.rejects(K.hapusDataUid(dbMeledak, "u1", { programId: "p1", hanya: ["tidakAda"] }), /tidak dikenal/);
    await assert.rejects(K.hapusDataUid(dbMeledak, "u1", { programId: null, kecuali: ["tidakAda"] }), /tidak dikenal/);
  });
});

describe("periksaBolehHapusPendaftar", () => {
  const sekarang = Date.parse("2026-11-23T05:00:00Z");
  const bimbel = (patch = {}) => ({ jenis: "bimbel", status: "terbit", berakhir: ts(sekarang - HARI), tutup: ts(sekarang - 10 * HARI), ...patch });
  const seminar = (patch = {}) => ({ jenis: "seminar", status: "terbit", tutup: ts(sekarang - HARI), ...patch });
  const gagal = (pesan) => ({ kode: "failed-precondition", pesan });

  test("bimbel: boleh setelah berakhir (waktu), tepat di batas berakhir, atau status selesai", () => {
    assert.equal(periksaBolehHapusPendaftar(bimbel(), sekarang), null);
    assert.equal(periksaBolehHapusPendaftar(bimbel({ berakhir: ts(sekarang) }), sekarang), null, "sekarang >= berakhir");
    assert.equal(periksaBolehHapusPendaftar(bimbel({ status: "selesai", berakhir: ts(sekarang + 30 * HARI) }), sekarang), null);
  });

  test("bimbel: sebelum berakhir ditolak dengan pesan kontrak", () => {
    assert.deepEqual(periksaBolehHapusPendaftar(bimbel({ berakhir: ts(sekarang + HARI) }), sekarang), gagal("Data pendaftar bisa dihapus setelah program berakhir."));
    assert.deepEqual(periksaBolehHapusPendaftar(bimbel({ berakhir: ts(sekarang + 1) }), sekarang), gagal("Data pendaftar bisa dihapus setelah program berakhir."));
    assert.deepEqual(periksaBolehHapusPendaftar(bimbel({ status: "draf", berakhir: ts(sekarang + HARI) }), sekarang).kode, "failed-precondition");
  });

  test("bimbel: berakhir kosong memberi galat yang jelas (bukan crash), juga untuk program selesai", () => {
    for (const berakhir of [undefined, null, "bukanWaktu", NaN]) {
      const hasil = periksaBolehHapusPendaftar({ jenis: "bimbel", status: "terbit", berakhir }, sekarang);
      assert.deepEqual(hasil, gagal("Tanggal berakhir program belum diisi."), String(berakhir));
    }
    assert.deepEqual(periksaBolehHapusPendaftar({ jenis: "bimbel", status: "selesai" }, sekarang), gagal("Tanggal berakhir program belum diisi."));
  });

  test("bimbel: berakhir boleh berupa milidetik angka", () => {
    assert.equal(periksaBolehHapusPendaftar(bimbel({ berakhir: sekarang - 1 }), sekarang), null);
    assert.equal(periksaBolehHapusPendaftar(bimbel({ berakhir: sekarang + 1 }), sekarang).kode, "failed-precondition");
  });

  test("program yang sedang dihapus ditolak untuk semua jenis", () => {
    assert.deepEqual(periksaBolehHapusPendaftar(bimbel({ status: "dihapus" }), sekarang), gagal("Program sedang dihapus."));
    assert.deepEqual(periksaBolehHapusPendaftar(seminar({ status: "dihapus" }), sekarang), gagal("Program sedang dihapus."));
  });

  test("seminar: semantik lama, hanya setelah pendaftaran ditutup", () => {
    assert.equal(periksaBolehHapusPendaftar(seminar(), sekarang), null);
    assert.equal(periksaBolehHapusPendaftar(seminar({ tutup: ts(sekarang) }), sekarang), null);
    assert.deepEqual(periksaBolehHapusPendaftar(seminar({ tutup: ts(sekarang + HARI) }), sekarang), gagal("Data pendaftar bisa dihapus setelah pendaftaran ditutup."));
  });

  test("seminar: `tutup` kosong memberi galat yang jelas (dulu crash)", () => {
    for (const tutup of [undefined, null]) assert.deepEqual(periksaBolehHapusPendaftar(seminar({ tutup }), sekarang), gagal("Tanggal tutup pendaftaran belum diisi."));
  });

  test("seminar tidak terpengaruh `berakhir`; jenis hilang dibaca semantik lama", () => {
    assert.equal(periksaBolehHapusPendaftar(seminar({ berakhir: ts(sekarang + 99 * HARI) }), sekarang), null);
    assert.equal(periksaBolehHapusPendaftar({ status: "terbit", tutup: ts(sekarang - 1) }, sekarang), null);
    assert.equal(periksaBolehHapusPendaftar({ status: "terbit", tutup: ts(sekarang + 1) }, sekarang).kode, "failed-precondition");
  });
});

describe("pesertaTryoutProgram (gating tryout program)", () => {
  test("peserta diterima boleh; peran kosong atau hilang dibaca peserta", () => {
    for (const peran of ["peserta", "", undefined, null]) assert.ok(pesertaTryoutProgram("diterima", peran), String(peran));
  });

  test("tentor, fasilitator, dan peran tidak dikenal ditolak walau diterima", () => {
    for (const peran of ["tentor", "fasilitator", "admin", "Peserta", " peserta", 1, {}, [], true]) {
      assert.ok(!pesertaTryoutProgram("diterima", peran), String(peran));
    }
  });

  test("status selain diterima ditolak untuk peran apa pun", () => {
    for (const status of ["menunggu", "ditolak", undefined, null, "", "Diterima", 1]) {
      for (const peran of ["peserta", undefined, "tentor"]) assert.ok(!pesertaTryoutProgram(status, peran), `${status}/${peran}`);
    }
  });
});
