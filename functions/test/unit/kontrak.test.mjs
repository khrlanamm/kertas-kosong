// Tes paritas kontrak program bimbel (docs/program-bimbel.md, versi 1.1). Tanpa emulator.
//
// Memeriksa: (a) kontrak.dart sama dengan hasil generator, (b) fixture dokumen dan callable, (c) vektor tautan,
// (d) kode Dart bimbel tidak memakai literal nama dan tidak membuat query di luar registri, (e) indeks Firestore,
// (f) tidak ada nama koleksi lama, (g) registri penghapusan terpetakan ke inventaris data.
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { existsSync, readdirSync, readFileSync, statSync } from "node:fs";
import { dirname, join, relative, resolve } from "node:path";
import { describe, test } from "node:test";
import { fileURLToPath } from "node:url";

const S = await import("../../lib/bimbel/skema.js");

const here = dirname(fileURLToPath(import.meta.url));
const folderFunctions = resolve(here, "../..");
const akar = resolve(folderFunctions, "..");
const folderFixture = join(folderFunctions, "test/fixtures/bimbel");
const folderPortal = join(akar, "apps/portal/lib");

// ------------------------------------------------------------------ pembantu umum

function bacaJson(berkas) {
  return JSON.parse(readFileSync(berkas, "utf8"));
}

/** Ganti `{"_t": "ISO"}` dengan objek ber-`toMillis` (bentuk Timestamp tanpa Firebase). */
function hidrasi(x) {
  if (Array.isArray(x)) return x.map(hidrasi);
  if (x && typeof x === "object") {
    const kunci = Object.keys(x);
    if (kunci.length === 1 && kunci[0] === "_t") {
      const ms = Date.parse(x._t);
      assert.ok(Number.isFinite(ms), `timestamp fixture tidak sah: ${x._t}`);
      return { toMillis: () => ms };
    }
    return Object.fromEntries(kunci.map((k) => [k, hidrasi(x[k])]));
  }
  return x;
}

function berkasRekursif(folder, filter) {
  if (!existsSync(folder)) return [];
  const hasil = [];
  for (const nama of readdirSync(folder)) {
    const jalur = join(folder, nama);
    const st = statSync(jalur);
    if (st.isDirectory()) {
      if (nama === "node_modules" || nama.startsWith(".")) continue;
      hasil.push(...berkasRekursif(jalur, filter));
    } else if (filter(jalur)) hasil.push(jalur);
  }
  return hasil;
}

const daftarFixtureDokumen = () =>
  existsSync(folderFixture)
    ? readdirSync(folderFixture)
        .filter((n) => n.endsWith(".json") && !n.startsWith("vektor-") && n !== "callable.json")
        .sort()
    : [];

// ------------------------------------------------------------------ angka kontrak (bagian 3)

describe("angka dan nama kontrak sama dengan docs/program-bimbel.md", () => {
  test("versi dan kebijakan", () => {
    assert.equal(S.VERSI_KONTRAK, "1.2");
    assert.equal(S.VERSI_KEBIJAKAN, "2026-12-08");
  });

  test("batas bagian 3", () => {
    const B = S.BATAS;
    assert.equal(B.kuotaMin, 1);
    assert.equal(B.kuotaMaks, 300);
    assert.equal(B.faseMin, 1);
    assert.equal(B.faseMaks, 12);
    assert.equal(B.judulProgramMin, 1);
    assert.equal(B.judulProgramMaks, 120);
    assert.equal(B.deskripsiMaks, 5000);
    assert.equal(B.panduanMaks, 5000);
    assert.equal(B.pendaftaranPertanyaanMaks, 15);
    assert.equal(B.pendaftaranBerkasMaks, 5);
    assert.equal(B.pendaftaranKeteranganMaks, 2000);
    assert.equal(B.pendaftaranOpsiMaks, 20);
    assert.equal(B.pendaftaranTeksMaks, 3000);
    assert.equal(B.pendaftaranBerkasTotalByte, 8 * 1024 * 1024);
    assert.equal(B.berakhirMinHari, 7);
    assert.equal(B.bukaAbsenSebelumMenit, 60);
    assert.equal(B.bukaAbsenSesudahMenit, 180);
    assert.equal(B.durasiPertemuanMinMenit, 15);
    assert.equal(B.durasiPertemuanMaksMenit, 360);
    assert.equal(B.kodeGagalBeruntunKunci, 5);
    assert.equal(B.kodeKunciMenit, 5);
    assert.equal(B.kodeJumlahKunciMenetap, 3);
    assert.equal(B.kodeTebakanMaks, 15);
    assert.equal(B.alamatMin, 5);
    assert.equal(B.alamatMaks, 300);
    assert.equal(B.abstrakMin, 100);
    assert.equal(B.abstrakMaks, 1500);
    assert.equal(B.koreksiDeltaMaks, 1000);
    assert.equal(B.kampanyeJudulMin, 3);
    assert.equal(B.kampanyeJudulMaks, 100);
    assert.equal(B.kampanyeKeteranganMaks, 500);
    assert.equal(B.hadiahPoinMaks, 1000);
    assert.equal(B.hadiahCatatanMaks, 100);
    assert.equal(B.hadiahDaftarMaks, 100);
    assert.equal(B.geserAlasanMin, 5);
    assert.equal(B.geserAlasanMaks, 200);
    assert.equal(B.riwayatJadwalMaks, 20);
    assert.equal(B.tautanMaks, 500);
    assert.equal(B.catatanPertemuanMaks, 1000);
    assert.equal(B.judulPertemuanMaks, 120);
    assert.equal(B.materiPerPertemuanMaks, 20);
    assert.equal(B.materiJudulMaks, 120);
    assert.equal(B.materiTeksMaks, 5000);
    assert.equal(B.materiUrlMaks, 500);
    assert.equal(B.materiNamaMaks, 200);
    assert.equal(B.materiTipeMaks, 100);
    assert.equal(B.materiUkuranMaksByte, 20 * 1024 * 1024);
    assert.equal(B.fotoMaksByte, 1.5 * 1024 * 1024);
    assert.equal(B.catatanAdminMaks, 500);
    assert.equal(B.catatanInternalMaks, 2000);
    assert.equal(B.limitDaftar300, 300);
    assert.equal(B.limitDaftar100, 100);
    assert.equal(B.putuskanMaks, 300);
    assert.equal(B.pendaftarAktifMaks, 3000);
    assert.equal(B.aturJadwalMaks, 100);
    assert.equal(B.mapelNamaMaks, 100);
    assert.equal(B.mapelSingkatanMaks, 12);
    assert.equal(B.faseNamaMaks, 60);
    assert.equal(B.kelasMaks, 4);
    assert.equal(B.mapelMaks, 10);
    assert.equal(B.pertemuanProgramMaks, 100);
    assert.equal(B.slotProgramMaks, 40);
    assert.equal(B.aturSlotMin, 1);
    assert.equal(B.aturSlotMaks, 40);
    assert.equal(B.bonusDaftarMaks, 100);
    assert.equal(B.cariPesertaKueriMin, 2);
    assert.equal(B.cariPesertaHasilMaks, 20);
    assert.equal(B.hitungUlangHalaman, 40);
    assert.equal(B.salinKeTryoutMaks, 100);
    assert.equal(B.usiaDewasa, 18);
    assert.equal(B.usiaPesertaMin, 12);
    assert.equal(B.usiaPesertaMaks, 80);
    assert.equal(B.angkatanMin, 1980);
    assert.equal(B.provinsiMaks, 100);
    assert.equal(B.negaraMaks, 100);
    assert.equal(B.kampusMaks, 150);
    assert.equal(B.fakultasMaks, 150);
    assert.equal(B.prodiMaks, 150);
    assert.equal(B.minatTeksMaks, 100);
    assert.equal(B.absenSeminarMenit, 240);
    // Kabar dan formulir (A-130)
    assert.equal(B.kabarJudulMin, 3);
    assert.equal(B.kabarJudulMaks, 120);
    assert.equal(B.kabarIsiMaks, 5000);
    assert.equal(B.kabarPertanyaanMaks, 20);
    assert.equal(B.kabarLabelMaks, 200);
    assert.equal(B.kabarKeteranganMaks, 300);
    assert.equal(B.kabarOpsiMin, 2);
    assert.equal(B.kabarOpsiMaks, 10);
    assert.equal(B.kabarOpsiLabelMaks, 100);
    assert.equal(B.kabarTeksMaks, 2000);
    assert.equal(B.kabarTeksBawaan, 300);
    assert.equal(B.kabarBerkasMaks, 2);
    assert.equal(B.jawabanBerkasMaksByte, 2 * 1024 * 1024);
    assert.equal(B.jawabanBerkasNamaMaks, 200);
    assert.equal(B.bacaanDikonfirmasiMaks, 200);
    assert.equal(B.limitKabar, 100);
    assert.equal(B.limitKabarAdmin, 200);
    assert.equal(B.limitJawabanSaya, 100);
    assert.equal(B.limitJawabanKabar, 900);
    assert.deepEqual([...S.TIPE_BERKAS_JAWABAN], ["application/pdf", "image/jpeg", "image/png", "image/webp"]);
  });

  test("poin bawaan dan rentang", () => {
    assert.deepEqual({ ...S.POIN_BAWAAN }, { hadir: 10, lintasKelas: 0, bonusMaks: 5, kodeDetik: 60, absenMenit: 120, abstrak: 5, abstrakHari: 14 });
    assert.deepEqual(JSON.parse(JSON.stringify(S.POIN_RENTANG)), {
      hadir: [0, 100],
      lintasKelas: [0, 100],
      bonusMaks: [0, 50],
      kodeDetik: [20, 300],
      absenMenit: [15, 480],
      abstrak: [0, 100],
      abstrakHari: [1, 60],
    });
    for (const [k, nilai] of Object.entries(S.POIN_BAWAAN)) {
      const [min, maks] = S.POIN_RENTANG[k];
      assert.ok(nilai >= min && nilai <= maks, `bawaan ${k} di luar rentang`);
    }
  });

  test("retensi", () => {
    assert.equal(S.RETENSI.rekamanBulan, 12);
    assert.equal(S.RETENSI.dataPesertaBulan, 24);
  });

  test("mapel bawaan sama dengan template.dart (id, nama, singkatan)", () => {
    const dart = readFileSync(join(folderPortal, "util/template.dart"), "utf8");
    const dariDart = [...dart.matchAll(/Subtes\(id: '(\w+)', nama: '([^']+)', singkatan: '(\w+)'/g)].map((m) => ({ id: m[1], nama: m[2], singkatan: m[3] }));
    assert.equal(dariDart.length, 7);
    assert.deepEqual(S.MAPEL_BAWAAN.map((m) => ({ ...m })), dariDart);
    assert.deepEqual(S.MAPEL_BAWAAN.map((m) => m.id), ["pu", "ppu", "pbm", "pk", "lbi", "lbe", "pm"]);
  });

  test("host tautan", () => {
    assert.deepEqual([...S.HOST_MEET.tepat], ["meet.google.com", "zoom.us"]);
    assert.deepEqual([...S.HOST_MEET.akhiran], [".zoom.us"]);
    assert.deepEqual([...S.HOST_REKAMAN.tepat], ["drive.google.com", "youtube.com", "www.youtube.com", "youtu.be"]);
    assert.equal(S.HOST_REKAMAN.zoomHost, "zoom.us");
    assert.equal(S.HOST_REKAMAN.zoomAkhiran, ".zoom.us");
    assert.equal(S.HOST_REKAMAN.zoomAwalanJalur, "/rec/");
  });

  test("callable dan aksi bagian 8", () => {
    const baru = ["kelolaProgram", "hapusProgram", "kelolaPendaftar", "kelolaPresensi", "hitungUlangSkor", "kodeAbsen", "absen", "kelolaAbstrak", "kelolaBankSoal", "ambilFoto", "keluarProgram", "waktuServer", "kelolaKabar"];
    for (const n of baru) assert.equal(S.CALLABLE[n], n);
    for (const n of ["daftarProgram", "batalDaftarProgram", "hapusPendaftarProgram", "hapusAkunSaya"]) assert.equal(S.CALLABLE[n], n);
    assert.equal(S.FUNGSI_TERJADWAL.retensi, "retensi");
    assert.deepEqual([...S.AKSI.kelolaProgram], ["simpan", "salin", "pratinjauHapus", "buatPertemuan", "aturJadwal", "kesiapan", "isiDataUji", "turunkanRekaman"]);
    assert.deepEqual([...S.AKSI.kelolaPendaftar], ["putuskan", "bagiKelas", "hapus", "aturSlot"]);
    assert.deepEqual([...S.AKSI.kelolaPresensi], [
      "buka",
      "tutup",
      "bonus",
      "manual",
      "hapusHadir",
      "cariPeserta",
      "koreksi",
      "resetCoba",
      "bukaSeminar",
      "tutupSeminar",
      "hadirSeminar",
      "hapusHadirSeminar",
      "kampanyeSimpan",
      "hadiahAtur",
      "kampanyeBatal",
      "geserJadwal",
    ]);
    assert.deepEqual([...S.AKSI.kelolaAbstrak], ["kirim", "tinjau"]);
    assert.deepEqual([...S.AKSI.kelolaBankSoal], ["salinKeTryout"]);
    assert.deepEqual([...S.AKSI.kelolaKabar], [
      "simpan",
      "terbit",
      "tarik",
      "hapus",
      "hasil",
      "ambilBerkasJawaban",
      "penerimaanSimpan",
      "jawab",
      "ambilBerkas",
      "sertifikatCalon",
      "sertifikatSiapkan",
      "sertifikatUbah",
      "sertifikatTautan",
      "sertifikatCabut",
      "sertifikatDaftar",
      "sertifikatTambahan",
      "sertifikatSambung",
      "sertifikatHapus",
      "sertifikatBuka",
    ]);
    assert.deepEqual([...S.AKSI.ambilFoto], ["akun", "akunSimpan", "jawaban", "akunAdmin", "laporGagal"]);
    assert.deepEqual([...S.AKSI_OPSIONAL], ["ambilFoto"], "hanya ambilFoto yang menerima panggilan tanpa aksi (A-141)");
    assert.deepEqual({ ...S.KONFIGURASI_FUNGSI.kelolaKabar }, { timeoutSeconds: 120, memori: "512MiB", cpu: 1, concurrency: 20, maxInstances: 10, minInstances: 0 });
    for (const n of Object.keys(S.AKSI)) assert.ok(S.CALLABLE[n], `aksi untuk callable tak dikenal: ${n}`);
    for (const n of Object.keys(S.KONFIGURASI_FUNGSI)) assert.ok(S.CALLABLE[n] || S.FUNGSI_TERJADWAL[n], `konfigurasi untuk fungsi tak dikenal: ${n}`);
  });

  test("koleksi dan registri anak program", () => {
    assert.equal(S.KOLEKSI.bankSoal, "bank_soal");
    assert.equal(S.KOLEKSI.keanggotaan, "keanggotaan");
    for (const anak of [...S.KOLEKSI_ANAK_PROGRAM, ...S.KOLEKSI_ANAK_PERTEMUAN]) {
      assert.ok(Object.values(S.KOLEKSI).includes(anak), `anak ${anak} tidak ada di KOLEKSI`);
    }
    assert.equal(S.DOKUMEN_KUNCI, "kunci");
    assert.deepEqual([...S.KOLEKSI_LAMA], ["rekaman", "kehadiran", "jadwal_tryout", "tautan_penting", "tryout"]);
  });

  test("absen seminar: label kode, cermin program, dan rahasia bukan anak program", () => {
    assert.equal(S.LABEL_KODE_SEMINAR, "acara");
    // Label seminar tidak boleh berbentuk id pertemuan (kode seminar tidak bisa bertabrakan dengan kode pertemuan).
    assert.equal(S.uraiIdPertemuan(S.LABEL_KODE_SEMINAR), null);
    assert.deepEqual([...S.KOLOM_CERMIN_ABSEN_SEMINAR], ["absenDibuka", "absenSampai", "bukaKe"]);
    for (const k of S.KOLOM_CERMIN_ABSEN_SEMINAR) assert.ok(!S.KUNCI_PERUBAHAN_PROGRAM.includes(k), `${k} tidak boleh dikirim lewat simpan`);
    // `rahasia` program seminar dihapus oleh hapusPohon (rekursif), bukan lewat daftar anak program (dibandingkan dengan
    // scripts/periksa-produksi.mjs di dokumen.test.mjs).
    assert.ok(!S.KOLEKSI_ANAK_PROGRAM.includes("rahasia"));
  });

  test("enum bagian 4 dan 5", () => {
    assert.deepEqual([...S.ENUM.peran], ["peserta", "tentor", "fasilitator"]);
    assert.deepEqual([...S.ENUM.statusProgram], ["draf", "terbit", "selesai", "dihapus"]);
    assert.deepEqual([...S.ENUM.statusPendaftar], ["menunggu", "diterima", "ditolak"]);
    assert.deepEqual([...S.ENUM.statusKeanggotaan], ["menunggu", "diterima"]);
    assert.deepEqual([...S.ENUM.statusAbstrak], ["diajukan", "diterima", "ditolak"]);
    assert.deepEqual([...S.ENUM.statusBank], ["draf", "diajukan", "perlu_revisi", "disetujui"]);
    assert.deepEqual([...S.ENUM.tampilNama], ["singkat", "lengkap"]);
    assert.deepEqual([...S.ENUM.alasanAbsen], ["programTidakAktif", "bukanAnggota", "bukanPeserta", "belumDapatKelas", "absenTutup", "terlaluBanyak", "terkunci", "kodeTidakValid", "abstrakDiterima", "belumDaftar", "belumDiterima"]);
    assert.deepEqual([...S.ENUM.caraHadir], ["qr", "kode", "manual"]);
    assert.deepEqual([...S.ENUM.olehPeran], ["admin", "fasilitator"]);
    assert.deepEqual([...S.ENUM.statusKabar], ["draf", "terbit", "ditarik"]);
    assert.deepEqual([...S.ENUM.jenisKabar], ["info", "formulir"]);
    assert.deepEqual([...S.ENUM.jenisPertanyaanKabar], ["pilihan", "teks", "berkas"]);
    assert.deepEqual([...S.ENUM.sumberKabar], ["admin", "jadwal", "penerimaan"]);
    assert.deepEqual([...S.ENUM.statusSertifikat], ["aktif", "dicabut"]);
    assert.deepEqual([...S.ENUM.alasanSertifikat], ["dicabut", "belumTerbuka", "belumAdaBerkas", "survei"]);
    assert.deepEqual([...S.ENUM.alasanLewatSertifikat], ["bukanAnggota", "belumHadir", "sudahAda", "nomorDipakai", "tidakAda", "dicabut"]);
    for (const [grup, daftar] of Object.entries(S.ENUM)) assert.equal(new Set(daftar).size, daftar.length, `${grup} memuat nilai ganda`);
  });

  test("pola id", () => {
    assert.ok(S.idKelasValid("A") && S.idKelasValid("Kelas10") && S.idKelasValid("ABCDEFGHIJ"));
    for (const x of ["", "A_B", "ABCDEFGHIJK", "a-b", "kelas 1", "../", 1, null]) assert.equal(S.idKelasValid(x), false, String(x));
    assert.ok(S.idMapelValid("pu") && S.idMapelValid("abcdefghijkl") && S.idMapelValid("p1"));
    for (const x of ["", "PU", "p_u", "abcdefghijklm", "p-u", undefined]) assert.equal(S.idMapelValid(x), false, String(x));
    assert.ok(S.idDokumenAman("abc") && S.idDokumenAman("A_pu_1_uid-1") && S.idDokumenAman("a".repeat(128)));
    for (const x of ["", ".", "..", "__x__", "_a", "-a", "a/b", "a b", "a.b", "a".repeat(129), "../x", 5]) assert.equal(S.idDokumenAman(x), false, String(x));
  });

  test("id slot dan pertemuan", () => {
    assert.equal(S.idSlot("A", "pu"), "A_pu");
    assert.equal(S.idPertemuan("A", "pu", 1), "A_pu_1");
    assert.deepEqual(S.uraiIdPertemuan("A_pu_1"), { kelas: "A", mapel: "pu", fase: 1 });
    assert.deepEqual(S.uraiIdPertemuan("B10_lbe_12"), { kelas: "B10", mapel: "lbe", fase: 12 });
    for (const x of ["A_pu", "A_pu_0", "A_pu_13", "A_pu_01", "A_PU_1", "A_pu_1_2", "_pu_1", "A__1", "A_pu_x", "A_pu_1 ", 7, null]) {
      assert.equal(S.uraiIdPertemuan(x), null, String(x));
    }
    assert.ok(S.idMateriValid("A_pu_1", "A_pu_1_1") && S.idMateriValid("A_pu_1", "A_pu_1_20"));
    for (const x of ["A_pu_1_0", "A_pu_1_21", "A_pu_1_01", "A_pu_1_", "A_pu_1_a", "A_pu_2_1", "A_pu_1_1_1"]) assert.equal(S.idMateriValid("A_pu_1", x), false, x);
    assert.equal(S.idMateriValid("A_pu", "A_pu_1"), false);
  });
});

// ------------------------------------------------------------------ (a) kontrak.dart

describe("(a) kontrak.dart", () => {
  test("sama dengan hasil generator (buat-kontrak-dart.mjs --cek)", () => {
    const hasil = spawnSync(process.execPath, [join(folderFunctions, "scripts/buat-kontrak-dart.mjs"), "--cek"], { encoding: "utf8" });
    assert.equal(hasil.status, 0, `kontrak.dart berbeda dari hasil generator:\n${hasil.stdout}${hasil.stderr}`);
  });

  test("memuat nama inti dan angka kunci dari skema", () => {
    const dart = readFileSync(join(folderPortal, "data/bimbel/kontrak.dart"), "utf8");
    assert.match(dart, /BERKAS HASIL GENERASI/);
    assert.match(dart, /static const String koleksiBankSoal = r'bank_soal';/);
    assert.match(dart, /static const String callableKelolaProgram = r'kelolaProgram';/);
    assert.match(dart, /static const int batasKuotaMaks = 300;/);
    assert.match(dart, /static const String versiKebijakan = r'2026-12-08';/);
    assert.match(dart, /static const List<KueriKlien> daftarKueriKlien/);
    assert.match(dart, /id: r'pu', nama: r'Penalaran Umum', singkatan: r'PU'/);
    for (const k of S.KUERI_KLIEN) assert.ok(dart.includes(`id: r'${k.id}'`), `kueri ${k.id} tidak ada di kontrak.dart`);
  });
});

// ------------------------------------------------------------------ (b) fixture

describe("(b) fixture dokumen sah lolos dan tidak sah ditolak", () => {
  const berkas = daftarFixtureDokumen();

  test("ada fixture untuk setiap jenis dokumen", () => {
    const dicakup = new Set(berkas.map((n) => bacaJson(join(folderFixture, n)).dokumen));
    for (const nama of ["program", "pendaftar", "catatanInternal", "keanggotaan", "slot", "pertemuan", "meet", "materi", "absen", "skor", "koreksi", "kampanye", "hadiah", "abstrak", "rahasiaKunci", "coba", "rahasiaSeminar", "bankSoal", "alumni", "kabar", "jawaban", "bacaanKabar", "sertifikat", "berkasSertifikat", "verifikasi"]) {
      assert.ok(dicakup.has(nama), `fixture ${nama} belum ada`);
    }
  });

  for (const nama of berkas) {
    const isi = bacaJson(join(folderFixture, nama));
    describe(nama, () => {
      test("kerangka fixture", () => {
        assert.ok(typeof isi.dokumen === "string" && isi.dokumen.length > 0);
        assert.ok(isi.sah.length >= 2, "minimal dua contoh sah");
        assert.ok(isi.tidakSah.length >= 3, "minimal tiga contoh tidak sah");
        const namaButir = [...isi.sah, ...isi.tidakSah].map((x) => x.nama);
        assert.equal(new Set(namaButir).size, namaButir.length, "nama butir fixture harus unik");
      });
      for (const butir of isi.sah) {
        test(`sah: ${butir.nama}`, () => {
          const galat = S.periksaBentukDokumen(isi.dokumen, hidrasi(butir.data), butir.id);
          assert.deepEqual(galat, []);
        });
      }
      for (const butir of isi.tidakSah) {
        test(`tidak sah: ${butir.nama}`, () => {
          assert.ok(typeof butir.galat === "string" && butir.galat.length > 0, "butir tidak sah wajib menyebut `galat`");
          const galat = S.periksaBentukDokumen(isi.dokumen, hidrasi(butir.data), butir.id);
          assert.ok(galat.length > 0, "seharusnya ditolak");
          assert.ok(galat.some((g) => g.includes(butir.galat)), `galat "${butir.galat}" tidak ditemukan di: ${galat.join(" | ")}`);
        });
      }
    });
  }

  test("program lengkap: 7 mapel, 2 kelas, 3 fase, 42 pertemuan, 14 slot", () => {
    const { sah } = bacaJson(join(folderFixture, "program.json"));
    const p = sah.find((x) => x.nama.startsWith("bimbel lengkap")).data;
    assert.deepEqual(p.mapel.map((m) => m.id), S.MAPEL_BAWAAN.map((m) => m.id));
    assert.equal(p.kelas.length, 2);
    assert.equal(p.fase.length, 3);
    assert.equal(p.mapel.length * p.kelas.length * p.fase.length, 42);
    assert.equal(p.mapel.length * p.kelas.length, 14);
  });

  test("fixture pendaftar mencakup peserta, tentor, dan fasilitator", () => {
    const { sah } = bacaJson(join(folderFixture, "pendaftar.json"));
    const peran = new Set(sah.map((x) => x.data.peran));
    for (const p of ["peserta", "tentor", "fasilitator"]) assert.ok(peran.has(p), `tidak ada pendaftar ${p}`);
  });

  test("hanya data palsu: email @contoh.id, tanpa kunci rahasia", () => {
    const semua = [...berkas, "callable.json"].map((n) => readFileSync(join(folderFixture, n), "utf8"));
    for (const teks of semua) {
      for (const m of teks.matchAll(/"email":\s*"([^"]*)"/g)) assert.match(m[1], /^$|@contoh\.id$/, `email bukan @contoh.id: ${m[1]}`);
      assert.doesNotMatch(teks, /BEGIN [A-Z ]*PRIVATE KEY|AIza[0-9A-Za-z_-]{20,}|AKIA[0-9A-Z]{12,}/);
    }
  });
});

describe("(b) fixture callable", () => {
  const isi = bacaJson(join(folderFixture, "callable.json"));
  const periksa = (butir) =>
    butir.arah === "masukan" ? S.periksaMasukan(butir.callable, hidrasi(butir.data)) : S.periksaKeluaran(butir.callable, hidrasi(butir.data), butir.aksi);
  const kunci = (butir) => `${butir.callable}${butir.aksi ? "." + butir.aksi : ""}`;
  const kunciMasukan = (butir) => (butir.aksi ? `${butir.callable}.${butir.aksi}` : butir.callable);

  for (const butir of isi.sah) {
    test(`sah ${butir.arah}: ${butir.callable} ${butir.nama}`, () => {
      assert.deepEqual(periksa(butir), []);
    });
  }
  for (const butir of isi.tidakSah) {
    test(`tidak sah ${butir.arah}: ${butir.callable} ${butir.nama}`, () => {
      assert.ok(typeof butir.galat === "string" && butir.galat.length > 0);
      const galat = periksa(butir);
      assert.ok(galat.length > 0, "seharusnya ditolak");
      assert.ok(galat.some((g) => g.includes(butir.galat)), `galat "${butir.galat}" tidak ditemukan di: ${galat.join(" | ")}`);
    });
  }

  test("setiap callable dan aksi punya contoh masukan dan keluaran sah", () => {
    const punyaMasukan = new Set();
    const punyaKeluaran = new Set();
    for (const butir of isi.sah) {
      if (butir.arah === "masukan") punyaMasukan.add(kunciMasukan({ callable: butir.callable, aksi: butir.data?.aksi }));
      else punyaKeluaran.add(kunci(butir));
    }
    for (const k of Object.keys(S.SKEMA_CALLABLE)) {
      assert.ok(punyaMasukan.has(k), `contoh masukan sah untuk ${k} belum ada`);
      assert.ok(punyaKeluaran.has(k), `contoh keluaran sah untuk ${k} belum ada`);
    }
  });

  test("setiap callable bernama kontrak punya skema, dan setiap aksi punya skema", () => {
    for (const nama of Object.values(S.CALLABLE)) {
      const aksi = S.AKSI[nama];
      if (aksi) for (const a of aksi) assert.ok(S.SKEMA_CALLABLE[`${nama}.${a}`], `skema ${nama}.${a} belum ada`);
      else assert.ok(S.SKEMA_CALLABLE[nama], `skema ${nama} belum ada`);
    }
    for (const k of Object.keys(S.SKEMA_CALLABLE)) {
      const [nama, a] = k.split(".");
      assert.ok(S.CALLABLE[nama], `skema untuk callable tak dikenal: ${k}`);
      if (a) assert.ok(S.AKSI[nama]?.includes(a), `skema untuk aksi tak dikenal: ${k}`);
    }
  });

  test("kunci prototipe (constructor, toString, __proto__) ditolak sebagai kunci tidak dikenal", () => {
    const dasar = isi.sah.find((b) => b.arah === "masukan" && b.callable === "kelolaProgram" && b.data.aksi === "kesiapan");
    assert.ok(dasar);
    for (const kunci of ["constructor", "toString", "hasOwnProperty", "valueOf"]) {
      const galat = S.periksaMasukan("kelolaProgram", { ...hidrasi(dasar.data), [kunci]: 1 });
      assert.ok(galat.some((g) => g.includes("kunci tidak dikenal")), `${kunci} lolos sebagai kunci dikenal`);
    }
    const dgnProto = JSON.parse(`{"aksi":"kesiapan","programId":"p1","__proto__":{"x":1}}`);
    assert.ok(S.periksaMasukan("kelolaProgram", dgnProto).some((g) => g.includes("kunci tidak dikenal")));
  });

  test("larik, peta, dan objek yang terlalu besar menghasilkan satu galat, bukan satu per butir (A-222)", () => {
    const satu = (callable, data, galat) => {
      const hasil = S.periksaMasukan(callable, data);
      assert.equal(hasil.length, 1, `${callable}: ${hasil.length} galat, mulai dari: ${hasil.slice(0, 3).join(" | ")}`);
      assert.equal(hasil[0], galat);
    };
    satu("ambilFoto", { aksi: "akunAdmin", uids: Array(1_000_000).fill(0) }, "masukan.uids: jumlah harus 1..10");
    satu("ambilFoto", { aksi: "akunAdmin", uids: [] }, "masukan.uids: jumlah harus 1..10");
    const banyak = (n) => Object.fromEntries(Array.from({ length: n }, (_, i) => [`asing${i}`, 1]));
    satu("ambilFoto", { aksi: "akunAdmin", uids: ["u1"], ...banyak(1000) }, "masukan.asing0: kunci tidak dikenal");
    satu("daftarProgram", { programId: "p1", data: {}, isian: banyak(1000) }, `masukan.isian: paling banyak ${S.BATAS.pendaftaranPertanyaanMaks} butir`);
    satu("kelolaProgram", { aksi: "simpan", programId: "p1", perubahan: banyak(1000) }, "masukan.perubahan.asing0: kunci tidak dikenal");
  });

  test("callable tidak menerima jam dari klien", () => {
    for (const k of Object.keys(S.SKEMA_CALLABLE)) {
      const [nama, a] = k.split(".");
      const dasar = isi.sah.find((b) => b.arah === "masukan" && b.callable === nama && (a ? b.data.aksi === a : true));
      assert.ok(dasar, `tidak ada contoh dasar untuk ${k}`);
      for (const kunciJam of ["sekarang", "waktuMs", "nowMs"]) {
        const galat = S.periksaMasukan(nama, { ...hidrasi(dasar.data), [kunciJam]: 1 });
        assert.ok(galat.some((g) => g.includes("kunci tidak dikenal")), `${k} menerima ${kunciJam}`);
      }
    }
  });
});

describe("(b) pembantu validasi lain", () => {
  const v = bacaJson(join(folderFixture, "vektor-validasi.json"));

  test("hitungKarakter", () => {
    for (const x of v.hitungKarakter) assert.equal(S.hitungKarakter(x.teks), x.hasil, JSON.stringify(x.teks));
  });
  test("normalTeksPanjang", () => {
    for (const x of v.normalTeksPanjang) assert.equal(S.normalTeksPanjang(x.teks), x.hasil, x.catatan ?? x.hasil);
    // Deretan panjang di tengah teks tetap selesai seketika (masukan callable bisa sampai jutaan karakter).
    const mulai = performance.now();
    const panjang = `a${"\u200B".repeat(500_000)}a`;
    assert.equal(S.normalTeksPanjang(panjang), panjang);
    assert.ok(performance.now() - mulai < 1000);
  });
  test("abstrak", () => {
    for (const x of v.abstrak) assert.equal(S.abstrakValid(x.teks), x.valid, x.catatan ?? `${x.teks.length}`);
    assert.equal(S.abstrakValid(null), false);
  });
  test("tanggal WIB", () => {
    for (const x of v.tanggalWib) {
      assert.equal(S.tanggalWibValid(x.tanggal), x.valid, x.tanggal);
      if (x.valid) {
        assert.equal(S.awalHariWibMs(x.tanggal), x.awalHariMs, `awal hari ${x.tanggal}`);
        assert.equal(S.akhirFaseMs(x.tanggal), x.akhirFaseMs, `akhir fase ${x.tanggal}`);
      }
    }
    for (const x of v.geserTanggal) assert.equal(S.geserTanggal(x.tanggal, x.hari), x.hasil);
    for (const x of v.berakhirMinimal) assert.equal(S.batasBerakhirMinimalMs(x.selesaiFaseTerakhir, x.abstrakHari), x.ms, x.catatan ?? "");
    for (const x of v.pertemuanDalamFase) assert.equal(S.pertemuanDalamFase(x.fase, x.mulaiMs, x.selesaiMs), x.valid, x.catatan ?? "");
    for (const x of v.durasiPertemuan) assert.equal(S.durasiPertemuanValid(x.mulaiMs, x.selesaiMs), x.valid);
  });
  test("normalisasi nomor HP", () => {
    for (const x of v.noHp) assert.equal(S.normalNoHpSkema(x.masukan), x.hasil, String(x.masukan));
  });
  test("kode 6 digit dan bentuk masukan absen", () => {
    for (const x of v.kodeEnamDigit) assert.equal(S.normalKodeEnamDigit(x.masukan), x.hasil, String(x.masukan));
    for (const x of v.bentukMasukanKode) assert.equal(S.bentukMasukanKodeValid(x.masukan), x.valid, JSON.stringify(x.masukan));
  });
  test("nama tampil", () => {
    for (const x of v.namaTampil) assert.equal(S.namaTampil(x.nama, x.mode), x.hasil, JSON.stringify(x));
  });
  test("bukanTautanRapat menolak Meet dan Zoom rapat, tanpa peduli huruf besar", () => {
    for (const ok of ["", "Bahan bab 1", "Lihat https://youtu.be/abc", "zoom.us/rec/share/abc", "https://drive.google.com/x"]) assert.equal(S.bukanTautanRapat(ok), true, ok);
    for (const salah of ["https://meet.google.com/abc", "MEET.GOOGLE.COM/abc", "Gabung di meet.google.com", "https://zoom.us/j/1", "https://us02web.zoom.us/wc/1", "zoom.us/my/budi", "ZOOM.US/J/1"]) {
      assert.equal(S.bukanTautanRapat(salah), false, salah);
    }
    assert.equal(S.bukanTautanRapat(5), false);
  });
});

// ------------------------------------------------------------------ (c) vektor tautan

describe("(c) vektor tautan lolos pembantu TS sesuai jenis", () => {
  const vektor = bacaJson(join(folderFixture, "vektor-tautan.json"));
  const pembantu = { meet: S.tautanMeetValid, rekaman: S.tautanRekamanValid, materi: S.tautanMateriValid };

  test("minimal 60 butir, tiga jenis, sah dan tidak sah", () => {
    assert.ok(vektor.length >= 60, `hanya ${vektor.length} vektor`);
    for (const jenis of ["meet", "rekaman", "materi"]) {
      const daftar = vektor.filter((x) => x.jenis === jenis);
      assert.ok(daftar.length >= 15, `${jenis}: ${daftar.length} butir`);
      assert.ok(daftar.some((x) => x.valid) && daftar.some((x) => !x.valid), `${jenis}: butuh sah dan tidak sah`);
    }
    for (const x of vektor) {
      assert.equal(typeof x.url, "string");
      assert.ok(["meet", "rekaman", "materi"].includes(x.jenis));
      assert.equal(typeof x.valid, "boolean");
    }
  });

  test("mencakup vektor serangan wajib bagian 13", () => {
    const urls = vektor.map((x) => x.url);
    const ada = (f) => assert.ok(urls.some(f), `vektor belum ada: ${f}`);
    ada((u) => /^https:\/\/[^/]*[A-Z]/.test(u)); // huruf besar pada host
    ada((u) => /^https:\/\/[^/]+:443/.test(u)); // port
    ada((u) => /^https:\/\/[^/]+\.(\/|$)/.test(u)); // titik di akhir host
    ada((u) => u.includes("\\"));
    ada((u) => u.toLowerCase().includes("%2e"));
    ada((u) => u.includes(" "));
    ada((u) => u.includes("\n"));
    ada((u) => u.includes("\t"));
    ada((u) => u.includes("evilzoom.us"));
    ada((u) => u.includes("x.zoom.us.evil.com"));
    ada((u) => u.includes("zoom.us@evil.com"));
    ada((u) => u.startsWith("https://meet.google.com@evil.com"));
    ada((u) => u.includes("meet.google.com.evil.com"));
    ada((u) => u.startsWith("https://evil.com/meet.google.com"));
    ada((u) => u.startsWith("http:"));
    ada((u) => u.startsWith("javascript:"));
    ada((u) => u.startsWith("data:"));
    ada((u) => /[^\x00-\x7f]/.test(u)); // host Unicode mirip
    ada((u) => u.includes("xn--"));
    ada((u) => u.length === 500);
    ada((u) => u.length === 501);
    ada((u) => u.startsWith("https://zoom.us/rec/"));
    assert.ok(vektor.some((x) => x.jenis === "rekaman" && x.url.startsWith("https://meet.google.com") && x.valid === false), "host Meet harus ditolak untuk rekaman");
    assert.ok(vektor.some((x) => x.jenis === "rekaman" && x.url === "" && x.valid === true), "rekaman kosong harus sah");
  });

  vektor.forEach((x, i) => {
    const label = x.url.length > 70 ? `${x.url.slice(0, 40)}...(${x.url.length} karakter)` : JSON.stringify(x.url);
    test(`${x.jenis} ${x.valid ? "sah" : "ditolak"}: ${label}${x.catatan ? ` (${x.catatan})` : ""} [#${i}]`, () => {
      assert.equal(pembantu[x.jenis](x.url), x.valid);
    });
  });

  test("tautanHttps dan uraiTautanHttps", () => {
    assert.deepEqual(S.uraiTautanHttps("https://example.com/a?b=1"), { host: "example.com", jalur: "/a?b=1" });
    assert.deepEqual(S.uraiTautanHttps("https://example.com?b=1"), { host: "example.com", jalur: "" });
    assert.equal(S.tautanHttps("https://example.com/x", 21), true);
    assert.equal(S.tautanHttps("https://example.com/xy", 21), false);
    assert.equal(S.tautanHttps(null), false);
    assert.equal(S.tautanAbstrakValid(""), true);
    assert.equal(S.tautanAbstrakValid("http://x.id"), false);
  });

  test("tautan rekaman: setiap host Meet ditolak, setiap host rekaman bukan Meet", () => {
    for (const h of ["meet.google.com", "zoom.us", "us02web.zoom.us"]) assert.equal(S.tautanRekamanValid(`https://${h}/j/1`), false, h);
    for (const h of S.HOST_REKAMAN.tepat) assert.equal(S.tautanMeetValid(`https://${h}/x`), false, h);
  });
});

// ------------------------------------------------------------------ (d) kode Dart

/** Buang komentar baris penuh dan blok; komentar di ujung baris dibiarkan supaya aman terhadap `//` di dalam string. */
function tanpaKomentarDart(teks) {
  return teks.replace(/\/\*[\s\S]*?\*\//g, (m) => m.replace(/[^\n]/g, " ")).replace(/^\s*\/\/.*$/gm, "");
}

const namaKoleksiTerlarang = () => [...Object.values(S.KOLEKSI), ...S.KOLEKSI_LAMA];
const namaCallableBaru = () =>
  ["kelolaProgram", "hapusProgram", "kelolaPendaftar", "kelolaPresensi", "hitungUlangSkor", "kodeAbsen", "kelolaAbstrak", "kelolaBankSoal", "ambilFoto", "keluarProgram", "waktuServer"];

/** Kembalikan daftar pelanggaran di satu berkas Dart bimbel. */
function periksaDartBimbel(nama, sumber) {
  const kode = tanpaKomentarDart(sumber);
  const pelanggaran = [];
  // 1. query Firestore (.where('x'...), .where(Filter...), .orderBy(...)) hanya di berkas pelaksana registri.
  const pelaksanaRegistri = /\bKueriKlien\b/.test(kode);
  const kueri = [...kode.matchAll(/\.(where\(\s*(?:['"]|Filter\b|FieldPath\b)|orderBy\()/g)];
  if (kueri.length > 0 && !pelaksanaRegistri) {
    pelanggaran.push(`${nama}: ${kueri.length} pemanggilan .where(/.orderBy( Firestore di luar pelaksana registri KueriKlien`);
  }
  // 2. literal nama koleksi dalam pemanggilan jalur.
  const terlarang = new Set(namaKoleksiTerlarang());
  for (const m of kode.matchAll(/\b(collectionGroup|collection|doc)\(\s*(['"])([^'"]*)\2/g)) {
    const segmen = m[3].split("/").filter((s) => !s.startsWith("$") && !s.startsWith("{"));
    for (const s of segmen) if (terlarang.has(s)) pelanggaran.push(`${nama}: literal nama koleksi "${s}" di ${m[1]}(...); pakai Kontrak.koleksi*`);
  }
  // 3. literal nama callable.
  const callable = new Set(namaCallableBaru());
  for (const m of kode.matchAll(/(['"])([A-Za-z0-9_]+)\1/g)) {
    if (callable.has(m[2])) pelanggaran.push(`${nama}: literal nama callable "${m[2]}"; pakai Kontrak.callable*`);
  }
  for (const m of kode.matchAll(/\b(httpsCallable|callable)\(\s*(['"])([^'"]+)\2/g)) {
    pelanggaran.push(`${nama}: literal nama callable "${m[3]}" di ${m[1]}(...); pakai Kontrak.callable*`);
  }
  return pelanggaran;
}

function berkasDartBimbel() {
  const folder = ["data", "layanan", "halaman", "widget"].map((d) => join(folderPortal, d, "bimbel"));
  folder.push(join(folderPortal, "rute_bimbel"));
  const kontrak = join(folderPortal, "data/bimbel/kontrak.dart");
  return folder.flatMap((f) => berkasRekursif(f, (j) => j.endsWith(".dart"))).filter((j) => j !== kontrak);
}

describe("(d) kode Dart bimbel memakai kontrak.dart", () => {
  test("pemindai mendeteksi pelanggaran (uji diri)", () => {
    assert.deepEqual(periksaDartBimbel("ok.dart", "final q = FirebaseFirestore.instance.collection(Kontrak.koleksiProgram); final x = daftar.where((a) => a.ok).toList();"), []);
    assert.ok(periksaDartBimbel("a.dart", "db.collection('program/$pid/absen').where('uid', isEqualTo: u)").length >= 2);
    assert.ok(periksaDartBimbel("b.dart", "db.doc('keanggotaan/$uid')").length === 1);
    assert.ok(periksaDartBimbel("c.dart", "q.orderBy('poin')").length === 1);
    assert.ok(periksaDartBimbel("d.dart", "fungsi.httpsCallable('kelolaProgram')").length >= 1);
    assert.ok(periksaDartBimbel("e.dart", "const nama = \"kodeAbsen\";").length === 1);
    assert.ok(periksaDartBimbel("f.dart", "db.collection('rekaman')").length === 1);
    assert.deepEqual(periksaDartBimbel("g.dart", "// db.collection('absen')\n/* q.orderBy('x') */ final y = 1;"), []);
    assert.deepEqual(periksaDartBimbel("pelaksana.dart", "typedef T = KueriKlien; q.where('uid', isEqualTo: u).orderBy('poin', descending: true)"), []);
  });

  test("kode di lib/{data,layanan,halaman,widget}/bimbel dan lib/rute_bimbel", (t) => {
    const berkas = berkasDartBimbel();
    if (berkas.length === 0) return t.diagnostic("belum ada berkas Dart bimbel selain kontrak.dart");
    const pelanggaran = berkas.flatMap((b) => periksaDartBimbel(relative(folderPortal, b), readFileSync(b, "utf8")));
    assert.deepEqual(pelanggaran, []);
  });
});

// ------------------------------------------------------------------ (e) indeks dan query

const BAGIAN_ARAH = { ASC: "ASCENDING", DESC: "DESCENDING" };

function bacaIndeks() {
  return bacaJson(join(akar, "firestore.indexes.json"));
}

function kolomKueri(k) {
  return [
    ...k.filter.map((f) => `${f.split(" ")[0]}:ASC`),
    ...k.urutan.map((u) => `${u.split(" ")[0]}:${u.split(" ")[1].toUpperCase()}`),
  ];
}

describe("(e) indeks Firestore dan registri query klien", () => {
  test("registri KUERI_KLIEN konsisten: id unik, limit wajib, indeks sesuai filter dan urutan", () => {
    const ids = S.KUERI_KLIEN.map((k) => k.id);
    assert.equal(new Set(ids).size, ids.length);
    for (const k of S.KUERI_KLIEN) {
      assert.ok(Number.isInteger(k.limit) && k.limit > 0, `${k.id}: tanpa limit`);
      for (const f of k.filter) assert.match(f, /^\w+ (==|in)$/, `${k.id}: filter ${f}`);
      for (const u of k.urutan) assert.match(u, /^\w+ (asc|desc)$/, `${k.id}: urutan ${u}`);
      const butuhKomposit = k.filter.length > 0 && k.urutan.length > 0;
      assert.equal(k.indeks !== "", butuhKomposit, `${k.id}: indeks komposit ${butuhKomposit ? "wajib diisi" : "tidak diperlukan"}`);
      if (butuhKomposit) assert.equal(k.indeks, kolomKueri(k).join(","), `${k.id}: indeks tidak cocok dengan filter+urutan`);
      assert.ok(k.jalur.length > 0);
    }
  });

  test("batas limit mengikuti rules (absen/skor/koreksi/abstrak <= 300; materi/meet <= 100)", () => {
    for (const k of S.KUERI_KLIEN) {
      const koleksi = k.jalur.split("/").pop();
      if (["absen", "skor", "koreksi", "abstrak"].includes(koleksi)) assert.ok(k.limit <= 300, `${k.id}: ${k.limit} > 300`);
      if (["materi", "meet"].includes(koleksi)) assert.ok(k.limit <= 100, `${k.id}: ${k.limit} > 100`);
    }
    const ada = (id) => S.KUERI_KLIEN.find((k) => k.id === id);
    assert.deepEqual(ada("peringkatSemua").urutan, ["poin desc"]);
    assert.deepEqual(ada("peringkatKelas").filter, ["kelas =="]);
    assert.equal(ada("absenSaya").limit, 100);
    assert.equal(ada("pertemuanProgram").limit, 100);
    assert.equal(ada("slotProgram").limit, 40);
  });

  test("pendaftar admin dibaca dua kueri: aktif (status in, 900) dan ditolak (status ==, 300), tanpa indeks komposit", () => {
    const ada = (id) => S.KUERI_KLIEN.find((k) => k.id === id);
    // Satu kueri tanpa filter dan tanpa urutan memotong 900 dokumen pertama menurut id (acak) dan menghitung `ditolak`
    // (tidak dihitung kuota, menetap sampai retensi) ke dalam batas itu: pendaftar menunggu bisa hilang diam-diam.
    assert.equal(ada("pendaftarProgram"), undefined, "kueri tunggal pendaftarProgram tidak boleh kembali");
    const aktif = ada("pendaftarAktif");
    const ditolak = ada("pendaftarDitolak");
    assert.ok(aktif && ditolak, "pendaftarAktif dan pendaftarDitolak harus terdaftar");
    for (const k of [aktif, ditolak]) {
      assert.equal(k.jalur, "program/{pid}/pendaftar", k.id);
      assert.deepEqual(k.urutan, [], `${k.id}: tanpa orderBy (orderBy bersama where menuntut indeks komposit)`);
      assert.equal(k.indeks, "", `${k.id}: in dan == pada satu bidang memakai indeks otomatis`);
    }
    assert.deepEqual(aktif.filter, ["status in"]);
    assert.deepEqual(ditolak.filter, ["status =="]);
    // Aktif = menunggu + diterima = hitungan kuota. Bimbel paling banyak tiga peran x kuota maksimum; seminar tidak punya batas
    // kuota, jadi batasnya sendiri dan jauh di atas itu (A-212).
    assert.equal(aktif.limit, S.BATAS.pendaftarAktifMaks);
    assert.ok(aktif.limit >= 3 * S.BATAS.kuotaMaks, "semua pendaftar aktif bimbel selalu terbaca");
    assert.equal(ditolak.limit, S.BATAS.limitDaftar300);
    // Status yang dibaca kueri aktif = status yang dihitung kuota = status keanggotaan (semua status pendaftar selain ditolak).
    const dihitungKuota = S.ENUM.statusPendaftar.filter((s) => s !== "ditolak");
    assert.deepEqual(dihitungKuota, S.ENUM.statusKeanggotaan);
    const dart = readFileSync(join(folderPortal, "data/bimbel/kontrak.dart"), "utf8");
    assert.match(dart, /static const KueriKlien kueriPendaftarAktif = \(id: r'pendaftarAktif', .*limit: 3000, indeks: r''\);/);
    assert.match(dart, /static const KueriKlien kueriPendaftarDitolak = \(id: r'pendaftarDitolak', .*limit: 300, indeks: r''\);/);
    assert.doesNotMatch(dart, /kueriPendaftarProgram/);
  });

  test("tiap indeks komposit yang dibutuhkan registri ada di INDEKS_FIRESTORE, dan sebaliknya", () => {
    const dariKueri = new Set(S.KUERI_KLIEN.filter((k) => k.indeks !== "").map((k) => `${k.jalur.split("/").pop()}|${k.indeks}`));
    const deklarasi = new Set(S.INDEKS_FIRESTORE.komposit.map((k) => `${k.koleksi}|${k.bidang}`));
    assert.deepEqual([...dariKueri].sort(), [...deklarasi].sort());
    const kueriBank = S.KUERI_KLIEN.filter((k) => k.jalur === "bank_soal");
    assert.ok(kueriBank.length >= 3);
  });

  test("override collection-group bagian 11 mencakup absen/skor/abstrak/koreksi/hadiah.uid dan materi.penulisUid", () => {
    const o = S.INDEKS_FIRESTORE.overrideCollectionGroup.map((x) => `${x.koleksi}.${x.bidang}`).sort();
    assert.deepEqual(o, ["absen.uid", "abstrak.uid", "hadiah.uid", "jawaban.uid", "koreksi.uid", "materi.penulisUid", "pendaftar.uid", "skor.uid"]);
  });

  const indeksSudahDiperbarui = () => {
    const f = bacaIndeks();
    return f.indexes.length > 0 || f.fieldOverrides.length > 1;
  };
  const overrideLengkap = (f, koleksi, bidang) => {
    const o = f.fieldOverrides.find((x) => x.collectionGroup === koleksi && x.fieldPath === bidang);
    if (!o) return false;
    const lingkup = (s) => o.indexes.some((i) => i.order === "ASCENDING" && i.queryScope === s);
    return lingkup("COLLECTION") && lingkup("COLLECTION_GROUP");
  };

  test("override yang sudah ada selalu memuat DUA entri (COLLECTION dan COLLECTION_GROUP)", () => {
    const f = bacaIndeks();
    for (const o of f.fieldOverrides) {
      assert.ok(overrideLengkap(f, o.collectionGroup, o.fieldPath), `override ${o.collectionGroup}.${o.fieldPath} tidak memuat dua lingkup`);
    }
    assert.ok(overrideLengkap(f, "pendaftar", "uid"), "override pendaftar.uid hilang");
  });

  test("setiap collectionGroup(x).where(y) di functions/src punya fieldOverrides dua entri", (t) => {
    const f = bacaIndeks();
    const kebutuhan = new Map();
    const dinamis = [];
    // Argumen boleh berupa literal string atau KOLEKSI.nama; selain itu dianggap dinamis dan harus ada di daftar putih.
    const resolusi = (ekspr) => {
      const lit = /^(["'`])([\w.]+)\1$/.exec(ekspr);
      if (lit) return lit[2];
      const k = /^KOLEKSI\.(\w+)$/.exec(ekspr);
      return k && S.KOLEKSI[k[1]] ? S.KOLEKSI[k[1]] : null;
    };
    for (const b of berkasRekursif(join(folderFunctions, "src"), (j) => j.endsWith(".ts"))) {
      const isi = readFileSync(b, "utf8");
      const rel = relative(folderFunctions, b);
      for (const m of isi.matchAll(/collectionGroup\(\s*([^)]*?)\s*\)((?:(?!;)[\s\S]){0,200}?)\.where\(\s*([^,)]+?)\s*[,)]/g)) {
        const koleksi = resolusi(m[1]);
        const bidang = resolusi(m[3]);
        if (koleksi === null || bidang === null) dinamis.push(`${rel}: collectionGroup(${m[1]}).where(${m[3]})`);
        else kebutuhan.set(`${koleksi}.${bidang}`, rel);
      }
    }
    // Satu-satunya query collection-group dinamis: pelaksana registri per-uid, yang hanya memakai pasangan di registri
    // (dijaga oleh tes kaskade-uid terhadap INDEKS_FIRESTORE.overrideCollectionGroup).
    const diizinkan = new Set(["src/bimbel/kaskadeUid.ts: collectionGroup(p.koleksi).where(p.bidang)"]);
    assert.deepEqual(dinamis.filter((d) => !diizinkan.has(d)), [], "query collection-group dinamis tak terdaftar");
    assert.ok(kebutuhan.size > 0, "pemindai tidak menemukan satu pun collectionGroup().where()");
    const hilang = [...kebutuhan].filter(([k]) => {
      const [koleksi, bidang] = k.split(".");
      return !overrideLengkap(f, koleksi, bidang);
    });
    if (hilang.length > 0 && !indeksSudahDiperbarui()) {
      return t.diagnostic(`firestore.indexes.json belum diperbarui agen rules; override belum ada: ${hilang.map(([k, b]) => `${k} (${b})`).join(", ")}`);
    }
    assert.deepEqual(hilang, [], "collectionGroup().where() tanpa override dua lingkup");
  });

  test("override wajib bagian 11 ada di firestore.indexes.json", (t) => {
    const f = bacaIndeks();
    const hilang = S.INDEKS_FIRESTORE.overrideCollectionGroup.filter((o) => !overrideLengkap(f, o.koleksi, o.bidang)).map((o) => `${o.koleksi}.${o.bidang}`);
    if (hilang.length > 0 && !indeksSudahDiperbarui()) return t.diagnostic(`firestore.indexes.json belum diperbarui; override belum ada: ${hilang.join(", ")}`);
    assert.deepEqual(hilang, []);
  });

  test("setiap entri KUERI_KLIEN yang butuh indeks punya indeks komposit yang cocok", (t) => {
    const f = bacaIndeks();
    const cocok = (koleksi, bidang) =>
      f.indexes.some(
        (i) =>
          i.collectionGroup === koleksi &&
          i.queryScope === "COLLECTION" &&
          i.fields.map((x) => `${x.fieldPath}:${x.order}`).join(",") === bidang.split(",").map((b) => `${b.split(":")[0]}:${BAGIAN_ARAH[b.split(":")[1]]}`).join(","),
      );
    const hilang = S.KUERI_KLIEN.filter((k) => k.indeks !== "" && !cocok(k.jalur.split("/").pop(), k.indeks)).map((k) => `${k.id} (${k.indeks})`);
    if (hilang.length > 0 && !indeksSudahDiperbarui()) return t.diagnostic(`firestore.indexes.json belum diperbarui; indeks komposit belum ada: ${hilang.join(", ")}`);
    assert.deepEqual(hilang, []);
  });
});

// ------------------------------------------------------------------ (f) nama koleksi lama

describe("(f) nama koleksi lama tidak dipakai sebagai koleksi baru", () => {
  const lama = [...S.KOLEKSI_LAMA];

  test("registri skema tidak memuat nama lama", () => {
    const nama = [...Object.values(S.KOLEKSI), ...S.KOLEKSI_ANAK_PROGRAM, ...S.KOLEKSI_ANAK_PERTEMUAN, ...S.KOLEKSI_DATA_PER_UID.map((e) => e.nama.split(".")[0])];
    for (const n of nama) assert.ok(!lama.includes(n), `nama lama dipakai: ${n}`);
    for (const n of S.KOLEKSI_DIPENSIUNKAN) assert.ok(!Object.values(S.KOLEKSI).includes(n), `koleksi pensiun dipakai ulang: ${n}`);
  });

  test("functions/src/bimbel tidak membuka koleksi lama", () => {
    const pelanggaran = [];
    for (const b of berkasRekursif(join(folderFunctions, "src/bimbel"), (j) => j.endsWith(".ts") && !j.endsWith("skema.ts"))) {
      const isi = readFileSync(b, "utf8").replace(/\/\*[\s\S]*?\*\//g, "").replace(/^\s*\/\/.*$/gm, "");
      for (const m of isi.matchAll(/\b(collectionGroup|collection|doc)\(\s*(["'`])([^"'`]*)\2/g)) {
        const segmen = m[3].split("/").filter((s) => !s.startsWith("${"));
        for (const s of segmen) if (lama.includes(s)) pelanggaran.push(`${relative(folderFunctions, b)}: ${m[1]}("${m[3]}")`);
      }
    }
    assert.deepEqual(pelanggaran, []);
  });

  test("firestore.rules tidak memakai nama lama sebagai jalur", () => {
    const rules = readFileSync(join(akar, "firestore.rules"), "utf8").replace(/\/\/.*$/gm, "");
    const pola = new RegExp(`(?:match\\s+|documents/|/)(?:${lama.join("|")})(?=[/{\\s"'\`)$])`, "g");
    const pelanggaran = [...rules.matchAll(pola)].map((m) => m[0].trim());
    assert.deepEqual(pelanggaran, []);
  });

  test("pemindai nama lama mendeteksi pelanggaran (uji diri)", () => {
    const pola = new RegExp(`(?:match\\s+|documents/|/)(?:${lama.join("|")})(?=[/{\\s"'\`)$])`, "g");
    assert.equal([..."match /rekaman/{id} {".matchAll(pola)].length, 1);
    assert.equal([..."get(/databases/$(database)/documents/tryout/$(id))".matchAll(pola)].length, 1);
    assert.equal([..."match /program/{pid}/rekaman_baru/{id}".matchAll(pola)].length, 0);
    assert.equal([..."match /ujian/{id}".matchAll(pola)].length, 0);
  });
});

// ------------------------------------------------------------------ (g) registri penghapusan dan inventaris

describe("(g) registri data per uid terpetakan ke inventaris", () => {
  test("setiap entri KOLEKSI_DATA_PER_UID punya baris di INVENTARIS_DATA", () => {
    for (const e of S.KOLEKSI_DATA_PER_UID) {
      const baris = S.INVENTARIS_DATA.filter((b) => b.kataKunci.includes(e.nama));
      assert.ok(baris.length >= 1, `tidak ada baris inventaris untuk entri ${e.nama}`);
    }
  });

  test("entri registri lengkap menurut bagian 8.10 dan tidak ganda", () => {
    const nama = S.KOLEKSI_DATA_PER_UID.map((e) => e.nama);
    assert.equal(new Set(nama).size, nama.length);
    for (const wajib of ["pendaftar", "catatanInternal", "keanggotaan", "skor", "absen", "abstrak", "koreksi", "coba", "slot", "materi.penulisUid", "pertemuan.diperbaruiOleh", "meet.diperbaruiOleh", "koreksi.olehUid", "bank_soal", "foto"]) {
      assert.ok(nama.includes(wajib), `registri kehilangan ${wajib}`);
    }
    // Profil `pengguna/{uid}` bukan entri registri (A-148): tetap sampai akun dihapus; `hapusAkunSaya` menghapus dokumennya utuh.
    assert.ok(!nama.includes("profil"), "profil tidak boleh dibersihkan per program");
    for (const e of S.KOLEKSI_DATA_PER_UID) {
      assert.ok(e.jalur.length > 0 && e.jangkau && e.tindakan, `${e.nama}: entri tidak lengkap`);
      if (["kueriUid", "kolomPelaku", "bankSoal"].includes(e.jangkau)) assert.ok(e.kolom, `${e.nama}: kolom wajib`);
    }
  });

  test("koleksi anak program yang menyimpan data pribadi terdaftar di registri", () => {
    for (const anak of ["pendaftar", "catatanInternal", "skor", "absen", "abstrak", "koreksi"]) {
      assert.ok(S.KOLEKSI_DATA_PER_UID.some((e) => e.nama === anak), `${anak} tidak ada di registri`);
      assert.ok(S.KOLEKSI_ANAK_PROGRAM.includes(anak));
    }
    assert.ok(S.KOLEKSI_DATA_PER_UID.some((e) => e.nama === "coba"));
  });

  test("setiap baris inventaris lengkap dan jalur Storage terpetakan", () => {
    for (const b of S.INVENTARIS_DATA) {
      for (const k of ["data", "pemroses", "siapaMelihat", "retensi"]) assert.ok(typeof b[k] === "string" && b[k].length > 0, `${b.data}: ${k} kosong`);
      assert.ok(b.kataKunci.length > 0, `${b.data}: kataKunci kosong`);
      assert.ok(["ya", "tidak", "sebagian", "tidakBerlaku"].includes(b.dihapusSaatAkunDihapus));
    }
    for (const j of S.JALUR_STORAGE) {
      if (j.inventaris !== null) assert.ok(S.INVENTARIS_DATA.some((b) => b.kataKunci.includes(j.inventaris)), `jalur ${j.pola} tanpa baris inventaris`);
    }
    assert.ok(S.JALUR_STORAGE.some((j) => j.pola.startsWith("foto/")));
  });

  test("retensi inventaris sejalan dengan konstanta RETENSI", () => {
    const rekaman = S.INVENTARIS_DATA.find((b) => b.kataKunci.includes("rekaman"));
    assert.match(rekaman.retensi, new RegExp(`${S.RETENSI.rekamanBulan} bulan`));
    const foto = S.INVENTARIS_DATA.find((b) => b.kataKunci.includes("foto"));
    assert.match(foto.retensi, new RegExp(`${S.RETENSI.dataPesertaBulan / 12} tahun`));
    assert.equal(rekaman.dihapusSaatAkunDihapus, "tidak");
  });
});

// ------------------------------------------------------------------ matriks akses

describe("MATRIKS_AKSES mengikuti bagian 6", () => {
  const M = S.MATRIKS_AKSES;

  test("setiap jalur punya sel untuk kedelapan aktor", () => {
    for (const [jalur, baris] of Object.entries(M)) {
      assert.deepEqual(Object.keys(baris).sort(), [...S.AKTOR_MATRIKS].sort(), jalur);
      for (const sel of Object.values(baris)) {
        assert.ok(["tidak", "semua", "get", "sendiri", "slotSendiri"].includes(sel.baca));
        assert.ok(["tidak", "langsung", "sendiri", "slotSendiri", "lewatFungsi"].includes(sel.tulis));
      }
    }
  });

  test("tamu dan akun sandi belum verifikasi tidak membaca konten program", () => {
    // Satu-satunya pengecualian (A-149, A-153): halaman verifikasi sertifikat publik, `get` saja, tanpa list dan tanpa tulis.
    const PUBLIK = "verifikasi/{kode}";
    for (const [jalur, baris] of Object.entries(M)) {
      assert.equal(baris.tamu.tulis, "tidak", `${jalur}: tamu tulis`);
      if (jalur === PUBLIK) continue;
      assert.equal(baris.tamu.baca, "tidak", `${jalur}: tamu`);
      if (jalur !== "keanggotaan/{uid}") assert.equal(baris.sandiBelumVerifikasi.baca, "tidak", `${jalur}: sandi belum verifikasi`);
    }
    assert.equal(M["keanggotaan/{uid}"].sandiBelumVerifikasi.baca, "sendiri");
    for (const [aktor, sel] of Object.entries(M[PUBLIK])) {
      assert.equal(sel.baca, "get", `${PUBLIK}: ${aktor} hanya get`);
      assert.notEqual(sel.tulis, "langsung", `${PUBLIK}: ${aktor} tidak menulis langsung`);
    }
  });

  test("sertifikat: pemilik saja dengan limit 50; tautan berkas tertutup untuk semua termasuk admin", () => {
    const s = M["sertifikat/{kode}"];
    for (const a of ["tamu", "sandiBelumVerifikasi"]) assert.equal(s[a].baca, "tidak", a);
    for (const a of ["sahBukanAnggota", "peserta", "menunggu", "tentor", "fasilitator"]) {
      assert.equal(s[a].baca, "sendiri", a);
      assert.equal(s[a].limit, S.BATAS.limitSertifikatSaya, a);
      assert.equal(s[a].tulis, "tidak", a);
    }
    assert.deepEqual([s.admin.baca, s.admin.tulis], ["semua", "lewatFungsi"]);
    for (const [aktor, sel] of Object.entries(M["berkasSertifikat/{kode}"])) assert.deepEqual([sel.baca, sel.tulis], ["tidak", "tidak"], aktor);
    const kueri = S.KUERI_KLIEN.find((k) => k.id === "sertifikatSaya");
    assert.deepEqual({ ...kueri, filter: [...kueri.filter], urutan: [...kueri.urutan] }, { id: "sertifikatSaya", jalur: "sertifikat", filter: ["uid =="], urutan: [], limit: 50, indeks: "" });
  });

  test("rahasia, coba, foto, dan penanda akun terhapus tertutup untuk semua termasuk admin", () => {
    for (const j of ["program/{pid}/pertemuan/{id}/rahasia|coba", "program/{pid}/rahasia", "akunDihapus/{uid}", "storage:foto/**", "storage:fotoAkun/**"]) {
      for (const [aktor, sel] of Object.entries(M[j])) assert.deepEqual([sel.baca, sel.tulis], ["tidak", "tidak"], `${j}: ${aktor}`);
    }
    assert.equal(M["program/{pid}/catatanInternal/{uid}"].peserta.baca, "tidak");
    assert.equal(M["program/{pid}/catatanInternal/{uid}"].admin.tulis, "langsung");
  });

  test("absen dan skor: list berbatas 300 dan tulis hanya lewat fungsi", () => {
    for (const j of ["program/{pid}/absen/{id}", "program/{pid}/skor/{uid}"]) {
      for (const aktor of ["sahBukanAnggota", "peserta", "menunggu", "tentor", "fasilitator"]) {
        assert.equal(M[j][aktor].baca, "semua");
        assert.equal(M[j][aktor].limit, 300);
        assert.equal(M[j][aktor].tulis, "tidak");
      }
      assert.equal(M[j].admin.tulis, "lewatFungsi");
    }
  });

  test("program dan keanggotaan tidak ditulis langsung oleh siapa pun", () => {
    for (const j of ["program", "keanggotaan/{uid}"]) for (const sel of Object.values(M[j])) assert.notEqual(sel.tulis, "langsung", j);
    assert.equal(M.program.admin.tulis, "lewatFungsi");
  });

  test("meet hanya untuk anggota diterima (peserta, tentor, fasilitator) dan admin", () => {
    const m = M["program/{pid}/meet/{pertemuanId}"];
    for (const a of ["tamu", "sandiBelumVerifikasi", "sahBukanAnggota", "menunggu"]) assert.equal(m[a].baca, "tidak", a);
    for (const a of ["peserta", "tentor", "fasilitator", "admin"]) assert.equal(m[a].baca, "semua", a);
    assert.equal(m.fasilitator.tulis, "slotSendiri");
  });

  test("bank soal: tentor hanya miliknya, admin penuh", () => {
    const b = M.bank_soal;
    assert.equal(b.tentor.baca, "sendiri");
    assert.equal(b.tentor.tulis, "sendiri");
    for (const a of ["peserta", "menunggu", "fasilitator", "sahBukanAnggota"]) assert.equal(b[a].baca, "tidak", a);
    assert.equal(b.admin.tulis, "langsung");
  });
});

// ------------------------------------------------------------------ catatan kepemilikan

describe("skema tetap murni", () => {
  test("skema.ts tidak mengimpor modul apa pun (tanpa Firebase)", () => {
    const sumber = readFileSync(join(folderFunctions, "src/bimbel/skema.ts"), "utf8");
    assert.doesNotMatch(sumber, /^\s*import\s/m);
    assert.doesNotMatch(sumber, /from\s+["']firebase|require\(|Date\.now\(|new Date\(\)/);
  });
});
