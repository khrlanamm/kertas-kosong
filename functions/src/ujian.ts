import { getFirestore, Timestamp, FieldValue, type Transaction, type DocumentReference } from "firebase-admin/firestore";
import { HttpsError, onCall, type CallableRequest } from "firebase-functions/v2/https";
import { idDokumen, wajibTerverifikasi } from "./akses.js";
import { acakDaftar, acakSoal, ATURAN_ISIAN, jawabanBenar, nilaiSubtes, type Soal } from "./penilaian.js";
import { instansi } from "./profil.js";

const db = () => getFirestore();

interface Subtes {
  id: string;
  nama: string;
  singkatan?: string;
  durasiDetik: number;
}

export interface Ujian {
  judul: string;
  status: "draf" | "terbit";
  buka: Timestamp;
  tutup: Timestamp;
  subtes: Subtes[];
  /** Jika diisi, hanya peserta yang diterima di program ini yang bisa mengerjakan. */
  programId?: string | null;
  pengaturan?: {
    acakSoal?: boolean;
    acakOpsi?: boolean;
    urutanBebas?: boolean;
    tampilkanHasil?: "segera" | "setelahTutup";
    tampilkanPembahasan?: boolean;
    /** Kosong = `bobot` (tryout sebelum A-189). */
    metodeSkor?: "irt" | "bobot";
    pengawasan?: { aktif?: boolean; batasPelanggaran?: number; layarPenuh?: boolean };
  };
}

interface Pengguna {
  nama: string;
  email: string;
  peran: "siswa" | "admin";
  /** Kolom profil per jenjang (A-160); asal instansi dibaca lewat `instansi`. */
  jenjang?: string;
  sekolah?: string;
  s1?: unknown;
  s2?: unknown;
}

export interface Pengerjaan {
  uid: string;
  ujianId: string;
  subtesId: string;
  mulai: Timestamp;
  batas: Timestamp;
  soalIds: string[];
  opsiUrutan: Record<string, string[]>;
  jawaban: Record<string, unknown>;
  ragu: Record<string, boolean>;
  selesai: boolean;
  uji?: boolean;
  pelanggaran?: number;
  /** Jumlah pelanggaran saat admin membuka ulang subtes ini. Hitungan menuju batas dimulai lagi dari nol (A-220). */
  pelanggaranAwal?: number;
  /** Cara membaca jawaban isian, lihat `ATURAN_ISIAN`. Kosong pada pengerjaan sebelum A-221. */
  aturanIsian?: number;
  jejak?: string[];
}

export type HasilSesi = { benar: number; jumlah: number; kosong?: number; skor?: number; pelanggaran?: number };

export interface Sesi {
  uid: string;
  ujianId: string;
  nama: string;
  sekolah: string;
  status: "berlangsung" | "selesai";
  subtesAktif: string | null;
  subtesSelesai: string[];
  hasil: Record<string, HasilSesi>;
  /** Pelanggaran per subtes. Terpisah dari `hasil`, yang kosong sampai hasil boleh dilihat peserta. */
  pelanggaranSubtes?: Record<string, number>;
  uji: boolean;
}

/** Tindakan admin saat peserta mengalami kendala. */
const AKSI_PENGERJAAN = ["tambahWaktu", "bukaUlang", "ulangAwal"] as const;
type AksiPengerjaan = (typeof AKSI_PENGERJAAN)[number];

/** Waktu tenggang untuk jawaban yang tersimpan tepat saat waktu habis. */
export const TENGGANG_MS = 5_000;

export function wajibMasuk(req: CallableRequest): string {
  if (!req.auth) throw new HttpsError("unauthenticated", "Silakan masuk terlebih dahulu.");
  return req.auth.uid;
}

async function ambilPengguna(uid: string): Promise<Pengguna> {
  const snap = await db().doc(`pengguna/${uid}`).get();
  if (!snap.exists) throw new HttpsError("failed-precondition", "Lengkapi profil terlebih dahulu.");
  return snap.data() as Pengguna;
}

export async function wajibAdmin(uid: string): Promise<Pengguna> {
  const pengguna = await ambilPengguna(uid);
  if (pengguna.peran !== "admin") throw new HttpsError("permission-denied", "Hanya admin yang boleh melakukan ini.");
  return pengguna;
}

function refSesi(ujianId: string, uid: string) {
  return db().doc(`sesi/${ujianId}_${uid}`);
}

function soalSubtes(ujianId: string, subtesId: string) {
  return db().collection(`ujian/${ujianId}/soal`).where("subtesId", "==", subtesId);
}

function urutkanSoal(soal: Soal[]): Soal[] {
  return [...soal].sort((a, b) => (a.urutan ?? 0) - (b.urutan ?? 0));
}

export function bacaSoal(snap: FirebaseFirestore.QuerySnapshot): Soal[] {
  return urutkanSoal(snap.docs.map((d) => ({ ...(d.data() as Omit<Soal, "id">), id: d.id })));
}

/**
 * Soal yang dikirim ke peserta: tanpa kunci dan pembahasan, opsi sesuai urutan acak peserta. Opsi yang ditambah admin sesudah
 * peserta mulai belum punya urutan, jadi ditaruh paling akhir (A-227).
 */
function soalUntukPeserta(soal: Soal, urutanOpsi?: string[]) {
  const opsi = soal.opsi ?? [];
  const opsiTerurut = urutanOpsi
    ? [
        ...urutanOpsi.map((id) => opsi.find((o) => o.id === id)).filter((o): o is NonNullable<typeof o> => !!o),
        ...opsi.filter((o) => !urutanOpsi.includes(o.id)),
      ]
    : opsi;
  return {
    id: soal.id,
    tipe: soal.tipe,
    teks: soal.teks,
    stimulusId: soal.stimulusId ?? null,
    opsi: opsiTerurut,
    pernyataan: soal.pernyataan ?? [],
    labelBs: soal.labelBs ?? ["Benar", "Salah"],
    isianAngka: soal.tipe === "isian" && (soal.kunci as { numerik?: boolean })?.numerik === true,
  };
}

/** Semua pilihan yang dijawab peserta masih ada di soalnya. Admin bisa menghapus pilihan selagi subtesnya dikerjakan (A-227). */
function pilihanMasihAda(soal: Soal, jawaban: unknown): boolean {
  if (soal.tipe !== "pg" && soal.tipe !== "pgk") return true;
  const ada = new Set<unknown>((soal.opsi ?? []).map((o) => o.id));
  return (Array.isArray(jawaban) ? jawaban : [jawaban]).every((id) => ada.has(id));
}

/** Field dokumen sesi yang diturunkan dari hasil dan pelanggaran per subtes. */
export function ringkasanSesi(hasil: Record<string, HasilSesi>, pelanggaranSubtes: Record<string, number>) {
  return {
    hasil,
    pelanggaranSubtes,
    totalBenar: Object.values(hasil).reduce((s, h) => s + h.benar, 0),
    pelanggaran: Object.values(pelanggaranSubtes).reduce((s, n) => s + n, 0),
  };
}

/**
 * Tutup satu pengerjaan dan catat hasilnya ke dokumen sesi. Dipanggil di dalam transaksi.
 *
 * Peserta bisa membaca dokumen sesi dan pengerjaannya sendiri, jadi hasil yang belum boleh dilihat
 * tidak ditulis sama sekali. `hitungSkor` (skorTryout.ts) mengisinya setelah tryout ditutup. Rincian benar/salah per
 * soal tidak pernah ditulis, karena bisa dipakai menyusun kunci jawaban.
 *
 * `sesi` di keluarannya adalah sesi sesudah penutupan ini, untuk pemanggil yang masih mengubah dokumen sesi yang sama.
 */
function tutupPengerjaan(
  tx: Transaction,
  refKerja: DocumentReference,
  kerja: Pengerjaan,
  soal: Soal[],
  refSesiUjian: DocumentReference,
  sesi: Sesi,
  ujian: Ujian,
) {
  const terpakai = soal.filter((s) => kerja.soalIds.includes(s.id));
  const hasil = nilaiSubtes(terpakai, kerja.jawaban ?? {}, kerja.aturanIsian);
  tx.update(refKerja, { selesai: true, ditutup: FieldValue.serverTimestamp() });

  const subtesSelesai = Array.from(new Set([...(sesi.subtesSelesai ?? []), kerja.subtesId]));
  const semuaSelesai = ujian.subtes.every((s) => subtesSelesai.includes(s.id));
  const hasilSesi: Record<string, HasilSesi> =
    ujian.pengaturan?.tampilkanHasil === "segera"
      ? { ...(sesi.hasil ?? {}), [kerja.subtesId]: { benar: hasil.benar, jumlah: hasil.jumlah, kosong: hasil.kosong, pelanggaran: kerja.pelanggaran ?? 0 } }
      : (sesi.hasil ?? {});
  const pelanggaranSubtes = { ...(sesi.pelanggaranSubtes ?? {}), [kerja.subtesId]: kerja.pelanggaran ?? 0 };
  tx.update(refSesiUjian, {
    ...ringkasanSesi(hasilSesi, pelanggaranSubtes),
    subtesSelesai,
    subtesAktif: sesi.subtesAktif === kerja.subtesId ? null : sesi.subtesAktif,
    status: semuaSelesai ? "selesai" : "berlangsung",
    ...(semuaSelesai ? { selesai: FieldValue.serverTimestamp() } : {}),
  });
  return {
    benar: hasil.benar,
    jumlah: hasil.jumlah,
    kosong: hasil.kosong,
    semuaSelesai,
    sesi: { ...sesi, hasil: hasilSesi, pelanggaranSubtes, subtesSelesai },
  };
}

/**
 * Boleh mengerjakan tryout khusus program? Hanya pendaftar `diterima` yang berperan peserta. Peran kosong atau hilang
 * (pendaftar lama, sebelum ada peran) dibaca peserta; tentor, fasilitator, dan nilai yang tidak dikenal ditolak.
 * Tentor dan fasilitator tidak boleh ikut tryout program sebagai siswa (kontrak bagian 8.11).
 */
export function pesertaTryoutProgram(status: unknown, peran: unknown): boolean {
  if (status !== "diterima") return false;
  return peran === undefined || peran === null || peran === "" || peran === "peserta";
}

export async function bacaUjian(ujianId: string): Promise<Ujian> {
  const snap = await db().doc(`ujian/${ujianId}`).get();
  if (!snap.exists) throw new HttpsError("not-found", "Tryout tidak ditemukan.");
  return snap.data() as Ujian;
}

/** Catatan pelanggaran sudah mencapai batas yang membuat subtes dikumpulkan otomatis. */
function mencapaiBatasPelanggaran(ujian: Ujian, kerja: Pengerjaan): boolean {
  const p = ujian.pengaturan?.pengawasan;
  const batas = p?.batasPelanggaran ?? 0;
  return p?.aktif !== false && batas > 0 && (kerja.pelanggaran ?? 0) - (kerja.pelanggaranAwal ?? 0) >= batas;
}

/**
 * Mulai (atau lanjutkan) satu subtes. Mengembalikan soal tanpa kunci, batas waktu dari server,
 * dan jawaban yang sudah tersimpan.
 *
 * Dengan `lanjutSaja: true` subtes yang belum dimulai ditolak dan tidak ada yang ditulis: waktu subtes hanya mulai berjalan lewat
 * tombol Mulai, bukan karena alamat pengerjaannya dibuka (A-223).
 */
export const mulaiSubtes = onCall(async (req) => {
  const uid = wajibMasuk(req);
  wajibTerverifikasi(req);
  const ujianId = idDokumen(req.data?.ujianId, "ujianId");
  const subtesId = idDokumen(req.data?.subtesId, "subtesId");
  const lanjutSaja = req.data?.lanjutSaja === true;

  const pengguna = await ambilPengguna(uid);
  const ujian = await bacaUjian(ujianId);
  const admin = pengguna.peran === "admin";
  const sekarang = Timestamp.now();

  if (!admin) {
    if (ujian.status !== "terbit") throw new HttpsError("failed-precondition", "Tryout ini belum dibuka.");
    if (ujian.programId) {
      const pendaftar = await db().doc(`program/${ujian.programId}/pendaftar/${uid}`).get();
      if (!pendaftar.exists || !pesertaTryoutProgram(pendaftar.get("status"), pendaftar.get("peran"))) {
        throw new HttpsError("permission-denied", "Tryout ini khusus peserta bimbel yang sudah diterima.");
      }
    }
    if (sekarang.toMillis() < ujian.buka.toMillis()) throw new HttpsError("failed-precondition", "Tryout ini belum dimulai.");
  }

  const indeks = ujian.subtes.findIndex((s) => s.id === subtesId);
  if (indeks < 0) throw new HttpsError("not-found", "Subtes tidak ditemukan.");
  const subtes = ujian.subtes[indeks];

  const refSesiUjian = refSesi(ujianId, uid);
  const refKerja = refSesiUjian.collection("pengerjaan").doc(subtesId);

  const status = await db().runTransaction(async (tx) => {
    const [snapSesi, snapKerja] = await Promise.all([tx.get(refSesiUjian), tx.get(refKerja)]);
    const sesi: Sesi = snapSesi.exists
      ? (snapSesi.data() as Sesi)
      : {
          uid,
          ujianId,
          nama: pengguna.nama,
          sekolah: instansi(pengguna),
          status: "berlangsung",
          subtesAktif: null,
          subtesSelesai: [],
          hasil: {},
          uji: admin,
        };

    if (snapKerja.exists) {
      const kerja = snapKerja.data() as Pengerjaan;
      if (kerja.selesai) return "sudahSelesai" as const;
      const habis = kerja.batas.toMillis() + TENGGANG_MS <= sekarang.toMillis();
      // Browser mengumpulkan sendiri saat batas pelanggaran tercapai. Yang kirimannya tidak sampai ditutup di sini (A-220).
      if (!habis && !mencapaiBatasPelanggaran(ujian, kerja)) return "lanjut" as const;
      const soal = bacaSoal(await tx.get(soalSubtes(ujianId, subtesId)));
      tutupPengerjaan(tx, refKerja, kerja, soal, refSesiUjian, sesi, ujian);
      return habis ? ("waktuHabis" as const) : ("batasPelanggaran" as const);
    }
    if (lanjutSaja) return "belumMulai" as const;

    // Waktu tutup hanya menolak subtes yang baru dimulai. Subtes yang sudah berjalan saat waktu tutup dimajukan dilanjutkan
    // sampai batasnya sendiri; Hitung skor menunggunya (A-220).
    if (!admin && sekarang.toMillis() >= ujian.tutup.toMillis()) {
      throw new HttpsError("failed-precondition", "Waktu tryout ini sudah berakhir.");
    }

    // Subtes lain yang masih aktif: tolak jika waktunya masih ada, tutup jika sudah habis.
    let refAktif: DocumentReference | null = null;
    let kerjaAktif: Pengerjaan | null = null;
    let soalAktif: Soal[] = [];
    if (sesi.subtesAktif && sesi.subtesAktif !== subtesId) {
      refAktif = refSesiUjian.collection("pengerjaan").doc(sesi.subtesAktif);
      const snapAktif = await tx.get(refAktif);
      if (snapAktif.exists) {
        kerjaAktif = snapAktif.data() as Pengerjaan;
        if (!kerjaAktif.selesai && kerjaAktif.batas.toMillis() + TENGGANG_MS > sekarang.toMillis()) {
          throw new HttpsError("failed-precondition", "Selesaikan subtes yang sedang berjalan terlebih dahulu.");
        }
        if (!kerjaAktif.selesai) soalAktif = bacaSoal(await tx.get(soalSubtes(ujianId, sesi.subtesAktif)));
      }
    }

    if (!ujian.pengaturan?.urutanBebas) {
      const sebelumnya = ujian.subtes.slice(0, indeks).map((s) => s.id);
      const selesai = new Set(sesi.subtesSelesai ?? []);
      if (kerjaAktif && !kerjaAktif.selesai) selesai.add(kerjaAktif.subtesId);
      const belum = sebelumnya.filter((id) => !selesai.has(id));
      if (belum.length > 0) {
        const nama = ujian.subtes.find((s) => s.id === belum[0])?.nama ?? belum[0];
        throw new HttpsError("failed-precondition", `Kerjakan subtes ${nama} terlebih dahulu.`);
      }
    }

    const soal = bacaSoal(await tx.get(soalSubtes(ujianId, subtesId)));
    if (soal.length === 0) throw new HttpsError("failed-precondition", "Subtes ini belum memiliki soal.");

    // Semua pembacaan selesai, mulai menulis.
    if (!snapSesi.exists) {
      tx.set(refSesiUjian, { ...sesi, mulai: FieldValue.serverTimestamp() });
    }
    if (refAktif && kerjaAktif && !kerjaAktif.selesai) {
      tutupPengerjaan(tx, refAktif, kerjaAktif, soalAktif, refSesiUjian, sesi, ujian);
    }

    const terurut = ujian.pengaturan?.acakSoal ? acakSoal(soal) : soal;
    const opsiUrutan: Record<string, string[]> = {};
    if (ujian.pengaturan?.acakOpsi) {
      for (const s of terurut) {
        if ((s.tipe === "pg" || s.tipe === "pgk") && s.opsi?.length) opsiUrutan[s.id] = acakDaftar(s.opsi.map((o) => o.id));
      }
    }
    const batasMs = admin
      ? sekarang.toMillis() + subtes.durasiDetik * 1000
      : Math.min(sekarang.toMillis() + subtes.durasiDetik * 1000, ujian.tutup.toMillis());

    const kerjaBaru: Pengerjaan = {
      uid,
      ujianId,
      subtesId,
      mulai: sekarang,
      batas: Timestamp.fromMillis(batasMs),
      soalIds: terurut.map((s) => s.id),
      opsiUrutan,
      jawaban: {},
      ragu: {},
      selesai: false,
      uji: admin,
      aturanIsian: ATURAN_ISIAN,
    };
    tx.set(refKerja, kerjaBaru);
    // Tryout yang dibuka lagi sesudah skornya dihitung: rata-rata lama menghitung subtes ini tidak dikerjakan (A-220).
    tx.update(refSesiUjian, { subtesAktif: subtesId, skorRata: FieldValue.delete() });
    return "baru" as const;
  });

  if (status === "sudahSelesai") throw new HttpsError("failed-precondition", "Subtes ini sudah selesai dikerjakan.");
  if (status === "belumMulai") throw new HttpsError("failed-precondition", "Subtes ini belum dimulai.");
  if (status === "waktuHabis") return { status, sekarang: Date.now() };
  // Statusnya sama dengan waktu habis, supaya portal versi lama juga menutup halamannya.
  if (status === "batasPelanggaran") return { status: "waktuHabis", sebab: "pelanggaran", sekarang: Date.now() };

  const [snapKerja, snapSoal, snapStimulus] = await Promise.all([
    refKerja.get(),
    soalSubtes(ujianId, subtesId).get(),
    db().collection(`ujian/${ujianId}/stimulus`).where("subtesId", "==", subtesId).get(),
  ]);
  const kerja = snapKerja.data() as Pengerjaan;
  const peta = new Map(bacaSoal(snapSoal).map((s) => [s.id, s]));
  // Jawaban yang memuat pilihan yang sudah dihapus tidak dikirim, jadi soalnya kembali "Belum dijawab" dan peserta tahu harus memilih
  // lagi. Dokumennya tidak diubah: sampai peserta menjawab lagi, jawaban lamanya tetap yang dinilai (A-227).
  const jawaban = Object.fromEntries(
    Object.entries(kerja.jawaban ?? {}).filter(([id, j]) => {
      const s = peta.get(id);
      return s === undefined || pilihanMasihAda(s, j);
    }),
  );
  const soal = kerja.soalIds
    .map((id) => peta.get(id))
    .filter((s): s is Soal => !!s)
    .map((s) => soalUntukPeserta(s, kerja.opsiUrutan?.[s.id]));
  const dipakai = new Set(soal.map((s) => s.stimulusId).filter(Boolean));
  const stimulus = Object.fromEntries(
    snapStimulus.docs.filter((d) => dipakai.has(d.id)).map((d) => [d.id, { judul: d.get("judul") ?? "", teks: d.get("teks") ?? "" }]),
  );

  return {
    status,
    sekarang: Date.now(),
    mulai: kerja.mulai.toMillis(),
    batas: kerja.batas.toMillis(),
    subtes: { id: subtes.id, nama: subtes.nama, durasiDetik: subtes.durasiDetik },
    soal,
    stimulus,
    jawaban,
    ragu: kerja.ragu ?? {},
    pelanggaran: kerja.pelanggaran ?? 0,
    pelanggaranAwal: kerja.pelanggaranAwal ?? 0,
    pengawasan: {
      aktif: ujian.pengaturan?.pengawasan?.aktif !== false,
      batasPelanggaran: ujian.pengaturan?.pengawasan?.batasPelanggaran ?? 0,
      layarPenuh: ujian.pengaturan?.pengawasan?.layarPenuh === true,
    },
  };
});

/**
 * Kumpulkan subtes yang sedang dikerjakan. Aman dipanggil berulang.
 *
 * `otomatis: true` dikirim portal hanya saat hitung mundurnya habis. Bila batas di server belum lewat (panitia baru menambah waktu,
 * atau jam perangkat meloncat), subtes tidak ditutup dan jawabannya `{ belumHabis: true, batas, sekarang }` (A-223).
 */
export const kumpulkanSubtes = onCall(async (req) => {
  const uid = wajibMasuk(req);
  wajibTerverifikasi(req);
  const ujianId = idDokumen(req.data?.ujianId, "ujianId");
  const subtesId = idDokumen(req.data?.subtesId, "subtesId");
  const otomatis = req.data?.otomatis === true;
  const ujian = await bacaUjian(ujianId);

  const refSesiUjian = refSesi(ujianId, uid);
  const refKerja = refSesiUjian.collection("pengerjaan").doc(subtesId);

  const { batasNanti, semuaSelesai, hasil } = await db().runTransaction(async (tx) => {
    const [snapSesi, snapKerja] = await Promise.all([tx.get(refSesiUjian), tx.get(refKerja)]);
    if (!snapSesi.exists || !snapKerja.exists) throw new HttpsError("not-found", "Pengerjaan tidak ditemukan.");
    const sesi = snapSesi.data() as Sesi;
    const kerja = snapKerja.data() as Pengerjaan;
    // Hasil subtes yang dikumpulkan sebelum jumlah benarnya boleh tampil tidak tersimpan di sesi, jadi tidak disebut (A-220).
    if (kerja.selesai) return { semuaSelesai: sesi.status === "selesai", hasil: sesi.hasil?.[subtesId] };
    const batas = kerja.batas.toMillis();
    if (otomatis && batas > Date.now() + TENGGANG_MS) return { batasNanti: batas, semuaSelesai: false };
    const soal = bacaSoal(await tx.get(soalSubtes(ujianId, subtesId)));
    const { semuaSelesai, benar, jumlah, kosong } = tutupPengerjaan(tx, refKerja, kerja, soal, refSesiUjian, sesi, ujian);
    return { semuaSelesai, hasil: { benar, jumlah, kosong } };
  });
  if (batasNanti !== undefined) return { belumHabis: true, batas: batasNanti, sekarang: Date.now() };

  const tampilkan = ujian.pengaturan?.tampilkanHasil === "segera";
  return {
    semuaSelesai,
    ...(tampilkan && hasil ? { benar: hasil.benar, jumlah: hasil.jumlah, kosong: hasil.kosong ?? 0 } : {}),
  };
});

/**
 * Soal lengkap dengan kunci, pembahasan, dan jawaban peserta.
 * Untuk peserta: hanya setelah tryout ditutup, pembahasannya dirilis, dan tidak ada subtesnya yang masih berjalan. Admin selalu
 * boleh.
 */
export const pembahasan = onCall(async (req) => {
  const uid = wajibMasuk(req);
  wajibTerverifikasi(req);
  const ujianId = idDokumen(req.data?.ujianId, "ujianId");
  const pengguna = await ambilPengguna(uid);
  const ujian = await bacaUjian(ujianId);
  const admin = pengguna.peran === "admin";

  if (!admin) {
    if (Date.now() < ujian.tutup.toMillis()) throw new HttpsError("failed-precondition", "Kunci dan pembahasan baru bisa dibuka setelah tryout ditutup.");
    if (!ujian.pengaturan?.tampilkanPembahasan) throw new HttpsError("permission-denied", "Kunci dan pembahasan belum dirilis panitia.");
  }

  const refSesiUjian = refSesi(ujianId, uid);
  const [snapSoal, snapStimulus, snapKerja] = await Promise.all([
    db().collection(`ujian/${ujianId}/soal`).get(),
    db().collection(`ujian/${ujianId}/stimulus`).get(),
    refSesiUjian.collection("pengerjaan").get(),
  ]);
  const kerja = snapKerja.docs.map((d) => d.data() as Pengerjaan);
  if (!admin) {
    if (kerja.length === 0) throw new HttpsError("permission-denied", "Kamu belum mengikuti tryout ini.");
    // Subtes bisa masih berjalan sesudah tryout ditutup, bila waktu tutupnya dimajukan (A-220).
    if (kerja.some((k) => !k.selesai && k.batas.toMillis() + TENGGANG_MS > Date.now())) {
      throw new HttpsError("failed-precondition", "Selesaikan dulu subtes yang sedang berjalan.");
    }
  }

  const jawaban: Record<string, unknown> = {};
  for (const k of kerja) Object.assign(jawaban, k.jawaban ?? {});
  const aturanIsian = new Map(kerja.map((k) => [k.subtesId, k.aturanIsian]));

  const semuaSoal = bacaSoal(snapSoal);
  const urutanSubtes = new Map(ujian.subtes.map((s, i) => [s.id, i]));
  semuaSoal.sort((a, b) => (urutanSubtes.get(a.subtesId) ?? 0) - (urutanSubtes.get(b.subtesId) ?? 0) || a.urutan - b.urutan);

  return {
    soal: semuaSoal.map((s) => ({
      ...soalUntukPeserta(s),
      subtesId: s.subtesId,
      kunci: s.kunci,
      pembahasan: s.pembahasan ?? "",
      jawaban: jawaban[s.id] ?? null,
      benar: jawabanBenar(s, jawaban[s.id], aturanIsian.get(s.subtesId)),
    })),
    stimulus: Object.fromEntries(snapStimulus.docs.map((d) => [d.id, { judul: d.get("judul") ?? "", teks: d.get("teks") ?? "" }])),
  };
});

/**
 * Hapus tryout yang belum dikerjakan peserta beserta soal, bacaan, gambar, pratinjau skor, dan percobaan admin. Server yang
 * memeriksa dan menghapusnya: portal yang luring membaca cache kosong, lalu menghapus soal tryout yang sudah dikerjakan (A-220).
 * Aman diulang: tryout yang sudah tidak ada dianggap berhasil. Catatan `dipakaiDi` di bank soal dibiarkan, karena catatan yang
 * tryoutnya sudah hilang diabaikan (A-188).
 */
async function hapusTryout(ujianId: string): Promise<{ dihapus: boolean }> {
  const ref = db().doc(`ujian/${ujianId}`);
  const snap = await ref.get();
  if (!snap.exists) return { dihapus: false };
  const adaPeserta = async () =>
    (await db().collection("sesi").where("ujianId", "==", ujianId).select("uji").get()).docs.some((d) => d.get("uji") !== true);
  let ditolak = await adaPeserta();
  if (!ditolak && snap.get("status") === "terbit") {
    // Sebagai draf tidak ada peserta yang bisa mulai. Yang sempat mulai sebelum ini terlihat pada pemeriksaan kedua.
    await ref.update({ status: "draf" });
    ditolak = await adaPeserta();
    if (ditolak) await ref.update({ status: "terbit" });
  }
  if (ditolak) throw new HttpsError("failed-precondition", "Tryout yang sudah dikerjakan peserta tidak bisa dihapus.");
  const { bucketBawaan, hapusUjianLengkap } = await import("./bimbel/kaskade.js");
  await hapusUjianLengkap(db(), bucketBawaan(), ujianId);
  return { dihapus: true };
}

/**
 * Admin: bantu peserta yang mengalami kendala saat tryout berjalan.
 *
 * - `tambahWaktu`: tambah waktu subtes yang sedang berjalan.
 * - `bukaUlang`: buka lagi subtes yang sudah selesai atau habis waktunya. Jawaban tetap ada, hitungan pelanggaran menuju batas
 *   dimulai lagi dari nol, dan isiannya dinilai dengan aturan terbaru.
 * - `ulangAwal`: hapus pengerjaan, peserta mengulang subtes dengan soal dan waktu baru.
 *
 * Batas waktu tidak pernah melewati waktu tutup tryout, jadi `menit` di keluaran dan di riwayat adalah yang benar-benar diberikan.
 * Setiap tindakan dicatat di `sesi.riwayatAdmin`. Peserta bisa membaca sesinya, jadi yang tersimpan kode akun admin, bukan namanya.
 *
 * Aksi `hapusTryout` hanya memerlukan `ujianId`, lihat `hapusTryout`. Menumpang di sini supaya tidak menambah fungsi (kuota CPU).
 */
export const aturPengerjaan = onCall({ timeoutSeconds: 300 }, async (req) => {
  const adminUid = wajibMasuk(req);
  wajibTerverifikasi(req);
  await wajibAdmin(adminUid);
  const ujianId = idDokumen(req.data?.ujianId, "ujianId");
  if (req.data?.aksi === "hapusTryout") return hapusTryout(ujianId);
  const uid = idDokumen(req.data?.uid, "uid");
  const subtesId = idDokumen(req.data?.subtesId, "subtesId");
  const aksi = req.data?.aksi as AksiPengerjaan;
  if (!AKSI_PENGERJAAN.includes(aksi)) throw new HttpsError("invalid-argument", "Tindakan tidak dikenal.");
  const menit = aksi === "ulangAwal" ? 0 : Number(req.data?.menit);
  if (aksi !== "ulangAwal" && !(Number.isInteger(menit) && menit >= 1 && menit <= 240)) {
    throw new HttpsError("invalid-argument", "Isi menit antara 1 dan 240.");
  }

  const ujian = await bacaUjian(ujianId);
  const sekarang = Date.now();
  const tutup = ujian.tutup.toMillis();
  const masihBerjalan = (k: Pengerjaan) => !k.selesai && k.batas.toMillis() + TENGGANG_MS > sekarang;

  const refSesiUjian = refSesi(ujianId, uid);
  const refKerja = refSesiUjian.collection("pengerjaan").doc(subtesId);
  const riwayat = (diberikan: number) =>
    FieldValue.arrayUnion({ aksi, subtesId, menit: diberikan, olehUid: adminUid, waktu: Timestamp.now() });
  const menitDiberikan = (dari: number, sampai: number) => Math.max(1, Math.round((sampai - dari) / 60_000));

  return db().runTransaction(async (tx) => {
    const [snapSesi, snapKerja] = await Promise.all([tx.get(refSesiUjian), tx.get(refKerja)]);
    if (!snapSesi.exists || !snapKerja.exists) throw new HttpsError("not-found", "Peserta belum memulai subtes ini.");
    let sesi = snapSesi.data() as Sesi;
    const kerja = snapKerja.data() as Pengerjaan;
    // Admin mencoba tryout kapan saja, jadi percobaannya juga bisa diulang sesudah tutup.
    if (sekarang >= tutup && !(aksi === "ulangAwal" && sesi.uji === true)) {
      throw new HttpsError("failed-precondition", "Tryout sudah ditutup. Perpanjang waktu tutupnya di tab Pengaturan terlebih dahulu.");
    }

    if (aksi === "tambahWaktu") {
      if (!masihBerjalan(kerja)) throw new HttpsError("failed-precondition", "Subtes ini tidak sedang berjalan. Pakai Buka ulang.");
      const lama = kerja.batas.toMillis();
      const baru = Math.min(lama + menit * 60_000, tutup);
      if (baru <= lama) throw new HttpsError("failed-precondition", "Waktu subtes sudah sampai waktu tutup tryout.");
      const diberikan = menitDiberikan(lama, baru);
      tx.update(refKerja, { batas: Timestamp.fromMillis(baru) });
      tx.update(refSesiUjian, { riwayatAdmin: riwayat(diberikan) });
      return { batas: baru, menit: diberikan };
    }

    if (aksi === "bukaUlang") {
      if (masihBerjalan(kerja)) throw new HttpsError("failed-precondition", "Subtes ini masih berjalan. Pakai Tambah waktu.");
      if (sesi.subtesAktif && sesi.subtesAktif !== subtesId) {
        const refLain = refSesiUjian.collection("pengerjaan").doc(sesi.subtesAktif);
        const kerjaLain = (await tx.get(refLain)).data() as Pengerjaan | undefined;
        if (kerjaLain && masihBerjalan(kerjaLain)) throw new HttpsError("failed-precondition", "Peserta sedang mengerjakan subtes lain.");
        // Waktunya habis tetapi belum dikumpulkan, misalnya karena ponselnya mati. Ditutup di sini seperti saat peserta memulai
        // subtes lain; kalau tidak, subtes itu tidak lagi tercatat aktif maupun selesai (A-227).
        if (kerjaLain && !kerjaLain.selesai) {
          const soalLain = bacaSoal(await tx.get(soalSubtes(ujianId, sesi.subtesAktif)));
          sesi = tutupPengerjaan(tx, refLain, kerjaLain, soalLain, refSesiUjian, sesi, ujian).sesi;
        }
      }
    }

    const { [subtesId]: _hasilLama, ...hasil } = sesi.hasil ?? {};
    const sesiTerbuka = {
      subtesSelesai: (sesi.subtesSelesai ?? []).filter((id) => id !== subtesId),
      status: "berlangsung",
      selesai: FieldValue.delete(),
      // Rata-rata lama memuat subtes yang sekarang dikerjakan lagi.
      skorRata: FieldValue.delete(),
    };

    if (aksi === "ulangAwal") {
      const { [subtesId]: _pelanggaranLama, ...pelanggaranSubtes } = sesi.pelanggaranSubtes ?? {};
      tx.delete(refKerja);
      tx.update(refSesiUjian, {
        ...ringkasanSesi(hasil, pelanggaranSubtes),
        ...sesiTerbuka,
        subtesAktif: sesi.subtesAktif === subtesId ? null : sesi.subtesAktif,
        riwayatAdmin: riwayat(0),
      });
      return { batas: null, menit: 0 };
    }

    const baru = Math.min(sekarang + menit * 60_000, tutup);
    const diberikan = menitDiberikan(sekarang, baru);
    tx.update(refKerja, {
      selesai: false,
      batas: Timestamp.fromMillis(baru),
      ditutup: FieldValue.delete(),
      pelanggaranAwal: kerja.pelanggaran ?? 0,
      aturanIsian: ATURAN_ISIAN,
    });
    tx.update(refSesiUjian, {
      ...ringkasanSesi(hasil, sesi.pelanggaranSubtes ?? {}),
      ...sesiTerbuka,
      subtesAktif: subtesId,
      riwayatAdmin: riwayat(diberikan),
    });
    return { batas: baru, menit: diberikan };
  });
});
