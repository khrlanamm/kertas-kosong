/**
 * Skor tryout setelah ditutup (A-189).
 *
 * Metode `bobot` (lama) langsung menulis skor ke `sesi`. Metode `irt` menulis pratinjau ke `ujian/{id}/olahan/skor`, yang
 * hanya terbaca admin, lalu menyalinnya ke `sesi` saat admin menerbitkan. Peserta bisa membaca dokumen sesinya sendiri, jadi
 * skor yang belum terbit tidak boleh ditulis di sana, juga tidak di dokumen `ujian`.
 */
import { createHash, randomUUID } from "node:crypto";
import { FieldValue, getFirestore, Timestamp, type DocumentReference, type Firestore } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { idDokumen, wajibTerverifikasi } from "./akses.js";
import { olahTryout, POLA, type Olahan, type PesertaOlahan, type SubtesMasuk } from "./olahSkor.js";
import { jawabanBenar, jawabanKosong, nilaiSubtes, skorBerbobot, skorRataSesi, type Soal } from "./penilaian.js";
import { bacaSoal, bacaUjian, ringkasanSesi, TENGGANG_MS, wajibAdmin, wajibMasuk, type HasilSesi, type Pengerjaan, type Sesi, type Ujian } from "./ujian.js";

const AKSI_SKOR = ["hitung", "terbitkan", "tahan", "tarik", "matriks"] as const;
type AksiSkor = (typeof AKSI_SKOR)[number];

const CATATAN_MAKS = 500;
/** Satu baris pratinjau sekitar 650 byte dan dokumen Firestore paling besar 1 MiB. */
const PESERTA_MAKS = 1200;

/** Lebih lama dari batas waktu `hitungSkor` (300 detik), supaya kunci dari panggilan yang mati lepas sendiri. */
const KUNCI_MS = 310_000;

const db = () => getFirestore();

export type BarisOlahan = PesertaOlahan & { sidik: string };

/** Dokumen `ujian/{id}/olahan/skor`. `skor` berupa larik, bukan peta, supaya tiap peserta tidak menambah entri indeks. */
export interface DokOlahan extends Omit<Olahan, "skor"> {
  versi: string;
  dibuat: Timestamp | FieldValue;
  oleh: string;
  sumber: "portal" | "developer";
  catatanSumber: string;
  keadaan: "pratinjau" | "ditahan" | "terbit";
  catatanTahan: string;
  terbit: { versi: string; waktu: Timestamp | FieldValue; oleh: string } | null;
  /** Sidik susunan soal. Sidik jawaban ada di tiap baris `skor`. */
  sidik: string;
  skor: BarisOlahan[];
}

export const refOlahan = (db: Firestore, ujianId: string) => db.doc(`ujian/${ujianId}/olahan/skor`) as DocumentReference<DokOlahan>;

/**
 * Jalankan satu pekerjaan skor dalam satu waktu per tryout. Tanpa ini, menerbitkan dan menarik yang berbarengan bisa menyisakan
 * skor di sesi padahal tryoutnya tercatat belum berskor.
 */
export async function denganKunciSkor<T>(db: Firestore, ujianId: string, kerja: () => Promise<T>): Promise<T> {
  const ref = db.doc(`ujian/${ujianId}/olahan/kunci`);
  const tanda = randomUUID();
  await db.runTransaction(async (tx) => {
    const sampai = (await tx.get(ref)).get("sampai") as Timestamp | undefined;
    if (sampai && sampai.toMillis() > Date.now()) {
      throw new HttpsError("aborted", "Skor tryout ini sedang diproses. Coba lagi sebentar lagi.");
    }
    tx.set(ref, { tanda, sampai: Timestamp.fromMillis(Date.now() + KUNCI_MS) });
  });
  try {
    return await kerja();
  } finally {
    await db
      .runTransaction(async (tx) => {
        if ((await tx.get(ref)).get("tanda") === tanda) tx.delete(ref);
      })
      // Gagal melepas bukan kegagalan pekerjaannya; kuncinya kedaluwarsa sendiri.
      .catch(() => undefined);
  }
}

const sidikDari = (isi: unknown) => createHash("sha256").update(JSON.stringify(isi)).digest("hex").slice(0, 24);

interface PesertaMatriks {
  ref: DocumentReference;
  sesi: Sesi;
  kerja: Map<string, { ref: DocumentReference; isi: Pengerjaan }>;
  pola: Record<string, string>;
  sidik: string;
}

export interface Matriks {
  subtes: SubtesMasuk[];
  sidik: string;
  peserta: PesertaMatriks[];
  soal: Soal[];
  /** Batas pengerjaan terakhir yang masih berjalan, atau null bila semua sudah lewat. */
  berjalanSampai: number | null;
}

/**
 * Baca semua jawaban peserta (bukan percobaan admin) dan nilai dengan kunci terbaru. `sekarang` diambil pemanggil sebelum membaca:
 * pengerjaan yang tenggangnya habis selagi dibaca belum tentu terbaca lengkap.
 */
export async function bacaMatriks(db: Firestore, ujianId: string, ujian: Pick<Ujian, "subtes">, sekarang: number): Promise<Matriks> {
  const [snapSesi, snapSoal] = await Promise.all([
    db.collection("sesi").where("ujianId", "==", ujianId).get(),
    db.collection(`ujian/${ujianId}/soal`).get(),
  ]);
  const soal = bacaSoal(snapSoal);
  const perSubtes = ujian.subtes.map((s) => ({ id: s.id, soal: soal.filter((x) => x.subtesId === s.id) }));
  const dok = snapSesi.docs.filter((d) => d.get("uji") !== true);
  const kerjaPerSesi = await Promise.all(dok.map((d) => d.ref.collection("pengerjaan").get()));

  let berjalanSampai: number | null = null;
  const peserta = dok.map((d, i): PesertaMatriks => {
    const kerja = new Map(kerjaPerSesi[i].docs.map((k) => [k.id, { ref: k.ref, isi: k.data() as Pengerjaan }]));
    const pola: Record<string, string> = {};
    for (const s of perSubtes) {
      const k = kerja.get(s.id)?.isi;
      if (!k) continue;
      const batas = k.batas.toMillis() + TENGGANG_MS;
      if (!k.selesai && batas > sekarang) berjalanSampai = Math.max(berjalanSampai ?? 0, batas);
      const disajikan = new Set(k.soalIds);
      const jawaban = k.jawaban ?? {};
      pola[s.id] = s.soal
        .map((x) =>
          !disajikan.has(x.id) ? POLA.tidakDisajikan : jawabanBenar(x, jawaban[x.id], k.aturanIsian) ? POLA.benar : jawabanKosong(jawaban[x.id]) ? POLA.kosong : POLA.salah,
        )
        .join("");
    }
    return { ref: d.ref, sesi: d.data() as Sesi, kerja, pola, sidik: sidikDari(perSubtes.map((s) => pola[s.id] ?? null)) };
  });

  const subtes = perSubtes.map((s) => ({ id: s.id, soal: s.soal.map((x) => x.id) }));
  return { subtes, sidik: sidikDari(subtes), peserta, soal, berjalanSampai };
}

/** Jawaban atau susunan soal berubah sejak pratinjau dibuat. Peserta yang akunnya sudah dihapus tidak dianggap berubah. */
export function matriksBerubah(matriks: Pick<Matriks, "sidik" | "peserta">, olahan: Pick<DokOlahan, "sidik" | "skor">): boolean {
  if (matriks.sidik !== olahan.sidik) return true;
  const sidik = new Map(olahan.skor.map((b) => [b.uid, b.sidik]));
  return matriks.peserta.some((p) => {
    const lama = sidik.get(p.sesi.uid);
    // Peserta tanpa pengerjaan memang tidak punya baris, kecuali pengerjaannya diulang dari awal sesudah pratinjau dibuat.
    return lama === undefined ? Object.keys(p.pola).length > 0 : lama !== p.sidik;
  });
}

/** Dokumen pratinjau dari hasil olahan. Versi yang sedang terbit tetap tercatat sampai yang baru diterbitkan. */
export function susunOlahan(
  olahan: Olahan,
  matriks: Pick<Matriks, "sidik" | "peserta">,
  asal: { oleh: string; sumber: DokOlahan["sumber"]; catatanSumber?: string; terbit: DokOlahan["terbit"] },
): DokOlahan {
  const sidik = new Map(matriks.peserta.map((p) => [p.sesi.uid, p.sidik]));
  return {
    ...olahan,
    versi: randomUUID(),
    dibuat: FieldValue.serverTimestamp(),
    oleh: asal.oleh,
    sumber: asal.sumber,
    catatanSumber: asal.catatanSumber ?? "",
    keadaan: "pratinjau",
    catatanTahan: "",
    terbit: asal.terbit,
    sidik: matriks.sidik,
    skor: olahan.skor.map((s) => ({ ...s, sidik: sidik.get(s.uid) ?? "" })),
  };
}

export const olahMatriks = (matriks: Matriks): Olahan =>
  olahTryout(
    matriks.subtes,
    matriks.peserta.map((p) => ({ uid: p.sesi.uid, nama: p.sesi.nama ?? "", sekolah: p.sesi.sekolah ?? "", pola: p.pola })),
  );

/** Anulir soal untuk semua peserta: dianggap tidak pernah disajikan. Sidiknya tetap, karena soal dan jawabannya tidak berubah. */
export function batalkanSoal(matriks: Matriks, soalIds: readonly string[]): Matriks {
  const letak = new Map(matriks.subtes.flatMap((s) => s.soal.map((id, j) => [id, { subtesId: s.id, j }] as const)));
  const dibatalkan = soalIds.map((id) => {
    const l = letak.get(id);
    if (!l) throw new RangeError(`Soal ${id} tidak ada di tryout ini.`);
    return l;
  });
  return {
    ...matriks,
    peserta: matriks.peserta.map((p) => {
      const pola = { ...p.pola };
      for (const { subtesId, j } of dibatalkan) {
        const lama = pola[subtesId];
        if (lama !== undefined) pola[subtesId] = lama.slice(0, j) + POLA.tidakDisajikan + lama.slice(j + 1);
      }
      return { ...p, pola };
    }),
  };
}

const TIDAK_DITEMUKAN = 5;

/**
 * Jalankan semua tulisan BulkWriter dan gagalkan panggilan bila ada satu saja yang gagal. Sesi yang hilang di tengah jalan
 * (akunnya dihapus pemiliknya) dilewati, supaya skor peserta lain tidak tertulis setengah.
 */
async function tulisSemua(db: Firestore, susun: (tulis: (ref: DocumentReference, data: FirebaseFirestore.UpdateData<FirebaseFirestore.DocumentData>) => void) => void) {
  const penulis = db.bulkWriter();
  const tulisan: Promise<unknown>[] = [];
  susun((ref, data) =>
    tulisan.push(
      penulis.update(ref, data).catch((galat: { code?: unknown }) => {
        if (galat.code !== TIDAK_DITEMUKAN || !ref.path.startsWith("sesi/")) throw galat;
      }),
    ),
  );
  // `allSettled`: tunggu SEMUA penulisan selesai (juga yang gagal) sebelum melapor, lalu lempar galat pertama.
  const hasil = await Promise.allSettled([...tulisan, penulis.close()]);
  const gagal = hasil.find((h): h is PromiseRejectedResult => h.status === "rejected");
  if (gagal) throw gagal.reason;
}

/**
 * Skor menunggu semua pengerjaan berakhir, juga bila waktu tutup dimajukan selagi ada yang mengerjakan: jawaban mereka belum
 * lengkap, dan menulis sesinya menutup subtes yang waktunya masih ada (A-220).
 */
function tolakBilaBerjalan(berjalanSampai: number | null) {
  if (berjalanSampai === null) return;
  const menit = Math.max(1, Math.ceil((berjalanSampai - Date.now()) / 60_000));
  throw new HttpsError("failed-precondition", `Masih ada peserta yang mengerjakan. Coba lagi dalam sekitar ${menit} menit.`);
}

const pelanggaranDari = (hasil: Record<string, HasilSesi>) => Object.fromEntries(Object.entries(hasil).map(([id, h]) => [id, h.pelanggaran ?? 0]));

/** Metode lama: bobot dari proporsi benar, langsung terlihat peserta. */
async function hitungBobot(db: Firestore, ujianId: string, ujian: Ujian) {
  const { peserta, soal, berjalanSampai } = await bacaMatriks(db, ujianId, ujian, Date.now());
  tolakBilaBerjalan(berjalanSampai);
  const hasilBaru = new Map<PesertaMatriks, Record<string, HasilSesi>>(peserta.map((p) => [p, {}]));
  const statistik: Record<string, { peserta: number; rataSkor: number }> = {};
  const ditutup: DocumentReference[] = [];

  for (const subtes of ujian.subtes) {
    const soalSubtesIni = soal.filter((s) => s.subtesId === subtes.id);
    const ids = soalSubtesIni.map((s) => s.id);
    const ikut = peserta.flatMap((p) => {
      const kerja = p.kerja.get(subtes.id);
      if (!kerja) return [];
      const { isi } = kerja;
      ditutup.push(kerja.ref);
      return [{ p, pelanggaran: isi.pelanggaran ?? 0, hasil: nilaiSubtes(soalSubtesIni.filter((s) => isi.soalIds.includes(s.id)), isi.jawaban ?? {}, isi.aturanIsian) }];
    });
    const { skor } = skorBerbobot(ikut.map((x) => x.hasil.rincian), ids);
    ikut.forEach(({ p, pelanggaran, hasil }, i) => {
      // `jumlah` memuat semua soal, jadi soal yang tidak sempat disajikan ikut terhitung kosong.
      const kosong = hasil.kosong + ids.length - hasil.jumlah;
      hasilBaru.get(p)![subtes.id] = { benar: hasil.benar, jumlah: ids.length, kosong, skor: skor[i], pelanggaran };
    });
    statistik[subtes.id] = {
      peserta: ikut.length,
      rataSkor: skor.length ? Math.round((skor.reduce((a, b) => a + b, 0) / skor.length) * 100) / 100 : 0,
    };
  }

  const olahanLama = await refOlahan(db, ujianId).get();
  await tulisSemua(db, (tulis) => {
    for (const ref of ditutup) tulis(ref, { selesai: true });
    for (const [p, hasil] of hasilBaru) {
      tulis(p.ref, {
        ...ringkasanSesi(hasil, pelanggaranDari(hasil)),
        subtesSelesai: Object.keys(hasil),
        subtesAktif: null,
        skorRata: skorRataSesi(ujian.subtes.map((s) => s.id), hasil),
        status: ujian.subtes.every((s) => hasil[s.id]) ? "selesai" : p.sesi.status,
      });
    }
    // Skor yang tampil ke peserta sekarang bukan lagi dari pratinjau IRT (metodenya diganti admin).
    if (olahanLama.exists) tulis(olahanLama.ref, { terbit: null, ...(olahanLama.get("keadaan") === "terbit" ? { keadaan: "pratinjau" } : {}) });
    tulis(db.doc(`ujian/${ujianId}`), { skorDihitung: FieldValue.serverTimestamp(), skorMetode: "bobot", statistik });
  });
  return { peserta: peserta.length, pratinjau: false, statistik };
}

/**
 * Metode IRT: tutup pengerjaan yang waktunya habis lalu tulis pratinjau. Sesi hanya dirapikan; jumlah benar ditulis hanya bila
 * hasil memang tampil segera, dan hasil yang sudah ada (termasuk skor yang terbit) tidak disentuh sampai admin menerbitkan.
 */
async function hitungIrt(db: Firestore, ujianId: string, ujian: Ujian, oleh: string) {
  const matriks = await bacaMatriks(db, ujianId, ujian, Date.now());
  tolakBilaBerjalan(matriks.berjalanSampai);
  if (matriks.peserta.every((p) => Object.keys(p.pola).length === 0)) throw new HttpsError("failed-precondition", "Belum ada peserta yang mengerjakan tryout ini.");
  if (matriks.peserta.length > PESERTA_MAKS) {
    throw new HttpsError("failed-precondition", `Peserta lebih dari ${PESERTA_MAKS} orang, terlalu banyak untuk satu pratinjau. Hubungi developer.`);
  }
  const olahan = olahMatriks(matriks);
  const segera = ujian.pengaturan?.tampilkanHasil === "segera";
  const perUid = new Map(olahan.skor.map((s) => [s.uid, s]));

  await tulisSemua(db, (tulis) => {
    for (const p of matriks.peserta) {
      const belumDitutup = [...p.kerja.entries()].filter(([, k]) => !k.isi.selesai);
      for (const [, k] of belumDitutup) tulis(k.ref, { selesai: true });
      const subtesSelesai = ujian.subtes.map((s) => s.id).filter((id) => p.kerja.has(id));
      const hasil = { ...(p.sesi.hasil ?? {}) };
      const pelanggaran = { ...(p.sesi.pelanggaranSubtes ?? {}) };
      for (const id of subtesSelesai) {
        pelanggaran[id] ??= p.kerja.get(id)!.isi.pelanggaran ?? 0;
        const h = perUid.get(p.sesi.uid)?.hasil[id];
        if (segera && !hasil[id] && h) hasil[id] = { benar: h.benar, jumlah: h.jumlah, kosong: h.kosong, pelanggaran: pelanggaran[id] };
      }
      const selesaiSemua = subtesSelesai.length === ujian.subtes.length;
      const berubah = belumDitutup.length > 0 || p.sesi.subtesAktif !== null || (selesaiSemua && p.sesi.status !== "selesai");
      if (!berubah) continue;
      tulis(p.ref, { ...ringkasanSesi(hasil, pelanggaran), subtesSelesai, subtesAktif: null, status: selesaiSemua ? "selesai" : p.sesi.status });
    }
  });

  const ref = refOlahan(db, ujianId);
  await db.runTransaction(async (tx) => {
    const lama = await tx.get(ref);
    tx.set(ref, susunOlahan(olahan, matriks, { oleh, sumber: "portal", terbit: lama.data()?.terbit ?? null }));
  });
  await sapuOlahan(db, ujianId);
  return { peserta: olahan.peserta, pratinjau: true, status: olahan.status };
}

async function ambilOlahan(db: Firestore, ujianId: string, versi: unknown): Promise<DokOlahan> {
  const olahan = (await refOlahan(db, ujianId).get()).data();
  if (!olahan) throw new HttpsError("failed-precondition", "Skor belum dihitung. Tekan Hitung skor dulu.");
  if (olahan.versi !== versi) throw new HttpsError("failed-precondition", "Pratinjau sudah diperbarui. Periksa lagi hasil yang baru.");
  return olahan;
}

const JAWABAN_BERUBAH = "Kunci atau jawaban berubah sejak pratinjau dibuat. Tekan Hitung ulang skor, lalu periksa lagi.";

/**
 * Salin pratinjau ke sesi peserta. Tryout ditandai berskor SEBELUM menyalin: bila terputus di tengah jalan, sebagian skor sudah
 * terbaca peserta, dan admin tetap bisa menerbitkan ulang atau menariknya.
 */
async function terbitkan(db: Firestore, ujianId: string, ujian: Ujian, versi: unknown, paksa: boolean, oleh: string) {
  const olahan = await ambilOlahan(db, ujianId, versi);
  if (!olahan.bisaTerbit) throw new HttpsError("failed-precondition", "Perhitungan belum stabil, jadi skor tidak bisa diterbitkan. Tahan untuk developer.");
  if (olahan.status === "merah" && !paksa) throw new HttpsError("failed-precondition", "Pratinjau berstatus merah. Konfirmasi dulu sebelum menerbitkan.");
  const matriks = await bacaMatriks(db, ujianId, ujian, Date.now());
  if (matriks.berjalanSampai !== null || matriksBerubah(matriks, olahan)) throw new HttpsError("failed-precondition", JAWABAN_BERUBAH);

  await db.doc(`ujian/${ujianId}`).update({
    skorDihitung: FieldValue.serverTimestamp(),
    skorMetode: "irt",
    statistik: Object.fromEntries(olahan.subtes.map((s) => [s.id, { peserta: s.peserta, rataSkor: s.skor?.rata ?? 0 }])),
  });
  const perUid = new Map(olahan.skor.map((s) => [s.uid, s]));
  let diterbitkan = 0;
  await tulisSemua(db, (tulis) => {
    for (const p of matriks.peserta) {
      const baris = perUid.get(p.sesi.uid);
      if (!baris) continue;
      diterbitkan++;
      const hasil: Record<string, HasilSesi> = Object.fromEntries(
        Object.entries(baris.hasil).map(([id, h]) => [
          id,
          { benar: h.benar, jumlah: h.jumlah, kosong: h.kosong, ...(h.skor === null ? {} : { skor: h.skor }), pelanggaran: p.kerja.get(id)?.isi.pelanggaran ?? 0 },
        ]),
      );
      tulis(p.ref, { ...ringkasanSesi(hasil, pelanggaranDari(hasil)), skorRata: baris.rata ?? FieldValue.delete() });
    }
  });

  await refOlahan(db, ujianId).update({ terbit: { versi: olahan.versi, waktu: FieldValue.serverTimestamp(), oleh }, keadaan: "terbit", catatanTahan: "" });
  return { peserta: diterbitkan };
}

async function tahan(db: Firestore, ujianId: string, versi: unknown, catatanMasuk: unknown) {
  const catatan = typeof catatanMasuk === "string" ? catatanMasuk.trim() : "";
  if (catatan === "" || catatan.length > CATATAN_MAKS) throw new HttpsError("invalid-argument", `Isi catatan untuk developer, maksimal ${CATATAN_MAKS} karakter.`);
  const olahan = await ambilOlahan(db, ujianId, versi);
  if (olahan.keadaan === "terbit") throw new HttpsError("failed-precondition", "Skor ini sudah terbit. Tarik skor dulu.");
  await refOlahan(db, ujianId).update({ keadaan: "ditahan", catatanTahan: catatan });
  return {};
}

/** Hapus skor dari sesi peserta. Jumlah benar tetap ada. Berlaku untuk kedua metode. */
async function tarik(db: Firestore, ujianId: string) {
  const sesi = await db.collection("sesi").where("ujianId", "==", ujianId).get();
  const berskor = sesi.docs.filter((d) => d.get("skorRata") != null || Object.values((d.get("hasil") ?? {}) as Record<string, HasilSesi>).some((h) => h.skor !== undefined));
  await tulisSemua(db, (tulis) => {
    for (const d of berskor) {
      // Hanya kolom skornya, supaya subtes yang dikumpulkan bersamaan (tryout dibuka lagi) tidak tertimpa.
      const skor = Object.keys((d.get("hasil") ?? {}) as object).map((id) => [`hasil.${id}.skor`, FieldValue.delete()]);
      tulis(d.ref, { ...Object.fromEntries(skor), skorRata: FieldValue.delete() });
    }
  });
  const ref = refOlahan(db, ujianId);
  await db.runTransaction(async (tx) => {
    const olahan = (await tx.get(ref)).data();
    if (olahan) tx.update(ref, { terbit: null, ...(olahan.keadaan === "terbit" ? { keadaan: "pratinjau" as const } : {}) });
    tx.update(db.doc(`ujian/${ujianId}`), { skorDihitung: FieldValue.delete(), skorMetode: FieldValue.delete(), statistik: FieldValue.delete() });
  });
  return { peserta: berskor.length };
}

/**
 * Matriks jawaban tanpa nama untuk diolah di luar portal. Kodenya cocok dengan pratinjau versi yang sama, dan soal yang dianulir
 * di pratinjau itu ditandai tidak disajikan.
 */
export function matriksTanpaNama(semua: Matriks, olahan: Pick<DokOlahan, "versi" | "skor" | "subtes">) {
  const matriks = batalkanSoal(semua, olahan.subtes.flatMap((s) => s.soal.filter((x) => x.disajikan === 0).map((x) => x.id)));
  const perUid = new Map(matriks.peserta.map((p) => [p.sesi.uid, p]));
  return {
    versi: olahan.versi,
    soal: matriks.subtes.flatMap((s) => s.soal.map((id, i) => ({ id, subtesId: s.id, nomor: i + 1 }))),
    baris: olahan.skor.flatMap((b) => {
      const p = perUid.get(b.uid);
      return p ? [{ kode: b.kode, nilai: matriks.subtes.map((s) => p.pola[s.id] ?? POLA.tidakDisajikan.repeat(s.soal.length)).join("") }] : [];
    }),
  };
}

/** Hapus pratinjau semua tryout satu program: data pesertanya dihapus (retensi atau Hapus data pendaftar). */
export async function hapusOlahanProgram(db: Firestore, programId: string): Promise<void> {
  const ujian = await db.collection("ujian").where("programId", "==", programId).select().get();
  await Promise.all(ujian.docs.map((d) => refOlahan(db, d.id).delete()));
}

/** Hapus baris satu akun dari pratinjau (akunnya dihapus pemiliknya). */
export async function hapusDariOlahan(db: Firestore, ujianId: string, uid: string): Promise<void> {
  const ref = refOlahan(db, ujianId);
  await db.runTransaction(async (tx) => {
    const olahan = (await tx.get(ref)).data();
    if (!olahan?.skor.some((b) => b.uid === uid)) return;
    tx.update(ref, { skor: olahan.skor.filter((b) => b.uid !== uid) });
  });
}

/**
 * Buang baris yang sesinya sudah tidak ada. Dipanggil sesudah menulis pratinjau: akun yang dihapus selagi skor dihitung sudah
 * membersihkan pratinjau yang lama, bukan yang baru.
 */
export async function sapuOlahan(db: Firestore, ujianId: string): Promise<void> {
  const [olahan, sesi] = await Promise.all([refOlahan(db, ujianId).get(), db.collection("sesi").where("ujianId", "==", ujianId).select("uid").get()]);
  const ada = new Set(sesi.docs.map((d) => d.get("uid")));
  for (const b of olahan.data()?.skor ?? []) if (!ada.has(b.uid)) await hapusDariOlahan(db, ujianId, b.uid);
}

/** Admin: hitung, periksa, dan terbitkan skor tryout. Lihat kepala berkas untuk beda kedua metode. */
export const hitungSkor = onCall({ timeoutSeconds: 300, memory: "512MiB" }, async (req) => {
  const uid = wajibMasuk(req);
  wajibTerverifikasi(req);
  const namaAdmin = (await wajibAdmin(uid)).nama ?? "";
  const ujianId = idDokumen(req.data?.ujianId, "ujianId");
  const aksi = (req.data?.aksi ?? "hitung") as AksiSkor;
  if (!AKSI_SKOR.includes(aksi)) throw new HttpsError("invalid-argument", "Tindakan tidak dikenal.");
  const ujian = await bacaUjian(ujianId);

  const terkunci = <T>(kerja: () => Promise<T>) => denganKunciSkor(db(), ujianId, kerja);
  if (aksi === "tarik") return terkunci(() => tarik(db(), ujianId));
  if (aksi === "tahan") return terkunci(() => tahan(db(), ujianId, req.data?.versi, req.data?.catatan));

  const sisa = ujian.tutup.toMillis() - Date.now();
  if (sisa > 0) {
    throw new HttpsError("failed-precondition", "Skor dihitung setelah tryout ditutup, supaya peserta yang masih mengerjakan tidak terganggu.");
  }
  if (aksi === "terbitkan") return terkunci(() => terbitkan(db(), ujianId, ujian, req.data?.versi, req.data?.paksa === true, namaAdmin));
  if (aksi === "matriks") {
    const olahan = await ambilOlahan(db(), ujianId, req.data?.versi);
    const matriks = await bacaMatriks(db(), ujianId, ujian, Date.now());
    if (matriksBerubah(matriks, olahan)) throw new HttpsError("failed-precondition", JAWABAN_BERUBAH);
    return matriksTanpaNama(matriks, olahan);
  }

  // Jawaban terakhir masih diterima sampai tenggang habis; menghitung lebih cepat melewatkan pengerjaan yang baru berakhir.
  const tenggang = sisa + TENGGANG_MS;
  if (tenggang > 0) await new Promise((selesai) => setTimeout(selesai, tenggang + 50));
  return terkunci<object>(() => (ujian.pengaturan?.metodeSkor === "irt" ? hitungIrt(db(), ujianId, ujian, namaAdmin) : hitungBobot(db(), ujianId, ujian)));
});
