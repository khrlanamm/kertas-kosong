// Tes alur `hitungUlangSkor` di emulator untuk dua temuan tinjauan (kontrak 2 butir 2, 8.6; A-51, A-73, A-80):
// 1. Program yang sudah berakhir: peserta yang `keanggotaan`-nya sudah ditimpa pendaftaran di program lain (atau sudah tiada)
//    tetapi `pendaftar`-nya di program ini berstatus diterima sebagai peserta TIDAK kehilangan skor akhirnya: skor dibangun
//    ulang dari sumbernya dengan nama dan kelas dari pendaftar, dan keanggotaan program lain tidak disentuh. Skor liar (tanpa
//    pendaftar diterima sebagai peserta) tetap dihapus.
// 2. Nama sumber berubah (`pendaftar.data.nama` diperbaiki): hitung ulang menyegarkan `keanggotaan.nama` dan `skor.nama`.
// Kegagalan sebagian (satu uid gagal membuat panggilan gagal) diuji tanpa emulator di test/unit/hitungulang-murni.test.mjs.
// Data awal disemai langsung (rules mati); yang diuji lewat callable asli. Jalankan lewat `npm run test:emulator`.
import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { doc, Timestamp, writeBatch } from "firebase/firestore";
import { fixtureSah, siapkanAlur } from "./bantu-alur-bimbel.mjs";

const S = await import("../lib/bimbel/skema.js");
const { uidUji } = await import("../lib/bimbel/program/isiDataUji.js");

const HARI = 86_400_000;
const ts = (milidetik) => Timestamp.fromMillis(milidetik);
const LAMPAU = ts(Date.now() - 3 * HARI);

let alur;
let admin;

before(async () => {
  alur = await siapkanAlur();
  admin = await alur.akun("hitung-admin", { admin: true });
});

after(async () => {
  await alur?.bersihkan();
});

// ---------------------------------------------------------------------------------------------
// Penyemaian data (rules mati)
// ---------------------------------------------------------------------------------------------

async function tulis(daftar) {
  await alur.seed(async (db) => {
    const batch = writeBatch(db);
    for (const [jalur, data] of daftar) batch.set(doc(db, jalur), data);
    await batch.commit();
  });
}

const dokProgram = (ubah = {}) => ({ ...fixtureSah("program", "bimbel lengkap 7 mapel 2 kelas 3 fase").data, status: "terbit", uji: false, ...ubah });

const dokKeanggotaan = (uid, { programId, peran = "peserta", status = "diterima", kelas = "A", nama = "Siti Aminah" }) => ({
  uid,
  programId,
  peran,
  status,
  kelas: peran === "peserta" ? kelas : null,
  mapel: [],
  nama,
  dibuat: LAMPAU,
  diperbarui: LAMPAU,
});

function dokPendaftar(pid, uid, { peran = "peserta", status = "diterima", kelas = "A", nama = "Siti Aminah" } = {}) {
  const f = fixtureSah("pendaftar", "peserta dewasa gap year, diterima berkelas").data;
  const d = { ...f, uid, email: `${uid}@contoh.id`, programId: pid, peran, status, kelas, fotoPath: `foto/${pid}/${uid}/formal`, data: { ...f.data, nama }, catatanAdmin: "", dibuat: LAMPAU, diperbarui: LAMPAU };
  delete d.diputuskanOleh;
  delete d.diputuskanPada;
  return d;
}

function dokAbsen(pid, uid, pertemuanId, { poinDasar = 10, poinBonus = 0, lintas = false } = {}) {
  const [kelasPertemuan, mapel, fase] = pertemuanId.split("_");
  return { uid, programId: pid, pertemuanId, mapel, fase: Number(fase), kelasAsal: lintas ? "B" : kelasPertemuan, kelasPertemuan, lintasKelas: lintas, waktu: LAMPAU, poinDasar, poinBonus };
}

const dokKoreksi = (uid, delta) => ({ uid, delta, alasan: "Koreksi contoh", olehUid: null, waktu: LAMPAU });

const dokAbstrak = (uid, pertemuanId, status, poin) => ({
  uid,
  pertemuanId,
  teks: "Ringkasan pertemuan dengan kata-kata sendiri. ".repeat(4),
  tautan: "",
  status,
  catatan: "",
  poin,
  dibuat: LAMPAU,
  ditinjauOlehUid: null,
  ditinjauPada: status === "diajukan" ? null : LAMPAU,
});

const dokSkor = (uid, o = {}) => ({ uid, nama: "Siti A.", kelas: "A", poin: 0, hadir: 0, lintas: 0, bonus: 0, abstrak: 0, koreksi: 0, diperbarui: LAMPAU, ...o });

/** Sumber skor yang sama untuk beberapa uid: 2 absen (10+2 dan 13 lintas), koreksi +4, abstrak diterima 5 dan satu ditolak. Jumlah 34. */
const sumber = (pid, uid) => [
  [`program/${pid}/absen/A_pu_1_${uid}`, dokAbsen(pid, uid, "A_pu_1", { poinBonus: 2 })],
  [`program/${pid}/absen/B_pu_1_${uid}`, dokAbsen(pid, uid, "B_pu_1", { poinDasar: 13, lintas: true })],
  [`program/${pid}/koreksi/k-${uid}`, dokKoreksi(uid, 4)],
  [`program/${pid}/abstrak/A_pu_2_${uid}`, dokAbstrak(uid, "A_pu_2", "diterima", 5)],
  [`program/${pid}/abstrak/A_pu_3_${uid}`, dokAbstrak(uid, "A_pu_3", "ditolak", 0)],
];
const HITUNGAN_SUMBER = { hadir: 2, lintas: 1, bonus: 2, abstrak: 5, koreksi: 4, poin: 34 };

// ---------------------------------------------------------------------------------------------
// Pembacaan keadaan dan pemanggilan
// ---------------------------------------------------------------------------------------------

const bacaSkor = (pid, uid) => alur.baca(`program/${pid}/skor/${uid}`);
const bacaAnggota = (uid) => alur.baca(`keanggotaan/${uid}`);
const polos = (d) => (d === undefined ? undefined : JSON.parse(JSON.stringify(d)));
/** Skor tanpa stempel waktu; `hadiah` yang tidak ada (skor sebelum A-121) dibaca 0, sama dengan server. */
const tanpaWaktu = ({ diperbarui: _diperbarui, ...sisa }) => ({ hadiah: 0, ...sisa });
const hitungan = (skor) => Object.fromEntries(["hadir", "lintas", "bonus", "abstrak", "koreksi", "poin"].map((k) => [k, skor[k]]));

/** Jalankan `hitungUlangSkor` sampai `lanjut` null; mengembalikan jumlah `{diperiksa, diperbaiki}`. */
async function hitungSemua(pid) {
  let setelahUid;
  const jumlah = { diperiksa: 0, diperbaiki: 0 };
  for (let putaran = 0; ; putaran++) {
    assert.ok(putaran < 20, "hitung ulang tidak selesai");
    const r = await admin.panggil("hitungUlangSkor", { programId: pid, ...(setelahUid === undefined ? {} : { setelahUid }) });
    assert.deepEqual(S.periksaKeluaran("hitungUlangSkor", r), [], "keluaran sesuai skema");
    jumlah.diperiksa += r.diperiksa;
    jumlah.diperbaiki += r.diperbaiki;
    if (r.lanjut === null) return jumlah;
    setelahUid = r.lanjut;
  }
}

// ---------------------------------------------------------------------------------------------
// Tes
// ---------------------------------------------------------------------------------------------

for (const [keadaan, ubahProgram] of [
  ["lewat tanggal berakhir", { berakhir: LAMPAU }],
  ["berstatus selesai", { status: "selesai", berakhir: LAMPAU }],
]) {
  test(`program ${keadaan}: skor akhir peserta yang keanggotaannya sudah pindah ke program lain tetap ada dan benar; skor liar tetap dihapus`, async () => {
    const P = `hit-akhir-${keadaan.replaceAll(" ", "-")}`;
    const LAIN = `${P}-lain`;
    // Uid tetap (bukan akun Auth): hitungUlangSkor hanya membaca dokumen.
    const pindah = "hit-pindah"; // pendaftar diterima di P, keanggotaan sudah ditimpa program LAIN (menunggu), skor tersimpan salah
    const pindahBenar = "hit-pindah-benar"; // sama, tetapi skor tersimpan sudah benar: tidak ditulis ulang
    const tanpaAnggota = "hit-tanpa-anggota"; // pendaftar diterima di P, keanggotaan sudah tiada (keluar dari program lain)
    const tetap = "hit-tetap"; // peserta biasa: keanggotaan masih menunjuk P
    const liarTanpaPendaftar = "hit-liar-kosong"; // skor tanpa pendaftar, keanggotaan program lain
    const liarDitolak = "hit-liar-ditolak"; // pendaftar ditolak
    const liarTentor = "hit-liar-tentor"; // pendaftar diterima tetapi sebagai tentor
    const anggotaLain = (uid) => dokKeanggotaan(uid, { programId: LAIN, status: "menunggu", kelas: null, nama: "Nama Di Program Lain" });

    await tulis([
      [`program/${P}`, dokProgram({ tampilNama: "singkat", ...ubahProgram })],
      [`program/${LAIN}`, dokProgram()],
      // pindah: skor lama salah angka, salah nama, dan salah kelas.
      [`program/${P}/pendaftar/${pindah}`, dokPendaftar(P, pindah, { kelas: "B", nama: "Budi Santoso" })],
      [`keanggotaan/${pindah}`, anggotaLain(pindah)],
      [`program/${P}/skor/${pindah}`, dokSkor(pindah, { nama: "Nama L.", kelas: "A", poin: 120, hadir: 9 })],
      ...sumber(P, pindah),
      // pindahBenar: skor sudah sesuai sumber.
      [`program/${P}/pendaftar/${pindahBenar}`, dokPendaftar(P, pindahBenar, { kelas: "A", nama: "Citra Lestari" })],
      [`keanggotaan/${pindahBenar}`, anggotaLain(pindahBenar)],
      [`program/${P}/skor/${pindahBenar}`, dokSkor(pindahBenar, { nama: "Citra L.", kelas: "A", ...HITUNGAN_SUMBER })],
      ...sumber(P, pindahBenar),
      // tanpaAnggota: peran pendaftar kosong dibaca peserta.
      [`program/${P}/pendaftar/${tanpaAnggota}`, (({ peran: _peran, ...d }) => d)(dokPendaftar(P, tanpaAnggota, { kelas: "A", nama: "Dewi Anggraini" }))],
      [`program/${P}/skor/${tanpaAnggota}`, dokSkor(tanpaAnggota, { nama: "Dewi A.", poin: 1 })],
      ...sumber(P, tanpaAnggota),
      // tetap
      [`program/${P}/pendaftar/${tetap}`, dokPendaftar(P, tetap)],
      [`keanggotaan/${tetap}`, dokKeanggotaan(tetap, { programId: P })],
      [`program/${P}/skor/${tetap}`, dokSkor(tetap, { poin: 7 })],
      ...sumber(P, tetap),
      // skor liar
      [`keanggotaan/${liarTanpaPendaftar}`, anggotaLain(liarTanpaPendaftar)],
      [`program/${P}/skor/${liarTanpaPendaftar}`, dokSkor(liarTanpaPendaftar, { poin: 50 })],
      [`program/${P}/pendaftar/${liarDitolak}`, dokPendaftar(P, liarDitolak, { status: "ditolak", kelas: null })],
      [`keanggotaan/${liarDitolak}`, anggotaLain(liarDitolak)],
      [`program/${P}/skor/${liarDitolak}`, dokSkor(liarDitolak, { poin: 50 })],
      [`program/${P}/pendaftar/${liarTentor}`, dokPendaftar(P, liarTentor, { peran: "tentor", kelas: null })],
      [`program/${P}/skor/${liarTentor}`, dokSkor(liarTentor, { poin: 50 })],
    ]);
    const anggotaAwal = Object.fromEntries(await Promise.all([pindah, pindahBenar, liarTanpaPendaftar, liarDitolak].map(async (u) => [u, polos(await bacaAnggota(u))])));
    const skorBenarAwal = polos(await bacaSkor(P, pindahBenar));

    const r = await hitungSemua(P);
    assert.deepEqual(r, { diperiksa: 7, diperbaiki: 6 }, "tujuh uid diperiksa; hanya skor yang sudah benar tidak disentuh");

    // Peserta yang pindah: skor TETAP ADA, dibangun dari sumbernya, nama dan kelas dari pendaftar program ini.
    const skorPindah = await bacaSkor(P, pindah);
    assert.ok(skorPindah !== undefined, "skor peserta yang pindah tidak dihapus");
    assert.deepEqual(S.periksaBentukDokumen("skor", skorPindah, pindah), [], "bentuk skor sah");
    assert.deepEqual(tanpaWaktu(skorPindah), { uid: pindah, nama: "Budi S.", kelas: "B", ...HITUNGAN_SUMBER, hadiah: 0 });
    assert.deepEqual(polos(await bacaSkor(P, pindahBenar)), skorBenarAwal, "skor yang sudah benar tidak ditulis ulang");
    assert.deepEqual(tanpaWaktu(await bacaSkor(P, tanpaAnggota)), { uid: tanpaAnggota, nama: "Dewi A.", kelas: "A", ...HITUNGAN_SUMBER, hadiah: 0 }, "tanpa keanggotaan: pendaftar yang menentukan");
    assert.equal(await bacaAnggota(tanpaAnggota), undefined, "keanggotaan tidak dibuat");
    assert.deepEqual(hitungan(await bacaSkor(P, tetap)), HITUNGAN_SUMBER, "peserta biasa diperbaiki seperti semula");

    // Keanggotaan yang menunjuk program lain tidak disentuh sama sekali (nama, status, kelas, waktu).
    for (const [u, awal] of Object.entries(anggotaAwal)) assert.deepEqual(polos(await bacaAnggota(u)), awal, `keanggotaan ${u} tidak berubah`);

    // Skor liar tetap dihapus.
    for (const u of [liarTanpaPendaftar, liarDitolak, liarTentor]) assert.equal(await bacaSkor(P, u), undefined, `skor liar ${u} dihapus`);
    assert.deepEqual((await alur.bacaKoleksi(`program/${P}/skor`)).map((d) => d.id).sort(), [pindah, pindahBenar, tanpaAnggota, tetap].sort(), "papan akhir memuat semua peserta diterima");

    // Mengulang: tidak ada yang diperbaiki dan tidak ada tulisan.
    const sesudah = polos(await alur.bacaKoleksi(`program/${P}/skor`));
    assert.deepEqual(await hitungSemua(P), { diperiksa: 4, diperbaiki: 0 }, "idempoten");
    assert.deepEqual(polos(await alur.bacaKoleksi(`program/${P}/skor`)), sesudah);
  });
}

test("nama sumber berubah: hitung ulang menyegarkan keanggotaan.nama dan skor.nama (singkat dan lengkap); yang lain tidak disentuh", async () => {
  const P = "hit-nama";
  const salahKetik = "hit-nama-salah"; // "Sitti Aminah" diperbaiki menjadi "Siti Aminah" di pendaftaran; punya sumber skor
  const tanpaSkor = "hit-nama-tanpa-skor"; // nama berubah tetapi tidak punya sumber maupun skor
  const sama = "hit-nama-sama"; // nama tidak berubah
  const tanpaPendaftar = "hit-nama-tanpa-pendaftar"; // keanggotaan tanpa dokumen pendaftar (data lama): nama keanggotaan dipakai
  await tulis([
    [`program/${P}`, dokProgram({ tampilNama: "singkat" })],
    [`program/${P}/pendaftar/${salahKetik}`, dokPendaftar(P, salahKetik, { nama: "  Siti Aminah  " })],
    [`keanggotaan/${salahKetik}`, dokKeanggotaan(salahKetik, { programId: P, nama: "Sitti Aminah" })],
    [`program/${P}/skor/${salahKetik}`, dokSkor(salahKetik, { nama: "Sitti A.", ...HITUNGAN_SUMBER })],
    ...sumber(P, salahKetik),
    [`program/${P}/pendaftar/${tanpaSkor}`, dokPendaftar(P, tanpaSkor, { kelas: "B", nama: "Rahmat Hidayat" })],
    [`keanggotaan/${tanpaSkor}`, dokKeanggotaan(tanpaSkor, { programId: P, kelas: "B", nama: "Rahmad Hidayat" })],
    [`program/${P}/pendaftar/${sama}`, dokPendaftar(P, sama, { nama: "Citra Lestari" })],
    [`keanggotaan/${sama}`, dokKeanggotaan(sama, { programId: P, nama: "Citra Lestari" })],
    [`program/${P}/skor/${sama}`, dokSkor(sama, { nama: "Citra L.", ...HITUNGAN_SUMBER })],
    ...sumber(P, sama),
    [`keanggotaan/${tanpaPendaftar}`, dokKeanggotaan(tanpaPendaftar, { programId: P, nama: "Dewi Anggraini" })],
    [`program/${P}/skor/${tanpaPendaftar}`, dokSkor(tanpaPendaftar, { nama: "Dewi A.", ...HITUNGAN_SUMBER })],
    ...sumber(P, tanpaPendaftar),
  ]);
  const awal = Object.fromEntries(await Promise.all([salahKetik, tanpaSkor, sama, tanpaPendaftar].map(async (u) => [u, await bacaAnggota(u)])));
  const skorSamaAwal = polos(await bacaSkor(P, sama));

  assert.deepEqual(await hitungSemua(P), { diperiksa: 4, diperbaiki: 2 }, "dua uid yang namanya berubah");

  // Nama diperbaiki: keanggotaan dan skor ikut, hitungan skor tidak berubah, kolom keanggotaan lain utuh.
  const anggota = await bacaAnggota(salahKetik);
  assert.equal(anggota.nama, "Siti Aminah", "keanggotaan.nama disegarkan (dipangkas seperti putuskan)");
  assert.ok(anggota.diperbarui.toMillis() > awal[salahKetik].diperbarui.toMillis(), "diperbarui diisi waktu server");
  assert.deepEqual(polos({ ...anggota, nama: null, diperbarui: null }), polos({ ...awal[salahKetik], nama: null, diperbarui: null }), "kolom lain keanggotaan tidak berubah");
  assert.deepEqual(S.periksaBentukDokumen("keanggotaan", anggota, salahKetik), [], "bentuk keanggotaan sah");
  assert.deepEqual(tanpaWaktu(await bacaSkor(P, salahKetik)), { uid: salahKetik, nama: "Siti A.", kelas: "A", ...HITUNGAN_SUMBER, hadiah: 0 }, "skor.nama memakai nama baru");

  // Tanpa sumber: keanggotaan tetap disegarkan, skor tidak dibuat.
  assert.equal((await bacaAnggota(tanpaSkor)).nama, "Rahmat Hidayat");
  assert.equal(await bacaSkor(P, tanpaSkor), undefined, "skor tidak dibuat untuk peserta tanpa sumber");

  // Yang namanya sama, dan yang tidak punya pendaftar: tidak ada tulisan.
  for (const u of [sama, tanpaPendaftar]) assert.deepEqual(polos(await bacaAnggota(u)), polos(awal[u]), `keanggotaan ${u} tidak ditulis ulang`);
  assert.deepEqual(polos(await bacaSkor(P, sama)), skorSamaAwal, "skor yang sudah benar tidak ditulis ulang");
  assert.equal((await bacaSkor(P, tanpaPendaftar)).nama, "Dewi A.");

  assert.deepEqual(await hitungSemua(P), { diperiksa: 4, diperbaiki: 0 }, "mengulang: tidak ada yang diperbaiki");

  // Nama diubah lagi dan tampilan nama menjadi lengkap: keduanya tercermin.
  await tulis([
    [`program/${P}`, dokProgram({ tampilNama: "lengkap" })],
    [`program/${P}/pendaftar/${salahKetik}`, dokPendaftar(P, salahKetik, { nama: "Siti Aminah Putri" })],
  ]);
  assert.deepEqual(await hitungSemua(P), { diperiksa: 4, diperbaiki: 3 }, "tiga skor berubah (nama lengkap); peserta tanpa skor tidak");
  assert.equal((await bacaAnggota(salahKetik)).nama, "Siti Aminah Putri");
  assert.equal((await bacaSkor(P, salahKetik)).nama, "Siti Aminah Putri");
  assert.equal((await bacaSkor(P, sama)).nama, "Citra Lestari");
  assert.deepEqual(hitungan(await bacaSkor(P, salahKetik)), HITUNGAN_SUMBER);
});

test("program uji: poin peserta data contoh yang pernah dikoreksi atau diberi hadir manual tidak hilang saat dihitung ulang; skor admin yang mencoba sendiri dibangun ulang (A-216)", async () => {
  const P = "hit-contoh";
  const contoh = uidUji(P, 1);
  await tulis([
    [`program/${P}`, dokProgram({ uji: true })],
    [`program/${P}/pendaftar/${contoh}`, dokPendaftar(P, contoh, { nama: "Citra Lestari" })],
    [`keanggotaan/${contoh}`, dokKeanggotaan(contoh, { programId: P, nama: "Citra Lestari" })],
    [`program/${P}/skor/${contoh}`, { ...dokSkor(contoh, { nama: "Citra L.", poin: 205, hadir: 19, bonus: 15 }), uji: true }],
    [`program/${P}/pendaftar/${admin.uid}`, dokPendaftar(P, admin.uid, { nama: "Admin Pencoba" })],
    [`program/${P}/skor/${admin.uid}`, { ...dokSkor(admin.uid, { nama: "Admin P.", poin: 99 }), uji: true }],
    [`program/${P}/koreksi/k-admin`, dokKoreksi(admin.uid, 4)],
  ]);
  const r = await admin.panggil("kelolaPresensi", { aksi: "koreksi", programId: P, uid: contoh, delta: 5, alasan: "Mencoba koreksi", idKoreksi: "k-contoh" });
  assert.equal(r.poin, 210);
  const sebelum = polos(await bacaSkor(P, contoh));

  assert.deepEqual(await hitungSemua(P), { diperiksa: 2, diperbaiki: 1 }, "hanya skor milik akun sungguhan yang dibangun ulang");
  const sesudah = await bacaSkor(P, contoh);
  assert.deepEqual([sesudah.poin, sesudah.hadir, sesudah.koreksi, sesudah.uji], [210, 19, 5, true]);
  assert.deepEqual(polos(sesudah), sebelum, "skor contoh tidak ditulis ulang");
  const skorAdmin = await bacaSkor(P, admin.uid);
  assert.deepEqual([skorAdmin.poin, skorAdmin.koreksi, "uji" in skorAdmin], [4, 4, false]);
});

test("program aktif: skor uid yang keanggotaannya menunjuk program lain dan tidak diterima di sini tetap dihapus; skor uji dibiarkan", async () => {
  const P = "hit-aktif";
  const liar = "hit-aktif-liar";
  const uji = "hit-aktif-uji";
  const menunggu = "hit-aktif-menunggu"; // keanggotaan menunjuk program INI tetapi belum diterima, pendaftar juga belum: dihapus
  const janggal = "hit-aktif-janggal"; // keanggotaan program INI belum diterima tetapi pendaftar diterima: skor dipertahankan
  await tulis([
    [`program/${P}`, dokProgram()],
    [`keanggotaan/${liar}`, dokKeanggotaan(liar, { programId: "program-lain" })],
    [`program/${P}/skor/${liar}`, dokSkor(liar, { poin: 50 })],
    [`program/${P}/skor/${uji}`, { ...dokSkor(uji, { poin: 30 }), uji: true }],
    [`keanggotaan/${menunggu}`, dokKeanggotaan(menunggu, { programId: P, status: "menunggu", kelas: null })],
    [`program/${P}/pendaftar/${menunggu}`, dokPendaftar(P, menunggu, { status: "menunggu", kelas: null })],
    [`program/${P}/skor/${menunggu}`, dokSkor(menunggu, { poin: 50 })],
    [`keanggotaan/${janggal}`, dokKeanggotaan(janggal, { programId: P, status: "menunggu", kelas: null, nama: "Nama Lama" })],
    [`program/${P}/pendaftar/${janggal}`, dokPendaftar(P, janggal, { kelas: "B", nama: "Budi Santoso" })],
    [`program/${P}/skor/${janggal}`, dokSkor(janggal, { poin: 50 })],
    ...sumber(P, janggal),
  ]);
  assert.deepEqual(await hitungSemua(P), { diperiksa: 4, diperbaiki: 3 });
  assert.equal(await bacaSkor(P, liar), undefined, "skor liar dihapus");
  assert.equal(await bacaSkor(P, menunggu), undefined, "keanggotaan dan pendaftar sama-sama belum diterima: skor dihapus");
  const skorJanggal = await bacaSkor(P, janggal);
  assert.deepEqual(hitungan(skorJanggal), HITUNGAN_SUMBER, "pendaftar diterima: skor dibangun ulang dari sumber, tidak dihapus");
  assert.equal(skorJanggal.kelas, "B", "kelas dari pendaftar");
  assert.equal((await bacaAnggota(janggal)).nama, "Nama Lama", "keanggotaan yang tidak sejalan tidak disentuh");
  assert.equal((await bacaSkor(P, uji)).poin, 30, "skor uji dibiarkan");
});
