// Poin, skor, dan peringkat (kontrak bagian 4.9, 4.10, 5, amandemen A-30 dan A-51). Modul MURNI tanpa firestore.
//
// Makna kolom `Skor`: `hadir` dan `lintas` = JUMLAH KEJADIAN; `bonus`, `abstrak`, `hadiah`, `koreksi` = JUMLAH POIN;
// `poin = Σ poinDasar + bonus + abstrak + hadiah + koreksi` tanpa klem. Σ poinDasar tidak disimpan
// (poin − bonus − abstrak − hadiah − koreksi); `poinDasar` tiap absen sudah memuat tambahan `lintasKelas`.
import { BATAS, type PengaturanPoin } from "./skema.js";

export interface Skor {
  hadir: number;
  lintas: number;
  bonus: number;
  abstrak: number;
  hadiah: number;
  koreksi: number;
  poin: number;
}

export const SKOR_KOSONG: Readonly<Skor> = Object.freeze({ hadir: 0, lintas: 0, bonus: 0, abstrak: 0, hadiah: 0, koreksi: 0, poin: 0 });

export interface AbsenPoin {
  poinDasar: number;
  poinBonus: number;
  lintas: boolean;
}

function wajibBulat(nama: string, v: unknown, takNegatif: boolean): number {
  if (typeof v !== "number" || !Number.isSafeInteger(v) || (takNegatif && v < 0)) {
    throw new RangeError(`${nama} harus bilangan bulat${takNegatif ? " tak negatif" : ""}.`);
  }
  return v === 0 ? 0 : v; // buang -0
}

function pastikanTakNegatif(nama: string, v: number): void {
  if (v < 0) throw new RangeError(`Skor tidak konsisten: ${nama} menjadi negatif. Jalankan hitung ulang skor.`);
}

/** Poin dasar satu absen: `hadir` ditambah `lintasKelas` bila lintas kelas. */
export function poinAbsen(lintas: boolean, konfig: Pick<PengaturanPoin, "hadir" | "lintasKelas">): number {
  return konfig.hadir + (lintas ? konfig.lintasKelas : 0);
}

/** Nilai bonus mutlak: bilangan bulat 0..`bonusMaks`; selain itu `RangeError`. */
export function bonusValid(nilai: unknown, konfig: Pick<PengaturanPoin, "bonusMaks">): number {
  const pesan = `Bonus harus bilangan bulat 0 sampai ${konfig.bonusMaks}.`;
  if (typeof nilai !== "number" || !Number.isInteger(nilai) || nilai < 0 || nilai > konfig.bonusMaks) {
    throw new RangeError(pesan);
  }
  return nilai === 0 ? 0 : nilai;
}

/** Satu absen baru: `hadir`+1, `lintas`+1 bila lintas kelas, `poin` + poin dasar. */
export function tambahAbsen(skor: Skor, absen: { poinDasar: number; lintas: boolean }): Skor {
  const dasar = wajibBulat("poinDasar", absen.poinDasar, true);
  return {
    ...skor,
    hadir: skor.hadir + 1,
    lintas: skor.lintas + (absen.lintas ? 1 : 0),
    poin: skor.poin + dasar,
  };
}

/** Bonus satu absen berubah dari `lama` ke `baru` (nilai mutlak). */
export function ubahBonus(skor: Skor, lama: number, baru: number): Skor {
  const selisih = wajibBulat("bonus baru", baru, true) - wajibBulat("bonus lama", lama, true);
  const hasil = { ...skor, bonus: skor.bonus + selisih, poin: skor.poin + selisih };
  pastikanTakNegatif("bonus", hasil.bonus);
  return hasil;
}

/** Hapus satu absen: poin dasar dan bonusnya dikembalikan. */
export function hapusAbsen(skor: Skor, absen: AbsenPoin): Skor {
  const dasar = wajibBulat("poinDasar", absen.poinDasar, true);
  const bonus = wajibBulat("poinBonus", absen.poinBonus, true);
  const hasil: Skor = {
    ...skor,
    hadir: skor.hadir - 1,
    lintas: skor.lintas - (absen.lintas ? 1 : 0),
    bonus: skor.bonus - bonus,
    poin: skor.poin - dasar - bonus,
  };
  pastikanTakNegatif("hadir", hasil.hadir);
  pastikanTakNegatif("lintas", hasil.lintas);
  pastikanTakNegatif("bonus", hasil.bonus);
  return hasil;
}

/** Koreksi admin: `delta` bilangan bulat; hasil `poin` tidak boleh negatif SAAT koreksi. */
export function tambahKoreksi(skor: Skor, delta: number): Skor {
  const d = wajibBulat("delta", delta, false);
  const hasil = { ...skor, koreksi: skor.koreksi + d, poin: skor.poin + d };
  // Hanya koreksi negatif yang tidak boleh membuat poin di bawah 0; koreksi positif selalu boleh (A-61).
  if (d < 0 && hasil.poin < 0) throw new RangeError("Koreksi ini membuat poin peserta menjadi negatif.");
  return hasil;
}

/** Poin abstrak yang diterima berubah (diterima: lama 0 → baru; dibatalkan: lama → 0). */
export function ubahAbstrak(skor: Skor, poinLama: number, poinBaru: number): Skor {
  const selisih = wajibBulat("poin abstrak baru", poinBaru, true) - wajibBulat("poin abstrak lama", poinLama, true);
  const hasil = { ...skor, abstrak: skor.abstrak + selisih, poin: skor.poin + selisih };
  pastikanTakNegatif("abstrak", hasil.abstrak);
  return hasil;
}

/** Poin hadiah satu peserta dari satu kampanye berubah (baru: lama 0; dikeluarkan atau dibatalkan: baru 0). */
export function ubahHadiah(skor: Skor, poinLama: number, poinBaru: number): Skor {
  const selisih = wajibBulat("poin hadiah baru", poinBaru, true) - wajibBulat("poin hadiah lama", poinLama, true);
  const hasil = { ...skor, hadiah: skor.hadiah + selisih, poin: skor.poin + selisih };
  pastikanTakNegatif("hadiah", hasil.hadiah);
  return hasil;
}

/** Bangun ulang skor dari sumbernya: jumlah mentah tanpa klem. `hadiah` boleh tidak ada (pemanggil lama): dianggap kosong. */
export function bangunSkor(sumber: { absen: AbsenPoin[]; koreksi: number[]; abstrakDiterima: number[]; hadiah?: number[] }): Skor {
  let hadir = 0;
  let lintas = 0;
  let bonus = 0;
  let dasar = 0;
  for (const a of sumber.absen) {
    hadir += 1;
    if (a.lintas) lintas += 1;
    bonus += a.poinBonus;
    dasar += a.poinDasar;
  }
  const abstrak = sumber.abstrakDiterima.reduce((s, n) => s + n, 0);
  const koreksi = sumber.koreksi.reduce((s, n) => s + n, 0);
  const hadiah = (sumber.hadiah ?? []).reduce((s, n) => s + n, 0);
  return { hadir, lintas, bonus, abstrak, hadiah, koreksi, poin: dasar + bonus + abstrak + hadiah + koreksi };
}

// ---------------------------------------------------------------------------------------------
// Papan peringkat
// ---------------------------------------------------------------------------------------------

export interface BarisPapan {
  poin: number;
  hadir: number;
  nama: string;
}

function bandingNama(a: string, b: string): number {
  const x = a.toLowerCase();
  const y = b.toLowerCase();
  if (x !== y) return x < y ? -1 : 1;
  return a === b ? 0 : a < b ? -1 : 1;
}

/** Urutan tampil: poin menurun, hadir menurun, nama menaik (tanpa beda huruf besar-kecil). Tidak mengubah masukan. */
export function urutkanPapan<T extends BarisPapan>(daftar: readonly T[]): T[] {
  return [...daftar].sort((a, b) => b.poin - a.poin || b.hadir - a.hadir || bandingNama(a.nama, b.nama));
}

/**
 * Peringkat kompetisi standar (1, 2, 2, 4): seri bila `poin` sama (A-61). `hadir` lalu nama hanya mengatur urutan tampil di
 * antara yang seri, sama dengan peringkat server (1 + jumlah peserta ber-poin lebih besar). Hasil berurutan seperti `urutkanPapan`.
 */
export function hitungPeringkat<T extends BarisPapan>(daftar: readonly T[]): (T & { peringkat: number })[] {
  const urut = urutkanPapan(daftar);
  const hasil: (T & { peringkat: number })[] = [];
  urut.forEach((baris, i) => {
    const sebelum = hasil[i - 1];
    const seri = sebelum !== undefined && sebelum.poin === baris.poin;
    hasil.push({ ...baris, peringkat: seri ? sebelum.peringkat : i + 1 });
  });
  return hasil;
}

/**
 * Peringkat `uid` dalam daftar (yang diambil dengan `limit(300)`). `'300+'` bila peringkatnya di luar batas,
 * atau bila `uid` tidak ada padahal daftar sudah penuh (terpotong). `null` bila tidak ada di daftar yang belum penuh.
 */
export function peringkatSendiri<T extends BarisPapan & { uid: string }>(
  daftar: readonly T[],
  uid: string,
): number | "300+" | null {
  const batas = BATAS.limitDaftar300;
  const baris = hitungPeringkat(daftar).find((b) => b.uid === uid);
  if (!baris) return daftar.length >= batas ? "300+" : null;
  return baris.peringkat > batas ? "300+" : baris.peringkat;
}
