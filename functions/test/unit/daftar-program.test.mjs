// Tes murni aturan pendaftaran dan pembatalan program (kontrak bagian 8.1 dan 8.2). Tanpa emulator dan tanpa Firebase.
import assert from "node:assert/strict";
import { describe, test } from "node:test";

const A = await import("../../lib/bimbel/daftar/aturan.js");
const F = await import("../../lib/bimbel/berkasFoto.js");

const MAKS = 1572864;

describe("pesan galat persis kontrak", () => {
  test("teks tetap", () => {
    assert.equal(A.GALAT_PROGRAM_TIDAK_ADA, "Program tidak ditemukan.");
    assert.equal(A.GALAT_PROFIL, "Lengkapi profil terlebih dahulu.");
    assert.equal(A.GALAT_DITOLAK, "Pendaftaranmu di program ini tidak diterima.");
    assert.equal(A.GALAT_KUOTA, "Kuota pendaftaran sudah penuh.");
    assert.equal(A.GALAT_BELUM_TERDAFTAR, "Kamu belum terdaftar di program ini.");
    assert.equal(A.GALAT_DIPUTUSKAN, "Pendaftaran ini sudah diputuskan panitia. Untuk mundur, buka halaman Data saya.");
    assert.equal(A.galatPeranLain("tentor"), "Kamu sudah mendaftar sebagai tentor di program ini.");
    assert.equal(A.galatProgramLain("Bimbel Contoh"), "Kamu masih terdaftar di program lain: Bimbel Contoh.");
  });
});

describe("galatJendela", () => {
  test("bimbel menyebut peran", () => {
    assert.equal(A.galatJendela("belum", "peserta"), "Pendaftaran peserta belum dibuka.");
    assert.equal(A.galatJendela("tutup", "tentor"), "Pendaftaran tentor sudah ditutup.");
    assert.equal(A.galatJendela("belum", "fasilitator"), "Pendaftaran fasilitator belum dibuka.");
    assert.equal(A.galatJendela("buka", "peserta"), null);
  });

  test("seminar memakai kalimat lama tanpa peran", () => {
    assert.equal(A.galatJendela("belum", null), "Pendaftaran belum dibuka.");
    assert.equal(A.galatJendela("tutup", null), "Pendaftaran sudah ditutup.");
    assert.equal(A.galatJendela("buka", null), null);
  });
});

describe("statusAwal", () => {
  test("diterima hanya untuk peserta dengan seleksi otomatis", () => {
    assert.equal(A.statusAwal("peserta", "otomatis"), "diterima");
    assert.equal(A.statusAwal("peserta", "manual"), "menunggu");
    // Seleksi staf selalu manual: otomatis di sini tidak boleh membuat staf langsung diterima.
    assert.equal(A.statusAwal("tentor", "otomatis"), "menunggu");
    assert.equal(A.statusAwal("fasilitator", "otomatis"), "menunggu");
    assert.equal(A.statusAwal("tentor", "manual"), "menunggu");
  });
});

describe("jumlahDari dan kuota", () => {
  test("jumlahDari hanya menerima bilangan terhingga positif", () => {
    assert.equal(A.jumlahDari(7), 7);
    for (const v of [undefined, null, "3", -1, NaN, Infinity, {}, [], 0]) assert.equal(A.jumlahDari(v), 0, String(v));
  });

  test("kuota bimbel: penuh bila penghitung mencapai kuota", () => {
    assert.equal(A.kuotaPenuhBimbel(5, 4), false);
    assert.equal(A.kuotaPenuhBimbel(5, 5), true);
    assert.equal(A.kuotaPenuhBimbel(5, 6), true);
    assert.equal(A.kuotaPenuhBimbel(300, 0), false);
    assert.equal(A.kuotaPenuhBimbel(1, undefined), false);
  });

  test("kuota bimbel: hilang, nol, negatif, atau bukan angka dianggap penuh (tidak ada tanpa batas)", () => {
    for (const k of [null, 0, -3, NaN, Infinity]) assert.equal(A.kuotaPenuhBimbel(k, 0), true, String(k));
  });

  test("kuota seminar: kosong atau 0 berarti tanpa batas (semantik lama)", () => {
    for (const k of [undefined, null, 0, -1, "5"]) assert.equal(A.kuotaPenuhSeminar(k, 999), false, String(k));
    assert.equal(A.kuotaPenuhSeminar(3, 2), false);
    assert.equal(A.kuotaPenuhSeminar(3, 3), true);
    assert.equal(A.kuotaPenuhSeminar(1, undefined), false);
  });
});

describe("peran dan pendaftar lama", () => {
  test("peranPendaftar: kosong atau tak dikenal dibaca peserta", () => {
    assert.equal(A.peranPendaftar({ peran: "tentor" }), "tentor");
    assert.equal(A.peranPendaftar({ peran: "fasilitator" }), "fasilitator");
    for (const d of [{}, { peran: "" }, { peran: "admin" }, { peran: 3 }, null, undefined]) {
      assert.equal(A.peranPendaftar(d), "peserta", JSON.stringify(d));
    }
  });

  test("galatPendaftarLama: ditolak lengket, satu peran per program, selain itu boleh", () => {
    assert.equal(A.galatPendaftarLama({ status: "ditolak", peran: "peserta" }, "peserta"), A.GALAT_DITOLAK);
    // Ditolak didahulukan atas peran lain.
    assert.equal(A.galatPendaftarLama({ status: "ditolak", peran: "tentor" }, "fasilitator"), A.GALAT_DITOLAK);
    assert.equal(
      A.galatPendaftarLama({ status: "menunggu", peran: "tentor" }, "fasilitator"),
      "Kamu sudah mendaftar sebagai tentor di program ini.",
    );
    assert.equal(
      A.galatPendaftarLama({ status: "diterima" }, "tentor"),
      "Kamu sudah mendaftar sebagai peserta di program ini.",
    );
    assert.equal(A.galatPendaftarLama({ status: "menunggu", peran: "tentor" }, "tentor"), null);
    assert.equal(A.galatPendaftarLama({ status: "diterima" }, "peserta"), null);
  });

  test("idMapelProgram: id string saja, entri rusak dilewati", () => {
    assert.deepEqual(A.idMapelProgram({ mapel: [{ id: "pu" }, { id: "pk", nama: "x" }] }), ["pu", "pk"]);
    assert.deepEqual(A.idMapelProgram({ mapel: [{ id: 1 }, null, "pu", {}, { id: "pm" }] }), ["pm"]);
    for (const p of [{}, { mapel: null }, { mapel: "pu" }, { mapel: {} }]) assert.deepEqual(A.idMapelProgram(p), []);
  });
});

describe("putusanBatal", () => {
  const dasar = { status: "menunggu", peran: "peserta", seleksi: "manual", jendela: "buka" };
  const putus = (lebih) => A.putusanBatal({ ...dasar, ...lebih });

  test("menunggu boleh batal kapan saja, juga di luar periode dan untuk staf", () => {
    for (const jendela of ["belum", "buka", "tutup"]) assert.equal(putus({ jendela }), "boleh", jendela);
    assert.equal(putus({ peran: "tentor", jendela: "tutup" }), "boleh");
    assert.equal(putus({ seleksi: "otomatis", jendela: "tutup" }), "boleh");
  });

  test("diterima otomatis hanya selama periode buka", () => {
    assert.equal(putus({ status: "diterima", seleksi: "otomatis", jendela: "buka" }), "boleh");
    assert.equal(putus({ status: "diterima", seleksi: "otomatis", jendela: "tutup" }), "diputuskan");
    assert.equal(putus({ status: "diterima", seleksi: "otomatis", jendela: "belum" }), "diputuskan");
  });

  test("diterima oleh panitia (seleksi manual) dan staf diterima sudah diputuskan", () => {
    assert.equal(putus({ status: "diterima", seleksi: "manual", jendela: "buka" }), "diputuskan");
    assert.equal(putus({ status: "diterima", peran: "tentor", seleksi: "manual", jendela: "buka" }), "diputuskan");
    // Seleksi staf selalu manual walau dokumen program berseleksi otomatis: konfigPeran sudah memberi manual,
    // tetapi aturan ini juga tidak membolehkan staf diterima batal sendiri.
    assert.equal(putus({ status: "diterima", peran: "fasilitator", seleksi: "otomatis", jendela: "buka" }), "diputuskan");
  });

  test("ditolak dan status asing sudah diputuskan", () => {
    for (const status of ["ditolak", "", undefined, null, "lain"]) assert.equal(putus({ status }), "diputuskan", String(status));
  });
});

describe("siapkanFoto", () => {
  const JPEG = [0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46, 0x00, 0x01];
  const PNG = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d];
  const WEBP = [0x52, 0x49, 0x46, 0x46, 0x24, 0x00, 0x00, 0x00, 0x57, 0x45, 0x42, 0x50];
  const berkas = (awal, n = awal.length) => {
    const b = Buffer.alloc(n);
    Buffer.from(awal).copy(b);
    return b;
  };
  const kirim = (tipe, b) => ({ tipe, base64: b.toString("base64") });

  test("tiga format sah lolos dan tipe hasil deteksi dikembalikan", () => {
    for (const [tipe, awal] of [["image/jpeg", JPEG], ["image/png", PNG], ["image/webp", WEBP]]) {
      const b = berkas(awal, 100);
      const h = A.siapkanFoto(kirim(tipe, b));
      assert.equal(h.galat, null, tipe);
      assert.equal(h.tipe, tipe);
      assert.ok(h.byte.equals(b));
    }
  });

  test("batas ukuran: tepat 1.572.864 byte lolos, lebih satu byte ditolak", () => {
    assert.equal(A.siapkanFoto(kirim("image/jpeg", berkas(JPEG, MAKS))).galat, null);
    const h = A.siapkanFoto(kirim("image/jpeg", berkas(JPEG, MAKS + 1)));
    assert.equal(h.galat, F.GALAT_FOTO);
    assert.equal(h.byte, null);
  });

  test("tipe yang dinyatakan harus cocok dengan isi", () => {
    assert.equal(A.siapkanFoto(kirim("image/jpeg", berkas(PNG))).galat, F.GALAT_FOTO);
    assert.equal(A.siapkanFoto(kirim("image/png", berkas(WEBP))).galat, F.GALAT_FOTO);
    assert.equal(A.siapkanFoto(kirim("image/gif", berkas(JPEG))).galat, F.GALAT_FOTO);
    assert.equal(A.siapkanFoto(kirim("image/svg+xml", berkas(JPEG))).galat, F.GALAT_FOTO);
  });

  test("SVG, GIF, dan HTML bertipe image/png ditolak", () => {
    const svg = Buffer.from('<svg xmlns="http://www.w3.org/2000/svg" width="100" height="100"></svg>');
    const gif = Buffer.concat([Buffer.from("GIF89a"), Buffer.alloc(40)]);
    const html = Buffer.from("<!DOCTYPE html><script>alert(1)</script>");
    for (const b of [svg, gif, html]) assert.equal(A.siapkanFoto(kirim("image/png", b)).galat, F.GALAT_FOTO);
  });

  test("base64 rusak ditolak: karakter ilegal, URL data, kosong, bukan teks, padding salah", () => {
    const sah = berkas(JPEG, 64).toString("base64");
    const buruk = [`data:image/jpeg;base64,${sah}`, `${sah}!`, sah.replace(/=+$/, "") + "=", "", " ", `${sah}\n`, 123, null, undefined, {}];
    for (const base64 of buruk) {
      assert.equal(A.siapkanFoto({ tipe: "image/jpeg", base64 }).galat, F.GALAT_FOTO, JSON.stringify(base64)?.slice(0, 40));
    }
  });
});

// ------------------------------------------------------------------ foto profil

describe("foto profil dan jenjang: pesan galat persis kontrak (A-142, A-164)", () => {
  test("teks tetap", () => {
    assert.equal(A.GALAT_FOTO_AKUN_BELUM, "Foto profil belum ada. Unggah di halaman Profil lebih dulu.");
    assert.equal(A.GALAT_FOTO_SIMPAN, "Foto profil gagal disimpan. Coba lagi.");
    assert.equal(A.GALAT_JENJANG, "Status pendidikan di profilmu tidak diterima untuk pendaftaran ini.");
  });
});

describe("periksaFotoLama", () => {
  const JPEG = [0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46, 0x00, 0x01];
  test("tanda tangan dan ukuran diperiksa ulang; tipe dari isi", () => {
    const b = Buffer.alloc(200);
    Buffer.from(JPEG).copy(b);
    const h = A.periksaFotoLama(b);
    assert.equal(h.galat, null);
    assert.equal(h.tipe, "image/jpeg");
    assert.ok(h.byte.equals(b));
    assert.equal(A.periksaFotoLama(Buffer.from("<html>bukan foto</html>")).galat, F.GALAT_FOTO);
    const besar = Buffer.alloc(MAKS + 1);
    Buffer.from(JPEG).copy(besar);
    assert.equal(A.periksaFotoLama(besar).galat, F.GALAT_FOTO);
  });
});
