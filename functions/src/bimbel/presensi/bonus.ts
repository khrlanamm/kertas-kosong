import { FieldValue, Timestamp, type DocumentData, type DocumentReference } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { wajibMasuk } from "../../akses.js";
import { bebasDuplikatBila } from "../pendaftar/umum.js";
import { ubahBonus, type Skor } from "../poin.js";
import { muatProgram } from "../program/umum.js";
import { terapkanSkor } from "../skor.js";
import { BATAS, CALLABLE, periksaMasukan, type KeluaranPresensiBonus, type MasukanPresensiBonus } from "../skema.js";
import {
  GALAT_BELUM_ABSEN,
  GALAT_BONUS_TENGGAT,
  POLA_GALAT_BONUS,
  TENGGAT_ULANG_MS,
  angkaTerhingga,
  bacaSumberMentah,
  gerbangPeranPertemuan,
  jalankanTransaksi,
  kolomSkor,
  konfigPoin,
  muatKonteksPresensi,
  periksaBonus,
  potong,
  refAbsen,
  refKeanggotaan,
  refSkor,
  rencanaDariHasil,
  skorDariDokumen,
  susunUlangSkor,
  wajibPesertaBerkelas,
  type GerbangPeran,
  type SumberMentah,
} from "./umum.js";

type Butir = MasukanPresensiBonus["daftar"][number];

/** Hasil evaluasi satu peserta yang bonusnya berubah di dalam satu transaksi. */
interface RencanaButir {
  item: Butir;
  refAbs: DocumentReference<DocumentData>;
  refSkorDok: DocumentReference<DocumentData>;
  dataAbsen: DocumentData;
  skorLama: DocumentData | null;
  anggota: { nama: string; kelas: string };
  /** Skor sesudah perubahan bertahap, atau null bila harus dibangun ulang (hilang, rusak, `RangeError`). */
  skorBaru: Skor | null;
}

/**
 * Galat bentuk masukan. Galat skema pada nilai bonus (negatif, pecahan, null dari NaN, teks, di atas 50) diganti pesan kontrak
 * "Bonus harus bilangan bulat 0 sampai {maks}." dengan batas program; galat lain apa adanya.
 */
async function galatMasukan(g: GerbangPeran, pesan: string): Promise<HttpsError> {
  if (!POLA_GALAT_BONUS.test(pesan)) return new HttpsError("invalid-argument", pesan);
  const { data: program } = await muatProgram(g.db, g.programId);
  try {
    periksaBonus(Number.NaN, konfigPoin(program).bonusMaks);
  } catch (galat) {
    if (galat instanceof HttpsError) return galat;
    throw galat;
  }
  return new HttpsError("invalid-argument", pesan);
}

/**
 * Satu potongan (paling banyak 20 peserta), SATU transaksi: semua perubahan potongan ini tertulis atau tidak satu pun.
 * Semua bacaan (absen, keanggotaan, skor, dan sumber skor untuk yang perlu dibangun ulang) dilakukan sebelum tulisan pertama.
 * Mengembalikan jumlah peserta yang bonusnya benar-benar berubah.
 */
async function terapkanPotongan(g: GerbangPeran, program: DocumentData, potongan: readonly Butir[], tenggatMs: number): Promise<number> {
  const { db, programId, pertemuanId, uid } = g;
  return jalankanTransaksi(db, async (tx) => {
    const waktu = Timestamp.fromMillis(Date.now());
    const butir = potongan.map((item) => ({
      item,
      refAbs: refAbsen(db, programId, pertemuanId, item.uid),
      refAng: refKeanggotaan(db, item.uid),
      refSkorDok: refSkor(db, programId, item.uid),
    }));
    const snaps = await tx.getAll(...butir.flatMap((b) => [b.refAbs, b.refAng, b.refSkorDok]));

    const rencana: RencanaButir[] = [];
    butir.forEach((b, i) => {
      const snapAbs = snaps[3 * i];
      const snapAng = snaps[3 * i + 1];
      const snapSkor = snaps[3 * i + 2];
      // Keanggotaan dibaca ulang di dalam transaksi (A-21), lalu absen harus sudah ada.
      const anggota = wajibPesertaBerkelas(snapAng.exists ? snapAng.data() : undefined, programId);
      if (!snapAbs.exists) throw new HttpsError("failed-precondition", GALAT_BELUM_ABSEN);
      const dataAbsen = snapAbs.data() ?? {};
      const lama = angkaTerhingga(dataAbsen.poinBonus) ?? 0;
      // Nilai mutlak: sama dengan yang tersimpan berarti tidak ada yang berubah (idempoten, jejak pelaku tidak ikut berganti).
      if (lama === b.item.bonus) return;
      const skorLama = snapSkor.exists ? (snapSkor.data() ?? {}) : null;
      const skorAda = skorDariDokumen(skorLama);
      let skorBaru: Skor | null = null;
      if (skorAda !== null) {
        try {
          skorBaru = ubahBonus(skorAda, lama, b.item.bonus);
        } catch (galat) {
          if (!(galat instanceof RangeError)) throw galat;
        }
      }
      rencana.push({ item: b.item, refAbs: b.refAbs, refSkorDok: b.refSkorDok, dataAbsen, skorLama, anggota, skorBaru });
    });

    // Bacaan pemulihan BERURUTAN (lihat `bacaSumberMentah`), hanya untuk peserta yang skornya perlu dibangun ulang.
    const sumber: (SumberMentah | null)[] = [];
    for (const r of rencana) sumber.push(r.skorBaru === null ? await bacaSumberMentah(tx, db, programId, r.item.uid) : null);

    rencana.forEach((r, i) => {
      tx.update(r.refAbs, { poinBonus: r.item.bonus, bonusOlehUid: uid, bonusPada: waktu });
      const mentah = sumber[i];
      if (r.skorBaru !== null) {
        tx.update(r.refSkorDok, { ...kolomSkor(r.skorBaru), diperbarui: FieldValue.serverTimestamp() });
      } else if (mentah !== null) {
        const hasil = susunUlangSkor({
          uid: r.item.uid,
          anggota: r.anggota,
          program,
          skorLama: r.skorLama,
          sumber: mentah,
          ubahAbsen: { id: r.refAbs.id, data: { ...r.dataAbsen, poinBonus: r.item.bonus } },
        });
        terapkanSkor(tx, rencanaDariHasil(r.refSkorDok, r.skorLama, hasil));
      }
    });
    return rencana.length;
  }, tenggatMs);
}

/**
 * Terapkan `daftar` potongan demi potongan (paling banyak `BATAS.bonusPotonganTransaksi` per transaksi), BERURUTAN, dan berhenti
 * di galat pertama. Sebelum tiap potongan dimulai tenggat diperiksa: setelah `tenggatMs` (setengah timeout fungsi) tidak ada
 * potongan baru, dan galatnya `deadline-exceeded` ("Sebagian bonus belum tersimpan. Kirim ulang."). Potongan yang sudah selesai
 * tetap tertulis dan nilainya mutlak, jadi klien aman mengirim ulang seluruh daftar. Mengembalikan jumlah peserta yang berubah.
 */
export async function terapkanBerurutan<T>(
  daftar: readonly T[],
  tenggatMs: number,
  terapkan: (potongan: readonly T[]) => Promise<number>,
): Promise<number> {
  let diperbarui = 0;
  for (const potongan of potong(daftar, BATAS.bonusPotonganTransaksi)) {
    if (Date.now() >= tenggatMs) throw new HttpsError("deadline-exceeded", GALAT_BONUS_TENGGAT);
    diperbarui += await terapkan(potongan);
  }
  return diperbarui;
}

/**
 * `kelolaPresensi.bonus` (kontrak 8.6, A-20, A-21): beri bonus MUTLAK (0..`poin.bonusMaks`) kepada peserta yang sudah absen di
 * pertemuan itu. Pemanggil: fasilitator slot pertemuan itu atau admin; program aktif; pertemuan terjadwal; fasilitator di dalam
 * jendela manual (admin bebas). Tanpa catatan teks. Keluaran `{diperbarui: n}` = peserta yang bonusnya berubah.
 *
 * Idempoten: selisih dihitung dari `poinBonus` yang tersimpan, jadi mengirim ulang nilai yang sama tidak mengubah apa pun.
 * Semua nilai diperiksa dulu (satu nilai tak sah menolak seluruh permintaan sebelum ada tulisan). Daftar dipotong 20 peserta
 * per transaksi (`BATAS.bonusPotonganTransaksi`); tiap potongan semua-atau-tidak. Potongan diproses BERURUTAN dan berhenti di
 * galat pertama: potongan sebelumnya tetap tertulis (aman diulang, nilainya mutlak), potongan yang gagal dan sesudahnya tidak
 * disentuh, dan galat itu dilempar apa adanya (tidak ditelan). Seluruh permintaan punya satu tenggat, setengah timeout
 * `kelolaPresensi` (`TENGGAT_ULANG_MS` sejak permintaan dimulai): potongan baru tidak dimulai sesudahnya (`deadline-exceeded`),
 * dan putaran ulang transaksi tiap potongan pun berhenti di tenggat yang sama (`terapkanBerurutan`, `jalankanTransaksi`).
 */
export async function bonus(req: CallableRequest): Promise<unknown> {
  const tenggatMs = Date.now() + TENGGAT_ULANG_MS;
  const uid = wajibMasuk(req);
  const gerbang = await gerbangPeranPertemuan(req, uid);
  const data: unknown = req.data;
  // Duplikat ditolak dengan pesan kontrak sebelum pemeriksaan bentuk (yang juga menolaknya, dengan awalan jalur).
  bebasDuplikatBila(typeof data === "object" && data !== null ? (data as { daftar?: unknown }).daftar : undefined, "uid");
  const galat = periksaMasukan(CALLABLE.kelolaPresensi, data);
  if (galat.length > 0) throw await galatMasukan(gerbang, galat[0]);
  const masukan = data as MasukanPresensiBonus;

  const { program } = await muatKonteksPresensi(gerbang);
  const { bonusMaks } = konfigPoin(program);
  for (const b of masukan.daftar) periksaBonus(b.bonus, bonusMaks);

  const diperbarui = await terapkanBerurutan(masukan.daftar, tenggatMs, (potongan) => terapkanPotongan(gerbang, program, potongan, tenggatMs));
  const keluaran: KeluaranPresensiBonus = { diperbarui };
  return keluaran;
}
