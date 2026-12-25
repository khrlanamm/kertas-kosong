/**
 * Kaskade penghapusan data pribadi per uid (kontrak bagian 8.10 dan 12; amandemen A-06, A-34, A-36, A-56, A-148).
 *
 * SATU pelaksana untuk `kelolaPendaftar.hapus`, `keluarProgram`, `hapusPendaftarProgram`, dan `hapusAkunSaya`, serta
 * `batalDaftarProgram` (hanya sisa catatan internal, data kegiatan, dan penunjuk seminar, lihat `daftar/bersihkan.ts`). Daftar
 * tempat data pribadi TIDAK ditulis ulang di sini: pelaksana membaca `KOLEKSI_DATA_PER_UID` (skema.ts) dan
 * menjalankan tindakan tiap entri menurut `jangkau`-nya. Entri baru dengan `jangkau` atau `tindakan` yang belum
 * dikenal membuat pelaksana MELEMPAR galat (bukan melewatkannya diam-diam), karena data pribadi tidak boleh tertinggal.
 *
 * Entri tanpa `{pid}` di jalurnya (`keanggotaan`, `bank`, `bank_soal`, `fotoAkun`, `bacaanKabar`, `konsultasiSeminar`,
 * `sertifikat`) jalan sekali setelah semua program. Entri `bank` (gambar soal bank milik akun) hanya jalan untuk hapus akun,
 * tidak untuk keluar dari satu program. Entri `sertifikat` (A-154) untuk satu program hanya menghapus sertifikat anggota
 * program itu; sertifikat tambahan yang disambungkan ke akun hanya ikut terhapus bersama akun (A-158).
 *
 * Profil `pengguna/{uid}` (termasuk data yang diisi di Profil dan ditampilkan formulir pendaftaran: nomor HP, alamat,
 * tanggal lahir, SNBP, minat, wali) BUKAN entri registri (A-148): milik akun, tidak dibersihkan per program atau oleh
 * retensi. `hapusAkunSaya` menghapus dokumennya utuh.
 *
 * Urutan entri mengikuti registri, dan itu penting: `pendaftar` dan `keanggotaan` (pintu masuk) dihapus lebih dulu,
 * sehingga `aturSlot`, `absen`, dan pendaftaran ulang yang serentak tidak bisa memasukkan uid itu lagi sebelum
 * `slot`, `skor`, `absen`, dan seterusnya dibersihkan. Satu-satunya penyimpangan:
 * `pendaftarTerakhir` (penghapusan massal yang mencari orangnya lewat dokumen `pendaftar`, lihat `hapusPendaftarProgram`).
 *
 * Sifat: idempoten (panggilan kedua tidak mengubah apa pun, penghitung tidak berkurang dua kali), toleran terhadap
 * dokumen, program, dan pengguna yang hilang, dan menunggu SEMUA janji penulisan (galat penulisan dilempar, tidak
 * hilang sebagai penolakan janji yang tak tertangani). Transaksi hanya dipakai untuk dokumen yang memang ada (pemeriksaan
 * awal tanpa kunci lebih dulu), supaya panggilan ulang dan balapan tidak saling menunggu; transaksi yang ditutup
 * Firestore karena rebutan diulang (`jalankanTransaksi`).
 */
import {
  FieldValue,
  type BulkWriter,
  type CollectionReference,
  type DocumentReference,
  type Firestore,
  type Query,
  type Transaction,
} from "firebase-admin/firestore";
import { HttpsError } from "firebase-functions/v2/https";
import { bungkusTransaksi } from "../akses.js";
import { konfigPeran, peranValid } from "./peran.js";
import { poinHadiahTersimpan } from "./presensi/hadiahMurni.js";
import {
  idDokumenAman,
  INDEKS_FIRESTORE,
  KOLEKSI,
  KOLEKSI_DATA_PER_UID,
  type CaraJangkau,
  type EntriDataPerUid,
  type Peran,
  type Tindakan,
} from "./skema.js";

/** Bucket Storage bawaan proyek (tipe turunan supaya tidak mengimpor `@google-cloud/storage` langsung). */
export type Bucket = ReturnType<ReturnType<typeof import("firebase-admin/storage").getStorage>["bucket"]>;

// ---------------------------------------------------------------------------------------------
// Opsi dan ringkasan
// ---------------------------------------------------------------------------------------------

export interface OpsiHapusDataUid {
  /** Satu program, atau `null` untuk SEMUA program (hapus akun). */
  programId: string | null;
  /** Jalankan hanya entri registri bernama ini (nama persis `KOLEKSI_DATA_PER_UID[].nama`). Bawaan: semua. */
  hanya?: readonly string[];
  /** Lewati entri registri bernama ini. */
  kecuali?: readonly string[];
  /**
   * Kurangi penghitung program (`jumlahPendaftar`/`jumlahTentor`/`jumlahFasilitator`) sesuai peran pendaftar yang
   * dihapus. Bawaan true. Matikan untuk penghapusan massal satu program yang mengatur ulang penghitungnya sendiri
   * (menghindari ratusan penulisan ke satu dokumen).
   */
  penghitung?: boolean;
  /**
   * Hapus `pendaftar` PALING AKHIR (bukan urutan registri). Untuk penghapusan massal yang dicari lewat dokumen
   * `pendaftar`: bila proses mati di tengah satu uid, dokumen itu masih ada dan panggilan ulang melanjutkannya. Jumlah
   * penerima dan total poin kampanye tidak dikurangi: penghapusan massal menyimpan kampanye sebagai catatan panitia.
   */
  pendaftarTerakhir?: boolean;
  /** Bucket Storage; bawaan bucket proyek. Untuk tes. */
  bucket?: Bucket;
}

export interface RingkasanHapusUid {
  uid: string;
  programId: string | null;
  /** Id program yang diproses (satu, atau semua yang dikenal bila `programId` null). */
  program: string[];
  /** Nama entri registri -> jumlah dokumen/berkas yang dihapus, diubah, atau dibersihkan. Setiap entri terpilih ada. */
  entri: Record<string, number>;
}

/**
 * Entri registri untuk menghapus PII pendaftar saja (`hapusPendaftarProgram` untuk seminar, bagian 8.11). Jawaban formulir
 * kabar dan berkasnya ikut (A-130): isinya bisa memuat data pribadi apa pun yang ditanyakan admin. Penunjuk Konsultasi Jurusan
 * ikut bila menunjuk seminar itu (A-219).
 */
export const ENTRI_PII_PENDAFTAR = ["pendaftar", "catatanInternal", "keanggotaan", "jawaban", "jawabanBerkas", "foto", "konsultasiSeminar"] as const;

/**
 * Entri registri untuk menghapus SEMUA data peserta satu program bimbel (`hapusPendaftarProgram` untuk bimbel; sama dengan
 * butir (b) `retensi`, bagian 8.9): pendaftar, catatan internal, keanggotaan, skor, absen, abstrak, koreksi, hadiah, jawaban
 * formulir kabar beserta berkasnya, coba, dan foto. Data profil di `pengguna/{uid}` tetap sampai akun dihapus (A-148).
 * Tidak memuat `slot` (dikosongkan sekaligus untuk seluruh program: `kosongkanSlotProgram`), `materi.penulisUid`, kolom pelaku
 * `pertemuan`/`meet`/`koreksi.olehUid`/`hadiah.olehUid`/`kampanye.*OlehUid`, dan `bank_soal`: materi, dokumen pertemuan, dan
 * kampanye (catatan kerja admin) tetap. Yang tidak dihapus di sini tidak akan dibersihkan otomatis: `dataDihapus` yang terisi
 * membuat `retensi` melewati program itu.
 */
export const ENTRI_DATA_PESERTA = [
  "pendaftar",
  "catatanInternal",
  "keanggotaan",
  "skor",
  "absen",
  "abstrak",
  "koreksi",
  "hadiah",
  "jawaban",
  "jawabanBerkas",
  "coba",
  "foto",
] as const;

/** Isi anonim butir bank soal berstatus `diajukan`/`disetujui` (bagian 8.10). */
export const ANONIM_BANK_SOAL = { penulisUid: null, penulisNama: "", catatanAdmin: "" } as const;

/** Kolom `bank_soal` yang menunjuk program pembuat butir (bagian 4.14). */
const KOLOM_PROGRAM_BANK_SOAL = "programId";

/** Status butir bank soal yang dihapus utuh; sisanya dianonimkan. */
const STATUS_BANK_DIHAPUS: readonly string[] = ["draf", "perlu_revisi"];

/** Pasangan `jangkau` -> `tindakan` yang dipahami pelaksana. */
export const TINDAKAN_JANGKAU: Readonly<Record<CaraJangkau, Tindakan>> = {
  dokumenUid: "hapus",
  kueriUid: "hapus",
  larikSlot: "keluarkan",
  kolomPelaku: "isiNull",
  bankSoal: "hapusDrafAnonimkan",
  prefixStorage: "hapus",
  sertifikat: "hapus",
};

const NAMA_PENDAFTAR = "pendaftar";
const NAMA_HADIAH = "hadiah";

/** Paling banyak program yang diproses serentak saat hapus akun. */
const PROGRAM_SERENTAK = 4;

// ---------------------------------------------------------------------------------------------
// Pembantu murni (diuji di test/unit/kaskade-uid.test.mjs)
// ---------------------------------------------------------------------------------------------

/**
 * Peran efektif pendaftar (kontrak bagian 4.2): kosong (`""`) atau hilang dibaca `peserta`; peran sah apa adanya; nilai
 * lain (data rusak) null, karena `daftarProgram` tidak pernah menghitungnya di penghitung mana pun.
 */
export function peranEfektif(peran: unknown): Peran | null {
  if (peran === undefined || peran === null || peran === "") return "peserta";
  return peranValid(peran) ? peran : null;
}

/**
 * Perubahan penghitung program untuk satu pendaftar yang dihapus: kurangi 1 pada penghitung perannya. Null bila
 * tidak ada yang berubah: status `ditolak` (tidak ikut dihitung), peran tidak dikenal, penghitung belum terisi, nol,
 * atau bukan bilangan bulat. Tidak pernah menghasilkan nilai di bawah 0.
 */
export function rencanaPenghitung(program: Record<string, unknown>, peran: unknown, status: unknown): Record<string, number> | null {
  if (status === "ditolak") return null;
  const efektif = peranEfektif(peran);
  if (efektif === null) return null;
  const kolom = konfigPeran(null, efektif).penghitung;
  const nilai = program[kolom];
  if (typeof nilai !== "number" || !Number.isInteger(nilai) || nilai <= 0) return null;
  return { [kolom]: nilai - 1 };
}

function adalahPeta(v: unknown): v is Record<string, unknown> {
  return typeof v === "object" && v !== null && !Array.isArray(v);
}

/**
 * Perubahan dokumen `slot` untuk mengeluarkan `uid`: dari larik `*Uid` (larik teks) dan larik petanya (`{uid, nama}`,
 * nama kolom tanpa akhiran `Uid`, mis. `tentorUid` -> `tentor`). `kolomUid` memuat nama kolom `*Uid`. Hanya kolom yang
 * berubah yang ikut dalam hasil; null bila uid tidak ada di kolom mana pun.
 */
export function keluarkanUidDariSlot(slot: Record<string, unknown>, uid: string, kolomUid: readonly string[]): Record<string, unknown[]> | null {
  const tambalan: Record<string, unknown[]> = {};
  for (const kolom of kolomUid) {
    const daftarUid = Array.isArray(slot[kolom]) ? (slot[kolom] as unknown[]) : [];
    const sisaUid = daftarUid.filter((x) => x !== uid);
    if (sisaUid.length !== daftarUid.length) tambalan[kolom] = sisaUid;

    const kolomPeta = kolom.endsWith("Uid") ? kolom.slice(0, -3) : null;
    if (kolomPeta === null || kolomPeta === "") continue;
    const daftarPeta = Array.isArray(slot[kolomPeta]) ? (slot[kolomPeta] as unknown[]) : [];
    const sisaPeta = daftarPeta.filter((x) => !(adalahPeta(x) && x.uid === uid));
    if (sisaPeta.length !== daftarPeta.length) tambalan[kolomPeta] = sisaPeta;
  }
  return Object.keys(tambalan).length > 0 ? tambalan : null;
}

/** Nasib butir bank soal milik uid: `hapus` untuk draf dan perlu revisi, selain itu `anonimkan`. */
export function rencanaBankSoal(status: unknown): "hapus" | "anonimkan" {
  return typeof status === "string" && STATUS_BANK_DIHAPUS.includes(status) ? "hapus" : "anonimkan";
}

/** Kolom butir `bank_soal` yang memuat teks bergambar (bagian 4.14): soal, pilihan, pernyataan, pembahasan, dan bacaan. */
const KOLOM_TEKS_BANK_SOAL = ["teks", "opsi", "pernyataan", "pembahasan", "stimulus"] as const;

/** Semua teks di dalam nilai: string itu sendiri, unsur larik, dan nilai peta (kunci tidak ikut), dengan batas kedalaman. */
function kumpulkanTeks(nilai: unknown, hasil: string[] = [], kedalaman = 0): string[] {
  if (typeof nilai === "string") hasil.push(nilai);
  else if (kedalaman < 6 && Array.isArray(nilai)) for (const x of nilai) kumpulkanTeks(x, hasil, kedalaman + 1);
  else if (kedalaman < 6 && typeof nilai === "object" && nilai !== null) for (const x of Object.values(nilai)) kumpulkanTeks(x, hasil, kedalaman + 1);
  return hasil;
}

function dekodeUrl(teks: string): string {
  try {
    return decodeURIComponent(teks);
  } catch {
    return teks;
  }
}

/**
 * Nama berkas `bank/{uid}/{nama}` yang disebut teks butir bank soal (`teks`, `opsi`, `pernyataan`, `pembahasan`, `stimulus`).
 * URL unduhan Storage memuat `bank%2F{uid}%2F{nama}` (terenkode), jalur polos memuat `bank/{uid}/{nama}`; keduanya dikenali,
 * dan nama diambil sampai pembatas URL atau Markdown (`?`, `&`, `#`, `)`, tanda kutip, spasi). Hanya folder uid itu yang
 * dihitung: uid lain, juga yang berawalan sama (`u1` dan `u10`), tidak. Nama diperiksa mentah dan terdekode, dan tanpa tanda
 * baca di ujungnya; kelebihan kecocokan hanya membuat satu berkas dipertahankan lebih lama, tidak pernah menghapus yang dirujuk.
 */
export function namaBerkasBankDirujuk(butir: Readonly<Record<string, unknown>>, uid: string): Set<string> {
  const hasil = new Set<string>();
  const awalan = uid.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  const pola = new RegExp(`bank(?:%2[Ff]|/)${awalan}(?:%2[Ff]|/)([^\\s"'()<>\\[\\]?&#\\\\]+)`, "g");
  for (const kolom of KOLOM_TEKS_BANK_SOAL) {
    for (const teks of kumpulkanTeks(butir[kolom])) {
      for (const cocok of teks.matchAll(pola)) {
        const mentah = cocok[1] as string;
        for (const nama of [mentah, dekodeUrl(mentah)]) {
          hasil.add(nama);
          hasil.add(nama.replace(/[.,;:!]+$/, ""));
        }
      }
    }
  }
  hasil.delete("");
  return hasil;
}

/** Isi `{kunci}` pada templat jalur registri. Melempar `Error` bila ada `{kunci}` tanpa nilai. */
export function isiJalur(templat: string, nilai: Readonly<Record<string, string>>): string {
  return templat.replace(/\{([A-Za-z]+)\}/g, (_cocok, kunci: string) => {
    const v = nilai[kunci];
    if (v === undefined) throw new Error(`Jalur registri ${templat}: nilai {${kunci}} tidak tersedia`);
    return v;
  });
}

/** Apakah templat memuat `{kunci}`. */
export function jalurMemuat(templat: string, kunci: string): boolean {
  return templat.includes(`{${kunci}}`);
}

/** Nama koleksi terakhir pada templat jalur (mengabaikan segmen `{...}`), mis. `program/{pid}/absen` -> `absen`. */
export function koleksiDariJalur(templat: string): string {
  const segmen = templat.split("/").filter((s) => s.length > 0 && !/^\{[A-Za-z]+\}$/.test(s));
  const terakhir = segmen[segmen.length - 1];
  if (terakhir === undefined) throw new Error(`Jalur registri tidak sah: ${templat}`);
  return terakhir;
}

/** Awalan jalur sampai sebelum segmen `{uid}` dengan `{pid}` terisi, mis. `foto/{pid}/{uid}/formal` -> `foto/p1/`. */
export function awalanProgram(templat: string, pid: string): string {
  const potong = templat.indexOf("{uid}");
  const kepala = potong < 0 ? templat : templat.slice(0, potong);
  return isiJalur(kepala, { pid });
}

/** Awalan tetap templat sebelum placeholder pertama, mis. `foto/{pid}/{uid}/formal` -> `foto/`. */
export function awalanTetap(templat: string): string {
  const i = templat.indexOf("{");
  return i < 0 ? templat : templat.slice(0, i);
}

/** Id program dari jalur dokumen `program/{pid}/...`, atau null bila jalur bukan milik program. */
export function idProgramDariJalur(jalur: string): string | null {
  const segmen = jalur.split("/");
  return segmen[0] === KOLEKSI.program && segmen.length >= 4 && segmen[1] ? segmen[1] : null;
}

/** Berkas foto milik uid? Bentuk `foto/{pid}/{uid}/...`. */
export function fotoMilikUid(namaBerkas: string, uid: string): boolean {
  const segmen = namaBerkas.split("/");
  return segmen.length >= 4 && segmen[0] === "foto" && segmen[2] === uid;
}

/**
 * Koleksi dan kolom collection-group yang boleh dipakai untuk MENEMUKAN program yang memuat data uid: hanya yang
 * punya override indeks (bagian 11, `INDEKS_FIRESTORE.overrideCollectionGroup`). Null bila entri tidak bisa.
 */
export function penemuProgram(e: EntriDataPerUid): { koleksi: string; bidang: string } | null {
  if (!e.jalur.startsWith("program/{pid}/")) return null;
  const bidang = e.jangkau === "kueriUid" || e.jangkau === "kolomPelaku" ? e.kolom : e.jangkau === "dokumenUid" ? "uid" : undefined;
  if (!bidang) return null;
  const koleksi = koleksiDariJalur(e.jalur);
  const ada = INDEKS_FIRESTORE.overrideCollectionGroup.some((o) => o.koleksi === koleksi && o.bidang === bidang);
  return ada ? { koleksi, bidang } : null;
}

/** Entri yang dijalankan menurut `hanya` dan `kecuali`, urut seperti registri. Melempar `Error` bila nama tidak dikenal atau entri belum didukung. */
export function rencanaEntri(
  opsi: Pick<OpsiHapusDataUid, "hanya" | "kecuali">,
  registri: readonly EntriDataPerUid[] = KOLEKSI_DATA_PER_UID,
): EntriDataPerUid[] {
  const dikenal = new Set(registri.map((e) => e.nama));
  for (const nama of [...(opsi.hanya ?? []), ...(opsi.kecuali ?? [])]) {
    if (!dikenal.has(nama)) throw new Error(`Entri registri tidak dikenal: ${nama}`);
  }
  const terpilih = registri.filter((e) => (opsi.hanya === undefined || opsi.hanya.includes(e.nama)) && !(opsi.kecuali ?? []).includes(e.nama));
  for (const e of terpilih) {
    if (TINDAKAN_JANGKAU[e.jangkau] !== e.tindakan) {
      throw new Error(`Entri registri ${e.nama}: kombinasi ${e.jangkau}/${e.tindakan} belum didukung pelaksana kaskade`);
    }
  }
  return terpilih;
}

/** Urutan eksekusi: seperti registri, atau (`pendaftarTerakhir`) dengan entri `pendaftar` dipindah ke paling akhir. */
export function urutkanEntri(entri: readonly EntriDataPerUid[], pendaftarTerakhir: boolean): EntriDataPerUid[] {
  if (!pendaftarTerakhir) return [...entri];
  return [...entri.filter((e) => e.nama !== NAMA_PENDAFTAR), ...entri.filter((e) => e.nama === NAMA_PENDAFTAR)];
}

/** Segmen jalur Firestore yang aman untuk id program atau uid. */
export function segmenAman(v: unknown): v is string {
  return typeof v === "string" && v.length > 0 && v.length <= 1500 && !v.includes("/") && v !== "." && v !== ".." && !/^__.*__$/.test(v);
}

/** Jalankan `fn` untuk tiap unsur dengan paling banyak `batas` serentak; berhenti mengambil unsur baru setelah ada yang gagal, lalu melempar galat pertama. */
export async function jalankanBerbatas<T>(daftar: readonly T[], batas: number, fn: (unsur: T) => Promise<void>): Promise<void> {
  let berikut = 0;
  const kegagalan: unknown[] = [];
  const pekerja = Array.from({ length: Math.max(1, Math.min(batas, daftar.length)) }, async () => {
    while (kegagalan.length === 0 && berikut < daftar.length) {
      const unsur = daftar[berikut++] as T;
      try {
        await fn(unsur);
      } catch (galat) {
        kegagalan.push(galat);
      }
    }
  });
  await Promise.all(pekerja);
  if (kegagalan.length > 0) throw kegagalan[0];
}

// ---------------------------------------------------------------------------------------------
// Penulisan massal
// ---------------------------------------------------------------------------------------------

function tidakAda(galat: unknown): boolean {
  if (typeof galat !== "object" || galat === null) return false;
  const kode = (galat as { code?: unknown }).code;
  return kode === 5 || kode === "not-found" || kode === "NOT_FOUND";
}

/**
 * Pembungkus BulkWriter: setiap janji dicatat, galat penulisan dikumpulkan (bukan dilepas sebagai penolakan janji yang
 * tak tertangani), dan `tunggu`/`tutup` melempar galat pertama setelah SEMUA penulisan selesai. Memperbarui dokumen
 * yang sudah hilang (NOT_FOUND) dianggap berhasil: dokumennya memang sudah tidak ada.
 */
export class PenulisMassal {
  private readonly penulis: BulkWriter;
  private janji: Promise<void>[] = [];
  private galat: unknown[] = [];
  private tertutup = false;

  constructor(db: Firestore) {
    this.penulis = db.bulkWriter();
  }

  hapus(ref: DocumentReference): void {
    this.janji.push(
      this.penulis.delete(ref).then(
        () => undefined,
        (e: unknown) => {
          this.galat.push(e);
        },
      ),
    );
  }

  perbarui(ref: DocumentReference, data: Record<string, unknown>): void {
    this.janji.push(
      this.penulis.update(ref, data).then(
        () => undefined,
        (e: unknown) => {
          if (!tidakAda(e)) this.galat.push(e);
        },
      ),
    );
  }

  /** Tunggu semua penulisan yang sudah masuk antrean sampai terkomit. */
  async tunggu(): Promise<void> {
    await this.penulis.flush();
    await this.selesaikan();
  }

  /** Tunggu semua lalu tutup penulis. Aman dipanggil berulang. */
  async tutup(): Promise<void> {
    if (this.tertutup) return;
    this.tertutup = true;
    await this.penulis.close();
    await this.selesaikan();
  }

  private async selesaikan(): Promise<void> {
    const janji = this.janji;
    this.janji = [];
    await Promise.all(janji);
    if (this.galat.length > 0) {
      const pertama = this.galat[0];
      this.galat = [];
      throw pertama;
    }
  }
}

// ---------------------------------------------------------------------------------------------
// Transaksi
// ---------------------------------------------------------------------------------------------

/** Paling banyak percobaan satu transaksi yang ditutup Firestore karena rebutan (di luar percobaan ulang bawaan SDK untuk ABORTED). */
const PERCOBAAN_TRANSAKSI = 4;

/**
 * Transaksi ditutup Firestore karena rebutan dokumen: INVALID_ARGUMENT "Transaction is invalid or closed" (muncul saat
 * pembacaan dalam transaksi diulang oleh pustaka gRPC setelah transaksinya dibatalkan; emulator melaporkannya begini).
 */
export function transaksiTertutup(galat: unknown): boolean {
  if (typeof galat !== "object" || galat === null) return false;
  const { code, message } = galat as { code?: unknown; message?: unknown };
  return (code === 3 || code === "invalid-argument") && typeof message === "string" && /transaction is invalid or closed/i.test(message);
}

const jeda = (ms: number) => new Promise<void>((selesai) => setTimeout(selesai, ms));

/**
 * Jalankan transaksi dengan pemetaan galat kontrak (`bungkusTransaksi`: ABORTED menjadi `aborted`). Transaksi yang ditutup
 * karena rebutan diulang dari awal dengan jeda acak; isi transaksi di sini hanya membaca dan menulis lewat `tx`, jadi
 * aman diulang. Setelah `PERCOBAAN_TRANSAKSI` kali tetap gagal: `aborted` ("Server sedang sibuk. Coba lagi.").
 */
export async function jalankanTransaksi<T>(db: Pick<Firestore, "runTransaction">, fn: (tx: Transaction) => Promise<T>): Promise<T> {
  return bungkusTransaksi(async () => {
    for (let percobaan = 1; ; percobaan += 1) {
      try {
        return await db.runTransaction(fn);
      } catch (galat) {
        if (!transaksiTertutup(galat)) throw galat;
        if (percobaan >= PERCOBAAN_TRANSAKSI) throw new HttpsError("aborted", "Server sedang sibuk. Coba lagi.");
        await jeda(30 * percobaan + Math.floor(Math.random() * 30));
      }
    }
  });
}

// ---------------------------------------------------------------------------------------------
// Storage
// ---------------------------------------------------------------------------------------------

async function bucketBawaan(): Promise<Bucket> {
  const { getStorage } = await import("firebase-admin/storage");
  return getStorage().bucket();
}

/** Nama berkas (relatif terhadap awalan) yang dipertahankan: himpunan, atau fungsi yang dipanggil hanya bila ada berkasnya. */
export type Pertahankan = ReadonlySet<string> | (() => Promise<ReadonlySet<string>>);

/**
 * Hapus semua berkas berawalan `awalan` kecuali yang namanya (setelah awalan) ada di `pertahankan`. Mengembalikan jumlah
 * berkas yang dihapus. Berkas yang sudah hilang diabaikan. `pertahankan` berupa fungsi hanya dipanggil bila ada berkas.
 */
export async function hapusBerkasAwalan(bucket: Bucket, awalan: string, pertahankan?: Pertahankan): Promise<number> {
  const [berkas] = await bucket.getFiles({ prefix: awalan });
  if (berkas.length === 0) return 0;
  const simpan = typeof pertahankan === "function" ? await pertahankan() : pertahankan;
  const hapus = simpan === undefined ? berkas : berkas.filter((b) => !simpan.has(b.name.slice(awalan.length)));
  await jalankanBerbatas(hapus, 10, async (b) => {
    await b.delete({ ignoreNotFound: true });
  });
  return hapus.length;
}

function entriFoto(): EntriDataPerUid {
  const e = KOLEKSI_DATA_PER_UID.find((x) => x.jangkau === "prefixStorage" && x.nama === "foto");
  if (!e) throw new Error("Registri tidak memuat entri foto");
  return e;
}

/** Hapus SEMUA berkas jawaban formulir satu program (`jawaban/{pid}/`), termasuk berkas yatim. Mengembalikan jumlah berkas. */
export async function hapusBerkasJawabanProgram(pid: string, bucket?: Bucket): Promise<number> {
  if (!idDokumenAman(pid)) return 0;
  const e = KOLEKSI_DATA_PER_UID.find((x) => x.nama === "jawabanBerkas");
  if (!e) throw new Error("Registri tidak memuat entri jawabanBerkas");
  return hapusBerkasAwalan(bucket ?? (await bucketBawaan()), awalanProgram(e.jalur, pid));
}

/** Hapus SEMUA foto satu program (`foto/{pid}/`), termasuk foto yatim tanpa pendaftar. */
export async function hapusFotoProgram(pid: string, bucket?: Bucket): Promise<number> {
  if (!idDokumenAman(pid)) return 0;
  return hapusBerkasAwalan(bucket ?? (await bucketBawaan()), awalanProgram(entriFoto().jalur, pid));
}

/** Kolom anggota tim pengajar di dokumen `slot` (bagian 4.5). */
const KOLOM_TIM_SLOT = ["tentor", "tentorUid", "fasilitator", "fasilitatorUid"] as const;

/**
 * Kosongkan nama tim pengajar di SEMUA slot satu program (A-219). Dokumen slotnya tetap; slot yang sudah kosong tidak ditulis.
 * Mengembalikan jumlah slot yang diubah.
 */
export async function kosongkanSlotProgram(db: Firestore, pid: string): Promise<number> {
  const snap = await db.collection(KOLEKSI.program).doc(pid).collection(KOLEKSI.slot).get();
  const berisi = snap.docs.filter((d) => KOLOM_TIM_SLOT.some((k) => (d.get(k) as unknown[] | undefined)?.length !== 0));
  const penulis = new PenulisMassal(db);
  for (const d of berisi) {
    penulis.perbarui(d.ref, { tentor: [], tentorUid: [], fasilitator: [], fasilitatorUid: [], diperbarui: FieldValue.serverTimestamp() });
  }
  await penulis.tutup();
  return berisi.length;
}

/**
 * Sapu foto milik uid di semua program (`foto/{pid}/{uid}/...`). Dipakai sekali lagi di akhir hapus akun, untuk foto yang
 * terunggah oleh pendaftaran serentak setelah kaskade per program selesai.
 */
export async function sapuFotoUid(uid: string, bucket?: Bucket): Promise<number> {
  if (!segmenAman(uid)) throw new Error("uid tidak valid");
  const b = bucket ?? (await bucketBawaan());
  const [berkas] = await b.getFiles({ prefix: awalanTetap(entriFoto().jalur) });
  const milik = berkas.filter((f) => fotoMilikUid(f.name, uid));
  await jalankanBerbatas(milik, 10, async (f) => {
    await f.delete({ ignoreNotFound: true });
  });
  return milik.length;
}

/**
 * Sapu foto formal AKUN milik uid (`fotoAkun/{uid}/`, A-144). Dipakai sekali lagi di akhir hapus akun, untuk foto akun yang
 * tertulis serentak (unggah dari Profil atau pendaftaran bentuk lama) setelah kaskade selesai.
 */
export async function sapuFotoAkunUid(uid: string, bucket?: Bucket): Promise<number> {
  if (!segmenAman(uid)) throw new Error("uid tidak valid");
  const e = KOLEKSI_DATA_PER_UID.find((x) => x.jangkau === "prefixStorage" && x.nama === "fotoAkun");
  if (!e) throw new Error("Registri tidak memuat entri fotoAkun");
  return hapusBerkasAwalan(bucket ?? (await bucketBawaan()), isiJalur(e.jalur, { uid }));
}

/**
 * Uid yang punya data kegiatan di satu program: dokumen `skor` (id = uid), kolom `uid` di `absen`, `abstrak`, `koreksi`, `hadiah`,
 * dan `jawaban`, dan dokumen `coba` (id = uid) di semua pertemuan. Hanya uid yang aman sebagai segmen jalur; dokumen dengan `uid`
 * rusak tidak bisa dijangkau per-uid.
 */
async function uidKegiatanProgram(ref: DocumentReference): Promise<string[]> {
  const [skor, absen, abstrak, koreksi, hadiah, jawaban, pertemuan] = await Promise.all([
    ref.collection(KOLEKSI.skor).select().get(),
    ref.collection(KOLEKSI.absen).select("uid").get(),
    ref.collection(KOLEKSI.abstrak).select("uid").get(),
    ref.collection(KOLEKSI.koreksi).select("uid").get(),
    ref.collection(KOLEKSI.hadiah).select("uid").get(),
    ref.collection(KOLEKSI.jawaban).select("uid").get(),
    ref.collection(KOLEKSI.pertemuan).listDocuments(),
  ]);
  const uid = new Set<string>();
  for (const d of skor.docs) uid.add(d.id);
  for (const kumpulan of [absen, abstrak, koreksi, hadiah, jawaban]) {
    for (const d of kumpulan.docs) {
      const nilai: unknown = d.get("uid");
      if (typeof nilai === "string") uid.add(nilai);
    }
  }
  for (const kumpulan of await Promise.all(pertemuan.map((p) => p.collection(KOLEKSI.coba).listDocuments()))) {
    for (const d of kumpulan) uid.add(d.id);
  }
  return [...uid].filter((u) => segmenAman(u));
}

/**
 * Semua uid yang menyimpan data pendaftar di satu program, untuk penghapusan massal (`hapusPendaftarProgram`): dokumen
 * `pendaftar`, dokumen `catatanInternal`, dan (bimbel) `keanggotaan` yang menunjuk program ini. Sumbernya ganda supaya
 * panggilan ulang setelah proses terputus tetap menemukan sisa data orang yang dokumen `pendaftar`-nya sudah terhapus.
 * `kegiatan` (bimbel, penghapusan SEMUA data peserta) menambah uid dari skor, absen, abstrak, koreksi, hadiah, jawaban, dan coba:
 * orang yang membatalkan pendaftaran atau proses yang terputus bisa meninggalkan data itu tanpa dokumen `pendaftar`, dan karena
 * `dataDihapus` kemudian terisi tidak ada lagi yang membersihkannya. `jawaban` (seminar) menambah uid dari jawaban formulir
 * kabar saja. `penunjuk` (seminar) menambah pemilik `konsultasiSeminar` yang menunjuk program ini: sebelum A-219 penunjuk itu
 * tertinggal bila pemiliknya membatalkan pendaftaran. `pendaftar` adalah jumlah dokumen `pendaftar` (yang dilaporkan sebagai
 * `dihapus`).
 */
export async function uidDataPendaftar(
  db: Firestore,
  pid: string,
  opsi: { keanggotaan: boolean; kegiatan?: boolean; jawaban?: boolean; penunjuk?: boolean },
): Promise<{ uid: string[]; pendaftar: number }> {
  if (!segmenAman(pid)) throw new Error("programId tidak valid");
  const ref = db.collection(KOLEKSI.program).doc(pid);
  const [pendaftar, catatan, anggota, kegiatan, jawaban, penunjuk] = await Promise.all([
    ref.collection(KOLEKSI.pendaftar).select().get(),
    ref.collection(KOLEKSI.catatanInternal).select().get(),
    opsi.keanggotaan ? db.collection(KOLEKSI.keanggotaan).where("programId", "==", pid).select().get() : null,
    opsi.kegiatan === true ? uidKegiatanProgram(ref) : [],
    opsi.jawaban === true && opsi.kegiatan !== true ? ref.collection(KOLEKSI.jawaban).select("uid").get() : null,
    opsi.penunjuk === true ? db.collection(KOLEKSI.konsultasiSeminar).where("programId", "==", pid).select().get() : null,
  ]);
  const uid = new Set<string>();
  for (const d of pendaftar.docs) uid.add(d.id);
  for (const d of catatan.docs) uid.add(d.id);
  for (const d of anggota?.docs ?? []) uid.add(d.id);
  for (const d of penunjuk?.docs ?? []) uid.add(d.id);
  for (const u of kegiatan) uid.add(u);
  for (const d of jawaban?.docs ?? []) {
    const nilai: unknown = d.get("uid");
    if (typeof nilai === "string" && segmenAman(nilai)) uid.add(nilai);
  }
  return { uid: [...uid], pendaftar: pendaftar.size };
}

// ---------------------------------------------------------------------------------------------
// Pelaksana
// ---------------------------------------------------------------------------------------------

interface Konteks {
  db: Firestore;
  uid: string;
  penulis: PenulisMassal;
  penghitung: boolean;
  /** Kurangi `jumlahPenerima` dan `totalPoin` kampanye bersama hadiah yang dihapus. */
  penghitungKampanye: boolean;
  bucket: () => Promise<Bucket>;
  ringkasan: Record<string, number>;
}

function tambah(k: Konteks, nama: string, jumlah: number): void {
  k.ringkasan[nama] = (k.ringkasan[nama] ?? 0) + jumlah;
}

const perluPid = (e: EntriDataPerUid): boolean => jalurMemuat(e.jalur, "pid");

/** Dokumen yang ada dari `refs` (dibaca per 100). */
export async function refYangAda(db: Firestore, refs: readonly DocumentReference[]): Promise<DocumentReference[]> {
  const ada: DocumentReference[] = [];
  for (let i = 0; i < refs.length; i += 100) {
    const potong = refs.slice(i, i + 100);
    const snap = await db.getAll(...potong);
    for (const s of snap) if (s.exists) ada.push(s.ref);
  }
  return ada;
}

/** Referensi dokumen berid uid untuk satu program; `{pertemuanId}` diperluas ke semua pertemuan program itu. */
async function refDokumenPerProgram(db: Firestore, e: EntriDataPerUid, pid: string, uid: string): Promise<DocumentReference[]> {
  if (!jalurMemuat(e.jalur, "pertemuanId")) return [db.doc(isiJalur(e.jalur, { pid, uid }))];
  const [kepala, ekor] = e.jalur.split("{pertemuanId}") as [string, string];
  const awalan = isiJalur(kepala, { pid });
  const akhiran = isiJalur(ekor, { pid, uid });
  const pertemuan = await db.collection(awalan.replace(/\/+$/, "")).listDocuments();
  return pertemuan.map((p) => db.doc(`${awalan}${p.id}${akhiran}`));
}

/**
 * Hapus `pendaftar/{uid}` dalam transaksi bersama pengurangan penghitung peran (tepat sekali: panggilan kedua tidak
 * menemukan dokumennya). Program yang sudah hilang tidak membuat gagal.
 */
async function hapusPendaftarTransaksi(k: Konteks, ref: DocumentReference, pid: string): Promise<number> {
  // Pemeriksaan awal tanpa transaksi: dokumen yang sudah tidak ada tidak perlu mengunci apa pun (panggilan ulang dan
  // balapan tidak saling menunggu). Transaksi tetap membaca ulang dokumennya.
  if (!(await ref.get()).exists) return 0;
  const refProgram = k.db.collection(KOLEKSI.program).doc(pid);
  return jalankanTransaksi(k.db, async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) return 0;
    if (k.penghitung) {
      const program = await tx.get(refProgram);
      if (program.exists) {
        const kurang = rencanaPenghitung(program.data() ?? {}, snap.get("peran"), snap.get("status"));
        if (kurang !== null) tx.update(refProgram, kurang);
      }
    }
    tx.delete(ref);
    return 1;
  });
}

/**
 * Hapus dokumen global berid uid (mis. `keanggotaan/{uid}`). Untuk satu program, hanya bila `programId`-nya sama
 * (invarian 3); untuk semua program (`pid` null), tanpa syarat. Pembacaan dan penghapusan satu transaksi supaya
 * pendaftaran ke program lain yang menimpa kunci di sela-selanya tidak ikut terhapus.
 */
async function hapusDokumenGlobal(db: Firestore, ref: DocumentReference, pid: string | null): Promise<number> {
  // Pemeriksaan awal tanpa transaksi (lihat `hapusPendaftarTransaksi`); transaksi membaca ulang sebelum menghapus.
  const awal = await ref.get();
  if (!awal.exists || (pid !== null && awal.get("programId") !== pid)) return 0;
  return jalankanTransaksi(db, async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) return 0;
    if (pid !== null && snap.get("programId") !== pid) return 0;
    tx.delete(ref);
    return 1;
  });
}

async function jalankanDokumenUid(k: Konteks, e: EntriDataPerUid, pid: string | null): Promise<void> {
  if (!perluPid(e)) {
    tambah(k, e.nama, await hapusDokumenGlobal(k.db, k.db.doc(isiJalur(e.jalur, { uid: k.uid })), pid));
    return;
  }
  if (pid === null) throw new Error(`Entri ${e.nama}: id program wajib`);
  const refs = await refDokumenPerProgram(k.db, e, pid, k.uid);
  if (e.nama === NAMA_PENDAFTAR) {
    let n = 0;
    for (const ref of refs) n += await hapusPendaftarTransaksi(k, ref, pid);
    tambah(k, e.nama, n);
    return;
  }
  const ada = await refYangAda(k.db, refs);
  for (const ref of ada) k.penulis.hapus(ref);
  tambah(k, e.nama, ada.length);
  await k.penulis.tunggu();
}

/** `nilai` penghitung dikurangi `n`, tidak pernah di bawah 0; nilai yang rusak dibaca 0. */
const sisaPenghitung = (nilai: unknown, n: number): number => (typeof nilai === "number" && Number.isInteger(nilai) ? Math.max(0, nilai - n) : 0);

/**
 * Hapus semua hadiah uid di satu program bersama pengurangan `jumlahPenerima` dan `totalPoin` kampanyenya (A-225), SATU
 * transaksi: panggilan ulang dan balapan tidak menemukan hadiahnya lagi, jadi penghitung berkurang tepat sekali. Kampanye yang
 * sudah hilang diabaikan.
 */
async function hapusHadiahTransaksi(k: Konteks, koleksi: CollectionReference, kolom: string, pid: string): Promise<number> {
  const kueri = koleksi.where(kolom, "==", k.uid);
  // Pemeriksaan awal tanpa transaksi (lihat `hapusPendaftarTransaksi`): kebanyakan orang tidak punya hadiah.
  if ((await kueri.limit(1).select().get()).empty) return 0;
  const refKampanye = k.db.collection(KOLEKSI.program).doc(pid).collection(KOLEKSI.kampanye);
  return jalankanTransaksi(k.db, async (tx) => {
    const hadiah = await tx.get(kueri.select("kampanyeId", "poin"));
    const kurang = new Map<string, { penerima: number; poin: number }>();
    for (const d of hadiah.docs) {
      const id: unknown = d.get("kampanyeId");
      if (!segmenAman(id)) continue;
      const lama = kurang.get(id) ?? { penerima: 0, poin: 0 };
      kurang.set(id, { penerima: lama.penerima + 1, poin: lama.poin + poinHadiahTersimpan(d.data()) });
    }
    const kampanye = kurang.size === 0 ? [] : await tx.getAll(...[...kurang.keys()].map((id) => refKampanye.doc(id)));
    for (const s of kampanye) {
      const n = kurang.get(s.id);
      if (!s.exists || n === undefined) continue;
      tx.update(s.ref, {
        jumlahPenerima: sisaPenghitung(s.get("jumlahPenerima"), n.penerima),
        totalPoin: sisaPenghitung(s.get("totalPoin"), n.poin),
      });
    }
    for (const d of hadiah.docs) tx.delete(d.ref);
    return hadiah.size;
  });
}

async function jalankanKueriUid(k: Konteks, e: EntriDataPerUid, pid: string): Promise<void> {
  if (!e.kolom) throw new Error(`Entri ${e.nama}: kolom wajib`);
  const koleksi = k.db.collection(isiJalur(e.jalur, { pid }));
  if (e.nama === NAMA_HADIAH && k.penghitungKampanye) {
    tambah(k, e.nama, await hapusHadiahTransaksi(k, koleksi, e.kolom, pid));
    return;
  }
  const snap = await koleksi.where(e.kolom, "==", k.uid).select().get();
  for (const d of snap.docs) k.penulis.hapus(d.ref);
  tambah(k, e.nama, snap.size);
  await k.penulis.tunggu();
}

async function jalankanKolomPelaku(k: Konteks, e: EntriDataPerUid, pid: string): Promise<void> {
  const kolom = e.kolom;
  if (!kolom) throw new Error(`Entri ${e.nama}: kolom wajib`);
  const snap = await k.db.collection(isiJalur(e.jalur, { pid })).where(kolom, "==", k.uid).select().get();
  for (const d of snap.docs) k.penulis.perbarui(d.ref, { [kolom]: null });
  tambah(k, e.nama, snap.size);
  await k.penulis.tunggu();
}

async function jalankanLarikSlot(k: Konteks, e: EntriDataPerUid, pid: string): Promise<void> {
  const kolomUid = (e.kolom ?? "").split("|").filter((c) => c.length > 0);
  if (kolomUid.length === 0) throw new Error(`Entri ${e.nama}: kolom wajib`);
  const koleksi = k.db.collection(isiJalur(e.jalur, { pid }));
  // Pemeriksaan awal tanpa transaksi: kebanyakan orang tidak ada di slot mana pun, jadi tidak perlu mengunci slot.
  const awal = await koleksi.get();
  if (!awal.docs.some((d) => keluarkanUidDariSlot(d.data(), k.uid, kolomUid) !== null)) return;
  // Satu transaksi per program: pembacaan dan penulisan slot atomik terhadap `aturSlot` yang serentak.
  const diubah = await jalankanTransaksi(k.db, async (tx) => {
    const snap = await tx.get(koleksi);
    let n = 0;
    for (const d of snap.docs) {
      const tambalan = keluarkanUidDariSlot(d.data(), k.uid, kolomUid);
      if (tambalan === null) continue;
      tx.update(d.ref, { ...tambalan, diperbarui: FieldValue.serverTimestamp() });
      n += 1;
    }
    return n;
  });
  tambah(k, e.nama, diubah);
}

async function jalankanBankSoal(k: Konteks, e: EntriDataPerUid, pid: string | null): Promise<void> {
  if (!e.kolom) throw new Error(`Entri ${e.nama}: kolom wajib`);
  let kueri: Query = k.db.collection(isiJalur(e.jalur, {})).where(e.kolom, "==", k.uid);
  // Untuk satu program, hanya butir yang dibuat untuk program itu.
  if (pid !== null) kueri = kueri.where(KOLOM_PROGRAM_BANK_SOAL, "==", pid);
  const snap = await kueri.select("status").get();
  for (const d of snap.docs) {
    if (rencanaBankSoal(d.get("status")) === "hapus") k.penulis.hapus(d.ref);
    else k.penulis.perbarui(d.ref, { ...ANONIM_BANK_SOAL });
  }
  tambah(k, e.nama, snap.size);
  await k.penulis.tunggu();
}

/**
 * Hapus sertifikat berkode `kode` beserta datanya (A-154), berurutan: `verifikasi` dan `berkasSertifikat` lebih dulu, lalu
 * dokumen `sertifikat` paling akhir. Bila proses mati di tengah jalan, dokumen sertifikat masih ada dan panggilan ulang
 * menemukannya lagi. Dokumen yang sudah hilang diabaikan.
 */
export async function hapusSertifikatKode(db: Firestore, penulis: PenulisMassal, kode: readonly string[]): Promise<void> {
  if (kode.length === 0) return;
  for (const k of kode) {
    penulis.hapus(db.collection(KOLEKSI.verifikasi).doc(k));
    penulis.hapus(db.collection(KOLEKSI.berkasSertifikat).doc(k));
  }
  await penulis.tunggu();
  for (const k of kode) penulis.hapus(db.collection(KOLEKSI.sertifikat).doc(k));
  await penulis.tunggu();
}

/**
 * Sertifikat milik uid beserta verifikasi dan tautan berkasnya: hapus akun (`pid` null) menghapus semuanya, termasuk
 * sertifikat tambahan yang disambungkan ke akun itu; untuk satu program (`pid`) hanya sertifikat anggota program itu, karena
 * sertifikat tambahan bukan bagian dari pendaftaran (A-158).
 */
async function jalankanSertifikat(k: Konteks, e: EntriDataPerUid, pid: string | null): Promise<void> {
  if (!e.kolom) throw new Error(`Entri ${e.nama}: kolom wajib`);
  const snap = await k.db.collection(isiJalur(e.jalur, {})).where(e.kolom, "==", k.uid).select("programId", "tambahan").get();
  const kode = snap.docs.filter((d) => pid === null || (d.get("programId") === pid && d.get("tambahan") !== true)).map((d) => d.id);
  await hapusSertifikatKode(k.db, k.penulis, kode);
  tambah(k, e.nama, kode.length);
}

async function jalankanPrefixStorage(k: Konteks, e: EntriDataPerUid, pid: string): Promise<void> {
  // Berkas hanya mungkin ada di jalur dengan id aman (daftarProgram memvalidasi keduanya).
  if (!idDokumenAman(pid) || !idDokumenAman(k.uid)) return;
  tambah(k, e.nama, await hapusBerkasAwalan(await k.bucket(), isiJalur(e.jalur, { pid, uid: k.uid })));
}

/** Kolom penulis di `bank_soal` menurut registri (entri `bank_soal`). */
function kolomPenulisBank(): string {
  const kolom = KOLEKSI_DATA_PER_UID.find((x) => x.jangkau === "bankSoal")?.kolom;
  if (!kolom) throw new Error("Registri tidak memuat kolom penulis bank soal");
  return kolom;
}

/**
 * Nama berkas `bank/{uid}/` yang HARUS dipertahankan: yang dirujuk butir bank soal mana pun yang tetap ada setelah kaskade.
 * Hanya butir milik uid itu sendiri yang akan dihapus (`draf`, `perlu_revisi`) yang tidak dihitung. Butir orang lain ikut
 * dibaca karena admin boleh mengunggah gambar ke soal tulisan orang lain (A-173), dan butir yang SUDAH dianonimkan oleh
 * panggilan sebelumnya yang terputus tidak lagi menunjuk uid tetapi teksnya masih merujuk berkas itu.
 */
async function berkasBankDipertahankan(db: Firestore, uid: string): Promise<Set<string>> {
  const penulis = kolomPenulisBank();
  const snap = await db
    .collection(KOLEKSI.bankSoal)
    .select(penulis, "status", ...KOLOM_TEKS_BANK_SOAL)
    .get();
  const hasil = new Set<string>();
  for (const d of snap.docs) {
    if (d.get(penulis) === uid && rencanaBankSoal(d.get("status")) === "hapus") continue;
    for (const nama of namaBerkasBankDirujuk(d.data(), uid)) hasil.add(nama);
  }
  return hasil;
}

/**
 * Prefix Storage milik AKUN (tanpa `{pid}`): `bank/{uid}/` dan `fotoAkun/{uid}/` (A-144). Hanya untuk hapus akun (`pid` null):
 * berkas ini milik orang itu, bukan milik program, jadi `keluarProgram`, `batalDaftarProgram`, dan `kelolaPendaftar.hapus` tidak
 * menyentuhnya. Khusus `bank`: berkas yang masih dirujuk butir bank soal yang dipertahankan tidak dihapus
 * (`berkasBankDipertahankan`); rujukan hanya dibaca bila memang ada berkasnya. Entri lain dihapus seluruhnya.
 */
async function jalankanPrefixStorageAkun(k: Konteks, e: EntriDataPerUid, pid: string | null): Promise<void> {
  if (pid !== null || !idDokumenAman(k.uid)) return;
  const pertahankan = e.nama === "bank" ? () => berkasBankDipertahankan(k.db, k.uid) : undefined;
  tambah(k, e.nama, await hapusBerkasAwalan(await k.bucket(), isiJalur(e.jalur, { uid: k.uid }), pertahankan));
}

async function jalankanEntri(k: Konteks, e: EntriDataPerUid, pid: string | null): Promise<void> {
  switch (e.jangkau) {
    case "dokumenUid":
      return jalankanDokumenUid(k, e, pid);
    case "kueriUid":
      return jalankanKueriUid(k, e, wajibPid(e, pid));
    case "kolomPelaku":
      return jalankanKolomPelaku(k, e, wajibPid(e, pid));
    case "larikSlot":
      return jalankanLarikSlot(k, e, wajibPid(e, pid));
    case "bankSoal":
      return jalankanBankSoal(k, e, pid);
    case "prefixStorage":
      return perluPid(e) ? jalankanPrefixStorage(k, e, wajibPid(e, pid)) : jalankanPrefixStorageAkun(k, e, pid);
    case "sertifikat":
      return jalankanSertifikat(k, e, pid);
  }
}

function wajibPid(e: EntriDataPerUid, pid: string | null): string {
  if (pid === null) throw new Error(`Entri ${e.nama}: id program wajib`);
  return pid;
}

/**
 * Semua program yang mungkin memuat data uid: daftar dokumen `program` (termasuk dokumen hilang yang masih punya
 * subkoleksi) ditambah induk dokumen hasil query collection-group pada koleksi yang punya override indeks. Entri tanpa
 * indeks collection-group (`catatanInternal`, `coba`, `slot`, kolom pelaku tertentu) tidak bisa ditemukan lewat query
 * lintas program, jadi setiap program diperiksa satu per satu.
 */
async function temukanIdProgram(db: Firestore, uid: string, entri: readonly EntriDataPerUid[]): Promise<string[]> {
  const id = new Set<string>();
  for (const ref of await db.collection(KOLEKSI.program).listDocuments()) id.add(ref.id);
  const sudah = new Set<string>();
  for (const e of entri) {
    const p = penemuProgram(e);
    if (p === null || sudah.has(`${p.koleksi}|${p.bidang}`)) continue;
    sudah.add(`${p.koleksi}|${p.bidang}`);
    const snap = await db.collectionGroup(p.koleksi).where(p.bidang, "==", uid).select().get();
    for (const d of snap.docs) {
      const pid = idProgramDariJalur(d.ref.path);
      if (pid !== null) id.add(pid);
    }
  }
  return [...id];
}

/**
 * Hapus data pribadi `uid` menurut registri `KOLEKSI_DATA_PER_UID`.
 *
 * - `programId` string: hanya program itu (keanggotaan hanya bila menunjuk program itu; butir bank soal hanya yang
 *   dibuat untuk program itu). Profil `pengguna/{uid}` tidak disentuh (A-148).
 * - `programId` null: SEMUA program (hapus akun); keanggotaan dihapus apa pun program yang ditunjuk dan semua butir
 *   bank soal milik uid diproses. Hanya di sini gambar `bank/{uid}/` dihapus (milik akun, bukan program), kecuali yang
 *   masih dirujuk butir bank soal yang dipertahankan.
 *
 * Idempoten dan tahan terhadap dokumen, program, dan pengguna yang hilang. Galat penulisan dilempar setelah semua
 * penulisan selesai; panggilan ulang melanjutkan sisanya.
 */
export async function hapusDataUid(db: Firestore, uid: string, opsi: OpsiHapusDataUid): Promise<RingkasanHapusUid> {
  if (!segmenAman(uid)) throw new Error("uid tidak valid");
  if (opsi.programId !== null && !segmenAman(opsi.programId)) throw new Error("programId tidak valid");
  const entri = urutkanEntri(rencanaEntri(opsi), opsi.pendaftarTerakhir === true);

  const ringkasan: Record<string, number> = {};
  for (const e of entri) ringkasan[e.nama] = 0;
  const penulis = new PenulisMassal(db);
  let bucket: Promise<Bucket> | undefined;
  const k: Konteks = {
    db,
    uid,
    penulis,
    penghitung: opsi.penghitung !== false,
    penghitungKampanye: opsi.pendaftarTerakhir !== true,
    bucket: () => {
      if (opsi.bucket) return Promise.resolve(opsi.bucket);
      bucket ??= bucketBawaan();
      return bucket;
    },
    ringkasan,
  };

  const program: string[] = [];
  try {
    if (opsi.programId !== null) {
      program.push(opsi.programId);
      for (const e of entri) await jalankanEntri(k, e, opsi.programId);
    } else {
      const semua = await temukanIdProgram(db, uid, entri);
      program.push(...semua);
      const perProgram = entri.filter(perluPid);
      await jalankanBerbatas(semua, PROGRAM_SERENTAK, async (pid) => {
        for (const e of perProgram) await jalankanEntri(k, e, pid);
      });
      // Entri tanpa {pid} (keanggotaan, bank soal, berkas dan dokumen milik akun) sesudah semua program: pendaftar sudah tiada.
      for (const e of entri.filter((x) => !perluPid(x))) await jalankanEntri(k, e, null);
    }
    await penulis.tutup();
  } catch (galat) {
    await penulis.tutup().catch(() => undefined);
    throw galat;
  }
  return { uid, programId: opsi.programId, program, entri: ringkasan };
}
