/**
 * Kampanye poin (admin): `kelolaPresensi.kampanyeSimpan`, `hadiahAtur`, dan `kampanyeBatal` (kontrak bagian 4, 8.6).
 *
 * Satu kampanye (`kampanye/{idKampanye}`) memberi poin hadiah kepada beberapa peserta; tiap peserta satu dokumen
 * `hadiah/{idKampanye}_{uid}` yang memuat salinan judul kampanye, supaya riwayat poin peserta cukup membaca dokumen miliknya.
 * `skor.hadiah` = jumlah poin semua hadiah peserta itu, dan masuk ke `skor.poin`.
 *
 * Program harus bimbel dan belum dihapus; program yang sudah selesai tetap boleh (sama dengan `koreksi`, A-80). Pemanggil
 * harus admin. Skor diperbarui bertahap (`ubahHadiah`); skor yang hilang atau rusak dibangun ulang dari sumbernya di dalam
 * transaksi yang sama, dengan perubahan hadiah ikut dihitung.
 */
import {
  FieldValue,
  Timestamp,
  getFirestore,
  type DocumentData,
  type DocumentReference,
  type Firestore,
  type Transaction,
} from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { idDokumen, wajibAdmin, wajibMasuk } from "../../akses.js";
import { bebasDuplikatBila } from "../pendaftar/umum.js";
import { ubahHadiah, type Skor } from "../poin.js";
import { muatProgram, refProgram } from "../program/umum.js";
import { terapkanSkor } from "../skor.js";
import {
  BATAS,
  CALLABLE,
  KOLEKSI,
  periksaMasukan,
  type KeluaranPresensiHadiahAtur,
  type KeluaranPresensiKampanyeBatal,
  type KeluaranPresensiKampanyeSimpan,
  type MasukanPresensiHadiahAtur,
  type MasukanPresensiKampanyeBatal,
  type MasukanPresensiKampanyeSimpan,
} from "../skema.js";
import { terapkanBerurutan } from "./bonus.js";
import {
  GALAT_HADIAH_TENGGAT,
  GALAT_JUDUL_KAMPANYE_PENDEK,
  GALAT_KAMPANYE_DIBATALKAN,
  GALAT_KAMPANYE_TIDAK_ADA,
  idHadiah,
  poinHadiahTersimpan,
  rencanaHadiah,
  selisihKampanye,
  statusKampanye,
  ubahanKampanye,
  type RencanaHadiah,
} from "./hadiahMurni.js";
import {
  TENGGAT_ULANG_MS,
  bacaSumberMentah,
  jalankanTransaksi,
  kolomSkor,
  pesertaDiterima,
  potong,
  refKeanggotaan,
  refSkor,
  rencanaDariHasil,
  skorDariDokumen,
  susunUlangSkor,
  wajibProgramBimbelBelumDihapus,
  type SumberMentah,
} from "./umum.js";

type Butir = MasukanPresensiHadiahAtur["daftar"][number];

function refKampanye(db: Firestore, programId: string, idKampanye: string): DocumentReference<DocumentData> {
  return refProgram(db, programId).collection(KOLEKSI.kampanye).doc(idDokumen(idKampanye, "idKampanye"));
}

function refHadiah(db: Firestore, programId: string, idKampanye: string, uid: string): DocumentReference<DocumentData> {
  return refProgram(db, programId).collection(KOLEKSI.hadiah).doc(idHadiah(idKampanye, idDokumen(uid, "uid")));
}

/** Admin, masukan sah, dan program bimbel yang belum dihapus. Mengembalikan uid pemanggil dan data program. */
async function gerbangAdmin(req: CallableRequest): Promise<{ uid: string; db: Firestore; program: DocumentData }> {
  const uid = wajibMasuk(req);
  await wajibAdmin(uid);
  const data: unknown = req.data;
  bebasDuplikatBila(typeof data === "object" && data !== null ? (data as { daftar?: unknown }).daftar : undefined, "uid");
  const galat = periksaMasukan(CALLABLE.kelolaPresensi, data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0]);
  const db = getFirestore();
  const { data: program } = await muatProgram(db, (data as { programId: string }).programId);
  wajibProgramBimbelBelumDihapus(program);
  return { uid, db, program };
}

/** Kampanye harus ada dan belum dibatalkan (dibaca di dalam transaksi). */
function wajibKampanyeAktif(data: DocumentData | null): DocumentData {
  const status = statusKampanye(data);
  if (status === null || data === null) throw new HttpsError("not-found", GALAT_KAMPANYE_TIDAK_ADA);
  if (status === "dibatalkan") throw new HttpsError("failed-precondition", GALAT_KAMPANYE_DIBATALKAN);
  return data;
}

// ---------------------------------------------------------------------------------------------
// Skor satu peserta setelah hadiahnya berubah
// ---------------------------------------------------------------------------------------------

interface BacaanSkor {
  refSkorDok: DocumentReference<DocumentData>;
  skorLama: DocumentData | null;
  anggota: { nama: string; kelas: string | null } | null;
  /** Skor sesudah perubahan bertahap, atau null bila harus dibangun ulang. */
  skorBaru: Skor | null;
}

/** Skor bertahap: null bila skor hilang, rusak, atau hitungan tidak konsisten (`RangeError`): pemanggil membangun ulang. */
function skorBertahap(skorLama: DocumentData | null, poinLama: number, poinBaru: number): Skor | null {
  const ada = skorDariDokumen(skorLama);
  if (ada === null) return null;
  try {
    return ubahHadiah(ada, poinLama, poinBaru);
  } catch (galat) {
    if (galat instanceof RangeError) return null;
    throw galat;
  }
}

/**
 * Tulis skor satu peserta: bertahap bila bisa, selain itu dibangun ulang dari `sumber` dengan `hadiahBaru` (null = dokumen
 * hadiah itu dibuang) ikut dihitung. Tanpa keanggotaan dan tanpa skor sah, tidak ada yang ditulis (orang itu sudah bukan
 * peserta; `hitungUlangSkor` merapikan sisanya).
 */
function tulisSkor(
  tx: Transaction,
  program: DocumentData,
  uid: string,
  idDokHadiah: string,
  b: BacaanSkor,
  sumber: SumberMentah | null,
  hadiahBaru: DocumentData | null,
): void {
  if (b.skorBaru !== null) {
    tx.update(b.refSkorDok, { ...kolomSkor(b.skorBaru), diperbarui: FieldValue.serverTimestamp() });
    return;
  }
  if (sumber === null || b.anggota === null) return;
  const hasil = susunUlangSkor({
    uid,
    anggota: b.anggota,
    program,
    skorLama: b.skorLama,
    sumber,
    ubahHadiah: { id: idDokHadiah, data: hadiahBaru },
  });
  terapkanSkor(tx, rencanaDariHasil(b.refSkorDok, b.skorLama, hasil));
}

// ---------------------------------------------------------------------------------------------
// kampanyeSimpan
// ---------------------------------------------------------------------------------------------

/**
 * `kampanyeSimpan {programId, idKampanye, judul, keterangan, sumber?}`: buat kampanye (id dari klien, kunci idempoten) atau
 * ubah judul, keterangan, dan sumbernya. Kampanye yang dibatalkan ditolak. Judul dan keterangan dipangkas; judul minimal
 * `BATAS.kampanyeJudulMin` karakter setelah dipangkas. Bila kampanye sudah ada, judul di semua dokumen `hadiah` kampanye itu
 * disamakan dengan judul kampanye (juga memperbaiki salinan yang tertinggal dari penyimpanan sebelumnya).
 */
export async function kampanyeSimpan(req: CallableRequest): Promise<unknown> {
  const { uid, db } = await gerbangAdmin(req);
  const m = req.data as MasukanPresensiKampanyeSimpan;
  const judul = m.judul.trim();
  if (judul.length < BATAS.kampanyeJudulMin) throw new HttpsError("invalid-argument", GALAT_JUDUL_KAMPANYE_PENDEK);
  const keterangan = m.keterangan.trim();
  const ref = refKampanye(db, m.programId, m.idKampanye);

  const dibuat = await jalankanTransaksi(db, async (tx): Promise<boolean> => {
    const snap = await tx.get(ref);
    const sekarang = Timestamp.fromMillis(Date.now());
    if (!snap.exists) {
      tx.create(ref, {
        judul,
        keterangan,
        status: "aktif",
        sumber: m.sumber ?? null,
        jumlahPenerima: 0,
        totalPoin: 0,
        dibuat: sekarang,
        dibuatOlehUid: uid,
        diperbarui: sekarang,
        diperbaruiOlehUid: uid,
      });
      return true;
    }
    const lama = wajibKampanyeAktif(snap.data() ?? {});
    const ubah = ubahanKampanye(lama, { judul, keterangan, sumber: m.sumber });
    if (Object.keys(ubah).length > 0) tx.update(ref, { ...ubah, diperbarui: sekarang, diperbaruiOlehUid: uid });
    return false;
  });

  if (!dibuat) await samakanJudulHadiah(db, m.programId, m.idKampanye, judul);
  const keluaran: KeluaranPresensiKampanyeSimpan = { dibuat };
  return keluaran;
}

/** Samakan `judul` di dokumen `hadiah` kampanye ini (paling banyak 300 peserta; hanya yang berbeda yang ditulis). */
async function samakanJudulHadiah(db: Firestore, programId: string, idKampanye: string, judul: string): Promise<void> {
  const snap = await refProgram(db, programId)
    .collection(KOLEKSI.hadiah)
    .where("kampanyeId", "==", idKampanye)
    .limit(BATAS.limitDaftar300)
    .get();
  const beda = snap.docs.filter((d) => d.get("judul") !== judul);
  for (const potongan of potong(beda, 400)) {
    const batch = db.batch();
    for (const d of potongan) batch.update(d.ref, { judul });
    await batch.commit();
  }
}

// ---------------------------------------------------------------------------------------------
// hadiahAtur
// ---------------------------------------------------------------------------------------------

interface HasilPotongan {
  diperbarui: number;
  dilewati: { uid: string; alasan: string }[];
}

/**
 * Satu potongan (paling banyak 20 peserta), SATU transaksi: semua perubahan potongan ini tertulis atau tidak satu pun.
 * Semua bacaan (kampanye, hadiah, keanggotaan, skor, dan sumber skor yang perlu dibangun ulang) sebelum tulisan pertama.
 */
async function aturPotongan(
  db: Firestore,
  program: DocumentData,
  pelaku: string,
  programId: string,
  idKampanye: string,
  potongan: readonly Butir[],
  tenggatMs: number,
): Promise<HasilPotongan> {
  return jalankanTransaksi(
    db,
    async (tx) => {
      const refKamp = refKampanye(db, programId, idKampanye);
      const butir = potongan.map((item) => ({
        item,
        refHad: refHadiah(db, programId, idKampanye, item.uid),
        refAng: refKeanggotaan(db, item.uid),
        refSkorDok: refSkor(db, programId, item.uid),
      }));
      const snaps = await tx.getAll(refKamp, ...butir.flatMap((b) => [b.refHad, b.refAng, b.refSkorDok]));
      const kampanye = wajibKampanyeAktif(snaps[0].exists ? (snaps[0].data() ?? {}) : null);
      const judul = typeof kampanye.judul === "string" ? kampanye.judul : "";

      const dilewati: { uid: string; alasan: string }[] = [];
      const kerja: { b: (typeof butir)[number]; r: Exclude<RencanaHadiah, { jenis: "tetap" | "lewati" }>; baca: BacaanSkor }[] = [];
      butir.forEach((b, i) => {
        const snapHad = snaps[1 + 3 * i];
        const snapAng = snaps[2 + 3 * i];
        const snapSkor = snaps[3 + 3 * i];
        const anggota = pesertaDiterima(snapAng.exists ? snapAng.data() : undefined, programId);
        const r = rencanaHadiah(snapHad.exists ? (snapHad.data() ?? {}) : null, b.item, anggota !== null);
        if (r.jenis === "tetap") return;
        if (r.jenis === "lewati") return void dilewati.push({ uid: b.item.uid, alasan: r.alasan });
        const skorLama = snapSkor.exists ? (snapSkor.data() ?? {}) : null;
        const poinLama = r.jenis === "buat" ? 0 : r.poinLama;
        const poinBaru = r.jenis === "hapus" ? 0 : r.poinBaru;
        kerja.push({ b, r, baca: { refSkorDok: b.refSkorDok, skorLama, anggota, skorBaru: skorBertahap(skorLama, poinLama, poinBaru) } });
      });

      // Bacaan pemulihan BERURUTAN (lihat `bacaSumberMentah`), hanya untuk peserta yang skornya perlu dibangun ulang.
      const sumber: (SumberMentah | null)[] = [];
      for (const k of kerja) {
        const perlu = k.baca.skorBaru === null && k.baca.anggota !== null;
        sumber.push(perlu ? await bacaSumberMentah(tx, db, programId, k.b.item.uid) : null);
      }

      const waktu = Timestamp.fromMillis(Date.now());
      let selisihPoin = 0;
      let selisihPenerima = 0;
      kerja.forEach(({ b, r, baca }, i) => {
        const s = selisihKampanye(r);
        selisihPoin += s.poin;
        selisihPenerima += s.penerima;
        let dokBaru: DocumentData | null = null;
        if (r.jenis === "buat") {
          dokBaru = { uid: b.item.uid, kampanyeId: idKampanye, judul, catatan: r.catatan, poin: r.poinBaru, olehUid: pelaku, waktu, diperbarui: waktu };
          tx.create(b.refHad, dokBaru);
        } else if (r.jenis === "ubah") {
          const ubah = { judul, catatan: r.catatan, poin: r.poinBaru, olehUid: pelaku, diperbarui: waktu };
          tx.update(b.refHad, ubah);
          dokBaru = { uid: b.item.uid, kampanyeId: idKampanye, ...ubah };
        } else {
          tx.delete(b.refHad);
        }
        tulisSkor(tx, program, b.item.uid, b.refHad.id, baca, sumber[i], dokBaru);
      });
      if (kerja.length > 0) {
        tx.update(refKamp, {
          jumlahPenerima: FieldValue.increment(selisihPenerima),
          totalPoin: FieldValue.increment(selisihPoin),
          diperbarui: waktu,
          diperbaruiOlehUid: pelaku,
        });
      }
      return { diperbarui: kerja.length, dilewati };
    },
    tenggatMs,
  );
}

/**
 * `hadiahAtur {programId, idKampanye, daftar:[{uid, poin, catatan}]}` (≤ 100, bebas duplikat): nilai MUTLAK per peserta,
 * `poin` 0 = keluarkan dari kampanye. Penerima baru dan perubahan nilai hanya untuk peserta diterima program ini; yang
 * bukan dilewati (bukan galat) dan dikembalikan di `dilewati`. Potongan 20 peserta per transaksi, berurutan, dengan satu
 * tenggat untuk seluruh permintaan (setengah timeout): sesudahnya potongan baru tidak dimulai dan galatnya
 * `deadline-exceeded` ("Sebagian hadiah belum tersimpan. Kirim ulang."). Potongan yang sudah selesai tetap tertulis; karena
 * nilainya mutlak, klien aman mengirim ulang seluruh daftar. Keluaran `{diperbarui, dilewati}`.
 */
export async function hadiahAtur(req: CallableRequest): Promise<unknown> {
  const tenggatMs = Date.now() + TENGGAT_ULANG_MS;
  const { uid, db, program } = await gerbangAdmin(req);
  const m = req.data as MasukanPresensiHadiahAtur;

  // Kampanye diperiksa sekali di luar transaksi supaya galat "tidak ditemukan" datang sebelum potongan pertama; transaksi
  // tiap potongan tetap memeriksanya ulang (pembatalan serentak).
  const snapKamp = await refKampanye(db, m.programId, m.idKampanye).get();
  wajibKampanyeAktif(snapKamp.exists ? (snapKamp.data() ?? {}) : null);

  const dilewati: { uid: string; alasan: string }[] = [];
  let diperbarui = 0;
  try {
    diperbarui = await terapkanBerurutan(m.daftar, tenggatMs, async (potongan) => {
      const hasil = await aturPotongan(db, program, uid, m.programId, m.idKampanye, potongan, tenggatMs);
      dilewati.push(...hasil.dilewati);
      return hasil.diperbarui;
    });
  } catch (galat) {
    if (galat instanceof HttpsError && galat.code === "deadline-exceeded") throw new HttpsError("deadline-exceeded", GALAT_HADIAH_TENGGAT);
    throw galat;
  }
  const keluaran: KeluaranPresensiHadiahAtur = { diperbarui, dilewati };
  return keluaran;
}

// ---------------------------------------------------------------------------------------------
// kampanyeBatal
// ---------------------------------------------------------------------------------------------

/** Tarik satu potongan hadiah (sudah dibaca id-nya), SATU transaksi. Mengembalikan jumlah yang benar-benar dihapus. */
async function tarikPotongan(
  db: Firestore,
  program: DocumentData,
  pelaku: string,
  programId: string,
  idKampanye: string,
  refs: readonly DocumentReference<DocumentData>[],
  tenggatMs: number,
): Promise<number> {
  return jalankanTransaksi(
    db,
    async (tx) => {
      const refKamp = refKampanye(db, programId, idKampanye);
      const snapHad = await tx.getAll(...refs);
      const ada = snapHad.filter((s) => s.exists);
      const uidSasaran = ada.map((s) => String(s.get("uid")));
      const snapLain = uidSasaran.length === 0 ? [] : await tx.getAll(...uidSasaran.flatMap((u) => [refKeanggotaan(db, u), refSkor(db, programId, u)]));

      const kerja = ada.map((s, i) => {
        const snapAng = snapLain[2 * i];
        const snapSkor = snapLain[2 * i + 1];
        const anggota = pesertaDiterima(snapAng.exists ? snapAng.data() : undefined, programId);
        const skorLama = snapSkor.exists ? (snapSkor.data() ?? {}) : null;
        const poinLama = poinHadiahTersimpan(s.data());
        const baca: BacaanSkor = { refSkorDok: refSkor(db, programId, uidSasaran[i]), skorLama, anggota, skorBaru: skorBertahap(skorLama, poinLama, 0) };
        return { s, uid: uidSasaran[i], poinLama, baca };
      });
      const sumber: (SumberMentah | null)[] = [];
      for (const k of kerja) sumber.push(k.baca.skorBaru === null && k.baca.anggota !== null ? await bacaSumberMentah(tx, db, programId, k.uid) : null);

      let poin = 0;
      kerja.forEach((k, i) => {
        tx.delete(k.s.ref);
        tulisSkor(tx, program, k.uid, k.s.id, k.baca, sumber[i], null);
        poin += k.poinLama;
      });
      if (kerja.length > 0) {
        tx.update(refKamp, {
          jumlahPenerima: FieldValue.increment(-kerja.length),
          totalPoin: FieldValue.increment(-poin),
          diperbarui: Timestamp.fromMillis(Date.now()),
          diperbaruiOlehUid: pelaku,
        });
      }
      return kerja.length;
    },
    tenggatMs,
  );
}

/**
 * `kampanyeBatal {programId, idKampanye}`: tandai kampanye `dibatalkan` (memblokir `hadiahAtur` dan `kampanyeSimpan`), lalu
 * tarik semua hadiahnya, 20 peserta per transaksi, dengan skor dikembalikan. Tenggat setengah timeout: bila lewat sebelum
 * semua tertarik, keluaran `{ditarik, selesai: false}` dan klien memanggil lagi (aman diulang; kampanye yang sudah
 * dibatalkan melanjutkan penarikan). Keluaran `{ditarik, selesai}`.
 */
export async function kampanyeBatal(req: CallableRequest): Promise<unknown> {
  const tenggatMs = Date.now() + TENGGAT_ULANG_MS;
  const { uid, db, program } = await gerbangAdmin(req);
  const m = req.data as MasukanPresensiKampanyeBatal;
  const ref = refKampanye(db, m.programId, m.idKampanye);

  await jalankanTransaksi(
    db,
    async (tx) => {
      const snap = await tx.get(ref);
      const status = statusKampanye(snap.exists ? (snap.data() ?? {}) : null);
      if (status === null) throw new HttpsError("not-found", GALAT_KAMPANYE_TIDAK_ADA);
      if (status === "aktif") tx.update(ref, { status: "dibatalkan", diperbarui: Timestamp.fromMillis(Date.now()), diperbaruiOlehUid: uid });
    },
    tenggatMs,
  );

  const koleksi = refProgram(db, m.programId).collection(KOLEKSI.hadiah);
  let ditarik = 0;
  for (;;) {
    if (Date.now() >= tenggatMs) {
      const keluaran: KeluaranPresensiKampanyeBatal = { ditarik, selesai: false };
      return keluaran;
    }
    const snap = await koleksi.where("kampanyeId", "==", m.idKampanye).limit(BATAS.bonusPotonganTransaksi).select().get();
    if (snap.empty) break;
    const n = await tarikPotongan(db, program, uid, m.programId, m.idKampanye, snap.docs.map((d) => d.ref), tenggatMs);
    // Dokumen yang hilang di antara query dan transaksi (penarikan serentak) membuat n = 0; query berikutnya tidak lagi
    // menemukannya, jadi perulangan tetap berhenti.
    ditarik += n;
  }
  // Tidak ada hadiah lagi: penghitungnya 0, juga pada kampanye lama yang angkanya terlanjur melenceng (A-225).
  await jalankanTransaksi(
    db,
    async (tx) => {
      const snap = await tx.get(ref);
      if (!snap.exists || (snap.get("jumlahPenerima") === 0 && snap.get("totalPoin") === 0)) return;
      tx.update(ref, { jumlahPenerima: 0, totalPoin: 0, diperbarui: Timestamp.fromMillis(Date.now()), diperbaruiOlehUid: uid });
    },
    tenggatMs,
  );
  const keluaran: KeluaranPresensiKampanyeBatal = { ditarik, selesai: true };
  return keluaran;
}
