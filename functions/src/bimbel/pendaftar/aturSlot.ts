import { FieldValue, getFirestore, type DocumentData } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { bebasDuplikat, bungkusTransaksi, wajibAdmin, wajibMasuk } from "../../akses.js";
import { wajibDasarCocok } from "../dasar.js";
import { strukturProgram } from "../program/sinkron.js";
import { refProgram, wajibBimbel, wajibBisaDiubah } from "../program/umum.js";
import {
  CALLABLE,
  idDokumenAman,
  periksaMasukan,
  type IsiSlot,
  type KeluaranPendaftarAturSlot,
  type MasukanPendaftarAturSlot,
  type MasukanSlot,
} from "../skema.js";
import {
  anggotaSlot,
  bebasDuplikatBila,
  bidangSlot,
  kelasSlot,
  koleksiSlot,
  mapelSlot,
  mapelStaf,
  namaDiSlot,
  namaLengkap,
  peranDari,
  peringatanPenempatan,
  petakanTransaksiTertutup,
  potongTeks,
  refKeanggotaan,
  refPendaftar,
  samaLarik,
  statusDari,
  uidDiSlot,
  unik,
  type AnggotaSlotData,
  type BerkasSlot,
  type PeranStaf,
} from "./umum.js";

/** Batas tulisan dalam satu transaksi Firestore. */
const BATAS_TULISAN = 500;

/** Percobaan ulang transaksi saat berebut dokumen dengan admin lain (bawaan Firestore: 5). */
const MAKS_PERCOBAAN = 8;
const BATAS_PERINGATAN = 200;
const PERAN_STAF: readonly PeranStaf[] = ["tentor", "fasilitator"];
const PESAN_SLOT_DI_LUAR_STRUKTUR = "Slot ini sudah tidak ada di struktur. Tekan Selaraskan pertemuan di langkah Struktur.";

const uidDikirim = (s: IsiSlot): string[] => PERAN_STAF.flatMap((peran) => s[peran] ?? []);

/**
 * Orang di tiap peran yang dikirim masih sama dengan `dasar`-nya, atau sudah sama dengan yang dikirim. Urutannya tidak
 * dihitung. Peran tanpa `dasar` selalu cocok.
 */
function dasarCocok(s: MasukanSlot, lama: DocumentData): boolean {
  return PERAN_STAF.every((peran) => {
    const [kiriman, dasar, tersimpan] = [s[peran], s.dasar?.[peran], uidDiSlot(lama, peran)];
    const sama = (daftar: readonly string[]) => daftar.length === tersimpan.length && daftar.every((u) => tersimpan.includes(u));
    return kiriman === undefined || dasar === undefined || sama(dasar) || sama(kiriman);
  });
}

/**
 * `aturSlot` (admin, bimbel): menempatkan tentor dan fasilitator ke slot, semua-atau-tidak (kontrak bagian 8.5, A-65). Peran
 * yang tidak dikirim tetap apa adanya, dan peran yang sudah diubah orang lain sejak admin mulai mengubahnya ditolak (`dasar`,
 * A-208). Satu transaksi membaca program, SEMUA slot program, pendaftar semua uid yang disebut, dan keanggotaan semua staf
 * yang terkena (yang masuk DAN yang keluar dari slot di panggilan ini), lalu menulis slot (larik peta dan `*Uid` dari daftar
 * yang sama) dan menghitung ulang `keanggotaan.mapel` dari gabungan slot hasil akhir. Satu uid tidak sah membatalkan
 * seluruh panggilan. Slot yang kelas atau mapelnya sudah tidak ada di struktur (belum diselaraskan) hanya boleh dikosongkan,
 * tidak menerima orang baru (A-206). Peringatan lunak tidak memblokir.
 */
export async function aturSlot(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  await wajibAdmin(uid);
  const data: unknown = req.data;
  // Duplikat ditolak dengan pesan kontrak sebelum pemeriksaan bentuk (yang juga menolaknya, dengan awalan jalur).
  const slotMentah = typeof data === "object" && data !== null ? (data as { slot?: unknown }).slot : undefined;
  bebasDuplikatBila(slotMentah, "slotId");
  if (Array.isArray(slotMentah)) {
    for (const s of slotMentah) {
      if (typeof s !== "object" || s === null) continue;
      bebasDuplikatBila((s as { tentor?: unknown }).tentor);
      bebasDuplikatBila((s as { fasilitator?: unknown }).fasilitator);
    }
  }
  const galat = periksaMasukan(CALLABLE.kelolaPendaftar, data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0]);
  const masukan = data as MasukanPendaftarAturSlot;
  if (masukan.slot.some((s) => s.tentor === undefined && s.fasilitator === undefined)) {
    throw new HttpsError("invalid-argument", "Tidak ada yang diubah.");
  }

  const db = getFirestore();
  const programId = masukan.programId;
  const keluaran = await bungkusTransaksi(() =>
    petakanTransaksiTertutup(() => db.runTransaction(async (tx) => {
      // --- bacaan ---
      const uidMasuk = unik(masukan.slot.flatMap(uidDikirim));
      const [snapProgram, snapSlot, snapPendaftar] = await Promise.all([
        tx.get(refProgram(db, programId)),
        tx.get(koleksiSlot(db, programId)),
        uidMasuk.length > 0 ? tx.getAll(...uidMasuk.map((u) => refPendaftar(db, programId, u))) : [],
      ]);
      if (!snapProgram.exists) throw new HttpsError("not-found", "Program tidak ditemukan.");
      const program = snapProgram.data() ?? {};
      wajibBimbel(program);
      wajibBisaDiubah(program);

      const slotLama = new Map(snapSlot.docs.map((d) => [d.id, d]));
      for (const s of masukan.slot) {
        if (!slotLama.has(s.slotId)) throw new HttpsError("not-found", "Slot tidak ditemukan.");
      }
      const struktur = strukturProgram(program);
      const singkatan = new Map(struktur.mapel.map((m) => [m.id, m.singkatan]));
      const diLuarStruktur = new Set<string>();
      for (const s of masukan.slot) {
        const lama = { id: s.slotId, data: slotLama.get(s.slotId)!.data() };
        const [kelas, mapel] = [kelasSlot(lama), mapelSlot(lama)];
        wajibDasarCocok(dasarCocok(s, lama.data), `Penempatan ${singkatan.get(mapel) ?? mapel} kelas ${kelas}`);
        const semula = { tentor: uidDiSlot(lama.data, "tentor"), fasilitator: uidDiSlot(lama.data, "fasilitator") };
        if (!struktur.kelas.includes(kelas) || !singkatan.has(mapel)) {
          diLuarStruktur.add(s.slotId);
          if (uidDikirim(s).some((u) => !uidDikirim(semula).includes(u))) throw new HttpsError("failed-precondition", PESAN_SLOT_DI_LUAR_STRUKTUR);
        }
        // Satu uid tidak boleh muncul dua kali di satu slot, juga lintas peran (tentor dan fasilitator).
        bebasDuplikat(uidDikirim({ ...semula, ...s }));
      }

      const pendaftar = new Map(uidMasuk.map((u, i) => [u, snapPendaftar[i].exists ? (snapPendaftar[i].data() ?? {}) : undefined]));
      for (const s of masukan.slot) {
        for (const peran of PERAN_STAF) {
          for (const u of s[peran] ?? []) {
            const p = pendaftar.get(u);
            if (p === undefined || statusDari(p) !== "diterima" || peranDari(p) !== peran) {
              throw new HttpsError("failed-precondition", `${namaLengkap(p, u)} belum diterima sebagai ${peran}.`);
            }
          }
        }
      }

      // --- keadaan akhir (di memori) ---
      const anggotaAkhir = (s: MasukanSlot, peran: PeranStaf): AnggotaSlotData[] =>
        s[peran]?.map((u) => ({ uid: u, nama: namaDiSlot(pendaftar.get(u), u) })) ?? anggotaSlot(slotLama.get(s.slotId)!.data(), peran);
      const bidangBaru = new Map(masukan.slot.map((s) => [s.slotId, bidangSlot(anggotaAkhir(s, "tentor"), anggotaAkhir(s, "fasilitator"))]));
      const slotAkhir: BerkasSlot[] = snapSlot.docs.map((d) => ({ id: d.id, data: { ...d.data(), ...bidangBaru.get(d.id) } }));

      // Staf yang terkena: semua yang disebut sekarang DAN semua yang sebelumnya ada di slot yang diubah.
      const sebelumnya = masukan.slot.flatMap((s) => {
        const lama = slotLama.get(s.slotId)!.data();
        return [...uidDiSlot(lama, "tentor"), ...uidDiSlot(lama, "fasilitator")];
      });
      const terkena = unik([...uidMasuk, ...sebelumnya.filter((u) => idDokumenAman(u))]);
      const snapAnggota = terkena.length > 0 ? await tx.getAll(...terkena.map((u) => refKeanggotaan(db, u))) : [];

      const ubahMapel: { ref: (typeof snapAnggota)[number]["ref"]; mapel: string[] }[] = [];
      snapAnggota.forEach((snap, i) => {
        if (!snap.exists || snap.get("programId") !== programId) return;
        const mapel = mapelStaf(slotAkhir, terkena[i]);
        if (!samaLarik(snap.get("mapel"), mapel)) ubahMapel.push({ ref: snap.ref, mapel });
      });
      if (masukan.slot.length + ubahMapel.length > BATAS_TULISAN) {
        throw new HttpsError("invalid-argument", "Terlalu banyak perubahan sekaligus. Bagi menjadi beberapa panggilan.");
      }

      // --- tulisan ---
      for (const s of masukan.slot) {
        tx.update(slotLama.get(s.slotId)!.ref, { ...bidangBaru.get(s.slotId), diperbarui: FieldValue.serverTimestamp() });
      }
      for (const u of ubahMapel) tx.update(u.ref, { mapel: u.mapel, diperbarui: FieldValue.serverTimestamp() });

      // Slot di luar struktur memang harus kosong, jadi tidak disebut "belum punya tentor".
      const hasilStruktur = [...bidangBaru]
        .filter(([slotId]) => !diLuarStruktur.has(slotId))
        .map(([slotId, b]) => ({ slotId, tentor: b.tentorUid, fasilitator: b.fasilitatorUid }));
      // Yang dipertahankan disebut dengan namanya di slot; pendaftarnya tidak dibaca.
      const nama = new Map([...bidangBaru.values()].flatMap((b) => [...b.tentor, ...b.fasilitator]).map((a) => [a.uid, a.nama]));
      for (const u of uidMasuk) nama.set(u, namaLengkap(pendaftar.get(u), u));
      const peringatan = peringatanPenempatan({ masukan: hasilStruktur, slotAkhir, nama })
        .slice(0, BATAS_PERINGATAN)
        .map((p) => potongTeks(p));
      const hasil: KeluaranPendaftarAturSlot = { diperbarui: masukan.slot.length, peringatan };
      return hasil;
    }, { maxAttempts: MAKS_PERCOBAAN })),
  );
  return keluaran;
}
