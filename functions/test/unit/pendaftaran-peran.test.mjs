// Tes murni periksaPendaftaranPeran (kontrak bagian 4.2 dan 8.1), paritas noHp, dan keselarasan dengan skema dokumen.
// Tanpa emulator. Semua data palsu (@contoh.id).
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { describe, test } from "node:test";
import { fileURLToPath } from "node:url";

const D = await import("../../lib/pendaftaran.js");
const S = await import("../../lib/bimbel/skema.js");

const here = dirname(fileURLToPath(import.meta.url));
const vektor = JSON.parse(readFileSync(join(here, "../fixtures/bimbel/vektor-validasi.json"), "utf8"));

const SEKARANG = new Date("2027-03-01T05:00:00Z");
const VERSI = S.VERSI_KEBIJAKAN;
const MAPEL = ["pu", "ppu", "pbm", "pk", "lbi", "lbe", "pm"];
const ctx = (lebih = {}) => ({ mapelIds: MAPEL, versiKebijakan: VERSI, sekarang: SEKARANG, ...lebih });

const motivasiSah = "Saya ingin belajar bersama dan bertumbuh di program ini. ".repeat(3);

function masukanPeserta(lebih = {}) {
  return {
    nama: "  Siti   Aminah ",
    sekolah: "SMA Contoh 1",
    kelas: "12 IPA",
    kota: "Kota Contoh",
    noHp: "+62 812-3456-7890",
    alamat: "Jalan Contoh Nomor 1, Kota Contoh",
    minat: [{ kampus: "Universitas Contoh", jurusan: "Teknik Contoh" }],
    tanggalLahir: "2005-01-20",
    eligibleSnbp: "tidak",
    motivasi: motivasiSah,
    setuju: { data: true, rekaman: true, kontrak: true, versi: VERSI },
    ...lebih,
  };
}

function masukanAnak(lebih = {}) {
  return masukanPeserta({
    tanggalLahir: "2009-05-17",
    wali: { nama: "Aminah Contoh", noHp: "0812 9876 5432", hubungan: "Ibu" },
    setuju: { data: true, rekaman: true, kontrak: true, versi: VERSI, waliRekaman: true, waliFoto: true },
    ...lebih,
  });
}

function masukanStaf(lebih = {}) {
  return {
    nama: "Budi Contoh",
    noHp: "0812-1111-2222",
    alamat: "Jalan Contoh Nomor 2, Kota Contoh",
    kota: "Kota Contoh",
    kampus: "Universitas Contoh",
    jurusan: "Matematika",
    angkatan: "2023",
    pilihanMapel: ["pk", "pm"],
    pengalaman: "Pernah mengajar privat dua tahun.",
    kesanggupan: true,
    setuju: { data: true, rekaman: true, tampilTim: true, versi: VERSI },
    ...lebih,
  };
}

const galat = (peran, masukan, c = ctx()) => {
  const h = D.periksaPendaftaranPeran(peran, masukan, c);
  assert.equal(h.data, null, `harus gagal: ${JSON.stringify(h.data)?.slice(0, 120)}`);
  assert.equal(typeof h.galat, "string");
  return h.galat;
};
const sah = (peran, masukan, c = ctx()) => {
  const h = D.periksaPendaftaranPeran(peran, masukan, c);
  assert.equal(h.galat, null, `harus lolos: ${h.galat}`);
  return h.data;
};

describe("paritas normalNoHp dengan normalNoHpSkema", () => {
  test("semua vektor noHp memberi hasil sama di kedua fungsi", () => {
    assert.ok(vektor.noHp.length >= 10);
    for (const v of vektor.noHp) {
      assert.equal(D.normalNoHp(v.masukan), v.hasil, `normalNoHp(${JSON.stringify(v.masukan)})`);
      assert.equal(S.normalNoHpSkema(v.masukan), v.hasil, `normalNoHpSkema(${JSON.stringify(v.masukan)})`);
      assert.equal(D.normalNoHp(v.masukan), S.normalNoHpSkema(v.masukan));
    }
  });
});

describe("peran tidak dikenal dan masukan rusak", () => {
  test("peran di luar tiga peran ditolak", () => {
    for (const p of ["admin", "", null, undefined, "Peserta", "constructor"]) {
      assert.equal(galat(p, masukanPeserta()), "Peran tidak dikenal.", String(p));
    }
  });

  test("masukan bukan objek tidak melempar", () => {
    for (const m of [null, undefined, "x", 5, [], true]) {
      for (const peran of ["peserta", "tentor", "fasilitator"]) {
        assert.equal(typeof galat(peran, m), "string");
      }
    }
  });
});

describe("peserta", () => {
  test("data sah dinormalkan dan tanpa setuju.pada", () => {
    const d = sah("peserta", masukanPeserta());
    assert.equal(d.nama, "Siti Aminah");
    assert.equal(d.noHp, "081234567890");
    assert.equal(d.tanggalLahir, "2005-01-20");
    assert.equal(d.eligibleSnbp, "tidak");
    assert.equal(d.nomorSnbp, "");
    assert.equal(d.motivasi, motivasiSah.trim());
    assert.deepEqual(d.setuju, { data: true, rekaman: true, kontrak: true, versi: VERSI });
    assert.equal("pada" in d.setuju, false);
    assert.equal("wali" in d, false);
    assert.equal("tambahan" in d, false);
  });

  test("hanya kunci yang dikenal skema", () => {
    const d = sah("peserta", masukanPeserta({ ekstra: "x", peran: "admin", status: "diterima" }));
    assert.deepEqual(
      Object.keys(d).sort(),
      ["alamat", "eligibleSnbp", "kelas", "kota", "minat", "motivasi", "nama", "noHp", "nomorSnbp", "sekolah", "setuju", "tanggalLahir"],
    );
  });

  test("peserta dewasa tidak membawa wali walau dikirim", () => {
    const d = sah("peserta", masukanPeserta({ wali: { nama: "X", noHp: "081234567890", hubungan: "Ayah" } }));
    assert.equal("wali" in d, false);
    assert.equal("waliRekaman" in d.setuju, false);
  });

  test("setuju.waliRekaman/waliFoto dari peserta dewasa tidak ikut tersimpan", () => {
    const d = sah("peserta", masukanPeserta({ setuju: { data: true, rekaman: true, kontrak: true, versi: VERSI, waliRekaman: true, waliFoto: true } }));
    assert.deepEqual(d.setuju, { data: true, rekaman: true, kontrak: true, versi: VERSI });
  });

  test("nomor SNBP wajib bila eligible ya, dan dibersihkan dari spasi", () => {
    assert.match(galat("peserta", masukanPeserta({ eligibleSnbp: "ya" })), /nomor pendaftaran SNBP/);
    const d = sah("peserta", masukanPeserta({ eligibleSnbp: "ya", nomorSnbp: " 12345 6789 " }));
    assert.equal(d.nomorSnbp, "123456789");
  });

  describe("usia 18 tahun pada tanggal daftar", () => {
    // sekarang = 2027-03-01 (UTC). Lahir 2009-03-02: ulang tahun ke-18 jatuh besok, jadi 17 tahun 364 hari.
    test("17 tahun 364 hari: wajib wali dan persetujuan wali", () => {
      const lahir = "2009-03-02";
      assert.equal(D.usiaPada(lahir, SEKARANG), 17);
      const tanpaWali = masukanPeserta({ tanggalLahir: lahir });
      assert.equal(galat("peserta", tanpaWali), "Persetujuan orang tua atau wali wajib untuk peserta di bawah 18 tahun.");
      const denganSetujuTanpaWali = masukanPeserta({
        tanggalLahir: lahir,
        setuju: { data: true, rekaman: true, kontrak: true, versi: VERSI, waliRekaman: true, waliFoto: true },
      });
      assert.match(galat("peserta", denganSetujuTanpaWali), /orang tua atau wali wajib diisi/);
      const ok = sah("peserta", masukanAnak({ tanggalLahir: lahir }));
      assert.deepEqual(ok.wali, { nama: "Aminah Contoh", noHp: "081298765432", hubungan: "Ibu" });
      assert.deepEqual(ok.setuju, { data: true, rekaman: true, kontrak: true, versi: VERSI, waliRekaman: true, waliFoto: true });
    });

    test("tepat 18 tahun 0 hari: dewasa, tanpa wali", () => {
      const lahir = "2009-03-01";
      assert.equal(D.usiaPada(lahir, SEKARANG), 18);
      const d = sah("peserta", masukanPeserta({ tanggalLahir: lahir }));
      assert.equal("wali" in d, false);
      assert.equal("waliFoto" in d.setuju, false);
    });

    test("batas ikut jam yang disuntik: sehari lebih awal menjadi anak, sehari sesudahnya dewasa", () => {
      const lahir = "2009-03-01";
      const kemarin = ctx({ sekarang: new Date("2027-02-28T05:00:00Z") });
      assert.equal(galat("peserta", masukanPeserta({ tanggalLahir: lahir }), kemarin), "Persetujuan orang tua atau wali wajib untuk peserta di bawah 18 tahun.");
      const besok = ctx({ sekarang: new Date("2027-03-02T05:00:00Z") });
      sah("peserta", masukanPeserta({ tanggalLahir: lahir }), besok);
    });

    test("anak: persetujuan wali kurang satu saja ditolak", () => {
      for (const kunci of ["waliRekaman", "waliFoto"]) {
        const m = masukanAnak();
        m.setuju[kunci] = false;
        assert.equal(galat("peserta", m), "Persetujuan orang tua atau wali wajib untuk peserta di bawah 18 tahun.", kunci);
        delete m.setuju[kunci];
        assert.equal(galat("peserta", m), "Persetujuan orang tua atau wali wajib untuk peserta di bawah 18 tahun.", `hilang ${kunci}`);
        m.setuju[kunci] = "true";
        assert.equal(galat("peserta", m), "Persetujuan orang tua atau wali wajib untuk peserta di bawah 18 tahun.", `teks ${kunci}`);
      }
    });

    test("anak: nama, noHp, dan hubungan wali wajib", () => {
      assert.match(galat("peserta", masukanAnak({ wali: { nama: "", noHp: "081298765432", hubungan: "Ibu" } })), /orang tua atau wali wajib diisi/);
      assert.match(galat("peserta", masukanAnak({ wali: { nama: "Ibu", noHp: "123", hubungan: "Ibu" } })), /Nomor HP orang tua atau wali/);
      assert.match(galat("peserta", masukanAnak({ wali: { nama: "Ibu", noHp: "081298765432", hubungan: "  " } })), /Hubungan/);
      assert.match(galat("peserta", masukanAnak({ wali: { nama: "Ibu", noHp: "081298765432" } })), /Hubungan/);
      assert.match(galat("peserta", masukanAnak({ wali: { nama: "Ibu", noHp: "081298765432", hubungan: "x".repeat(41) } })), /terlalu panjang/);
      assert.equal(sah("peserta", masukanAnak({ wali: { nama: "Ibu", noHp: "081298765432", hubungan: "x".repeat(40) } })).wali.hubungan.length, 40);
    });

    test("tanggal lahir tidak valid atau di luar rentang usia ditolak", () => {
      for (const t of ["2009-02-30", "17-05-2009", "", null, undefined, 20090517, "2020-01-01", "1990-01-01"]) {
        assert.match(galat("peserta", masukanPeserta({ tanggalLahir: t })), /Tanggal lahir/, String(t));
      }
    });
  });

  describe("persetujuan dan versi kebijakan", () => {
    test("versi harus sama persis", () => {
      for (const v of ["2026-11", "2027-01", "2026-12 ", " 2026-12", "2026-1", "", null, undefined, 202612]) {
        const m = masukanPeserta({ setuju: { data: true, rekaman: true, kontrak: true, versi: v } });
        assert.equal(galat("peserta", m), "Setujui kebijakan privasi terbaru lebih dulu.", String(v));
      }
    });

    test("versi mengikuti ctx, bukan konstanta global", () => {
      const c = ctx({ versiKebijakan: "2027-01" });
      assert.equal(galat("peserta", masukanPeserta(), c), "Setujui kebijakan privasi terbaru lebih dulu.");
      const m = masukanPeserta({ setuju: { data: true, rekaman: true, kontrak: true, versi: "2027-01" } });
      assert.equal(sah("peserta", m, c).setuju.versi, "2027-01");
    });

    test("setuju hilang atau bukan objek: pesan versi", () => {
      for (const s of [undefined, null, "ya", [], 1]) {
        assert.equal(galat("peserta", masukanPeserta({ setuju: s })), "Setujui kebijakan privasi terbaru lebih dulu.", String(s));
      }
    });

    test("versi dicek sebelum data lain, termasuk sebelum data yang rusak", () => {
      const m = masukanPeserta({ nama: "", setuju: { data: true, rekaman: true, kontrak: true, versi: "lama" } });
      assert.equal(galat("peserta", m), "Setujui kebijakan privasi terbaru lebih dulu.");
    });

    test("data, rekaman, kontrak masing-masing wajib persis true", () => {
      for (const kunci of ["data", "rekaman", "kontrak"]) {
        for (const nilai of [false, "true", 1, null, undefined]) {
          const s = { data: true, rekaman: true, kontrak: true, versi: VERSI, [kunci]: nilai };
          assert.equal(galat("peserta", masukanPeserta({ setuju: s })), "Semua persetujuan wajib dicentang.", `${kunci}=${String(nilai)}`);
        }
      }
    });
  });

  describe("surat motivasi", () => {
    const huruf = (n) => "m".repeat(n);

    test("99 karakter ditolak, 100 lolos", () => {
      assert.equal(galat("peserta", masukanPeserta({ motivasi: huruf(99) })), "Surat motivasi minimal 100 karakter.");
      assert.equal(sah("peserta", masukanPeserta({ motivasi: huruf(100) })).motivasi.length, 100);
    });

    test("3000 lolos, 3001 ditolak", () => {
      assert.equal(sah("peserta", masukanPeserta({ motivasi: huruf(3000) })).motivasi.length, 3000);
      assert.match(galat("peserta", masukanPeserta({ motivasi: huruf(3001) })), /maksimal 3000/);
    });

    test("CRLF dihitung satu karakter dan disimpan sebagai LF", () => {
      const m = huruf(50) + "\r\n" + huruf(49); // mentah 101, dihitung 100
      assert.equal(m.length, 101);
      const d = sah("peserta", masukanPeserta({ motivasi: m }));
      assert.equal(d.motivasi, huruf(50) + "\n" + huruf(49));
      assert.equal(S.hitungKarakter(d.motivasi), 100);
      assert.equal(galat("peserta", masukanPeserta({ motivasi: huruf(50) + "\r\n" + huruf(48) })), "Surat motivasi minimal 100 karakter.");
    });

    test("tepi dipangkas, spasi di tengah tidak digabung", () => {
      const d = sah("peserta", masukanPeserta({ motivasi: "   " + huruf(40) + " ".repeat(20) + huruf(40) + "  \n" }));
      assert.equal(d.motivasi, huruf(40) + " ".repeat(20) + huruf(40));
      assert.equal(d.motivasi.length, 100);
      assert.equal(galat("peserta", masukanPeserta({ motivasi: "   " + huruf(99) + "   " })), "Surat motivasi minimal 100 karakter.");
    });

    test("emoji dihitung dua (panjang UTF-16)", () => {
      assert.equal(sah("peserta", masukanPeserta({ motivasi: "😀".repeat(50) })).motivasi.length, 100);
      assert.equal(galat("peserta", masukanPeserta({ motivasi: "😀".repeat(49) + "m" })), "Surat motivasi minimal 100 karakter.");
      assert.match(galat("peserta", masukanPeserta({ motivasi: "😀".repeat(1501) })), /maksimal 3000/);
    });

    test("bukan teks atau hilang ditolak dengan pesan minimal", () => {
      for (const v of [undefined, null, 5, {}, ["a"]]) {
        assert.equal(galat("peserta", masukanPeserta({ motivasi: v })), "Surat motivasi minimal 100 karakter.", String(v));
      }
    });
  });

  describe("alamat, kota, dan batas panjang", () => {
    test("alamat 9 ditolak, 10 lolos, 300 lolos, 301 ditolak", () => {
      assert.match(galat("peserta", masukanPeserta({ alamat: "a".repeat(9) })), /Alamat minimal 10/);
      assert.equal(sah("peserta", masukanPeserta({ alamat: "a".repeat(10) })).alamat.length, 10);
      assert.equal(sah("peserta", masukanPeserta({ alamat: "a".repeat(300) })).alamat.length, 300);
      assert.match(galat("peserta", masukanPeserta({ alamat: "a".repeat(301) })), /Alamat terlalu panjang/);
    });

    test("alamat kosong: Alamat wajib diisi", () => {
      assert.equal(galat("peserta", masukanPeserta({ alamat: "   " })), "Alamat wajib diisi.");
    });

    test("kota wajib (skema menolak kota kosong)", () => {
      for (const k of ["", "   ", undefined, null, 5]) assert.equal(galat("peserta", masukanPeserta({ kota: k })), "Kota wajib diisi.", String(k));
    });

    test("bidang yang melebihi batas ditolak, bukan dipotong diam-diam", () => {
      assert.match(galat("peserta", masukanPeserta({ nama: "n".repeat(101) })), /Nama terlalu panjang/);
      assert.match(galat("peserta", masukanPeserta({ sekolah: "s".repeat(151) })), /sekolah terlalu panjang/);
      assert.match(galat("peserta", masukanPeserta({ kelas: "k".repeat(51) })), /Kelas terlalu panjang/);
      assert.match(galat("peserta", masukanPeserta({ kota: "k".repeat(101) })), /Kota terlalu panjang/);
      assert.match(galat("peserta", masukanPeserta({ minat: [{ kampus: "k".repeat(101), jurusan: "j" }] })), /Kampus terlalu panjang/);
      assert.match(galat("peserta", masukanPeserta({ minat: [{ kampus: "k", jurusan: "j".repeat(101) }] })), /Jurusan terlalu panjang/);
      assert.match(galat("peserta", masukanPeserta({ eligibleSnbp: "ya", nomorSnbp: "1".repeat(31) })), /SNBP terlalu panjang/);
      // tepat di batas lolos
      const d = sah("peserta", masukanPeserta({ nama: "n".repeat(100), sekolah: "s".repeat(150), kelas: "k".repeat(50), kota: "k".repeat(100) }));
      assert.equal(d.nama.length, 100);
      assert.equal(d.sekolah.length, 150);
    });

    test("minat: minimal satu, maksimal tiga, tiap butir lengkap", () => {
      assert.match(galat("peserta", masukanPeserta({ minat: [] })), /minimal satu/);
      assert.match(galat("peserta", masukanPeserta({ minat: [{ kampus: "A", jurusan: "" }] })), /jurusan dan kampus/);
      const empat = Array.from({ length: 4 }, (_, i) => ({ kampus: `K${i}`, jurusan: `J${i}` }));
      assert.match(galat("peserta", masukanPeserta({ minat: empat })), /maksimal tiga/);
      assert.equal(sah("peserta", masukanPeserta({ minat: empat.slice(0, 3) })).minat.length, 3);
    });

    test("nomor HP dinormalkan atau ditolak", () => {
      assert.match(galat("peserta", masukanPeserta({ noHp: "12345" })), /Nomor HP/);
      assert.equal(sah("peserta", masukanPeserta({ noHp: "6281234567890" })).noHp, "081234567890");
    });
  });

  describe("jawaban tambahan", () => {
    const pertanyaan = [
      { id: "asal", label: "Tahu program dari mana", wajib: true },
      { id: "catatan", label: "Catatan", wajib: false, maks: 20 },
    ];
    const c = () => ctx({ pertanyaan });

    test("jawaban sah masuk ke tambahan; jawaban opsional kosong dibuang", () => {
      const d = sah("peserta", masukanPeserta({ tambahan: { asal: "  Dari teman  ", catatan: "   " } }), c());
      assert.deepEqual(d.tambahan, { asal: "Dari teman" });
    });

    test("id tak dikenal ditolak, termasuk kunci berbahaya", () => {
      assert.equal(galat("peserta", masukanPeserta({ tambahan: { asal: "x", lain: "y" } }), c()), "Pertanyaan tidak dikenal.");
      const jahat = JSON.parse('{"asal":"x","__proto__":"y"}');
      assert.equal(galat("peserta", masukanPeserta({ tambahan: jahat }), c()), "Pertanyaan tidak dikenal.");
      assert.equal(galat("peserta", masukanPeserta({ tambahan: { constructor: "y" } }), c()), "Pertanyaan tidak dikenal.");
    });

    test("tanpa pertanyaan di program, semua jawaban ditolak", () => {
      assert.equal(galat("peserta", masukanPeserta({ tambahan: { asal: "x" } })), "Pertanyaan tidak dikenal.");
      assert.equal("tambahan" in sah("peserta", masukanPeserta({ tambahan: {} })), false);
    });

    test("pertanyaan wajib harus terisi (kosong, spasi, hilang)", () => {
      for (const t of [{}, { asal: "" }, { asal: "   " }, { asal: null }, undefined, null]) {
        assert.match(galat("peserta", masukanPeserta({ tambahan: t }), c()), /wajib dijawab/, JSON.stringify(t));
      }
    });

    test("panjang jawaban memakai maks pertanyaan, bawaan 300", () => {
      assert.equal(sah("peserta", masukanPeserta({ tambahan: { asal: "a", catatan: "c".repeat(20) } }), c()).tambahan.catatan.length, 20);
      assert.match(galat("peserta", masukanPeserta({ tambahan: { asal: "a", catatan: "c".repeat(21) } }), c()), /terlalu panjang \(maksimal 20/);
      assert.equal(sah("peserta", masukanPeserta({ tambahan: { asal: "a".repeat(300) } }), c()).tambahan.asal.length, 300);
      assert.match(galat("peserta", masukanPeserta({ tambahan: { asal: "a".repeat(301) } }), c()), /terlalu panjang \(maksimal 300/);
    });

    test("tipe jawaban salah ditolak", () => {
      for (const t of [{ asal: 5 }, { asal: ["x"] }, { asal: { a: 1 } }, [], "teks", 5]) {
        assert.equal(galat("peserta", masukanPeserta({ tambahan: t }), c()), "Jawaban tambahan tidak valid.", JSON.stringify(t));
      }
    });

    test("CRLF jawaban menjadi LF", () => {
      const d = sah("peserta", masukanPeserta({ tambahan: { asal: "a\r\nb" } }), c());
      assert.equal(d.tambahan.asal, "a\nb");
    });
  });
});

describe("staf (tentor dan fasilitator)", () => {
  for (const peran of ["tentor", "fasilitator"]) {
    describe(peran, () => {
      test("data sah dinormalkan, tanpa setuju.pada dan tanpa kolom peserta", () => {
        const d = sah(peran, masukanStaf({ nama: "  Budi   Contoh ", kampus: " Universitas  Contoh " }));
        assert.equal(d.nama, "Budi Contoh");
        assert.equal(d.kampus, "Universitas Contoh");
        assert.equal(d.noHp, "081211112222");
        assert.equal(d.angkatan, "2023");
        assert.deepEqual(d.pilihanMapel, ["pk", "pm"]);
        assert.equal(d.pengalaman, "Pernah mengajar privat dua tahun.");
        assert.equal(d.kesanggupan, true);
        assert.deepEqual(d.setuju, { data: true, rekaman: true, tampilTim: true, versi: VERSI });
        assert.equal("pada" in d.setuju, false);
        assert.deepEqual(
          Object.keys(d).sort(),
          ["alamat", "angkatan", "jurusan", "kampus", "kesanggupan", "kota", "nama", "noHp", "pengalaman", "pilihanMapel", "setuju"],
        );
      });

      test("pengalaman opsional: kosong atau hilang tidak disimpan", () => {
        for (const p of [undefined, null, "", "   "]) {
          assert.equal("pengalaman" in sah(peran, masukanStaf({ pengalaman: p })), false, String(p));
        }
      });

      test("pengalaman: batas 1000 dari skema; di atasnya ditolak", () => {
        assert.equal(S.BATAS.pengalamanMaks, 1000);
        assert.equal(sah(peran, masukanStaf({ pengalaman: "p".repeat(1000) })).pengalaman.length, 1000);
        assert.match(galat(peran, masukanStaf({ pengalaman: "p".repeat(1001) })), /Pengalaman terlalu panjang/);
        assert.equal(galat(peran, masukanStaf({ pengalaman: 5 })), "Pengalaman tidak valid.");
      });

      test("pilihan mapel: 1 sampai 3, unik, subset daftar program", () => {
        assert.deepEqual(sah(peran, masukanStaf({ pilihanMapel: ["pu"] })).pilihanMapel, ["pu"]);
        assert.equal(sah(peran, masukanStaf({ pilihanMapel: ["pu", "pk", "pm"] })).pilihanMapel.length, 3);
        for (const p of [[], ["pu", "pk", "pm", "lbi"], undefined, null, "pu", { 0: "pu" }]) {
          assert.equal(galat(peran, masukanStaf({ pilihanMapel: p })), "Pilih 1 sampai 3 mapel.", JSON.stringify(p));
        }
      });

      test("mapel di luar daftar program ditolak (walau bentuknya sah)", () => {
        assert.equal(galat(peran, masukanStaf({ pilihanMapel: ["pu", "fisika"] })), "Mapel tidak tersedia di program ini.");
        assert.equal(galat(peran, masukanStaf({ pilihanMapel: ["pu"] }), ctx({ mapelIds: ["pk", "pm"] })), "Mapel tidak tersedia di program ini.");
        assert.deepEqual(sah(peran, masukanStaf({ pilihanMapel: ["fisika"] }), ctx({ mapelIds: ["fisika"] })).pilihanMapel, ["fisika"]);
      });

      test("mapel tidak sah bentuknya atau bukan teks ditolak", () => {
        for (const x of ["PU", "p_u", "", "pu ", 5, null, {}, ["pu"], "__proto__", "constructor"]) {
          assert.equal(galat(peran, masukanStaf({ pilihanMapel: [x] }), ctx({ mapelIds: [...MAPEL, "__proto__"] })), "Mapel tidak tersedia di program ini.", JSON.stringify(x));
        }
      });

      test("mapel duplikat ditolak", () => {
        assert.equal(galat(peran, masukanStaf({ pilihanMapel: ["pu", "pu"] })), "Daftar memuat duplikat.");
        assert.equal(galat(peran, masukanStaf({ pilihanMapel: ["pk", "pm", "pk"] })), "Daftar memuat duplikat.");
      });

      test("angkatan: empat digit dan masuk akal terhadap jam yang disuntik", () => {
        for (const a of ["2000", "2023", "2027", 2023]) assert.equal(sah(peran, masukanStaf({ angkatan: a })).angkatan, String(a));
        for (const a of ["1999", "2028", "202", "20233", "abcd", "", " 2o23", "2023.0", null, undefined, 2023.5, 99999, {}]) {
          assert.match(galat(peran, masukanStaf({ angkatan: a })), /Angkatan tidak valid/, String(a));
        }
        sah(peran, masukanStaf({ angkatan: "2028" }), ctx({ sekarang: new Date("2028-06-01T00:00:00Z") }));
      });

      test("alamat 9 ditolak, 10 lolos, 301 ditolak; kota, kampus, jurusan wajib", () => {
        assert.match(galat(peran, masukanStaf({ alamat: "a".repeat(9) })), /Alamat minimal 10/);
        assert.equal(sah(peran, masukanStaf({ alamat: "a".repeat(10) })).alamat.length, 10);
        assert.match(galat(peran, masukanStaf({ alamat: "a".repeat(301) })), /Alamat terlalu panjang/);
        assert.equal(galat(peran, masukanStaf({ alamat: "" })), "Alamat wajib diisi.");
        assert.equal(galat(peran, masukanStaf({ kota: " " })), "Kota wajib diisi.");
        assert.equal(galat(peran, masukanStaf({ kampus: "" })), "Kampus wajib diisi.");
        assert.equal(galat(peran, masukanStaf({ jurusan: undefined })), "Jurusan wajib diisi.");
        assert.equal(galat(peran, masukanStaf({ nama: "" })), "Nama wajib diisi.");
        assert.match(galat(peran, masukanStaf({ nama: "n".repeat(101) })), /Nama terlalu panjang/);
        assert.match(galat(peran, masukanStaf({ kampus: "k".repeat(101) })), /Kampus terlalu panjang/);
        assert.match(galat(peran, masukanStaf({ noHp: "123" })), /Nomor HP/);
      });

      test("kesanggupan wajib persis true", () => {
        for (const v of [false, "true", 1, null, undefined]) {
          assert.match(galat(peran, masukanStaf({ kesanggupan: v })), /Kesanggupan/, String(v));
        }
      });

      test("versi kebijakan harus sama persis dan dicek lebih dulu", () => {
        for (const v of ["2026-11", "", null, undefined, "2026-12 "]) {
          const s = { data: true, rekaman: true, tampilTim: true, versi: v };
          assert.equal(galat(peran, masukanStaf({ setuju: s })), "Setujui kebijakan privasi terbaru lebih dulu.", String(v));
        }
        const s = { data: true, rekaman: true, tampilTim: true, versi: "lama" };
        assert.equal(galat(peran, masukanStaf({ nama: "", setuju: s })), "Setujui kebijakan privasi terbaru lebih dulu.");
      });

      test("persetujuan data dan rekaman wajib true; tampilTim harus boolean (false boleh)", () => {
        for (const kunci of ["data", "rekaman"]) {
          for (const nilai of [false, "true", null, undefined]) {
            const s = { data: true, rekaman: true, tampilTim: true, versi: VERSI, [kunci]: nilai };
            assert.equal(galat(peran, masukanStaf({ setuju: s })), "Semua persetujuan wajib dicentang.", `${kunci}=${String(nilai)}`);
          }
        }
        for (const nilai of ["true", 1, null, undefined]) {
          const s = { data: true, rekaman: true, tampilTim: nilai, versi: VERSI };
          assert.equal(galat(peran, masukanStaf({ setuju: s })), "Semua persetujuan wajib dicentang.", String(nilai));
        }
        const tanpaTim = sah(peran, masukanStaf({ setuju: { data: true, rekaman: true, tampilTim: false, versi: VERSI } }));
        assert.equal(tanpaTim.setuju.tampilTim, false);
      });

      test("jawaban tambahan divalidasi terhadap pertanyaan peran", () => {
        const pertanyaan = [{ id: "pengalaman", label: "Pengalaman mengajar", wajib: true, maks: 50 }];
        const c = ctx({ pertanyaan });
        assert.match(galat(peran, masukanStaf(), c), /wajib dijawab/);
        assert.deepEqual(sah(peran, masukanStaf({ tambahan: { pengalaman: " dua tahun " } }), c).tambahan, { pengalaman: "dua tahun" });
        assert.equal(galat(peran, masukanStaf({ tambahan: { pengalaman: "x", asing: "y" } }), c), "Pertanyaan tidak dikenal.");
        assert.match(galat(peran, masukanStaf({ tambahan: { pengalaman: "x".repeat(51) } }), c), /terlalu panjang \(maksimal 50/);
        assert.equal(galat(peran, masukanStaf({ tambahan: { asing: "y" } })), "Pertanyaan tidak dikenal.");
      });

      test("kolom khusus peserta tidak ikut tersimpan", () => {
        const d = sah(peran, masukanStaf({ motivasi: motivasiSah, tanggalLahir: "2005-01-20", wali: { nama: "x" }, sekolah: "SMA" }));
        for (const k of ["motivasi", "tanggalLahir", "wali", "sekolah", "minat"]) assert.equal(k in d, false, k);
      });
    });
  }
});

describe("keselarasan dengan skema dokumen pendaftar", () => {
  const WAKTU = Date.parse("2027-03-01T01:00:00Z");
  const stempel = { toMillis: () => WAKTU };

  /** Bungkus keluaran data menjadi dokumen pendaftar lengkap seperti yang ditulis server. */
  function bungkus(uid, peran, data) {
    return {
      uid,
      email: `${uid}@contoh.id`,
      programId: "prog-uji-2027",
      jenis: "bimbel",
      peran,
      data: { ...data, setuju: { ...data.setuju, pada: stempel } },
      status: "menunggu",
      fotoPath: `foto/prog-uji-2027/${uid}/formal`,
      dibuat: stempel,
      diperbarui: stempel,
    };
  }

  const kasus = [
    ["peserta dewasa", "peserta", () => masukanPeserta()],
    ["peserta di bawah 18 dengan wali", "peserta", () => masukanAnak()],
    ["peserta dengan tambahan dan nomor SNBP", "peserta", () => masukanPeserta({ eligibleSnbp: "ya", nomorSnbp: "SNBP-12345", tambahan: { asal: "Dari teman" } })],
    ["tentor", "tentor", () => masukanStaf()],
    ["fasilitator", "fasilitator", () => masukanStaf({ pilihanMapel: ["pu"], pengalaman: undefined })],
    ["staf dengan tambahan", "tentor", () => masukanStaf({ tambahan: { asal: "Dari teman" } })],
  ];

  for (const [nama, peran, buat] of kasus) {
    test(`${nama}: periksaBentukDokumen('pendaftar') tanpa galat`, () => {
      const c = ctx({ pertanyaan: [{ id: "asal", label: "Asal", wajib: false }] });
      const data = sah(peran, buat(), c);
      const uid = `uid-${peran}-1`;
      assert.deepEqual(S.periksaBentukDokumen("pendaftar", bungkus(uid, peran, data), uid), []);
    });
  }

  test("peserta tanpa wali tetap lolos skema dengan peran kosong (dibaca peserta)", () => {
    const data = sah("peserta", masukanPeserta());
    const dok = bungkus("uid-peserta-9", "", data);
    assert.deepEqual(S.periksaBentukDokumen("pendaftar", dok, "uid-peserta-9"), []);
  });

  test("buktiPath (A-125): bimbel dan seminar; jalur harus dihitung server untuk pendaftar itu", () => {
    const data = sah("peserta", masukanPeserta());
    const uid = "uid-peserta-1";
    const buktiPath = { instagram: `foto/prog-uji-2027/${uid}/bukti-instagram`, youtube: `foto/prog-uji-2027/${uid}/bukti-youtube` };
    assert.deepEqual(S.periksaBentukDokumen("pendaftar", { ...bungkus(uid, "peserta", data), buktiPath }, uid), []);
    assert.deepEqual(S.periksaBentukDokumen("pendaftar", { ...bungkus(uid, "peserta", data), buktiPath: { youtube: buktiPath.youtube } }, uid), []);
    const salah = [
      { instagram: `foto/prog-lain/${uid}/bukti-instagram` },
      { instagram: `foto/prog-uji-2027/uid-lain/bukti-instagram` },
      { youtube: `foto/prog-uji-2027/${uid}/bukti-instagram` },
      { instagram: `foto/prog-uji-2027/${uid}/formal` },
      { tiktok: `foto/prog-uji-2027/${uid}/bukti-tiktok` },
      "foto/prog-uji-2027",
    ];
    for (const b of salah) {
      assert.ok(S.periksaBentukDokumen("pendaftar", { ...bungkus(uid, "peserta", data), buktiPath: b }, uid).length > 0, JSON.stringify(b));
    }
    const seminar = {
      uid,
      email: `${uid}@contoh.id`,
      programId: "seminar-1",
      jenis: "seminar",
      data: { nama: "Siti", sekolah: "SMA 1", kelas: "12", kota: "Bandung", noHp: "081234567890", alamat: "Jl. Mawar 1", minat: [{ kampus: "UI", jurusan: "Hukum" }] },
      status: "diterima",
      kelas: null,
      dibuat: { toMillis: () => 0 },
      diperbarui: { toMillis: () => 0 },
    };
    assert.deepEqual(S.periksaBentukDokumen("pendaftar", { ...seminar, buktiPath: { instagram: `foto/seminar-1/${uid}/bukti-instagram` } }, uid), []);
    assert.ok(
      S.periksaBentukDokumen("pendaftar", { ...seminar, fotoPath: `foto/seminar-1/${uid}/formal` }, uid).length > 0,
      "seminar tetap tanpa foto formal",
    );
  });

  test("pemeriksa skema memang menolak bila keluaran dirusak (pelindung dari tes yang selalu lolos)", () => {
    const data = sah("peserta", masukanPeserta());
    const dok = bungkus("uid-peserta-1", "peserta", { ...data, ekstra: 1 });
    assert.ok(S.periksaBentukDokumen("pendaftar", dok, "uid-peserta-1").length > 0);
    const pendek = bungkus("uid-peserta-1", "peserta", { ...data, motivasi: "pendek" });
    assert.ok(S.periksaBentukDokumen("pendaftar", pendek, "uid-peserta-1").length > 0);
  });
});
