/**
 * Aksi pemegang sertifikat di `kelolaKabar` (kontrak bagian 8.13, A-149 sampai A-155): `sertifikatBuka {kode}` -> `{url}`.
 *
 * Urutan: masukan; sertifikat milik pemanggil (selain pemilik dan kode yang tidak ada mendapat `permission-denied` yang
 * sama); tidak dicabut; program membuka sertifikat (`program.sertifikat.terbuka`, atau programnya sudah dihapus); tautan
 * berkas ada; gerbang survei. Gerbang survei lolos bila `syaratTerpenuhi` sudah tercatat, program tidak ada atau sedang
 * dihapus, `program.dataDihapus` terisi, atau semua formulir terbit ber-`syaratSertifikat` yang menyasar orang ini sudah
 * dijawab. Lolos pertama kali dicatat lengket di `syaratTerpenuhi`. Survei yang tidak bisa diisi pemegangnya tidak menahan
 * sertifikatnya, dan lolosnya tidak dicatat: pemegang sertifikat seminar yang catatan hadirnya sudah dihapus (`syaratBerlaku`,
 * A-217), dan pemegang yang pendaftarannya tidak lagi diterima (A-203). Membatalkan sertifikat adalah tugas `sertifikatCabut`.
 */
import { FieldValue, getFirestore, type DocumentData } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { wajibMasuk } from "../../akses.js";
import { anggotaDariPendaftar, idJawaban, syaratBerlaku } from "../kabar/murni.js";
import { jalankanTransaksi } from "../kaskadeUid.js";
import { refPendaftar } from "../pendaftar/umum.js";
import { refProgram } from "../program/umum.js";
import { BATAS, CALLABLE, KOLEKSI, periksaMasukan, type KeluaranSertifikatBuka, type MasukanSertifikatBuka } from "../skema.js";
import { refBerkasSertifikat, refSertifikat } from "./admin.js";
import { GALAT_SURVEI, kabarSyarat, periksaBuka, surveiDilewati } from "./murni.js";

export async function sertifikatBuka(req: CallableRequest): Promise<unknown> {
  const uid = wajibMasuk(req);
  const galat = periksaMasukan(CALLABLE.kelolaKabar, req.data);
  if (galat.length > 0) throw new HttpsError("invalid-argument", galat[0] as string);
  const m = req.data as MasukanSertifikatBuka;
  const db = getFirestore();

  const refSert = refSertifikat(db, m.kode);
  const snapSert = await refSert.get();
  const sertifikat: DocumentData | null = snapSert.exists ? (snapSert.data() ?? {}) : null;
  const programId = typeof sertifikat?.programId === "string" && sertifikat.uid === uid ? sertifikat.programId : null;
  const [snapProgram, snapBerkas] = await Promise.all([
    programId === null ? null : refProgram(db, programId).get(),
    sertifikat === null || sertifikat.uid !== uid ? null : refBerkasSertifikat(db, m.kode).get(),
  ]);
  const program: DocumentData | null = snapProgram?.exists ? (snapProgram.data() ?? {}) : null;
  const url: unknown = snapBerkas?.get("url");
  const tolak = periksaBuka(uid, sertifikat, program, typeof url === "string");
  if (tolak !== null) {
    throw tolak.alasan === undefined ? new HttpsError(tolak.kode, tolak.pesan) : new HttpsError(tolak.kode, tolak.pesan, { alasan: tolak.alasan });
  }
  const s = sertifikat as DocumentData;

  let surveiTidakBerlaku = false;
  if (!surveiDilewati(s, program)) {
    const pid = programId as string;
    const [snapPendaftar, snapKabar] = await Promise.all([
      refPendaftar(db, pid, uid).get(),
      refProgram(db, pid).collection(KOLEKSI.kabar).where("formulir.syaratSertifikat", "==", true).limit(BATAS.limitKabar).get(),
    ]);
    const pendaftar = snapPendaftar.exists ? snapPendaftar.data() : undefined;
    const anggota = anggotaDariPendaftar(pendaftar);
    if (anggota === null) {
      surveiTidakBerlaku = true;
    } else {
      const kabar = snapKabar.docs.map((d) => ({ id: d.id, data: d.data() }));
      const sekarang = Date.now();
      const syarat = kabarSyarat(kabar.filter((k) => syaratBerlaku(k.data, pendaftar)), anggota, sekarang);
      surveiTidakBerlaku = kabarSyarat(kabar, anggota, sekarang).length > syarat.length;
      if (syarat.length > 0) {
        const jawaban = await db.getAll(...syarat.map((id) => refProgram(db, pid).collection(KOLEKSI.jawaban).doc(idJawaban(id, uid))));
        const belum = syarat.filter((_, i) => !jawaban[i]?.exists);
        if (belum.length > 0) throw new HttpsError("failed-precondition", GALAT_SURVEI, { alasan: "survei", kabar: belum });
      }
    }
  }

  // Catat lolos gerbang (lengket), hanya bila belum tercatat dan sertifikatnya masih milik pemanggil. Sertifikat tambahan
  // tidak punya gerbang survei (A-156), jadi tidak dicatat: admin tidak melihat "Sudah dibuka" untuknya. Survei yang tidak
  // bisa diisi orangnya juga tidak dicatat, supaya diminta lagi begitu orangnya tercatat hadir atau diterima lagi.
  if (s.tambahan !== true && !surveiTidakBerlaku && (s.syaratTerpenuhi === null || s.syaratTerpenuhi === undefined)) {
    await jalankanTransaksi(db, async (tx) => {
      const ulang = await tx.get(refSert);
      if (!ulang.exists || ulang.get("uid") !== uid) return;
      const sudah: unknown = ulang.get("syaratTerpenuhi");
      if (sudah === null || sudah === undefined) tx.update(refSert, { syaratTerpenuhi: FieldValue.serverTimestamp() });
    });
  }
  const keluaran: KeluaranSertifikatBuka = { url: url as string };
  return keluaran;
}
