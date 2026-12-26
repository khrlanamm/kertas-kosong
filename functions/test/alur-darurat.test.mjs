// Tes kerahasiaan hasil dan alat darurat tryout. Jalankan lewat `npm run test:emulator`.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { after, before, test } from "node:test";
import { initializeTestEnvironment } from "@firebase/rules-unit-testing";
import { deleteField, doc, getDoc, onSnapshot, setDoc, Timestamp, updateDoc } from "firebase/firestore";
import { buatKlien, daftarAkun, tutupKlien } from "./bantu.mjs";

const PROJECT = "demo-kertas-kosong";
const menit = 60_000;
const jam = 60 * menit;
const aplikasi = [];
let env, siswa, admin, uidSiswa, uidAdmin;

const seed = (fn) => env.withSecurityRulesDisabled((ctx) => fn(ctx.firestore()));
const atur = (data) => admin.panggil("aturPengerjaan", { ujianId: "dar", uid: uidSiswa, ...data });
const sesi = async () => (await getDoc(doc(siswa.db, `sesi/dar_${uidSiswa}`))).data();
const kerja = async (id) => (await getDoc(doc(siswa.db, `sesi/dar_${uidSiswa}/pengerjaan/${id}`))).data();

before(async () => {
  const [host, port] = process.env.FIRESTORE_EMULATOR_HOST.split(":");
  env = await initializeTestEnvironment({
    projectId: PROJECT,
    firestore: { rules: readFileSync(new URL("../../firestore.rules", import.meta.url), "utf8"), host, port: Number(port) },
  });
  await env.clearFirestore();
  siswa = buatKlien(PROJECT, "darurat-siswa", aplikasi);
  admin = buatKlien(PROJECT, "darurat-admin", aplikasi);
  uidSiswa = await daftarAkun(PROJECT, siswa, `darurat-s${Date.now()}@contoh.id`);
  uidAdmin = await daftarAkun(PROJECT, admin, `darurat-a${Date.now()}@contoh.id`);
  await seed(async (db) => {
    await setDoc(doc(db, `pengguna/${uidAdmin}`), { peran: "admin" }, { merge: true });
    await setDoc(doc(db, "ujian/dar"), {
      judul: "Tryout darurat",
      status: "terbit",
      buka: Timestamp.fromMillis(Date.now() - jam),
      tutup: Timestamp.fromMillis(Date.now() + jam),
      subtes: [
        { id: "pu", nama: "PU", durasiDetik: 1800 },
        { id: "pm", nama: "PM", durasiDetik: 1800 },
      ],
      pengaturan: { tampilkanHasil: "setelahTutup", tampilkanPembahasan: true },
    });
    const opsi = [{ id: "a", teks: "A" }, { id: "b", teks: "B" }];
    await setDoc(doc(db, "ujian/dar/soal/pu1"), { subtesId: "pu", urutan: 1, tipe: "pg", teks: "?", opsi, kunci: "a" });
    await setDoc(doc(db, "ujian/dar/soal/pm1"), { subtesId: "pm", urutan: 1, tipe: "pg", teks: "?", opsi, kunci: "a" });
  });
});

after(async () => {
  await tutupKlien(aplikasi);
  await env?.cleanup();
});

test("hasil tidak terbaca peserta sebelum tryout ditutup", async () => {
  await siswa.panggil("mulaiSubtes", { ujianId: "dar", subtesId: "pu" });
  await updateDoc(doc(siswa.db, `sesi/dar_${uidSiswa}/pengerjaan/pu`), { "jawaban.pu1": "a", pelanggaran: 2 });
  const kumpul = await siswa.panggil("kumpulkanSubtes", { ujianId: "dar", subtesId: "pu" });
  assert.deepEqual(kumpul, { semuaSelesai: false });

  const s = await sesi();
  assert.deepEqual(s.hasil, {});
  assert.equal(s.totalBenar, 0);
  assert.deepEqual(s.subtesSelesai, ["pu"]);
  assert.equal(s.pelanggaran, 2, "admin tetap melihat jumlah pelanggaran");
  assert.equal("rincian" in (await kerja("pu")), false);
});

test("hanya admin yang bisa mengatur pengerjaan", async () => {
  await assert.rejects(
    siswa.panggil("aturPengerjaan", { ujianId: "dar", uid: uidSiswa, subtesId: "pu", aksi: "bukaUlang", menit: 5 }),
    /Hanya admin/,
  );
  await assert.rejects(atur({ subtesId: "pu", aksi: "hapusSemua" }), /tidak dikenal/);
  await assert.rejects(atur({ subtesId: "pu", aksi: "bukaUlang", menit: 0 }), /menit/);
  await assert.rejects(atur({ subtesId: "pm", aksi: "bukaUlang", menit: 5 }), /belum memulai/);
});

test("buka ulang mempertahankan jawaban dan bisa dilanjutkan peserta", async () => {
  await assert.rejects(atur({ subtesId: "pu", aksi: "tambahWaktu", menit: 5 }), /Buka ulang/);
  const r = await atur({ subtesId: "pu", aksi: "bukaUlang", menit: 10 });
  assert.ok(r.batas > Date.now() + 9 * menit);
  assert.equal(r.menit, 10);

  const s = await sesi();
  assert.equal(s.subtesAktif, "pu");
  assert.deepEqual(s.subtesSelesai, []);
  assert.equal(s.status, "berlangsung");
  assert.equal(s.pelanggaran, 2);
  assert.equal(s.riwayatAdmin[0].aksi, "bukaUlang");
  assert.equal(s.riwayatAdmin[0].olehUid, uidAdmin);
  assert.equal("oleh" in s.riwayatAdmin[0], false, "nama admin tidak disalin ke dokumen yang terbaca peserta (A-220)");

  const lanjut = await siswa.panggil("mulaiSubtes", { ujianId: "dar", subtesId: "pu" });
  assert.equal(lanjut.status, "lanjut");
  assert.equal(lanjut.jawaban.pu1, "a");
  assert.equal(lanjut.batas, r.batas);
  await updateDoc(doc(siswa.db, `sesi/dar_${uidSiswa}/pengerjaan/pu`), { "jawaban.pu1": "b" });
});

test("tambah waktu berlaku pada subtes berjalan dan tidak melewati waktu tutup", async () => {
  await assert.rejects(atur({ subtesId: "pu", aksi: "bukaUlang", menit: 5 }), /Tambah waktu/);
  const lama = (await kerja("pu")).batas.toMillis();
  const r = await atur({ subtesId: "pu", aksi: "tambahWaktu", menit: 5 });
  assert.equal(r.batas, lama + 5 * menit);
  assert.equal((await kerja("pu")).batas.toMillis(), r.batas);

  const { tutup } = (await getDoc(doc(admin.db, "ujian/dar"))).data();
  const maksimum = await atur({ subtesId: "pu", aksi: "tambahWaktu", menit: 240 });
  assert.equal(maksimum.batas, tutup.toMillis());
  await assert.rejects(atur({ subtesId: "pu", aksi: "tambahWaktu", menit: 5 }), /waktu tutup/);
});

test("ulang dari awal menghapus pengerjaan, peserta mulai lagi", async () => {
  // Halaman tryout yang masih terbuka harus tahu dokumennya dihapus.
  let hentikan;
  const terhapus = new Promise((selesai, gagal) => {
    hentikan = onSnapshot(doc(siswa.db, `sesi/dar_${uidSiswa}/pengerjaan/pu`), (d) => d.exists() || selesai(true), gagal);
  });
  const r = await atur({ subtesId: "pu", aksi: "ulangAwal" });
  assert.equal(await terhapus, true);
  hentikan();

  assert.equal(r.batas, null);
  assert.equal(await kerja("pu"), undefined);
  const s = await sesi();
  assert.equal(s.subtesAktif, null);
  assert.equal(s.pelanggaran, 0);
  assert.equal(s.riwayatAdmin.length, 4);

  // Alamat pengerjaan yang masih ada di riwayat browser tidak menjalankan waktunya lagi (A-223).
  await assert.rejects(siswa.panggil("mulaiSubtes", { ujianId: "dar", subtesId: "pu", lanjutSaja: true }), /belum dimulai/);
  assert.equal(await kerja("pu"), undefined);
  assert.equal((await sesi()).subtesAktif, null);

  const baru = await siswa.panggil("mulaiSubtes", { ujianId: "dar", subtesId: "pu" });
  assert.equal(baru.status, "baru");
  assert.deepEqual(baru.jawaban, {});
});

test("setelah tryout ditutup, admin diminta memperpanjang dan skor mengisi hasil", async () => {
  await updateDoc(doc(siswa.db, `sesi/dar_${uidSiswa}/pengerjaan/pu`), { "jawaban.pu1": "a" });
  await siswa.panggil("kumpulkanSubtes", { ujianId: "dar", subtesId: "pu" });
  await seed((db) => updateDoc(doc(db, "ujian/dar"), { tutup: Timestamp.fromMillis(Date.now() - 1000) }));

  await assert.rejects(atur({ subtesId: "pu", aksi: "bukaUlang", menit: 5 }), /Perpanjang/);

  await admin.panggil("hitungSkor", { ujianId: "dar" });
  const s = await sesi();
  assert.equal(s.hasil.pu.benar, 1);
  assert.equal(s.hasil.pu.skor, 1000);
  assert.equal(s.skorRata, 600, "subtes PM yang tidak dikerjakan bernilai 200");
  assert.equal("rincian" in (await kerja("pu")), false);
});

/** Tryout dua subtes yang masih buka, terpisah dari `dar` yang sudah ditutup tes di atas. */
async function semai(id, pengaturan = {}) {
  await seed(async (db) => {
    const dar = (await getDoc(doc(db, "ujian/dar"))).data();
    await setDoc(doc(db, `ujian/${id}`), { ...dar, tutup: Timestamp.fromMillis(Date.now() + jam), pengaturan: { tampilkanHasil: "segera", ...pengaturan } });
    for (const s of ["pu1", "pm1"]) await setDoc(doc(db, `ujian/${id}/soal/${s}`), (await getDoc(doc(db, `ujian/dar/soal/${s}`))).data());
  });
}
const tutupPada = (id, waktu) => seed((db) => updateDoc(doc(db, `ujian/${id}`), { tutup: Timestamp.fromMillis(waktu) }));

test("waktu yang terpotong waktu tutup dilaporkan dan dicatat sebanyak yang benar-benar diberikan (A-220)", async () => {
  await semai("potong");
  const data = { ujianId: "potong", subtesId: "pu" };
  const menitTerakhir = async () => (await getDoc(doc(siswa.db, `sesi/potong_${uidSiswa}`))).data().riwayatAdmin.at(-1).menit;
  const { batas } = await siswa.panggil("mulaiSubtes", data);

  const longgar = await atur({ ...data, aksi: "tambahWaktu", menit: 10 });
  assert.deepEqual(longgar, { batas: batas + 10 * menit, menit: 10 });
  assert.equal(await menitTerakhir(), 10);

  await tutupPada("potong", longgar.batas + 3 * menit);
  const terpotong = await atur({ ...data, aksi: "tambahWaktu", menit: 30 });
  assert.deepEqual(terpotong, { batas: longgar.batas + 3 * menit, menit: 3 });
  assert.equal(await menitTerakhir(), 3);

  await siswa.panggil("kumpulkanSubtes", data);
  const tutup = Date.now() + 4 * menit;
  await tutupPada("potong", tutup);
  assert.deepEqual(await atur({ ...data, aksi: "bukaUlang", menit: 30 }), { batas: tutup, menit: 4 });
  assert.equal(await menitTerakhir(), 4);
  assert.deepEqual(await atur({ ...data, aksi: "ulangAwal" }), { batas: null, menit: 0 });
});

test("batas pelanggaran juga menutup subtes yang dilanjutkan, dan buka ulang menghitungnya lagi dari nol (A-220)", async () => {
  await semai("awas", { pengawasan: { aktif: true, batasPelanggaran: 3 } });
  const data = { ujianId: "awas", subtesId: "pu" };
  const ref = doc(siswa.db, `sesi/awas_${uidSiswa}/pengerjaan/pu`);
  const lanjut = () => siswa.panggil("mulaiSubtes", data);

  assert.equal((await lanjut()).pelanggaranAwal, 0);
  await updateDoc(ref, { pelanggaran: 2 });
  assert.equal((await lanjut()).status, "lanjut");
  await updateDoc(ref, { pelanggaran: 3 });
  const tertutup = await lanjut();
  assert.equal(tertutup.status, "waktuHabis");
  assert.equal(tertutup.sebab, "pelanggaran");
  assert.equal((await getDoc(ref)).data().selesai, true);
  assert.equal((await getDoc(doc(siswa.db, `sesi/awas_${uidSiswa}`))).data().pelanggaran, 3);

  await atur({ ...data, aksi: "bukaUlang", menit: 10 });
  const dibuka = await lanjut();
  assert.equal(dibuka.status, "lanjut");
  assert.equal(dibuka.pelanggaran, 3, "jumlah yang dilihat admin tidak berkurang");
  assert.equal(dibuka.pelanggaranAwal, 3);
  await updateDoc(ref, { pelanggaran: 5 });
  assert.equal((await lanjut()).status, "lanjut");
  await updateDoc(ref, { pelanggaran: 6 });
  assert.equal((await lanjut()).sebab, "pelanggaran");

  await atur({ ...data, aksi: "bukaUlang", menit: 10 });
  await updateDoc(ref, { pelanggaran: 20 });
  await seed((db) => updateDoc(doc(db, "ujian/awas"), { "pengaturan.pengawasan.aktif": false }));
  assert.equal((await lanjut()).status, "lanjut", "pengawasan yang dimatikan tidak menutup subtes");
});

test("subtes lama yang dibuka ulang dinilai dengan aturan isian terbaru (A-221)", async () => {
  await semai("aturan");
  const data = { ujianId: "aturan", subtesId: "pu" };
  const jalur = `sesi/aturan_${uidSiswa}/pengerjaan/pu`;
  const aturan = async () => (await getDoc(doc(siswa.db, jalur))).data().aturanIsian;
  await siswa.panggil("mulaiSubtes", data);
  assert.equal(await aturan(), 2);

  await seed((db) => updateDoc(doc(db, jalur), { aturanIsian: deleteField() }));
  await atur({ ...data, aksi: "tambahWaktu", menit: 5 });
  assert.equal(await aturan(), undefined, "tambah waktu tidak mengubah cara menilai yang sedang berjalan");
  await siswa.panggil("kumpulkanSubtes", data);
  await atur({ ...data, aksi: "bukaUlang", menit: 5 });
  assert.equal(await aturan(), 2);
});

test("buka ulang menutup subtes lain yang waktunya habis tetapi belum dikumpulkan (A-227)", async () => {
  await semai("lain");
  const baca = async (jalur) => (await getDoc(doc(siswa.db, `sesi/lain_${uidSiswa}${jalur}`))).data();
  const panggil = (nama, subtesId) => siswa.panggil(nama, { ujianId: "lain", subtesId });
  const bukaUlang = (subtesId) => atur({ ujianId: "lain", subtesId, aksi: "bukaUlang", menit: 10 });
  const jawab = (subtesId, pelanggaran) =>
    updateDoc(doc(siswa.db, `sesi/lain_${uidSiswa}/pengerjaan/${subtesId}`), { [`jawaban.${subtesId}1`]: "a", pelanggaran });
  await panggil("mulaiSubtes", "pu");
  await jawab("pu", 1);
  await panggil("kumpulkanSubtes", "pu");
  await panggil("mulaiSubtes", "pm");
  await jawab("pm", 2);
  await assert.rejects(bukaUlang("pu"), /sedang mengerjakan subtes lain/);
  assert.equal((await baca("/pengerjaan/pm")).selesai, false);

  await seed((db) => updateDoc(doc(db, `sesi/lain_${uidSiswa}/pengerjaan/pm`), { batas: Timestamp.fromMillis(Date.now() - menit) }));
  await bukaUlang("pu");
  assert.equal((await baca("/pengerjaan/pm")).selesai, true);
  const s = await baca("");
  assert.deepEqual([s.subtesAktif, s.subtesSelesai, s.status, "selesai" in s], ["pu", ["pm"], "berlangsung", false]);
  assert.deepEqual(s.hasil, { pm: { benar: 1, jumlah: 1, kosong: 0, pelanggaran: 2 } });
  assert.deepEqual([s.totalBenar, s.pelanggaranSubtes, s.pelanggaran], [1, { pu: 1, pm: 2 }, 3]);
  assert.deepEqual(s.riwayatAdmin.map((r) => [r.aksi, r.subtesId]), [["bukaUlang", "pu"]]);

  // Yang ditutup di sini tetap bisa dibuka ulang untuk pesertanya.
  await panggil("kumpulkanSubtes", "pu");
  assert.equal((await bukaUlang("pm")).menit, 10);
  assert.equal((await baca("/pengerjaan/pm")).jawaban.pm1, "a");
});
