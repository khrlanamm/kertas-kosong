// Tes matriks rules Firestore program bimbel.
// Diturunkan HANYA dari kontrak docs/program-bimbel.md versi 1.2 (bagian 2, 3, 4, 6, 7, 13 dan amandemen A-41 sampai A-46),
// bukan dari firestore.rules. Setiap koleksi baru x setiap aktor x operasi.
// Nama tes berawalan "matriks:" (generator) atau "redteam:" (serangan, bagian 13).
import { after, before, beforeEach, test } from "node:test";
import { assertFails, assertSucceeds } from "@firebase/rules-unit-testing";
import {
  collection,
  collectionGroup,
  deleteDoc, deleteField,
  doc,
  getDoc,
  getDocs,
  limit as batas,
  orderBy,
  query,
  setDoc,
  Timestamp,
  updateDoc,
  where,
} from "firebase/firestore";
import {
  AKTOR,
  ALUMNI,
  alumniBaru,
  BACAAN_KABAR_ADA,
  bacaanBaru,
  KODE_SERTIFIKAT,
  buatLingkungan,
  dbAktor,
  fasilitatorSlot,
  ID,
  LABEL,
  materiBerkas,
  materiCatatan,
  materiTautan,
  muatVektorTautan,
  sebagai,
  semai,
  soalBaru,
  stafSlot,
  stempel,
  tamu,
  tautanPanjang,
  tentorSlot,
  urlFotoAlumni,
} from "./bantu-bimbel.mjs";
import { profilLengkap } from "./bantu-profil.mjs";

let env;
let kotor = false;

before(async () => {
  env = await buatLingkungan();
  await semai(env);
});
beforeEach(async () => {
  if (kotor) {
    await semai(env);
    kotor = false;
  }
});
after(async () => env?.cleanup());

// ---------------------------------------------------------------------------------------------
// Mesin pembangkit tes

const u = (a) => AKTOR[a].uid;
const uidIsi = (a) => u(a) ?? "tamu";
const SEMUA = Object.keys(AKTOR);
const SAH = SEMUA.filter((a) => a !== "tamu" && a !== "sandiBelum");
const PUNYA_DOKUMEN = SEMUA.filter((a) => a !== "tamu" && a !== "admin"); // aktor yang punya dokumen "milik sendiri"
const ANGGOTA = ["peserta", "tentor", "tentorLain", "fasilitator", "fasilitatorLain"];
const pidMilik = (a) => (a === "pesertaLain" ? ID.lain : ID.utama);
const P = (pid, sub) => `program/${pid}/${sub}`;
const admin = (a) => a === "admin";

const namaKasus = (koleksi, aktor, op, sasaran, harap) =>
  `matriks: ${koleksi} | ${LABEL[aktor]} | ${op}${sasaran ? ` [${sasaran}]` : ""} | ${harap === null ? "tidak ditegaskan" : harap ? "boleh" : "ditolak"}`;

/**
 * Satu kasus. `harap`: true = assertSucceeds, false = assertFails, null = kontrak tidak menegaskan (dilewati).
 * Kontrak v1.2 memutuskan semua sel, jadi tidak ada sel null saat ini. `null` dipertahankan supaya celah kontrak
 * berikutnya tampil sebagai "skipped" di ringkasan tes, bukan lolos diam-diam.
 */
function kasus(koleksi, aktor, op, harap, jalankan, { sasaran = "", tulis = false, alasan = "kontrak tidak menegaskan sel ini" } = {}) {
  const nama = namaKasus(koleksi, aktor, op, sasaran, harap);
  if (harap === null) {
    test(nama, { skip: alasan }, () => {});
    return;
  }
  test(nama, async () => {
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

/** Satu kasus serangan bebas (bukan dari matriks). `jalankan(db)` menerima Firestore aktor. */
function serangan(nama, aktor, harap, jalankan, { tulis = true } = {}) {
  const label = typeof aktor === "string" ? LABEL[aktor] : "keadaan khusus";
  test(`redteam: ${nama} | ${label} | ${harap ? "boleh" : "ditolak"}`, async () => {
    const db = typeof aktor === "string" ? dbAktor(env, aktor) : aktor(env);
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

const baca = (jalur) => (db) => getDoc(doc(db, jalur));
const daftar = (jalur, ...kendala) => (db) => getDocs(query(collection(db, jalur), ...kendala));
const buat = (jalur, data) => (db) => setDoc(doc(db, jalur), typeof data === "function" ? data(db) : data);
const ubah = (jalur, data) => (db) => updateDoc(doc(db, jalur), data);
const hapus = (jalur) => (db) => deleteDoc(doc(db, jalur));

/** Cakupan operasi baca untuk koleksi yang bacanya dibatasi. Admin dibebaskan dari batas limit (7.9); akun lain wajib limit. */
function bacaDanDaftar({ koleksi, jalurKoleksi, jalurDok, bolehBaca, bolehDaftar = bolehBaca, batasMaks = 300, kendala = [] }) {
  for (const a of SEMUA) {
    kasus(koleksi, a, "get", bolehBaca(a), baca(jalurDok));
    kasus(koleksi, a, `list limit ${batasMaks}`, bolehDaftar(a), daftar(jalurKoleksi, ...kendala, batas(batasMaks)));
    kasus(koleksi, a, "list tanpa limit", admin(a), daftar(jalurKoleksi, ...kendala));
    kasus(koleksi, a, `list limit ${batasMaks + 1}`, admin(a), daftar(jalurKoleksi, ...kendala, batas(batasMaks + 1)));
  }
}

/** Koleksi yang semua tulis klien ditolak, termasuk admin (kecuali `bolehTulis`). */
function tulisDitolak({ koleksi, jalurBaru, dataBaru, jalurAda, dataUbah, bolehTulis = () => false }) {
  for (const a of SEMUA) {
    kasus(koleksi, a, "create", bolehTulis(a, "create"), (db) => setDoc(doc(db, jalurBaru), typeof dataBaru === "function" ? dataBaru(a) : dataBaru), { tulis: true });
    kasus(koleksi, a, "update", bolehTulis(a, "update"), (db) => updateDoc(doc(db, jalurAda), typeof dataUbah === "function" ? dataUbah(a) : dataUbah), { tulis: true });
    kasus(koleksi, a, "delete", bolehTulis(a, "delete"), (db) => deleteDoc(doc(db, jalurAda)), { tulis: true });
  }
}

// ---------------------------------------------------------------------------------------------
// keanggotaan/{uid}: baca milik sendiri atau admin; tulis false untuk semua

{
  const K = "keanggotaan";
  for (const a of SEMUA) {
    if (PUNYA_DOKUMEN.includes(a)) kasus(K, a, "get", true, baca(`keanggotaan/${u(a)}`), { sasaran: "milik sendiri" });
    kasus(K, a, "get", admin(a) || a === "peserta", baca("keanggotaan/pesertaA"), { sasaran: "milik peserta program ini" });
    kasus(K, a, "get", admin(a) || a === "tentor", baca("keanggotaan/tentorApu"), { sasaran: "milik tentor program ini" });
    kasus(K, a, "list limit 300", admin(a), daftar(K, batas(300)));
    kasus(K, a, "list tanpa limit", admin(a), daftar(K));
    kasus(K, a, "create", false, (db) => setDoc(doc(db, `keanggotaan/baru-${uidIsi(a)}`), { uid: `baru-${uidIsi(a)}`, programId: ID.utama, peran: "peserta", status: "diterima", kelas: "A" }), { tulis: true });
    kasus(K, a, "update", false, (db) => updateDoc(doc(db, `keanggotaan/${PUNYA_DOKUMEN.includes(a) ? u(a) : "pesertaA"}`), { peran: "tentor", status: "diterima" }), { tulis: true });
    kasus(K, a, "delete", false, (db) => deleteDoc(doc(db, `keanggotaan/${PUNYA_DOKUMEN.includes(a) ? u(a) : "pesertaA"}`)), { tulis: true });
  }
}

// ---------------------------------------------------------------------------------------------
// program/{pid}: baca admin atau akun sah untuk status terbit/selesai; tulis false untuk semua

{
  const K = "program";
  const statusSah = ["terbit", "selesai"];
  for (const a of SEMUA) {
    kasus(K, a, "get", SAH.includes(a), baca(`program/${ID.utama}`), { sasaran: "terbit" });
    kasus(K, a, "get", SAH.includes(a), baca(`program/${ID.selesai}`), { sasaran: "selesai" });
    kasus(K, a, "get", admin(a), baca(`program/${ID.draf}`), { sasaran: "draf" });
    kasus(K, a, "get", admin(a), baca(`program/${ID.dihapus}`), { sasaran: "dihapus" });
    kasus(K, a, "list limit 300", SAH.includes(a), daftar("program", where("status", "in", statusSah), batas(300)), { sasaran: "hanya terbit/selesai" });
    kasus(K, a, "list tanpa limit", SAH.includes(a), daftar("program", where("status", "in", statusSah)), { sasaran: "hanya terbit/selesai" });
    kasus(K, a, "list limit 300", admin(a), daftar("program", batas(300)), { sasaran: "tanpa saringan status (memuat draf)" });
    kasus(K, a, "create", false, buat("program/baru", { jenis: "bimbel", judul: "Baru", status: "terbit" }), { tulis: true });
    kasus(K, a, "update", false, ubah(`program/${ID.utama}`, { judul: "Diubah klien" }), { tulis: true });
    kasus(K, a, "delete", false, hapus(`program/${ID.utama}`), { tulis: true });
  }
}

// ---------------------------------------------------------------------------------------------
// program/{pid}/pendaftar/{uid}: baca milik sendiri atau admin; admin hanya menulis catatanAdmin

{
  const K = "pendaftar";
  const pemilikSah = (a) => SAH.includes(a) && a !== "admin"; // sandi belum verifikasi ditolak menurut matriks
  for (const a of SEMUA) {
    if (PUNYA_DOKUMEN.includes(a)) {
      kasus(K, a, "get", pemilikSah(a), baca(P(pidMilik(a), `pendaftar/${u(a)}`)), { sasaran: "milik sendiri" });
      kasus(K, a, "list limit 300", pemilikSah(a), daftar(P(pidMilik(a), "pendaftar"), where("uid", "==", u(a)), batas(300)), { sasaran: "where uid == saya" });
      kasus(K, a, "list tanpa limit", pemilikSah(a), daftar(P(pidMilik(a), "pendaftar"), where("uid", "==", u(a))), { sasaran: "where uid == saya" });
    }
    kasus(K, a, "get", admin(a) || a === "peserta", baca(P(ID.utama, "pendaftar/pesertaA")), { sasaran: "milik peserta program ini" });
    kasus(K, a, "get", admin(a) || a === "tentor", baca(P(ID.utama, "pendaftar/tentorApu")), { sasaran: "milik tentor" });
    kasus(K, a, "list limit 300", admin(a) || a === "peserta", daftar(P(ID.utama, "pendaftar"), where("uid", "==", "pesertaA"), batas(300)), { sasaran: "where uid == peserta" });
    kasus(K, a, "list limit 300", admin(a), daftar(P(ID.utama, "pendaftar"), batas(300)), { sasaran: "semua pendaftar" });
    kasus(K, a, "list tanpa limit", admin(a), daftar(P(ID.utama, "pendaftar")), { sasaran: "semua pendaftar" });
    kasus(K, a, "create", false, buat(P(ID.utama, `pendaftar/baru-${uidIsi(a)}`), { uid: uidIsi(a), status: "diterima", peran: "peserta", kelas: "A" }), { tulis: true });
    kasus(K, a, "update", admin(a), ubah(P(ID.utama, "pendaftar/pesertaA"), { catatanAdmin: "Catatan untuk pendaftar.", diperbarui: stempel() }), { tulis: true, sasaran: "catatanAdmin" });
    kasus(K, a, "update", false, ubah(P(ID.utama, "pendaftar/pesertaA"), { status: "diterima", kelas: "B", diperbarui: stempel() }), { tulis: true, sasaran: "status dan kelas" });
    kasus(K, a, "delete", false, hapus(P(ID.utama, "pendaftar/pesertaA")), { tulis: true });
  }
}

// ---------------------------------------------------------------------------------------------
// program/{pid}/catatanInternal/{uid}: hanya admin (baca dan tulis)

{
  const K = "catatanInternal";
  for (const a of SEMUA) {
    const ya = admin(a);
    kasus(K, a, "get", ya, baca(P(ID.utama, "catatanInternal/pesertaA")));
    kasus(K, a, "list limit 300", ya, daftar(P(ID.utama, "catatanInternal"), batas(300)));
    kasus(K, a, "list tanpa limit", ya, daftar(P(ID.utama, "catatanInternal")));
    kasus(K, a, "create", ya, buat(P(ID.utama, "catatanInternal/menunggu1"), { uid: "menunggu1", teks: "Catatan seleksi.", diperbarui: stempel() }), { tulis: true });
    kasus(K, a, "update", ya, ubah(P(ID.utama, "catatanInternal/pesertaA"), { teks: "Catatan diubah.", diperbarui: stempel() }), { tulis: true });
    kasus(K, a, "delete", ya, hapus(P(ID.utama, "catatanInternal/pesertaA")), { tulis: true });
  }
}

// ---------------------------------------------------------------------------------------------
// slot: baca akun sah, tulis false untuk semua

{
  const K = "slot";
  for (const a of SEMUA) {
    kasus(K, a, "get", SAH.includes(a), baca(P(ID.utama, "slot/A_pu")));
    kasus(K, a, "list limit 300", SAH.includes(a), daftar(P(ID.utama, "slot"), batas(300)));
    kasus(K, a, "list tanpa limit", SAH.includes(a), daftar(P(ID.utama, "slot")));
    kasus(K, a, "create", false, buat(P(ID.utama, "slot/C_pu"), { kelas: "C", mapel: "pu", tentor: [], tentorUid: [], fasilitator: [], fasilitatorUid: [], diperbarui: stempel() }), { tulis: true });
    kasus(K, a, "update", false, ubah(P(ID.utama, "slot/A_pu"), { tentorUid: [uidIsi(a)], diperbarui: stempel() }), { tulis: true, sasaran: "memasukkan diri ke slot" });
    kasus(K, a, "delete", false, hapus(P(ID.utama, "slot/A_pu")), { tulis: true });
  }
}

// ---------------------------------------------------------------------------------------------
// pertemuan: baca akun sah; create/delete false; update admin dan fasilitator slot (kolom terbatas)

const isiPertemuan = (a) => ({ catatan: "Catatan pertemuan.", linkRekaman: "https://youtu.be/abc123", diperbarui: stempel(), diperbaruiOleh: uidIsi(a) });
{
  const K = "pertemuan";
  for (const a of SEMUA) {
    kasus(K, a, "get", SAH.includes(a), baca(P(ID.utama, "pertemuan/A_pu_1")));
    kasus(K, a, "list limit 300", SAH.includes(a), daftar(P(ID.utama, "pertemuan"), batas(300)));
    kasus(K, a, "list tanpa limit", SAH.includes(a), daftar(P(ID.utama, "pertemuan")));
    kasus(K, a, "create", false, (db) => setDoc(doc(db, P(ID.utama, "pertemuan/A_pu_3")), { kelas: "A", mapel: "pu", fase: 3, judul: "Baru", mulai: null, selesai: null, linkRekaman: "", catatan: "", absenDibuka: false, absenSampai: null, bukaKe: 0 }), { tulis: true });
    kasus(K, a, "delete", false, hapus(P(ID.utama, "pertemuan/A_pu_2")), { tulis: true });
    for (const pertemuanId of ["A_pu_1", "A_pk_1", "A_pk_2", "B_pk_1"]) {
      kasus(K, a, "update", admin(a) || fasilitatorSlot(u(a), pertemuanId), (db) => updateDoc(doc(db, P(ID.utama, `pertemuan/${pertemuanId}`)), isiPertemuan(a)), {
        tulis: true,
        sasaran: `catatan/linkRekaman ${pertemuanId}`,
      });
    }
  }
}

// ---------------------------------------------------------------------------------------------
// meet/{pertemuanId}: baca admin atau anggota diterima; tulis admin atau fasilitator slot sendiri

const isiMeet = (a) => ({ tautan: "https://meet.google.com/xyz-abcd-efg", diperbarui: stempel(), diperbaruiOleh: uidIsi(a) });
{
  const K = "meet";
  const bolehBaca = (a) => admin(a) || ANGGOTA.includes(a);
  for (const a of SEMUA) {
    kasus(K, a, "get", bolehBaca(a), baca(P(ID.utama, "meet/A_pu_1")), { sasaran: "A_pu_1" });
    kasus(K, a, "get", bolehBaca(a), baca(P(ID.utama, "meet/A_pk_1")), { sasaran: "A_pk_1" });
    kasus(K, a, "list limit 100", bolehBaca(a), daftar(P(ID.utama, "meet"), batas(100)));
    // Anggota wajib limit <= 100; admin dibebaskan dari batas limit (7.7).
    kasus(K, a, "list limit 300", admin(a), daftar(P(ID.utama, "meet"), batas(300)), { sasaran: "melebihi batas 100" });
    kasus(K, a, "list tanpa limit", admin(a), daftar(P(ID.utama, "meet")));
    for (const pertemuanId of ["A_pu_1", "A_pk_1"]) {
      const bolehTulis = admin(a) || fasilitatorSlot(u(a), pertemuanId);
      kasus(K, a, "update", bolehTulis, (db) => updateDoc(doc(db, P(ID.utama, `meet/${pertemuanId}`)), isiMeet(a)), { tulis: true, sasaran: pertemuanId });
    }
    for (const pertemuanId of ["A_pu_2", "A_pk_2"]) {
      const bolehTulis = admin(a) || fasilitatorSlot(u(a), pertemuanId);
      kasus(K, a, "create", bolehTulis, (db) => setDoc(doc(db, P(ID.utama, `meet/${pertemuanId}`)), isiMeet(a)), { tulis: true, sasaran: pertemuanId });
    }
    // A-44: hapus mengikuti hak tulis (admin, atau fasilitator slot ini saat program berjalan).
    kasus(K, a, "delete", admin(a) || fasilitatorSlot(u(a), "A_pk_1"), hapus(P(ID.utama, "meet/A_pk_1")), { tulis: true });
  }
}

// ---------------------------------------------------------------------------------------------
// materi/{pertemuanId}_{n}: baca akun sah (where pertemuanId, limit <= 100); tulis admin atau tentor slot

{
  const K = "materi";
  const kendala = [where("pertemuanId", "==", "A_pu_1")];
  for (const a of SEMUA) {
    kasus(K, a, "get", SAH.includes(a), baca(P(ID.utama, "materi/A_pu_1_1")));
    kasus(K, a, "list limit 100", SAH.includes(a), daftar(P(ID.utama, "materi"), ...kendala, batas(100)), { sasaran: "where pertemuanId" });
    // A-43: list wajib limit <= 100 dan where pertemuanId == untuk SEMUA akun, admin juga.
    kasus(K, a, "list limit 300", false, daftar(P(ID.utama, "materi"), ...kendala, batas(300)), { sasaran: "melebihi batas 100" });
    kasus(K, a, "list tanpa limit", false, daftar(P(ID.utama, "materi"), ...kendala));
    kasus(K, a, "list limit 100", false, daftar(P(ID.utama, "materi"), batas(100)), { sasaran: "tanpa where pertemuanId" });
    kasus(K, a, "create", admin(a) || tentorSlot(u(a), "A_pu_1"), (db) => setDoc(doc(db, P(ID.utama, "materi/A_pu_1_3")), materiTautan({ pertemuanId: "A_pu_1", uid: uidIsi(a) })), { tulis: true, sasaran: "A_pu_1_3" });
    kasus(K, a, "create", admin(a) || tentorSlot(u(a), "A_pk_1"), (db) => setDoc(doc(db, P(ID.utama, "materi/A_pk_1_1")), materiTautan({ pertemuanId: "A_pk_1", uid: uidIsi(a) })), { tulis: true, sasaran: "A_pk_1_1 (slot tanpa tentor)" });
    // Ubah dan hapus: penulis DAN tentor slot; admin bebas.
    kasus(K, a, "update", admin(a) || a === "tentor", ubah(P(ID.utama, "materi/A_pu_1_1"), { judul: "Judul diperbarui", diperbarui: stempel() }), { tulis: true, sasaran: "milik tentorApu (masih tentor slot)" });
    kasus(K, a, "update", admin(a), ubah(P(ID.utama, "materi/A_pu_1_2"), { judul: "Judul diperbarui", diperbarui: stempel() }), { tulis: true, sasaran: "milik tentorBpu (bukan tentor slot A_pu lagi)" });
    kasus(K, a, "delete", admin(a) || a === "tentor", hapus(P(ID.utama, "materi/A_pu_1_1")), { tulis: true, sasaran: "milik tentorApu (masih tentor slot)" });
    kasus(K, a, "delete", admin(a), hapus(P(ID.utama, "materi/A_pu_1_2")), { tulis: true, sasaran: "milik tentorBpu (bukan tentor slot A_pu lagi)" });
  }
}

// ---------------------------------------------------------------------------------------------
// absen dan skor: get akun sah; list akun sah dengan limit <= 300; tulis false (admin juga)

for (const [K, jalurDok, jalurKoleksi, jalurBaru] of [
  ["absen", P(ID.utama, "absen/A_pu_1_pesertaA"), P(ID.utama, "absen"), P(ID.utama, "absen/A_pu_2_pesertaA")],
  ["skor", P(ID.utama, "skor/pesertaA"), P(ID.utama, "skor"), P(ID.utama, "skor/menunggu1")],
]) {
  bacaDanDaftar({ koleksi: K, jalurKoleksi, jalurDok, bolehBaca: (a) => SAH.includes(a) });
  tulisDitolak({
    koleksi: K,
    jalurBaru,
    dataBaru: (a) => ({ uid: uidIsi(a), poin: 999, programId: ID.utama }),
    jalurAda: jalurDok,
    dataUbah: { poin: 999 },
  });
}

// ---------------------------------------------------------------------------------------------
// koreksi: milik sendiri atau admin (limit <= 300); tulis false

{
  const K = "koreksi";
  const pemilikSah = (a) => SAH.includes(a) && a !== "admin";
  for (const a of SEMUA) {
    if (PUNYA_DOKUMEN.includes(a)) {
      kasus(K, a, "get", pemilikSah(a), baca(P(pidMilik(a), `koreksi/k-${u(a)}`)), { sasaran: "milik sendiri" });
      kasus(K, a, "list limit 300", pemilikSah(a), daftar(P(pidMilik(a), "koreksi"), where("uid", "==", u(a)), batas(300)), { sasaran: "where uid == saya" });
      kasus(K, a, "list tanpa limit", false, daftar(P(pidMilik(a), "koreksi"), where("uid", "==", u(a))), { sasaran: "where uid == saya" });
      kasus(K, a, "list limit 301", false, daftar(P(pidMilik(a), "koreksi"), where("uid", "==", u(a)), batas(301)), { sasaran: "where uid == saya, melebihi batas" });
    }
    kasus(K, a, "get", admin(a) || a === "peserta", baca(P(ID.utama, "koreksi/k-pesertaA")), { sasaran: "milik peserta program ini" });
    kasus(K, a, "list limit 300", admin(a) || a === "peserta", daftar(P(ID.utama, "koreksi"), where("uid", "==", "pesertaA"), batas(300)), { sasaran: "where uid == peserta" });
    kasus(K, a, "list limit 300", admin(a), daftar(P(ID.utama, "koreksi"), batas(300)), { sasaran: "semua koreksi" });
    // Admin dibebaskan dari batas limit (7.10).
    kasus(K, a, "list tanpa limit", admin(a), daftar(P(ID.utama, "koreksi")), { sasaran: "semua koreksi" });
    kasus(K, a, "create", false, buat(P(ID.utama, "koreksi/k-baru"), { uid: uidIsi(a), delta: 1000, alasan: "Koreksi sendiri", olehUid: uidIsi(a), waktu: stempel() }), { tulis: true });
    kasus(K, a, "update", false, ubah(P(ID.utama, "koreksi/k-pesertaA"), { delta: 1000 }), { tulis: true });
    kasus(K, a, "delete", false, hapus(P(ID.utama, "koreksi/k-pesertaA")), { tulis: true });
  }
}

// ---------------------------------------------------------------------------------------------
// hadiah: sama dengan koreksi (milik sendiri atau admin, limit <= 300); kampanye: hanya admin. Tulis false keduanya.

{
  const K = "hadiah";
  const pemilikSah = (a) => SAH.includes(a) && a !== "admin";
  for (const a of SEMUA) {
    if (PUNYA_DOKUMEN.includes(a)) {
      kasus(K, a, "get", pemilikSah(a), baca(P(pidMilik(a), `hadiah/kam-1_${u(a)}`)), { sasaran: "milik sendiri" });
      kasus(K, a, "list limit 300", pemilikSah(a), daftar(P(pidMilik(a), "hadiah"), where("uid", "==", u(a)), batas(300)), { sasaran: "where uid == saya" });
      kasus(K, a, "list tanpa limit", false, daftar(P(pidMilik(a), "hadiah"), where("uid", "==", u(a))), { sasaran: "where uid == saya" });
      kasus(K, a, "list limit 301", false, daftar(P(pidMilik(a), "hadiah"), where("uid", "==", u(a)), batas(301)), { sasaran: "where uid == saya, melebihi batas" });
    }
    kasus(K, a, "get", admin(a) || a === "peserta", baca(P(ID.utama, "hadiah/kam-1_pesertaA")), { sasaran: "milik peserta program ini" });
    kasus(K, a, "list limit 300", admin(a) || a === "peserta", daftar(P(ID.utama, "hadiah"), where("uid", "==", "pesertaA"), batas(300)), { sasaran: "where uid == peserta" });
    kasus(K, a, "list limit 300", admin(a), daftar(P(ID.utama, "hadiah"), where("kampanyeId", "==", "kam-1"), batas(300)), { sasaran: "semua hadiah satu kampanye" });
    kasus(K, a, "list tanpa limit", admin(a), daftar(P(ID.utama, "hadiah")), { sasaran: "semua hadiah" });
    kasus(K, a, "create", false, buat(P(ID.utama, `hadiah/kam-1_${uidIsi(a)}-baru`), { uid: uidIsi(a), kampanyeId: "kam-1", judul: "Juara Tryout", catatan: "", poin: 1000, olehUid: uidIsi(a), waktu: stempel(), diperbarui: stempel() }), { tulis: true });
    kasus(K, a, "update", false, ubah(P(ID.utama, "hadiah/kam-1_pesertaA"), { poin: 1000 }), { tulis: true });
    kasus(K, a, "delete", false, hapus(P(ID.utama, "hadiah/kam-1_pesertaA")), { tulis: true });
  }
}

{
  const K = "kampanye";
  for (const a of SEMUA) {
    kasus(K, a, "get", admin(a), baca(P(ID.utama, "kampanye/kam-1")), { sasaran: "kampanye program ini" });
    kasus(K, a, "list limit 100", admin(a), daftar(P(ID.utama, "kampanye"), batas(100)), { sasaran: "semua kampanye" });
    kasus(K, a, "create", false, buat(P(ID.utama, "kampanye/kam-baru"), { judul: "Kampanye sendiri", keterangan: "", status: "aktif", sumber: null, jumlahPenerima: 0, totalPoin: 0, dibuat: stempel(), dibuatOlehUid: uidIsi(a), diperbarui: stempel(), diperbaruiOlehUid: uidIsi(a) }), { tulis: true });
    kasus(K, a, "update", false, ubah(P(ID.utama, "kampanye/kam-1"), { status: "dibatalkan" }), { tulis: true });
    kasus(K, a, "delete", false, hapus(P(ID.utama, "kampanye/kam-1")), { tulis: true });
  }
}

// ---------------------------------------------------------------------------------------------
// abstrak: pemilik, admin, atau staf slot; tulis false

{
  const K = "abstrak";
  for (const a of SEMUA) {
    for (const pertemuanId of ["A_pu_1", "A_pk_1"]) {
      kasus(K, a, "get", admin(a) || a === "peserta" || stafSlot(u(a), pertemuanId), baca(P(ID.utama, `abstrak/${pertemuanId}_pesertaA`)), { sasaran: pertemuanId });
      kasus(K, a, "list limit 300", admin(a) || stafSlot(u(a), pertemuanId), daftar(P(ID.utama, "abstrak"), where("pertemuanId", "==", pertemuanId), batas(300)), { sasaran: `where pertemuanId == ${pertemuanId}` });
    }
    kasus(K, a, "list limit 300", admin(a) || a === "peserta", daftar(P(ID.utama, "abstrak"), where("uid", "==", "pesertaA"), batas(300)), { sasaran: "where uid == peserta" });
    kasus(K, a, "list limit 300", admin(a), daftar(P(ID.utama, "abstrak"), batas(300)), { sasaran: "semua abstrak" });
    // Admin dibebaskan dari batas limit (7.11); pemilik dan staf slot wajib limit <= 300.
    kasus(K, a, "list tanpa limit", admin(a), daftar(P(ID.utama, "abstrak"), where("uid", "==", "pesertaA")), { sasaran: "where uid == peserta" });
    kasus(K, a, "list limit 301", admin(a), daftar(P(ID.utama, "abstrak"), where("uid", "==", "pesertaA"), batas(301)), { sasaran: "where uid == peserta, melebihi batas" });
    kasus(K, a, "create", false, buat(P(ID.utama, "abstrak/A_pu_2_pesertaA"), { uid: "pesertaA", pertemuanId: "A_pu_2", teks: "x".repeat(120), tautan: "", status: "diterima", poin: 5 }), { tulis: true });
    kasus(K, a, "update", false, ubah(P(ID.utama, "abstrak/A_pu_1_pesertaA"), { status: "diterima", poin: 5 }), { tulis: true });
    kasus(K, a, "delete", false, hapus(P(ID.utama, "abstrak/A_pu_1_pesertaA")), { tulis: true });
  }
}

// ---------------------------------------------------------------------------------------------
// rahasia dan coba: tidak terbaca atau tertulis siapa pun, termasuk admin. `rahasia seminar` = `program/{pid}/rahasia/kunci`
// (MATRIKS_AKSES "program/{pid}/rahasia"): tidak ada rule yang cocok, jadi jatuh ke tolak-semua.

for (const [K, jalurKoleksi, jalurDok, jalurBaru] of [
  ["rahasia", P(ID.utama, "pertemuan/A_pu_1/rahasia"), P(ID.utama, "pertemuan/A_pu_1/rahasia/kunci"), P(ID.utama, "pertemuan/A_pu_1/rahasia/baru")],
  ["coba", P(ID.utama, "pertemuan/A_pu_1/coba"), P(ID.utama, "pertemuan/A_pu_1/coba/pesertaA"), P(ID.utama, "pertemuan/A_pu_1/coba/menunggu1")],
  ["rahasia seminar", P(ID.utama, "rahasia"), P(ID.utama, "rahasia/kunci"), P(ID.utama, "rahasia/baru")],
]) {
  for (const a of SEMUA) {
    kasus(K, a, "get", false, baca(jalurDok));
    kasus(K, a, "list limit 300", false, daftar(jalurKoleksi, batas(300)));
    kasus(K, a, "list tanpa limit", false, daftar(jalurKoleksi));
    kasus(K, a, "create", false, buat(jalurBaru, { uid: uidIsi(a), gagalBeruntun: 0, totalTebakan: 0, jumlahKunci: 0 }), { tulis: true });
    kasus(K, a, "update", false, ubah(jalurDok, { totalTebakan: 0, gagalBeruntun: 0, jumlahKunci: 0 }), { tulis: true });
    kasus(K, a, "delete", false, hapus(jalurDok), { tulis: true });
  }
}

// ---------------------------------------------------------------------------------------------
// bank_soal: tentor menulis soal miliknya; admin penuh; baca penulis atau admin

{
  const K = "bank_soal";
  const penulis = (a) => a === "tentor" || a === "tentorLain";
  const miliknya = (a, uid) => admin(a) || u(a) === uid;
  for (const a of SEMUA) {
    kasus(K, a, "get", miliknya(a, "tentorApu"), baca("bank_soal/b-tentorApu-draf"), { sasaran: "milik tentorApu" });
    kasus(K, a, "get", miliknya(a, "tentorBpu"), baca("bank_soal/b-tentorBpu-draf"), { sasaran: "milik tentorBpu" });
    kasus(K, a, "list limit 300", miliknya(a, "tentorApu"), daftar("bank_soal", where("penulisUid", "==", "tentorApu"), batas(300)), { sasaran: "where penulisUid == tentorApu" });
    kasus(K, a, "list tanpa limit", miliknya(a, "tentorApu"), daftar("bank_soal", where("penulisUid", "==", "tentorApu")), { sasaran: "where penulisUid == tentorApu" });
    kasus(K, a, "list limit 300", admin(a), daftar("bank_soal", batas(300)), { sasaran: "semua soal" });
    kasus(K, a, "list tanpa limit", admin(a), daftar("bank_soal"), { sasaran: "semua soal" });
    kasus(K, a, "create", admin(a) || penulis(a), (db) => setDoc(doc(db, `bank_soal/baru-${uidIsi(a)}`), soalBaru({ uid: uidIsi(a) })), { tulis: true, sasaran: "status draf, mapel pu, program ini" });
    kasus(K, a, "create", admin(a) || penulis(a), (db) => setDoc(doc(db, `bank_soal/baru2-${uidIsi(a)}`), soalBaru({ uid: uidIsi(a), status: "diajukan" })), { tulis: true, sasaran: "status diajukan" });
    kasus(K, a, "update", miliknya(a, "tentorApu"), ubah("bank_soal/b-tentorApu-draf", { teks: "Teks soal direvisi.", diperbarui: stempel() }), { tulis: true, sasaran: "draf milik tentorApu" });
    kasus(K, a, "update", miliknya(a, "tentorApu"), ubah("bank_soal/b-tentorApu-revisi", { teks: "Teks soal direvisi.", status: "diajukan", diperbarui: stempel() }), { tulis: true, sasaran: "perlu_revisi -> diajukan milik tentorApu" });
    kasus(K, a, "update", admin(a), ubah("bank_soal/b-tentorApu-diajukan", { teks: "Diubah setelah diajukan.", diperbarui: stempel() }), { tulis: true, sasaran: "sudah diajukan (terkunci untuk penulis)" });
    kasus(K, a, "update", admin(a), ubah("bank_soal/b-tentorApu-disetujui", { teks: "Diubah setelah disetujui.", diperbarui: stempel() }), { tulis: true, sasaran: "sudah disetujui (terkunci untuk penulis)" });
    kasus(K, a, "update", admin(a), ubah("bank_soal/b-tentorApu-draf", { status: "disetujui", diperbarui: stempel() }), { tulis: true, sasaran: "set status disetujui" });
    kasus(K, a, "delete", miliknya(a, "tentorApu"), hapus("bank_soal/b-tentorApu-draf"), { tulis: true, sasaran: "draf milik tentorApu" });
    kasus(K, a, "delete", miliknya(a, "tentorApu"), hapus("bank_soal/b-tentorApu-revisi"), { tulis: true, sasaran: "perlu_revisi milik tentorApu" });
    kasus(K, a, "delete", admin(a), hapus("bank_soal/b-tentorApu-diajukan"), { tulis: true, sasaran: "diajukan" });
    kasus(K, a, "delete", admin(a), hapus("bank_soal/b-tentorApu-disetujui"), { tulis: true, sasaran: "disetujui" });
  }
}

// ---------------------------------------------------------------------------------------------
// alumni/{id} (Konsultasi Jurusan, A-117; MATRIKS_AKSES "alumni/{id}"): tamu, sandi belum verifikasi, sah bukan anggota,
// dan menunggu X; peserta, tentor, fasilitator "semua" dengan list limit <= 300 bila program keanggotaannya mencentang
// `konsultasi`; admin "semua" tanpa batas limit dan menulis langsung. Peserta program lain diterima di program yang
// menutup Konsultasi Jurusan (konsultasi: false), jadi ditolak seperti akun bukan anggota.

{
  const K = "alumni";
  const bolehBaca = (a) => admin(a) || ANGGOTA.includes(a);
  bacaDanDaftar({ koleksi: K, jalurKoleksi: "alumni", jalurDok: `alumni/${ALUMNI.berfoto}`, bolehBaca });
  for (const a of SEMUA) {
    const idBaru = `baru-${uidIsi(a)}`;
    kasus(K, a, "get", bolehBaca(a), baca(`alumni/${ALUMNI.tanpaFoto}`), { sasaran: "tanpa foto" });
    // Data sah dengan stempel milik aktor sendiri: hanya peran admin yang membedakan hasilnya.
    kasus(K, a, "create", admin(a), buat(`alumni/${idBaru}`, alumniBaru({ id: idBaru, uid: uidIsi(a) })), { tulis: true, sasaran: "dengan foto" });
    kasus(K, a, "create", admin(a), buat(`alumni/${idBaru}`, alumniBaru({ id: idBaru, uid: uidIsi(a), foto: false })), { tulis: true, sasaran: "tanpa foto" });
    kasus(K, a, "update", admin(a), ubah(`alumni/${ALUMNI.berfoto}`, { jurusan: "Teknik Geologi", diperbarui: stempel(), diperbaruiOleh: uidIsi(a) }), { tulis: true });
    kasus(K, a, "delete", admin(a), hapus(`alumni/${ALUMNI.tanpaFoto}`), { tulis: true });
  }
}

// ---------------------------------------------------------------------------------------------
// Kabar (A-130; MATRIKS_AKSES "program/{pid}/kabar/{id}", "kabar/{id}", "program/{pid}/jawaban/{id}", "bacaanKabar/{uid}").
// Kabar program: pendaftar diterima program itu (peserta, tentor, fasilitator; bukan menunggu, ditolak, atau sandi belum
// verifikasi) membaca yang terbit dengan list `status == 'terbit'` dan limit <= 100; admin semua. Kabar umum: semua akun sah.
// Tulis keduanya false, admin juga (lewat kelolaKabar).

const kabarKlien = (ubahan = {}) => ({
  judul: "Kabar dari klien",
  isi: "",
  jenis: "info",
  popup: true,
  mulai: Timestamp.fromMillis(Date.now()),
  sampai: null,
  status: "terbit",
  sasaran: { peran: [], kelas: [] },
  formulir: null,
  sumber: "admin",
  rujukan: null,
  jumlahJawaban: 0,
  dibuat: stempel(),
  diperbarui: stempel(),
  terbitPada: stempel(),
  ...ubahan,
});
const terbit = () => [where("status", "==", "terbit"), orderBy("mulai", "desc")];

{
  const K = "kabar program";
  const bolehBaca = (a) => admin(a) || ANGGOTA.includes(a);
  for (const a of SEMUA) {
    kasus(K, a, "get", bolehBaca(a), baca(P(ID.utama, "kabar/k-terbit")), { sasaran: "terbit" });
    kasus(K, a, "get", admin(a), baca(P(ID.utama, "kabar/k-draf")), { sasaran: "draf" });
    kasus(K, a, "get", admin(a), baca(P(ID.utama, "kabar/k-ditarik")), { sasaran: "ditarik" });
    kasus(K, a, "list limit 100", bolehBaca(a), daftar(P(ID.utama, "kabar"), ...terbit(), batas(100)), { sasaran: "status == terbit (kueri kabarProgram)" });
    kasus(K, a, "list limit 100", admin(a), daftar(P(ID.utama, "kabar"), orderBy("mulai", "desc"), batas(100)), { sasaran: "tanpa saringan status (kueri kabarProgramAdmin)" });
    kasus(K, a, "list tanpa limit", admin(a), daftar(P(ID.utama, "kabar"), ...terbit()), { sasaran: "status == terbit" });
    kasus(K, a, "list limit 101", admin(a), daftar(P(ID.utama, "kabar"), ...terbit(), batas(101)), { sasaran: "status == terbit" });
    kasus(K, a, "create", false, buat(P(ID.utama, `kabar/baru-${uidIsi(a)}`), kabarKlien()), { tulis: true });
    kasus(K, a, "update", false, ubah(P(ID.utama, "kabar/k-terbit"), { judul: "Diubah klien", diperbarui: stempel() }), { tulis: true });
    kasus(K, a, "delete", false, hapus(P(ID.utama, "kabar/k-draf")), { tulis: true });
  }
  // Pendaftar diterima program lain hanya membaca kabar programnya sendiri.
  kasus(K, "pesertaLain", "get", true, baca(P(ID.lain, "kabar/k-terbit")), { sasaran: "program sendiri" });
  kasus(K, "pesertaLain", "list limit 100", true, daftar(P(ID.lain, "kabar"), ...terbit(), batas(100)), { sasaran: "program sendiri" });
  kasus(K, "peserta", "get", false, baca(P(ID.lain, "kabar/k-terbit")), { sasaran: "program lain" });
}

{
  const K = "kabar umum";
  const bolehBaca = (a) => SAH.includes(a);
  for (const a of SEMUA) {
    kasus(K, a, "get", bolehBaca(a), baca("kabar/u-terbit"), { sasaran: "terbit" });
    kasus(K, a, "get", admin(a), baca("kabar/u-draf"), { sasaran: "draf" });
    kasus(K, a, "get", admin(a), baca("kabar/u-ditarik"), { sasaran: "ditarik" });
    kasus(K, a, "list limit 100", bolehBaca(a), daftar("kabar", ...terbit(), batas(100)), { sasaran: "status == terbit (kueri kabarUmum)" });
    kasus(K, a, "list limit 100", admin(a), daftar("kabar", orderBy("mulai", "desc"), batas(100)), { sasaran: "tanpa saringan status (kueri kabarAdmin)" });
    kasus(K, a, "list tanpa limit", admin(a), daftar("kabar", ...terbit()), { sasaran: "status == terbit" });
    kasus(K, a, "list limit 101", admin(a), daftar("kabar", ...terbit(), batas(101)), { sasaran: "status == terbit" });
    kasus(K, a, "create", false, buat(`kabar/baru-${uidIsi(a)}`, kabarKlien()), { tulis: true });
    kasus(K, a, "update", false, ubah("kabar/u-terbit", { judul: "Diubah klien", diperbarui: stempel() }), { tulis: true });
    kasus(K, a, "delete", false, hapus("kabar/u-draf"), { tulis: true });
  }
}

// jawaban: sama dengan hadiah (milik sendiri atau admin, limit <= 300); tulis false (lewat kelolaKabar.jawab).
{
  const K = "jawaban";
  const pemilikSah = (a) => SAH.includes(a) && a !== "admin";
  for (const a of SEMUA) {
    if (PUNYA_DOKUMEN.includes(a)) {
      kasus(K, a, "get", pemilikSah(a), baca(P(pidMilik(a), `jawaban/k-terbit_${u(a)}`)), { sasaran: "milik sendiri" });
      kasus(K, a, "list limit 300", pemilikSah(a), daftar(P(pidMilik(a), "jawaban"), where("uid", "==", u(a)), batas(300)), { sasaran: "where uid == saya" });
      kasus(K, a, "list limit 100", pemilikSah(a), daftar(P(pidMilik(a), "jawaban"), where("uid", "==", u(a)), batas(100)), { sasaran: "kueri jawabanSaya" });
      kasus(K, a, "list tanpa limit", false, daftar(P(pidMilik(a), "jawaban"), where("uid", "==", u(a))), { sasaran: "where uid == saya" });
      kasus(K, a, "list limit 301", false, daftar(P(pidMilik(a), "jawaban"), where("uid", "==", u(a)), batas(301)), { sasaran: "where uid == saya, melebihi batas" });
    }
    kasus(K, a, "get", admin(a) || a === "peserta", baca(P(ID.utama, "jawaban/k-terbit_pesertaA")), { sasaran: "milik peserta program ini" });
    kasus(K, a, "list limit 900", admin(a), daftar(P(ID.utama, "jawaban"), where("kabarId", "==", "k-terbit"), batas(900)), { sasaran: "semua jawaban satu kabar (kueri jawabanKabar)" });
    kasus(K, a, "list tanpa limit", admin(a), daftar(P(ID.utama, "jawaban")), { sasaran: "semua jawaban" });
    kasus(K, a, "create", false, buat(P(ID.utama, `jawaban/k-terbit_${uidIsi(a)}-baru`), { uid: uidIsi(a), kabarId: "k-terbit", isian: {}, dikirim: stempel(), diperbarui: stempel() }), { tulis: true });
    kasus(K, a, "update", false, ubah(P(ID.utama, "jawaban/k-terbit_pesertaA"), { isian: {}, diperbarui: stempel() }), { tulis: true });
    kasus(K, a, "delete", false, hapus(P(ID.utama, "jawaban/k-terbit_pesertaA")), { tulis: true });
  }
}

// bacaanKabar/{uid}: hanya pemilik akun sah (get, create, update dengan kunci tepat); admin pun hanya miliknya sendiri; list
// dan delete ditolak semua.
{
  const K = "bacaanKabar";
  const pemilikSah = (a) => SAH.includes(a);
  for (const a of SEMUA) {
    const sendiri = `bacaanKabar/${uidIsi(a)}`;
    const ada = BACAAN_KABAR_ADA.includes(u(a));
    kasus(K, a, ada ? "update (set)" : "create", pemilikSah(a), buat(sendiri, bacaanBaru()), { tulis: true, sasaran: "milik sendiri" });
    if (ada) {
      kasus(K, a, "get", pemilikSah(a), baca(sendiri), { sasaran: "milik sendiri" });
      kasus(K, a, "update", pemilikSah(a), ubah(sendiri, { terakhirDilihat: Timestamp.fromMillis(Date.now() - 1000), diperbarui: stempel() }), { tulis: true, sasaran: "milik sendiri, sebagian kunci" });
      kasus(K, a, "delete", false, hapus(sendiri), { tulis: true, sasaran: "milik sendiri" });
    }
    kasus(K, a, "get", a === "peserta", baca("bacaanKabar/pesertaA"), { sasaran: "milik pesertaA" });
    kasus(K, a, "update", a === "peserta", ubah("bacaanKabar/pesertaA", { dikonfirmasi: [], diperbarui: stempel() }), { tulis: true, sasaran: "milik pesertaA" });
    kasus(K, a, "delete", false, hapus("bacaanKabar/pesertaA"), { tulis: true, sasaran: "milik pesertaA" });
    kasus(K, a, "list limit 10", false, daftar("bacaanKabar", batas(10)));
    kasus(K, a, "list limit 10", false, daftar("bacaanKabar", where("terakhirDilihat", ">", Timestamp.fromMillis(0)), batas(10)), { sasaran: "dengan saringan" });
  }
}

{
  // Serangan bentuk bacaanKabar (A-130): kunci tepat, ukuran larik, jam, dan profil harus ada.
  const P_ = "peserta";
  const tulisSendiri = (data) => buat("bacaanKabar/pesertaA", data);
  serangan("bacaanKabar: bentuk sah", P_, true, tulisSendiri(bacaanBaru()));
  serangan("bacaanKabar: dikonfirmasi kosong sah", P_, true, tulisSendiri(bacaanBaru({ dikonfirmasi: [] })));
  serangan("bacaanKabar: tepat 200 butir sah", P_, true, tulisSendiri(bacaanBaru({ dikonfirmasi: Array.from({ length: 200 }, (_, i) => `_/k${i}`) })));
  serangan("bacaanKabar: 201 butir ditolak", P_, false, tulisSendiri(bacaanBaru({ dikonfirmasi: Array.from({ length: 201 }, (_, i) => `_/k${i}`) })));
  serangan("bacaanKabar: kunci tambahan ditolak", P_, false, tulisSendiri(bacaanBaru({ uid: "pesertaA" })));
  {
    const { dikonfirmasi: _buang, ...tanpa } = bacaanBaru();
    serangan("bacaanKabar: kunci dikonfirmasi hilang ditolak", P_, false, tulisSendiri(tanpa));
  }
  {
    const { diperbarui: _buang, ...tanpa } = bacaanBaru();
    serangan("bacaanKabar: kunci diperbarui hilang ditolak", P_, false, tulisSendiri(tanpa));
  }
  serangan("bacaanKabar: terakhirDilihat di masa depan ditolak", P_, false, tulisSendiri(bacaanBaru({ terakhirDilihat: Timestamp.fromMillis(Date.now() + 3_600_000) })));
  serangan("bacaanKabar: terakhirDilihat bukan waktu ditolak", P_, false, tulisSendiri(bacaanBaru({ terakhirDilihat: "2027-01-01" })));
  serangan("bacaanKabar: diperbarui bukan waktu server ditolak", P_, false, tulisSendiri(bacaanBaru({ diperbarui: Timestamp.fromMillis(Date.now() - 1000) })));
  serangan("bacaanKabar: dikonfirmasi bukan larik ditolak", P_, false, tulisSendiri(bacaanBaru({ dikonfirmasi: { a: true } })));
  serangan("bacaanKabar: ubah sebagian dengan larik 201 ditolak", P_, false, ubah("bacaanKabar/pesertaA", { dikonfirmasi: Array.from({ length: 201 }, (_, i) => `_/k${i}`), diperbarui: stempel() }));
  serangan("bacaanKabar: akun sah tanpa profil tidak bisa menulis", (e) => sebagai(e, "tanpaProfil"), false, buat("bacaanKabar/tanpaProfil", bacaanBaru()));
  serangan("bacaanKabar: menulis milik akun lain ditolak", P_, false, buat("bacaanKabar/sah1", bacaanBaru()));
  serangan("bacaanKabar: admin menulis milik akun lain ditolak", "admin", false, buat("bacaanKabar/pesertaA", bacaanBaru()));
}

// ---------------------------------------------------------------------------------------------
// ujian/*/soal dan stimulus: hanya admin (tidak berubah)

for (const [K, jalurKoleksi, jalurDok, jalurBaru, dataBaru] of [
  ["ujian/soal", "ujian/u1/soal", "ujian/u1/soal/s1", "ujian/u1/soal/s2", { subtesId: "pu", urutan: 2, tipe: "pg", teks: "Soal baru", opsi: [{ id: "A", teks: "Satu" }], kunci: "A" }],
  ["ujian/stimulus", "ujian/u1/stimulus", "ujian/u1/stimulus/st1", "ujian/u1/stimulus/st2", { subtesId: "pu", judul: "Bacaan baru", teks: "Teks bacaan baru" }],
]) {
  for (const a of SEMUA) {
    const ya = admin(a);
    kasus(K, a, "get", ya, baca(jalurDok));
    kasus(K, a, "list limit 300", ya, daftar(jalurKoleksi, batas(300)));
    kasus(K, a, "list tanpa limit", ya, daftar(jalurKoleksi));
    kasus(K, a, "create", ya, buat(jalurBaru, dataBaru), { tulis: true });
    kasus(K, a, "update", ya, ubah(jalurDok, { teks: "Diubah" }), { tulis: true });
    kasus(K, a, "delete", ya, hapus(jalurDok), { tulis: true });
  }
}

// ujian/*/olahan (A-189): pratinjau skor yang belum terbit. Admin membaca; tidak ada klien yang menulis.
for (const a of SEMUA) {
  kasus("ujian/olahan", a, "get", admin(a), baca("ujian/u1/olahan/skor"));
  kasus("ujian/olahan", a, "list limit 300", admin(a), daftar("ujian/u1/olahan", batas(300)));
  kasus("ujian/olahan", a, "create", false, buat("ujian/u1/olahan/lain", { versi: "x" }), { tulis: true });
  kasus("ujian/olahan", a, "update", false, ubah("ujian/u1/olahan/skor", { keadaan: "terbit" }), { tulis: true });
  kasus("ujian/olahan", a, "delete", false, hapus("ujian/u1/olahan/skor"), { tulis: true });
}

// ---------------------------------------------------------------------------------------------
// Serangan: pertemuan (kolom terlarang, jam klien, batas fasilitator, program berakhir)

{
  const dasar = (a) => ({ diperbarui: stempel(), diperbaruiOleh: uidIsi(a) });
  const pt = (id, pid = ID.utama) => P(pid, `pertemuan/${id}`);
  const terlarang = {
    mulai: Timestamp.fromMillis(Date.now() + 5 * 86_400_000),
    selesai: Timestamp.fromMillis(Date.now() + 6 * 86_400_000),
    absenDibuka: true,
    absenSampai: Timestamp.fromMillis(Date.now() + 86_400_000),
    bukaKe: 99,
    kelas: "B",
    mapel: "pu",
    fase: 2,
  };
  for (const a of ["admin", "fasilitator"]) {
    for (const [kolom, nilai] of Object.entries(terlarang)) {
      serangan(`pertemuan: kolom ${kolom} tidak bisa diubah klien`, a, false, (db) => updateDoc(doc(db, pt("A_pk_1")), { catatan: "Catatan.", ...dasar(a), [kolom]: nilai }));
    }
    serangan("pertemuan: diperbarui bukan request.time (waktu klien) ditolak", a, false, (db) => updateDoc(doc(db, pt("A_pk_1")), { catatan: "Catatan.", diperbarui: Timestamp.fromMillis(Date.now() - 86_400_000), diperbaruiOleh: uidIsi(a) }));
    serangan("pertemuan: diperbarui tidak ditulis ditolak", a, false, (db) => updateDoc(doc(db, pt("A_pk_1")), { catatan: "Catatan.", diperbaruiOleh: uidIsi(a) }));
    serangan("pertemuan: catatan memuat tautan Meet ditolak", a, false, (db) => updateDoc(doc(db, pt("A_pk_1")), { catatan: "Gabung di https://meet.google.com/abc-defg-hij ya", ...dasar(a) }));
    serangan("pertemuan: catatan memuat tautan Zoom rapat ditolak", a, false, (db) => updateDoc(doc(db, pt("A_pk_1")), { catatan: "Gabung di https://zoom.us/j/123456789", ...dasar(a) }));
    serangan("pertemuan: catatan memuat zoom.us/wc ditolak", a, false, (db) => updateDoc(doc(db, pt("A_pk_1")), { catatan: "Buka zoom.us/wc/123456789/join", ...dasar(a) }));
    serangan("pertemuan: catatan memuat zoom.us/my ditolak", a, false, (db) => updateDoc(doc(db, pt("A_pk_1")), { catatan: "Ruang pribadi zoom.us/my/contoh", ...dasar(a) }));
    serangan("pertemuan: catatan 1001 karakter ditolak", a, false, (db) => updateDoc(doc(db, pt("A_pk_1")), { catatan: "a".repeat(1001), ...dasar(a) }));
    serangan("pertemuan: catatan 1000 karakter diterima", a, true, (db) => updateDoc(doc(db, pt("A_pk_1")), { catatan: "a".repeat(1000), ...dasar(a) }));
    serangan("pertemuan: linkRekaman host Meet ditolak", a, false, (db) => updateDoc(doc(db, pt("A_pk_1")), { linkRekaman: "https://meet.google.com/abc-defg-hij", ...dasar(a) }));
    serangan("pertemuan: linkRekaman dikosongkan diterima", a, true, (db) => updateDoc(doc(db, pt("A_pk_1")), { linkRekaman: "", ...dasar(a) }));
    serangan("pertemuan: kolom tak dikenal ditolak", a, false, (db) => updateDoc(doc(db, pt("A_pk_1")), { catatan: "x", rahasia: "x", ...dasar(a) }));
  }
  serangan("pertemuan: fasilitator tidak bisa mengubah judul", "fasilitator", false, (db) => updateDoc(doc(db, pt("A_pk_1")), { judul: "Judul palsu", ...dasar("fasilitator") }));
  serangan("pertemuan: admin boleh mengubah judul", "admin", true, (db) => updateDoc(doc(db, pt("A_pk_1")), { judul: "Judul resmi", ...dasar("admin") }));
  serangan("pertemuan: diperbaruiOleh orang lain ditolak untuk fasilitator", "fasilitator", false, (db) => updateDoc(doc(db, pt("A_pk_1")), { catatan: "x", diperbarui: stempel(), diperbaruiOleh: "orang-lain" }));
  serangan("pertemuan: fasilitator slot boleh mengubah fase lain di slot yang sama", "fasilitator", true, (db) => updateDoc(doc(db, pt("A_pk_2")), { catatan: "Fase dua.", ...dasar("fasilitator") }));
  serangan("pertemuan: fasilitator slot lain tidak bisa (kelas B)", "fasilitator", false, (db) => updateDoc(doc(db, pt("B_pk_1")), { catatan: "x", ...dasar("fasilitator") }));
  serangan("pertemuan: tentor tidak bisa mengubah catatan pertemuan slotnya", "tentor", false, (db) => updateDoc(doc(db, pt("A_pu_1")), { catatan: "x", ...dasar("tentor") }));
  for (const [nama, pid] of [["selesai", ID.selesai], ["berakhir terlewat", ID.lewat]]) {
    serangan(`pertemuan: program ${nama} membekukan fasilitator`, "fasilitator", false, (db) => updateDoc(doc(db, pt("A_pk_1", pid)), { catatan: "x", ...dasar("fasilitator") }));
    serangan(`meet: program ${nama} membekukan fasilitator`, "fasilitator", false, (db) => updateDoc(doc(db, P(pid, "meet/A_pk_1")), isiMeet("fasilitator")));
    serangan(`meet: program ${nama} membekukan fasilitator (hapus, A-44)`, "fasilitator", false, (db) => deleteDoc(doc(db, P(pid, "meet/A_pk_1"))));
    serangan(`materi: program ${nama} membekukan tentor (buat)`, "tentor", false, (db) => setDoc(doc(db, P(pid, "materi/A_pu_1_3")), materiTautan({ pertemuanId: "A_pu_1", uid: "tentorApu" })));
    serangan(`materi: program ${nama} membekukan tentor (ubah)`, "tentor", false, (db) => updateDoc(doc(db, P(pid, "materi/A_pu_1_1")), { judul: "Diubah", diperbarui: stempel() }));
    serangan(`materi: program ${nama} membekukan tentor (hapus)`, "tentor", false, (db) => deleteDoc(doc(db, P(pid, "materi/A_pu_1_1"))));
    // Admin tetap mengurus pertemuan program yang sudah berakhir dari halamannya (A-202), misalnya menurunkan satu rekaman.
    serangan(`meet: program ${nama} tetap bisa diurus admin`, "admin", true, (db) => setDoc(doc(db, P(pid, "meet/A_pk_1")), isiMeet("admin")));
    serangan(`meet: program ${nama} tetap bisa diurus admin (hapus)`, "admin", true, (db) => deleteDoc(doc(db, P(pid, "meet/A_pk_1"))));
    serangan(`pertemuan: program ${nama}, admin menurunkan satu rekaman`, "admin", true, (db) => updateDoc(doc(db, pt("A_pk_1", pid)), { linkRekaman: "", ...dasar("admin") }));
    serangan(`materi: program ${nama}, admin mengubah materi tentor`, "admin", true, (db) => updateDoc(doc(db, P(pid, "materi/A_pu_1_1")), { judul: "Diubah admin", diperbarui: stempel() }));
    serangan(`materi: program ${nama}, admin menghapus materi tentor`, "admin", true, (db) => deleteDoc(doc(db, P(pid, "materi/A_pu_1_1"))));
  }
}

// ---------------------------------------------------------------------------------------------
// Serangan: meet

{
  for (const a of ["admin", "fasilitator"]) {
    serangan("meet: pertemuan tidak ada ditolak", a, false, (db) => setDoc(doc(db, P(ID.utama, "meet/A_pk_9")), isiMeet(a)));
    // Portal menulis seluruh dokumennya tanpa membacanya dulu (A-202): bentuk yang sama harus diterima saat tautannya sudah ada.
    serangan("meet: menimpa seluruh dokumen yang sudah ada diterima", a, true, (db) => setDoc(doc(db, P(ID.utama, "meet/A_pk_1")), isiMeet(a)));
    serangan("meet: id tak berpola ditolak", a, false, (db) => setDoc(doc(db, P(ID.utama, "meet/sembarang")), isiMeet(a)));
    serangan("meet: kolom tak dikenal ditolak", a, false, (db) => updateDoc(doc(db, P(ID.utama, "meet/A_pk_1")), { ...isiMeet(a), catatan: "x" }));
    serangan("meet: diperbarui bukan request.time ditolak", a, false, (db) => updateDoc(doc(db, P(ID.utama, "meet/A_pk_1")), { tautan: "https://meet.google.com/abc-defg-hij", diperbarui: Timestamp.fromMillis(1000), diperbaruiOleh: uidIsi(a) }));
  }
  // Anggota membaca tautan Meet hanya selama programnya berjalan (A-222); keanggotaannya sendiri tetap ada sesudah program
  // selesai. sah1 dan tentorBeku diterima di program selesai, anggotaLewat di program terbit yang sudah berakhir.
  const anggotaLewat = (jalankan) => async (db) => {
    await env.withSecurityRulesDisabled((k) =>
      setDoc(doc(k.firestore(), "keanggotaan/anggotaLewat"), { uid: "anggotaLewat", programId: ID.lewat, peran: "peserta", status: "diterima", kelas: "A", mapel: [] }),
    );
    return jalankan(db);
  };
  const usai = [
    ["selesai", ID.selesai, "peserta", (e) => sebagai(e, "sah1"), (l) => l],
    ["selesai", ID.selesai, "tentor", (e) => sebagai(e, "tentorBeku"), (l) => l],
    ["berakhir terlewat", ID.lewat, "peserta", (e) => sebagai(e, "anggotaLewat"), anggotaLewat],
  ];
  for (const [nama, pid, peran, aktor, siapkan] of usai) {
    serangan(`meet: ${peran} program ${nama} tidak lagi membaca tautannya`, aktor, false, siapkan(baca(P(pid, "meet/A_pk_1"))));
    serangan(`meet: ${peran} program ${nama} tidak lagi membaca daftarnya`, aktor, false, siapkan(daftar(P(pid, "meet"), batas(100))));
    // Akun yang sama tetap membaca pertemuannya, jadi penolakan di atas bukan karena akunnya.
    serangan(`meet: ${peran} program ${nama} tetap membaca pertemuannya`, aktor, true, siapkan(baca(P(pid, "pertemuan/A_pk_1"))));
    serangan(`meet: admin membaca tautan program ${nama} (${peran})`, "admin", true, baca(P(pid, "meet/A_pk_1")), { tulis: false });
    serangan(`meet: admin membaca daftar program ${nama} (${peran})`, "admin", true, daftar(P(pid, "meet"), batas(100)), { tulis: false });
  }
  serangan("meet: fasilitator slot lain tidak bisa menulis", "fasilitatorLain", false, (db) => updateDoc(doc(db, P(ID.utama, "meet/A_pk_1")), isiMeet("fasilitatorLain")));
  serangan("meet: fasilitator tidak bisa menulis meet slot tentor", "fasilitator", false, (db) => updateDoc(doc(db, P(ID.utama, "meet/A_pu_1")), isiMeet("fasilitator")));
  serangan("meet: tentor tidak bisa menulis meet", "tentor", false, (db) => updateDoc(doc(db, P(ID.utama, "meet/A_pu_1")), isiMeet("tentor")));
}

// ---------------------------------------------------------------------------------------------
// Serangan: materi

{
  const m = (id) => P(ID.utama, `materi/${id}`);
  const T = "tentor";
  const tentorBuat = (id, data) => (db) => setDoc(doc(db, m(id)), data);
  serangan("materi: id n=20 diterima", T, true, tentorBuat("A_pu_1_20", materiTautan({ pertemuanId: "A_pu_1", uid: "tentorApu" })));
  serangan("materi: id n=21 ditolak (maksimal 20)", T, false, tentorBuat("A_pu_1_21", materiTautan({ pertemuanId: "A_pu_1", uid: "tentorApu" })));
  serangan("materi: id n=0 ditolak", T, false, tentorBuat("A_pu_1_0", materiTautan({ pertemuanId: "A_pu_1", uid: "tentorApu" })));
  serangan("materi: id n=100 ditolak", T, false, tentorBuat("A_pu_1_100", materiTautan({ pertemuanId: "A_pu_1", uid: "tentorApu" })));
  serangan("materi: id tanpa awalan pertemuanId ditolak", T, false, tentorBuat("sembarang", materiTautan({ pertemuanId: "A_pu_1", uid: "tentorApu" })));
  serangan("materi: id berawalan pertemuan lain ditolak", T, false, tentorBuat("A_pu_2_1", materiTautan({ pertemuanId: "A_pu_1", uid: "tentorApu" })));
  serangan("materi: id n bukan angka ditolak", T, false, tentorBuat("A_pu_1_x", materiTautan({ pertemuanId: "A_pu_1", uid: "tentorApu" })));
  serangan("materi: penulisUid orang lain ditolak", T, false, tentorBuat("A_pu_1_3", materiTautan({ pertemuanId: "A_pu_1", uid: "tentorBpu" })));
  serangan("materi: penulisUid kosong ditolak", T, false, tentorBuat("A_pu_1_3", { ...materiTautan({ pertemuanId: "A_pu_1", uid: "tentorApu" }), penulisUid: null }));
  serangan("materi: pertemuan tidak ada ditolak", "admin", false, tentorBuat("A_pu_9_1", materiTautan({ pertemuanId: "A_pu_9", uid: "admin1" })));
  serangan("materi: kolom tak dikenal ditolak", T, false, tentorBuat("A_pu_1_3", { ...materiTautan({ pertemuanId: "A_pu_1", uid: "tentorApu" }), rahasia: "x" }));
  serangan("materi: kolom tak dikenal ditolak untuk admin juga", "admin", false, tentorBuat("A_pu_1_3", { ...materiTautan({ pertemuanId: "A_pu_1", uid: "admin1" }), rahasia: "x" }));
  serangan("materi: jenis tak sah ditolak", T, false, tentorBuat("A_pu_1_3", { ...materiTautan({ pertemuanId: "A_pu_1", uid: "tentorApu" }), jenis: "skrip" }));
  serangan("materi: judul 120 diterima", T, true, tentorBuat("A_pu_1_3", materiTautan({ pertemuanId: "A_pu_1", uid: "tentorApu", judul: "j".repeat(120) })));
  serangan("materi: judul 121 ditolak", T, false, tentorBuat("A_pu_1_3", materiTautan({ pertemuanId: "A_pu_1", uid: "tentorApu", judul: "j".repeat(121) })));
  serangan("materi: judul kosong ditolak", T, false, tentorBuat("A_pu_1_3", materiTautan({ pertemuanId: "A_pu_1", uid: "tentorApu", judul: "" })));
  serangan("materi: tautan http ditolak", T, false, tentorBuat("A_pu_1_3", materiTautan({ pertemuanId: "A_pu_1", uid: "tentorApu", url: "http://contoh.id/x" })));
  serangan("materi: tautan 500 karakter diterima", T, true, tentorBuat("A_pu_1_3", materiTautan({ pertemuanId: "A_pu_1", uid: "tentorApu", url: tautanPanjang("https://contoh.id/", 500) })));
  serangan("materi: tautan 501 karakter ditolak", T, false, tentorBuat("A_pu_1_3", materiTautan({ pertemuanId: "A_pu_1", uid: "tentorApu", url: tautanPanjang("https://contoh.id/", 501) })));
  serangan("materi: berkas dengan path di folder pertemuannya diterima", T, true, tentorBuat("A_pu_1_3", materiBerkas({ pertemuanId: "A_pu_1", uid: "tentorApu", n: 3 })));
  serangan("materi: berkas dengan path di folder pertemuan lain ditolak", T, false, tentorBuat("A_pu_1_3", { ...materiBerkas({ pertemuanId: "A_pu_1", uid: "tentorApu", n: 3 }), path: "materi/prog1/A_pu_2/A_pu_1_3.pdf" }));
  serangan("materi: berkas dengan path di program lain ditolak", T, false, tentorBuat("A_pu_1_3", { ...materiBerkas({ pertemuanId: "A_pu_1", uid: "tentorApu", n: 3 }), path: "materi/prog2/A_pu_1/A_pu_1_3.pdf" }));
  serangan("materi: berkas dengan path traversal ditolak", T, false, tentorBuat("A_pu_1_3", { ...materiBerkas({ pertemuanId: "A_pu_1", uid: "tentorApu", n: 3 }), path: "materi/prog1/A_pu_1/../../../foto/prog1/pesertaA/formal" }));
  serangan("materi: berkas dengan path ke foto ditolak", T, false, tentorBuat("A_pu_1_3", { ...materiBerkas({ pertemuanId: "A_pu_1", uid: "tentorApu", n: 3 }), path: "foto/prog1/pesertaA/formal" }));
  serangan("materi: berkas dengan nama id materi lain di path ditolak", T, false, tentorBuat("A_pu_1_3", { ...materiBerkas({ pertemuanId: "A_pu_1", uid: "tentorApu", n: 3 }), path: "materi/prog1/A_pu_1/A_pu_1_4.pdf" }));
  serangan("materi: ukuran 20 MB melebihi ditolak", T, false, tentorBuat("A_pu_1_3", { ...materiBerkas({ pertemuanId: "A_pu_1", uid: "tentorApu", n: 3 }), ukuran: 21 * 1024 * 1024 }));
  serangan("materi: ukuran pecahan ditolak", T, false, tentorBuat("A_pu_1_3", { ...materiBerkas({ pertemuanId: "A_pu_1", uid: "tentorApu", n: 3 }), ukuran: 10.5 }));
  serangan("materi: ukuran teks ditolak", T, false, tentorBuat("A_pu_1_3", { ...materiBerkas({ pertemuanId: "A_pu_1", uid: "tentorApu", n: 3 }), ukuran: "1024" }));
  serangan("materi: catatan memuat tautan Meet ditolak", T, false, tentorBuat("A_pu_1_3", materiCatatan({ pertemuanId: "A_pu_1", uid: "tentorApu", teks: "Gabung https://meet.google.com/abc-defg-hij" })));
  serangan("materi: catatan memuat tautan Zoom rapat ditolak", T, false, tentorBuat("A_pu_1_3", materiCatatan({ pertemuanId: "A_pu_1", uid: "tentorApu", teks: "Gabung https://zoom.us/j/123456789" })));
  // Materi terbaca semua akun yang sudah masuk, jadi tautan rapat ditolak di semua kolomnya (A-14, A-222). Tautan yang sah dan
  // yang ditolak ada di vektor tautan di akhir berkas ini.
  const rapat = { Meet: "https://meet.google.com/abc-defg-hij", "Zoom rapat": "https://us05web.zoom.us/j/123456789" };
  for (const [nama, tautan] of Object.entries(rapat)) {
    serangan(`materi: judul memuat tautan ${nama} ditolak`, T, false, tentorBuat("A_pu_1_3", materiTautan({ pertemuanId: "A_pu_1", uid: "tentorApu", judul: `Kelas ${tautan}` })));
    serangan(`materi: tautan materi diubah ke ${nama} ditolak`, T, false, ubah(m("A_pu_1_1"), { url: tautan, diperbarui: stempel() }));
    serangan(`materi: judul diubah menjadi tautan ${nama} ditolak`, T, false, ubah(m("A_pu_1_1"), { judul: `Kelas ${tautan}`, diperbarui: stempel() }));
    serangan(`materi: admin juga tidak menyimpan tautan ${nama}`, "admin", false, tentorBuat("A_pu_1_3", materiTautan({ pertemuanId: "A_pu_1", uid: "admin1", url: tautan })));
  }
  serangan("materi: judul materi biasa tetap bisa diubah", T, true, ubah(m("A_pu_1_1"), { judul: "Ringkasan Zoom pekan ini", diperbarui: stempel() }));
  // Materi lama yang terlanjur berisi tautan rapat: boleh dihapus atau diganti tautannya, tidak boleh disimpan dengan isi lama.
  const materiLama = (jalankan) => async (db) => {
    await env.withSecurityRulesDisabled((k) =>
      setDoc(doc(k.firestore(), m("A_pu_1_5")), { ...materiTautan({ pertemuanId: "A_pu_1", uid: "tentorApu", url: rapat.Meet }), dibuat: Timestamp.now(), diperbarui: Timestamp.now() }),
    );
    kotor = true;
    return jalankan(db);
  };
  serangan("materi: materi lama bertautan rapat tidak bisa disimpan ulang", T, false, materiLama(ubah(m("A_pu_1_5"), { judul: "Judul baru", diperbarui: stempel() })));
  serangan("materi: materi lama bertautan rapat bisa diganti tautannya", T, true, materiLama(ubah(m("A_pu_1_5"), { url: "https://contoh.id/materi", diperbarui: stempel() })));
  serangan("materi: materi lama bertautan rapat bisa dihapus", T, true, materiLama(hapus(m("A_pu_1_5"))));
  serangan("materi: catatan biasa diterima", T, true, tentorBuat("A_pu_1_3", materiCatatan({ pertemuanId: "A_pu_1", uid: "tentorApu" })));
  serangan("materi: catatan 5000 karakter diterima", T, true, tentorBuat("A_pu_1_3", materiCatatan({ pertemuanId: "A_pu_1", uid: "tentorApu", teks: "a".repeat(5000) })));
  serangan("materi: catatan 5001 karakter ditolak", T, false, tentorBuat("A_pu_1_3", materiCatatan({ pertemuanId: "A_pu_1", uid: "tentorApu", teks: "a".repeat(5001) })));
  serangan("materi: tentor slot lain tidak bisa menulis di pertemuan slot ini", "tentorLain", false, tentorBuat("A_pu_1_3", materiTautan({ pertemuanId: "A_pu_1", uid: "tentorBpu" })));
  serangan("materi: tentor tidak bisa menulis dengan pertemuanId slot lain", T, false, tentorBuat("B_pu_1_1", materiTautan({ pertemuanId: "B_pu_1", uid: "tentorApu" })));
  serangan("materi: tentor tidak bisa memindahkan materi ke pertemuan lain (ubah pertemuanId)", T, false, ubah(m("A_pu_1_1"), { pertemuanId: "A_pu_2", diperbarui: stempel() }));
  serangan("materi: tentor tidak bisa mengganti penulisUid", T, false, ubah(m("A_pu_1_1"), { penulisUid: "tentorBpu", diperbarui: stempel() }));
  serangan("materi: tentor tidak bisa mengubah jenis ke berkas dengan path liar", T, false, ubah(m("A_pu_1_1"), { jenis: "berkas", path: "foto/prog1/pesertaA/formal", diperbarui: stempel() }));
  serangan("materi: kolom tak dikenal saat ubah ditolak", T, false, ubah(m("A_pu_1_1"), { rahasia: "x", diperbarui: stempel() }));
  serangan("materi: ubah dengan diperbarui waktu klien ditolak", T, false, ubah(m("A_pu_1_1"), { judul: "Baru", diperbarui: Timestamp.fromMillis(1000) }));
  serangan("materi: menghapus materi orang lain (tentor slot sama, bukan penulis) ditolak", T, false, hapus(m("A_pu_1_2")));
  serangan("materi: penulis yang sudah bukan tentor slot tidak bisa menghapus", "tentorLain", false, hapus(m("A_pu_1_2")));
  serangan("materi: peserta tidak bisa menghapus", "peserta", false, hapus(m("A_pu_1_1")));
  serangan("materi: penulis boleh menghapus materinya sendiri", T, true, hapus(m("A_pu_1_1")));
}

// ---------------------------------------------------------------------------------------------
// Serangan: bank_soal

{
  const T = "tentor";
  const buatSoal = (id, data) => (db) => setDoc(doc(db, `bank_soal/${id}`), data);
  serangan("bank_soal: tentor tidak bisa memakai mapel yang bukan miliknya", T, false, buatSoal("x1", soalBaru({ uid: "tentorApu", mapel: "pk" })));
  serangan("bank_soal: tentor tidak bisa membuat dengan status disetujui", T, false, buatSoal("x2", soalBaru({ uid: "tentorApu", status: "disetujui" })));
  serangan("bank_soal: tentor tidak bisa membuat dengan status perlu_revisi", T, false, buatSoal("x3", soalBaru({ uid: "tentorApu", status: "perlu_revisi" })));
  serangan("bank_soal: tentor tidak bisa memakai penulisUid orang lain", T, false, buatSoal("x4", soalBaru({ uid: "tentorBpu" })));
  serangan("bank_soal: tentor tidak bisa memakai programId program lain", T, false, buatSoal("x5", soalBaru({ uid: "tentorApu", programId: ID.lain })));
  serangan("bank_soal: tentor tidak bisa menulis kolom tak dikenal", T, false, buatSoal("x6", { ...soalBaru({ uid: "tentorApu" }), ditinjauOleh: "admin1" }));
  serangan("bank_soal: tentor tidak bisa mengisi catatanAdmin", T, false, buatSoal("x7", { ...soalBaru({ uid: "tentorApu" }), catatanAdmin: "disetujui" }));
  serangan("bank_soal: tentor tidak bisa mengisi dipakaiDi", T, false, buatSoal("x8", { ...soalBaru({ uid: "tentorApu" }), dipakaiDi: [{ ujianId: "u1", soalId: "s1" }] }));
  serangan("bank_soal: diperbarui waktu klien ditolak", T, false, buatSoal("x9", { ...soalBaru({ uid: "tentorApu" }), diperbarui: Timestamp.fromMillis(1000) }));
  serangan("bank_soal: tentor boleh membuat soal sah", T, true, buatSoal("x10", soalBaru({ uid: "tentorApu" })));
  serangan("bank_soal: tentor draf boleh diajukan", T, true, ubah("bank_soal/b-tentorApu-draf", { status: "diajukan", diperbarui: stempel() }));
  serangan("bank_soal: tentor tidak bisa menyetujui sendiri (draf -> disetujui)", T, false, ubah("bank_soal/b-tentorApu-draf", { status: "disetujui", diperbarui: stempel() }));
  serangan("bank_soal: tentor tidak bisa menyetujui sendiri (perlu_revisi -> disetujui)", T, false, ubah("bank_soal/b-tentorApu-revisi", { status: "disetujui", diperbarui: stempel() }));
  serangan("bank_soal: tentor tidak bisa menarik soal diajukan kembali ke draf", T, false, ubah("bank_soal/b-tentorApu-diajukan", { status: "draf", diperbarui: stempel() }));
  serangan("bank_soal: tentor tidak bisa mengubah mapel", T, false, ubah("bank_soal/b-tentorApu-draf", { mapel: "pk", diperbarui: stempel() }));
  serangan("bank_soal: tentor tidak bisa mengubah programId", T, false, ubah("bank_soal/b-tentorApu-draf", { programId: ID.lain, diperbarui: stempel() }));
  serangan("bank_soal: tentor tidak bisa mengubah penulisUid", T, false, ubah("bank_soal/b-tentorApu-draf", { penulisUid: "tentorBpu", diperbarui: stempel() }));
  serangan("bank_soal: tentor tidak bisa mengubah catatanAdmin", T, false, ubah("bank_soal/b-tentorApu-draf", { catatanAdmin: "lolos", diperbarui: stempel() }));
  serangan("bank_soal: tentor tidak bisa mengubah soal orang lain", T, false, ubah("bank_soal/b-tentorBpu-draf", { teks: "dibajak", diperbarui: stempel() }));
  serangan("bank_soal: tentor tidak bisa menghapus soal orang lain", T, false, hapus("bank_soal/b-tentorBpu-draf"));
  serangan("bank_soal: tentor tidak bisa membaca soal orang lain", T, false, baca("bank_soal/b-tentorBpu-draf"), { tulis: false });
  serangan("bank_soal: tentor tidak bisa membaca soal disetujui milik orang lain lewat query", T, false, daftar("bank_soal", where("penulisUid", "==", "tentorBpu"), batas(300)), { tulis: false });
  serangan("bank_soal: tentor tidak bisa list tanpa saringan", T, false, daftar("bank_soal", batas(300)), { tulis: false });
  serangan("bank_soal: penulis yang keanggotaannya menunggu tidak bisa mengubah", (e) => sebagai(e, "tentorMenunggu"), false, ubah("bank_soal/b-tentorMenunggu-draf", { teks: "x", diperbarui: stempel() }));
  serangan("bank_soal: penulis yang keanggotaannya menunggu tidak bisa membuat", (e) => sebagai(e, "tentorMenunggu"), false, buatSoal("x11", soalBaru({ uid: "tentorMenunggu" })));
  serangan("bank_soal: tentor program selesai tidak bisa membuat", (e) => sebagai(e, "tentorBeku"), false, buatSoal("x12", soalBaru({ uid: "tentorBeku", programId: ID.selesai })));
  serangan("bank_soal: tentor program selesai tidak bisa mengubah drafnya", (e) => sebagai(e, "tentorBeku"), false, ubah("bank_soal/b-tentorBeku-draf", { teks: "x", diperbarui: stempel() }));
  serangan("bank_soal: tentor program selesai tidak bisa memakai program utama", (e) => sebagai(e, "tentorBeku"), false, buatSoal("x13", soalBaru({ uid: "tentorBeku", programId: ID.utama })));
  serangan("bank_soal: tentor program selesai tidak bisa menghapus drafnya", (e) => sebagai(e, "tentorBeku"), false, hapus("bank_soal/b-tentorBeku-draf"));
  serangan("bank_soal: fasilitator tidak bisa membuat", "fasilitator", false, buatSoal("x14", soalBaru({ uid: "fasA", mapel: "pk" })));
  serangan("bank_soal: peserta tidak bisa membuat", "peserta", false, buatSoal("x15", soalBaru({ uid: "pesertaA" })));
  serangan("bank_soal: admin boleh menyetujui", "admin", true, ubah("bank_soal/b-tentorApu-diajukan", { status: "disetujui", ditinjauOleh: "admin1", diperbarui: stempel() }));

  // Bentuk dan ukuran isi larik dan peta (A-222). Rules tidak punya perulangan dan satu permintaan hanya boleh menghitung 1.000
  // ekspresi, jadi batasnya berlaku untuk jumlah isi, bukan per butir. Soal terberat yang SAH di bawah ini menjaga anggarannya.
  const BESAR = "x".repeat(300_000);
  const idButir = (h, i) => `${h}${String(i).padStart(8, "x")}`;
  const butir = (n, h = "o", isi = "Teks pilihan") => Array.from({ length: n }, (_, i) => ({ id: idButir(h, i), teks: isi }));
  const lengkap = (lain = {}) => ({
    ...soalBaru({ uid: "tentorApu" }),
    opsi: butir(5),
    pernyataan: [],
    labelBs: [],
    kunci: idButir("o", 0),
    stimulus: null,
    kelompok: "",
    tingkat: "",
    ...lain,
  });
  const bs = (n, isi = "Pernyataan") => ({
    tipe: "bs",
    opsi: [],
    pernyataan: butir(n, "p", isi),
    labelBs: ["Benar", "Salah"],
    kunci: Object.fromEntries(Array.from({ length: n }, (_, i) => [idButir("p", i), i % 2 === 0])),
  });
  const isian = (kunci) => ({ tipe: "isian", opsi: [], kunci });
  const penuh = { stimulus: { judul: "J".repeat(200), teks: "t".repeat(5000) }, pembahasan: "p".repeat(5000), teks: "s".repeat(5000), kelompok: "k".repeat(100), tingkat: "sulit" };
  const sah = {
    "pilihan ganda 5 pilihan": {},
    "pilihan ganda draf tanpa kunci": { kunci: "" },
    "pilihan ganda 20 pilihan x 1.000 huruf beraksen, bacaan dan pembahasan penuh": { ...penuh, opsi: butir(20, "o", "\u00e9".repeat(1000)) },
    "pilihan ganda majemuk 20 pilihan 20 kunci": { tipe: "pgk", opsi: butir(20), kunci: butir(20).map((o) => o.id) },
    "pilihan ganda majemuk draf tanpa kunci": { tipe: "pgk", kunci: [] },
    "benar salah 3 pernyataan": bs(3),
    "benar salah draf tanpa kunci": { ...bs(3), kunci: {} },
    "benar salah 20 pernyataan x 1.000 huruf beraksen, bacaan dan pembahasan penuh, langsung diajukan": { ...penuh, ...bs(20, "\u00e9".repeat(1000)), status: "diajukan" },
    "isian angka": isian({ jawaban: ["12", "12,0"], numerik: true, toleransi: 0.5 }),
    "isian draf kosong": isian({ jawaban: [], numerik: true, toleransi: 0 }),
    "isian 20 jawaban x 100 huruf": isian({ jawaban: Array(20).fill("j".repeat(100)), numerik: false, toleransi: 0 }),
  };
  for (const [nama, isi] of Object.entries(sah)) {
    serangan(`bank_soal: isi sah diterima: ${nama}`, T, true, buatSoal("isi", lengkap(isi)));
  }
  const tidakSah = {
    "21 pilihan": { opsi: butir(21) },
    "pilihan berupa teks polos": { opsi: ["a", "b"] },
    "pilihan null": { opsi: [null] },
    "pilihan berkunci asing": { opsi: [{ id: "a", teks: "x", catatan: "y" }] },
    "pilihan berisi 300.000 huruf": { opsi: [{ id: "a", teks: BESAR }] },
    "pilihan ke-20 berisi 300.000 huruf": { opsi: [...butir(19), { id: "z", teks: BESAR }] },
    "opsi bukan larik": { opsi: { a: "x" } },
    "21 pernyataan": { ...bs(3), pernyataan: butir(21, "p") },
    "pernyataan berisi 300.000 huruf": { ...bs(3), pernyataan: [{ id: "a", teks: BESAR }] },
    "label tabel berupa angka": { ...bs(3), labelBs: [1, 2] },
    "label tabel berisi 300.000 huruf": { ...bs(3), labelBs: ["Benar", BESAR] },
    "label tabel ke-2 51 huruf": { ...bs(3), labelBs: ["Benar", "s".repeat(51)] },
    "3 label tabel": { ...bs(3), labelBs: ["a", "b", "c"] },
    "kunci pilihan ganda berisi 300.000 huruf": { kunci: BESAR },
    "kunci pilihan ganda berupa angka": { kunci: 1 },
    "kunci majemuk 21 butir": { tipe: "pgk", kunci: butir(21).map((o) => o.id) },
    "kunci majemuk berisi 300.000 huruf": { tipe: "pgk", kunci: [BESAR] },
    "kunci benar salah berupa teks": { ...bs(3), kunci: { a: "ya" } },
    "kunci benar salah 21 butir": { ...bs(3), kunci: bs(21).kunci },
    // Firestore sendiri membatasi nama kunci peta sampai 1.500 bita.
    "kunci benar salah 20 id x 1.000 huruf": { ...bs(3), kunci: Object.fromEntries(Array.from({ length: 20 }, (_, i) => [`${i}`.padStart(1000, "x"), true])) },
    "isian bertoleransi teks": isian({ jawaban: ["1"], numerik: true, toleransi: "x" }),
    "isian tanpa penanda angka": isian({ jawaban: ["1"], toleransi: 0 }),
    "isian 21 jawaban": isian({ jawaban: Array(21).fill("1"), numerik: true, toleransi: 0 }),
    "isian berjawaban 300.000 huruf": isian({ jawaban: [BESAR], numerik: true, toleransi: 0 }),
    "isian berkunci asing": isian({ jawaban: ["1"], numerik: true, toleransi: 0, catatan: "y" }),
  };
  for (const [nama, isi] of Object.entries(tidakSah)) {
    serangan(`bank_soal: isi tidak sah ditolak: ${nama}`, T, false, buatSoal("isi", lengkap(isi)));
  }
  // Soal lama yang bentuknya rusak: penulisnya bisa menyimpan ulang seluruh isinya (seperti formulir portal), admin tetap bebas.
  const isiSaja = (isi) => {
    const d = lengkap(isi);
    for (const k of ["mapel", "programId", "penulisUid", "penulisNama", "dibuat"]) delete d[k];
    return d;
  };
  const soalLama = (status, isi, jalankan) => async (db) => {
    await env.withSecurityRulesDisabled((k) =>
      setDoc(doc(k.firestore(), "bank_soal/lama"), { ...lengkap({ status, ...isi }), dibuat: Timestamp.now(), diperbarui: Timestamp.now() }),
    );
    kotor = true;
    return jalankan(db);
  };
  const rusak = { opsi: [{ id: 1, teks: BESAR }], kunci: { a: 1 } };
  serangan("bank_soal: penulis menyimpan ulang soal lama yang rusak", T, true, soalLama("perlu_revisi", rusak, ubah("bank_soal/lama", isiSaja({ status: "diajukan" }))));
  serangan("bank_soal: soal lama yang rusak tidak bisa disimpan apa adanya", T, false, soalLama("draf", rusak, ubah("bank_soal/lama", { teks: "Diubah", diperbarui: stempel() })));
  serangan("bank_soal: admin meminta revisi soal lama yang rusak", "admin", true, soalLama("diajukan", rusak, ubah("bank_soal/lama", { status: "perlu_revisi", catatanAdmin: "Perbaiki pilihannya.", ditinjauOleh: "admin1", ditinjauPada: stempel(), diperbarui: stempel() })));
  serangan("bank_soal: penulis mengubah soal terberat", T, true, soalLama("draf", bs(20, "p".repeat(1000)), ubah("bank_soal/lama", isiSaja({ ...penuh, ...bs(20, "\u00e9".repeat(1000)), status: "diajukan" }))));
}

// ---------------------------------------------------------------------------------------------
// Serangan: alumni (Konsultasi Jurusan, A-117). Isi mengikuti SPEK_DOKUMEN.alumni dan pemeriksaan silangnya.

{
  const A = "admin";
  const ID_BARU = "almBaru";
  const sah = (ubahan = {}, { foto = true } = {}) => ({ ...alumniBaru({ id: ID_BARU, uid: "admin1", foto }), ...ubahan });
  const buatAlumni = (data, id = ID_BARU) => buat(`alumni/${id}`, data);
  const ubahAlumni = (data, id = ALUMNI.berfoto) => ubah(`alumni/${id}`, data);
  const jejak = (a = A) => ({ diperbarui: stempel(), diperbaruiOleh: uidIsi(a) });
  const lampau = () => Timestamp.fromMillis(Date.now() - 86_400_000);
  const foto = (fotoPath) => ({ fotoPath, fotoUrl: urlFotoAlumni(fotoPath) });

  // Kontrol positif admin.
  serangan("alumni: admin membuat alumni sah dengan foto", A, true, buatAlumni(sah()));
  serangan("alumni: admin membuat alumni sah tanpa foto", A, true, buatAlumni(sah({}, { foto: false })));
  serangan("alumni: admin mengubah jurusan", A, true, ubahAlumni({ jurusan: "Teknik Geologi", ...jejak() }));
  serangan("alumni: admin melepas foto (fotoPath dan fotoUrl null bersamaan)", A, true, ubahAlumni({ fotoPath: null, fotoUrl: null, ...jejak() }));
  serangan("alumni: admin memasang foto (fotoPath dan fotoUrl bersamaan)", A, true, ubahAlumni({ ...foto(`alumni/${ALUMNI.tanpaFoto}/foto-2.webp`), ...jejak() }, ALUMNI.tanpaFoto));
  serangan("alumni: admin menghapus", A, true, hapus(`alumni/${ALUMNI.berfoto}`));

  // Bukan admin tidak menulis, walau data sah dan anggota diterima program yang membuka Konsultasi Jurusan.
  for (const a of ["peserta", "tentor", "fasilitator", "sahBukanAnggota"]) {
    serangan("alumni: bukan admin tidak membuat", a, false, buatAlumni(alumniBaru({ id: ID_BARU, uid: uidIsi(a) })));
    serangan("alumni: bukan admin tidak mengubah", a, false, ubahAlumni({ noWa: "089999999999", ...jejak(a) }));
    serangan("alumni: bukan admin tidak menghapus", a, false, hapus(`alumni/${ALUMNI.berfoto}`));
  }

  // Kolom.
  serangan("alumni: kolom tak dikenal ditolak", A, false, buatAlumni(sah({ alamat: "Jl. Mawar 1" })));
  serangan("alumni: kolom tak dikenal saat ubah ditolak", A, false, ubahAlumni({ catatan: "x", ...jejak() }));
  {
    const { label: _label, ...tanpaLabel } = sah();
    serangan("alumni: kolom wajib hilang (label) ditolak", A, false, buatAlumni(tanpaLabel));
  }
  serangan("alumni: id tak berbentuk aman ditolak", A, false, buatAlumni(alumniBaru({ id: "alm.Baru", uid: "admin1", foto: false }), "alm.Baru"));

  // Teks.
  for (const kolom of ["nama", "kampus", "jurusan"]) {
    serangan(`alumni: ${kolom} kosong ditolak`, A, false, buatAlumni(sah({ [kolom]: "" })));
  }
  for (const kolom of ["fakultas", "prodi", "label"]) {
    serangan(`alumni: ${kolom} kosong diterima`, A, true, buatAlumni(sah({ [kolom]: "" })));
  }
  for (const [kolom, maks] of [["nama", 100], ["kampus", 150], ["fakultas", 150], ["jurusan", 150], ["prodi", 150], ["label", 80]]) {
    serangan(`alumni: ${kolom} ${maks} karakter diterima`, A, true, buatAlumni(sah({ [kolom]: "a".repeat(maks) })));
    serangan(`alumni: ${kolom} ${maks + 1} karakter ditolak`, A, false, buatAlumni(sah({ [kolom]: "a".repeat(maks + 1) })));
  }
  serangan("alumni: nama bukan teks ditolak", A, false, buatAlumni(sah({ nama: 123 })));
  serangan("alumni: konselor bukan boolean ditolak", A, false, buatAlumni(sah({ konselor: "ya" })));

  // Kontak opsional (A-180): nomor WhatsApp kosong atau ^08\d{7,12}$.
  for (const noWa of ["081234567", "08123456789012", ""]) {
    serangan(`alumni: noWa ${JSON.stringify(noWa)} diterima`, A, true, buatAlumni(sah({ noWa })));
  }
  for (const noWa of ["+6281234567890", "6281234567890", "81234567890", "08123456", "081234567890123", "0812-3456-7890", "0812 3456 7890", " 081234567890", "08123456789a"]) {
    serangan(`alumni: noWa ${JSON.stringify(noWa)} ditolak`, A, false, buatAlumni(sah({ noWa })));
  }
  serangan("alumni: noWa angka (bukan teks) ditolak", A, false, buatAlumni(sah({ noWa: 81234567890 })));
  serangan("alumni: noWa tak sah saat ubah ditolak", A, false, ubahAlumni({ noWa: "+6281234567890", ...jejak() }));
  serangan("alumni: semua kontak kosong diterima", A, true, buatAlumni(sah({ noWa: "", email: "", instagram: "", tiktok: "" })));
  for (const email of ["rina@contoh.id", "rina.k+bimbel@kampus.ac.id"]) {
    serangan(`alumni: email ${email} diterima`, A, true, buatAlumni(sah({ email })));
  }
  for (const email of ["rina", "rina@contoh", "rina @contoh.id", "@contoh.id", `${"a".repeat(110)}@contoh.id`]) {
    serangan(`alumni: email ${JSON.stringify(email)} ditolak`, A, false, buatAlumni(sah({ email })));
  }
  for (const instagram of ["rina.kartika", "rina_k", "a".repeat(30)]) {
    serangan(`alumni: instagram ${instagram} diterima`, A, true, buatAlumni(sah({ instagram })));
  }
  for (const instagram of ["@rina", "Rina", "rina kartika", "a".repeat(31)]) {
    serangan(`alumni: instagram ${JSON.stringify(instagram)} ditolak`, A, false, buatAlumni(sah({ instagram })));
  }
  for (const tiktok of ["rinak", "rina.k_24", "a".repeat(24)]) {
    serangan(`alumni: tiktok ${tiktok} diterima`, A, true, buatAlumni(sah({ tiktok })));
  }
  for (const tiktok of ["@rinak", "r", "RinaK", "a".repeat(25)]) {
    serangan(`alumni: tiktok ${JSON.stringify(tiktok)} ditolak`, A, false, buatAlumni(sah({ tiktok })));
  }
  serangan("alumni: tanpa kunci email ditolak", A, false, buatAlumni(Object.fromEntries(Object.entries(sah({})).filter(([k]) => k !== "email"))));

  // Foto: fotoPath = alumni/{id ini}/{berkas}, berpasangan dengan fotoUrl https.
  serangan("alumni: fotoPath ke id lain ditolak", A, false, buatAlumni(sah(foto(`alumni/${ALUMNI.berfoto}/foto-1.jpg`))));
  serangan("alumni: fotoPath ke id lain saat ubah ditolak", A, false, ubahAlumni({ ...foto(`alumni/${ALUMNI.tanpaFoto}/foto-1.jpg`), ...jejak() }));
  serangan("alumni: fotoPath ke folder foto peserta ditolak", A, false, buatAlumni(sah(foto("foto/prog1/pesertaA/formal"))));
  serangan("alumni: fotoPath berlapis ditolak", A, false, buatAlumni(sah(foto(`alumni/${ID_BARU}/sub/foto.jpg`))));
  serangan("alumni: fotoPath tanpa nama berkas ditolak", A, false, buatAlumni(sah(foto(`alumni/${ID_BARU}/`))));
  serangan("alumni: fotoPath nama berkas 80 karakter diterima", A, true, buatAlumni(sah(foto(`alumni/${ID_BARU}/${"f".repeat(80)}`))));
  serangan("alumni: fotoPath nama berkas 81 karakter ditolak", A, false, buatAlumni(sah(foto(`alumni/${ID_BARU}/${"f".repeat(81)}`))));
  serangan("alumni: fotoUrl tanpa fotoPath ditolak", A, false, buatAlumni(sah({ fotoPath: null })));
  serangan("alumni: fotoPath tanpa fotoUrl ditolak", A, false, buatAlumni(sah({ fotoUrl: null })));
  serangan("alumni: melepas fotoPath saja saat ubah ditolak", A, false, ubahAlumni({ fotoPath: null, ...jejak() }));
  serangan("alumni: fotoUrl http ditolak", A, false, buatAlumni(sah({ fotoUrl: "http://firebasestorage.googleapis.com/v0/b/x/o/foto.jpg" })));
  serangan("alumni: fotoUrl javascript ditolak", A, false, buatAlumni(sah({ fotoUrl: "javascript:alert(1)" })));
  serangan("alumni: fotoUrl dengan kredensial ditolak", A, false, buatAlumni(sah({ fotoUrl: "https://admin@contoh.id/foto.jpg" })));
  serangan("alumni: fotoUrl 1000 karakter diterima", A, true, buatAlumni(sah({ fotoUrl: tautanPanjang("https://contoh.id/", 1000) })));
  serangan("alumni: fotoUrl 1001 karakter ditolak", A, false, buatAlumni(sah({ fotoUrl: tautanPanjang("https://contoh.id/", 1001) })));

  // Stempel buat: semua waktu = request.time, pelaku = pemanggil.
  for (const kolom of ["setuju", "dibuat", "diperbarui"]) {
    serangan(`alumni: ${kolom} waktu klien saat buat ditolak`, A, false, buatAlumni(sah({ [kolom]: lampau() })));
  }
  for (const kolom of ["setujuOleh", "diperbaruiOleh"]) {
    serangan(`alumni: ${kolom} orang lain saat buat ditolak`, A, false, buatAlumni(sah({ [kolom]: "admin-lain" })));
  }

  // Stempel ubah: diperbarui = request.time oleh pemanggil; setuju, setujuOleh, dibuat tidak berubah.
  serangan("alumni: setuju diubah ditolak", A, false, ubahAlumni({ setuju: stempel(), ...jejak() }));
  serangan("alumni: setujuOleh diubah ditolak", A, false, ubahAlumni({ setujuOleh: "admin-lain", ...jejak() }));
  serangan("alumni: dibuat diubah ditolak", A, false, ubahAlumni({ dibuat: stempel(), ...jejak() }));
  serangan("alumni: diperbarui waktu klien saat ubah ditolak", A, false, ubahAlumni({ jurusan: "Teknik Geologi", diperbarui: lampau(), diperbaruiOleh: "admin1" }));
  serangan("alumni: diperbarui tidak ditulis saat ubah ditolak", A, false, ubahAlumni({ jurusan: "Teknik Geologi", diperbaruiOleh: "admin1" }));
  serangan("alumni: diperbaruiOleh orang lain saat ubah ditolak", A, false, ubahAlumni({ jurusan: "Teknik Geologi", diperbarui: stempel(), diperbaruiOleh: "admin-lain" }));

  // Baca: hanya anggota diterima yang program keanggotaannya mencentang `konsultasi`.
  const dok = baca(`alumni/${ALUMNI.berfoto}`);
  const semuaAlumni = daftar("alumni", batas(300));
  const tanpaKeanggotaan = (e) => sebagai(e, "tanpaKeanggotaan1");
  for (const [nama, aktor] of [
    ["peserta program yang menutup Konsultasi Jurusan (konsultasi: false)", "pesertaLain"],
    ["akun sah yang diterima di program tanpa kolom konsultasi", "sahBukanAnggota"],
    ["tentor diterima di program tanpa kolom konsultasi", (e) => sebagai(e, "tentorBeku")],
    ["pendaftar menunggu di program yang membuka Konsultasi Jurusan", "menunggu"],
    ["tentor menunggu di program yang membuka Konsultasi Jurusan", (e) => sebagai(e, "tentorMenunggu")],
    ["akun sah tanpa dokumen keanggotaan", tanpaKeanggotaan],
    ["akun sandi belum verifikasi yang diterima di program yang membuka Konsultasi Jurusan", (e) => sebagai(e, "pesertaA", { emailVerified: false })],
  ]) {
    serangan(`alumni: ${nama} tidak membaca`, aktor, false, dok, { tulis: false });
    serangan(`alumni: ${nama} tidak list`, aktor, false, semuaAlumni, { tulis: false });
  }
  serangan("alumni: akun sah tanpa dokumen keanggotaan tidak menulis", tanpaKeanggotaan, false, buatAlumni(alumniBaru({ id: ID_BARU, uid: "tanpaKeanggotaan1" })));
  serangan("alumni: peserta program yang membuka Konsultasi Jurusan membaca", "peserta", true, dok, { tulis: false });
  serangan("alumni: peserta list limit 300 diterima", "peserta", true, semuaAlumni, { tulis: false });
  serangan("alumni: peserta list limit 301 ditolak", "peserta", false, daftar("alumni", batas(301)), { tulis: false });
  serangan("alumni: peserta list tanpa limit ditolak", "peserta", false, daftar("alumni"), { tulis: false });
}

// ---------------------------------------------------------------------------------------------
// konsultasiSeminar/{uid} (A-179; MATRIKS_AKSES "konsultasiSeminar/{uid}"): hanya pemilik akun sah berprofil (get, create,
// update dengan kunci tepat); admin pun hanya miliknya sendiri; list dan delete ditolak semua.

const tunjukBaru = (programId = "progSemK") => ({ programId, diperbarui: stempel() });

{
  const K = "konsultasiSeminar";
  const pemilikSah = (a) => SAH.includes(a);
  for (const a of SEMUA) {
    kasus(K, a, "create", pemilikSah(a), buat(`konsultasiSeminar/${uidIsi(a)}`, tunjukBaru()), { tulis: true, sasaran: "milik sendiri" });
    kasus(K, a, "get", pemilikSah(a), baca(`konsultasiSeminar/${uidIsi(a)}`), { sasaran: "milik sendiri, belum ada" });
    kasus(K, a, "create", a === "peserta", buat("konsultasiSeminar/pesertaA", tunjukBaru()), { tulis: true, sasaran: "milik pesertaA" });
    kasus(K, a, "get", a === "peserta", baca("konsultasiSeminar/pesertaA"), { sasaran: "milik pesertaA" });
    kasus(K, a, "delete", false, hapus(`konsultasiSeminar/${uidIsi(a)}`), { tulis: true, sasaran: "milik sendiri" });
    kasus(K, a, "list limit 10", false, daftar("konsultasiSeminar", batas(10)));
  }
}

// Konsultasi Jurusan peserta seminar (A-179): penunjuk milik sendiri memilih seminar; rules alumni memeriksa ulang bahwa
// program itu seminar yang mencentang `konsultasi` dan pendaftaran pemanggil di sana `diterima`. Data seminar disemai per tes.
{
  const SEM_K = "progSemK"; // seminar terbit, konsultasi: true
  const SEM_T = "progSemT"; // seminar terbit, konsultasi: false
  const SEM_LAMA = "progSemLama"; // seminar terbit tanpa kolom konsultasi (dokumen sebelum A-179)
  const pendaftarSeminar = (pid, uid, status) => [`program/${pid}/pendaftar/${uid}`, { uid, programId: pid, jenis: "seminar", status, kelas: null, dibuat: Timestamp.fromMillis(Date.now() - 86_400_000), diperbarui: Timestamp.fromMillis(Date.now() - 86_400_000) }];
  const programSeminar = (pid, konsultasi) => [`program/${pid}`, { jenis: "seminar", judul: `Seminar ${pid}`, status: "terbit", jumlahPendaftar: 1, ...(konsultasi === undefined ? {} : { konsultasi }), dibuat: Timestamp.fromMillis(Date.now() - 86_400_000), diperbarui: Timestamp.fromMillis(Date.now() - 86_400_000) }];
  const AKUN = ["semA", "semMenunggu", "semDitolak", "semTutup", "semLama", "semBimbel"];
  const tunjuk = (uid, pid) => [`konsultasiSeminar/${uid}`, { programId: pid, diperbarui: Timestamp.fromMillis(Date.now() - 1000) }];
  const dataSeminar = (tambahan = []) => [
    ...AKUN.map((uid) => [`pengguna/${uid}`, { ...profilLengkap("sma", { nama: "Contoh Seminar" }), email: `${uid}@contoh.id`, peran: "siswa" }]),
    programSeminar(SEM_K, true),
    programSeminar(SEM_T, false),
    programSeminar(SEM_LAMA, undefined),
    pendaftarSeminar(SEM_K, "semA", "diterima"),
    pendaftarSeminar(SEM_K, "semMenunggu", "menunggu"),
    pendaftarSeminar(SEM_K, "semDitolak", "ditolak"),
    pendaftarSeminar(SEM_T, "semTutup", "diterima"),
    pendaftarSeminar(SEM_LAMA, "semLama", "diterima"),
    // Pendaftar bimbel diterima tanpa keanggotaan: penunjuk ke program bimbel tidak membuka apa pun (harus seminar).
    [`program/${ID.utama}/pendaftar/semBimbel`, { uid: "semBimbel", programId: ID.utama, peran: "peserta", status: "diterima", kelas: "A", dibuat: Timestamp.fromMillis(Date.now() - 86_400_000), diperbarui: Timestamp.fromMillis(Date.now() - 86_400_000) }],
    ...tambahan,
  ];
  const semaiSeminar = (tambahan) =>
    env.withSecurityRulesDisabled(async (k) => {
      const db = k.firestore();
      await Promise.all(dataSeminar(tambahan).map(([jalur, data]) => setDoc(doc(db, jalur), data)));
    });
  const dokAlumni = `alumni/${ALUMNI.berfoto}`;
  /** Satu tes: semai data seminar (dan `tambahan`), lalu jalankan `langkah` sebagai `uid`. */
  const uji = (nama, uid, harap, langkah, { tambahan = [], emailVerified = true } = {}) =>
    test(`redteam: konsultasi seminar: ${nama} | keadaan khusus | ${harap ? "boleh" : "ditolak"}`, async () => {
      kotor = true;
      await semaiSeminar(tambahan);
      const db = sebagai(env, uid, { emailVerified });
      if (harap) await assertSucceeds(langkah(db));
      else await assertFails(langkah(db));
    });

  // Alur sah: pendaftar diterima menulis penunjuknya sendiri, lalu membaca direktori.
  uji("pendaftar diterima menulis penunjuk ke seminarnya", "semA", true, buat("konsultasiSeminar/semA", tunjukBaru(SEM_K)));
  uji("pendaftar diterima dengan penunjuk membaca alumni", "semA", true, baca(dokAlumni), { tambahan: [tunjuk("semA", SEM_K)] });
  uji("pendaftar diterima dengan penunjuk list limit 300", "semA", true, daftar("alumni", batas(300)), { tambahan: [tunjuk("semA", SEM_K)] });
  uji("pendaftar diterima dengan penunjuk list limit 301 ditolak", "semA", false, daftar("alumni", batas(301)), { tambahan: [tunjuk("semA", SEM_K)] });
  uji("pendaftar diterima dengan penunjuk list tanpa limit ditolak", "semA", false, daftar("alumni"), { tambahan: [tunjuk("semA", SEM_K)] });
  uji("pendaftar diterima mengganti penunjuk", "semA", true, ubah("konsultasiSeminar/semA", { programId: SEM_T, diperbarui: stempel() }), { tambahan: [tunjuk("semA", SEM_K)] });

  // Tanpa hak: setiap syarat yang gagal menutup direktori.
  uji("pendaftar diterima tanpa penunjuk tidak membaca alumni", "semA", false, baca(dokAlumni));
  uji("pendaftar diterima tanpa penunjuk tidak list alumni", "semA", false, daftar("alumni", batas(300)));
  uji("pendaftar menunggu tidak membaca alumni", "semMenunggu", false, baca(dokAlumni), { tambahan: [tunjuk("semMenunggu", SEM_K)] });
  uji("pendaftar ditolak tidak membaca alumni", "semDitolak", false, baca(dokAlumni), { tambahan: [tunjuk("semDitolak", SEM_K)] });
  uji("pendaftar diterima seminar yang menutup Konsultasi Jurusan tidak membaca", "semTutup", false, baca(dokAlumni), { tambahan: [tunjuk("semTutup", SEM_T)] });
  uji("pendaftar diterima seminar tanpa kolom konsultasi tidak membaca", "semLama", false, daftar("alumni", batas(300)), { tambahan: [tunjuk("semLama", SEM_LAMA)] });
  uji("penunjuk ke seminar tempat akun tidak mendaftar tidak membuka", "semTutup", false, baca(dokAlumni), { tambahan: [tunjuk("semTutup", SEM_K)] });
  uji("akun sah bukan pendaftar dengan penunjuk tidak membaca", "sah1", false, daftar("alumni", batas(300)), { tambahan: [tunjuk("sah1", SEM_K)] });
  uji("penunjuk ke program bimbel (pendaftar diterima tanpa keanggotaan) tidak membuka", "semBimbel", false, baca(dokAlumni), { tambahan: [tunjuk("semBimbel", ID.utama)] });
  uji("penunjuk ke program yang tidak ada tidak membuka", "semA", false, baca(dokAlumni), { tambahan: [tunjuk("semA", "progTidakAda")] });
  uji("sandi belum verifikasi dengan penunjuk sah tidak membaca", "semA", false, baca(dokAlumni), { tambahan: [tunjuk("semA", SEM_K)], emailVerified: false });
  uji("pendaftar diterima dengan penunjuk tidak menulis alumni", "semA", false, buat("alumni/baru-semA", alumniBaru({ id: "baru-semA", uid: "semA" })), { tambahan: [tunjuk("semA", SEM_K)] });
  uji("penunjuk ke seminar orang lain tidak membuka", "semMenunggu", false, baca(dokAlumni), { tambahan: [tunjuk("semMenunggu", SEM_K), tunjuk("semA", SEM_K)] });

  // Bentuk penunjuk: kunci tepat, programId id aman, diperbarui waktu server, profil harus ada, hanya milik sendiri.
  const tulisSemA = (data) => buat("konsultasiSeminar/semA", data);
  uji("penunjuk: kunci tambahan ditolak", "semA", false, tulisSemA({ ...tunjukBaru(SEM_K), uid: "semA" }));
  uji("penunjuk: programId hilang ditolak", "semA", false, tulisSemA({ diperbarui: stempel() }));
  uji("penunjuk: diperbarui hilang ditolak", "semA", false, tulisSemA({ programId: SEM_K }));
  uji("penunjuk: diperbarui waktu klien ditolak", "semA", false, tulisSemA({ programId: SEM_K, diperbarui: Timestamp.fromMillis(Date.now() - 1000) }));
  uji("penunjuk: programId bukan teks ditolak", "semA", false, tulisSemA({ programId: 12, diperbarui: stempel() }));
  uji("penunjuk: programId berbentuk jalur ditolak", "semA", false, tulisSemA({ programId: `${SEM_K}/pendaftar/semA`, diperbarui: stempel() }));
  uji("penunjuk: programId kosong ditolak", "semA", false, tulisSemA({ programId: "", diperbarui: stempel() }));
  uji("penunjuk: programId 128 karakter diterima", "semA", true, tulisSemA({ programId: "p".repeat(128), diperbarui: stempel() }));
  uji("penunjuk: programId 129 karakter ditolak", "semA", false, tulisSemA({ programId: "p".repeat(129), diperbarui: stempel() }));
  uji("penunjuk: menulis milik akun lain ditolak", "semA", false, buat("konsultasiSeminar/semMenunggu", tunjukBaru(SEM_K)));
  uji("penunjuk: membaca milik akun lain ditolak", "semMenunggu", false, baca("konsultasiSeminar/semA"), { tambahan: [tunjuk("semA", SEM_K)] });
  uji("penunjuk: pemilik membaca miliknya", "semA", true, baca("konsultasiSeminar/semA"), { tambahan: [tunjuk("semA", SEM_K)] });
  uji("penunjuk: pemilik tidak menghapus", "semA", false, hapus("konsultasiSeminar/semA"), { tambahan: [tunjuk("semA", SEM_K)] });
  uji("penunjuk: akun sah tanpa profil tidak menulis", "tanpaProfilSem", false, buat("konsultasiSeminar/tanpaProfilSem", tunjukBaru(SEM_K)));
  uji("penunjuk: sandi belum verifikasi tidak menulis", "semA", false, tulisSemA(tunjukBaru(SEM_K)), { emailVerified: false });
  uji("penunjuk: admin menulis milik akun lain ditolak", "admin1", false, buat("konsultasiSeminar/semA", tunjukBaru(SEM_K)));
}

// ---------------------------------------------------------------------------------------------
// Serangan: kebocoran lintas program, sandi belum verifikasi, tulis absen/skor, eskalasi, collection-group

{
  serangan("kebocoran lintas program: peserta program lain tidak membaca meet program ini", "pesertaLain", false, baca(P(ID.utama, "meet/A_pu_1")), { tulis: false });
  serangan("kebocoran lintas program: peserta program lain membaca meet programnya sendiri", "pesertaLain", true, baca(P(ID.lain, "meet/A_pu_1")), { tulis: false });
  serangan("kebocoran lintas program: peserta program ini tidak membaca meet program lain", "peserta", false, baca(P(ID.lain, "meet/A_pu_1")), { tulis: false });
  serangan("kebocoran lintas program: peserta tidak membaca pendaftar program lain", "peserta", false, baca(P(ID.lain, "pendaftar/pesertaP2")), { tulis: false });
  serangan("kebocoran lintas program: peserta tidak membaca koreksi program lain", "peserta", false, baca(P(ID.lain, "koreksi/k-pesertaP2")), { tulis: false });
  serangan("kebocoran lintas program: peserta tidak membaca hadiah program lain", "peserta", false, baca(P(ID.lain, "hadiah/kam-1_pesertaP2")), { tulis: false });
  serangan("kebocoran: peserta tidak membaca hadiah peserta lain lewat where kampanyeId", "peserta", false, daftar(P(ID.utama, "hadiah"), where("kampanyeId", "==", "kam-1"), batas(300)), { tulis: false });
  serangan("kebocoran: peserta penerima hadiah tidak membaca keterangan kampanye", "peserta", false, baca(P(ID.utama, "kampanye/kam-1")), { tulis: false });
  serangan("kebocoran lintas program: peserta program lain tidak membaca keanggotaan peserta ini", "pesertaLain", false, baca("keanggotaan/pesertaA"), { tulis: false });
  serangan("kebocoran lintas program: peserta tidak membaca catatan internal", "peserta", false, baca(P(ID.utama, "catatanInternal/pesertaA")), { tulis: false });
  serangan("kebocoran lintas program: pendaftar menunggu tidak membaca pendaftar peserta lain", "menunggu", false, baca(P(ID.utama, "pendaftar/pesertaA")), { tulis: false });
  serangan("kebocoran lintas program: pendaftar menunggu tidak membaca meet", "menunggu", false, baca(P(ID.utama, "meet/A_pu_1")), { tulis: false });
  serangan("kebocoran lintas program: pendaftar menunggu tidak membaca daftar meet", "menunggu", false, daftar(P(ID.utama, "meet"), batas(100)), { tulis: false });
  serangan("kebocoran lintas program: akun sah non-anggota tidak membaca meet", "sahBukanAnggota", false, baca(P(ID.utama, "meet/A_pu_1")), { tulis: false });

  const kontenProgram = [
    P(ID.utama, "pertemuan/A_pu_1"),
    P(ID.utama, "slot/A_pu"),
    P(ID.utama, "materi/A_pu_1_1"),
    P(ID.utama, "absen/A_pu_1_pesertaA"),
    P(ID.utama, "skor/pesertaA"),
    P(ID.utama, "meet/A_pu_1"),
    P(ID.utama, "abstrak/A_pu_1_pesertaA"),
    P(ID.utama, "koreksi/k-sandi1"),
    P(ID.utama, "pendaftar/sandi1"),
    `program/${ID.utama}`,
    `alumni/${ALUMNI.berfoto}`,
  ];
  for (const jalur of kontenProgram) {
    serangan(`akun sandi belum verifikasi tidak membaca ${jalur}`, "sandiBelum", false, baca(jalur), { tulis: false });
    serangan(`tamu tidak membaca ${jalur}`, "tamu", false, baca(jalur), { tulis: false });
  }
  serangan("akun sandi belum verifikasi tidak menulis materi walau slot cocok", (e) => sebagai(e, "tentorApu", { emailVerified: false }), false, buat(P(ID.utama, "materi/A_pu_1_3"), materiTautan({ pertemuanId: "A_pu_1", uid: "tentorApu" })));
  serangan("akun sandi belum verifikasi tidak menulis meet walau fasilitator slot", (e) => sebagai(e, "fasA", { emailVerified: false }), false, ubah(P(ID.utama, "meet/A_pk_1"), isiMeet("fasilitator")));
  serangan("akun sandi belum verifikasi tidak menulis pertemuan walau fasilitator slot", (e) => sebagai(e, "fasA", { emailVerified: false }), false, ubah(P(ID.utama, "pertemuan/A_pk_1"), { catatan: "x", diperbarui: stempel(), diperbaruiOleh: "fasA" }));
  serangan("akun sandi belum verifikasi tidak membaca meet walau anggota diterima", (e) => sebagai(e, "pesertaA", { emailVerified: false }), false, baca(P(ID.utama, "meet/A_pu_1")), { tulis: false });
  serangan("akun sandi belum verifikasi tidak membaca pertemuan walau anggota diterima", (e) => sebagai(e, "pesertaA", { emailVerified: false }), false, baca(P(ID.utama, "pertemuan/A_pu_1")), { tulis: false });
  serangan("akun sandi belum verifikasi tidak membuat soal bank walau tentor", (e) => sebagai(e, "tentorApu", { emailVerified: false }), false, buat("bank_soal/xv1", soalBaru({ uid: "tentorApu" })));
  serangan("akun sandi belum verifikasi boleh membaca keanggotaan sendiri", (e) => sebagai(e, "sandi1", { emailVerified: false }), true, baca("keanggotaan/sandi1"), { tulis: false });
  serangan("akun sandi belum verifikasi tidak membaca keanggotaan orang lain", "sandiBelum", false, baca("keanggotaan/pesertaA"), { tulis: false });

  // Hak admin mensyaratkan email terverifikasi (7.1, A-222).
  const adminBelum = (e) => sebagai(e, "admin1", { emailVerified: false });
  const hanyaAdmin = {
    "daftar akun": daftar("pengguna"),
    "profil akun lain": baca("pengguna/pesertaA"),
    "pendaftar akun lain": baca(P(ID.utama, "pendaftar/pesertaA")),
    "semua pendaftar satu program": daftar(P(ID.utama, "pendaftar")),
    "catatan internal": baca(P(ID.utama, "catatanInternal/pesertaA")),
    "keanggotaan akun lain": baca("keanggotaan/pesertaA"),
    "soal tryout beserta kuncinya": baca("ujian/u1/soal/s1"),
    "soal bank milik tentor": baca("bank_soal/b-tentorApu-diajukan"),
    "tautan Meet": baca(P(ID.utama, "meet/A_pu_1")),
    "program draf": baca(`program/${ID.draf}`),
    "direktori alumni": daftar("alumni", batas(300)),
  };
  for (const [nama, jalankan] of Object.entries(hanyaAdmin)) {
    serangan(`admin yang emailnya belum diverifikasi tidak membaca ${nama}`, adminBelum, false, jalankan, { tulis: false });
    serangan(`admin membaca ${nama}`, "admin", true, jalankan, { tulis: false });
  }
  serangan("admin yang emailnya belum diverifikasi tidak mengubah peran akun lain", adminBelum, false, ubah("pengguna/pesertaA", { peran: "admin", diperbarui: stempel() }));
  serangan("admin yang emailnya belum diverifikasi tetap membaca profilnya sendiri", adminBelum, true, baca("pengguna/admin1"), { tulis: false });

  // Pengerjaan tryout yang belum ada (A-222): jawaban "tidak ada" hanya untuk pemilik sesinya dan admin.
  const belumMulai = "sesi/u1_pesertaA/pengerjaan/pu";
  serangan("pengerjaan yang belum ada: pemilik sesinya membaca", "peserta", true, baca(belumMulai), { tulis: false });
  serangan("pengerjaan yang belum ada: admin membaca", "admin", true, baca(belumMulai), { tulis: false });
  for (const a of ["tamu", "sandiBelum", "sahBukanAnggota", "pesertaLain", "tentor", "fasilitator"]) {
    serangan("pengerjaan yang belum ada: akun lain ditolak", a, false, baca(belumMulai), { tulis: false });
  }
  serangan("pengerjaan yang belum ada: uid yang hanya akhiran uid pemiliknya ditolak", (e) => sebagai(e, "A"), false, baca(belumMulai), { tulis: false });

  serangan("klien tidak menulis absen sendiri", "peserta", false, buat(P(ID.utama, "absen/A_pu_2_pesertaA"), { uid: "pesertaA", programId: ID.utama, pertemuanId: "A_pu_2", poinDasar: 10, poinBonus: 0 }));
  serangan("klien tidak mengubah poin absen sendiri", "peserta", false, ubah(P(ID.utama, "absen/A_pu_1_pesertaA"), { poinBonus: 50 }));
  serangan("klien tidak menghapus absen sendiri", "peserta", false, hapus(P(ID.utama, "absen/A_pu_1_pesertaA")));
  serangan("klien tidak menulis skor sendiri", "peserta", false, ubah(P(ID.utama, "skor/pesertaA"), { poin: 99999 }));
  serangan("klien tidak membuat skor sendiri", "menunggu", false, buat(P(ID.utama, "skor/menunggu1"), { uid: "menunggu1", poin: 99999 }));
  serangan("klien tidak menghapus skor sendiri", "peserta", false, hapus(P(ID.utama, "skor/pesertaA")));
  serangan("klien tidak menulis koreksi", "peserta", false, buat(P(ID.utama, "koreksi/k-saya"), { uid: "pesertaA", delta: 1000, alasan: "x", olehUid: "pesertaA", waktu: stempel() }));
  serangan("fasilitator tidak menulis absen", "fasilitator", false, buat(P(ID.utama, "absen/A_pk_1_pesertaA"), { uid: "pesertaA", programId: ID.utama, pertemuanId: "A_pk_1", poinDasar: 10, poinBonus: 5 }));
  serangan("admin tidak menulis absen langsung", "admin", false, buat(P(ID.utama, "absen/A_pk_1_pesertaA"), { uid: "pesertaA", programId: ID.utama, pertemuanId: "A_pk_1", poinDasar: 10, poinBonus: 5 }));

  serangan("eskalasi: peserta tidak mengubah peran di keanggotaan", "peserta", false, ubah("keanggotaan/pesertaA", { peran: "tentor" }));
  serangan("eskalasi: menunggu tidak mengubah status di keanggotaan", "menunggu", false, ubah("keanggotaan/menunggu1", { status: "diterima", kelas: "A" }));
  serangan("eskalasi: tentor tidak menambah mapel di keanggotaan", "tentor", false, ubah("keanggotaan/tentorApu", { mapel: ["pu", "pk", "pm"] }));
  serangan("eskalasi: tentor tidak memindahkan programId di keanggotaan", "tentor", false, ubah("keanggotaan/tentorApu", { programId: ID.lain }));
  serangan("eskalasi: akun baru tidak membuat keanggotaan diterima", "sahBukanAnggota", false, buat("keanggotaan/sah1", { uid: "sah1", programId: ID.utama, peran: "tentor", status: "diterima", mapel: ["pu"] }));
  // Perubahan profil seperti yang dikirim portal: selalu dengan waktu server, jadi penolakannya karena isinya.
  const ubahProfil = (uid, isi) => ubah(`pengguna/${uid}`, { ...isi, diperbarui: stempel() });
  serangan("eskalasi: peserta tidak menjadikan diri admin lewat pengguna", "peserta", false, ubahProfil("pesertaA", { peran: "admin" }));
  serangan("eskalasi: kunci baru di pengguna ditolak", "peserta", false, ubahProfil("pesertaA", { keanggotaan: { programId: ID.utama, peran: "tentor" } }));
  serangan("eskalasi: kunci slot di pengguna ditolak", "tentor", false, ubahProfil("tentorApu", { slot: ["A_pu", "B_pu"] }));

  // Profil per jenjang (A-160) dan penanda foto milik server (A-162).
  const akunBaru = (uid) => (e) => e.authenticatedContext(uid, { email: `${uid}@contoh.id`, email_verified: true }).firestore();
  const profilBaru = (uid, ubahan = {}, jenjang = "sma") => ({ ...profilLengkap(jenjang), email: `${uid}@contoh.id`, peran: "siswa", dibuat: stempel(), diperbarui: stempel(), ...ubahan });
  serangan("profil: pemilik menyimpan profilnya", "peserta", true, ubahProfil("pesertaA", { nama: "Nama Baru" }));
  for (const jenjang of ["sma", "gapYear", "s1", "s2"]) {
    serangan(`profil: akun baru membuat profil lengkap jenjang ${jenjang}`, akunBaru("baru1"), true, buat("pengguna/baru1", profilBaru("baru1", {}, jenjang)));
  }
  serangan("profil: akun baru tidak membuat profil dengan adaFoto", akunBaru("baru1"), false, buat("pengguna/baru1", profilBaru("baru1", { adaFoto: true })));
  serangan("profil: pemilik tidak menandai adaFoto sendiri", "tentor", false, ubahProfil("tentorApu", { adaFoto: true }));
  serangan("profil: pemilik tidak mengubah adaFoto", "peserta", false, ubahProfil("pesertaA", { adaFoto: false }));
  serangan("profil: pemilik tidak menghapus adaFoto", "peserta", false, ubahProfil("pesertaA", { adaFoto: deleteField() }));
  serangan("profil: kunci lama dihapus saat menyimpan bentuk baru", akunBaru("lama1"), true, ubahProfil("lama1", { ...profilLengkap("sma"), wali: deleteField(), eligibleSnbp: deleteField(), nomorSnbp: deleteField() }));
  serangan("profil: kunci lama yang dibiarkan ditolak", akunBaru("lama1"), false, ubahProfil("lama1", profilLengkap("sma")));
  serangan("profil: data kuliah dengan kunci asing ditolak", "peserta", false, ubahProfil("pesertaA", { s1: { ...profilLengkap("s1").s1, nim: "1" } }));
  serangan("profil: data kuliah bukan peta ditolak", "peserta", false, ubahProfil("pesertaA", { s2: "Universitas Contoh" }));
  serangan("profil: lebih dari 3 minat ditolak", "peserta", false, ubahProfil("pesertaA", { minat: Array(4).fill({ kampus: "A", jurusan: "B" }) }));
  serangan("profil: kode pos 6 digit ditolak", "peserta", false, ubahProfil("pesertaA", { kodePos: "123456" }));
  serangan("profil: pemilik mengisi username Instagram", "peserta", true, ubahProfil("pesertaA", { instagram: "a".repeat(30) }));
  serangan("profil: username Instagram 31 karakter ditolak", "peserta", false, ubahProfil("pesertaA", { instagram: "a".repeat(31) }));
  serangan("profil: username Instagram bukan teks ditolak", "peserta", false, ubahProfil("pesertaA", { instagram: 1 }));
  // Jenis kelamin (A-176): dua nilai saja; akun lama tanpa kolom ini tetap bisa menyimpan profil.
  for (const jk of ["lakiLaki", "perempuan"]) {
    serangan(`profil: pemilik mengisi jenis kelamin ${jk}`, "peserta", true, ubahProfil("pesertaA", { jenisKelamin: jk }));
  }
  for (const jk of ["L", "laki-laki", "", "lainnya", 1, true]) {
    serangan(`profil: jenis kelamin ${JSON.stringify(jk)} ditolak`, "peserta", false, ubahProfil("pesertaA", { jenisKelamin: jk }));
  }
  serangan("profil: akun baru membuat profil dengan jenis kelamin", akunBaru("baru1"), true, buat("pengguna/baru1", profilBaru("baru1", { jenisKelamin: "perempuan" })));
  // Isi minat dan waktu server (A-222): paling banyak 3 butir {kampus, jurusan} berupa teks, seluruhnya paling banyak 600 karakter.
  const minat = (n, kampus = "Universitas Contoh", jurusan = "Teknik Informatika") => Array.from({ length: n }, () => ({ kampus, jurusan }));
  const minatSah = {
    "tidak ada butir": [],
    "satu butir": minat(1),
    "tiga butir": minat(3),
    "tiga butir penuh (100 huruf beraksen)": minat(3, "\u00e9".repeat(100), "\u00f1".repeat(100)),
  };
  for (const [nama, isi] of Object.entries(minatSah)) {
    serangan(`profil: minat diterima: ${nama}`, "peserta", true, ubahProfil("pesertaA", { minat: isi }));
    serangan(`profil: minat diterima saat membuat profil: ${nama}`, akunBaru("baru1"), true, buat("pengguna/baru1", profilBaru("baru1", { minat: isi })));
  }
  const minatTidakSah = {
    "berisi angka": [{ kampus: 1, jurusan: 2 }],
    "berisi angka di ketiga butirnya": Array(3).fill({ kampus: 1, jurusan: 2 }),
    "berisi angka di butir ke-3": [...minat(2), { kampus: 1, jurusan: "B" }],
    "berupa teks": ["Universitas Contoh"],
    "berupa null": [null],
    "bukan larik": { kampus: "A", jurusan: "B" },
    "kunci asing": [{ kampus: "A", jurusan: "B", catatan: "C" }],
    "tanpa jurusan": [{ kampus: "A" }],
    "seluruh isinya 601 karakter": [{ kampus: "a".repeat(600), jurusan: "b" }],
    "berisi 300.000 huruf": [{ kampus: "a".repeat(300_000), jurusan: "b" }],
  };
  for (const [nama, isi] of Object.entries(minatTidakSah)) {
    serangan(`profil: minat ditolak: ${nama}`, "peserta", false, ubahProfil("pesertaA", { minat: isi }));
  }
  const waktuPalsu = { "waktu klien": Timestamp.fromMillis(Date.now() - 60_000), "tahun 2099": Timestamp.fromMillis(Date.UTC(2099, 0, 1)), teks: "x" };
  for (const [nama, nilai] of Object.entries(waktuPalsu)) {
    serangan(`profil: dibuat berisi ${nama} ditolak`, akunBaru("baru1"), false, buat("pengguna/baru1", profilBaru("baru1", { dibuat: nilai })));
    serangan(`profil: diperbarui berisi ${nama} ditolak saat dibuat`, akunBaru("baru1"), false, buat("pengguna/baru1", profilBaru("baru1", { diperbarui: nilai })));
    serangan(`profil: diperbarui berisi ${nama} ditolak saat diubah`, "peserta", false, ubah("pengguna/pesertaA", { nama: "Nama Baru", diperbarui: nilai }));
  }
  serangan("profil: menyimpan tanpa diperbarui ditolak", "peserta", false, ubah("pengguna/pesertaA", { nama: "Nama Baru" }));
  // Dokumen lama yang minatnya rusak: portal menulis ulang seluruh minat (atau menghapusnya), dan admin tetap mengatur perannya.
  const profilLama = (jalankan) => async (db) => {
    await env.withSecurityRulesDisabled((k) =>
      setDoc(doc(k.firestore(), "pengguna/rusak1"), { nama: "Contoh Rusak", email: "rusak1@contoh.id", peran: "siswa", minat: [{ kampus: 1 }], setujuData: true, dibuat: "x" }),
    );
    kotor = true;
    return jalankan(db);
  };
  serangan("profil: dokumen lama berminat rusak disimpan ulang pemiliknya", akunBaru("rusak1"), true, profilLama(ubahProfil("rusak1", profilLengkap("sma"))));
  serangan("profil: dokumen lama berminat rusak berpindah ke jenjang kuliah", akunBaru("rusak1"), true, profilLama(ubahProfil("rusak1", { ...profilLengkap("s1"), minat: deleteField() })));
  serangan("profil: admin mengubah peran akun yang profilnya rusak", "admin", true, profilLama(ubahProfil("rusak1", { peran: "admin" })));
  serangan("eskalasi: peserta tidak memasukkan diri ke slot", "peserta", false, ubah(P(ID.utama, "slot/A_pu"), { tentorUid: ["tentorApu", "pesertaA"] }));
  serangan("eskalasi: tentor tidak memasukkan diri ke slot lain", "tentor", false, ubah(P(ID.utama, "slot/B_pu"), { tentorUid: ["tentorBpu", "tentorApu"] }));
  serangan("eskalasi: peserta tidak mengubah status pendaftarnya", "peserta", false, ubah(P(ID.utama, "pendaftar/pesertaA"), { status: "diterima", kelas: "B" }));
  serangan("eskalasi: menunggu tidak menerima dirinya sendiri", "menunggu", false, ubah(P(ID.utama, "pendaftar/menunggu1"), { status: "diterima", kelas: "A" }));
  serangan("eskalasi: pendaftar tidak menulis catatanAdmin sendiri", "peserta", false, ubah(P(ID.utama, "pendaftar/pesertaA"), { catatanAdmin: "lolos", diperbarui: stempel() }));
  serangan("pendaftar admin: catatanAdmin 500 karakter diterima", "admin", true, ubah(P(ID.utama, "pendaftar/pesertaA"), { catatanAdmin: "c".repeat(500), diperbarui: stempel() }));
  serangan("pendaftar admin: catatanAdmin 501 karakter ditolak", "admin", false, ubah(P(ID.utama, "pendaftar/pesertaA"), { catatanAdmin: "c".repeat(501), diperbarui: stempel() }));
  serangan("pendaftar admin: tidak bisa mengubah data pendaftar", "admin", false, ubah(P(ID.utama, "pendaftar/pesertaA"), { "data.nama": "Diubah admin", diperbarui: stempel() }));
  serangan("pendaftar admin: tidak bisa mengubah status lewat klien", "admin", false, ubah(P(ID.utama, "pendaftar/menunggu1"), { status: "diterima", diperbarui: stempel() }));
  serangan("pendaftar admin: tidak bisa mengubah fotoPath", "admin", false, ubah(P(ID.utama, "pendaftar/pesertaA"), { fotoPath: "foto/prog1/lain/formal", diperbarui: stempel() }));
  serangan("pendaftar admin: diperbarui waktu klien ditolak", "admin", false, ubah(P(ID.utama, "pendaftar/pesertaA"), { catatanAdmin: "x", diperbarui: Timestamp.fromMillis(1000) }));
  serangan("catatanInternal: teks 2000 karakter diterima", "admin", true, ubah(P(ID.utama, "catatanInternal/pesertaA"), { teks: "t".repeat(2000), diperbarui: stempel() }));
  serangan("catatanInternal: teks 2001 karakter ditolak", "admin", false, ubah(P(ID.utama, "catatanInternal/pesertaA"), { teks: "t".repeat(2001), diperbarui: stempel() }));
  serangan("catatanInternal: kolom tak dikenal ditolak", "admin", false, buat(P(ID.utama, "catatanInternal/menunggu1"), { uid: "menunggu1", teks: "x", diperbarui: stempel(), rahasia: "x" }));
  serangan("catatanInternal: diperbarui waktu klien ditolak", "admin", false, buat(P(ID.utama, "catatanInternal/menunggu1"), { uid: "menunggu1", teks: "x", diperbarui: Timestamp.fromMillis(1000) }));

  // Collection-group: hanya `pendaftar` (milik sendiri, plus admin). Tidak ada rule untuk lainnya.
  serangan("collection-group pendaftar: peserta where uid == sendiri diterima", "peserta", true, (db) => getDocs(query(collectionGroup(db, "pendaftar"), where("uid", "==", "pesertaA"))), { tulis: false });
  serangan("collection-group pendaftar: peserta where uid == orang lain ditolak", "peserta", false, (db) => getDocs(query(collectionGroup(db, "pendaftar"), where("uid", "==", "menunggu1"))), { tulis: false });
  serangan("collection-group pendaftar: peserta tanpa saringan ditolak", "peserta", false, (db) => getDocs(query(collectionGroup(db, "pendaftar"), batas(300))), { tulis: false });
  serangan("collection-group pendaftar: tentor where uid == peserta ditolak", "tentor", false, (db) => getDocs(query(collectionGroup(db, "pendaftar"), where("uid", "==", "pesertaA"))), { tulis: false });
  serangan("collection-group pendaftar: tamu ditolak", "tamu", false, (db) => getDocs(query(collectionGroup(db, "pendaftar"), where("uid", "==", "pesertaA"))), { tulis: false });
  serangan("collection-group pendaftar: admin tanpa saringan diterima", "admin", true, (db) => getDocs(query(collectionGroup(db, "pendaftar"), batas(300))), { tulis: false });
  // `alumni` koleksi akar: rule-nya tanpa wildcard rekursif, jadi query collection-group atasnya ditolak, admin juga.
  for (const nama of ["pertemuan", "materi", "meet", "absen", "skor", "koreksi", "hadiah", "kampanye", "abstrak", "slot", "rahasia", "coba", "catatanInternal", "alumni", "kabar", "jawaban", "bacaanKabar", "konsultasiSeminar", "sertifikat", "verifikasi", "berkasSertifikat", "akunDihapus"]) {
    for (const a of ["peserta", "tentor", "fasilitator", "sahBukanAnggota", "admin"]) {
      serangan(`collection-group ${nama}: tidak ada rule collection-group`, a, false, (db) => getDocs(query(collectionGroup(db, nama), batas(100))), { tulis: false });
    }
  }
}

// ---------------------------------------------------------------------------------------------
// Sertifikat (A-149, A-153; MATRIKS_AKSES "sertifikat/{kode}", "verifikasi/{kode}", "berkasSertifikat/{kode}").
// sertifikat: pemilik akun sah membaca miliknya (get; list `where uid == saya` limit <= 50); admin semua tanpa batas; tulis
// ditolak semua (lewat kelolaKabar). verifikasi: `get` untuk siapa pun termasuk tamu; list dan tulis ditolak semua, admin
// juga. berkasSertifikat: tanpa rule, semua ditolak termasuk admin.

{
  const K = "sertifikat";
  const kodeMilik = (a) => KODE_SERTIFIKAT[u(a)];
  const pemilikSah = (a) => SAH.includes(a) && a !== "admin";
  const sertBaru = (a) => ({
    uid: uidIsi(a),
    programId: ID.utama,
    judulProgram: "Bimbel contoh",
    peran: "peserta",
    kelas: null,
    nama: "Klien",
    nomor: "999/KK/2027",
    peranLabel: "Peserta",
    keterangan: "",
    periode: "",
    terbit: "2027-05-03",
    status: "aktif",
    alasanCabut: null,
    dicabutPada: null,
    adaBerkas: false,
    syaratTerpenuhi: null,
    dibuat: stempel(),
    diperbarui: stempel(),
  });
  for (const a of SEMUA) {
    if (PUNYA_DOKUMEN.includes(a)) {
      const kode = kodeMilik(a);
      kasus(K, a, "get", pemilikSah(a), baca(`sertifikat/${kode}`), { sasaran: "milik sendiri" });
      kasus(K, a, "list limit 50", pemilikSah(a), daftar("sertifikat", where("uid", "==", u(a)), batas(50)), { sasaran: "where uid == saya (kueri sertifikatSaya)" });
      kasus(K, a, "list tanpa limit", false, daftar("sertifikat", where("uid", "==", u(a))), { sasaran: "where uid == saya" });
      kasus(K, a, "list limit 51", false, daftar("sertifikat", where("uid", "==", u(a)), batas(51)), { sasaran: "where uid == saya, melebihi batas" });
      kasus(K, a, "update", false, ubah(`sertifikat/${kode}`, { syaratTerpenuhi: stempel() }), { tulis: true, sasaran: "milik sendiri: syaratTerpenuhi" });
      kasus(K, a, "update", false, ubah(`sertifikat/${kode}`, { status: "aktif", nama: "Nama Baru" }), { tulis: true, sasaran: "milik sendiri: nama" });
      kasus(K, a, "delete", false, hapus(`sertifikat/${kode}`), { tulis: true, sasaran: "milik sendiri" });
    }
    kasus(K, a, "get", admin(a) || a === "peserta", baca(`sertifikat/${KODE_SERTIFIKAT.pesertaA}`), { sasaran: "milik pesertaA" });
    kasus(K, a, "list limit 50", admin(a), daftar("sertifikat", batas(50)), { sasaran: "tanpa saringan uid" });
    kasus(K, a, "list limit 50", admin(a) || a === "peserta", daftar("sertifikat", where("uid", "==", "pesertaA"), batas(50)), { sasaran: "where uid == pesertaA" });
    kasus(K, a, "list tanpa limit", admin(a), daftar("sertifikat", where("programId", "==", ID.utama)), { sasaran: "where programId == (sertifikatDaftar admin)" });
    kasus(K, a, "create", false, buat(`sertifikat/BARU${String(SEMUA.indexOf(a)).padStart(8, "0")}`, sertBaru(a)), { tulis: true, sasaran: "uid diri sendiri" });
    kasus(K, a, "update", false, ubah(`sertifikat/${KODE_SERTIFIKAT.pesertaA}`, { status: "dicabut" }), { tulis: true, sasaran: "milik pesertaA" });
    kasus(K, a, "delete", false, hapus(`sertifikat/${KODE_SERTIFIKAT.pesertaA}`), { tulis: true, sasaran: "milik pesertaA" });
  }
}

{
  const K = "verifikasi";
  const kode = KODE_SERTIFIKAT.pesertaA;
  for (const a of SEMUA) {
    kasus(K, a, "get", true, baca(`verifikasi/${kode}`), { sasaran: "kode yang dipegang" });
    kasus(K, a, "get", true, baca("verifikasi/ZZZZZZZZZZZZ"), { sasaran: "kode yang tidak ada" });
    kasus(K, a, "list limit 1", false, daftar("verifikasi", batas(1)));
    kasus(K, a, "list limit 10", false, daftar("verifikasi", where("nomor", "==", "003/KK/2027"), batas(10)), { sasaran: "menebak nomor" });
    kasus(K, a, "list tanpa limit", false, daftar("verifikasi"));
    kasus(K, a, "create", false, buat(`verifikasi/BARU${String(SEMUA.indexOf(a)).padStart(8, "0")}`, { nomor: "1", nama: "Palsu", peranLabel: "Peserta", judulProgram: "Palsu", periode: "", keterangan: "", terbit: "2027-05-03", status: "aktif", dicabutPada: null }), { tulis: true });
    kasus(K, a, "update", false, ubah(`verifikasi/${kode}`, { status: "aktif", nama: "Diubah" }), { tulis: true });
    kasus(K, a, "delete", false, hapus(`verifikasi/${kode}`), { tulis: true });
  }
}

{
  const K = "berkasSertifikat";
  for (const a of SEMUA) {
    const kode = PUNYA_DOKUMEN.includes(a) ? KODE_SERTIFIKAT[u(a)] : KODE_SERTIFIKAT.pesertaA;
    kasus(K, a, "get", false, baca(`berkasSertifikat/${kode}`), { sasaran: PUNYA_DOKUMEN.includes(a) ? "sertifikat sendiri" : "milik pesertaA" });
    kasus(K, a, "list limit 10", false, daftar("berkasSertifikat", batas(10)));
    kasus(K, a, "create", false, buat(`berkasSertifikat/BARU${String(SEMUA.indexOf(a)).padStart(8, "0")}`, { url: "https://contoh.id/x.pdf", diperbarui: stempel() }), { tulis: true });
    kasus(K, a, "update", false, ubah(`berkasSertifikat/${kode}`, { url: "https://contoh.id/palsu.pdf", diperbarui: stempel() }), { tulis: true });
    kasus(K, a, "delete", false, hapus(`berkasSertifikat/${kode}`), { tulis: true });
  }
}

// Serangan sertifikat: memanen kode lewat list, membaca berkas lewat kode orang lain, dan menulis status dicabut palsu.
serangan("sertifikat: peserta tidak bisa list semua sertifikat dengan limit 50", "peserta", false, daftar("sertifikat", batas(50)), { tulis: false });
serangan("sertifikat: peserta tidak bisa list sertifikat satu program", "peserta", false, daftar("sertifikat", where("programId", "==", ID.utama), batas(50)), { tulis: false });
serangan("sertifikat: peserta tidak membaca sertifikat tentor lewat kodenya", "peserta", false, baca(`sertifikat/${KODE_SERTIFIKAT.tentorApu}`), { tulis: false });
serangan("verifikasi: tamu membaca data verifikasi lewat kode", "tamu", true, baca(`verifikasi/${KODE_SERTIFIKAT.tentorApu}`), { tulis: false });
serangan("verifikasi: tamu tidak bisa list verifikasi", "tamu", false, daftar("verifikasi", batas(1)), { tulis: false });
serangan("verifikasi: admin tidak bisa list verifikasi", "admin", false, daftar("verifikasi", batas(1)), { tulis: false });
serangan("verifikasi: tamu tidak bisa membaca sertifikat lewat kode", "tamu", false, baca(`sertifikat/${KODE_SERTIFIKAT.pesertaA}`), { tulis: false });
serangan("verifikasi: tamu tidak bisa membaca tautan berkas lewat kode", "tamu", false, baca(`berkasSertifikat/${KODE_SERTIFIKAT.pesertaA}`), { tulis: false });
serangan("verifikasi: tamu tidak bisa menulis status sah", "tamu", false, ubah(`verifikasi/${KODE_SERTIFIKAT.pesertaA}`, { status: "aktif" }));
serangan("berkasSertifikat: pemilik tidak membaca tautan berkasnya langsung", "peserta", false, baca(`berkasSertifikat/${KODE_SERTIFIKAT.pesertaA}`), { tulis: false });

// ---------------------------------------------------------------------------------------------
// akunDihapus/{uid} (A-219; MATRIKS_AKSES "akunDihapus/{uid}"): penanda akun yang baru dihapus. Tanpa rule, semua ditolak
// termasuk pemilik dan admin. Selama penandanya ada, profil akun itu tidak bisa dibuat lagi dengan token yang masih berlaku.

{
  const K = "akunDihapus";
  for (const a of SEMUA) {
    const sendiri = `akunDihapus/${uidIsi(a)}`;
    kasus(K, a, "get", false, baca(sendiri), { sasaran: "milik sendiri" });
    kasus(K, a, "list limit 10", false, daftar("akunDihapus", batas(10)));
    kasus(K, a, "create", false, buat(sendiri, { pada: stempel() }), { tulis: true, sasaran: "milik sendiri" });
    kasus(K, a, "create", false, buat("akunDihapus/sah2", { pada: stempel() }), { tulis: true, sasaran: "akun lain" });
    kasus(K, a, "delete", false, hapus(sendiri), { tulis: true, sasaran: "milik sendiri" });
  }

  const profil = (uid) => ({ ...profilLengkap("sma"), email: `${uid}@contoh.id`, peran: "siswa", dibuat: stempel(), diperbarui: stempel() });
  /** Satu tes dengan penanda `akunDihapus/terhapus1` yang sudah ada; `langkah` dijalankan sebagai `uid`. */
  const uji = (nama, uid, harap, langkah) =>
    test(`redteam: akun terhapus: ${nama} | keadaan khusus | ${harap ? "boleh" : "ditolak"}`, async () => {
      kotor = true;
      await env.withSecurityRulesDisabled((k) => setDoc(doc(k.firestore(), "akunDihapus/terhapus1"), { pada: Timestamp.fromMillis(Date.now() - 60_000) }));
      const db = sebagai(env, uid);
      if (harap) await assertSucceeds(langkah(db));
      else await assertFails(langkah(db));
    });
  uji("token yang masih berlaku tidak membuat profil lagi", "terhapus1", false, buat("pengguna/terhapus1", profil("terhapus1")));
  uji("akun lain tetap bisa membuat profil", "baru1", true, buat("pengguna/baru1", profil("baru1")));
  uji("penandanya tidak bisa dibaca pemiliknya", "terhapus1", false, baca("akunDihapus/terhapus1"));
  uji("penandanya tidak bisa dihapus pemiliknya", "terhapus1", false, hapus("akunDihapus/terhapus1"));
}

// ---------------------------------------------------------------------------------------------
// Vektor tautan lewat penulisan klien non-admin (dan admin): meet.tautan, pertemuan.linkRekaman, materi.url

{
  const { vektor, sumber } = muatVektorTautan();
  const sing = (url) => JSON.stringify(url).slice(0, 90);
  test(`redteam: vektor tautan memuat sedikitnya 30 butir (${sumber})`, () => {
    if (vektor.length < 30) throw new Error(`hanya ${vektor.length} vektor`);
  });
  for (const x of vektor) {
    const harap = x.valid;
    const nama = (kolom, aktor) => `vektor tautan ${x.jenis} (${kolom}): ${harap ? "sah" : "tidak sah"} ${sing(x.url)}`;
    if (x.jenis === "meet") {
      for (const a of ["fasilitator", "admin"]) {
        serangan(nama("meet.tautan", a), a, harap, ubah(P(ID.utama, "meet/A_pk_1"), { tautan: x.url, diperbarui: stempel(), diperbaruiOleh: uidIsi(a) }));
      }
    } else if (x.jenis === "rekaman") {
      for (const a of ["fasilitator", "admin"]) {
        serangan(nama("pertemuan.linkRekaman", a), a, harap, ubah(P(ID.utama, "pertemuan/A_pk_1"), { linkRekaman: x.url, diperbarui: stempel(), diperbaruiOleh: uidIsi(a) }));
      }
    } else if (x.jenis === "materi") {
      serangan(nama("materi.url", "tentor"), "tentor", harap, buat(P(ID.utama, "materi/A_pu_1_3"), materiTautan({ pertemuanId: "A_pu_1", uid: "tentorApu", url: x.url })));
    }
  }
}
