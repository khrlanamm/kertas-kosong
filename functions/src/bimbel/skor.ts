/**
 * Skor peserta: membangun `program/{pid}/skor/{uid}` dari sumbernya (kontrak bagian 4.10, invarian 11, A-21, A-30, A-51).
 *
 * `skor.poin = Σ(absen.poinDasar + absen.poinBonus) + skor.abstrak + skor.hadiah + skor.koreksi`, tanpa klem. `putuskan` (terima)
 * dan `hitungUlangSkor` membangun ulang angka ini lewat `bangunSkorUntuk`.
 *
 * Bagian MURNI (`sumberDariDokumen`, `susunDokumenSkor`) tidak menyentuh Firestore dan diuji unit. Bagian transaksi:
 * - `siapkanSkor`: HANYA membaca (absen, koreksi, abstrak, hadiah, skor lama, keanggotaan, program) lalu memutuskan.
 * - `terapkanSkor`: HANYA menulis. Dipisah supaya pemanggil yang punya bacaan lain (mis. `putuskan`) bisa menaruh
 *   semua bacaan SEBELUM tulisan pertama, syarat transaksi Firestore.
 * - `bangunSkorUntuk`: keduanya berurutan, untuk pemanggil yang tidak punya bacaan lain.
 */
import { FieldValue, type DocumentData, type DocumentReference, type Firestore, type Transaction } from "firebase-admin/firestore";
import { HttpsError } from "firebase-functions/v2/https";
import { idDokumen } from "../akses.js";
import { refProgram } from "./program/umum.js";
import { bangunSkor, poinAbsen, type AbsenPoin, type Skor } from "./poin.js";
import { KOLEKSI, POIN_BAWAAN, namaTampil, type PengaturanPoin, type TampilNama } from "./skema.js";

/** Sumber mentah skor: satu unsur per dokumen `absen`, `koreksi`, `abstrak` yang diterima, dan `hadiah`. */
export interface SumberSkor {
  absen: AbsenPoin[];
  koreksi: number[];
  abstrakDiterima: number[];
  /** Tidak ada = kosong (pemanggil dan tes yang dibuat sebelum kampanye poin). */
  hadiah?: number[];
}

/** Dokumen `skor/{uid}` tanpa `diperbarui` (diisi `FieldValue.serverTimestamp()` saat menulis). */
export interface DokumenSkor extends Skor {
  uid: string;
  /** Nama tampil menurut `program.tampilNama`. */
  nama: string;
  kelas: string | null;
}

/** Alasan tidak menulis: tanpa sumber (`kosong`), skor contoh (`skorUji`), bukan anggota, atau sudah sama (`tidakBerubah`, hanya bila diminta). */
export type AlasanDilewati = "kosong" | "skorUji" | "bukanAnggota" | "tidakBerubah";

export type HasilSusunSkor = { aksi: "tulis"; dokumen: DokumenSkor } | { aksi: "lewati"; alasan: AlasanDilewati };

export interface MasukanSusunSkor {
  uid: string;
  /** Nama lengkap (`keanggotaan.nama`). */
  nama: string;
  kelas: string | null;
  tampilNama: TampilNama | string | null | undefined;
  sumber: SumberSkor;
  /** Data `skor/{uid}` yang ada sekarang, null bila belum ada. */
  skorLama: DocumentData | null;
  /** Tulis skor nol bila tidak ada sumber sama sekali dan skor belum ada. */
  buatBilaKosong?: boolean;
}

/** Awalan uid peserta data contoh (`uidUji` di program/isiDataUji.ts). */
export const AWALAN_UID_UJI = "uji-";

/** Apakah `uid` milik peserta data contoh. Uid akun sungguhan hanya berisi huruf dan angka, jadi tidak pernah cocok. */
export const adalahUidUji = (uid: string): boolean => uid.startsWith(AWALAN_UID_UJI);

const angkaTerhingga = (v: unknown): number | null => (typeof v === "number" && Number.isFinite(v) ? v : null);

/**
 * Ubah data mentah dokumen menjadi sumber skor. Murni dan tahan data jelek: angka yang hilang atau bukan angka
 * terhingga dibaca nol; `poinDasar` yang hilang (dokumen lama) dihitung dari pengaturan poin program. Hanya abstrak
 * berstatus `diterima` yang dihitung, dengan `poin` yang tersimpan di dokumennya (bukan pengaturan sekarang).
 */
export function sumberDariDokumen(
  mentah: {
    absen: readonly DocumentData[];
    koreksi: readonly DocumentData[];
    abstrak: readonly DocumentData[];
    /** Dokumen `hadiah` milik uid; tidak ada = kosong (pemanggil yang tidak menyentuh hadiah). */
    hadiah?: readonly DocumentData[];
  },
  poinProgram?: Partial<PengaturanPoin> | null,
): SumberSkor {
  const konfig = {
    hadir: angkaTerhingga(poinProgram?.hadir) ?? POIN_BAWAAN.hadir,
    lintasKelas: angkaTerhingga(poinProgram?.lintasKelas) ?? POIN_BAWAAN.lintasKelas,
  };
  return {
    absen: mentah.absen.map((a) => {
      const lintas = a.lintasKelas === true;
      return {
        poinDasar: angkaTerhingga(a.poinDasar) ?? poinAbsen(lintas, konfig),
        poinBonus: angkaTerhingga(a.poinBonus) ?? 0,
        lintas,
      };
    }),
    koreksi: mentah.koreksi.map((k) => angkaTerhingga(k.delta) ?? 0),
    abstrakDiterima: mentah.abstrak.filter((a) => a.status === "diterima").map((a) => angkaTerhingga(a.poin) ?? 0),
    hadiah: (mentah.hadiah ?? []).map((h) => angkaTerhingga(h.poin) ?? 0),
  };
}

/**
 * Susun dokumen skor dari data mentah. Aturan:
 * - skor lama bertanda `uji: true` milik peserta data contoh (`adalahUidUji`): JANGAN menimpa, juga bila sudah punya sumber
 *   (A-216). Poin contohnya tidak punya `absen` pendukung, jadi membangun ulang dari satu koreksi menghapus poin itu;
 * - ada absen, koreksi, abstrak diterima, atau hadiah: skor dibangun ulang dari sumbernya (poin tanpa klem);
 * - tanpa sumber dan skor lama bertanda `uji: true`: JANGAN menimpa, walau `buatBilaKosong`;
 * - tanpa sumber dan skor lama ada (bukan uji): ditulis ulang sebagai skor nol;
 * - tanpa sumber dan skor belum ada: dilewati, kecuali `buatBilaKosong` (skor nol).
 */
export function susunDokumenSkor(m: MasukanSusunSkor): HasilSusunSkor {
  const { sumber } = m;
  const kosong =
    sumber.absen.length === 0 &&
    sumber.koreksi.length === 0 &&
    sumber.abstrakDiterima.length === 0 &&
    (sumber.hadiah ?? []).length === 0;
  if (m.skorLama?.uji === true && (kosong || adalahUidUji(m.uid))) return { aksi: "lewati", alasan: "skorUji" };
  if (kosong && m.skorLama === null && m.buatBilaKosong !== true) return { aksi: "lewati", alasan: "kosong" };
  const mode: TampilNama = m.tampilNama === "lengkap" ? "lengkap" : "singkat";
  return {
    aksi: "tulis",
    dokumen: { uid: m.uid, nama: namaTampil(m.nama, mode), kelas: m.kelas, ...bangunSkor(sumber) },
  };
}

const KOLOM_SKOR = ["nama", "kelas", "poin", "hadir", "lintas", "bonus", "abstrak", "hadiah", "koreksi"] as const;

/**
 * Apakah dokumen baru berbeda dari skor lama (atau skor lama belum ada atau masih bertanda uji). Skor lama tanpa kolom
 * `hadiah` (ditulis sebelum A-121) sama dengan `hadiah: 0`, jadi tidak ditulis ulang dan tidak dihitung "diperbaiki"
 * hanya karena kolom itu belum ada.
 */
export function skorBerubah(dokumen: DokumenSkor, skorLama: DocumentData | null): boolean {
  if (skorLama === null) return true;
  if (skorLama.uji !== undefined) return true;
  return KOLOM_SKOR.some((k) => (k === "hadiah" && skorLama[k] === undefined ? 0 : skorLama[k]) !== dokumen[k]);
}

/** Opsi `bangunSkorUntuk`. */
export interface OpsiBangunSkor {
  /**
   * Tulis skor nol bila uid belum punya poin dan skornya belum ada. Bawaan: hanya untuk orang yang pernah mengirim abstrak,
   * berapa pun yang sudah ditolak, karena daftar tinjauan memakai nama tampil dari `skor` (A-217).
   */
  buatBilaKosong?: boolean;
  /** Data program yang sudah dibaca pemanggil (menghemat satu bacaan). */
  program?: DocumentData;
  /**
   * Nama lengkap dan kelas yang berlaku SETELAH transaksi pemanggil, untuk pemanggil yang menulis `keanggotaan` di
   * transaksi yang sama. Tanpa ini, `keanggotaan/{uid}` dibaca dan harus menunjuk program ini.
   */
  anggota?: { nama: string; kelas: string | null };
  /**
   * Jangan menulis bila hasil bangun ulang sama dengan skor yang tersimpan (`berubah` false): hasilnya dilewati dengan alasan
   * `tidakBerubah`. Bawaan: selalu menulis, supaya `hitungUlangSkor` mengganti dokumen yang rusak secara utuh.
   */
  lewatiBilaSama?: boolean;
}

/** Opsi tulis `terapkanSkor`. */
export interface OpsiTerapkanSkor {
  /** Lewati tulisan bila rencana melaporkan `berubah` false. */
  lewatiBilaSama?: boolean;
}

/** Keputusan yang sudah dihitung (hasil `siapkanSkor`), belum ditulis. */
export interface RencanaSkor {
  ref: DocumentReference<DocumentData>;
  skorLama: DocumentData | null;
  hasil: HasilSusunSkor;
  berubah: boolean;
}

export interface HasilBangunSkor {
  /** `ditulis`: `skor/{uid}` ditulis; `dilewati`: tidak ada tulisan (lihat `alasan`). */
  aksi: "ditulis" | "dilewati";
  alasan?: AlasanDilewati;
  /** Skor yang ditulis (hanya bila `ditulis`). */
  skor?: DokumenSkor;
  /** Dokumen berbeda dari skor lama; untuk hitungan "diperbaiki" milik `hitungUlangSkor`. */
  berubah: boolean;
}

/**
 * Fase baca: kumpulkan `absen where uid`, `koreksi where uid`, `abstrak where uid` (disaring `diterima` di memori), dan
 * `hadiah where uid` (semuanya tanpa indeks komposit), skor lama, serta `keanggotaan/{uid}` dan `program` bila tidak diberikan
 * lewat `opsi`.
 * Hanya membaca, jadi aman dipanggil sebelum tulisan lain dalam transaksi yang sama.
 */
export async function siapkanSkor(
  tx: Transaction,
  db: Firestore,
  programId: string,
  uid: string,
  opsi: OpsiBangunSkor = {},
): Promise<RencanaSkor> {
  const refProg = refProgram(db, programId);
  const idUid = idDokumen(uid, "uid");
  const refSkor = refProg.collection(KOLEKSI.skor).doc(idUid);
  const refAnggota = db.collection(KOLEKSI.keanggotaan).doc(idUid);
  // BERURUTAN, bukan `Promise.all`: bila transaksi dibatalkan karena berebut dokumen, bacaan paralel yang masih berjalan
  // dijawab "Transaction is invalid or closed" (INVALID_ARGUMENT) dan bisa mengalahkan ABORTED yang sebenarnya, sehingga
  // transaksi tidak diulang (lihat `bacaSumberMentah` di presensi/umum.ts).
  const snapProgram = opsi.program === undefined ? await tx.get(refProg) : null;
  const snapAnggota = opsi.anggota === undefined ? await tx.get(refAnggota) : null;
  const snapSkor = await tx.get(refSkor);
  const snapAbsen = await tx.get(refProg.collection(KOLEKSI.absen).where("uid", "==", idUid));
  const snapKoreksi = await tx.get(refProg.collection(KOLEKSI.koreksi).where("uid", "==", idUid));
  const snapAbstrak = await tx.get(refProg.collection(KOLEKSI.abstrak).where("uid", "==", idUid));
  const snapHadiah = await tx.get(refProg.collection(KOLEKSI.hadiah).where("uid", "==", idUid));

  let program: DocumentData;
  if (opsi.program !== undefined) program = opsi.program;
  else if (snapProgram !== null && snapProgram.exists) program = snapProgram.data() ?? {};
  else throw new HttpsError("not-found", "Program tidak ditemukan.");

  const skorLama = snapSkor.exists ? (snapSkor.data() ?? {}) : null;

  let anggota: { nama: string; kelas: string | null } | null = null;
  if (opsi.anggota !== undefined) anggota = opsi.anggota;
  else if (snapAnggota !== null && snapAnggota.exists && snapAnggota.get("programId") === programId) {
    const nama = snapAnggota.get("nama");
    const kelas = snapAnggota.get("kelas");
    anggota = { nama: typeof nama === "string" ? nama : "", kelas: typeof kelas === "string" ? kelas : null };
  }
  if (anggota === null) {
    return { ref: refSkor, skorLama, hasil: { aksi: "lewati", alasan: "bukanAnggota" }, berubah: false };
  }

  const sumber = sumberDariDokumen(
    {
      absen: snapAbsen.docs.map((d) => d.data()),
      koreksi: snapKoreksi.docs.map((d) => d.data()),
      abstrak: snapAbstrak.docs.map((d) => d.data()),
      hadiah: snapHadiah.docs.map((d) => d.data()),
    },
    typeof program.poin === "object" && program.poin !== null ? (program.poin as Partial<PengaturanPoin>) : null,
  );
  const hasil = susunDokumenSkor({
    uid: idUid,
    nama: anggota.nama,
    kelas: anggota.kelas,
    tampilNama: typeof program.tampilNama === "string" ? program.tampilNama : null,
    sumber,
    skorLama,
    buatBilaKosong: opsi.buatBilaKosong === true || !snapAbstrak.empty,
  });
  return { ref: refSkor, skorLama, hasil, berubah: hasil.aksi === "tulis" && skorBerubah(hasil.dokumen, skorLama) };
}

/**
 * Fase tulis: menulis rencana dengan `tx.set` (mengganti seluruh dokumen). Dipanggil setelah semua bacaan selesai. Dengan
 * `lewatiBilaSama`, rencana yang tidak mengubah apa pun tidak ditulis ulang (menghemat tulisan saat `putuskan` mengulang keputusan).
 */
export function terapkanSkor(tx: Transaction, rencana: RencanaSkor, opsi: OpsiTerapkanSkor = {}): HasilBangunSkor {
  const { hasil } = rencana;
  if (hasil.aksi === "lewati") return { aksi: "dilewati", alasan: hasil.alasan, berubah: false };
  if (opsi.lewatiBilaSama === true && !rencana.berubah) return { aksi: "dilewati", alasan: "tidakBerubah", berubah: false };
  tx.set(rencana.ref, { ...hasil.dokumen, diperbarui: FieldValue.serverTimestamp() });
  return { aksi: "ditulis", skor: hasil.dokumen, berubah: rencana.berubah };
}

/**
 * Bangun ulang `skor/{uid}` di dalam transaksi `tx` (dipakai `putuskan` dan `hitungUlangSkor`). Seluruh bacaan
 * dilakukan lebih dulu, lalu satu `tx.set`. Pemanggil tidak boleh sudah menulis apa pun di `tx` ini; bila punya
 * tulisan atau bacaan lain, pakai `siapkanSkor` dan `terapkanSkor` terpisah.
 */
export async function bangunSkorUntuk(
  tx: Transaction,
  db: Firestore,
  programId: string,
  uid: string,
  opsi: OpsiBangunSkor = {},
): Promise<HasilBangunSkor> {
  return terapkanSkor(tx, await siapkanSkor(tx, db, programId, uid, opsi), { lewatiBilaSama: opsi.lewatiBilaSama === true });
}
