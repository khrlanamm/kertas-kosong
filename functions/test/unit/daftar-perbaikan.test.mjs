// Tes murni perbaikan pendaftaran dan pembatalan program (kontrak 8.1, 8.2, 8.10; amandemen A-72, A-73, A-75): pesan program
// berakhir, program yang disembunyikan saat batal, dan pembersihan sisa data setelah batal. Tanpa emulator dan tanpa Firebase.
import assert from "node:assert/strict";
import { describe, test } from "node:test";

const A = await import("../../lib/bimbel/daftar/aturan.js");
const B = await import("../../lib/bimbel/daftar/bersihkan.js");
const K = await import("../../lib/bimbel/kaskadeUid.js");
const S = await import("../../lib/bimbel/skema.js");

describe("galatProgramBerakhir (A-72)", () => {
  test("pesan 'sudah ditutup' menyebut perannya, sama dengan jendela yang tutup", () => {
    assert.equal(A.galatProgramBerakhir("peserta"), "Pendaftaran peserta sudah ditutup.");
    assert.equal(A.galatProgramBerakhir("tentor"), "Pendaftaran tentor sudah ditutup.");
    assert.equal(A.galatProgramBerakhir("fasilitator"), "Pendaftaran fasilitator sudah ditutup.");
    for (const peran of S.ENUM.peran) assert.equal(A.galatProgramBerakhir(peran), A.galatJendela("tutup", peran), peran);
  });
});

describe("programTersembunyi (batal pada program yang tidak terlihat peserta)", () => {
  test("draf dan dihapus tersembunyi, dijawab seperti id yang tidak ada", () => {
    assert.equal(A.programTersembunyi("draf"), true);
    assert.equal(A.programTersembunyi("dihapus"), true);
  });

  test("terbit dan selesai pernah terlihat, jadi tidak tersembunyi; nilai asing tidak dianggap tersembunyi", () => {
    for (const status of ["terbit", "selesai", undefined, null, "", "Draf", "DIHAPUS", 1, {}]) assert.equal(A.programTersembunyi(status), false, String(status));
  });

  test("setiap status program di skema punya jawaban yang jelas", () => {
    assert.deepEqual(
      S.ENUM.statusProgram.map((s) => [s, A.programTersembunyi(s)]),
      [["draf", true], ["terbit", false], ["selesai", false], ["dihapus", true]],
    );
  });

  test("pesan yang dikembalikan untuk program tersembunyi sama dengan pesan id yang tidak ada", () => {
    assert.equal(A.GALAT_PROGRAM_TIDAK_ADA, "Program tidak ditemukan.");
    assert.equal(A.GALAT_PROGRAM_TIDAK_AKTIF, "Program sudah tidak aktif. Pendaftaran tidak bisa dibatalkan.");
  });
});

describe("ENTRI_SISA_BATAL", () => {
  test("seluruh data peserta program itu selain yang sudah diurus transaksi batal (pendaftar, keanggotaan, penghitung) dan pengendali (foto)", () => {
    assert.deepEqual([...B.ENTRI_SISA_BATAL], ["catatanInternal", "skor", "absen", "abstrak", "koreksi", "hadiah", "jawaban", "jawabanBerkas", "coba", "konsultasiSeminar"]);
    const nama = new Set(S.KOLEKSI_DATA_PER_UID.map((e) => e.nama));
    for (const n of B.ENTRI_SISA_BATAL) assert.ok(nama.has(n), `${n} tidak ada di registri`);
    // Urutan eksekusi mengikuti registri.
    assert.deepEqual(K.rencanaEntri({ hanya: B.ENTRI_SISA_BATAL }).map((e) => e.nama), [...B.ENTRI_SISA_BATAL]);
    // Data di profil diisi dan diubah di Profil, jadi milik akun dan tetap sampai akun dihapus (A-148).
    assert.ok(!B.ENTRI_SISA_BATAL.includes("profil"));
  });

  test("sama dengan ENTRI_DATA_PESERTA dikurangi pendaftar, keanggotaan, dan foto (peserta yang diterima otomatis tidak boleh tertinggal di papan), ditambah penunjuk Konsultasi Jurusan", () => {
    const diurusLain = ["pendaftar", "keanggotaan", "foto"];
    assert.deepEqual([...B.ENTRI_SISA_BATAL].sort(), [...K.ENTRI_DATA_PESERTA.filter((n) => !diurusLain.includes(n)), "konsultasiSeminar"].sort());
    // Papan peringkat dibaca dari `skor`; kegiatan peserta dari absen, abstrak, koreksi, dan kunci percobaan (`coba`).
    for (const n of ["skor", "absen", "abstrak", "koreksi", "coba"]) assert.ok(B.ENTRI_SISA_BATAL.includes(n), n);
  });

  test("tidak memuat yang sudah diurus transaksi batal atau pengendali (tidak boleh dikurangi atau dihapus dua kali), tim pengajar, dan data akun", () => {
    // `pendaftar` dan `keanggotaan` ikut ditulis ulang oleh pendaftaran serentak (klik ganda); `foto` ditangani `hapusFotoYatim`.
    for (const n of ["pendaftar", "keanggotaan", "foto", "slot", "materi.penulisUid", "pertemuan.diperbaruiOleh", "meet.diperbaruiOleh", "koreksi.olehUid", "bank", "bank_soal", "fotoAkun", "bacaanKabar", "profil"]) {
      assert.ok(!B.ENTRI_SISA_BATAL.includes(n), n);
    }
  });

  test("setiap entri bisa dijalankan pelaksana kaskade (rencanaEntri tidak melempar) dan hanya menyentuh data program itu", () => {
    const rencana = K.rencanaEntri({ hanya: B.ENTRI_SISA_BATAL });
    assert.equal(rencana.length, B.ENTRI_SISA_BATAL.length);
    // `konsultasiSeminar/{uid}` satu dokumen per akun: pelaksana menghapusnya hanya bila `programId`-nya program yang dibatalkan.
    for (const e of rencana) if (e.nama !== "konsultasiSeminar") assert.ok(K.jalurMemuat(e.jalur, "pid"), `${e.nama} dibatasi ke program itu`);
  });
});

describe("kodeGalat: hanya kode, tidak pernah pesan", () => {
  test("kode angka gRPC, kode teks HttpsError, dan kode sistem dipertahankan", () => {
    assert.equal(B.kodeGalat(Object.assign(new Error("x"), { code: 5 })), "5");
    assert.equal(B.kodeGalat({ code: "aborted" }), "aborted");
    assert.equal(B.kodeGalat(Object.assign(new Error("x"), { code: "ENOTFOUND" })), "ENOTFOUND");
    assert.equal(B.kodeGalat({ code: "auth/user-not-found" }), "auth/user-not-found");
  });

  test("tanpa kode: nama tipenya; selain itu 'tidak-dikenal'; pesan tidak pernah ikut", () => {
    assert.equal(B.kodeGalat(new TypeError("pengguna/uidRahasia9 tidak ada")), "TypeError");
    assert.equal(B.kodeGalat(new Error("noHp 081234567890")), "Error");
    for (const v of ["teks", 5, null, undefined, {}, { code: {} }, { code: "kode dengan spasi dan 081234567890" }, { code: "x".repeat(65) }]) {
      const hasil = B.kodeGalat(v);
      assert.ok(!/0812|uidRahasia|spasi/.test(hasil), `${String(v)} -> ${hasil}`);
    }
    assert.equal(B.kodeGalat("teks"), "tidak-dikenal");
    assert.equal(B.kodeGalat(null), "tidak-dikenal");
  });
});

describe("bersihkanSetelahBatal", () => {
  const db = { penanda: "db palsu" };

  test("memanggil kaskade per-uid untuk program itu saja, hanya entri sisa (data kegiatan dan catatan; profil tidak), tanpa menyentuh penghitung", async () => {
    const panggilan = [];
    const hasil = await B.bersihkanSetelahBatal(db, "uid-1", "prog-1", {
      hapus: async (...argumen) => void panggilan.push(argumen),
      catat: () => assert.fail("tidak ada peringatan bila berhasil"),
    });
    assert.equal(hasil, true);
    assert.equal(panggilan.length, 1);
    const [dbDipakai, uid, opsi] = panggilan[0];
    assert.equal(dbDipakai, db);
    assert.equal(uid, "uid-1");
    assert.deepEqual(
      { ...opsi, hanya: [...opsi.hanya] },
      { programId: "prog-1", hanya: ["catatanInternal", "skor", "absen", "abstrak", "koreksi", "hadiah", "jawaban", "jawabanBerkas", "coba", "konsultasiSeminar"], penghitung: false },
    );
  });

  test("galat pembersihan tidak dilempar: dicatat dengan id program dan kode saja, tanpa uid, pesan, atau data pribadi", async () => {
    const dicatat = [];
    const galat = Object.assign(new Error("5 NOT_FOUND: pengguna/uid-rahasia-77 noHp 081234567890 alamat Jalan Contoh"), { code: 5 });
    const hasil = await B.bersihkanSetelahBatal(db, "uid-rahasia-77", "prog-1", {
      hapus: async () => {
        throw galat;
      },
      catat: (pesan, data) => dicatat.push({ pesan, data }),
    });
    assert.equal(hasil, false, "pembatalan tetap berhasil; pembersihan dilaporkan gagal");
    assert.equal(dicatat.length, 1);
    assert.equal(dicatat[0].pesan, "Pembersihan data setelah batal daftar gagal.");
    assert.deepEqual(dicatat[0].data, { programId: "prog-1", kode: "5" });
    const mentah = JSON.stringify(dicatat);
    for (const bocor of ["uid-rahasia-77", "081234567890", "Jalan Contoh", "NOT_FOUND", "pengguna/"]) assert.ok(!mentah.includes(bocor), `log memuat ${bocor}`);
  });

  test("galat apa pun, juga yang bukan Error, ditelan", async () => {
    for (const nilai of ["teks", 42, null, undefined, { code: 8 }, new RangeError("x")]) {
      const dicatat = [];
      const hasil = await B.bersihkanSetelahBatal(db, "u", "p", {
        hapus: async () => {
          throw nilai;
        },
        catat: (pesan, data) => dicatat.push(data),
      });
      assert.equal(hasil, false, String(nilai));
      assert.equal(dicatat.length, 1);
      assert.deepEqual(Object.keys(dicatat[0]).sort(), ["kode", "programId"]);
    }
  });

  test("pelaksana bawaan (hapusDataUid sungguhan) juga ditelan: galat dari Firestore yang rusak hanya dicatat", async () => {
    const dicatat = [];
    const dbMeledak = new Proxy({}, { get: () => assert.fail("Firestore tidak boleh disentuh: rahasia-uid-88") });
    const hasil = await B.bersihkanSetelahBatal(dbMeledak, "rahasia-uid-88", "prog-2", { catat: (pesan, data) => dicatat.push(data) });
    assert.equal(hasil, false);
    assert.equal(dicatat.length, 1);
    assert.equal(dicatat[0].programId, "prog-2");
    assert.ok(!JSON.stringify(dicatat).includes("rahasia-uid-88"));
  });

  test("uid yang bukan segmen jalur aman ditolak pelaksana dan ditelan (pembatalan tidak gagal karenanya)", async () => {
    const dicatat = [];
    const dbMeledak = new Proxy({}, { get: () => assert.fail("Firestore tidak boleh disentuh") });
    assert.equal(await B.bersihkanSetelahBatal(dbMeledak, "a/b", "prog-3", { catat: (_p, data) => dicatat.push(data) }), false);
    assert.equal(dicatat.length, 1);
  });
});
