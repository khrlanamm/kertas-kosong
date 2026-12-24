// Tes unit geser jadwal (kontrak 3, 4.6, 8.6, A-122): keputusan murni `presensi/geserJadwalMurni.ts`, susunan riwayat, dan
// bentuk `pertemuan.riwayatJadwal` di skema. Tanpa emulator.
import assert from "node:assert/strict";
import { describe, test } from "node:test";

const G = await import("../../lib/bimbel/presensi/geserJadwalMurni.js");
const S = await import("../../lib/bimbel/skema.js");

const MENIT = 60_000;
const JAM = 60 * MENIT;
const wib = (iso) => Date.parse(`${iso}+07:00`);
const FASE = { nama: "Fase 1", mulai: "2027-03-01", selesai: "2027-03-14" };
const MULAI = wib("2027-03-05T08:00:00");
const SELESAI = MULAI + 2 * JAM;
const SEKARANG = wib("2027-03-02T09:00:00");

/** Masukan dasar: fasilitator menggeser pertemuan terjadwal yang belum pernah dibuka ke sehari kemudian. */
const masukan = (ubah = {}, pertemuan = {}) => ({
  admin: false,
  fase: FASE,
  pertemuan: { mulaiMs: MULAI, selesaiMs: SELESAI, absenDibuka: false, bukaKe: 0, jumlahRiwayat: 0, ...pertemuan },
  adaAbsen: false,
  mulaiMs: MULAI + 24 * JAM,
  selesaiMs: SELESAI + 24 * JAM,
  sekarangMs: SEKARANG,
  ...ubah,
});
const tolak = (kode, pesan) => ({ jenis: "tolak", kode, pesan });

describe("pesan galat", () => {
  test("angka mengikuti BATAS", () => {
    assert.equal(G.GALAT_GESER.alasanPendek, "Alasan minimal 5 karakter.");
    assert.equal(G.GALAT_GESER.riwayatPenuh, "Jadwal pertemuan ini sudah digeser 20 kali. Hubungi panitia.");
    assert.equal(G.GALAT_GESER.belumTerjadwal, "Jadwal pertemuan belum diatur panitia.");
    assert.equal(G.GALAT_GESER.sudahAdaAbsen, "Pertemuan ini sudah punya absen. Hubungi panitia.");
    assert.equal(G.GALAT_GESER.lampau, "Jadwal baru harus setelah sekarang.");
  });
});

describe("periksaAlasan", () => {
  test("dipangkas di tepi; minimal 5 karakter sesudah dipangkas", () => {
    assert.deepEqual(G.periksaAlasan("  Sakit  "), { alasan: "Sakit" });
    assert.deepEqual(G.periksaAlasan("Bentrok ujian\nsekolah"), { alasan: "Bentrok ujian\nsekolah" });
    assert.deepEqual(G.periksaAlasan("  Izin   "), { galat: G.GALAT_GESER.alasanPendek });
    assert.deepEqual(G.periksaAlasan("     "), { galat: G.GALAT_GESER.alasanPendek });
  });

  test("tautan rapat ditolak (pertemuan terbaca semua akun sah)", () => {
    for (const t of ["Pindah ke meet.google.com/abc-defg-hij", "Lewat https://zoom.us/j/123", "ZOOM.US/my/budi saja"]) {
      assert.deepEqual(G.periksaAlasan(t), { galat: G.GALAT_GESER.alasanTautanRapat }, t);
    }
    assert.deepEqual(G.periksaAlasan("Rekaman di youtu.be/abc"), { alasan: "Rekaman di youtu.be/abc" });
  });

  test("pola galat skema alasan cocok dengan pesan skema", () => {
    const galat = S.periksaMasukan("kelolaPresensi", {
      aksi: "geserJadwal",
      programId: "p1",
      pertemuanId: "A_pu_1",
      mulaiMs: MULAI,
      selesaiMs: SELESAI,
      alasan: "abc",
    });
    assert.equal(galat.length, 1);
    assert.match(galat[0], G.POLA_GALAT_ALASAN);
  });
});

describe("putuskanGeser: syarat semua pelaku", () => {
  test("fasilitator: pertemuan terjadwal, belum dibuka, belum ada absen, ke masa depan: digeser", () => {
    assert.deepEqual(G.putuskanGeser(masukan()), { jenis: "geser", buang: 0, sudahAdaAbsen: false });
  });

  test("waktu baru diperiksa dulu terhadap fase (urutan periksaWaktuPertemuan)", () => {
    for (const admin of [false, true]) {
      const salah = [
        [{ mulaiMs: MULAI, selesaiMs: MULAI }, "Jam selesai harus setelah jam mulai."],
        [{ mulaiMs: MULAI, selesaiMs: MULAI - MENIT }, "Jam selesai harus setelah jam mulai."],
        [{ mulaiMs: wib("2027-02-28T23:00:00"), selesaiMs: wib("2027-03-01T01:00:00") }, "Waktu di luar rentang Fase 1."],
        [{ mulaiMs: wib("2027-03-14T23:00:00"), selesaiMs: wib("2027-03-15T00:00:01") }, "Waktu di luar rentang Fase 1."],
        [{ mulaiMs: MULAI, selesaiMs: MULAI + 14 * MENIT }, "Durasi pertemuan harus 15 menit sampai 6 jam."],
        [{ mulaiMs: MULAI, selesaiMs: MULAI + 6 * JAM + MENIT }, "Durasi pertemuan harus 15 menit sampai 6 jam."],
      ];
      // Pertemuan yang tidak sah lainnya (belum terjadwal, sudah dibuka) tetap mendapat galat waktu lebih dulu.
      for (const [ubah, pesan] of salah) {
        assert.deepEqual(G.putuskanGeser(masukan({ admin, ...ubah }, { mulaiMs: null, selesaiMs: null, bukaKe: 3 })), tolak("invalid-argument", pesan), pesan);
      }
    }
    // Batas tepat masih sah: mulai 00.00 hari pertama fase, selesai 00.00 sesudah hari terakhir, 15 menit, 6 jam.
    assert.equal(G.putuskanGeser(masukan({ mulaiMs: wib("2027-03-14T18:00:00"), selesaiMs: wib("2027-03-15T00:00:00") })).jenis, "geser");
    assert.equal(G.putuskanGeser(masukan({ mulaiMs: MULAI, selesaiMs: MULAI + 15 * MENIT })).jenis, "geser");
  });

  test("pertemuan belum terjadwal ditolak untuk semua (geser bukan mengisi jadwal)", () => {
    for (const admin of [false, true]) {
      for (const p of [{ mulaiMs: null, selesaiMs: null }, { mulaiMs: MULAI, selesaiMs: null }, { mulaiMs: null, selesaiMs: SELESAI }]) {
        assert.deepEqual(G.putuskanGeser(masukan({ admin }, p)), tolak("failed-precondition", G.GALAT_GESER.belumTerjadwal));
      }
    }
  });

  test("jadwal baru sama persis ditolak untuk semua; hanya jam selesai berbeda sudah boleh", () => {
    for (const admin of [false, true]) {
      assert.deepEqual(G.putuskanGeser(masukan({ admin, mulaiMs: MULAI, selesaiMs: SELESAI })), tolak("failed-precondition", G.GALAT_GESER.sama));
      assert.equal(G.putuskanGeser(masukan({ admin, mulaiMs: MULAI, selesaiMs: SELESAI + 30 * MENIT })).jenis, "geser");
    }
  });
});

describe("putuskanGeser: batas fasilitator", () => {
  test("absen pernah dibuka (bukaKe > 0) atau sedang terbuka ditolak", () => {
    assert.deepEqual(G.putuskanGeser(masukan({}, { bukaKe: 1 })), tolak("failed-precondition", G.GALAT_GESER.sudahDibuka));
    assert.deepEqual(G.putuskanGeser(masukan({}, { absenDibuka: true })), tolak("failed-precondition", G.GALAT_GESER.sudahDibuka));
  });

  test("sudah ada absen ditolak", () => {
    assert.deepEqual(G.putuskanGeser(masukan({ adaAbsen: true })), tolak("failed-precondition", G.GALAT_GESER.sudahAdaAbsen));
  });

  test("mulai baru harus SETELAH sekarang (tepat sekarang ditolak); jadwal lama yang sudah lewat boleh digeser ke depan", () => {
    const lampau = tolak("failed-precondition", G.GALAT_GESER.lampau);
    const kini = MULAI + 24 * JAM;
    assert.deepEqual(G.putuskanGeser(masukan({ sekarangMs: kini })), lampau);
    assert.deepEqual(G.putuskanGeser(masukan({ sekarangMs: kini + MENIT })), lampau);
    assert.equal(G.putuskanGeser(masukan({ sekarangMs: kini - 1 })).jenis, "geser");
    // Pertemuan yang terlewat tanpa absen (mis. kelas batal) dipindah ke depan.
    assert.equal(G.putuskanGeser(masukan({ sekarangMs: SELESAI + JAM, mulaiMs: SELESAI + 2 * JAM, selesaiMs: SELESAI + 4 * JAM })).jenis, "geser");
  });

  test("riwayat 19 masih boleh, 20 ditolak", () => {
    assert.deepEqual(G.putuskanGeser(masukan({}, { jumlahRiwayat: 19 })), { jenis: "geser", buang: 0, sudahAdaAbsen: false });
    assert.deepEqual(G.putuskanGeser(masukan({}, { jumlahRiwayat: 20 })), tolak("failed-precondition", G.GALAT_GESER.riwayatPenuh));
    assert.deepEqual(G.putuskanGeser(masukan({}, { jumlahRiwayat: 25 })), tolak("failed-precondition", G.GALAT_GESER.riwayatPenuh));
  });

  test("urutan: dibuka, absen, lampau, lalu riwayat", () => {
    const semua = masukan({ adaAbsen: true, sekarangMs: MULAI + 30 * JAM }, { bukaKe: 2, jumlahRiwayat: 20 });
    assert.equal(G.putuskanGeser(semua).pesan, G.GALAT_GESER.sudahDibuka);
    assert.equal(G.putuskanGeser({ ...semua, pertemuan: { ...semua.pertemuan, bukaKe: 0 } }).pesan, G.GALAT_GESER.sudahAdaAbsen);
    assert.equal(G.putuskanGeser({ ...semua, adaAbsen: false, pertemuan: { ...semua.pertemuan, bukaKe: 0 } }).pesan, G.GALAT_GESER.lampau);
  });
});

describe("putuskanGeser: admin", () => {
  const admin = (ubah = {}, pertemuan = {}) => G.putuskanGeser(masukan({ admin: true, ...ubah }, pertemuan));

  test("bebas dari batas fasilitator; absen atau pembukaan menjadi peringatan sudahAdaAbsen", () => {
    assert.deepEqual(admin(), { jenis: "geser", buang: 0, sudahAdaAbsen: false });
    assert.deepEqual(admin({ adaAbsen: true }), { jenis: "geser", buang: 0, sudahAdaAbsen: true });
    assert.deepEqual(admin({}, { bukaKe: 1 }), { jenis: "geser", buang: 0, sudahAdaAbsen: true });
    assert.deepEqual(admin({}, { absenDibuka: true }), { jenis: "geser", buang: 0, sudahAdaAbsen: true });
    // Ke masa lalu boleh (mis. mencatat jam kelas yang sebenarnya).
    assert.equal(admin({ sekarangMs: MULAI + 40 * JAM }).jenis, "geser");
  });

  test("riwayat penuh: entri tertua dibuang sehingga panjangnya tetap 20", () => {
    assert.equal(admin({}, { jumlahRiwayat: 18 }).buang, 0);
    assert.equal(admin({}, { jumlahRiwayat: 19 }).buang, 0);
    assert.equal(admin({}, { jumlahRiwayat: 20 }).buang, 1);
    assert.equal(admin({}, { jumlahRiwayat: 23 }).buang, 4);
  });
});

describe("susunRiwayat dan entriRiwayat", () => {
  const w = (ms) => ({ ms });
  const entri = G.entriRiwayat(w, {
    mulaiLamaMs: MULAI,
    selesaiLamaMs: SELESAI,
    mulaiMs: MULAI + JAM,
    selesaiMs: SELESAI + JAM,
    alasan: "Bentrok ujian sekolah",
    olehPeran: "fasilitator",
    sekarangMs: SEKARANG,
  });

  test("entri memuat waktu lama dan baru, alasan, peran pelaku, dan jam fungsi", () => {
    assert.deepEqual(entri, {
      mulaiLama: { ms: MULAI },
      selesaiLama: { ms: SELESAI },
      mulaiBaru: { ms: MULAI + JAM },
      selesaiBaru: { ms: SELESAI + JAM },
      alasan: "Bentrok ujian sekolah",
      olehPeran: "fasilitator",
      pada: { ms: SEKARANG },
    });
  });

  test("ditambahkan di akhir; buang membuang yang tertua; selain larik dianggap kosong", () => {
    assert.deepEqual(G.susunRiwayat(undefined, 0, entri), [entri]);
    assert.deepEqual(G.susunRiwayat("rusak", 0, entri), [entri]);
    assert.deepEqual(G.susunRiwayat(["a", "b"], 0, entri), ["a", "b", entri]);
    assert.deepEqual(G.susunRiwayat(["a", "b", "c"], 1, entri), ["b", "c", entri]);
    const lama = ["a", "b"];
    G.susunRiwayat(lama, 1, entri);
    assert.deepEqual(lama, ["a", "b"], "larik lama tidak diubah");
  });
});

describe("bentrokPertemuan", () => {
  test("hanya bentrok yang melibatkan pertemuan itu", () => {
    const semua = [
      { jenis: "kelas", ids: ["A_pk_1", "A_pu_1"] },
      { jenis: "kelas", ids: ["B_pk_1", "B_pu_1"] },
      { jenis: "orang", ids: ["A_pu_1", "B_pu_1"], uid: "f1" },
    ];
    assert.deepEqual(G.bentrokPertemuan(semua, "A_pu_1"), [semua[0], semua[2]]);
    assert.deepEqual(G.bentrokPertemuan(semua, "A_lbi_1"), []);
  });
});

describe("skema pertemuan.riwayatJadwal", () => {
  const ts = (ms) => ({ toMillis: () => ms });
  const entriDok = (o = {}) => ({
    mulaiLama: ts(MULAI),
    selesaiLama: ts(SELESAI),
    mulaiBaru: ts(MULAI + JAM),
    selesaiBaru: ts(SELESAI + JAM),
    alasan: "Bentrok ujian sekolah",
    olehPeran: "admin",
    pada: ts(SEKARANG),
    ...o,
  });
  const pertemuan = (riwayatJadwal) => ({
    kelas: "A",
    mapel: "pu",
    fase: 1,
    judul: "",
    mulai: ts(MULAI + JAM),
    selesai: ts(SELESAI + JAM),
    linkRekaman: "",
    catatan: "",
    absenDibuka: false,
    absenSampai: null,
    bukaKe: 0,
    dibuat: ts(SEKARANG),
    diperbarui: ts(SEKARANG),
    diperbaruiOleh: null,
    ...(riwayatJadwal === undefined ? {} : { riwayatJadwal }),
  });

  test("tanpa kolom (pertemuan lama), kosong, dan tepat 20 entri sah", () => {
    assert.deepEqual(S.periksaBentukDokumen("pertemuan", pertemuan(undefined), "A_pu_1"), []);
    assert.deepEqual(S.periksaBentukDokumen("pertemuan", pertemuan([]), "A_pu_1"), []);
    assert.deepEqual(S.periksaBentukDokumen("pertemuan", pertemuan(Array.from({ length: 20 }, () => entriDok())), "A_pu_1"), []);
  });

  test("21 entri, kunci tambahan, uid sebagai peran, dan alasan 201 karakter ditolak", () => {
    const g = (r) => S.periksaBentukDokumen("pertemuan", pertemuan(r), "A_pu_1").join(" | ");
    assert.match(g(Array.from({ length: 21 }, () => entriDok())), /riwayatJadwal: jumlah harus 0\.\.20/);
    assert.match(g([entriDok({ olehUid: "u1" })]), /olehUid: kunci tidak dikenal/);
    assert.match(g([entriDok({ olehPeran: "u1" })]), /olehPeran: nilai tidak dikenal/);
    assert.match(g([entriDok({ alasan: "a".repeat(201) })]), /alasan: panjang harus 5\.\.200/);
    assert.match(g([entriDok({ pada: null })]), /pada: harus waktu/);
  });
});

describe("teks kabar geser jadwal (A-136)", () => {
  test("teksWaktuWib memakai WIB tetap (UTC+7) dan nama hari serta bulan Indonesia", () => {
    // 2027-03-01 12:00 UTC = Senin 1 Maret 2027 19.00 WIB.
    assert.equal(G.teksWaktuWib(Date.UTC(2027, 2, 1, 12, 0)), "Senin, 1 Maret 2027 pukul 19.00 WIB");
    // 2027-02-28 18:30 UTC = Senin 1 Maret 2027 01.30 WIB (hari berganti karena WIB).
    assert.equal(G.teksWaktuWib(Date.UTC(2027, 1, 28, 18, 30)), "Senin, 1 Maret 2027 pukul 01.30 WIB");
    assert.equal(G.teksJamWib(Date.UTC(2027, 2, 1, 14, 5)), "21.05");
  });
  test("judul dan isi memuat mapel, kelas, waktu lama dan baru, serta alasan; judul lolos skema kabar", () => {
    const t = G.teksKabarGeser({
      namaMapel: "Penalaran Umum",
      kelas: "A",
      fase: 2,
      judulPertemuan: "Logika dasar",
      mulaiLamaMs: Date.UTC(2027, 2, 1, 12, 0),
      selesaiLamaMs: Date.UTC(2027, 2, 1, 14, 0),
      mulaiMs: Date.UTC(2027, 2, 2, 12, 0),
      selesaiMs: Date.UTC(2027, 2, 2, 14, 0),
      alasan: "Bentrok dengan ujian sekolah.",
    });
    assert.equal(t.judul, "Jadwal Penalaran Umum kelas A digeser");
    assert.match(t.isi, /Penalaran Umum kelas A, sesi 2 \(Logika dasar\)/);
    assert.match(t.isi, /Semula: Senin, 1 Maret 2027 pukul 19\.00 WIB sampai 21\.00/);
    assert.match(t.isi, /Menjadi: \*\*Selasa, 2 Maret 2027 pukul 19\.00 WIB sampai 21\.00\*\*/);
    assert.match(t.isi, /Alasan: Bentrok dengan ujian sekolah\.$/);
    assert.ok(t.judul.length >= 3 && t.judul.length <= 120);
  });
  test("nama mapel kosong memakai kata Pertemuan; judul pertemuan kosong tidak menambah kurung", () => {
    const t = G.teksKabarGeser({
      namaMapel: " ",
      kelas: "B",
      fase: 1,
      judulPertemuan: "",
      mulaiLamaMs: 0,
      selesaiLamaMs: 3_600_000,
      mulaiMs: 86_400_000,
      selesaiMs: 90_000_000,
      alasan: "Tentor sakit.",
    });
    assert.equal(t.judul, "Jadwal Pertemuan kelas B digeser");
    assert.ok(!t.isi.includes("()"));
  });
});

describe("alasan di kabar geser jadwal tampil sebagai teks biasa (A-137)", () => {
  test("tautan, gambar, penekanan, HTML, dan baris baru dinetralkan", () => {
    assert.equal(G.amankanMarkdown("Lihat [ini](https://x.id) ![g](https://x.id/a.png)"), "Lihat \\[ini\\]\\(https://x.id\\) \\!\\[g\\]\\(https://x.id/a.png\\)");
    assert.equal(G.amankanMarkdown("**tebal** _miring_ <b>x</b>"), "\\*\\*tebal\\*\\* \\_miring\\_ \\<b\\>x\\</b\\>");
    assert.equal(G.amankanMarkdown("baris satu\n# judul"), "baris satu \\# judul");
    assert.equal(G.amankanMarkdown("Tentor sakit."), "Tentor sakit.");
  });
  test("isi kabar memakai alasan yang sudah diamankan", () => {
    const t = G.teksKabarGeser({ namaMapel: "PU", kelas: "A", fase: 1, judulPertemuan: "", mulaiLamaMs: 0, selesaiLamaMs: 3_600_000, mulaiMs: 86_400_000, selesaiMs: 90_000_000, alasan: "cek [ini](https://x.id)" });
    assert.match(t.isi, /Alasan: cek \\\[ini\\\]\\\(https:\/\/x\.id\\\)$/);
  });
});
