/**
 * Bagian murni `hitungUlangSkor` (kontrak bagian 8.6; A-51, A-73, A-80): keputusan per uid, halaman berkursor yang
 * menggabungkan dua sumber, dan ringkasan hasil satu halaman. Tanpa Firestore; diuji di test/unit/hitungulang-murni.test.mjs.
 */
import type { DocumentData } from "firebase-admin/firestore";
import { HttpsError } from "firebase-functions/v2/https";
import { jalankanBerbatas, namaLengkap, type HasilKerja } from "../pendaftar/umum.js";
import { pesertaDiterima } from "../presensi/umum.js";
import { idDokumenAman, idKelasValid, type KeluaranHitungUlangSkor } from "../skema.js";

/** Pesan kontrak bila sebagian uid gagal dihitung dengan galat yang bukan `HttpsError`. */
export const PESAN_SEBAGIAN_GAGAL = "Sebagian skor belum terhitung. Coba lagi.";

/** Nama pengganti bila pendaftar tidak punya nama (sama dengan `putuskan`). */
const TANPA_NAMA = "Tanpa nama";

// ---------------------------------------------------------------------------------------------
// Keputusan per uid
// ---------------------------------------------------------------------------------------------

/**
 * `program/{pid}/pendaftar/{uid}` berstatus `diterima` sebagai peserta. Peran yang kosong (dokumen lama) dibaca `peserta`
 * (kontrak 4.2); nilai lain yang bukan `peserta` tidak.
 */
export function pendaftarPesertaDiterima(pendaftar: DocumentData | undefined): boolean {
  if (pendaftar === undefined || pendaftar.status !== "diterima") return false;
  const peran: unknown = pendaftar.peran;
  return peran === undefined || peran === null || peran === "" || peran === "peserta";
}

export type KeputusanSkorUid =
  | { aksi: "hapus" }
  | {
      aksi: "bangun";
      /** Nama lengkap yang dipakai untuk membangun skor. */
      nama: string;
      kelas: string | null;
      /** Nama yang harus ditulis ke `keanggotaan.nama` (berbeda dari yang tersimpan), atau null bila keanggotaan tidak disentuh. */
      namaAnggotaBaru: string | null;
    };

/**
 * Apa yang dilakukan pada skor satu uid. Peserta diterima program ini = `keanggotaan` menunjuk program ini sebagai peserta
 * `diterima` ATAU pendaftar program ini berstatus `diterima` sebagai peserta; skor dihapus hanya bila KEDUANYA bukan.
 * - Menurut keanggotaan: bangun dengan kelas keanggotaan dan nama lengkap dari pendaftar (bila terisi), yang juga disegarkan
 *   ke keanggotaan bila berbeda.
 * - Hanya menurut pendaftar (keanggotaan tidak ada, sudah ditimpa pendaftaran baru setelah program ini berakhir, atau janggal
 *   tidak sejalan dengan pendaftar): bangun dengan nama dan kelas dari pendaftar; keanggotaan tidak dipakai dan tidak disentuh.
 */
export function putuskanSkorUid(m: { programId: string; anggota: DocumentData | undefined; pendaftar: DocumentData | undefined }): KeputusanSkorUid {
  const peserta = pesertaDiterima(m.anggota, m.programId);
  if (peserta !== null) {
    const nama = namaLengkap(m.pendaftar, peserta.nama);
    return { aksi: "bangun", nama, kelas: peserta.kelas, namaAnggotaBaru: nama !== peserta.nama ? nama : null };
  }
  if (!pendaftarPesertaDiterima(m.pendaftar)) return { aksi: "hapus" };
  const kelas: unknown = m.pendaftar?.kelas;
  return { aksi: "bangun", nama: namaLengkap(m.pendaftar, TANPA_NAMA), kelas: idKelasValid(kelas) ? kelas : null, namaAnggotaBaru: null };
}

// ---------------------------------------------------------------------------------------------
// Halaman berkursor
// ---------------------------------------------------------------------------------------------

/**
 * Hasil satu kueri berkursor (urut id dokumen, setelah kursor, paling banyak `ukuran + 1`). `calon`: uid itu perlu diperiksa
 * (dokumen yang bukan calon tetap dihitung supaya kursor maju). `penuh`: kueri mengembalikan `ukuran + 1` dokumen, jadi
 * mungkin masih ada dokumen setelah yang terakhir.
 */
export interface SumberHalaman {
  entri: readonly { id: string; calon: boolean }[];
  penuh: boolean;
}

/**
 * Gabungkan beberapa sumber berkursor menjadi satu halaman uid (urut, tanpa duplikat, paling banyak `ukuran`).
 *
 * Sumber yang `penuh` hanya diketahui lengkap sampai id terakhirnya, jadi calon di luar batas terkecil itu ditunda ke halaman
 * berikutnya. `lanjut` = uid terakhir halaman bila calon melebihi `ukuran`; batas itu bila masih ada sumber penuh; null bila
 * semua sumber habis. Kursor selalu maju. Id yang bukan id dokumen aman tidak mungkin ditulis fungsi mana pun dan tidak bisa
 * dikirim sebagai `setelahUid`, jadi dilewati dan tidak pernah menjadi `lanjut`.
 */
export function susunHalaman(sumber: readonly SumberHalaman[], ukuran: number): { halaman: string[]; lanjut: string | null } {
  let batas: string | null = null;
  const calon = new Set<string>();
  for (const s of sumber) {
    let ujung: string | null = null;
    for (const e of s.entri) {
      if (!idDokumenAman(e.id)) continue;
      if (ujung === null || e.id > ujung) ujung = e.id;
      if (e.calon) calon.add(e.id);
    }
    if (s.penuh && ujung !== null && (batas === null || ujung < batas)) batas = ujung;
  }
  const dalamBatas = [...calon].filter((u) => batas === null || u <= batas).sort();
  if (dalamBatas.length > ukuran) {
    const halaman = dalamBatas.slice(0, ukuran);
    return { halaman, lanjut: halaman[halaman.length - 1] ?? null };
  }
  return { halaman: dalamBatas, lanjut: batas };
}

// ---------------------------------------------------------------------------------------------
// Ringkasan satu halaman
// ---------------------------------------------------------------------------------------------

/**
 * Lipat hasil per uid satu halaman menjadi keluaran callable. Kegagalan TIDAK ditelan: bila ada uid yang gagal, galat
 * pertama (menurut urutan halaman) dilempar, `HttpsError` apa adanya dan selain itu `internal` berpesan kontrak (pesan asli
 * tidak diteruskan), sehingga UI tidak maju melewati uid yang belum terhitung. `catat` menerima jumlah saja.
 */
export function ringkasHalaman(
  hasil: readonly HasilKerja<boolean>[],
  lanjut: string | null,
  catat?: (info: { gagal: number; diperiksa: number }) => void,
): KeluaranHitungUlangSkor {
  let diperbaiki = 0;
  let gagal = 0;
  let galatPertama: unknown;
  for (const h of hasil) {
    if (h.ok) {
      if (h.nilai) diperbaiki += 1;
    } else {
      if (gagal === 0) galatPertama = h.galat;
      gagal += 1;
    }
  }
  if (gagal > 0) {
    catat?.({ gagal, diperiksa: hasil.length });
    throw galatPertama instanceof HttpsError ? galatPertama : new HttpsError("internal", PESAN_SEBAGIAN_GAGAL);
  }
  return { diperiksa: hasil.length, diperbaiki, lanjut };
}

/**
 * Jalankan `hitung` untuk tiap uid satu halaman (paling banyak `konkurensi` serentak) lalu ringkas hasilnya. Kegagalan satu
 * uid tidak menghentikan uid lain di halaman itu, tetapi membuat seluruh panggilan gagal (`ringkasHalaman`).
 */
export async function jalankanHalaman(
  halaman: readonly string[],
  lanjut: string | null,
  konkurensi: number,
  hitung: (uid: string) => Promise<boolean>,
  catat?: (info: { gagal: number; diperiksa: number }) => void,
): Promise<KeluaranHitungUlangSkor> {
  return ringkasHalaman(await jalankanBerbatas(halaman, konkurensi, (u) => hitung(u)), lanjut, catat);
}
