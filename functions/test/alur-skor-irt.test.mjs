// Tes alur skor estimasi UTBK (A-189): pratinjau, terbit, tahan, tarik, dan skrip developer, dengan 150 peserta tiruan dan
// 160 soal. Jalankan lewat `npm run test:emulator`.
import assert from "node:assert/strict";
import { execFile } from "node:child_process";
import { mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { after, before, test } from "node:test";
import { promisify } from "node:util";
import { deleteApp, initializeApp } from "firebase-admin/app";
import { FieldValue, getFirestore, Timestamp } from "firebase-admin/firestore";
import { doc, getDoc, updateDoc } from "firebase/firestore";
import { initializeTestEnvironment } from "@firebase/rules-unit-testing";
import { buatKlien, daftarAkun, tutupKlien } from "./bantu.mjs";
import { acak, matriks, polaDari } from "./bantu-irt.mjs";
import { denganKunciSkor, hapusOlahanProgram, sapuOlahan } from "../lib/skorTryout.js";

const PROJECT = "demo-kertas-kosong";
const jam = 3_600_000;
const SUBTES = { pu: 30, ppu: 20, pbm: 20, pk: 20, lbi: 30, lbe: 20, pm: 20 };
const TIRUAN = 149;
const skrip = fileURLToPath(new URL("../scripts/olah-skor.mjs", import.meta.url));
const aplikasi = [];
let env, siswa, admin, uidSiswa, app, db;

const ujian = async () => (await db.doc("ujian/irt").get()).data();
const olahan = async () => (await db.doc("ujian/irt/olahan/skor").get()).data();
const sesi = async (uid = uidSiswa) => (await db.doc(`sesi/irt_${uid}`).get()).data();
const skor = (data = {}) => admin.panggil("hitungSkor", { ujianId: "irt", ...data });
const jalankan = (...opsi) => promisify(execFile)(process.execPath, [skrip, "--ujian=irt", "--target=emulator", ...opsi]);
const tanpaSkor = (s) => s.skorRata === undefined && Object.values(s.hasil).every((h) => h.skor === undefined);

before(async () => {
  const [host, port] = process.env.FIRESTORE_EMULATOR_HOST.split(":");
  env = await initializeTestEnvironment({
    projectId: PROJECT,
    firestore: { rules: readFileSync(new URL("../../firestore.rules", import.meta.url), "utf8"), host, port: Number(port) },
  });
  await env.clearFirestore();
  app = initializeApp({ projectId: PROJECT }, "skor-irt");
  db = getFirestore(app);
  siswa = buatKlien(PROJECT, "irt-siswa", aplikasi);
  admin = buatKlien(PROJECT, "irt-admin", aplikasi);
  uidSiswa = await daftarAkun(PROJECT, siswa, `irt-s${Date.now()}@contoh.id`);
  const uidAdmin = await daftarAkun(PROJECT, admin, `irt-a${Date.now()}@contoh.id`);
  await db.doc(`pengguna/${uidAdmin}`).update({ peran: "admin" });

  const tutup = Timestamp.fromMillis(Date.now() + jam);
  const tulis = db.bulkWriter();
  tulis.set(db.doc("ujian/irt"), {
    judul: "Tryout IRT",
    status: "terbit",
    buka: Timestamp.fromMillis(Date.now() - jam),
    tutup,
    subtes: Object.keys(SUBTES).map((id) => ({ id, nama: id.toUpperCase(), durasiDetik: 1800 })),
    pengaturan: { tampilkanHasil: "segera", metodeSkor: "irt" },
  });
  const opsi = ["a", "b"].map((id) => ({ id, teks: id }));
  const r = acak(2027);
  const theta = Array.from({ length: TIRUAN }, r.n);
  for (const [id, jumlah] of Object.entries(SUBTES)) {
    const soalIds = Array.from({ length: jumlah }, (_, j) => `${id}${j + 1}`);
    soalIds.forEach((s, j) => tulis.set(db.doc(`ujian/irt/soal/${s}`), { subtesId: id, urutan: j + 1, tipe: "pg", teks: "?", opsi, kunci: "a" }));
    const pola = polaDari(matriks(r, { peserta: TIRUAN, soal: jumlah, c: 0.1, theta }).x, jumlah);
    pola.forEach((p, i) =>
      tulis.set(db.doc(`sesi/irt_t${i}/pengerjaan/${id}`), {
        uid: `t${i}`,
        ujianId: "irt",
        subtesId: id,
        mulai: Timestamp.now(),
        batas: tutup,
        soalIds,
        // Sebagian salah ditulis sebagai kosong.
        jawaban: Object.fromEntries(soalIds.flatMap((s, j) => (p[j] === "1" ? [[s, "a"]] : j % 5 === 0 ? [] : [[s, "b"]]))),
        selesai: true,
      }),
    );
  }
  for (let i = 0; i < TIRUAN; i++) {
    tulis.set(db.doc(`sesi/irt_t${i}`), {
      uid: `t${i}`, ujianId: "irt", nama: `Rahasia ${i}`, sekolah: "SMA Tiruan", status: "selesai", subtesAktif: null, subtesSelesai: Object.keys(SUBTES), hasil: {}, uji: false,
    });
  }
  await tulis.close();
});

after(async () => {
  await tutupKlien(aplikasi);
  await deleteApp(app);
  await env?.cleanup();
});

test("peserta langsung mendapat jumlah benar dan kosong, tanpa skor", async () => {
  await siswa.panggil("mulaiSubtes", { ujianId: "irt", subtesId: "pu" });
  const jawaban = Object.fromEntries([...Array(12)].map((_, j) => [`jawaban.pu${j + 1}`, j < 9 ? "a" : "b"]));
  await updateDoc(doc(siswa.db, `sesi/irt_${uidSiswa}/pengerjaan/pu`), jawaban);
  assert.deepEqual(await siswa.panggil("kumpulkanSubtes", { ujianId: "irt", subtesId: "pu" }), { semuaSelesai: false, benar: 9, jumlah: 30, kosong: 18 });
  // Subtes kedua dibiarkan berjalan sampai tryout ditutup.
  await siswa.panggil("mulaiSubtes", { ujianId: "irt", subtesId: "ppu" });
  await updateDoc(doc(siswa.db, `sesi/irt_${uidSiswa}/pengerjaan/ppu`), { "jawaban.ppu1": "a" });
  await assert.rejects(skor(), /setelah tryout ditutup/);
  await assert.rejects(siswa.panggil("hitungSkor", { ujianId: "irt" }), /admin/);
});

test("hitung menulis pratinjau khusus admin; peserta tidak bisa membaca skor apa pun", async () => {
  const tutup = Timestamp.fromMillis(Date.now() - 500);
  await db.doc("ujian/irt").update({ tutup });
  await db.doc(`sesi/irt_${uidSiswa}/pengerjaan/ppu`).update({ batas: tutup });
  const hasil = await skor();
  assert.equal(hasil.peserta, 150);
  assert.equal(hasil.pratinjau, true);

  const o = await olahan();
  assert.equal(o.keadaan, "pratinjau");
  assert.equal(o.terbit, null);
  assert.equal(o.skor.length, 150);
  assert.ok(o.subtes.every((s) => s.model === "2pl" && s.konvergen));
  const baris = o.skor.find((s) => s.uid === uidSiswa);
  assert.equal(baris.hasil.ppu.benar, 1, "subtes yang berakhir tepat saat tutup ikut dinilai");
  assert.equal(baris.hasil.pm, undefined);

  const s = await sesi();
  assert.equal(s.subtesAktif, null);
  assert.deepEqual(s.subtesSelesai, ["pu", "ppu"]);
  assert.equal(s.hasil.ppu.benar, 1);
  assert.ok(tanpaSkor(s));
  assert.ok(tanpaSkor(await sesi("t0")));
  const u = await ujian();
  assert.equal(u.skorDihitung, undefined);
  assert.equal(u.statistik, undefined);
  await assert.rejects(getDoc(doc(siswa.db, "ujian/irt/olahan/skor")), /permission|insufficient/i);
  assert.ok((await getDoc(doc(admin.db, "ujian/irt/olahan/skor"))).exists());
});

test("terbitkan ditolak bila versinya lama atau kuncinya berubah", async () => {
  const { versi } = await olahan();
  await assert.rejects(skor({ aksi: "terbitkan", versi: "lama", paksa: true }), /sudah diperbarui/);
  await db.doc("ujian/irt/soal/pm1").update({ kunci: "b" });
  await assert.rejects(skor({ aksi: "terbitkan", versi, paksa: true }), /berubah sejak pratinjau/);
  assert.ok(tanpaSkor(await sesi("t0")));
});

test("kunci yang salah membuat pratinjau merah, dan merah butuh paksa", async () => {
  await skor();
  const o = await olahan();
  assert.equal(o.status, "merah");
  assert.ok(o.peringatan.some((p) => p.soalId === "pm1" && p.tingkat === "merah"));
  await assert.rejects(skor({ aksi: "terbitkan", versi: o.versi }), /merah/);
  await db.doc("ujian/irt/soal/pm1").update({ kunci: "a" });
  await skor();
  assert.ok(!(await olahan()).peringatan.some((p) => p.soalId === "pm1" && p.tingkat === "merah"));
});

test("terbitkan menyalin skor ke sesi; hitung ulang tidak mengubah skor yang sudah terbit", async () => {
  const o = await olahan();
  assert.deepEqual(await skor({ aksi: "terbitkan", versi: o.versi, paksa: true }), { peserta: 150 });
  for (const baris of o.skor.slice(0, 5)) {
    const s = await sesi(baris.uid);
    assert.equal(s.skorRata, baris.rata);
    assert.equal(s.hasil.pu.skor, baris.hasil.pu.skor);
    assert.equal(s.hasil.pu.kosong, baris.hasil.pu.kosong);
  }
  const s = await sesi();
  const milik = o.skor.find((x) => x.uid === uidSiswa);
  assert.equal(s.skorRata, milik.rata, "lima subtes yang tidak dikerjakan bernilai 200");
  const u = await ujian();
  assert.ok(u.skorDihitung);
  assert.equal(u.skorMetode, "irt");
  const terbit = await olahan();
  assert.equal(terbit.keadaan, "terbit");
  assert.equal(terbit.terbit.versi, o.versi);
  await assert.rejects(skor({ aksi: "tahan", versi: o.versi, catatan: "x" }), /sudah terbit/);

  await db.doc("ujian/irt/soal/pm1").update({ kunci: "b" });
  await skor();
  const baru = await olahan();
  assert.equal(baru.keadaan, "pratinjau");
  assert.equal(baru.terbit.versi, o.versi, "versi yang tampil ke peserta tetap tercatat");
  assert.deepEqual(await sesi(o.skor[0].uid), { ...(await sesi(o.skor[0].uid)), skorRata: o.skor[0].rata });
  await db.doc("ujian/irt/soal/pm1").update({ kunci: "a" });
});

test("dua tindakan skor bersamaan tidak berjalan berbarengan, dan kunci selalu dilepas", async () => {
  const { versi } = await olahan();
  await denganKunciSkor(db, "irt", async () => {
    for (const aksi of [{}, { aksi: "terbitkan", versi, paksa: true }, { aksi: "tarik" }, { aksi: "tahan", versi, catatan: "x" }]) {
      await assert.rejects(skor(aksi), /sedang diproses/);
    }
  });
  await assert.rejects(denganKunciSkor(db, "irt", async () => { throw new Error("gagal di tengah"); }), /gagal di tengah/);
  const kunci = db.doc("ujian/irt/olahan/kunci");
  assert.equal((await kunci.get()).exists, false);
  // Kunci dari proses yang mati kedaluwarsa sendiri.
  await kunci.set({ tanda: "mati", sampai: Timestamp.fromMillis(Date.now() - 1) });
  await skor();
  assert.equal((await kunci.get()).exists, false);
});

test("sesi yang hilang saat menerbitkan tidak menggagalkan peserta lain, dan barisnya tersapu", async () => {
  const { versi } = await olahan();
  const ref = db.doc("sesi/irt_t148");
  const [isi, kerja] = [(await ref.get()).data(), await ref.collection("pengerjaan").get()];
  // Pengerjaan dibiarkan ada: menghapus dokumen sesi saja sudah membuat baris pratinjaunya yatim.
  await ref.delete();
  assert.deepEqual(await skor({ aksi: "terbitkan", versi, paksa: true }), { peserta: 149 });
  await sapuOlahan(db, "irt");
  assert.ok(!(await olahan()).skor.some((b) => b.uid === "t148"));
  await ref.set(isi);
  assert.equal(kerja.size, 7);
  await skor();
  assert.equal((await olahan()).skor.length, 150);
});

test("tarik menghapus skor tetapi menyisakan jumlah benar", async () => {
  await skor({ aksi: "tarik" });
  const s = await sesi();
  assert.ok(tanpaSkor(s));
  assert.equal(s.hasil.pu.benar, 9);
  const u = await ujian();
  assert.equal(u.skorDihitung, undefined);
  assert.equal(u.skorMetode, undefined);
  assert.equal(u.statistik, undefined);
  assert.equal((await olahan()).terbit, null);
});

test("tahan untuk developer: catatan wajib, matriks tanpa nama, dan skrip menulis pratinjau baru", async () => {
  await skor();
  const { versi } = await olahan();
  await assert.rejects(skor({ aksi: "tahan", versi, catatan: "  " }), /Isi catatan/);
  await skor({ aksi: "tahan", versi, catatan: "PM terlihat aneh" });
  assert.equal((await olahan()).keadaan, "ditahan");
  assert.ok(tanpaSkor(await sesi()));

  const m = await skor({ aksi: "matriks", versi });
  assert.equal(m.soal.length, 160);
  assert.equal(m.baris.length, 150);
  assert.ok(m.baris.every((b) => b.nilai.length === 160 && /^[01k-]+$/.test(b.nilai)));
  assert.ok(!/Rahasia|SMA|irt_|"t\d/.test(JSON.stringify(m)), "tanpa nama, sekolah, dan uid");

  const folder = mkdtempSync(join(tmpdir(), "olah-skor-"));
  const ambil = join(folder, "matriks.json");
  await jalankan(`--ambil=${ambil}`);
  const berkas = JSON.parse(readFileSync(ambil, "utf8"));
  assert.equal(berkas.catatanTahan, "PM terlihat aneh");
  assert.deepEqual(berkas.baris, m.baris);

  // Skor PM diganti hasil olahan sendiri.
  const letakPm = berkas.soal.findIndex((s) => s.subtesId === "pm");
  const pm = Object.fromEntries(berkas.baris.filter((b) => b.nilai[letakPm] !== "-").map((b) => [b.kode, 450]));
  const masuk = join(folder, "hasil.json");
  writeFileSync(masuk, JSON.stringify({ versi, skor: { pm } }));
  await jalankan(`--masuk=${masuk}`, "--catatan=PM diseragamkan");
  assert.equal((await olahan()).versi, versi, "tanpa --tulis tidak ada yang berubah");
  await jalankan(`--masuk=${masuk}`, "--catatan=PM diseragamkan", "--tulis");
  const o = await olahan();
  assert.equal(o.sumber, "developer");
  assert.equal(o.catatanSumber, "PM diseragamkan");
  assert.equal(o.keadaan, "pratinjau");
  assert.equal(o.subtes.find((s) => s.id === "pm").model, "luar");
  await assert.rejects(jalankan(`--masuk=${masuk}`, "--catatan=ulang", "--tulis"), /versi berkas berbeda/);
  await skor({ aksi: "terbitkan", versi: o.versi, paksa: true });
  assert.equal((await sesi("t0")).hasil.pm.skor, 450);
});

test("skrip menganulir soal untuk semua peserta", async () => {
  await jalankan("--tanpa-soal=pu1,pm2", "--catatan=dua soal dianulir", "--tulis");
  const o = await olahan();
  assert.equal(o.subtes[0].soal[0].disajikan, 0);
  assert.ok(o.skor.every((s) => !s.hasil.pu || s.hasil.pu.jumlah === 29));
  assert.deepEqual(await skor({ aksi: "terbitkan", versi: o.versi, paksa: true }), { peserta: 150 });
  await assert.rejects(jalankan("--tanpa-soal=tidakAda", "--catatan=x"), /tidak ada di tryout/);
});

test("mengganti metode ke cara lama melepas status terbit pratinjau", async () => {
  await db.doc("ujian/irt").update({ "pengaturan.metodeSkor": FieldValue.delete() });
  const hasil = await skor();
  assert.equal(hasil.pratinjau, false);
  assert.equal((await ujian()).skorMetode, "bobot");
  assert.equal((await olahan()).terbit, null);
  assert.ok((await sesi("t0")).skorRata > 200);
});

test("menghapus akun atau data program membersihkan pratinjau", async () => {
  await siswa.panggil("hapusAkunSaya", {});
  const o = await olahan();
  assert.equal(o.skor.length, 149);
  assert.ok(!JSON.stringify(o).includes(uidSiswa));
  await db.doc("ujian/irt").update({ programId: "prog", "pengaturan.metodeSkor": "irt" });
  // Akun yang dihapus tidak membuat pratinjau lama dianggap berubah.
  await skor({ aksi: "terbitkan", versi: o.versi, paksa: true });
  await hapusOlahanProgram(db, "prog");
  assert.equal(await olahan(), undefined);
});
