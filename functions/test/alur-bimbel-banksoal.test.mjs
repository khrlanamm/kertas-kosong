// Tes alur kelolaBankSoal.salinKeTryout di emulator (Auth, Firestore, Functions, Storage). Kontrak docs/program-bimbel.md
// bagian 4.14, 4.15, 7 butir 12, 8.8, A-25. Jalankan lewat pembungkus emulator:
//   cd functions && npm run build && BATAS_DETIK=1200 <pembungkus lockf> firebase emulators:exec --project demo-kertas-kosong \
//     --only auth,firestore,functions,storage "node --test --test-concurrency=1 test/alur-bimbel-banksoal.test.mjs"
// Semua data palsu (@contoh.id). Berkas gambar uji ditulis lewat Admin SDK ke emulator Storage.
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { after, before, test } from "node:test";
import { deleteApp as hapusAplikasiAdmin, initializeApp as mulaiAplikasiAdmin } from "firebase-admin/app";
import { getStorage } from "firebase-admin/storage";
import { deleteDoc, doc, FieldPath, setDoc, Timestamp, updateDoc } from "firebase/firestore";
import { periksaBentukDokumen, periksaKeluaran } from "../lib/bimbel/skema.js";
import { buatKlien, tutupKlien } from "./bantu.mjs";
import { fixtureSah, galatDari, PROYEK, siapkanAlur } from "./bantu-alur-bimbel.mjs";

const HOST_STORAGE = process.env.FIREBASE_STORAGE_EMULATOR_HOST;
const BUCKET = process.env.STORAGE_BUCKET_URL || `${PROYEK}.appspot.com`;
const JAM = 3_600_000;

const SUDAH = "Sudah disalin ke tryout ini.";
const GAMBAR_ULANG = "Gambar di soal ini tidak bisa disalin. Buka soalnya di bank soal, hapus gambarnya, lalu unggah lagi.";
const GAMBAR_HTTPS = "Gambar harus memakai tautan https.";
const KOLOM_SOAL = ["kunci", "labelBs", "opsi", "pembahasan", "pernyataan", "stimulusId", "subtesId", "teks", "tipe", "urutan"];

let alur, admin, admin2, biasa, belumVerifikasi, appAdmin, bucket;
const aplikasiTamu = [];

before(async () => {
  assert.ok(HOST_STORAGE, "FIREBASE_STORAGE_EMULATOR_HOST tidak ada: jalankan dengan emulator storage");
  alur = await siapkanAlur();
  admin = await alur.akun("bank-admin", { admin: true });
  admin2 = await alur.akun("bank-admin2", { admin: true });
  biasa = await alur.akun("bank-biasa");
  belumVerifikasi = await alur.akun("bank-belum", { admin: true, terverifikasi: false });
  appAdmin = mulaiAplikasiAdmin({ projectId: PROYEK, storageBucket: BUCKET }, "uji-bank-storage");
  bucket = getStorage(appAdmin).bucket();
});

after(async () => {
  await tutupKlien(aplikasiTamu);
  await alur?.bersihkan();
  if (appAdmin) await hapusAplikasiAdmin(appAdmin);
});

// ------------------------------------------------------------------ pembantu

/** Galat panggilan sebagai {code, message}; SDK klien menambahkan " [status HTTP]" di ujung pesan, itu dibuang di sini. */
const galat = async (janji) => {
  const g = await galatDari(janji);
  return g === null ? null : { ...g, message: g.message.replace(/ \[\d{3}\]$/, "") };
};

const salinKe = (klien, ujianId, subtesId, soalIds, tambahan = {}) =>
  klien.panggil("kelolaBankSoal", { aksi: "salinKeTryout", ujianId, subtesId, soalIds, ...tambahan });

const TIPE_FIXTURE = { pg: "pilihan ganda draf", pgk: "pilihan ganda kompleks diajukan", bs: "benar-salah", isian: "isian numerik" };

/** Isi butir bank berstatus disetujui, diturunkan dari fixture bank-soal (Timestamp sudah dibuat). */
function dataBank(tipe, o = {}) {
  const { data } = fixtureSah("bank-soal", TIPE_FIXTURE[tipe]);
  return { ...data, status: "disetujui", ditinjauOleh: "uid-admin-1", ditinjauPada: Timestamp.now(), ...o };
}

const seedBank = (id, tipe = "pg", o = {}) => alur.seed((db) => setDoc(doc(db, `bank_soal/${id}`), dataBank(tipe, o)));

const seedUjian = (id, { jumlahSoal = { pu: 0, pm: 0 }, ...o } = {}) =>
  alur.seed((db) =>
    setDoc(doc(db, `ujian/${id}`), {
      judul: `Tryout ${id}`,
      status: "draf",
      buka: Timestamp.fromMillis(Date.now() - JAM),
      tutup: Timestamp.fromMillis(Date.now() + JAM),
      subtes: [
        { id: "pu", nama: "Penalaran Umum", durasiDetik: 1800 },
        { id: "pm", nama: "Penalaran Matematika", durasiDetik: 2550 },
      ],
      pengaturan: { acakSoal: false, acakOpsi: false, tampilkanHasil: "segera", tampilkanPembahasan: true },
      ...(jumlahSoal === null ? {} : { jumlahSoal }),
      ...o,
    }),
  );

const seedSoalLama = (ujianId, daftar) =>
  alur.seed(async (db) => {
    for (const { id, subtesId, urutan } of daftar) {
      await setDoc(doc(db, `ujian/${ujianId}/soal/${id}`), {
        subtesId,
        urutan,
        tipe: "pg",
        stimulusId: null,
        teks: `Soal lama ${id}`,
        opsi: [{ id: "a", teks: "Satu" }, { id: "b", teks: "Dua" }],
        pernyataan: [],
        labelBs: ["Benar", "Salah"],
        kunci: "a",
        pembahasan: "",
      });
    }
  });

const koleksi = async (jalur) => Object.fromEntries((await alur.bacaKoleksi(jalur)).map(({ id, ...isi }) => [id, isi]));
const soalUjian = (ujianId) => koleksi(`ujian/${ujianId}/soal`);
const stimulusUjian = (ujianId) => koleksi(`ujian/${ujianId}/stimulus`);
const mentah = (x) => JSON.parse(JSON.stringify(x));

const PNG = (nama) => Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d]), Buffer.from(`isi-png-${nama}`)]);
const JPEG = (nama) => Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46, 0x00, 0x01]), Buffer.from(`isi-jpeg-${nama}`)]);
const WEBP = (nama) => Buffer.concat([Buffer.from([0x52, 0x49, 0x46, 0x46, 0x24, 0x00, 0x00, 0x00, 0x57, 0x45, 0x42, 0x50]), Buffer.from(`isi-webp-${nama}`)]);

const urlUnduhan = (path, token, bucketNama = BUCKET) => `http://${HOST_STORAGE}/v0/b/${bucketNama}/o/${encodeURIComponent(path)}?alt=media&token=${token}`;

/** Tulis berkas ke emulator Storage dengan token unduhan, seperti unggahan editor. Mengembalikan jalur, token, dan URL. */
async function unggah(path, tipe, data) {
  const token = randomUUID();
  await bucket.file(path).save(data, { resumable: false, contentType: tipe, metadata: { metadata: { firebaseStorageDownloadTokens: token } } });
  return { path, token, data, url: urlUnduhan(path, token) };
}

const urlGambar = (teks) => [...teks.matchAll(/!\[[^\]]*\]\(([^)\s]+)\)/g)].map((m) => m[1]);
const jalurDariUrl = (url) => decodeURIComponent(new URL(url).pathname.split("/o/")[1]);
const berkasDi = async (awalan) => (await bucket.getFiles({ prefix: awalan }))[0].map((f) => f.name).sort();

// ------------------------------------------------------------------ otorisasi dan masukan

test("non-admin ditolak, termasuk tentor yang diterima, dan tidak ada yang ditulis", async () => {
  await seedUjian("u-na");
  await seedBank("na-1");
  await alur.seed((db) =>
    setDoc(doc(db, `keanggotaan/${biasa.uid}`), { uid: biasa.uid, programId: "p-na", peran: "tentor", status: "diterima", kelas: null, mapel: ["pu"], nama: "Tentor Contoh" }),
  );
  const g = await galat(salinKe(biasa, "u-na", "pu", ["na-1"]));
  assert.equal(g?.code, "permission-denied");
  assert.equal(g.message, "Hanya admin yang boleh melakukan ini.");
  assert.deepEqual(await soalUjian("u-na"), {});
  assert.deepEqual((await alur.baca("ujian/u-na")).jumlahSoal, { pu: 0, pm: 0 });
  assert.deepEqual((await alur.baca("bank_soal/na-1")).dipakaiDi, []);
});

test("akun sandi belum verifikasi ditolak walau peran admin", async () => {
  const g = await galat(salinKe(belumVerifikasi, "u-na", "pu", ["na-1"]));
  assert.equal(g?.code, "failed-precondition");
  assert.match(g.message, /Verifikasi email/);
  assert.deepEqual(await soalUjian("u-na"), {});
});

test("tamu yang belum masuk ditolak", async () => {
  const tamu = buatKlien(PROYEK, "bank-tamu", aplikasiTamu);
  const g = await galat(salinKe(tamu, "u-na", "pu", ["na-1"]));
  assert.equal(g?.code, "unauthenticated");
  assert.deepEqual(await soalUjian("u-na"), {});
});

test("masukan tidak sah ditolak sebelum menulis apa pun", async () => {
  const dasar = { ujianId: "u-na", subtesId: "pu", soalIds: ["na-1"] };
  const tanpa = (kunci) => {
    const { [kunci]: _dibuang, ...sisa } = dasar;
    return sisa;
  };
  const kasus = [
    ["lebih dari 100 id", { ...dasar, soalIds: Array.from({ length: 101 }, (_, i) => `x${i}`) }, /soalIds/],
    ["daftar kosong", { ...dasar, soalIds: [] }, /soalIds/],
    ["id duplikat", { ...dasar, soalIds: ["na-1", "na-2", "na-1"] }, /^Daftar memuat duplikat\.$/],
    ["id titik-titik", { ...dasar, soalIds: [".."] }, /soalIds/],
    ["id satu titik", { ...dasar, soalIds: ["."] }, /soalIds/],
    ["id bergaris miring", { ...dasar, soalIds: ["a/b"] }, /soalIds/],
    ["id berpola dua garis bawah", { ...dasar, soalIds: ["__x__"] }, /soalIds/],
    ["id kosong", { ...dasar, soalIds: [""] }, /soalIds/],
    ["id bukan teks", { ...dasar, soalIds: [5] }, /soalIds/],
    ["id bermuatan spasi", { ...dasar, soalIds: ["a b"] }, /soalIds/],
    ["id 129 karakter", { ...dasar, soalIds: ["a".repeat(129)] }, /soalIds/],
    ["soalIds bukan larik", { ...dasar, soalIds: "na-1" }, /soalIds/],
    ["soalIds hilang", tanpa("soalIds"), /soalIds/],
    ["ujianId bergaris miring", { ...dasar, ujianId: "a/b" }, /ujianId/],
    ["ujianId titik-titik", { ...dasar, ujianId: ".." }, /ujianId/],
    ["ujianId kosong", { ...dasar, ujianId: "" }, /ujianId/],
    ["ujianId bukan teks", { ...dasar, ujianId: 7 }, /ujianId/],
    ["ujianId hilang", tanpa("ujianId"), /ujianId/],
    ["subtesId huruf besar", { ...dasar, subtesId: "PU" }, /subtesId/],
    ["subtesId bertitik", { ...dasar, subtesId: "a.b" }, /subtesId/],
    ["subtesId terlalu panjang", { ...dasar, subtesId: "a".repeat(13) }, /subtesId/],
    ["subtesId kosong", { ...dasar, subtesId: "" }, /subtesId/],
    ["subtesId hilang", tanpa("subtesId"), /subtesId/],
    ["kolom tidak dikenal", { ...dasar, hasil: 1 }, /hasil/],
  ];
  for (const [nama, data, pesan] of kasus) {
    const g = await galat(admin.panggil("kelolaBankSoal", { aksi: "salinKeTryout", ...data }));
    assert.equal(g?.code, "invalid-argument", nama);
    assert.match(g.message, pesan, nama);
  }
  assert.deepEqual(await soalUjian("u-na"), {});
});

test("tryout atau subtes tidak ditemukan", async () => {
  await seedBank("ts-1");
  let g = await galat(salinKe(admin, "u-tidak-ada", "pu", ["ts-1"]));
  assert.equal(g?.code, "not-found");
  assert.equal(g.message, "Tryout tidak ditemukan.");

  // Tryout diperiksa lebih dulu daripada butir bank.
  g = await galat(salinKe(admin, "u-tidak-ada", "pu", ["bank-tidak-ada"]));
  assert.equal(g.message, "Tryout tidak ditemukan.");

  await seedUjian("u-ts");
  g = await galat(salinKe(admin, "u-ts", "xx", ["ts-1"]));
  assert.equal(g?.code, "not-found");
  assert.equal(g.message, "Subtes tidak ditemukan.");
  assert.deepEqual(await soalUjian("u-ts"), {});
});

test("butir belum disetujui atau tidak ada menolak seluruh permintaan", async () => {
  const u = "u-status";
  await seedUjian(u);
  await seedBank("st-ok", "pg");
  await seedBank("st-ok2", "bs");
  await seedBank("st-draf", "pg", { status: "draf", ditinjauOleh: null, ditinjauPada: null });
  await seedBank("st-diajukan", "pg", { status: "diajukan", ditinjauOleh: null, ditinjauPada: null });
  await seedBank("st-revisi", "pg", { status: "perlu_revisi", ditinjauOleh: null, ditinjauPada: null });

  for (const id of ["st-draf", "st-diajukan", "st-revisi"]) {
    const g = await galat(salinKe(admin, u, "pu", ["st-ok", id, "st-ok2"]));
    assert.equal(g?.code, "failed-precondition", id);
    assert.equal(g.message, `Soal ${id} belum disetujui.`);
  }
  let g = await galat(salinKe(admin, u, "pu", ["st-ok", "st-hilang", "st-ok2"]));
  assert.equal(g?.code, "not-found");
  assert.equal(g.message, "Soal st-hilang tidak ditemukan.");

  // Yang pertama menurut urutan masukan yang dilaporkan.
  g = await galat(salinKe(admin, u, "pu", ["st-hilang", "st-draf"]));
  assert.equal(g.message, "Soal st-hilang tidak ditemukan.");
  g = await galat(salinKe(admin, u, "pu", ["st-draf", "st-hilang"]));
  assert.equal(g.message, "Soal st-draf belum disetujui.");

  // Butir yang sah dalam permintaan yang ditolak tidak tersentuh.
  assert.deepEqual(await soalUjian(u), {});
  assert.deepEqual((await alur.baca(`ujian/${u}`)).jumlahSoal, { pu: 0, pm: 0 });
  assert.deepEqual((await alur.baca("bank_soal/st-ok")).dipakaiDi, []);
  assert.deepEqual((await alur.baca("bank_soal/st-ok2")).dipakaiDi, []);
});

// ------------------------------------------------------------------ salinan

test("salin keempat tipe: dokumen meniru editor tryout, urutan, jumlahSoal, dipakaiDi", async () => {
  const u = "u-semua";
  await seedUjian(u, { jumlahSoal: { pu: 2, pm: 7 } });
  await seedSoalLama(u, [
    { id: "lama1", subtesId: "pu", urutan: 3 },
    { id: "lama2", subtesId: "pu", urutan: 5 },
    { id: "lamaPm", subtesId: "pm", urutan: 9 },
  ]);
  const ids = ["sm-pg", "sm-pgk", "sm-bs", "sm-isian"];
  const lama = { dipakaiDi: [{ ujianId: "tryout-lain", soalId: "b-sm-pg" }] };
  await seedBank("sm-pg", "pg", lama);
  await seedBank("sm-pgk", "pgk");
  await seedBank("sm-bs", "bs");
  await seedBank("sm-isian", "isian");
  const ujianSebelum = await alur.baca(`ujian/${u}`);
  const bankSebelum = Object.fromEntries(await Promise.all(ids.map(async (id) => [id, await alur.baca(`bank_soal/${id}`)])));
  const soalLamaSebelum = await soalUjian(u);

  const r = await salinKe(admin, u, "pu", ids);
  assert.deepEqual(periksaKeluaran("kelolaBankSoal", r, "salinKeTryout"), []);
  assert.deepEqual(r, { disalin: 4, dilewati: [] });

  const soal = await soalUjian(u);
  assert.deepEqual(Object.keys(soal).sort(), ["b-sm-bs", "b-sm-isian", "b-sm-pg", "b-sm-pgk", "lama1", "lama2", "lamaPm"]);
  for (const id of ["lama1", "lama2", "lamaPm"]) assert.deepEqual(soal[id], soalLamaSebelum[id], `${id} tidak boleh berubah`);
  for (const id of ids) assert.deepEqual(Object.keys(soal[`b-${id}`]).sort(), KOLOM_SOAL, `${id}: kolom sama dengan editor`);

  const opsiBank = [["A", "3"], ["B", "4"], ["C", "5"], ["D", "6"], ["E", "7"]].map(([id, teks]) => ({ id, teks }));
  const umum = { subtesId: "pu", stimulusId: null, teks: "Berapakah 2 + 2?", pembahasan: "Dua ditambah dua sama dengan empat." };
  assert.deepEqual(soal["b-sm-pg"], { ...umum, urutan: 6, tipe: "pg", opsi: opsiBank, pernyataan: [], labelBs: ["Benar", "Salah"], kunci: "B" });
  assert.deepEqual(soal["b-sm-pgk"], { ...umum, urutan: 7, tipe: "pgk", opsi: opsiBank, pernyataan: [], labelBs: ["Benar", "Salah"], kunci: ["A", "C"] });
  assert.deepEqual(soal["b-sm-bs"], {
    ...umum,
    urutan: 8,
    tipe: "bs",
    opsi: [],
    pernyataan: [{ id: "p1", teks: "Dua adalah bilangan genap." }, { id: "p2", teks: "Tiga adalah bilangan genap." }],
    labelBs: ["Benar", "Salah"],
    kunci: { p1: true, p2: false },
  });
  assert.deepEqual(soal["b-sm-isian"], {
    ...umum,
    urutan: 9,
    tipe: "isian",
    opsi: [],
    pernyataan: [],
    labelBs: ["Benar", "Salah"],
    kunci: { jawaban: ["4"], numerik: true, toleransi: 0 },
  });
  const teksSoal = JSON.stringify(soal);
  assert.ok(!teksSoal.includes("uid-tentor-1") && !teksSoal.includes("Budi Contoh"), "data penulis tidak ikut tersalin");

  // jumlahSoal naik tepat sebesar yang disalin; peta lain dan kolom lain tryout tidak tertimpa.
  const ujian = await alur.baca(`ujian/${u}`);
  assert.deepEqual(ujian.jumlahSoal, { pu: 6, pm: 7 });
  assert.deepEqual(mentah({ ...ujian, jumlahSoal: null }), mentah({ ...ujianSebelum, jumlahSoal: null }));

  // dipakaiDi terisi (jejak lama dipertahankan); isi lain butir bank, termasuk diperbarui, tidak berubah.
  for (const id of ids) {
    const sesudah = await alur.baca(`bank_soal/${id}`);
    const harap = [...bankSebelum[id].dipakaiDi, { ujianId: u, soalId: `b-${id}` }];
    assert.deepEqual(sesudah.dipakaiDi, harap, `${id}: dipakaiDi`);
    assert.deepEqual(mentah({ ...sesudah, dipakaiDi: null }), mentah({ ...bankSebelum[id], dipakaiDi: null }), `${id}: kolom lain tidak berubah`);
    assert.deepEqual(periksaBentukDokumen("bankSoal", sesudah, id), [], `${id}: tetap dokumen bank yang sah`);
  }

  // Pemanggilan ulang: idempoten.
  const soalSebelum = await soalUjian(u);
  const ulang = await salinKe(admin, u, "pu", ids);
  assert.deepEqual(ulang, { disalin: 0, dilewati: ids.map((id) => ({ id, alasan: SUDAH })) });
  assert.deepEqual(await soalUjian(u), soalSebelum);
  assert.deepEqual((await alur.baca(`ujian/${u}`)).jumlahSoal, { pu: 6, pm: 7 });
  for (const id of ids) assert.equal((await alur.baca(`bank_soal/${id}`)).dipakaiDi.filter((x) => x.ujianId === u).length, 1, `${id}: tanpa duplikat`);
});

test("butir yang tidak lolos validasi dilewati, sisanya disalin", async () => {
  const u = "u-valid";
  await seedUjian(u, { jumlahSoal: { pu: 1, pm: 0 } });
  await seedSoalLama(u, [{ id: "lama", subtesId: "pu", urutan: 4 }]);
  await seedBank("va-ok1", "pg");
  await seedBank("va-kunci", "pg", { kunci: "Z" });
  await seedBank("va-opsi", "pg", { opsi: [{ id: "A", teks: "Satu" }], kunci: "A" });
  await seedBank("va-bs", "bs", { kunci: { p1: true } });
  await seedBank("va-angka", "isian", { kunci: { jawaban: ["empat"], numerik: true } });
  await seedBank("va-pgk", "pgk", { kunci: ["A", "A"] });
  await seedBank("va-ok2", "isian");
  const ids = ["va-ok1", "va-kunci", "va-opsi", "va-bs", "va-angka", "va-pgk", "va-ok2"];

  const r = await salinKe(admin, u, "pu", ids);
  assert.deepEqual(periksaKeluaran("kelolaBankSoal", r, "salinKeTryout"), []);
  assert.equal(r.disalin, 2);
  assert.deepEqual(r.dilewati, [
    { id: "va-kunci", alasan: "Kunci harus salah satu pilihan jawaban." },
    { id: "va-opsi", alasan: "Pilihan jawaban belum lengkap." },
    { id: "va-bs", alasan: "Kunci harus benar atau salah untuk setiap pernyataan." },
    { id: "va-angka", alasan: "Kunci isian angka harus angka yang jelas, tanpa titik ribuan." },
    { id: "va-pgk", alasan: "Kunci harus berupa daftar pilihan jawaban tanpa duplikat." },
  ]);

  const soal = await soalUjian(u);
  assert.deepEqual(Object.keys(soal).sort(), ["b-va-ok1", "b-va-ok2", "lama"]);
  assert.deepEqual([soal["b-va-ok1"].urutan, soal["b-va-ok2"].urutan], [5, 6], "urutan lanjut tanpa lubang");
  assert.deepEqual((await alur.baca(`ujian/${u}`)).jumlahSoal, { pu: 3, pm: 0 });
  for (const id of ["va-kunci", "va-opsi", "va-bs", "va-angka", "va-pgk"]) assert.deepEqual((await alur.baca(`bank_soal/${id}`)).dipakaiDi, [], `${id} tidak ditandai terpakai`);
  for (const id of ["va-ok1", "va-ok2"]) assert.deepEqual((await alur.baca(`bank_soal/${id}`)).dipakaiDi, [{ ujianId: u, soalId: `b-${id}` }]);

  // Ulang: yang sudah disalin dilewati dengan alasan "sudah disalin", yang rusak tetap rusak.
  const ulang = await salinKe(admin, u, "pu", ids);
  assert.equal(ulang.disalin, 0);
  assert.deepEqual(
    ulang.dilewati.map((d) => d.alasan === SUDAH),
    [true, false, false, false, false, false, true],
  );
  assert.deepEqual((await alur.baca(`ujian/${u}`)).jumlahSoal, { pu: 3, pm: 0 });
});

test('keadaan "sudah disalin" ditentukan dari dokumen target, bukan dari dipakaiDi', async () => {
  const u = "u-target";
  await seedUjian(u, { jumlahSoal: { pu: 1, pm: 0 } });
  // (a) dipakaiDi menyebut tryout ini tetapi dokumen target tidak ada: tetap disalin.
  await seedBank("tg-jejak", "pg", { dipakaiDi: [{ ujianId: u, soalId: "b-tg-jejak" }] });
  // (b) dokumen target ada tetapi dipakaiDi kosong: dilewati.
  await seedBank("tg-ada", "pg");
  await seedSoalLama(u, [{ id: "b-tg-ada", subtesId: "pu", urutan: 1 }]);

  const r = await salinKe(admin, u, "pu", ["tg-jejak", "tg-ada"]);
  assert.deepEqual(r, { disalin: 1, dilewati: [{ id: "tg-ada", alasan: SUDAH }] });
  assert.deepEqual((await alur.baca(`ujian/${u}`)).jumlahSoal, { pu: 2, pm: 0 });
  const soal = await soalUjian(u);
  assert.equal(soal["b-tg-jejak"].urutan, 2);
  assert.equal(soal["b-tg-ada"].teks, "Soal lama b-tg-ada", "dokumen target yang ada tidak ditimpa");
  assert.deepEqual((await alur.baca("bank_soal/tg-jejak")).dipakaiDi, [{ ujianId: u, soalId: "b-tg-jejak" }], "arrayUnion tidak menggandakan");
  assert.deepEqual((await alur.baca("bank_soal/tg-ada")).dipakaiDi, [], "butir yang dilewati tidak diubah");
});

test("tryout tanpa jumlahSoal dan subtes lain: hanya jalur subtes tujuan yang bertambah", async () => {
  const u = "u-tanpa-jumlah";
  await seedUjian(u, { jumlahSoal: null });
  await seedBank("tj-1");
  await seedBank("tj-2", "bs");
  assert.deepEqual(await salinKe(admin, u, "pm", ["tj-1", "tj-2"]), { disalin: 2, dilewati: [] });
  assert.deepEqual((await alur.baca(`ujian/${u}`)).jumlahSoal, { pm: 2 });
  const soal = await soalUjian(u);
  assert.deepEqual([soal["b-tj-1"].subtesId, soal["b-tj-1"].urutan, soal["b-tj-2"].urutan], ["pm", 1, 2]);

  // Butir yang sama ke subtes lain di tryout yang sama: dokumen target berid sama sudah ada.
  const lain = await salinKe(admin, u, "pu", ["tj-1"]);
  assert.deepEqual(lain, { disalin: 0, dilewati: [{ id: "tj-1", alasan: SUDAH }] });
  assert.deepEqual((await alur.baca(`ujian/${u}`)).jumlahSoal, { pm: 2 });
});

test("pencarian urutan: nomor tertinggi di subtes itu saja yang dipakai, dan salinan baru ikut menaikkannya", async () => {
  const u = "u-urutan";
  await seedUjian(u, { jumlahSoal: { pu: 3, pm: 1 } });
  await seedSoalLama(u, [
    { id: "p1", subtesId: "pu", urutan: 1 },
    { id: "p2", subtesId: "pu", urutan: 40 },
    { id: "p3", subtesId: "pu", urutan: 2 },
    { id: "m1", subtesId: "pm", urutan: 99 },
  ]);
  for (const id of ["ur-1", "ur-2", "ur-3"]) await seedBank(id);
  await salinKe(admin, u, "pu", ["ur-2", "ur-1"]);
  await salinKe(admin, u, "pu", ["ur-3"]);
  const soal = await soalUjian(u);
  assert.deepEqual([soal["b-ur-2"].urutan, soal["b-ur-1"].urutan, soal["b-ur-3"].urutan], [41, 42, 43], "mengikuti urutan soalIds lalu lanjut");
});

test("butir yang sama ke dua tryout: dua dokumen target dan dua entri dipakaiDi", async () => {
  await seedUjian("u-dua-a");
  await seedUjian("u-dua-b");
  await seedBank("dua-1");
  assert.deepEqual(await salinKe(admin, "u-dua-a", "pu", ["dua-1"]), { disalin: 1, dilewati: [] });
  assert.deepEqual(await salinKe(admin, "u-dua-b", "pm", ["dua-1"]), { disalin: 1, dilewati: [] });
  assert.deepEqual((await alur.baca("bank_soal/dua-1")).dipakaiDi, [
    { ujianId: "u-dua-a", soalId: "b-dua-1" },
    { ujianId: "u-dua-b", soalId: "b-dua-1" },
  ]);
  assert.deepEqual((await alur.baca("ujian/u-dua-a")).jumlahSoal, { pu: 1, pm: 0 });
  assert.deepEqual((await alur.baca("ujian/u-dua-b")).jumlahSoal, { pu: 0, pm: 1 });
  assert.equal((await soalUjian("u-dua-b"))["b-dua-1"].subtesId, "pm");
});

test("dipakaiDi yang sudah penuh tidak ditambah dan salinan tetap berhasil", async () => {
  const u = "u-penuh";
  await seedUjian(u);
  const penuh = Array.from({ length: 500 }, (_, i) => ({ ujianId: `tryout-${i}`, soalId: "b-pn-1" }));
  await seedBank("pn-1", "pg", { dipakaiDi: penuh });
  await seedBank("pn-2", "pg");
  assert.deepEqual(await salinKe(admin, u, "pu", ["pn-1", "pn-2"]), { disalin: 2, dilewati: [] });
  const sesudah = await alur.baca("bank_soal/pn-1");
  assert.equal(sesudah.dipakaiDi.length, 500, "daftar tidak melewati batas skema");
  assert.deepEqual(periksaBentukDokumen("bankSoal", sesudah, "pn-1"), []);
  assert.deepEqual((await alur.baca("bank_soal/pn-2")).dipakaiDi, [{ ujianId: u, soalId: "b-pn-2" }]);
  assert.ok((await soalUjian(u))["b-pn-1"], "soal tetap tersalin");
});

// ------------------------------------------------------------------ stimulus

const BACAAN = { judul: "Bacaan Satu", teks: "Teks bacaan satu." };

test("stimulus: anggota satu kelompok berbagi satu stimulus yang dibuat sekali", async () => {
  const u = "u-stim";
  await seedUjian(u);
  const g1 = { stimulus: BACAAN, kelompok: "g1" };
  await seedBank("sg-a", "pg", g1);
  await seedBank("sg-b", "pgk", g1);
  await seedBank("sg-c", "bs", g1);
  await seedBank("sg-lain", "pg", { stimulus: { judul: "Bacaan Dua", teks: "Teks bacaan dua." }, kelompok: "g2" });
  await seedBank("sg-tanpa", "pg", { stimulus: null, kelompok: "" });
  await seedBank("sg-sendiri", "isian", { stimulus: { judul: "Bacaan Tiga", teks: "Teks tiga." }, kelompok: "" });

  const ids = ["sg-a", "sg-lain", "sg-b", "sg-tanpa", "sg-c", "sg-sendiri"];
  const r = await salinKe(admin, u, "pu", ids);
  assert.deepEqual(r, { disalin: 6, dilewati: [] });

  const soal = await soalUjian(u);
  const stimulus = await stimulusUjian(u);
  assert.equal(Object.keys(stimulus).length, 3, "kelompok g1 satu, g2 satu, butir sendiri satu");
  for (const s of Object.values(stimulus)) assert.deepEqual(Object.keys(s).sort(), ["judul", "subtesId", "teks"]);

  const sid = (id) => soal[`b-${id}`].stimulusId;
  assert.equal(sid("sg-a"), sid("sg-b"));
  assert.equal(sid("sg-a"), sid("sg-c"));
  assert.notEqual(sid("sg-a"), sid("sg-lain"));
  assert.notEqual(sid("sg-a"), sid("sg-sendiri"));
  assert.equal(sid("sg-tanpa"), null);
  assert.deepEqual(stimulus[sid("sg-a")], { subtesId: "pu", judul: "Bacaan Satu", teks: "Teks bacaan satu." });
  assert.deepEqual(stimulus[sid("sg-lain")], { subtesId: "pu", judul: "Bacaan Dua", teks: "Teks bacaan dua." });
  assert.deepEqual(stimulus[sid("sg-sendiri")], { subtesId: "pu", judul: "Bacaan Tiga", teks: "Teks tiga." });
  assert.match(sid("sg-a"), /^b-[0-9a-f]{16}$/);

  // Anggota kelompok yang disalin kemudian memakai stimulus yang sudah ada, tanpa membuat yang baru.
  await seedBank("sg-d", "pg", g1);
  assert.deepEqual(await salinKe(admin, u, "pu", ["sg-d"]), { disalin: 1, dilewati: [] });
  const sesudah = await stimulusUjian(u);
  assert.deepEqual(Object.keys(sesudah).sort(), Object.keys(stimulus).sort());
  assert.equal((await soalUjian(u))["b-sg-d"].stimulusId, sid("sg-a"));

  // Kelompok sama tetapi bacaan lain (penulis berbeda memakai nama yang sama): tidak tertukar.
  await seedBank("sg-e", "pg", { stimulus: { judul: "Bacaan Satu", teks: "Isi yang sama sekali berbeda." }, kelompok: "g1" });
  assert.deepEqual(await salinKe(admin, u, "pu", ["sg-e"]), { disalin: 1, dilewati: [] });
  const tiga = await stimulusUjian(u);
  assert.equal(Object.keys(tiga).length, 4);
  assert.notEqual((await soalUjian(u))["b-sg-e"].stimulusId, sid("sg-a"));
});

test("stimulus tanpa kelompok: soal yang dihapus dari tryout lalu disalin lagi memakai bacaan yang sudah dibetulkan di bank (A-228)", async () => {
  const u = "u-stim-ulang";
  await seedUjian(u);
  await seedBank("su-a", "pg", { stimulus: { judul: "Bacaan", teks: "Ada salah ketik." }, kelompok: "" });
  await seedBank("su-b", "pg", { stimulus: { judul: "Bacaan", teks: "Ada salah ketik." }, kelompok: "" });
  assert.deepEqual(await salinKe(admin, u, "pu", ["su-a", "su-b"]), { disalin: 2, dilewati: [] });
  const awal = await soalUjian(u);
  assert.equal(awal["b-su-a"].stimulusId, awal["b-su-b"].stimulusId, "bacaan yang sama dipakai bersama");

  await alur.seed(async (db) => {
    await updateDoc(doc(db, "bank_soal/su-a"), { stimulus: { judul: "Bacaan", teks: "Sudah betul." } });
    await deleteDoc(doc(db, `ujian/${u}/soal/b-su-a`));
  });
  assert.deepEqual(await salinKe(admin, u, "pu", ["su-a"]), { disalin: 1, dilewati: [] });
  const stimulus = await stimulusUjian(u);
  const soal = await soalUjian(u);
  assert.equal(stimulus[soal["b-su-a"].stimulusId].teks, "Sudah betul.");
  assert.equal(stimulus[soal["b-su-b"].stimulusId].teks, "Ada salah ketik.", "salinan soal lain tidak berubah");
});

test("stimulus: satu bacaan di dua subtes tryout menjadi dua dokumen, masing-masing milik subtesnya", async () => {
  const u = "u-stim2";
  await seedUjian(u);
  const g = { stimulus: BACAAN, kelompok: "g1" };
  await seedBank("s2-a", "pg", g);
  await seedBank("s2-b", "pg", g);
  await salinKe(admin, u, "pu", ["s2-a"]);
  await salinKe(admin, u, "pm", ["s2-b"]);
  const soal = await soalUjian(u);
  const stimulus = await stimulusUjian(u);
  assert.equal(Object.keys(stimulus).length, 2);
  assert.notEqual(soal["b-s2-a"].stimulusId, soal["b-s2-b"].stimulusId);
  assert.equal(stimulus[soal["b-s2-a"].stimulusId].subtesId, "pu");
  assert.equal(stimulus[soal["b-s2-b"].stimulusId].subtesId, "pm");
});

test("stimulus: butir pertama kelompok yang tidak sah tidak membuat stimulus yatim", async () => {
  const u = "u-stim3";
  await seedUjian(u);
  const g = { stimulus: BACAAN, kelompok: "g1" };
  await seedBank("s3-rusak", "pg", { ...g, kunci: "Z" });
  await seedBank("s3-ok", "pg", g);
  const r = await salinKe(admin, u, "pu", ["s3-rusak", "s3-ok"]);
  assert.equal(r.disalin, 1);
  assert.deepEqual(r.dilewati.map((d) => d.id), ["s3-rusak"]);
  assert.equal(Object.keys(await stimulusUjian(u)).length, 1);

  // Seluruh kelompok rusak: tidak ada stimulus sama sekali.
  const v = "u-stim4";
  await seedUjian(v);
  await seedBank("s4-rusak1", "pg", { ...g, kunci: "Z" });
  await seedBank("s4-rusak2", "pg", { ...g, teks: "" });
  const r2 = await salinKe(admin, v, "pu", ["s4-rusak1", "s4-rusak2"]);
  assert.equal(r2.disalin, 0);
  assert.deepEqual(await stimulusUjian(v), {});
});

// ------------------------------------------------------------------ gambar

test("gambar bank pada teks, pilihan, pembahasan, dan bacaan disalin ke soal/{ujianId}/ dan URL ditulis ulang", async () => {
  const u = "u-gambar";
  await seedUjian(u);
  const uidTentor = "uid-tentor-gambar";
  const g1 = await unggah(`bank/${uidTentor}/1700000001-grafik.png`, "image/png", PNG("g1"));
  const g2 = await unggah(`bank/${uidTentor}/1700000002-tabel.jpg`, "image/jpeg", JPEG("g2"));
  const g3 = await unggah(`bank/${uidTentor}/1700000003-bahas.webp`, "image/webp", WEBP("g3"));
  const situs = "https://kertaskosong.id/gambar/diagram.png";
  await seedBank("gb-1", "pg", {
    teks: `Perhatikan grafik.\n![gambar](${g1.url})\nBerapakah nilainya? ![situs](${situs})`,
    opsi: [{ id: "A", teks: `![a](${g2.url})` }, { id: "B", teks: "Dua" }, { id: "C", teks: "Tiga" }],
    kunci: "A",
    pembahasan: `Lihat ![b](${g3.url})`,
    stimulus: { judul: "Bacaan Bergambar", teks: `Bacaan ![c](${g1.url})` },
    kelompok: "gg1",
  });
  const sebelumBank = await alur.baca("bank_soal/gb-1");

  const r = await salinKe(admin, u, "pu", ["gb-1"]);
  assert.deepEqual(r, { disalin: 1, dilewati: [] });

  const soal = (await soalUjian(u))["b-gb-1"];
  const stimulus = (await stimulusUjian(u))[soal.stimulusId];
  const urlTeks = urlGambar(soal.teks);
  assert.equal(urlTeks.length, 2);
  assert.equal(urlTeks[1], situs, "gambar dari situs sendiri dibiarkan");
  const urlOpsi = urlGambar(soal.opsi[0].teks)[0];
  const urlBahas = urlGambar(soal.pembahasan)[0];
  const urlStim = urlGambar(stimulus.teks)[0];

  const baru = [urlTeks[0], urlOpsi, urlBahas];
  const awal = { [urlTeks[0]]: g1, [urlOpsi]: g2, [urlBahas]: g3 };
  for (const url of baru) {
    const path = jalurDariUrl(url);
    assert.match(path, new RegExp(`^soal/${u}/\\d+-b-[0-9a-f]{12}\\.(png|jpg|webp)$`), "berkas baru di folder tryout");
    assert.ok(!url.includes("bank%2F"), "tidak lagi menunjuk berkas bank");
    const asal = awal[url];
    const berkas = bucket.file(path);
    const [isi] = await berkas.download();
    assert.deepEqual(isi, asal.data, `${path}: isi sama dengan berkas bank`);
    const [meta] = await berkas.getMetadata();
    assert.ok(meta.contentType.startsWith("image/"), `${path}: tipe berkas gambar`);
    const token = new URL(url).searchParams.get("token");
    assert.ok(token && meta.metadata?.firebaseStorageDownloadTokens?.split(",").includes(token), "token URL cocok dengan token berkas");
    assert.notEqual(token, asal.token, "token baru, bukan token berkas bank");
    // URL yang tertanam benar-benar bisa dimuat (seperti elemen gambar di peserta).
    const res = await fetch(url);
    assert.equal(res.status, 200, `${path}: bisa diunduh lewat URL tertanam`);
    assert.deepEqual(Buffer.from(await res.arrayBuffer()), asal.data);
  }
  assert.equal(urlStim, urlTeks[0], "gambar yang sama di soal dan bacaan memakai satu salinan");
  assert.equal((await bucket.file(jalurDariUrl(urlTeks[0])).getMetadata())[0].contentType, "image/png");
  assert.equal((await bucket.file(jalurDariUrl(urlOpsi)).getMetadata())[0].contentType, "image/jpeg");
  assert.equal((await bucket.file(jalurDariUrl(urlBahas)).getMetadata())[0].contentType, "image/webp");

  // Tepat tiga berkas baru (satu per gambar sumber) dan berkas bank tidak disentuh.
  assert.equal((await berkasDi(`soal/${u}/`)).length, 3);
  for (const g of [g1, g2, g3]) {
    const [isi] = await bucket.file(g.path).download();
    assert.deepEqual(isi, g.data, "berkas bank tetap ada dan utuh");
  }
  // Butir bank sendiri tetap menunjuk berkas bank (hanya salinannya yang ditulis ulang).
  assert.equal((await alur.baca("bank_soal/gb-1")).teks, sebelumBank.teks);

  // Panggil ulang: tidak ada salinan gambar baru.
  const ulang = await salinKe(admin, u, "pu", ["gb-1"]);
  assert.deepEqual(ulang, { disalin: 0, dilewati: [{ id: "gb-1", alasan: SUDAH }] });
  assert.equal((await berkasDi(`soal/${u}/`)).length, 3, "panggilan ulang tidak menyalin gambar lagi");
});

test("gambar yang tidak bisa disalin membuat butir dilewati; butir lain tetap disalin; tidak ada berkas yatim", async () => {
  const u = "u-gambar-gagal";
  await seedUjian(u, { jumlahSoal: { pu: 0, pm: 0 } });
  const uid = "uid-tentor-gagal";
  const baik = await unggah(`bank/${uid}/1700000010-baik.png`, "image/png", PNG("baik"));
  const baik2 = await unggah(`bank/${uid}/1700000011-baik2.png`, "image/png", PNG("baik2"));
  const hilang = urlUnduhan(`bank/${uid}/tidak-pernah-ada.png`, "tokenpalsu");
  const pdf = await unggah(`bank/${uid}/dokumen.png`, "application/pdf", Buffer.from("%PDF-1.4 isi uji palsu"));
  const svg = await unggah(`bank/${uid}/vektor.png`, "image/png", Buffer.from('<svg xmlns="http://www.w3.org/2000/svg"></svg>'));
  const gif = await unggah(`bank/${uid}/anim.gif`, "image/gif", Buffer.from("GIF89a\x01\x00\x01\x00\x00\x00\x00 isi uji"));
  const besar = await unggah(`bank/${uid}/besar.png`, "image/png", Buffer.concat([PNG("besar"), Buffer.alloc(2 * 1024 * 1024)]));
  const foto = await unggah("foto/prog-uji/uid-pendaftar/formal", "image/jpeg", JPEG("foto-formal"));
  const materi = await unggah("materi/prog-uji/A_pu_1/A_pu_1_1.png", "image/png", PNG("materi"));
  const soalLain = await unggah("soal/u-lain/satu.png", "image/png", PNG("soal-lain"));
  const bankLain = `http://${HOST_STORAGE}/v0/b/${BUCKET}/o/${encodeURIComponent("bank/../foto/prog-uji/uid-pendaftar/formal")}?alt=media`;
  const bucketLain = urlUnduhan(`bank/${uid}/1700000010-baik.png`, baik.token, "proyek-lain.appspot.com");

  const gambar = (url) => `![gambar](${url})`;
  const butir = {
    "gg-baik": { teks: `Soal ${gambar(baik.url)}` },
    "gg-hilang": { teks: `Soal ${gambar(hilang)}` },
    "gg-sebagian": { teks: `Soal ${gambar(baik2.url)}`, pembahasan: `Bahas ${gambar(hilang)}` },
    "gg-pdf": { teks: gambar(pdf.url) },
    "gg-svg": { teks: gambar(svg.url) },
    "gg-gif": { teks: gambar(gif.url) },
    "gg-besar": { teks: gambar(besar.url) },
    "gg-foto": { teks: gambar(foto.url) },
    "gg-materi": { teks: gambar(materi.url) },
    "gg-soal-lain": { teks: gambar(soalLain.url) },
    "gg-traversal": { teks: gambar(bankLain) },
    "gg-luar": { teks: gambar("https://i.imgur.com/contoh.png") },
    "gg-http": { teks: gambar("http://contoh.id/gambar.png") },
    "gg-skrip": { teks: gambar("javascript:alert(1)") },
    "gg-data": { teks: gambar("data:image/svg+xml;base64,PHN2Zz48L3N2Zz4=") },
    "gg-relatif": { teks: gambar("gambar.png") },
    "gg-bucket-lain": { teks: gambar(bucketLain) },
    "gg-opsi": { opsi: [{ id: "A", teks: gambar(hilang) }, { id: "B", teks: "Dua" }], kunci: "A" },
    "gg-bacaan": { stimulus: { judul: "J", teks: gambar(hilang) }, kelompok: "kg" },
    "gg-akhir": { teks: "Soal tanpa gambar" },
  };
  for (const [id, isi] of Object.entries(butir)) await seedBank(id, "pg", isi);

  const ids = Object.keys(butir);
  const r = await salinKe(admin, u, "pu", ids);
  assert.deepEqual(periksaKeluaran("kelolaBankSoal", r, "salinKeTryout"), []);
  assert.equal(r.disalin, 2, "hanya butir sehat yang disalin");
  const dilewati = Object.fromEntries(r.dilewati.map((d) => [d.id, d.alasan]));
  const harapUlang = ["gg-hilang", "gg-sebagian", "gg-pdf", "gg-svg", "gg-gif", "gg-besar", "gg-foto", "gg-materi", "gg-soal-lain", "gg-traversal", "gg-bucket-lain", "gg-opsi", "gg-bacaan"];
  assert.equal(dilewati["gg-luar"], "Gambar dari situs luar tidak tampil di portal. Unggah gambarnya.");
  for (const id of harapUlang) assert.equal(dilewati[id], GAMBAR_ULANG, id);
  for (const id of ["gg-http", "gg-skrip", "gg-data", "gg-relatif"]) assert.equal(dilewati[id], GAMBAR_HTTPS, id);
  assert.equal(Object.keys(dilewati).length, ids.length - 2);

  const soal = await soalUjian(u);
  assert.deepEqual(Object.keys(soal).sort(), ["b-gg-akhir", "b-gg-baik"]);
  assert.deepEqual([soal["b-gg-baik"].urutan, soal["b-gg-akhir"].urutan], [1, 2]);
  assert.deepEqual((await alur.baca(`ujian/${u}`)).jumlahSoal, { pu: 2, pm: 0 });
  assert.deepEqual(await stimulusUjian(u), {}, "stimulus butir yang dilewati tidak dibuat");

  // Hanya satu berkas baru: gambar butir sehat. Salinan sementara (gg-sebagian) sudah dibuang.
  const baru = await berkasDi(`soal/${u}/`);
  assert.equal(baru.length, 1, JSON.stringify(baru));
  assert.equal(jalurDariUrl(urlGambar(soal["b-gg-baik"].teks)[0]), baru[0]);

  // Foto, materi, dan berkas tryout lain tidak disalin ke mana pun dan tidak berubah.
  assert.deepEqual(await berkasDi("soal/u-lain/"), ["soal/u-lain/satu.png"]);
  for (const g of [foto, materi]) assert.deepEqual((await bucket.file(g.path).download())[0], g.data);
  for (const id of harapUlang) assert.deepEqual((await alur.baca(`bank_soal/${id}`)).dipakaiDi, [], `${id} tidak ditandai terpakai`);
});

test("gambar yang sama dipakai banyak butir disalin sekali per panggilan", async () => {
  const u = "u-gambar-bersama";
  await seedUjian(u);
  const g = await unggah("bank/uid-tentor-bersama/1700000020-bersama.png", "image/png", PNG("bersama"));
  for (const id of ["gs-1", "gs-2", "gs-3"]) await seedBank(id, "pg", { teks: `Soal ${id} ![g](${g.url})` });
  const r = await salinKe(admin, u, "pu", ["gs-1", "gs-2", "gs-3"]);
  assert.deepEqual(r, { disalin: 3, dilewati: [] });
  assert.equal((await berkasDi(`soal/${u}/`)).length, 1);
  const soal = await soalUjian(u);
  assert.equal(new Set(Object.values(soal).map((s) => urlGambar(s.teks)[0])).size, 1);
});

// ------------------------------------------------------------------ konkurensi

test("KONKURENSI: panggilan serentak dengan butir yang sama menghasilkan tepat satu soal per butir dan jumlahSoal naik sekali", async () => {
  for (const [putaran, klien] of [[1, [admin, admin2]], [2, [admin2, admin]], [3, [admin, admin2, admin, admin2]]]) {
    const u = `u-konk-${putaran}`;
    await seedUjian(u, { jumlahSoal: { pu: 1, pm: 5 } });
    await seedSoalLama(u, [{ id: "lama", subtesId: "pu", urutan: 7 }]);
    const gambar = await unggah(`bank/uid-tentor-konk/17000001${putaran}0-konk.png`, "image/png", PNG(`konk${putaran}`));
    const g = { stimulus: BACAAN, kelompok: "kk" };
    const butir = {
      [`kn${putaran}-a`]: ["pg", { ...g, teks: `Soal ![g](${gambar.url})` }],
      [`kn${putaran}-b`]: ["pgk", g],
      [`kn${putaran}-c`]: ["bs", g],
      [`kn${putaran}-d`]: ["isian", { stimulus: { judul: "Lain", teks: "Teks lain." }, kelompok: "" }],
      [`kn${putaran}-e`]: ["pg", {}],
      [`kn${putaran}-rusak`]: ["pg", { kunci: "Z" }],
    };
    for (const [id, [tipe, isi]] of Object.entries(butir)) await seedBank(id, tipe, isi);
    const ids = Object.keys(butir);

    const hasil = await Promise.all(klien.map((k) => salinKe(k, u, "pu", ids)));
    const jumlahDisalin = hasil.reduce((n, h) => n + h.disalin, 0);
    assert.equal(jumlahDisalin, 5, `putaran ${putaran}: tiap butir sah disalin tepat sekali di seluruh panggilan`);
    for (const h of hasil) assert.deepEqual(periksaKeluaran("kelolaBankSoal", h, "salinKeTryout"), []);
    // Setiap butir sah dilaporkan disalin oleh satu panggilan dan dilewati "sudah disalin" oleh yang lain.
    for (const h of hasil) {
      for (const d of h.dilewati) assert.ok(d.alasan === SUDAH || d.id === `kn${putaran}-rusak`, `${d.id}: ${d.alasan}`);
    }

    const soal = await soalUjian(u);
    const idSoal = Object.keys(soal).filter((id) => id.startsWith("b-")).sort();
    assert.deepEqual(idSoal, ["a", "b", "c", "d", "e"].map((x) => `b-kn${putaran}-${x}`));
    assert.deepEqual(
      Object.values(soal).filter((s) => s.urutan > 7).map((s) => s.urutan).sort((x, y) => x - y),
      [8, 9, 10, 11, 12],
      "nomor urut tanpa lubang dan tanpa kembar",
    );
    assert.deepEqual((await alur.baca(`ujian/${u}`)).jumlahSoal, { pu: 6, pm: 5 }, "jumlahSoal naik sekali");
    for (const x of ["a", "b", "c", "d", "e"]) {
      const bank = await alur.baca(`bank_soal/kn${putaran}-${x}`);
      assert.equal(bank.dipakaiDi.filter((e) => e.ujianId === u).length, 1, `kn${putaran}-${x}: dipakaiDi tepat satu`);
    }
    assert.deepEqual((await alur.baca(`bank_soal/kn${putaran}-rusak`)).dipakaiDi, []);
    assert.equal(Object.keys(await stimulusUjian(u)).length, 2, "stimulus kelompok dibuat sekali, ditambah satu butir sendiri");
    const stimulusKelompok = new Set(["a", "b", "c"].map((x) => soal[`b-kn${putaran}-${x}`].stimulusId));
    assert.equal(stimulusKelompok.size, 1);
    // Salinan gambar milik panggilan yang kalah sudah dibuang: tepat satu berkas untuk satu gambar.
    const berkas = await berkasDi(`soal/${u}/`);
    assert.equal(berkas.length, 1, `putaran ${putaran}: ${JSON.stringify(berkas)}`);
    assert.equal(jalurDariUrl(urlGambar(soal[`b-kn${putaran}-a`].teks)[0]), berkas[0], "dokumen menunjuk berkas yang tersisa");
    assert.equal((await fetch(urlGambar(soal[`b-kn${putaran}-a`].teks)[0])).status, 200);
  }
});

test("KONKURENSI: dua panggilan serentak dengan butir berbeda sama-sama berhasil dan jumlahSoal naik sebesar jumlah keduanya", async () => {
  const u = "u-konk-beda";
  await seedUjian(u, { jumlahSoal: { pu: 0, pm: 0 } });
  const sisi1 = ["kb-1", "kb-2", "kb-3"];
  const sisi2 = ["kb-4", "kb-5"];
  for (const id of [...sisi1, ...sisi2]) await seedBank(id);
  const [a, b] = await Promise.all([salinKe(admin, u, "pu", sisi1), salinKe(admin2, u, "pu", sisi2)]);
  assert.deepEqual([a.disalin, b.disalin], [3, 2]);
  assert.deepEqual((await alur.baca(`ujian/${u}`)).jumlahSoal, { pu: 5, pm: 0 });
  const soal = await soalUjian(u);
  assert.equal(Object.keys(soal).length, 5);
  assert.deepEqual(Object.values(soal).map((s) => s.urutan).sort((x, y) => x - y), [1, 2, 3, 4, 5], "tanpa nomor kembar");
});

// ------------------------------------------------------------------ batas 100 butir

test("100 butir sekaligus (masing-masing dengan stimulus sendiri) muat dalam satu transaksi", async () => {
  const u = "u-seratus";
  await seedUjian(u, { jumlahSoal: { pu: 0, pm: 0 } });
  const ids = Array.from({ length: 100 }, (_, i) => `sr-${String(i + 1).padStart(3, "0")}`);
  await alur.seed(async (db) => {
    await Promise.all(
      ids.map((id, i) =>
        setDoc(doc(db, `bank_soal/${id}`), dataBank(["pg", "pgk", "bs", "isian"][i % 4], { stimulus: { judul: `Bacaan ${i + 1}`, teks: `Teks ${i + 1}` }, kelompok: "" })),
      ),
    );
  });
  const r = await salinKe(admin, u, "pu", ids);
  assert.deepEqual(periksaKeluaran("kelolaBankSoal", r, "salinKeTryout"), []);
  assert.deepEqual(r, { disalin: 100, dilewati: [] });
  const soal = await soalUjian(u);
  assert.equal(Object.keys(soal).length, 100);
  assert.equal(Object.keys(await stimulusUjian(u)).length, 100);
  assert.deepEqual((await alur.baca(`ujian/${u}`)).jumlahSoal, { pu: 100, pm: 0 });
  ids.forEach((id, i) => assert.equal(soal[`b-${id}`].urutan, i + 1, id));
  assert.equal((await alur.baca(`bank_soal/${ids[99]}`)).dipakaiDi.length, 1);

  const ulang = await salinKe(admin, u, "pu", ids);
  assert.equal(ulang.disalin, 0);
  assert.equal(ulang.dilewati.length, 100);
  assert.ok(ulang.dilewati.every((d) => d.alasan === SUDAH));
});

// ------------------------------------------------------------------ dinilai oleh alur ujian nyata

test("soal salinan dinilai benar oleh alur ujian nyata (mulaiSubtes, kumpulkanSubtes, hitungSkor, pembahasan)", async () => {
  const u = "u-nilai";
  const pid = "prog-nilai";
  await alur.seed((db) => setDoc(doc(db, `program/${pid}`), { jenis: "bimbel", judul: "Program Uji Nilai", status: "terbit", uji: true }));
  await seedUjian(u, {
    status: "terbit",
    programId: pid,
    jumlahSoal: { pu: 0, pm: 0 },
    subtes: [{ id: "pu", nama: "Penalaran Umum", durasiDetik: 1800 }],
  });
  const peserta = {
    benar: await alur.akun("nilai-benar"),
    salah: await alur.akun("nilai-salah"),
    campur: await alur.akun("nilai-campur"),
    acak: await alur.akun("nilai-acak"),
  };
  await alur.seed(async (db) => {
    for (const p of Object.values(peserta)) {
      await setDoc(doc(db, `program/${pid}/pendaftar/${p.uid}`), {
        uid: p.uid,
        email: `${p.nama}@contoh.id`,
        programId: pid,
        jenis: "bimbel",
        peran: "peserta",
        status: "diterima",
        kelas: "A",
        data: {},
        dibuat: Timestamp.now(),
        diperbarui: Timestamp.now(),
      });
    }
  });

  const gambar = await unggah("bank/uid-tentor-nilai/1700000030-diagram.png", "image/png", PNG("nilai"));
  const bacaan = { judul: "Bacaan Nilai", teks: "Isi bacaan untuk soal berkelompok." };
  const butir = [
    ["nl-pg", "pg", { stimulus: bacaan, kelompok: "bc" }],
    ["nl-pgk", "pgk", { stimulus: bacaan, kelompok: "bc" }],
    ["nl-bs", "bs", {}],
    ["nl-angka", "isian", {}],
    ["nl-teks", "isian", { kunci: { jawaban: ["Jakarta"], numerik: false, toleransi: 0 } }],
    ["nl-gambar", "pg", { teks: `Perhatikan diagram ![diagram](${gambar.url})`, kunci: "C" }],
  ];
  for (const [id, tipe, isi] of butir) await seedBank(id, tipe, isi);
  const ids = butir.map(([id]) => id);
  assert.deepEqual(await salinKe(admin, u, "pu", ids), { disalin: 6, dilewati: [] });

  // Jawaban benar (variasi bentuk yang sah) dan jawaban salah, per butir.
  const benar = { "b-nl-pg": "B", "b-nl-pgk": ["C", "A"], "b-nl-bs": { p1: true, p2: false }, "b-nl-angka": "4.0", "b-nl-teks": "  jakarta ", "b-nl-gambar": "C" };
  const salah = { "b-nl-pg": "A", "b-nl-pgk": ["A"], "b-nl-bs": { p1: false, p2: true }, "b-nl-angka": "5", "b-nl-teks": "Bandung", "b-nl-gambar": "A" };
  const campur = { ...salah, "b-nl-pg": "B", "b-nl-bs": { p1: true, p2: false }, "b-nl-teks": "JAKARTA" };

  const kerjakan = async (p, jawaban) => {
    const mulai = await p.panggil("mulaiSubtes", { ujianId: u, subtesId: "pu" });
    assert.equal(mulai.status, "baru");
    assert.equal(mulai.soal.length, 6);
    assert.ok(mulai.soal.every((s) => !("kunci" in s) && !("pembahasan" in s)), "kunci tidak dikirim ke peserta");
    const refKerja = doc(p.db, `sesi/${u}_${p.uid}/pengerjaan/pu`);
    const pasangan = Object.entries(jawaban).flatMap(([id, nilai]) => [new FieldPath("jawaban", id), nilai]);
    await updateDoc(refKerja, ...pasangan);
    return { mulai, hasil: await p.panggil("kumpulkanSubtes", { ujianId: u, subtesId: "pu" }) };
  };

  const hasilBenar = await kerjakan(peserta.benar, benar);
  assert.deepEqual(hasilBenar.hasil, { semuaSelesai: true, benar: 6, jumlah: 6, kosong: 0 });
  assert.deepEqual(hasilBenar.mulai.soal.map((x) => x.id), ids.map((id) => `b-${id}`), "urutan soal mengikuti nomor urut salinan");

  // Isi yang dikirim ke peserta: bacaan bersama, gambar tersalin, jenis isian, label tabel.
  const { soal, stimulus } = hasilBenar.mulai;
  const s = (id) => soal.find((x) => x.id === `b-${id}`);
  assert.equal(s("nl-pg").stimulusId, s("nl-pgk").stimulusId);
  assert.ok(s("nl-pg").stimulusId);
  assert.deepEqual(stimulus[s("nl-pg").stimulusId], bacaan);
  assert.equal(s("nl-bs").stimulusId, null);
  assert.deepEqual(s("nl-bs").labelBs, ["Benar", "Salah"]);
  assert.equal(s("nl-bs").pernyataan.length, 2);
  assert.equal(s("nl-angka").isianAngka, true);
  assert.equal(s("nl-teks").isianAngka, false);
  const urlDiagram = urlGambar(s("nl-gambar").teks)[0];
  assert.match(jalurDariUrl(urlDiagram), new RegExp(`^soal/${u}/`));
  assert.equal((await fetch(urlDiagram)).status, 200);

  const hasilSalah = await kerjakan(peserta.salah, salah);
  assert.deepEqual(hasilSalah.hasil, { semuaSelesai: true, benar: 0, jumlah: 6, kosong: 0 });

  const hasilCampur = await kerjakan(peserta.campur, campur);
  assert.deepEqual(hasilCampur.hasil, { semuaSelesai: true, benar: 3, jumlah: 6, kosong: 0 }, "pg, bs, dan isian teks benar; pgk, angka, dan gambar salah");

  // Acak soal dan pilihan: soal satu bacaan tetap berdampingan dan jawaban per id pilihan tetap dinilai benar.
  await alur.seed((db) => updateDoc(doc(db, `ujian/${u}`), { "pengaturan.acakSoal": true, "pengaturan.acakOpsi": true }));
  const hasilAcak = await kerjakan(peserta.acak, benar);
  assert.deepEqual(hasilAcak.hasil, { semuaSelesai: true, benar: 6, jumlah: 6, kosong: 0 });
  const urutan = hasilAcak.mulai.soal.map((x) => x.id);
  assert.equal(Math.abs(urutan.indexOf("b-nl-pg") - urutan.indexOf("b-nl-pgk")), 1, "soal satu bacaan berdampingan");
  assert.deepEqual([...urutan].sort(), ids.map((id) => `b-${id}`).sort());

  for (const [nama, harap] of [["benar", 6], ["salah", 0], ["campur", 3], ["acak", 6]]) {
    const sesi = await alur.baca(`sesi/${u}_${peserta[nama].uid}`);
    assert.equal(sesi.status, "selesai");
    assert.equal(sesi.totalBenar, harap, nama);
  }

  // Tryout ditutup: skor berbobot dan pembahasan memakai kunci hasil salinan.
  await alur.seed((db) => updateDoc(doc(db, `ujian/${u}`), { tutup: Timestamp.fromMillis(Date.now() - 1000) }));
  const skor = await admin.panggil("hitungSkor", { ujianId: u });
  assert.equal(skor.peserta, 4);
  const hasil = async (nama) => (await alur.baca(`sesi/${u}_${peserta[nama].uid}`)).hasil.pu;
  assert.equal((await hasil("benar")).benar, 6);
  assert.equal((await hasil("benar")).skor, 1000, "semua benar mendapat skor tertinggi");
  assert.equal((await hasil("salah")).benar, 0);
  assert.equal((await hasil("salah")).skor, 200, "semua salah mendapat skor terendah");
  const tengah = await hasil("campur");
  assert.equal(tengah.benar, 3);
  assert.ok(tengah.skor > 200 && tengah.skor < 1000, `skor campuran di antara: ${tengah.skor}`);

  const bahasBenar = await peserta.benar.panggil("pembahasan", { ujianId: u });
  assert.equal(bahasBenar.soal.length, 6);
  assert.ok(bahasBenar.soal.every((x) => x.benar === true), "tiap soal salinan dinilai benar untuk jawaban benar");
  const bahasSalah = await peserta.salah.panggil("pembahasan", { ujianId: u });
  assert.ok(bahasSalah.soal.every((x) => x.benar === false), "tiap soal salinan dinilai salah untuk jawaban salah");
  const bs = (id) => bahasBenar.soal.find((x) => x.id === `b-${id}`);
  assert.equal(bs("nl-pg").kunci, "B");
  assert.deepEqual(bs("nl-pgk").kunci, ["A", "C"]);
  assert.deepEqual(bs("nl-bs").kunci, { p1: true, p2: false });
  assert.deepEqual(bs("nl-angka").kunci, { jawaban: ["4"], numerik: true, toleransi: 0 });
  assert.deepEqual(bs("nl-teks").kunci, { jawaban: ["Jakarta"], numerik: false, toleransi: 0 });
  assert.equal(bs("nl-pg").pembahasan, "Dua ditambah dua sama dengan empat.");
  assert.deepEqual(bahasBenar.stimulus[bs("nl-pg").stimulusId], bacaan);
});
