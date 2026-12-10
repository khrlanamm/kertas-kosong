// Penyemaian data uji beban lewat Admin SDK: akun, program uji, pertemuan dengan absen terbuka, keanggotaan,
// pendaftar, dan tryout khusus program. Semua yang dibuat dicatat lebih dulu di manifest, supaya pembersihan
// tetap bisa berjalan walau proses berhenti di tengah.
import { randomBytes, randomInt } from "node:crypto";
import { mkdirSync, readFileSync, renameSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { getAuth } from "firebase-admin/auth";
import { getFirestore, Timestamp } from "firebase-admin/firestore";

const S = await import("../../lib/bimbel/skema.js");

const MENIT = 60_000;
const HARI = 24 * 60 * MENIT;
export const PERIODE_DETIK = 60;
export const POIN_HADIR = 10;
export const PENANDA = "uji-beban";

const ts = (ms) => Timestamp.fromMillis(ms);

// ---------------------------------------------------------------------------------------------
// Manifest
// ---------------------------------------------------------------------------------------------

/** Id jalan: `beban-YYYYMMDD-HHMMSS` (jam lokal), sekaligus id program dan awalan id tryout. */
export function idJalan(sekarang = new Date()) {
  const d = (n) => String(n).padStart(2, "0");
  return `beban-${sekarang.getFullYear()}${d(sekarang.getMonth() + 1)}${d(sekarang.getDate())}-${d(sekarang.getHours())}${d(sekarang.getMinutes())}${d(sekarang.getSeconds())}`;
}

export const emailAkun = (runId, i) => `${runId}-${String(i + 1).padStart(3, "0")}@example.com`;

/**
 * Catatan semua yang dibuat satu jalan. Isi: `{runId, target, proyek, dibuat, programId, ujian[], akun[{email, uid?}],
 * dibersihkan}`. Tanpa sandi dan tanpa data pribadi. Disimpan atomik (tulis berkas sementara lalu rename).
 */
export class Manifest {
  constructor(berkas, isi) {
    this.berkas = berkas;
    this.isi = isi;
  }

  static baru(folder, { runId, target, proyek }) {
    mkdirSync(folder, { recursive: true });
    const m = new Manifest(join(folder, `${runId}.json`), {
      runId,
      target,
      proyek,
      dibuat: new Date().toISOString(),
      programId: null,
      ujian: [],
      akun: [],
      dibersihkan: null,
    });
    m.simpan();
    return m;
  }

  static muat(berkas) {
    return new Manifest(berkas, JSON.parse(readFileSync(berkas, "utf8")));
  }

  simpan() {
    const sementara = `${this.berkas}.tmp`;
    writeFileSync(sementara, `${JSON.stringify(this.isi, null, 2)}\n`);
    renameSync(sementara, this.berkas);
  }
}

// ---------------------------------------------------------------------------------------------
// Fixture (bentuk dokumen yang sudah lolos skema)
// ---------------------------------------------------------------------------------------------

function dariFixture(nilai) {
  if (Array.isArray(nilai)) return nilai.map(dariFixture);
  if (nilai !== null && typeof nilai === "object") {
    const kunci = Object.keys(nilai);
    if (kunci.length === 1 && kunci[0] === "_t") return Timestamp.fromDate(new Date(nilai._t));
    return Object.fromEntries(kunci.map((k) => [k, dariFixture(nilai[k])]));
  }
  return nilai;
}

function fixture(berkas, nama) {
  const isi = JSON.parse(readFileSync(new URL(`../../test/fixtures/bimbel/${berkas}.json`, import.meta.url), "utf8"));
  const butir = isi.sah.find((x) => x.nama === nama);
  if (!butir) throw new Error(`Fixture ${berkas}/${nama} tidak ada`);
  return dariFixture(butir.data);
}

/** Tolak dokumen yang tidak lolos skema kontrak sebelum ditulis (terutama penting di produksi). */
function wajibSah(jenis, data, id) {
  const galat = S.periksaBentukDokumen(jenis, data, id);
  if (galat.length > 0) throw new Error(`Dokumen ${jenis} ${id ?? ""} tidak sah: ${galat.join("; ")}`);
}

// ---------------------------------------------------------------------------------------------
// Akun
// ---------------------------------------------------------------------------------------------

/**
 * Buat `jumlah` akun Auth (email terverifikasi, sandi acak yang hanya ada di memori) dengan profil `pengguna`.
 * Kelas bergantian A dan B. Mengembalikan `[{indeks, uid, email, sandi, nama, kelas}]`.
 */
export async function buatAkun(ling, manifest, jumlah, { log = () => {} } = {}) {
  const auth = getAuth(ling.appAdmin);
  const db = getFirestore(ling.appAdmin);
  const akun = new Array(jumlah);
  for (let awal = 0; awal < jumlah; awal += 10) {
    await Promise.all(
      Array.from({ length: Math.min(10, jumlah - awal) }, async (_, k) => {
        const i = awal + k;
        const email = emailAkun(manifest.isi.runId, i);
        const catatan = { email };
        manifest.isi.akun.push(catatan);
        manifest.simpan();
        const nama = `Uji Beban ${String(i + 1).padStart(3, "0")}`;
        const sandi = randomBytes(18).toString("base64url");
        const u = await auth.createUser({ email, password: sandi, emailVerified: true, displayName: nama });
        catatan.uid = u.uid;
        manifest.simpan();
        await db.doc(`pengguna/${u.uid}`).set({
          nama,
          email,
          peran: "siswa",
          noHp: "080000000000",
          instagram: "uji.beban",
          jenisKelamin: "perempuan",
          tanggalLahir: "2005-01-15",
          provinsi: "Jawa Timur",
          kota: "Uji Beban",
          alamat: "Uji Beban",
          kodePos: "00000",
          jenjang: "sma",
          sekolah: "Uji Beban",
          kelas: "XII",
          minat: [{ kampus: "Uji Beban", jurusan: "Uji Beban" }],
          setujuData: true,
          versiPersetujuan: S.VERSI_KEBIJAKAN,
          dibuat: ts(Date.now()),
          diperbarui: ts(Date.now()),
        });
        akun[i] = { indeks: i, uid: u.uid, email, sandi, nama, kelas: i % 2 === 0 ? "A" : "B" };
      }),
    );
    log(`akun dibuat: ${Math.min(awal + 10, jumlah)}/${jumlah}`);
  }
  return akun;
}

// ---------------------------------------------------------------------------------------------
// Program, pertemuan, keanggotaan, pendaftar
// ---------------------------------------------------------------------------------------------

/** Tanggal WIB `YYYY-MM-DD` untuk hari ini + `selisihHari`. */
function tanggalWib(selisihHari) {
  return new Date(Date.now() + 7 * 60 * MENIT + selisihHari * HARI).toISOString().slice(0, 10);
}

/** Dokumen program uji: draf (tidak tampil di daftar program), pendaftaran sudah tutup, fase berjalan hari ini. */
function dokProgram(runId) {
  const n = Date.now();
  const dasar = fixture("program", "bimbel lengkap 7 mapel 2 kelas 3 fase");
  const lalu = { buka: ts(n - 3 * HARI), tutup: ts(n - 2 * HARI) };
  const fase = [
    { no: 1, nama: "Fase 1", mulai: tanggalWib(-3), selesai: tanggalWib(10) },
    { no: 2, nama: "Fase 2", mulai: tanggalWib(11), selesai: tanggalWib(24) },
    { no: 3, nama: "Fase 3", mulai: tanggalWib(25), selesai: tanggalWib(38) },
  ];
  const berakhir = S.batasBerakhirMinimalMs(fase[2].selesai, dasar.poin.abstrakHari) + HARI;
  return {
    ...dasar,
    judul: `[UJI] Beban ${runId}`,
    deskripsi: "Data uji beban sementara. Dihapus otomatis sesudah uji.",
    status: "draf",
    uji: true,
    ...lalu,
    pendaftaran: {
      peserta: dasar.pendaftaran.peserta,
      tentor: { ...dasar.pendaftaran.tentor, ...lalu },
      fasilitator: { ...dasar.pendaftaran.fasilitator, ...lalu },
    },
    fase,
    berakhir: ts(berakhir),
    poin: { ...dasar.poin, hadir: POIN_HADIR, lintasKelas: 0, kodeDetik: PERIODE_DETIK },
    dibuatOleh: PENANDA,
    diperbaruiOleh: PENANDA,
    dibuat: ts(n),
    diperbarui: ts(n),
  };
}

/** Pertemuan fase 1 yang sedang berlangsung dengan absen terbuka satu jam lagi (`bukaKe` 1). */
function dokPertemuan(id) {
  const n = Date.now();
  const u = S.uraiIdPertemuan(id);
  return {
    ...fixture("pertemuan", "absen terbuka"),
    kelas: u.kelas,
    mapel: u.mapel,
    fase: u.fase,
    judul: "Pertemuan uji beban",
    mulai: ts(n - 10 * MENIT),
    selesai: ts(n + 110 * MENIT),
    absenDibuka: true,
    absenSampai: ts(n + 60 * MENIT),
    bukaKe: 1,
    dibuat: ts(n),
    diperbarui: ts(n),
    diperbaruiOleh: null,
  };
}

/** Tulis daftar `[jalur, data]` dalam batch berisi paling banyak 400 dokumen. */
async function tulisSemua(db, daftar) {
  for (let i = 0; i < daftar.length; i += 400) {
    const batch = db.batch();
    for (const [jalur, data] of daftar.slice(i, i + 400)) batch.set(db.doc(jalur), data);
    await batch.commit();
  }
}

/**
 * Semai program uji dan pertemuan `pertemuanIds` (semua absen terbuka, rahasia acak per pertemuan), lalu terima
 * semua akun sebagai peserta berkelas (keanggotaan dan pendaftar). Mengembalikan `{programId, rahasia: {id: hex}}`.
 */
export async function semaiProgram(ling, manifest, akun, pertemuanIds) {
  const db = getFirestore(ling.appAdmin);
  const P = manifest.isi.runId;
  const program = dokProgram(P);
  wajibSah("program", program, P);
  manifest.isi.programId = P;
  manifest.simpan();

  const daftar = [[`program/${P}`, program]];
  const rahasia = {};
  for (const id of pertemuanIds) {
    const p = dokPertemuan(id);
    wajibSah("pertemuan", p, id);
    rahasia[id] = randomBytes(32).toString("hex");
    const kunci = { kunci: rahasia[id], bukaKe: 1, periodeDetik: PERIODE_DETIK, dibuat: ts(Date.now()) };
    wajibSah("rahasiaKunci", kunci);
    daftar.push([`program/${P}/pertemuan/${id}`, p], [`program/${P}/pertemuan/${id}/rahasia/kunci`, kunci]);
  }

  const dasarAnggota = fixture("keanggotaan", "peserta diterima berkelas");
  const dasarPendaftar = fixture("pendaftar", "peserta dewasa gap year, diterima berkelas");
  const n = ts(Date.now());
  for (const a of akun) {
    const anggota = { ...dasarAnggota, uid: a.uid, programId: P, kelas: a.kelas, nama: a.nama, dibuat: n, diperbarui: n };
    const pendaftar = {
      ...dasarPendaftar,
      uid: a.uid,
      email: a.email,
      programId: P,
      kelas: a.kelas,
      fotoPath: `foto/${P}/${a.uid}/formal`,
      data: { ...dasarPendaftar.data, nama: a.nama },
      catatanAdmin: "",
      dibuat: n,
      diperbarui: n,
      diputuskanOleh: PENANDA,
      diputuskanPada: n,
    };
    if (a.indeks === 0) {
      wajibSah("keanggotaan", anggota, a.uid);
      wajibSah("pendaftar", pendaftar, a.uid);
    }
    daftar.push([`keanggotaan/${a.uid}`, anggota], [`program/${P}/pendaftar/${a.uid}`, pendaftar]);
  }
  await tulisSemua(db, daftar);
  return { programId: P, rahasia };
}

// ---------------------------------------------------------------------------------------------
// Tryout
// ---------------------------------------------------------------------------------------------

const OPSI = ["a", "b", "c", "d", "e"];

/**
 * Semai tryout khusus program: dua subtes berurutan (`s1`, `s2`), masing-masing `jumlahSoal` soal PG dengan kunci acak.
 * `buka` dan `tutup` dipasang jauh di depan; skenario mengatur jadwal sebenarnya sesaat sebelum mulai.
 * Mengembalikan `{ujianId, kunci: {soalId: opsi}}`.
 */
export async function semaiTryout(ling, manifest, { ujianId, programId, jumlahSoal, durasiS1Detik }) {
  const db = getFirestore(ling.appAdmin);
  manifest.isi.ujian.push(ujianId);
  manifest.simpan();
  const n = Date.now();
  const daftar = [
    [
      `ujian/${ujianId}`,
      {
        judul: `[UJI] Beban ${ujianId}`,
        deskripsi: "Tryout uji beban sementara. Dihapus otomatis sesudah uji.",
        status: "terbit",
        buka: ts(n + 30 * HARI),
        tutup: ts(n + 31 * HARI),
        subtes: [
          { id: "s1", nama: "Subtes 1", singkatan: "S1", durasiDetik: durasiS1Detik },
          // Sengaja panjang: batas subtes 2 terpotong `tutup`, jadi semua peserta habis waktunya bersamaan.
          { id: "s2", nama: "Subtes 2", singkatan: "S2", durasiDetik: 3 * 3600 },
        ],
        programId,
        pengaturan: {
          acakSoal: true,
          acakOpsi: true,
          urutanBebas: false,
          tampilkanHasil: "segera",
          tampilkanPembahasan: false,
          pengawasan: { aktif: true, batasPelanggaran: 0, layarPenuh: false },
        },
        jumlahSoal: { s1: jumlahSoal, s2: jumlahSoal },
        dibuatOleh: PENANDA,
        dibuat: ts(n),
        diperbarui: ts(n),
      },
    ],
  ];
  const kunci = {};
  for (const subtesId of ["s1", "s2"]) {
    for (let i = 1; i <= jumlahSoal; i++) {
      const id = `${subtesId}-${String(i).padStart(2, "0")}`;
      kunci[id] = OPSI[randomInt(OPSI.length)];
      daftar.push([
        `ujian/${ujianId}/soal/${id}`,
        {
          subtesId,
          urutan: i,
          tipe: "pg",
          teks: `Soal uji beban ${id}`,
          opsi: OPSI.map((o) => ({ id: o, teks: `Opsi ${o.toUpperCase()}` })),
          kunci: kunci[id],
          pembahasan: "",
        },
      ]);
    }
  }
  await tulisSemua(db, daftar);
  return { ujianId, kunci };
}

/** Pasang jadwal tryout (milidetik). */
export async function aturJadwalTryout(ling, ujianId, bukaMs, tutupMs) {
  await getFirestore(ling.appAdmin).doc(`ujian/${ujianId}`).update({ buka: ts(bukaMs), tutup: ts(tutupMs), diperbarui: ts(Date.now()) });
}
