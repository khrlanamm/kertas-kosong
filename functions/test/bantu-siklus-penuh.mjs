// Pembantu tes siklus penuh program bimbel (test/alur-bimbel-siklus-penuh.test.mjs): pembaca galat, isi formulir pendaftaran
// palsu (@contoh.id), dan pemindai seluruh emulator (pola redteam di alur-bimbel-kaskade.test.mjs).

const S = await import("../lib/bimbel/skema.js");

export const MENIT = 60_000;
export const JAM = 60 * MENIT;
export const HARI = 24 * JAM;

/**
 * `{code, message, details}` galat sebuah janji, atau null bila berhasil. Kode tanpa awalan `functions/`; akhiran ` [400]` yang
 * ditambahkan SDK web ke pesan galat callable dibuang supaya pesan bisa dibandingkan persis dengan kontrak.
 */
export async function galat(janji) {
  try {
    await janji;
    return null;
  } catch (e) {
    return {
      code: String(e.code ?? "").replace(/^functions\//, ""),
      message: String(e.message ?? "").replace(/ \[\d{3}\]$/, ""),
      details: e.details,
    };
  }
}

// ---------------------------------------------------------------------------------------------
// Isi formulir pendaftaran
// ---------------------------------------------------------------------------------------------

const tahunIni = new Date().getUTCFullYear();
/** Tanggal lahir yang selalu berusia tepat `usia` tahun (lahir 1 Januari). */
export const lahirUsia = (usia) => `${tahunIni - usia}-01-01`;

const MOTIVASI = "Saya ingin belajar bersama dan bertumbuh di program ini. ".repeat(3);

export function dataPeserta(nama, lebih = {}) {
  return {
    nama,
    sekolah: "SMA Contoh 1",
    kelas: "Kelas XII",
    kota: "Kota Contoh",
    noHp: "081234567890",
    alamat: "Jalan Contoh Nomor 1, Kota Contoh",
    minat: [{ kampus: "Universitas Contoh", jurusan: "Teknik Contoh" }],
    tanggalLahir: lahirUsia(20),
    eligibleSnbp: "tidak",
    nomorSnbp: "",
    motivasi: MOTIVASI,
    setuju: { data: true, rekaman: true, kontrak: true, versi: S.VERSI_KEBIJAKAN },
    ...lebih,
  };
}

export const WALI = { nama: "Ibu Contoh", noHp: "081298765432", hubungan: "Ibu" };

/** Peserta 16 tahun dengan wali dan dua persetujuan wali (kontrak 8.1, A-05). */
export const dataPesertaAnak = (nama, lebih = {}) =>
  dataPeserta(nama, {
    tanggalLahir: lahirUsia(16),
    wali: WALI,
    setuju: { data: true, rekaman: true, kontrak: true, versi: S.VERSI_KEBIJAKAN, waliRekaman: true, waliFoto: true },
    ...lebih,
  });

export function dataStaf(nama, lebih = {}) {
  return {
    nama,
    noHp: "081211112222",
    alamat: "Jalan Contoh Nomor 2, Kota Contoh",
    kota: "Kota Contoh",
    kampus: "Universitas Contoh",
    jurusan: "Matematika",
    angkatan: "2023",
    pilihanMapel: ["pu", "pk"],
    pengalaman: "Pernah mengajar privat dua tahun.",
    kesanggupan: true,
    setuju: { data: true, rekaman: true, tampilTim: true, versi: S.VERSI_KEBIJAKAN },
    ...lebih,
  };
}

const JPEG = [0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46, 0x00, 0x01];
/** Foto JPEG palsu `n` byte (tanda tangan sah); `isi` membedakan dua foto yang berukuran sama. */
export function fotoJpeg(isi = 0, n = 2048) {
  const b = Buffer.alloc(n, isi);
  Buffer.from(JPEG).copy(b);
  return { tipe: "image/jpeg", base64: b.toString("base64") };
}

// ---------------------------------------------------------------------------------------------
// Pemindai seluruh emulator
// ---------------------------------------------------------------------------------------------

/** Semua pasangan [jalurKolom, nilaiTeks] dalam nilai dokumen (rekursif; larik memakai `[i]`; kunci peta ikut diperiksa). */
function* aplatkan(nilai, jalur = "") {
  if (nilai === null || nilai === undefined) return;
  if (typeof nilai === "string") {
    yield [jalur, nilai];
    return;
  }
  if (Array.isArray(nilai)) {
    for (const [i, x] of nilai.entries()) yield* aplatkan(x, `${jalur}[${i}]`);
    return;
  }
  if (typeof nilai === "object") {
    if (typeof nilai.path === "string" && nilai.firestore !== undefined) {
      yield [jalur, nilai.path];
      return;
    }
    for (const [k, v] of Object.entries(nilai)) {
      const sub = jalur === "" ? k : `${jalur}.${k}`;
      yield [sub, k];
      yield* aplatkan(v, sub);
    }
  }
}

/** Kunjungi SETIAP dokumen Firestore (semua koleksi dan subkoleksi, termasuk dokumen hilang yang masih punya subkoleksi). */
async function telusuriSemua(dbA, kunjungi) {
  const telusuri = async (kol) => {
    for (const ref of await kol.listDocuments()) {
      const snap = await ref.get();
      await kunjungi(ref, snap);
      for (const sub of await ref.listCollections()) await telusuri(sub);
    }
  };
  for (const kol of await dbA.listCollections()) await telusuri(kol);
}

/** Pindai SELURUH Firestore mencari teks `cari` di jalur, kunci, atau nilai teks. Hasil: `[{jalur, kolom}]`. */
export async function pindaiFirestore(dbA, cari) {
  const hasil = [];
  await telusuriSemua(dbA, (ref, snap) => {
    if (ref.path.includes(cari)) hasil.push({ jalur: ref.path, kolom: "(id)" });
    if (snap.exists) {
      for (const [kolom, teks] of aplatkan(snap.data())) if (teks.includes(cari)) hasil.push({ jalur: ref.path, kolom });
    }
  });
  return hasil;
}

/** Pindai SEMUA objek Storage (nama dan metadata). */
export async function pindaiStorage(bucket, cari) {
  const hasil = [];
  const [berkas] = await bucket.getFiles();
  for (const b of berkas) {
    if (b.name.includes(cari)) hasil.push({ jalur: b.name, kolom: "(nama berkas)" });
    else if (JSON.stringify(b.metadata ?? {}).includes(cari)) hasil.push({ jalur: b.name, kolom: "(metadata)" });
  }
  return hasil;
}

/**
 * Jejak pelaku di dokumen MILIK ORANG LAIN yang menurut kontrak boleh tersisa (inventaris bagian 12, baris jejak pelaku;
 * A-56). Sama dengan daftar putih di alur-bimbel-kaskade.test.mjs.
 */
export const DAFTAR_PUTIH = [
  { pola: /^program\/[^/]+\/absen\/[^/]+$/, kolom: "bonusOlehUid" },
  { pola: /^program\/[^/]+\/absen\/[^/]+$/, kolom: "manualOlehUid" },
  { pola: /^program\/[^/]+\/abstrak\/[^/]+$/, kolom: "ditinjauOlehUid" },
  { pola: /^program\/[^/]+\/pendaftar\/[^/]+$/, kolom: "diputuskanOleh" },
  { pola: /^program\/[^/]+$/, kolom: "dibuatOleh" },
  { pola: /^program\/[^/]+$/, kolom: "diperbaruiOleh" },
];
export const diizinkan = (h, tambahan = []) => [...DAFTAR_PUTIH, ...tambahan].some((w) => w.pola.test(h.jalur) && w.kolom === h.kolom);

/** Potret seluruh Firestore: `{jalur: isi JSON}` (dokumen hilang yang masih punya subkoleksi tercatat sebagai null). */
export async function potretFirestore(dbA) {
  const hasil = {};
  await telusuriSemua(dbA, (ref, snap) => {
    hasil[ref.path] = snap.exists ? JSON.stringify(snap.data()) : null;
  });
  return hasil;
}

/** Jumlah dokumen tiap koleksi AKAR (dokumen hilang yang masih punya subkoleksi ikut terhitung, jadi yatim tidak lolos). */
export async function hitungAkar(dbA) {
  const hasil = {};
  for (const kol of await dbA.listCollections()) {
    const n = (await kol.listDocuments()).length;
    if (n > 0) hasil[kol.id] = n;
  }
  return hasil;
}

/** Semua jalur dokumen di bawah satu dokumen (rekursif), terurut. Dokumen itu sendiri tidak termasuk. */
export async function jalurDiBawah(refDok) {
  const hasil = [];
  const telusuri = async (ref) => {
    for (const kol of await ref.listCollections()) {
      for (const anak of await kol.listDocuments()) {
        hasil.push(anak.path);
        await telusuri(anak);
      }
    }
  };
  await telusuri(refDok);
  return hasil.sort();
}

/** Nama semua berkas Storage berawalan `awalan`, terurut. */
export const berkasDi = async (bucket, awalan) => (await bucket.getFiles(awalan === undefined ? {} : { prefix: awalan }))[0].map((b) => b.name).sort();
