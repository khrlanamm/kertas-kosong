// Pembantu bersama tes rules program bimbel (Firestore dan Storage).
// Diturunkan dari kontrak docs/program-bimbel.md versi 1.1 (bagian 2, 3, 4, 6, 7, 13), bukan dari berkas rules.
//
// Rules bisa diganti lewat variabel lingkungan (untuk uji mutasi):
//   RULES_FIRESTORE  jalur berkas rules Firestore (bawaan ../../firestore.rules)
//   RULES_STORAGE    jalur berkas rules Storage   (bawaan ../../storage.rules)
import { existsSync, readFileSync } from "node:fs";
import { resolve } from "node:path";
import { initializeTestEnvironment } from "@firebase/rules-unit-testing";
import { doc, serverTimestamp, setDoc, Timestamp } from "firebase/firestore";

import { profilLengkap } from "./bantu-profil.mjs";
export const PROYEK = "demo-kertas-kosong";

/** Program-program di data uji. */
export const ID = {
  utama: "prog1", // bimbel terbit, berjalan, Konsultasi Jurusan dibuka (konsultasi: true)
  lain: "prog2", // bimbel terbit lain (anggota program lain ada di sini), Konsultasi Jurusan ditutup (konsultasi: false)
  selesai: "progSelesai", // status selesai
  lewat: "progLewat", // terbit tetapi `berakhir` sudah lewat
  draf: "progDraf", // draf, hanya admin yang membaca
  dihapus: "progDihapus", // sedang dihapus, hanya admin yang membaca
};

/** Slot: tentor ada di A_pu dan B_pu, fasilitator di A_pk dan B_pk (kontrak bagian 4.5). */
export const SLOT = {
  A_pu: { kelas: "A", mapel: "pu", tentor: ["tentorApu"], fasilitator: [] },
  A_pk: { kelas: "A", mapel: "pk", tentor: [], fasilitator: ["fasA"] },
  B_pu: { kelas: "B", mapel: "pu", tentor: ["tentorBpu"], fasilitator: [] },
  B_pk: { kelas: "B", mapel: "pk", tentor: [], fasilitator: ["fasB"] },
};

export const slotDari = (pertemuanId) => pertemuanId.split("_").slice(0, 2).join("_");
export const tentorSlot = (uid, pertemuanId) => (SLOT[slotDari(pertemuanId)]?.tentor ?? []).includes(uid);
export const fasilitatorSlot = (uid, pertemuanId) => (SLOT[slotDari(pertemuanId)]?.fasilitator ?? []).includes(uid);
export const stafSlot = (uid, pertemuanId) => tentorSlot(uid, pertemuanId) || fasilitatorSlot(uid, pertemuanId);

/**
 * Aktor di matriks bagian 6. `uid` null = tamu.
 * Konsultasi Jurusan (`alumni`, A-117) memakai program keanggotaan: anggota diterima program utama (peserta, tentor,
 * fasilitator, termasuk *Lain) membaca; peserta program lain diterima di program yang menutup Konsultasi Jurusan;
 * akun sah bukan anggota diterima di program selesai yang tidak punya kolom `konsultasi`.
 */
export const AKTOR = {
  tamu: { uid: null, label: "tamu" },
  sandiBelum: { uid: "sandi1", label: "akun sandi belum verifikasi", terverifikasi: false },
  sahBukanAnggota: { uid: "sah1", label: "akun sah bukan anggota" },
  peserta: { uid: "pesertaA", label: "peserta program ini" },
  pesertaLain: { uid: "pesertaP2", label: "peserta program lain" },
  menunggu: { uid: "menunggu1", label: "pendaftar menunggu" },
  tentor: { uid: "tentorApu", label: "tentor slot ini" },
  tentorLain: { uid: "tentorBpu", label: "tentor slot lain" },
  fasilitator: { uid: "fasA", label: "fasilitator mapel ini" },
  fasilitatorLain: { uid: "fasB", label: "fasilitator lain" },
  admin: { uid: "admin1", label: "admin" },
};
export const LABEL = Object.fromEntries(Object.entries(AKTOR).map(([k, v]) => [k, v.label]));

const gunakanBerkas = (nilai, bawaan) => (nilai ? resolve(nilai) : new URL(bawaan, import.meta.url));
const rulesFirestore = () => readFileSync(gunakanBerkas(process.env.RULES_FIRESTORE, "../../firestore.rules"), "utf8");
const rulesStorage = () => readFileSync(gunakanBerkas(process.env.RULES_STORAGE, "../../storage.rules"), "utf8");

/** Buat lingkungan uji. `storage: true` menambahkan emulator Storage. */
export async function buatLingkungan({ storage = false } = {}) {
  const [hostFs, portFs] = process.env.FIRESTORE_EMULATOR_HOST.split(":");
  const konfig = { projectId: PROYEK, firestore: { rules: rulesFirestore(), host: hostFs, port: Number(portFs) } };
  if (storage) {
    const alamat = process.env.FIREBASE_STORAGE_EMULATOR_HOST ?? "127.0.0.1:9199";
    const [hostSt, portSt] = alamat.split(":");
    konfig.storage = { rules: rulesStorage(), host: hostSt, port: Number(portSt) };
  }
  return initializeTestEnvironment(konfig);
}

const tokenUntuk = (uid, { emailVerified = true } = {}) => ({ email: `${uid}@contoh.id`, email_verified: emailVerified });

/** Firestore terautentikasi dengan email palsu @contoh.id dan token email_verified sesuai. */
export const sebagai = (env, uid, opsi = {}) => env.authenticatedContext(uid, tokenUntuk(uid, opsi)).firestore();
export const tamu = (env) => env.unauthenticatedContext().firestore();
/** Firestore untuk satu kunci di `AKTOR`. */
export const dbAktor = (env, kunci) => {
  const a = AKTOR[kunci];
  return a.uid === null ? tamu(env) : sebagai(env, a.uid, { emailVerified: a.terverifikasi !== false });
};
/** Storage untuk satu kunci di `AKTOR`. */
export const storageAktor = (env, kunci) => {
  const a = AKTOR[kunci];
  return a.uid === null
    ? env.unauthenticatedContext().storage()
    : env.authenticatedContext(a.uid, tokenUntuk(a.uid, { emailVerified: a.terverifikasi !== false })).storage();
};

// ---------------------------------------------------------------------------------------------
// Data seed

const HARI = 86_400_000;
const sekarang = () => Date.now();
const waktu = (selisihMs) => Timestamp.fromMillis(sekarang() + selisihMs);

function dokumenPengguna() {
  const profil = profilLengkap("sma", { nama: "Contoh Satu" });
  const uids = ["sandi1", "sah1", "pesertaA", "pesertaP2", "menunggu1", "tentorApu", "tentorBpu", "fasA", "fasB", "tentorBeku", "tentorMenunggu"];
  const hasil = uids.map((uid) => [`pengguna/${uid}`, { ...profil, email: `${uid}@contoh.id`, peran: "siswa" }]);
  hasil.push(["pengguna/admin1", { ...profil, email: "admin1@contoh.id", peran: "admin" }]);
  // Penanda foto milik server (A-162): satu profil sudah punya, dipakai untuk membuktikan klien tidak bisa mencabutnya.
  hasil.find(([jalur]) => jalur === "pengguna/pesertaA")[1].adaFoto = true;
  // Profil bentuk lama (sebelum A-160): pemiliknya harus bisa menyimpan bentuk baru sambil menghapus kunci lama.
  hasil.push(["pengguna/lama1", { nama: "Contoh Lama", email: "lama1@contoh.id", peran: "siswa", sekolah: "SMA Contoh", kelas: "Kelas XII", kota: "Gresik", wali: { nama: "Ibu" }, eligibleSnbp: "ya", nomorSnbp: "1", setujuData: true }]);
  return hasil;
}

function dokumenKeanggotaan() {
  const k = (uid, programId, peran, status, kelas, mapel = []) => [
    `keanggotaan/${uid}`,
    { uid, programId, peran, status, kelas, mapel, nama: "Contoh Satu", dibuat: waktu(-HARI), diperbarui: waktu(-HARI) },
  ];
  return [
    k("sandi1", ID.utama, "peserta", "diterima", "A"),
    k("sah1", ID.selesai, "peserta", "diterima", "A"),
    k("pesertaA", ID.utama, "peserta", "diterima", "A"),
    k("pesertaP2", ID.lain, "peserta", "diterima", "A"),
    k("menunggu1", ID.utama, "peserta", "menunggu", null),
    k("tentorApu", ID.utama, "tentor", "diterima", null, ["pu"]),
    k("tentorBpu", ID.utama, "tentor", "diterima", null, ["pu"]),
    k("fasA", ID.utama, "fasilitator", "diterima", null, ["pk"]),
    k("fasB", ID.utama, "fasilitator", "diterima", null, ["pk"]),
    k("tentorBeku", ID.selesai, "tentor", "diterima", null, ["pu"]),
    k("tentorMenunggu", ID.utama, "tentor", "menunggu", null, ["pu"]),
  ];
}

const soalContoh = (status, penulisUid, programId) => ({
  mapel: "pu",
  tipe: "pg",
  teks: "Contoh soal penalaran umum.",
  opsi: [
    { id: "A", teks: "Satu" },
    { id: "B", teks: "Dua" },
  ],
  kunci: "A",
  pembahasan: "Pembahasan contoh.",
  status,
  penulisUid,
  penulisNama: "Tentor Contoh",
  programId,
  catatanAdmin: "",
  dibuat: waktu(-HARI),
  diperbarui: waktu(-HARI),
});

function dokumenProgram(pid, { status, berakhirMs, jenis = "bimbel", slotLengkap = false, konsultasi }) {
  const d = [];
  d.push([
    `program/${pid}`,
    {
      jenis,
      judul: `Program ${pid}`,
      status,
      kelas: ["A", "B"],
      mapel: [{ id: "pu", nama: "Penalaran Umum", singkatan: "PU" }, { id: "pk", nama: "Pengetahuan Kuantitatif", singkatan: "PK" }],
      berakhir: berakhirMs === null ? null : waktu(berakhirMs),
      jumlahPendaftar: 0,
      ...(konsultasi === undefined ? {} : { konsultasi }),
      dibuat: waktu(-30 * HARI),
      diperbarui: waktu(-HARI),
    },
  ]);
  const kelas = slotLengkap ? ["A", "B"] : ["A"];
  const fase = slotLengkap ? [1, 2] : [1];
  for (const k of kelas) {
    for (const m of ["pu", "pk"]) {
      const id = `${k}_${m}`;
      const s = SLOT[id];
      d.push([
        `program/${pid}/slot/${id}`,
        {
          kelas: k,
          mapel: m,
          tentor: s.tentor.map((uid) => ({ uid, nama: "Tentor Contoh" })),
          tentorUid: [...s.tentor],
          fasilitator: s.fasilitator.map((uid) => ({ uid, nama: "Fasilitator Contoh" })),
          fasilitatorUid: [...s.fasilitator],
          diperbarui: waktu(-HARI),
        },
      ]);
      for (const f of fase) {
        d.push([
          `program/${pid}/pertemuan/${id}_${f}`,
          {
            kelas: k,
            mapel: m,
            fase: f,
            judul: `${id} fase ${f}`,
            mulai: waktu(HARI * f),
            selesai: waktu(HARI * f + 3_600_000),
            linkRekaman: "",
            catatan: "",
            absenDibuka: false,
            absenSampai: null,
            bukaKe: 0,
            dibuat: waktu(-HARI),
            diperbarui: waktu(-HARI),
            diperbaruiOleh: null,
          },
        ]);
      }
    }
  }
  return d;
}

/** Akun yang sudah punya `bacaanKabar/{uid}` di data uji (A-130); akun lain membuatnya sendiri. */
export const BACAAN_KABAR_ADA = ["pesertaA", "sah1", "admin1"];

/** Kabar (A-130) sesuai SPEK_DOKUMEN.kabar: info, atau formulir satu pertanyaan pilihan. */
function kabarSeed(status, { formulir = false } = {}) {
  const t = waktu(-HARI);
  return {
    judul: "Kabar contoh",
    isi: "Isi kabar contoh.",
    jenis: formulir ? "formulir" : "info",
    popup: false,
    mulai: t,
    sampai: null,
    status,
    sasaran: { peran: [], kelas: [] },
    formulir: formulir
      ? {
          pertanyaan: [
            { id: "status", label: "Status", keterangan: "", jenis: "pilihan", wajib: true, banyak: false, opsi: [{ id: "ya", label: "Ya" }, { id: "tidak", label: "Tidak" }], maks: null, tampilJika: null },
          ],
          syaratSertifikat: false,
        }
      : null,
    sumber: "admin",
    rujukan: null,
    jumlahJawaban: formulir ? 8 : 0,
    dibuat: t,
    diperbarui: t,
    terbitPada: status === "draf" ? null : t,
  };
}

/** Status baca kabar sah yang ditulis klien (A-130): `diperbarui` = request.time. */
export const bacaanBaru = (ubahan = {}) => ({
  terakhirDilihat: Timestamp.fromMillis(Date.now() - 60_000),
  dikonfirmasi: ["prog1/k-terbit", "_/u-terbit"],
  diperbarui: serverTimestamp(),
  ...ubahan,
});

/**
 * Sertifikat (A-149): satu per akun yang punya dokumen milik sendiri, beserta `verifikasi` dan `berkasSertifikat`-nya.
 * Kode 12 karakter Crockford base32 (`SERT` + 8 digit).
 */
export const KODE_SERTIFIKAT = Object.fromEntries(
  ["sandi1", "sah1", "pesertaA", "pesertaP2", "menunggu1", "tentorApu", "tentorBpu", "fasA", "fasB"].map((uid, i) => [uid, `SERT${String(i + 1).padStart(8, "0")}`]),
);

function sertifikatSeed(uid) {
  const t = waktu(-HARI);
  const s = {
    uid,
    programId: uid === "pesertaP2" ? ID.lain : ID.utama,
    judulProgram: "Bimbel contoh",
    peran: uid.startsWith("tentor") ? "tentor" : uid.startsWith("fas") ? "fasilitator" : "peserta",
    kelas: null,
    nama: "Contoh Satu",
    nomor: `${KODE_SERTIFIKAT[uid].slice(-3)}/KK/2027`,
    peranLabel: "Peserta",
    keterangan: "",
    periode: "1 Februari 2027 sampai 30 April 2027",
    terbit: "2027-05-03",
    status: "aktif",
    alasanCabut: null,
    dicabutPada: null,
    adaBerkas: true,
    syaratTerpenuhi: null,
    dibuat: t,
    diperbarui: t,
  };
  const v = { nomor: s.nomor, nama: s.nama, peranLabel: s.peranLabel, judulProgram: s.judulProgram, periode: s.periode, keterangan: s.keterangan, terbit: s.terbit, status: s.status, dicabutPada: null };
  const kode = KODE_SERTIFIKAT[uid];
  return [
    [`sertifikat/${kode}`, s],
    [`verifikasi/${kode}`, v],
    [`berkasSertifikat/${kode}`, { url: "https://contoh.id/sertifikat.pdf", diperbarui: t }],
  ];
}

/** Dokumen `alumni` di data uji. */
export const ALUMNI = { berfoto: "alm01", tanpaFoto: "alm02" };

/** URL unduhan bertoken (bentuk Firebase Storage) untuk berkas foto alumni. */
export const urlFotoAlumni = (fotoPath) =>
  `https://firebasestorage.googleapis.com/v0/b/demo-kertas-kosong.appspot.com/o/${encodeURIComponent(fotoPath)}?alt=media&token=00000000-0000-4000-8000-000000000000`;

/** Isi alumni tanpa stempel waktu dan pelaku (kontrak SPEK_DOKUMEN.alumni). */
const isiAlumni = (id, foto) => {
  const fotoPath = foto ? `alumni/${id}/foto-1.jpg` : null;
  return {
    nama: "Rina Kartika",
    kampus: "Universitas Gadjah Mada",
    fakultas: foto ? "Fakultas Teknik" : "",
    jurusan: "Teknik Sipil dan Lingkungan",
    prodi: foto ? "Teknik Sipil" : "",
    noWa: "081234567890",
    email: foto ? "rina@contoh.id" : "",
    instagram: foto ? "rina.kartika" : "",
    tiktok: "",
    label: foto ? "Alumni Bimbel 2024" : "",
    konselor: foto,
    fotoPath,
    fotoUrl: fotoPath === null ? null : urlFotoAlumni(fotoPath),
  };
};

const alumniSeed = (id, foto) => ({
  ...isiAlumni(id, foto),
  setuju: waktu(-2 * HARI),
  setujuOleh: "admin1",
  dibuat: waktu(-2 * HARI),
  diperbarui: waktu(-HARI),
  diperbaruiOleh: "admin1",
});

/** Semua dokumen seed sebagai pasangan [jalur, data]. */
export function dokumenSeed() {
  const d = [...dokumenPengguna(), ...dokumenKeanggotaan()];

  d.push(...dokumenProgram(ID.utama, { status: "terbit", berakhirMs: 200 * HARI, slotLengkap: true, konsultasi: true }));
  d.push(...dokumenProgram(ID.lain, { status: "terbit", berakhirMs: 200 * HARI, konsultasi: false }));
  d.push(...dokumenProgram(ID.selesai, { status: "selesai", berakhirMs: -3 * HARI }));
  d.push(...dokumenProgram(ID.lewat, { status: "terbit", berakhirMs: -2 * HARI }));
  d.push([`program/${ID.draf}`, { jenis: "bimbel", judul: "Draf", status: "draf", berakhir: null, dibuat: waktu(-HARI), diperbarui: waktu(-HARI) }]);
  d.push([`program/${ID.dihapus}`, { jenis: "bimbel", judul: "Dihapus", status: "dihapus", berakhir: null, dibuat: waktu(-HARI), diperbarui: waktu(-HARI) }]);

  // Pendaftar program utama: satu per aktor, dan pendaftar program lain.
  const pendaftar = (pid, uid, peran, status, kelas) => [
    `program/${pid}/pendaftar/${uid}`,
    {
      uid,
      email: `${uid}@contoh.id`,
      programId: pid,
      jenis: "bimbel",
      peran,
      data: { nama: "Contoh Satu" },
      fotoPath: `foto/${pid}/${uid}/formal`,
      status,
      kelas,
      catatanAdmin: "",
      dibuat: waktu(-HARI),
      diperbarui: waktu(-HARI),
    },
  ];
  d.push(
    pendaftar(ID.utama, "sandi1", "peserta", "diterima", "A"),
    pendaftar(ID.utama, "sah1", "peserta", "ditolak", null),
    pendaftar(ID.utama, "pesertaA", "peserta", "diterima", "A"),
    pendaftar(ID.utama, "menunggu1", "peserta", "menunggu", null),
    pendaftar(ID.utama, "tentorApu", "tentor", "diterima", null),
    pendaftar(ID.utama, "tentorBpu", "tentor", "diterima", null),
    pendaftar(ID.utama, "fasA", "fasilitator", "diterima", null),
    pendaftar(ID.utama, "fasB", "fasilitator", "diterima", null),
    pendaftar(ID.lain, "pesertaP2", "peserta", "diterima", "A"),
  );
  d.push([`program/${ID.utama}/catatanInternal/pesertaA`, { uid: "pesertaA", teks: "Catatan seleksi contoh.", diperbarui: waktu(-HARI) }]);

  // Meet, materi, absen, skor, koreksi, abstrak, rahasia, coba.
  const meet = (pid, id) => [`program/${pid}/meet/${id}`, { tautan: "https://meet.google.com/abc-defg-hij", diperbarui: waktu(-HARI), diperbaruiOleh: null }];
  const materi = (pid, id, pertemuanId, penulisUid) => [
    `program/${pid}/materi/${id}`,
    { pertemuanId, jenis: "tautan", judul: "Materi contoh", url: "https://contoh.id/materi", penulisUid, dibuat: waktu(-HARI), diperbarui: waktu(-HARI) },
  ];
  d.push(meet(ID.utama, "A_pu_1"), meet(ID.utama, "A_pk_1"), meet(ID.utama, "B_pk_1"));
  d.push(meet(ID.lain, "A_pu_1"), meet(ID.selesai, "A_pk_1"), meet(ID.lewat, "A_pk_1"));
  d.push(materi(ID.utama, "A_pu_1_1", "A_pu_1", "tentorApu"));
  // Penulis yang sudah tidak jadi tentor slot A_pu (tentorBpu hanya di B_pu).
  d.push(materi(ID.utama, "A_pu_1_2", "A_pu_1", "tentorBpu"));
  d.push(materi(ID.selesai, "A_pu_1_1", "A_pu_1", "tentorApu"));
  d.push(materi(ID.lewat, "A_pu_1_1", "A_pu_1", "tentorApu"));

  d.push([
    `program/${ID.utama}/absen/A_pu_1_pesertaA`,
    {
      uid: "pesertaA",
      programId: ID.utama,
      pertemuanId: "A_pu_1",
      mapel: "pu",
      fase: 1,
      kelasAsal: "A",
      kelasPertemuan: "A",
      lintasKelas: false,
      waktu: waktu(-3_600_000),
      poinDasar: 10,
      poinBonus: 0,
    },
  ]);
  d.push([
    `program/${ID.utama}/skor/pesertaA`,
    { uid: "pesertaA", nama: "Peserta C.", kelas: "A", poin: 10, hadir: 1, lintas: 0, bonus: 0, abstrak: 0, koreksi: 0, diperbarui: waktu(-HARI) },
  ]);
  for (const uid of ["sandi1", "sah1", "pesertaA", "menunggu1", "tentorApu", "tentorBpu", "fasA", "fasB"]) {
    d.push([`program/${ID.utama}/koreksi/k-${uid}`, { uid, delta: 5, alasan: "Koreksi contoh", olehUid: "admin1", waktu: waktu(-HARI) }]);
  }
  d.push([`program/${ID.lain}/koreksi/k-pesertaP2`, { uid: "pesertaP2", delta: 5, alasan: "Koreksi contoh", olehUid: "admin1", waktu: waktu(-HARI) }]);
  // Kampanye poin dan hadiahnya: dokumen hadiah berid `{idKampanye}_{uid}`, satu per aktor seperti koreksi.
  const kampanye = (pid) => [
    `program/${pid}/kampanye/kam-1`,
    { judul: "Juara Tryout", keterangan: "Catatan panitia", status: "aktif", sumber: null, jumlahPenerima: 1, totalPoin: 5, dibuat: waktu(-HARI), dibuatOlehUid: "admin1", diperbarui: waktu(-HARI), diperbaruiOlehUid: "admin1" },
  ];
  const hadiah = (pid, uid) => [
    `program/${pid}/hadiah/kam-1_${uid}`,
    { uid, kampanyeId: "kam-1", judul: "Juara Tryout", catatan: "Peringkat 1", poin: 5, olehUid: "admin1", waktu: waktu(-HARI), diperbarui: waktu(-HARI) },
  ];
  d.push(kampanye(ID.utama), kampanye(ID.lain));
  for (const uid of ["sandi1", "sah1", "pesertaA", "menunggu1", "tentorApu", "tentorBpu", "fasA", "fasB"]) d.push(hadiah(ID.utama, uid));
  d.push(hadiah(ID.lain, "pesertaP2"));
  for (const pertemuanId of ["A_pu_1", "A_pk_1"]) {
    d.push([
      `program/${ID.utama}/abstrak/${pertemuanId}_pesertaA`,
      {
        uid: "pesertaA",
        pertemuanId,
        teks: "Abstrak contoh ".repeat(10),
        tautan: "",
        status: "diajukan",
        catatan: "",
        poin: 0,
        dibuat: waktu(-HARI),
        ditinjauOlehUid: null,
        ditinjauPada: null,
      },
    ]);
  }
  d.push([`program/${ID.utama}/pertemuan/A_pu_1/rahasia/kunci`, { kunci: "00".repeat(32), bukaKe: 1, periodeDetik: 60, dibuat: waktu(-HARI) }]);
  // Rahasia absen seminar (`program/{pid}/rahasia/kunci`). Rules tidak melihat jenis program, jadi cukup disemai di program utama.
  d.push([
    `program/${ID.utama}/rahasia/kunci`,
    { kunci: "00".repeat(32), bukaKe: 1, periodeDetik: 60, dibuka: true, absenSampai: waktu(HARI), dibuat: waktu(-HARI) },
  ]);
  d.push([
    `program/${ID.utama}/pertemuan/A_pu_1/coba/pesertaA`,
    { uid: "pesertaA", bukaKe: 1, gagalBeruntun: 0, totalTebakan: 0, jumlahKunci: 0, sampai: null, terakhir: null },
  ]);

  // Bank soal.
  d.push(
    ["bank_soal/b-tentorApu-draf", soalContoh("draf", "tentorApu", ID.utama)],
    ["bank_soal/b-tentorApu-diajukan", soalContoh("diajukan", "tentorApu", ID.utama)],
    ["bank_soal/b-tentorApu-revisi", soalContoh("perlu_revisi", "tentorApu", ID.utama)],
    ["bank_soal/b-tentorApu-disetujui", soalContoh("disetujui", "tentorApu", ID.utama)],
    ["bank_soal/b-tentorBpu-draf", soalContoh("draf", "tentorBpu", ID.utama)],
    ["bank_soal/b-tentorMenunggu-draf", soalContoh("draf", "tentorMenunggu", ID.utama)],
    ["bank_soal/b-tentorBeku-draf", soalContoh("draf", "tentorBeku", ID.selesai)],
  );

  // Kabar (A-130): kabar program terbit, draf, ditarik di program utama dan satu terbit di program lain; kabar umum yang sama;
  // jawaban formulir satu per aktor (seperti hadiah); status baca kabar milik pesertaA, sah1, dan admin1.
  for (const [id, status] of [["k-terbit", "terbit"], ["k-draf", "draf"], ["k-ditarik", "ditarik"]]) {
    d.push([`program/${ID.utama}/kabar/${id}`, kabarSeed(status, { formulir: id === "k-terbit" })]);
    d.push([`kabar/${id.replace("k-", "u-")}`, kabarSeed(status)]);
  }
  d.push([`program/${ID.lain}/kabar/k-terbit`, kabarSeed("terbit")]);
  const jawaban = (pid, uid) => [
    `program/${pid}/jawaban/k-terbit_${uid}`,
    { uid, kabarId: "k-terbit", isian: { status: { pilihan: ["ya"] } }, dikirim: waktu(-HARI), diperbarui: waktu(-HARI) },
  ];
  for (const uid of ["sandi1", "sah1", "pesertaA", "menunggu1", "tentorApu", "tentorBpu", "fasA", "fasB"]) d.push(jawaban(ID.utama, uid));
  d.push(jawaban(ID.lain, "pesertaP2"));
  for (const uid of BACAAN_KABAR_ADA) d.push([`bacaanKabar/${uid}`, { terakhirDilihat: waktu(-HARI), dikonfirmasi: ["prog1/k-terbit"], diperbarui: waktu(-HARI) }]);

  // Sertifikat (A-149): satu per akun pemilik beserta verifikasi publik dan tautan berkasnya.
  for (const uid of Object.keys(KODE_SERTIFIKAT)) d.push(...sertifikatSeed(uid));

  // Direktori Konsultasi Jurusan (global): satu dengan foto, satu tanpa foto.
  d.push([`alumni/${ALUMNI.berfoto}`, alumniSeed(ALUMNI.berfoto, true)]);
  d.push([`alumni/${ALUMNI.tanpaFoto}`, alumniSeed(ALUMNI.tanpaFoto, false)]);

  // Tryout (tidak berubah: hanya admin menyentuh soal dan stimulus).
  d.push(["ujian/u1", { judul: "Tryout contoh", status: "terbit" }]);
  d.push(["ujian/u1/soal/s1", { subtesId: "pu", urutan: 1, tipe: "pg", teks: "Soal contoh", opsi: [{ id: "A", teks: "Satu" }], kunci: "A" }]);
  d.push(["ujian/u1/stimulus/st1", { subtesId: "pu", judul: "Bacaan", teks: "Teks bacaan contoh" }]);
  d.push(["ujian/u1/olahan/skor", { versi: "v1", keadaan: "pratinjau", skor: [{ uid: "pesertaA", nama: "Contoh", rata: 500 }] }]);
  return d;
}

/** Kosongkan Firestore lalu isi dengan data seed (rules dimatikan selama seed). */
export async function semai(env) {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (konteks) => {
    const db = konteks.firestore();
    await Promise.all(dokumenSeed().map(([jalur, data]) => setDoc(doc(db, jalur), data)));
  });
}

// ---------------------------------------------------------------------------------------------
// Pembuat dokumen yang sah untuk penulisan klien

export const stempel = () => serverTimestamp();

export const materiTautan = ({ pertemuanId, uid, url = "https://contoh.id/materi", judul = "Materi contoh" }) => ({
  pertemuanId,
  jenis: "tautan",
  judul,
  url,
  penulisUid: uid,
  dibuat: serverTimestamp(),
  diperbarui: serverTimestamp(),
});

export const materiBerkas = ({ pid = ID.utama, pertemuanId, uid, n, ekstensi = "pdf", judul = "Berkas contoh" }) => ({
  pertemuanId,
  jenis: "berkas",
  judul,
  path: `materi/${pid}/${pertemuanId}/${pertemuanId}_${n}.${ekstensi}`,
  nama: `berkas.${ekstensi}`,
  tipe: "application/pdf",
  ukuran: 1024,
  penulisUid: uid,
  dibuat: serverTimestamp(),
  diperbarui: serverTimestamp(),
});

export const materiCatatan = ({ pertemuanId, uid, teks = "Catatan tentor contoh.", judul = "Catatan contoh" }) => ({
  pertemuanId,
  jenis: "catatan",
  judul,
  teks,
  penulisUid: uid,
  dibuat: serverTimestamp(),
  diperbarui: serverTimestamp(),
});

/** Dokumen alumni baru yang sah untuk ditulis `uid` di `alumni/{id}` (stempel = request.time, pelaku = uid). */
export const alumniBaru = ({ id, uid, foto = true }) => ({
  ...isiAlumni(id, foto),
  setuju: serverTimestamp(),
  setujuOleh: uid,
  dibuat: serverTimestamp(),
  diperbarui: serverTimestamp(),
  diperbaruiOleh: uid,
});

export const soalBaru = ({ uid, programId = ID.utama, mapel = "pu", status = "draf" }) => ({
  mapel,
  tipe: "pg",
  teks: "Soal baru dari tentor.",
  opsi: [
    { id: "A", teks: "Satu" },
    { id: "B", teks: "Dua" },
  ],
  kunci: "A",
  pembahasan: "Pembahasan baru.",
  status,
  penulisUid: uid,
  penulisNama: "Tentor Contoh",
  programId,
  dibuat: serverTimestamp(),
  diperbarui: serverTimestamp(),
});

// ---------------------------------------------------------------------------------------------
// Vektor tautan

/** Teks https dengan panjang total tepat `n` karakter. */
export const tautanPanjang = (awalan, n) => awalan + "a".repeat(n - awalan.length);

const v = (jenis, valid, url) => ({ jenis, valid, url });

/** Daftar sendiri (cadangan bila fixtures/bimbel/vektor-tautan.json belum ada). Diturunkan dari kontrak bagian 3 dan 13. */
export function vektorSendiri() {
  return [
    // Meet: host meet.google.com, zoom.us, *.zoom.us
    v("meet", true, "https://meet.google.com/abc-defg-hij"),
    v("meet", true, "https://meet.google.com/lookup/abc123"),
    v("meet", true, "https://zoom.us/j/123456789"),
    v("meet", true, "https://us02web.zoom.us/j/123456789?pwd=abc"),
    v("meet", true, "https://sub.zoom.us/my/contoh"),
    v("meet", true, tautanPanjang("https://meet.google.com/", 500)),
    v("meet", false, tautanPanjang("https://meet.google.com/", 501)),
    v("meet", false, "http://meet.google.com/abc-defg-hij"),
    v("meet", false, "javascript:alert(1)"),
    v("meet", false, "data:text/html,<script>alert(1)</script>"),
    v("meet", false, "https://meet.google.com.evil.com/abc"),
    v("meet", false, "https://meet.google.com@evil.com/abc"),
    v("meet", false, "https://evilzoom.us/j/1"),
    v("meet", false, "https://x.zoom.us.evil.com/j/1"),
    v("meet", false, "https://xn--zoom-9d0a.us/j/1"),
    v("meet", false, "https://xn--e1afmkfd.zoom.us/j/1"),
    v("meet", false, "https://meet.google.com/abc\u0000def"),
    v("meet", false, "https://meet.google.com/abc\ndef"),
    v("meet", false, "https://meet.google.com/abc\tdef"),
    v("meet", false, "https://meet.google.com/abc def"),
    v("meet", false, "https://MEET.GOOGLE.COM/abc-defg-hij"),
    v("meet", false, "https://meet.google.com:8443/abc"),
    v("meet", false, "https://meet.google.com./abc"),
    v("meet", false, "https://meet.google.com%2eevil.com/abc"),
    v("meet", false, "https://drive.google.com/file/d/1/view"),
    v("meet", false, "https://www.youtube.com/watch?v=abc"),
    v("meet", false, "https://google.com/abc"),
    v("meet", false, "ftp://meet.google.com/abc"),
    v("meet", false, "//meet.google.com/abc"),
    v("meet", false, "meet.google.com/abc-defg-hij"),
    // Rekaman: drive.google.com, youtube.com, www.youtube.com, youtu.be, zoom.us/rec/...; menolak host Meet
    v("rekaman", true, "https://drive.google.com/file/d/1abcDEF/view"),
    v("rekaman", true, "https://youtube.com/watch?v=abc123"),
    v("rekaman", true, "https://www.youtube.com/watch?v=abc123"),
    v("rekaman", true, "https://youtu.be/abc123"),
    v("rekaman", true, "https://zoom.us/rec/share/abc123"),
    v("rekaman", true, ""),
    v("rekaman", true, tautanPanjang("https://youtu.be/", 500)),
    v("rekaman", false, tautanPanjang("https://youtu.be/", 501)),
    v("rekaman", false, "https://meet.google.com/abc-defg-hij"),
    v("rekaman", false, "https://zoom.us/j/123456789"),
    v("rekaman", false, "http://youtu.be/abc123"),
    v("rekaman", false, "https://youtu.be.evil.com/abc"),
    v("rekaman", false, "https://evilyoutu.be/abc"),
    v("rekaman", false, "https://youtube.com@evil.com/watch?v=abc"),
    v("rekaman", false, "https://m.youtube.com/watch?v=abc"),
    v("rekaman", false, "https://music.youtube.com/watch?v=abc"),
    v("rekaman", false, "https://xn--youtu-9ua.be/abc"),
    v("rekaman", false, "javascript:alert(1)"),
    v("rekaman", false, "data:text/html,<script>alert(1)</script>"),
    v("rekaman", false, "https://youtu.be/abc\u0000def"),
    v("rekaman", false, "https://youtu.be/abc\ndef"),
    v("rekaman", false, "https://youtu.be/abc def"),
    v("rekaman", false, "https://YOUTU.BE/abc123"),
    v("rekaman", false, "https://youtu.be:8443/abc123"),
    v("rekaman", false, "https://youtu.be./abc123"),
    v("rekaman", false, "https://youtu%2ebe.evil.com/abc"),
    // Materi: https apa saja tanpa kredensial, <= 500, bukan tautan rapat (A-222; rekaman Zoom boleh)
    v("materi", true, "https://contoh.id/materi.pdf"),
    v("materi", true, "https://zoom.us/rec/share/abc123"),
    v("materi", false, "https://meet.google.com/abc-defg-hij"),
    v("materi", false, "https://zoom.us/j/123456789"),
    v("materi", false, "https://sub.zoom.us/my/contoh"),
    v("materi", true, "https://drive.google.com/drive/folders/1abc"),
    v("materi", true, tautanPanjang("https://contoh.id/", 500)),
    v("materi", false, tautanPanjang("https://contoh.id/", 501)),
    v("materi", false, "http://contoh.id/materi.pdf"),
    v("materi", false, "javascript:alert(1)"),
    v("materi", false, "data:text/html,<script>alert(1)</script>"),
    v("materi", false, "ftp://contoh.id/materi.pdf"),
    v("materi", false, "https://admin:rahasia@contoh.id/materi.pdf"),
    v("materi", false, "https://admin@contoh.id/materi.pdf"),
    v("materi", false, "https://contoh.id/materi\u0000.pdf"),
    v("materi", false, "https://contoh.id/mat\neri.pdf"),
  ];
}

/** Muat fixtures/bimbel/vektor-tautan.json bila ada; gabungkan dengan daftar sendiri. Mengembalikan {vektor, sumber}. */
export function muatVektorTautan() {
  const kandidat = [
    new URL("./fixtures/bimbel/vektor-tautan.json", import.meta.url),
    new URL("../../fixtures/bimbel/vektor-tautan.json", import.meta.url),
  ];
  const sendiri = vektorSendiri();
  const berkas = kandidat.find((k) => existsSync(k));
  if (!berkas) return { vektor: sendiri, sumber: "daftar sendiri" };
  const mentah = JSON.parse(readFileSync(berkas, "utf8"));
  const daftar = Array.isArray(mentah) ? mentah : (mentah.vektor ?? mentah.data ?? []);
  const kunci = (x) => `${x.jenis}|${x.url}`;
  const peta = new Map(sendiri.map((x) => [kunci(x), x]));
  for (const x of daftar) peta.set(kunci(x), { jenis: x.jenis, valid: Boolean(x.valid), url: x.url }); // berkas fixture menang
  return { vektor: [...peta.values()], sumber: `fixture + daftar sendiri (${daftar.length} butir fixture)` };
}
