// Bantuan tes alur Program Bimbel di emulator (Auth, Firestore, Functions). Dipakai oleh test/alur-bimbel-*.test.mjs.
import { readFileSync } from "node:fs";
import { initializeTestEnvironment } from "@firebase/rules-unit-testing";
import { collection, doc, getDoc, getDocs, setDoc, Timestamp } from "firebase/firestore";
import { buatKlien, daftarAkun, tutupKlien } from "./bantu.mjs";

export const PROYEK = "demo-kertas-kosong";

/** Ubah penanda `{"_t": "ISO"}` pada data fixture menjadi Timestamp (rekursif). */
export function dariFixtureData(nilai) {
  if (Array.isArray(nilai)) return nilai.map(dariFixtureData);
  if (nilai !== null && typeof nilai === "object") {
    const kunci = Object.keys(nilai);
    if (kunci.length === 1 && kunci[0] === "_t") return Timestamp.fromDate(new Date(nilai._t));
    return Object.fromEntries(kunci.map((k) => [k, dariFixtureData(nilai[k])]));
  }
  return nilai;
}

/** Ambil data dokumen sah bernama `nama` dari functions/test/fixtures/bimbel/<berkas>.json (Timestamp sudah dibuat). */
export function fixtureSah(berkas, nama) {
  const isi = JSON.parse(readFileSync(new URL(`./fixtures/bimbel/${berkas}.json`, import.meta.url), "utf8"));
  const butir = isi.sah.find((x) => x.nama === nama);
  if (!butir) throw new Error(`Fixture ${berkas}/${nama} tidak ada`);
  return { id: butir.id, data: dariFixtureData(butir.data) };
}

/** Jalankan janji; kembalikan `{code, message}` galatnya, atau `null` bila berhasil. Kode tanpa awalan `functions/`. */
export async function galatDari(janji) {
  try {
    await janji;
    return null;
  } catch (e) {
    return { code: String(e.code ?? "").replace(/^functions\//, ""), message: String(e.message ?? ""), ...(e.details === undefined ? {} : { details: e.details }) };
  }
}

/**
 * Siapkan lingkungan alur: rules Firestore terpasang, Firestore dikosongkan. Kembalikan:
 * - `seed(fn)`: jalankan `fn(db)` dengan rules dimatikan (Firestore Web SDK).
 * - `baca(jalur)`: data dokumen atau undefined; `bacaKoleksi(jalur)`: [{id, ...data}].
 * - `akun(nama, {admin, terverifikasi, jenjang, profil, foto})`: akun Auth baru dengan profil lengkap dan foto profil (lihat `daftarAkun`) dan klien `{auth, db, panggil, uid}`.
 * - `bersihkan()`: tutup semua klien dan lingkungan (panggil di `after`).
 */
export async function siapkanAlur() {
  const [host, port] = process.env.FIRESTORE_EMULATOR_HOST.split(":");
  const env = await initializeTestEnvironment({
    projectId: PROYEK,
    firestore: { rules: readFileSync(new URL("../../firestore.rules", import.meta.url), "utf8"), host, port: Number(port) },
  });
  await env.clearFirestore();
  const aplikasi = [];
  const seed = (fn) => env.withSecurityRulesDisabled((ctx) => fn(ctx.firestore()));
  const baca = async (jalur) => {
    let hasil;
    await seed(async (db) => {
      hasil = (await getDoc(doc(db, jalur))).data();
    });
    return hasil;
  };
  const bacaKoleksi = async (jalur) => {
    let hasil = [];
    await seed(async (db) => {
      hasil = (await getDocs(collection(db, jalur))).docs.map((d) => ({ id: d.id, ...d.data() }));
    });
    return hasil;
  };
  let urut = 0;
  const akun = async (nama, { admin = false, ...opsi } = {}) => {
    urut += 1;
    const klien = buatKlien(PROYEK, `${nama}-${urut}`, aplikasi);
    const uid = await daftarAkun(PROYEK, klien, `${nama}${urut}-${Date.now()}@contoh.id`, opsi);
    if (admin) await seed((db) => setDoc(doc(db, `pengguna/${uid}`), { peran: "admin" }, { merge: true }));
    return { ...klien, uid, nama };
  };
  const bersihkan = async () => {
    await tutupKlien(aplikasi);
    await env.cleanup();
  };
  return { env, seed, baca, bacaKoleksi, akun, bersihkan };
}
