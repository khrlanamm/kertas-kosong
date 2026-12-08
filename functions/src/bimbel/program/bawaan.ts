import {
  BATAS,
  MAPEL_BAWAAN,
  POIN_BAWAAN,
  awalHariWibMs,
  geserTanggal,
  pendaftaranTersimpan,
  tanggalWibValid,
  type JenisProgram,
  type PertanyaanPendaftaran,
} from "../skema.js";

/**
 * Nilai awal dokumen program dan penyusun perubahan `salin` (kontrak 4.1, 8.3, A-33).
 * Modul MURNI: tanpa Firebase dan tanpa jam global; jam disuntik lewat parameter. Semua waktu berupa milidetik
 * (pengendali mengubahnya ke Timestamp saat menulis).
 */

export type DokumenProgram = Record<string, unknown>;

export const MS_HARI = 86_400_000;

/** Batas atas `Timestamp` Firestore (9999-12-31T23:59:59.999Z); waktu di atas ini membuat penulisan gagal. */
export const WAKTU_MAKS_MS = 253_402_300_799_999;

export const PESAN_SALINAN_TERLALU_JAUH = "Tanggal mulai fase 1 yang baru terlalu jauh dari tanggal program sumber.";

/** Lama jendela pendaftaran peserta pada program baru (meniru `buatProgram` lama: sekarang sampai 14 hari lagi). */
export const HARI_PENDAFTARAN_BAWAAN = 14;

const adalahObjek = (v: unknown): v is Record<string, unknown> => typeof v === "object" && v !== null && !Array.isArray(v);

/** Pertanyaan peserta bawaan program bimbel baru (A-165). Admin boleh mengubah atau menghapusnya. */
export const PERTANYAAN_MOTIVASI: Readonly<PertanyaanPendaftaran> = {
  id: "motivasi",
  label: "Surat motivasi",
  keterangan: "Ceritakan mengapa kamu ingin ikut program ini.",
  jenis: "teks",
  wajib: true,
  banyak: false,
  opsi: [],
  maks: BATAS.pendaftaranTeksMaks,
  tampilJika: null,
  ilustrasi: null,
};

/**
 * Pengaturan pendaftaran per peran yang masih kosong tetapi berbentuk sah (kontrak 4.1). `jenjang` kosong: pendaftaran peran itu
 * tertutup sampai admin memilihnya (A-164). Seminar memakai bentuk yang sama; hanya `peserta` yang dipakai.
 */
export function pendaftaranKosong(): DokumenProgram {
  const staf = () => ({ buka: null, tutup: null, kuota: null, info: "", pertanyaan: [], jenjang: [] });
  return { peserta: { info: "", pertanyaan: [], jenjang: [] }, tentor: staf(), fasilitator: staf() };
}

/**
 * Isi awal dokumen program baru. Meniru `buatProgram` lama (buka sekarang, tutup 14 hari lagi, seleksi `manual` untuk
 * bimbel dan `otomatis` untuk seminar, kelas A dan B untuk bimbel, kolom seminar kosong) dan untuk bimbel ditambah
 * tujuh mapel UTBK, poin bawaan, `tampilNama` `singkat`, pertanyaan peserta "Surat motivasi", panduan kosong, fase kosong,
 * `konsultasi` false (A-117), dan `pertemuanDibuat` false. Kuota bimbel `null` (kontrak: 1..300 hanya wajib saat terbit; 0 tidak sah di dokumen
 * bimbel), kuota seminar 0 (tanpa batas, perilaku lama). Judul kosong: pemanggil wajib mengisinya. Penghitung 0.
 * `dibuat` dan `diperbarui` hanya pengisi supaya dokumen bisa diperiksa; pengendali menulis jam server.
 */
export function nilaiAwalProgram(jenis: JenisProgram, sekarangMs: number): DokumenProgram {
  const bimbel = jenis === "bimbel";
  const dasar: DokumenProgram = {
    jenis,
    judul: "",
    deskripsi: "",
    status: "draf",
    uji: false,
    buka: sekarangMs,
    tutup: sekarangMs + HARI_PENDAFTARAN_BAWAAN * MS_HARI,
    kuota: bimbel ? null : 0,
    seleksi: bimbel ? "manual" : "otomatis",
    jumlahPendaftar: 0,
    jumlahTentor: 0,
    jumlahFasilitator: 0,
    waktuAcara: "",
    tempat: "",
    pendaftaran: pendaftaranKosong(),
    kelas: bimbel ? ["A", "B"] : [],
    dibuat: sekarangMs,
    diperbarui: sekarangMs,
  };
  if (!bimbel) return dasar;
  const pendaftaran = pendaftaranKosong();
  (pendaftaran.peserta as DokumenProgram).pertanyaan = [{ ...PERTANYAAN_MOTIVASI, opsi: [] }];
  return {
    ...dasar,
    pendaftaran,
    mapel: MAPEL_BAWAAN.map((m) => ({ ...m })),
    fase: [],
    berakhir: null,
    panduan: { peserta: "", tentor: "", fasilitator: "" },
    poin: { ...POIN_BAWAAN },
    tampilNama: "singkat",
    konsultasi: false,
    pertemuanDibuat: false,
  };
}

/** Salinan dalam data polos; Timestamp (objek ber-`toMillis`) diubah ke milidetik. */
function polosKeMs(v: unknown): unknown {
  if (Array.isArray(v)) return v.map(polosKeMs);
  if (adalahObjek(v)) {
    if (typeof (v as { toMillis?: unknown }).toMillis === "function") return (v as unknown as { toMillis: () => number }).toMillis();
    return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, polosKeMs(x)]));
  }
  return v;
}

/** `kode` hanya ada bila masukan pemanggil yang salah (`invalid-argument`); selain itu galatnya prasyarat sumber (`failed-precondition`). */
export type HasilSusunSalinan =
  | { ok: true; perubahan: DokumenProgram; selisihHari: number }
  | { ok: false; galat: string; kode?: "invalid-argument" };

/**
 * Susun `perubahan` untuk program salinan dari dokumen sumber (kontrak 8.3 `salin`, A-33). Menyalin deskripsi, kelas,
 * mapel, fase, kuota, seleksi, konfigurasi pendaftaran SEMUA peran, poin, tampilNama, konsultasi (A-117), dan panduan. Semua tanggal (fase,
 * buka dan tutup semua peran, berakhir) digeser sebesar selisih hari kalender antara `fase[0].mulai` sumber dan
 * `mulaiFase1Baru`; waktu digeser `selisih hari x 86400000 ms` (jam dinding WIB tetap karena Indonesia tanpa DST).
 * `berakhir` yang kosong di sumber tidak disalin (nilai bawaan dihitung dari fase baru). Penghitung, orang, materi,
 * tautan, dan absen tidak ikut. Hasilnya diperiksa lagi oleh `periksaProgram` (tanpa `lama`).
 */
export function susunPerubahanSalinan(sumber: Readonly<DokumenProgram>, judul: string, mulaiFase1Baru: string): HasilSusunSalinan {
  const gagal = (galat: string, kode?: "invalid-argument"): HasilSusunSalinan => (kode === undefined ? { ok: false, galat } : { ok: false, galat, kode });
  if (!tanggalWibValid(mulaiFase1Baru)) return gagal("Tanggal mulai fase 1 yang baru tidak sah.");
  const polos = polosKeMs(sumber) as DokumenProgram;
  const fase = polos.fase;
  if (!Array.isArray(fase) || fase.length === 0) {
    return gagal("Program sumber belum punya fase, jadi tanggalnya tidak bisa digeser.");
  }
  const pertama: unknown = fase[0];
  if (!adalahObjek(pertama) || !tanggalWibValid(pertama.mulai)) return gagal("Tanggal mulai fase 1 program sumber tidak sah.");

  const selisihHari = Math.round((awalHariWibMs(mulaiFase1Baru) - awalHariWibMs(pertama.mulai)) / MS_HARI);
  const geserMs = selisihHari * MS_HARI;
  let melewatiJangkauan = false;
  const geserWaktu = (v: unknown): unknown => {
    if (typeof v !== "number") return v;
    const baru = v + geserMs;
    if (baru < 0 || baru > WAKTU_MAKS_MS) melewatiJangkauan = true;
    return baru;
  };

  const faseBaru: DokumenProgram[] = [];
  for (const f of fase as unknown[]) {
    if (!adalahObjek(f) || !tanggalWibValid(f.mulai) || !tanggalWibValid(f.selesai)) {
      return gagal("Program sumber memuat fase dengan tanggal yang tidak sah.");
    }
    const mulai = geserTanggal(f.mulai, selisihHari);
    const selesai = geserTanggal(f.selesai, selisihHari);
    if (!tanggalWibValid(mulai) || !tanggalWibValid(selesai)) melewatiJangkauan = true;
    faseBaru.push({ no: f.no, nama: f.nama, mulai, selesai });
  }

  const perubahan: DokumenProgram = { judul, fase: faseBaru };
  for (const k of ["deskripsi", "kelas", "mapel", "kuota", "seleksi", "panduan", "poin", "tampilNama", "konsultasi"] as const) {
    if (polos[k] !== undefined) perubahan[k] = polos[k];
  }
  // Templat nomor sertifikat ikut, tetapi sakelar "bisa dibuka" selalu mati di program baru (A-150).
  const sertifikat = polos.sertifikat;
  if (adalahObjek(sertifikat) && typeof sertifikat.templatNomor === "string") {
    perubahan.sertifikat = { templatNomor: sertifikat.templatNomor, terbuka: false };
  }
  for (const k of ["buka", "tutup"] as const) {
    if (polos[k] !== undefined) perubahan[k] = geserWaktu(polos[k]);
  }
  if (typeof polos.berakhir === "number") perubahan.berakhir = geserWaktu(polos.berakhir);

  if (polos.pendaftaran !== undefined) {
    const pendaftaran = pendaftaranTersimpan(polos.pendaftaran);
    if (!adalahObjek(pendaftaran)) {
      perubahan.pendaftaran = pendaftaran;
    } else {
      const salinan: DokumenProgram = {};
      for (const [peran, nilai] of Object.entries(pendaftaran)) {
        if (!adalahObjek(nilai)) {
          salinan[peran] = nilai;
          continue;
        }
        const peran_: DokumenProgram = { ...nilai };
        for (const k of ["buka", "tutup"] as const) if (peran_[k] !== undefined) peran_[k] = geserWaktu(peran_[k]);
        salinan[peran] = peran_;
      }
      perubahan.pendaftaran = salinan;
    }
  }
  if (melewatiJangkauan) return gagal(PESAN_SALINAN_TERLALU_JAUH, "invalid-argument");
  return { ok: true, perubahan, selisihHari };
}
