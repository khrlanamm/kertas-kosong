import type { DocumentData, Firestore } from "firebase-admin/firestore";
import {
  hitungKesiapan,
  type HasilKesiapan,
  type KesiapanJumlah,
  type KesiapanPendaftaran,
  type KesiapanPertemuan,
  type KesiapanProgram,
  type KesiapanSlot,
  type MasukanKesiapan,
} from "../kesiapan.js";
import { programBerakhir } from "../peran.js";
import { KOLEKSI, POIN_BAWAAN, uraiIdPertemuan, type Fase, type Mapel } from "../skema.js";
import { periksaStruktur, rencanaPertemuan } from "../struktur.js";
import { bangunBentrok, type DokumenPlain } from "./jadwalPembantu.js";
import { ms, refProgram } from "./umum.js";

/**
 * Pengumpul masukan kesiapan (kontrak 8.3, aksi `kesiapan`; A-12, A-64). `bangunMasukanKesiapan` murni (diuji unit);
 * `hitungKesiapanProgram` membaca Firestore lalu memanggil `hitungKesiapan`. Dipakai `kesiapan` dan `simpan` (gerbang terbit).
 */

const adalahObjek = (v: unknown): v is Record<string, unknown> => typeof v === "object" && v !== null && !Array.isArray(v);

const bilanganAtauNull = (v: unknown): number | null => (typeof v === "number" && Number.isFinite(v) ? v : null);

const teksAtauKosong = (v: unknown): string => (typeof v === "string" ? v : "");

/** Kelas peserta kosong, atau sudah tidak ada di program (A-212). */
const tanpaKelas = (v: unknown, kelas: readonly string[]): boolean => typeof v !== "string" || !kelas.includes(v);

function pendaftaranDari(nilai: { buka?: unknown; tutup?: unknown; kuota?: unknown }): KesiapanPendaftaran {
  return { bukaMs: ms(nilai.buka), tutupMs: ms(nilai.tutup), kuota: bilanganAtauNull(nilai.kuota) };
}

/** Jumlah orang di slot: dari larik `*Uid` (yang dipakai rules), atau larik `{uid, nama}` bila `*Uid` hilang. */
function jumlahOrang(uid: unknown, anggota: unknown): number {
  if (Array.isArray(uid)) return uid.length;
  return Array.isArray(anggota) ? anggota.length : 0;
}

function nomorFase(d: DokumenPlain): number {
  const fase = d.data.fase;
  return typeof fase === "number" ? fase : (uraiIdPertemuan(d.id)?.fase ?? 0);
}

/**
 * Bangun `MasukanKesiapan` dari dokumen yang sudah dibaca. Timestamp (objek ber-`toMillis`) dan angka dipetakan ke
 * milidetik; `abstrakHari` memakai nilai bawaan bila program belum punya `poin`. `idMeet` = id dokumen `meet` yang
 * tautannya terisi. Kolom yang hilang atau salah bentuk dibaca sebagai kosong, tidak melempar galat.
 *
 * Pendaftar `menunggu` dihitung dari SEMUA peran; "tanpa kelas" hanya peserta (peran kosong = peserta) berstatus
 * `diterima` yang `kelas`-nya null atau sudah tidak ada di program (A-212), sama dengan calon `bagiKelas`. Slot dan pertemuan di
 * luar struktur program sekarang (belum diselaraskan) tidak dihitung (A-206), supaya kelas atau mapel yang sudah dihapus tidak
 * disebut; struktur yang belum sah tidak punya rencana, jadi semuanya dipetakan apa adanya.
 */
export function bangunMasukanKesiapan(
  program: DocumentData,
  slotDocs: readonly DokumenPlain[],
  pertemuanDocs: readonly DokumenPlain[],
  idMeet: readonly string[],
  pendaftarDocs: readonly DokumenPlain[],
): MasukanKesiapan {
  const pendaftaran = adalahObjek(program.pendaftaran) ? program.pendaftaran : {};
  const poin = adalahObjek(program.poin) ? program.poin : {};
  const panduan = adalahObjek(program.panduan) ? program.panduan : {};
  const staf = (kunci: "tentor" | "fasilitator") => pendaftaranDari(adalahObjek(pendaftaran[kunci]) ? pendaftaran[kunci] : {});

  const kesiapanProgram: KesiapanProgram = {
    jenis: program.jenis === "bimbel" ? "bimbel" : "seminar",
    kelas: Array.isArray(program.kelas) ? (program.kelas as string[]) : [],
    mapel: Array.isArray(program.mapel) ? (program.mapel as Mapel[]) : [],
    fase: Array.isArray(program.fase) ? (program.fase as Fase[]) : [],
    berakhirMs: ms(program.berakhir),
    abstrakHari: typeof poin.abstrakHari === "number" ? poin.abstrakHari : POIN_BAWAAN.abstrakHari,
    pertemuanDibuat: program.pertemuanDibuat === true,
    peserta: pendaftaranDari(program),
    tentor: staf("tentor"),
    fasilitator: staf("fasilitator"),
    panduan: { peserta: teksAtauKosong(panduan.peserta), tentor: teksAtauKosong(panduan.tentor), fasilitator: teksAtauKosong(panduan.fasilitator) },
  };

  const struktur = periksaStruktur({ kelas: kesiapanProgram.kelas, mapel: kesiapanProgram.mapel, fase: kesiapanProgram.fase });
  const rencana = struktur.ok ? rencanaPertemuan(struktur.data) : null;
  const diRencana = (docs: readonly DokumenPlain[], kunci: "id" | "slotId"): readonly DokumenPlain[] => {
    if (rencana === null) return docs;
    const ids = new Set(rencana.map((p) => p[kunci]));
    return docs.filter((d) => ids.has(d.id));
  };

  const slotSekarang = diRencana(slotDocs, "slotId");
  const pertemuanSekarang = diRencana(pertemuanDocs, "id");

  const slot: KesiapanSlot[] = slotSekarang.map((d) => ({
    id: d.id,
    jumlahTentor: jumlahOrang(d.data.tentorUid, d.data.tentor),
    jumlahFasilitator: jumlahOrang(d.data.fasilitatorUid, d.data.fasilitator),
  }));

  const punyaMeet = new Set(idMeet);
  const pertemuan: KesiapanPertemuan[] = pertemuanSekarang.map((d) => ({
    id: d.id,
    fase: nomorFase(d),
    mulaiMs: ms(d.data.mulai),
    selesaiMs: ms(d.data.selesai),
    adaMeet: punyaMeet.has(d.id),
  }));

  const jumlah: KesiapanJumlah = { menunggu: 0, diterima: 0, ditolak: 0, pesertaDiterimaTanpaKelas: 0 };
  for (const d of pendaftarDocs) {
    const status = d.data.status;
    if (status === "menunggu") jumlah.menunggu += 1;
    else if (status === "ditolak") jumlah.ditolak += 1;
    else if (status === "diterima") {
      jumlah.diterima += 1;
      const peran = d.data.peran === undefined || d.data.peran === null || d.data.peran === "" ? "peserta" : d.data.peran;
      if (peran === "peserta" && tanpaKelas(d.data.kelas, kesiapanProgram.kelas)) jumlah.pesertaDiterimaTanpaKelas += 1;
    }
  }

  return { program: kesiapanProgram, slot, pertemuan, jumlah, jumlahBentrok: bangunBentrok(pertemuanSekarang, slotSekarang).length };
}

/**
 * Hitung kesiapan program. `program` = isi dokumen program (atau keadaan yang akan disimpan: waktu boleh Timestamp atau
 * milidetik). Program seminar tidak membaca apa pun dan mengembalikan hasil kosong. Untuk bimbel: baca slot, pertemuan,
 * id `meet` bertautan, dan pendaftar program (hanya kolom `peran`, `status`, `kelas`; dihitung di memori, tanpa indeks).
 * Tanda tangan dipakai `simpan` untuk gerbang terbit; jangan diubah. `sekarangMs` hanya menentukan apakah program sudah
 * berakhir: tautan Meet yang sudah dihapus otomatis tidak dinilai lagi (A-219).
 */
export async function hitungKesiapanProgram(
  db: Firestore,
  programId: string,
  program: DocumentData,
  sekarangMs: number,
): Promise<HasilKesiapan> {
  if (program.jenis !== "bimbel") return hitungKesiapan(bangunMasukanKesiapan(program, [], [], [], []));

  const ref = refProgram(db, programId);
  const [slot, pertemuan, meet, pendaftar] = await Promise.all([
    ref.collection(KOLEKSI.slot).get(),
    ref.collection(KOLEKSI.pertemuan).select("fase", "mulai", "selesai").get(),
    ref.collection(KOLEKSI.meet).select("tautan").get(),
    ref.collection(KOLEKSI.pendaftar).select("peran", "status", "kelas").get(),
  ]);
  const idMeet = meet.docs.filter((d) => typeof d.get("tautan") === "string" && d.get("tautan") !== "").map((d) => d.id);
  const polos = (d: { id: string; data: () => DocumentData }): DokumenPlain => ({ id: d.id, data: d.data() });
  const masukan = bangunMasukanKesiapan(program, slot.docs.map(polos), pertemuan.docs.map(polos), idMeet, pendaftar.docs.map(polos));
  masukan.berakhir = programBerakhir(program, sekarangMs);
  return hitungKesiapan(masukan);
}
