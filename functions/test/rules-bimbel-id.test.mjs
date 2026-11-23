// Tes id pertemuan tidak kanonik di rules Firestore program bimbel.
// Menutup mutan F34 ("polaPertemuan fase longgar" di scripts/uji-mutasi-aturan.mjs): fase boleh 0 dan 00..99.
// Diturunkan HANYA dari kontrak docs/program-bimbel.md versi 1.2: bagian 4.7 (id pertemuan untuk `meet`:
// `^[A-Za-z0-9]{1,10}_[a-z0-9]{1,12}_([1-9]|1[0-2])$`, fase 1..12 tanpa nol di depan), 7.7 dan A-44 (tulis `meet`:
// id berpola dan `exists(pertemuan)`, juga untuk admin), 7.8 dan A-43 (`materi`: id berpola; `list` wajib
// `where pertemuanId ==` untuk semua akun, admin juga) dan A-52 (rules memakai fase `([1-9]|1[0-2])`).
//
// Pola id dipakai di tiga tempat rules: tulis `meet`, buat `materi`, dan `list` `materi`. Agar HANYA pola id yang
// menolak, setiap id di-seed lengkap lewat withSecurityRulesDisabled: dokumen pertemuan ada (exists lulus), slot
// turunannya (kelas_mapel dari split '_') ada dan memuat tentorApu serta fasA, program berjalan, dan isi tulisan sah.
// Kontrol positif (id kanonik, seed dan tulisan yang sama) menunjukkan bahwa selain id-nya tulisan itu sah.
//
// Nama tes berawalan "redteam:" (uji mutasi hanya menghitung tes bernama matriks: atau redteam:). Berkas ini harus
// tercantum di TES_FIRESTORE pada scripts/uji-mutasi-aturan.mjs supaya F34 terbunuh saat uji mutasi.
import { after, before, beforeEach, test } from "node:test";
import { assertFails, assertSucceeds } from "@firebase/rules-unit-testing";
import { collection, deleteDoc, doc, getDocs, limit as batas, query, setDoc, Timestamp, updateDoc, where } from "firebase/firestore";
import { AKTOR, buatLingkungan, dbAktor, ID, LABEL, materiTautan, semai, slotDari, stempel } from "./bantu-bimbel.mjs";

/** Id pertemuan yang BUKAN kanonik (kontrak 4.7), dengan alasannya. Kelas `[A-Za-z0-9]{1,10}`, mapel `[a-z0-9]{1,12}`, fase 1..12. */
const TAK_KANONIK = [
  ["A_pu_0", "fase 0"],
  ["A_pu_00", "fase 00"],
  ["A_pu_01", "fase berawalan nol"],
  ["A_pu_13", "fase di atas 12"],
  ["A_pu_001", "fase tiga digit"],
  ["A_pu_", "fase kosong"],
  ["A_pu", "tanpa fase"],
  ["A__1", "mapel kosong"],
  ["a_PU_1", "mapel huruf besar"],
];

/** Id kanonik (kontrol positif): batas bawah dan atas fase, serta peralihan 9 ke 10. */
const KANONIK = ["A_pu_1", "A_pu_9", "A_pu_10", "A_pu_12"];

const SEMUA_ID = [...TAK_KANONIK.map(([id]) => id), ...KANONIK];
const nama = (id) => JSON.stringify(id);

// ---------------------------------------------------------------------------------------------
// Data seed tambahan (di atas seed bersama)

const lampau = () => Timestamp.fromMillis(Date.now() - 86_400_000);

/** Slot dengan tentorApu dan fasA sekaligus, supaya cabang tentor dan cabang fasilitator sama-sama lolos untuk id apa pun. */
function slotGanda(slotId) {
  const [kelas, mapel] = slotId.split("_");
  return [
    `program/${ID.utama}/slot/${slotId}`,
    {
      kelas,
      mapel,
      tentor: [{ uid: "tentorApu", nama: "Tentor Contoh" }],
      tentorUid: ["tentorApu"],
      fasilitator: [{ uid: "fasA", nama: "Fasilitator Contoh" }],
      fasilitatorUid: ["fasA"],
      diperbarui: lampau(),
    },
  ];
}

/** Dokumen pertemuan apa adanya di bawah id itu: hanya keberadaannya yang diperiksa rules (`exists`). */
const pertemuanContoh = (id) => [
  `program/${ID.utama}/pertemuan/${id}`,
  {
    kelas: id.split("_")[0],
    mapel: id.split("_")[1] ?? "",
    judul: `Pertemuan uji ${id}`,
    mulai: null,
    selesai: null,
    linkRekaman: "",
    catatan: "",
    absenDibuka: false,
    absenSampai: null,
    bukaKe: 0,
    dibuat: lampau(),
    diperbarui: lampau(),
    diperbaruiOleh: null,
  },
];

function dokumenTambahan() {
  const slot = [...new Set(SEMUA_ID.map(slotDari))].map(slotGanda);
  return [...slot, ...SEMUA_ID.map(pertemuanContoh)];
}

let env;
let kotor = false;

async function semaiId() {
  await semai(env);
  await env.withSecurityRulesDisabled(async (konteks) => {
    const db = konteks.firestore();
    await Promise.all(dokumenTambahan().map(([jalur, data]) => setDoc(doc(db, jalur), data)));
  });
}

before(async () => {
  env = await buatLingkungan();
  await semaiId();
});
beforeEach(async () => {
  if (kotor) {
    await semaiId();
    kotor = false;
  }
});
after(async () => env?.cleanup());

/**
 * Satu serangan. `siapkan(db)` (opsional) mengatur dokumen dengan rules mati tepat sebelum aktor mencoba, supaya
 * keadaan awal (dokumen ada atau tidak) tidak bergantung pada urutan tes. `tulis`: tes ini bisa mengubah data.
 */
function serangan(judul, aktor, harap, jalankan, { siapkan, tulis = true } = {}) {
  test(`redteam: ${judul} | ${LABEL[aktor]} | ${harap ? "boleh" : "ditolak"}`, async () => {
    if (siapkan) await env.withSecurityRulesDisabled(async (konteks) => siapkan(konteks.firestore()));
    const db = dbAktor(env, aktor);
    try {
      if (harap) await assertSucceeds(jalankan(db));
      else await assertFails(jalankan(db));
    } catch (galat) {
      if (tulis) kotor = true;
      throw galat;
    }
    if (tulis && harap) kotor = true;
  });
}

// ---------------------------------------------------------------------------------------------
// meet/{pertemuanId}: create dan update oleh admin dan fasilitator slot. Isi tulisan sah, pertemuan ada, slot cocok.

const jalurMeet = (id) => `program/${ID.utama}/meet/${id}`;
const isiMeet = (aktor) => ({ tautan: "https://meet.google.com/xyz-abcd-efg", diperbarui: stempel(), diperbaruiOleh: AKTOR[aktor].uid });
const meetAwal = () => ({ tautan: "https://meet.google.com/abc-defg-hij", diperbarui: lampau(), diperbaruiOleh: null });

/** `create`: dokumen meet dihapus dulu (tidak ada); `update`: dokumen meet disiapkan (ada). */
function tesMeet(id, keterangan, aktor, op, harap) {
  const jalur = jalurMeet(id);
  serangan(
    `id pertemuan ${harap ? "kanonik" : "tidak kanonik"}: meet ${op} ${nama(id)}${keterangan ? ` (${keterangan})` : ""}`,
    aktor,
    harap,
    (db) => (op === "update" ? updateDoc(doc(db, jalur), isiMeet(aktor)) : setDoc(doc(db, jalur), isiMeet(aktor))),
    { siapkan: (db) => (op === "update" ? setDoc(doc(db, jalur), meetAwal()) : deleteDoc(doc(db, jalur))) },
  );
}

for (const aktor of ["admin", "fasilitator"]) {
  for (const op of ["create", "update"]) {
    for (const [id, alasan] of TAK_KANONIK) tesMeet(id, alasan, aktor, op, false);
    for (const id of KANONIK) tesMeet(id, "", aktor, op, true);
  }
}

// ---------------------------------------------------------------------------------------------
// materi: list where pertemuanId == id (limit 100). Pola id berlaku untuk semua akun, admin juga (A-43).

const daftarMateri = (id) => (db) => getDocs(query(collection(db, `program/${ID.utama}/materi`), where("pertemuanId", "==", id), batas(100)));

for (const aktor of ["peserta", "tentor", "admin"]) {
  for (const [id, alasan] of TAK_KANONIK) {
    serangan(`id pertemuan tidak kanonik: list materi where pertemuanId == ${nama(id)} (${alasan})`, aktor, false, daftarMateri(id), { tulis: false });
  }
  for (const id of KANONIK) {
    serangan(`id pertemuan kanonik: list materi where pertemuanId == ${nama(id)}`, aktor, true, daftarMateri(id), { tulis: false });
  }
}

// ---------------------------------------------------------------------------------------------
// materi: create dengan pertemuanId (id materi {pertemuanId}_3) oleh tentor slot dan admin. Isi sah, pertemuan ada.

const buatMateri = (id, aktor) => (db) => setDoc(doc(db, `program/${ID.utama}/materi/${id}_3`), materiTautan({ pertemuanId: id, uid: AKTOR[aktor].uid }));

for (const aktor of ["tentor", "admin"]) {
  for (const [id, alasan] of TAK_KANONIK) {
    serangan(`id pertemuan tidak kanonik: materi create pertemuanId ${nama(id)} (${alasan})`, aktor, false, buatMateri(id, aktor));
  }
  for (const id of KANONIK) {
    serangan(`id pertemuan kanonik: materi create pertemuanId ${nama(id)}`, aktor, true, buatMateri(id, aktor));
  }
}
