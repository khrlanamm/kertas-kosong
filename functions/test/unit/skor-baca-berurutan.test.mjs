// Tes unit: pembacaan di dalam transaksi untuk skor berjalan BERURUTAN (satu bacaan pada satu waktu), bukan `Promise.all`.
// Bacaan paralel yang masih berjalan ketika transaksi dibatalkan karena berebut dokumen dijawab "Transaction is invalid or
// closed" (INVALID_ARGUMENT, kode 3) dan bisa mengalahkan ABORTED yang sebenarnya, sehingga SDK tidak mengulang transaksi
// (lihat `bacaSumberMentah` di presensi/umum.ts). Berlaku untuk `siapkanSkor` (hitungUlangSkor, putuskan) dan `bacaSumberSkor`
// (tinjau abstrak). Tanpa emulator: transaksi dan Firestore palsu yang menghitung bacaan serentak.
import assert from "node:assert/strict";
import { describe, test } from "node:test";

const K = await import("../../lib/bimbel/skor.js");
const T = await import("../../lib/bimbel/abstrak/tinjau.js");

/** Referensi palsu yang hanya mengingat jalurnya. Kueri `where` menjadi objek `{kueri: true}` dengan jalur koleksi dan kolomnya. */
function dbPalsu() {
  const koleksi = (jalur) => ({
    jalur,
    doc: (id) => dokumen(`${jalur}/${id}`),
    where: (kolom, op, nilai) => ({ kueri: true, jalur, kolom, op, nilai }),
  });
  const dokumen = (jalur) => ({ path: jalur, id: jalur.split("/").at(-1), collection: (nama) => koleksi(`${jalur}/${nama}`) });
  return { collection: (nama) => koleksi(nama), dokumen };
}

/**
 * Transaksi palsu. Tiap bacaan butuh `jeda` ms dan dicatat: `puncak` = bacaan tersibuk yang berjalan bersamaan, `dimulai` =
 * berapa bacaan yang sudah dimulai. Bacaan ke-`gagalPada` ditolak dengan galat kode 3 seperti transaksi yang sudah ditutup server.
 * `isi`: jalur dokumen -> data, dan `jalurKoleksi?kolom` -> larik data untuk kueri.
 */
function txPalsu({ isi = {}, jeda = 4, gagalPada = 0 } = {}) {
  const k = { berjalan: 0, puncak: 0, dimulai: 0, selesai: 0 };
  const bacaan = async (hasil) => {
    k.dimulai += 1;
    const nomor = k.dimulai;
    k.berjalan += 1;
    k.puncak = Math.max(k.puncak, k.berjalan);
    await new Promise((selesai) => setTimeout(selesai, jeda));
    k.berjalan -= 1;
    k.selesai += 1;
    if (nomor === gagalPada) throw Object.assign(new Error("3 INVALID_ARGUMENT: Transaction is invalid or closed."), { code: 3 });
    return hasil();
  };
  const snapDokumen = (ref) => {
    const data = isi[ref.path];
    return { exists: data !== undefined, id: ref.id, ref, data: () => data, get: (kolom) => data?.[kolom] };
  };
  const snapKueri = (q) => {
    const docs = (isi[`${q.jalur}?${q.kolom}`] ?? []).map((data, i) => ({ id: `d${i}`, data: () => data }));
    return { docs, empty: docs.length === 0, size: docs.length };
  };
  const tx = {
    get: (ref) => bacaan(() => (ref.kueri === true ? snapKueri(ref) : snapDokumen(ref))),
    getAll: (...refs) => bacaan(() => refs.map(snapDokumen)),
  };
  return { tx, k };
}

const PID = "prog-1";
const UID = "uid-1";
const PROGRAM = { jenis: "bimbel", status: "terbit", tampilNama: "singkat", poin: { hadir: 10, lintasKelas: 3, bonusMaks: 5, kodeDetik: 60, absenMenit: 120, abstrak: 5, abstrakHari: 14 } };
const DATA = {
  [`program/${PID}`]: PROGRAM,
  [`keanggotaan/${UID}`]: { programId: PID, peran: "peserta", status: "diterima", kelas: "A", nama: "Siti Aminah" },
  [`program/${PID}/absen?uid`]: [{ poinDasar: 10, poinBonus: 2, lintasKelas: false }, { poinDasar: 13, poinBonus: 0, lintasKelas: true }],
  [`program/${PID}/koreksi?uid`]: [{ delta: 4 }],
  [`program/${PID}/abstrak?uid`]: [{ status: "diterima", poin: 5 }, { status: "ditolak", poin: 0 }],
  [`program/${PID}/hadiah?uid`]: [{ uid: UID, kampanyeId: "kam-1", poin: 30 }],
};

describe("siapkanSkor membaca berurutan", () => {
  test("tanpa opsi (program, keanggotaan, skor, dan empat kueri dibaca): tujuh bacaan, tidak pernah dua sekaligus", async () => {
    const db = dbPalsu();
    const { tx, k } = txPalsu({ isi: DATA });
    const rencana = await K.siapkanSkor(tx, db, PID, UID);
    assert.equal(k.dimulai, 7, "program, keanggotaan, skor, absen, koreksi, abstrak, hadiah");
    assert.equal(k.puncak, 1, "satu bacaan pada satu waktu");
    assert.equal(rencana.hasil.aksi, "tulis");
    assert.deepEqual(
      { nama: rencana.hasil.dokumen.nama, kelas: rencana.hasil.dokumen.kelas, hadir: rencana.hasil.dokumen.hadir, lintas: rencana.hasil.dokumen.lintas, bonus: rencana.hasil.dokumen.bonus, abstrak: rencana.hasil.dokumen.abstrak, hadiah: rencana.hasil.dokumen.hadiah, koreksi: rencana.hasil.dokumen.koreksi, poin: rencana.hasil.dokumen.poin },
      { nama: "Siti A.", kelas: "A", hadir: 2, lintas: 1, bonus: 2, abstrak: 5, hadiah: 30, koreksi: 4, poin: 10 + 2 + 13 + 5 + 30 + 4 },
      "hasil sama dengan hitungan dari sumber",
    );
    assert.equal(rencana.berubah, true);
  });

  test("program dan anggota sudah diberikan pemanggil (hitungUlangSkor, putuskan): lima bacaan, tetap berurutan", async () => {
    const db = dbPalsu();
    const { tx, k } = txPalsu({ isi: DATA });
    const rencana = await K.siapkanSkor(tx, db, PID, UID, { program: PROGRAM, anggota: { nama: "Siti Aminah", kelas: "A" } });
    assert.equal(k.dimulai, 5, "skor, absen, koreksi, abstrak, hadiah");
    assert.equal(k.puncak, 1);
    assert.equal(rencana.hasil.dokumen.poin, 64);
  });

  test("bacaan kedua dijawab 'Transaction is invalid or closed' (kode 3): galat itu sampai apa adanya dan tidak ada bacaan lain yang masih berjalan atau menyusul", async () => {
    const db = dbPalsu();
    const { tx, k } = txPalsu({ isi: DATA, gagalPada: 2 });
    await assert.rejects(
      K.siapkanSkor(tx, db, PID, UID, { program: PROGRAM, anggota: { nama: "Siti Aminah", kelas: "A" } }),
      (e) => e.code === 3 && /transaction is invalid or closed/i.test(e.message),
    );
    assert.equal(k.dimulai, 2, "setelah galat tidak ada bacaan baru yang dimulai");
    assert.equal(k.puncak, 1);
    assert.equal(k.berjalan, 0, "tidak ada bacaan yatim yang masih berjalan");
    // Perbandingan: pembacaan paralel akan memulai semua bacaan sebelum galat sempat sampai.
    await new Promise((selesai) => setTimeout(selesai, 20));
    assert.equal(k.dimulai, 2);
  });

  test("program hilang (tanpa opsi) tetap not-found", async () => {
    const db = dbPalsu();
    const isi = { ...DATA };
    delete isi[`program/${PID}`];
    const { tx, k } = txPalsu({ isi });
    await assert.rejects(K.siapkanSkor(tx, db, PID, UID), (e) => e.code === "not-found" && e.message === "Program tidak ditemukan.");
    assert.equal(k.puncak, 1);
  });

  test("bukan anggota program ini: dilewati, dan pembacaan tetap berurutan", async () => {
    const db = dbPalsu();
    const isi = { ...DATA, [`keanggotaan/${UID}`]: { programId: "lain", peran: "peserta", status: "diterima", kelas: "A", nama: "Siti Aminah" } };
    const { tx, k } = txPalsu({ isi });
    const rencana = await K.siapkanSkor(tx, db, PID, UID);
    assert.deepEqual(rencana.hasil, { aksi: "lewati", alasan: "bukanAnggota" });
    assert.equal(k.puncak, 1);
  });
});

describe("bacaSumberSkor (tinjau abstrak) membaca berurutan", () => {
  test("empat kueri berurutan; hasil dipetakan seperti sebelumnya", async () => {
    const db = dbPalsu();
    const { tx, k } = txPalsu({ isi: DATA });
    const refProg = db.collection("program").doc(PID);
    const sumber = await T.bacaSumberSkor(tx, refProg, UID);
    assert.equal(k.dimulai, 4);
    assert.equal(k.puncak, 1);
    assert.deepEqual(sumber.hadiah, DATA[`program/${PID}/hadiah?uid`]);
    assert.deepEqual(sumber.absen, DATA[`program/${PID}/absen?uid`]);
    assert.deepEqual(sumber.koreksi, DATA[`program/${PID}/koreksi?uid`]);
    assert.deepEqual(sumber.abstrak, DATA[`program/${PID}/abstrak?uid`].map((data, i) => ({ id: `d${i}`, data })));
  });

  test("bacaan kedua gagal dengan kode 3: bacaan ketiga tidak dimulai dan galat yang sampai adalah galat itu", async () => {
    const db = dbPalsu();
    const { tx, k } = txPalsu({ isi: DATA, gagalPada: 2 });
    const refProg = db.collection("program").doc(PID);
    await assert.rejects(T.bacaSumberSkor(tx, refProg, UID), (e) => e.code === 3);
    assert.equal(k.dimulai, 2);
    assert.equal(k.puncak, 1);
    assert.equal(k.berjalan, 0);
  });
});
