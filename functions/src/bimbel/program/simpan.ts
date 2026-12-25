import { getApp } from "firebase-admin/app";
import { FieldValue, Timestamp, getFirestore, type DocumentData, type DocumentReference, type Firestore, type Transaction } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { bebasDuplikat, bungkusTransaksi, wajibAdmin, wajibMasuk } from "../../akses.js";
import { putuskanTutupSeminar } from "../absen/seminar.js";
import { refRahasiaSeminar } from "../absen/transaksiSeminar.js";
import { KOLEKSI, periksaMasukan, type KeluaranProgramSimpan, type MasukanProgramSimpan } from "../skema.js";
import { kelasSlot, mapelSlot, petakanTransaksiTertutup } from "../pendaftar/umum.js";
import { faseBergeserDari, perubahanStruktur, rencanaPertemuan } from "../struktur.js";
import { buatKonteksGambar } from "../banksoal/salin/gambar.js";
import { GALAT_ILUSTRASI, ilustrasiPendaftaranSah } from "./ilustrasi.js";
import { hitungKesiapanProgram } from "./kumpulKesiapan.js";
import { hanyaSetelahSelesai, peringatanJadwalLuarFase, periksaProgram, petakanWaktuProgram, type DokumenProgram } from "./periksaProgram.js";
import { batasiPeringatanTeks, dimensiHilang, judulBawaanBerubah, pertemuanKosong, slotKosong, strukturProgram } from "./sinkron.js";
import { muatProgram, ms, refProgram, wajibBisaDiubah } from "./umum.js";

/**
 * `kelolaProgram.simpan` (kontrak 8.3, 5, A-04, A-10, A-11, A-29, A-58, A-64, admin): buat program (tanpa `programId`) atau
 * ubah. Aturan lintas-kolom ada di `periksaProgram` (murni); di sini: pemeriksaan masukan, token konkurensi
 * `diperbaruiMs`, penjagaan struktur yang sudah berdata, gerbang kesiapan saat terbit, dan penulisan lewat `tx.update`
 * eksplisit (kolom lain, termasuk penghitung, tidak tertimpa).
 */

const PESAN_BASI = "Data sudah diubah orang lain. Muat ulang.";
const PESAN_SINKRON =
  "Struktur berubah setelah pertemuan dibuat. Tekan Selaraskan pertemuan supaya slot dan pertemuan mengikuti struktur baru.";
const KUNCI_STRUKTUR = ["kelas", "mapel", "fase"] as const;
const KELOMPOK_BACA = 10;

/** Waktu masukan (milidetik) ke Timestamp; nilai lain (null, teks) dibiarkan. */
const keStempel = (v: unknown): unknown => (typeof v === "number" ? Timestamp.fromMillis(v) : v);

const adalahObjek = (v: unknown): v is Record<string, unknown> => typeof v === "object" && v !== null && !Array.isArray(v);

/**
 * Daftar bebas duplikat pada kunci identitasnya (kelas, id mapel, nomor fase, id pertanyaan) dan diperiksa SEBELUM
 * validasi bentuk, supaya pesannya persis kontrak ("Daftar memuat duplikat."). Daftar yang bentuknya salah dibiarkan
 * untuk `periksaMasukan`.
 */
function periksaDuplikat(data: unknown): void {
  if (!adalahObjek(data) || !adalahObjek(data.perubahan)) return;
  const p = data.perubahan;
  const teks = (daftar: unknown) => {
    if (Array.isArray(daftar) && daftar.every((x) => typeof x === "string")) bebasDuplikat(daftar);
  };
  const objek = (daftar: unknown, kunci: string) => {
    if (Array.isArray(daftar) && daftar.every((x) => adalahObjek(x) && (typeof x[kunci] === "string" || typeof x[kunci] === "number"))) {
      bebasDuplikat(daftar, kunci);
    }
  };
  teks(p.kelas);
  objek(p.mapel, "id");
  objek(p.fase, "no");
  if (adalahObjek(p.pendaftaran)) {
    for (const peran of ["peserta", "tentor", "fasilitator"]) {
      const konfigurasi = p.pendaftaran[peran];
      if (adalahObjek(konfigurasi)) objek(konfigurasi.pertanyaan, "id");
    }
  }
}

/**
 * Pertemuan satu id "kosong" menurut kontrak 4.6, dibaca di dalam transaksi: isinya kosong (atau dokumennya tidak ada) DAN
 * tidak ada `meet/{id}` serta dokumen `materi`, `absen`, `abstrak` dengan `pertemuanId` itu (query `limit(1)`).
 */
async function kosongSatu(tx: Transaction, program: DocumentReference, id: string): Promise<boolean> {
  const terkait = (koleksi: string) => tx.get(program.collection(koleksi).where("pertemuanId", "==", id).limit(1));
  const [dok, meet, materi, absen, abstrak] = await Promise.all([
    tx.get(program.collection(KOLEKSI.pertemuan).doc(id)),
    tx.get(program.collection(KOLEKSI.meet).doc(id)),
    terkait(KOLEKSI.materi),
    terkait(KOLEKSI.absen),
    terkait(KOLEKSI.abstrak),
  ]);
  if (meet.exists || !materi.empty || !absen.empty || !abstrak.empty) return false;
  return !dok.exists || pertemuanKosong(dok.data());
}

async function petaKosong(tx: Transaction, program: DocumentReference, ids: readonly string[]): Promise<Map<string, boolean>> {
  const hasil = new Map<string, boolean>();
  for (let i = 0; i < ids.length; i += KELOMPOK_BACA) {
    const kelompok = ids.slice(i, i + KELOMPOK_BACA);
    const nilai = await Promise.all(kelompok.map((id) => kosongSatu(tx, program, id)));
    kelompok.forEach((id, j) => hasil.set(id, nilai[j]));
  }
  return hasil;
}

/** Apakah ada pertemuan dari `ids` yang sudah berisi (kontrak 4.6). Berhenti di kelompok pertama yang berisi. */
async function adaBerisi(tx: Transaction, program: DocumentReference, ids: readonly string[]): Promise<boolean> {
  for (let i = 0; i < ids.length; i += KELOMPOK_BACA) {
    const kosong = await Promise.all(ids.slice(i, i + KELOMPOK_BACA).map((id) => kosongSatu(tx, program, id)));
    if (kosong.includes(false)) return true;
  }
  return false;
}

/**
 * Kelas (dari `kelas`) yang masih punya orang: ada pendaftar program ini, keanggotaan ber-`programId` ini, atau skor yang
 * ber-kelas itu (query `limit(1)` di dalam transaksi). Kelas dibagi sebelum jadwal diisi, jadi pemeriksaan "pertemuan
 * kosong" saja tidak cukup: pendaftar, keanggotaan, dan skor akan menggantung bila kelasnya hilang dari struktur.
 */
async function kelasBerpenghuni(tx: Transaction, ref: DocumentReference, kelas: readonly string[]): Promise<Set<string>> {
  const keanggotaan = ref.firestore.collection(KOLEKSI.keanggotaan);
  const berpenghuni = new Set<string>();
  const hasil = await Promise.all(
    kelas.map(async (k) => {
      const [pendaftar, anggota, skor] = await Promise.all([
        tx.get(ref.collection(KOLEKSI.pendaftar).where("kelas", "==", k).limit(1)),
        tx.get(keanggotaan.where("programId", "==", ref.id).where("kelas", "==", k).limit(1)),
        tx.get(ref.collection(KOLEKSI.skor).where("kelas", "==", k).limit(1)),
      ]);
      return !pendaftar.empty || !anggota.empty || !skor.empty;
    }),
  );
  kelas.forEach((k, i) => {
    if (hasil[i]) berpenghuni.add(k);
  });
  return berpenghuni;
}

/** Kelas dan mapel yang slotnya masih punya tentor atau fasilitator. Satu pembacaan koleksi `slot` (paling banyak 40 dokumen). */
async function slotBerstaf(tx: Transaction, ref: DocumentReference): Promise<{ kelas: Set<string>; mapel: Set<string> }> {
  const snap = await tx.get(ref.collection(KOLEKSI.slot));
  const slot = snap.docs.map((d) => ({ id: d.id, data: d.data() })).filter((s) => !slotKosong(s.data));
  return { kelas: new Set(slot.map(kelasSlot)), mapel: new Set(slot.map(mapelSlot)) };
}

/** Mapel (dari `mapel`) yang masih dipilih seorang pendaftar (query `limit(1)` per mapel). */
async function mapelDipilih(tx: Transaction, ref: DocumentReference, mapel: readonly string[]): Promise<string[]> {
  const pemilih = ref.collection(KOLEKSI.pendaftar);
  const hasil = await Promise.all(mapel.map((m) => tx.get(pemilih.where("data.pilihanMapel", "array-contains", m).limit(1))));
  return mapel.filter((_, i) => !hasil[i].empty);
}

/**
 * Penjagaan struktur saat `kelas`, `mapel`, atau `fase` berubah. Semua pembacaan terjadi di dalam transaksi sebelum penulisan.
 *
 * Berlaku SELALU (juga sebelum `pertemuanDibuat`, karena kelas bisa dibagi dan staf ditempatkan pada dokumen sisa
 * sinkronisasi yang belum ditandai): kelas yang dibuang tidak boleh masih punya pendaftar, keanggotaan, atau skor
 * ("Kelas {k} tidak bisa dihapus karena sudah punya data."), dan kelas atau mapel yang dibuang tidak boleh masih punya slot
 * berstaf ("... tidak bisa dihapus karena sudah punya tim pengajar."). Kelas dilaporkan lebih dulu daripada mapel. Mapel yang
 * dibuang tetapi masih dipilih pendaftar hanya diperingatkan: panitia boleh membatalkan satu mapel.
 *
 * Setelah `pertemuanDibuat`, struktur juga hanya boleh bertambah, kecuali kelas, mapel, atau fase yang semua pertemuannya
 * kosong (kontrak 8.3). Fase yang pindah nomor (fase sebelum fase terakhir dihapus) menuntut semua pertemuan mulai nomor itu
 * kosong, karena isinya menempel pada nomor fase. Dokumen pertemuan dan slot TIDAK dibuat atau dihapus di sini: admin
 * menyelaraskannya lewat `buatPertemuan`, jadi struktur yang berubah menghasilkan peringatan.
 */
async function jagaStruktur(tx: Transaction, ref: DocumentReference, lama: DocumentData, baru: DokumenProgram, peringatan: string[]): Promise<void> {
  const hilang = dimensiHilang(lama, baru);
  if (hilang.kelas.length > 0 || hilang.mapel.length > 0) {
    const [kelasAda, berstaf, dipilih] = await Promise.all([
      kelasBerpenghuni(tx, ref, hilang.kelas),
      slotBerstaf(tx, ref),
      mapelDipilih(tx, ref, hilang.mapel),
    ]);
    const kelasTertahan = hilang.kelas.find((k) => kelasAda.has(k));
    if (kelasTertahan !== undefined) throw new HttpsError("failed-precondition", `Kelas ${kelasTertahan} tidak bisa dihapus karena sudah punya data.`);
    const kelasBerstaf = hilang.kelas.find((k) => berstaf.kelas.has(k));
    if (kelasBerstaf !== undefined) throw new HttpsError("failed-precondition", `Kelas ${kelasBerstaf} tidak bisa dihapus karena sudah punya tim pengajar.`);
    const mapelTertahan = hilang.mapel.find((m) => berstaf.mapel.has(m));
    if (mapelTertahan !== undefined) throw new HttpsError("failed-precondition", `Mapel ${mapelTertahan} tidak bisa dihapus karena sudah punya tim pengajar.`);
    for (const m of dipilih) peringatan.push(`Mapel ${m} masih dipilih sebagian pendaftar. Pilihan mereka tidak dikenali lagi.`);
  }

  if (lama.pertemuanDibuat !== true) return;
  const sebelum = strukturProgram(lama);
  const sesudah = strukturProgram(baru);
  const rencanaLama = rencanaPertemuan(sebelum);
  const dari = faseBergeserDari(sebelum.fase, sesudah.fase);
  if (dari !== null && (await adaBerisi(tx, ref, rencanaLama.filter((p) => p.fase >= dari).map((p) => p.id)))) {
    throw new HttpsError("failed-precondition", `Fase ${dari} tidak bisa dihapus atau dipindah karena fase itu atau sesudahnya sudah punya data.`);
  }
  const idBaru = new Set(rencanaPertemuan(sesudah).map((p) => p.id));
  const idHilang = rencanaLama.map((p) => p.id).filter((id) => !idBaru.has(id));
  const kosong = await petaKosong(tx, ref, idHilang);
  const beda = perubahanStruktur(sebelum, sesudah, (id) => kosong.get(id) === true);
  if (!beda.ok) throw new HttpsError("failed-precondition", beda.galat?.[0] ?? "Struktur tidak bisa diubah karena sudah punya data.");
  if (beda.tambah.length > 0 || beda.hapus.length > 0) peringatan.push(PESAN_SINKRON);
}

/**
 * Pertemuan yang judulnya masih judul bawaan lama padahal nama fase atau singkatan mapelnya berganti, dengan judul barunya
 * (kontrak 4.6, A-206). Judul yang pernah diubah admin tidak termasuk. Dokumen sisa yang pertemuannya masuk struktur lagi
 * termasuk selama pertemuannya kosong: tanpa itu ia memakai nama yang sudah dihapus. Hanya membaca: penulisannya di pemanggil,
 * sesudah semua pembacaan transaksi selesai.
 */
async function judulIkutNama(
  tx: Transaction,
  ref: DocumentReference,
  lama: DocumentData,
  baru: DokumenProgram,
): Promise<{ ref: DocumentReference; judul: string }[]> {
  if (lama.pertemuanDibuat !== true) return [];
  const berubah = judulBawaanBerubah(strukturProgram(lama), strukturProgram(baru));
  if (berubah.length === 0) return [];
  const snap = await tx.getAll(...berubah.map((j) => ref.collection(KOLEKSI.pertemuan).doc(j.id)));
  const calon = berubah
    .map((j, i) => ({ ...j, dok: snap[i] }))
    .filter(({ dok, lama, baru }) => dok.exists && (lama === null ? dok.get("judul") !== baru : dok.get("judul") === lama));
  const kosong = await petaKosong(tx, ref, calon.filter((c) => c.lama === null).map((c) => c.id));
  return calon.filter((c) => c.lama !== null || kosong.get(c.id) === true).map((c) => ({ ref: c.dok.ref, judul: c.baru }));
}

const faseBerbeda = (a: unknown, b: unknown): boolean => JSON.stringify(a ?? []) !== JSON.stringify(b ?? []);

/**
 * Peringatan jadwal untuk perubahan fase. Dibaca sesudah transaksi dan bersifat saran: galat baca tidak menggagalkan
 * penyimpanan yang sudah berhasil.
 */
async function peringatanJadwal(db: Firestore, programId: string, faseLama: unknown, faseBaru: unknown): Promise<string[]> {
  try {
    const snap = await refProgram(db, programId).collection(KOLEKSI.pertemuan).select("fase", "mulai", "selesai").get();
    const pertemuan = snap.docs.map((d) => {
      const fase: unknown = d.get("fase");
      return { id: d.id, fase: typeof fase === "number" ? fase : undefined, mulaiMs: ms(d.get("mulai")), selesaiMs: ms(d.get("selesai")) };
    });
    return peringatanJadwalLuarFase(Array.isArray(faseLama) ? faseLama : [], Array.isArray(faseBaru) ? faseBaru : [], pertemuan);
  } catch {
    return [];
  }
}

async function buat(db: Firestore, uid: string, m: MasukanProgramSimpan): Promise<KeluaranProgramSimpan> {
  const hasil = periksaProgram({ lama: null, perubahan: m.perubahan, jenis: m.jenis, sekarangMs: Date.now() });
  if (!hasil.ok) throw new HttpsError(hasil.kode, hasil.galat);
  const ref = db.collection(KOLEKSI.program).doc();
  await bungkusTransaksi(() =>
    ref.create({
      ...petakanWaktuProgram(hasil.dokumenBaru, keStempel),
      dibuatOleh: uid,
      diperbaruiOleh: uid,
      dibuat: FieldValue.serverTimestamp(),
      diperbarui: FieldValue.serverTimestamp(),
    }),
  );
  return { programId: ref.id, peringatan: batasiPeringatanTeks(hasil.peringatan) };
}

async function ubah(db: Firestore, uid: string, m: MasukanProgramSimpan, programId: string): Promise<KeluaranProgramSimpan> {
  const hasil = await bungkusTransaksi(() =>
    petakanTransaksiTertutup(() =>
      db.runTransaction(async (tx) => {
        const sekarangMs = Date.now();
        const { ref, data: lama } = await muatProgram(db, programId, tx);
        // Program selesai hanya boleh mengubah pengaturan sertifikat dan konsultasi (A-150, A-210); periksaProgram menegakkannya.
        if (!(lama.status === "selesai" && hanyaSetelahSelesai(m.perubahan))) wajibBisaDiubah(lama);
        if (m.diperbaruiMs !== undefined && m.diperbaruiMs !== ms(lama.diperbarui)) throw new HttpsError("failed-precondition", PESAN_BASI);

        const periksa = periksaProgram({ lama, perubahan: m.perubahan, jenis: m.jenis, sekarangMs, konfirmasi: m.konfirmasi });
        if (!periksa.ok) throw new HttpsError(periksa.kode, periksa.galat);
        const peringatan = [...periksa.peringatan];
        let judulBaru: Awaited<ReturnType<typeof judulIkutNama>> = [];

        if (KUNCI_STRUKTUR.some((k) => m.perubahan[k] !== undefined)) {
          await jagaStruktur(tx, ref, lama, periksa.dokumenBaru, peringatan);
          judulBaru = await judulIkutNama(tx, ref, lama, periksa.dokumenBaru);
          if (judulBaru.length > 0) peringatan.push(`${judulBaru.length} judul pertemuan ikut diperbarui mengikuti nama baru.`);
        }
        if (lama.jenis === "bimbel" && lama.status !== "terbit" && periksa.dokumenBaru.status === "terbit") {
          const kesiapan = await hitungKesiapanProgram(db, programId, periksa.dokumenBaru, sekarangMs);
          const pertama = kesiapan.blokir[0];
          if (pertama !== undefined) throw new HttpsError("failed-precondition", `Program belum siap diterbitkan: ${pertama.pesan}`);
        }

        // Seminar yang berhenti terbit tidak menerima absen lagi: absennya yang masih terbuka ditutup di transaksi ini juga (A-210).
        // Transaksi `absen` hanya membaca rahasia, bukan status program.
        const refRahasia = refRahasiaSeminar(db, programId);
        const tutupAbsen =
          lama.jenis === "seminar" && lama.status === "terbit" && periksa.dokumenBaru.status !== "terbit"
            ? putuskanTutupSeminar({ program: lama, rahasia: (await tx.get(refRahasia)).data() ?? null, sekarangMs })
            : null;

        const jejak = { diperbarui: FieldValue.serverTimestamp(), diperbaruiOleh: uid };
        const data: DocumentData = { ...petakanWaktuProgram(periksa.tulis, keStempel), ...jejak };
        if (tutupAbsen?.jenis === "tutup") {
          const absenSampai = Timestamp.fromMillis(tutupAbsen.absenSampaiMs);
          Object.assign(data, { absenDibuka: false, absenSampai });
          if (tutupAbsen.tulisRahasia) tx.update(refRahasia, { dibuka: false, absenSampai });
        }
        tx.update(ref, data);
        for (const p of judulBaru) tx.update(p.ref, { judul: p.judul, ...jejak });
        return { periksa, peringatan, lama };
      }),
    ),
  );

  const { periksa, lama } = hasil;
  const peringatan = [...hasil.peringatan];
  if (lama.jenis === "bimbel" && faseBerbeda(lama.fase, periksa.dokumenBaru.fase)) {
    peringatan.push(...(await peringatanJadwal(db, programId, lama.fase, periksa.dokumenBaru.fase)));
  }
  const keluaran: KeluaranProgramSimpan = { programId, peringatan: batasiPeringatanTeks(peringatan) };
  if (periksa.perluHitungUlang) keluaran.perluHitungUlang = true;
  return keluaran;
}

export async function simpan(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  await wajibAdmin(uid);
  periksaDuplikat(req.data);
  const galat = periksaMasukan("kelolaProgram", req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0]);
  const masukan = req.data as MasukanProgramSimpan;
  const konteks = buatKonteksGambar(getApp().options.storageBucket, process.env);
  if (!ilustrasiPendaftaranSah(masukan.perubahan.pendaftaran, konteks)) throw new HttpsError("invalid-argument", GALAT_ILUSTRASI);

  const db = getFirestore();
  return masukan.programId === undefined ? buat(db, uid, masukan) : ubah(db, uid, masukan, masukan.programId);
}
