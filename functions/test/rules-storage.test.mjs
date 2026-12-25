// Tes rules Firebase Storage program bimbel: foto, materi, bank, soal, pertanyaan pendaftaran (A-166), alumni (A-117).
// Diturunkan HANYA dari kontrak docs/program-bimbel.md versi 1.2 (bagian 4.15, 6, 7, 13 dan amandemen A-46), bukan dari storage.rules.
// Memakai emulator Storage dan Firestore: rules materi dan bank membaca dokumen Firestore lewat firestore.get,
// jadi data seed Firestore yang sama dengan tes matriks dipakai di sini.
import { after, before, beforeEach, test } from "node:test";
import { assertFails, assertSucceeds } from "@firebase/rules-unit-testing";
import { deleteObject, getBytes, listAll, ref, uploadBytes } from "firebase/storage";
import { AKTOR, ALUMNI, buatLingkungan, ID, LABEL, semai, storageAktor, tentorSlot } from "./bantu-bimbel.mjs";

let env;
let kotor = false;

const MIB = 1024 * 1024;
const isi = (ukuran) => new Uint8Array(ukuran).fill(7);

/** Unggah dengan rules menyala (sebagai `st`). */
const unggah = (st, jalur, { tipe, pemilik, ukuran = 1024 } = {}) =>
  uploadBytes(ref(st, jalur), isi(ukuran), {
    ...(tipe ? { contentType: tipe } : {}),
    ...(pemilik ? { customMetadata: { pemilik } } : {}),
  });

/**
 * Hapus semua berkas di bucket, juga di dalam folder: `env.clearStorage()` hanya menghapus berkas di akar bucket. Sisa berkas dari
 * proses tes sebelumnya di emulator yang sama (uji mutasi menjalankan berkas ini berulang kali) membuat unggahan "baru" menjadi
 * penimpaan. Di dalam satu proses cukup nama unik dari `baru()`.
 */
async function kosongkanStorage() {
  await env.withSecurityRulesDisabled(async (konteks) => {
    const hapus = async (folder) => {
      const { items, prefixes } = await listAll(folder);
      await Promise.all([...items.map((berkas) => deleteObject(berkas)), ...prefixes.map(hapus)]);
    };
    await hapus(ref(konteks.storage()));
  });
}

async function semaiStorage() {
  await env.withSecurityRulesDisabled(async (konteks) => {
    const st = konteks.storage();
    await Promise.all([
      unggah(st, `foto/${ID.utama}/pesertaA/formal`, { tipe: "image/jpeg" }),
      unggah(st, "fotoAkun/pesertaA/formal", { tipe: "image/jpeg", pemilik: "pesertaA" }),
      unggah(st, `materi/${ID.utama}/A_pu_1/A_pu_1_1.pdf`, { tipe: "application/pdf", pemilik: "tentorApu" }),
      unggah(st, `materi/${ID.utama}/A_pu_1/A_pu_1_2.pdf`, { tipe: "application/pdf", pemilik: "tentorBpu" }),
      unggah(st, `bank/tentorApu/g1.png`, { tipe: "image/png" }),
      unggah(st, `soal/u1/s1.png`, { tipe: "image/png" }),
      unggah(st, `pertanyaan/${ID.utama}/q1.png`, { tipe: "image/png" }),
      unggah(st, `alumni/${ALUMNI.berfoto}/foto-1.jpg`, { tipe: "image/jpeg" }),
    ]);
  });
}

before(async () => {
  env = await buatLingkungan({ storage: true });
  await kosongkanStorage();
  await semai(env); // dokumen Firestore untuk firestore.get di rules Storage
  await semaiStorage();
});
beforeEach(async () => {
  if (kotor) {
    await semaiStorage();
    kotor = false;
  }
});
after(async () => env?.cleanup());

const SEMUA = Object.keys(AKTOR);
const SAH = SEMUA.filter((a) => a !== "tamu" && a !== "sandiBelum");
const u = (a) => AKTOR[a].uid;
const uidIsi = (a) => u(a) ?? "tamu";
const admin = (a) => a === "admin";

let cacah = 100;
const baru = () => ++cacah; // nomor berkas unik agar penulisan sukses tidak saling menimpa

/**
 * Satu kasus. `harap`: true = assertSucceeds, false = assertFails, null = kontrak tidak menegaskan (dilewati).
 * Kontrak v1.2 memutuskan semua sel, jadi tidak ada sel null saat ini. `null` dipertahankan supaya celah kontrak
 * berikutnya tampil sebagai "skipped" di ringkasan tes, bukan lolos diam-diam.
 */
function kasus(grup, aktor, op, harap, jalankan, { sasaran = "", tulis = false, alasan = "kontrak tidak menegaskan sel ini" } = {}) {
  const nama = `matriks: storage ${grup} | ${LABEL[aktor]} | ${op}${sasaran ? ` [${sasaran}]` : ""} | ${harap === null ? "tidak ditegaskan" : harap ? "boleh" : "ditolak"}`;
  if (harap === null) {
    test(nama, { skip: alasan }, () => {});
    return;
  }
  test(nama, async () => {
    const st = storageAktor(env, aktor);
    try {
      if (harap) await assertSucceeds(jalankan(st, aktor));
      else await assertFails(jalankan(st, aktor));
    } catch (galat) {
      if (tulis) kotor = true;
      throw galat;
    }
    if (tulis && harap) kotor = true;
  });
}

/** `aktor`: kunci di AKTOR, atau {label, st: (env) => Storage} untuk keadaan khusus. */
function serangan(nama, aktor, harap, jalankan, { tulis = true } = {}) {
  const label = typeof aktor === "string" ? LABEL[aktor] : aktor.label;
  test(`redteam: storage ${nama} | ${label} | ${harap ? "boleh" : "ditolak"}`, async () => {
    const st = typeof aktor === "string" ? storageAktor(env, aktor) : aktor.st(env);
    try {
      if (harap) await assertSucceeds(jalankan(st, aktor));
      else await assertFails(jalankan(st, aktor));
    } catch (galat) {
      if (tulis) kotor = true;
      throw galat;
    }
    if (tulis && harap) kotor = true;
  });
}

const FOTO = `foto/${ID.utama}/pesertaA/formal`;
const MATERI_1 = `materi/${ID.utama}/A_pu_1/A_pu_1_1.pdf`; // pemilik tentorApu
const MATERI_2 = `materi/${ID.utama}/A_pu_1/A_pu_1_2.pdf`; // pemilik tentorBpu (bukan tentor slot A_pu)
const PDF = "application/pdf";

// ---------------------------------------------------------------------------------------------
// foto/**: ditolak untuk semua aktor, termasuk pemilik dan admin

for (const a of SEMUA) {
  kasus("foto", a, "get", false, (st) => getBytes(ref(st, FOTO)), { sasaran: "foto formal pesertaA" });
  kasus("foto", a, "list", false, (st) => listAll(ref(st, `foto/${ID.utama}/pesertaA`)));
  kasus("foto", a, "list", false, (st) => listAll(ref(st, `foto/${ID.utama}`)), { sasaran: "folder program" });
  kasus("foto", a, "create", false, (st) => unggah(st, `foto/${ID.utama}/${uidIsi(a)}/formal`, { tipe: "image/jpeg" }), { tulis: true, sasaran: "foto sendiri" });
  kasus("foto", a, "update", false, (st) => unggah(st, FOTO, { tipe: "image/jpeg" }), { tulis: true, sasaran: "menimpa foto pesertaA" });
  kasus("foto", a, "delete", false, (st) => deleteObject(ref(st, FOTO)), { tulis: true });
}
// fotoAkun/**: foto formal akun (A-141; MATRIKS_AKSES "storage:fotoAkun/**"), juga ditolak untuk semua aktor.
const FOTO_AKUN = "fotoAkun/pesertaA/formal";
for (const a of SEMUA) {
  kasus("fotoAkun", a, "get", false, (st) => getBytes(ref(st, FOTO_AKUN)), { sasaran: "foto akun pesertaA" });
  kasus("fotoAkun", a, "get", false, (st) => getBytes(ref(st, `fotoAkun/${uidIsi(a)}/formal`)), { sasaran: "foto akun sendiri" });
  kasus("fotoAkun", a, "list", false, (st) => listAll(ref(st, "fotoAkun")), { sasaran: "folder akar" });
  kasus("fotoAkun", a, "create", false, (st) => unggah(st, `fotoAkun/${uidIsi(a)}/formal`, { tipe: "image/jpeg", pemilik: uidIsi(a) }), { tulis: true, sasaran: "foto akun sendiri" });
  kasus("fotoAkun", a, "update", false, (st) => unggah(st, FOTO_AKUN, { tipe: "image/jpeg" }), { tulis: true, sasaran: "menimpa foto akun pesertaA" });
  kasus("fotoAkun", a, "delete", false, (st) => deleteObject(ref(st, FOTO_AKUN)), { tulis: true });
}
for (const a of ["peserta", "admin"]) {
  serangan("foto: pemilik/admin tidak bisa menulis dengan metadata pemilik", a, false, (st) => unggah(st, `foto/${ID.utama}/${uidIsi(a)}/formal`, { tipe: "image/png", pemilik: uidIsi(a) }));
  serangan("foto: path berlapis tidak bisa ditulis", a, false, (st) => unggah(st, `foto/${ID.utama}/${uidIsi(a)}/formal/x.png`, { tipe: "image/png" }));
}

// ---------------------------------------------------------------------------------------------
// materi/{pid}/{pertemuanId}/{berkas}

for (const a of SEMUA) {
  kasus("materi", a, "get", SAH.includes(a), (st) => getBytes(ref(st, MATERI_1)), { sasaran: "A_pu_1_1.pdf" });
  kasus("materi", a, "create", admin(a) || tentorSlot(u(a), "A_pu_1"), (st) => unggah(st, `materi/${ID.utama}/A_pu_1/A_pu_1_${baru()}.pdf`, { tipe: PDF, pemilik: uidIsi(a) }), {
    tulis: true,
    sasaran: "folder A_pu_1 (slot tentor)",
  });
  kasus("materi", a, "create", admin(a) || tentorSlot(u(a), "A_pk_1"), (st) => unggah(st, `materi/${ID.utama}/A_pk_1/A_pk_1_${baru()}.pdf`, { tipe: PDF, pemilik: uidIsi(a) }), {
    tulis: true,
    sasaran: "folder A_pk_1 (slot tanpa tentor)",
  });
  kasus("materi", a, "create", admin(a) || tentorSlot(u(a), "B_pu_1"), (st) => unggah(st, `materi/${ID.utama}/B_pu_1/B_pu_1_${baru()}.pdf`, { tipe: PDF, pemilik: uidIsi(a) }), {
    tulis: true,
    sasaran: "folder B_pu_1 (slot tentor lain)",
  });
  kasus("materi", a, "create", admin(a) || tentorSlot(u(a), "A_pu_1"), (st) => unggah(st, `materi/${ID.lain}/A_pu_1/A_pu_1_${baru()}.pdf`, { tipe: PDF, pemilik: uidIsi(a) }), {
    tulis: true,
    sasaran: "folder program lain (slot di sana tanpa tentor)",
  });
  kasus("materi", a, "update", admin(a) || tentorSlot(u(a), "A_pu_1"), (st) => unggah(st, MATERI_1, { tipe: PDF, pemilik: uidIsi(a) }), { tulis: true, sasaran: "menimpa A_pu_1_1.pdf" });
  kasus("materi", a, "delete", admin(a) || a === "tentor", (st) => deleteObject(ref(st, MATERI_1)), { tulis: true, sasaran: "milik tentorApu" });
  // tentorBpu mengunggah berkas ini, lalu tidak lagi menjadi tentor slot A_pu: hak hapusnya ikut berakhir (A-46, A-222).
  kasus("materi", a, "delete", admin(a), (st) => deleteObject(ref(st, MATERI_2)), { tulis: true, sasaran: "milik tentorBpu yang bukan lagi tentor slot itu" });
}
// A-46: status program TIDAK diperiksa di Storage (butuh pencarian ketiga); hanya dokumen `materi` di Firestore yang beku.
// Slot A_pu di program selesai dan program berakhir-terlewat masih memuat tentorApu (data seed bersama).
kasus("materi", "tentor", "create", true, (st) => unggah(st, `materi/${ID.selesai}/A_pu_1/A_pu_1_${baru()}.pdf`, { tipe: PDF, pemilik: "tentorApu" }), {
  tulis: true,
  sasaran: "program selesai",
});
serangan("materi: program berakhir terlewat tetap menerima unggahan tentor slot (A-46)", "tentor", true, (st) => unggah(st, `materi/${ID.lewat}/A_pu_1/A_pu_1_${baru()}.pdf`, { tipe: PDF, pemilik: "tentorApu" }));

// Jenis konten
{
  const T = "tentor";
  const diizinkan = [
    ["application/pdf", "pdf"],
    ["image/jpeg", "jpg"],
    ["image/png", "png"],
    ["image/webp", "webp"],
    ["text/plain", "txt"],
    ["application/vnd.openxmlformats-officedocument.wordprocessingml.document", "docx"],
    ["application/vnd.openxmlformats-officedocument.presentationml.presentation", "pptx"],
    ["application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", "xlsx"],
  ];
  const ditolak = [
    ["text/html", "html"],
    ["image/svg+xml", "svg"],
    ["application/javascript", "js"],
    ["text/javascript", "js"],
    ["application/x-sh", "sh"],
    ["application/octet-stream", "bin"],
    ["application/zip", "zip"],
    ["application/xhtml+xml", "xhtml"],
    ["text/xml", "xml"],
  ];
  for (const [tipe, ekstensi] of diizinkan) {
    serangan(`materi: contentType ${tipe} diizinkan`, T, true, (st) => unggah(st, `materi/${ID.utama}/A_pu_1/A_pu_1_${baru()}.${ekstensi}`, { tipe, pemilik: "tentorApu" }));
  }
  for (const [tipe, ekstensi] of ditolak) {
    serangan(`materi: contentType ${tipe} ditolak`, T, false, (st) => unggah(st, `materi/${ID.utama}/A_pu_1/A_pu_1_${baru()}.${ekstensi}`, { tipe, pemilik: "tentorApu" }));
  }
  serangan("materi: contentType HTML disamarkan dengan ekstensi pdf ditolak", T, false, (st) => unggah(st, `materi/${ID.utama}/A_pu_1/A_pu_1_${baru()}.pdf`, { tipe: "text/html", pemilik: "tentorApu" }));
  serangan("materi: contentType SVG disamarkan dengan ekstensi png ditolak", T, false, (st) => unggah(st, `materi/${ID.utama}/A_pu_1/A_pu_1_${baru()}.png`, { tipe: "image/svg+xml", pemilik: "tentorApu" }));
  serangan("materi: contentType HTML dengan parameter charset ditolak", T, false, (st) => unggah(st, `materi/${ID.utama}/A_pu_1/A_pu_1_${baru()}.html`, { tipe: "text/html; charset=utf-8", pemilik: "tentorApu" }));
  serangan("materi: contentType HTML huruf besar ditolak", T, false, (st) => unggah(st, `materi/${ID.utama}/A_pu_1/A_pu_1_${baru()}.html`, { tipe: "TEXT/HTML", pemilik: "tentorApu" }));
  serangan("materi: admin pun tidak bisa mengunggah HTML", "admin", false, (st) => unggah(st, `materi/${ID.utama}/A_pu_1/A_pu_1_${baru()}.html`, { tipe: "text/html", pemilik: "admin1" }));
  serangan("materi: admin pun tidak bisa mengunggah SVG", "admin", false, (st) => unggah(st, `materi/${ID.utama}/A_pu_1/A_pu_1_${baru()}.svg`, { tipe: "image/svg+xml", pemilik: "admin1" }));
  serangan("materi: admin pun tidak bisa mengunggah javascript", "admin", false, (st) => unggah(st, `materi/${ID.utama}/A_pu_1/A_pu_1_${baru()}.js`, { tipe: "application/javascript", pemilik: "admin1" }));
  serangan("materi: tanpa contentType ditolak", T, false, (st) => unggah(st, `materi/${ID.utama}/A_pu_1/A_pu_1_${baru()}.bin`, { pemilik: "tentorApu" }));

  // Ukuran
  serangan("materi: berkas 1 MiB diterima", T, true, (st) => unggah(st, `materi/${ID.utama}/A_pu_1/A_pu_1_${baru()}.pdf`, { tipe: PDF, pemilik: "tentorApu", ukuran: MIB }));
  serangan("materi: berkas 19 MiB diterima (di bawah 20 MB)", T, true, (st) => unggah(st, `materi/${ID.utama}/A_pu_1/A_pu_1_${baru()}.pdf`, { tipe: PDF, pemilik: "tentorApu", ukuran: 19 * MIB }));
  serangan("materi: berkas 21 MiB ditolak (lebih dari 20 MB)", T, false, (st) => unggah(st, `materi/${ID.utama}/A_pu_1/A_pu_1_${baru()}.pdf`, { tipe: PDF, pemilik: "tentorApu", ukuran: 21 * MIB }));
  serangan("materi: berkas 21 MiB ditolak untuk admin juga", "admin", false, (st) => unggah(st, `materi/${ID.utama}/A_pu_1/A_pu_1_${baru()}.pdf`, { tipe: PDF, pemilik: "admin1", ukuran: 21 * MIB }));

  // Metadata pemilik
  serangan("materi: tanpa metadata pemilik ditolak", T, false, (st) => unggah(st, `materi/${ID.utama}/A_pu_1/A_pu_1_${baru()}.pdf`, { tipe: PDF }));
  serangan("materi: metadata pemilik orang lain ditolak", T, false, (st) => unggah(st, `materi/${ID.utama}/A_pu_1/A_pu_1_${baru()}.pdf`, { tipe: PDF, pemilik: "tentorBpu" }));
  serangan("materi: metadata pemilik kosong ditolak", T, false, (st) => uploadBytes(ref(st, `materi/${ID.utama}/A_pu_1/A_pu_1_${baru()}.pdf`), isi(10), { contentType: PDF, customMetadata: { pemilik: "" } }));
  serangan("materi: metadata pemilik wajib untuk admin juga", "admin", false, (st) => unggah(st, `materi/${ID.utama}/A_pu_1/A_pu_1_${baru()}.pdf`, { tipe: PDF }));
  serangan("materi: metadata pemilik == uid untuk admin diterima", "admin", true, (st) => unggah(st, `materi/${ID.utama}/A_pu_1/A_pu_1_${baru()}.pdf`, { tipe: PDF, pemilik: "admin1" }));

  // Nama berkas harus berawalan pertemuanId
  serangan("materi: nama berkas tanpa awalan pertemuanId ditolak", T, false, (st) => unggah(st, `materi/${ID.utama}/A_pu_1/foto.pdf`, { tipe: PDF, pemilik: "tentorApu" }));
  serangan("materi: nama berkas berawalan pertemuan lain ditolak", T, false, (st) => unggah(st, `materi/${ID.utama}/A_pu_1/A_pu_2_${baru()}.pdf`, { tipe: PDF, pemilik: "tentorApu" }));
  serangan("materi: nama berkas berawalan slot lain ditolak", T, false, (st) => unggah(st, `materi/${ID.utama}/A_pu_1/B_pu_1_${baru()}.pdf`, { tipe: PDF, pemilik: "tentorApu" }));
  serangan("materi: nama berkas sama dengan folder tanpa nomor ditolak untuk admin juga", "admin", false, (st) => unggah(st, `materi/${ID.utama}/A_pu_1/lampiran.pdf`, { tipe: PDF, pemilik: "admin1" }));
  serangan("materi: path berlapis ditolak", T, false, (st) => unggah(st, `materi/${ID.utama}/A_pu_1/sub/A_pu_1_${baru()}.pdf`, { tipe: PDF, pemilik: "tentorApu" }));
  serangan("materi: path traversal ke folder foto ditolak", T, false, (st) => unggah(st, `materi/${ID.utama}/A_pu_1/../../../foto/${ID.utama}/pesertaA/formal`, { tipe: PDF, pemilik: "tentorApu" }));
  serangan("materi: path traversal ke slot lain ditolak", T, false, (st) => unggah(st, `materi/${ID.utama}/A_pu_1/../B_pu_1/A_pu_1_${baru()}.pdf`, { tipe: PDF, pemilik: "tentorApu" }));
  serangan("materi: berkas di akar materi/{pid} ditolak", T, false, (st) => unggah(st, `materi/${ID.utama}/A_pu_1_${baru()}.pdf`, { tipe: PDF, pemilik: "tentorApu" }));
  serangan("materi: tentor tidak bisa menghapus berkas materi tentor lain", T, false, (st) => deleteObject(ref(st, MATERI_2)));
  serangan("materi: berkas milik sendiri di slot yang tidak ada tidak bisa dihapus", "tentorLain", false, async (st) => {
    const yatim = `materi/${ID.utama}/Z_pu_1/Z_pu_1_1.pdf`;
    await env.withSecurityRulesDisabled((k) => unggah(k.storage(), yatim, { tipe: PDF, pemilik: "tentorBpu" }));
    kotor = true;
    return deleteObject(ref(st, yatim));
  });
  serangan("materi: tentor slot ini tidak bisa menimpa berkas materi tentor lain", T, false, (st) => unggah(st, MATERI_2, { tipe: PDF, pemilik: "tentorApu" }));
  serangan("materi: tentor slot ini menimpa berkasnya sendiri", T, true, (st) => unggah(st, MATERI_1, { tipe: PDF, pemilik: "tentorApu" }));
  serangan("materi: tentor slot lain tidak bisa menimpa berkas pertemuan ini", "tentorLain", false, (st) => unggah(st, MATERI_1, { tipe: PDF, pemilik: "tentorBpu" }));
  serangan("materi: peserta tidak bisa menimpa berkas", "peserta", false, (st) => unggah(st, MATERI_1, { tipe: PDF, pemilik: "pesertaA" }));
  serangan("materi: akun sandi belum verifikasi tidak membaca", "sandiBelum", false, (st) => getBytes(ref(st, MATERI_1)), { tulis: false });
  const tentorSandi = { label: "tentor slot dengan email belum terverifikasi", st: (e) => e.authenticatedContext("tentorApu", { email: "tentorApu@contoh.id", email_verified: false }).storage() };
  serangan("materi: akun sandi belum verifikasi (tentor slot) tidak menulis", tentorSandi, false, (st) => unggah(st, `materi/${ID.utama}/A_pu_1/A_pu_1_${baru()}.pdf`, { tipe: PDF, pemilik: "tentorApu" }));
  serangan("materi: akun sandi belum verifikasi (tentor slot) tidak membaca", tentorSandi, false, (st) => getBytes(ref(st, MATERI_1)), { tulis: false });
  serangan("materi: tamu tidak membaca", "tamu", false, (st) => getBytes(ref(st, MATERI_1)), { tulis: false });
  serangan("materi: peserta program lain tetap membaca (akun portal sah)", "pesertaLain", true, (st) => getBytes(ref(st, MATERI_1)), { tulis: false });
  serangan("materi: pendaftar menunggu membaca (akun portal sah)", "menunggu", true, (st) => getBytes(ref(st, MATERI_1)), { tulis: false });
}

// ---------------------------------------------------------------------------------------------
// bank/{uid}/{berkas}: penulis (tentor atau admin) <= 2 MiB jpeg/png/webp; baca pemilik dan admin

for (const a of SEMUA) {
  // A-173: tentor diterima dan admin menulis ke folder SENDIRI; admin tidak menulis ke atau menghapus dari folder tentor.
  const penulisBank = a === "tentor" || a === "tentorLain" || admin(a);
  kasus("bank", a, "create", penulisBank, (st) => unggah(st, `bank/${uidIsi(a)}/g${baru()}.png`, { tipe: "image/png" }), { tulis: true, sasaran: "folder sendiri" });
  kasus("bank", a, "create", a === "tentor", (st) => unggah(st, `bank/tentorApu/g${baru()}.png`, { tipe: "image/png" }), { tulis: true, sasaran: "folder tentorApu" });
  kasus("bank", a, "get", admin(a) || a === "tentor", (st) => getBytes(ref(st, "bank/tentorApu/g1.png")), { sasaran: "milik tentorApu" });
  // Gambar yang sudah terunggah tidak berubah dan tidak hilang (A-222): soal yang sudah diajukan atau disalin ke tryout memakainya.
  kasus("bank", a, "update", false, (st) => unggah(st, "bank/tentorApu/g1.png", { tipe: "image/png" }), { tulis: true, sasaran: "menimpa gambar tentorApu" });
  kasus("bank", a, "delete", false, (st) => deleteObject(ref(st, "bank/tentorApu/g1.png")), { tulis: true, sasaran: "milik tentorApu" });
}
{
  const T = "tentor";
  for (const [tipe, ekstensi] of [["image/jpeg", "jpg"], ["image/png", "png"], ["image/webp", "webp"]]) {
    serangan(`bank: ${tipe} diizinkan`, T, true, (st) => unggah(st, `bank/tentorApu/g${baru()}.${ekstensi}`, { tipe }));
  }
  for (const [tipe, ekstensi] of [["image/svg+xml", "svg"], ["image/gif", "gif"], ["text/html", "html"], ["application/pdf", "pdf"], ["application/javascript", "js"]]) {
    serangan(`bank: ${tipe} ditolak`, T, false, (st) => unggah(st, `bank/tentorApu/g${baru()}.${ekstensi}`, { tipe }));
  }
  serangan("bank: 1 MiB diterima", T, true, (st) => unggah(st, `bank/tentorApu/g${baru()}.png`, { tipe: "image/png", ukuran: MIB }));
  serangan("bank: 2 MiB + 1 byte ditolak", T, false, (st) => unggah(st, `bank/tentorApu/g${baru()}.png`, { tipe: "image/png", ukuran: 2 * MIB + 1 }));
  serangan("bank: 3 MiB ditolak", T, false, (st) => unggah(st, `bank/tentorApu/g${baru()}.png`, { tipe: "image/png", ukuran: 3 * MIB }));
  serangan("bank: tanpa contentType ditolak", T, false, (st) => unggah(st, `bank/tentorApu/g${baru()}.png`));
  serangan("bank: tentor menulis ke folder tentor lain ditolak", T, false, (st) => unggah(st, `bank/tentorBpu/g${baru()}.png`, { tipe: "image/png" }));
  serangan("bank: path berlapis ditolak", T, false, (st) => unggah(st, `bank/tentorApu/sub/g${baru()}.png`, { tipe: "image/png" }));
  serangan("bank: path traversal ke folder tentor lain ditolak", T, false, (st) => unggah(st, `bank/tentorApu/../tentorBpu/g${baru()}.png`, { tipe: "image/png" }));
  serangan("bank: tentor lain tidak membaca gambar tentor ini", "tentorLain", false, (st) => getBytes(ref(st, "bank/tentorApu/g1.png")), { tulis: false });
  serangan("bank: peserta tidak membaca", "peserta", false, (st) => getBytes(ref(st, "bank/tentorApu/g1.png")), { tulis: false });
  serangan("bank: list folder tentor oleh tentor lain ditolak", "tentorLain", false, (st) => listAll(ref(st, "bank/tentorApu")), { tulis: false });
  serangan("bank: list folder tentor oleh peserta ditolak", "peserta", false, (st) => listAll(ref(st, "bank/tentorApu")), { tulis: false });
  const tentorMenunggu = { label: "tentor yang keanggotaannya masih menunggu", st: (e) => e.authenticatedContext("tentorMenunggu", { email: "tentorMenunggu@contoh.id", email_verified: true }).storage() };
  serangan("bank: tentor yang keanggotaannya menunggu tidak bisa menulis", tentorMenunggu, false, (st) => unggah(st, `bank/tentorMenunggu/g${baru()}.png`, { tipe: "image/png" }));
  const tentorSandiBank = { label: "tentor dengan email belum terverifikasi", st: (e) => e.authenticatedContext("tentorApu", { email: "tentorApu@contoh.id", email_verified: false }).storage() };
  serangan("bank: email belum terverifikasi tidak bisa menulis walau tentor", tentorSandiBank, false, (st) => unggah(st, `bank/tentorApu/g${baru()}.png`, { tipe: "image/png" }));
  serangan("bank: admin SVG ditolak", "admin", false, (st) => unggah(st, `bank/admin1/g${baru()}.svg`, { tipe: "image/svg+xml" }));
  serangan("bank: admin 2 MiB + 1 byte ditolak", "admin", false, (st) => unggah(st, `bank/admin1/g${baru()}.png`, { tipe: "image/png", ukuran: 2 * MIB + 1 }));
  const adminSandiBank = { label: "admin dengan email belum terverifikasi", st: (e) => e.authenticatedContext("admin1", { email: "admin1@contoh.id", email_verified: false }).storage() };
  serangan("bank: email belum terverifikasi tidak bisa menulis walau admin", adminSandiBank, false, (st) => unggah(st, `bank/admin1/g${baru()}.png`, { tipe: "image/png" }));

  // Admin menimpa atau menghapus gambarnya sendiri juga ditolak; tentor mengunggah ulang dengan nama baru tetap bisa.
  const gambarAdmin = (jalankan) => async (st) => {
    await env.withSecurityRulesDisabled((k) => unggah(k.storage(), "bank/admin1/g1.png", { tipe: "image/png" }));
    kotor = true;
    return jalankan(ref(st, "bank/admin1/g1.png"));
  };
  serangan("bank: admin menimpa gambarnya sendiri ditolak", "admin", false, gambarAdmin((r) => uploadBytes(r, isi(10), { contentType: "image/png" })));
  serangan("bank: admin menghapus gambarnya sendiri ditolak", "admin", false, gambarAdmin((r) => deleteObject(r)));
  serangan("bank: gambar pengganti diunggah dengan nama baru", T, true, (st) => unggah(st, `bank/tentorApu/g1-${baru()}.png`, { tipe: "image/png" }));
}

// ---------------------------------------------------------------------------------------------
// Hak admin di Storage juga mensyaratkan email terverifikasi (kontrak 7.1, A-222).
{
  const adminSandi = { label: "admin dengan email belum terverifikasi", st: (e) => e.authenticatedContext("admin1", { email: "admin1@contoh.id", email_verified: false }).storage() };
  const terlarang = {
    "melihat daftar gambar soal": (st) => listAll(ref(st, "soal/u1")),
    "mengunggah gambar soal": (st) => unggah(st, `soal/u1/g${baru()}.png`, { tipe: "image/png" }),
    "melihat daftar gambar pertanyaan": (st) => listAll(ref(st, `pertanyaan/${ID.utama}`)),
    "mengunggah gambar pertanyaan": (st) => unggah(st, `pertanyaan/${ID.utama}/g${baru()}.png`, { tipe: "image/png" }),
    "menghapus gambar pertanyaan": (st) => deleteObject(ref(st, `pertanyaan/${ID.utama}/q1.png`)),
    "mengunggah materi": (st) => unggah(st, `materi/${ID.utama}/A_pu_1/A_pu_1_${baru()}.pdf`, { tipe: PDF, pemilik: "admin1" }),
    "menghapus materi": (st) => deleteObject(ref(st, MATERI_1)),
    "membaca gambar bank milik tentor": (st) => getBytes(ref(st, "bank/tentorApu/g1.png")),
    "membaca foto alumni": (st) => getBytes(ref(st, `alumni/${ALUMNI.berfoto}/foto-1.jpg`)),
    "mengunggah foto alumni": (st) => unggah(st, `alumni/${ALUMNI.berfoto}/foto-${baru()}.jpg`, { tipe: "image/jpeg" }),
  };
  for (const [nama, jalankan] of Object.entries(terlarang)) {
    serangan(`admin yang emailnya belum diverifikasi tidak ${nama}`, adminSandi, false, jalankan);
  }
}

// ---------------------------------------------------------------------------------------------
// soal/{ujianId}/{berkas}: admin tulis <= 2 MiB jpeg/png/webp; get akun login; list hanya admin

for (const a of SEMUA) {
  // A-46: get hanya butuh masuk(); akun sandi belum verifikasi pun boleh (tamu ditolak).
  kasus("soal", a, "get", a !== "tamu", (st) => getBytes(ref(st, "soal/u1/s1.png")));
  kasus("soal", a, "list", admin(a), (st) => listAll(ref(st, "soal/u1")));
  kasus("soal", a, "create", admin(a), (st) => unggah(st, `soal/u1/g${baru()}.png`, { tipe: "image/png" }), { tulis: true });
  kasus("soal", a, "update", admin(a), (st) => unggah(st, "soal/u1/s1.png", { tipe: "image/png" }), { tulis: true, sasaran: "menimpa gambar soal" });
}
{
  const A = "admin";
  for (const [tipe, ekstensi] of [["image/jpeg", "jpg"], ["image/png", "png"], ["image/webp", "webp"]]) {
    serangan(`soal: ${tipe} diizinkan`, A, true, (st) => unggah(st, `soal/u1/g${baru()}.${ekstensi}`, { tipe }));
  }
  for (const [tipe, ekstensi] of [["image/svg+xml", "svg"], ["image/gif", "gif"], ["text/html", "html"], ["application/pdf", "pdf"], ["application/javascript", "js"]]) {
    serangan(`soal: ${tipe} ditolak`, A, false, (st) => unggah(st, `soal/u1/g${baru()}.${ekstensi}`, { tipe }));
  }
  serangan("soal: SVG disamarkan dengan ekstensi png ditolak", A, false, (st) => unggah(st, `soal/u1/g${baru()}.png`, { tipe: "image/svg+xml" }));
  serangan("soal: 1 MiB diterima", A, true, (st) => unggah(st, `soal/u1/g${baru()}.png`, { tipe: "image/png", ukuran: MIB }));
  serangan("soal: tepat 2 MiB ditolak (harus < 2 * 1024 * 1024)", A, false, (st) => unggah(st, `soal/u1/g${baru()}.png`, { tipe: "image/png", ukuran: 2 * MIB }));
  serangan("soal: 2 MiB - 1 byte diterima", A, true, (st) => unggah(st, `soal/u1/g${baru()}.png`, { tipe: "image/png", ukuran: 2 * MIB - 1 }));
  serangan("soal: tanpa contentType ditolak", A, false, (st) => unggah(st, `soal/u1/g${baru()}.png`));
  serangan("soal: tentor tidak bisa menulis", "tentor", false, (st) => unggah(st, `soal/u1/g${baru()}.png`, { tipe: "image/png" }));
  serangan("soal: peserta tidak bisa menulis", "peserta", false, (st) => unggah(st, `soal/u1/g${baru()}.png`, { tipe: "image/png" }));
  serangan("soal: tentor tidak bisa list", "tentor", false, (st) => listAll(ref(st, "soal/u1")), { tulis: false });
  serangan("soal: peserta tidak bisa list seluruh folder soal", "peserta", false, (st) => listAll(ref(st, "soal")), { tulis: false });
  serangan("soal: peserta membaca gambar soal (akun login)", "peserta", true, (st) => getBytes(ref(st, "soal/u1/s1.png")), { tulis: false });
}

// ---------------------------------------------------------------------------------------------
// pertanyaan/{pid}/{berkas} (A-166): gambar ilustrasi pertanyaan pendaftaran; aturan sama dengan soal.

const GAMBAR_TANYA = `pertanyaan/${ID.utama}/q1.png`;
for (const a of SEMUA) {
  kasus("pertanyaan", a, "get", a !== "tamu", (st) => getBytes(ref(st, GAMBAR_TANYA)));
  kasus("pertanyaan", a, "list", admin(a), (st) => listAll(ref(st, `pertanyaan/${ID.utama}`)));
  kasus("pertanyaan", a, "create", admin(a), (st) => unggah(st, `pertanyaan/${ID.utama}/g${baru()}.png`, { tipe: "image/png" }), { tulis: true });
  kasus("pertanyaan", a, "update", admin(a), (st) => unggah(st, GAMBAR_TANYA, { tipe: "image/png" }), { tulis: true, sasaran: "menimpa gambar pertanyaan" });
  kasus("pertanyaan", a, "delete", admin(a), (st) => deleteObject(ref(st, GAMBAR_TANYA)), { tulis: true });
}
{
  const A = "admin";
  const jalurBaru = (ekstensi = "png") => `pertanyaan/${ID.utama}/g${baru()}.${ekstensi}`;
  for (const [tipe, ekstensi] of [["image/jpeg", "jpg"], ["image/png", "png"], ["image/webp", "webp"]]) {
    serangan(`pertanyaan: ${tipe} diizinkan`, A, true, (st) => unggah(st, jalurBaru(ekstensi), { tipe }));
  }
  for (const [tipe, ekstensi] of [["image/svg+xml", "svg"], ["text/html", "html"], ["application/pdf", "pdf"]]) {
    serangan(`pertanyaan: ${tipe} ditolak`, A, false, (st) => unggah(st, jalurBaru(ekstensi), { tipe }));
  }
  serangan("pertanyaan: 2 MiB - 1 byte diterima", A, true, (st) => unggah(st, jalurBaru(), { tipe: "image/png", ukuran: 2 * MIB - 1 }));
  serangan("pertanyaan: tepat 2 MiB ditolak", A, false, (st) => unggah(st, jalurBaru(), { tipe: "image/png", ukuran: 2 * MIB }));
  serangan("pertanyaan: path berlapis ditolak", A, false, (st) => unggah(st, `pertanyaan/${ID.utama}/sub/g${baru()}.png`, { tipe: "image/png" }));
  serangan("pertanyaan: tentor tidak bisa menulis", "tentor", false, (st) => unggah(st, jalurBaru(), { tipe: "image/png" }));
  serangan("pertanyaan: peserta tidak bisa menghapus", "peserta", false, (st) => deleteObject(ref(st, GAMBAR_TANYA)));
}

// ---------------------------------------------------------------------------------------------
// alumni/{id}/{berkas} (MATRIKS_AKSES "storage:alumni/**"): lewat SDK hanya admin (baca, tulis, hapus), gambar
// jpeg/png/webp di bawah 1 MiB. Anggota memuat foto lewat URL bertoken di dokumen alumni, bukan lewat rules ini.

const FOTO_ALUMNI = `alumni/${ALUMNI.berfoto}/foto-1.jpg`;
for (const a of SEMUA) {
  kasus("alumni", a, "get", admin(a), (st) => getBytes(ref(st, FOTO_ALUMNI)), { sasaran: "foto alumni" });
  kasus("alumni", a, "list", admin(a), (st) => listAll(ref(st, `alumni/${ALUMNI.berfoto}`)));
  kasus("alumni", a, "create", admin(a), (st) => unggah(st, `alumni/${ALUMNI.berfoto}/foto-${baru()}.jpg`, { tipe: "image/jpeg" }), { tulis: true });
  kasus("alumni", a, "update", admin(a), (st) => unggah(st, FOTO_ALUMNI, { tipe: "image/jpeg" }), { tulis: true, sasaran: "menimpa foto alumni" });
  kasus("alumni", a, "delete", admin(a), (st) => deleteObject(ref(st, FOTO_ALUMNI)), { tulis: true });
}
{
  const A = "admin";
  const jalurBaru = (ekstensi = "jpg") => `alumni/${ALUMNI.berfoto}/foto-${baru()}.${ekstensi}`;
  for (const [tipe, ekstensi] of [["image/jpeg", "jpg"], ["image/png", "png"], ["image/webp", "webp"]]) {
    serangan(`alumni: ${tipe} diizinkan`, A, true, (st) => unggah(st, jalurBaru(ekstensi), { tipe }));
  }
  for (const [tipe, ekstensi] of [["image/svg+xml", "svg"], ["image/gif", "gif"], ["text/html", "html"], ["application/pdf", "pdf"], ["application/javascript", "js"], ["text/plain", "txt"]]) {
    serangan(`alumni: ${tipe} ditolak`, A, false, (st) => unggah(st, jalurBaru(ekstensi), { tipe }));
  }
  serangan("alumni: SVG disamarkan dengan ekstensi jpg ditolak", A, false, (st) => unggah(st, jalurBaru(), { tipe: "image/svg+xml" }));
  serangan("alumni: contentType jpeg huruf besar ditolak", A, false, (st) => unggah(st, jalurBaru(), { tipe: "IMAGE/JPEG" }));
  serangan("alumni: tanpa contentType ditolak", A, false, (st) => unggah(st, jalurBaru()));
  serangan("alumni: 1 MiB - 1 byte diterima", A, true, (st) => unggah(st, jalurBaru(), { tipe: "image/jpeg", ukuran: MIB - 1 }));
  serangan("alumni: tepat 1 MiB ditolak (harus < 1 MiB)", A, false, (st) => unggah(st, jalurBaru(), { tipe: "image/jpeg", ukuran: MIB }));
  serangan("alumni: 2 MiB ditolak", A, false, (st) => unggah(st, jalurBaru(), { tipe: "image/jpeg", ukuran: 2 * MIB }));
  serangan("alumni: menimpa dengan berkas bukan gambar ditolak", A, false, (st) => unggah(st, FOTO_ALUMNI, { tipe: "text/html" }));
  serangan("alumni: admin menghapus foto", A, true, (st) => deleteObject(ref(st, FOTO_ALUMNI)));
  // Anggota diterima program yang membuka Konsultasi Jurusan tetap tidak memakai SDK Storage untuk foto alumni.
  for (const a of ["peserta", "tentor", "fasilitator"]) {
    serangan("alumni: anggota diterima tidak membaca lewat SDK", a, false, (st) => getBytes(ref(st, FOTO_ALUMNI)), { tulis: false });
    serangan("alumni: anggota diterima tidak list folder", a, false, (st) => listAll(ref(st, "alumni")), { tulis: false });
    serangan("alumni: anggota diterima tidak mengunggah", a, false, (st) => unggah(st, jalurBaru(), { tipe: "image/jpeg" }));
    serangan("alumni: anggota diterima tidak menghapus", a, false, (st) => deleteObject(ref(st, FOTO_ALUMNI)));
  }
  serangan("alumni: tamu tidak membaca", "tamu", false, (st) => getBytes(ref(st, FOTO_ALUMNI)), { tulis: false });
  serangan("alumni: tamu tidak mengunggah", "tamu", false, (st) => unggah(st, jalurBaru(), { tipe: "image/jpeg" }));
}

// ---------------------------------------------------------------------------------------------
// Jalur tak dikenal: ditolak untuk semua (termasuk admin)

for (const a of ["peserta", "tentor", "admin"]) {
  serangan("jalur tak dikenal ditolak (tulis)", a, false, (st) => unggah(st, `lain/${uidIsi(a)}/x.png`, { tipe: "image/png" }));
  serangan("jalur tak dikenal ditolak (baca)", a, false, (st) => getBytes(ref(st, `lain/x.png`)), { tulis: false });
  serangan("akar bucket tidak bisa di-list", a, false, (st) => listAll(ref(st, "")), { tulis: false });
}

// Fasilitator tidak mendapat hak unggah materi (hanya tentor slot atau admin).
for (const a of ["fasilitator", "fasilitatorLain"]) {
  serangan("materi: fasilitator tidak menulis ke folder pertemuan slotnya", a, false, (st) => unggah(st, `materi/${ID.utama}/A_pk_1/A_pk_1_${baru()}.pdf`, { tipe: PDF, pemilik: uidIsi(a) }));
}
