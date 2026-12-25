// Tes alur kelolaProgram.simpan dan kelolaProgram.salin di emulator (kontrak bagian 3, 4.1, 4.6, 5, 8.3; A-04, A-10, A-11, A-29,
// A-33, A-48, A-58, A-64). Jalankan lewat pembungkus emulator (lihat tugas BE-P).
import assert from "node:assert/strict";
import { after, before, describe, test } from "node:test";
import { deleteDoc, doc, setDoc, Timestamp } from "firebase/firestore";
import { PROYEK, fixtureSah, galatDari, siapkanAlur } from "./bantu-alur-bimbel.mjs";
import { buatKlien, tutupKlien } from "./bantu.mjs";
import { tanggalWibDariMs } from "../lib/bimbel/program/periksaProgram.js";
import {
  KUNCI_PERUBAHAN_PROGRAM,
  POIN_BAWAAN,
  awalHariWibMs,
  batasBerakhirMinimalMs,
  geserTanggal,
  normalPertanyaanPendaftaran,
  periksaBentukDokumen,
  periksaKeluaran,
} from "../lib/bimbel/skema.js";
import { pendaftaranTerbuka } from "./bantu-profil.mjs";

const MENIT = 60_000;
const JAM = 3_600_000;
const HARI = 24 * JAM;
const PROGRAM_LENGKAP = "bimbel lengkap 7 mapel 2 kelas 3 fase";
const SEMINAR_LAMA = "seminar lama dengan kuota besar";
const MAPEL = ["pu", "ppu", "pbm", "pk", "lbi", "lbe", "pm"];
const PESAN_KUOTA = "Kuota peserta harus bilangan bulat 1 sampai 300.";
const pesanJenjang = (peran) => `Centang status yang boleh mendaftar sebagai ${peran} sebelum program diterbitkan.`;
/** Isian yang kurang ada di langkah lain, bukan di simpanan ini (A-216). */
const diLangkahPendaftaran = (pesan) => `${pesan} Isi dulu di langkah Pendaftaran.`;
const SURAT_MOTIVASI = {
  id: "motivasi",
  label: "Surat motivasi",
  keterangan: "Ceritakan mengapa kamu ingin ikut program ini.",
  jenis: "teks",
  wajib: true,
  banyak: false,
  opsi: [],
  maks: 3000,
  tampilJika: null,
  ilustrasi: null,
};

let alur;
let admin;
let admin2;
let biasa;
let belumVerifikasi;
let tamu;
const aplikasiTamu = [];

before(async () => {
  alur = await siapkanAlur();
  admin = await alur.akun("simpan-admin", { admin: true });
  admin2 = await alur.akun("simpan-admin2", { admin: true });
  biasa = await alur.akun("simpan-biasa");
  belumVerifikasi = await alur.akun("simpan-belum", { terverifikasi: false });
  tamu = buatKlien(PROYEK, "simpan-tamu", aplikasiTamu);
});

after(async () => {
  await tutupKlien(aplikasiTamu);
  await alur?.bersihkan();
});

// ----------------------------------------------------------------------------- pembantu

/** Seperti `galatDari`, tetapi tanpa akhiran status HTTP (` [400]`) yang ditambahkan jalur callable emulator pada pesan. */
async function galat(janji) {
  const g = await galatDari(janji);
  return g === null ? null : { ...g, message: g.message.replace(/ \[\d{3}\]$/, "") };
}

const aksi = (akun, nama, data) => akun.panggil("kelolaProgram", { aksi: nama, ...data });
const simpan = (akun, data) => aksi(akun, "simpan", data);
const salin = (akun, data) => aksi(akun, "salin", data);
const sah = (nama, hasil) => assert.deepEqual(periksaKeluaran("kelolaProgram", hasil, nama), [], `keluaran ${nama} tidak lolos skema: ${JSON.stringify(hasil)}`);

/** Harapkan galat dengan kode dan pesan persis. */
async function harapkan(janji, kode, pesan, catatan = "") {
  const g = await galat(janji);
  assert.ok(g !== null, `${catatan} harus gagal ${kode}: ${pesan}`);
  assert.equal(g.code, kode, `${catatan} ${JSON.stringify(g)}`);
  if (pesan instanceof RegExp) assert.match(g.message, pesan, catatan);
  else if (pesan !== undefined) assert.equal(g.message, pesan, catatan);
  return g;
}

let urut = 0;
const idBaru = (awalan) => `${awalan}-${++urut}`;

/** Isi dokumen program contoh (bimbel lengkap 2 kelas x 7 mapel x 3 fase) lalu terapkan `ubah`. */
function dasarProgram(ubah = {}, nama = PROGRAM_LENGKAP) {
  // dibuat dan diperbarui di masa lalu (jam server nyata) supaya kenaikan `diperbarui` bisa diuji
  const lampau = Timestamp.fromMillis(Date.now() - 24 * JAM);
  const data = { ...fixtureSah("program", nama).data, dibuat: lampau, diperbarui: lampau, ...ubah };
  // Seminar contoh ini sudah terbit, jadi butuh jenjang yang boleh mendaftar (A-164).
  if (nama === SEMINAR_LAMA && !("pendaftaran" in data)) data.pendaftaran = pendaftaranTerbuka();
  // Server selalu menyimpan pertanyaan dalam bentuk lengkap (A-165).
  for (const p of Object.values(data.pendaftaran ?? {})) p.pertanyaan = p.pertanyaan.map(normalPertanyaanPendaftaran);
  for (const k of Object.keys(data)) if (data[k] === undefined) delete data[k];
  return data;
}

/** Tulis (ganti seluruhnya) dokumen program lewat seed. Program contoh berstatus `draf` dan belum punya pertemuan. */
async function semaiProgram(id, ubah = {}, nama = PROGRAM_LENGKAP) {
  const data = dasarProgram(nama === SEMINAR_LAMA ? ubah : { status: "draf", pertemuanDibuat: false, ...ubah }, nama);
  await alur.seed((db) => setDoc(doc(db, `program/${id}`), data));
  return id;
}

/** Semai program contoh lalu jalankan buatPertemuan sebagai admin (pertemuanDibuat menjadi true). */
async function programSiap(awalan, ubah = {}) {
  const id = await semaiProgram(idBaru(awalan), ubah);
  await aksi(admin, "buatPertemuan", { programId: id });
  return id;
}

const tulis = (jalur, data, gabung = true) => alur.seed((db) => setDoc(doc(db, jalur), data, { merge: gabung }));
const hapus = (jalur) => alur.seed((db) => deleteDoc(doc(db, jalur)));
const bacaProgram = (id) => alur.baca(`program/${id}`);
const bacaDok = (id, anak) => alur.bacaKoleksi(`program/${id}/${anak}`);
const idUrut = (daftar) => daftar.map((d) => d.id).sort();
const tanpaId = ({ id: _id, ...data }) => data;
const token = async (id) => (await bacaProgram(id)).diperbarui.toMillis();

/** Milidetik jam dinding WIB pada tanggal `YYYY-MM-DD`. */
const wib = (tanggal, jam, menit = 0) => awalHariWibMs(tanggal) + jam * JAM + menit * MENIT;
const item = (id, mulaiMs, selesaiMs) => ({ id, mulaiMs, selesaiMs });

const FASE_3 = fixtureSah("program", PROGRAM_LENGKAP).data.fase;
const BATAS_BERAKHIR = batasBerakhirMinimalMs("2027-04-11", 14); // 2027-04-25 23:59 WIB

/** Perubahan `pendaftaran` dengan waktu milidetik (JSON tidak membawa Timestamp), dari program contoh. */
function pendaftaranMs(ubah = {}) {
  const p = dasarProgram().pendaftaran;
  const hasil = {};
  for (const peran of ["peserta", "tentor", "fasilitator"]) {
    hasil[peran] = { ...p[peran] };
    for (const k of ["buka", "tutup"]) if (k in hasil[peran] && hasil[peran][k] !== null) hasil[peran][k] = hasil[peran][k].toMillis();
  }
  return { ...hasil, ...ubah };
}

/** Fase relatif terhadap hari ini (WIB), supaya tes tanggal tidak membusuk: satu fase yang selesai `selesaiHariLalu` hari lalu. */
function faseRelatif(selesaiHariLalu) {
  const hariIni = tanggalWibDariMs(Date.now());
  return [{ no: 1, nama: "Fase 1", mulai: geserTanggal(hariIni, -selesaiHariLalu - 13), selesai: geserTanggal(hariIni, -selesaiHariLalu) }];
}

/** Semai program terbit satu kelas, satu mapel, satu fase yang selesai `selesaiHariLalu` hari lalu (negatif = di masa depan). */
async function semaiTerbitDenganFase(awalan, selesaiHariLalu, ubah = {}) {
  const fase = faseRelatif(selesaiHariLalu);
  return semaiProgram(idBaru(awalan), {
    status: "terbit",
    uji: false,
    kelas: ["A"],
    mapel: [{ id: "pu", nama: "Penalaran Umum", singkatan: "PU" }],
    fase,
    berakhir: Timestamp.fromMillis(batasBerakhirMinimalMs(fase[0].selesai, 14)),
    pertemuanDibuat: true,
    ...ubah,
  });
}

// ----------------------------------------------------------------------------- (a) gerbang

const AKSI_DIUJI = {
  "simpan (buat)": (aksiNama) => ({ aksi: aksiNama, jenis: "bimbel", perubahan: { judul: "Tidak Boleh Terbuat" } }),
  "simpan (ubah)": (aksiNama, id) => ({ aksi: aksiNama, programId: id, perubahan: { deskripsi: "Tidak boleh berubah" } }),
  salin: (aksiNama, id) => ({ aksi: aksiNama, sumberId: id, judul: "Salinan Terlarang", mulaiFase1Baru: "2027-06-07" }),
};
const NAMA_AKSI = { "simpan (buat)": "simpan", "simpan (ubah)": "simpan", salin: "salin" };

for (const [label, bentuk] of Object.entries(AKSI_DIUJI)) {
  describe(`gerbang ${label}`, () => {
    let id;
    before(async () => {
      id = await semaiProgram(idBaru(`gerbang-${NAMA_AKSI[label]}`));
    });
    const data = () => bentuk(NAMA_AKSI[label], id);
    const panggil = (akun, d = data()) => akun.panggil("kelolaProgram", d);

    test("akun biasa (bukan admin) ditolak permission-denied dan tidak ada yang berubah", async () => {
      const programSebelum = await bacaProgram(id);
      const jumlahSebelum = (await alur.bacaKoleksi("program")).length;
      await harapkan(panggil(biasa), "permission-denied", "Hanya admin yang boleh melakukan ini.");
      assert.deepEqual(await bacaProgram(id), programSebelum);
      assert.equal((await alur.bacaKoleksi("program")).length, jumlahSebelum, "tidak ada program baru");
    });

    test("akun sandi belum verifikasi ditolak", async () => {
      await harapkan(panggil(belumVerifikasi), "failed-precondition", "Verifikasi email kamu terlebih dahulu.");
    });

    test("tamu yang belum masuk ditolak unauthenticated", async () => {
      await harapkan(panggil(tamu), "unauthenticated");
    });

    test("non-admin dengan masukan tidak sah tetap permission-denied (peran diperiksa lebih dulu)", async () => {
      await harapkan(panggil(biasa, { aksi: NAMA_AKSI[label], programId: "../x", sumberId: "../x", perubahan: 5 }), "permission-denied");
    });
  });
}

describe("masukan simpan yang tidak sah ditolak invalid-argument (admin)", () => {
  let id;
  before(async () => {
    id = await semaiProgram(idBaru("tidaksah-simpan"));
  });

  const MUTASI_BUAT = [
    ["perubahan hilang", { jenis: "bimbel" }],
    ["perubahan bukan objek", { jenis: "bimbel", perubahan: "x" }],
    ["perubahan berupa larik", { jenis: "bimbel", perubahan: [] }],
    ["jenis tidak dikenal", { jenis: "kursus", perubahan: { judul: "J" } }],
    ["jenis bukan teks", { jenis: 1, perubahan: { judul: "J" } }],
    ["kunci tingkat atas tidak dikenal", { jenis: "bimbel", perubahan: { judul: "J" }, ekstra: 1 }],
    ["jam dari klien", { jenis: "bimbel", perubahan: { judul: "J" }, sekarang: 1 }],
    ["jam dari klien (waktuMs)", { jenis: "bimbel", perubahan: { judul: "J" }, waktuMs: 1 }],
    ["jenis di dalam perubahan", { jenis: "bimbel", perubahan: { judul: "J", jenis: "bimbel" } }],
    ["penghitung dikirim", { jenis: "bimbel", perubahan: { judul: "J", jumlahPendaftar: 5 } }],
    ["jumlahTentor dikirim", { jenis: "bimbel", perubahan: { judul: "J", jumlahTentor: 5 } }],
    ["pertemuanDibuat dikirim", { jenis: "bimbel", perubahan: { judul: "J", pertemuanDibuat: true } }],
    ["dibuat dikirim", { jenis: "bimbel", perubahan: { judul: "J", dibuat: 1 } }],
    ["diperbarui dikirim", { jenis: "bimbel", perubahan: { judul: "J", diperbarui: 1 } }],
    ["dibuatOleh dikirim", { jenis: "bimbel", perubahan: { judul: "J", dibuatOleh: "x" } }],
    ["rekamanDiturunkan dikirim", { jenis: "bimbel", perubahan: { judul: "J", rekamanDiturunkan: 1 } }],
    ["dataDihapus dikirim", { jenis: "bimbel", perubahan: { judul: "J", dataDihapus: 1 } }],
    ["judul terlalu panjang", { jenis: "bimbel", perubahan: { judul: "x".repeat(121) } }],
    ["judul bukan teks", { jenis: "bimbel", perubahan: { judul: 5 } }],
    ["deskripsi terlalu panjang", { jenis: "bimbel", perubahan: { judul: "J", deskripsi: "x".repeat(5001) } }],
    ["status tidak dikenal", { jenis: "bimbel", perubahan: { judul: "J", status: "arsip" } }],
    ["status dihapus dari klien", { jenis: "bimbel", perubahan: { judul: "J", status: "dihapus" } }],
    ["kuota bukan angka", { jenis: "bimbel", perubahan: { judul: "J", kuota: "banyak" } }],
    ["buka berupa teks tanggal", { jenis: "bimbel", perubahan: { judul: "J", buka: "2027-01-05" } }],
    ["buka desimal", { jenis: "bimbel", perubahan: { judul: "J", buka: 1.5 } }],
    ["tutup negatif", { jenis: "bimbel", perubahan: { judul: "J", tutup: -5 } }],
    ["tutup melewati batas Timestamp (9999-12-31)", { jenis: "bimbel", perubahan: { judul: "J", tutup: 253402300800000 } }],
    ["berakhir 9e15 (aman sebagai bilangan bulat, di luar Timestamp)", { programId: "ID", perubahan: { berakhir: 9e15 } }],
    ["buka staf melewati batas Timestamp", { programId: "ID", perubahan: { pendaftaran: pendaftaranMs({ tentor: { buka: 253402300800000, tutup: null, kuota: null, info: "", pertanyaan: [] } }) } }],
    ["berakhir bawaan dari fase di ujung kalender melewati batas Timestamp", { jenis: "bimbel", perubahan: { judul: "J", fase: [{ no: 1, nama: "F", mulai: "9999-12-01", selesai: "9999-12-31" }] } }],
    ["poin di luar rentang", { jenis: "bimbel", perubahan: { judul: "J", poin: { ...POIN_BAWAAN, hadir: 101 } } }],
    ["poin kurang kunci", { jenis: "bimbel", perubahan: { judul: "J", poin: { hadir: 10 } } }],
    ["tampilNama tidak dikenal", { jenis: "bimbel", perubahan: { judul: "J", tampilNama: "kapital" } }],
    ["kelas lebih dari 4", { jenis: "bimbel", perubahan: { judul: "J", kelas: ["A", "B", "C", "D", "E"] } }],
    ["kelas memuat garis bawah", { jenis: "bimbel", perubahan: { judul: "J", kelas: ["A_1"] } }],
    ["fase dengan tanggal tidak ada", { jenis: "bimbel", perubahan: { judul: "J", fase: [{ no: 1, nama: "F", mulai: "2027-02-30", selesai: "2027-03-01" }] } }],
    ["fase tumpang tindih", { jenis: "bimbel", perubahan: { judul: "J", fase: [{ no: 1, nama: "F1", mulai: "2027-03-01", selesai: "2027-03-14" }, { no: 2, nama: "F2", mulai: "2027-03-10", selesai: "2027-03-20" }] } }],
    ["pertanyaan lebih dari 5", { jenis: "bimbel", perubahan: { judul: "J", pendaftaran: pendaftaranMs({ peserta: { info: "", pertanyaan: "abcdef".split("").map((i) => ({ id: i, label: i, wajib: false })) } }) } }],
    ["diperbaruiMs negatif", { programId: "ID", perubahan: {}, diperbaruiMs: -1 }],
    ["diperbaruiMs desimal", { programId: "ID", perubahan: {}, diperbaruiMs: 1.5 }],
    ["diperbaruiMs teks", { programId: "ID", perubahan: {}, diperbaruiMs: "kemarin" }],
    ["programId berbahaya", { programId: "../x", perubahan: {} }],
    ["programId memuat garis miring", { programId: "a/b", perubahan: {} }],
    ["programId kosong", { programId: "", perubahan: {} }],
    ["programId bukan teks", { programId: 123, perubahan: {} }],
    ["konfirmasi terlalu panjang", { programId: "ID", perubahan: {}, konfirmasi: "x".repeat(121) }],
  ];

  for (const [judul, bentuk] of MUTASI_BUAT) {
    test(`admin: ${judul}`, async () => {
      const masukan = JSON.parse(JSON.stringify(bentuk));
      if (masukan.programId === "ID") masukan.programId = id;
      const sebelum = await bacaProgram(id);
      const jumlah = (await alur.bacaKoleksi("program")).length;
      await harapkan(simpan(admin, masukan), "invalid-argument", undefined, judul);
      assert.deepEqual(await bacaProgram(id), sebelum, "program tidak berubah");
      assert.equal((await alur.bacaKoleksi("program")).length, jumlah, "tidak ada program baru");
    });
  }

  test("daftar yang memuat duplikat ditolak dengan pesan kontrak (kelas, mapel, fase, pertanyaan)", async () => {
    const mapel = { id: "pu", nama: "Penalaran Umum", singkatan: "PU" };
    const dup = {
      kelas: ["A", "A"],
      mapel: [mapel, { ...mapel, nama: "Lain" }],
      fase: [FASE_3[0], { ...FASE_3[1], no: 1 }],
    };
    for (const [kunci, nilai] of Object.entries(dup)) {
      await harapkan(simpan(admin, { programId: id, perubahan: { [kunci]: nilai } }), "invalid-argument", "Daftar memuat duplikat.", kunci);
    }
    const pertanyaan = [
      { id: "asal", label: "Asal", wajib: false },
      { id: "asal", label: "Asal lagi", wajib: true },
    ];
    for (const peran of ["peserta", "tentor", "fasilitator"]) {
      const pendaftaran = pendaftaranMs();
      pendaftaran[peran] = { ...pendaftaran[peran], pertanyaan };
      await harapkan(simpan(admin, { programId: id, perubahan: { pendaftaran } }), "invalid-argument", "Daftar memuat duplikat.", `pertanyaan ${peran}`);
    }
    await harapkan(simpan(admin, { jenis: "bimbel", perubahan: { judul: "J", kelas: ["B", "B"] } }), "invalid-argument", "Daftar memuat duplikat.", "saat buat");
  });
});

describe("masukan salin yang tidak sah ditolak invalid-argument (admin)", () => {
  let id;
  before(async () => {
    id = await semaiProgram(idBaru("tidaksah-salin"));
  });
  const dasar = (id) => ({ sumberId: id, judul: "Salinan", mulaiFase1Baru: "2027-06-07" });
  const MUTASI = [
    ["sumberId hilang", (d) => void delete d.sumberId],
    ["judul hilang", (d) => void delete d.judul],
    ["mulaiFase1Baru hilang", (d) => void delete d.mulaiFase1Baru],
    ["sumberId berbahaya", (d) => void (d.sumberId = "../x")],
    ["sumberId memuat garis miring", (d) => void (d.sumberId = "a/b")],
    ["sumberId bukan teks", (d) => void (d.sumberId = 5)],
    ["judul kosong", (d) => void (d.judul = "")],
    ["judul 121 karakter", (d) => void (d.judul = "x".repeat(121))],
    ["judul bukan teks", (d) => void (d.judul = 5)],
    ["tanggal tidak ada di kalender", (d) => void (d.mulaiFase1Baru = "2027-02-30")],
    ["tanggal salah format", (d) => void (d.mulaiFase1Baru = "07-06-2027")],
    ["tanggal berupa angka", (d) => void (d.mulaiFase1Baru = 20270607)],
    ["salinJadwal bukan boolean", (d) => void (d.salinJadwal = "ya")],
    ["uji bukan boolean", (d) => void (d.uji = 1)],
    ["kunci tidak dikenal", (d) => void (d.programId = "x")],
    ["jam dari klien", (d) => void (d.sekarang = 1)],
  ];
  for (const [judul, ubah] of MUTASI) {
    test(`admin: ${judul}`, async () => {
      const d = dasar(id);
      ubah(d);
      const jumlah = (await alur.bacaKoleksi("program")).length;
      await harapkan(salin(admin, d), "invalid-argument", undefined, judul);
      assert.equal((await alur.bacaKoleksi("program")).length, jumlah, "tidak ada program baru");
    });
  }
});

// ----------------------------------------------------------------------------- (b) buat program

describe("simpan: buat program baru", () => {
  /** Dokumen hasil harus lolos kontrak dan berisi nilai awal yang benar. */
  function periksaDokumenBaru(id, data, jenis, sebelumMs, sesudahMs) {
    assert.deepEqual(periksaBentukDokumen("program", data), [], `${id} lolos periksaBentukDokumen`);
    assert.equal(data.jenis, jenis);
    assert.equal(data.status, "draf");
    assert.equal(data.deskripsi, "");
    assert.deepEqual([data.jumlahPendaftar, data.jumlahTentor, data.jumlahFasilitator], [0, 0, 0]);
    assert.equal(data.dibuatOleh, admin.uid);
    assert.equal(data.diperbaruiOleh, admin.uid);
    for (const k of ["dibuat", "diperbarui"]) {
      assert.ok(data[k].toMillis() >= sebelumMs - 5_000 && data[k].toMillis() <= sesudahMs + 5_000, `${k} memakai jam server`);
    }
    assert.ok(data.buka.toMillis() >= sebelumMs - 5_000 && data.buka.toMillis() <= sesudahMs + 5_000, "buka bawaan = sekarang");
    assert.equal(data.tutup.toMillis() - data.buka.toMillis(), 14 * HARI, "tutup bawaan 14 hari setelah buka");
  }

  test("bimbel: nilai awal sah (7 mapel UTBK, poin bawaan, tampilNama singkat, pendaftaran kosong, status draf, penghitung 0)", async () => {
    const sebelum = Date.now();
    const r = await simpan(admin, { jenis: "bimbel", perubahan: { judul: "Bimbel Uji A" } });
    const sesudah = Date.now();
    sah("simpan", r);
    assert.deepEqual(r.peringatan, []);
    assert.equal(r.perluHitungUlang, undefined);
    const data = await bacaProgram(r.programId);
    periksaDokumenBaru(r.programId, data, "bimbel", sebelum, sesudah);
    assert.equal(data.judul, "Bimbel Uji A");
    assert.equal(data.uji, false);
    assert.equal(data.pertemuanDibuat, false);
    assert.equal(data.kuota, null);
    assert.equal(data.seleksi, "manual");
    assert.deepEqual(data.kelas, ["A", "B"]);
    assert.deepEqual(data.mapel.map((m) => m.id), MAPEL);
    assert.deepEqual(data.fase, []);
    assert.equal(data.berakhir, null);
    assert.deepEqual(data.poin, POIN_BAWAAN);
    assert.equal(data.tampilNama, "singkat");
    assert.deepEqual(data.panduan, { peserta: "", tentor: "", fasilitator: "" });
    assert.deepEqual(data.pendaftaran.peserta, { info: "", pertanyaan: [SURAT_MOTIVASI], jenjang: [] });
    for (const peran of ["tentor", "fasilitator"]) {
      assert.deepEqual(data.pendaftaran[peran], { buka: null, tutup: null, kuota: null, info: "", pertanyaan: [], jenjang: [] });
    }
    assert.equal((await bacaDok(r.programId, "pertemuan")).length, 0, "belum ada pertemuan");
    assert.equal((await bacaDok(r.programId, "slot")).length, 0, "belum ada slot");
  });

  test("seminar: nilai awal sah mengikuti program lama (kuota 0, seleksi otomatis, tanpa kolom bimbel)", async () => {
    const sebelum = Date.now();
    const r = await simpan(admin, { jenis: "seminar", perubahan: { judul: "Seminar Uji A" } });
    const sesudah = Date.now();
    sah("simpan", r);
    const data = await bacaProgram(r.programId);
    periksaDokumenBaru(r.programId, data, "seminar", sebelum, sesudah);
    assert.equal(data.judul, "Seminar Uji A");
    assert.equal(data.uji, false);
    assert.equal(data.kuota, 0);
    assert.equal(data.seleksi, "otomatis");
    assert.deepEqual(data.kelas, []);
    assert.equal(data.waktuAcara, "");
    assert.equal(data.tempat, "");
    assert.deepEqual(data.pendaftaran.peserta, { info: "", pertanyaan: [], jenjang: [] });
    for (const k of ["mapel", "fase", "poin", "panduan", "tampilNama", "pertemuanDibuat", "berakhir"]) {
      assert.equal(k in data, false, `seminar tanpa ${k}`);
    }
  });

  test("id dibuat server secara otomatis dan unik; dua pembuatan serentak menghasilkan dua program", async () => {
    const hasil = await Promise.all([1, 2, 3].map((i) => simpan(admin, { jenis: "bimbel", perubahan: { judul: `Serentak ${i}` } })));
    const ids = hasil.map((h) => h.programId);
    assert.equal(new Set(ids).size, 3);
    for (const id of ids) assert.match(id, /^[A-Za-z0-9]{20}$/);
    for (const [i, id] of ids.entries()) assert.equal((await bacaProgram(id)).judul, `Serentak ${i + 1}`);
  });

  test("id yang dikirim klien tidak dipakai untuk membuat: programId yang tidak ada ditolak not-found", async () => {
    await harapkan(simpan(admin, { programId: "program-karangan-klien", perubahan: { judul: "J" } }), "not-found", "Program tidak ditemukan.");
    assert.equal(await bacaProgram("program-karangan-klien"), undefined);
  });

  test("perubahan saat buat menggantikan nilai awal seluruhnya dan fase mengisi berakhir bawaan", async () => {
    const buka = Date.parse("2027-01-05T01:00:00Z");
    const tutup = Date.parse("2027-02-20T16:59:00Z");
    const r = await simpan(admin, {
      jenis: "bimbel",
      perubahan: {
        judul: "Bimbel Lengkap",
        deskripsi: "Deskripsi **tebal**",
        kelas: ["X", "Y"],
        mapel: [{ id: "pu", nama: "Penalaran Umum", singkatan: "PU" }],
        fase: FASE_3,
        buka,
        tutup,
        kuota: 120,
        seleksi: "otomatis",
        tampilNama: "lengkap",
        poin: { ...POIN_BAWAAN, hadir: 20, abstrakHari: 21 },
        pendaftaran: pendaftaranMs(),
      },
    });
    sah("simpan", r);
    assert.deepEqual(r.peringatan, []);
    assert.equal(r.perluHitungUlang, undefined, "program baru belum punya skor");
    const data = await bacaProgram(r.programId);
    assert.deepEqual(periksaBentukDokumen("program", data), []);
    assert.deepEqual(data.kelas, ["X", "Y"]);
    assert.equal(data.mapel.length, 1);
    assert.deepEqual(data.fase, FASE_3);
    assert.equal(data.buka.toMillis(), buka, "waktu masukan disimpan sebagai Timestamp");
    assert.equal(data.tutup.toMillis(), tutup);
    assert.equal(data.berakhir.toMillis(), batasBerakhirMinimalMs("2027-04-11", 21), "berakhir bawaan memakai abstrakHari baru");
    assert.equal(data.kuota, 120);
    assert.equal(data.seleksi, "otomatis");
    assert.equal(data.tampilNama, "lengkap");
    assert.equal(data.poin.hadir, 20);
    assert.equal(data.pendaftaran.tentor.buka.toMillis(), buka);
    assert.equal(data.pendaftaran.fasilitator.tutup.toMillis(), tutup);
  });

  test("kuota 0 pada bimbel baru diterima (draf) dan disimpan sebagai null; pada seminar tetap 0", async () => {
    const b = await simpan(admin, { jenis: "bimbel", perubahan: { judul: "K0", kuota: 0 } });
    const dataB = await bacaProgram(b.programId);
    assert.equal(dataB.kuota, null);
    assert.deepEqual(periksaBentukDokumen("program", dataB), []);
    const s = await simpan(admin, { jenis: "seminar", perubahan: { judul: "K0 seminar", kuota: 0 } });
    assert.equal((await bacaProgram(s.programId)).kuota, 0);
  });

  test("uji hanya saat dibuat: nilai awal dari perubahan.uji; ubah uji ditolak; uji yang sama diterima tanpa efek", async () => {
    const baru = await simpan(admin, { jenis: "bimbel", perubahan: { judul: "Program Uji", uji: true } });
    assert.equal((await bacaProgram(baru.programId)).uji, true);
    const biasaId = (await simpan(admin, { jenis: "bimbel", perubahan: { judul: "Bukan Uji" } })).programId;
    assert.equal((await bacaProgram(biasaId)).uji, false);

    const pesan = "Status uji coba hanya bisa ditentukan saat program dibuat.";
    await harapkan(simpan(admin, { programId: biasaId, perubahan: { uji: true } }), "invalid-argument", pesan, "false ke true");
    await harapkan(simpan(admin, { programId: baru.programId, perubahan: { uji: false } }), "invalid-argument", pesan, "true ke false");
    assert.equal((await bacaProgram(biasaId)).uji, false);
    assert.equal((await bacaProgram(baru.programId)).uji, true);

    const sama = await simpan(admin, { programId: baru.programId, perubahan: { uji: true, deskripsi: "Tetap uji" } });
    sah("simpan", sama);
    const data = await bacaProgram(baru.programId);
    assert.equal(data.uji, true);
    assert.equal(data.deskripsi, "Tetap uji");
  });

  test("galat saat buat: jenis wajib, judul wajib, status awal hanya draf, tanpa program yang terbentuk", async () => {
    const jumlah = (await alur.bacaKoleksi("program")).length;
    await harapkan(simpan(admin, { perubahan: { judul: "Tanpa jenis" } }), "invalid-argument", "Jenis program wajib diisi.");
    await harapkan(simpan(admin, { jenis: "bimbel", perubahan: {} }), "invalid-argument", "Judul program wajib diisi.");
    await harapkan(simpan(admin, { jenis: "seminar", perubahan: { judul: "   " } }), "invalid-argument", "Judul program wajib diisi.");
    await harapkan(simpan(admin, { jenis: "bimbel", perubahan: { judul: "J", status: "terbit" } }), "invalid-argument", "Program baru harus dimulai sebagai draf.");
    await harapkan(simpan(admin, { jenis: "bimbel", perubahan: { judul: "J", status: "selesai" } }), "invalid-argument", "Program baru harus dimulai sebagai draf.");
    await harapkan(simpan(admin, { jenis: "bimbel", perubahan: { judul: "J", status: "dihapus" } }), "invalid-argument", "Status dihapus tidak bisa dipilih.");
    assert.equal((await alur.bacaKoleksi("program")).length, jumlah);
  });

  test("diperbaruiMs yang ikut terkirim saat membuat diabaikan", async () => {
    const r = await simpan(admin, { jenis: "bimbel", perubahan: { judul: "Dengan token" }, diperbaruiMs: 1 });
    sah("simpan", r);
    assert.equal((await bacaProgram(r.programId)).judul, "Dengan token");
  });
});

// ----------------------------------------------------------------------------- (c) ubah berturut-turut dengan token

describe("simpan: ubah program dengan token diperbaruiMs", () => {
  test("beberapa langkah berturut-turut: tiap langkah memakai token terbaru dan hanya mengubah kolomnya", async () => {
    const { programId: id } = await simpan(admin, { jenis: "bimbel", perubahan: { judul: "Editor Bertahap" } });
    const t0 = await token(id);

    // langkah 1: info
    const r1 = await simpan(admin, { programId: id, diperbaruiMs: t0, perubahan: { deskripsi: "Langkah satu", seleksi: "otomatis" } });
    sah("simpan", r1);
    assert.deepEqual(r1, { programId: id, peringatan: [] });
    const d1 = await bacaProgram(id);
    assert.equal(d1.deskripsi, "Langkah satu");
    assert.equal(d1.seleksi, "otomatis");
    assert.equal(d1.judul, "Editor Bertahap");
    assert.ok(d1.diperbarui.toMillis() > t0, "diperbarui naik");
    assert.equal(d1.diperbaruiOleh, admin.uid);
    assert.equal(d1.dibuatOleh, admin.uid);
    const t1 = d1.diperbarui.toMillis();

    // langkah 2: struktur
    const r2 = await simpan(admin, { programId: id, diperbaruiMs: t1, perubahan: { kelas: ["A", "B"], fase: FASE_3, poin: { ...POIN_BAWAAN, hadir: 15 } } });
    sah("simpan", r2);
    const d2 = await bacaProgram(id);
    assert.deepEqual(d2.fase, FASE_3);
    assert.equal(d2.poin.hadir, 15);
    assert.equal(d2.berakhir.toMillis(), BATAS_BERAKHIR, "berakhir bawaan terisi dari fase");
    assert.equal(d2.deskripsi, "Langkah satu", "kolom langkah sebelumnya utuh");
    const t2 = d2.diperbarui.toMillis();
    assert.ok(t2 > t1);

    // langkah 3: pendaftaran (waktu milidetik menjadi Timestamp)
    const buka = Date.parse("2027-01-05T01:00:00Z");
    const tutup = Date.parse("2027-02-20T16:59:00Z");
    const pendaftaran = pendaftaranMs();
    pendaftaran.tentor = { ...pendaftaran.tentor, buka, tutup, kuota: 14 };
    const r3 = await simpan(admin, { programId: id, diperbaruiMs: t2, perubahan: { buka, tutup, kuota: 120, pendaftaran } });
    sah("simpan", r3);
    const d3 = await bacaProgram(id);
    assert.equal(d3.buka.toMillis(), buka);
    assert.equal(d3.tutup.toMillis(), tutup);
    assert.equal(d3.kuota, 120);
    assert.equal(d3.pendaftaran.tentor.buka.toMillis(), buka);
    assert.equal(d3.pendaftaran.tentor.tutup.toMillis(), tutup);
    assert.equal(d3.pendaftaran.tentor.kuota, 14);
    assert.deepEqual(d3.fase, FASE_3, "struktur utuh");
    assert.deepEqual(periksaBentukDokumen("program", d3), []);
    const t3 = d3.diperbarui.toMillis();

    // token basi (t0, t1, t2) ditolak dan tidak mengubah apa pun
    for (const basi of [t0, t1, t2]) {
      await harapkan(simpan(admin, { programId: id, diperbaruiMs: basi, perubahan: { deskripsi: "Tidak boleh" } }), "failed-precondition", "Data sudah diubah orang lain. Muat ulang.");
    }
    assert.deepEqual(await bacaProgram(id), d3, "program tidak berubah setelah token basi");

    // token terbaru berlaku
    sah("simpan", await simpan(admin, { programId: id, diperbaruiMs: t3, perubahan: { deskripsi: "Langkah empat" } }));
    assert.equal((await bacaProgram(id)).deskripsi, "Langkah empat");
  });

  test("token yang tidak cocok (di masa depan atau nol) ditolak; tanpa token berlaku yang terakhir menang", async () => {
    const id = await semaiProgram(idBaru("token-aneh"));
    const t = await token(id);
    for (const salah of [t + 1, t - 1, 0, t + 24 * HARI]) {
      await harapkan(simpan(admin, { programId: id, diperbaruiMs: salah, perubahan: { deskripsi: "x" } }), "failed-precondition", "Data sudah diubah orang lain. Muat ulang.", String(salah));
    }
    assert.equal((await bacaProgram(id)).deskripsi, dasarProgram().deskripsi);
    sah("simpan", await simpan(admin, { programId: id, perubahan: { deskripsi: "tanpa token" } }));
    assert.equal((await bacaProgram(id)).deskripsi, "tanpa token");
  });

  test("dua admin bergantian: token milik admin pertama basi setelah admin kedua menyimpan; pelaku tercatat", async () => {
    const id = await semaiProgram(idBaru("dua-admin"));
    const t = await token(id);
    sah("simpan", await simpan(admin2, { programId: id, diperbaruiMs: t, perubahan: { deskripsi: "Dari admin dua" } }));
    assert.equal((await bacaProgram(id)).diperbaruiOleh, admin2.uid);
    await harapkan(simpan(admin, { programId: id, diperbaruiMs: t, perubahan: { deskripsi: "Dari admin satu" } }), "failed-precondition", "Data sudah diubah orang lain. Muat ulang.");
    assert.equal((await bacaProgram(id)).deskripsi, "Dari admin dua");
  });

  test("simpan berulang dengan isi sama (idempoten): isi tetap, diperbarui bergerak maju", async () => {
    const id = await semaiProgram(idBaru("idempoten"));
    const masukan = { programId: id, perubahan: { deskripsi: "Sama", kuota: 90, fase: FASE_3 } };
    sah("simpan", await simpan(admin, masukan));
    const d1 = await bacaProgram(id);
    const r2 = await simpan(admin, masukan);
    sah("simpan", r2);
    assert.deepEqual(r2.peringatan, []);
    const d2 = await bacaProgram(id);
    const { diperbarui: a, ...isi1 } = d1;
    const { diperbarui: b, ...isi2 } = d2;
    assert.deepEqual(isi2, isi1);
    assert.ok(b.toMillis() >= a.toMillis());
  });

  test("hanya kolom yang dikirim berubah: penghitung, penanda, pelaku pembuat, dan kolom server lain utuh", async () => {
    const id = await semaiProgram(idBaru("kolom-utuh"), { jumlahPendaftar: 7, jumlahTentor: 2, jumlahFasilitator: 3, pertemuanDibuat: true, dibuatOleh: "uid-pembuat", rekamanDiturunkan: Timestamp.fromMillis(Date.parse("2028-05-01T00:00:00Z")) });
    const sebelum = await bacaProgram(id);
    sah("simpan", await simpan(admin, { programId: id, perubahan: { deskripsi: "Hanya ini" } }));
    const sesudah = await bacaProgram(id);
    const { diperbarui: _a, diperbaruiOleh: _b, deskripsi: _c, ...lainSebelum } = sebelum;
    const { diperbarui: _d, diperbaruiOleh: _e, deskripsi: _f, ...lainSesudah } = sesudah;
    assert.deepEqual(lainSesudah, lainSebelum);
    assert.equal(sesudah.deskripsi, "Hanya ini");
    assert.equal(sesudah.diperbaruiOleh, admin.uid);
    assert.equal(sesudah.dibuatOleh, "uid-pembuat");
  });

  /** `perubahan` seperti `ProgramBimbel.keMap()` di editor: semua kunci yang boleh dikirim dan ada di dokumen, waktu sebagai milidetik. */
  function perubahanPenuh(data) {
    const keMs = (v) => {
      if (Array.isArray(v)) return v.map(keMs);
      if (v !== null && typeof v === "object") {
        return typeof v.toMillis === "function" ? v.toMillis() : Object.fromEntries(Object.entries(v).map(([k, x]) => [k, keMs(x)]));
      }
      return v;
    };
    return Object.fromEntries(KUNCI_PERUBAHAN_PROGRAM.filter((k) => k in data).map((k) => [k, keMs(data[k])]));
  }

  const tanpaJejak = ({ diperbarui: _a, diperbaruiOleh: _b, ...isi }) => isi;

  for (const [nama, buatDokumen, ubahMasukan] of [
    ["bimbel lengkap", (id) => semaiProgram(id), (p) => p],
    ["bimbel dengan kuota belum diatur (editor mengirim 0, dokumen menyimpan null)", (id) => semaiProgram(id, { kuota: null }), (p) => ({ ...p, kuota: 0 })],
    ["seminar lama (hanya kolom lama)", (id) => semaiProgram(id, {}, SEMINAR_LAMA), (p) => p],
  ]) {
    test(`simpan seluruh dokumen seperti editor (semua kunci sekaligus dengan token): ${nama}; isi tidak berubah, tanpa peringatan`, async () => {
      const id = await buatDokumen(idBaru("penuh"));
      const awal = await bacaProgram(id);
      const perubahan = ubahMasukan(perubahanPenuh(awal));
      assert.ok(Object.keys(perubahan).length >= 8, "payload memuat banyak kunci");
      const r = await simpan(admin, { programId: id, diperbaruiMs: awal.diperbarui.toMillis(), perubahan });
      sah("simpan", r);
      assert.deepEqual(r, { programId: id, peringatan: [] });
      const akhir = await bacaProgram(id);
      assert.deepEqual(tanpaJejak(akhir), tanpaJejak(awal));
      assert.ok(akhir.diperbarui.toMillis() > awal.diperbarui.toMillis(), "token maju walau isi sama");
      assert.equal(akhir.diperbaruiOleh, admin.uid);
      // token lama basi, token baru dipakai ulang untuk simpan penuh berikutnya
      await harapkan(simpan(admin, { programId: id, diperbaruiMs: awal.diperbarui.toMillis(), perubahan }), "failed-precondition", "Data sudah diubah orang lain. Muat ulang.");
      sah("simpan", await simpan(admin, { programId: id, diperbaruiMs: akhir.diperbarui.toMillis(), perubahan }));
    });
  }

  test("penghitung yang naik di antara baca dan simpan tidak tertimpa (tx.update eksplisit)", async () => {
    const id = await semaiProgram(idBaru("penghitung"), { jumlahPendaftar: 3, jumlahTentor: 1, jumlahFasilitator: 1 });
    const t = await token(id);
    // pendaftaran masuk lewat daftarProgram: menaikkan penghitung tanpa menyentuh `diperbarui`
    await tulis(`program/${id}`, { jumlahPendaftar: 4, jumlahTentor: 2 });
    sah("simpan", await simpan(admin, { programId: id, diperbaruiMs: t, perubahan: { deskripsi: "Berubah" } }));
    const data = await bacaProgram(id);
    assert.deepEqual([data.jumlahPendaftar, data.jumlahTentor, data.jumlahFasilitator], [4, 2, 1]);
    assert.equal(data.deskripsi, "Berubah");
  });

  test("program yang tidak ada ditolak not-found; seminar lama bisa diubah", async () => {
    await harapkan(simpan(admin, { programId: "tidak-ada-sama-sekali", perubahan: { deskripsi: "x" } }), "not-found", "Program tidak ditemukan.");
    const id = await semaiProgram(idBaru("seminar-ubah"), {}, SEMINAR_LAMA);
    const r = await simpan(admin, { programId: id, perubahan: { tempat: "Aula Baru", waktuAcara: "Minggu, 7 Maret 2027", kuota: 500 } });
    sah("simpan", r);
    const data = await bacaProgram(id);
    assert.equal(data.tempat, "Aula Baru");
    assert.equal(data.kuota, 500);
    assert.equal(data.judul, "Seminar Contoh");
    assert.equal(data.jumlahPendaftar, 3);
  });

  test("jenis tidak bisa diubah: jenis yang berbeda ditolak, jenis yang sama diterima", async () => {
    const id = await semaiProgram(idBaru("jenis"));
    await harapkan(simpan(admin, { programId: id, jenis: "seminar", perubahan: { deskripsi: "x" } }), "invalid-argument", "Jenis program tidak bisa diubah.");
    await harapkan(simpan(admin, { programId: id, perubahan: { jenis: "seminar" } }), "invalid-argument");
    sah("simpan", await simpan(admin, { programId: id, jenis: "bimbel", perubahan: { deskripsi: "ok" } }));
    const seminar = await semaiProgram(idBaru("jenis-seminar"), {}, SEMINAR_LAMA);
    await harapkan(simpan(admin, { programId: seminar, jenis: "bimbel", perubahan: { tempat: "x" } }), "invalid-argument", "Jenis program tidak bisa diubah.");
  });
});

// ----------------------------------------------------------------------------- (d) kuota, tutup, berakhir

describe("simpan: kuota, tutup, dan berakhir tidak sah ditolak dengan pesan kontrak", () => {
  let id;
  before(async () => {
    id = await semaiProgram(idBaru("aturan"));
  });

  /** Perubahan ditolak (invalid-argument kecuali disebut lain) dan dokumen program sama persis sesudahnya. */
  const ditolak = async (perubahan, pesan, kode = "invalid-argument") => {
    const sebelum = await bacaProgram(id);
    await harapkan(simpan(admin, { programId: id, perubahan }), kode, pesan, JSON.stringify(perubahan));
    assert.deepEqual(await bacaProgram(id), sebelum, "program tidak berubah");
  };

  test("tutup harus setelah buka: peserta, tentor, dan fasilitator", async () => {
    await ditolak({ buka: 5_000_000, tutup: 5_000_000 }, "Tutup harus setelah buka.");
    await ditolak({ buka: 5_000_000, tutup: 4_000_000 }, "Tutup harus setelah buka.");
    await ditolak({ tutup: Date.parse("2027-01-04T00:00:00Z") }, "Tutup harus setelah buka.");
    for (const peran of ["tentor", "fasilitator"]) {
      const pendaftaran = pendaftaranMs();
      pendaftaran[peran] = { ...pendaftaran[peran], buka: 9_000_000, tutup: 8_000_000 };
      await ditolak({ pendaftaran }, "Tutup harus setelah buka.");
    }
  });

  test("berakhir minimal akhir fase terakhir + 14 hari (tanggal WIB di pesan); tepat di batas diterima", async () => {
    await ditolak({ berakhir: BATAS_BERAKHIR - 1 }, "Tanggal berakhir harus minimal 25 April 2027.");
    await ditolak({ berakhir: Date.parse("2027-03-01T00:00:00Z") }, "Tanggal berakhir harus minimal 25 April 2027.");
    await ditolak({ poin: { ...POIN_BAWAAN, abstrakHari: 30 } }, "Tanggal berakhir harus minimal 11 Mei 2027. Ubah dulu di langkah Info.");
    await ditolak({ fase: FASE_3.map((f, i) => (i === 2 ? { ...f, selesai: "2027-04-30" } : f)) }, "Tanggal berakhir harus minimal 14 Mei 2027. Ubah dulu di langkah Info.");
    const r = await simpan(admin, { programId: id, perubahan: { berakhir: BATAS_BERAKHIR } });
    sah("simpan", r);
    assert.equal((await bacaProgram(id)).berakhir.toMillis(), BATAS_BERAKHIR);
  });

  test("masa abstrak yang diubah memindahkan tanggal berakhir bawaan dan memberi tahu admin (A-209)", async () => {
    const poin = await semaiProgram(idBaru("aturan-poin"), { berakhir: Timestamp.fromMillis(BATAS_BERAKHIR) });
    const r = await simpan(admin, { programId: poin, perubahan: { poin: { ...POIN_BAWAAN, abstrakHari: 30 } } });
    sah("simpan", r);
    assert.deepEqual(r.peringatan, ["Tanggal berakhir ikut berubah menjadi 11 Mei 2027."]);
    const data = await bacaProgram(poin);
    assert.deepEqual([data.poin.abstrakHari, data.berakhir.toMillis()], [30, batasBerakhirMinimalMs("2027-04-11", 30)]);
  });

  test("kuota bimbel: 301, negatif, dan desimal ditolak; 1 dan 300 diterima; 0 pada draf disimpan null", async () => {
    await ditolak({ kuota: 301 }, PESAN_KUOTA);
    await ditolak({ kuota: 1000 }, PESAN_KUOTA);
    await ditolak({ kuota: -1 }, /kuota/); // ditolak skema masukan (bukan bilangan 0 ke atas)
    await ditolak({ kuota: 12.5 }, /kuota/); // ditolak skema masukan (bukan bilangan bulat)
    for (const kuota of [1, 300]) {
      sah("simpan", await simpan(admin, { programId: id, perubahan: { kuota } }));
      assert.equal((await bacaProgram(id)).kuota, kuota);
    }
    sah("simpan", await simpan(admin, { programId: id, perubahan: { kuota: 0 } }));
    assert.equal((await bacaProgram(id)).kuota, null);
  });

  test("kuota saat terbit: null, 0, dan di atas 300 ditolak; seminar tetap boleh 0 (tanpa batas)", async () => {
    const draf = await semaiProgram(idBaru("kuota-terbit"), { kuota: null });
    for (const kuota of [null, 0, 301]) {
      await harapkan(simpan(admin, { programId: draf, perubahan: { status: "terbit", kuota } }), "invalid-argument", PESAN_KUOTA, String(kuota));
    }
    await harapkan(simpan(admin, { programId: draf, perubahan: { status: "terbit" } }), "invalid-argument", diLangkahPendaftaran(PESAN_KUOTA), "tanpa kuota");
    assert.equal((await bacaProgram(draf)).status, "draf");

    const seminar = await semaiProgram(idBaru("kuota-seminar"), { status: "draf", kuota: 0 }, SEMINAR_LAMA);
    sah("simpan", await simpan(admin, { programId: seminar, perubahan: { status: "terbit" } }));
    const data = await bacaProgram(seminar);
    assert.equal(data.status, "terbit");
    assert.equal(data.kuota, 0);
  });

  test("bimbel terbit tidak boleh dikosongkan kuotanya", async () => {
    const terbit = await programSiap("kuota-kosong", { status: "terbit", kuota: 150 });
    await harapkan(simpan(admin, { programId: terbit, perubahan: { kuota: null } }), "invalid-argument", PESAN_KUOTA);
    await harapkan(simpan(admin, { programId: terbit, perubahan: { kuota: 0 } }), "invalid-argument", PESAN_KUOTA);
    assert.equal((await bacaProgram(terbit)).kuota, 150);
  });

  test("kuota staf wajib begitu buka dan tutupnya terisi: terbit ditolak, kesiapan menyebutnya sebagai penghalang; tanpa tanggal boleh kosong (A-209)", async () => {
    const siap = await programSiap("kuota-staf", { kuota: 100 });
    const tentor = (ubah) => ({ pendaftaran: pendaftaranMs({ tentor: { ...pendaftaranMs().tentor, ...ubah } }) });
    sah("simpan", await simpan(admin, { programId: siap, perubahan: tentor({ kuota: null }) }));
    const pesan = "Kuota tentor harus bilangan bulat 1 sampai 300.";
    const blokir = (await aksi(admin, "kesiapan", { programId: siap })).blokir;
    assert.deepEqual(blokir, [{ kode: "kuotaTentor", pesan, langkah: "pendaftaran" }]);
    await harapkan(simpan(admin, { programId: siap, perubahan: { status: "terbit" } }), "invalid-argument", diLangkahPendaftaran(pesan));
    assert.equal((await bacaProgram(siap)).status, "draf");

    sah("simpan", await simpan(admin, { programId: siap, perubahan: { status: "terbit", ...tentor({ kuota: null, buka: null, tutup: null }) } }));
    assert.equal((await bacaProgram(siap)).status, "terbit");
    await harapkan(simpan(admin, { programId: siap, perubahan: tentor({ kuota: null }) }), "invalid-argument", pesan);
  });

  test("kuota yang diturunkan di bawah jumlah pendaftar tersimpan dengan satu peringatan, dan tidak diulang pada simpanan berikutnya (A-209)", async () => {
    const terbit = await programSiap("kuota-turun", { status: "terbit", kuota: 30, jumlahPendaftar: 5 });
    const r = await simpan(admin, { programId: terbit, perubahan: { kuota: 2 } });
    sah("simpan", r);
    assert.deepEqual(r.peringatan, ["Kuota peserta 2, padahal sudah ada 5 pendaftar. Pendaftaran peserta tertutup sampai kuotanya dinaikkan."]);
    assert.equal((await bacaProgram(terbit)).kuota, 2);
    assert.deepEqual((await simpan(admin, { programId: terbit, perubahan: { deskripsi: "x" } })).peringatan, []);
    assert.deepEqual((await simpan(admin, { programId: terbit, perubahan: { kuota: 5 } })).peringatan, []);
  });

  test("struktur: batas pertemuan 100 dan fase tumpang tindih ditolak dengan pesan periksaStruktur", async () => {
    const mapel = (n) => Array.from({ length: n }, (_, i) => ({ id: `m${i + 1}`, nama: `Mapel ${i + 1}`, singkatan: `M${i + 1}` }));
    const fase = (n) => Array.from({ length: n }, (_, i) => ({ no: i + 1, nama: `Fase ${i + 1}`, mulai: `2027-0${i + 1}-01`, selesai: `2027-0${i + 1}-10` }));
    await ditolak({ kelas: ["A", "B", "C", "D"], mapel: mapel(5), fase: fase(6), berakhir: null }, "Kelas x mapel x fase menghasilkan 120 pertemuan; maksimal 100. Kurangi kelas, mapel, atau fase.");
    await ditolak({ fase: [FASE_3[0], { ...FASE_3[1], mulai: "2027-03-14" }, FASE_3[2]] }, /tumpang tindih/);
    await ditolak({ kelas: [] , fase: [{ no: 2, nama: "F", mulai: "2027-03-01", selesai: "2027-03-02" }] }, /nomor harus 1/);
  });
});

// ----------------------------------------------------------------------------- (e) struktur sesudah pertemuan dibuat

describe("simpan: struktur sesudah pertemuan dibuat", () => {
  const SINKRON = /^Struktur berubah setelah pertemuan dibuat\./;
  const dataPertemuan = {
    "jadwal (mulai dan selesai)": [(id) => `program/${id}/pertemuan/B_pu_1`, () => ({ mulai: Timestamp.fromMillis(wib("2027-03-01", 8)), selesai: Timestamp.fromMillis(wib("2027-03-01", 10)) }), { mulai: null, selesai: null }],
    "rekaman": [(id) => `program/${id}/pertemuan/B_pu_1`, () => ({ linkRekaman: "https://youtu.be/abc" }), { linkRekaman: "" }],
    "catatan": [(id) => `program/${id}/pertemuan/B_pu_1`, () => ({ catatan: "Catatan tentor" }), { catatan: "" }],
    "absen pernah dibuka": [(id) => `program/${id}/pertemuan/B_pu_1`, () => ({ absenDibuka: true, absenSampai: Timestamp.fromMillis(Date.now() + JAM), bukaKe: 1 }), { absenDibuka: false, absenSampai: null, bukaKe: 0 }],
    "bukaKe saja": [(id) => `program/${id}/pertemuan/B_pu_1`, () => ({ bukaKe: 2 }), { bukaKe: 0 }],
    "tautan Meet": [
      (id) => `program/${id}/meet/B_pu_1`,
      () => ({ tautan: "https://meet.google.com/abc-defg-hij", diperbarui: Timestamp.now(), diperbaruiOleh: "uid-fasil-1" }),
      null,
    ],
    "materi": [
      (id) => `program/${id}/materi/B_pu_1_1`,
      () => ({ pertemuanId: "B_pu_1", jenis: "tautan", judul: "Materi", url: "https://contoh.id/a", penulisUid: "uid-tentor-1", dibuat: Timestamp.now(), diperbarui: Timestamp.now() }),
      null,
    ],
    "absen peserta": [
      (id) => `program/${id}/absen/B_pu_1_uid-peserta-2`,
      (id) => ({ uid: "uid-peserta-2", programId: id, pertemuanId: "B_pu_1", mapel: "pu", fase: 1, kelasAsal: "B", kelasPertemuan: "B", lintasKelas: false, waktu: Timestamp.now(), poinDasar: 10, poinBonus: 0 }),
      null,
    ],
    "abstrak": [
      (id) => `program/${id}/abstrak/B_pu_1_uid-peserta-2`,
      () => ({ uid: "uid-peserta-2", pertemuanId: "B_pu_1", teks: "Ringkasan", tautan: "", status: "diajukan", catatan: "", poin: 0, dibuat: Timestamp.now(), ditinjauOlehUid: null, ditinjauPada: null }),
      null,
    ],
  };

  for (const [nama, [jalur, isi, pulih]] of Object.entries(dataPertemuan)) {
    test(`kelas yang pertemuannya punya ${nama} tidak bisa dihapus; setelah dikosongkan boleh`, async () => {
      const id = await programSiap("struktur-tahan");
      await tulis(jalur(id), isi(id));
      const sebelum = await bacaProgram(id);
      await harapkan(simpan(admin, { programId: id, perubahan: { kelas: ["A"] } }), "failed-precondition", "Kelas B tidak bisa dihapus karena sudah punya data.");
      assert.deepEqual(await bacaProgram(id), sebelum, "program tidak berubah");
      assert.equal((await bacaDok(id, "pertemuan")).length, 42, "pertemuan tidak tersentuh");

      if (pulih === null) await hapus(jalur(id));
      else await tulis(jalur(id), pulih);
      const r = await simpan(admin, { programId: id, perubahan: { kelas: ["A"] } });
      sah("simpan", r);
      assert.deepEqual((await bacaProgram(id)).kelas, ["A"]);
    });
  }

  test("kelas kosong boleh dihapus; dokumen pertemuan belum diubah dan keluar peringatan sinkronisasi; buatPertemuan menuntaskan", async () => {
    const id = await programSiap("struktur-kosong");
    const r = await simpan(admin, { programId: id, perubahan: { kelas: ["A"] } });
    sah("simpan", r);
    assert.equal(r.peringatan.length, 1);
    assert.match(r.peringatan[0], SINKRON);
    assert.deepEqual((await bacaProgram(id)).kelas, ["A"]);
    assert.equal((await bacaDok(id, "pertemuan")).length, 42, "pertemuan tidak dihapus otomatis");
    assert.equal((await bacaProgram(id)).pertemuanDibuat, true, "penanda tidak disentuh");

    assert.deepEqual(await aksi(admin, "buatPertemuan", { programId: id }), { dibuat: 0, ada: 21, dihapus: 21, peringatan: [] });
    assert.equal((await bacaDok(id, "pertemuan")).length, 21);
    assert.equal((await bacaDok(id, "slot")).length, 7);
  });

  test("struktur boleh bertambah: kelas C dan fase 4 diterima dengan peringatan; buatPertemuan membuat dokumen barunya", async () => {
    const id = await programSiap("struktur-tambah");
    const fase4 = { no: 4, nama: "Fase 4", mulai: "2027-04-12", selesai: "2027-04-18" };
    const r = await simpan(admin, { programId: id, perubahan: { kelas: ["A", "B", "C"], fase: [...FASE_3, fase4], berakhir: Date.parse("2027-05-30T00:00:00Z") } });
    sah("simpan", r);
    assert.match(r.peringatan[0], SINKRON);
    const data = await bacaProgram(id);
    assert.deepEqual(data.kelas, ["A", "B", "C"]);
    assert.equal(data.fase.length, 4);
    assert.deepEqual(await aksi(admin, "buatPertemuan", { programId: id }), { dibuat: 84 - 42, ada: 42, dihapus: 0, peringatan: [] });
  });

  test("mapel dan fase yang sudah punya data tidak bisa dihapus (pesan menyebut mapel atau fase)", async () => {
    const id = await programSiap("struktur-mapel");
    await tulis(`program/${id}/pertemuan/A_pk_2`, { catatan: "Catatan pk" });
    await tulis(`program/${id}/pertemuan/B_pu_3`, { linkRekaman: "https://drive.google.com/file/d/abc" });
    const mapelTanpaPk = (await bacaProgram(id)).mapel.filter((m) => m.id !== "pk");
    await harapkan(simpan(admin, { programId: id, perubahan: { mapel: mapelTanpaPk } }), "failed-precondition", "Mapel pk tidak bisa dihapus karena sudah punya data.");
    await harapkan(simpan(admin, { programId: id, perubahan: { fase: FASE_3.slice(0, 2), berakhir: null } }), "failed-precondition", "Fase 3 tidak bisa dihapus karena sudah punya data.");
    // beberapa sekaligus: galat dilaporkan berurutan kelas, mapel, fase (B_pu_3 milik kelas B, jadi kelas B yang pertama)
    await harapkan(
      simpan(admin, { programId: id, perubahan: { kelas: ["A"], mapel: mapelTanpaPk, fase: FASE_3.slice(0, 2), berakhir: null } }),
      "failed-precondition",
      "Kelas B tidak bisa dihapus karena sudah punya data.",
    );
    assert.deepEqual((await bacaProgram(id)).kelas, ["A", "B"]);
  });

  test("mapel dan fase kosong boleh dihapus bersama; dokumen yang tidak ada dianggap kosong", async () => {
    const id = await programSiap("struktur-mapel-kosong");
    await hapus(`program/${id}/pertemuan/A_pm_3`); // belum disinkronkan atau sudah hilang: tetap kosong
    const dasar = await bacaProgram(id);
    const r = await simpan(admin, { programId: id, perubahan: { mapel: dasar.mapel.slice(0, 6), fase: FASE_3.slice(0, 2), berakhir: null } });
    sah("simpan", r);
    assert.match(r.peringatan[0], SINKRON);
    const data = await bacaProgram(id);
    assert.equal(data.mapel.length, 6);
    assert.equal(data.fase.length, 2);
    assert.equal(data.berakhir, null);
  });

  test("fase di tengah: isi fase itu atau sesudahnya menahan penghapusannya dan pesannya menyebut fase yang dihapus; semua kosong boleh", async () => {
    const PESAN = "Fase 2 tidak bisa dihapus atau dipindah karena fase itu atau sesudahnya sudah punya data.";
    const id = await programSiap("struktur-fase-tengah");
    const tanpaFase2 = [FASE_3[0], { ...FASE_3[2], no: 2 }];
    const fase4 = { nama: "Fase 4", mulai: "2027-04-12", selesai: "2027-04-18" };
    const kirim = (fase) => simpan(admin, { programId: id, perubahan: { fase, berakhir: null } });
    const sebelum = await bacaProgram(id);

    // Fase 2 hanya berisi materi: tanpa jadwal pun tidak boleh menjadi milik fase lain.
    const materi = `program/${id}/materi/A_pu_2_1`;
    await tulis(materi, { pertemuanId: "A_pu_2", jenis: "tautan", judul: "Materi", url: "https://contoh.id/a", penulisUid: "uid-tentor-1", dibuat: Timestamp.now(), diperbarui: Timestamp.now() });
    await harapkan(kirim(tanpaFase2), "failed-precondition", PESAN, "fase 2 berisi materi");
    await harapkan(kirim([...tanpaFase2, { no: 3, ...fase4 }]), "failed-precondition", PESAN, "hapus lalu tambah: jumlah fase tetap");
    await hapus(materi);

    // Fase 2 kosong tetapi fase 3 berjadwal.
    await tulis(`program/${id}/pertemuan/B_pu_3`, { mulai: Timestamp.fromMillis(wib("2027-04-01", 8)), selesai: Timestamp.fromMillis(wib("2027-04-01", 10)) });
    await harapkan(kirim(tanpaFase2), "failed-precondition", PESAN, "fase 3 berjadwal");
    assert.deepEqual(await bacaProgram(id), sebelum, "program tidak berubah");

    // Isi fase 1 tidak menahan: hanya fase yang dihapus dan sesudahnya yang diperiksa.
    await tulis(`program/${id}/pertemuan/B_pu_3`, { mulai: null, selesai: null });
    await tulis(`program/${id}/pertemuan/A_pu_1`, { catatan: "Catatan tentor" });
    const r = await kirim(tanpaFase2);
    sah("simpan", r);
    assert.deepEqual((await bacaProgram(id)).fase, tanpaFase2);
  });

  test("sebelum pertemuanDibuat struktur bebas berubah", async () => {
    const id = await semaiProgram(idBaru("struktur-bebas"));
    await tulis(`program/${id}/pertemuan/B_pu_1`, { catatan: "ada isi tetapi belum ditandai" });
    const r = await simpan(admin, { programId: id, perubahan: { kelas: ["A"] } });
    sah("simpan", r);
    assert.deepEqual(r.peringatan, []);
    assert.deepEqual((await bacaProgram(id)).kelas, ["A"]);
  });

  // ------------------------------------------------------------------------- kelas dan mapel yang masih berpenghuni
  // (tinjauan independen, temuan 1): kelas dibagi sebelum jadwal diisi, jadi semua pertemuannya "kosong", tetapi pendaftar,
  // keanggotaan, atau skor masih menunjuk kelas itu; mapel yang slotnya masih berstaf juga tidak boleh hilang.
  const PESAN_KELAS_B = "Kelas B tidak bisa dihapus karena sudah punya data.";
  const PESAN_MAPEL_PK = "Mapel pk tidak bisa dihapus karena sudah punya tim pengajar.";
  const ORANG_KELAS_B = {
    pendaftar: (uid, pid) => [`program/${pid}/pendaftar/${uid}`, { uid, programId: pid, jenis: "bimbel", peran: "peserta", status: "diterima", kelas: "B" }],
    keanggotaan: (uid, pid) => [`keanggotaan/${uid}`, { uid, programId: pid, peran: "peserta", status: "diterima", kelas: "B", mapel: [], nama: "Siti Aminah" }],
    skor: (uid, pid) => [`program/${pid}/skor/${uid}`, { uid, nama: "Siti A.", kelas: "B", poin: 0, hadir: 0, lintas: 0, bonus: 0, abstrak: 0, koreksi: 0 }],
  };
  const tanpaMapel = async (id, hapusId) => (await bacaProgram(id)).mapel.filter((m) => m.id !== hapusId);
  const KOSONGKAN_SLOT = { tentor: [], tentorUid: [], fasilitator: [], fasilitatorUid: [] };

  for (const tempat of Object.keys(ORANG_KELAS_B)) {
    test(`kelas yang masih punya peserta berkelas (${tempat}) tidak bisa dihapus walau semua pertemuannya kosong; kelas lain bebas; sesudah orangnya pergi boleh`, async () => {
      const id = await programSiap(`struktur-orang-${tempat}`);
      const [jalur, isi] = ORANG_KELAS_B[tempat](`uid-b-${tempat}-${id}`, id);
      await tulis(jalur, isi);
      const sebelum = await bacaProgram(id);
      await harapkan(simpan(admin, { programId: id, perubahan: { kelas: ["A"] } }), "failed-precondition", PESAN_KELAS_B);
      assert.deepEqual(await bacaProgram(id), sebelum, "program tidak berubah");
      assert.equal((await bacaDok(id, "pertemuan")).length, 42, "pertemuan tidak tersentuh");

      // kelas A tanpa orang boleh dibuang; kelas B yang berpenghuni tetap
      sah("simpan", await simpan(admin, { programId: id, perubahan: { kelas: ["B"] } }));
      assert.deepEqual((await bacaProgram(id)).kelas, ["B"]);
      await harapkan(simpan(admin, { programId: id, perubahan: { kelas: [] } }), "failed-precondition", PESAN_KELAS_B);

      // orangnya pergi: kelas B boleh dibuang
      await hapus(jalur);
      sah("simpan", await simpan(admin, { programId: id, perubahan: { kelas: [] } }));
      assert.deepEqual((await bacaProgram(id)).kelas, []);
    });
  }

  test("pemeriksaan kelas tidak bergantung pada pertemuanDibuat: program yang belum ditandai pun menolak; tanpa orang tetap bebas", async () => {
    const id = await semaiProgram(idBaru("struktur-orang-bebas"));
    assert.equal((await bacaProgram(id)).pertemuanDibuat, false);
    const [jalur, isi] = ORANG_KELAS_B.pendaftar(`uid-b-bebas-${id}`, id);
    await tulis(jalur, isi);
    await harapkan(simpan(admin, { programId: id, perubahan: { kelas: ["A"] } }), "failed-precondition", PESAN_KELAS_B);
    assert.deepEqual((await bacaProgram(id)).kelas, ["A", "B"]);
    await hapus(jalur);
    sah("simpan", await simpan(admin, { programId: id, perubahan: { kelas: ["A"] } }));
  });

  test("keanggotaan atau skor kelas B milik program LAIN tidak menahan kelas B di program ini", async () => {
    const id = await programSiap("struktur-orang-lain");
    const lain = await programSiap("struktur-orang-lain-b");
    const uid = `uid-b-lain-${id}`;
    await tulis(...ORANG_KELAS_B.keanggotaan(uid, lain));
    await tulis(...ORANG_KELAS_B.pendaftar(uid, lain));
    await tulis(...ORANG_KELAS_B.skor(uid, lain));
    sah("simpan", await simpan(admin, { programId: id, perubahan: { kelas: ["A"] } }));
    assert.deepEqual((await bacaProgram(id)).kelas, ["A"]);
    assert.deepEqual((await bacaProgram(lain)).kelas, ["A", "B"], "program lain tidak tersentuh");
  });

  test("kelas yang dibuang bersama kelas lain: satu kelas berpenghuni menahan seluruh perubahan", async () => {
    const id = await programSiap("struktur-orang-dua");
    await tulis(...ORANG_KELAS_B.pendaftar(`uid-b-dua-${id}`, id));
    const sebelum = await bacaProgram(id);
    await harapkan(simpan(admin, { programId: id, perubahan: { kelas: [], deskripsi: "ikut berubah?" } }), "failed-precondition", PESAN_KELAS_B);
    assert.deepEqual(await bacaProgram(id), sebelum, "deskripsi tidak ikut tersimpan");
  });

  test("mapel yang slotnya masih berstaf tidak bisa dihapus (tentor atau fasilitator); sesudah staf dikeluarkan boleh", async () => {
    const id = await programSiap("struktur-mapel-staf");
    const mapelBaru = await tanpaMapel(id, "pk");
    for (const [bidang, bidangUid, nama] of [
      ["tentor", "tentorUid", "Tentor Contoh"],
      ["fasilitator", "fasilitatorUid", "Fasilitator Contoh"],
    ]) {
      await tulis(`program/${id}/slot/B_pk`, { [bidang]: [{ uid: "uid-staf-1", nama }], [bidangUid]: ["uid-staf-1"] });
      const sebelum = await bacaProgram(id);
      await harapkan(simpan(admin, { programId: id, perubahan: { mapel: mapelBaru } }), "failed-precondition", PESAN_MAPEL_PK, bidang);
      assert.deepEqual(await bacaProgram(id), sebelum, `${bidang}: program tidak berubah`);
      await tulis(`program/${id}/slot/B_pk`, KOSONGKAN_SLOT);
    }
    const r = await simpan(admin, { programId: id, perubahan: { mapel: mapelBaru } });
    sah("simpan", r);
    assert.equal((await bacaProgram(id)).mapel.length, 6);
  });

  test("staf di slot mapel lain tidak menghalangi penghapusan mapel yang kosong; slot yang tidak ada dianggap kosong", async () => {
    const id = await programSiap("struktur-mapel-staf-lain");
    await tulis(`program/${id}/slot/A_pu`, { tentor: [{ uid: "uid-staf-2", nama: "Tentor Contoh" }], tentorUid: ["uid-staf-2"] });
    await hapus(`program/${id}/slot/B_pm`);
    const r = await simpan(admin, { programId: id, perubahan: { mapel: await tanpaMapel(id, "pm") } });
    sah("simpan", r);
    assert.equal((await bacaProgram(id)).mapel.length, 6);
  });

  test("mapel berstaf tetap ditolak walau pertemuanDibuat masih false (slot sisa sinkronisasi); urutan: kelas lebih dulu daripada mapel", async () => {
    const id = await semaiProgram(idBaru("struktur-mapel-staf-bebas"));
    await tulis(`program/${id}/slot/A_pk`, { kelas: "A", mapel: "pk", tentor: [{ uid: "uid-staf-3", nama: "Tentor Contoh" }], tentorUid: ["uid-staf-3"], fasilitator: [], fasilitatorUid: [] });
    const mapelBaru = await tanpaMapel(id, "pk");
    await harapkan(simpan(admin, { programId: id, perubahan: { mapel: mapelBaru } }), "failed-precondition", PESAN_MAPEL_PK);
    await tulis(...ORANG_KELAS_B.pendaftar(`uid-b-urut-${id}`, id));
    await harapkan(simpan(admin, { programId: id, perubahan: { kelas: ["A"], mapel: mapelBaru } }), "failed-precondition", PESAN_KELAS_B);
    assert.equal((await bacaProgram(id)).mapel.length, 7);
  });

  test("kelas yang slotnya masih berstaf tidak bisa dihapus (tentor atau fasilitator); slotnya kosong boleh; urutan: kelas berpenghuni, kelas berstaf, mapel berstaf", async () => {
    const PESAN_KELAS_STAF = "Kelas B tidak bisa dihapus karena sudah punya tim pengajar.";
    const id = await programSiap("struktur-kelas-staf");
    const hapusB = (lain = {}) => simpan(admin, { programId: id, perubahan: { kelas: ["A"], ...lain } });
    for (const [bidang, bidangUid] of [["tentor", "tentorUid"], ["fasilitator", "fasilitatorUid"]]) {
      await tulis(`program/${id}/slot/B_pu`, { [bidang]: [{ uid: "uid-staf-4", nama: "Staf Contoh" }], [bidangUid]: ["uid-staf-4"] });
      const sebelum = await bacaProgram(id);
      await harapkan(hapusB(), "failed-precondition", PESAN_KELAS_STAF, bidang);
      assert.deepEqual(await bacaProgram(id), sebelum, `${bidang}: program tidak berubah`);
      await tulis(`program/${id}/slot/B_pu`, KOSONGKAN_SLOT);
    }

    // Slot lama tanpa kolom kelas dan mapel: keduanya dibaca dari id slot.
    await tulis(`program/${id}/slot/B_pk`, { ...KOSONGKAN_SLOT, tentor: [{ uid: "uid-staf-5", nama: "Staf Contoh" }], tentorUid: ["uid-staf-5"] }, false);
    const mapelBaru = await tanpaMapel(id, "pk");
    await harapkan(simpan(admin, { programId: id, perubahan: { mapel: mapelBaru } }), "failed-precondition", PESAN_MAPEL_PK);
    await harapkan(hapusB({ mapel: mapelBaru }), "failed-precondition", PESAN_KELAS_STAF, "kelas berstaf sebelum mapel berstaf");
    const [jalur, isi] = ORANG_KELAS_B.pendaftar(`uid-b-staf-${id}`, id);
    await tulis(jalur, isi);
    await harapkan(hapusB({ mapel: mapelBaru }), "failed-precondition", PESAN_KELAS_B, "kelas berpenghuni paling dulu");

    // Orang dan stafnya pergi; staf di kelas lain tidak menahan.
    await hapus(jalur);
    await tulis(`program/${id}/slot/B_pk`, KOSONGKAN_SLOT);
    await tulis(`program/${id}/slot/A_pu`, { tentor: [{ uid: "uid-staf-6", nama: "Staf Contoh" }], tentorUid: ["uid-staf-6"] });
    sah("simpan", await hapusB());
    assert.deepEqual((await bacaProgram(id)).kelas, ["A"]);
  });

  test("mapel yang dibuang tetapi masih dipilih pendaftar: tersimpan dengan peringatan, sebelum dan sesudah pertemuan dibuat; tanpa pemilih tanpa peringatan", async () => {
    const PILIHAN = (m) => `Mapel ${m} masih dipilih sebagian pendaftar. Pilihan mereka tidak dikenali lagi.`;
    const id = await semaiProgram(idBaru("struktur-pilihan"));
    const uid = `uid-pilih-${id}`;
    await tulis(`program/${id}/pendaftar/${uid}`, { uid, programId: id, jenis: "bimbel", peran: "tentor", status: "menunggu", kelas: null, data: { pilihanMapel: ["pk", "pm"] } });
    const buang = async (mapel) => {
      const r = await simpan(admin, { programId: id, perubahan: { mapel: await tanpaMapel(id, mapel) } });
      sah("simpan", r);
      return r.peringatan;
    };
    assert.deepEqual(await buang("pu"), [], "tidak ada yang memilih pu");
    assert.deepEqual(await buang("pk"), [PILIHAN("pk")]);
    await aksi(admin, "buatPertemuan", { programId: id });
    const sesudah = await buang("pm");
    assert.equal(sesudah[0], PILIHAN("pm"));
    assert.match(sesudah[1], SINKRON);
    assert.equal(sesudah.length, 2);
    assert.deepEqual((await bacaProgram(id)).mapel.map((m) => m.id), ["ppu", "pbm", "lbi", "lbe"]);
  });

  test("perubahan tanggal fase yang membuat pertemuan terjadwal di luar rentang baru memberi peringatan; jadwal tidak diubah", async () => {
    const id = await programSiap("fase-jadwal");
    const jadwal = [
      item("A_pu_1", wib("2027-03-01", 8), wib("2027-03-01", 10)),
      item("B_pu_1", wib("2027-03-03", 8), wib("2027-03-03", 10)),
      item("A_pk_1", wib("2027-03-10", 8), wib("2027-03-10", 10)),
      item("A_pu_2", wib("2027-03-16", 8), wib("2027-03-16", 10)),
    ];
    await aksi(admin, "aturJadwal", { programId: id, pertemuan: jadwal });
    const pertemuanSebelum = await bacaDok(id, "pertemuan");

    const faseBaru = FASE_3.map((f, i) => (i === 0 ? { ...f, mulai: "2027-03-05" } : f));
    const r = await simpan(admin, { programId: id, perubahan: { fase: faseBaru } });
    sah("simpan", r);
    assert.deepEqual(r.peringatan, ["2 pertemuan terjadwal di luar rentang fase yang baru: A_pu_1, B_pu_1. Jadwal tidak diubah otomatis."]);
    assert.deepEqual(await bacaDok(id, "pertemuan"), pertemuanSebelum, "pertemuan tidak berubah");

    // kirim lagi fase yang sama: tidak ada pertemuan yang baru menjadi di luar rentang
    const ulang = await simpan(admin, { programId: id, perubahan: { fase: faseBaru } });
    assert.deepEqual(ulang.peringatan, []);
    // fase dimundurkan lagi: jadwal kembali di dalam rentang, tanpa peringatan
    const pulih = await simpan(admin, { programId: id, perubahan: { fase: FASE_3 } });
    assert.deepEqual(pulih.peringatan, []);
  });

  test("berakhir buatan admin dibiarkan saat fase berubah dan keluar peringatan; berakhir bawaan ikut dihitung ulang", async () => {
    const buatan = await semaiProgram(idBaru("fase-berakhir-buatan")); // fixture: berakhir 2027-04-26 00:00 UTC
    const faseMaju = FASE_3.map((f, i) => (i === 2 ? { ...f, selesai: "2027-04-04" } : f));
    const r = await simpan(admin, { programId: buatan, perubahan: { fase: faseMaju } });
    sah("simpan", r);
    assert.deepEqual(r.peringatan, ["Tanggal fase berubah, tetapi tanggal berakhir tetap 26 April 2027. Periksa kembali."]);
    assert.equal((await bacaProgram(buatan)).berakhir.toMillis(), Date.parse("2027-04-26T00:00:00Z"));

    const bawaan = await semaiProgram(idBaru("fase-berakhir-bawaan"), { berakhir: Timestamp.fromMillis(BATAS_BERAKHIR) });
    const r2 = await simpan(admin, { programId: bawaan, perubahan: { fase: faseMaju } });
    sah("simpan", r2);
    assert.deepEqual(r2.peringatan, ["Tanggal berakhir ikut berubah menjadi 18 April 2027."]);
    assert.equal((await bacaProgram(bawaan)).berakhir.toMillis(), batasBerakhirMinimalMs("2027-04-04", 14));
  });
});

describe("simpan: judul bawaan pertemuan mengikuti nama fase dan singkatan mapel (A-206)", () => {
  const JUDUL_IKUT = (n) => `${n} judul pertemuan ikut diperbarui mengikuti nama baru.`;
  const petaPertemuan = async (id) => Object.fromEntries((await bacaDok(id, "pertemuan")).map((p) => [p.id, p]));

  /** Judul pertemuan yang diperiksa `berubah(p)` menjadi `judulBaru(p)`; semua dokumen lain dan kolom lain tetap. */
  async function periksaJudul(id, sebelum, berubah, judulBaru) {
    const sesudah = await petaPertemuan(id);
    assert.deepEqual(Object.keys(sesudah), Object.keys(sebelum));
    for (const [pid, lama] of Object.entries(sebelum)) {
      const kini = sesudah[pid];
      if (!berubah(lama)) {
        assert.deepEqual(kini, lama, `${pid} tidak boleh ditulis`);
        continue;
      }
      assert.equal(kini.judul, judulBaru(lama), pid);
      assert.equal(kini.diperbaruiOleh, admin.uid, pid);
      assert.ok(kini.diperbarui.toMillis() > lama.diperbarui.toMillis(), `${pid}: diperbarui maju`);
      const lain = ({ judul: _j, diperbarui: _d, diperbaruiOleh: _o, ...sisa }) => sisa;
      assert.deepEqual(lain(kini), lain(lama), `${pid}: kolom lain tetap`);
    }
  }

  test("nama fase diganti: judul bawaan fase itu ikut; judul buatan admin dan fase lain tetap; peringatan menyebut jumlahnya", async () => {
    const id = await programSiap("judul-fase");
    await tulis(`program/${id}/pertemuan/A_pu_2`, { judul: "Latihan soal PU" });
    const sebelum = await petaPertemuan(id);
    const r = await simpan(admin, { programId: id, perubahan: { fase: FASE_3.map((f) => (f.no === 2 ? { ...f, nama: "Pendalaman" } : f)) } });
    sah("simpan", r);
    assert.deepEqual(r.peringatan, [JUDUL_IKUT(13)]);
    await periksaJudul(id, sebelum, (p) => p.fase === 2 && p.id !== "A_pu_2", (p) => p.judul.replace("Fase 2", "Pendalaman"));
    assert.equal((await petaPertemuan(id)).A_pk_2.judul, "PK Pendalaman Kelas A");
  });

  test("singkatan mapel diganti: judul bawaan mapel itu ikut, juga pertemuan yang sudah berjadwal", async () => {
    const id = await programSiap("judul-mapel");
    await tulis(`program/${id}/pertemuan/B_pk_1`, { mulai: Timestamp.fromMillis(wib("2027-03-01", 8)), selesai: Timestamp.fromMillis(wib("2027-03-01", 10)) });
    const sebelum = await petaPertemuan(id);
    const mapel = (await bacaProgram(id)).mapel.map((m) => (m.id === "pk" ? { ...m, singkatan: "KUANTI" } : m));
    const r = await simpan(admin, { programId: id, perubahan: { mapel } });
    sah("simpan", r);
    assert.deepEqual(r.peringatan, [JUDUL_IKUT(6)]);
    await periksaJudul(id, sebelum, (p) => p.mapel === "pk", (p) => p.judul.replace("PK ", "KUANTI "));
  });

  test("nama tidak berubah (struktur sama, nama panjang mapel, atau tanggal fase saja): tidak ada pertemuan yang ditulis", async () => {
    const id = await programSiap("judul-tetap");
    const sebelum = await petaPertemuan(id);
    const { mapel } = await bacaProgram(id);
    for (const perubahan of [
      { mapel, fase: FASE_3 },
      { mapel: mapel.map((m) => (m.id === "pk" ? { ...m, nama: "Kuantitatif" } : m)) },
      { fase: FASE_3.map((f) => (f.no === 1 ? { ...f, mulai: "2027-03-02" } : f)) },
    ]) {
      const r = await simpan(admin, { programId: id, perubahan });
      assert.deepEqual(r.peringatan, [], JSON.stringify(Object.keys(perubahan)));
      assert.deepEqual(await petaPertemuan(id), sebelum);
    }
  });

  test("fase tengah yang semuanya kosong dihapus: judul mengikuti nama baru nomornya; dokumen fase terakhir menunggu diselaraskan", async () => {
    const id = await programSiap("judul-fase-tengah");
    const sebelum = await petaPertemuan(id);
    const r = await simpan(admin, { programId: id, perubahan: { fase: [FASE_3[0], { ...FASE_3[2], no: 2 }], berakhir: null } });
    sah("simpan", r);
    assert.ok(r.peringatan.includes(JUDUL_IKUT(14)), JSON.stringify(r.peringatan));
    await periksaJudul(id, sebelum, (p) => p.fase === 2, (p) => p.judul.replace("Fase 2", "Fase 3"));
  });

  test("fase kosong dihapus lalu ditambah lagi dengan nama lain sebelum diselaraskan: dokumen sisanya memakai judul baru", async () => {
    const id = await programSiap("judul-fase-ulang");
    await tulis(`program/${id}/pertemuan/A_pu_3`, { judul: "Latihan soal PU" });
    await simpan(admin, { programId: id, perubahan: { fase: FASE_3.slice(0, 2), berakhir: null } });
    // Materi yang menyusul di dokumen sisa: pertemuannya tidak kosong lagi, jadi judulnya tidak disentuh.
    await tulis(`program/${id}/materi/B_pu_3_1`, { pertemuanId: "B_pu_3", jenis: "tautan", judul: "Materi", url: "https://contoh.id/a", penulisUid: "uid-tentor-1", dibuat: Timestamp.now(), diperbarui: Timestamp.now() });
    const sebelum = await petaPertemuan(id);
    assert.equal(Object.keys(sebelum).length, 42, "belum diselaraskan: dokumen fase 3 masih ada");

    const r = await simpan(admin, { programId: id, perubahan: { fase: [...FASE_3.slice(0, 2), { ...FASE_3[2], nama: "Simulasi" }], berakhir: null } });
    sah("simpan", r);
    assert.ok(r.peringatan.includes(JUDUL_IKUT(13)), JSON.stringify(r.peringatan));
    const nama = Object.fromEntries((await bacaProgram(id)).mapel.map((m) => [m.id, m.singkatan]));
    await periksaJudul(id, sebelum, (p) => p.fase === 3 && p.id !== "B_pu_3", (p) => `${nama[p.mapel]} Simulasi Kelas ${p.kelas}`);

    const selaras = await aksi(admin, "buatPertemuan", { programId: id });
    assert.deepEqual([selaras.dibuat, selaras.ada, selaras.dihapus], [0, 42, 0]);
    assert.equal((await petaPertemuan(id)).A_pu_3.judul, "PU Simulasi Kelas A");
  });

  test("mapel kosong dihapus lalu ditambah lagi dengan singkatan lain sebelum diselaraskan: dokumen sisanya memakai judul baru", async () => {
    const id = await programSiap("judul-mapel-ulang");
    const { mapel } = await bacaProgram(id);
    await simpan(admin, { programId: id, perubahan: { mapel: mapel.filter((m) => m.id !== "pk") } });
    const sebelum = await petaPertemuan(id);
    const r = await simpan(admin, { programId: id, perubahan: { mapel: mapel.map((m) => (m.id === "pk" ? { ...m, singkatan: "KUANTI" } : m)) } });
    assert.ok(r.peringatan.includes(JUDUL_IKUT(6)), JSON.stringify(r.peringatan));
    await periksaJudul(id, sebelum, (p) => p.mapel === "pk", (p) => p.judul.replace("PK ", "KUANTI "));
  });

  test("pertemuan belum ditandai dibuat: judul dokumen sisa tidak disentuh", async () => {
    const id = await programSiap("judul-belum");
    await tulis(`program/${id}`, { pertemuanDibuat: false });
    const sebelum = await petaPertemuan(id);
    const r = await simpan(admin, { programId: id, perubahan: { fase: FASE_3.map((f) => (f.no === 2 ? { ...f, nama: "Pendalaman" } : f)) } });
    assert.deepEqual(r.peringatan, []);
    assert.deepEqual(await petaPertemuan(id), sebelum);
  });
});

// ----------------------------------------------------------------------------- (f) transisi status

describe("simpan: transisi status", () => {
  describe("draf ke terbit (gerbang kesiapan)", () => {
    test("ditolak bila kesiapan memblokir: pertemuan belum dibuat", async () => {
      const id = await semaiProgram(idBaru("terbit-blokir"));
      const sebelum = await bacaProgram(id);
      await harapkan(
        simpan(admin, { programId: id, perubahan: { status: "terbit" } }),
        "failed-precondition",
        "Program belum siap diterbitkan: Pertemuan belum dibuat dari struktur program.",
      );
      assert.deepEqual(await bacaProgram(id), sebelum);
    });

    test("ditolak bila kesiapan memblokir: butir pertama yang dilaporkan (program baru tanpa fase)", async () => {
      const { programId } = await simpan(admin, { jenis: "bimbel", perubahan: { judul: "Baru Kosong", kuota: 100 } });
      // Jenjang diperiksa lebih dulu daripada daftar kesiapan (A-164).
      await harapkan(simpan(admin, { programId, perubahan: { status: "terbit" } }), "invalid-argument", diLangkahPendaftaran(pesanJenjang("peserta")));
      const { pendaftaran } = await bacaProgram(programId);
      pendaftaran.peserta.jenjang = ["sma"];
      await harapkan(
        simpan(admin, { programId, perubahan: { status: "terbit", pendaftaran } }),
        "failed-precondition",
        "Program belum siap diterbitkan: Belum ada fase. Tambahkan minimal satu fase.",
      );
      assert.equal((await bacaProgram(programId)).status, "draf");
    });

    test("gerbang memakai keadaan yang akan disimpan: struktur dikosongkan bersamaan dengan terbit tetap ditolak", async () => {
      const id = await programSiap("terbit-bersamaan");
      await harapkan(
        simpan(admin, { programId: id, perubahan: { status: "terbit", kelas: [] } }),
        "failed-precondition",
        /^Program belum siap diterbitkan: Belum ada kelas/,
      );
      assert.equal((await bacaProgram(id)).status, "draf");
    });

    test("lolos bila lengkap: struktur ada dan pertemuan dibuat; status menjadi terbit", async () => {
      const id = await programSiap("terbit-lolos", { kuota: 200 });
      const r = await simpan(admin, { programId: id, perubahan: { status: "terbit" } });
      sah("simpan", r);
      assert.deepEqual(r, { programId: id, peringatan: [] });
      const data = await bacaProgram(id);
      assert.equal(data.status, "terbit");
      assert.equal(data.diperbaruiOleh, admin.uid);
      assert.equal(data.pertemuanDibuat, true);
      // terbit ke terbit (ubah kolom lain) tidak menjalankan gerbang lagi
      sah("simpan", await simpan(admin, { programId: id, perubahan: { status: "terbit", deskripsi: "Masih terbit" } }));
    });

    test("ditolak bila struktur bertambah sesudah pertemuan dibuat (slot dan pertemuan belum sesuai); lolos sesudah buatPertemuan", async () => {
      const pesan = "Program belum siap diterbitkan: Slot atau pertemuan belum sesuai struktur. Tekan Selaraskan pertemuan di langkah Struktur.";
      const id = await programSiap("terbit-tidak-sinkron", { kuota: 200 });
      // kelas C ditambah sesudah penanda: diterima dengan peringatan sinkronisasi (perilaku lama), tetapi gerbang terbit menahan
      const tambah = await simpan(admin, { programId: id, perubahan: { kelas: ["A", "B", "C"] } });
      sah("simpan", tambah);
      assert.match(tambah.peringatan[0], /^Struktur berubah setelah pertemuan dibuat\./);
      const sebelum = await bacaProgram(id);
      await harapkan(simpan(admin, { programId: id, perubahan: { status: "terbit" } }), "failed-precondition", pesan);
      assert.deepEqual(await bacaProgram(id), sebelum, "status tetap draf dan tidak ada yang berubah");

      await aksi(admin, "buatPertemuan", { programId: id });
      sah("simpan", await simpan(admin, { programId: id, perubahan: { status: "terbit" } }));
      assert.equal((await bacaProgram(id)).status, "terbit");
    });

    test("gerbang memakai struktur yang akan disimpan: kelas baru bersamaan dengan terbit tetap ditolak sampai dokumennya dibuat", async () => {
      const id = await programSiap("terbit-tidak-sinkron-bersamaan", { kuota: 200 });
      await harapkan(
        simpan(admin, { programId: id, perubahan: { status: "terbit", kelas: ["A", "B", "C"] } }),
        "failed-precondition",
        "Program belum siap diterbitkan: Slot atau pertemuan belum sesuai struktur. Tekan Selaraskan pertemuan di langkah Struktur.",
      );
      const data = await bacaProgram(id);
      assert.equal(data.status, "draf");
      assert.deepEqual(data.kelas, ["A", "B"], "kelas baru ikut ditolak bersama perubahan statusnya (satu transaksi)");
    });

    test("staf yang punya jendela pendaftaran juga wajib punya jenjang; seminar juga", async () => {
      const id = await semaiProgram(idBaru("terbit-jenjang"));
      for (const peran of ["tentor", "fasilitator"]) {
        const pendaftaran = pendaftaranMs();
        pendaftaran[peran] = { ...pendaftaran[peran], jenjang: [] };
        await harapkan(simpan(admin, { programId: id, perubahan: { status: "terbit", pendaftaran } }), "invalid-argument", pesanJenjang(peran));
      }
      const seminar = await semaiProgram(idBaru("terbit-jenjang-seminar"), { status: "draf", pendaftaran: pendaftaranTerbuka({ peserta: { info: "", pertanyaan: [], jenjang: [] } }) }, SEMINAR_LAMA);
      await harapkan(simpan(admin, { programId: seminar, perubahan: { status: "terbit" } }), "invalid-argument", diLangkahPendaftaran(pesanJenjang("peserta")));
      assert.equal((await bacaProgram(seminar)).status, "draf");
    });

    test("seminar bisa terbit tanpa gerbang bimbel", async () => {
      const id = await semaiProgram(idBaru("terbit-seminar"), { status: "draf" }, SEMINAR_LAMA);
      sah("simpan", await simpan(admin, { programId: id, perubahan: { status: "terbit" } }));
      assert.equal((await bacaProgram(id)).status, "terbit");
    });
  });

  describe("terbit ke draf", () => {
    for (const penghitung of ["jumlahPendaftar", "jumlahTentor", "jumlahFasilitator"]) {
      test(`bimbel ditolak bila ${penghitung} > 0 dan lolos setelah semua penghitung 0`, async () => {
        const id = await semaiProgram(idBaru("draf-kembali"), { status: "terbit", [penghitung]: 2 });
        const sebelum = await bacaProgram(id);
        await harapkan(simpan(admin, { programId: id, perubahan: { status: "draf" } }), "failed-precondition", "Program yang sudah punya pendaftar tidak bisa dikembalikan ke draf.");
        assert.deepEqual(await bacaProgram(id), sebelum);
        await tulis(`program/${id}`, { [penghitung]: 0 });
        sah("simpan", await simpan(admin, { programId: id, perubahan: { status: "draf" } }));
        assert.equal((await bacaProgram(id)).status, "draf");
      });
    }

    test("tanpa pendaftar boleh kembali ke draf, bimbel maupun seminar; seminar yang masih punya pendaftar ditolak (A-210)", async () => {
      const bimbel = await semaiProgram(idBaru("draf-kosong"), { status: "terbit", jumlahPendaftar: 0, jumlahTentor: 0, jumlahFasilitator: 0 });
      sah("simpan", await simpan(admin, { programId: bimbel, perubahan: { status: "draf" } }));
      assert.equal((await bacaProgram(bimbel)).status, "draf");

      const seminar = await semaiProgram(idBaru("draf-seminar"), { jumlahPendaftar: 3 }, SEMINAR_LAMA);
      const sebelum = await bacaProgram(seminar);
      assert.equal(sebelum.status, "terbit");
      await harapkan(simpan(admin, { programId: seminar, perubahan: { status: "draf" } }), "failed-precondition", "Program yang sudah punya pendaftar tidak bisa dikembalikan ke draf.");
      assert.deepEqual(await bacaProgram(seminar), sebelum);
      await tulis(`program/${seminar}`, { jumlahPendaftar: 0 });
      sah("simpan", await simpan(admin, { programId: seminar, perubahan: { status: "draf" } }));
      assert.equal((await bacaProgram(seminar)).status, "draf");
    });
  });

  describe("selesai", () => {
    test("butuh konfirmasi yang sama dengan judul", async () => {
      const id = await semaiTerbitDenganFase("selesai-konfirmasi", 30);
      const judul = (await bacaProgram(id)).judul;
      const pesan = "Konfirmasi harus sama dengan judul program.";
      await harapkan(simpan(admin, { programId: id, perubahan: { status: "selesai" } }), "invalid-argument", pesan, "tanpa konfirmasi");
      await harapkan(simpan(admin, { programId: id, konfirmasi: "judul lain", perubahan: { status: "selesai" } }), "invalid-argument", pesan, "salah");
      await harapkan(simpan(admin, { programId: id, konfirmasi: judul.toUpperCase(), perubahan: { status: "selesai" } }), "invalid-argument", pesan, "huruf besar");
      assert.equal((await bacaProgram(id)).status, "terbit");
    });

    test("bukan uji: ditolak sebelum fase terakhir terlewat, lolos sesudahnya; selesai final dan beku", async () => {
      const depan = await semaiTerbitDenganFase("selesai-depan", -30);
      const judul = (await bacaProgram(depan)).judul;
      await harapkan(
        simpan(admin, { programId: depan, konfirmasi: judul, perubahan: { status: "selesai" } }),
        "failed-precondition",
        "Program belum melewati fase terakhir. Bila ingin menutup lebih awal, ubah dulu tanggal selesai fase terakhir di langkah Struktur menjadi sebelum hari ini.",
      );
      assert.equal((await bacaProgram(depan)).status, "terbit");

      const lalu = await semaiTerbitDenganFase("selesai-lalu", 30);
      await tulis("keanggotaan/uid-anggota-selesai", { uid: "uid-anggota-selesai", programId: lalu, peran: "peserta", status: "diterima", kelas: "A", mapel: [], nama: "Siti Aminah" });
      const r = await simpan(admin, { programId: lalu, konfirmasi: (await bacaProgram(lalu)).judul, perubahan: { status: "selesai" } });
      sah("simpan", r);
      assert.equal((await bacaProgram(lalu)).status, "selesai");
      assert.ok(await alur.baca("keanggotaan/uid-anggota-selesai"), "keanggotaan tidak dihapus saat program selesai");

      // beku: apa pun ditolak, termasuk berakhir dan status
      const sebelum = await bacaProgram(lalu);
      const pesan = "Program yang sudah selesai tidak bisa diubah.";
      await harapkan(simpan(admin, { programId: lalu, perubahan: { deskripsi: "Mengubah" } }), "failed-precondition", pesan);
      await harapkan(simpan(admin, { programId: lalu, perubahan: { berakhir: Date.now() + 400 * HARI } }), "failed-precondition", pesan);
      await harapkan(simpan(admin, { programId: lalu, perubahan: { status: "terbit" } }), "failed-precondition", pesan);
      await harapkan(simpan(admin, { programId: lalu, perubahan: { status: "draf" } }), "failed-precondition", pesan);
      await harapkan(simpan(admin, { programId: lalu, perubahan: {} }), "failed-precondition", pesan);
      assert.deepEqual(await bacaProgram(lalu), sebelum);
    });

    test("sesudah selesai Konsultasi Jurusan masih bisa dibuka dan ditutup admin; isian lain tetap beku (A-210)", async () => {
      const id = await semaiTerbitDenganFase("selesai-konsultasi", 30, { status: "selesai", konsultasi: true });
      for (const konsultasi of [false, true]) {
        sah("simpan", await simpan(admin, { programId: id, diperbaruiMs: await token(id), perubahan: { konsultasi } }));
        const p = await bacaProgram(id);
        assert.deepEqual([p.konsultasi, p.status, p.diperbaruiOleh], [konsultasi, "selesai", admin.uid]);
      }
      const sebelum = await bacaProgram(id);
      await harapkan(simpan(admin, { programId: id, perubahan: { konsultasi: false, deskripsi: "Mengubah" } }), "failed-precondition", "Program yang sudah selesai tidak bisa diubah.");
      await harapkan(simpan(admin, { programId: id, diperbaruiMs: 1, perubahan: { konsultasi: false } }), "failed-precondition", "Data sudah diubah orang lain. Muat ulang.");
      await harapkan(simpan(biasa, { programId: id, perubahan: { konsultasi: false } }), "permission-denied", "Hanya admin yang boleh melakukan ini.");
      assert.deepEqual(await bacaProgram(id), sebelum);
    });

    test("program uji bebas dari syarat tanggal (fase di masa depan) tetapi tetap butuh konfirmasi", async () => {
      const id = await semaiTerbitDenganFase("selesai-uji", -30, { uji: true });
      await harapkan(simpan(admin, { programId: id, perubahan: { status: "selesai" } }), "invalid-argument", "Konfirmasi harus sama dengan judul program.");
      sah("simpan", await simpan(admin, { programId: id, konfirmasi: (await bacaProgram(id)).judul, perubahan: { status: "selesai" } }));
      assert.equal((await bacaProgram(id)).status, "selesai");
    });

    test("hanya dari terbit: draf langsung ke selesai ditolak", async () => {
      const id = await semaiProgram(idBaru("selesai-dari-draf"), { uji: true });
      await harapkan(
        simpan(admin, { programId: id, konfirmasi: (await bacaProgram(id)).judul, perubahan: { status: "selesai" } }),
        "failed-precondition",
        "Program harus diterbitkan dulu sebelum diselesaikan.",
      );
      assert.equal((await bacaProgram(id)).status, "draf");
    });

    test("seminar tanpa fase: cukup konfirmasi", async () => {
      const id = await semaiProgram(idBaru("selesai-seminar"), {}, SEMINAR_LAMA);
      await harapkan(simpan(admin, { programId: id, perubahan: { status: "selesai" } }), "invalid-argument", "Konfirmasi harus sama dengan judul program.");
      sah("simpan", await simpan(admin, { programId: id, konfirmasi: "Seminar Contoh", perubahan: { status: "selesai" } }));
      assert.equal((await bacaProgram(id)).status, "selesai");
    });
  });

  test("program yang data pesertanya sudah dihapus hanya bisa ditandai selesai atau diatur sertifikat dan konsultasinya (A-209, A-210)", async () => {
    const id = await semaiTerbitDenganFase("arsip", 800, { dataDihapus: Timestamp.now() });
    const sebelum = await bacaProgram(id);
    const besok = Date.now() + HARI;
    for (const perubahan of [{ berakhir: besok }, { tutup: besok }, { deskripsi: "Angkatan baru" }, { status: "draf" }]) {
      await harapkan(
        simpan(admin, { programId: id, perubahan }),
        "failed-precondition",
        "Data peserta program ini sudah dihapus. Salin program untuk angkatan baru.",
        JSON.stringify(perubahan),
      );
    }
    assert.deepEqual(await bacaProgram(id), sebelum);
    sah("simpan", await simpan(admin, { programId: id, perubahan: { sertifikat: { templatNomor: "{n}/K3/2027", terbuka: true } } }));
    sah("simpan", await simpan(admin, { programId: id, perubahan: { konsultasi: true } }));
    assert.equal((await bacaProgram(id)).konsultasi, true);
    sah("simpan", await simpan(admin, { programId: id, konfirmasi: sebelum.judul, perubahan: { status: "selesai" } }));
    assert.equal((await bacaProgram(id)).status, "selesai");
  });

  describe("dihapus dan selesai tidak bisa diubah", () => {
    test("status dihapus tidak boleh dikirim klien (buat maupun ubah)", async () => {
      const id = await semaiProgram(idBaru("kirim-dihapus"));
      await harapkan(simpan(admin, { programId: id, perubahan: { status: "dihapus" } }), "invalid-argument", "Status dihapus tidak bisa dipilih.");
      assert.equal((await bacaProgram(id)).status, "draf");
      const terbit = await semaiProgram(idBaru("kirim-dihapus-terbit"), { status: "terbit" });
      await harapkan(simpan(admin, { programId: terbit, perubahan: { status: "dihapus" } }), "invalid-argument", "Status dihapus tidak bisa dipilih.");
    });

    test("program yang sedang dihapus ditolak: Program sedang dihapus.", async () => {
      const id = await semaiProgram(idBaru("sedang-dihapus"), { status: "dihapus" });
      const sebelum = await bacaProgram(id);
      await harapkan(simpan(admin, { programId: id, perubahan: { deskripsi: "x" } }), "failed-precondition", "Program sedang dihapus.");
      await harapkan(simpan(admin, { programId: id, perubahan: { status: "draf" } }), "failed-precondition", "Program sedang dihapus.");
      assert.deepEqual(await bacaProgram(id), sebelum);
    });

    test("program selesai (disemai) ditolak: Program yang sudah selesai tidak bisa diubah.", async () => {
      const id = await semaiProgram(idBaru("sudah-selesai"), { status: "selesai" });
      await harapkan(simpan(admin, { programId: id, perubahan: { deskripsi: "x" } }), "failed-precondition", "Program yang sudah selesai tidak bisa diubah.");
      const seminar = await semaiProgram(idBaru("seminar-selesai"), { status: "selesai" }, SEMINAR_LAMA);
      await harapkan(simpan(admin, { programId: seminar, perubahan: { tempat: "x" } }), "failed-precondition", "Program yang sudah selesai tidak bisa diubah.");
    });
  });
});

// ----------------------------------------------------------------------------- (g) tampilNama

describe("simpan: perubahan tampilNama", () => {
  test("berubah mengembalikan perluHitungUlang true; sama atau kolom lain tidak", async () => {
    const id = await semaiProgram(idBaru("tampil-nama"));
    const r1 = await simpan(admin, { programId: id, perubahan: { tampilNama: "lengkap" } });
    sah("simpan", r1);
    assert.equal(r1.perluHitungUlang, true);
    assert.equal((await bacaProgram(id)).tampilNama, "lengkap");

    const r2 = await simpan(admin, { programId: id, perubahan: { tampilNama: "lengkap" } });
    sah("simpan", r2);
    assert.equal(r2.perluHitungUlang, undefined, "sama: tidak perlu hitung ulang");

    const r3 = await simpan(admin, { programId: id, perubahan: { deskripsi: "lain" } });
    assert.equal(r3.perluHitungUlang, undefined);

    const r4 = await simpan(admin, { programId: id, perubahan: { tampilNama: "singkat", deskripsi: "lagi" } });
    sah("simpan", r4);
    assert.equal(r4.perluHitungUlang, true);
    assert.equal((await bacaProgram(id)).tampilNama, "singkat");
  });
});

// ----------------------------------------------------------------------------- (h) salin

describe("salin: program baru dari program yang ada", () => {
  const GESER_HARI = 98; // 2027-03-01 -> 2027-06-07
  const GESER_MS = GESER_HARI * HARI;
  const jadwalSumber = [
    item("A_pu_1", wib("2027-03-01", 8), wib("2027-03-01", 10)),
    item("B_pk_2", wib("2027-03-16", 13, 30), wib("2027-03-16", 15)),
    item("A_lbe_3", wib("2027-03-30", 19), wib("2027-03-30", 21, 15)),
  ];
  const msDari = (t) => (t === null ? null : t.toMillis());

  /** Program sumber: contoh lengkap, pertemuan dibuat, jadwal terisi, dan data milik orang yang TIDAK boleh ikut tersalin. */
  async function sumberLengkap(awalan, ubah = {}) {
    const id = await programSiap(awalan, { jumlahPendaftar: 9, jumlahTentor: 3, jumlahFasilitator: 3, ...ubah });
    await aksi(admin, "aturJadwal", { programId: id, pertemuan: jadwalSumber });
    await tulis(`program/${id}/slot/A_pu`, { tentor: [{ uid: "uid-tentor-1", nama: "Budi Contoh" }], tentorUid: ["uid-tentor-1"] });
    await tulis(`program/${id}/pertemuan/A_pu_1`, { catatan: "Catatan tentor", linkRekaman: "https://youtu.be/abc", judul: "Judul admin" });
    await tulis(`program/${id}/meet/A_pu_1`, { tautan: "https://meet.google.com/abc-defg-hij", diperbarui: Timestamp.now(), diperbaruiOleh: "uid-fasil-1" });
    await tulis(`program/${id}/materi/A_pu_1_1`, { pertemuanId: "A_pu_1", jenis: "tautan", judul: "Materi", url: "https://contoh.id/a", penulisUid: "uid-tentor-1", dibuat: Timestamp.now(), diperbarui: Timestamp.now() });
    await tulis(`program/${id}/absen/A_pu_1_uid-peserta-2`, { uid: "uid-peserta-2", programId: id, pertemuanId: "A_pu_1", mapel: "pu", fase: 1, kelasAsal: "A", kelasPertemuan: "A", lintasKelas: false, waktu: Timestamp.now(), poinDasar: 10, poinBonus: 0 });
    await tulis(`program/${id}/pendaftar/uid-peserta-2`, { uid: "uid-peserta-2", email: "peserta@contoh.id", programId: id, jenis: "bimbel", status: "diterima", kelas: "A", dibuat: Timestamp.now(), diperbarui: Timestamp.now(), data: {} });
    await tulis(`program/${id}/skor/uid-peserta-2`, { uid: "uid-peserta-2", nama: "Siti A.", kelas: "A", poin: 10, hadir: 1, lintas: 0, bonus: 0, abstrak: 0, koreksi: 0, diperbarui: Timestamp.now() });
    await tulis(`program/${id}/catatanInternal/uid-peserta-2`, { uid: "uid-peserta-2", teks: "Catatan seleksi", diperbarui: Timestamp.now() });
    return id;
  }

  test("tanggal bergeser tepat selisih hari; konfigurasi tersalin; status draf; penghitung 0; uji sesuai parameter", async () => {
    const sumber = await sumberLengkap("salin-utama");
    const asal = await bacaProgram(sumber);
    const r = await salin(admin, { sumberId: sumber, judul: "Angkatan Berikutnya", mulaiFase1Baru: "2027-06-07" });
    sah("salin", r);
    assert.deepEqual(Object.keys(r), ["programId"]);
    assert.match(r.programId, /^[A-Za-z0-9]{20}$/);
    assert.notEqual(r.programId, sumber);

    const baru = await bacaProgram(r.programId);
    assert.deepEqual(periksaBentukDokumen("program", baru), []);
    assert.equal(baru.judul, "Angkatan Berikutnya");
    assert.equal(baru.jenis, "bimbel");
    assert.equal(baru.status, "draf");
    assert.equal(baru.uji, false, "uji mengikuti parameter (bawaan false), bukan sumber (sumber uji)");
    assert.equal(asal.uji, true);
    assert.deepEqual([baru.jumlahPendaftar, baru.jumlahTentor, baru.jumlahFasilitator], [0, 0, 0]);
    assert.equal(baru.pertemuanDibuat, true);
    assert.equal(baru.dibuatOleh, admin.uid);
    assert.equal(baru.diperbaruiOleh, admin.uid);
    assert.ok(baru.dibuat.toMillis() > Date.now() - 60_000, "dibuat memakai jam server");

    // tanggal fase: tepat 98 hari kalender
    assert.deepEqual(baru.fase, [
      { no: 1, nama: "Fase 1", mulai: "2027-06-07", selesai: "2027-06-20" },
      { no: 2, nama: "Fase 2", mulai: "2027-06-21", selesai: "2027-07-04" },
      { no: 3, nama: "Fase 3", mulai: "2027-07-05", selesai: "2027-07-18" },
    ]);
    // waktu: tepat selisih hari x 86400000 ms
    assert.equal(baru.buka.toMillis(), asal.buka.toMillis() + GESER_MS);
    assert.equal(baru.tutup.toMillis(), asal.tutup.toMillis() + GESER_MS);
    assert.equal(baru.berakhir.toMillis(), asal.berakhir.toMillis() + GESER_MS);
    for (const peran of ["tentor", "fasilitator"]) {
      assert.equal(baru.pendaftaran[peran].buka.toMillis(), asal.pendaftaran[peran].buka.toMillis() + GESER_MS, `${peran}.buka`);
      assert.equal(baru.pendaftaran[peran].tutup.toMillis(), asal.pendaftaran[peran].tutup.toMillis() + GESER_MS, `${peran}.tutup`);
      assert.equal(baru.pendaftaran[peran].kuota, asal.pendaftaran[peran].kuota);
      assert.equal(baru.pendaftaran[peran].info, asal.pendaftaran[peran].info);
    }
    // konfigurasi lain tersalin utuh
    assert.deepEqual(baru.pendaftaran.peserta, asal.pendaftaran.peserta, "info dan pertanyaan peserta tersalin");
    for (const k of ["deskripsi", "kelas", "mapel", "kuota", "seleksi", "panduan", "poin", "tampilNama"]) assert.deepEqual(baru[k], asal[k], k);
    // berakhir memenuhi batas minimal fase baru
    assert.ok(baru.berakhir.toMillis() >= batasBerakhirMinimalMs("2027-07-18", 14));
    // sumber tidak tersentuh
    assert.deepEqual(await bacaProgram(sumber), asal);
  });

  test("slot dan pertemuan dibuat (14 slot, 42 pertemuan); jadwal tergeser dengan jam dinding WIB tetap; sisanya belum berjadwal", async () => {
    const sumber = await sumberLengkap("salin-jadwal");
    const { programId } = await salin(admin, { sumberId: sumber, judul: "Salinan Jadwal", mulaiFase1Baru: "2027-06-07" });

    const slot = await bacaDok(programId, "slot");
    assert.equal(slot.length, 14);
    for (const s of slot) assert.deepEqual(periksaBentukDokumen("slot", tanpaId(s), s.id), [], s.id);

    const pertemuan = await bacaDok(programId, "pertemuan");
    assert.equal(pertemuan.length, 42);
    for (const p of pertemuan) assert.deepEqual(periksaBentukDokumen("pertemuan", tanpaId(p), p.id), [], p.id);
    const peta = Object.fromEntries(pertemuan.map((p) => [p.id, p]));

    for (const j of jadwalSumber) {
      const p = peta[j.id];
      assert.equal(p.mulai.toMillis(), j.mulaiMs + GESER_MS, `${j.id} mulai`);
      assert.equal(p.selesai.toMillis(), j.selesaiMs + GESER_MS, `${j.id} selesai`);
      assert.equal((p.mulai.toMillis() + 7 * JAM) % HARI, (j.mulaiMs + 7 * JAM) % HARI, `${j.id}: jam dinding WIB mulai tetap`);
      assert.equal((p.selesai.toMillis() + 7 * JAM) % HARI, (j.selesaiMs + 7 * JAM) % HARI, `${j.id}: jam dinding WIB selesai tetap`);
      assert.equal(p.diperbaruiOleh, admin.uid, j.id);
    }
    assert.equal(tanggalWibDariMs(peta.A_pu_1.mulai.toMillis()), "2027-06-07");
    assert.equal(tanggalWibDariMs(peta.B_pk_2.mulai.toMillis()), "2027-06-22");
    assert.equal(tanggalWibDariMs(peta.A_lbe_3.mulai.toMillis()), "2027-07-06");
    const berjadwal = new Set(jadwalSumber.map((j) => j.id));
    for (const p of pertemuan) {
      if (berjadwal.has(p.id)) continue;
      assert.equal(p.mulai, null, `${p.id} belum berjadwal`);
      assert.equal(p.selesai, null);
    }
  });

  test("orang, materi, tautan, rekaman, catatan, absen, dan pendaftar tidak ikut", async () => {
    const sumber = await sumberLengkap("salin-bersih");
    const { programId } = await salin(admin, { sumberId: sumber, judul: "Salinan Bersih", mulaiFase1Baru: "2027-06-07" });
    for (const anak of ["pendaftar", "catatanInternal", "meet", "materi", "absen", "skor", "koreksi", "abstrak"]) {
      assert.equal((await bacaDok(programId, anak)).length, 0, `${anak} kosong`);
    }
    const slotApu = await alur.baca(`program/${programId}/slot/A_pu`);
    assert.deepEqual([slotApu.tentor, slotApu.tentorUid, slotApu.fasilitator, slotApu.fasilitatorUid], [[], [], [], []]);
    const p = await alur.baca(`program/${programId}/pertemuan/A_pu_1`);
    assert.equal(p.catatan, "");
    assert.equal(p.linkRekaman, "");
    assert.equal(p.absenDibuka, false);
    assert.equal(p.bukaKe, 0);
    assert.equal(p.judul, "PU Fase 1 Kelas A", "judul bawaan sinkron, bukan judul admin");
    assert.equal((await bacaDok(sumber, "meet")).length, 1, "sumber utuh");
    assert.equal((await bacaDok(sumber, "absen")).length, 1);
  });

  test("uji sesuai parameter: uji true membuat program uji; salinJadwal false membiarkan semua pertemuan belum berjadwal", async () => {
    const sumber = await sumberLengkap("salin-uji", { uji: false });
    const a = await salin(admin, { sumberId: sumber, judul: "Salinan Uji", mulaiFase1Baru: "2027-06-07", uji: true, salinJadwal: false });
    sah("salin", a);
    const baruA = await bacaProgram(a.programId);
    assert.equal(baruA.uji, true);
    assert.equal(baruA.pertemuanDibuat, true);
    const pertemuan = await bacaDok(a.programId, "pertemuan");
    assert.equal(pertemuan.length, 42);
    assert.ok(pertemuan.every((p) => p.mulai === null && p.selesai === null), "jadwal tidak disalin");
    assert.equal(baruA.fase[0].mulai, "2027-06-07", "tanggal fase tetap bergeser");

    const b = await salin(admin, { sumberId: sumber, judul: "Salinan Eksplisit", mulaiFase1Baru: "2027-06-07", uji: false, salinJadwal: true });
    assert.equal((await bacaProgram(b.programId)).uji, false);
    const terjadwal = (await bacaDok(b.programId, "pertemuan")).filter((p) => p.mulai !== null);
    assert.equal(terjadwal.length, 3);
  });

  test("selisih nol dan negatif: salin ke tanggal yang sama atau lebih awal", async () => {
    const sumber = await sumberLengkap("salin-selisih");
    const nol = await salin(admin, { sumberId: sumber, judul: "Sama", mulaiFase1Baru: "2027-03-01" });
    const dNol = await bacaProgram(nol.programId);
    assert.deepEqual(dNol.fase, FASE_3);
    assert.equal(dNol.buka.toMillis(), (await bacaProgram(sumber)).buka.toMillis());
    const jadwalNol = (await bacaDok(nol.programId, "pertemuan")).filter((p) => p.mulai !== null).map((p) => [p.id, p.mulai.toMillis()]).sort();
    assert.deepEqual(jadwalNol, jadwalSumber.map((j) => [j.id, j.mulaiMs]).sort());

    const mundur = await salin(admin, { sumberId: sumber, judul: "Mundur", mulaiFase1Baru: "2027-02-01" });
    const dMundur = await bacaProgram(mundur.programId);
    assert.equal(dMundur.fase[0].mulai, "2027-02-01");
    assert.equal(dMundur.fase[2].selesai, "2027-03-14");
    assert.equal(dMundur.berakhir.toMillis(), (await bacaProgram(sumber)).berakhir.toMillis() - 28 * HARI);
    assert.deepEqual(periksaBentukDokumen("program", dMundur), []);
  });

  test("boleh dari program selesai dan program uji; hasilnya draf", async () => {
    const selesai = await programSiap("salin-selesai", { status: "terbit", kuota: 200 });
    await tulis(`program/${selesai}`, { status: "selesai" });
    const r = await salin(admin, { sumberId: selesai, judul: "Dari Selesai", mulaiFase1Baru: "2027-06-07" });
    sah("salin", r);
    const baru = await bacaProgram(r.programId);
    assert.equal(baru.status, "draf");
    assert.equal(baru.kuota, 200);
    assert.equal((await bacaProgram(selesai)).status, "selesai", "sumber tetap selesai");
    sah("simpan", await simpan(admin, { programId: r.programId, perubahan: { deskripsi: "Salinan bisa diubah" } }));

    const uji = await programSiap("salin-dari-uji"); // contoh lengkap bertanda uji
    assert.equal((await bacaProgram(uji)).uji, true);
    const dariUji = await salin(admin, { sumberId: uji, judul: "Dari Uji", mulaiFase1Baru: "2027-06-07" });
    assert.equal((await bacaProgram(dariUji.programId)).uji, false);
  });

  test("setiap panggilan membuat program baru dengan id baru (bukan idempoten)", async () => {
    const sumber = await programSiap("salin-ganda");
    const a = await salin(admin, { sumberId: sumber, judul: "Kembar", mulaiFase1Baru: "2027-06-07" });
    const b = await salin(admin, { sumberId: sumber, judul: "Kembar", mulaiFase1Baru: "2027-06-07" });
    assert.notEqual(a.programId, b.programId);
    assert.equal((await bacaDok(a.programId, "pertemuan")).length, 42);
    assert.equal((await bacaDok(b.programId, "pertemuan")).length, 42);
  });

  test("salinan bisa terbit setelah kesiapan terpenuhi (pertemuan sudah dibuat, kuota tersalin)", async () => {
    const sumber = await programSiap("salin-terbit", { kuota: 200 });
    const { programId } = await salin(admin, { sumberId: sumber, judul: "Siap Terbit", mulaiFase1Baru: "2027-06-07" });
    sah("simpan", await simpan(admin, { programId, perubahan: { status: "terbit" } }));
    assert.equal((await bacaProgram(programId)).status, "terbit");
  });

  test("sumber bimbel dengan struktur tidak lengkap: program tersalin tetapi pertemuan belum dibuat", async () => {
    const sumber = await semaiProgram(idBaru("salin-tak-lengkap"), { kelas: [] });
    const r = await salin(admin, { sumberId: sumber, judul: "Tak Lengkap", mulaiFase1Baru: "2027-06-07" });
    sah("salin", r);
    const baru = await bacaProgram(r.programId);
    assert.equal(baru.pertemuanDibuat, false);
    assert.deepEqual(baru.kelas, []);
    assert.equal((await bacaDok(r.programId, "pertemuan")).length, 0);
    assert.equal((await bacaDok(r.programId, "slot")).length, 0);
  });

  test("galat: sumber tidak ada, sedang dihapus, tanpa fase (seminar atau draf kosong); tidak ada program baru", async () => {
    const dihapus = await semaiProgram(idBaru("salin-dihapus"), { status: "dihapus" });
    const seminar = await semaiProgram(idBaru("salin-seminar"), {}, SEMINAR_LAMA);
    const kosong = await semaiProgram(idBaru("salin-kosong"), {}, "bimbel draf kosong");
    const jumlah = (await alur.bacaKoleksi("program")).length;
    await harapkan(salin(admin, { sumberId: "sumber-tidak-ada", judul: "J", mulaiFase1Baru: "2027-06-07" }), "not-found", "Program tidak ditemukan.");
    await harapkan(salin(admin, { sumberId: dihapus, judul: "J", mulaiFase1Baru: "2027-06-07" }), "failed-precondition", "Program sedang dihapus.");
    await harapkan(salin(admin, { sumberId: seminar, judul: "J", mulaiFase1Baru: "2027-06-07" }), "failed-precondition", "Program sumber belum punya fase, jadi tanggalnya tidak bisa digeser.");
    await harapkan(salin(admin, { sumberId: kosong, judul: "J", mulaiFase1Baru: "2027-06-07" }), "failed-precondition", "Program sumber belum punya fase, jadi tanggalnya tidak bisa digeser.");
    assert.equal((await alur.bacaKoleksi("program")).length, jumlah, "tidak ada program baru");
  });

  test("selisih yang menghasilkan tanggal di luar jangkauan ditolak tanpa program baru", async () => {
    const sumber = await programSiap("salin-jauh");
    const jumlah = (await alur.bacaKoleksi("program")).length;
    for (const tanggal of ["9999-12-20", "9999-11-20", "1960-01-01"]) {
      await harapkan(
        salin(admin, { sumberId: sumber, judul: "Terlalu Jauh", mulaiFase1Baru: tanggal }),
        "invalid-argument",
        "Tanggal mulai fase 1 yang baru terlalu jauh dari tanggal program sumber.",
        tanggal,
      );
    }
    assert.equal((await alur.bacaKoleksi("program")).length, jumlah);
  });

  test("salinan dari sumber dengan berakhir buatan admin: berakhir ikut bergeser, bukan dihitung ulang", async () => {
    const buatan = Timestamp.fromMillis(Date.parse("2027-06-01T03:00:00Z"));
    const sumber = await semaiProgram(idBaru("salin-berakhir"), { berakhir: buatan });
    const { programId } = await salin(admin, { sumberId: sumber, judul: "Berakhir Buatan", mulaiFase1Baru: "2027-06-07" });
    assert.equal((await bacaProgram(programId)).berakhir.toMillis(), buatan.toMillis() + GESER_MS);
  });
});

// ----------------------------------------------------------------------------- (i) balapan

describe("simpan: balapan", () => {
  for (let ronde = 1; ronde <= 3; ronde++) {
    test(`ronde ${ronde}: dua simpan serentak pada token yang sama, tepat satu berhasil dan keadaan akhir konsisten`, async () => {
      const id = await semaiProgram(idBaru("balap"), {}, PROGRAM_LENGKAP);
      const asal = await bacaProgram(id);
      const t = asal.diperbarui.toMillis();
      const hasil = await Promise.allSettled([
        simpan(admin, { programId: id, diperbaruiMs: t, perubahan: { deskripsi: "Pemenang A" } }),
        simpan(admin2, { programId: id, diperbaruiMs: t, perubahan: { judul: "Pemenang B" } }),
      ]);
      const berhasil = hasil.filter((h) => h.status === "fulfilled");
      const gagal = hasil.filter((h) => h.status === "rejected");
      assert.equal(berhasil.length, 1, `tepat satu berhasil: ${JSON.stringify(hasil.map((h) => h.status))}`);
      assert.equal(gagal.length, 1);
      for (const h of berhasil) sah("simpan", h.value);
      const kode = String(gagal[0].reason.code).replace(/^functions\//, "");
      assert.ok(["failed-precondition", "aborted"].includes(kode), `galat yang sah, bukan ${kode}: ${gagal[0].reason.message}`);

      // keadaan akhir: tepat satu perubahan yang berlaku, yang lain tidak ada jejaknya
      const akhir = await bacaProgram(id);
      const aMenang = akhir.deskripsi === "Pemenang A";
      const bMenang = akhir.judul === "Pemenang B";
      assert.ok(aMenang !== bMenang, `tepat satu pemenang (A=${aMenang}, B=${bMenang})`);
      if (aMenang) assert.equal(akhir.judul, asal.judul);
      else assert.equal(akhir.deskripsi, asal.deskripsi);
      assert.ok(akhir.diperbarui.toMillis() > t, "diperbarui naik tepat sekali dari token awal");
      assert.equal(akhir.diperbaruiOleh, aMenang ? admin.uid : admin2.uid);
      assert.deepEqual(periksaBentukDokumen("program", akhir), []);

      // token yang basi sekarang ditolak, token baru diterima
      await harapkan(simpan(admin, { programId: id, diperbaruiMs: t, perubahan: { deskripsi: "Susulan basi" } }), "failed-precondition", "Data sudah diubah orang lain. Muat ulang.");
      sah("simpan", await simpan(admin, { programId: id, diperbaruiMs: akhir.diperbarui.toMillis(), perubahan: { deskripsi: "Susulan baru" } }));
    });
  }

  test("simpan serentak tanpa token: keduanya berhasil atau salah satu aborted, keadaan akhir salah satu urutan serial", async () => {
    const id = await semaiProgram(idBaru("balap-tanpa-token"));
    const hasil = await Promise.allSettled([
      simpan(admin, { programId: id, perubahan: { deskripsi: "Satu", kuota: 111 } }),
      simpan(admin2, { programId: id, perubahan: { deskripsi: "Dua", kuota: 222 } }),
    ]);
    for (const h of hasil) {
      if (h.status === "rejected") assert.equal(String(h.reason.code).replace(/^functions\//, ""), "aborted", String(h.reason));
    }
    assert.ok(hasil.some((h) => h.status === "fulfilled"));
    const akhir = await bacaProgram(id);
    const serial = [
      ["Satu", 111],
      ["Dua", 222],
    ];
    assert.ok(serial.some(([d, k]) => akhir.deskripsi === d && akhir.kuota === k), `tidak bercampur: ${akhir.deskripsi}/${akhir.kuota}`);
  });

  test("simpan serentak dengan penghitung yang naik: penghitung tidak pernah mundur", async () => {
    const id = await semaiProgram(idBaru("balap-penghitung"), { jumlahPendaftar: 0 });
    const naik = async () => {
      for (let i = 1; i <= 5; i++) await tulis(`program/${id}`, { jumlahPendaftar: i });
    };
    const hasil = await Promise.allSettled([naik(), simpan(admin, { programId: id, perubahan: { deskripsi: "Saat penghitung naik" } })]);
    for (const h of hasil) {
      if (h.status === "rejected") assert.equal(String(h.reason.code).replace(/^functions\//, ""), "aborted", String(h.reason));
    }
    const akhir = await bacaProgram(id);
    assert.equal(akhir.jumlahPendaftar, 5, "penghitung terakhir yang ditulis tetap");
  });
});
